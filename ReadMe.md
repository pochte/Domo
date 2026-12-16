# Domo

A Windower addon for automating FFXI farming while you're away from the keyboard.

**Domo arigato, Mr. Roboto.**

Domo hunts mobs, fights, manages job abilities and spells, maintains buffs, heals the party, and handles Trust recovery. Multiple characters can coordinate through party chat. A clickable Domo face icon opens and closes the UI.

See **`cheatsheet.txt`** for a one-page command list and TL;DR.

---

## Features

- **Play modes:** Leader (auto-hunt), Follower (assist), Semi-Auto (you engage; Domo fights after that). Melee defaults to Leader; mages default to Follower (click to change).
- **Camp / Free Roam:** Stay near a camp origin, or roam within radius (default radius 20).
- **Camp puller:** Optional puller role (COR/RNG → BRD → PLD/RUN/WAR). Puller may roam up to 30 yalms; others fight assigned mobs. Leader focuses Trust control when a puller is set.
- **Combat and targeting:** Origin hunting, ranged/spell pull with melee failsafe (~5s), needed-buff gates that never stall forever.
- **Weaponskills:** Full chain, opener-only, closer-only, or party skillchain continuation.
- **Magic:** Bursts (end-of-chain aware), free nuking, weather support, AOE mode, mage engage/TP option.
- **Job profiles:** Per-job buffs, debuffs, cures, abilities, food, weaponskills (`Profiles/`).
- **Job tab:** Collapsible sections in **FFXI job-list order**. Per-job options (element, enspell, bars, rolls, songs, GEO bubbles, RUN runes, …). Display All lists every job; each still opens/closes alone.
- **COR rolls:** Preferred rolls; lucky → stop, unlucky → Double-Up, lucky−1 → Snake Eye then Double-Up.
- **Healing:** Automatic curing, emergency cures, mage resting, party debuff cleansing.
- **Trust management:** Tracks Trusts seen while Domo is running; leader summon/dismiss; soft “don’t have X” replies.
- **Party coordination:** Start/Stop toggle, Hold, Go Home, Session Stats. Leader announces `I'm the Leader` on Start. Party chat is **command-only** (queued, rate-limited) — no Domo/bot spam.
- **Session stats (`tnl`):** Kills, EXP, LP, EP, CP + per-hour rates; Master Level CP ETA when applicable.
- **Food:** Auto-eat selected food; continue if empty. Combined with Job on the same tab area.
- **Limbus (Apollyon/Temenos):** Watches unit-summary chat; on objective complete → party hold + `Next floor! <call16>`.
- **Warp / Go Home:** Scans bags for warp items (no safe/storage/locker moves); BLM can warp party and self last.
- **UI:** Tabs Controls / Trusts / Job / **Utility** / Settings; launcher icon; scale via wheel or **drag bottom-right corner**; mute BGM+SE via `/mutebgm` + `/mutese`.
- **Crafting (light):** Record one synth → Start Craft repeats `/lastsynth` until mats fail.
- **Abyssea:** Proc mode (Red / Blue / Yellow); Sturdy Pyxis by **model** (Blue/Red/Gold/Giant) + Forbidden Key; session counter.
- **Escha:** Auto-open Emblazoned Reliquary (target + Enter, no key); session chest counter.
- **NM Hunt:** `<t>` name + ID; known PH IDs auto-engage; known NM names → **NM TARGETED!**; quiet in cities.
- **Cleanup:** Auto-trash, NPC sell queue, Moogle/Shami/Oboro-style trade queue — runs while Domo is loaded (no `//domo start` required).

---

## Installation

1. Open your Windower `addons` folder.
2. Create or replace a folder named `Domo`.
3. Copy the addon files in, preserving structure.

