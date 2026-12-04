# Domo — Patch Notes

## Chests, Abyssea & Escha (current)

### Abyssea chests (`Logic/Cleanup/CleanupLogic.lua`)
- Auto-open **all** Sturdy Pyxis (gold/blue/red share the same entity name)
- **4 yalm** open range + final range check before Forbidden Key (no out-of-range key spam)
- **2 second idle** required before auto-open starts
- Reliable target via incoming **0x058** (SetTarget-style); `/target <id>` does not work
- **Open Chest Now** = key current target only
- **Chest Counter** session stat in the Abyssea UI section (click to reset; resets on zone)
- Chests ON is **saved** across reload; runs without `//domo start`

### Escha (`Logic/Escha/EschaLogic.lua`)
- Target + Enter on Emblazoned Reliquary (no key; you loot)
- Same **4 yalm** / **2s idle** rules
- **Chest Counter** in the Escha UI section

### Abyssea proc mode (`Logic/Abyssea/AbysseaLogic.lua`)
- Red/Blue WS pools filtered by **known weapon skills + equipped weapon skill type**
- Skips WS you cannot fire with current gear

### Cleanup (still true)
- Auto-Trash, Drop Crystals, NpcSell queue, Moogle/Shami/Oboro trade queue
- Utility tick always on while Domo is loaded

### Files touched
- `Logic/Cleanup/CleanupLogic.lua`
- `Logic/Escha/EschaLogic.lua`
- `Logic/Abyssea/AbysseaLogic.lua`
- `ui/UI.lua`
- `Domo.lua`
- `ReadMe.md`, `PATCH_NOTES.md`

---

## Suggested tests
1. Abyssea Chests ON → stand within 4 yalms of a Sturdy Pyxis with a Forbidden Key → opens after 2s idle.
2. Step out of range → no key error spam.
3. Gold pyxis opens the same as other colors.
4. Chest Counter increments; zone change resets it.
5. Escha Chests ON → Reliquary within 4 yalms → Enter open; loot manually.
6. Abyssea RED with a sword → only sword-family proc WS attempted.

---

## Earlier highlights (still in effect)
- Engage failsafe ~5s, sticky leader, party chat allowlist, Job tab FFXI order, puller/Limbus, mute, corner scale, skills in Logic/Combat.
- NIN Element wheel gates magic bursts.
- Trade queue: `//domo trade add` / `trade all` / `trade go`.
