-- TARGETFOLLOW
-- Movement and facing: Stop_Range, Follow_Monitor (walking to the committed
-- target), HeadingTo, TurnToTarget.
-- Part of the TargetLogic split (see ../TargetLogic.lua). Code below is moved unchanged.
-- RANGE
-- The numbers come from Settings > Battle Distance (Logic/Combat/BattleDistance.lua); a profile's own
-- engage_distance / range still wins for that profile.
local function Melee_Range() return (Bd_Combat and Bd_Combat()) or 3 end
local function Cast_Range() return (Bd_Cast_Max and Bd_Cast_Max()) or 20 end
local function Pull_Range(rp)
    local r = rp.range or 20
    if Bd_Pull then r = math.min(r, Bd_Pull()) end
    return r
end
function Stop_Range(mob)
local rp = active_profile and active_profile.ranged_pull
local claim = mob and mob.claim_id
-- nil claim = unclaimed
local unclaimed = (claim == nil or claim == 0)
if rp and mob then
    if unclaimed then
        -- Stay at pull range only while a pull is still actively trying.
        -- After give-up, close to melee so we do not /attack from 20 yalms
        -- and stare (common NIN hang when /ra does nothing).
        if Pull_Active and Pull_Active(mob.id) then
            return Pull_Range(rp)
        end
        return rp.engage_distance or Melee_Range()
    end
    return rp.engage_distance or Melee_Range()
end
if active_profile and active_profile.auto_engage == false then
    -- The profile's normal idle distance is casting range, but universal
    -- Engage explicitly opts this character into melee/TP engagement.
    if Mage_Engage_Enabled and Mage_Engage_Enabled() then
        return Melee_Range()
    end
    return Cast_Range()
end
if active_profile and active_profile.engage_distance then
return active_profile.engage_distance
end
return Melee_Range()
end
function Follow_Monitor()
while Start_Engine do
if Follower_Idle and Follower_Idle() then
-- FOLLOWER SAFETY: never move before the leader has started. (Anything
-- already in motion is stopped by FollowerGate.lua when the wait begins.)
elseif Mode_May_Move and not Mode_May_Move() then
-- SEMI-AUTO, not engaged: the player walks by hand. Do not touch follow.
elseif party_follow_override then
-- PartyCommands.lua (regroup / rez) owns movement right now. Do not
-- stop or redirect its follow every tick.
elseif combat_locked_target_id then
-- Preserve the combat lock. Never switch targets here.
local target = windower.ffxi.get_mob_by_id(combat_locked_target_id)
if target and target.valid_target then
-- Follow the locked target during combat, including
-- when hate switches to a ranged party member.
local distance = type(target.distance) == 'number'
and math.sqrt(target.distance)
or nil
local stop_range = Stop_Range(target)
if distance and distance > stop_range then
windower.ffxi.follow(target.index)
else
windower.ffxi.follow(0)
end
else
windower.ffxi.follow(0)
end
elseif settings.assist ~= '' and not settings.force_leader and not managed_target_id then
    -- Follower has not committed to a damaged target yet.
    -- Do not follow the leader's untouched target.
    windower.ffxi.follow(0)
elseif Targeting_Paused() then
-- Do not follow or approach a new target while recovering.
windower.ffxi.follow(0)
elseif is_resting then
windower.ffxi.follow(0)
elseif isCasting or isBusy > 0 then
windower.ffxi.follow(0)
else
local target = windower.ffxi.get_mob_by_target('t')
if not target then
windower.ffxi.follow(0)
elseif managed_target_id and target.id ~= managed_target_id then
Debug.Target('FOLLOW MONITOR DIFFERENT <t>', target)
local mob = windower.ffxi.get_mob_by_id(managed_target_id)
if mob and mob.valid_target then
Select_Target(mob)
end
windower.ffxi.follow(0)
elseif Camp_Can_Approach and not Camp_Can_Approach() then
-- Camp Mode followers: do not chase the leader's target outside camp.
windower.ffxi.follow(0)
else
local distance = type(target.distance) == 'number'
and math.sqrt(target.distance)
or nil
local stop_range = Stop_Range(target)
if distance and distance <= stop_range then
windower.ffxi.follow(0)
else
windower.ffxi.follow(target.index)
end
end
end
coroutine.sleep(0.2)
end
end
-- Heading (radians) from the player to a world position.
function HeadingTo(x, y)
local player = windower.ffxi.get_mob_by_id(windower.ffxi.get_player().id)
if not player then return 0 end
local dx = x - player.x
local dy = y - player.y
return math.atan2(dx, dy) - 1.5708
end
-- Turns the player to face <t> if more than 10 degrees off.
function TurnToTarget()
local target = windower.ffxi.get_mob_by_target('t')
local p = windower.ffxi.get_player()
if not target or not p then return end
local me = windower.ffxi.get_mob_by_id(p.id)
if not me or not me.heading then 
-- [BatchD_PullMovementGuard]
local PullState = require('Logic/Combat/Targeting/PullState')
function Follow_BatchD_IsPullModeControllingMovement()
    return PullState.is_controlling_movement()
end
return end
local desired = HeadingTo(target.x, target.y)
local d = desired - me.heading
d = math.atan2(math.sin(d), math.cos(d))
if math.abs(d) > math.rad(10) then
windower.ffxi.turn(desired)
end
end
