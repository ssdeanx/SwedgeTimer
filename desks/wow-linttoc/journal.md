# Desk journal - wow-linttoc

Worked on:
- bench-read: brief bench/briefs/brief_wow-audit-linttoc_2026-12-14.md, AGENTS.md WoW MCP subsection, desks/journal.md Status, tail of bench/lessons.md.
- Enumerated WoW MCP catalog (29 tools); re-checked wow_api_stats / wow_data_status freshness.
- wow_lua_lint: all 49 root *.lua x vanilla/mainline/forever (147 runs). Verified every non-info finding against source.
- wow_toc_validate on SwedgeTimer.toc + inline control tests (OptDeps vs OptionalDeps).
- Targeted evidence: wow_api_diff (SetCVar, C_CVar.SetCVar, GetSpellTexture, C_Spell.GetSpellInfo, PLAYER_TARGET_SET_ATTACKING, PLAYER_SWING_RANGE_UPDATE), wow_api_search, wow_cvar_search (showSwingTimer x4 flavors), wow_file_search/icon_search (WHITE8X8 -> FileDataID 130871), wow_ui_grep/ui_read_file (Forever Blizzard_SwingTimer + CvarUtil, mainline OptionalDeps/backslash TOCs).
- Audited all 22 onupdate-string-alloc sites to their callees; texture inventory of bars/power_bar/cast_bar/alert_group/stance_icon.

Current state:
- Report filed: bench/wow_audit_linttoc_2026-12-14.md. Ranked: F1 FIX SetCVar global absent on Forever (main.lua:3904-3921, C_CVar.SetCVar is the documented form), F2 FIX toc ## OptDeps: -> ## OptionalDeps: (SwedgeTimer.toc:8; validator X-OptDeps suggestion rejected on Blizzard evidence), F3 IMPROVE/UNCONFIRMED Interface 50504 append candidate, F4 IMPROVE practice_ui GetSpellTexture dead branch. Everything else LEAVE: sole lint ERROR refuted (main.lua:1145 is the string "failed to load ("), event/CLEU warnings gated false positives, all 22 OnUpdate sites throttled/guarded, textures resolve, backslash + unlisted-Ace3 TOC warnings false positives vs Blizzard ground truth.
- No addon code, TOC, tests or docs edited (read-only boundary kept). tests/run.sh not run (orchestrator validation owner).

Next step:
- Orchestrator reconciles: apply F1 (+F2, +F3 if live-confirmed, +F4 optional), minor version bump 2.2.8 -> 2.3.0 with CHANGELOG/README sync, run harness. Open UNCONFIRMED items listed in report (in-client SetCVar probe, live Mists build, per-flavor 130871, macOS TOC load).
