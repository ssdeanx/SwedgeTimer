# layout-2026-11-18 — desk journal

## worked on

- 2026-11-18 03:29–04:00 ET. Writer lane L of the 2026-11-18 wave (task-1); read the trail
  first: `AGENTS.md`, `CAIRN.md`, `desks/journal.md` (2026-11-18 entry), `bench/lessons.md`,
  `bench/briefs/brief_layout_2026-11-18.md`, then the audit report's `bench/audit_2026-11-18.md`
  §H1/H2/H3 + LOW L3, and the Lead's three integration messages.
- Verified the four root causes on the untouched tree before editing: the stack applied only
  from a visible tick (`classes/hunter.lua:1405` → `hunter_ui.on_bar_update`), the power bar
  anchored to a *visible* `bar_frame`, no hunter distance rule in `handle_bar_visibility`,
  and the aspect icon killed by `ranged_ui_allowed` → `hide_all` with a 10-value
  `UnitAuraRaw` read that ignored the 11th `restricted` flag.
- Red-first pins written and proven failing before the fix: `hunter_state` 22/2177,
  `power_bar_state` (every L2 pin), `main_init_state` 11/1166. Then implemented L1–L4 + the
  Lead's follow-ups (stance-init seam, `range` diag token, ldb feed, post_init routing).
- Mutation proofs on an isolated one-shot `/tmp` copy (16 mutants, one at a time, tree
  restored from pristine after each, copy deleted at the end): **16/16 killed** — M8's
  first form was a Lua 5.1 `return`-not-last-statement syntax error, re-cut as
  `if true then return nil end` and then killed 4 named pins.
- Final gate on the merged tree (stance lane landed during the run): `bash tests/run.sh`
  **60 steps / 0 failed** (includes `luac5.1 -p` root+classes, wiring_check, toc_check, and
  `luacheck .` = 5 warnings / 0 errors in 107 files — the same 5 baseline warnings; the 2
  extra files are the stance lane's, both clean); `wowlua_ls check .` **0 errors / 119
  warnings** = exact baseline. Per-suite: hunter 2197, power_bar 230, main_init 1182,
  bars 1272, diag 395, real_wire 1016/0, range_source 161.
- Wrote `bench/layout_fix_2026-11-18.md` (new file; no bench file overwritten).

## current state

- Task-1 complete. All four operator asks are implemented and contract-pinned offline:
  melee stack settled at build / on the idle anchor tick / pre-Show; power bar on the
  never-hidden anchor frame (in and out of combat); hunter melee-hides-at-ranged and
  ranged-hides-in-melee (armed Auto Shot included); aspect icon live out of combat with the
  secret-safe 11-value aura read (is_secret first, restricted rows keep-scanning, true
  end-of-list stops the scan).
- Cross-lane: the stance lane landed `stance_icon.lua` + TOC/options/run.sh/toc_check while
  this lane ran; my `main.lua` seam (`init_stance_icon` + one world-entry retry) is wired and
  harmless with the module absent. `wiring_check` needed the generic
  `class_module.<hook>(` dispatch shape for my two new class hooks; now passes.
- Filed for the stance lane in the report: the exact power-bar option description text
  (they own `option_tables.lua`).
- UNVERIFIED and left honestly open: in-client behaviour of all four fixes (frames only),
  the real secret-raising contract on a restricted Forever aura moment, and the named
  residual that class per-frame hooks still need a visible bar tick (narrow both-hidden
  in-combat state; no idle driver built).

## next step

- Operator: in-client pass — combat-start position of the hunter MH bar (no pop-then-jump),
  power bar out of combat + after a drag, hunter hand switching across 5 yd with Auto Shot
  armed, aspect icon out of combat, and one restricted Forever moment for the aura read.
- Release side (not this lane): the power-bar option wording above needs to land in
  `option_tables.lua` (stance lane); `AGENTS.md`/CHANGELOG/README release notes that mention
  the new `range` hide token / power-bar contract belong to the release pass. No version
  bump, no git (operator owns both).
