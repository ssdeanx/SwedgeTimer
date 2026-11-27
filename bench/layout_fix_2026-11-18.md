# layout lane — 2026-11-18 wave report (bar stability, power bar, hunter hand rule, aspect icon)

Desk: `desks/layout-2026-11-18` · lane L in the 2026-11-18 wave · version stays **2.2.2**
(no CHANGELOG/README/`Libs/`/`docs/` edits, no git). Baseline tree `dd29b7a`.

Scope delivered: the four brief items (L1–L4) plus the three Lead follow-ups (stance-init
seam, `range` diag token, ldb feed + post_init routing) and the audit items folded in by
the Lead (`bench/audit_2026-11-18.md` §H1/H2/H3, LOW L3).

## 1. Root causes, verified on the untouched tree

1. **Pop-then-jump (hunter melee stack).** `hunter_ui.apply_melee_stack` was only reached
   from `ST.HUNTER.on_bar_update` (`classes/hunter.lua:1405` → `hunter_ui.on_bar_update`),
   i.e. from a *visible* bar tick. `ui.build`/`ui.init` (`hunter_ui.lua:663/762`) never
   applied it and the always-running anchor tick (`ui.poll`/`tick_once`,
   `hunter_ui.lua:334/346`) did not either, so the MH anchor kept its stale LibWindow row
   until the first visible tick after `ST:show_bar` called `Show()` — the operator's
   pop-then-jump.
2. **Power bar.** `power_bar.lua`'s `usable_hand_frame` returned `anchor.bar_frame` (the
   activity-gated surface `hide_bar` hides) and `choose_anchor` required it *visible*; with
   both melee bar frames hidden out of combat the bar hid (`why=no-anchor`), and `layout`
   re-pointed from a 0.25 s rect poll instead of following the never-hidden anchor.
3. **No hunter distance rule.** `hand_visibility_needs_activity` (`main.lua:3200` pre-edit)
   treated the mainhand as always-on, and the ranged hand had no melee rule: an armed Auto
   Shot kept the ranged bar up in the dead zone while the melee hands stayed up at range.
4. **Aspect icon.** `ui.update` ran `ranged_ui_allowed` first and `hide_all` hid the icon out
   of combat; its aura read unpacked 10 values, did `name ~= nil` *before* any secret check,
   ignored the 11th `restricted` flag and walked all 40 rows even on a genuine end-of-list.

## 2. Changes (file:line in the final tree)

