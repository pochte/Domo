local PlayMode = {}

-- Group Role is deliberately separate from the primary operating Mode
-- (Leader / Follower / Semi-Auto). It controls combat priorities only.
PlayMode.VALID_ROLES = {
    dps = true,
    nuke = true,
    buff = true,
    puller = true,
    healer = true,
}
PlayMode.ROLE_ORDER = { 'dps', 'nuke', 'buff', 'puller', 'healer' }
PlayMode.state = {
    running = false,
    hold = false,
    role = 'dps',
    leader_name = nil,
    leader_locked = false,
    role_locked = true, -- legacy field; no longer controls party-leader synchronization
}

local function normalize_name(name)
    if not name or name == '' then return nil end
    return name:sub(1, 1):upper() .. name:sub(2):lower()
end

function PlayMode.get_self_name()
    local player = windower.ffxi.get_player()
    return player and player.name or nil
end

function PlayMode.get_in_game_party_leader()
    local party = windower.ffxi.get_party()
    if not party or not party.party1_leader then
        return PlayMode.get_self_name()
    end
    local leader_id = party.party1_leader
    for i = 0, 5 do
        local member = party['p' .. i]
        if member and member.mob and member.mob.id == leader_id then
            return member.name
        elseif member and i == 0 and not member.mob then
            local self_p = windower.ffxi.get_player()
            if self_p and self_p.id == leader_id then return self_p.name end
        end
    end
    return PlayMode.get_self_name()
end

-- Party leadership belongs exclusively to the primary Mode. Synchronizing
-- the leader must never overwrite the independently selected Group Role.
function PlayMode.sync_party_leader(force)
    if PlayMode.state.leader_locked and not force then return end
    local self_name = PlayMode.get_self_name()
    local ig_leader = PlayMode.get_in_game_party_leader()
    if self_name and ig_leader then PlayMode.state.leader_name = ig_leader end
end

function PlayMode.is_role_available(role, profile, job)
    role = tostring(role or ''):lower()
    profile = profile or active_profile or {}
    job = tostring(job or current_job or ''):upper()
    if role == 'dps' or role == 'puller' then return true end
    if role == 'nuke' then
        return profile.free_nuke == true or profile.magic_burst == true
            or job == 'BLM' or job == 'SCH' or job == 'GEO'
    end
    if role == 'buff' then
        return (type(profile.self_buffs) == 'table' and #profile.self_buffs > 0)
            or job == 'WHM' or job == 'RDM' or job == 'BRD'
            or job == 'GEO' or job == 'SMN' or job == 'SCH' or job == 'COR'
    end
    if role == 'healer' then
        return type(profile.cure_tiers) == 'table' and #profile.cure_tiers > 0
            or profile.emergency_cure == true
            or job == 'WHM' or job == 'RDM' or job == 'SCH' or job == 'GEO'
            or job == 'BRD' or job == 'PLD'
    end
    return false
end

function PlayMode.set_role(new_role, lock)
    if not new_role then return false end
    local r = tostring(new_role):lower()
    -- Migrate old saved values without treating Leader/Follower as Group Roles.
    if r == 'leader' or r == 'follower' or r == 'semi' then r = 'dps' end
    if not PlayMode.VALID_ROLES[r] then return false end
    PlayMode.state.role = r
    if lock ~= nil then PlayMode.state.role_locked = lock else PlayMode.state.role_locked = true end
    return true
end

function PlayMode.cycle_role()
    local current = PlayMode.get_role()
    local order = PlayMode.ROLE_ORDER
    local start = 1
    for i, role in ipairs(order) do if role == current then start = i break end end
    for offset = 1, #order do
        local candidate = order[((start + offset - 1) % #order) + 1]
        if PlayMode.is_role_available(candidate) then
            PlayMode.set_role(candidate, true)
            return candidate
        end
    end
    return current
end

-- Set the operational leader only; this is not a Group Role change.
function PlayMode.set_leader(target_name)
    local clean = normalize_name(target_name)
    if not clean then return false end
    PlayMode.state.leader_name = clean
    PlayMode.state.leader_locked = true
    return true
end

-- Start / Stop / Hold NEVER alter Group Role or leader_name.
function PlayMode.start() PlayMode.state.running = true; PlayMode.state.hold = false end
function PlayMode.stop() PlayMode.state.running = false; PlayMode.state.hold = false end
function PlayMode.hold() PlayMode.state.hold = true end
function PlayMode.resume() PlayMode.state.hold = false end
function PlayMode.is_running() return PlayMode.state.running and not PlayMode.state.hold end
function PlayMode.get_role() return PlayMode.state.role or 'dps' end
function PlayMode.get_leader_name() return PlayMode.state.leader_name or PlayMode.get_in_game_party_leader() end

-- Compatibility helpers: leader/follower are derived from the primary Mode.
function PlayMode.is_leader() return Get_Play_Mode and Get_Play_Mode() == 'leader' or false end
function PlayMode.is_follower() return Get_Play_Mode and Get_Play_Mode() == 'follower' or false end
function PlayMode.is_puller() return PlayMode.get_role() == 'puller' end
function PlayMode.is_healer() return PlayMode.get_role() == 'healer' end
function PlayMode.is_buff() return PlayMode.get_role() == 'buff' end
function PlayMode.is_nuker() return PlayMode.get_role() == 'nuke' end
function PlayMode.is_dps() return PlayMode.get_role() == 'dps' end

return PlayMode
