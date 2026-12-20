-- ============================================================================
-- Logic/Combat/Jobs/GeoLogic.lua
-- Entrust helpers, GEO Luopan/Blaze/Frailty tracking, and Schedule_Follow_Up.
-- ============================================================================
-- ENTRUST HELPERS
entrust_last_cast   = entrust_last_cast   or {}
entrust_last_target = entrust_last_target or {}
entrust_warn_last   = entrust_warn_last   or {}
ENTRUST_BUBBLE_DURATION = 300 -- seconds; a player holds ONE Indi, so don't overwrite another entrust spell's target within this window
local function Member_Job(m)
    return Get_Party_Member_Job(m)
end
function Party_Has_BRD(party)
    if not party then return false end
    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
        local m = party[key]
        if m and m.name and not (m.mob and m.mob.is_npc) then
            if Member_Job(m) == 'BRD' then
                return true
            end
        end
    end
    return false
end

local function Entrust_Candidate_Ok(key, m, me_zone)
    return key ~= 'p0'                     -- Entrust is never self-cast
        and m
        and m.name
        and m.hp and m.hp > 0
        and m.mob
        and m.mob.id
        and m.zone == me_zone
        and not m.mob.is_npc               -- players only, no trusts
        and m.mob.distance
        and math.sqrt(m.mob.distance) <= 20
end
-- Names already holding a *different* entrust spell from us.
local function Entrust_Claimed(this_spell, now)
    local claimed = {}
    for spell, rec in pairs(entrust_last_target) do
        if spell ~= this_spell and rec and now - rec.at < ENTRUST_BUBBLE_DURATION then
            claimed[rec.name] = true
        end
    end
    return claimed
end
-- The ONE other player in the party, or nil when there is none or more
-- than one. A member we cannot see (other zone) counts as a player, since
-- trusts are always next to us.
local function Only_Other_Player(party)
    local found, count = nil, 0
    for _, key in ipairs({'p1','p2','p3','p4','p5'}) do
        local m = party[key]
        if m and m.name and not (m.mob and m.mob.is_npc) then
            found, count = { key = key, m = m }, count + 1
        end
    end
    if count == 1 then
        return found
    end
    return nil
end
-- Supports targets = { jobs = {...} } (priority order),
-- targets = { players_only = true, exclude_self = true } (any in-range player)
-- and targets = { lone_leader_unknown_job = true }: the only other player in
-- the party, when their job could not be read and they hold party leader.
function Find_Entrust_Target(eb, party, me_zone, now)
    local t = eb.targets
    if type(t) ~= 'table' or not party then return nil end
    local keys = {'p0','p1','p2','p3','p4','p5'}
    local claimed = Entrust_Claimed(eb.spell, now)
    if t.lone_leader_unknown_job then
        local only = Only_Other_Player(party)
        if only
            and Entrust_Candidate_Ok(only.key, only.m, me_zone)
            and Member_Job(only.m) == nil
            and party.party1_leader == only.m.mob.id
            and not claimed[only.m.name]
        then
            return only.m.name
        end
        return nil
    end
    if t.jobs then
        for _, job in ipairs(t.jobs) do
            for _, key in ipairs(keys) do
                local m = party[key]
                if Entrust_Candidate_Ok(key, m, me_zone)
                    and Member_Job(m) == job
                    and not claimed[m.name]
                then
                    return m.name
                end
            end
        end
        return nil
    end
    if t.players_only then
        for _, key in ipairs(keys) do
            local m = party[key]
            if Entrust_Candidate_Ok(key, m, me_zone) and not claimed[m.name] then
                return m.name
            end
        end
    end
    return nil
end
-- Set false once Entrust is working.
ENTRUST_DEBUG = false
--(ENTRUST_DEBUG == nil) and true or ENTRUST_DEBUG
local entrust_dbg_last = {}
function Entrust_Debug(key, msg)
    if not ENTRUST_DEBUG then return end
    local t = os.clock()
    if entrust_dbg_last[key] and t - entrust_dbg_last[key] < 5 then return end
    entrust_dbg_last[key] = t
    windower.add_to_chat(207, '[Domo][Entrust] ' .. msg)
