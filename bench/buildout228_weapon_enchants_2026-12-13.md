# v2.2.8 build lane: weapon-enchant expiry (shaman imbues + rogue poisons) + Thistle Tea slot (2026-12-13)

Lane: weapon-enchant-build (sole writer for its files). Operator ask: the
pet-style reminders of `bench/audit228_reminders_2026-12-13.md` §1–§2 + §8
ranked M item 2, plus the filed Thistle Tea utility slot. Baseline: all six
focused suites green before edits (secret_guard 537, aura_icons 1753,
shaman 1108, rogue 1138, utility/dashboard PASS). Full `run.sh` NOT run
(orchestrator-owned); no git ops.

## Files changed (write scope only)

| File | Change |
|---|---|
| `compat.lua` | additive `api.GetWeaponEnchantDetails(slot)` after the untouched presence wrapper |
| `aura_icons.lua` | `AddItemEnchantment` MH/OH registration on the buffs container + layout mirror + maintain retry + race-rebuild flag reset |
| `utility_hud.lua` | `consumable_thistle_tea` rogue-only template + `classes` gate in the `get_slots` consumable merge |
| `classes/shaman.lua` | enchant fallback in `scan_weave_auras` (+ tri-state fields on scan/self/post_init) |
| `classes/rogue.lua` | `poison_reminder_text` expiry/charges extension (+ header comment) |
| `tests/secret_guard_state.lua` | C_Item stub field + legacy/modern/fallback/absent detail pins (+25) |
| `tests/aura_icons_state.lua` | container enchant mock surface + section 17 pins (+20) |
| `tests/utility_hud_state.lua` | tea family/class enumeration pins (872 checks total) |
| `tests/shaman_state.lua` | enchant fixture global + §25b pins (+13) |
| `tests/rogue_state.lua` | stub ms/charges fields + rewritten poison pins (1141 total) |

Off-limits respected: dashboard/config, hunter_ui, bars/main/hud, Libs, toc,
run.sh untouched. No new preset keys (brief item 6; surface gaps in §Residuals).

## Branch evidence (origin/forever, re-verified this lane)

### `AddItemEnchantment` option shape — validator-read, no invented keys

- `CustomAuraContainerSharedMixin:AddItemEnchantment(itemEnchantmentSlot, options)`
  (`Blizzard_CustomAuraContainer.lua:488-503`): validates slot, asserts the slot
  is free (`HasItemEnchantment`), merges options via
  `CopyAndValidateInboundTable` against `CustomAuraContainerItemEnchantmentDefaultOptions`
  = `{ templateNames = nil, initializeFrame = nil, hidePermanent = false }`
  (`Blizzard_AuraContainerShared.lua:238-249`), then registers with only
  `hidePermanent` read.
- `ValidateAddItemEnchantmentOptions` (`:204-209`) asserts ONLY: `templateNames`
  (table of strings), `initializeFrame` (function), `hidePermanent` (boolean).
  `CopyAndValidateInboundTable` (`:226-237`) merges defaults + securecopy of the
  caller's table and validates; unknown keys are neither stripped nor errored —
  they merge through and are ignored by registration. Passing duration-bar/tenths
  style keys would be inert fiction; this lane passes exactly
  `{ hidePermanent = true, initializeFrame = <style_button closure> }`.
- Slot enum `AuraContainerItemEnchantmentSlot { MainHand = 0, OffHand = 1, Ranged = 2 }`
  (`Blizzard_AuraContainerShared.lua:9-13`, re-exported to `_G`). Only MH/OH are
  registered (brief); Ranged stays available.
- No public remove/clear on the inbound mixin: `ClearItemEnchantments` is
  private-mixin only (`Blizzard_CustomAuraContainer.lua:655`); public doors are
  `GetItemEnchantmentFrame`, `IsItemEnchantmentEnabled`,
  `SetItemEnchantmentEnabled`, `SetItemEnchantmentLayout`,
  `SetItemEnchantmentSortMethod`. Duplicate registration asserts, so
  idempotence = per-slot row-state flags + `GetItemEnchantmentFrame` probe,
  mirroring the entry-animation/pandemic registration discipline.
