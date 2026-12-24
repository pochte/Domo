-- Domo DEBUG :: Off by default
-- //domo debug on    start a session (or the Debug Log button in Settings)
-- //domo debug off   stop it and zip it
-- //domo debug status
-- A session writes debug/sessions/debug_<date>_<time>_domo-<version>.log while it runs, then
-- packs it into a .zip of the same name when it stops (manual stop, 30 minute limit, size
-- limit, or Domo unloading) so it can simply be sent over. The log holds: Debug.Log traces
-- (targeting, selection, COR...), every "[Domo]" chat line, every command Domo sent to the
-- game, errors that pcall swallowed, a state line every 10 s, and chest-logic traces.
Debug = Debug or {}
Debug.enabled = Debug.enabled or false
Debug.session = Debug.session or nil
Debug.echo = Debug.echo or false          -- true: also print every trace line in chat
Debug.MAX_SECONDS = 30 * 60
Debug.MAX_BYTES = 10 * 1024 * 1024
Debug._events_installed = Debug._events_installed or false
Debug._attack_wrapper_installed = Debug._attack_wrapper_installed or false
Debug._unload_installed = Debug._unload_installed or false
Debug._last_target_id = Debug._last_target_id or nil
local SESSION_DIR = windower.addon_path .. 'debug/sessions/'
local real_pcall = Debug._real_pcall or pcall
Debug._real_pcall = real_pcall

-- ZIP (store only, no external tools) ---------------------------------------------------
local bit_ok, bit = real_pcall(require, 'bit')
local band, bxor, rshift
if bit_ok and bit then
    band, bxor, rshift = bit.band, bit.bxor, bit.rshift
else
    -- slow arithmetic fallback; Windower ships `bit`, so this is only a safety net
    local function norm(a) return a % 4294967296 end
    bxor = function(a, b)
        a, b = norm(a), norm(b)
        local r, p = 0, 1
        for _ = 1, 32 do
            if (a % 2) ~= (b % 2) then r = r + p end
            a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
        end
        return r
    end
    band = function(a, b)
        a, b = norm(a), norm(b)
        local r, p = 0, 1
        for _ = 1, 32 do
            if (a % 2) == 1 and (b % 2) == 1 then r = r + p end
            a, b, p = math.floor(a / 2), math.floor(b / 2), p * 2
        end
        return r
    end
    rshift = function(a, n) return math.floor(norm(a) / 2 ^ n) end
end
local crc_table
local function CRC32(s)
    if not crc_table then
        crc_table = {}
        for i = 0, 255 do
            local c = i
            for _ = 1, 8 do
                if band(c, 1) == 1 then c = bxor(rshift(c, 1), 0xEDB88320) else c = rshift(c, 1) end
            end
            crc_table[i] = c
        end
    end
    local crc = 0xFFFFFFFF
    for i = 1, #s do
        crc = bxor(crc_table[band(bxor(crc, s:byte(i)), 0xFF)], rshift(crc, 8))
    end
    return bxor(crc, 0xFFFFFFFF) % 4294967296
end
local function LE16(n) n = n % 65536 return string.char(n % 256, math.floor(n / 256)) end
local function LE32(n)
    n = n % 4294967296
    return string.char(n % 256, math.floor(n / 256) % 256, math.floor(n / 65536) % 256, math.floor(n / 16777216) % 256)
