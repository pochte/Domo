-- TARGETCOMBAT
-- Combat(): what to do to the locked target each second (provoke, debuffs,
-- nukes, bursts, weaponskills, melee support).
-- Part of the TargetLogic split (see ../TargetLogic.lua). Code below is moved unchanged.
-- FACING + COMBAT ROTATION
-- Moved here from Domo.lua / JobLogic.lua so there is exactly one copy.
-- engaged_since is global (Combat's stuck-target Provoke timer).
engaged_since = nil
provoke_last_try = 0
-- Group Role is a combat-priority selector, independent of operating Mode.
local PlayMode = require('Logic/Combat/Jobs/PlayMode')
local BatchATrustGuard = require('Logic/Combat/Party/BatchATrustGuard')
local BatchAMB = require('Logic/Combat/BatchAMB')
function Combat_BatchA_PreTick(target)
    local role = PlayMode and PlayMode.get_role and PlayMode.get_role() or 'dps'
    -- Healer role suppresses the offensive rotation. The existing Cure and
    -- Buff monitors continue to run independently and provide the support work.
    if role == 'healer' then return true end
    if settings and settings.engage == false then return false end
    -- Preserve the shared Impact action as a normal magic action for roles
    -- that are allowed to contribute damage.
    if target and BatchAMB and BatchAMB.try_cast_impact and BatchAMB.try_cast_impact(target) then
        return true
    end
    return false
end
-- ACTION ORDER (buffs, nukes, skillchains):
--   Skillchain -> Magic Burst -> buffs that came due meanwhile -> ordinary nukes.
--  * While a skillchain / burst window is open on the target, buffs wait (Buff_Tick yields)
--    and resume as soon as it is over.
--  * When a buff and an ordinary nuke are both ready, the buff goes first (the nuke yields
--    for at most 4 seconds, so a buff that cannot be cast never starves the nukes).
function Combat_Sequence_Active()
    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not t.id then
        return false
    end
    if sc_active and sc_active(t.id) then
        return true
    end
    if Burst_Window_Open and Burst_Window_Open(t) then
        return true
    end
    return false
end
local buff_yield_since = nil
local function Buffs_Should_Go_First()
    if not (Buffs_Due_Now and Buffs_Due_Now()) then
        buff_yield_since = nil
        return false
    end
    if Combat_Sequence_Active() then
        return false   -- the sequence goes first; Buff_Tick waits for it
    end
    local now = os.clock()
    buff_yield_since = buff_yield_since or now
    return (now - buff_yield_since) <= 4
end
-- Per-tick combat rotation (called by Domo.lua's Engine via pcall).
function Combat()
local player = windower.ffxi.get_player()
if not player then return end
local target = windower.ffxi.get_mob_by_target('t')
local starter = Get_WS_Starter()
if player.status == 1 then
if not engaged_since then
engaged_since = os.clock()
end
else
engaged_since = nil
end
if active_profile
and active_profile.provoke_if_stuck
and player.status == 1
and target
and engaged_since
and (os.clock() - engaged_since) >= (active_profile.stuck_threshold or 10)
and not (settings and settings.engage == false)
then
-- Provoke is an enemy-only ability. Never route it through the generic
-- Cast_Ability helper (it resolved to a party member / the mob's claimer,
-- giving 'You cannot attack that target.' every tick). Send it at <t>
-- only when <t> is a real hostile, and throttle retries: a rejected JA
-- never starts its recast, so Can_Cast_Ability stays true forever.
local now = os.clock()
if (now - (provoke_last_try or 0)) >= 30
and target
and target.valid_target
and type(target.hpp) == 'number'
and target.hpp > 0
and target.id ~= player.id
and not Is_Party_Member(target.id)
and not Is_Player_Pet(target)
and Can_Cast_Ability('Provoke')
then
provoke_last_try = now
windower.send_command('input /ja "Provoke" <t>')
end
TurnToTarget()
end
-- FOLLOWER HP GATE
-- This must run before EVERY offensive action, including finishers.
if Follower_Hold_Fire and Follower_Hold_Fire(target) then return end
-- Engage OFF suppresses offensive combat actions while support/job logic runs elsewhere.
if settings and settings.engage == false then return end
-- Group Role combat priorities run after the operating-mode safety gates.
if Combat_BatchA_PreTick and Combat_BatchA_PreTick(target) then return end
-- Nearly dead target: just kill it.
if not (PlayMode and PlayMode.is_nuker and PlayMode.is_nuker())
    and Try_Finisher and Try_Finisher() then return end
-- SEMI-AUTO (Semi_Auto_Hold_Fire in PlayMode.lua): the player starts every
-- fight. Nothing offensive is opened on a mob that is not engaged and not
-- already claimed by the party.
if Semi_Auto_Hold_Fire and Semi_Auto_Hold_Fire(target) then return end
-- Buff Group Role gives due self-buffs first access to the action window.
if PlayMode and PlayMode.is_buff and PlayMode.is_buff() and Buffs_Should_Go_First() then return end
local magic_burst_ok = active_profile and active_profile.magic_burst
if magic_burst_ok and active_profile.magic_burst_requires_buff then
magic_burst_ok = buffactive[active_profile.magic_burst_requires_buff]
and true
or false
end
if magic_burst_ok then
-- A valid magic burst gets first priority.
if Try_Magic_Burst and Try_Magic_Burst() then return end
end
-- RDM's required debuffs outrank ordinary nukes and everything below,
-- whether or not magic-burst mode is currently eligible.
if (current_job == 'RDM' or current_job == 'GEO') and Debuff_Pending and Debuff_Pending() then
return
end
-- Free nuking is independent of the magic-burst gate. In particular, GEO
-- must still free-nuke when a burst-only prerequisite buff is absent.
if not Buffs_Should_Go_First() and Try_Free_Nuke and Try_Free_Nuke() then return end
-- Nuke Group Role contributes through the magic-burst/free-nuke paths above,
-- but does not fall through into physical weaponskills or melee job rotations.
if PlayMode and PlayMode.is_nuker and PlayMode.is_nuker() then return end
-- Jobs whose profiles normally stay at casting range can still use TP/WS
-- when the universal Engage switch is green. The shared gate above handles OFF.
-- Melee jobs with magic burst (e.g. NIN) continue to their WS logic.
if active_profile and active_profile.auto_engage == false
    and not (Mage_Engage_Enabled and Mage_Engage_Enabled())
then
return
end
-- Never start a WS over a live burst window.
if Burst_Window_Open and Burst_Window_Open(target) and Get_Burst_Spell and Get_Burst_Spell(target) then return end
-- THF: TH proc chain, Mug under 50%, /DNC Waltz while HP is falling.
if Try_THF_Actions and Try_THF_Actions(target) then
return
end
-- Haste Samba (DNC or /DNC): every 90s, before the DNC rotation or any chain.
if Try_Haste_Samba and Try_Haste_Samba(target) then
return
end
if active_profile
and active_profile.dnc_rotation
and current_job == 'DNC'
then
if Try_DNC_Actions() then return end
end
-- Weaponskill starts are handled once, below, using the selected behaviour and shared TP threshold.
if player.status ~= 1
and (not active_profile or active_profile.auto_engage ~= false)
then
return
end
lockon_done = false
if player.vitals.tp >= 400
and target
and target.distance
and math.sqrt(target.distance) <= 3
then
local recasts = windower.ffxi.get_ability_recasts()
-- Each needed buff gets ONE attempt per interval. A rejected JA never starts
-- its recast (and some entries, like Box Step / Reverse Flourish, never show
-- up as a buff on you), so without this throttle the loop re-sent them every
-- tick and the opener below was starved until 3000 TP.
--
-- CRITICAL: a missing or on-cooldown needed buff must NEVER stall the fight.
-- One try, then skip until the interval elapses. No food in inventory = keep
-- fighting hungry. Ability on cooldown = skip it and continue the rotation.
needed_buff_try = needed_buff_try or {}
local buff_rules = (active_profile and active_profile.needed_buff_rules) or {}
for _, ability_name in ipairs(Get_Needed_Buffs() or {}) do
local rule = buff_rules[ability_name] or {}
local interval = rule.interval or 15
local fm_ok = (not rule.min_finishing_moves)
or (Finishing_Move_Count() >= rule.min_finishing_moves)
local last_try = needed_buff_try[ability_name] or 0
-- Missing needed buffs must never stall combat. One attempt per interval,
-- then skip. Cooldown / no TP / no food = continue the rotation.
if not buffactive[ability_name]
and fm_ok
and (os.clock() - last_try) >= interval then
if ability_name == 'Food' then
local food_item = Get_Food and Get_Food()
if food_item and Has_Food_Available and Has_Food_Available(food_item) then
needed_buff_try[ability_name] = os.clock()
windower.send_command(
'input /item "' .. food_item .. '" <me>'
)
isBusy = Action_Delay
return
end
needed_buff_try[ability_name] = os.clock()
if food_item and not (food_exhausted_notified) then
food_exhausted_notified = true
session_depleted = session_depleted or {}
session_depleted[#session_depleted + 1] = 'Food (' .. tostring(food_item) .. ')'
windower.add_to_chat(207, '[Domo] No food left (' .. tostring(food_item) .. ') -- continuing without it.')
end
else
local ability = res.job_abilities:with('name', ability_name)
local recast_ready = ability and recasts[ability.recast_id] == 0
local can = recast_ready and Can_Cast_Ability and Can_Cast_Ability(ability_name)
if can then
needed_buff_try[ability_name] = os.clock()
if Cast_Ability(ability_name) then
return
end
-- Cast rejected: timer set, keep fighting without this buff.
else
-- Cooldown, not ready, or unknown: skip until interval elapses.
needed_buff_try[ability_name] = os.clock()
end
end
end
end
end
TurnToTarget()
if target and target.distance and math.sqrt(target.distance) <= 3 then
local tp = player.vitals.tp
local ws_behavior = Get_WS_Mode and Get_WS_Mode() or 'smart'
local sequence_open = WS_Sequence_Window_Open and WS_Sequence_Window_Open(target.id) or (sc_active and sc_active(target.id))
-- Mage Engage is opt-in. Below 70% MP, spend TP on Myrkr/Spirit Taker
-- when learned; otherwise fall back to the best available damage WS.
local mage_engage = Mage_Engage_Enabled and Mage_Engage_Enabled()
local mage_profile = active_profile and active_profile.auto_engage == false
-- Spam WS normally yields to live chains. If the chain has reached its final
-- continuation stage, contribute a compatible closer when one is available.
if ws_behavior == 'spam'
and tp >= Get_WS_TP_Threshold()
and sc_active and sc_active(target.id)
and not (sc_burst_window and sc_burst_window(target.id) and not sc_ready(target.id))
then
local closer = Pick_Spam_WS_Closer and Pick_Spam_WS_Closer(target.id)
if closer then
windower.send_command('input /ws "' .. closer .. '" <t>')
isBusy = Action_Delay
dnc_flourish_pending = true
return
end
end
-- Spam WS never cuts across a live skillchain or burst window. Mage recovery
-- takes precedence over damage WS, but never stalls when no recovery WS exists.
if ws_behavior == 'spam'
and tp >= Get_WS_TP_Threshold()
and not sequence_open
and active_profile
and (active_profile.use_weaponskills ~= false or (mage_profile and mage_engage))
and (not mage_profile or player.status == 1)
then
local spam_ws
if mage_profile and mage_engage then
local mpp = player.vitals.mpp or ((player.vitals.mpmax and player.vitals.mpmax > 0) and (player.vitals.mp / player.vitals.mpmax * 100)) or 100
if mpp < 70 then spam_ws = Pick_Mage_Recovery_WS and Pick_Mage_Recovery_WS() end
spam_ws = spam_ws or (Pick_Mage_Damage_WS and Pick_Mage_Damage_WS())
else
spam_ws = Pick_Strongest_WS and Pick_Strongest_WS()
end
if spam_ws then
windower.send_command('input /ws "' .. spam_ws .. '" <t>')
isBusy = Action_Delay
dnc_flourish_pending = true
return
end
end
-- Mage Engage allows a normally non-melee profile to generate TP. No Chain
-- always suppresses offensive WS participation, regardless of this toggle.
if ws_behavior ~= 'none'
and mage_engage
and tp >= Get_WS_TP_Threshold()
and player.status == 1
and not sequence_open
then
local mage_ws = Pick_Mage_WS and Pick_Mage_WS()
if mage_ws then
windower.send_command('input /ws "' .. mage_ws .. '" <t>')
isBusy = Action_Delay
return
end
end
-- Normal opener (never when close-only / no starter).
if (ws_behavior == 'smart' or ws_behavior == 'preset')
and not sequence_open
and starter
and tp >= starter[2]
and active_profile
and active_profile.use_weaponskills ~= false
then
if current_job == 'DNC'
and Try_DNC_Pre_WS_Flourish()
then
return
end
windower.send_command(
'input /ws "' .. starter[1] .. '" <t>'
)
isBusy = Action_Delay
dnc_flourish_pending = true
return
end
if settings.spell_active
and Can_Cast_Spell(settings.spell)
and not Is_Blacklisted(target.name)
then
Cast_Spell(settings.spell)
end
elseif target
and settings.spell_active
and Can_Cast_Spell(settings.spell)
and not Is_Blacklisted(target.name)
then
Cast_Spell(settings.spell)
end
end
