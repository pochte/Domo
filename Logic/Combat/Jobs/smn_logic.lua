-- SMN LOGIC (loaded on SMN only, see Load_Profile_Logic in Domo.lua)
-- Everything SMN-specific lives here: avatar rotation, wards, rage pacts,
-- Avatar's Favor, Elemental Siphon. Gear is GearSwap's job, not ours.
--
-- Called once per Buff_Tick via SMN_Tick(); returns true if it did something
-- (so Buff_Tick stops for this tick). Emergency cure is NOT here: it runs from
-- Cure_Bot_Tick using emergency_cure in Profiles/SMN.lua, same as RDM.

-- The Job-tab avatar is the fallback summon, not a forced combat priority.
-- Domo first maintains the rotating Blood Pact: Ward buffs, then returns to
-- the selected avatar when there are no maintenance wards due.

-- Maintenance wards are refreshed by elapsed time rather than buff icons,
-- because some share icons with other effects. The three established core
-- buffs are kept in the same priority order as the original SMN implementation.
local WARDS = {
    { name = 'Hastega II',       avatar = 'Garuda', refresh_at = 165 },
    { name = 'Crystal Blessing', avatar = 'Shiva',  refresh_at = 165 },
    { name = 'Crimson Howl',     avatar = 'Ifrit',  refresh_at = 50  },
}
local WARD_SWAP_MAX_RECAST = 8

-- Combat Ward pacts per avatar (used when Ward recast == 0 and no refresh ward is due).
local WARD_PACTS = {
    Ifrit         = { 'Crimson Howl' },
    Garuda        = { 'Hastega II', 'Aerial Armor', 'Fleet Wind', 'Whispering Wind' },
    Shiva         = { 'Crystal Blessing', 'Diamond Storm' },
    Titan         = { 'Earthen Armor' },
    Ramuh         = { 'Shock Squall' },
    Leviathan     = { 'Soothing Current', 'Spring Water' },
    Fenrir        = { 'Ecliptic Growl', 'Heavenward Howl' },
    Diabolos      = { 'Dream Shroud', 'Noctoshield' },
    ['Cait Sith'] = { 'Reraise II', 'Raise II' },
    Carbuncle     = { 'Glittering Ruby', 'Healing Ruby II' },
    Siren         = { "Wind's Blessing" },
}

-- General-purpose highest-damage Rage priorities per avatar (not level order).
-- First learned + affordable pact wins. Damage is target/resistance/TP/gear
-- dependent, so the strongest broadly useful pact is first, with alternatives
-- retained for cases where it is unavailable or unsuitable.
-- (Two-hour pacts like Inferno / Earthen Fury are deliberately left out.)
local RAGE = {
    Ifrit         = { 'Flaming Crush', 'Conflag Strike', 'Meteor Strike', 'Fire IV', 'Double Punch', 'Burning Strike', 'Fire II', 'Punch' },
    Garuda        = { 'Predator Claws', 'Wind Blade', 'Aero IV', 'Aero II', 'Claw' },
    Shiva         = { 'Rush', 'Heavenly Strike', 'Blizzard IV', 'Double Slap', 'Blizzard II', 'Axe Kick' },
    Titan         = { 'Mountain Buster', 'Crag Throw', 'Geocrush', 'Stone IV', 'Megalith Throw', 'Rock Buster', 'Stone II', 'Rock Throw' },
    Ramuh         = { 'Volt Strike', 'Chaotic Strike', 'Thunderstorm', 'Thunder IV', 'Thunderspark', 'Thunder II', 'Shock Strike' },
    Leviathan     = { 'Spinning Dive', 'Grand Fall', 'Water IV', 'Tail Whip', 'Water II', 'Barracuda Dive' },
    Fenrir        = { 'Eclipse Bite', 'Impact', 'Lunar Bay', 'Crescent Fang', 'Moonlit Charge' },
    Diabolos      = { 'Night Terror', 'Blindside', 'Nether Blast', 'Camisado' },
    ['Cait Sith'] = { 'Regal Gash', 'Level ? Holy', 'Regal Scratch' },
    Carbuncle     = { 'Holy Mist', 'Meteorite', 'Poison Nails' },
    Siren         = { 'Hysteric Assault', 'Sonic Buffet', 'Tornado II', 'Roundhouse', 'Welt' },
}

