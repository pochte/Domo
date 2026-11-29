# Domo — Patch Notes

## Patch — Jobs, COR rolls, engage failsafe, docs (Nov 2026)

**Focus:** stop the “stare into space” hang, Job Settings, COR auto-rolls, UI polish, autosave, and docs people will actually read.

---

### Highlights

- **5s engage failsafe** — any job, any profile: if not engaged after 5 seconds on a committed target, walk into melee and `/attack`. Ignores broken NIN `ranged_pull` edits.
- **Pull → melee fallback** — ranged/spell pull times out; never soft-locks on isBusy. Ninjutsu casts use `/nin`.
- **Job Settings tab** — per-character prefs (element, enspell, barspells, COR rolls, NIN utsusemi/elements, BRD songs, SMN avatar). Auto-saved.
- **Click Job: XXX** — force-reloads main job profile after Moogle swaps Domo missed (`//domo reloadjob` too).
- **COR auto-rolls** — preferred Roll 1 / Roll 2 from Job Settings; lucky/11 stop, unlucky Double-Up, lucky−1 Snake Eye then Double-Up.
- **Food tab** — inventory scan, pick food, auto-eat; continue if empty.
- **UI** — five tabs (Controls / Trusts / Food / Job / Settings); scale via wheel, ±1%, or **drag bottom-right corner**; wider panel; Trusted labels fixed.
- **Docs** — `ReadMe.md` + **`cheatsheet.txt`** (lazy one-pager).

---

### Combat / engage

- `claim_id == nil` treated as unclaimed (no longer blocks or drops targets).
- Locked but not engaged → reselect + resend `/attack` (not silent success).
- Debug `/attack` safety gate softened: no silent drops on lock/`<t>` mismatch; reselect locked mob instead.
- Needed buffs: one attempt per interval, then skip; never stalls the rotation.
- Pull hard timeout aligned to ~5s; `Stop_Range` only uses pull distance while pull is active.

---

### Job Settings (per character)

| Job | Controls |
|-----|----------|
| BLM / SCH | Preferred nuke element (or Auto) — wired into free/burst family |
| RDM | Enspell |
| WHM | Elemental bar + status bar (`None` = skip) |
| COR | Roll 1, Roll 2, Light Shot toggle; rolls drive `needed_buffs` |
| NIN | Utsusemi on/off; multi-select elements |
| BRD | Up to 5 party songs (stored) |
| SMN | Preferred avatar (stored) |
| GEO | Info placeholders (Indi/Geo still profile-driven) |

In-game edits auto-save to that character’s `data/settings.xml` (`Domo_Save_Player_Settings`). Shared `Profiles/*.lua` are not overwritten.

---

### COR roll decisions

Lucky numbers from RollTracker data in `Logic/rolls.lua`.

| Result | Action |
|--------|--------|
| Lucky # or 11 | Stop |
| Unlucky # | Double-Up |
| Lucky − 1 | Snake Eye if ready, else Double-Up |
| ≥ 9 (not lucky) | Leave |
| Low | Double-Up |
| Bust (12) | Stop |

`COR_Roll_Tick` keeps preferred rolls up when the buff is missing.

---

### UI

- Tabs: **Controls · Trusts · Food · Job · Settings**
- Removed legacy **Show Settings** button
- **Add to Trusted** / **Remove Trusted** (was Allow/Disallow Target)
- Settings: Skin | Reload, Scale ±, Radius ±, Save
- Debug section kept (log on/off only; no “open folder” — Windower limitation)
- Corner drag resize + mouse wheel + scale buttons
- Job tab: click current job label to **Reload Job**

---

### Crafting (backlog only)

- Folder `Logic/Crafting/` with **`README.lua` blueprint** — no runtime code.
- Future: record one manual synth → repeat until mats run out. Not in this patch.

---

### Docs

- **ReadMe.md** — install, features, tabs, commands, party phrases, Job Settings, combat notes
- **cheatsheet.txt** — TL;DR + command list for people who won’t read the full ReadMe

---

### Suggested test checklist (this patch)

1. Load Domo → icon + panel; drag bottom-right corner to scale.  
2. Moogle job change → Job tab → click **Job: XXX** → profile matches new job.  
3. NIN / any job: stand on a mob 5s without engage → walks in and attacks.  
4. COR: set two rolls on Job tab → they roll; lucky stops, bad Double-Ups.  
5. BLM Job element ≠ Auto → nukes that family.  
6. Food tab: pick item, auto-eat on; empty bag continues.  
7. Toggle buffs/food/mode → survives `//lua r Domo` (autosave).  
8. Party Start → Leader line + followers assist.  

---

### Package notes

Prefer latest combined drops over stacking every intermediate zip:

| Zip / area | Role |
|------------|------|
| Engage failsafe + nin pull + job settings + jobs phase1 | Core logic + UI |
| `Domo-docs.zip` | ReadMe + cheatsheet only |

When packaging a full release, ship one full `Domo/` tree including `Logic/Crafting/README.lua`, updated `ReadMe.md`, and `cheatsheet.txt`.

---

## Prior notes (combat reliability / group / launcher)

**Build focus:** combat reliability, group coordination, UI polish, and cleanup after the stalled Claude merge.  
**Baseline:** Claude’s `Domo-current` working copy (TargetLogic split + CampLogic).

---

## Highlights

