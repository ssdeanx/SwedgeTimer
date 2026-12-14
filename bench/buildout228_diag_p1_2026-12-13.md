# v2.2.8 build lane: diag expansion P1 (core health + hidden traps) (2026-12-13)

Lane: diag-p1 (sole writer for its files). Spec: bench/audit228_diag_expand_2026-12-13.md
Part 4 P1 items, as narrowed by the orchestrator brief (P3 per-frame scans
explicitly rejected there and not built; per-class producers are the P2 lane on
diag.lua; hunter-range lane runs in parallel in disjoint files).
Caller interpretation (labelled): the brief's WRITE SCOPE binds where the
headline BUILD list and the scope list tension: main.lua is touched ONLY for
driver-age wiring (in the event no existing stamp field reads) — traced first,
no main.lua edit was needed (guide/stance stamps derive from existing fields);
anim door counters therefore stay a residual (no fields exist and the producer
sits in main.lua animate_frame, outside the main.lua clause). guard.lua is
untouched (diag already reads bar_hook_errors directly; no accessor needed).
All producers are observe-only stores at existing tick/transition sites: no
game-facing behaviour changed anywhere (migrations still pcall-isolated and
still retry next login; pb.poll still quarantines identically; the alert
producer pcall still degrades to nil state).

Baselines (pre-change, this tree): diag_state 502/0, power_bar_state 444/0,
alert_group_state 71/0, options_load_state 4174/0.

## Files changed (8 product/test files, all in write scope)

| File | Change |
|---|---|
| `diag.lua` | New verbose sections `drv`, `pbq`, `libs`, `trap` (each pcall-degrading to `<name>=error`); power line += `restricted=/costseg=|costseg_on=/costseg_shown=`; quarantine line += `q=`; migration line extended to the full latch census + recorder outcomes; error ring += `total=/dropped=`(+ summary line `installed=/shown=`); cap 96 -> 104 (worst case re-cut 91 -> 96). Login (non-verbose) output byte-identical |
| `power_bar.lua` | pbq/drv visibility only: `pb.last_tick_at` stamped in pb.poll every attempt; `pb.quarantined` latched at threshold / cleared on success. `pb.failures`/`pb.last_error` already existed |
| `alert_group.lua` | Trap T5 producer counter only: `AG.producer_failures` incremented in the inner get_alert_state pcall; `AG.last_tick_at` stamped in AG.guarded_update |
| `option_tables.lua` | Migration outcome recording ONLY: `run_migration_recorded` wraps all 8 set_opts chain calls (+ profile_read failure) into `ST.migration_outcomes` (name -> ok/fail + sanitized one-line error, 80-char cap). Migrations' behaviour unchanged |
| `tests/diag_state.lua` | 502 -> 532: count/index re-cuts + new §21 P1 pins (exact lines per token, frozen-age growth, never-ticked ?, secret stamps, hostile modules, section-pcall wiring source pins) |
| `tests/power_bar_state.lua` | 444 -> 455: real pb.poll quarantine walk (stamp, failures, last_error, latch, clear-on-success) |
| `tests/alert_group_state.lua` | 71 -> 75: producer_failures counting + guarded_update stamp pins in the existing throwing-producer block |
| `tests/options_load_state.lua` | 4174 -> 4188: recorder ok pins for all 8 migrations, failing-fake-migration pin (fail recorded sanitized, chain continues), outline wiring pin re-cut to the recorder call |

