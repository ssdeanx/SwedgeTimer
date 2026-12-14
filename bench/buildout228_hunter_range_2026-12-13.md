# SwedgeTimer v2.2.8 buildout — Forever full hunter range band (2026-12-13)

BUILD lane for audit option (c) (local ladder; LibRangeCheck-3.0 NOT vendored —
audit §5 proved its hunter list has no Sniper id and its Forever blockers stand).
Spec: bench/audit228_hunter_range_2026-12-13.md (read in full; every cite below
re-verified in current code before editing). Orchestrator validation (diff
inspection, full harness, wowlua re-check, checkpoint commit) is still owed;
this lane ran focused suites only, per brief.

## 1. One zone source (pipeline before/after)

BEFORE: the full 6-state band existed only on the hunter_ui strip. Weave bar
capped hunters at 35 yd; ui.range_band collapsed sniper_only to "out"; main
capped in_ranged_range at 35 (ranged bar dimmed at 36-45 yd); the guide
consumed a melee/ranged/out band from that cap and its Sniper arm had no
producer (inputs.use_sniper_shot / inputs.unit_distance unread anywhere).

AFTER:

- hunter_window.lua (pure core, WoW-free): range_edges(auto_min, auto_max,
  sniper_min, sniper_max) validates learned ranges against DB2 defaults;
  zone_from_yards(yards, edges) ladders melee/deadzone/sweet_spot/ranged/
  sniper_only/out_of_range; range_zones(input) = exact yards first, else the
  existing range_state probe conjunctions, all-nil = nil (unknown != out).
- hunter_ui.lua (producer): probes gathered once per tick in the strip's
  existing order (native swing fills each slot first, spell probes fill nil
  slots, yards refine deadzone/sweet); publishes ui.zone_state / ui.zone_tier
  (exact|probe|swing) / ui.zone_yards / ui.zone_edges next to helper_state
  (helper_state kept byte-identical for the strip paint). ui.range_band
  returns the zone verbatim on exact/probe tiers; swing tier keeps legacy
  collapsed keys. ui.spell_range_band gains the Sniper + Scatter arms
  (sniper_only / deadzone) on the same probes.
- Consumers: weave_range (exact tier via zone word, spell tier via zone
  verbatim, swing tier honest Auto-edge labels), main range state + dim
  (in_sniper_range flag), hunter gather (weave_band / unit_distance /
  use_sniper_shot). Diag lane can read: ui.zone_state, ui.zone_tier,
  ui.zone_yards, ui.zone_edges, ST.in_sniper_range, weave wr.last_state
  (zone vocabulary) + wr.last_source (exact|swing|spell|none).

Precedence deviation, flagged explicitly: the brief/audit chain reads
exact -> probe -> swing. On the STRIP this lane kept hunter_ui's existing
pinned computation (reference priority ladder; exact yards refine
deadzone/sweet inside it) because hunter_state pins probe-over-yards in
contradictory fake-data cases (melee probe true at 8.5 yd; Auto probe false
at 25 yd) and in every CONSISTENT case the ladder already yields the full
band incl. sniper_only. Yards-first applies on the surfaces whose input is
yards alone (weave exact tier, guide gather, main flags), which is where
the 35 caps lived. Residual: at 40-45 yd with the Sniper probe nil
(unlearned/secret), the strip paints out_of_range grey while weave/guide
exact tiers say sniper_only; probe P2 owns that truth.

## 2. Learned edges (no hardcoded 41)

