# v2.2.2 Offline Verification + In-Client Validation Matrix

**Date:** 2026-11-16 · **Author:** forever-runtime-auditor-2 (T12/t23) · **Status:** VERIFICATION COMPLETE; all in-client rows **UNCONFIRMED** (offline tests are not in-client proof).
**Tree:** current shared workspace (all v2.2.2 lanes merged), version `2.2.2` in `SwedgeTimer.toc:6` + `main.lua:5`.

## 1. Offline gate (measured this task)

- `bash tests/run.sh` → **59 steps, 0 failed** (incl. `toc_check`).
- `luacheck . --no-color` → **5 warnings / 0 errors in 105 files** (baseline unchanged).
- `wowlua_ls check .` → **0 errors**.
- No product-code edits were made in this verification task.

## 2. Reconciliation of t1 findings and all implementation lanes (current bytes)

| t1 finding | v2.2.2 disposition | Current-byte evidence |
|---|---|---|
| **D1** (HIGH) ranged swing-bar GCD underlay never paints on Forever restriction | **FIXED** (t22, operator option b) | `bars.lua:166` ranged-only `gcd_cooldown` frame; `:1373` `st.family=="FOREVER" and self.gcd.gcd_object~=nil` branch; `:1633-1655` `set_gcd_object_underlay` passes the handle untouched to `pcall(SetCooldownFromDurationObject, cd, object, true)` with a compat `is_secret` probe; numeric `expires` path preserved. Rogue HUD consumer added in t36 (`classes/rogue.lua:1504-1522`, reviewed PASS t37/t44). |
| **D2** protected sink from tainted code | **MITIGATED, in-client UNCONFIRMED** | pcall contains Lua errors but is not taint proof; U1 below. |
| **D3** `is_ready` ready-on-unknown | **FIXED** (t14) | `forever_guide.lua:14-57` canaccessvalue guard + restricted-flag capture, pinned in `forever_secret_compat_state.lua`. |
| **D4** bare cross-client calls | **Reviewed, no Forever throw** (t1) | paladin.lua/rogue.lua direct calls are latent/classic-gated. |
| **D5** vendored swing-lib residuals | **Accepted upstream-owned** | Forever uses `swing_source.lua`; no Libs edits. |
| Hunter bottom bar removal (operator) | **FIXED** (t22, wiring layer) | `main.lua:1071` flag, `:1077-1089` one-shot rawget/rawset migration, `:1100` HUNTER init gate, `:1180` post_init call, `:3542-3543` diag receipt; `option_tables.lua:519-520` hidden toggle; `config_presets.lua:608` doc. `hunter_ui.lua`/`weave_range.lua` byte-unchanged. |
| diag renderer secret safety (t14) | **FIXED** | `diag.lua:191-247` is_secret_value guards; `diag_state.lua` 392 checks. |
| Class lanes (t15-t20/t34-t39/t44), HUD perf (t21), version (t40/t42) | **All merged, re-reviews PASS** | class suites green in the 59/0 gate; version 2.2.2 at both sites. |

## 3. Cross-lane verification: unguarded `api.GetSpellInfo` (captain's t23 item)

**Verdict: (b) FILE A FOLLOW-UP DEFECT — cannot be confirmed safe from offline/client-source evidence alone.** No class-lane code was edited (owned by t15/t16/t19/t20 and already in cross-review).

- **Contract evidence:** `origin/forever:...SpellDocumentation.lua:416` — `C_Spell.GetSpellInfo` has `SecretArguments = AllowedWhenTainted`, `MayReturnNothing = true`, returns a `SpellInfo` table; doc for the deprecation shim (`11_0_0_SpellBookAPITransitionGuide.lua`) maps legacy `GetSpellInfo` to the new table shape. `compat.lua:191-207` is a **raw passthrough**: on classic-line it is the global `GetSpellInfo`; on mainline-code it wraps `C_Spell.GetSpellInfo` with a nil check but **no pcall and no `is_secret` probe** on `info.name`/`info.spellID`.
- **Reachability:** the sites below are in class-module HUD providers / lazy name resolvers / aura scans that run on the class's own clients; the Forever rotation itself uses `forever_guide.lua` (which does not call these helpers). So most are **classic-line reachable** (Era/TBC/Wrath) where `GetSpellInfo` is the classic global and does not throw for a known spell — **low risk**. The residual risk is a **cold/restricted spell book on any family** (the operator's Kill-Shot shim-throw precedent that drove the warrior t19 fix) and the **Forever** mainline-code table shape if any of these HUD/scan paths run there.
- **Enumerated unguarded sites** (verbatim `local … = api.GetSpellInfo(...)` or `type(api.GetSpellInfo(...))` with no pcall/secret guard):
  - `classes/druid.lua:628, 1211, 1235, 2285, 2341, 2803, 2813, 2835, 2852, 2962, 2974, 2986, 3247, 3250, 3254, 4864, 4873`
  - `classes/paladin.lua:179, 345, 974, 1560, 2656, 2852, 2868, 3656, 3665, 4240, 4715, 4742`
  - `classes/hunter.lua:34, 56, 129, 165, 617, 630, 949, 1506, 2119, 3376, 3477, 3520, 3588, 3890, 4082`
  - Warrior already fixed the same class (`classes/warrior.lua:192-209 resolve_spell_name` pcall, `:4330-4338` Victory Rush).