NOT touched by this lane: dashboard.lua (verified: pane consumes
`st.diag.collect_lines(ST, true)` at dashboard.lua:1005-1006, so new sections
appear there automatically), guard.lua, main.lua, stance_icon.lua,
cast_bar.lua, classes/*.lua, Libs/, *.toc, tests/run.sh. (main.lua/weave_range.lua
show modified in `git status` — those are the parallel hunter-range lane's
sniper-band edits, verified by diff inspection; this lane wrote zero lines there.)

## Per-token producer table (field/insertion cite -> diag cite)

| Token (line) | Producer (writer, cite) | Diag reader (cite diag.lua) |
|---|---|---|
| `drv stance=<state>:<age>` | `S.next_scan_at`/`S.SCAN_INTERVAL` stamped by S.request (stance_icon.lua:679-683); `last_tick_at` preferred when a producer publishes it | drv_line:1945 (derived stamp = next_scan_at - interval) |
| `drv power=<state>:<age>` | `pb.last_tick_at` stamped in pb.poll (power_bar.lua:118 init, :796 stamp) | drv_line:1945 |
| `drv alert=<state>:<age> alertpf=<n>` | `AG.last_tick_at` in AG.guarded_update (alert_group.lua:598); `AG.producer_failures` at the inner producer pcall (:574) | drv_line:1945 |
| `drv cast=/weave=/uh=/cth=<state>:?` | no stamp producer today (files off-limits/parallel-owned); generic `last_tick_at` read picks one up unchanged when P2/range stamps it | drv_line:1945 |
| `drv guide=<state>:<age> gunk=<yes|no|?>` | `ui.last_compute`/`ui.last_tick` (nextaction_ui.lua:873,878,887); `ui.inputs.inputs_unknown` bool set by gather/UI (nextaction_ui.lua:914-918) | drv_line:1945 |
| `pbq failures= quarantined= err=` | `pb.failures`/`pb.last_error` (power_bar.lua:793-795 pre-existing), `pb.quarantined` (:119 init, :811 latch, :801 clear); threshold from `pb.QUARANTINE_ROWS` | pbq_line:2003 (err sanitized: whitespace->_ , 80-char cap; quarantined also derived failures>=threshold) |
| `power restricted= costseg= costseg_on= costseg_shown=` | `pb.last_state.restricted` (power_bar.lua:727,733), `.costseg_mode` (:533 paint), `.class_db.power_bar_costseg_enabled`, frame.costseg shown | power_line:1163 (appended tokens) |
| `quarantine q=<n>` | `bar_hook_errors.quarantined` map (guard.lua:124-133) | quarantine_line:1280 (counts true entries; beyond the 8-site list cap) |
| `migration <latch>=…` ×13 latches | profile root rawgets: appearance_213/class_color(_ranged)_214/alpha1_223/autoshot(_colorfix)_227/sizing_226/hrh_226/uc_226/bars_polish_228/weave_hunter_retired_v222 (config.lua flags; main.lua:1303) + debuffbars228 (existing) + rp per-class-row version (bars.lua:397-402) + wn seen-version (whats_new.lua:111) | migration_line:1798 (yes/no/? + rp=stale, wn=old) |
| `migration recok= recfail= fails=` + `outline=` | `ST.migration_outcomes` recorder (option_tables.lua:8879-8963; 8 chain calls + profile_read) | migration_line:1798 (ok counted, fails listed name:err chain-ordered, 3 + tail) |
| `libs aceaddon= stl= lcd= ldb= lsm= acd= acr= animate=` | silent `LibStub(name, true)` probes only (never loading form; `__st_gate_stub` -> `gated`) | libs_line:2061 + lib_probe_state |
| `trap cth= cage= cleft= hun= hphase= hage= hleft=` | `CTH.placed_trap{key,start,duration,expires}` (class_tools_hud.lua:468-473), `ST.hunter_trap{key,phase,placed_at,duration}` (classes/hunter.lua:2358) — read-only here | trap_line:2078 |
| `errors total= dropped=` (+summary `installed= shown=`) | `diag.error_total`/`diag.error_dropped` incremented in record_error (diag.lua:2204,2212) | error_lines:2282 (counter absent -> total=shown, dropped=? honest fallback) |

Secret rule held throughout: every new scalar passes the existing secret
renderers/probe before format/concat/arithmetic; error strings are pcall
messages from our own code only (pb.last_error, recorder), sanitized
single-line and capped; a secret stamp renders age `?`.

## Trap-by-trap disposition (audit Part 3)

| Trap | Disposition |
|---|---|
| T1 power private quarantine invisible | FIXED-VISIBLE: pbq line + drv power age (frozen last_state now attributable: quarantined=yes + growing power age) |
| T2 guard evidence-light | PARTIALLY FIXED-VISIBLE: q= count added (quarantine beyond list cap visible). Residual: last_err text store needs guard.note (guard.lua:112) — out of this lane's guard clause; refusal/throw split stays P3 (audit) |
| T3 migration pcalls swallow | FIXED-VISIBLE: recorder in set_opts chain (failures listed with one-liners, chain continues — pinned with a failing fake); all latches rendered. Sizing->debuff chain skip now reads recfail=sizing + deb=no |
| T4 silent probes as off | FIXED-VISIBLE: libs census (animate/acd/acr/stl gated etc.) |
| T5 alert inner pcall | FIXED-VISIBLE: alertpf counter (permanently throwing producer now counts forever instead of reading "no alerts"). Other T5 sites (dashboard bare pcalls, aura container, guard-absent fallbacks, combo fallbacks) = residuals for their owning lanes/P2 |
| T6 forever_guide or-0 smell | VISIBILITY ONLY (per brief): drv `gunk=` now surfaces ui.inputs.inputs_unknown. The ×5 or-0 sites themselves are the range lane's file this round; reason-level token is P2 |
| T7 bar-coupled freeze | FIXED-VISIBLE for the escaped drivers (drv ages: a frozen driver grows its age; guide last_compute age exposes the bar-hook coupling). Cast/weave/uh/cth ages need stamp producers in their files (off-limits here) — exact sites in P2 handoff |
| T8 hunter trap no trigger-clear (#8) | VISIBILITY ONLY (per brief): trap line shows CTH + hunter tracker key/age/remaining, so the stale placed tail is diagnosable. The trigger-clear FIX lives in class_tools_hud.lua/classes/hunter.lua producers — residual, owned elsewhere |
| T9 error-ring eviction/pre-init blindness | Eviction FIXED-VISIBLE (total/dropped). Pre-init blindness residual: handler installs post-init (main.lua:1148-1150) and the install result is discarded there — no cheap in-scope seam (main.lua outside this lane's clause) |
| T10 latch visibility | FIXED for migrations/power/errors (above) |
| T11 rawget collapse | Unchanged, documented behaviour (absent vs unreadable both ?; correct vs phantom-row trap) |
| T12 stale stamps | pb.last_state-frozen post-quarantine now explained by pbq; S.detail stale stance read untouched (P2 stance last_state) |

## Residuals (exact producer sites for follow-up lanes)

1. ANIM COUNTERS (item 6): no counter fields exist on the animate door.
   Producer: `ST:animate_frame` (main.lua:111-141) — increment calls /
   suppressed-by-animate_ui / lib-absent / unanchored / pcall-fail; diag token
   then reads e.g. `anim calls= suppressed= fails=`. main.lua was outside this
   lane's clause (driver-age only). Libs `animate=` token already covers
   absent-lib-silent-off.
2. GUARD last_err (T2): store `errors.last_err[site] = tostring(err)` in
   `st.guard.note` (guard.lua:112-133), then a `qerr` token in diag. Guard
   mechanics untouched by such a store; left to a guard-owning lane.
3. DRIVER STAMPS (cast/weave/uh/cth/hunter): add `last_tick_at = now` (each
   module's own clock helper) at: cast_bar CB.guarded_update (cast_bar.lua:728;
   poll backstop :809 calls it), weave_range wr.poll (weave_range.lua poll
   entry; range lane owns the file this round — coordinate), utility_hud
   driver OnUpdate (utility_hud.lua:1743) or UH.update entry, class_tools_hud
   driver OnUpdate (class_tools_hud.lua:1584), hunter_ui tick_host (range
   lane). Diag already reads the generic field — zero diag change needed.
   Optional stance polish: stamp `S.last_tick_at` beside next_scan_at
   (stance_icon.lua:683); diag prefers it over the derived stamp.
4. TRAP trigger-clear fix (T12/#8): clear CTH.placed_trap when the placed trap
   triggers (class_tools_hud.lua producer event path) and ST.hunter_trap on
   trigger (classes/hunter.lua update_trap :2369-2384 area). Diag trap line
   already exposes the stale tail meanwhile.
5. PRE-INIT blindness (T9): capture install result at main.lua:1148-1150 into a
   diag-readable flag (e.g. diag._install_ok) so `installed=` can distinguish
   never-attempted vs attempted-failed; pre-install load errors remain
   inherently unobservable.
6. T5 remainders: dashboard bare pcalls (dashboard.lua:866-905,2596,4277),
   aura container wiring pcalls (aura_icons.lua:1521-1605), guard-absent
   fallbacks (stance_icon.lua:662, cast_bar.lua:736, druid/rogue combo) —
   owning-lane/P2 counters, same observe-only pattern as alertpf.

## P2 handoff notes (per-class lane on diag.lua, exact seams)

- Diag already reads generic `last_tick_at` per driver module: producers only
  stamp (sites in Residual 3); no diag edit needed for cast/weave/uh/cth ages.
- Guide unknown+reason (audit Part 2): first-reason latch stores at each
  `inputs_unknown=true` site (druid.lua:2363,2406,2471,2757,2837; hunter.lua:
  2959,2976,3790,3893,3941; paladin.lua:2540,3645,3661,3917; rogue.lua:403,
  1027,1403-1411; shaman.lua:3162,3531; warrior.lua:3804,3822,4163,4257,4293),
  cleared at gather-start resets (druid.lua:2726, hunter.lua:3512,
  paladin.lua:3456, rogue.lua:1027, shaman.lua:3389, warrior.lua:4217);
  `guide2` store at nextaction_ui.lua:935 (ui.out carry write). The P1 `gunk=`
  token reads ui.inputs.inputs_unknown until then.
- hud2/cth2/util2 loop counters at hud.lua:1989, class_tools_hud.lua:1430,
  utility_hud.lua:1535-1544; war/pal/sha/dru/rog/hun tokens per audit Part 2
  table (all existing fields); stance `S.last_state` at stance_icon.lua:620ff;
  `alerts` sound counter at alert_group.lua:163 (same pcall-counter shape as
  this lane's producer_failures at :574).
- New sections must keep the collect_lines pattern: section pcall ->
  `<name>=error` degradation, secret renderers first, cap arithmetic re-cut
  (current worst case 96 vs cap 104 at diag.lua:145 — P2 lines must re-cut).
- NEVER call evaluate/gather/provider functions from diag (read-only rule);
  all P2 tokens read stored fields only, exactly as drv/pbq/trap do here.

## Tests & mutation evidence (focused only; no run.sh)

Commands (repo root): `lua5.1 tests/<suite>.lua` for diag/power/alert/options
(+ smoke, dashboard, appearance, main_init collateral); luacheck + luac5.1 -p
on the 8 touched files; wowlua_ls check (full tree, filtered to touched files).

| Run | Result |
|---|---|
| `lua5.1 tests/diag_state.lua` | PASS (532 checks) |
| `lua5.1 tests/power_bar_state.lua` | PASS (455 checks) |
| `lua5.1 tests/alert_group_state.lua` | PASS (75 checks) |
| `lua5.1 tests/options_load_state.lua` | 4188 checks, 0 failed |
| collateral: smoke 251/0, dashboard_state PASS, appearance_defaults_state 416/0, main_init_state PASS (1320) | green, untouched files |
| `luacheck` (8 touched) | 0 warnings / 0 errors |
| `luac5.1 -p` (8 touched) | clean |
| `wowlua_ls check .` filtered to diag/power_bar/alert_group/option_tables | no diagnostics (zero new) |

Mutation proofs (tree copy under /tmp/opencode/diagp1mut; pristine copy
re-verified 532/455/75/4188 first; each file restored from the real tree after
its mutation and the restored copy re-verified green; scratch removed after):

| Mutation | FAIL output (verbatim headlines) | Exit |
|---|---|---|
| M1 pbq reader removed (diag.lua failures reads -> failures_removed) | `FAIL  P1 pbq: failures/quarantined read from pb fields… (got …pbq failures=0 quarantined=no…, want …failures=3…)` + threshold pin — 532 checks, 2 failed | 1 |
| M2 migration recorder fail-invisible (option_tables outcomes[name]="fail" -> "ok") | `FAIL  DIAGP1: a throwing migration records fail (never silently swallowed)  (got ok, want fail)` — 4188 checks, 1 failed | 1 |
| M3 power driver-age stamp removed (pb.poll last_tick_at block) | `FAIL  diag-p1 drv: pb.poll stamps last_tick_at on every attempt  (got nil, want 100)` + restamp pin — 455 checks, 2 failed | 1 |
| M3b alert driver-age stamp removed (guarded_update stamp block) | `FAIL  diag-p1 drv: guarded_update stamps last_tick_at on the api clock  (got nil, want 107)` — 75 checks, 1 failed | 1 |
| M4 alert producer-failure increment removed | `FAIL  diag-p1 alertpf: one throwing producer tick counts one producer failure  (got 0, want 1)` + 2 more — 75 checks, 3 failed | 1 |
| M5 error_total increment removed (record_error) | `FAIL  P1 errors: record_error counts every record  (got 0, want 10)` + summary pin — 532 checks, 2 failed | 1 |

Note on the first M2 attempt (recorder early-return shape): it produced a
load-time syntax error in the harness copy (exit 1 for the wrong reason) and
was discarded; the table above reports the corrected, semantically valid
mutation (fail recorded as ok), re-run clean.

## Deviations / scope notes

- Cap 96 -> 104 (worst case 96 incl. the new errors summary line; audit P1
  estimate was ~14 new lines for P1+P2 — this lane adds 4 lines + 1 conditional
  summary line, the rest rides on extended existing lines: power, quarantine,
  migration, errors-empty).
- Errors populated case gains ONE summary line (total/dropped/installed/shown)
  before the entries; empty-ring cases stay one line with totals appended.
  Existing entry lines (`errors [i]=…`) unchanged.
- `gunk=` (forever_guide or-0 visibility, item 8): implemented as a bool read
  of the existing ui.inputs.inputs_unknown seam rather than a new counter —
  it is the upstream-gated bit the brief cites; reason-level detail is P2.
- No `qerr` last-error token and no anim counters: both need producer stores
  in files outside this lane's clauses (guard.lua / main.lua) — filed as
  Residuals 1-2 with exact sites instead of silently dropped.

**Verdict:** P1 landed. Every headline item 1-8 is either visible in
collect_lines from a real producer (drv ages, pbq, migrations×16 census +
recorder, libs census, guard q=, error totals, alert producer counter,
restricted/costseg, trap state, gunk) or filed as a residual with the exact
producer site (anim counters, guard last_err, cast/weave/uh/cth stamps,
trap trigger-clear fix, pre-init install flag). Focused-green (532+455+75+
4188, +251 smoke and dashboard/appearance/main_init collateral), luacheck
0/0, wowlua clean, 6 mutations killed at exit 1 with explicit FAILs and
restored-copy greens. Chat and pane stay single-source (dashboard untouched,
consumes collect_lines at dashboard.lua:1005-1006). Orchestrator owns: diff
inspection, full harness, wowlua re-check, checkpoint commit.
