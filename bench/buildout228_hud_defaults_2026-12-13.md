# v2.2.8 build lane — Forever HUD core/default/spec fixes (2026-12-13)

BUILD lane (hud-defaults), sole writer for the owned files. Built on the
combo-points + racials commits (65/0 per dispatch). No git ops by this lane.
Authorities read first: `bench/audit228_synthesis_2026-12-13.md` §1/§8 items
4–5, `bench/audit228_hud_2026-12-13.md` (full), `bench/lessons.md`,
`desks/journal.md` tail. Every audit cite below was re-verified in-tree
(post-edit line numbers given).

Caller interpretation honoured: the Forever Main HUD shows the class/spec's
real rotation (evaluator-emitted actions), nothing evaluator-dead by
default, per spec not per class-union.

## A. Forever core = evaluator-emitted (config_presets.lua)

Method: enumerated every `out.action` literal in the six `evaluate_<class>`
bodies (`forever_guide.lua`), mapped guide actions to HUD keys via the
`GUIDE_KEY_OVERRIDE` spell join (`raptor_strike`→`raptor`, `ea`→`expose`,
`demoralizing_roar`→`demo_roar`, `ferocious_bite`→`bite`), and compared
against every `core = true` slot in the six `HUD_TEMPLATES_FOREVER` tables.
Skeleton distinction applied per brief: an arm gated fail-closed on a
producer-less input (target_count etc.) stays core-eligible when the Dec APL
casts the spell; a slot with no arm at all is evaluator-dead.

**Only one core slot changed across all six classes:**