- **Prioritized follow-up defect (P2, non-blocking for v2.2.2 publish):** harden `compat.api.GetSpellInfo` itself — pcall-wrap the client call and degrade to `nil` (never a table-of-secrets or a throw), so every consumer inherits safety with one writer. Alternatively, apply the warrior `resolve_spell_name` pcall pattern per class site. **Do not** gate on `type(name)=="string"` as a secrecy test (a secret string reports `"string"`). Proposed gate: `local ok, a,b,c,d,e,f,g = pcall(api.GetSpellInfo, id); if not ok then return nil end`. In-client confirmation needed: force a cold/restricted book on Forever and Era and check no `ADDON_ACTION_FORBIDDEN`/throw escapes a guide/HUD tick (matrix row V-9).

## 4. In-client validation matrix

Legend: **UNCONFIRMED** = no in-client evidence recorded; offline green does not change it. Commands are `/run` (client console). `/st diag` prints the verbose report; `/st diag runtime` the runtime line (see `main.lua:print_runtime_diag`, `diag.lua`).

### Forever / Camelot 16001 (PRIMARY — `WOW_PROJECT_CAMELOT=18`, family FOREVER)

| ID | Test | Setup / action | Expected observable | Status |
|---|---|---|---|---|
| V-1 | Login + client identity | Fresh load | `/st diag` line 1: `family=FOREVER iface=16001 version=2.2.2 engine=forever-source`; no startup Lua error; one-time notices only (deadline/LRC if applicable). | UNCONFIRMED |
| V-2 | Hunter bottom bar removed | Play HUNTER (ranged weapon) at range | No standalone horizontal distance bar anywhere; only the left-side 4-state range helper strip changes colour (melee/sweet-spot/ranged/out). `/st diag` runtime line contains `weave_hunter=retired(left-helper-only,v2.2.2)`; the module `weave=off:...` token is fine. | UNCONFIRMED |
| V-3 | Hunter saved-settings migration | Hunter profile with old `weave_range_enabled=true`, reload once | Option "Ranged distance bar" is hidden; after one reload the key is OFF and stays off across a second reload (one-shot flag `weave_hunter_retired_v222`); no non-hunter profile gains the flag. | UNCONFIRMED |
| V-4 | Ranged GCD underlay restored (restriction) | `/run SetCVar("addonCombatRestrictionsForced","1")`; auto-shot a target | Ranged swing bar shows a GCD swipe driven by the native duration object; out of restriction the legacy numeric underlay still shows. Confirm no `ADDON_ACTION_FORBIDDEN`/`ADDON_ACTION_BLOCKED` naming `set_cooldown_from_duration_object`; check the instance action counter (pcall success is not proof). | UNCONFIRMED |
| V-5 | GCD surface retirement | Let a GCD end / leave combat | Cooldown swipe clears (clearIfZero=true); no stale swipe remains after `GCD_OVER`. | UNCONFIRMED |
| V-6 | Rogue HUD GCD borrow | HUNTER/ROGUE in restriction, HUD icons up | Rogue HUD GCD swipe appears from the plain handle with `on_gcd` flag; no numeric derived from the object; `/st diag secrets` line renders. | UNCONFIRMED |
| V-7 | Secret-shape HUD/guide | Enter restricted combat with guide + HUD up | No `string.format`/comparison throw on a secret; power bar passes raw value to SetText/SetValue; HUD grey/unknown face where native sink unavailable; `/st diag` still prints all lines (secret-safe renderers show `?`, never throw). | UNCONFIRMED |
| V-8 | Aura rows + aspect when bars hidden (HEAD fix) | Idle/out of combat, all bars hidden; then forced restriction | Buff/debuff rows stay shown anchored to the stable fallback; hunter aspect icon still resolves (UnitAuraRaw identity path). | UNCONFIRMED |
| V-9 | Cold/restricted spell book (cross-lane item §3) | `/run SetCVar("addonCombatRestrictionsForced","1")` with guide/HUD up on a fresh char | No throw from `api.GetSpellInfo` reaching a guide/HUD tick; if a throw is reproduced, the §3 follow-up is confirmed. | UNCONFIRMED |
| V-10 | Restriction CVars cleanup | After tests | `/run SetCVar("addonCombatRestrictionsForced","0")` (and encounter/map/PvP/challenge/chat forced CVars if set) — they do not persist across restart. | UNCONFIRMED |

### Era / Classic (1.15.x, family ERA) — regression

