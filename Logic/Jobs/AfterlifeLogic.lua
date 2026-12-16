-- AFTERLIFE
-- Hardcoded rules for every job (no profile setup needed):
--
-- 1. RERAISE: if your current main/sub job can cast a Reraise spell, Domo keeps it up
--    (highest tier you can cast first: IV, III, II, I) while Domo is running.
--    Sub WHM or SCH counts.
--
-- 2. DEATH WITH Reraise UP: Domo does not stop when you die; it waits for Reraise.
--
-- 3. AFTER YOU ARE RAISED WITH WEAKNESS:
--      * the trusts you had out before you died are summoned again (party leader / solo)
--      * then Domo waits until Weakness wears off before fighting again:
--          - leader or solo ........ waits
--          - follower, mage job ..... resumes normal logic right away
--          - follower, melee job .... hangs back (no engaging) until Weakness is gone
--      * capped at 20 minutes so a stuck buff can never freeze Domo for good.

local BUFF_WEAKNESS = 1
local BUFF_RERAISE = 113
local RERAISE_SPELLS = { 'Reraise IV', 'Reraise III', 'Reraise II', 'Reraise' }
local MAGE_JOBS = { WHM = true, BLM = true, RDM = true, SCH = true, GEO = true, SMN = true, BLU = true, BRD = true }
local WAIT_MAX_SECONDS = 1200
local CAST_RETRY_SECONDS = 6
local TICK_SECONDS = 0.5

weakness_wait_active = false

local was_dead = false
local had_reraise = false
local last_trusts = {}           -- trust names seen while alive
local weakness_since = nil
local last_cast_try = -99
local cast_fail_streak = 0

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end

local function Has_Buff(player, id)
    if not player or type(player.buffs) ~= 'table' then
        return false
    end
    for _, b in pairs(player.buffs) do
        if b == id then
            return true
        end
    end
    return false
end

-- Learned is not enough: this job (main or sub, at this level) must have the spell.
local function Spell_Accessible(player, spell)
    local levels = spell and spell.levels
    if type(levels) ~= 'table' then
        return true
    end
    local main = player.main_job_id and levels[player.main_job_id]
    local sub = player.sub_job_id and levels[player.sub_job_id]
    if main and (player.main_job_level or 0) >= main then
        return true
    end
    if sub and (player.sub_job_level or 0) >= sub then
        return true
    end
    return false
end

local function Pick_Reraise(player)
    local known = windower.ffxi.get_spells() or {}
    local recasts = windower.ffxi.get_spell_recasts() or {}
    for _, name in ipairs(RERAISE_SPELLS) do
        local ok, spell = pcall(function() return res.spells:with('en', name) end)
        if ok and spell and known[spell.id] and Spell_Accessible(player, spell) then
            local mp = player.vitals and player.vitals.mp or 0
            if (recasts[spell.id] or 0) == 0 and mp >= (spell.mp_cost or 0) then
                return spell
            end
            return nil   -- the best one is on recast / too expensive right now: try again later
        end
    end
    return nil
end

local function Domo_Busy()
    return (isCasting and true) or ((isBusy or 0) > 0) or (pending_cast and true) or false
end

local function Reraise_Upkeep(player, now)
    if not Start_Engine or Has_Buff(player, BUFF_RERAISE) then
        cast_fail_streak = 0
        return
    end
    if player.status ~= 0 or Domo_Busy() then
        return
    end
    local wait = CAST_RETRY_SECONDS * (cast_fail_streak >= 3 and 10 or 1)
    if now - last_cast_try < wait then
        return
    end
    local spell = Pick_Reraise(player)
    if not spell then
        return
    end
    last_cast_try = now
    if Cast_Spell_On and Cast_Spell_On(spell.en, '<me>') then
        cast_fail_streak = 0
        Say(spell.en .. ' (Reraise upkeep)')
    else
        cast_fail_streak = cast_fail_streak + 1
    end
end

-- Trusts that are out right now (names as the party list shows them).
local function Trusts_Out()
    local names = {}
    local party = windower.ffxi.get_party()
    if party then
        for _, key in ipairs({ 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }) do
            local m = party[key]
            if m and m.name and m.mob and m.mob.is_npc then
                names[#names + 1] = m.name
            end
        end
    end
    return names
end

local function Is_Follower()
    return Is_Party_Leader and not Is_Party_Leader()
end

local function Is_Mage(player)
    return MAGE_JOBS[player.main_job or ''] and true or false
end

-- Used by Targeting_Paused(): true while Domo should not start fights because of Weakness.
function Weakness_Pause_Active()
    if not weakness_wait_active then
        return false
    end
    local player = windower.ffxi.get_player()
    if player and Is_Follower() and Is_Mage(player) then
        return false   -- follower mage: normal logic
    end
    return true
end

-- Death_Monitor asks this so a death with Reraise up does not stop Domo.
function Reraise_Pending()
    return was_dead and had_reraise
end

local function On_Revive(player, now)
    local weak = Has_Buff(player, BUFF_WEAKNESS)
    if not weak then
        return
    end
    weakness_wait_active = true
    weakness_since = now
    local follower = Is_Follower()
    if not follower and #last_trusts > 0 and Trust_Summon then
        Say('Raised with Weakness: summoning your trusts again.')
        for _, n in ipairs(last_trusts) do
            Trust_Summon(n, true)
        end
    end
    if follower then
        Say(Is_Mage(player) and 'Raised with Weakness: carrying on as normal (mage follower).'
            or 'Raised with Weakness: hanging back until it wears off.')
    else
        Say('Raised with Weakness: waiting for it to wear off.')
    end
end

local function Tick()
    local player = windower.ffxi.get_player()
    if not player or not player.vitals then
        return
    end
    local now = os.clock()
    local hp = player.vitals.hp or 0
    if hp <= 0 then
        was_dead = true
        return
    end

    -- Alive.
    if was_dead then
        was_dead = false
        On_Revive(player, now)
    end
    had_reraise = Has_Buff(player, BUFF_RERAISE)
    last_trusts = Trusts_Out()

    if weakness_wait_active then
        if not Has_Buff(player, BUFF_WEAKNESS) then
            weakness_wait_active = false
            weakness_since = nil
            Say('Weakness is gone. Back to normal.')
        elseif weakness_since and now - weakness_since > WAIT_MAX_SECONDS then
            weakness_wait_active = false
            weakness_since = nil
            Say('Weakness is still on after 20 minutes. Carrying on anyway.')
        end
    end

    Reraise_Upkeep(player, now)
end

windower.register_event('zone change', function()
    -- Trusts are dismissed on zoning, so do not "resummon" a stale list.
    last_trusts = {}
end)

coroutine.schedule(function()
    while true do
        pcall(Tick)
        coroutine.sleep(TICK_SECONDS)
    end
end, 5)
