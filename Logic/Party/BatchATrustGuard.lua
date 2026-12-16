-- ============================================================================
-- BATCH A: Healer-Trust Death Pull Stop & Pharmacy Party-Miss Handler
-- ============================================================================

local BatchATrustGuard = {}

local HEALER_TRUST_NAMES = {
    ['monberaux']       = true,
    ['apururu (uc)']    = true,
    ['yoran-oran (uc)'] = true,
    ['pieuje (uc)']     = true,
    ['cherukiki']       = true,
    ['kupipi']          = true,
    ['mihli aliapoh']   = true,
    ['ferreous coffin'] = true,
    ['karaha-baruha']   = true,
    ['ingrid ii']       = true,
    ['ygnas']           = true,
}

BatchATrustGuard.state = {
    healer_trust_dead     = false,
    expected_healer_trust = nil,
}

function BatchATrustGuard.record_summoned_trust(trust_name)
    if not trust_name then return end
    if HEALER_TRUST_NAMES[trust_name:lower()] then
        BatchATrustGuard.state.expected_healer_trust = trust_name
        BatchATrustGuard.state.healer_trust_dead = false
    end
end

function BatchATrustGuard.check_healer_trust_alive()
    local expected = BatchATrustGuard.state.expected_healer_trust
    if not expected then
        BatchATrustGuard.state.healer_trust_dead = false
        return true
    end

    local party = windower.ffxi.get_party()
    if not party then return true end

    for i = 1, 5 do
        local m = party['p' .. i]
        if m and m.name and m.name:lower() == expected:lower() then
            if (m.hp or 0) > 0 then
                BatchATrustGuard.state.healer_trust_dead = false
                return true
            end
        end
    end

    BatchATrustGuard.state.healer_trust_dead = true
    return false
end

function BatchATrustGuard.can_pull_or_engage_new()
    if not BatchATrustGuard.check_healer_trust_alive() then
        return false
    end
    return true
end

function BatchATrustGuard.on_party_debuff_detected(debuff_name, affected_member_names, pharmacy_module)
    if not debuff_name or not affected_member_names or #affected_member_names == 0 then
        return false
    end
    if pharmacy_module and pharmacy_module.trigger_party_na then
        return pharmacy_module.trigger_party_na(debuff_name, affected_member_names, true)
    end
    return false
end

return BatchATrustGuard
