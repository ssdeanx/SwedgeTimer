# Final verification — bar-polish pass 2 (Forever GCD / alpha / flash)

- Date: 2026-12-12
- Verifier: final-verifier (AgentTeams `forever-bar-polish-pass2`, tasks t7/t8)
  — independent of the t1/t2/t3 implementers and the t4/t5/t6 reviewers; no
  product code edited by this lane (docs only, t8).
- Dependencies consumed as source material: t1 (GCD diag), t4 (GCD review
  PASS), t2 (flash seam), t5 (flash review PASS), t3 (alpha tri-state+dwell),
  t6 (alpha review PASS), t10 (dim_oor desc + pins), t11 (stale comment tidy),
  t7 (this lane's fresh gate/audit/mutation). Baseline:
  `bench/final_verification_forever_hunter_spark_2026-12-12.md`.

## Verdict

**PASS — offline gate.** Every gate below was run fresh by t7 on the merged
tree. In-client WoW Forever (Camelot 16001) behaviour remains **UNVERIFIED**
(§5) — offline PASS is not an in-client claim, and the `/st diag` gcd counters
are the probe that closes it.

## 1. Fresh gate matrix (t7 runs, 2026-12-12)

| Check | Command | Result |
|---|---|---|
| Offline harness | `bash tests/run.sh` | **64 steps, 0 failed, exit 0** |
| Luacheck (inside harness, not run separately) | `luacheck .` leg of run.sh | **0 warnings / 0 errors in 114 files** |
| WoW Lua LSP full gate | `wowlua_ls check .` | **0 errors / 0 warnings**, exit 0 (52 files, 108,756 lines, 181 library files skipped) — re-verified by t8 after t12 restructured `note_gcd_diag` via an annotated `gcd_diag_table` helper (no suppression, no behaviour change). At t7 the same gate measured 2 `need-check-nil` warnings at `bars.lua:1715`–`1716` (runtime-safe narrowing false positive, disclosed unsuppressed in the t7 record); t12 wired the narrowing properly and the final tree is 0/0. (t7's first capture was tail-only and lost; disclosed re-run saved the full log.) |
| Per-file LSP | `lsp_diagnostics` on main.lua, bars.lua, diag.lua, LibGlobalCooldown.lua, option_tables.lua + the four pass-2 test suites | **no diagnostics** on all five product files; test files show only pre-existing harness globals (`io`/`os`/`loadfile`, plus the known `bars_state:4700` redundant-parameter). Note: bars.lua pull diagnostics reported clean while `check .` reported the 2 warnings — discrepancy recorded, not hidden. |

Targeted suite counts on the merged tree (t7/t8 fresh): `bars_state.lua`
**1353**, `main_init_state.lua` **1236**, `diag_state.lua` **410**,
`options_load_state.lua` **4006 checks, 0 failed**.

## 2. Independent mutation spot-check (t7, isolated copy)

- Copy: tree minus `Media/docs/.git/bench/desks/.agent-teams` on `/tmp`
  (removed after; repo porcelain unchanged at 38 rows before/after).
- Control: `lua5.1 tests/bars_state.lua` → **PASS 1353**, exit 0.
- Mutant: `OOR_DIM_DWELL_SECONDS` `0.5 → 0` in the copy's `main.lua` →
  **exit 1, 9 named FAILs** (dwell start, boundary flutter passes 1/3/5/7,
  sustained-exit dwell, 0.49 s edge, mid-dwell unknown reset ×2).
- Restored copy → **PASS 1353**, exit 0.
- Remaining mutation evidence is lane/reviewer-produced (t2 §14c pins via
  t5 RV1–RV4; t3 M1–M6; t6 R1–R4; t10 desc mutant; t1 diag pins via t4) and
  was consumed, not re-executed, per §4 scope note in the spark-pass record.

## 3. Captain diff audit vs HEAD `6890ccb`

- HEAD unchanged; 0 staged. 28 modified + 10 untracked rows = spark-final
  23 modified + pass-2 additions (`LibGlobalCooldown.lua`, `diag.lua`,
  `tests/diag_state.lua`, `tests/main_init_state.lua`, team-state file).
- **`## Interface` line diff-empty** (`11509, 20506, 38002, 40402, 50500,
  120107, 120105, 16001`); version still 2.2.7 in toc + main.lua (no bump
  this pass).
- **Tracked `Libs/` delta** = only the pre-existing `Libs/LibAnimate/lib.xml`
  one-line hunk. `Libs/RGX-Framework/` and `Libs/LibRangeCheck-3.0/` are
  operator-kept untracked library roots (captain-added to `.wowluarc.json`
  `library`, 21 entries) — kept, not scratch.
- **`docs/swedge/` zero rows/diff.** Zero-delta vs HEAD: `swing_source.lua`,
  `compat.lua`, `classes/hunter.lua`, `hunter_ui.lua`, `forever_guide.lua`.
- Dim defaults untouched (`dim_oor = true`, `dim_alpha = 0.6` at
  `config_presets.lua:243-244`). One-writer-sequential on `main.lua`
  (t2 → t3 → t11 via DAG); `bars.lua`/`diag.lua`/`LibGlobalCooldown.lua` t1;
  `option_tables.lua` t10. No scratch/`luac.out` after the gate.

## 4. Operator probe — `/st diag` gcd line (closes the UNVERIFIED items)

On WoW Forever (Camelot 16001), in combat, then run **`/st diag`** (verbose
report includes the `gcd` line; read-only, never writes):

- **GCD underlay (ranged bar):** fire instant GCD spells during combat and
  watch the ranged bar. Healthy chain: LibGlobalCooldown `forever_polls`
  and `on_gcd_true` rise, `stored` rises with `object_nil` staying 0; bars
  `present`/`attempts` rise and `sink_ok` rises **with the underlay visible**.
  `sink_refused` rising means the protected sink refused the handle (report
  the numbers — pcall success alone proves nothing, a refused protected call
  can fail silently). `no_sink` means the bar/Cooldown frame was not built
  (layout/visibility issue, not the sink). `probe_throw`/`probe_secret` are
  telemetry only — the probe never gates the handle.
- **Flash:** continuous melee for ≥3 swings — a flash should land on each
  strike; no flash on the first swing after init/stop.
- **Alpha:** no target or unreadable range → no dimming; straddling the
  range boundary → no strobe; sustained definitively-out-of-range with
  `dim_oor` on → dims after ~0.5 s and restores on the next pass once back
  in range or targetless.

Paste the `gcd` line text back into the journal/bench trail.

## 5. UNVERIFIED — in-client (operator session required)

No in-client Forever pass is recorded for: GCD object-sink acceptance from
tainted code in combat, strike-land flash feel, alpha/dwell feel, or any
earlier 2.2.7 item (LibAnimate load, dashboard fade, hunter spark feel,
white Auto Shot bar, Warrior HUD). Offline-green proves the paths the suites
model; only the operator's client session closes feel/look claims.

— final-verifier, 2026-12-12
