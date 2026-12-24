-- ============================================================================
-- PartyBuffs.lua
-- Combined roster scanning, 0x076 party buff tracking, rez, doom, and cleanse.
-- ============================================================================
local TRUST_PARTY_KEYS = { 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }
local WEAKNESS_BUFF_ID = 1
local RAISE_RANGE = 17
party_buffs = party_buffs or {}
rez_pause_active = rez_pause_active or false
party_follow_override = party_follow_override or false
party_rez_busy = party_rez_busy or false
regroup_active = regroup_active or false
go_home_active = go_home_active or false

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end
local function Opt(name, default)
    local v = (party_commands or {})[name]
    if v == nil then return default end
    return v
end
local function Chat(msg)
    if Party_Say then
        Party_Say(msg)
    else
        windower.send_command('input /p ' .. tostring(msg))
    end
end

-- ROSTER / BUFFS
-- Real players only (trusts excluded). dead = 0 HP in this zone, but only
-- once it has held for a few seconds and the member has been in the party a
-- while: a player who has just joined (or just zoned) shows 0 HP until their
-- data arrives, and that must not look like a corpse.
local member_seen = {}
local dead_since = {}
local DEAD_CONFIRM_SECONDS = 4
local NEW_MEMBER_GRACE_SECONDS = 15
local function Roster()
    local out = {}
    local now = os.clock()
    local present = {}
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    local info = windower.ffxi.get_info()
    if not party or not me or not info then
        return out
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local m = party[key]
        if m and m.name and not Is_Trust_Member(m) then
            local mob = m.mob
            local is_me = (m.name == me.name)
            local in_zone = (m.zone == nil) or (m.zone == info.zone)
            present[m.name] = true
            member_seen[m.name] = member_seen[m.name] or now
            local raw_dead = in_zone and m.hp ~= nil and m.hp <= 0
                and (m.hpp == nil or m.hpp <= 0)
            local dead
            if is_me then
                dead = (me.vitals and me.vitals.hp and me.vitals.hp <= 0) and true or false
            else
                if raw_dead then
                    dead_since[m.name] = dead_since[m.name] or now
                else
                    dead_since[m.name] = nil
                end
                dead = raw_dead
                    and (now - dead_since[m.name]) >= DEAD_CONFIRM_SECONDS
                    and (now - member_seen[m.name]) >= NEW_MEMBER_GRACE_SECONDS
            end
            out[#out + 1] = {
                m = m,
                name = m.name,
                id = mob and mob.id or nil,
                mob = mob,
                job = Get_Party_Member_Job(m),
                dist = mob and type(mob.distance) == 'number' and math.sqrt(mob.distance) or nil,
                in_zone = in_zone,
                dead = dead and true or false,
                is_me = is_me,
            }
        end
    end
    for name in pairs(member_seen) do
        if not present[name] then
            member_seen[name] = nil
            dead_since[name] = nil
        end
    end
    return out
end
-- Party buffs packet (others only; never ourselves). Each entry is 0x30
-- bytes from offset 0x04: id(4) index(2) ?(2) bitmask(8) buffs(32).
-- Buff id = byte + 256 * (two bits from the mask).
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x076 then
        return
    end
    for k = 0, 4 do
        local base = 4 + k * 48
        local b1, b2, b3, b4 = data:byte(base + 1, base + 4)
        if b1 then
            local pid = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
            if pid ~= 0 then
                local set = {}
                for n = 1, 32 do
                    local low = data:byte(base + 16 + n)
                    local mask = data:byte(base + 8 + math.floor((n - 1) / 4) + 1)
                    if low and mask then
                        local high = math.floor(mask / (2 ^ (((n - 1) % 4) * 2))) % 4
                        local bid = low + 256 * high
                        if bid ~= 255 then
                            set[bid] = true
                        end
                    end
                end
                party_buffs[pid] = set
            end
        end
    end
end)
local function Buff_Set(entry)
    if entry.is_me then
        local p = windower.ffxi.get_player()
        local set = {}
        for _, b in pairs((p and p.buffs) or {}) do
            set[b] = true
        end
        return set
    end
    return (entry.id and party_buffs[entry.id]) or {}
