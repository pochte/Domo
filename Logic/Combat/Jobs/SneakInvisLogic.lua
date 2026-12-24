-- Sneak / Invisible one-shot helpers (Utility buttons + //domo sneak|invis).
-- Job-aware: check what YOU can do, then fall back.
--   DNC main/sub  -> Spectral Jig first (sneak + invisible together)
--   NIN main/sub  -> Monomi / Tonko
--   Else          -> Sneak / Invisible white magic if known
--   Last          -> Silent Oil / Prism Powder
-- Does NOT require //domo start.
local last_action_at = 0
local ACTION_COOLDOWN = 1.5
local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end
local function Player()
    return windower.ffxi.get_player()
end
local function Busy()
    return (isCasting and true) or ((isBusy or 0) > 0) or (pending_cast and true) or false
end
local function Has_Buff(name)
    if Has_Buff_Named then
        return Has_Buff_Named(name)
    end
    if buffactive and buffactive[name] then
        return true
    end
    local pl = Player()
    if not pl or not pl.buffs then
        return false
    end
    local want = string.lower(name)
    for _, id in ipairs(pl.buffs) do
        local b = res.buffs[id]
        if b and string.lower(b.en or '') == want then
            return true
        end
    end
    return false
end
local function Is_Job(job)
    local p = Player()
    return p and (p.main_job == job or p.sub_job == job)
end
local function Is_Dancer()
    return Is_Job('DNC')
end
local function Is_Ninja()
    return Is_Job('NIN')
end
local function Spell_Known(spell)
    if not spell then
        return false
    end
    local known = windower.ffxi.get_spells()
    return known and known[spell.id] and true or false
end
-- Learned is not the same as castable: your CURRENT main/sub job must have the spell.
local function Spell_Accessible(spell)
    local player = Player()
    if not player or not spell then
        return false
    end
    local levels = spell.levels
    if type(levels) ~= 'table' then
        return true
    end
    local main = player.main_job_id and levels[player.main_job_id]
    local sub = player.sub_job_id and levels[player.sub_job_id]
    if main and (player.main_job_level or 0) >= main then
        return true
    end
    if sub and (player.sub_job_level or 0) >= sub then
        return true
    end
    return false
end
-- Ninjutsu only if main or sub NIN. White magic Sneak/Invisible for anyone who knows them.
local function Can_Self_Spell(spell_name)
    if isCasting or pending_cast then
        return false
    end
    if Has_Buff('Silence') or Has_Buff('Mute') then
        return false
    end
    local is_ninjutsu = tostring(spell_name):match('^%a+:') ~= nil
    if is_ninjutsu and not Is_Ninja() then
        return false
    end
    local spell = res.spells:with('en', spell_name) or res.spells:with('name', spell_name)
    if not spell or not Spell_Known(spell) or not Spell_Accessible(spell) then
        return false
    end
    local player = Player()
    if not player then
        return false
    end
    local recasts = windower.ffxi.get_spell_recasts()
    if recasts then
        if spell.recast_id and (recasts[spell.recast_id] or 0) > 0 then
            return false
        end
        if (recasts[spell.id] or 0) > 0 then
            return false
        end
    end
    if (player.vitals and player.vitals.mp or 0) < (spell.mp_cost or 0) then
        return false
    end
    return true
end
-- FIXED: White magic uses /ma; ninjutsu uses /nin.
local function Cast_Self(spell_name, target)
    local prefix = '/ma'
    if tostring(spell_name):match('^%a+:') then
        prefix = '/nin'
    end
    windower.send_command('input ' .. prefix .. ' "' .. spell_name .. '" ' .. (target or '<me>'))
    isBusy = math.max(isBusy or 0, 2)
    last_action_at = os.clock()
    return true
end
local function Inventory_Has(item_name)
    local inv = windower.ffxi.get_items(0)
    if not inv then
        return false
    end
    local want = string.lower(item_name)
    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 and it.count and it.count > 0 then
            local res_it = res.items[it.id]
            if res_it and string.lower(res_it.en or '') == want then
                return true
            end
        end
    end
    return false
end
local function Use_Item(item_name)
    if not Inventory_Has(item_name) then
        return false
    end
    windower.send_command('input /item "' .. item_name .. '" <me>')
    isBusy = math.max(isBusy or 0, 2)
    last_action_at = os.clock()
    return true
end
local function Can_Spectral_Jig()
    -- Same soft check as the spells: a leftover isBusy counter must not block the Jig.
    if not Is_Dancer() or isCasting or pending_cast then
        return false
    end
    if Has_Buff('Amnesia') or Has_Buff('Impairment') then
        return false   -- cannot use job abilities
    end
    local ability = res.job_abilities:with('en', 'Spectral Jig')
        or res.job_abilities:with('name', 'Spectral Jig')
    if not ability then
        return false
    end
    -- This main/sub job and level must actually have Spectral Jig (a low sub DNC may not).
    local mine = windower.ffxi.get_abilities()
    if mine and type(mine.job_abilities) == 'table' then
        local has = false
        for _, id in ipairs(mine.job_abilities) do
            if id == ability.id then
                has = true
                break
            end
        end
        if not has then
            return false
        end
    end
    local recasts = windower.ffxi.get_ability_recasts()
    if recasts and ability.recast_id and (recasts[ability.recast_id] or 0) > 0 then
        return false
    end
    return true
end
local function Use_Spectral_Jig()
    windower.send_command('input /ja "Spectral Jig" <me>')
    isBusy = math.max(isBusy or 0, 2)
    last_action_at = os.clock()
    return true
end
local function Gate()
    local now = os.clock()
    if now - last_action_at < ACTION_COOLDOWN then
        Say('Sneak/Invis: wait a moment (cooldown)')
        return false
    end
    -- Soft busy: only block on active cast, not stale isBusy counter alone.
    if isCasting or pending_cast then
        Say('Sneak/Invis: busy casting — try again in a second')
        return false
    end
    local p = Player()
    if not p or (p.vitals and p.vitals.hp or 0) <= 0 then
        Say('Sneak/Invis: cannot use while dead')
        return false
    end
    return true
end
-- Try list of spell names in order; return true if one fired.
local function Try_Spells(list)
    for _, name in ipairs(list) do
        if Can_Self_Spell(name) then
            Cast_Self(name)
            return true
        end
    end
    return false
end
-- Sneak (job first -> tools -> item)
function Domo_Do_Sneak()
    if not Gate() then
        return
    end
    if Has_Buff('Sneak') then
        Say('Sneak: already up')
        return
    end
    -- Priority: 1) magic spell  2) Spectral Jig  3) ninjutsu  4) item
    -- 1) White magic Sneak (a real spell always beats the rest, e.g. RDM/NIN)
    if Try_Spells({ 'Sneak' }) then
        return
    end
    -- 2) DNC: Spectral Jig (also gives Invisible)
    if Can_Spectral_Jig() then
        Use_Spectral_Jig()
        return
    end
    -- 3) NIN: Monomi
    if Is_Ninja() and Try_Spells({ 'Monomi: Ichi' }) then
        return
    end
    -- 4) Item
    if Use_Item('Silent Oil') then
        return
    end
    Say('Sneak: nothing available (Spectral Jig / Monomi / Sneak / Silent Oil)')
