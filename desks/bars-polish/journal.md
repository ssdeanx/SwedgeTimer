# bars-polish desk journal

## Worked on
- Shipped defaults: `ST.bar_defaults.spark_width` 2→4, `ST.class_defaults.power_bar_height` 14→15 (config_presets.lua; sole sites — every class inherits via `['**']`, no per-class overrides; weave_spark/desync sparks untouched). bars.lua consumer fallback `or 2`→`or 4`; clamps verified (spark floor 2, power 10–30), no clamp change.
- Migration `ST.migrate_bars_polish_228` (config.lua): marker `bars_polish_228`, rawget walks, exact-match only (spark==2→4 per hand, power==14→15 per class). Seam = `ST:set_opts` pcall line in option_tables.lua (established seam for all config.lua passes; chaining into sizing was the no-option_tables workaround — this lane owned the seam lines). Runs after the 2.2.6 sizing pass.
- Entry fades: `ST:bar_entry_fade(hand)` in bars.lua (alpha-only fadeIn 0.25 on visuals frame via ST:animate_frame door only; design-mode suppressed; unbuilt/missing-door nil-safe). Trigger = minimal main.lua hook in `ST:show_bar` (hidden→shown edge capture + pcall'd call) because all shows funnel there and bars.lua cannot observe the edge cleanly. Power bar fade excluded (power_bar.lua outside owned scope) — residual.
- Pins: appearance §5e (defaults census + exact-match matrix + idempotence), bars A5 (edge-once/steady-never/design-suppressed/unbuilt + real-door animate_ui integration via counting LibAnimate fixture stub) + spark shipped pin 2→4 + nil-fallback leg, power_bar height-15 acceptance pin.

## Current state
Landed, offline-proven. Focused suites: appearance 416/0, bars 1372/0, power_bar 441/0; luacheck 0/0 on touched files. Mutations on /tmp copy (deleted after): M1 default-revert FAIL×2 suites exit1, M2 widened-match FAIL×4 exit1, M3 fade-hook-removed FAIL×13 exit1; restored copy green. Bench: bench/buildout228_bars_polish_2026-12-13.md. Awaiting orchestrator diff inspection + full harness + checkpoint commit. In-client fade look per family owed (incl. Forever).

## Next step
Orchestrator reconciles; operator copies + in-client fade check. Optional follow-up (separate lane): power-bar entry fade via one door call in power_bar.lua.

## Follow-up (orchestrator steer): power_bar fallback aligned
`pb.DEFAULT_HEIGHT` 14→15 in power_bar.lua (sole literal; all consumers already derive from it) + the two comments stating 14px. Pin derives the shipped default from the real config_presets.lua in a scratch sandbox (no second literal) and asserts DEFAULT_HEIGHT / height_for(nil) / fill fallback / bar+track layout heights against it; four hardcoded 14/12 pins re-pointed. power_bar_state PASS 444/0, appearance 416/0, luacheck 0/0. Mutation on /tmp copy: pristine PASS exit0; 15→14 ⇒ 7 FAILs exit1. Bench FOLLOW-UP section appended. Power-bar entry fade remains the one open residual.
