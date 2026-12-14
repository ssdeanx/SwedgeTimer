# SwedgeTimer v2.2.8 audit — hunter FULL range band on WoW Forever (2026-12-13)

READ-ONLY lane. No product edits. Question (operator): the hunter ranged check must use
the FULL range band on WoW Forever — diagram zones 0–5 melee, 5–8 deadzone, ~8.5 weave
sweet spot, 8–35 ranged, 41 Hawk Eye band, 45 Sniper Shot band. Plus steer: evaluate the
attached `Libs/LibRangeCheck-3.0/LibRangeCheck-3.0/LibRangeCheck-3.0.lua` (1473 lines,
minor 26) as a possible full-band mechanism, item by item against `origin/forever`.

Every claim below carries `file:line`, `branch:path:line`, or a quoted DB2 row.
Branch = `/home/sam/wow-ui-source` `origin/forever` @ `e52e9b10a` ("1.60.1 (71309)").
DB2 = wago `wowf` **1.60.1.71091** CSVs via shell curl (`db2/SpellRange/csv`,
`db2/Spell/csv`, `db2/SpellName/csv`, `db2/SpellMisc/csv`, `db2/SpellEffect/csv`,
`db2/Talent/csv`); SpellRange CSV for 71309 diffed **byte-identical** to 71091.
In-client runtime behaviour is marked UNVERIFIED wherever docs cannot prove it.

---

## 0. Verdict in one paragraph

The full band is **already computed on exactly one surface** — the hunter_ui left strip
(`hunter_ui.update_range_helper`, `hunter_ui.lua:1511`) feeding
`hunter_window.range_state` (`hunter_window.lua:311`) — and it is **truncated or collapsed
on every other surface**: the weave_range bar caps hunters at 35 yd
(`weave_range.lua:97`) and relabels `sniper_only` as ">35 yd OUT" via
`ui.range_band` (`hunter_ui.lua:1481`); main.lua's range state caps `in_ranged_range`
at 35 (`main.lua:3498`); the Forever guide consumes only a melee/ranged/out band from
that cap (`classes/hunter.lua:2719`) and its Sniper arm has **no producer at all**.
The vendored LibRangeCheck-3.0 copy **cannot** supply the full band even if every
documented blocker were waived: its hunter harm list is `{75 Auto Shot, 2764 Throw}`
(`LibRangeCheck-3.0.lua:209-215`) — no Sniper Shot id anywhere in the file — so its
ladder tops out at whatever `GetSpellInfo(75)` reports. Recommended shape (§4c):
implement the lib's *pattern* locally (runtime-learned spell edges + per-band probes +
min-range composite) through compat seams that already exist in-tree, with **one zone
source** feeding strip, weave bar, and guide.

## 1. Current pipeline (verified in-tree)

### 1.1 Tier 1 — exact yards (`api.UnitDistance`)

`compat.lua:1983-1994` `api.UnitDistance(unit)`:

1. `UnitDistanceSquared` (`compat.lua:1941` local) wins **only** when
   `checkedDistance == true`, the value passes `finite_number` (`compat.lua:1953-1956`)
   and is non-secret (`compat.lua:1985-1989`).
2. Forever-only fallback `position_distance` (`compat.lua:1959-1981`): 2D
   `UnitPosition("player")`↔`UnitPosition(unit)` metric, same-map required, secret
   fields rejected; then `ClosestUnitPosition(UnitCreatureID)` fallback
   (`compat.lua:1969-1977`). Rationale quoted in-tree (`compat.lua:1931-1940`):
   "UnitDistanceSquared is group-only and #noinstance (Warcraft Wiki; the
   checkedDistance bit is false for an attackable enemy)" + Blizzard's tutorial usage
   (`Blizzard_TutorialTutorials.lua:986-987`, branch-verified in §2).

Consumers of tier 1 today:

- `weave_range.lua:702-703` — `plain_number(api.UnitDistance("target"))`, then
  `wr.fill_fraction(distance, 5, far)` / `wr.range_state` with
  `far = wr.far_yards_for("HUNTER")` = **`wr.HUNTER_FAR_YARDS = 35`**
  (`weave_range.lua:97`, accessor `:148`). At 40 yd a hunter sees fill 0 and the word
  OUT (`weave_range.lua:228-229` `yards >= far` ⇒ `"out"`), text "40 yd  OUT" — exact
  yards, wrong band edge.
- `main.lua:3546` `ST:update_range_state` (`main.lua:3519`): `target_distance`,
  `in_melee_range = yards <= 5` (`main.lua:3557`),
  `in_ranged_range = yards <= RF_HUNTER_RANGED_RANGE(35) and not in_melee`
  (`main.lua:3558`, constant `main.lua:3498`). This feeds `ST:get_in_range`
  (`main.lua:422,463`) — including **ranged-bar dimming** — so a Hawk-Eyed hunter at
  38 yd gets the ranged bar dimmed as out-of-range on the exact-yards path itself.
- `hunter_ui.lua:1557` `local yards = api.UnitDistance("target")` inside
  `update_range_helper` — drives deadzone/sweet when present (§1.4).

Whether the position fallback actually answers for an **enemy in an instance** on the
live client is UNVERIFIED offline (HU-43 pattern; probe P1 in §6). `UnitPosition` on
`origin/forever` is documented (`UnitDocumentation.lua:2714-2731`,
`SecretArguments = "AllowedWhenUntainted"` at `:2716`); the *checkedDistance semantics*
for enemy targets are **not in the Forever docs at all** — the doc block
(`UnitDocumentation.lua:1108-1122`) lists only `distance`/`checkedDistance` returns,
no group/instance limits. The group-only+#noinstance limit is Warcraft-Wiki-sourced
(in-tree citation `compat.lua:1933-1934`, `weave_range.lua:83-87`), not branch docs.

### 1.2 Tier 2 — swing band (`C_SwingTimer.IsTargetWithinSwingRange`)

