-- Roll detection and logging, ported from RollTracker by Balloon
local BatchBJobs = require('Logic/Combat/Jobs/BatchBJobs')
local roll_lucky = {
    ["Allies'"]      = {3, 10}, ["Beast"]        = {4,  8},
    ["Blitzer's"]    = {4,  9}, ["Bolter's"]     = {3,  9},
    ["Caster's"]     = {2,  7}, ["Chaos"]        = {4,  8},
    ["Choral"]       = {2,  6}, ["Companion's"]  = {2, 10},
    ["Corsair's"]    = {5,  9}, ["Courser's"]    = {3,  9},
    ["Dancer's"]     = {3,  7}, ["Drachen"]      = {4,  8},
    ["Evoker's"]     = {5,  9}, ["Fighter's"]    = {5,  9},
    ["Gallant's"]    = {3,  7}, ["Healer's"]     = {3,  7},
    ["Hunter's"]     = {4,  8}, ["Magus's"]      = {2,  6},
    ["Miser's"]      = {5,  7}, ["Monk's"]       = {3,  7},
    ["Naturalist's"] = {3,  7}, ["Ninja"]        = {4,  8},
    ["Puppet"]       = {3,  7}, ["Rogue's"]      = {5,  9},
    ["Runeist's"]    = {4,  8}, ["Samurai"]      = {2,  6},
    ["Scholar's"]    = {2,  6}, ["Tactician's"]  = {5,  8},
    ["Warlock's"]    = {4,  8}, ["Wizard's"]     = {5,  9},
}
local roll_info     = {}
local roll_callback = nil
function rolls_set_callback(fn)
    roll_callback = fn
end
windower.register_event('load', function()
    local names = {
        "Allies'", "Beast", "Blitzer's", "Bolter's", "Caster's", "Chaos", "Choral",
        "Companion's", "Corsair's", "Courser's", "Dancer's", "Drachen", "Evoker's",
        "Fighter's", "Gallant's", "Healer's", "Hunter's", "Magus's", "Miser's",
        "Monk's", "Naturalist's", "Ninja", "Puppet", "Rogue's", "Runeist's",
        "Samurai", "Scholar's", "Tactician's", "Warlock's", "Wizard's",
    }
    for _, name in ipairs(names) do
        local ability = res.job_abilities:with('english', name .. ' Roll')
        if ability then
            roll_info[ability.id] = name
        end
    end
end)
windower.register_event('action', function(act)
    if act.category ~= 6 then return end
    local name = roll_info[act.param]
    if not name then return end
    if not (act.targets and act.targets[1] and act.targets[1].actions and act.targets[1].actions[1]) then return end
    local num = act.targets[1].actions[1].param
    local actor = windower.ffxi.get_mob_by_id(act.actor_id)
    local actor_name = actor and actor.name or 'Unknown'
    local suffix = ''
    if num == 12 then
        suffix = ' [BUST!]'
    elseif num == 11 then
        suffix = ' [Lucky!]'
    elseif roll_lucky[name] then
        if num == roll_lucky[name][1] then
            suffix = ' [Lucky!]'
        elseif num == roll_lucky[name][2] then
            suffix = ' [Unlucky]'
        end
    end
    windower.add_to_chat(2, actor_name .. ': ' .. name .. ' Roll ' .. tostring(num) .. suffix)
    if roll_callback and act.actor_id == windower.ffxi.get_player().id then
        local lucky = roll_lucky[name]
        local is_lucky = num == 11 or (lucky and num == lucky[1])
        roll_callback(name, num, is_lucky)
    end
end)-- COR ROLL DECISIONS
-- Lucky numbers: first value = lucky, second = unlucky (from RollTracker data).
-- Policy (player rules):
--   lucky (or 11)     -> stop
--   unlucky           -> Double-Up
--   lucky-1           -> Snake Eyes if ready, else Double-Up
--   high / near bust  -> leave it (no Double-Up)
--   otherwise low     -> Double-Up
-- Bust (12)           -> stop (nothing to do)
function Rolls_Lucky_Table()
    return roll_lucky