- Paint is trusted-side: the enchantment manager converts
  `C_PaperDollInfo.GetTemporaryEnchantmentInfo` (`remainingTimeMs`,
  `chargesRemaining`, `hasExpirationTime`) to expiration/duration seconds
  (`Blizzard_AuraContainerEnchantments.lua`, manager head) — no Lua aura reads.
- Layout validator accepts the aura-group layout keys (`elementWidth` etc.) plus
  `placement`; defaults have `elementWidth = nil`, so this lane mirrors the row
  layout via `SetItemEnchantmentLayout` at registration and in `sync_layout`.

### `C_Item.GetWeaponEnchantInfo` — predicate-free, table form, ms

- Registration (`ItemDocumentation.lua:1141-1155` forever): one `weaponSlot`
  argument, `SecretArguments = "AllowedWhenUntainted"`, NO `SecretWhen*`
  predicate (empty `Predicates = {}` at file end). Struct
  `WeaponEnchantInfo { hasEnchant, enchantType, timeLeft, charges, enchantID,
  enchantIconID }` (`:1968-1980`), all non-nil.
- `WeaponSlot` enum (`ItemConstantsDocumentation.lua:819-828`):
  `MainHand = 0, OffHand = 1, Ranged = 2`. **Correction to audit §9 probe 4:**
  its literal `(1)` is OffHand, not MainHand — the probe should use
  `Enum.WeaponSlot.MainHand` (0) for the mainhand read.
- Blizzard's own consumer iterates the returned table per slot and divides
  `timeLeft` by 1000 (`Blizzard_BuffFrame/BuffFrame.lua:766-802`:
  `for slotName,slotID in pairs(Enum.WeaponSlot)`, `enchants =
  C_Item.GetWeaponEnchantInfo(slotID)`, `enchant.timeLeft = enchant.timeLeft / 1000`)
  — so the return is a table of entries and `timeLeft` is milliseconds.
- Legacy shape: the Forever deprecation shim rebuilds the classic
  four-per-slot groups from `C_PaperDollInfo.GetTemporaryEnchantmentInfo`
  (`remainingTimeMs`/`chargesRemaining`/`enchantID`,
  `Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua:44-68`), only when CVar
  `loadDeprecationFallbacks` is set — the audit's "possibly dead on Forever"
  question for the old presence read stands (§Residuals probe).

## Compat accessor: `api.GetWeaponEnchantDetails(slot)`

Additive, inserted directly after `api.GetWeaponEnchantInfo` (signature and
returns of the existing wrapper UNCHANGED; its pins all still pass).
`slot` is `"mainhand"` | `"offhand"` (house hand vocabulary); anything else
(including inventory numbers) reads unknown.

Normalization table (per slot):

| Client answer | present | timeLeftMs | charges |
|---|---|---|---|
| Modern table, entry `hasEnchant=false` (all entries) | `false` | nil | nil |
| Modern table, entry `hasEnchant=true`, timeLeft>0 finite | `true` | timeLeft | finite ≥0 passthrough, else nil |
| Modern table, `hasEnchant=true`, timeLeft=0 (permanent) | `true` | nil | passthrough as above |
| Legacy group `has=false` | `false` | nil | nil |
| Legacy group `has=true`, ms>0 finite | `true` | ms | finite ≥0 passthrough, else nil |
| No probe / throw / non-table modern + no legacy answer | nil (whole slot) | — | — |
| ANY of has/timeLeft/charges secret | nil (whole slot) | — | — |
| Non-boolean hasEnchant | nil (whole slot) | — | — |
| NaN/±inf timeLeft or charges | field dropped (nil), presence survives | | |

