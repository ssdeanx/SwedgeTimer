# SwedgeTimer v2.2.8 — proactive-reminder audit, pet-low analogues (2026-12-13)

READ-ONLY lane (no product edits; this file is the only write). Operator ask:
"are there any other important reminders we should have similar to pet needing
to be healed" — i.e. next to the shipped hunter pet-low MEND badge
(`bench/buildout228_left_group_2026-12-13.md` Item 3 + orchestrator FOLLOW-UP:
gate flipped to shipped-on, `hunter_ui.lua:2160` `== false` hides, threshold
`PET_LOW_DEFAULT_THRESHOLD = 0.5` at `hunter_ui.lua:148`, producer
`pet_low_state` at `:2093-2129`, preset on at `config_presets.lua:862`,
dashboard row at `dashboard.lua:2652`).

Method: first-reads done (`bench/audit228_debuffs_topend_2026-12-13.md` §8 +
per-class §§1–7, `bench/buildout228_left_group_2026-12-13.md`,
`bench/audit228_synthesis_2026-12-13.md` §3/§7 filed items, tail of
`desks/journal.md`) — prior claims re-verified in-tree before reuse; line
numbers below are this lane's, verified 2026-12-13 (wave-3 lanes are running
concurrently; `config_presets.lua` cites may step by a line or two).
New evidence: (a) wago DB2 wowf **1.60.1.71091** shell-curl fetches this lane —
`SpellName` (32,512 rows), `SpellDuration`, `SpellEffect`, `SpellMisc`,
`SkillLineAbility`, `ItemSparse`, `ItemXItemEffect`, `ItemEffect`;
(b) branch docs `origin/forever` e52e9b10a via
`git -C /home/sam/wow-ui-source show origin/forever:...`;
(c) Forever APL corpus `docs/apls_forever_2026-12-10/`.
DB2 claims quote fetched rows verbatim. Concurrent build lanes excluded per
brief: totem/trap expiry (trap-totem-bars lane), ≤4 s aura glow
(auraglow-study lane) — the glow lane, if shipped, automatically upgrades
every duration face below.

## 0. Headline corrections to the brief's premises (load-bearing)

1. **10611 does not exist on Forever.** SpellName 1.60.1.71091 has no row for
   10611 and SkillLineAbility has no entry → the filed "imbue buff 10611"
   candidate (`classes/shaman.lua:300-302,3851-3852`) is a sim-namespace id
   with no client aura behind it. No buff-row add can ever paint it (§1).
2. **Hunter ammo and pet happiness DO exist on Forever** — the brief's
   anticipated "retail-code ⇒ absent" verdict is wrong on fetched evidence
   (§5): every hunter siml specifies `ammo thorium_headed_arrow`, and
   Blizzard ships a PetHappiness indicator + `C_PetInfo.GetPetHappiness()`
   on `origin/forever`. Both are buildable reminder candidates, today
   uncovered (zero product-code hits).
3. **The buff-row cap, not id availability, blocks every long-buff reminder.**
   `BUFF_MAX_DURATION = 181` (`aura_icons.lua:134`) with the client's strict
   `duration > maxDuration` exclusion (`aura_icons.lua:127-134`, branch-proven
   in the dedupe lane): flasks (7200 s), elixirs (1800–3600 s), blessings and
   MotW (3600 s) would never paint even with ids added. One cap/container
   decision unlocks §3 + §6B as a bundle (§8).

## 1. SHAMAN weapon imbues (Windfury / Flametongue / Rockbiter / Frostbrand)

**Need (APL cite):** Forever enhancement APL casts no imbue in priority —
only the commented `# -10s cast windfury_weapon` (`shaman/enhancement/
defaults.siml:154`, inside a prepull block that includes
`-30s item_swap(swap1) if $using_mcp` at `:147` — a weapon swap is APL-explicit,
which is exactly when an imbue is lost). The sim assumes the imbue up; nothing
re-checks it. Classic-era sims do key a refresh on "imbue buff 10611 ≤ 1.5 s"
(the in-tree comment, `classes/shaman.lua:300-302`) — that id is dead on
Forever per §0.1.

