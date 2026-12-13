# SwedgeTimer v2.2.8 prep audit — synthesis (2026-12-13)

Orchestrator synthesis of four read-only lanes dispatched 2026-12-13 (operator order:
audit-only before v2.2.8, Forever-focused, break nothing else, verify don't guess).
Lane reports: `bench/audit228_hud_2026-12-13.md`, `bench/audit228_auras_2026-12-13.md`,
`bench/audit228_bars_2026-12-13.md`, `bench/audit228_forever_smells_2026-12-13.md`.
Every headline below was spot-checked by the orchestrator against the tree (cites given);
details and full per-class tables live in the lane reports.

## Baseline + tree state (orchestrator-verified)

- Version 2.2.7, single TOC (`SwedgeTimer.toc:6`, `main.lua:5` in sync).
- `bash tests/run.sh` run twice independently (orchestrator + forever lane):
  **64 steps / 0 failed**, luacheck **0/0 in 114 files**, exit 0.
- Tree: HEAD `6890ccb` (2026-12-11); all Dec 12–13 work uncommitted — 44 modified
  product/test files + untracked bench/fonts/libs (`git status` at reconcile: 69 lines
  = 44 M + 25 ??, reconciles exactly). Audit lanes wrote only bench files; product diff
  count unchanged from session start (44 M before and after).

## 1. Main cooldown HUD (rotation group)

Architecture: Forever slots are built once at HUD creation from
`forever_guide.get_hud_slots` (`hud.lua:697`) = spec-blind union of
`FG.SPELLS_BY_CLASS[class]` + both trinkets (`forever_guide.lua:420-442`, verified).
Classic slots resolve once at class post_init. Utility (right) and Class-Tools (left)
are family-independent tables with dashboard-only per-ability toggles.

Findings (lane + verified headlines):

- **P1 — rogue `envenom` is core-true but evaluator-dead.** Forever core template sets
  `envenom = true` (`config_presets.lua:1493`, verified) while the Dec-12 evaluator
  rebuild retired Venom because the Dec APL casts no 1310703
  (`forever_guide.lua:1379-1380`, verified in code comment). The template test's frozen
  expected-core/action lists predate the rebuild, so the old "core = evaluator
  vocabulary" pin no longer proves the claim. Fix: drop envenom from core (keep in
  full), re-pin test to the evaluator's actual emitted actions.
- **P1 — fresh-profile default ≠ core.** `HUD.icon_should_show` hides only on
  `== false` (`hud.lua:942`, verified), so a profile that never picks a template shows
  every Forever slot — including core-off ones: warrior `bloodthrill` (proc, never an
  evaluator action; core sets it false at `config_presets.lua:2000`), `reckless_swings`
  (APL-cast, no guide arm yet), druid `tigers_fury`, shaman
  `lightningshield/searing/mana_spring_totem`, paladin `sotc`. Templates themselves are
  correct; the shipped default is the problem. Fix: apply the Forever `core` template
  as the fresh-profile default (or explicit false defaults), nil-safe migration.
- **P1 — Forever rows are spec-blind.** Druid pids show ~17 icons spanning cat + bear +
  balance at once; classic resolves spec at post_init, Forever ignores the existing
  spec resolvers (`forever_guide.lua:754+` per lane). Fix: resolve the Forever spec at
  HUD creation like classic, or filter `get_hud_slots` by resolved spec.
- Classic mismatches (lane §): paladin prot slots (`holy_shield/as/rf/sor`) and druid
  bear slots have defaults but no AceConfig widgets; side-HUD toggles dashboard-only;
  all 16 racials merge into every class's Utility list regardless of race (icon simply
  never paints for other races — benign but noisy).

## 2. Utility cooldown group (right) + Class-Tools (left)

Evidence-backed gaps vs the Forever APL corpus (lane §6 table; ids UNCONFIRMED where the
siml gives names only):

