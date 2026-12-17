# Domo — Patch Notes
## 1.0.0 — Initial release
- **Mount controls:** Added a Utility section at the top with Set Mount, Mount / Dismount and Set Hotkey. Default shortcut is Ctrl+E; it only triggers while the chat input is closed. The selected mount and shortcut are saved per character.
- **Buy rebuilt:** `//domo buy <item> <count|fill>`.
  - Domo interacts with the NPC, reads the shop list and buys the requested item.
  - `fill` calculates available inventory space, including partially filled stacks.
  - Purchase quantities are limited by available currency.
  - Supports gil, Cruor, Sparks and Unity Accolades.
  - `nocap` skips the gil check for supported Campaign-style shops.
  - Previous command order remains supported.
- **Saved NPC buying routes:** Prize Powder, Acheron Shield and Forbidden Key.
- **Learn mode:** Allows special NPC menus to be recorded for later buying. Experimental.
- **Buy UI:** Added a Buy group under Utility → Cleanup, including saved items, Buy Last, Buy Stop and Learn Done.
- **Trade UI:** Trade Go and Trade Stop now share one button. The button changes while a trade is running.
- **Sell queues:** Inventory selling runs in batches of 32 slots with a 0.5-second pause between batches, then reports total gil earned once at completion.
- Removed the separate Trade Target button. `//domo trade target` remains available.
### Party, job and automation systems
- **Death / Raise coordination:** Added `Logic/Party/DeathLogic.lua`.
  - Party automation pauses appropriately on death.
  - Players coordinate raise attempts using the strongest available raise spell.
  - Raise priority is based on job capability.
  - If no player can raise, the leader can temporarily summon Ferreous Coffin, use it to fight one mob, then restore the original Trust party.
- **Level Sync:**
  - Added party chat and `//domo sync <name>` support.
  - Finishes the current fight before syncing.
  - Holds the party, syncs and restores Trusts.
  - Leader can automatically sync to the lowest Master Level when appropriate.
- **Sneak / Invisible:** Improved spell lookup, casting reliability and feedback when busy or on cooldown.
- **Fishing:** Added the Gather Mode fishing repeater. Repeats `/fish` only while idle; does not play the fishing minigame or interrupt a bite.
- **Start without a target:** Starting Domo or receiving a party start command now selects the current valid target or the closest attackable mob.
### Pharmacy, Battle Distance, safety and utility
- **Battle Distance:** Added separate Travel, Combat, Pull, Cast Max and Cast Min settings.
  - Combat distance can be adjusted in the UI.
  - Previous values, reset and save controls included.
  - Settings are stored separately from the general character settings.
  - Located in **Settings (tab 5)**.
- **King Ranperre's Tomb safety:** Designated Locus monsters are excluded from targeting. Domo also avoids targets within the protected area and backs away when necessary.
- **Pharmacy:** Expanded party-wide status treatment.
  - White Mage with Yagrush uses its available area-effect treatment.
  - Scholar uses Accession + Erase.
  - Other jobs treat party members individually where appropriate.
  - Divine Veil effects are counted for the party members they reach.
  - Added Ignore Poison.
- **Death recovery:** Ferreous Coffin recovery begins after the current fight ends rather than interrupting combat.
- **Sneak / Invisible and Pharmacy reliability:** Added watchdog handling for stuck cast state.
- **Trust queue:** Improved rotation and failure feedback so one unavailable Trust does not block the rest.
- **Job rules:** Reraise maintenance, death while Reraise is active, and weakness recovery behaviour.
- **Voidwalker mode:** Added Utility integration based on Garyfromwork's VoidWalker addon.
- **Utility tab:** Expanded to include Field Tools, Pharmacy, Gather Mode, Voidwalker and Battle Zones.
- **Multibox:** Added Mirror Clicks to send UI clicks to other Domo windows.
- **Monitor change:** Domo automatically reloads when the active monitor changes.
- **Deodorize:** Added a dedicated control.
- **GEO:** Bolster handling added before Indi casting.
- **Abyssea chests:** Individual ON / OFF / IGNORE behaviour for chest types.
- **Trust management:** Improved saved Trust handling, default ordering, low-MP Trust swaps and summon queue behaviour.
- **ToD tracking:** Stored by zone, with NM Hunt command reminders.
- **BCNM:** Added additional orb support, including Microcosmic and Macrocosmic orbs.
- **Pharmacy:** Dancers prioritise Healing Waltz; spells are only selected when the current jobs can cast them.
- **Trusts and Level Sync:** Trust summoning works while Domo is stopped; Level Sync recovery improved.
## Previous updates
### NM Hunt, Utility tab, Trusts and chest handling
- Reorganised the five UI tabs:
  1. Controls
  2. Trusts
  3. Job
  4. Utility
  5. Settings
- Moved Utility tools out of Settings.
- Added NM Hunt target announcements and automatic recognition of known PHs and NMs.
- Added PH and NM name management.
- Added NM Time of Death tracking.
- Added model-based Sturdy Pyxis identification:
  - 965 — Blue
  - 968 — Red
  - 969 — Gold
  - 970 — Giant Gold
- Added individual chest-type controls.
- Improved Trust detection and party summon/dismiss requests.
- Improved mouse handling so clicks outside Domo's panel are passed to other addons.
- Added job information to the Domo panel title, including Master Level when available.
### Earlier highlights
- Abyssea proc mode: Red, Blue and Yellow.
- Escha Emblazoned Reliquary interaction.
- Automatic trash dropping, NPC selling and trade queues.
- BCNM orb trade assistance.
- Crafting helper using `/lastsynth`.
- Limbus objective monitoring.
- Party leader and follower coordination.
- Camp puller support.
- NIN elemental magic burst selection.
- COR roll automation.
- Session EXP, LP, EP and CP statistics.
- UI skin selection, resizing and sound controls.
- Trade queue commands: `//domo trade add`, `//domo trade all` and `//domo trade go`.