**Data path:** There is **no player aura for an active imbue on Forever**.
DB2 1.60.1.71091: every cast rank is Effect **360** (weapon enchant, Target0,
no aura effect), base 1800 — e.g. `8232,"Windfury Weapon"` E0 eff360 misc0=283;
`8017/16316,"Rockbiter Weapon"` eff360; `8024/16339,"Flametongue Weapon"`
eff360; `8033/10456,"Frostbrand Weapon"` eff360. The Windfury *proc* is a
separate short self-aura (`8233` E6 Aura99, DurIdx65=1500 ms) — that is the
proc buff the ICD strip already reads by name, not the imbue. SkillLineAbility
lists the cast spells only (`8232` SkillLine 373). So the aura-row surface is
structurally unavailable; `A.BUFFS.SHAMAN` (`aura_icons.lua:299-313`) correctly
contains no imbue ids, and adding cast ids (8232…/439431…) would paint nothing.

**The real Forever surface exists and is native:** the Forever AuraContainer
has a first-class item-enchantment manager separate from aura groups —
`CustomAuraContainerSharedMixin:AddItemEnchantment(itemEnchantmentSlot,
options)` (`Blizzard_CustomAuraContainer.lua:488-503` on origin/forever),
slot enum `AuraContainerItemEnchantmentSlot {MainHand=0, OffHand=1,
Ranged=2}` (`Blizzard_AuraContainerShared.lua:9-13`), paints from
`C_PaperDollInfo.GetTemporaryEnchantmentInfo` (trusted-side,
`Blizzard_AuraContainerUtil.lua:206-214`; doc at
`PaperDollInfoDocumentation.lua:226-243`, structure `TemporaryItemEnchantInfo
{enchantID, remainingTimeMs, chargesRemaining, hasExpirationTime}` at
`:491-500` — **no `SecretWhen*` predicate registered**, `SecretArguments =
AllowedWhenUntainted` only). The modern read is likewise predicate-free:
`C_Item.GetWeaponEnchantInfo(slot)` → `WeaponEnchantInfo {hasEnchant,
enchantType, timeLeft, charges, enchantID, enchantIconID}`
(`ItemDocumentation.lua:1141-1155,1968-1980`), and Blizzard's own BuffFrame
consumer reads `timeLeft`/`charges` directly from it
(`Blizzard_BuffFrame/BuffFrame.lua:766-802` on origin/forever).

**Current coverage:** presence-only, classic-shaped, and partially blind.
- Compat wrapper `api.GetWeaponEnchantInfo()` (`compat.lua:2491-2514`) reads
  the legacy global and **discards expiration/charges** (`:2506` keeps only
  the two presence booleans). On Forever that global is the deprecated shim
  (`Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua:44-68`), which
  early-returns unless CVar `loadDeprecationFallbacks` is set — whether the
  shipped presence surfaces work on Forever at all is UNVERIFIED
  (fail-closed nil either way; probe in §9).
- Shaman-side: the aura walk captures `windfury` as a bare boolean with **no
  expiration** (`classes/shaman.lua:821-824,911`) and `rockbiter_expires`
  only for Rockbiter (`:832-837`) feeding the opt-in RB badge
  (`show_shaman_rockbiter_badge == true`, `:2348`; remaining-time text at
  `:2376-2383`). On Forever the name-leg walk finds no imbue aura (§1 above),
  so the WF leg reads false and the RB badge stays dark there — the classic
  reference model (imbue-as-buff-aura) does not transfer. No "no imbue" cue
  exists anywhere.

