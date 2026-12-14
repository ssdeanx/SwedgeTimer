# SwedgeTimer v2.2.8 — center-screen proc-alert group BUILD lane (2026-12-13)

BUILD lane for the operator rulings in `bench/audit228_procs_2026-12-13.md`
§0B (center-screen surface), §0C (two entry classes/zones), §9 items 1–5 + 8
(sound), plus the two Mend steers (urgent ≤20% tier; three icon states).
Sole writer for the owned files; orchestrator is validation owner (diff +
focused re-runs + full harness + checkpoint commit happen outside this lane).
No git operations were performed by this lane.

## Module shape (`alert_group.lua`, NEW; TOC after `stance_icon.lua`)

- **Frame:** `CreateFrame("Frame", …, UIParent)`, CENTER-anchored to UIParent at
  the profile offset `proc_alerts_x/y` (shared `class_defaults`, shipped
  `0 / +200` — the audit §0B.1 above-character band), `SetClampedToScreen(true)`,
  strata `"MEDIUM"` set **once at init** (never re-set in `place()`).
  The group frame itself stays shown (a hidden parent would hide children);
  the three pre-created rows carry visibility and start hidden.
- **Rows (static anchors, SetPoint once at build):** Zone T top
  (`BOTTOMLEFT` +2 steps), Zone P top (+1 step), Zone P bottom (0). Row =
  dark bg texture, 36 px icon texture (swap only, churn-guarded), name
  FontString in the active class colour (compat `get_class_color_table`,
  cached per class), live-value FontString, and a window `StatusBar`
  (transient rows only; persistent rows hide it).
- **Driver:** separate never-hidden driver frame (stance pattern), 0.1 s
  `OnUpdate` poll accumulates elapsed; `PLAYER_ENTERING_WORLD` re-places.
  Every tick runs through `AG.guarded_update` (shared `st.guard` when
  present, direct `pcall` fallback).
