# Final verification — Forever hunter spark pass (t7)

- Date: 2026-12-12
- Verifier: state-auditor (AgentTeams `forever-hunter-spark-pass`, task t7,
  attempt 519ae8cf) — independent of t2/t3/t4/t10 implementers and t6/t11
  reviewers; no product code edited by this lane (one ignored scratch file
  removed, disclosed in §3).
- Dependencies consumed as source material: t2 (spark), t4 (hunter colours),
  t3 (Warrior HS removal), t6 (HS cross-review PASS), t10 (R1+R2 repair),
  t11 (round-2 review PASS). Baseline: `bench/baseline_forever_hunter_spark_2026-12-12.md` (t1).

## Verdict

**PASS — offline gate.** Every gate below was run fresh by t7 on the merged
tree; no count is carried over from a lane report. In-client WoW Forever
behaviour remains **UNVERIFIED** (§5) — offline PASS is not an in-client claim.

## 1. Fresh gate matrix (t7 runs, 2026-12-12)

| Check | Command | Result |
|---|---|---|
| Offline harness | `bash tests/run.sh` | **64 steps, 0 failed, exit 0** |
| Luacheck (inside harness, not run separately) | `luacheck .` leg of run.sh | **0 warnings / 0 errors in 114 files** |
| WoW Lua LSP full gate (once) | `/home/sam/wowlua-ls/target/release/wowlua_ls check .` | **0 errors / 0 warnings**, 52 files, 108,507 lines, 110 library files skipped, exit 0 (11,219 hints hidden by default severity) |
| Per-file LSP | `lsp_diagnostics` on bars.lua, config.lua, config_presets.lua, option_tables.lua, classes/warrior.lua | **no diagnostics** on all five |

The fresh wowlua_ls result closes t1's UNVERIFIED item: the CHANGELOG 2.2.7
header claim (64/0; luacheck 0/0 in 114 files; wowlua_ls 0/0 across 52 files)
is now re-verified on the final tree including all team lanes' edits.

## 2. Independent mutation spot-check (t7, isolated copy)

- Copy: `rsync` of the tree excluding `.git/docs/bench/desks/.agent-teams/Media/*.png/*.tga`
  to a `/tmp/st_mut_gate.*` dir (removed after the run; `git status` row count
  unchanged at 28 before/after).
- Control (untouched copy): `lua5.1 tests/bars_state.lua` → **PASS 1305 checks**.
- Mutant: `bars.lua:1322` discriminator `shown_progress - progress > 0.25`
  → `> 999`. Result: **FAIL — 12 of 1305 checks failed**, named pins including
  both backdated-fresh-swing snaps (got 189.7, want 10.1625 / 9.485), rescale-lag
  and pause-freeze/resume pins (got 189.7, want 20.325 / 31.165) — byte-identical
  values to the t10/t11 independent reproductions. (The FAIL summary was
  captured through a grep pipeline, so t7 cites the printed FAIL lines rather
  than a pipeline exit code; t10/t11 recorded exit 1 for the same mutant.)
  An earlier t7 attempt with a wrong pattern string ran unmutated (control
  PASS) and was discarded, then re-run correctly as above.
- This spot-check covers the R1 discriminator only. The remaining mutation
  evidence (t2 A2b lockstep pins, t3 M1–M3, t4 migration pins, t10 pause-guard
  mutant, t6/t11 reviewer mutants) is lane- and reviewer-produced as cited in
  the dependency results; t7 did not re-execute those.

## 3. Captain diff audit vs t1 baseline

Porcelain v1 parsed by fixed columns (`substr($0,1,2)`), cross-checked against
raw rows and `git diff --stat`:

- **HEAD unchanged**: `6890ccb` (2026-12-11), identical to t1 baseline. No
  commits by any lane; staged column empty (0 staged, 23 unstaged).