- **Rogue Thistle Tea** — no slot anywhere on Forever. **Paladin Swift Judgement**
  (prot APL cast; no slot; id UNCONFIRMED). **Shaman Earth/Fire Elemental** cooldowns
  absent. Survival Instincts (druid) similarly flagged.
- **Consumables appear in every APL and in no HUD group** (health potion / healthstone /
  DPS potion rows are sim-harness rows — HU-12 territory, operator decision pending
  since Oct; see §7).
- Smells: Utility and Class-Tools share most helper machinery — 17 shared top-level
  function names by orchestrator census (lane counted 26 with a broader method; three
  copies of the binding + restricted-CD logic). CTH `paint_guardian_slot`
  (`class_tools_hud.lua:1159`) is unreachable — zero slots declared `kind="guardian"`
  (verified: dispatch exists at `:1271-1272`, declarations = 0). Bare `canaccessvalue`
  calls unguarded at `utility_hud.lua:826` / `class_tools_hud.lua:950` (verified)
  vs the guarded `canaccessvalue and …` pattern in `forever_guide.lua:46,583,620` —
  classic clients without the global would nil-call inside the tick (guard-bounded,
  but wrong pattern). CTH aura scan loops all 40 indices without nil break.

## 3. Buff/proc + debuff duration groups (aura rows, Forever-only)

Two native `C_AuraContainer` rows (`aura_icons.lua:171-191`): buffs `HELPFUL`/`player`
with duration bar + cooldown swipe, cap `max_duration=180`; debuffs `HARMFUL|PLAYER`/
`target` with bar, uncapped. Zero addon aura reads — client paints from declared ids.
Current tables: **241 buff / 335 debuff entries** across the six classes
(`aura_icons.lua:239-434`). No overlap with `stance_icon.lua` ids (verified by lane).

P1 gaps (all verified absent from `aura_icons.lua`, present in APL/guide code):

| Gap | Evidence | Fix |
|---|---|---|
| Warrior Battle Shout 11551 ladder | APL refresh ≤10s (`arms.apl.json:45`); class consumes ladder (`classes/warrior.lua:6266`) | Add ladder + raise/exempt 180s cap (`aura_icons.lua:129`) — 180s Forever shout would be hidden by the cap |
| Paladin JotC 21183 | class tracks it (`classes/paladin.lua:2427`); row has only 20188/20300-20303 | Add 21183; reconcile full length (20s class vs "Forever 40s" row comment) |
| Paladin Righteous Fury 25780 | prot APL prepull; class scan `classes/paladin.lua:657` | Add to buffs |
| Druid Prowl 9913 | feralcat APL opener gate; guide consumes (`classes/druid.lua:1185`) | Add to buffs |
| Rogue Death Mark 1325758 | APL + guide ids (`forever_guide.lua:192`); row has 1325756/7 only | Add 1325758 (+1316709) |
| Shaman totem slot clocks | APL refreshes 4 totems ≤2s (enh) / ==0 (ele); guide reads `GetTotemInfo` | Dedicated totem-clock widget — NOT aura ids (slot clock, not player aura) |

