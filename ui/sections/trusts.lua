-- sections/trusts.lua — Trusts tab
-- Summon NPC, personal party trusts, party trust control.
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


UI_SEC_TRUSTS = {
    {
        tab = 2,
        title = 'TRUSTS: Summon NPC',
        buttons = {
            { label = 'Summon NPC', leader_only = true, cmd = 'npc',
              tip = 'Bring out your saved trusts exactly as saved. With nothing saved, the default list is used (see Show Plan).' },
            { label = 'Save Trusts', cmd = 'npc save',
              tip = 'Save the trusts that are out right now as your preferred ones. Domo summons them every time you start it.' },
            { label = 'Clear Saved', cmd = 'npc clear',
              tip = 'Forget the saved trusts and go back to the default list.' },
            { label = 'Dismiss All', cmd = 'npc dismiss',
              tip = 'Dismiss every trust and stop Domo from bringing them back.' },
            { label = 'Low MP Swap: OFF',
              tip = 'ON: when idle, a mage trust under 20% MP is dismissed and the same trust summoned again. Qultada and other non-casters never count.',
              run = function() Run('npc lowmp') end,
              active = function() return Npc_LowMp_On and Npc_LowMp_On() end,
              dynamic_label = function()
                  return (Npc_LowMp_On and Npc_LowMp_On()) and 'Low MP Swap: ON' or 'Low MP Swap: OFF'
              end },
            { label = 'Show Plan', cmd = 'npc list',
              tip = 'Print what is saved and what Summon NPC would summon right now.' },
        },
    },
    {
        tab = 2,
        title = 'TRUSTS: your party',
        trusts = 'personal',
        buttons = {
            { label = 'Refresh Trusts', cmd = 'retrust', tip = 'Re-read which trusts are in your party.' },
        },
    },
    {
        tab = 2,
        title = 'PARTY TRUST CONTROL: dismiss / summon',
        trusts = 'party',
        buttons = {},
    },
}
