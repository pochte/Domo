--[[
##Crafting: Future Feature. Planning Phase. This LUA IS A BLUEPRINTS FILE
##plans and ideas go here.

-- This folder is reserved for Domo's future crafting automation.
-- Do NOT implement synthesis automation here until a dedicated patch.
-- Crafting is backlog / future work so it does not block combat or Jobs UI.

## Goals (from design notes)
-- 1. Player clicks Craft Record. Domo begins watching the next synthesis.
-- 2. Player manually crafts one item.
-- 3. Domo records the synthesis and identifies the item / recipe.
-- 4. Player clicks Craft Start.
-- 5. Domo repeats the same craft until materials run out.
-- 6. Stop safely when synthesis cannot continue.
-- 7. Accessible from any job (Jobs tab -> Craft section at the bottom).
-- 8. Must not interfere with normal manual crafting when automation is off.

## Technical sketch (not implemented)
-- * Packet watch for synthesis result / crystal use (research 0x06F / related).
-- * Store last recipe fingerprint: crystals, ingredients, result item id.
-- * Queue: open craft menu -> place ingredients -> synthesize -> wait result.
-- * Abort conditions: missing mats, inventory full, zoning, combat, status busy.
-- * UI: Craft Record | Craft Start | Craft Stop on Jobs tab (all jobs).
-- * Possibly multiple files under Logic/Crafting/:
--     CraftLogic.lua   -- state machine / public API
--     CraftPackets.lua -- incoming/outgoing handlers
--     CraftUI.lua      -- optional if Jobs tab gets too large

## Explicitly out of scope for now
-- No auto-farming of materials.
-- No HQ-only loops.
-- No crystal shopping.

## Status
-- BLUEPRINT ONLY. No runtime code loaded from this folder yet.
]]
