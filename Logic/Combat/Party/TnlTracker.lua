-- ============================================================================
-- TnlTracker.lua
-- Standalone session stats / TNL tracker.
-- Kills are counted via 0x029 Action Message (msg 6/20) with target ID dedup,
-- while EXP, LP, EP, and CP remain tracked independently via incoming text.
-- ============================================================================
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
-- Track recently counted mob IDs so the same enemy defeat is never counted twice
local counted_kills = {}

local function is_party_member_id(actor_id)
    if not actor_id or actor_id == 0 then
        return false
    end
    local party = windower.ffxi.get_party()
    if not party then
        return false
    end
    local slots = { 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }
    for _, slot in ipairs(slots) do
        local member = party[slot]
        if member and member.mob and member.mob.id == actor_id then
            return true
        end
    end
    return false
end

function Party_Stats_Reset()
    party_stats.start = os.time()
    party_stats.kills = 0
    party_stats.exp = 0
    party_stats.lp = 0
    party_stats.ep = 0
    party_stats.cp = 0
    counted_kills = {}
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
    -- MASTER LEVEL PROGRESSION (ML 0+)
    elseif s.ml ~= nil and s.ml >= 0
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
                '[Domo] CP to next Job Point: %s / %s | Remaining: %s',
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
        party_stats.exp = party_stats.exp + tonumber(n)
        return
    end
    -- Limit Points
    n = string.match(original,
        me.name .. ' gains (%d+) limit points')
    if n then
        party_stats.lp = party_stats.lp + tonumber(n)
        return
    end
    -- Exemplar Points
    n = string.match(original,
        me.name .. ' gains (%d+) exemplar points')
    if n then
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
    -- 0x029: Action Message (mob defeat tracking)
    if id == 0x029 and Start_Engine and party_stats.start then
        local ok, p = pcall(packets.parse, 'incoming', data)
        if ok and p then
            local msg = p['Message']
            -- 6 = "<actor> defeats <target>."
            -- 20 = "<target> falls to the ground."
            if msg == 6 or msg == 20 then
                local actor_id = p['Actor']
                local target_id = p['Target']
                local now = os.time()
                -- Count only if defeated by you/your party (or fallback for msg 20)
                -- and ignore duplicate messages for the same target within 10s
                if target_id and (is_party_member_id(actor_id) or (msg == 20 and actor_id == target_id)) then
                    local last_seen = counted_kills[target_id]
                    if not last_seen or (now - last_seen) > 10 then
                        counted_kills[target_id] = now
                        party_stats.kills = party_stats.kills + 1
                    end
                end
            end
        end
        return
    end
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