end
-- Returns: 'stop' | 'double' | 'snake' | 'leave'
function Rolls_Decide(name, num)
    num = tonumber(num) or 0
    if num <= 0 then
        return 'stop'
    end
    if num == 12 then
        return 'stop' -- bust
    end
    if num == 11 then
        return 'stop' -- eleven is always lucky
    end
    local pair = name and roll_lucky[name]
    local lucky = pair and pair[1]
    local unlucky = pair and pair[2]
    if lucky and num == lucky then
        return 'stop'
    end
    if unlucky and num == unlucky then
        return 'double'
    end
    if lucky and num == (lucky - 1) then
        return 'snake' -- Snake Eyes if up; caller falls back to double
    end
    -- Near cap: 9+ without being lucky -> leave (don't risk bust)
    if num >= 9 then
        return 'leave'
    end
    -- Low rolls: try to improve
    if num <= 6 then
        return 'double'
    end
    return 'leave'
end
-- Active COR roll state (set when we fire a Phantom Roll).
cor_roll_pending = cor_roll_pending or nil -- { name, t }
local function Can_JA(name)
    if Can_Cast_Ability then
        return Can_Cast_Ability(name)
    end
    return false
end
local function Send_JA(name)
    windower.send_command('input /ja "' .. name .. '" <me>')
    isBusy = (Action_Delay or 2)
end
-- Called from rolls action event for our own rolls.
local function Cor_On_Roll_Result(name, num, is_lucky)
    if name == "Bolter's" and BatchBJobs and BatchBJobs.bolters_oneshot_active then
        if Follower_Gate_Bypass then Follower_Gate_Bypass(true) end
        pcall(CorLogic_BatchB_OnBoltersValue, num)
        if Follower_Gate_Bypass then Follower_Gate_Bypass(false) end
        return
    end
    local decision = Rolls_Decide(name, num)
    if decision == 'stop' or decision == 'leave' then
        cor_roll_pending = nil
        if Debug and Debug.enabled then
            Debug.Log(string.format('COR ROLL %s = %s -> %s', tostring(name), tostring(num), decision))
        end
        return
    end
    -- Small delay so the roll animation settles.
    coroutine.schedule(function()
        if decision == 'snake' and Can_JA('Snake Eye') then
            windower.add_to_chat(207, '[Domo] COR: Snake Eye on ' .. tostring(name) .. ' (' .. tostring(num) .. ')')
            Send_JA('Snake Eye')
            coroutine.schedule(function()
                if Can_JA('Double-Up') then
                    Send_JA('Double-Up')
                end
            end, 1.2)
        elseif Can_JA('Double-Up') then
            windower.add_to_chat(207, '[Domo] COR: Double-Up on ' .. tostring(name) .. ' (' .. tostring(num) .. ')')
            Send_JA('Double-Up')
        end
        cor_roll_pending = nil
    end, 0.8)
end
-- Install callback once.
if not cor_roll_callback_installed then
    rolls_set_callback(Cor_On_Roll_Result)
    cor_roll_callback_installed = true
end
-- Keep preferred Phantom Rolls up (Job Settings roll 1 / roll 2).
function COR_Roll_Tick()
    if current_job ~= 'COR' then
        return false
    end
    if (isBusy or 0) > 0 or isCasting then
        return false
    end
    local player = windower.ffxi.get_player()
    if not player or player.status == 2 or player.status == 3 then
        return false -- dead / cutscene-ish
    end
    local rolls = Job_COR_Roll_Buff_Names and Job_COR_Roll_Buff_Names() or {}
    for _, full in ipairs(rolls) do
        if full and full ~= '' then
            local short = full:gsub('%s*Roll%s*$', '')
            if not (buffactive and buffactive[full]) and Can_JA(full) then
                windower.add_to_chat(207, '[Domo] COR: rolling ' .. full)
                Send_JA(full)
                cor_roll_pending = { name = short, t = os.clock() }
                return true
            end
        end
    end
    return false
end

-- BOLTER'S ROLL (one shot, a utility: works with Domo stopped or running) --------------------
-- Rolls Bolter's, then Double-Ups only if the first number is poor (Double-Up only, never Snake
-- Eye / Crooked Cards). Button in the Job tab, or //domo bolters (works with COR as main or sub).
function CorLogic_BatchB_BoltersOneShot()
    return BatchBJobs.trigger_bolters_oneshot()
end
function CorLogic_BatchB_OnBoltersValue(total)
    return BatchBJobs.on_bolters_roll_value(total)
end
function Domo_Do_Bolters()
    local player = windower.ffxi.get_player()
    if not player or (player.main_job ~= 'COR' and player.sub_job ~= 'COR') then
        windower.add_to_chat(167, "[Domo] Bolter's Roll needs COR as your main or sub job.")
        return false
    end
    if isCasting or (tonumber(isBusy) or 0) > 0 then
        windower.add_to_chat(167, "[Domo] Bolter's Roll skipped: character is busy.")
        return false
    end
    if Follower_Gate_Bypass then Follower_Gate_Bypass(true) end
    local ok, started = pcall(CorLogic_BatchB_BoltersOneShot)
    if Follower_Gate_Bypass then Follower_Gate_Bypass(false) end
    if ok and started then
        windower.add_to_chat(207, "[Domo] COR: Bolter's Roll")
        return true
    end
    windower.add_to_chat(167, "[Domo] Bolter's Roll: Phantom Roll is on recast.")
    return false
end
