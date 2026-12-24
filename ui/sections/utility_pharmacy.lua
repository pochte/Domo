-- sections/utility_pharmacy.lua — Utility: Pharmacy
-- Auto-clear enfeebles, and the Healer profile (Sneak / Invisible / Deodorize are in the title bar).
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
-- One Zone_Group; assembler folds it into UTILITY: Field Tools.
UI_ZONE_PHARMACY = Zone_Group('pharmacy', 'Pharmacy', {
        { label = 'Pharmacy: OFF', tip = 'ON: auto-clear enfeebles (spell → Healing Waltz → item → Remedy → Panacea). WHM/SCH in party: wait 3s before items. No //domo start needed.',
          run = function()
              Run('pharmacy')
          end,
          active = function() return settings and settings.pharmacy_mode end,
          dynamic_label = function()
              return (settings and settings.pharmacy_mode) and 'Pharmacy: ON' or 'Pharmacy: OFF'
          end },
        { label = 'Medic Party: ON',
          tip = 'ON: Pharmacy assumes the whole party got the debuff and treats everyone in range (area-of-effect when it can: WHM with Yagrush, or Scholar Accession + Erase). OFF: only you.',
          run = function() Run('pharmacy party') end,
          active = function() return Pharmacy_Party_On and Pharmacy_Party_On() end,
          dynamic_label = function()
              return (Pharmacy_Party_On and Pharmacy_Party_On()) and 'Medic Party: ON' or 'Medic Party: OFF'
          end },
        { label = 'Ignore Poison: OFF',
          tip = 'ON: Pharmacy leaves Poison alone (for people who use poison food on purpose to avoid another debuff).',
          run = function() Run('pharmacy poison') end,
          active = function() return Pharmacy_Ignore_Poison and Pharmacy_Ignore_Poison() end,
          dynamic_label = function()
              return (Pharmacy_Ignore_Poison and Pharmacy_Ignore_Poison()) and 'Ignore Poison: ON' or 'Ignore Poison: OFF'
          end },
        { label = 'Healer: OFF',
          tip = 'ON: if you can heal, you heal the others in your party: Cure on any job that has it, Curing Waltz on main or sub DNC (COR/DNC too), Magic Fruit / Wild Carrot on BLU. Works with Domo stopped.',
          run = function() Run('healer') end,
          active = function() return Healer_On and Healer_On() end,
          dynamic_label = function()
              return (Healer_On and Healer_On()) and 'Healer: ON' or 'Healer: OFF'
          end },
        { label = 'Heal at: 70%',
          tip = 'Heal party members who drop below this HP %. Click to cycle 50 / 60 / 70 / 80 / 90. You only heal yourself below 40%.',
          run = function() Run('healer threshold') end,
          dynamic_label = function()
              return 'Heal at: ' .. tostring(Healer_Threshold and Healer_Threshold() or 70) .. '%'
          end },
})
