# Domo

A Windower addon for automating FFXI farming while you're away from the keyboard.

**Domo arigato, Mr. Roboto.**

Domo hunts mobs, fights, manages job abilities and spells, maintains buffs, heals the party, and handles Trust recovery. Multiple characters can coordinate through party chat. A clickable Domo face icon opens and closes the UI.

See **`cheatsheet.txt`** for a one-page command list and TL;DR.

---

## Features

- **Play modes:** Leader (auto-hunt), Follower (assist someone), Semi-Auto (you engage; Domo fights after that).
- **Camp / Free Roam:** Stay near a camp origin, or roam within radius.
- **Combat and targeting:** Origin-based hunting, ranged/spell pull with melee failsafe (5s), needed-buff gates that never stall forever.
- **Weaponskills:** Full chain, opener-only, or party skillchain continuation.
- **Magic:** Bursts, free nuking (BLM/SCH/GEO), weather support, Job Settings element preference.
- **Job profiles:** Per-job buffs, debuffs, cures, abilities, food, weaponskills, and magic (`Profiles/`).
- **Job Settings tab:** Per-character prefs (element, enspell, barspells, COR rolls, NIN utsusemi, BRD songs, SMN avatar, …). Click **Job: XXX** to force-reload the profile after a Moogle job change.
- **COR rolls:** Preferred rolls from Job Settings; lucky → stop, unlucky → Double-Up, lucky−1 → Snake Eye then Double-Up.
- **Healing:** Automatic curing, emergency cures, mage resting, party debuff cleansing.
- **Trust management:** Tracks Trusts *seen while Domo is running*, resummons fallen ones; leader summon/dismiss via party chat.
- **Party coordination:** Start / Stop / Hold / Go Home / Stats; Leader announces `I'm the Leader` on Start so followers assist.
- **Session stats:** Kills, EXP, limit / exemplar / capacity points and per-hour rates (`tnl`).
- **Food tab:** Scan inventory, pick a food, auto-eat; starve-continue if empty.
- **UI:** Tabs Controls / Trusts / Food / Job / Settings; launcher icon; scale via wheel, ±1%, or drag bottom-right corner.

**Backlog (not implemented yet):** full crafting automation — see `Logic/Crafting/README.lua`.

---

## Installation

1. Open your Windower `addons` folder.
2. Create or replace a folder named `Domo`.
3. Copy the addon files in, preserving structure.

