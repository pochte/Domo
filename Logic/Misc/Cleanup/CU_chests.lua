                 --
-- CU_chests  -  Abyssea pyxis / chest opening
-- Chests button + colour toggles in the Cleanup tab. //domo mimic
                 --
local CU = CU
local Say, Lower = CU.Say, CU.Lower
local Idle_And_Free, Has_Item_Named = CU.Idle_And_Free, CU.Has_Item_Named
local Zone_Id = CU.Zone_Id
local packets = require('packets')
cleanup_enabled = false
local CHEST_ZONES = {
    [15] = true, [45] = true, [132] = true,
    [215] = true, [216] = true, [217] = true,
    [218] = true, [253] = true, [254] = true,
    [288] = true, [289] = true, [291] = true,
}
-- Prefer zone *name* so we still work if an ID is wrong/missing.
local function In_Abyssea_By_Name()
    local z = Zone_Id()
    if not z or not res or not res.zones or not res.zones[z] then
        return false
    end
    local n = Lower(res.zones[z].en or res.zones[z].english or '')
    return n:find('abyssea', 1, true) ~= nil
end
local function In_Chest_Zone()
    if In_Abyssea_By_Name() then return true end
    local z = Zone_Id()
    return z ~= nil and CHEST_ZONES[z] == true
end
-- CHEST LOGIC (Abyssea)
-- Uses the older working /target + Forbidden Key workflow.
-- Model IDs (0x00E Model1): 965 Blue, 968 Red, 969 Gold, 970 Giant Gold.
-- Auto-open only enabled models. Manual Enter overrides colour settings.
local CHEST_GAP = 2.5
local CHEST_FORGET = 90
local CHEST_OPEN_RANGE = 4
local CHEST_KEY_ATTEMPTS = 3
local CHEST_KEY_DELAY = 0.4
local last_chest_try = 0
local chest_tried = {}
local chest_opening = false
local chest_model_by_id = {}
local last_target_chest_id = nil
abyssea_chests_opened = abyssea_chests_opened or 0
local function S()
    return settings
end
local function Normalize_Chest_Key(key)
    local s = S()
    if not s or not key then return nil end
    local v = s[key]
    if type(v) == 'string' then
        s[key] = (v == 'on')
        s[key .. '_ignore'] = (v == 'ignore')
    end
    return key
end
function Cleanup_Chest_State(key)
    local s = S()
    if not s or not key then return 'on' end
    Normalize_Chest_Key(key)
    if s[key .. '_ignore'] then return 'ignore' end
    if s[key] == false then return 'off' end
    return 'on'
end
local function Chest_On(key, default_on)
    local s = S()
    if not s then return default_on end
    Normalize_Chest_Key(key)
    if s[key .. '_ignore'] then return false end
    local v = s[key]
    if v == nil then return default_on end
    return v and true or false
end
function Cleanup_Chest_Label(key, name)
    local st = Cleanup_Chest_State(key)
    local label = tostring(name or key or '')
    if st == 'ignore' then
        return label .. ': IGN'
    elseif st == 'off' then
        return label .. ': OFF'
    end
    return label .. ': ON'
end
function Cleanup_Chest_Blue()       return Chest_On('chest_blue', true) end
function Cleanup_Chest_Red()        return Chest_On('chest_red', true) end
function Cleanup_Chest_Gold()       return Chest_On('chest_gold', true) end
function Cleanup_Chest_Giant()      return Chest_On('chest_gold_giant', true) end
function Cleanup_Chest_White()      return Chest_On('chest_white', true) end
function Cleanup_Chest_Temp()       return Chest_On('chest_temp', true) end
function Cleanup_Chest_Skip_Mimic() return Chest_On('chest_skip_mimic', false) end
local CHEST_THREE_STATE_KEYS = {
    chest_blue = true,
    chest_red = true,
    chest_gold = true,
    chest_gold_giant = true,
}
function Cleanup_Toggle_Chest(key)
    local s = S()
    if not s or not key then return false end
    Normalize_Chest_Key(key)
    if CHEST_THREE_STATE_KEYS[key] then
        local cur_state = Cleanup_Chest_State(key)
        local next_state = (cur_state == 'on') and 'off'
            or (cur_state == 'off') and 'ignore'
            or 'on'
        s[key] = (next_state == 'on')
        s[key .. '_ignore'] = (next_state == 'ignore')
        if Domo_Save_Player_Settings then
            Domo_Save_Player_Settings(true)
        end
        return next_state
    end
    local cur = s[key]
    if cur == nil then cur = true end
    s[key] = not (cur and true or false)
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end
    return s[key]
