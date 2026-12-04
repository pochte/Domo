-- ABYSSEA LOGIC
-- Mode cycle: off -> red -> blue -> yellow -> off
-- Only attempts procs on listed Abyssea NMs (AbysseaNMs.lua).
-- WS pools are filtered by equipped weapon skill + known weapon skills.

dofile(windower.addon_path .. 'Logic/Abyssea/AbysseaNMs.lua')

abyssea_mode = abyssea_mode or 'off'  -- 'off' | 'red' | 'blue' | 'yellow'
local last_proc_try = 0
local PROC_GAP = 3.0

local RED_WS = {
    'Cyclone', 'Tachi: Jinpu',
    'Red Lotus Blade',
    'Freezebite',
    'Raiden Thrust',
    'Earth Crusher',
    'Shadow of Death', 'Energy Drain', 'Blade: Ei',
    'Seraph Blade', 'Tachi: Koki', 'Seraph Strike', 'Sunburst',
}

-- Blue: physical WS pools by Vana time (approximate windows)
local BLUE_WS = {
    piercing = { 'Sidewinder', 'Heavy Shot', 'Numbing Shot', 'Empyreal Arrow', 'Blade: Rin', 'Blade: Retsu', 'Penta Thrust', 'Skewer', 'Wheeling Thrust' },
    slashing = { 'Fast Blade', 'Burning Blade', 'Vorpal Blade', 'Savage Blade', 'Tachi: Enpi', 'Tachi: Yukikaze', 'Tachi: Gekko', 'Raging Axe', 'Rampage', 'Iron Tempest' },
    blunt   = { 'True Strike', 'Judgment', 'Black Halo', 'Realmrazer', 'Combo', 'One Inch Punch', 'Howling Fist', 'Heavy Swing', 'Shell Crusher' },
}

local YELLOW_SPELLS = {
    Fire = { 'Fire III', 'Fire IV', 'Firaga III', 'Burn' },
    Ice = { 'Blizzard III', 'Blizzard IV', 'Blizzaga III', 'Frost' },
    Wind = { 'Aero III', 'Aero IV', 'Aeroga III', 'Choke' },
    Earth = { 'Stone III', 'Stone IV', 'Stonega III', 'Rasp' },
    Lightning = { 'Thunder III', 'Thunder IV', 'Thundaga III', 'Shock' },
    Water = { 'Water III', 'Water IV', 'Waterga III', 'Drown' },
    Light = { 'Banish II', 'Banish III', 'Holy', 'Dia II', 'Dia III' },
    Dark = { 'Bio II', 'Bio III', 'Drain', 'Aspir', 'Aspir II' },
}

local function Lower(s)
    return string.lower(tostring(s or ''))
end

function Abyssea_Mode_Label()
    local m = abyssea_mode or 'off'
    if m == 'red' then return 'Abyssea: RED'
    elseif m == 'blue' then return 'Abyssea: BLUE'
    elseif m == 'yellow' then return 'Abyssea: YELLOW'
    end
    return 'Abyssea: OFF'
end

