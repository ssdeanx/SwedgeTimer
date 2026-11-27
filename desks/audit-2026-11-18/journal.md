# audit-2026-11-18 — desk journal

## worked on

- 2026-11-18 03:30-03:45 ET. Read-only full audit of the SwedgeTimer 2026-11-18 baseline.
- Read the trail first: `AGENTS.md`, `CAIRN.md`, `desks/journal.md` (2026-11-18 wave entry),
  `bench/lessons.md`, `bench/briefs/brief_audit_2026-11-18.md`, plus the two in-flight lane
  briefs (`brief_layout_2026-11-18.md`, `brief_stance_2026-11-18.md`), the v2.2.2
  in-client matrix and the scope lock.
- Baseline measured on the clean tree `dd29b7a` before the lanes' test edits appeared:
  `bash tests/run.sh` 59 steps / 0 failed; `luacheck .` 5 warnings / 0 errors in 105 files;
  `wowlua_ls check .` 0 errors / 119 warnings / 48 files; single TOC;
  `SwedgeTimer.toc:6` + `main.lua:5` both `2.2.2`.
- Read end-to-end: `main.lua`, `bars.lua`, `power_bar.lua`, `hunter_ui.lua`, `weave_range.lua`;
  targeted end-to-end passes over `compat.lua` (secret surface, aura/power/distance wrappers),
  `aura_icons.lua` (anchor/secret contract), `hud.lua` (restricted paths), `diag.lua`
  (receipts + secret renderers), `option_tables.lua` (power/weave/hunter census),
  `config_presets.lua` defaults, `classes/hunter.lua` (per-frame + secret identity paths),
  `guard.lua`.
- Verified every client claim against `origin/forever` via `git show` (UnitPower/UnitPowerMax/
  UnitPowerType, UnitAura/UnitAuraRaw, UnitDistanceSquared/UnitPosition, SetMinMaxValues/
  SetValue/SetText/SetAlphaFromBoolean/SetCooldownFromDurationObject, SecretPredicates).
- Ran the LSP diagnostics tool on `power_bar.lua` (hints only, 0 errors/warnings).
- Wrote `bench/audit_2026-11-18.md` (new file; no bench file overwritten) with: scope/method/
  tree state, ranked findings (0 BLOCKER, 3 HIGH, 5 MEDIUM, 8 LOW), operator-ask sections,
  secret-sink classification table, performance driver table, release/state checklist,
  U1/U2/P2/U3/D3/D4/D5 reconciliation, and a 13-row UNVERIFIED table naming the exact
  in-client probe that closes each row.

## current state

- Deliverable complete: `bench/audit_2026-11-18.md`.
- Top findings: H1 hunter melee stack applied only from a visible bar tick (pop-then-jump;
  lane L1 in flight); H2 power bar cannot show out of combat because its anchor must be a
  visible melee bar frame (H2; lane L2); H3 hunter aspect icon hidden by `ranged_ui_allowed`/
  `hide_all` and its `api.UnitAuraRaw` consumer drops the 11th `restricted` return (lane L4 +
  lane S). MEDIUM: open P2 (`compat.GetSpellInfo` unhardened), U1/U2 still in-client-only,
  unthrottled hunter range helper/cast bar, ~600 default aura-scan reads/s with no legal
  early exit.
- No secret-value throw path found in `power_bar.lua`, `hunter_ui.lua`, `aura_icons.lua`,
  `hud.lua`, `compat.lua`; power-bar restricted raw pass-through is intact and sanctioned.
- In-flight state observed at 03:38-03:41: `stance_icon.lua` + `tests/stance_icon_state.lua`
  untracked, `tests/hunter_state.lua` / `tests/main_init_state.lua` /
  `tests/power_bar_state.lua` modified; all product files still at `dd29b7a` bytes when this
  audit finished. No lane edit is reported as a defect.
- No product/test/TOC/config/options/docs/`Libs/` edits by this desk. No git writes.

## next step

- Lead: reconcile H1-H3 against the lanes' landed diffs; the three operator asks are the
  in-flight lanes' charter, so the audit is the baseline evidence they must satisfy.
- Lead/operator: close U-1..U-13 from the report's UNVERIFIED table in one restricted
  Forever moment plus the matrix rows; P2/V-9 and U1/V-4-V-5 are the only code-adjacent
  unknowns left.
- Operator: decide U3 ("range bar GCD" wording) before treating D1 as fully closed.
- Release: once the wave lands, append CHANGELOG/README for the 2026-11-18 entry, add
  `stance_icon.lua` to AGENTS.md's module map, and re-run the full gate + toc_check.