Probe order: modern `C_Item.GetWeaponEnchantInfo` captured at load (house
rawget pattern); a table answer is normalized without legacy fallback (secret
⇒ nil, never a guessed absent); a throwing/non-table modern read falls
through to the legacy global (the captured `get_weapon_enchant_info`).
`is_secret` guards run before any arithmetic/comparison on returned fields;
the modern table scan is pcall-wrapped (secret tables throw on index
client-side) and any secret/non-table/non-boolean entry makes the slot
unknown rather than skipped-into-absent. Forever table-form and classic
multi-return are both pinned in `tests/secret_guard_state.lua`.

## Per-consumer semantics

### Aura display (`aura_icons.lua`, Forever buffs container only)

`register_item_enchantments` runs from `build_row` for rows with
`item_enchantments = true` (buffs only) and retries from `A.maintain` —
build-time discovery during the build: once ready, `build_row` never re-runs,
so a build-time failure would never retry; the maintain retry (pcall-isolated,
per-slot flags) is the production retry path. The race-rebuild reset block
also clears the enchant flags (replacement container starts unregistered).
Probe-gated (`type(container.AddItemEnchantment) == "function"`), pcall'd per
slot; a probeless or raising surface leaves the aura group exactly as before.
`hidePermanent = true`: timed imbues/poisons paint (client-painted duration +
charge count); permanent weapon enchants stay off the row. No opt-out toggle
exists — see Residuals.

### Shaman (`classes/shaman.lua` imbue consumers)

Trace first: `forever_guide.lua` consumes NO imbue inputs (grep `imbue|
windfury_weapon|rockbiter` = 0 hits) — no guide refresh inputs were added
(they would be dead). The classic-engine inputs that DO read the WF boolean
(`windfury_icd_remaining`, the `weave_sub5` gate at `gather_guide_inputs`)
benefit automatically because they read `self.weave_windfury_active`.

In `scan_weave_auras`, after the aura walk: aura-found identity always wins
(classic paths untouched). Only on a miss does the accessor fill in —
mainhand definite-present ⇒ `windfury = true`; offhand definite-present ⇒
`rockbiter = true` with `rockbiter_expires = now + timeLeftMs/1000` when
readable (RB badge unchanged, counts the derived expiry down). Tri-state is
published as `scan.imbue_mh_present` / `imbue_oh_present` →
`self.weave_imbue_mh_present` / `weave_imbue_oh_present` (true/false/nil;
written out longhand because `detail and detail.present or nil` would collapse
a definite false into nil). Unknown leaves both legs at their aura results —
never a fabricated absent. **Honest limit (documented in code):** presence
cannot name the enchant, so the hand read is a proxy — a Rockbiter-mainhand
build lights the WF leg. The native container icon (client-painted, real
enchant icon) is the identity-true face; charges are not painted by the
shaman consumers (container paints them on Forever).

### Rogue (`classes/rogue.lua` poison consumer)

`poison_reminder_text` now reads per-hand detail (legacy presence wrapper only
as the no-accessor fallback, original strings verbatim there):
definite-absent + equipped ⇒ `no poison: MH` / `OH` (both ⇒ `no poison: MH + OH`,
wording preserved); present with remainder ⇒ `MH 29m` (minutes ≥60 s, ceil;
seconds below, ceil) or `MH x17` (charges when no timeLeft); present with
neither readable ⇒ silent (presence-only fallback unchanged); unknown ⇒ no
claim. Parts join with ` · `. Gated by the existing `show_rogue_poison_cue ==
true` opt-in as before; no behaviour change beyond the cue's own text.

### Thistle Tea (`utility_hud.lua`)

Template `{ key = "consumable_thistle_tea", title = "Thistle Tea", kind =
"item", classes = { ROGUE = true }, items_by_class = { ROGUE = { FOREVER =
{ 7676 }, TBC = {}, CLASSIC = {} } } }` merged through the existing consumable
mechanism (buildout228_consumables slot mechanics verbatim: bucket resolution,
bag-count known gate, skeleton hidden-by-layout). FOREVER 7676 is the
orchestrator DB2-verified ItemSparse name ("Thistle Tea", wowf 1.60.1.71091);
CLASSIC/TBC are skeletons — the audit cites no classic-family id (probe in
Residuals). One mechanism addition, flagged: a `classes` gate in the
`get_slots` consumable merge so non-rogue classes never enumerate a dead
skeleton card (dashboard derives from `get_slots`, so derivation is automatic
and rogue-only — pinned). The pre-existing rogue Thistle Tea surfaces (CTH
tea slot, item probes by name in `classes/rogue.lua`) are untouched.

