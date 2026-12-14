# diag-p1 desk journal

## Worked on

- BUILD lane for SwedgeTimer v2.2.8 diag expansion P1 (core health + hidden
  traps). Spec: bench/audit228_diag_expand_2026-12-13.md Part 4 P1, as narrowed
  by orchestrator brief (P3 per-frame scans rejected/not built; P2 per-class
  lane follows on diag.lua; hunter-range lane parallel in disjoint files).
- New diag sections (diag.lua, single-source collect_lines): drv (driver ages:
  stance derived from next_scan_at-SCAN_INTERVAL, power/alert last_tick_at
  stamps, guide last_compute/last_tick, cast/weave/uh/cth generic last_tick_at
  read = ? until producers stamp; alertpf + gunk tokens), pbq (power-bar
  private quarantine: failures/quarantined/sanitized err), libs (silent-form
  LibStub census incl. gated swing stub), trap (CTH placed_trap + hunter_trap
  key/age/remaining). Power line += restricted/costseg/costseg_on/
  costseg_shown; quarantine += q=; migration line = full 16-latch census +
  recorder outcomes (recok/recfail/fails); error ring += total/dropped
  counters + summary line. Cap 96 -> 104.
- Producers (observe-only, existing sites): pb.last_tick_at + pb.quarantined
  in power_bar pb.poll; AG.producer_failures (inner pcall) + AG.last_tick_at
  in alert_group; ST.migration_outcomes recorder wrapping all 8 set_opts
  migration calls in option_tables (behaviour unchanged).
- Scope held: dashboard/guard/main/stance/cast/classes untouched by this lane
  (dashboard pane consumes collect_lines at dashboard.lua:1005-1006; main/weave
  modifications in tree are the parallel range lane's).

## Current state

Done. Focused green: diag_state 532, power_bar_state 455, alert_group_state
75, options_load_state 4188 (collateral smoke 251, dashboard, appearance 416,
main_init 1320 green); luacheck 0/0 on 8 touched files; wowlua_ls filtered
clean; 6 mutations killed (pbq reader, migration recorder, pb stamp, alert
stamp, alertpf increment, error_total increment) exit 1 on /tmp copy, restored
green, scratch removed. Report: bench/buildout228_diag_p1_2026-12-13.md
(per-token producer table, trap T1-T12 dispositions, residuals with exact
producer sites, P2 handoff). Working tree holds lane edits uncommitted -
orchestrator owns validation + checkpoint commit.

## Next step

Orchestrator reconcile (full harness + wowlua re-check + commit). Follow-ups
filed in the bench report: anim door counters (main.lua producer), guard
last_err store (guard.lua note), cast/weave/uh/cth last_tick_at stamp sites,
trap trigger-clear fix (CTH/hunter producers), pre-init install flag (main).
