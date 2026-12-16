# SwedgeTimer v2.3.0 — systems visual/UX audit (2026-12-15)

Read-only audit. No product code changed. Scope files grepped fresh:
`dashboard.lua`, `practice_ui.lua`, `practice*.lua`, `hud.lua`,
`utility_hud.lua`, `class_tools_hud.lua`, `aura_icons.lua`,
`alert_group.lua`, `designmode.lua`, `whats_new.lua`, `hunter_ui.lua`,
`bars.lua`, `cast_bar.lua`, `power_bar.lua`, `config_presets.lua`,
`option_tables.lua`, `forever_guide.lua`, `classes/*.lua`,
`Libs/LibGraph-2.0`. Plan cross-checked:
`bench/plan_v230_2026-12-15.md` §4/§5/§7. Family priority: Forever first;
Era/Anniversary impact noted per item.

## 0. Evidence state (honest)

- **Baseline re-run this audit (second pass, tree incl. the post-first-draft
  `bars.lua` 21:43 edit):** `bash tests/run.sh` → **67 steps, 1 failed** —
  `tests/options_load_state.lua` (ROGUE panel/defaults: "class key profile"
  widget + defaults block, 2 failed checks of 4218). `luacheck .` inside the
  gate: **0 warnings / 0 errors in 120 files**. So the brief's "67/0 predates
  final hunter/badge edits" baseline does **not** hold on the current tree:
  the one red step is a Rogue options/defaults pin (rogue lane's scope, not
  systems; no product code was touched by this audit). Systems-relevant
  suites in the same run PASS (dashboard, practice_ui, power_bar, cast_bar,
  combo_points, stance_icon, alert_group, toc_check, wiring_check among
  them; only `options_load_state` failed). An earlier draft of this file
  claimed a fresh 67/0 — **refuted and retracted here**.
- **WoW MCP: NOT connected.** `tool_search` for a WoW/MCP capability
  returned no matches (available sources are boardstate/bot_forge/browser/
  computer_use/council/desktop_ui/heartbeat2/image_gen/omh/session_search/
  teammates/terminal/todo/tts/video — no game client). Nothing in this
  audit claims in-client observation. Every "verify in client" item below
  is an owed probe, not a result.
- **Ground truth used instead:** `/home/sam/wow-ui-source` git branches
  `origin/forever` (1.60.1.71309, `e52e9b10a`) and
  `origin/classic_anniversary` (2.5.6.71321, `2e3408291`), checked out at
  detached `eac30af59` (1.60.1.70790). Caveat that matters for §3:
  wow-ui-source is FrameXML/Lua/XML only — binary `.tga` assets live in
  CASC and are **not** in the repo, so texture existence can only be
  proven by *reference*, never by file presence.

## Verdict summary

