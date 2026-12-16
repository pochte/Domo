# Domo — Patch Notes

## 1.2 — Buy rebuilt, Trade Go/Stop merged

- **Buy**: `//domo buy <item> <count|fill>`. Domo clicks the NPC itself (target a merchant, or stand near a saved NPC), finds the item in the shop list, and buys. `fill` = free slots x stack size (+ room in part-full stacks), cut down to what your gil / Cruor / Sparks / Unity Accolades can pay for. `nocap` skips the gil check for Campaign-type shops. Old order (`buy 30 item`) still works.
- **Saved NPC items** (`data/BuyNpcs.lua`): Prize Powder (5 Unity NPCs), Acheron Shield (4 Sparks NPCs), Forbidden Key (Cruor Prospector).
- **Learn mode** for NPCs whose menu is not a plain shop: `//domo buy learn <item> <units>`, buy by hand, `//domo buy learn done`. Saved in `data/BuyRoutes.lua`. Experimental.
- **Fixed**: the old Buy used a wrong resource field for stack size (so it bought one item per packet).
- **UI**: new **[+] Buy** group in Utility > Cleanup (Prize Powder, Acheron Shield, Forbidden Key, Buy Last, Buy Stop, Learn Done).
- **UI**: Trade Go and Trade Stop are one button (reads Trade Stop while a trade runs). Trade Target button removed (`//domo trade target` still works).

## 1.1 — DeathLogic, level sync, sneak/invis, fishing, auto-target on start

- **Death / rez → `Logic/Party/DeathLogic.lua`**: party pauses on death; players cast highest raise (Arise → R3 → R2 → R1) by job priority. If no player can raise, leader swaps a random trust for **Ferreous Coffin**, fights one mob, dismisses Coffin, restores original trusts.
- **Level Sync**: party chat / `//domo sync <name>` finishes the current fight first, holds, syncs, resummons trusts. Leader auto-syncs to lowest master level when Level Sync is not up and party MLs differ.
- **Sneak / Invisible**: less silent failure (feedback when busy/cooldown), more reliable spell lookup/cast (`Logic/Jobs/SneakInvisLogic.lua`).
- **Fishing gather**: UI button enabled; repeats `/fish` only while idle (status 0); does not play the minigame or interrupt a bite.
- **Start with no target**: `//domo start` / party start picks current `<t>` if valid, else the closest attackable mob, and sets it as the fight target.


## 1.0 — NPC summoning, buying, trading, ToD