| Class | Slot | Evaluator / APL evidence | Verdict |
|---|---|---|---|
| ROGUE | `envenom` (1310703 "Venom") | No `out.action = "envenom"` anywhere in `evaluate_rogue` (`forever_guide.lua:1487`); header comment `:1491-1492` "the Dec APL casts no 1310703 anywhere"; `grep -c 1310703 docs/apls_forever_2026-12-10/rogue/dps/default.apl.json` = 0 | **REMOVED from core** (`config_presets.lua:1599`, `envenom = false`); kept `true` in `full` |
| WARRIOR | all 13 core-true (`rend op ms bt ww execute slam revenge shield_slam shield_block hamstring cleave spearing_strike`) | Every one is emitted (`evaluate_warrior:943` arms/prot/fury/general). `cleave` is a target_count skeleton (`:1058,1104`) but APL-cast: `warrior/dps/{arms,fury}.apl.json` + `protection/default.apl.json` cast 20569 under `numberTargets > 1` | keep all, no change |
| PALADIN | all 7 core-true (`holy_strike judge consecration exorcism how holy_shock holy_shield`) | All emitted (`evaluate_paladin:1157`). Prot `holy_shock` arm is a ready-only skeleton (`:1197` area comment) but the shockadin arm emits it live and the prot APL casts it | keep all, no change (`sotc` was already core-false; no arm emits it) |
| HUNTER | all 10 core-true (`raptor strider_kick mongoose_bite arcane multi wing_clip aimed sniper volley rapid_fire`) | All emitted (`evaluate_hunter:1357`). `volley` skeleton `target_count >= 5`, APL-cast (`hunter/dps/default.apl.siml:23`, `turret.apl.siml:24`); `aimed`/`sniper` var-gated exactly as the APL vars (`default.apl.siml:39-41`, `turret.apl.siml:37`) | keep all, no change |
| ROGUE (rest) | `ss eviscerate rupture mutilate hemo backstab riposte death_mark garrote shank vanish` | All emitted (`evaluate_rogue:1487`). `riposte` is NOT a skeleton: live producer at `classes/rogue.lua:1223-1230` feeds `riposte_usable`; evaluator reactive cue `:1515` (no APL row — sims don't model the parry window, comment `:1511`) | keep all |
| DRUID | all 16 core-true (`maul swipe claw shred rip bite lacerate primal_bite rake ravage shifting_power moonfire insect_swarm starfire wrath hurricane`) | All emitted (`evaluate_druid:1645`). Bear `swipe` gated on Lacerate unknown — live condition, APL-cast | keep all, no change (`enrage`/`tigers_fury` already core-false; enrage retired `:1658`) |
| SHAMAN | all 7 core-true (`flameshock stormstrike earthshock firenova weave chain_lightning windfury_totem`) | All emitted (`evaluate_shaman:1827`). Enh `chain_lightning` AoE leg is a skeleton (comment `:1880` area) but the elemental arm emits it live; APL casts it in both simls | keep all, no change (`lightningshield` already core-false and unemitted — retired `:1880`) |

Emitted-but-core-off keys are unchanged by design (de-bloat to Utility /
Class-Tools / stance / guide surfaces; verified covered in tests): hunter
`serpent immolation_trap explosive_trap hawk hunters_mark`; warrior
`hs sunder shield_wall last_stand demo_shout thunder_clap`; paladin
`divine_favor sor soc sof rf`; rogue `expose snd`; druid
`barkskin frenzied_regen demo_roar faerie_fire innervate`; shaman
`searing strength_of_earth watershield elemental_mastery mana_spring_totem`.
Non-emitted core-false keys unchanged: warrior `bloodthrill` (proc input
only), `reckless_swings` (APL-cast, no guide arm — `forever_guide.lua:159`
comment; audit DEAD-evaluator/KEEP-APL, stays full-only), `battle_shout`;
paladin `sotc`; druid `enrage tigers_fury`; shaman `lightningshield`;
hunter `aspect_hawk`; all trinkets (never evaluator actions).

Classic templates untouched (pinned by the classic-template block in the
rebuilt suite + `hud_templates_state` green).

## B. Fresh-profile default = Forever core (all 6 classes)

Mechanism (data-only; no config.lua migration, no hud.lua read-side change):
every Forever key now ships an explicit `hud_forever_show_<key>` default in
`ST.<CLASS>.defaults` (`config_presets.lua`, per class) whose value equals
the core template's slot value — core-true keys ship `true`, core-false ship
`false`, trinkets ship `false`. Geometry needs nothing: the shared defaults
already equal core geometry (36/2/horizontal/no-match,
`config_presets.lua:77-80`).

Why this seam is safe:
- AceDB `copyDefaults` (`Libs/AceDB-3.0/AceDB-3.0.lua:125-128`) fills only
  keys where `rawget(dest, k) == nil` — including filling `false` leaves —
  so saved deliberate picks are never overridden: a template pick writes
  every key, a manual toggle writes its own, both survive.
- A profile that never picked a template resolves exactly the core set
  through `HUD.icon_should_show`'s `== false` hides rule (`hud.lua` post-edit
  ~954), and the options/dashboard toggle getters now read the effective
  default instead of nil.
- The classic `hud_show_*` namespace is untouched (fresh classic profiles
  byte-identical behaviour); `hud_forever_show_*` keys are inert off-Forever
  (family-aware `hud_show_key`, `option_tables.lua:115`).
- The stored `hud_template` id deliberately stays `nil` (Custom): shipping
  `"core"` as the stored default would be refilled by copyDefaults after a
  user picks Custom (setter writes nil), misreporting a deliberate Custom.
  The visible set is the contract; the panel select reading "Custom" on a
  fresh Forever profile until the user makes an explicit pick is the
  accepted residual (see Residuals).

New divergent-false keys this adds beyond the previous de-bloat falses:
warrior `bloodthrill reckless_swings trinket1 trinket2`; paladin
`sotc trinket1 trinket2`; rogue `envenom trinket1 trinket2`; druid
`tigers_fury trinket1 trinket2`; shaman `lightningshield searing
mana_spring_totem trinket1 trinket2`; hunter `trinket1 trinket2` — plus
`true` defaults for every core-true key.

## C. Spec-resolved Forever slots

Source of spec membership (verifiable, now executable): new
`FG.HUD_SPEC_ACTIONS` (`forever_guide.lua:430`) — per class, per spec, the
HUD keys of every `out.action` in that evaluator arm (arm order preserved;
rogue shared rows repeated per spec + its builder; shaman `general` =
enhancement fallthrough; druid `caster` = `{}` because that arm is
hold-only). The table is pinned against a test-time source scan of the
evaluator bodies (see Tests), so it cannot drift silently from the arms.

