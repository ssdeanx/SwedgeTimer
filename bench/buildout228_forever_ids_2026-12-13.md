# v2.2.8 BUILD lane: DB2-verified Forever ids (2026-12-13)

Lane: forever-ids (sole writer for its files). Operator chain: "make sure we
have all the latest racials including the new ones in wow forever" +
consumables yes + "ur focusing wow forever" (TBC/classic keep exactly as-is).
Evidence base: `bench/audit228_ids_web_2026-12-13.md` BUILD-READY table
(wago DB2 wowf 1.60.1.71346 ground truth). Steer addition (consumable aura
ids) verified by this lane against wago wowf DB2 build **1.60.1.71346**
(tables ItemSparse/SpellName/SpellEffect/SpellMisc/SpellDuration/
ItemEffect/ItemXItemEffect via shell curl `https://wago.tools/db2/<Table>/csv?build=1.60.1.71346`).

Baseline tree: family-probe fix committed (43acfd2). Focused suites only;
full `run.sh` NOT run (orchestrator-owned). No git operations.

## Files changed (4, all in write scope)

| File | What |
|---|---|
| `utility_hud.lua` | Forever buckets: healing + rogue/hunter DPS consumables resolved; Stoneform/WOTF/WTS/Read Leyline corrected/promoted; Eureka! per-class resolution; NEW Skysight + Walk on Air slots |
| `aura_icons.lua` | Racial lists corrected (Human/Dwarf/Undead/Scourge/Skyborne); potion-buff aura ids added to `A.SHARED` |
| `tests/utility_hud_state.lua` | §8a/8e/8j consumable pins + §9a/9b/9c/9e/9h racial pins reworked to DB2 truth |
| `tests/aura_icons_state.lua` | `EXPECTED_SHARED` + racial-list pins, disproven-id hygiene loop, potion-aura pins |

Not touched (off-limits honoured): `config*.lua`, `compat.lua`,
`dashboard.lua` (derivation verified automatic — `dashboard_state` green
unchanged), `classes/*.lua`, bars/hud/class_tools, `Libs/`, `*.toc`,
`tests/run.sh`, `tests/secret_guard_state.lua` (no touched read path needed
it; suite re-run green anyway).

## Per-change evidence (bench row → in-tree line)

Audit = `bench/audit228_ids_web_2026-12-13.md` BUILD-READY table (§A/§B).

1. **Healing potion FOREVER resolved** — audit A1 (13446 + ladder
   118/858/929/1710/3928). `utility_hud.lua:283`
   `FOREVER = { 118, 858, 929, 1710, 3928, 13446 }`, ascending weakest-first
   mirroring the warrior rage DPS ladder exactly (paint shows the first
   carried item, `paint_item_slot` active-id scan). All six classes (common
   slot). CLASSIC `{}` / TBC `{22797}` unchanged.
2. **Rogue/hunter DPS FOREVER resolved** — audit A2 (250943 + 250938–250942).
   `utility_hud.lua:301-302`, same ascending semantics. Warrior/druid/
   paladin/shaman FOREVER chains unchanged (audit spot-verified).
3. **Stoneform FOREVER primary 20594** — audit B5/B7 (1259813 is
   Eureka!-Warrior; real Stoneform 20594, SkillLine 101). `utility_hud.lua:203`
   `FOREVER = { 20594 }`; CLASSIC `{ 20594 }` unchanged. 1259813 removed from
   Stoneform ids entirely — UH template and aura Dwarf list
   (`aura_icons.lua:487`, now `{ 20594 }`).
4. **Will of the Forsaken** — audit B5 (1259821 is Eureka!-Warlock).
   Primary 7744 both buckets unchanged (`utility_hud.lua:199`); 1259821
   removed from UH candidates and aura Undead/Scourge lists
   (`aura_icons.lua` Undead/Scourge now `{ 7744 }`).