Runtime source verified: compat api.GetSpellInfo returns minRange/maxRange
as 5th/6th returns on both shapes (compat.lua:207-217 classic passthrough
and C_Spell wrapper). hunter_ui.spell_range_edge reads Auto Shot 75 and
Sniper 1310687 (fallback 1310786) through pcall + api.is_secret guards,
fresh every ui.range_bounds() call (Hawk Eye flips need no event wiring);
last readable value is kept on cold reads. hunter_window.range_edges
validates (shot min in (5,20], edges ascending, finite) and fills holes
with the DB2 defaults from audit §3 (SpellRange rows: melee 5, shot min 8,
Auto 35, Sniper 45; sweet [8,10] is the strip's existing paint definition,
preserved unchanged vs the diagram ~8.5 point — operator call stands).
Hawk band exists iff the learned Auto edge > 35. Family gate: off FOREVER,
sniper_max collapses to auto_max (Sniper Shot is Forever-only DB2
RangeIndex 582), so classic spans/zones are unchanged by construction.
Sweet-spot definition, deadzone gap (melee max 5 -> shot min 8), and the
strip colours are untouched.

## 3. Per-surface wiring

| surface | change |
|---|---|
| weave_range exact tier | hunter far span = learned Sniper edge (default 45; classic-collapsed families keep Auto span); label word from the zone (DEADZONE/SWEET SPOT/SNIPER), fill to the Sniper edge |
| weave_range swing tier | labels stop at the learned Auto edge ("5-41 yd IN RANGE" / ">41 yd OUT" on a Hawk hunter) — swing never claims the Sniper span |
| weave_range spell tier | strip zone verbatim on probe/exact tiers (swing-tier zones skipped, then fresh re-probe); local last-resort ladder gains Sniper probes; sniper_only paints "35-45 yd SNIPER", probe out stops at the proved Auto edge; sweet probe tier prints no yard window (conjunction only) |
| main.lua | ranged_range_yards() = learned Auto edge (35 default kept); NEW ST:sniper_range_yards() (Forever hunters only, else nil) + ST.in_sniper_range published every poll (false on unknown); get_in_range returns true for hunter ranged when in_sniper_range (exact tier beats the native swing answer; 0.5 s dwell in handle_oor_hand untouched) |
| classes/hunter gather | inputs.unit_distance = ST.target_distance (finite-guarded, nil = unknown); inputs.weave_band = zone_from_yards on exact yards else get_weave_band(..., in_sniper_range) extended with the sniper_only arm (5th arg, back-compatible); inputs.use_sniper_shot tri-state producer (zone sniper_only, else Forever probe tier: Sniper in-range ∧ Auto out-of-range, Mongoose-bridge true-or-nil shape) |
| guide sniper_known | NEW Forever-only tri-state probe (is_spell_known_state on 1310687/1310786, latched, 5 s retry — lone-wolf shape). Required wiring the audit did not flag: forever_guide is_known short-circuits on sniper_known == false, and gather published false unconditionally (empty rank table), so the arm stayed unreachable even with use_sniper_shot produced. Off Forever the publish stays false exactly as before; sniper_shot_ids table untouched |
| forever_guide.lua | ZERO-TOUCH (justified): evaluate_hunter already consumed weave_band/unit_distance/use_sniper_shot correctly (:1418, :1496); only the producers were missing |
| compat.lua | ZERO-TOUCH (justified): GetSpellInfo wrapper already exposes min/max (:207); UnitDistance/IsSpellInRange seams reused as-is |

Secrecy: all new reads go through compat wrappers or pcall (spell_range_edge,
range_bounds callers, gather probes). IsSpellInRange probes run only inside
the existing guarded sites (hunter_ui:range_helper guard; weave poll
quarantine for its own probes). ADDON_ACTION_BLOCKED watch remains probe P4.

## 4. Classic preservation + deliberate pin changes

Classic: exact UnitDistance answers there, edges learn identically
(35 default), Sniper edge collapses to Auto off Forever, in_sniper_range
always false, get_weave_band's 5th arg nil on classic polls. Deliberate pin
changes (all in owned suites, each tied to the span growing 35 -> 45 on the
full band): weave_range_state far pin 35 -> 45 (+ learned-edge pins);
weave_bar_state 20 yd fill halves -> 25/40 span, 40 yd OUT/sliver -> SNIPER
(24.75 px, purple), anchor maths to the 45 span, B-7 diag state token
in_range -> ranged (zone vocabulary). hunter_guide_state needed NO change
(sniper_known publish stays false in its sandbox: fake knowledge seam
answers not_known) — verified green untouched.

