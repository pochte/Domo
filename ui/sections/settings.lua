-- sections/settings.lua — Settings tab (Tab 6)
local H = UI_H or {}
local Run = H.Run
local On_Off = H.On_Off
local With_Target = H.With_Target
local SKIN_CYCLE = H.SKIN_CYCLE
local ok_sl, BatchCSilenceSlider = pcall(require, 'ui/BatchCSilenceSlider')
if not ok_sl then BatchCSilenceSlider = nil end
local ok_nu, NonUICommands = pcall(require, 'ui/NonUICommands')
if not ok_nu then NonUICommands = nil end
local function Bd_Val(key, fallback)
    if Bd_Get then
        local v = Bd_Get(key)
        if type(v) == 'number' then return v end
    end
    if battle_distance and type(battle_distance[key]) == 'number' then
        return battle_distance[key]
    end
    return fallback
end
local function Bd_Set_Val(key, val, min_v, max_v, step)
    local snapped = math.floor((val / step) + 0.5) * step
    snapped = tonumber(string.format('%.2f', math.max(min_v, math.min(max_v, snapped))))
    if Bd_Set then
        Bd_Set(key, snapped)
    elseif Bd_Bump then
        local cur = Bd_Val(key, min_v)
        Bd_Bump(key, snapped - cur)
    end
end
local function Make_Graphical_Slider(key, label_name, min_v, max_v, step, default_v)
    return {
        label = label_name,
        slider_widget = {
            key = key,
            title = label_name,
            min = min_v,
            max = max_v,
            step = step,
            get = function() return Bd_Val(key, default_v) end,
            set = function(v) Bd_Set_Val(key, v, min_v, max_v, step) end,
            bump = function(delta)
                local cur = Bd_Val(key, default_v)
                Bd_Set_Val(key, cur + delta, min_v, max_v, step)
            end,
        },
        tip = function()
            return string.format('%s: %.1f yalms (%.1f - %.1f). Click - / + on edges or click/drag the bar.',
                label_name, Bd_Val(key, default_v), min_v, max_v)
        end,
    }