local function Default_Avatar()
    if Job_SMN_Avatar then
        local selected = Job_SMN_Avatar()
        if selected and selected ~= '' then return selected end
    end
    return 'Garuda'
end

-- Elemental Siphon only works on an ELEMENTAL SPIRIT (not an avatar), so the
-- siphon routine swaps to the spirit that matches the day, siphons, then the
-- normal logic resummons the home avatar.
local SIPHON_MP_PERCENT = 70
local DAY_SPIRIT = {
    [0] = 'Fire Spirit',    [1] = 'Earth Spirit',   [2] = 'Water Spirit',  [3] = 'Air Spirit',
    [4] = 'Ice Spirit',     [5] = 'Thunder Spirit', [6] = 'Light Spirit',  [7] = 'Dark Spirit',
}

local ward_last       = {}
local ward_pending    = nil
local ward_pact_last  = {}
local favor_last      = 0
local siphon_retry_at = 0
local siphon_started  = nil     -- os.clock() when a siphon routine began
local spirit_seen_at  = nil
local siphon_state    = nil     -- staged avatar -> spirit -> siphon -> avatar swap
local SIPHON_TIMEOUT  = 60

-- HELPERS
local function Pet()
    local pet = windower.ffxi.get_mob_by_target('pet')
    if pet and pet.name and (pet.hpp or 0) > 0 then return pet end
    return nil
end

local function Is_Spirit(pet)
    return pet and string.find(pet.name, ' Spirit', 1, true) ~= nil
end

-- Blood pacts are /pet commands; Cast_Ability sends /ja, so we send our own.
local function Pet_Command(name, target)
    windower.send_command('input /pet "' .. name .. '" ' .. target)
    isBusy = Action_Delay
    return true
end

local function Ward_Recast() -- shared Blood Pact: Ward timer
    return windower.ffxi.get_ability_recasts()[174] or 0
end

local function Rage_Recast() -- shared Blood Pact: Rage timer
    return windower.ffxi.get_ability_recasts()[173] or 0
end

local function Pact_Usable(name, mp)
    local ab = res.job_abilities:with('name', name)
    if not ab then return false, nil end
    if ab.mp_cost and mp < ab.mp_cost then return false, ab end
    -- Only trust the learned-abilities list if it actually lists blood pacts.
    local abilities = windower.ffxi.get_abilities()
    local list = abilities and abilities.job_abilities
    if list then
        local has_any_bp, has_this = false, false
        for _, id in ipairs(list) do
            if id >= 512 and id <= 970 then has_any_bp = true end
            if id == ab.id then has_this = true end
        end
        if has_any_bp and not has_this then return false, ab end
    end
    return true, ab
end

local function Valid_Target()
    local t = windower.ffxi.get_mob_by_target('t')
    if t and t.is_npc and t.hpp and t.hpp > 0 and t.valid_target
        and not Is_Party_Member(t.id) and not Is_Blacklisted(t.name)
        and t.distance and math.sqrt(t.distance) <= 20 then
        return t
    end
    return nil
end

-- First maintenance ward that is due, learned and affordable.
local function Next_Due_Ward(now, mp)
    for _, ward in ipairs(WARDS) do
        local last = ward_last[ward.name]
        if not last or now - last >= ward.refresh_at then
            local usable = Pact_Usable(ward.name, mp)
            if usable then
                return ward
            end
        end
    end
    return nil
end

-- ELEMENTAL SIPHON
-- Elemental Siphon requires a spirit. Preserve the user's current avatar,
-- release it, summon the spirit matching the current day, siphon, release the
-- spirit, then restore the original avatar. Each stage waits for pet state
-- confirmation before issuing the next command.
local function Siphon_Wanted(player)
    if not Can_Cast_Ability('Elemental Siphon') then return false end
    return os.clock() >= siphon_retry_at and player.vitals.mpp < SIPHON_MP_PERCENT
end

local function Siphon_Reset(retry_delay)
    siphon_state, siphon_started, spirit_seen_at = nil, nil, nil
    if retry_delay and retry_delay > 0 then
        siphon_retry_at = os.clock() + retry_delay
    end
end

