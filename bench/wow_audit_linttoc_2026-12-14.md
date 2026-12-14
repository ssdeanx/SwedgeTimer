# WoW MCP audit - lint / TOC / perf / UI assets (2026-12-14)

Desk: wow-linttoc. Brief: bench/briefs/brief_wow-audit-linttoc_2026-12-14.md.
Scope: READ-ONLY. No addon code, TOC, tests, AGENTS.md, README or CHANGELOG edits by this desk; orchestrator owns all fixes, the version bump and doc sync. tests/run.sh was NOT run (validation owner: orchestrator).
Method: catalog enumerated via search({query:"wow", namespace:"wow"}) = 29 tools. wow_api_stats / wow_data_status re-checked: Retail index Gethe/wow-ui-source@live synced 2026-11-20, Mists @classic synced 2026-10-26, Classic Era @classic_era synced 2026-11-02, Forever @forever synced 2026-11-20; file index 178,450 interface files / 37,617 icons synced 2026-12-14; atlas built Retail + Forever only. wow_lua_lint run on all 49 root *.lua files (Libs/, docs/, tests/ and classes/ excluded per brief wording) x flavors vanilla, mainline, forever = 147 runs. Every non-info finding verified against source lines below.
Addon version audited: SwedgeTimer.toc ## Version: "2.2.8", Interface line 1: 11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001.

## Totals (147 lint runs)

- vanilla: 1 error, 10 warnings, 28 notes. mainline: 1 error, 12 warnings, 28 notes. forever: 1 error, 11 warnings, 28 notes.
- The single error in every flavor is the same main.lua:1145 loadstring-in-addon finding - REFUTED, see F5.
- 31 of 49 root files are completely clean on all three flavors. bars.lua is lint-clean on all three (its handlers are .onupdate functions, not SetScript literals, so the OnUpdate heuristic never sees them).
- Rule counts per flavor (identical unless noted): onupdate-string-alloc 22, combat-log-getcombatloginfo 9, global-frame-name 4, event/unknown 1 vanilla / 2 mainline / 1 forever, api/signature-changed 1 (compat.lua:202), api/moved-to-namespace 1 mainline+forever only (practice_ui.lua:409), frame-strata-tooltip 1 (practice_ui.lua:2651), loadstring-in-addon 1 (refuted).

## Ranked findings

### F1 - FIX - Forever hide-Blizzard-swing-timer CVar leg calls the absent global SetCVar (main.lua:3904-3905, 3920-3921)

Code (main.lua, ST:apply_blizzard_swing_timer_visibility, FOREVER-only gate at :3896):
    if type(SetCVar) == "function" then
        pcall(SetCVar, "showSwingTimer", "0")        -- :3904-3905 (hide leg)
    ...
    if type(SetCVar) == "function" then
        pcall(SetCVar, "showSwingTimer", "1")        -- :3920-3921 (restore leg)