## Tests & mutation evidence

Focused suites (exact commands; full `run.sh` NOT run):

| Command | Result |
|---|---|
| `lua5.1 tests/secret_guard_state.lua` | PASS (562 checks, +25) |
| `lua5.1 tests/forever_secret_compat_state.lua` | 295 checks, 0 failed |
| `lua5.1 tests/aura_icons_state.lua` | 1773 checks, 0 failures (+20) |
| `lua5.1 tests/utility_hud_state.lua` | 872 checks, 0 failed |
| `lua5.1 tests/shaman_state.lua` | PASS (1121 checks, +13) |
| `lua5.1 tests/rogue_state.lua` | 1141 checks, 0 failures |
| `lua5.1 tests/dashboard_state.lua` | PASS |
| `luacheck <10 touched files>` | 0 warnings / 0 errors |
| `luac5.1 -p aura_icons.lua` (syntax, during build) | clean |

New pins: compat both shapes + secret-field⇒nil-slot + throwing⇒nil + NaN
field-drop + permanent-0ms + invalid slot + modern preference + C_Item-only
fallback + absent-probe nils (presence wrapper pins unchanged); aura
registration once per slot with validator-shaped options (mock records,
extra-key census = 0), debuffs untouched, probeless no-op, raising swallowed
+ retry registers, second init idempotent; tea FOREVER `{7676}` / CLASSIC+TBC
skeleton / rogue-only enumeration + kind/title dashboard derivation; shaman
WF/RB present/absent/unknown tri-state + aura-expiry-wins + RB badge derived
countdown; rogue expiry minutes/seconds/charges/presence-only-fallback texts.

Mutation proofs (copies under `/tmp/opencode/mut228/`; pristine completed copy
re-verified green first across all five suites; scratch removed after capture):

| Mutation | Suite | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 compat secret-guard removed (`weapon_enchant_detail` secret check deleted) | secret_guard | `FAIL enchant details secret ms: the slot reads unknown, never absent (got table: ...)`, `FAIL enchant details modern secret timeLeft: ...`, `2 of 562 checks failed` | 1 |
| M2 enchant registration disabled (probe arm forced) | aura_icons | `FAIL enchant register: MH+OH registered once each on buffs (got 0, want 2)`, slot/hidePermanent/initializeFrame FAILs, `1773 checks, 9 failures` | 1 |
| M3 tea FOREVER id removed (`{ 7676 }` → `{}`) | utility_hud | `FAIL ROGUE FOREVER Thistle Tea ids (7676 DB2-verified, rogue-only) (got {})`, `872 checks, 1 failed` | 1 |
| M4 shaman fallback neutralized (detail reads → nil) | shaman | `FAIL imbue fallback: MH presence lights the WF boolean with no aura up (got false, want true)`, RB/tri-state FAILs, `7 of 1121 checks failed` | 1 |
| M5 rogue expiry suffix dropped (`poison_expiry_suffix` call → nil) | rogue | `FAIL a bare mainhand reports the missing poison beside the OH expiry (got no poison: MH, want no poison: MH · OH 4s)`, minutes/charges FAILs, `1141 checks, 5 failures` | 1 |

Build-time catches (fixed in-lane, for the record): helper defined after its
first caller in `aura_icons.lua` (nil-global at `sync_layout`) — moved above
`sync_layout`; maintain-retry + race-rebuild flag reset added after tracing
that `build_row` never re-runs once ready.

## Residuals / in-client probes (UNVERIFIED until run)