end
-- Invisible (job first -> tools -> item)
function Domo_Do_Invisible()
    if not Gate() then
        return
    end
    if Has_Buff('Invisible') then
        Say('Invisible: already up')
        return
    end
    -- Priority: 1) magic spell  2) Spectral Jig  3) ninjutsu  4) item
    -- 1) White magic Invisible (a real spell always beats the rest, e.g. RDM/NIN)
    if Try_Spells({ 'Invisible' }) then
        return
    end
    -- 2) DNC: Spectral Jig (also gives Sneak)
    if Can_Spectral_Jig() then
        Use_Spectral_Jig()
        return
    end
    -- 3) NIN: Tonko (Ni then Ichi)
    if Is_Ninja() and Try_Spells({ 'Tonko: Ni', 'Tonko: Ichi' }) then
        return
    end
    -- 4) Item
    if Use_Item('Prism Powder') then
        return
    end
    Say('Invisible: nothing available (Spectral Jig / Tonko / Invisible / Prism Powder)')
end
-- Hover text for the buttons AND the title-bar icons (UI reads this, so they cannot drift apart).
Domo_SneakInvis_Tips = {
    sneak = 'Sneak. Tries in order: Sneak spell, Spectral Jig (DNC), Monomi: Ichi (NIN), then Silent Oil. Works with Domo stopped.',
    invis = 'Invisible. Tries in order: Invisible spell, Spectral Jig (DNC), Tonko: Ni / Ichi (NIN), then Prism Powder. Works with Domo stopped.',
    deodorize = 'Deodorize. Because someone is stinky (we will not say who). Casts it on the player you have targeted, otherwise on yourself. Works with Domo stopped.',
}
-- Deodorize: casts on the player character you have targeted, otherwise on yourself.
function Domo_Do_Deodorize()
    if not Gate() then
        return
    end
    if not Can_Self_Spell('Deodorize') then
        Say('Deodorize: you cannot cast it right now (not learned for this job, on recast, silenced or no MP)')
        return
    end
    local t = windower.ffxi.get_mob_by_target('t')
    local target = '<me>'
    if t and t.is_npc == false and t.valid_target ~= false then
        target = '<t>'   -- a player character (a party member, or anyone else you targeted)
    end
    Cast_Self('Deodorize', target)
