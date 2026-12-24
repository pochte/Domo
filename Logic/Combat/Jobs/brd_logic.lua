-- BRD LOGIC
-- Never sing and fight at the same time.
-- Idle: finish required songs before engaging.
-- Fighting: finish the current mob before refreshing songs.
local song_wait_started = nil
local SONG_WAIT_MAX = 45
local SONG_REFRESH = 200
local song_last_cast = {}
local BRD_Mage_Players
local BRD_Restore_Song_Weapon
local function Selected_Songs()
    if Job_BRD_Songs then
        return Job_BRD_Songs() or {}
    end
    return {}
end
-- Map song names to possible buffactive keys (game shortens some).
local SONG_BUFF_ALIASES = {
    ['Honor March'] = { 'Honor March', 'March' },
    ['Victory March'] = { 'Victory March', 'March' },
    ['Advancing March'] = { 'Advancing March', 'March' },
    ["Knight's Minne V"] = { "Knight's Minne", 'Minne' },
    ["Knight's Minne IV"] = { "Knight's Minne", 'Minne' },
    ['Valor Minuet V'] = { 'Valor Minuet', 'Minuet' },
    ['Valor Minuet IV'] = { 'Valor Minuet', 'Minuet' },
    ['Blade Madrigal'] = { 'Blade Madrigal', 'Madrigal' },
    ['Sword Madrigal'] = { 'Sword Madrigal', 'Madrigal' },
    ["Archer's Prelude"] = { "Archer's Prelude", 'Prelude' },
    ["Hunter's Prelude"] = { "Hunter's Prelude", 'Prelude' },
    ["Mage's Ballad III"] = { "Mage's Ballad", 'Ballad' },
    ["Mage's Ballad II"] = { "Mage's Ballad", 'Ballad' },
    ["Mage's Ballad"] = { "Mage's Ballad", 'Ballad' },
    ["Army's Paeon VI"] = { "Army's Paeon", 'Paeon' },
    ["Army's Paeon V"] = { "Army's Paeon", 'Paeon' },
    ["Sentinel's Scherzo"] = { "Sentinel's Scherzo", 'Scherzo' },
    ["Goddess's Hymnus"] = { "Goddess's Hymnus", 'Hymnus' },
    ['Foe Sirvente'] = { 'Foe Sirvente', 'Sirvente' },
    ["Adventurer's Dirge"] = { "Adventurer's Dirge", 'Dirge' },
}
local function Has_Song_Buff(song)
    if not buffactive then return false end
    if buffactive[song] then return true end
    local aliases = SONG_BUFF_ALIASES[song]
    if aliases then
        for _, a in ipairs(aliases) do
            if buffactive[a] then return true end
        end
    end
    -- Strip trailing roman / number: "Valor Minuet V" -> "Valor Minuet"
    local base = song:gsub('%s+[IVX%d]+%s*$', '')
    if base ~= song and buffactive[base] then return true end
    return false
end
local function BRD_Ballads_Ready()
    local players = BRD_Mage_Players and BRD_Mage_Players() or {}
    for _, name in ipairs(players) do
        local last = song_last_cast['ballad:' .. string.lower(name)]
        if not last or os.clock() - last >= SONG_REFRESH then
            return false
        end
    end
    return true
end
function BRD_Songs_Ready()
    local p = windower.ffxi.get_player()
    if not p or p.main_job ~= 'BRD' then
        return true
    end
    local needed = Selected_Songs()
    if #needed == 0 then
        return true
    end
    -- Require at least half the selected songs (ballad/march overlap is messy).
    local have, need = 0, #needed
    for _, song in ipairs(needed) do
        if Has_Song_Buff(song) then
            have = have + 1
        end
    end
    local ok = have >= math.max(1, math.ceil(need * 0.6))
    if ok and BRD_Ballads_Ready() then
        song_wait_started = nil
        return true
    end
    if not song_wait_started then
        song_wait_started = os.clock()
    end
    if os.clock() - song_wait_started >= SONG_WAIT_MAX then
        return true
    end
    return false
