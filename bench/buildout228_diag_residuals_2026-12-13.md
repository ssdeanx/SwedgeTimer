# v2.2.8 build lane: diag residuals R1-R5 producer hooks (2026-12-13)

Lane: diag-residuals (sole writer for its files). Spec: RESIDUALS section of
`bench/buildout228_diag_2026-12-13.md` (R1-R5 exact shapes), verified against
live code before implementing - all five shapes were accurate as written
(verified: main.lua:4025-4164 print_runtime_diag body; hud.lua:703-707 Forever
spec local; bars.lua:2498/2522/2563 paint sites + 2630-2632 initial fields;
aura_icons.lua:202 state table + 1531 return-true; utility_hud.lua:468 +
1583). Baseline tree: dashboard+diag lanes committed (46457d7, harness 65/0);
pre-change focused baselines diag_state 497/0, main_init_state 1303/0,
hud_state 1056/0, combo_points_state 193/0, aura_icons_state 1107/0,
utility_hud_state 616/0.

Caller interpretation (labelled): finish the diag hardening - every diag token
reports REAL producer state, not permanent placeholder values. All producers
are observe-only increments/stores at existing transition sites: no game-facing
behaviour changed, no transition altered, stores are counts/booleans/enums
only (secret-safe by construction), session-lifetime reset semantics
(never reset; initial builds do not count where the receipt is a *rebuild*
count).

## Files changed (owned scope only)

| File | Change |
|---|---|
| `main.lua` | R1: `ST:build_runtime_diag_lines()` extracted (was print_runtime_diag body); `print_runtime_diag` now prints its lines verbatim |
| `diag.lua` | R1: mirrored `runtime_line` section DELETED (builder no longer builds runtime); R2 `spec=` token, R3 `mode=`/`restricted=` tokens, R4/R5 `rebuilds=` tokens; cap-comment arithmetic re-cut (91 worst case, cap unchanged 96) |
| `hud.lua` | R2: `HUD.created_spec = hud_spec` in the Forever create branch |
| `bars.lua` | R3: `frame.combo_mode` / `frame.combo_restricted` at all four paint sites |
| `aura_icons.lua` | R4: `race_rebuilds = 0` in `A.state` + increment on the rebuild success path |
| `utility_hud.lua` | R5: `UH.race_rebuilds` init + increment beside `built_race_signature = sig` |
| `tests/diag_state.lua` | 497 -> 502: runtime pins become R1 absence pins; count/index/truncation re-cuts (85 -> 84); R2-R5 token pins; §19 secret pins for the new fields |
| `tests/main_init_state.lua` | 1303 -> 1320: R1 builder/token/parity/swing-source/Forever-spell/secret pins |
| `tests/hud_state.lua` | 1056 -> 1060: R2 runtime pins (real Forever create stores spec; classic leaves nil) |
| `tests/combo_points_state.lua` | 193 -> 207: R3 mode/restricted pins at every paint path |
| `tests/aura_icons_state.lua` | 1107 -> 1111: R4 counter pins (0 at init/secret/stable, 1 after transition) |
| `tests/utility_hud_state.lua` | 616 -> 619: R5 counter pins (0 at init, 1 after rebuild, stable no-count) |

Off-limits honoured: `dashboard.lua` untouched (it already consumes
`ST.build_runtime_diag_lines` at dashboard.lua:834-842 and `collect_lines`;
pane unchanged, dashboard_state still 483/0), `config*.lua`,
`option_tables.lua`, `classes/*.lua`, `compat.lua`, `Libs/`, `*.toc`,
`tests/run.sh` untouched. No git ops; no full run.sh (orchestrator-owned).
Parallel cleanup lane files in `git status` (config_presets/option_tables/
option_table_presets/appearance_defaults/options_load) are theirs, disjoint.

## Per-R evidence (report shape -> landed shape -> producer cite -> pin)

### R1 (main.lua) - exact runtime single-source: LANDED

