# Brief — verify desk (independent verification of the 2026-11-18 wave)

Dispatched 2026-11-18 by the Lead. You are NOT an implementer. Read-only on product
code: your only writes are `bench/verify_2026-11-18.md`, your desk journal and
signal. If you find a defect, report it to the Lead with `file:line` + evidence;
do not fix it yourself.

Read first: `AGENTS.md`, `CAIRN.md`, `desks/journal.md` (2026-11-18 wave entry),
`bench/lessons.md`, then `bench/briefs/brief_layout_2026-11-18.md`,
`bench/briefs/brief_stance_2026-11-18.md`, the two lane reports
(`bench/layout_fix_2026-11-18.md`, `bench/stance_icon_2026-11-18.md`), and
`bench/audit_2026-11-18.md` if present.

## What the wave claims to have changed

1. **Bar stability**: the hunter melee stack is applied at build time and before
   the first `Show()` (and on the always-running anchor tick), so the melee bars
   no longer appear at the stale LibWindow row and jump.
2. **Power bar**: visible in and out of combat, anchored to the never-hidden
   melee `anchor_frame` with a relative point; restricted pass-through intact.
3. **Hunter hand visibility**: melee hands hide when the attackable target is
   outside melee range; the ranged hand hides when it is inside melee range;
   unknown distance / no target / practice mode are no-ops.
4. **Hunter aspect icon**: visible out of combat (decoupled from the ranged show
   rule) and the aura read preserves the full ten-value + restricted shape with
   `api.is_secret` guards before any comparison/table key.
5. **Stance icon** (new): one left-side icon for WARRIOR/PALADIN/SHAMAN/DRUID/
   ROGUE, `nil | false | string` state, secret-safe eleven-value read, config
   default + option + TOC + suite; hunter excluded.

## Verification duties

### A. Re-derive, don't trust

Read the actual code paths end-to-end (main.lua show/visibility, bars.lua,
hunter_ui.lua stack/aspect, power_bar.lua, classes/hunter.lua, stance_icon.lua).
For each claim, name the exact call chain that now makes it true and the line
that used to make it false. Flag any claim that only exists in tests/sandboxes
and not in the production path.

### B. Gate

- `bash tests/run.sh` — record the exact step count (baseline 59 + the stance
  suite = 60 expected) and every PASS line; any failure is a blocker.
- `luacheck . --no-color` — record total; no new warning beyond the documented
  floor (5 warnings / 0 errors at baseline; the new stance module must add none).
- `luac5.1 -p` on every changed/new `.lua` file.
- `wowlua_ls check .` — 0 errors; record warnings/files.
- `git status --short` — only intended files; no `Libs/`, no `docs/swedge/`, no
  version bump (TOC and main.lua still 2.2.2), no stray `.muttmp`/scratch files.

### C. Independent mutation proofs

On an isolated copy (`/tmp`, exclude `Media/`, `.git`, `docs`, `bench`, `desks`),
mutate ONE thing at a time and require a named FAIL + non-zero exit, then restore:

- M-A: remove the hunter stack call from `ui.init`/`prepare_bar_show` → the
  "stacked before first Show" pin must fail.
- M-B: revert the power bar anchor to the visible `bar_frame` + visibility gate
  → the out-of-combat show pin must fail.
- M-C: make the hunter override always return nil → the 30 yd MH-hide and 3 yd
  ranged-hide pins must fail.
- M-D: restore the aspect-icon update behind `ranged_ui_allowed` → the
  out-of-combat aspect pin must fail.
- M-E: make `stance_icon.evaluate` return `false` for the unknown case, or index
  the id map before the secret guard → the shape/secret pins must fail.
- M-F: drop the `restricted` end-of-list rule in `stance_icon.lua` → the
  restricted-row-above pin must fail.

A mutant that still passes proves the pin is vacuous: report it as a defect.
Never mutate the real tree.

### D. Edge-case matrix (read + suite evidence)

For the hunter visibility rule: no target; friendly/non-attackable target;
distance nil (unknown); target at 4 yd / 6 yd / 30 yd / 40 yd; practice session
active; player dead; ranged weapon unequipped (ranged hand disabled). For the
power bar: class row missing; hand disabled; both bars hidden; restricted combat
read; option off; profile switch. For the stance icon: no reader; reader throws;
all rows restricted; one restricted row above a match; multi-rank id; localized
name only; class not supported; hunter. For the aspect icon: no target out of
combat; option off; restricted row above the match; secret name. State which are
covered by a pin, which by code inspection, which are UNVERIFIED offline.

### E. Secret/taint review

Grep every changed file for new direct `UnitAura`/`UnitPosition`/`UnitPower`
reads, `string.format(` on aura fields, table indexing by aura names/ids, and
`if <aura field> then` before an `api.is_secret` guard. Confirm:
- `api.UnitAuraRaw` is used with all 11 returns and the restricted flag.
- A secret is never used as a table key, compared, formatted or concatenated.
- The power bar's restricted path still hands raw values to the sanctioned sinks
  with no arithmetic/latch.
- No protected call and no frame strata/parent change in combat were introduced.

### F. Performance sanity

List every new per-frame/periodic driver added by the wave and its cadence. The
stance icon should be event-driven with at most a ~1 s failsafe; the hunter
stack on the anchor tick must be cheap and early-exit when the stack is off. Flag
any new per-frame aura scan or geometry churn.

## Report

`bench/verify_2026-11-18.md`: PASS/FAIL per duty with evidence (command, count,
file:line), the independent mutation table, the edge-case matrix, residuals and
UNVERIFIED items, and an explicit statement of what only the operator's
in-client session can close. Write `desks/verify-2026-11-18/journal.md` and a
done signal. Message the Lead with: verdict (PASS / PASS WITH FINDINGS / FAIL),
top findings, gate counts, and the report path.

## Rules

Read-only on product code. No git writes. Never accept a pin that still passes
with its guard removed. Never call an unverified area "fine".

## Tooling update (Lead, 2026-11-18): use the LSP tools first

Use `lsp_diagnostics` on every changed/new file as the fast static check, and
`lsp_symbols` for navigation. Run `wowlua_ls check .` once for the final recorded
gate, not repeatedly. LSP diagnostics are a signal, never a substitute for the
suite/mutation evidence.