`compat.lua:1999-2021`: hand→enum 0/1/2, pcall, secret/nil ⇒ nil, else strict boolean.
Consumers:

- `weave_range.swing_band()` (`weave_range.lua:395-418`): melee arm true ⇒ `"melee"`;
  ranged arm true ⇒ `"in_range"`; ranged false ⇒ `"out"`; melee false only ⇒
  `"out_melee"`. Labels via `wr.band_label(state, near, far)` (`weave_range.lua:285-305`)
  hardcode the hunter far bound: `"5-35 yd  IN RANGE"` / `">35 yd  OUT"`. The ranged-arm
  yard edge on Forever (weapon range; Hawk Eye interaction) is **not documented** on
  the branch — `IsTargetWithinSwingRange` doc (`SwingTimerDocumentation.lua:23-37`)
  says only "within range of the player's auto attack for the given swing type".
- `hunter_ui.lua:1544-1556`: swing arms are the **first** probes for melee and ranged;
  spell probes run only when the swing arm answers nil.
- `main.lua:441` `get_in_range` native arm + the `PLAYER_SWING_RANGE_UPDATE` cache
  (`main.lua:3629-3636` handler, `SWING_RANGE_CACHE_SECONDS = 0.5` at `main.lua:420`).

### 1.3 Tier 3 — spell-band (the `:419` comment's native spell-range fallback)

`weave_range.spell_band()` (`weave_range.lua:422-485`): (a) `ui.range_band()`
(`hunter_ui.lua:1473-1488`) — collapses strip states `sweet_spot|ranged ⇒ "in_range"`,
`out_of_range|deadzone|sniper_only ⇒ "out"` (`hunter_ui.lua:1481`); (b) else
`ui.spell_range_band()` (`hunter_ui.lua:1490-1509`) — Wing Clip/Raptor melee probe,
Auto Shot ranged probe only, **no Sniper probe**; (c) else a local re-probe of the same
three spells (`weave_range.lua:451-485`). All calls go through `api.IsSpellInRange`
(`compat.lua:1872-1894`): classic global preferred, else `C_Spell.IsSpellInRange`
normalized to 1/0/nil, secret ⇒ nil (unknown). **This tier is where 41/45 dies for the
weave bar**: `sniper_only` (strip purple, 35–45 yd) paints as ">35 yd OUT".

Precedence in the weave poll (`weave_range.lua:702-720`): exact yards → `swing_band()`
→ `spell_band()` → explicit unknown face (`"--"`, `weave_range.lua:736-760` region).
Spell tier is reached only when **both** tier 1 and tier 2 are silent.

### 1.4 hunter_window zones — who computes melee/sweet/ranged/deadzone/sniper today

`hunter_window.range_state(melee, sweet, ranged, deadzone, sniper)`
(`hunter_window.lua:311-331`), priority verbatim in-tree:
`melee > deadzone (only when ranged not true) > sweet (ranged nil-or-true) > ranged >
sniper_only > out_of_range`. Pure function; booleans-as-1/0 accepted
(`probe_is_true`, `hunter_window.lua:302-304`).

The **only** producer of those five inputs is
`ui.update_range_helper` (`hunter_ui.lua:1511-1593`, comment header `:1447-1450`):

| input | source (Forever path) | cite |
|---|---|---|
| `melee` | `api.is_target_in_swing_range("mainhand")`, else Wing Clip `2974`, else Raptor Strike `2973` probes | `hunter_ui.lua:1544-1551` |
| `ranged` | `api.is_target_in_swing_range("ranged")`, else Auto Shot `75` probe | `hunter_ui.lua:1552-1555` |
| `yards` | `api.UnitDistance("target")` (tier 1) | `hunter_ui.lua:1557` |
| `scatter` | Scatter Shot `19503` probe, only when melee not true | `hunter_ui.lua:1558-1560` |
| `sniper` | Sniper `1310687`, fallback `1310786`, **only** when `family=="FOREVER"` and melee/ranged not true | `hunter_ui.lua:1561-1565` |
| `deadzone` | yards present: `5 < yards < 8` **or** (melee false ∧ ranged false ∧ yards < 8.5); else: melee false ∧ ranged false ∧ scatter true | `hunter_ui.lua:1566-1572` |
| `sweet` | yards present: `8 <= yards <= 10`; else: melee false ∧ ranged true ∧ scatter true | `hunter_ui.lua:1566-1572` |

Constants: `RANGE_HELPER_MELEE_RANGE = 5`, `RANGE_HELPER_DEADZONE_MAX = 8`,
`RANGE_HELPER_SWEET_SPOT = 10` (`hunter_ui.lua:75-77`); `SCATTER_SHOT_ID = 19503`
(`:78`); `SNIPER_SHOT_ID = 1310687`, `SNIPER_SHOT_FALLBACK_ID = 1310786` (`:79-80`).
Strip colours incl. `sniper_only` purple (`hunter_ui.lua:107-110`). All-unknown ⇒
`helper_state = nil`, strip hides (`hunter_ui.lua:1574-1580`) — unknown ≠ out here.
The strip tick is guard-isolated per subfeature (`hunter_ui.lua:2720`
`st.guard.run(self, "hunter_ui:range_helper", …)`; also driven after range events from
`main.lua:3625-3628`).

**Diagram vs code (flag):** operator sweet spot "~8.5" vs code sweet zone **[8, 10]**
(`hunter_ui.lua:76-77`; in-tree rationale `:67-74` cites a ~10 yd trade band). The code
zone is wider than the diagram point; whether 8–10 is the intended paint is an
operator call, recorded here, not changed.

### 1.5 Where 35 truncates — complete list

1. `weave_range.lua:97` `HUNTER_FAR_YARDS = 35` → tier-1 fill-zero + OUT word, tier-2/3
   band labels (`weave_range.lua:148-154`, `:285-305`).