end
function BRD_May_Engage()
    local p = windower.ffxi.get_player()
    if not p or p.main_job ~= 'BRD' then
        return true
    end
    if p.status == 1 then
        return true
    end
    if not BRD_Songs_Ready() then return false end
    -- Do not start a new fight while the previous song set still has
    -- Carnwenhan equipped; its duration bonus is already captured on cast.
    if BRD_Restore_Song_Weapon and BRD_Restore_Song_Weapon() then
        return false
    end
    return true
end
function BRD_May_Sing()
    local p = windower.ffxi.get_player()
    if not p or p.main_job ~= 'BRD' then
        return true
    end
    if p.status == 1 then
        return false
    end
    return true
end

-- SONG ROTATION ---------------------------------------------------------------------------
-- Casts the songs Job_BRD_Songs() picked (slots + owned Honor March / Aria instruments)
-- on <me>; party songs cover everyone in range. Mage's Ballad is handled separately per
-- real mage player, never on trusts or pets. Each family tries its highest tier first and falls back down the list when a tier
-- is unknown, out of MP or on recast. A song is recast when its buff is missing, or after
-- SONG_REFRESH seconds. A song cannot overwrite itself while more than its base 2 minutes
-- remain, so refreshing late avoids "no effect" casts and refreshing at all keeps 4-minute
-- songs from lapsing.
local ballad_last_attempt = {}
local brd_song_restore_weapon = nil
local brd_song_equip_requested_at = nil
local function BRD_Equipped_Main_Name()
    local items = windower.ffxi.get_items and windower.ffxi.get_items()
    local index = items and items.equipment and items.equipment.main
    if not index or index == 0 then return nil end
    local item = windower.ffxi.get_items(0, index)
    local resource = item and item.id and res.items[item.id]
    return resource and resource.en or nil
end
local function BRD_Ensure_Carnwenhan()
    if not (Job_BRD_Carnwenhan and Job_BRD_Carnwenhan()) then
        return true
    end
    local equipped = BRD_Equipped_Main_Name()
    if equipped and equipped:lower() == 'carnwenhan' then
        brd_song_equip_requested_at = nil
        return true
    end
    if not brd_song_restore_weapon then
        brd_song_restore_weapon = equipped
    end
    local now = os.clock()
    if brd_song_equip_requested_at and now - brd_song_equip_requested_at >= 5 then
        -- Equipment automation did not take; continue singing rather than stall.
        brd_song_restore_weapon = nil
        brd_song_equip_requested_at = nil
        return true
    end
    if not brd_song_equip_requested_at or now - brd_song_equip_requested_at >= 1 then
        windower.send_command('input /equip main "Carnwenhan"')
        brd_song_equip_requested_at = now
    end
    return false
end
BRD_Restore_Song_Weapon = function()
    if not brd_song_restore_weapon then return false end
    local equipped = BRD_Equipped_Main_Name()
    if not equipped or equipped:lower() ~= 'carnwenhan' then
        brd_song_restore_weapon = nil
        brd_song_equip_requested_at = nil
        return false
    end
    local restore = brd_song_restore_weapon
    windower.send_command('input /equip main "' .. restore .. '"')
    brd_song_restore_weapon = nil
    brd_song_equip_requested_at = nil
    return true