**Verdict: BUILDABLE (M), two-part.** (a) Expiry/presence icon: register
MH (+OH) via `container:AddItemEnchantment(...)` on the existing Forever buff
container (`aura_icons.lua:1081` construction; `hidePermanent=true` so
permanent weapon enchants — Crusader etc. — don't squat the row) — client-
painted duration, zero Lua aura reads, same philosophy as the aura rows.
Paint behaviour under Forever combat restrictions is branch-code-plausible
but in-client UNVERIFIED (§9 probe); the container call is pcall-guardable
like every other container op in that file. (b) "No imbue" text cue (the
rogue-poison shape, §2): extend compat with a `C_Item.GetWeaponEnchantInfo(1)`
presence+timeLeft read behind `is_secret` guards — predicate absence makes
this prose-grade buildable, with the nil→unknown house rule. Size M because
the container registration touches layout ownership in `aura_icons.lua`
(orchestrator-owned file this wave) — S once that lane is free.

## 2. ROGUE weapon poisons

**Need:** poison expiry is a charges/timeLeft matter on the weapon; the
target-side Deadly Poison stacks are a different (covered) face.

**Data path:** identical to §1 — poison casts are Effect-360 weapon enchants
in DB2 (verified samples: `2823,"Deadly Poison"` E0 eff360 misc0=7;
`8679,"Instant Poison"` E0 eff360 misc0=323; `3408,"Crippling Poison"` E0
eff360 misc0=22), so there is no player-aura expiry to read; the remainders
live only in `GetWeaponEnchantInfo` (`timeLeft`/`charges`, §1 cites, no
SecretWhen predicate on either Forever registration).

**Current coverage — presence only, opt-in, possibly inert on Forever:**
`poison_reminder_text()` (`classes/rogue.lua:2016-2035`) shows
`"no poison: MH(+OH)"` from the compat presence booleans plus equipped-item
checks, gated `show_rogue_poison_cue == true` (`:2060`; preset `false` at
`config_presets.lua:1409`), painted at `:2167-2185`. Header states the
deliberate limit: "charges stay out until the probe shape is confirmed
in-client" (`:27-28`, `:2013-2015`). So today: no expiry face, no charge
count, and on Forever the underlying global may be CVar-absent (§1) → nil →
hidden (fail-closed, correct but possibly a dead surface). The target-debuff
poison face is PRESENT (`aura_icons.lua:412` per topend §5A; stacks gather
`classes/rogue.lua:1076-1085`).

**Verdict: BUILDABLE (M) — same mechanism as §1, shared lane.** The native
`AddItemEnchantment` MH/OH registration covers poison expiry *and* charges
(count paints from `chargesRemaining`) with no class-specific code; the
existing text gains an expiry suffix once compat exposes `timeLeft`
(rogue.lua:2011 comment already names the seam). One build lane serves §1+§2
— do not build them separately. Remaining unknown is paint-under-restriction
only (§9).

## 3. FLASK / ELIXIR buffs (all classes)

**Need (APL cite):** every Forever spec presets a flask + elixir set —
hunter (`hunter/dps/defaults.siml:19,25` flask_of_natural_aggression;
elixirs mongoose/greater_strength/mageblood), shaman ele/enh
(`elemental/defaults.siml:37,42-47`; `enhancement/defaults.siml:42,95-102`),
paladin prot/ret (`protection/defaults.siml:25,31-37`), druid balance
(`balance/defaults.siml:33,38`), warrior/rogue presets.ts elixir lists
(`warrior/dps/presets.ts:228`, `rogue/dps/presets.ts:172`), bear/cat flask
ids (`druid/feralbear/presets.ts:36`, `feralcat/presets.ts:17`). These are
sim-harness `Consumes` rows (assumed up), but for a live player they are the
classic prepull ritual — a missing/expired flask is the highest-value
"you forgot your consumable" cue there is, and elixirs (30–60 min) genuinely
expire mid-raid-night.

**Data path (chain-proven, this lane):** `ItemXItemEffect → ItemEffect.SpellID
→ SpellEffect E6 APPLY_AURA self` per item, DB2 1.60.1.71091. Every APL-named
consumable resolves to a timed self-aura:

| Item (id) | Aura spell (ItemEffect → SpellID) | Duration |
|---|---|---|
| Flask of Supreme Power (13512) | 17628 `"Supreme Power"` E6 Aura13 | 7200000 ms (2 h) |
| Flask of the Titans (13510) | 17626 `"Flask of the Titans"` E6 Aura34 | 2 h |
| Flask of Distilled Wisdom (13511) | 17627 `"Distilled Wisdom"` E6 Aura418 | 2 h |
| Flask of Natural Aggression (274274) | 1293741 E6 Aura29/4/290 | 2 h |
| Elixir of the Mongoose (13452) | 17538 `"Elixir of the Mongoose"` E6 Aura29/290 | 1800000 ms (30 min) |
| Elixir of Greater Fortitude (250335) | 1250931 E6 Aura34 | 30 min |
| Elixir of Greater Strength (9206) | 11405 `"Greater Strength"` E6 Aura29 | 3600000 ms (60 min) |
| Elixir of the Phalanx (250329) | 1250920 E6 Aura34/674 | 30 min |
| Elixir of Greater Defense (13445) | 11348 `"Greater Armor"` E6 Aura674 | 60 min |
| Elixir of Fire Power (6373) | 7844 `"Fire Power"` E6 Aura13 | 30 min |
| Elixir of Nature Power (250343) | 1250972 E6 Aura13 | 30 min |
| Elixir of Shadow Power (9264) | 11474 `"Shadow Power"` E6 Aura13 | 30 min |
| Elixir of Holy Power (21546) | 1310077 `"Holy Power"` E6 Aura13 | 30 min |
| Elixir of Ferocity (250350) | 1250985 E6 Aura29 ×2 | 30 min |
| Greater Arcane Elixir (13454) | 17539 E6 Aura13 | 60 min |
| Greater Mageblood Elixir (250341) | 1250948 E6 Aura85 | 30 min |
| Elixir of the Owl (250337) | 1250940 E6 Aura29/290 | 30 min |
| Elixir of Sages (250338) | 1250941 E6 Aura29/290 | 30 min |
| Gift of Arthas (9088) | 11371 E6 Aura22 + trigger 11374 | 30 min |
| Troll's Blood Elixir (3826) | 3223 E6 Aura161 | 60 min |
| Elixir of Minor Force (247755) | 1245249 E6 Aura13 | 30 min |

**Current coverage: NONE.** None of the 21 aura ids is in `aura_icons.lua`
(any tier — verified by scan this lane); `A.SHARED` (`:464-483`) carries the
30 s potion auras (1251919…1251940) and classic procs but no flask/elixir;
no flask/elixir utility slots exist (`utility_hud.lua` consumables =
healing/DPS/healthstone only, `:282-317`); no guide producer
(`forever_guide.lua` flask/elixir grep = 0). Note the trap id: 28093
"Lightning Speed (Mongoose)" at `aura_icons.lua:467` is the Mongoose *weapon
proc*, not Elixir of the Mongoose (17538).

**The blocker is the cap (§0.3):** all 21 durations (1800–7200 s) exceed
`BUFF_MAX_DURATION=181`, so a plain `A.SHARED` add paints nothing. Two
shapes: (i) raise the buff cap to 7200 — permanents (duration 0) stay
excluded by the same strict-> rule, but every long buff now competes for the
16-icon cap and sorts last by expiration (crowding risk, top-end §9 already
flagged the buff row as the real cap risk); (ii) a second long-buff container
(max_duration 7200+) carrying only SHARED consumables (+ optionally the §6B
raid buffs) — clean isolation, more container code. Operator pick; (ii) is
the safer paint.

**Verdict: BUILDABLE (S ids + M mechanism).** Ids above are chain-proven and
ready to ship verbatim; the build is the cap/container decision. Paint itself
is ordinary HELPFUL-aura painting (sea-trial grade like every row add).

## 4. SHIELD-CHARGE warnings (shaman)

**Water/Lightning (self shields): COVERED for presence, gap is paint-level.**
- Stance face: Water Shield id fixed family-split by the topend lane —
  Forever 408510 (`stance_icon.lua:188-192`; DB2 `408510,"Water Shield"`
  DurIdx6=600000 ms, E6 Aura42 trigger 408511 + Aura4 — re-verified this
  lane), classic 52127. Lightning ladder at `:154-162`.
- Charge count: captured (`detail.count`, `stance_icon.lua:445-446`) but
  **never painted** — `paint()` (`:529-547`) sets texture only. So the
  never-hidden stance surface shows identity, not charges.
- Class charge row: PRESENT and default-on — `update_shield_charges`
  (`classes/shaman.lua:2445-2484`, rects filled/dimmed by count from the
  aura walk `:845-854`), preset `show_shaman_shield_charges = true`
  (`config_presets.lua:1665` at verify time). Guide maintain producers ride
  the same walk (Lightning `:3810-3820`, Water/Forever `:3832-3838`, FG
  consumer `forever_guide.lua:1884`).
- Caveats: the walk's id table lacks 408510 (`classes/shaman.lua:469-473` —
  classic ids only; the **name leg carries** Forever), and under aura
  restriction `count` degrades to nil → the rects fall back to the optimistic
  3-charge standard (`weave.lua` shield tracker; topend-classic precedent) —
  i.e. in exactly the restricted regime the row can overstate charges.
  Row parents to the visuals frame (freeze-when-hidden family, synthesis §4).

