-- JOBSETTINGS
-- Per-character job preferences (Job Settings UI tab).
-- Stored in config settings; profiles stay as defaults.

local ELEMENTS = { 'Auto', 'Fire', 'Blizzard', 'Aero', 'Stone', 'Thunder', 'Water' }
local ELEMENT_TO_FAMILY = {
    Fire = 'Fire', Blizzard = 'Blizzard', Aero = 'Aero',
    Stone = 'Stone', Thunder = 'Thunder', Water = 'Water',
    -- Ninjutsu / enfeeble labels map the same way
    Ice = 'Blizzard', Wind = 'Aero', Earth = 'Stone',
    Lightning = 'Thunder',
}

local ENSPELLS = {
    'Enfire', 'Enblizzard', 'Enaero', 'Enstone', 'Enthunder', 'Enwater',
    'Enfire II', 'Enblizzard II', 'Enaero II', 'Enstone II', 'Enthunder II', 'Enwater II',
}

local BARSPELLS = {
    'None', 'Barfira', 'Barblizzara', 'Baraera', 'Barstonra', 'Barthundra', 'Barwatera',
    'Barsleepra', 'Barpoisonra', 'Barparalyzra', 'Barblindra', 'Barsilencera',
    'Barvira', 'Barpetra', 'Baramnesra',
}

local AVATARS = {
    'Ifrit', 'Titan', 'Leviathan', 'Garuda', 'Shiva', 'Ramuh',
    'Fenrir', 'Diabolos', 'Carbuncle', 'Cait Sith', 'Siren', 'Atomos',
}

-- Short names without " Roll"
local COR_ROLLS = {
    "Fighter's", 'Chaos', "Wizard's", "Evoker's", "Corsair's",
    "Samurai", "Hunter's", "Tactician's", "Warlock's", "Rogue's",
    "Gallant's", "Beast", "Puppet", "Drachen", "Ninja", "Healer's",
}

local BRD_SONGS = {
    'Honor March', "Victory March", "Advancing March",
    "Knight's Minne V", "Knight's Minne IV",
    "Valor Minuet V", "Valor Minuet IV",
    "Blade Madrigal", "Sword Madrigal",
    "Archer's Prelude", "Hunter's Prelude",
    "Mage's Ballad III", "Mage's Ballad II", "Mage's Ballad",
    "Army's Paeon VI", "Army's Paeon V",
    "Sentinel's Scherzo", "Goddess's Hymnus",
    "Foe Sirvente", "Adventurer's Dirge",
}

function JobSettings_Elements()
    return ELEMENTS
end
function JobSettings_Enspells()
    return ENSPELLS
end
function JobSettings_Barspells()
    return BARSPELLS
end
function JobSettings_Avatars()
    return AVATARS
end
function JobSettings_Cor_Rolls()
    return COR_ROLLS
end
function JobSettings_Brd_Songs()
    return BRD_SONGS
end

local function S()
    return settings
end

-- --- getters (safe defaults) ---

function Job_BLM_Element()
    local v = S() and S().job_blm_element
    if not v or v == '' or string.lower(v) == 'auto' then
        return 'Auto'
    end
    return v
end

-- Preferred free-nuke / burst family override. Nil = use weakness table.
function Job_Preferred_Nuke_Family()
    local job = current_job
    if job == 'BLM' or job == 'SCH' then
        local el = Job_BLM_Element()
        if el and el ~= 'Auto' then
            return ELEMENT_TO_FAMILY[el] or el
        end
    end
    if job == 'NIN' then
        local list = Job_NIN_Elements()
        if list and #list > 0 then
            -- First selected element is primary; cycle can come later.
            return ELEMENT_TO_FAMILY[list[1]] or list[1]
        end
    end
    return nil
end

function Job_RDM_Enspell()
    local v = S() and S().job_rdm_enspell
    return (v and v ~= '') and v or 'Enthunder'
end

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

function Job_SMN_Avatar()
    local v = S() and S().job_smn_avatar
    return (v and v ~= '') and v or 'Ifrit'
end

function Job_COR_Roll1()
    local v = S() and S().job_cor_roll1
    return (v and v ~= '') and v or "Fighter's"
end

function Job_COR_Roll2()
    local v = S() and S().job_cor_roll2
    return (v and v ~= '') and v or 'Chaos'
end

function Job_COR_Light_Shot()
    if S() and S().job_cor_light_shot == false then
        return false
    end
    return true
end

function Job_NIN_Utsusemi()
    if S() and S().job_nin_utsusemi == false then
        return false
    end
    return true
end

-- Returns list of element names for NIN multi-select.
function Job_NIN_Elements()
    local raw = S() and S().job_nin_elements
    if type(raw) ~= 'string' or raw == '' then
        return {}
    end
    local out = {}
    for part in string.gmatch(raw, '[^,]+') do
        local e = part:match('^%s*(.-)%s*$')
        if e and e ~= '' then
            out[#out + 1] = e
        end
    end
    return out
end

function Job_NIN_Toggle_Element(name)
    if not S() then
        return
    end
    local set = {}
    local list = Job_NIN_Elements()
    for _, e in ipairs(list) do
        set[e] = true
    end
    if set[name] then
        set[name] = nil
    else
        set[name] = true
    end
    local order = { 'Fire', 'Blizzard', 'Aero', 'Stone', 'Thunder', 'Water' }
    local parts = {}
    for _, e in ipairs(order) do
        if set[e] then
            parts[#parts + 1] = e
        end
    end
    S().job_nin_elements = table.concat(parts, ',')
end

function Job_BRD_Songs()
    local raw = S() and S().job_brd_songs
    if type(raw) ~= 'string' or raw == '' then
        return { 'Honor March', "Knight's Minne V", "Valor Minuet V", "Mage's Ballad III" }
    end
    local out = {}
    for part in string.gmatch(raw, '[^,]+') do
        local s = part:match('^%s*(.-)%s*$')
        if s and s ~= '' then
            out[#out + 1] = s
        end
    end
    return out
end

function Job_BRD_Toggle_Song(name)
    if not S() then
        return
    end
    local set = {}
    local list = Job_BRD_Songs()
    for _, s in ipairs(list) do
        set[s] = true
    end
    if set[name] then
        set[name] = nil
    else
        -- Cap at 5 party songs
        local n = 0
        for _ in pairs(set) do
            n = n + 1
        end
        if n >= 5 then
            windower.add_to_chat(207, '[Domo] Max 5 BRD songs selected.')
            return
        end
        set[name] = true
    end
    local parts = {}
    for _, s in ipairs(BRD_SONGS) do
        if set[s] then
            parts[#parts + 1] = s
        end
    end
    S().job_brd_songs = table.concat(parts, ',')
end

function Job_Cycle(field, list)
    if not S() then
        return
    end
    local cur = S()[field] or list[1]
    local idx = 1
    for i, v in ipairs(list) do
        if v == cur then
            idx = i
            break
        end
    end
    local next_v = list[(idx % #list) + 1]
    S()[field] = next_v
    return next_v
end

-- Apply COR roll picks into needed_buffs-style names ("Fighter's Roll").
function Job_COR_Roll_Buff_Names()
    local function full(short)
        if not short or short == '' then
            return nil
        end
        if short:find('Roll') then
            return short
        end
        return short .. ' Roll'
    end
    return { full(Job_COR_Roll1()), full(Job_COR_Roll2()) }
end
