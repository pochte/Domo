-- JOBLOGIC
local last_tick_error = {}
-- FOLLOWER SAFETY: these ticks start actions (curing, buffing, resting, party
-- jobs such as rezzing). A follower runs none of them until its leader has
-- started (see FollowerGate.lua).
local FOLLOWER_GATED_TICKS = {
    Cure_Bot_Tick = true,
    Buff_Tick = true,
    Rest_Tick = true,
    Party_Tick = true,
}
function Safe_Tick(name, fn)
    if FOLLOWER_GATED_TICKS[name] and Follower_Idle and Follower_Idle() then
        return
    end
    local ok, err = pcall(fn)
    if not ok and last_tick_error[name] ~= err then
        last_tick_error[name] = err
        windower.add_to_chat(167, '[Domo] ' .. name .. ' error: ' .. tostring(err))
    end
end
-- PROFILE HELPERS
-- Weaponskill selection is centralized in Logic/Combat/Weaponskill/Selection.lua.
function Get_Needed_Buffs()
    local list = active_profile and active_profile.needed_buffs or needed_buffs or {}
    -- COR: replace default rolls with Job Settings picks when present.
    if current_job == 'COR' and Job_COR_Roll_Buff_Names then
        local rolls = Job_COR_Roll_Buff_Names() or {}
        local out = {}
        local seen = {}
        for _, r in ipairs(rolls) do
            if r and not seen[r] then
                seen[r] = true
                out[#out + 1] = r
            end
        end
        for _, name in ipairs(list) do
            if name and not tostring(name):find('Roll') and not seen[name] then
                out[#out + 1] = name
            end
        end
        return out
    end
    return list
end
-- PARTY HELPER
function Party_Member_In_Range(m, range)
    if not m or not m.mob or not m.mob.distance then return false end
    if m.zone ~= windower.ffxi.get_info().zone then return false end
    return math.sqrt(m.mob.distance) <= (range or 20)
end
-- WEAPONSKILLS
-- SPELL / ABILITY HELPERS
function Is_Blacklisted(name)
    if not name then return false end
    for _, blocked in ipairs(spell_blacklist or {}) do
        if string.lower(name) == string.lower(blocked) then
            return true
        end
    end
    return false
end
function Is_Haste_Blacklisted(name)
    if not name then return false end
    for _, blocked in ipairs(haste_blacklist or {}) do
        if string.lower(name) == string.lower(blocked) then
            return true
        end
    end
    return false
end
function Is_Dispel_Whitelisted(name)
    if not name then return false end
    local lname = string.lower(name)
    for _, entry in ipairs(dispel_whitelist or {}) do
        if string.find(lname, string.lower(entry), 1, true) then
            return true
        end
    end
    return false
end
-- Not learned spells logic
local function Spell_Known(spell)
    if spell.type == 'Trust' then return true end
    local known = windower.ffxi.get_spells()
    return known and known[spell.id] and true or false
end
function Can_Cast_Spell(spell_name)
    if not spell_name or spell_name == '' then return false end
    local spell = res.spells:with('name', spell_name)
    if not spell then return false end
    if not Spell_Known(spell) then return false end
    local player = windower.ffxi.get_player()
    if not player then return false end
    local recasts = windower.ffxi.get_spell_recasts()
    return recasts[spell.id] == 0
        and not isCasting
        and isBusy == 0
        and player.vitals.mp >= spell.mp_cost
        and not Is_Moving()
end
function Can_Cast_Ability(ability_name)
    local ability = res.job_abilities:with('name', ability_name)
    if not ability then return false end
    local recasts = windower.ffxi.get_ability_recasts()
    return recasts[ability.recast_id] == 0
        and not isCasting
        and isBusy == 0
end
-- Ninjutsu (Katon:, Kakka:, etc.) must use /nin, not /ma.
local function Spell_Command_Prefix(spell_name)
    if tostring(spell_name or ''):match('^%a+:') then
        return '/nin'
    end
    return '/ma'
end
function Cast_Spell(spell_name)
    local spell = res.spells:with('name', spell_name)
    if not spell then return false end
    if not Spell_Known(spell) then return false end
    local recasts = windower.ffxi.get_spell_recasts()
    if recasts[spell.id] ~= 0 or isCasting or isBusy > 0 then
        return false
    end
    local cmd = Spell_Command_Prefix(spell_name)
    windower.send_command(
        'input ' .. cmd .. ' "' .. spell_name .. '" <t>'
    )
    isBusy = Action_Delay
    return true
end
function Cast_Spell_On(spell_name, target)
    local spell = res.spells:with('name', spell_name)
    if not spell then return false end
    if not Spell_Known(spell) then return false end
    if Is_Moving() then return false end
    local player = windower.ffxi.get_player()
    if not player then return false end
    local recasts = windower.ffxi.get_spell_recasts()
    if recasts[spell.id] ~= 0
        or isCasting
        or isBusy > 0
        or player.vitals.mp < spell.mp_cost
    then
        return false
    end
    local cmd = Spell_Command_Prefix(spell_name)
    windower.send_command(
        'input ' .. cmd .. ' "' .. spell_name .. '" ' .. target
    )
    isBusy = Action_Delay
    return true
end
-- Job ability on its natural target. Self-capable abilities go on <me>;
-- enemy-only ones (Provoke, Steal, Box Step...) go on <t>. Sending an
-- enemy-only JA at <me> gets "You cannot attack that target."
-- targets bitmask: 1 self, 2 player, 4 party, 8 ally, 16 npc, 32 enemy.
-- Finishing Move stacks (DNC main or /DNC). The buffs are 'Finishing Move 1'
-- .. 'Finishing Move 5' and 'Finishing Move (6+)'; there is no plain
-- 'Finishing Move' buff.
function Finishing_Move_Count()
    if not buffactive then return 0 end
    if buffactive['Finishing Move (6+)'] then return 6 end
    for n = 5, 1, -1 do
        if buffactive['Finishing Move ' .. n] then return n end
    end
    return 0
end
-- Gates for self abilities (Domo.lua / HealBuffLogic.lua self-ability loops).
-- Sambas cost TP and need you engaged, and a rejected JA never starts its recast,
-- so without these checks Domo sent Haste Samba out of combat, got rejected, and
-- then waited the whole interval. Optional per-entry fields override the defaults:
--   require_engaged, min_tp, skip_if_buff
local self_ability_note_last = {}
local function Self_Ability_Note(name, text)
    local now = os.clock()
    if now - (self_ability_note_last[name] or -99) >= 10 then
        self_ability_note_last[name] = now
        windower.add_to_chat(207, '[Domo] ' .. name .. ': ' .. text)
    end
end
function Self_Ability_Gates_Ok(ab, player)
    -- Haste Samba is handled by Try_Haste_Samba (90s timer) in Combat().
    if ab.name == 'Haste Samba' then return false end
    local def = res.job_abilities:with('name', ab.name)
    local is_samba = def and def.type == 'Samba'
    local tp = (player.vitals and player.vitals.tp) or 0
    local need_tp = ab.min_tp or (is_samba and def.tp_cost) or 0
    -- Out of combat: stay quiet (sambas need you engaged anyway).
    if (ab.require_engaged or is_samba) and player.status ~= 1 then return false end
    local skip = ab.skip_if_buff or (is_samba and ab.name)
    if skip and buffactive and buffactive[skip] then return false end
    if need_tp > 0 and tp < need_tp then
        Self_Ability_Note(ab.name, 'waiting for TP (' .. tp .. '/' .. need_tp .. ')')
        return false
    end
    return true
end
-- HASTE SAMBA: DNC main or /DNC. Recast every 90 seconds, no buff-icon checks.
-- If TP is short (or the cast didn't land) it just keeps trying until it does.
-- Called from Combat() before any chain is opened and before the DNC rotation;
-- never interrupts a skillchain window that is already open.
local HASTE_SAMBA_INTERVAL = 90
local haste_samba_last = nil
local haste_samba_seen = false
function Try_Haste_Samba(target)
    local player = windower.ffxi.get_player()
    if not player then return false end
    if player.main_job ~= 'DNC' and player.sub_job ~= 'DNC' then return false end
    local now = os.clock()
    -- Sent but never showed up (not enough TP at the server, rejected, ...): retry.
    if haste_samba_last then
        if buffactive and buffactive['Haste Samba'] then haste_samba_seen = true end
        if not haste_samba_seen and now - haste_samba_last >= 5 then
            haste_samba_last = nil
        end
    end
    if haste_samba_last and now - haste_samba_last < HASTE_SAMBA_INTERVAL then
        return false
    end
    if isBusy > 0 or isCasting then return false end
    if player.status ~= 1 then return false end -- engaged only; stay quiet out of combat
    if target and sc_active and sc_active(target.id) then return false end
    if not Can_Cast_Ability('Haste Samba') then return false end
    local def = res.job_abilities:with('name', 'Haste Samba')
    local need = (def and def.tp_cost) or 350
    local tp = (player.vitals and player.vitals.tp) or 0
    if tp < need then
        Self_Ability_Note('Haste Samba', 'waiting for TP (' .. tp .. '/' .. need .. ')')
        return false
    end
    haste_samba_last = now
    haste_samba_seen = false
    return Cast_Ability('Haste Samba')
end
function Cast_Ability(ability_name)
    if not Can_Cast_Ability(ability_name) then return false end
    local ability = res.job_abilities:with('name', ability_name)
    local tgt = '<me>'
    local t = ability and ability.targets
    if type(t) == 'table' then
        -- Windower's resources library turns the bitmask into a set such as
        -- S{'Self'} or S{'Enemy'}. (Doing arithmetic on it is what threw
        -- "attempt to perform arithmetic on local 'mask'" and killed every
        -- Cast_Ability call, including Haste Samba and the THF buffs.)
        local function has(name)
            if t[name] then return true end
            for _, v in pairs(t) do
                if v == name then return true end
            end
            return false
        end
        if has('Enemy') and not has('Self') then
            tgt = '<t>'
        end
    elseif type(t) == 'number' then
        if t % 2 < 1 and t >= 32 then
            tgt = '<t>'
        end
    end
    windower.send_command(
        'input /ja "' .. ability_name .. '" ' .. tgt
    )
    isBusy = Action_Delay
    return true
end
-- Targeted job ability.
function Cast_Ability_On(ability_name, target)
    if not Can_Cast_Ability(ability_name) then return false end
    windower.send_command(
        'input /ja "' .. ability_name .. '" ' .. target
    )
    isBusy = Action_Delay
-- [BatchB_RDMConvertHook]
local BatchBJobs = require('Logic/Combat/Jobs/BatchBJobs')
function JobLogic_BatchB_TryRdmConvert(in_combat, trigger_mpp)
    return BatchBJobs.try_rdm_convert(in_combat, trigger_mpp)
end
return true
end
-- Follow-up job ability after a debuff SPELL
-- (e.g. Geo-Poison -> Radial Arcana).
function Schedule_Follow_Up(ability_name, wait_for_pet)
    coroutine.schedule(function()
        local deadline = os.clock() + 15
        coroutine.sleep(2.5)
        while os.clock() < deadline do
            local pet_ok = (not wait_for_pet)
                or windower.ffxi.get_mob_by_target('pet')
            if pet_ok and not isCasting and Can_Cast_Ability(ability_name) then
                Cast_Ability(ability_name)
                return
            end
            coroutine.sleep(0.5)
        end
    end, 0)
end