2. `main.lua:3498` `RF_HUNTER_RANGED_RANGE = 35` → `in_ranged_range`
   (`main.lua:3558`), `ranged_range_yards()` (`main.lua:3500-3505`), ranged-bar dim via
   `get_in_range` (`main.lua:463`), and the guide's `weave_band` (below).
3. `hunter_ui.lua:1481` `ui.range_band` collapse `sniper_only ⇒ "out"` → weave bar
   tier 3 paints >35 OUT at 35–45 yd.
4. `hunter_ui.lua:1490-1509` `ui.spell_range_band` has no Sniper probe (fallback path
   of tier 3).
5. `classes/hunter.lua:2719-2731` `get_weave_band` knows only
   `melee|ranged|out_of_range|nil` from main's 5/35 flags;
   `forever_guide.lua:1418` `in_melee = weave_band=="melee" or unit_distance<=5` —
   **`inputs.unit_distance` has no producer anywhere in the tree** (grep: only
   `forever_guide.lua:1418` reads it), so the exact-yards arm is dead; the Sniper guide
   arm (`forever_guide.lua:1496`) gates on `inputs.use_sniper_shot`, also with **no
   producer** in `ST.HUNTER.gather_guide_inputs` (`classes/hunter.lua:3509+`);
   `inputs.sniper_range_buff_active` is hardcoded nil with comment "the Forever Sniper
   range buff has no source yet" (`classes/hunter.lua:3928-3944`). Guide inputs do
   carry `target_in_range` from a Steady Shot probe (`classes/hunter.lua:3950-3953`),
   but on Forever there is no Steady id (see §3) and `evaluate_hunter` never reads
   `target_in_range` — range gates in the guide today = `weave_band` only.
6. Off-tree: LibRangeCheck hunter list has no Sniper id (§5).

### 1.6 Display surfaces summary

| surface | zone source today | full band? |
|---|---|---|
| hunter_ui strip | `update_range_helper` → 6 states | **Yes** (incl. `sniper_only`), subject to tier-1 availability for exact deadzone/sweet edges |
| weave_range bar | tier1 exact (cap 35) → swing (5/35) → spell collapse (sniper⇒out) | **No** — 41/45 impossible; 35–45 paints OUT |
| main range state / bar dim | `update_range_state` 5/35 | **No** — 35–45 dims ranged bar |
| guide (`evaluate_hunter`) | `weave_band` melee/ranged/out; sniper arm producer-less | **No** — sniper_only never reaches guide |

## 2. Forever API census (`origin/forever`, branch-cited)

### 2.1 `C_SwingTimer` — complete function list (2 functions, nothing else)

`Interface/AddOns/Blizzard_APIDocumentationGenerated/SwingTimerDocumentation.lua`
(namespace `:5`): functions are exactly `EnableRangeCheck` (`:11`,
`SecretArguments = "AllowedWhenUntainted"` `:13`) and `IsTargetWithinSwingRange`
(`:23`, same annotation `:25`); events `PlayerSwing`/`PLAYER_SWING` (`:43-45`) and
`PlayerSwingRangeUpdate`/`PLAYER_SWING_RANGE_UPDATE` (`:54-56`, payload `checksRange`
`:63`); enum `PlayerSwingType` 0=MainHand/1=OffHand/2=Ranged (`:71-80`).
**No distance/yards query exists in this namespace.** Nil contract verbatim
(`:35`): *"Nil when no range check could be made, for example there is no target, the
target cannot be attacked, or no weapon is equipped for the swing type. Nil must not
be treated as out of range."* Blizzard's own consumer:
`Blizzard_SwingTimer/Blizzard_SwingTimer.lua:403` (`EnableRangeCheck`) and `:421`
(`IsTargetWithinSwingRange`).

### 2.2 `UnitDistanceSquared` / `UnitPosition` / other distance APIs

- No plain `UnitDistance` in Forever docs — only `UnitDistanceSquared`
  (`UnitDocumentation.lua:1108-1122`, `SecretArguments = "AllowedWhenUntainted"` `:1110`;
  returns `distance`+`checkedDistance`, both non-nilable). **No `SecretWhen*`, no
  instance/group annotation in the doc block.** `checkedDistance` semantics for enemy
  targets are therefore not branch-documented (in-tree wiki citation stands as the only
 limit source, `compat.lua:1933-1934`).
- Only Blizzard caller on branch: `Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:1069`
  `local distance, checkedDistance = UnitDistanceSquared(frame.displayedUnit)` — trusts
  the reading only `if (checkedDistance)` (`:1071-1077`), party/raid frame code.
- `UnitPosition` (`UnitDocumentation.lua:2714-2731`,
  `SecretArguments = "AllowedWhenUntainted"` `:2716`; returns x/y/z/mapID, all
  non-nilable). Blizzard target usage:
  `Blizzard_NewPlayerExperience/Blizzard_TutorialTutorials.lua:986-987`
  (`UnitPosition("target")` + `CalculateDistanceSq`) — the precedent compat's fallback
  cites (`compat.lua:1935-1938`).
- Event `UNIT_DISTANCE_CHECK_UPDATE` (`UnitDocumentation.lua:4245-4255`) has
  `SecretPayloads = true` (`:4248`) — payload secret-class; not a usable exact source.
- Grep of all Forever `Blizzard_APIDocumentationGenerated/*.lua` for
  `DistanceSq|GetDistance`: only `UnitDistanceSquared`, quest
  `GetDistanceSqToQuest` (`QuestLogDocumentation.lua:159`), loot
  `GetWorldLootObjectDistanceSquared` (`WorldLootObjectDocumentation.lua:27`),
  commentator `GetDistanceBeforeForcedHorizontalConvergence`
  (`CommentatorFrameDocumentation.lua:332`), and `C_Navigation.GetDistance`
  (`InGameNavigationDocumentation.lua:11-19`, `RequiresPlayerPositionAccess = true`,
  **no unit argument** — navigation waypoint distance, not a unit-distance API).
  **There is no other exact unit-distance API on Forever.** `CalculateDistanceSq` is a
  plain math helper (`Blizzard_SharedXMLBase/MathUtil.lua:95`), already mirrored by
  compat's inline dx/dy.

