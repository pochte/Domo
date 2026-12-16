-- MONITORWATCH
-- If you drag the game window to another monitor, the Domo panel's clicks can stop
-- working until Domo is reloaded. This watches the window/screen values Windower reports
-- and reloads Domo by itself when they change. If your setup changes nothing Windower can
-- see, nothing happens: reload with  //lua reload domo  (the Settings tab has a button).
--
--   //domo reload      (Domo's existing reload; saves settings and restarts if it was running)

local CHECK_SECONDS = 2
local MIN_GAP_SECONDS = 30      -- never reload more often than this
local last_reload = -999
local last_signature = nil

local function Signature()
    local ok, s = pcall(windower.get_windower_settings)
    if not ok or type(s) ~= 'table' then
        return nil
    end
    local keys = {}
    for k, v in pairs(s) do
        local name = tostring(k):lower()
        local t = type(v)
        if (t == 'number' or t == 'boolean' or t == 'string')
            and (name:find('res') or name:find('width') or name:find('height') or name:find('window')
                or name:find('monitor') or name:find('dpi') or name:find('scale') or name:find('fullscreen')
                or name:find('_x') or name:find('_y') or name == 'x' or name == 'y') then
            keys[#keys + 1] = tostring(k) .. '=' .. tostring(v)
        end
    end
    table.sort(keys)
    return table.concat(keys, ';')
end

function Domo_Reload(reason)
    last_reload = os.clock()
    windower.add_to_chat(2, '[Domo] Reloading Domo' .. (reason and (' (' .. reason .. ')') or '') .. ' ...')
    -- Use Domo's own reload (saves your settings, restarts if it was running).
    windower.send_command((((_addon and _addon.name) or 'Domo')) .. ' reload')
end

local function Tick()
    local sig = Signature()
    if not sig then
        return
    end
    if last_signature and sig ~= last_signature then
        last_signature = sig
        if os.clock() - last_reload >= MIN_GAP_SECONDS then
            Domo_Reload('the game window changed screen or size')
        end
        return
    end
    last_signature = sig
end

coroutine.schedule(function()
    while true do
        coroutine.sleep(CHECK_SECONDS)
        pcall(Tick)
    end
end, 8)
