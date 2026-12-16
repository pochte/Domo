-- ============================================================================
-- BATCH C: Logic/Party/BatchCTrustManager.lua
-- Purpose:
--   1. Resolves active summon queue: Profile PreferredTrusts (trumps defaults)
--      -> Profile BackupTrusts -> data/default_trust.lua smart rules.
--   2. Auto-captures active party trusts into Profiles/<JOB>.lua on 'start'
--      ONLY if PreferredTrusts is currently empty (never overwrites existing
--      saved lists unless player manually hits Save).
--   3. Handles "Trust Check" party command (finishes current fight, scans real
--      party players/roles, and fills missing slots).
-- ============================================================================

local DefaultTrust = require('data/default_trust')

local BatchCTrustManager = {}

BatchCTrustManager.state = {
    trust_check_pending = false,
}

local function get_learned_trust_names()
    local learned = {}
    local spells = windower.ffxi.get_spells()
    local res_spells = require('resources').spells
    if not spells or not res_spells then return learned end
    for id, known in pairs(spells) do
        if known and res_spells[id] and res_spells[id].type == 'Trust' then
            learned[res_spells[id].en:lower()] = res_spells[id].en
        end
    end
    return learned
end

local function scan_party_composition()
    local party = windower.ffxi.get_party()
    local info = {
        real_players   = 0,
        active_trusts  = {},
        active_set     = {},
        has_player_rdm = false,
        has_player_whm = false,
        open_slots     = 0,
    }
    if not party then return info end

    for i = 0, 5 do
        local m = party['p' .. i]
        if m and m.name then
            local is_trust = m.mob and m.mob.is_npc
            if is_trust then
                table.insert(info.active_trusts, m.name)
                info.active_set[m.name:lower()] = true
            else
                info.real_players = info.real_players + 1
                if m.main_job == 'RDM' then info.has_player_rdm = true end
                if m.main_job == 'WHM' then info.has_player_whm = true end
            end
        end
    end

    local total_members = info.real_players + #info.active_trusts
    info.open_slots = math.max(0, 6 - total_members)
    return info
end

function BatchCTrustManager.detect_active_unity_leader(learned)
    for _, ul in ipairs(DefaultTrust.UNITY_LEADERS) do
        if learned[ul:lower()] then
            return ul
        end
    end
    return nil
end

function BatchCTrustManager.build_summon_list(profile_tbl)
    local learned = get_learned_trust_names()
    local comp = scan_party_composition()
    local result = {}
    local added = {}

    local function try_add(name)
        if not name or name == '' then return end
        local key = name:lower()
        if added[key] or comp.active_set[key] then return end
        if learned[key] then
            table.insert(result, learned[key])
            added[key] = true
        end
    end

    -- 1. Profile PreferredTrusts strictly trump defaults if non-empty
    local pref = profile_tbl and profile_tbl.PreferredTrusts or nil
    local backup = profile_tbl and profile_tbl.BackupTrusts or nil

    if pref and #pref > 0 then
        for _, name in ipairs(pref) do
            try_add(name)
        end
        if backup then
            for _, name in ipairs(backup) do
                try_add(name)
            end
        end
        return result
    end

    -- 2. Otherwise use data/default_trust.lua smart rules:
    -- Cornelia (if active) + Monberaux (always if unlocked)
    for _, name in ipairs(DefaultTrust.ALWAYS_CORE) do
        try_add(name)
    end

    -- Koru-Moru unless a real player is RDM
    if not comp.has_player_rdm then
        try_add('Koru-Moru')
    end

    -- Active Unity Leader by default (Sylvie (UC), Apururu (UC), Yoran-Oran (UC), etc.)
    local unity_leader = BatchCTrustManager.detect_active_unity_leader(learned)
    if unity_leader then
        try_add(unity_leader)
    end

    -- Smart healer fallback when player RDM replaced Koru-Moru, no player WHM exists,
    -- and active Unity Leader isn't already a healer Unity
    local has_healer_unity = unity_leader and DefaultTrust.HEALER_UNITY_LEADERS[unity_leader:lower()]
    if comp.has_player_rdm and not comp.has_player_whm and not has_healer_unity then
        for _, h_name in ipairs(DefaultTrust.HEALER_FALLBACKS) do
            if learned[h_name:lower()] then
                try_add(h_name)
                break
            end
        end
    end

    -- Fallback pool: Joachim -> Ulmia -> Qultada
    for _, name in ipairs(DefaultTrust.FALLBACK_POOL) do
        try_add(name)
    end

    return result
end

-- Auto-save active trusts on 'start' ONLY if PreferredTrusts is currently empty
function BatchCTrustManager.on_start_pressed(job_short, profile_tbl, force_manual_save)
    if not job_short or not profile_tbl then return false end
    local pref = profile_tbl.PreferredTrusts or {}
    if #pref > 0 and not force_manual_save then
        -- NEVER overwrite an existing saved profile trust list on start
        return false
    end

    local comp = scan_party_composition()
    if #comp.active_trusts == 0 then
        return false
    end

    profile_tbl.PreferredTrusts = comp.active_trusts
    return BatchCTrustManager.write_profile_trusts(job_short, comp.active_trusts)
end

function BatchCTrustManager.write_profile_trusts(job_short, trust_list)
    local path = windower.addon_path .. 'Profiles/' .. job_short:upper() .. '.lua'
    local f = io.open(path, 'r')
    if not f then return false end
    local content = f:read('*a')
    f:close()

    local formatted = '{ '
    for i, name in ipairs(trust_list) do
        formatted = formatted .. string.format('%q', name)
        if i < #trust_list then formatted = formatted .. ', ' end
    end
    formatted = formatted .. ' }'

    if content:find('PreferredTrusts%s*=') then
        content = content:gsub('PreferredTrusts%s*=%s*%b{}', 'PreferredTrusts = ' .. formatted, 1)
    else
        local idx = content:find('return%s+')
        local block = '\n-- Saved per-job Preferred Trusts (auto-captured once if empty; manual Save overwrites)\n'
            .. 'PreferredTrusts = ' .. formatted .. '\n'
            .. 'BackupTrusts = {}\n\n'
        if idx then
            content = content:sub(1, idx - 1) .. block .. content:sub(idx)
        else
            content = content .. block
        end
    end

    local out = io.open(path, 'w')
    if not out then return false end
    out:write(content)
    out:close()
    return true
end

-- "Trust Check" party command support
function BatchCTrustManager.request_trust_check()
    BatchCTrustManager.state.trust_check_pending = true
end

function BatchCTrustManager.process_trust_check(in_combat, profile_tbl)
    if not BatchCTrustManager.state.trust_check_pending or in_combat then
        return false
    end
    BatchCTrustManager.state.trust_check_pending = false
    local comp = scan_party_composition()
    if comp.open_slots <= 0 then return false end

    local queue = BatchCTrustManager.build_summon_list(profile_tbl)
    local to_summon = math.min(comp.open_slots, #queue)
    for i = 1, to_summon do
        windower.send_command('wait ' .. ((i - 1) * 4.5) .. '; input /ma "' .. queue[i] .. '" <me>')
    end
    return to_summon > 0
end

return BatchCTrustManager
