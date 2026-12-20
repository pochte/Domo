-- ============================================================================
-- Logic/Combat/Jobs/CuringLogic.lua
-- Party_Has_WHM, Cure_Bot_Tick (failsafe curing), and Cure_Monitor.
-- ============================================================================
-- NOTE: Get_Party_Member_Job() lives in TrustLogic.lua (party info tracker).
function Party_Has_WHM()
    local party = windower.ffxi.get_party()
    if not party then return false end
    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
        if Get_Party_Member_Job(party[key]) == 'WHM' then
            return true
        end
    end
    return false
end
function Cure_Bot_Tick()
    if not settings.cure_active or not active_profile then return end
    Update_Job_Profile()
    local cure_active = active_profile.cure_bot_active
    if current_job == 'SCH' and active_profile.cure_bot_if_no_whm then
        cure_active = not Party_Has_WHM()
    end
    if cure_active and active_profile.cure_bot_requires_buff then
        cure_active = buffactive[active_profile.cure_bot_requires_buff] and true or false
    end
    -- FAILSAFE CURING
    local failsafe = false
    if not cure_active and active_profile.emergency_cure then
        cure_active = true
        failsafe = true
    end
    if not cure_active then return end
    if pending_cast and os.clock() - pending_cast.sent_at > 10 then
        pending_cast = nil
    end
    if isBusy > 0 or isCasting or pending_cast then return end
    local player = windower.ffxi.get_player()
    if not player then return end
    local party = windower.ffxi.get_party()
    if not party then return end
    local worst_member, worst_hpp = nil, 999
    -- Follow Logic
    -- 20-30y: move/follow closer, then cure.
    -- >30y: ignore them.
    for _, key in ipairs({'p0','p1','p2','p3','p4','p5'}) do
        local m = party[key]
        if m
            and m.hp
            and m.hp > 0
            and m.hpp
            and m.hpp < worst_hpp
            and Party_Member_In_Range(m, 30)
        then
            worst_hpp = m.hpp
            worst_member = m
        end
    end
    local threshold = failsafe
        and (active_profile.emergency_cure_threshold or 25)
        or 75
    if not worst_member or worst_hpp > threshold then return end
    local target_name = worst_member.name
        or (worst_member.mob and worst_member.mob.name)
    if not target_name then return end
    -- hpp can round to 0 while hp > 0; avoid dividing by zero.
    local max_hp = worst_member.hp / (math.max(worst_hpp, 1) / 100)
    local missing_hp = math.floor(max_hp - worst_member.hp)
    if missing_hp <= 0 then return end
    local distance = worst_member.mob and worst_member.mob.distance
        and math.sqrt(worst_member.mob.distance)
        or 999
    -- If they are reachable but outside normal cure range,move toward them. Do not chase anyone beyond 30y.
    if distance > 20 then
        windower.send_command('input /follow "' .. target_name .. '"')
        return
    end
    local target = (target_name == player.name) and '<me>' or target_name
    for _, tier in ipairs(active_profile.cure_tiers or {}) do
        local min_m = tier.min_missing or 0
        local max_m = tier.max_missing or 999999
        if missing_hp >= min_m and missing_hp <= max_m then
            for _, spell_name in ipairs(tier.spells) do
                if Cast_Spell_On(spell_name, target) then
                    if failsafe then
                        windower.add_to_chat(
                            167,
                            '[Domo] Failsafe cure -- ' .. target_name .. ' at ' .. worst_hpp .. '% HP, no healer response'
                        )
                    end
                    windower.send_command('input /follow off')
                    return
                end
            end
            return
        end
    end
end
function Cure_Monitor()
    while Start_Engine do
        Safe_Tick('Cure_Bot_Tick', Cure_Bot_Tick)
        coroutine.sleep(0.5)
    end
end