| file | change |
|---|---|
| `main.lua:378` | `ST:show_bar` calls `self:class_prepare_bar_show(hand)` after the built-frame guard and before any `show_hand_frames(...)` branch, so the class geometry is final when `Show()` runs. |
| `main.lua:3718/3723` | guarded generic class dispatchers (`dispatch_class_prepare_bar_show` / `..._bar_visibility_override`) using the `class_module.<hook>(` shape that `tests/wiring_check.lua` recognises as a dispatch proof. |
| `main.lua:3728` | `ST:class_prepare_bar_show(hand)` — nil-safe, house-guarded, returns the guard status. |
| `main.lua:3742` | `ST:class_bar_visibility_override(hand)` — tri-state (`false` hides / `true` continues / `nil` no opinion, also for an isolated throw). Never force-shows. |
| `main.lua:3447-3452` | `handle_bar_visibility`: after the show rule **and** the activity gate pass, an explicit class `false` hides the hand and records the new `range` token; `true`/`nil` continue. |
| `main.lua:3389-3391` | `note_hand_hide_reason` token list documents `range` (hunter distance rule). |
| `main.lua:1226-1232` | `post_init` show loop now routes every hand through `self:handle_bar_visibility(hand)` instead of an unconditional `show_bar` — the show rule, the activity gate and the class veto apply at login (audit LOW L3). |
| `main.lua:1159` | `ST:init_stance_icon()` — mirrored `init_aura_icons` seam: absent module = harmless `false`, throwing init isolated + announced once, `created == true` reported. |
| `main.lua:1251` | `post_init` calls the stance seam right after `self:init_aura_icons()`. |
| `main.lua:1961-1965` | `PLAYER_ENTERING_WORLD` once-per-session stance retry (`stance_icon_world_retry_used`, same shape as `weave_range_world_retry_used`). |
| `classes/hunter.lua:1410` | `ST.HUNTER.prepare_bar_show` — guarded call into `st.hunter_ui.apply_melee_stack`; nil-safe without the module / with the stack off. |
| `classes/hunter.lua:1427` | `ST.HUNTER.bar_visibility_override` — practice active → nil; no attackable target or non-numeric `target_distance` → nil; melee hands hide unless `in_melee_range == true`; ranged hides when `in_melee_range == true` (an armed Auto Shot cannot keep it up in the dead zone); everything else nil. |
| `hunter_ui.lua:192` | `ranged_config_allowed` split out of `ranged_ui_allowed` (class/spec/hand enable flags without the hand's show rule). |
| `hunter_ui.lua:452` | `ui.apply_melee_stack` reentrancy guard `ui.applying_stack`, cleared even on a throw; body is the unchanged idempotent width/point pass. |
| `hunter_ui.lua:353` | the always-running anchor tick (`tick_once`) pins the melee stack **before** `ui.update`, while the MH bar is hidden/idle. |
| `hunter_ui.lua:820` | `ui.init` applies the stack at BUILD, right after `ui.build`, before the post_init show loop. |
| `hunter_ui.lua:1954` | `ui.hide_all(self, keep_aspect)` — the show-rule branch hides the ranged set without clobbering the icon's current state. |
| `hunter_ui.lua:2019-2031` | `ui.update` gate-false branch: hide the ranged widgets, then run `update_aspect_icon` when the CONFIG half still allows the hand (out of combat / show rule off). The icon's own throttle preserves its visual between scans. |
| `hunter_ui.lua:1861-1934` | `update_aspect_icon` reads the full 11 values, computes `api.is_secret` for name and spell id FIRST, treats a row as end-of-list only when the ten values are nil **and** no restricted flag is set, keeps scanning past a restricted row, and never compares/table-keys a secret. End-of-list now stops the scan (was 40 rows every 0.1 s). |
| `power_bar.lua:229` | `usable_hand_frame` returns the hand's **anchor frame** (the position carrier `hide_bar` never hides), still gated on `ST:bar_is_enabled(hand)`. |
| `power_bar.lua:241` | `choose_anchor` needs no visibility: the bottom-most enabled ROW owns the slot (offhand → mainhand), `why=no-anchor` only when no enabled hand anchor exists. |
| `power_bar.lua:282/309` | `layout` keeps width/height/fill/strata/level, sets the point only when the owning anchor identity changes, and uses a relative `TOPLEFT→BOTTOMLEFT` point — drags, resizes and the hunter melee stack follow automatically; the old `frame_visible`/rect-rounding path was removed. |
| `bars.lua:1479` | broker feed driven by the mainhand **or** the ranged visible tick; the ranged tick passes the normalised `"mainhand"` token because `ldb.update` still owns the mainhand-only guard + 4/s throttle (`ldb.lua` untouched). |
| `diag.lua:516-519` | `/st diag` `why=` token list documents `range` (Lead-extended scope). |
| tests | `tests/hunter_state.lua`, `tests/power_bar_state.lua`, `tests/main_init_state.lua`, `tests/bars_state.lua`, `tests/diag_state.lua` (see §3–§4). |

### Power-bar option description (for the stance lane, who owns `option_tables.lua`)

Exact wording to ship — both lanes agree, use it verbatim:

> Show your primary resource under the bottom-most enabled melee bar: mana, rage, energy
> or focus as the client reports it. Visible in and out of combat; it hides only when the
> class has no enabled melee bar or the client cannot answer the power read.

The module header (`power_bar.lua`) carries the same contract in its PLACEMENT paragraph.

## 3. Red-first evidence (untouched tree, new pins only)

- `lua5.1 tests/hunter_state.lua`: **22 of 2177 checks failed**, e.g.
  `L1a: the mainhand is already stacked after post_init (no tick) (got CENTER, want TOPLEFT)`,
  `L1a: the mainhand takes the ranged width at build (got 200, want 275)`,
  `L1b: the idle anchor tick re-pins a stale mainhand`,
  `L1c: the hunter exposes prepare_bar_show`, `L3: the hunter exposes bar_visibility_override`,
  `L4a: the aspect icon shows with the ranged show rule off (out of combat)`,
  `L4b: the aspect scan stops at the first genuinely absent row (got 40, want 2)`.
- `lua5.1 tests/power_bar_state.lua` (rewritten to the new contract): every L2 pin failed on
  the untouched module, e.g. `the bar shows at init even with both melee bar frames hidden`,
  `the bar mounts on the mainhand anchor frame (got <bar_frame>, want <anchor_frame>)`,
  `the point hangs off the anchor's bottom-left (got TOPLEFT, want BOTTOMLEFT)`,
  `an enabled hidden melee row is a painted state, not no-anchor (got no-anchor, want nil)`,
  `an idle (hidden) offhand row keeps the power bar up`.
- `lua5.1 tests/main_init_state.lua`: **11 of 1166 checks failed**, e.g.
  `L1: show_bar asks the class to prepare the hand first (got nil, want mainhand)`,
  `L1: the hand geometry is repaired BEFORE the bar frame's Show()`,
  `L3 dispatch: main.lua exposes class_bar_visibility_override`,
  `L3: the vetoed hand records the range hide token (got nil, want range)`,
  `stance: post_init initialises the stance icon right after it`,
  `stance: world entry retries the failed init once`.

Two pins are mutant-killed rather than red-first (plain Lua cannot make a comparison on a
secret raise): `L4b: a secret name never matches` and `L4b: a restricted row is
keep-scanning, never the end of the list`. `tests/hunter_state.lua`'s SEC-7 fixture was
re-cut to model a restricted row the way `api.UnitAuraRaw` really reports one (ten values +
the 11th `restricted` flag from a secret field), because its old nil "holes" model a row a
real client never returns and would now read as a genuine end-of-list.

## 4. Mutation proofs (isolated `/tmp` copy, ONE mutant at a time)

Tree copied with `rsync -a --exclude=Media --exclude=.git --exclude=docs --exclude=desks
--exclude=.dsh-progress` (the `bench/hunter_practice_designer_2026-10-19.md` fixture is
included because `tests/hunter_state.lua:5896` reads it — excluding `bench/` makes that
suite unloadable; bench is 5.9 MB of text). Every mutant restored from the pristine copy
after its run; the whole `/tmp` tree was deleted at the end. Never mutated the real tree.

| # | mutant | suite | exit | FAIL lines | named pin |
|---|---|---|---|---|---|
| M1 | remove `ui.init` build-time stack apply | hunter_state | 1 | 13 | L1a: mainhand already stacked after post_init |
| M2 | remove `tick_once` idle stack apply | hunter_state | 1 | 6 | L1b: idle anchor tick re-pins a stale mainhand |
| M3 | remove `class_prepare_bar_show` from `show_bar` | main_init_state | 1 | 4 | L1: show_bar asks the class to prepare |
| M4 | hunter `prepare_bar_show` no-op | hunter_state | 1 | 4 | L1c: prepare repairs the stale mainhand |
| M5 | power bar mounts on `anchor.bar_frame` | power_bar_state | 1 | 72 | an enabled mainhand shows the power bar |
| M6 | mainhand always owns the power-bar slot | power_bar_state | 1 | 6 | an enabled offhand owns the bar |
| M7 | remove the class veto from `handle_bar_visibility` | main_init_state | 1 | 5 | L3: vetoed hand records the range token |
| M8 | hunter rule returns nil | hunter_state | 1 | 4 | L3: 30 yd hides the mainhand |
| M9 | show-rule branch plain `hide_all` (no aspect) | hunter_state | 1 | 3 | L4a: aspect icon shows out of combat |
| M10 | aspect scan never ends early | hunter_state | 1 | 2 | L4b: scan stops at first absent row |
| M11 | secret name table-keyed | hunter_state | 1 | 2 | L4b: secret name never matches |
| M12 | `post_init` shows every hand | main_init_state | 1 | 2 | post_init: hunter MH not re-shown at ranged |
| M13 | ldb fed by the mainhand only | bars_state | 1 | 3 | ldb ranged: ranged tick drives the broker |
| M14 | remove stance init from `post_init` | main_init_state | 1 | 5 | stance: post_init initialises after aura row |
| M15 | remove stance world retry | main_init_state | 1 | 3 | stance: world event retries once |
| M16 | `range` token mislabelled `show-rule` | diag_state | 1 | 2 | hide-reason token range is wired |

**16/16 killed.** Note on M8: the first form (`return nil` before other statements) is a
Lua 5.1 *syntax* error ("return must be the last statement"), so it was re-cut as
`if true then return nil end` and then killed 4 named pins (exit 1) — recorded as a
corrected mutant, not a survivor.

Idempotence/behaviour extras pinned: a second `hunter_ui.init` issues no extra sizing pass;
the exact-point/width compare keeps the idle tick cheap; the bar's row switch re-points
exactly once and latching holds; the offhand tick still never feeds the broker.

## 5. Green evidence (final tree, both lanes merged)

| gate | result |
|---|---|
| `lua5.1 tests/hunter_state.lua` | PASS — 2197 checks |
| `lua5.1 tests/power_bar_state.lua` | PASS — 230 checks |
| `lua5.1 tests/main_init_state.lua` | PASS — 1182 checks |
| `lua5.1 tests/bars_state.lua` | PASS — 1272 checks |
| `lua5.1 tests/diag_state.lua` | PASS — 395 checks |
| `lua5.1 tests/real_wire_state.lua` (main.lua loader) | 1016 checks, 0 failures (3 expected-fail, pre-existing) |
| `lua5.1 tests/range_source_state.lua` (main.lua loader) | PASS — 161 checks |
| **`bash tests/run.sh`** | **60 steps, 0 failed** (incl. `luac5.1 -p` root+classes, wiring_check, toc_check) |
| `luacheck .` (inside `tests/run.sh`) | **5 warnings / 0 errors in 107 files** — the same 5 pre-existing warnings as baseline; the 2 extra files vs the 105-file baseline are the stance lane's `stance_icon.lua` + `tests/stance_icon_state.lua`, both clean |
| `wowlua_ls check .` | **0 errors / 119 warnings** — exact baseline match (one transient `hunter_ui.lua` shadowing warning from the first aspect-reader draft was fixed by renaming the unpacked locals) |

Cross-lane notes: the stance lane landed `stance_icon.lua`, `SwedgeTimer.toc`,
`config_presets.lua`, `option_tables.lua`, `tests/run.sh`, `tests/toc_check.lua` while this
lane ran (step count 59→60, luacheck files 105→107 — a named transient, not a failure).
`wiring_check` initially flagged my two new class hooks as "defined but NEVER called" until
the dispatch was written in the generic `class_module.<hook>(` shape; it now passes. Two
`bars_state` fixtures assumed `post_init` unconditionally shows the ranged bar: after the
LOW-L3 routing the hunter visual fixture puts the character in combat (the visual set's
gate is the CONFIG half) and the decouple fixture leaves `target_distance` unknown so it
continues to pin the activity gate; the new distance rule is pinned in `hunter_state`.

## 6. Residuals / UNVERIFIED (in-client is the only close)

- **UNVERIFIED in-client (operator session):** all four visible behaviours — no pop-then-jump
  on combat start; power bar visible in and out of combat (and following a drag); hunter
  melee hands hidden at ≥5 yd / ranged hidden at ≤5 yd (armed Auto Shot included); aspect
  icon visible out of combat. Offline suites prove the decision contracts, never the frames.
- **UNVERIFIED in-client (Forever restricted moments):** the secret-safe aspect read. Plain
  Lua cannot make `name ~= nil` raise, so the no-comparison-before-`is_secret` ordering is
  pinned behaviourally only for the *match/skip* outcome (`L4b`) plus source shape; the real
  raising contract needs a restricted Forever aura moment.
- **Residual named per Lead (no new idle driver):** the class per-frame hooks
  (`ST.HUNTER.on_bar_update` pre-gate work: trap expiry, shot-reset suppression, queue tint,
  auto-repeat backstop, guide/HUD) still run only from a *visible* bar tick. With the new
  rules there is a narrow in-combat state where both hand sets are hidden — e.g. a target at
  ≤5 yd while the melee hands' show rule is off, or a target at ≥5 yd with the MH bar
  activity-hidden — so those hooks pause until a visible tick resumes. Filed as a follow-up,
  not built here.
- `ldb.lua` keeps its own `hand ~= "mainhand"` guard: `bars.lua` normalises the token, so the
  feed publishes the mainhand state from either visible tick. `ldb.lua` untouched.
- `/st diag` `why=no-anchor` meaning is unchanged (reported, not edited); only the token list
  in `diag.lua` gained `range`.
- Not touched (scope): version fields (still 2.2.2), `CHANGELOG.md`, `README.md`, `Libs/`,
  `docs/`, git. `config_presets.lua` / `option_tables.lua` / `stance_icon.lua` /
  `tests/run.sh` / `tests/toc_check.lua` are the stance lane's files; the power-bar option
  wording above is filed for that lane instead of edited here.