This is the only SetCVar/GetCVar/C_CVar use in the addon tree (grep over root + classes, excl. Libs/docs/tests).
WoW MCP evidence:
- wow_api_diff(SetCVar): NOT AVAILABLE on Retail, Mists, Vanilla AND Forever; "Moved into a namespace on retail: C_CVar.SetCVar".
- wow_api_diff(C_CVar.SetCVar): callable + documented on all four flavors.
- wow_api_search(SetCVar, forever): first result is the documented signature success = C_CVar.SetCVar(name, value?) (CVarScripts, secretArguments: NotAllowed); same for mainline and vanilla (vanilla adds optional scriptCVar arg).
- wow_cvar_search(showSwingTimer, forever): CVar exists - "Whether the swing timer is visible", default 0, category Game, presented in settings as ENABLE_SWING_TIMER. wow_cvar_search(mainline): exists (runtime-registered, ENABLE_SWING_TIMER). wow_cvar_search(vanilla) and (mists): no match - irrelevant here because the code is FOREVER-gated (:3896 if st.family ~= "FOREVER" then return end).
- Blizzard Forever ground truth (wow_ui_grep C_CVar.SetCVar, forever; 22 matches): Blizzard's own code sets CVars via C_CVar.SetCVar, e.g. Interface/AddOns/Blizzard_SharedXMLBase/CvarUtil.lua:11-13 return C_CVar.SetCVar(name, ...). And Forever Blizzard_SwingTimer.lua:1 local SHOW_SWING_TIMER_CVAR = "showSwingTimer"; :14 SetCVarCachable; :21 RegisterCallback(SHOW_SWING_TIMER_CVAR, OnShowSwingTimerCVarChanged); :52-64 UpdateSharedEventRegistration unregisters SHARED_EVENTS + PLAYER_SWING when the CVar is false.
Impact: the type(SetCVar)=="function" guard silently skips both legs on Forever. The frame Hide()/Show() loop (:3907-3927) still runs, but the CVar never flips, so Blizzard's manager never unregisters its events and can repaint/re-show its frames on its next UpdateFrameState - the one-shot Hide() is not durable, and the restore leg likewise never re-arms Blizzard. The known side effect named at :3929-3931 (CVar callback disabling C_SwingTimer.EnableRangeCheck) is already compensated by ensure_swing_range_checks() called unconditionally at :3931, so that part is safe either way.
Smallest fix (orchestrator's call on placement): resolve the setter once - prefer C_CVar.SetCVar, fall back to the legacy global SetCVar - e.g. a local set_cvar = (C_CVar and C_CVar.SetCVar) or SetCVar style probe at the :3904/:3920 sites, keeping the existing pcall. Per AGENTS.md cross-client rule the cleaner home is a compat.lua api wrapper (st.api), but the in-place two-site probe is the smallest diff. Check tests for pins on the literal SetCVar string before editing.
UNCONFIRMED residue: runtime presence was not probed in-client. Evidence that closes it: on Forever, /run print(SetCVar, C_CVar and C_CVar.SetCVar). Index evidence (diff NOT AVAILABLE x4 + Blizzard's own C_CVar usage) is strong; severity FIX.

### F2 - FIX - TOC directive ## OptDeps: is not recognised; correct form is ## OptionalDeps: (SwedgeTimer.toc:8)

Code: SwedgeTimer.toc:8  ## OptDeps: Ace3, LibSharedMedia-3.0, LibStub, RGX-Framework
WoW MCP evidence:
- wow_toc_validate(SwedgeTimer.toc): line 8 warning "## OptDeps:" is not a directive the client recognises, so it is ignored; suggested replacement ## X-OptDeps:.
- wow_ui_grep(OptionalDeps, mainline, ext toc): 5 Blizzard matches - e.g. Blizzard_FriendsFrame.toc:4 "## OptionalDeps: Blizzard_GlueStubs, Blizzard_ActionBar, ..."; Blizzard_RecentAllies.toc:5; Blizzard_RecruitAFriend.toc:4; Blizzard_SocialUI.toc:4; Blizzard_StoreUI.toc:9.
- wow_ui_grep(X-OptDeps, mainline, ext toc): 0 matches across 360 Blizzard tocs. The validator suggestion would rename a dead directive to an inert metadata tag - reject it.
- Control experiment: wow_toc_validate on an inline toc with ## OptionalDeps: Ace3 returns "No issues found"; the same toc with ## OptDeps: reproduces the warning.
Impact: low today (Ace3/LSM/LibStub/RGX are vendored and file-listed first in the TOC, so load order does not depend on the directive), but the declared optional-dependency intent is currently dead text.
Smallest fix: rename toc:8 to ## OptionalDeps: Ace3, LibSharedMedia-3.0, LibStub, RGX-Framework. One word, no behaviour change beyond the client honouring the directive. Severity FIX (trivial) - bundle with F1 in the version bump.

### F3 - IMPROVE (UNCONFIRMED live build) - Interface 50500 behind the index-known Mists build 50504 (SwedgeTimer.toc:1)

wow_toc_validate: "Interface 50500 is behind the current Mists of Pandaria Classic build (50504). The addon still loads, but shows as out of date in the addon list."
Context: Mists is a UI-only, not-supported-client flavor here (TESTING.md:394-395; toc_check pin at tests/toc_check.lua:370-374 lists 50500). The Mists index was synced 2026-10-26, so 50504 may be a PTR/later build rather than the live one - UNCONFIRMED.
Smallest safe change if the orchestrator confirms live Mists is 50504: APPEND 50504 alongside 50500 (mirrors the existing dual-Retail pattern 120107, 120105), requiring the toc_check pin + README.md:106,249 + TESTING.md sync in the same bump. Do not replace 50500 (older Mists clients still match it). Evidence that closes it: the Interface number of the live Mists client (e.g. /run print(GetBuildInfo())).
Companion judgement - 120107 vs known 120105: LEAVE, index staleness. wow_toc_validate says 120107 is newer than the Retail build this server knows (120105), expected if targeting PTR/beta. But 120107 was added deliberately in 2.2.4 (CHANGELOG.md:154 "updates the Retail Midnight Interface target from 120100 to 120107"), is pinned in tests/toc_check.lua:374 and used as the realistic Retail pin in tests/smoke.lua:323-336, and wow_data_status reports the Retail atlas build as 12.1.7 - a 12.1.7 client exists beyond the validator metadata. Downgrading to the validator number would break intended targeting. Keep both 120107 and 120105.

### F4 - IMPROVE - practice_ui.lua:408-413 legacy global GetSpellTexture fallback branch (dead on mainline/forever)

Code: if GetSpellTexture then local icon = GetSpellTexture(spell_id) ... end, reached only after the api.GetSpellInfo icon path at :402-406 returns nothing.
WoW MCP evidence: wow_api_diff(GetSpellTexture): NOT AVAILABLE Retail + Forever, callable global on Mists + Vanilla; wow_api_search(GetSpellTexture, forever): namespaced form iconID, originalIconID = C_Spell.GetSpellTexture(spellIdentifier). Lint flags it only on mainline+forever (api/moved-to-namespace), matching the diff.
Judgement: harmless (guarded, second in chain, first path serves modern clients), but it is a direct cross-client API call outside st.api, against the AGENTS.md compat rule, and its helpful cases are already covered by api.GetSpellInfo. Smallest fix: delete the branch, or route it through a compat wrapper if a Vanilla/Mists case without the api path is ever demonstrated. Severity IMPROVE (low); bundle optional.

### F5 - LEAVE (refuted) - the sole lint ERROR, main.lua:1145 loadstring-in-addon, is a string-literal false positive

Lint (all 3 flavors): 1145:81 error loadstring-in-addon "loadstring/load runs arbitrary Lua... routinely rejected by CurseForge... compiled chunk is tainted."
Source at main.lua:1145 is:
    self:Print("SwedgeTimer: the " .. tostring(class) .. " class module failed to load ("
Column 81 lands inside the string literal on the substring "load (" ("...failed to load ("). There is no loadstring or load() call: a tree grep for loadstring / load( over all addon lua (excl. Libs/docs/tests) returns only comments and this same Print line. Taint/publisher impact: none - no chunk is compiled anywhere in the addon. Optional cosmetic fix: reword the message so the substring disappears (check test pins on the string first). Severity LEAVE.

### F6 - LEAVE (known false positive, gated) - event/unknown warnings, main.lua:1023 and :1026

main.lua:1018-1027: PLAYER_TARGET_SET_ATTACKING registers only if (not st.is_mainline) and IsEventValid probe passes; PLAYER_SWING_RANGE_UPDATE registers only inside C_EventUtils.IsEventValid(...) == true gate at :1025.
wow_api_diff confirms the lint is correctly flavor-specific and the gates necessary: PLAYER_TARGET_SET_ATTACKING NOT AVAILABLE Retail/Forever, valid Mists/Vanilla; PLAYER_SWING_RANGE_UPDATE valid ONLY on Forever (wow_api_event_search forever: payload swingType, isInRange, checksRange). Hence vanilla flags only :1026, mainline flags both, forever flags only :1023 - exactly the un-gateable-by-linter shape AGENTS.md documents. Severity LEAVE.

### F7 - LEAVE (known false positive) - 9 combat-log-getcombatloginfo warnings per flavor, all handlers already read CombatLogGetCurrentEventInfo()

Sites: main.lua:1070 (registration, gated not st.is_mainline at :1069-1071), main.lua:1619 (handler signature), main.lua:1627 (recursive fallback self:COMBAT_LOG_EVENT_UNFILTERED(event, api.CombatLogGetCurrentEventInfo()) when select("#",...)==0 at :1626); enemy_swing.lua:657 (is_event_valid gate), :667 (driver_events table), :683 (OnEvent dispatch) - handler on_combat_log_event() reads pack(st.api.CombatLogGetCurrentEventInfo()) at enemy_swing.lua:609, behind family_supported + feature checks at :598-608; hud.lua:808 (OnEvent dispatch), :819 (IsEventValid probe), :827 (pcall RegisterEvent) - handler at hud.lua:454 unpacks api.CombatLogGetCurrentEventInfo() directly. Every site is the documented AGENTS.md false-positive class. Severity LEAVE.

### F8 - LEAVE (already handled) - compat.lua:202 api/signature-changed info

Lint notes C_Spell.GetSpellInfo returns a SpellInfo table since 11.0. compat.lua:201-207 already reads the table (info.name, info.originalIconID, info.castTime, info.minRange, info.maxRange, info.spellID) and re-presents the classic tuple; api.GetSpellInfo at :209-214 does the same under pcall. Also wow_api_diff(C_Spell.GetSpellInfo): callable on all four flavors. Severity LEAVE. (Sibling compat lane owns the iconID vs originalIconID choice; not this desk's scope.)

### F9 - LEAVE (no OPTIMIZE evidence) - 22 onupdate-string-alloc infos, every site throttled, guarded or a SetScript-nil line

Per brief rule, OPTIMIZE requires evidence of per-frame table/string creation on a hot path. None found; categorised:
(a) Accumulator-throttled in the wrapper (work runs at poll interval, not per frame): alert_group.lua:731 (poll_elapsed < POLL_INTERVAL 0.1 return at :732-735); cast_bar.lua:825 (same shape :826-831); class_tools_hud.lua:1690 (update_elapsed < TICK :1691-1695); utility_hud.lua:1765 (same :1766-1771); designmode.lua:348 (acc < TICK :350-352); power_bar.lua:1005 (accumulator < pb.gate_interval :1006-1009); stance_icon.lua:765 (failsafe 1.0s :766-770); weave_range.lua:700 (counter < wr.gate_interval :701-705).
(b) Throttled inside the callee: hud.lua:854 -> HUD.on_update update_counter < TICK guard at hud.lua:2097-2101 before any work; rotationtext.lua:587 -> RT.on_update same guard at rotationtext.lua:513-517; nextaction_ui.lua:449 -> ui.update UPDATE_INTERVAL gate at nextaction_ui.lua:865-886, and the per-frame animate() (:291) is pure arithmetic + SetAlpha only when a fade element actually changes - no allocation; practice_ui.lua:2409 -> ui.tick returns unless ui.active and throttles compute to UPDATE_INTERVAL (only the result-fade runs per frame, by design, for a smooth fade); hunter_ui.lua:397 -> ui.poll/tick_once: apply_melee_stack is compare-only idempotent by its own comment (hunter_ui.lua:408-412) and ui.update runs only when the ranged tick is not live.
(c) Per-frame by necessity, change-guarded inside: main.lua:1242 -> bars.lua onupdate_common: bar texts format() only when the rounded value changes (bars.lua:2014-2024 caches _last_speed_str/_last_timer_str), spark decoration cached (:1410-1428), class-hook site string cached (:1562-1567); enemy_swing.lua:421 -> on_update runs only while shown (frame Hide()d at build :422, OnUpdate stops on hidden frames), string.format only when the remaining tenth changes (:489-492 enemy_swing), SetWidth/SetTexCoord per frame is the fill itself; practice_ui.lua:4231 playhead_draw early-outs hidden/inactive/paused (:4378-4391), ruler string.format only when entry.sec changes (:4495-4499), the one table (sequence) only on rotation change (:4447); dashboard.lua:4211 diag pane: stamp text only on second change (:4214-4219), rebuild_diag throttled to DIAG_PANE_INTERVAL (:4235-4239), early-outs for auto off / wrong tab / hidden / edit focus; designmode.lua:533 drag_tick runs only during an active design-mode drag.
(d) Linter false triggers on handler REMOVAL lines: designmode.lua:540 and :1185, hunter_ui.lua:456, power_bar.lua:817 are all SetScript("OnUpdate", nil).
Severity LEAVE for all 22, identically on all flavors. No OPTIMIZE finding in this scope.

### F10 - LEAVE - global-frame-name infos x4, all names addon-prefixed

dashboard.lua:531 "SwedgeTimerDashSlider" .. slider_seq; dashboard.lua:3400 "SwedgeTimerWhatsNewFrame"; dashboard.lua:3700 "SwedgeTimerDashboard"; swing_source.lua:529 "SwedgeTimer_SwingSourceFrame". Every name carries the SwedgeTimer prefix the lint asks for; collision risk nil. Severity LEAVE.

### F11 - LEAVE - practice_ui.lua:2651 frame-strata-tooltip info is a deliberate modal capture

f:SetFrameStrata("TOOLTIP") at :2651 on a fullscreen keyboard-capture overlay (SetAllPoints(UIParent) + EnableMouse(true) at :2650-2652). A key-capture surface must sit above dialogs while it exists. Severity LEAVE.

### F12 - LEAVE - texture/icon references in bars.lua, power_bar.lua, cast_bar.lua, alert_group.lua, stance_icon.lua all resolve

Hardcoded paths found (complete inventory): Interface\Buttons\WHITE8X8 at bars.lua:60 (CLIENT_WHITE_PIXEL), bars.lua:190, bars.lua:202 (fallback branch only, SetColorTexture preferred), power_bar.lua:127 (pb.STATUS_BAR_TEXTURE, used :920/:937), cast_bar.lua:128 (CB.STATUS_BAR_TEXTURE, used :519/:910), alert_group.lua:652; the uppercase variant Interface\BUTTONS\WHITE8X8 at main.lua:659 (LSM border registration, outside the five files but same asset).
Evidence: wow_file_search(WHITE8X8) and wow_file_search(full path) both resolve interface/buttons/white8x8.blp to FileDataID 130871, texture path "interface\buttons\white8x8", Lua tex:SetTexture(130871). No flavor divergence evidence exists; the path form is also what every current callsite uses, so there is no change to make.
Numeric FileDataID form (130871) across flavors: UNCONFIRMED from this toolset - wow_file_search takes no flavor argument (single global listfile index), and wow_ui_grep(130871 / WHITE8X8, forever) returns 0 matches across Blizzard Forever UI, which is inconclusive (Blizzard code need not spell the ID). Evidence that closes it: in-client texture probe per flavor, or a per-flavor file index. Recommendation: keep the string path; do not convert on this evidence.
Everything else in the five files is dynamic and carries no hardcoded-path risk: bars statusbar textures go through fetch_statusbar_texture (bars.lua:62-75) key -> "Minimalist" fallback (registered main.lua:687 from Media\Textures\Minimalist.tga, file verified on disk) -> CLIENT_WHITE_PIXEL; cast_bar.lua:604 and alert_group.lua:390 SetTexture(icon) and stance_icon.lua:610 SetTexture(texture) receive runtime API icon IDs. Addon media spot-checked on disk: Media/Textures/Minimalist.tga, Media/StatusBar/Wglass.tga (main.lua:697), Media/Fonts/Expressway.ttf + Lato-Regular/Bold (main.lua:678-685), Logo.tga (toc IconTexture) all exist. alert_group.lua:95 Media\Sounds\pop.ogg: the repo ships these under root Sounds/ and the client copy maps Sounds/ -> Media/Sounds/ - already-documented known layout trap (bench/audit228_polish_release_2026-12-13.md:263-298), not a new finding. Severity LEAVE.

### F13 - TOC backslash paths: classify validator warning as false-positive vs Blizzard ground truth; LEAVE per repo convention

wow_toc_validate warns on 25 backslash file lines (14-39 libs, 84-89 classes) claiming macOS failure. Blizzard's own mainline TOCs use backslashes throughout: wow_ui_read_file(Blizzard_FriendsFrame.toc, mainline) lines 9-28 are paths like [Family]\FriendsListConstants.lua, and wow_ui_grep(.lua, mainline, ext toc) shows the same shape in Blizzard_AccessibilityTemplates, Blizzard_ActionBar and others. Per AGENTS.md, its backslash warnings conflict with this repo convention and must not drive a mass conversion without an in-client macOS proof and an operator call. Recommend: no change. Severity LEAVE. (Vanilla UI source is not synced on this server - wow_ui_grep vanilla errors - so this evidence is mainline-only; UNCONFIRMED for vanilla TOC style, irrelevant to the recommendation.)

### F14 - LEAVE - TOC validator "unlisted Ace3 files" infos are XML-include false positives

The validator tails ~40 info lines (libs/aceaddon-3.0/aceaddon-3.0.lua etc. "exists but is not listed in the .toc, so it never loads"). Those files load through their XMLs listed in the TOC, e.g. Libs/AceAddon-3.0/AceAddon-3.0.xml contains <Script file="AceAddon-3.0.lua"/>; same pattern for AceConfig/AceConsole/AceDB/AceEvent/AceGUI XMLs at toc:32-39. The validator does not follow XML includes. Severity LEAVE.

## Clean scopes (explicit)

- Lint errors: none real (sole error refuted, F5). 31/49 root files clean on all flavors; bars.lua clean.
- OnUpdate/perf: no OPTIMIZE-grade evidence anywhere in scope (F9).
- Textures in the five scoped files: every hardcoded path resolves (F12).
- SetCVar/GetCVar: exactly one CVar used (showSwingTimer), existing where the FOREVER gate runs (F1); the defect is the setter API form, not the CVar name.

## Missing knowledge (UNCONFIRMED, with closing evidence)

1. Runtime SetCVar presence on Forever (F1): close with in-client /run print(SetCVar, C_CVar and C_CVar.SetCVar) on Forever.
2. Live Mists Interface number is 50504 (F3): close with GetBuildInfo() on the live Mists client.
3. FileDataID 130871 carriage on classic/forever flavors (F12): close with a per-flavor in-client texture probe; toolset file index is flavorless.
4. macOS backslash TOC loading (F13): close only with an in-client macOS load test; Blizzard mainline TOCs suggest the validator claim is wrong.
5. Vanilla/Mists Blizzard UI source is not synced on the WoW MCP server (wow_ui_grep vanilla errors), so vanilla-side Blizzard TOC/API usage beyond wow_api_diff cross-checks is UNVERIFIED here; orchestrator git show on wow-ui-source branches remains the path.
6. Scope limit: classes/*.lua were not linted (brief says root *.lua). If the orchestrator wants the same treatment there, it is a follow-up run, not covered by this report.

## Version-bump recommendation (orchestrator owns execution)

F1 + F2 are real, small fixes; F3 (if live-confirmed) and F4 are bundleable. That meets the user_request condition ("if we find anything that can be fixed... minor version update in toc, keep changelog and readme in sync"): recommend the orchestrator bump minor (2.2.8 -> 2.3.0 in SwedgeTimer.toc ## Version and main.lua version, plus the dashboard fallback/whats_new furniture per the established release checklist), add CHANGELOG entry, sync README, and run tests/run.sh as validation owner. This desk made no edits.