```text
Domo/
├── Domo.lua
├── settings.lua
├── ReadMe.md
├── PATCH_NOTES.md
├── cheatsheet.txt
├── Profiles/                 (WAR, WHM, BLM, NIN, COR, RUN, …)
├── Logic/
│   ├── Combat/               (skills, skillchain, magicburst, JobLogic)
│   ├── Party/                (Camp, FollowerGate, Leader, PartyCommands, Trust, Warp)
│   ├── Jobs/                 (JobSettings, cor/thf/smn/brd/… logic, HealBuff, Rest)
│   ├── Targeting/            (TargetLogic loader + Selection, Engage, Combat, …)
│   ├── Abyssea/              (AbysseaLogic, AbysseaNMs — proc mode)
│   ├── Escha/                (EschaLogic — Reliquary open)
│   ├── Cleanup/              (CleanupLogic — chests, trash, sell, trade)
│   ├── Crafting/             (CraftLogic)
│   └── FoodLogic.lua
├── ui/
│   ├── UI.lua
│   └── assets/               (domologo.png — do not replace casually)
├── debug/
│   └── Debug.lua
└── data/                     (runtime; gitignore)
    ├── settings.xml
    ├── KnownPHs.lua          (PH IDs + NM names for NM Hunt)
    ├── trusted_players.txt
    ├── known_trusts.txt
    └── ui_pos.txt
```

```text
//lua load Domo
```

Or `lua load Domo` in your Windower init script.

---

## Launcher icon and UI

| Action | Result |
|--------|--------|
| **Click** the Domo face icon | Show / hide the panel |
| **Drag** the icon | Move it (saved) |
| Panel **X** / **−** | Hide / minimize |
| **Mouse wheel** over panel | Scale |
| **Drag bottom-right corner** | Scale (TrustSupport-style) |
| **Mute** (Settings) | Toggle `/mutebgm` + `/mutese` |
| Drag the panel body | Move panel |

```text
//domo ui
//domo ui show | hide | reset
//domo ui skin ffxi|ffxiv
```

### Tabs

1. **Controls** — Start/Stop (one toggle), Hold, Session Stats, Go Home; character toggles (buffs, cure, rest, autotarget, mage engage, AOE); modes (role, camp/roam, nuke/WS).
2. **Trusts** — Dismiss/summon; party leader acts locally, others ask in party (`Please summon/dismiss "Name"`).
3. **Job** — Food auto-eat + **collapsible job sections** (FFXI order). Reload Job after Moogle swaps. Display All = all headers, still one-open-at-a-time.
4. **Utility** — Abyssea / Escha / BCNM / NM Hunt; Cleanup (trash, sell, trade).
5. **Settings** — Skin, radius, mute, craft record/start, trusted players, join phrase, debug.

In-game edits **auto-save** to that character’s `data/settings.xml`. Shared `Profiles/*.lua` are not rewritten.

---

## Play modes

| Mode | Behavior |
|------|----------|
| **Leader** | Autotarget and engage. On Start: `/p I'm the Leader` so other Domo clients follow. |
| **Follower** | Assist named player / party leader. Idle until the leader has started. |
| **Semi-Auto** | You pick targets and engage; Domo only runs combat after you are engaged. |

Cycle order in UI: **Semi-Auto → Leader → Follower**.

```text
//domo leader
//domo follower [name|<t>]
//domo semiauto
```

---

## Job Settings (per character)

Jobs appear in **FFXI job-list order** (WAR … RUN). Expand a job to edit.

| Job | Controls |
|-----|----------|
| THF | TH Mode (Feint → SA → TA → WS) |
| WHM | Element bar + status bar (status names only) |
| BLM / SCH | Nuke element; SCH also storm helpers + ML solo SC preference |
| RDM | Enspell + **separate** nuke element |
| BRD | 4/5 songs, Honor March, Aria |
| NIN | Utsusemi, single Element cycle |
| SMN | Normal / Mewling (forces Cait Sith), avatar |
| COR | Roll 1, Roll 2 |
| GEO | Indi / Entrust / Geo (Refresh only when MP critical) |
| RUN | Rune wheel; Temper + Foil as needed buffs |
| Others | Placeholder until options are added |

