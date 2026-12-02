# Domo — Patch Notes

## Current wave (Jobs UI, party quiet, camp/Limbus, layout)

### Jobs tab

- Collapsible **full-width** job headers (`[-] / [+]`). Expand one job at a time — no flat grid dump.
- **Display All** lists every job header; each still opens/closes on its own.
- Job list order matches the **FFXI job levels page**:  
  WAR → MNK → WHM → BLM → RDM → THF → PLD → DRK → BST → BRD → RNG → SAM → NIN → DRG → SMN → BLU → COR → PUP → DNC → SCH → GEO → RUN.
- **Reload Job** re-reads main job after Moogle swaps.
- Toggles **save silently** (no chat spam on every click).

### Job options

| Job | Change |
|-----|--------|
| RDM | Enspell + independent **Nuke Element** |
| SCH | Element; ML solo SC preference; storms for BLM/RDM/GEO party or Aurorastorm for WHM |
| SMN | **Mewling** forces **Cait Sith** + Mewling Lullaby loop (Ward recast aware) |
| WHM | Status bar list fixed to status-only names (Amnesra, Vira, Paralyzra, …) |
| NIN | Single **Element** cycle (like mages), not six multi-toggles |
| GEO | Indi / Entrust / Geo selectors |
| BRD | 4/5 song slots, Honor March, Aria toggles |
| RUN | Rune wheel; **Temper** + **Foil** in profile needed buffs |
| THF | TH Mode toggle |

### Party chat

- Allowlist + **queue** (~1.6s): only command phrases reach `/p`.
- No Domo/bot branding; no multi-line “command error” spam.
- Leader claim: `I'm the Leader` only.

### Camp / Limbus / puller

- Puller assign by target or job priority (COR/RNG → BRD → PLD/RUN/WAR).
- Puller may hunt to **30 yalms**; pull priority `/ra` → spell → JA → melee.
- Non-pullers skip opening new pulls when a puller is set.
- Limbus: unit-summary scan → `hold` + `Next floor! <call16>`.

### UI / quality

- Start/Stop **one toggle** (Running green / Stopped grey).
- Mage Engage visible only on mage jobs.
- Mute via **`/mutebgm` + `/mutese`**.
- Scale: corner drag (TrustSupport-style); scale bar removed.
- Default radius **20**.
- Session stats: CP + Master Level ETA when applicable.

### Layout / code org

- `skills.lua` → **`Logic/Combat/skills.lua`**.
- `TargetLogic.lua` → **`Logic/Targeting/TargetLogic.lua`**.
- Party helpers under **`Logic/Party/`**; job logic under **`Logic/Jobs/`**.
- Light **Craft** record / start (`/lastsynth`).

### Docs

- This file + **ReadMe.md** refreshed for the current tree and behavior.

---

## Earlier highlights (still in effect)

- Engage failsafe ~5s → walk up and melee.
- Needed buffs: try once per interval, never soft-lock the rotation.
- Food: continue if empty; strict food category (not every consumable).
- COR lucky/unlucky/Snake Eye roll policy.
- Leader sticky mode (no silent flip to follower after fights / claim steals).
- NIN end-of-chain magic burst hold.
- Warp bag scan skips safe/storage/locker; BLM party warp coordination.
- Trust tab works solo (leader detection when `party1_leader == 0`).

---

## Suggested test checklist

1. Load Domo → Job tab: headers in FFXI order; expand THF only; Display All still one-open-at-a-time.  
2. RDM: change Enspell and Nuke Element independently — no chat spam.  
3. Start as Leader → single `I'm the Leader` in party; no triple `/p` errors.  
4. Camp + assign puller → only puller opens pulls.  
5. Mute button toggles BGM+SE.  
6. `//domo tnl` after a few kills → rates + CP/ML line if applicable.  
7. `//lua r Domo` after Job toggles → settings stick.