| ID | Test | Expected | Status |
|---|---|---|---|
| E-1 | Login, swing bars | `/st diag` `family=ERA`, `engine=vendored-lib(lib)`; MH/OH/ranged sweep animates, stop/reset clean. | UNCONFIRMED |
| E-2 | Hunter bottom bar still available (opt-in) | Toggle "Ranged distance bar" shows/hides it; left helper unaffected; no hunter-retirement receipt (that is FOREVER-only). | UNCONFIRMED |
| E-3 | Numeric GCD underlay | Legacy numeric `expires` path paints the underlay; no Cooldown-object path. | UNCONFIRMED |
| E-4 | Guide/HUD no secret errors | No `api.GetSpellInfo` throw in cold book on Era (§3 risk is classic-line too, low). | UNCONFIRMED |

### TBC Anniversary (20506, family TBC) — regression

| ID | Test | Expected | Status |
|---|---|---|---|
| T-1 | Login, name-first spell query | `/st diag` `family=TBC`, `engine=vendored-lib(lib)`; guide name resolution works (name first, id fallback); no nil-query throw. | UNCONFIRMED |
| T-2 | Hunter bars + distance | MH/OH/ranged sweep; opt-in distance bar works if enabled; left helper colours correct. | UNCONFIRMED |
| T-3 | Numeric GCD + no Forever branches | Numeric underlay paints; no `weave_hunter=retired`, no object GCD path; `/st diag` wire receipts increment. | UNCONFIRMED |

### Wrath / Titanforge (38002, family WRATH) — regression

| ID | Test | Expected | Status |
|---|---|---|---|
| W-1 | Login, bars | `/st diag` `family=WRATH`, `engine=vendored-lib(lib)`; all three hands sweep/stop; Titanforge behaviour preserved. | UNCONFIRMED |
| W-2 | Paladin twist + guide | Seal twisting window band + success text; next-action guide; no regression from t16. | UNCONFIRMED |
| W-3 | Distance bar + GCD | Opt-in distance bar and numeric GCD underlay behave as before; no Forever-only code runs. | UNCONFIRMED |

## 5. `/st diag` evidence checklist — "bars stacked but not running" open item

Capture a full verbose `/st diag` during a session where bars are stacked but appear frozen, and verify every field:

1. **Line 1 — config:** `family`, `iface`, `version=2.2.2`, `engine` (must be the expected family engine), `lrc`/`lcd`/`ldb`, `guides=…` per class.
2. **flags line:** `stl_ready llm_ready lrc_ready lrc_unavailable deadline init` plus **`wire=mh:s/u/p,oh:s/u/p,r:s/u/p`** — a hand with `0/0/0` means no START/UPDATE/STOP receipts (engine selected but silent vs delivering-but-not-painting).
3. **modules line:** `practice/hud/rotation/design providers=N/M`.
4. **ticks line:** `on=yes/no mainhand=<ticks> offhand=<ticks> ranged=<ticks> cpu=<s>` — `tick=<n>` on each bar line must be incrementing; `on=no` or flat counts isolate a stopped driver.
5. **secrets line:** `api=yes` on Forever with the six restriction predicates; `api=no` classic-line.
6. **Three bar lines (one per owned hand):** for each — `built=yes` (else no frames), `shown=yes/no`, `why=…` (unbuilt|class-off|off|no-weapon|spec|form|show-rule|idle|-) explains a hidden bar, `gate=open|closed|n/a` (activity), `active`, `win`/`left`, `src` (activity source), `alpha` (dim), **`tick=<n>`** (per-hand OnUpdate count), **`start/speed/ends_at/now/progress`** (a frozen `progress` with live `now` = stalled cycle), `full`, **`paused`**, **`dead`**, `vf_width`/`fill`, `pos=x,y`, **`anchor=…`** (live anchor vs saved pos — a stack/overlap shows a wrong anchor).
7. **power line:** `ready/anchor/anchor_shown/shown/width/height/type/token/value/fraction/why` — a missing/mis-anchored power bar can overlap the bar stack.
8. **quarantine line:** `total=<n> sites=…` — a throwing per-frame hook quarantined explains "stacked but not running".
9. **runtime line:** `swing_*` wire counters, `swing_last`, **`weave=`** token (`src=exact|swing|none`, `fail=`, `q=`) for non-hunters, and **`weave_hunter=retired(...)`** for hunters; swing-source `payload_rejects/…/valid_swings`.

A bar that is `built=yes shown=yes tick=incrementing progress=changing` is painting; `tick` flat or `quarantine>0` or `gate=closed` identifies the silent link. All of the above are **UNCONFIRMED** until the operator supplies a real `/st diag` capture.

## 6. Open items / handoffs

- **U1 (in-client, blocking an "in-client verified" claim):** sanctioned `SetCooldownFromDurationObject` sink permitted in restricted Forever combat (V-4/V-5); pcall is not proof.
- **U2:** `IsTargetWithinSwingRange` band answers for an enemy in/out of instance on live Forever (`weave` `src=`).
- **§3 follow-up defect (P2, non-blocking):** pcall-harden `compat.api.GetSpellInfo` (or per-class sites) against cold/restricted-book throws; V-9 closes it in-client.
- **Admin:** t36/t19 test-hunk changedPaths discrepancies (tests genuinely modified, undeclared) — captain reconcile at release; no code action needed here.
- All in-client rows in this matrix are **UNCONFIRMED** by design; no offline result is represented as in-client proof.
