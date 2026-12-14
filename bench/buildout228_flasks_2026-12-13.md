# SwedgeTimer v2.2.8 — flask/elixir long-buff coverage + shield-charge count paint (2026-12-13)

BUILD lane (this file is a deliverable, not the only write). Spec:
`bench/audit228_reminders_2026-12-13.md` §3 (flasks/elixirs), §4 (shield
count S-gap), §6B (self raid-buffs, P3 boundary), §8 ranked items 3+5, §9
probe 6/7. Owned writes: `aura_icons.lua`, `stance_icon.lua`,
`tests/aura_icons_state.lua`, `tests/stance_icon_state.lua`, this report,
`desks/flasks/`. Off-limits honoured: compat, utility/class-tools,
dashboard/presets/options (no new keys), classes, Libs, *.toc, tests/run.sh.
No git ops; focused suites only (orchestrator owns the full harness).

Evidence re-fetched this lane (not taken on audit trust):
- wago DB2 **wowf 1.60.1.71091** via shell curl: SpellName, SpellDuration,
  Spell, SpellMisc, SpellEffect, ItemXItemEffect, ItemEffect,
  SkillLineAbility.
- `origin/forever` e52e9b10a,
  `Interface/AddOns/Blizzard_AuraContainer/Blizzard_AuraContainerUtil.lua`
  via `git show` (read-only; line 159 verified below).

## 1. Cap census (evidence before decision)

Method: every id declared in `A.BUFFS` / `A.SHARED` / `A.RACIAL` (comments
stripped; 255 / 36 / 29 unique ids) joined
SpellMisc.DurationIndex → SpellDuration (MaxDuration, the conservative
upper duration). Client filter verified verbatim on origin/forever:

```lua
-- Blizzard_AuraContainerUtil.lua:157-162
if (candidateFilters.maxDuration ~= nil) then
    -- Max duration filters implicitly always filter out permanent auras.
    if auraData.duration > candidateFilters.maxDuration or auraData.duration == 0 then
        return false;
    end
end
```

So exclusion is strict `>` (an aura at exactly the cap paints) and the
`duration == 0` arm hides permanents at **any** non-nil cap.

**Declared ids with DB2 duration > 181 s (joined rows only):**

| List | Id | Name | DurIdx | Duration |
|---|---|---|---|---|
| BUFFS (WARRIOR) | 1328548 | Oath of Light | 5 | 300 s |
| BUFFS (HUNTER) | 5384 | Feign Death | 41 | 360 s |
| BUFFS (PALADIN) | 25780 | Righteous Fury | 30 | 1800 s |
| SHARED | — | none | — | — |
| RACIAL | — | none | — | — |

**Permanent-class ids (DurIdx 21 = −1), hidden by the `duration == 0` arm at
any cap** (client reports permanent auras as duration 0): BUFFS 9913 Prowl,
14177 Cold Blood, 16188/17116 Nature's Swiftness, 20216 Divine Favor,
408501 Maelstrom Ready!, 409580 Heart of the Lion, 1323966 Lingering Rage,
1326084 Reckoning, 1330763 Poised; SHARED 26481 Insight of the Qiraji,
29604 Jom Gabbar; RACIAL 20580 Shadowmeld.

**Caveat:** 45 BUFFS / 6 SHARED / 9 RACIAL declared ids have no SpellMisc or
SpellName row at all on wowf 1.60.1.71091 (absent-on-Forever candidates and
talent-record ids, e.g. 2825/32182). No joined duration exists for them;
they cannot paint any aura on Forever regardless of cap. DB2
SpellDuration is a join upper bound — the client's applied-aura duration
is authoritative in-client (probe §5).

## 2. Decision: separate long-buff container (audit §8 preferred shape)

**Chosen (audit §3 shape ii / §8 item 3):** a third `AuraContainer` frame
`SwedgeTimerAuraIconsLongBuffs`, group `longbuffs`, unit `player`, filter
`HELPFUL`, `maxDuration = 7200` (`A.LONG_BUFF_MAX_DURATION`), stacking above
the short buff row with the standard reserved band
(height + TEXT_CLEARANCE). Its `includeSpellIDs` are the 21 flask/elixir
aura ids ONLY (`A.SHARED_LONG`, all classes, no racial merge). The short
row is byte-for-byte unchanged in behaviour: cap stays 181 (Battle Shout
180 s margin preserved), its 16-icon cap and expiration sort never see a
flask.

Rejected alternatives:
- **(a) Raise the main cap to 7200** (audit §3(i), the S-shaped fallback):
  census shows the increment is small (only the 3 ids above would newly
  paint; permanents stay hidden by the `== 0` arm), so this was a real
  contender — but a 7200 s flask still sorts last by expiration on the
  shared row and can be crowded out of the 16-icon cap in a full proc
  stack (audit §9 probe 6). The separate row removes that failure mode by
  construction; cost is one more container + one reserved band. Audit
  recommends this shape; the census does not disprove it, so it stands.
