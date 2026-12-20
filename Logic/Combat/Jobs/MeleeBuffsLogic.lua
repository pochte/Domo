-- ============================================================================
-- Logic/Combat/Jobs/MeleeBuffsLogic.lua
-- Consolidated melee damage-boosting Job Ability helper for Domo.
-- Checks both main_job and sub_job, respects ability availability / recasts /
-- buff conflicts (e.g., Hasso vs Seigan), and exposes clean helpers for
-- job modules (WAR, SAM, DNC, DRG, THF, MNK, COR, RUN, etc.).
-- ============================================================================

local res = require('resources')

MELEE_JA_BUFFS = MELEE_JA_BUFFS or {
    -- Warrior (main or sub)
    { ja = 'Berserk',        buff = 'Berserk',        jobs = { WAR = true },                recast_id = 1 },
    { ja = 'Warcry',         buff = 'Warcry',         jobs = { WAR = true },                recast_id = 2 },
    { ja = 'Aggressor',      buff = 'Aggressor',      jobs = { WAR = true },                recast_id = 4 },
    { ja = 'Restraint',      buff = 'Restraint',      jobs = { WAR = true, main_only = true }, recast_id = nil },
    { ja = 'Blood Rage',     buff = 'Blood Rage',     jobs = { WAR = true, main_only = true }, recast_id = nil },

    -- Samurai (main or sub)
    { ja = 'Hasso',          buff = 'Hasso',          jobs = { SAM = true },                recast_id = nil, conflicts = { 'Seigan' }, two_handed_only = true },
    { ja = 'Meditate',       buff = nil,              jobs = { SAM = true },                recast_id = nil },
    { ja = 'Sekkanoki',      buff = 'Sekkanoki',      jobs = { SAM = true, main_only = true }, recast_id = nil },

    -- Dancer (main or sub)
    { ja = 'Haste Samba',    buff = 'Haste Samba',    jobs = { DNC = true },                recast_id = nil },
    { ja = 'Climactic Flourish', buff = 'Climactic Flourish', jobs = { DNC = true, main_only = true }, recast_id = nil },
    { ja = 'Striking Flourish',  buff = 'Striking Flourish',  jobs = { DNC = true, main_only = true }, recast_id = nil },
    { ja = 'Ternary Flourish',   buff = 'Ternary Flourish',   jobs = { DNC = true, main_only = true }, recast_id = nil },

    -- Dragoon (main or sub; note: DRG does NOT grant Hasso)
    { ja = 'Jump',           buff = nil,              jobs = { DRG = true, main_only = true }, recast_id = nil },
    { ja = 'High Jump',      buff = nil,              jobs = { DRG = true, main_only = true }, recast_id = nil },
    { ja = 'Spirit Link',    buff = nil,              jobs = { DRG = true, main_only = true }, recast_id = nil },

    -- Thief (main or sub)
    { ja = 'Sneak Attack',   buff = 'Sneak Attack',   jobs = { THF = true },                recast_id = nil },
    { ja = 'Trick Attack',   buff = 'Trick Attack',   jobs = { THF = true },                recast_id = nil },

    -- Monk (main or sub)
    { ja = 'Focus',          buff = 'Focus',          jobs = { MNK = true },                recast_id = nil },
    { ja = 'Impetus',        buff = 'Impetus',        jobs = { MNK = true, main_only = true }, recast_id = nil },

    -- Corsair (main)
    { ja = 'Triple Shot',    buff = 'Triple Shot',    jobs = { COR = true, main_only = true }, recast_id = nil },

    -- Rune Fencer (main or sub)
    { ja = 'Swordplay',      buff = 'Swordplay',      jobs = { RUN = true },                recast_id = nil },
}

local melee_last_ja_at = {}

local function has_buff(buff_name)
    if not buff_name or not buffactive then return false end
    if buffactive[buff_name] then return true end
    local res_buff = res and res.buffs and res.buffs:with('en', buff_name)
    return res_buff and buffactive[res_buff.id] ~= nil or false
end

local function ja_available(entry, player)
    if not player or not entry or not entry.jobs then return false end
    local main_ok = entry.jobs[player.main_job] == true
    local sub_ok  = (not entry.jobs.main_only) and (entry.jobs[player.sub_job] == true)
    if not (main_ok or sub_ok) then return false end

    local abils = windower.ffxi.get_abilities()
    if type(abils) ~= 'table' or type(abils.job_abilities) ~= 'table' then
        return false
    end
    local ja_res = res and res.job_abilities and res.job_abilities:with('en', entry.ja)
    if not ja_res then return false end

    local known = false
    for _, id in ipairs(abils.job_abilities) do
        if id == ja_res.id then
            known = true
            break
        end
    end
    if not known then return false end

    local recasts = windower.ffxi.get_ability_recasts() or {}
    local recast_id = entry.recast_id or ja_res.recast_id
    if recast_id and (recasts[recast_id] or 0) > 0 then
        return false
    end

    if entry.buff and has_buff(entry.buff) then
        return false
    end

    if entry.conflicts then
        for _, c_buff in ipairs(entry.conflicts) do
            if has_buff(c_buff) then
                return false
            end
        end
    end

    if entry.two_handed_only then
        local eq = windower.ffxi.get_items().equipment or {}
        -- If sub weapon is equipped, player is dual-wielding / 1H, not 2H
        if eq.sub and eq.sub ~= 0 then
            return false
        end
    end

    return true
end

function MeleeBuffs_Tick()
    if not Start_Engine then return end
    if isCasting or (isBusy or 0) > 0 or pending_cast then return end
    if Follower_Idle and Follower_Idle() then return end
    if Weakness_Pause_Active and Weakness_Pause_Active() then return end

    local player = windower.ffxi.get_player()
    if not player or player.status ~= 1 then return end -- engaged only

    local now = os.clock()
    for _, entry in ipairs(MELEE_JA_BUFFS) do
        if ja_available(entry, player) then
            local last = melee_last_ja_at[entry.ja] or 0
            if now - last >= 2.5 then
                melee_last_ja_at[entry.ja] = now
                local target = (entry.ja == 'Sneak Attack' or entry.ja == 'Trick Attack') and '<me>' or '<me>'
                windower.send_command(string.format('input /ja "%s" %s', entry.ja, target))
                return
            end
        end
    end
end
