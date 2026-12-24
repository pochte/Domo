-- TARGETENGAGE
-- Starting a fight: ranged pulls, Engage_Target (/attack), and keeping a
-- debuff target selected.
-- Part of the TargetLogic split (see ../TargetLogic.lua). Code below is moved unchanged.
-- RANGED / SPELL PULL
-- Returns true while a pull is still in progress (caller should wait).
-- Returns false when pull is not applicable or has given up -- caller must
-- fall through to melee Select_Target / Engage_Target.
--
-- CRITICAL: never soft-lock. If /ra or the pull spell is unavailable (NIN
-- without a ranged weapon, tools missing, on cooldown), give up quickly and
-- melee. Holding "return true" while isBusy/moving is what left NIN staring.
--
-- Profile:
--   ranged_pull = {
--     range = 20,
--     max_tries = 3,
--     retry = 6,
--     engage_distance = 3,
--     -- optional: spell pull instead of /ra (e.g. NIN enfeeble)
--     spell = 'Kurayami: Ni',   -- or ability = 'Provoke'
--   }
pull_attempts = {}
local function Pull_Gave_Up(mob_id)
    pull_attempts[mob_id] = nil
end
function Pull_Active(mob_id)
    local info = mob_id and pull_attempts[mob_id]
    if not info then
        return false
    end
    local rp = active_profile and active_profile.ranged_pull
    local max_tries = (rp and rp.max_tries) or 3
    return (info.count or 0) < max_tries
end
function Try_Ranged_Pull(mob, distance)
    if settings and settings.engage == false then return false end
    -- Camp puller: dedicated pull priority (ra / spell / JA), 30-yalm camp limit.
    if Is_Camp_Puller and Is_Camp_Puller() and Camp_Puller_Try_Pull then
        local used = Camp_Puller_Try_Pull(mob, distance)
        if used then
            return true
        end
        -- If puller tools failed, fall through to profile ranged_pull / melee.
    end
    local rp = active_profile and active_profile.ranged_pull
    if not rp or not mob or not mob.id then
        return false
    end
    -- Only for unclaimed (nil or 0).
    local claim = mob.claim_id
    if claim ~= nil and claim ~= 0 then
        Pull_Gave_Up(mob.id)
        return false
    end
    if not mob.valid_target or not mob.hpp or mob.hpp <= 0 then
        return false
    end
    if Is_Player_Pet and Is_Player_Pet(mob) then
        return false
    end
    if Is_Unattackable(mob.id) then
        return false
    end
    local pull_range = rp.range or 20
    if Bd_Pull then pull_range = math.min(pull_range, Bd_Pull()) end   -- Settings > Battle Distance
    if not distance or distance > pull_range then
        return false
    end
    local now = os.clock()
    local info = pull_attempts[mob.id] or { count = 0, last = 0, started = now }
    local max_tries = rp.max_tries or 3
    local retry = rp.retry or 6
    local hard_timeout = rp.timeout or (ENGAGE_FAILSAFE_SEC or 5)
    -- Hard timeout from first attempt: always fall through to melee.
    if info.started and (now - info.started) >= hard_timeout then
        Debug.Target('RANGED PULL TIMEOUT - MELEE ENGAGE', mob)
        Pull_Gave_Up(mob.id)
        return false
    end
    if info.count >= max_tries then
        Debug.Target('RANGED PULL GAVE UP - MELEE ENGAGE', mob)
        Pull_Gave_Up(mob.id)
        return false
    end
    windower.ffxi.follow(0)
    local current = windower.ffxi.get_mob_by_target('t')
    if not current or current.id ~= mob.id then
        Debug.Target('RANGED PULL SELECT', mob)
        Select_Target(mob)
        pull_attempts[mob.id] = info
        return true
    end
    -- Busy/moving: wait briefly, but do not hold forever.
    if (isBusy or 0) > 0 or isCasting or (Is_Moving and Is_Moving()) then
        if info.last > 0 and (now - info.last) < retry then
            return true
        end
        -- Been stuck idle too long while "busy" -- melee instead.
        if info.count > 0 and (now - info.started) >= math.min(hard_timeout, retry * 2) then
            Debug.Target('RANGED PULL STUCK BUSY - MELEE ENGAGE', mob)
            Pull_Gave_Up(mob.id)
            return false
        end
        return true
    end
    if info.last > 0 and (now - info.last) < retry then
        return true
    end
    -- Prefer explicit spell/ability pull (NIN enfeebles, Provoke, etc.).
    if rp.spell and rp.spell ~= '' then
        local spell_name = rp.spell
        local prefix = spell_name:match('^(%a+):')
        local cmd = prefix and '/nin' or '/ma'
        -- Ninjutsu tools: if none, skip to melee instead of staring.
        if prefix and Has_Ninja_Tools and not Has_Ninja_Tools(spell_name) then
            Debug.Target('RANGED PULL NO NIN TOOLS - MELEE ENGAGE', mob)
            Pull_Gave_Up(mob.id)
            return false
        end
        Debug.Target('SPELL PULL ' .. spell_name, mob)
        windower.send_command('input ' .. cmd .. ' "' .. spell_name .. '" <t>')
    elseif rp.ability and rp.ability ~= '' then
        if Can_Cast_Ability and not Can_Cast_Ability(rp.ability) then
            Debug.Target('RANGED PULL ABILITY NOT READY - MELEE ENGAGE', mob)
            Pull_Gave_Up(mob.id)
            return false
        end
        Debug.Target('ABILITY PULL ' .. rp.ability, mob)
        windower.send_command('input /ja "' .. rp.ability .. '" <t>')
    else
        -- Default: ranged weapon shot. Melee-only jobs (NIN without bow) will
        -- burn max_tries then fall through to melee.
        Debug.Target('RANGED PULL /ra', mob)
        windower.send_command('input /ra <t>')
    end
    info.count = (info.count or 0) + 1
    info.last = now
    if not info.started then
        info.started = now
    end
    pull_attempts[mob.id] = info
    isBusy = Action_Delay or 2
    return true
