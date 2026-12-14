# SwedgeTimer v2.2.8 — cast-bar-for-other-classes feasibility (2026-12-13)

READ-ONLY lane (`castbar-classes-study`, desks/journal.md:2710). No product
edits. Operator order: "check if any of the other classes could use a cast bar
similar to hunters". Baseline read first: `bench/audit228_castcost_2026-12-13.md`
(cast trigger + P-cast probe reused, §3 below), `bench/audit228_synthesis_2026-12-13.md`
(freeze-when-hidden §4, journal tail `desks/journal.md:2450-2746`).

**Headline verdict: build ONE generic cast-bar widget (power-bar pattern), not
per-class copies. NEEDS-IT: shaman, druid-balance. ALREADY COVERED: hunter
(reference), warrior (Slam-only bar exists today). NICE-TO-HAVE: paladin.
NO-CASTS: rogue.** Details §2/§5.

DB2 evidence this lane: wago wowf **1.60.1.71346** shell-curl
`https://wago.tools/db2/{SpellCastTimes,SpellMisc,SpellName,SpellEffect,SpellDuration}/csv?build=1.60.1.71346`
(join: `SpellMisc.SpellID → CastingTimeIndex` → `SpellCastTimes.Base` ms;
`DurationIndex → SpellDuration.Duration` ms). `SpellCastTimes` on 1.60.1.71091
fetched concordant (73 lines both). Branch truth: `origin/forever` HEAD
`e52e9b10a`, `classic_era` `8165d4c` via `git show`.

## 1. HUNTER REFERENCE — exact anatomy

### 1.1 Frames + construction

- `hunter_ui.lua:574-634` `create_cast_bar(parent, ranged_frame, texture, font_path, db_hand)`:
  one `Frame` above the ranged bar (`BOTTOMLEFT/TOPLEFT +2px`, :579-580;
  UIParent-centre fallback 200px, :582-587), children: `bg` black-0.8 texture
  (:592-594), `bar` ARTWORK fill texture anchored left (:598-603, configured
  texture, never repainted by window colours), `tint` no-clip overlay sublevel 1
  (:606-608), `latency` right-anchored end-slice sublevel 2 (:611-615),
  `text` centred FontString, font applied before first `SetText` (:617-630,
  `st.utils.apply_font`).
- Lazy secret face: `ensure_secret_cast_bar` (:639-662) creates a real
  `StatusBar` (`SetMinMaxValues(0,1)`) **only on demand** so the build-time
  widget census pin is untouched (:636-638).
- Build entry `ui.build` (:798-895; `ui.cast_frame` assigned :824) called from
  `ui.init` (:897-921), itself called from `ST.HUNTER.post_init`; a build landing
  in combat lockdown or without a ready ranged bar defers and retries per tick
  (:903-908). Header contract: `hunter_ui.lua:21-35`.

### 1.2 Driver (the part a second class must copy or share)

- Pre-HU-37 the set ticked only from the ranged bar's `OnUpdate`, so a cast with
  the bar activity-hidden painted nothing. Now the tick **claims the hand's
  never-hidden `anchor_frame`** as host (`claim_tick_host` :388-402; design note
  :310-333): exactly one source per frame — ranged-bar tick wins while live
  (`ranged_tick_is_live` :339-351), anchor tick (`ui.poll` :426-451, guarded,
  quarantines after 25 throws) covers every other frame (`tick_once` :406-420).
- Dispatch: class hook `ST.HUNTER.on_bar_update` → `hunter_ui.on_bar_update`
  (:2738-2757; ranged hand → `ui.update` :2754-2755) and the anchor hook
  (:397-399). `ui.update` (:2669-2727) runs each sub-feature through its own
  `st.guard.run` site; cast bar at :2711.
- Show conditions, in order: built (`ui.ready` + `ranged_bar_ready` :2674;
  definition :230-232 — ranged hand exists **and enabled**), config half
  (`ranged_ui_allowed` :2691; :260-281 — class/spec/hand flags + hand show rule,
  activity gate deliberately excluded), then per-tick mode (§1.3). A hunter
  quiver-less / ranged-disabled / Retail build is a silent no-op for the whole
  set (`hunter_ui.lua:33-35`).

### 1.3 Data source + faces + text/colour

- Numeric face (primary): `read_live_cast` (:945-966) reads
  `api.UnitCastingSpell("player")` (compat fold cast-then-channel,
  §3), **excludes Auto Shot by id 75 or localized name** (:957-961) and drops
  casts without usable numeric bounds (:962-964). Progress is texture-width
  arithmetic on plain bounds with a re-anchored cast clock (:1181-1235);
  label `"%s %.1f"` name+remaining, one `SetText` per tenth per spell
  (`update_cast_text` :1076-1094). Latency end-slice (:1270-1279) and green/red
  no-clip tint (:1237-1268, hunter-only quantities: time-to-next-shot, grace
  `classes/hunter.lua:1703-1729`, Forever non-clip Aimed/Sniper
  `classes/hunter.lua:1660-1701`) ride the numeric face.
