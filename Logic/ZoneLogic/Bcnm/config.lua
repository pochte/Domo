-- ============================================================================
-- Logic/ZoneLogic/Bcnm/config.lua
-- Editable configuration for RemFarm integration inside Domo.
-- Originally by kiri (RemFarm).
-- ============================================================================
return {
    -- Home zone & Warp Ring fallback command (Domo WarpLogic is used when available)
    home_zone    = 'Port Jeuno',
    home_sw      = 'sw hp port jeuno',
    warp_cmd     = 'input /equip ring1 "Warp Ring";wait 11;input /item "Warp Ring" <me>',
    warp_timeout = 90,
    warp_retry   = 30,
    warp_max_wait = 7200,

    -- Superwarp commands for each fight key (matches Domo's Superwarp/Zones menu)
    warp_to = {
        aa  = 'sw hp rancor 1',
        ks  = 'sw hp castle zvahl keep',
        ds  = 'sw hp feiyin 1',
        bd  = 'sw hp feiyin 1',
        l11 = 'sw hp quicksand caves 1',
        db  = 'sw hp yughott grotto',
        gs  = 'sw hp palborough mines',
        dp  = 'sw hp giddeus',
    },

    entry_npc  = 'Burning Circle',
    crate_name = 'Armoury Crate',
    orb        = 'Macrocosmic Orb',

    -- Fallback WS if not using Domo's CombatEngine/profile
    ws_name = 'savage blade',
    ws_tp   = 2000,
}