- **Fixes (batch 4)**: Danger Mode is OFF by default, 35 yalms, warns once per fight, no longer pauses combat, and is silent while Sneak/Invisible is on. Chest ON/OFF/IGNORE no longer triggers 'Mismatched setting types'. Sneak/Invisible order is now spells > Jig > ninjutsu > items. Job-tab wheels (RDM enspell, WHM bar spells) override the profile. The Job tab shows sub job options. Trusts are only summoned/dismissed between fights; Low MP swap waits for the party to be idle and resummons right away. Default combat distance 3.0 -> 3.4. Buffs go before ordinary nukes; skillchain and magic burst go before buffs. Pharmacy treats the party even when only someone else got hit.
- **Battle Distance** (Settings): Travel, Combat (1.46-6, +/-0.2), Pull (3-20), Cast Max, Cast Min, Previous, Reset, Save. Saved in `data/BattleDistance.lua`; defaults in `data/DefaultBattleDistance.lua`.
- **King Ranperre's Tomb safety**: the Locus monsters in `data/DangerMobs.lua` are never targeted, nothing within 40 yalms of them is targeted, and Domo backs you away if you get that close while running.
- **Pharmacy treats the party** (Medic Party button): WHM with Yagrush casts on yourself then the leader, Scholar uses Accession + Erase, everyone else treats each member in range; Divine Veil hits count for everyone they landed on.
- **DeathLogic**: the Ferreous Coffin plan starts when the fight is over, not mid-fight.
- **Fixes**: a stuck cast flag can no longer silently disable Sneak/Invisible/Pharmacy/trusts (watchdog); the trust queue rotates so one failing trust cannot block the rest and says why it is waiting; the Jig no longer ignored because of a stale busy counter; spells only count if your current jobs can cast them; the sneak/invis chat lines are gone.
- **UI**: opening a group or section closes the others (stops the freeze). **Multibox**: Mirror Clicks sends your clicks to your other windows. **Monitor change** reloads Domo automatically. **Deodorize** button. **Ignore Poison** in Pharmacy. **GEO Bolster** before Indi.
- **Built-in rules for every job**: keeps Reraise up when main/sub can cast it; death with Reraise up doesn't stop Domo; raised with Weakness = trusts summoned again, then wait it out (follower mage carries on, follower melee hangs back).
- **Voidwalker mode** (Utility): `/heal` pings on a schedule, faces the hinted direction, runs there, shows distance travelled, turns off when the target dies. Adapted from the VoidWalker addon.
- **Utility tab** split into Field Tools (pharmacy, gather incl. a `/fish` repeater), Voidwalker and Battle Zones.
- **Abyssea chests**: each colour is ON / OFF / IGNORE; OFF and IGNORE never use your key, even when you select the chest.
- **Trusts**: saved trusts are taken literally; default list reordered (Unity trust second, Koru-Moru skipped with an RDM); Dismiss All; low-MP swap for mage trusts; summons go out in order with less chat spam.
- **ToD** is kept per zone; NM Hunt > Command Reminder. More BCNM orbs (Microcosmic, Macrocosmic).
- Removed the "sending (TP ...)" chat message.
- **Summon NPC** (Trusts tab, `//domo npc`): save the trusts you like; summoned every time you start. Job clashes with real players are replaced from a default priority list; one Unity trust only; Sylvie never with a GEO; Cherukiki/Kupipi not with RDM/SCH/WHM/GEO.
- **Buy** (`//domo buy 30 selbina butter`): talk to the NPC; Domo buys from the shop list the server sends.
- **Trade** rebuilt on the TradeNPC addon (QuickTrade style): queue, Trade Go, `trade all`.
- **BCNM** orbs are traded with `/item "orb" <t>` (no trade window); a circle you target is used.
- **ToD**: any NM that dies near you is recorded (registered, or recognised from its death line); **Save ToD** button; 72h expiry; saved in `data/known_tod.txt`.
- **PH List** shows only the current zone (`ph list all` for everything).
- **NMs/PHs you add**: first add = session, second add = permanent (`data/user_known.txt`); `//domo nm name|ph remove`.
- **Join mode** toggle: trusted list or all players (red warning). Joiners are not auto-trusted in all-players mode.
- **Pharmacy**: dancers use Healing Waltz first; spells are only cast if your current jobs can cast them.
- Trust summons work with Domo stopped; level-sync no longer gets stuck.

## 2026-12-05 — NM Hunt, Utility tab, Trusts, title, chests by model

### UI tabs
- New order: **Controls → Trusts → Job → Utility → Settings** (Settings last).
- **Utility** holds Abyssea / Escha / BCNM / NM Hunt and Cleanup (no longer buried under Settings).
- Panel title shows job info: **`Domo BLM/WHM ML40`** (main/sub; **ML##** only when master level is known and > 0).

### NM Hunt (`Logic/Targeting/Core.lua`, `data/KnownPHs.lua`, `Domo.lua`)
- Toggle under **Utility → NM Hunt** (or `//domo nm`). Does **not** need `//domo start`.
- Every new `<t>`: `Targeting: Name, ID: ####`.
- Known **PH** (server ID) → `PH selected! Engaging the PH of <NM>!` + run-in + `/attack` (Semi-Auto safe).
- Known **NM** (exact name) → `NM TARGETED!` + run-in + attack.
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
- **Enabled** model → auto-open / target-to-open (4 yalms, idle, Forbidden Key).
- **Disabled** model → ignored while tabbing.
- **Disabled + player hits Enter** on that pyxis → Domo opens it anyway.
- Escha unchanged: open all Emblazoned Reliquary when Chests ON (no color split).

### Trusts tab
- **Party leader** (or solo): click SMN / DIS → local `Trust_Summon` / `Trust_Dismiss`.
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
2. NM Hunt ON → target mob → Targeting line once; known PH engages; known NM prints NM TARGETED! once.
3. City zone → no NM Hunt spam; target a player outside city → easter egg.
4. Abyssea: disable Gold → gold pyxis ignored on tab; Enter on it still opens.
5. Non-leader Trust SMN → party `Please summon "…"`; leader acts.
6. Click TrustSupport hat / non-Domo UI while Domo panel open → still works.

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