end
-- UNIVERSAL FAILSAFE (any job, ignores profile pull settings)
-- Walk into melee and /attack. Called when we have sat on a target for
-- ENGAGE_FAILSAFE_SEC without entering combat — stops NIN/profile pull
-- edits from leaving a character staring forever.
function Force_Melee_Smack(mob)
    if settings and settings.engage == false then return false end
    if not mob or not mob.id then
        return false
    end
    local player = windower.ffxi.get_player()
    if not player then
        return false
    end
    if player.status == 1 then
        engage_failsafe_since = nil
        engage_failsafe_id = nil
        return true
    end
    -- Kill any in-progress pull so Stop_Range becomes melee distance.
    if pull_attempts then
        pull_attempts[mob.id] = nil
    end
    if Mode_May_Engage and not Mode_May_Engage() then
        return false
    end
    if Targeting_Paused and Targeting_Paused() then
        return false
    end
    local cur = windower.ffxi.get_mob_by_target('t')
    if not cur or cur.id ~= mob.id then
        Debug.Target('FAILSAFE RESELECT', mob)
        if Select_Target then
            Select_Target(mob)
        end
        return false
    end
    local dist = type(mob.distance) == 'number' and math.sqrt(mob.distance) or 99
    if dist > 3.5 then
        Debug.Target('FAILSAFE APPROACH MELEE', mob)
        windower.ffxi.follow(mob.index)
        return false
    end
    windower.ffxi.follow(0)
    combat_locked_target_id = mob.id
    managed_target_id = mob.id
    engage_sent_target_id = mob.id
    if not combat_lock_time then
        combat_lock_time = os.clock()
    end
    combat_started = false
    Debug.Log('>>> FAILSAFE /attack on (5s no engage) <<< id=' .. tostring(mob.id))
    windower.send_command('input /attack on')
    if not lockon_done then
        windower.send_command('input /lockon')
        lockon_done = true
    end
    return true
end
-- NORMAL FFXI ENGAGE
function Engage_Target(mob)
if Debug.enabled then
local current = windower.ffxi.get_mob_by_target('t')
local player = windower.ffxi.get_player()
Debug.Log(string.format(
'>>> Engage_Target CALLED <<< requested=%s id=%s <t>=%s status=%s managed=%s locked=%s engage_sent=%s combat_started=%s',
tostring(mob and mob.name),
tostring(mob and mob.id),
tostring(current and current.id),
tostring(player and player.status),
tostring(managed_target_id),
tostring(combat_locked_target_id),
tostring(engage_sent_target_id),
tostring(combat_started)
))
end
-- INVALID
if not mob or not mob.id then
Debug.Log('ENGAGE FAILED - INVALID TARGET')
return false
end
-- Global Engage toggle: suppress automatic combat engagement for every job.
-- Buffs, cures, rolls, songs, bubbles, summons and other non-combat logic run elsewhere.
if settings and settings.engage == false then
    pending_target_id = nil
    pending_target_time = 0
    windower.ffxi.follow(0)
    Debug.State('ENGAGE DISABLED BY USER')
    return false
