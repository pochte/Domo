-- JOBSETTINGS
-- Per-character job preferences (Job Settings UI tab).
-- Stored in config settings; profiles stay as defaults.
-- UI toggles save silently (no chat spam).
local ELEMENTS = { 'Auto', 'Fire', 'Blizzard', 'Aero', 'Stone', 'Thunder', 'Water' }
local ELEMENT_TO_FAMILY = {
    Fire = 'Fire', Blizzard = 'Blizzard', Aero = 'Aero',
    Stone = 'Stone', Thunder = 'Thunder', Water = 'Water',
    Ice = 'Blizzard', Wind = 'Aero', Earth = 'Stone',
    Lightning = 'Thunder',
}
local ENSPELLS = {
    'Enfire', 'Enblizzard', 'Enaero', 'Enstone', 'Enthunder', 'Enwater',
    'Enfire II', 'Enblizzard II', 'Enaero II', 'Enstone II', 'Enthunder II', 'Enwater II',
}
-- Elemental bars only (WHM party bar).
local BARSPELLS_ELEMENT = {
    'None', 'Barfira', 'Barblizzara', 'Baraera', 'Barstonra', 'Barthundra', 'Barwatera',
}
-- Status bars only (WHM).
local BARSPELLS_STATUS = {
    'None',
    'Baramnesra', 'Barvira', 'Barparalyzra', 'Barsilencera',
    'Barpetra', 'Barpoisonra', 'Barblindra', 'Barsleepra',
}
local AVATARS = {
    'Ifrit', 'Titan', 'Leviathan', 'Garuda', 'Shiva', 'Ramuh',
    'Fenrir', 'Diabolos', 'Carbuncle', 'Cait Sith', 'Siren',
}
local COR_ROLLS = {
    "Fighter's", 'Chaos', "Wizard's", "Evoker's", "Corsair's",
    "Samurai", "Hunter's", "Tactician's", "Warlock's", "Rogue's",
    "Gallant's", "Beast", "Puppet", "Drachen", "Ninja", "Healer's",
}
-- GEO Indi options
local GEO_INDI = {
    'Indi-Fury', 'Indi-Barrier', 'Indi-Malaise', 'Indi-Precision',
    'Indi-Haste', 'Indi-Acumen',
}
local GEO_SPELLS = {
    'Geo-Frailty', 'Geo-Malaise', 'Geo-Gravity', 'Geo-Refresh',
}
-- Entrust can either retain the profile's party-aware spell/target rotation (Auto),
-- or replace every profile Entrust spell with the same selected Indi spell.
local GEO_ENTRUST = { 'Auto' }
for _, spell in ipairs(GEO_INDI) do GEO_ENTRUST[#GEO_ENTRUST + 1] = spell end
-- RUN runes (elemental wheel)
local RUN_RUNES = {
    'Ignis', 'Gelus', 'Flabra', 'Tellus', 'Sulpor', 'Unda', 'Lux', 'Tenebrae',
}
function JobSettings_Elements() return ELEMENTS end
-- IN-GAME SETTINGS BEAT THE PROFILE. When a profile lists a spell of a kind that has a
-- wheel in the Job tab, the wheel's value is cast instead (RDM Enspell, WHM Bar spell).
-- Returns the name to cast, or nil to skip it (WHM bar set to None). Applied live, so
-- clicking the wheel takes effect immediately. Jobs whose logic already reads the
-- wheel directly (GEO, BRD, COR, PUP, NIN ...) need nothing here.
function Job_Override_Name(name, job)
    if not name then
        return name
    end
    if job == 'RDM' then
        for _, n in ipairs(ENSPELLS) do
            if n == name then
                return Job_RDM_Enspell()
            end
        end
    elseif job == 'WHM' then
        for _, n in ipairs(BARSPELLS_ELEMENT) do
            if n ~= 'None' and n == name then
                local v = Job_WHM_Barspell()
                if v == 'None' then
                    return nil
                end
                return v
            end
        end
    elseif job == 'GEO' then
        for _, n in ipairs(GEO_INDI) do
            if n == name then return Job_GEO_Indi() end
        end
        for _, n in ipairs(GEO_SPELLS) do
            if n == name then return Job_GEO_Spell() end
        end
    end
    return name
end
-- The self-buff list every buff loop should walk: the profile's entries plus Job-tab choices the
-- profile has no entry for (WHM bar-status spell). Combine with Job_Override_Name per entry.
function Job_Self_Buffs()
    local base = (active_profile and active_profile.self_buffs) or {}
    local out = {}
    for _, b in ipairs(base) do out[#out + 1] = b end
    if current_job == 'WHM' and Job_WHM_Barspell_Status then
        local st = Job_WHM_Barspell_Status()
        if st and st ~= 'None' then
            local have = false
            for _, b in ipairs(base) do
                if b.name == st then have = true end
            end
            if not have then out[#out + 1] = { name = st, interval = 4.5 } end
        end
    end
    return out
end
function JobSettings_Enspells() return ENSPELLS end
function JobSettings_Barspells() return BARSPELLS_ELEMENT end
function JobSettings_Barspells_Status() return BARSPELLS_STATUS end
function JobSettings_Avatars() return AVATARS end
function JobSettings_Cor_Rolls() return COR_ROLLS end
function JobSettings_Geo_Indi() return GEO_INDI end
function JobSettings_Geo_Entrust() return GEO_ENTRUST end
function JobSettings_Geo_Spells() return GEO_SPELLS end
function JobSettings_Run_Runes() return RUN_RUNES end
local function S()
    return settings
end
local function Silent_Save()
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    elseif config and settings and windower.ffxi.get_player() then
        pcall(config.save, settings, windower.ffxi.get_player().name)
    end
end
-- PUP automaton role wheel (Job Settings)
-- Head / Frame names match in-game Automaton equipment.
-- Maneuver presets are Domo labels -> three elements kept up by pup_logic later.
local PUP_HEADS = {
    'Harlequin', 'Valoredge', 'Sharpshot', 'Stormwaker', 'Soulsoother', 'Spiritreaver',
}
local PUP_FRAMES = {
    'Harlequin', 'Valoredge', 'Sharpshot', 'Stormwaker',
}
-- Named maneuver sets (max 3 maneuvers). Order is preference for upkeep.
local PUP_MANEUVER_PRESETS = {
    'Melee',   -- Fire / Light / Wind
    'Tank',    -- Fire / Light / Earth
    'Ranged',  -- Fire / Fire / Light
    'Magic',   -- Ice / Light / Dark
    'Heal',    -- Light / Light / Dark
    'Nuke',    -- Ice / Dark / Dark
    'Off',     -- do not auto-maneuver
}
local PUP_MANEUVER_ELEMENTS = {
    Melee  = { 'Fire', 'Light', 'Wind' },
    Tank   = { 'Fire', 'Light', 'Earth' },
    Ranged = { 'Fire', 'Fire', 'Light' },
    Magic  = { 'Ice', 'Light', 'Dark' },
    Heal   = { 'Light', 'Light', 'Dark' },
    Nuke   = { 'Ice', 'Dark', 'Dark' },
    Off    = {},
}
function JobSettings_Pup_Heads() return PUP_HEADS end
function JobSettings_Pup_Frames() return PUP_FRAMES end
function JobSettings_Pup_Maneuvers() return PUP_MANEUVER_PRESETS end
function Job_PUP_Head()
    local v = S() and S().job_pup_head
    if not v or v == '' then return 'Valoredge' end
    return v
end
function Job_PUP_Frame()
    local v = S() and S().job_pup_frame
    if not v or v == '' then return 'Valoredge' end
    return v
end
function Job_PUP_Maneuver()
    local v = S() and S().job_pup_maneuver
    if not v or v == '' then return 'Melee' end
    return v
end
-- Elements list for the current maneuver preset (for pup_logic).
function Job_PUP_Maneuver_Elements()
    local name = Job_PUP_Maneuver()
    return PUP_MANEUVER_ELEMENTS[name] or PUP_MANEUVER_ELEMENTS.Melee
end
function Job_Cycle(field, list)
    if not S() or type(list) ~= 'table' or #list == 0 then
        return nil
    end
    local cur = S()[field]
    local idx = 1
    for i, v in ipairs(list) do
        if v == cur then
            idx = i
            break
        end
    end
    local n = list[(idx % #list) + 1]
    S()[field] = n
    Silent_Save()
    return n
end
-- --- BLM / SCH element ---
function Job_BLM_Element()
    local v = S() and S().job_blm_element
    if not v or v == '' or string.lower(v) == 'auto' then
        return 'Auto'
    end
    return v
end
function Job_Preferred_Nuke_Family()
    local job = current_job
    if job == 'BLM' or job == 'SCH' or job == 'RDM' then
        local el
        if job == 'RDM' then
            el = Job_RDM_Element()
        else
            el = Job_BLM_Element()
        end
        if el and el ~= 'Auto' then
            return ELEMENT_TO_FAMILY[el] or el
        end
    end
    -- NIN main or sub: element wheel applies to ninjutsu bursts
    if Is_Nin_Job and Is_Nin_Job() then
        if Nin_Preferred_Element_Family then
            return Nin_Preferred_Element_Family()
        end
        local el = Job_NIN_Element and Job_NIN_Element()
        if el and el ~= 'Auto' then
            return ELEMENT_TO_FAMILY[el] or el
        end
    end
    return nil
end
-- --- RDM ---
function Job_RDM_Enspell()
    local v = S() and S().job_rdm_enspell
    return (v and v ~= '') and v or 'Enthunder'
end
function Job_RDM_Element()
    local v = S() and S().job_rdm_element
    if not v or v == '' or string.lower(v) == 'auto' then
        return 'Auto'
    end
    return v
end
-- --- WHM ---
function Job_WHM_Barspell()
    local v = S() and S().job_whm_barspell
    if not v or v == '' then return 'Barfira' end
    return v
end
function Job_WHM_Barspell_Status()
    local v = S() and S().job_whm_barspell_status
    if not v or v == '' then return 'None' end
    return v
end
-- --- SMN ---
function Job_SMN_Avatar()
    if S() and S().job_smn_mode == 'Mewling' then
        return 'Cait Sith'
    end
    local v = S() and S().job_smn_avatar
    -- Atomos is a two-hour ability, not a selectable avatar. Also recover
    -- safely from stale/invalid values persisted by older settings files.
    for _, avatar in ipairs(AVATARS) do
        if v == avatar then return v end
    end
    if S() and v ~= 'Garuda' then
        S().job_smn_avatar = 'Garuda'
        Silent_Save()
    end
    return 'Garuda'
end
-- --- COR ---
function Job_COR_Roll1()
    local v = S() and S().job_cor_roll1
    return (v and v ~= '') and v or "Fighter's"
end
function Job_COR_Roll2()
    local v = S() and S().job_cor_roll2
    return (v and v ~= '') and v or 'Chaos'
end
-- The Phantom Rolls picked in the Job tab, as full ability names. COR_Roll_Tick (keeps them up)
-- and Get_Needed_Buffs (what the engage check waits for) both call this; it used to be missing,
-- so both silently fell back to the profile's fixed Fighter's / Chaos Roll.
function Job_COR_Roll_Buff_Names()
    local out = {}
    local r1, r2 = Job_COR_Roll1(), Job_COR_Roll2()
    if r1 and r1 ~= '' then out[#out + 1] = r1 .. ' Roll' end
    if r2 and r2 ~= '' and r2 ~= r1 then out[#out + 1] = r2 .. ' Roll' end
    return out
end
function Job_COR_Light_Shot()
    if S() and S().job_cor_light_shot == false then return false end
    return true
end
-- --- NIN: single element cycle (like mage) ---
function Job_NIN_Utsusemi()
    if S() and S().job_nin_utsusemi == false then return false end
    return true
end
function Job_NIN_Element()
    local v = S() and S().job_nin_element
    if not v or v == '' or string.lower(v) == 'auto' then
        return 'Auto'
    end
    return v
end
-- Back-compat for older multi-select readers
function Job_NIN_Elements()
    local el = Job_NIN_Element()
    if el == 'Auto' then return {} end
    return { el }
end
function Job_NIN_Toggle_Element(name)
    if not S() then return end
    S().job_nin_element = name
    Silent_Save()
end
-- --- BRD gear ownership + song controls ---
-- These are manual ownership flags. Domo deliberately does not scan inventory.
local BRD_GEAR_KEYS = {
    Gjallarhorn = 'job_brd_gjallarhorn',
    Daurdabla = 'job_brd_daurdabla',
    Marsyas = 'job_brd_marsyas',
    ['Miracle Cheer'] = 'job_brd_miracle_cheer',
    Carnwenhan = 'job_brd_carnwenhan',
    Loughnashade = 'job_brd_aria',
}
function Job_BRD_Gear_Available(name)
    local key = BRD_GEAR_KEYS[name]
    return key ~= nil and S() ~= nil and S()[key] == true or false
end
function Job_BRD_Set_Gear_Available(name, on)
    local key = BRD_GEAR_KEYS[name]
    if not key or not S() then return false end
    S()[key] = on and true or false
    Silent_Save()
    return true
end
function Job_BRD_Gjallarhorn() return Job_BRD_Gear_Available('Gjallarhorn') end
function Job_BRD_Daurdabla() return Job_BRD_Gear_Available('Daurdabla') end
function Job_BRD_Marsyas() return Job_BRD_Gear_Available('Marsyas') end
function Job_BRD_Miracle_Cheer() return Job_BRD_Gear_Available('Miracle Cheer') end
function Job_BRD_Carnwenhan() return Job_BRD_Gear_Available('Carnwenhan') end
function Job_BRD_Song_Slots()
    local v = S() and tonumber(S().job_brd_song_slots)
    if v == 5 then return 5 end
    return 4
end
function Job_BRD_Honor_March()
    -- Honor March is available only when the user marks Marsyas as owned.
    return Job_BRD_Marsyas()
end
-- Debuff songs. Requiem (damage over time) is on by default; turn it off for mobs that it
-- hurts you against. Lullaby (sleep) is situational, so it is off by default.
function Job_BRD_Requiem()
    if S() and S().job_brd_requiem == false then return false end
    return true
end
function Job_BRD_Lullaby()
    return S() and S().job_brd_lullaby and true or false
end
function Job_BRD_Aria()
    -- The Aria availability toggle represents ownership of the Sortie
    -- instrument Loughnashade; no Sortie weapon is listed in the generic gear list.
    return Job_BRD_Gear_Available('Loughnashade')
end
-- Built song list for combat: guided set + toggles.
-- Order follows the modern Bard guide (BG-Wiki, Funkworkz): two Marches are the best pair, then
-- Minuet V and a second Minuet for the melee. Madrigal is safe to skip nowadays (accuracy is
-- easy to cap), so it is only a late filler. Ballad is handled separately for mage players.
function Job_BRD_Songs()
    local slots = Job_BRD_Song_Slots()
    local songs = {}
    local function push(name)
        if #songs >= slots then return end
        for _, s in ipairs(songs) do
            if s == name then return end
        end
        songs[#songs + 1] = name
    end
    if Job_BRD_Honor_March() then
        push('Honor March')       -- needs the Marsyas, see the Honor March toggle
    end
    push('Victory March')
    push('Valor Minuet V')
    if Job_BRD_Aria() then
        push('Aria of Passion')
    end
    push('Valor Minuet IV')
    if slots >= 5 then
        push("Sentinel's Scherzo")
    end
    push('Blade Madrigal')
    return songs
end
function Job_BRD_Toggle_Song(name)
    -- Legacy no-op; songs are driven by slots + Honor/Aria toggles.
end
-- --- GEO ---
function Job_GEO_Indi()
    local v = S() and S().job_geo_indi
    return (v and v ~= '') and v or 'Indi-Fury'
end
function Job_GEO_Entrust()
    local v = S() and S().job_geo_entrust
    if not v or v == '' then return 'Auto' end
    -- Older settings used Indi-Haste as the implicit default. Treat that legacy
    -- value as an explicit selection; only a missing value becomes Auto.
    return v
end
function Job_GEO_Spell()
    local v = S() and S().job_geo_spell
    return (v and v ~= '') and v or 'Geo-Frailty'
end
-- --- RUN ---
function Job_RUN_Rune()
    local v = S() and S().job_run_rune
    if not v or v == '' or string.lower(v) == 'auto' then
        return 'Auto'
    end
    return v
end
-- --- SCH storm helper (party composition) ---
function Job_SCH_Preferred_Storm()
    local party = windower.ffxi.get_party()
    if not party then
        return nil
    end
    local has_nuke = false
    local has_whm = false
    local me = windower.ffxi.get_player()
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name and me and m.name ~= me.name and m.mob and not m.mob.is_npc then
            local job = nil
            if Get_Party_Member_Job then job = Get_Party_Member_Job(m) end
            if not job and m.main_job then job = m.main_job end
            if type(job) == 'number' and res and res.jobs and res.jobs[job] then
                job = res.jobs[job].ens
            end
            job = job and string.upper(tostring(job)) or ''
            if job == 'BLM' or job == 'RDM' or job == 'GEO' then
                has_nuke = true
            end
            if job == 'WHM' then
                has_whm = true
            end
        end
    end
    if has_nuke then
        -- AOE storm matching selected element / weather book.
        local el = Job_BLM_Element()
        local map = {
            Fire = 'Firestorm', Blizzard = 'Hailstorm', Aero = 'Windstorm',
            Stone = 'Sandstorm', Thunder = 'Thunderstorm', Water = 'Rainstorm',
        }
        if el and el ~= 'Auto' and map[el] then
            return map[el] .. ' II'
        end
        return 'Thunderstorm II'  -- safe default AOE book
    end
    if has_whm then
        return 'Aurorastorm II'
    end
    return nil
end
function Job_SCH_Use_Solo_SC()
    -- Master Level SCH: prefer solo skillchain tree from profile.
    local me = windower.ffxi.get_player()
    local ml = my_master_level or (me and me.master_level) or 0
    return type(ml) == 'number' and ml >= 1
end