- **Producer contract (the module's only class read):**
  `ST[ST.active_class].get_alert_state(ST, now)` →
  `{ transient = entry|nil, persistent = {entry,…}|nil }`, entry =
  `{ key, label, text?, spell_id?, icon?, until_at?, duration?, held? }`.
  The module contains **no `ST.<CLASS>` literal** (grep-verified; wiring_check
  §10 stays green). A `player_class` fallback exists but is inert-safe: a
  non-activated module publishes no `get_alert_state`. No producer / no clock
  / throwing producer ⇒ rows hidden, tick is a quiet no-op (classic-family
  inert pin).
- **Design mode:** `DM.register_element` descriptor `key="proc_alerts"`
  (guarded; paladin shape) with `save`/`reset` writing `proc_alerts_x/y`
  through `place()`. `place()` returns early under `InCombatLockdown`
  (stance `place()` precedent) — a combat-time drag defers its anchor write.
- **Init:** `main.lua` post_init, beside stance/power inits, one guarded call
  `st.alert_group.init(self)` (power_bar seam shape). Creation under lockdown
  skips the initial anchor (rows hidden) and the driver places it out of
  combat.
- **Combat discipline:** in combat the tick writes only Show/Hide, texture,
  text, StatusBar value, and door-mediated alpha. Anchor/strata/size/parent
  never change in combat.

## Zone/contention semantics as built (§0C.2 fidelity)

- **Zone T (transient, 1 slot):** latest-wins within the class. A new key
  replaces contents in place and re-pulses; the older alert is never queued
  (pin: after the winner ends the row hides and the older label does not
  resurface). Exit is instant Hide on consume/expiry — including a producer
  stamp that merely *passes* (`until_at <= now` retires the entry in
  `AG.normalize_entry`, even if the producer keeps publishing one tick).
- **Zone P (persistent, 2 rows):** fixed order mend-above-enchant regardless
  of producer list order (stable rank sort; other keys keep producer order
  behind both). Combined enchant row = one row, text carries MH/OH
  (`"NO POISON: MH + OH"` / `"NO IMBUE: MH + OH"` shapes).
- **Overflow:** max 3 visible (1 T + 2 P by construction). A third persistent
  collapses lowest-first (extras beyond mend/enchant, then enchant); Zone T
  is never overflowed (pin: transient+mend+enchant+extra ⇒ extra collapsed,
  enchant kept).
- **Entry edges:** a key appearing/changing on a row fires ONE `pulse`
  animation through the `ST:animate_frame` door (0.25 s, alpha preset; the
  door owns the `animate_ui` reduced-motion gate and Stop-on-finish restore)
  and ONE sound (below). Same-key ticks repaint value only (bar/text churn
  guards), so a held persistent is steady and never re-pulses/re-sounds.
- **Persistent exit:** resolve edge starts the door `fadeOut` (0.2 s) whose
  `onFinished` hides; a rejected fade (door false — reduced motion / no
  LibAnimate) falls back to instant Hide. A re-entry mid-fade stops the
  animation (`animate_frame_stop`) before repainting, so a stale onFinished
  can never hide a live row.
- **Sound (§9 item 8):** edge-only, paladin `play_twist_sound` guard shape
  copied (rawget `sound_channel`, type gates, `pcall(PlaySoundFile, …)`),
  fixed shipped asset `Media\Sounds\pop.ogg`. Default OFF:
  `proc_alert_sound_enabled = false` ships in `class_defaults`, and the gate
  is `rawget(db, …) == true` — nil (pre-preset profile) never sounds.
  Master toggle `proc_alerts_enabled = true` ships on; only `== false`
  hides the group (nil-safe like stance/power).

## Per-client wiring (producer cite → alert entry)

| Client | Producer (cite) | Entry |
|---|---|---|
| Warrior Overpower | `ST.WARRIOR.get_alert_state` reads `warrior_overpower_proc_until` via `get_overpower_remaining` (classes/warrior.lua, stamp set at CLEU dodge/`SPELL_MISSED` + Forever Bloodthrill arm) | Zone T `overpower`, `until_at` = stamp, `duration` = `WARRIOR_OVERPOWER_PROC_WINDOW` (5.0), spell 7384. Bar flash kept as secondary (§0B.3); guide/HUD untouched. |
| Rogue Riposte | gather `riposte_usable` (known + `IsSpellUsable` + CD-nil) → `ST.ROGUE.update_riposte_alert` edge latch stamps `now+5` (Defensive State 5302 DB2 DurIdx28 = 5000 ms; the 6 s cast dur is the target disarm) | Zone T `riposte`, countdown from the edge stamp; usable-drop (cast/lapse) clears. Guide `RIPOSTE` hold + HUD glow retained. |
| Hunter Counterattack | NEW probe in `gather_guide_inputs`: `pcall(api.IsSpellUsable, "Counterattack")` (Mongoose bridge shape, forever_guide.lua:2236-2243) → `inputs.counterattack_usable` + `self.counterattack_usable` | Zone T `counterattack`, **held** (no invented duration; clears on usable-drop/cast — §10 probe 1 owns window seconds). HUD glow key arm in `get_hud_state` (`slot.key == "counterattack"`). |
| Hunter pet (Zone P mend row) | reads hunter_ui published `ui.pet_low_state/pet_low_pct/mend_texture` (producer untouched); badge gate re-checked in the producer | Three states below. |
| Rogue poison | `rogue_poison_mh/oh_missing` tri-state fields published by `update_rogue_visuals` (enchant lane; definite-absent-on-equipped only, unknown ⇒ false/nil) behind `show_rogue_poison_cue == true` | Zone P `enchant`, text `NO POISON: MH [+ OH]`; cue off ⇒ fields false ⇒ silent (opt-in never widened). |
| Shaman imbue | `weave_imbue_mh/oh_missing` from `scan_weave_auras` (enchant lane: OH expectation = OH weapon equipped via `GetInventoryItemID(17)`; unknown ⇒ false) published by `on_aura_change` | Zone P `enchant`, text `NO IMBUE: MH [+ OH]` (presence cannot name the imbue — text claims hands only). |
| Shaman Maelstrom (retained) | `refresh_weave_mw_stacks` 4→5 latch `weave_mw5_edge` (readable regime only; spend disarms) | NOT center group (§0B.2): one `pulse` on the weave marker face at paint-consume, via the animate door. |
| Druid Clearcasting (retained) | preset flip only: `show_druid_omen_glow = true` in `ST.DRUID.defaults` (halo + dashboard toggle already existed; gate `== true`) | Column halo now ships lit; row/CTH/guide unchanged. |

Dashboard toggles added beside the related sections for the four producer
classes (warrior by the Overpower flash, rogue by the poison cue, hunter by
Pet Low Warning, shaman by the Rockbiter/imbue badge): `proc_alerts_enabled`
+ `proc_alert_sound_enabled` rows each.

### Mend three-state table (steers 1+2) with DB2 evidence

DB2 = wago wowf **1.60.1.71091** `SpellName` CSV (shell curl this lane):
`883,"Call Pet"`, `23498,"Call Pet"`, `27639,"Call Pet"`;
`982,"Revive Pet"`, `23499,"Revive Pet"`, `439956,"Revive Pet"`;
Mend ladder `136/3111/3661/3662/13542/13543/13544,"Mend Pet"` (hunter_ui's
ladder; alert entry uses spell 3662 + the published `ui.mend_texture`).

| Published state | Entry | Condition | Lone Wolf |
|---|---|---|---|
| `low` (pct ≤ slider) | MEND PET + `NN%` (3662 / mend_texture) | `pct ≤ 0.20` urgent tier; nil/NaN pct ⇒ hidden. Boundary 0.20 shows (producer ≤ semantics), 0.21 hides. | n/a (pet present ⇒ cannot be lone-wolf) |
| `no_pet` | SUMMON PET (883) | state `== "no_pet"` | shown **only** on affirmative `not_known`; known ⇒ suppressed, unknown ⇒ hidden |
| `dead` | REVIVE PET (982) | state `== "dead"` | identical suppression |

**Two-tier rationale:** the peripheral hunter_ui badge keeps its slider
threshold (default 50%) as the early heads-up — badge semantics unchanged.
The center alert is the URGENT tier at a fixed `ALERT_PET_URGENT_PCT = 0.20`
constant in `classes/hunter.lua` (not derived from the slider; no threshold
forking). All three states follow `hunter_pet_low_badge_enabled == false`
hides (producer publishes `"off"`; the alert producer re-checks the same
gate so one toggle governs both surfaces). The three states are mutually
exclusive by producer state — exactly one Zone P hunter entry ever
(pinned).

**Lone Wolf detection:** DB2 SpellName rows (same fetch): `1310684,"Lone Wolf"`
(Aura4 passive — Forever talent), `415370,"Lone Wolf"` (Aura79+4 — SoD rune
passive behind `410122,"Engrave Chest - Lone Wolf"`, SkillLineAbility-listed),
`409979` / `415372` (further Lone Wolf passives). No Talent-table row exists
for Lone Wolf on wowf. Verdict = compat `api.is_spell_known_state` per id:
any `known` ⇒ suppress; unanimous `not_known` ⇒ affirmative not-known;
anything else ⇒ unknown ⇒ hidden (fail-closed). Latched on the module table
(rank-resolver shape); unknown retries on a 5 s backoff. UNVERIFIED
in-client: whether `C_SpellBook.IsSpellKnown` answers for the Forever talent
passive 1310684 — carried as a §10-style residual probe (see below).

## Test evidence (focused only; no full run.sh this lane)

New suite `tests/alert_group_state.lua` (71 checks): init/strata/DM, zone
stacking + mend>enchant order, window-bar countdown from the stamp,
latest-wins + no-queue-residue, pulse/sound latch counts, sound-off-by-
default (false AND nil), expiry-instant-hide, held lifecycle, unresolvable
icon text-only, persistent fadeOut→Hide + door-false fallback, max-3
overflow collapse, master toggle nil-safe, combat-lockdown no-anchor-write
+ deferred place, inert no-producer / throwing-producer / no-clock faces,
driver 0.1 s throttle.

Home-suite pins added: warrior (`get_alert_state` stamp→entry, elapsed ⇒
nil, read-only stamp), rogue (riposte latch edge/steady/drop/re-edge,
poison text composition incl. unknown-silent, gather-wiring source pin),
hunter (Counterattack probe→input+producer+alert+HUD glow, usable-drop
clearing; mend boundary 0.20/0.21, nil pct, healthy; summon
known/not-known/unknown tri-state; revive + suppression; master gate;
one-entry mutual exclusion), shaman (MW latch arm/hold/disarm/re-arm;
imbue text composition), druid (preset ships `show_druid_omen_glow = true`
in the DRUID defaults block).

Focused runs on the landed tree: alert_group_state PASS (71);
warrior_state PASS (2227); rogue_state PASS (1162 checks, 0 failures);
hunter_state PASS (2394); shaman_state PASS (1139); druid_state PASS
(1833); dashboard_state PASS (659, 0 failed);
appearance_defaults_state PASS (416, 0 failed); toc_check PASS (380,
0 failures — incl. suite registry + local-count ceiling);
wiring_check PASS (970 checks, 0 failures, 1 accepted known defect);
luacheck on all touched files: 0 warnings / 0 errors.

### Mutation proofs (`/tmp/opencode/run_mutations.py`, isolated copies)

Baseline untouched copy passes. Each mutation: named FAILs + exit 1.

- **M1 latest-wins→queue** (transient falls back to last entry): KILLED —
  "consumed transient hides instantly" + latch re-entry pins fail.
- **M2 sound/pulse latch removed** (edge effect every tick): KILLED —
  pulse/sound counts 6≠2 over three held ticks.
- **M3 mend condition inverted** (`low`→`healthy`): KILLED — 0.20-shows,
  mend-icon, and gate-resume pins fail.
- **M4 lone-wolf suppression removed** (verdict `== "not_known"` → `true`):
  KILLED — summon-known, summon-unknown, revive-known pins fail.
- **M5 enchant unknown⇒alert** (`mh_missing == true` → `~= true`): KILLED —
  poison composition pins fail (present/unknown publishes an entry).

## Residuals / deferred (explicit)

1. **§10 probes carried:** (1) Counterattack (and Mongoose) usability-window
   seconds + Forever `IsSpellUsable` answers — Counterattack ships held/no-
   duration until probed; (5) usable-probe secrecy in Forever combat sizes
   whether Riposte/Counterattack pulses are dark in ranked combat;
   (6) MW stacks readability in Forever combat — the MW edge is
   readable-regime only by construction. NEW probe owed: Lone Wolf
   `is_spell_known_state(1310684)` on the Forever client (talent-passive
   coverage) — unknown ⇒ SUMMON hidden, so a miss degrades to "no summon
   alert", never a false alarm.
2. **Revenge / Mongoose Bite center wiring:** NOT built (probe-gated §10 per
   brief exclusion). Their existing guide/HUD surfaces are untouched.
3. **FG guide arm + HUD slot for Counterattack:** the producer publishes
   `inputs.counterattack_usable`/`self.counterattack_usable` and the hunter
   HUD provider carries the `counterattack` glow key, but the Forever guide
   evaluator arm (`forever_guide.lua`) and a shipped HUD slot are outside
   this lane's owned files — deferred to those owners; the alert row (the
   operator's primary surface) is live.
4. **aura_icons DEBUFFS annotation (20909/20910 landed-root truth):**
   `aura_icons.lua` is the enchant lane's file (off-limits here); the truth
   is recorded in the hunter producer comment instead. Comment-only
   follow-up for the aura lane; no behavior change either way.
5. **Paladin presence faces** (§9 item 9/11): separate lane, untouched.
6. **In-client sea-trial owed:** shipped offset (+200), pulse visibility,
   and the fade feel are operator-tunable numbers (`proc_alerts_x/y` +
   design-mode drag), not offline-provable.

## FOLLOW-UP (2026-12-13) — wowlua_ls nil-safety at alert_group.lua:498

The wowlua-cleanup lane left 2 warnings in this file (`AG.place`):

```
BEFORE:
alert_group.lua:498:12: warning[invalid-op] cannot apply '/' to 'number?' and 'number'
alert_group.lua:498:23: warning[invalid-op] cannot apply '/' to 'number?' and 'number'
```

Site: `x, y = x / scale, y / scale` — the operands are the profile offsets
(read via `type(db)=="table" and tonumber(…) or nil` and-or chains), NOT
producer stamps; the LS kept them `number?` through the nil/NaN guards.
`scale` was already `number` and never warned. Fix per
`docs/wowlua-ls/guide-nil-safety.md` (type-guard narrowing at the source):
`x`/`y` now start at the shipped defaults (`AG.DEFAULT_X/Y`) and are only
overwritten inside `type(raw) == "number" and raw == raw` branches. Runtime
semantics are identical for every profile shape — absent key / non-table db
/ unreadable value / NaN all keep the shipped default, a stored `0` still
lands (its own true branch); nothing is coerced with `or 0` arithmetic and
no value here is secret-bearing (profile numbers we own). Zero suppressions.

```
AFTER: (wowlua_ls check . | grep alert_group) - no matches, 0 warnings
luacheck alert_group.lua: 0 warnings / 0 errors
tests/alert_group_state.lua: PASS (71 checks)
```

Mutation sanity: in an isolated copy (`/tmp/opencode/wowlua_mut_alert`,
tree copy, removed after capture) the narrowing was reverted to the old
and-or form and both warnings returned:

```
alert_group.lua:502:12: warning[invalid-op] cannot apply '/' to 'number?' and 'number'
alert_group.lua:502:23: warning[invalid-op] cannot apply '/' to 'number?' and 'number'
```

(Line 502 in the copy — the revert also dropped the 4-line rationale
comment.) The guard is load-bearing; the landed tree stays at 0. Scope of
this follow-up: `alert_group.lua` only (+ this appendix). No git ops, no
full run.sh.

## REPAIR (2026-12-13) — options_load_state omen pin re-cut to shipped contract

Orchestrator full-harness reconcile: exactly one failing step
(`tests/options_load_state.lua`, 4174 checks, 1 failed) — the pre-existing
pin "Druid: show_druid_omen_glow does NOT ship a true default (nil = off)"
(section 6, `want_default=false` list) predates this lane's preset flip and
was outside the original brief's test list. The flip itself is correct
(§9.7: halo consumer `show_omen = db.show_druid_omen_glow == true` +
dashboard toggle already existed; only the default was missing).

Fix (`tests/options_load_state.lua` only): moved `show_druid_omen_glow`
from the Druid `CLASS_TOGGLES` (want_default=false) list into the Druid
`DEFAULT_ON` list, with a rationale comment beside the existing combo-points
note. The per-key check set is identical in both branches (widget, order,
get/set resolution, getter reads key true/nil, default assertion), so the
check count is unchanged.

```
BEFORE: 4174 checks, 1 failed
        FAIL  Druid: show_druid_omen_glow does NOT ship a true default (nil = off)
AFTER:  4174 checks, 0 failed        (count delta: 0 - same asserts, flipped branch)
luacheck tests/options_load_state.lua: 0 warnings / 0 errors
```

Mutation proof (isolated copy `/tmp/opencode/opt_mut`, removed after
capture): pristine copy `4174 checks, 0 failed` exit 0; with the
`show_druid_omen_glow = true,` preset line removed from the copy's
`config_presets.lua`:

```
MUTATED_EXIT=1
FAIL  Druid: show_druid_omen_glow ships true in the defaults
4174 checks, 1 failed
```

(First mutation attempt commented the line out and the pin still passed —
the suite scans raw preset text, comments included; the line was then
fully removed for the killed run above.)

Scope of this repair: `tests/options_load_state.lua` + this appendix.
No other files, no git ops, no full run.sh.
