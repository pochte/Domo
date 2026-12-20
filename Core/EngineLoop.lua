-- ============================================================================
-- Core/EngineLoop.lua
-- Semi-auto, follower logic, weaponskill selection, Engine(), and SC_Monitor().
-- ============================================================================
-- SEMI-AUTO
-- You pick targets, walk and engage by hand. Once you are engaged Domo runs
-- the same combat logic as Leader and Follower (see Logic/Combat/Jobs/PlayMode.lua).
if command == 'semiauto' then
settings.semi_auto = true
settings.assist = ''
settings.autotarget = false
settings.force_leader = false
settings.role_set_by_user = true
settings.default_role = 'semi'
Domo_Save_Player_Settings(true)
-- Let go of leader/follower targeting, but never disturb an established fight.
local player = windower.ffxi.get_player()
if not combat_locked_target_id
and (not player or player.status ~= 1)
then
managed_target_id = nil
support_return_target_id = nil
pending_target_id = nil
pending_target_time = 0
engage_sent_target_id = nil
combat_lock_time = nil
combat_started = false
end
windower.ffxi.follow(0)
-- Quiet: Semi-Auto is shown on the UI Role button.
return
end
-- FOLLOWER
if command == 'follower' then
    -- Preserve the actual player-name capitalization.
    local name = raw_args[2] and tostring(raw_args[2]) or nil
    if name == '' then
        name = nil
    end
    -- "<t>" (or "t") means the current target.
    local target_only = false
    if name and (string.lower(name) == '<t>' or string.lower(name) == 't') then
        name = nil
        target_only = true
    end
    -- No name supplied: party leader -> whoever invited you -> your target.
    if not name then
        local how
        name, how = Resolve_Follow_Name(target_only)
        if not name then
            if how == 'self' then
                windower.add_to_chat(167, '[Domo] You are the party leader, so there is nobody to follow. Use //domo leader.')
            elseif target_only then
                windower.add_to_chat(167, '[Domo] Target a player first, then //domo follower <t>.')
            else
                windower.add_to_chat(
                    167,
                    '[Domo] Could not find anyone to follow: no party leader detected, ' ..
                    'nobody has invited you, and no player is targeted. ' ..
                    'Target the leader and try again, or //domo follower <name>.'
                )
            end
            return
        end
        windower.add_to_chat(2, '[Domo] Following ' .. name .. ' (' .. how .. ').')
    end
    settings.assist = name
    settings.semi_auto = false
    settings.autotarget = false
    settings.force_leader = false
    settings.role_set_by_user = true
    settings.default_role = 'follower'
    Domo_Save_Player_Settings(true)
    -- Clear stale leader-mode targeting, but never disturb
    -- an established fight.
    local player = windower.ffxi.get_player()
    if not combat_locked_target_id
        and (not player or player.status ~= 1)
    then
        managed_target_id = nil
        support_return_target_id = nil
        pending_target_id = nil
        pending_target_time = 0
        engage_sent_target_id = nil
        combat_lock_time = nil
        combat_started = false
    end
    -- Quiet: Follower mode is shown on the UI Role button.
    windower.send_command('input /assist ' .. name)
    if active_profile
        and active_profile.auto_engage == false
    then
        windower.send_command(
            'wait 0.4; input /attack off'
        )
    end
    return
end
-- Grabs whatever mob is on <t> and locks Domo onto that exact name,
-- same as //domo target but filled in from your current target.
if command == 'fight' then
local player = windower.ffxi.get_player()
local current = windower.ffxi.get_mob_by_target('t')
if not current or not current.valid_target or not current.hpp or current.hpp <= 0 then
windower.add_to_chat(167, '[Domo] No valid target selected -- target the mob you want first, then //domo fight.')
return
end
if player and current.id == player.id then
windower.add_to_chat(167, "[Domo] That's you. Target a monster first.")
return
end
if Is_Party_Member(current.id) then
windower.add_to_chat(167, "[Domo] That's a party member/trust, not a monster.")
return
end
settings.target = current.name
local shown = (Format_Mob_Name and Format_Mob_Name(current)) or current.name
windower.add_to_chat(3, "[Domo] Now locked onto '" .. shown .. "' -- //domo target (no name) clears it.")
return
end
if command == 'rest' then
settings.rest_active = (args[2] ~= 'off')
windower.add_to_chat(3, 'Rest: ' .. tostring(settings.rest_active))
Domo_Save_Player_Settings(true)
return
end
if command == 'retrust' then
Snapshot_Trusts()
return
end
if command == 'burstmode' then
Update_Job_Profile()
Set_Nuke_Mode('burst')
return
end
if command == 'engage' or command == 'mageengage' then
local on = args[2] ~= 'off'
settings.mage_engage = on
if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
windower.add_to_chat(3, '[Domo] Mage engage (TP): ' .. tostring(on))
return
end
if command == 'aoe' then
local on = args[2] ~= 'off'
settings.aoe_mode = on
if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
windower.add_to_chat(3, '[Domo] AOE mode: ' .. tostring(on))
return
end
if command == 'freenuke' then
Update_Job_Profile()
Set_Nuke_Mode('free')
return
end
if command == 'partychain' then
Update_Job_Profile()
Set_WS_Mode('party')
return
end
if command == 'chainmode' then
Update_Job_Profile()
Set_WS_Mode('chain')
return
end
if command == 'openmode' then
Update_Job_Profile()
Set_WS_Mode('open')
return
end
end)
-- WEAPONSKILLS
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
if RemFarm and RemFarm.active and RemFarm.tick then RemFarm.tick() end
if GazeGuard and GazeGuard.tick then GazeGuard.tick() end
if GazeGuard and GazeGuard.should_block_combat and GazeGuard.should_block_combat() then return end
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
