# v2.2.8 BUILD — combo points (rogue + druid), styles, on by default (2026-12-13)

Lane: combo-points (BUILD, sole writer for owned files). Operator ruling (audit
synthesis §9 item 3, as amended): **both rogue and feral druid have combo points
ON by default, and each class has multiple selectable styles in settings.**
This explicitly overrides the standing nil=off rule for the enable key only
(explicit operator gate, recorded in both class files + presets comments).

## Step 1 — probe verdict (branch-verified BEFORE any widget code)

Method: `git -C /home/sam/wow-ui-source show/grep <branch>:...` shells.
`origin/forever` = `e52e9b10a` "1.60.1 (71309)"; `classic_era` = `8165d4cd6`.

| API | origin/forever cite | classic_era cite | Reading |
|---|---|---|---|
| `UnitPower` | `Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:2732` Name, `:2734` `SecretWhenUnitPowerRestricted = true`, `SecretArguments = "AllowedWhenUntainted"` | `UnitDocumentation.lua:1615` Name, `:1616` Type Function, **no Secret field** | Restricted on Forever; plain on classic |
| `UnitPowerMax` | `:2801` Name, `:2803` `SecretWhenUnitPowerMaxRestricted = true` | `:1678` Name, no Secret field | Same split |
| `GetComboPoints` | `:91` Name, `:93` `SecretWhenUnitPowerRestricted = true` | **No APIDocumentationGenerated entry at all** (only an undocumented global used by `Blizzard_UnitFrame/Classic/ComboFrame.lua:72`) | Restricted on Forever; the in-repo AI spec claim "NeverSecret for player" is **REFUTED** by the branch docs |
| `C_Secrets.ShouldUnitPowerBeSecret` | `SecretPredicateAPIDocumentation.lua:321` ("Returns true if queries for unit power will produce secret values") | n/a | The existing `api.power_may_be_secret(4)` probe (compat.lua) is the right predicate |

**Decision tree taken (middle branch):** CP *can* be restricted on Forever, and
no verified secret-safe player CP read exists → **no compat wrapper added**
(compat.lua untouched this lane). Design: readable paths number-guard
(`api.UnitPower` already nils a secret, compat.lua:885-891) and probe
`api.is_secret` first; raw paths feed real StatusBars via the existing
`api.GetPlayerPower(4)` sink (compat.lua:926-936, verified) with **no Lua
arithmetic/comparison on the value** anywhere (the old `pips:set` floor/round
at bars.lua:2192 is not used on raw values). Shipped default style is therefore
**`segments`** (raw-fed) for both classes — decided by this evidence, not by
continuity. Pips remains available as an opted-in style with an explicit
unknown face.

In-repo cites re-verified before building: `ST:new_pips` bars.lua:2126 with
arithmetic at :2192; druid wiring `classes/druid.lua:2000-2016` (vf parent,
freeze admitted :2065-2069), gate `show_druid_pips == true` :2134; rogue
`inputs.cp` classes/rogue.lua:1018; druid gather cat read
classes/druid.lua:2624 (`self.form_index` == 3); power-bar anchor pattern
power_bar.lua:42-49 region + `api.GetPlayerPower` sink compat.lua:926-936.

## Step 2 — widgets shipped (one factory, both classes)

`ST:new_combo_points(parent, opts)` in **bars.lua:2328** (enum at :2320:),
extending the existing factory section without restructuring bar code; the
legacy `ST:new_pips` is untouched. Three styles, all built once (style switch
is live, repaints last state):

- **S1 `pips`** — 5 rects (existing geometry/colours) + 5-CP `PixelGlow`
  (armed by the class driver via `glow_full(n >= 5)` on the readable path).
  Readable-only: a restricted/secret/nil read paints the **unknown face**
  (dim grey cells, `combo_unknown=true`, count never recorded as 0) — never
  blank, never fake-0.
- **S2 `segments`** (default) — 5 mini StatusBars over dark tracks. Segment *i*
  keeps the constant range `(i-1, i)` and receives the RAW value via
  `SetValue`; the client fills it. No Lua comparison touches the value.
- **S3 `bar`** — one 0–5 StatusBar (constant range) fed raw; text passes the
  RAW value straight to `SetText` while restricted (power-bar pattern),
  formats the count when readable, and `--` on the unknown face.

Parenting (hard requirement, met): widget parents to the hand's never-hidden
**`anchor_frame`** (`ST:get_anchor_frame("mainhand")`, fallback
`self.mainhand.anchor_frame`), anchored `BOTTOMLEFT` at y=-18 (the old pips
offset; stacks below the power bar when both are on). Druid's widget MOVED off
`vf` (old `vf.druid_pips` construction deleted); rogue never had the flaw.
Design-mode registration via the generic seam (`DM.register_element` preferred,
registry fallback), keys kept coherent: `druid_pips` (existing key retained),
`rogue_pips`.

