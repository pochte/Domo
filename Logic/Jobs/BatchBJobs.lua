-- ============================================================================
-- BATCH B:
--   1. SMN Elemental Siphon Backup (summons spirit of the day -> Siphon -> release)
--   2. RDM Convert Toggle ('Idle Only' | 'Safe' | 'Whenever') with Stoneskin
--      & Utsusemi (when /NIN) pre-cast protection
--   3. COR One-Shot Bolter's Roll (Double-Up ONLY, no Snake Eye/Crooked Cards)
-- ============================================================================

local BatchBJobs = {}

-- ----------------------------------------------------------------------------
-- 1. SMN Elemental Siphon Backup
-- ----------------------------------------------------------------------------
local DAY_TO_SPIRIT = {
    [0] = 'Fire Spirit',     -- Firesday
    [1] = 'Earth Spirit',    -- Earthsday
    [2] = 'Water Spirit',    -- Watersday
    [3] = 'Wind Spirit',     -- Windsday
    [4] = 'Ice Spirit',      -- Iceday
    [5] = 'Thunder Spirit',  -- Lightningsday
    [6] = 'Light Spirit',    -- Lightsday
    [7] = 'Dark Spirit',     -- Darksday
}

function BatchBJobs.try_smn_elemental_siphon(mp_threshold_pct)
    local player = windower.ffxi.get_player()
    if not player or player.main_job ~= 'SMN' then return false end

    local threshold = mp_threshold_pct or 50
    if not player.vitals or (player.vitals.mpp or 100) > threshold then
        return false
    end

    local abil_recasts = windower.ffxi.get_ability_recasts()
    -- Elemental Siphon ability recast ID = 175
    if not abil_recasts or (abil_recasts[175] or 999) > 0 then
        return false
    end

    local pet = windower.ffxi.get_mob_by_target('pet')
    if pet and pet.valid_target and pet.name and pet.name:find('Spirit') then
        windower.send_command('input /ja "Elemental Siphon" <me>')
        return true
    elseif not pet or not pet.valid_target then
        local info = windower.ffxi.get_info()
        local day_id = info and info.day or 0
        local spirit = DAY_TO_SPIRIT[day_id] or 'Light Spirit'
        windower.send_command('input /ma "' .. spirit .. '" <me>')
        return true
    end

    return false
end

-- ----------------------------------------------------------------------------
-- 2. RDM Convert Toggle ('Idle Only' | 'Safe' | 'Whenever')
-- ----------------------------------------------------------------------------
BatchBJobs.rdm_convert_mode = 'Safe' -- 'Idle Only' | 'Safe' | 'Whenever'

function BatchBJobs.cycle_rdm_convert_mode()
    local order = { 'Idle Only', 'Safe', 'Whenever' }
    for i, m in ipairs(order) do
        if m == BatchBJobs.rdm_convert_mode then
            BatchBJobs.rdm_convert_mode = order[(i % #order) + 1]
            return BatchBJobs.rdm_convert_mode
        end
    end
    BatchBJobs.rdm_convert_mode = 'Safe'
    return 'Safe'
end

local function has_buff(buff_id)
    local player = windower.ffxi.get_player()
    if not player or not player.buffs then return false end
    for _, id in ipairs(player.buffs) do
        if id == buff_id then return true end
    end
    return false
end

function BatchBJobs.try_rdm_convert(in_combat, trigger_mpp)
    local player = windower.ffxi.get_player()
    if not player or player.main_job ~= 'RDM' or not player.vitals then
        return false
    end

    local low_mpp = trigger_mpp or 20
    if (player.vitals.mpp or 100) > low_mpp then
        return false
    end

    local abil_recasts = windower.ffxi.get_ability_recasts()
    -- Convert ability recast ID = 49
    if not abil_recasts or (abil_recasts[49] or 999) > 0 then
        return false
    end

    local mode = BatchBJobs.rdm_convert_mode
    if mode == 'Idle Only' and in_combat then
        return false
    end

    if mode == 'Safe' then
        -- Must have enough HP (or Stoneskin/shadows) so Convert does not leave HP critically lethal
        if (player.vitals.hp or 0) < 450 then
            return false
        end
    end

    local spell_recasts = windower.ffxi.get_spell_recasts() or {}

    -- Pre-cast Stoneskin (buff ID 37, spell ID 54) before Convert
    if not has_buff(37) and (spell_recasts[54] or 999) == 0 and (player.vitals.mp or 0) >= 29 then
        windower.send_command('input /ma "Stoneskin" <me>')
        return true
    end

    -- Pre-cast Utsusemi if subbing NIN (Copy Image IDs: 66, 444, 445, 446)
    if player.sub_job == 'NIN' then
        local has_shadows = has_buff(66) or has_buff(444) or has_buff(445) or has_buff(446)
        if not has_shadows then
            if (spell_recasts[339] or 999) == 0 then
                windower.send_command('input /ma "Utsusemi: Ni" <me>')
                return true
            elseif (spell_recasts[338] or 999) == 0 then
                windower.send_command('input /ma "Utsusemi: Ichi" <me>')
                return true
            end
        end
    end

    windower.send_command('input /ja "Convert" <me>')
    return true
end

-- ----------------------------------------------------------------------------
-- 3. COR One-Shot Bolter's Roll (Double-Up ONLY; no Snake Eye / Crooked Cards)
-- ----------------------------------------------------------------------------
BatchBJobs.bolters_oneshot_active = false
BatchBJobs.bolters_current_value  = 0

function BatchBJobs.trigger_bolters_oneshot()
    local player = windower.ffxi.get_player()
    if not player or (player.main_job ~= 'COR' and player.sub_job ~= 'COR') then
        return false
    end
    local recasts = windower.ffxi.get_ability_recasts() or {}
    -- Phantom Roll recast ID = 193
    if (recasts[193] or 999) == 0 then
        BatchBJobs.bolters_oneshot_active = true
        BatchBJobs.bolters_current_value  = 0
        windower.send_command('input /ja "Bolter\'s Roll" <me>')
        return true
    end
    return false
end

-- Call when roll packet/chat updates Bolter's Roll total (Lucky = 3, Unlucky = 9)
function BatchBJobs.on_bolters_roll_value(total)
    if not BatchBJobs.bolters_oneshot_active then return false end
    BatchBJobs.bolters_current_value = total

    -- Stop if Lucky (3), 11, or high safe roll (>= 8 and ~= 9)
    if total == 3 or total == 11 or (total >= 8 and total ~= 9) or total > 11 then
        BatchBJobs.bolters_oneshot_active = false
        return false
    end

    -- Double-Up ONLY (recast ID 194) - strictly NO Snake Eye or Crooked Cards
    local recasts = windower.ffxi.get_ability_recasts() or {}
    if (recasts[194] or 999) == 0 then
        windower.send_command('input /ja "Double-Up" <me>')
        return true
    end

    BatchBJobs.bolters_oneshot_active = false
    return false
end

return BatchBJobs