- Report shape: add `ST:build_runtime_diag_lines()` returning the parts table;
  print_runtime_diag prints `"diag runtime " .. concat(parts)` from it; DELETE
  diag's `runtime_line`; fold swing_source + Forever spell lines into the table.
- Landed shape (one documented deviation): the builder returns finished LINES,
  not raw parts - `lines[1]` is `"diag runtime " .. concat(parts, " ")`, then
  the swing_source text as its own line, then each `diag MISSING spell: ...`
  line / the `diag spells: all N ... resolved cleanly` summary. Rationale:
  dashboard.lua:836-842 renders each returned element as one pane line, and the
  pre-split printer emitted swing_source/spell lines as separate Prints;
  returning parts would put one token per pane line and splice whole lines into
  the chat runtime line. Print path is byte-identical to before (main_init's
  pre-existing contains pins pass unmodified).
- Additional hardening inside the builder (secret-safety, byte-identical for
  non-secret values): `rt_value`/`rt_bool` renderers degrade secret scalars to
  "?" instead of main's raw tostring; callback-error sum skips secret counts;
  swing_last age arithmetic secret-guarded; weave/swing_source texts skipped
  when secret. Pre-split main printer would raise on the client for those.
- Producer cite: main.lua:4032 `function ST:build_runtime_diag_lines()`;
  print wrapper main.lua:4200 (pcall'd builder, "diag runtime unavailable"
  fallback line on catastrophic failure - new defensive line, unreachable in
  the pinned paths). Diag deletion: diag.lua runtime_line removed wholesale;
  collect_lines builds no runtime section (comment at the section site).
- Pins: main_init_state R1 block - builder exists/returns lines; line 1 carries
  engine/hook/callback/wire/swing_last tokens; print notices == builder lines
  verbatim (parity); swing_source line folds at index 2; Forever MISSING line
  folds in and suppresses the summary, all-resolved summary folds in when both
  resolve; secret counters render `rf_failures=?`, `swing_mainhand=?/1/0`
  without throwing. diag_state: populated-fixture collect_lines renders NO
  `runtime swing_engine=` line (double-print guard).

### R2 (hud.lua) - creation spec store: LANDED

- Report shape: `HUD.created_spec = hud_spec` beside hud.lua:705-707 (Forever
  branch; nil elsewhere); diag renders `spec=` via safe_token.
- Landed exactly as shaped. Producer cite: hud.lua:710 (inside the Forever
  branch of HUD.create, after resolve_hud_spec, before get_hud_slots).
  Semantics: session-lifetime creation receipt; nil on classic clients and
  when the resolver cannot answer (diag renders "?" honestly then).
- Diag cite: diag.lua:1401 `spec=` via `safe_token(read(hud_module,
  "created_spec"), "?")` - secret spec renders "?" (§19 pin).
- Pins: hud_state drives a REAL Forever HUD.create over a stub forever_guide
  (resolve returns "ret_pinned_spec"): `HUD.created_spec == "ret_pinned_spec"`
  and get_hud_slots received it; classic create leaves it nil. diag_state
  fixture `created_spec = "fury"` renders `spec=fury` exactly.

### R3 (bars.lua combo factory) - mode/restricted exposure: LANDED

- Report shape: beside the existing frame-field writes set
  `frame.combo_mode = state.mode` ("unknown"|"readable"|"raw") and
  `frame.combo_restricted = state.restricted == true`; diag gains
  `mode=`/`restricted=` tokens.
- Landed at all FOUR paint sites (report named three + initial block):
  paint_unknown (bars.lua:2499-2500, mode=unknown/restricted=false),
  paint_readable (:2525-2526, readable/false), paint_raw (:2568-2569,
  raw/`state.restricted == true`), initial frame fields (:2638-2639,
  unknown/false). set_style repaints through these functions, so style
  switches keep the fields true. Secret-safe: mode is a string-literal enum,
  restricted is a derived boolean; the restricted raw VALUE itself is never
  stored in a diag-readable field (state.value already held it privately;
  frame fields publish only the enum + boolean).
