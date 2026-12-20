-- ============================================================================
-- Logic/ZoneLogic/Bcnm/RemFarm.lua
-- Self-contained RemFarm module folder for Domo (credit: kiri).
-- Houses routes.lua, menus.lua, config.lua, and exposes RemFarm.* hooks
-- for Domo's UI, WarpLogic, and EngineLoop.
--
-- Pre-run gate (when not already mid-farm):
--   Near a Home Point that is NOT Port Jeuno:
--     - No Macrocosmic Orb in inventory → warp Port Jeuno, walk Shami, get orb,
--       then continue the normal farm path.
--     - Have orb already → warp straight to the fight's BCNM entry zone.
-- ============================================================================
RemFarm = RemFarm or {}
RemFarm.active = RemFarm.active or false
RemFarm.fight  = RemFarm.fight  or 'ds'
RemFarm.diff   = RemFarm.diff   or 'normal'
RemFarm.phase  = RemFarm.phase  or 'idle'  -- idle | need_orb | to_zone | farming

local RF_DIR = windower.addon_path .. 'Logic/ZoneLogic/Bcnm/'

local function safe_dofile(path)
    local ok, res = pcall(dofile, path)
    if ok then return res end
    return nil
end

local function Say(msg)
    if windower and windower.add_to_chat then
        windower.add_to_chat(123, '[RemFarm] ' .. tostring(msg))
    end
end

local function Lower(s)
    return string.lower(tostring(s or ''))
end

RemFarm.config = safe_dofile(RF_DIR .. 'config.lua') or {}
RemFarm.routes = safe_dofile(RF_DIR .. 'routes.lua') or {}
RemFarm.menus  = safe_dofile(RF_DIR .. 'menus.lua')  or {}
RemFarm.gaze   = safe_dofile(RF_DIR .. 'GazeGuard.lua')

local function Orb_Name()
    return (RemFarm.config and RemFarm.config.orb) or 'Macrocosmic Orb'
end

local function Has_Orb()
    local want = Lower(Orb_Name())
    local inv = windower.ffxi.get_items(0)
    if not inv then return false end
    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 and res and res.items and res.items[it.id] then
            local n = Lower(res.items[it.id].en or res.items[it.id].enl or '')
            if n == want then
                return true
            end
        end
    end
    return false
end

local function Zone_Name()
    local info = windower.ffxi.get_info()
    if not info or not info.zone or not res or not res.zones or not res.zones[info.zone] then
        return ''
    end
    local z = res.zones[info.zone]
    return Lower(z.en or z.english or '')
end

local function In_Port_Jeuno()
    local n = Zone_Name()
    return n:find('port jeuno', 1, true) ~= nil or n == 'jeuno'
end

-- True if a Home Point / Survival Guide style NPC is within range.
local function Near_Home_Point(max_d)
    max_d = max_d or 8
    local player = windower.ffxi.get_player()
    if not player then return false end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me or type(me.x) ~= 'number' then return false end
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if mob and mob.name and mob.valid_target and type(mob.x) == 'number' then
            local n = Lower(mob.name)
            if n:find('home point', 1, true) or n:find('homepoint', 1, true)
                or n == 'hp' or n:find('survival guide', 1, true) then
                local dx = mob.x - me.x
                local dy = (mob.y or 0) - (me.y or 0)
                local d = math.sqrt(dx * dx + dy * dy)
                if d <= max_d then
                    return true, mob
                end
            end
        end
    end
    return false
end

local function Run_Warp_Cmd(cmd)
    if not cmd or cmd == '' then return false end
    -- Prefer Domo WarpLogic / Superwarp-style command strings from config.
    windower.send_command(cmd)
    return true
end

local function Warp_To_Port_Jeuno()
    local cmd = (RemFarm.config and RemFarm.config.home_sw) or 'sw hp port jeuno'
    -- Fallback: equip warp ring sequence from config if present.
    if not cmd or cmd == '' then
        cmd = RemFarm.config and RemFarm.config.warp_cmd
    end
    Say('No ' .. Orb_Name() .. ' — heading to Port Jeuno for Shami / orb.')
    return Run_Warp_Cmd(cmd)
end