| # | Item | Verdict |
|---|------|---------|
| S1 | Landed Practice-behind-window fix (panel/timeline/stats DIALOG + raise-on-show + badge inherit + dashboard hide-then-open) | **Verified as landed** (§1). Two residual paths remain (AceConfig entry points, hunter/warrior reports) — P1/P2. |
| C1 | Dashboard per-ability icon cards (Main/Utility/Class Tools) | Exist and gate the exact consumer keys (§2). Forever Main cards are **spec-blind** while the HUD row is spec-frozen — mismatch. |
| C2 | Aura per-ability cards, alert-producer cards | **Absent** (row/master toggles only). Aura bucketing design in §2.3; rebuild machinery does not exist yet. |
| T1 | Blizzard textures/borders inventory | Plan §5 partially **refuted**: dashboard already has LSM statusbar/border pickers for swing bars. Missing set is narrower (§3). |
| T2 | Texture paths vs `origin/forever` + `origin/classic_anniversary` | Tooltip/FRIZQT proven by reference on both; WHITE8X8 + icon textures are CASC binaries, reference-invisible in FrameXML (§3.3). `UI-ActionButton-Border` must **not** be adopted cross-family. |
| R1 | Responsive dashboard (fixed 880×610) | Confirmed; design in §4 (scale-to-fit on show, persist nothing). |
| D1 | Default Main Rotation / pro-casual layers | Fresh Forever defaults already mirror the Core template (Warrior verified). No "Simple" casual layer exists; presets touch Main HUD only (§5). |
| X1 | Duplicate tracking across HUDs | Real and enumerable; one-owner-per-signal rule + keep-one table in §6. Interim fix is blocked on C2 (no per-spell aura off-switch). (Second pass: Demo Shout "triple face" and SnD rows corrected in §6 — Utility's warrior shout slot is Challenging Shout 1161, not Demoralizing 1160.) |
| SH1 | Text-shadow residual (plan §4 text pass) | Stance count ✓ shadowed; Main HUD shadow offset is (0,0); Utility/Class-Tools texts have **no shadow at all** (OUTLINE only). §1.5. |
| A1 | Pixel alignment across icon grids | 4 border dialects, 6 size/spacing sets, swipe direction differs by surface **and by state** (§7 spec table). |
| L1 | LibGraph-2.0 load-or-remove | **Keep vendored-but-unloaded** (agree §7, extended). Load trigger defined; suitable consumers ranked in §8. |

---

## 1. Strata / level coherence — verify/refute the landed fix

### 1.1 Verified as landed (all seven sub-claims)

1. **Practice panel builds DIALOG.** `practice_ui.lua:2028`
   `panel:SetFrameStrata("DIALOG")`, with the behind-window rationale in
   the comment at `practice_ui.lua:2022-2027`.
2. **Fight log (timeline) builds DIALOG.** `practice_ui.lua:3661`.
3. **PracticeStatsFrame builds DIALOG.** `practice_progress_ui.lua:886`.
4. **`ui.raise_window` guarded +1 level, called on every panel show.**
   Definition `practice_ui.lua:5035-5046` (nil/type guards + `pcall`,
   `SetFrameLevel(level + 1)`). Call sites: `practice_ui.lua:961`
   (class-drill start), `:5059` (`ui.open`), `:5947` (scenario start),
   `:6210` (drill-list start), `:6422` (sim start). That is every
   `ui.panel:Show()` in the file — grep shows no unraised panel show.
5. **Timeline show raises.** `practice_ui.lua:3841`
   `frame:Show(); ui.raise_window(frame)` (the toggle at `:3838-3845`).
6. **Stats frame raises on show** (inline duplicate of the same guarded
   shape, not a shared call): `practice_progress_ui.lua:1290-1299`
   inside `open_frame`.
7. **Badge inherits panel strata, guarded.**
   `practice_ui.lua:2377-2379` — `if type(panel.GetFrameStrata) ==
   "function" and panel:GetFrameStrata() ~= nil then
   badge:SetFrameStrata(panel:GetFrameStrata()) end`. Same in-file
   pattern as the pre-existing container inherit at
   `practice_ui.lua:4801-4805`. Correct: at the old explicit `HIGH` the
   badge would now sit one strata *below* its own DIALOG panel.

Dashboard side, also verified:

- Dashboard builds DIALOG: `dashboard.lua:3703`. What's New builds
  FULLSCREEN_DIALOG: `dashboard.lua:3403`.
- Footer hides dashboard, then `open`-first/toggle-fallback:
  `dashboard.lua:3776-3792` (`D.hide` pcall'd, then `pui.open` if
  present else `pui.toggle`). Matches every `option_tables.lua` entry
  point — all seven sites use the identical open-first shape:
  `option_tables.lua:1674-1677, 4129-4132, 5464-5467, 6220-6223,
  6823-6826, 7438-7441, 8212-8215` (semantics verified; strata caveat
  in S1 below).
- `ui.open` itself never stops a session and re-shows panel + strip
  through their gates: `practice_ui.lua:5050-5072`.

**Verdict: the landed fix is correct and complete for the paths it
claims.** Remaining incoherence is elsewhere (S1–S4).

### S1 (P1) — AceConfig entry points still launch DIALOG windows *under* the options window

- Evidence: AceGUI windows are FULLSCREEN_DIALOG
  (`Libs/AceGUI-3.0/widgets/AceGUIContainer-Window.lua:92,180`; the
  AceConfigDialog root frame is TOOLTIP,
  `Libs/AceConfig-3.0/AceConfigDialog-3.0/AceConfigDialog-3.0.lua:556`).
  Practice panel/timeline/stats now build at DIALOG
  (`practice_ui.lua:2028,3661`, `practice_progress_ui.lua:886`), so
  opened from an AceConfig page (the seven sites above; stats via
  `option_tables.lua:2057-2061` `open_frame`) they paint **under** the
  still-open options window. The dashboard footer path is fixed because
  the dashboard is ours to hide; nothing hides AceConfig.
- This is a *residual* of the same bug class, not a regression: at the
  old HIGH the panel was equally under FULLSCREEN_DIALOG.
- Smallest fix options: (a) guarded `AceConfigDialog:CloseAll()` after
  a successful `open`/`open_frame` from option_tables sites (needs a
  decision — users configuring practice settings may not want the
  options window closed on them); (b) accept + document ("close
  options to see the panel"). Recommend (a) only behind the existing
  pattern `dashboard.lua:1009-1013` (`open_ace_options` pcall shape),
  and only for the Practice *open* buttons, not for settings toggles.
- Families: all (AceConfig on every client). Forever unaffected
  differentially.
- Tests: `tests/practice_ui_state.lua` / `tests/dashboard_state.lua`
  pin the strata strings already; add a pin that the option_tables
  practice buttons call the close guarded. In-client probe owed (no
  MCP): Options → Practice page → Open; panel must be visible without
  manually closing options.

### S2 (P2) — Hunter shot report + Warrior execute report are movable windows still at HIGH

- Evidence: `practice_ui.lua:8021` and `:8143` `SetFrameStrata("HIGH")`
  on movable, titled, toggle-shown report frames; toggles at
  `practice_ui.lua:8108,8231` (`Show()` with no raise), launched from
  options at `option_tables.lua:5615-5616, 6124-6125`. The hunter
  toggle's own comment classes it session-independent
  (`practice_ui.lua:~8094` "Session-independent: safe before init…").
  Plan §4 calls these "session overlays, pinned" — **refuted for these
  two**: unlike the cue strip/result/proc icons (below), they are
  windows a user opens on purpose from a menu, so they inherit the
  behind-window bug in both directions (under dashboard DIALOG, under
  AceConfig FULLSCREEN_DIALOG).
- Smallest fix: promote both to DIALOG + `ui.raise_window(frame)` in
  their toggles (mirror timeline at `:3841`). Two strata lines + two
  call lines; guarded already.
- Families: hunter/warrior classes on all families; Forever is where
  the reports are reachable in normal play.
- Tests: extend `tests/practice_ui_state.lua` strata pins.

### S3 (P2) — Dashboard has no raise-on-show, practice windows do (asymmetry)

- Evidence: `D.show` (`dashboard.lua:4327-4356`) shows + fades in with
  no level bump, while every practice window bumps +1 per show
  (`practice_ui.lua:5043`). Within DIALOG, whichever practice window
  was shown/raised last sits over the dashboard if both are open
  (reachable: `/st practice` then `/st dashboard`, or vice-versa via
  slash — the footer only hides dashboard→practice, `dashboard.lua:3776`).
- Smallest fix: mirror the guarded +1 in `D.show` (same pcall shape as
  `practice_progress_ui.lua:1292-1298`). Note D.hide is an animated
  fade (`dashboard.lua:4358-4385`, 0.16 s `fadeOutDown`) — the footer
  hide-then-open therefore overlaps for ~0.16 s; practice raised +1
  wins during the fade, which reads fine, but record it as intended.
- Families: all.
- Tests: `tests/dashboard_state.lua` pin.

### S4 (P3) — Design-mode input overlays sit at FULLSCREEN, below the DIALOG dashboard they are launched from

- Evidence: `designmode.lua:74-82` CHROME table (`input_strata =
  "FULLSCREEN"`, level 1, deliberate: "input can never rise over the
  panel"); overlays pinned at `designmode.lua:628-629`, visuals at
  FULLSCREEN_DIALOG `:635-636`, control panel `:1065-1066`. Strata
  order puts FULLSCREEN *below* DIALOG, and the dashboard footer's
  Design Mode button (`dashboard.lua:3768-3773`) toggles design mode
  **without hiding the dashboard**. So drag-input boxes under the
  dashboard rect are painted over and unclickable while the dashboard
  is open — the common case, since design mode is normally entered
  from that very button (`dashboard.lua:3768-3773`; the toggle at
  `:3768-3772` does not hide the dashboard).
- This is deliberate layering vs the *options* panel comment at
  `designmode.lua:623-627`, not vs our own DIALOG dashboard. Smallest
  fix: hide dashboard on designmode enter (same hide-then-act shape as
  the Practice footer), or enter design mode only via dashboard close.
  Needs in-client probe before choosing.
- Families: all.
- Tests: `tests/designmode_state.lua` pin if fixed.

### Confirmed-correct layering (do not "fix")

| Frame | Strata | Site | Why correct |
|---|---|---|---|
| Practice result popup | HIGH | `practice_ui.lua:2003` | Session overlay anchored to bar; must not cover windows. |
| Cue strip / playhead | HIGH | `practice_ui.lua:4038` | Session overlay, same rule. |
| Rotation display | HIGH | `practice_ui.lua:3054` | Session overlay (plan-pinned). |
| Proc icons (DST/Bloodlust) | HIGH | `practice_ui.lua:4685` | Session overlay. |
| Key-capture shield | TOOLTIP | `practice_ui.lua:2658` | Full-screen mouse capture must be topmost. |
| Main/Utility/Class-Tools HUD roots | MEDIUM | `hud.lua:750`, `utility_hud.lua:1687-1688`, `class_tools_hud.lua:1646-1647` | In-world widgets under all windows. |
| Alert group | MEDIUM | `alert_group.lua:737` | Center-screen but in-world strata; below bag/character windows by design. |
| Guide (nextaction) root | MEDIUM | `nextaction_ui.lua:350` | Same. |
| What's New | FULLSCREEN_DIALOG | `dashboard.lua:3403` | Login popup must beat DIALOG dashboard; vs designmode FULLSCREEN_DIALOG levels 110–150 (`designmode.lua:76-79`) it can lose if both open — acceptable, login-time only. |
| Hunter window host | inherits bar strata/level | `hunter_ui.lua:364-378` | Guarded inherit, the model the badge fix copied. |

### 1.5 Text-shadow residual (plan §4 text pass — second-pass addition)

Plan §4 left two spot-checks open ("stance count text, HUD texts"). Fresh
grep (`SetShadowColor` across the scope files; `utils.apply_font`
`utils.lua:109` sets font only, never shadow):

- **Stance count: compliant.** OUTLINE font + guarded 1px shadow
  (`stance_icon.lua:831-841`). Plan residual closed by existing code.
- **Main HUD: shadow present but inert offset.** `hud.lua:658-659` and
  native_text `:673-674` call `SetShadowColor(0,0,0,1)` with
  `SetShadowOffset(0,0)` — colour set, zero displacement; legibility
  rests entirely on the OUTLINE from `apply_font`. If a user picks
  outline=none (`OUTLINE_MAP._none`, `hud.lua:129`), HUD countdowns are
  shadowless white-on-icon. Smallest fix: offset `(1,-1)` to match
  every sibling. P3.
- **Utility / Class Tools: no shadow anywhere.** Zero `SetShadowColor`
  hits in either file (verified). Texts rely on OUTLINE only
  (`utility_hud.lua:907-910` apply, count `:966` hard OUTLINE;
  `class_tools_hud.lua:695-703`). Same none-outline washout risk as
  Main, plus count text on Utility is OUTLINE-hardcoded so it survives
  — the centre countdown text does not. Smallest fix: guarded
  `SetShadowColor/SetShadowOffset(1,-1)` at `create_icon` for
  text/native_text (both files, ~8 lines each). P3.
- **Practice OUTLINE-only texts** (lane labels, band labels,
  `practice_ui.lua:3256,3355,3723,4081,...`): OUTLINE always applied at
  those sites, so risk is lower; rotation name/desc already shadowed
  (`:3074-3083`). No action.
- Dashboard + practice_progress_ui remain intentionally shadowless on
  opaque/0.9-alpha panels (plan §4 census) — unchanged.

Families: all (HUD texts everywhere). Tests: `hud_state` /
`utility_hud_state` / `class_tools_hud_state` shadow pins if fixed —
stub FontStrings in those suites already record setter calls.

---

## 2. Dashboard ability-icon card coverage

### 2.1 What exists (verified)

One card builder, three sections, all in `build_hud_page`:

- `create_ability_toggle_card` at `dashboard.lua:377` (24 px icon,
  0.07 crop at `dashboard.lua:387`, WHITE8X8 placeholder at `:416`).
- `ability_section` at `dashboard.lua:2297-2349`: reads via `rawget`
  (AceDB `**` trap noted at `:2279-2282`), Main uses nil-means-**off**
  (`rawget == true`), Utility/Class-Tools use nil-means-**on**
  (`rawget ~= false`) — deliberately matching each consumer's shipped
  contract, documented at `dashboard.lua:2272-2282`.
- **Main HUD:** Forever source `forever_guide.get_hud_slots` with
  `hud_forever_show_` prefix (`dashboard.lua:2350-2364`); classic
  source `ST.<CLASS>.HUD_SLOTS` with `hud_show_`. Consumer gate:
  `hud.lua:783-785` sets `icon.show_key` per family.
- **Utility:** `utility_hud.get_slots(class)` (`utility_hud.lua:736`,
  merges class + racial + consumable templates) with
  `utility_hud_show_` (`dashboard.lua:2380`); consumer gate
  `utility_hud.lua:1036-1040` in `layout`.
- **Class Tools:** `class_tools_hud.get_slots(class)`
  (`class_tools_hud.lua:340-346`) with `class_tools_hud_show_`
  (`dashboard.lua:2393`); consumer gate `class_tools_hud.lua:955-960`.

### C1 (P1) — Forever Main cards enumerate the spec-blind union; the HUD row is spec-frozen

- Evidence: dashboard calls `fg.get_hud_slots(active_cls)`
  (`dashboard.lua:2357-2361`) with **no spec argument** → full union
  (`forever_guide.lua:503-535`, allow-list only applied when a spec
  string is passed). The HUD itself resolves a spec at creation and
  freezes it (`hud.lua:709-724`, receipt `HUD.created_spec` at
  `hud.lua:723`, consumed by diag at `diag.lua:1475,1531,1570`).
  Result: Forever dashboard shows toggle cards for slots the current
  spec row never built (e.g. off-spec warrior/paladin/rogue actions).
  Toggling them writes correct keys that have no visible effect until
  a spec change + reload — confusing, and it inflates the card list.
- Smallest fix: pass the same spec the HUD used —
  `fg.get_hud_slots(active_cls, st.hud and st.hud.created_spec)` —
  falling back to today's union call when nil (mirrors the HUD's own
  fallback at `hud.lua:712-714`). Alternatively section the cards by
  spec with a heading. First option is ~3 lines.
  **Second-pass nuance:** the union-for-curation is *documented intent*
  (`forever_guide.lua:500-502`: "Callers that curate toggles (the
  options panel, the dashboard) call with no spec and keep the union"),
  so off-spec cards existing is deliberate persistence for a later spec
  change. The defect is only that nothing marks them inactive for the
  current frozen row. Preferred smallest fix is therefore annotate,
  not filter: render cards outside `created_spec`'s set greyed/tagged
  "not in current spec row" (or a collapsed sub-section), keeping the
  union reachable. Silently passing the spec (first option above)
  would make off-spec toggles unreachable from the dashboard — a
  regression against the documented intent. Operator pick; either way
  P1 stands on the misleading-dead-toggle ground, not on the union
  being accidental.
- Families: Forever only (classic HUD_SLOTS are static per class).
- Tests: `tests/dashboard_state.lua` (pin the spec argument) +
  `tests/forever_hud_gate_state.lua` if the resolver seam changes.

### 2.2 Gaps — faces with toggles but no icon cards, and faces with neither

| Face | Dashboard today | Gap |
|---|---|---|
| Aura rows (buffs/longbuffs/debuffs) | Row toggles only: enabled `dashboard.lua:1985`, debuffs `:1992`, pandemic `:1999`; size/height/spacing/grow sliders `:2058-2093,2261-2266`. No long-row toggle (gated by master `aura_icons.lua:771-778`). | **No per-spell on/off cards** — deferred since 2.2.7. Design §2.3. |
| Alert-group producers | Master + sound toggles per class page (`dashboard.lua:2668-2669` hunter, `:2721-2722` shaman, `:2794-2795` rogue, `:2818-2819` warrior). | No per-producer cards/keys. Producers: hunter counterattack/mend/summon/revive (`classes/hunter.lua:4273-4313`), warrior overpower (`classes/warrior.lua:2145-2159`), shaman imbue (`classes/shaman.lua:1565-1585`), rogue riposte/poison (`classes/rogue.lua:2326-2353`). Only sub-gate in tree: `hunter_pet_low_badge_enabled` (checked `classes/hunter.lua:4286`, dashboard card `dashboard.lua:2667`) — i.e. mend can be offed, summon/revive cannot separately. |
| Combo points | On/off toggle (`dashboard.lua:2757` druid, `:2797` rogue) + style cycle pips/segments/bar (`dashboard.lua:2978-2990`). | No colour/size cards (plan §4 claim verified: style ✓, colour/size ✗ — grep `combo_points_color|combo_points_size` returns nothing in dashboard/config). Plan §8 decision 2 (constants in 2.3.0) stands. |
| Stance icon, power bar, cast bar, enemy-swing, weave range, rotation text, guide | Scattered class-page toggles exist (not icon cards). | Acceptable as toggles; do not build icon cards for widgets that have no slot list. Guide is the only borderline case (it *is* a slot row, `nextaction_ui.lua`) — see C3. |
| Swing bars | Full page (`build_bars_page`, `dashboard.lua:1037`). | No gap. |

### C3 (P3) — Guide (`nextaction_ui`) has no dashboard surface at all

The rotation guide row is a first-class HUD face but is configured
only through AceConfig. Building icon cards for it would duplicate
the Forever evaluator's own slot list (guide slots already differ
from HUD slots by design, `forever_guide.lua:561-567`
`GUIDE_KEY_OVERRIDE`). Recommend: leave AceConfig-only, note in
dashboard HUD page copy. No code in 2.3.0.

### 2.3 Aura-row bucketing design (C2 — the deferred 2.2.7 item)

Constraints found fresh (these decide the design):

1. **Lists are bare id arrays, no names.** `A.BUFFS` per class
   (`aura_icons.lua:307`), `A.DEBUFFS` (`:424`), `A.SHARED` (`:517`),
   `A.SHARED_LONG` flasks/elixirs (`:548`), `A.LONG_BUFFS`
   (`:584`), `A.RACIAL` (player race only, `:596+`). Ranks are
   expanded id ladders on single lines (e.g. Battle Shout r1–r8+tbc
   at `aura_icons.lua:323`).
2. **The client secure-copies `includeSpellIDs` at `AddAuraGroup`
   time** (`aura_icons.lua:300-302`); the Forever API has **no
   `RemoveAuraGroup`** (`aura_icons.lua:2126-2129`, citing
   `origin/forever Blizzard_CustomAuraContainer.lua:286`). The only
   way to change the painted set is drop-container + rebuild, which
   the race-rebuild path already implements for the buffs row
   (`aura_icons.lua:2126-2146`).
3. **`A.apply_settings` does not rebuild lists** — it only
   `sync_layout` + `anchor` (`aura_icons.lua:2265-2277`). The list
   builders are `build_buff_list` (`:859`), long list (`:881-890`
   region), debuff equivalent. So a per-spell toggle today would
   write a key nothing reads.

Design (smallest coherent shape):

- **Keys:** `aura_icons_hide_<row>_<spellid>` per profile class row,
  nil-safe absent = shown (Utility semantics, `dashboard.lua:2276`
  precedent). One key per *rank id* or per *base spell*? Per base
  spell is the only humane UI (nobody toggles "Rend r4"), but ranks
  are separate ids in one list — collapsing needs a name→ladder map
  that does not exist. **Prerequisite data work:** annotate the id
  arrays with display names (or a parallel `A.BUFF_META` name map).
  This is the same single-source ladder the plan §4 already wants
  for the drift bug (Rake 9904/9907, `aura_icons.lua:440` region) —
  do it once, serve both.
- **Buckets (dashboard sections):** three, mirroring `A.ROWS`
  (`aura_icons.lua:219-249`): Buffs (player, ≤181 s,
  `A.BUFF_MAX_DURATION` `:138`) / Long buffs (player, ≤7200 s,
  `:150`, SHARED_LONG + LONG_BUFFS) / Debuffs (target,
  `HARMFUL|PLAYER`). Inside each: Active-class section, Shared
  section, Racial section (buffs row only). Ranks collapsed to one
  card per base spell; card icon via the same guarded spell-icon
  probe the HUD uses, WHITE8X8 fallback (`dashboard.lua:416`
  precedent). Search box is a nice-to-have; with ~30–60 base spells
  per class after collapsing, plain sections scroll fine in the
  existing scroll page (`dashboard.lua:845+`).
- **Consumer change:** filter hidden ids inside the three list
  builders; on card toggle, force container drop+rebuild for that
  row (generalize `rebuild_lists_for_race` `:2126-2146` from buffs
  to all rows; it is already OOC-guarded upstream). Toggle must
  refuse/defer in combat lockdown like other rebuilds.
- **Cost honesty:** this is a P2 feature (data annotation + 3-row
  rebuild + cards), not a toggle-add. Do not half-ship it as
  card-only writes with no consumer.
- Families: Forever only (`A.gate()`/`options_visible`
  `aura_icons.lua:100-110` already hide aura controls elsewhere).
  Era/Anniversary: no aura rows, no cards shown — family gate does it.
- Tests: `tests/aura_icons_state.lua` (builder filtering, rebuild
  receipt), `tests/dashboard_state.lua` (card keys nil-safe).

### C4 (P2) — Alert producers need per-key gates before they can have cards

Mirror the mend precedent: keys `proc_alert_hide_<producerkey>`
(nil-safe) read in `alert_group.lua` normalisation
(`alert_group.lua:234-252`) — one read site, all producers benefit,
producer contract (`alert_group.lua:28-48`) unchanged. Then —
and only then — dashboard icon cards per active-class producer
(icon from producer `spell_id`, e.g. counterattack 19306
`classes/hunter.lua:4279`, overpower 7384 `classes/warrior.lua:2154`,
imbue 6694 `classes/shaman.lua:1582`, poison 8679
`classes/rogue.lua:2352`, riposte 14251 `classes/rogue.lua:2333`).
Cheapest correct order: gate first (P2, ~15 lines), cards second (P3).

---

## 3. Blizzard textures / borders inventory

### 3.1 Exists today (verified, with sites)

| Surface | Texture | Size control | Dashboard surface |
|---|---|---|---|
| Swing-bar fill | LSM `statusbar` fetch, WHITE8X8 fallback (`bars.lua:60-65,855`) | — (theme presets) | Cycle card `dashboard.lua:1842-1862` — **hardcoded choices, not `lsm_choices`** (see T1) |
| Swing-bar background | LSM statusbar (`bars.lua:1007`) | — | `dashboard.lua:1492` via `lsm_choices("statusbar",…)` (`:1453-1460`) |
| Swing-bar border | LSM `border` fetch (`bars.lua:1008`), registered default `"Square Full White"`→`Interface\BUTTONS\WHITE8X8` (`main.lua:658-660`) | `border_width` backdrop edgeSize (`bars.lua:1009`); slider `dashboard.lua:1823` | `dashboard.lua:1493-1495` via `lsm_choices("border",…)` |
| GCD underlay / deadzone | LSM statusbar (`bars.lua:858,905`) | — | `dashboard.lua:1496-1497` |
| Main HUD icon border | Backdrop edge `Interface\Buttons\WHITE8X8` (`hud.lua:1266`), frame built `:621-622` | `hud_border_size` 2 (`hud.lua:1201,1266`; slider `dashboard.lua:2521`; colour `:2524`) | ✓ px + colour |
| Utility icon border | 4× `SetColorTexture` edges (`utility_hud.lua:941-945`), layout `:976-1009` (corners overlap by design: TOP/BOTTOM span ±b, LEFT/RIGHT inset 0) | `utility_hud_border_size` default 1 (`utility_hud.lua:64,1027`; slider `dashboard.lua:2219-2230`) | ✓ px only (colour constant) |
| Class Tools icon border | Same 4-edge builder (`class_tools_hud.lua:762-795,950`) | `class_tools_hud_border_size` (`dashboard.lua:2544`) | ✓ px only |
| Aura icon border | Fixed 1 px `SetColorTexture` edges (`aura_icons.lua:969-988`), colour `A.BORDER_COLOR` (`:182`); pandemic edges 2 px overlay (`:213-214`, builder `:1130-1177`); duration bar WHITE8X8 (`:1290`) | **None** — width is a constant, pandemic width constant 2 | Pandemic on/off only (`dashboard.lua:1995-2001`) |
| Cast bar fill | `Interface\Buttons\WHITE8X8` constant (`cast_bar.lua:128,526-527,932`) | none | ✗ |
| Power bar fill (+cost segment) | `Interface\Buttons\WHITE8X8` constant (`power_bar.lua:136,976,993`) | none | ✗ |
| Icon trim (0.07 crop) | Main HUD **toggleable** `hud_zoom` (`hud.lua:610-611,1238-1244`; dashboard `dashboard.lua:2003-2008`; AceConfig `option_tables.lua:1616-1631`). Utility/Class-Tools/aura/practice/guide **hardcoded** 0.07 (`utility_hud.lua:927`, `class_tools_hud.lua:718`, `aura_icons.lua:181`, `practice_ui.lua:2981,3239,3706,…`, `nextaction_ui.lua:159-189` per-slot zoom) | Main only | Main only |
| Practice/dashboard chrome | `UI-Tooltip-Background/Border` backdrops (`practice_ui.lua:1781-1782,2034-2035,3667-3668,…`) | constant | n/a |

### T1 (P2) — Plan §5 item 1 is half-refuted; the real gap is narrower

Plan §5.1 says LSM pickers exist "only in AceConfig" for swing bars.
Fresh grep: the dashboard **already** has `lsm_choices`
(`dashboard.lua:821-839`, HashTable with static fallback) driving
background/border/GCD/deadzone cycles for the per-hand tune page
(`dashboard.lua:1492-1497`). What is actually missing:

1. The Appearance-page main **Bar Texture** cycle uses a hardcoded
   4-entry list (`dashboard.lua:1843-1848`, values Wglass/Blizzard/
   Solid/Minimalist) instead of `lsm_choices("statusbar",…)` — one
   function swap, and it must still write all three hands
   (`dashboard.lua:1854-1861`, keep that).
2. **No LSM fill picker for cast bar or power bar** (constants above).
   Smallest: register key `castbar_texture_key` /
   `powerbar_texture_key` defaulting to an LSM `"Solid"`-equivalent,
   fetch through the existing `bars.lua:62-65` fallback shape
   (pcall fetch → WHITE8X8), add two `lsm_choices` cycles beside the
   swing ones. Colours already exist; texture-only, per plan.
3. **No aura-button border px or texture choice.** Border is
   builder-time geometry (`aura_icons.lua:969-988`); px control
   means rebuilding edges on settings apply (buttons are
   client-created by the native container — edges are our textures
   on their buttons, created in `add_border` at registration
   `aura_icons.lua:1231`). Feasible: store edge textures on the
   button, re-layout heights like `layout_icon_borders`
   (`utility_hud.lua:976`). Texture *choice* beyond colour is not
   worth it on a 1–2 px edge; expose px (0 = off, matching HUD
   semantics) + keep pandemic width separate.
4. Utility/Class-Tools borders: px ✓, colour constant, texture
   fixed colour — leave; a texture picker on 1 px colour edges is
   invisible. State so in §5 instead of listing as missing.

Families: LSM fetch-fallback makes all of this degrade to WHITE8X8
on any client missing a registered texture — safe on Era/Anniversary
by construction (same pattern as `bars.lua:60-65`).

### T2 (P3) — Trim parity

Extend the existing `hud_zoom` semantics per family rather than
inventing: `utility_hud_zoom`, `class_tools_hud_zoom`,
`aura_icons_zoom` (aura texcoord is a single constant
`A.ICON_TEXCOORD` `aura_icons.lua:181`, applied `:1204,1901` — a
toggle swaps the constant read at button registration; note
registration-time caveat like pandemic `:786-790`). Practice/guide
keep hardcoded/per-slot zoom (they are training/rotation surfaces,
not skin surfaces). Dashboard: one toggle card each beside the
existing Main one (`dashboard.lua:2003-2008`).

### 3.3 Texture-path verification vs both branches

Method: `git grep` on `origin/forever` and
`origin/classic_anniversary` in `/home/sam/wow-ui-source`. Binary
assets are not in the repo (see §0), so results are reference-based:

| Path (as used in-tree) | `origin/forever` | `origin/classic_anniversary` | Note |
|---|---|---|---|
| `Interface\Tooltips\UI-Tooltip-Border` | ✓ `Blizzard_SharedXML/Backdrop.lua:134` | ✓ same file/line | Practice/dashboard backdrops safe both families. |
| `Interface\Tooltips\UI-Tooltip-Background` | ✓ `Backdrop.lua:108,118` + `Blizzard_DebugTools/Blizzard_TableInspector.xml:18` | ✓ same | Safe. |
| `Fonts\FRIZQT__.TTF` | ✓ `Blizzard_Fonts_Shared/Mainline/Fonts.xml:5,43,81` | ✓ `…/Classic/Fonts.xml:5,23,41` | Aura text (`aura_icons.lua:185`) via `STANDARD_TEXT_FONT` first anyway (`:991-997`). |
| `Interface\Buttons\WHITE8X8` | — **0 references in FrameXML** | — **0 references** | CASC binary; Blizzard moved solid fills to `SetColorTexture`. Cannot be proven from wow-ui-source. It is, however, the shipped texture across 13 in-tree files (hud/bars/cast/power/aura/alert/dashboard/…) and registered to LSM at `main.lua:658-660`, i.e. client-proven in 2.2.x. Keep + fallback, do not treat the empty grep as a 404. |
| `Interface\Icons\Ability_Hunter_Pet_Owl` (`aura_icons.lua:192`), `Spell_Nature_Bloodlust` / `INV_Misc_Bone_06` (`practice_ui.lua:302-304`) | 0 (icons are DB2/CASC) | 0 | Icon fallbacks; resolution is by spell/item texture at runtime. Out of wow-ui-source's power to verify — flag as in-client-probe-only. |
| `Interface\Buttons\UI-ActionButton-Border` (candidate someone will propose) | **0 references** | ✓ `Blizzard_ActionBar/Classic/ActionButtonTemplate.xml:53` | **Do not adopt** as a cross-family border texture: Anniversary-only reference, Forever (atlas-era) absent. This is exactly the §5.4 trap. |

Rule for any new path in 2.3.0: reference on **both** branches, or
LSM-with-WHITE8X8-fallback (T1 shape). Never a bare `SetTexture` of a
new literal path.

---

## 4. Responsive dashboard scaling (R1, P2)

Confirmed: `WIN_W, WIN_H = 880, 610` (`dashboard.lua:3696`), fixed
`SetSize` (`:3701`), CENTER anchor, `SetClampedToScreen(true)`
(`:3707-3710`). Zero `SetScale`/viewport handling in dashboard
(grep: no `GetScreenHeight/Width`, no `SetScale`). Clamping keeps
the frame on-screen but cannot shrink it: on a 800×600 window or a
high UI-scale, the 610 px height + 58 px header/footer overflow
top/bottom and the middle pages are unreachable.

What's New has the same shape at 660×540 (`dashboard.lua:3399-3405`),
PracticeStatsFrame at 680×460 (`practice_progress_ui.lua:67-68,881`).
Practice panel (210 wide, `practice_ui.lua:146`) is exempt.

Design (smallest correct):

- On `D.show` (`dashboard.lua:4327`): compute
  `s = min(1, (UIParent:GetHeight()-16)/610, (UIParent:GetWidth()-16)/880)`,
  clamp to `[0.5, 1]`, `frame:SetScale(s)` guarded. Frame scaling
  around the CENTER anchor shrinks layout proportionally; children
  (anchored to frame) need no changes. Persist **nothing** (plan §4
  agrees); recompute each show — covers resolution/UI-scale changes
  without an event hook. Optional: also re-run on
  `UI_SCALE_CHANGED` if shown (one handler, guarded).
- Apply the same 5-line helper to What's New (540) and PracticeStats
  (460) on their show paths (`D.show_whats_new` `dashboard.lua:3630`;
  `open_frame` `practice_progress_ui.lua:1283`). One shared local
  helper in dashboard.lua + one in practice_progress_ui (files
  already duplicate the raise shape; consistent).
- Interaction check owed in client: `animate_frame` fadeIn
  (`dashboard.lua:4348-4351`) animates alpha/translate, not scale —
  no conflict expected, but the entrance tween + non-1 scale anchor
  math is a probe item, not a proof.
- Floor 0.5 keeps text ≥ ~6 px at 0.5 — below that the dashboard is
  the wrong surface anyway (AceConfig remains).
- Families: all; pure presentation, no keys touched.
- Tests: `tests/dashboard_state.lua` pin on the helper (stub
  UIParent size), `tests/practice_progress_ui_state.lua` likewise.

---

## 5. Default Main Rotation / class UX — pro & casual layers (D1)

Verified state:

- **Fresh Forever profiles already default to the Core set.**
  Warrior spot-verified end-to-end: defaults
  `hud_forever_show_*` (`config_presets.lua:2079-2102` — rend/op/ms/
  bt/ww/execute/slam/revenge/shield_slam/shield_block/hamstring/
  cleave/spearing_strike on; hs/sunder/shield_wall/last_stand/demo/
  thunder_clap/battle_shout/bloodthrill/reckless_swings/trinkets off)
  match `ST.WARRIOR.HUD_TEMPLATES_FOREVER.core`
  (`config_presets.lua:2212-2224`) exactly, including geometry
  (36 px / spacing 2 / horizontal / match-bar off). The shipped
  What's New copy already claims "fresh profiles default to Core"
  (`whats_new.lua:65`). All six classes ship
  `HUD_TEMPLATES_FOREVER = {core, full, minimal}`
  (`config_presets.lua:714,1021,1361,1661,1896,2210`), pinned against
  the Forever slot authority by `tests/forever_hud_templates_state.lua`.
  Plan §4's "fresh profile = Forever Core template" is **verified
  for Warrior, structurally present for all six** (full six-class
  default-vs-core equality is a test to add, not eyeballed — D1 test
  below).
- **Preset application touches Main HUD only.**
  `apply_hud_preset` (`dashboard.lua:914-960`) writes
  `hud_forever_show_*`/`hud_show_*` keys (`:948-952`) + Main geometry;
  the Overview buttons are Core/Full/Minimal (`dashboard.lua:3920-3934`).
  It never writes `utility_hud_enabled` /
  `class_tools_hud_enabled`, which both ship **true**
  (`config_presets.lua:228,246`) with nil-means-on per-slot keys.
- **Therefore no casual/pro layer exists today**: "Full" (pro) works
  for the Main row; "Simple" (casual) cannot be expressed — a casual
  profile gets Main-core + full Utility + full Class Tools + guide +
  aura rows + alert group. Plan §4's candidate is real, not already
  done.

Smallest layer design (P3, preset-only, no new defaults risk):

- Extend each `HUD_TEMPLATES_FOREVER` template with optional
  `utility_hud_enabled` / `class_tools_hud_enabled` /
  `aura_icons_enabled` master keys; `apply_hud_preset` writes them
  only when non-nil (nil = untouched, preserving classic templates
  and current behaviour). `core` → masters untouched (today's
  fresh-profile look); `full` → all on; new `simple` → Main minimal
  slots + Utility/Class-Tools masters off + guide untouched.
- Do **not** change shipped defaults in 2.3.0: fresh-profile change
  is the highest-risk class of edit in this codebase (AceDB fills
  defaults into upgraded profiles asymmetrically — the
  `config_presets.lua:2073-2078` comment documents exactly this
  trap). Preset-on-explicit-pick only, same contract as classic
  templates (`config_presets.lua:2158-2162`).
- First-run pointer: the What's New mechanism already exists
  (version gate `whats_new.lua:116-140`, show path
  `dashboard.lua:3630-3665`, login call `main.lua:2381`). Plan §4's
  "first-run card pointing at class template + Practice, skippable"
  = one 2.3.0 release entry in `whats_new.lua` at release gate
  (house rule, plan §4 Design/Diag bullet) with two deep-links
  (Overview presets card `dashboard.lua:3913+`, Practice Gym footer
  `dashboard.lua:3776`). No new frame. P3.
- Families: `simple` preset keys are Forever-template fields;
  classic templates ignore unknown fields (wooden `pairs` read at
  `dashboard.lua:949-951` is key-scoped) — Era/Anniversary safe.
- Tests: `tests/forever_hud_templates_state.lua` (extend: six-class
  defaults-vs-core equality for Forever keys; template master keys
  round-trip), `tests/dashboard_state.lua` (preset writes masters
  only when declared).

---

## 6. Duplicate tracking across HUDs (X1)

Rule worth stating (already half-shipped): **one owner per signal** —
cooldown/swipe owned by exactly one HUD face, active-duration owned
by the aura rows, presence/identity owned by Class Tools. The 2.2.8
debuff-bar dedupe is the precedent: on Forever the class-internal
debuff bars ship OFF because "the native aura rows own debuff
durations" (`config_presets.lua:29-37`), with migration for existing
profiles. The same logic has not been applied Utility↔Aura or
Main↔Utility.

Verified Forever overlaps (fresh grep; spell id → faces):

| Spell (id) | Main HUD | Utility | Class Tools | Aura row | Guide/other |
|---|---|---|---|---|---|
| Shield Wall (871) | slot, default **off** (`config_presets.lua:2093`, Full on) | ✓ `utility_hud.lua:87` | — | ✓ BUFFS.WARRIOR (`aura_icons.lua:316`) | — |
| Last Stand (12975) | slot, default off (`:2094`) | ✓ `utility_hud.lua:88` | — | ✓ BUFFS.WARRIOR (`:318`) | — |
| Battle Shout (6673…) | slot, default off (`:2097`) | — | ✓ buff slot `class_tools_hud.lua:112` | ✓ BUFFS.WARRIOR (`:325`) | — |
| Sunder Armor (7386…) | slot, default off (`:2092`) | — | ✓ debuff slot `class_tools_hud.lua:115` | ✓ DEBUFFS.WARRIOR (`:428`) | guide (category rows elsewhere) |
| Thunder Clap (6343…) | slot, default off | — | ✓ `class_tools_hud.lua:114` | ✓ DEBUFFS.WARRIOR (`:429`) | — |
| Demoralizing Shout (1160…) | slot, default off (`:2095`) | — (**corrected second pass:** `utility_hud.lua:94` is *Challenging* Shout 1161, a different spell — not a Demo face) | ✓ debuff slot `class_tools_hud.lua:113` | ✓ DEBUFFS.WARRIOR (`:430`) | **2 default-on faces** (CT presence + aura duration), Main opt-in third — not "3 faces by default" as an earlier draft claimed |
| Rapid Fire (3045) | slot, default **on** (`hud_forever_show_rapid_fire=true`, `config_presets.lua:861`) | ✓ `utility_hud.lua:74` | — | ✓ BUFFS.HUNTER (`aura_icons.lua:403`) | hunter_ui Rapid Fire bar itself, default on (`config_presets.lua:794`) — **4 faces, two of them duration** (hunter bar + aura row) |
| Bestial Wrath (19574) | classic default on (`hud_show_bestial_wrath=true`, `:842`); **Forever Core default off** (`bestial_wrath=false`, `:983`; Full on `:993`) | ✓ `utility_hud.lua:80` | — | ✓ BUFFS.HUNTER (`:402`) | Forever-core default duplication is Utility×Aura = 2, not 3 |
| Summon Hawk (1293241…1293527) | — | ✓ `utility_hud.lua:73` | hawk tracking (`class_tools_hud.lua:395+` `prune_hawks`) | ✓ hawk badge (`aura_icons.lua:191-195,1885-1933`) | Complementary signals (CD vs stack count vs duration) — keep, but label as intentional in census. |
| Hunter's Mark (1130…) | slot, default off (`config_presets.lua:867`) | — | — | ✓ DEBUFFS.HUNTER (`aura_icons.lua:505`) | controlled by default-off ✓ |
| Slice and Dice (5171/6774) | slot, default **off** on Forever (`hud_forever_show_snd=false`, `:1555`) | — | ✓ `class_tools_hud.lua:154` (**corrected second pass:** CT face was omitted in the first draft) | ✓ BUFFS.ROGUE (`aura_icons.lua:383`) | 2 default-on faces (CT presence/duration + aura duration), Main opt-in third |
| Paladin seals (e.g. SoR 21084) | ✓ Main slots | — | ✓ `class_tools_hud.lua:129-131` | excluded by design (stance tier not ported, `aura_icons.lua:305-306`) | 2 faces |

Pattern: the Forever **Core defaults already offload Main duplicates**
(comment at `config_presets.lua:2072-2077` "offloaded to Utility HUD /
Class Tools HUD"), so the *default* duplication is mostly
**Utility/Class-Tools (CD or presence) × Aura row (duration)** for the
same spell — two faces, two signals, defensible *if* intentional, but
nowhere documented per spell. The one same-signal duplication at
default-on is Rapid Fire duration (aura-row bar/text vs the hunter_ui
Rapid Fire bar, both default on); Demo Shout is CT×aura (presence vs
duration), not a triple. (Earlier draft overstated both; corrected
above.)

Ranked smallest fixes:

1. **X1a (P2, census + defaults only):** publish the keep-one table
   (this section completed per class) in `bench/`; where both faces
   show the *same* signal, default the secondary off via existing
   keys. The one verified same-signal default-on case is Rapid Fire
   duration: aura row (`aura_icons.lua:403`, duration bar/text) vs
   hunter_ui bar (`hunter_rapid_fire_bar_enabled=true` default,
   `config_presets.lua:794`) — pick one owner (operator call; the
   hunter bar is the richer face, the aura row is the consistent
   one). [Retracted first-draft example: "default
   `class_tools_hud_show_demo_shout=false`" — that was premised on the
   erroneous Demo triple-face; CT×aura for Demo is presence-vs-
   duration and needs no default change.] Nil-means-on surfaces
   (Utility/CT keys) need an explicit `false` shipped default
   (`utility_hud.lua:1040` shape) — one line per key in
   `config_presets.lua`, no consumer change. Existing profiles keep
   explicit choices (AceDB default-fill asymmetry, §5 warning).
2. **X1b (P2, blocked on C2):** Utility↔Aura duration duplicates
   (Shield Wall etc.) can only be default-offed per-spell once §2.3's
   aura hide keys exist. Until then, do not remove Utility slots —
   the aura row shows duration-from-application, Utility shows
   cooldown-to-ready; removing either by default is a play-feel
   decision for the operator (§8 decision 4 in plan, still open).
3. **X1c (P3):** X1a for Era/Anniversary: classic keeps its shipped
   faces (deja-vu: FOREVER_DEDUPED_BARS_OFF is Forever-scoped at
   `config_presets.lua:35`; do not widen to classic in 2.3.0).

Tests: `tests/config_presets`-adjacent pins live in
`tests/appearance_defaults_state.lua` / per-class suites; add a
census pin that default-on faces per spell-id count ≤2 per signal
class, Forever only.

---

## 7. Pixel alignment across icon grids (A1)

### 7.1 Geometry census (verified sites)

| Surface | Icon size | Spacing | Cols/wrap | Texcoord trim | Border dialect |
|---|---|---|---|---|---|
| Main HUD | 36 (`hud.lua:108`, slider `dashboard.lua:2521` neighbours; matched-to-bar option `hud.lua:1163,1225`) | 2 (`hud.lua:110`) | single row/col, no wrap | 0.07 **toggleable** (`hud_zoom`) | BackdropTemplate WHITE8X8 edge, `edgeSize=border` (`hud.lua:621-622,1266`) |
| Utility | 28 (`utility_hud.lua:56,1023`) | 3 (`:57,1024`) | grid default **6** (`:59,1026`) | 0.07 fixed (`:927`) | 4 colour edges (`:976-1009`) |
| Class Tools | 28 (`class_tools_hud.lua:83,946`) | 3 (`:84,947`) | horizontal default, cols **4** (`:86`) | 0.07 fixed (`:718`) | 4 colour edges (`:762-795`) — identical builder, duplicated code |
| Aura rows | **25×20 non-square** (`aura_icons.lua:121-122`, sliders `dashboard.lua:2058-2078`) | 2 (`:123`, `config_presets.lua:185`) | one line, **cap 16** (`:130`), grow right/left | 0.07 fixed (`:181`) | 1 px colour edges (`:969-988`) + 2 px pandemic overlay (`:1115-1177`) |
| Guide | 45 slots (`config_presets.lua:537` `nextaction_icon_size`, per-slot w/h `nextaction_ui.lua:77-189`) | per-slot | WA-style row | per-slot zoom (`:159-162`) | LSM `"Blizzard Dialog"` border backdrop (`nextaction_ui.lua:195-199`) — **fourth dialect** |
| Stance icon | 20 (`stance_icon.lua:94,808`) | — | single | 0.07 (`:100`) | internal |
| Alert group | icon 36, row 40 (`alert_group.lua:85-87,631-638`) | rows stacked (`:736-744`) | 3 rows max | default (no crop set) | none (bar WHITE8X8 `:674`) |
| Practice panel icons | — (panel 210 wide `practice_ui.lua:146`) | — | — | 0.07 (`:2981,3239,4100,4208`) | backdrop boxes |
| Practice timeline icons | 20 (`TIMELINE_ICON_SIZE` `:223`) | lane 24 (`:222`) | scroll lanes | 0.07 (`:3706,4131`) | — |
| Practice proc icons | 48 (`practice_ui.lua:4686`) | — | pair | spell texture raw (`:4694`) | 1 px texture border (`:4689-4693`) |

### 7.2 Cooldown swipe direction — there are three rules today

- **Main HUD:** per-state. On-use CD forward (`reverse=false`),
  proc internal-CD **reversed** (`s.reverse=true` trinket ICD
  `hud.lua:553`; paint `SetReverse(reverse)` `hud.lua:1715`, contract
  `hud.lua:53`). Forever native-object path bypasses the flag
  (`hud.lua:1647-1657`).
- **Utility / Class Tools:** never call `SetReverse` → template
  default **forward** everywhere (`utility_hud.lua:944`,
  `class_tools_hud.lua:733` creation; `SetCooldown` sites e.g.
  `utility_hud.lua:1169,1282`, `class_tools_hud.lua:1266,1356`).
- **Aura rows:** buffs + long-buffs created `SetReverse(true)` +
  `SetDrawEdge(true)` (`aura_icons.lua:1217-1227`); **debuffs have
  no swipe at all** (`with_cooldown=false`, `aura_icons.lua:239-249`)
  — duration bar instead (`:1290`).
- **Guide:** reversed (`nextaction_ui.lua:201-203`, "inverse, like
  the WA" `:727`).
- **Practice:** `set_swipe` (`practice_ui.lua:1758-1777`) never sets
  reverse → forward, despite mirroring the guide's latch pattern.

So the same spell's CD can sweep forward on Utility, reversed on
the guide, and either on Main depending on whether it is an ICD.
Blizzard's `SetReverse` semantics: reversed = the dark wipe recedes
counter to the remaining-time convention WA players expect; the
planner's §4 ask ("state the rule, pin it") is well-posed.

Recommended rule (P2, doc + pins, zero behaviour change in 2.3.0
unless operator picks otherwise): *on-use cooldowns forward
everywhere; proc ICDs and aura durations reversed; practice mirrors
the guide (reversed) since it teaches the guide's reads.* The only
code change that rule implies is practice `SetReverse(true)` at its
four creation sites (`practice_ui.lua:1832,1845,4696,4816` region) —
flag as behaviour change needing the operator's eye in client, not
a silent cleanup. Utility/Class-Tools stay forward (their consumers
expect the Blizzard action-bar read).

### A1 ranked fixes

1. **A1a (P2, spec-not-code):** adopt §7.1 as the canonical cell
   spec in `bench/`; new surfaces must cite a row. No code.
2. **A1b (P2):** de-duplicate the identical Utility/Class-Tools
   border builders (`utility_hud.lua:976-1009` ≡
   `class_tools_hud.lua:762-795`, also `create_icon` skeletons) into
   one shared local where load order allows (utility loads before
   class_tools in TOC — `SwedgeTimer.toc` order hud → utility →
   class_tools → aura). Behaviour-preserving; the risk is pure
   regression, tests `utility_hud_state`/`class_tools_hud_state`
   cover layout. Optional in 2.3.0; do it only with the suite green
   in the same commit.
3. **A1c (P3):** unify trim toggle (T2) and border-px semantics
   (0 = off everywhere — already true for Main/Utility/CTH; aura is
   the only px-less surface, T1.3).
4. **A1d (P3):** aura 25×20 non-square cells vs square-everywhere
   else reads as misaligned next to the 36 px Main row by design
   (reference parity, `aura_icons.lua:11-14`); leave, document.

Families: geometry constants are family-neutral; aura rows
Forever-only. No Era/Anniversary risk in A1a/A1c; A1b is shared-code
risk on all families (suite-gated).

---

## 8. LibGraph-2.0 — load-or-remove (L1)

### 8.1 Facts re-verified fresh

- **Vendored, unloaded, zero consumers.** `Libs/LibGraph-2.0/`
  (336K, 23 tracked files: `LibGraph-2.0.lua` 2615 lines, 11 `.tga`,
  per-flavour TOCs, `LibStub.lua`, README/CHANGELOG/LICENSE).
  `grep LibGraph` across all product `.lua`/`.toc`/`.xml` outside
  `Libs/LibGraph-2.0/` itself: **no hits**. Not in `SwedgeTimer.toc`
  (checked full file), no `## OptionalDeps` entry
  (`SwedgeTimer.toc:8` lists Ace3/LSM/LibStub/RGX only).
- **The +2000 band is real and deliberate, with a coda.** Minor is
  computed `90000 + 2000 + revision`
  (`Libs/LibGraph-2.0/LibGraph-2.0/LibGraph-2.0.lua:56`), i.e. 92069
  for the vendored `r69`. The header comment (`:24-55`) documents
  the measured race it fixes (Details 90062, Recount 90068,
  FastGuildInvite 91068 — all carrying the MouseIsOver crash) **and**
  the follow-on tie problem: Recount re-vendored this same copy at
  the same minor, so r69 exists to keep distinct behaviour at a
  distinct minor. Practical consequence: our copy becomes *the*
  LibGraph for every addon on the machine, and it cannot be beaten
  by an older copy of itself — loading it is a field-wide act, not a
  private one.
- **Nested folder is load-bearing.** Textures are located by parsing
  `debugstack(1,1,0)` (`LibGraph-2.0.lua:64-69`, hard `error()` if
  the path truncates). The `.lua` must sit beside the `.tga`s;
  flattening breaks it. Our path
  (`Interface\AddOns\SwedgeTimer\Libs\LibGraph-2.0\LibGraph-2.0\…`)
  is short enough that the truncation error cannot fire.
- **Embedding needs exactly one TOC line** after LibStub:
  `Libs\LibGraph-2.0\LibGraph-2.0\LibGraph-2.0.lua` (README
  "Embedding it"). The vendored `LibGraph-2.0/LibStub.lua` must
  **not** be loaded (we ship our own LibStub first,
  `SwedgeTimer.toc:14`); the standalone TOC's Ace3/VersionCheck
  deps never apply to an embedded copy. Load order: after
  `Libs\LibStub\LibStub.lua`, anywhere before the consumer module;
  if ever loaded, put it immediately before `practice_ui.lua` to
  make the dependency auditable.
- **Forever/Classic compat is claimed by the lib itself**: README
  "Works on Classic Era, TBC Classic, Wrath Classic, Cataclysm
  Classic, MoP Classic, Retail, and WoW Forever"; it ships a
  `16001` Camelot TOC (`LibGraph-2.0_Camelot.toc`, Interface 16001 =
  Forever) next to the 11509 mainline one. Drawing code uses only
  frame/texture primitives (`CreateGraphLine/Realtime/Scatter/
  PieChart` at `LibGraph-2.0.lua:205,337,427,495`), no versioned
  API surface found. **Secret-value caveat:** graphs plot Lua
  numbers the consumer supplies. Practice lead-times/scores and
  hunter shot latencies are our own plain numbers (safe);
  **never feed it a client-secret aura/cooldown read** — the generic
  WoW secret discipline applies unchanged.

### 8.2 Suitable consumers, ranked (data-shape checked, not wished)

1. **Hunter shot-latency scatter (best fit, P3-candidate).** Data
   exists today: `hunter_shot_log` (`classes/hunter.lua:1898-1923`),
   summarised at render (`practice_ui.lua:8065-8092`,
   `pr.summarize_shots` → mean/clip-rate). Points (shot #, latency
   ms, clipped?) are a textbook `CreateGraphScatterPlot`. This is
   also the plan §4/§9 "best delight/effort" Practice item.
2. **Practice timing-error series (good fit, needs one storage
   addition).** `lead_ms` is computed per graded attempt
   (`practice.lua:1268-1287`) and handed to
   `ui.record_graded_attempt(self, grade, lead_ms)`
   (`practice_ui.lua:1504-1518`), but `record_attempt` only
   **aggregates** (`error_sum_ms`, `practice.lua:1633-1646`) — no
   per-attempt series is retained. A bounded ring (e.g. last 300
   `{t, lead_ms, grade}`) in `ui.*` makes this a line/scatter graph
   for the post-fight report. ~30 lines of consumer + the load.
3. **Diag history sparkline (weak fit — do not load for this).**
   `diag.lua` is snapshot text lines (`collect_lines`); there is no
   history ring (grep `history` in diag.lua: no hits). A sparkline
   needs new ring storage + a redrawn pane anyway; a 40-line
   hand-rolled StatusBar strip (precedent `alert_group.lua:674`)
   beats importing 336K and winning the LibStub race for it.
4. **Practice timeline lanes (refuted fit).** The fight-log timeline
   is discrete icon lanes with bands/scroll
   (`practice_ui.lua:3538-3617,3645-3755`); LibGraph has no lane/icon
   primitive. It would not replace or augment that surface.

Cheaper alternative for (2) if only a 1-D error histogram is wanted:
hand-rolled bar columns (also precedent-shaped). LibGraph earns its
keep only for (1)/(2) scatter-line work.

### 8.3 Verdict

**Keep vendored-but-unloaded through 2.3.0 (agree plan §7), with the
trigger now concrete:** load it in the same change that lands the
hunter latency scatter (8.2.1) or the lead_ms series graph (8.2.2) —
TOC line after LibStub, consumer in `practice_ui.lua`, pins in
`tests/toc_check.lua` + `tests/wiring_check.lua`, and re-verify the
`debugstack` texture path in client on Forever **and** Anniversary.
If neither consumer has landed by the 2.4 cut, **delete the folder**
(336K in every flavour package for zero code paths is pure cost).
Do not load speculatively "because it's vendored" — the +2000 band
makes our copy every other addon's LibGraph, and that obligation
needs a consumer paying for it. Decision stays operator's (plan §8.1).

---

## 9. Ranked fix list (smallest-fix-first within tier)

### P1 — before 2.3.0 ships

| # | Fix | Smallest change | Families | Tests |
|---|-----|-----------------|----------|-------|
| S1 | AceConfig-launched practice windows under options | Guarded `AceConfigDialog:CloseAll()` after successful open from the 7 option_tables sites + stats (`option_tables.lua:1674+,2061`); or documented accept — operator pick | All | `practice_ui_state`, `dashboard_state` pin; in-client probe |
| S2 | Hunter/warrior reports HIGH→DIALOG + raise | 2 strata lines (`practice_ui.lua:8021,8143`) + raise in toggles (`:8108,8231`) | All (hunter/warrior) | `practice_ui_state` strata pins |
| C1 | Forever Main cards: off-spec cards unmarked (union is documented intent, `forever_guide.lua:500-502`) | Annotate cards outside `created_spec` set ("not in current spec row") at `dashboard.lua:2355-2357`; do **not** silently filter to spec (would hide union toggles) | Forever | `dashboard_state` pin; `forever_hud_gate_state` |

### P2 — 2.3.0 if room, else 2.4 head

| # | Fix | Smallest change | Families | Gate |
|---|-----|-----------------|----------|------|
| S3 | Dashboard raise-on-show (+1 in `D.show`) | Mirror `practice_progress_ui.lua:1292-1298` at `dashboard.lua:4341` | All | `dashboard_state` |
| T1.1 | Appearance Bar Texture → `lsm_choices` | Swap hardcoded list `dashboard.lua:1843-1848` (keep 3-hand write `:1854-1861`) | All | `dashboard_state` |
| T1.2 | Cast/power LSM fill pickers | 2 keys + 2 cycles + fetch-with-fallback (`bars.lua:62-65` shape) | All (fallback-safe) | `cast_bar_state`, `power_bar_state`, `dashboard_state` |
| T1.3 | Aura border px (0=off) | Re-layout stored edges on apply; width key, no texture picker | Forever (rows exist there) | `aura_icons_state` |
| C2 | Aura per-spell hide keys + 3-row rebuild | §2.3 design; **needs name annotation first** | Forever | `aura_icons_state`, `dashboard_state` |
| C4 | Alert-producer hide gate | `proc_alert_hide_<key>` read at `alert_group.lua:234-252` | All (producers per class) | `alert_group_state` |
| X1a | Census default-offs (Rapid Fire duration duplicate: aura row vs hunter bar) | Explicit-false shipped default via existing keys; operator picks owner first | Forever first; classic untouched | per-class suites + census pin |
| R1 | Scale-to-fit on show (dashboard/whats-new/stats) | §4 helper, persist nothing | All | `dashboard_state`, `practice_progress_ui_state` |
| A1b | Unify Utility/CTH border builders | One shared builder, suite-gated | All | `utility_hud_state`, `class_tools_hud_state` |

### P3 — backlog / release-gate copy

| # | Item | Note |
|---|------|-----|
| S4 | Design-mode vs open dashboard (FULLSCREEN inputs) | In-client probe first; hide-dashboard-on-enter if confirmed |
| SH1 | HUD text-shadow parity (§1.5): Main offset (0,0)→(1,-1); add guarded shadow to Utility/CTH centre/count texts | ~8 lines/file at `create_icon`; no-op when outline chosen |
| T2 | Trim toggles for Utility/CTH/aura | Extend `hud_zoom` semantics; registration-time caveat on aura |
| D1 | "Simple" preset layer + six-class defaults-vs-core test pin | Preset-only; never change shipped defaults in 2.3.0 (§5) |
| — | What's New 2.3.0 entry with preset/Practice deep-links | Release gate, house rule (plan §4) |
| C3 | Guide dashboard surface | Recommend against; AceConfig-only, note in copy |
| A1a/A1d | Cell-spec doc (§7.1); aura 25×20 documented intentional | Doc only |
| L1 | LibGraph load-or-delete trigger | §8.3: load with hunter-scatter/lead_ms graph, else delete by 2.4 |

## 10. Owed in-client probes (no WoW MCP — none claimed done)

1. S1: Options → Practice → Open Practice Gym: panel visible without
   closing options? Same for PracticeStatsFrame button.
2. S2: shot/execute reports over/under dashboard + options.
3. S4: Design Mode entered from dashboard footer — can element
   overlays under the dashboard rect be dragged?
4. R1: dashboard at UI-scale 1.2+ / 800×600 window before/after
   scale-to-fit; fadeIn tween at scale <1.
5. §7.2: practice swipe direction vs guide, side-by-side same spell.
6. T1: any new LSM texture key falling back to WHITE8X8 on Era +
   Anniversary with an intentionally bogus key.
7. L1 (only if loaded): LibGraph texture directory resolves from
   our nested path on Forever and Anniversary; no `debugstack`
   error at load.
8. SH1 (§1.5): Utility/Class-Tools countdown text with outline set
   to none — washed out? Main HUD text with outline=none (shadow
   offset 0,0)? confirms/denies the P3 fix need.