**Earth Shield: BLOCKED-by-scope (boundary call, not data).** DB2 has the
Forever spell (`408514,"Earth Shield"` E6 Aura4/Aura149 **Target21**
(friendly target), DurIdx6=600000 ms; trigger carrier `409947` E6 Aura332
→408514) — it is applied to another unit (tank maintenance), there is no
Earth Shield row anywhere in the Forever shaman APL corpus (grep this lane =
0), and painting it needs a friendly-unit surface the addon deliberately
does not have. Verdict: raid-frame territory; do not build in this addon
without an operator scope change. If ever scoped: data path is the target/
focus unit aura, not the player row.

**Verdict (§4):** Water/Lightning COVERED (stance identity + class rects +
guide maintain); small BUILDABLE-S gap = paint `detail.count` on the stance
icon (the count is already secret-guarded at `:445`) — value is marginal
while the rect row exists; rank with §8 P3. Earth Shield: out-of-scope,
documented boundary.

## 5. HUNTER (happiness / ammo / aspect / Mend)

### 5A. Pet happiness + feeding — BUILDABLE (S), currently NONE

Contrary to the brief's retail-code expectation, Forever ships the classic
happiness mechanic end-to-end:
- Branch: `C_PetInfo.GetPetHappiness()` returns
  `{happiness, damagePercentage, loyaltyRate}`, `MayReturnNothing`, **no
  SecretArguments/SecretWhen predicate at all**
  (`PetInfoDocumentation.lua:35-46` on origin/forever); `C_PetInfo.
  CanPetEatItem(itemID)` + `GetPetFoodTypes()` beside it (`:13-33`);
  event `UNIT_HAPPINESS` (`UnitDocumentation.lua:4288-4296`).
