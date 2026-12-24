-- EXPERIMENTAL / NOT LOADED BY DOMO.
-- This prototype uses guessed timing and is not authoritative.
-- Active skillchain state comes from Logic/Combat/skillchain.lua.

-- ============================================================================
-- BATCH B: 6 Weapon Skill Modes
-- Modes:
--   1. Party Chain  : Coordinates openers & closers across party members
--   2. Opener Only  : Only fires a WS when NO skillchain window is open
--   3. Closer Only  : Only fires a WS when an active skillchain window IS open
--   4. Follow Chain : Follows party leader / previous WS to extend chains
--   5. Spam         : Fires WS immediately at >= 1000 TP (chains if convenient)
--   6. Silent       : Only fires WS outside of any skillchain window so it
--                     never interrupts another player's chain
-- ============================================================================
local BatchAWSMode = {}
BatchAWSMode.MODES = {
    'Party Chain',
    'Opener Only',
    'Closer Only',
    'Follow Chain',
    'Spam',
    'Silent',
}
BatchAWSMode.state = {
    mode            = 'Party Chain',
    sc_window_open  = false,
    sc_opened_time  = 0,
    last_ws_sender  = nil,
}
function BatchAWSMode.set_mode(new_mode)
    if not new_mode then return false end
    for _, m in ipairs(BatchAWSMode.MODES) do
        if m:lower() == new_mode:lower() then
            BatchAWSMode.state.mode = m
            return true
        end
    end
    return false
end
function BatchAWSMode.cycle_mode()
    local cur = BatchAWSMode.state.mode
    for i, m in ipairs(BatchAWSMode.MODES) do
        if m == cur then
            BatchAWSMode.state.mode = BatchAWSMode.MODES[(i % #BatchAWSMode.MODES) + 1]
            return BatchAWSMode.state.mode
        end
    end
    BatchAWSMode.state.mode = 'Party Chain'
    return 'Party Chain'
end
function BatchAWSMode.on_party_ws(sender_name)
    BatchAWSMode.state.sc_window_open = true
    BatchAWSMode.state.sc_opened_time = os.clock()
    BatchAWSMode.state.last_ws_sender = sender_name
end
function BatchAWSMode.is_sc_window_active()
    if not BatchAWSMode.state.sc_window_open then
        return false
    end
    local elapsed = os.clock() - BatchAWSMode.state.sc_opened_time
    -- FFXI skillchain window opens ~3s after WS and closes around ~8-10s
    if elapsed > 9.5 then
        BatchAWSMode.state.sc_window_open = false
        return false
    end
    return true
end
function BatchAWSMode.is_sc_closing_window_ready()
    if not BatchAWSMode.is_sc_window_active() then
        return false
    end
    local elapsed = os.clock() - BatchAWSMode.state.sc_opened_time
    return elapsed >= 2.8 and elapsed <= 8.5
end
-- Decides whether the player should execute a Weapon Skill right now
function BatchAWSMode.can_use_ws(tp, is_party_leader, has_matching_closer)
    if (tp or 0) < 1000 then
        return false
    end
    local mode = BatchAWSMode.state.mode
    local window_active = BatchAWSMode.is_sc_window_active()
    local ready_to_close = BatchAWSMode.is_sc_closing_window_ready()
    if mode == 'Spam' then
        return true
    elseif mode == 'Silent' then
        -- Never WS while a skillchain window is active so we don't interrupt others
        return not window_active
    elseif mode == 'Opener Only' then
        return not window_active
    elseif mode == 'Closer Only' then
        return ready_to_close
    elseif mode == 'Follow Chain' then
        return ready_to_close
    elseif mode == 'Party Chain' then
        if is_party_leader then
            return not window_active
        else
            return ready_to_close and (has_matching_closer ~= false)
        end
    end
    return true
end
return BatchAWSMode
