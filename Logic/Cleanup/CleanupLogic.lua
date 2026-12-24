-- DOMO CLEANUP SYSTEM  (loader)
--
-- The cleanup code lives in Logic/Misc/Cleanup/:
--   CU_core.lua    shared helpers, //domo dispatcher, tick, list reload
--   CU_trade.lua   NPC trade queue
--   CU_sell.lua    vendor sell queue
--   CU_trash.lua   auto-trash / drop logic
--   CU_buy.lua     vendor / NPC buy helpers
-- Abyssea chest logic lives in Logic/ZoneLogic/Abyssea/abysseaChest.lua (CU_chests.lua is a shim).

local _p = windower.addon_path .. 'Logic/Misc/Cleanup/'
dofile(_p .. 'CU_core.lua')
dofile(_p .. 'CU_trade.lua')
dofile(_p .. 'CU_sell.lua')
dofile(_p .. 'CU_trash.lua')
dofile(_p .. 'CU_buy.lua')
