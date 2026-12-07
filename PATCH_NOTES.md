# Domo — Patch Notes

## 1.0 — Update Plugin, saved NMs/PHs, ToD tracker, trust fix

- **Update Plugin** (Settings > Debug, or `//domo update`): checks the latest GitHub release, click again to install. Backs up first, keeps your data. **Profiles are never overwritten**; changed ones are copied to `Profiles/backups` and listed in chat. Files: `update.bat`, `update.ps1`, `Logic/Updater.lua`.
- **NMs/PHs you add are saved**: first add = session, second add = permanent (`data/user_known.txt`). `//domo nm name|ph remove`.
- **NM ToD tracker**: `//domo tod`, UI **Show ToDs**, 72h expiry, saved in `data/known_tod.txt`.
- **Trust summons work with Domo stopped**; level-sync no longer gets stuck.

## 2026-12-05 — NM Hunt, Utility tab, Trusts, title, chests by model

### UI tabs
- New order: **Controls -> Trusts -> Job -> Utility -> Settings** (Settings last).
- **Utility** holds Abyssea / Escha / BCNM / NM Hunt and Cleanup (no longer buried under Settings).
- Panel title shows job info: **`Domo BLM/WHM ML40`** (main/sub; **ML##** only when master level is known and > 0).

### NM Hunt (`Logic/Targeting/Core.lua`, `data/KnownPHs.lua`, `Domo.lua`)
- Toggle under **Utility -> NM Hunt** (or `//domo nm`). Does **not** need `//domo start`.
- Every new `<t>`: `Targeting: Name, ID: ####`.
- Known **PH** (server ID) -> `PH selected! Engaging the PH of <NM>!` + run-in + `/attack` (Semi-Auto safe).
- Known **NM** (exact name) -> `NM TARGETED!` + run-in + attack.
- **Cities:** silent (no spam).
- **Players:** easter egg — *That's a Player. You can't fight them even if you wanted to.*
- **Stuck chase:** if not closing distance / dealing damage for **10s**, stop follow and warn (coroutine tick; no prerender).
- Commands:
  - `//domo nm` / `on` / `off`
  - `//domo nm ph list`
  - `//domo nm ph add` — current `<t>`
  - `//domo nm ph add <id> [NM Name]` — paste ID from bg-wiki
  - `//domo nm name list` / `//domo nm name add`
- Permanent data: `data/KnownPHs.lua` (`Known_PHs` by ID, `Known_NMs` by name). Session adds are lost on reload unless copied into that file.
- Double "NM TARGETED!" announce fixed (one special line per target id).

### Abyssea chests by model (`Logic/Cleanup/CleanupLogic.lua`)
- Sturdy Pyxis still share the in-game name; Domo uses **model IDs** from 0x00E:
  - **965** Blue · **968** Red · **969** Gold · **970** Giant Gold
- UI toggles: **Blue / Red / Gold / Giant Gold** (plus master **Chests ON/OFF**).
- **Enabled** model -> auto-open / target-to-open (4 yalms, idle, Forbidden Key).
- **Disabled** model -> ignored while tabbing.
- **Disabled + player hits Enter** on that pyxis -> Domo opens it anyway.
- Escha unchanged: open all Emblazoned Reliquary when Chests ON (no color split).

### Trusts tab
- **Party leader** (or solo): click SMN / DIS -> local `Trust_Summon` / `Trust_Dismiss`.
- **Not leader:** party chat  
  `Please summon "Name"` / `Please dismiss "Name"`.
- Leader Domo still handles `trust summon/dismiss` **and** the Please… form.
- Trust detection in party list improved (NPC / known trust names / spell match).

### Mouse / other addons
- Domo mouse handler only **blocks** clicks on Domo's icon or panel. Outside Domo, events pass through (TrustSupport and others can receive clicks again).

### Docs
- `ReadMe.md` and `cheatsheet.txt` updated for Utility, NM Hunt, model chests, PH add-by-ID.

### Files touched
- `ui/UI.lua`
- `Domo.lua`
- `Logic/Targeting/Core.lua`
- `Logic/Targeting/CombatLock.lua` (ID in combat name formatting, earlier)
- `Logic/Cleanup/CleanupLogic.lua`
- `Logic/Party/TrustLogic.lua`
- `Logic/Party/PartyCommands.lua`
- `data/KnownPHs.lua`
- `ReadMe.md`, `cheatsheet.txt`, `PATCH_NOTES.md`

### Suggested tests
1. Utility tab present; Settings last; title shows `Domo JOB/SUB` (+ ML if applicable).
2. NM Hunt ON -> target mob -> Targeting line once; known PH engages; known NM prints NM TARGETED! once.
3. City zone -> no NM Hunt spam; target a player outside city -> easter egg.
4. Abyssea: disable Gold -> gold pyxis ignored on tab; Enter on it still opens.
5. Non-leader Trust SMN -> party `Please summon "…"`; leader acts.
6. Click TrustSupport hat / non-Domo UI while Domo panel open -> still works.

---

## Earlier — Chests, Abyssea & Escha

### Abyssea chests
- Auto-open Sturdy Pyxis; **4 yalm** range; **2s idle**; Forbidden Key; session **Chest Counter**; saved across reload; no `//domo start` required.

### Escha
- Target + Enter on Emblazoned Reliquary; same range/idle; session counter.

### Abyssea proc mode
- Red/Blue WS pools filtered by known WS + equipped weapon type.

### Cleanup
- Auto-Trash, Drop Crystals, NpcSell, Moogle/Shami/Oboro trade queue; utility tick while loaded.

---

## Earlier highlights (still in effect)
- Engage failsafe ~5s, sticky leader, party chat allowlist, Job tab FFXI order, puller/Limbus, mute, corner scale.
- NIN Element wheel gates magic bursts.
- Trade queue: `//domo trade add` / `trade all` / `trade go`.
