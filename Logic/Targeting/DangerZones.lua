
local function Get_Danger_Radius() return (Bd_Get and Bd_Get('safety')) or (battle_distance and battle_distance.safety) or Get_Danger_Radius() end
-- DANGERZONES
-- Keeps you away from monsters that will kill you (data/DangerMobs.lua; King Ranperre's
-- Tomb ships with its list). Two protections, both only active in a zone that has a list:
--
--  1. TARGETS: Domo never picks a target that is a danger monster, or that stands within
--     the zone's radius (40 yalms in KRT) of one.
--  2. YOU: if you get within the radius of a danger monster, Domo warns you ONCE per
--     fight and, while Domo is running and not fighting, walks you back toward the origin.
--     It never pauses combat or target selection. Nothing happens while Sneak or
--     Invisible is active.
--
--   //domo danger [on|off]     Danger Mode (default OFF; UI: Character > Modes)
--   //domo danger status       which zone list is active and what is near you
--
-- Later, with Pull Mode, a target that stands near a danger monster can be pulled out of
-- the danger area instead of skipped (Danger_Target_Needs_Pull).

local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end   -- Lua 5.1 has atan2
local CHECK_SECONDS = 0.5
local SAFE_MARGIN = 3            -- stop walking once this far outside the radius
local BUFF_SNEAK, BUFF_INVISIBLE = 71, 69

danger_hold_until = 0   -- kept for older hooks; never set any more (combat is never paused)
local retreating = false
local warned_this_fight = false
local last_status = 0
local cache_at, cache_list = -99, {}

local function Zone_List()
    if not Danger_Zones then
        return nil
    end
    local info = windower.ffxi.get_info()
    local zone = info and info.zone
    if not zone then
        return nil
    end
    local zname = (res and res.zones and res.zones[zone] and res.zones[zone].en) or ''
    for _, z in ipairs(Danger_Zones) do
        if z.zone == zone or (z.zone_name and zname ~= '' and string.lower(z.zone_name) == string.lower(zname)) then
            return z
        end
    end
    return nil
end

function Danger_On()
    return settings and settings.danger_zones == true
end

local function Name_Set(z)
    local set = {}
    for _, n in ipairs(z.names or {}) do
        set[string.lower(n)] = true
    end
    return set
end

