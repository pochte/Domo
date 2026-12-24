-- SMN LOGIC (loaded on SMN only, see Load_Profile_Logic in Domo.lua)
-- Avatar rotation, wards (refresh + combat), rage pacts, Avatar's Favor,
-- and Elemental Siphon. Gear is GearSwap's job, not ours.
--
-- Called once per Buff_Tick via SMN_Tick(); returns true if it did something.

local HOME_AVATAR = 'Ifrit'

-- Buff wards (refresh timers, not buff icons).
local WARDS = {
    { name = 'Hastega II',       avatar = 'Garuda', refresh_at = 165 },
    { name = 'Crystal Blessing', avatar = 'Shiva',  refresh_at = 165 },
    { name = 'Crimson Howl',     avatar = 'Ifrit',  refresh_at = 50  },
}
local WARD_SWAP_MAX_RECAST = 8

-- Combat Ward pacts per avatar (checked when Ward recast == 0 and no refresh ward is due).
local WARD_PACTS = {
    Ifrit      = { 'Crimson Howl' },
    Garuda     = { 'Hastega II', 'Aerial Armor', 'Fleet Wind', 'Whispering Wind' },
    Shiva      = { 'Crystal Blessing', 'Diamond Storm' },
    Titan      = { 'Earthen Armor' },
    Ramuh      = { 'Shock Squall' },
    Leviathan  = { 'Soothing Current', 'Spring Water' },
    Fenrir     = { 'Ecliptic Growl', 'Heavenward Howl' },
    Diabolos   = { 'Dream Shroud', 'Noctoshield' },
    ['Cait Sith'] = { 'Reraise II', 'Raise II' },
    Carbuncle  = { 'Glittering Ruby', 'Healing Ruby II' },
    Siren      = { 'Wind\'s Blessing' },
}

-- Rage pacts per avatar, highest level first.
local RAGE = {
    Ifrit         = { 'Conflag Strike', 'Meteor Strike', 'Flaming Crush', 'Fire IV', 'Double Punch', 'Burning Strike', 'Fire II', 'Punch' },
    Garuda        = { 'Wind Blade', 'Predator Claws', 'Aero IV', 'Aero II', 'Claw' },
    Shiva         = { 'Heavenly Strike', 'Rush', 'Blizzard IV', 'Double Slap', 'Blizzard II', 'Axe Kick' },
    Titan         = { 'Crag Throw', 'Geocrush', 'Mountain Buster', 'Stone IV', 'Megalith Throw', 'Rock Buster', 'Stone II', 'Rock Throw' },
    Ramuh         = { 'Volt Strike', 'Thunderstorm', 'Chaotic Strike', 'Thunder IV', 'Thunderspark', 'Thunder II', 'Shock Strike' },
    Leviathan     = { 'Grand Fall', 'Spinning Dive', 'Water IV', 'Tail Whip', 'Water II', 'Barracuda Dive' },
    Fenrir        = { 'Lunar Bay', 'Impact', 'Eclipse Bite', 'Crescent Fang', 'Moonlit Charge' },
    Diabolos      = { 'Blindside', 'Night Terror', 'Nether Blast', 'Camisado' },
    ['Cait Sith'] = { 'Regal Gash', 'Level ? Holy', 'Regal Scratch' },
    Carbuncle     = { 'Holy Mist', 'Meteorite', 'Poison Nails' },
    Siren         = { 'Hysteric Assault', 'Tornado II', 'Sonic Buffet', 'Roundhouse', 'Welt' },
}

local SIPHON_MP_PERCENT = 70
local SIPHON_TIMEOUT    = 30
local DAY_SPIRIT = {
    [0] = 'Fire Spirit',    [1] = 'Earth Spirit',   [2] = 'Water Spirit', [3] = 'Air Spirit',
    [4] = 'Ice Spirit',     [5] = 'Thunder Spirit', [6] = 'Light Spirit', [7] = 'Dark Spirit',
}

local ward_last       = {}
local ward_pact_last  = {}
local favor_last      = 0
local siphon_retry_at = 0
local siphon_started  = nil
local spirit_seen_at  = nil

local function Pet()
    local pet = windower.ffxi.get_mob_by_target('pet')
    if pet and pet.name and (pet.hpp or 0) > 0 then return pet end
    return nil
end

local function Is_Spirit(pet)
    return pet and string.find(pet.name, ' Spirit', 1, true) ~= nil
end

local function Pet_Command(name, target)
    windower.send_command('input /pet "' .. name .. '" ' .. target)
    isBusy = Action_Delay
    return true
end

local function Ward_Recast()
    return windower.ffxi.get_ability_recasts()[174] or 0
end

local function Rage_Recast()
    return windower.ffxi.get_ability_recasts()[173] or 0
end

local function Pact_Usable(name, mp)
    local ab = res.job_abilities:with('name', name)
    if not ab then return false, nil end
    if ab.mp_cost and mp < ab.mp_cost then return false, ab end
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

local function Siphon_Wanted(player)
    if not Can_Cast_Ability('Elemental Siphon') then return false end
    return os.clock() >= siphon_retry_at and player.vitals.mpp < SIPHON_MP_PERCENT
end

