# SwedgeTimer v2.2.8 — top-end debuff/buff completeness audit (2026-12-13)

READ-ONLY lane (no product edits; this file is the only write). Extends
`bench/audit228_auras_2026-12-13.md` + synthesis §3
(`bench/audit228_synthesis_2026-12-13.md:75-109`) — prior findings are cited as
"prior §2.x" and only re-verified where they changed or were wrong. New evidence:
post-dedupe tree re-read, full APL corpus re-sweep
(`docs/apls_forever_2026-12-10/<class>/`), guide-producer tracing
(`forever_guide.lua` consumers vs `classes/<class>.lua:gather_guide_inputs`
producers), and wago DB2 wowf **1.60.1.71091** fetches (shell curl
`https://wago.tools/db2/<Table>/csv?build=1.60.1.71091`, 2026-12-13):
SpellName (32,512 lines), SpellDuration, SpellMisc, SpellEffect. DB2 claims below
quote the fetched rows verbatim.

Row anchors (re-verified, unchanged): buffs `HELPFUL`/`player`,
`max_duration=181` (`aura_icons.lua:134,177-186`); debuffs `HARMFUL|PLAYER`/`target`
(`aura_icons.lua:187-195`); Forever-only gate (`aura_icons.lua:80-94`).

## 0. What landed since the prior audit (verified in-tree, not trusted)

- **Aura P1 ids all present:** Battle Shout ladder incl. 11551
  (`aura_icons.lua:263`), cap 181 (`aura_icons.lua:134`, strict-`>` semantics
  `aura_icons.lua:128-133`); Prowl 9913 (`aura_icons.lua:312`); Righteous Fury
  25780 (`aura_icons.lua:284`); JotC 21183 (`aura_icons.lua:375`); Death Mark
  1325758+1316709 (`aura_icons.lua:409`); Rend 25208/47465 (`aura_icons.lua:361`);
  Flame Shock 25457 (`aura_icons.lua:385`). DB2 names re-verified this lane:
  `11551,"Battle Shout"`, `25289,"Battle Shout"`, `9913,"Prowl"`, `25780,"Righteous Fury"`,
  `21183,"Judgement of the Crusader"`, `1325758,"Death Mark"` (SpellName 1.60.1.71091).
- **Class debuff bars default-OFF on Forever** (row owns durations): fresh-default
  local `FOREVER_DEDUPED_BARS_OFF` (`config_presets.lua:34`) drives the 8 keys —
  warrior ×5 (`config_presets.lua:1894-1902`), druid Rip/Rake (`:473,475`), shaman
  Flame Shock (`:1646`); migration list `config.lua:629-640`. Classic defaults
  remain `true` via `not FOREVER_DEDUPED_BARS_OFF` — intended per brief.
  Druid Mangle bar paint-gated off on Forever (`classes/druid.lua:1991-1996`);
  Rake id fix present (`classes/druid.lua:991-992`). Paladin JotC mini-bar remains
  opt-in (`== true`, `classes/paladin.lua:3009`) — a saved `true` is a deliberate pick.
- **Consumable auras in SHARED buffs** (Spellblasting/Frenzy ladders,
  `aura_icons.lua:467-468`) — re-confirmed; chain proof in
  `bench/buildout228_forever_ids_2026-12-13.md:106-124`.
- **Artifact defect (orchestrator note):** `bench/buildout228_dedupe_auras_2026-12-13.md`
  is truncated on disk at §C (8,249 bytes, ends mid-line at its `:132`); §§A–B above
  were used, everything after was re-verified in-tree instead.

Status key: **PRESENT** = row/stance/CTH/shared face exists · **INTERNAL** = guide/bar
consumes it, no row face · **MISSING** = displayable aura absent everywhere ·
**STRUCTURAL** = cannot paint on that row (`HARMFUL|PLAYER` source filter, `player`
unit, permanent-vs-cap, weapon-enchant, slot-clock) · **PROBE** = needs in-client answer.

## 1. WARRIOR

### 1A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| Sunder Armor 11597 (≤10 s refresh, 5 stacks) | `warrior/dps/arms.apl.json:58-59` | `forever_guide.lua:986,1024-1026` stacks/rem | `aura_icons.lua:363` | PRESENT |
| Rend 11574 (dotIsActive) | `arms.apl.json:33-34`, `fury.apl.json:63` | `:996,1044` `rend_active` | `aura_icons.lua:361` | PRESENT |
| Thunder Clap 11581 (≤6 s, prot) | `warrior/protection/default.apl.json:39` | alias `forever_guide.lua:2105`, stamp `classes/warrior.lua:4735` | `aura_icons.lua:364` | PRESENT |
| Demoralizing Shout 11556 (shouldRefresh 6 s) | `protection/default.apl.json:41` | alias `:2106`, stamp `classes/warrior.lua:4742` | `aura_icons.lua:365` | PRESENT |
| Deep Wounds 12721 (+412609 Forever) | passive (no APL cast row; BT crits) | internal bar stamp, default-off Forever | `aura_icons.lua:362,371` | PRESENT |
| Mortal Strike 21553 (debuff r4) | arms cast (no APL aura gate) | — | `aura_icons.lua:366` | PRESENT |
| Expose Armor 11198 (suppresses own Sunder) | `arms.apl.json:58` (`auraIsActive …11198`) | `forever_guide.lua:986` + bridge `:2209` | rogue-only row | **STRUCTURAL** (see §7) |
| Thunderfury 27648 (prot TC-refresh gate) | `protection/default.apl.json:39` `auraIsInactive(27648)` | none found | absent | **MISSING (niche)** — DB2: `27648,"Thunderfury"`, DurIdx29=12000 ms, SpellEffect E6 Aura319 Target6 |
| Raid-assumed: Gift of Arthas, Faerie Fire, Curse of Recklessness | `warrior/shared/presets.ts:19-25` | — | — | STRUCTURAL (other players) |

