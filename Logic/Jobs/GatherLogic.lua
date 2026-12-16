-- Gather Mode: auto-use field tools on Mining / Logging / Harvesting points,
-- plus Clamming Kit in Bibiki Bay.
-- Fishing is only a /fish repeater: it sends /fish when you are idle and does
-- nothing while you are fishing. It does NOT play the fishing mini-game.
-- Does NOT require //domo start.

local last_use_at = 0
local USE_COOLDOWN = 4.0
local CLAM_COOLDOWN = 5.0
local FISH_COOLDOWN = 3.0
local last_fish_at = 0

-- Point names (English client). Expand as needed.
local POINTS = {
    mining = {
        'Mining Point',
        'Excavation Point',
    },
    logging = {
        'Logging Point',
    },
    harvesting = {
        'Harvesting Point',
    },
    clamming = {
        'Clamming Point',
    },
}

-- Prefer first tool found in inventory.
local TOOLS = {
    mining = {
        'Pickaxe',
        'Mythril Pickaxe',
        'Maadenstool',
    },
    logging = {
        'Hatchet',
        'Willow Hatchet',
    },
    harvesting = {
        'Sickle',
        'Bronze Sickle',
    },
    clamming = {
        'Clamming Kit',
    },
}

-- Bibiki Bay (main clamming zone)
local CLAMMING_ZONES = {
    [4] = true, -- Bibiki Bay
}

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. msg)
end

local function Lower(s)
    return string.lower(tostring(s or ''))
end

local function Inventory_Has(item_name)
    local inv = windower.ffxi.get_items(0)
    if not inv then
        return false
    end
    local want = Lower(item_name)
    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 and it.count and it.count > 0 then
            local res_it = res.items[it.id]
            if res_it and Lower(res_it.en) == want then
                return true
            end
        end
    end
    return false
end

local function Find_Tool(kind)
    for _, name in ipairs(TOOLS[kind] or {}) do
        if Inventory_Has(name) then
            return name
        end
    end
    return nil
end

local function Match_Kind(target_name)
    if not target_name or target_name == '' then
        return nil
    end
    local low = Lower(target_name)
    for kind, names in pairs(POINTS) do
        for _, n in ipairs(names) do
            if low == Lower(n) or low:find(Lower(n), 1, true) then
                return kind
            end
        end
    end
    return nil
end

local function In_Clamming_Zone()
    local info = windower.ffxi.get_info()
    return info and info.zone and CLAMMING_ZONES[info.zone] and true or false
end

local function Mode_On(kind)
    if not settings then
        return false
    end
    if kind == 'mining' then
        return settings.gather_mining and true or false
    end
    if kind == 'logging' then
        return settings.gather_logging and true or false
    end
    if kind == 'harvesting' then
        return settings.gather_harvesting and true or false
    end
    if kind == 'clamming' then
        return settings.gather_clamming and true or false
    end
    if kind == 'fishing' then
        return settings.gather_fishing and true or false
    end
    return false
end

function Gather_Any_On()
    return Mode_On('mining') or Mode_On('logging') or Mode_On('harvesting')
        or Mode_On('clamming') or Mode_On('fishing')
end

function Gather_Set(kind, on)
    if not settings then
        return
    end
    if kind == 'mining' then
        settings.gather_mining = on and true or false
    elseif kind == 'logging' then
        settings.gather_logging = on and true or false
    elseif kind == 'harvesting' then
        settings.gather_harvesting = on and true or false
    elseif kind == 'clamming' then
        settings.gather_clamming = on and true or false
    elseif kind == 'fishing' then
        settings.gather_fishing = on and true or false
    else
        return
    end
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    Say('Gather ' .. kind .. ': ' .. (on and 'ON' or 'OFF'))
end

function Gather_Toggle(kind)
    Gather_Set(kind, not Mode_On(kind))
end

local function Soft_Warn(kind, msg, now)
    local key = 'warn_' .. kind
    Gather_Tick._warn = Gather_Tick._warn or {}
    if now - (Gather_Tick._warn[key] or 0) > 30 then
        Gather_Tick._warn[key] = now
        Say(msg)
    end
end

function Gather_Tick()
    if not Gather_Any_On() then
        return
    end
    local now = os.clock()
    if (isCasting and true) or ((isBusy or 0) > 0) then
        return
    end
    local player = windower.ffxi.get_player()
    if not player or (player.vitals and player.vitals.hp or 0) <= 0 then
        return
    end

    -- Fishing: repeat /fish when idle. Any other status (fishing, resting, event,
    -- engaged...) means do nothing, so a fish on the line is never interrupted.
    if Mode_On('fishing') and now - last_fish_at >= FISH_COOLDOWN
        and player.status == 0 then
        last_fish_at = now
        windower.send_command('input /fish')
        return
    end

    -- Clamming: Bibiki Bay + Clamming Kit. Use on <me> (stand on a dig spot).
    -- Also fires if you target something whose name looks like a clamming point.
    if Mode_On('clamming') and now - last_use_at >= CLAM_COOLDOWN then
        local t = windower.ffxi.get_mob_by_target('t')
        local clam_target = t and Match_Kind(t.name) == 'clamming'
        if clam_target or In_Clamming_Zone() then
            local tool = Find_Tool('clamming')
            if not tool then
                Soft_Warn('clamming', 'Gather clamming: no Clamming Kit in inventory', now)
            else
                local dest = clam_target and '<t>' or '<me>'
                windower.send_command('input /item "' .. tool .. '" ' .. dest)
                isBusy = math.max(isBusy or 0, 2)
                last_use_at = now
                return
            end
        end
    end

    if now - last_use_at < USE_COOLDOWN then
        return
    end

    local t = windower.ffxi.get_mob_by_target('t')
    if not t or not t.name then
        return
    end
    local kind = Match_Kind(t.name)
    if not kind or kind == 'clamming' or not Mode_On(kind) then
        return
    end

    local tool = Find_Tool(kind)
    if not tool then
        Soft_Warn(kind, 'Gather ' .. kind .. ': no tool in inventory', now)
        return
    end

    windower.send_command('input /item "' .. tool .. '" <t>')
    isBusy = math.max(isBusy or 0, 2)
    last_use_at = now
end