### 2.3 `C_Spell.IsSpellInRange` — annotation, secrecy, HU-24 status on Forever

`SpellDocumentation.lua:948-963` (namespace `C_Spell`, `:5`):
`SecretArguments = "AllowedWhenTainted"` (`:950`); documentation `:951` *"Returns true
if the current target is within range of the spell; False if out of range; Nil if range
check was invalid"*; return `inRange` nilable `:961` *"May be nil if the range check
was invalid, ie due to unknown/invalid spell, missing/invalid target, etc"*. **No
`HasRestrictions`, no `SecretWhen*` field in the block** (contrast
`CancelAutoRepeatSpell` `HasRestrictions = true` at `:13`). Branch caller evidence:
`Blizzard_GamepadActionBars/TargetActionBars/HostileTargetingActionBar.lua:152`
`local inRange = C_Spell.IsSpellInRange(self.rangedSpellID)` in ordinary (non-secure)
action-bar Lua, result consumed as `inRange ~= nil, inRange` tri-state (`:153`).

HU-24 verdict update for Forever: the anniversary-era caution ("Blizzard caller proves
existence, not tainted-addon safety", `hands-up.md` HU-24) is **materially weaker on
Forever** — `AllowedWhenTainted` is the strongest annotation form in these docs for
"tainted code may call", and no restrictions are declared. This matches how the tree
already treats it (compat normalizes secret⇒nil, `compat.lua:1872-1894`; per-subfeature
guard bounds throws, `hunter_ui.lua:2720`). Still **UNVERIFIED in-client** (no
`ADDON_ACTION_BLOCKED` evidence either way on Forever; probe P4, §6) — HU-24 itself
stays open as an operator question; this audit does not close it.

Related Forever-native spell-range machinery (unused by the tree today):
`C_Spell.EnableSpellRangeCheck` (`SpellDocumentation.lua:62-75`,
`AllowedWhenUntainted` `:64`) + event `SPELL_RANGE_CHECK_UPDATE` (`:1129-1140`,
`checksRange` payload `:1138`) — a per-spell push version of the same probe.
`C_Spell.GetSpellInfo` (`:416-431`, `AllowedWhenTainted` `:419`) returns the
`SpellInfo` structure whose fields include `minRange`/`maxRange` (`:1191-1192`) —
runtime edge learning is already exposed through compat
(`compat.lua:193,207,214`: name, nil, icon, castTime, **minRange, maxRange**, spellID).

## 3. DB2 truth — Forever band edges (wago wowf 1.60.1.71091)

SpellRange rows quoted verbatim from `SpellRange.csv` (71091 ≡ 71309, diff-verified):

```
2,"Combat Range",Combat,1,0,0,5,5
11,"Shorter Range",Shorter,0,0,0,15,15
35,"Medium-Long Range",Medium-Long,0,0,0,35,35
36,"Longer Range",Longer,0,0,0,45,45
114,"Hunter Range",Hunter,0,8,8,35,35
582,"Longer Range (Hunter)",Longer,0,8,8,45,45
```

Spell→range joins (`SpellMisc.csv` `RangeIndex` by `SpellID`, names from
`SpellName.csv`):

| spell (Forever ids) | RangeIndex | band |
|---|---|---|
| Auto Shot 75 (also 413446) | 114 Hunter Range | **8–35** |
| Sniper Shot 1310687 / 1310785 / 1310786 | 582 Longer Range (Hunter) | **8–45** |
| Aimed Shot 19434 | 114 | 8–35 |
| Multi-Shot 2643 | 114 | 8–35 |
| Arcane Shot 3044 (…14287) | 114 | 8–35 |
| Serpent Sting 1978 | 114 | 8–35 |
| Scatter Shot 19503 (also 1324499) | 11 Shorter | **0–15** |
| Raptor Strike 2973 / Mongoose Bite 1495 / Wing Clip 2974 (1310180) | 2 Combat | **0–5** |
| Steady Shot 437123 | 114 | 8–35 (but see note) |

Notes: sim/debug ids `1236188` (Aimed) / `1236190` (Multi) / `425728` (Serpent) carry
RangeIndex 6 Vision 0–100 — not learnable player spells; ignore. `409957` "Steady Shot"
is Self Only (RangeIndex 1) — the Forever Steady question is out of scope here except
that `classes/hunter.lua:3952`'s Steady probe token will typically be nil on Forever.

**True band edges (operator diagram vs DB2):**

- **Melee 0–5** — RangeIndex 2. ✔ diagram.
- **Deadzone 5–8** — not a spell band: it is the gap between Combat max 5 and Hunter
  Range **min 8**. Auto Shot/Aimed/Multi/Arcane/Sniper all share minRange 8, so no
  shot fires in (5, 8). ✔ diagram ("5–8 deadzone").
- **Sweet spot ~8.5** — DB2 has no 8.5 edge; code paints [8,10] (§1.4 flag stands).
- **Ranged 8–35** — RangeIndex 114. ✔ diagram.
- **Hawk Eye 41** — Talent row `1352` (TabID 363, Tier 2, Col 3), ranks
  `19498/19499/19500` (`Talent.csv`); description (19498): *"Increases the range of
  your ranged weapons by $s1 yards."*; rank-1 effect (`SpellEffect.csv` ID 696439):
  `Effect=6 (APPLY_AURA), EffectAura=107, EffectBasePointsF=6, EffectMiscValue_0=5`.
  **The total yards at 3/3 cannot be read off DB2**: ranks 19499/19500 have **no
  SpellEffect and no SpellMisc rows** in 71091. Diagram "41" (=35+6) is consistent
  with `BasePointsF=6` being yards at *some* rank, but whether 3/3 = +6 total or
  rank-1 = +6 is UNVERIFIED — probe P2 (§6). Also UNVERIFIED: whether the aura extends
  **spell** ranges (Auto Shot probe at 36–44 yd) or weapon auto-attack only; the
  description says "ranged weapons". Untallented hunters cap at 35 per DB2 (no other
  range modifier found in the joined rows).
- **Sniper 45** — RangeIndex 582 **8–45 fixed** for all three Forever Sniper ids; no
  talent row gates the spell ids themselves in these tables. ✔ diagram ("45 fixed").
  Sniper probe truthiness therefore discriminates exactly the 35+(H)..45 band.

## 4. Options ranked

Tier honesty baseline: **exact yards** (tier 1, when it answers) > **spell-probe
ladder** (per-band truth, no invented yards) > **swing band** (≤5 / weapon-range /
>weapon-range only) > **unknown** (never rendered as out).

### 4a. Tier-1 exact yards — zones already consume it where it answers; surfaces disagree

`hunter_ui.update_range_helper` already derives deadzone/sweet from exact yards when
present (`hunter_ui.lua:1566-1570`) and the Sniper probe still runs on top
(`hunter_ui.lua:1561-1565`) — so on the strip, exact yards + probes already compose to
the full band. The truncation is downstream: weave tier 1 caps display at far=35
(§1.5.1), main caps flags at 35 (§1.5.2). Wiring exact yards → zones is therefore
**not new probe work**; it is removing the two 35 caps and letting the one zone source
(§4c) own the band word. Caveat: tier-1 availability for enemy/instance targets on
Forever remains UNVERIFIED (probe P1) — the ladder below must not depend on it.

### 4b. Spell-probe ladder — per-band probes and their Forever verdicts

All probes via `api.IsSpellInRange` → `C_Spell.IsSpellInRange` on Forever
(`compat.lua:1872-1894`; annotation §2.3: `AllowedWhenTainted`, tri-state nil).
Per-probe guard requirement: keep the existing per-subfeature isolation
(`hunter_ui.lua:2720`, `main.lua:3628` guard sites; weave poll quarantine
`weave_range.lua:681+` region) — a throwing probe degrades that surface only.

| probe | spell (RangeIndex) | true ⇒ | false + neighbours ⇒ |
|---|---|---|---|
| melee | Wing Clip 2974 / Raptor 2973 (0–5), or swing mainhand | ≤5 melee | — |
| scatter | Scatter Shot 19503 (0–15) | ≤15 | false ∧ melee false ⇒ >15 |
| auto | Auto Shot 75 (8–35+H?) | 8..35(+H) ranged/sweet | false ∧ scatter true ∧ melee false ⇒ deadzone (5,8); false ∧ scatter false ⇒ >15 |
| sniper | Sniper 1310687/1310786 (8–45) | auto false ∧ sniper true ⇒ (35+H)..45 sniper_only | both false ⇒ >45 out |

Unknown-spell caveat (doc `:961`): an unlearned spell id answers nil, and nil must
render **unknown**, never out — the ladder is only as good as spell knowledge, which is
why edge learning (below) and the swing/exact fallbacks stay in the chain.
Hawk Eye handling: do **not** hardcode 41. Learn the Auto Shot edge at runtime via
`api.GetSpellInfo(75)` maxRange (`compat.lua:207`) — if the client folds the talent
aura into maxRange, the ladder edge follows the talent automatically; if it does not
(probe P2), the honest probe edge is still whatever `IsSpellInRange(75)` answers at
36–44 yd, and the *label* must say the learned edge, not 35 or 41 by assumption.

### 4c. RECOMMENDED primary shape (local ladder, one zone source) + fallback chain

**One zone source.** Promote the computation now living in
`ui.update_range_helper` (`hunter_ui.lua:1544-1593`) into a single producer
(e.g. `st.hunter_window.range_zones(...)` pure core in `hunter_window.lua` beside
`range_state:311`, with the probe gathering in hunter_ui), publishing one state
(`melee|deadzone|sweet_spot|ranged|sniper_only|out_of_range|nil-unknown`) that **all
three surfaces consume**: strip (today), weave bar tier 3 (replace the
`ui.range_band` collapse at `hunter_ui.lua:1481`), and guide
(`get_weave_band` extension feeding `forever_guide.evaluate_hunter`, plus a real
`use_sniper_shot`/sniper-band producer to replace the dead arms at
`forever_guide.lua:1418,1496`).

Fallback chain for the shared zone (per surface, first answer wins, unknowns fall
through — never sideways into "out"):

1. **Exact yards** (`api.UnitDistance`, tier 1) → zones by DB2 edges
   (5 / 8 / 35 / learned-auto-edge / 45). Honest even past 45 ("NN yd  OUT").
2. **Spell-probe ladder** (§4b) → zones; labels use learned edges
   (`GetSpellInfo` min/max) and band words only, no invented yards between edges.
3. **Swing band** (`C_SwingTimer`, tier 2) → only ≤5 / weapon-range / beyond claims;
   label must not print "35" unless the learned edge says 35.
4. **Unknown face** (`"--"`, existing B-5 behaviour).

Files/functions to change (build lane, not this audit):

- `hunter_window.lua` — pure `range_zones` truth table (pin: §6 P-table).
- `hunter_ui.lua` — producer refactor: gather probes once
  (`hunter_ui.lua:1544-1572` block), publish `ui.zone_state`; delete the
  `ui.range_band` collapse semantics (`:1473-1488`) in favour of the shared state;
  keep strip colours (`:107-110`).
- `weave_range.lua` — tier 3 consumes shared zone verbatim (sniper_only stops
  collapsing to "out"); `far_yards_for`/`HUNTER_FAR_YARDS` (`:97,148`) replaced by the
  learned edge for fill/labels; `band_label` (`:285`) gains sniper/deadzone faces.
- `main.lua` — `RF_HUNTER_RANGED_RANGE` (`:3498`) stops being the hunter truth:
  `in_ranged_range` becomes "inside learned auto edge", with a separate
  `in_sniper_range`-class flag for 35+H..45 so bar dimming stops at the true edge.
- `classes/hunter.lua` — `get_weave_band` (`:2719`) extended to the six states;
  `gather_guide_inputs` publishes real `use_sniper_shot` (spell known ∧ learned edge
  logic) and `unit_distance` (from `self.target_distance`) or the guide arms keep
  reading nil forever — pick one and pin it.
- `forever_guide.lua` — `evaluate_hunter` (`:1363`): sniper arm (`:1496`) consumes the
  shared zone; `in_melee` (`:1418`) stops depending on the producer-less
  `unit_distance` input.

Pin outlines (operator validation owner; mutation-proof per house rule):

- **Zone truth table per tier** (exact/swing/probe/unknown × yards in
  {3, 6, 8.5, 20, 38, 44, 50} × probe vectors) against `range_zones` — each cell
  mutated once on a `/tmp/opencode` copy (e.g. sniper edge 45→35 must fail the 44-yd
  cell; deadzone conjunction flipped must fail).
- **Collapse regression pin**: weave tier 3 with strip state `sniper_only` must paint
  the sniper face, never ">35 yd OUT" (kills `hunter_ui.lua:1481` semantics).
- **Unknown pin**: all-nil probes ⇒ nil zone on all three surfaces; spell-probe nil
  (unlearned) never yields `out_of_range`.
- **Edge-learning pin**: fake `GetSpellInfo(75)` maxRange 41 ⇒ labels/fill edge 41;
  maxRange 35 ⇒ 35 (proves no hardcoded 41).
- Existing pins to update deliberately: `tests/weave_range_state.lua:81`
  (HUNTER_FAR_YARDS == 35), `tests/hunter_window_state.lua:330-357` (range_state),
  `tests/hunter_state.lua:2740-2742` (sniper_only paints purple).

### 4d. What swing-band-only honesty looks like (fallback floor)

If only tier 2 answers: melee arm true ⇒ "<=5 yd MELEE"; ranged arm true ⇒
"in weapon range" (no yard number unless learned); ranged false ⇒ "beyond weapon
range" — **not** ">35 yd OUT" and not ">45 yd OUT": the swing check cannot see Hawk
Eye beyond weapon range nor Sniper's 45. The current `">35 yd OUT"` label
(`weave_range.lua:293-295`, `main.lua:3498` provenance) overclaims on Forever whenever
Hawk Eye or Sniper applies.

## 5. LibRangeCheck-3.0 (attached copy) — mechanism, Forever blockers, verdict

File: `Libs/LibRangeCheck-3.0/LibRangeCheck-3.0/LibRangeCheck-3.0.lua`, 1473 lines,
`MINOR_VERSION = 26` (`:44`). On disk untracked in this tree (excluded from the
Dec-13 commit per `desks/journal.md`); **not** in `SwedgeTimer.toc` today.

### 5.1 How this copy answers range (mechanism trace)

- **Range learning**: `getSpellData(sid)` (`:680-684`) reads
  `GetSpellInfo(sid)` → shim (`:107-117`) maps `C_Spell.GetSpellInfo` fields
  `minRange/maxRange` on modern clients; `fixRange` rounds (`:675-679`). Spellbook
  position found by name scan `findSpellIdx` (`:646-669`): modern path returns
  **spellID** (`C_SpellBook.GetSpellBookItemInfo`, `:657`), classic path returns book
  index (`:662`). Edges are thus runtime-learned per spell — talent effects are
  reflected **iff** the client's `GetSpellInfo.maxRange` folds them (UNVERIFIED on
  Forever, probe P2).
