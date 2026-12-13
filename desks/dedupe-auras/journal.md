# dedupe-auras — Journal

## 2026-12-13 — Desk opened
- **Purpose:** Forever debuff-bar dedupe (bars OFF by default, aura rows own durations) + aura P1 ids + druid Rake/Mangle fixes, v2.2.8 BUILD lane. Sole writer for aura_icons/config_presets/config/druid + pinning suites.
- **Scope:** `aura_icons.lua`, `config_presets.lua`, `config.lua`, `classes/druid.lua`, pinned tests. Off-limits honoured (other classes, bars/hud/option_tables/compat/tocs/diag untouched). Full harness + commit stay orchestrator-owned.
- **Next step:** verify cites (done first), then implement A/B/C + tests + mutation proofs.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** (A) aura P1 ids with per-id cites — Death Mark 1325758 + talent 1316709 (precedent rationale), Prowl 9913, Righteous Fury 25780, JotC 21183 (comment reconciled to class 20 s, no Forever length asserted), Battle Shout 9-id union (brief's :6266 subset omits the Forever APL id 11551 — discrepancy reported), BUFF_MAX_DURATION 180→181 after verifying strict-> filter on origin/forever Blizzard_AuraContainerUtil.lua:157-163; A5 coverage added Rend 25208/47465 + FS 25457 only. (B) FOREVER_DEDUPED_BARS_OFF load-time conditional defaults (8 keys false on Forever, true classic) + ST.migrate_forever_debuff_bars_228 exact-match migration, chained into migrate_sizing_defaults_226 because the set_opts seam (option_tables.lua) is off-limits this lane — standalone lift shape filed in the bench report. Paladin jotc deliberately untouched (no shipped default, nil=off, saved true = player pick). (C) druid rake 9907→9904; Mangle paint-seam FOREVER gate (scan/guide intact).
- **Current state:** focused suites green in-tree — aura_icons 1090/0, appearance 353/0, druid 1817 PASS, warrior 2215, shaman 1105, bars 1353, druid_guide 95942, options_load 4006/0, toc_check 374/0, wiring_check 930/0, smoke 244/0; luacheck 0/0 on 9 touched files; luac clean. 6/6 mutation proofs killed on a /tmp/opencode copy, pristine re-verified (evidence table in bench report). Full run.sh NOT run (orchestrator-owned).
- **Next step:** orchestrator reconcile (focused re-run + full harness + diff inspect); operator in-client probes per bench report residuals (RF duration/paint, BS paint at cap, JotC Forever length, DM talent-record paint).
- **FILED:** optional set_opts lift of the migration call (option_tables.lua, 3-line shape in bench report); paladin forced-off gate would need off-limits classes/paladin.lua:3009 — recommend against (overrides deliberate picks).

## 2026-12-13 — [signal:done] dedupe-auras done
- 9 files changed (aura_icons/config_presets/config/druid + 5 suites); bench/buildout228_dedupe_auras_2026-12-13.md carries cites, decisions, mutation evidence, residuals. FILED: set_opts lift (optional), in-client duration/paint probes.
