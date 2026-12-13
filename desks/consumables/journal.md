# consumables — Journal

## 2026-12-13 — Desk opened
- **Purpose:** HU-12 BUILD lane, v2.2.8 — consumable slots (healing potion /
  DPS potion / healthstone) in the Utility HUD group for all six shipped
  classes. Operator ruled YES; stay 6-class.
- **Scope (owned):** `utility_hud.lua`, `compat.lua` (only the narrow
  restricted-flag wrapper), `tests/utility_hud_state.lua`,
  `tests/dashboard_state.lua`, `tests/secret_guard_state.lua` (compat
  contract pins). `config_presets.lua`/`dashboard.lua` verified not needed.
  Off-limits honoured; no git; full `run.sh` orchestrator-owned.
- **Next step:** research (corpus numerics + branch API cites), then build.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** item-based consumable slots (spell use-effect ids rejected:
  known-gate would hide them; corpus rows are item casts). Family buckets
  FOREVER/TBC/CLASSIC with per-class DPS ladders where corpus-cited;
  skeletons where not (Forever rogue/hunter DPS frenzy name-only, healing
  potion Forever/Classic unnamed, all non-TBC classic). TBC healing 22797
  shipped as labelled corpus-role INFERENCE with probe P2. Compat:
  `api.GetItemCooldown` additive 4th `restricted` return (no prior seam
  could show unknown≠ready). Guarded both bare `canaccessvalue`/
  `canaccessallvalues` calls in utility_hud.lua. `BAG_UPDATE_DELAYED`
  layout refresh (stance optional-event pattern). Dashboard derivation
  verified automatic (item-kind stub pin); icon placeholder filed.
- **Current state:** focused suites green in-tree — utility_hud 364/0,
  dashboard 69/0, secret_guard 529 PASS, forever_hud_templates 209/0,
  wiring_check 930/0; luacheck 0/0 on 5 touched files; luac clean.
  5/5 mutation proofs killed on /tmp/opencode copies (family swap 47 FAIL,
  unknown→ready 3 FAIL, merge removal 55 FAIL-lines, compat restricted
  2 FAIL, dashboard derivation 2 FAIL; all exit 1; pristine re-verified,
  scratch removed). Full run.sh NOT run (orchestrator-owned).
- **Next step:** orchestrator reconcile (focused re-run + full harness +
  diff inspect); operator in-client probes P1–P7 in the bench report
  (healing-potion ids, 22797 name, 250937 name, Frenzy numeric id,
  Forever item-CD secrecy) gate the skeleton buckets.

## 2026-12-13 — [signal:done] consumables done
- 5 files changed (utility_hud/compat + 3 suites); bench/buildout228_consumables_2026-12-13.md carries the evidence table, decisions, mutation records, residuals. Skeleton buckets + P1–P7 probes filed there.
