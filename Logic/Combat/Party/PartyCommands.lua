-- PARTYCOMMANDS
-- Everything that lets other players (or you, via //domo) manage the party:
--   * "chicken nuggets": tell Domo the phrase and it pauses pulls, invites
--     you, level-syncs the party and resummons trusts minus the slots you need.
--   * //domo join <name> | cancel, //domo sync <name> | off
-- Add new party commands in Party_Command() / Party_Command_Help() at the
-- bottom. Shared trust helpers (Get_Living_Trusts, Has_Level_Sync,
-- Request_Own_Status, Set_Level_Sync, Clear_Level_Sync, Get_Party_Member_Job)
-- come from TrustLogic.lua, which loads first.
-- Party chat queue: FFXI rejects multiple /p lines in the same tick
-- ("A command error occurred"). Space them out, dedupe, and only allow
-- lines that other Domo clients need as commands — no status spam.
local party_say_q = {}
local party_say_running = false
local PARTY_SAY_GAP = 1.6
local party_say_last_line = nil
local party_say_last_at = 0
-- Only command phrases other Domo clients need. Status prose stays local.
local function Party_Say_Allowed(msg)
    local m = msg:lower()
    if m == "i'm the leader" or m == "im the leader" then return true end
    if m:find('^the leader is ') then return true end
    if m:find('^set [%a]+ ') then return true end
    if m == 'trust check' then return true end
    if m == 'start' or m == 'stop' or m == 'hold' then return true end
    if m == 'go home' or m == 'tnl' or m == 'session stats' then return true end
    if m:find('^trust dismiss ') or m:find('^trust summon ') then return true end
    if m:find('^please summon ') or m:find('^please dismiss ') then return true end
    if m:find('^summon .+ please') or m:find('^dismiss .+ please') then return true end
    if m:find('^sync ') or m == 'sync off' then return true end
    if m:find(' is puller%.?$') or m:find(' is no longer puller%.?$') then return true end
    if m:find('^next floor') then return true end
    -- Leader soft-reject for missing trust (short, actionable).
    if m:find("^sorry, don't have ") or m:find('^sorry, dont have ') then return true end
    -- Configured join phrase (e.g. chicken nuggets) — exact match only.
    local jp = (Get_Join_Phrase and Get_Join_Phrase()) or 'chicken nuggets'
    if jp and m == tostring(jp):lower() then return true end
    return false
end
function Party_Say(msg)
    if not msg or msg == '' then
        return
    end
    msg = tostring(msg)
    -- Never put addon/bot branding in party chat.
    msg = msg:gsub('%[Domo%]', ''):gsub('%[domo%]', '')
    msg = msg:gsub('[Dd]omo%s*', '')
    msg = msg:gsub('[Bb]otting', ''):gsub('[Bb]ot%s+', '')
    msg = msg:gsub('%s+', ' '):match('^%s*(.-)%s*$') or ''
    if msg == '' then
        return
    end
    if not Party_Say_Allowed(msg) then
        -- Local echo only — do not spam party.
        windower.add_to_chat(2, '[Domo] (local) ' .. msg)
        return
    end
    -- Drop exact duplicate if still in queue or sent within the gap window.
    if party_say_last_line == msg and (os.clock() - (party_say_last_at or 0)) < PARTY_SAY_GAP then
        return
    end
    for _, queued in ipairs(party_say_q) do
        if queued == msg then
            return
        end
    end
    party_say_q[#party_say_q + 1] = msg
    if party_say_running then
        return
    end
    party_say_running = true
    coroutine.schedule(function()
        while #party_say_q > 0 do
            local line = table.remove(party_say_q, 1)
            party_say_last_line = line
            party_say_last_at = os.clock()
            windower.send_command('input /p ' .. line)
            if #party_say_q > 0 then
                coroutine.sleep(PARTY_SAY_GAP)
            end
        end
        party_say_running = false
    end, 0.2)
end
-- Alias used by Camp/Limbus helpers.
function Party_Chat(msg)
    Party_Say(msg)
end
local TRUST_PARTY_KEYS = {'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}
local MAX_PARTY_SIZE = 6
-- PARTY JOIN
-- Private join phrase (loaded from data/trusted_players.txt).
-- Falls back to settings.party_join.phrase, then "chicken nuggets".
local private_join_phrase = nil
local function Join_Config()
    local cfg = party_join or {}
    local phrase = private_join_phrase
        or (cfg.phrase and tostring(cfg.phrase))
        or 'chicken nuggets'
    return {
        enabled = cfg.enabled ~= false,
        phrase = string.lower(phrase),
        invite_timeout = cfg.invite_timeout or 60,
        fight_timeout = cfg.fight_timeout or 120,
        level_sync = cfg.level_sync ~= false,
    }
end
-- For the UI / //domo phrase
function Get_Join_Phrase()
    return Join_Config().phrase
end
-- WHO MAY JOIN WITH THE PHRASE
--   list (default): only players on data/trusted_players.txt (an empty list = everyone)
--   all:            anyone who sends the phrase. Joiners are NOT added to the trusted
--                   list in this mode, so they cannot use party-chat commands.
local JOIN_ALL_WARNING =
    '[Domo] WARNING! This setting allows all players who know the phrase to join. Use with caution.'
function Join_All_On()
    return settings and settings.join_all and true or false
end
function Join_Toggle_Mode(force)
    if not settings then
        return false
    end
    if force == nil then
        settings.join_all = not Join_All_On()
    else
        settings.join_all = force and true or false
    end
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end
    if settings.join_all then
        windower.add_to_chat(167, JOIN_ALL_WARNING)
    else
        windower.add_to_chat(2, '[Domo] Join mode: trusted list only.')
    end
    return settings.join_all
end
-- Remind you at load if you left it open.
coroutine.schedule(function()
    if Join_All_On() then
        windower.add_to_chat(167, JOIN_ALL_WARNING)
    end
end, 4)
local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end
local function Tell(name, msg)
    windower.send_command('input /t ' .. name .. ' ' .. msg)
end
local function Find_Party_Member(name)
    local party = windower.ffxi.get_party()
    if not party then
        return nil
    end
    local want = string.lower(name)
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local m = party[key]
        if m and m.name and string.lower(m.name) == want then
            return m, key
        end
    end
    return nil
end
local function Is_Known_Trust_Name(name)
    if not name or name == '' then
        return false
    end
    local want = string.lower(name)
    if type(tracked_trusts) == 'table' then
        for _, n in ipairs(tracked_trusts) do
            if string.lower(tostring(n)) == want then
                return true
            end
        end
    end
    if type(trust_jobs) == 'table' then
        for n in pairs(trust_jobs) do
            if string.lower(tostring(n)) == want then
                return true
            end
        end
    end
    if type(Get_Living_Trusts) == 'function' then
        local ok, living = pcall(Get_Living_Trusts)
        if ok and type(living) == 'table' then
            for n in pairs(living) do
                if string.lower(tostring(n)) == want then
                    return true
                end
            end
        end
    end
    return false
end
local function Is_Trust_Member(m)
    if not m or not m.name then
        return false
    end
    if m.mob then
        return m.mob.is_npc and true or false
    end
    -- Fallback when m.mob is temporarily nil (zoning, out of range, or spawning)
    return Is_Known_Trust_Name(m.name)
end
local function Is_Self_Party_Leader()
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    if not party or not me then
        return false
    end
    local leader_id = party.party1_leader
    -- Solo players (no party formed yet) have no party1_leader and can invite
    if not leader_id or leader_id == 0 then
        return true
    end
    return leader_id == me.id
end
-- Real players in the party (us included). A member we cannot see is
-- assumed to be a player unless their name matches a known trust.
local function Party_Players()
    local out = {}
    local party = windower.ffxi.get_party()
    if not party then
        return out
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local m = party[key]
        if m and m.name and not Is_Trust_Member(m) then
            out[#out + 1] = m
        end
    end
    return out
end
-- All real players must be confirmed in our current zone.
-- Missing zone information is NOT treated as ready.
local function All_Party_Players_In_Zone()
    local info = windower.ffxi.get_info()
    local me = windower.ffxi.get_player()
    if not info or info.zone == nil or not me then
        return false
    end
    local players = Party_Players()
    if #players == 0 then
        return false
    end
    for _, member in ipairs(players) do
        if member.name ~= me.name then
            local member_zone = member.zone
            if member_zone == nil and member.mob then
                member_zone = member.mob.zone
            end
            if member_zone == nil or member_zone ~= info.zone then
                return false
            end
        end
    end
    return true
end
local function Count_Trusts_In_Party()
    local n = 0
    local party = windower.ffxi.get_party()
    if not party then
        return 0
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        if Is_Trust_Member(party[key]) then
            n = n + 1
        end
    end
    return n
end
local function Count_Party_Members()
    local n = 0
    local party = windower.ffxi.get_party()
    if not party then
        return 0
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        if party[key] and party[key].name then
            n = n + 1
        end
    end
    return n
end
-- Lowest master level among real players. ONLY characters with a master
-- level of 1 or higher count: syncing to a non-master would drop everyone
-- below what they can fight at. Returns the member to sync to, whether
-- anyone counted is higher than them, a reason when there is no answer,
-- and the master level synced to.
local function Pick_Sync_Target()
    local me = windower.ffxi.get_player()
    if not me then
        return nil, false, 'no player'
    end
    local lowest, lowest_ml, highest_ml = nil, nil, nil
    for _, m in ipairs(Party_Players()) do
        local ml
        if m.name == me.name then
            ml = me.master_level or my_master_level
        else
            local info = Get_Party_Member_Info(m)
            ml = info and info.master_level
        end
        if ml == nil then
            return nil, false, 'master level of ' .. m.name .. ' not known yet'
        end
        if ml >= 1 then
            if not lowest_ml or ml < lowest_ml then
                lowest, lowest_ml = m, ml
            end
            if not highest_ml or ml > highest_ml then
                highest_ml = ml
            end
        end
    end
    if not lowest then
        return nil, false, 'nobody in the party has a master level'
    end
    return lowest, highest_ml > lowest_ml, nil, lowest_ml
end
-- Which trusts to keep. A trust whose job matches the joiner's goes
-- first, then trust_sacrifice_order, then whoever was summoned last.
local function Choose_Trusts_To_Keep(roster, joiner_job, cut)
    local keep = {}
    for i, name in ipairs(roster) do
        keep[i] = name
    end
    local dropped = {}
    local function index_of(name)
        for i, n in ipairs(keep) do
            if n == name then
                return i
            end
        end
        return nil
    end
    local jobs = trust_jobs or {}
    for _ = 1, cut do
        local victim = nil
        if joiner_job then
            for _, name in ipairs(keep) do
                if jobs[name] == joiner_job then
                    victim = name
                    break
                end
            end
        end
        if not victim then
            for _, group in ipairs(trust_sacrifice_order or {}) do
                for _, name in ipairs(group) do
                    if index_of(name) then
                        victim = name
                        break
                    end
                end
                if victim then
                    break
                end
            end
        end
        if not victim then
            victim = keep[#keep]
        end
        if victim then
            table.remove(keep, index_of(victim))
            dropped[#dropped + 1] = victim
        end
    end
    return keep, dropped
end
-- Each run owns an id; bumping party_join_run_id (cancel, or a newer run)
-- tells a running join to stop at its next check.
local party_join_run_id = 0
-- Extra seconds the join may run past its normal limit while it waits on the trusts'
-- in-game recast timers (set by Party_Join_Run, read by the watchdog).
local party_join_extra_wait = 0
local function Fmt_Secs(sec)
    sec = math.max(0, math.floor(tonumber(sec) or 0))
    return string.format('%d:%02d', math.floor(sec / 60), sec % 60)
end
local function Join_Aborted(run_id)
    return run_id ~= party_join_run_id or not Start_Engine
end
-- Dismiss trusts and verify the party data updates before trying to invite.
-- Retries /retr all periodically in case the character was mid-cast or busy
-- when the first command fired.
local function Dismiss_Trusts_And_Wait(run_id, timeout)
    if Count_Trusts_In_Party() == 0 then
        return true
    end
    -- Ensure we are not engaged or moving when dismissing trusts
    local me = windower.ffxi.get_player()
    if me and me.status == 1 then
        windower.send_command('input /attack off')
    end
    windower.ffxi.follow(0)
    windower.ffxi.run(false)
    for elapsed = 0, timeout do
        if Join_Aborted(run_id) then
            return false
        end
        if Count_Trusts_In_Party() == 0 then
            return true
        end
        -- Send /retr all initially and retry every 3 seconds if still present
        if elapsed % 3 == 0 then
            windower.send_command('input /retr all')
        end
        coroutine.sleep(1)
    end
    return Count_Trusts_In_Party() == 0
end
-- The whole flow. Sleeps live at this level (no pcall around them).
local function Party_Join_Run(name, run_id)
    local cfg = Join_Config()
    Say('Got it — pausing pulls until ' .. name .. ' is in.')
    Tell(name, 'please wait a sec!')
    -- 1. Let a fight in progress finish. "Engaged" only counts while <t> is
    -- a live monster: with trusts out the character can sit engaged on
    -- nothing, and that used to burn the whole fight_timeout.
    local started = os.clock()
    local last_report = started
    local idle_checks = 0
    while not Join_Aborted(run_id) do
        local me = windower.ffxi.get_player()
        if not me or me.status ~= 1 then
            break
        end
        local t = windower.ffxi.get_mob_by_target('t')
        local live_fight = t and t.id and t.is_npc
            and type(t.hpp) == 'number' and t.hpp > 0
            and not Is_Party_Member(t.id)
        if live_fight then
            idle_checks = 0
        else
            idle_checks = idle_checks + 1
            if idle_checks >= 4 then
                Say('Still locked on nothing, dropping combat.')
                windower.send_command('input /attack off')
                if Clear_Combat_Target then
                    Clear_Combat_Target()
                end
                break
            end
        end
        local now = os.clock()
        if now - started > cfg.fight_timeout then
            Say('This fight is dragging, moving on.')
            break
        end
        if now - last_report >= 20 then
            last_report = now
            Say('Still waiting on the current fight' ..
                (t and t.name and (' (' .. t.name .. ')') or '') .. '...')
        end
        coroutine.sleep(1)
    end
    if Join_Aborted(run_id) then
        return
    end
    -- Verify we are actually allowed to invite (must be solo or party leader).
    if not Is_Self_Party_Leader() then
        Say('Cannot invite ' .. name .. ' — I am not the party leader.')
        Tell(name, 'I am not the party leader right now, so I cannot send an invite.')
        return
    end
    -- 2. Dismiss any active trusts BEFORE inviting so trust AI/casting does not
    -- interfere with party slots, combat state, or subsequent level sync.
    if not Find_Party_Member(name) then
        if Count_Party_Members() >= MAX_PARTY_SIZE and Count_Trusts_In_Party() == 0 then
            Say('Party is full of players — no room for ' .. name .. '.')
            Tell(name, 'Party is full and there are no trusts to dismiss. Try again when a spot opens.')
            return
        end
        if Count_Trusts_In_Party() > 0 then
            Say('Dismissing trusts to prepare party for ' .. name .. '.')
            if not Dismiss_Trusts_And_Wait(run_id, 12) then
                if not Join_Aborted(run_id) then
                    Say('Couldn’t dismiss trusts cleanly. Cancelling the join.')
                    Tell(name, 'Couldn’t clear trusts right now. Try again in a bit.')
                end
                return
            end
            -- Brief settle delay after trusts vanish before sending /pcmd add
            coroutine.sleep(1)
        end
    end
    if Join_Aborted(run_id) then
        return
    end
    -- Invite and wait for them to accept.
    if not Find_Party_Member(name) then
        Tell(name, 'Inv sending!')
        windower.send_command('input /pcmd add ' .. name)
    end
    local waited = 0
    local resent = false
    while not Find_Party_Member(name) do
        if Join_Aborted(run_id) then
            return
        end
        if waited >= cfg.invite_timeout then
            Say(name .. ' never accepted the invite. Waiting for the next request.')
            Tell(name, 'Invite timed out. Just say the phrase again when you’re ready.')
            return
        end
        if not resent and waited >= cfg.invite_timeout / 2 then
            resent = true
            if Is_Self_Party_Leader() then
                windower.send_command('input /pcmd add ' .. name)
            end
        end
        coroutine.sleep(1)
        waited = waited + 1
    end
    Say(name .. ' is in.')
    -- Save the new party member immediately. Party_Tick is paused while
    -- this join routine owns the party, so do not wait for the monitor.
    Party_Add_Trusted_Player(name, true)
    -- Wait until every real player is confirmed in our zone before
    -- continuing to level sync or summon trusts.
    local last_zone_message = os.clock()
    if not All_Party_Players_In_Zone() then
        windower.add_to_chat(2, '[Domo] Waiting on everyone before starting.')
    end
    while not All_Party_Players_In_Zone() do
        if Join_Aborted(run_id) then
            return
        end
        local now = os.clock()
        if now - last_zone_message >= 20 then
            last_zone_message = now
            windower.add_to_chat(2, '[Domo] Waiting on everyone before starting.')
        end
        coroutine.sleep(1)
    end
    if Join_Aborted(run_id) then
        return
    end
    -- 3. Give their job / level / master level a moment to arrive.
    local joiner, info
    for _ = 1, 8 do
        joiner = Find_Party_Member(name)
        info = joiner and Get_Party_Member_Info(joiner)
        if info then
            break
        end
        coroutine.sleep(1)
    end
    local joiner_job = info and info.job or nil
    Say(name .. ': ' .. tostring(joiner_job or 'job unknown') ..
        (info and (' lv' .. tostring(info.level) .. ' ML' .. tostring(info.master_level)) or ''))
    -- 4. Level sync to the lowest level / master level.
    if cfg.level_sync then
        if Has_Level_Sync() then
            Say('Level sync is already up, leaving it alone.')
        else
            if my_master_level == nil then
                Request_Own_Status()
                for _ = 1, 3 do
                    if my_master_level ~= nil then
                        break
                    end
                    coroutine.sleep(1)
                end
            end
            local target, need, why, target_ml = Pick_Sync_Target()
            if not target then
                Say('Skipping level sync: ' .. tostring(why) .. '.')
            elseif not need then
                Say('No sync needed — ' .. target.name .. ' (ML' .. tostring(target_ml) .. ') is already the lowest.')
            else
                if Count_Trusts_In_Party() > 0 then
                    Say('Dismissing trusts before level sync.')
                    if not Dismiss_Trusts_And_Wait(run_id, 12) then
                        Say('Couldn’t fully dismiss trusts, trying the sync anyway.')
                    end
                end
                if Join_Aborted(run_id) then
                    return
                end
                Set_Level_Sync(target.name)
                local synced = false
                for _ = 1, 8 do
                    coroutine.sleep(1)
                    if Has_Level_Sync() then
                        synced = true
                        break
                    end
                end
                if synced then
                    Say('Level sync is up.')
                else
                    Say('Level sync didn’t take. Do it manually from the party menu — I’ll wait up to 45s.')
                    for _ = 1, 45 do
                        if Join_Aborted(run_id) or Has_Level_Sync() then
                            break
                        end
                        coroutine.sleep(1)
                    end
                end
            end
        end
    end
    if Join_Aborted(run_id) then
        return
    end
    -- 5. Trust roster: the party has six slots and the new player took one.
    local roster = {}
    for i, n in ipairs(tracked_trusts) do
        roster[i] = n
    end
    local humans = #Party_Players()
    local max_trusts = math.max(0, MAX_PARTY_SIZE - humans)
    local cut = math.max(0, #roster - max_trusts)
    local keep, dropped = Choose_Trusts_To_Keep(roster, joiner_job, cut)
    if #dropped > 0 then
        Say('Not bringing back: ' .. table.concat(dropped, ', '))
    end
    -- Dismiss trusts if any need to be removed from the roster.
    if #dropped > 0 and Count_Trusts_In_Party() > 0 then
        Say('Dismissing trusts before bringing the selected ones back.')
        if not Dismiss_Trusts_And_Wait(run_id, 12) then
            if not Join_Aborted(run_id) then
                Say('Trusts did not dismiss cleanly. Leaving the join paused for safety. Use //domo join cancel if needed.')
            end
            return
        end
    end
    tracked_trusts = keep
    trust_resummon_last = {}
    trust_recovery_casting = nil
    party_join_resummon_ok = true
    if #keep > 0 then
        -- Trust spells sit on the game's own recast timer (240 s each in Windower's
        -- resources, counted from when each was cast). Wait on that real timer instead of
        -- a fixed number, then give the casts time to land. Fighting resumes after this.
        local recast_left = (Trust_Max_Recast_Left and Trust_Max_Recast_Left(keep)) or 0
        party_join_extra_wait = math.ceil(recast_left) + 150
        Say('Bringing back: ' .. table.concat(keep, ', ') ..
            (recast_left > 0 and (' (trust recast: ' .. Fmt_Secs(recast_left) .. ' left)') or ''))
        local deadline = os.time() + math.ceil(recast_left) + 120
        local last_report = os.time()
        local all_up = false
        while not Join_Aborted(run_id) and os.time() < deadline do
            local living = Get_Living_Trusts()
            all_up = true
            for _, n in ipairs(keep) do
                if not living[n] then
                    all_up = false
                    break
                end
            end
            if all_up then
                break
            end
            if os.time() - last_report >= 30 then
                last_report = os.time()
                local left = (Trust_Max_Recast_Left and Trust_Max_Recast_Left(keep)) or 0
                if left > 0 then
                    Say('Waiting on the trust recast: ' .. Fmt_Secs(left) .. ' left.')
                else
                    Say('Waiting for the trusts to appear...')
                end
            end
            coroutine.sleep(1)
        end
        if not all_up and not Join_Aborted(run_id) then
            Say('Not every trust is back yet. Domo keeps trying them in the background.')
        end
    end
    if Join_Aborted(run_id) then
        return
    end
    Tell(name, 'You are in. Back to it.')
    Say('Party join done.')
end
local function Party_Join_Reset()
    party_join_active = false
    party_join_resummon_ok = false
    party_join_name = nil
end
function Party_Join_Cancel()
    party_join_queue = {}
    if not party_join_active then
        Say('No party join running (queue cleared).')
        return
    end
    party_join_run_id = party_join_run_id + 1
    Party_Join_Reset()
    Say('Party join cancelled (queue cleared).')
end
-- Simple FIFO queue for join requests while another join is in progress.
party_join_queue = party_join_queue or {}
local function Party_Join_Queue_Kick()
    if party_join_active then
        return
    end
    local next_name = table.remove(party_join_queue, 1)
    if next_name then
        Say('Starting queued join for ' .. next_name .. '.')
        Party_Join_Begin(next_name)
    end
end
function Party_Join_Begin(name)
    if not Start_Engine then
        Say('Start Domo first (//domo start).')
        return false
    end
    if not Join_Config().enabled then
        return false
    end
    if not Is_Self_Party_Leader() then
        Say('Cannot start party join for ' .. tostring(name) .. ' — I am not the party leader.')
        Tell(name, 'I am not the party leader right now, so I cannot invite you.')
        return false
    end
    -- Queue instead of dropping a second request mid-join.
    if party_join_active then
        for _, n in ipairs(party_join_queue) do
            if string.lower(n) == string.lower(name) then
                Say(name .. ' is already queued for a party join.')
                return false
            end
        end
        party_join_queue[#party_join_queue + 1] = name
        Say('Join already running — queued ' .. name .. ' (' .. #party_join_queue .. ' waiting).')
        Tell(name, 'You are queued for an invite. Hang tight.')
        return true
    end
    party_join_active = true
    party_join_name = name
    party_join_resummon_ok = false
    party_join_run_id = party_join_run_id + 1
    local run_id = party_join_run_id
    coroutine.schedule(function()
        local ok, err = Yield_Safe_Pcall(Party_Join_Run, name, run_id)
        if not ok then
            Say('Party join crashed: ' .. tostring(err) .. ' — resuming pulls.')
        end
        -- Only the run that still owns the flag may clear it.
        if run_id == party_join_run_id then
            Party_Join_Reset()
            Party_Join_Queue_Kick()
        end
    end, 0)
    -- Watchdog: invalidate the run if it takes too long (rejoin hang safety).
    -- The limit stretches by however long the trusts' recast timers need.
    party_join_extra_wait = 0
    coroutine.schedule(function()
        local waited = 0
        while waited < 180 + (party_join_extra_wait or 0) do
            coroutine.sleep(5)
            waited = waited + 5
            if run_id ~= party_join_run_id or not party_join_active then
                return
            end
        end
        if run_id == party_join_run_id and party_join_active then
            Say('Party join timed out, resuming.')
            party_join_run_id = party_join_run_id + 1
            Party_Join_Reset()
            Party_Join_Queue_Kick()
        end
    end, 0)
    return true
end
-- Incoming tell containing the phrase (default "chicken nuggets").
-- Case, punctuation and extra words do not matter.
local function Phrase_Words(text)
    local t = string.lower(text or ''):gsub('[^%w]+', ' ')
    return ' ' .. (t:match('^%s*(.-)%s*$')) .. ' '
end
windower.register_event('chat message', function(message, sender, mode, gm)
    if mode ~= 3 or not message or not sender then
        return
    end
    local cfg = Join_Config()
    if not cfg.enabled then
        return
    end
    if not string.find(Phrase_Words(message), Phrase_Words(cfg.phrase), 1, true) then
        return
    end
    local me = windower.ffxi.get_player()
    if me and string.lower(me.name) == string.lower(sender) then
        return
    end
    if not Start_Engine then
        Say('Got the phrase from ' .. sender .. ' but Domo is not running (//domo start).')
        return
    end
    -- A current party member is trusted automatically.
    if Find_Party_Member(sender) then
        Party_Add_Trusted_Player(sender, true)
        return
    end
    -- If the same player sends the phrase again, restart their join.
    if party_join_active then
        if party_join_name and
            string.lower(party_join_name) == string.lower(sender) then
            Say(sender .. ' sent the phrase again. Restarting their party join.')
            -- Invalidate the previous attempt.
            party_join_run_id = party_join_run_id + 1
            Party_Join_Reset()
            -- Start a fresh attempt for the same player.
            Party_Join_Begin(sender)
            return
        end
        -- Another player cannot interrupt the current join.
        Say('A party join for ' .. tostring(party_join_name) .. ' is already running.')
        return
    end
    -- Players who have left must already be on the saved trusted list.
    if not Join_All_On() and not Party_Is_Trusted(sender) then
        Say('Ignored phrase from ' .. sender .. ' (not on the trusted list).')
        return
    end
    Party_Join_Begin(sender)
end)
-- ===========================================================================
-- PARTY COMMANDS
-- ===========================================================================
-- Party-chat phrases (exact match on the WHOLE line, like "chicken nuggets"):
--   reset | go home | stop | start | hold | resume | regroup | rebuff | tnl
--   plus, with a trust name after them: trust dismiss <name> | trust summon <name>
-- Rename any of them in settings.lua -> party_commands.phrases.
-- Who may use them: data/trusted_players.txt (empty = everyone). Manage
-- it with //domo trust add/remove/list/clear <name>.
-- Also automatic: rez (dead players), doom + debuff cleansing, session stats.
-- Test any phrase locally with  //domo party <phrase>.
-- Globals read by TargetLogic.lua / Domo.lua.
party_hold = false              -- "hold": no new pulls until "resume"
regroup_active = false          -- running to the leader
go_home_active = false          -- warp in progress
rez_pause_active = false        -- somebody is dead / weak from a raise
party_follow_override = false   -- rez / regroup own movement right now
party_rez_busy = false          -- this character is actively raising
party_buffs = {}                -- [member id] = { [buff id] = true } (0x076)
local DEFAULT_PHRASES = {
    reset = 'reset', go_home = 'go home', stop = 'stop', start = 'start',
    hold = 'hold', resume = 'resume', regroup = 'regroup', rebuff = 'rebuff',
    tnl = 'tnl', rezzing = 'rezzing',
    trust_dismiss = 'trust dismiss', trust_summon = 'trust summon',
    inv = 'inv',
    -- "sync <name>" is handled by prefix match in the party-chat handler.
}
local WEAKNESS_BUFF_ID = 1
local RAISE_RANGE = 17
local function Opt(name, default)
    local v = (party_commands or {})[name]
    if v == nil then
        return default
    end
    return v
end
local function Phrase(name)
    local p = (party_commands or {}).phrases
    return string.lower((p and p[name]) or DEFAULT_PHRASES[name])
end
-- The phrase text for a command key (reset, go_home, hold...); UI.lua uses it
-- so a phrase renamed in settings.lua is what the buttons send.
function Party_Phrase_Text(name)
    return Phrase(name)
end
local function Normalize(message)
    local t = string.lower(message):gsub('%s+', ' ')
    return (t:match('^%s*(.-)%s*$'))
end
local function Chat(msg)
    if Party_Say then
        Party_Say(msg)
    else
        windower.send_command('input /p ' .. tostring(msg))
    end
end
local function Clear_Table(t)
    if type(t) == 'table' then
        for k in pairs(t) do
            t[k] = nil
        end
    end
end
-- TRUSTED SENDERS + JOIN PHRASE (private data/trusted_players.txt)
--
-- File format:
--   # Domo private settings
--   phrase: your secret words
--
--   # Trusted players (one name per line)
--   PlayerOne
--   PlayerTwo
local TRUSTED_PLAYERS_PATH =
    windower.addon_path .. 'data/trusted_players.txt'
local function Load_Trusted_And_Phrase()
    local file = io.open(TRUSTED_PLAYERS_PATH, 'r')
    if not file then
        local created_names = {}
        local seen = {}
        local default_phrase = 'chicken nuggets'
        local function add_unique_name(raw)
            local clean = tostring(raw or ''):match('^%s*(.-)%s*$') or ''
            if clean == '' then
                return
            end
            local key = string.lower(clean)
            if not seen[key] then
                seen[key] = true
                created_names[#created_names + 1] = clean
            end
        end
        -- Migrate any existing trusted names from settings.xml.
        local old_names = settings and settings.trusted_players or ''
        if type(old_names) == 'string' then
            for name in old_names:gmatch('[^,%s]+') do
                add_unique_name(name)
            end
        end
        local out_file = io.open(TRUSTED_PLAYERS_PATH, 'w')
        if not out_file then
            Say('Couldn’t create the trusted player list.')
            return created_names, default_phrase
        end
        local ok = pcall(function()
            out_file:write('# Domo private settings\n')
            out_file:write('# phrase: sets the secret join phrase (case-insensitive)\n')
            out_file:write('phrase: ' .. default_phrase .. '\n')
            out_file:write('\n')
            out_file:write('# Trusted players (one name per line)\n')
            for _, name in ipairs(created_names) do
                out_file:write(name .. '\n')
            end
        end)
        out_file:close()
        if ok then
            Say('Created a new trusted player list.')
        else
            Say('Wrote trusted player list with warnings.')
        end
        return created_names, default_phrase
    end
    local names = {}
    local seen = {}
    local phrase = nil
    for line in file:lines() do
        local trimmed = line:match('^%s*(.-)%s*$') or ''
        if trimmed ~= '' and not trimmed:match('^#') then
            local p = trimmed:match('^[Pp][Hh][Rr][Aa][Ss][Ee]%s*:%s*(.+)$')
            if p then
                local val = p:match('^%s*(.-)%s*$') or ''
                val = val:gsub('^["\'](.-)["\']$', '%1')
                val = val:match('^%s*(.-)%s*$')
                if val ~= '' then
                    phrase = val
                end
            else
                local key = string.lower(trimmed)
                if not seen[key] then
                    seen[key] = true
                    names[#names + 1] = trimmed
                end
            end
        end
    end
    file:close()
    return names, phrase
end
local trusted_players, loaded_phrase = Load_Trusted_And_Phrase()
private_join_phrase = loaded_phrase
local function Trusted_Names()
    return trusted_players
end
-- Save the trusted list + current phrase. The active data is only changed
-- after the file has been written and closed successfully.
local function Save_Trusted(list, phrase_override)
    local phrase = phrase_override or private_join_phrase or 'chicken nuggets'
    local file = io.open(TRUSTED_PLAYERS_PATH, 'w')
    if not file then
        Say('Couldn’t save the trusted player list.')
        return false
    end
   local ok, write_error = pcall(function()
        assert(file:write('# Domo private settings\n'))
        assert(file:write('# phrase: sets the secret join phrase (case-insensitive)\n'))
        assert(file:write('phrase: ' .. tostring(phrase) .. '\n'))
        assert(file:write('\n'))
        assert(file:write('# Trusted players (one name per line)\n'))
        for _, name in ipairs(list) do
            assert(file:write(name .. '\n'))
        end
    end)
    local close_ok, close_error = file:close()
    if not ok or not close_ok then
        Say('Couldn’t save the trusted player list: ' ..
            tostring(write_error or close_error or 'file write failed'))
        return false
    end
    local saved = {}
    for _, name in ipairs(list) do
        saved[#saved + 1] = name
    end
    trusted_players = saved
    private_join_phrase = phrase
    return true
end
function Party_Is_Trusted(sender)
    local list = Trusted_Names()
    if #list == 0 then
        return true
    end
    local want = string.lower(sender or '')
    for _, name in ipairs(list) do
        if string.lower(name) == want then
            return true
        end
    end
    return false
end
-- Automatically add a player to the persistent trusted list.
-- Returns true only when a new name was successfully saved.
-- auto = true for the automatic adds (party members, joiners). In "all players"
-- join mode those are skipped, so strangers who join cannot command the bot.
function Party_Add_Trusted_Player(name, auto)
    if type(name) ~= 'string' or name == '' then
        return false
    end
    if auto and Join_All_On and Join_All_On() then
        return false
    end
    local current = Trusted_Names()
    local want = string.lower(name)
    for _, existing in ipairs(current) do
        if string.lower(existing) == want then
            return false
        end
    end
    -- Build a new list instead of mutating the active list before saving.
    local list = {}
    for _, existing in ipairs(current) do
        list[#list + 1] = existing
    end
    list[#list + 1] = name
    if not Save_Trusted(list) then
        return false
    end
    Say('Added ' .. name .. ' to the trusted list.')
    return true
end
-- Automatically trust real players currently in the party.
-- Trust NPCs and our own character must be excluded by Roster().
local function Trust_Party_Players(roster)
    for _, member in ipairs(roster) do
        if not member.is_me then
            Party_Add_Trusted_Player(member.name, true)
        end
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
function Party_Death_Begin()
    if Opt('rez_enabled', true) == false then
        return false
    end
    local others = 0
    for _, e in ipairs(Roster()) do
        if not e.is_me and not e.dead then
            others = others + 1
        end
    end
    if others == 0 then
        return false
    end
    Chat('rez')
    rez_pause_active = true
    return true
end
function Party_Rez_Timeout()
    return Opt('rez_timeout', 180)
end
-- Raise prompt on the dead character: accept it.
local function Accept_Raise()
    local me = windower.ffxi.get_player()
    local mob = me and windower.ffxi.get_mob_by_id(me.id)
    if not mob or not me.vitals or me.vitals.hp > 0 then
        return
    end
    Say('Accepting the raise.')
    pcall(function()
        packets.inject(packets.new('outgoing', 0x01A, {
            ['Target'] = me.id,
            ['Target Index'] = mob.index,
            ['Category'] = 0x0D,
            ['Param'] = Opt('raise_accept_param', 0),
            ['X Offset'] = 0,
            ['Z Offset'] = 0,
            ['Y Offset'] = 0,
        }))
    end)
end
-- DeathLogic.lua registers this same hook (guarded by death_logic_raise_hook);
-- only register it here if DeathLogic did not, otherwise Accept_Raise fires twice.
if not death_logic_raise_hook then
    death_logic_raise_hook = true
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x0F9 or not Start_Engine or Opt('rez_enabled', true) == false then
        return
    end
    local me = windower.ffxi.get_player()
    if not me or not me.vitals or me.vitals.hp > 0 then
        return
    end
    local ok, p = pcall(packets.parse, 'incoming', data)
    if ok and p and (p.Category == 2 or p.Category == 'Tractor dialogue') then
        return
    end
    coroutine.schedule(Accept_Raise, 1.2)
end)
end
-- DOOM + DEBUFF CLEANSING (healers: WHM / SCH main or sub)
local CLEANSE_SPELL = {
    ['doom'] = 'Cursna', ['curse'] = 'Cursna', ['poison'] = 'Poisona',
    ['paralysis'] = 'Paralyna', ['blindness'] = 'Blindna', ['silence'] = 'Silena',
    ['petrification'] = 'Stona', ['disease'] = 'Viruna', ['plague'] = 'Viruna',
    ['slow'] = 'Erase', ['weight'] = 'Erase', ['bind'] = 'Erase', ['addle'] = 'Erase',
    ['attack down'] = 'Erase', ['defense down'] = 'Erase',
    ['magic def. down'] = 'Erase', ['max hp down'] = 'Erase',
}
local CLEANSE_PRIORITY = {}
for i, n in ipairs({
    'doom', 'curse', 'petrification', 'silence', 'paralysis', 'blindness', 'poison',
    'disease', 'plague', 'slow', 'bind', 'weight', 'addle', 'attack down',
    'defense down', 'magic def. down', 'max hp down',
}) do
    CLEANSE_PRIORITY[n] = i
end
local cleanse_seen = {}
local cleanse_cd = {}
local doom_announced = false
local holy_last = nil
local holy_tries = 0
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
-- SESSION STATS ("tnl")
party_stats = {
    start = nil,
    kills = 0,
    exp = 0,
    lp = 0,
    ep = 0,
    cp = 0,
    -- Normal EXP bar
    cur = nil,
    req = nil,
    -- Capacity Point bar
    cp_cur = nil,
    cp_req = nil,
    -- Exemplar Point / Master Level bar
    ep_cur = nil,
    ep_req = nil,
    ml = nil
}
function Party_Stats_Reset()
    party_stats.start = os.time()
    party_stats.kills = 0
    party_stats.exp = 0
    party_stats.lp = 0
    party_stats.ep = 0
    party_stats.cp = 0
end
local function Commas(n)
    local s = tostring(math.floor(n or 0))
    local out = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (out:gsub('^,', ''))
end
local function Fmt_Duration(sec)
    sec = math.floor(sec)
    return string.format('%dh %02dm %02ds',
        math.floor(sec / 3600),
        math.floor(sec / 60) % 60,
        sec % 60)
end
-- Stats go to the Windower console AND the in-game chat log.
local function Stats_Out(line)
    print(line)
    windower.add_to_chat(2, line)
end
function Party_Print_Stats()
    local s = party_stats
    if not s.start then
        Stats_Out('[Domo] No session yet. //domo start first.')
        return
    end
    local elapsed = math.max(1, os.time() - s.start)
    local per_hr = 3600 / elapsed
    local me = windower.ffxi.get_player()
    local job_lvl = me and me.main_job_level or 0
    -- Session duration and kills
    Stats_Out(string.format(
        '[Domo] Ran for %s | kills: %d (%.1f/hr)',
        Fmt_Duration(elapsed),
        s.kills,
        s.kills * per_hr
    ))
    -- Session gains and hourly rates
    Stats_Out(string.format(
        '[Domo] EXP: %s (%s/hr) | LP: %s (%s/hr) | EP: %s (%s/hr) | CP: %s (%s/hr)',
        Commas(s.exp),
        Commas(math.floor(s.exp * per_hr + 0.5)),
        Commas(s.lp),
        Commas(math.floor((s.lp or 0) * per_hr + 0.5)),
        Commas(s.ep),
        Commas(math.floor((s.ep or 0) * per_hr + 0.5)),
        Commas(s.cp),
        Commas(math.floor((s.cp or 0) * per_hr + 0.5))
    ))
    -- PROGRESSION TRACKING
    --
    -- Job level 1-98: EXP
    -- Job level 99, before ML unlock: CP
    -- Master Level 0+: EP
    -- NORMAL LEVELING (1-98)
    if job_lvl < 99 then
        if s.cur and s.req and s.req > 0 then
            local remaining = math.max(0, s.req - s.cur)
            local line = '[Domo] EXP to next level: ' .. Commas(remaining)
            if s.exp > 0 and remaining > 0 then
                line = line .. ' (about ' ..
                    Fmt_Duration(remaining / (s.exp / elapsed)) ..
                    ' at this rate)'
            elseif remaining <= 0 then
                line = line .. ' | Ready for next level!'
            end
            Stats_Out(line)
        end
    -- MASTER LEVEL PROGRESSION. The status packet says "Master Level 0, 0 / 2500 EP" for any level
    -- 99 job, mastered or not, so it only counts when the level is above 0 or EP really moved.
    elseif s.ml ~= nil and s.ml >= 0
        and (s.ml > 0 or (s.ep_cur or 0) > 0 or (s.ep or 0) > 0)
        and s.ep_cur ~= nil
        and s.ep_req ~= nil
        and s.ep_req > 0 then
        local remaining = math.max(0, s.ep_req - s.ep_cur)
        local ep_hr = (s.ep or 0) * per_hr
        local line = string.format(
            '[Domo] Master Level %s | EP: %s / %s | Remaining: %s',
            tostring(s.ml),
            Commas(s.ep_cur),
            Commas(s.ep_req),
            Commas(remaining)
        )
        if remaining > 0 and ep_hr > 0 then
            line = line .. string.format(
                ' | ETA: %s',
                Fmt_Duration(remaining / (ep_hr / 3600))
            )
        elseif remaining <= 0 then
            line = line .. ' | Ready for next ML!'
        else
            line = line .. ' | EP/hr too low to estimate'
        end
        Stats_Out(line)
    -- LEVEL 99, BEFORE MASTER LEVEL UNLOCK
    elseif job_lvl >= 99 then
        if s.cp_cur and s.cp_req and s.cp_req > 0 then
            local remaining = math.max(0, s.cp_req - s.cp_cur)
            local cp_hr = (s.cp or 0) * per_hr
            local line = string.format(
                '[Domo] Level %d (no Master Level) | CP to next Job Point: %s / %s | Remaining: %s',
                job_lvl,
                Commas(s.cp_cur),
                Commas(s.cp_req),
                Commas(remaining)
            )
            if remaining > 0 and cp_hr > 0 then
                line = line .. string.format(
                    ' | ETA: %s',
                    Fmt_Duration(remaining / (cp_hr / 3600))
                )
            elseif remaining <= 0 then
                line = line .. ' | Ready for next Job Point!'
            else
                line = line .. ' | CP/hr too low to estimate'
            end
            Stats_Out(line)
        else
            Stats_Out('[Domo] CP progression unavailable. Waiting for status packet.')
        end
    end
end
function Party_Tnl()
    Request_Own_Status()
    coroutine.schedule(Party_Print_Stats, 1.5)
end
windower.register_event('incoming text', function(original)
    if not Start_Engine or not party_stats.start or not original then
        return
    end
    local me = windower.ffxi.get_player()
    if not me then
        return
    end
    -- EXP
    local n = string.match(original,
        me.name .. ' gains (%d+) experience points')
    if n then
        party_stats.kills = party_stats.kills + 1
        party_stats.exp = party_stats.exp + tonumber(n)
        return
    end
    -- Limit Points
    n = string.match(original,
        me.name .. ' gains (%d+) limit points')
    if n then
        party_stats.kills = party_stats.kills + 1
        party_stats.lp = party_stats.lp + tonumber(n)
        return
    end
    -- Exemplar Points
    n = string.match(original,
        me.name .. ' gains (%d+) exemplar points')
    if n then
        party_stats.kills = party_stats.kills + 1
        party_stats.ep = party_stats.ep + tonumber(n)
        return
    end
    -- Capacity Points
    n = string.match(original,
        me.name .. ' gains (%d+) capacity points')
    if n then
        party_stats.cp = (party_stats.cp or 0) + tonumber(n)
        return
    end
end)
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x061 then
        return
    end
    local ok, p = pcall(packets.parse, 'incoming', data)
    if ok and p then
        -- Normal EXP progress
        party_stats.cur = p['Current EXP']
        party_stats.req = p['Required EXP']
        -- Capacity Point progress
        party_stats.cp_cur = p['Current Capacity Points']
        party_stats.cp_req = p['Required Capacity Points']
        -- Exemplar Point progress
        party_stats.ep_cur = p['Current Exemplar Points']
        party_stats.ep_req = p['Required Exemplar Points']
        -- Master Level (0 is a valid Master Level!)
        party_stats.ml = p['Master Level']
    end
end)
-- GO HOME
go_home_zoned = false
-- The warp items themselves (detection, timers, equipping, using, fallbacks)
-- live in WarpLogic.lua.
-- First real (non-trust) party BLM who is not us, or nil.
local function Party_Player_BLM()
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    if not party or not me then
        return nil
    end
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name and m.name ~= me.name then
            -- Trusts / NPCs are not player warps.
            if m.mob and m.mob.is_npc then
                -- skip
            else
                local job = nil
                if Get_Party_Member_Job then
                    job = Get_Party_Member_Job(m)
                end
                if not job and m.mob and m.mob.main_job then
                    job = m.mob.main_job
                end
                -- Windower party member often has .main_job as string or id
                if not job and m.main_job then
                    job = m.main_job
                end
                if type(job) == 'number' and res and res.jobs and res.jobs[job] then
                    job = res.jobs[job].ens or res.jobs[job].en
                end
                if job and string.upper(tostring(job)) == 'BLM' then
                    return m.name
                end
            end
        end
    end
    return nil
end
local function Party_Other_Players_Still_Here()
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    if not party or not me then
        return false
    end
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name and m.name ~= me.name and m.mob and not m.mob.is_npc then
            if type(m.mob.distance) == 'number' and m.mob.distance < 50 * 50 then
                return true
            end
        end
    end
    return false
end
local function Party_Go_Home()
    local me = windower.ffxi.get_player()
    if not me or not Start_Engine or go_home_active then
        return
    end
    if me.vitals and me.vitals.hp <= 0 then
        Say("Can't warp while dead.")
        return
    end
    go_home_active = true
    go_home_zoned = false
    Say('Warping home...')
    windower.send_command('input /attack off')
    if Clear_Combat_Target then
        Clear_Combat_Target()
    end
    windower.ffxi.follow(0)
    windower.ffxi.run(false)
    coroutine.schedule(function()
        while go_home_active do
            isBusy = math.max(isBusy or 0, 3)
            coroutine.sleep(1)
        end
    end, 0)
    local cancelled = function() return not go_home_active end
    -- BLM Go Home: cast Warp on each other player first, then self last.
    if me.main_job == 'BLM' then
        local party = windower.ffxi.get_party()
        local others = {}
        if party then
            for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
                local m = party[key]
                if m and m.name and m.name ~= me.name
                    and m.mob and not m.mob.is_npc
                then
                    others[#others + 1] = m.name
                end
            end
        end
        for _, name in ipairs(others) do
            if cancelled() then return end
            Say('BLM: warping ' .. name .. '...')
            -- Prefer Warp II, then Warp. Target the party member by name.
            windower.send_command('input /ma "Warp II" ' .. name)
            coroutine.sleep(8)
            if cancelled() then return end
            -- If still nearby, try Warp (some servers allow party targets).
            local still = false
            local p2 = windower.ffxi.get_party()
            if p2 then
                for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
                    local m = p2[key]
                    if m and m.name == name and m.mob
                        and type(m.mob.distance) == 'number'
                        and m.mob.distance < 50 * 50
                    then
                        still = true
                        break
                    end
                end
            end
            if still then
                windower.send_command('input /ma "Warp" ' .. name)
                coroutine.sleep(8)
            end
        end
        -- Brief wait so party members finish zoning before self-warp.
        if #others > 0 then
            Say('BLM: warping self last...')
            local deadline = os.clock() + 20
            while go_home_active and os.clock() < deadline do
                if not Party_Other_Players_Still_Here() then
                    break
                end
                coroutine.sleep(1)
            end
            coroutine.sleep(1)
        end
        -- BLM self: spell first, then items.
        if not cancelled() then
            Say('BLM: casting Warp on self...')
            windower.send_command('input /ma "Warp II" <me>')
            coroutine.sleep(10)
            if go_home_zoned or not go_home_active then return end
            windower.send_command('input /ma "Warp" <me>')
            coroutine.sleep(10)
            if go_home_zoned or not go_home_active then return end
        end
    end
    -- Non-BLM with a player BLM in party: wait for BLM to warp you.
    local party_blm = Party_Player_BLM()
    if party_blm and me.main_job ~= 'BLM' then
        Say('Waiting for BLM ' .. party_blm .. ' to warp you...')
        local deadline = os.clock() + 100
        while go_home_active and os.clock() < deadline do
            if go_home_zoned then
                return
            end
            coroutine.sleep(0.5)
        end
        if go_home_zoned or not go_home_active then
            return
        end
        Say('Still here after BLM — trying own warp items.')
    end
    -- Own items: inventory/wardrobe/satchel/sack/case only (not mog-house bags).
    local warped = Warp_Home({
        cancelled = cancelled,
        say = Say,
    })
    if warped or not go_home_active then
        return
    end
    go_home_active = false
    Start_Engine = false
    -- Last resort only after bag scan + BLM wait failed.
    Say('No usable warp item was found. Logging out.')
    windower.send_command('input /logout')
end
windower.register_event('zone change', function()
    party_buffs = {}
    if go_home_active then
        go_home_active = false
        go_home_zoned = true
        Start_Engine = false
        if Domo_Notify_Stop then
            Domo_Notify_Stop()
        else
            windower.add_to_chat(2, '....Stopping Domo Helper....')
            Party_Print_Stats()
        end
        -- Leader disbands the party after a successful Go Home warp.
        if Is_Self_Party_Leader and Is_Self_Party_Leader() then
            coroutine.schedule(function()
                coroutine.sleep(2)
                Say('Disbanding party after Go Home.')
                windower.send_command('input /pcmd breakup')
            end, 0)
        end
    end
end)
-- MONITOR
function Party_Tick()
    local me_player = windower.ffxi.get_player()
    if not me_player then
        return
    end
    -- A party join ("chicken nuggets") owns the party until it finishes.
    if party_join_active then
        rez_pause_active = false
        party_rez_busy = false
        return
    end
    known_cache = windower.ffxi.get_spells()
    local roster = Roster()
    -- Automatically save real party members to the trusted list.
    Trust_Party_Players(roster)
    local me
    for _, e in ipairs(roster) do
        if e.is_me then
            me = e
        end
    end
    if not me then
        return
    end
    -- Pause the party while anyone is dead, and (optionally) until the raised
    -- player's Weakness is gone. Capped so an AFK corpse cannot freeze it.
    local want_pause = false
    if Opt('rez_enabled', true) ~= false then
        for _, e in ipairs(roster) do
            if e.dead then
                want_pause = true
            elseif Opt('wait_for_weakness', true) and e.in_zone and Buff_Set(e)[WEAKNESS_BUFF_ID] then
                want_pause = true
            end
        end
    end
    local now = os.clock()
    if want_pause then
        rez_pause_since = rez_pause_since or now
        rez_pause_active = (now - rez_pause_since) <= Opt('rez_pause_max', 900)
    else
        rez_pause_since = nil
        rez_pause_active = false
    end
    if me.dead then
        return
    end
    Doom_Self_Tick(me)
    Rez_Tick(roster, me)
    if not party_rez_busy then
        Cleanse_Tick(roster)
    end
end
function Party_Monitor()
    while Start_Engine do
        Safe_Tick('Party_Tick', Party_Tick)
        coroutine.sleep(1)
    end
    rez_walking = false
    regroup_walking = false
    party_rez_busy = false
    Sync_Override()
end
function Party_Start()
    party_hold = false
    regroup_active = false
    go_home_active = false
    go_home_zoned = false
    rez_pause_active = false
    party_rez_busy = false
    rez_walking = false
    regroup_walking = false
    rez_pause_since = nil
    rez_claim_until = 0
    Clear_Table(rez_first_seen)
    Clear_Table(rez_started_at)
    Clear_Table(cleanse_seen)
    Clear_Table(cleanse_cd)
    Sync_Override()
    Party_Stats_Reset()
end
-- TargetLogic.lua reads these.
-- PARTY COMMANDS WAIT FOR THE CURRENT ENEMY
-- A command another player sends in party chat (hold, reset, trust summon, "im the
-- leader", ...) is queued while a fight is on and runs once it is over. New pulls stay
-- paused meanwhile (Party_Paused), so it runs before the next enemy. Your own /p
-- commands and the UI buttons are not delayed.
local pending_party_cmds = {}
local PARTY_CMD_MAX_WAIT = 600     -- run it anyway if the "fight" never ends (stuck lock)
local PARTY_CMD_QUIET_SECONDS = 2  -- fight must stay over this long (gap between mobs)
local function Party_Fight_Active()
    return Party_In_Combat and Party_In_Combat() or false
end
local function Defer_Party_Cmd(is_self, sender, text, fn)
    if is_self or not Party_Fight_Active() then
        fn()
        return
    end
    for _, q in ipairs(pending_party_cmds) do
        if q.text == text and string.lower(q.sender) == string.lower(sender) then
            return
        end
    end
    pending_party_cmds[#pending_party_cmds + 1] = { sender = sender, text = text, fn = fn, at = os.time() }
    Say('"' .. text .. '" from ' .. sender .. ' will run after this enemy.')
end
function Party_Pending_Command_Count()
    return #pending_party_cmds
end
if not party_cmd_flusher_started then
    party_cmd_flusher_started = true
    coroutine.schedule(function()
        local quiet = 0
        while true do
            coroutine.sleep(1)
            if #pending_party_cmds == 0 then
                quiet = 0
            else
                if Party_Fight_Active() then
                    quiet = 0
                else
                    quiet = quiet + 1
                end
                local oldest = pending_party_cmds[1].at
                if quiet >= PARTY_CMD_QUIET_SECONDS or (os.time() - oldest) >= PARTY_CMD_MAX_WAIT then
                    local batch = pending_party_cmds
                    pending_party_cmds = {}
                    quiet = 0
                    for _, q in ipairs(batch) do
                        Say('Fight over. Running "' .. q.text .. '" from ' .. q.sender .. '.')
                        local ok, err = (Yield_Safe_Pcall or pcall)(q.fn)
                        if not ok then
                            Say('Command "' .. q.text .. '" failed: ' .. tostring(err))
                        end
                    end
                end
            end
        end
    end, 0)
end
function Party_Paused()
    return (party_hold or regroup_active or go_home_active or rez_pause_active
        or #pending_party_cmds > 0) and true or false
end
function Party_Hold_Combat()
    return (party_rez_busy or go_home_active) and true or false
end
-- PARTY-CHAT PHRASES
local PHRASE_HANDLERS = {}
PHRASE_HANDLERS.go_home = function(sender)
    if not Start_Engine or go_home_active then
        return
    end
    Say('Heading home (' .. sender .. ' asked).')
    coroutine.schedule(Party_Go_Home, 0)
end
PHRASE_HANDLERS.stop = function(sender)
    if not Start_Engine then
        return
    end
    Say('Stopping (' .. sender .. ').')
    if Domo_Notify_Stop then
        Domo_Notify_Stop()
    else
        windower.add_to_chat(2, '....Stopping Domo Helper....')
        if Party_Print_Stats then
            Party_Print_Stats()
        end
    end
    Start_Engine = false
    local ok_pm, PlayMode = pcall(require, 'Logic/Combat/Jobs/PlayMode')
    if ok_pm and PlayMode and PlayMode.stop then
        PlayMode.stop()
    end
    windower.ffxi.follow(0)
    windower.ffxi.run(false)
end
-- Background: Leader only changes via explicit "The leader is <Name>" or "I'm the leader"
-- (any case, with or without the apostrophe: im the leader / i'm the leader / i am the leader).
-- Applies a leader change (follower swap + lead handoff). Called straight away, or after the
-- current enemy when another player asked mid-fight.
local function Apply_Leader_Change(sender, explicit_leader, legacy_leader)
    local chosen = explicit_leader or sender
    local ok_pm, PlayMode = pcall(require, 'Logic/Combat/Jobs/PlayMode')
    if ok_pm and PlayMode and PlayMode.set_leader then
        PlayMode.set_leader(chosen)
    end
    local me = windower.ffxi.get_player()
    if not me then return end
    if string.lower(chosen) == string.lower(me.name) then
        if settings then
            settings.force_leader = true
            settings.assist = nil
        end
        windower.add_to_chat(2, '[Domo] You are now the leader.')
        return
    end
    -- Somebody else says they lead: if Domo holds the lead, hand it over. They summon the
    -- trusts from here, so Domo drops its own trust list and ends any join in progress.
    if legacy_leader and Find_Party_Member(chosen)
        and (Party_Is_Trusted(chosen)
            or (party_join_name and string.lower(party_join_name) == string.lower(chosen)))
    then
        if Is_Self_Party_Leader() then
            Say(chosen .. ' says they lead. Passing the lead; they handle the trusts.')
            windower.send_command('input /pcmd leader ' .. chosen)
        end
        tracked_trusts = {}
        trust_manual_queue = {}
        trust_resummon_last = {}
        trust_recovery_casting = nil
        trust_recovery_pending = {}
        trust_recovery_paused = false
        if party_join_active then
            party_join_run_id = party_join_run_id + 1
            Party_Join_Reset()
            Party_Join_Queue_Kick()
        end
    end
    if Semi_Auto_Active and Semi_Auto_Active() then
        return
    end
    if settings then
        settings.assist = chosen
        settings.semi_auto = false
        settings.autotarget = false
        settings.force_leader = false
    end
    windower.send_command('input /assist ' .. chosen)
    windower.add_to_chat(2, '[Domo] Leader set to ' .. chosen .. '.')
end
windower.register_event('chat message', function(message, sender, mode)
    if mode ~= 4 or not message or not sender then
        return
    end
    local text = tostring(message):match('^%s*(.-)%s*$') or ''
    local explicit_leader = text:match('^[Tt]he [Ll]eader is%s+([%a]+)')
    local words = Phrase_Words(text)
    local legacy_leader = words:find(' im the leader ', 1, true)
        or words:find(' i m the leader ', 1, true)
        or words:find(' i am the leader ', 1, true)
    if not explicit_leader and not legacy_leader then
        return
    end
    local me = windower.ffxi.get_player()
    local is_self = me and string.lower(sender) == string.lower(me.name) or false
    Defer_Party_Cmd(is_self, sender, text, function()
        Apply_Leader_Change(sender, explicit_leader, legacy_leader)
    end)
end)
PHRASE_HANDLERS.start = function(sender)
    limbus_floor_done = false
    if Is_Camp_Mode and Is_Camp_Mode() and Camp_Assign_Puller then
        Camp_Assign_Puller()
    end
    -- Start = the one group command: clear hold, reset buff timers, regroup
    -- on the leader (followers walk to leader), re-anchor origin, resume combat.
    -- Replaces the old separate reset / rebuff / regroup / resume phrases.
    Say('Group start from ' .. sender .. '.')
    -- NEVER change role or reassign leader when someone says start/stop/hold.
    -- Also capture default trusts on start ONLY if profile PreferredTrusts is empty.
    do
        local ok_tm, BatchCTrustManager = pcall(require, 'Logic/Combat/Party/BatchCTrustManager')
        local me = windower.ffxi.get_player()
        if ok_tm and BatchCTrustManager and me and me.main_job and type(job_profile) == 'table' then
            BatchCTrustManager.on_start_pressed(me.main_job, job_profile, false)
        end
    end
    party_hold = false
    regroup_active = false
    go_home_active = false
    rez_pause_active = false
    party_rez_busy = false
    rez_walking = false
    regroup_walking = false
    Sync_Override()
    -- Reset buff timers so maintenance recasts.
    if type(self_buff_last_cast) == 'table' then Clear_Table(self_buff_last_cast) end
    if type(self_ability_last_cast) == 'table' then Clear_Table(self_ability_last_cast) end
    if type(haste_last_cast) == 'table' then Clear_Table(haste_last_cast) end
    if type(debuff_last_cast) == 'table' then Clear_Table(debuff_last_cast) end
    if type(refresh_last_cast) == 'table' then Clear_Table(refresh_last_cast) end
    if type(party_buff_last_cast) == 'table' then Clear_Table(party_buff_last_cast) end
    if type(entrust_last_cast) == 'table' then Clear_Table(entrust_last_cast) end
    if type(dispel_last_cast) == 'table' then Clear_Table(dispel_last_cast) end
    if type(unattackable_until) == 'table' then Clear_Table(unattackable_until) end
    windower.ffxi.run(false)
    windower.ffxi.follow(0)
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    local leader_id = party and party.party1_leader
    local is_leader = me and leader_id and leader_id == me.id
    if is_leader or not leader_id then
        -- Leader (or solo): re-anchor here and restart the engine.
        if Set_Origin then Set_Origin() end
        local claim = (Get_Play_Mode and Get_Play_Mode() == 'leader') and true or false
        if Domo_Do_Start then
            Domo_Do_Start({ from_party = true, announce = false, claim_leader = claim })
        else
            windower.send_command('Domo start fromparty')
        end
        return
    end
    -- Follower: walk to the leader, then restart once near them.
    if Semi_Auto_Active and Semi_Auto_Active() then
        if Domo_Do_Start then
            Domo_Do_Start({ from_party = true, announce = false })
        end
        return
    end
    local leader_mob = nil
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local m = party and party[key]
        if m and m.mob and m.mob.id == leader_id then
            leader_mob = m.mob
            break
        end
    end
    if leader_mob and leader_mob.index then
        party_follow_override = true
        windower.ffxi.follow(leader_mob.index)
        coroutine.schedule(function()
            local deadline = os.clock() + 30
            while os.clock() < deadline do
                local m = windower.ffxi.get_mob_by_id(leader_id)
                local dist = m and type(m.distance) == 'number' and math.sqrt(m.distance) or 999
                if dist <= 6 then
                    break
                end
                coroutine.sleep(0.5)
            end
            windower.ffxi.follow(0)
            party_follow_override = false
            if Set_Origin then Set_Origin() end
            if Domo_Do_Start then
                Domo_Do_Start({ from_party = true, announce = false })
            else
                windower.send_command('Domo start fromparty')
            end
        end, 0)
    else
        if Domo_Do_Start then
            Domo_Do_Start({ from_party = true, announce = false })
        else
            windower.send_command('Domo start fromparty')
        end
    end
end
-- Legacy phrases map to Start so old macros still work.
PHRASE_HANDLERS.reset = function(sender)
    PHRASE_HANDLERS.start(sender)
end
PHRASE_HANDLERS.rebuff = function(sender)
    PHRASE_HANDLERS.start(sender)
end
PHRASE_HANDLERS.regroup = function(sender)
    PHRASE_HANDLERS.start(sender)
end
PHRASE_HANDLERS.resume = function(sender)
    PHRASE_HANDLERS.start(sender)
end
PHRASE_HANDLERS.hold = function(sender)
    if not Start_Engine then
        return
    end
    party_hold = true
    Say('Holding for ' .. sender .. ' — no new pulls until someone says Start.')
end
PHRASE_HANDLERS.tnl = function()
    Party_Tnl()
end
-- "trust dismiss <name>" / "trust summon <name>"
-- Also: Please summon "Name" / Please dismiss "Name" (UI non-leader asks).
-- Returns 'dismiss' or 'summon' and the name, or nil.
local function Trust_Phrase_Match(text)
    local low = text:lower()
    local please = low:match('^please%s+(summon)%s+(.+)$') or low:match('^please%s+(dismiss)%s+(.+)$')
    if please then
        -- match returns only one capture with `or`; re-parse cleanly
    end
    -- "Summon <Name> please!" / "Dismiss <Name> please!" (what a follower sends)
    do
        local kind2, name2 = text:match('^%s*([SsDd]%a+)%s+(.-)%s+[Pp][Ll][Ee][Aa][Ss][Ee][%s!%.]*$')
        kind2 = kind2 and kind2:lower()
        if (kind2 == 'summon' or kind2 == 'dismiss') and name2 and name2 ~= '' then
            return kind2, (name2:gsub('^["\']', ''):gsub('["\']$', ''))
        end
    end
    local pk, prest = low:match('^please%s+(summon)%s+(.+)$')
    if not pk then
        pk, prest = low:match('^please%s+(dismiss)%s+(.+)$')
    end
    if pk and prest then
        local arg = prest:match('^%s*(.-)%s*$') or ''
        arg = arg:gsub('^["\']', ''):gsub('["\']$', '')
        if arg ~= '' then
            return pk, arg
        end
    end
    for _, kind in ipairs({ 'dismiss', 'summon' }) do
        local p = Phrase('trust_' .. kind)
        if text:sub(1, #p + 1) == p .. ' ' then
            local arg = text:sub(#p + 2):match('^%s*(.-)%s*$')
            if arg ~= '' then
                return kind, arg
            end
        end
    end
    return nil
end
-- "inv <name>": trusted player vouches for someone. Every Domo adds them to
-- the trusted list; only the party leader runs the full join/invite flow.
local function Inv_Phrase_Match(text)
    local p = Phrase('inv')
    if text:sub(1, #p + 1) == p .. ' ' then
        local arg = text:sub(#p + 2):match('^%s*(.-)%s*$')
        if arg ~= '' then
            return arg
        end
    end
    return nil
end
local function Run_Inv_Command(name, sender)
    if not Start_Engine then
        return
    end
    if type(name) ~= 'string' or name == '' then
        return
    end
  -- Strip accidental quotes.
    name = name:gsub('^["\'](.*)["\']$', '%1')
    name = name:match('^%s*(.-)%s*$') or name
    local added = Party_Add_Trusted_Player(name)
    if added then
        Say('Added ' .. name .. ' to the trusted list (' .. sender .. ').')
    else
        Say(name .. ' is already trusted (' .. sender .. ').')
    end
    -- Only the leader (or a solo character) runs the invite/join routine so
    -- the whole party does not spam /pcmd add.
    if Is_Self_Party_Leader() then
        Party_Join_Begin(name)
    else
        Say('Leader will handle the invite for ' .. name .. '.')
    end
end
-- Dismiss puts every Domo on hold (like "hold"); the party leader then does
-- the dismissing/summoning (TrustLogic.lua). Say "resume" afterwards.
local function Run_Trust_Command(kind, arg, sender)
    -- Trust UI must work even if Domo is not currently hunting.
    if kind == 'dismiss' then
        party_hold = true
        Say('Holding for trust change (' .. tostring(sender) .. '). Say resume when ready.')
        if Trust_Dismiss then
            Trust_Dismiss(arg)
        else
            Say('Trust dismiss is not loaded.')
        end
    else
        if Trust_Is_Leader and not Trust_Is_Leader() then
            return          -- only the leader acts on a summon request
        end
        if Trust_Summon then
            Trust_Summon(arg)
        else
            Say('Trust summon is not loaded.')
        end
    end
end
windower.register_event('chat message', function(message, sender, mode, gm)
    if mode ~= 4 or not message or not sender then
        return
    end
    local me = windower.ffxi.get_player()
    if not me then
        return
    end
    -- Our own party chat counts for the phrases (so /p hold works on the
    -- character you typed it on) but never as someone else's "rezzing".
    local is_self = string.lower(sender) == string.lower(me.name)
    local text = Normalize(message)
    if text == Phrase('rezzing') then
        if not is_self then
            rez_claim_until = os.clock() + 25
        end
        return
    end
    local inv_name = Inv_Phrase_Match(text)
    if inv_name then
        if not is_self and not Party_Is_Trusted(sender) then
            Say('Ignored "' .. text .. '" from ' .. sender .. ' (not trusted).')
            return
        end
        Defer_Party_Cmd(is_self, sender, text, function() Run_Inv_Command(inv_name, sender) end)
        return
    end
    local trust_kind, trust_arg = Trust_Phrase_Match(text)
    if trust_kind then
        if not is_self and not Party_Is_Trusted(sender) then
            Say('Ignored "' .. text .. '" from ' .. sender .. ' (not trusted).')
            return
        end
        Defer_Party_Cmd(is_self, sender, text, function() Run_Trust_Command(trust_kind, trust_arg, sender) end)
        return
    end
    -- Group Puller announcements synchronize the selected puller across clients.
    do
        local puller_name = text:match('^([%a]+) is puller%.?$')
        local cleared_name = text:match('^([%a]+) is no longer puller%.?$')
        if puller_name or cleared_name then
            if not is_self and not Party_Is_Trusted(sender) then
                Say('Ignored puller assignment from ' .. sender .. ' (not trusted).')
                return
            end
            Defer_Party_Cmd(is_self, sender, text, function()
                local name = puller_name or cleared_name
                name = name:sub(1, 1):upper() .. name:sub(2):lower()
                if puller_name then
                    camp_puller_name = name
                elseif camp_puller_name and camp_puller_name:lower() == name:lower() then
                    camp_puller_name = nil
                end
            end)
            return
        end
    end
    -- Explicit assignment: set <PlayerName> <leader|follower|dps|nuke|buff|puller|healer>.
    -- Leader/Follower are operating Modes; the remaining values are Group Roles.
    do
        local target_p, target_r = text:match('^set%s+([%a]+)%s+([%a]+)$')
        if target_p and target_r then
            local valid = {
                leader = true, follower = true,
                dps = true, nuke = true, buff = true, puller = true, healer = true,
            }
            if valid[target_r] then
                if not is_self and not Party_Is_Trusted(sender) then
                    Say('Ignored "' .. text .. '" from ' .. sender .. ' (not trusted).')
                    return
                end
                Defer_Party_Cmd(is_self, sender, text, function()
                    local clean_p = target_p:sub(1, 1):upper() .. target_p:sub(2):lower()
                    local ok_pm, PlayMode = pcall(require, 'Logic/Combat/Jobs/PlayMode')
                    local me = windower.ffxi.get_player()
                    local is_me = me and string.lower(clean_p) == string.lower(me.name)
                    if is_me and (target_r == 'leader' or target_r == 'follower') then
                        settings.semi_auto = false
                        settings.role_set_by_user = true
                        settings.default_role = target_r
                        settings.force_leader = (target_r == 'leader')
                        if target_r == 'leader' then
                            settings.assist = ''
                            settings.autotarget = true
                        else
                            settings.autotarget = false
                        end
                        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
                        Say('Mode set to ' .. target_r .. '.')
                    elseif is_me then
                        local previous_group_role = ok_pm and PlayMode and PlayMode.get_role and PlayMode.get_role() or 'dps'
                        if ok_pm and PlayMode and PlayMode.set_role
                            and (not PlayMode.is_role_available or PlayMode.is_role_available(target_r))
                            and PlayMode.set_role(target_r, true) then
                            settings.group_role = target_r
                            settings.party_role = target_r
                            if target_r == 'puller' then
                                if Camp_Assign_Puller then Camp_Assign_Puller(me.name) else camp_puller_name = me.name end
                            elseif previous_group_role == 'puller' and camp_puller_name == me.name then
                                camp_puller_name = nil
                                if Party_Say then Party_Say(me.name .. ' is no longer puller.') end
                            end
                            if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
                            Say('Group Role set to ' .. target_r .. '.')
                        end
                    end
                    if target_r == 'leader' and not is_me then
                        if ok_pm and PlayMode and PlayMode.set_leader then PlayMode.set_leader(clean_p) end
                        if settings then settings.assist = clean_p; settings.force_leader = false end
                        Say('Leader set to ' .. clean_p .. '.')
                    end
                end)
                return
            end
        end
    end
    -- Party command: "Trust Check" (leader finishes fight, checks real players, fills missing roles)
    if text == 'trust check' then
        if not is_self and not Party_Is_Trusted(sender) then
            Say('Ignored "Trust Check" from ' .. sender .. ' (not trusted).')
            return
        end
        local ok_tm, BatchCTrustManager = pcall(require, 'Logic/Combat/Party/BatchCTrustManager')
        if ok_tm and BatchCTrustManager and BatchCTrustManager.request_trust_check then
            BatchCTrustManager.request_trust_check()
            Say('Trust Check queued (will run once out of combat).')
        end
        return
    end
    -- Follower-initiated Level Sync: party chat "sync <name>" or "sync off".
    do
        local sync_off = text:match('^sync%s+off$')
        local sync_name = text:match('^sync%s+(.+)$')
        if sync_off or sync_name then
            if not is_self and not Party_Is_Trusted(sender) then
                Say('Ignored "' .. text .. '" from ' .. sender .. ' (not trusted).')
                return
            end
            Defer_Party_Cmd(is_self, sender, text, function()
                if sync_off then
                    if Is_Self_Party_Leader and Is_Self_Party_Leader() then
                        Clear_Level_Sync()
                    else
                        Say('Only the party leader can turn Level Sync off.')
                    end
                    return
                end
                if Level_Sync_With_Trust_Recovery then
                    Level_Sync_With_Trust_Recovery(sync_name, sender)
                elseif Is_Self_Party_Leader and Is_Self_Party_Leader() then
                    Set_Level_Sync(sync_name)
                else
                    windower.send_command('input /p sync ' .. sync_name)
                end
            end)
            return
        end
    end
    for name, handler in pairs(PHRASE_HANDLERS) do
        if text == Phrase(name) then
            if not is_self and not Party_Is_Trusted(sender) then
                Say('Ignored "' .. text .. '" from ' .. sender .. ' (not trusted).')
                return
            end
            if name == 'tnl' then
                handler(sender)    -- exp report is harmless: runs any time, even mid-fight
            else
                Defer_Party_Cmd(is_self, sender, text, function() handler(sender) end)
            end
            return
        end
    end
end)
-- COMMAND DISPATCH
-- Called by Domo.lua's //domo handler before its own commands. Return true
-- when the command was handled here. Add new //domo commands below, and new
-- party-chat phrases as PHRASE_HANDLERS.<name> (+ DEFAULT_PHRASES entry).
-- //domo reset: put this character's Domo back to a clean idle state. Clears the flags that
-- make every helper think "busy" (isBusy, casting, pending cast), leftover join runs and queued
-- party commands, trust recovery leftovers and chest locks. It does not touch Hold/Start.
function Domo_Reset_State()
    local before = string.format('isBusy=%s casting=%s pending_cast=%s join=%s queued_cmds=%d gate_idle=%s',
        tostring(isBusy), tostring(isCasting), tostring(pending_cast ~= nil), tostring(party_join_active and true or false),
        #pending_party_cmds, tostring(Follower_Idle and Follower_Idle() or false))
    isBusy = 0
    isCasting = false
    pending_cast = nil
    cast_stuck_since = nil
    pending_party_cmds = {}
    if party_join_active then
        party_join_run_id = party_join_run_id + 1
        Party_Join_Reset()
        Party_Join_Queue_Kick()
    end
    trust_recovery_casting = nil
    trust_recovery_pending = {}
    trust_recovery_paused = false
    if type(CU) == 'table' and type(CU.commands) == 'table' and CU.commands.chest then
        pcall(CU.commands.chest, {}, 'forget')
    end
    if Follower_Gate_Refresh then
        Follower_Gate_Refresh()
    end
    Say('Reset to idle. Was: ' .. before)
end
-- //domo why: lists everything that can keep Domo from starting a fight right now.
function Domo_Why()
    local p = windower.ffxi.get_player()
    local t = windower.ffxi.get_mob_by_target('t')
    local prof = active_profile
    Say(string.format('Engine %s | job %s | auto_engage %s | status %s | target %s (%s%%)',
        Start_Engine and 'RUNNING' or 'STOPPED', tostring(p and p.main_job),
        tostring(prof and prof.auto_engage), tostring(p and p.status),
        tostring(t and t.name), tostring(t and t.hpp)))
    local holds = {}
    if party_hold then holds[#holds + 1] = 'Hold (someone said hold, or Stop/Resume was not sent)' end
    if regroup_active then holds[#holds + 1] = 'regroup' end
    if go_home_active then holds[#holds + 1] = 'go home' end
    if rez_pause_active then holds[#holds + 1] = 'waiting on a raise' end
    if #pending_party_cmds > 0 then
        holds[#holds + 1] = #pending_party_cmds .. ' party command(s) queued until the fight ends'
    end
    if trust_recovery_paused then holds[#holds + 1] = 'trust recovery' end
    if party_join_active then holds[#holds + 1] = 'party join in progress' end
    if Weakness_Pause_Active and Weakness_Pause_Active() then holds[#holds + 1] = 'weakness' end
    if Danger_Hold_Active and Danger_Hold_Active() then holds[#holds + 1] = 'danger hold' end
    if Follower_Idle and Follower_Idle() then holds[#holds + 1] = 'follower waiting for its leader to start' end
    Say('Pulls held by: ' .. (#holds > 0 and table.concat(holds, ', ') or 'nothing'))
    Say(string.format('Busy: isBusy=%s casting=%s pending_cast=%s | locked_target=%s | Targeting_Paused=%s',
        tostring(isBusy), tostring(isCasting), tostring(pending_cast ~= nil), tostring(combat_locked_target_id),
        tostring(Targeting_Paused and Targeting_Paused())))
    if #holds > 0 or (isBusy or 0) > 0 or isCasting or pending_cast then
        Say('Try //domo reset to clear stuck flags.')
    end
end
function Party_Command(command, args, raw_args)
    if command == 'reset' then
        Domo_Reset_State()
        return true
    end
    if command == 'why' then
        Domo_Why()
        return true
    end
    if command == 'healer' then
        if Healer_Command then Healer_Command(args) else Say('Healer is not loaded.') end
        return true
    end
    if command == 'trash' or command == 'sell' or command == 'trade' or command == 'cleanup'
        or command == 'mimic' or command == 'chest' then
        if Cleanup_Command then
            local a = {}
            for i = 2, #(raw_args or {}) do
                a[#a + 1] = raw_args[i]
            end
            Cleanup_Command(command, a)
            return true
        end
    end
    if command == 'join' then
        if args[2] == 'cancel' then
            Party_Join_Cancel()
        elseif not raw_args[2] then
            print('//domo join <name>  |  //domo join cancel')
        else
            Party_Join_Begin(raw_args[2])
        end
        return true
    end
    -- Trusted vouch: add to trusted list + run join (same as party chat "inv <name>").
    if command == 'inv' then
        if not raw_args[2] or raw_args[2] == '' then
            print('//domo inv <name>')
            return true
        end
        local name = table.concat(raw_args, ' ', 2)
        Run_Inv_Command(name, 'console')
        return true
    end
    -- //domo joinmode [list | all]: who may join with the phrase.
    if command == 'joinmode' then
        local want = raw_args[2] and string.lower(raw_args[2])
        if want == 'all' then
            Join_Toggle_Mode(true)
        elseif want == 'list' then
            Join_Toggle_Mode(false)
        else
            Join_Toggle_Mode()
        end
        return true
    end
    -- Show or set the private join phrase (stored in data/trusted_players.txt).
    if command == 'phrase' or command == 'setphrase' then
        if command == 'phrase' and not raw_args[2] then
            Say('Current phrase: "' .. Get_Join_Phrase() .. '"')
            Say('To change it, type: //domo setphrase New Phrase')
            return true
        end
        -- Everything after the command becomes the new phrase.
        local new_phrase = table.concat(raw_args, ' ', 2)
        new_phrase = (new_phrase or ''):match('^%s*(.-)%s*$') or ''
      -- Strip optional surrounding quotes.
        new_phrase = new_phrase:gsub('^["\'](.*)["\']$', '%1')
        new_phrase = new_phrase:match('^%s*(.-)%s*$') or ''
        if new_phrase == '' then
            Say('Current phrase: "' .. Get_Join_Phrase() .. '"')
            Say('To change it, type: //domo setphrase New Phrase')
            return true
        end
        if Save_Trusted(Trusted_Names(), new_phrase) then
            Say('Join phrase set to: "' .. Get_Join_Phrase() .. '"')
        end
        return true
    end
    if command == 'sync' then
        if args[2] == 'off' then
            Clear_Level_Sync()
        elseif not raw_args[2] then
            print('//domo sync <name>  |  //domo sync off')
            print('  Uses trust recovery: dismiss -> sync -> resummon configured trusts.')
        else
            local target = table.concat(raw_args, ' ', 2)
            if Level_Sync_With_Trust_Recovery then
                Level_Sync_With_Trust_Recovery(target, nil)
            else
                Set_Level_Sync(target)
            end
        end
        return true
    end
    if command == 'trust' or command == 'trusted' then
        local sub = args[2] and string.lower(args[2]) or 'list'
        local list = Trusted_Names()
        if sub == 'all' then
            -- Anyone who knows the private phrase may request an invite.
            -- This does not grant strangers party-chat command permissions.
            Join_Toggle_Mode(true)
            Say('Join mode set to ALL PLAYERS. Anyone who knows the phrase may request an invite.')
            return true
        elseif sub == 'listmode' or sub == 'trustedmode' then
            Join_Toggle_Mode(false)
            return true
        elseif sub == 'add' or sub == 'remove' then
            local name = table.concat(raw_args or {}, ' ', 3)
            name = (name or ''):match('^%s*(.-)%s*$') or ''
            name = name:gsub('^(["\'])(.-)%1$', '%2')
            if name == '' then
                print('//domo trusted ' .. sub .. ' <name>')
                return true
            end
            local want = string.lower(name)
            local out = {}
            local found = false
            for _, existing in ipairs(list) do
                if string.lower(existing) == want then
                    found = true
                    if sub == 'add' then
                        out[#out + 1] = existing
                    end
                else
                    out[#out + 1] = existing
                end
            end
            if sub == 'add' and not found then
                out[#out + 1] = name
            end
            if sub == 'add' and found then
                Say(name .. ' is already on the trusted list.')
            elseif sub == 'remove' and not found then
                Say(name .. ' is not on the trusted list.')
            elseif Save_Trusted(out) then
                if sub == 'add' then
                    Say('Added ' .. name .. ' to the trusted list.')
                else
                    Say('Removed ' .. name .. ' from the trusted list.')
                end
            end
            return true
        elseif sub == 'clear' then
            if Save_Trusted({}) then
                Say('Trusted list cleared. An empty list permits everyone to use party commands.')
            end
            return true
        elseif sub ~= 'list' then
            print('//domo trusted add <name> | remove <name> | list | clear | all')
            print('//domo trust all        (same as //domo joinmode all)')
            print('//domo joinmode list    (return to trusted-list join mode)')
            return true
        end
        if #list == 0 then
            Say('Trusted players: everyone (list is empty).')
        else
            Say('Trusted players: ' .. table.concat(list, ', '))
        end
        Say('Phrase join mode: ' .. (Join_All_On() and 'ALL PLAYERS' or 'trusted list'))
        return true
    end
    if command == 'set' then
        local target_p = raw_args[2]
        local target_r = args[3] and string.lower(args[3])
        local valid = { leader = true, follower = true, dps = true, nuke = true, buff = true, puller = true, healer = true }
        if not target_p or not target_r or not valid[target_r] then
            print('//domo set <PlayerName> leader|follower|dps|nuke|buff|puller|healer')
            return true
        end
        local clean_p = target_p:sub(1, 1):upper() .. target_p:sub(2):lower()
        if target_r == 'leader' then
            Party_Say('The leader is ' .. clean_p)
        else
            Party_Say('set ' .. clean_p .. ' ' .. target_r)
        end
        return true
    end
    if command == 'tnl' then
        Party_Tnl()
        return true
    end
    -- Add a trust name to the known list (Party Trusts tab / data/known_trusts.txt).
    if command == 'addtrust' then
        local name = table.concat(raw_args, ' ', 2)
        name = (name or ''):gsub('^["\'](.*)["\']$', '%1'):match('^%s*(.-)%s*$') or ''
        if name == '' then
            print('//domo addtrust "Name"')
            return true
        end
        if Remember_Trust_Name and Remember_Trust_Name(name) then
            Say('Added trust "' .. name .. '" to the known list.')
        else
            Say('"' .. name .. '" is already on the known trust list (or invalid).')
        end
        return true
    end
    -- Shows which Go Home items are available and usable, without using one.
    if command == 'warpcheck' then
        Warp_Report()
        return true
    end
    -- Shows whether this follower's leader has started (FollowerGate.lua).
    if command == 'leaderstate' then
        Follower_Gate_Report()
        return true
    end
    if command == 'party' then
        local phrase = Normalize(table.concat(raw_args, ' ', 2))
        local inv_name = Inv_Phrase_Match(phrase)
        if inv_name then
            Run_Inv_Command(inv_name, 'console')
            return true
        end
        local trust_kind, trust_arg = Trust_Phrase_Match(phrase)
        if trust_kind then
            Run_Trust_Command(trust_kind, trust_arg, 'console')
            return true
        end
        for name, handler in pairs(PHRASE_HANDLERS) do
            if phrase == Phrase(name) or phrase == (name:gsub('_', ' ')) then
                handler('console')
                return true
            end
        end
        print('//domo party <reset|go home|stop|start|hold|resume|regroup|rebuff|tnl|inv <name>|trust dismiss <name>|trust summon <name>>')
        return true
    end
    return false
end
-- Lines for //domo help.
function Party_Command_Help()
    print('//domo trash add|remove|list|drop [name]')
    print('//domo sell add|remove|list|queue [name]')
    print('//domo trade                 (Moogle crystals / Shami seals)')
    print('//domo trade add <item>      (queue item, e.g. weapon)')
    print('//domo trade all <item>      (queue all stacks + go if targeted)')
    print('//domo trade go              (combined queue → <t> until mats gone)')
    print('//domo trade list|clear|remove <item>')
    print('//domo cleanup (queue sell + drop trash + open chest)')
    print('//domo join <name>   (same as them telling you the phrase)')
    print('//domo join cancel')
    print('//domo inv <name>    (trust + invite; party chat: inv <name>)')
    print('//domo phrase                 (show the current join phrase)')
    print('//domo setphrase <words>      (set + save the private join phrase)')
    print('//domo sync <name>   (level sync to that party member)')
    print('//domo sync off')
    print('//domo trusted add <name> | remove <name> | list | clear')
    print('//domo trust all          (anyone with the phrase may request an invite)')
    print('//domo joinmode list      (restrict phrase invites to trusted players)')
    print('  Trusted list controls party-command access; an empty list permits everyone.')
    print('//domo tnl   (session time, kills, EXP, EXP to next level)')
    print('//domo warpcheck   (which Go Home warp items you have and can use right now)')
    print('//domo leaderstate   (followers: has the leader started yet, and is this character idle?)')
    print('//domo party <phrase>   (run a party command locally)')
    print('Party chat: reset | go home | stop | start | hold | resume | regroup | rebuff | tnl')
    print('Party chat: trust dismiss <name> (holds everyone) | trust summon <name>')
    print('Party chat: inv <name>   (trusted player vouches; adds to trusted list + invite)')
end
-- LIMBUS (Apollyon / Temenos) unit summary → auto hold
-- Scans chat after kills for "Acquired/Remaining/Total ... Units".
-- When remaining is 0 or acquired >= total, party hold + "Next floor! <call16>".
limbus_floor_done = limbus_floor_done or false
local function Limbus_Parse_Units(text)
    if not text then return false end
    local lower = text:lower()
    local zone_hit = lower:find('temenos', 1, true) or lower:find('apollyon', 1, true)
        or lower:find('limbus', 1, true)
    local unit_hit = lower:find('unit', 1, true)
    if not unit_hit then
        return false
    end
    -- Prefer zone-tagged lines; still accept bare "Remaining Units: 0" in limbus zones.
    local a, b = text:match('(%d+)%s*/%s*(%d+)')
    if a and b then
        a, b = tonumber(a), tonumber(b)
        if b and b > 0 and a >= b then
            return true
        end
    end
    local rem = text:match('[Rr]emaining[^%d]*([%d,]+)')
    if rem then
        rem = rem:gsub(',', '')
        if tonumber(rem) == 0 then
            return true
        end
    end
    -- "Acquired ... Units: N" with total in same line
    local acq = text:match('[Aa]cquired[^%d]*([%d,]+)')
    local tot = text:match('[Tt]otal[^%d]*([%d,]+)')
    if acq and tot then
        acq, tot = tonumber((acq:gsub(',', ''))), tonumber((tot:gsub(',', '')))
        if acq and tot and tot > 0 and acq >= tot then
            return true
        end
    end
    if zone_hit and lower:find('objective complete', 1, true) then
        return true
    end
    return false
end
windower.register_event('incoming text', function(original)
    if not original or limbus_floor_done then
        return
    end
    if not (Is_Camp_Mode and Is_Camp_Mode()) then
        -- Still allow limbus zones without camp flag if text matches hard.
    end
    if Limbus_Parse_Units(original) then
        limbus_floor_done = true
        party_hold = true
        if Party_Say then
            Party_Say('hold')
            Party_Say('Next floor! <call16>')
        end
        windower.add_to_chat(2, '[Domo] Limbus objective complete — party hold. Start again on the next floor.')
    end
end)
-- Clear floor-done on zone change so next floor can run.
windower.register_event('zone change', function()
    limbus_floor_done = false
end)
-- ============================================================================
-- DROP-IN BLOCK FOR: Domo/Logic/Combat/Party/PartyCommands.lua
-- Purpose:
--   1. Prevents start/stop/hold from changing role or reassigning leader.
--   2. Handles "set <PlayerName> leader|follower|dps|nuke|buff|puller|healer" in chat & cmd.
--   3. Handles "The leader is <PlayerName>" in party chat.
--   4. Provides PartyCommands.set_leader_to_target() for the UI button.
-- ============================================================================
local PlayMode = require('Logic/Combat/Jobs/PlayMode')
local function normalize_player(name)
    if not name or name == '' then return nil end
    return name:sub(1, 1):upper() .. name:sub(2):lower()
end
-- Handles: set <PlayerName> leader|follower|dps|nuke|buff|puller|healer
function Set_Leader_To_Target()
    local target = windower.ffxi.get_mob_by_target('t')
    if not target or not target.name or target.is_npc then
        Say('Target a valid player character first.')
        return false
    end
    local clean = target.name:sub(1, 1):upper() .. target.name:sub(2):lower()
    local ok_pm, PlayMode = pcall(require, 'Logic/Combat/Jobs/PlayMode')
    if ok_pm and PlayMode and PlayMode.set_leader then
        PlayMode.set_leader(clean)
    end
    Party_Say('The leader is ' .. clean)
    Say('Leader set to ' .. clean .. '.')
    return true
end
