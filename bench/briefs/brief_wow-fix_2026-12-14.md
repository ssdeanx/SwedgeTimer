# Brief: WoW MCP audit fixes (single writer, 2026-12-14)

<user_request>
That works can you add that your docs, and then use it to audit current addon.  If we find anything that can be fixed, optimized and improved then we need to do a minor version update in toc, also will have to keep changelog and readme in sync
</user_request>

Caller context (orchestrator reconciliation, user's words win): you are the SINGLE writer for code+TOC fixes. CHANGELOG.md, README.md and whats_new.lua are orchestrator-owned — do NOT edit them. Evidence: bench/wow_audit_compat_2026-12-14.md, bench/wow_audit_linttoc_2026-12-14.md (read the F1/F2 sections of each first). Every site below was re-verified by the orchestrator against code + WoW MCP on 2026-12-14; re-check the quoted lines before editing and stop/report if a line does not match.

## Fixes (exact scope — nothing else)

1. **api.SetCVar wrapper (compat.lua) + main.lua call sites.** `wow_api_diff`: global `SetCVar` NOT AVAILABLE on all 4 indexed flavors; `C_CVar.SetCVar(name, value?)` -> success bool, callable everywhere. Add `api.SetCVar` in compat.lua near the other api probes: resolve `C_CVar.SetCVar` first, else legacy global via `rawget(_G, "SetCVar")`; pcall internally; return false if no function or pcall fails; return `success ~= false` (legacy global returns nothing). Then main.lua:3904-3905 and 3920-3921: replace `type(SetCVar) == "function"` guards + `pcall(SetCVar, ...)` with `api.SetCVar("showSwingTimer", "0")` / `"1"` (guard `api` and function type as surrounding code does).
2. **Item cooldown probe chain (compat.lua ~2370-2386).** `C_Item.GetItemCooldown`: NOT AVAILABLE on Mists + Vanilla (index). `C_Container.GetItemCooldown(itemID)` -> (startTime, duration, enable), documented on all 4 flavors. Insert a `C_Container` probe (rawget _G pattern like siblings) between the C_Item probe and the legacy-global fallback.
3. **Icon resolvers accept numeric FileDataID (stance_icon.lua, cast_bar.lua, alert_group.lua).** Compat returns `info.originalIconID` (number on modern clients) as the 3rd GetSpellInfo return; gates demanding `type(icon)=="string"` therefore never resolve/paint on Forever/mainline. Sites: stance_icon.lua picker gate (~:331), stance_icon.lua paint() texture gate (~:604), cast_bar.lua icon resolver (~:310), alert_group.lua proc-icon gate (~:215 — verify exact line yourself). Widen each to string|number, keeping every existing is_secret guard unchanged. Grep the three files for other spell-icon `type(...)=="string"` gates; widen only true spell-icon texture gates and list any extra found in your report (do not widen name/string-identity gates).
4. **UnitAttackSpeed third return (compat.lua ~1792).** Forever returns (main, off, ranged). Extend wrapper additively: capture 3rd return; existing secret contract unchanged (secret main/off -> nil); secret ranged -> return nil for the third value only. Do NOT touch swing_source.lua (it reads the raw global correctly by design) or callers.
5. **pcall hardening (compat.lua).** Wrap three unprotected probe calls, returning the existing unknown shapes on error: `api.IsSpellUsable` probe call -> (nil, nil); `api.GetSpellBaseCooldown` raw call -> (0, 0); `api.GetTalentInfo` C_SpecializationInfo branch call -> (nil, nil, nil, nil, 0). Match sibling pcall style in compat.lua.
6. **practice_ui.lua legacy branch (~408-413).** Remove the direct global `GetSpellTexture` fallback in spell_texture(); the `api.GetSpellInfo` icon path above it covers all flavors (compat always defines it). If a targeted suite fails only because its stub lacks an api.GetSpellInfo icon, fix the STUB (add GetSpellInfo returning an icon tuple), never restore the branch; note every stub touched.
7. **TOC + version.** SwedgeTimer.toc: `## OptDeps:` -> `## OptionalDeps:` (Blizzard ground truth; the validator's X-OptDeps suggestion is wrong, 0/360 Blizzard tocs). `## Version: "2.2.8"` -> `"2.3.0"`; main.lua `local version = "2.2.8"` -> `"2.3.0"`. Preserve LF line endings (toc is LF; verify after edit).

## Explicitly NOT in scope
Interface 50500->50504 (UNCONFIRMED, needs live Mists build), TOC backslash paths, SetTimerDuration, WHITE8X8 string form, OnUpdate notes, swing_source.lua, any other file.

## Validation (you run targeted suites only, report exact commands + exit codes)
- `lua5.1 tests/smoke.lua` (compat pins)
- the suite(s) covering stance icon (grep tests/ for stance), `cast_bar_state`, alert group suite, `practice_ui_state`, `practice_timeline_state`, `class_activation_state`, `dashboard_state` (hide-blizzard toggle)
- `luac5.1 -p` on every touched .lua
- If you add or change any test assertion: mutation-proof it on a copy under /tmp/opencode (invert the fix/assertion, show non-zero failure, then untouched passes) per AGENTS.md; quote both results.
- Never run full tests/run.sh (orchestrator-owned final gate).

## Deliverable
bench/wow_fix_2026-12-14.md: per-fix diff summary with file:line, extra icon gates found (if any), stub changes (if any), exact test commands + exit codes, mutation-proof evidence (if any). Plus desks/wow-fix/journal.md + done signal. If any fix site does not match the brief, stop on that fix, report it, and continue with the rest.
