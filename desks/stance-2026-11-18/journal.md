# stance-2026-11-18 — desk journal

## worked on

- 2026-11-18 03:29-04:10 ET. Lane S (stance desk) of the 2026-11-18 wave. Task-2 claimed
  from the shared board; brief `bench/briefs/brief_stance_2026-11-18.md` followed exactly.
- Read the trail first: `AGENTS.md`, `CAIRN.md`, `desks/journal.md` (the 2026-11-18 wave
  entry at the end), `bench/lessons.md`, `bench/aura_row_reference_2026-11-08.md` §4.8
  (the stance-id provenance), then the brief. Confirmed write scope with the lane table
  (L owns `main.lua`/`bars.lua`/`power_bar.lua`/`hunter_ui.lua`/`classes/*` and their
  suites; this desk never touched them).
- Built `stance_icon.lua` (new, 723 lines): the reference's single left-side stance slot
  for WARRIOR/PALADIN/SHAMAN/DRUID/ROGUE (HUNTER excluded — its renderer is
  `hunter_ui.update_aspect_icon`), the nil | false | string state contract, the
  eleven-value `api.UnitAuraRaw` secret-safe walk (`is_secret` before any value test /
  table key / format; end-of-list only when the ten values are nil AND `restricted` is
  false), lazy `GetSpellInfo` name/texture resolve with a one-per-update retry, the
  20x20 UIParent icon anchored `RIGHT`→primary-hand-anchor `LEFT` (-2 px) so it is
  visible in and out of combat, the profile strata/level pass out of combat only, a
  separate never-hidden driver (events + 0.15 s throttle + 1.0 s failsafe under
  `st.guard.run`), and an in-combat-refusing idempotent `S.init`.
- Built `tests/stance_icon_state.lua` (new, 1071 lines, **277 checks**): the exact
  reference id set per class and the multi-rank collapse, the three-value contract, the
  eleven-value unpack (10-value reader vs 11-value reader), secret name/id handling plus
  a protected stance map whose `__index` raises when a secret is used as a table key, the
  restricted-row rules (a restricted row above the stance never truncates; all-restricted
  answers nil), the cold-cache retry (one id per update, no placeholder paint), init
  (icon + never-hidden driver), placement (no anchor → hidden, no guessed corner; anchor
  appears → placed and shown; re-point only on identity change), paint/hide/toggle
  (explicit false skips the scan, nil reads ON), driver throttle/failsafe/event gating
  including the hidden-icon failsafe pin, the shared guard counter/quarantine, in-combat
  refusal + retry, and the TOC/harness/config/options wiring pins.
- Wired: `config_presets.lua` (`stance_icon_enabled = true` in `ST.class_defaults`),
  `option_tables.lua` (toggle at order 1.17, exact copy, HUNTER-hidden, guarded setter;
  `class_activation` 1.17→1.18 to keep the panel's orders unique; `power_bar_enabled` desc
  replaced with the Lead's exact final wording), `SwedgeTimer.toc` (after `power_bar.lua`),
  `tests/run.sh` (one line), `tests/toc_check.lua` (`REQUIRED_MODULES`). Version stays
  **2.2.2**; no CHANGELOG/README/Libs/docs edits.
- Lead review found two real defects; both fixed and pinned:
  1. the driver was the icon frame itself, and the client does not run `OnUpdate` on a
     hidden frame — so the 1.0 s failsafe died exactly when the icon hid (TBC's
     `UNIT_AURA` is unreliable). Now a separate always-shown driver frame owns the events
     and the failsafe; new pin: icon hidden → failsafe still scans → a match shows the
     icon with no event. Mutation M7 kills it.
  2. the no-anchor fallback put the icon on `UIParent`'s middle-right — the wrong side.
     Now no anchor → icon hidden, no point set; the anchor appearing re-places it
     `RIGHT`→`LEFT`, -2 px, and shows. Mutation M8 kills it.
- Verification: red-first proof (module absent / TOC line removed / run.sh line removed —
  all exit 1 with named FAILs; plus the first pre-wiring run: 247 checks, 5 wiring fails);
  mutation proofs on an isolated `/tmp/opencode` copy (M1-M4 the brief's four + M5-M8 for
  the wiring pins and the review fixes, each a named FAIL + exit 1, restored green after
  every mutant); final `bash tests/run.sh` **60 steps, 0 failed** (luacheck 5 warnings /
  0 errors in 107 files — my two files 0/0); `wowlua_ls check .` **0 errors**, 119 project
  warnings none in my files; per-suite targeted runs all green (`stance_icon_state` 277,
  `toc_check` 364, `options_load_state` 3889, `appearance_defaults_state` 183,
  `wiring_check` 916 + 1 accepted, `secret_guard_state` 524, `main_init_state` 1182,
  `power_bar_state` 230, `bars_state` 1272, `hunter_state` 2197).
- Report: `bench/stance_icon_2026-11-18.md` (design, two-line state contract, id
  provenance table, per-file changes, the exact `ST:init_stance_icon()` seam, red/green
  counts, mutation table, residual/UNVERIFIED register).

## current state

- **Lane done.** Module + suite + config/options/TOC/harness wiring landed; version
  2.2.2; full gate green; 8/8 mutants killed.
- `main.lua` seam is the layout lane's; the tree already carries it
  (`main.lua:1159-1173`, post_init call at `:1247`, once-per-session
  `PLAYER_ENTERING_WORLD` retry at `:1957-1959`) and `main_init_state.lua` passes 1182
  checks. This desk made no `main.lua` edit (per the brief / one writer per file).
- Scope honoured: no edits to `main.lua`, `bars.lua`, `power_bar.lua`, `hunter_ui.lua`,
  `classes/*.lua`, the four layout-owned suites, `options_load_state.lua`,
  `appearance_defaults_state.lua`, `CHANGELOG.md`, `README.md`, `Libs/`, `docs/`.
- Residuals/UNVERIFIED are itemised in the report §8: the client proof is the operator's
  (icon pixels/placement in and out of combat, the Forever restricted-aura path, TBC
  stance-gained-without-event recovery, and **druid forms**: matched by aura id, client
  appearance UNVERIFIED, `GetShapeshiftFormInfo` fallback deliberately not implemented);
  plus the mixed-restricted `false` rule, the 40-row cap, the inert toggle on non-carrier
  class panels, the 1 s driver cost and the deferred-creation corner.
- Audit cross-reference: the hunter aspect icon's out-of-combat hide / 11th `restricted`
  value is H3 of the **layout** lane (`hunter_ui.lua` is outside this brief), not this
  module; this module creates no hunter frame and has no hunter list.

## next step

- Lead/orchestrator: review `bench/stance_icon_2026-11-18.md` and reconcile the lane into
  the wave; the only cross-lane dependency (the `ST:init_stance_icon()` seam) is already
  integrated and green.
- Operator (in-client): with the icon visible beside the MH bar in and out of combat, drag
  a bar and confirm the icon follows; on Forever confirm a restricted aura state does not
  break the icon; on a druid confirm the form aura appears in the player's helpful auras
  (that answer settles whether the `GetShapeshiftFormInfo` fallback is ever needed).
- Optional follow-ups (not this lane): hide the stance toggle on the unsupported class
  panels; a `/st diag` stance line; append the wave to CHANGELOG/README at release (no
  version bump here).
