# SwedgeTimer v2.3.0 — Warrior + Paladin + Shaman visual/UX audit (2026-12-15)

READ-ONLY lane (no product code edited; this file is the only write).
Scope per brief: pixel alignment/overlap, icon sizes vs aura rows,
text shadow/outline/readability census, duplicate tracking across
Main HUD / Utility / Class Tools / aura rows / alert group / class bars /
guide, Important Reminders gaps (definite-absent only, secret-safe),
dashboard/option coverage. Forever-first; anything that would break
Classic Era / Anniversary flagged per finding.

Priors re-verified in-tree before reuse (`bench/plan_v230_2026-12-15.md`
§§3–4, `bench/audit228_synthesis_2026-12-13.md`,
`bench/audit228_reminders_2026-12-13.md`,
`bench/forever_polish_2026-12-14.md`): every reused claim below was
re-checked against the current tree (wave-1 + consistency pass landed,
17 modified files). Where a prior is refuted, §1 says so explicitly.

**WoW MCP honesty:** not connected in this Hermes session — checked:
no MCP listener on `127.0.0.1:8765` (curl → `000`), matching
`bench/plan_v230_2026-12-15.md:13-15`. Ground truth therefore from
`git -C /home/sam/wow-ui-source show` on `origin/forever` (`e52e9b10a`,
1.60.1.71091) and `origin/classic_anniversary` (`2e3408291`, 2.5.6),
same sources the MCP indexes. Forever-custom spells are DB2 data, not
UI source: branch-silence ≠ absent.

**Gate this session (re-run by this lane, twice, same result):**
`bash tests/run.sh` → **67 steps / 1 failed**, luacheck **0 warnings /
0 errors in 120 files**. The one failure is
`tests/options_load_state.lua` (ROGUE panel/defaults widget checks ×2)
— outside this lane's W/P/S scope and filed here as observed only
(parent adjudicates; this lane edited no product code). Every
W/P/S-relevant suite passes (`warrior_state`, `paladin_state`,
`shaman_state`, both guide suites, `hud_state`, `utility_hud_state`,
`class_tools_hud_state`, `aura_icons_state`,
`forever_hud_templates_state`, `hud_templates_state`). This supersedes
both the brief's "predates final hunter/badge edits" note and any
67/0 claim: as of this audit the tree is **67 steps / 1 failed**.

Secret rules applied throughout: Forever restricted values opaque —
never Lua-compared/formatted; raw pass to StatusBar/`SetText` sinks
only; unknown ≠ absent ≠ 0. "The spark" = generic leading-edge
swing-bar spark in `bars.lua` (all classes/hands).

---

## 1. Verdicts on plan §3–§4 orchestrator items (verify / extend / refute)

### Warrior (§3)

| Plan item | Verdict |
|---|---|
| Desync spark vs generic spark hierarchy (§3) | **VERIFY still open, EXTEND.** Generic spark: 4 px wide, full bar height, ADD blend, white (`bars.lua:188-194` creation, `bars.lua:1401-1430` paint, default `config_presets.lua:378-380`). Warrior desync: 2 px, full height, normal blend, amber `{255,170,0}` clash / green `{46,204,113}` clean (`classes/warrior.lua:3086-3091` creation, colours `classes/warrior.lua:1993-1994` clash + `classes/warrior.lua:2014` clean alias = `ST.WARRIOR.bar_style.desync_*`, `classes/warrior.lua:3470-3480` paint). Same vertical span, same bar, two unlabeled vertical lines differing only in width/colour; generic wins draw order (OVERLAY sublayer 0 vs desync `OVERLAY,-1` at `classes/warrior.lua:3087`). Shaman adds a third same-span line (weave spark 3 px, `classes/shaman.lua:3091-3099`). → Finding W-2. |
| Battle/Commanding double-face, "intentional? decide keep-one" | **VERIFY + EXTEND (worse than stated).** Battle Shout on Forever default profile paints on **three** default faces: aura buff row (`aura_icons.lua:325`), Class Tools buff slot (`class_tools_hud.lua:112`), and the Next-Action Guide (`classes/warrior.lua:3969-3972` `battle_shout_era` in `guide_slots_forever`) — plus opt-in badge (`classes/warrior.lua:3135-3142`, gate `~= true`). Main HUD is *off* by default (`config_presets.lua:2218` `battle_shout = false` in core). Commanding is CTH-only (`class_tools_hud.lua:125`, 300 s Forever rank 403215 — cannot ride the aura buff row, cap 181 s at `aura_icons.lua:138`). → Finding W-3. |
| Sunder/Expose suppressor "still open" | **REFUTE — landed.** CTH warrior `expose_armor` slot with `any_source = true` ships (`class_tools_hud.lua:116-120`, comment cites the 228 decision). The aura row stays `HARMFUL\|PLAYER` (`aura_icons.lua:241-249` debuffs row) so Sunder itself still cannot paint when a rogue's EA suppresses it — by design; EA is now visible in CTH. Remaining nit → §4. |
| Slam cast bar legibility (§3) | **EXTEND into a P1.** Not a Forever sink question first: the Slam bar (and Shield Block bar) sit in the above-bar tracker band that the aura-row anchor cannot see (Finding W-1). |

### Paladin (§3)

| Plan item | Verdict |
|---|---|
| Seal/Judge faces; "evaluate reseal marker overlay" | **REFUTE the premise — reseal marker already shipped.** `update_reseal_marker` (`classes/paladin.lua:1371-1408`), 2 px white 0.55 (`classes/paladin.lua:1286-1287`), opt-in `reseal_marker_enabled == true` (`classes/paladin.lua:1390`), dashboard card (`dashboard.lua:2705`). EXTEND: judgement marker (2 px yellow `{230,230,3}`, `classes/paladin.lua:1278-1279`, default ON `config_presets.lua:1134`) + reseal marker + twist band (`classes/paladin.lua:1823-1827`) + seal icons all compete on one bar with no shared marker language (see P-2). |
| RF/blessings triple-tracking? | **VERIFY with correction: double, not triple, on Forever core.** RF = long-buff aura row (`aura_icons.lua:586`) + CTH slot (`class_tools_hud.lua:132`); Main Forever core ships `rf = false` (`config_presets.lua:1272`), stance tier has no RF key (`stance_icon.lua:126-170`, seals only). Triple only under the Full template. Blessings (Might/Wisdom/Kings) = CTH only (`class_tools_hud.lua:140-142`); absent from aura rows by list design (long row = `A.SHARED_LONG` consumables `aura_icons.lua:548-575` + per-class `A.LONG_BUFFS` `aura_icons.lua:584-593`). → Finding P-1. |
| HoW cast-bar discoverability | **VERIFY, no build needed (P3).** Dashboard card exists with opt-in tip (`dashboard.lua:2702`); preset OFF correct (`config_presets.lua:1095` `cast_bar_enabled = false`, consumer `cast_bar.lua:232`). Guide already carries the HoW slot in ret (`forever_guide.lua:445-448` HUD_SPEC). Leave. |

