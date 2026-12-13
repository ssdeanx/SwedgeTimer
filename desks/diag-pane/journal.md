# diag-pane — Journal

## 2026-12-13 — Desk opened (dispatch: BUILD lane, v2.2.8 diagnostics pane + diag hardening)
- **Purpose:** dashboard Diagnostics tab gets a live, copyable diagnostics printout;
  audit diag.lua for weaknesses/missing tracking and harden it, enterprise grade =
  single-source output, secret-safe, throttled, mutation-proven tests.
- **Write scope (exact):** `diag.lua`, `dashboard.lua` (Diagnostics tab section only),
  `tests/diag_state.lua`, `tests/dashboard_state.lua`. Off-limits: option_tables.lua
  (parallel repair lane), all consumer modules, compat.lua, config*.lua, Libs/, *.toc,
  tests/run.sh. No git ops; focused suites only.

## 2026-12-13 — Worked on
- Read first per brief: bench/buildout228_dashboard (diag inventory/seams), diag.lua in
  full, audit228 synthesis §5-§7, audit228 forever smells, desks/journal tail.
- Key pre-change findings: dashboard called `st.diag.collect_lines` and
  `ST.build_runtime_diag_lines`, neither of which existed in-game (pane showed header
  only); no copyable/live pane (FontString, interaction-only refresh); `read()` rejected
  userdata so real frame reads degraded silently; several renderers could raise on
  secret values; guide_state plain-indexed the AceDB profile (phantom-row writes).
- Landed: single-source `diag.collect_lines` builder (report prints it verbatim);
  6 new sections (runtime/hud/auras/combo/utility/migration) with producer cites;
  secret hardening per-field; rawget guides; userdata read(); cap 88->96.
  Dashboard diag tab: scrollable multiline EditBox + Copy (focus+select-all, Ctrl+C
  caveat in-pane) + Refresh + Auto-refresh checkbox (default ON) + stamp; 0.5s throttle
  on the page OnUpdate gated by visible tab/dashboard/auto/unfocused EditBox; guard-run
  isolation. build_diag_text unchanged.
- Tests: diag_state 434->497 (§18 single-source/exact new lines/section-throw,
  §19 secret hardening, §20 rawget/userdata; count pins re-cut 79->85);
  dashboard_state 459->483 (pane/throttle/copy/stamp/route pins + sandbox stubs).

## 2026-12-13 — Current state
- Focused green: diag_state PASS (497 checks, exit 0); dashboard_state 483/0 exit 0;
  options_load_state 4140/0 exit 0 (pre/post; no collateral from the parallel
  option_tables lane); luacheck 0/0 + luac clean on the 4 touched files.
- Mutation proofs on /tmp/opencode/diagmut copies (pristine re-verified, scratch
  removed): M1 throttle->0 FAIL 4 pins exit 1; M2 section pcall removed FAIL 3 pins
  exit 1; M3 divergent formatter FAIL sentinel pin exit 1. Restored green after each.
- Report: bench/buildout228_diag_2026-12-13.md (audit inventory, weaknesses table,
  new-lines table with producer cites, throttle/copy semantics, evidence, residuals
  R1-R5 with exact producer shapes in main/hud/bars/aura_icons/utility_hud).

## Next step
- Orchestrator validation (diff inspection + focused re-runs + full harness +
  checkpoint commit). Residuals R1-R5 await their owning lanes; UNVERIFIED in-client
  EditBox/clipboard behaviour closes on the operator's sea trial.