end
-- These three are things you ask for yourself (button or command), so the follower gate must
-- never swallow them, even for a follower still waiting on its leader.
local function With_Gate_Bypass(fn)
    return function(...)
        if Follower_Gate_Bypass then Follower_Gate_Bypass(true) end
        local ok, err = pcall(fn, ...)
        if Follower_Gate_Bypass then Follower_Gate_Bypass(false) end
        if not ok then Say('Error: ' .. tostring(err)) end
    end
end
Domo_Do_Sneak = With_Gate_Bypass(Domo_Do_Sneak)
Domo_Do_Invisible = With_Gate_Bypass(Domo_Do_Invisible)
Domo_Do_Deodorize = With_Gate_Bypass(Domo_Do_Deodorize)
-- Auto-cancel Invisible right before NPC / door / chest interact.
-- You cannot talk/open while Invisible; cancel one tick early, then
-- re-send the same 0x01A interact so Enter still "works".
local reinteract_pending = false
local last_cancel_at = 0
local function Inject_Interact(target_id, target_index)
    if not target_id or not packets then
        return
    end
    local fields = {
        ['Target'] = target_id,
        ['Target Index'] = target_index or 0,
        ['Category'] = 0,
        ['Param'] = 0,
        ['X Offset'] = 0,
        ['Z Offset'] = 0,
        ['Y Offset'] = 0,
    }
    -- Some Windower builds use lowercase keys via packets.new.
    local ok, pkt = pcall(packets.new, 'outgoing', 0x01A, fields)
    if ok and pkt then
        pcall(packets.inject, pkt)
    end
end
windower.register_event('outgoing chunk', function(id, data, modified, injected, blocked)
    if id ~= 0x01A or injected or blocked then
        return
    end
    if reinteract_pending then
        -- Allow the delayed re-send through.
        return
    end
    if not packets then
        return
    end
    local ok, action = pcall(packets.parse, 'outgoing', data)
    if not ok or not action then
        return
    end
    local cat = action.Category or action['Category']
    if cat ~= 0 and cat ~= 0x00 then
        return -- Only NPC/door/chest-style interact, not engage/spell.
    end
    if not Has_Buff('Invisible') then
        return
    end
    local now = os.clock()
    if now - last_cancel_at < 0.8 then
        return -- Debounce.
    end
    last_cancel_at = now
    local tid = action.Target or action['Target']
    local tindex = action['Target Index'] or action.TargetIndex or 0
    -- Drop Invisible immediately, block this interact, replay after one short ping.
    windower.send_command('cancel Invisible')
    reinteract_pending = true
    coroutine.schedule(function()
        -- Invisible may take a moment to clear client-side.
        Inject_Interact(tid, tindex)
        coroutine.schedule(function()
            reinteract_pending = false
        end, 0.4)
    end, 0.3)
    return true -- Block original packet so it does not fire while still invisible.
end)
