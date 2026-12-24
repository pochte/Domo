-- ============================================================================
-- BATCH E: Low-Priority "View Non-UI Commands" Helper (Settings Section)
-- Displays all chat / console commands not exposed as buttons in the UI.
-- Allowed even when Global Silence Mode is ON (uses 'commands' category).
-- ============================================================================
local NonUICommands = {}
NonUICommands.LIST = {
    { cmd = '//domo start | stop | hold',              desc = 'Start, stop, or pause automation without changing role' },
    { cmd = '//domo set <Player> <role>',              desc = 'Assign an operating Mode (leader/follower) or Group Role (DPS/Nuke/Buff/Puller/Healer) across party' },
    { cmd = '/p The leader is <Player>',               desc = 'Explicit party chat command to transfer leader authority' },
    { cmd = '/p Trust Check',                          desc = 'Finish current fight, scan party players, and fill missing trust slots' },
    { cmd = '//domo pullmode on | off',                desc = 'Toggle Pull Mode state machine directly via command' },
    { cmd = '//domo wsmode <mode>',                    desc = 'Set WS behaviour: smart, preset, spam, none' },
    { cmd = '//domo wschain list | new | clear | add ...',    desc = 'Edit the five-step Preset Chain; add exact WS names, skillchain properties, or elements' },
    { cmd = '//domo rangedws ranged | melee',          desc = 'Switch RNG/COR WS mode between Ranged and Melee' },
    { cmd = '//domo convert idle | safe | whenever',   desc = 'Set RDM Convert safety mode' },
    { cmd = '//domo impact on | off',                  desc = 'Toggle auto-casting Impact whenever recast is up' },
    { cmd = '//domo silence on | off',                 desc = 'Toggle Global Silence Mode (Settings/Display output only)' },
    { cmd = '//domo trusted add <name>',                desc = 'Add a player to the trusted party-command list' },
    { cmd = '//domo trusted remove <name>',             desc = 'Remove a player from the trusted party-command list' },
    { cmd = '//domo trusted list | clear',              desc = 'Show or clear the trusted player list' },
    { cmd = '//domo trust all',                          desc = 'Allow anyone who knows the join phrase to request an invite' },
    { cmd = '//domo joinmode list',                      desc = 'Restrict join-phrase invitations to trusted players' },
    { cmd = '//domo mount set "Mount Name"',            desc = 'Select the mount Domo should use' },
    { cmd = '//domo mount toggle',                       desc = 'Mount or dismount using the selected mount' },
    { cmd = '//domo mount hotkey <key>',                 desc = 'Change the mount toggle hotkey (e.g. !.)' },
    { cmd = '//domo mount status',                       desc = 'Show the selected mount and current hotkey' },
}
function NonUICommands.print_all()
    windower.add_to_chat(207, '=== Domo Non-UI Commands ===')
    for _, entry in ipairs(NonUICommands.LIST) do
        windower.add_to_chat(207, string.format('  %s  -- %s', entry.cmd, entry.desc))
    end
    windower.add_to_chat(207, '============================')
end
return NonUICommands