## 5. Tests (mutation-proof; focused suites only, no full run.sh)

- hunter_window_state 270 PASS: range_edges defaults/unreadable/Hawk-41/
  sniper-below-auto fallback; zone_from_yards truth table (3..50 yd,
  default + learned-41 edges); range_zones tiers + unknown-nil.
- weave_range_state 143 checks 0 fail: far/auto learned pins, zone ladder,
  band labels (incl. "35-45 yd SNIPER", "8-41 yd IN RANGE", probe-out stops
  at Auto), fractions, colours/words.
- weave_bar_state 214 checks 0 fail: exact SNIPER paint, spell-tier strip
  sniper_only never OUT, swing-tier zone skipped -> local Sniper arm,
  learned-41 swing labels, exact hawk band at 38 yd.
- hunter_state 2444 PASS: zone publish (states/tiers/edges, all-unknown
  clears), learned Hawk edge + cold-read retention, get_weave_band sniper
  arm, gather unit_distance/weave_band/use_sniper_shot exact+probe tiers,
  sniper_known probe true/false publishes.
- range_source_state 174 PASS: Forever in_sniper_range publish at 40/46/nil
  yd, get_in_range dim edge at the Sniper bound, classic no-sniper pins,
  existing 35 yd hunter pins intact.
- forever_guide_state 2011 PASS: producer inputs (40 yd + sniper_only +
  tri-state) cue sniper; without the producer the arm stays dark.
- hunter_guide_state 1977 PASS (adjacent regression check, untouched).
- Mutations (backup -> mutate -> FAIL exit 1 -> restore, md5 verified):
  M1 far span reverted 45 -> 35: weave_range_state far pin FAIL.
  M2 sniper_only label collapsed to OUT: weave_range_state + weave_bar_state
  sniper pins FAIL (">35 yd OUT" got).
  M3 use_sniper_shot producer inverted: hunter_state producer pins FAIL
  (3 checks). All restored green after.
- luacheck touched files: 0 warnings / 0 errors (11 files). luac5.1 -p
  touched: OK. wowlua_ls check .: 0 errors / 0 warnings repo-wide (one
  invalid-op on my first label concat at weave_range.lua:946 was caught and
  fixed by nil-narrowing; re-check clean).

## 6. Residuals (probes P1-P6 carried from audit §6, all still owed in-client)

- P1 tier-1 exact yards for enemy/instance targets on Forever (position
  fallback truth) — gates how often the exact tier carries the band.
- P2 Hawk Eye: true edge, GetSpellInfo folding, Auto probe at 36-44 yd,
  Sniper flip point. Until then the hawk band appears only if the client
  folds the talent into maxRange or the Auto probe answers there.
- P3 swing ranged edge (34-46 yd step) — how far the native answer reaches;
  the hunter exact-tier sniper precedence covers the dim regardless.
- P4 protected-call watch (ADDON_ACTION_BLOCKED naming IsSpellInRange on
  Forever; HU-24 stays open as an operator question).
- P5/P6 LibRangeCheck-only probes — moot under option (c), recorded for
  completeness if (b) is ever revisited.
- Strip-vs-exact residual in §1 (Sniper probe nil at 40-45 yd).
- Sweet-spot paint [8,10] vs diagram ~8.5: unchanged, operator call.

Files touched: hunter_window.lua, hunter_ui.lua, weave_range.lua, main.lua,
classes/hunter.lua; tests/hunter_window_state.lua, tests/weave_range_state.lua,
tests/weave_bar_state.lua, tests/hunter_state.lua, tests/range_source_state.lua,
tests/forever_guide_state.lua. Untouched by design: forever_guide.lua,
compat.lua, Libs/ (LibRangeCheck-3.0 not vendored), options/presets (no new
keys), tests/run.sh.