### Shaman (§3)

| Plan item | Verdict |
|---|---|
| Totem clocks vs trap bars pixel-check | **UNVERIFIED in-client; geometry source-shared.** Totem slots are CTH `kind="totem"` face (`class_tools_hud.lua:99-102`) on the same 28 px CTH cell (`config_presets.lua:252`) + `layout_vertical_bar` (`class_tools_hud.lua:825-841`) the hunter trap slots use — pixel parity is structural, not hand-tuned twice. EXTEND: totem duplication is inconsistent — Windfury Totem double-faces by default (CTH slot + Main core ON `config_presets.lua:1801`), while Searing/Strength-of-Earth/Mana-Spring Main slots ship OFF core (`config_presets.lua:1802,1806-1808`) with the CTH clock as sole face. → Finding S-3. |
| Imbue-missing reminder, "verify Forever presence read actually answers (legacy global may be CVar-absent…)" | **VERIFY SHIPPED + shape-correct; REFUTE the blocker framing.** Alert producer exists (`classes/shaman.lua:1565-1583`, definite-absent + equipped-weapon gated at `classes/shaman.lua:953-965`). Compat prefers the modern `C_Item.GetWeaponEnchantInfo(slot)` table read before the legacy global (`compat.lua:2586-2591` capture, `compat.lua:2644-2692` resolution order). Branch truth: Forever `ItemDocumentation.lua:1141-1154` (`enchants` table, `SecretArguments = AllowedWhenUntainted`, no `SecretWhen*` predicate, structure at `:1968-1979`) and Blizzard's own consumer iterates the same array (`Blizzard_BuffFrame/BuffFrame.lua:766-802` on `origin/forever`) — compat's `#enchants` walk matches. Anniversary has no namespaced `C_Item.GetWeaponEnchantInfo` (branch grep for that exact string = 0; the legacy global `GetWeaponEnchantInfo()` is what Anniversary BuffFrame uses, `Blizzard_BuffFrame/BuffFrame.lua:719` on `origin/classic_anniversary`) → compat's legacy-global path, unchanged. Remaining unknown is in-client combat paint only (§9). Expiry countdown face is still missing except Rockbiter badge (`classes/shaman.lua:2470-2510`) → Finding S-1 (P3, presence flip already alarms). |
| Maelstrom / Lightning Shield dedupe (§3: "stance-icon count + buff-row stack") | **SPLIT verdict.** Shields: **REFUTE the buff-row half** — neither 324 (Lightning) nor 408510 (Water) is in `A.BUFFS.SHAMAN` (`aura_icons.lua:350-364`) — no buff-row stack exists for shields. Maelstrom: buff row **does** carry 408505/408498 + Ready 408501 (`aura_icons.lua:359-362`), and the aura button has a count FontString (`aura_icons.lua:1267-1280`) — so a numeric face *may* paint natively; whether applications paint under Forever's native container is UNVERIFIED (§8 probe, same caveat as Shield Block §5.5). Actual shield charge faces: stance-icon count (now painted, `stance_icon.lua:555-612`, keys `stance_icon.lua:109-112`), class rect row (`classes/shaman.lua:2570-2610`, default ON `config_presets.lua:1735`), CTH `show_stacks` slot (`class_tools_hud.lua:103`). Maelstrom has **no class-local numeric face** — only the 4→5 marker pulse (`classes/shaman.lua:3053-3060`) and weave-position dimming (`classes/shaman.lua:2754`). → Findings S-2, S-4 (reframed). |

### Systems (§4)