end
-- files = { {name=, data=}, ... } -> zip file bytes
local function Build_Zip(files)
    local t = os.date('*t')
    local dos_time = t.hour * 2048 + t.min * 32 + math.floor(t.sec / 2)
    local dos_date = math.max(0, t.year - 1980) * 512 + t.month * 32 + t.day
    local out, central, offset = {}, {}, 0
    for _, f in ipairs(files) do
        local crc, size = CRC32(f.data), #f.data
        local header = 'PK\3\4' .. LE16(20) .. LE16(0) .. LE16(0) .. LE16(dos_time) .. LE16(dos_date)
            .. LE32(crc) .. LE32(size) .. LE32(size) .. LE16(#f.name) .. LE16(0) .. f.name
        out[#out + 1] = header
        out[#out + 1] = f.data
        central[#central + 1] = 'PK\1\2' .. LE16(20) .. LE16(20) .. LE16(0) .. LE16(0) .. LE16(dos_time) .. LE16(dos_date)
            .. LE32(crc) .. LE32(size) .. LE32(size) .. LE16(#f.name) .. LE16(0) .. LE16(0) .. LE16(0) .. LE16(0)
            .. LE32(0) .. LE32(offset) .. f.name
        offset = offset + #header + size
    end
    local cd = table.concat(central)
    out[#out + 1] = cd
    out[#out + 1] = 'PK\5\6' .. LE16(0) .. LE16(0) .. LE16(#files) .. LE16(#files) .. LE32(#cd) .. LE32(offset) .. LE16(0)
    return table.concat(out)
end
Debug._Build_Zip = Build_Zip

-- SESSION LOG ----------------------------------------------------------------------------
local hooks = {}
local last_err, last_err_time, last_err_repeat = nil, 0, 0
function Debug.Tag(tag, message)
    local s = Debug.session
    if not Debug.enabled or not s or not s.file then
        return
    end
    local line = string.format('[%s] %-6s | %s\n', os.date('%H:%M:%S'), tostring(tag), tostring(message or ''))
    local ok = real_pcall(function()
        s.file:write(line)
        s.bytes = s.bytes + #line
        s.lines = s.lines + 1
        if s.lines % 25 == 0 or tag == 'ERROR' then
            s.file:flush()
        end
    end)
    if not ok then
        s.file = nil
    end
    if Debug.echo and hooks.chat then
        hooks.chat(207, '[Domo DEBUG] ' .. tostring(message or ''))
    end
end
function Debug.Log(message)
    Debug.Tag('TRACE', message)
end
function Debug.Heartbeat()
    real_pcall(function()
        local info = windower.ffxi.get_info() or {}
        local p = windower.ffxi.get_player() or {}
        local t = windower.ffxi.get_mob_by_target('t')
        local party = windower.ffxi.get_party() or {}
        Debug.Tag('STATE', string.format(
            'zone=%s job=%s/%s status=%s hp=%s mp=%s | target=%s hpp=%s dist=%s | engine=%s hold=%s busy=%s casting=%s locked=%s pending_cmds=%s join=%s party=%s',
            tostring(info.zone), tostring(p.main_job), tostring(p.sub_job), tostring(p.status),
            tostring(p.vitals and p.vitals.hp), tostring(p.vitals and p.vitals.mp),
            tostring(t and t.name), tostring(t and t.hpp),
            t and t.distance and string.format('%.1f', math.sqrt(t.distance)) or 'nil',
            tostring(Start_Engine), tostring(party_hold), tostring(isBusy), tostring(isCasting),
            tostring(combat_locked_target_id),
            tostring(Party_Pending_Command_Count and Party_Pending_Command_Count() or 0),
            tostring(party_join_active), tostring(party.party1_count)))
    end)
end
local function Install_Hooks()
    if hooks.installed then return end
    hooks.installed = true
    hooks.chat = windower.add_to_chat
    windower.add_to_chat = function(color, text, ...)
        if Debug.enabled and type(text) == 'string' and text:find('^%[Domo') and not text:find('^%[Domo DEBUG%]') then
            Debug.Tag('SAY', text)
        end
        return hooks.chat(color, text, ...)
    end
    hooks.pcall = pcall
    pcall = function(f, ...)
        local r = { n = 0 }
        local function pack(...) r.n = select('#', ...) for i = 1, r.n do r[i] = (select(i, ...)) end end
        pack(real_pcall(f, ...))
        if not r[1] and Debug.enabled then
            local err = tostring(r[2])
            if not err:find('module .- not found') then
                if err == last_err and os.time() - last_err_time < 5 then
                    last_err_repeat = last_err_repeat + 1
                else
                    if last_err_repeat > 0 then Debug.Tag('ERROR', '(previous error repeated ' .. last_err_repeat .. ' more times)') end
                    last_err, last_err_repeat = err, 0
                    Debug.Tag('ERROR', err .. '  [swallowed by pcall]')
                end
                last_err_time = os.time()
            end
        end
        return unpack(r, 1, r.n)
    end
end
local function Remove_Hooks()
    if not hooks.installed then return end
    if windower.add_to_chat ~= hooks.chat then
        windower.add_to_chat = hooks.chat
    end
    pcall = hooks.pcall
    hooks.installed = false
end
function Debug.Start()
    if Debug.session then
        return true
    end
    real_pcall(windower.create_path, SESSION_DIR)
    local version = (_addon and _addon.version) or 'unknown'
    local name = 'debug_' .. os.date('%Y-%m-%d_%H-%M-%S') .. '_domo-' .. version
    local path = SESSION_DIR .. name .. '.log'
    local file = io.open(path, 'wb')
    if not file then
        windower.add_to_chat(167, '[Domo] Could not create ' .. path)
        Debug.enabled = false
        return false
    end
    Debug.session = { name = name, path = path, file = file, started = os.time(), bytes = 0, lines = 0 }
    Debug.enabled = true
    local info = windower.ffxi.get_info() or {}
    local p = windower.ffxi.get_player() or {}
    Debug.Tag('START', string.format('Domo %s | %s | zone=%s job=%s/%s lvl=%s', version, os.date('%Y-%m-%d %H:%M:%S'),
        tostring(info.zone), tostring(p.main_job), tostring(p.sub_job), tostring(p.main_job_level)))
    Debug.Tag('START', 'limit: 30 minutes. Stop with //domo debug off')
    Install_Hooks()
    Debug.Heartbeat()
    local session = Debug.session
    coroutine.schedule(function()
        while Debug.session == session do
            coroutine.sleep(10)
            if Debug.session ~= session then return end
            Debug.Heartbeat()
            if session.file then real_pcall(function() session.file:flush() end) end
            if os.time() - session.started >= Debug.MAX_SECONDS then
                Debug.Stop('30 minute limit reached')
                return
            elseif session.bytes >= Debug.MAX_BYTES then
                Debug.Stop('log size limit reached')
                return
            end
        end
    end, 10)
    windower.add_to_chat(207, '[Domo] Debug: ON (auto-stops in 30 min). Logging to debug/sessions/' .. name .. '.log')
    return true
end
function Debug.Stop(reason)
    local s = Debug.session
    if not s then
        Debug.enabled = false
        return
    end
    Debug.Heartbeat()
    Debug.Tag('STOP', tostring(reason or 'stopped') .. ' | ' .. s.lines .. ' lines, ' .. (os.time() - s.started) .. ' s')
    Debug.enabled = false
    Debug.session = nil
    Remove_Hooks()
    real_pcall(function() s.file:flush() s.file:close() end)
    local zip_path = SESSION_DIR .. s.name .. '.zip'
    local saved = false
    local fh = io.open(s.path, 'rb')
    if fh then
        local data = fh:read('*a')
        fh:close()
        local zf = io.open(zip_path, 'wb')
        if zf then
            local ok, zip = real_pcall(Build_Zip, { { name = 'debug.log', data = data } })
            if ok and zf:write(zip) then
                saved = true
            end
            zf:close()
        end
    end
    if saved then
        os.remove(s.path)
        windower.add_to_chat(207, '[Domo] Debug: OFF. Saved ' .. zip_path .. ' - send me that file.')
    else
        windower.add_to_chat(167, '[Domo] Debug: OFF. Could not zip; the raw log is at ' .. s.path)
    end
end
function Debug.Set_Enabled(enabled)
    if enabled then
        Debug.Start()
    else
        Debug.Stop('stopped by user')
    end
end
function Debug.Status()
    local s = Debug.session
    if not s then
        return 'OFF'
    end
    return string.format('ON (%d s of %d s, %d lines)', os.time() - s.started, Debug.MAX_SECONDS, s.lines)
end
function Debug.Target(prefix, mob)
    if not Debug.enabled then
        return
    end
    if mob then
        local distance = mob.distance and math.sqrt(mob.distance)
        Debug.Log(string.format('%s | name=%s id=%s index=%s hpp=%s claim=%s dist=%s', prefix, tostring(mob.name), tostring(mob.id), tostring(mob.index), tostring(mob.hpp), tostring(mob.claim_id), distance and string.format('%.2f', distance) or 'nil'))
    else
        Debug.Log(prefix .. ' | TARGET=nil')
    end
end
function Debug.State(prefix)
    if not Debug.enabled then
        return
    end
    local target = windower.ffxi.get_mob_by_target('t')
    Debug.Log(string.format('%s | managed=%s locked=%s pending=%s engage_sent=%s combat_started=%s', prefix, tostring(managed_target_id), tostring(combat_locked_target_id), tostring(pending_target_id), tostring(engage_sent_target_id), tostring(combat_started)))
    Debug.Target('<t>', target)
end
function Debug.Target_Changed(target)
    local target_id = target and target.id
    if not Debug.enabled or target_id == Debug._last_target_id then
        return
    end
    Debug.Target('!!! <t> CHANGED !!!', target)
    Debug.State('TARGET CHANGE OBSERVED')
    Debug._last_target_id = target_id
end
if not Debug._events_installed then
    windower.register_event('outgoing chunk', function(id, data)
        if not Debug.enabled or id ~= 0x01A then
            return
        end
        local ok, action = pcall(packets.parse, 'outgoing', data)
        if not ok or not action then
            Debug.Log('>>> OUTGOING 0x01A PARSE FAILED <<<')
            return
        end
        local player = windower.ffxi.get_player()
        local target_id = action.Target
        local target = target_id and windower.ffxi.get_mob_by_id(target_id)
        Debug.Log(string.format('>>> OUTGOING 0x01A <<< category=%s target=%s id=%s index=%s param=%s status=%s managed=%s locked=%s pending=%s engage_sent=%s combat_started=%s', tostring(action.Category), tostring(target and target.name or 'UNKNOWN'), tostring(target_id), tostring(action['Target Index']), tostring(action.Param), tostring(player and player.status), tostring(managed_target_id), tostring(combat_locked_target_id), tostring(pending_target_id), tostring(engage_sent_target_id), tostring(combat_started)))
        if target then
            Debug.Target('OUTGOING PACKET TARGET', target)
        end
    end)
    Debug._events_installed = true
end
if not Debug._077_installed then
    -- Party permission / level sync packet. Logs the raw bytes so a sync
    -- done from the menu can be compared with the one Domo injects.
    windower.register_event('outgoing chunk', function(id, data)
        if not Debug.enabled or id ~= 0x077 then
            return
        end
        local hex = {}
        for i = 1, #data do
            hex[#hex + 1] = string.format('%02X', data:byte(i))
        end
        Debug.Log('>>> OUTGOING 0x077 (group change) <<< ' .. #data .. ' bytes: ' .. table.concat(hex, ' '))
    end)
    Debug._077_installed = true
end
if not Debug._attack_wrapper_installed then
    Debug._original_send_command = windower.send_command
    windower.send_command = function(command)
        local cmd = tostring(command or '')
        local lower_cmd = string.lower(cmd)
        if Debug.enabled then
            Debug.Tag('CMD', cmd)
        end
        if string.find(lower_cmd, '/attack on', 1, true) then
            local player = windower.ffxi.get_player()
            local target = windower.ffxi.get_mob_by_target('t')
            if Debug.enabled then
                Debug.Log(string.format('[Domo ATTACK TRACE] /attack on | target=%s id=%s status=%s managed=%s locked=%s engage_sent=%s', tostring(target and target.name), tostring(target and target.id), tostring(player and player.status), tostring(managed_target_id), tostring(combat_locked_target_id), tostring(engage_sent_target_id)))
                Debug.Log('[Domo ATTACK TRACE] CALL STACK:\n' .. debug.traceback('ATTACK ON REQUEST', 2))
            end
            -- Soft safety: only hard-block when already engaged.
            -- No lock / wrong <t> used to silent-drop /attack and leave the
            -- character staring. Prefer reselecting the locked mob and allowing
            -- the command through so Target_Monitor / Engage_Target can recover.
            if player and player.status == 1 then
                if Debug.enabled then Debug.Log('[Domo ATTACK TRACE] SKIPPED /attack on -- ALREADY ENGAGED') end
                return
            end
            if combat_locked_target_id then
                if (not target) or (not target.id) or (target.id ~= combat_locked_target_id) then
                    local locked = windower.ffxi.get_mob_by_id(combat_locked_target_id)
                    if locked and locked.valid_target then
                        if Debug.enabled then
                            Debug.Log('[Domo ATTACK TRACE] <t> mismatch -- reselecting locked target then /attack')
                        end
                        if Select_Target then
                            Select_Target(locked)
                        elseif Select_Target_By_Id then
                            Select_Target_By_Id(locked)
                        end
                    elseif Debug.enabled then
                        Debug.Log('[Domo ATTACK TRACE] locked id gone; allowing /attack anyway')
                    end
                end
            elseif Debug.enabled then
                Debug.Log('[Domo ATTACK TRACE] /attack with no combat lock (allowed)')
            end
        end
        return Debug._original_send_command(command)
    end
    Debug._attack_wrapper_installed = true
end
if not Debug._unload_installed then
    windower.register_event('unload', function()
        if Debug.session then
            Debug.Stop('Domo unloaded')
        end
    end)
    Debug._unload_installed = true
end