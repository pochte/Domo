-- DeathLogic.lua
-- Party death / raise handling for Domo.
--
-- When a Domo player dies they announce "rez" (Party_Death_Begin).
-- The party pauses (rez_pause_active). Anyone who can raise casts their
-- highest available spell in priority order:
--   WHM Arise (if known/master) > Raise III > Raise II > Raise
--   then SCH / RDM / PLD / sub-job casters.
--
-- If NO player in the party can raise:
--   * party stays paused
--   * leader dismisses one random trust
--   * summons Ferreous Coffin
--   * allows exactly one fight so Coffin can raise
--   * dismisses Coffin and restores the original trust
--
-- Loaded from Domo.lua after TrustLogic. Party_Tick calls Death_Tick.

local RAISE_TIERS = { 'Arise', 'Raise III', 'Raise II', 'Raise' }
local RAISE_RANK = { WHM = 1, SCH = 2, RDM = 3, PLD = 4 }
local RAISE_RANGE = 17
local COFFIN_NAME = 'Ferreous Coffin'
local DEAD_CONFIRM_SECONDS = 4

-- Globals consumed by TargetLogic / UI status line.
rez_pause_active = rez_pause_active or false
party_rez_busy = party_rez_busy or false
party_follow_override = party_follow_override or false

local rez_first_seen = {}
local rez_started_at = {}
local rez_announced = {}
-- Shared with PartyCommands (party chat "rezzing" sets the claim window).
rez_claim_until = rez_claim_until or 0
rez_walking = rez_walking or false
rez_pause_since = rez_pause_since or nil
local coffin_waiting_noted = false
local coffin_state = nil -- nil | { phase, roster_snapshot, dismissed, started_at, fight_done }

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end

local function Opt(name, default)
    local v = (party_commands or {})[name]
    if v == nil then
        return default
    end
    return v
end

local function Chat(msg)
    if Party_Say then
        Party_Say(msg)
    else
        windower.send_command('input /p ' .. tostring(msg))
    end
end

local function Is_Leader()
    if Is_Party_Leader then
        return Is_Party_Leader() and true or false
    end
    if Is_Self_Party_Leader then
        return Is_Self_Party_Leader() and true or false
    end
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    if not party or not me then
        return false
    end
    local leader_id = party.party1_leader
    if not leader_id or leader_id == 0 then
        return true
    end
    return leader_id == me.id
end

local function Sync_Override()
    party_follow_override = (rez_walking or (coffin_state and coffin_state.walking)) and true or false
end

local function Spell_Capable(spell_name)
    local spell = res.spells:with('en', spell_name) or res.spells:with('name', spell_name)
    if not spell or not spell.levels then
        return nil
    end
    local known = windower.ffxi.get_spells()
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

-- True if any living party player (not trust) looks like they can raise.
local function Party_Has_Player_Raiser(roster)
    for _, e in ipairs(roster) do
        if not e.dead and e.in_zone and not e.is_me then
            local rank = Rank_Of(e)
            if rank <= 4 then
                return true
            end
        end
        if e.is_me and not e.dead and Best_Raise() then
            return true
        end
    end
    -- Also check our own Best_Raise if we weren't in roster yet
    if Best_Raise() then
        return true
    end
    return false
end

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