- **Modified: 23 paths** (t1 baseline 13 + 10 team-added). Diff vs HEAD:
  947 insertions / 130 deletions across 23 files.
  - Pre-existing at t1 (13): `.wowluarc.json`, `CHANGELOG.md`,
    `Libs/LibAnimate/lib.xml`, `README.md`, `SwedgeTimer.toc`, `bars.lua`,
    `class_tools_hud.lua`, `classes/warrior.lua`, `dashboard.lua`, `main.lua`,
    `tests/bars_state.lua`, `tests/dashboard_state.lua`, `tests/warrior_state.lua`.
  - Added by team lanes (10): `config.lua`, `config_presets.lua`,
    `option_tables.lua`, `tests/appearance_defaults_state.lua`,
    `tests/forever_hud_templates_state.lua`, `tests/hud_state.lua`,
    `tests/hud_templates_state.lua`, `tests/hunter_state.lua`,
    `tests/options_load_state.lua`, `tests/warrior_guide_state.lua`.
    Each matches a declared lane scope (t2 bars+tests, t3
    warrior/config_presets/option_tables + its five suites, t4
    config_presets/config/option_tables + appearance/hunter suites).
- **Untracked: 5 paths** — `.agent-teams/forever-hunter-spark-pass/` (team
  state), `bench/baseline_forever_hunter_spark_2026-12-12.md` (t1),
  `bench/battle_shout_spark_audit_2026-12-11.md` + `bench/libanimate_audit_2026-12-11.md`
  + `docs/Logo.jpeg` (all three pre-existing at t1). No teammate scratch dirs
  (`*scratch*` find: none) and no root temp files remain.
- **Frozen Interface line verified**: `git diff HEAD -- SwedgeTimer.toc` contains
  no `## Interface` change — only the pre-existing 2.2.7 version bump and the
  pre-existing `Libs\LibAnimate\lib.xml` load line. Current line (unchanged):
  `11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001`. Version in sync:
  toc `2.2.7`, `main.lua:5` `2.2.7`.
- **`Libs/` untouched by this team**: the sole Libs delta vs HEAD is the
  pre-existing `Libs/LibAnimate/lib.xml` duplicate-LibStub removal, identical
  hunk to the t1 baseline capture. No lane edited it further.
- **`docs/swedge/` untouched**: zero porcelain rows, zero diff.
- **Forever-critical files untouched by the pass** (zero delta vs HEAD):
  `swing_source.lua`, `compat.lua`, `classes/hunter.lua`, `hunter_ui.lua`,
  `forever_guide.lua` — consistent with t2/t4 diagnoses; all spark/colour/HS
  behaviour change is confined to `bars.lua`, `config*.lua`,
  `option_tables.lua`, `classes/warrior.lua` (HS hunks only; its pre-existing
  Battle Shout hunks from the 2.2.7 wave preserved) and test suites.
- **Scratch removed by t7**: `luac.out` (20,091 bytes, dated Nov 18, matched
  `.gitignore:1`, untracked) deleted before the gate so no workspace-wide scan
  could read a stale byproduct. It was never tracked operator work.
- Pre-existing modified paths were preserved exactly — no checkout/clean/stash
  by any lane in this pass.

## 4. Scope notes (honest boundaries of this verdict)

- Semantic correctness of the three changes rests on the lane proofs plus the
  two independent cross-reviews (t6 PASS for HS; t11 PASS for R1+R2), consumed
  above — t7 verified gate counts, diff scope, and one fresh mutant; t7 did
  not re-derive t4's truncated "read-together" tail or re-audit colour
  semantics beyond diff-scope conformance.
- Known non-blocking residual from t11: an early-interrupt backdate with stale
  fraction ≤ ~0.29 still holds until raw progress catches it (bounded by the
  0.25 discriminator at `bars.lua:1322`; max ~25% of a swing at ≤29% fill, no
  teleport). Captain may file as follow-up; it does not fail this gate.
- The whole 2.2.7 wave (pre-existing + team) remains **uncommitted** on HEAD
  `6890ccb`. Commit/version disposition is the operator's; this pass made no
  git commits (standing rule).

## 5. UNVERIFIED — in-client (operator session required)

No in-client Forever (Camelot 16001) pass is recorded for: spark/glide feel on
the hunter bars, white Auto Shot bar readability on the new background alpha,
cast-bar blue on the restricted cast path, HS slot absence in the live Main
HUD, or any 2.2.7 item (LibAnimate load, dashboard fade, Battle Shout shadow).
Offline-green proves the code paths the suites model; only the operator's
client session closes feel/look claims.

— state-auditor, 2026-12-12
