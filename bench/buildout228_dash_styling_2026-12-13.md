# v2.2.8 build lane: dashboard styling upgrade + What's New popup (2026-12-13)

Lane: dash-styling (sole writer for its files). Baseline: HEAD `6905c3e`
(65/0 per dispatch). Spec: `bench/audit228_libanimate_taco_2026-12-13.md`
(Study C + ranked lanes ii/iii), guardrails in
`bench/libanimate_audit_2026-12-11.md`, census in
`bench/buildout228_dashboard_2026-12-13.md`. Deltas only — the study found
sliders already filled and headers already present; nothing pre-existing was
rebuilt. Diagnostics tab section untouched; no `option_tables.lua` widget
added (reduced-motion toggle lives in the dashboard Overview per study).

## Files changed (8)

| File | Change |
|---|---|
| `whats_new.lua` (NEW) | Embedded versioned release data + pure gate/login controller (`should_show`/`mark_seen`/`resolve_release`/`try_show`/`flush_pending`/`schedule_login`). WoW-free like `twist.lua`. |
| `SwedgeTimer.toc` | One line: `whats_new.lua` immediately before `dashboard.lua` (dashboard reads it at runtime; study iii1 placement). |
| `config.lua` | Profile defaults `animate_ui = true`, `show_whats_new = true` (:59-60) — see Deviation note. |
| `config_presets.lua` | `power_bar_costseg_enabled = true` in shared `ST.class_defaults` (:150); `hunter_pet_low_badge_enabled = true` in HUNTER defaults (:860). Both steer follow-throughs (below). |
| `main.lua` | Reduced-motion gate in `ST:animate_frame` + `ST:animate_ui_enabled` (:100-122); sanctioned `ST:animate_frame_stop` door (:148); `whats_new_popup_deps` helper; PEW schedule block (:2316), REGEN flush block (:2523), `/st whatsnew` slash branch (:4340). |
| `dashboard.lua` | Section-header helper + all 7 bare-header sites converted; slider StatusBar fill + numeric EditBox + wheel + right-click reset + modified dot; exit fade / tab crossfade / drag-stop; Overview Animate UI + Show What's New toggles; footer What's New button; What's New popup builder + `D.show_whats_new`/`hide_whats_new`. |
| `tests/dashboard_state.lua` | Mock extended (GetPoint/SetAlpha/GetWidth/SetStatusBar*/SetFrameLevel); whats_new chunk loaded; new §12 (~90 pins). |

### Deviation (labelled): profile defaults live in `config.lua`, not `config_presets.lua`

