-- abysseaChest.lua
-- Clean full rewrite of Abyssea Sturdy Pyxis auto-opener for Domo.
-- Single-flight state machine:
--   IDLE -> TARGETING (input /target <id>, polls <t> up to ~0.9s)
--        -> KEYING (1x input /item "Forbidden Key" <t>, verifies mob still present before any retry)
--        -> COOLDOWN

CU = CU or {}
CU.chests = CU.chests or {}
local CU = CU
local res = require('resources')
local packets = require('packets')

local Say = CU.Say or function(msg)
    if windower and windower.add_to_chat then
        windower.add_to_chat(3, '[Domo] ' .. tostring(msg))
    end
end
local Lower = CU.Lower or function(s)
    return string.lower(tostring(s or ''))
end
local function Zone_Id()
    if CU.Zone_Id then return CU.Zone_Id() end
    local info = windower.ffxi.get_info()
    return info and info.zone
end
local function Idle_And_Free()
    if CU.Idle_And_Free then return CU.Idle_And_Free() end
    local p = windower.ffxi.get_player()
    if not p then return false end
    return (p.status == 0 or p.status == 1) and not isCasting and (isBusy or 0) <= 0
end
local function Has_Item_Named(name)
    local want = Lower(name)
    local inv = windower and windower.ffxi and windower.ffxi.get_items and windower.ffxi.get_items(0)
    if inv and res and res.items then
        for i = 1, (inv.max or 80) do
            local it = inv[i]
            if it and it.id and it.id ~= 0 and (it.status or 0) == 0 then
                local item = res.items[it.id]
                local n = item and (item.en or item.enl)
                if n and Lower(n) == want then
                    return true
                end
            end
        end
    end
    if CU.Has_Item_Named then return CU.Has_Item_Named(name) end
    if Has_Food_Available then return Has_Food_Available(name) end
    return false
end

cleanup_enabled = false

local CHEST_ZONES = {
    [15] = true, [45] = true, [132] = true,
    [215] = true, [216] = true, [217] = true,
    [218] = true, [253] = true, [254] = true,
    [288] = true, [289] = true, [291] = true,
}

local function In_Abyssea_By_Name()
    local z = Zone_Id()
    if not z or not res or not res.zones or not res.zones[z] then
        return false
    end
    local n = Lower(res.zones[z].en or res.zones[z].english or '')
    return n:find('abyssea', 1, true) ~= nil
end

local function In_Chest_Zone()
    return true
end

-- Config
local CHEST_OPEN_RANGE      = 6.0   -- yalms (trade/key range)
local CHEST_GAP             = 2.0   -- min seconds between chest actions
local CHEST_FORGET          = 75    -- seconds before retrying a chest
local TARGET_POLL_INTERVAL  = 0.15
local TARGET_POLL_MAX_TRIES = 6     -- ~0.9s total target lock window
local KEY_RETRY_DELAY       = 1.4   -- seconds before checking if chest still needs a 2nd key
local KEY_MAX_TRIES         = 2

local MODEL_KEY = {
    [965] = 'chest_blue',
    [968] = 'chest_red',
    [969] = 'chest_gold',
    [970] = 'chest_gold_giant',
}

local THREE_STATE_KEYS = {
    chest_blue = true,
    chest_red = true,
    chest_gold = true,
    chest_gold_giant = true,
}

-- Single-flight state
local state = {
    phase = 'idle', -- 'idle' | 'targeting' | 'keying'
    target_id = nil,
    gen = 0,
    last_action = 0,
    tried = {},
    models = {},
    opened = 0,
    last_seen_t = nil,
}

local function Bump_Gen()
    state.gen = state.gen + 1
    return state.gen
end

local function Reset_State(keep_enabled)
    Bump_Gen()
    state.phase = 'idle'
    state.target_id = nil
    state.last_action = 0
    state.tried = {}
    state.models = {}
    state.opened = 0
    state.last_seen_t = nil
    if not keep_enabled then
        cleanup_enabled = false
    end
end

-- Settings helpers (booleans + *_ignore for 3-state compatibility)
local function Normalize_Key(key)
    local s = settings
    if not s or not key then return end
    local v = s[key]
    if type(v) == 'string' then
        s[key] = (v == 'on')
        s[key .. '_ignore'] = (v == 'ignore')
    end
end

function Cleanup_Chest_State(key)
    local s = settings
    if not s or not key then return 'on' end
    Normalize_Key(key)
    if s[key .. '_ignore'] then return 'ignore' end
    if s[key] == false then return 'off' end
    return 'on'
end

local function Chest_On(key, default_on)
    local s = settings
    if not s then return default_on end
    Normalize_Key(key)
    if s[key .. '_ignore'] then return false end
    if s[key] == nil then return default_on end
    return s[key] and true or false
end

function Cleanup_Chest_Label(key, name)
    return tostring(name or key or '') .. ': ' .. string.upper(Cleanup_Chest_State(key))
end

