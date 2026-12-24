-- sections/controls.lua — Controls tab
-- Party controls, primary Mode, Group Role, combat settings and targeting.
-- Helpers from UI_H (set by UI.lua before dofile).
local H = UI_H or {}
local Run = H.Run
local On_Off = H.On_Off
local Cycle_Button = H.Cycle_Button
local Zone_Group = H.Zone_Group
local Trust_Slots = H.Trust_Slots
local Bump_Radius = H.Bump_Radius
local Radius_Tip = H.Radius_Tip
local With_Target = H.With_Target
local ROLE_CYCLE = H.ROLE_CYCLE
local GROUP_ROLE_CYCLE = H.GROUP_ROLE_CYCLE
local WS_CYCLE = H.WS_CYCLE
local WS_TP_CYCLE = H.WS_TP_CYCLE
local SKIN_CYCLE = H.SKIN_CYCLE
local cleanup_collapsed = H.cleanup_collapsed
local Accordion_Open_Group = H.Accordion_Open_Group

-- Small adapters used by the controls and targeting UI.
local PartyCommands = require('Logic/Combat/Party/PartyCommands')
function Controls_BatchA_SetLeaderToTarget()
    return PartyCommands.set_leader_to_target()
end
local PullState = require('Logic/Combat/Targeting/PullState')
function Controls_BatchD_TogglePullMode()
    return PullState.toggle()
end
function Controls_BatchD_GetPullModeLabel()
    return 'Pull Mode: ' .. (PullState.is_enabled() and 'ON' or 'OFF')
end
Controls_BatchD_PullTooltip = 'Pull method is selected automatically from main job and subjob.'

UI_SEC_CONTROLS = {
    {
        tab = 1,
        title = 'PARTY: Controls',
        buttons = {
            { label = 'Start/Stop', tip = 'Green = running. Grey = stopped. Click to toggle. Group start/stop for the whole party.',
              start_stop = true,
              active = function() return Start_Engine and true or false end },
            { label = 'Hold', party = 'hold', tip = 'Pause new pulls for the whole party until Start.' },
            { label = 'Session Stats', party = 'tnl', tip = 'Print session EXP / CP / rates to chat.' },
            { label = 'Go Home', party = 'go_home', confirm = true,
              tip = 'Warp out, stop Domo and print stats. Click twice to confirm.' },
        },
    },
    {
        tab = 1,
        title = 'CHARACTER: Modes',
        buttons = {
            ROLE_CYCLE,
            GROUP_ROLE_CYCLE,
        },
    },
    {
        tab = 1,
        title = 'CHARACTER: Skillchain Logic',
        buttons = {
            WS_CYCLE,
            { label = 'Chain Steps',
              tip = 'Click to list the current sequence. Edit it with //domo wschain new, add "Savage Blade" 1000, addprop Fusion 1000, addelement Fire 1000, remove <step>, or clear to restore the profile sequence.',
              dynamic_label = function()
                  local chain = Get_Configured_WS_Chain and Get_Configured_WS_Chain() or {}
                  return 'Chain: ' .. tostring(#chain) .. '/' .. tostring(MAX_WS_CHAIN or 5)
              end,
              run = function() windower.send_command('input //domo wschain list') end },
            WS_TP_CYCLE,
        },
    },
    {
        tab = 1,
        title = 'CHARACTER: Misc',
        buttons = {
            Cycle_Button('Camp', 'Click to change: Free Roam or Camp Mode.', {
                { key = 'free', label = 'Free', run = function()
                    if Set_Location_Mode then Set_Location_Mode('free') end
                end },
                { key = 'camp', label = 'Camp', run = function()
                    if Set_Location_Mode then Set_Location_Mode('camp') end
                end },
            }, function()
                if Is_Camp_Mode and Is_Camp_Mode() then return 'camp' end
                return 'free'
            end),
            { label = 'Danger Mode: OFF',
              tip = 'ON: in zones with a danger list (King Ranperre\'s Tomb), never target near those monsters and warn once per fight if you get within 35 yalms (not while Sneak or Invisible is on). Never stops combat. Default OFF.',
              run = function() Run('danger') end,
              active = function() return Danger_On and Danger_On() end,
              dynamic_label = function()
                  return (Danger_On and Danger_On()) and 'Danger Mode: ON' or 'Danger Mode: OFF'
              end },
            { label = 'Autotarget', On_Off('autotarget', function() return settings.autotarget end),
              tip = 'Turn automatic hunting on or off.' },
            { label = 'Engage',
              tip = 'Green: allow automatic engagement and offensive weaponskills, including jobs whose profile normally stays at casting range. Red: do not start fights or use offensive weaponskills; normal support logic such as buffs, cures, rolls, songs, bubbles and summons continues.',
              run = function()
                  settings.engage = not (settings.engage ~= false)
                  if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
                  windower.add_to_chat(3, '[Domo] Engage: ' .. (settings.engage and 'GREEN' or 'RED'))
              end,
              active = function() return not settings or settings.engage ~= false end,
              red_green_toggle = true,
              dynamic_label = function() return 'Engage' end },
            { label = 'AOE Mode',
              tip = 'AOE nukes + AOE weaponskills (burn parties / farming).',
              run = function()
                  settings.aoe_mode = not settings.aoe_mode
                  if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
                  windower.add_to_chat(3, '[Domo] AOE mode: ' .. tostring(settings.aoe_mode))
              end,
              active = function() return settings and settings.aoe_mode end },
        },
    },
    {
        tab = 1,
        title = 'CHARACTER: Targeting',
        buttons = {
            { label = 'Fight Target', cmd = 'fight', tip = 'Hunt only the monster you have targeted.' },
            { label = 'Clear Target', cmd = 'target', tip = 'Clear the locked hunting target.' },
            { label = 'Level Sync Target', tip = 'Request level sync to your targeted party member.',
              run = With_Target('Level Sync Target', function(name) Run('sync ' .. name) end) },
            { label = 'Level Sync Off', cmd = 'sync off', tip = 'Turn level sync off.' },
            { label = 'Invite Target', leader_only = true, tip = 'Invite your target using the party-join flow.',
              run = With_Target('Invite Target', function(name) Run('join ' .. name) end) },
            { label = 'Cancel Invite', cmd = 'join cancel', tip = 'Cancel a party join in progress.' },
        },
    },
}
