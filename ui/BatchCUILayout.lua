-- ============================================================================
-- BATCH C: UI Tab & Section Reshuffle Spec
--   1. Move Pharmacy Mode into Controls (ui/sections/controls.lua)
--   2. Promote Battle Zones to its own dedicated tab, move Voidwalker onto it,
--      and make each [+] sub-section its own group
--   3. Rename "Gather Modes" tab/section to "Gather Modes"
--   4. Trust Page compact 3-block layout (Controls -> Active Job Preferred/Backup
--      -> Role-grouped compact Trust Picker + "Trust Check" button)
-- ============================================================================

local BatchCUILayout = {}

BatchCUILayout.TABS = {
    'Controls',      -- Includes Pharmacy Mode + Targeting + Set Leader to Target + Pull Mode
    'Job',           -- Main + Subjob options, WS Mode (6 modes), Ranged/Melee WS, Caster Nuke/Impact, RDM Convert
    'Battle Zones',  -- Dedicated tab: Abyssea [+], Escha [+], BCNM [+], Voidwalker [+] (each its own group)
    'Gather Modes',  -- Renamed from Field Tools
    'Trusts',        -- Compact 3-block Per-Job Preferred/Backup + Default Smart Trust UI
    'Settings',      -- Skin, Reload, Save, Silence Mode, Debug, Audio, Multibox, Battle Distance Sliders (0.1), View Non-UI Commands
}

BatchCUILayout.BATTLE_ZONE_GROUPS = {
    { id = 'abyssea',    title = 'Abyssea' },
    { id = 'escha',      title = 'Escha' },
    { id = 'bcnm',       title = 'BCNM' },
    { id = 'voidwalker', title = 'Voidwalker' },
}


-- [Hotfix_SectionPlacement]
DOMO_SECTION_GROUPS = {
    Utility = { 'Pharmacy', 'Gather Modes', 'Cleanup', 'Crafting' },
    BattleZones = { 'Abyssea', 'Escha', 'BCNM', 'Voidwalker' },
}

return BatchCUILayout
