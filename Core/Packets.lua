-- ============================================================================
-- Core/Packets.lua
-- Incoming/outgoing packet handlers, Death Watch, and Domo_Do_Start.
-- ============================================================================
-- INCOMING PACKETS
windower.register_event('incoming chunk', function(id, data)
if RemFarm and RemFarm.active and RemFarm.on_incoming_chunk then RemFarm.on_incoming_chunk(id, data) end
if GazeGuard and GazeGuard.on_incoming_chunk then GazeGuard.on_incoming_chunk(id, data, packets, res) end
if id ~= 0x028 then return end
local action = packets.parse('incoming', data)
local player = windower.ffxi.get_player()
if not player or action.Actor ~= player.id then return end
if action.Category == 4 then
isCasting = false
if pending_cast then
local matches = action.Param == pending_cast.spell_id
local reaction = action['Target 1 Action 1 Reaction']
if matches and reaction == 0 then
pending_cast.store[pending_cast.key] = pending_cast.sent_at
if pending_cast.geo_summon and Geo_Confirm_Luopan_Summon then
Geo_Confirm_Luopan_Summon(pending_cast.geo_blaze)
end
end
pending_cast = nil
end
elseif action.Category == 8 then
isCasting = true
if action['Target 1 Action 1 Message'] == 0 then
isCasting = false
isBusy = Action_Delay
pending_cast = nil
end
elseif action.Category == 11 then
trust_ws_countdown = 5
end
end)
-- NOTE: Engagement_Sync() is defined once, in TargetLogic.lua.
-- It is only scheduled from here (see //domo start).
-- Full start / group-wide restart. Always clears state so a second Start
-- is a clean slate for the whole party (no "why is nothing happening?").
-- opts.from_party: true when triggered by party chat (do not re-broadcast).
-- opts.announce:   true to /p start so every Domo in the party restarts.
function Domo_Do_Start(opts)
    opts = opts or {}
    local player = windower.ffxi.get_player()
    if player and player.vitals and player.vitals.hp and player.vitals.hp <= 0 then
        windower.add_to_chat(
            167,
            '[Domo] You are dead. Stop being a floor decoration, then //domo start again.'
        )
        return
    end
    -- Always run inside a coroutine so a mid-run restart can yield while
    -- existing monitors notice Start_Engine = false and exit.
    coroutine.schedule(function()
        local was_running = Start_Engine and true or false
        if was_running then
            Start_Engine = false
            windower.ffxi.follow(0)
            windower.ffxi.run(false)
            coroutine.sleep(0.5)
        end
        windower.add_to_chat(2, was_running
            and '....Restarting Domo Helper (group reset)....'
            or '....Starting Domo Helper....')
        Set_Origin()
        if Clear_Combat_Target then
            Clear_Combat_Target()
        end
        -- No fight target configured: use current <t> if it's a valid mob,
        -- otherwise lock the closest attackable monster as the fight target.
        if not settings.target or settings.target == '' then
            local chosen = nil
            local cur = windower.ffxi.get_mob_by_target('t')
            if cur and cur.name and cur.valid_target and type(cur.hpp) == 'number' and cur.hpp > 0 then
                local ok = true
                if Is_Legitimate_Target then
                    ok = Is_Legitimate_Target(cur, nil, {}, false) and true or false
                elseif Is_Player_Pet and Is_Player_Pet(cur) then
                    ok = false
                end
                if ok then
                    chosen = cur
                end
            end
            if not chosen and Find_Nearest_Target then
                local idx = Find_Nearest_Target()
                if type(idx) == 'number' and idx > 0 then
                    chosen = windower.ffxi.get_mob_by_index(idx)
                end
            end
            if chosen and chosen.name then
                settings.target = chosen.name
                if Select_Target then
                    pcall(Select_Target, chosen)
                end
                windower.add_to_chat(2, '[Domo] Fight target set to closest: ' .. chosen.name)
                if Domo_Save_Player_Settings then
                    pcall(Domo_Save_Player_Settings, true)
                end
            else
                windower.add_to_chat(207, '[Domo] No target selected and no nearby mob found — set one with //domo target <name> or target a mob.')
            end
        end
        lockon_done = false
        Start_Engine = true
        if Party_Start then
            Party_Start()
        end
        self_buff_last_cast = {}
        self_ability_last_cast = {}
        haste_last_cast = {}
        debuff_last_cast = {}
        refresh_last_cast = {}
        party_buff_last_cast = {}
        entrust_last_cast = {}
        entrust_ability_last_attempt = {}
        entrust_ability_last_success = {}
        dispel_last_cast = {}
        mob_spell_last_cast = {}
        pending_cast = nil
        session_depleted = {}
        food_exhausted_notified = false
        stop_notified = false
        needed_buff_try = {}
        path_last_distance = nil
        path_last_progress_time = nil
        path_stuck_alerted = false
        origin_unreachable_since = nil
        if Reset_Damage_Tracking then
            Reset_Damage_Tracking()
        end
        death_reported = false
        is_resting = false
        rest_monitor_started = false
        if settings.force_leader then
            settings.assist = ''
            settings.semi_auto = false
            settings.autotarget = true
        elseif settings.assist == '' and not settings.semi_auto and not settings.autotarget then
            settings.autotarget = true
            settings.force_leader = true
            windower.add_to_chat(207, '[Domo] No mode selected -- defaulting to leader.')
        end
        Update_Job_Profile()
        if Start_Rest_Monitor then
            Start_Rest_Monitor()
        end
        -- Quiet start: no WS/nuke banners (use the UI / //domo show).
        Snapshot_Trusts()
        if Trust_Preferred_Auto then pcall(Trust_Preferred_Auto) end   -- saved preferred trusts
        coroutine.schedule(Engine, 0)
        coroutine.schedule(SC_Monitor, 0)
        coroutine.schedule(Target_Monitor, 0)
        coroutine.schedule(Targeting, 0)
        coroutine.schedule(Follow_Monitor, 0)
        if Start_Camp_Monitor then
            Start_Camp_Monitor()
        end
        coroutine.schedule(Buff_Monitor, 0)
        coroutine.schedule(Cure_Monitor, 0)
        coroutine.schedule(Trust_Monitor, 0)
        coroutine.schedule(Death_Monitor, 0)
        coroutine.schedule(Engagement_Sync, 0)
        coroutine.schedule(Burst_Monitor, 0)
        if Party_Monitor then
            coroutine.schedule(Party_Monitor, 0)
        end
        -- Leader mode: claim leadership in party chat so other Domo clients
        -- switch to follower and assist this character. Semi-Auto stays put.
        -- from_party starts still announce if THIS client is the leader mode
        -- character who is starting (opts.claim_leader).
        local mode = Get_Play_Mode and Get_Play_Mode() or 'leader'
        do
            local function say(msg)
                if Party_Say then
                    Party_Say(msg)
                else
                    windower.send_command('input /p ' .. msg)
                end
            end
            -- Neutral party only; queued so FFXI does not reject multi /p.
            if mode == 'leader' and (not opts.from_party or opts.claim_leader) then
                say("I'm the Leader")
            end
            if opts.announce and not opts.from_party then
                say('start')
            end
        end
    end, 0)
end
-- OUTGOING PACKETS
windower.register_event('outgoing chunk', function(id, data)
if id ~= 0x015 then return end
local action = packets.parse('outgoing', data)
PlayerH = action.Rotation
end)
