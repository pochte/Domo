-- ============================================================================
-- BATCH A: Utsusemi Fix (Shadow Detection & Ni -> Ichi Fallback)
-- ============================================================================

local BatchAUtsu = {}

local SHADOW_BUFF_IDS = {
    [66]  = 1,
    [444] = 2,
    [445] = 3,
    [446] = 4,
}

function BatchAUtsu.get_shadow_count()
    local player = windower.ffxi.get_player()
    if not player or not player.buffs then return 0 end
    local max_shadows = 0
    for _, buff_id in ipairs(player.buffs) do
        local count = SHADOW_BUFF_IDS[buff_id]
        if count and count > max_shadows then
            max_shadows = count
        end
    end
    return max_shadows
end

function BatchAUtsu.has_nin_sub_or_main()
    local player = windower.ffxi.get_player()
    if not player then return false end
    return player.main_job == 'NIN' or player.sub_job == 'NIN'
end

function BatchAUtsu.try_cast_utsusemi(min_shadows_threshold)
    if not BatchAUtsu.has_nin_sub_or_main() then
        return false
    end
    local threshold = min_shadows_threshold or 1
    local current_shadows = BatchAUtsu.get_shadow_count()
    if current_shadows > threshold then
        return false
    end

    local recasts = windower.ffxi.get_spell_recasts()
    if not recasts then return false end

    local ni_recast   = recasts[339] or 999
    local ichi_recast = recasts[338] or 999

    if ni_recast == 0 then
        windower.send_command('input /ma "Utsusemi: Ni" <me>')
        return true
    elseif ichi_recast == 0 and current_shadows == 0 then
        windower.send_command('input /ma "Utsusemi: Ichi" <me>')
        return true
    end

    return false
end

return BatchAUtsu
