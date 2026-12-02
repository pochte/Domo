-- THF LOGIC
-- TH Mode: Feint -> Sneak Attack -> Trick Attack -> WS (GearSwap handles gear).
-- Mug when HP < 50%. Sub /DNC self-Waltz only while HP is falling.

local th_seq_until = 0
local th_seq_step = 0
local last_hpp = nil
local hpp_falling_until = 0
local mug_last = 0
local waltz_last = 0

local WALTZ_TIERS = {
    'Curing Waltz V', 'Curing Waltz IV', 'Curing Waltz III',
    'Curing Waltz II', 'Curing Waltz',
}

local function Is_THF()
    local p = windower.ffxi.get_player()
    return p and p.main_job == 'THF'
end

local function Sub_DNC()
    local p = windower.ffxi.get_player()
    return p and p.sub_job == 'DNC'
end

function Job_THF_TH_Mode()
    if not settings then return false end
    return settings.job_thf_th_mode and true or false
end

function Job_THF_Toggle_TH_Mode()
    if not settings then return false end
    settings.job_thf_th_mode = not settings.job_thf_th_mode
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end
    return settings.job_thf_th_mode
end

-- Track HP falling over a short window.
local function Update_Hpp_Falling(hpp)
    if type(hpp) ~= 'number' then return false end
    if last_hpp and hpp < last_hpp - 0.5 then
        hpp_falling_until = os.clock() + 8
    end
    last_hpp = hpp
    return os.clock() < hpp_falling_until
end

-- Emergency self-Waltz: only while HP is actively falling (else leave to healer).
local function Try_THF_Waltz(player)
    if not Sub_DNC() then return false end
    if not player or not player.vitals then return false end
    local hpp = player.vitals.hpp or 100
    local falling = Update_Hpp_Falling(hpp)
    if not falling then return false end
    if hpp > 55 then return false end
    if os.clock() - (waltz_last or 0) < 6 then return false end
    if not Can_Cast_Ability then return false end
    for _, name in ipairs(WALTZ_TIERS) do
        if Can_Cast_Ability(name) then
            waltz_last = os.clock()
            windower.send_command('input /ja "' .. name .. '" <me>')
            isBusy = math.max(isBusy or 0, 2)
            return true
        end
    end
    return false
end

local function Try_Mug(player, target)
    if not player or not target then return false end
    local hpp = player.vitals and player.vitals.hpp or 100
    if hpp >= 50 then return false end
    if os.clock() - (mug_last or 0) < 12 then return false end
    if not Can_Cast_Ability or not Can_Cast_Ability('Mug') then return false end
    mug_last = os.clock()
    windower.send_command('input /ja "Mug" <t>')
    isBusy = math.max(isBusy or 0, 1)
    return true
end

-- TH proc opener before a weaponskill.
-- Returns true if it spent the tick on a JA (caller should not WS yet).
function Try_THF_TH_Proc(player, target)
    if not Is_THF() or not Job_THF_TH_Mode() then return false end
    if not player or player.status ~= 1 or not target then return false end
    if (player.vitals and player.vitals.tp or 0) < 1000 then return false end
    if isCasting or (isBusy or 0) > 0 then return false end

    local function ready(name)
        return Can_Cast_Ability and Can_Cast_Ability(name)
    end
    local function ja(name, tgt)
        windower.send_command('input /ja "' .. name .. '" ' .. (tgt or '<t>'))
        isBusy = math.max(isBusy or 0, 1)
        return true
    end

    -- Feint on enemy, SA/TA on self, then WS next tick (GearSwap swaps TH gear).
    if ready('Feint') then
        return ja('Feint', '<t>')
    end
    if ready('Sneak Attack') then
        return ja('Sneak Attack', '<me>')
    end
    if ready('Trick Attack') then
        return ja('Trick Attack', '<me>')
    end
    return false
end

-- Called from Combat() for THF support actions.
function Try_THF_Actions(target)
    if not Is_THF() then return false end
    local player = windower.ffxi.get_player()
    if not player or player.status ~= 1 then return false end
    if Try_THF_Waltz(player) then return true end
    if Try_Mug(player, target) then return true end
    if Try_THF_TH_Proc(player, target) then return true end
    return false
end