Toggles save **silently** (UI shows state; no chat spam).

---

## Party chat protocol

Only **command** lines are sent to `/p` (queued ~1.6s apart):

- `I'm the Leader`
- `start` / `stop` / `hold`
- `go home` / `tnl`
- `trust summon|dismiss …`
- `sync …`
- `Name is puller.`
- `Next floor! <call16>`
- Short join phrase / soft trust rejects

Status messages stay in the local Windower log.

---

## Common commands

```text
//domo start | stop | hold
//domo tnl
//domo go home
//domo leader | follower | semiauto
//domo camp | roam
//domo reloadjob
//domo ui
```

Party: type the same phrases in party chat (or use Controls buttons) so the whole group acts together.

---


## Utility tab

**Utility** holds zone tools and cleanup (no longer buried under Settings).

| Group | Contents |
|-------|----------|
| **Abyssea** | Proc mode + chest master toggle + **Blue / Red / Gold / Giant Gold** model toggles + counter |
| **Escha** | Reliquary chests ON/OFF + counter |
| **BCNM** | Orb trade assist |
| **NM Hunt** | Target ID announce, PH list, add PH / NM name |
| **Cleanup** | Trash / sell / trade (same as before) |

---

## Abyssea

**Utility → Abyssea**

### Proc mode

Cycle **OFF → RED → BLUE → YELLOW**.

- Only attempts procs on NMs listed in `Logic/Abyssea/AbysseaNMs.lua`.
- **Red** — elemental WS pool, filtered to WS you can use with **equipped weapons**.
- **Blue** — physical WS by Vana’diel time of day (same weapon filter).
- **Yellow** — day-element spells.
- Best-effort rotation until `!!` or the usable pool is empty.

### Chests (Sturdy Pyxis)

All pyxis share the name `"Sturdy Pyxis"`. Domo tells colors apart by **model ID** (from NPC update):

| Model | Color | UI toggle |
|------:|-------|-----------|
| 965 | Blue | **Blue** |
| 968 | Red | **Red** |
| 969 | Gold (normal) | **Gold** |
| 970 | Gold (giant) | **Giant Gold** |

| Control | Purpose |
|--------|---------|
| **Chests ON/OFF** | Master switch for auto-open + target-to-open |
| **Blue / Red / Gold / Giant Gold** | Which models Domo may auto-open |
| **Chest Counter** | Opens this Abyssea session (click to reset) |

Behavior:

- **Enabled model** — within **4 yalms**, idle, Forbidden Key in inv → Domo targets and keys (also when you tab onto one).
- **Disabled model** — **ignored** while tabbing / auto-scanning.
- **Disabled + you hit Enter** on that pyxis → Domo **opens it anyway** (manual override).
- No `//domo start` required; toggle is **saved**.

---

## Escha

**Utility → Escha**

| Control | Purpose |
|--------|---------|
| **Chests ON/OFF** | Auto-open nearby Emblazoned Reliquary |
| **Chest Counter** | Session opens this Escha visit (click to reset) |

Rules:

- **Range:** **4 yalms**; idle gate as Abyssea.
- **No key** — target + **Enter**. You handle loot.
- No color split — opens all Reliquary when ON.
- No `//domo start` required.

---

## NM Hunt

**Utility → NM Hunt** (or `//domo nm`). Works while Domo is **loaded** — does **not** need `//domo start`. Safe in **Semi-Auto** (direct follow + `/attack`).

| Control / command | Purpose |
|-------------------|---------|
| **NM Hunt ON/OFF** | Every new `<t>` prints `Targeting: Name, ID: ####` |
| Known **PH** (by server ID) | `PH selected! Engaging the PH of <NM>!` + run-in + attack |
| Known **NM** (by exact name) | `NM TARGETED!` + run-in + attack |
| **Player** target | Easter egg: *That's a Player. You can't fight them even if you wanted to.* |
| **Cities** | Silent — no target spam |
| Stuck chase | If not closing distance / dealing damage for **10s**, stop follow and warn |

