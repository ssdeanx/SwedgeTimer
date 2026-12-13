# Baseline audit — CHANGELOG, recent changes, tree/test state (Forever focus)

- Date: 2026-12-12
- Auditor: state-auditor (AgentTeams `forever-hunter-spark-pass`, task t1, attempt f02ba2e8)
- Mode: read-only on product code; no product file edited by this lane.
- Bench-read trail read first: `workshop.md`, `CAIRN.md`, `desks/journal.md`,
  `bench/lessons.md`, then `CHANGELOG.md` head + git log/diff/status.

## 1. Tree state (verified 2026-12-12)

- Working directory: `/home/sam/SwedgeTimer`
- HEAD: `6890ccb` — `feat(libanimate): add initial XML configuration for LibAnimate with required scripts` (2026-12-11)
- Recent committed history (`git log --oneline -20`, head):
  - `6890ccb` LibAnimate initial XML
  - `1d04d2e` brand-themed dashboard, utility HUD racials, Forever rotation evaluators
  - `4dd55df` README for apls_tbc provenance
  - `f640163` code structure cleanup
  - `fa189f0` live summon hawk tracker + Forever class auras (v2.2.5)
  - `8d579ef` release 2.2.4 utility/class-tools HUDs + Forever updates
  - `b92c088` release v2.2.3 class-color migration, practice keybinds, HUD updates
  - `4735b8b` stance icon + bar visibility stabilization
  - `dd29b7a` guide cooldown nil guard
  - `f2b6092` release 2.2.2

### Uncommitted wave present BEFORE this team started (do not attribute to t1)

`git status --short` shows 13 modified files (397 insertions, 32 deletions) +
4 untracked paths:

Modified: `.wowluarc.json`, `CHANGELOG.md`, `Libs/LibAnimate/lib.xml`, `README.md`,
`SwedgeTimer.toc`, `bars.lua`, `class_tools_hud.lua`, `classes/warrior.lua`,
`dashboard.lua`, `main.lua`, `tests/bars_state.lua`, `tests/dashboard_state.lua`,
`tests/warrior_state.lua`.

Untracked: `.agent-teams/forever-hunter-spark-pass/` (this team),
`bench/battle_shout_spark_audit_2026-12-11.md`,
`bench/libanimate_audit_2026-12-11.md`, `docs/Logo.jpeg`.

Load-bearing uncommitted deltas relevant to downstream lanes:

- `SwedgeTimer.toc`: `## Version` 2.2.6 → `2.2.7` and one added line
  `Libs\LibAnimate\lib.xml` (after LibSharedMedia). The `## Interface` line is
  NOT touched by the uncommitted diff. Team freeze therefore = the current line
  below; downstream lanes must not edit it.
- `Libs/LibAnimate/lib.xml`: pre-existing removal of the duplicate bundled-LibStub
  `<Script>` line. This predates the team; team goal says `Libs/` untouched going
  forward. Captain owns disposition — no lane in this pass should edit it further.
- `bars.lua` (+57/−~5): generic leading-edge spark smoothing in `ST:onupdate_common`
  (see §5). This is the single most important baseline fact for the hunter-spark lane:
  the working tree already differs from HEAD exactly in the spark path.
- `main.lua` (+48): `ST.libanimate` / `ST:animate_frame` guarded door + version bump.
- `classes/warrior.lua` (+109): Battle Shout shadow latch, Forever 180 s arm,
  secret-safe `UnitAuraRaw` shout identity, desync-spark latch (see CHANGELOG 2.2.7).
- `class_tools_hud.lua` (+46): shout-slot secret-safety follow-through.

### Single TOC / Interface / version (verified on disk)

- Exactly one root TOC: `SwedgeTimer.toc` (no flavor TOCs).
- `SwedgeTimer.toc:1` — `## Interface: 11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001`
  (note `120107` present; older changelog/journal text still quotes the pre-2.2.4
  line with `120100` — the TOC on disk is authoritative).
- `SwedgeTimer.toc:6` — `## Version: "2.2.7"`; `main.lua:5` — `local version = "2.2.7"`. In sync.

## 2. Offline test state (run once by this lane)

Command: `bash tests/run.sh` — **64 steps, 0 failed, exit 0.**
Its built-in luacheck leg reports **0 warnings / 0 errors in 114 files**
(luacheck was not run separately, per standing directive).

This matches the CHANGELOG 2.2.7 verification header verbatim
(`CHANGELOG.md:5`: 64/0, luacheck 0/0 in 114 files). That header also claims
`wowlua_ls check .` 0 errors / 0 warnings across 52 files; t1 did **not** re-run
the full wowlua_ls gate (directive: one full check only at final gate, never in a
loop), so that count is recorded as **UNVERIFIED by t1** — the final gate lane
must re-capture it on the finished tree.

Every CHANGELOG release header from 2.2.7 back through 2.2.0 states the same
caveat: offline gate only, **all in-client behaviour on WoW Forever/Camelot and
classic clients UNCONFIRMED**. No in-client pass is recorded for any of them.

## 3. CHANGELOG / recent-change summary (Forever-relevant)

