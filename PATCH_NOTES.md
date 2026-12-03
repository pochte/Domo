# Domo — Patch Notes

## Abyssea, Cleanup & NIN burst (current wave)

### Abyssea (`Logic/Abyssea/`)
- Mode cycle in Settings: **OFF → RED → BLUE → YELLOW**
- Procs only on NMs in `AbysseaNMs.lua` (skip guaranteed-junk style targets)
- Red: elemental WS pool · Blue: time-of-day physical WS · Yellow: day-element spells
- Best-effort rotation until `!!` or pool exhausted

### Cleanup (`Logic/Cleanup/` + `data/`)
- **Chests:** color toggles (Blue/Red/Gold/White/Temp), Forbidden Key, Cleanup ON auto-open
- **Trash:** `data/Trash.lua` — geodes, avatarites, wings, Lizard Egg, etc.
- **Auto-Trash** + **Drop Crystals** toggle (default OFF keeps crystals for Moogle)
- **NpcSell:** `data/NpcSell.lua` — queue then open any shop (SellNPC-style packets)
- **Trade Moogle / Shami:** crystals/clusters and seals/crests
- **Trade queue (Oboro-style):**
  - `//domo trade add "Weapon"`
  - `//domo trade all "Pluton"`
  - **Trade Go** UI button / `//domo trade go` — combines singles + full material stacks until mats run out
- Commands: `trash` / `sell` / `trade` / `cleanup` (quoted item names supported)

### NIN magic burst fix
- Job Settings **Element** wheel now gates magic bursts
- Selected element only (e.g. Light/Thunder → Raiton family) when the skillchain allows it
- **Auto** keeps previous multi-element behavior
- Stops ninjutsu spam after every WS when there is no matching SC window for that element
- End-of-chain wait still applies when `ws_sc_chain` is set

### Files touched (this wave)
- `Logic/Abyssea/*`, `Logic/Cleanup/CleanupLogic.lua`
- `data/Trash.lua`, `data/NpcSell.lua`
- `Logic/Combat/magicburst.lua` (preferred-element burst filter)
- `ui/UI.lua`, `Domo.lua`, docs

---

## Suggested tests
1. NIN Job Element = Thunder → only Raiton on valid SC; no spam between WS with no window.
2. Cleanup Auto-Trash ON → geodes drop; Drop Crystals OFF → crystals stay.
3. Target Shami → Trade button stores seals.
4. `trade add` weapon + `trade all Pluton` → Trade Go on Oboro.
5. Abyssea mode Red on a listed NM → attempts elemental WS when TP ready.

---

## Earlier highlights (still in effect)
- Engage failsafe ~5s, sticky leader, party chat allowlist, Job tab FFXI order, puller/Limbus, mute, corner scale, skills in Logic/Combat.
