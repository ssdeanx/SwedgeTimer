# RGX-Framework + LibRangeCheck-3.0 audit and integration plan — 2026-12-12

Captain-led pass. Three read-only scout lanes (RGX audit, LibRangeCheck-3.0 audit,
range/swing/GCD trace) + captain cross-checks against `origin/forever`
(1.60.1.71309, wow-ui-source). No files under `Libs/` edited (repo rule).

## Recent changes (tree state at audit start)

- HEAD `6890ccb` (LibAnimate XML). Working tree: uncommitted v2.2.7 wave
  (bars polish pass 2, hunter spark, GCD diag counters, warrior spark, dashboard),
  28 files, +1750/−192. Baseline re-verified fresh: `bash tests/run.sh`
  **64 steps / 0 failed**, luacheck **0 warnings / 0 errors (114 files)**.
- `Libs/RGX-Framework/` (v2.25.10, 11 MB, 115 files) and `Libs/LibRangeCheck-3.0/`
  untracked; `.wowluarc.json` already lists both as library roots (kept — LSP only).

## LibRangeCheck-3.0: DO NOT ADOPT (evidence)

1. **Load-time throw on Forever.** Registers `LEARNED_SPELL_IN_TAB` unconditionally
   ([LibRangeCheck-3.0.lua:1408]); Forever renamed it `LEARNED_SPELL_IN_SKILL_LINE`
   (11_0_0_SpellBookAPITransitionGuide.lua:150, origin/forever). The throw aborts
   `activate()` before scripts/ticker install — lib stays inert at pre-init state.
   Vendored 2.0 already documents exactly this failure mode and ships the
   `C_EventUtils.IsEventValid` guard 1.0.17 lacks.
2. **Protected-call surfaces.** `CheckInteractDistance` (blocked for addons on TBC
   Anniversary per vendored 2.0 header + operator log) and `C_Item.IsItemInRange`
   (blocked per vendored 2.0:437). A block is not a catchable Lua error; no wrapper
   in `compat.lua` can contain calls made inside the lib's own checkers.
3. **Zero secret guards** on three real Forever secret surfaces: `UnitGUID` concat
   (`:873`, nil/secret throws), `UnitIsUnit("pet",…)` in a condition (`:839`,
   `SecretWhenUnitComparisonRestricted`), `UnitClass("player")` as table index
   (`:1053`, `SecretWhenUnitIdentityRestricted`). Forever docs verified per API.
4. **Accuracy regression vs current stack.** Bands only, never exact yards (no
   `UnitDistanceSquared`/`UnitPosition` anywhere); melee = its 2 yd spell floor ≠
   our 5 yd auto-attack band; binary search collapses nil→"out of range"
   (`:810`) — false-outs where our stack answers tri-state unknown. Current Forever
   path (`compat.api.UnitDistance`: checked squared read → 2D `UnitPosition`
   fallback) is exact and already secret-guarded.
5. Forever flavor detection: all three locals (`isRetail/isEra/isCata`, `:51-53`)
   false on CAMELOT (18) → classic spell lists, no talent-refresh event.

**Disposition:** keep vendored neutered LibRangeCheck-2.0 (zero range calls on
modern clients; remaining roles are the init-deadline leg + `/st diag` token).
`Libs/LibRangeCheck-3.0/` stays on disk untracked/unloaded. A `/st diag` probe
token (`lrc3=`) reports `IsEventValid("LEARNED_SPELL_IN_TAB")` in-client so the
operator can close the one remaining question (does Forever throw on registration?)
from evidence instead of theory. Revisit adoption only if upstream ships the
event guard AND in-client Forever probes clear both protected calls — wrapper
design in the scout report would then apply, never a wholesale swap.

## RGX-Framework: BORROW PATTERNS, REJECT EMBED AND RequiredDep

RGX is well-engineered and secret-conscious (fail-closed `CanAccessValue`/
tri-state aura readiness in `core/compat.lua:220-277,612-633`, `modules/auras/`
predicate-first doctrine, CLEU correctly gated off mainline-code clients). But:

1. **Standalone-addon architecture.** Its own contract forbids embedding
   (`Libs/RGX-Framework/AGENTS.md:124-125`). Embedded under SwedgeTimer,
   `local addonName, RGX = ...` binds RGX onto Swedge's AceAddon table `ST`
   (collisions: `db`, `defaults`, version); `RGXFrameworkDB` SavedVariable is not
   declared in Swedge's TOC (settings evaporate); hardcoded
   `Interface\AddOns\RGX-Framework\…` font/panel paths 404.