`FG.get_hud_slots(class, spec)` (`forever_guide.lua:497`): with a spec whose
list is non-empty, spell slots filter to that set; trinkets always ride
along. Nil spec, unknown spec, or empty-list spec (`caster`) returns the
full union — never an empty HUD. Existing nil-spec callers (options panel
`hud_slot_toggles_for`, dashboard) keep the union unchanged.

Creation-time resolution: `FG.resolve_hud_spec(class, inputs)`
(`forever_guide.lua:536`) dispatches to the existing per-class resolvers
(`:866+` post-edit). `hud.lua:705` (HUD.create, the one creation seam) now
resolves the spec and passes it in — a 9-line comment+call change, flagged
here because the brief's hud.lua clause named the fresh-default seam; this
is item C's creation seam and cannot live elsewhere without breaking the
nil-spec union contract of the panel/dashboard callers.

Explicit current behaviour (unchanged lifecycle): slots freeze at creation,
exactly like classic `resolve_guide_slots` at post_init. A mid-session spec
change does not rebuild the row; it picks up the new spec's row on the next
creation (/reload). Creation-time limits, stated plainly: with no gather
inputs yet, resolvers ride spell-known probes — druid cat/bear need
`form_index` (unavailable at creation) so an out-of-form cat/bear druid
resolves `caster` → union fallback (balance resolves via Moonkin-known);
rogue `combat_bs` resolves `combat_ss` unless Mutilate/Hemo is known
(`mh_is_dagger` is a gather input). Both degrade to safe rows, never wrong
empty rows.

## D. Missing classic widgets (option_tables.lua)

Audit key list corrected against the tree: paladin prot slots are
`holy_shield as rf sor` (`classes/paladin.lua` `HUD_SLOTS_PROT`, post-edit
~4230) — but only `holy_shield` had a shipped default (`false`); `as/rf/sor`
had none (nil = shown). Druid bear-only slots are
`lacerate swipe faerie_fire demo_roar frenzied_regen`
(`classes/druid.lua` `hud_slots_bear:3326` pre-edit numbering), defaults
already shipped `true`.

Added, following neighbouring patterns exactly:
- Paladin explicit widgets `hud_show_holy_shield` (8.55), `hud_show_as`
  (8.56), `hud_show_rf` (8.57), `hud_show_sor` (8.58) in
  `ST.class_opts_funcs.PALADIN` after `hud_show_how_wrath` (8.54), same
  toggle/getter/setter shape. Orders collision-free (next section is 9.0);
  on Forever the existing D1 replacement strips the classic list and
  regenerates from the guide set (`as` has no Forever slot, stays absent).
- Druid fallback toggle list +5 bear entries (`option_tables.lua:6790`
  area); orders auto-assign sequentially in `hud_rotation_widgets`.
- Behaviour-preserving defaults `hud_show_as/rf/sor = true` in
  `ST.PALADIN.defaults` (`config_presets.lua:1187` area) so the new toggles
  read the effective (previously nil=shown) default truthfully. Visible
  rows unchanged on every family.

## Tests (focused only; no run.sh, no new suite)

Rebuilt `tests/forever_hud_templates_state.lua` (209 → 595 checks): the
frozen `EXPECTED_CORE`/`ACTIONS` lists are gone. Expected core is DERIVED at
test time as `union(FG.HUD_SPEC_ACTIONS) − EXCLUDED_FROM_CORE` (documented
exclusions only), minimal = first five derived-core keys in declaration
order; an independent source scan of `forever_guide.lua` (every
`out.action` literal per evaluate body, ternaries included, mapped through
the guide/HUD spell join) must equal the spec table's union; emitted-minus-
core must equal the exclusion set exactly; every non-core emitted key must
have side/debuff/stance/guide coverage; fresh-default pins (defaults ==
core per key, saved-full stays full, deliberate false/true survive an
absent-key merge, `hud_template` ships nil); named envenom pins (core
false, full true).
`tests/forever_guide_state.lua` §17 (1984 checks): druid cat/bear/balance
sets (10/10/8 slots, cat∩balance = ∅, bear∩cat = {faerie_fire}), warrior/
paladin/hunter/shaman membership spot-pins, rogue builders + envenom in no
spec but present in union, caster/unknown/nil → union fallback, trinkets
everywhere, `resolve_hud_spec` pins + end-to-end cat resolution.
`tests/hud_state.lua` (1056): hud.lua creation-wiring source pins.
`tests/options_load_state.lua` §28 (4077): paladin prot + druid bear widgets
exist at collision-free orders and round-trip get/set on the classic
namespace; Forever paladin `as` absent.

