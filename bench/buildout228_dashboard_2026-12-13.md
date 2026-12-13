# v2.2.8 build lane: dashboard completeness census + fixes (2026-12-13)

Lane: dashboard (sole writer for its files). Operator order: "go over the
dashboard and make sure we have all settings in there and work properly."
Caller interpretation (labelled): every user-facing setting reachable AND
functional in the dashboard (`/st`, `dashboard.lua`), where functional =
sandbox-proven read/write round-trip against the correct profile
key/namespace.

Baseline: tree at HEAD `23e8b17` (all v2.2.8 build lanes landed, harness
65/0 per dispatch). Read first: `bench/audit228_synthesis_2026-12-13.md`
(§2, §8), `bench/buildout228_consumables_2026-12-13.md` (§Dashboard
derivation), the combo/hud-defaults/racials lane reports,
`bench/lessons.md`, `desks/journal.md` tail. Dashboard verified against
`dashboard.lua` itself: **8 tabs** (Overview, Bars & Power, Theme &
Colors, HUD & Auras, Class & Guide, Design & Practice, Diagnostics,
About) — README's 7-tab claim omits Design & Practice (stale, noted in
residuals; README is outside this lane's write scope).

## Files changed (4, all in write scope)

| File | Change |
|---|---|
| `dashboard.lua` | 19 G3 wrong-key fixes; G1/G2 controls added (Bars masters + hand tuning + global latency/strata/class-module, HUD styling + side-HUD text/style + rotation label, Class & Guide per-class toggles/sliders/colors/cycles, Design practice controls, appearance flash color); classic HUD-preset fallback; item-icon branch; rotation_text refresh hook |
| `option_tables.lua` | Behaviour group: preset latency/strata/delay widgets restored (merge on copies, renumbered orders, guarded disabled); side-HUD builder gains font/text_size/text_outline/border_size (+ desaturate where the module ships it) |
| `tests/dashboard_state.lua` | 69 → 459 checks: generic sweeps over every control type, targeted G1/G2/G3 pins, druid/shaman/paladin second sandboxes |
| `tests/options_load_state.lua` | +8 checks (4132 → 4140): restored Behaviour widgets, side-HUD styling presence/gate |

`config_presets.lua` untouched: every added control's key either ships a
default already or is `== true`-gated nil-off at its consumer (verified
per key; `melee_bar_height` is deliberately unshipped — consumer nil-safe,
documented at `config_presets.lua:182`). Out of scope honoured:
`diag.lua` read-only (Diagnostics tab inventoried only, §Diagnostics),
`classes/*.lua` + consumers read-only, `Libs/`, `*.toc`, `tests/run.sh`
untouched. No git ops; full `run.sh` not run (orchestrator-owned).

## Census method (per surface)

- **(A) Shipped defaults**: brace-matched parse of `config_presets.lua`
  (`ST.class_defaults` 88 keys, `ST.bar_defaults` 69, per-class defaults:
  DRUID 90, PALADIN 102, WARRIOR 77, ROGUE 60, HUNTER 56, SHAMAN 50, stub
  classes 2–3) + `ST.defaults.profile` in `config.lua` (25 keys).
  397 scope-key rows after excluding hand-name/structural keys and the
  `hud_show_*` / `hud_forever_show_*` families (grouped separately below).
- **(B) Options widgets**: runtime dump — the real `set_opts()` tree built
  for all 9 classes in the `options_load_state` sandbox style (3,387
  widget instances, 459 distinct arg keys), supplemented statically for
  preset-table widgets the walk cannot see (`option_table_presets.lua`
  behaviour presets — see the clobber finding under Options fixes) and
  generated families (`hud_slot_toggles_for`, `weave_family_*`, combo).
- **(C) Dashboard controls**: static extraction of every spec table
  (Bars/HUD/Appearance/Design/Class lists) **plus runtime enumeration**
  for generated controls: the dashboard derives Main/Utility/Class-Tools
  per-ability cards from `get_hud_slots` / `UH.get_slots` /
  `CTH.get_slots` at build time (verified live in a sandbox loading the
  real modules: FG slots per class 15–25, UH 27–31 incl. 14 racials +
  3 consumables, CTH 4/class). Foreach generated key the census checks
  prefix + consumer gate, not just card existence.
- **(D) Consumers**: per-key grep over all product Lua excluding the
  definition/surface files (`config_presets`, `config`, `dashboard`,
  `option_tables`, `option_table_presets`). A key with zero hits there is
  dead (grep proof in §Dead keys). A db-read sweep (`db.<key>`,
  `cfg_val(db,"<key>")`, `rawget(db,"<key>")`, `profile.<key>`) over
  consumers additionally surfaced B-only/D-only keys the defaults parse
  cannot see (badge toggles etc. — §B-only universe).

Categories: **OK** consumer+dashboard (options or not), **G4**
dashboard-only functional (no options widget), **G1-residual**
consumer+options, no dashboard, **G2-residual** consumer, no widget
anywhere, **DEAD** zero consumers, **STRUCT** profile subtable. Pre-fix
the same extraction (any-class dashboard presence) counted 214 G1 / 31
G2 / 151 OK / 11 DEAD over the A-universe; that pass undercounts
per-class gaps (a paladin-only key counted present via another class's
list), so the per-fix lists below — each verified against its consumer —
are the authoritative pre-fix gaps. Post-fix final classification is the
Appendix (literal-match enumeration, sanity-checked against 12 known
present keys).

2.2.8 additions explicitly verified (brief STEP 1):
- `combo_points_enabled` + `combo_points_style` (rogue+druid): defaults
  ship (`config_presets.lua:473-474,1407-1408`), options widgets exist
  (`option_tables.lua:6422,6432`), consumers `classes/rogue.lua:1737,1776`,
  `classes/druid.lua:1703,1746` — **dashboard had neither** → G1, fixed.
- `consumable_*` (utility `kind=item` slots): derive automatically via
  `UH.get_slots` (`dashboard.lua` ability sections) — verified live;
  consumable lane already pinned the write. Icon was placeholder → G3
  cosmetic, fixed (item branch in `dashboard_slot_icon`).
