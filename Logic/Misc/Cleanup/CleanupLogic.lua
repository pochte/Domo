-- DOMO CLEANUP SYSTEM  (loader)
--
-- The cleanup code lives in Logic/Cleanup/:
--   CU_core.lua    shared helpers, //domo dispatcher, tick, list reload
--   CU_trade.lua   NPC trade queue
--   CU_chests.lua  Abyssea chests
--   CU_trash.lua   trash list, manual drop, Auto-Trash
--   CU_sell.lua    NPC sell list / sell queue
--   CU_buy.lua     NPC buying (//domo buy)
-- Order matters: core first, trash before sell (sell uses the trash set).
local base = windower.addon_path .. 'Logic/Cleanup/'
for _, name in ipairs({ 'CU_core', 'CU_trade', 'CU_chests', 'CU_trash', 'CU_sell', 'CU_buy' }) do
    local ok, err = pcall(dofile, base .. name .. '.lua')
    if not ok then
        windower.add_to_chat(167, '[Domo] Cleanup: could not load ' .. name .. '.lua: ' .. tostring(err))
        if name == 'CU_core' then break end
    end
end
-- Also load list files when this is loaded into an active session.
if Cleanup_Reload_Lists then pcall(Cleanup_Reload_Lists) end
