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