- `racial_*`: UH race-gated merge feeds `get_slots`; dashboard cards
  derive for whatever the race gate returns (verified live: UnitRace nil
  → all 14 racials listed, matching the consumer's ungated fallback).
  Consumer gate `utility_hud.lua:985` (generic `utility_hud_show_` +
  slot.key) matches dashboard prefix exactly.
- `hud_forever_show_*` core defaults: every FG slot key has a shipped
  default (runtime enumeration vs presets: 0 missing; also pinned by
  `forever_hud_templates_state.lua:485`). Dashboard Main section on
  Forever uses `fg.get_hud_slots` union + `hud_forever_show_` prefix
  (`dashboard.lua:2165-2182`), getter `rawget == true` — correct against
  shipped defaults. Classic template slot keys likewise all defaulted
  (0 missing across 6 classes × 2 template sets). HUD preset buttons,
  however, were dead on classic (§G3-16).

## G3 fixes (dashboard control present but broken) — 19 items

| # | Control (tab) | Was → Now | Consumer evidence |
|---|---|---|---|
| 1 | Zoomed / Borderless Icons (HUD) | `hud_zoom_icons` → `hud_zoom` | `hud.lua:597,1219` read `hud_zoom`; key existed only in dashboard |
| 2 | Hide Blizzard Swing Timer (Bars) | class-table `hide_default_swing_timer` → profile `hide_blizzard_swing_timer` (+apply call) | `main.lua:3712` `db.profile.hide_blizzard_swing_timer`; option widget `option_tables.lua:1057` |
| 3 | Enemy Swing Bar (Bars) | class-table `show_enemy_swing` → profile `enemy_swing_enabled` | `enemy_swing.lua:261` reads profile key `== true` |
| 4 | Tick Counters (Overview) | class-table `show_tick_counters` → profile `diag_tick_counters` | `diag.lua:392` reads profile key; tip now states reload semantics |
| 5 | Show Snap Grid (Design) | `design_show_grid` → `design_grid_enabled` | `designmode.lua:106` |
| 6 | Snap to Elements (Design) | `design_snap_enabled` → `design_snap` | `designmode.lua:117` |
| 7 | Grid Step slider (Design) | `design_grid_step` (4–32, fb 16) → `design_grid` (8–64 step 8, fb 24) | `designmode.lua:109`; options range 8–64 |
| 8 | Mouse-Anchor Drag getter (Design) | `~= false` → `== true` | `designmode.lua:503,571` gate `== true` (nil = off); options getter agrees |
| 9 | Practice Badge (Design) | `practice_show_level_badge` → `practice_panel_badge` | `practice_ui.lua:1313` (`== true`, shipped true `config_presets.lua:205`) |
| 10 | Dragonspine Proc (Design) | `practice_dst_proc` → `practice_dst_enabled` | `practice_ui.lua:6342` seeds `ui.dst_enabled` from it |
| 11 | Spell Queue Window slider (Design) | `practice_spell_queue_ms` → `practice_spell_queue_window` seconds (×1000 display) | `practice_ui.lua:6318` reads `_window` seconds, default 0.4 |
| 12 | Rotation Display + Fight Timeline toggles (Design) | **removed** (zero consumers tree-wide; aids are in-panel buttons with no db key) | grep over product tree = 0 consumers (removal proof) |
| 13 | Melee Pair Height slider (Bars) | `melee_pair_height` → `melee_bar_height` | `bars.lua:311` `ST:melee_pair_height()` rawgets `melee_bar_height`; options widget writes it too (`option_tables.lua:8342` region) |
| 14 | Consecration/Exorcism Mana % sliders (Class/Paladin) | `nextaction_*_mana_pct` → `nextaction_filler_mana_*` | `classes/paladin.lua:3654,3657`, `nextaction.lua:51-52`; `_pct` keys had zero consumers |
| 15 | Bar Visual Theme Presets ×4 (Overview) | `ST.theme_presets` → `ST.THEME_PRESETS` | Presets live at `config_presets.lua:372`; options setter reads `ST.THEME_PRESETS` (`option_tables.lua:2193`). Lowercase read made all four buttons silent no-ops |
| 16 | Quick HUD Layout Presets (Overview) | exact-key only → alias fallback (`fury_core`/`twist_core`/`bleed_core`/`shot_rotation`, `full_*`, `minimal_glow`) | Classic `HUD_TEMPLATES` names differ per class (WARRIOR `fury_core`…, only rogue classic has verbatim core/full/minimal); buttons returned false silently on classic for 5/6 classes |
| 17 | Font Outline cycle (Appearance) | `"thick"` → `"thickoutline"` (+ monochrome choice) | `bars.lua:919-925` maps `none/outline/thickoutline/monochrome`; `"thick"` mapped to nil (silent no-outline). NOTE: options widget has the twin bug via `ST.outlines` (`thick_outline`) — preset file off-limits, STOP item in residuals |
| 18 | Item-kind ability icons (HUD cards) | placeholder swatch → `api.GetItemIcon(items[1..])` first-hit branch | Consumable lane flagged cosmetic follow-up; switch itself worked |
| 19 | GCD Markers toggle getter (Bars) | gcd1a-only → either marker on | Setter always wrote both keys; getter lied when only 1b was on (set via options) |

Each fix carries a regression pin in `tests/dashboard_state.lua` §11e
(write-correct-key + never-write-old-key assertions), mutation-proven
(M2 below reverts #1).

## G1/G2 additions (consumer had no dashboard surface)

All follow neighbouring constructors (`create_toggle_card` /
`create_slider_card` / `create_cycle_card` / `create_color_swatch_card`),
nil-safe reads matched to each consumer's gate, active-class keying via
`get_class_db`/`ST[ST.active_class]` only (wiring_check §10 green).

**Bars & Power** (`build_bars_page`): `power_bar_enabled` toggle
(`~=` false; consumer `power_bar.lua:174`), `weave_range_enabled` toggle
(tri-state mirror of the options getter: explicit wins, else
`ST.weave_range_default_enabled(player_class)`; consumer
`weave_range.lua:170,180`), `class_enabled` master, `enable_spec1/2`
cross-clearing pair (options parity, consumers `main.lua:451,456`), plus
an **Advanced Bar Tuning** section (target-hand, 33 controls):
hide-inactive ×6, swing-wrap ×2, show_behaviour/show_condition cycles,
center_text_key cycle, GCD anchor/mode cycles ×2 each (form mode labelled
druid-only), anchor point cycle, LSM texture cycles ×4 + text_font,
flash_duration, text offsets ×6, GCD marker width/height ×2, marker
color swatches ×2. Also a **Global Latency, Strata & Class Module**
section (profile namespace, refresh calls mirror the options
latency/strata setters): `class_activation` cycle (reload tip),
`gcd_marker_offset_mode`, `frame_strata`, `bar_full_delay` (ms slider),
`latency_linear_offset`, `latency_scale_factor`, `deadzone_scale_factor`,
`draw_level`.

**HUD & Auras** (`build_hud_page`, new sections after the ability
sections): *HUD Styling* — `hud_show_text`, `hud_match_bar_width`,
`hud_glow_enabled`, `hud_desaturate`, `hud_mana_tint`, `hud_range_tint`
toggles; `hud_visibility_key`, `hud_font` (LSM), `hud_text_outline`
cycles; `hud_text_size`, `hud_border_size` sliders; `hud_text_color`,
`hud_text_warn_color`, `hud_border_color` swatches. *Side HUDs* —
`utility_hud_show_text`, `class_tools_hud_show_text`,
`utility_hud_desaturate` (G2: consumers `utility_hud.lua:1116,1231`)
toggles; visibility/orientation/font/outline cycles ×2 HUDs;
`utility_hud_text_size`, `class_tools_hud_text_size`,
`class_tools_hud_scale`, `class_tools_hud_cols`,
`class_tools_hud_border_size`, `utility_hud_spacing`,
`class_tools_hud_spacing` sliders (font/text/outline/desaturate were G2 —
consumers in `utility_hud.lua:849-850,1231` / `class_tools_hud.lua:586,706`,
no widget anywhere). *Rotation Label* — enabled/locked toggles,
visibility/format/align/font/outline cycles, scale/size sliders, color;
x/y stay with Design-Mode drag (positional disposition below).
`refresh_hud_ui` now also calls `st.rotation_text.apply_settings`
(`rotationtext.lua:369`) so label edits apply live.

**Class & Guide** (`build_class_page`): toggles — DRUID: combo (custom
resolver getter: class module's own `combo_points_enabled(db)`, so the
legacy `show_druid_pips` tri-state renders truthfully), `use_form_colors`,
`form_vis_*` ×7; ROGUE: combo (same pattern); PALADIN: twist feedback,
success text/glow/sound enables, judgement marker, lag detection, AoW
glow, exo-ready gate, nextaction show_* ×3; SHAMAN: cooldown badges +
`weave_families` ×5 (custom nested-table get/set mirroring the options
`weave_family_getter/setter`, consumer `classes/shaman.lua:1766,2557`);
WARRIOR: debuff bars ×5 (Forever-default-off noted in tips), rampage
badge, hide-in-spec ×2; HUNTER: steady-shot tint enable. Sliders —
PALADIN: twist window padding, lag multiplier, success text size/time,
AoW glow ×3, success glow duration; SHAMAN: weave alphas ×2; ROGUE:
rupture min-TTD, shiv refresh; WARRIOR: bloodsurge glow ×3. Colors —
seal colors ×8 + twist colors ×5 + AoW (PALADIN), form colors ×6 +
tracker bars ×3 + insufficient rage (DRUID), rogue cues ×5, warrior
trackers ×6 + insufficient rage, hunter cast-bar color (0–1 domain
conversion on write — `hunter_ui.lua:1074` reads raw channels).
Cycles (new `CLASS_CYCLES` support): combo style (DRUID/ROGUE),
`druid_spec`/`warrior_spec`/`paladin_spec` (reload-labelled),
`twist_padding_mode`, `sound_channel`, twist sound choices (LSM sound
with static fallback), `guide_filler_shock` (earth/frost).

**Design & Practice** (`build_design_page`): `practice_aw_includes_pot/sob`
toggles (consumers `practice_ui.lua:7187,7193`), `practice_mode` cycle
(`practice_ui.lua:5089`), `practice_bl_delay` slider
(`practice_ui.lua:6595`), `practice_weapon_speed` +
`practice_result_duration` sliders, hit/miss color swatches with 0–1
write conversion (consumer feeds channels straight to `SetTextColor`,
`practice_ui.lua:7514` region).

**Theme & Colors**: `flash_color` swatch (consumer `bars.lua` via
`configure_bar_appearances`; key shipped in `bar_defaults`).

### B-only universe (options-widget keys with no shipped default)

459 distinct runtime arg keys vs 535 defaults-union names: most of the
difference is widget-id aliases (per-hand `mainhand_x` → `x`, execute
buttons, `progress_badge` → `practice_panel_badge`). The genuine
setting keys (all `== true` nil-off consumers, no shipped default —
dashboard `== true` getters are therefore exact, no presets change
needed): PALADIN `aow_exo_pulse_enabled` (`paladin.lua:875`),
`cd_icons_enabled` (`paladin.lua:3216`), `jotc_bar_enabled`
(`paladin.lua:3009`), `reseal_marker_enabled` (`paladin.lua:1379`),
`twist_score_enabled` (`paladin.lua:2109`), `twist_score_persist`
(`paladin.lua:393`), `twist_lust_override_enabled` (`paladin.lua:1789`);
DRUID `show_druid_gcd_tick/-maul_badge/-omen_glow/-shred_countdown/-ttd_readout`
(`druid.lua:2273-2279`); SHAMAN `show_shaman_dw_sync/-lust_status/-rockbiter_badge/-spell_positions/-stormstrike_bar/-wf_hold_tint`
(`shaman.lua:2032,2205,2316,2366,2502,2639`); WARRIOR
`show_warrior_bank_cue/-battle_shout_badge/-commanding_suppression/-desync_alert`
(`warrior.lua:3345,3537,3566,3588`), `guide_forever_rend_upkeep`
(`warrior.lua:4514`); HUNTER `hunter_bw_badge_enabled`,
`hunter_frenzy_stacks_enabled`, `hunter_iss_badge_enabled`,
`hunter_lnl_badge_enabled`, `hunter_oom_viper_badge_enabled`,
`hunter_readiness_badge_enabled`, `hunter_target_warning_enabled`,
`hunter_weave_prog_enabled` (consumers in `hunter_ui.lua`/`classes/hunter.lua`
as cited in-lane). All 30 added as Class & Guide toggles. Two B-only
widgets are **dead** (zero consumers tree-wide, grep-proven):
`hunter_multi_target` (known orphan, labelled as such in
`config_presets.lua:853` comment) and `hunter_shot_report` — no
dashboard control added; removal is a STOP item (residuals).
`hunter_trap_badge_enabled` (consumer-only, `hunter_ui.lua:1994`, no
widget anywhere) added as G2 dashboard toggle; its options widget is
filed in residuals. `warrior_execute_report` is an execute widget
(session toggle), not a setting — no action.

## Options fixes (`option_tables.lua`)

1. **Behaviour presets restored.** `construct_advanced_settings_table`
   merges latency/strata/delay preset widgets into `ST.behaviour_group`,
   but `generate_top_level_options_table` then **replaced**
   `ST.behaviour_group` wholesale, discarding them — consumers
   (`bar_full_delay` `main.lua:2126`, latency reads `main.lua:3313-3329`,
   `frame_strata`/`draw_level` in stance/power/hunter) had no reachable
   widget. The preset args are now captured before the assignment and
   merged back **on shallow copies** with renumbered orders (preset 3.x
   orders collide with the side-HUD builders; the suite's
   order-uniqueness pin caught exactly this) and a pcall-guarded
   `disabled` (the preset latency widget indexes `panel.db` unguarded
   and throws when probed without a panel — the HARDEN pins caught that
   the moment the widget became reachable). Preset tables themselves
   untouched (off-limits file).
2. **Side-HUD builder styling widgets.** `build_side_hud_options_args`
   gains font (LSM select), text_size, text_outline (`ST.outlines`),
   border_size for both HUDs, and desaturate gated on the module
   actually shipping the key (Utility yes, Class Tools no — no dead
   toggle grown). Consumers cited above.

No other options widgets were wrong-keyed in the audited set (the
family-aware `hud_slot_db_key` mapping and `hud_slot_toggles_for`
verified; UH/CTH per-ability toggles remain dashboard-only = G4,
accepted: dashboard is the primary surface and enumerates the same
slot lists).

## Diagnostics tab inventory (next lane owns the pane — read-only here)

Current structure (`dashboard.lua:3449-3478`, page key `diag`,
non-scroll plain frame):

- A boxed **FontString** (`diag_txt`) filled from
  `D.build_diag_text(ST)` (`dashboard.lua:820`): header line
  (version | family label; class | swing engine), then
  `ST.build_runtime_diag_lines()` if present, then
  `st.diag.collect_lines(ST, true)` if present.
- **Refresh** button re-runs `build_diag_text` into the FontString.
- **Print to Chat** button calls `cur:open_menu("diag")` (the chat
  report path in `main.lua`/`diag.lua`).
- A refresh hook re-sets the text on every `RefreshAll` (tab switch /
  any control toggle) — so the box is *mostly* current but only ever
  updates on dashboard interactions.
- **No copyable pane**: no EditBox, text is a FontString (not
  selectable/copyable in-game), no live ticking timer, no scroll (diag
  is not in `SCROLL_TABS`). Long output clips inside the box.
- This lane changed **nothing** in the diag block except the Overview
  Tick Counters toggle now writing the real `diag_tick_counters` key
  (G3-4; its tip states the reload semantics from `diag.lua:377-392`).

Seams the pane lane must preserve / can build on: `D.build_diag_text(ST)`
signature + output shape; `pages.diag` frame + `refresh_hooks` pattern;
`cur:open_menu("diag")` print path; non-scroll page (an EditBox pane
needs its own scroll handling); `diag_tick_counters` init-gate (counters
install at init — the toggle cannot take effect live; pane copy should
keep saying so).

## Tests & mutation evidence

Focused suites only (full `run.sh` is orchestrator-owned):

| Command | Result |
|---|---|
| `lua5.1 tests/dashboard_state.lua` | **459 checks, 0 failed, exit 0** |
| `lua5.1 tests/options_load_state.lua` | **4140 checks, 0 failed, exit 0** |
| `lua5.1 tests/wiring_check.lua` | **958 checks, 0 failures, exit 0** (1 accepted known defect, pre-existing) |
| `luacheck dashboard.lua option_tables.lua tests/dashboard_state.lua tests/options_load_state.lua` | **0 warnings / 0 errors** |
| `luac5.1 -p` (same 4 files) | clean |

New dashboard coverage: generic sweeps drive **every** toggle/ability
card (flip + flip-back), every slider (mid-value round-trip), every
cycle (advances), every swatch (picker opens + applies) across all tabs;
targeted pins per G3 fix (correct-key write + old-key untouched);
druid/shaman/paladin second sandboxes for class-scoped sections
(combo resolver tri-state, weave families nested table, twist toggles).
Sweep floors are asserted so an enumeration collapse fails loudly.
Pre-existing pins updated where behaviour intentionally changed:
`THEME_PRESETS` stub key name, profile stub table, `GetItemIcon` stub.

Mutation proofs (copy sans `Media/`/`docs/`/`.git`/`Libs/` under
`/tmp/opencode/dashmut/`, pristine copy re-verified 459/0 first, scratch
removed after):

| Mutation | Command | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 wrong-namespace in new control (combo setter writes `hud_show_combo_points`) | `lua5.1 tests/dashboard_state.lua` | `FAIL G1 combo_points_enabled: click writes combo_points_enabled=false (got nil, want false)` — 459 checks, 1 failed | 1 |
| M2 G3 fix reverted (`hud_zoom_icons` restored in getter+setter) | same | `FAIL G3 hud_zoom: toggle writes hud_zoom (got true, want false)`, `FAIL G3 hud_zoom: toggle never writes hud_zoom_icons (got false, want nil)` ×2 — 459 checks, 2 failed | 1 |
| M3 census-gap control removed (druid `combo_points_style` cycle entry deleted) | same | `FAIL G1 combo_points_style: the druid style cycle exists` — 457 checks, 1 failed | 1 |

Restored copy re-verified 459/0 after each mutation.

## Residuals / UNVERIFIED / STOP items

- **Positional x/y (26 residual G1 rows, accepted-with-rationale)**:
  `hud_x/y`, `utility_hud_x/y`, `class_tools_hud_x/y`,
  `rotation_label_x/y`, `nextaction_x/y` (×6 classes),
  `practice_panel_x/y` (×3 classes). No dashboard sliders added: Design
  Mode drag (footer button) is the positioning surface and writes these
  exact keys (`designmode.lua`); the swing bars' pre-existing dashboard
  x/y sliders are kept. If the orchestrator wants numeric parity with
  the options ranges, the shape is one slider per key in the existing
  sections — deliberately not landed this lane (24 more cards of noise
  against a working drag surface). **Orchestrator ruling welcome.**
- **STOP — dead shipped defaults (presets removal outside authorised
  scope)**: `bar_movement_mode` (`config_presets.lua:61`),
  `show_range_finder` (`config_presets.lua:353,1532,2065`),
  `gcd_marker_offset_scale_factor` + `gcd_marker_fixed_offset`
  (`config.lua:83-84`), `bar_x_offset` (stub-class defaults
  `config_presets.lua:1018,1343,1869`), `force_show_in_combat`
  (`config_presets.lua:895`) — zero consumers tree-wide (grep-proven,
  definitions only). Wire-not-strip verdict: purposeless, safe to
  delete in a presets-owned lane. `theme_preset` (hand key) is
  informational write-back from both preset surfaces — not dead, keep.
  `hud_template` (per-class) is the options select's widget id whose
  setter applies templates directly; dashboard equivalent is the
  Overview preset buttons — keep, documented here.
- **STOP — dead options widgets**: `hunter_multi_target`
  (`option_tables.lua:5913`) and `hunter_shot_report`
  (`option_tables.lua:5991` + header/desc) have zero consumers
  tree-wide. Removal shape: delete both widget blocks (and the
  `shot_report_header/desc`); options pins use floors so counts stay
  green; hunter suites may source-pin them — check before deleting.
- **STOP — `ST.outlines` dialect clash** (`option_table_presets.lua:27`,
  off-limits): its tokens (`_none/outline/thick_outline`) match the
  hud/utility/tools/rotation consumers but **not** `bars.lua:919`
  (`none/outline/thickoutline/monochrome`), so the *options* bar-text
  outline select writes two keys bars maps to nil. Dashboard cycle
  fixed (G3-17). Exact fix shapes for the owning lane: either teach
  bars.lua's map the preset tokens, or split the preset table per
  consumer dialect. Not landed (consumer + preset files off-limits).
- **Options parity filed**: `hunter_trap_badge_enabled` has a dashboard
  toggle but no options widget (consumer `hunter_ui.lua:1994` comment
  says "options pass wires the default"); same for the 30 B-only badge
  toggles' dashboard twins — options already has those (they came from
  there). Only the trap badge needs an options widget if parity is
  wanted.
- **Dashboard built-once class page**: pages (incl. Class & Guide +
  ability sections) build lazily on first `/st` open with that moment's
  `ST.player_class`/family/slot lists; changing class activation or
  spec afterwards needs a reload for the dashboard itself to rebuild
  (the underlying keys remain correct). Pre-existing behaviour, noted
  not fixed (frame lifecycle is outside the census fixes).
- **UNVERIFIED (in-client only)**: LSM-driven cycles (fonts/textures/
  sounds) enumerate from `LSM:HashTable` at runtime — sandbox proves
  the fallback path only; secret-value behaviour of `api.GetItemIcon`
  on Forever (guarded pcall + secret check, worst case placeholder);
  `class_activation`/`druid_spec`-family cycles apply on reload exactly
  as their tips state (consumers resolve at init) — reload behaviour
  itself is in-client.
- **README tab count** (7 vs actual 8) and the stale
  `dashboard.lua` header comment ("6 sidebar tabs", line 3) — docs
  outside write scope; header comment left untouched to keep the diff
  functional. Filed for the docs pass.

## Appendix — final census (A-universe, 397 rows)

Method: per-key literal/control extraction from final `dashboard.lua`
(sanity-checked: 12 known-present keys all classify dashboard=Y),
options from the runtime dump + builder supplements, consumers by grep
excluding definition/surface files. `hud_show_*` / `hud_forever_show_*`
families excluded here and summarised after the table (all OK:
generated dashboard cards, generated options toggles, shipped defaults
complete — counts per class in the family summary). G4 = functional
dashboard-only (accepted). G1-residual = the 26 positional x/y rows
(rationale above). DEAD = 4 defined-never-read keys + `theme_preset`
(informational write-back) + `hud_template` ×6 (widget-id, dashboard
equivalent = Overview presets).

| Scope | Key | Options | Dashboard | Consumer | Category |
|---|---|---|---|---|---|
| DRUID | `combo_points_enabled` | Y | Y | Y | OK |
| DRUID | `combo_points_style` | Y | Y | Y | OK |
| DRUID | `druid_energy_tick_color` | Y | Y | Y | OK |
| DRUID | `druid_mangle_bar_color` | Y | Y | Y | OK |
| DRUID | `druid_rake_bar_color` | Y | Y | Y | OK |
| DRUID | `druid_rip_bar_color` | Y | Y | Y | OK |
| DRUID | `enable_maul_color` | Y | Y | Y | OK |
| DRUID | `form_color_bear` | Y | Y | Y | OK |
| DRUID | `form_color_cat` | Y | Y | Y | OK |
| DRUID | `form_color_flight` | Y | Y | Y | OK |
| DRUID | `form_color_moonkin` | Y | Y | Y | OK |
| DRUID | `form_color_travel` | Y | Y | Y | OK |
| DRUID | `form_color_tree` | Y | Y | Y | OK |
| DRUID | `form_vis_bear` | Y | Y | Y | OK |
| DRUID | `form_vis_cat` | Y | Y | Y | OK |
| DRUID | `form_vis_flight` | Y | Y | Y | OK |
| DRUID | `form_vis_moonkin` | Y | Y | Y | OK |
| DRUID | `form_vis_normal` | Y | Y | Y | OK |
| DRUID | `form_vis_travel` | Y | Y | Y | OK |
| DRUID | `form_vis_tree` | Y | Y | Y | OK |
| DRUID | `guide_rake_refresh` | Y | Y | Y | OK |
| DRUID | `guide_rip_min_cp` | Y | Y | Y | OK |
| DRUID | `guide_rip_refresh` | Y | Y | Y | OK |
| DRUID | `insufficient_rage_color` | Y | Y | Y | OK |
| DRUID | `maul_color` | Y | Y | Y | OK |
| DRUID | `nextaction_enabled` | Y | Y | Y | OK |
| DRUID | `nextaction_icon_size` | Y | Y | Y | OK |
| DRUID | `nextaction_locked` | Y | Y | Y | OK |
| DRUID | `nextaction_visibility_key` | Y | Y | Y | OK |
| DRUID | `practice_result_color_hit` | Y | Y | Y | OK |
| DRUID | `practice_result_color_miss` | Y | Y | Y | OK |
| DRUID | `practice_result_duration` | Y | Y | Y | OK |
| DRUID | `practice_result_text_size` | Y | Y | Y | OK |
| DRUID | `practice_weapon_speed` | Y | Y | Y | OK |
| DRUID | `show_druid_energy_tick` | Y | Y | Y | OK |
| DRUID | `show_druid_form_label` | Y | Y | Y | OK |
| DRUID | `show_druid_mangle_bar` | Y | Y | Y | OK |
| DRUID | `show_druid_rake_bar` | Y | Y | Y | OK |
| DRUID | `show_druid_rip_bar` | Y | Y | Y | OK |
| DRUID | `use_form_colors` | Y | Y | Y | OK |
| HUNTER | `enable_raptor_strike_color` | Y | Y | Y | OK |
| HUNTER | `enable_steady_shot_color` | Y | Y | Y | OK |
| HUNTER | `hunter_aspect_icon_enabled` | Y | Y | Y | OK |
| HUNTER | `hunter_cast_bar_color` | Y | Y | Y | OK |
| HUNTER | `hunter_cast_bar_enabled` | Y | Y | Y | OK |
| HUNTER | `hunter_cast_bar_height` | Y | Y | Y | OK |
| HUNTER | `hunter_cast_zone_enabled` | Y | Y | Y | OK |
| HUNTER | `hunter_melee_stack` | Y | Y | Y | OK |
| HUNTER | `hunter_range_helper_enabled` | Y | Y | Y | OK |
| HUNTER | `hunter_rapid_fire_bar_enabled` | Y | Y | Y | OK |
| HUNTER | `nextaction_enabled` | Y | Y | Y | OK |
| HUNTER | `nextaction_icon_size` | Y | Y | Y | OK |
| HUNTER | `nextaction_locked` | Y | Y | Y | OK |
| HUNTER | `nextaction_visibility_key` | Y | Y | Y | OK |
| HUNTER | `practice_result_color_hit` | Y | Y | Y | OK |
| HUNTER | `practice_result_color_miss` | Y | Y | Y | OK |
| HUNTER | `practice_result_duration` | Y | Y | Y | OK |
| HUNTER | `practice_result_text_size` | Y | Y | Y | OK |
| HUNTER | `raptor_strike_color` | Y | Y | Y | OK |
| HUNTER | `steady_shot_color` | Y | Y | Y | OK |
| HUNTER | `weave_range_enabled` | Y | Y | Y | OK |
| MAGE | `class_enabled` | Y | Y | Y | OK |
| PALADIN | `aow_glow_color` | Y | Y | Y | OK |
| PALADIN | `aow_glow_freq` | Y | Y | Y | OK |
| PALADIN | `aow_glow_line_length` | Y | Y | Y | OK |
| PALADIN | `aow_glow_nlines` | Y | Y | Y | OK |
| PALADIN | `judgement_marker_enabled` | Y | Y | Y | OK |
| PALADIN | `lag_detection_enabled` | Y | Y | Y | OK |
| PALADIN | `lag_multiplier` | Y | Y | Y | OK |
| PALADIN | `lag_offset` | Y | Y | Y | OK |
| PALADIN | `nextaction_cs_max_delay_ms` | Y | Y | Y | OK |
| PALADIN | `nextaction_enabled` | Y | Y | Y | OK |
| PALADIN | `nextaction_filler_mana_consecration` | Y | Y | Y | OK |
| PALADIN | `nextaction_filler_mana_exorcism` | Y | Y | Y | OK |
| PALADIN | `nextaction_hold_enabled` | Y | Y | Y | OK |
| PALADIN | `nextaction_icon_size` | Y | Y | Y | OK |
| PALADIN | `nextaction_locked` | Y | Y | Y | OK |
| PALADIN | `nextaction_reaction_time_ms` | Y | Y | Y | OK |
| PALADIN | `nextaction_show_fillers` | Y | Y | Y | OK |
| PALADIN | `nextaction_show_judgement` | Y | Y | Y | OK |
| PALADIN | `nextaction_show_label` | Y | Y | Y | OK |
| PALADIN | `nextaction_show_rotation_text` | Y | Y | Y | OK |
| PALADIN | `nextaction_visibility_key` | Y | Y | Y | OK |
| PALADIN | `paladin_spec` | Y | Y | Y | OK |
| PALADIN | `practice_result_color_hit` | Y | Y | Y | OK |
| PALADIN | `practice_result_color_miss` | Y | Y | Y | OK |
| PALADIN | `practice_result_duration` | Y | Y | Y | OK |
| PALADIN | `practice_result_text_size` | Y | Y | Y | OK |
| PALADIN | `practice_weapon_speed` | Y | Y | Y | OK |
| PALADIN | `require_exo_ready` | Y | Y | Y | OK |
| PALADIN | `seal_icons_enabled` | Y | Y | Y | OK |
| PALADIN | `sob_color` | Y | Y | Y | OK |
| PALADIN | `soc_color` | Y | Y | Y | OK |
| PALADIN | `soj_color` | Y | Y | Y | OK |
| PALADIN | `sol_color` | Y | Y | Y | OK |
| PALADIN | `sor_color` | Y | Y | Y | OK |
| PALADIN | `sotc_color` | Y | Y | Y | OK |
| PALADIN | `sound_channel` | Y | Y | Y | OK |
| PALADIN | `sov_color` | Y | Y | Y | OK |
| PALADIN | `sow_color` | Y | Y | Y | OK |
| PALADIN | `twist_color_cant` | Y | Y | Y | OK |
| PALADIN | `twist_color_twisting` | Y | Y | Y | OK |
| PALADIN | `twist_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_feedback_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_mana_threshold_pct` | Y | Y | Y | OK |
| PALADIN | `twist_marker_color` | Y | Y | Y | OK |
| PALADIN | `twist_marker_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_padding_mode` | Y | Y | Y | OK |
| PALADIN | `twist_sound_choice` | Y | Y | Y | OK |
| PALADIN | `twist_sound_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_success_glow_color` | Y | Y | Y | OK |
| PALADIN | `twist_success_glow_duration` | Y | Y | Y | OK |
| PALADIN | `twist_success_glow_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_success_sound_choice` | Y | Y | Y | OK |
| PALADIN | `twist_success_sound_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_success_text_color` | Y | Y | Y | OK |
| PALADIN | `twist_success_text_duration` | Y | Y | Y | OK |
| PALADIN | `twist_success_text_enabled` | Y | Y | Y | OK |
| PALADIN | `twist_success_text_size` | Y | Y | Y | OK |
| PALADIN | `twist_window_padding_ms` | Y | Y | Y | OK |
| PALADIN | `use_aow_glow` | Y | Y | Y | OK |
| PALADIN | `use_seal_colors` | Y | Y | Y | OK |
| PRIEST | `class_enabled` | Y | Y | Y | OK |
| ROGUE | `combo_points_enabled` | Y | Y | Y | OK |
| ROGUE | `combo_points_style` | Y | Y | Y | OK |
| ROGUE | `nextaction_enabled` | Y | Y | Y | OK |
| ROGUE | `nextaction_icon_size` | Y | Y | Y | OK |
| ROGUE | `nextaction_locked` | Y | Y | Y | OK |
| ROGUE | `nextaction_visibility_key` | Y | Y | Y | OK |
| ROGUE | `rogue_ea_duty` | Y | Y | Y | OK |
| ROGUE | `rogue_ea_refresh` | Y | Y | Y | OK |
| ROGUE | `rogue_energy_tick_color` | Y | Y | Y | OK |
| ROGUE | `rogue_finisher_min_cp` | Y | Y | Y | OK |
| ROGUE | `rogue_poison_color` | Y | Y | Y | OK |
| ROGUE | `rogue_pool_band_post` | Y | Y | Y | OK |
| ROGUE | `rogue_pool_band_pre` | Y | Y | Y | OK |
| ROGUE | `rogue_pool_tint_color` | Y | Y | Y | OK |
| ROGUE | `rogue_rupture_min_ttd` | Y | Y | Y | OK |
| ROGUE | `rogue_rupture_refresh` | Y | Y | Y | OK |
| ROGUE | `rogue_shiv_refresh` | Y | Y | Y | OK |
| ROGUE | `rogue_ss_color` | Y | Y | Y | OK |
| ROGUE | `rogue_swap_color` | Y | Y | Y | OK |
| ROGUE | `rogue_tea_energy_max` | Y | Y | Y | OK |
| ROGUE | `show_rogue_energy_tick` | Y | Y | Y | OK |
| ROGUE | `show_rogue_poison_cue` | Y | Y | Y | OK |
| ROGUE | `show_rogue_pool_tint` | Y | Y | Y | OK |
| ROGUE | `show_rogue_ss_window` | Y | Y | Y | OK |
| ROGUE | `show_rogue_swap_cue` | Y | Y | Y | OK |
| SHAMAN | `guide_filler_shock` | Y | Y | Y | OK |
| SHAMAN | `guide_flameshock_refresh` | Y | Y | Y | OK |
| SHAMAN | `nextaction_enabled` | Y | Y | Y | OK |
| SHAMAN | `nextaction_icon_size` | Y | Y | Y | OK |
| SHAMAN | `nextaction_locked` | Y | Y | Y | OK |
| SHAMAN | `nextaction_visibility_key` | Y | Y | Y | OK |
| SHAMAN | `show_shaman_breakpoint_markers` | Y | Y | Y | OK |
| SHAMAN | `show_shaman_cooldown_badges` | Y | Y | Y | OK |
| SHAMAN | `show_shaman_flame_shock_bar` | Y | Y | Y | OK |
| SHAMAN | `show_shaman_shield_charges` | Y | Y | Y | OK |
| SHAMAN | `show_shaman_windfury_icd` | Y | Y | Y | OK |
| SHAMAN | `weave_enabled` | Y | Y | Y | OK |
| SHAMAN | `weave_marker_alpha` | Y | Y | Y | OK |
| SHAMAN | `weave_marker_size` | Y | Y | Y | OK |
| SHAMAN | `weave_mw_enabled` | Y | Y | Y | OK |
| SHAMAN | `weave_spark_alpha` | Y | Y | Y | OK |
| SHAMAN | `weave_spark_height` | Y | Y | Y | OK |
| SHAMAN | `weave_spark_width` | Y | Y | Y | OK |
| WARLOCK | `class_enabled` | Y | Y | Y | OK |
| WARRIOR | `bloodsurge_glow_color` | Y | Y | Y | OK |
| WARRIOR | `bloodsurge_glow_freq` | Y | Y | Y | OK |
| WARRIOR | `bloodsurge_glow_line_length` | Y | Y | Y | OK |
| WARRIOR | `bloodsurge_glow_nlines` | Y | Y | Y | OK |
| WARRIOR | `cleave_color` | Y | Y | Y | OK |
| WARRIOR | `enable_cleave_color` | Y | Y | Y | OK |
| WARRIOR | `enable_hs_color` | Y | Y | Y | OK |
| WARRIOR | `guide_execute_pct` | Y | Y | Y | OK |
| WARRIOR | `hide_in_arms_spec` | Y | Y | Y | OK |
| WARRIOR | `hide_in_tank_spec` | Y | Y | Y | OK |
| WARRIOR | `hs_color` | Y | Y | Y | OK |
| WARRIOR | `insufficient_rage_color` | Y | Y | Y | OK |
| WARRIOR | `nextaction_enabled` | Y | Y | Y | OK |
| WARRIOR | `nextaction_icon_size` | Y | Y | Y | OK |
| WARRIOR | `nextaction_locked` | Y | Y | Y | OK |
| WARRIOR | `nextaction_visibility_key` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_deep_wounds_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_demo_shout_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_overpower_flash` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_rampage_badge` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_rend_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_shield_block_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_slam_cast_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_sunder_armor_bar` | Y | Y | Y | OK |
| WARRIOR | `show_warrior_thunder_clap_bar` | Y | Y | Y | OK |
| WARRIOR | `use_bloodsurge_glow` | Y | Y | Y | OK |
| WARRIOR | `warrior_deep_wounds_bar_color` | Y | Y | Y | OK |
| WARRIOR | `warrior_demo_shout_bar_color` | Y | Y | Y | OK |
| WARRIOR | `warrior_rend_bar_color` | Y | Y | Y | OK |
| WARRIOR | `warrior_shield_block_bar_color` | Y | Y | Y | OK |
| WARRIOR | `warrior_spec` | Y | Y | Y | OK |
| WARRIOR | `warrior_sunder_armor_bar_color` | Y | Y | Y | OK |
| WARRIOR | `warrior_thunder_clap_bar_color` | Y | Y | Y | OK |
| bar_defaults | `background_color` | Y | Y | Y | OK |
| bar_defaults | `background_texture_key` | Y | Y | Y | OK |
| bar_defaults | `bar_color_default` | Y | Y | Y | OK |
| bar_defaults | `bar_color_gcd` | Y | Y | Y | OK |
| bar_defaults | `bar_height` | Y | Y | Y | OK |
| bar_defaults | `bar_texture_key` | Y | Y | Y | OK |
| bar_defaults | `bar_width` | Y | Y | Y | OK |
| bar_defaults | `border_color` | Y | Y | Y | OK |
| bar_defaults | `border_texture_key` | Y | Y | Y | OK |
| bar_defaults | `border_width` | Y | Y | Y | OK |
| bar_defaults | `center_text_enabled` | Y | Y | Y | OK |
| bar_defaults | `center_text_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `center_text_key` | Y | Y | Y | OK |
| bar_defaults | `center_text_x_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `center_text_y_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `deadzone_bar_color` | Y | Y | Y | OK |
| bar_defaults | `deadzone_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `deadzone_texture_key` | Y | Y | Y | OK |
| bar_defaults | `dim_alpha` | Y | Y | Y | OK |
| bar_defaults | `dim_oor` | Y | Y | Y | OK |
| bar_defaults | `enable_deadzone` | Y | Y | Y | OK |
| bar_defaults | `enable_flash` | Y | Y | Y | OK |
| bar_defaults | `enabled` | Y | Y | Y | OK |
| bar_defaults | `flash_color` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_anchor` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_color` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_enabled` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_fractional_height` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_mode` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_marker_width` | Y | Y | Y | OK |
| bar_defaults | `gcd1a_swing_anchor_wrap` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_anchor` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_color` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_enabled` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_fractional_height` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_mode` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_marker_width` | Y | Y | Y | OK |
| bar_defaults | `gcd1b_swing_anchor_wrap` | Y | Y | Y | OK |
| bar_defaults | `gcd_texture_key` | Y | Y | Y | OK |
| bar_defaults | `left_text_enabled` | Y | Y | Y | OK |
| bar_defaults | `left_text_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `left_text_key` | Y | Y | Y | OK |
| bar_defaults | `left_text_x_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `left_text_y_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `require_in_range` | Y | Y | Y | OK |
| bar_defaults | `right_text_enabled` | Y | Y | Y | OK |
| bar_defaults | `right_text_hide_inactive` | Y | Y | Y | OK |
| bar_defaults | `right_text_key` | Y | Y | Y | OK |
| bar_defaults | `right_text_x_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `right_text_y_percent_offset` | Y | Y | Y | OK |
| bar_defaults | `show_behaviour` | Y | Y | Y | OK |
| bar_defaults | `show_condition` | Y | Y | Y | OK |
| bar_defaults | `show_gcd_underlay` | Y | Y | Y | OK |
| bar_defaults | `show_spark` | Y | Y | Y | OK |
| bar_defaults | `spark_color` | Y | Y | Y | OK |
| bar_defaults | `text_color` | Y | Y | Y | OK |
| bar_defaults | `text_font` | Y | Y | Y | OK |
| bar_defaults | `text_outline_key` | Y | Y | Y | OK |
| bar_defaults | `text_size` | Y | Y | Y | OK |
| class_defaults | `aura_icons_enabled` | Y | Y | Y | OK |
| class_defaults | `aura_icons_grow` | Y | Y | Y | OK |
| class_defaults | `aura_icons_height` | Y | Y | Y | OK |
| class_defaults | `aura_icons_show_debuffs` | Y | Y | Y | OK |
| class_defaults | `aura_icons_size` | Y | Y | Y | OK |
| class_defaults | `aura_icons_spacing` | Y | Y | Y | OK |
| class_defaults | `class_activation` | Y | Y | Y | OK |
| class_defaults | `class_enabled` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_border_size` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_cols` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_enabled` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_font` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_icon_size` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_locked` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_orientation` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_scale` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_show_text` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_spacing` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_text_outline` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_text_size` | Y | Y | Y | OK |
| class_defaults | `class_tools_hud_visibility_key` | Y | Y | Y | OK |
| class_defaults | `design_grid` | Y | Y | Y | OK |
| class_defaults | `design_grid_enabled` | Y | Y | Y | OK |
| class_defaults | `design_snap` | Y | Y | Y | OK |
| class_defaults | `design_snap_threshold` | Y | Y | Y | OK |
| class_defaults | `enable_spec1` | Y | Y | Y | OK |
| class_defaults | `enable_spec2` | Y | Y | Y | OK |
| class_defaults | `hud_border_color` | Y | Y | Y | OK |
| class_defaults | `hud_border_size` | Y | Y | Y | OK |
| class_defaults | `hud_desaturate` | Y | Y | Y | OK |
| class_defaults | `hud_enabled` | Y | Y | Y | OK |
| class_defaults | `hud_font` | Y | Y | Y | OK |
| class_defaults | `hud_glow_enabled` | Y | Y | Y | OK |
| class_defaults | `hud_icon_size` | Y | Y | Y | OK |
| class_defaults | `hud_locked` | Y | Y | Y | OK |
| class_defaults | `hud_mana_tint` | Y | Y | Y | OK |
| class_defaults | `hud_match_bar_width` | Y | Y | Y | OK |
| class_defaults | `hud_orientation` | Y | Y | Y | OK |
| class_defaults | `hud_range_tint` | Y | Y | Y | OK |
| class_defaults | `hud_scale` | Y | Y | Y | OK |
| class_defaults | `hud_spacing` | Y | Y | Y | OK |
| class_defaults | `hud_text_color` | Y | Y | Y | OK |
| class_defaults | `hud_text_outline` | Y | Y | Y | OK |
| class_defaults | `hud_text_size` | Y | Y | Y | OK |
| class_defaults | `hud_text_warn_color` | Y | Y | Y | OK |
| class_defaults | `hud_visibility_key` | Y | Y | Y | OK |
| class_defaults | `hud_zoom` | Y | Y | Y | OK |
| class_defaults | `power_bar_enabled` | Y | Y | Y | OK |
| class_defaults | `power_bar_height` | Y | Y | Y | OK |
| class_defaults | `power_bar_text_enabled` | Y | Y | Y | OK |
| class_defaults | `practice_panel_badge` | Y | Y | Y | OK |
| class_defaults | `rotation_label_align` | Y | Y | Y | OK |
| class_defaults | `rotation_label_color` | Y | Y | Y | OK |
| class_defaults | `rotation_label_enabled` | Y | Y | Y | OK |
| class_defaults | `rotation_label_font` | Y | Y | Y | OK |
| class_defaults | `rotation_label_format` | Y | Y | Y | OK |
| class_defaults | `rotation_label_locked` | Y | Y | Y | OK |
| class_defaults | `rotation_label_outline` | Y | Y | Y | OK |
| class_defaults | `rotation_label_scale` | Y | Y | Y | OK |
| class_defaults | `rotation_label_size` | Y | Y | Y | OK |
| class_defaults | `rotation_label_visibility_key` | Y | Y | Y | OK |
| class_defaults | `stance_icon_enabled` | Y | Y | Y | OK |
| class_defaults | `timers_locked` | Y | Y | Y | OK |
| class_defaults | `utility_hud_border_size` | Y | Y | Y | OK |
| class_defaults | `utility_hud_cols` | Y | Y | Y | OK |
| class_defaults | `utility_hud_desaturate` | Y | Y | Y | OK |
| class_defaults | `utility_hud_enabled` | Y | Y | Y | OK |
| class_defaults | `utility_hud_font` | Y | Y | Y | OK |
| class_defaults | `utility_hud_icon_size` | Y | Y | Y | OK |
| class_defaults | `utility_hud_locked` | Y | Y | Y | OK |
| class_defaults | `utility_hud_orientation` | Y | Y | Y | OK |
| class_defaults | `utility_hud_scale` | Y | Y | Y | OK |
| class_defaults | `utility_hud_show_text` | Y | Y | Y | OK |
| class_defaults | `utility_hud_spacing` | Y | Y | Y | OK |
| class_defaults | `utility_hud_text_outline` | Y | Y | Y | OK |
| class_defaults | `utility_hud_text_size` | Y | Y | Y | OK |
| class_defaults | `utility_hud_visibility_key` | Y | Y | Y | OK |
| class_defaults | `weave_range_enabled` | Y | Y | Y | OK |
| profile_profile | `bar_full_delay` | Y | Y | Y | OK |
| profile_profile | `diag_tick_counters` | Y | Y | Y | OK |
| profile_profile | `draw_level` | Y | Y | Y | OK |
| profile_profile | `enabled` | Y | Y | Y | OK |
| profile_profile | `enemy_swing_enabled` | Y | Y | Y | OK |
| profile_profile | `frame_strata` | Y | Y | Y | OK |
| profile_profile | `gcd_marker_offset_mode` | Y | Y | Y | OK |
| profile_profile | `hide_blizzard_swing_timer` | Y | Y | Y | OK |
| profile_profile | `latency_linear_offset` | Y | Y | Y | OK |
| profile_profile | `welcome_message` | Y | Y | Y | OK |
| DRUID | `druid_spec` | — | Y | Y | G4 |
| SHAMAN | `weave_families` | — | Y | Y | G4 |
| bar_defaults | `flash_duration` | — | Y | Y | G4 |
| bar_defaults | `point` | — | Y | Y | G4 |
| bar_defaults | `scale` | — | Y | Y | G4 |
| bar_defaults | `spark_width` | — | Y | Y | G4 |
| bar_defaults | `x` | — | Y | Y | G4 |
| bar_defaults | `y` | — | Y | Y | G4 |
| profile_profile | `deadzone_scale_factor` | — | Y | Y | G4 |
| profile_profile | `latency_scale_factor` | — | Y | Y | G4 |
| DRUID | `nextaction_x` | Y | — | Y | G1-residual |
| DRUID | `nextaction_y` | Y | — | Y | G1-residual |
| DRUID | `practice_panel_x` | Y | — | Y | G1-residual |
| DRUID | `practice_panel_y` | Y | — | Y | G1-residual |
| HUNTER | `nextaction_x` | Y | — | Y | G1-residual |
| HUNTER | `nextaction_y` | Y | — | Y | G1-residual |
| HUNTER | `practice_panel_x` | Y | — | Y | G1-residual |
| HUNTER | `practice_panel_y` | Y | — | Y | G1-residual |
| PALADIN | `nextaction_x` | Y | — | Y | G1-residual |
| PALADIN | `nextaction_y` | Y | — | Y | G1-residual |
| PALADIN | `practice_panel_x` | Y | — | Y | G1-residual |
| PALADIN | `practice_panel_y` | Y | — | Y | G1-residual |
| ROGUE | `nextaction_x` | Y | — | Y | G1-residual |
| ROGUE | `nextaction_y` | Y | — | Y | G1-residual |
| SHAMAN | `nextaction_x` | Y | — | Y | G1-residual |
| SHAMAN | `nextaction_y` | Y | — | Y | G1-residual |
| WARRIOR | `nextaction_x` | Y | — | Y | G1-residual |
| WARRIOR | `nextaction_y` | Y | — | Y | G1-residual |
| class_defaults | `class_tools_hud_x` | Y | — | Y | G1-residual |
| class_defaults | `class_tools_hud_y` | Y | — | Y | G1-residual |
| class_defaults | `hud_x` | Y | — | Y | G1-residual |
| class_defaults | `hud_y` | Y | — | Y | G1-residual |
| class_defaults | `rotation_label_x` | Y | — | Y | G1-residual |
| class_defaults | `rotation_label_y` | Y | — | Y | G1-residual |
| class_defaults | `utility_hud_x` | Y | — | Y | G1-residual |
| class_defaults | `utility_hud_y` | Y | — | Y | G1-residual |
| DRUID | `hud_template` | Y | — | — | DEAD |
| HUNTER | `hud_template` | Y | — | — | DEAD |
| PALADIN | `hud_template` | Y | — | — | DEAD |
| ROGUE | `hud_template` | Y | — | — | DEAD |
| SHAMAN | `hud_template` | Y | — | — | DEAD |
| WARRIOR | `hud_template` | Y | — | — | DEAD |
| bar_defaults | `show_range_finder` | — | — | — | DEAD |
| bar_defaults | `theme_preset` | Y | Y | — | DEAD |
| class_defaults | `bar_movement_mode` | — | — | — | DEAD |
| profile_profile | `gcd_marker_fixed_offset` | — | — | — | DEAD |
| profile_profile | `gcd_marker_offset_scale_factor` | — | — | — | DEAD |
| profile_profile | `practice` | — | — | Y | STRUCT |

### Generated HUD families (grouped)

| Class | `hud_show_*` defaults | `hud_forever_show_*` defaults | Dashboard | Options | Consumer |
|---|---|---|---|---|---|
| WARRIOR | 14 | 24 | generated cards (`hud_show_`) | `hud_slot_toggles_for` | `hud.lua` (`icon_should_show`) |
| PALADIN | 19 | 15 | generated cards | same | same |
| HUNTER | 9 | 18 | generated cards | same | same |
| SHAMAN | 11 | 15 | generated cards | same | same |
| DRUID | 16 | 25 | generated cards | same | same |
| ROGUE | 13 | 16 | generated cards | same | same |

Slot-key ↔ default completeness verified by runtime enumeration
(Forever: `FG.get_hud_slots` union per class, 0 missing defaults;
classic: template slot keys, 0 missing). Utility/Class-Tools families
(`utility_hud_show_*`, `class_tools_hud_show_*`) have no shipped
defaults by design (nil = shown, consumers gate `~= false` at
`utility_hud.lua:985` / `class_tools_hud.lua:716`) and no options
widgets (G4, accepted): dashboard cards enumerate from
`get_slots(active_cls)` incl. racials (race-gated) and consumables
(item-kind) — runtime-verified in §Census method.

**Verdict:** landed, focused-green (459/0 dashboard, 4140/0 options,
958/0 wiring, luacheck 0/0), mutation-proven. Every shipped setting key
with a consumer is now reachable and sandbox-proven functional in the
dashboard, except the 26 positional x/y keys (Design-Mode drag surface,
ruling welcome) — and every dashboard control that existed but wrote a
dead key (19 items) now writes the consumer's real key.

## REPAIR (2026-12-13, orchestrator reconcile follow-up)

**Defect:** `lua5.1 tests/paladin_state.lua` crashed at
`option_tables.lua:740: attempt to call method 'HashTable' (a nil value)`
in `build_side_hud_options_args` (:452), called from
`generate_top_level_options_table`, exercised by
`tests/paladin_state.lua:2549`. Full harness was 65 steps / 1 failed
(paladin_state only); this lane's focused suites missed it because
`options_load_state`'s LSM stub provides `HashTable` while
`paladin_state`'s stub provides `Fetch` only (`tests/paladin_state.lua:375-394`).

**Root cause:** the new side-HUD font widget copied the house pattern
`values = LSM:HashTable("font")` evaluated bare at table-build time.
Every pre-existing font select does the same
(`option_tables.lua:2848,3083,4350,4759` region,
`option_table_presets.lua:471`), but none of those builders runs under
paladin_state's sandbox — `generate_top_level_options_table` reaching
the side-HUD builder was the first build-time `HashTable` call there.

**Fix (precedent-mirroring, guarded):** keep `dialogControl =
"LSM30_Font"` and the `values = LSM:HashTable("font")` table identical
when LSM is complete; short-circuit when the method is absent:

```lua
values = (type(LSM) == "table" and type(LSM.HashTable) == "function")
    and LSM:HashTable("font") or nil,
```

(`option_tables.lua:746` region, with the rationale in a comment at the
site.) Widget functionally identical where LSM is complete; the
`options_load_state` walk still sees a real values table there. Audit
of this lane's other added build-time calls: the Behaviour merge uses
only table ops + pcall-wrapped disabled copies; `ST.outlines` is a
nil-safe read; dashboard `lsm_choices` was already type/pcall-guarded.
No other hazard found.

**Proof (exact commands/exits):**

| Command | Result |
|---|---|
| `lua5.1 tests/paladin_state.lua` | **PASS (1367 checks), exit 0** |
| `lua5.1 tests/options_load_state.lua` | **4140 checks, 0 failed, exit 0** (count unchanged) |
| `lua5.1 tests/dashboard_state.lua` | **459 checks, 0 failed, exit 0 / PASS** (count unchanged) |
| `luacheck option_tables.lua` | **0 warnings / 0 errors** |
| `luac5.1 -p option_tables.lua` | clean |

**Mutation** (copy under `/tmp/opencode/dashmut/` incl. `Libs/`, sans
`Media/`/`docs/`/`.git`; pristine copy re-verified first):

| Mutation | Command | Output | Exit |
|---|---|---|---|
| Guard removed (bare `values = LSM:HashTable("font")` restored) | `lua5.1 tests/paladin_state.lua` | `lua5.1: tests/../option_tables.lua:746: attempt to call method 'HashTable' (a nil value)` + traceback through the builder at `:452` | 1 |
| Restored (guarded file copied back) | same | `PASS paladin_state.lua (1367 checks)`; `lua5.1 tests/options_load_state.lua` on the copy: 4140 checks, 0 failed | 0 |

Scratch removed after capture. No other files changed by the repair;
full `run.sh` left to the orchestrator.