5. **Eureka! per-class primaries** — audit B5 (WARRIOR 1259813, ROGUE 1259812,
   SkillLine 753; no hunter/paladin/shaman/druid variant). New template shape
   `ids_by_class_family` (`utility_hud.lua:213-216`);
   `UH.resolve_racial_slot(template, family, class)` (`:382`) resolves the
   class entry, skeleton for any other/no class (fail-closed);
   `UH.get_slots` passes its `class` (`:737`); `racial_slot_for(key, family, class)`
   (`:423`). CLASSIC `{}` for both classes — unchanged skeleton. 1259823
   (Priest variant) stays candidate-only, never resolved for a shipped class.
   **Escape Artist verified present** as its own UH slot, primary 20589 both
   buckets (`utility_hud.lua:204-205`) — no change needed, pinned.
6. **Will to Survive FOREVER primary 1259718** — audit B7 (SkillLine 754).
   `utility_hud.lua:226` `FOREVER = { 1259718 }`; CLASSIC `{}` unchanged.
   1259719 (Artisan's Precision, Dwarf passive) and 59752 (absent from Forever
   SpellName AND SkillLineAbility) **removed completely**: UH template has no
   candidates field, aura Human `{ 20600, 1259718 }` (`aura_icons.lua:486`).
   Neither numeric literal remains anywhere in `utility_hud.lua`/`aura_icons.lua`
   (grep-verified, exit 1).
7. **Read Leyline promoted** — audit B5 (1259705 VERIFIED High Order active).
   `utility_hud.lua:236` `FOREVER = { 1259705 }`, High-Order gated as shipped;
   candidate removed. CLASSIC `{}` unchanged.
8. **NEW slots** — audit B5/B6:
   - Skysight `utility_hud.lua:242-243`: `FOREVER = { 1259686 }`, races =
     Windshaper tokens as shipped in aura table (`WindshaperSkyborne` /
     `"Windshaper Skyborne"` / bare `Windshaper`). Aura side: buff
     **Elemental Blessing 1259688** (bench B5: `1259688,"Elemental Blessing"`)
     added to the three Windshaper aura lists only (`aura_icons.lua:503-505`).
   - Walk on Air `utility_hud.lua:246-247`: `FOREVER = { 1259416 }`, races =
     both variants' shipped tokens (HighOrder + Windshaper sets).
   - Aura Skyborne passives **Elemental Insight 1259707** + **Wind Blessed
     1259710** (bench B6, kinds Passive/both) added to all Skyborne aura
     lists (`aura_icons.lua:500-505`).
   - Skyborne variant tokens remain **UNCONFIRMED** — DB2 ClientFileString is
     `"Skyborne"` for both variants (audit B6); no tokens invented. Gating
     keeps the existing fail-open-to-legacy merge on an unmatched/unreadable
     token (secret-token fallback pin unchanged, §9f).