- **No more staring into space** — needed buffs, food, and pull abilities no longer freeze engage forever.
- **Start means Start** — one party command resets hold, buffs, regroup, and combat for the whole group.
- **Leader announces** — Leader mode Start says `I'm the Leader`; other Domo clients auto-follow (Semi-Auto left alone).
- **Launcher icon** — clickable Domo face opens/closes the panel (TrustSupport-style).
- **Session stats** — EXP, LP, EP, **CP**, and per-hour rates.

---

## Bug fixes

### Combat / engage
- Needed buffs (e.g. Haste Samba) on cooldown or unavailable no longer block engage indefinitely; one try then skip/reset.
- No food in inventory: continue without food instead of pausing.
- Pull ability on cooldown (Provoke, ninja spells, etc.): fall back to melee engage instead of waiting forever.
- Leader mode forces `semi_auto = false`, `autotarget = true`, and clears stale assist targeting so hunting works again.

### Party / crash
- Restored missing **`Roster()`** in `PartyCommands.lua` (fixed `attempt to call global 'roster' (a nil value)` on Party_Tick).
- Invite / rejoin paths hardened with safer sequencing so a join doesn’t leave pulls paused forever without a clear timeout path.

### UI
- Panel no longer **jumps/rescales** when switching tabs (height locked to tallest tab).
- Mode button label shortened (`Mode: Semi` / `Leader` / `Follow`) and font sized so text is not clipped.
- Mode cycle order: **Semi → Leader → Follow**; Follow is skipped when solo or you are the only real party member.
- Launcher icon asset resized so it no longer briefly fills the screen on first load.

---

## Party commands (simplified)

| Phrase / button | Behavior |
|-----------------|----------|
| **Start** | Clear hold · reset buff timers · followers walk to leader · re-anchor origin · resume combat |
| **Stop** | Stop Domo · report depleted items · print final session stats |
| **Hold** | Pause new pulls until the next Start |
| **Session Stats** (`tnl`) | EXP / LP / EP / **CP** + per-hour rates + ETA when known |
| **Go Home** | Warp out, stop, print stats |

Legacy phrases still work and all map to **Start**: `reset`, `rebuff`, `regroup`, `resume`.

UI party row is five actions only (no separate Reset / Rebuff / Regroup / Resume buttons).

---

## Group leadership

- Character in **Leader** mode who starts announces in party chat: **`I'm the Leader`**.
- Other Domo clients (except **Semi-Auto**) switch to Follower and `/assist` that player.
- Semi-Auto keeps doing Semi-Auto.

---

## Trusts

- Known-trust list is **only** trusts Domo has seen summoned while running (`data/known_trusts.txt`), not a full game catalogue.
- `//domo addtrust "Name"` adds a name manually.
- Leader who cannot cast a requested trust replies in party: **`Sorry, don't have <name>.`**
- Trust dismiss/summon controls live on the **Party Trusts** tab.

---

## Modes & camping

| Control | Options |
|---------|---------|
| **Mode** | Semi-Auto · Leader · Follower |
| **Camp** | Free Roam · Camp Mode |

Camp/Free cycle is on **Controls → THIS CHARACTER: modes** (uses `CampLogic.lua`).

---

## UI / launcher

- Always-on **domologo** icon: click = show/hide panel, drag = move (position saved in `data/ui_pos.txt`).
- Tabs: **Controls** · **Party Trusts** · **Settings**.
- Skins: FFXI / FFXIV.
- Quiet start: no long WS/nuke/mode spam in chat; party chat reserved for real commands.

---

## Session statistics

On `tnl`, Session Stats, Stop, or Go Home:

- Duration and kills/hr  
- EXP, limit points, exemplar points, **capacity points** — each with **/hr**  
- EXP to next level and approximate time at current rate (when known)

---

## Internal / structure (from Claude baseline, kept)

- TargetLogic split into modules under `Logic/Targeting/` with a thin loader.
- CampLogic, FollowerGate, WarpLogic integrated.
- Stop notification captures depleted tools/items and final EXP before stat reset (no duplicate spam).

---

## Docs

- **ReadMe.md** rewritten for current commands, UI, party flow, and file layout.

---

## Suggested test checklist

1. Load Domo → small Domo icon appears (not fullscreen); click toggles panel.  
2. Mode cycles Semi ↔ Leader when solo; Follow only with another real player.  
3. Leader + **Start** → party sees `I'm the Leader`; other Domo chars follow.  
4. Semi-Auto ignores that announce.  
5. Engage with a needed buff down / no food / pull on CD → still engages.  
6. **Hold** then **Start** → group resumes (followers regroup).  
7. **Session Stats** shows CP and /hr lines.  
8. No `Roster` nil error in console.  
9. Party Trusts list only previously seen trusts (or empty until first summon).  

---

## Package history (this branch of work)

| Zip | Contents |
|-----|----------|
| `Domo-full-noui.zip` | Non-UI feature/bugfix pass |
| `Domo-bugfix.zip` | Roster, trusts tab, mode cycle, chat quieting |
| `Domo-bugfix2.zip` | Seen-only trusts, party command slimdown, CP stats, leader targeting |
| `Domo-bugfix3.zip` | Leader announce, Camp cycle, launcher icon |
| `ReadMe.md` / `PATCH_NOTES.md` | Docs only |

Replace `addons/Domo` with the latest full zip you are testing, or drop individual files on top of a known-good install.