end
-- FOLLOWER HP GATE
-- Followers must never engage a target until the leader has damaged it.
if settings and settings.assist ~= '' and not settings.force_leader
    and (
        type(mob.hpp) ~= 'number'
        or mob.hpp <= 0
        or mob.hpp > 99
    )
then
    Debug.Target('FOLLOWER ENGAGE BLOCKED - TARGET ABOVE 99%', mob)
    return false
end
-- SEMI-AUTO: the player engages by hand.
if Mode_May_Engage and not Mode_May_Engage() then
Debug.Log('ENGAGE SKIPPED - SEMI-AUTO')
return false
end
-- NEVER engage a player-owned pet or Luopan.
if Is_Player_Pet(mob) then
Debug.Target('ENGAGE BLOCKED - PLAYER PET/LUPON', mob)
return false
end
local target_player = windower.ffxi.get_player()
if (target_player and mob.id == target_player.id) or Is_Party_Member(mob.id) then
Debug.Target('ENGAGE BLOCKED - PLAYER/PARTY MEMBER', mob)
return false
end
-- COMBAT ALREADY LOCKED
if combat_locked_target_id then
if combat_locked_target_id == mob.id then
    -- Same mob: if we are still not engaged, keep pushing /attack.
    -- Returning true without attacking is what caused "staring into space".
    local p = windower.ffxi.get_player()
    if p and p.status == 1 then
        Debug.State('ENGAGE IGNORED - ALREADY ENGAGED ON LOCK')
        return true
    end
    local cur = windower.ffxi.get_mob_by_target('t')
    if not cur or cur.id ~= mob.id then
        Select_Target(mob)
        Debug.State('ENGAGE RETRY - RESELECT LOCKED TARGET')
        return false
    end
    Debug.State('ENGAGE RETRY - RESENDING /attack on LOCKED TARGET')
    windower.send_command('input /attack on')
    return true
end
Debug.Target('ENGAGE BLOCKED - DIFFERENT COMBAT LOCK', mob)
return false
end
-- Trust recovery blocks new engagements but must not affect
-- an already established combat lock.
if Targeting_Paused() then
Debug.Target('ENGAGE BLOCKED - TRUST RECOVERY', mob)
return false
end
local player = windower.ffxi.get_player()
if not player then
return false
end
-- PLAYER ALREADY ENGAGED
if player.status == 1 then
Debug.State('ENGAGE BLOCKED - PLAYER ALREADY ENGAGED')
return false
end
-- EXACT <t> CHECK
local target = windower.ffxi.get_mob_by_target('t')
if not target or target.id ~= mob.id then
Debug.Log(string.format(
'TARGET MISMATCH requested=%s actual=%s -- RESELECTING',
tostring(mob.id),
tostring(target and target.id)
))
Select_Target(mob)
-- Selection must be confirmed before attempting engagement.
-- The caller must retry after the target actually changes.
return false
end
-- Profile auto-engage defaults are overridden by the universal Engage switch.
if active_profile and active_profile.auto_engage == false
    and not (Mage_Engage_Enabled and Mage_Engage_Enabled())
then
pending_target_id = nil
pending_target_time = 0
windower.ffxi.follow(0)
Debug.State('AUTO ENGAGE DISABLED')
return true
end
-- UNATTACKABLE
if Is_Unattackable(mob.id) then
Debug.Target('BLOCKED - MARKED UNATTACKABLE', mob)
return false
end
-- CLAIMED BY SOMEONE ELSE
-- claim_id nil is treated as unclaimed (0). Blocking on nil caused the
-- bot to stand in front of a mob forever ("staring into space").
local claim_id = mob.claim_id
if claim_id == nil then
    claim_id = 0
