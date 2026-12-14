# SwedgeTimer 2.2.9 prep - Forever buff/proc census + Hunter Summon Hawk (2026-12-14)

READ-ONLY census lane (desk forever-census). No addon code edited. Operator ask:
deep polish for 2.2.9 focused on WoW Forever; Summon Hawk in the buff/proc icon
group (corrected headline - NOT Aspect of the Hawk); find other classes missing
important procs/buff durations. Talent guard is a hard requirement for Summon Hawk.

First-reads done per brief: AGENTS.md (incl. WoW MCP section), desks/journal.md
WoW wave close, bench/lessons.md tail, bench/audit228_synthesis_2026-12-13.md
section 3, bench/audit228_auras_2026-12-13.md, bench/audit228_polish_functional_
2026-12-13.md. Items those audits settled (Battle Shout 11551 ladder + 181s cap,
JotC 21183, Righteous Fury in LONG_BUFFS, Prowl 9913, Death Mark 1325758/1316709,
flask long row, totem slot clocks not auras) are NOT re-reported except where the
sweep found new evidence. Line numbers below are this lane's, verified 2026-12-14
against the current tree (post-2.2.8 buildouts; aura tables have moved since the
audit cites).

## 0. Method + the MCP verdict in one paragraph (read first)

Evidence sources, in authority order: (1) wago wowf DB2 1.60.1.71091 CSVs fetched
this lane (SpellName, SpellMisc, SpellDuration, SpellEffect, SkillLineAbility,
SpellAuraOptions, Talent, TraitNodeEntry) - every id/duration/effect claim below
quotes a joined row; (2) WoW MCP flavor=forever via Code Mode (catalog enumerated
29 tools.wow.* tools; calls quoted verbatim in section 5); (3) woW-ui-source
branch origin/forever via git show/grep; (4) wowsims/forever sim source fetched
raw (summon_hawk.go); (5) in-tree code.

PLAIN MCP STATEMENT (Summon Hawk): the MCP indexes (API functions + Blizzard
Forever UI source) contain NO Summon Hawk spell/ID data. This lane reproduced the
orchestrator spot-check exactly: wow_api_search "Summon Hawk" -> No API function
matching "Summon Hawk" in WoW Forever (Camelot); wow_ui_grep "Summon Hawk" and
"1293241|1293525|1293526|1293527|1221416" -> No matches across 4494 file(s);
wow_ui_grep "Hawk" -> only Grull Hawkwind NPC entries
(Blizzard_NewPlayerExperience/Camelot/Blizzard_TutorialData.lua:294,312);
wow_icon_search "hawk" -> 40 mount icons (inv_hawkstridermount_* etc.), no spell
icon. Summon Hawk is Forever-custom content: its ids live in DB2, not in Blizzard
UI source. Every Summon Hawk id claim below is therefore MCP-SILENT and rests on
DB2 + wowsims/forever + in-tree guide ids. No MCP citation is invented for these
ids. Where MCP does apply (reading APIs, spell-known/talent probes, standard
spells Blizzard hardcodes), returns are quoted in section 5.

## 1. SUMMON HAWK deep-dive (headline)

### 1.1 What Summon Hawk is (DB2 + sim, MCP-SILENT)

Cast ranks 1293241 / 1293525 / 1293526 / 1293527 (SpellName "Summon Hawk", all four;
SkillLineAbility SkillLine 50, ClassMask 4 = Hunter; SpellMisc Icon 132158,
DurationIndex 0). Effects per rank (EffectIndex 0-3): E0 Effect 2 school-damage
dive (BasePoints 32/47/85/108 by rank - the dive damage), E1 Effect 32
TriggerSpell 1312639, E2/E3 Effect 3 dummy (BasePoints 2 and 5). No Effect 6
(APPLY_AURA) to the caster on any rank.

Triggered spell 1312639 ("Summon Hawk", DurIdx 0, Effect 3 dummy only): the
script carrier between cast and summon. Triggered spell 1293248 ("Summon Hawk",
DurIdx 85 = 18000 ms): E0 Effect 28 Misc0 264850 (creature), Misc1 6837, BasePoints
1 - a creature SUMMON, not an aura. Sim agrees mechanically (raw fetch
github.com/wowsims/forever/sim/hunter/summon_hawk.go): "var hawkSummon =
spellData.SummonHawkTriggered.ByID(1293248)" / "The creature the dive leaves
behind, up for 18 s" / talent gate "if !hunter.Talents.SummonHawk { return nil }"
/ count from EffectN(3) (= DB2 E3 BasePoints 2) / round-robin replacement
("one past the count replaces the one with the least time left"). So: BM talent,
instant dive, leaves a guardian hawk (pet-like creature, 18 s, max 2 + main pet)
swinging in melee. There is NO player aura for an active hawk in DB2.