Focused results on the final tree (all exit 0):
- `lua5.1 tests/forever_hud_templates_state.lua` — 595 checks, 0 failed
- `lua5.1 tests/forever_guide_state.lua` — 1984 checks, PASS
- `lua5.1 tests/hud_state.lua` — 1056 checks, PASS
- `lua5.1 tests/options_load_state.lua` — 4077 checks, 0 failed
- `lua5.1 tests/hud_templates_state.lua` (classic templates) — 958 checks, 0 failed
- `luacheck` on all 8 touched files — 0 warnings / 0 errors; `luac5.1 -p` clean

Mutation proofs on an isolated `/tmp/opencode/mut228` copy (rsync excl.
Media/docs/.git; each mutation FAIL + exit 1, pristine restored green after
each; copy removed after):
- M1 envenom back into rogue core → 5 FAILs (core shown-set, de-bloat pin…)
- M2 fresh default envenom → full value → FAIL (fresh-default==core pin)
- M3 spec filter bypassed (`if true`) → 25 FAILs in forever_guide_state §17
- M4 `riposte` removed from all five rogue HUD_SPEC_ACTIONS lists (one
  evaluator action removed from the derivation) → FAIL (core shown-set +
  source-scan union mismatch)
- M5 hud.lua spec pass removed → FAIL (creation-wiring pin)
Brief minimum (envenom, fresh-default, spec-filter) covered by M1/M2/M3.

## Residuals / filed items (not STOPs — everything in A–D landed)

1. **FILED for orchestrator — `tests/forever_hud_gate_state.lua` (off-limits
   to this lane) now fails exactly 10 superseded pins, nothing else:**
   - Creation-count pins ×5 (`PALADIN 15→8, WARRIOR 24→7, HUNTER 18→17,
     ROGUE 16→12, SHAMAN 15→12`; druid passes via caster→union): the pin
     compares `HUD.create` icons against the nil-spec union. Suggested fix:
     compare against `FG.get_hud_slots(cls, FG.resolve_hud_spec(cls))`
     (the sandbox's empty spell book resolves general/ranged/combat_ss/
     caster/enhancement exactly as in-client creation does).
   - Collision-default pins ×5 (`hud_show_<key> still ships false` half
     still passes; the `no hud_forever_show_<key> default ships` half now
     fails for holy_shield/holy_strike/lightningshield/searing/claw):
     suggested fix: assert the Forever-namespace defaults exist with core
     values (`true` for holy_shield/holy_strike/claw, `false` for
     lightningshield/searing) while the legacy `hud_show_*` falses remain —
     the namespace separation the pin exists for is preserved.
   The orchestrator's full-harness run will show these 10 until the pins
   are reworked; no other suite is affected (all five focused suites green).
2. Panel template select reads Custom on a fresh Forever profile whose
   visible set is core (stored id ships nil by design, item B) until the
   user explicitly picks a template. Cosmetic; display is correct.
3. Creation-time spec limits per item C (druid form, rogue dagger input)
   and frozen-at-creation rows (classic parity) — in-client confirmation
   owed at the sea trial like every Forever HUD behaviour.
4. `reckless_swings` remains a full-only, guide-less main-HUD slot
   (audit §2A DEAD-evaluator/KEEP-APL). Adding its evaluator arm or moving
   it to Utility is outside this lane's owned files (evaluator arm would
   be forever_guide.lua logic + APL gate context the audit flags
   unverified); core/default already hide it, so the fresh row is clean.
