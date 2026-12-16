local PlayMode = {}

PlayMode.VALID_ROLES = {
    leader   = true,
    follower = true,
    puller   = true,
    healer   = true,
}

PlayMode.state = {
    running     = false,
    hold        = false,
    role        = 'leader', -- 'leader' | 'follower' | 'puller' | 'healer'
    leader_name = nil,
    role_locked = false,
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
            if self_p and self_p.id == leader_id then
                return self_p.name
            end
        end
    end
    return PlayMode.get_self_name()
end

function PlayMode.sync_party_leader(force)
    if PlayMode.state.role_locked and not force then
        return
    end
    local self_name = PlayMode.get_self_name()
    local ig_leader = PlayMode.get_in_game_party_leader()
    if not self_name or not ig_leader then return end

    PlayMode.state.leader_name = ig_leader
    if ig_leader:lower() == self_name:lower() then
        PlayMode.state.role = 'leader'
    elseif PlayMode.state.role == 'leader' then
        PlayMode.state.role = 'follower'
    end
end

function PlayMode.set_role(new_role, lock)
    if not new_role then return false end
    local r = new_role:lower()
    if not PlayMode.VALID_ROLES[r] then return false end

    PlayMode.state.role = r
    if lock ~= nil then
        PlayMode.state.role_locked = lock
    else
        PlayMode.state.role_locked = true
    end

    if r == 'leader' then
        PlayMode.state.leader_name = PlayMode.get_self_name()
    end
    return true
end

function PlayMode.cycle_role()
    local order = { 'leader', 'follower', 'puller', 'healer' }
    local current = PlayMode.state.role or 'leader'
    local next_role = 'leader'
    for i, r in ipairs(order) do
        if r == current then
            next_role = order[(i % #order) + 1]
            break
        end
    end
    PlayMode.set_role(next_role, true)
    return next_role
end

function PlayMode.set_leader(target_name)
    local clean = normalize_name(target_name)
    if not clean then return false end

    PlayMode.state.leader_name = clean
    PlayMode.state.role_locked = true

    local self_name = PlayMode.get_self_name()
    if self_name and clean:lower() == self_name:lower() then
        PlayMode.state.role = 'leader'
    elseif PlayMode.state.role == 'leader' then
        PlayMode.state.role = 'follower'
    end
    return true
end

-- Start / Stop / Hold NEVER alter role or leader_name
function PlayMode.start()
    PlayMode.state.running = true
    PlayMode.state.hold = false
end

function PlayMode.stop()
    PlayMode.state.running = false
    PlayMode.state.hold = false
end

function PlayMode.hold()
    PlayMode.state.hold = true
end

function PlayMode.resume()
    PlayMode.state.hold = false
end

function PlayMode.is_running()
    return PlayMode.state.running and not PlayMode.state.hold
end

function PlayMode.get_role()
    return PlayMode.state.role or 'leader'
end

function PlayMode.get_leader_name()
    return PlayMode.state.leader_name or PlayMode.get_in_game_party_leader()
end

function PlayMode.is_leader()
    return PlayMode.get_role() == 'leader'
end

function PlayMode.is_follower()
    return PlayMode.get_role() == 'follower'
end

function PlayMode.is_puller()
    return PlayMode.get_role() == 'puller'
end

function PlayMode.is_healer()
    return PlayMode.get_role() == 'healer'
end

return PlayMode