local function Warp_To_Fight_Zone()
    local cmd = RemFarm.get_warp_cmd(RemFarm.fight)
    if not cmd then
        Say('No warp command configured for fight "' .. tostring(RemFarm.fight) .. '".')
        return false
    end
    Say('Orb in bag — warping to fight zone (' .. tostring(RemFarm.fight) .. ').')
    return Run_Warp_Cmd(cmd)
end

-- Called when starting farm while standing at a non-Jeuno HP (and not already farming).
local function Preflight_From_HP()
    if RemFarm.phase == 'farming' or RemFarm.phase == 'need_orb' or RemFarm.phase == 'to_zone' then
        return false  -- already mid-path
    end
    local near = Near_Home_Point(10)
    if not near then
        return false
    end
    if In_Port_Jeuno() then
        return false  -- already home; normal start path continues
    end
    if Has_Orb() then
        RemFarm.phase = 'to_zone'
        Warp_To_Fight_Zone()
        return true
    end
    RemFarm.phase = 'need_orb'
    Warp_To_Port_Jeuno()
    return true
end

function RemFarm.set_fight(key)
    if key and RemFarm.routes[key] then
        RemFarm.fight = key
        return true
    end
    return false
end

function RemFarm.set_diff(diff)
    if diff and RemFarm.menus.diffkeys and RemFarm.menus.diffkeys[diff] then
        RemFarm.diff = diff
        return true
    end
    return false
end

function RemFarm.get_warp_cmd(key)
    key = key or RemFarm.fight
    if RemFarm.config.warp_to then
        return RemFarm.config.warp_to[key]
    end
    return nil
end

function RemFarm.status()
    return {
        active = RemFarm.active,
        fight  = RemFarm.fight,
        diff   = RemFarm.diff,
        phase  = RemFarm.phase,
        warp   = RemFarm.get_warp_cmd(RemFarm.fight),
        has_orb = Has_Orb(),
    }
end

function RemFarm.start(key, diff)
    if key then RemFarm.set_fight(key) end
    if diff then RemFarm.set_diff(diff) end
    RemFarm.active = true

    -- Not mid-run: if at a foreign HP, branch for orb / zone warp first.
    if RemFarm.phase == 'idle' or RemFarm.phase == 'farming' then
        if Preflight_From_HP() then
            Say('Active: ' .. tostring(RemFarm.fight) .. ' (' .. tostring(RemFarm.diff) .. ') — preflight ' .. tostring(RemFarm.phase))
            return
        end
    end

    RemFarm.phase = 'farming'
    Say('Active: ' .. tostring(RemFarm.fight) .. ' (' .. tostring(RemFarm.diff) .. ')')
end

function RemFarm.stop()
    RemFarm.active = false
    RemFarm.phase = 'idle'
    Say('Stopped.')
end

function RemFarm.toggle()
    if RemFarm.active then
        RemFarm.stop()
    else
        RemFarm.start()
    end
end

-- Engine tick: advance preflight states, then normal farm hooks.
function RemFarm.tick()
    if not RemFarm.active then return end

    if RemFarm.phase == 'need_orb' then
        if Has_Orb() then
            Say('Orb acquired — continuing to fight zone.')
            RemFarm.phase = 'to_zone'
            Warp_To_Fight_Zone()
            return
        end
        -- In Port Jeuno without orb: leave a breadcrumb for Shami trade / buy path.
        -- Full menu automation lives in menus.lua / routes; here we only gate travel.
        if In_Port_Jeuno() then
            -- no-op every tick; user/Shami path can set phase when orb appears
        end
        return
    end

    if RemFarm.phase == 'to_zone' then
        -- Once we leave Jeuno / arrive at entry zone, hand off to farming.
        local zn = Zone_Name()
        if zn ~= '' and not In_Port_Jeuno() then
            RemFarm.phase = 'farming'
            Say('In entry area — farming.')
        end
        return
    end

    if RemFarm.phase ~= 'farming' then return end
    -- Farming body is driven by routes/menus/GazeGuard when those modules are filled in.
end

function RemFarm.on_incoming_chunk(id, data)
    if not RemFarm.active then return end
end

function RemFarm.on_outgoing_chunk(id, data)
    if not RemFarm.active then return end
end

function RemFarm.on_keyboard(dik, down, flags, blocked)
    if not RemFarm.active then return end
end

return RemFarm
