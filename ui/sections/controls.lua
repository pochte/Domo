-- sections/controls.lua — Controls tab
-- Party commands, character toggles, modes, targeting.
-- Helpers from UI_H (set by UI.lua before dofile)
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
local NUKE_CYCLE = H.NUKE_CYCLE
local WS_CYCLE = H.WS_CYCLE
local SKIN_CYCLE = H.SKIN_CYCLE
local cleanup_collapsed = H.cleanup_collapsed
local Accordion_Open_Group = H.Accordion_Open_Group


UI_SEC_CONTROLS = {
    {
        tab = 1,
        title = 'PARTY: you and the party',
        buttons = {
            { label = 'Start/Stop', tip = 'Green = running. Grey = stopped. Click to toggle. Group start/stop for the whole party.',
              start_stop = true,
              active = function() return Start_Engine and true or false end },
            { label = 'Hold',    party = 'hold',    tip = 'Pause new pulls for the whole party until Start.' },
            { label = 'Session Stats', party = 'tnl', tip = 'Print session EXP / CP / rates to chat.' },
            { label = 'Go Home', party = 'go_home', confirm = true,
              tip = 'Warp out, stop Domo and print stats. Click twice to confirm.' },
        },
    },
    {
        tab = 1,
        title = 'THIS CHARACTER: toggles',
        buttons = {
            { label = 'Buffs',      On_Off('buffs',      function() return settings.buffs_active end), tip = 'Turn buff maintenance on or off.' },
            { label = 'Cure',       On_Off('cure',       function() return settings.cure_active end),  tip = 'Turn automatic curing on or off.' },
            { label = 'Rest',       On_Off('rest',       function() return settings.rest_active end),  tip = 'Turn mage resting on or off.' },
            { label = 'Autotarget', On_Off('autotarget', function() return settings.autotarget end),   tip = 'Turn automatic hunting on or off.' },
            { label = 'Mage Engage', tip = 'Mages only (WHM/BLM/SCH/SMN/GEO + RDM/BLU): engage and WS for TP. Default OFF.',
              run = function()
                  settings.mage_engage = not settings.mage_engage
                  if Domo_Save_Player_Settings then Domo_Save_Player_Settings(true) end
                  windower.add_to_chat(3, '[Domo] Mage engage: ' .. tostring(settings.mage_engage))
              end,
              active = function() return settings and settings.mage_engage end,
              visible = function()
                  local j = tostring(current_job or (windower.ffxi.get_player() and windower.ffxi.get_player().main_job) or '')
                  return ({ WHM=true, BLM=true, SCH=true, SMN=true, GEO=true, RDM=true, BLU=true })[j] or false
              end },
            { label = 'AOE Mode', tip = 'AOE nukes + AOE weaponskills (burn parties / farming).',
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
        title = 'THIS CHARACTER: modes',
        buttons = {
            ROLE_CYCLE,
            NUKE_CYCLE,
            WS_CYCLE,
            -- Camp / Free Roam (location behaviour from CampLogic.lua).
            Cycle_Button('Camp', 'Click to change: Free Roam or Camp Mode.', {
                { key = 'free', label = 'Free', run = function()
                    if Set_Location_Mode then Set_Location_Mode('free') end
                end },
                { key = 'camp', label = 'Camp', run = function()
                    if Set_Location_Mode then Set_Location_Mode('camp') end
                end },
            }, function()
                if Is_Camp_Mode and Is_Camp_Mode() then
                    return 'camp'
                end
                return 'free'
            end),
            { label = 'Danger Mode: OFF',
              tip = 'ON: in zones with a danger list (King Ranperre\'s Tomb), never target near those monsters and warn once per fight if you get within 35 yalms (not while Sneak or Invisible is on). Never stops combat. Default OFF.',
              run = function() Run('danger') end,
              active = function() return Danger_On and Danger_On() end,
              dynamic_label = function()
                  
-- [BatchA_SetLeaderTargetHook]
local PartyCommands = require('Logic/Party/PartyCommands')
function Controls_BatchA_SetLeaderToTarget()
    return PartyCommands.set_leader_to_target()
end


-- [BatchD_PullModeUIHook]
local PullState = require('Logic/Targeting/PullState')
function Controls_BatchD_TogglePullMode()
    return PullState.toggle()
end
function Controls_BatchD_GetPullModeLabel()
    return 'Pull Mode: ' .. (PullState.is_enabled() and 'ON' or 'OFF')
end
Controls_BatchD_PullTooltip = 'Pull method is selected automatically from main job and subjob.'

return (Danger_On and Danger_On()) and 'Danger Mode: ON' or 'Danger Mode: OFF'
              end },
        },
    },
    {
        tab = 1,
        title = 'THIS CHARACTER: targeting',
        buttons = {
            { label = 'Fight Target',  cmd = 'fight',  tip = 'Hunt only the monster you have targeted.' },
            { label = 'Clear Target',  cmd = 'target', tip = 'Clear the locked hunting target.' },
            { label = 'Level Sync Target', tip = 'Request level sync to your targeted party member.',
              run = With_Target('Level Sync Target', function(name) Run('sync ' .. name) end) },
            { label = 'Level Sync Off', cmd = 'sync off', tip = 'Turn level sync off.' },
            { label = 'Invite Target', leader_only = true, tip = 'Invite your target using the party-join flow.',
              run = With_Target('Invite Target', function(name) Run('join ' .. name) end) },
            { label = 'Cancel Invite', cmd = 'join cancel', tip = 'Cancel a party join in progress.' },
        },
    },
}
