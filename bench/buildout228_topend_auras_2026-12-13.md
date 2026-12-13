# v2.2.8 BUILD lane: top-end aura/stance fixes (2026-12-13)

Lane: topend-auras (sole writer for its files). Spec:
`bench/audit228_debuffs_topend_2026-12-13.md` §10 P1 items 1–4 + P2 item 7
(Cutthroat, Expose Prey). Baseline HEAD `6905c3e` (65/0 orchestrator).
Every cite re-verified in-tree before editing; DB2 claims below are this
lane's own fetches: `https://wago.tools/db2/<Table>/csv?build=1.60.1.71091`
(SpellName, SpellEffect, SpellMisc, SpellDuration, SkillLineAbility),
2026-12-13, quoted verbatim. No full `run.sh` run (orchestrator-owned);
no git ops by this lane.

## Files changed (9, all in write scope)

| File | Change |
|---|---|
| `stance_icon.lua` | Water Shield family-split (item 1) |
| `aura_icons.lua` | Lacerate union, Cutthroat buff, Expose Prey re-tier (items 2, 5, 6) |
| `classes/hunter.lua` | Serpent Forever ranks in id table only (item 3) |
| `classes/shaman.lua` | `stormstrike_debuff_active` producer only (item 4) |
| `tests/aura_icons_state.lua` | EXPECTED sets/counts + named pins (items 2, 5, 6) |
| `tests/stance_icon_state.lua` | `build({family})` opt + Forever-bucket pins (item 1) |
| `tests/hunter_state.lua` | rank pins + Forever-only guide-boolean pin (item 3) |
| `tests/shaman_state.lua` | "SS producer" tri-state pins (item 4) |
| `tests/forever_guide_state.lua` | explicit-false CL-leg pin (item 4) |

`forever_guide.lua` needed **no edit**: its bridge is read-through (a
caller-set key wins, `forever_guide.lua` bridge_view `__index`), so the
gather's `inputs.stormstrike_debuff_active` flows straight to the consumer
at `:1901`. Consumer-side pins for that leg already existed
(`forever_guide_state.lua` true→CL / absent→FN); this lane added the
explicit-`false` pin and the producer pins.

## Per-item evidence

### 1. Stance Water Shield — LANDED (audit §3B, §10.1)
- Bench cite: `stance_icon.lua:163` 52127 absent from DB2 SpellName
  1.60.1.71091; `408510,"Water Shield"` exists, DurIdx6=600000 ms.
- My verification: SpellName fetch — `408510,"Water Shield"` present,
  **no row for 52127** (re-confirmed). SpellEffect 408510: idx0 Effect6
  Aura42 Target1 TriggerSpell=408511; idx1 Effect6 Aura4 Target1.
  SpellMisc DurIdx6 → SpellDuration 600000 ms. SkillLineAbility
  49567 → Spell 408510.
- Fix (`stance_icon.lua`): the `[52127]` entry left the literal; after
  `S.CLASS_STANCES`, a family split assigns `[408510]` when
  `st.family == "FOREVER"`, else `[52127]` (classic bucket unchanged,
  unset family = classic). Load-order basis verified: compat.lua sets
  `st.family` at load (`compat.lua:118`), TOC line 26 precedes
  stance_icon.lua line 64. The guide already probes 408510
  (`classes/shaman.lua:3797`, FG.SPELLS.WATER_SHIELD `forever_guide.lua:237`),
  so stance and guide now agree.
- Pins: classic sandbox keeps 52127-only; FOREVER sandbox (new
  `build({family="FOREVER"})` opt) carries 408510-only and resolves a
  408510 aura row to `water_shield`.
- Not taken: audit's optional trigger 408511 (SpellEffect idx0
  TriggerSpell) — not in this lane's brief; residual below.

### 2. Druid Lacerate — LANDED (audit §4A, §10.2)
- Bench cite: row `aura_icons.lua:396` = {1328617,1328616,414644,1235826,1235827};
  FG table (`forever_guide.lua:212`) additionally carries 1299332.
- My verification (SkillLineAbility + SpellEffect, 1.60.1.71091): the five
  row ids form ONE Supercedes chain in SkillLine 134 —
  1328617 (SLA 59883) → 1328616 (59884, Supercedes 1328617) → 414644
  (49504) → 1235826 (52903) → 1235827 (52904) — each Effect6 Aura3
  Target6 + Effect3 direct damage. **1299332 is a different spell**: SLA
  58655 SkillLine 51, single Effect6 Aura3 Target6 effect (no direct-damage
  effect), SpellMisc DurIdx86 = 21000 ms (vs chain DurIdx8 = 15000 ms).
  All six named `"Lacerate"`. So: the row set = the rank chain; FG adds a
  separate bleed-only Forever Lacerate spell.
