# combo-points — Journal

## 2026-12-13 — Desk opened
- **Purpose:** v2.2.8 BUILD lane (operator ruling 3): rogue + feral druid combo
  points ON by default, multiple selectable styles per class. Forever-first,
  secret-safe, classic unbroken.
- **Scope (owned):** `bars.lua` (factory extension), `compat.lua` (only if the
  probe verifies a secret-safe read — it did not), `classes/rogue.lua`,
  `classes/druid.lua`, `config_presets.lua`, `option_tables.lua`, NEW
  `tests/combo_points_state.lua` + run.sh line, pin updates in affected suites.
  Off-limits honoured; no git; full run.sh orchestrator-owned.
- **Next step:** Step-1 branch probe, then widgets.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** Probe FIRST vs origin/forever + classic_era (verdict in bench
  report Step 1: UnitPower/GetComboPoints are SecretWhenUnitPowerRestricted on
  Forever — no compat wrapper, raw StatusBar sink, segments default). Shared
  `ST:new_combo_points` (pips/segments/bar) in bars.lua; anchor-frame parenting
  (druid moved off vf); own never-hidden 0.1 s drivers per class under
  st.guard; druid cat-only gate, rogue always; shipped defaults ON +
  `segments` both classes; druid legacy tri-state via rawget at the consumer
  (AceDB nil-flip residual documented); options toggles + exact-enum selects.
- **Current state:** focused suites green in-tree — combo_points 193/0,
  druid 1828 PASS, rogue 1138/0, rogue_guide 925/0, druid_guide 95942 PASS,
  options_load 4019/0, appearance 353/0, bars 1353 PASS, power_bar 256,
  stance 277, toc 374/0, wiring 958/0; luacheck 0/0 on 10 touched files;
  luac clean. 6/6 mutation proofs killed on /tmp/opencode copies (defaults,
  restricted→fake-0, parenting→vf, form gate, style-ignored, raw arithmetic;
  all exit 1; pristine 193/0 re-verified, scratch removed). Full run.sh NOT
  run (orchestrator-owned). compat.lua untouched.
- **Next step:** orchestrator reconcile (diff inspect + focused re-run + full
  harness + checkpoint commit). Operator in-client probes in bench report
  residuals (Forever CP secrecy runtime, restricted paint, stacking, >5 max).

## 2026-12-13 — [signal:done] combo-points done
- 10 files changed (+1 new suite); bench/buildout228_combo_points_2026-12-13.md carries probe cites, decision tree, designs, key/default/migration semantics, test + mutation evidence, residuals with closing probes.
