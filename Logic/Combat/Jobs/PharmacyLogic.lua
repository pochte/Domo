-- Pharmacy Mode: auto-clear common enfeebles on self.
-- Priority: DNC (main or sub) Healing Waltz → a status spell your current jobs can
-- really cast → dedicated item → Remedy → Panacea. If none of those are available
-- it does nothing and leaves the status for someone in the party to clear.
-- Does NOT require //domo start (runs on Domo utility tick).
--
-- If a party WHM/SCH (main, or self sub) is present, wait ~3s before using
-- *items* so they can clear it and save a consumable. Spells/waltzes still fire ASAP.
Pharmacy_Mode = Pharmacy_Mode or false
local HEALER_ITEM_WAIT = 3.0
local ACTION_COOLDOWN = 1.8
local last_action_at = 0
-- [debuff_key] = os.clock() when first seen while pharmacy on
local seen_since = {}
-- remedy=true → Remedy can clear this family
-- panacea=true → Panacea is allowed as last resort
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
local function In_KRT()
    local info = windower.ffxi.get_info()
    local zone = info and info.zone
    if zone == 190 then
        return true
    end
    local zone_res = zone and res and res.zones and res.zones[zone]
    return zone_res and Lower(zone_res.en) == "king ranperre's tomb" or false
end
local function Active_Buff_Names()
    local out, seen = {}, {}
    local pl = Player()
    if not pl or not pl.buffs then
        return out
    end
    local in_krt = In_KRT()
    for _, id in ipairs(pl.buffs) do
        local b = res.buffs[id]
        -- Evasion Down is deliberately left alone in King Ranperre's Tomb:
        -- the bats reapply it repeatedly, so cleansing it creates a loop.
        if b and b.en
            and not (in_krt and Lower(b.en) == 'evasion down')
            and not seen[b.en]
        then
            seen[b.en] = true
            out[#out + 1] = b.en
        end
    end
    return out
end
local function Busy()
    -- isBusy is a combat-engine tick counter. Pharmacy also runs while the
    -- engine is stopped, so that counter can remain non-zero between idle
    -- utility ticks and permanently suppress Pharmacy. In idle mode, the real
    -- cast flags are authoritative; while the engine runs, retain its lock.
    local engine_busy = Start_Engine and ((isBusy or 0) > 0) or false
    return (isCasting and true) or engine_busy or (pending_cast and true) or false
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
-- Learned is not the same as usable: a spell you learned on another job is
-- "known" but your current main/sub job may not have it (or not at this level).
-- Pharmacy only casts what the current jobs can really cast.
local function Spell_Accessible(spell)
    local p = Player()
    if not p or not spell then
        return false
    end
    local levels = spell.levels
    if type(levels) ~= 'table' then
        return true   -- no level data in the resources: fall back to "known"
    end
    local main = p.main_job_id and levels[p.main_job_id]
    local sub = p.sub_job_id and levels[p.sub_job_id]
    if main and (p.main_job_level or 0) >= main then
        return true
    end
    if sub and (p.sub_job_level or 0) >= sub then
        return true
    end
    return false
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
    if not spell or not Spell_Known(spell) or not Spell_Accessible(spell) then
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
    -- Only if this job/level actually has the ability (a low sub DNC may not).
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
-- PARTY MEDIC         -
-- Assume everyone in the party got hit by what hit you, and clear them all.
--  * WHM main with Yagrush equipped: Divine Veil makes the na spell / Erase area-of-effect
--    every time, so cast on yourself and then on the party leader.
--  * Otherwise, if it is Erase and you have Scholar's Accession: Accession, then Erase
--    (area-of-effect).
--  * Otherwise cast on every party member in range, one by one. If Divine Veil happens
--    to fire (a WHM's trait, about 25%) and the spell lands on several people at once,
--    everyone it hit counts as treated.
-- Switch it off with //domo pharmacy party off (then only you are treated).
local MEDIC_RANGE_SQ = 20 * 20
local MEDIC_RETRY = 8          -- seconds before the same person can be treated again
local OTHERS_WINDOW = 20       -- how long a "someone else got hit" report keeps the medic working
local medic_retry = MEDIC_RETRY
local medic_skip_self = false  -- true when only OTHER people were hit
local medic_done = {}          -- name -> os.clock() of the last cast on them
local medic_spell = nil        -- the spell last used (for spotting Divine Veil)
function Pharmacy_Party_On()
    return not (settings and settings.pharmacy_party == false)
end
function Pharmacy_Party_Set(on)
    if not settings then return end
    settings.pharmacy_party = on and true or false
    if Domo_Save_Player_Settings then pcall(Domo_Save_Player_Settings, true) end
    Say(on and 'Pharmacy will treat the whole party.' or 'Pharmacy will treat only you.')
end
local function Has_Yagrush()
    local items = windower.ffxi.get_items()
    if not items or not items.equipment then
        return false
    end
    local eq = items.equipment
    if not eq.main or eq.main == 0 then
        return false
    end
    local bag = windower.ffxi.get_items(eq.main_bag)
    local it = bag and bag[eq.main]
    local info = it and it.id and res.items[it.id]
    return (info and info.en == 'Yagrush') and true or false
end
local function Ability_Ready(name)
    if Busy() or Has_Buff('Amnesia') or Has_Buff('Impairment') then
        return false
    end
    local ability = res.job_abilities:with('en', name) or res.job_abilities:with('name', name)
    if not ability then
        return false
    end
    local mine = windower.ffxi.get_abilities()
    if mine and type(mine.job_abilities) == 'table' then
        local has = false
        for _, id in ipairs(mine.job_abilities) do
            if id == ability.id then has = true break end
        end
        if not has then return false end
    end
    local recasts = windower.ffxi.get_ability_recasts()
    if recasts and ability.recast_id and (recasts[ability.recast_id] or 0) > 0 then
        return false
    end
    return true
end
-- Party members (not me) close enough to treat, with the party leader marked.
local function Medic_Targets()
    local party = windower.ffxi.get_party()
    local me = Player()
    local out, leader = {}, nil
    if not party or not me then
        return out, leader
    end
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name and m.mob and m.name ~= me.name and (m.hp or 1) > 0
            and (m.mob.distance or 9999) <= MEDIC_RANGE_SQ then
            out[#out + 1] = m
            if party.party1_leader and m.mob.id == party.party1_leader then
                leader = m
            end
        end
    end
    return out, leader
end
local function Cast_On(spell_name, who)
    windower.send_command('input /ma "' .. spell_name .. '" ' .. who)
    isBusy = math.max(isBusy or 0, 2)
    last_action_at = os.clock()
    medic_spell = spell_name
    return true
end
local function Fresh(name, now)
    return not (medic_done[name] and now - medic_done[name] < medic_retry)
end
-- Returns true when it issued a cast (the tick's one action), false to fall back to
-- the normal "treat yourself" path.
local function Party_Medic_Cast(spell_name, buff_name)
    if not Pharmacy_Party_On() then
        return false
    end
    local targets, leader = Medic_Targets()
    if #targets == 0 then
        return false   -- nobody else around
    end
    local now = os.clock()
    local me = Player()
    local player_name = me and me.name or '<me>'
    local is_erase = Lower(spell_name) == 'erase'
    -- WHM + Yagrush: always area-of-effect. Self first, then the leader.
    if me.main_job == 'WHM' and Has_Yagrush() then
        if Fresh(player_name, now) and (not medic_skip_self or not leader) then
            medic_done[player_name] = now
            Say('Pharmacy: ' .. spell_name .. ' on yourself (Yagrush area-of-effect, ' .. buff_name .. ')')
            return Cast_On(spell_name, '<me>')
        end
        if leader and Fresh(leader.name, now) then
            medic_done[leader.name] = now
            Say('Pharmacy: ' .. spell_name .. ' on the leader ' .. leader.name .. ' (' .. buff_name .. ')')
            return Cast_On(spell_name, leader.name)
        end
        return true   -- everyone is covered for now: wait (do not fall back to a plain self-cast)
    end
    -- Scholar: Accession makes the next Erase area-of-effect.
    if is_erase and (me.main_job == 'SCH' or me.sub_job == 'SCH') then
        if Has_Buff('Accession') then
            if Fresh(player_name, now) then
                medic_done[player_name] = now
                for _, m in ipairs(targets) do medic_done[m.name] = now end
                Say('Pharmacy: Erase with Accession (whole party, ' .. buff_name .. ')')
                return Cast_On(spell_name, '<me>')
            end
            return true   -- Accession cast already went out: wait
        elseif Fresh(player_name, now) and Ability_Ready('Accession') then
            windower.send_command('input /ja "Accession" <me>')
            isBusy = math.max(isBusy or 0, 2)
            last_action_at = now
            return true
        end
    end
    -- One by one: yourself (unless only others were hit), then everyone in range who
    -- has not been treated lately.
    if Fresh(player_name, now) and not medic_skip_self then
        medic_done[player_name] = now
        Say('Pharmacy: ' .. spell_name .. ' on yourself (' .. buff_name .. ')')
        return Cast_On(spell_name, '<me>')
    end
    for _, m in ipairs(targets) do
        if Fresh(m.name, now) then
            medic_done[m.name] = now
            Say('Pharmacy: ' .. spell_name .. ' on ' .. m.name .. ' (' .. buff_name .. ')')
            return Cast_On(spell_name, m.name)
        end
    end
    return true   -- everyone has been treated recently: wait before trying again
end
-- Someone else got hit: chat says "<Name> is paralyzed." and nothing is on you. Na spells
-- often miss a person who stands farther out, so still run the party logic.
local STATUS_WORDS = {
    silenced = 'silence', poisoned = 'poison', paralyzed = 'paralysis', blinded = 'blind',
    diseased = 'disease', petrified = 'petrify', cursed = 'curse', ['weighed down'] = 'gravity',
}
local others_hit = {}   -- key -> os.clock() of the report
windower.register_event('incoming text', function(original)
    if not Pharmacy_Mode or not Pharmacy_Party_On() then
        return
    end
    pcall(function()
        local text = tostring(original or ''):gsub('[\30\31].', ''):gsub('%c', '')
        local who, word = text:match('^(.-) is (.-)%.$')
        local key = word and STATUS_WORDS[string.lower(word)]
        if not key or not who then
            return
        end
        local me = Player()
        if not me or who == me.name then
            return
        end
        local party = windower.ffxi.get_party()
        for _, k in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = party and party[k]
            if m and m.name == who then
                others_hit[key] = os.clock()
                return
            end
        end
    end)
end)
-- Divine Veil (or any area-of-effect) landing: if our spell hit several people at once,
-- they all count as treated.
windower.register_event('action', function(act)
    if not medic_spell or not act or act.category ~= 4 then
        return
    end
    local me = Player()
    if not me or act.actor_id ~= me.id or not act.targets or #act.targets < 2 then
        return
    end
    local now = os.clock()
    for _, t in ipairs(act.targets) do
        local mob = windower.ffxi.get_mob_by_id(t.id)
        if mob and mob.name then
            medic_done[mob.name] = now
        end
    end
end)
-- others_only = true: you are fine but someone else in the party got hit. Then only the
-- party medic runs (no Waltz or items on yourself).
local function Try_Clear(entry, buff_name, others_only)
    medic_skip_self = others_only and true or false
    medic_retry = others_only and (OTHERS_WINDOW + 5) or MEDIC_RETRY
    if others_only then
        for _, spell in ipairs(entry.spells or {}) do
            if Can_Self_Spell(spell) then
                return Party_Medic_Cast(spell, buff_name) and true or false
            end
        end
        return false
    end
    -- 1) DNC (main or sub): Healing Waltz comes first, not Erase and friends.
    if Can_Healing_Waltz() then
        Say('Pharmacy: Healing Waltz (' .. buff_name .. ')')
        return Use_Healing_Waltz()
    end
    -- 2) Spells your current jobs can actually cast (never a spell you only learned).
    for _, spell in ipairs(entry.spells or {}) do
        if Can_Self_Spell(spell) then
            if Party_Medic_Cast(spell, buff_name) then
                return true
            end
            Say('Pharmacy: ' .. spell .. ' (' .. buff_name .. ')')
            return Cast_Self(spell)
        end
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
function Pharmacy_Ignore_Poison()
    return settings and settings.pharmacy_ignore_poison and true or false
end
function Pharmacy_Ignore_Poison_Set(on)
    if not settings then
        return
    end
    settings.pharmacy_ignore_poison = on and true or false
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    Say(on and 'Poison is now IGNORED by Pharmacy (poison food friendly).' or 'Pharmacy will clear poison again.')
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
    -- Order when several effects are on: curse first, then paralysis, then everything
    -- else (table order), and blind last.
    local PRIORITY = { curse = 1, paralysis = 2, blind = 99 }
    local ordered = {}
    for i, entry in ipairs(DEBUFF_TABLE) do
        ordered[#ordered + 1] = { entry = entry, rank = PRIORITY[entry.key] or 50, i = i }
    end
    table.sort(ordered, function(a, b)
        if a.rank ~= b.rank then
            return a.rank < b.rank
        end
        return a.i < b.i
    end)
    for _, item in ipairs(ordered) do
      local entry = item.entry
      -- Poison Ignore: some people eat poison food on purpose; leave poison alone.
      if not (entry.key == 'poison' and Pharmacy_Ignore_Poison()) then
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
        elseif others_hit[entry.key] and now - others_hit[entry.key] < OTHERS_WINDOW and Pharmacy_Party_On() then
            -- You are clear, but a party member reported this effect: still treat the party.
            if Try_Clear(entry, entry.buffs[1], true) then
                return
            end
        end
      end
    end
end
-- Pharmacy is a utility for manual play too, so it works whether Domo is stopped, running, or a
-- follower still waiting for its leader. The follower gate must never swallow its commands.
local Pharmacy_Tick_Inner = Pharmacy_Tick
function Pharmacy_Tick()
    if Follower_Gate_Bypass then Follower_Gate_Bypass(true) end
    local ok, err = pcall(Pharmacy_Tick_Inner)
    if Follower_Gate_Bypass then Follower_Gate_Bypass(false) end
    if not ok then error(err, 0) end
end