Driver (per class): own never-hidden frame parented to `UIParent`
(`DruidComboPointsDriver` / `RogueComboPointsDriver`, stance_icon pattern —
separate from the widget so widget show/hide cannot freeze it), events
`UNIT_POWER_FREQUENT`/`UNIT_POWER_UPDATE` (player-only), `PLAYER_ENTERING_WORLD`
(+ `UPDATE_SHAPESHIFT_FORM` druid), each event registration probe-gated through
`C_EventUtils.IsEventValid`, plus a throttled OnUpdate failsafe at **0.1 s**:
combo points change only on discrete builder/finisher events which
`UNIT_POWER_FREQUENT` already carries, so 10 Hz bounds a missed event with no
per-frame cost. Ticks run under `st.guard.run` (`druid:combo_points` /
`rogue:combo_points`; pcall fallback without guard.lua) — a throwing paint is
counted/quarantined, never escapes the driver script. **Nothing ticks from
`on_bar_update`/vf** (pinned both classes: bar hook leaves the widget
untouched; driver tick repaints).

Per-class wiring (thin, no render copy-paste):
- Druid (`classes/druid.lua:1703` resolver, `:1762` update, `:1839` driver):
  visible only in cat form — `self.form_index == 3` (the gather's own read),
  `UnitPowerType == 3` fallback only while `form_index` is not yet a number.
- Rogue (`classes/rogue.lua:1737` resolver, `:1792` update, `:1856` driver):
  visible whenever enabled (in/out of stealth; player state, no target/form).
- Both read independently of the guide gathers (driver may run when the guide
  does not): pips → `api.UnitPower("player",4)` number-guard + `is_secret`
  probe; segments/bar → `api.GetPlayerPower(4)` raw.

## Step 3 — keys, defaults, migration semantics

`config_presets.lua` (druid :473, rogue :1351):

- `combo_points_enabled = true` — **shipped default TRUE both classes**
  (operator order; AceDB copyDefaults fills it into existing profiles).
  Consumer rule: present `false` hides, present `true` shows, absent resolves
  per below. This is the sole, explicitly-gated exception to nil=off.
- `combo_points_style = "segments"` — enum `pips|segments|bar`, per-class
  independent keys.
- **Druid legacy tri-state** (`ST.DRUID.combo_points_enabled`, rawget at the
  consumer, no config.lua migration): new key present → wins (`~= false`);
  else legacy `show_druid_pips` (true→on, **false→off deliberate-off
  preserved**, tested); else shipped default true. Legacy key deliberately
  **not shipped** in defaults (its absence is the "never chose" signal; pinned
  `rawget == nil`).
- **Rogue:** no legacy key ever existed; nil → shipped default true.
- Options (`option_tables.lua`): per-class enable toggle + style select with
  values exactly `{pips, segments, bar}`; druid orders 7.11/7.115 (replacing
  the old pips toggle at 7.11), rogue 1.32/1.33 — collision-free vs neighbours
  (pinned). Select getter is nil-safe (invalid/nil → `segments`, matching the
  consumer default); copy states the Forever/secret behaviour honestly.

**Nil-flip residual (documented, per brief):** AceDB `copyDefaults` fills
`combo_points_enabled=true` into an existing druid profile at first login after
upgrade *before* any consumer read, so a legacy deliberate-off
(`show_druid_pips=false`, new key absent) flips ON once. The tri-state above
governs raw saved tables (pre-fill / tests / profiles where the key was
cleared); after the flip the user toggles off once and `false` persists. No
migration was written (config.lua off-limits this lane); if the operator wants
zero-flip upgrade, a future lane can chain a `show_druid_pips=false -> 
combo_points_enabled=false` pass into the existing migration seam.

## Step 4 — tests + mutation evidence

NEW `tests/combo_points_state.lua` (193 checks) + one `tests/run.sh` line after
`power_bar_state`. Part A: real bars.lua factory (styles construct, readable
paints, glow, restricted→unknown face, raw identity pass-through with a secret
table that raises on arithmetic, style-switch repaint, design registration).
Part B: real druid/rogue modules + real compat (anchor-not-vf parenting,
never-hidden driver + events, driver-ticks-without-bar-hook, on_bar_update
does-not-tick pins, druid cat-only gate, rogue no-gate, restricted segments
raw identity, pips restricted unknown face, tri-state behavioural, guarded
throwing paint). Part C: real config_presets defaults (ON both, segments both,
legacy key absent) + options source pins (2 toggles, 2 selects, exact enum,
orders).

Pin updates in existing suites (affected only): `tests/druid_state.lua` §23
rewritten to the new contract (anchor parent, driver tick, tri-state,
unknown-face-not-hide, no-vf); `tests/bars_state.lua` construction counts
(DRUID extra_frames 1→8/textures 18→24/fontstrings 7→8; ROGUE 0→8/4→15/3→4 —
container+5 segments+bar+driver, 11 textures, 1 fontstring);
`tests/options_load_state.lua` (druid pips key → `combo_points_enabled` in the
DEFAULT_ON class list + new Rogue DEFAULT_ON entry + D-C3 widget pin);
`tests/druid_guide_state.lua` frame count 19→20 (+1 combo driver frame).

Mutation proofs (isolated /tmp/opencode copies, sources only, pristine
re-verified 193/0 before and after; scratch removed):

| # | Mutation | Result |
|---|---|---|
| M1 | defaults `true→false` (both classes) | exit 1 — `C: druid/rogue combo points ship ON` FAIL ×2 |
| M2 | restricted→fake-0 (unknown face paints empty gold + "0") | exit 1 — unknown-grey pin FAIL, alpha FAIL, `--` FAIL |
| M3 | parenting reverted to vf (druid anchor resolver) | exit 1 — anchor-parent FAIL + not-vf FAIL |
| M4 | form gate removed (`if true` in druid cat check) | exit 1 — bear-hides FAIL, caster-hides FAIL |
| M5 | style select ignored (factory always segments) | exit 1 — live-style FAIL ×2, unknown-face FAILs, switch FAIL |
| M6 | raw arithmetic on segment path (`SetValue(value+0)`) | exit 1 — `attempt to perform arithmetic on local 'value' (a table value)` FAIL + raw-identity FAILs |

Focused runs (no full run.sh — orchestrator-owned):

| Suite | Exit | Count |
|---|---|---|
| `lua5.1 tests/combo_points_state.lua` | 0 | 193 checks, 0 failures |
| `lua5.1 tests/druid_state.lua` | 0 | 1828 checks PASS |
| `lua5.1 tests/rogue_state.lua` | 0 | 1138 checks, 0 failures |
| `lua5.1 tests/rogue_guide_state.lua` | 0 | 925 checks, 0 failures |
| `lua5.1 tests/druid_guide_state.lua` | 0 | 95942 checks PASS |
| `lua5.1 tests/options_load_state.lua` | 0 | 4019 checks, 0 failed |
| `lua5.1 tests/appearance_defaults_state.lua` | 0 | 353 checks, 0 failed |
| `lua5.1 tests/bars_state.lua` | 0 | 1353 checks PASS |
| `lua5.1 tests/power_bar_state.lua` | 0 | 256 checks |
| `lua5.1 tests/stance_icon_state.lua` | 0 | 277 checks |
| `lua5.1 tests/toc_check.lua` | 0 | 374 checks, 0 failures (local-count guard holds) |
| `lua5.1 tests/wiring_check.lua` | 0 | 958 checks, 0 failures (1 pre-existing accepted defect) |
| `luacheck <10 touched files>` | 0 warnings / 0 errors | bars, druid, rogue, config_presets, option_tables, combo + 4 updated suites |
| `luac5.1 -p <touched .lua>` | 0 | clean |

## Files changed (this lane only)

- `bars.lua` — `ST:new_combo_points` factory + enum (additive, after `new_pips`)
- `classes/druid.lua` — combo resolver/anchor/ensure/update/tick/driver; old vf pips removed
- `classes/rogue.lua` — combo resolver/anchor/ensure/update/tick/driver
- `config_presets.lua` — `combo_points_enabled`/`combo_points_style` defaults (both classes)
- `option_tables.lua` — enable toggles + style selects (both classes)
- `tests/combo_points_state.lua` (NEW), `tests/run.sh` (+1 line), pin updates in
  `tests/druid_state.lua`, `tests/bars_state.lua`, `tests/options_load_state.lua`,
  `tests/druid_guide_state.lua`
- compat.lua: **untouched** (probe verdict needed no wrapper). Off-limits honoured.

## Residuals / UNVERIFIED (closing probes named)

1. **CP secrecy in-client (runtime confirmation of the branch docs):**
   `/run print(C_Secrets.ShouldUnitPowerBeSecret("player",4))` in combat on
   Forever; and `/run print(GetComboPoints("player","target"))` + `type()`/
   `issecretvalue` on the result. Branch APIDocumentationGenerated is the
   contract; this closes "does the Camelot client restrict player CP in
   practice, and does the restricted value reach `api.GetPlayerPower(4)`".
2. **Segment/bar paint under a genuinely restricted value in-client:** on
   Forever in combat with a finisher ready, segments should fill 5/5 and the
   bar show the number, with no Lua error (guard counter in `/st diag` stays
   clean). The sandbox models the sink contract; only the client proves the
   Camelot StatusBar accepts it (power-bar precedent says yes).
3. **Layout stacking:** combo row at anchor BOTTOMLEFT −18 sits below the
   power bar (14 px at −2) when both are on; verify no overlap with the
   druid D5/D6 centred readouts in-client (old pips offset was chosen clear of
   them; anchor vs vf geometry differs by the bar border — visual check).
4. **Nil-flip (above):** legacy deliberate-off druid profiles flip on once at
   upgrade via AceDB fill; operator may want the chained migration filed.
5. **Max combo points > 5:** factory is fixed 0–5 (classic rogue/druid
   contract; Forever `UnitPowerMax(4)` could in principle exceed 5 — the
   segments' constant ranges cap at 5 visually). If a Forever source grants
   >5, segments/bar saturate at 5. UNVERIFIED against Forever data; closing
   probe: `/run print(UnitPowerMax("player",4))` on a geared Forever rogue.
6. Design-mode drag of the new elements (`druid_pips`/`rogue_pips` keys) is
   session-only (same as the old pips seam); persisted positions remain the
   options-pass debt already noted at the old call site.
