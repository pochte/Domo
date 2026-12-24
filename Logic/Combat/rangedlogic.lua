-- ============================================================================
-- BATCH B: Logic/Combat/rangedlogic.lua
-- Purpose:
--   1. Manages WS Mode: 'Ranged' | 'Melee' for RNG and COR.
--   2. Selects COR Ranged WS (Wildfire / Leaden Salute / Last Stand / Trueflight)
--      vs COR Melee WS (Savage Blade), and RNG Ranged vs Melee WS.
--   3. Provides weapon-type sweet-spot distance presets (0.1 yalm precision).
-- ============================================================================
local RangedLogic = {}
RangedLogic.state = {
    ws_mode = 'Ranged', -- 'Ranged' | 'Melee'
}
-- Approximate sweet spots (small/medium mobs)
RangedLogic.SWEET_SPOTS = {
    Throwing = { min = 1.0, max = 3.5, default = 2.5 },
    Gun      = { min = 4.5, max = 6.5, default = 5.5 },
    ShortBow = { min = 7.5, max = 8.6, default = 8.0 },
    Crossbow = { min = 6.0, max = 10.7, default = 8.5 },
    Longbow  = { min = 7.5, max = 11.8, default = 9.5 },
}
local COR_RANGED_PRIORITY = {
    'Leaden Salute',
    'Wildfire',
    'Last Stand',
    'Detonator',
    'Slug Shot',
}
local RNG_RANGED_PRIORITY = {
    'Trueflight',
    'Wildfire',
    'Last Stand',
    "Jishnu's Radiance",
    'Namas Arrow',
    'Coronach',
    'Refulgent Arrow',
    'Sidewinder',
}
local RNG_MELEE_PRIORITY = {
    'Savage Blade',
    'Evisceration',
    'Decimation',
    'True Strike',
}
function RangedLogic.set_ws_mode(mode)
    if not mode then return false end
    local m = mode:lower()
    if m == 'ranged' then
        RangedLogic.state.ws_mode = 'Ranged'
        return true
    elseif m == 'melee' then
        RangedLogic.state.ws_mode = 'Melee'
        return true
    end
    return false
end
function RangedLogic.toggle_ws_mode()
    if RangedLogic.state.ws_mode == 'Ranged' then
        RangedLogic.state.ws_mode = 'Melee'
    else
        RangedLogic.state.ws_mode = 'Ranged'
    end
    return RangedLogic.state.ws_mode
end
function RangedLogic.get_ws_mode()
    return RangedLogic.state.ws_mode
end
local function pick_first_known_ws(ws_list)
    local abilities = windower.ffxi.get_abilities()
    local known_ws = {}
    if abilities and abilities.weapon_skills then
        for _, ws_id in ipairs(abilities.weapon_skills) do
            known_ws[ws_id] = true
        end
    end
    local res_ws = require('resources').weapon_skills
    for _, name in ipairs(ws_list) do
        for id, info in pairs(res_ws) do
            if info.en and info.en:lower() == name:lower() and known_ws[id]
                and (not WS_Is_Available or WS_Is_Available(info.en)) then
                return info.en
            end
        end
    end
    return nil
end
-- Returns the exact WS name to execute for COR or RNG based on Ranged/Melee mode
function RangedLogic.select_ws(job_short, preferred_ranged_ws)
    local job = (job_short or ''):upper()
    if settings and settings.job_ranged_ws_mode then
        RangedLogic.set_ws_mode(settings.job_ranged_ws_mode)
    end
    local mode = RangedLogic.state.ws_mode
    if job == 'COR' then
        if mode == 'Melee' then
            return pick_first_known_ws({ 'Savage Blade' })
        end
        if preferred_ranged_ws and preferred_ranged_ws ~= ''
            and (not WS_Is_Available or WS_Is_Available(preferred_ranged_ws)) then
            return preferred_ranged_ws
        end
        return pick_first_known_ws(COR_RANGED_PRIORITY)
    elseif job == 'RNG' then
        if mode == 'Melee' then
            return pick_first_known_ws(RNG_MELEE_PRIORITY)
        end
        if preferred_ranged_ws and preferred_ranged_ws ~= ''
            and (not WS_Is_Available or WS_Is_Available(preferred_ranged_ws)) then
            return preferred_ranged_ws
        end
        return pick_first_known_ws(RNG_RANGED_PRIORITY)
    end
    return nil
end
function RangedLogic.execute_ws(job_short, preferred_ranged_ws)
    local ws_name = RangedLogic.select_ws(job_short, preferred_ranged_ws)
    if not ws_name then return false end
    windower.send_command('input /ws "' .. ws_name .. '" <t>')
    return true
end
return RangedLogic