- Blizzard's own consumer is shipped: `PetHappinessIndicatorMixin`
  (`Blizzard_FrameXML/PetHappiness.lua:49`) maps 1=Mad/2=Neutral/3=Happy to
  atlases and shows `damagePercentage` — the mechanic is live, not vestigial.
- DB2: `Feed Pet` spells exist (`1584,"Feed Pet"`, `6991` — plus Effect
  `1539`); no SpellName row is literally "Happiness" (it is a power-type
  value, `PowerTypeConstantsDocumentation.lua:52` EnumValue 27 — consistent).
- In-tree coverage: **zero** — no `C_PetInfo`/`GetPetHappiness`/happiness
  reader in product code (grep this lane), no badge, no guide row. The
  shipped MEND badge covers pet *health* only (`hunter_ui.lua:2093-2129`).

Shape (mirror the Mend badge exactly — same host, same throttle, same
lazy-create pattern): producer in `hunter_ui.lua` reading a new compat probe
`api.GetPetHappiness()` (pcall + number guards + `is_secret` nil-out, house
shape); states `mad(1)|neutral(2)|happy(3)|no_pet(nil)|unknown(secret)`;
paint a `FEED` text badge (Feed Pet icon best-effort like Mend's at
`:2141-2152`) at happiness ≤ threshold — recommend painting at 1 (Mad =
damage penalty active) by default with the damagePercentage available for
the text (`"FEED -25%"`-style is client-reported, never invented). Gate:
shipped-on nil-safe like Mend (`== false` hides) — it only paints when the
pet is actually unhappy, the Mend rationale. Optional extension: name a
food item via `CanPetEatItem` over bag item ids — defer, scope creep.
Secrecy: predicate absence ⇒ readable per docs; compat nil-degradation makes
it fail-closed regardless. **Size S.** This is the closest true analogue to
the Mend reminder and the cheapest new one in this audit.

### 5B. Ammo — BUILDABLE-M *after* a consumption probe; premise corrected