```text
Domo/
├── Domo.lua
├── settings.lua
├── skills.lua
├── ReadMe.md
├── cheatsheet.txt
├── Profiles/              (WAR, WHM, BLM, NIN, COR, …)
├── Logic/
│   ├── Targeting/         (engage, combat, failsafe)
│   ├── JobSettings.lua
│   ├── FoodLogic.lua
│   ├── rolls.lua          (COR lucky numbers + decisions)
│   ├── Crafting/          (blueprint only — future)
│   ├── PartyCommands.lua
│   ├── TrustLogic.lua
│   └── …
├── ui/
│   ├── UI.lua
│   └── assets/            (domologo.png, skins, …)
├── debug/
│   └── Debug.lua
└── data/                  (runtime; keep private)
    ├── settings.xml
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
| **Mouse wheel** over panel | Scale ±5% |
| **Drag bottom-right corner** | Scale (TrustSupport-style) |
| Settings **UI Scale ±1%** | Fine scale |
| Drag the panel body | Move panel |

```text
//domo ui
//domo ui show | hide | reset
//domo ui skin ffxi|ffxiv
```

### Tabs

1. **Controls** — Start / Stop / Hold / Stats / Go Home, toggles, modes, targeting.
2. **Trusts** — Party trust dismiss/summon (names Domo has actually seen).
3. **Food** — Inventory food pick + auto-eat on/off.
4. **Job** — Job-specific settings; click **Job: XXX** to reload profile after Moogle swaps.
5. **Settings** — Skin, scale, radius, save, reload, trusted players, join phrase, debug.

In-game edits **auto-save** to that character’s `data/settings.xml` (player defaults). Shared `Profiles/*.lua` files are not rewritten.

---

## Play modes

| Mode | Behavior |
|------|----------|
| **Leader** | Autotarget and engage. On Start: `/p I'm the Leader` so other Domo clients follow. |
| **Follower** | Assist named player / party leader. Idle until the leader has started. |
| **Semi-Auto** | You pick targets and engage; Domo only runs combat after you are engaged. |

```text
//domo leader
//domo follower [name|<t>]
//domo semiauto
```

---

## Commands

All commands: `//domo …`

### Core

| Command | Description |
|---------|-------------|
| `start` / `stop` | Start or stop (Start = group-style reset + combat) |
| `reload` | Reload addon (restarts if it was running) |
| `reloadjob` | Force re-read main job + load profile |
| `save` | Save this character’s settings |
| `show` | Print settings/modes to chat |
| `debug on\|off` | Debug log |

### Modes & targeting

| Command | Description |
|---------|-------------|
| `leader` / `follower` / `semiauto` | Play mode |
| `autotarget on\|off` | Auto hunting (Leader) |
| `target "Name"` / `fight` | Lock monster name / current target |
| `range <yalms>` | Hunting radius |
| `camp` / `location free` | Camp origin / free roam |
| `stuck` | Emergency regroup |

### Support

| Command | Description |
|---------|-------------|
| `buffs` / `cure` / `rest` `on\|off` | Support toggles |
| `food on\|off\|list\|clear\|"Item"` | Food control |
| `burstmode` / `freenuke` | Nuke mode |
| `chainmode` / `openmode` / `partychain` | WS / SC mode |
| `retrust` | Refresh Trust snapshot |
| `addtrust "Name"` | Add known Trust name |

### Party / social

| Command | Description |
|---------|-------------|
| `join <name>` / `join cancel` | Join flow |
| `inv <name>` | Trust + invite |
| `sync <name>` / `sync off` | Level sync |
| `trust add\|remove\|list\|clear` | Trusted for party chat |
| `phrase` / `setphrase …` | Tell-join phrase |
| `party <phrase>` | Run a party phrase locally |
| `tnl` | Session stats |
| `ui …` | Panel |

---

## Party chat phrases

Whole party line. Trusted senders only (empty list = everyone).

| Phrase | Action |
|--------|--------|
| `start` | Clear hold, reset buffs, followers regroup, resume |
| `stop` | Stop; print depletes + final stats |
| `hold` | Pause new pulls until `start` |
| `tnl` | Session statistics |
| `go home` | Warp, stop, stats |
| `trust dismiss <name>` | Leader dismisses Trust |
| `trust summon <name>` | Leader summons if known |

Legacy `reset` / `rebuff` / `regroup` / `resume` map to **start**.

Default tell-join phrase: `chicken nuggets` (`//domo setphrase …`).

---

## Job Settings (summary)

Saved **per character**. Open the **Job** tab while on that job.

| Job | Controls |
|-----|----------|
| BLM / SCH | Preferred nuke element (or Auto) |
| RDM | Enspell |
| WHM | Elemental bar + status bar (`None` = skip) |
| COR | Roll 1, Roll 2, Light Shot toggle |
| NIN | Utsusemi on/off, multi element select |
| BRD | Up to 5 party songs |
| SMN | Preferred avatar |
| GEO | Info (auto Indi/Geo flow still profile-driven) |

---

## Combat notes

- Missing needed buffs / food / pull ability: **one try, then continue** — never stare forever.
- **5s engage failsafe:** if not engaged on a committed target, walk in and `/attack`.
- Pull logic falls through to **melee** after timeout (NIN without ranged weapon).
- Ninjutsu uses `/nin` (not `/ma`).

---

## Privacy

Files under `data/` are character-specific. Do not commit them to shared repos.