function Cleanup_Chest_Blue()       return Chest_On('chest_blue', true) end
function Cleanup_Chest_Red()        return Chest_On('chest_red', true) end
function Cleanup_Chest_Gold()       return Chest_On('chest_gold', true) end
function Cleanup_Chest_Giant()      return Chest_On('chest_gold_giant', true) end
function Cleanup_Chest_White()      return Chest_On('chest_white', true) end
function Cleanup_Chest_Temp()       return Chest_On('chest_temp', true) end
function Cleanup_Chest_Skip_Mimic() return Chest_On('chest_skip_mimic', false) end

function Cleanup_Toggle_Chest(key)
    local s = settings
    if not s or not key then return false end
    Normalize_Key(key)
    if THREE_STATE_KEYS[key] then
        local cur = Cleanup_Chest_State(key)
        local nxt = (cur == 'on') and 'off'
            or (cur == 'off') and 'ignore'
            or 'on'
        s[key] = (nxt == 'on')
        s[key .. '_ignore'] = (nxt == 'ignore')
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
        return nxt
    end
    local cur = s[key]
    if cur == nil then cur = true end
    s[key] = not (cur and true or false)
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return s[key]
end

function Cleanup_Chest_Count() return state.opened or 0 end
function Cleanup_Chest_Count_Reset() state.opened = 0 return 0 end

-- Mob & model helpers
local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.id then return false end
    local n = Lower(mob.name)
    return n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
        or n:find('casket', 1, true)
end

local function Get_Chest_Model(mob)
    if not mob or not mob.id then return nil end
    if state.models[mob.id] then return state.models[mob.id] end
    if type(mob.model) == 'number' and mob.model > 0 then return mob.model end
    return nil
end

local function Model_Enabled_For_Auto(mob)
    local model = Get_Chest_Model(mob)
    if not model then return true end -- uncached model: allow rather than silently drop
    local key = MODEL_KEY[model]
    if not key then return true end
    return Chest_On(key, true)
end

local function Mob_Dist(mob, me)
    if type(mob.distance) == 'number' and mob.distance >= 0 then
        return math.sqrt(mob.distance)
    end
    if not me or type(mob.x) ~= 'number' then return 999 end
    local dx = mob.x - me.x
    local dy = (mob.y or 0) - (me.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function Recently_Tried(id)
    local t = state.tried[id]
    return t ~= nil and (os.clock() - t) < CHEST_FORGET
end

local function Mob_Still_Exists(id)
    if not id then return false end
    local mob = windower.ffxi.get_mob_by_id(id)
    return mob ~= nil and mob.valid_target ~= false and (mob.hpp == nil or mob.hpp > 0)
end

local function Find_Nearest_Chest(max_d)
    local p = windower.ffxi.get_player()
    local me = p and windower.ffxi.get_mob_by_id(p.id)
    if not me then return nil end
    local skip_mimic = Cleanup_Chest_Skip_Mimic()
    local best, best_d = nil, max_d
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob)
            and Model_Enabled_For_Auto(mob)
            and not Recently_Tried(mob.id)
            and not (skip_mimic and Lower(mob.name):find('mimic', 1, true)) then
            local d = Mob_Dist(mob, me)
            if d <= best_d then
                best = mob
                best_d = d
            end
        end
    end
    return best
end

-- Core execution (single-flight)
local function Begin_Keying(id, gen, attempt)
    if gen ~= state.gen then return end
    if not Mob_Still_Exists(id) or not Has_Item_Named('Forbidden Key') then
        state.phase = 'idle'
        state.target_id = nil
        return
    end
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or t.id ~= id then
        state.phase = 'idle'
        state.target_id = nil
        return
    end

    state.phase = 'keying'
    state.target_id = id
    state.tried[id] = os.clock()
    state.last_action = os.clock()
    if attempt == 1 then
        state.opened = (state.opened or 0) + 1
    end

    windower.send_command('input /item "Forbidden Key" <t>')
    isBusy = math.max(isBusy or 0, 1)

    if attempt < KEY_MAX_TRIES then
        coroutine.schedule(function()
            if gen ~= state.gen then return end
            if Mob_Still_Exists(id) and Idle_And_Free() then
                Begin_Keying(id, gen, attempt + 1)
            else
                state.phase = 'idle'
                state.target_id = nil
            end
        end, KEY_RETRY_DELAY)
    else
        coroutine.schedule(function()
            if gen == state.gen then
                state.phase = 'idle'
                state.target_id = nil
            end
        end, 0.5)
    end
end