end
local party_ids = Get_Party_Claim_Ids()
if claim_id ~= 0
    and claim_id ~= player.id
    and not (party_ids and party_ids[claim_id])
then
Debug.Target('ENGAGE BLOCKED - CLAIMED BY SOMEONE ELSE', mob)
-- Bench so autotarget does not immediately re-pick this mob.
if mob.id and unattackable_until then
    unattackable_until[mob.id] = os.clock() + 25
end
if settings and settings.force_leader then
    settings.assist = ''
end
return false
end
-- CAMP MODE ENGAGEMENT GATE
-- Never blocks an already-locked fight; only denies NEW engagement.
if Camp_Can_Engage and not Camp_Can_Engage() then
Debug.Target('CAMP MODE - ENGAGE DENIED (leader outside camp radius)', mob)
return false
end
-- COMMIT COMBAT
combat_locked_target_id = mob.id
managed_target_id = mob.id
engage_sent_target_id = mob.id
combat_lock_time = os.clock()
combat_started = false
pending_target_id = nil
pending_target_time = 0
windower.ffxi.follow(0)
-- FINAL TARGET SNAPSHOT
local final_target = windower.ffxi.get_mob_by_target('t')
Debug.Target('FINAL MANAGED MOB', mob)
Debug.Target('FINAL <t> BEFORE ATTACK', final_target)
-- SEND /ATTACK ON EXACTLY ONCE
Debug.Log(string.format(
'>>> SENDING /attack on <<< name=%s id=%s index=%s hpp=%s claim=%s dist=%s status=%s managed=%s locked=%s engage_sent=%s <t>=%s',
tostring(mob.name),
tostring(mob.id),
tostring(mob.index),
tostring(mob.hpp),
tostring(mob.claim_id),
type(mob.distance) == 'number'
and string.format('%.2f', math.sqrt(mob.distance))
or 'nil',
tostring(player.status),
tostring(managed_target_id),
tostring(combat_locked_target_id),
tostring(engage_sent_target_id),
tostring(final_target and final_target.id)
))
windower.send_command('input /attack on')
-- LOCK CAMERA ONCE
if not lockon_done then
windower.send_command('input /lockon')
lockon_done = true
end
-- [BatchA_HealerTrustEngageGate]
local BatchATrustGuard = require('Logic/Combat/Party/BatchATrustGuard')
function Engage_BatchA_CanStartNewFight()
    return BatchATrustGuard.can_pull_or_engage_new()
end
return true
end
-- DEBUFF-CASTER TARGET FALLBACK (moved from Domo.lua; called by Buff_Tick)
function Ensure_Debuff_Target()
local player = windower.ffxi.get_player()
if not player or not active_profile then
return
end
if not ((active_profile.debuffs or active_profile.magic_burst)
and active_profile.auto_engage == false) then
return
end
-- Never steal the target during a support cast. Buff_Tick calls this only
-- after its busy/casting/pending-cast guards, but keep the guard here too.
if isCasting or (isBusy or 0) > 0 or pending_cast then
return
end
local current = windower.ffxi.get_mob_by_target('t')
local wanted_id = support_return_target_id or combat_locked_target_id or managed_target_id
local wanted = wanted_id and windower.ffxi.get_mob_by_id(wanted_id)
if not wanted or not wanted.valid_target or type(wanted.hpp) ~= 'number' or wanted.hpp <= 0 or Is_Player_Pet(wanted) or Is_Party_Member(wanted.id) or wanted.id == player.id then
wanted_id = combat_locked_target_id or managed_target_id or last_enemy_target_id
wanted = wanted_id and windower.ffxi.get_mob_by_id(wanted_id)
end
if wanted
and wanted.valid_target
and type(wanted.hpp) == 'number'
and wanted.hpp > 0
and not Is_Player_Pet(wanted)
and not Is_Party_Member(wanted.id)
and wanted.id ~= player.id
then
if not current or current.id ~= wanted.id then
Debug.Target('DEBUFF TARGET RESTORE MANAGED ENEMY', wanted)
Select_Target(wanted)
elseif support_return_target_id == wanted.id then
support_return_target_id = nil
end
return
end
-- Fallback for cases where target discovery has not established a managed
-- enemy yet. The battle target is preferable to leaving a player selected.
if not current then
windower.send_command('input /target <bt>')
end
end