- Diag cite: diag.lua:1514-1515 appended after `unknown=`; absent widget or
  absent fields render `mode=? restricted=?` (never fake values).
- Pins: combo_points_state - fresh widget unknown/false; readable paint
  readable/false; restricted pips raw -> unknown/false; restricted segments
  and bar raw reads -> raw/true; readable repaint clears to readable/false;
  set_unknown -> unknown/false. diag_state rogue fixture (mode=raw,
  restricted=true) renders exactly; druid no-widget renders `?` pair.

### R4 (aura_icons.lua) - race-rebuild counter: LANDED

- Report shape: initialise `race_rebuilds = 0` in `A.state`; increment on the
  successful path of rebuild_lists_for_race before `return true`; diag gains
  `rebuilds=`.
- Landed exactly as shaped. Producer cites: aura_icons.lua:212 (init),
  :1534 (increment, immediately before the success return; the initial list
  build at :1582 sets race_tokens directly and never counts). Semantics:
  session-lifetime count of token-transition rebuilds (secret->readable);
  never incremented on stable passes or transitions into secret (those paths
  return false before the increment).
- Diag cite: diag.lua:1448 `rebuilds=` via strict_count_text (absent field or
  secret renders "?", never a fake 0).
- Pins: aura_icons_state drives the real transition (secret boot -> readable
  -> maintain): 0 at init, 1 after the rebuild; readable-at-init stays 0
  across passes; transition into secret keeps 0. diag_state fixtures render
  `rebuilds=2` and secret -> `rebuilds=?`.

### R5 (utility_hud.lua) - race-rebuild counter: LANDED

- Report shape: initialise beside `UH.built_race_signature` (:468); increment
  `(UH.race_rebuilds or 0) + 1` beside `UH.built_race_signature = sig` in
  maybe_rebuild_for_race (:1583); diag gains `rebuilds=`.
- Landed exactly as shaped. Producer cites: utility_hud.lua:469 (init),
  :1585 (increment after the icon rebuild completes and signature latches).
  The initial build (:1651 signature latch in UH.init) does not count.
  Session-lifetime; stable-signature events return false earlier and never
  count.
- Diag cite: diag.lua:1595 `rebuilds=` via strict_count_text.
- Pins: utility_hud_state 9i drives the real PLAYER_REGEN_ENABLED transition:
  0 after init, 1 after rebuild, still 1 after a stable re-event. diag_state
  fixture renders `rebuilds=3`; secret -> `rebuilds=?` (§19).

## Deviations from the report shapes (complete list)

1. R1 builder returns finished lines, not the raw parts table (rationale
   above; dashboard.lua:836-842 line-per-element consumption is the cite).
2. R1 builder adds secret-hardened renderers (rt_value/rt_bool) - the report's
   diag mirror had per-field "?" degradation that main's raw printer lacked;
   folding runtime into main's builder would have regressed that hardening
   without them. Non-secret output is byte-identical (all pre-existing
   main_init contains pins pass unmodified).
3. R3 also publishes at the initial frame-field block (bars.lua:2638-2639),
   which the report's "beside the existing frame field writes" arguably
   included; harmless because set_style repaints immediately after.
4. Worst-case line arithmetic re-cut 92 -> 91 in comments/pins (runtime line
   no longer built by diag); cap value 96 unchanged.

No residual was stopped: R1-R5 all landed within owned files; no class-file
producer was needed (combo resolver reads in diag were already class-file
reads via existing patterns, untouched).

## Remaining placeholders

None of the R1-R5 placeholders remain: hud `spec=?` now reads the real store
("?" only when classic/unresolved/absent - honest unknown, pinned);
combo `mode=? restricted=?` only when no widget exists or a pre-R3 fixture
lacks the fields; auras/utility `rebuilds=?` only when the field is absent
or secret (strict_count_text contract, same as cap/buffcap). The runtime
line has no diag placeholder at all - it comes from main's builder by design.

## Tests & mutation evidence (focused only; no run.sh)

