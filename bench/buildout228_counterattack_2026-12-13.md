# SwedgeTimer v2.2.8 — Counterattack guide arm + HUD slot BUILD lane (2026-12-13)

BUILD follow-up to `bench/buildout228_alert_group_2026-12-13.md` residual 3
(FG guide arm + shipped HUD slot deferred to this lane). Spec:
`bench/audit228_procs_2026-12-13.md` §0 (Counterattack = cast ranks
19306/20909/20910, client-usability window, no self aura), §9 item 6
(producer + FG guide arm + HUD glow key). Sole writer for the owned files;
orchestrator is validation owner (diff + focused re-runs + full harness +
checkpoint happen outside this lane). No git operations by this lane.
No full `run.sh` run (orchestrator-owned).

## Producer contract consumed (read-only, landed by the alert lane)

- `classes/hunter.lua` `gather_guide_inputs` (post-alert-lane): probes
  `pcall(api.IsSpellUsable, "Counterattack")` by NAME (Mongoose bridge
  shape), publishes `inputs.counterattack_usable` = `true` only on a true
  answer, else nil; mirrors `self.counterattack_usable`. Unknown/nil is
  the fail-closed state — a client without the spell answers nil/false.
- Alert entry (`ST.HUNTER.get_alert_state`): key `counterattack`, held,
  `spell_id = 19306` — that id is the single source this lane reuses for
  both HUD slots (below).
- Classic HUD provider (`ST.HUNTER.get_hud_state`): already carried the
  `slot.key == "counterattack" and self.counterattack_usable == true`
  glow arm; it was unreachable until a slot with that key shipped. This
  lane only corrected its stale "no slot ships today" comment (comment
  only, no semantics touched).

No second bridge probe was added in `forever_guide.lua`: the gather is
the single producer, and the evaluator consumes its frozen field
tri-state (`== true` strict, the Mongoose-arm shape). Duplicating the
name probe in the FG bridge would contradict the single-source rule.

## Guide arm (`forever_guide.lua`, `FG.evaluate_hunter`)

- **Melee spec:** first arm in the chain — `counterattack_usable == true`
  emits action `counterattack` / spell_name `Counterattack` ahead of
  Explosive Trap, Raptor, Immolation, Mongoose, Strider.
- **Ranged/weave spec:** identical arm inside the melee legs only
  (`in_melee` = `weave_band == "melee"` or distance <= 5), placed before
  Rapid Fire / Hunter's Mark / the melee-leg casts; out of melee it never
  cues (the cast is melee-only).