Enchanted Flare chain (separate hunter talent family, SkillLine 163): 1221404
("Enchanted Flare", 30 s, summons creature 238619 via Effect 28 + Effect 64
triggers 1221416 on caster) -> 1221416 (DurIdx 39 = 2000 ms, Effect 6 Aura 635,
target caster): a real 2 s self proc buff. This is the ONLY hawk-adjacent id that
is a player aura.

### 1.2 What paints today, surface by surface

(a) Aura row (A.BUFFS.HUNTER, aura_icons.lua:388-408): 1293241, 1293525-1293527
(:400) + dump line :405 carries 1293248 and 1221416 (comment calls 1221416
"Summon Hawk triggered" - MISLABEL, new find: DB2 names 1221416 "Enchanted
Flare"). Verdict per DB2 effects: cast ids (1293241/1293525-27) apply no self
aura -> never paint; 1293248 is a creature summon -> never paints on unit
"player"; 1221416 DOES paint (2 s Enchanted Flare proc, presence only - the
container shows applications text only for stacking auras,
origin/forever Blizzard_CustomAuraButton.lua:442-447 "local applications =
auraData.applications ... text = applications", and this aura is not the hawk
count). Net today: the buff row shows NO hawk count and NO hawk uptime. The
operator ask ("hawk in buff/procs group so its easier to keep track of") is
UNMET by the current id list - not a missing-rank problem, a wrong-surface
problem (guardian creature, not aura).

(b) Utility HUD summon_hawk slot (utility_hud.lua:73, spell 1293241 ids
{1293241,1293525,1293526,1293527}): paints from the CTH cast-event clock, not the
client - class_tools_hud.lua:40 HAWK_DURATION = 18, :404-417 record_hawk_cast
(on UNIT_SPELLCAST_SUCCEEDED matching id-or-name "Summon Hawk", :439-467,
HAWK_MAX_ACTIVE = 2), utility_hud.lua:1333-1340 border green = 1 hawk / gold =
2 hawks + cooldown swipe + remaining text from soonest expiry. This WORKS but
(1) lives in the right-side Utility group, not the buff row; (2) is synthetic -
a cast made while the recorder is off (reload, disabled module, secret
spell_id dropped at class_tools_hud.lua:457-459) desyncs it; (3) shows no talent
guard - the slot paints its icon/cooldown shell for any hunter (texture-less on
clients without the spell).

(c) Guide: split key spaces. classes/hunter.lua:549-551 summon_hawk_ids is an
EMPTY get_tab (comment :537-548: deliberately empty, CLIENT-UNCONFIRMED, pin
owned by tests) -> hawk_current_id nil (:3324-3327) -> inputs.hawk_known = false
(:3918) and hawk_remaining_cd = (0,nil) via get_guide_cooldown(nil) (:3926), but
inputs.hawk_active_count IS fed from CTH when Forever + CTH ready (:3920-3924).
The class engine F1 arm therefore cannot fire known=true through this path.
forever_guide.lua evaluator (:1407, :1480) uses different keys
(summon_hawk_known / summon_hawk_remaining_cd) which NOTHING in classes/hunter
writes (tree grep: only forever_guide.lua consumes them); it still works because
is_known (forever_guide.lua:81-101) falls back to a live api.is_spell_known probe
over FG.SPELLS.SUMMON_HAWK ids (forever_guide.lua:136). Result: two engines, two
key names, one dead-looking arm each; the Forever evaluator arm is the live one.

(d) Hawk badge stub: aura_icons.lua:185-188 constants (HAWK_SPELL_ID 1293241),
state field :255, and update_hawk_badge :1816-1821 is a deliberate always-hide
("tracked on Utility HUD (never overlaid on the AuraContainer)", called from
:1744, :1809, :2029; also called by CTH after each recorded cast,
class_tools_hud.lua:465-467). The wiring exists; the painter was never built.
This stub is the seam the recommendation below uses.

(e) HUD Forever slots hawk/aspect_hawk (config_presets.lua:865-866 defaults
false; templates :1027-1050): these are the forever_guide action keys ("hawk" =
Summon Hawk, forever_guide.lua:619 swipe map hawk -> summon_hawk; "aspect_hawk"
= Aspect via cooldown key "hawk" :621 - note the collision). They are guide/HUD
rotation slots, separate from both the aura row and the UH clock.

### 1.3 Recommendation (exact mechanism, talent-guarded)

RECOMMENDED ADD (implementer lane): revive the hawk badge as a synthetic
count badge seated in the buff-row band, driven by the existing CTH recorder -
NOT by new aura ids (DB2 proves none exist).

1. Guard (hard requirement, precise): probe with the compat tri-state
   api.is_spell_known_state (compat.lua:332-374; contract :254-263 "a false
   never turns a row on"). Probe the rank ladder newest-first
   (1293527, 1293526, 1293525, 1293241) vía api.is_spell_known; known == true on
   ANY rank = talent present. Unknown-face = fail-closed: "not_known" AND
   "unknown" (no probe could answer) both hide the badge and exclude the ids -
   the compat contract's own semantics. MCP evidence: wow_api_diff
   C_SpellBook.IsSpellKnown -> "WoW Forever (Camelot) callable as a global;
   documented as C_SpellBook.IsSpellKnown"; wow_api_search IsSpellKnown ->
   "isKnown = C_SpellBook.IsSpellKnown(spellID, spellBank) ... secretArguments:
   AllowedWhenUntainted". Talent-tab alternative REJECTED with evidence: wowf
   Talent DB2 (432 rows fetched) contains NO row referencing any Summon Hawk id
   in SpellID/SpellRank_* (Forever uses the trait system; TraitNodeEntry fetched,
   spell mapping lives in TraitDefinitionID-side tables not fetched), so a
   GetTalentInfo(tab,index) guard would need an UNCONFIRMED tab/index. The
   spell-known probe needs neither. (api.GetTalentInfo wrapper exists at
   compat.lua:1706-1724 over C_SpecializationInfo.GetTalentInfo(query) - MCP
   TalentInfoQuery fields quoted in section 5 - if a future lane wants rank.)
2. Insertion points: (i) aura_icons.lua build_buff_list (:848-862): hunter-only
   branch appends {1293241,1293525,1293526,1293527} to the buff list ONLY when
   the guard probes known (today they are unconditional list members - static
   self-guard comment must be replaced by the explicit guard the operator
   ordered). (ii) The badge painter: replace the always-hide body of
   A.update_hawk_badge (:1816-1821) with a real painter reading
   CTH.get_active_hawks (class_tools_hud.lua:419-436: count, soonest remaining,
   newest remaining) - it is already invoked on every recorded hawk cast
   (class_tools_hud.lua:465-467) and on aura-row maintenance ticks
   (aura_icons.lua:1744/1809/2029), so no new event wiring is needed. Badge
   shows count text (0/1/2) + soonest-expiry text, gold border at 2 (mirror
   utility_hud.lua:1188-1189 colors), hidden entirely when the talent guard
   fails or count == 0. (iii) classes/hunter.lua:549: fill summon_hawk_ids with
   {1293527,1293526,1293525,1293241} - the existing resolve_known gate
   (:3324-3327) and hawk_known input (:3918) then activate with zero new code;
   the empty-table test pin (tests/hunter_state.lua, per comment :1658) must be
   updated by the implementing lane (filed here, not edited).
3. Placement: badge seats in the buff-row band (the driver already reserves
   fixed bands per row, aura_icons.lua:31-40 geometry comment; layout lane owns
   the exact anchor - leftmost slot of the buff band recommended so it reads as
   the first buff icon). LONG_BUFFS rejected: 18 s is a short timed buff.
   Stacks-via-aura rejected: no aura exists to stack (section 1.1). Dedupe:
   1221416 stays (Enchanted Flare proc, paints today) with its comment fixed;
   1293248 stays harmless-but-inert OR is removed (implementer choice - recommend
   REMOVE cast+guardian ids from BUFFS.HUNTER once the explicit guard branch
   lands, since the guard branch would otherwise include three never-painting
   ids; keeping them costs nothing at runtime but misdocuments the surface).
   Utility HUD slot stays as the cooldown/second face (operator decides if the
   badge replaces it; do not double-prompt in the guide - guide F1 already
   consumes the same CTH count).
4. Respec caveat (state in CHANGELOG): aura lists build once at init
   (aura_icons.lua:1891, :1961-1963); a mid-session talent change needs the
   existing rebuild seam or /reload. Pin shape: tests/aura_icons_state.lua -
   guard-known hunter list contains badge ids, guard-unknown/not_known list
   does not, CTH recorder still records casts (class_tools_hud_state).

UNCONFIRMED closing probe P1 (in-client, Forever BM hunter with talent): cast
Summon Hawk twice; /run dump C_UnitAuras.GetUnitAuras("player","HELPFUL") ids
(expect: no 1293xxx player aura; 1221416 only on Enchanted Flare proc) and
print(C_Spell.GetSpellInfo(1293527)) + C_SpellBook.IsSpellKnown(1293527) in and
out of combat (guard-probe behavior under the secret regime). If a hidden
per-hawk player aura DOES appear, the badge falls back to native ids (1293248
family) and section 1.3(2)(ii) is unnecessary - the probe decides.

### 1.4 Aspect of the Hawk (demoted comparison, short)

Forever Aspect ranks 13165/14318-14322/25296: DB2 DurationIndex 21 = -1
PERMANENT (SpellDuration ID 21 Duration -1), Effect 6 Aura 124 + triggered 6150
Quick Shots (12 s, already in BUFFS.HUNTER :392 and genuine). Permanent auras
can never paint on either row at any cap: origin/forever
Blizzard_AuraContainerUtil.lua:157-162 "Max duration filters implicitly always
filter out permanent auras" duration == 0 excluded (verified via git show this
lane). Tracking today: hunter_ui.lua aspect icon (:2686-2779 identity-only
texture scanner over ASPECT_SPELL_IDS :121-130 - which includes 13171, a
forever-absent id with no wowf SpellName row, harmless dead entry) + guide
aspect_hawk slot (27044 TBC rank - also absent on wowf; Forever rank is 25296,
used in prepull at classes/hunter.lua:5166-5167). Verdict LEAVE: identity icon
is the correct surface for a permanent aspect; adding aspect ids to BUFFS would
paint nothing. MCP-SILENT for ids (ui_grep "Aspect of the Hawk" -> No matches
across 4494 files).

## 2. Per-class census - ranked ADD / IMPROVE / LEAVE

Method: every wowf SkillLineAbility spell for the six classes (ClassMask bits
Warrior 1, Paladin 2, Hunter 4, Rogue 8, Shaman 64, Druid 1024) with an Effect 6
apply-aura, joined to SpellMisc duration, diffed against current
A.BUFFS/A.DEBUFFS/A.LONG_BUFFS/A.SHARED/A.RACIAL id sets; survivors checked
against Forever APL id censuses (docs/apls_forever_2026-12-10: rogue default
34 ids, warrior arms/fury/prot json id sets extracted this lane; hunter/druid/
shaman/paladin .siml greps) and forever_guide SPELLS. Full per-candidate sweep
(MCP queries + returns) in section 5. Durations are DB2 MaxDuration ms.

### ADD-ready (ids DB2-verified, row fits, not covered elsewhere)

| # | Class | Spell | Id(s) | Dur | List | Why |
|---|---|---|---|---|---|---|
| A1 | PALADIN | Avenging Wrath (Forever rank) | 407788 | 20 s | BUFFS | Row has only classic 31884. 20 s burst window is THE ret/prot CD buff to track. DB2: Eff6 Aura79+136 tgt caster. MCP-SILENT (ui_grep found only retail 31884 broadcaster cite). |
| A2 | DRUID | Survival Instincts (Forever) | 408024 | 20 s | BUFFS | Feral defensive CD buff; row has Barkskin only. DB2 Eff6 Aura136 self. |
| A3 | WARRIOR | Enraged Regeneration | 402913 | 10 s | BUFFS | Forever defensive heal CD buff (Aura20 self 10 s). MCP grep hits only retail 184364. |
| A4 | HUNTER | Counterattack (landed) | 1242634 | 5 s | DEBUFFS | Cast ranks 19306/20909/20910 already listed; landed root aura is a DIFFERENT id (DB2 Eff6 Aura26 tgt enemy 5 s) - the row currently keys on the cast window only. |
| A5 | DRUID | Demoralizing Roar r1 | 99 | 30 s | DEBUFFS | Rank completeness (1735/9490/9747/9898 present, r1 missing). Trivial. |
| A6 | DRUID | Sunfire r1-r3 | 414684, 414687, 414689 | 12 s | DEBUFFS | Balance DoT (Aura3 tgt enemy). APL balance defaults.siml casts moonfire upkeep only - value is balance-only; ids verified regardless. |

Pin shape for A1-A6 (one lane): tests/aura_icons_state.lua - per-class list
contains id(s), id absent from the other tier and from LONG_BUFFS, DB2 duration
<= 181 s cap (A6/A4 debuffs uncapped). Mutation: delete id -> suite red.

### ADD-low / ids ready, rotation value UNCONFIRMED (orchestrator pick)

| # | Class | Spell | Id(s) | Dur | List | Note |
|---|---|---|---|---|---|---|
| B1 | HUNTER | Flanking Strike | 415320 | 10 s | BUFFS | Aura79 self 10 s. No flank token found in hunter .siml corpus this lane - BM melee weave relevance unproven. |
| B2 | HUNTER | Kill Command (Forever buff form) | 409379 | 30 s | BUFFS | Aura4 self 30 s, SLA50. No kill_command token in hunter simls - may be pet-side. UNCONFIRMED-use. |
| B3 | PALADIN | Horn of Lordaeron | 425600 | 120 s | BUFFS | Party buff tgt20 (self in party paints), fits 181 cap. Not in paladin buffs.siml party list this lane. |
| B4 | WARRIOR | Commanding Shout | 403215 | 300 s | LONG_BUFFS | Party tgt20, 300 s > 181 cap so long row only. Not in prot APL id census. Pair with A3 decision. |
| B5 | SHAMAN | Ancestral Guidance | 409324 | 10 s | BUFFS | Resto CD (Aura4 self). Addon shaman guides are enh/ele - low value, ids ready. |
| B6 | PALADIN | Sacred Shield | 412019 | 60 s | BUFFS | Friendly-cast tgt21 incl self. No APL hit. Low. |
| B7 | PALADIN | Inspiration Exemplar | 407880 | 120 s | BUFFS | Self Aura226 120 s, identity unclear (holy proc?). UNCONFIRMED-use. |
| B8 | bundle | Blessings/MotW/Thorns long buffs | BoM 19740,19834-19838,25291; BoW 19742,19850,19853,19854,25290; BoK 20217; Greater 25782,25916 / 25894,25918 / 25898; MotW 1126,5232,5234,6756,8907,9884,9885; Gift 21849,21850; Thorns 467,782,1075,8914,9756,9910 | 3600 s / 600 s | LONG_BUFFS | Friendly-cast (tgt21/56/153) incl self; fits 7200 cap. 1 h upkeep - raid-awareness value only. One bundle decision, not per-spell. |

### UNCONFIRMED - DB2 rows exist, Forever rotation evidence absent (do NOT add yet)

- ROGUE SoD/Wrath set: Blade Dance 400012 (30 s self), Main Gauche 424919 (5 s
  self), Saber Slash debuff 424785 (12 s), Between the Eyes 400009, Quick Draw
  398196, Redirect 438040 (15 s self). Forever rogue APL id census (34 ids,
  this lane) contains NONE of them; zero tree hits outside SoD-tagged rogue
  rows (classes/rogue.lua:3051-3052 saber_slash SOD). Closing probe P3:
  Forever rogue spellbook - /run print(C_Spell.GetSpellInfo(400012)) and
  C_SpellBook.IsSpellKnown per id. If known+cast in APL corpus grows, promote.
- WARRIOR Shockwave 440488 (4 s, tgt104 frontal): absent from all three
  Forever warrior APL id censuses this lane. Same probe P3 on prot warrior.
- DRUID Starsurge self-buff form 417157 (15 s Aura108 caster): balance
  defaults.siml shows no starsurge cast. Probe P3 on balance druid.
- HUNTER Chimera Shot - Scorpid 409495 (10 s debuff): SoD chimera family;
  no Forever APL hit. Probe P3.
- WARRIOR Eureka! warrior variant 1259813 (8 s): APLs cast it, but UH racial
  primary already resolves it per-class (tests/utility_hud_state.lua:876-877
  warrior variant only) and A.RACIAL is race-keyed, not class-keyed - adding
  it to a race list would be wrong-shaped. LEAVE (covered by UH), noted for
  symmetry only.

### LEAVE (covered elsewhere or structurally unpaintable - do not double-track)

- Seals (SoR/SoC/SoCrusader/SoLight/SoWisdom/SoFury incl Forever 1311649/
  1311656, Martyrdom 407798): stance_icon seal identity surface
  (stance_icon.lua:125-150+) + paladin twist engine read them already. 30 s
  duration would fit the row, but identity-order (one seal at a time) is the
  stance surface's job. Audit228 "no overlap with stance_icon" still holds.
- Shaman shields: Lightning Shield ladder 324/325/905/945/8134/10431/10432/
  52127(DEAD on wowf - stance_icon.lua:199-204 comment) + Water Shield 408510
  = stance_icon shield identity + count paint (stance_icon_state pins;
  Earth Shield 408514 explicitly count-painted but NOT stance identity,
  stance_icon_state.lua:1081-1082). 600 s fits LONG row but double-tracks the
  stance count. LEAVE.
- Aspects/stances/forms/stealth/ghost wolf/tracking (all DurIdx 21 permanent
  or identity): stance_icon - section 1.4. Row can never paint permanents.
- Righteous Fury Forever variant 407627 (permanent, DurIdx -1): row LONG has
  25780 (1800 s). 407627 can never paint (duration 0 excluded). LEAVE.
- Prowl ranks 5215/6783 (permanent): 9913 already listed (inert). LEAVE.
- Shaman weapon imbues: no player aura (Effect 360 enchant) - settled by
  audit228_reminders section 1; native enchant container is the surface.
  Rogue poisons: debuff-side ids already in DEBUFFS.ROGUE; weapon-side is
  enchant surface. LEAVE both.
- Warrior/druid/shaman/paladin class-internal debuff bars duplicating the row
  (audit228 synthesis section 3): dedupe was settled 2.2.8-side; not re-opened.

### IMPROVE (no new ids)

- I1 (headline-adjacent): Summon Hawk badge + guard + summon_hawk_ids fill -
  section 1.3.
- I2: aura_icons.lua:405 comment fix - 1221416 is Enchanted Flare triggered
  (DB2), not "Summon Hawk triggered". One-line comment correction when A-lane
  next touches the dump line.
- I3: hunter_ui.lua:121-130 ASPECT_SPELL_IDS contains 13171 (no wowf SpellName
  row) and 34074 is Aspect of the Viper (TBC) while Forever Viper rank is
  415423 (permanent either way). Harmless dead entries; tidy only if that file
  is touched anyway. NOT a behavior change.

## 3. Classic-safety (applies to every ADD above)

The aura rows are Forever-gated twice: aura_icons.lua:85-108
(client_can_have_aura_rows: st.family == "FOREVER" + C_AuraContainerUtil +
AuraContainerSortMethod/Direction presence) and A.gate()/options_visible
fail-closed with no frame/event/aura read on any other client. Adding ids to
A.BUFFS/A.DEBUFFS/A.LONG_BUFFS therefore changes NOTHING on classic clients -
the lists are only consumed by build_*_list at container creation on Forever
(aura_icons.lua:1891, :1961-1963). The Summon Hawk badge painter must keep the
same gate (A.available check already precedes its call sites). The CTH recorder
is family-independent but self-guarding (fires only on an actual successful
Summon Hawk cast, which cannot occur off-Forever); the UH slot shell on classic
is pre-existing behavior this census does not change. The spell-known guard
probe is family-safe by contract (unknown -> fail-closed hide, compat.lua:332+).

## 4. Probes owed (in-client, closes every UNCONFIRMED above)

- P1 (Summon Hawk surface): Forever BM hunter WITH talent, cast x2. Dump
  C_UnitAuras.GetUnitAuras("player","HELPFUL") (expect no 1293xxx; 1221416 on
  Enchanted Flare proc only). /run print(C_Spell.GetSpellInfo(1293527)) and
  print(C_SpellBook.IsSpellKnown(1293527)) in/out of combat.
- P2 (rank actually cast): per A1/A2/A3 - /run print(C_UnitAuras.
  GetUnitAuraBySpellID("player",407788)) with the buff up (non-nil = client
  casts that rank). MCP signature quoted in section 5.
- P3 (SoD-set existence): Forever spellbook per class for 400012/424919/
  424785/438040 (rogue), 440488 (warrior), 417157 (druid), 409495 (hunter):
  C_Spell.GetSpellInfo(id) nil-or-name decides existence; IsSpellKnown decides
  learnability. Until then: UNCONFIRMED, not added.
- P4 (party-target paints): Horn of Lordaeron 425600 / Commanding Shout
  403215 cast in party - confirm HELPFUL aura lands on caster (tgt20 self
  inclusion) before LONG/BUFFS placement is final.

## 5. ID sweep table (MCP + DB2 per candidate)

MCP calls were run in THIS session via Code Mode (catalog: search wow -> 29
tools.wow.* tools incl. wow_api_search, wow_ui_grep, wow_api_diff,
wow_icon_search, wow_api_type_search). Returns quoted verbatim (truncated with
... where noted). "MCP-SILENT" = documented negative below.

Reading APIs the recommendation depends on (MCP, flavor forever):
- wow_api_search "GetSpellInfo" -> "spellInfo = C_Spell.GetSpellInfo(
  spellIdentifier) system: Spell ... secretArguments: AllowedWhenTainted" +
  "C_Spell.GetSpellInfo() system: Legacy (undocumented global)".
