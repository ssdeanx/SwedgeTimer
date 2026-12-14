# Forever deep-polish audit 2026-12-14 — desk forever-polish (READ-ONLY)

**Filing note (binding):** This lane is read-only (Explorer). I did **not** write `bench/forever_polish_2026-12-14.md`, `desks/forever-polish/journal.md`, or a signal — validation/file owner is the orchestrator. Text below is the complete report for filing verbatim at that bench path. Priors read first per brief (`audit228_forever_smells`, `audit228_polish_functional`, `audit_forever_2026-12-10`, `bench/lessons.md`); refuted/LEAVE items from those are not re-reported (carried-still-open items are marked as such). Hawk/buff census is the sibling lane — not duplicated here. Hard constraint applied throughout: **Forever focus, no classic breakage** — every fix states per-family impact; classic-changing ideas are flagged REJECTED-BY-CONSTRAINT.

## Method + MCP evidence (this session, quoted)

Enumerated via `search({query:"wow", namespace:"wow"})`, then `wow_api_stats` / `wow_api_search` / `wow_api_diff` / `wow_ui_read_file` / `wow_lua_lint`, all `flavor:"forever"` unless stated; wow-ui-source via `git show` on `origin/forever` (`e52e9b10a`) and `origin/classic_anniversary`.

- **Index freshness** — `wow_api_stats`: *"WoW Forever (Camelot) index: Gethe/wow-ui-source@forever synced: 2026-11-20T20:40:55.037Z contents: 6624 functions, 1817 events…"*; Classic Era/Anniversary index synced 2026-11-02 and is `@classic_era`-sourced (per AGENTS.md correction) — Anniversary claims below therefore cite the `classic_anniversary` branch directly.
- **`canaccessvalue` (forever + vanilla)** — `wow_api_search`: *"canAccessValue = canaccessvalue(value) … secretArguments: AllowedWhenUntainted"* and the same generated signature on `flavor:"vanilla"`. Anniversary branch: `git grep` hits `origin/classic_anniversary:Interface/AddOns/Blizzard_APIDocumentationGenerated/FrameScriptDocumentation.lua`. → Direct-global uses in `forever_guide.lua` are safe on every indexed flavor (see Checked-clean).
- **`UnitExists` / `UnitCanAttack` (forever)** — `wow_api_search`: *"result = UnitExists(unit?) … returns: result: bool, secretArguments: AllowedWhenUntainted"* (secrecy attaches to arguments, no SecretWhen on the bool return). → Bare truthiness reads in `weave_range.lua:841,847` and `forever_guide.lua` get_hud_state are clean.
- **`C_Spell.GetSpellInfo` (forever)** — *"spellInfo = C_Spell.GetSpellInfo(spellIdentifier) … returns: spellInfo: SpellInfo, secretArguments: AllowedWhenTainted"*; `wow_api_diff` shows it callable/documented on Retail, Mists, Classic Era/Anniversary, Forever.
- **`PLAYER_SWING` (forever)** — `wow_api_event_search`: *"payload: 1. swingDuration: number 2. swingType: PlayerSwingType"*. `IsTargetWithinSwingRange`: *"returns: isInRange: bool? -- Nil when no range check could be made … Nil must not be treated as out of range."*
- **`SetTimerDuration` / `SetCooldownFromDurationObject` (forever)** — both *"… secretArguments: AllowedWhenUntainted"*. Docs settle the argument aspect; taint acceptance in restricted combat remains in-client-only (see UNVERIFIED).
- **`PowerType.ComboPoints` (forever)** — `wow_api_type_search`: *"ComboPoints: PowerType (= 4)"*. Literal `4` in rogue/druid combo reads is branch-stable; prior P2#5 parity probe stays LOW/carried, not re-ranked.
- **`C_EventUtils.IsEventValid` (forever + diff)** — search: *"valid = C_EventUtils.IsEventValid(eventName) … returns: valid: bool, secretArguments: AllowedWhenUntainted"*; diff: callable/documented on Retail, Mists, Classic Era/Anniversary, Forever. Anniversary branch documents it in `EventUtilsDocumentation.lua`.
- **MCP-SILENT negative (protocol reproduction, not in my scope)** — `wow_api_search "Summon Hawk"` `flavor:"forever"` returned: *"No API function matching \"Summon Hawk\" in WoW Forever (Camelot)."* Consistent with the census lane's spot-check: Forever-custom spells are DB2 data, not Blizzard UI source — zero-hit MCP results were treated as silent, never paraphrased, and branch/DB2 fallback remains the sibling lane's job.
- **`wow_lua_lint` flavor=forever, all 12 scoped files** — 0 errors everywhere; `aura_icons.lua`, `bars.lua`, `forever_guide.lua` fully clean. Only findings: `onupdate-string-alloc` infos at the `SetScript("OnUpdate",…)` lines (verified false positives — every handler body is accumulator+compare+throttled call: `weave_range:700`, `cast_bar:825`, `power_bar:1005`, `stance_icon:765`, `alert_group:731`, `hud:854`, `rogue:1922`, `druid:1866`); `swing_source:529 global-frame-name` (frame is named `SwedgeTimer_SwingSourceFrame` — prefixed, fine); `hud:808/819/827 combat-log-getcombatloginfo` (documented false positive — handler already reads via `CombatLogGetCurrentEventInfo()`, `hud.lua:456`). **No novel lint findings.**