local function Run_Siphon(player)
    local now = os.clock()
    if not siphon_state then
        local pet = Pet()
        siphon_state = {
            phase = (pet and not Is_Spirit(pet)) and 'release_avatar' or 'summon_spirit',
            restore_avatar = (pet and not Is_Spirit(pet)) and pet.name or Default_Avatar(),
            started_at = now,
            last_command = 0,
        }
    end

    local state = siphon_state
    if now - state.started_at > SIPHON_TIMEOUT then
        windower.add_to_chat(207, '[Domo][SMN] Elemental Siphon timed out; restoring avatar.')
        -- Best-effort recovery: if the spirit is still out, release it; if no
        -- pet is out, return to the avatar saved before the swap.
        local pet = Pet()
        if Is_Spirit(pet) and Can_Cast_Ability('Release') then
            state.phase = 'release_spirit'
            state.started_at = now
            return Pet_Command('Release', '<me>')
        elseif not pet then
            state.phase = 'restore_avatar'
            state.started_at = now
        else
            Siphon_Reset(60)
            return false
        end
    end

    local pet = Pet()
    if state.phase == 'release_avatar' then
        if not pet then
            state.phase = 'summon_spirit'
            return true
        end
        if not Is_Spirit(pet) and Can_Cast_Ability('Release') then
            return Pet_Command('Release', '<me>')
        end
        return true -- wait for the avatar to disappear
    end

    if state.phase == 'summon_spirit' then
        if pet then
            if Is_Spirit(pet) then
                state.phase = 'wait_spirit'
                state.spirit_seen_at = now
            elseif Can_Cast_Ability('Release') then
                state.phase = 'release_avatar'
                return Pet_Command('Release', '<me>')
            end
            return true
        end
        local info = windower.ffxi.get_info()
        local spirit = DAY_SPIRIT[info and info.day or 0] or 'Light Spirit'
        if Cast_Spell_On(spirit, '<me>') then return true end
        return true -- wait/retry while spell availability or cast state settles
    end

    if state.phase == 'wait_spirit' then
        if not Is_Spirit(pet) then
            state.phase = 'summon_spirit'
            return true
        end
        if now - (state.spirit_seen_at or now) < 2 then return true end
        if Can_Cast_Ability('Elemental Siphon') then
            windower.add_to_chat(207, '[Domo][SMN] Elemental Siphon (' .. string.format('%d', player.vitals.mpp) .. '% MP).')
            windower.send_command('input /ja "Elemental Siphon" <me>')
            isBusy = Action_Delay
            state.phase = 'wait_siphon'
            state.command_at = now
        end
        return true
    end

    if state.phase == 'wait_siphon' then
        local recasts = windower.ffxi.get_ability_recasts() or {}
        local siphon_recast = recasts[175] or 0
        -- Recast becoming positive confirms the ability fired. Do not dismiss
        -- the spirit while the JA is merely queued/casting.
        if siphon_recast > 0 or now - (state.command_at or now) > 12 then
            state.phase = 'release_spirit'
        else
            return true
        end
    end

    if state.phase == 'release_spirit' then
        if not pet then
            state.phase = 'restore_avatar'
            return true
        end
        if Is_Spirit(pet) and Can_Cast_Ability('Release') then
            return Pet_Command('Release', '<me>')
        end
        return true -- wait for spirit to disappear
    end

    if state.phase == 'restore_avatar' then
        if pet then
            if pet.name == state.restore_avatar then
                Siphon_Reset(60)
                return true
            end
            if Can_Cast_Ability('Release') then
                return Pet_Command('Release', '<me>')
            end
            return true
        end
        if Cast_Spell_On(state.restore_avatar or Default_Avatar(), '<me>') then
            -- Keep the state until the restored avatar is visible; this avoids
            -- starting a second siphon while the summon spell is in flight.
            state.phase = 'confirm_restore'
            return true
        end
        return true
    end

    if state.phase == 'confirm_restore' then
        if pet and pet.name == state.restore_avatar then
            Siphon_Reset(60)
        end
        return true
    end

    return true
end

-- RESTING (SMN owns its own rest while idle; RestLogic.lua defers to us)
local function Rest_Blocked(now)
    -- Same "something needs us" conditions RestLogic uses to stand you up.
    if last_damage_taken_time and now - last_damage_taken_time <= 10 then return true end
    local party = windower.ffxi.get_party()
    if party then
        for _, key in ipairs({'p1','p2','p3','p4','p5'}) do
            local m = party[key]
            if m and m.hp and m.hp > 0 and m.hpp and m.hpp < 60
                and Party_Member_In_Range(m, 30) then
                return true
            end
        end
    end
    return false