```text
//domo nm                  toggle
//domo nm on|off
//domo nm ph list
//domo nm ph add                    add current <t> ID (1st time = session, 2nd time = saved)
//domo nm ph add <id> [NM Name]     paste wiki ID (1st time = session, 2nd time = saved)
//domo nm ph remove <id>            forget a PH you added
//domo nm name list
//domo nm name add                  add current <t> name as NM (1st time = session, 2nd time = saved)
//domo nm name remove <name>        forget an NM you added
//domo tod                          list NM times of death (newest first)
//domo tod remove <name>            forget one
//domo tod add [<name>]             mark killed now (no name = your <t>)
//domo tod clear                    forget all
```

**Summon NPC:** Trusts tab. Save the trusts you like with **Save Trusts**; Domo summons them every time you start it. Clashes with a real player's job are replaced from a default list (Cornelia, Monberaux, Koru-Moru, one Unity Leader, Cherukiki, Kupipi, Joachim, Qultada, Ulmia). See `//domo npc list`.

**Voidwalker:** Utility tab. Adapted from the VoidWalker addon by Garyfromwork of Asura (its license is kept in `Logic/Jobs/VoidwalkerLogic.lua`). Pings with `/heal` while you move, faces the hinted direction, optionally runs there, reports how far you have travelled, and turns itself off when the thing you tracked dies.

**Buying:** target a merchant and type `//domo buy selbina butter 30`, or `//domo buy selbina butter fill` to fill the bag (cut down to what your gil can pay). Saved NPC items (Prize Powder, Acheron Shield, Forbidden Key) work from anywhere within 6 yalms of the NPC; special menus are learned once with `//domo buy learn`. See `cheatsheet.txt`.

**ToD tracker:** when a known NM dies where you can see it (your kill, your party's, or someone else's), Domo saves the time (`data/known_tod.txt`). The UI button **NM Hunt > Show ToDs** prints them all. An NM you have not killed for 72 hours drops off the list on its own.

Built-in data: `data/KnownPHs.lua` (`Known_PHs` by ID, `Known_NMs` by name). NMs/PHs you add in-game are session-only the first time; adding the same one again saves it to `data/user_known.txt`, which is loaded on every start (that file is per-player and gitignored).

---

## Cleanup (trash / sell / trade)

**Utility → Cleanup**

| Control | Purpose |
|--------|---------|
| Auto-Trash | Drop items on the Trash list on a timer |
| Drop Crystals | Optional: treat crystals/clusters as trash (default OFF) |
| Drop Trash | Drop the whole trash list now |
| Sell (queue) | Queue `NpcSell` list → open any shop |
| Trade | Ephemeral Moogle (crystals) or Shami (seals) |
| Trade Go / List / Clear | Combined trade queue (Oboro-style weapon + mats) |

Data files: `data/Trash.lua`, `data/NpcSell.lua`.

```text
//domo trash add|remove|list|drop "Item"
//domo sell add|remove|list|queue "Item"
//domo trade add "Weapon"
//domo trade all "Pluton"
//domo trade go
```

## NIN magic burst

Job tab **Element** wheel drives bursts:

- **Auto** — any element that can burst the skillchain (weakness first).
- **Fire / Ice / …** — only that ninjutsu family, and only when the SC window actually allows it. No spam after every WS.

Burst still waits for end-of-chain when a multi-step `ws_sc_chain` is configured.

## Notes

- **Do not edit `ui/assets/domologo.png` in releases** unless replacing the official logo asset.
- `data/` is runtime per character — keep it out of public git.
- Crafting is best-effort (`/lastsynth`); full recipe injection is still limited by the client.
- Limbus completion depends on unit-summary text patterns in the chat log.