local function Target_And_Key(mob, force_model)
    if not mob or not mob.id then return false end
    if state.phase ~= 'idle' then return false end
    if not force_model and not Model_Enabled_For_Auto(mob) then return false end
    if not Has_Item_Named('Forbidden Key') then
        Say('No Forbidden Key in inventory.')
        return false
    end

    local gen = Bump_Gen()
    state.phase = 'targeting'
    state.target_id = mob.id
    state.last_action = os.clock()

    local cur_t = windower.ffxi.get_mob_by_target('t')
    if cur_t and cur_t.id == mob.id then
        Begin_Keying(mob.id, gen, 1)
        return true
    end

    windower.send_command('input /target ' .. tostring(mob.id))

    local function Poll_Target(tries_left)
        if gen ~= state.gen then return end
        local t = windower.ffxi.get_mob_by_target('t')
        if t and t.id == mob.id then
            Begin_Keying(mob.id, gen, 1)
            return
        end
        if tries_left > 0 then
            coroutine.schedule(function()
                Poll_Target(tries_left - 1)
            end, TARGET_POLL_INTERVAL)
        else
            -- Stamp tried so we stop ping-ponging if target lock failed.
            state.tried[mob.id] = os.clock()
            state.phase = 'idle'
            state.target_id = nil
        end
    end

    coroutine.schedule(function()
        Poll_Target(TARGET_POLL_MAX_TRIES)
    end, TARGET_POLL_INTERVAL)

    return true
end

function Cleanup_Open_Target_Chest(force)
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not Is_Chest_Mob(t) then
        if not force then Say('Target a Sturdy Pyxis first.') end
        return false
    end
    return Target_And_Key(t, force and true or false)
end

function Cleanup_Open_Nearby_Chest()
    if not cleanup_enabled or state.phase ~= 'idle' then return false end
    if (os.clock() - state.last_action) < CHEST_GAP then return false end
    if not Idle_And_Free() then return false end
    if not Has_Item_Named('Forbidden Key') then return false end

    local best = Find_Nearest_Chest(CHEST_OPEN_RANGE)
    if not best then return false end

    return Target_And_Key(best, false)
end

function Cleanup_On_Target_Change()
    if not cleanup_enabled or state.phase ~= 'idle' then return false end
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not Is_Chest_Mob(t) then
        state.last_seen_t = nil
        return false
    end
    if t.id == state.last_seen_t then return false end
    state.last_seen_t = t.id
    if Recently_Tried(t.id) or not Model_Enabled_For_Auto(t) then return false end
    if (os.clock() - state.last_action) < CHEST_GAP then return false end
    local p = windower.ffxi.get_player()
    local me = p and windower.ffxi.get_mob_by_id(p.id)
    if me and Mob_Dist(t, me) > CHEST_OPEN_RANGE then return false end
    if not Idle_And_Free() then return false end
    return Target_And_Key(t, false)
end

function Cleanup_Toggle_Enabled()
    cleanup_enabled = not cleanup_enabled
    if settings then
        settings.cleanup_enabled = cleanup_enabled
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    Say(cleanup_enabled and 'Chests: ON' or 'Chests: OFF')
    return cleanup_enabled
end

CU.on_tick[#CU.on_tick + 1] = function()
    if not cleanup_enabled then return end
    if not Cleanup_Open_Nearby_Chest() then
        pcall(Cleanup_On_Target_Change)
    end
end

CU.commands.mimic = function(args, sub)
    local on = Cleanup_Toggle_Chest('chest_skip_mimic')
    Say('Skip mimics: ' .. (on and 'ON' or 'OFF'))
    return true
end

windower.register_event('load', function()
    Reset_State(false)
    if settings and settings.cleanup_enabled ~= nil then
        cleanup_enabled = settings.cleanup_enabled and true or false
    end
end)

windower.register_event('zone change', function()
    Reset_State(true)
end)

-- Cache pyxis model from NPC Update (0x00E): 965 Blue, 968 Red, 969 Gold, 970 Giant Gold.
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x00E or not data then return end
    local mid, model
    local ok, p = pcall(packets.parse, 'incoming', data)
    if ok and p then
        mid = p['NPC'] or p['Actor'] or p['ID']
        model = p['Model'] or p['Model ID'] or p['Model1']
    end
    if (not mid or not model) and type(data) == 'string' and #data >= 0x34 then
        mid = mid or (data:byte(5) + data:byte(6) * 256 + data:byte(7) * 65536 + data:byte(8) * 16777216)
        model = model or (data:byte(0x33) + data:byte(0x34) * 256)
    end
    if mid and model and MODEL_KEY[model] then
        state.models[mid] = model
    end
end)

-- Player Enter/examine on a pyxis: open even if that colour toggle is OFF.
windower.register_event('outgoing chunk', function(id, data)
    if id ~= 0x01A or not data then return end
    local ok, action = pcall(packets.parse, 'outgoing', data)
    if not ok or not action then return end
    local cat = action.Category or action['Category']
    if cat ~= 0 and cat ~= 0x00 then return end
    local tid = action.Target or action['Target']
    if not tid then return end
    local mob = windower.ffxi.get_mob_by_id(tid)
    if not mob or not Is_Chest_Mob(mob) then return end
    coroutine.schedule(function()
        Cleanup_Open_Target_Chest(true)
    end, 0.15)
end)
