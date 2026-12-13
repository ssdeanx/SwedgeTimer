# v2.2.8 build lane: diagnostics pane + diag hardening (2026-12-13)

Operator order: "Also make sure dashboard has a diag part that will show live print
out of diagnostics that i can copy. While working on that also go over the
diagnostic and look for any weaknesses it might have and things it needs to track
better, This should be truly enterprise grade."
Caller interpretation (labelled): (1) dashboard Diagnostics tab gets a LIVE,
COPYABLE diagnostics printout; (2) audit diag.lua for weaknesses/missing tracking
and harden it. Enterprise grade = single-source output, secret-safe, throttled,
pinned by tests with mutation proofs.

Baseline read first per brief: `bench/buildout228_dashboard_2026-12-13.md`
(Diagnostics inventory + seams), `diag.lua` in full (was 1573 lines),
`bench/audit228_synthesis_2026-12-13.md` (§5–§7), `bench/audit228_forever_smells_2026-12-13.md`,
tail of `desks/journal.md`. Pre-change focused baselines: diag_state 434/0,
dashboard_state 459/0, options_load_state 4140/0 (all exit 0).

## Files changed (4, all in write scope)

| File | Change |
|---|---|
| `diag.lua` | Single-source `diag.collect_lines(self, verbose)` builder (report() now prints it verbatim); 6 new verbose sections (runtime/hud/auras/combo/utility/migration); hardening: `read()` accepts userdata frames, secret-safe renderers (window/left, swing wire, ticks, quarantine, ids icon/cast, power type/value), guide_state rawget (no phantom AceDB rows); cap 88 → 96 |
| `dashboard.lua` | Diagnostics tab ONLY: FontString replaced by scrollable multiline EditBox pane + Copy button + Auto-refresh checkbox (default ON) + last-updated stamp + 0.5 s gated OnUpdate throttle (`D.DIAG_PANE_INTERVAL`); `build_diag_text` unchanged (its pre-existing `collect_lines` call now resolves) |
| `tests/diag_state.lua` | 434 → 497 checks: count/index pins re-cut for the 6 new lines; §18 single-source + new-section exact pins; §19 secret hardening; §20 rawget/userdata |
| `tests/dashboard_state.lua` | 459 → 483 checks: EditBox/CheckButton/ScrollFrame stubs; diag-pane pins (sentinel single-source, throttle, hidden/paused/focused gates, copy focus+highlight, forced refresh, stamp, Print-to-Chat route) |

Off-limits honoured: `option_tables.lua`, all consumer modules, `compat.lua`,
`config*.lua`, `Libs/`, `*.toc`, `tests/run.sh` untouched (read-only trace only).
No git ops; full `run.sh` not run (orchestrator-owned).

## Audit inventory (pre-change diag.lua)

Builder: `diag.report(self, verbose)` built ~16 lines/sections inline under
per-line pcall and printed via `print_line` (sink → global print → `st.utils.print_msg`
fallback, F3). No `collect_lines` existed anywhere in product code.

Chat paths: login — main.lua init calls `st.diag.report(self)` (one line);
`/st diag` — `ST:open_menu("diag")` (main.lua:4206-4212) calls
`st.diag.report(self, true)` then `self:print_runtime_diag()` (main.lua:4025-4164).

Dashboard path (pre-change): `D.build_diag_text` (dashboard.lua:820) = 2-line header
+ `ST.build_runtime_diag_lines(ST)` if present + `st.diag.collect_lines(ST, true)` if
present, into a non-selectable FontString, refreshed only on RefreshAll/button.
**Both machine sections were dead in-game**: neither function existed on the live
objects (grep: only the dashboard call sites + a test stub at
tests/dashboard_state.lua:188). The in-client pane showed the 2-line header only.

Every verbose line and its producer (pre-change; tokens all preserved):