end

local function Stand_Up()
    windower.send_command('input /heal off')
    is_resting = false
    isBusy = Action_Delay
    return true
end

local function Ward_Target(name)
    if name == 'Crimson Howl'
        or name == 'Hastega II'
        or name == 'Crystal Blessing'
        or name == 'Earthen Armor'
        or name == 'Shock Squall'
        or name == 'Ecliptic Growl'
        or name == 'Heavenward Howl'
        or name == 'Dream Shroud'
        or name == 'Noctoshield'
    then
        return '<me>'
    end
    if name:find('Ruby', 1, true)
        or name:find('Water', 1, true)
        or name:find('Wind', 1, true)
        or name:find('Raise', 1, true)
        or name:find('Current', 1, true)
    then
        return '<me>'
    end
    return '<t>'
end

-- MAIN TICK
local _SMN_Tick_Original_Body_Marker = true
function SMN_Tick()
    if SMN_Mewling_Tick then
        local t = windower.ffxi.get_mob_by_target('t')
        if SMN_Mode and SMN_Mode() == 'Mewling' then
            return SMN_Mewling_Tick(t)
        end
    end

    local player = windower.ffxi.get_player()
    if not player or not player.vitals or player.vitals.hp <= 0 then return false end
    if (isBusy or 0) > 0 or isCasting then return false end

    local now    = os.clock()
    local mp     = player.vitals.mp
    local pet    = Pet()
    local target = Valid_Target()
    if ward_pending then
        if Ward_Recast() > 0 then
            ward_last[ward_pending.name] = now
            ward_pending = nil
        elseif now - ward_pending.sent_at > 10 then
            -- The server did not accept the queued pact; allow a clean retry.
            ward_pending = nil
        end
    end
    local due_ward = nil
    if not ward_pending then
        due_ward = Next_Due_Ward(now, mp)
    end
    local ward_actionable = not ward_pending and due_ward
        and ((pet and pet.name == due_ward.avatar) or Ward_Recast() <= WARD_SWAP_MAX_RECAST)

    -- SMN handles its own resting. A real enemy target or a siphon request
    -- stands the player up; an idle SMN can continue recovering MP.
    local wants_siphon = siphon_state ~= nil or Siphon_Wanted(player)
    if is_resting and (wants_siphon or target) then
        return Stand_Up()
    end
    if is_resting then return false end

    -- Siphon is an out-of-combat utility unless MP is critically low. Once a
    -- swap begins, finish the complete release/summon/siphon/restore sequence.
    if siphon_state or (wants_siphon and (not target or player.vitals.mpp < 35)) then
        siphon_started = siphon_started or now
        if Run_Siphon(player) then return true end
        pet = Pet()
        ward_actionable = not ward_pending and due_ward
            and ((pet and pet.name == due_ward.avatar) or Ward_Recast() <= WARD_SWAP_MAX_RECAST)
    end

    -- MAINTENANCE WARDS take priority over the selected fallback avatar.
    -- Swap only when the shared Ward recast is close; release the current pet
    -- first because FFXI will not summon a different avatar over an active one.
    if ward_actionable then
        if pet and pet.name ~= due_ward.avatar then
            if Can_Cast_Ability('Release') then
                return Pet_Command('Release', '<me>')
            end
            return true
        end
        if not pet then
            return Cast_Spell_On(due_ward.avatar, '<me>')
        end
        if Ward_Recast() == 0 then
            ward_pending = { name = due_ward.name, sent_at = now }
            return Pet_Command(due_ward.name, Ward_Target(due_ward.name))
        end
        return true -- hold the required avatar until Ward comes ready
    end

    -- No maintenance ward is due: the Job-tab avatar is the fallback only
    -- when no avatar is currently out. Do not rotate or replace a live avatar;
    -- its own Rage pacts remain the combat choice until a Ward actually needs
    -- a different avatar.
    if not pet or Is_Spirit(pet) then
        if Is_Spirit(pet) and Can_Cast_Ability('Release') then
            return Pet_Command('Release', '<me>')
        end
        if not pet then
            return Cast_Spell_On(Default_Avatar(), '<me>')
        end
        return true
    end

    if not RAGE[pet.name] then return false end

    -- 4. AVATAR'S FAVOR on the selected combat avatar.
    if not Has_Buff_Named(pet.name .. "'s Favor")
        and now - favor_last > 60
        and Can_Cast_Ability("Avatar's Favor")
    then
        favor_last = now
        return Pet_Command("Avatar's Favor", '<me>')
    end

    -- 5. COMBAT: use the highest-level Rage pact for whichever avatar is
    -- actually out. Rage takes priority over Assault so Assault cannot starve
    -- the shared Rage recast window or repeatedly pre-empt the damage pact.
    if target then
        if Rage_Recast() == 0 then
            local list = RAGE[pet.name]
            if list then
                for _, name in ipairs(list) do
                    if Pact_Usable(name, mp) then
                        return Pet_Command(name, '<t>')
                    end
                end
            end
        end

        -- Ward pacts get their shared recast window before Assault. Otherwise
        -- Assault can be selected every tick and prevent Ward from ever firing.
        if Ward_Recast() == 0 then
            local ward_list = WARD_PACTS[pet.name]
            if ward_list then
                for _, name in ipairs(ward_list) do
                    local last_pact = ward_pact_last[name] or 0
                    if now - last_pact >= 45 and Pact_Usable(name, mp) then
                        ward_pact_last[name] = now
                        return Pet_Command(name, Ward_Target(name))
                    end
                end
            end
        end

        if pet.status ~= 1 and Can_Cast_Ability('Assault') then
            return Pet_Command('Assault', '<t>')
        end
    end

    return false
