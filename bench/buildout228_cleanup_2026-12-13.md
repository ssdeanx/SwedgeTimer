# v2.2.8 build lane: dead-surface cleanup + outlines dialect fix (2026-12-13)

Lane: cleanup228 (sole writer for its files). Operator order for this phase:
dashboard/diag completeness enterprise-grade; this lane discharges the STOP
items filed by the dashboard lane in `bench/buildout228_dashboard_2026-12-13.md`
(residuals) + the HashTable repair follow-up. Caller interpretation obeyed:
remove only PROVEN-dead surface (zero consumers, zero dashboard controls), fix
the `ST.outlines` dialect clash, guard the remaining bare `LSM:HashTable`
build-time calls. Wire-not-strip: anything with a live consumer was kept.

Baseline: tree at HEAD `46457d7` (dashboard+diag committed, harness 65/0).
Focused pre-change baselines re-run in-lane: options_load 4140/0, appearance
353/0, dashboard 483/0, paladin 1367 pass. A diag-residuals lane ran in
parallel in disjoint files (main/hud/bars/aura/utility/diag — visible in
`git status`, not touched here). No git ops; no full `run.sh` (orchestrator).

## Files changed (5, all in write scope)

| File | Change |
|---|---|
| `config_presets.lua` | 8 dead default lines removed (`bar_movement_mode` ×1, `show_range_finder` ×3 + its comment, `bar_x_offset` ×3, `force_show_in_combat` ×1); stale `hunter_multi_target` mention dropped from the HUNTER nil-off comment |
| `option_tables.lua` | `hunter_multi_target` toggle widget removed; HashTable guard ×4 font selects; ST.outlines-adjacent migration `ST.migrate_bar_text_outline_tokens` defined + called (pcall) in `set_opts`; `@field` annotation; precedent comment updated |
| `option_table_presets.lua` | `ST.bar_outlines` (bars dialect) added beside `ST.outlines`; `text_outline_key` widget now writes `ST.bar_outlines`; HashTable guards ×7 (font ×1, statusbar ×4, border ×2) |
| `tests/options_load_state.lua` | Re-cuts for the removed widget (CLASS_TOGGLES list, §11(b) flipped to absence pins, AUDIT H-C1/H-O1 flipped) + new CLEANUP228 block (dead-key source absence, outlines round-trip vs bars.lua source map, migration drive, shot-report-kept pin, set_opts wiring + no-bare-HashTable pins) |
| `tests/appearance_defaults_state.lua` | Cleanup section: runtime absence pins for every removed preset key |

`utils.lua` untouched: the outline-flag consumer (`st.utils.apply_font`,
utils.lua:109) is dialect-agnostic (receives a SetFont flag string); the clash
was purely in saved tokens vs the bars.lua map, fixed at the widget definition
(presets) + saved values (migration in option_tables). No move needed.

## 1. Dead preset keys — grep proofs (re-verified this lane)

Method per key: `grep -rn <key>` over all product Lua (+ tests), base-name and
prefix searches for dynamic construction (`"gcd_marker_offset"`, `_offset`
patterns, concatenated key building), and a read of the nearest consumer
family. "Product" below excludes `docs/swedge` archived addons, `bench/`,
`desks/` journals (historical prose only).

| Key | Sites before | Consumers (product) | Verdict |
|---|---|---|---|
| `bar_movement_mode` | `config_presets.lua:61` only | **0** — single definition line tree-wide | Removed |
| `show_range_finder` | `config_presets.lua:353` (bar_defaults), `:1532` (ROGUE ranged), `:2065` (WARRIOR ranged) | **0** — `range_finder` hits elsewhere are the center-text mode value (`bars.lua:1914` `*_text_key == "range_finder"`, `ST.texts`, dashboard cycles), a different key that stays | Removed ×3 |
| `bar_x_offset` | `config_presets.lua:1018` (MAGE), `:1343` (PRIEST), `:1869` (WARLOCK) ranged rows | **0** — no `_offset` dynamic construction; sibling `bar_y_offset` in the same rows is NOT in the STOP list and was left alone | Removed ×3 |
| `force_show_in_combat` | `config_presets.lua:895` (HUNTER ranged) | **0** — single definition line | Removed |
| `gcd_marker_offset_mode` | `config.lua:82`, presets widget, dashboard cycle | **LIVE** — `main.lua:3329` `get_gcd_marker_time_offset_seconds` rawgets it; `option_table_presets.lua:132`, `tests/options_load_state.lua:4851` pin | **Kept** (STOP list named the family; only the two siblings below are dead) |
| `gcd_marker_offset_scale_factor` | `config.lua:83` only | **0** — `main.lua:3305-3345` reads only `latency_scale_factor`, `latency_linear_offset`, `gcd_marker_offset_mode` | **STOP** — see residuals (file off-limits) |
| `gcd_marker_fixed_offset` | `config.lua:84` only | **0** — same read above; "Fixed" mode uses `latency_linear_offset` | **STOP** — see residuals |

