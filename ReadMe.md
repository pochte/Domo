# Domo
![Domo](ui/img/intro.png)
**A Windower addon for automating FFXI farming, combat, gathering and party management.**
**Domo arigato, Mr. Roboto.**
Domo automates combat, hunting, job abilities, spells, buffs, healing, Trust management and party coordination. Whether running solo or coordinating multiple characters, Domo handles the busywork so you can focus on playing.
A clickable Domo face icon opens and closes the UI.
See **`cheatsheet.txt`** for a compact command reference.
---
## Features
### Combat and automation
- **Play modes:** Leader (auto-hunt), Follower (assist), Semi-Auto (you engage; Domo handles combat).
- **Camp / Free Roam:** Stay near a camp origin or roam within a configurable radius.
- **Camp puller:** Optional puller role. The puller can roam farther while the rest of the party handles assigned targets.
- **Targeting:** Origin hunting, automatic target selection, ranged/spell pulls and melee failsafe.
- **Battle Distance:** Separate travel, combat, pull and casting distances.
- **Weaponskills:** Full skillchain, opener-only, closer-only and party skillchain continuation.
- **Magic:** Skillchain-aware magic bursts, free nuking, weather support, AOE mode and mage engage/TP options.
- **Job profiles:** Per-job buffs, debuffs, cures, abilities, food and weaponskills (`Profiles/`).
- **Job options:** Per-job settings for elements, enspells, bar spells, rolls, songs, GEO bubbles, RUN runes and more.
- **COR rolls:** Preferred rolls, lucky/unlucky handling, Double-Up and Snake Eye logic.
- **THF:** Treasure Hunter mode with Feint, Sneak Attack, Trick Attack and weaponskill handling.
### Party and Trust management
- **Party coordination:** Start, Stop, Hold, Go Home and session statistics.
- **Leader / Follower:** Characters coordinate through queued, rate-limited party commands.
- **Trust management:** Summon, dismiss, save preferred Trusts and handle unavailable Trusts.
- **Summon NPC:** Save a preferred Trust party and have Domo summon it when starting.
- **Party recovery:** Death detection, coordinated raises and recovery after weakness.
- **Level Sync:** Manual party sync and automatic Master Level sync when appropriate.
- **Healing:** Automatic cures, emergency healing, party debuff cleansing and mage resting.
- **Pharmacy:** Automatic status removal using suitable spells, job abilities and items. Supports party-wide treatment and job-specific methods.
- **Sneak / Invisible:** Automatic application using available spells, abilities and items.
### Utility and gathering
- **Abyssea:** Proc mode and Sturdy Pyxis handling by model, with individual chest controls and a session counter.
- **Escha:** Automatic Emblazoned Reliquary interaction and session counter.
- **BCNM:** Orb trade assistance.
- **NM Hunt:** Target announcements, PH and NM recognition, automatic engagement and Time of Death tracking.
- **Voidwalker:** `/heal` tracking, directional facing, optional movement and distance reporting.
- **Cleanup:** Automatic trash dropping, NPC sell queues, item trade queues and buying.
- **Gather Mode:** Mining, logging, harvesting and clamming automation.
- **Fishing:** Optional `/fish` repeater while idle. This does not play the fishing minigame.
- **Crafting:** Record a synthesis and repeat it with `/lastsynth` until materials run out.
- **Limbus:** Apollyon and Temenos objective monitoring, with party hold and next-floor notification.
### Additional systems
- **Session statistics:** Kills, EXP, LP, EP and CP totals, hourly rates and Master Level CP ETA.
- **Warp / Go Home:** Searches available bags for warp items without moving items from storage.
- **Multibox:** Mirror Clicks can send UI clicks to other Domo windows.
- **Monitor change:** Automatically reloads Domo when the active monitor changes.
- **Sound controls:** Mute BGM and sound effects separately.
- **Safety:** Configurable danger handling and special avoidance rules for designated dangerous areas.
---
## Installation
1. Open your Windower `addons` folder.
2. Create or replace a folder named `Domo`.
3. Copy the addon files in, preserving the folder structure.
4. Load the addon:
```text
//lua load Domo
```
Alternatively, add `lua load Domo` to your Windower init script.
**Important:** Keep the folder structure intact. Domo uses separate logic modules, job profiles, UI sections and runtime data.
---
## Launcher icon and UI
Click the Domo face icon to show or hide the panel.
![Domo UI](ui/img/intro.png)
| Action | Result |
|---|---|
| Click the Domo icon | Show / hide the panel |
| Drag the icon | Move it |
| Panel X / − | Hide / minimize |
| Mouse wheel over panel | Change scale |
| Drag bottom-right corner | Resize the panel |
| Drag panel body | Move the panel |
| Mute controls | Toggle BGM / sound effects |
### UI commands
```text
//domo ui
//domo ui show
//domo ui hide
//domo ui reset
//domo ui skin ffxi
//domo ui skin ffxiv
```
### UI tabs
![Domo UI Main](ui/img/mainmenu.gif)
Domo has **five tabs**:
1. **Controls** — Start/Stop, Hold, Session Stats, Go Home, play modes and character automation toggles.
2. **Trusts** — Summon, dismiss, save preferred Trusts and manage party Trusts.
3. **Job** — Food controls and collapsible job-specific settings.
4. **Utility** — Pharmacy, Gather Mode, Battle Zones, Voidwalker, Abyssea, Escha, BCNM, NM Hunt and Cleanup.
5. **Settings** — Battle Distance, UI skin, radius, sound controls, crafting controls, trusted players, join settings and debug options.
**Battle Distance is in Settings (tab 5).** It is not a separate tab.
In-game settings are saved per character. Shared job profiles are not rewritten by UI changes.
<!-- Suggested screenshot: A composite showing all five Domo UI tabs. -->
---
## Play modes
| Mode | Behaviour |
|---|---|
| **Leader** | Automatically selects and engages targets. Announces leadership to the party. |
| **Follower** | Assists the designated player or party leader. Waits for the leader to start. |
| **Semi-Auto** | You select and engage targets; Domo handles combat after you engage. |
Cycle order: **Semi-Auto → Leader → Follower**.
```text
//domo leader
//domo follower
//domo follower <name>
//domo semiauto
```
<!-- Suggested screenshot: Leader, Follower and Semi-Auto controls in the Controls tab. -->
---
## Battle Distance
![Battle Distance](ui/img/battledistance.png)
**Settings → Battle Distance**
Domo uses separate distance values for different parts of its behaviour:
- **Travel:** How far Domo can move while travelling.
- **Combat:** Preferred distance while fighting.
- **Pull:** Distance used when pulling targets.
- **Cast Max / Cast Min:** Casting distance limits.
The UI provides adjustment controls, previous values, reset and save options.
Values are saved separately from the general settings.
---
## Job settings
The Job tab displays jobs in FFXI job-list order.
Options depend on the selected job and its profile. Examples include:
| Job | Options |
|---|---|
| THF | Treasure Hunter mode |
| WHM | Element bar and status bar spells |
| BLM / SCH | Nuke element; SCH storm helpers and skillchain preferences |
| RDM | Enspell and separate nuke element |
| BRD | Song selection, Honor March and Aria |
| NIN | Utsusemi and elemental ninjutsu |
| SMN | Summoning mode and avatar |
| COR | Preferred rolls |
| GEO | Indi, Entrust and Geo options |
| RUN | Rune selection and defensive buffs |
Job options are profile-dependent and may vary as more settings are added.
<!-- Suggested screenshot: Job tab showing a few expanded job-specific sections. -->
---
## Party coordination
Domo clients communicate using party chat commands. Messages are queued and rate-limited to avoid flooding party chat.
Common party commands include:
- `I'm the Leader`
- `start`
- `stop`
- `hold`
- `go home`
- `tnl`
- `sync`
- Trust summon and dismiss requests
- Puller assignment
- Limbus floor notifications
Status and diagnostic messages remain local to the Windower log.
### Death and recovery
When a party member dies, Domo coordinates recovery:
- Party automation pauses appropriately.
- Characters capable of raising can coordinate raise attempts.
- Raise selection prioritises stronger available raise spells.
- If no player can raise, the leader can use a temporary Trust recovery strategy.
- After being raised, Domo handles Trust restoration and weakness recovery according to the character's role.
### Level Sync
Domo supports manual level sync through party commands and automatic Master Level sync when the party meets the required conditions.
```text
//domo sync <name>
```
---
## Pharmacy and status removal
Pharmacy handles party status ailments using available job abilities, spells and items.
- Can treat party members within range.
- Uses job-specific methods where available.
- Dancers prioritise Healing Waltz.
- Scholars can use Accession with Erase.
- White Mages with Yagrush use their available area-effect healing options.
- Divine Veil effects are accounted for when treating party members.
- Includes options such as Ignore Poison.
Pharmacy is available from Utility and does not require the normal combat loop to be started.
---
## Utility
Utility contains Domo's field tools, zone automation and inventory management.
### Mount controls
The Mount section is at the top of the Utility tab. Ride the mount you want and click **Set Mount** to save it. **Mount / Dismount** toggles that mount. The default shortcut is **Ctrl+E** (only active while the game chat box is closed). Use **Set Hotkey** for the command syntax, or enter `//domo mount hotkey ^r` to change it.
Commands:
- `//domo mount set "Mount Name"` — choose a mount directly.
- `//domo mount toggle` — mount or dismount.
- `//domo mount hotkey ^e` — set the shortcut (Windower modifier symbols: `^` Ctrl, `!` Alt, `~` Shift).
- `//domo mount status` — show the selected mount and shortcut.
### Gather Mode
![Gather Mode](ui/img/crafting.png)
Gather Mode supports:
- Mining
- Logging
- Harvesting
- Clamming
- Fishing repeater
Fishing repeats `/fish` while the character is idle. It does not automate the fishing minigame or interrupt an active bite.
### Battle Zones and safety
![Battle Zones](ui/img/zones.png)
Domo includes zone-specific behaviour and safety rules.
King Ranperre's Tomb has special Locus avoidance rules: designated dangerous monsters are excluded from targeting, nearby targets are avoided, and Domo backs away when necessary.
### Voidwalker
Voidwalker tracks the directional hints generated by `/heal`.
It can:
- Send `/heal` pings while moving.
- Face the indicated direction.
- Optionally move towards the target.
- Report distance travelled.
- Stop tracking when the target dies.
The implementation is adapted from Garyfromwork's VoidWalker addon.
### Abyssea
Abyssea proc modes:
- **Red:** Elemental weaponskill pool.
- **Blue:** Physical weaponskill pool based on Vana'diel time.
- **Yellow:** Elemental spell pool.
Weaponskills are filtered according to equipped weapons and usable abilities.
Sturdy Pyxis are identified by model rather than name:
| Model | Chest |
|---:|---|
| 965 | Blue |
| 968 | Red |
| 969 | Gold |
| 970 | Giant Gold |
Each chest type has its own control, alongside the master chest toggle and session counter.
Enabled chests can be automatically opened when nearby and idle with a Forbidden Key available. Disabled types are ignored by automatic scanning, but manual interaction remains possible.
### Escha
Domo can automatically interact with nearby Emblazoned Reliquary chests.
- Uses target + Enter.
- Does not require a key.
- Includes a session counter.
- Does not require `//domo start`.
### BCNM
BCNM orb assistance uses the targeted entrance and trades the selected orb without opening a normal trade window.
### NM Hunt
NM Hunt can run while Domo is loaded; it does not require `//domo start`.
- Announces the current target name and server ID.
- Recognises known PHs by ID.
- Recognises known NMs by exact name.
- Automatically engages recognised targets.
- Stays quiet in cities.
- Stops a chase when it detects that the character is not making progress.
- Tracks NM Time of Death.
Commands:
```text
//domo nm
//domo nm on
//domo nm off
//domo nm ph list
//domo nm ph add
//domo nm ph add <id> [NM Name]
//domo nm ph remove <id>
//domo nm name list
//domo nm name add
//domo nm name remove <name>
//domo tod
//domo tod add [name]
//domo tod remove <name>
//domo tod clear
```
### SuperWarp Shortcuts
![SuperWarp Shortcuts](ui/img/superwarp.png)
A quick-reference list of commonly visited destinations, powered by SuperWarp. Requires the SuperWarp addon to function.
### Cleanup: Trash, Sell, Trade and Buy
![Cleanup](ui/img/cleanup.png)
Cleanup runs while Domo is loaded and does not require `//domo start`.
Features include:
- Automatic trash dropping.
- Optional crystal and cluster dropping.
- Manual drop of the configured trash list.
- NPC sell queue.
- Trade queue for Moogle, Shami and Oboro-style trades.
- Buying items directly from NPC shop lists.
- Saved NPC buying routes for supported special shops.
- Experimental learn mode for NPC menus that require a special interaction sequence.
Buying commands:
```text
//domo buy <item> <count>
//domo buy <item> fill
//domo buy learn <item> <units>
//domo buy learn done
```
Trade commands:
```text
//domo trade add "Weapon"
//domo trade all "Pluton"
//domo trade go
```
---
## Crafting
Crafting is a lightweight helper using the game's `/lastsynth` command.
Record one synthesis, then start crafting to repeat it until materials run out.
This is best-effort automation; it does not inject complete crafting recipes into the client.
---
## Limbus
Domo monitors Apollyon and Temenos unit-summary messages.
When an objective is completed, Domo can hold the party and announce:
`Next floor! <call16>`
Completion detection depends on the chat text received from the game.
---
## Warp / Go Home
Domo scans available inventory bags for usable warp items.
It does not move items from safe, storage or locker.
Black Mages can coordinate party warps and warp themselves last.
---
## Session statistics
`//domo tnl` displays session progress, including:
- Kills
- EXP
- Limit Points
- Experience Points
- Capacity Points
- Per-hour rates
- Master Level CP estimate where applicable
---
## Notes
- Do not replace `ui/assets/domologo.png` casually; it is the Domo launcher logo.
- The `data/` folder contains per-character runtime data and should not be committed as shared configuration.
- Shared job profiles live in `Profiles/`.
- Some automation depends on game chat messages and may be affected by client or server changes.
- Features described as experimental or best-effort may have limitations.