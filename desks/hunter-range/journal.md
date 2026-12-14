# Hunter Range — Journal

## 2026-12-13 — BUILD lane landed (v2.2.8 Forever full hunter band)
- **Worked on:** read bench/audit228_hunter_range_2026-12-13.md in full and
  re-verified every cite in current code before editing. Built audit option
  (c) local ladder (LibRangeCheck-3.0 NOT vendored): pure zone core in
  hunter_window (range_edges/zone_from_yards/range_zones, DB2 defaults
  5/8/35/45, learned edges validated, Hawk never hardcoded); hunter_ui
  learns Auto/Sniper edges via compat GetSpellInfo (pcall + secret-guarded,
  last-good kept), publishes zone_state/tier/yards/edges beside the
  strip state, range_band verbatim on exact/probe tiers,
  spell_range_band gains Sniper/Scatter arms. Weave bar: learned Sniper
  span, zone words, swing tier stops at the Auto edge, spell tier paints
  the sniper band. Main: learned Auto edge, in_sniper_range flag,
  get_in_range dim edge at the Sniper bound (dwell untouched). Hunter
  gather: unit_distance publish, weave_band zoned (sniper_only arm),
  use_sniper_shot tri-state producer, sniper_known Forever probe (the
  false-publish was silently blocking the guide arm). forever_guide.lua
  and compat.lua zero-touch, justified in the report.
- **Current state:** report at bench/buildout228_hunter_range_2026-12-13.md
  (new file). Focused suites PASS: hunter_window 270, weave_range 143/0,
  weave_bar 214/0, hunter 2444, range_source 174, forever_guide 2011,
  hunter_guide 1977 (untouched regression check). Mutations M1-M3 killed
  (far revert, sniper collapse, producer inverted; all exit 1, restored
  md5-identical). luacheck touched 0/0; wowlua_ls repo 0 warnings.
  Awaiting orchestrator diff inspection + full harness + commit.
- **Next step:** orchestrator validation; operator in-client probes
  P1-P4 (exact yards in-instance, Hawk flip/GetSpellInfo folding, swing
  edge, protected-call watch). Diag lane later reads ui.zone_* /
  ST.in_sniper_range / weave last_state+last_source / gather
  unit_distance+use_sniper_shot.
