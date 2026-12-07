-- Sneak / Invisible one-shot helpers (Utility buttons + //domo sneak|invis).
-- Job-aware: check what YOU can do, then fall back.
--   DNC main/sub  -> Spectral Jig first (sneak + invisible together)
--   NIN main/sub  -> Monomi / Tonko
--   Else          -> Sneak / Invisible white magic if known
--   Last          -> Sneak Oil / Prism Powder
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

-- Ninjutsu only if main or sub NIN. White magic Sneak/Invisible for anyone who knows them.
local function Can_Self_Spell(spell_name)
    if Busy() then
        return false
    end
    if Has_Buff('Silence') or Has_Buff('Mute') then
        return false
    end

    local is_ninjutsu = tostring(spell_name):match('^%a+:') ~= nil
    if is_ninjutsu and not Is_Ninja() then
        return false
    end

    local spell = res.spells:with('name', spell_name) or res.spells:with('en', spell_name)
    if not spell or not Spell_Known(spell) then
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

local function Cast_Self(spell_name)
    local prefix = '/ma'
    if tostring(spell_name):match('^%a+:') then
        prefix = '/nin'
    end
    windower.send_command('input ' .. prefix .. ' "' .. spell_name .. '" <me>')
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
    if not Is_Dancer() or Busy() then
        return false
    end
    local ability = res.job_abilities:with('name', 'Spectral Jig')
        or res.job_abilities:with('en', 'Spectral Jig')
    if not ability then
        return false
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
        return false
    end
    if Busy() then
        return false
    end
    local p = Player()
    if not p or (p.vitals and p.vitals.hp or 0) <= 0 then
        return false
    end
    return true
end

-- Try list of spell names in order; return true if one fired.
local function Try_Spells(list)
    for _, name in ipairs(list) do
        if Can_Self_Spell(name) then
            Say((name:match('^%a+:') and 'Ninjutsu: ' or 'Spell: ') .. name)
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

    -- 1) DNC: Spectral Jig (also gives Invisible — best "make me safe")
    if Can_Spectral_Jig() then
        Say('Sneak: Spectral Jig')
        Use_Spectral_Jig()
        return
    end

    -- 2) NIN: Monomi
    if Is_Ninja() and Try_Spells({ 'Monomi: Ichi' }) then
        return
    end

    -- 3) White magic Sneak (RDM/WHM/etc. if known)
    if Try_Spells({ 'Sneak' }) then
        return
    end

    -- 4) Item
    if Use_Item('Sneak Oil') then
        Say('Sneak: Sneak Oil')
        return
    end

    Say('Sneak: nothing available (Spectral Jig / Monomi / Sneak / Sneak Oil)')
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

    -- 1) DNC: Spectral Jig (also gives Sneak)
    if Can_Spectral_Jig() then
        Say('Invisible: Spectral Jig')
        Use_Spectral_Jig()
        return
    end

    -- 2) NIN: Tonko (Ni then Ichi)
    if Is_Ninja() and Try_Spells({ 'Tonko: Ni', 'Tonko: Ichi' }) then
        return
    end

    -- 3) White magic Invisible
    if Try_Spells({ 'Invisible' }) then
        return
    end

    -- 4) Item
    if Use_Item('Prism Powder') then
        Say('Invisible: Prism Powder')
        return
    end

    Say('Invisible: nothing available (Spectral Jig / Tonko / Invisible / Prism Powder)')
end


----------------------------------------------------------------------
-- Auto-cancel Invisible right before NPC / door / chest interact.
-- You cannot talk/open while Invisible; cancel one tick early, then
-- re-send the same 0x01A interact so Enter still "works".
----------------------------------------------------------------------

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
    -- Some Windower builds use lowercase keys via packets.new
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
        -- allow the delayed re-send through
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
        return -- only NPC/door/chest-style interact, not engage/spell
    end
    if not Has_Buff('Invisible') then
        return
    end

    local now = os.clock()
    if now - last_cancel_at < 0.8 then
        return -- debounce
    end
    last_cancel_at = now

    local tid = action.Target or action['Target']
    local tindex = action['Target Index'] or action.TargetIndex or 0

    -- Drop Invisible immediately, block this interact, replay after one short ping.
    windower.send_command('cancel Invisible')
    reinteract_pending = true
    coroutine.schedule(function()
        -- Invisible may take a moment to clear client-side
        Inject_Interact(tid, tindex)
        coroutine.schedule(function()
            reinteract_pending = false
        end, 0.4)
    end, 0.3)
    return true -- block original packet so it does not fire while still invisible
end)
