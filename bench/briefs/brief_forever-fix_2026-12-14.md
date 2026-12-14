# Brief: Forever deep-polish implementation for 2.2.9 (single writer, 2026-12-14)

<user_request>
i want you to do a deeper audit, and deep polish for 2.2.9 for other parts of the addon, and focus on wow forever, Also for hunter the hawk should be in buff/procs icon group, and should work that way so its easier to keep track off.  Look for other classes that are missing important procs or buff durations that could be added.
</user_request>
<user_request>
summon hawk not aspect...
</user_request>
<user_request>
and it needs to be guarded since its a talent.  Also u can use wow mcp for aura/spell ids i believe.
</user_request>
<user_request>
and i meant need to use wow mcp to check ids, so we arent missing anything.
</user_request>
<user_request>
the other subagent can use that info also we are focusing on wow forever, so dont break other clients
</user_request>

Caller context (orchestrator reconciliation — read the two bench reports first: bench/forever_census_2026-12-14.md sections 1.3/2/5 and bench/forever_polish_2026-12-14.md F1-F6; every site below was spot-verified by the orchestrator 2026-12-14). You are the SINGLE writer for code+tests. CHANGELOG.md/README.md/whats_new.lua are orchestrator-owned — do NOT edit them. Hard constraint: Forever focus, no classic breakage — every change must be Forever-gated, additive via st.api, or success-path-identical on other families (state per-family impact in your report). Preserve each file's existing line endings.

## A. Summon Hawk badge (aura_icons.lua, classes/hunter.lua) — headline
DB2 verdict (census §1.1): cast ranks apply NO self aura; 1293248 is a creature summon; no aura id can ever paint a hawk count. 1221416 is Enchanted Flare (2 s proc), mislabeled in-tree.
1. A.BUFFS.HUNTER: REMOVE dead ids 1293241, 1293525, 1293526, 1293527, 1293248. Keep 1221416, fix its comment to Enchanted Flare triggered (2 s proc, DB2).
2. Talent guard (hard requirement): helper probing api.is_spell_known_state (compat.lua ~332) over ladder newest-first {1293527,1293526,1293525,1293241}; guard passes ONLY on known==true; not_known AND unknown both fail closed. Cache the result (probe at init/first badge update; comment the respec-needs-reload caveat). Hunter-class only.
3. Badge painter: replace always-hide A.update_hawk_badge (aura_icons.lua ~1816) with a real painter: hidden when guard fails, not hunter, CTH unavailable, or count==0 (CTH.get_active_hawks, class_tools_hud.lua ~419). Shows count text + soonest-expiry seconds, gold border at count==2 (mirror utility_hud.lua ~1188 colors), icon via api.GetSpellInfo(1293527) accepting string|number non-secret (2.2.9 widening); no icon -> hide (fail-closed). Create the badge frame following this file's existing creation patterns (state.hawk_badge is nil today; A.HAWK_BADGE_NAME exists ~185), pcall-guarded like siblings. Seat it in the buff-row band (leftmost slot) by following the existing band/layout variables in sync_layout — do not invent a new layout system; report the anchor you used and any geometry-pin impact.
4. classes/hunter.lua ~549: fill summon_hawk_ids = {1293527,1293526,1293525,1293241}; rewrite its provenance comment truthfully: DB2 wowf 1.60.1.71091 verified ranks (no self aura, 18 s guardian), MCP-silent (Forever-custom), in-client probe pending. Sniper Shot block untouched.

## B. Aura id adds (aura_icons.lua lists, house comment style with duration)
- A1 PALADIN BUFFS += 407788 (Avenging Wrath Forever, 20 s)
- A2 DRUID BUFFS += 408024 (Survival Instincts Forever, 20 s)
- A3 WARRIOR BUFFS += 402913 (Enraged Regeneration, 10 s)
- A4 HUNTER DEBUFFS += 1242634 (Counterattack landed, 5 s)
- A6 DRUID DEBUFFS += 414684, 414687, 414689 (Sunfire, 12 s)
- B1 HUNTER BUFFS += 415320 (Flanking Strike, 10 s)
- B3 PALADIN BUFFS += 425600 (Horn of Lordaeron, 120 s)
- B4 WARRIOR LONG_BUFFS += 403215 (Commanding Shout, 300 s)
(A5 DemRoar 99 already present — orchestrator verified aura_icons.lua:450; do not duplicate.)