- Window face (hunter-only): with no live cast, the last `cast_window` (0.5 s) of
  the ranged cycle paints as an 8 px strip labelled "Auto Shot"
  (`get_hidden_window` :993-1031; mode kernel `hunter_window.cast_bar_display`
  `hunter_window.lua:179-190`: cast > window > hidden; face geometry
  `apply_cast_face` `hunter_ui.lua:1037-1053`).
- Secret face (Forever fallback, :1118-1159): when the numeric read is nil,
  `read_secret_cast` (:968-986) takes `api.UnitCastingDuration`'s opaque object
  into the lazy StatusBar via `pcall(SetTimerDuration)` (:1137), name-only text
  from the raw payload behind `canaccessallvalues` (:980-984, :1139-1143).
  Tint/latency/tenths are **absent** on this face by construction.
- Options: `hunter_cast_bar_enabled` default **true**, gate is `== false` hides
  (`ui.update_cast_bar` :1098), height default 15, colour default white
  `{1,1,1,1}` (`CAST_BAR_FALLBACK_COLOR` :96; operator swap
  `desks/journal.md:2517-2531`) — `config_presets.lua:749-756`; widgets
  `option_tables.lua:5739-5785` (toggle/range 6-40/colour-with-alpha). Colour is
  applied to the fill texture only on change (:1111-1115).

### 1.4 Known limits (all load-bearing for a generic copy)

1. Ranged-hand gate: no ranged bar ⇒ no cast bar at all, even during a
   non-ranged cast. A generic widget must not inherit this.
2. Bounds gate: a live cast whose start/end are non-numeric (secret-degraded
   compat payload, older classic) drops the numeric face (:962-964) and only
   the Forever duration-object face can save it.
3. Auto Shot exclusion is hunter-semantic; a generic bar has no window face.
4. `ui.update` is entangled with range helper / rapid-fire / badges / melee
   stack (`hunter_ui.lua:2711-2726`); the cast bar cannot be lifted out without
   cutting it from that set.
5. Per-frame tick cost is one `UnitCastingSpell` read per frame plus the
   hidden-window recompute (`hunter_ui.lua:988-992`) — acceptable for hunter,
   the generic design (§4) throttles instead.

### 1.5 What reuse actually takes

Copy-extract, not import: `create_cast_bar`'s frame anatomy + the two read
functions + `update_cast_text` are self-contained except `api.*`,
`st.utils.apply_font`, and the tick host. The mode kernel, window face, tint
and latency slice are hunter-only and stay. A second class needs: (a) a
never-hidden tick host (anchor frame or own driver, §4), (b) the numeric +
secret read pair, (c) anchor/width from **its** primary bar, (d) its own
toggle/height/colour keys. That is a generic module with a hunter-shaped hole,
not six copies (§4 recommends accordingly).

## 2. PER-CLASS CAST INVENTORY (Forever APL + DB2)

Method: every `cast …` row in `docs/apls_forever_2026-12-10/<class>/` APL files
(siml `cast` rows; warrior/rogue JSON `castSpell` spellIds — full census via
script) joined to DB2 cast times, cross-checked against the in-tree
`FG.SPELLS` ladders (`forever_guide.lua`, severity = whole ladder, not just
primary id). `Base` quoted in ms. `Base=0` = instant (CastingTimeIndex 1).
CastingTimeIndex **18** carries the sentinel `Base=-1000000` in
`SpellCastTimes` (both builds) — **not** a positive cast; semantics UNVERIFIED
(§7 P4). Channel-shaped rows (`Base=0` + long `SpellDuration` + self periodic
aura in `SpellEffect`) are flagged CH, not counted as timed casts; their proof
is a `UnitChannelInfo` probe (§7 P3).

Coverage summary (timed casts in the Dec APL rotation, DB2-proven):

| Class | Timed casts in Forever APL | Also in kit (out of APL) |
|---|---|---|
| Warrior | **Slam 1500** (arms APL only) | — (everything else Base 0) |
| Rogue | **none** | — |
| Shaman | **Lightning Bolt 1500-3000**, **Chain Lightning 2500** | heals (HW 3000/LHW 1500/CH 2500, not in DPS APLs) |
| Druid | **Wrath 1500-2000**, **Starfire 3500**; Hurricane CH | Healing Touch 1500-3500, Regrowth 2000, Entangling Roots 1500 (none in Dec APLs) |
| Paladin | **Hammer of Wrath 1000** (ret execute rows) | Flash of Light 1500 / Holy Light 2500 (holy spec has **no APL file** in corpus) |
| Hunter | **Aimed Shot 2000, Sniper Shot 4000**; Volley CH | Steady Shot variant 437123 Base 1500 exists in DB2 (no Forever APL row) |

### 2.1 Warrior — Slam only, and it already has a cast bar

- DB2 ladder sweep: **every** warrior spell Base 0 except Slam
  (`1240193,1464,8820,11604,11605` all CastingTimeIndex 16 → Base 1500).
  Warrior APL census (39 distinct `castSpell` ids across arms/fury/fury_2h/prot
  JSONs): the **only** non-zero Base is `11605 Slam` (arms.apl.json); all other
  38 ids Base 0. Guide arm: `forever_guide.lua:1041-1042` (`out.action="slam"`),
  HUD spec lists include `"slam"` (:434 arms).