- **(c) Per-row cap split without a new container** — not expressible: a
  container carries one candidateFilters table per aura group, and the
  module's row = container/group pairing is 1:1. The shipped design is
  therefore (b) with per-row caps (181 / 7200 / uncapped debuffs).

Paint semantics pinned in the sandbox (client filter modelled verbatim):
7200 s paints at 7200 (strict >), 1800/3600 s paint, 7200 s hidden at 181,
0 s hidden at both caps, 180 s Battle Shout paints at 181, >7200 hidden.

## 3. Flask/elixir ids shipped (21, all chain-proven this lane)

Chain per item: ItemXItemEffect.ItemID → ItemEffect.SpellID →
SpellEffect Effect 6 (APPLY_AURA) on that spell; duration via
SpellMisc.DurationIndex → SpellDuration. All 21 audit rows matched
exactly (item → aura spell, name, effect, duration). Flask/elixir aura
spells have **no SkillLineAbility row** (checked) — expected: they are
item-granted, not trained; the item chain is the proof.

| Item | Aura spell | Name (DB2) | Dur |
|---|---|---|---|
| 13512 Flask of Supreme Power | 17628 | Supreme Power | 7200 s |
| 13510 Flask of the Titans | 17626 | Flask of the Titans | 7200 s |
| 13511 Flask of Distilled Wisdom | 17627 | Distilled Wisdom | 7200 s |
| 274274 Flask of Natural Aggression | 1293741 | Flask of Natural Aggression | 7200 s |
| 13452 Elixir of the Mongoose | 17538 | Elixir of the Mongoose | 1800 s |
| 250335 Elixir of Greater Fortitude | 1250931 | Elixir of Greater Fortitude | 1800 s |
| 9206 Elixir of Greater Strength | 11405 | Greater Strength | 3600 s |
| 250329 Elixir of the Phalanx | 1250920 | Elixir of the Phalanx | 1800 s |
| 13445 Elixir of Greater Defense | 11348 | Greater Armor | 3600 s |
| 6373 Elixir of Fire Power | 7844 | Fire Power | 1800 s |
| 250343 Elixir of Nature Power | 1250972 | Elixir of Nature Power | 1800 s |
| 9264 Elixir of Shadow Power | 11474 | Shadow Power | 1800 s |
| 21546 Elixir of Holy Power | 1310077 | Holy Power | 1800 s |
| 250350 Elixir of Ferocity | 1250985 | Elixir of Ferocity | 1800 s |
| 13454 Greater Arcane Elixir | 17539 | Greater Arcane Elixir | 3600 s |
| 250341 Greater Mageblood Elixir | 1250948 | Greater Mageblood Elixir | 1800 s |
| 250337 Elixir of the Owl | 1250940 | Elixir of the Owl | 1800 s |
| 250338 Elixir of Sages | 1250941 | Elixir of Sages | 1800 s |
| 9088 Gift of Arthas | 11371 | Gift of Arthas | 1800 s |
| 3826 Troll's Blood Elixir | 3223 | Troll's Blood Elixir | 3600 s |
| 247755 Elixir of Minor Force | 1245249 | Elixir of Minor Force | 1800 s |

Notes: 28093 in A.SHARED is the Mongoose *weapon proc*, not Elixir of the
Mongoose (17538) — audit trap id, kept distinct. Gift of Arthas ships only
11371 (the applied aura); its trigger 11374 is not an aura id. The long
list is disjoint from the short-row include set by construction (pinned
per class in the suite: no flask id in any buff/debuff set).

**Classic families unchanged by construction:** `aura_icons.lua` is
Forever-gated at load (`A.available` false off Forever → init no-op, zero
frames/lists/events; pinned §1 of the suite for every non-Forever family
and re-pinned for the long row in §18). The static id table existing in
memory off-Forever is the same harmless shape as A.BUFFS today.

## 4. Self raid-buffs (§6B): deferred, with reason

Mechanism admits them cleanly duration-wise (long cap 7200), and the audit
ids re-verified on wowf 1.60.1.71091: Kings 20217 + Greater 25898 (3600 s;
permanent variant 1213408 DurIdx 21 = −1 also exists), Might
19740/25291 + Greater 25782/25916 (3600 s), Wisdom 19742/25290 + Greater
25894/25918 (3600 s), Mark of the Wild 9884/9885 (3600 s) / 16878 (1800 s),
Gift of the Wild 21849/21850 (3600 s), Thorns 467/9910/16877 (600 s);
classic Salvation 1038 / Light 19977 / Sanctuary 20911 have no Forever
SpellName row (correctly excluded).

