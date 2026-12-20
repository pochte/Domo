-- BATTLEDISTANCE
-- The distances Domo uses in a fight, in one place (UI: Settings > Battle Distance).
--
--   Travel Radius   how far from the origin Domo goes hunting         (yalms, 1+)
--   Combat Radius   how close melee stands to its target              (1.46 to 6, +/- 0.1)
--   Pull Radius     farthest it starts a ranged pull from              (3 to 20)
--   Cast Max        casters stay within this distance of the target    (up to 20)
--   Cast Min        casters never stand closer than this               (not below Combat)
--
-- Buttons: Previous (go back one change), Reset (factory values), Save (writes
-- data/BattleDistance.lua). The first time, with no BattleDistance.lua yet, Domo copies
-- data/DefaultBattleDistance.lua. A profile that sets its own engage_distance / range
-- still wins for that profile.
--
--   //domo bd                       show the values
--   //domo bd <name> <value>        name: travel combat pull castmax castmin
--   //domo bd reset | save | previous
local USER_FILE = windower.addon_path .. 'data/BattleDistance.lua'
local DEFAULT_FILE = windower.addon_path .. 'data/DefaultBattleDistance.lua'
local KEYS = { 'travel', 'combat', 'pull', 'cast_max', 'cast_min', 'safety' }
local NAMES = {
    travel = 'Travel Radius', combat = 'Combat Radius', pull = 'Pull Radius',
    cast_max = 'Cast Max Radius', cast_min = 'Cast Min Radius',
    safety = 'Safety',
}
local ALIASES = { castmax = 'cast_max', castmin = 'cast_min', cast_max = 'cast_max', cast_min = 'cast_min',
    travel = 'travel', combat = 'combat', pull = 'pull', safety = 'safety' }
local COMBAT_MIN, COMBAT_MAX = 1.46, 6.0
local PULL_MIN, PULL_MAX = 3, 20
local CAST_MAX_LIMIT = 20
local FALLBACK = { travel = 25.0, combat = 1.75, pull = 20.0, cast_max = 20.0, cast_min = 8.0,
    safety = 40.0, }
local FILE_VERSION = 2   -- 2: default combat distance raised from 3.0 to 3.4
battle_distance = battle_distance or nil
local previous = nil
local function Copy(t)
    local c = {}
    for _, k in ipairs(KEYS) do
        c[k] = t[k]
    end
    return c
end
local function Round(n, places)
    local m = 10 ^ (places or 2)
    return math.floor(n * m + 0.5) / m
end
local function Say(msg)
    -- silenced slider chat: windower.add_to_chat(2, '[Domo] ' .. msg)
end
local function Read_Table(path)
    local chunk = loadfile(path)
    if not chunk then
        return nil
    end
    local ok, t = pcall(chunk)
    if ok and type(t) == 'table' then
        return t
    end
    return nil
end
local function Defaults()
    local t = Read_Table(DEFAULT_FILE) or FALLBACK
    local out = {}
    for _, k in ipairs(KEYS) do
        out[k] = tonumber(t[k]) or FALLBACK[k]
    end
    return out
end
-- Keeps every value inside its limits, and Cast Min above Combat / below Cast Max.
local function Clamp(t)
    t.travel = math.max(1, t.travel or FALLBACK.travel)
    t.combat = Round(math.min(COMBAT_MAX, math.max(COMBAT_MIN, t.combat or FALLBACK.combat)), 2)
    t.pull = math.min(PULL_MAX, math.max(PULL_MIN, t.pull or FALLBACK.pull))
    t.cast_max = math.min(CAST_MAX_LIMIT, math.max(t.combat, t.cast_max or FALLBACK.cast_max))
    t.cast_min = Round(math.max(t.combat, math.min(t.cast_min or FALLBACK.cast_min, t.cast_max)), 2)
    t.safety = math.max(10, math.min(50, t.safety or FALLBACK.safety or 40))
    return t
end
-- Push the values into the parts of Domo that use them.
local function Apply()
    local bd = battle_distance
    if not bd then return end
    origin_radius = bd.travel
end
function Bd_Combat() return battle_distance and battle_distance.combat or 3 end
function Bd_Pull() return battle_distance and battle_distance.pull or 20 end
function Bd_Cast_Max() return battle_distance and battle_distance.cast_max or 20 end
function Bd_Cast_Min() return battle_distance and battle_distance.cast_min or 3 end
function Bd_Travel() return battle_distance and battle_distance.travel or 20 end
function Bd_Value(key)
    return battle_distance and battle_distance[key]
