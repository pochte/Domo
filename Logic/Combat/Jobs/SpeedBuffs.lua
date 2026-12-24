-- Manual movement-speed utilities. These are button-triggered only; they do not
-- participate in the automatic combat rotation and work with Domo stopped.
local function player()
    return windower.ffxi.get_player()
end

local function busy()
    local p = player()
    return not p or isCasting or (tonumber(isBusy) or 0) > 0
end

local function known_spell(name)
    local spell = res.spells:with('en', name)
    if not spell then return nil end
    local known = windower.ffxi.get_spells()
    if not known or not known[spell.id] then return nil end
    local recasts = windower.ffxi.get_spell_recasts() or {}
    if (recasts[spell.id] or 0) > 0 then return nil end
    return spell
end

local function known_ability(name)
    local ability = res.job_abilities:with('en', name)
    if not ability then return nil end
    local recasts = windower.ffxi.get_ability_recasts() or {}
    local key = ability.recast_id or ability.id
    if (recasts[key] or 0) > 0 then return nil end
    return ability
end

function Domo_Speed_BRD()
    local p = player()
    if not p or p.main_job ~= 'BRD' then
        windower.add_to_chat(167, '[Domo] Mazurka requires BRD as your main job.')
        return false
    end
    if busy() then
        windower.add_to_chat(167, '[Domo] Mazurka skipped: character is busy.')
        return false
    end
    local spell = known_spell('Raptor Mazurka') or known_spell('Chocobo Mazurka')
    if not spell then
        windower.add_to_chat(167, '[Domo] No available Mazurka (not learned or on recast).')
        return false
    end
    windower.send_command('input /ma "' .. spell.en .. '" <me>')
    return true
end

function Domo_Speed_DNC()
    local p = player()
    if not p or p.main_job ~= 'DNC' then
        windower.add_to_chat(167, '[Domo] Chocobo Jig II requires DNC as your main job.')
        return false
    end
    if busy() then
        windower.add_to_chat(167, '[Domo] Chocobo Jig II skipped: character is busy.')
        return false
    end
    local ability = known_ability('Chocobo Jig II')
    if not ability then
        windower.add_to_chat(167, '[Domo] Chocobo Jig II is not available or is on recast.')
        return false
    end
    windower.send_command('input /ja "Chocobo Jig II" <me>')
    return true
end

local smn_speed_running = false
function Domo_Speed_SMN()
    local p = player()
    if not p or p.main_job ~= 'SMN' then
        windower.add_to_chat(167, '[Domo] Fleet Wind requires SMN as your main job.')
        return false
    end
    if smn_speed_running then return false end
    if busy() then
        windower.add_to_chat(167, '[Domo] Fleet Wind skipped: character is busy.')
        return false
    end
    local garuda = known_spell('Garuda')
    local pact = res.job_abilities:with('en', 'Fleet Wind')
    local recasts = windower.ffxi.get_ability_recasts() or {}
    if not garuda or not pact then
        windower.add_to_chat(167, '[Domo] Garuda or Fleet Wind is unavailable.')
        return false
    end
    if (recasts[174] or 0) > 0 then
        windower.add_to_chat(167, '[Domo] Fleet Wind is on Blood Pact: Ward recast.')
        return false
    end
    if pact.mp_cost and (p.vitals.mp or 0) < pact.mp_cost then
        windower.add_to_chat(167, '[Domo] Not enough MP for Fleet Wind.')
        return false
    end
    local current_pet = windower.ffxi.get_mob_by_target('pet')
    smn_speed_running = true
    local function finish(message)
        smn_speed_running = false
        if message then windower.add_to_chat(167, '[Domo] ' .. message) end
    end
    local function summon_garuda()
        if busy() then finish('Fleet Wind cancelled: character became busy.') return end
        windower.send_command('input /ma "Garuda" <me>')
        local attempts = 0
        local function wait_for_garuda()
            attempts = attempts + 1
            local pet = windower.ffxi.get_mob_by_target('pet')
            if pet and pet.name and pet.name:lower():find('garuda', 1, true) then
                if busy() then finish('Fleet Wind cancelled: character became busy.') return end
                local now = windower.ffxi.get_ability_recasts() or {}
                if (now[174] or 0) > 0 then finish('Fleet Wind is on recast.') return end
                windower.send_command('input /pet "Fleet Wind" <me>')
                isBusy = Action_Delay
                finish()
            elseif attempts >= 20 then
                finish('Garuda did not appear; Fleet Wind was not used.')
            else
                coroutine.schedule(wait_for_garuda, 1)
            end
        end
        coroutine.schedule(wait_for_garuda, 3)
    end
    if current_pet and current_pet.name and current_pet.name:lower():find('garuda', 1, true) then
        windower.send_command('input /pet "Fleet Wind" <me>')
        isBusy = Action_Delay
        finish()
    else
        if current_pet and current_pet.name then
            windower.send_command('input /pet "Release" <me>')
            coroutine.schedule(summon_garuda, 2)
        else
            summon_garuda()
        end
    end
    return true
end
