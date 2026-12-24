-- ============================================================================
-- Logic/Combat/Jobs/BuffLogic.lua
-- Buff_Tick (SMN tick dispatch, dispel, mob-specific spells, JAs,
-- self/entrust/party buffs) & Buff_Monitor.
-- ============================================================================
local function Domo_Run_SMN_Tick()
    if current_job ~= 'SMN' or not SMN_Tick then
        return false
    end
    if Yield_Safe_Pcall then
        local ok, acted = Yield_Safe_Pcall(SMN_Tick)
        if not ok then
            if windower and windower.add_to_chat then
                windower.add_to_chat(167, '[Domo][SMN] SMN_Tick error: ' .. tostring(acted))
            end
            return false
        end
        return acted and true or false
    end
    local ok, acted = pcall(SMN_Tick)
    if not ok then
        if windower and windower.add_to_chat then
            windower.add_to_chat(167, '[Domo][SMN] SMN_Tick error: ' .. tostring(acted))
        end
        return false
    end
    return acted and true or false
end

function Buff_Tick()
    if BRD_May_Sing and not BRD_May_Sing() then
        return
    end
    if not settings.buffs_active or not active_profile then return end
    if pending_cast and os.clock() - pending_cast.sent_at > 10 then
        pending_cast = nil
    end
    if isBusy > 0 or isCasting or pending_cast then return end
    -- A skillchain or magic burst in progress goes first; buffs resume right after it.
    if Combat_Sequence_Active and Combat_Sequence_Active() then return end
    local player = windower.ffxi.get_player()
    if not player then return end
    local now = os.clock()
    Update_Job_Profile()
    -- SMN owns its avatar rotation, wards, rage pacts, Favor, and Siphon.
    if Domo_Run_SMN_Tick() then
        return
    end
    -- 1. DEBUFF LOGIC :Once per mob
    if active_profile.debuffs then
        Ensure_Debuff_Target()
        local target = windower.ffxi.get_mob_by_target('t')
        local pet = windower.ffxi.get_mob_by_target('pet')
        Geo_Refresh_Frailty_Record(target, pet)
        if target
            and target.hpp
            and target.hpp > 0
            and not Is_Blacklisted(target.name)
        then
            local mob_id = target.id or target.index or target.name
            for _, debuff in ipairs(active_profile.debuffs) do
                local names
                local target_spec
                local require_no_pet
                local use_ability_before
                local use_ability_after
                if type(debuff) == 'string' then
                    names = {debuff}
                    target_spec = '<t>'
                elseif type(debuff) == 'table' then
                    names = type(debuff.name) == 'table'
                        and debuff.name or {debuff.name}
                    target_spec = debuff.target or '<t>'
                    require_no_pet = debuff.require_no_pet
                    use_ability_before = debuff.use_ability_before
                    use_ability_after = debuff.use_ability_after
                end
                if names and names[1] then
                    local spell_key = tostring(mob_id)
                        .. ':' .. tostring(names[1])
                    local before_key = 'before:' .. spell_key
                    local pet_ok = not (require_no_pet and pet)
                    if not debuff_last_cast[spell_key] then
                        -- GEO needs a fresh Luopan for each new enemy. Preserve
                        -- a Blaze-enhanced pet; only an unbuffed pet may be
                        -- removed with Luopan-ending abilities.
                        if current_job == 'GEO'
                            and names[1] == 'Geo-Frailty'
                            and pet
                        then
                            local acted = Geo_Handle_Luopan_Before_Frailty(pet)
                            if acted then return end
                            -- A remaining pet (especially a Blaze Luopan) blocks
                            -- a new geomancy summon, but does not block other
                            -- harmless buff/maintenance work below.
                            pet_ok = false
                        end
                        if pet_ok then
                        -- Run any setup ability once for this mob. Blaze is
                        -- optional: if unavailable, Geo-Frailty still proceeds.
                        if use_ability_before
                            and not debuff_last_cast[before_key]
                            and Can_Cast_Ability(use_ability_before)
                        then
                            Cast_Ability(use_ability_before)
                            if current_job == 'GEO'
                                and (use_ability_before == 'Blaze of Glory'
                                    or use_ability_before == 'Bolster')
                            then
                                geo_blaze_pending = true
                                geo_blaze_pending_since = os.clock()
                            end
                            debuff_last_cast[before_key] = os.clock()
                            return
                        end
                        local fired = false
                        for _, name in ipairs(names) do
                            local spell = res.spells:with('name', name)
                            if spell and Cast_Spell_On(name, target_spec) then
                                local cast_time = os.clock()
                                -- Cache this only after the incoming action confirms success.
                                pending_cast = {
                                    store = debuff_last_cast,
                                    key = spell_key,
                                    spell_id = spell.id,
                                    sent_at = cast_time,
                                    geo_summon = current_job == 'GEO'
                                        and name == 'Geo-Frailty',
                                    geo_blaze = current_job == 'GEO'
                                        and name == 'Geo-Frailty'
                                        and geo_blaze_pending,
                                }
                                if current_job == 'GEO' and name == 'Geo-Frailty' then
                                    geo_blaze_pending = false
                                    geo_blaze_pending_since = nil
                                end
                                if use_ability_after then
                                    Schedule_Follow_Up(
                                        use_ability_after,
                                        require_no_pet or current_job == 'GEO'
                                    )
                                end
                                fired = true
                                break
                            end
                            local ability = res.job_abilities:with('name', name)
                            if ability and Cast_Ability_On(name, target_spec) then
                                debuff_last_cast[spell_key] = os.clock()
                                if use_ability_after then
                                    local follow_up = use_ability_after
                                    coroutine.schedule(function()
                                        coroutine.sleep(2.5)
                                        if Can_Cast_Ability(follow_up) then
                                            Cast_Ability(follow_up)
                                        end
                                    end, 0)
                                end
                                fired = true
                                break
                            end
                        end
                        if fired then return end
                        end -- pet_ok
                    end
                end
            end
        end
    end
    -- DISPEL
    if active_profile.dispel then
        local dispel_cfg = active_profile.dispel
        local dispel_ok = true
        if dispel_cfg.require_buff and not buffactive[dispel_cfg.require_buff] then
            dispel_ok = false
        end
        local last = dispel_last_cast[dispel_cfg.spell]
        local interval = dispel_cfg.interval or 20
        if dispel_ok and (not last or now - last >= interval) then
            local target = windower.ffxi.get_mob_by_target('t')
            if target
                and target.name
                and target.hpp
                and target.hpp > 0
                and not Is_Blacklisted(target.name)
                and Is_Dispel_Whitelisted(target.name)
            then
                local spell = res.spells:with('name', dispel_cfg.spell)
                if spell and Cast_Spell_On(dispel_cfg.spell, '<t>') then
                    windower.add_to_chat(207, '[Domo] Safety-cast ' .. dispel_cfg.spell .. ' on ' .. target.name .. '.')
                    pending_cast = {
                        store = dispel_last_cast,
                        key = dispel_cfg.spell,
                        spell_id = spell.id,
                        sent_at = now,
                    }
                    return
                end
            end
        end
    end
    -- MOB-SPECIFIC SPELLS
    if active_profile.mob_spells then
        local target = windower.ffxi.get_mob_by_target('t')
        if target and target.name and target.hpp and target.hpp > 0 then
            for _, entry in ipairs(active_profile.mob_spells) do
                if string.lower(target.name) == string.lower(entry.mob_name) then
                    local names = type(entry.names) == 'table' and entry.names or {entry.names}
                    local key = 'mobspell:' .. entry.mob_name .. ':' .. names[1]
                    local last = mob_spell_last_cast[key]
                    local interval = entry.interval or 1
                    if not last or now - last >= interval then
                        for _, name in ipairs(names) do
                            local spell = res.spells:with('name', name)
                            if spell and Cast_Spell_On(name, entry.target or '<t>') then
                                pending_cast = {
                                    store = mob_spell_last_cast,
                                    key = key,
                                    spell_id = spell.id,
                                    sent_at = now,
                                }
                                return
                            end
                        end
                    end
                end
            end
        end
    end
    --JOB ABILITIES
    for _, ability_name in ipairs(active_profile.job_abilities or {}) do
        if Can_Cast_Ability(ability_name) then
            Cast_Ability(ability_name)
            return
        end
    end
    -- SELF BUFFS
    -- Supports:
    --   { name = 'Boost-STR', interval = 3 }
    --   { name = 'Reraise IV', fallback = 'Reraise III', interval = 60 }
    --   { name = { 'Aurorastorm II', 'Aurorastorm' }, interval = 3.2 }
    -- Prefer buffs that are not currently active, then fall back to timer refreshes.
    -- Entrust still blocks self-buffs (same as before).
    if not Has_Buff_Named('Entrust') then
        local due = {}
        for _, buff in ipairs(active_profile.self_buffs or {}) do
            local names
            if type(buff.name) == 'table' then
                names = buff.name
            elseif buff.fallback then
                names = { buff.name, buff.fallback }
            else
                names = { buff.name }
            end
            local key = names[1]
            local interval = (buff.interval or 20) * 60
            local last = self_buff_last_cast[key]
            local buff_ok = true
            if buff.require_buff and not buffactive[buff.require_buff] then
                buff_ok = false
            end
            if buff_ok and (not last or now - last >= interval) then
                -- If any variant of this buff is already on us, treat as refresh-only.
                local already = false
                for _, name in ipairs(names) do
                    if Has_Buff_Named(name) then
                        already = true
                        break
                    end
                end
                due[#due + 1] = { names = names, key = key, missing = not already }
            end
        end
        table.sort(due, function(a, b)
            if a.missing ~= b.missing then
                return a.missing  -- missing buffs first
            end
            return false
        end)
        for _, entry in ipairs(due) do
            for _, name in ipairs(entry.names) do
                local spell = res.spells:with('name', name)
                if spell and Cast_Spell_On(name, '<me>') then
                    pending_cast = {
                        store = self_buff_last_cast,
                        key = entry.key,
                        spell_id = spell.id,
                        sent_at = now,
                    }
                    return
                end
            end
        end
    end
    -- SOFT REGEN: party members missing a little HP, but not enough for a cure.
    -- Profile:
    --   regen = { spell = 'Regen IV', fallback = 'Regen III', min_hpp = 75, max_hpp = 99, interval = 1.5, range = 20, self = true }
    if active_profile.regen then
        local rg = active_profile.regen
        local spell_names
        if type(rg.spell) == 'table' then
            spell_names = rg.spell
        elseif rg.fallback then
            spell_names = { rg.spell, rg.fallback }
        else
            spell_names = { rg.spell or 'Regen IV' }
        end
        local min_hpp = rg.min_hpp or 75
        local max_hpp = rg.max_hpp or 99
        local interval = (rg.interval or 1.5) * 60
        local range = rg.range or 20
        local include_self = rg.self ~= false
        local me_zone = windower.ffxi.get_info().zone
        local party = windower.ffxi.get_party()
        if party then
            local best
            for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
                local m = party[key]
                if m and m.name and m.hp and m.hp > 0 and m.hpp
                    and m.hpp >= min_hpp and m.hpp <= max_hpp
                    and m.zone == me_zone
                    and m.mob and m.mob.id and not m.mob.is_npc
                    and m.mob.distance and math.sqrt(m.mob.distance) <= range
                    and (include_self or key ~= 'p0')
                then
                    local cache_key = 'regen:' .. m.name
                    local last = party_buff_last_cast[cache_key]
                    if not last or now - last >= interval then
                        if not best or m.hpp < best.hpp then
                            best = { name = m.name, hpp = m.hpp, key = cache_key }
                        end
                    end
                end
            end
            if best then
                for _, spell_name in ipairs(spell_names) do
                    local spell = res.spells:with('name', spell_name)
                    local target = (best.name == player.name) and '<me>' or best.name
                    if spell and Cast_Spell_On(spell_name, target) then
                        pending_cast = {
                            store = party_buff_last_cast,
                            key = best.key,
                            spell_id = spell.id,
                            sent_at = now,
                        }
                        return
                    end
                end
            end
        end
    end
    -- SELF ABILITIES: Extended Pet & MP logic.
    local self_ability_list = {}
    for _, ab in ipairs(active_profile.self_abilities or {}) do
        self_ability_list[#self_ability_list + 1] = ab
    end
    do
        local sub = player.sub_job
        if haste_samba_active and sub and subjob_abilities and subjob_abilities[sub] then
            for _, ab in ipairs(subjob_abilities[sub]) do
                self_ability_list[#self_ability_list + 1] = ab
            end
        end
    end
    for _, ab in ipairs(self_ability_list) do
        local interval = (ab.interval or 20) * 60
        local last = self_ability_last_cast[ab.name]
        local due = not last or now - last >= interval
        if due then
            local pet_ok = true
            local mp_ok = true
            local pet = windower.ffxi.get_mob_by_target('pet')
            if ab.require_pet and not pet then
                pet_ok = false
            elseif ab.max_pet_hpp and pet and pet.hpp and pet.hpp > ab.max_pet_hpp then
                pet_ok = false
            elseif ab.min_pet_hpp and pet and pet.hpp and pet.hpp < ab.min_pet_hpp then
                pet_ok = false
            end
            if ab.max_mp_percent and player.vitals and player.vitals.mpp then
                if player.vitals.mpp > ab.max_mp_percent then
                    mp_ok = false
                end
            end
            local blaze_safe = true
            if current_job == 'GEO'
                and pet
                and Geo_Pet_Is_Blaze(pet)
                and (ab.name == 'Concentric Pulse'
                    or ab.name == 'Radial Arcana'
                    or ab.name == 'Mending Halation')
            then
                blaze_safe = false
            end
            -- Haste Samba and other gated abilities: never spam out of combat.
            -- Self_Ability_Gates_Ok returns false for Haste Samba (Combat owns it).
            local gates_ok = true
            if Self_Ability_Gates_Ok then
                gates_ok = Self_Ability_Gates_Ok(ab, player)
            end
            if pet_ok and mp_ok and blaze_safe and gates_ok and Can_Cast_Ability(ab.name) then
                Cast_Ability(ab.name)
                self_ability_last_cast[ab.name] = now
                return
            elseif due and not gates_ok then
                self_ability_last_cast[ab.name] = now
            end
        end
    end
    -- ENTRUST BUFFS
    if active_profile.entrust_buffs then
        local me_zone = windower.ffxi.get_info().zone
        local party = windower.ffxi.get_party()
        local earlier_target_exists = false  -- an earlier (higher priority) entry has a valid target
        local has_brd = Party_Has_BRD and Party_Has_BRD(party)
        for _, eb in ipairs(active_profile.entrust_buffs) do
            local spell_name = eb.spell
            if current_job == 'GEO' and spell_name == 'Indi-Haste' and has_brd then
                spell_name = 'Indi-Wilt'
            end
            local interval = (eb.interval or 1) * 60
            local last = entrust_last_cast[spell_name]
            local candidate = Find_Entrust_Target(eb, party, me_zone, now)
            local skip = eb.fallback and earlier_target_exists
            if candidate and not eb.fallback then earlier_target_exists = true end
            local ent = eb.ability or 'Entrust'
            if skip then
                Entrust_Debug(spell_name .. ':skip', spell_name .. ' skipped (fallback; a mage target exists)')
            elseif last and now - last < interval then
                Entrust_Debug(spell_name .. ':cd', spell_name .. ' on interval, ' .. math.ceil(interval - (now - last)) .. 's left')
            elseif not candidate then
                Entrust_Debug(spell_name .. ':nt', 'no valid target in range for ' .. tostring(spell_name) .. ' | party: ' .. Entrust_Party_Summary(party, me_zone))
            else
                local armed = Has_Buff_Named(ent)
                if not armed then
                    local ok = Can_Cast_Ability(ent)
                    Entrust_Debug(spell_name .. ':ja', 'target ' .. candidate .. '; ' .. ent .. ' not active; Can_Cast_Ability=' .. tostring(ok) .. (ok and '' or (' (' .. Ability_Block_Reason(ent) .. ')')))
                    if ok then
                        Cast_Ability(ent)
                        return
                    end
                else
                    local spell = res.spells:with('name', spell_name)
                    local ok = spell and Cast_Spell_On(spell_name, candidate)
                    Entrust_Debug(spell_name .. ':sp', ent .. ' active; Cast_Spell_On(' .. spell_name .. ', ' .. candidate .. ')=' .. tostring(ok and true or false) .. (spell and '' or ' (spell not in res)'))
                    if ok then
                        entrust_last_target[spell_name] = { name = candidate, at = now }
                        pending_cast = {
                            store = entrust_last_cast,
                            key = spell_name,
                            spell_id = spell.id,
                            sent_at = now,
                        }
                        return
                    end
                end
            end
        end
    end
    -- PARTY BUFFS
    if active_profile.party_buffs then
        local me_zone = windower.ffxi.get_info().zone
        local party = windower.ffxi.get_party()
        for _, pb in ipairs(active_profile.party_buffs) do
            local spell_name = pb.spell
            local interval = (pb.interval or 6) * 60
            local range = pb.range or 20
            local targets = {}
            if pb.targets == 'ALL_PLAYERS' then
                if party then
                    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
                        local m = party[key]
                        if m
                            and m.name
                            and m.mob
                            and m.mob.id
                            and m.zone == me_zone
                            and not m.mob.is_npc
                            and (pb.self or key ~= 'p0')
                            and not Is_Haste_Blacklisted(m.name)
                            and m.mob.distance
                            and math.sqrt(m.mob.distance) <= range
                        then
                            targets[#targets + 1] = m.name
                        end
                    end
                end
            elseif type(pb.targets) == 'table' and pb.targets.jobs then
                if party then
                    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
                        local m = party[key]
                        if m
                            and m.name
                            and m.mob
                            and m.mob.id
                            and m.zone == me_zone
                            and not m.mob.is_npc
                            and (pb.self or key ~= 'p0')
                            and m.mob.distance
                            and math.sqrt(m.mob.distance) <= range
                        then
                            for _, job in ipairs(pb.targets.jobs) do
                                if Get_Party_Member_Job(m) == job then
                                    targets[#targets + 1] = m.name
                                    break
                                end
                            end
                        end
                    end
                end
            end
            for _, tname in ipairs(targets) do
                local cache_key = spell_name .. ':' .. tname
                local last = party_buff_last_cast[cache_key]
                if not last or now - last >= interval then
                    local spell = res.spells:with('name', spell_name)
                    if spell and Cast_Spell_On(spell_name, tname) then
                        pending_cast = {
                            store = party_buff_last_cast,
                            key = cache_key,
                            spell_id = spell.id,
                            sent_at = now,
                        }
                        return
                    end
                end
            end
        end
    end
end
function Buff_Monitor()
    while Start_Engine do
        Safe_Tick('Buff_Tick', Buff_Tick)
        coroutine.sleep(1)
    end
end