end
function Bd_Get(key)
    return Bd_Value(key)
end
local function Fmt(key, v)
    if type(v) ~= 'number' then return tostring(v or '') end
    if key == 'combat' or key == 'cast_min' then
        return string.format('%.2f', v)
    end
    return string.format('%g', v)
end
function Bd_Describe(key)
    local v = battle_distance and battle_distance[key]
    if not v then return NAMES[key] end
    local limit = ({
        travel = 'at least 1',
        combat = COMBAT_MIN .. ' to ' .. COMBAT_MAX,
        pull = PULL_MIN .. ' to ' .. PULL_MAX,
        cast_max = 'up to ' .. CAST_MAX_LIMIT,
        cast_min = 'not below Combat (' .. Fmt('combat', battle_distance.combat) .. ')',
    })[key]
    return string.format('%s %s yalms (%s)', tostring(NAMES[key] or key), Fmt(key, v), tostring(limit or 'default'))
end
function Bd_Set(key, value)
    if not battle_distance or not NAMES[key] or type(value) ~= 'number' then
        return false
    end
    previous = Copy(battle_distance)
    local t = Copy(battle_distance)
    t[key] = value
    battle_distance = Clamp(t)
    Apply()
    Say(Bd_Describe(key))
    return true
end
function Bd_Bump(key, delta)
    if not battle_distance then return false end
    return Bd_Set(key, battle_distance[key] + delta)
end
function Bd_Previous()
    if not previous then
        Say('No earlier setting to go back to.')
        return
    end
    local now = Copy(battle_distance)
    battle_distance = Clamp(Copy(previous))
    previous = now
    Apply()
    Say('Went back one change.')
end
function Bd_Reset()
    previous = battle_distance and Copy(battle_distance) or nil
    battle_distance = Clamp(Defaults())
    Apply()
    Say('Battle Distance reset to the defaults (not saved until you press Save).')
end
function Bd_Save()
    if not battle_distance then return end
    local f = io.open(USER_FILE, 'w')
    if not f then
        -- silenced per-step chat: windower.add_to_chat(167, "[Domo] Couldn't write data/BattleDistance.lua.")
        return
    end
    f:write('-- BattleDistance.lua: your saved battle distances (written by the Save button).\n')
    f:write('-- Delete this file to go back to DefaultBattleDistance.lua.\nreturn {\n')
    f:write('    version = ' .. FILE_VERSION .. ',\n')
    for _, k in ipairs(KEYS) do
        f:write(string.format('    %s = %s,\n', k, Fmt(k, battle_distance[k])))
    end
    f:write('}\n')
    f:close()
    Say('Battle Distance saved to data/BattleDistance.lua.')
end
function Bd_Show()
    for _, k in ipairs(KEYS) do
        Say(Bd_Describe(k))
    end
end
function Bd_Load()
    local t = Read_Table(USER_FILE)
    if not t then
        -- First run: start from the defaults file and create the user file from it.
        battle_distance = Clamp(Defaults())
        Bd_Save()
    else
        local d = Defaults()
        local c = {}
        for _, k in ipairs(KEYS) do
            c[k] = tonumber(t[k]) or d[k]
        end
        -- A file saved before version 2 still has the old 3.0 default: use the new default.
        local migrated = false
        if (tonumber(t.version) or 1) < FILE_VERSION and c.combat == 3.0 then
            c.combat = d.combat
            if c.cast_min == 3.0 then c.cast_min = d.cast_min end
            migrated = true
        end
        battle_distance = Clamp(c)
        if migrated then
            Bd_Save()
        end
    end
    previous = nil
    Apply()
end
function Bd_Command(args)
    local a = args[2] and string.lower(args[2])
    if not a then
        Bd_Show()
    elseif a == 'reset' then
        Bd_Reset()
    elseif a == 'save' then
        Bd_Save()
    elseif a == 'previous' or a == 'undo' then
        Bd_Previous()
    elseif ALIASES[a] and tonumber(args[3]) then
        Bd_Set(ALIASES[a], tonumber(args[3]))
    else
        Say('//domo bd | bd travel|combat|pull|castmax|castmin <value> | bd previous | bd reset | bd save')
    end
end
Bd_Load()