end
function Cleanup_Chest_Count()
    return abyssea_chests_opened or 0
end
function Cleanup_Chest_Count_Reset()
    abyssea_chests_opened = 0
    return 0
end
local function Is_Chest_Mob(mob)
    if not mob or not mob.name or not mob.id then return false end
    local n = Lower(mob.name)
    return n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
        or n:find('casket', 1, true)
end
local CHEST_MODEL_KEY = {
    [965] = 'chest_blue',
    [968] = 'chest_red',
    [969] = 'chest_gold',
    [970] = 'chest_gold_giant',
}
local function Get_Chest_Model(mob)
    if not mob or not mob.id then return nil end
    if chest_model_by_id[mob.id] then
        return chest_model_by_id[mob.id]
    end
    if type(mob.model) == 'number' and mob.model > 0 then
        return mob.model
    end
    return nil
end
local function Chest_Model_Enabled(mob)
    local model = Get_Chest_Model(mob)
    if not model then return true end
    local key = CHEST_MODEL_KEY[model]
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
local function Chest_Recently_Tried(id)
    local t = chest_tried[id]
    if not t then return false end
    return (os.clock() - t) < CHEST_FORGET
end
local function Find_Nearest_Chest(max_d)
    local player = windower.ffxi.get_player()
    if not player then return nil end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me then return nil end
    local skip_mimic = Cleanup_Chest_Skip_Mimic()
    local best, best_d = nil, max_d
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob)
            and Chest_Model_Enabled(mob)
            and not Chest_Recently_Tried(mob.id)
            and not (skip_mimic and Lower(mob.name):find('mimic', 1, true)) then
            local d = Mob_Dist(mob, me)
            if d < best_d then
                best = mob
                best_d = d
            end
        end
    end
    return best
end
-- Use the normal Windower target command, as in the older working version.
local function Target_Mob(mob)
    if not mob or not mob.id then return false end
    windower.send_command('input /target ' .. tostring(mob.id))
    return true
end
-- Key the currently targeted chest up to three times.
-- The target is checked before every attempt; never key another target.
local function Fire_Key(id)
    if not id or chest_opening then return false end
    if not Has_Item_Named('Forbidden Key') then
        return false
    end
    chest_opening = true
    chest_tried[id] = os.clock()
    last_chest_try = os.clock()
    last_target_chest_id = id
    abyssea_chests_opened = (abyssea_chests_opened or 0) + 1
    local function Attempt_Key(attempt)
        local target = windower.ffxi.get_mob_by_target('t')
        if not target or target.id ~= id then
            chest_opening = false
            return
        end
        if not In_Chest_Zone() or not Has_Item_Named('Forbidden Key') then
            chest_opening = false
            return
        end
        windower.send_command('input /item "Forbidden Key" <t>')
        isBusy = math.max(isBusy or 0, 1)
        if attempt < CHEST_KEY_ATTEMPTS then
            coroutine.schedule(function()
                Attempt_Key(attempt + 1)
            end, CHEST_KEY_DELAY)
        else
            chest_opening = false
        end
    end
    Attempt_Key(1)
    return true