- **[2.2.7] (uncommitted on top of HEAD)** — LibAnimate vendored + `/st` dashboard
  fade; Warrior Battle Shout/Commanding tracking fixes (latched shadow, Forever
  180 s Battle Shout arm, secret-safe shout identity) and dual-wield desync-spark
  latch; **generic swing-bar leading-edge spark smoothing** (smoothed displayed
  fraction, never backwards within a swing, forward teleports glided at 4× physical
  rate, new-swing stamps snap). Audits: `bench/battle_shout_spark_audit_2026-12-11.md`,
  `bench/libanimate_audit_2026-12-11.md` (both untracked, pre-date this team).
- **[2.2.6]** — standalone `/st` dashboard; racial cooldowns in Utility HUD +
  Forever 1.60.1 racial ids; buff/progress bars; Forever Elemental Shaman/Balance
  Druid evaluators; 6-zone hunter range helper; Auto Shot strip height 6→8 px,
  spark height matched to bar height; `swing_source.lua` stop-timer rescheduling
  on `UNIT_ATTACK_SPEED`/`WEAPON_SLOT_CHANGED` with `canaccessvalue` guards and
  `PLAYER_SWING_RANGE_UPDATE` wiring.
- **[2.2.5]** — Summon Hawk live 2-slot 18 s guardian tracker (hunter, Forever);
  all-class Forever buff/debuff expansion; Main HUD de-bloat (Serpent Sting,
  Sunder Armor removed from Forever defaults — same pattern the Warrior
  Heroic Strike audit lane will judge).
- **[2.2.4]** — Utility HUD + Class Tools HUD; hunter Auto Shot/Aimed accuracy
  (`maybe_drive_ranged_fallback`, `cast_does_not_clip_auto_shot`); Interface
  `120100`→`120107`; repo-wide wowlua_ls cleanup to 0 warnings.
- **[2.2.3]** — every hand ships class colour at full alpha 1 with one-time exact-match
  migration (`bar_color_alpha1_223`); Forever HUD layout presets; practice keybind
  detection; per-file `lsp_diagnostics` 0/0.

## 4. Journal / lessons state

- `desks/journal.md` (2448 lines) ends at **2026-11-28** (v2.2.3 follow-up:
  Forever HUD layout presets). It therefore lags the December commits and the
  entire uncommitted 2.2.7 wave — treat the tree + CHANGELOG as authority, the
  journal as history. (Workshop rule: "The TREE is the authority.")
- `bench/lessons.md` standing rules downstream lanes inherit:
  - never gate on `st.is_mainline` alone — Forever is mainline-code but must
    behave classic-line for swing features (`bench/lessons.md:9-11`);
  - one writer per file, including `tests/run.sh` and TOCs (`:82-86`);
  - no default-visible change without an explicit gate; new toggles nil-safe
    (`== false` hides, nil = off) (`:38-40`);
  - the Lua 5.1 200-local ceiling is a load failure — new state on module tables
    (`:105-110`); paladin/warrior were at/near the ceiling historically.
- Workshop traps that bite this pass directly (`workshop.md:120-243`): a dispatcher
  shifting one argument freezes every bar (`:168-174`); the ranged bar is the FULL
  swing timer on every client (`:187-191`); a tainted register is not a pcall error
  on Mainline-code clients (`:241`); secret duration objects are the readable
  cooldown channel on Forever (`:242`).

## 5. Forever identity / clock / spark surface (LSP-first, then literal grep)

Navigation used `lsp_symbols` first (`swing_source.lua` outlined; method queries
for `onupdate_common`/`get_time` returned no symbols, so literal grep was the
fallback for those WoW-method names — recorded here honestly).

### Family identity — `compat.lua`

- `compat.lua:48` — `local WOW_PROJECT_FOREVER = WOW_PROJECT_CAMELOT or 18`
- `compat.lua:66-67, 83, 102, 104-106` — project id 18 (or Interface ≥16000 with
  matching id) maps to `family = "FOREVER"` before any Era bucket can claim it.
- `compat.lua:116` — `st.is_mainline = (family == "RETAIL" or family == "FOREVER")`.
  **Downstream warning:** any `is_mainline` gate also fires on Forever. Forever
  behaviour must gate on `st.family == "FOREVER"`, a capability probe, or swing
  activity — never `is_mainline` alone (lesson above).
- `compat.lua:2422-2427` — aligned clock: `GetTimePreciseSec` converted once into
  the `GetTime()` domain; raw precise time must never leave compat (bars compare
  against `GetTime()` domain values).

### Tick + spark — `bars.lua` (`ST:onupdate_common`, line 1242)

- `bars.lua:1262` — one live clock read per tick: `local t = st.api.get_time()`.
  The header comment (`:1257-1261`) records why delta accumulation was removed
  (hidden bars pause OnUpdate; cached deltas resume stale). This contract is
  already landed — the spark lane must not reintroduce elapsed-accumulated clocks.
- `bars.lua:1291` — fill progress is **unsmoothed**:
  `d.current_progress = clamp((t - d.start) / duration)`. Any stamp re-anchor
  (`d.start`/`d.ends_at` moving mid-swing) jumps the fill instantly.