- Sim evidence (strong): **every** Forever hunter build specifies ammo —
  `ammo thorium_headed_arrow` in `defaults.siml:14` and all five builds
  (bm/mm/sv/sv_melee/sv_weave `.siml:11-12`), and `inputs.ts:17-27` builds
  the ammo picker from item ids ("Every ranged weapon is taken to fire
  them"). Item 18042 `Thorium Headed Arrow` exists in DB2 ItemSparse.
- Client evidence (partial): `INVSLOT_AMMO = 0` still defined
  (`Blizzard_FrameXMLBase/Constants.lua:135` on origin/forever); arrow items
  exist across the classic ladder (DB2: 2512 Rough … 22235 Truesilver
  Shafted, 274387 Swiftfeather). But the generated docs carry **no
  slot-count API** (`GetInventoryItemCount` absent from Forever
  APIDocumentationGenerated — grep this lane = 0 hits); counts are item-based
  (`C_Item.GetItemCount(itemInfo,...)`, `ItemDocumentation.lua:451-466`,
  `SecretArguments=AllowedWhenUntainted`, no SecretWhen predicate; compat
  wrapper already exists at `compat.lua:2461`).
- In-tree coverage: zero (no ammo/happiness reader anywhere in product code).

Shape if consumption is real: badge/text in the hunter badge row when the
ammo count is 0 (or below an operator-set threshold) — count via
`api.GetInventoryItemID("player", 0)` (compat seam exists; rogue uses it at
`classes/rogue.lua:2021`) → `api.GetItemCount(thatID)`, falling back to
summing the arrow/bullet ladders only if slot 0 is unpopulated on Forever.
**Gate: the consumption probe (§9) decides whether this is a reminder at
all** — if Forever ranged weapons fire without ammo item, the sim's ammo
picker is a FIT-assumption and no badge should ship. Size M (probe + badge +
ladder/threshold decisions).

### 5C. Aspect upkeep — COVERED

Aspect icon exists and is not combat-gated out (`hunter_ui.lua:2220-2304`
paint; id-first/name-fallback scan `:2264-2289`; maps at `:121-128`). Absence
of the icon IS the no-aspect cue (same identity-face contract as stance).
The Dec guide rebuild retired the aspect *cue* (CHANGELOG hunter line) — no
rotational prompt is wanted; a "no aspect" glow would duplicate the icon's
absence. No build proposed. (Carried P3 from topend: add aspect id 25406 —
`ASPECT_SPELL_IDS` hygiene, not a reminder.)

### 5D. Mend — shipped ✓ (see header). Pet buffs (BW/Frenzy badges) opt-in
siblings at `hunter_ui.lua:1669+`, unchanged. Nothing else pet-shaped:
`pet_uptime` is a sim gear assumption (`defaults.siml:15` per topend §8), and
Revive Pet on a dead pet is the documented non-badge case (`:2091-2092`).

## 6. DRUID / PALADIN / WARRIOR analogues

### 6A. Already covered — no reminder build needed

| Candidate | Face today | Verdict |
|---|---|---|
| Druid forms (cat/bear/moonkin/travel/aquatic) | stance identity `stance_icon.lua:166-173`, indefinite auras (no duration to expire) | COVERED |
| Paladin seals | stance `stance_icon.lua:109-153` + CTH slots — seals are indefinite until judged/replaced; absence is the cue | COVERED |
| Righteous Fury 25780 dropping | buff row `aura_icons.lua:296` + CTH identity slot (shipped) + guide producer (topend §2B) | COVERED — RF is indefinite; there is no expiry to warn about, only presence. The ≤4 s glow lane does not apply (no timer). |
| Battle Shout | buff row ladder incl. 11551 (`aura_icons.lua:263`-area warrior list) + CTH slot; 180 s fits cap 181 | COVERED (deliberate duplicate face, topend §9) |
| Warrior Shield Block | row 2565 (`aura_icons.lua` warrior list), guide-gated | COVERED presence/duration; Forever "2-charge" count paint UNVERIFIED (§9 probe — row button count text exists in the row style) |
| Rogue SnD / druid TF+Omen / paladin Holy Shield etc. | row + CTH per topend §§2–5 | COVERED |

### 6B. Self raid-buffs (blessings / MotW / Thorns) — BUILDABLE ids, same cap block as §3, P3 value

None of these ids is in `aura_icons.lua` today (grep this lane = 0). DB2
1.60.1.71091: `20217/25291`-family — Kings `20217` (+ permanent variant
`1213408` DurIdx21=−1 Target1 — which aura the client applies is a probe),
Might `19740/25291`, Wisdom `19742/25290`, Greater Kings `25898`, Greater
Might `25782/25916`, Greater Wisdom `25894/25918` — **all DurIdx42 =
3600000 ms (1 h)**; classic Salvation `1038`/Light `19977`/Sanctuary `20911`
are **absent** from Forever SpellName (same pattern as 52127/10611 — Forever
dropped them; do not ship classic ids). Druid side: Mark of the Wild ladder
(e.g. `9884/9885/16878`) and Gift of the Wild `21849/21850` all 3600 s/1800 s;
Thorns ladder (`467…9910/16877`) 600 s. All exceed the 181 cap → same §3
mechanism decision; if the long-buff container ships, these are a one-line
add per class list (PALADIN / DRUID / SHARED-received). Value judgement:
a paladin's own Kings/Might/Wisdom uptime is raid-maintenance (Greater
Blessings are raid-targeted; the self-face only catches "I forgot myself",
which raid frames already show). **Verdict: BUILDABLE-S *inside* the §3
lane, but P3 — ship only if the operator wants self-raid-buff faces; the
boundary (no raid frames in this addon) is respected either way because the
row reads `player` only.** Innervate/tank externals: explicitly raid-frame
territory — no build, boundary noted per brief.