Hamstring-weave gate `auraIsKnown(10612)` (`arms.apl.json:38`) is a talent-known probe,
not a display aura; DB2 names 10612 `"Windfury Totem"` on Forever — sim-namespace id,
never a row candidate. No build.

### 1B. Buffs/procs

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Battle Shout 11551 ≤10 s | `arms.apl.json:45,63` | row `aura_icons.lua:263` + CTH `class_tools_hud.lua:101` | PRESENT (one of few deliberate duplicates, §8) |
| Overpower proc 1282733 | `arms.apl.json:27`, `fury.apl.json:62` | row `aura_icons.lua:266`; guide `forever_guide.lua:1016,1127` | PRESENT |
| Bloodthrill 1289681/2 | guide input `forever_guide.lua:1016` | row `aura_icons.lua:265` | PRESENT |
| Shield Block 2565 (inactive gate) | `protection/default.apl.json:30` | row `aura_icons.lua:249`; guide `:970` | PRESENT |
| Recklessness/Death Wish/Shield Wall/Last Stand | APL CD groups | row `aura_icons.lua:251-256` | PRESENT |
| Stances 2457/2458/71 | `arms.apl.json:27-29` stance dance | stance_icon `stance_icon.lua:104-108` | PRESENT |

No new warrior debuff/buff gaps beyond Thunderfury (P3) and Expose Armor (§7 P2).

## 2. PALADIN

