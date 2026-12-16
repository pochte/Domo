-- ============================================================================
-- BATCH D: Logic/Targeting/PullState.lua
-- Explicit Pull Mode State Machine (Pull Mode Blueprint Spec)
-- States:
--   IDLE -> SELECT_TARGET -> APPROACH_PULL -> EXECUTE_PULL ->
--   RETURN_TO_CAMP -> WAIT_FOR_MOB -> POSITION_FOR_COMBAT -> ENGAGE
--   (plus PULL_FAILED for safe recovery without blind retries)
-- ============================================================================

local PullState = {}

PullState.STATES = {
    IDLE                = 'IDLE',
    SELECT_TARGET       = 'SELECT_TARGET',
    APPROACH_PULL       = 'APPROACH_PULL',
    EXECUTE_PULL        = 'EXECUTE_PULL',
    RETURN_TO_CAMP      = 'RETURN_TO_CAMP',
    WAIT_FOR_MOB        = 'WAIT_FOR_MOB',
    POSITION_FOR_COMBAT = 'POSITION_FOR_COMBAT',
    ENGAGE              = 'ENGAGE',
    PULL_FAILED         = 'PULL_FAILED',
}

PullState.data = {
    enabled          = false,
    state            = 'IDLE',
    target_id        = nil,
    target_index     = nil,
    camp_origin      = nil,   -- { x = ..., y = ..., z = ..., zone = ... }
    pull_method      = nil,   -- { action = ..., cmd = ..., max_range = ... }
    state_entered_at = 0,
    pull_sent_at     = 0,
    retry_count      = 0,
    MAX_RETRIES      = 1,
    ARRIVAL_RADIUS   = 5.0,   -- Non-negotiable: mob <= 5 yalms from camp origin
}

function PullState.is_enabled()
    return PullState.data.enabled == true
end

function PullState.set_enabled(val)
    PullState.data.enabled = (val == true)
    if not PullState.data.enabled then
        PullState.reset()
    end
    return PullState.data.enabled
end

function PullState.toggle()
    return PullState.set_enabled(not PullState.data.enabled)
end

function PullState.get_state()
    return PullState.data.state
end

function PullState.transition(new_state)
    PullState.data.state = new_state
    PullState.data.state_entered_at = os.clock()
end

function PullState.reset()
    PullState.data.state            = PullState.STATES.IDLE
    PullState.data.target_id        = nil
    PullState.data.target_index     = nil
    PullState.data.pull_method      = nil
    PullState.data.state_entered_at = os.clock()
    PullState.data.pull_sent_at     = 0
    PullState.data.retry_count      = 0
end

-- Locks the saved camp origin for the duration of the active pull cycle
function PullState.record_camp_origin(x, y, z, zone_id)
    if PullState.data.state ~= PullState.STATES.IDLE and PullState.data.camp_origin then
        -- Never overwrite saved camp origin mid-cycle
        return PullState.data.camp_origin
    end
    PullState.data.camp_origin = {
        x    = x,
        y    = y,
        z    = z,
        zone = zone_id or (windower.ffxi.get_info() and windower.ffxi.get_info().zone) or 0,
    }
    return PullState.data.camp_origin
end

-- Returns true when movement controller must yield exclusively to Pull Mode
function PullState.is_controlling_movement()
    if not PullState.data.enabled then return false end
    local s = PullState.data.state
    return s == PullState.STATES.APPROACH_PULL
        or s == PullState.STATES.RETURN_TO_CAMP
        or s == PullState.STATES.WAIT_FOR_MOB
        or s == PullState.STATES.POSITION_FOR_COMBAT
end

return PullState