- **Placement rationale (audit cite, with one honest discrepancy):**
  audit §9 item 6 lists the wiring but names no hunter-internal order, so
  there is no explicit audit ordering to copy verbatim. The ordering
  precedent in the same audit is §4 (Riposte: "must be pressed inside the
  proc window or never", pre-empts the whole rotation) and §0B.2 routes
  Counterattack as a reflex cast-on-edge in the melee weave; the FG
  Overpower arms likewise lead their rotations. Counterattack leads the
  melee casts on that basis, and the code comment cites §4/§9.6. No
  `is_known`/cooldown gate rides the arm: the producer's name probe
  already implies known+usable, and `== true` is the whole fail-closed
  contract (unknown/nil/false fall through to the existing rotation,
  pinned).

## HUD slot + glow (both families, one id)

- **Classic (`classes/hunter.lua` `ST.HUNTER.HUD_SLOTS`):** descriptor
  `{ key = "counterattack", title = "Counterattack", kind = "spell",
  spell = 19306 }` after Aimed Shot, before the trinkets. 19306 is the
  alert producer's `spell_id` (DB2 r1, audit §0) — single source for the
  slot icon and the rank-agnostic name/cooldown reads. No rank re-point
  entry was added (scope: descriptor only); the icon stays r1 art.
- **Forever (`forever_guide.lua`):** `FG.SPELLS.COUNTERATTACK`
  (id 19306, ladder 19306/20909/20910), added to `SPELLS_BY_CLASS.HUNTER`
  after Mongoose Bite, `SPELL_KEY_BY_NAME["Counterattack"] =
  "counterattack"`, and `HUD_SPEC_ACTIONS.HUNTER` melee+ranged (every
  spec whose evaluator emits it). `get_hud_slots`/`get_guide_slots`
  derive the slots from those tables; the FG HUD glow branch (:836
  shape) gained `or k == "counterattack"` (glow when ready + usable,
  the op/revenge/riposte/mongoose shape).

## Presets + templates (`config_presets.lua`, hunter only)

- `hud_show_counterattack = true` (classic sibling pattern: every hunter
  classic slot ships true) and `hud_forever_show_counterattack = true`.
  Forever value = core value by the post-hud-defaults-lane rule
  (shipped Forever defaults ARE the core template): the guide arm emits
  the action, so per the templates' own contract ("core = the slots the
  Forever evaluator can actually emit") counterattack is **core=true**,
  not full-only.
- Forever templates: core `counterattack = true`, full `= true`,
  minimal `= true` with `multi = false` — minimal is derived (first five
  core slots in declaration order; counterattack joins at position 4,
  pushing Multi-Shot out), pinned by the derivation in
  `forever_hud_templates_state.lua`, not a frozen list.
- Classic templates (full-coverage contract): shot_rotation `false`
  (melee reactive outside the shot rotation), full_bm `true`,
  minimal_glow `false`.

## Dashboard derivation (verify + pin, no dashboard edit)

`dashboard.lua` builds Main HUD toggle cards from the slot lists
directly (Forever: `fg.get_hud_slots(cls)` under `hud_forever_show_`;
classic: `cls_tbl.HUD_SLOTS` under `hud_show_`), so
`hud_show_counterattack` / `hud_forever_show_counterattack` cards appear
with no code change. Pinned at the inputs this lane owns: hud_state
derives the classic icon's `show_key = "hud_show_counterattack"` from
the new descriptor (and the per-family censuses), forever_guide_state
pins the Forever HUD/guide slot + spec membership (the exact list the
dashboard consumes on Forever).

## Aura row annotation (comment only)

`aura_icons.lua:488` DEBUFFS entry comment now records the audit §0
truth (cast ranks; landed root only; the cast window is the usable
probe). No ids moved or pruned — prune remains the operator pick
(audit §9 item 6/12).

## Tests + mutation evidence (focused only)

Pins added: guide emits iff producer `== true` (both specs, pre-emption
over Explosive/Raptor/Mark/Mongoose), unknown/false falls through,
ranged-spec melee-only gate; FG glow on ready+usable, dark on
unusable/on-cooldown; classic slot glow on producer state; slot
registered both families with spell 19306 (all seven family censuses in
hud_state + hunter_state EXPECT rows); verified-id ladder + count
102 -> 103; template derivation (spec actions, core/minimal/defaults
equality) via forever_hud_templates_state unchanged-code derivation.

Mechanical ripple beyond the two owned test files (disclosed):
`tests/hunter_state.lua` and `tests/hud_templates_state.lua` family
censuses/frozen hunter slot list gained counterattack — required by the
slot addition, no assertion weakened.

Focused runs on the landed tree: forever_guide_state PASS (2009,
baseline 1985); hud_state PASS (1073, baseline 1060);
forever_hud_templates_state PASS (598 checks, 0 failed);
hunter_state PASS (2418, baseline 2394); hud_templates_state PASS
(965 checks, 0 failed). luacheck on all 8 touched files: 0 warnings /
0 errors.

Mutation proofs (`/tmp/opencode/run_mutations_ca.py`, isolated copy,
baseline in-copy PASS first; each mutation FAIL + exit 1):

- **M1 arm removed** (both arms gated `false`): KILLED — 5 FAILs
  (pre-emption pins in both specs).
- **M2 gating inverted** (`== true` -> `~= true`): KILLED — 17 FAILs
  (unknown emits counterattack over Raptor/Strider, usable stops).
- **M3 slot key typo** (`SPELL_KEY_BY_NAME` value): KILLED —
  forever_guide_state 5 FAILs + forever_hud_templates_state 11 FAILs
  (derivation: untoggled `counterattak` icon).
- **M4 glow branch key removed**: KILLED — ready+usable glow pin FAILs.

## Residuals

1. **§10 probe 1 carried:** Counterattack usability-window seconds on
   Forever (and probe secrecy, §10.5) remain UNCONFIRMED in-client; the
   arm/glow ride the producer's held usable state with no invented
   duration, exactly like the alert row.
2. **Classic guide engine:** `hunter_guide.lua` (classic-line next-action)
   has no counterattack arm/slot — out of this lane's scope (FG only).
   Classic clients get the HUD glow + center alert, not a guide cue.
3. **Classic options panel:** the explicit fallback toggle list in
   `option_tables.lua` (hunter HUD widgets) does not yet carry
   `hud_show_counterattack`; the dashboard's slot-derived card covers
   it, and the Forever options list derives from FG slots automatically.
   The classic widget is owed to the options owner (file off-limits here).
4. **Slot rank:** classic descriptor id stays 19306 (r1) on every family;
   name-based reads are rank-agnostic but the icon never re-points to a
   learned higher rank.
5. **In-client sea-trial owed:** Forever `IsSpellUsable("Counterattack")`
   answers in combat, HUD row width with the new icon, guide pre-emption
   feel vs Mongoose windows.
