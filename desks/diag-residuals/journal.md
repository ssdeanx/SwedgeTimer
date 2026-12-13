# diag-residuals desk journal

## Worked on

- BUILD lane for SwedgeTimer v2.2.8 diag residuals R1-R5 (spec:
  bench/buildout228_diag_2026-12-13.md RESIDUALS; all five shapes verified
  against live code first - accurate as written).
- R1: extracted `ST:build_runtime_diag_lines()` in main.lua (returns finished
  lines: runtime line, swing-source line, Forever spell lines); print wrapper
  prints verbatim; deleted diag's mirrored runtime_line (pane no longer
  double-prints); secret-hardened builder renderers (byte-identical when not
  secret).
- R2: `HUD.created_spec = hud_spec` (hud.lua Forever create branch) -> diag
  `spec=` token.
- R3: `frame.combo_mode`/`frame.combo_restricted` at all four bars.lua paint
  sites -> diag `mode=`/`restricted=` tokens.
- R4: `A.state.race_rebuilds` init aura_icons.lua:212 + increment :1534 ->
  diag auras `rebuilds=`.
- R5: `UH.race_rebuilds` init utility_hud.lua:469 + increment :1585 ->
  diag utility `rebuilds=`.
- Tests: diag_state 502, main_init_state 1320, hud_state 1060,
  combo_points_state 207, aura_icons_state 1111, utility_hud_state 619
  (collateral dashboard_state 483, bars_state 1353 green, untouched);
  luacheck 0/0 on 12 files. Six mutations killed on /tmp/opencode copy
  (producer increments removed, producer store renamed, diag reader renamed,
  printer bypasses builder), restored green, scratch removed.

## Current state

Done. All R1-R5 landed; no placeholder tokens remain for them ("?" now only
for honest unknowns: classic/unresolved spec, absent widget/field, secret).
Report: bench/buildout228_diag_residuals_2026-12-13.md (per-R evidence,
deviations: builder returns lines not parts; R1 secret renderers; R3 initial
fields; 91-line worst case). Working tree holds lane edits uncommitted -
orchestrator owns diff inspection, full harness, checkpoint commit. Parallel
cleanup lane files in git status are not this desk's.

## Next step

Orchestrator reconcile (full harness + commit). Follow-up candidates if
wanted: in-client check that the pane runtime section + collect_lines show
no duplication and combo mode/restricted read correctly on Forever
(UNVERIFIED in-client items from the diag lane report still stand).
