# Audit — SwedgeTimer 2.2.5 vs latest WoW Forever APLs — 2026-12-10

**Question:** audit current addon, refresh APL/docs from the URLs used before, assess readiness for next version + each class raid-ready on WoW Forever (Camelot 16001).

## 0. Sources refreshed today (NOT the November files)

Prior snapshot URLs are recorded in `bench/rotation_gap_vs_apl_2026-10-20.md` §0.1 + `bench/*_apl_utility_build_2026-10-20.md`:

| snapshot | upstream (raw.githubusercontent.com) | pinned commit fetched 2026-12-10 | local |
|---|---|---|---|
| Forever (was `docs/apls_2026-11-03/`, 28 files) | `wowsims/forever/master/ui/specs/...` | `0bc8bf060bb7` 2026-12-10T16:57Z "[Mage] Remove Innervate default" | `docs/apls_forever_2026-12-10/` (141 files + `_MANIFEST.tsv`) |
| TBC (was `docs/apls_tbc_2026-11-03/`, 111 files) | `wowsims/tbc-new/master/ui/specs/...` | `24606be6bae2` 2026-11-01T17:46Z (no upstream commits since Nov snapshot) | `docs/apls_tbc_2026-12-10/` (279 files + `_MANIFEST.tsv`) |

Layout mirrors November: path relative to `ui/specs/`, `apls/` segment stripped. November dirs untouched (supersede, don't overwrite). Manifest in each dir lists local path, upstream path, pinned URL, bytes, sha256[:12].

Other repos checked, NOT re-snapshotted (heads predate November): `wowsims/classic` HEAD 2026-07-24, `wowsims/sod` HEAD 2026-07-24, `wowsims/wotlk` HEAD 2025-12-22. Their Nov/Oct citations in bench/ therefore still describe upstream HEAD.

### Nov → Dec diff (Forever, same-path files)

- **19 files changed** at same path: hunter (5), paladin ret/prot defaults+default+holy_shock (4), rogue default+presets, shaman presets (2), warrior arms/fury/prot (3), mage (3).
- **Druid json→siml migration:** `druid/{balance,feralbear,feralcat}/*.apl.json` removed upstream; now `*.apl.siml` (+`defaults.siml`). November druid APLs are dead format.
- **New shared hunter files:** `common/pull/track/walk_in/weave_common/normal_weave/turret_hawk/turret_multi.apl.siml` + `builds/{bm,mm,sv,sv_melee,sv_weave}.siml` + 6 gear sets. `default.apl.siml` now `use "weave_common.apl.siml"` — November hunter snapshot alone no longer resolves.
- **New paladin:** `retribution/uw_sor_sof.apl.siml`, `retribution/buffs.siml`, `builds/{holy_shock,unsealed_wrath}.siml`, `gear_sets/*`.
- **New warrior:** `dps/fury_2h.apl.json`. **New mage:** `arcaneFireFill/ffb.apl.json`. **New priest specs** (no addon class support — out of scope).
- **Removed:** `shaman/{elemental,enhancement}/testing.build.json` (superseded by `defaults.siml` in Dec tree) — `forever_guide.lua:1432` cites exactly that removed file.
- **TBC:** 0 same-path files changed (upstream idle since 2026-11-01); Dec adds 168 `gear_sets/**` files November didn't capture.

## 1. Tree state (verified 2026-12-10)

| item | evidence |
|---|---|
| Version | `SwedgeTimer.toc:6` + `main.lua:5` = **2.2.5** (in sync) |
| TOC | single `SwedgeTimer.toc`, Interface `11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001` |
| Offline gate | `bash tests/run.sh` → **63 steps / 0 failed** (re-run today, exit 0); luacheck **0 warnings / 0 errors / 112 files** |
| In-client Forever | **UNCONFIRMED for 2.2.5** (`CHANGELOG.md:5`). No in-client pass recorded since the v2.2.2 matrix (`bench/inclient_validation_matrix_v222_2026-11-16.md` V-1…V-10 all still open) |
| Open operator items | HU-39/41/42 (`hands-up.md`) — in-client proof owed; U1 protected duration-object sink (`bars.lua:1670`, `hud.lua:1620`, pcall'd but pcall ≠ taint proof); U2 `C_SwingTimer.IsTargetWithinSwingRange` band; P2 `compat.api.GetSpellInfo` still raw passthrough, no pcall (`compat.lua:191-207`) |

**Structural verdict:** swing engine (`swing_source.lua` PLAYER_SWING), secret guards, single-TOC gate, Forever guide/HUD/aura/utility/stance/power surfaces are all present and offline-green. Nothing structural blocks a Forever raid session; everything below is rotation-content drift Nov→Dec plus the standing in-client unknowns.

## 2. Per-class Forever raid readiness (vs Dec APLs)

Legend: **READY** = Dec APL behaviour matched in guide+aura/HUD; **STALE** = core present, Dec additions missing; **NOT READY** = Dec rotation rework not modelled.

### Warrior — STALE (closest)

Guide (`forever_guide.lua:749` evaluate_warrior): shield_wall/last_stand/shield_block/shield_slam/bt/ms/revenge/sunder/thunder_clap/demo_shout/rend/op/ww/slam/execute.

Dec APL changes (`arms/fury/protection.apl.json` diff):
- Battle Shout prepull+upkeep `25289 → 11551`; Rend cast `25286 → 11567` (tag 1); `1329555` added (aura_icons.lua:255 labels it "Reckless Swings"); `1310222` added (aura_icons candidates only, `aura_icons.lua:258,361`).
- Fury Rend now gated `rage <= 40` + 1-target; Overpower rage cap 73 removed (`Overpower: Can Cast`); OP/Rend stance-weave now rage≤40-gated strict sequences.
- Sunder/refresh suppressed while aura `11198` active on target.
- Prot: adds stances `2458/71`, `11601`; removes `25288/5302`.

Conflicts in current guide: Rend prompts at `rage >= 10` whenever down (`forever_guide.lua:801,834,888,912`) — Dec fury APL wants Rend **only** at rage ≤40; no `1329555`/`1310222` action (display-only in aura row); no Sunder-vs-11198 suppression found.

**Next-version work:** verify names/ids in-client (`1329555`, `1310222`, `11198`), add Rend rage≤40 + OP-cap-removal + Sunder suppression to warrior evaluator, decide if `1329555` is a guide action or HUD cue.

### Paladin — NOT READY for Unsealed Wrath/MCP; base twist STALE

Guide (`:935`): rf/judge/consecration/holy_shock/holy_shield/holy_strike/how/exorcism (Prot + Ret/HS arms).

Dec APL (`retribution/default.apl.siml`, 8.1 KB vs 4.3 KB Nov; new `uw_sor_sof.apl.siml`):
- **Manual Crowd Pummeler twist (new):** prepull `-30s item_swap(swap1)`, `MCP twist` = Unsealed Wrath + MCP known + swap set; SoR↔SoF twisting under MCP, Judgement suppressed under SoF (taunt), swap-back `auto_time_since_last <= 0.1s` after Haste expiry, mana-for-both-swaps guard.
- Seal stack caps now vars: `Max SoC Stacks=3`, `Max SoR Stacks=1`, MCP caps 3/1; `Twist has stopped` + `Judgement outlasts the swap` gates added.
- `$wf_guard` **removed**: `judgement if seal_of_fury inactive`; `holy_strike if $judge_realism_protection` (no WF guard); Exorcism/Consecration gates loosened to `current_mana_percent >= 10%` only (swing/Judge/HS conditions dropped).

Addon: `manual_crowd_pummeler`/`seal_of_fury` casting ABSENT (grep 0 in forever_guide/classes/paladin actions; `1311703` Echo only in paladin.lua:2/aura_icons). Twist engine (`twist.lua`/`nextaction.lua`) predates MCP/SoF.

**Next-version work:** model UW+MCP rotation (new spec arm or UW toggle), SoF/SoR MCP twist + stack-cap vars, remove WF-guard-equivalent gating, loosen Exo/Cons gates. Highest-effort class lane.

### Hunter — STALE (ST close, AoE missing)

Guide (`:1113`): melee arm raptor/mongoose/strider/immolation/wing_clip/hawk + ranged serpent/arcane/multi/aimed/sniper/hawk.

Dec APL (`default.apl.siml` diff):
- AoE new: `explosive_trap if number_targets>=2 and in_melee`, `channel volley if number_targets>=5`, `multi_shot if number_targets>=2` before Serpent, `multidot(serpent_sting, max_dots=3) if mana>50%`.
- `autocast_other_cooldowns if at_range` (was `>=5s`); weave group extracted to `weave_common.apl.siml` (`$wait_at_melee`/`$time_to_weave=250ms` removed from default); Aimed Shot weighed by new `$time_to_melee` var.
- New APL variants `normal_weave/turret_hawk/turret_multi/pull/track/walk_in` not in November snapshot.

Addon: `volley`/`multidot` ABSENT in guide (grep); explosive_trap present only as melee immolation-tier. Summon Hawk 2×18s tracker (2.2.5) matches Dec `sequence "HHA"` + `summon_hawk` rows.

**Next-version work:** AoE arm (target-count input — currently no `number_targets` gather found), Serpent multidot, verify weave-prog timings vs `weave_common.apl.siml`.

### Rogue — NOT READY (Dec rework)

Guide (`:1213`): riposte/snd/ea/envenom/rupture/evis/mutilate/backstab/hemo/ss.

Dec APL (`rogue/dps/default.apl.json`, spell-id diff):
- Added: `1325758` (Death Mark r4 finisher, CP≥4 — now top finisher), `1329549` (Boot Knife builder), `1310711` (Flawless Execution talent gate), `1316709`, `1329256`, `14165`, `14171`, `14079`, `399956` (Dirty Deeds), Garrote `11290 r6`, Ambush `11269 r6`.
- Removed as casts: `1310703` (Venom — now talent-gated, not cast), `1310721/1310723`, `462707`.
- Opener rework: `Start In Stealth` / `Use Vanish for Damage` / `Use Ambush when Vanishing` vars; Vanish→Garrote/Ambush sequences; `462707` stealth aura → `1329326` (Ghostly Strike) gate.
- `Use Backstab` default flipped true→false; SnD/EA/Expose logic re-gated on new talents.

Addon: `1325758`/`1316709`/`death_mark`/`boot` ABSENT in guide; Garrote exists in classic rogue_guide but Forever evaluator has no garrote/death_mark/boot_knife/vanish-ambush actions.

**Next-version work:** Death Mark finisher priority, Boot Knife builder arm, Garrote r6 upkeep, Vanish opener, talent gates. Second-largest lane after paladin.

### Druid — STALE (format change + adaptive rework)

Guide (`:1303`): barkskin/frenzied_regen/enrage/faerie_fire/demoralizing_roar/primal_bite/lacerate/swipe/maul (+cat ravage/shred/rip/bite/rake/claw).

Dec APL (`feralcat/adaptive.apl.siml` 12.4 KB siml, replaces 58 KB json):
- Shifting Power ceilings: SP 53 energy / Howling SP 48 + 8s cutoff; MCP swap (`Ready to return to main weapon` ≥30s, no Haste); Tea ceiling 15 / Demonic+Dark Rune mana rules; Ravage approach 10 (30 with Clearcasting).
- Bite thresholds now scale with Blood Frenzy rank (5 CP no-BF / 4 CP BF; energy targets 75/85/65/60/45); Rip CP 4 target / 5 preferred; positional builder thresholds 60/65/70 (Howling).

Addon: `shifting_power` present in `classes/druid.lua:4056` rotation table (rule F1) but **not** in `forever_guide.evaluate_druid` action list — which path drives Forever cat in-client is UNCONFIRMED and must be pinned before raid. No Howling/BF-rank bite thresholds found in Forever evaluator.

**Next-version work:** pin Forever cat driver path, port SP ceilings + BF-rank bite table + MCP swap cue.

### Shaman — STALE (Enhancement); Elemental baseline only

Guide (`:1434`, cites removed `enhancement/testing.build.json`): flameshock/stormstrike/weave(LB@MW5)/earthshock/firenova/soe/searing/watershield/lightningshield.

Dec tree: enhancement has **no `default.apl`** — only `defaults.siml` (talents `053303102-...`, 2H `the_unstoppable_force`, MCP item_swap, WF imbue) whose priority block includes stormstrike/lightning_bolt/earth_shock/fire_nova/**chain_lightning** + totem/weave upkeep. Elemental likewise only `defaults.siml` (no evaluator arm in addon — `evaluate_shaman` header says Enhancement/General only).

Addon: `chain_lightning` ABSENT in Forever guide; lightning_bolt present as MW5 weave only.

**Next-version work:** re-source shaman evaluator from `enhancement/defaults.siml`, add Chain Lightning arm, decide Elemental scope (none today).

## 3. Cross-cutting Forever unknowns (unchanged, still blocking "verified")

1. **U1** duration-object sink taint acceptance in restricted combat (`bars.lua:1670`, `hud.lua:1620`).
2. **U2** `IsTargetWithinSwingRange` band for enemy in/out of instance.
3. **P2** `compat.GetSpellInfo` cold/restricted throw (`compat.lua:191-207` still unhardened).
4. **In-client matrix** V-1…V-10 (`bench/inclient_validation_matrix_v222_2026-11-16.md`) — login, combat, hunter bands, power restricted paint, stance/aspect, diag receipts. No client run in this audit; all render/taint claims UNVERIFIED.

## 4. Recommended next-version lanes (order)

1. **In-client Forever proof session** (operator): run matrix V-1…V-10 on 2.2.5, paste `/st diag`. Closes §3 before any rotation claims ship.
2. **Warrior lane** (small): Rend ≤40 rage, OP cap removal, Sunder-vs-11198, `1329555`/`1310222` id+name verification → guide actions.
3. **Hunter AoE lane** (small-medium): target-count gather, Volley/Explosive≥2/Multi≥2/Serpent-multidot arms, weave_common timing check.
4. **Druid lane** (medium): pin Forever driver path, SP ceilings, BF-rank Bite table, MCP cue.
5. **Shaman lane** (medium): re-source from `defaults.siml`, Chain Lightning, Elemental scope decision.
6. **Rogue lane** (large): Death Mark/Boot Knife/Garrote/Vanish opener + talent gates.
7. **Paladin lane** (large): UW+MCP twist, SoF, stack caps, WF-guard removal, Exo/Cons loosening; new `uw_sor_sof` spec arm.

Each lane: red-first pins + mutation proofs on `/tmp` copies per AGENTS.md, version bump only at release.

## 5. Limitations

- No game client run; spell **names** for new ids (`1329555`, `1310222`, `1316709`, `1329256`, `14165`, `14171`, `399956`) are UNCONFIRMED here — ids are APL-verbatim, names must come from Dec spell data / in-client `GetSpellInfo`.
- Audit is Forever-vs-Dec-APL only; Era/TBC/Wrath/Cata/Mists rotations audited against their (unchanged) upstreams separately. TBC Dec snapshot = Nov content + gear_sets.
- `forever_guide.lua` evaluators were mapped by action census + targeted reads, not line-by-line re-audit of all 1,787 lines.

## 6. Addendum — implemented 2026-12-10 (v2.2.6)

Implemented in `forever_guide.lua` (+ presets in `config_presets.lua`), spell ids/names verified against `wowsims/forever@0bc8bf0 sim/<class>/spell_data_auto_gen.go`:

- **Warrior:** Fury Rend `rage<=40` (+ single-target when counted); Sunder suppressed on confirmed Expose Armor (lazy `scan_unit_aura` bridge, unknown = nil + tick flagged, never suppresses); Spearing Strike (`1310222`) arm on creature-type gate (`Dragonkin|Dragon|Giant`, strings UNCONFIRMED); Reckless Swings (`1329555`) HUD-tracked only. OP no-cap already matched Dec — pinned.
- **Paladin:** Ret Exo/Cons Dec mana-only gates; MCP swap arms skeleton-gated on explicit `mcp_swap_to_sof/from_sof` inputs (no producer).
- **Hunter:** Volley ≥5, Multi ≥2 before Serpent, Explosive Trap weave ≥2 — all `target_count` skeletons (no producer, D4).
- **Rogue:** Death Mark finisher CP≥4; Garrote upkeep from existing gather (`garrote_dot_active` bridge, explicit-false only); Shank builder fallback when spec builder unaffordable.
- **Druid:** Cat Shifting Power energy≤53 (Howling 48 variant residual).
- **Shaman:** Chain Lightning AoE skeleton (target_count + explicit SS-debuff input, fail-closed).

Tests: `forever_guide_state` 1697 checks (+Dec pins §13, ladder 90 spells), `forever_hud_templates_state` 201 checks, `forever_hud_gate_state` green after the Expose-unknown polarity fix. Mutations M1–M6 (Rend gate, Death Mark, SP ceiling, Exo threshold, Sunder gate, Volley count) all killed on `/tmp/mut226` copies (exit 1, exact pin named). Corrections to §2 names: `399956` is Mutilate (not Dirty Deeds); `1329549` is Shank; `11567` is Heroic Strike rank; `11198` is Expose Armor rank.