## C. Polish fixes (bench/forever_polish_2026-12-14.md F1-F6, orchestrator-verified)
- F1 power_bar.lua: route the event handler through pb.poll(ST) (replace raw pb.update(ST) ~:890); make quarantine RECOVERABLE weave_range-style (driver stays armed, backoff window fields pb.quarantine_until/pb.quarantine_streak, skip body while quarantined, keep last paint — mirror weave_range.lua poll ~1005-1055; do NOT SetScript nil, do NOT hide at quarantine). Keep diag stamp fields (last_tick_at/failures/quarantined/last_error) semantics tests/pin at tests/power_bar_state.lua:1074+ rely on; update those pins to recoverable semantics.
- F2 bars.lua combo factory: latch paint_readable (same mode+n+style) and paint_unknown (already unknown), latch MUST clear on style switch (set_style repaint path) — include style in the latch key or clear before the repaint calls. paint_raw stays unlatched (restricted compare raises). Verify glow handling in paint_readable before latching.
- F3 swing_source.lua: reorder the two can_access-before-type sites (~:288 read_equipped_speed, ~:432 on_weapon_slot_changed) to type-first short-circuit, mirroring :370. Preserve each site's full condition meaning.
- F4: pcall C_EventUtils.IsEventValid at swing_source.lua:67 helper, power_bar.lua:852, hud.lua:819 (hud's local utils is rawget C_EventUtils — verify in code), throw -> not-valid, mirroring cast_bar.lua:794. Geometry reads (weave_range GetTop/GetBottom inside pcall'd poll, pb anchor reads): LEAVE, one-line rationale in report.
- F5: hud.lua spell_icon (~250): return icon only when string|number and not api.is_secret(icon) (guard api/is_secret shapes as siblings do). alert_group.lua resolve_icon entry.icon branch: secret-check before return (keep string|number acceptance from 2.2.9).
- F6: swing_source.lua header (~:5) + drifted Blizzard cites: rewrite the _Mainline TOC claim to the swing-lib-gate truth (SwedgeTimer.toc gate lines), and correct cites ONLY after verifying ranges yourself via MCP wow_ui_read_file flavor=forever Blizzard_SwingTimer.lua (lane reports OnEvent 142-169, GetEquippedSwingDuration 192-201, ResetSwingTimerForEquippedWeapon 327-334, EnableRangeCheck 403, isInRange==false 421-422) plus body cites ~:269/:400/:534 where drifted. Text-only.

## Out of scope
B2/B5/B6/B7/B8 census items, all UNCONFIRMED candidates, probes P1-P4, hud unit_guid classic item, cast_bar apply_color, geometry pcall sites in F4.

## Tests (targeted only — never full tests/run.sh; orchestrator owns final gate)
Run each, report exact commands + exit codes:
lua5.1 tests/smoke.lua; tests/aura_icons_state.lua; tests/class_tools_hud_state.lua; tests/hunter_state.lua; tests/power_bar_state.lua; tests/alert_group_state.lua; tests/combo_points_state.lua; tests/dashboard_state.lua; tests/swing_source_state.lua; tests/stance_icon_state.lua (sanity, untouched surface guard).
New/updated pins required: badge guard fail-closed + count display (stub CTH + spell-known states per file patterns), dead hawk ids absent + 1221416 present, A1-A4/A6/B1/B3/B4 id presence in correct lists, summon_hawk_ids ladder pin (tests/hunter_state.lua ~1022 — sniper empty pin stays), F1 quarantine-recovery pin update, F2 latch pin if harness supports call counting.
MUTATION PROOFS on /tmp/opencode copies for: badge guard pin (invert guard -> red), one id-presence pin (delete id -> red), F1 recovery pin (restore permanent quarantine -> red). Quote mutant exit + real exit per AGENTS.md. luac5.1 -p on every touched .lua.

## Deliverable
bench/forever_fix_2026-12-14.md: per-item diff summary file:line, badge anchor + guard design as built, per-family impact per item, test commands/exits, mutation evidence. desks/forever-fix/journal.md + done signal. If a cited line does not match, stop on that item and report.