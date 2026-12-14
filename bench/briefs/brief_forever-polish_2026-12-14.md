# Brief: Forever deep-polish audit (2026-12-14)

<user_request>
i want you to do a deeper audit, and deep polish for 2.2.9 for other parts of the addon, and focus on wow forever, Also for hunter the hawk should be in buff/procs icon group, and should work that way so its easier to keep track off.  Look for other classes that are missing important procs or buff durations that could be added.
</user_request>

Caller context (orchestrator interpretation, user's words win): READ-ONLY polish lane focused on WoW Forever paths. No code edits. Hawk/buff census is the sibling lane — do not duplicate it; you own code-quality/robustness of Forever execution.

Desk: forever-polish. Report: bench/forever_polish_2026-12-14.md (must not exist yet; supersede with pointer if it does).
First read: AGENTS.md WoW MCP subsection, bench/audit228_forever_smells_2026-12-13.md, bench/audit228_polish_functional_2026-12-13.md, bench/audit_forever_2026-12-10.md, bench/lessons.md tail. Do not re-report refuted/LEAVE items from those without new evidence.

## Scope (Forever execution paths only)
Files: swing_source.lua, weave_range.lua, cast_bar.lua, power_bar.lua, stance_icon.lua, aura_icons.lua, alert_group.lua, combo-points code in bars.lua/classes/rogue.lua/classes/druid.lua, forever_guide.lua gates, hud.lua Forever slot baking.
Hunt, each with quoted code + smallest fix:
1. Secret-regime leaks: arithmetic/comparison/table-index on possibly-secret values outside raw pass-throughs; is_secret guards missing or inverted; type() checks relied on for secret detection.
2. Freeze/lifecycle: widgets driven from hideable frames instead of never-hidden anchors; OnUpdate present but throttled wrong; events unregistered on family transitions.
3. Perf: per-frame allocations/string concat in Forever ticks (verify throttle in caller/callee before claiming); unbounded scans (40-index aura walks without nil break where the client semantics allow early exit — verify Forever C_UnitAuras iterator behavior via MCP forever + origin/forever AuraUtil before recommending).
4. Robustness: Forever-only probes without pcall where siblings pcall (mirror the 2.2.9 compat hardening pattern); nil-global direct calls in Forever branches.
5. Stale UNCONFIRMED comments in Forever paths that the WoW MCP forever index or origin/forever branch now settles — list comment corrections (evidence + exact file:line).
6. wow_lua_lint flavor=forever on the files above: report only findings NOT already documented as false positives in AGENTS.md/lessons, verified against code.

WoW MCP (Code Mode execute): search({query:"wow", namespace:"wow"}) once, then tools.wow.wow_api_search/wow_api_diff/wow_ui_grep/wow_lua_lint with flavor:"forever". wow-ui-source origin/forever via git show/grep in your shell; cite branch:path:line.

Deliverable: bench report + desks/forever-polish/journal.md + done signal. Ranked FIX/OPTIMIZE/IMPROVE/LEAVE with file:line, quoted code, evidence, smallest fix. Say explicitly what you checked and found clean. Validation owner: orchestrator.
Addendum (operator, 2026-12-14): actually CALL WoW MCP tools (flavor=forever)
and quote returns per finding; zero-hit results are quoted MCP-SILENT
negatives (orchestrator spot-check: Summon Hawk name/ids = 0 hits across
4494 Forever UI files — Forever-custom ids live in DB2). Hard constraint:
Forever focus, do not break other clients — every recommendation states
per-family impact and uses FOREVER gates / st.api wrappers / success-path-
identical hardening; MCP vanilla index is classic_era-sourced (Anniversary
ground truth = wow-ui-source classic_anniversary branch).
