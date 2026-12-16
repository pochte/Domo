-- BCNM LOGIC
-- In BCNM entry zones: when within range of the circle, trade the single
-- BCNM orb in inventory. If more than one orb is present → refuse and ask
-- for a manual trade.
-- The orb is traded with  /item "<orb name>" <t>  (the same command the
-- Forbidden Key uses on a pyxis): no trade window, no Enter key. If you target
-- the circle yourself, that target is used; otherwise Domo targets the nearest one.

bcnm_trade = bcnm_trade or false

local GAP = 4.0
local OPEN_RANGE = 5
local IDLE_NEED = 1.5
local last_try = 0
local last_multi_msg = 0
local idle_since = nil
local traded_ids = {}   -- circle id → clock (don't re-trade same approach)

-- Seal/crest orbs used at Burning Circles (and related entry objects).
local BCNM_ORBS = {
    'Cloudy Orb',
    'Sky Orb',
    'Star Orb',
    'Comet Orb',
    'Moon Orb',
    'Atropos Orb',
    'Clotho Orb',
    'Lachesis Orb',
    'Themis Orb',
    'Phobos Orb',
    'Deimos Orb',
    'Zelos Orb',
    'Bia Orb',
    'Microcosmic Orb',
    'Macrocosmic Orb',
}

local CIRCLE_NAMES = {
    'burning circle',
    'shimmering circle',
    'hut door',
    'mahogany door',
}

local function Lower(s)
    return string.lower(tostring(s or ''))
end

local function Say(msg)
    windower.add_to_chat(2, '[Domo] ' .. tostring(msg))
end

function Bcnm_Trade_On()
    if settings and settings.bcnm_trade ~= nil then
        bcnm_trade = settings.bcnm_trade and true or false
    end
    return bcnm_trade and true or false
end

function Bcnm_Toggle_Trade()
    bcnm_trade = not Bcnm_Trade_On()
    if settings then
        settings.bcnm_trade = bcnm_trade
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    Say(bcnm_trade and 'BCNM Trade: ON' or 'BCNM Trade: OFF')
    return bcnm_trade
end

local function In_Bcnm_Entry_Zone()
    local info = windower.ffxi.get_info()
    if not info or not info.zone or not res or not res.zones then return false end
    local zn = res.zones[info.zone]
    local name = Lower(zn and (zn.en or zn.english) or '')
    if name == '' then return false end
    -- Battlefield entry / arena zones (not the instance after you enter).
    local keys = {
        'horlais peak',
        'waughroon shrine',
        "balga's dais",
        'balgas dais',
        "qu'bia arena",
        'qubia arena',
        'chamber of oracles',
        'ghelsba outpost',
        'sacrificial chamber',
        'throne room',
        'boneyard gully',
        'bearclaw pinnacle',
        'mine shaft',
        'spire of',
        'monarch linn',
        'the garden of',
    }
    for _, k in ipairs(keys) do
        if name:find(k, 1, true) then return true end
    end
    return false
end

local function Is_Circle(mob)
    if not mob or not mob.name or not mob.id then return false end
    local n = Lower(mob.name)
    for _, c in ipairs(CIRCLE_NAMES) do
        if n:find(c, 1, true) then return true end
    end
    return false
end

local function Item_Name(id)
    if not id or not res or not res.items or not res.items[id] then return nil end
    return res.items[id].en or res.items[id].enl
end

-- Returns total orb count and the name of the single orb (if count == 1).
local function Scan_Orbs()
    local inv = windower.ffxi.get_items(0)
    if not inv then return 0, nil end

    local want = {}
    for _, name in ipairs(BCNM_ORBS) do
        want[Lower(name)] = name
    end

    local total = 0
    local only_name = nil

    for i = 1, (inv.max or 80) do
        local it = inv[i]
        if it and it.id and it.id ~= 0 then
            local n = Item_Name(it.id)
            if n and want[Lower(n)] then
                local c = it.count or 1
                total = total + c
                only_name = want[Lower(n)]
            end
        end
    end

    if total == 1 then
        return 1, only_name
    end
    return total, nil
end

local function Mob_Dist(mob, me)
    if type(mob.distance) == 'number' and mob.distance >= 0 then
        return math.sqrt(mob.distance)
    end
    if not me or type(mob.x) ~= 'number' then return 999 end
    local dx = mob.x - me.x
    local dy = (mob.y or 0) - (me.y or 0)
    return math.sqrt(dx * dx + dy * dy)
end

local function Idle_Long_Enough()
    local player = windower.ffxi.get_player()
    if not player or player.status ~= 0 then
        idle_since = nil
        return false
    end
    if not idle_since then
        idle_since = os.clock()
        return false
    end
    return (os.clock() - idle_since) >= IDLE_NEED
end

local function Target_Mob(mob)
    if not mob or not mob.id then return false end
    local player = windower.ffxi.get_player()
    if not player then return false end
    local packets = require('packets')
    local ok = pcall(function()
        packets.inject(packets.new('incoming', 0x058, {
            ['Player'] = player.id,
            ['Target'] = mob.id,
            ['Player Index'] = player.index,
        }))
    end)
    return ok and true or false
end

local function Find_Nearest_Circle()
    local player = windower.ffxi.get_player()
    if not player then return nil end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me then return nil end

    local best, best_d = nil, OPEN_RANGE
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Circle(mob) then
            local seen = traded_ids[mob.id]
            if not seen or (os.clock() - seen) > 30 then
                local d = Mob_Dist(mob, me)
                if d < best_d then
                    best, best_d = mob, d
                end
            end
        end
    end
    return best
end

-- manual = true: the "Trade Orb Now" button. Works with the auto toggle OFF and
-- tells you why when it does nothing.
function Bcnm_Try_Trade(manual)
    if not manual and not Bcnm_Trade_On() then return false end
    if not In_Bcnm_Entry_Zone() then
        if manual then Say('Not in a BCNM entry zone.') end
        return false
    end
    if not manual then
        if os.clock() - last_try < GAP then return false end
        if isCasting or (isBusy or 0) > 0 then return false end
        if not Idle_Long_Enough() then return false end
    elseif isCasting then
        return false
    end

    -- A circle you are already targeting (within range) is used as it is.
    local circle, targeted = nil, false
    local cur = windower.ffxi.get_mob_by_target('t')
    if cur and Is_Circle(cur) then
        local pl = windower.ffxi.get_player()
        local me = pl and windower.ffxi.get_mob_by_id(pl.id)
        local seen = traded_ids[cur.id]
        if me and Mob_Dist(cur, me) <= OPEN_RANGE and (not seen or (os.clock() - seen) > 30) then
            circle, targeted = cur, true
        end
    end
    if not circle then circle = Find_Nearest_Circle() end
    if not circle then
        if manual then Say('No Burning Circle in range. Target it and try again.') end
        return false
    end

    local count, orb_name = Scan_Orbs()
    if count == 0 then
        if manual then Say('No BCNM orb in inventory.') end
        return false
    end

    if count > 1 then
        if os.clock() - last_multi_msg > 15 then
            last_multi_msg = os.clock()
            Say('Multiple Orbs detected. Please Manual Trade. Good Luck on Loot!')
        end
        last_try = os.clock()
        return false
    end

    -- Exactly one orb.
    last_try = os.clock()
    traded_ids[circle.id] = os.clock()

    if not targeted then
        Target_Mob(circle)
    end

    coroutine.schedule(function()
        local t = windower.ffxi.get_mob_by_target('t')
        if not (t and t.id == circle.id) then
            Target_Mob(circle)
            coroutine.sleep(0.25)
        end
        -- Trade the single orb to the circle with /item, like the Forbidden Key.
        windower.send_command(string.format('input /item "%s" <t>', orb_name))
        isBusy = math.max(isBusy or 0, 3)
    end, targeted and 0 or 0.35)

    return true
end

function Bcnm_Tick()
    if Bcnm_Trade_On() then
        Bcnm_Try_Trade()
    end
end

windower.register_event('load', function()
    if settings and settings.bcnm_trade ~= nil then
        bcnm_trade = settings.bcnm_trade and true or false
    end
    traded_ids = {}
    last_try = 0
    idle_since = nil
end)

windower.register_event('zone change', function()
    traded_ids = {}
    last_try = 0
    idle_since = nil
end)
