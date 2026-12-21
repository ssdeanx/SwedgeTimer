# SwedgeTimer v2.3.0 - deep HUD/aura/bars/dashboard audit + polish (2026-12-15)

Scope: current tree review (2.2.9 + the uncommitted 2.3.0 wave-1 edits), code-smell
tracing of the HUD families, Forever-first correctness (never breaking Era /
Anniversary / Wrath / other families), WoW MCP verification, dashboard class +
ability icons, class-bar fixes, and a ranked implementation plan for what is still
missing. This file is the work product; code changes landed in the working tree
alongside it (no commit made - operator owns commits).

## 0. State review (verified in-tree)

- Version 2.2.9 (`SwedgeTimer.toc:6`, `main.lua:5`). Single TOC, Interface
  `11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001`.
- The working tree already carried the 2.3.0 wave-1 polish edits (18 modified
  files: bars/power/aura shadows, combo visibility, practice strata, etc.). The
  baseline offline gate before this session: `bash tests/run.sh` **67 steps,
  0 failed**; luacheck 0 warnings / 0 errors in 120 files.
- The four 2026-12-15 verify-* lanes were dispatched by the earlier session but
  left no bench reports on disk at audit start (their rows still read "running").
  Nothing in this report relies on them; every claim below was checked again in
  the tree.
- Sea-trial debt for 2.2.7-2.2.9 is still open (in-client confirmation remains
  the only proof for client API/aura paint behaviour).

## 1. HUD group semantics (traced, not guessed)

### Main Cooldown HUD (`hud.lua` + `forever_guide.get_hud_state`)
- One horizontal/vertical icon row for the class's Main-HUD slot list. Forever
  slots come from `forever_guide.get_hud_slots(class, spec)`; Classic slots come
  from `ST.<CLASS>.HUD_SLOTS`. Icons gate on `hud_show_<key>` (classic) or
  `hud_forever_show_<key>` (Forever).
- State source per icon on Forever: `api.GetSpellCooldown` (localized name
  first / spell id fallback, with the restricted flag), running GCD echo, usable
  / range probes, and condition glows (Exorcism undead/demon, Execute/HoW <20%,
  OP/Revenge/Riposte/Mongoose/Counterattack usable). It does NOT paint aura
  durations; those belong to `aura_icons.lua`.
- Restricted Forever cooldown reads show the grey unknown face or the native
  `SetCooldownFromDurationObject` swipe; they never fake ready and never compare
  secret numbers.
- **Operator rule (2026-12-15): the Main HUD is low-cooldown rotation ONLY.**
  Implemented as `forever_guide.MAIN_HUD_EXCLUDE` (filtered inside
  `get_hud_slots`, so HUD creation, options panel and dashboard cards all share
  the one source):
  - HUNTER: `rapid_fire` (5 min class cooldown -> right Utility HUD; operator
    call), `aspect_hawk` (permanent aspect identity -> hunter aspect icon).
  - WARRIOR: `shield_wall`, `last_stand`, `reckless_swings` (class cooldowns ->
    Utility), `battle_shout`, `bloodthrill` (buff/proc -> Class Tools / aura).
  - PALADIN: `divine_favor` (Utility), `rf` (long buff -> Class Tools / long row).
  - ROGUE: `vanish` (Utility).
  - DRUID: `barkskin`, `frenzied_regen`, `innervate`, `enrage` (Utility),
    `tigers_fury` (absent on Forever; Class Tools / aura).
  - SHAMAN: `elemental_mastery` (Utility); `searing`, `windfury_totem`,
    `strength_of_earth`, `mana_spring_totem` (Class Tools totem clocks);
    `watershield`, `lightningshield` (stance icon / Class Tools).
- `FG.SPELLS_BY_CLASS` and `get_guide_slots` are untouched: the guide frame still
  prompts these abilities, but they are never Main HUD slots.
- Fixed the Shaman core default that had `windfury_totem = true` on the Main HUD
  (a totem maintenance buff duplicated by the left totem clock + guide).