| Plan item | Verdict |
|---|---|
| Text-shadow census: "only dashboard (41) + practice_progress_ui lack; remaining: stance count, HUD texts" | **REFUTE in part.** (a) Stance count is **closed**: OUTLINE + guarded 1px shadow (`stance_icon.lua:831-840`). (b) Default-config census is otherwise accurate for the six classes, but the plan's "only" misses the hunter hawk badge texts (`aura_icons.lua:1922-1932`, `SetFont(..., nil)` flags, no shadow — badge is live, `aura_icons.lua:1978+`) and misses the **option-dependent** hole: when a user picks outline = none, swing-bar texts (`bars.lua:941,963,985` via `opt_string` from `text_outline_key`, `bars.lua:927`), Main HUD texts (shadow offset 0,0 — see §2), Utility text/native (`utility_hud.lua:903-915`) and Class Tools text/native/count (`class_tools_hud.lua:691-705`) lose their only outline and have no effective shadow. Warrior/Paladin/Shaman class texts are exempt (hardcoded `"OUTLINE"`/`"THICKOUTLINE"` at every creation: warrior `classes/warrior.lua:2978,3018,3074,3101,3122,3138`; paladin `classes/paladin.lua:1841,1851,1940,3000`; shaman `classes/shaman.lua:1826,1837,1846,2306,2480,2530,2676,2698,2805,2811`). → Finding X-1. |
| 16-icon cap crowding (§4) | Carried; not re-verifiable offline (needs in-client full-buff-stack probe, §9). |
| Shared-ladder drift (§4) | **VERIFY still structural.** E.g. Battle Shout ladder lives at `classes/warrior.lua:96` (`WARRIOR_BATTLE_SHOUT_IDS`), `class_tools_hud.lua:112`, `aura_icons.lua:325`, `forever_guide.lua:163` — four hand copies; Commanding at `classes/warrior.lua:115` vs `class_tools_hud.lua:125`. One-source export remains the durable fix (P3, X-4). |
| Aura-row per-ability dashboard switches deferred (§4) | **VERIFY.** Dashboard aura controls are row-level only: master/debuffs/pandemic (`dashboard.lua:1985-2000`), size/height/spacing (`dashboard.lua:2058-2093`), growth (`dashboard.lua:2253-2266`). No per-spell bucketing. → Finding X-3. |
| Dashboard fixed 880×610, no scale (§4) | **VERIFY.** `dashboard.lua:3696` `WIN_W, WIN_H = 880, 610`; zero `SetScale` hits in `dashboard.lua`. Carried P2 (X-3). |
| Practice strata (§4) | Landed (wave 1 #5); out of W/P/S scope, not re-audited. |

---

## 2. Text shadow / outline census (W/P/S surfaces + systems they render on)

Method: every `CreateFontString` creation site in the W/P/S-relevant
files, traced through its font application (creation-site flags,
`apply_font` helpers, later restyle calls). "Lacking BOTH" = no
`SetShadowColor` **and** no OUTLINE-family flag in the shipped default
configuration.

| Surface | Site | Default | Lacks both? |
|---|---|---|---|
| Swing bar L/C/R texts (all classes/hands) | `bars.lua:211-213`, styled `bars.lua:941/963/985` | outline = `"outline"` (`config_presets.lua:317`) | **No (default); YES if user picks none** — no `SetShadowColor` anywhere for these three (only shadow sites in file are combo text `bars.lua:2490-2494`) → X-1 |
| Combo bar-style text | `bars.lua:2474` + `bars.lua:2490-2494` | flags `""` + guarded shadow | No (wave-1 consistency ✓) |
| Warrior trackers (slam/debuff/OP/rampage/bank/BS) | `classes/warrior.lua:2978,3018,3074,3101,3122,3138` | hardcoded OUTLINE 8–12 px | No |
| Paladin twist text / score badge | `classes/paladin.lua:1830-1841,1848-1851` | OUTLINE 24/12 px | No |
| Paladin seal/JotC timers | `classes/paladin.lua:1935-1940,2995-3000` | THICKOUTLINE + shadow offset **2,-2** | No (but 2 px shadow is off-house-spec → P-3) |
| Shaman trackers/badges (FS/SS/RB/Lust/Sync/Flurry/zone) | `classes/shaman.lua:1824-2811` (10 sites) | hardcoded OUTLINE 8–9 px | No |
| Main HUD text/native | `hud.lua:648-659, 669-674` | OUTLINE (map `hud.lua:129`, default `config_presets.lua:83`) + shadow colour at **offset 0,0** | No (default); **effectively yes if outline=none** — offset-0 shadow hides behind glyphs → X-1 |
| Utility text/native/count | `utility_hud.lua:953-966`; font via `utility_hud.lua:903-915` | text/native: user outline (default OUTLINE `config_presets.lua:241`); count: hardcoded OUTLINE 11 | No (default); text/native yes-if-none; **count never restyles** (see below) → X-2 |
| Class Tools text/native/count | `class_tools_hud.lua:742-755`; font via `class_tools_hud.lua:691-705` | user outline (default OUTLINE `config_presets.lua:259`), count restyled with `size-2` | No (default); yes-if-none (no shadow call in file) → X-1 |
| Stance count | `stance_icon.lua:825-840` | OUTLINE 11 + shadow 1,-1 | No ✓ (plan §4 "remaining" refuted) |
| Aura duration/count | `aura_icons.lua:1236-1245,1267-1275` | OUTLINE 12/11 + shadow | No ✓ |
| Hawk badge count/expiry (hunter, census footnote) | `aura_icons.lua:1922-1932` | flags `nil`, no shadow | **YES — the one default-config miss outside dashboard/practice_progress** |
| Cast bar texts | `cast_bar.lua:529-539,940-951` | flags `""` + shadow 1,-1 | No ✓ |
| Power bar text | `power_bar.lua:1042-1063` | flags `""` + shadow 1,-1 (wave 1 #3) | No ✓ |
| Alert label/value | `alert_group.lua:641-667` | shadow 1,-1 (consistency pass) | No ✓ |
| Paladin guide (caption/HOLD/label/rotation) | `nextaction_ui.lua:259-265,417-443` | caption/HOLD OUTLINE-only; label/rotation OUTLINE+shadow | No (OUTLINE carries both) |
| Dashboard / practice_progress_ui | 41 + panel texts | opaque backdrops | Intentional skip (plan §4) — texts sit on flat cards (`dashboard.lua:240,269+`), not world/fills |

**X-2 sub-finding (pixel inconsistency, Utility):** Utility
`apply_icon_font` restyles text/native but never `count_text`
(`utility_hud.lua:909-914` vs creation `utility_hud.lua:965-966`
hardcoded 11 px FRIZQT OUTLINE), while Class Tools restyles all three
(`class_tools_hud.lua:697-705`). Changing Utility HUD text size/outline
leaves the stack-count digits at 11 px — a visible spec fork between
the two side HUDs. Smallest fix: add the count restyle to Utility's
`apply_icon_font` mirroring CTH (`max(10, size-2)`).

---

## 3. Duplicate-tracking census (Forever fresh profile = core defaults)

Faces counted only when the face ships visible by default (preset
`true`/`~= false`, or Forever-core Main ON). "CD face" = cooldown
swipe icon; "duration face" = remaining-time text/bar. Same-spell
CD+duration pairs are complementary; same-information pairs are the
duplication problem.

### Warrior

| Spell | Faces (default Forever) | Same-info dup? |
|---|---|---|
| **Overpower** | Alert transient (`classes/warrior.lua:2145-2160`, on `config_presets.lua:105`) + bar flash OP text/border (`classes/warrior.lua:3071-3078`, on `config_presets.lua:1994`) + Main core ON (`config_presets.lua:2214`) + Guide slot (`classes/warrior.lua:3969`) + aura buff row ids 7384… (`aura_icons.lua:309`) | **YES — flash vs alert is the same proc announced twice** (bar centre vs centre+200y). → W-4 (P1) |
| Battle Shout | Aura buff (`aura_icons.lua:325`) + CTH buff (`class_tools_hud.lua:112`) + Guide (`classes/warrior.lua:3971`) | **YES — aura vs CTH both duration-count the same buff** → W-3 |
| Sunder Armor | Aura debuff (`aura_icons.lua:428`) + CTH debuff+stacks (`class_tools_hud.lua:115`) + Guide slot (`classes/warrior.lua:3971`); Main core OFF (`config_presets.lua:2214`) | **YES aura vs CTH** (stack count only in CTH `show_stacks`) → W-3 |
| Demo Shout / Thunder Clap | Aura debuff (`aura_icons.lua:429,427`) + CTH (`class_tools_hud.lua:113-114`); class bars OFF Forever (`config_presets.lua:1987-1989` `FOREVER_DEDUPED_BARS_OFF` at `config_presets.lua:34`) | **YES aura vs CTH** → W-3 |
| Shield Wall / Last Stand / Recklessness / Death Wish / Bloodrage / Berserker Rage / Sweeping / Retaliation / Spell Reflection | Utility CD (`utility_hud.lua:87-97`) + aura buff duration (`aura_icons.lua:313-324`) | No — CD vs duration, complementary (but two icons for one spell on screen; accepted SST-style pattern, note only) |
| Shield Block | Aura buff (`aura_icons.lua:311`) + class bar default ON (`config_presets.lua:1991`) + Main core ON (`config_presets.lua:2214`) | Class bar is the duration face; aura row duplicates it → folded into W-1 geometry |
| Rend | Aura debuff (`aura_icons.lua:426`) + Main core ON + Guide; class bar OFF Forever | No (CD/duration/guide) |
| Commanding Shout | CTH only (`class_tools_hud.lua:125`) + guide suppression logic (`classes/warrior.lua:3619-3622`, opt-in) | No dup; **presence face is CTH-only** — if CTH row hidden by user, no reminder remains (P3 note in §6) |

Classic note: aura rows inert (`aura_icons.lua:85-86` family gate), so
Classic Battle Shout = CTH + guide (+opt-in badge); Classic Sunder =
CTH + class bar + guide. The aura-vs-CTH duplication is Forever-only.

### Paladin

| Spell | Faces (default Forever) | Same-info dup? |
|---|---|---|
| Seals (SoR/SoC/SoF/SoCrusader) | Stance identity (`stance_icon.lua:126-170`) + CTH buff slots (`class_tools_hud.lua:129-131`) + bar seal icons w/ swipe+timer (`classes/paladin.lua:1901-1942`, default ON `config_presets.lua:1135`); Main core OFF (`config_presets.lua:1268-1272`) | **YES — CTH duration vs seal-icon duration**; stance is identity-only (complementary). → P-1 |
| Righteous Fury | Long aura row (`aura_icons.lua:586`) + CTH (`class_tools_hud.lua:132`) | **YES** → P-1 |
| Judgement of the Crusader | Aura debuff (`aura_icons.lua:440`) + judgement **marker line** on bar (`classes/paladin.lua:1857-1863`, default ON) + guide | No — marker is timing, row is uptime |
| Holy Shield | Aura buff (`aura_icons.lua:338`) + Main core ON (`config_presets.lua:1266`) | CD vs duration, ok |
| Blessings Might/Wisdom/Kings, Oath of Light | CTH only (`class_tools_hud.lua:140-143`) | No dup |
| Divine Shield/Protection/Favor, BoP/Freedom, HoJ, Repentance, Avenging Wrath | Utility CD (`utility_hud.lua:103-112`) + aura buff/debuff duration (e.g. `aura_icons.lua:334-343,445`) | No — CD vs duration pattern |
| Retribution Aura | CTH only, permanent (`class_tools_hud.lua:137`, comment: row filter can never paint it) | No |

**Data-path divergence (Forever):** three seal readers disagree in
restriction regimes — stance uses `UnitAuraRaw` with restricted-row
continuation (`stance_icon.lua:410-437`), CTH has a raw-reader path
(`class_tools_hud.lua:1148`), but the paladin class seal scan uses
sanitized `api.UnitAura` (`classes/paladin.lua:620-630` loop, no raw
continuation). If Forever restriction nils seal names in combat, seal
icons/twist inputs go dark while stance+CTH keep showing the seal.
UNVERIFIED in-client; shape-verified divergence → P-1 test/probe.

### Shaman

| Spell | Faces (default Forever) | Same-info dup? |
|---|---|---|
| **Lightning/Water Shield charges** | Stance count (`stance_icon.lua:555-612`) + rect row (`classes/shaman.lua:2570-2610`, ON `config_presets.lua:1735`) + CTH stacks (`class_tools_hud.lua:103`, Lightning only) | **YES — three charge faces** → S-2 |
| Flame Shock | Aura debuff (`aura_icons.lua:450`) + Main core ON (`config_presets.lua:1795`) + Guide slot (swipe follows debuff window, `classes/shaman.lua:3124-3129`); class bar OFF Forever (`config_presets.lua:1733`) | CD vs duration vs guide-prompt — guide swipe *is* the duration, so guide+aura duplicate duration info → S-3 note |
| Stormstrike (debuff) | Aura debuff 17364 (`aura_icons.lua:451`) + Main core ON (`config_presets.lua:1796`); class SS bar opt-in OFF (`classes/shaman.lua:2257` `== true`, no preset) | No |
| Totems (Searing/Strength/Windfury/Mana Spring) | CTH slot clocks (`class_tools_hud.lua:99-102`) + Main: Windfury ON core, others OFF (`config_presets.lua:1801-1808`) + Guide maintain slots | Windfury only → S-3 |
| Imbues | Alert NO IMBUE (`classes/shaman.lua:1565-1583`) + RB badge countdown opt-in (`classes/shaman.lua:2470-2510`); **no MH/Windfury expiry countdown face** | Gap → S-1 |
| Maelstrom Weapon | Aura buff row 408505/408498 + Ready 408501 (`aura_icons.lua:359-362`, count FontString `aura_icons.lua:1267-1280` — paint UNVERIFIED) + class marker pulse (`classes/shaman.lua:3053-3060`) | **No class-local numeric face**; aura-row count is the only candidate → S-4 (reframed P3) |
| Nature's Swiftness/Elemental Mastery/Rage of the Farseer/Shamanistic Rage | Utility CD (`utility_hud.lua:115-118`) + aura buff (`aura_icons.lua:353-361`) | CD vs duration, ok |

---

## 4. Ranked findings

### P1

**W-1 — Forever: aura debuff row covers Warrior Slam/Shield-Block tracker bars (default-on collision).**
Aura anchor = topmost *swing bar frame* top + `BAR_GAP=6`
(`aura_icons.lua:153,1656-1687,1763`); class tracker bars are
textures on the visuals frame invisible to that anchor, sitting at
`vf` top +2 (`classes/warrior.lua:1955-1959` gaps/heights; Shield
Block `classes/warrior.lua:2935`, Slam `classes/warrior.lua:2964`,
restack `classes/warrior.lua:3512-3515`). Debuff icons (20 px,
`aura_icons.lua:120-122`) span +6…+26 above `vf` top — exactly the
4 px Slam fill band (stack slot after Shield Block ≈ +8…+12) and its
right-side label (`classes/warrior.lua:2976`). Both tracker bars ship
ON with no Forever dedupe (`config_presets.lua:1991-1993`) while the
five debuff bars were deduped OFF (`config_presets.lua:1981-1989`) —
the dedupe pass missed that Slam/Shield Block share the band.
*Smallest fix:* aura anchor clearance for Warrior: when
`show_warrior_slam_cast_bar ~= false` or Shield Block bar shown, add
tracker-stack height to `debuff_offset` (mirror the hunter-widget
gap pattern `aura_icons.lua:1731-1743`); or simpler, Forever-only:
default `show_warrior_slam_cast_bar` positioning is in the shared
stack — raise `A.BAR_GAP` per-class when tracker stack visible
(measure via `vf` children? textures aren't frames — use the class
option state, cheap and secret-safe). *Per-family:* Forever-only
change (aura module inert elsewhere, `aura_icons.lua:85`); Classic
pixel-identical. *Test:* extend `tests/aura_icons_state.lua` —
anchor offset with warrior slam option on/off pins the added gap.

**W-4 — Overpower announced twice at default (alert group + bar flash), five faces total.**
Alert producer (`classes/warrior.lua:2145-2160`) and flash
(`classes/warrior.lua:3347-3370`, preset ON `config_presets.lua:1994`)
both default on (`proc_alerts_enabled = true`, `config_presets.lua:105`);
add Main core OP (`config_presets.lua:2214`), guide OP slot
(`classes/warrior.lua:3969`), aura buff ids (`aura_icons.lua:309`).
The flash's gold border + "OP" centre text and the alert's
icon+label+bar (260×40 row, `alert_group.lua:84-88`) say the same
thing in two screen places. *Smallest fix:* default
`show_warrior_overpower_flash` OFF on Forever (keep alert as the
peripheral catcher + Main/guide as CD faces), or gate flash to
`proc_alerts_enabled == false`. *Per-family:* preset change touches
all families' fresh profiles (migration nil-safe); Classic loses a
default-on flash some users like — flag: prefer the
alert-group-gated variant (no Classic change when alerts off).
*Test:* `tests/warrior_state.lua` pin: flash hidden while alert
producer armed (or preset pin).

### P2

**W-3 — Identical-duration duplication: aura row vs Class Tools (Warrior).**
Battle Shout (`aura_icons.lua:325` vs `class_tools_hud.lua:112`),
Sunder (`aura_icons.lua:428` vs `class_tools_hud.lua:115`, CTH adds
stacks), Demo Shout/Thunder Clap (`aura_icons.lua:427,429` vs
`class_tools_hud.lua:113-114`). Two countdowns for one aura can
disagree by rounding/source (native container vs Lua scan
`class_tools_hud.lua:1105-1112`). *Smallest fix (operator decision,
plan §8.4 precedent = default-off + migration):* on Forever, default
the CTH warrior buff/debuff slots OFF (keep Sunder CTH for stacks +
EA `any_source` which the row cannot show), aura row authoritative
for duration. *Per-family:* Forever-gated default via
`FOREVER_DEDUPED_BARS_OFF`-style preset split (`config_presets.lua:34`
pattern); Classic CTH slots unchanged (no aura row there).
*Test:* `tests/class_tools_hud_state.lua` — Forever default-off pins
for the four keys; Classic defaults unchanged.

**W-2 — Three same-span vertical spark lines, no shared language.**
Generic (`bars.lua:1401-1430`, 4 px ADD white), warrior desync
(`classes/warrior.lua:3086-3091,3470-3480`, 2 px), shaman weave
(`classes/shaman.lua:3091-3099`, 3 px red/green). Plan §3 item
verified; extent: shaman weave spark also coincides with the weave
marker icon centred on the bar (`classes/shaman.lua:3030-3042`,
6 px fallback `classes/shaman.lua:60`) when cast progress reaches
the breakpoint — three marks converge at the exact moment of
decision. *Smallest fix:* shape split — desync/weave sparks keep
width but drop ADD-blend parity (already normal blend), raise their
draw sublayer above generic (desync `-1` → `+1`), and tint generic
spark alpha down when a class spark is active (single writer in
`bars.lua:1400` guard: `frame._class_spark_active` latch set by
class painters). *Per-family:* draw-layer/alpha only, all families;
Classic desync/weave users see identical semantics, clearer layering.
*Test:* `tests/warrior_state.lua` / `tests/shaman_state.lua` pin
sublayer values; `tests/smoke` spark-idempotence guard untouched.

**W-5 — OP flash centre text vs BANK cue centre text (exact overlap).**
Both centred on `vf` (`classes/warrior.lua:3071-3073` OP,
`classes/warrior.lua:3119-3121` BANK; BANK created later → paints
over OP). Gates are independent (flash default ON, BANK opt-in
`classes/warrior.lua:3569`), and BANK's pre-Execute band is precisely
when OP procs matter. *Smallest fix:* offset BANK text +8 px y (or
suppress flash text while bank shown — visibility-only, no layout
churn). *Per-family:* all families, cosmetic only. *Test:*
`tests/warrior_state.lua` — anchor pin for bank text.

**P-1 — Paladin seal/RF faces: triple seal faces, double RF, divergent Forever readers.**
Seals: stance (`stance_icon.lua:126-170`) + CTH (`class_tools_hud.lua:129-131`) +
seal icons (`classes/paladin.lua:1901-1942`, timer 16 px THICKOUTLINE
at `classes/paladin.lua:1302`). RF: long row (`aura_icons.lua:586`) +
CTH (`class_tools_hud.lua:132`). Readers diverge on Forever
(§3). *Smallest fix:* (a) Forever default CTH `rf` slot OFF (long row
authoritative; keep CTH RF for Classic where long row is inert);
(b) seal icons keep swipe/duration, CTH seal slots default OFF on
Forever (stance identity + seal-icon duration suffice); (c) paladin
seal scan gains `UnitAuraRaw` continuation mirroring stance
(`stance_icon.lua:423-437`) so faces cannot disagree under
restriction. *Per-family:* (a)(b) Forever-gated presets; (c)
success-path-identical on Classic (raw reader falls back to same
rows). *Test:* `tests/paladin_state.lua` raw-continuation pin;
`tests/class_tools_hud_state.lua` Forever defaults.

**P-2 — Paladin twist text (default ON, 24 px) paints through the Forever debuff-row band.**
Text anchored `BOTTOM vf TOP 0,6` (`classes/paladin.lua:1831`,
size default 24 at `classes/paladin.lua:1838`) extends +6…+30;
debuff icons span +6…+26 (`aura_icons.lua:153,1763`). Transient
(1.5 s, `config_presets.lua:1128`) but fires on every successful
twist — i.e., constantly in ret play. Detachable
(`classes/paladin.lua:1493-1505`) but default collides.
*Smallest fix:* Forever-only default anchor above the reserved band
(+6 + 20 + 18 ≈ +44) or accept overlap but raise twist text frame
level above aura container (check container strata — overlays stay
MEDIUM/HIGH per guardrail; text is child of `vf` (band frame), aura
containers are own frames — in-client order UNVERIFIED). Prefer the
offset: `apply_twist_text_anchor` adds band height when
`st.family == "FOREVER"` and rows enabled. *Per-family:* Forever
only; Classic unchanged. *Test:* `tests/paladin_state.lua` anchor
offset pin per family.

**S-2 — Shaman shield charges: three faces, one number.**
Stance count (`stance_icon.lua:555-612`), rect row
(`classes/shaman.lua:2570-2610`, 5 px rects gap 1 at
`classes/shaman.lua:518-526`), CTH stacks (`class_tools_hud.lua:103`).
*Smallest fix:* CTH Lightning Shield slot `show_stacks` off on
Forever (stance+rects remain; rects are the peripheral face, stance
the identity face) — or invert: rects default OFF (preset flip,
one line `config_presets.lua:1735`). Recommend rects-OFF-default:
stance count uses the raw-restricted-proof reader; rects fall back
to optimistic 3-charge standard under restriction (reminders audit
§4 caveat, still true at `classes/shaman.lua:2574` via
`weave.get_shield_tracker_state`). *Per-family:* preset only, all
families affected equally (rect row is class-local, not
Forever-gated) — flag as intentional all-family dedupe.
*Test:* `tests/shaman_state.lua` preset pin.

**S-3 — Shaman totem/FS face inconsistency (Windfury double, others single; FS guide+aura duration dup).**
Windfury Totem: CTH clock (`class_tools_hud.lua:102`) + Main core CD
(`config_presets.lua:1801`). Searing/Strength/Mana Spring: CTH only
(core OFF, `config_presets.lua:1802,1806-1808`). Flame Shock guide
swipe duplicates aura-row duration (guide `cooldown_key` follows the
debuff window). *Smallest fix:* align to one rule — Main core OFF
for all four totems (CTH clocks authoritative) *or* CTH totem slots
opt-in; pick in plan §8.4 decision. FS: guide slot keeps prompt
icon, swipe follows CD not debuff window (already the documented
shape for SS — mirror it). *Per-family:* Forever Main defaults only
for totem core flip; FS guide change all families (guide is
family-agnostic) — flag. *Test:* `tests/forever_hud_templates_state.lua`
core pin update; `tests/shaman_guide_state.lua` swipe-source pin.

**X-1 — Outline=none configuration washes out swing/HUD/side-HUD texts.**
§2 census: bars L/C/R (`bars.lua:941,963,985`, no shadow), Main HUD
(shadow offset 0,0 `hud.lua:658-659,673-674`), Utility text/native
(`utility_hud.lua:909-914`), Class Tools all three
(`class_tools_hud.lua:697-705`, zero shadow calls in file). Default
outline=OUTLINE everywhere (`config_presets.lua:83,241,259,317`) so
fresh profiles are fine; the hole opens only on the explicit "none"
choice — which is precisely when the user asked for flat text and
gets world-coloured mush on bright fills (energy yellow, white bar
fills). *Smallest fix:* guarded 1px black shadow at creation for
these FontStrings (house shape: `type(SetShadowColor)` guard +
`SetShadowOffset(1,-1)`, cf. `power_bar.lua:1059-1063`), and Main HUD
offset 0,0 → 1,-1. Shadow survives outline=none restyles (font
restyle doesn't clear shadow colour). *Per-family:* all families,
cosmetic; Classic success-path identical when outline on (shadow +
outline already common in sibling widgets). *Test:* extend
`tests/power_bar_state.lua`-style shadow pins to
`tests/hud_state`-equivalent suites (`utility_hud_state`,
`class_tools_hud_state`, bars smoke) — pin after first paint per
guardrail.

**X-3 — Dashboard gaps: aura per-ability switches, alert per-producer switches, no scale-to-fit.**
Row-level aura controls only (`dashboard.lua:1985-2000,2058-2093,2253-2266`);
per-ability buckets deferred since 2.2.7 (plan §4 verified).
Proc-alert cards are master-only per class (`dashboard.lua:2721-2722`
shaman, `dashboard.lua:2820-2821` warrior); paladin has no card
because it has no producer (§6). Dashboard fixed 880×610
(`dashboard.lua:3696`), no `SetScale`. *Smallest fix:* (a) aura
bucket cards for W/P/S lists first (buffs/debuffs/long × class,
search box) — M; (b) scale-to-fit on open `min(1, viewportH/640)`
clamp ≥0.5, persist nothing — S. *Per-family:* dashboard is
family-agnostic; aura cards Forever-only visibility (module gate
`aura_icons.lua:85`). *Test:* `tests/dashboard_state.lua` card
presence + scale clamp pins.

### P3

**S-1 — Shaman MH imbue expiry has no countdown face.** Presence
alert fires only at definite-absent (`classes/shaman.lua:953-965,1565-1583`);
`timeLeftMs` is read (`compat.lua:2644-2692`) and used for Rockbiter
OH expiry (`classes/shaman.lua:938-945`) but discarded for MH.
*Fix:* reuse the RB badge pattern for a "WF <s>" badge in the same
right-edge column (opt-in `~= true`), or extend the alert label
with remaining seconds when readable (never formatted when secret —
compat already nils secret fields). *Family:* compat shape identical
both branches (branch-verified §1); all-family cosmetic.
*Test:* `tests/shaman_state.lua` badge text pin with stubbed detail.

**S-4 — Maelstrom Weapon stacks have no class-local numeric face**
(reframed on re-verification). The buff row carries 408505/408498 +
Ready 408501 (`aura_icons.lua:359-362`) and the aura button has a
count FontString (`aura_icons.lua:1267-1280`), so a native count
*may* paint — UNVERIFIED under Forever's container (same probe as
Shield Block applications, §5.5/§8). Class-locally there is only the
marker pulse at 4→5 (`classes/shaman.lua:3053-3060`) and
position-icon dimming (`classes/shaman.lua:2754`). *Fix:* first run
the §8 probe — if the aura-row count paints, close as documented
single face; if not, smallest honest face = count suffix on the
guide weave slot caption (guide already consumes MW stacks), *not*
the crowded right-edge badge column (S-5). *Test:* probe result
pinned in `tests/aura_icons_state.lua` (count binding present);
guide caption pin only if built.

**S-5 — Shaman right-edge badge column: exact LUST/SYNC collision + 10 px stacking.**
Lust (`classes/shaman.lua:2529`) and Sync (`classes/shaman.lua:2803`)
both anchor `TOPLEFT vf TOPRIGHT 3,-28`; column steps are 10 px
(SS +2 `classes/shaman.lua:1836`, SR −8 `:1845`, RB −18 `:2479`,
LUST/Sync −28, Flurry −38 `:2809`) for 9 pt OUTLINE text (~11 px
line) — glyphs touch even without the collision. All opt-in
(`~= true` gates) except SS/SR badges (default ON via
`show_shaman_cooldown_badges`, `config_presets.lua:1734`).
*Fix:* 12 px steps (SS +3, SR −9, RB −21, LUST −33, SYNC −45,
FLURRY −57) — one-line anchor edits; Sync/Lust collision disappears.
*Family:* all, cosmetic. *Test:* `tests/shaman_state.lua` anchor
offset pins (constant-fold the six values).

**P-3 — Paladin timer shadow weight off-house-spec.** Seal/JotC
timers use offset 2,−2 (`classes/paladin.lua:1937-1938,2997-2998`)
vs house 1,−1 everywhere else (§2); at bar-height-sized icons
(20 px default `config_presets.lua:278`, timer font 16/12) the 2 px
shadow spills ~10% of icon width. *Fix:* 1,−1. *Family:* all,
cosmetic. *Test:* pin in `tests/paladin_state.lua`.

**W-6 — Warrior Shield Block icon is 4×4 px.** `WARRIOR_SHIELD_BLOCK_HEIGHT=4`
(`classes/warrior.lua:1958`), icon sized to it (`classes/warrior.lua:2952-2955`)
with 0.07 texcoord inset — subpixel border, illegible identity.
*Fix:* drop the icon (fill+label carry identity) or size icon to
bar height (20 px) left of the 4 px bar. *Family:* all, cosmetic.
*Test:* creation-size pin if kept.

**X-4 — Hand-duplicated id ladders (drift risk, plan §4 verified).**
Four copies of Battle Shout ladder (§1). *Fix:* export
`ST.WARRIOR.BATTLE_SHOUT_IDS` (et al.) from class module, consume in
CTH/aura/FG builders (load order: classes load last in TOC —
`SwedgeTimer.toc` classes after systems — so systems must lazy-read
at build time, the `A.RACIAL` Troll pattern `aura_icons.lua:606-610`
is the in-tree precedent). *Family:* none (data only). *Test:*
identity pin (same table object / same set) in
`tests/aura_icons_state.lua` + `tests/class_tools_hud_state.lua`.

**X-5 — Stale comment: Oath of Light "moved here" (long row) but lives in CTH.**
`aura_icons.lua:579-582` says the Oath entry moved to `A.LONG_BUFFS`;
table at `aura_icons.lua:584-593` has no Oath (WARRIOR empty), test
pins live-set exclusion (`tests/aura_icons_state.lua:2809,2844`),
CTH owns it (`class_tools_hud.lua:126,143`). Comment-only fix.

**Icon-geometry spec (informational, plan §4):** shipped defaults —
Main 36 px (`config_presets.lua:76`), Utility 28 (`:234`), Class
Tools 28 (`:252`), aura 25×20 (`aura_icons.lua:120-122`), stance
20×20 (`stance_icon.lua:94`), alert 36 (`alert_group.lua:87`), paladin
guide 45 (`config_presets.lua:1155`), paladin seal/JotC/CD icons =
bar height variable (`classes/paladin.lua:1901,2967,3167`), warrior
shield icon 4 px (W-6), shaman shield rects 5×h (`classes/shaman.lua:518-526`).
Texcoord trim 0.07 uniform except Main HUD zoom toggle
(`hud.lua:605-611`). No single spec governs; per-surface overrides
already exist as options except paladin side icons (bar-height-bound)
and warrior tracker bars (constants). Unification = P3 housekeeping,
not a finding.

---

## 5. Reminders gaps (definite-absent only — nothing here may alarm on unknown)

Shipped and verified this lane: shaman NO IMBUE alert
(`classes/shaman.lua:1565-1583`, definite-absent + equipped gated
`classes/shaman.lua:953-965`); flask/elixir long row
(`aura_icons.lua:548-575`, cap 7200 at `aura_icons.lua:150`);
warrior OP alert (`classes/warrior.lua:2145-2160`).

Gaps, ranked:

1. **Paladin has no alert producer at all** (`get_alert_state` grep =
   0 in `classes/paladin.lua`; consumer `alert_group.lua:583-585`).
   Candidates that are definite-absent-safe: Righteous Fury absent
   in combat (readable via class scan `classes/paladin.lua:669`
   `has_rf`; face exists in long row + CTH, alert would be the
   centre-screen catcher); **no-seal alert must NOT be built
   naively** — judgement/twist intentionally drops the seal for
   sub-second windows, so a presence alert false-alarms by design;
   the guide already prompts reseal. Blessings self-absence:
   CTH-only faces (`class_tools_hud.lua:140-142`), 3600 s durations —
   raid-frame territory per reminders audit §6B boundary; P3/none.
2. **Warrior Commanding Shout**: CTH-only presence face
   (`class_tools_hud.lua:125`); if user hides CTH row, no face
   remains (aura row cap-excluded). Definite-absent alert candidate
   via existing scan (`classes/warrior.lua:1619-1650`
   `warrior_commanding_expires`) — P3, opt-in.
3. **Shaman imbue expiry** (S-1) and **Maelstrom count** (S-4 —
   aura-row count paint unverified, §8 probe) above.
4. **Low-time alerts**: flask/elixir long-row paints duration but no
   ≤threshold centre alert (pandemic glow covers ≤4 s on aura
   buttons; elixir expiry at 30–60 min scale wants a longer
   threshold — candidate producer reading the *native container*
   state is not available to Lua; shape TBD per plan §6). P3.
5. **Warrior Shield Block charges (Forever 2-charge)**: no count
   face (class bar has no label, `classes/warrior.lua:3015-3020`
   labels are debuff-bar labels; stance `COUNT_KEYS` is shaman-only
   `stance_icon.lua:109-112`). Aura-row button count text exists
   (`aura_icons.lua:1267`) — probe in-client whether it paints
   applications (§9). P3.

Explicitly not proposed: seal-absence alert (twist false-alarm),
Earth Shield (friendly-target, out of scope — reminders audit §4
boundary stands, `stance_icon.lua:104-108` comment concurs),
blessing-absence alerts (raid maintenance).

---

## 6. Forever vs Classic Era/Anniversary breakage flags (summary)

- **No finding requires a Classic behaviour change.** W-1, P-2,
  W-3(a), P-1(a)(b) are Forever-gated (aura module inert elsewhere
  `aura_icons.lua:85-86`; CTH/aura duplication exists only where
  aura rows paint).
- **All-family cosmetic fixes** (X-1 shadows, W-5 bank offset, S-5
  badge steps, P-3 shadow weight, W-6 icon): pixel changes on
  Anniversary too — intentional house-polish, flag at release notes.
- **Preset flips** (W-4 variant choice, S-2 rects): fresh-profile
  only via AceDB defaults; existing profiles keep saved values
  (house migration discipline). S-2 rects-OFF affects Classic
  fresh profiles equally — deliberate dedupe, not a Forever gate.
- **Branch-verified safe:** `C_Item.GetWeaponEnchantInfo` modern
  path Forever-only by probe absence on Anniversary (no namespaced
  string on `origin/classic_anniversary`; legacy global is its
  BuffFrame path — compat falls through to it, `compat.lua:2644-2692`); Water Shield
  id split (`stance_icon.lua:198-206`, 408510 Forever / 52127
  classic) correct on both branches; fonts `FRIZQT__`/`2002` present
  in both branches' `Blizzard_Fonts_Shared` (`Classic/Fonts.xml:5,8`;
  Forever `Mainline/Fonts.xml:5,12`). `WHITE8X8` texture path: zero
  Lua/XML references in either branch source (texture-file path, not
  branch-provable) — long-shipped in-tree (`bars.lua:190`), in-client
  probe carried (§9), failure mode is invisible spark, never error.
- **Guide/HUD Forever baking** untouched by any fix above; secret
  handling unchanged (no finder proposes Lua reads of restricted
  values; S-1 reuses compat's already-sanitized detail table).

---

## 7. Checked clean (do not re-open without new evidence)

- Warrior debuff-bar restack is a correct shared stack (Shield
  Block → Slam → debuffs, `classes/warrior.lua:3512-3515`) — initial
  same-anchor creation (`classes/warrior.lua:2964,2997`) is
  immediately restacked per frame; no overlap among class bars.
- Paladin CD-icon row hugs the bar when JotC hidden (anchor latch
  `classes/paladin.lua:3231-3242`) — no phantom gap.
- Stance shield count paints with secret re-guard
  (`stance_icon.lua:555-612`) — 228 reminders §4 gap closed.
- Shaman imbue alert never fakes absent: secret/unknown detail →
  `present=nil` → missing stays false (`compat.lua:2601-2610`,
  `classes/shaman.lua:947-965`).
- CTH/aura/Main icon texcoord trim uniform 0.07 (except Main zoom
  option); side-HUD spacing defaults both 3 px
  (`utility_hud.lua:1024`, `class_tools_hud.lua:947`).
- Dashboard W/P/S toggle coverage is broad (§1: warrior 21 toggle
  cards `dashboard.lua:2813-2833`, paladin 26 `dashboard.lua:2681-2708`,
  shaman 21 `dashboard.lua:2711-2749` incl. weave-family toggles;
  shaman weave sliders at `dashboard.lua:2875-2878`) — gaps are the
  systemic X-3 items only. Counts re-verified by entry census this
  lane.

## 8. UNVERIFIED — closing probes (in-client, Forever first)

1. W-1: Warrior Slam cast with ≥1 target debuff up — screenshot
   whether debuff icons cover the Slam fill/label at default
   geometry (`BAR_GAP=6`, defaults above).
2. P-2: ret twist success text vs debuff row overlap + draw order.
3. P-1(c): Forever combat with seal up — `/run` stance vs CTH vs
   seal-icon agreement under restriction; paladin scan name-nil?
4. S-1/§1 imbue: `/run print(C_Item.GetWeaponEnchantInfo(0))` with
   imbue up in combat (taint acceptance of `AllowedWhenUntainted`
   from addon scan context); NO IMBUE alert paint check.
5. W-2: desync + generic spark screenshot at crossing fraction.
6. Shield Block Forever applications count on aura-row button (§5.5).
7. `WHITE8X8` spark visibility on Forever (§6).
8. Maelstrom aura-row count: with MW stacks 1-5 up, does the
   native buff-row count paint (S-4)? Same session as probe 6.
9. Aura 16-cap crowding with full buff stack (plan §4 carried).

*Method: every claim above cites a verified in-tree `file:line` or a
named branch file; priors were treated as claims and re-checked.
Gate re-run by this lane (twice, identical): 67 steps / 1 failed
(`options_load_state` ROGUE checks, outside W/P/S scope) + luacheck
0/0 in 120 files; all W/P/S suites pass. No product code modified
by this lane — bench file only. WoW MCP not connected in this
session; Wow-ui-source ground truth via
`git -C /home/sam/wow-ui-source show origin/forever:...` and
`origin/classic_anniversary:...` (never `classic_era` for
Anniversary), as stated in the header.*