No test pinned any of the four removed keys (grep over `tests/*.lua` = 0 hits
before the change); the new absence pins below are the first coverage.

## 2. Dead options widgets

### `hunter_multi_target` — REMOVED (zero consumer, zero effect)

- Widget: toggle at old `option_tables.lua:5920` (`get/set = "getter"/"setter"`,
  i.e. it only wrote its own db key).
- Product grep (excl. widget definition, tests, journals, CHANGELOG):
  **0 readers**. Only other hit: the nil-off comment in `config_presets.lua:853`
  (updated). No dashboard control (dashboard lane census agrees). Dynamic-key
  search for `multi_target` across `classes/hunter.lua`, `hunter_guide.lua`,
  `hunter_ui.lua`, `practice_ui.lua`, `dashboard.lua`: **0**.
- History confirms inertness: desks/hunter-rotfix journal ("zero in
  hunter_guide.lua… wiring it would invent vs sims"), options_load §11(b) filed
  it as "wire owed". The 2026-12-13 dispatcher ruling for this lane is removal;
  a future manual multi-target mode must land its guide/gather consumer first
  (the flipped absence pins say so in-test).

### `hunter_shot_report` — KEPT (live execute widget; orchestrator spot-check corrected)

The brief spot-verified "0 consumers" by db-key counting, but the widget is an
**execute** button whose `func` is the effect:

- `option_tables.lua:5998` `hunter_shot_report` (`type="execute"`, stateful
  name fn reading `st.practice_ui.hunter_report_visible`) calls
  `st.practice_ui.toggle_hunter_report(ST)` (option_tables.lua:6008-6012).
- `practice_ui.lua:8064` `ui.toggle_hunter_report` builds/renders/shows the
  post-fight shot-report frame (`build_hunter_report`, `render_hunter_report`,
  combat-lockdown refusal). Existing pins: options_load:977-1006 (execute +
  stateful name), :2258 (order 7.52), :2621 (hunter-only).
- Verdict per wire-not-strip + brief item 2 ("consumer found ⇒ keep + report"):
  **kept unchanged**, with a new CLEANUP228 pin asserting it stays an execute
  widget with a func so a future grep-count cleanup cannot strip it silently.

## 3. ST.outlines dialect clash — trace and fix

### Definition and consumers (verified in-tree)

Two saved-token dialects exist, each with its own consumer map:

- **HUD dialect** `_none="" / outline="OUTLINE" / thick_outline="THICKOUTLINE"`:
  definition `ST.outlines` (`option_table_presets.lua:27`); consumers
  `hud.lua:129` (`hud_text_outline`), `utility_hud.lua:38`
  (`utility_hud_text_outline`), `class_tools_hud.lua:46`
  (`class_tools_hud_text_outline`), `rotationtext.lua:65`
  (`rotation_label_outline`). Writers: `ST.outlines` selects at
  option_tables.lua:786 (side-HUD dynamic), 2881 + 4383 (hud, two builders),
  3108 + 4784 (rotation, two builders); presets:478 (see below); dashboard
  `outline_choices` (dashboard.lua:2303, `_none/outline/thick_outline`).
  **All correct** — the brief's "options ×5" list is these five `values =
  ST.outlines` sites, of which four feed HUD-dialect consumers.
- **Bar dialect** `none="" / outline="OUTLINE" / thickoutline="THICKOUTLINE" /
  monochrome="MONOCHROME"`: consumer `bars.lua:919-925`
  (`outlines[db.text_outline_key]` → `st.utils.apply_font(..., opt_string)`,
  utils.lua:109 passes the flag to `SetFont`). Writers: dashboard Font Outline
  cycle (dashboard.lua:1693-1715, fixed by the dashboard lane, G3-17) and —
  wrongly — the options text widget.

### The defect

`option_table_presets.lua:478` (old numbering) `text_outline_key` widget used
`values = ST.outlines`, so the options bar-text select wrote `_none` /
`thick_outline` into hand rows; bars.lua maps both to **nil**, which
`apply_font` coerces to `""` (no outline). Selecting "Thick Outline" in options
silently produced no outline. The dashboard cycle additionally shows the
saved-value tail risk: before its G3-17 fix it wrote `"thick"`, also unmapped.

### Fix shape (owned files only; bars.lua untouched)

1. **Definition split** (`option_table_presets.lua`): `ST.outlines` unchanged
   (HUD dialect). New `ST.bar_outlines = { none, outline, thickoutline,
   monochrome }` mirroring bars.lua's map keys verbatim, with a comment naming
   both dialects. The `text_outline_key` widget now uses `ST.bar_outlines`.
   The shared token `outline` is identical in both dialects; the shipped
   default `text_outline_key = "outline"` (`config_presets.lua:297`) needs no
   change.
2. **Saved-value migration** (`option_tables.lua`): config.lua (the usual home
   of the exact-match `ST.migrate_*` passes) is off-limits this lane, so the
   pass lives in option_tables.lua and is called from `set_opts` beside the
   config.lua passes (same pcall'd block, after the sizing pass):
   `ST.migrate_bar_text_outline_tokens(profile)` rawget-walks the 10 class
   tokens × {mainhand, offhand, ranged} and rewrites exactly
   `_none → none`, `thick_outline → thickoutline`, `thick → thickoutline`
   in hand `text_outline_key` rows. Idempotent exact-match (second run = 0),
   so no latch flag key is stored; rawget throughout so absent rows are never
   materialised on an AceDB profile. Runs before any widget/bar reads a hand
   row (set_opts is the first settings-aware seam, as the existing passes'
   comment documents), which also repairs the dashboard getter's view.
3. The toggle of "consumer tolerance vs migration": consumer-side tolerance
   would require editing bars.lua's map (off-limits, and owned by the parallel
   diag-residuals lane this wave). The owned-file migration is the brief's
   preferred fallback shape; if the orchestrator prefers the canonical
   config.lua home, the pass moves verbatim (it is self-contained) and the
   set_opts call stays — filed as a non-blocking residual below.

### Pins (options_load CLEANUP228 block)

Runtime: `ST.outlines` exact HUD set; `ST.bar_outlines` exact bar set; every
bar token maps to a flag extracted verbatim from bars.lua's `local outlines =
{...}` block (none→`""`, outline→`OUTLINE`, thickoutline→`THICKOUTLINE`,
monochrome→`MONOCHROME`, exactly 4); shipped `text_outline_key` widget values
contain no HUD token and every widget token round-trips into that map;
migration driven over a 3-class fixture (3 rewrites, shared/bar-dialect picks
untouched, idempotent second run, empty profile creates no rows, nil/junk
tolerated); `set_opts` source pin for the pcall call. Mutation M1/M5 below.

## 4. HashTable guards — sites done (11 new + 1 precedent = 12 guarded)

Pattern (identical values when LSM is complete, `nil` when the method is
absent — the 2026-12-13 repair precedent at old option_tables.lua:746):

```lua
values = (type(LSM) == "table" and type(LSM.HashTable) == "function")
    and LSM:HashTable("font") or nil,
```

| File | Sites |
|---|---|
| `option_tables.lua` | 4 font selects (hud_font ×2 builders, rotation_label_font ×2) — old lines 2855, 3090, 4357, 4766 |
| `option_table_presets.lua` | text font (old :471), statusbar ×4 (old :321, :346, :784, :1023), border ×2 (old :371, :732) |

The brief named presets ":471-region"; all seven bare sites in that file were
guarded (mechanical, same shape). Post-change grep: zero `values =
LSM:HashTable(` remains in either file; guard counts 5 (option_tables,
incl. precedent) / 7 (presets) pinned in options_load. The precedent comment
was updated to describe the now-uniform guard. `dashboard.lua` already guards
(`:661-662`, off-limits, untouched).

## Tests & mutation evidence (focused only; no run.sh)

Commands (repo root): `lua5.1 tests/options_load_state.lua`,
`tests/appearance_defaults_state.lua`, `tests/paladin_state.lua`,
`tests/dashboard_state.lua`; `luacheck` + `luac5.1 -p` on the 5 touched files.

| Run | Result |
|---|---|
| `options_load_state` (pristine, post-lane) | **4174 checks, 0 failed** (4140 baseline; +34 net from the CLEANUP228 block, −8 re-cut AWAY pins net — counts in test output) |
| `appearance_defaults_state` | **361 checks, 0 failed** (353 baseline, +8 absence pins) |
| `paladin_state` | **PASS (1367 checks)** — the truncated-stub (Fetch-only LSM) build still passes through the newly guarded builders it reaches |
| `dashboard_state` (guard, unmodified) | **483 checks, 0 failed** |
| `luacheck` (5 files) | **0 warnings / 0 errors** |
| `luac5.1 -p` (5 files) | clean |

Mutation proofs (tree copy sans `Media/`/`docs/`/`.git` under
`/tmp/opencode/cleanmut/`; pristine copy re-verified 4174/0 + 361/0 + paladin
PASS first; scratch removed after; restored copy re-verified green after each):

| Mutation | Command | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 dialect fix reverted (widget `ST.bar_outlines` → `ST.outlines`) | `lua5.1 tests/options_load_state.lua` | `FAIL CLEANUP228: the bar widget writes no HUD-dialect token`; `FAIL CLEANUP228: widget token thick_outline round-trips into bars.lua`; `… token _none round-trips …` — 4173 checks, 3 failed | 1 |
| M2 dead key re-shipped (`bar_movement_mode` re-added to class_defaults) | `lua5.1 tests/appearance_defaults_state.lua` | `FAIL cleanup228: class_defaults ships no bar_movement_mode (dead key)` — 361 checks, 1 failed | 1 |
| M3 dead widget re-added (toggle stub inserted in Hunter panel) | `lua5.1 tests/options_load_state.lua` | `FAIL CLEANUP: hunter_multi_target toggle is removed (zero consumers)`; `FAIL CLEANUP H-C1: the unwired multi-target copy is gone with its widget`; `FAIL CLEANUP H-O1: no multi-target widget at the old 7.101 slot` — 4174 checks, 3 failed | 1 |
| M4a HashTable guard removed at the side-HUD site (the builder paladin_state reaches) | `lua5.1 tests/paladin_state.lua` | `option_tables.lua:748: attempt to call method 'HashTable' (a nil value)` + traceback through the builder | 1 |
| M4b one NEW guard removed (first hud_font site) + HashTable stripped from the copy's options_load stub (HashTable-less host reaching set_opts) | `lua5.1 tests/options_load_state.lua` | `FAIL Warrior: set_opts() fails: option_tables.lua:2857: attempt to call method 'HashTable' (a nil value)` (per class) — crash site is the unguarded line. Control (stub stripped, all guards intact): builds succeed (only stub-seam observation pins fail, 208 — no `set_opts() fails` line) | 1 |
| M5 migration call removed from `set_opts` | `lua5.1 tests/options_load_state.lua` | `FAIL CLEANUP228: set_opts runs the outline-token migration` — 4174 checks, 1 failed | 1 |

Note on M4b: no shipped suite reaches the newly guarded class-builder sites
with a HashTable-less stub (that lateness is why they were latent), so the
copy-level stub strip is the honest host simulation; the control run separates
"build succeeds guarded" from "crashes at :2857 unguarded".

## Residuals / STOP items

- **STOP — two dead GCD keys in off-limits `config.lua`** (exact removal
  shape for the owning lane): delete `config.lua:83`
  `gcd_marker_offset_scale_factor = 1.0,` and `config.lua:84`
  `gcd_marker_fixed_offset = 50,` (and the `-- GCD marker offsets` comment
  stays for `gcd_marker_offset_mode`). Grep proof above: 0 consumers;
  `main.lua:get_gcd_marker_time_offset_seconds` reads mode +
  `latency_linear_offset` only. With that deletion, add the two absence pins
  to `tests/appearance_defaults_state.lua`'s cleanup section (noted there).
- **Non-blocking** — `ST.migrate_bar_text_outline_tokens` currently lives in
  `option_tables.lua` (this lane's owned file) rather than with its sibling
  `ST.migrate_*` passes in `config.lua`. Function is self-contained; moving it
  is a cut-paste + keeping the `set_opts` pcall. Orchestrator's call.
- **`hunter_shot_report` kept** — see §2. If a future lane removes it, the
  execute-func pin (options_load report block + CLEANUP228 kept-pin) must be
  deliberately re-cut with the practice_ui consumer in scope.
- **UNVERIFIED (in-client only)**: AceConfig select rendering with
  `values = nil` on a genuinely HashTable-less LSM host (guard proven only
  against stub hosts); the outline migration against a real AceDB profile
  carrying `**`-materialised hand rows (rawget walk is sandbox-proven over
  plain fixtures + the suite's AceDB sections do not cover this pass).

**Verdict:** landed, focused-green (4174 options + 361 appearance + 1367
paladin + 483 dashboard, luacheck 0/0), mutation-proven (M1–M5). Removed:
4 preset keys (8 lines) + `hunter_multi_target` widget + its preset comment.
Kept against the brief's spot-check: `hunter_shot_report` (live execute func)
and `gcd_marker_offset_mode` (live). Outlines: bar widget on `ST.bar_outlines`
+ exact-match SV migration in `set_opts`. HashTable: 11 new guards (12 total
guarded sites), zero bare calls remain in the owned options files.

## FOLLOW-UP (2026-12-13, orchestrator repair order — config.lua authorized)

Discharging the STOP residual above: the two dead GCD sibling keys in
`config.lua` profile defaults. Re-verified this follow-up: product-tree grep
for both key names = definitions only (`config.lua:83-84` pre-change) plus
this lane's test comments; prefix search `"gcd_marker_offset"` shows only the
LIVE `gcd_marker_offset_mode` (config.lua:82, `main.lua:3329`, presets widget,
dashboard cycle — all kept); zero dynamic-key construction
(`"gcd_marker..."\s*\.\.` = 0 hits).

- **Change:** exactly 2 lines deleted from `config.lua`
  (`gcd_marker_offset_scale_factor = 1.0`, `gcd_marker_fixed_offset = 50`);
  `git diff -- config.lua` = 1 hunk, 2 deletions, nothing else.
- **Pins** (`tests/appearance_defaults_state.lua`, cleanup228-followup):
  `rawget(ST.defaults.profile, "gcd_marker_offset_scale_factor") == nil`,
  same for `gcd_marker_fixed_offset`, plus
  `gcd_marker_offset_mode == "None"` still shipped. Stale "NOT pinned"
  comments in appearance + options_load suites updated to match.
- **Focused runs (real tree):** `lua5.1 tests/appearance_defaults_state.lua`
  → **364 checks, 0 failed** (361 + 3 pins); `lua5.1
  tests/options_load_state.lua` → **4174 checks, 0 failed**;
  `luacheck config.lua` → **0 warnings / 0 errors**; `luac5.1 -p` clean.
- **Mutation** (copy sans `Media/`/`docs/`/`.git` under `/tmp/opencode/cleanmut2/`;
  pristine copy re-verified 364/0 first; scratch removed after):
  re-adding `gcd_marker_fixed_offset = 50` after the mode line →
  `FAIL cleanup228-followup: profile defaults ship no gcd_marker_fixed_offset (dead key)`
  — 364 checks, 1 failed, **exit 1**; restored copy re-verified **364/0**.

**Verdict (follow-up):** both dead keys removed from `config.lua`, absence
pinned against the assembled defaults, mutation-killed. No other files
changed by this follow-up (bench append + test comment/pin updates in the two
lane suites only); no git ops; full `run.sh` left to the orchestrator.