- **Existing surface (decisive):** `vf.warrior_slam` — a dedicated Slam cast bar
  already ships: textures/label created `classes/warrior.lua:2934-2961`
  (height 4 px, `WARRIOR_SLAM_HEIGHT` :1959), tracked from
  `UNIT_SPELLCAST_START/DELAYED` via `on_spellcast_event` (:2795-2826) with
  live-window read `get_live_player_cast` (:2615-2631) and a **1.5 s fallback
  duration** (:2603, :2636-2646 — paints even when the live window is
  unreadable, at the cost of ignoring Improved Slam/talent variance, comment
  :2633-2635), painted `update_warrior_slam` (:3189-3249; `"SLAM %.1fs"` label
  :3242; swing-clash safety colours :3211-3237). Toggle
  `show_warrior_slam_cast_bar = true` shipped default
  (`config_presets.lua:1933`; gate `== false` :3193).
  Limitation vs hunter: parented to the mainhand visuals frame (`vf`, :2937),
  so it inherits freeze-when-hidden (synthesis §4,
  `bench/audit228_synthesis_2026-12-13.md:136-140`; bars tick from their own
  OnUpdate) and numeric-only bounds (`canaccessvalue` guards :2617-2631).
- Classic secondary: Slam is the classic cast too — Era/TBC swing-pause arming
  proves the classic path live (`classes/warrior.lua:2698-2701,2715-2721`).

### 2.2 Rogue — proven no casts

- DB2 ladder sweep: all 14 `FG.SPELLS` rogue entries Base 0 (Sinister 1752 …,
  Venom 1310703, Death Mark 1325758, Garrote 11290, Shank 1329549, Vanish 1857 —
  every ladder id). Rogue APL census (`rogue/dps/default.apl.json`, 23 distinct
  `castSpell` ids incl. prepull 13877/14183): **all Base 0**. There is no
  `ST.ROGUE.on_spellcast_event` (grep-verified this lane; hooks exist only for
  warrior/shaman/hunter/druid, §3.3).
- Classic secondary: same instant-only kit; a generic widget on rogue could
  only ever paint out-of-rotation casts (e.g. bandages/tradeskills). Inert-safe
  but pointless (§5 NO-CASTS).

### 2.3 Shaman — the strongest NEEDS-IT case

- Elemental APL (`elemental/defaults.siml:102,107-108`): `chain_lightning`
  (multi-target / no Elemental Mastery) then `lightning_bolt` filler —
  **back-to-back timed casts are the rotation**. Enhancement APL
  (`enhancement/defaults.siml:174-190`): `lightning_bolt` rows at MW procs
  between instants.
- DB2: Lightning Bolt ladder `403→1500, 529→2000, 548/915/943/6041/10391/10392/15207/15208→2500,
  408474→3000`; Chain Lightning `421/930/2860/10605→2500`. **Lava Burst is NOT
  in any Forever shaman APL row** (grep over `shaman/` + `forever_guide.lua` =
  0 hits this lane) — the brief's Lava Burst hypothesis does not survive the
  Dec corpus; DB2 Lava Burst ids are mixed (408490/1238299/1326047→2500,
  21158/408491→0) but no APL casts it, so it is out of scope. Heals (not in DPS
  APLs): Healing Wave top ranks →3000 (ctIdx 14), Lesser Healing Wave →1500,
  Chain Heal →2500.
- **What already shows cast progress: the weave spark, and only for
  enhancement.** `classes/shaman.lua:12-20` header (spark = active cast, red
  when clipping); catalog families LB/CL/HW/LHW/CH (`weave.lua:45-51`, rank
  resolved only with `cast_ms > 0`, `classes/shaman.lua:573-610`); tracking
  `begin_weave_cast` (:1044-1084) off the same live-window read (:1014-1037);
  display state `get_weave_spark_display` (:1811-1850) computes a
  **swing-relative** spark fraction (`get_spark_fraction` :1844) plus clip
  verdict — there is no name/progress bar, the spark rides the MH swing axis,
  and at 5 Maelstrom stacks the cast is instant so tracking ends
  (`classes/shaman.lua:1388-1390`). For elemental (turret LB/CL, no swing
  weaving), the spark has nothing meaningful to ride. Verdict §5 NEEDS-IT.

### 2.4 Druid — balance NEEDS-IT, feral no casts

- Balance APL (`balance/defaults.siml:102-116`): `hurricane` (≥5 targets),
  `moonfire`, `starfire` (Eclipse), `wrath` filler — plus prepull
  `read_leyline` (Skyborne only, DB2 1259705→**500**, prepull-only).
  DB2: Starfire ladder all →3500; Wrath ranks `5176→1500, 5177→1700,
  5178-5180/6780/8905/9912→2000`; Hurricane `16914/17401/17402` Base 0 but
  `DurationIndex 1 → 10000 ms` (`SpellDuration`) + self `EffectAura 226`
  period-1000 row (`SpellEffect` 1291351) = channel-shaped footprint (CH).
