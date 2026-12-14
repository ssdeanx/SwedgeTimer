# SwedgeTimer v2.2.8 — cast-cost power-bar segment study (2026-12-13)

READ-ONLY research lane (`castcost-study`, desks/journal.md:2679). No product
edits. Operator order: "check how we can make it show the amount of power aka
mana/rage a spell will cost while casting", **corrected mid-lane**:
"its not a number. it show show the amount in the power bar progress."
Revised target: while a spell/ability is being cast (and/or queued as next
action), the POWER BAR's progress fill shows a distinct segment whose width =
that spell's power cost — not a numeric readout.

**KILLED design (one line): the numeric cost readout is dead per the operator
correction — segment-in-fill only; no number text is carried as an option
anywhere below.**

Baseline read first: `bench/audit228_synthesis_2026-12-13.md`,
`bench/lessons.md`, journal tail (`desks/journal.md:2450-2698`), compat cost
seam (`compat.lua:830-845`). Branch truth via
`git -C /home/sam/wow-ui-source show origin/forever:<path>` (1.60.1,
HEAD `e52e9b10a`); classic side via `classic_era`. Web quotes are fetched-page
quotes (URLs given).

## 1. DATA SOURCE — `C_Spell.GetSpellPowerCost` (Forever truth)

### 1.1 The registration (origin/forever, 1.60.1)

`Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellDocumentation.lua:535-550`
(full block verified in-tree):

- `Name = "GetSpellPowerCost"` (:535), `Type = "Function"` (:536),
  `MayReturnNothing = true` (:537),
  `SecretArguments = "AllowedWhenTainted"` (:538) — **no `SecretWhen*`
  predicate on the function**.
- Documentation (:539): `"Returns a table containing one or more
  SpellPowerCostInfos, one for each power type this spell costs; May return
  nil if spell is not found or has no resource costs"`.
- Argument: `spellIdentifier` (`SpellIdentifier`, Nilable=false) (:543) —
  number or string.
- Return: `powerCosts`, table of `SpellPowerCostInfo`, Nilable=false (:548).

Contrast in the same file: `GetSpellCooldown` carries
`SecretWhenCooldownsRestricted = true` (`SpellDocumentation.lua:309-312`,
also journal `desks/journal.md:2647`). The cost API deliberately does not.

### 1.2 Return shape — `SpellPowerCostInfo` fields

`SpellSharedDocumentation.lua:46-59` (origin/forever; byte-identical shape on
classic_era `:46-59`):

| Field | Line | Doc (verbatim where quoted) |
|---|---|---|
| `type` | :50 | PowerType enum |
| `name` | :51 | "The name or 'power token' for this power type (ex: MANA, FOCUS, etc)" |
| `cost` | :52 | "Full cost including optional cost; Optional cost is cost the spell will use but isn't required (ex: Rogue spell might cost 1CP but have optional cost of up to 5 more)" |
| `minCost` | :53 | "Cost excluding optional cost; This is min required to cast the spell" |
| `costPercent` | :54 | "Cost as a percentage of base maximum resource; May be 0 if the cost is simply a flat cost" |
| `costPerSec` | :55 | "Cost as a percentage of base maximum resource consumed per second, used by channel spells; May be 0 if cost is simply a flat cost" |
| `requiredAuraID` | :56 | "An aura the caster must have for the cost to apply; Usually based on things like active spec or shapeshift form" |
| `hasRequiredAura` | :57 | "True if there is a requiredAuraID and the caster currently has that aura; Caster is either the current player or their pet, depending on spell type" |