local function Living_Trust_List()
    local out = {}
    if Get_Living_Trusts then
        local living = Get_Living_Trusts() or {}
        for name in pairs(living) do
            out[#out + 1] = name
        end
    end
    if #out == 0 and type(tracked_trusts) == 'table' then
        for _, n in ipairs(tracked_trusts) do
            out[#out + 1] = n
        end
    end
    return out
end

local function Dismiss_Trust_By_Name(name)
    if not name then
        return
    end
    windower.send_command('input /retr ' .. name)
end

local function Summon_Trust_By_Name(name)
    if Trust_Summon then
        Trust_Summon(name, true)
        return
    end
    windower.send_command('input /ma "' .. name .. '" <me>')
end

----------------------------------------------------------------------
-- Ferreous Coffin fallback (leader only)
----------------------------------------------------------------------

local function Coffin_Begin(roster)
    if coffin_state then
        return
    end
    if not Is_Leader() then
        Say('No player raiser in party — waiting on leader for Ferreous Coffin.')
        return
    end

    local trusts = Living_Trust_List()
    local dismissed = nil
    if #trusts > 0 then
        dismissed = trusts[math.random(1, #trusts)]
    end

    local snapshot = {}
    if type(tracked_trusts) == 'table' then
        for i, n in ipairs(tracked_trusts) do
            snapshot[i] = n
        end
    end
    for _, n in ipairs(trusts) do
        local found = false
        for _, s in ipairs(snapshot) do
            if string.lower(s) == string.lower(n) then
                found = true
                break
            end
        end
        if not found then
            snapshot[#snapshot + 1] = n
        end
    end

    coffin_state = {
        phase = 'dismiss',
        roster_snapshot = snapshot,
        dismissed = dismissed,
        started_at = os.clock(),
        fight_done = false,
        walking = false,
    }

    party_hold = true
    Say('No player healer can raise — swapping a trust for Ferreous Coffin.')
    Chat('rezzing')

    if dismissed then
        Say('Dismissing ' .. dismissed .. ' for Ferreous Coffin.')
        Dismiss_Trust_By_Name(dismissed)
        -- Remove from tracked so Trust_Tick does not immediately resummon
        if type(tracked_trusts) == 'table' then
            for i = #tracked_trusts, 1, -1 do
                if string.lower(tracked_trusts[i]) == string.lower(dismissed) then
                    table.remove(tracked_trusts, i)
                end
            end
        end
    end
end

local function Coffin_Tick(roster, dead)
    if not coffin_state or not Is_Leader() then
        return
    end

    local now = os.clock()
    local st = coffin_state
    local phase = st.phase

    -- Timeout safety: 3 minutes max on the whole coffin sequence
    if now - st.started_at > 180 then
        Say('Coffin rez sequence timed out — restoring trusts.')
        st.phase = 'restore'
    end

    if phase == 'dismiss' then
        if now - st.started_at < 2.5 then
            return
        end
        st.phase = 'summon'
        Say('Summoning Ferreous Coffin.')
        -- Prefer tracked list update so Trust_Tick / manual queue handles it
        if type(tracked_trusts) == 'table' then
            local already = false
            for _, n in ipairs(tracked_trusts) do
                if string.lower(n) == string.lower(COFFIN_NAME) then
                    already = true
                    break
                end
            end
            if not already then
                tracked_trusts[#tracked_trusts + 1] = COFFIN_NAME
            end
        end
        Summon_Trust_By_Name(COFFIN_NAME)
        st.summon_at = now
        return
    end

    if phase == 'summon' then
        local living = Get_Living_Trusts and Get_Living_Trusts() or {}
        local up = false
        for name in pairs(living) do
            if string.lower(name):find('coffin') then
                up = true
                break
            end
        end
        if not up and now - (st.summon_at or now) < 25 then
            -- Retry summon occasionally
            if now - (st.summon_at or 0) > 8 then
                Summon_Trust_By_Name(COFFIN_NAME)
                st.summon_at = now
            end
            return
        end
        if not up then
            Say('Ferreous Coffin did not appear — restoring original trusts.')
            st.phase = 'restore'
            return
        end
        st.phase = 'fight'
        st.fight_started = now
        -- One fight only: release hold so the party can engage one mob
        party_hold = false
        Say('Coffin is out — fighting one mob so it can raise.')
        return
    end

    if phase == 'fight' then
        -- Wait until all dead party members are no longer dead, or one fight completed
        local still_dead = false
        for _, e in ipairs(dead) do
            still_dead = true
            break
        end
        local player = windower.ffxi.get_player()
        local engaged = player and player.status == 1

        if engaged then
            st.saw_engage = true
        end
        if st.saw_engage and not engaged then
            st.fight_done = true
        end

        if not still_dead then
            st.phase = 'cleanup'
            st.cleanup_at = now
            party_hold = true
            Say('Raise complete — dismissing Ferreous Coffin.')
            return
        end

        -- After one finished fight, or 90s in fight phase, move on
        if st.fight_done or (now - (st.fight_started or now)) > 90 then
            st.phase = 'cleanup'
            st.cleanup_at = now
            party_hold = true
            Say('Coffin fight window done — dismissing Ferreous Coffin.')
        end
        return
    end

    if phase == 'cleanup' then
        Dismiss_Trust_By_Name(COFFIN_NAME)
        if type(tracked_trusts) == 'table' then
            for i = #tracked_trusts, 1, -1 do
                if string.lower(tracked_trusts[i]):find('coffin') then
                    table.remove(tracked_trusts, i)
                end
            end
        end
        if now - (st.cleanup_at or now) < 2.5 then
            return
        end
        st.phase = 'restore'
        return
    end

    if phase == 'restore' then
        local snap = st.roster_snapshot or {}
        tracked_trusts = {}
        for _, n in ipairs(snap) do
            if not string.lower(n):find('coffin') then
                tracked_trusts[#tracked_trusts + 1] = n
            end
        end
        if st.dismissed then
            local found = false
            for _, n in ipairs(tracked_trusts) do
                if string.lower(n) == string.lower(st.dismissed) then
                    found = true
                    break
                end
            end
            if not found then
                tracked_trusts[#tracked_trusts + 1] = st.dismissed
            end
        end
        trust_resummon_last = {}
        trust_recovery_casting = nil
        party_join_resummon_ok = true
        Say('Resummoning original trusts: ' .. table.concat(tracked_trusts, ', '))
        for _, n in ipairs(tracked_trusts) do
            Summon_Trust_By_Name(n)
        end
        party_hold = false
        coffin_state = nil
        Say('Coffin rez sequence finished — combat resumed.')
        return
    end
end

----------------------------------------------------------------------
-- Player raise tick
----------------------------------------------------------------------

local function Player_Rez_Tick(roster, me, dead)
    local now = os.clock()
    local was_walking = rez_walking
    rez_walking = false
    party_rez_busy = false

    if #dead == 0 or me.dead or now < rez_claim_until then
        if was_walking then
            windower.ffxi.follow(0)
        end
        Sync_Override()
        return
    end

    local spell_name = Best_Raise()
    if not spell_name then
        if was_walking then
            windower.ffxi.follow(0)
        end
        Sync_Override()
        return
    end

    local delay = My_Turn_Delay(roster, Opt('rez_step', 4), Opt('rez_last_ditch_wait', 10))
    if not delay then
        Sync_Override()
        return
    end

    table.sort(dead, function(a, b)
        return (rez_first_seen[a.name] or 0) < (rez_first_seen[b.name] or 0)
    end)

    for _, v in ipairs(dead) do
        if v.mob and v.dist and (now - (rez_first_seen[v.name] or now)) >= delay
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
                    if Cast_Spell_On and Cast_Spell_On(spell_name, v.name) then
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

    if was_walking and not rez_walking then
        windower.ffxi.follow(0)
    end
    Sync_Override()
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function Party_Death_Begin()
    if Opt('rez_enabled', true) == false then
        return false
    end

    local others = 0
    -- Prefer a lightweight party scan; Death_Tick will refine with full roster.
    local party = windower.ffxi.get_party()
    local me = windower.ffxi.get_player()
    if party and me then
        for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = party[key]
            if m and m.name and m.mob and not m.mob.is_npc then
                if string.lower(m.name) ~= string.lower(me.name) then
                    local hp = m.hp
                    if hp == nil or hp > 0 then
                        others = others + 1
                    end
                end
            end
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

function Death_Reset()
    rez_pause_active = false
    party_rez_busy = false
    rez_walking = false
    rez_pause_since = nil
    rez_claim_until = 0
    coffin_state = nil
    for k in pairs(rez_first_seen) do rez_first_seen[k] = nil end
    for k in pairs(rez_started_at) do rez_started_at[k] = nil end
    for k in pairs(rez_announced) do rez_announced[k] = nil end
    Sync_Override()
end

-- Called every Party_Tick with the party roster and the local player entry.
function Death_Tick(roster, me)
    if not me then
        return
    end
    if Opt('rez_enabled', true) == false then
        rez_pause_active = false
        return
    end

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
                break
            end
        end
        if not still then
            rez_first_seen[name] = nil
            rez_started_at[name] = nil
        end
    end

    -- Pause while anyone is dead (or weak, if configured by Party_Tick).
    -- Party_Tick still owns wait_for_weakness; we only ensure pause on corpses.
    if #dead > 0 then
        rez_pause_since = rez_pause_since or now
        rez_pause_active = (now - rez_pause_since) <= Opt('rez_pause_max', 900)
    end

    if me.dead then
        return
    end

    -- Player raisers first
    if #dead > 0 and Party_Has_Player_Raiser(roster) then
        Player_Rez_Tick(roster, me, dead)
        -- If players are raising, cancel any coffin plan that hasn't started fighting
        if coffin_state and coffin_state.phase ~= 'fight' and coffin_state.phase ~= 'cleanup' and coffin_state.phase ~= 'restore' then
            coffin_state = nil
        end
        return
    end

    -- No player raiser: Coffin path
    if #dead > 0 then
        if not coffin_state then
            -- Give player raisers a short window to be detected (job info lag)
            local oldest = now
            for _, e in ipairs(dead) do
                local t = rez_first_seen[e.name] or now
                if t < oldest then
                    oldest = t
                end
            end
            -- Only once the fight is over: check the party at the END of a fight, not
            -- mid-fight (the others keep fighting; the Coffin swap happens afterwards).
            if now - oldest >= 6 then
                local pl = windower.ffxi.get_player()
                local in_fight = (pl and pl.status == 1) or combat_locked_target_id
                if in_fight then
                    if not coffin_waiting_noted then
                        coffin_waiting_noted = true
                        Say('Someone is down. The Ferreous Coffin plan starts when this fight ends.')
                    end
                else
                    coffin_waiting_noted = false
                    Coffin_Begin(roster)
                end
            end
        end
        if coffin_state then
            Coffin_Tick(roster, dead)
        end
        return
    end

    -- No dead: finish coffin restore if mid-sequence, else clear
    if coffin_state then
        Coffin_Tick(roster, dead)
    end
end

-- Accept raise prompt while dead (same as previous PartyCommands behaviour).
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