- Feral cat/bear APLs (`feralcat/adaptive.apl.siml`, `feralbear/adaptive.apl.siml`):
  every `cast` row Base 0 by ladder sweep (Maul queued on-next-swing is instant;
  `shifting_power` 1322605→0; `enrage`, forms, `faerie_fire` rows instant).
  One UNVERIFIED corner: FG candidate ids `784/1070` under FAERIE_FIRE_FERAL
  resolve Base 3000, but the FG entry itself flags the ladder unverified
  (`forever_guide.lua` FAERIE_FIRE_FERAL comment) — not claimed as a rotation
  cast (§7 P4 covers it).
- Out-of-APL kit (in DB2, zero Dec-APL rows): Healing Touch 1500-3500 by rank,
  Regrowth →2000, Entangling Roots (`339` ladder) →1500, Rebirth (`20484`) →2000,
  Tranquility channel-shaped (DurationIndex 1 →10000). A generic widget covers
  these free; the **rotation** need is balance-only.
- Existing surface: druid's cast hook handles only interrupted/failed **Maul**
  queue tint (`classes/druid.lua:677-695`); no cast-progress widget exists.
  Restoration druid has no APL/spec engine in tree (corpus `restoration/` is
  presets/spec only) — heal-cast coverage via the generic widget is incidental,
  not a restoration feature claim.
- Classic secondary: the widget path is family-generic (§3); classic
  balance/heal cast-ness per rank was not DB2-pulled this lane (Forever-first
  brief) — **UNVERIFIED** beyond tree-proven families (§2.6).

### 2.5 Paladin — one 1 s execute cast; Holy Shock is instant

- DB2: Holy Shock ladder (`20473,20929,20930,25903`) **all Base 0 — instant,
  proven**, contra any "Holy Shock cast bar" premise. Ladder sweep: the **only**
  paladin timed cast in FG is Hammer of Wrath (`24275,24274,24239` →1000);
  Exorcism (12-id ladder incl. 879/415068), Consecration, all seals, Judgement,
  Holy Strike, Divine Favor, Holy Shield, Righteous Fury — all Base 0.
  (DB2 also holds a stray Exorcism id 931→3000 outside the FG ladder; not in
  any APL row — not claimed.)
- APL rows: prot (`paladin/protection/default.apl.siml:20-26`) casts
  `consecration`/`holy_shock_25903`/`exorcism` — all instant per DB2; ret
  (`retribution/default.apl.siml:96,140,143`) casts `hammer_of_wrath` +
  `exorcism`/`consecration` filler. So the rotation cast surface is HoW-only,
  execute-window-only.
- Heals: Flash of Light (`19750` ladder →1500), Holy Light (→2500/3000 by rank)
  exist in DB2 but `paladin/holy/` ships **no APL file** (gear/presets/spec
  only) and no in-tree holy evaluator emits them — heal coverage is therefore
  out-of-rotation/Incidental. Paladin has **no** `on_spellcast_event` hook
  (grep-verified); twist state is CLEU-driven (`classes/paladin.lua`, AGENTS).
- Classic secondary: classic next-action filler includes exorcism/consecration
  candidates (`nextaction.lua:771-774`); their classic cast-ness varies by
  family/version and was not DB2-pulled — the widget keys off client cast
  events, never a table, so it is safe either way (§3).
- Verdict §5: NICE-TO-HAVE (HoW progress + free heal coverage if built).

### 2.6 Hunter — current coverage and gaps

- Forever APL casts: `aimed_shot` (default/normal_weave/turret rows),
  `sniper_shot` (`turret.apl.siml:18` even times the pull by
  `spell(sniper_shot).cast_time`), Volley in AoE arms
  (`forever_guide.get_hud_slots` volley <5-target gate,
  `forever_guide.lua:1444-1446`). DB2: Aimed ladder →2000, Sniper
  `1310687/1310786` →4000; Volley `1510/14294/14295` Base 0 +
  `DurationIndex 32 → 6000 ms` + self periodic-aura row = channel-shaped (CH).
  Sentinel ids (Serpent Sting / Arcane Shot / Summon Hawk ladders, ctIdx 18
  Base −1000000) are correctly **not** shown as casts today — they are GCD
  instants in every APL sequence.
- Coverage today: the §1 bar shows **every** non-Auto-Shot cast/channel with
  numeric bounds (no spell table — `read_live_cast` + compat fold), including
  Aimed/Sniper/Volley/Steady (classic). Gaps, precisely:
  1. Secret-degraded payloads lose tint/latency/tenths (secret face, §1.3).
  2. Ranged hand disabled ⇒ no bar for any cast (§1.2) — acceptable for hunter
     (no ranged weapon = no rotation casts).
  3. Casts are shown only above the ranged bar; a melee-weaving hunter casting
     a trap (instant, Base 0) is unaffected.
