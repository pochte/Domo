-- MountLogic.lua — saved mount selection and toggle hotkey.
-- The current mount ID is read from the player's 0x037 update packet.
local packets = require('packets')
local resources = require('resources')
settings.mount_name = settings.mount_name or ''
settings.mount_hotkey = settings.mount_hotkey or '^e'
local current_mount_id = nil
local bound_hotkey = nil
local function save_settings()
    if Domo_Save_Player_Settings then
        Domo_Save_Player_Settings(true)
    else
        local player = windower.ffxi.get_player()
        if player and config then pcall(config.save, settings, player.name) end
    end
end
local function is_mounted()
    local player = windower.ffxi.get_player()
    if not player or type(player.buffs) ~= 'table' then return false end
    for _, buff in pairs(player.buffs) do
        if buff == 252 then return true end
    end
    return false
end
local function mount_name_from_id(id)
    local mount = id and resources.mounts[id]
    return mount and (mount.name or mount.en) or nil
end
local function bind_hotkey()
    local key = tostring(settings.mount_hotkey or '^e')
    local modifiers, base_key = key:match('^([%^!@#~]*)(.+)$')
    if not modifiers then return end
    local windower_key
    if base_key:sub(1, 1) == '%' then
        windower_key = modifiers .. base_key
    else
        windower.send_command('unbind ' .. modifiers .. base_key)
        windower_key = modifiers .. '%' .. base_key
    end
    if bound_hotkey and bound_hotkey ~= windower_key then
        windower.send_command('unbind ' .. bound_hotkey)
    end
    -- '%' means the shortcut only fires while the game chat box is closed.
    windower.send_command('bind ' .. windower_key .. ' //domo mount toggle')
    bound_hotkey = windower_key
end
function Mount_Bind_Hotkey()
    bind_hotkey()
end
function Mount_Set_Current()
    if not is_mounted() then
        windower.add_to_chat(167, '[Domo] Ride the mount you want first, then press Set Mount.')
        return false
    end
    local name = mount_name_from_id(current_mount_id)
    if not name then
        windower.add_to_chat(167, '[Domo] I could not read your current mount yet. Dismount, mount again, then press Set Mount.')
        return false
    end
    settings.mount_name = name
    save_settings()
    windower.add_to_chat(207, '[Domo] Selected mount: ' .. name)
    return true
end
function Mount_Toggle()
    if is_mounted() then
        windower.send_command('input /dismount')
        return true
    end
    local name = settings.mount_name
    if not name or name == '' then
        windower.add_to_chat(167, '[Domo] No mount selected. Ride one and press Set Mount, or use //domo mount set "Mount Name".')
        return false
    end
    windower.send_command('input /mount "' .. name:gsub('"', '') .. '"')
    return true
end
function Mount_Hotkey_Help()
    windower.add_to_chat(207, '[Domo] Change the mount shortcut with: //domo mount hotkey !.')
    windower.add_to_chat(207, '[Domo] Examples: !. = Alt+., ^e = Ctrl+E, !e = Alt+E, ~e = Shift+E.')
end
function Mount_Command(args)
    local sub = (args and args[2]) or 'toggle'
    if sub == 'toggle' or sub == 'mount' then
        Mount_Toggle()
        return true
    elseif sub == 'set' then
        local name = table.concat(args, ' ', 3):gsub('^"', ''):gsub('"$', '')
        if name == '' then
            windower.add_to_chat(167, '[Domo] Usage: //domo mount set "Mount Name"')
            return true
        end
        local wanted = name:lower()
        local found = nil
        for id, mount in pairs(resources.mounts) do
            local candidate = (mount.name or mount.en or '')
            if candidate:lower() == wanted then found = candidate; break end
        end
        if not found then
            windower.add_to_chat(167, '[Domo] Unknown mount: ' .. name)
            return true
        end
        settings.mount_name = found
        save_settings()
        windower.add_to_chat(207, '[Domo] Selected mount: ' .. found)
        return true
    elseif sub == 'hotkey' then
        local key = args[3]
        if not key or key == '' then
            Mount_Hotkey_Help()
            return true
        end
        key = key:gsub('%s+', '')
        if #key > 12 or not key:match('^[%^!@#~]*[%w%p]+$') then
            windower.add_to_chat(167, '[Domo] Invalid hotkey. Example: //domo mount hotkey !.')
            return true
        end
        settings.mount_hotkey = key
        save_settings()
        bind_hotkey()
        windower.add_to_chat(207, '[Domo] Mount hotkey set to ' .. key .. '.')
        return true
    elseif sub == 'status' then
        windower.add_to_chat(207, '[Domo] Mount: ' .. ((settings.mount_name ~= '' and settings.mount_name) or 'Not set'))
        windower.add_to_chat(207, '[Domo] Hotkey: ' .. tostring(settings.mount_hotkey or '^e'))
        return true
    end
    windower.add_to_chat(207, '[Domo] Commands: //domo mount set "Mount Name" | hotkey ^e | toggle | status')
    return true
end
windower.register_event('incoming chunk', function(id, data)
    if id ~= 0x037 then return end
    local ok, packet = pcall(packets.parse, 'incoming', data)
    if not ok or type(packet) ~= 'table' then return end
    local mount_value = tonumber(packet.Mount)
    if mount_value and mount_value > 0 then
        current_mount_id = mount_value - 1
    elseif mount_value == 0 then
        current_mount_id = nil
    end
end)
bind_hotkey()
windower.register_event('unload', function()
    if bound_hotkey then
        windower.send_command('unbind ' .. bound_hotkey)
        bound_hotkey = nil
    end
end)