- Fix (`aura_icons.lua:396`): union — `1299332` appended to the chain line;
  comment states the SkillLine split truthfully (chain 134/15 s + bleed-only
  51/21 s, mirrors guide LACERATE ids).
- Druid §10 sweep (rest of audit step 2): P2 #10 Energized 1270842 is
  [S-after-probe] (applied-aura id unverified — sim name-only); P3 #14
  (LoP face, Demo Roar 1310515, shield charge-count) all [M-after-probe].
  None built — each needs an in-client probe per the audit; residuals below.

### 3. Hunter serpent Forever ranks — LANDED (audit §6A, §10.3)
- Bench cite: class table `{13554,25295,49001,1978}` (`classes/hunter.lua:581`)
  missing Forever ranks; row already carries them (`aura_icons.lua:419`).
- My verification: SpellName 425728–425737 — every id named
  `"Serpent Sting"` **except 425731, which has no SpellName row**.
- Fix (`classes/hunter.lua` serpent table + comment): added the nine
  DB2-named ranks 425728, 425729, 425730, 425732–425737. **Deviation from
  the brief's literal "425728–425737"**: 425731 excluded (no DB2 row; the
  aura row excludes it too). Name-first predicate semantics untouched —
  only the id set grew, so the localized-client id leg now covers
  Forever-only stings.
- Pins: per-rank listed ×9, 425731 nil, count 13; guide boolean pin — a
  sandbox sting carrying ONLY id 425736 under a non-English name reads
  `serpent_active == true`.

### 4. Shaman stormstrike producer — LANDED (audit §3A, §10.4)
- Bench cite: consumer `forever_guide.lua:1901`
  (`inputs.stormstrike_debuff_active == true`), grep = consumer only;
  class scan stamps the debuff (`classes/shaman.lua:1959-1963`, ids
  `:457-460`) but nothing published it.
- Trace (this lane): `scan_target_debuffs(want_stormstrike)` walks
  `api.UnitAura("target", i, "HARMFUL")` matching WEAVE_STORMSTRIKE_DEBUFF_IDS
  {17364, 32175} + name fallback, player-source only; stamps flow through
  `refresh_target_debuffs` (0.05 s throttle) which only scanned SS when
  `show_shaman_stormstrike_bar == true`. FG evaluate runs from the shaman
  gather on FOREVER (`classes/shaman.lua:3924`).
- Fix (`classes/shaman.lua`, producer surface only):
  - `refresh_target_debuffs`: `want_ss` now also arms when
    `nextaction_enabled == true` (mirrors the Flame-Shock `want_fs` gate —
    the guide gathers only then). Each executed scan stamps tri-state
    `self.weave_storm_active`: found (duration/expiration read) ⇒ `true`;
    miss + secret-may-be-secret (spell-specific probe, list fallback —
    same shape as the H4 Flame Shock block) ⇒ `nil`; miss + readable ⇒
    `false`. Scans nobody wants clear it to `nil`.
  - `gather_guide_inputs`: publishes
    `inputs.stormstrike_debuff_active = self.weave_storm_active` beside the
    stormstrike cooldown read. Nil until first scan / under restriction —
    consumer tests `== true`, so unknown can never fire the CL leg.
  - Reset block nils `weave_storm_active` beside the storm stamps.
- Pins (`shaman_state` "SS producer" block, driven through the real
  `on_bar_update` scan → gather): present ⇒ `true`; readable empty scan ⇒
  `false`; secret-regime miss ⇒ `nil`. Plus FG explicit-false pin.

### 5. Rogue Cutthroat — LANDED, 462708 excluded (audit §5B, §10.7)
- Bench cite: consumer/gather exist (`classes/rogue.lua:1298`
  `utility_aura_present("player","HELPFUL",462707)`); row absent.
- My verification: SpellName `462707,"Cutthroat"` + `462708,"Cutthroat"`.
  SpellEffect — 462707: Effect6 **Aura275** Target1, SpellMisc DurIdx1 =
  10000 ms. 462708: Effect6 **Aura4** Target1, DurIdx0 (no duration).
  SkillLineAbility: **no rows for either** (both triggered, neither learned).
  Different aura types + no rank-chain evidence ⇒ 462708 is NOT a second
  rank of the timed buff (and being indefinite it could never paint on the
  capped buff row anyway).