## Ranked findings

### F1 — FIX (P2) — power_bar: unguarded event path + permanent quarantine kills the failsafe driver
`power_bar.lua:890` event handler ends in a raw call, bypassing the poll's counting/quarantine:
```lua
        pb.update(ST)
```
`power_bar.lua:814-819` quarantine removes the only OnUpdate and nothing re-arms it (set once at `:1005`; grep confirms no other `SetScript("OnUpdate",…)`):
```lua
    if failures >= pb.QUARANTINE_ROWS then
        pb.quarantined = true
        if pb.driver and type(pb.driver.SetScript) == "function" then
            pb.driver:SetScript("OnUpdate", nil)
```
Event successes also never reset `pb.failures` (reset only on poll success, `:803-806`). Contrast siblings: cast_bar/stance/alert events route through `guarded_update`; `weave_range.lua:994-1000` quarantine is explicitly recoverable ("*the driver stays armed … skips the body for a backoff window (10 s doubling to 60 s) and retries*"). Forever impact: a transient throw burst permanently kills the 0.25 s layout/failsafe poll for the session; event-time throws escape `OnEvent` uncounted; hand-enable/layout pickup between power events dies.
**Smallest fix:** route `OnEvent` through `pb.poll(ST)`; make quarantine recoverable weave_range-style (keep OnUpdate, skip body with backoff) or re-arm OnUpdate + clear failures on `PLAYER_ENTERING_WORLD`.
**Per-family impact:** success-path-identical hardening on **all** families — poll already pcalls `pb.update`, so paint behavior is unchanged when nothing throws. Vanilla/mainline/mists: no success-path change; only throw-path accounting changes. No Forever gate needed.

### F2 — OPTIMIZE — combo factory: readable/unknown paints repaint unconditionally every tick (residual S7)
S7's `set_style` latch landed (`bars.lua:2652-2668`), but `paint_readable` (`bars.lua:2550`) and `paint_unknown` (`bars.lua:2526`) still repaint all 5 cells/segments + bar + `format("%d")`/`SetText("--")` on every driver tick (0.1 s OnUpdate + `UNIT_POWER_FREQUENT` events, `classes/rogue.lua:1922`, `classes/druid.lua:1866`). On Forever restricted pips reads, the steady state is `paint_unknown` repainting at event rate forever.
**Smallest fix:** latch inside `paint_readable` (same mode+n → return) and `paint_unknown` (already unknown → return), with the latch cleared on style switch so the switch repaint still paints the new subgroup.
**Per-family impact:** pixel-identical on vanilla/mainline/mists (same constants/text persist across hide/show). **REJECTED-BY-CONSTRAINT:** latching `paint_raw` by value equality — a restricted Forever value cannot be compared (raises) and must repaint raw every tick; the raw path stays unlatched.