2. **Interface gaps.** RGX TOCs cover 120107/16001/11509 (+ flavor TOCs to 50504);
   no 50500, no 120105 — breaks the single-universal-TOC contract as a RequiredDep.
3. **`SafeShow` trap.** RGX `Safe*` calls silently defer to `PLAYER_REGEN_ENABLED`
   under combat lockdown (`core/systems/runtime.lua:195-239`) — fatal semantics
   for bars that must show/hide mid-swing.
4. Whole-embed duplicates AceEvent/AceTimer/AceDB/AceConfig/LSM/LDB we already
   vendor (11 MB incl. 8.2 MB of fonts and housing/delves/pet-battle modules).

**Adopted from RGX (this pass):** identity-change re-announce discipline for the
GCD duration-object channel (mirrors RGX's fail-closed handle handling into
`LibGlobalCooldown`); Lato font assets (OFL 1.1, license travels) registered via
existing LSM — zero framework code.

**Deferred RGX patterns (with triggers, not speculative code):**
- Deferred next-frame event-registration driver (`events.lua:490-558`): adopt when
  an in-client `ADDON_ACTION_FORBIDDEN` on registration is actually observed;
  current init-time AceEvent registrations run on a clean stack.
- Tri-state aura/cooldown helper consolidation: `compat.lua` already carries the
  `Should*BeSecret` probe substrate; consolidate per-consumer only when a second
  consumer needs the same shape.
- Bucket coalescing for `UNIT_AURA`: adopt if profiling shows redundant rescans
  (current aura poll is already throttled + guarded).
- Cancellable `Every` handles over `st.api.get_time()`: the range heartbeat
  already has unconditional re-arm + session-disable; revisit if a second
  re-arm chain appears.

## Own-stack fixes implemented this pass (range-trace ranked weaknesses)

1. **Stale GCD object (highest).** `LibGlobalCooldown:poll_gcd` stored a refreshed
   Forever duration handle silently while carrying; `main.lua`'s copy (and the bars
   sink) only updates on `GCD_OBJECT_STARTED`, so a back-to-back GCD whose
   intervening clear poll was coalesced left the swipe sinking the expired first
   object. Fix: re-fire `GCD_OBJECT_STARTED` on handle identity change (+ `replaced`
   diag counter). Same-object polls still fire once. Consumers are identity-guarded.
2. **Target-swap freshness.** `PLAYER_TARGET_CHANGED` was not registered in
   `main.lua`; range state lagged up to one 50 ms poll and paired fresh
   attackable-target with stale yards. Now probe-gated registration + immediate
   guarded `update_range_state` + visibility refresh; clears the swing payload cache.
3. **`PLAYER_SWING_RANGE_UPDATE` payload consumed, not discarded.** Handler took no
   args and re-queried; `get_in_range` re-ran the native pcall up to 3×/hand/pass
   (~180/s worst case). Payload `(swingType, isInRange, checksRange)` is now
   secret-guarded, cached per hand with a 0.5 s freshness window, cleared on
   `checksRange == false` and on target change; `get_in_range` serves the cache
   first, native tri-state preserved exactly.
4. **No-target poll waste.** `update_range_state` probed `api.UnitDistance` 20 Hz
   even with no target (up to 5 client calls each on Forever). Existence is now
   checked first (`has_target` from `UNIT_TARGET`, else one pcall'd `UnitExists`
   with secret-check before comparison); no target → same nil-state writes, zero
   distance probes.
5. **Diag:** `lrc3=` probe token on the `lrc=` state; `lgc_replaced=` GCD counter.

## Sea-trial (operator, Forever): hunter + warrior

- GCD: chain instant casts at GCD expiry; diag `lgc_replaced` vs cast count;
  swipe restarts every cast. (Closes wrapper-churn frequency question.)
- Hunter: walk across 5 yd / 35 yd boundaries; ranged/melee bar swaps without
  50 ms lag; dead-zone behaviour unchanged. Warrior: melee bar show/hide on
  target swap is immediate.
- `/st diag`: `lrc=…/lrc3=event-gone|event-ok|n/a` records the Forever event truth.
- All other Forever behaviour remains as recorded in CHANGELOG [2.2.7]
  verification status: offline-proven only until an in-client pass says otherwise.
