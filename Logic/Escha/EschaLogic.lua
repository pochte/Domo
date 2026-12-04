-- ESCHA LOGIC
-- Opens Emblazoned Reliquary within 4 yalms (target + Enter).
-- No keys. Loot is the player's problem.
-- Must be idle 2 seconds before auto-open. Session open counter.

escha_chests = escha_chests or false
escha_chests_opened = escha_chests_opened or 0

local last_try = 0
local tried = {}
local GAP = 2.8
local FORGET = 60
local OPEN_RANGE = 4
local IDLE_NEED = 2.0
local opening = false
local idle_since = nil

local packets = require('packets')

local COLOR_KEYS = {
    blue = 'escha_chest_blue',
    red = 'escha_chest_red',
    gold = 'escha_chest_gold',
    white = 'escha_chest_white',
    temp = 'escha_chest_temp',
}

local function Chest_On(key)
    if not settings then return true end
    local v = settings[key]
    if v == nil then return true end
    return v and true or false
end

function Escha_Chest_Blue()  return Chest_On(COLOR_KEYS.blue) end
function Escha_Chest_Red()   return Chest_On(COLOR_KEYS.red) end
function Escha_Chest_Gold()  return Chest_On(COLOR_KEYS.gold) end
function Escha_Chest_White() return Chest_On(COLOR_KEYS.white) end
function Escha_Chest_Temp()  return Chest_On(COLOR_KEYS.temp) end

function Escha_Toggle_Color(which)
    local key = COLOR_KEYS[which]
    if not key or not settings then return false end
    local cur = settings[key]
    if cur == nil then cur = true end
    settings[key] = not cur
    if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    return settings[key]
end

function Escha_Chests_On()
    if settings and settings.escha_chests ~= nil then
        escha_chests = settings.escha_chests and true or false
    end
    return escha_chests and true or false
end

function Escha_Toggle_Chests()
    escha_chests = not Escha_Chests_On()
    if settings then
        settings.escha_chests = escha_chests
        if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
    end
    return escha_chests
end

function Escha_Chest_Count()
    return escha_chests_opened or 0
end

function Escha_Chest_Count_Reset()
    escha_chests_opened = 0
    return 0
end

local function In_Escha()
    local info = windower.ffxi.get_info()
    if not info or not info.zone then return false end
    local zn = res and res.zones and res.zones[info.zone]
    local name = zn and (zn.en or zn.english or '') or ''
    name = string.lower(name)
    if name:find('escha', 1, true) or name:find('reisenjima', 1, true) then
        return true
    end
    local z = info.zone
    return z == 288 or z == 289 or z == 291
end

local function Is_Reliquary(mob)
    if not mob or not mob.name or not mob.id then return false end
    local n = string.lower(mob.name)
    return n:find('reliquary', 1, true) ~= nil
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
    local ok = pcall(function()
        packets.inject(packets.new('incoming', 0x058, {
            ['Player'] = player.id,
            ['Target'] = mob.id,
            ['Player Index'] = player.index,
        }))
    end)
    return ok and true or false
end

local function Find_Nearest_Reliquary(max_d)
    local player = windower.ffxi.get_player()
    if not player then return nil end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me then return nil end

    local now = os.clock()
    local best, best_d = nil, max_d
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Reliquary(mob) then
            local seen = tried[mob.id]
            if not seen or (now - seen) > FORGET then
                local d = Mob_Dist(mob, me)
                if d < best_d then
                    best, best_d = mob, d
                end
            end
        end
    end
    return best
end

function Escha_Open_Nearby_Chest()
    if not Escha_Chests_On() then return false end
    if not In_Escha() then return false end
    if opening then return false end
    if os.clock() - (last_try or 0) < GAP then return false end
    if isCasting or (isBusy or 0) > 0 then return false end
    if not Idle_Long_Enough() then return false end

    local best = Find_Nearest_Reliquary(OPEN_RANGE)
    if not best then return false end

    opening = true
    last_try = os.clock()

    Target_Mob(best)

    coroutine.schedule(function()
        local player = windower.ffxi.get_player()
        local me = player and windower.ffxi.get_mob_by_id(player.id)
        local live = windower.ffxi.get_mob_by_id(best.id)
        local t = windower.ffxi.get_mob_by_target('t')

        if not (t and t.id == best.id) then
            Target_Mob(best)
            coroutine.sleep(0.2)
            t = windower.ffxi.get_mob_by_target('t')
            live = windower.ffxi.get_mob_by_id(best.id) or live
        end

        local d = live and Mob_Dist(live, me) or 999
        if d > OPEN_RANGE then
            opening = false
            return
        end

        tried[best.id] = os.clock()
        escha_chests_opened = (escha_chests_opened or 0) + 1
        windower.send_command('setkey enter down; wait 0.15; setkey enter up')
        isBusy = math.max(isBusy or 0, 2)
        opening = false
    end, 0.4)

    return true
end

function Escha_Tick()
    if Escha_Chests_On() then
        Escha_Open_Nearby_Chest()
    end
end

windower.register_event('load', function()
    if settings and settings.escha_chests ~= nil then
        escha_chests = settings.escha_chests and true or false
    end
    tried = {}
    last_try = 0
    opening = false
    idle_since = nil
    escha_chests_opened = 0
end)

windower.register_event('zone change', function()
    tried = {}
    last_try = 0
    opening = false
    idle_since = nil
    escha_chests_opened = 0
end)