end
local function Buff_Name(bid)
    local b = res.buffs[bid]
    return b and b.en and string.lower(b.en) or nil
end
-- SPELL / ITEM HELPERS
local known_cache = nil
-- The spell, if our main or sub job knows it at our (synced) level.
local function Spell_Capable(spell_name)
    local spell = res.spells:with('name', spell_name)
    if not spell or not spell.levels then
        return nil
    end
    local known = known_cache or windower.ffxi.get_spells()
    if not (known and known[spell.id]) then
        return nil
    end
    local p = windower.ffxi.get_player()
    if not p then
        return nil
    end
    local ml = spell.levels[p.main_job_id]
    if ml and (p.main_job_level or 0) >= ml then
        return spell
    end
    local sl = p.sub_job_id and spell.levels[p.sub_job_id]
    if sl and (p.sub_job_level or 0) >= sl then
        return spell
    end
    return nil
end
local function Item_Id(name)
    local it = res.items:with('en', name)
    return it and it.id or nil
end
local function Count_Item(name)
    local id = Item_Id(name)
    if not id then
        return 0
    end
    local items = windower.ffxi.get_items()
    local bag = items and items.inventory
    local n = 0
    if bag then
        for i = 1, (bag.max or 80) do
            local e = bag[i]
            if e and e.id == id then
                n = n + (e.count or 1)
            end
        end
    end
    return n
end
-- REZ
-- Order: WHM, SCH, RDM, PLD, then anyone else whose sub job can raise (GEO
-- /WHM, GEO/RDM...). Each waits its turn so only one casts; "rezzing" in
-- party chat tells the others to stand down.
local RAISE_TIERS = { 'Arise', 'Raise III', 'Raise II', 'Raise' }
local RAISE_RANK = { WHM = 1, SCH = 2, RDM = 3, PLD = 4 }
local rez_first_seen = {}
local rez_started_at = {}
local rez_announced = {}
local rez_claim_until = 0
local rez_walking = false
local rez_pause_since = nil
local regroup_run = 0
local regroup_walking = false
local function Sync_Override()
    party_follow_override = (rez_walking or regroup_walking) and true or false
end
local function Best_Raise()
    for _, name in ipairs(RAISE_TIERS) do
        if Spell_Capable(name) then
            return name
        end
    end
    return nil
end
local function Rank_Of(e)
    return RAISE_RANK[e.job or ''] or 5