- wow_api_type_search "SpellInfo" -> "SpellInfo [Structure] fields: name:
  string; iconID: fileID; originalIconID: fileID; castTime: number; minRange;
  maxRange; spellID: number".
- wow_api_search "IsSpellKnown" -> "isKnown = C_SpellBook.IsSpellKnown(spellID,
  spellBank) system: SpellBook Returns true if a player knows a spell ...
  secretArguments: AllowedWhenUntainted" (+ legacy global caveat line).
- wow_api_diff C_SpellBook.IsSpellKnown / C_Spell.GetSpellInfo /
  C_SpecializationInfo.GetTalentInfo -> each "WoW Forever (Camelot) callable as
  a global; documented as ..." (all three).
- wow_api_search "talent" -> "result = C_SpecializationInfo.GetTalentInfo(query)
  system: SpecializationInfo arguments: query: TalentInfoQuery returns:
  result: TalentInfoResult? secretArguments: AllowedWhenUntainted".
- wow_api_type_search "TalentInfoQuery" -> "fields: groupIndex, isInspect
  (default=false), tier, column, target, specializationIndex, talentIndex,
  isPet (default=false)".
- wow_api_search "GetAuraDataByIndex" -> "aura = C_UnitAuras.
  GetAuraDataByIndex(unit, index, filter?) ... secretArguments:
  AllowedWhenUntainted" (+ legacy caveat).
