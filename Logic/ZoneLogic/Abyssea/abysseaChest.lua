-- abysseaChest.lua
-- Abyssea pyxis / chest opening (consolidated owner for CU.chests)
-- Chests button + colour toggles in the Cleanup tab. //domo mimic

CU = CU or {}
CU.chests = CU.chests or {}
local CU = CU
local Say = CU.Say or function(msg)
    if windower and windower.add_to_chat then
        windower.add_to_chat(3, '[Domo] ' .. tostring(msg))
    end
end
local Lower = CU.Lower or function(s)
    return string.lower(tostring(s or ''))
end
local Idle_And_Free = CU.Idle_And_Free or function()
    if isCasting or (isBusy or 0) > 0 then return false end
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in or info.mog_house then return false end
    local p = windower.ffxi.get_player()
    if not p then return false end
    return p.status == 0 or p.status == 1
end
local Has_Item_Named = CU.Has_Item_Named or function() return false end
local Zone_Id = CU.Zone_Id or function()
    local info = windower.ffxi.get_info()
    return info and info.zone
end
local packets = require('packets')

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
    if In_Abyssea_By_Name() then return true end
    local z = Zone_Id()
    return z ~= nil and CHEST_ZONES[z] == true
end

-- CHEST LOGIC (Abyssea)
-- Model IDs (0x00E Model1): 965 Blue, 968 Red, 969 Gold, 970 Giant Gold.
local CHEST_GAP = 2.5
local CHEST_FORGET = 90
local CHEST_OPEN_RANGE = 4
local CHEST_KEY_ATTEMPTS = 2
local CHEST_KEY_DELAY = 0.75
local CHEST_LOCK_TIMEOUT = 2.5
local CHEST_TARGET_WAIT = 0.45

local last_chest_try = 0
local chest_tried = {}
local chest_target_try = {}   -- id -> last time we tried to /target it
local CHEST_RETARGET = 4      -- seconds before we try to /target the same chest again
local chest_lock_id = nil
local chest_lock_until = 0
local chest_gen = 0
local chest_model_by_id = {}
local last_target_chest_id = nil
abyssea_chests_opened = abyssea_chests_opened or 0

local function Release_Chest_Lock(id)
    if id == nil or chest_lock_id == id then
        chest_lock_id = nil
        chest_lock_until = 0
    end
end

local function Is_Chest_Locked()
    if not chest_lock_id then return false end
    if os.clock() >= chest_lock_until then
        chest_lock_id = nil
        chest_lock_until = 0
        return false
    end
    return true
end

local function Acquire_Chest_Lock(id, ttl)
    if not id or Is_Chest_Locked() then return false end
    chest_lock_id = id
    chest_lock_until = os.clock() + (ttl or CHEST_LOCK_TIMEOUT)
    return true
end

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

local CHEST_MODEL_KEY = {
    [965] = 'chest_blue',
    [968] = 'chest_red',
    [969] = 'chest_gold',
    [970] = 'chest_gold_giant',
}

-- data/chest_models.lua (mob id -> model) is only a last-resort hint: pool slots can be
-- reused for a different colour, so the live packet / mob data always wins over it.
local static_chest_models = {}
do
    local path = windower.addon_path .. 'data/chest_models.lua'
    if windower.file_exists and windower.file_exists(path) then
        local ok, t = pcall(dofile, path)
        if ok and type(t) == 'table' then static_chest_models = t end
    end
end

local function Model_From_Mob(mob)
    if type(mob.model) == 'number' and CHEST_MODEL_KEY[mob.model] then
        return mob.model
    end
    if type(mob.models) == 'table' then
        for _, v in pairs(mob.models) do
            if type(v) == 'number' and CHEST_MODEL_KEY[v] then return v end
        end
    end
    return nil
end

-- Returns model, source ('packet' | 'mob' | 'table') or nil.
local function Get_Chest_Model(mob)
    if not mob or not mob.id then return nil end
    if chest_model_by_id[mob.id] then
        return chest_model_by_id[mob.id], 'packet'
    end
    local m = Model_From_Mob(mob)
    if m then return m, 'mob' end
    local st = static_chest_models[mob.id]
    if type(st) == 'number' and CHEST_MODEL_KEY[st] then return st, 'table' end
    return nil
end