| # | Line (token head) | Producer (writer) | Reader |
|---|---|---|---|
| 1 | `family= iface= version= engine= lrc= lcd= ldb= guides=` | compat family detect; main `addon_version`/`swing_engine`/init flags; LibStub libs; `st.ldb`; `ST.<CLASS>.guide` + profile `nextaction_enabled` | diag config_line (+ lrc3 `C_EventUtils.IsEventValid` probe) |
| 2 | `flags stl_ready= llm_ready= lrc_ready= lrc_unavailable= deadline= init= wire= rngcache= tgtchg= rgx=` | main init_libs + 5 s deadline; `swing_wire_counts` (ST:note_swing_wire); `swing_range_cache_hits`/`target_change_refreshes` (main range cache); `api._rgx_aura_state` (compat RGX seam) | diag flags_line |
| 3 | `modules practice= hud= rotation= design= providers=n/6` | TOC-loaded UI modules; 6 guide providers | diag modules_line |
| 4 | `ticks on= mainhand= offhand= ranged= cpu=` | diag.wrap_onupdate via main OnUpdate hook, gated by profile `diag_tick_counters` | diag ticks_line |
| 5 | `secrets api= restrictions= cd= aura= power= stats= cast=` | `C_Secrets` predicates (Mainline) | diag secrets_line |
| 6 | `bar <hand> built= shown= why= gate= active= win= left= src= alpha= tick= start= speed= ends_at= now= progress= full= paused= dead= vf_width= fill= pos= anchor= queue=` | hand frames + state tables; main gate helpers (`hand_visibility_needs_activity`/`hand_is_in_use`/`hand_activity_window`), receipt fields (note_hand_activity), `hide_reason` (note_hand_hide_reason); profile hand rows; hunter queue flags | diag bar_line per owned hand |
| 7 | `power ready= anchor= anchor_shown= shown= width= height= type= token= value= fraction= why=` | power_bar frame + `pb.last_state` (pb.update/pb.resolve); live `st.api` power reads | diag power_line |
| 8 | `quarantine total= sites=` | `self.bar_hook_errors` (guard.lua) | diag quarantine_line |
| 9 | `gcd present= attempts= probe_throw= probe_secret= sink_ok= sink_refused= no_sink= object= latched= underlay= lgc_*` | `self.gcd_diag` (bars note_gcd_diag), `self.gcd.gcd_object`, visuals `gcd_cooldown_obj`, profile `show_gcd_underlay`, LibGlobalCooldown `gcd_diag` | diag gcd_line |
| 10 | (main only) `diag runtime swing_engine=… bar_hook_errors=… callback_errors=… hud_cleu_register_errors=… paladin_lcd_register_errors=… rf_* proj= exp= bcc= swing_<hand>= swing_last= weave…` + swing_source line + Forever MISSING-spell lines | main print_runtime_diag counters; hud.lua `cleu_register_errors`; paladin `lcd_register_errors`; weave_range `diagnostic_text`; swing_source `diagnostic_text` | printed, never collectable |
| 11 | `ids <id> name=/icon=/cast=/known=` or `=UNRESOLVED` (67 ids) | `st.api.GetSpellInfo` / `is_spell_known` | diag ids_lines |
| 12 | `errors none/not observed/[i]=…` | diag.error_ring via seterrorhandler chain (main install/uninstall) | diag error_lines |

## Weaknesses found → fixed

