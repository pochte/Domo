-- abysseaChest.lua
-- Square-1 Abyssea chest opener for Domo.
-- Color selection is temporarily bypassed: opens ALL chests (Sturdy Pyxis /
-- treasure chests / caskets) while idle (0), engaged (1), or in menu (4),
-- with no auto-targeting, no target-polling, and no competing hooks.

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

local function Idle_And_Free()
    if isCasting or (isBusy or 0) > 0 then return false end
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in or info.mog_house then
        return false
    end
    local p = windower.ffxi.get_player()
    if not p then return false end
    return p.status == 0 or p.status == 1 or p.status == 4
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
    return false
end

cleanup_enabled = false

local CHEST_OPEN_RANGE = 6.0
local CHEST_GAP        = 2.0
local CHEST_FORGET     = 75
local KEY_RETRY_DELAY  = 1.4
local DIAG_INTERVAL    = 6.0

local state = {
    phase = 'idle', -- 'idle' | 'keying'
    target_id = nil,
    gen = 0,
    last_action = 0,
    tried = {},
    opened = 0,
    last_diag = 0,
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
    state.opened = 0
    state.last_diag = 0
    if not keep_enabled then
        cleanup_enabled = false
    end
end

-- Color selection temporarily bypassed: all chest types return ON/enabled.
function Cleanup_Chest_State(key) return 'on' end
function Cleanup_Chest_Label(key, name) return tostring(name or key or '') .. ': ON' end
function Cleanup_Chest_Blue()       return true end
function Cleanup_Chest_Red()        return true end
function Cleanup_Chest_Gold()       return true end
function Cleanup_Chest_Giant()      return true end
function Cleanup_Chest_White()      return true end
function Cleanup_Chest_Temp()       return true end
function Cleanup_Chest_Skip_Mimic() return false end
function Cleanup_Toggle_Chest(key)  return true end
function Cleanup_Chest_Count()      return state.opened or 0 end
function Cleanup_Chest_Count_Reset() state.opened = 0 return 0 end

local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.id then return false end
    local n = Lower(mob.name)
    return n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
        or n:find('casket', 1, true)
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

local function Log_Gate(idle_ok, has_key, target_chest)
    local now = os.clock()
    if (now - (state.last_diag or 0)) < DIAG_INTERVAL then return end
    state.last_diag = now
    local p = windower and windower.ffxi and windower.ffxi.get_player()
    Say(string.format('Chest gate: idle=%s key=%s best=%s status=%s busy=%s cast=%s',
        tostring(idle_ok),
        tostring(has_key),
        target_chest and (tostring(target_chest.name) .. '#' .. tostring(target_chest.id)) or 'nil',
        tostring(p and p.status or 'nil'),
        tostring(isBusy or 0),
        tostring(isCasting or false)))
end

local function Use_Key_On_Target(mob)
    if not mob or not mob.id then return false end
    if state.phase ~= 'idle' then return false end
    if not Has_Item_Named('Forbidden Key') then return false end

    local gen = Bump_Gen()
    state.phase = 'keying'
    state.target_id = mob.id
    state.tried[mob.id] = os.clock()
    state.last_action = os.clock()
    state.opened = (state.opened or 0) + 1

    windower.send_command('input /item "Forbidden Key" <t>')
    isBusy = math.max(isBusy or 0, 1)

    coroutine.schedule(function()
        if gen == state.gen then
            state.phase = 'idle'
            state.target_id = nil
        end
    end, KEY_RETRY_DELAY)

    return true
end

function Cleanup_Open_Target_Chest(force)
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not Is_Chest_Mob(t) then
        if not force then Say('Target a Sturdy Pyxis first.') end
        return false
    end
    return Use_Key_On_Target(t)
end

function Cleanup_Open_Nearby_Chest()
    if not cleanup_enabled or state.phase ~= 'idle' then return false end
    if (os.clock() - state.last_action) < CHEST_GAP then return false end

    local idle_ok = Idle_And_Free()
    local has_key = Has_Item_Named('Forbidden Key')
    local t = windower.ffxi.get_mob_by_target('t')
    local chest_t = (t and Is_Chest_Mob(t)) and t or nil

    if not idle_ok or not has_key or not chest_t then
        Log_Gate(idle_ok, has_key, chest_t)
        return false
    end

    if Recently_Tried(chest_t.id) then return false end

    local p = windower.ffxi.get_player()
    local me = p and windower.ffxi.get_mob_by_id(p.id)
    if me and Mob_Dist(chest_t, me) > CHEST_OPEN_RANGE then return false end

    return Use_Key_On_Target(chest_t)
end

function Cleanup_On_Target_Change()
    return false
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

CU.chest_tick = function()
    if not cleanup_enabled then return end
    Cleanup_Open_Nearby_Chest()
end
CU.on_tick = { CU.chest_tick }

CU.chests.toggle = Cleanup_Toggle_Enabled
CU.chests.open_target = Cleanup_Open_Target_Chest
CU.chests.open_nearby = Cleanup_Open_Nearby_Chest
CU.chests.count = Cleanup_Chest_Count
CU.chests.reset_count = Cleanup_Chest_Count_Reset

CU.commands.mimic = function(args, sub)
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

if not CU._chest_01a_hooked then
    CU._chest_01a_hooked = true
    windower.register_event('outgoing chunk', function(id, data)
        if id ~= 0x01A or not data then return end
        local ok, action = pcall(packets.parse, 'outgoing', data)
        if not ok or not action then return end
        local cat = action.Category or action['Category']
        if cat ~= 0 and cat ~= 0x00 then return end
        local tid = action.Target or action['Target']
        if not tid then return end
        local p = windower.ffxi.get_player()
        if p and p.status == 4 then return end
        local mob = windower.ffxi.get_mob_by_id(tid)
        if not mob or not Is_Chest_Mob(mob) then return end
        coroutine.schedule(function()
            pcall(Cleanup_Open_Target_Chest, true)
        end, 0.15)
    end)
end