**Deferred anyway**, per audit §9 probe 7 ("cast Greater Blessing of Kings
on self; read the applied aura spellId/duration (25898@3600 s vs 1213408
permanent) before any §6B add") and the brief's include-only-if-clean
condition: (1) applied-aura identity for the Greater blessings is the
named open probe — shipping 25898 blind would either paint correctly or
paint nothing, and the permanent variant can never paint at any cap;
(2) the audit cites ladder *examples* ("e.g. 9884/9885/16878"), not
exhaustive rank lists, so a partial ship would silently cover only some
ranks; (3) §6B value is P3 (raid frames already show these; the self face
only catches "forgot myself"). When the probe lands, adding verified ids
to A.SHARED_LONG is a data-only change — no mechanism work remains.
Raid-target buffs on others stay out of scope (player-unit rows only).

## 5. Shield charge count paint (stance_icon.lua)

Verified current behaviour before the change: `detail.count` captured at
`stance_icon.lua` evaluate (secret-guarded: `type(count)=="number" and not
api.is_secret(count)`, else nil) and **never painted** — `paint()` set the
texture only; there was no FontString / detail-text machinery in the
module at all (grep-verified).

Shipped semantics:
- Creation: one count FontString on the icon frame at init, guarded
  (`type(frame.CreateFontString)=="function"` + pcall; a probeless
  client/sandbox simply gets no count face and the icon still paints).
  Font set before any text (STANDARD_TEXT_FONT fallback FRIZQT, size 11 =
  `S.COUNT_FONT_SIZE`, OUTLINE), yellow application-count colour,
  BOTTOMRIGHT −1/+1, right-justified (the aura rows' count convention).
- Paint: only shield keys (`S.COUNT_KEYS = {lightning_shield,
  water_shield}` — Lightning ranks 324…10432 + Water 408510 Forever /
  52127 classic, the existing family split) with a readable count ≥ 1
  paint `tostring(floor(count))`. Secret ordering mirrors evaluate:
  type → is_secret → NaN/≥1 arithmetic, never before the secret probe.
- Secret/absent/zero/non-shield: text cleared (`""` + Hide) via
  change-detected `S.last_count_text`, so no stale count survives a
  transition and **0 is never painted**. Icon identity paint and the
  nil|false|string state are untouched: a zero-charge shield *absent*
  (no aura row) still answers false/hidden exactly as before.
- Earth Shield (408514, Target21 friendly): not in CLASS_STANCES, not in
  COUNT_KEYS — boundary pinned (a lone Earth Shield row answers false).
  No friendly-unit surface built, per audit §4.

Visible consequence: a shaman's never-hidden stance icon now shows e.g.
"3" for Lightning/Water Shield charges when the client reports them
readably; under aura restriction the count degrades to hidden (the class
rect row remains the optimistic fallback there, unchanged).

## 6. Concurrent-lane note (same-file crossfire, resolved)

Mid-lane, the weapon-enchant rework (operator correction, see
`desks/weapon-enchants/journal.md` REWORK entry) removed the native
`AddItemEnchantment` registration from `aura_icons.lua` and rewrote aura
suite §17 while this lane was running DB2 checks. Baseline moved
1773→1763 checks and went red for exactly those 9 pins between the two
writes, then green again. This lane did not revert or touch that logic;
the long-row work sits on the settled post-rework shape, §17 gained one
pin (long container never registers an enchantment), and the suite is
green on the combined tree. Orchestrator: expect the aura diff vs HEAD to
contain both lanes' hunks.

## 7. Test / mutation evidence

Focused suites only (no full run.sh, per brief):

| Suite | Result |
|---|---|
| `lua5.1 tests/aura_icons_state.lua` | **2225 checks, 0 failures** |
| `lua5.1 tests/stance_icon_state.lua` | **PASS (319 checks)** |
| luacheck (4 touched files) | **0 warnings / 0 errors** |

New/updated pins: happy path now 3 containers (long row unit/group/filter/
cap 7200/layout/sort/shown/flow); per-class long include set = the 21-id
set for all six classes + disjoint from short row; §18 cap/filter
simulation (7200 paints at 7200, hidden at 181, 0 hidden at both, 180
Battle Shout paints, >7200 hidden), stacking offsets (78 / collapse 42,
master-toggle hide), classic inertness with the long row present;
diagnostics longbuff fields; button-pool counts 4→6 and enumeration
reads 6→9 in §§15–16/options (consequence of the third row, reviewed, not
blind); stance §12 count paint (3→1 repaint, secret/absent/zero clear,
classic+Forever water, non-shield no-paint, absent-shield false, Earth
Shield untracked).

Mutation proofs on pristine copies under `/tmp/opencode/mut_flask/`
(copy re-verified green first: aura 2225/0), each requiring FAIL + exit ≠ 0:

| Mutation | Result |
|---|---|
| M1 `LONG_BUFF_MAX_DURATION` 7200→181 | exit 1, **7 failures** (happy-path 7200 pin, constant pin, row-descriptor pin, flask/elixir filter pins) |
| M2 flask id 17628 removed from A.SHARED_LONG | exit 1, **11 failures** (per-class set pins ×6, count/set pins) |
| M3 `paint_count(detail)` call removed from stance paint | exit 1, **5 failures** (all readable-count paint pins; secret/absent pins still pass, as designed) |

## 8. Residuals / probes for the operator

1. **Long-buff paint (audit §9.6):** confirm a 2 h flask + a 30 min elixir
   paint on Forever (cap equality at 7200, strict >), in/out of combat,
   and survive a full buff stack (long row has its own 16 cap; concurrent
   long auras are few by construction).
2. **Reserved band:** the long row reserves height+clearance above the
   buff row whenever the module is on (same always-reserve convention as
   the debuff band) — visual check that the extra band is acceptable.
3. **Blessings probe (§9.7)** before any §6B add (see §4 above).
4. **Stance count readability in combat:** if Forever shrouds the shield
   aura count as secret under restrictions, the number hides (by design,
   never faked) — in-client confirmation only.
5. **Diag line:** `diag.lua` (off-limits this lane) prints buffs/debuffs
   list sizes explicitly and does not name the long list; its counts are
   unaffected. Adding a `longbuffs=` token is a one-line follow-up for
   the diag owner.
6. No new option keys (brief): the long row rides `aura_icons_enabled`;
   the shield count rides `stance_icon_enabled`. Dashboard/preset
   surfaces therefore need no follow-up for correctness.

## FOLLOW-UP (2026-12-13, orchestrator spot-check): census ids moved to per-class long lists

**Miss found:** §2's separate long-buff container carried `A.SHARED_LONG`
only, so the three census ids >181 s stayed solely in the short BUFFS
lists (cap 181) and could never paint anywhere — including Righteous Fury
25780, a dedupe-lane P1 prot-prepull add. The §8 shape was about flasks;
class long buffs belong with them.

**Decision amendment (move, never copy — one container only):** new
`A.LONG_BUFFS` per-class table merged into the long row at build time
(`build_longbuff_list(class_token)` = SHARED_LONG + active class's long
list; unknown/classless = shared only; no racial merge, unchanged):

| Class | Id | Name | DB2 duration (wowf 1.60.1.71091) | Was |
|---|---|---|---|---|
| PALADIN | 25780 | Righteous Fury | 1800 s (DurIdx 30) | BUFFS.PALADIN own line — removed |
| PALADIN | 1328548 | Oath of Light | 300 s (DurIdx 5) | BUFFS.PALADIN dump line — removed |
| HUNTER | 5384 | Feign Death | 360 s (DurIdx 41) | BUFFS.HUNTER — removed |
| WARRIOR | 1328548 | Oath of Light | 300 s (DurIdx 5) | **no short occurrence existed** (grep-verified: the only 1328548 site was the paladin dump line) — long-only add per orchestrator spec |

Short-list counts: PALADIN 51→49, HUNTER 48→47, WARRIOR unchanged (56).
The rejected raise-the-main-cap shape (§2) is unchanged; these ids now
paint on the long container (their durations ≤7200 under the same strict-`>`
filter) and compete only with flasks/elixirs there.

**Pins:** per-class long sets exact (paladin/hunter/warrior + shared-only
for shaman/druid/rogue/no-class); all three ids absent from **every**
short BUFFS list (move-not-copy absence asserts ×18) and from every live
short include set; paladin live container carries RF+Oath on long only;
named filter pins (RF 1800 s, Feign 360 s, Oath 300 s paint at 7200 /
filtered at 181). P1 RF pin and wave-1 hunter 5384 pin re-pointed to the
long lists.

**Evidence:** `aura_icons_state` **2273 checks, 0 failures** (was 2225);
`stance_icon_state` PASS (319, re-run unchanged); luacheck 0/0 on touched
files. Mutation on pristine-verified `/tmp/opencode/mut_flask2/` copy
(2273/0 first): 25780 moved back into `BUFFS.PALADIN` ⇒ exit 1, **7
failures** incl. the named absence pins ("short PALADIN list carries no
25780", "paladin live short set carries no Righteous Fury", P1 follow-up
NOT-in-short pin). Files touched by this follow-up: `aura_icons.lua`,
`tests/aura_icons_state.lua`, this appendix only.
