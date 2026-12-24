-- TRUSTLOGIC
-- Party management: trust tracking/resummon, party member info (job, level,
-- master level), level sync, and the "someone wants to join" flow.
tracked_trusts = tracked_trusts or {}
trust_resummon_last = trust_resummon_last or {}
trust_recovery_paused = trust_recovery_paused or false
trust_recovery_pending = trust_recovery_pending or {}
trust_recovery_casting = trust_recovery_casting or nil
-- Party-join state. party_join_active is read by TargetLogic.lua's
-- Targeting_Paused(); party_join_resummon_ok lets Trust_Tick resummon.
party_join_active = party_join_active or false
party_join_resummon_ok = party_join_resummon_ok or false
local TRUST_PARTY_KEYS = {'p0', 'p1', 'p2', 'p3', 'p4', 'p5'}
local TRUST_CAST_TIMEOUT = 10
-- os.clock() measures process CPU time, not elapsed wall time. Trust casts
-- can sit idle while waiting for a server response, so use os.time() for
-- the trust-specific pending-cast watchdog.
local function Trust_Pending_Cast_Expired(cast)
    if not cast then return false end
    if cast.trust_sent_at then
        return os.difftime(os.time(), cast.trust_sent_at) > TRUST_CAST_TIMEOUT
    end
    -- Backward compatibility for pending casts created by older code.
    return cast.sent_at and (os.clock() - cast.sent_at > TRUST_CAST_TIMEOUT) or false
