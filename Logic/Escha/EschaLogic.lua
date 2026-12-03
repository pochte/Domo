-- ESCHA LOGIC
-- Opens nearby Emblazoned Reliquary chests in Escha Zi'Tah, Ru'Aun, and Reisenjima.
-- Player takes the loot. Domo does not touch the menu.
-- Color toggles match Abyssea. If the chest name has no color (usual),
-- it opens when at least one color toggle is on.

escha_chests = escha_chests or false
local last_try = 0
local tried = {}
local GAP = 3.0
local FORGET = 90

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

local function Any_Color()
    return Escha_Chest_Blue() or Escha_Chest_Red() or Escha_Chest_Gold()
        or Escha_Chest_White() or Escha_Chest_Temp()
end

local function Color_Allowed(name)
    local n = string.lower(tostring(name or ''))
    if n:find('blue', 1, true) or n:find('azure', 1, true) then return Escha_Chest_Blue() end
    if n:find('red', 1, true) or n:find('ruby', 1, true) then return Escha_Chest_Red() end
    if n:find('gold', 1, true) or n:find('golden', 1, true) or n:find('amber', 1, true) then return Escha_Chest_Gold() end
    if n:find('white', 1, true) or n:find('pearl', 1, true) or n:find('ivory', 1, true) then return Escha_Chest_White() end
    if n:find('temp', 1, true) or n:find('temporary', 1, true) or n:find('brown', 1, true) then return Escha_Chest_Temp() end
    if n:find('reliquary', 1, true) or n:find('chest', 1, true) then return Any_Color() end
    return false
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
    if not mob or not mob.name or not mob.valid_target then return false end
    local n = string.lower(mob.name)
    return n:find('reliquary', 1, true) ~= nil
end

function Escha_Open_Nearby_Chest()
    if not Escha_Chests_On() then return false end
    if not Any_Color() then return false end
    if not In_Escha() then return false end
    if os.clock() - (last_try or 0) < GAP then return false end
    if isCasting or (isBusy or 0) > 0 then return false end

    local player = windower.ffxi.get_player()
    if not player then return false end
    local me = windower.ffxi.get_mob_by_id(player.id)
    if not me or type(me.x) ~= 'number' then return false end

    local now = os.clock()
    local best, best_d = nil, 8
    for _, mob in pairs(windower.ffxi.get_mob_array() or {}) do
        if Is_Reliquary(mob) and Color_Allowed(mob.name) and type(mob.x) == 'number' then
            local seen = tried[mob.id]
            if not seen or (now - seen) > FORGET then
                local dx, dy = mob.x - me.x, mob.y - me.y
                local d = math.sqrt(dx * dx + dy * dy)
                if d < best_d then
                    best, best_d = mob, d
                end
            end
        end
    end
    if not best then return false end

    last_try = now
    tried[best.id] = now
    windower.send_command('input /target ' .. best.id)
    coroutine.schedule(function()
        windower.send_command('setkey enter down; wait 0.15; setkey enter up')
        isBusy = math.max(isBusy or 0, 2)
    end, 0.35)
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
end)