- `bars.lua:1301-1374` — **uncommitted** spark smoothing (comment dated
  2026-12-12): displayed fraction latched per `(start, ends_at)` stamp pair,
  monotonic within a swing, forward teleports rate-limited to
  `4 × (elapsed/duration)` per tick (`:1359`), snap on new stamps (`:1350-1352`),
  `nil/non-positive elapsed` snaps (`:1357`). Spark deco (size/colour) cached per
  hand (`:1326-1344`); anchor set every tick at `CENTER, LEFT, shown*w` (`:1374`).
  Baseline implication: spark-vs-fill divergence is now possible by design — if
  the hunter spark still "jumps", candidate sources are (a) fill jumps while
  spark glides, (b) stamp pair changes every tick (see swing_source reschedules),
  or (c) `elapsed` arriving as 0/nil on the synthetic/first tick. The spark lane
  owns proving which; t1 only maps the surface.

### Swing engine — `swing_source.lua` (Forever native `PLAYER_SWING`)

- `swing_source.lua:82` — `now()` routes through `st.api.get_time()` when present.
- `swing_source.lua:170` `begin_cycle`, `:182` `clear_cycle`, `:186-194`
  `fire_stop_if_current`/`schedule_stop` (counter-guarded `C_Timer.After` stops).
- `swing_source.lua:296` `on_player_swing`; `:268` `read_equipped_speed`
  (ranged falls back to `UnitRangedDamage` on restricted reads, `:285-286`).
- `swing_source.lua:334` `on_unit_attack_speed` and `:394` `on_weapon_slot_changed`
  **re-stamp active cycles mid-swing** when usable speed changes (`:370`) — the
  exact stamp-discontinuity source the bars.lua smoothing comment names
  ("re-stamped swing start, clock-bias recalibration, haste rescale", `:1312-1313`).

### Colour defaults snapshot (for the Auto Shot/cast lane — observation only)

- `config_presets.lua:795,807,822` — HUNTER hands ship
  `get_default_class_color("HUNTER", 1)` (class colour, alpha 1, per 2.2.3).
  Generic fallback `ST.bar_defaults.bar_color_default = {93,58,207,0.9}` at `:262`.
- `config_presets.lua:695` — `hunter_cast_bar_color = {0.35, 0.65, 0.95, 1.0}`
  (already a blue); consumed at `hunter_ui.lua:1074` with per-tick cached
  r/g/b/a compare (`:1079-1081`). Whether that key is user-exposed, Forever-safe
  on the secret cast path, and distinct from the Auto Shot bar colour is the
  downstream lane's audit — do not assume "cast bar needs a new blue default"
  without checking this existing key and saved-profile migration (`:262` comment
  pattern + 2.2.3 `bar_color_alpha1_223` exact-match migration precedent).

### Warrior Heroic Strike presence (for the HS audit lane — observation only)

- `classes/warrior.lua:5081` — HUD slot `hs` = Heroic Strike, spell 78
  (`hud_slot_hs`); rank tables at `:32-36`; queue-drill material at `:4888, 5741`.
  HS has no cooldown by design (next-swing queue) — trackability verdict is the
  downstream lane's; t1 only confirms the Main HUD slot exists in-tree.

## 6. Gaps explicitly UNVERIFIED (not papered over)

1. **In-client Forever behaviour** of every release including uncommitted 2.2.7
   (LibAnimate load, dashboard fade, spark smoothing feel, Battle Shout shadow):
   no in-client pass recorded. Offline-green ≠ in-client-fixed (lesson: the
   operator's AddOns folder is the client).
2. **Fresh `wowlua_ls check .` count** on the current dirty tree: not re-run by
   t1 (final-gate-only directive). CHANGELOG's 0/0/52-files claim is recorded,
   not re-verified.
3. **Whether the uncommitted spark smoothing fixes the hunter jump** in-client,
   and whether the fill (unsmoothed, `bars.lua:1291`) is the remaining jump
   source: needs the spark lane's diagnosis + operator in-client check.
4. **Journal lag**: `desks/journal.md` stops 2026-11-28; December waves are
   documented only in CHANGELOG/git. Captain may want a reconcile entry.

## 7. Handoff notes for downstream lanes

1. **Adopt, don't redo, the uncommitted `bars.lua` spark smoothing.** HEAD has
   none of it; the dirty tree is the baseline. One-writer rule: whoever takes
   `bars.lua` next owns reconciling HEAD+dirty as one change set.
2. **Frozen line**: `## Interface: 11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001`
   — no lane edits it; `Libs/` and `docs/swedge/` untouched.
3. **Clock contract is settled** (one live `st.api.get_time()` per tick,
   `bars.lua:1262`); jumpiness work belongs in stamp/progress handling, not a
   new clock.
4. **Forever gating**: `family == "FOREVER"` / probes / swing activity only —
   `is_mainline` includes Forever (`compat.lua:116`).
5. Baseline gate to beat: `bash tests/run.sh` **64 steps / 0 failed**,
   luacheck-in-harness **0/0 in 114 files** (measured by t1, exit 0).

— state-auditor, 2026-12-12
