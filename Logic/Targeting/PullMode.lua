-- ============================================================================
-- BATCH D: Logic/Targeting/PullMode.lua
-- Full Pull Mode Implementation (Blueprint Sections 3 - 14)
-- ============================================================================

local PullState = require('Logic/Targeting/PullState')
local S = PullState.STATES

local PullMode = {}

local MAGE_JOBS = {
    WHM = true, BLM = true, RDM = true, SMN = true,
    BLU = true, SCH = true, GEO = true,
}

local CASTER_COMBAT_JOBS = {
    WHM = true, BLM = true, SMN = true, SCH = true,
}

local function dist_2d(x1, y1, x2, y2)
    local dx = (x1 or 0) - (x2 or 0)
    local dy = (y1 or 0) - (y2 or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function can_cast_spell(spell_id, min_mp)
    local player = windower.ffxi.get_player()
    if not player or not player.vitals or (player.vitals.mp or 0) < (min_mp or 0) then
        return false
    end
    local spells = windower.ffxi.get_spells()
    local recasts = windower.ffxi.get_spell_recasts()
    if not spells or not spells[spell_id] then return false end
    return recasts and (recasts[spell_id] or 999) == 0
end

local function can_use_ja(recast_id)
    local recasts = windower.ffxi.get_ability_recasts()
    return recasts and (recasts[recast_id] or 999) == 0
end

local function has_ranged_and_ammo()
    local items = windower.ffxi.get_items()
    if not items or not items.equipment then return false end
    local r_slot = items.equipment.range or 0
    local a_slot = items.equipment.ammo or 0
    return r_slot > 0 and a_slot > 0
end

-- Section 3: Isolated Job-Aware Pull Method Selection
-- Priority:
--   1. RNG / COR (any sub): /ra (20 yalms) - never substitute Provoke or magic
--   2. THF (any sub): /ra (20 yalms) when usable, otherwise melee
--   3. Mages: Gravity (216) -> Dia (23) -> Bio (230) (20 yalms)
--   4. WAR main or sub: Provoke (recast ID 5) (17 yalms)
--   5. Everyone else: Melee attack
function PullMode.select_pull_method(main_job, sub_job)
    local m = (main_job or ''):upper()
    local s = (sub_job or ''):upper()

    if m == 'RNG' or m == 'COR' then
        return { type = 'ranged', cmd = 'input /ra <t>', max_range = 20.0 }
    end

    if m == 'THF' then
        if has_ranged_and_ammo() then
            return { type = 'ranged', cmd = 'input /ra <t>', max_range = 20.0 }
        end
        return { type = 'melee', cmd = 'input /attack <t>', max_range = 3.0 }
    end

    if MAGE_JOBS[m] then
        if can_cast_spell(216, 24) then
            return { type = 'magic', cmd = 'input /ma "Gravity" <t>', max_range = 20.0 }
        elseif can_cast_spell(23, 7) then
            return { type = 'magic', cmd = 'input /ma "Dia" <t>', max_range = 20.0 }
        elseif can_cast_spell(230, 15) then
            return { type = 'magic', cmd = 'input /ma "Bio" <t>', max_range = 20.0 }
        end
    end

    if m == 'WAR' or s == 'WAR' then
        if can_use_ja(5) then
            return { type = 'ja', cmd = 'input /ja "Provoke" <t>', max_range = 17.0 }
        end
        return { type = 'ja_wait', cmd = nil, max_range = 17.0 }
    end

    return { type = 'melee', cmd = 'input /attack <t>', max_range = 3.0 }
end

-- Section 7: Separate Combat Positioning Destination
-- Returns target_x, target_y, desired_distance
function PullMode.compute_combat_destination(mob, player_mob, main_job, ranged_ws_mode, configured_ranged_dist)
    local m = (main_job or ''):upper()

    -- GEO: Position within 5 yalms of melee group center (6-yalm bubble radius)
    if m == 'GEO' then
        local party = windower.ffxi.get_party()
        local sum_x, sum_y, count = 0, 0, 0
        if party then
            for i = 1, 5 do
                local pm = party['p' .. i]
                if pm and pm.mob and pm.mob.valid_target and not MAGE_JOBS[(pm.main_job or ''):upper()] then
                    sum_x = sum_x + pm.mob.x
                    sum_y = sum_y + pm.mob.y
                    count = count + 1
                end
            end
        end
        if count > 0 then
            return (sum_x / count), (sum_y / count), 4.5
        end
        return mob.x, mob.y, 4.5
    end

    -- RDM / BLU: Preserve hybrid behavior (standard melee range)
    if m == 'RDM' or m == 'BLU' then
        return mob.x, mob.y, 3.0
    end

    -- RNG / COR: Respect Ranged vs Melee mode
    if m == 'RNG' or m == 'COR' then
        if (ranged_ws_mode or 'Ranged') == 'Melee' then
            return mob.x, mob.y, 3.0
        end
        return mob.x, mob.y, (configured_ranged_dist or 8.5)
    end

    -- Pure Casters
    if CASTER_COMBAT_JOBS[m] then
        return mob.x, mob.y, 16.0
    end

    -- Standard Melee
    return mob.x, mob.y, 3.0
end

local function move_toward(dest_x, dest_y, stop_radius)
    local me = windower.ffxi.get_mob_by_target('me')
    if not me then return true end
    local d = dist_2d(me.x, me.y, dest_x, dest_y)
    if d <= (stop_radius or 1.5) then
        windower.ffxi.run(false)
        return true
    end
    local angle = math.atan2(dest_y - me.y, dest_x - me.x)
    windower.ffxi.run(angle)
    return false
end

local function is_mob_aggroed(mob)
    if not mob or not mob.valid_target or (mob.hpp or 0) <= 0 then
        return false
    end
    -- status == 1 (Engaged) or claim_id ~= 0
    return mob.status == 1 or (mob.claim_id and mob.claim_id ~= 0)
end

-- Main Pull Mode State Machine Tick
-- camp_mode: 'Camp' | 'Freeroam'
function PullMode.tick(opts)
    if not PullState.is_enabled() then return false end

    opts = opts or {}
    local camp_mode = opts.camp_mode or 'Camp'
    local player = windower.ffxi.get_player()
    local me = windower.ffxi.get_mob_by_target('me')
    if not player or not me then return false end

    -- Incapacitated guard
    if (player.vitals and player.vitals.hp == 0) or player.status == 2 or player.status == 3 then
        windower.ffxi.run(false)
        PullState.transition(S.PULL_FAILED)
        return true
    end

    -- Healer trust dead guard (from Batch A)
    local ok_guard, trust_guard = pcall(require, 'Logic/Party/BatchATrustGuard')
    if ok_guard and trust_guard and not trust_guard.can_pull_or_engage_new() then
        if PullState.get_state() == S.IDLE or PullState.get_state() == S.SELECT_TARGET then
            return false
        end
    end

    local st = PullState.get_state()

    -- 1. IDLE -> Retain camp origin & move to SELECT_TARGET
    if st == S.IDLE then
        local origin = opts.camp_origin or { x = me.x, y = me.y, z = me.z }
        PullState.record_camp_origin(origin.x, origin.y, origin.z)
        PullState.transition(S.SELECT_TARGET)
        return true
    end

    -- 2. SELECT_TARGET -> Lock one valid mob
    if st == S.SELECT_TARGET then
        local mob = opts.pick_target_fn and opts.pick_target_fn() or windower.ffxi.get_mob_by_target('t')
        if not mob or not mob.valid_target or not mob.is_npc or (mob.hpp or 0) <= 0 then
            return false
        end
        PullState.data.target_id    = mob.id
        PullState.data.target_index = mob.index
        PullState.data.pull_method  = PullMode.select_pull_method(player.main_job, player.sub_job)
        windower.ffxi.set_target(mob.index)
        PullState.transition(S.APPROACH_PULL)
        return true
    end

    local mob = PullState.data.target_index and windower.ffxi.get_mob_by_index(PullState.data.target_index) or nil
    if not mob or not mob.valid_target or (mob.hpp or 0) <= 0 then
        windower.ffxi.run(false)
        PullState.transition(S.PULL_FAILED)
        return true
    end

    -- 3. APPROACH_PULL -> Move into permitted pull distance (20y / 17y / melee)
    if st == S.APPROACH_PULL then
        local method = PullState.data.pull_method or PullMode.select_pull_method(player.main_job, player.sub_job)
        local d = dist_2d(me.x, me.y, mob.x, mob.y)
        if d > method.max_range then
            move_toward(mob.x, mob.y, method.max_range - 0.5)
        else
            windower.ffxi.run(false)
            PullState.transition(S.EXECUTE_PULL)
        end
        return true
    end

    -- 4. EXECUTE_PULL -> Fire pull action once & confirm aggro
    if st == S.EXECUTE_PULL then
        local now = os.clock()
        local method = PullState.data.pull_method
        if PullState.data.pull_sent_at == 0 then
            if method and method.cmd then
                windower.ffxi.turn(math.atan2(mob.y - me.y, mob.x - me.x))
                windower.send_command(method.cmd)
                PullState.data.pull_sent_at = now
            else
                PullState.transition(S.PULL_FAILED)
            end
            return true
        end

        if is_mob_aggroed(mob) then
            if camp_mode == 'Camp' then
                PullState.transition(S.RETURN_TO_CAMP)
            else
                PullState.transition(S.ENGAGE)
            end
            return true
        end

        -- Timeout if pull didn't register within 3.5s
        if (now - PullState.data.pull_sent_at) > 3.5 then
            PullState.data.pull_sent_at = 0
            PullState.data.retry_count = PullState.data.retry_count + 1
            if PullState.data.retry_count > PullState.data.MAX_RETRIES then
                PullState.transition(S.PULL_FAILED)
            else
                PullState.transition(S.APPROACH_PULL)
            end
        end
        return true
    end

    -- 5. RETURN_TO_CAMP -> Mandatory in Camp Mode (do not engage prematurely)
    if st == S.RETURN_TO_CAMP then
        local origin = PullState.data.camp_origin
        if not origin then
            PullState.transition(S.PULL_FAILED)
            return true
        end
        local arrived_origin = move_toward(origin.x, origin.y, 1.5)
        if arrived_origin then
            PullState.transition(S.WAIT_FOR_MOB)
        end
        return true
    end

    -- 6. WAIT_FOR_MOB -> Measure MOB-TO-ORIGIN distance <= 5.0 yalms (never mob-to-player)
    if st == S.WAIT_FOR_MOB then
        local origin = PullState.data.camp_origin
        if not origin then
            PullState.transition(S.PULL_FAILED)
            return true
        end
        -- Hold player near origin while waiting
        move_toward(origin.x, origin.y, 1.8)

        local mob_to_origin = dist_2d(mob.x, mob.y, origin.x, origin.y)
        if mob_to_origin <= PullState.data.ARRIVAL_RADIUS then
            windower.ffxi.run(false)
            PullState.transition(S.POSITION_FOR_COMBAT)
        elseif (os.clock() - PullState.data.state_entered_at) > 25.0 then
            -- Mob stuck or reset before reaching camp
            PullState.transition(S.PULL_FAILED)
        end
        return true
    end

    -- 7. POSITION_FOR_COMBAT -> Move to job-specific combat position after mob arrives
    if st == S.POSITION_FOR_COMBAT then
        local origin = PullState.data.camp_origin
        -- Re-verify mob hasn't wandered outside 5-yalm arrival radius before engagement
        if origin and dist_2d(mob.x, mob.y, origin.x, origin.y) > (PullState.data.ARRIVAL_RADIUS + 2.0) then
            PullState.transition(S.WAIT_FOR_MOB)
            return true
        end

        local dest_x, dest_y, desired_dist = PullMode.compute_combat_destination(
            mob, me, player.main_job, opts.ranged_ws_mode, opts.configured_ranged_dist
        )
        local d_mob = dist_2d(me.x, me.y, mob.x, mob.y)
        if math.abs(d_mob - desired_dist) <= 1.2 then
            windower.ffxi.run(false)
            PullState.transition(S.ENGAGE)
        else
            move_toward(dest_x, dest_y, desired_dist)
        end
        return true
    end

    -- 8. ENGAGE -> Hand off to normal combat behavior
    if st == S.ENGAGE then
        windower.ffxi.run(false)
        if player.status ~= 1 then
            windower.send_command('input /attack <t>')
        end
        PullState.reset()
        return false
    end

    -- 9. PULL_FAILED -> Safe reset without blind spam
    if st == S.PULL_FAILED then
        windower.ffxi.run(false)
        PullState.reset()
        return false
    end

    return false
end

return PullMode