-- A pyxis is recognised by its MODEL first (965/968/969/970), so it still works when the
-- client name is empty or not English. The English name check stays as a fallback.
local function Is_Chest_Mob(mob)
    if not mob or not mob.id then return false end
    if Get_Chest_Model(mob) then return true end
    if not mob.name then return false end
    local n = Lower(mob.name)
    return (n:find('pyxis', 1, true)
        or (n:find('sturdy', 1, true) and n:find('chest', 1, true))
        or n:find('casket', 1, true)) and true or false
end

local function Chest_Model_Enabled(mob)
    local model, src = Get_Chest_Model(mob)
    -- The id table only helps recognise a pyxis; it never decides the colour filter.
    if not model or src == 'table' then return true end
    local key = CHEST_MODEL_KEY[model]
    if not key then return true end
    return Chest_On(key, true)
end

local function Mob_Dist(mob, me)
    if not mob then return 999 end
    if type(mob.distance) == 'number' and mob.distance >= 0 then
        return math.sqrt(mob.distance)
    end
    if not me or type(mob.x) ~= 'number' or type(me.x) ~= 'number' then return 999 end
    local dx = mob.x - me.x
    local dy = (mob.y or 0) - (me.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function Chest_Recently_Tried(id)
    local t = chest_tried[id]
    if t and (os.clock() - t) < CHEST_FORGET then return true end
    local r = chest_target_try[id]
    if r and (os.clock() - r) < CHEST_RETARGET then return true end
    return false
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

local function Target_Mob(mob)
    if not mob or not mob.id then return false end
    windower.send_command('input /target ' .. tostring(mob.id))
    return true
end

-- Key the currently targeted chest up to CHEST_KEY_ATTEMPTS times.
-- Re-checks target, zone, player status, and key count before every attempt.
local function Fire_Key(id, max_attempts)
    if not id or Is_Chest_Locked() then return false end
    if not Has_Item_Named('Forbidden Key') then
        if Debug and Debug.enabled then Debug.Tag('CHEST', 'Fire_Key: no Forbidden Key in inventory') end
        return false
    end

    chest_gen = chest_gen + 1
    local gen = chest_gen
    local attempts_limit = max_attempts or CHEST_KEY_ATTEMPTS
    local ttl = (attempts_limit * CHEST_KEY_DELAY) + 1.5
    if not Acquire_Chest_Lock(id, ttl) then return false end

    chest_tried[id] = os.clock()
    last_chest_try = os.clock()
    last_target_chest_id = id
    abyssea_chests_opened = (abyssea_chests_opened or 0) + 1

    local function Attempt_Key(attempt)
        if gen ~= chest_gen then return end

        local p = windower.ffxi.get_player()
        if not p or p.status == 4 then
            Release_Chest_Lock(id)
            return
        end

        local target = windower.ffxi.get_mob_by_target('t')
        if not target or target.id ~= id or not Is_Chest_Mob(target) then
            if Debug and Debug.enabled then
                Debug.Tag('CHEST', 'key attempt ' .. tostring(attempt) .. ': chest no longer targeted (target=' .. tostring(target and target.id) .. ')')
            end
            Release_Chest_Lock(id)
            return
        end

        if not In_Chest_Zone() or not Has_Item_Named('Forbidden Key') then
            Release_Chest_Lock(id)
            return
        end

        windower.send_command('input /item "Forbidden Key" <t>')
        isBusy = math.max(isBusy or 0, 1)

        if attempt < attempts_limit then
            coroutine.schedule(function()
                if gen == chest_gen then
                    Attempt_Key(attempt + 1)
                end
            end, CHEST_KEY_DELAY)
        else
            coroutine.schedule(function()
                if gen == chest_gen then
                    Release_Chest_Lock(id)
                end
            end, CHEST_KEY_DELAY)
        end
    end

    Attempt_Key(1)
    return true
end

-- Manually open the current target. force=true ignores colour settings.
function Cleanup_Open_Target_Chest(force, max_attempts)
    local target = windower.ffxi.get_mob_by_target('t')
    if not target or not Is_Chest_Mob(target) then
        if not force then Say('Target a Sturdy Pyxis first.') end
        return false
    end
    if not force and not Chest_Model_Enabled(target) then
        return false
    end
    if Is_Chest_Locked() then return false end
    if not Has_Item_Named('Forbidden Key') then
        Say('No Forbidden Key in inventory.')
        return false
    end
    return Fire_Key(target.id, max_attempts or (force and 1 or CHEST_KEY_ATTEMPTS))
end

-- Automatically target the nearest enabled pyxis and use the key.
function Cleanup_Open_Nearby_Chest()
    if not cleanup_enabled or Is_Chest_Locked() then return false end
    if (os.clock() - last_chest_try) < CHEST_GAP then return false end
    if not In_Chest_Zone() or not Idle_And_Free() then return false end
    if not Has_Item_Named('Forbidden Key') then return false end

    local best = Find_Nearest_Chest(CHEST_OPEN_RANGE)
    if not best then return false end

    chest_gen = chest_gen + 1
    local gen = chest_gen
    local id = best.id

    -- Reserve with a short target-lock TTL; Fire_Key renews it on handoff.
    if not Acquire_Chest_Lock(id, CHEST_TARGET_WAIT + 1.0) then return false end
    chest_target_try[id] = os.clock()
    last_target_chest_id = id
    if Debug and Debug.enabled then Debug.Tag('CHEST', 'targeting chest id=' .. tostring(id)) end

    Target_Mob(best)
    coroutine.schedule(function()
        if gen ~= chest_gen then return end
        Release_Chest_Lock(id)
        local target = windower.ffxi.get_mob_by_target('t')
        if target and target.id == id and Is_Chest_Mob(target) then
            Fire_Key(id, CHEST_KEY_ATTEMPTS)
        end
        -- If the /target did not land we simply try again after CHEST_RETARGET seconds.
    end, CHEST_TARGET_WAIT)
    return true
end

-- Sel-style: target an enabled pyxis and Domo opens it.
function Cleanup_On_Target_Change()
    if not cleanup_enabled or Is_Chest_Locked() then return false end
    if not In_Chest_Zone() then return false end
    if (os.clock() - last_chest_try) < CHEST_GAP then return false end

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
    if not player or player.status == 4 then return false end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me then return false end
    if Mob_Dist(target, me) > CHEST_OPEN_RANGE then return false end
    if not Idle_And_Free() then return false end

    return Fire_Key(target.id, CHEST_KEY_ATTEMPTS)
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

CU.chests.toggle = Cleanup_Toggle_Enabled
CU.chests.open_target = Cleanup_Open_Target_Chest
CU.chests.open_nearby = Cleanup_Open_Nearby_Chest
CU.chests.count = Cleanup_Chest_Count
CU.chests.reset_count = Cleanup_Chest_Count_Reset

CU.on_tick = CU.on_tick or {}
if not CU._chest_tick_hooked then
    CU._chest_tick_hooked = true
    CU.on_tick[#CU.on_tick + 1] = function()
        if Debug and Debug.enabled and Chest_Trace then pcall(Chest_Trace) end
        if cleanup_enabled then
            pcall(Cleanup_Open_Nearby_Chest)
            pcall(Cleanup_On_Target_Change)
        end
    end
end

local function Idle_Why()
    if isCasting then return 'casting' end
    if (isBusy or 0) > 0 then return 'isBusy=' .. tostring(isBusy) end
    local info = windower.ffxi.get_info()
    if not info or not info.logged_in then return 'not logged in' end
    if info.mog_house then return 'in mog house' end
    local p = windower.ffxi.get_player()
    if not p then return 'no player' end
    if p.status ~= 0 then return 'status=' .. tostring(p.status) .. ' (needs 0 = idle)' end
    return nil
end

-- Debug session only: one line every 5 s while a chest is within 25 yalms (or the zone is
-- a chest zone), saying why Domo would or would not open it.
local last_chest_trace = 0
function Chest_Trace()
    if os.clock() - last_chest_trace < 5 then return end
    local player = windower.ffxi.get_player()
    local me = player and windower.ffxi.get_mob_by_id(player.id)
    if not me then return end
    local nearest, nd
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob) then
            local d = Mob_Dist(mob, me)
            if not nd or d < nd then nearest, nd = mob, d end
        end
    end
    if not nearest or nd > 25 then return end
    last_chest_trace = os.clock()
    local model, src = Get_Chest_Model(nearest)
    Debug.Tag('CHEST', string.format('on=%s zone_ok=%s key=%s idle=%s | nearest id=%d name=%s model=%s(%s) dist=%.1f colour=%s tried=%s lock=%s',
        tostring(cleanup_enabled and true or false), tostring(In_Chest_Zone()), tostring(Has_Item_Named('Forbidden Key')),
        tostring(Idle_Why() or 'yes'), nearest.id, tostring(nearest.name), tostring(model or '?'), tostring(src or '-'), nd,
        tostring(model and CHEST_MODEL_KEY[model] and Cleanup_Chest_State(CHEST_MODEL_KEY[model]) or 'unknown'),
        tostring(Chest_Recently_Tried(nearest.id)), tostring(Is_Chest_Locked())))
end

local function Chest_Debug()
    local z = Zone_Id()
    Say(string.format('Chests: %s | zone %s (%s)',
        cleanup_enabled and 'ON' or 'OFF', tostring(z), In_Chest_Zone() and 'chest zone' or 'NOT a chest zone'))
    Say('Forbidden Key: ' .. (Has_Item_Named('Forbidden Key') and 'yes' or 'NO (not in inventory)'))
    local why = Idle_Why()
    Say('Idle and free: ' .. (why and ('NO - ' .. why) or 'yes'))
    Say('Lock: ' .. (Is_Chest_Locked() and 'held' or 'free') .. ' | opened this session: ' .. tostring(abyssea_chests_opened or 0))
    local player = windower.ffxi.get_player()
    local me = player and windower.ffxi.get_mob_by_id(player.id)
    local rows = {}
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Chest_Mob(mob) then
            local model, src = Get_Chest_Model(mob)
            local key = model and CHEST_MODEL_KEY[model]
            rows[#rows + 1] = { d = Mob_Dist(mob, me), mob = mob, model = model, src = src, key = key }
        end
    end
    table.sort(rows, function(a, b) return a.d < b.d end)
    if #rows == 0 then
        Say('No pyxis/chest in the mob list right now.')
    end
    for i = 1, math.min(#rows, 6) do
        local r = rows[i]
        local state = r.key and Cleanup_Chest_State(r.key) or 'model?'
        Say(string.format('  %s id=%d model=%s(%s) %.1fy colour=%s tried=%s',
            tostring(r.mob.name ~= '' and r.mob.name or '<no name>'), r.mob.id, tostring(r.model or '?'),
            tostring(r.src or '-'), r.d, state, Chest_Recently_Tried(r.mob.id) and 'yes' or 'no'))
    end
end

-- //domo chest [status] | open | forget
CU.commands.chest = function(args, sub)
    if sub == 'open' then
        Cleanup_Open_Target_Chest(true, 1)
    elseif sub == 'forget' or sub == 'reset' then
        chest_tried = {}
        chest_target_try = {}
        last_target_chest_id = nil
        Release_Chest_Lock(nil)
        Say('Chest memory cleared: every chest in range can be tried again.')
    else
        Chest_Debug()
    end
    return true
end

CU.commands.mimic = function(args, sub)
    local on = Cleanup_Toggle_Chest('chest_skip_mimic')
    Say('Skip mimics: ' .. (on and 'ON' or 'OFF'))
    return true
end

windower.register_event('load', function()
    chest_gen = chest_gen + 1
    cleanup_enabled = false
    if settings and settings.cleanup_enabled ~= nil then
        cleanup_enabled = settings.cleanup_enabled and true or false
    end
    chest_tried = {}
    chest_target_try = {}
    last_chest_try = 0
    chest_lock_id = nil
    chest_lock_until = 0
    abyssea_chests_opened = 0
    last_target_chest_id = nil
    chest_model_by_id = {}
end)

windower.register_event('zone change', function()
    chest_gen = chest_gen + 1
    chest_tried = {}
    chest_target_try = {}
    last_chest_try = 0
    chest_lock_id = nil
    chest_lock_until = 0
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
    if not In_Chest_Zone() or not Has_Item_Named('Forbidden Key') then return end
    if Is_Chest_Locked() then return end

    local p = windower.ffxi.get_player()
    if p and p.status == 4 then return end

    local gen = chest_gen
    coroutine.schedule(function()
        if gen ~= chest_gen then return end
        local cur = windower.ffxi.get_player()
        if cur and cur.status == 4 then return end
        pcall(Cleanup_Open_Target_Chest, true, 1)
    end, 0.25)
end)
