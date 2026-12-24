-- HealerLogic: the "Healer" profile (Pharmacy tab).
--
-- ON = if you CAN heal, you heal the people in your party, whatever your job:
--   * Cure spells on any job that has them (main or sub),
--   * Curing Waltz on main or sub DNC (so COR/DNC, THF/DNC, ... heal too),
--   * Magic Fruit / Wild Carrot on BLU.
-- It is a utility: it works with Domo stopped, running, or following (the Follower gate never
-- holds it back), and it does not need //domo start. A job whose own cure bot is already running
-- (Domo started, profile cure bot on) keeps using that for spells so nothing is cast twice;
-- Waltz and BLU healing still come from here.
--   //domo healer            toggle        //domo healer on|off
--   //domo healer threshold  cycle 50 / 60 / 70 / 80 / 90   (or //domo healer 75)
local THRESHOLDS = { 50, 60, 70, 80, 90 }
local SELF_THRESHOLD = 40          -- you only heal yourself when you are in real trouble
local SPELL_RANGE = 20
local WALTZ_RANGE = 6.5
local TICK_GAP = 1.0
local last_tick = 0

-- Bigger holes get bigger cures: { minimum missing HP, spells to try in order }
local CURE_TIERS = {
    { 1500, { 'Cure VI', 'Cure V', 'Cure IV' } },
    { 900,  { 'Cure V', 'Cure IV', 'Cure III' } },
    { 500,  { 'Cure IV', 'Cure III', 'Cure II' } },
    { 250,  { 'Cure III', 'Cure II', 'Cure' } },
    { 0,    { 'Cure II', 'Cure' } },
}
local BLU_HEALS = { 'Magic Fruit', 'Wild Carrot' }
-- { ability, TP cost, minimum missing HP to be worth it }
local WALTZ_TIERS = {
    { 'Curing Waltz V', 800, 1100 },
    { 'Curing Waltz IV', 650, 700 },
    { 'Curing Waltz III', 500, 350 },
    { 'Curing Waltz II', 350, 150 },
    { 'Curing Waltz', 200, 0 },
}
local function Say(msg) windower.add_to_chat(207, '[Domo] ' .. msg) end

function Healer_On()
    return settings and settings.healer_mode and true or false
end
local function Save()
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
end
function Healer_Set(on)
    if not settings then return end
    settings.healer_mode = on and true or false
    Save()
    Say('Healer: ' .. (on and ('ON (heals the party below ' .. Healer_Threshold() .. '%)') or 'OFF'))
end
function Healer_Toggle() Healer_Set(not Healer_On()) end
function Healer_Threshold()
    local v = settings and tonumber(settings.healer_threshold)
    if v and v >= 10 and v <= 99 then return math.floor(v) end
    return 70
end
function Healer_Cycle_Threshold()
    if not settings then return end
    local cur = Healer_Threshold()
    local nxt = THRESHOLDS[1]
    for i, v in ipairs(THRESHOLDS) do
        if v == cur then nxt = THRESHOLDS[(i % #THRESHOLDS) + 1] break end
        if v > cur then nxt = v break end
    end
    settings.healer_threshold = nxt
    Save()
    Say('Healer: heals party members below ' .. nxt .. '% HP.')
end
function Healer_Command(args)
    local a = args and args[2] and string.lower(tostring(args[2])) or ''
    if a == 'on' then Healer_Set(true)
    elseif a == 'off' then Healer_Set(false)
    elseif a == 'threshold' or a == 'level' then Healer_Cycle_Threshold()
    elseif tonumber(a) then
        settings.healer_threshold = math.max(10, math.min(99, math.floor(tonumber(a))))
        Save()
        Say('Healer: heals party members below ' .. Healer_Threshold() .. '% HP.')
    else Healer_Toggle() end
end

local function Has_Job(player, job)
    return player.main_job == job or player.sub_job == job
end
local function Yalms(m)
    if m.mob and type(m.mob.distance) == 'number' then
        return math.sqrt(m.mob.distance)
    end
    return nil
end

local function Heal_Once()
    local player = windower.ffxi.get_player()
    if not player or player.status == 2 or player.status == 3 then return end
    local party = windower.ffxi.get_party()
    if not party then return end
    local threshold = Healer_Threshold()
    local worst, worst_hpp, worst_self
    for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
        local m = party[key]
        if m and m.name and m.hp and m.hp > 0 and m.hpp then
            local is_self = (m.name == player.name)
            local limit = is_self and SELF_THRESHOLD or threshold
            local d = is_self and 0 or Yalms(m)
            if m.hpp <= limit and d and d <= SPELL_RANGE and (not worst_hpp or m.hpp < worst_hpp) then
                worst, worst_hpp, worst_self = m, m.hpp, is_self
            end
        end
    end
    if not worst then return end
    local max_hp = worst.hp / (math.max(worst.hpp, 1) / 100)
    local missing = math.floor(max_hp - worst.hp)
    if missing <= 0 then return end
    local target = worst_self and '<me>' or worst.name
    local how
    -- 1) Cure spells (a running profile cure bot already does this for its own job)
    local own_cure_bot = Start_Engine and settings.cure_active and active_profile
        and (active_profile.cure_bot_active or active_profile.emergency_cure)
    if not own_cure_bot then
        for _, tier in ipairs(CURE_TIERS) do
            if missing >= tier[1] then
                for _, spell in ipairs(tier[2]) do
                    if Cast_Spell_On(spell, target) then how = spell break end
                end
                break
            end
        end
    end
    -- 2) Blue Mage healing spells
    if not how and Has_Job(player, 'BLU') then
        for _, spell in ipairs(BLU_HEALS) do
            if Cast_Spell_On(spell, target) then how = spell break end
        end
    end
    -- 3) Curing Waltz (main or sub DNC), within waltz range
    if not how and Has_Job(player, 'DNC') then
        local d = worst_self and 0 or Yalms(worst)
        local tp = player.vitals and player.vitals.tp or 0
        if d and d <= WALTZ_RANGE then
            for _, w in ipairs(WALTZ_TIERS) do
                if tp >= w[2] and missing >= w[3] and Cast_Ability_On(w[1], target) then
                    how = w[1]
                    break
                end
            end
        end
    end
    if how then
        Say(string.format('Healer: %s on %s (%d%%).', how, worst_self and 'yourself' or worst.name, worst_hpp))
    end
end

function Healer_Tick()
    if not Healer_On() then return end
    local now = os.clock()
    if now - last_tick < TICK_GAP then return end
    last_tick = now
    if (isBusy or 0) > 0 or isCasting or pending_cast then return end
    if Follower_Gate_Bypass then Follower_Gate_Bypass(true) end
    local ok, err = pcall(Heal_Once)
    if Follower_Gate_Bypass then Follower_Gate_Bypass(false) end
    if not ok then error(err, 0) end
end