Commands (repo root): `lua5.1 tests/<suite>.lua` for diag_state,
main_init_state, hud_state, combo_points_state, aura_icons_state,
utility_hud_state (+ collateral dashboard_state, bars_state); `luacheck` +
`luac5.1 -p` on all 12 touched files.

| Run | Result |
|---|---|
| `lua5.1 tests/diag_state.lua` | **PASS (502 checks), exit 0** |
| `lua5.1 tests/main_init_state.lua` | **PASS (1320 checks), exit 0** |
| `lua5.1 tests/hud_state.lua` | **PASS (1060 checks), exit 0** |
| `lua5.1 tests/combo_points_state.lua` | **207 checks, 0 failures, exit 0** |
| `lua5.1 tests/aura_icons_state.lua` | **1111 checks, 0 failures, exit 0** |
| `lua5.1 tests/utility_hud_state.lua` | **619 checks, 0 failed, exit 0** |
| `lua5.1 tests/dashboard_state.lua` (collateral; dashboard.lua untouched) | **483 checks, 0 failed, exit 0** |
| `lua5.1 tests/bars_state.lua` (collateral) | **PASS (1353 checks), exit 0** |
| `luacheck` (12 touched files) | **0 warnings / 0 errors** |
| `luac5.1 -p` (same 12) | clean |

Mutation proofs (tree copy sans `.git`/`docs`/`Media` under
`/tmp/opencode/residmut/`; pristine copy re-verified all six suites green
first, each file restored from the real tree after its mutation, restored
copy re-verified green, scratch removed after):

| Mutation | FAIL output (verbatim headlines) | Exit |
|---|---|---|
| MA R4 increment removed (aura_icons.lua) | `FAIL  R4: a successful race rebuild increments race_rebuilds (diag producer)  (got 0, want 1)` - 1111 checks, 1 failed | 1 |
| MU R5 increment removed (utility_hud.lua) | `FAIL  R5: a successful race rebuild increments race_rebuilds (diag producer)  (got 0, want 1)` + stable-signature pin - 619 checks, 2 failed | 1 |
| MH R2 store renamed at producer only (`created_spce`, hud.lua) | `FAIL  R2: HUD.create stores the resolved spec on HUD.created_spec (diag producer)  (got nil, want ret_pinned_spec)` - 1060 checks, 1 failed | 1 |
| MB R3 paint_raw restricted write removed (bars.lua) | `FAIL  R3: a restricted segments read publishes restricted=true  (got false, want true)` + bar twin - 207 checks, 2 failed | 1 |
| MD R2 diag reader renamed (`created_spce`, diag.lua) | `FAIL  hud: the created icon count and stored spec render (R2 created_spec)  (got ... spec=?, want ... spec=fury)` - 502 checks, 1 failed | 1 |
| MM R1 printer bypasses builder (main.lua) | `FAIL  R1: printed notices ARE the builder output verbatim (single producer)` + 15 pre-existing runtime-token pins on the print path - 1320 checks, 16 failed | 1 |

Note on mutation shapes: brief asked for "counter increment removed (diag pin
fails)" and "store field renamed at producer only (diag token degrades -
caught via value assert)". diag_state's sandbox loads diag.lua only, so its
token pins use fixtures; the producer-increment removals are therefore
killed by the owning suites' real-transition value asserts (MA/MU/MB/MH:
got 0/false/nil vs want 1/true/spec - value asserts, not presence), and the
reader-side rename MD proves the diag token pin itself catches a
producer/reader field mismatch by exact rendered value. Together they pin
both ends of every producer->token wire.

**Verdict:** R1-R5 all landed. Every diag token now reports real producer
state: runtime from main's single builder (pane + chat verbatim, no
double-print), hud spec from the creation store, combo mode/restricted from
the factory paints, and both race-rebuild counters from their transition
sites. Focused-green (502+1320+1060+207+1111+619, +483 dashboard / +1353
bars collateral), luacheck 0/0, mutation-proven at both wire ends.
Orchestrator owns: diff inspection, full harness, checkpoint commit.