**No field carries `NeverSecret = true`, and no field carries a `Secret*`
annotation.** (Fields in sibling structs that ARE never-secret say so
explicitly, e.g. `SpellCooldownInfo.isEnabled` :25, `isOnGCD` :30 — same
file.) Absence of a `SecretWhen*` predicate is the "not registered
secret-guarded" signal this repo already adjudicated for item cooldowns
(journal `desks/journal.md:2643-2664`, P6 verdict) and for this exact API
earlier (journal `desks/journal.md:1986`: "GetSpellPowerCost -> no SecretWhen
on returns (readable); arguments may be secret only").

Fetched wiki page (https://warcraft.wiki.gg/wiki/API:C_Spell.GetSpellPowerCost)
agrees field-for-field; its predicates box lists only
"[AllowedWhenTainted](https://warcraft.wiki.gg/wiki/Secret_Values#Secret_arguments)"
and "MayReturnNothing", and the returns section repeats: "May return nil if
spell is not found or has no resource costs", `cost` = "Full cost including
optional cost…", `minCost` = "Cost excluding optional cost; This is min
required to cast the spell". Page headers place the API on **1.60.1 (70938)
forever** and 1.15.9 vanilla alike.

### 1.3 The WeakAuras canonical snippet (fetched)

https://github.com/WeakAuras/WeakAuras2/wiki/Useful-Snippets, section
"Get a spell's cost" (fetched verbatim):

> `GetSpellPowerCost(spellid)` returns a table.
> Cost is found at: `GetSpellPowerCost(spellid)[1].cost`
> `aura_env.GetCost = function(spellID, powerType)`
> `    if not spellID then return end`
> `    powerType = powerType or UnitPowerType("player")`
> `    local cost = 0`
> `    local costTable = GetSpellPowerCost(spellID);`
> `    for _, costInfo in pairs(costTable) do`
> `        if costInfo.type == powerType then`
> `            return costInfo.cost;`
> `        end`
> `    end`
> `end`

Design adaptation: the type-matched-entry selection is the right shape; the
Lua `costInfo.type == powerType` comparison and any arithmetic/format on
`cost` are exactly what our segment must avoid under possible secrecy (§2) —
selection happens with `is_secret` guards, and the chosen `cost` value is
handed raw to a StatusBar sink (§5), never compared/divided/formatted.

### 1.4 "Cost if cast now" — there is no separate predicted-cost API

Census of Forever `Blizzard_APIDocumentationGenerated` for cost functions
(`git grep SpellPowerCost origin/forever`): exactly two —
`C_Spell.GetSpellPowerCost` (`SpellDocumentation.lua:535`) and
`C_SpellBook.GetSpellBookItemPowerCost`
(`SpellBookDocumentation.lua:397-413`, `SecretArguments =
"AllowedWhenUntainted"` :400, no `SecretWhen*`, same return type). No
`UnitPowerCost`-style prediction function exists in the generated docs.

Blizzard's own "predicted cost while casting" is built from the same API:
`Blizzard_PersonalResourceDisplay.lua:657-675`
`UpdatePredictedPowerCost(queryCurrentCastingInfo)` reads
`select(9, UnitCastingInfo("player"))` (:661), then
`C_Spell.GetSpellPowerCost(spellID)` (:664), matches
`costInfo.type == self.powerType` (:666), takes `costInfo.cost` (:667).
It then subtracts in Lua (`UnitPower(...) - self.predictedPowerCost`,
:692) and sizes a texture with Lua arithmetic
(`(self.predictedPowerCost / totalMax) * totalWidth`, :706) — Blizzard
protected code, **not** a pattern tainted addon code may copy under Forever
secrecy (§2, §5).

Whether the returned costs reflect current talents/aura discounts live is
**UNVERIFIED** offline: the docs do not state it; the aura-conditional
fields (`requiredAuraID`/`hasRequiredAura`, §1.2) prove the answer is
computed against current aura state, and the tree already carries the same
open question for the TBC Mangle set-bonus reduction
(`classes/druid.lua:2885-2886`: "Whether the TBC client reports the set
reduction through GetSpellPowerCost is in-game to confirm"). Closing probe
in §8 (P-disc). Segment design does not depend on the answer: it renders
whatever the API returns now.

### 1.5 Classic side

`classic_era:SpellDocumentation.lua:300-314` registers the identical
`C_Spell.GetSpellPowerCost`; Blizzard code on classic_era calls the
`C_Spell` form (`Blizzard_ActionBar/Shared/ActionButton.lua:763,781`;
`Blizzard_PersonalResourceDisplay.lua:648`). The legacy global is the
C-binding alias: Forever's own transition guide states
`GetSpellPowerCost(spellID/name) = C_Spell.GetSpellPowerCost(spellIdentifier)`
(`Blizzard_Deprecated/11_0_0_SpellBookAPITransitionGuide.lua:67`, the
two-argument book-index form at :68 is the unused
`GetSpellBookItemPowerCost` route). Compat already resolves both:
`compat.lua:838-839` (`_G.GetSpellPowerCost or C_Spell.GetSpellPowerCost`),
and its query helper documents `GetSpellPowerCost` as a consumer of
`api.get_spell_query(name, id)` (`compat.lua:2810-2811,2817-2831`: NAME-first
on TBC/WRATH/FOREVER, id on ERA). On classic clients the values are plain
numbers (no secret system — `compat.lua:932`), so the same code path
segments with trivial numbers.

## 2. SECRET BEHAVIOUR — per value, Forever restricted regime

Predicate registry census (origin/forever
`SecretPredicatesDocumentation.lua:60-165`): the full `SecretWhen*` set
contains **no cost predicate at all** — power, power-max, cooldowns, auras,
spell-cast, identity, totem, threat, etc. (§2 table cites each relevant
one). Semantic confirmation fetched earlier and filed by the orchestrator:
warcraft.wiki.gg/wiki/Secret_Values (journal `desks/journal.md:2654-2656`):
secret only when restrictions are in effect, per-API registration in the
generated docs.

| Value | SecretWhen* (origin/forever) | Consequence for the segment |
|---|---|---|
| `cost` / `minCost` / `costPercent` / `costPerSec` (fields) | **None** — function `SpellDocumentation.lua:535-550` has only `SecretArguments = "AllowedWhenTainted"` (:538); struct fields `SpellSharedDocumentation.lua:50-57` carry no Secret annotation | Expected plain. Design still never compares/divides/formats `cost` unguarded: raw StatusBar pass-through (§5); the only comparisons (percent-fallback zero test) run after an `is_secret` guard, secret → flat mode only |
| `type` (entry selector) | **None** (field :50) | `== powerType` comparison is expected-safe, but guarded anyway: `is_secret(info.type)` → skip entry (fail-closed). Precedent: tree's own `energy_cost_of` compares `info.type == ROGUE_ENERGY_POWER_TYPE` (`classes/rogue.lua:515`) |
| `hasRequiredAura` / `requiredAuraID` | **None** (fields :56-57; no `NeverSecret` either) | Branching on them is expected-safe but **must** be `is_secret`-guarded first: truthiness-testing a secret bool raises. Secret either value → entry skipped (fail-closed), never branched on raw |
| Current power (`UnitPower`) | `SecretWhenUnitPowerRestricted` (`UnitDocumentation.lua:2732-2734`) | Possibly secret in restricted combat. Segment never reads current in Lua at all (position comes from widget anchoring, §5) |
| Max power (`UnitPowerMax`) | `SecretWhenUnitPowerMaxRestricted` (`UnitDocumentation.lua:2801-2803`) | Possibly secret. Handed **raw** to `SetMinMaxValues(0, maxRaw)` — sanctioned sink (below). Never divided |
| Primary type (`UnitPowerType`) | **None** (`UnitDocumentation.lua:2859-2877`; also `MayReturnNothing` :2861) | Plain selector value; colour/selection keying safe. Tree already relies on this (`power_bar.lua:355` comment; compat nils it only if a future build guards it, `compat.lua:955-963`) |
| `IsSpellUsable` → `isUsable`, `insufficientPower` | **None** (`SpellDocumentation.lua:980-994`: only `SecretArguments = "AllowedWhenTainted"` :982; second return documented :993 "True if spell is specifically unusable due to insufficient power") | Expected plain bools → affordability tint is branchable. Tree wrapper already degrades a secret answer to `(nil, nil)` = unknown/no-tint (`compat.lua:817-828`) |
| Cast spell id (event payload / `UnitCastingInfo` 9th return) | `SecretWhenUnitSpellCastRestricted` (`UnitDocumentation.lua:4817-4828` START payload; `UnitCastingInfo` :828-848, `castingSpellID` :848) | **May be secret** for the player unit under restriction (whether the player is exempt is UNVERIFIED, §8 P-cast). Trigger handler guards `is_secret(spell_id)` → segment stays hidden, never a guess. Compat's cast reader already degrades a secret payload to nil whole-payload (`compat.lua:1521-1534`) |

Sanctioned sinks (origin/forever `SimpleStatusBarAPIDocumentation.lua`):
`SetMinMaxValues` — `SecretArgumentsAddAspect = { Enum.SecretAspect.BarValue }`,
`SecretArguments = "AllowedWhenTainted"` (:229-239); `SetValue` — same
aspect/policy (:355-365); `SetReverseFill` — `AllowedWhenUntainted`, bool arg
(:262-270); `GetStatusBarTexture` (:136-147). This is the exact sink pair the
shipped power bar already proves in-tree: `power_bar.lua:366-380` hands raw
restricted `state.value`/`state.max_value` to `SetMinMaxValues`/`SetValue`
every restricted tick, with the header derivation at `power_bar.lua:16-34`
and compat raw reader `api.GetPlayerPower` at `compat.lua:918-943`
(raw values + restricted flag, `is_secret(value) or is_secret(max_value)`
at :942). HU-44 (`hands-up.md:72`) is the text analogue:
`FontString:SetText` `AllowedWhenTainted` + Text aspect, Blizzard passing a
raw secret number straight in — recorded here only because the segment
design inherits the same "widget renders, Lua never touches" contract; the
segment itself needs no text sink at all.

**Surfaces safe under which outcome:**

- Cost/max both plain (docs-expected): every render candidate works,
  including Lua fraction math — but we still build the pass-through one,
  because it is also correct when they are not plain.
- Cost plain, max secret: pass-through segment **safe** (widget computes
  `cost/max`); any Lua fraction (`pb.fraction`-style, `power_bar.lua:125-138`)
  throws. Percent-mode segment safe trivially (no max involved, §5).
- Cost secret (docs-unexpected): pass-through segment still **safe** —
  `SetValue` accepts it; only the zero-test/percent-fallback and the
  entry-selection compare need guards, both specified fail-closed in §5.
- Current secret: segment **safe** by construction (never read in Lua);
  position anchored to the fill texture whose edge the widget moves
  (anchor-secret risk is probe P-geo, §8).
- Cast id secret: segment **hidden** (fail-closed), no throw, no wrong paint.

## 3. EXISTING COST READS in tree

### 3.1 The one seam

`api.GetSpellPowerCost` is a deliberate pass-through: resolved once at
`compat.lua:838-845` (`_G` global first, then `C_Spell`, then a zero-cost
stub `{ { cost = 0, minCost = 0 } }` for an unknown client), pinned as
identity by `tests/smoke.lua:179` and as consumer-guarded by
`tests/secret_guard_state.lua:1590-1596` ("the secret handling lives at the
consumers"). **The segment reuses this seam unchanged** — no new compat
read is needed for the value; the new work is selection + rendering in
`power_bar.lua`.

### 3.2 Runtime API reads (live values, secret-guarded → nil = unknown)

- **Warrior** (`classes/warrior.lua`): local `rage_cost_of`
  (:1186-1192 — first entry `[1].cost`, `is_secret` → nil); gathers
  `hs_cost`/`cleave_cost` (:4270-4273), `bt_cost`/`ww_cost` (:4306-4309,
  :4342-4345, :4386-4388) off rank-resolved ids; utility
  `shield_slam_cost`/`revenge_cost`/`sunder_cost`/`devastate_cost`/
  `thunder_clap_cost`/`demo_shout_cost`/`rend_cost` (:4697-4749) each with
  `or <constant>` fallback (20/5/15/15/20/10/10) that masks a nil read;
  queued-state tint path `update_rage_state` (:1196-1211,
  `pcall`-free but `is_secret`-guarded via `rage_cost_of`).
- **Druid** (`classes/druid.lua`): twin `rage_cost_of` (:501-507);
  `update_rage_state` with `pcall(api.GetSpellPowerCost, …)` (:517);
  `inputs.maul_cost` off current Maul rank (:2877-2878);
  `inputs.mangle_cost` **TBC-family only**, else nil → engine fallback
  (:2887-2895, discount question flagged :2885-2886).
- **Rogue** (`classes/rogue.lua`): `energy_cost_of` (:509-524 — the tree's
  one **type-matched** selector: entry whose `type ==
  Enum.PowerType.Energy`, `ROGUE_ENERGY_POWER_TYPE` resolved :498;
  secret/non-number → nil); only `garrote_energy_cost` is gathered live
  (:1309-1321, `pcall` + id fallback, unknown stays nil :1306-1308).
- **Paladin / Shaman / Hunter:** **zero** `GetSpellPowerCost` reads
  (grep `classes/`: only druid/warrior/rogue call it; shaman :151 and
  druid :365 mention it in comments). Their guides gate on mana fractions/
  thresholds, never on a cost value.

### 3.3 Frozen tables / evaluator defaults (not reads)

- Warrior pure engine fallbacks `BT_RAGE_COST = 30`, `WW_RAGE_COST = 25`
  (`warrior_guide.lua:469-470`, consumed :1488-1490) and composite-cost
  fallbacks in `classes/warrior.lua:2021-2022`.
- Druid engine defaults: `inputs.maul_cost or 15`, `mangle_cost or 20`,
  `demo_roar_cost or 10`, `lacerate_cost or 15`, `swipe_cost or 20`
  (`druid_guide.lua:1168-1196`); TBC constants `MANGLE_COST_TBC = 40`,
  `SHRED_COST_TBC = 42` (`druid_guide.lua:560-561`).
  **`inputs.shred_cost` is never populated by any gather** (grep: only the
  field list `classes/druid.lua:4446`, consumption :4716, and the Forever
  evaluator default below) — a live-read gap the segment's guide-preview
  phase inherits, noted §7.
- Forever evaluator defaults (never fed by gathers except garrote):
  rogue `garrote_energy_cost or 50`, `shank_cost or 40`,
  `mutilate_cost or 60`, `backstab_cost or 60`, `hemo_cost or 35`,
  `ss_cost or 45` (`forever_guide.lua:1539-1629`; grep confirms no
  `classes/rogue.lua` setter for shank/mutilate/backstab/hemo/ss);
  druid `lacerate_cost or 15`, `maul_cost or 15`, `shred_cost or 60`,
  `claw_cost or 45` (:1677-1768); warrior `hs_cost or 15` (:1004).
- Practice sim costs: frozen `ui.mana_costs` table
  (`practice_ui.lua:7141-7147`, setter :7706) — sim-only, irrelevant to live
  reads (its own comment :7141 records the live feed as "owed").

**Reusable seams for the segment:** `api.GetSpellPowerCost` (value),
`api.get_spell_query` (family query form, `compat.lua:2817`),
`api.IsSpellUsable` (affordability bool, `compat.lua:817`),
`api.UnitCastingSpell` (cast backstop, `compat.lua:1563-1590`),
`api.GetPlayerPower` raw pair (`compat.lua:933`), and the per-class gathers
above (warrior/druid queued costs already live). **New reads needed:** none
for values; selection/sink code in `power_bar.lua` plus a preview producer
(§7 phase ii) that reuses existing slot/gather data.

## 4. DISPLAY SURFACES

- **Power bar (`power_bar.lua`) — THE surface (operator steer).** Structure
  verified: one real StatusBar fill (`frame.fill`, created :613-622,
  `SetMinMaxValues(0,1)`/`SetValue(0)` seed), one FontString parented to the
  fill (:624-637), container on the hand's never-hidden `anchor_frame`
  (:596-607; placement rationale :36-49 — visible in/out of combat, never
  hops). Driver: 0.25 s poll (`PAINT_INTERVAL` :92; `pb.poll` :535-554) +
  events frame (`POWER_EVENTS` :556-563, `register_events` :565-588 with
  `C_EventUtils.IsEventValid` probe). Restricted paint is raw pass-through
  (:366-401, verified current lines; width-secret fallback :299-307).
  It exists during casts by construction (own driver, not hooked to swing
  visibility — synthesis §4 freeze-when-hidden list explicitly excepts
  hunter/power/stance). **Segment slot: a second StatusBar sibling of
  `frame.fill` (§5).**
- **Hunter cast bar (`hunter_ui.lua`)** — exists during casts
  (`read_live_cast` :913-934 excludes Auto Shot; Forever duration-object
  fallback `read_secret_cast` :936-954). Not the chosen surface: it is
  hunter-only and exists only while a cast runs; the operator named the
  power bar. No segment work proposed here.
- **Guide frame (`nextaction_ui.lua`)** — ticks during casts ✓/✗ verified:
  own `OnUpdate` (:449-451) plus bar hook (:946-955), throttled compute
  (:853-944); visibility needs a live swing on MH or ranged
  (`should_show` :472-500, swing test :496) — so during a long cast with no
  live swing it hides. Per-icon slots carry `spell_id`
  (`nextaction_ui.lua:15`; Forever slots built `forever_guide.lua:636-665`
  `spell_id = sp.id`). Role in this design: **producer** of the next-action
  preview (phase ii), not a paint surface.
- **Main HUD (`hud.lua` icon overlays)** — countdown text exists per slot,
  but HUD slots are cooldown faces that hide/show by template/spec
  (synthesis §1); wrong surface for a resource segment. Not proposed.
- **Swing bars (`bars.lua` text rows)** — tick from the bar's own OnUpdate
  and freeze when hidden (synthesis §4); cost-next-to-swing would inherit
  the hidden-freeze. Not proposed.
- **`weave_range` / stance** — range band / form icon; no resource role.
  Not proposed.

## 5. RECOMMENDED RENDER PATH (segment)

### 5.1 Candidates scored

| Candidate | Secret-safe? | Verdict |
|---|---|---|
| (a) **Overlay StatusBar, reverse-fill, raw pass-through** | Yes for values: `SetMinMaxValues(0, maxRaw)` + `SetValue(costRaw)` are the documented AllowedWhenTainted BarValue sinks (§2). Geometry is widget/anchor-computed, zero Lua arithmetic on values | **RECOMMENDED** (§5.2) |
| (b) Segmented multi-StatusBar strips (one bar per cost chunk/current chunk) | No: strip widths need Lua fractions of secret values | Killed |
| (c) Texture + `SetTexCoord`/width fraction (incl. Blizzard `StatusBarOverlaySegmentMixin:UpdateFillPosition`, `StatusBarOverlaySegment.lua:58-91`: `segmentSize = (fillValue/maxValue)*barWidth` :80) | No under secret max/cost: `:80` arithmetic + `SetWidth` on tainted code throws; also `fillValue == 0` test :61 | Killed for Forever; classic-only convenience, not worth a second path |
| (d) Blizzard PRD shape: subtract cost from displayed value in Lua (`Blizzard_PersonalResourceDisplay.lua:692`) + texture segment (:706) | No: subtraction + division on possibly-secret `UnitPower`/max | Killed; cite only as semantic precedent (segment = the part about to be consumed) |

### 5.2 Geometry (candidate a, specified)

New sibling `frame.costseg` = `CreateFrame("StatusBar", …, frame)`:

- **Size:** plain numbers only — `pb.fill_dimensions(width, height)`
  (`power_bar.lua:213-225`) already returns the track size from the
  secret-guarded layout width (`power_bar.lua:299-307`); resize costseg in
  the same layout pass that resizes `frame.fill` (:320-326).
- **Fill style:** `SetStatusBarTexture(pb.STATUS_BAR_TEXTURE)` (same flat
  texture, :98), `SetReverseFill(true)` once at init (bool constant;
  `SimpleStatusBarAPIDocumentation.lua:262-270`), `SetValue(x, "Immediate")`
  (interpolation arg is `NeverSecret`, default `"Immediate"`, :363 — no
  animated drain lag on a 0.25 s poll).
- **Anchors (the position trick):** `TOPRIGHT`/`BOTTOMRIGHT` anchored to
  the **base fill texture's** `TOPRIGHT`/`BOTTOMRIGHT` with zero offsets,
  width = track width. Reverse fill then paints the rightmost
  `cost/max` fraction of the costseg frame, i.e. exactly the interval
  `[current − cost, current]` on the track — end-of-current position,
  correct width, **no Lua number ever computed from a possibly-secret
  value**. Precedent for texture-edge anchoring on this branch:
  PRD `SetupPowerBar` anchors its prediction bar to
  `statusBarTexture` `TOPRIGHT`/`BOTTOMRIGHT`
  (`Blizzard_PersonalResourceDisplay.lua:499-502`), and
  `StatusBarOverlaySegmentMixin` anchors its FillMask the same way
  (`StatusBarOverlaySegment.lua:73-76`). Our difference: width is fixed
  (plain track width) and the fraction is chosen by the widget via
  MinMax/Value instead of `SetWidth((fill/max)*w)`.
- **Overflow:** when `cost > current` (unaffordable preview) the segment
  would extend left of the track. `frame:SetClipsChildren(true)` once at
  init (bool constant; `SimpleFrameAPIDocumentation.lua:1218-1226`,
  `AllowedWhenUntainted`) clips it at the container edge — visually the
  whole current fill turns segment-coloured, which is the desired
  "not enough" read (§5.4). Text (child of fill, centred) and bg are inside
  bounds, unaffected.
- **Draw order:** raise costseg's status-bar texture one sublevel above the
  fill texture, copying
  `StatusBarOverlaySegmentMixin:Initialize`
  (`StatusBarOverlaySegment.lua:33-34`: `barLayer, barSubLevel =
  statusBarTexture:GetDrawLayer()`, then `+1`). Text already draws above
  (child-frame rule, `power_bar.lua:624-626`).
- **Fallback geometry (R2)** if probe P-geo (§8) fails (texture-anchor
  refuses/taints under secret): anchor costseg `RIGHT` to the **track's**
  right edge instead (static, plain geometry). Segment width stays correct;
  position sits at max-end rather than end-of-current. Strictly worse
  semantics, zero anchor-secret risk. Decision point for the builder after
  the probe, not now.

### 5.3 Entry selection (per paint, all guards fail-closed)

Inputs: active spell query (cast §6 or preview §7), `state.power_type`
(plain, §2), raw `state.max_value` from the same `pb.resolve` tick
(`power_bar.lua:470`, restricted or not — the sink accepts both).

1. `costs = pcall(api.GetSpellPowerCost, query)` — nil/non-table → hide.
2. Iterate entries; skip an entry when **any** guard fails:
   `is_secret(info.type)` → skip; `info.type ~= power_type` → skip
   (the WA type-match, §1.3 — this is also what excludes Rip's
   COMBO_POINTS entry from a cat-druid energy bar, §6);
   `is_secret(info.requiredAuraID)` or `is_secret(info.hasRequiredAura)`
   → skip entry; `requiredAuraID` present (non-nil after the
   `== nil`-only test, which is legal on secrets in-tree doctrine) **and**
   `hasRequiredAura == false` → skip (cost does not apply in the current
   form/spec). Never truthiness-test or `==`-compare a value before its
   `is_secret` guard.
3. Value choice — **full `cost`, not `minCost`** (operator steer): for
   flat primary-resource entries the two are equal; where they differ on
   the primary type the segment must show what the cast will actually
   consume. Caveat recorded: finishing moves whose *primary* entry is
   combo points never reach here (primary type is energy/mana/rage/focus —
   `UnitPowerType` never returns combo points as the bar type), so the
   `cost=5/minCost=1` combo semantics stay out of the segment by the type
   match in step 2.
4. Paint mode:
   - **Flat mode (default):** repeat every tick while active (values may be
     opaque — no latch compare, mirroring `power_bar.lua:367-371`):
     `costseg:SetMinMaxValues(0, state.max_value)`;
     `costseg:SetValue(info.cost)` — **raw pass-through, no arithmetic, no
     format, no compare on `info.cost`**.
   - **Percent mode:** only when cost is provably plain-zero —
     `not is_secret(info.cost) and info.cost == 0` — and
     `not is_secret(info.costPercent) and info.costPercent > 0`:
     `SetMinMaxValues(0, 100)` + `SetValue(info.costPercent)`. The widget
     computes `pct/100` of width — **max is not touched at all**, so percent
     mode is secret-proof even if max is secret. Mixed flat+percent spells
     (both > 0) paint flat only in v1 (understates; flagged §8).
   - **Channel drain (`costPerSec`-only entries):** hide in v1. A
     per-second drain has no single width until duration is known; showing
     `costPerSec` as a one-shot fraction would lie. (Hurricane/Volley-class
     channels: deferred, §7 P3.)
5. No entry / no trigger → `costseg:Hide()` and reset its latch state in
   `hide()` (`power_bar.lua:274-288` gains the costseg fields).

### 5.4 Affordability colouring

Tinting by "can afford" needs `current >= cost` — forbidden in Lua on
secrets, and **not needed**: `api.IsSpellUsable(query)` returns
`(isUsable, insufficientPower)` (`compat.lua:817-828`; docs §2 — no
`SecretWhen*`, and the wrapper already maps a secret answer to
`(nil, nil)`). Colour rule (plain bools only; nil = unknown = default):

- insufficientPower == true → **warning colour** (e.g. dark red/grey —
  builder picks from existing palette discipline `power_bar.lua:110-117`;
  segment also overflows-clips per §5.2, reinforcing the read);
- otherwise → **consume/ghost colour**: a lightened/drained variant of the
  power colour (matches `POWERBAR_PREDICTION_COLOR` precedent,
  `Blizzard_PersonalResourceDisplay.lua:546-552`).

Trade-off stated: while *casting*, insufficientPower is normally false
(the cast already started) so tint is inert — the tint does real work only
for next-action preview (§7 phase ii), where it distinguishes "will
consume" from "cannot afford". If a future build guards `IsSpellUsable`
returns secret, the wrapper's nil = default-colour degrade keeps the
segment painting untinted. No design fork needed.

### 5.5 Classic side

Identical code path: values plain (`compat.lua:932`), `is_secret` is the
no-op fallback (`compat.lua:173`), percent/flat comparisons all legal.
Family matrix for the feature: FOREVER (C_Spell form via compat),
ERA/TBC/WRATH (legacy global preferred at `compat.lua:838`, plain),
RETAIL (C_Spell form documented same shape; power bar is family-generic —
not a target, harmless if painted).

## 6. WHILE-CASTING TRIGGER + PER-CLASS COVERAGE

### 6.1 Trigger plumbing (exists, needs one registration)

`main.lua` already registers the lifecycle and dispatches
`ST:UNIT_SPELLCAST_START(event, unit_id, cast_guid, spell_id)`
(`main.lua:975` registration; handler :3011-3028, player-gated
`arm_ranged_shot_reset_guard` :3025-3027; STOP/FAILED/INTERRUPTED/
CHANNEL siblings :3037-3060+). Power bar adds its **own** registration on
its events frame (pattern `power_bar.lua:565-588`, `IsEventValid`-gated):
START/CHANNEL_START with `unit == "player"` and not
`is_secret(spell_id)` → latch `pb.cast_query = spell_id`; STOP/SUCCEEDED/
FAILED/INTERRUPTED/CHANNEL_STOP → clear. Backstop in `pb.resolve`: poll
`api.UnitCastingSpell("player")` (`compat.lua:1563-1590` — folds
cast-then-channel, secret payload → nil :1529-1534) so a missed event
self-heals within one 0.25 s tick; the event latch wins when present.
Either source secret → no segment (fail-closed, §2).

### 6.2 Coverage table (mechanism per spell group)

| Class (primary) | Cast-time → phase i (while casting) | Queued on-next-swing → phase ii-a | Instant → phase ii-b (next-action) |
|---|---|---|---|
| Warrior (rage) | Slam (Forever action `"slam"`, `forever_guide.lua:1042`; cast-time nature on Forever UNVERIFIED, mechanism covers either case) | Heroic Strike / Cleave (`classes/warrior.lua:1400,1431` queue set; costs gathered :4270-4273) | BT/WW/MS/Execute/SS… (`forever_guide.lua:965-1117`) |
| Rogue (energy) | none in rotation (all instant) | n/a | Builders/finishers (`forever_guide.lua:1531-1630`); only Garrote cost is live-gathered (`classes/rogue.lua:1318`), rest are evaluator defaults (§3.3) — segment reads the API live, so it is *more* accurate than the evaluator default |
| Druid (rage bear / energy cat) | Balance casts Wrath/Starfire/Hurricane/Moonfire (`forever_guide.lua:1790-1806`) + heals | Maul (`classes/druid.lua:710` queue; `maul_cost` live :2878) | Shred/Claw/Rake/Rip/Bite/TF (`forever_guide.lua:1699-1769`). **Rip multi-resource:** energy entry (30/30 in the circulated example) selected by type-match; combo entry excluded (§5.3 step 3). DB2 name/id spot-check: wago `SpellName` build 1.60.1.71346 confirms `1079,Rip`, `6807,Maul`, `5221,Shred`, `11290,Garrote`, `403,Lightning Bolt`, `10605,Chain Lightning` (fetched CSV, grep-verbatim) |
| Shaman (mana) | Lightning Bolt / Chain Lightning / Lava Burst / heals (`chain_lightning` action `forever_guide.lua:1859`; LB via weave casts) | n/a | Shocks, Stormstrike, totems, shields (`forever_guide.lua:1843-1936`) — all instant; phase i segment shows only during their (non-schema) casts, i.e. previews carry this class |
| Paladin (mana) | Heals; Consecration (`"consecration"` `forever_guide.lua:1195` — cast-ness on Forever UNVERIFIED); Exorcism (same flag) | n/a | Seals/Judgement/Holy Shock instant (`forever_guide.lua:1178-1342`) |
| Hunter (focus Forever / mana classic) | Aimed/Sniper (`"aimed"`/`"sniper"` `forever_guide.lua:1469-1472`); Steady on classic; trap placement cast-ness UNVERIFIED | Raptor Strike next-swing queue state exists (`classes/hunter.lua:1317-1335`, tint :1796; Mongoose coverage to audit — token shown is raptor ids) | Arcane/Multi/Serpent/Mark instant (`forever_guide.lua:1445-1464`) |

Cast-ness flags marked UNVERIFIED are **not** design blockers: the segment
keys off the client's own cast events, never off a hardcoded cast table.
If a spell turns out instant on Forever, phase ii-b covers it; if cast,
phase i does. No spell table is authored for this feature.

## 7. RANKED BUILD PLAN (power-bar segment first)

**Phase i — [M] Casting segment (the operator ask, minimal viable).**
One surface (`power_bar.lua` costseg §5.2-5.4), one read path
(`api.GetSpellPowerCost` type-matched entry, full `cost`), cast trigger
§6.1 (events + poll backstop), flat mode only + percent fallback,
affordability tint via `api.IsSpellUsable` (inert while casting, correct
by construction), opt-in gate (below). Covers: every cast-time spell of
every class, both families, ≤1 new frame + ~120 lines in one file.
Toggle: new class key (e.g. `power_bar_costseg_enabled`), nil-safe per
standing rule — recommend **`== true` shows** for v1 (ships off until the
§8 geometry probe passes in-client, then the options pass flips the
shipped default and documents it); builder records the choice in the pin
suite. No new compat API, no TOC change (existing file), no config preset
change beyond the key default (orchestrator-owned sequencing per journal
rule `desks/journal.md:2697-2698`).

**Phase ii-a — [S] Queued-ability preview.** Producers already track the
state: warrior HS/Cleave queued (`classes/warrior.lua:1214-1219` consumer,
:4228-4229 gather), druid Maul queued (`classes/druid.lua:2870-2878`),
hunter Raptor queued (`classes/hunter.lua:1317-1335`). Each sets a shared
preview latch (e.g. `st.power_bar_preview = { query = …, }`) from its
existing bar-update hook; power bar resolve consumes cast-latch first,
preview second (§5.3 unchanged). Rank-resolved queries come from the
existing gathers — no new spell tables.

**Phase ii-b — [M] Next-action preview.** Producer in `nextaction_ui.lua`
after evaluate (`ui.update` :921-936 → `display_active`): resolve
`out.action` → slot → `spell_id` (slot shape `nextaction_ui.lua:15`;
Forever slots `forever_guide.lua:636-665` carry primary `spell_id` +
`spell_name`; classic providers carry their own `spell_id`), set the same
preview latch with `api.get_spell_query(spell_name, spell_id)`. Suppressed
while casting (cast latch wins) and on unknown/hold outputs (mirror the
existing unknown suppression in `display_active`). Caveat to pin: slot
`spell_id` is a primary rank — cost may be a lower rank's on laddered
classic spells (builder audits provider tables; queued path ii-a is the
rank-correct route where it exists). Also pin: every Forever evaluator
action resolves to a slot (action keys at `forever_guide.lua:965-1936` vs
`SPELL_KEY_BY_NAME` overrides :423) — a new offline check, since
`druid "bite"`-style overrides exist.

**Phase iii — [L] Polish, only on operator say-so:** channel-drain segment
(`costPerSec` × remaining channel — needs a duration-object or clock read
decision), mixed flat+percent spells, segment on the PRD-style
remaining-after bar, dashboard costing readout (no — numeric readout is
killed, see intro).

**Pins (new suite `tests/power_costseg_state.lua`, run.sh line
orchestrator-owned; mutation proofs per AGENTS rule):**

1. Selection: 2-entry Rip-shaped table (energy 30/30 + combo 5/1) with
   primary=energy → paints 30; primary mismatch everywhere → hidden;
   WA-shape iteration order independence.
2. Aura gate: `requiredAuraID=99, hasRequiredAura=false` → hidden; `true`
   → painted; secret sentinel in either field → hidden, no throw.
3. Raw pass-through identity: recording StatusBar stub asserts
   `SetMinMaxValues(0, maxRaw)` + `SetValue(costRaw)` receive the
   *identical* sentinel values (secret max, secret cost) — the pin that
   proves no Lua arithmetic touched them (mirror
   `tests/secret_guard_state.lua:1594-1596`).
4. Percent mode: cost plain 0 + costPercent 60 → `MinMax(0,100)/Value(60)`;
   cost secret → flat mode forced (no percent compare attempted).
5. Tint: `IsSpellUsable` → `(true,false)` default colour,
   `(false,true)` warning colour, `(nil,nil)` no change (compat degrade).
6. Trigger: START player plain id → active; START other-unit / secret id
   → inactive; STOP clears; CHANNEL_START sets, CHANNEL_STOP clears;
   poll backstop via stubbed `UnitCastingSpell`.
7. Classic plain-number path: same stubs, plain values.
8. Every Forever evaluator action resolves to a guide slot with a
   `spell_id` (phase ii-b precondition, §7); mutation: rename one action
   key → suite fails.
9. Existing suites stay green (`power_bar_state`, `secret_guard_state`,
   `smoke` identity pin) — segment adds no compat change.

## 8. UNVERIFIED items + closing probes (operator in-client, Forever)

Each closes offline-unknowables; none changes the value-path design, all
fail closed (hidden segment / default colour) if the answer is bad.

- **P-geo (geometry, gates phase i default-on):** reverse-fill costseg
  anchored to the fill texture's right edge paints `[current−cost,
  current]` under restricted combat. Probe: enable the segment on Forever,
  cast Lightning Bolt (shaman) / Aimed Shot (hunter) at partial mana/focus;
  confirm segment sits at the end of the current fill, width ≈ cost share,
  no error, no anchor taint in `/st diag`. If it paints at the wrong edge
  or nothing paints → ship fallback geometry R2 (§5.2, track-right anchor).
  Variant to also eyeball: unaffordable preview (phase ii) clips at the
  container edge instead of overflowing.
- **P-cast (cast-id readability):** is the player's `UNIT_SPELLCAST_START`
  spellID / `UnitCastingInfo` secret in Forever combat?
  `/run print(C_Secrets.ShouldUnitSpellCastBeSecret("player"))` in/out of
  combat (predicate registered `SecretPredicateAPIDocumentation.lua:355`),
  plus cast a spell and confirm the segment appears. If secret → phase i
  is inert on Forever (segment still works on classic; phase ii previews,
  sourced from guide/queue state, become the Forever path).
- **P-costfields (field plainness):** in restricted combat,
  `for i,c in ipairs(C_Spell.GetSpellPowerCost(403) or {}) do print(i,
  c.type, c.cost, c.hasRequiredAura, canaccessvalue(c.cost)) end` —
  confirm plain (docs-expected §2). Any secret field → §5.3 guards hide
  that entry; segment degrades per-spell, never throws.
- **P-disc (discount reflection):** does a talent/aura cost reduction
  change the returned `cost`? Known tree-flagged case: TBC Mangle 2pc-T6
  40→35 (`classes/druid.lua:2885-2886`, `druid_guide.lua:560-567` already
  awaits exactly this answer). Probe there or any Forever talent discount
  spell: compare `GetSpellPowerCost` before/after. Segment correctness is
  unaffected either way (renders what the API returns).
- **P-pct (percent spells):** any rotation spell with `cost == 0 and
  costPercent > 0` (or both > 0)? Probe the §6.2 spell set in-client and
  log entries. Determines whether percent mode is load-bearing or dead
  code to drop at build time.
- **P-rank (phase ii-b slot ranks):** classic provider slot `spell_id`s
  are primary ranks (§7 caveat) — builder to audit each provider table
  during phase ii-b; Forever slots are single-rank by construction
  (`forever_guide.lua:636-665`) but spell *variants* (e.g. Slam
  `1240193` vs ladder ids :147) need the in-client name check.

## 9. VERDICT

**FEASIBLE-WITH-PROBE.**

Docs prove the value path end-to-end on origin/forever 1.60.1:
`C_Spell.GetSpellPowerCost` carries **no** `SecretWhen*` predicate
(`SpellDocumentation.lua:535-550`), its `SpellPowerCostInfo` fields carry
none either (`SpellSharedDocumentation.lua:46-59`), the predicate registry
contains no cost predicate at all (`SecretPredicatesDocumentation.lua:60-165`),
and the sinks it must feed — `SetMinMaxValues`/`SetValue` BarValue
pass-through (`SimpleStatusBarAPIDocumentation.lua:229-365`) — are the same
sanctioned sinks the shipped power bar already uses every restricted tick
(`power_bar.lua:366-380`, `compat.lua:933-943`). `IsSpellUsable`'s
affordability bool is likewise predicate-free
(`SpellDocumentation.lua:980-994`) and already wrapper-guarded
(`compat.lua:817-828`). Max/current may be secret
(`UnitDocumentation.lua:2732-2734,2801-2803`) and the design never touches
them in Lua.

What docs do **not** prove, and the named probes above settle in one
in-client session: (P-geo) the reverse-fill texture-anchored geometry
actually paints at end-of-current under restriction — fallback R2
(track-right anchor) is specified if not; (P-cast) the player cast spell id
is readable under Forever combat restriction — if not, phase i is inert
there and the phase-ii preview paths (which never read cast payloads)
carry Forever. Both failure modes are cosmetic-hide, never errors: every
Lua touch of a possibly-secret value sits behind `is_secret` fail-closed
guards (§5.3), mirroring the tree's established consumer-guard discipline
(`tests/secret_guard_state.lua:1590-1596`).

Build order stands: phase i casting segment in `power_bar.lua` (opt-in
until P-geo passes), then ii-a queued previews (HS/Cleave/Maul/Raptor —
state and cost gathers already exist), then ii-b next-action preview via
existing guide slots. Classic side needs no separate path.