9. Nothing outside the BUILD-READY table was promoted/demoted. Aura Gnome
   list deliberately unchanged (1259813 not added there — UH per-class
   primaries are the brief's Eureka vehicle; the aura row is client-timed).

## Consumable aura chain (steer addition, wago wowf DB2 1.60.1.71346)

Proof chain run per item: `ItemXItemEffect(ItemID→ItemEffectID)` →
`ItemEffect.SpellID` → that spell's `SpellEffect` rows → `SpellName` →
`SpellMisc.DurationIndex` → `SpellDuration`.

**Correction to the orchestrator's candidate framing:** the frenzy/
spellblasting Effect-24 spells (1251729–1251740 etc.) are NOT in the item
chain — `EffectTriggerSpell = 0`, zero SpellEffect rows anywhere trigger
them, and `ItemEffect.SpellID` points **directly at the APPLY_AURA spell**.
The aura ids below are therefore the ItemEffect targets themselves
(Effect 6), not a second hop. Same numeric aura ids as the candidate list
for the tiers that exist; the gaps are real (1251934/1251939 have no
SpellName/SpellEffect rows at all).

| Item | Item (ItemSparse) | ItemEffect → SpellID | SpellEffect on that spell | SpellName | Duration (SpellDuration) | Verdict |
|---|---|---|---|---|---|---|
| 250943 | Major Frenzy Potion | 214812 → **1251940** | E6 Aura99 + E6 Aura124, Base 80 | Major Frenzy Potion | DurIdx 9 = 30000 ms | **SHIPPED** aura 1251940 |
| 250942 | Superior Frenzy Potion | 214811 → **1251938** | E6 A99+A124, Base 56 | Superior Frenzy Potion | 30 s | **SHIPPED** 1251938 |
| 250941 | Greater Frenzy Potion | 214810 → **1251937** | E6 A99+A124, Base 40 | Greater Frenzy Potion | 30 s | **SHIPPED** 1251937 |
| 250940 | Frenzy Potion | 214807 → **1251936** | E6 A99+A124, Base 28 | Frenzy Potion | 30 s | **SHIPPED** 1251936 |
| 250939 | Lesser Frenzy Potion | 214806 → **1251935** | E6 A99+A124, Base 18 | Lesser Frenzy Potion | 30 s | **SHIPPED** 1251935 |
| 250938 | Minor Frenzy Potion | 214805 → **1251933** | E6 A99+A124, Base 12 | Minor Frenzy Potion | 30 s | **SHIPPED** 1251933 |
| 250937 | Major Spellblasting Potion | 214804 → **1251932** | E6 Aura13 Misc0=126, Base 47 | Major Spellblasting Potion | 30 s | **SHIPPED** 1251932 |
| 250936 | Superior Spellblasting Potion | 214803 → **1251931** | E6 A13, Base 33 | Superior Spellblasting Potion | 30 s | **SHIPPED** 1251931 |
| 250935 | Greater Spellblasting Potion | 214796 → **1251924** | E6 A13, Base 23 | Greater Spellblasting Potion | 30 s | **SHIPPED** 1251924 |
| 250934 | Spellblasting Potion | 214795 → **1251923** | E6 A13, Base 16 | Spellblasting Potion | 30 s | **SHIPPED** 1251923 |
| 250933 | Lesser Spellblasting Potion | 214794 → **1251922** | E6 A13, Base 11 | Lesser Spellblasting Potion | 30 s | **SHIPPED** 1251922 |
| 250932 | Minor Spellblasting Potion | 214793 → **1251919** | E6 A13, Base 7 | Minor Spellblasting Potion | 30 s | **SHIPPED** 1251919 |
| 13442 | Mighty Rage Potion | 99710 → 17528 | E30 Base600 **+ E6 Aura29 Base60** | Mighty Rage | DurIdx 18 = 20000 ms | already in `A.SHARED` (17528) — pinned, no change |
| 5633 | Great Rage Potion | 97842 → 6613 | E30 only (Misc0=1, Base 450), **no E6 row** | Great Rage | DurIdx 0 | **NO aura id** — instant energize, nothing to paint |
| 5631 | Rage Potion | 102059 → 6612 | E30 only (Misc0=1, Base 300), **no E6 row** | Rage | DurIdx 0 | **NO aura id** — instant energize |
| 13446 (+3928/1710/929/858/118) | Healing ladder | → 17534/4042/2024/441/440/439 | E10 (HEAL) only, TriggerSpell 0 | Healing Potion | — | **NO aura** — instant heal, stated explicitly |
| 9421 | Major Healthstone | 99320 → 11732 | E10 (HEAL 1440) only | Major Healthstone | — | **NO aura** — instant heal, stated explicitly |

Notes: the Effect-24 "use" spells the orchestrator listed (1251734 Major
Spellblasting, 1251740 Major Frenzy, 6617/6618/17552 rage) exist in
SpellName with E24 rows (TriggerSpell 0, Base 1) but have **zero producers**
in SpellEffect and are not any ItemEffect target — not shipped, break point
named here per the steer. Shipped ids went to `A.SHARED`
(`aura_icons.lua:467-468`); `aura_icons.lua` is Forever-gated at load
(`st.family ~= "FOREVER"` inert, `:81`), which is the existing shared-list
family scoping — the classic shared ids already there stay. Utility
consumable slots are unchanged by this: the UH item face shows item
cooldown/count, the aura row now additionally shows the 30 s buff duration —
two distinct faces, both live.

## Classic/TBC unchanged proof (pin names)

Existing pins kept passing with CLASSIC/TBC expectations untouched:

- §8a per-class loop: TBC healthstone `{22105,22788}`, TBC healing `{22797}`,
  TBC DPS ladders (all six classes), and the ERA/WRATH/CATA/MISTS/RETAIL/
  UNKNOWN skeleton loop (`cls .. " " .. fam .. " " .. key .. " is a skeleton (no cite)"`)
  — all byte-identical expectations. Added explicit
  `"<cls> CLASSIC healing potion stays a skeleton (bucket unchanged)"` and the
  Forever-vs-classic contrast in the same block (8e skeleton face re-pinned on
  the genuinely-empty ERA bucket: `"consumable: rogue CLASSIC DPS skeleton slot exists"`).
- §9a: `"racials: Stoneform CLASSIC primary stays 20594"`,
  `"racials: Eureka CLASSIC is a skeleton (no classic Eureka)"` (both classes),
  `"racials: TBC bucket resolves to CLASSIC primary"` (pre-existing, kept),
  Escape Artist CLASSIC `{20589}`.
- §9b: `"racials: Will to Survive CLASSIC stays skeleton (bucket unchanged)"`,
  `"racials: Read Leyline CLASSIC stays skeleton (bucket unchanged)"`,
  `"racials: WOTF CLASSIC primary stays 7744"`.
- §9c: Skysight/Walk on Air CLASSIC skeletons.
- Secret-token fallback: §9f pins unchanged
  (`"gating: secret token falls back to legacy ungated merge"`, absent-token twin).

## Tests & mutation evidence

Focused suites (exact commands, run in-tree; full `run.sh` NOT run):

| Command | Result |
|---|---|
| `lua5.1 tests/utility_hud_state.lua` | **847 checks, 0 failed**, exit 0 (baseline 619/0) |
| `lua5.1 tests/aura_icons_state.lua` | **1163 checks, 0 failures**, exit 0 (baseline 1111/0) |
| `lua5.1 tests/secret_guard_state.lua` | PASS (529 checks), exit 0 (untouched, re-run) |
| `lua5.1 tests/dashboard_state.lua` | 483 checks, 0 failed, exit 0 (derivation guard, untouched) |
| `lua5.1 tests/forever_hud_templates_state.lua` | 595 checks, 0 failed (blast-radius check, untouched) |
| `luacheck utility_hud.lua aura_icons.lua tests/utility_hud_state.lua tests/aura_icons_state.lua` | 0 warnings / 0 errors, 4 files |
| `luac5.1 -p` (same 4 files) | clean |

New/changed pins: healing FOREVER ladder ×6 classes (ids_eq ordered) + CLASSIC
skeleton assert; rogue/hunter Frenzy ladder; carried Frenzy/healing paint
(§8j, texture = carried item); Stoneform FOREVER 20594 + explicit
1259813-absent check; Eureka per-class primaries (WARRIOR 1259813 / ROGUE
1259812), other-class + no-class skeleton, CLASSIC skeleton both classes;
Escape Artist own slot both buckets; WTS 1259718 primary + candidates empty +
CLASSIC skeleton; WOTF 7744 both buckets + candidates empty; Read Leyline
1259705 resolved/classic skeleton; Skysight/Walk on Air slot existence +
primaries + gating (Windshaper merges both, not Read Leyline; High Order
merges Walk on Air, not Skysight); template count 14→16; hygiene loop over
16 templates × 2 families × 3 classes — Priest 1259823 never resolved,
disproven {1259821, 1259719, 59752} in no spell/ids/candidates; aura exact
racial sets (Human/Dwarf/Undead/Scourge/Skyborne×5 keys) + a no-disproven-id
loop over every `A.RACIAL` list; `A.SHARED` exact set (36 ids) + per-id
potion-aura presence pins + 6612/6613-not-aura pins.

Mutation proofs (copies under `/tmp/opencode/forever_ids_mut/`, pristine copy
re-verified green first: utility 847/0, aura 1163/0; scratch removed after capture):

| Mutation | Command | FAIL headline(s) | Exit |
|---|---|---|---|
| M1 Stoneform FOREVER → 1259813 | `lua5.1 tests/utility_hud_state.lua` | `FAIL racials: Stoneform FOREVER primary is DB2-verified 20594 (got 1259813…)`, family-only + absence pins, `847 checks, 3 failed` | 1 |
| M2 healing 13446 removed (skeleton returns) | same | `FAIL HUNTER FOREVER healing potion DB2 ladder… (got {118,858,929,1710,3928})` ×6 classes + paint pin, `847 checks, 7 failed` | 1 |
| M3 Eureka warrior↔rogue swap | same | `FAIL racials: Eureka FOREVER WARRIOR primary is 1259813 (got 1259812…)`, ROGUE twin, `847 checks, 4 failed` | 1 |
| M4 59752 re-added to WTS candidates | same | `FAIL racials hygiene: racial_will_to_survive FOREVER/WARRIOR carries disproven id 59752 nowhere` (+6 twins), `847 checks, 7 failed` | 1 |
| M5 potion aura 1251940 removed from `A.SHARED` | `lua5.1 tests/aura_icons_state.lua` | `FAIL potion aura: shared buff list carries aura spell 1251940 (got nil, want 1)`, exact-set + includeSpellIDs FAILs, `1163 checks, 9 failures` | 1 |

## Residuals (UNVERIFIED, carried — none invented)

- **Skyborne UnitRace tokens**: DB2 ClientFileString is `"Skyborne"` for both
  variants (audit B6); the shipped `WindshaperSkyborne`/`HighOrderSkyborne`
  tokens are unconfirmed. Unmatched tokens fall back to the legacy ungated
  merge (pinned §9f) — slots enumerate, known-gate hides unlearned spells.
  In-client probe closes it; no token was invented here.
- **Forever item-cooldown secrecy (consumables P6)**: unchanged — whether
  `C_Item.GetItemCooldown` returns readable numbers in Forever combat is
  still an in-client probe; compat's restricted flag + grey face already
  fail-closed either way.
- **DB2 build pinning**: all id verdicts above use wowf **1.60.1.71346**
  (bench build). Orchestrator's 1.60.1.71091 pull agrees on the name map;
  if a future build renumbers the 12519xx aura block, the chain table above
  is the re-verification recipe.
- Effect-24 wrapper spells (1251729–1251740, 6617/6618/17552) have no DB2
  producer and no ItemEffect link — if the client ever casts them visibly
  (combat log), they are cast ids, not aura ids, and never enter `A.SHARED`.

**Verdict:** landed, focused-green, mutation-proven (5/5 killed, pristine
re-verified). Forever consumables resolved (healing 13446 ladder, Frenzy
250943 ladder), Forever racial primaries corrected (Stoneform 20594, Eureka!
per-class 1259813/1259812, WTS 1259718, Read Leyline 1259705), Skysight +
Walk on Air shipped Windshaper/both-variant gated, disproven ids
(1259821/1259719/59752) carried nowhere, potion-buff auras (12 ids, 30 s)
on the shared row with the no-aura verdicts (healing/healthstone/Rage/
Great Rage) proven in DB2. Classic/TBC buckets byte-unchanged per pins above.