end
local BRD_MAGE_PLAYER_JOBS = {
    WHM = true, BLM = true, RDM = true, GEO = true, SCH = true, SMN = true, BLU = true,
}
BRD_Mage_Players = function()
    local party = windower.ffxi.get_party()
    local out = {}
    if not party then return out end
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local member = party[key]
        if member and member.name and member.mob and not member.mob.is_npc then
            local job = Get_Party_Member_Job and Get_Party_Member_Job(member)
                or member.main_job or member.job or (member.mob and member.mob.main_job)
            if type(job) == 'number' and res.jobs and res.jobs[job] then
                job = res.jobs[job].ens or res.jobs[job].en
            end
            if type(job) == 'string' and BRD_MAGE_PLAYER_JOBS[job:upper()] then
                out[#out + 1] = member.name
            end
        end
    end
    return out
end
-- Each series lists a song's tiers, highest first. A planned song starts at the tier it asks for
-- and falls down its own series if that tier is unknown, out of MP or on recast.
local SONG_SERIES = {
    { 'Honor March' },
    { 'Victory March', 'Advancing March' },
    { 'Valor Minuet V', 'Valor Minuet IV', 'Valor Minuet III', 'Valor Minuet II', 'Valor Minuet' },
    { 'Blade Madrigal', 'Sword Madrigal' },
    { "Archer's Prelude", "Hunter's Prelude" },
    { "Mage's Ballad III", "Mage's Ballad II", "Mage's Ballad" },
    { "Army's Paeon VI", "Army's Paeon V", "Army's Paeon IV", "Army's Paeon III", "Army's Paeon II", "Army's Paeon" },
    { "Knight's Minne V", "Knight's Minne IV", "Knight's Minne III", "Knight's Minne II", "Knight's Minne" },
    { "Sentinel's Scherzo" },
    { 'Aria of Passion' },
    { "Goddess's Hymnus" },
}
local SONG_LOOKUP = {}      -- song name -> { series index, tier index }
for si, series in ipairs(SONG_SERIES) do
    for ti, name in ipairs(series) do
        SONG_LOOKUP[name] = { si, ti }
    end
end
-- One plan entry per planned song (Minuet V and Minuet IV are two entries, so both get sung).
function BRD_Song_Plan()
    local plan, seen = {}, {}
    for _, name in ipairs(Selected_Songs()) do
        if not seen[name] then
            seen[name] = true
            local at = SONG_LOOKUP[name]
            local tiers = {}
            if at then
                for ti = at[2], #SONG_SERIES[at[1]] do
                    tiers[#tiers + 1] = SONG_SERIES[at[1]][ti]
                end
            else
                tiers[1] = name
            end
            plan[#plan + 1] = { key = name, first = name, tiers = tiers }
        end
    end
    return plan
end
-- Returns true when it sent a cast (so Buff_Tick stops for this tick).
function BRD_Song_Tick()
    local p = windower.ffxi.get_player()
    if not p or p.main_job ~= 'BRD' or p.status == 1 then
        return false
    end
    if (isBusy or 0) > 0 or isCasting or pending_cast then
        return false
    end
    local now = os.clock()
    for _, entry in ipairs(BRD_Song_Plan()) do
        local last = song_last_cast[entry.key]
        local due = (not Has_Song_Buff(entry.first)) or (not last) or (now - last >= SONG_REFRESH)
        if due then
            if not BRD_Ensure_Carnwenhan() then return true end
            for _, name in ipairs(entry.tiers) do
                local spell = res.spells:with('name', name)
                if spell and Cast_Spell_On(name, '<me>') then
                    pending_cast = {
                        store = song_last_cast,
                        key = entry.key,
                        spell_id = spell.id,
                        sent_at = now,
                    }
                    return true
                end
            end
        end
    end
    -- Ballad is deliberately not a party-wide song. Only real mage players
    -- receive it; trusts and pets are excluded. Each player has an independent
    -- refresh clock so one cast cannot suppress the rest of the party.
    local ballad_names = { "Mage's Ballad III", "Mage's Ballad II", "Mage's Ballad" }
    for _, target_name in ipairs(BRD_Mage_Players()) do
        local key = 'ballad:' .. string.lower(target_name)
        local last = song_last_cast[key] or 0
        local attempted = ballad_last_attempt[key] or 0
        if now - last >= SONG_REFRESH and now - attempted >= 15 then
            if not BRD_Ensure_Carnwenhan() then return true end
            for _, name in ipairs(ballad_names) do
                local spell = res.spells:with('name', name)
                if spell and Cast_Spell_On(name, target_name) then
                    ballad_last_attempt[key] = now
                    pending_cast = {
                        store = song_last_cast,
                        key = key,
                        spell_id = spell.id,
                        sent_at = now,
                    }
                    return true
                end
            end
        end
    end
    -- Once every selected song and mage Ballad has been handled, restore the
    -- previous main weapon. Carnwenhan's duration bonus is applied on cast.
    if BRD_Restore_Song_Weapon() then return true end
    return false
end