- **Checker factories**: spell (`:586-594`, true only when
  `IsSpellBookItemInRange(...) == 1`; shim `:79-88` falls back to
  `C_Spell.IsSpellInRange`), item (`:595-606`, `C_Item.IsItemInRange(item, unit) or nil`
  `:602`), interact (`:608-619`, `CheckInteractDistance(unit, index) and true or false`
  `:615`). Item/interact checkers return nil under
  `InCombatLockdownRestriction` (`:56`, enemy units in combat).
- **Min-range composite**: spells with `minRange > 0` (Auto Shot!) get
  `getCheckerForSpellWithMinRange` (`:699-718`): true when the spell is in range, else
  `(true, true)` when a shorter minRange==0 checker from the same spell list (or an
  interact checker) answers — the 2nd return carries "below min range but inside the
  next band". **But `GetRange`'s binary search ignores the 2nd return** (§5.1 next),
  so deadzone discrimination is lost in `GetRange` even in the lib's own terms.
- **List construction** `createCheckerList` (`:740-792`): item checkers added first,
  interact checkers **only if the result is still empty** (`:756-760`), spell checkers
  appended regardless; `addChecker` (`:721-739`) dedupes by **exact range, first wins**
  (an item at range X blocks a spell at range X) and sorts descending.
- **`GetRange`** (`:1244-1255`) → `getCachedRange` (GUID-keyed cache, `:868-890`;
  `UnitGUID(unit)` unguarded concat `:872-873`) → `getRange` (`:825-865`, unit-class
  dispatch: dead/pet/friend/harm/misc lists) →
  `getRangeWithCheckerList` (`:806-823`): binary search treating truthy = "inside this
  band or nearer", returning `(0, max)`, `(min, nil)`, or `(lo.range, lo-1.range)`.
  **Accuracy claim is banded estimates between ascending spell/item ranges — never
  exact yards.** Empty list ⇒ `(nil, nil)` (`:812-813`); otherwise nil probe answers
  are indistinguishable from out-of-range (spell checker returns nil for both,
  `:587-590`), so **unknown is conflated with far** whenever any checker exists.