function Abyssea_Cycle_Mode()
    local order = { 'off', 'red', 'blue', 'yellow' }
    local cur = abyssea_mode or 'off'
    local idx = 1
    for i, v in ipairs(order) do
        if v == cur then idx = i break end
    end
    abyssea_mode = order[(idx % #order) + 1]
    if settings then
        settings.abyssea_mode = abyssea_mode
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return abyssea_mode
end

function Abyssea_Is_Proc_NM(name)
    if not name or name == '' then return false end
    if Abyssea_Skip_NMs and Abyssea_Skip_NMs[name] then return false end
    if Abyssea_Proc_NMs and Abyssea_Proc_NMs[name] then return true end
    local l = Lower(name)
    if Abyssea_Proc_NMs then
        for k, v in pairs(Abyssea_Proc_NMs) do
            if v and Lower(k) == l then return true end
        end
    end
    if Abyssea_Skip_NMs then
        for k, v in pairs(Abyssea_Skip_NMs) do
            if v and Lower(k) == l then return false end
        end
    end
    return false
end

local function In_Abyssea_Zone()
    local info = windower.ffxi.get_info()
    if not info or not info.zone then return false end
    local z = info.zone
    local zn = res and res.zones and res.zones[z] and (res.zones[z].en or '')
    if zn and Lower(zn):find('abyssea', 1, true) then
        return true
    end
    return false
end

----------------------------------------------------------------------
-- Weapon / WS availability
-- Skip any WS the player cannot use with current gear.
----------------------------------------------------------------------

-- Skill IDs for combat weapons (res.skills). Used as fallback map by name.
local WEAPON_SKILL_NAMES = {
    [1] = 'hand-to-hand',
    [2] = 'dagger',
    [3] = 'sword',
    [4] = 'great sword',
    [5] = 'axe',
    [6] = 'great axe',
    [7] = 'scythe',
    [8] = 'polearm',
    [9] = 'katana',
    [10] = 'great katana',
    [11] = 'club',
    [12] = 'staff',
    [25] = 'archery',
    [26] = 'marksmanship',
}

local function Equipped_Combat_Skill_Ids()
    local out = {}
    local items = windower.ffxi.get_items()
    if not items or not items.equipment then return out end

    for _, slot in ipairs({ 'main', 'range' }) do
        local idx = items.equipment[slot]
        local bag = items.equipment[slot .. '_bag'] or 0
        if idx and idx > 0 then
            local it = windower.ffxi.get_items(bag, idx)
            if it and it.id and it.id ~= 0 and res and res.items and res.items[it.id] then
                local sk = res.items[it.id].skill
                if type(sk) == 'number' and sk > 0 then
                    out[sk] = true
                end
            end
        end
    end

    -- Barehanded / H2H: no main weapon or knuckles already set skill 1
    if not items.equipment.main or items.equipment.main == 0 then
        out[1] = true
    end

    return out
end

-- Set of WS names the player currently has available (menu list).
local function Known_WS_Names()
    local set = {}
    local abs = windower.ffxi.get_abilities()
    if not abs or not abs.weapon_skills then return set end
    for _, id in ipairs(abs.weapon_skills) do
        local ws = res and res.weapon_skills and res.weapon_skills[id]
        if ws and ws.en then
            set[ws.en] = true
        end
    end
    return set
end

-- True if this WS is known AND matches equipped main/range skill.
local function Can_Use_WS(name)
    if not name or name == '' then return false end

    local known = Known_WS_Names()
    if not known[name] then
        return false
    end

    local equip = Equipped_Combat_Skill_Ids()
    if not next(equip) then
        -- Could not read gear; trust the abilities list alone.
        return true
    end

    -- Find the resource entry for this WS name to read its skill id.
    if res and res.weapon_skills then
        for _, ws in pairs(res.weapon_skills) do
            if type(ws) == 'table' and ws.en == name then
                local sk = ws.skill
                if not sk then return true end
                if equip[sk] then return true end
                return false
            end
        end
    end

    -- Unknown resource entry: allow if it was in abilities list.
    return true
end

-- Keep only WS the player can actually fire right now.
local function Filter_Usable_WS(list)
    local out = {}
    for _, name in ipairs(list or {}) do
        if Can_Use_WS(name) then
            out[#out + 1] = name
        end
    end
    return out
end

local function Blue_Pool()
    local info = windower.ffxi.get_info()
    local t = (info and info.time) or 0
    local hour
    if t <= 1 then
        hour = math.floor(t * 24) % 24
    else
        hour = math.floor(t / 60) % 24
    end
    -- 06-14 piercing, 14-22 slashing, 22-06 blunt
    local raw
    if hour >= 6 and hour < 14 then
        raw = BLUE_WS.piercing
    elseif hour >= 14 and hour < 22 then
        raw = BLUE_WS.slashing
    else
        raw = BLUE_WS.blunt
    end
    return Filter_Usable_WS(raw)
end

local function Yellow_Pool()
    local info = windower.ffxi.get_info()
    local day = info and info.day
    local day_name = day
    if type(day) == 'number' and res and res.days and res.days[day] then
        day_name = res.days[day].en
    end
    day_name = tostring(day_name or '')
    local map = {
        Firesday = 'Fire', Watersday = 'Water', Earthsday = 'Earth',
        Windsday = 'Wind', Iceday = 'Ice', Lightningday = 'Lightning',
        Lightsday = 'Light', Darksday = 'Dark',
    }
    local el = map[day_name] or 'Fire'
    return YELLOW_SPELLS[el] or YELLOW_SPELLS.Fire
end

local red_i, blue_i, yellow_i = 1, 1, 1

-- Called from combat / utility tick while engaged on a proc NM.
function Abyssea_Try_Proc(target)
    if (abyssea_mode or 'off') == 'off' then return false end
    if not target or not target.name then return false end
    if not Abyssea_Is_Proc_NM(target.name) then return false end
    if not In_Abyssea_Zone() then return false end

    local player = windower.ffxi.get_player()
    if not player or player.status ~= 1 then return false end
    if isCasting or (isBusy or 0) > 0 then return false end
    if os.clock() - (last_proc_try or 0) < PROC_GAP then return false end

    local mode = abyssea_mode
    if mode == 'red' then
        local pool = Filter_Usable_WS(RED_WS)
        if #pool == 0 then return false end
        if red_i > #pool then red_i = 1 end
        local ws = pool[red_i]
        red_i = (red_i % #pool) + 1
        if player.vitals and (player.vitals.tp or 0) >= 1000 and ws then
            last_proc_try = os.clock()
            windower.send_command('input /ws "' .. ws .. '" <t>')
            isBusy = math.max(isBusy or 0, 2)
            return true
        end
    elseif mode == 'blue' then
        local pool = Blue_Pool()
        if #pool == 0 then return false end
        if blue_i > #pool then blue_i = 1 end
        local ws = pool[blue_i]
        blue_i = (blue_i % #pool) + 1
        if player.vitals and (player.vitals.tp or 0) >= 1000 and ws then
            last_proc_try = os.clock()
            windower.send_command('input /ws "' .. ws .. '" <t>')
            isBusy = math.max(isBusy or 0, 2)
            return true
        end
    elseif mode == 'yellow' then
        local pool = Yellow_Pool()
        local sp = pool[yellow_i]
        yellow_i = (yellow_i % #pool) + 1
        if sp and Can_Cast_Spell and Can_Cast_Spell(sp) then
            last_proc_try = os.clock()
            windower.send_command('input /ma "' .. sp .. '" <t>')
            isBusy = math.max(isBusy or 0, 3)
            return true
        elseif sp then
            last_proc_try = os.clock()
            windower.send_command('input /ma "' .. sp .. '" <t>')
            isBusy = math.max(isBusy or 0, 2)
            return true
        end
    end
    return false
end

windower.register_event('load', function()
    if settings and settings.abyssea_mode then
        abyssea_mode = settings.abyssea_mode
    end
end)
