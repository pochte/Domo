-- NPCSUMMON
-- "Summon NPC": brings out your trusts.
--
--   //domo npc            summon (same as the Trusts tab "Summon NPC" button)
--   //domo npc save       remember the trusts that are out now as YOUR trusts
--   //domo npc clear      forget them (back to the default list below)
--   //domo npc list       show what is saved and what would be summoned
--   //domo npc slots <n>  most trusts to summon (default 5; 3 on a new character)
--   //domo npc dismiss    dismiss every trust (UI: Dismiss All)
--   //domo npc lowmp      on/off: swap out mage trusts below 20% MP when idle
--
-- YOUR SAVED TRUSTS COME FIRST AND ARE TAKEN LITERALLY. User preference beats the
-- default: no job rules, no Unity limit, no healer rules. Five healers? Fine.
-- Only trusts you have not learned are skipped. Saved trusts are also summoned
-- each time you start Domo (//domo start).
--
-- DEFAULT LIST (only when nothing is saved), in this order, with these rules:
--   1 Cornelia (if you have her)
--   2 ONE Unity trust: Sylvie (not with a GEO in the party), then Apururu, Pieuje,
--     Yoran-Oran. A Unity trust whose job a real player already has is skipped and
--     the next one is tried.
--   3 Monberaux (if you have him), 4 Koru-Moru (RDM: skipped with a player RDM),
--   5 Cherukiki, 6 Kupipi (skipped with a player RDM/SCH/WHM/GEO, or when the
--     Unity trust already heals), then Joachim, Qultada, Ulmia,
--   and last the other Unity trusts (only if nothing else fits).
--   Only trusts you have learned are used. ("Kuro-Muro" in notes = Koru-Moru.)
local PREFERRED_FILE = windower.addon_path .. 'data/preferred_trusts.txt'
-- Most trusts Domo will ask for (//domo npc slots <n>; a new character may only have 3).
local function Max_Trusts()
    local n = settings and tonumber(settings.trust_slots)
    if n and n >= 1 and n <= 5 then
        return math.floor(n)
    end
    return 5
end
local UNITY = {
    'Aldo', 'Apururu', 'Ayame', 'Flaviria', 'Invincible Shield', 'Jakoh Wahcondalo',
    'Maat', 'Naja Salaheem', 'Pieuje', 'Sylvie', 'Yoran-Oran',
}
-- Unity trusts that heal / support, in the order they are tried after Sylvie.
local UNITY_HEALERS = { 'Apururu', 'Pieuje', 'Yoran-Oran' }
-- Jobs of the trusts Domo is sure about. Unlisted trusts are never swapped out
-- because of a job. Add lines like  ['Name'] = 'JOB'  as needed.
local TRUST_JOBS = {
    ['Kupipi'] = 'WHM', ['Cherukiki'] = 'WHM', ['Apururu'] = 'WHM', ['Pieuje'] = 'WHM',
    ['Koru-Moru'] = 'RDM', ['Sylvie'] = 'GEO',
    ['Joachim'] = 'BRD', ['Ulmia'] = 'BRD', ['Qultada'] = 'COR',
    ['Maat'] = 'MNK', ['Ayame'] = 'SAM',
}
local ALIASES = { ['kuro-muro'] = 'Koru-Moru' }
local PARTY_KEYS = { 'p0', 'p1', 'p2', 'p3', 'p4', 'p5' }
local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end
local function Note(msg)
    windower.add_to_chat(207, '[Domo] ' .. msg)
end
local function Lower(s)
    return string.lower(tostring(s or ''))
end
local function Is_Unity(name)
    for _, n in ipairs(UNITY) do
        if Lower(n) == Lower(name) then
            return true
        end
    end
    return false
end
local function Is_Unity_Healer(name)
    if Lower(name) == 'sylvie' then
        return true
    end
    for _, n in ipairs(UNITY_HEALERS) do
        if Lower(n) == Lower(name) then
            return true
        end
    end
    return false
end
-- SAVED LIST        -
local function Load_Preferred()
    local list = {}
    local f = io.open(PREFERRED_FILE, 'r')
    if f then
        for line in f:lines() do
            line = line:gsub('^%s+', ''):gsub('%s+$', '')
            if line ~= '' and line:sub(1, 1) ~= '#' then
                list[#list + 1] = line
            end
        end
        f:close()
    end
    return list
end
local function Save_Preferred(list)
    local f = io.open(PREFERRED_FILE, 'w')
    if not f then
        windower.add_to_chat(167, "[Domo] Couldn't write data/preferred_trusts.txt.")
        return false
    end
    f:write('# Preferred trusts (one per line, in summon order). Written by //domo npc save.\n')
    for _, n in ipairs(list) do
        f:write(n .. '\n')
    end
    f:close()
    return true
end
-- PARTY         --
-- Returns: number of real players, set of their main jobs, list of trust names
-- that are out now (party-list names).
local function Read_Party()
    local party = windower.ffxi.get_party()
    local humans, jobs, trusts = 0, {}, {}
    if not party then
        return humans, jobs, trusts
    end
    for _, key in ipairs(PARTY_KEYS) do
        local m = party[key]
        if m and m.name then
            if m.mob and m.mob.is_npc then
                trusts[#trusts + 1] = m.name
            else
                humans = humans + 1
                local job = Get_Party_Member_Job and Get_Party_Member_Job(m)
                if job then
                    jobs[job] = true
                end
            end
        end
    end
    return humans, jobs, trusts
end
-- PLAN         ---
local function Resolve(name)
    name = ALIASES[Lower(name)] or name
    local spell = Find_Trust_Spell and Find_Trust_Spell(name)
    if not spell then
        return nil
    end
    local party_name = spell.party_name or spell.en
    local short = party_name
    return { spell = spell, name = short }
end
local function Default_Sequence(jobs)
    local seq = { 'Cornelia' }
    local used = { sylvie = true }
    if not jobs.GEO then
        seq[#seq + 1] = 'Sylvie'
    end
    for _, n in ipairs(UNITY_HEALERS) do
        seq[#seq + 1] = n
        used[Lower(n)] = true
    end
    for _, n in ipairs({ 'Monberaux', 'Koru-Moru', 'Cherukiki', 'Kupipi', 'Joachim', 'Qultada', 'Ulmia' }) do
        seq[#seq + 1] = n
    end
    -- The other Unity trusts only fill what is left (one can be out at a time).
    for _, n in ipairs(UNITY) do
        if not used[Lower(n)] then
            seq[#seq + 1] = n
        end
    end
    return seq
end
-- Your saved trusts: taken as they are. Only unlearned ones are skipped.
local function Plan_Saved(saved)
    local humans, _, out_now = Read_Party()
    local cap = math.min(Max_Trusts(), 6 - humans)
    local out_set = {}
    for _, n in ipairs(out_now) do
        out_set[Lower(n)] = true
    end
    local total = #out_now
    local summon, notes = {}, {}
    for _, n in ipairs(saved) do
        if total >= cap then
            break
        end
        local r = Resolve(n)
        if not r then
            notes[#notes + 1] = 'Unknown trust name in your saved list: ' .. n
        elseif not out_set[Lower(r.name)] then
            if Trust_Spell_Known and not Trust_Spell_Known(r.spell) then
                notes[#notes + 1] = 'Skipped ' .. r.name .. ': you have not learned it.'
            else
                summon[#summon + 1] = r
                total = total + 1
            end
        end
    end
    return summon, notes, { humans = humans, cap = cap, out = #out_now, target = cap }
end
-- The default list (nothing saved). Returns: trusts to summon (in order), notes
-- (why things were skipped), summary.
local function Make_Plan_Default()
    local humans, jobs, out_now = Read_Party()
    local cap = math.min(Max_Trusts(), 6 - humans)
    local target = cap
    local out_set = {}
    local have_unity, healer_covered = false, false
    for _, n in ipairs(out_now) do
        out_set[Lower(n)] = true
        if Is_Unity(n) then have_unity = true end
        if Is_Unity_Healer(n) then healer_covered = true end
    end
    local chosen, chosen_set, notes = {}, {}, {}
    local healer_job_here = jobs.RDM or jobs.SCH or jobs.WHM or jobs.GEO
    local function Consider(name)
        local r = Resolve(name)
        if not r then
            return false
        end
        local key = Lower(r.name)
        if chosen_set[key] then
            return false
        end
        if Trust_Spell_Known and not Trust_Spell_Known(r.spell) then
            return false   -- not learned: just move on
        end
        local job = TRUST_JOBS[r.name]
        if job and jobs[job] then
            notes[#notes + 1] = 'Skipped ' .. r.name .. ': a ' .. job .. ' is in the party.'
            return false
        end
        if Lower(r.name) == 'sylvie' and jobs.GEO then
            notes[#notes + 1] = 'Skipped Sylvie: a GEO is in the party.'
            return false
        end
        if Is_Unity(r.name) and have_unity then
            return false   -- only one Unity trust at a time
        end
        if (Lower(r.name) == 'cherukiki' or Lower(r.name) == 'kupipi') then
            if healer_job_here then
                notes[#notes + 1] = 'Skipped ' .. r.name .. ': a player is RDM/SCH/WHM/GEO.'
                return false
            end
            if healer_covered then
                notes[#notes + 1] = 'Skipped ' .. r.name .. ': your Unity trust already heals.'
                return false
            end
        end
        chosen[#chosen + 1] = r
        chosen_set[key] = true
        if Is_Unity(r.name) then
            have_unity = true
            if Is_Unity_Healer(r.name) then
                healer_covered = true
            end
        end
        return true
    end
    -- Trusts already out count as chosen so rules see them (and are not re-summoned).
    for _, n in ipairs(out_now) do
        local r = Resolve(n)
        if r then
            chosen[#chosen + 1] = r
            chosen_set[Lower(r.name)] = true
        end
    end
    local want_total = target
    local function Full()
        return #chosen >= want_total
    end
    for _, n in ipairs(Default_Sequence(jobs)) do
        if Full() then break end
        Consider(n)
    end
    local summon = {}
    for _, r in ipairs(chosen) do
        if not out_set[Lower(r.name)] then
            summon[#summon + 1] = r
        end
    end
    return summon, notes, { humans = humans, cap = cap, out = #out_now, target = target }
end
-- COMMANDS        ---
local function Make_Plan(saved)
    if saved and #saved > 0 then
        return Plan_Saved(saved)
    end
    return Make_Plan_Default()
end
local function Run_Summon(quiet)
    if Is_Party_Leader and not Is_Party_Leader() then
        if not quiet then
            Say('Only the party leader can summon NPCs.')
        end
        return false
    end
    local saved = Load_Preferred()
    local summon, notes, info = Make_Plan(#saved > 0 and saved or nil)
    for _, n in ipairs(notes) do
        Note(n)
    end
    if #summon == 0 then
        if not quiet then
            Say('Summon NPC: nothing to add (your trusts are out, or no more fit).')
        end
        return true
    end
    local names = {}
    for _, r in ipairs(summon) do
        names[#names + 1] = r.name
    end
    Say('Summon NPC: ' .. table.concat(names, ', '))
    for _, r in ipairs(summon) do
        if Trust_Summon then
            Trust_Summon(r.spell.en, true)
        end
    end
    return true
end
function Npc_Save()
    local _, _, out_now = Read_Party()
    if #out_now == 0 then
        Say('No trusts are out. Summon the ones you want first, then save.')
        return false
    end
    if Save_Preferred(out_now) then
        Say('Saved ' .. #out_now .. ' preferred trusts: ' .. table.concat(out_now, ', ')
            .. '. Domo summons them each time you start it (//domo npc clear to forget).')
        return true
    end
    return false
end
function Npc_Clear()
    Save_Preferred({})
    Say('Preferred trusts cleared. Summon NPC now uses the default list.')
end
function Npc_List()
    local saved = Load_Preferred()
    if #saved > 0 then
        Say('Preferred trusts: ' .. table.concat(saved, ', '))
    else
        Say('No preferred trusts saved (using the default list).')
    end
    local summon, notes = Make_Plan(#saved > 0 and saved or nil)
    local names = {}
    for _, r in ipairs(summon) do
        names[#names + 1] = r.name
    end
    Say('Would summon now: ' .. (#names > 0 and table.concat(names, ', ') or '(nothing)'))
    for _, n in ipairs(notes) do
        Note(n)
    end
end
-- DISMISS ALL        -
function Npc_Dismiss_All()
    if Is_Party_Leader and not Is_Party_Leader() then
        Say('Only the party leader can dismiss trusts.')
        return false
    end
    local _, _, out_now = Read_Party()
    if #out_now == 0 then
        Say('No trusts are out.')
        return false
    end
    -- Forget everything first so nothing brings them straight back.
    tracked_trusts = {}
    trust_manual_queue = {}
    Say('Dismissing: ' .. table.concat(out_now, ', '))
    coroutine.schedule(function()
        for _, n in ipairs(out_now) do
            windower.send_command('input /retr ' .. n)
            coroutine.sleep(1.2)
        end
    end, 0)
    return true
end
-- LOW MP SWAP        -
-- With this ON, an idle mage trust under 20% MP is dismissed and the same trust
-- is summoned again (a fresh trust has full MP). Only trusts that really use MP
-- count: mage jobs below, plus a few named ones. Qultada (a Corsair) never counts.
local LOW_MP_PERCENT = 20
local MAGE_JOBS = { WHM = true, BLM = true, RDM = true, SCH = true, GEO = true, SMN = true, BLU = true }
local MAGE_EXTRA = {
    ['yoran-oran'] = true, ['monberaux'] = true, ['shantotto'] = true, ['shantotto ii'] = true,
    ['ajido-marujido'] = true, ['karaha-baruha'] = true, ['mihli aliapoh'] = true,
    ['ferreous coffin'] = true, ['ygnas'] = true,
}
local NOT_MAGE = { ['qultada'] = true }
function Is_Mage_Trust(name)
    local key = Lower(name)
    if NOT_MAGE[key] then
        return false
    end
    for n, job in pairs(TRUST_JOBS) do
        if Lower(n) == key then
            return MAGE_JOBS[job] and true or false
        end
    end
    return MAGE_EXTRA[key] and true or false
end
function Npc_LowMp_On()
    return settings and settings.trust_lowmp and true or false
end
function Npc_LowMp_Set(on)
    if not settings then
        return
    end
    settings.trust_lowmp = on and true or false
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    end
    if on then
        Say('Low MP swap ON: idle mage trusts under ' .. LOW_MP_PERCENT .. '% MP are dismissed and resummoned.')
    else
        Say('Low MP swap OFF.')
    end
end
local lowmp_last = {}   -- trust name -> os.clock() of its last swap
local function Swap_Trust(name)
    local r = Resolve(name)
    Say(name .. ' is low on MP: dismissing and restoring the same trust.')
    -- Keep the trust in tracked_trusts: that list is the desired roster, not
    -- merely the currently visible party. Removing it here prevented the
    -- running Trust_Tick from noticing the missing trust and restoring it.
    tracked_trusts = tracked_trusts or {}
    trust_recovery_pending = trust_recovery_pending or {}
    trust_recovery_pending[name] = true
    trust_recovery_paused = true
    trust_resummon_last = trust_resummon_last or {}
    trust_resummon_last[name] = nil
    windower.send_command('input /retr ' .. name)
    if not Start_Engine and r and Trust_Summon then
        -- When Domo is stopped, queue the same trust through the manual
        -- summon path. While running, Trust_Tick owns recovery and will
        -- resummon the still-tracked trust after the dismissal completes.
        coroutine.schedule(function()
            coroutine.sleep(1.2)
            Trust_Summon(r.spell.en, true)
        end, 0)
    end
end
local function LowMp_Tick()
    if not Npc_LowMp_On() then
        return
    end
    local player = windower.ffxi.get_player()
    if not player or player.status ~= 0 then
        return   -- idle only
    end
    if isCasting or (isBusy or 0) > 0 or pending_cast then
        return
    end
    -- Only between fights: nobody (you, the party or the trusts) may be fighting.
    if Party_In_Combat and Party_In_Combat() then
        return
    end
    if Is_Party_Leader and not Is_Party_Leader() then
        return
    end
    if trust_manual_queue and next(trust_manual_queue) ~= nil then
        return   -- a summon is already in progress
    end
    local party = windower.ffxi.get_party()
    if not party then
        return
    end
    local now = os.clock()
    for _, key in ipairs(PARTY_KEYS) do
        local m = party[key]
        if m and m.name and m.mob and m.mob.is_npc and type(m.mpp) == 'number'
            and m.mpp < LOW_MP_PERCENT and (m.hpp or 100) > 0
            and Is_Mage_Trust(m.name)
            and now - (lowmp_last[m.name] or -999) > 90 then
            lowmp_last[m.name] = now
            Swap_Trust(m.name)
            return   -- one trust per check
        end
    end
end
coroutine.schedule(function()
    while true do
        coroutine.sleep(2)
        pcall(LowMp_Tick)
    end
end, 6)
function Npc_Command(raw_args)
    local sub = raw_args[2] and Lower(raw_args[2])
    if not sub or sub == 'summon' or sub == 'go' then
        Run_Summon(false)
    elseif sub == 'save' then
        Npc_Save()
    elseif sub == 'clear' then
        Npc_Clear()
    elseif sub == 'list' then
        Npc_List()
    elseif sub == 'dismiss' then
        Npc_Dismiss_All()
    elseif sub == 'lowmp' then
        local want = raw_args[3] and Lower(raw_args[3])
        if want == 'on' then
            Npc_LowMp_Set(true)
        elseif want == 'off' then
            Npc_LowMp_Set(false)
        else
            Npc_LowMp_Set(not Npc_LowMp_On())
        end
    elseif sub == 'slots' then
        local n = tonumber(raw_args[3])
        if not n or n < 1 or n > 5 then
            Say('Trust slots in use: ' .. Max_Trusts() .. '. Set with //domo npc slots <1-5>.')
        else
            settings.trust_slots = math.floor(n)
            if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
            Say('Domo will summon at most ' .. math.floor(n) .. ' trusts.')
        end
    else
        Say('//domo npc | npc save | npc clear | npc list | npc slots <1-5> | npc dismiss | npc lowmp [on|off]')
    end
end
-- Called when Domo starts: bring out saved preferred trusts (only if you saved some).
function Trust_Preferred_Auto()
    if #Load_Preferred() == 0 then
        return
    end
    coroutine.schedule(function()
        coroutine.sleep(2)   -- let the party list settle after the start
        pcall(Run_Summon, true)
    end, 0)
end
