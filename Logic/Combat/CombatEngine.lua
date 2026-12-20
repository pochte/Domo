-- ============================================================================
-- Logic/Combat/CombatEngine.lua
-- Weaponskill selection, Engine(), SC_Monitor, DNC actions, Buff/Cure
-- monitors extracted from Domo.lua.
-- ============================================================================

function Next_WS()
local closers = Get_WS_Closers()
if not closers or #closers == 0 then return nil end
local ws = closers[ws_index]
ws_index = (ws_index % #closers) + 1
return ws
end
-- NOTE: HeadingTo, TurnToTarget and Combat now live in TargetLogic.lua.
-- NOTE:
-- Origin_Distance, Set_Origin and Path_To_Origin are now supplied by
-- TargetLogic.lua. They are intentionally not redefined here.
-- NOTE:
-- Is_Player_Pet, Find_Named_Target, Is_Targetable_Monster,
-- Find_Nearest_Target, Get_Party_Claim_Ids, Find_Party_Target,
-- Is_Legitimate_Target, Choose_Target, Follow_Monitor,
-- Target_Monitor and Targeting are supplied by TargetLogic.lua.
-- Their duplicate implementations have been removed from this file.
-- ENGINE
function Engine()
while Start_Engine do
local player = windower.ffxi.get_player()
if player then
Update_Job_Profile()
buffactive = convert_buff_list(player.buffs or {})
if Follower_Idle and Follower_Idle() then
-- FOLLOWER SAFETY: do nothing until the leader has started.
elseif isBusy < 1 then
if COR_Roll_Tick then pcall(COR_Roll_Tick) end
pcall(Combat)
else
isBusy = isBusy - 1
end
end
coroutine.sleep(1)
end
end
function SC_Monitor()
while Start_Engine do
local player = windower.ffxi.get_player()
if player
and not ((current_job == 'RDM' or current_job == 'GEO') and Debuff_Pending and Debuff_Pending())
and player.status == 1
and isBusy < 1
and player.vitals.tp >= 1000
and not (Follower_Idle and Follower_Idle())
then
local target = windower.ffxi.get_mob_by_target('t')
if target and sc_ready and sc_ready(target.id) then
local chain = Get_WS_Chain()
if chain then
-- Ordered chain: step N has landed, so entry N + 1 is next.
-- Past the last entry the chain is finished; the opener fires
-- again once the window is gone.
local step = sc_get_step and sc_get_step(target.id)
local nxt = step and chain[step + 1]
if nxt and player.vitals.tp >= nxt[2] then
windower.send_command('input /ws \"' .. nxt[1] .. '\" <t>')
isBusy = Action_Delay
dnc_flourish_pending = true
end
elseif ws_mode == 'party' then
-- Partychain: continue the open skillchain with the best weaponskill we
-- can use right now, whoever started it. Nothing continues it: do nothing,
-- the burst takes the end of the chain.
local ranked = sc_rank_ws and sc_rank_ws(target.id, Get_Party_Prefer()) or {}
local best = ranked[1]
if best and active_profile and active_profile.use_weaponskills ~= false then
windower.send_command('input /ws \"' .. best.name .. '\" <t>')
isBusy = Action_Delay
dnc_flourish_pending = true
end
else
local options = sc_get_ws(target.id) or {}
local fired = false
for _, ws in ipairs(options) do
if fired then break end
for _, closer in ipairs(Get_WS_Closers() or {}) do
if ws == closer then
windower.send_command('input /ws \"' .. closer .. '\" <t>')
isBusy = Action_Delay
dnc_flourish_pending = true
fired = true
break
end
end
end
end
end
end
coroutine.sleep(0.5)
end
end
-- COMBAT
-- DNC ROTATION
function Try_DNC_Actions()
local player = windower.ffxi.get_player()
if not player or not player.vitals then return false end
if player.vitals.hpp and player.vitals.hpp <= 50 then
for _, waltz in ipairs(DNC_WALTZ_TIERS) do
local ability = res.job_abilities:with('name', waltz)
if ability
and Can_Cast_Ability(waltz)
and player.vitals.mp >= (ability.mp_cost or 0)
then
DomoLog.line(
167,
'[Domo] Emergency Waltz -- ' ..
waltz .. ' (' .. player.vitals.hpp .. '% HP)'
)
Cast_Ability(waltz)
return true
end
end
end
local target = windower.ffxi.get_mob_by_target('t')
if not target
or not target.distance
or math.sqrt(target.distance) > 5
then
return false
end
local stacks = buffactive['Finishing Move'] or 0
if (stacks >= 5 or dnc_flourish_pending)
and Can_Cast_Ability('Reverse Flourish')
then
windower.send_command('input /ja "Reverse Flourish" <me>')
isBusy = Action_Delay
dnc_flourish_pending = false
return true
end
if stacks < 5 and Can_Cast_Ability('Box Step') then
windower.send_command('input /ja "Box Step" <t>')
isBusy = Action_Delay
return true
end
return false
end
-- NOTE: Can_Cast_Spell, Cast_Spell, Cast_Spell_On, Cast_Ability (and the
-- other cast helpers) live in Logic/Combat/JobLogic.lua.
-- BUFF SYSTEM
-- True when at least one self buff is due and castable right now (used to let a buff
-- go before an ordinary nuke, see Combat.lua).
function Buffs_Due_Now()
if not settings.buffs_active or not active_profile then return false end
local now = os.clock()
for _, buff in ipairs(active_profile.self_buffs or {}) do
local name = buff.name
if Job_Override_Name then name = Job_Override_Name(buff.name, current_job) end
if name then
local last = self_buff_last_cast[name]
if (not last or now - last >= (buff.interval or 20) * 60) and Can_Cast_Spell(name) then
return true
end
end
end
return false
end
function Buff_Tick()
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
-- 1. DEBUFF LOGIC (With require_no_pet & post-ability logic)
if active_profile.debuffs then
Ensure_Debuff_Target()
local target = windower.ffxi.get_mob_by_target('t')
local pet = windower.ffxi.get_mob_by_target('pet')
if target
and target.hpp
and target.hpp > 0
and not Is_Blacklisted(target.name)
then
for _, debuff in ipairs(active_profile.debuffs) do
local last = debuff_last_cast[debuff.name]
local interval = (debuff.interval or 1) * 60
local pet_ok = true
if debuff.require_no_pet and pet then
pet_ok = false
end
-- GEO failsafe: if the profile marks a Luopan-creating geomancy spell
-- for pet recovery, a missing pet overrides the normal per-spell timer.
-- A living pet still blocks this path via require_no_pet above.
local pet_recovery_due = debuff.recast_if_no_pet and not pet
local debuff_due = pet_recovery_due or not last or now - last >= interval
if pet_ok and debuff_due then
-- Pre-ability check (e.g., Blaze of Glory)
if debuff.use_ability_before
and Can_Cast_Ability(debuff.use_ability_before)
then
Cast_Ability(debuff.use_ability_before)
return
end
local spell_target = debuff.target or '<t>'
local spell = res.spells:with('name', debuff.name)
if spell and Cast_Spell_On(debuff.name, spell_target) then
pending_cast = {
store = debuff_last_cast,
key = debuff.name,
spell_id = spell.id,
sent_at = now,
}
-- Post-ability sequence (e.g., Ecliptic Attrition)
if debuff.use_ability_after then
local follow_up = debuff.use_ability_after
coroutine.schedule(function()
coroutine.sleep(2.5)
if Can_Cast_Ability(follow_up) then
Cast_Ability(follow_up)
end
end, 0)
end
return
end
end
end
end
end
-- 2. JOB ABILITIES
for _, ability_name in ipairs(active_profile.job_abilities or {}) do
if Can_Cast_Ability(ability_name) then
Cast_Ability(ability_name)
return
end
end
-- 3. SELF BUFFS
for _, buff in ipairs(active_profile.self_buffs or {}) do
-- Settings beat the profile: e.g. the RDM Enspell wheel replaces the profile's Enfire II.
local buff_name = buff.name
if Job_Override_Name then buff_name = Job_Override_Name(buff.name, current_job) end
local interval = (buff.interval or 20) * 60
local last = self_buff_last_cast[buff_name]
if buff_name and (not last or now - last >= interval) then
-- Optional ability first (GEO Bolster before the Indi spell). Skipped while its own
-- buff is still up; the spell itself follows on the next pass.
if buff.use_ability_before
and not (Has_Buff_Named and Has_Buff_Named(buff.use_ability_before))
and Can_Cast_Ability(buff.use_ability_before)
then
Cast_Ability(buff.use_ability_before)
return
end
local spell = res.spells:with('name', buff_name)
if spell and Cast_Spell_On(buff_name, '<me>') then
pending_cast = {
store = self_buff_last_cast,
key = buff_name,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
-- 4. SELF ABILITIES (Extended Pet & MP logic)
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
-- Haste Samba and other gated abilities: never spam out of combat.
-- Self_Ability_Gates_Ok returns false for Haste Samba (handled by Combat).
local gates_ok = true
if Self_Ability_Gates_Ok then
gates_ok = Self_Ability_Gates_Ok(ab, player)
end
if pet_ok and mp_ok and gates_ok and Can_Cast_Ability(ab.name) then
Cast_Ability(ab.name)
self_ability_last_cast[ab.name] = now
return
elseif due and not gates_ok then
-- Mark the interval so we do not re-check every tick while gated.
self_ability_last_cast[ab.name] = now
end
end
end
-- 5. ENTRUST BUFFS
-- 5. ENTRUST BUFFS
if active_profile.entrust_buffs then
local info = windower.ffxi.get_info()
local me_zone = info and info.zone
local party = windower.ffxi.get_party()
entrust_ability_last_success =
entrust_ability_last_success or {}
for _, eb in ipairs(active_profile.entrust_buffs) do
local interval = (eb.interval or 1) * 60
local last = entrust_last_cast[eb.spell]
if not last or now - last >= interval then
local chosen_target = nil
-- Find an eligible party member for Entrust.
if type(eb.targets) == 'table'
and type(eb.targets.jobs) == 'table'
and party
then
for _, job in ipairs(eb.targets.jobs) do
if chosen_target then
break
end
for _, key in ipairs({
'p0', 'p1', 'p2', 'p3', 'p4', 'p5'
}) do
local member = party[key]
local mob = member and member.mob
if member
and member.name
and mob
and mob.id
and member.zone == me_zone
and not mob.is_npc
and key ~= 'p0'
and member.main_job == job
and mob.distance
and math.sqrt(mob.distance) <= 20
then
chosen_target = member.name
break
end
end
end
end
if chosen_target then
local ability_name = eb.ability or 'Entrust'
local last_attempt =
entrust_ability_last_attempt[ability_name]
local last_success =
entrust_ability_last_success[ability_name]
-- Attempt Entrust at most once every five seconds.
if not last_attempt or now - last_attempt >= 5 then
entrust_ability_last_attempt[ability_name] = now
if Can_Cast_Ability(ability_name) then
Cast_Ability(ability_name)
entrust_ability_last_success[ability_name] = now
else
-- A failed readiness check invalidates any
-- previous authorization to cast the Indi spell.
entrust_ability_last_success[ability_name] = nil
return
end
-- Allow the ability command time to process.
return
end
-- Don't cast Indi if the latest ability attempt failed.
if not last_success or last_success < last_attempt then
return
end
local spell = res.spells:with('name', eb.spell)
if spell
and Cast_Spell_On(eb.spell, chosen_target)
then
pending_cast = {
store = entrust_last_cast,
key = eb.spell,
spell_id = spell.id,
sent_at = now,
}
-- Consume the authorization after sending the spell.
entrust_ability_last_success[ability_name] = nil
return
end
end
end
end
end
-- 6. PARTY BUFFS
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
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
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
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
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
if m.main_job == job then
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
-- 7. HASTE HANDLING
if active_profile.haste_active and not active_profile.party_buffs then
local self_interval = (active_profile.haste_self_interval or 20) * 60
local self_last = haste_last_cast.me
local haste_spell = active_profile.haste_spell or 'Haste II'
if not self_last or now - self_last >= self_interval then
local spell = res.spells:with('name', haste_spell)
if spell and Cast_Spell_On(haste_spell, '<me>') then
pending_cast = {
store = haste_last_cast,
key = 'me',
spell_id = spell.id,
sent_at = now,
}
return
end
end
local party_interval = (active_profile.haste_party_interval or 6) * 60
local haste_targets = active_profile.haste_targets
local me_zone = windower.ffxi.get_info().zone
if haste_targets == 'ALL_PLAYERS' then
haste_targets = {}
local party = windower.ffxi.get_party()
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and key ~= 'p0'
and m.zone == me_zone
and not m.mob.is_npc
and not Is_Haste_Blacklisted(m.name)
and m.mob.distance
and math.sqrt(m.mob.distance) <= 20
then
haste_targets[#haste_targets + 1] = m.name
end
end
end
end
for _, tname in ipairs(haste_targets or {}) do
local last = haste_last_cast[tname]
if not last or now - last >= party_interval then
local spell = res.spells:with('name', haste_spell)
if spell and Cast_Spell_On(haste_spell, tname) then
pending_cast = {
store = haste_last_cast,
key = tname,
spell_id = spell.id,
sent_at = now,
}
return
end
end
end
end
-- 8. REFRESH HANDLING
if active_profile.refresh_targets and not active_profile.party_buffs then
local refresh = active_profile.refresh_targets
local interval = (refresh.interval or 6) * 60
local spell_name = refresh.spell or 'Refresh III'
local me_zone = windower.ffxi.get_info().zone
local party = windower.ffxi.get_party()
if party then
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m
and m.name
and m.mob
and m.mob.id
and m.zone == me_zone
and not m.mob.is_npc
and m.mob.distance
and math.sqrt(m.mob.distance) <= 20
then
local allowed = false
for _, job in ipairs(refresh.jobs or {}) do
if m.main_job == job then
allowed = true
break
end
end
if allowed then
local cache_key = 'refresh:' .. m.name
local last = refresh_last_cast[cache_key]
if not last or now - last >= interval then
local spell = res.spells:with('name', spell_name)
if spell and Cast_Spell_On(spell_name, m.name) then
pending_cast = {
store = refresh_last_cast,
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
end
end
function Buff_Monitor()
while Start_Engine do
-- FOLLOWER SAFETY: no buffing until the leader has started.
if not (Follower_Idle and Follower_Idle()) then
Yield_Safe_Pcall(Buff_Tick)
end
coroutine.sleep(1)
end
end
-- AUTOMATIC CURING
function Party_Has_WHM()
local party = windower.ffxi.get_party()
if not party then return false end
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m then
if m.main_job == 'WHM' or m.job == 'WHM' then
return true
end
if m.mob and m.mob.main_job == 'WHM' then
return true
end
end
end
return false
end
function Cure_Bot_Tick()
if not settings.cure_active or not active_profile then return end
Update_Job_Profile()
local cure_active = active_profile.cure_bot_active
if current_job == 'SCH' and active_profile.cure_bot_if_no_whm then
cure_active = not Party_Has_WHM()
end
-- FAILSAFE CURING
local failsafe = false
if not cure_active and active_profile.emergency_cure then
cure_active = true
failsafe = true
end
if not cure_active then return end
if pending_cast and os.clock() - pending_cast.sent_at > 10 then
pending_cast = nil
end
if isBusy > 0 or isCasting or pending_cast then return end
local player = windower.ffxi.get_player()
if not player then return end
local party = windower.ffxi.get_party()
if not party then return end
local worst_member, worst_hpp = nil, 999
for _, key in ipairs({'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}) do
local m = party[key]
if m and m.hp and m.hp > 0 and m.hpp and m.hpp < worst_hpp then
worst_hpp = m.hpp
worst_member = m
end
end
local threshold =
failsafe
and (active_profile.emergency_cure_threshold or 25)
or 75
if not worst_member or worst_hpp > threshold then return end
local target_name =
worst_member.name
or (worst_member.mob and worst_member.mob.name)
if not target_name then return end
local max_hp = worst_member.hp / (worst_hpp / 100)
local missing_hp = math.floor(max_hp - worst_member.hp)
if missing_hp <= 0 then return end
local target = (target_name == player.name) and '<me>' or target_name
if failsafe then
DomoLog.line(
167,
'[Domo] Failsafe cure -- ' ..
target_name .. ' at ' .. worst_hpp .. '% HP, no healer response'
)
end
for _, tier in ipairs(active_profile.cure_tiers or {}) do
local min_m = tier.min_missing or 0
local max_m = tier.max_missing or 999999
if missing_hp >= min_m and missing_hp <= max_m then
for _, spell_name in ipairs(tier.spells) do
if Cast_Spell_On(spell_name, target) then
return
end
end
return
end
end
end
function Cure_Monitor()
while Start_Engine do
-- FOLLOWER SAFETY: no curing until the leader has started.
if not (Follower_Idle and Follower_Idle()) then
pcall(Cure_Bot_Tick)
end
coroutine.sleep(0.5)
end
end
-- TRUST
function convert_buff_list(bufflist)
local buffs = {}
for _, buff_id in pairs(bufflist or {}) do
local buff = res.buffs[buff_id]
if buff then
if buff.english then
buffs[buff.english] = (buffs[buff.english] or 0) + 1
end
buffs[buff_id] = (buffs[buff_id] or 0) + 1
end
end
return buffs
end
-- INIT
Update_Job_Profile()
-- Craft automation tick (no-op unless Start Craft is on).
if not Craft_Tick_Started and Craft_Tick then
    Craft_Tick_Started = true
    coroutine.schedule(function()
        while true do
            if Craft_Tick then pcall(Craft_Tick) end
            coroutine.sleep(1)
        end
    end, 2)
end
-- Abyssea + Cleanup / Escha / job utility ticks.
-- These run whenever Domo is loaded — they do NOT require //domo start.
-- That way Chests, Auto-Trash, Escha reliquaries, etc. work while idle.
if not Domo_Utility_Ticks_Started then
    Domo_Utility_Ticks_Started = true
    coroutine.schedule(function()
        while true do
            -- isBusy is normally decremented only inside Engine() (Start_Engine).
            -- Without that, a chest/reliquary open would leave isBusy stuck > 0
            -- and Idle_And_Free() would permanently block further cleanup.
            if not Start_Engine and (isBusy or 0) > 0 then
                isBusy = isBusy - 1
            end
            -- WATCHDOG: a cast flag that never clears makes every helper (Sneak,
            -- Invisible, Pharmacy, Gather, trust summons) silently do nothing.
            -- Clear a pending cast older than 10s and an isCasting stuck for 20s.
            if pending_cast and pending_cast.sent_at and os.clock() - pending_cast.sent_at > 10 then
                pending_cast = nil
            end
            if isCasting then
                cast_stuck_since = cast_stuck_since or os.clock()
                if os.clock() - cast_stuck_since > 20 then
                    isCasting = false
                    cast_stuck_since = nil
                    DomoLog.line(207, '[Domo] A cast flag was stuck; cleared it.')
                end
            else
                cast_stuck_since = nil
            end
            if Abyssea_Try_Proc and (abyssea_mode or 'off') ~= 'off' then
                local t = windower.ffxi.get_mob_by_target('t')
                pcall(Abyssea_Try_Proc, t)
            end
            if Cleanup_Tick then pcall(Cleanup_Tick) end
            if Escha_Tick then pcall(Escha_Tick) end
            if Bcnm_Tick then pcall(Bcnm_Tick) end
            -- Trust summons work while Domo is stopped too (no-op when it runs).
            if Trust_Manual_Tick then pcall(Trust_Manual_Tick) end
            if Nin_Tick_Utsusemi then pcall(Nin_Tick_Utsusemi) end
            if Mnk_Tick then pcall(Mnk_Tick) end
            if Pharmacy_Tick then pcall(Pharmacy_Tick) end
            if Gather_Tick then pcall(Gather_Tick) end
            if BLU_Tick then pcall(BLU_Tick) end
            coroutine.sleep(1.2)
        end
    end, 3)
end
