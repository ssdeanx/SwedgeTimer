# castbar — Journal

## 2026-12-13 — Desk opened (castbar-build lane)
- **Purpose:** generic cast bar for Shaman + Balance Druid (shipped ON), Paladin opt-in (shipped OFF), per `bench/audit228_castbar_classes_2026-12-13.md`. Sole writer for owned files; parallel Counterattack lane in disjoint files.
- **Scope:** `cast_bar.lua` (new), TOC one line, `main.lua` init call only, cast-bar seams in `classes/{shaman,druid,paladin}.lua` post_init only, `config_presets.lua` per-class defaults, `dashboard.lua` class-section toggles, `tests/cast_bar_state.lua` + run.sh/toc pins. Off-limits honoured: hunter_ui reference-only, compat read-only (wrappers sufficient), no git ops.
- **Next step:** build per brief (brief placement/consumer-rule rulings override study §4/§5 where they differ — recorded in module header + bench report).

## 2026-12-14 — [signal:done] Generic cast bar landed
- **cast_bar.lua (917 lines):** own never-hidden driver (0.05 s poll + cast-lifecycle events, channel pair probe-gated), UIParent CENTER movable frame shipped 0/+100 (below alert group), DM.register_element. Numeric face = StatusBar fill + icon + name/tenths (hunter re-anchored cast clock); secret face = lazy StatusBar + pcall(SetTimerDuration) on the opaque object, Forever-gated. Auto Shot id/name excluded on readable values only. SUPPORTED = SHAMAN/DRUID/PALADIN; hunter/warrior/rogue inert (init refuses, zero frames/reads — even toggled on, pinned). One consumer rule `cast_bar_enabled ~= false`; presets ship true/true/false (paladin explicit false is load-bearing, pinned).
- **Wiring:** TOC after power_bar.lua; main.lua guarded init beside alert_group; post_init seams in shaman/druid (on) + paladin (opt-in seam); dashboard Cast Bar toggles in the three class sections + refresh_bars_ui repaint. Cost-seg coexistence: none, independent readers (stated).
- **Tests:** cast_bar_state 179/0 (fresh sandbox per scenario, counting readers, arithmetic-raising sentinels). Mutations M1 hunter-skip, M2 secret arithmetic, M3 paladin preset flip, M4 elapsed invert — all killed exit 1 on /tmp/opencode copies; pristine copy 179/0. Focused: shaman 1139, druid 1833, paladin 1367 PASS; dashboard/toc 384/wiring 971 PASS; luacheck 0/0 on 9 touched files. Bug found+fixed en route: per-surface colour latches for the lazy secret bar.
- **Report:** `bench/buildout228_castbar_2026-12-13.md` (fidelity, matrix, per-field secrecy, mutation evidence, P1–P5 residuals carried, hunter gaps noted not fixed).
- **Current state:** code+tests landed in tree, uncommitted. Orchestrator validates (diff + full harness + checkpoint commit).
- **Next step:** orchestrator validation; operator in-client probes P1/P2/P3 on Forever.
