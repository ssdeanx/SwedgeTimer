# v2.2.8 audit — Forever racials roster + spell ids vs tree (2026-12-13)

READ-ONLY lane (operator addendum: "all the latest racials including the new
ones in wow forever"). No product files touched; this is the only file written.
Branch authority: `origin/forever` @ `e52e9b10a` ("1.60.1 (71309)", 2026-12-05)
in `/home/sam/wow-ui-source`. Checked-out `classic_era` was NOT used as Forever
evidence. Corpus: `docs/apls_forever_2026-12-10/` (wowsims/forever @0bc8bf06).

Prior reads: `bench/audit228_synthesis_2026-12-13.md` §2 (utility gaps, racial
clutter noted `:51-52,65`), `bench/audit228_hud_2026-12-13.md` §3/§4 (16 racials
merged into every class, `:305-312,361-364`), `bench/buildout228_consumables_2026-12-13.md`
(per-family bucket merge precedent, `:103-110,148-151`), tail of `desks/journal.md`
(racials lane queued after combo-points).

## 1. Q1 — Forever playable race roster

**The roster is not enumerated in Lua anywhere on `origin/forever`.** Character
creation is data-driven: `C_CharacterCreation.GetAvailableRaces()` feeds both
race buttons and validation in the Camelot UI
(`Interface/AddOns/Blizzard_CharacterCreate/Camelot/Blizzard_CharacterCreate.lua:1937`
`GetAllValidRaces`, `:1976` `UpdateRaceButtons`; validity at `:1895-1924` via
`classValidRaces`/`IsRaceClassValid`). The returned race data carries
`raceID`, `name`, `fileName`, `factionInternalName`, `isAlliedRace`,
`racialAbilities`, etc. (field census of `raceData.*` in that file) — i.e. the
playable set lives in server/DB2 data this repo does not contain. Any Lua-side
race-name string in the branch is therefore *code retained from Mainline*, not
proof a race is enabled on Forever (the same Camelot folder also exists on
`origin/live`, verified by `ls-tree`).

`UnitRace(unit)` returns `(localizedRaceName, englishRaceName, raceID)`
(`origin/forever:.../Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:2938-2940`);
the "file token" the tree keys on is `englishRaceName` (2nd return). An
alternate token source exists: `C_CreatureInfo.GetRaceInfo(raceID)` returns
`RaceInfo{raceName, clientFileString, raceID}`
(`CreatureInfoDocumentation.lua:104-115,165-173` @origin/forever).

### Races with Forever evidence (token = UnitRace english name)

| Race | Token (source) | Forever evidence |
|---|---|---|
| Human | `Human` (`aura_icons.lua:476`) | `race human` ×4: `paladin/protection/defaults.siml:8`, `paladin/retribution/builds/holy_shock.siml:8`, `unsealed_wrath.siml:8`, `priest/dps/defaults.siml:6` |
| Orc | `Orc` (`aura_icons.lua:472`) | `race orc` `hunter/dps/defaults.siml:7`; `Race.RaceOrc` `warrior/dps/presets.ts:241`, `warrior/protection/presets.ts:139`; `"race": "RaceOrc"` warlock builds ×5 (`warlock/dps/builds/destro.build.json:25` + 4 siblings) |
| Dwarf | `Dwarf` (`aura_icons.lua:477`) | `race dwarf` `shaman/enhancement/defaults.siml:7` |
| Night Elf | file `NightElf`, localized `"Night Elf"` (`aura_icons.lua:482-483`) | Priest sim gates on the NE racial: `var $Night Elf = spell(elunes_light).is_known` (`priest/dps/defaults.siml:79-81`), `cast elunes_light if $night_elf` (`:96`) |
| Undead (Scourge) | file `Scourge` classic / `Undead` (`aura_icons.lua:479-480`) | `"race": "RaceUndead"` ×2 (`priest/healer/builds/disc_testing.build.json:17`, `holy_testing.build.json:17`) |
| Tauren | `Tauren` (`aura_icons.lua:481`) | `Race.RaceTauren` (`druid/feralbear/presets.ts:54`, `feralcat/presets.ts:48`) |
| Troll | `Troll` (`aura_icons.lua:473`; token string itself UNCONFIRMED offline) | `var $Troll = spell(shadowguard).is_known` (`priest/dps/defaults.siml:78`) |
| Gnome | `Gnome` (`aura_icons.lua:478`; token string UNCONFIRMED offline) | `var $Gnome = spell(eureka).is_known` (`priest/dps/defaults.siml:82-84`), `cast eureka if $Gnome` (`:97`); rogue JSON `spellIsKnown 1259812` (`rogue/dps/default.apl.json:62-63`) |
| **Skyborne — Windshaper variant** | sim token `windshaper_skyborne` / `RaceWindshaperSkyborne`; UnitRace file token tree-asserted `WindshaperSkyborne` (`aura_icons.lua:487-489`) — **UNCONFIRMED offline, probe P3** | `race windshaper_skyborne` (`druid/balance/defaults.siml:6`, `shaman/elemental/defaults.siml:7`); `"race": "RaceWindshaperSkyborne"` (`docs/apls_2026-11-03/shaman/enhancement/testing.build.json:28`, `shaman/elemental/testing.build.json:24`) |
| **Skyborne — High Order variant** | tree-asserted `HighOrderSkyborne` / `"High Order Skyborne"` (`aura_icons.lua:485-486`) — **UNCONFIRMED offline, probe P3** | "Only High Order Skyborne knows Read Leyline" (`druid/balance/defaults.siml:87,113-114`); branch tutorial data `Skyborne = 92460` (`origin/forever:.../Blizzard_NewPlayerExperience/Camelot/Blizzard_TutorialData.lua:278`) |

In-repo corroboration for Skyborne: `docs/research/forever_beta.md:12` —
"New race: Skyborne (Alliance/Horde variants). New race/class combos include
Human Hunter, Undead Paladin, Dwarf Shaman, etc." Mage Skyborne talent presets
exist in-corpus (`mage/dps/presets.ts:39-45`, used at `mage/dps/spec.ts:135-136`).

### Races tracked in tree but with NO Forever evidence found

- **Draenei** (`aura_icons.lua:474`, Gift of the Naaru) and **BloodElf**
  (`aura_icons.lua:475`, Arcane Torrent): zero hits in the Forever corpus race
  census (every `race:`/`"race":`/`Race.` field extracted — census in §1 table
  above is complete for the corpus) and zero racial casts for them in any
  Forever APL. Their presence in-tree is classic-line (TBC-family) support.
  Forever-playable? **UNVERIFIED** (probe P1).
- **Worgen, Goblin, Pandaren, all allied races, Dracthyr, Earthen, Harronir**:
  no Forever corpus evidence at all. The branch retains Mainline-shared
  handling — e.g. druid-cat model branches for `"Worgen"`/`"Harronir"`/
  `"BloodElf"` in the Camelot character-create file
  (`Blizzard_CharacterCreate/Camelot/Blizzard_CharacterCreate.lua:1413,1443,1461`)
  with identical branches in the Mainline folder of the same branch
  (`Mainline/Blizzard_CharacterCreate.lua:1305,1359,1365`). Since the roster is
  DB2-driven (`:1937,1976`), these strings prove nothing about enablement.
  **No evidence found; probe P1 closes it.**

### Explicit answer: races beyond the standard retail set?

**Yes — exactly one new race family: Skyborne, in two variants**
(Windshaper Skyborne + High Order Skyborne), evidenced by
`docs/research/forever_beta.md:12`, corpus `race windshaper_skyborne`
(`druid/balance/defaults.siml:6`) and the High Order Read Leyline gate
(`druid/balance/defaults.siml:87,114`). No other non-retail race was found in
the corpus, the Forever spec doc (`docs/SwedgeTimer 2 — WoW_ Forever ...md` —
`grep -i race` returns only false hits: "Grace"/"COUP_DE_GRACE" substrings), or
`docs/wowforeverguides/` (zero `UnitRace`/racial hits). Searched: full corpus
race-field census, spec doc, guides, `origin/forever` Camelot folders.

Note the operator's suspicion is also right at the *spell* level: several
classic racials have **new Forever ids/names** (Elune's Light replaces/
supplements Shadowmeld, Eureka! replaces Escape Artist, new Stoneform/
WOTF/Will-to-Survive ids) — §2. The tree already partially carries these.

## 2. Q2 — Racial abilities per race (Forever-first)

Kinds: **CD** = active cooldown (Utility-trackable), **BUFF** = duration aura
applied by the cast (aura-row-trackable, usually same id), **TOGGLE** =
persistent buff, **PASSIVE** = no spell to track. Corpus name-only entries list
the name; an id is only claimed where a numeric cite exists.

| Race | Racial | Kind | ID(s) | Source |
|---|---|---|---|---|
| Orc | Blood Fury | CD+BUFF | 20572 | Cast in `CD: Racials`: `warrior/dps/arms.apl.json:57`, `fury.apl.json:53`, `warrior/protection/default.apl.json:58`; name `cast blood_fury` `shaman/elemental/defaults.siml:100` |
| Troll | Berserking | CD+BUFF | 20554 | Same `CD: Racials` rows (above); `cast berserking` `shaman/elemental/defaults.siml:101` |
| Troll (priest only) | Shadowguard | CD+BUFF | **UNCONFIRMED** (no numeric cite in corpus) | `var $Troll = spell(shadowguard).is_known`, prepull cast (`priest/dps/defaults.siml:78,90`). Absent from tree (§3). Priest is not a shipped class (6-class scope) |
| Tauren | War Stomp | CD | 20549 (classic id; no Forever corpus cast found) | Tree-only: `utility_hud.lua:162`, `aura_icons.lua:481`, `classes/paladin.lua:2822`. Forever id UNCONFIRMED |
| Undead | Will of the Forsaken | CD | 7744 classic; **1259821 tree-asserted Forever id, name↔id UNCONFIRMED** | Corpus casts 1259821 unnamed in warlock `Cooldowns` groups (`warlock/dps/builds/destro.build.json:1957` castSpell — in a `RaceOrc` build, `:25`, so even the race link is unproven). Tree: `utility_hud.lua:163`, `aura_icons.lua:479-480` |
| Dwarf | Stoneform | CD+BUFF | 20594 classic; **1259813 Forever cast (unnamed in corpus), name↔id tree-asserted** | Cast in `CD: Racials` (`warrior/dps/arms.apl.json:57`, `protection/default.apl.json:58`). Tree: `utility_hud.lua:164`, `aura_icons.lua:477` |
| Gnome | Escape Artist | CD | 20589 (classic; no Forever corpus cast) | Tree-only: `utility_hud.lua:165`, `aura_icons.lua:478`. Forever successor is Eureka! (next row) |
| Gnome | Eureka! ("Gnome Eureka") | CD+BUFF (energy) | **1259812** | Rogue APL named variable + casts: `rogue/dps/default.apl.json:23,62-63`; priest `cast eureka` (`priest/dps/defaults.siml:97`). Client name "Eureka!" per `classes/rogue.lua:2875-2877` (in-tree cite of wowsims/forever client spell table — not re-verifiable in this repo's corpus) |
| Night Elf | Shadowmeld | CD | 20580 classic (+58984 retail ladder) | No Forever corpus cast; sims use Elune's Light instead. Tree: `utility_hud.lua:167`, `aura_icons.lua:482-483`. Forever existence UNVERIFIED |
| Night Elf | Elune's Light | CD+BUFF | **1259799** | Casts: `druid/feralbear/adaptive.apl.siml:45`, `feralcat/adaptive.apl.siml:184`, `priest/dps/defaults.siml:96`, rogue JSON (`rogue/dps/default.apl.json:19-22`), warrior `CD: Racials` (`arms.apl.json:57`) |
| Human | Perception | TOGGLE buff | 20600 (classic) | No Forever corpus cast (a toggle sims rarely model). Tree: `utility_hud.lua:170`, `aura_icons.lua:476`. **Misnamed in paladin candidates** (§3) |
| Human | Will to Survive | CD | **1259719 + 59752 — both tree-only, UNCONFIRMED** (zero corpus census hits) | Tree: `utility_hud.lua:169`, `aura_icons.lua:476`; `CHANGELOG.md:50` asserts Forever 1.60.1 ids without a corpus cite |
| Draenei | Gift of the Naaru | CD+BUFF | 28880 (classic/TBC) | No Forever evidence (§1). Tree: `utility_hud.lua:171`, `aura_icons.lua:474` |
| BloodElf | Arcane Torrent | CD | 28730 (classic/TBC) | No Forever evidence (§1). Tree: `utility_hud.lua:172`, `aura_icons.lua:475` |
| Skyborne (High Order) | Read Leyline | CD (prepull, 1.5s GCD) | name confirmed; **1259705 name↔id UNCONFIRMED** (mage APL casts 1259705 unnamed: `mage/dps/arcane.apl.json:18`, in the Evocation group) | `cast read_leyline if spell(read_leyline).is_known` (`druid/balance/defaults.siml:89,114`, GCD note `:75`). Tree: `utility_hud.lua:173`, `aura_icons.lua:484-486` |
| Skyborne (Windshaper) | Skysight | kind **UNCONFIRMED** | **1259686 tree-only, UNCONFIRMED** (zero corpus hits) | Tree: `utility_hud.lua:174`, `aura_icons.lua:484,487-489`; `CHANGELOG.md:50` |
| Skyborne (both) | Walk on Air | kind **UNCONFIRMED** | **1259416 tree-only, UNCONFIRMED** (zero corpus hits) | Tree: `utility_hud.lua:175`, `aura_icons.lua:484-489`; `CHANGELOG.md:50` |

Corpus census method: all `race` fields, all `cast <name>` rows, all
`1259[0-9]{3}` ids and every brief-list deathknight-name grep over
`docs/apls_forever_2026-12-10/` (see §1). The only other `1259xxxx` family hits
are mage `1259705` (above/Evocation-group, 21 hits) and warlock `1259821`
(10 hits, above) — no other hidden racial ids in the corpus.

Pure passives (weapon-skill/stat racials) exist sim-side but carry no
trackable spell; nothing to slot.

## 3. Q3 — Current tree inventory

### utility_hud.lua — RACIAL_SLOTS + merge (the ungated merge)

- `UH.RACIAL_SLOTS` = 16 slots, `utility_hud.lua:159-176`: Blood Fury 20572
  `{20572,33697,33702,23234}` (`:160`), Berserking 20554 `{20554,26297,26635}`
  (`:161`), War Stomp 20549 (`:162`), WOTF 7744 `{7744,1259821}` (`:163`),
  Stoneform 20594 `{20594,1259813}` (`:164`), Escape Artist 20589 (`:165`),
  Eureka! **spell=1259823** `{1259823,1259812}` (`:166`), Shadowmeld 20580
  `{20580,58984}` (`:167`), Elune's Light 1259799 (`:168`), Will to Survive
  1259719 `{1259719,59752}` (`:169`), Perception 20600 (`:170`), Gift of the
  Naaru 28880 (`:171`), Arcane Torrent 28730 (`:172`), Read Leyline 1259705
  (`:173`), Skysight 1259686 (`:174`), Walk on Air 1259416 (`:175`).
  **No race-token field exists on any racial slot.**
- `UH.get_slots(class)` (`:501-520`) merges base + **all 16 racials into every
  class unconditionally** (`:511-513`), then consumables (`:514-516`,
  consumables-lane precedent). Audit claim verified exactly.
- Gating today is *only* the spell-known gate at layout: `want =
  is_slot_known(icon.slot) and rawget(db,"utility_hud_show_"..key) ~= false`
  (`utility_hud.lua:790-793`); `compute_spell_known` returns true if **any**
  id in `slot.ids` is known (`:439-446`), else name/state probes with
  fail-visible on "unknown" (`:452-472`). So another race's racial hides only
  when the client definitively answers "not known" for every id *and* the
  name; an "unknown" answer **shows** it. `utility_hud.lua` contains **zero**
  `UnitRace` reads (grep count 0).
- Dashboard cost: `ability_section` enumerates `UH.get_slots` per class
  (`dashboard.lua:1725,1806-1807`), so 16 racial toggle cards are offered on
  every class dashboard regardless of race (hud audit `:361-364`).

### aura_icons.lua — race-token gated (the correct pattern, already built)

- `A.RACIAL` token table (`aura_icons.lua:471-490`): Orc `:472`, Troll `:473`
  `{26297,20554,26635,20555,20557,20558}`, Draenei `:474`, BloodElf `:475`,
  Human `:476` `{20600,1259719,59752}`, Dwarf `:477`, Gnome `:478`
  `{20589,1259812,1259823}`, Undead+Scourge `:479-480`, Tauren `:481`,
  NightElf+`"Night Elf"` `:482-483`, Skyborne `:484`, HighOrder ×2 keys `:485-486`,
  Windshaper ×3 keys `:487-489`.
- `A.racial_ids(token)` secret-refusing (`:663-672`); `A.build_buff_list`
  merges **own race only** (file token + localized, deduped) into the class
  buff list (`:676-688`); `A.player_race_tokens()` reads raw `_G.UnitRace`
  pcall'd with `is_secret` guards (`:697-713`, guard helper `:529-539`).
  Called once at row build: `A.state.lists` built at `:1497-1502` under a
  `lists == nil` latch (`:1488`) — see §5 secret risk.

### Elsewhere in product tree (non-Libs)

- `classes/paladin.lua:2819-2828` `CD_RACIAL_CANDIDATES` — paladin CD-row
  racial probe, **classic ids only** (20594/20572/26297/20549/28730/20600/
  28880/7744), missing every Forever id (1259813/1259799/1259812/1259821/
  1259719, Escape Artist, Shadowmeld, Skyborne) and mislabels 20600 as
  "Every Man for Himself" (`:2824`) — 20600 is Perception everywhere else in
  tree (`utility_hud.lua:170`, `aura_icons.lua:476`).
- Guide/class consumers (Forever): Blood Fury/Elune's Light/Eureka! wired in
  rogue (`classes/rogue.lua:1288-1297,1322-1344,2429-2431,2848-2877`) +
  `rogue_guide.lua:369-371,1893-1896`; Elune's Light in druid
  (`classes/druid.lua:442-445,2900-3009,4192-4197`, name UNCONFIRMED-flagged
  in-tree at `:4197`). Berserking haste ids in shaman weave:
  `{20554,26285,26284}` (`classes/shaman.lua:41`) — a **third** Berserking
  ladder, disjoint from UH/aura's `{26297,26635,20555,20557,20558}`.
  Blood Fury prepulls: `classes/warrior.lua:805-828` (Era-only row, Forever
  deliberately not carried — see its source note), `classes/shaman.lua:5374-5375`
  (SoD), `classes/hunter.lua:4774-4775` (SoD), `classes/rogue.lua:3460-3461`.
  `diag.lua:115` probes 20572 only.
- `stance_icon.lua`, `class_tools_hud.lua`, `hud.lua`: **zero** racial
  handling (grep `racial|UnitRace` count 0 in stance/CTH; `forever_guide.lua:1387`
  comment only: "item/racial actions have no guide cue surface").
- `compat.lua`: **no UnitRace wrapper** (grep 0) — aura_icons reads the raw
  global itself. No race-token helper exists to reuse for UH gating.

## 4. Q4 — Gap table + sized v2.2.8 build list

| # | Race × racial | Status | Evidence / note |
|---|---|---|---|
| G1 | Gnome Eureka! primary id | **WRONG-PRIMARY suspect** | UH `spell=1259823` (`utility_hud.lua:166`); corpus cast is 1259812 (`rogue/dps/default.apl.json:23`). 1259823 has zero corpus hits — may be the buff/aura id. Icon reads `slot.spell` (`utility_hud.lua:905`); Forever CD query is name-first (`compat.lua:2818-2820`) so the swipe may survive, the icon may not |
| G2 | Dwarf Stoneform primary id | **WRONG-PRIMARY suspect (Forever)** | UH primary 20594, Forever cast 1259813 (`utility_hud.lua:164`). Same icon/query split as G1 |
| G3 | Undead WOTF Forever id 1259821 | **UNCONFIRMED name↔id** | Cast unnamed, in an Orc build (§2). Ladder position second (`utility_hud.lua:163`) |
| G4 | Human Will to Survive 1259719/59752 | **UNCONFIRMED ids** | Zero corpus hits (§2 census) |
| G5 | Skyborne Read Leyline 1259705 | **UNCONFIRMED name↔id** | Name corpus-confirmed, id only from mage Evocation-group cast (§2) |
| G6 | Skyborne Skysight 1259686, Walk on Air 1259416 | **UNCONFIRMED ids + kind** | Tree-only (`utility_hud.lua:174-175`, `CHANGELOG.md:50`) |
| G7 | UH race gating | **MISSING** | All 16 racials merge into every class (`utility_hud.lua:511-513`); no token field; dashboard clutter. Known-gate is the only filter (§3) |
| G8 | Paladin CD racial probe | **SKELETON/stale** | Classic-only candidates + wrong 20600 label (`classes/paladin.lua:2819-2828`) |
| G9 | Berserking/Blood Fury ladders | **SCATTERED** | Three disjoint ladders: UH `:160-161`, aura `:472-473` (adds 20555/20557/20558, zero corpus hits), shaman weave `classes/shaman.lua:41` (26284/26285); TBC Berserking cited as 26296 in `docs/bench/rotation_gap_vs_apl_2026-10-20.md:322,431` vs tree 26297. 33702/23234 also zero-hit tree-only |
| G10 | Troll-priest Shadowguard | **MISSING**, id UNCONFIRMED | Corpus name only (`priest/dps/defaults.siml:78,90`); priest unshipped → defer |
| G11 | Worgen/Goblin/Pandaren/allied/Dracthyr/Earthen/Harronir racials | **UNKNOWN — no evidence playable on Forever** | §1. Do not build offline |
| G12 | Draenei/BloodElf Forever presence | **UNVERIFIED** | Tracked classic-side; zero Forever corpus evidence (§1) |
| G13 | Aura racial merge secret-at-init | **RISK** | Lists latched once (`aura_icons.lua:1488,1497-1502`); secret tokens at build ⇒ racials absent all session (§5) |

IN TREE and corpus-confirmed (no gap): Blood Fury 20572, Berserking 20554,
Elune's Light 1259799, Eureka! cast id 1259812 (in ladders, see G1), Read
Leyline name (id G5), War Stomp/Stoneform-classic/Escape Artist/Shadowmeld/
Perception/Gift/Arcane Torrent classic ladders (Forever existence per-row in §2).

### Proposed build list (Forever-first; utility slot = active-CD racials,
buff-row = duration/buff ids, same split the tree already uses)

1. **[S] Eureka!/Stoneform primary swap + paladin label fix.** Make 1259812
   the Eureka primary (keep 1259823 in `ids` until P2 names it); fix
   `classes/paladin.lua:2824` comment (20600 = Perception). Offline-buildable
   today: both ids already in both ladders; Era is unaffected (no Eureka on
   Era); Forever name-first query (`compat.lua:2818-2820`) unchanged.
2. **[S] UH race gating** (G7): add a race-token set to each RACIAL_SLOTS row
   (tokens from `A.RACIAL` keys, `aura_icons.lua:471-490`) and filter in
   `UH.get_slots` via a secret-guarded UnitRace read modelled on
   `A.player_race_tokens` (`aura_icons.lua:697-713`) — unknown/secret =
   fail-visible (current behaviour) or fail-closed (orchestrator call).
   Dashboard cards then only offer own-race racials. Consumables precedent:
   shared-code merge in `get_slots` (`utility_hud.lua:514-516`).
3. **[S–M] Aura racial rebuild on secret-nil** (G13): if tokens were
   nil/secret when `A.state.lists` latched (`aura_icons.lua:1488-1502`),
   rebuild the racial portion on combat-end/regen-enabled (aura driver
   already retries containers OOC, `:1515-1521`). Probe P4 decides necessity.
4. **[M] Per-family racial ladders** (G2–G6, G9): resolve racial primaries per
   family bucket exactly like `UH.resolve_consumable_slot`
   (`utility_hud.lua:255-272`) — FOREVER primaries 1259813/1259821(or 7744)/
   1259812/1259719(?) vs CLASSIC primaries 20594/7744/20589/59752. **Blocked
   on probe P2** for 1259821/1259719/1259823/1259705-name and P3 for
   1259686/1259416 kinds; ship each bucket row only when its probe answers.
5. **[M] Ladder unification** (G9): one cited Berserking/Blood Fury ladder
   source shared by UH/aura/shaman-weave/paladin candidates (aura §3 of
   synthesis flagged hand-maintained table drift generally). Blocked on P2
   names for 26284/26285/26296-vs-26297/26635/20555/20557/20558/33702/23234.
6. **[S, deferrable] Shadowguard skeleton** (G10): priest unshipped; add only
   if/when a priest lane opens. No id until probe.
7. **[L, probe-gated] Any newly-playable race** (G11/G12): if P1 shows
   Worgen/Goblin/Pandaren/allied/Dracthyr/Earthen/Harronir/Draenei/BloodElf
   enabled on Forever, tokens + racials are new data (all ids UNCONFIRMED
   until probed) — do not guess from retail memory.

## 5. Q5 — Class isolation + secret regime

- **Class isolation: clean.** Racial slots are shared code, not `ST.<CLASS>`:
  `UH.RACIAL_SLOTS` (`utility_hud.lua:159-176`) merged for any class in
  `get_slots` (`:501-520`, class only selects the base list at `:502`);
  `A.RACIAL` (`aura_icons.lua:471-490`) merged parametrically by
  `build_buff_list(class_token, race_token, ...)` (`:676-688`). No cross-class
  coupling is needed for any §4 item except G8, which is paladin-local by
  design (`classes/paladin.lua:2819-2828`). Consumables precedent confirms the
  pattern (shared merge, class variance in data,
  `bench/buildout228_consumables_2026-12-13.md:148-151`).
- **UnitRace secrecy (branch-cited):** on `origin/forever`,
  `UnitRace` carries `SecretWhenUnitIdentityRestricted = true`
  (`UnitDocumentation.lua:2928`), `SecretArguments = "AllowedWhenUntainted"`
  (`:2929`), `MayReturnNothing` (`:2927`). So on Forever, in the identity-
  restricted regime, `UnitRace("player")` returns **secret strings** — any Lua
  arithmetic/comparison/table-index on them is the Lane-1 violation the spec
  doc warns about (`docs/...Specification.md:12`).
- Tree posture today: aura path is correctly guarded (`is_secret` before any
  use: `aura_icons.lua:529-550,663-666,706-711`) but **latches once** —
  `A.state.lists` built at first init (`:1488-1502`) with no rebuild if tokens
  came back secret/nil (G13). UH path never reads race at all (known-gate by
  spell id/name, fail-visible on unknown `utility_hud.lua:457-458,467-469`) —
  secret-safe by indirection, at the cost of G7 clutter.
- `C_CreatureInfo.GetRaceInfo` has **no** `SecretWhen*` predicate, only
  `SecretArguments = "AllowedWhenUntainted"`
  (`CreatureInfoDocumentation.lua:104-115` @origin/forever) — but it needs a
  numeric raceID, and `UnitRace`'s raceID return (`UnitDocumentation.lua:2940`)
  is under the same identity restriction. Whether the *player's own* identity
  is restricted in combat on Forever is **UNVERIFIED offline** (probe P4).

## 6. Verdicts

(a) **Roster verdict: standard races + ONE new race family.** Playable-on-
Forever evidence exists for Human, Orc, Dwarf, Night Elf, Undead/Scourge,
Tauren, Troll, Gnome (§1 table cites) **plus Skyborne (Windshaper + High
Order variants)** — the "new ones" the operator suspects are real, and the
tree already carries Skyborne tokens/ids (`aura_icons.lua:484-489`,
`utility_hud.lua:173-175`) albeit with UNCONFIRMED ids (G5/G6). No evidence
for Draenei/BloodElf/Worgen/Goblin/Pandaren/allied/Dracthyr/Earthen/Harronir
being enabled on Forever; roster is DB2-driven (`GetAvailableRaces`,
Camelot `:1937,1976`) so only probe P1 can close that. New Forever *spells*
for old races confirmed: Elune's Light 1259799, Eureka! 1259812; probable:
Stoneform 1259813.

(b) **Gap count:** 16 UH racial slots (all merged ungated — G7), 12 race
tokens in aura (18 keys incl. aliases/variants). Gaps: **2 wrong-primary
suspects** (G1/G2), **5 UNCONFIRMED Forever ids/names** (1259823, 1259821,
1259719+59752, 1259705-name, 1259686, 1259416 — 6 ids counting 59752),
**1 missing racial** (Shadowguard, unshipped class), **1 stale class-local
probe** (paladin, G8), **1 scattered-ladder family** (G9), **8 races
unverified** (G11/G12), **1 secret-latch risk** (G13). Zero Forever-confirmed
racials are wholly absent from the tree for the six shipped classes.

(c) **Ranked build list:** §4 items 1 [S] → 2 [S] → 3 [S–M] → 4 [M, probe-
gated] → 5 [M, probe-gated] → 6 [defer] → 7 [L, probe-gated only].

(d) **UNVERIFIED probes (exact `/run` commands, Forever client):**

- **P1 roster** (closes G11/G12): `/run for i=1,60 do local r=C_CreatureInfo.GetRaceInfo(i) if r then print(i, r.raceName, r.clientFileString) end end`
  and per character `/run print(UnitRace("player"))`.
- **P2 id names** (closes G1–G6, G9 names): `/run for _,id in ipairs({1259823,1259812,1259813,1259821,1259719,59752,1259705,1259686,1259416,26297,26296,26285,26284,26635,20555,20557,20558,33702,23234}) do print(id, C_Spell.GetSpellName(id)) end`
  (run on a character of the matching race where a spell is race-locked).
- **P3 Skyborne tokens** (closes §1 token UNCONFIRMEDs): on each Skyborne
  variant `/run print(UnitRace("player"))`.
- **P4 race-token secrecy** (closes §5/G13): out of combat and in combat,
  `/run print(UnitRace("player"))` — compare; if either answer is a secret
  value the print shows it as such in the Forever client (exact surface
  UNVERIFIED; the addon-side check is `api.is_secret`, `aura_icons.lua:706-711`).
- **P5 Shadowguard** (G10, only if priest lane opens): Troll priest, open the
  spellbook and confirm the Shadowguard spell name/id in-client; no id is
  asserted here.
- **P6 Forever spell existence** for tree-only classic ids on Forever
  (War Stomp 20549, Escape Artist 20589, Shadowmeld 20580, Perception 20600):
  covered by the P2 loop shape on characters of those races.