- **Hunter content** (`:209-215`): `HarmSpells.HUNTER = {75}` (comment "Auto Shot
  (40 yards)" — retail scaling assumed) plus `2764 Throw` when `not isRetail`. **No
  Sniper Shot id (1310687/1310785/1310786), no Aimed/Multi/Arcane/Scatter, anywhere in
  the file** (grep-verified). Capability ceiling on Forever, best case: edges at
  Throw 30 / Auto Shot learned-max. **35/41/45 discrimination is impossible with this
  copy's lists** — the 41 requires Hawk Eye to fold into `GetSpellInfo(75).maxRange`
  (unproven) and the 45 requires a Sniper checker that does not exist here.
- **Refresh**: `lib:init` rebuilds lists (`:1043-1075`); triggers are event handlers
  dispatched by name in `OnEvent` (`:1261-1265` `self[event]`): `LEARNED_SPELL_IN_TAB`
  (`:1267`), `CHARACTER_POINTS_CHANGED` (`:1271`), `PLAYER_TALENT_UPDATE` (`:1275`),
  `SPELLS_CHANGED` (`:1279`), `UNIT_AURA` (`:1295-1299`, aura-check reschedule),
  `CVAR_UPDATE` (`:1283`).
- **`lib.MeleeRange = 2`** (`:161`, exported `:1018`); range-0 spells map to it
  (`:768`). Our melee truth is 5 yd (DB2 RangeIndex 2, swing arm) — the lib's 2-yd
  "melee" band would mislabel 2–5 yd combat range.

### 5.2 Forever blockers, item by item (re-verified on `origin/forever`)

- **B1 — `LEARNED_SPELL_IN_TAB` renamed (BLOCKER).** `activate()` registers it
  unconditionally (`:1408`). On Forever the event is
  `LEARNED_SPELL_IN_SKILL_LINE` (`SpellBookDocumentation.lua:848-858`, payload
  spellID/skillLineIndex); the deprecation guide states the rename verbatim:
  `Blizzard_Deprecated/11_0_0_SpellBookAPITransitionGuide.lua:150`
  *"LearnedSpellInTab / LEARNED_SPELL_IN_TAB = LearnedSpellInSkillLine /
  LEARNED_SPELL_IN_SKILL_LINE"*. Branch-wide grep finds the old name **only** in that
  comment. Double failure: (i) `RegisterEvent` of a nonexistent event on Forever —
  error vs silent is **UNVERIFIED from docs** (probe P5); (ii) even if registration
  were tolerated, `OnEvent` dispatches on the *new* event name, which has no matching
  method (`lib.LEARNED_SPELL_IN_SKILL_LINE` does not exist) — spellbook-learn refresh
  is dead either way.
- **B2 — family gates exclude Forever (BLOCKER for talent refresh).**
  `isRetail = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` (`:52`); Forever is
  `WOW_PROJECT_CAMELOT` (18, per AGENTS.md cross-engine note), so `isRetail/isEra/
  isCata` are **all false** on Forever. Consequences: `PLAYER_TALENT_UPDATE` registered
  only `if isRetail or isCata` (`:1416-1418`) — **never on Forever**, so Hawk Eye rank
  changes never rebuild checker edges; `CVAR_UPDATE` era/cata-only (`:1412-1414`);
  Throw added to hunter list (`:211-213`). Remaining triggers: `SPELLS_CHANGED`
  (exists, `SpellBookDocumentation.lua:968`) and `CHARACTER_POINTS_CHANGED` (exists,
  `PaperDollInfoDocumentation.lua:297`) — whether talent spends fire either on Forever
  is UNVERIFIED. `UNIT_AURA` handler (`:1295`) is **dead code**: the frame never
  registers `UNIT_AURA` (complete registration list `:1408-1423` + `:1344`).
- **B3 — `CheckInteractDistance` (`:615`, localised `:78`).** Forever doc:
  `PlayerScriptDocumentation.lua:114-130`, `SecretArguments = "AllowedWhenUntainted"`
  (`:116`), no protection/restriction field in the block. Sole Blizzard caller:
  `Blizzard_UnitPopupShared/UnitPopupSharedUtils.lua:198` (secure popup code — the
  same caller class as the HU-23 finding). The annotation governs *secret arguments*,
  not protected-call status; **tainted-addon callability on Forever is UNVERIFIED
  from docs**, and HU-23's in-client `ADDON_ACTION_BLOCKED` precedent (TBC Anniversary)
  plus the house zero-protected-calls rule keep this a blocker for shipping as-is.
  Note the interact checkers also run in the *friend/misc/pet* lists
  (`createCheckerList(nil, nil, DefaultInteractList)`, `:1000-1007`) — i.e. at load,
  before any hunter code runs.
- **B4 — `C_Item.IsItemInRange` (`:602`, `:980`).** Forever doc:
  `ItemDocumentation.lua:1550-1562`, `SecretArguments = "AllowedWhenUntainted"`
  (`:1552`), no restrictions; returns nilable bool (`:1561`). **Zero Blizzard Lua
  callers on the Forever branch** (grep across `Interface/AddOns/**/*.lua` excluding
  docs: no hits). Same epistemic class as HU-24: exists, tainted safety UNVERIFIED
  (probe P4 covers it if ever pursued).
- **B5 — zero secret guards (BLOCKER-class).** Grep count for
  `canaccessvalue|is_secret|issecretvalue|canAccessValue` in the whole file: **0**.
  Unguarded risky sites: `UnitGUID(unit)` concatenated into a cache key (`:872-873` —
  a secret GUID raises on concat), `UnitClass("player")` at `:1047` and load-time
  `:1420`, `UnitRace` `:1048`, checker result `== 1` compare (`:587`), file-scope
  `GetInventorySlotInfo("HANDSSLOT")` (`:102`). Which of these return secret values in
  Forever combat is UNVERIFIED per-call; the code fact (no guards anywhere) is certain.
- **B6 — melee definition mismatch.** `MeleeRange = 2` (`:161`) vs 5 yd combat truth
  (§3). Any consumer using `rc.MeleeRange`/`GetRange` bands inherits a wrong melee edge.
- **B7 — unknown≠out contract violation.** `GetRange` returns concrete bands for
  unknown probes (§5.1); empty-list `(nil, nil)` is the only unknown form. Our
  tri-state contract (`main.lua:422-464` `get_in_range`; `weave_range.lua` unknown
  face) cannot be honoured on top of `GetRange` without re-deriving truth per checker.
- **B8 — capability ceiling.** No Sniper checker; Auto Shot edge = client-reported
  `maxRange` only (§5.1). Even a perfect patch programme must *add* Forever spell ids
  the upstream list lacks — divergence from upstream grows with every patch.
- **B9 (minor) — combat-nil item checkers.** Enemy item checkers return nil in combat
  (`:56`, `:598-602`), which the binary search reads as out-of-range: in combat the
  lib systematically over-reports distance on item bands. Spell checkers unaffected.

### 5.3 Verdict options ranked

- **(a) Vendor as-is — REJECT.** B1, B2, B5, B8 are each independently sufficient;
  B3/B4 unresolved. It also cannot express sniper_only at all.
- **(b) Vendor with local patches — operator ruling required, not recommended.**
  House rule: `Libs/` untouched, upstream-only updates (AGENTS.md; HU-29 precedent
  reaffirmed in `hands-up.md` HU-29 note). Minimum patch list if the operator rules
  otherwise: (1) register `LEARNED_SPELL_IN_SKILL_LINE` + add handler alias;
  (2) register `PLAYER_TALENT_UPDATE` on CAMELOT (replace isRetail test);
  (3) strip/replace interact checkers (B3) — or gate to nil-returning stubs;
  (4) strip item checkers or gate behind probe-verified callability (B4);
  (5) add secret guards at `:587, :872-873, :1047, :1420` (`canaccessvalue`/
  `api.is_secret` pattern); (6) add Sniper/Scatter/Aimed/Multi/Arcane hunter ids;
  (7) override `MeleeRange` 2→5 at consumption sites; (8) accept or rework the
  unknown-conflation (would need per-checker tri-state plumbing — effectively a fork).
  Even patched, `GetRange` binary-search bands conflict with our 5-yd/exact truths.
- **(c) Local ladder in hunter code — RECOMMENDED (§4c).** Lib concepts mapped to our
  surfaces: lib's `getSpellData` edge-learning → `api.GetSpellInfo` min/max via compat
  (`compat.lua:207`); lib's spell checkers (`:586-594`) → existing
  `api.IsSpellInRange` probes (`hunter_ui.lua:1453-1460` `probe_in_range`); lib's
  min-range composite (`:699-718`) → `hunter_window.range_state` conjunctions already
  in tree (`hunter_window.lua:311-331`); lib's sorted/deduped checker list → the §4b
  probe table with DB2 edges as *labels*, runtime edges from `GetSpellInfo`;
  lib's refresh-on-change → re-learn edges on `SPELLS_CHANGED`/
  `LEARNED_SPELL_IN_SKILL_LINE`/`PLAYER_TALENT_UPDATE` (all real Forever events,
  registerable through our own handler table, no lib frame).
- **(d) Ignore lib; exact + swing tiers only — insufficient alone.** Covers 0–5 and
  weapon-range, but 41-labelled and 45 bands exist only if tier-1 exact yards prove
  out in instances (probe P1). Keep as the bottom of the §4c fallback chain, not as
  the design.

## 6. UNVERIFIED items + exact in-client probes (operator/sea-trial)

Each probe is `/run`-sized; record verbatim output. Enemy target = attackable dummy/mob.

- **P1 (tier-1 truth, gates 4a/4d):** outdoors vs in an instance, enemy target at
  known yardages (≈3 / 20 / 40):
  `/run print("UD", api.UnitDistance("target"))` — via addon scope if available, else
  `/run print(UnitDistanceSquared("target"))` and
  `/run local p=UnitPosition("target"); print("pos", p)` to separate which tier answers.
  Closes HU-43's remaining question.
- **P2 (Hawk Eye edge + GetSpellInfo folding):** at 3/3 Hawk Eye, step 34→46 yd:
  `/run print(C_Spell.GetSpellInfo(75).maxRange)` (talent on/off),
  `/run print(C_Spell.IsSpellInRange(75,"target"), C_Spell.IsSpellInRange(1310687,"target"))`
  at each step. Establishes whether 41 exists, whether it extends the Auto Shot
  *spell* probe, and the true Sniper flip point.
- **P3 (swing ranged edge):** with `C_SwingTimer.EnableRangeCheck(2,true)`:
  `/run print(C_SwingTimer.IsTargetWithinSwingRange(2))` stepping 34→46 yd with/without
  Hawk Eye. Establishes what tier-2's "in_range" edge actually is.
- **P4 (protected-call status, HU-24-class):** one combat session with hunter UI up:
  watch BugGrabber for `ADDON_ACTION_BLOCKED` naming `is_spell_in_range` /
  `is_item_in_range` / `check_interact_distance`. Also
  `/run print(pcall(C_Spell.IsSpellInRange, 75, "target"))`.
- **P5 (lib B1 runtime form, only if (b) is ever pursued):**
  `/run local f=CreateFrame("Frame"); print(pcall(function() f:RegisterEvent("LEARNED_SPELL_IN_TAB") end))`
  and the same for `"LEARNED_SPELL_IN_SKILL_LINE"`.
- **P6 (secret regime for lib-risk sites, only if (b) pursued):** in combat:
  `/run print(canaccessvalue(UnitGUID("target")), canaccessvalue(UnitClass("player")))`.

## 7. Open operator decisions touched (no ruling taken here)

- Sweet-spot paint width: code [8,10] (`hunter_ui.lua:76-77`) vs diagram ~8.5 (§1.4).
- HU-24 (zero-protected-calls vs `C_Spell.IsSpellInRange` helpers): Forever evidence
  strengthened (§2.3) but in-client P4 still owed; ruling stays the operator's.
- Lib vendoring path (a)/(b)/(c)/(d), §5.3 — (b) additionally needs a house-rule
  exception ruling (HU-29 precedent).

— Lane file only; product tree untouched by this audit.