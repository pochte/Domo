-- BRD LOGIC
-- Never sing and fight at the same time.
-- Idle: finish required songs before engaging.
-- Fighting: finish the current mob before refreshing songs.
local song_wait_started = nil
local SONG_WAIT_MAX = 45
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
    if ok then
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
    return BRD_Songs_Ready()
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
-- Casts the songs Job_BRD_Songs() picked (slots + Honor March / Aria toggles) on <me>; a
-- party song covers everyone in range, so each song family is cast once, not once per
-- member. Each family tries its highest tier first and falls back down the list when a tier
-- is unknown, out of MP or on recast. A song is recast when its buff is missing, or after
-- SONG_REFRESH seconds. A song cannot overwrite itself while more than its base 2 minutes
-- remain, so refreshing late avoids "no effect" casts and refreshing at all keeps 4-minute
-- songs from lapsing.
local SONG_REFRESH = 200
local song_last_cast = {}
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
    return false
end