### F3 — IMPROVE — swing_source: `can_access` runs before the type check (nil-arg ordering)
Safe order exists in-file at `:370-373` (`type=="number" and not is_secret and can_access …`), but `read_equipped_speed` (`:288`) and `on_weapon_slot_changed` (`:432-433`) call `can_access(speed)` on possibly-nil/non-number values:
```lua
	if is_restricted(speed) or not can_access(speed) or type(speed) ~= "number" or speed <= 0 then
```
**Smallest fix:** reorder to type-check first (short-circuit), matching `:370`. Success-identical for numbers on all families.
**Per-family impact:** none outside Forever — the module only arms when `st.family == "FOREVER"` (`swing_source.lua:76`); inert elsewhere.

### F4 — IMPROVE — bare `IsEventValid` probes where siblings pcall (probe-parity hardening)
Bare calls: `swing_source.lua:67`, `power_bar.lua:852`, `hud.lua:819`. Pcall'd siblings: `cast_bar.lua:794`, `stance_icon.lua:732`, `classes/rogue.lua:1945`, `classes/druid.lua:1890`. Same-shape minor sites: direct geometry reads `weave_range.lua:774-789` (`GetTop/GetBottom`, inside the pcall'd poll) and `power_bar.lua:442,488` (`anchor:GetWidth/GetFrameLevel`).
**Smallest fix:** mirror the sibling shape — `local ok, answer = pcall(C_EventUtils.IsEventValid, event)`; throw → not-valid (drop registration / engine inert / `valid=false`). Success-path-identical.
**Per-family impact:** MCP diff + Anniversary branch (above) document `IsEventValid` on Retail/Mists/Era/Anniversary/Forever; clients without `C_EventUtils` keep the existing type-guarded branches untouched. No classic behavior change on the success path.

### F5 — IMPROVE (latent) — icon secret belts missing at two sites
`hud.lua:250-254`:
```lua
local function spell_icon(spell_id)
    ...
    return select(3, api.GetSpellInfo(spell_id))
```
and `alert_group.lua:197-200` returns producer-supplied `entry.icon` unchecked, while its own spell-id path checks (`:214-216`) and `cast_bar.lua:310` checks type+secret before caching. Today's producers publish literals only, so this is defense-in-depth, same class as prior S2 (not re-reporting S2 itself).
**Smallest fix:** mirror cast_bar — type gate + `not api.is_secret(icon)` before returning/caching; nil otherwise.
**Per-family impact:** success-identical — on classic `api.is_secret` is a no-op (no secret values); on Forever a secret icon degrades to nil instead of reaching `SetTexture`. MCP: `C_Spell.GetSpellInfo` forever returns `SpellInfo` with `secretArguments: AllowedWhenTainted` (args); field secrecy unstated → belt is the safe shape.

### F6 — IMPROVE (comment-only) — swing_source header: dead `_Mainline TOC` + drifted Blizzard line cites
`swing_source.lua:5`: *"LibClassicSwingTimerAPI is not shipped there (see the _Mainline TOC)"* — stale under the single-TOC release: `SwedgeTimer.toc:19-21` lists `swing_lib_gate.lua` + the lib + `swing_lib_gate_release.lua`, `:27` lists `swing_source.lua`; it is the gate stub, not absence, that neutralises the lib on Forever. Line cites drifted vs `origin/forever` e52e9b10a (also MCP `wow_ui_read_file` forever): header `:141-161`/`:184-192`/`:319-330` (and body cites `:269`, `:400`, `:534`) vs actual OnEvent `142-169` (`PLAYER_SWING` at 143-147), `GetEquippedSwingDuration` at `192-201`, `ResetSwingTimerForEquippedWeapon` at `327-334`, `EnableRangeCheck` at `403`, `isInRange == false` at `421-422` (the last two cites are correct).
**Smallest fix:** text-only cite corrections. Zero runtime impact, all families.

## Checked clean (with evidence) — do not re-open without new evidence

