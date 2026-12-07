-- Pharmacy Mode: auto-clear common enfeebles on self.
-- Priority: status spell -> DNC Healing Waltz -> dedicated item -> Remedy -> Panacea.
-- Does NOT require //domo start (runs on Domo utility tick).
--
-- If a party WHM/SCH (main, or self sub) is present, wait ~3s before using
-- *items* so they can clear it and save a consumable. Spells/waltzes still fire ASAP.

Pharmacy_Mode = Pharmacy_Mode or false
Medic_Mode = Medic_Mode or false  -- WHM/SCH: self first, then party members

local HEALER_ITEM_WAIT = 3.0
local ACTION_COOLDOWN = 1.8
local last_action_at = 0
-- [debuff_key] = os.clock() when first seen while pharmacy on
local seen_since = {}

-- remedy=true -> Remedy can clear this family
-- panacea=true -> Panacea is allowed as last resort
local DEBUFF_TABLE = {
    {
        key = 'silence',
        buffs = { 'Silence', 'Mute' },
        spells = { 'Silena' },
        items = { 'Echo Drops' },
        remedy = true,
        panacea = true,
    },
    {
        key = 'poison',
        buffs = { 'Poison' },
        spells = { 'Poisona' },
        items = { 'Antidote' },
        remedy = true,
        panacea = true,
    },
    {
        key = 'paralysis',
        buffs = { 'Paralysis' },
        spells = { 'Paralyna' },
        items = { 'Gold Needle', 'Remedy' }, -- Gold Needle preferred; Remedy also covers
        remedy = true,
        panacea = true,
    },
    {
        key = 'blind',
        buffs = { 'Blind', 'Blindness' },
        spells = { 'Blindna' },
        items = { 'Eye Drops' },
        remedy = true,
        panacea = true,
    },
    {
        key = 'disease',
        buffs = { 'Disease', 'Plague' },
        spells = { 'Viruna' },
        items = { 'Remedy' },
        remedy = true,
        panacea = true,
    },
    {
        key = 'petrify',
        buffs = { 'Petrification', 'Petrified' },
        spells = { 'Stona' },
        items = { 'Remedy' },
        remedy = true,
        panacea = true,
    },
    {
        key = 'curse',
        buffs = { 'Curse', 'Bane', 'Doom' },
        spells = { 'Cursna' },
        items = { 'Holy Water' },
        remedy = false,
        panacea = true,
    },
    {
        key = 'gravity',
        buffs = { 'Weight', 'Gravity' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'bind',
        buffs = { 'Bind' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'slow',
        buffs = { 'Slow' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'bio',
        buffs = { 'Bio' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'dia',
        buffs = { 'Dia' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'flash',
        buffs = { 'Flash' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
    {
        key = 'attack_down',
        buffs = { 'Attack Down', 'Defense Down', 'Magic Atk. Down', 'Magic Def. Down',
                  'Accuracy Down', 'Evasion Down', 'STR Down', 'DEX Down', 'VIT Down',
                  'AGI Down', 'INT Down', 'MND Down', 'CHR Down', 'Max HP Down', 'Max MP Down' },
        spells = { 'Erase' },
        items = {},
        remedy = false,
        panacea = true,
    },
}

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end

local function Lower(s)
    return string.lower(tostring(s or ''))
end

local function Player()
    return windower.ffxi.get_player()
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
    local want = Lower(name)
    for _, id in ipairs(pl.buffs) do
        local b = res.buffs[id]
        if b and Lower(b.en) == want then
            return true
        end
    end
    return false
end

local function Active_Buff_Names()
    local out, seen = {}, {}
    local pl = Player()
    if not pl or not pl.buffs then
        return out
    end
    for _, id in ipairs(pl.buffs) do
        local b = res.buffs[id]
        if b and b.en and not seen[b.en] then
            seen[b.en] = true
            out[#out + 1] = b.en
        end
    end
    return out
end

local function Busy()
    return (isCasting and true) or ((isBusy or 0) > 0) or (pending_cast and true) or false
end

local function Inventory_Has(item_name)
    local inv = windower.ffxi.get_items(0)
    if not inv then
        return false
    end
    local want = Lower(item_name)
    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 and it.count and it.count > 0 then
            local res_it = res.items[it.id]
            if res_it and Lower(res_it.en) == want then
                return true
            end
        end
    end
    return false
end

local function Spell_Known(spell)
    if not spell then
        return false
    end
    local known = windower.ffxi.get_spells()
    return known and known[spell.id] and true or false
end

local function Can_Self_Spell(spell_name)
    if Busy() then
        return false
    end
    -- Silenced / muted: cannot cast
    if Has_Buff('Silence') or Has_Buff('Mute') then
        -- still allow if we're trying to clear silence via item path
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
    if not recasts or (recasts[spell.recast_id or spell.id] or 0) > 0 then
        -- some builds index by spell.id
        if recasts and (recasts[spell.id] or 0) > 0 then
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

local function Is_Dancer()
    local p = Player()
    return p and (p.main_job == 'DNC' or p.sub_job == 'DNC')
end

local function Can_Healing_Waltz()
    if not Is_Dancer() or Busy() then
        return false
    end
    local ability = res.job_abilities:with('name', 'Healing Waltz')
        or res.job_abilities:with('en', 'Healing Waltz')
    if not ability then
        return false
    end
    local recasts = windower.ffxi.get_ability_recasts()
    if recasts and ability.recast_id and (recasts[ability.recast_id] or 0) > 0 then
        return false
    end
    local p = Player()
    local tp = p and p.vitals and p.vitals.tp or 0
    local need = ability.tp_cost or 200
    if need < 0 then
        need = 200
    end
    return tp >= need
end

local function Use_Healing_Waltz()
    windower.send_command('input /ja "Healing Waltz" <me>')
    isBusy = math.max(isBusy or 0, 2)
    last_action_at = os.clock()
    return true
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

-- WHM/SCH in party (main job as reported), or self has WHM/SCH main or sub.
local function Party_Has_Status_Healer()
    local me = Player()
    if me then
        if me.main_job == 'WHM' or me.main_job == 'SCH'
            or me.sub_job == 'WHM' or me.sub_job == 'SCH' then
            return true
        end
    end
    local party = windower.ffxi.get_party()
    if not party then
        return false
    end
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name then
            local job
            if Get_Party_Member_Job then
                job = Get_Party_Member_Job(m)
            end
            if job == 'WHM' or job == 'SCH' then
                return true
            end
        end
    end
    return false
end

local function Match_Entry(buff_name)
    local low = Lower(buff_name)
    for _, entry in ipairs(DEBUFF_TABLE) do
        for _, b in ipairs(entry.buffs) do
            if Lower(b) == low then
                return entry, buff_name
            end
        end
    end
    return nil
end

local function Try_Clear(entry, buff_name)
    -- 1) Spells
    for _, spell in ipairs(entry.spells or {}) do
        if Can_Self_Spell(spell) then
            Say('Pharmacy: ' .. spell .. ' (' .. buff_name .. ')')
            return Cast_Self(spell)
        end
    end

    -- 2) DNC Healing Waltz
    if Can_Healing_Waltz() then
        Say('Pharmacy: Healing Waltz (' .. buff_name .. ')')
        return Use_Healing_Waltz()
    end

    -- 3–5) Items (optional 3s wait if healer present)
    local now = os.clock()
    if Party_Has_Status_Healer() then
        local since = seen_since[entry.key] or now
        seen_since[entry.key] = since
        if now - since < HEALER_ITEM_WAIT then
            return false
        end
        -- still present after wait?
        if not Has_Buff(buff_name) then
            return false
        end
    end

    -- Dedicated items (skip raw "Remedy" here if listed early; handled below)
    for _, item in ipairs(entry.items or {}) do
        if Lower(item) ~= 'remedy' and Use_Item(item) then
            Say('Pharmacy: ' .. item .. ' (' .. buff_name .. ')')
            return true
        end
    end

    if entry.remedy and Use_Item('Remedy') then
        Say('Pharmacy: Remedy (' .. buff_name .. ')')
        return true
    end

    if entry.panacea and Use_Item('Panacea') then
        Say('Pharmacy: Panacea (' .. buff_name .. ')')
        return true
    end

    return false
end

function Pharmacy_On()
    return (settings and settings.pharmacy_mode) or Pharmacy_Mode
end

function Pharmacy_Set(on)
    Pharmacy_Mode = on and true or false
    if settings then
        settings.pharmacy_mode = Pharmacy_Mode
    end
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    if not Pharmacy_Mode then
        seen_since = {}
    end
    Say('Pharmacy Mode: ' .. (Pharmacy_Mode and 'ON' or 'OFF'))
end


function Pharmacy_Toggle()
    Pharmacy_Set(not Pharmacy_On())
end

function Medic_On()
    return (settings and settings.medic_mode) or Medic_Mode
end

function Medic_Set(on)
    Medic_Mode = on and true or false
    if settings then
        settings.medic_mode = Medic_Mode
    end
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    Say('Medic Mode: ' .. (Medic_Mode and 'ON' or 'OFF')
        .. ' (WHM/SCH self first, then party)')
end

function Medic_Toggle()
    Medic_Set(not Medic_On())
end

local function Self_Is_Status_Healer()
    local me = Player and Player() or windower.ffxi.get_player()
    if not me then return false end
    return me.main_job == 'WHM' or me.main_job == 'SCH'
        or me.sub_job == 'WHM' or me.sub_job == 'SCH'
end

-- Party member names within 20 yalms (not self). Buffs on others are not fully
-- readable; Medic casts the matching na-spell when YOU still see the debuff
-- category after self is clean — for party we cast Erase/Poisona etc. only when
-- target is a party member and we use a simple rotation only if Medic targets
-- are selected. Better approach: if target is party member with known issue,
-- cleanse target. For auto party: cycle party and try spells that are safe.

local function Party_Members_In_Range(max_dist)
    local out = {}
    local me = windower.ffxi.get_player()
    local party = windower.ffxi.get_party()
    if not me or not party then return out end
    local my_mob = windower.ffxi.get_mob_by_id(me.id)
    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
        local m = party[key]
        if m and m.name and m.mob and m.mob.id and m.mob.id ~= me.id then
            if m.hp and m.hp > 0 then
                local dist = 999
                if my_mob and m.mob.x and my_mob.x then
                    local dx = m.mob.x - my_mob.x
                    local dy = m.mob.y - my_mob.y
                    local dz = (m.mob.z or 0) - (my_mob.z or 0)
                    dist = math.sqrt(dx*dx + dy*dy + dz*dz)
                end
                if dist <= (max_dist or 20) then
                    out[#out+1] = { name = m.name, mob = m.mob, dist = dist }
                end
            end
        end
    end
    return out
end


function Pharmacy_Tick()
    if not Pharmacy_On() then
        return
    end
    local now = os.clock()
    if now - last_action_at < ACTION_COOLDOWN then
        return
    end
    if Busy() then
        return
    end
    local player = Player()
    if not player or (player.vitals and player.vitals.hp or 0) <= 0 then
        return
    end
    if player.status == 2 or player.status == 3 then
        return -- dead / zoning-ish
    end

    local active = {}
    for _, name in ipairs(Active_Buff_Names()) do
        active[Lower(name)] = name
    end

    -- drop seen_since for debuffs that cleared
    for key, _ in pairs(seen_since) do
        local still = false
        for _, entry in ipairs(DEBUFF_TABLE) do
            if entry.key == key then
                for _, b in ipairs(entry.buffs) do
                    if active[Lower(b)] then
                        still = true
                        break
                    end
                end
            end
        end
        if not still then
            seen_since[key] = nil
        end
    end

    for _, entry in ipairs(DEBUFF_TABLE) do
        local hit_name
        for _, b in ipairs(entry.buffs) do
            if active[Lower(b)] then
                hit_name = active[Lower(b)]
                break
            end
        end
        if hit_name then
            if not seen_since[entry.key] then
                seen_since[entry.key] = now
            end
            if Try_Clear(entry, hit_name) then
                return -- one action per tick
            end
        end
    end

    -- Medic Mode (WHM/SCH main or sub): after self is clear, cleanse targeted party member.
    if Medic_On() and Self_Is_Status_Healer() and not Busy() then
        local t = windower.ffxi.get_mob_by_target('t')
        local me = windower.ffxi.get_player()
        if t and me and t.id ~= me.id and t.name then
            local in_party = false
            for _, pm in ipairs(Party_Members_In_Range(21)) do
                if pm.name == t.name or (pm.mob and pm.mob.id == t.id) then
                    in_party = true
                    break
                end
            end
            if in_party then
                -- Prefer Erase as broad party cleanse, then specific na-spells if known
                local party_spells = {
                    'Erase', 'Poisona', 'Paralyna', 'Blindna', 'Silena',
                    'Viruna', 'Stona', 'Cursna',
                }
                for _, spell in ipairs(party_spells) do
                    if Can_Self_Spell(spell) then
                        local prefix = '/ma'
                        windower.send_command('input ' .. prefix .. ' "' .. spell .. '" <t>')
                        isBusy = math.max(isBusy or 0, 2)
                        last_action_at = os.clock()
                        Say('Medic: ' .. spell .. ' -> ' .. tostring(t.name))
                        return
                    end
                end
            end
        end
    end

end
