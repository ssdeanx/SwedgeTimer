# Step-0 verification: Forever swing contracts + Shatter Curse (2026-12-17)

## Forever swing (wow-ui-source origin/forever @ e52e9b10a "1.60.1 (71309)"; MCP flavor `forever`)

- `Interface/AddOns/Blizzard_SwingTimer/Blizzard_SwingTimer.lua`:
  - `SwingTimerMixin:OnEvent` PLAYER_SWING → `ResetSwingTimer(swingDuration)`.
  - `ResetSwingTimer`: `self.swingEndTime = GetTime() + duration` — **Blizzard anchors at receipt time on the GetTime() domain.** Parity target for our Forever engine: receipt anchoring is Blizzard-correct; no earlier anchor exists to recover.
  - `HasRangedWeapon`: ranged type gated on `UnitAttackSpeed` 3rd return > 0 — type 2 frames exist for ranged-weapon holders.
  - `UpdateRangeState`: `isInRange == false` → out of range; nil means no-check (our main.lua already treats nil correctly).
  - Manager registers PLAYER_SWING only while a frame `ShouldHandleSwing()` (weapon equipped + visibility) — registration is state-dependent, not permanent.
- `Interface/AddOns/Blizzard_APIDocumentationGenerated/SwingTimerDocumentation.lua`:
  - `PlayerSwing` event: **SynchronousEvent = true**, payload `(swingDuration number, swingType PlayerSwingType)`.
  - `PlayerSwingRangeUpdate`: SynchronousEvent = true, payload `(swingType, isInRange, checksRange)`; only signaled for types with `EnableRangeCheck` armed.
  - `C_SwingTimer.IsTargetWithinSwingRange(swingType)` returns bool **nil-able** ("Nil must not be treated as out of range").
  - `C_SwingTimer.EnableRangeCheck(swingType, enable)` — "True if changes in range for the swing type should dispatch PlayerSwingRangeUpdate."
  - `Enum.PlayerSwingType`: MainHand=0, OffHand=1, Ranged=2.
- MCP `wow_api_diff`: `C_SwingTimer.IsTargetWithinSwingRange` and `PLAYER_SWING_RANGE_UPDATE` exist **only** on Forever (not Retail/Mists/Era). `UNIT_COMBAT` on forever: payload `(unitTarget, event, flagText, amount, schoolMask)`.
- MCP `wow_api_search` flavor forever: `GetTimePreciseSec()` exists (system Os, returns time:number).

## Classic CLEU timestamp domain (warcraft.wiki.gg COMBAT_LOG_EVENT_UNFILTERED, fetched 2026-12-17)

- 1st payload param `timestamp`: **"Unix Time in seconds with milliseconds precision"** (e.g. 1617986084.18), same domain as `time()`. It is **not** the `GetTime()`/precise-Uptime domain.
- Consequence for the vendored lib: `_cleuClockOffset = now - ts` (LibClassicSwingTimerAPI.lua:407-409) converts wall-clock ts into the canonical uptime domain at receipt. Anchoring `SwingStart` on `ts + offset` recovers the swing-landing instant **only if** offset is estimated from a nearby event and delivery latency is the dominant error — offset measured at the same event (`now - ts` at receipt) makes `ts + offset == now` identically, i.e. receipt anchoring. The recoverable error is the *queueing* between CLEU generation (ts) and handler delivery (now): a **smoothed/prior** offset would anchor at swing time instead. This needs an in-client delta probe (`ts` vs receipt `CanonicalGetTime()` under combat load) before any lib change — UNVERIFIED magnitude.
- Blizzard classic has no first-party swing timer to parity-check against (classic-line uses the same CLEU approach ecosystem-wide).

## Shatter Curse — Forever DB2 (wago.tools, build 1.60.1.71309)