### 2A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| JotC 21183 (assigned judgement) | `paladin/retribution/defaults.siml:9` | classic guide `classes/paladin.lua:3648-3652`; **FG Forever evaluator has zero `jotc` hits** (grep, this lane) | `aura_icons.lua:375` | PRESENT (display-only on Forever) |
| JoL/JoW/JoF/JoJ | `paladin/retribution/buffs.siml:19-21`, prot `defaults.siml:53-56` | — | `aura_icons.lua:376-379` | PRESENT (own-cast; other paladins' = STRUCTURAL) |
| Seals SoR 20293 / SoF 20423 / SoC 20920 (refresh gates) | `retribution/default.apl.siml:35-36,42-43,52-53,61-62,75-78` | FG seal alias `forever_guide.lua:2112` | stance_icon seals `stance_icon.lua:109-153` + CTH `class_tools_hud.lua:107-109` | PRESENT (two faces, §8) |
| Echo of Command/Righteousness/Fury stacks | `retribution/default.apl.siml:36,43,77-78` (`num_stacks`) | name-resolved latch `classes/paladin.lua:123-128,674-680` | `aura_icons.lua:282-283` | PRESENT — **prior UNVERIFIED naming now closed by DB2:** `1311703,"Echo of Command"`, `1311704,"Echo of Righteousness"`, `1311701,"Echo of Fury"`, `1311705,"Echo of Justice"`, `1328198,"Echo of Light"`, `1328206,"Echo of Wisdom"`. In-client paint still sea-trial. |
| Consecration target aura | `protection/default.apl.siml:23` `target.aura(consecration)` | FG prot casts by CD only (`forever_guide.lua:1194`) | absent | STRUCTURAL/sim ground-effect abstraction; no guide consumer — no build |
| Raid-assumed CoE/CoR/FF/EA/Sunder/Gift/Demo/Insect Swarm | `protection/defaults.siml:53-56` | — | — | STRUCTURAL (other players) |

### 2B. Buffs/procs

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Righteous Fury 25780 | `protection/default.apl.siml:5` prepull | row `:284`; guide producer `classes/paladin.lua:3820`, FG `:1177` | PRESENT |
| **Retribution Aura** (prot prepull + ret upkeep) | `protection/default.apl.siml:6`, `retribution/default.apl.siml:107-108` | **nowhere** (no buff-row id; stance tier is seals-only) | **MISSING — but STRUCTURAL for the buff row:** DB2 ladder `7294,8990,10298,10299,10300,10301,13008` all `"Retribution Aura"`, DurIdx21=−1 ms (permanent). Permanent auras are excluded by any non-nil `maxDuration` (`aura_icons.lua:127-134`), so a row add would never paint. Correct surface = CTH identity slot (P2, §9). |
| Holy Shield 20925 | prot APL `:24` | row `aura_icons.lua:274` | PRESENT |
| Seal of the Crusader (judgement seal) | `retribution/default.apl.siml:111` | stance `stance_icon.lua:125-131`; CTH has **no** SotC slot (`class_tools_hud.lua:107-110`) | PRESENT via stance (single-icon) |
| Swift Judgement (prot cast) | `protection/default.apl.siml:12` | no slot anywhere (prior) | **PROBE-gated MISSING (utility):** DB2 names both `467530,"Swift Judgement"` (DurIdx31=8000 ms, SpellEffect E6 Aura79 Target1) and `1310994,"Swift Judgement"` (DurIdx0, E77 Target6). Cast-vs-trigger roles ambiguous offline — in-client known-probe picks the primary. |

## 3. SHAMAN

### 3A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| Flame Shock (multidot, inactive-only refresh) | `enhancement/defaults.siml:173,187`, `elemental/defaults.siml:106` | gather `classes/shaman.lua:3340-3344`, FG `:1864,1907,1923` | `aura_icons.lua:385` (25457 added by dedupe) | PRESENT |
| Stormstrike 17364 | gate `enhancement/defaults.siml:184` (`target.aura(stormstrike)`) | class scan stamps it (`classes/shaman.lua:1959-1963`, ids `:457-460`) but **no producer feeds FG**: consumer `forever_guide.lua:1901` (`stormstrike_debuff_active`), grep = consumer only | `aura_icons.lua:386` | Row PRESENT; **guide leg DEAD — producer MISSING internally (P1-S, §9): FG AoE Chain Lightning row can never fire.** Build: publish tri-state from the existing weave scan stamp in gather (flameshock alias pattern `forever_guide.lua:2159-2162`). |
| Earth/Frost Shock | enh rotation `:178,189` | shock CD shared | `aura_icons.lua:387-388` | PRESENT (harmless cast-id members) |
| Molten Blast 425339 | — (cooldown input) | gather `classes/shaman.lua:3518-3525` | `aura_icons.lua:389`; DB2 `425339,"Molten Blast"` | PRESENT |
| Raid-assumed HM/JoW/CoE/CoR/FF/EA/Sunder/Gift | `enhancement/defaults.siml:121-123` | — | — | STRUCTURAL |

### 3B. Buffs/procs + totems

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Maelstrom Weapon stacks==5 | `enhancement/defaults.siml:176-177,191-192` | row `aura_icons.lua:296-299` (408505/408501); gather `classes/shaman.lua:3242-3248` | PRESENT |
| Water Shield upkeep | `enhancement/defaults.siml:149,159` | guide probe **408510** (`classes/shaman.lua:3797`); FG `forever_guide.lua:1884` | **INTERNAL works; stance face MISSING:** stance id 52127 (`stance_icon.lua:163`) is **absent from DB2 SpellName 1.60.1.71091** (no row), while `408510,"Water Shield"` exists (DurIdx6=600000 ms; 600 s > 181 cap, so buff-row add is futile — stance identity is the right surface). **P1-S fix in §9.** |
| Lightning Shield | stance `stance_icon.lua:156-162` | icon only; `detail.count` captured (`stance_icon.lua:433-434`) but never painted (no count text in stance paint) | PRESENT icon; **charge-count duration-face gap (P3)** |
| Windfury imbue buff | commented `# -10s cast windfury_weapon` (`enhancement/defaults.siml:154`); read missing (`classes/shaman.lua:300-302,3813-3816`) | DB2: **10611 absent** from SpellName 71091; ladder is cast spells (`8232…16363,439431…`, name search). Weapon-enchant expiry discarded by wrapper (`compat.lua:2506` keeps only presence booleans) | STRUCTURAL (weapon enchant, not aura). Wrapper extension = P3 probe-gated. |
| **Totem slot clocks** | enh ≤2 s `enhancement/defaults.siml:160-163`; ele ==0 `elemental/defaults.siml:111-117` | FG consumes slot clocks (`forever_guide.lua:1842-1853,1887-1898`); producers `classes/shaman.lua:3596-3625` | **Re-confirmed PRESENT in CTH left group** (prior P1 "dedicated widget" is largely already satisfied): slots `class_tools_hud.lua:89-92`, numeric paint `:1002-1011`, Forever duration-object paint `:1018-1034`, red text <3 s (`WARN_SECONDS`, `:33,851-855`); compat whole-or-nothing sanitise `compat.lua:2334-2339` + `GetTotemDuration` `:2345-2357`. Remaining gaps: empty-face fallback spells (water slot spell 5394 = DB2 `"Healing Stream Totem"`, not Mana Spring ladder 5675…10497; fire fallback 3599=`"Searing Totem"` wrong-face for Magma builds) — P3 cosmetic. Not re-planned. |
| Shamanistic Rage / Rage of the Farseer / Elemental Mastery | ele `:99` | row `aura_icons.lua:288,292,295` | PRESENT |

## 4. DRUID

### 4A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| Rip (inactive gate) | `feralcat/adaptive.apl.siml:46,204` | `forever_guide.lua:1717`, gather `classes/druid.lua:2900` | `aura_icons.lua:394` | PRESENT |
| Rake (inactive gate) | `feralcat/adaptive.apl.siml:40,206` | `:1750`, gather `:2901` | `aura_icons.lua:395` (9904 fix verified) | PRESENT |
| Faerie Fire (should_refresh 0s) | `feralcat:162-164`, `feralbear:67-69` | gather FOREVER ids `{9907}` (`classes/druid.lua:1032,3093-3100`), FG `:1668,1704` | `aura_icons.lua:397` | PRESENT |
| Demoralizing Roar (bear covered-check) | `feralbear:9-10,71` | gather `:3210-3214` (incl. id 26998 — **absent from DB2 71091**, dead leg, name leg carries) | `aura_icons.lua:398` | PRESENT. DB2 also has `1310515,"Demoralizing Roar"` (DurIdx31=8000 ms vs classic 99 DurIdx9=30000 ms; SpellEffect E6 Aura99 Target22, Base −25 vs −46) — Forever-rank candidate, **PROBE** (§9 P3). |
| Lacerate (bear build/refresh) | `feralbear:74-75` | gather name-leg only: id 33745 (`classes/druid.lua:3203`) is **absent from DB2 71091**; FG ids `forever_guide.lua:212` | row `aura_icons.lua:396` = {1328617,1328616,414644,1235826,1235827} | **MISSING one rank:** DB2-verified `1299332,"Lacerate"` (DurIdx86=21000 ms, E6 Aura3) is in FG's table but **not in the row**. P1-S add (§9). All five shipped row ids DB2-named `"Lacerate"` ✓. |
| Moonfire / Insect Swarm (multidot ≤4) | `balance/defaults.siml:104-107` | FG `:1789-1797` | `aura_icons.lua:400` dump line | PRESENT (off-target dots STRUCTURAL by unit=target design) |
| Primal Bite (Mangle replacement) | `feralbear:73` cast | FG `:1674` | no debuff (row comment `aura_icons.lua:402-403`) | PRESENT-as-cast; no aura to show |

### 4B. Buffs/procs

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Prowl 9913 (Ravage/MCP gate) | `feralcat:56,106,152,170` | row `:312`; gather `classes/druid.lua:3067-3077`, FG `:1698` | PRESENT |
| Clearcasting 16870 | `feralcat:91,99` | row `:303`; CTH omen slot `class_tools_hud.lua:116` (buff_ids incl. 16870, match build `:141-145`) | PRESENT (two faces) |
| Tiger's Fury | — | row `:304` + CTH `:115`; gather `classes/druid.lua:2951` | PRESENT |
| Energized | `feralcat:95` `aura(energized)` name-only | no guide producer found | **PROBE-gated candidate:** DB2 `1270842,"Energized"` (DurIdx8=15000 ms, E6 self) + permanent variants 1290510-13. Timed id fits the APL gate; in-client probe before row add (P2). |
| Reduced Claw and Rake Cost | `feralcat:126-127` | — | DB2 `27851,"Reduced Claw and Rake Cost"` exists (E6 Aura107 self, DurIdx0). Permanent talent aura in sim terms — player tracks nothing; **no face build proposed**. |
| Leader of the Pack | raid preset (other druid) | own-class gather `classes/druid.lua:3043-3045` reads 17007 (`:1017`) | **No duration face anywhere.** DB2: `17007,"Leader of the Pack"` (E6 Aura4 self, DurIdx0) and `24932` (permanent DurIdx21). Which id the client applies as the party aura is **UNVERIFIED** — probe before any add; if permanent, buff row is futile (CTH identity slot only). P3. |
| Eclipse (balance) | `balance:79-80` stacks | row `:315`; DB2 `408255,"Eclipse"` ✓ | PRESENT |
| Cat/Bear/Moonkin forms | APL form gates | stance_icon `stance_icon.lua:165-172` | PRESENT (no duration — forms are indefinite, correctly faceless) |

## 5. ROGUE

### 5A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| Garrote 11290 | `rogue/dps/default.apl.json:11,68` | gather `classes/rogue.lua:1300`, FG `:1538-1543` | `aura_icons.lua:411` | PRESENT |
| Rupture 11275 | `default.apl.json:28` | gather `:1061-1065`, FG `:1576-1582` | `aura_icons.lua:406` | PRESENT |
| Expose Armor 11198 (≤16 s refresh) | `default.apl.json:40,59` | gather `:1070-1074`, FG `:1529-1534` | `aura_icons.lua:407` | PRESENT (own-cast; warrior suppression = STRUCTURAL, §7) |
| Hemorrhage 16511 | `default.apl.json:33` | FG builder `:1620-1627` (cast) | `aura_icons.lua:408` | PRESENT |
| Death Mark 1325758 | `default.apl.json:16,27` | FG `:1566-1571` | `aura_icons.lua:409` | PRESENT (landed) |
| Deadly Poison (stacks/Shiv upkeep) | poison rows `:24-25` (potion/tea context) | gather stacks `classes/rogue.lua:1081-1085` (classic guide) | `aura_icons.lua:412` | PRESENT debuff face; weapon-enchant expiry STRUCTURAL (wrapper presence-only `compat.lua:2502-2514`) |
| Kidney/Cheap/Gouge, poisons misc | — | — | `aura_icons.lua:413-414` | PRESENT |

### 5B. Buffs/procs

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Slice and Dice 6774 (≤2 s fall) | `default.apl.json:53,56` | row `:319` + CTH `class_tools_hud.lua:119`; gather `classes/rogue.lua:1107-1110`, FG `:1585` | PRESENT (row+CTH duplicate, §8) |
| Adrenaline Rush 13750 / Blade Flurry 13877 / Cold Blood 14177 | `default.apl.json:13-19` | row `aura_icons.lua:320-322` | PRESENT |
| Ghostly Strike triggered 1329326 | `default.apl.json:34,70` | row `:333` misc | PRESENT |
| Venom buff 1310703 | — (FG skeleton `:2149-2157`) | row `:332` (DB2 `1310703,"Venom"` ✓); gather `:1299` | PRESENT |
| **Cutthroat 462707** ("ambush cue") | classic-engine consumer `rogue_guide.lua:1424`; gather `classes/rogue.lua:1298` (`ambush_cue_active`); FG Forever evaluator does **not** consume it (`forever_guide.lua:1497-1499` skeleton) | **absent from row** | **MISSING (P2):** DB2 closes prior "NAME UNCONFIRMED" (`rogue_guide.lua:235-237`): `462707,"Cutthroat"`, DurIdx1=10000 ms, E6 Aura275 self. Timed self-buff, displayable — add to ROGUE buffs. |
| Riposte 14251 | FG reactive cue `:1514-1520` | row misc ids 11327/11329 are DB2 `"Vanish"` (triggered), **not** Riposte | **MISSING (P3):** DB2 `14251,"Riposte"`, DurIdx32=6000 ms. HUD cue is primary; row add cheap. |
| Hunger for Blood / Master of Subtlety / Vanished 58426 | Wrath/SoD APLs only (`classes/rogue.lua:1112-1135,1274-1284`) | name-resolved classic gathers | N/A Forever (row is Forever-only) — no gap |

## 6. HUNTER

### 6A. Debuffs

| Debuff | APL cite | Guide cite | Row | Status |
|---|---|---|---|---|
| Hunter's Mark (inactive gate, 120 s) | `hunter/dps/default.apl.siml:19`, `melee.apl.siml:13,24`, `pull.apl.siml:10` | bridge `forever_guide.lua:2196-2200`, FG `:1380,1414` | `aura_icons.lua:438` | PRESENT |
| Serpent Sting (dot inactive) | `default.apl.siml:31`, `normal_weave.apl.siml:23`, `melee.apl.siml:28,43` | gather `classes/hunter.lua:3932-3938`, name-first scan `:3386-3403` | `aura_icons.lua:418-419` | PRESENT row; **class id-table still missing Forever ranks** `{13554,25295,49001,1978}` (`classes/hunter.lua:579-581`) — name leg carries the guide, but the secret specific-probe loop (`:3414`) iterates only these ids. DB2 names all Forever ranks `"Serpent Sting"` (425728–425737 sampled). **P1-S add (§9)** (prior P2, still open). |
| Traps DoT + placed-trap 60 s | `default.apl.siml:21,27`, `clean_weave.apl.siml:9,15` | CTH trap paint `class_tools_hud.lua:1046-1091` (placed stamp) | `aura_icons.lua:424-429` | PRESENT (CTH + row two faces) |
| Wing Clip / Concussion / Wyvern / Viper / Scorpid / Aimed-MS | rotation casts | — | `aura_icons.lua:421-437` | PRESENT |
| Lacerating Strikes 1310533 / Savage Rend 1265831 | SV/melee brands | — | `aura_icons.lua:439-440`; DB2 names ✓ both | PRESENT (Savage Rend is pet-applied: `HARMFUL|PLAYER` paint UNVERIFIED in-client) |
| Multidot Serpent ≤3 targets | `normal_weave.apl.siml:20-24` context | — | unit=`target` only | STRUCTURAL (by design) |

### 6B. Buffs/procs

| Buff | APL/guide cite | Face | Status |
|---|---|---|---|
| Rapid Fire / Bestial Wrath | `default.apl.siml:17` | row `aura_icons.lua:337-338`; BW badge `hunter_ui.lua:1679-1720` (opt-in `==true` `:1779`) | PRESENT |
| Summon Hawk (≤2, HHA sequence) | `default.apl.siml:35-36`, `turret.apl.siml:31-32` | row `:348`; count via Utility `utility_hud.lua:1310-1312` → `CTH.get_active_hawks` (`class_tools_hud.lua:384-401`, hardcoded `HAWK_DURATION=18` `:37`) | PRESENT; duration hardcoded — real duration UNVERIFIED (prior) |
| **Expose Prey** | `normal_weave.apl.siml:11` `aura(expose_prey).is_inactive` (Mongoose gate) | **wrong tier in row:** 1310726 sits in DEBUFFS (`aura_icons.lua:441`) | **MIS-TIERED (P2):** DB2 `1310726,"Expose Prey"` (DurIdx1=10000 ms) + `1310532` same name; SpellEffect: 1310532 E6 Aura42 **Target1 (self)**, TriggerSpell→1310726; 1310726 E6 Aura4 Target1. Self-applied buff ⇒ BUFFS tier. Prior audit's tier/base-id suspect (§2 hunter) is now resolved by SpellEffect evidence; paint probe still sea-trial. |
| Strider Kick 1317257 | `melee.apl.siml:25-27` `aura(strider_kick).is_active` | candidate in **both** tiers (`aura_icons.lua:355,442`) | PRESENT either way; DB2 `1317257,"Strider Kick"` (3000 ms, E6 self idx2) closes prior UNCONFIRMED id. Keep both-tier or prune to BUFFS after probe (P3). |
| Deadly Aspects 19552 | melee haste | row `:347`; DB2 `19552,"Deadly Aspects"` ✓ | PRESENT |
| Aspect of the Beast 13161 | `melee.apl.siml:14` prepull | hunter aspect icon (`hunter_ui.lua:121-128` ids; name index `:820-823`) | PRESENT (indefinite aura, no duration face needed). DB2 ladder also has `25406,"Aspect of the Hawk"` missing from `ASPECT_SPELL_IDS` (name fallback covers); ids 27044/13171 absent from DB2 (harmless). P3 add 25406. |
| Sniper range buff | turret casts | gather filed unknown `classes/hunter.lua:3923-3924,3939` | INTERNAL-UNKNOWN — no id/source; PROBE (in-client with Sniper Shot up) |
| Pet buffs Furious Howl 24604 / Frenzy 19615 | pet unit | row ids `aura_icons.lua:343,350` on `player` unit (likely never paint, prior §3); Frenzy **badge** reads pet unit correctly (`hunter_ui.lua:1735`, opt-in) | STRUCTURAL on row; badge PRESENT for Frenzy |

## 7. LEFT GROUP (Class-Tools HUD) vs APL top-end — per class

Current declarations `class_tools_hud.lua:87-124` (unchanged since prior audit).
Painters: totem `:988`, trap `:1046`, aura (buff/debuff) `:1093`, spell `:1185`,
guardian `:1159` (**dead — 0 `kind="guardian"` declarations**, dispatch `:1271-1272`;
prior finding stands).

| Class | Slots today | Top-end verdict |
|---|---|---|
| WARRIOR | Battle Shout, Demo Shout, Thunder Clap, Sunder (`:101-104`) | All four are APL prot/upkeep gates (`protection/default.apl.json:39-43`, BS `arms.apl.json:45`) ✓. **Missing: Expose Armor suppressor display** — CTH debuff scan is `HARMFUL` any-source (`class_tools_hud.lua:1096-1098,859-941`), so a warrior `kind="debuff"` EA slot (ids 8647…11198) *can* paint a rogue's EA where the aura row structurally cannot. This is the buildable form of prior P2. Rend/Deep Wounds upkeep lives on row+guide — CTH omission acceptable (P3 optional). |
| PALADIN | SoR/SoC/SoF/RF (`:107-110`) | Seals ✓ (stance also shows them). **Missing Retribution Aura** (§2B, permanent ⇒ CTH identity slot is the *only* paintable surface). SotC covered by stance single-icon. Judgement/JotC on row+guide. |
| SHAMAN | 4 generic totem slots (`:89-92`) | Clock display PRESENT (§3B). Spec-specific totem identity comes from the live `GetTotemInfo` icon (`:991-996`), so Magma-vs-Searing face is correct while down. Empty-face fallback spells are wrong-ish (5394 Healing Stream, 3599 Searing) — cosmetic P3. No other left-group gap; shields are stance territory. |
| DRUID | Faerie Fire, Demo Roar, Tiger's Fury, Omen (`:113-116`) | FF/Demo = bear/cat APL upkeep ✓. Omen slot correctly matches proc 16870 via `buff_ids` (`:141-145`) ✓. Missing Lacerate/Rip/Rake debuff slots — row owns them; CTH add optional P3. LoP face absent everywhere (§4B PROBE). |
| ROGUE | SnD, Expose, Feint, Distract (`:119-122`) | SnD/EA = APL upkeep ✓. Feint/Distract have no Forever APL row (PvP tools) — harmless classic carry-over. Garrote/Rupture/Death Mark on main+row ✓. Cutthroat slot absent (row add proposed instead, P2). |
| HUNTER | Traps only (`:95-100`) | Header (`:8-9`) still advertises Summon Hawk + Hunter's Mark tools that are **not declared**; guardian painter dead. HM upkeep is row+guide ✓. **Pet-low/Mend reminder absent (§8) — the operator-called-out hole, and CTH is a candidate surface but hunter_ui badge is the better one (§8).** |

## 8. PET-LOW REMINDER (operator-called-out)

**What exists today: no low-pet/Mend reminder on any surface.**
- Pet badges (`hunter_ui.lua:1656-1815`) show Bestial Wrath duration (player buff,
  `:1687-1689`) and pet Frenzy stacks (pet-unit aura walk `:1733-1742`) — both
  strictly opt-in (`== true`, `:1779-1780`). Neither reads pet health.
- No `UnitHealth("pet")` / `UnitHealthMax("pet")` caller exists in product code
  (grep: zero hits; the only `"pet"` unit read is the Frenzy aura walk above).
- No Mend Pet slot in Utility/Class-Tools/guide (grep `Mend` in
  `hunter_ui.lua, classes/hunter.lua, utility_hud.lua, class_tools_hud.lua,
  forever_guide.lua` = no slot). The only Mend ids in tree are row candidates on the
  `player` HELPFUL row (`aura_icons.lua:353`, e.g. DB2 `136,"Mend Pet"`,
  `13544,"Mend Pet"`) — pet-unit auras cannot match unit=`player` (prior §3).
- No Forever APL casts Mend Pet (corpus grep `mend` in
  `docs/apls_forever_2026-12-10/hunter/` = no rows; pet is `pet_uptime 1`,
  `hunter/dps/defaults.siml:15`). This is a pet-survival reminder, not an APL row.

**Buildable shape (offline-buildable; secrecy fail-closed either way):**
1. Data: `api.UnitHealth("pet")` + `api.UnitHealthMax("pet")` — compat wrappers
   already degrade secret reads to nil (`compat.lua:980-999`); pct guarded exactly
   like the sanctioned health-fraction pattern (`forever_guide.lua:685-709`):
   both numbers, max>0, `canaccessvalue` probed, division only on readable values.
   No-pet/unknown ⇒ hide (never a false Mend cue).
2. Surface: a third hunter_ui pet badge in the existing badge row
   (`badge_row_anchor` chain `hunter_ui.lua:1666-1677`, throttle
   `BADGE_SCAN_INTERVAL=0.2` `:141`, glow window `:142`), Mend Pet icon texture,
   shown only when pet exists and pct ≤ threshold (option; suggest 50%), red/gold
   glow under threshold. Gate like siblings (`hunter_pet_low_badge_enabled == true`,
   options widget). Rejected alternatives: CTH spell slot (paints cooldown only,
   `class_tools_hud.lua:1185-1215` — needs a new painter kind); guide cue (steals
   the rotational GCD advice surface for a non-rotational cast).
3. Secrecy verdict (origin/forever `e52e9b10a`): `UnitHealthMax` carries
   `SecretWhenUnitHealthMaxRestricted` (`UnitDocumentation.lua:1472-1474`) whose
   predicate doc reads *"Guarded APIs and events produce secret values when the
   unit isn't player-controlled"* (`SecretPredicatesDocumentation.lua:125-128`) —
   a hunter's pet is player-controlled, so max-health is expected readable, and
   compat already exposes the exact probe `api.health_max_may_be_secret(unit)`
   (`compat.lua:1489-1506`, wrapping `C_Secrets.ShouldUnitHealthMaxBeSecret`,
   `SecretPredicateAPIDocumentation.lua:289-301`). `UnitHealth` itself carries
   only `SecretReturns=true` with no `SecretWhen*` predicate
   (`UnitDocumentation.lua:1526-1529`) — readability in Forever combat is therefore
   **UNVERIFIED offline**; compat's secret→nil degradation makes the badge
   fail-closed (hidden) in the worst case. Closing probe (in-client, pet summoned,
   in combat):
   `/run print(UnitHealth("pet"), UnitHealthMax("pet"), C_Secrets.ShouldUnitHealthMaxBeSecret("pet"), UnitExists("pet"))`

Shaman totem re-confirmation: see §3B (PRESENT in CTH; synthesis §3 P1 item is
satisfied by the pre-existing CTH totem painters — only fallback-face cosmetics
remain). Warlock: unshipped (6-class scope confirmed in synthesis §9).

## 9. Cross-class consistency + 16-cap

- **Same aura, different faces:** Expose Armor (rogue PRESENT everywhere; warrior
  INTERNAL-only suppressor → CTH slot proposed §7); Battle Shout (warrior row+CTH;
  non-warriors receive it on `player` HELPFUL but their lists lack the id — raid-buff
  faces are caster-only by design today; adding BS/LotP/Windfury-Totem to SHARED is
  a P3 operator decision, §10, with cap cost below); Faerie Fire/Sunder/JoW (own-class
  row PRESENT, other classes' APL-assumed copies STRUCTURAL); SnD (rogue row+CTH),
  seals (paladin stance+CTH), FF/TF/Omen (druid row+CTH), traps (hunter row+CTH),
  totems (shaman CTH-only, correctly not row).
- **Duplicate faces remaining after dedupe:** class-internal bars are off-by-default
  on Forever (§0) — closed. CTH aura slots still duplicate row durations for
  BS/TC/Demo/Sunder, seals/RF, FF/Demo/TF/Omen, SnD/EA. CTH predates the row and
  gives a left-cluster at-a-glance face; keeping both is defensible, but it is a
  *decision the operator should re-confirm* (P3), not a defect.
- **16-cap crowding (`MAX_FRAMES=16`, `aura_icons.lua:126`, expiration-sorted):**
  cap counts *painted* auras, not listed ids, and the `HARMFUL|PLAYER` filter keeps
  other players' debuffs off the row — realistic simultaneous own-debuff counts are
  ≤6 (warrior: Rend/DW/Sunder/TC/Demo/MS; rogue: Rupture/EA/Garrote/Hemo/DM/poison;
  hunter single-target: HM/Serpent/trap/WingClip/Aimed-MS ≈5). Debuff-row crowding
  risk is therefore **low**; the prior Hunter's-Mark-120s concern needs >16 painted
  own debuffs, unreachable single-target. **Buff row is the real risk:** warrior can simultaneously stack BS(180s)+short procs (Bloodthirst 10s, Flurry, Enrage, trinket
  procs from SHARED) — expiration sort puts the 180s Battle Shout last, so it is the
  first crowded out. Mitigation if observed in-client: priority-sort or reserved
  slots for long upkeep buffs (prior P3 stands, now scoped to buffs only).

## 10. Ranked build list (follow-up lane)

**P1 — build first (all offline-buildable; paint = sea-trial confirmation)**
1. [S] Stance Water Shield id: `stance_icon.lua:163` 52127 → 408510 (DB2-verified;
   52127 absent on Forever). Optionally also match trigger 408511.
2. [S] Row add druid Lacerate 1299332 (`aura_icons.lua:396`; DB2/FG-verified).
3. [S] Hunter class serpent ids += Forever ranks 425728–425737
   (`classes/hunter.lua:579-581`; DB2-named, row already carries them `:419`).
4. [S] Shaman guide producer: publish `stormstrike_debuff_active` tri-state from the
   weave scan (`classes/shaman.lua:1959-1963`) so FG AoE CL leg
   (`forever_guide.lua:1901`) can fire. Mirror flameshock alias shape.
5. [M] Pet-low badge (§8 shape): hunter_ui badge, compat health reads, threshold +
   opt-in gate + options widget. Secrecy probe in §8 closes readability; build is
   fail-closed without it.
6. [S] Warrior CTH Expose Armor slot (kind=debuff, EA ladder) — structural suppressor
   visibility (§7).

**P2 — next**
7. [S] Row adds: rogue Cutthroat 462707 → ROGUE buffs; hunter Expose Prey
   1310726+1310532 → HUNTER buffs (keep debuff entry until paint probe, then prune).
   [PROBE] both paint in-client.
8. [S] Paladin CTH Retribution Aura slot (permanent identity slot; ladder §2B).
9. [S-after-probe] Paladin Utility Swift Judgement slot — in-client known-probe picks
   467530 vs 1310994 first (`/run print(GetSpellInfo(467530), GetSpellInfo(1310994))`
   + known checks), then one-row slot.
10. [S-after-probe] Druid Energized 1270842 → DRUID buffs (probe: cast/apply source
    on Forever feral; aura id = 1270842?).
11. [S] Hunter CTH: declare guardian slot **or** delete dead painter+header claim
    (`class_tools_hud.lua:8-9,1159,1271-1276`) — operator pick (prior P3, still open).

**P3 — housekeeping / decisions**
12. [S] Row add warrior Thunderfury 27648 (niche); rogue Riposte 14251.
13. [S] Hunter aspect ids += 25406 (`hunter_ui.lua:121-128`).
14. [M-after-probe] Druid LoP face (probe applied aura id/duration; CTH identity slot
    if permanent); Demo Roar 1310515 Forever-rank probe; stance shield charge-count
    paint (count already captured `stance_icon.lua:433-434`).
15. [M] Weapon-enchant expiry: extend compat wrapper (`compat.lua:2506` discards
    expiration/charges) → WF-imbue/poison-enchant expiry faces [PROBE secrecy first].
16. [Decision] Raid-buff SHARED faces (BS/LotP/WF-totem for non-casters) vs buff-row
    cap; CTH-vs-row duplicate faces (§9); CTH totem empty-face fallback spells
    (5394→Mana Spring ladder primary).

## UNVERIFIED (closing evidence)

1. Pet health readability in Forever combat — probe in §8.4 (one `/run` line).
2. Expose Prey / Strider Kick / Cutthroat / Riposte / Lacerate-1299332 row paint —
   in-client with the aura up (`/run` aura probe on `player`/`target`); DB2
   name+duration+target evidence is in §§4–6, paint is client-side.
3. Swift Judgement cast id (467530 vs 1310994) — known-probe, §10.9.
4. Energized applied-aura id (1270842 timed vs 129051x permanent) and LoP applied id
   (17007 vs 24932) — in-client aura probes with the buff up.
5. Demo Roar Forever rank id (classic ladder vs 1310515) — cast on Forever bear,
   read target aura spellId.
6. Savage Rend (pet-applied) painting under `HARMFUL|PLAYER`; pet/totem ids on the
   `player` row (Furious Howl/Frenzy/Mend) — in-client probe with pet buffs up.
7. Sniper Shot range-buff source id — in-client aura probe with Sniper Shot active.
8. Hunter Summon Hawk true duration vs hardcoded 18 s (`class_tools_hud.lua:37`).

*DB2 evidence: `https://wago.tools/db2/SpellName/csv?build=1.60.1.71091` et al.,
fetched via shell curl 2026-12-13 (SpellName 832 KB / 32,512 rows; SpellDuration;
SpellMisc; SpellEffect). Branch evidence: `origin/forever` e52e9b10a
`Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua`,
`SecretPredicatesDocumentation.lua`, `SecretPredicateAPIDocumentation.lua` via
`git -C /home/sam/wow-ui-source show`. No Era-db substitutions used for Forever ids.*