-- Positions of living danger monsters in this zone (cached half a second).
local function Danger_Mobs()
    local now = os.clock()
    if now - cache_at < 0.4 then
        return cache_list.mobs, cache_list.zone
    end
    cache_at = now
    cache_list = { mobs = {}, zone = nil }
    if not Danger_On() then
        return cache_list.mobs, nil
    end
    local z = Zone_List()
    if not z then
        return cache_list.mobs, nil
    end
    cache_list.zone = z
    local names = Name_Set(z)
    local array = windower.ffxi.get_mob_array()
    if array then
        for _, m in pairs(array) do
            if m and m.name and names[string.lower(m.name)] and type(m.x) == 'number'
                and type(m.y) == 'number' and (m.hpp == nil or m.hpp > 0) and m.valid_target ~= false then
                cache_list.mobs[#cache_list.mobs + 1] = m
            end
        end
    end
    return cache_list.mobs, z
end

local function Dist2D(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end

-- Is this candidate target allowed? (used by Find_Nearest_Target)
function Danger_Target_Safe(mob)
    if not mob then
        return true
    end
    local list, z = Danger_Mobs()
    if not z or #list == 0 then
        return true
    end
    local names = Name_Set(z)
    if mob.name and names[string.lower(mob.name)] then
        return false   -- never pick a danger monster itself
    end
    if type(mob.x) ~= 'number' or type(mob.y) ~= 'number' then
        return true
    end
    for _, d in ipairs(list) do
        if Dist2D(mob.x, mob.y, d.x, d.y) <= (z.radius or Get_Danger_Radius()) then
            -- Say so (rarely) so a "nothing is being targeted" moment is explained.
            local now = os.clock()
            if now - (danger_skip_note_at or -99) >= 20 then
                danger_skip_note_at = now
                windower.add_to_chat(207, string.format('[Domo] Danger Mode: skipping targets near %s (%d yalms). Turn it off in Character > Modes if this is not what you want.', d.name, z.radius or Get_Danger_Radius()))
            end
            return false
        end
    end
    return true
end

-- For Pull Mode: true when the mob is only unsafe because of where it stands.
function Danger_Target_Needs_Pull(mob)
    local list, z = Danger_Mobs()
    if not z or not mob or type(mob.x) ~= 'number' then
        return false
    end
    local names = Name_Set(z)
    if mob.name and names[string.lower(mob.name)] then
        return false
    end
    return not Danger_Target_Safe(mob)
end

function Danger_Hold_Active()
    return false   -- Danger Mode never stops combat any more
end

local function Nearest_Danger_To_Me()
    local list, z = Danger_Mobs()
    if not z then
        return nil
    end
    local p = windower.ffxi.get_player()
    local me = p and windower.ffxi.get_mob_by_id(p.id)
    if not me or type(me.x) ~= 'number' then
        return nil
    end
    local best, best_d
    for _, d in ipairs(list) do
        local dist = Dist2D(me.x, me.y, d.x, d.y)
        if not best_d or dist < best_d then
            best, best_d = d, dist
        end
    end
    return best, best_d, me, z
end

local function Has_Buff(player, id)
    if not player or type(player.buffs) ~= 'table' then
        return false
    end
    for _, b in pairs(player.buffs) do
        if b == id then
            return true
        end
    end
    return false
end

local function Stop_Walking()
    if retreating then
        retreating = false
        pcall(windower.ffxi.run, false)
    end
end

local function Tick()
    if not Danger_On() and not retreating then
        warned_this_fight = false
        return
    end
    local player = windower.ffxi.get_player()
    local status = player and player.status or 0
    -- A new fight: the warning may fire again.
    if last_status == 1 and status ~= 1 then
        warned_this_fight = false
    end
    last_status = status

    local d, dist, me, z = Nearest_Danger_To_Me()
    -- Protected (Sneak or Invisible on), fighting, or nothing near: do nothing.
    if not d or status == 1 or Has_Buff(player, BUFF_SNEAK) or Has_Buff(player, BUFF_INVISIBLE) then
        Stop_Walking()
        return
    end
    local radius = z.radius or Get_Danger_Radius()
    if dist > radius then
        if retreating and dist >= radius + SAFE_MARGIN then
            Stop_Walking()
        end
        return
    end
    if not warned_this_fight then
        warned_this_fight = true
        windower.add_to_chat(167, string.format('[Domo] DANGER: %s is %d yalms away (keep %d).%s',
            d.name, dist, radius, Start_Engine and ' Heading back toward the origin.' or ''))
    end
    -- Domo running and not fighting: walk toward the origin (it never stops fights).
    if Start_Engine and not combat_locked_target_id and type(origin_x) == 'number' and type(origin_y) == 'number' then
        if Dist2D(me.x, me.y, origin_x, origin_y) > 3 then
            retreating = true
            local angle = -atan2(origin_y - me.y, origin_x - me.x)
            if angle < 0 then angle = angle + 2 * math.pi end
            pcall(windower.ffxi.run, angle)
        else
            Stop_Walking()
        end
    end
end

windower.register_event('zone change', function()
    cache_at = -99
    retreating = false
    warned_this_fight = false
end)

coroutine.schedule(function()
    while true do
        pcall(Tick)
        coroutine.sleep(CHECK_SECONDS)
    end
end, 6)

function Danger_Command(args)
    local a = args[2] and string.lower(args[2])
    if not a then
        a = Danger_On() and 'off' or 'on'   -- the UI button toggles
    end
    if a == 'on' or a == 'off' then
        settings.danger_zones = (a == 'on')
        if a == 'off' then Stop_Walking() end
        if Domo_Save_Player_Settings then pcall(Domo_Save_Player_Settings, true) end
        windower.add_to_chat(2, '[Domo] Danger Mode ' .. (a == 'on' and 'ON' or 'OFF') .. '.')
    elseif a == 'status' then
        cache_at = -99
        local z = Zone_List()
        if not z then
            windower.add_to_chat(2, '[Domo] No danger list for this zone (data/DangerMobs.lua).')
            return
        end
        local d, dist = Nearest_Danger_To_Me()
        windower.add_to_chat(2, string.format('[Domo] Danger list: %s, radius %d. %s',
            z.zone_name or tostring(z.zone), z.radius or Get_Danger_Radius(),
            d and string.format('Nearest: %s at %d yalms.', d.name, dist) or 'None in sight.'))
    else
        windower.add_to_chat(2, '[Domo] //domo danger [on|off|status]   (Danger Mode is ' .. (Danger_On() and 'ON' or 'OFF') .. ')')
    end
end