end
-- Manually open the current target. force=true ignores colour settings.
function Cleanup_Open_Target_Chest(force)
    local target = windower.ffxi.get_mob_by_target('t')
    if not target or not Is_Chest_Mob(target) then
        if not force then Say('Target a Sturdy Pyxis first.') end
        return false
    end
    if not force and not Chest_Model_Enabled(target) then
        return false
    end
    if chest_opening then return false end
    if not Has_Item_Named('Forbidden Key') then
        Say('No Forbidden Key in inventory.')
        return false
    end
    return Fire_Key(target.id)
end
-- Automatically target the nearest enabled pyxis and use the key.
function Cleanup_Open_Nearby_Chest()
    if not cleanup_enabled or chest_opening then return false end
    if os.clock() - last_chest_try < CHEST_GAP then return false end
    if not In_Chest_Zone() or not Idle_And_Free() then return false end
    if not Has_Item_Named('Forbidden Key') then return false end
    local best = Find_Nearest_Chest(CHEST_OPEN_RANGE)
    if not best then return false end
    -- Mark it before targeting so another tick cannot select it again.
    chest_tried[best.id] = os.clock()
    last_target_chest_id = best.id
    chest_opening = true
    Target_Mob(best)
    coroutine.schedule(function()
        local target = windower.ffxi.get_mob_by_target('t')
        if target and target.id == best.id then
            -- Release the selection lock; Fire_Key takes over the lock.
            chest_opening = false
            Fire_Key(best.id)
        else
            chest_opening = false
        end
    end, 0.3)
    return true
end
-- Sel-style: target an enabled pyxis and Domo opens it.
function Cleanup_On_Target_Change()
    if not cleanup_enabled or chest_opening then return false end
    if not In_Chest_Zone() then return false end
    if os.clock() - last_chest_try < CHEST_GAP then return false end
    local target = windower.ffxi.get_mob_by_target('t')
    if not target or not Is_Chest_Mob(target) then
        last_target_chest_id = nil
        return false
    end
    if target.id == last_target_chest_id then return false end
    if Chest_Recently_Tried(target.id) then
        last_target_chest_id = target.id
        return false
    end
    last_target_chest_id = target.id
    if not Chest_Model_Enabled(target) then return false end
    if not Has_Item_Named('Forbidden Key') then return false end
    local player = windower.ffxi.get_player()
    local me = player and windower.ffxi.get_mob_by_id(player.id)
    if Mob_Dist(target, me) > CHEST_OPEN_RANGE then return false end
    if not Idle_And_Free() then return false end
    return Fire_Key(target.id)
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
    if cleanup_enabled then
        Cleanup_Open_Nearby_Chest()
        pcall(Cleanup_On_Target_Change)
    end
end
CU.commands.mimic = function(args, sub)
    local on = Cleanup_Toggle_Chest('chest_skip_mimic')
    Say('Skip mimics: ' .. (on and 'ON' or 'OFF'))
    return true
end
windower.register_event('load', function()
    cleanup_enabled = false
    if settings and settings.cleanup_enabled ~= nil then
        cleanup_enabled = settings.cleanup_enabled and true or false
    end
    chest_tried = {}
    last_chest_try = 0
    chest_opening = false
    abyssea_chests_opened = 0
    last_target_chest_id = nil
    chest_model_by_id = {}
end)
windower.register_event('zone change', function(new_id)
    chest_tried = {}
    last_chest_try = 0
    chest_opening = false
    abyssea_chests_opened = 0
    chest_model_by_id = {}
    last_target_chest_id = nil
end)
-- Cache pyxis model from NPC Update (0x00E). Models: 965 Blue, 968 Red, 969 Gold, 970 Giant.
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
    if mid and model and model >= 965 and model <= 970 then
        chest_model_by_id[mid] = model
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
    if not In_Chest_Zone() then return end
    if not Has_Item_Named('Forbidden Key') then return end
    coroutine.schedule(function()
        Cleanup_Open_Target_Chest(true)
    end, 0.15)
end)