| # | Weakness | Evidence | Fix (this lane) |
|---|---|---|---|
| W1 | Dashboard Modules section dead in-game: `st.diag.collect_lines` did not exist; guarded call silently skipped | dashboard.lua:839 call vs zero definitions tree-wide | Implemented `diag.collect_lines` as THE builder; dashboard call now resolves; report() prints it verbatim |
| W2 | Dashboard Runtime section dead in-game: `ST.build_runtime_diag_lines` absent (main only prints) | dashboard.lua:829 call vs zero definitions; main.lua:4025 print-only | Diag `runtime` section mirrors main's token set from the same counters (secret-hardened); exact single-source parity residual R1 (main.lua producer) |
| W3 | `read()` rejected userdata → every real WoW frame read (bar built/shown/tick/alpha/live anchor, power geometry, gcd latched) degraded to nil/"?" in-game while table fixtures passed | diag.lua read() `type(root)~="table"` gate; WoW frames are userdata | `read()` accepts userdata (still pcall'd); gcd visuals gate `type=="table"` → nil check; pinned with a newproxy userdata frame (§20) |
| W4 | Secret-unsafe renderers raised on the client and cost their whole line: `window_text` format, `window_left_text` arithmetic, `swing_count` `%d`, `ticks_site_value` tostring, `ticks_cpu_value` addition, quarantine tostring + sort compares, ids icon/cast tostring, power_live_text tostring/division on secret type/value | code trace vs §15 secret contract; power/gcd/counter paths already guarded as precedent | Per-field "?" degradation via `is_secret_value` before any format/concat/arithmetic; pinned §19 (sentinel + probe) |
| W5 | guide_state plain-indexed the AceDB profile → a missing class row was CREATED by the report (print-only violation; the module header promises no writes) | Libs/AceDB-3.0 '**' __index creates rows; profile_hand already rawgets for this reason | guide_state rawgets the class row; pinned with an AceDB-shaped counting metatable (§20) |
| W6 | Pane not copyable, not live, not scrollable: FontString (unselectable), refresh only on dashboard interactions, long output clipped | dashboard inventory (buildout228_dashboard §Diagnostics) | EditBox pane: scrollable, Copy (focus+select-all), Auto-refresh throttle, stamp (below) |
| W7 | Cap arithmetic: 6 new sections push worst case 86 → 92 > old cap 88 | line census | Cap 88 → 96 with updated arithmetic comment; count pins re-cut 79 → 85 |
| W8 | ids_lines indexed `st.api` directly (hostile metatable → section throw) | diag.lua ids_lines | Reads via pcall'd `read()` |
| W9 | (kept, noted) Wire receipts exist twice in shipped output: flags `wire=mh:a/b/c,…` and runtime `swing_mainhand=a/b/c`. Both are operator-facing token history (TESTING.md era) — preserved byte-identical rather than "deduplicated" | main.lua:4098-4107 vs diag flags | No token removed; grouping wart documented here |
| W10 | Build cost: ids section = 67 GetSpellInfo probes per build. Uncached by design (known-state changes on spell learn; a stale cache would lie). Bounded by the pane throttle (≤2 builds/s, only while visible) | ids_lines census | Documented; no cache added |

Back-compat: every pre-existing token/line is byte-identical (HEALTHY_LINE exact pin,
flags/modules/ticks/secrets/power/quarantine/gcd/bar exact pins all still pass —
the only reds during development were the intentional +6 count/index shifts).
TESTING.md tokens (`family= engine= lrc=fallback secrets ids`) unchanged.

## New lines (token, producer cite, why)

All six sit after `gcd`, before `ids`; each is pcall-wrapped by the builder and
degrades to `<name>=error` on a throw (shipped sections keep their
`<name> unavailable` wording). Every scalar passes safe_token/secret renderers first.

| Line | Tokens | Producer (file:line) | Why |
|---|---|---|---|
| `runtime swing_engine= bar_hook_errors= callback_errors= hud_cleu_register_errors= paladin_lcd_register_errors= rf_failures= rf_disabled= rf_disabled_after_failures= rf_heartbeat_errors= proj= exp= bcc= swing_mainhand/offhand/ranged= swing_last= [weave diagnostic_text] [weave_hunter=retired…]` | mirrors main.lua:4025-4134 token-for-token (engine names map 4031-4037; counters 4038-4084; proj/exp/bcc 4088-4090; wire 4094-4107; swing_last 4108-4118; weave 4122-4134) | The pane could not show the runtime receipts at all (W2) — the Forever/engine questions operators paste most |
| `hud icons=<n> spec=?` | `st.hud.icons` count (hud.lua:751,771); Forever spec resolved at hud.lua:703-707 but stored nowhere | Creation receipt: proves the frozen slot list exists and its size; spec=? honestly until R2 |
| `auras class= buffs= debuffs= cap= buffcap= race=` | `st.aura_icons` BUFFS/DEBUFFS (aura_icons.lua:245+), `state.lists` merged (1512,1578), `MAX_FRAMES=16` (126), `BUFF_MAX_DURATION=181` (134), `state.race_tokens` (1513) | Audit §3/§6: list sizes/cap/race gating were invisible; 16-cap crowding questions need counts |
| `combo class= enabled= style= widget= shown= unknown=` (rogue+druid; `combo na` otherwise) | resolver `ST.<CLASS>.combo_points_enabled(db)` (classes/rogue.lua:1737, classes/druid.lua:1703) or same rawget tri-state replayed; `self.combo_points_widget` frame fields `combo_style`/`combo_unknown` (bars.lua:2630-2632), `IsShown` | 2.2.8 combo systems had no diag face: style/restricted-unknown now attributable in one paste |
| `utility class= slots= cons_resolved= cons_skeleton= racial_resolved= racial_skeleton= race=gated:<sig>\|fallback built=` | `UH.consumable_items_for` seam (utility_hud.lua:329; #items>0 resolved), `UH.get_slots` merged list (687) racial `skeleton` flags (380), `UH.race_signature` (434), `UH.built_race_signature` (468) | Consumable skeleton-vs-resolved + racial gating mode were unobservable; §5 UNVERIFIED race probes now answerable from one paste |
| `migration debuffbars228=yes\|no\|?` | profile latch rawget (config.lua:627 flag constant, 653 read, 668 write) | The Forever debuff-bar dedupe latch: pending vs latched must be distinguishable in a report |

No speculative lines: hud spec, combo restricted-mode, and both race-rebuild counts
have no readable producer today — they are residuals R2–R5, not "?"-forever tokens
(spec=? is the one deliberate placeholder marking the missing store).

## Pane semantics (dashboard.lua Diagnostics tab)

- Surface: ScrollFrame + multiline EditBox (`GameFontHighlightSmall` font object when
  exposed) inside the existing box; content height grows with line count so the wheel
  scrolls the full report. Help line in-pane: "Copy selects all text here - press
  Ctrl+C to copy it (WoW has no clipboard API)."
- Copy button: `EditBox:SetFocus()` + `HighlightText(0, #text)`; OnFocusGained also
  selects all. Plain caveat: WoW has no clipboard API — the client's Ctrl+C over the
  highlight is the copy path (stated in-pane and in the button tooltip).
- Refresh button: immediate rebuild (works while paused). Print to Chat:
  unchanged `open_menu("diag")` route.
- Auto-refresh checkbox: default ON; uncheck = pause (stamp shows `(paused)`).
  Throttle: the page frame's OnUpdate accumulates elapsed and rebuilds at most every
  `D.DIAG_PANE_INTERVAL` (0.5 s), only when auto on, `active_tab == "diag"`, the
  dashboard frame is shown, and the EditBox is not focused (a rebuild under the caret
  would destroy the user's selection — blur/edit first, or pause). The stamp
  ("updated Ns ago") rewrites only when the displayed second changes.
- Zero-cost-when-hidden: the tick is the page's own OnUpdate, which the client never
  fires while the page/dashboard is hidden; the in-handler guards make that true in
  the sandbox too (pinned). Deviation note: no pre-existing dashboard tick seam
  exists (RefreshAll is interaction-driven; the dashboard frame has no OnUpdate), so
  the gated page script is the cheapest honest hook — it is not a new always-on timer:
  no frames, timers or events exist beyond the dashboard's own lifetime.
- Guarding: rebuilds run via `st.guard.run(cur, "dashboard:diag_pane", …)` when the
  guard module is present, else pcall — pane errors can never break the dashboard.
- Single-source: pane text = `D.build_diag_text(cur)` = header + runtime-if-present +
  `collect_lines` output; chat = `collect_lines` via `diag.report` (+ main's runtime
  print, R1). Pinned both sides (diag §18 verbatim equality; dashboard sentinel).

## Tests & mutation evidence (focused only; no run.sh)

Commands (repo root): `lua5.1 tests/diag_state.lua`, `lua5.1 tests/dashboard_state.lua`,
`lua5.1 tests/options_load_state.lua`; `luacheck` + `luac5.1 -p` on the 4 touched files.

| Run | Result |
|---|---|
| `lua5.1 tests/diag_state.lua` (pristine) | **PASS (497 checks), exit 0** |
| `lua5.1 tests/dashboard_state.lua` (pristine) | **483 checks, 0 failed, exit 0** |
| `lua5.1 tests/options_load_state.lua` (pristine, pre- and post-lane) | **4140 checks, 0 failed, exit 0** — the parallel option_tables repair lane caused no red here; no dashboard collateral |
| `luacheck diag.lua dashboard.lua tests/diag_state.lua tests/dashboard_state.lua` | **0 warnings / 0 errors** |
| `luac5.1 -p` (same 4) | clean |

Mutation proofs (tree copy sans `.git`/`docs`/`Media`/`Libs` under
`/tmp/opencode/diagmut/`; pristine copy re-verified 497/0 + 483/0 first; scratch
removed after; restored copy re-verified green after each):

| Mutation | FAIL output (verbatim headlines) | Exit |
|---|---|---|
| M1 throttle interval → 0 (`D.DIAG_PANE_INTERVAL = 0`) | `FAIL diag-pane throttle: two sub-interval ticks rebuild nothing (got 2, want 0)`; `…crossing 0.5s rebuilds exactly once (got 3, want 1)`; `…the interval re-arms after a rebuild (got 5, want 1)` — 483 checks, 4 failed | 1 |
| M2 section pcall removed (utility called directly in builder) | `FAIL section throw: the section degrades to its =error token (got nil, want SwedgeTimer diag: utility=error)` + builder-continues/ids pins — 497 checks, 3 failed | 1 |
| M3 divergent formatter (build_diag_text swaps collect_lines for a literal line) | `FAIL diag-pane: the EditBox holds the collect_lines builder output verbatim` — 483 checks, 1 failed | 1 |

## Residuals — producer hooks needed in off-limits files (exact shapes)

- **R1 (main.lua) — exact runtime single-source.** Add
  `function ST:build_runtime_diag_lines()` returning the `parts` table assembled at
  main.lua:4026-4134 (engine names through weave/hunter tokens, in order), and make
  `ST:print_runtime_diag()` print `"diag runtime " .. table.concat(parts, " ")` from
  it. Dashboard already consumes that name (dashboard.lua:834). Then DELETE diag's
  `runtime_line` section (else the pane double-prints runtime tokens) and fold the
  swing_source line (main.lua:4136-4142) + Forever spell-resolution lines
  (4143-4163) into the same table for full pane/chat parity.
- **R2 (hud.lua) — creation spec store.** In `HUD.create` beside hud.lua:705-707:
  `HUD.created_spec = hud_spec` (Forever branch; nil elsewhere). Diag then renders
  `spec=` via safe_token(read(hud_module,"created_spec"), "?") instead of the
  placeholder.
- **R3 (bars.lua combo factory) — mode/restricted exposure.** Beside the existing
  frame field writes (bars.lua:2498-2499, 2522-2524, 2563-2564) set
  `frame.combo_mode = state.mode` ("unknown"|"readable"|"raw") and
  `frame.combo_restricted = state.restricted == true`. Diag combo line then gains
  `mode=`/`restricted=` tokens (today a restricted raw read is indistinguishable
  from a readable one; only `unknown=` reads out).
- **R4 (aura_icons.lua) — race-rebuild counter.** Initialise `race_rebuilds = 0` in
  `A.state` (aura_icons.lua:202) and increment
  `A.state.race_rebuilds = A.state.race_rebuilds + 1` on the successful path of
  `rebuild_lists_for_race` before its `return true` (aura_icons.lua:1531). Diag then
  gains `rebuilds=` on the auras line.
- **R5 (utility_hud.lua) — race-rebuild counter.** Initialise beside
  `UH.built_race_signature` (utility_hud.lua:468) and increment
  `UH.race_rebuilds = (UH.race_rebuilds or 0) + 1` next to the
  `UH.built_race_signature = sig` assignment in `maybe_rebuild_for_race`
  (utility_hud.lua:1583). Diag then gains `rebuilds=` on the utility line.
- **UNVERIFIED (in-client only):** EditBox rendering/scroll/focus behaviour and the
  Ctrl+C clipboard capture on each client family (sandbox proves the call contract,
  not the pixels); `read()` userdata acceptance against real frame metatables
  (sandbox pin uses newproxy); pane build cost at 0.5 s with the 67-probe ids section
  on low-end machines (bounded to ≤2 builds/s while visible by design).

**Verdict:** landed, focused-green (497 diag + 483 dashboard + 4140 options,
luacheck 0/0), mutation-proven (throttle/pcall/single-source). One builder feeds chat
and pane; six 2.2.8 sections report live state; the formatter's secret paths and
print-only profile reads are hardened; five exact producer residuals are filed for
their owning lanes.