- **cast_bar secret face:** S3 fixed — `paint_secret` secret-checks `raw_name` before `SetText` (`cast_bar.lua:672`); numeric guards run secret-before-compare (`:396-408`); driver never-hidden, events pcall-probed (`:794`), 0.05 s poll throttled. Sink `AllowedWhenUntainted` per MCP — pcall + fail-closed hide is the correct shape.
- **stance_icon:** early-break on absent row + continuation past restricted rows via `UnitAuraRaw` (`:423-437`); `field_present` probes secret before `~= nil` (`:268-275`); guarded driver + 1 s failsafe.
- **aura_icons:** zero aura-data reads by design; latched `sync_layout`; pcall'd container ops; maintain tick pcall-isolated with no permanent quarantine (`:2045-2071`); secret frame-count skipped, never compared (`:1393`).
- **alert_group:** paint latches (icon/label/text), producer call pcall'd (`:577`), guarded driver; never-hidden driver frame.
- **weave_range:** `plain_number/plain_bool` with fail-closed pcall'd probe (`:445-481`); swing/spell bands pcall'd; never-hidden driver; recoverable quarantine (contrast F1). Bare `UnitExists`/`UnitCanAttack` clean per MCP above.
- **swing_source:** secret probed before hand-map (`:300-308`), `usable_duration` secret-first (`:251-261`), pcall'd speed reads, family-only gate (`:76`, audit228 P1 landed), counter-superseded `C_Timer` stops.
- **power_bar (other than F1):** restricted raw pass-through to sanctioned sinks; `select_cost_entry` secret-before-every-compare (`:311-345`); preview latch set-or-cleared every tick by publishers (`classes/druid.lua:606-610`, `classes/warrior.lua:1220-1230`); never-hidden anchor mounting.
- **forever_guide gates:** all six `FG.evaluate` callers family-gated (rogue/druid/paladin/shaman/warrior/hunter); `FG.get_hud_state` reached only via hud's FOREVER branch (`hud.lua:231-238`); `is_ready` maps restricted → unknown, never ready (`forever_guide.lua:49-77`); direct `canaccessvalue` safe per MCP signatures on forever+vanilla+Anniversary branch.
- **hud Forever baking:** SEC-13 probe normalization (`:1573-1595`), spell-secrecy predicate as last authority (`:1600-1609`), object sink pcall'd, Forever show-key namespace override (`:772-775`), spec-frozen slots documented at creation.
- **Aura scans no-early-break — LEAVE:** Blizzard's own `FindAuraRecurse` (origin/forever `AuraUtil.lua`) breaks on nil auraData, but compat's `api.UnitAura` conflates absent and restricted rows into nil-name, so breaking would truncate matches below restricted rows. Bounded 40-cap stands; stance_icon's `UnitAuraRaw` restricted-flag walk is the correct shape and already ships. **REJECTED-BY-CONSTRAINT:** adding nil-breaks to `scan_player_aura/scan_unit_aura`.
- **Combo wiring:** M2 migration landed (`config.lua:751`); `value_is_secret` pcall'd (`bars.lua:2384-2393`); pips secret → unknown face; drivers never-hidden.

## Carried still-open (verified present, not new discoveries)

- `hud.lua:142,433` bare `unit_guid` rawget (prior audit228 P2#4). **Not Forever-reachable:** `on_aura_applied` is CLEU-only and the CLEU frame is gated `valid = not st.is_mainline` (`hud.lua:817`). One-line classic-hygiene fix (`api.UnitGUID`, compat nil-degrades secret) for the classic lane, not this Forever lane.
- `cast_bar` `apply_color` per-tick alloc (prior N5a) — still present, previously filed NICE; LEAVE.
- UNCONFIRMED comments that MCP/branch cannot settle and that remain correctly UNCONFIRMED: power_bar P-geo geometry (`power_bar.lua:68,264`), cast-bar/GCD sink taint acceptance (`cast_bar.lua:71`, `bars.lua:1771` — docs settle the aspect, in-client combat acceptance does not), FG spell-data items (`forever_guide.lua:166,209-212,614,2247`), hud trinket ICDs (`hud.lua:149`). Closing evidence for all: the operator's in-client Forever session (U1/U2/P-geo probes), unchanged from prior audits.

## Recommended fix-lane order (validation owner: orchestrator)

F1 (power_bar poll routing + recoverable quarantine) → F2 (combo latches) → F4 (IsEventValid parity, mechanical) → F3+F5 (one-line orderings/belts) → F6 (comment sweep). All are success-path-identical or Forever-gated shapes above; none changes classic pixel/behavior on success paths.