- wow_api_search "GetUnitAuras" -> "auras = C_UnitAuras.GetUnitAuras(unit,
  filter, maxCount?, sortRule, sortDirection) ... secretArguments:
  AllowedWhenUntainted" and "aura = C_UnitAuras.GetUnitAuraBySpellID(unit,
  spellID) Returns the first instance of an aura on a unit matching a given
  spell ID ... secretArguments: AllowedWhenTainted".

Per-candidate sweep (name -> api_search result; ui_grep result; DB2 verdict):

| Spell (ids) | MCP wow_api_search (forever) | MCP wow_ui_grep (forever) | DB2 wowf 1.60.1.71091 | Verdict |
|---|---|---|---|---|
| Summon Hawk 1293241/1293525-27, triggered 1293248/1312639, Flare 1221416 | No API function matching "Summon Hawk" | "Summon Hawk": No matches across 4494 file(s); ids pattern: No matches; "Hawk": only Grull Hawkwind (TutorialData.lua:294,312); icon_search hawk: 40 mount icons only | Casts: no self Effect6; 1293248 Effect28 summon 18s; 1221416 Effect6 Aura635 2s | MCP-SILENT. Badge mechanism sec 1.3; probe P1 |
| Aspect of the Hawk 13165...25296 | No API function matching | No matches across 4494 | DurIdx21 permanent -1 | LEAVE (identity icon) |
| Avenging Wrath 407788 | No API function matching | Name hits retail 31884 only (TrackedCooldowns.lua:198,206,214); id 407788: No matches | 20 s Aura79+136 self | ADD-ready A1 (DB2). Probe P2 |
| Enraged Regeneration 402913 | No API function matching | Retail 184364 only (TrackedCooldowns.lua:326); id: No matches | 10 s Aura20 self | ADD-ready A3. Probe P2 |
| Survival Instincts 408024 | No API function matching | Retail 61336 only (TrackedCooldowns.lua:65,76); id: No matches | 20 s Aura136 self | ADD-ready A2. Probe P2 |
| Counterattack landed 1242634 | No API function matching | "Counterattack": No matches; id: No matches | 5 s Aura26 tgt enemy | ADD-ready A4 |
| Sunfire 414684/87/89 | Fuzzy substring junk (20 unrelated ClubFinder/SummonInfo results - no spell API) | No matches; ids: No matches | 12 s Aura3 tgt enemy x3 | ADD-ready A6 (balance value note) |
| Demoralizing Roar 99 | (not name-queried; standard spell, DB2 governs) | - | 30 s tgt22; ranks 1735+ in row | ADD-ready A5 |
| Flanking Strike 415320 | No API function matching | No matches; id: No matches | 10 s Aura79 self | ADD-low B1, probe P3-use |
| Kill Command 409379 | No API function matching | No matches; id: No matches | 30 s Aura4 self | ADD-low B2 UNCONFIRMED-use |
| Horn of Lordaeron 425600 | No API function matching | No matches; id: No matches | 120 s tgt20 party | ADD-low B3, probe P4 |
| Commanding Shout 403215 | No API function matching | No matches; id: No matches | 300 s tgt20 | ADD-low B4 LONG, probe P4 |
| Ancestral Guidance 409324 | No API function matching | No matches; id: No matches | 10 s Aura4 self | ADD-low B5 |
| Sacred Shield 412019 / Inspiration Exemplar 407880 | (DB2-only rows; no MCP hits expected, not separately queried - recorded as MCP-SILENT by the same index property proven above) | - | 60 s tgt21 / 120 s self | ADD-low B6/B7 |
| Blessings bundle (B8 ids) | "Blessing of Might": No API function matching | No matches | 3600 s tgt21/153 (full ladders in census output sec 2) | ADD-low bundle LONG |
| Blade Dance 400012 / Saber Slash 424785 | No API function matching (both names) | No matches; id pattern 400012|424785|440488: No matches | DB2 rows exist (30 s self / 12 s debuff) but absent from Forever rogue APL census | UNCONFIRMED, probe P3 |
| Shockwave 440488 | No API function matching | Hits are retail 46968 + challenge-mode atlas textures; id: No matches | 4 s tgt104 | UNCONFIRMED, probe P3 |
| Lightning Shield 324... | No API function matching | TutorialData retail 192106 only | 600 s; stance_icon covers | LEAVE (covered) |