end

-- MEWLING MODE (Cait Sith Mewling Lullaby loop)
-- Does not change Normal mode paths. Enabled via settings.job_smn_mode.
local mewling_state = {
    summoning = false,
    last_command = 0,
    wait_ward = nil,  -- clock when we expect BP:Ward ready-ish
}

function SMN_Mode()
    return (settings and settings.job_smn_mode) or 'Normal'
end

local function Has_Cait()
    local pet = windower.ffxi.get_mob_by_target('pet')
    return pet and pet.name and pet.name:lower():find('cait', 1, true)
end

local function Pet_Alive()
    local pet = windower.ffxi.get_mob_by_target('pet')
    return pet and type(pet.hpp) == 'number' and pet.hpp > 0
end

-- Called from SMN_Tick before normal logic when mode is Mewling.
function SMN_Mewling_Tick(target)
    if SMN_Mode() ~= 'Mewling' then
        return false
    end
    local player = windower.ffxi.get_player()
    if not player or not Start_Engine then
        return false
    end
    if not target or not target.valid_target or (type(target.hpp) == 'number' and target.hpp <= 0) then
        return false
    end
    if isCasting or (isBusy or 0) > 0 then
        return true
    end
    if os.clock() - (mewling_state.last_command or 0) < 1.5 then
        return true
    end
    -- Blood Pact: Ward recast id 174 (seconds remaining).
    local recasts = windower.ffxi.get_ability_recasts() or {}
    local ward_cd = recasts[174] or 0
    -- Summon Cait ~10s before Ward is ready (or if dead/missing).
    local need_cait = (not Pet_Alive()) or (not Has_Cait())
    if need_cait and ward_cd <= 10 then
        mewling_state.last_command = os.clock()
        windower.send_command('input /ma "Cait Sith" <me>')
        isBusy = math.max(isBusy or 0, 4)
        return true
    end
    if need_cait then
        -- Wait until closer to the window; do not thrash summons.
        return true
    end
    -- Passive until Ward is ready — do not Assault early.
    if ward_cd > 0 then
        return true
    end
    -- Ward ready: Mewling Lullaby on current target; keep Cait out.
    mewling_state.last_command = os.clock()
    windower.send_command('input /pet "Mewling Lullaby" <t>')
    isBusy = math.max(isBusy or 0, 2)
    return true
end

-- [BatchB_ElementalSiphonHook]
local ok_batch_b, BatchBJobs = pcall(require, 'Logic/Combat/Jobs/BatchBJobs')
if ok_batch_b and BatchBJobs and BatchBJobs.try_smn_elemental_siphon then
    function SmnLogic_BatchB_TrySiphon(mp_pct)
        return BatchBJobs.try_smn_elemental_siphon(mp_pct)
    end
end
