-- sections/utility_gather.lua — Utility: Gather Mode
-- Mining, harvesting, logging, clamming, fishing toggles.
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


UI_ZONE_GATHER = Zone_Group('gather', 'Gather Mode', {
        { label = 'Mining: OFF', tip = 'ON: when targeting a Mining/Excavation Point, auto-use Pickaxe (inventory). No //domo start needed.',
          run = function() Run('gather mining') end,
          active = function() return settings and settings.gather_mining end,
          dynamic_label = function()
              return (settings and settings.gather_mining) and 'Mining: ON' or 'Mining: OFF'
          end },
        { label = 'Harvesting: OFF', tip = 'ON: when targeting a Harvesting Point, auto-use Sickle (inventory). No //domo start needed.',
          run = function() Run('gather harvesting') end,
          active = function() return settings and settings.gather_harvesting end,
          dynamic_label = function()
              return (settings and settings.gather_harvesting) and 'Harvesting: ON' or 'Harvesting: OFF'
          end },
        { label = 'Logging: OFF', tip = 'ON: when targeting a Logging Point, auto-use Hatchet (inventory). No //domo start needed.',
          run = function() Run('gather logging') end,
          active = function() return settings and settings.gather_logging end,
          dynamic_label = function()
              return (settings and settings.gather_logging) and 'Logging: ON' or 'Logging: OFF'
          end },
                { label = 'Clamming: OFF', tip = 'ON: in Bibiki Bay (or targeting a Clamming Point), auto-use Clamming Kit. Stand on a dig spot. No //domo start needed.',
          run = function() Run('gather clamming') end,
          active = function() return settings and settings.gather_clamming end,
          dynamic_label = function()
              return (settings and settings.gather_clamming) and 'Clamming: ON' or 'Clamming: OFF'
          end },
        { label = 'Fishing: OFF', tip = 'Repeats /fish command when idle. Does not complete mini-game for you.',
          run = function() Run('gather fishing') end,
          active = function() return settings and settings.gather_fishing end,
          dynamic_label = function()
              return (settings and settings.gather_fishing) and 'Fishing: ON' or 'Fishing: OFF'
          end },
})