Other aura findings: class-internal debuff bars duplicate the row by default (warrior
×5, druid Rip/Rake, shaman FS, paladin JotC mini-bar) — same aura, two faces; druid
class Rake table has wrong id **9907** (Faerie Fire) instead of 9904
(`classes/druid.lua:991`, verified) so the Rake bar can paint on Faerie Fire; druid
Mangle bar (33983/33987) is dead on Forever (Mangle removed, Primal Bite replaces it)
yet default-on; 18 candidate ids sit in both tiers (cast spells, not auras); pet/totem
cast ids on a `player` row likely never paint; class fallback durations disagree with
row Forever lengths (TC 30s vs 10s, Demo 30s vs 45s, FF 16s vs 40s, JotC 20s vs 40s);
16-icon/row cap sorted by expiration can crowd out 120s debuffs (Hunter's Mark);
dead hawk-badge stub in `aura_icons.lua:1415-1420` (verified always-hide) while the
real hawk count lives in Utility HUD; hunter class serpent ids lack the Forever ranks
425728–425737 the row carries (`classes/hunter.lua:579-582`).

Structural note: the debuff row is `HARMFUL|PLAYER`, so another player's debuff
(e.g. rogue Expose Armor suppressing warrior Sunder per APL) can never paint — needs
a non-identity display or guide-input treatment, not a table add.

## 4. Class bars — visual + function, combo points

**Combo points verdict (headline, one orchestrator anchor corrected):**

- Producer exists both classes: `api.UnitPower("player", 4)`, number-guarded
  (`classes/rogue.lua:1018`, `classes/druid.lua:2622-2626`, verified). No
  combo-specific compat probe; CP secrecy on Forever combat UNVERIFIED offline.
- Druid HAS a pips widget: `ST:new_pips` (`bars.lua:2126`, verified), wired at
  `classes/druid.lua:2000-2016`, driven `:1687-1722`. But it is **opt-in**
  (`show_druid_pips == true` gate `:2134`, no shipped default → off), parents to the
  MH visuals frame (vanishes/freezes when the swing bar hides; admitted in-code
  `classes/druid.lua:2065-2069`), and **hides on a restricted read** (`:1700-1706`) —
  blank in exactly the regime that matters. `pips:set` does Lua arithmetic
  (`bars.lua:2192`), unusable on an opaque secret.
- Rogue has **no visual at all** (grep `pips` in `classes/rogue.lua` = 0, verified);
  CP reaches only the decision engines. Power bar shows none for either class
  (primary type only, `power_bar.lua:464`; grep combo/pips = 0, verified). Guide
  frame renders no CP digits.
- Build shape (lane sizing): probe `GetComboPoints` on `origin/forever` docs +
  in-client first (in-repo spec doc claim is NOT official); if restricted, a
  StatusBar-segment fed raw via `api.GetPlayerPower(4)` (`compat.lua:926-936`) is the
  sanctioned sink; rogue widget M, parented to never-hidden `anchor_frame`.

Other bar findings:

- **Freeze-when-hidden is structural** for every class visual except hunter/power/
  stance/weave-range: widgets parent to `vf`/`bar_frame` and tick from the bar's own
  `OnUpdate` (`bars.lua:1528-1538`). Hunter's anchor-frame tick (`hunter_ui.lua:278-388`)
  is the working template others lack. Guide frame can strand stale-visible after its
  driver bar hides (`nextaction_ui.lua:453,890-892` vs revival via `:946-955`).
- **Forever melee GCD underlay is dead:** the duration-object Cooldown frame is created
  only for the ranged hand (`bars.lua:166-180`, verified) and consumed only there
  (`:1445-1453`); MH/OH numeric path never paints on Forever. Hunter ranged ships it on;
  warrior/rogue ranged ship disabled.
- Dead-on-Forever leftovers: druid OH/ranged default rows (`config_presets.lua:563-568`)
  vs MH-only hands (`main.lua:173`, verified); hunter `weave_range_enabled = true`
  (`config_presets.lua:726`) vs retirement migration (`main.lua:1245-1246`, verified —
  documented legacy default, still confusing); enemy-swing inert on Forever by design.
- Power bar anchors under MH by default (OH ships disabled everywhere); enabling OH
  later moves it. Stance icon dies if MH is disabled (needs primary anchor,
  `stance_icon.lua:555-562`).
- Guide frame hardcodes `MEDIUM` strata (`nextaction_ui.lua:350`) vs profile strata
  elsewhere; guide cooldown swipes have no Forever object sink.
- Smells: tracker-font helper triplicated (druid/shaman/warrior) bypassing shared
  `apply_font`; rogue energy-tick aura walk unthrottled per frame
  (`classes/rogue.lua:787-806`); Forever evaluator defaults unknown CP to `0`
  (`forever_guide.lua:1391,1584`) relying on outer suppression — brittle;
  quarantine recovery inconsistent (power/hunter stop permanently after 25 throws,
  weave-range backs off and recovers); `LSM:Fetch('border')` unpcall'd (`bars.lua:1006`).

## 5. Forever vs other clients (API truth + breakage risk)

Confirmed vs `origin/forever` (branch cites in forever lane report): PLAYER_SWING /
PLAYER_SWING_RANGE_UPDATE payloads, `C_SwingTimer.IsTargetWithinSwingRange`
nil-semantics, UNIT_COMBAT victim-side with secret amount (current scoped use correct).
Aura census: 21 `api.UnitAura(` sites, 0 bare-global aura calls outside compat;
`aura_icons.lua` reads nothing by design.

- **P1-verify — family leak (verified code fact, runtime UNVERIFIED):**
  `compat.lua:99-108` forces `family="FOREVER"` whenever `C_SwingTimer` is non-nil,
  before any Retail corroboration. Live's own swing timer uses the namespace
  (branch-cited in lane report) though its addon toc gates to camelot; if the C++
  namespace exists at load on Retail, Retail silently gets the Forever engine + gate-
  nilled classic lib. One probe closes it: Retail `/run print(C_SwingTimer)`.
  Fix: require corroboration (project/interface) or scope override to RETAIL/UNKNOWN,
  + smoke pin.
- **P2 — secret-matrix #1 still open:** all five per-class `hud_ability_cooldown`
  copies drop the restricted flag, so restricted Forever slots render ready instead of
  grey/object-swipe (`hud.lua:1610-1626` sink unreachable from them). DC2/DC3 fixed;
  DC1 (`hud.lua:433` bare `unit_guid`) and DC4 (paladin creature type) still open.
- No other cross-client breakage found by the lanes; Forever-only modules
  (`aura_icons.lua`) are inert elsewhere, classic paths untouched by Forever code.

## 6. Code smells (consolidated, excluding lane-local items above)

- Largest files: `option_tables.lua` 8636, `practice_ui.lua` 8206, classes 4–7.2k each,
  `main.lua` 4307, `compat.lua` 2935. Splits are post-2.2.8 planning, not blockers.
- `run_guarded` duplication hypothesis REFUTED — central `st.guard.run` exists; the real
  duplication is the ×5 `hud_ability_cooldown` copies and UH/CTH helper copies.
- Dead spot-checks: `bars.lua:1024` `configure_gcd_underlay`, `main.lua:246`
  `is_value_in_array`, empty `/test1` (`main.lua:4170-4174`), CTH guardian painter,
  aura hawk stub. TODO/FIXME/XXX = 0 in product tree. Tests: 62 suites on disk = 62
  registered, 0 unregistered. Line endings: LF everywhere, no CRLF mix.
- Options keys defined-never-read (sample): `bar_x_offset`, `force_show_in_combat`.
- `aura_icons.lua` smells: magic `SetAuraProcessingPolicy(·,0)` ×2, no explicit frame
  strata, undeclared dynamic state fields, stale size migration (22→27 vs default 25),
  diagnostics without list counts. Hand-maintained per-class id tables in both
  `aura_icons.lua` and `classes/*.lua` have already drifted (§3) — a shared ladder
  source is the durable fix.

## 7. UNVERIFIED — operator in-client / sea-trial probes (consolidated)

Each closes offline-unknowables; none blocks building the P1 list, several gate shapes:

1. Retail `C_SwingTimer` presence at load (family-leak impact) + `WOW_PROJECT_ID`.
2. Forever secrets regime in combat: `C_Secrets.ShouldAurasBeSecret()`,
   `ShouldUnitPowerBeSecret("player",4)`, `ShouldSpellCooldownBeSecret(<id>)` in/out
   of combat; CP restricted-ness; `GetComboPoints("player","target")` behaviour.
3. `SetCooldownFromDurationObject` taint acceptance in restricted combat (HU-39 U1).
4. Echo ids 1311703/1311704 names; Expose Prey tier/id; Strider Kick id; Windfury
   imbue aura id (10611?); druid `energized`/`reduced_claw_and_rake_cost` ids;
   Swift Judgement id. (Pattern: `/run print(GetSpellInfo(<id>))` / aura probes with
   the proc up.)
5. Pet/totem/cast ids painting on unit=`player`; hawk row-vs-Utility duplication;
   180s cap vs Forever Battle Shout once added.
6. Paladin twist success-text fidelity on Forever (scoring is CLEU-only by design);
   guide/HUD behaviour per HU-39/HU-41/HU-42 open matrices.

## 8. Ranked v2.2.8 plan (synthesis)

**P1 — build first**
1. [S] Family probe corroboration + smoke pin (`compat.lua:99-108`). Gates the
   "other clients unbroken" claim.
2. [S] Aura row P1 ids: Death Mark 1325758, Prowl 9913, Righteous Fury 25780,
   JotC 21183 (+duration reconcile), Battle Shout ladder + 180s-cap raise/exempt.
3. [S] Druid Rake id fix 9907→9904; gate Mangle bar off on Forever.
4. [S] Rogue envenom out of Forever core; fresh-profile default = Forever core
   template (all classes); re-pin template test to evaluator-emitted actions.
5. [M] Spec-resolved Forever HUD slots (reuse classic resolvers).
6. [M] Totem-clock widget (shaman, slot clocks).
7. [M] Combo points: probe first (P2 item 4 in bars lane), then rogue widget +
   druid pips default/secret-face decision, parented to `anchor_frame`.
8. [M] Forever melee GCD underlay object sink for MH/OH (or document classic-only).

**P2 — next**
9. [M] Restricted flag through ×5 `hud_ability_cooldown` (+ DC1/DC4 cleanups).
10. [S] Utility gaps: Thistle Tea, elementals, Survival Instincts (ids per probe);
    consumables only if operator rules HU-12(ii).
11. [M] Dedupe displays: class debuff bars vs aura row (default-off or documented);
    Expose Armor suppressor visibility decision.
12. [M] Guide never-hidden driver (self-revive) + profile strata.
13. [S] Tracker fonts → `apply_font`; rogue tick throttle; UH/CTH `canaccessvalue` guards.
14. [S] Hunter serpent Forever ranks in class table; remove dead hawk/guardian surface.

**P3 — housekeeping**
15. Dead keys/options (`bar_x_offset`, `force_show_in_combat`, druid OH/ranged rows,
    hunter weave default), unknown→0 contract in `forever_guide.lua`, quarantine
    recovery unification, `LSM:Fetch` pcall, aura table shared-ladder source,
    aura diagnostics counts, 16-cap priority for long debuffs, file splits.

## 9. Decisions needed from operator

1. **Commit the Dec 12–13 wave first** (44 modified files uncommitted, HEAD is
   Dec 11) or fold into 2.2.8? Audit read the working tree as-is either way.
2. **Dedupe call:** class debuff bars (default-on today) vs the Forever aura row —
   keep both, default class bars off on Forever, or remove on Forever?
3. **Combo-point default:** ship druid pips on-by-default + build rogue pips in
   2.2.8 (recommended P1 #7), or document opt-in and defer?
4. **Consumables in HUD** (HU-12(ii), open since Oct): potion/healthstone slots in
   utility group, or stay rotation-only?
5. **Scope:** stay 6 classes (mage/priest/warlock APLs exist in corpus; engines
   absent since Dec-12 note) — confirm 2.2.8 stays 6-class.

*Method note: lane summaries were treated as claims; every headline above was re-checked
in-tree by the orchestrator. Method-dependent counts (shared-function census, git status
mid-audit) are flagged where they differ. Nothing in product code was modified by this
audit; baseline gates re-verified 64/0 + luacheck 0/0 at dispatch.*
