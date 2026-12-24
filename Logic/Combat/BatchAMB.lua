-- ============================================================================
-- BATCH A: End-of-Chain Magic Burst & Caster Controls
-- ============================================================================
local BatchAMB = {}
BatchAMB.state = {
    magic_type         = 'Fire',
    high_tier_nuke     = 'MB Only',
    impact_enabled     = settings and settings.job_impact_enabled == true or false,
    sc_active          = false,
    sc_step_count      = 0,
    sc_last_time       = 0,
    sc_element         = nil,
    chain_settled      = false,
    CHAIN_SETTLE_DELAY = 1.6,
}
local ELEMENTS = { 'Fire', 'Blizzard', 'Aero', 'Stone', 'Thunder', 'Water' }
local SC_TO_ELEMENTS = {
    Liquefaction  = { 'Fire' },
    Induration    = { 'Blizzard' },
    Detonation    = { 'Aero' },
    Scission      = { 'Stone' },
    Impaction     = { 'Thunder' },
    Reverberation = { 'Water' },
    Transfixion   = { 'Light' },
    Compression   = { 'Dark' },
    Fusion        = { 'Fire', 'Light' },
    Fragmentation = { 'Thunder', 'Aero' },
    Distortion    = { 'Blizzard', 'Water' },
    Gravitation   = { 'Stone', 'Dark' },
    Light         = { 'Fire', 'Thunder', 'Aero', 'Light' },
    Darkness      = { 'Blizzard', 'Stone', 'Water', 'Dark' },
}
function BatchAMB.cycle_magic_type()
    local cur = BatchAMB.state.magic_type
    for i, el in ipairs(ELEMENTS) do
        if el == cur then
            BatchAMB.state.magic_type = ELEMENTS[(i % #ELEMENTS) + 1]
            return BatchAMB.state.magic_type
        end
    end
    BatchAMB.state.magic_type = 'Fire'
    return 'Fire'
end
function BatchAMB.toggle_high_tier_nuke()
    if BatchAMB.state.high_tier_nuke == 'MB Only' then
        BatchAMB.state.high_tier_nuke = 'Free Nuke'
    else
        BatchAMB.state.high_tier_nuke = 'MB Only'
    end
    return BatchAMB.state.high_tier_nuke
end
function BatchAMB.set_impact(value)
    BatchAMB.state.impact_enabled = value and true or false
    return BatchAMB.state.impact_enabled
end
function BatchAMB.toggle_impact()
    return BatchAMB.set_impact(not BatchAMB.state.impact_enabled)
end
function BatchAMB.on_skillchain_detected(sc_name)
    local now = os.clock()
    if not BatchAMB.state.sc_active or (now - BatchAMB.state.sc_last_time) > 8.0 then
        BatchAMB.state.sc_step_count = 1
    else
        BatchAMB.state.sc_step_count = BatchAMB.state.sc_step_count + 1
    end
    BatchAMB.state.sc_active     = true
    BatchAMB.state.sc_last_time  = now
    BatchAMB.state.sc_element    = sc_name
    BatchAMB.state.chain_settled = false
end
function BatchAMB.clear_skillchain()
    BatchAMB.state.sc_active     = false
    BatchAMB.state.sc_step_count = 0
    BatchAMB.state.sc_element    = nil
    BatchAMB.state.chain_settled = false
end
function BatchAMB.is_end_of_chain_ready()
    if not BatchAMB.state.sc_active or not BatchAMB.state.sc_element then
        return false
    end
    local elapsed = os.clock() - BatchAMB.state.sc_last_time
    if elapsed > 8.5 then
        BatchAMB.clear_skillchain()
        return false
    end
    if elapsed < BatchAMB.state.CHAIN_SETTLE_DELAY then
        return false
    end
    BatchAMB.state.chain_settled = true
    return true
end
function BatchAMB.resolve_burst_element()
    local sc = BatchAMB.state.sc_element
    local valid = sc and SC_TO_ELEMENTS[sc] or nil
    if not valid then
        return BatchAMB.state.magic_type
    end
    for _, el in ipairs(valid) do
        if el == BatchAMB.state.magic_type then
            return el
        end
    end
    return valid[1]
end
function BatchAMB.can_cast_nuke(is_burst_window)
    if BatchAMB.state.high_tier_nuke == 'MB Only' then
        return is_burst_window and BatchAMB.is_end_of_chain_ready()
    end
    return true
end
function BatchAMB.try_cast_impact(target)
    if not BatchAMB.state.impact_enabled or not target or not target.valid_target then
        return false
    end
    local recasts = windower.ffxi.get_spell_recasts()
    if recasts and (recasts[503] or 0) == 0 then
        local player = windower.ffxi.get_player()
        if player and player.vitals and player.vitals.mp >= 666 then
            windower.send_command('input /ma "Impact" <t>')
            return true
        end
    end
    return false
end
return BatchAMB
