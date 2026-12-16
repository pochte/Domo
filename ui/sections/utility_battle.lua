-- sections/utility_battle.lua — Utility: Battle Zones + Voidwalker
-- Abyssea / Escha / BCNM / NM Hunt zone groups, plus Voidwalker controls.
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



-- List of Zone_Group results (each is a list of buttons starting with a header).
UI_ZONE_BATTLE = {
    Zone_Group('abyssea', 'Abyssea', {
        { label = 'Abyssea: OFF', tip = 'Cycle Off → Red → Blue → Yellow proc mode (listed NMs only).',
          run = function()
              if Abyssea_Cycle_Mode then Abyssea_Cycle_Mode() end
          end,
          active = function() return (abyssea_mode or 'off') ~= 'off' end,
          dynamic_label = function()
              return Abyssea_Mode_Label and Abyssea_Mode_Label() or 'Abyssea: OFF'
          end },
        { label = 'Chests: OFF', tip = 'When ON, Domo uses a Forbidden Key on Sturdy Pyxis of colours set to ON (within 4 yalms, or when you select one). When OFF, Domo never opens chests, even if you select one: trade the key yourself.',
          run = function()
              if Cleanup_Toggle_Enabled then Cleanup_Toggle_Enabled() end
          end,
          active = function() return cleanup_enabled and true or false end,
          dynamic_label = function()
              return cleanup_enabled and 'Chests: ON' or 'Chests: OFF'
          end },
        { label = 'Blue: ON', tip = 'Model 965 Blue Sturdy Pyxis. Click to cycle ON (Domo opens it) > OFF (Domo does nothing: selecting it will NOT use your key) > IGNORE (hands-off, never considered). You trade the key yourself in OFF/IGNORE.',
          run = function()
              if Cleanup_Toggle_Chest then Cleanup_Toggle_Chest('chest_blue') end
          end,
          active = function() return Cleanup_Chest_State and Cleanup_Chest_State('chest_blue') == 'on' end,
          dynamic_label = function()
              return Cleanup_Chest_Label and Cleanup_Chest_Label('chest_blue', 'Blue') or 'Blue: ON'
          end },
        { label = 'Red: ON', tip = 'Model 968 Red Sturdy Pyxis. Click to cycle ON (Domo opens it) > OFF (Domo does nothing: selecting it will NOT use your key) > IGNORE (hands-off, never considered). You trade the key yourself in OFF/IGNORE.',
          run = function()
              if Cleanup_Toggle_Chest then Cleanup_Toggle_Chest('chest_red') end
          end,
          active = function() return Cleanup_Chest_State and Cleanup_Chest_State('chest_red') == 'on' end,
          dynamic_label = function()
              return Cleanup_Chest_Label and Cleanup_Chest_Label('chest_red', 'Red') or 'Red: ON'
          end },
        { label = 'Gold: ON', tip = 'Model 969 Gold Sturdy Pyxis. Click to cycle ON (Domo opens it) > OFF (Domo does nothing: selecting it will NOT use your key) > IGNORE (hands-off, never considered). You trade the key yourself in OFF/IGNORE.',
          run = function()
              if Cleanup_Toggle_Chest then Cleanup_Toggle_Chest('chest_gold') end
          end,
          active = function() return Cleanup_Chest_State and Cleanup_Chest_State('chest_gold') == 'on' end,
          dynamic_label = function()
              return Cleanup_Chest_Label and Cleanup_Chest_Label('chest_gold', 'Gold') or 'Gold: ON'
          end },
        { label = 'Giant Gold: ON', tip = 'Model 970 Giant Gold Sturdy Pyxis. Click to cycle ON (Domo opens it) > OFF (Domo does nothing: selecting it will NOT use your key) > IGNORE (hands-off, never considered). You trade the key yourself in OFF/IGNORE.',
          run = function()
              if Cleanup_Toggle_Chest then Cleanup_Toggle_Chest('chest_gold_giant') end
          end,
          active = function() return Cleanup_Chest_State and Cleanup_Chest_State('chest_gold_giant') == 'on' end,
          dynamic_label = function()
              return Cleanup_Chest_Label and Cleanup_Chest_Label('chest_gold_giant', 'Giant Gold') or 'Giant Gold: ON'
          end },
        { label = 'Chest Counter: 0', tip = 'Chests opened this Abyssea session. Click to reset to 0.',
          run = function()
              if Cleanup_Chest_Count_Reset then Cleanup_Chest_Count_Reset() end
          end,
          dynamic_label = function()
              local n = Cleanup_Chest_Count and Cleanup_Chest_Count() or 0
              return 'Chest Counter: ' .. tostring(n)
          end },
    }),
    Zone_Group('escha', 'Escha', {
        { label = 'Chests: OFF', tip = 'When ON, target + Enter on Emblazoned Reliquary within 4 yalms after 2s idle. No key. You take the loot.',
          run = function()
              if Escha_Toggle_Chests then Escha_Toggle_Chests() end
          end,
          active = function() return Escha_Chests_On and Escha_Chests_On() end,
          dynamic_label = function()
              return (Escha_Chests_On and Escha_Chests_On()) and 'Chests: ON' or 'Chests: OFF'
          end },
        { label = 'Chest Counter: 0', tip = 'Reliquaries opened this Escha session. Click to reset to 0.',
          run = function()
              if Escha_Chest_Count_Reset then Escha_Chest_Count_Reset() end
          end,
          dynamic_label = function()
              local n = Escha_Chest_Count and Escha_Chest_Count() or 0
              return 'Chest Counter: ' .. tostring(n)
          end },
        { label = 'Open Chest Now', tip = 'Open one nearby Emblazoned Reliquary (target + Enter). You loot it.',
          run = function()
              if Escha_Open_Nearby_Chest then Escha_Open_Nearby_Chest() end
          end },
    }),
    Zone_Group('bcnm', 'BCNM', {
        { label = 'Orb Trade: OFF', tip = 'When ON, if exactly one BCNM orb is in inventory and you are near a Burning Circle (or have it targeted), trade it with /item. 2+ orbs → manual only.',
          run = function()
              if Bcnm_Toggle_Trade then Bcnm_Toggle_Trade() end
          end,
          active = function() return Bcnm_Trade_On and Bcnm_Trade_On() end,
          dynamic_label = function()
              return (Bcnm_Trade_On and Bcnm_Trade_On()) and 'Orb Trade: ON' or 'Orb Trade: OFF'
          end },
        { label = 'Trade Orb Now', tip = 'Trade the single orb in inventory to the circle you have targeted (or the nearest one) with /item. No trade window. Works with Orb Trade OFF.',
          run = function()
              if Bcnm_Try_Trade then Bcnm_Try_Trade(true) end
          end },
    }),
    Zone_Group('nm', 'NM Hunt', {
        { label = 'NM Hunt: OFF', tip = 'ON: every <t> prints name + ID. Known PHs (data/KnownPHs.lua) also auto run-in + engage (Semi-Auto safe). No //domo start needed.',
          run = function()
              Run('nm')
          end,
          active = function() return settings and settings.show_mob_id end,
          dynamic_label = function()
              return (settings and settings.show_mob_id) and 'NM Hunt: ON' or 'NM Hunt: OFF'
          end },
        { label = 'PH List', tip = 'Print the known placeholder IDs of the zone you are in. //domo nm ph list all shows every zone.',
          run = function()
              Run('nm ph list')
          end },
        { label = 'Add <t> as PH', tip = 'Add current target ID to the known PH list. Click once = this session only. Click again on the same target = saved permanently.',
          run = function()
              Run('nm ph add')
          end },
        { label = 'Add <t> as NM', tip = 'Add current target NAME as a known NM (prints NM TARGETED! when selected). Click once = this session only. Click again on the same target = saved permanently.',
          run = function()
              Run('nm name add')
          end },
        { label = 'Show ToDs', tip = 'Print the time of death of every NM that died near you (dropped after 72h). //domo tod remove <name> forgets one.',
          run = function()
              Run('tod')
          end },
        { label = 'Command Reminder', tip = 'Prints the NM and ToD commands in chat. ToDs are kept per zone, so an NM that spawns in several zones has one ToD for each.',
          run = function()
              if Nm_Command_Reminder then Nm_Command_Reminder() end
          end },
        { label = 'Save ToD', tip = 'Saves the time right now as a ToD. No registered NM needed: it uses your target name, or "Manual ToD" with the zone if you have no target.',
          run = function()
              Run('tod save')
          end },
    }),
}

UI_SEC_VOIDWALKER = {
    tab = 4,
    title = 'UTILITY: Voidwalker',
    buttons = {
        { label = 'Voidwalker: OFF',
          tip = 'Heals (/heal) while you run to ping the Voidwalker target: every 10s, 5s once you have a ping, every 2s inside 100 yalms, and every 2 steps inside 30 yalms. Shows how far you have travelled.',
          run = function() Run('vw') end,
          active = function() return Voidwalker_On and Voidwalker_On() end,
          dynamic_label = function()
              return (Voidwalker_On and Voidwalker_On()) and 'Voidwalker: ON' or 'Voidwalker: OFF'
          end },
        { label = 'Navigate: ON',
          tip = 'ON: Domo runs toward the hinted direction (stops if stuck, in a fight, or when it arrives). OFF: it only pings, tracks and faces the target.',
          run = function() Run('vw nav') end,
          active = function() return Voidwalker_Nav_On and Voidwalker_Nav_On() end,
          dynamic_label = function()
              return (Voidwalker_Nav_On and Voidwalker_Nav_On()) and 'Navigate: ON' or 'Navigate: OFF'
          end },
    },
}