- Fix: `462707` added to ROGUE BUFFS (`aura_icons.lua`); `462708` excluded
  with the reason in the row comment and pinned absent.

### 6. Hunter Expose Prey tier — LANDED (moved DEBUFFS → BUFFS; audit §6B, §10.7)
- Bench cite: 1310726 in DEBUFFS (`aura_icons.lua:441`); SpellEffect shows
  self-target ⇒ BUFFS.
- My verification (own curl, SpellEffect 1.60.1.71091):
  - `1310532,"Expose Prey"` — Effect6 **Aura42 Target1** (self),
    TriggerSpell=1310726; DurIdx0 (instant trigger carrier).
  - `1310726,"Expose Prey"` — Effect6 **Aura4 Target1** (self);
    DurIdx1 = 10000 ms (the timed buff).
  Both self-target ⇒ neither can ever appear as a target `HARMFUL|PLAYER`
  aura. **Deviation from audit §10.7's "keep debuff entry until paint
  probe"**: removed from DEBUFFS outright — a self-only aura on the target
  row is dead weight, and SpellEffect Target1 is conclusive offline. The
  old pin "v2.2.5 hunter debuff includes Expose Prey 1310726" was re-cut
  to assert buffs-present / debuffs-absent for both ids.
- Fix: `1310532, 1310726` added to HUNTER BUFFS with a truthful comment;
  `1310726` removed from the DEBUFFS lump line (comment updated).

## Tests

Focused suites (in-tree, pristine): aura_icons_state 1169/0 ·
stance_icon_state 283 PASS · hunter_state 2284 PASS · shaman_state
1108 PASS · forever_guide_state 1985 PASS · druid_state 1828 PASS.
luacheck on the 9 touched files: **0 warnings / 0 errors**.

Mutation proofs (isolated copy at `/tmp/opencode/mut`, one defect at a
time, suite re-run, file restored from pristine tree):

| # | Mutation | Suite | Result |
|---|---|---|---|
| M1 | Water Shield: Forever branch 408510→52127 (family swap reverted) | stance_icon_state | exit 1 — FAIL Forever bucket carries 408510 / drops 52127 (2 fails) |
| M2 | Serpent: 425736 removed from class table | hunter_state | exit 1 — FAIL rank listed / count 13 / Forever-only guide boolean (3 fails) |
| M3 | Stormstrike: gather publish line removed (producer removed) | shaman_state | exit 1 — FAIL SS producer true + false pins (leg unreachable) |
| M4 | Expose Prey: 1310726 reverted to DEBUFFS-only | aura_icons_state | exit 1 — FAIL counts + exact sets (tier) |
| M5 | Lacerate: 1299332 removed | aura_icons_state | exit 1 — FAIL druid count/set + named pin |
| M6 | Cutthroat: 462707 removed | aura_icons_state | exit 1 — FAIL rogue count/set + named pin |

After restore, the copy re-ran all five mutated suites green (exit 0).
No vacuous pins: every new assertion above appears in a FAIL line.

## Deviations summary
1. Serpent 425731 excluded (no DB2 SpellName row) vs brief's literal range.
2. Expose Prey removed from DEBUFFS now (not kept until paint probe) —
   SpellEffect Target1 self-target is conclusive; brief said "move".
3. `forever_guide.lua` untouched — read-through bridge makes the gather
   publish sufficient; consumer was already correct (and already pinned).
4. FG consumer writes scope was available but unnecessary; no other
   shaman change made (scan-stamp + gather publish + reset nil only).

## Residuals (not built here; unchanged from audit)
- 408511 Water Shield trigger id (audit §10.1 "optionally") — stance
  identity match not added; add only if a Forever paint probe shows the
  triggered aura id differs from 408510 in practice.
- Druid Energized 1270842 (§10.10, after-probe), LoP face + Demo Roar
  1310515 + shield charge-count paint (§10.14, after-probe) — in-client
  probes required; no row adds made on guesswork.
- Rogue Riposte 14251 → row (§10.12 P3) and warrior Thunderfury 27648 —
  P3, out of this lane's item list.
- All six items' client paint remains sea-trial (audit UNVERIFIED #2):
  offline evidence is DB2 name/duration/target + sandbox resolution only.