### Right Utility HUD (`utility_hud.lua`)
- Right-side grid (`x = +205, y = -96`) for class cooldowns (defensives,
  interrupts, movement, burst CDs), racial slots (race-gated, family-resolved)
  and consumable item slots (class/family-resolved). Uses the native duration
  object path on Forever (no secret reads).
- Added `reckless_swings` (1329555) to WARRIOR so every long class cooldown
  removed from the Main HUD has a Utility owner. Existing owners verified:
  `rapid_fire`, `shield_wall`, `last_stand`, `divine_favor`, `vanish`,
  `barkskin`, `frenzied_regen`, `innervate`, `enrage`, `elemental_mastery`.
- Per-ability switches are `utility_hud_show_<key>` (nil = ON, `== false` hides).

### Left Class Tools HUD (`class_tools_hud.lua`)
- Left-side row (`x = -205, y = -96`): Shaman totems + shield; Hunter traps;
  Warrior shouts/sunder/EA/Commanding/Oath; Paladin seals/RF/Retribution
  Aura/blessings/Oath; Druid FF/Roar/TF/Omen/Mark/Thorns; Rogue SnD/Expose/Feint/
  Distract. Gates on `class_tools_hud_show_<key>` (nil = ON). Paladin seal
  countdowns (SoR/SoC/SoF) deliberately stay ON on Forever — see §1/§3.
- **Forever aura-row dedupe defaults added** (`not FOREVER_DEDUPED_BARS_OFF` -
  false on Forever, explicit true on classic so classic behaviour is unchanged):
  DRUID `faerie_fire`, `demo_roar`, `tigers_fury`, `omen_of_clarity`; PALADIN
  `rf` only (seal countdowns kept — see below); ROGUE `snd`, `expose`; SHAMAN
  `lightning_shield`; WARRIOR `battle_shout`, `demo_shout`, `thunder_clap`.
  Paladin seals stay ON because the stance icon is identity-only and the
  standalone seal icons track SoC + Seal of Blood on non-Era (Forever mapping
  unverified), leaving Class Tools the only readable SoR/SoF duration face.
  Kept on because they are
  unique/richer faces: Warrior `sunder` (stack count; aura row is HARMFUL|PLAYER
  and cannot show rogue EA), `expose_armor` (any-source), `commanding_shout`,
  `oath_of_light`; Paladin retribution aura/blessings/oath; Druid mark/thorns;
  Hunter traps; Shaman totem clocks.

### Aura rows (`aura_icons.lua`, WoW Forever only)
- Three native `AuraContainer` rows: HELPFUL short buffs/procs (cap 181 s),
  HELPFUL long buffs (cap 7200 s: flasks/elixirs + class long buffs), HARMFUL|
  PLAYER target debuffs. The client matches `includeSpellIDs` and paints icons,
  duration text/bar, stacks; the module reads ZERO aura data (secret-safe) and
  never measures containers (fixed-band geometry).
- Class-read proc IDs were audited, then deliberately **NOT added** to the
  Forever-only rows: the class modules also scan Wrath/SoD ids (Blood Surge
  46916/413399, Sudden Death 52437/440495, Taste for Blood 60503, Rampage
  29838, Art of War 59578, Tiger's Fury/Savage Roar 50213/417045/52610/407988,
  Improved Steady Shot 53220, Lock and Load 56344/415413). The authoritative
  Forever DB2 census (`bench/forever_census_2026-12-14.md`) does not list them
  as Forever auras; adding them would be guesswork, so the Forever rows are
  unchanged. This is the verification boundary: the MCP has no spell/aura
  database, and nothing was added on a class-reader id alone.
- Hunter idle reserve fixed: `A.hunter_idle_reserve(db)` = `24 + cast height`
  (39 default; 30 at AceConfig min 6; 64 at AceConfig max 40; clamped to the
  same 6..40 range `hunter_ui.lua` now clamps to, replacing the fixed 37 which
  assumed a 6 px strip and a 15 px cast bar). Cast-visible and idle anchors now
  match exactly.