end
-- Why Can_Cast_Ability said no, for the debug output.
function Ability_Block_Reason(name)
    local ability = res.job_abilities:with('name', name)
    if not ability then
        return 'not in resources'
    end
    local left = windower.ffxi.get_ability_recasts()[ability.recast_id]
    if left and left > 0 then
        return 'on recast, ' .. math.ceil(left) .. 's left'
    end
    if isCasting then
        return 'busy: still casting'
    end
    if isBusy > 0 then
        return 'busy: action delay'
    end
    return 'no reason found'
end
-- One line describing every party slot, for the debug output.
function Entrust_Party_Summary(party, me_zone)
    if not party then return 'no party table' end
    local out = {}
    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
        local m = party[key]
        if m and m.name then
            local d = m.mob and m.mob.distance and math.floor(math.sqrt(m.mob.distance)) or '?'
            out[#out + 1] = string.format('%s=%s(%s,%sy%s%s)', key, m.name,
                tostring(Get_Party_Member_Job(m) or 'job?'), tostring(d),
                (m.mob and m.mob.is_npc) and ',npc' or '',
                (m.zone ~= me_zone) and ',other zone' or '') ..
                ((party.party1_leader and m.mob and m.mob.id == party.party1_leader) and ',leader' or '')
        end
    end
    return #out > 0 and table.concat(out, ' ') or 'empty'
end
-- buffactive may be missing/stale in a standalone addon; fall back to scanning player.buffs.
function Has_Buff_Named(name)
    if buffactive and buffactive[name] then return true end
    local pl = windower.ffxi.get_player()
    if pl and pl.buffs then
        for _, id in ipairs(pl.buffs) do
            local b = res.buffs[id]
            if b and b.en == name then return true end
        end
    end
    return false
end
-- GEO Luopan lifecycle helpers.
-- Blaze state is tracked against the summoned pet ID. Unknown pets are treated
-- as unbuffed until this addon has evidence that Blaze of Glory empowered them.
geo_blaze_pet_id = geo_blaze_pet_id or nil
geo_blaze_pending = geo_blaze_pending or false
geo_blaze_pending_since = geo_blaze_pending_since or nil
geo_summon_pending = geo_summon_pending or false
geo_summon_blazed = geo_summon_blazed or false
geo_unbuffed_pet_id = geo_unbuffed_pet_id or nil
local GEO_LUOPAN_ENDING_ABILITIES = {
    'Concentric Pulse',
    'Radial Arcana',
    'Mending Halation',
}
local function Geo_Bind_Pending_Blaze_Pet(pet)
    if geo_blaze_pending and geo_blaze_pending_since
        and os.clock() - geo_blaze_pending_since > 15
        and not geo_summon_pending
    then
        geo_blaze_pending = false
        geo_blaze_pending_since = nil
    end
    if geo_summon_pending and pet and pet.id then
        if geo_summon_blazed then
            geo_blaze_pet_id = pet.id
            geo_unbuffed_pet_id = nil
        else
            geo_unbuffed_pet_id = pet.id
            geo_blaze_pet_id = nil
        end
        geo_summon_pending = false
        geo_summon_blazed = false
        return true
    end
    return false
end
local function Geo_Pet_Is_Blaze(pet)
    if not pet then return false end
    Geo_Bind_Pending_Blaze_Pet(pet)
    if geo_blaze_pet_id ~= nil and pet.id == geo_blaze_pet_id then
        return true
    end
    -- A Luopan not summoned and classified by this running addon is unknown.
    -- Treat it as protected rather than risk destroying a Blaze-enhanced pet.
    return geo_unbuffed_pet_id == nil or pet.id ~= geo_unbuffed_pet_id
end
function Geo_Confirm_Luopan_Summon(was_blazed)
    geo_summon_pending = true
    geo_summon_blazed = was_blazed and true or false
