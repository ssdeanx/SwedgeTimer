# Brief: WoW MCP audit — compat / API surface / secret handling (2026-12-14)

Desk: wow-compat. Report: bench/wow_audit_compat_2026-12-14.md (must not already exist; if it does, supersede with a pointer, never overwrite).

<user_request>
That works can you add that your docs, and then use it to audit current addon.  If we find anything that can be fixed, optimized and improved then we need to do a minor version update in toc, also will have to keep changelog and readme in sync
</user_request>

Caller context (orchestrator interpretation, user's words win): READ-ONLY audit lane. Do not edit addon code, TOC, tests, AGENTS.md, README or CHANGELOG — findings only. The orchestrator owns all fixes, the version bump and doc sync after reconciliation.

WoW MCP access (Code Mode): inside your execute tool, first run search({query: "wow", namespace: "wow", limit: 50}) to enumerate tools.wow.*, then call them as tools.wow.wow_api_diff({name}), tools.wow.wow_api_search({query, flavor}), tools.wow.wow_api_event_search({query, flavor}), tools.wow.wow_api_type_search({query, flavor}), tools.wow.wow_ui_grep({pattern, flavor, context}), tools.wow.wow_ui_read_file({path, flavor, startLine, endLine}), tools.wow.wow_lua_lint({path, flavor}), tools.wow.wow_toc_validate({path}), tools.wow.wow_file_search({query}), tools.wow.wow_atlas_search({query, flavor}), tools.wow.wow_api_stats(). Flavors: "mainline" | "mists" | "vanilla" | "forever". Run independent calls in Promise.allSettled batches inside ONE execute script and truncate long outputs yourself.
New AGENTS.md "WoW MCP" subsection (Research tooling) is the contract — read it first, plus desks/journal.md status and bench/lessons.md tail (bench-read). Do not re-derive settled facts (e.g. combo-point secret regime, swing payload cache behavior) without new evidence.

Deliverable: your bench report (below) + desks/<your-desk>/journal.md (worked on / current state / next step) + desks/<your-desk>/.signals/<timestamp>.json done-signal. Every finding: severity (FIX / OPTIMIZE / IMPROVE / LEAVE), file:line, quoted code, the WoW MCP evidence (flavor + tool + exact signature/payload/line), and the smallest fix if FIX/OPTIMIZE. Mark anything the index cannot confirm UNCONFIRMED with what evidence would close it. Rank findings; say explicitly if a scope is clean. Validation owner: orchestrator (reconciles and spot-checks cited lines; you run only your targeted wow_lua_lint/api calls, never bash tests/run.sh).

## Scope (read + wow-check only)
- compat.lua: every st.api.* wrapper. wow_api_diff each underlying global/namespace across mainline/mists/vanilla/forever; flag signature changes (lint already notes C_Spell.GetSpellInfo table-return at compat.lua:202 — verify the shim reads fields, not positionals), removals, and secretArguments mismatches vs actual call sites (tainted-context calls to AllowedWhenUntainted APIs).
- stance_icon.lua + aura paths (aura_icons.lua if it shares the reader): UnitAuraRaw eleven-value shape vs C_UnitAuras.GetAuraDataByIndex AuraData fields per flavor (wow_api_search + wow_ui_grep Blizzard aura UI code for how Blizzard reads fields in secret regime). Flag fields that no longer exist or are secret-restricted.
- Event registrations in main.lua / swing_source.lua / weave_range.lua / cast_bar.lua: wow_api_event_search payloads vs handler parameter use (PLAYER_SWING, PLAYER_SWING_RANGE_UPDATE, PLAYER_TARGET_SET_ATTACKING, CLEU). Verify IsEventValid/family gates still match wow_api_diff availability; flag any registration that is unguarded on a flavor where the event is invalid (RegisterEvent throws).
- swing_source.lua vs Forever Blizzard_SwingTimer.lua (wow_ui_read_file): EnableRangeCheck usage, nil range handling, PlayerSwingType values.
- power_bar.lua / cast_bar.lua secret-safe faces: confirm every API they call on possibly-secret values is AllowedWhenUntainted or raw pass-through per wow_api_search secretArguments.
Out of scope: lint/TOC/perf sweep (sibling lane), class rotations/spell ids, any code edits.
