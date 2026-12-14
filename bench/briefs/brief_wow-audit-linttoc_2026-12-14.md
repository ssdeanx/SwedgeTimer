# Brief: WoW MCP audit — lint / TOC / perf / UI assets (2026-12-14)

Desk: wow-linttoc. Report: bench/wow_audit_linttoc_2026-12-14.md (must not already exist; if it does, supersede with a pointer, never overwrite).

<user_request>
That works can you add that your docs, and then use it to audit current addon.  If we find anything that can be fixed, optimized and improved then we need to do a minor version update in toc, also will have to keep changelog and readme in sync
</user_request>

Caller context (orchestrator interpretation, user's words win): READ-ONLY audit lane. Do not edit addon code, TOC, tests, AGENTS.md, README or CHANGELOG — findings only. The orchestrator owns all fixes, the version bump and doc sync after reconciliation.

WoW MCP access (Code Mode): inside your execute tool, first run search({query: "wow", namespace: "wow", limit: 50}) to enumerate tools.wow.*, then call them as tools.wow.wow_api_diff({name}), tools.wow.wow_api_search({query, flavor}), tools.wow.wow_api_event_search({query, flavor}), tools.wow.wow_api_type_search({query, flavor}), tools.wow.wow_ui_grep({pattern, flavor, context}), tools.wow.wow_ui_read_file({path, flavor, startLine, endLine}), tools.wow.wow_lua_lint({path, flavor}), tools.wow.wow_toc_validate({path}), tools.wow.wow_file_search({query}), tools.wow.wow_atlas_search({query, flavor}), tools.wow.wow_api_stats(). Flavors: "mainline" | "mists" | "vanilla" | "forever". Run independent calls in Promise.allSettled batches inside ONE execute script and truncate long outputs yourself.
New AGENTS.md "WoW MCP" subsection (Research tooling) is the contract — read it first, plus desks/journal.md status and bench/lessons.md tail (bench-read). Do not re-derive settled facts (e.g. combo-point secret regime, swing payload cache behavior) without new evidence.

Deliverable: your bench report (below) + desks/<your-desk>/journal.md (worked on / current state / next step) + desks/<your-desk>/.signals/<timestamp>.json done-signal. Every finding: severity (FIX / OPTIMIZE / IMPROVE / LEAVE), file:line, quoted code, the WoW MCP evidence (flavor + tool + exact signature/payload/line), and the smallest fix if FIX/OPTIMIZE. Mark anything the index cannot confirm UNCONFIRMED with what evidence would close it. Rank findings; say explicitly if a scope is clean. Validation owner: orchestrator (reconciles and spot-checks cited lines; you run only your targeted wow_lua_lint/api calls, never bash tests/run.sh).

## Scope (read + wow-check only)
- wow_lua_lint every root *.lua file (exclude Libs/, docs/, tests/) under flavors vanilla, mainline, forever (mists only where a finding is flavor-specific). Collect errors/warnings only; verify each against the code (known false positives: IsEventValid-gated registrations, CLEU CombatLogGetCurrentEventInfo fallback). Trace the main.lua loadstring/load finding (lint: main.lua:1145) to its code and judge taint/publisher impact — or refute it with the quoted lines.
- OnUpdate/perf notes: for each onupdate-string-alloc or similar note, quote the handler and judge alloc-per-frame vs already-throttled; OPTIMIZE only with evidence of per-frame table/string creation on a hot path.
- wow_toc_validate on SwedgeTimer.toc: classify every finding (real / index-staleness / conflicts-with-repo-convention). Specifically judge: Interface 50500 vs known 50504, 120107 vs known 120105, "## OptDeps:" unrecognised, backslash paths on macOS claim. Check what Blizzard/other addons do if relevant via wow_ui_grep on .toc files — but recommend, do not decide, convention changes.
- Texture/icon references in bars.lua/power_bar.lua/cast_bar.lua/alert_group.lua/stance_icon.lua: wow_file_search each hardcoded path (WHITE8X8 etc.); flag any path with no FileDataID resolution or flavor divergence. Note whether numeric FileDataID form is safe across all 4 indexed flavors.
- Any SetCVar/GetCVar use in addon code: wow_cvar_search to confirm the CVar exists per flavor.
Out of scope: compat shim design / aura field contracts (sibling lane), class logic, any code edits.