The brief listed `config_presets.lua` for `show_whats_new`/`animate_ui`, but
both keys are **profile-root** keys; `config_presets.lua` defines only the
per-class/hand default tables that `config.lua` wraps into
`ST.defaults.profile`. Shipping them from `config_presets.lua` would require
abusing the `['**']` class-defaults fallback (a plain top-level read on a
real AceDB profile triggers the `**` trap — config.lua's own warning). Study
iii3 also names `config.lua`. Orchestrator: move the two lines if the strict
file list wins; behaviour is identical either way (consumers are nil-safe).

## Item 1 — Section headers + descriptions (landed)

TacoTip pattern: `addSectionHeader` (`/home/sam/TacoTip-Gearscore-TBC/dashboard.lua:3150`):
22 px presence band + 4×16 accent pill + header text + rule. Ours: new shared
helper `create_section_header` (`dashboard.lua:450`) with the same geometry in
the crimson palette (band tint, `borderCrimson` pill, `borderSubtle` rule)
plus a one-line description under the band grouping the controls below.

Converted every bare `GameFontNormal` header site (7): HUD ability sections
×3 + `begin_section` styling sections ×3 (`dashboard.lua:2284,2390`, unchecked
scroll-height now adds `header_count * 30`), Bars Advanced Tuning + Global
Latency (`:1403,1548`, +42 scroll height), Class Settings (`:2968`, +21),
Design Layout + Practice (`:3105,3168`, +42). Descriptions are written from
the actual grouped controls (e.g. Main HUD Slots: "Cooldown icons shown on
the Main HUD strip."; Side HUDs: "Text, layout and spacing…"). Placers keep
their anchoring (anchor var now the desc FontString); the desc's 12 px inset
is compensated with `-12` x-offsets at the 14 affected placer sites so card
columns don't shift. No layout/order restructure beyond this.

**Stopped (labelled):** the optional tab-level title+description line
(TacoTip `createScrollCategory`). Every scroll-page builder lays out from
y=0, so a tab line would shift all builders — study marks it optional and
the brief forbids restructuring beyond header/description affordances.
Section descriptions carry the grouping instead.

## Item 2 — Slider progress bars (landed deltas, precise)

Current state found (study C3 confirmed): native `Slider` + manual texture
fill (`fill:SetWidth(track_w * frac)`, `track_w = w - 26`) + read-only value
FontString. Deltas landed inside `create_slider_card` (`dashboard.lua:490`)
only:

1. **StatusBar fill** replacing the texture strip: real `StatusBar` child
   with `SetMinMaxValues`/`SetStatusBarTexture`/`SetStatusBarColor`;
   `update_visual` now calls `fill:SetValue(snapped)` — the `w - 26`
   assumption is gone.
2. **Inline numeric EditBox** replacing the read-only value text: sanitising
   parse (digits/dot/minus kept, so `450 px`/`50%`/`0.15 s` round-trip),
   clamp+snap, commit on Enter, revert on Escape/focus-loss; `Sync` never
   overwrites a focused box (TacoTip HasFocus guard). `card.val_txt` alias
   kept for older pins.
3. **Wheel stepping** on the slider (`OnMouseWheel`, Shift = 5 steps).
4. **Right-click reset + modified dot**, wired only where a default is
   honestly known: new optional `default_v` parameter threaded through
   `tune_slider`, `glob_slider`, `style_slider` (their existing `fallback`,
   display-converted) and the 10 Bars-page direct sliders (literal getter
   fallbacks: 275/20/14/14/60/2/100/0/0/-120), plus the new class-slider
   `default` support (pet-low threshold, below). Remaining direct sliders
   (HUD/design/appearance/class-loop specs without a fallback field) have
   no reset handler and no dot — pinned as such; their EditBox/wheel/fill
   deltas apply everywhere. Tooltip gains a reset hint only when wired.

## Item 3 — Animations (landed)

All through `ST:animate_frame`/`ST:animate_frame_stop` only; alpha-only on
multi-anchor frames.

- **Reduced-motion gate (ii1):** `ST:animate_ui_enabled()` (`main.lua:100`)
  reads profile `animate_ui` via `rawget` (`~= false` = on; absent db/profile
  animates). `ST:animate_frame` returns false immediately when off — every
  caller unchanged (exit fades fall back to instant `Hide()`). Toggle:
  Overview "Animate UI" card (`dashboard.lua:3951`).
- **Stop door (ii2):** `ST:animate_frame_stop` (`main.lua:148`, pcall'd,
  nil-lib-safe), called from dashboard `OnDragStart`, popup drag start, and
  `D.show`/popup-show re-entry. TacoTip's unguarded exit callback
  (`Hide(); SetAlpha(1)`, their `:46-61`) deliberately **not** copied — our
  door Stop-restores before the caller's `onFinished` (study C1 rejection).
- **Dashboard exit fade (ii3):** `D.hide` (`dashboard.lua:4295`) reworked to
  `fadeOutDown` 0.16 s / distance 12 with `onFinished → Hide()`, instant
  fallback when the door returns false; header X and `D.toggle` route
  through it. Re-entry safety is double: `D.show` calls the Stop door and
  clears `_dash_hiding`, and the exit callback itself checks the flag, so a
  stale finish can never hide a re-shown frame. Esc (native UISpecialFrames
  hide) bypasses the fade by construction — noted as residual.
- **Tab crossfade (ii4):** `select_tab` fades the incoming page alpha-only
  `fadeIn` 0.15 after Show + scroll reset, skipped while the dashboard is
  hidden (frame `IsShown` guard). Pages are `SetAllPoints` — alpha-only is
  the safe class.

## Item 4 — What's New popup (landed)

Anatomy ported from TacoTip (`dashboard.lua:6033-6443` in their tree),
mapped per study C4:

- **Data** (`whats_new.lua`): `releases` newest-first
  `{version, date, headline, summary, items[{tag,title,desc}]}` — pending
  2.2.8 (8 items: dedupe/combo/consumables+racials/HUD core/dashboard+diag/
  styling+popup/family-probe, `pending=true`), shipped 2.2.7 (6 items from
  CHANGELOG `[2.2.7]` Added/Fixed headlines), 2.2.6 (3 items). Sources cited
  in the module header. `useful_lines`: `/st`, `/st options`, `/st whatsnew`,
  `/st diag` (copy hint), `/st design`, `/st practice`.
- **Gate:** profile keys `show_whats_new` (nil = on) +
  `whats_new_seen_version` (absent = unseen), reads via `rawget`. Version
  source `ST.addon_version`; `resolve_release` prefers the exact match (so
  pre-release 2.2.7 builds show the shipped notes; 2.2.8 shows automatically
  when the version bumps). Stamp-before-show. **Pinned semantics:**
  non-force respects toggle+seen; force (footer button / `/st whatsnew`)
  bypasses both and combat, per TacoTip `ShowWhatsNewPopup(force)`.
- **Trigger:** `PLAYER_ENTERING_WORLD` → guarded `schedule_login`
  (once-per-session latch, 2 s `C_Timer.After`); combat at fire time queues
  `ST._whats_new_pending` and `PLAYER_REGEN_ENABLED` flushes it (improvement
  over TacoTip's drop-to-next-login). All wrapped in `st.guard.run`
  (site `whats_new:login`) with pcall fallback — never throws into login.
- **UI** (`dashboard.lua:3346` builder, `:3579` show): lazy singleton
  `SwedgeTimerWhatsNewFrame` 660×540, `FULLSCREEN_DIALOG`, `UISpecialFrames`
  (Esc closes), header + version chips (click renders that release; pending
  labelled "in development"), hero headline/summary, pooled scrollable item
  cards (tag colours NEW crimson / UI-UX violet / FIX emerald / PERF amber),
  useful-info block, footer auto-show checkbox mirroring `show_whats_new` +
  Got It + Open Dashboard. Entrance `fadeInUp` 0.24/18, exit `fadeOutDown`
  0.16/14 + Hide via the door; drag start stops animation. No design-mode
  gate (study flags no conflict; the popup is a modal dialog, not a dragged
  HUD element). Manual reopen: footer "What's New" button (beside All
  Settings) and `/st whatsnew`; Overview "Show What's New" toggle
  (`dashboard.lua:3964`).

## Steer follow-throughs (orchestrator reconcile additions)

1. **Pet-low badge surface.** Preset `hunter_pet_low_badge_enabled = true`
   shipped in HUNTER defaults (`config_presets.lua:860`) with the
   default-on rationale (paints only at/below threshold). Works under both
   consumer semantics (`== true` today, `~= false` in the parallel flip).
   Dashboard: "Pet Low Warning" toggle in the hunter Class & Guide list
   beside BW/Frenzy (`dashboard.lua:2652`) + **"Pet Low Threshold" slider**
   (`:2810`): consumer `pet_low_threshold()` (`hunter_ui.lua:2073`) accepts
   only (0,1] (else 0.5), so the slider edits percent 5–90 step 5 with
   display conversion both ways, right-click reset to the 0.5 default.
   Threshold key stays unshipped (consumer nil→0.5; getter mirrors that).
   Generic class-slider loop gained optional `default`/`to_display`/
   `from_display` support (existing specs unaffected). `hunter_ui.lua`
   untouched.
2. **Power-bar cost segment surface.** Traced: `pb.costseg_enabled_for`
   (`power_bar.lua:255`) receives `state.class_db` =
   `ST:get_class_table()` (`power_bar.lua:685-687`) — the **per-class**
   profile table. Shipped `power_bar_costseg_enabled = true` in shared
   `ST.class_defaults` (`config_presets.lua:150`, beside the other power-bar
   keys) so all six classes materialize it; the existing `== true` gate
   works unchanged (preset true shows, dashboard false hides). Dashboard:
   "Spell Cost Segment" toggle in Bars & Power beside Power Bar Value Text
   (`dashboard.lua:1072`), getter mirroring `== true` exactly.
   `power_bar.lua` untouched.

## Tests & mutation evidence

Focused suites only (full `run.sh` is orchestrator-owned):

| Command | Result |
|---|---|
| `lua5.1 tests/dashboard_state.lua` | **620 checks, 0 failed, exit 0** |
| `lua5.1 tests/smoke.lua` | **251 checks, 0 failures, exit 0** |
| `lua5.1 tests/toc_check.lua` | **377 checks, 0 failures, exit 0** (whats_new.lua coverage + local-count guard pass) |
| `luacheck dashboard.lua whats_new.lua main.lua config.lua config_presets.lua tests/dashboard_state.lua` | **0 warnings / 0 errors** |
| `luac5.1 -p` (same files) | clean |

New §12 pins: whats_new data shape/tags/resolve; gate matrix (unseen/seen/
older/toggle-off/nil); controller (stamp-before-show, combat defer +
regen flush, force bypass, schedule latch + 2 s timer, missing-seam skip);
header bands+descriptions per tab (HUD 6, Bars 2, Class 1, Design 2);
slider StatusBar fill value/texture, EditBox commit/clamp/revert/focus
guard, wheel + Shift×5, reset-to-default, modified dot both ways, unwired
slider has no reset handler; animation lifecycle (show Stop-cancel, tab
fade target/duration, exit fade → finish hides, stale finish immunity,
drag-stop, hidden-frame guard, instant fallback with door absent); popup
E2E (lazy frame, gate stamp, UISpecialFrames, chips incl. pending render,
pool, useful block, footer checkbox write both ways, Got It, footer button,
Open Dashboard); Overview toggles round-trip both keys; steer pins
(pet-low toggle + threshold %-conversion/reset, costseg toggle mirroring
`== true`, both preset source pins); main.lua source pins (gate precedes
`pcall(LibAnimate.Animate`, rawget read, Stop door, PEW/REGEN/slash wiring).

Mutation proofs (isolated copy under `/tmp/opencode/dashmut/`, pristine
re-verified 620/0 first; scratch removed after; restored copy green):

| Mutation | Result |
|---|---|
| M1 version gate inverted (`== version` → `~= version` in `should_show`) | 12+ named FAILs (gate/login matrix), exit 1 |
| M2 reduced-motion gate removed (`if not self:animate_ui_enabled()` → `if false`) | `FAIL main door: reduced-motion gate runs before any LibAnimate call`, exit 1 |
| M3 exit-fade finish callback removed (`f:Hide()` deleted in `D.hide`) | `FAIL anim: exit onFinished hides the frame (no strand)` + guard pin, exit 1 |
| M4 pet-low preset flipped (`hunter_pet_low_badge_enabled = false`) | `FAIL steer pet-low: preset ships … = true`, exit 1 |
| M5 costseg preset flipped (`power_bar_costseg_enabled = false`) | `FAIL steer costseg: preset ships … = true`, exit 1 |

One real bug caught by the new pins pre-green: the EditBox sanitising parse
passed `string.gsub`'s second return (substitution count) into `tonumber`
as a base argument — parenthesised to truncate. Fixed in-tree.

## Residuals / UNVERIFIED (in-client probes remain)

Carried from study §UNVERIFIED, still open for this lane: **C1** restyled
header spacing vs placer gaps on HUD/Bars tabs (visual); **C2** popup
strata/Esc order over the dashboard (`FULLSCREEN_DIALOG` vs `DIALOG`);
**C4** `C_Timer.After(2)` login trigger on Forever vs classic (profile
readable at fire time); **C5** door behaviour if another addon registers a
newer LibAnimate. Lane-specific: slider thumb texture visibility over the
new StatusBar fill child (thumb layering is a client render question — the
sandbox can only pin the fill value); Esc close bypasses the exit fade
(native special-frame hide, by construction); previously-unwired direct
sliders (HUD/design/appearance/class specs without defaults) have
EditBox/wheel/fill but no right-click reset until a default is threaded;
the `animate_frame` reduced-motion gate is source-pinned + toggle-proven
here because this sandbox cannot load `main.lua` (a behavioral door pin
belongs in `tests/main_init_state.lua`, outside this lane's write scope);
pet-low styling/threshold consumer flip (`~= false`) is the parallel
left-group follow-up's edit, not this lane's.

**Verdict:** landed, focused-green (620/0 dashboard, 251/0 smoke, 377/0
toc_check, luacheck 0/0), mutation-proven (5/5 killed, pristine restored).
Full harness + checkpoint commits are the orchestrator's.

## FOLLOW-UP (2026-12-13, orchestrator steer): pandemic glow surface

Parallel aura-glow lane shipped the client-native pandemic border glow
gated on nil-safe `aura_icons_pandemic_glow` with no surface (same
unreachable pattern as pet-low/costseg). Traced before editing:

- **Consumer table:** `A.option_pandemic_glow(db)` (`aura_icons.lua:688-693`)
  reads `db.aura_icons_pandemic_glow ~= false`; its only caller passes
  `class_db(A.state.addon)` (`:1028`), where `class_db` resolves
  `ST:get_class_table()` — the **per-class profile table**. Correct preset
  home is therefore the shared `ST.class_defaults` aura block, not the
  profile root and not a per-class block.
- **`A.DEFAULTS` check:** preset-only is sufficient. `A.DEFAULTS`
  (`aura_icons.lua:113-120`) is consulted only as the non-table-db fallback
  for `option_enabled`/`option_debuffs` and the numeric clamps;
  `option_pandemic_glow` hardcodes `true` for a nil db and never reads
  `A.DEFAULTS`. The sync pins in `tests/aura_icons_state.lua:1937-1955`
  are explicit per-key checks for the six existing keys (no set-equality
  enumeration), so a preset-only key cannot drift-break them — verified
  green below. **Orchestrator note (optional follow-up, aura lane owns
  `aura_icons.lua`):** if symmetry is wanted, add `pandemic_glow = true`
  to `A.DEFAULTS` plus a pin — behaviour-neutral today either way.
- **Copy verified against shipped code:** class-colour 2 px border shown
  by the client only inside its carry-over window (`:1003-1014`); the
  absolute final-4s behaviour is the recoloured duration text curve.

Landed:

| File | Change |
|---|---|
| `config_presets.lua` | `aura_icons_pandemic_glow = true` in the aura block (:174), beside `aura_icons_grow` |
| `dashboard.lua` HUD specs | "Pandemic Border Glow" toggle after Target Debuffs Row; getter mirrors `~= false`; tip states the creation-time read (reload to re-apply) |
| `tests/dashboard_state.lua` §12 | Toggle exists, nil renders ON, click round-trips false→true; preset source pin |

Evidence: `dashboard_state` **627/0**, `appearance_defaults_state`
**416/0**, `aura_icons_state` **1753/0**, luacheck 0/0 on touched files.
Mutation M6 (preset flipped to `false` on `/tmp/opencode/dashmut2/` copy):
`FAIL steer pandemic: preset ships aura_icons_pandemic_glow = true …`,
627 checks 1 failed, exit 1; pristine copy 627/0 before and after, scratch
removed.

## FOLLOW-UP #2 (2026-12-13, orchestrator steer): hunter reminders surface

Parallel hunter-reminders lane (`bench/buildout228_hunter_reminders_2026-12-13.md`)
shipped the FEED + ammo badges nil-safe with no preset/dashboard surface.
Consumer validation verified in `hunter_ui.lua` before choosing ranges:

- Gates: `hunter_pet_feed_badge_enabled == false` hides (`:2337`),
  `hunter_ammo_badge_enabled == false` hides (`:2451`) — nil/true shows.
- Threshold: `ammo_low_threshold` (`:2409-2415`) accepts any number `>= 0`
  (floored); nil/NaN/negative → `AMMO_LOW_DEFAULT_THRESHOLD = 100` (`:168`).
  No upper bound. FEED paints only at happiness 1 (Mad); ammo counts a
  nil/secret read as hidden, never a fake 0 (`:2398-2404`).

Landed (beside the Pet Low controls in HUNTER defaults / Class & Guide):

| File | Change |
|---|---|
| `config_presets.lua` | `hunter_pet_feed_badge_enabled = true`, `hunter_ammo_badge_enabled = true`, `hunter_ammo_low_threshold = 100` in HUNTER defaults (after pet-low, with the default-on rationale comment) |
| `dashboard.lua` | "Pet Feed Warning" + "Ammo Badge" toggles after Pet Low Warning; "Ammo Low Threshold" slider 0–1000 step 10 (inside the consumer's accepted `>= 0` domain; `to_display` mirrors the consumer validation; right-click reset to 100 via the wired-default pattern) |
| `tests/dashboard_state.lua` §12 | Toggle round-trips + materialized-default ON renders; slider stored↔display round-trip (250/120), reset to 100, nil and invalid-negative display the 100 default, min/max domain pins; preset source pins + exactly-once (hunter-only) occurrence pins |

Evidence: `dashboard_state` **655/0**, `appearance_defaults_state`
**416/0**, luacheck 0/0 on touched files. Mutations on `/tmp/opencode/dashmut3/`
copy (pristine 655/0 first): M7 feed preset flipped `false` → 2 named FAILs,
exit 1; M8 threshold `100`→`60` → 2 named FAILs, exit 1; restored copy 655/0,
scratch removed. `hunter_ui.lua`/`compat.lua` untouched.

## REPAIR (2026-12-14, operator in-client bug): slider OnMouseButtonUp crash

**Symptom (WoW Forever, RC test):** `8x bad argument #2 to '?' (Usage:
self:SetScript(scriptTypeName [, script]))` at `dashboard.lua:650` in
`create_slider_card` (default-wired sliders only), aborting dashboard
creation on every `/st` toggle.

**Root cause (evidence first, all three branches grepped):**
"OnMouseButtonUp" is not a script name on any widget in any client.
`git grep OnMouseButtonUp` over `Interface/AddOns/` returns **zero hits**
on `origin/forever`, `origin/live`, and `classic_era` (and zero in the
generated APIDocumentation on all three). The real mouse-release handler
is `OnMouseUp(self, buttonName, isDown)`: XML `<OnMouseUp>` tags exist
throughout Forever FrameXML, and Blizzard Lua registers it via
`SetScript("OnMouseUp", function(button, mouseButtonName, _down) ...)`
(e.g. `Blizzard_DamageMeter/DamageMeterSessionWindow.lua:540` on
origin/forever). Creation order explains the trace: `OnValueChanged`
(:608) and `OnMouseWheel` (:639) register first and are legal on Slider,
so the fault lands exactly on the bogus name at :650 — and because the
throw aborts `create_slider_card`, every later registration on that card
(tooltips, `card.slider`, `Sync`) never ran either.

**Fix:** `sl:SetScript("OnMouseUp", function(_, button) ... end)`
(`dashboard.lua:655`). Safe by construction: a bare
`CreateFrame("Slider")` has no template script to clobber —
`UISliderTemplate` (origin/forever
`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:330`) declares no
`<Scripts>` block at all (drag/value are widget-native), and classic_era
shows the same absence. No HammerScript needed; gesture, defaults, and
tooltip text unchanged ("Right-click the slider to reset…").

**Same-hazard audit (every SetScript site, handler × widget):**
dashboard.lua — OnEnter/OnLeave (Button/Frame/Slider/EditBox/CheckButton
via `attach_tooltip`: generic frame scripts, legal; OnEnter on Slider
shipped since 2.2.6), OnClick (Button/CheckButton only), OnValueChanged
(Slider), EditBox trio + OnFocusGained (EditBox), OnMouseWheel (Slider —
proven legal in-client by the :650 fault line — and ScrollFrame),
OnDragStart/Stop (Frame), OnUpdate (Frame diag page): all legal.
`alert_group.lua` (:731 OnUpdate, :739 OnEvent on plain Frame driver)
and `cast_bar.lua` (:808 OnEvent, :825 OnUpdate on plain Frame): both
generic Frame scripts, legal — reported, not edited (other lanes).

**Mock hardening (the real lesson):** `tests/dashboard_state.lua`'s widget
mock now validates like the client — per-kind allowed-script sets
(Slider: OnValueChanged + generic frame mouse/show scripts, no OnClick,
no OnMouseButtonUp; regions accept none); `SetScript`/`HookScript`
raise `bad argument #2/#3` on invalid combos. Reset pins drive the legal
`OnMouseUp` surface; new fidelity pins assert the mock itself rejects
`OnMouseButtonUp` and `OnClick` on a Slider.

**Evidence:** `lua5.1 tests/dashboard_state.lua` **669/0** exit 0;
`tests/smoke.lua` **251/0**; luacheck 0/0 (dashboard.lua +
dashboard_state); `wowlua_ls check .` no errors/warnings. Mutations on
`/tmp/opencode/dashmut4/` copy (pristine 669/0): M9 fix reverted
(`OnMouseUp`→`OnMouseButtonUp`) → mock throws `bad argument #2 to
'SetScript' (invalid script name 'OnMouseButtonUp' for widget type
Slider)` with traceback through `create_slider_card → build_bars_page →
create_dashboard → show → toggle` — the operator's in-client trace,
reproduced offline — exit 1. M10b validation neutralized + old handler +
old drives restored (pre-repair world): dashboard builds and reset drives
pass silently through the permissive mock; the only failures are the two
mock-fidelity pins — proving the mock validation is the guard that catches
this class. Scratch removed; tree re-verified 669/0.