- The synthetic Summon Hawk badge (talent-guarded via `is_spell_known_state`,
  fed by CTH's 18 s hawk recorder) and 16-icon cap remain as shipped; cap
  eviction priority is an open item (§6).

### Other faces traced
- Alert group (`alert_group.lua`): center-screen MEDIUM strata, transient +
  2 persistent rows; producers from `ST[ST.active_class].get_alert_state`.
- Stance/aspect icon (`stance_icon.lua`): one left-side icon (hunter excluded -
  its own renderer).
- Generic cast bar (`cast_bar.lua`): Shaman/Druid ON, Paladin opt-in, others
  inert; secret face now mirrors the numeric fill rectangle instead of covering
  the spell icon.
- Power bar (`power_bar.lua`): primary resource under the bottom-most melee row;
  StatusBar sink for restricted Forever values.
- Swing bars (`bars.lua`): lazy hands, GCD underlay, combo widgets with live
  power-bar re-anchor.

## 2. WoW MCP verification (actual tool returns)

Tools used in session (hated-wow-mcp `tools.wow.*` via Code Mode):
- `wow_icon_search` / `wow_file_search`:
  - Class icons verified for all six classes as real listfile entries:
    `classicon_hunter` 626000, `classicon_paladin` 626003, `classicon_warrior`
    626008, `classicon_rogue` 626005, `classicon_shaman` 626006,
    `classicon_druid` 625999 (paths `Interface\Icons\classicon_*`).
  - Trinket fallback FileDataIDs verified: 133448
    (`interface/icons/inv_jewelry_talisman_15`), 133450
    (`interface/icons/inv_jewelry_talisman_17`).
  - `Interface\Buttons\WHITE8X8` verified as listfile file 130871.
  - Existing hardcoded fallback icons verified: `Ability_Hunter_Pet_Owl`
    (132192), `Spell_Nature_Bloodlust` (136012), `INV_Misc_Bone_06` (133723).
  - All new dashboard fallback textures verified by icon search:
    `ability_hunter_steadyshot` 132213, `ability_hunter_improvedsteadyshot`
    236182, `ability_hunter_lockandload` 236185, `spell_shaman_maelstromweapon`
    237584, `spell_nature_windfury` 136114, `ability_shaman_stormstrike` 132314,
    `spell_nature_chainlightning` 136015, `ability_paladin_artofwar` 236246,
    `ability_warrior_rampage` 132352, `ability_warrior_commandingshout` 132339,
    `ability_druid_mangle` 132133, `ability_druid_travelform` 132144,
    `ability_druid_flightform` 132128, `ability_druid_treeoflife` 132145,
    `ability_druid_catform` 132115, `ability_racial_bearform` 132276,
    `spell_hunter_aspectofthehawk` 612362, `spell_nature_rockbiter` 136086,
    `inv_ammo_arrow_02` 132382, `spell_holy_crusaderstrike` 135891.
  - `wow_item_search` is unavailable on this host (`No World of Warcraft install
    found. Set WOW_INSTALL_PATH`), so item IDs were cross-checked with the
    existing DB2 citations in-tree instead.
- `wow_lua_lint` (flavors `forever` + `vanilla`) on every touched production
  file: 0 errors; only the known false positives (CLEU payload read via
  `CombatLogGetCurrentEventInfo`, gated event registrations) and info notes.
- `wow_toc_validate`: all-flavor single TOC accepted; only the repo's established
  backslash-path warning and the known Mists 50500-vs-50504 info note.
- `wow_api_stats` / `wow_data_status`: Forever API index + atlas present; icon
  index 37,617 icons; game-data CSVs not indexed for spell queries (MCP has no
  spell/aura database). Spell IDs were therefore cross-checked as follows:
  - Every dashboard toggle spell ID was checked against the local 1.15.9 Era
    `Spell.csv`; the few IDs absent there all have an MCP-verified fallback
    texture (Steady 34120, ISS 53220, LnL 56344, Art of War 59578, Bloodlust
    2825, Mangle 33878, Tree 33891, Flight 33943, Rampage 30033, Commanding 469,
    Holy Strike 679).
  - Forever-custom IDs are DB2 data (MCP-silent); the newly added aura IDs and
    utility IDs come from the class modules' own read-lists / existing in-tree
    DB2 provenance, not from a new guess.
- `wowlua_ls check .`: clean except the vendored LibGraph arithmetic warning
  (pre-existing, library skipped by linter policy).

## 3. Changes landed in the working tree (this session)

- **Rotation-only Main HUD**: `forever_guide.MAIN_HUD_EXCLUDE` +
  `get_hud_slots` filtering + `FG.is_main_hud_key`; all six Forever templates and
  `hud_forever_show_*` defaults updated (excluded keys removed); WARRIOR Utility
  gains `reckless_swings`; tests updated and pinned.
- **Forever Class Tools dedupe defaults** in `config_presets.lua` (Druid
  faerie_fire/demo_roar/tigers_fury/omen_of_clarity; Paladin **rf only** — seal
  countdowns stay ON because the stance icon is identity-only and the seal
  icons track SoC+SoB on non-Era, leaving Class Tools the only readable
  SoR/SoF face; Rogue snd/expose; Shaman lightning_shield; Warrior
  battle/demo/thunder); pins verify both the Forever false defaults and the
  `not FOREVER_DEDUPED_BARS_OFF` source gate so Classic keeps its defaults.
- **Death Mark de-duplicated**: removed from Utility (it is a Forever rotation
  finisher at CP>=4 per `docs/apls_forever_2026-12-10/rogue/dps/default.apl.json`,
  and `forever_guide` emits it as a finisher); the Main HUD cooldown face owns
  it and the aura debuff row owns its duration.
- **Aura anchor**: hunter idle reserve formula fixed + tests for 6/15/28/40/999
  heights (6..40 clamp matched to `hunter_ui.lua`). The class-read Wrath/SoD proc
  ids were audited and left out of the Forever rows (Forever DB2 census is the
  authority; see §1).
- **Dashboard icons**:
  - Verified class icons on dashboard header, Overview status card, and Class &
    Guide header (all six classes mapped; hidden for unknown classes).
  - `dashboard_slot_icon` falls back through `slot.ids`, then `spell_name`, then
    a verified `fallback_texture` (fixes e.g. Class Tools Faerie Fire whose
    primary 16857 is absent on Forever while 770/9907 resolve).
  - Class-page ability toggles render as icon cards (`CLASS_TOGGLE_ICONS` for
    all six classes; non-ability switches stay plain cards).
- **Bars**: live combo re-anchor when `power_bar_enabled` toggles after creation
  (`combo_points_layout` + `set_anchor` in `bars.lua`, rogue/druid); design
  reset restores the current natural anchor; rogue combo height 12 for 12 px
  bar-style text.
- **Visual polish**: Main HUD text shadow offset 0,0 -> 1,-1; Utility/Class
  Tools icon text shadow + Utility count restyle parity; aura hawk badge text
  OUTLINE + white + 1 px shadow; hunter lazy badges default 10 px text;
  paladin seal/JotC timer shadow 2,-2 -> 1,-1; druid Omen halo cyan (distinct
  from yellow tick fill); swing bar text shadows; generic cast bar secret face
  mirrored to the fill (icon slot stays clear).
- **Tests**: updated/added pins in `forever_hud_templates_state`,
  `forever_hud_gate_state`, `forever_guide_state`, `aura_icons_state`,
  `dashboard_state`, `combo_points_state`, `hud_state`, `utility_hud_state`,
  `class_tools_hud_state`, `hunter_state`, `cast_bar_state`, `paladin_state`,
  `druid_state`, `bars_state`. Mutation proofs on `/tmp/opencode/mut_proof`
  copy: **18/18 killed** (each new pin failed on its isolated mutation and
  passed untouched).

## 4. Verified open issues / code smells (not fixed this session)

Ordered by severity; every item is a real trace, not a guess.

1. **Dashboard Forever Main cards are spec-blind** (`dashboard.lua` calls
   `get_hud_slots(active_cls)` without spec; `hud.lua` freezes a spec row at
   creation). Off-spec cards look active but do nothing until a spec change +
   reload. Fix: annotate/dim cards outside `FG.HUD_SPEC_ACTIONS[class][spec]`
   using `st.hud.created_spec` (union remains reachable; documented intent).
2. **No per-ability aura toggles / cards** (row master toggles only). Same-state
   duplicate design in §6.
3. **Alert producers lack per-producer gates/cards** (only master + sound + one
   hunter pet-low sub-gate). `proc_alert_hide_<key>` in alert_group
   normalization is the one-site seam.
4. **Duplicate faces still open for a decision**: Hunter Rapid Fire duration
   (aura buff row vs `hunter_rapid_fire_bar_enabled`); Summon Hawk (Utility CD
   slot vs synthetic badge, same CTH source); Rogue Death Mark appears on Main
   HUD AND Utility (class cooldown vs CP finisher - needs in-client cooldown
   probe); Shaman shield charges (stance icon + class rect row; CTH shield face
   now default-off Forever).
5. **Aura 16-icon cap eviction** is expiration-sorted; long debuffs (e.g.
   Hunter's Mark 120 s) can be evicted by shorter buffs. Needs a priority-sort
   exception (owner-pinned important IDs).
6. **Aura row per-class geometry collisions** still unverified in-client:
   warrior Slam/Shield Block trackers vs debuff row band (audit W-1); paladin
   twist success text vs debuff row (P-2); rogue SS/swap captions (opt-in);
   hunter cast height reserve now fixed.
7. **Shaman right-edge badge column** exact LUST/SYNC anchor collision + 10 px
   steps for 9 pt text; `show_shaman_flame_shock_bar` dedupe already Forever-off.
8. **Rogue pool band precedence**: shipped `rogue_pool_band_pre/post = 65/85`
   overrides Forever guide band 65/75 in the paint path; either ship nil bands
   for Forever or document as deliberate override.
9. **Hunter ammo zero**: empty equipped slot reads as no-ammo and hides the
   badge; needs compat tri-state slot probe (definite-empty vs secret inset).
10. **Main HUD glow** only arms in `pips` style (`bars.lua:2524` requires
    readable mode; segments/bar never arm glow); unknown segments face looks
    identical to empty (grey at value 0).
11. **Dashboard fixed 880x610** with no scale-to-fit; AceConfig FULLSCREEN_DIALOG
    still paints over DIALOG practice windows when opened from options; hunter/
    warrior report windows remain HIGH (should be DIALOG + raise).
12. **Class activation vs player_class mismatch** (`active_class` activated
    module vs `player_class` used by dashboard/options/class hooks) - only
    exposed when the class picker is non-Auto; verify or label dev-only.
13. **Textures/borders options gaps**: dashboard Appearance Bar Texture cycle
    uses hardcoded 4-entry list instead of `lsm_choices("statusbar")`; no LSM
    fill picker for cast/power bars; aura border px fixed (no setting); trim
    (0.07) toggles only Main HUD (`hud_zoom`).
14. **Practice**: `lead_ms` is aggregated only (no bounded per-attempt ring for
    a timing-error graph); hunter shot log exists for a latency scatter;
    drill panels have no Timeline button; strip is cadence preview vs graded
    schedule; keybinds are click-to-assign.
15. **Other class-specific gaps**: Shaman MH imbue expiry countdown missing
    (compat has `timeLeftMs`; alert only on definite-absent); Paladin has no
    alert producer at all (RF absence is a safe definite-absent candidate; no
    seal alert because twist drops seals intentionally); Warrior tracker bars
    overlap; TBC/Wrath shared-ladder drift (single-source exports pending).

## 5. Bars state assessment ("optimal state")

- Locked-in invariants verified: lazy hands + idempotent `ensure_bar`; main/off
  width parity; power bar under bottom-most enabled melee row on never-hidden
  anchor; hunter melee stack under ranged; ranged above melee for all hands;
  GCD underlay/gap filtering; Forever StatusBar sinks; secret-safe geometry.
- Fixed this session: combo row now follows power-bar toggle live (both Rogue
  and Druid), rogue combo height for bar-style text, cast-bar secret face
  inset, swing-bar text shadow parity, hunter cast/aura stack reserve formula.
- Still recommended (see §4): main-HUD glow arming in segments/bar; segment
  unknown face; pips track background; warrior tracker reserve; shaman badge
  column; hunter aspect-icon vertical alignment/RF label edge; druid stance vs
  tick column after in-client screenshot.

## 6. Accumulated insights - what is missing per class / feature ideas + how to build

### A. Per-ability aura toggles + icon cards (highest UX value)
Design (build-ready outline):
1. Add `A.ABLE_META` in `aura_icons.lua`: per class/row base abilities with
   `{ key, title, icon }` and the rank ids that map to them (reuse the same
   ladders that are currently bare arrays; add name metadata once, also fixes
   ladder drift). Buckets: Buffs / Long Buffs / Debuffs.
2. Keys: `aura_icons_hide_<row>_<base_key>` (nil = shown, `== false` hides;
   same nil-safe contract as Utility/Class Tools slots). Filter ids in
   `build_buff_list`, `build_debuff_list`, `build_longbuff_list`.
3. Changing a toggle requires container rebuild: generalize
   `rebuild_lists_for_race` (drop containers + `AddAuraGroup`, no
   `RemoveAuraGroup` API exists), OOC-guarded; refresh native auras after.
4. Dashboard HUD & Auras page: three collapsed icon-card buckets with search,
   family-gated by `aura_icons.available`; use `create_ability_toggle_card`
   with icon resolver (`base.icon` spell id + MCP-verified fallback), and
   rebuild on toggle.
5. Tests: list filtering, rebuild receipt, classic inert (module gate), card
   round-trip.

### B. Alert producer cards + per-key gates
1. `alert_group.lua` producer normalization: read
   `proc_alert_hide_<entry.key>` (nil-safe) once — every class producer
   inherits it; contract unchanged.
2. Dashboard class page: icon cards per producer using producer `spell_id`
   (Counterattack 19306, Overpower 7384, Imbue 6694, Poison 8679, Riposte
   14251, MEND 136, SUMMON/REVIVE pet etc.).
3. Add icons to proc-alert sound/producer toggles (currently plain cards).

### C. Per-class top-end checklist
- **Warrior**: aura row Band-Aid for Slam/Shield Block trackers (add class-aware
  reserve to `A.anchor` when warrior bars shown; option-state read, no frame
  measurement); Overpower flash vs alert double-announce (default flash off or
  gate on alert group); shield block icon 4 px -> bar height or drop icon;
  class-read Wrath/SoD proc ids audited but not in the Forever row; confirm
  `sunder` CT stack face vs aura applications count in-client.
- **Paladin**: move twist success text above debuff band on Forever; convert
  seal scan in `classes/paladin.lua:620` to `api.UnitAuraRaw` with continuation
  (matching stance_icon) so restricted rows never darken seal icons; add RF
  absent alert producer (definite-absent, readable); seals remain stance + seal
  icons (CT duplicates off Forever).
- **Shaman**: fix right-edge badge column (12 px steps, unstack LUST/SYNC);
  add MH imbue expiry countdown from compat `timeLeftMs` (opt-in badge or alert
  row suffix); verify Maelstrom count paints natively (probe) else guide
  caption count; totems stay on CTH; Main HUD rotation-only now pure.
- **Druid**: form/stance vs combo/power stack rhythm pass; Omen halo now cyan;
  tick fill verified high-contrast (keep yellow); verify stance icon vs tick
  column offset in-client; TF absent on Forever, removed from Main.
- **Rogue**: poison cue default decision (recommend Forever ON + single
  alert-group persistent face for missing/expiry <=60 s; keep vf expiry suffix
  only); add CT Expose 26996 ladder; pool global guide band; energy tick red;
  Death Mark face ownership decision; combo live re-point fixed.
- **Hunter**: RF duration owner decision (aura row vs RF bar; Utility owns CD,
  Main removed); ammo tri-state probe; trap badge vs CTH placed trap two-clock
  (default off/one owner); aspect icon vertical alignment + RF label edge;
  Summon Hawk faces keep (CD vs count badge) but mark intentional in dashboard;
  lazy badges now fit 10 px.

### D. Systems / surfaces
- Dashboard: annotate off-spec Main cards; responsive scale-to-fit on show
  (clamp >= 0.5, persist nothing); raise-on-show parity; close AceConfig
  option-window after "Open Practice" action (or document "close options");
  promote hunter/warrior reports to DIALOG + raise.
- Appearance/options: swap hardcoded bar texture list for `lsm_choices`;
  add cast/power LSM fill pickers with WHITE8X8 fallback; aura border width px
  (0 = off); Utility/Class Tools/aura trim toggles mirroring `hud_zoom`.
- Presets: add optional master keys to Forever templates (utility/class-tools/
  aura/guide) for a "Simple" casual layer while keeping fresh defaults intact;
  keep classic templates untouched.
- Practice: bounded `lead_ms` ring in `practice.lua` (last ~300 attempts) +
  timing-error graph; hunter shot latency scatter data already exists
  (`hunter_shot_log`); LibGraph is vendored-unloaded - load only with one of
  those two consumers (TOC line after LibStub, hold data plain numbers only),
  otherwise delete by 2.4; drill panel Timeline button; show graded press
  schedule or clearly label cadence preview; surface binding instructions.
- Shared id ladders: export class ladders (e.g. `ST.WARRIOR.BATTLE_SHOUT_IDS`)
  and read lazily from `aura_icons.lua`/`class_tools_hud.lua`/`utility_hud.lua`
  (the `A.RACIAL` Troll pattern), killing hand-copy drift.

### E. In-client probes owed (Forever first)
1. Main HUD rotation-only: verify Rapid Fire absent from Main and present in
   Utility; verify no class cooldown appears in Main; guide still prompts.
2. Aura rows: buff/long/debuff paint + duration text/bar at 18 px clearance;
   Rampage/Blood Surge/AoW/ISS/LnL ids actually paint where the client has them;
   Hunter idle->cast anchor no jump at heights 15/28; 16-cap eviction with
   Hunter's Mark up.
3. Dashboard: class icons render (all six), ability toggle icons resolve on
   Forever (incl. Faerie Fire rank fallback), Rapid Fire toggle present in
   Utility/Class tools card? (now only Utility + class bar), tooltip/info.
4. Bars: combo toggle power bar live re-point; rogue bar text 12 px; paladin
   twist text clearance; warrior tracker vs debuff row; shaman badge column.
5. Secret/restriction: HUD/utility/aura duration faces under combat secrecy;
   cast bar secret face no icon cover; power bar text over bright fills.
6. Remainder of 2.2.7-2.2.9 sea-trial items from bench/plan_v230 §10.

## 7. Suggested next-wave order (smallest risk first)

1. Preferences/decisions (operator): RF duration owner, Death Mark owner,
   poison cue default, aura dedupe aggressiveness, LibGraph keep/remove.
2. Per-ability aura hide keys + dashboard buckets (§6A) — highest player value;
   requires metadata annotation first (also fixes ladder drift).
3. Alert per-producer gates + cards (§6B).
4. Class-specific visual gaps (warrior reserve, paladin twist text/raw scan,
   shaman badges/imbue expiry, hunter ammo/trap face) with offline pins.
5. Dashboard off-spec annotation + responsive scale + strata/options polish;
   appearance/cast/power/aura border/texture options.
6. Practice timing graph + LibGraph decision (or removal), timeline coverage.
7. Final in-client sea trial, then release notes/what's new.

*Method note: every change above was exercised offline (67-step gate) and by
targeted mutation proofs; no in-client claim is made here.*
