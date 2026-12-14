# SwedgeTimer 2.2.8 — deep-polish BUILD lane report (2026-12-13)

BUILD lane for the 2.2.8 release candidate. Base HEAD `e8a9706`. Specs:
`bench/audit228_polish_functional_2026-12-13.md` (M1/M2, S1–S8, N1–N9) and
`bench/audit228_polish_release_2026-12-13.md` (B1–B13, D1–D5, copy manifest
§4.2). Every cite was re-verified in current code before editing. Sole writer
for the owned file set; `Libs/*` untouched (no edits); no git commit by this
lane (orchestrator commits). `Media/StatusBar/Wglass.tga` is STAGED
(`git add -f`) awaiting the orchestrator commit. `desks/journal.md` diff is
the orchestrator's own lane rows (pre-existing at lane start), untouched here.

Final gates (this lane, fresh):

- `bash tests/run.sh` — **67 steps, 0 failed** (luacheck step inside:
  `Total: 0 warnings / 0 errors in 120 files`).
- `luacheck .` standalone — **0 warnings / 0 errors in 120 files**.
- `wowlua_ls check .` — **0 errors / 0 warnings**, 55 files checked
  (12,514 hints hidden, pre-existing).
- Diff scope: 28 files, +570/−92 (incl. the orchestrator's +3 journal rows);
  staged: `Media/StatusBar/Wglass.tga` only (65,580 bytes).

## Per-item disposition (functional audit ids)

### MUST

**M1 — What's New pending flip: LANDED** (as part of the bump, below).

**M2 — Druid deliberate-off migration: LANDED.**
`ST.migrate_druid_combo_228` in `config.lua`, flag `druid_combo_points_228`,
chained at the top of `ST.migrate_bars_polish_228` under its OWN flag (runs
even when `bars_polish_228` latched earlier during 2.2.8 dev; never re-runs
after latching, so a post-migration re-toggle ON is safe). Semantics: legacy
`show_druid_pips == false` in the DRUID row only ⇒ `combo_points_enabled =
false` written once; legacy true/absent untouched (shipped default stands).
`config_presets.lua` comment updated to the shipped mechanism. The consumer
resolver in `classes/druid.lua` is unchanged (off-limits this lane; it stays
correct for unfilled profiles — the migration makes its legacy branch
reachable-by-construction in-client by writing the new key first).
Pins (tests/appearance_defaults_state.lua §5f, +19 checks → 435 total):
legacy false ⇒ disabled; legacy true/absent ⇒ untouched/enabled; marker
idempotent (re-toggle survives); DRUID-only scoping; chain via
`migrate_bars_polish_228` incl. bars-flag-already-latched case; corrupt-input
safety. Mutation: inverting the legacy check on an isolated copy
(/tmp/opencode/mut_m2) → 7 named FAILs, exit 1; pristine copy 435/0 exit 0.

### SHOULD

**S1 — Totem plain gate: LANDED.** `class_tools_hud.lua`: the cooldown branch
is now `if plain and st_n and dur_n ...` (was bar-only gating); comment
corrected to the whole-face fail-closed contract. Compat's whole-read nil
degrade was verified (`compat.lua` GetTotemInfo), so this is latent-proofing
as the audit framed it. Pins (tests/class_tools_hud_state.lua secret-numbers
block, +3 → 161): secret numbers ⇒ `cd_start` never fed, cooldown hidden,
text hidden, icon kept. Mutation (gate removed): FAILs, exit 1; pristine 0.

**S2 — Icon-secret belts: LANDED.** `compat.lua` `api.GetItemIcon`: secret
icon now degrades to nil (mirrors `GetInventoryItemTexture`). `hunter_ui.lua`
Mend/Feed ladders: `icon and not api.is_secret(icon)` added (mirrors the
file's own feed/ammo checks). The ammo badge inherits the compat belt.
Pins: tests/forever_secret_compat_state.lua (+2 → 297: secret ⇒ nil, plain
passes); tests/hunter_state.lua S2 block (+10 → 2463: secret first-ladder
icons never reach SetTexture on Mend/Feed; secret item icon degrades via
compat, count text unaffected). Mutations: compat belt removed → FAIL exit 1;
both ladder belts removed → 2 FAILs; pristine PASS both.

**S3 — Cast-bar stale secret name: LANDED.** `cast_bar.lua` `paint_secret`:
a secret string is never fed to SetText (mirrors `read_secret_cast`'s
readable-only compare via `is_secret_value(api_table(), raw_name)`), and a
SetText rejection hides the text — a previous cast's name can never stay
painted. Pins (tests/cast_bar_state.lua +9 → 190; sandbox gained a
`text_throws` rejection stub): secret-string name ⇒ text hidden, bar shown;
readable name recovers; throwing SetText ⇒ hidden, no escape, bar intact.
Mutation (secret check removed): FAIL exit 1; pristine 0.

**S4 — Cast-bar height/colour controls: LANDED (dashboard).**
`dashboard.lua`: `cast_bar_height` slider (min 6, max 40 — the consumer clamp
in `cast_bar.lua` `CB.MIN_HEIGHT/MAX_HEIGHT`, default 15) added to
PALADIN/SHAMAN/DRUID `CLASS_SLIDERS`; `cast_bar_color` swatches added to
DRUID/PALADIN/SHAMAN `CLASS_COLORS` (SHAMAN list created), with the setter
conversion branch extended (`cast_bar_color` stored 0–1 floats like
`hunter_cast_bar_color`; `db_color_to_rgb` already reads 0–1 raw, so the
getter needed no change — verified by reading both helpers). Preset keys
verified present ×3 classes. Colour was *not* deferred (trivial via the
hunter pattern). NOT landed: AceConfig generic-cast widgets — dispatch S4
scoped this item to dashboard controls "beside cast-bar toggles"; audit S4's
broader options shape is left as an orchestrator follow-up if wanted.
Evidence: dashboard_state 666/0 (suite enumeration grew with the new cards).

**S5 — Options parity: LANDED (all four groups).** `option_tables.lua`:
(a) `power_bar_costseg_enabled` toggle (order 1.165, getter mirrors the
`== true` consumer gate, refresh like siblings);
(b) hunter pet-low/feed/ammo toggles (6.54/6.56/6.57, getters `~= false` =
consumer gates) + `hunter_pet_low_threshold` percent range (6.55; 5–90%
slider, fraction storage, dashboard-identical conversions) +
`hunter_ammo_low_threshold` range (6.58; 0–1000, floor, default 100);
(c) `aura_icons_pandemic_glow` toggle in `aura_icon_options_args` (2.97,
`~= false` gate, builder `hidden`/`apply()` shape, reload-to-apply desc);
(d) `proc_alerts_enabled` + `proc_alert_sound_enabled` inline-closure widgets
(nil-safe gets matching alert_group gates: `~= false` / `== true`) in all
four producer-class builders — WARRIOR 3.29/3.30, SHAMAN 2.93/2.94,
ROGUE 3.32/3.33, HUNTER 7.46/7.47. Paladin/Druid deliberately skipped (N6:
inert group, dead controls). Evidence: options_load_state 4216/0
(+42 checks — generic widget enumeration exercises every new get/set);
dashboard-side keys were pre-verified present (audit census).

**S6 — Classic counterattack options row: LANDED.** One line after Aimed in
the explicit hunter list (`hud_show_counterattack`, HUD_SLOTS order
verified at `classes/hunter.lua` counterattack slot). Covered by the same
options enumeration.

**S7 — Combo set_style latch: LANDED.** `bars.lua` factory:
`state.style_painted` per-instance latch — same-style `set_style` returns
before show/repaint (drivers' same-tick `set`/`set_raw` still paint the
value); first build paint and real switches unchanged. Pins
(tests/combo_points_state.lua, sandbox regions gained a `value_sets`
counter; suite → 211): same-style ticks incl. bogus-normalized ⇒ zero
repaint calls (mock count over segments + bar); real switch repaints last
value; new style latches. Mutation (latch bypassed): 2 FAILs (36 vs 18,
48 vs 42 repaint counts); pristine 211/0. Class drivers
(`classes/rogue.lua`, `classes/druid.lua`) needed no edits — they already
call `set_style` then paint each tick.

**S8 — Stale comments: LANDED (a) / STOPPED (b, scope).**
(a) `power_bar.lua` both sites rewritten to shipped truth (preset ON +
dashboard/options toggles; `== true` gate; P-geo still UNCONFIRMED).
(b) `aura_icons.lua:770-771` "Dashboard/preset wiring is owed" — STOPPED:
`aura_icons.lua` is outside this lane's owned write scope. One-line
follow-up for the orchestrator: replace that sentence with the shipped state
(preset `config_presets.lua:187`, dashboard `dashboard.lua:1994`, options
widget now at `option_tables.lua` aura block order 2.97).

### NICE (dispatch list)

**N1 — cb.class publish: LANDED.** `cast_bar.lua` publishes `CB.class` at
init (covers inert/unsupported early returns) and in `update`; diag's
never-ticked face reads `cb.class` unchanged (diag.lua untouched). Pins
(tests/cast_bar_state.lua +2 → 190). Mutation (both publish sites removed):
FAIL (got nil, want SHAMAN); pristine 0. Note the first mutation attempt
(removing only the init site) correctly survived — `CB.init` ends with
`guarded_update`, which publishes via the update site; both sites kept.

**N2 — row.fading_key removal: LANDED.** Grep-verified no consumers (product
or tests); removed both writes + init field, plus the now-dead `was_key`
capture in `tick_row` (its sole consumer was the removed write). Luacheck
caught the orphaned capture (fixed properly, not silenced). Pin:
tests/alert_group_state.lua source check `fading_key` absent (suite → 86).

**N3 — Alert header comment: LANDED** ("When the active class publishes no
producer…"; the stale classic-inert claim removed).

**N4 — Alert fonts via apply_font: LANDED.** Label/value FontStrings route
through `st.utils.apply_font(fs, nil, 12, "")` in the exact cast_bar guard
shape, after creation (template font kept as the fail-safe base). Pin:
tests/alert_group_state.lua recording stub (+1; suite → 86). Mutation
(guards disabled): FAIL; pristine PASS.

**N7 — Dashboard cast-bar get masters: LANDED.** All three gets now mirror
`CB.enabled_for` exactly (class `class_enabled`, profile `enabled`, then
`cast_bar_enabled ~= false`) via the existing `get_profile` helper
(local named `prof` — `p` shadowed a page upvalue; luacheck-clean). Pin:
tests/dashboard_state.lua source-count pin (×3) → 666/0. Mutation (one get
reverted): FAIL (got 2, want 3); pristine 0.

**N9 — Combo register-on-build: STOPPED (scope).** The factory already
registers its design element at construction (`bars.lua`); the laziness is
`ensure_combo_points` first-enable construction in `classes/rogue.lua` /
`classes/druid.lua`, both outside this lane's owned files. No code change;
orchestrator follow-up if wanted.

Not in dispatch NICE scope, no change (audit dispositions stand): N5
(micro-perf, optional), N6 (paladin/druid cards — inert by design), N8
(animate_ui/show_whats_new dashboard-only — accepted precedent).

## Version bump B1–B13 — as executed

| # | Site | Executed |
|---|---|---|
| B1 | `SwedgeTimer.toc:6` | `"2.2.7"` → `"2.2.8"` |
| B2 | `main.lua:5` | `local version = "2.2.8"` (single source; propagates to `ST.addon_version`). Also deleted the commented-out `main.lua:6` estate line `-- local version = "2.0"` (release-audit §5 P3 cosmetic) |
| B3 | `dashboard.lua` header fallback | `"2.2.7"` → `"2.2.8"` (now line 3743 after dashboard edits; sole fallback literal — re-grepped) |
| B4 | `whats_new.lua` entry | `pending = true` → `pending = false` |
| B5 | `whats_new.lua` entry | `date = "In development"` → `"2026-12"` |
| B6 | `whats_new.lua` entry | summary prefix `"In development: "` stripped |
| B7 | `whats_new.lua` comments | header data-source block + `resolve_release` comment reworded to shipped state |
| B8 | `CHANGELOG.md:3` | `## [Unreleased]` → `## [2.2.8]` |
| B9 | `CHANGELOG.md` verification line | 65/116 → **67 steps / 120 files** (fresh: run.sh grep = 66 run-lines + luacheck step; luacheck reports 120 files); "Version stays 2.2.7 until release." deleted |
| B10 | `CHANGELOG.md` Tests bullet | same fresh numbers (both occurrences replaced) |
| B11 | `README.md` heading | `(in development)` dropped |
| B12 | `README.md` validation note | 65/116 → 67/120 |
| B13 | `tests/dashboard_state.lua` pending pin | `eq(..., true)` → `false` + label; sibling pins flipped |

Fixture coherence (release-audit §1.2 recommended choice, executed whole):
`tests/dashboard_state.lua` fake owner `addon_version` flipped to `"2.2.8"`
(ST fixture, diag-text pin, `fake_owner`, stamp pins, schedule seen-current
fixture, popup hero/stamp pins). Kept as previous-release regression pins:
`resolve_release("2.2.7")` exact-match and the literal-`2.2.7` gate-matrix
rows. Added release-flip pins: entry date `2026-12`, summary-prefix absence,
`resolve_release("2.2.8").pending == false`, stored-`2.2.7`-seen ⇒
`should_show(…, "2.2.8")` true once then false after `mark_seen`, popup
subtitle carries no "in development" label. DO-NOT-BUMP keys untouched
(`*_226`/`*_227` migration flags, historical whats_new entries, CHANGELOG
[2.2.7] section); remaining `2.2.7` literals in product code are the
historical entry + comments only (re-grepped).

Docs sync beyond the bump table: README license badge GPLv3 → MIT (sole
GPLv3 mention; LICENSE/toc already MIT); `TESTING.md` surgical fixes
(flavour-TOC paragraph + Cata/Mists section → single-TOC/swing-gate truth,
Retail `120100` → `120107` ×2 spots + patch names 12.1.0 → 12.1.7,
`version=2.1.5` → `2.2.8` ×2, power-bar 14 px → 15 px); `AGENTS.md`
(Interface `120107`, power height 15 px, Layout lines added for
`cast_bar.lua` / `alert_group.lua` / `whats_new.lua`). `workshop.md` (D5)
not touched — outside owned scope; snapshot-pointer refresh remains an
orchestrator cosmetic if wanted.

## Wglass / media census + copy manifest (§4.2 execution)

- `Media/StatusBar/Wglass.tga` verified on disk (65,580 bytes); registered
  `main.lua` LSM "Wglass"; shipped-default key (`config_presets.lua`
  `bar_texture_key`/`gcd_texture_key = "Wglass"`). **Staged** via
  `git add -f` (orchestrator commits).
- `.gitignore`: tried `!Media/StatusBar/Wglass.tga` after the dir pattern
  `Media/StatusBar/` — `git check-ignore -v` proved it dead (parent dir
  excluded). Adopted the clean variant: `Media/StatusBar/*` +
  `!Media/StatusBar/Wglass.tga` (+ explanatory comment). Verified:
  `git status --ignored` shows atlas/Borders/composite/mask/png_color still
  ignored, Wglass not ignored; `git add -n` succeeds unforced.
- Other referenced media (exhaustive `Media\\` grep over root + `classes/`
  product lua): Fonts Expressway/Lato/Lato-Bold — tracked ✓; Minimalist —
  tracked ✓; circle_smooth — tracked ✓; Wglass — the ONLY referenced file
  missing from git (now staged). LSM preset texture keys `Blizzard`/`Flat`/
  `Solid`/`Square Full White` are external registry entries (no repo files).
  Ignored trees (`Media/Background/`, `blizz_textures/`, `Platynator/`,
  rest of `Media/StatusBar/`) have zero code references — excluded, correct.
- Sounds manifest: code references `Media\Sounds\…` in `classes/paladin.lua`
  (69 hits, lines verified current) + `alert_group.lua:96` (`pop.ogg`,
  shared). Repo `Sounds/` holds exactly those **69 files — none missing,
  none unreferenced** (set-diff executed). Copy mapping for the operator:
  **repo `Sounds/*` → client `Media/Sounds/*`** (verbatim tree copy would
  strand them at `Sounds/` and silence twist/alert sounds).
- Untracked strays (`Libs/RGX-Framework/`, `Libs/LibRangeCheck-3.0/`, Logo
  variants) left exactly as found — must not ship (unchanged from audit §5).

## Test / mutation evidence

Focused suites (post-edit): appearance_defaults 435/0 · combo_points 211/0 ·
cast_bar 190/0 · class_tools_hud 161/0 · forever_secret_compat 297/0 ·
hunter 2463 PASS · options_load 4216/0 · dashboard 666/0 · aura_icons 2273/0 ·
alert_group 86 PASS · diag 570 PASS · power_bar 455 PASS. Full harness
**67 steps / 0 failed**; luacheck **0/0 in 120 files**; wowlua_ls **0/0**
(55 files). Docs numbers (67/120) were filled from the static census and
confirmed exact by the fresh run above.

Mutation proofs (each: named FAILs + exit 1 on the mutant, pristine re-run
exit 0 — M2 on an isolated /tmp copy, others backup→mutate→restore in-tree):
M2 legacy-check inverted (7 FAILs) · S7 latch bypassed (2 FAILs: 36≠18,
48≠42 repaint counts) · S1 plain gate removed · S3 secret-check removed ·
S2 compat belt removed · S2 hunter ladder belts removed (2 FAILs) ·
N1 both CB.class publishes removed · N4 apply_font guards disabled ·
N7 one cast get reverted (source count 2≠3).

## Residuals for the orchestrator

1. S8b one-liner in `aura_icons.lua` (outside this lane's scope; text above).
2. N9 combo lazy-ensure (classes/* wiring; outside scope).
3. S4 AceConfig generic-cast widgets (audit shape; dispatch scoped S4 to
   dashboard — explicitly deferred, dashboard side fully landed).
4. Commit the checkpoint(s) incl. staged Wglass; in-client Forever
   validation remains UNCONFIRMED until the operator session (unchanged).

*End of BUILD lane. Desk journal + done signal under `desks/polish228/`.*

---

## FOLLOW-UP (micro-lane, 2026-12-13) — S8b + N9

Scope this round: `aura_icons.lua` comment region + `bars.lua` combo
registration region + their tests only. No other files, no git ops.

**S8b — LANDED (comment-only).** `aura_icons.lua` `option_pandemic_glow`
header rewritten from "Dashboard/preset wiring is owed by the options pass"
to shipped truth. Verified wording sources before writing: preset
`aura_icons_pandemic_glow = true` at **`config_presets.lua:187`** (shared
aura block; the brief's `:174` is the block-comment start, actual key line
is 187) + dashboard toggle get/set at **`dashboard.lua:1994-1995`**
(`~= false` gate) + the options widget landed in the main lane. The only
`owed` hit for pandemic wiring was this comment (other grep hits are
`showed`/`followed` substrings); the deferred-pulse comments (:1058, :1112)
make a different, still-true claim and were left alone. Proof:
`tests/aura_icons_state.lua` **2273 checks, 0 failures** (unchanged count,
as expected for comment-only).

**N9 — SKIPPED (code), pin landed; documented assessment.** Where
registration happens today: the `bars.lua` combo factory registers the
design element at construction (`register_element` seam, key from
`opts.design`), and BOTH class wirings already construct at init-build —
rogue via `setup_rogue_visuals` → `ensure_combo_points`
(`classes/rogue.lua:1965`), druid at its build site
(`classes/druid.lua:2171`). The per-tick `update_combo_points` functions
gate only visibility (enabled/cat), never construction. So the element
present-from-build shape already matches the neighbouring pattern
(designmode shared descriptors register at load with nil-frame
`get_frame`; `DM.refresh` skips nil/unshown frames silently,
`designmode.lua:668-688`) — an element for a disabled widget is registered
but never overlaid, which is the audit's own "defensible" verdict. Moving
registration to first-enable instead would need either class-wiring call
sites (`classes/rogue.lua`/`druid.lua` — outside this micro-lane's owned
files) or a factory paint-path hook distinguishing build-paint from
driver-paint (shared factory semantics, non-trivial). Per instruction, not
forced. Pin added (test-only, `tests/combo_points_state.lua` Part A):
zero registrations for a fresh key before construction, exactly one after,
`get_frame()` returns the constructed widget (suite 211 → **214 checks,
0 failures**). The in-client exactly-once lifecycle comes from `ensure_*`
caching the widget; the factory itself registers per construction (no key
dedupe) — pin states the factory contract only.

Proof (focused, this round): `aura_icons_state` 2273/0 · `bars_state`
1378 PASS · `combo_points_state` 214/0 · luacheck on touched files
(`aura_icons.lua`, `tests/combo_points_state.lua`) **0 warnings / 0 errors**
· `wowlua_ls check` (tool takes a directory; whole-tree run incl. touched
files) **0 errors / 0 warnings**, 55 files. No full `run.sh` per brief;
`bars.lua` itself unchanged this round (pin-only for N9).
