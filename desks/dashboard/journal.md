# dashboard — Journal

## 2026-12-13 — Desk opened
- **Purpose:** v2.2.8 dashboard completeness — census presets × options × dashboard × consumers, fix G1/G2/G3 gaps in dashboard.lua (+ minimal option_tables widgets, presets defaults only where justified), sandbox-prove every control. Diagnostics tab inventory only (pane = next lane).
- **Scope:** `dashboard.lua`, `option_tables.lua` (widget fixes only), `config_presets.lua` (additive defaults only — none needed), `tests/dashboard_state.lua` (+ pin updates in `tests/options_load_state.lua`). Off-limits honoured: diag.lua read-only, classes/consumers read-only, Libs/TOC/run.sh untouched, no git, no full run.sh.
- **Next step:** census (A/B/C/D universes) then fixes.

## 2026-12-13 — Census done
- **Worked on:** A = brace-parsed presets (397 scope-key rows + hud families 176). B = runtime `set_opts()` dump (3,387 widgets / 459 arg keys, all 9 classes) + preset-table static supplement. C = static spec extraction + runtime slot enumeration (FG 15–25/class, UH 27–31, CTH 4/class loaded live in sandbox). D = per-key consumer grep + db-read sweep (surfaced B-only/D-only badge keys).
- **Current state:** 19 G3 broken controls proven (wrong keys/namespaces incl. dead theme-preset buttons via `ST.theme_presets` typo and classic-dead HUD preset names); ~250 A-universe + 30 B-only keys consumer-backed with no dashboard surface; also found the Behaviour preset widgets are clobbered in `generate_top_level_options_table` (latency/strata/delay unreachable in live panel).
- **Next step:** implement G3 fixes + G1/G2 additions, extend tests, mutations.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** dashboard.lua — 19 G3 fixes (hud_zoom, profile-namespace enemy/hide-blizzard/tick, design×4, practice×5 incl. 2 dead-toggle removals, melee_bar_height, filler-mana×2, THEME_PRESETS, classic preset aliases, font-outline token, item-icon branch, GCD getter); additions: Bars masters (power/weave/class/spec) + 33-control hand-tuning + global latency/strata/class-module sections, HUD styling/side-HUD/rotation sections, Class&Guide toggles/sliders/colors/cycles incl. combo resolver+style, Design practice controls. option_tables.lua — Behaviour preset merge restored (copies, renumbered orders, guarded disabled), side-HUD builder styling widgets. Tests: dashboard_state 69→459 (generic sweeps over every control + G3/G1 pins + druid/shaman/paladin sandboxes), options_load +8 pins (4140).
- **Current state:** focused suites green in-tree — dashboard 459/0 exit 0, options_load 4140/0 exit 0, wiring_check 958/0 exit 0, luacheck 0/0 on 4 touched files, luac clean. 3/3 mutation classes killed on a /tmp/opencode copy (wrong-namespace combo write, hud_zoom revert, combo-style removal), pristine re-verified 459/0, scratch removed. Full run.sh NOT run (orchestrator-owned). Evidence: bench/buildout228_dashboard_2026-12-13.md (full census appendix, Diagnostics inventory for the pane lane).
- **Next step:** orchestrator reconcile (diff inspect + focused re-runs + full harness + commit). Rulings welcome in bench report residuals: positional x/y disposition (26 rows, Design-drag surface), STOP items (dead preset keys removal, dead hunter widgets, ST.outlines dialect clash in preset file).
- **FILED:** dead-key/widget removals + outlines-dialect fix shapes in bench report residuals (all need off-limits files); hunter_trap_badge options widget parity.

## 2026-12-13 — [signal:done] dashboard done
- 4 files changed (dashboard.lua, option_tables.lua, tests/dashboard_state.lua, tests/options_load_state.lua); config_presets.lua untouched (no default needed — every added key ships one or is nil-safe ==true-gated). bench/buildout228_dashboard_2026-12-13.md carries the census method, full gap table, per-fix consumer cites, Diagnostics inventory, test/mutation evidence, residuals/UNVERIFIED.

## 2026-12-13 — REPAIR: guarded side-HUD font HashTable
- **Defect (orchestrator reconcile):** paladin_state crashed `option_tables.lua:740 attempt to call method 'HashTable' (a nil value)` — paladin sandbox LSM stub has Fetch only; my new side-HUD font widget called `LSM:HashTable("font")` bare at build time (house precedent, but first such call in that sandbox path).
- **Fix:** short-circuit guard `(type(LSM)=="table" and type(LSM.HashTable)=="function") and LSM:HashTable("font") or nil` at the widget site; values identical when LSM complete. Audited lane's other build-time calls — none hazardous.
- **Proof:** paladin_state PASS (1367 checks) exit 0; options_load 4140/0 exit 0 (unchanged); dashboard_state 459/0 exit 0 (unchanged); luacheck option_tables.lua 0/0. Mutation on /tmp copy (bare call restored) → paladin FAIL exit 1 with the exact HashTable crash; restored → PASS 1367. REPAIR section appended to bench/buildout228_dashboard_2026-12-13.md. Awaiting orchestrator full-harness re-run.
