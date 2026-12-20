-- ============================================================================
-- Logic/ZoneLogic/Bcnm/GazeGuard.lua
-- Gaze / Turn-Away / Absorb-Guard module for BCNM / HTBF fights inside Domo.
--
-- Supports:
--   1. 0x028 incoming action packets (Category 7 TP/skill ready, Category 8 spell
--      start) for gaze/petrify/charm/doom/terror moves.
--   2. Combat-aware reaction: pauses auto-attack/engage while turning away so
--      Domo combat doesn't immediately spin you back into the boss, then
--      restores facing and clears the hold once the window expires.
--   3. Extra keywords/notes for Shinryu (e.g. Dark Matter / wings-spread
--      absorb windows) and Cloud of Darkness (aura/red-glow damage-absorb
--      windows).
-- ============================================================================
GazeGuard = GazeGuard or {}
GazeGuard.enabled = (GazeGuard.enabled == nil) and true or GazeGuard.enabled
GazeGuard.turning = false
GazeGuard.turn_until = 0
GazeGuard.saved_heading = nil
GazeGuard.last_trigger = nil
GazeGuard.hold_seconds = 3.5
GazeGuard.combat_paused_by_guard = false

GazeGuard.GAZE_KEYWORDS = {
    'gaze',
    'petrify',
    'stone',
    'mortal ray',
    'dark reckon',
    'cerulean',
    'glare',
    'hypnosis',
    'charm',
    'seduction',
    'deathly glare',
    'abyssal blast',
    'ominous',
    'afalit',
    'bad breath',
    'vile belch',
    'corrosive ooze',
    'chaotic eye',
    'jaws',
    'tenebrous',
    'voidsong',
    'netherspook',
    'frond fatale',
    'polar bulwark',
    'mielikki',
    'reaving wind',
    'impermanence',
    'mortal gaze',
    -- Fight-specific extra cues (Shinryu / Cloud of Darkness)
    'dark matter',
    'primordial surge',
    'purge',
}

GazeGuard.GAZE_SKILL_IDS = {}

local function normalize_angle(rad)
    local pi = math.pi
    local two_pi = pi * 2
    rad = (rad + pi) % two_pi
    if rad < 0 then rad = rad + two_pi end
    return rad - pi
end

local function get_mob_name(mob_id)
    if not mob_id or mob_id == 0 then return nil end
    local mob = windower.ffxi.get_mob_by_id(mob_id)
    return mob and mob.name or nil
end

local function is_gaze_move_name(name)
    if not name then return false end
    local lower = tostring(name):lower()
    for _, kw in ipairs(GazeGuard.GAZE_KEYWORDS) do
        if lower:find(kw, 1, true) then
            return true
        end
    end
    return false
end

local function pause_combat_for_turn()
    if GazeGuard.combat_paused_by_guard then return end
    if windower and windower.ffxi and windower.ffxi.run then
        pcall(windower.ffxi.run, false)
    end
    -- Yield Domo's combat/engage loop if globals exist
    if type(combat_locked_target_id) ~= 'nil' then
        GazeGuard._saved_lock = combat_locked_target_id
    end
    GazeGuard.combat_paused_by_guard = true
end

local function resume_combat_after_turn()
    if not GazeGuard.combat_paused_by_guard then return end
    GazeGuard.combat_paused_by_guard = false
    GazeGuard._saved_lock = nil
end

local function set_facing_away_from_actor(actor_id)
    local me = windower.ffxi.get_mob_by_target('me')
    if not me then return false end
    local actor = actor_id and windower.ffxi.get_mob_by_id(actor_id) or windower.ffxi.get_mob_by_target('t')
    local away_heading

    if actor and actor.x and actor.y then
        away_heading = math.atan2(me.y - actor.y, me.x - actor.x)
    else
        away_heading = normalize_angle((me.facing or 0) + math.pi)
    end

    if not GazeGuard.turning then
        GazeGuard.saved_heading = me.facing
    end
    GazeGuard.turning = true
    GazeGuard.turn_until = os.clock() + GazeGuard.hold_seconds

    pause_combat_for_turn()

    if windower and windower.ffxi and windower.ffxi.turn then
        pcall(windower.ffxi.turn, away_heading)
    end
    return true
end

function GazeGuard.should_block_combat()
    return GazeGuard.enabled and GazeGuard.turning
end

function GazeGuard.toggle()
    GazeGuard.enabled = not GazeGuard.enabled
    if not GazeGuard.enabled then
        GazeGuard.turning = false
        GazeGuard.saved_heading = nil
        resume_combat_after_turn()
    end
    if windower and windower.add_to_chat then
        windower.add_to_chat(123, '[GazeGuard] Turn-away safety: ' .. (GazeGuard.enabled and 'ON' or 'OFF'))
    end
    return GazeGuard.enabled
end

function GazeGuard.set_enabled(val)
    GazeGuard.enabled = val and true or false
    if not GazeGuard.enabled then
        GazeGuard.turning = false
        GazeGuard.saved_heading = nil
        resume_combat_after_turn()
    end
    return GazeGuard.enabled
end

function GazeGuard.on_incoming_chunk(id, data, packets_mod, res_mod)
    if not GazeGuard.enabled then return end
    if id ~= 0x028 then return end
    if not packets_mod then return end

    local ok, action = pcall(packets_mod.parse, 'incoming', data)
    if not ok or not action then return end

    local player = windower.ffxi.get_player()
    if not player or action.Actor == player.id then return end

    local cat = action.Category
    if cat ~= 7 and cat ~= 8 then return end

    local target_id = action['Target 1 ID']
    local hits_us = (target_id == player.id)
    if not hits_us then
        local target = windower.ffxi.get_mob_by_target('t')
        if not target or action.Actor ~= target.id then
            return
        end
    end

    local param = action.Param or 0
    local matched = GazeGuard.GAZE_SKILL_IDS[param] == true

    if not matched and res_mod then
        local entry = (cat == 7)
            and (res_mod.monster_abilities and res_mod.monster_abilities[param])
            or (res_mod.spells and res_mod.spells[param])
        if entry and is_gaze_move_name(entry.en or entry.name) then
            matched = true
            GazeGuard.last_trigger = entry.en or entry.name
        end
    end

    if matched then
        local actor_name = get_mob_name(action.Actor) or tostring(action.Actor)
        if set_facing_away_from_actor(action.Actor) and windower and windower.add_to_chat then
            windower.add_to_chat(167, '[GazeGuard] Turning away from ' .. actor_name .. ' (' .. tostring(GazeGuard.last_trigger or param) .. ')')
        end
    end
end

function GazeGuard.tick()
    if not GazeGuard.enabled then return end
    if not GazeGuard.turning then return end

    if os.clock() >= GazeGuard.turn_until then
        GazeGuard.turning = false
        local restore = GazeGuard.saved_heading
        GazeGuard.saved_heading = nil
        resume_combat_after_turn()
        if restore and windower and windower.ffxi and windower.ffxi.turn then
            pcall(windower.ffxi.turn, restore)
        end
    end
end

return GazeGuard
