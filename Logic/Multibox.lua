-- MULTIBOX
-- With MIRROR ON, a button you click in this Domo panel is also sent to every OTHER
-- game window on this PC, using Windower's "send" addon:   send @others domo <command>
-- Each window runs it on its own character, so one click drives them all.
--
--   //domo mirror [on|off]      (UI: Settings > Multibox)
--
-- Notes
--  * Only buttons that run a //domo command are mirrored. A command that arrives from
--    another window is NOT mirrored again, so there is no echo loop.
--  * Toggle buttons send an explicit "on" / "off", so windows end up in the same state.
--  * Windows on other computers are not reached by "send"; the party-chat buttons
--    (Start/Stop and the party phrases) already cover those.
--  * Never mirrored: join mode, phrase changes, saved NM/PH/trust lists (personal).

local NEVER = { 'party ', 'joinmode', 'phrase', 'setphrase', 'mirror', 'npc save', 'npc clear', 'nm name add', 'nm ph add', 'sniff' }

local send_loaded = false

function Mirror_On()
    return settings and settings.mirror_clicks and true or false
end

function Mirror_Should_Send(cmdline)
    if not Mirror_On() then
        return false
    end
    local c = string.lower(tostring(cmdline or ''))
    for _, prefix in ipairs(NEVER) do
        if c:sub(1, #prefix) == prefix then
            return false
        end
    end
    return true
end

-- Called by the UI after it has run a command here.
function Mirror_Send(cmdline)
    if not Mirror_Should_Send(cmdline) then
        return
    end
    if not send_loaded then
        send_loaded = true
        windower.send_command('lua load send')   -- harmless if it is already loaded
    end
    windower.send_command('send @others domo ' .. cmdline)
end

function Mirror_Set(on)
    if not settings then
        return
    end
    settings.mirror_clicks = on and true or false
    if Domo_Save_Player_Settings then
        pcall(Domo_Save_Player_Settings, true)
    end
    if on then
        windower.add_to_chat(2, '[Domo] Multibox mirror ON: your clicks are also sent to your other game windows on this PC. Turn it on in each window you click in.')
    else
        windower.add_to_chat(2, '[Domo] Multibox mirror OFF.')
    end
end

function Mirror_Command(args)
    local a = args[2] and string.lower(args[2])
    if a == 'on' then Mirror_Set(true)
    elseif a == 'off' then Mirror_Set(false)
    else Mirror_Set(not Mirror_On()) end
end