Carried from audit §9 (items 4–5 are this lane's), plus lane-specific:

- **Legacy global on Forever:** `/run print(GetWeaponEnchantInfo())` +
  `/run print(GetCVar("loadDeprecationFallbacks"))` with a poison/imbue up,
  vs `/run print(C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand))` and
  `C_PaperDollInfo.GetTemporaryEnchantmentInfo(16)` — decides whether the old
  presence text was live on Forever (the accessor's modern leg makes the
  rogue/shaman faces live regardless; the presence wrapper remains
  classic-only in effect).
- **Native paint:** confirm MH imbue/poison icon + duration + charge count
  paint in/out of combat on Forever, `hidePermanent` suppresses permanent
  enchants (Crusader) without suppressing imbues, and the enchant icons sit
  sanely in the buff-row flow layout (size/spacing mirror is offline-only
  evidence).
- **Classic C_Item binding:** `/run print(type(C_Item and
  C_Item.GetWeaponEnchantInfo))` on Era — if the function exists there with a
  non-table answer, compat falls through to the legacy global (fail-safe);
  record which leg answered.
- **Thistle Tea classic id:** `/run print(GetItemInfo(7676))` on a classic
  client (expect "Thistle Tea"); if confirmed, pin 7676 into the CLASSIC (and
  consider TBC) bucket — one row in `utility_hud.lua`.
- **Surface toggles (dashboard-lane follow-up, no presets added here):**
  (a) enchant display has no opt-out — a `~= false` hide key on the buffs row
  state would mirror the pandemic-glow pattern if the operator wants one;
  (b) the shaman "no imbue" cue from audit §1(b) is NOT painted — the
  tri-state seam (`weave_imbue_mh_present`/`oh_present`) is live for a future
  badge, gated by the dashboard lane's surface pass; (c) dashboard item-icon
  for the tea card rides the known `dashboard_slot_icon` item-branch gap
  (consumables lane residual; switch derivation verified).
- Aura-container `SetItemEnchantmentLayout` on the real client: if the
  elementWidth mirror fights the template sizing in-client, dropping the
  layout call (registration still paints at template size) is the one-line
  fallback.

**Verdict:** landed, focused-green, mutation-proven. Forever surfaces are
live-by-construction from predicate-free documented APIs; every unknown read
degrades to nil/unknown, never a fabricated absent or ready state.

## REWORK (2026-12-13, operator correction + amendment)

**Operator correction:** weapon enchants should display only when MISSING;
the always-on native `AddItemEnchantment` display is the wrong semantics
(permanent enchant icons are clutter; definite absence is the signal).
**Amendment (supersedes the buff-row surface):** the missing display belongs
to the NEW center-screen alert group (proc alerts + hunter Mend Pet lane),
NOT a buff-row indicator. This lane therefore lands producer state only —
no buff-row element was built (the in-flight rework had built none yet; the
exploration found the hawk badge is a stub tracked on Utility HUD, so there
was no own-element precedent to reuse regardless).

### Before → after

| Surface | Before (landed build) | After (rework) |
|---|---|---|
| `aura_icons.lua` | Buffs container registered MH/OH via `AddItemEnchantment` (client-painted whenever enchanted, `hidePermanent=true`) | Registration deleted wholesale (helper, layout mirror, build hook, maintain retry, race-reset flags, `item_enchantments` row flag). One-way door noted in code: no public remove exists on the client container, so removal is by construction — the module never registers; frames a previous build created are session-scoped |
| Shaman | `weave_imbue_mh/oh_present` raw tri-state | + expectation-applied `weave_imbue_mh/oh_missing` (see contract) |
| Rogue | `poison_reminder_text()` presence/expiry text | Same text (wording preserved, now fed by shared `poison_hand_states()`) + expectation-applied producer fields `rogue_poison_mh/oh_present`, `rogue_poison_mh/oh_missing` |

### Alert-group contract (for the alert-group build lane — no archaeology)

Read these fields; do not re-derive expectations:

- **Accessor (any class):** `st.api.GetWeaponEnchantDetails("mainhand"|"offhand")`
  → `{ present = true|false, timeLeftMs = number|nil, charges = number|nil }`
  or `nil` = unknown slot (secret/throw/no probe). `present == false` is a
  definite absent; `nil` detail is unknown — treat unknown as neither
  present nor missing.
- **Shaman producer** (refreshed in `ST.SHAMAN.on_aura_change`, i.e. on aura
  changes; also written by the scan behind `refresh_weave_haste` paths):
  - `weave_imbue_mh_present` / `weave_imbue_oh_present`: raw tri-state
    (`true`/`false`/`nil`).
  - `weave_imbue_mh_missing`: `true` iff MH detail is definite-absent AND a
    mainhand weapon is equipped (slot 16 readable). MH expectation is
    unconditional across 2H/DW builds.
  - `weave_imbue_oh_missing`: same per offhand (slot 17 readable). A 2H
    shaman has no OH weapon, so OH absent there reads `present == false`
    but `missing == false` — normal, never alarm.
  - Unknown detail or unreadable equip read ⇒ `missing == false` (fail-closed).
- **Rogue producer** (refreshed every `ST.ROGUE.on_bar_update` that reaches
  the visuals poison block; fields are stale/absent before the first such
  update and when no visuals frame exists):
  - `rogue_poison_mh_present` / `rogue_poison_oh_present`: raw tri-state.
  - `rogue_poison_mh_missing` / `rogue_poison_oh_missing`: `true` iff the
    existing opt-in `show_rogue_poison_cue == true` AND definite-absent AND
    that hand's weapon is equipped (slots 16/17). Cue off publishes
    `missing == false`, `present == nil` — the gate is encoded in the fields,
    so the alert lane needs no second gate check (but must still only read
    them for rogues).
- Warrior/other classes publish nothing (no landed consumer; do not infer
  expectations for them in the alert lane without a consumer lane).
- `forever_guide` still consumes no imbue inputs (unchanged).

### Tests (rework)

Focused suites: aura_icons 1763/0 (§17 rewritten: capable mock OFFERS
`AddItemEnchantment` and pins assert zero calls on both containers + zero
frames assigned + maintenance never registers late; probeless boot green),
shaman 1129 PASS (+8 producer pins: 2H OH-normal, DW OH-missing, present⇒
not-missing, unknown⇒not-missing), rogue 1150/0 (+9 producer pins:
tri-state/missing per hand, unknown tri-state, cue-off publishes
false/nil), secret_guard 562 PASS (unchanged). Luacheck 0/0 on 6 touched
files. Full `run.sh` not run.

Mutations (pristine copy re-verified green first on `/tmp/opencode/mut228rw/`,
scratch removed):

| Mutation | Suite | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| RW-M1 shaman missing inversion (`present == false` → `== true`) | shaman | `FAIL producer: definite MH absent on an equipped MH weapon is missing (got false, want true)`, `FAIL producer: a present MH enchant is never missing (got true, want false)`, `2 of 1129 checks failed` | 1 |
| RW-M2 native registration re-added (one `AddItemEnchantment` call in `build_row`) | aura_icons | `FAIL enchant removed: the buffs container never registers an enchantment (got 1, want 0)`, `FAIL enchant removed: no MainHand enchantment frame is assigned`, `1763 checks, 3 failures` | 1 |
| RW-M3 rogue missing inversion | rogue | `FAIL producer: definite MH absent on an equipped weapon is missing (got false, want true)`, `FAIL producer: a present MH poison clears missing (got true, want false)`, `1150 checks, 2 failures` | 1 |

Consumers wording: shaman/rogue code carried no permanent-display claim
(grep-verified); the only claim was in the removed `aura_icons.lua`
registration comment, now replaced by the removal note. The rogue header
comment still describes the cue accurately.

**Residuals unchanged from the landed section** (native-paint probe is now
moot for the buff row; the §9 legacy-global and classic-binding probes still
apply to the accessor leg selection). Alert-group lane owns: surface,
cadence, and any opt-out surface for missing-enchant alerts.
