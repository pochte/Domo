-- sections/utility_cleanup.lua — Utility: Cleanup
-- Trash, Sell, and Trade controls (accordion groups).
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
UI_SEC_UTILITY_CLEANUP = {
    {
        tab = 4,
        title = 'UTILITY: Cleanup',
        buttons = {
            { label = '[+] Trash', tip = 'Click to open or close trash controls.',
              full_row = true, cleanup_hdr = 'trash',
              dynamic_label = function()
                  return (cleanup_collapsed.trash and '[+] Trash' or '[-] Trash')
              end,
              active = function() return not cleanup_collapsed.trash end,
              run = function()
                  cleanup_collapsed.trash = not cleanup_collapsed.trash
                  Accordion_Open_Group('trash')
                  if Domo_Save_UI_Pos then Domo_Save_UI_Pos() end
                  if Cleanup_Invalidate_Height then Cleanup_Invalidate_Height() end
              end },
            { label = 'Auto-Trash: OFF', cleanup_grp = 'trash', tip = 'When ON, drops Trash-list items every ~5 min while idle. Runs while Domo is loaded — does not need //domo start. Always OFF after a reload.',
              run = function()
                  if Cleanup_Toggle_Auto_Trash then Cleanup_Toggle_Auto_Trash() end
              end,
              active = function() return auto_trash_enabled and true or false end,
              dynamic_label = function()
                  return auto_trash_enabled and 'Auto-Trash: ON' or 'Auto-Trash: OFF'
              end },
            { label = 'Drop Crystals: OFF', cleanup_grp = 'trash', tip = 'When ON, crystals and clusters are treated as trash (dropped). Default OFF keeps them for Moogle.',
              run = function()
                  if Cleanup_Toggle_Drop_Crystals then Cleanup_Toggle_Drop_Crystals() end
              end,
              active = function() return drop_crystals_enabled and true or false end,
              dynamic_label = function()
                  return drop_crystals_enabled and 'Drop Crystals: ON' or 'Drop Crystals: OFF'
              end },
            { label = 'Drop Trash', cleanup_grp = 'trash', tip = 'Drop everything on the Trash list now.',
              run = function()
                  if Cleanup_Drop_All_Trash then Cleanup_Drop_All_Trash() end
              end },
            { label = '[+] Sell', tip = 'Click to open or close sell controls.',
              full_row = true, cleanup_hdr = 'sell',
              dynamic_label = function()
                  return (cleanup_collapsed.sell and '[+] Sell' or '[-] Sell')
              end,
              active = function() return not cleanup_collapsed.sell end,
              run = function()
                  cleanup_collapsed.sell = not cleanup_collapsed.sell
                  Accordion_Open_Group('sell')
                  if Domo_Save_UI_Pos then Domo_Save_UI_Pos() end
                  if Cleanup_Invalidate_Height then Cleanup_Invalidate_Height() end
              end },
            { label = 'Sell (queue)', cleanup_grp = 'sell', tip = 'Queue NpcSell list; open any shop NPC to sell.',
              run = function()
                  if Cleanup_Queue_Sell_List then Cleanup_Queue_Sell_List() end
              end },
            { label = 'Sell Trash', cleanup_grp = 'sell', tip = 'Queue Trash-list items in your bag for NPC sale; open any shop NPC to sell. For trash that was not thrown out.',
              run = function()
                  if Cleanup_Queue_Sell_Trash then Cleanup_Queue_Sell_Trash() end
              end },
             ----------------------------
            -- TRADE UI
             ----------------------------
            {
                label = '[+] Trade',
                tip = 'Click to expand or collapse Trade controls.',
                full_row = true,
                cleanup_hdr = 'trade',
                dynamic_label = function()
                    return cleanup_collapsed.trade and '[+] Trade' or '[-] Trade'
                end,
                active = function()
                    return not cleanup_collapsed.trade
                end,
                run = function()
                    cleanup_collapsed.trade = not cleanup_collapsed.trade
                    Accordion_Open_Group('trade')
                    if Domo_Save_UI_Pos then
                        Domo_Save_UI_Pos()
                    end
                    if Cleanup_Invalidate_Height then
                        Cleanup_Invalidate_Height()
                    end
                end
            },
            {
                label = 'Trade: OFF',
                cleanup_grp = 'trade',
                tip = 'Master switch for trading. Only enabled in designated cities. Automatically switches OFF when leaving a city.',
                run = function()
                    if Cleanup_Toggle_Trade then
                        Cleanup_Toggle_Trade()
                    end
                end,
                active = function()
                    return Cleanup_Trade_On and Cleanup_Trade_On()
                end,
                dynamic_label = function()
                    return (Cleanup_Trade_On and Cleanup_Trade_On())
                        and 'Trade: ON'
                        or 'Trade: OFF'
                end
            },
            {
                label = 'Saved NPC',
                cleanup_grp = 'trade',
                tip = 'Auto-trades Crystals/Clusters to Ephemeral Moogle, Seals/Crests to Shami, or Rem Tales 1-5 then 6-10 to Monisette.',
                run = function()
                    if Cleanup_Trade_Saved_NPC then
                        Cleanup_Trade_Saved_NPC()
                    end
                end,
            },
            {
                label = 'Trade Go',
                cleanup_grp = 'trade',
                tip = 'Send the trade queue to the NPC you have targeted, 8 slots at a time, until it is empty. Click again while it runs to stop. Trade must be ON.',
                run = function()
                    if Cleanup_Trade_Toggle then
                        Cleanup_Trade_Toggle()
                    end
                end,
                active = function()
                    return Cleanup_Trade_Running and Cleanup_Trade_Running()
                end,
                dynamic_label = function()
                    return (Cleanup_Trade_Running and Cleanup_Trade_Running())
                        and 'Trade Stop'
                        or 'Trade Go'
                end
            },
            {
                label = 'Trade List',
                cleanup_grp = 'trade',
                tip = 'Display all items currently in the trade queue.',
                run = function()
                    if Cleanup_Trade_List_Queue then
                        Cleanup_Trade_List_Queue()
                    end
                end
            },
            {
                label = 'Trade Clear',
                cleanup_grp = 'trade',
                tip = 'Remove every item from the trade queue.',
                run = function()
                    if Cleanup_Trade_Clear then
                        Cleanup_Trade_Clear()
                    end
                end
            },
             ----------------------------
            -- BUY UI
             ----------------------------
            {
                label = '[+] Buy',
                tip = 'Click to expand or collapse Buy controls. Typed version: //domo buy <item> <count|fill>',
                full_row = true,
                cleanup_hdr = 'buy',
                dynamic_label = function()
                    return cleanup_collapsed.buy and '[+] Buy' or '[-] Buy'
                end,
                active = function()
                    return not cleanup_collapsed.buy
                end,
                run = function()
                    cleanup_collapsed.buy = not cleanup_collapsed.buy
                    Accordion_Open_Group('buy')
                    if Domo_Save_UI_Pos then Domo_Save_UI_Pos() end
                    if Cleanup_Invalidate_Height then
                        Cleanup_Invalidate_Height()
                    end
                end
            },
            {
                label = 'Remember Merchant',
                cleanup_grp = 'buy',
                tip = 'Remember the targeted NPC for Buy Mode (e.g. Sparks vendor). Saved across reloads. You can remember several.',
                run = function()
                    if Buy_Remember_Merchant then Buy_Remember_Merchant()
                    elseif Buy_Save_Target_NPC then Buy_Save_Target_NPC() end
                end
            },
            {
                label = 'Load Saved Merchant',
                cleanup_grp = 'buy',
                tip = 'Show the full remembered merchant list. If you already have one targeted and they are on the list, Buy treats them as loaded.',
                run = function()
                    if Buy_Load_Saved_Merchants then Buy_Load_Saved_Merchants() end
                end
            },
            {
                label = 'Buy: Start',
                cleanup_grp = 'buy',
                tip = 'Toggle: start/repeat the last purchase, or stop if one is running. Amount slider sets stacks (80 = fill). If you target a remembered merchant, Domo uses them even without Load.',
                run = function()
                    if Buy_Toggle then Buy_Toggle()
                    elseif Buy_Is_Running and Buy_Is_Running() and Buy_Stop then Buy_Stop()
                    elseif Buy_Repeat_Last then Buy_Repeat_Last() end
                end,
                active = function()
                    return Buy_Is_Running and Buy_Is_Running()
                end,
                dynamic_label = function()
                    if Buy_Is_Running and Buy_Is_Running() then
                        return 'Buy: Stop'
                    end
                    return 'Buy: Start'
                end
            },
            {
                label = 'Amount',
                cleanup_grp = 'buy',
                tip = 'Each 1 is a stack. At 80: Buy mode set to fill inventory.',
                slider_widget = {
                    title = 'Amount',
                    min = 1,
                    max = 80,
                    step = 1,
                    get = function() return Buy_Get_Stack_Amount and Buy_Get_Stack_Amount() or 1 end,
                    set = function(v) if Buy_Set_Stack_Amount then Buy_Set_Stack_Amount(v) end end,
                    bump = function(delta)
                        local cur = (Buy_Get_Stack_Amount and Buy_Get_Stack_Amount()) or 1
                        if Buy_Set_Stack_Amount then Buy_Set_Stack_Amount(cur + (delta or 1)) end
                    end,
                }
            },
            {
                label = 'Learn: OFF',
                cleanup_grp = 'buy',
                tip = 'Teach Buy a vendor: target the NPC, turn Learn ON, then buy what you want by hand. Domo saves the NPC and what you bought, then finishes by itself. After that Buy: Start repeats it. Same as //domo learn on / off.',
                run = function()
                    if Buy_Is_Learning and Buy_Is_Learning() then
                        if Buy_Learn_Off then Buy_Learn_Off() end
                    elseif Buy_Learn_On then
                        Buy_Learn_On()
                    end
                end,
                active = function()
                    return Buy_Is_Learning and Buy_Is_Learning()
                end,
                dynamic_label = function()
                    if Buy_Is_Learning and Buy_Is_Learning() then
                        return 'Learn: ON'
                    end
                    return 'Learn: OFF'
                end
            },
        },
    },
}
-- Mount controls are deliberately the first Utility section.
table.insert(UI_SEC_UTILITY_CLEANUP, 1, {
    tab = 4,
    title = 'UTILITY: Mount',
    buttons = {
        { label = 'Set Mount', tip = 'Save the mount you are currently riding as Domo’s selected mount.',
          run = function() if Mount_Set_Current then Mount_Set_Current() end end },
        { label = 'Mount / Dismount', tip = 'Toggle your selected mount. Default shortcut: Alt+.',
          run = function() if Mount_Toggle then Mount_Toggle() end end },
        { label = 'Set Hotkey', tip = 'Prints the command for changing the mount shortcut. Example: //domo mount hotkey !.',
          run = function() if Mount_Hotkey_Help then Mount_Hotkey_Help() end end },
    },
})