end
UI_SEC_CRAFTING = {
    tab = 4,
    title = 'UTILITY: Crafting',
    buttons = {
        { label = 'Craft Record', tip = 'Record the next manual synthesis as the recipe to repeat.',
          run = function() if Craft_Record_Toggle then Craft_Record_Toggle() end end },
        { label = 'Start Craft', tip = 'Repeat the recorded recipe until materials run out or you stop.',
          run = function() if Craft_Start_Toggle then Craft_Start_Toggle() end end },
    },
}
UI_SEC_SETTINGS = {
    {
        tab = 6,
        title = 'SETTINGS: Domo',
        buttons = {
            SKIN_CYCLE,
            { label = 'Reload Domo',   cmd = 'reload', tip = 'Reload the addon; restarts if it was running.' },
            { label = 'Save Settings', cmd = 'save', tip = "Save this character's settings." },
            { label = 'Silence Mode: OFF',
              tip = 'ON: silences all add_to_chat output except Display/Settings confirmations.',
              run = function()
                  if BatchCSilenceSlider then
                      BatchCSilenceSlider.silence_mode = not BatchCSilenceSlider.silence_mode
                      windower.add_to_chat(207, '[Domo] Silence Mode: ' .. (BatchCSilenceSlider.silence_mode and 'ON' or 'OFF'))
                  end
              end,
              active = function() return BatchCSilenceSlider and BatchCSilenceSlider.silence_mode end,
              dynamic_label = function()
                  return (BatchCSilenceSlider and BatchCSilenceSlider.silence_mode) and 'Silence Mode: ON' or 'Silence Mode: OFF'
              end },
            { label = 'Debug Log', On_Off('debug', function() return Debug and Debug.enabled end),
              tip = 'Start/stop a debug session (30 min max). Stopping saves debug/sessions/debug_<date>_<time>_domo-<version>.zip - send that file.' },
            { label = 'Mute Game', tip = 'Mutes FFXI sound via Windower Sound off, remembering your previous setting.',
              mute_toggle = true },
            { label = 'Mirror Clicks: OFF',
              tip = "ON: buttons you click here are also sent to your other game windows on this PC.",
              run = function() Run('mirror') end,
              active = function() return Mirror_On and Mirror_On() end,
              dynamic_label = function()
                  return (Mirror_On and Mirror_On()) and 'Mirror Clicks: ON' or 'Mirror Clicks: OFF'
              end },
            { label = 'Non-UI Commands',
              tip = 'Print all chat/console commands not shown as buttons in the UI.',
              run = function()
                  if NonUICommands and NonUICommands.print_all then
                      NonUICommands.print_all()
                  end
              end },
        },
    },
    {
        tab = 6,
        title = 'SETTINGS: Battle Distance',
        buttons = {
            Make_Graphical_Slider('travel',   'Travel',   5.0, 50.0, 1.0, 25.0),
            Make_Graphical_Slider('combat',   'Combat',   1.4,  6.0, 0.1, 1.75),
            Make_Graphical_Slider('pull',     'Pull',     3.0, 20.0, 0.1, 20.0),
            Make_Graphical_Slider('cast_max', 'Cast Max', 3.0, 20.0, 0.1, 20.0),
            Make_Graphical_Slider('cast_min', 'Cast Min', 1.4, 20.0, 0.1,  8.0),
            Make_Graphical_Slider('safety',   'Safety',  10.0, 50.0, 1.0, 40.0),
            { label = 'Previous Settings', tip = 'Go back one change.',
              run = function() if Bd_Previous then Bd_Previous() end end },
            { label = 'Reset', tip = 'Put every distance back to defaults (DefaultBattleDistance.lua).',
              run = function()
                  if Bd_Reset then Bd_Reset() end
                  windower.add_to_chat(207, '[Domo] Battle Distance reset to defaults.')
              end },
            { label = 'Save', tip = 'Save these distances to data/BattleDistance.lua.',
              run = function()
                  if Bd_Save then Bd_Save() end
                  windower.add_to_chat(207, '[Domo] Battle Distance saved.')
              end },
        },
    },
    {
        tab = 6,
        title = 'SETTINGS: party-chat permissions',
        buttons = {
            { label = 'Join: Trusted List', tip = 'Who may join with the phrase.',
              run = function() Run('joinmode') end,
              active = function() return Join_All_On and Join_All_On() end,
              dynamic_label = function()
                  return (Join_All_On and Join_All_On()) and 'Join: ALL PLAYERS' or 'Join: Trusted List'
              end },
            { label = 'Allowed Players', cmd = 'trust list', tip = 'Show who may use party-chat commands.' },
            { label = 'Add to Trusted', tip = 'Add the targeted player, or use //domo trusted add <name> without targeting.',
              run = With_Target('Add to Trusted', function(name) Run('trust add ' .. name) end) },
            { label = 'Remove Trusted', tip = 'Remove the targeted player, or use //domo trusted remove <name>.',
              run = With_Target('Remove Trusted', function(name) Run('trust remove ' .. name) end) },
        },
    },
    {
        tab = 6,
        title = 'PHRASE SETTING: invite command',
        buttons = {
            { label = 'Current Phrase', tip = 'Show the secret join phrase and how to change it.',
              run = function()
                  local p = (Get_Join_Phrase and Get_Join_Phrase()) or 'chicken nuggets'
                  windower.add_to_chat(207, '[Domo] Current phrase: "' .. p .. '"')
                  windower.add_to_chat(207, '[Domo] To change it, type: //domo setphrase New Phrase')
              end },
        },
    },
    {
        tab = 4, title = 'Plugin Support: Superwarp',
        buttons = (function()
            local out = {}
            local function add_all(list)
                for _, item in ipairs(list) do out[#out + 1] = item end
            end
            -- 1. Sortie [+] (kept intact)
            add_all((UI_H and UI_H.Zone_Group or Zone_Group)('sw_sortie', 'Sortie', {
                { label = 'Basement Blitzer',
                  tip = 'Warp through the Bitzer or Gadget you are standing next to (sw so port). Works at basement Bitzers and boss-room Gadgets.',
                  run = function()
                      if Sortie_Warp then Sortie_Warp('port') else windower.send_command('sw so port') end
                  end },
                { label = 'Sortie Entrance',
                  tip = 'Smart: at a Device it warps to the entrance Device (sw so 0); at a Bitzer or Gadget it ports instead.',
                  run = function()
                      if Sortie_Warp then Sortie_Warp('smart') else windower.send_command('sw so 0') end
                  end },
                { label = 'Sortie A', tip = 'Superwarp Sortie: Sector A (stand at a Device).',
                  run = function() if Sortie_Warp then Sortie_Warp('a') else windower.send_command('sw so a') end end },
                { label = 'Sortie B', tip = 'Superwarp Sortie: Sector B (stand at a Device).',
                  run = function() if Sortie_Warp then Sortie_Warp('b') else windower.send_command('sw so b') end end },
                { label = 'Sortie C', tip = 'Superwarp Sortie: Sector C (stand at a Device).',
                  run = function() if Sortie_Warp then Sortie_Warp('c') else windower.send_command('sw so c') end end },
                { label = 'Sortie D', tip = 'Superwarp Sortie: Sector D (stand at a Device).',
                  run = function() if Sortie_Warp then Sortie_Warp('d') else windower.send_command('sw so d') end end },
            }))
            -- 2. Common Visit [+]
            add_all((UI_H and UI_H.Zone_Group or Zone_Group)('sw_common', 'Common Visit', {
                { label = 'Mhaura', tip = 'Superwarp Home Point: Mhaura #1 (Ambuscade / Odyssey hub).',
                  run = function() windower.send_command('sw hp Mhaura 1') end },
                { label = 'Selbina', tip = 'Superwarp Home Point: Selbina #1.',
                  run = function() windower.send_command('sw hp Selbina 1') end },
                { label = "N. San d'Oria E", tip = "Superwarp Home Point: Northern San d'Oria Entrance.",
                  run = function() windower.send_command("sw hp Northern San d'Oria entrance") end },
                { label = "S. San d'Oria E", tip = "Superwarp Home Point: Southern San d'Oria Entrance.",
                  run = function() windower.send_command("sw hp Southern San d'Oria entrance") end },
                { label = 'Port Jeuno E', tip = 'Superwarp Home Point: Port Jeuno Entrance.',
                  run = function() windower.send_command('sw hp Port Jeuno entrance') end },
                { label = "Ru'Lude Gardens 2", tip = "Superwarp Home Point: Ru'Lude Gardens #2.",
                  run = function() windower.send_command("sw hp Ru'Lude Gardens 2") end },
                { label = 'Temenos Entrance', tip = "Superwarp Home Point: Al'Taieu #1 (Temenos Entrance).",
                  run = function() windower.send_command("sw hp Al'Taieu 1") end },
                { label = 'Apollyon Entrance', tip = "Superwarp Home Point: Al'Taieu #2 or #3 (tries #2 first, falls back to #3 for Apollyon).",
                  run = function()
                      windower.send_command("sw hp Al'Taieu 2")
                      coroutine.schedule(function()
                          windower.send_command("sw hp Al'Taieu 3")
                      end, 1.5)
                  end },
                { label = 'Qufim Island', tip = 'Superwarp Home Point: Qufim Island #1.',
                  run = function() windower.send_command('sw hp Qufim Island 1') end },
                { label = 'Norg', tip = 'Superwarp Home Point: Norg #1.',
                  run = function() windower.send_command('sw hp Norg 1') end },
                { label = 'Rabao', tip = 'Superwarp Home Point: Rabao #1.',
                  run = function() windower.send_command('sw hp Rabao 1') end },
 { label = 'KRT', tip = "Superwarp Survival Guide: King Ranperre's Tomb (it has no Home Point).",
                  run = function() windower.send_command("sw sg King Ranperre's Tomb") end },
            }))
            -- 3. Rem Tale Farm [+] (Macrocosmic Orb SKCNM battlefields + hover drop tooltips)
            add_all((UI_H and UI_H.Zone_Group or Zone_Group)('sw_remtale', 'Rem Tale Farm', {
                { label = 'Sacrificial Chamber (Head/1)',
                  tip = "Rem's Tale Ch. 1 (Head) — Amphibian Assault II & Jungle Boogymen II. Warps to Den of Rancor HP #1.",
                  run = function() windower.send_command('sw hp Den of Rancor 1') end },
                { label = 'Throne Room (Body/2)',
                  tip = "Rem's Tale Ch. 2 (Body) — Kindred Spirits II. Warps to Castle Zvahl Keep HP #1.",
                  run = function() windower.send_command('sw hp Castle Zvahl Keep 1') end },
                { label = "Qu'Bia Arena (Hands/3)",
                  tip = "Rem's Tale Ch. 3 (Hands) — Demolition Squad II & Brothers D'Aurphe II. Warps to Fei'Yin HP #1.",
                  run = function() windower.send_command("sw hp Fei'Yin 1") end },
                { label = 'Chamber of Oracles (Legs/4)',
                  tip = "Rem's Tale Ch. 4 (Legs) — Legion XI Comitatensis II. Warps to Quicksand Caves HP #1.",
                  run = function() windower.send_command('sw hp Quicksand Caves 1') end },
                { label = 'Horlais Peak (Feet/5)',
                  tip = "Rem's Tale Ch. 5 (Feet) — Dismemberment Brigade II. Superwarp has no Home Point near Ghelsba / Horlais Peak, so this warps to Southern San d'Oria (Entrance), the nearest one it supports. Travel from there.",
                  run = function()
                      windower.add_to_chat(2, "[Domo] No Superwarp Home Point near Horlais Peak. Warping to Southern San d'Oria (Entrance); travel from there.")
                      windower.send_command("sw hp Southern San d'Oria entrance")
                  end },
                { label = 'Waughroon Shrine (Feet/5)',
                  tip = "Rem's Tale Ch. 5 (Feet) — Grimshell Shocktroopers II. Warps to the Palborough Mines Home Point (Superwarp has none inside Waughroon Shrine).",
                  run = function() windower.send_command('sw hp Palborough Mines 1') end },
                { label = "Balga's Dais (Feet/5)",
                  tip = "Rem's Tale Ch. 5 (Feet) — Divine Punishers II. Warps to the Giddeus Home Point (Superwarp has none inside Balga's Dais).",
                  run = function() windower.send_command("sw hp Giddeus 1") end },
                {
                    label = 'Trade BCNM Orb',
                    tip = 'Trades your single Macrocosmic / BCNM orb to the targeted or nearest Burning Circle.',
                    run = function()
                        if Bcnm_Try_Trade then Bcnm_Try_Trade(true) end
                    end,
                },
            }))
            return out
        end)()
    },
}