- Classic secondary: Steady Shot is the classic cast filler (grace logic
  `classes/hunter.lua:1703-1729`; DB2 wowf holds a 1500 ms Steady variant
  437123 — cited as DB2 existence only, classic times not pulled).

### 2.7 Classic-family summary (per class)

The widget (§4) is one code path: classic `UnitCastingInfo` exists with no
secret regime (§3.2), values plain, same numeric face. Per class, classic
rotation casts proven **in-tree** (not DB2-pulled): warrior Slam
(`classes/warrior.lua:2698-2701`), shaman weave families LB/CL/HW/LHW/CH with
positive-cast gate (`weave.lua:45-51`, `classes/shaman.lua:573-610`), hunter
Steady/Aimed (`classes/hunter.lua:1648-1729`). Classic druid-balance /
paladin-heal / paladin-filler cast-ness: **UNVERIFIED** this lane (no classic
DB2 pull); design does not depend on it (event-keyed, no spell table — the
castcost lane's standing rule, `bench/audit228_castcost_2026-12-13.md:479-482`).
Rogue classic: instant-only, same verdict as Forever.

## 3. DATA PATH + SECRECY

### 3.1 Compat inventory (exists today — reuse unchanged)

- `api.UnitCastingInfo` (`compat.lua:1526-1534`): legacy global passthrough
  wrapped — **any** secret among name/start/end/spellID degrades the whole
  payload to nil (:1521-1534). `api.UnitChannelInfo` same (:1539-1547).
  Arity difference documented in-tree (:1508-1514; castID before
  notInterruptible, spellID 9th vs channel 8th).
- `api.UnitCastingSpell` (:1563-1590): folding reader → name, spell_id,
  start_s, end_s (seconds/GetTime domain); secret stamps → nil bounds via
  `canaccessvalue` (:1577-1588).
- `api.UnitCastingDuration` (:1597-1633): Forever duration-object reader →
  `dur_obj, is_channel, raw_name, raw_spell_id`; raw name/id come from a
  **pcall'd legacy call** (:1609-1613, :1623-1627) and may themselves be
  secret — consumers must `canaccessallvalues`-guard before comparing
  (hunter precedent `hunter_ui.lua:980-984`).
- Event path: `main.lua:1045-1051` registers the full cast lifecycle on every
  family ("no family/validity gate" :1042-1044); handlers dispatch
  `ST:class_on_spellcast_event` (`main.lua:4391-4399`) to
  warrior/shaman/hunter/druid class hooks. Paladin/rogue have no hook (§2).
  The shipped power-bar cost segment already latches player
  `UNIT_SPELLCAST_START/CHANNEL_START` spellIDs independently
  (`power_bar.lua:816-857`, resolved :636-664; design
  `bench/audit228_castcost_2026-12-13.md:454-466`; shipped
  `desks/journal.md:2682`, preset on `config_presets.lua:150`).

### 3.2 Forever secrecy (origin/forever generated docs — refines castcost P-cast)

- `UnitDocumentation.lua:828-848`: `UnitCastingInfo` =
  `SecretWhenUnitSpellCastRestricted = true` (:830), `SecretArguments =
  "AllowedWhenUntainted"`; returns name/texture/**startTimeMs/endTimeMs**/
  castID/**castingSpellID** (9th) with only `isTradeskill`, `castBarID`,
  `delayTimeMs` marked `NeverSecret`. `UnitChannelInfo` same predicate (:870-872;
  spellID 8th). Event payloads (`UNIT_SPELLCAST_START` etc.) carry the same
  predicate (`UnitDocumentation.lua:4616+` START block; castcost §2 table).
- **The predicate's own text settles the player question:**
  `SecretPredicatesDocumentation.lua:115-118` — *"Guarded APIs and events
  produce secret values if the unit being queried for cast information is
  **not the player or their pet**. Individual spells may be flagged as never
  or always secret, which takes priority."* So for `unit="player"` the docs
  expect **readable** values under restriction, with two residuals: (a)
  per-spell always-secret flags (which spells, if any — UNVERIFIED, probe P1),
  (b) the predicate query itself `C_Secrets.ShouldUnitSpellCastBeSecret`
  (`SecretPredicateAPIDocumentation.lua:355`, per castcost §8 P-cast).
  This **upgrades** castcost's "player exempt UNVERIFIED" to docs-proven at
  predicate level; the in-client probe shrinks to per-spell confirmation.
- Duration objects: `UnitCastingDuration` (`UnitDocumentation.lua:811-826`)
  is `SecretReturns = true` + `AllowedWhenUntainted`, **no**
  `SecretWhenUnitSpellCastRestricted`; `UnitChannelDuration` (:854-868) has
  neither `SecretReturns` nor the predicate — an asymmetry worth noting, not
  over-reading. The sink `StatusBar:SetTimerDuration`
  (`SimpleStatusBarAPIDocumentation.lua:334-347`) is
  `SecretArguments = "AllowedWhenUntainted"` — a tainted addon feeding a
  secret object may throw, which is why the hunter face `pcall`s it
  (`hunter_ui.lua:1137`) and why **no design below depends on the
  duration-object path alone**. No Blizzard addon code in the Forever tree
  calls `UnitCastingDuration` (grep this lane: docs only) — the hunter secret
  face (offline-pinned `tests/hunter_state.lua:8200-8240`) is addon-proven
  offline, in-client acceptance still **UNVERIFIED** (probe P2).
- What breaks under restriction, concretely: compat degrades numeric payload
  → nil whole-payload (`compat.lua:1529-1531`), so a widget on the numeric
  path **hides** (fail-closed) rather than throwing — same contract as the
  shipped costseg (`power_bar.lua:637-651`). `string.format`/arithmetic on
  bounds happens only after `type=="number"` + access guards (hunter
  :962, :1191-1203 pattern). SpellID comparisons only behind
  `canaccessallvalues`/`is_secret` (hunter :957, :980).

### 3.3 Classic side

`classic_era:UnitDocumentation.lua`: `UnitCastingDuration` :417,
`UnitCastingInfo` :432 (same 11-return shape incl. castID 7th / castingSpellID
9th), `UnitChannelInfo` :471 — and the file contains **zero** `SecretWhen`
annotations (grep count this lane). Classic values are plain numbers; the
numeric face is the whole story there (`compat.lua:932` doctrine per castcost
§5.5). A generic widget built on `api.UnitCastingSpell` needs **no**
family branch for casts; the Forever branch is only the duration-object
fallback, exactly as hunter does it (`st.family ~= "FOREVER"` gate
`hunter_ui.lua:969-971`).

## 4. SHARED WIDGET DESIGN (recommendation)

**Build one generic module, `cast_bar.lua`, on the power-bar pattern. Do not
copy hunter_ui, and do not extract/refactor hunter_ui in the same change.**

Why generic-over-copies: warrior Slam (§2.1) and shaman weave (§2.3) already
prove per-class cast surfaces fossilize (vf-parented, freeze-when-hidden,
single-spell, swing-relative). Three more copies would triple the secrecy
surface. The hunter bar itself is not a copy candidate (§1.4.4 entanglement).

Shape (sized [M], ~350–450 lines + pins):

- **Mount/driver:** own never-hidden driver frame (stance-id pattern,
  `stance_icon.lua:729-731` — OnUpdate does not run on hidden frames), init
  from `main.lua` post_init beside power bar (`main.lua:1489-1494` seam),
  not per-class post_init hooks. Per-frame cheap read throttled to 0.05 s
  for progress smoothness (power bar's 0.25 s `PAINT_INTERVAL`
  `power_bar.lua:111` is too coarse for a 1.0–1.5 s cast).
- **Anchor:** mount on the primary hand's `anchor_frame` (never hidden,
  power-bar placement doctrine `power_bar.lua:36-49`), relative point above
  the owning swing row; width = bar width (275 default, cf.
  `power_bar.lua:106`), height 15 (hunter precedent). Compositional rule:
  cast bar sits **above** the swing-bar stack; power bar stays **below**
  (§costseg tie-in). Design-Mode drag support rides the anchor-frame
  relative-point trick, no new LibWindow rows v1.
- **Faces:** numeric texture-width face identical in structure to hunter
  (:598-603, :1230-1235) fed by `api.UnitCastingSpell`; secret fallback face
  = lazy StatusBar + `SetTimerDuration` pcall fed by
  `api.UnitCastingDuration` (hunter :639-662, :1118-1159 shape). Text:
  numeric face `name + tenths` (guarded plain only); secret face raw-name
  only, pcall'd `SetText`. Channels fold through the same reader (compat
  :1569) — Volley/Hurricane/Tranquility need no special case beyond probe P3.
- **Exclusions baked in, not tables:** spell 75 Auto Shot excluded by id **or**
  name (hunter :957-961 pattern) so the generic bar can never paint the
  hunter window face; **hunter class skipped at init v1** (its own bar is
  strictly richer); warrior **not** skipped (Slam duplication is the
  operator's call, §5 — recommend default-off there until dedupe ruling).
- **Keys (shared, not per-class copies):** `cast_bar_enabled` /
  `cast_bar_height` / `cast_bar_color` (0-1 floats) in `ST.class_defaults`
  beside power-bar keys (`config_presets.lua:141,150`), following the
  standing nil-safe rule: **ships OFF (`== true` shows)** until probes
  P1/P2 pass, then a presets pass flips per-class defaults (shaman, druid)
  and documents them — the costseg precedent exactly
  (`power_bar.lua:65-67`, flipped on at `config_presets.lua:150` after its
  lane). Options widgets mirror `option_tables.lua:5751-5785` shape.
- **Colour/texture plumbing reuse:** `st.utils.apply_font` (hunter :623;
  bars :939), LSM statusbar texture fetch (hunter `ui.build` :806), 0-1
  colour application on change only (hunter :1111-1115). No `convert_color`
  (0-255 path) — hunter cast colours are 0-1 floats by contract
  (`config_presets.lua:747-748`).

**Costseg tie-in (complementary, no coupling required v1):** the shipped
power-bar cost segment already reacts to the same casts (event latch +
`UnitCastingSpell` backstop, `power_bar.lua:636-664`); the cast bar adds
name+progress above the swing stack while the segment shows the mana slice
inside the power fill. Two independent readers of the same compat fold are
acceptable v1 (costseg polls at 0.25 s; cast bar at 0.05 s). Optional later:
publish a read-only `st.player_cast` latch (plain name/spell_id/start/end or
nil) from the cast-bar driver for castcost phase ii-b reuse — noted, not
required, and never write it from a secret payload.

**What not to reuse:** hunter window face, no-clip tint, latency slice,
cast-zone, melee stack (all hunter-semantic, §1.4); warrior Slam safety
colours (swing-clash semantics stay warrior-local); shaman spark (swing-axis
math stays weave-local). The generic widget is cast-progress only.

**Classic inert-safety:** no family gate needed for the numeric face
(classic `UnitCastingInfo` plain, §3.3); the duration-object fallback is
Forever-only behind `st.family == "FOREVER"` + function-existence checks
(hunter :969-974 pattern), so classic clients never touch a missing global.
TOC: one line (`cast_bar.lua` after `power_bar.lua`, `SwedgeTimer.toc:63`
neighbourhood); no class-module edits beyond the hunter skip.

## 5. VERDICTS per class + ranked build plan

| Class | Verdict | Rotation casts (DB2) | Existing surface |
|---|---|---|---|
| Shaman | **NEEDS-IT** | LB 1500-3000, CL 2500 every GCD (ele); MW LB (enh) | weave spark only, swing-relative, enh-only (§2.3) |
| Druid | **NEEDS-IT (balance)** / NO (feral) | Wrath 1500-2000, Starfire 3500, Hurricane CH | none (Maul-tint hook only) |
| Paladin | **NICE-TO-HAVE** | HoW 1000 execute-only; heals out-of-APL | none |
| Warrior | **ALREADY COVERED** | Slam 1500 (arms) | dedicated Slam bar shipped (§2.1) |
| Hunter | **HAS-IT (reference)** | Aimed 2000, Sniper 4000, Volley CH | the reference bar itself |
| Rogue | **NO-CASTS** | none (23 APL ids + 14 ladders all Base 0) | n/a |

Ranked plan:

- **P1 [M] Generic widget, opt-in.** `cast_bar.lua` per §4 (numeric + secret
  faces, Auto-Shot exclusion, hunter skip), `cast_bar_enabled == true` gate,
  presets keys + options widgets, TOC line, `tests/cast_bar_state.lua` pins
  (§6). Ships inert until probes P1/P2 pass. Shaman + druid are the named
  beneficiaries; paladin rides free.
- **P2 [S] Default-on flips per class** (presets pass, after P1/P2 probes):
  shaman + druid default true; paladin stays opt-in (HoW-only value);
  warrior stays opt-in pending the Slam-dedupe ruling (generic bar vs
  `vf.warrior_slam` — recommend: if generic ships on for warrior, default
  the Slam bar off on Forever via family preset, keep classic Slam bar;
  operator call); rogue/hunter never flipped.
- **P3 [S] Polish only on operator say-so:** channel remaining-time text
  polish (already free on numeric face), `st.player_cast` latch for
  castcost ii-b, per-class colour defaults (class-colour cast fills instead
  of one shared white).

## 6. PINS OUTLINE (new suite `tests/cast_bar_state.lua`, mutation proofs per AGENTS rule)

On `/tmp/opencode` copies; each mutation must fail non-zero before pristine passes:

1. Numeric cast paints: stubbed `UnitCastingSpell` bounds → fill width
   fraction + `name tenths` text; mutation: invert elapsed → fails.
2. Auto Shot (id 75 and name-only payloads) never paints the generic bar.
3. Secret payload (`UnitCastingSpell` nil + `UnitCastingDuration` object) →
   secret face shows, raw name text-only, no tint/tenths arithmetic; mutation:
   remove `canaccessallvalues` guard → secret sentinel comparison fails.
4. `SetTimerDuration` throws → bar hidden, tick survives (guard quarantine
   counter untouched); mutation: drop pcall → suite fails.
5. Toggle: `cast_bar_enabled` nil/false → zero cast reads (counting stub);
   true → reads. Mutation: invert gate → fails.
6. Hunter skip: init with player_class HUNTER creates no generic frame;
   warrior/shaman/druid/paladin/rogue create it (rogue creation harmless).
7. Classic plain path: no `UnitCastingDuration` global → numeric face only,
   no error (classic_era shape §3.3).
8. Anchor parent is the never-hidden anchor/driver, not `vf`/bar frame
   (string-pin the construction site; mutation: reparent to bar frame → fails).
9. Existing suites stay green untouched: `hunter_state` (incl. secret-face
   Z4 :8200-8240), warrior slam pins, shaman weave pins, `power_bar_state`,
   `secret_guard_state`, `toc_check` (new TOC line registered).

## 7. UNVERIFIED items + closing probes (operator in-client, Forever)

None blocks building P1 behind the opt-in gate; each failure mode is
cosmetic-hide, never an error (compat nil-degrade + pcall'd sink).

- **P1 (per-spell cast secrecy — shrinks castcost P-cast):** predicate text
  proves player/pet readable except per-spell always-secret flags
  (`SecretPredicatesDocumentation.lua:115-118`). Probe per candidate spell in
  combat: `/run print(C_Secrets.ShouldUnitSpellCastBeSecret("player"))` plus
  a live cast of LB (shaman), Wrath (druid), HoW (paladin), Slam (warrior),
  Aimed (hunter) logging `UnitCastingInfo("player")` returns +
  `canaccessvalue` per field. Any always-secret spell → that spell uses the
  secret face only; widget behaviour unchanged by design.
- **P2 (duration-object sink):** `SetTimerDuration` acceptance from tainted
  addon code under restriction (`SimpleStatusBarAPIDocumentation.lua:334-347`
  is `AllowedWhenUntainted`). The hunter secret face already ships this path
  offline-pinned (`tests/hunter_state.lua:8200-8240`); in-client: force a
  restricted cast and confirm progress paints (or hides cleanly). Gates the
  P2 default-on flip, not the build.
- **P3 (channels):** Volley (hunter, `DurationIndex 32→6000`), Hurricane
  (druid balance, `DurationIndex 1→10000`), Tranquility — confirm
  `UnitChannelInfo` numeric bounds on Forever so the numeric face (not the
  secret face) drives them.
- **P4 (sentinel + stray ids):** CastingTimeIndex 18 `Base=-1000000`
  semantics via in-client `api.GetSpellInfo(3044)` castMs (Arcane Shot;
  same ladder shape for Serpent Sting/Summon Hawk/Distracting Shot), and
  Faerie Fire (Feral) candidate ids 784/1070 (DB2 3000; FG ladder flagged
  unverified). Closes the only non-zero DB2 rows this lane refused to claim.
- **P5 (rank live times):** LB/Wrath rank ladders vary 1500-3000/1500-2000 in
  DB2; confirm live `UnitCastingInfo` bounds track the known rank (widget
  reads live bounds, so this is confirmation, not a design input).

## 8. VERDICT

**FEASIBLE — build one generic widget (P1 [M]), flip defaults per class
after probes (P2 [S]).**

The data path is proven end-to-end without new compat work:
`api.UnitCastingSpell`/`api.UnitCastingDuration` (`compat.lua:1563-1633`)
already fold cast+channel and degrade secret payloads to nil/hidden; the
Forever predicate docs prove player casts readable modulo per-spell flags
(`SecretPredicatesDocumentation.lua:115-118`); classic_era registers the same
APIs with zero secret annotations. The inventory is DB2-complete this lane:
shaman (LB/CL) and druid-balance (Wrath/Starfire/Hurricane) cast constantly
in their Dec APLs with no standalone progress surface today; paladin's only
rotation cast is HoW 1.0 s (Holy Shock instant, proven); warrior's only cast
(Slam 1.5 s) already has a dedicated bar; rogue has no casts at all (39+23 APL
ids and every FG ladder Base 0, Slam the lone warrior exception).

Residual risk is confined to the two Forever faces the hunter bar already
ships: per-spell always-secret flags (P1) and tainted `SetTimerDuration`
acceptance (P2) — both fail closed (hidden bar / name-only face), both gate
only the default-on flip, neither gates the build.

## Appendix — DB2 extracts (wowf 1.60.1.71346, join as §2 header)

- Timed-cast ladders (CastingTimeIndex → Base ms): Slam (16→1500);
  Aimed Shot (5→2000); Sniper Shot (15→4000); Hammer of Wrath (4→1000);
  Lightning Bolt (16→1500 `403`, 529→2000, 548+→2500, 408474→3000);
  Chain Lightning (19→2500); Wrath (5176→1500, 5177→1700, rest→2000);
  Starfire (22→3500); Read Leyline 1259705 (3→500, prepull only).
- Channel-shaped (Base 0): Volley 1510 (DurationIndex 32→6000 ms),
  Hurricane 16914 (DurationIndex 1→10000 ms), Tranquility 740 (→10000 ms);
  each carries a self-target periodic `SpellEffect` row (EffectAura 226,
  period 1000) beside its ground/effect rows.
- Sentinel (CastingTimeIndex 18 → Base −1000000): Serpent Sting, Arcane Shot,
  Summon Hawk, Distracting Shot ladders — quoted verbatim, semantics P4.
- Instant-proven spot ids: Holy Shock 20473→0, Exorcism 879-ladder→0,
  Consecration→0, all 23 rogue APL ids→0, 38/39 warrior APL ids→0.
- Out-of-APL kit quoted for completeness: Flash of Light 19750→1500,
  Holy Light→2500, Healing Wave→3000, Lesser Healing Wave→1500,
  Chain Heal→2500, Healing Touch→1500-3500 by rank, Regrowth→2000,
  Entangling Roots 339-ladder→1500, Rebirth 20484→2000, Lava Burst mixed
  (408490→2500 / 21158→0) with zero Forever APL rows.

...[truncated 11049 chars]