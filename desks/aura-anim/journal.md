# Aura-anim — Journal

## 2026-12-13 — Desk opened + lane complete
- **Purpose:** BUILD lane v2.2.8 — aura-row entry animations via client-native `AddAuraAssignedAnimation` (Study B lane i1). Sole writer for `aura_icons.lua` (+ its tests). Off-limits honoured (`main.lua` `animate_ui` gate read only, `config_presets`/`Libs/`/`*.toc`/`tests/run.sh` untouched; no git ops; focused suites only).
- **Worked on:** Registered ONE Alpha AnimationGroup (0→1, 0.25 s, smoothing OUT) on the icon texture child in `style_button` after `SetIcon`, probe-gated on both `CreateAnimationGroup` + `AddAuraAssignedAnimation`, clear-first + per-button weak-flag idempotence, `animate_ui` nil-safe read (`A.ui_animation_enabled`, `aura_icons.lua:637`). No exit fade (proven impossible), no LibAnimate on client buttons, no aura reads. Pandemic pulse DEFERRED (study P2 behind in-client proof, UNVERIFIED #B4).
- **Current state:** aura_icons_state 1323/0, stance_icon_state PASS (283), luacheck 0/0 (module + test). Mutations killed on `/tmp/opencode/aura_anim_mut/*`: M1 registration removed (18f), M2 probe-gate removed (4f), M3 reduced-motion inverted (51f), M4 duration 0.5 (10f); pristine copy green. Full run.sh left to orchestrator.
- **Next step:** orchestrator diff inspection + full harness + checkpoint commit; in-client probes B1/B2/B5 before trusting the fade visually.

## 2026-12-13 — [signal:done] aura-anim lane complete, handed to orchestrator
- Evidence: bench/buildout228_aura_anim_2026-12-13.md (study fidelity incl. the `animate_ui` key substitution, per-site cites, pandemic deferral, mutation table, UNVERIFIED B-items carried forward).
