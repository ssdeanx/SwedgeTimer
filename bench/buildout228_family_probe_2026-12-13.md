# Buildout 2.2.8 — C_SwingTimer family-probe hardening — 2026-12-13

Landed per verdict `bench/audit228_retail_swing_2026-12-13.md` §4 (CONFIRMED-ABSENT
on shipped Retail; hardening is future-facing). Owned files only: `compat.lua`,
`swing_source.lua`, `main.lua`, `option_tables.lua`, `tests/smoke.lua`. No git ops.

## Change 1 — compat.lua (family probe corroboration)

Locals verified in scope at the site before editing: `project_id` is the
`do`-block local at compat.lua:52, `interface_number` the outer local at :44
(assigned :75); `major` (:79) and `camelot_id` (:104) are branch-scoped and
unavailable, exactly as audit §4 states.

Before (compat.lua:99-101):

```lua
	-- WoW Forever / Camelot probe: if C_SwingTimer is exposed or Camelot project matches,
	-- this client is FOREVER, never Retail, Era, or Unknown.
	if rawget(_G, "C_SwingTimer") ~= nil then
```

After (compat.lua:99-105, comment now cites `bench/audit228_retail_swing_2026-12-13.md` §4):

```lua
	if rawget(_G, "C_SwingTimer") ~= nil and (project_id == (WOW_PROJECT_CAMELOT or 18) or (interface_number ~= nil and interface_number >= 16000)) then
```

The `elseif` Camelot branch and the earlier genuine-Forever resolutions
(project 18 at :66-67, UNKNOWN-bucket interface >=16000 at :80-83) are
untouched. Genuine Forever (project 18 or interface 16001) corroborates, so
behaviour there is unchanged.

## Change 2 — companion OR-sites (family-only treatment)

All three sites already have compat-derived `st.family` in scope (compat.lua
loads before swing_source/main/option_tables in the single TOC; `st` is the
addon table from `...` at each file head), so the minimal family-only form is
correct at each — no local project/interface predicate needed.

- `swing_source.lua:72` → `:76`
  Before: `swing_source.available = (st.family == "FOREVER" or rawget(_G, "C_SwingTimer") ~= nil) and is_event_valid("PLAYER_SWING")`
  After: `swing_source.available = st.family == "FOREVER" and is_event_valid("PLAYER_SWING")`
  Why: `is_event_valid` already falls back to `st.family == "FOREVER"` when
  `C_EventUtils` is absent (:65-70), and the module's own §9 contract is that
  the family gate dominates the probe; dropping the bare-presence arm makes
  that unconditional. Genuine Forever is already `family == "FOREVER"`.
- `main.lua:3705` → `:3708` (`ST:apply_blizzard_swing_timer_visibility`)
  Before: `if not (st.family == "FOREVER" or rawget(_G, "C_SwingTimer") ~= nil) then return end`
  After: `if st.family ~= "FOREVER" then return end`
  Why: function is the Forever-only Blizzard-timer suppressor; the
  `ensure_swing_range_checks` tail at the end of the function is reached only
  past this gate, so non-FOREVER clients never arm it from namespace presence.
- `option_tables.lua:1188` → `:1191` (`hide_blizzard_swing_timer.hidden`)
  Before: `return not (st.family == "FOREVER" or rawget(_G, "C_SwingTimer") ~= nil)`
  After: `return st.family ~= "FOREVER"`
  Why: the toggle is Forever-only UI; the hidden predicate must surface it on
  a non-FOREVER family only if compat already classified the client FOREVER
  (corroborated), never on bare namespace presence.

None of the three sites was already family-gated; all three changed.

## Change 3 — smoke pin (tests/smoke.lua, new block after the project-18 Forever case)