end
-- Geo-Frailty is cached once per mob in debuff_last_cast, and the cached record
-- skips the whole GEO block. When the Luopan dies the record has to go, or the
-- same mob never gets Frailty again. This keeps its own watch table instead of
-- leaning on geo_summon_pending, which only clears when something happens to
-- call Geo_Pet_Is_Blaze with a live pet and can otherwise stay true forever.
geo_frailty_watch = geo_frailty_watch or {}  -- [spell_key] = { since, pet_seen }
local GEO_LUOPAN_SPAWN_GRACE = 15            -- seconds to wait for a fresh Luopan to appear
local function Geo_Refresh_Frailty_Record(target, pet)
    if current_job ~= 'GEO' or not target or not target.id then return end
    local spell_key = tostring(target.id) .. ':Geo-Frailty'
    if not debuff_last_cast[spell_key] then
        geo_frailty_watch[spell_key] = nil
        return
    end
    local now = os.clock()
    local w = geo_frailty_watch[spell_key]
    if not w then
        w = { since = now, pet_seen = false }
        geo_frailty_watch[spell_key] = w
    end
    if pet then
        w.pet_seen = true
        return
    end
    -- No Luopan right now.
    if pending_cast and pending_cast.geo_summon then return end
    -- Just cast: give the new Luopan time to spawn before calling it dead.
    -- If one never shows up, fall through and recast anyway.
    if not w.pet_seen and now - w.since < GEO_LUOPAN_SPAWN_GRACE then return end
    debuff_last_cast[spell_key] = nil
    debuff_last_cast['before:' .. spell_key] = nil
    geo_frailty_watch[spell_key] = nil
end
local function Geo_Handle_Luopan_Before_Frailty(pet)
    if current_job ~= 'GEO' or not pet then return false end
    local pet_hpp = pet.hpp or 100
    -- Recovery abilities are always permitted, including on a Blaze Luopan.
    if pet_hpp <= 30 and Can_Cast_Ability('Dematerialize') then
        Cast_Ability('Dematerialize')
        self_ability_last_cast['Dematerialize'] = os.clock()
        return true
    end
    if pet_hpp <= 40 and Can_Cast_Ability('Life Cycle') then
        Cast_Ability('Life Cycle')
        self_ability_last_cast['Life Cycle'] = os.clock()
        return true
    end
    -- Never destroy a Luopan known to have been summoned with Blaze of Glory.
    if Geo_Pet_Is_Blaze(pet) then
        return false
    end
    -- An unbuffed Luopan may be ended to make room for Geo-Frailty on the
    -- newly selected enemy. Only do this after the recovery options above
    -- are not currently usable.
    local recovery_available =
        (pet_hpp <= 30 and Can_Cast_Ability('Dematerialize'))
        or (pet_hpp <= 40 and Can_Cast_Ability('Life Cycle'))
    if recovery_available then return false end
    for _, ability_name in ipairs(GEO_LUOPAN_ENDING_ABILITIES) do
        if Can_Cast_Ability(ability_name) then
            Cast_Ability(ability_name)
            self_ability_last_cast[ability_name] = os.clock()
            -- The old pet is expected to disappear; clear any stale identity.
            geo_blaze_pet_id = nil
            return true
        end
    end
    return false
end
-- Follow-up abilities (notably Ecliptic Attrition) wait for the newly created
-- Luopan rather than firing before the geomancy spell has finished summoning it.
function Schedule_Follow_Up(ability_name, wait_for_pet)
    coroutine.schedule(function()
        local deadline = os.clock() + 15
        coroutine.sleep(2.5)
        while os.clock() < deadline do
            local pet_ok = not wait_for_pet
                or windower.ffxi.get_mob_by_target('pet') ~= nil
            if pet_ok and not isCasting and Can_Cast_Ability(ability_name) then
                Cast_Ability(ability_name)
                return
            end
            coroutine.sleep(0.5)
        end
    end, 0)
end
-- True while a debuff is due on the current target and can be cast now.
-- Combat and the skillchain monitor yield to Buff_Tick so RDM applies debuffs first.