end
-- How long this character waits before acting, by its place in line.
local function My_Turn_Delay(roster, step, last_ditch_extra)
    local alive = {}
    for _, e in ipairs(roster) do
        if not e.dead and e.in_zone then
            alive[#alive + 1] = e
        end
    end
    table.sort(alive, function(a, b)
        local ra, rb = Rank_Of(a), Rank_Of(b)
        if ra ~= rb then
            return ra < rb
        end
        return a.name < b.name
    end)
    for i, e in ipairs(alive) do
        if e.is_me then
            return (i - 1) * step + ((Rank_Of(e) == 5) and last_ditch_extra or 0)
        end
    end
    return nil
end
local function Rez_Tick(roster, me)
    local now = os.clock()
    local dead = {}
    for _, e in ipairs(roster) do
        if e.dead and not e.is_me then
            dead[#dead + 1] = e
            rez_first_seen[e.name] = rez_first_seen[e.name] or now
        end
    end
    for name in pairs(rez_first_seen) do
        local still = false
        for _, e in ipairs(dead) do
            if e.name == name then
                still = true
            end
        end
        if not still then
            rez_first_seen[name] = nil
            rez_started_at[name] = nil
        end
    end
    party_rez_busy = false
    local was_walking = rez_walking
    rez_walking = false
    if #dead > 0 and not me.dead and now >= rez_claim_until then
        local spell_name = Best_Raise()
        local delay = spell_name and My_Turn_Delay(roster, Opt('rez_step', 4), Opt('rez_last_ditch_wait', 10))
        if delay then
            table.sort(dead, function(a, b)
                return rez_first_seen[a.name] < rez_first_seen[b.name]
            end)
            for _, v in ipairs(dead) do
                -- Semi-Auto does not walk to the body; only rez what is already in range.
                if v.mob and v.dist and (now - rez_first_seen[v.name]) >= delay
                    and (v.dist <= RAISE_RANGE or not Mode_May_Move or Mode_May_Move())
                then
                    rez_started_at[v.name] = rez_started_at[v.name] or now
                    if (now - rez_started_at[v.name]) <= Opt('rez_give_up', 90) then
                        party_rez_busy = true
                        if v.dist > RAISE_RANGE then
                            rez_walking = true
                            Sync_Override()
                            windower.ffxi.follow(v.mob.index)
                        else
                            rez_walking = true
                            Sync_Override()
                            windower.ffxi.follow(0)
                            if Cast_Spell_On(spell_name, v.name) then
                                if not rez_announced[v.name] or now - rez_announced[v.name] >= 12 then
                                    rez_announced[v.name] = now
                                    Chat('rezzing')
                                end
                            end
                        end
                        break
                    end
                end
            end
        end
    end
    if was_walking and not rez_walking then
        windower.ffxi.follow(0)
    end
    Sync_Override()
end
-- Death_Monitor (Domo.lua) calls these.
-- NOTE: Party_Death_Begin, Party_Rez_Timeout, and Accept_Raise live in Logic/Combat/Party/DeathLogic.lua.
local function Cleanse_Tick(roster)
    if not settings.cure_active then
        return
    end
    local now = os.clock()
    local ignore = {}
    local info = windower.ffxi.get_info()
    local in_krt = info and info.zone == 190
    for _, n in ipairs(Opt('cleanse_ignore', {})) do
        local key = string.lower(n)
        -- Evasion Down is ignored only in King Ranperre's Tomb. Outside KRT,
        -- it remains eligible for normal cleansing even if an older saved
        -- settings file still contains it in cleanse_ignore.
        if key ~= 'evasion down' or in_krt then
            ignore[key] = true
        end
    end
    if in_krt then
        ignore['evasion down'] = true
    end
    local delay = My_Turn_Delay(roster, Opt('cleanse_step', 2), 0)
    if not delay then
        return
    end
    local seen_now = {}
    local best
    for _, e in ipairs(roster) do
        if e.in_zone and not e.dead and (e.is_me or (e.dist and e.dist <= 20)) then
            for bid in pairs(Buff_Set(e)) do
                local nm = Buff_Name(bid)
                local spell_name = nm and CLEANSE_SPELL[nm]
                if spell_name and not ignore[nm] and Spell_Capable(spell_name) then
                    local key = e.name .. ':' .. nm
                    seen_now[key] = true
                    cleanse_seen[key] = cleanse_seen[key] or now
                    local wait = (nm == 'doom') and (delay / 2) or delay
                    if now - cleanse_seen[key] >= wait and (cleanse_cd[key] or 0) <= now then
                        local pri = CLEANSE_PRIORITY[nm] or 99
                        if not best or pri < best.pri then
                            best = { e = e, spell = spell_name, key = key, pri = pri }
                        end
                    end
                end
            end
        end
    end
    for key in pairs(cleanse_seen) do
        if not seen_now[key] then
            cleanse_seen[key] = nil
        end
    end
    if best then
        local target = best.e.is_me and '<me>' or best.e.name
        if Cast_Spell_On(best.spell, target) then
            cleanse_cd[best.key] = now + 6
        end
    end
end
-- Our own doom: say it ONCE, use Holy Water, healers cast Cursna meanwhile.
local function Doom_Self_Tick(me)
    local doomed = false
    for bid in pairs(Buff_Set(me)) do
        if Buff_Name(bid) == 'doom' then
            doomed = true
            break
        end
    end
    if not doomed then
        doom_announced = false
        holy_tries = 0
        return
    end
    if not doom_announced then
        doom_announced = true
        Chat('Doomed — Cursna please!')
    end
    if Opt('doom_holy_water', true)
        and holy_tries < Opt('holy_water_tries', 8)
        and (not holy_last or os.clock() - holy_last >= 4)
        and not isCasting
        and (isBusy or 0) == 0
        and not Is_Moving()
        and Count_Item('Holy Water') > 0
    then
        holy_last = os.clock()
        holy_tries = holy_tries + 1
        windower.send_command('input /item "Holy Water" <me>')
        isBusy = Action_Delay
    end
end