local function Run_Siphon(player)
    local now = os.clock()
    if siphon_started and now - siphon_started > SIPHON_TIMEOUT then
        windower.add_to_chat(207, '[Domo][SMN] Elemental Siphon timed out, carrying on.')
        siphon_started, spirit_seen_at = nil, nil
        siphon_retry_at = now + 60
        return false
    end
    local pet = Pet()
    if Is_Spirit(pet) then
        spirit_seen_at = spirit_seen_at or now
        if now - spirit_seen_at >= 3 and Can_Cast_Ability('Elemental Siphon') then
            windower.add_to_chat(207, '[Domo][SMN] Elemental Siphon (' .. string.format('%d', player.vitals.mpp) .. '% MP).')
            windower.send_command('input /ja "Elemental Siphon" <me>')
            isBusy = Action_Delay
            siphon_started, spirit_seen_at = nil, nil
            return true
        end
        return true
    end
    spirit_seen_at = nil
    local info = windower.ffxi.get_info()
    local spirit = DAY_SPIRIT[info and info.day or 0] or 'Light Spirit'
    if Cast_Spell_On(spirit, '<me>') then return true end
    return false
end

local function Rest_Blocked(now)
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

local function Next_Due_Ward(now, mp)
    for _, w in ipairs(WARDS) do
        local last = ward_last[w.name]
        if not last or now - last >= w.refresh_at then
            local ab = res.job_abilities:with('name', w.name)
            if not ab or not ab.mp_cost or mp >= ab.mp_cost then return w end
        end
    end
    return nil
end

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

    local due = Next_Due_Ward(now, mp)
    local ward_actionable = due and ((pet and pet.name == due.avatar) or Ward_Recast() <= WARD_SWAP_MAX_RECAST)
    local wants_siphon = siphon_started or Siphon_Wanted(player)

    if is_resting and (ward_actionable or wants_siphon or target) then
        return Stand_Up()
    end
    if is_resting then return false end

    -- 1. Elemental Siphon (skip while actively fighting a target unless very low MP)
    if wants_siphon and (not target or player.vitals.mpp < 35) then
        siphon_started = siphon_started or now
        if Run_Siphon(player) then return true end
    end

    -- 2. Refresh Wards
    if ward_actionable then
        if pet and pet.name == due.avatar then
            if Ward_Recast() == 0 then
                ward_last[due.name] = now
                return Pet_Command(due.name, '<me>')
            end
        elseif Cast_Spell_On(due.avatar, '<me>') then
            return true
        end
    end

    -- 3. No pet / leftover spirit: summon home avatar if fighting, otherwise release/rest
    if not pet or Is_Spirit(pet) then
        if Is_Spirit(pet) and Can_Cast_Ability('Release') then
            return Pet_Command('Release', '<me>')
        end
        if target then
            return Cast_Spell_On(HOME_AVATAR, '<me>')
        end
        if not Is_Spirit(pet)
            and player.status == 0
            and player.vitals.mpp < 100
            and not Rest_Blocked(now)
            and settings and settings.rest_active
        then
            windower.send_command('input /heal on')
            is_resting = true
            isBusy = Action_Delay
            return true
        end
        return false
    end

    -- 4. Avatar's Favor
    if pet.name == HOME_AVATAR
        and not Has_Buff_Named(HOME_AVATAR .. "'s Favor")
        and now - favor_last > 60
        and Can_Cast_Ability("Avatar's Favor")
    then
        favor_last = now
        return Pet_Command("Avatar's Favor", '<me>')
    end

    -- 5. Combat: Assault + Rage pact + Ward pact
    if target then
        if pet.status ~= 1 and Can_Cast_Ability('Assault') then
            return Pet_Command('Assault', '<t>')
        end

        if Rage_Recast() == 0 then
            local rage_list = RAGE[pet.name]
            if rage_list then
                for _, name in ipairs(rage_list) do
                    if Pact_Usable(name, mp) then
                        return Pet_Command(name, '<t>')
                    end
                end
            end
        end

        if Ward_Recast() == 0 then
            local ward_list = WARD_PACTS[pet.name]
            if ward_list then
                for _, name in ipairs(ward_list) do
                    local last_pact = ward_pact_last[name] or 0
                    if now - last_pact >= 45 and Pact_Usable(name, mp) then
                        ward_pact_last[name] = now
                        local cmd_target = (name:find('Ruby') or name:find('Water') or name:find('Wind') or name:find('Raise') or name:find('Current')) and '<me>' or '<t>'
                        if name == 'Crimson Howl' or name == 'Hastega II' or name == 'Crystal Blessing' or name == 'Earthen Armor' or name == 'Shock Squall' or name == 'Ecliptic Growl' or name == 'Heavenward Howl' or name == 'Dream Shroud' or name == 'Noctoshield' then
                            cmd_target = '<me>'
                        end
                        return Pet_Command(name, cmd_target)
                    end
                end
            end
        end
    end

    return false
end

-- MEWLING MODE
local mewling_state = { last_command = 0 }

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

function SMN_Mewling_Tick(target)
    if SMN_Mode() ~= 'Mewling' then return false end
    local player = windower.ffxi.get_player()
    if not player or not Start_Engine then return false end
    if not target or not target.valid_target or (type(target.hpp) == 'number' and target.hpp <= 0) then
        return false
    end
    if isCasting or (isBusy or 0) > 0 then return true end
    if os.clock() - (mewling_state.last_command or 0) < 1.5 then return true end

    local recasts = windower.ffxi.get_ability_recasts() or {}
    local ward_cd = recasts[174] or 0
    local need_cait = (not Pet_Alive()) or (not Has_Cait())

    if need_cait and ward_cd <= 10 then
        mewling_state.last_command = os.clock()
        windower.send_command('input /ma "Cait Sith" <me>')
        isBusy = math.max(isBusy or 0, 4)
        return true
    end
    if need_cait then return true end
    if ward_cd > 0 then return true end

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