- SpellName: `1299026 | Shatter Curse` ✓ (name confirmed).
- SpellMisc row for SpellID 1299026: **SpellIconFileDataID = 136082** ✓ (matches the operator-supplied iconid exactly); DurationIndex 31.
- SpellDuration ID 31: Duration 8000ms, MaxDuration 8000 → **8s aura**.
- SpellCooldowns row: RecoveryTime **180000ms (3 min)**, StartRecoveryTime 1500, AuraSpellID 0 (no separate cooldown-aura spell).
- SpellEffect: idx0 Effect=6 (APPLY_AURA), **EffectAura=87** (IMMUNITY — school immunity aura), BasePoints read garbled by CSV column offset but Aura=87 is unambiguous; idx1/2 Effect=38 (SCHOOL_DAMAGE_UNUSED-style weapon effects, immunities vs all schools), no trigger spell.
- SpellClassOptions: **no row** for 1299026 in build 1.60.1.71309 → no DB2 class restriction (consistent with a race racial). SpellReagents: no row.
- In-repo corroboration: `docs/apls_2026-11-03/warrior/protection/default.apl.json:17` casts 1299026 at ≤50% health as a defensive CD.
- classic.warcraftdb.com/data/spell/1299026 → 404 (expected: Forever-custom id absent from classicline DB).
- Verdict: Utility-HUD racial slot for Orc on Forever (3-min CD tracking via generic spell-CD path) **plus** aura-row entry (8s HELPFUL immunity aura) are both evidence-backed. Whether the client returns icon 136082 from `GetSpellInfo(1299026)` remains UNVERIFIED in-client (DB2 says the spell's icon field IS 136082, which is what GetSpellInfo returns).

## UNVERIFIED remaining (in-client probes owed)

1. CLEU ts-vs-receipt delta magnitude under load (decides §7.1 lib patch).
2. Forever `PLAYER_SWING` type-2 emission for Warrior Throw / Rogue Shoot (decides §6).
3. Aura-container horizontal recentering on add/remove (§3). **Probe:** on Forever, watch the buff row while auras come and go; if icons shift laterally with count, the client content-sizes the container around its centre anchor and the mitigation is leading-edge anchoring (prototype in-client first — measuring is forbidden offline).
4. Hunter cast-stack geometry vs the reserve decomposition (§3). **RESOLVED offline 2026-12-17:** cast face top = ranged + 12 + height, idle reserve = 22 + height (2 strip-gap + 8 strip + 2 stack + height + 4 BAR_GAP + 6 HUNTER_GAP) → cast-visible anchor = ranged + 22 + height = idle. Exact match, no drift. The remaining hop was the Auto Shot **window strip face** anchoring the rows at strip-top + gap (17 px drop per shot); fixed by `ui.cast_is_window_face` skip in `topmost_hunter_widget` (mutation-proven: got 10, want 37).
5. `GetSpellInfo(1299026)` icon return + Orc racial actually known-gated on Forever (§5).

## §3 aura bar geometry (2026-12-17)

- Duration bar moved from below-icon (`TOP→BOTTOMLEFT/RIGHT (0,-2)`, 3px) to **inside** the icon's bottom edge (`BOTTOMLEFT/BOTTOMRIGHT (0,0)`), per operator screenshot warrior2.png. `SetDurationBar` binding unchanged.
- Pixel reclaim: `BAR_GAP` 6→4, `TEXT_CLEARANCE` 18→16, `HUNTER_RESERVE_BASE` 24→22. Stacked savings: debuff row −2, buff row −4, long row −6.
- Count text lifted by bar height (anchor y 1 → 1+3) so stack counts clear the in-icon bar.
- **In-client owed:** screenshot check that the client's duration-bar binding tolerates the bar overlapping the icon texture (z-order vs swipe/count), and the horizontal-recentering probe (item 3 above).

## §7 swing pipeline (2026-12-17) — shipped vs deferred

Shipped (in-addon, pinned): clock-bias applied at init_timers + D8 seed sites; Forever INFO re-fires every PLAYER_ENTERING_WORLD (latch removed); classic SWING_TIMER_START opens the bar synchronously; guard quarantine resets on PEW; bars.lua flash-default hoisted + zones tick-time passthrough. Reverted during implementation: hunter once-per-frame latch (semantic risk > gain; hook cost is throttled probes). Spark SetPoint-per-frame kept (required to move the spark texture).

**Deferred — needs in-client probes (do not ship on inference):**
1. **CLEU ts anchoring (§7.1).** Wiki-verified: CLEU `ts` is Unix wall-clock ms. The lib's `_cleuClockOffset = now - ts` at receipt makes `ts + offset == now` identically, so anchoring on ts with a *same-event* offset changes nothing. A win requires a *smoothed prior* offset. **Probe:** in combat on Era, log `(CanonicalGetTime() - ts)` per SWING_DAMAGE over 60s at different combat-log volumes; if delivery jitter (stddev) is material (>15 ms), ship prior-offset anchoring in the vendored lib (operator approved conditional on this evidence) with mutation-proof pins. If jitter is noise, receipt anchoring stays (it is also Blizzard's own Forever anchor).
2. **Parry double-path (§7.8).** Classic lib victim-side parry shorten vs main CLEU pre-pass: in-client check whether a parried swing shortens once or twice (compare bar jump vs 40% rule on a dummy).
3. Horizontal aura recentering + in-icon bar z-order (§3 probes above).

## §4 text cleanup (2026-12-17) — practice follow-up

Guide iconification added panel keys the practice rotation tables don't grade yet (they classify as intentional mis-picks in `tests/neutral_actions_state.lua`): rogue hfb/vanish/venom/premeditation/poisoned_knife/garrote/ambush/preparation/tricks/killing_spree/blood_fury/elunes_light/gnome_eureka/riposte (per-family subsets), druid tigers_fury/berserk/savage_roar/faerie_fire(cat)/innervate/leader_of_the_pack/cat_form/shifting_power/elunes_light, warrior gladiator_stance + battle_stance(wrath sets), hunter aimed(base/tbc/mists) + arcane/serpent(tbc). Adding practice rotation rows for these is practice-lane scope; the classification suites pin the current honest state.