end
local TRUST_RETRY_INTERVAL = 3
local MAX_PARTY_SIZE = 6
-- Declared up here so the level-sync code below can call it; it is assigned
-- further down (a plain `local function` down there would not be visible here
-- and the call would hit a nil global).
local Trust_Say
-- Trusts asked for through Trust_Summon (Trusts tab, party chat, //domo trust).
-- Cast by Trust_Manual_Tick even while Domo is stopped. Entries leave the queue
-- when the trust shows up in the party, or after TRUST_QUEUE_TTL seconds.
-- [lowercase name] = { name = <party name>, at = os.clock() }
trust_manual_queue = trust_manual_queue or {}
local TRUST_QUEUE_TTL = 90
-- PARTY MEMBER INFO
-- windower.ffxi.get_party() does not report other members' jobs or levels,
-- so they are read from packet 0x0DD (party member update). Our own master
-- level comes from 0x061 (character stats).
party_member_info = party_member_info or {}   -- [mob id] = {job, level, master_level}
-- The same data by lowercase name. A member who has just zoned has no entity
-- (m.mob is nil) so the id lookup fails, but the party packet always carries
-- the name. Master Level therefore never depends on being able to target them.
party_member_info_by_name = party_member_info_by_name or {}
my_master_level = my_master_level or nil
local job_abbr_by_name = nil
local function Job_Abbr(job_name)
    if not job_name then
        return nil
    end
    if not job_abbr_by_name then
        job_abbr_by_name = {}
        for _, j in pairs(res.jobs) do
            if j.name and j.ens then
                job_abbr_by_name[j.name] = j.ens
            end
        end
    end
    return job_abbr_by_name[job_name]
end
if not party_info_installed then
    party_info_installed = true
    windower.register_event('incoming chunk', function(id, data)
        if id ~= 0x0DD and id ~= 0x061 then
            return
        end
        local ok, p = pcall(packets.parse, 'incoming', data)
        if not ok or not p then
            return
        end
        if id == 0x0DD then
            if not p.ID then
                return
            end
            local abbr = Job_Abbr(p['Main job'])
            local entry = {
                job = (abbr and abbr ~= 'NON') and abbr or nil,
                level = p['Main job level'],
                master_level = p['Master Level'] or 0,
            }
            party_member_info[p.ID] = entry
            if type(p.Name) == 'string' and p.Name ~= '' then
                party_member_info_by_name[string.lower((p.Name:gsub('%z.*', '')))] = entry
            end
        else
            my_master_level = p['Master Level'] or 0
        end
    end)
end
-- Job / level / master level of a get_party() entry from the party packets,
-- by entity id first, then by name. nil until the game has sent it.
function Get_Party_Member_Info(m)
    if not m then
        return nil
    end
    local id = m.mob and m.mob.id
    local info = id and party_member_info[id]
    if info then
        return info
    end
    if type(m.name) == 'string' then
        return party_member_info_by_name[string.lower(m.name)]
    end
    return nil
end
-- Main job ('WHM') of a get_party() entry, or nil if not known yet.
function Get_Party_Member_Job(m)
    if not m then
        return nil
    end
    local direct = m.main_job or m.job or (m.mob and m.mob.main_job)
    if direct then
        return direct
    end
    local id = m.mob and m.mob.id
    local me = windower.ffxi.get_player()
    if me and ((id and me.id == id) or (m.name and string.lower(m.name) == string.lower(me.name))) then
        return me.main_job
    end
    local info = Get_Party_Member_Info(m)
    return info and info.job or nil
end
-- KNOWN TRUST LIST (persisted)
-- ONLY trusts Domo has seen summoned while running. No preset catalogue.
-- Stored in data/known_trusts.txt, one name per line.
local KNOWN_TRUSTS_FILE = windower.addon_path .. 'data/known_trusts.txt'
known_trusts = known_trusts or {}

local function Load_Known_Trusts()
    local set, list = {}, {}
    local function add(name)
        if type(name) ~= 'string' or name == '' then return end
        local key = string.lower(name)
        if not set[key] then
            set[key] = true
            list[#list + 1] = name
        end
    end
    local f = io.open(KNOWN_TRUSTS_FILE, 'r')
    if f then
        for line in f:lines() do
            local name = line:match('^%s*(.-)%s*$')
            if name and name ~= '' and not name:match('^#') then
                add(name)
            end
        end
        f:close()
    end
    table.sort(list, function(a, b) return string.lower(a) < string.lower(b) end)
    known_trusts = list
    return list
end

local function Save_Known_Trusts()
    pcall(function()
        windower.create_dir(windower.addon_path .. 'data')
    end)
    local f = io.open(KNOWN_TRUSTS_FILE, 'w')
    if not f then return false end
    for _, n in ipairs(known_trusts or {}) do
        f:write(n .. '\n')
    end
    f:close()
    return true
end

function Remember_Trust_Name(name)
    if type(name) ~= 'string' or name == '' then return false end
    local key = string.lower(name)
    for _, n in ipairs(known_trusts or {}) do
        if string.lower(n) == key then return false end
    end
    known_trusts = known_trusts or {}
    known_trusts[#known_trusts + 1] = name
    table.sort(known_trusts, function(a, b) return string.lower(a) < string.lower(b) end)
    Save_Known_Trusts()
    return true
end

function Get_Known_Trusts()
    if not known_trusts or #known_trusts == 0 then
        Load_Known_Trusts()
    end
    return known_trusts
end

function Trust_Spell_Known(spell)
    if not spell or not spell.id then return false end
    local known = windower.ffxi.get_spells()
    return known and known[spell.id] and true or false
end

-- Load once at file load.
Load_Known_Trusts()

-- TRUST RECORDER
function Snapshot_Trusts()
    tracked_trusts = {}
    trust_recovery_pending = {}
    trust_recovery_casting = nil
    trust_recovery_paused = false
    -- Keep trusts that were asked for but are not out yet (//domo start used
    -- to wipe them, so a summon queued before Start vanished).
    local function Keep_Queued()
        for _, e in pairs(trust_manual_queue) do
            local have = false
            for _, n in ipairs(tracked_trusts) do
                if string.lower(n) == string.lower(e.name) then
                    have = true
                    break
                end
            end
            if not have then
                tracked_trusts[#tracked_trusts + 1] = e.name
            end
        end
    end
    local party = windower.ffxi.get_party()
    if not party then
        Keep_Queued()
        return
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local member = party[key]
        if member
            and member.name
            and member.mob
            and member.mob.is_npc
        then
            tracked_trusts[#tracked_trusts + 1] = member.name
            Remember_Trust_Name(member.name)
        end
    end
    Keep_Queued()
    if #tracked_trusts > 0 then
        windower.add_to_chat(
            2,
            '[Domo] Tracking trusts for resummon: ' ..
            table.concat(tracked_trusts, ', ')
        )
    end
end
function Get_Living_Trusts()
    local party = windower.ffxi.get_party()
    local living = {}
    if not party then
        return living
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local member = party[key]
        if member
            and member.name
            and member.hp
            and member.hp > 0
        then
            living[member.name] = true
        end
    end
    return living
end
-- The trust SPELL for a party-list name. Most trusts share the name, but
-- the UC ones don't ("Yoran-Oran" in the party, "Yoran-Oran (UC)" as the
-- spell), so fall back to the spell's party_name field.
local function Trust_Spell(party_name)
    local spell = res.spells:with('name', party_name)
    if spell and spell.type == 'Trust' then
        return spell
    end
    spell = res.spells:with('party_name', party_name)
    if spell and spell.type == 'Trust' then
        return spell
    end
    return nil
end
-- In-game recast timer for a trust spell, in seconds (0 = ready, nil = unknown).
-- Same source TrustSupport uses: windower.ffxi.get_spell_recasts(), keyed by the
-- spell's recast_id (falling back to its id) and counted in 1/60 s.
function Trust_Recast_Left(spell)
    if not spell then return nil end
    local recasts = windower.ffxi.get_spell_recasts()
    if not recasts then return nil end
    local v = recasts[tonumber(spell.recast_id) or spell.id]
    if v == nil then v = recasts[spell.id] end
    if v == nil then return nil end
    return math.max(0, tonumber(v) or 0) / 60
end
-- Longest remaining in-game recast among the named trusts (party names), in seconds.
function Trust_Max_Recast_Left(names)
    local longest = 0
    for _, name in ipairs(names or {}) do
        local spell = Trust_Spell(name)
        local left = spell and Trust_Recast_Left(spell) or 0
        if left and left > longest then longest = left end
    end
    return longest
end
-- DEATH / RECOVERY STATE
local function Update_Trust_Recovery(living)
    local missing = {}
    for _, name in ipairs(tracked_trusts) do
        if not living[name] then
            missing[#missing + 1] = name
        end
    end
    trust_recovery_pending = {}
    for _, name in ipairs(missing) do
        trust_recovery_pending[name] = true
    end
    trust_recovery_paused = (#missing > 0)
    return missing
end
-- True while you, your target lock, or anyone in the party (trusts included) is fighting.
-- Trust summons and dismissals wait until this is false.
function Party_In_Combat()
    local p = windower.ffxi.get_player()
    if p and p.status == 1 then
        return true
    end
    if combat_locked_target_id then
        return true
    end
    local party = windower.ffxi.get_party()
    if party then
        for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = party[key]
            if m and m.mob and m.mob.status == 1 then
                return true
            end
        end
    end
    return false
end

function Trust_Tick()
    -- Mid party-join the roster is being rebuilt; nothing is resummoned
    -- until the new player is in, synced, and the roster is final.
    if party_join_active and not party_join_resummon_ok then
        return
    end
    if #tracked_trusts == 0 then
        trust_recovery_paused = false
        return
    end
    local now = os.clock()
    if pending_cast and Trust_Pending_Cast_Expired(pending_cast) then
        pending_cast = nil
        trust_recovery_casting = nil
        if not isCasting then
            windower.add_to_chat(207, '[Domo] Cleared a stale trust-cast lock.')
        end
    end
    local living = Get_Living_Trusts()
    local missing = Update_Trust_Recovery(living)
    if #missing == 0 then
        trust_recovery_casting = nil
        return
    end
    -- A trust died: finish the fight first. Once it is over the party holds (the
    -- recovery pause above) and the dead trust is resummoned, then fighting resumes.
    if Party_In_Combat() then
        return
    end
    if isBusy > 0 or isCasting or pending_cast then
        return
    end
    if trust_recovery_casting
        and now - trust_recovery_casting.sent_at < TRUST_RETRY_INTERVAL
    then
        return
    end
    trust_recovery_casting = nil
    for _, name in ipairs(missing) do
        local last_attempt = trust_resummon_last[name] or 0
        if now - last_attempt >= TRUST_RETRY_INTERVAL then
            local spell = Trust_Spell(name)
            if spell and Cast_Spell_On(spell.en, '<me>') then
                trust_resummon_last[name] = now
                trust_recovery_casting = { name = name, spell_id = spell.id,sent_at = now, }
                pending_cast = {store = trust_resummon_last,key = name, spell_id = spell.id, sent_at = now, trust_sent_at = os.time(),}
                windower.add_to_chat(2,'[Domo] Resummoning trust: ' .. name)
                return
            end
        end
    end
end
function Trust_Monitor()
    while Start_Engine do
        -- FOLLOWER SAFETY: no trust work until the leader has started.
        if not (Follower_Idle and Follower_Idle()) then
            pcall(Trust_Tick)
        end
        coroutine.sleep(1)
    end
end
-- Why Cast_Spell_On said no (it only returns false). nil = no known reason.
local function Trust_Block_Reason(spell)
    if not Trust_Spell_Known(spell) then
        return "that trust spell isn't learned"
    end
    if Is_Moving and Is_Moving() then
        return 'you are moving'
    end
    local me = windower.ffxi.get_player()
    if me and me.vitals and me.vitals.mp < (spell.mp_cost or 0) then
        return 'not enough MP'
    end
    local left = Trust_Recast_Left(spell)
    if left and left > 0 then
        return string.format('spell is on recast (%d:%02d left)', math.floor(left / 60), math.floor(left % 60))
    end
    return nil
end
local trust_block_note_last = {}
-- Summons queued by Trust_Summon while Domo is stopped. Trust_Monitor owns
-- trust work while Domo runs (Start_Engine); this covers the rest, and is
-- called from the always-on utility tick in Domo.lua. It only ever acts on
-- names in trust_manual_queue, so it never resummons a trust you dismissed.
function Trust_Manual_Tick()
    if Start_Engine then
        return
    end
    if next(trust_manual_queue) == nil then
        return
    end
    if party_join_active and not party_join_resummon_ok then
        return
    end
    local now = os.clock()
    if pending_cast and Trust_Pending_Cast_Expired(pending_cast) then
        pending_cast = nil
        trust_recovery_casting = nil
        if not isCasting then
            windower.add_to_chat(207, '[Domo] Cleared a stale trust-cast lock.')
        end
    end
    if Party_In_Combat() then
        return   -- never summon in the middle of a fight
    end
    local living = {}
    for name in pairs(Get_Living_Trusts()) do
        living[string.lower(name)] = true
    end
    for key, e in pairs(trust_manual_queue) do
        if living[key] then
            trust_manual_queue[key] = nil
        elseif now - e.at > TRUST_QUEUE_TTL then
            trust_manual_queue[key] = nil
            for i = #tracked_trusts, 1, -1 do
                if string.lower(tracked_trusts[i]) == key then
                    table.remove(tracked_trusts, i)
                end
            end
            Trust_Say('Gave up summoning ' .. e.name .. ' (nothing worked for ' .. TRUST_QUEUE_TTL .. 's).')
        end
    end
    if isBusy > 0 or isCasting or pending_cast then
        -- Say why nothing is happening (once every 10s) instead of failing silently.
        if now - (trust_wait_note_at or -99) >= 10 then
            trust_wait_note_at = now
            Trust_Say('Trust summon is waiting: ' .. (isCasting and 'a cast is in progress'
                or (pending_cast and 'the last cast has not finished') or 'Domo is busy') .. '.')
        end
        return
    end
    if trust_recovery_casting
        and now - trust_recovery_casting.sent_at < TRUST_RETRY_INTERVAL
    then
        return
    end
    -- Cast in the order they were asked for (not table order).
    local ordered = {}
    for key, e in pairs(trust_manual_queue) do
        ordered[#ordered + 1] = { key = key, e = e }
    end
    -- Least recently tried first (never tried = first, in request order), so a trust
    -- that keeps failing cannot block the ones behind it.
    table.sort(ordered, function(a, b)
        local ta = trust_resummon_last[a.e.name] or -99
        local tb = trust_resummon_last[b.e.name] or -99
        if ta ~= tb then
            return ta < tb
        end
        return (a.e.seq or 0) < (b.e.seq or 0)
    end)
    for _, item in ipairs(ordered) do
        local key, e = item.key, item.e
        local spell = Trust_Spell(e.name)
        if not spell then
            trust_manual_queue[key] = nil
            Trust_Say('No trust spell found for ' .. e.name .. '.')
        elseif now - (trust_resummon_last[e.name] or -99) >= TRUST_RETRY_INTERVAL then
            if Cast_Spell_On(spell.en, '<me>') then
                trust_resummon_last[e.name] = now
                trust_recovery_casting = { name = e.name, spell_id = spell.id, sent_at = now }
                pending_cast = { store = trust_resummon_last, key = e.name, spell_id = spell.id, sent_at = now, trust_sent_at = os.time() }
                Trust_Say('Summoning trust: ' .. e.name)
                return
            end
            local why = Trust_Block_Reason(spell)
            if why and now - (trust_block_note_last[e.name] or -99) >= 8 then
                trust_block_note_last[e.name] = now
                Trust_Say("Can't summon " .. e.name .. " yet: " .. why .. '.')
            end
        end
    end
end
-- LEVEL SYNC
-- Level sync is packet 0x077 (the same "change permissions" packet used to
-- hand over party leader): Kind 0 = party, ChangeKind 6 = set level sync to
-- the named member, 7 = disable. 24 bytes: 4 header, 16 name, kind, change
-- kind, 2 padding. Built by hand because Windower's packet library pads it
-- to 28. Only the party leader's request is accepted by the server.
local GROUP_KIND_PARTY = 0
local GROUP_CHANGE_SET_LEVEL_SYNC = 6
local GROUP_CHANGE_DISABLE_LEVEL_SYNC = 7
local function Send_Group_Change(name, change_kind)
    name = tostring(name or ''):sub(1, 15)
    local raw = string.char(0x77, 0x0C, 0x00, 0x00)
        .. name .. string.rep('\0', 16 - #name)
        .. string.char(GROUP_KIND_PARTY, change_kind, 0, 0)
    windower.packets.inject_outgoing(0x077, raw)
end
function Set_Level_Sync(name)
    windower.add_to_chat(2, '[Domo] Level sync -> ' .. tostring(name))
    Send_Group_Change(name, GROUP_CHANGE_SET_LEVEL_SYNC)
end
function Clear_Level_Sync()
    local me = windower.ffxi.get_player()
    windower.add_to_chat(2, '[Domo] Level sync off (takes ~30s to uncap)')
    Send_Group_Change(me and me.name or '', GROUP_CHANGE_DISABLE_LEVEL_SYNC)
end

-- Follower- or console-initiated Level Sync with Trust recovery.
-- Sequence: hold combat -> snapshot trusts -> dismiss -> Set_Level_Sync ->
-- wait briefly -> restore tracked_trusts and allow Trust_Tick to resummon ->
-- release hold. Safe if sync fails (trusts still come back).
level_sync_busy = level_sync_busy or false
function Level_Sync_With_Trust_Recovery(name, requester)
    name = tostring(name or ''):match('^%s*(.-)%s*$') or ''
    if name == '' then
        windower.add_to_chat(167, '[Domo] Level sync needs a party member name.')
        return false
    end
    if level_sync_busy then
        windower.add_to_chat(207, '[Domo] Level sync already in progress.')
        return false
    end
    if not Is_Party_Leader or not Is_Party_Leader() then
        -- Followers ask the leader via party chat; do not inject the packet.
        windower.add_to_chat(207, '[Domo] Only the party leader can Level Sync. Asking the party.')
        windower.send_command('input /p sync ' .. name)
        return false
    end

    level_sync_busy = true
    coroutine.schedule(function()
        local who = requester and (' (for ' .. requester .. ')') or ''
        Trust_Say('Level sync -> ' .. name .. who .. ' — holding combat, recovering trusts after.')
        if party_hold ~= nil then
            party_hold = true
        end

        -- Snapshot current trust roster before they vanish on sync.
        local roster = {}
        for i, n in ipairs(tracked_trusts or {}) do
            roster[i] = n
        end
        if #roster == 0 and Snapshot_Trusts then
            Snapshot_Trusts()
            for i, n in ipairs(tracked_trusts or {}) do
                roster[i] = n
            end
        end

        -- Level Sync dismisses trusts; dismiss cleanly first when possible.
        local party = windower.ffxi.get_party()
        local had_trust = false
        if party then
            for _, key in ipairs(TRUST_PARTY_KEYS or { 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
                local m = party[key]
                if m and m.mob and m.mob.is_npc then
                    had_trust = true
                    windower.send_command('input /retr ' .. m.name)
                    coroutine.sleep(0.4)
                end
            end
        end
        if had_trust then
            coroutine.sleep(2)
        end

        Set_Level_Sync(name)

        local synced = false
        for _ = 1, 12 do
            coroutine.sleep(1)
            if Has_Level_Sync and Has_Level_Sync() then
                synced = true
                break
            end
        end
        if synced then
            Trust_Say('Level sync is up on ' .. name .. '.')
        else
            Trust_Say('Level sync may not have taken on ' .. name .. ' — restoring trusts anyway. Use reset if stuck.')
        end

        -- Restore the pre-sync trust list so Trust_Tick resummons them.
        tracked_trusts = roster
        trust_resummon_last = {}
        trust_recovery_casting = nil
        party_join_resummon_ok = true

        if #roster > 0 then
            Trust_Say('Resummoning trusts: ' .. table.concat(roster, ', '))
            local deadline = os.clock() + 90
            while os.clock() < deadline do
                local living = Get_Living_Trusts and Get_Living_Trusts() or {}
                local all_up = true
                for _, n in ipairs(roster) do
                    if not living[n] then
                        all_up = false
                        break
                    end
                end
                if all_up then
                    break
                end
                coroutine.sleep(1)
            end
        end

        if party_hold ~= nil then
            party_hold = false
        end
        level_sync_busy = false
        Trust_Say('Level sync sequence done — combat resumed.')
    end, 0)
    return true
end
local function Level_Sync_Buff_Id()
    local buff = res.buffs and res.buffs:with('en', 'Level Sync')
    return buff and buff.id or 269
end
function Has_Level_Sync()
    local me = windower.ffxi.get_player()
    if not me or not me.buffs then
        return false
    end
    local id = Level_Sync_Buff_Id()
    for _, b in pairs(me.buffs) do
        if b == id then
            return true
        end
    end
    return false
end
-- Asks the server to resend our character stats (0x061), which carries our
-- own master level. Same packet the client sends when opening Equipment.
function Request_Own_Status()
    pcall(function()
        packets.inject(packets.new('outgoing', 0x061))
    end)
end
-- TRUST SWAP
-- Party-chat commands (wired up in PartyCommands.lua):
--   trust dismiss <name>   everyone holds; the leader dismisses that trust
--   trust summon <name>    the leader adds that trust and Trust_Tick summons it
-- Only the party leader can summon or dismiss trusts in FFXI, so only the
-- leader's Domo acts and talks. Everyone else just keeps its trust list in
-- step so it never tries to resummon a trust that was let go on purpose.
Trust_Say = function(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end
-- Leader's reply goes to party chat so whoever typed the command sees it.
-- Never starts with a command phrase, so it can't trigger anything.
local function Trust_Reply(msg)
    -- Prefer local chat. Party_Say only delivers allowlisted command lines
    -- (e.g. trust summon/dismiss requests); status prose is filtered out.
    Trust_Say(msg)
    if Party_Say then
        Party_Say(msg)
    end
end
local function Lower(s)
    return string.lower(tostring(s or ''))
end
local function Strip_Suffix(s)
    return (s:gsub('%s*%b()%s*$', ''))
end
local function Edit_Distance(a, b)
    local prev = {}
    for j = 0, #b do
        prev[j] = j
    end
    for i = 1, #a do
        local cur = { [0] = i }
        for j = 1, #b do
            local cost = (a:byte(i) == b:byte(j)) and 0 or 1
            cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
        end
        prev = cur
    end
    return prev[#b]
end
-- Typed name -> trust spell (case-insensitive). Exact spell name first,
-- then party name / name without "(UC)", then a unique prefix. If nothing
-- matches, the second return value is the closest trust name (typos).
function Find_Trust_Spell(typed)
    local want = Lower(typed)
    if want == '' then
        return nil
    end
    local alias_hit, prefix_hits = nil, {}
    local closest, closest_d = nil, 99
    for _, s in pairs(res.spells) do
        if s.type == 'Trust' and s.en then
            local en = Lower(s.en)
            if en == want then
                return s
            end
            local base = Strip_Suffix(en)
            if base == want or Lower(s.party_name) == want then
                alias_hit = alias_hit or s
            elseif base:sub(1, #want) == want then
                prefix_hits[#prefix_hits + 1] = s
            end
            local d = Edit_Distance(want, base)
            if d < closest_d then
                closest, closest_d = s.en, d
            end
        end
    end
    if alias_hit then
        return alias_hit
    end
    if #prefix_hits == 1 then
        return prefix_hits[1]
    end
    return nil, (closest_d <= 3) and closest or nil
end
-- Name the party list uses for a trust spell ("Yoran-Oran (UC)" -> "Yoran-Oran").
local function Party_Name_Of(spell)
    return spell.party_name or spell.en
end
-- Is_Party_Leader() is defined in LeaderLogic.lua.
-- The party member (an NPC) whose name is any of the given names.
local function Find_Trust_Member(names)
    local party = windower.ffxi.get_party()
    if not party then
        return nil
    end
    for _, key in ipairs(TRUST_PARTY_KEYS) do
        local m = party[key]
        if m and m.name and m.mob and m.mob.is_npc then
            for _, n in ipairs(names) do
                if Lower(m.name) == Lower(n) then
                    return m
                end
            end
        end
    end
    return nil
end
local function Party_Member_Count()
    local n = 0
    local party = windower.ffxi.get_party()
    if party then
        for _, key in ipairs(TRUST_PARTY_KEYS) do
            if party[key] and party[key].name then
                n = n + 1
            end
        end
    end
    return n
end
local function Forget_Trust(name)
    trust_manual_queue[Lower(name)] = nil
    for i = #tracked_trusts, 1, -1 do
        if Lower(tracked_trusts[i]) == Lower(name) then
            table.remove(tracked_trusts, i)
        end
    end
    trust_recovery_pending[name] = nil
    trust_resummon_last[name] = nil
    if trust_recovery_casting and Lower(trust_recovery_casting.name) == Lower(name) then
        trust_recovery_casting = nil
    end
end
function Trust_Dismiss(typed)
    local spell, suggestion = Find_Trust_Spell(typed)
    local names = { typed }
    if spell then
        names[#names + 1] = spell.en
        names[#names + 1] = spell.party_name
    end
    local m = Find_Trust_Member(names)
    -- Everyone stops tracking it first, so nobody resummons it.
    Forget_Trust(m and m.name or typed)
    if spell then
        Forget_Trust(Party_Name_Of(spell))
    end
    if not Is_Party_Leader() then
        local line = string.format('Please dismiss "%s"', tostring(typed))
        Trust_Say('Not party leader — asking in party: ' .. line)
        windower.send_command('input /p ' .. line)
        return
    end
    if not m then
        Trust_Reply('Trust swap: ' .. typed .. ' is not in the party.' ..
            (suggestion and (' Did you mean ' .. suggestion .. '?') or ''))
        return
    end
    windower.send_command('input /retr ' .. m.name)
    Trust_Reply('Trust swap: dismissed ' .. m.name .. '. Party is on hold; say "resume" when ready.')
end
-- quiet = true: no chat line about the request (Summon NPC prints one summary line).
function Trust_Summon(typed, quiet)
    if not Trust_Is_Leader() then
        -- Follower. Try quietly first (we may just be in the wrong mode). If the game refuses
        -- ("cannot use Trust magic") the refusal handler asks the leader; if we cannot even
        -- attempt the cast, ask right away.
        local fspell = Find_Trust_Spell(typed)
        local tried = false
        if fspell and Trust_Spell_Known(fspell)
            and not Find_Trust_Member({ Party_Name_Of(fspell), fspell.en }) then
            Note_Trust_Attempt(fspell)
            tried = Cast_Spell_On(fspell.en, '<me>') and true or false
        end
        if not tried then
            Trust_Ask_Leader(fspell and Party_Name_Of(fspell) or typed)
        end
        return
    end
    local spell, suggestion = Find_Trust_Spell(typed)
    if not spell then
        Trust_Reply('Trust swap: no trust called "' .. typed .. '".' ..
            (suggestion and (' Did you mean ' .. suggestion .. '?') or ''))
        return
    end
    local pname = Party_Name_Of(spell)
    -- Leader must actually know the spell. Do not pretend to summon.
    if not Trust_Spell_Known(spell) then
        Trust_Reply("Sorry, don't have " .. pname .. '.')
        return
    end
    if Find_Trust_Member({ pname, spell.en }) then
        Trust_Reply('Trust swap: ' .. pname .. ' is already in the party.')
        return
    end
    if Party_Member_Count() >= MAX_PARTY_SIZE then
        Trust_Reply('Trust swap: the party is full. Dismiss a trust first.')
        return
    end
    -- Being tracked is not the same as being summoned: an earlier request may
    -- never have fired (Domo stopped, no MP, ...). It is not in the party at
    -- this point, so just ask again instead of refusing.
    local already_tracked = false
    for _, n in ipairs(tracked_trusts) do
        if Lower(n) == Lower(pname) then
            already_tracked = true
            break
        end
    end
    -- Trust_Tick (Domo running) treats a tracked trust that is not in the
    -- party as dead and casts it, with retries, recast and MP checks.
    -- Trust_Manual_Tick does the same from the queue when Domo is stopped.
    if not already_tracked then
        tracked_trusts[#tracked_trusts + 1] = pname
    end
    trust_resummon_last[pname] = nil
    trust_queue_seq = (trust_queue_seq or 0) + 1
    trust_manual_queue[Lower(pname)] = { name = pname, at = os.clock(), seq = trust_queue_seq }
    Remember_Trust_Name(pname)
    if not quiet then
        Trust_Reply('Trust swap: ' .. (already_tracked and 'retrying ' or 'summoning ') .. pname .. '.')
    end
end
-- FOLLOWER TRUST REQUEST
-- Trust magic only works for the party leader (or solo). If a follower
-- tries to summon one from the magic list and the game refuses, the
-- character asks the leader for it in party chat ("Summon <name> please!")
-- instead. Which spell was tried comes from the cast packet (menu and
-- macro casts) or from a typed /ma command.
local last_trust_attempt = nil     -- { spell = <res.spells entry>, at = os.clock() }
local last_trust_forward = {}      -- [lowercase name] = os.clock() of the last request
local TRUST_FORWARD_COOLDOWN = 5
-- Are we the one who can summon trusts? Party leader, a forced leader, or alone in the party.
function Trust_Is_Leader()
    if Is_Party_Leader and Is_Party_Leader() then
        return true
    end
    if settings and settings.force_leader then
        return true
    end
    local pty = windower.ffxi.get_party()
    local humans = 0
    if pty then
        for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = pty[key]
            if m and m.name and not (m.mob and m.mob.is_npc) then
                humans = humans + 1
            end
        end
    end
    return humans <= 1
end
-- The single request a follower sends: "Summon <Name> please!" (or Dismiss). The leader's Domo
-- reads it and summons. One cooldown per name, so it is never spammed.
function Trust_Ask_Leader(name, kind)
    kind = kind or 'summon'
    local key = kind .. ':' .. Lower(tostring(name))
    if os.clock() - (last_trust_forward[key] or -99) < TRUST_FORWARD_COOLDOWN then
        return
    end
    last_trust_forward[key] = os.clock()
    local word = kind == 'dismiss' and 'Dismiss' or 'Summon'
    local line = word .. ' ' .. tostring(name) .. ' please!'
    Trust_Say('Only the leader can do that. Asking the party: ' .. line)
    windower.send_command('input /p ' .. line)
end
local TRUST_ATTEMPT_WINDOW = 8
function Note_Trust_Attempt(spell)
    if spell and spell.type == 'Trust' then
        last_trust_attempt = { spell = spell, at = os.clock() }
    end
end
windower.register_event('outgoing chunk', function(id, data)
    if id ~= 0x01A then
        return
    end
    local ok, p = pcall(packets.parse, 'outgoing', data)
    -- Category 3 is a spell cast; Param is the spell id.
    if ok and p and p.Category == 3 and p.Param then
        Note_Trust_Attempt(res.spells[p.Param])
    end
end)
windower.register_event('outgoing text', function(original)
    local cmd, rest = tostring(original or ''):match('^/(%a+)%s+(.+)$')
    if cmd ~= 'ma' and cmd ~= 'magic' then
        return
    end
    local name = rest:match('^"([^"]+)"') or rest:match('^([^<%s]+)')
    if name then
        Note_Trust_Attempt((Find_Trust_Spell(name)))
    end
end)
windower.register_event('incoming text', function(original)
    if not original or not tostring(original):find('cannot use Trust magic', 1, true) then
        return
    end
    local attempt = last_trust_attempt
    last_trust_attempt = nil
    if not attempt or os.clock() - attempt.at > TRUST_ATTEMPT_WINDOW then
        Trust_Say('Could not tell which trust you tried. Ask the leader with: /p Summon <name> please!')
        return
    end
    local spell = attempt.spell
    -- Domo's own resummon attempts hit the same message; those must not
    -- turn into party chat.
    if trust_recovery_casting
        and trust_recovery_casting.spell_id == spell.id
        and os.clock() - trust_recovery_casting.sent_at < 6
    then
        return
    end
    Trust_Ask_Leader(Party_Name_Of(spell))
end)