Uses the existing `build_profile` harness mechanics only (project/interface
opts + `globals = { C_SwingTimer = {} }`, mirrored into `_G` by the harness so
compat's `rawget(_G, ...)` resolves it — same pattern as neighbouring cases):

- Retail-shaped: `project = 1` (MAINLINE), `interface = 12000` (< 16000) +
  `C_SwingTimer` → `family == "RETAIL"`, `is_retail == true` (the leak pin).
- Forever-shaped: `project = 18`, `interface = 16001` + `C_SwingTimer` →
  `family == "FOREVER"` (unchanged behaviour).
- Interface-only Forever: `project = nil`, `interface = 16001` +
  `C_SwingTimer` → `family == "FOREVER"` (unchanged behaviour).

Six new checks (smoke.lua:333-345 region), suite total 244 → 250.

## Proof

Focused suites (repo root):

- `lua5.1 tests/smoke.lua` → exit 0, `250 checks, 0 failures` (all six new
  `*_c_swingtimer` checks ok; existing Forever-profile cases pass unchanged).
- `lua5.1 tests/toc_check.lua` → exit 0, `374 checks, 0 failures`.
- `lua5.1 tests/swing_gate_state.lua` → exit 0, `51 checks, 0 failures`.
- `luacheck compat.lua swing_source.lua main.lua option_tables.lua tests/smoke.lua`
  → exit 0, `0 warnings / 0 errors in 5 files`.
- `tests/wiring_check.lua`: SKIPPED — grep for `apply_blizzard|C_SwingTimer|FOREVER`
  in that suite returns no matches, so it does not pin any touched site.

Mutation proof (isolated copy, revert of Change 1 only):

```sh
tar --exclude=.git --exclude=docs --exclude=ledger -cf - . | tar -xf - -C /tmp/opencode/mut228
# in /tmp/opencode/mut228/compat.lua: replace the corroborated condition with
#   if rawget(_G, "C_SwingTimer") ~= nil then
cd /tmp/opencode/mut228 && lua5.1 tests/smoke.lua
# mutated exit=1
#   FAIL retail+c_swingtimer: bare presence does not flip RETAIL to FOREVER (got FOREVER, want RETAIL)
#   FAIL retail+c_swingtimer: is_retail stays true (got false, want true)
#   250 checks, 2 failures
cp /tmp/opencode/compat_pristine.lua /tmp/opencode/mut228/compat.lua
lua5.1 tests/smoke.lua   # pristine exit=0, 250 checks, 0 failures
```

The mutation flips the Retail-shaped profile to FOREVER exactly as predicted;
restoring the corroborated condition returns the copy to green. Forever cases
pass under both shapes.

## Residual flag (for the orchestrator, not changed in this lane)

The §4 predicate's `interface_number >= 16000` clause is also satisfied by
real Retail TOC numbers (>= 100000, e.g. 120100 in `SwedgeTimer.toc`), so the
pinned protection covers the MAINLINE + interface < 16000 shape specified for
the smoke pin. If immunity for >= 100000 Retail interfaces is also wanted, the
clause would need tightening to the 1.60.x bucket
(`>= 16000 and < 20000`, mirroring the `major == 1` fallback at compat.lua:80)
— left to a follow-up lane since this lane's spec gave the exact §4 shape.

---

## FOLLOW-UP (2026-12-13, same lane) — 1.60.x bucket tightening

Orchestrator-verified flaw in the landed §4 shape: `interface_number >= 16000`
also matches real Retail interfaces (12.1.7 → 120107), and the original smoke
Retail profile used iface 12000, which no real Retail client ships — the pin
passed while the guarded hypothetical (future Retail exposes `C_SwingTimer`)
would still have flipped FOREVER. Forever 1.60.x is the 16001 bucket only.
Files touched in this follow-up: `compat.lua`, `tests/smoke.lua` only (the
Change-2 companion sites were already family-gated; unchanged).

### Fix 1 — compat.lua corroboration clause

Before (compat.lua:105):

```lua
	if rawget(_G, "C_SwingTimer") ~= nil and (project_id == (WOW_PROJECT_CAMELOT or 18) or (interface_number ~= nil and interface_number >= 16000)) then
```

After (compat.lua:108; comment updated to state the 1.60.x bucket rationale
and that Retail interfaces >= 100000 are excluded):

```lua
	if rawget(_G, "C_SwingTimer") ~= nil and (project_id == (WOW_PROJECT_CAMELOT or 18) or (interface_number ~= nil and interface_number >= 16000 and interface_number < 20000)) then
```

The `16000 <= n < 20000` bound mirrors the existing `major == 1` fallback
bucket at compat.lua:80-83. Genuine Forever (project 18 or interface 16001)
still corroborates; behaviour there unchanged.

### Fix 2 — smoke Retail profile uses realistic interface 120107

`build_profile` feeds `interface` straight into the profile's `GetBuildInfo`
toc return and compat records it as `interface_number` verbatim; family
identity still comes from the MAINLINE project branch (project = 1), so no
major-digit bucketing interferes. The Retail case now uses
`interface = 120107` (plus an explicit
`eq(retail.interface_number, 120107, ...)` check proving the value reaches
compat), expected still RETAIL. Forever cases (project 18 / interface-only
16001) unchanged. Suite total 250 → 251 checks.

### Runs (repo root)

- `lua5.1 tests/smoke.lua` → exit 0, `251 checks, 0 failures` (all seven
  `*_c_swingtimer` checks ok, incl. the new interface-reaches-compat check).
- `lua5.1 tests/toc_check.lua` → exit 0, `374 checks, 0 failures`.
- `lua5.1 tests/swing_gate_state.lua` → exit 0, `51 checks, 0 failures`.
- `luacheck compat.lua tests/smoke.lua` → exit 0, `0 warnings / 0 errors in 2 files`.

### Mutation proof (/tmp/opencode/mut228b copy)

```sh
tar --exclude=.git --exclude=docs --exclude=ledger -cf - . | tar -xf - -C /tmp/opencode/mut228b
# in /tmp/opencode/mut228b/compat.lua: remove " and interface_number < 20000"
# (revert to bare >= 16000)
cd /tmp/opencode/mut228b && lua5.1 tests/smoke.lua
# mutated exit=1
#   FAIL retail+c_swingtimer: bare presence does not flip RETAIL to FOREVER (got FOREVER, want RETAIL)
#   FAIL retail+c_swingtimer: is_retail stays true (got false, want true)
#   251 checks, 2 failures
cp /tmp/opencode/compat_pristine2.lua /tmp/opencode/mut228b/compat.lua
lua5.1 tests/smoke.lua   # pristine exit=0, 251 checks, 0 failures
```

The bare-`>=16000` mutation flips the realistic-Retail (120107) profile to
FOREVER, proving the upper bound is load-bearing; Forever cases pass under
both shapes. The residual flag above is now closed by this follow-up.