## 7. Other APL-implied proactive items (sweep)

- **Prepull rows:** Forever APL prepull blocks are sim-harness sequencing
  (totem at −5.5…−1 s, MCP swap −30 s, commented imbue −10 s — §1). In-client
  the guide evaluator is combat/usability driven; out-of-combat "ready"
  faces already exist (utility consumables, trinkets `hud.lua TRINKET_DATA`,
  racials — all shipped per journal wave-2). No prepull-reminder surface is
  proposed beyond §1's imbue presence (the swap-loss case) and §3's
  flask/elixir presence.
- **Consumable/trinket/racial ready-faces:** COVERED (utility group shipped
  Dec-13; item-cooldown readability closed in journal "Item-cooldown secrecy
  verdict" — no SecretWhen on item cooldowns).
- **Mana potion utility slot:** no slot exists (utility consumables =
  healing/DPS/healthstone, `utility_hud.lua:282-317`); caster APLs cast
  resource potions in-priority (enh `defaults.siml` resource_potion row).
  This is a *ready-face* gap, not an expiry reminder — BUILDABLE-S as a
  fourth consumable bucket if the operator wants it; ids/chart are a
  consumables-lane job, not proposed here beyond noting it.
- **Thistle Tea:** still no slot anywhere (grep `utility_hud.lua`/
  `config_presets.lua` this lane = 0) — known filed gap from synthesis §2,
  unchanged; a ready-face, not a reminder.
- **Totems/traps:** excluded per brief (concurrent lanes).

## 8. Ranked proposal list for build lanes

1. **[S] Hunter FEED (happiness) badge** — §5A. New compat probe
   (`C_PetInfo.GetPetHappiness`, predicate-free), Mend-badge-shaped producer
   in `hunter_ui.lua`, shipped-on nil-safe gate. Cheapest true pet-low
   analogue; closes a whole mechanic with zero coverage.
2. **[M] Weapon-enchant expiry faces (shaman imbues + rogue poisons, ONE
   lane)** — §1/§2. (a) Native `AddItemEnchantment` MH/OH on the Forever
   buff container (client-painted timeLeft/charges, `hidePermanent=true`);
   (b) compat presence+timeLeft extension via `C_Item.GetWeaponEnchantInfo`
   for the rogue text suffix and a shaman "no imbue" cue. Also resolves the
   open question of whether the legacy-global presence read is dead on
   Forever (CVar-gated shim). Paint probe (§9) gates (a)'s ship claim, not
   its build.
3. **[S-ids + M-mechanism] Flask/elixir SHARED auras** — §3 table verbatim
   (21 ids, chain-proven here). Build = cap/container decision: prefer a
   second long-buff container (max 7200) over raising the main cap; raising
   to 7200 is the S-shaped fallback with known 16-cap crowding risk.
4. **[M-probe-first] Hunter ammo badge** — §5B. Probe consumption first
   (§9); only if real: slot-0 item → `api.GetItemCount` → badge at 0 (or
   operator threshold). Do not ship on sim evidence alone.
5. **[S] Stance shield-count paint** — §4. `detail.count` → small count text
   on the stance icon when readable. Marginal over the class rect row;
   bundle with any stance-touching lane.
6. **[P3, inside lane 3] Self raid-buff faces** — §6B (blessings/MotW/Thorns
   ids listed). Operator boundary decision; zero extra mechanism once lane 3
   exists.
7. **[P3 utility, not reminders]** mana-potion consumable bucket (§7);
   carried fileds unchanged (Thistle Tea slot, warrior Shield Block charge
   paint probe).

Explicitly **not** proposed: Earth Shield / tank-external reminders (raid
boundary, §4/§6B), imbue-buff aura ids (10611 nonexistent, §1), aspect/seal/
form/RF/BS "reminders beyond icon" (identity faces already cover indefinite
auras, §6A), any buff-row id whose duration exceeds the cap without the
lane-3 mechanism.

## 9. UNVERIFIED (closing probes, in-client unless noted)

1. **Pet health combat readability** — carried from topend §8/R1, unchanged:
   `/run print(UnitHealth("pet"), UnitHealthMax("pet"), C_Secrets.ShouldUnitHealthMaxBeSecret("pet"), UnitExists("pet"))` with pet summoned in combat. (Mend badge is fail-closed either way.)
2. **Pet happiness readout:** `/run print(C_PetInfo.GetPetHappiness())` with
   pet summoned (expect three numbers; nil with no pet). Confirm 1/2/3 scale
   + damagePercentage sign convention before threshold copy ships.
3. **Ammo consumption + slot:** equip bow, empty slot 0, fire Auto Shots;
   `/run print(GetInventoryItemID("player",0))` before/after. Decides §5B.
4. **Legacy weapon-enchant global on Forever:**
   `/run print(GetWeaponEnchantInfo())` + `/run print(GetCVar("loadDeprecationFallbacks"))`
   with a poison/imbue up; compare `/run print(C_Item.GetWeaponEnchantInfo(1))`
   and `C_PaperDollInfo.GetTemporaryEnchantmentInfo(16)`. Decides whether
   today's rogue text is live or dead on Forever.
5. **Native item-enchantment paint:** after a probe build of
   `AddItemEnchantment` (§8 lane 2), confirm MH imbue/poison icon + duration
   + charge count paint in and out of combat on Forever, and that
   `hidePermanent` suppresses permanent enchants (Crusader) without
   suppressing imbues.
6. **Long-buff paint + cap behaviour:** with lane 3 built, confirm a 2 h
   flask paints (strict-> at exactly 7200 needs cap ≥7200) and survives a
   full buff stack (16-cap sort puts it last — crowded-out check).
7. **Blessings applied-aura identity:** cast Greater Blessing of Kings on
   self; read the applied aura spellId/duration (25898@3600 s vs
   1213408 permanent) before any §6B add.
8. **Shield Block charge count:** with Shield Block up on Forever, read the
   aura `applications` count (2-charge claim) and whether the row button
   paints it.

*DB2 evidence: `https://wago.tools/db2/<Table>/csv?build=1.60.1.71091` via
shell curl 2026-12-13 (SpellName 32,512; SpellDuration; SpellEffect;
SpellMisc; SkillLineAbility; ItemSparse; ItemXItemEffect; ItemEffect).
Branch evidence: `origin/forever` e52e9b10a
`Interface/AddOns/Blizzard_APIDocumentationGenerated/{Item,PaperDollInfo,PetInfo,Unit}Documentation.lua`,
`Blizzard_AuraContainer/{Blizzard_CustomAuraContainer,Blizzard_AuraContainerShared,Blizzard_AuraContainerUtil}.lua`,
`Blizzard_BuffFrame/BuffFrame.lua`, `Blizzard_FrameXML/PetHappiness.lua`,
`Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua` via
`git -C /home/sam/wow-ui-source show`. No Era-db substitutions used for
Forever ids; every proposed id above is wowf-1.60.1.71091-named.*
