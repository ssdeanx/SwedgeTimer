# racials-build — Journal

## 2026-12-13 — Desk opened
- **Purpose:** BUILD lane, v2.2.8 — Forever racials coverage (operator:
  "all the latest racials including the new ones in wow forever"). Spec:
  `bench/audit228_racials_2026-12-13.md`. Roster verdict applied: standard
  races + Skyborne (Windshaper/High Order); 6-class; Shadowguard deferred.
- **Scope (owned):** `utility_hud.lua`, `aura_icons.lua`,
  `classes/paladin.lua` label region only (~2819-2828),
  `tests/utility_hud_state.lua`, `tests/aura_icons_state.lua`
  (+ dashboard pins only if derivation changed — it did not).
  Off-limits honoured (compat/bars/rogue/druid/config*/option_tables/
  dashboard/hud/CTH/stance/Libs/toc/run.sh); parallel combo lane untouched.
- **Next step:** verify audit cites in-tree, then build items 1-7.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** (1) family-resolved racial primaries — Stoneform FOREVER
  1259813 / CLASSIC 20594, Eureka FOREVER 1259812 / CLASSIC skeleton,
  resolved copies carry only their family's ids. (2) UH race-token gating
  via rawget UnitRace seam mirrored from `aura_icons.lua:697-713` (compat
  has no UnitRace wrapper — grep-verified, none added; wrapper shape filed
  in bench report): readable → own race only, secret/absent → legacy
  ungated fallback (never empty), cache key carries race signature,
  icons rebuild on transition INTO readable (OOC, REGEN_ENABLED hook).
  (3) Aura secret-rebuild: build-time token snapshot; pending only on
  transition into readable; lists rebuilt + buff container hidden/recreated
  (no RemoveAuraGroup on origin/forever — verified), OOC only, no loops.
  (4) Skyborne — brief premise corrected: UH slots EXISTED (:173-175);
  Read Leyline kept High-Order-gated as skeleton (1259705 candidate),
  Skysight/Walk on Air OMITTED from Utility (kind unconfirmed), aura
  candidates kept. (5) `UH.BERSERKING_IDS` canonical union ladder; aura
  references the same table (TOC order verified), fallback literal pinned.
  (6) All UNCONFIRMED ids (1259823/1259821/1259719/59752/1259705/1259686/
  1259416) out of every ready-capable position — candidates/skeletons;
  aura-side distinction documented (client-timed, cannot fake-ready).
  (7) Paladin 20600 label EMFH→Perception (+20572 Orc-only label), comments only.
- **Current state:** focused suites green in-tree — utility_hud 616/0,
  aura_icons 1107/0, secret_guard 529 PASS, dashboard 69/0 (untouched),
  forever_hud_templates 209/0, wiring 958/0 at final run; luacheck 0/0 on
  5 touched files; luac clean. 7/7 mutation proofs killed on
  /tmp/opencode copies (primary swap 2 FAIL, gating removed 7, secret→empty
  FAILs incl. got-0-want-14, aura rebuild 6, UH ladder 1, aura ladder 3,
  skeleton guard 1; all exit 1), pristine copy re-verified green, scratch
  removed. Full run.sh NOT run (orchestrator-owned). Evidence:
  `bench/buildout228_racials_2026-12-13.md`.
- **Next step:** orchestrator diff inspect + focused re-runs + full harness
  + checkpoint commit. Operator probes P1-P6 (audit §6) gate skeleton
  promotions: P2 names → WTS/ReadLeyline buckets live; P3 Skyborne tokens;
  P4 secrecy frequency. Filed: compat UnitRace wrapper shape; shaman-weave
  ladder convergence (off-lane); paladin Forever candidate ids (off-lane).