New finds surfaced BY the sweep (not in the brief starting facts): (1) 1221416
mislabel - Enchanted Flare triggered, not Summon Hawk triggered (DB2 SpellName +
chain 1221404 Effect64); (2) 1293248 guardian-summon id already sits in
BUFFS.HUNTER dump line but can never paint (Effect28); (3) 13171 in
hunter_ui ASPECT_SPELL_IDS has no wowf SpellName row; (4) forever_guide Summon
Hawk arm works only via live-probe fallback (key split, sec 1.2c); (5) wowf
Talent DB2 has no Summon Hawk row - talent guard must be spell-known, not
tab/index (sec 1.3).

## 6. Ranked summary for the orchestrator

1. ADD Summon Hawk badge (sec 1.3) - the operator ask; talent-guarded,
   fail-closed; probe P1 decides badge-vs-native fallback.
2. ADD A1-A6 (six one-line id adds, DB2-verified, pins specified).
3. PICK from B1-B8 (ids ready, value unproven - P3/P4 probes first for B1-B4).
4. I2 comment fix rides any aura_icons touch. I1(iii) summon_hawk_ids fill is
   part of item 1.
5. LEAVE everything in the LEAVE list - stance/seal/shield identity surfaces
   and permanent aspects are correct where they are; the row must not
   double-track them.

Validation owner: orchestrator. This lane edited no addon code.