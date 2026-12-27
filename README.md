<h1 style="text-align:center;">⚔️ <span style="color:#E03E2D;">**__SwedgeTimer 2__**</span> ⚔️</h1>

<p style="text-align:center;">**The Universal Swing Timer, Next-Action Guide & Cooldown HUD for World of Warcraft**  </p>
<p style="text-align:center;">_One single download — automatically optimized for every client flavor!_</p>

![hunter](https://media.forgecdn.net/attachments/2203/260/hunter-png.png)

<p style="text-align:center;">![Status](<https://img.shields.io/badge/Status-Feature Complete-brightgreen?style=for-the-badge>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-1.60.x Ready-blueviolet?style=for-the-badge>) ![Classic Support](<https://img.shields.io/badge/Classic-Era | SoD | TBC | Wrath-blue?style=for-the-badge>) ![License](https://img.shields.io/badge/License-MIT-orange?style=for-the-badge)</p>

---

## 🌟 Overview

<span style="color:#E03E2D;">****SwedgeTimer 2****</span> gives you frame-perfect combat timing and rotation guidance across all your characters. Designed for competitive raiders, levelers, and PvPers alike, SwedgeTimer combines cycle-accurate swing bars, dynamic Auto Shot tracking, an intelligent Next-Action priority engine, and an offline Practice Gym into a lightweight, plug-and-play addon.

No more separate downloads for Era, TBC, Wrath, or **WoW Forever** — SwedgeTimer automatically detects your client and loads the exact right engine, spell data, and priority rules on login!

SwedgeTimer provides dedicated, cycle-accurate rotation engines and real-time leveling support for **6 classes** across **16 distinct raid specializations and leveling paths**:

- **<span style="color:#F58CBA">Paladin</span>** (3 specs + leveling): Retribution, Holy Shock (Shockadin), Protection Tank
- **<span style="color:#C79C6E">Warrior</span>** (3 specs + leveling): Arms, Fury, Protection Tank
- **<span style="color:#ABD473">Hunter</span>** (2 specs + leveling): Melee Survival, Ranged Weave & Turret
- **<span style="color:#FFF569">Rogue</span>** (4 specs + leveling): Mutilate, Combat Daggers, Subtlety Hemorrhage, Combat Swords / Maces
- **<span style="color:#FF7D0A">Druid</span>** (3 specs + leveling): Feral Bear Tank, Feral Cat DPS, Balance (Moonkin)
- **<span style="color:#0070DE">Shaman</span>** (2 specs + leveling): 2H Enhancement DPS, Elemental Spell-Weaving

> [!NOTE]
> **Universal Flavor Dispatch**: SwedgeTimer automatically detects whether you're playing on WoW Forever, Era, SoD, TBC, or Wrath, loading the exact right engine, spell tables, and rotation models on login with zero manual configuration.

---

## 🌟 What's New in v2.3.5 (typing & quality)

> **A typing and tooling quality pass — no gameplay changes.** Waves 0–5 of the v2.3.5 quality plan are complete: canonical `ST` / `STNamespace` / `STApi` types in `main.lua` and `compat.lua`, typed `st.api.*` wrappers with secret-aware shapes verified against `wow-ui-source`, annotated pure engines/guides/state tables, all six class modules typed, and the UI/HUD/options/dashboard/main/diag layer annotated and warning-free (including all inline AceConfig callbacks and dashboard page builders). Current measurement: `wowlua_ls check .` **0 errors / 0 addon warnings** (one vendored LibGraph warning), type coverage **90.0%** (up from 68.7%), hints **5,474** (down from 12,885), `bash tests/run.sh` **67 steps / 0 failed**. Wave 5 long-tail typing and hint triage is complete; in-client behaviour is unchanged.

## 🚀 Previous Release — What's New in v2.3.4

> **<span style="color:#ffd700">Event-driven spell range, a working GCD probe, and a WoW Forever 1.60.2 pre-check!</span>** SwedgeTimer v2.3.4 adopts WoW Forever's `C_Spell.EnableSpellRangeCheck` + `SPELL_RANGE_CHECK_UPDATE` so the hunter range strip follows the client's own range edges instead of polling every frame, and the GCD probe self-heals: when the fixed dummy probe answers nothing, the addon adopts a real GCD-bearing hunter spell (Summon Hawk, Arcane Shot, Serpent Sting, Hunter's Mark, Multi-Shot - Auto Shot has no GCD), so the ranged bar's GCD swipe can actually arm and warn you before you clip. The Int guard now fails the build on any `Intl.*` call outside compat (Forever 1.60.2 tightened Intl argument secrecy), and the task was audited against `origin/forever` vs `origin/forever_ptr`: the SwingTimer API is unchanged. Offline verification: `bash tests/run.sh` **67 steps / 0 failed**, `wowlua_ls check .` clean for the addon.
> **In-client validation pending:** the Forever GCD swipe and the spell-range events are offline-verified only; one Forever session with `/st diag` (`probe=<id> src=`, `lgc_adopted=`, `lgc_on_gcd=`) remains the close.

## 🚀 Previous Release — What's New in v2.3.3

> **<span style="color:#ffd700">Hawk timers that survive combat, and a leaner aura stack!</span>** SwedgeTimer v2.3.3 fixes the two Summon Hawk guardian icons on the Main HUD: they are addon-tracked from the cast recorder, so both hawks keep their own countdowns while active instead of being repainted by the shared ability cooldown when WoW Forever hides cooldowns in combat. The separate flask/elixir long-buff aura row is removed - auras are for important short buffs, debuffs and procs only, and long maintains live on the class HUDs (Water Shield's duration moved to the shaman Class Tools row beside Lightning Shield; Righteous Fury now ships ON in the Class Tools row on every family (with a one-time migration for existing Forever profiles) and Feign Death stays on the Utility HUD). The third aura row no longer stacks above your bars and overlaps your character.
> **In-client validation pending:** the v2.3.3 behaviour change is offline-verified only; the Forever in-client pass (hawk timers through a fight, no third aura row on a flask) remains owed. Offline verification: `bash tests/run.sh` **67 steps / 0 failed**, with mutation proofs on every new pin.

## 🚀 Previous Release — What's New in v2.3.2

> **<span style="color:#ffd700">Deep-audit fixes: one owner per signal, dead settings wired or removed, and secret-safe hardening!</span>** SwedgeTimer v2.3.2 is the deep-audit wave. Ownership (one face per signal): **Water Shield's 600 s duration is now tracked in the shaman long-buff aura row** (the stance icon owns identity/count only, so the duration was shown nowhere), **Lightning Shield's charge count is owned only by the stance icon** (Class Tools stopped painting a duplicate), and **Summon Hawk now lives on the Main HUD as two per-guardian icons** (each guardian's own countdown - operator order; Rapid Fire and Bestial Wrath moved to the Utility cooldown HUD the same way). Configuration: four dead preset keys were fixed per wire-not-strip - warrior/rogue ranged `font_size` now carries over to the real `text_size` key (one-time migration), the consumer-less `bar_y_offset`/`has_class_options` were removed and the unreachable border disablers were removed, and the dashboard's Execute-phase and Rip-combo-point sliders now share the options panel's ranges. Hardening (Forever focus, no-op elsewhere): the hunter cast label fails closed on a secret identity, three unguarded frame-width reads go through `readable_width`, the shaman weave marker/clip ride the cast-start swing across a rollover, `swing_source` and `compat` use the throw-aware `api.is_secret` everywhere, `IsEventValid` probes are pcall-wrapped in `main`/`enemy_swing`, and HUD/rotation-text drag saves and the Forever GCD echo probe before comparing. Docs: stale comments corrected (diag spec receipt, hunter strip height, aura reserve constant). Offline verification: `bash tests/run.sh` **67 steps / 0 failed**, with mutation proofs on every new pin.
> **In-client validation pending:** every v2.3.2 behaviour change is offline-verified only; the Forever in-client pass (HUD ownership faces, tint defaults on a fresh profile, weave marker across a rollover) remains owed.

## 🚀 Previous Release — What's New in v2.3.1

> **<span style="color:#ffd700">Two-hawk tracking, aura bars inside the icon, one owner per signal, and icons without the text clutter!</span>** SwedgeTimer v2.3.1 is the operator-feedback wave: **Summon Hawk now shows two independent Utility icons** for BM hunters (one per active guardian, green then gold border, each with its own countdown — no more guessing when the first hawk drops); **aura duration bars moved inside the icon's bottom edge**, reclaiming up to 6 px of vertical band, and the rows no longer hop on the Auto Shot window; **long maintains have one owner** — Battle Shout and Lightning Shield durations live in the Class Tools row (the shield's countdown was shown nowhere on Forever), weapon poisons/imbues gained MH/OH Class Tools faces, and Sunder/shield-block deduped onto the aura rows; **the Orc Forever racial Shatter Curse** (spell 1299026, DB2-verified 180 s immunity) joins the Utility HUD and buff row; **warriors and rogues get a 5 px ranged auto-attack strip** by default; and the guides went icon-first — duplicate text surfaces removed (rogue NOW overlay, "Next action:" caption, paladin FILLER captions, druid form label, rotation-label spell names) while every formerly text-only prompt became a lit guide icon (rogue upkeep/openers/pops, druid Tiger's Fury/Berserk/Savage Roar/Faerie Fire/Innervate, warrior gladiator/battle-stance slots, hunter aimed/arcane/serpent gaps + the orphan raptor key fixed). POOL/HOLD/RIDE/WAIT advice and STOP/OOM/PULL/CANCEL imperatives stay as text — they are the things icons cannot say. Under the hood: the classic clock bias now seeds correctly after loading screens, the Forever swing engine re-reports readiness on every world entry (no more dead-engine sessions), classic swings open their bars on the swing itself instead of up to 50 ms later, and quarantined hooks get a fresh chance after each loading screen. **In-client validation pending:** all v2.3.1 in-client behaviour remains **UNCONFIRMED** (two-hawk faces, in-icon bar rendering, Shatter Curse icon/known-gate, 5 px strip on Throw/Shoot per family). Offline verification: `bash tests/run.sh` **67 steps / 0 failed**; evidence in `bench/swing_plus_shatter_2026-12-17.md`.


## 🚀 Previous Release — What's New in v2.3.0

> **<span style="color:#FFD700">WoW MCP audit fixes, a rotation-only Main HUD, and dashboard class icons!</span>** SwedgeTimer v2.3.0 is a focused audit-fix release driven by the newly adopted WoW MCP cross-client API index (per-flavor signatures and Blizzard's own UI source, no branch juggling): **the stance icon, cast-bar icons and proc-alert icons now paint on WoW Forever and Retail** — the modern clients return a numeric icon id where the resolvers demanded a string, so those icons stayed blank (classic string paths unaffected); **Hide Blizzard Swing Timer now actually applies the `showSwingTimer` CVar** through the new `api.SetCVar` compat wrapper (`C_CVar.SetCVar`), so Blizzard unregisters/re-shows its own swing timer instead of only being frame-hidden; and **item cooldowns read on Mists/Classic** again (rogue Tea/bandage, Utility HUD slots) via the documented `C_Container.GetItemCooldown` probe. Under the hood: `UnitAttackSpeed` exposes Forever's ranged third return, three compat probes gained sibling-style pcall hardening, practice icons go through `st.api` only, and the toc's dead `## OptDeps:` directive is now the recognised `## OptionalDeps:`. The same release's deeper Forever audit adds a talent-guarded **Summon Hawk count badge** in the buff row for BM hunters (0/1/2 hawks + soonest expiry at a glance — no client aura exists for it, so the badge rides the cast recorder), tracks newly DB2-verified Forever buffs and debuffs (Avenging Wrath, Survival Instincts, Enraged Regeneration, Horn of Lordaeron, Commanding Shout, Flanking Strike, landed Counterattack, Sunfire), plus long party buffs tracked in the Class Tools row where their countdowns stay readable (Blessings + greater blessings, Mark/Gift of the Wild, Thorns, Lightning Shield charges, Oath of Light, Commanding Shout), and polishes Forever execution (the power-bar driver now recovers from error bursts instead of dying for the session, combo repaints latched, probe/secret hardening throughout). The 2026-12-15 polish makes the **Main HUD rotation-only** — long class cooldowns such as Rapid Fire, Vanish, Shield Wall, Last Stand, Reckless Swings, Divine Favor and Elemental Mastery now live on the right **Utility HUD**, totems/shields on the left Class Tools clocks / stance icon, and durations on the aura rows (Death Mark stays Main-owned as a rotation finisher) — dedupes the remaining Forever Class Tools duration faces onto the aura rows, adds **verified class icons and per-ability icons** across the dashboard, and fixes the combo re-anchor, hunter cast/aura reserve clamp (6..40), and cast-bar secret-face inset. Classic clients keep their shipped faces.
> **In-client validation pending:** the v2.3.0 fixes are index-verified but **UNCONFIRMED** in client (first Forever/mainline session: glance at stance/cast/proc icons; `/run print(SetCVar, C_CVar and C_CVar.SetCVar)` closes the CVar runtime question). Offline verification: `bash tests/run.sh` **67 steps / 0 failed**.

## 🚀 Previous Release — What's New in v2.2.8

> **<span style="color:#FFD700">Completeness pass — combo points, consumables, spell-cost segment, pet reminder, live diagnostics & a What's New popup!</span>** SwedgeTimer v2.2.8 is the Forever-first quality wave: **Rogue and Druid combo points are now on by default** (three styles each — pips, segments, bar — secret-safe on WoW Forever); the **power bar previews spell cost** as a segment while you cast (plus queued Heroic Strike/Cleave/Maul), so the bar itself shows what the cast will consume; **consumables are tracked in the Utility HUD** (healing/DPS potions + healthstone, with their buff durations in the Buff/Proc row); hunters get a **pet-low MEND reminder** and **vertical duration bars on traps and totems**; aura icons **fade in** when they appear; the **dashboard is complete** (every shipped setting reachable and functional, section headers with descriptions, progress-bar sliders with numeric entry/wheel/reset, exit fade + reduced-motion toggle) with a **live, copyable Diagnostics pane**; and a **What's New popup greets you once per release** (`/st whatsnew` to reopen). Under the hood: Forever debuff bars deduped onto the aura rows, HUD core presets now match the actual rotation per spec, racials race-gated with Skyborne covered, a batch of DB2-verified Forever id fixes (Water Shield, Lacerate, serpent ranks, Expose Prey, Cutthroat), and tighter Forever detection that Retail can never trip. Defaults refreshed: swing spark **4px**, power bar **15px** (exact-match migration only touches profiles still on the old defaults).
> **In-client validation pending:** all v2.2.8 in-client behaviour on Forever/Camelot and classic clients is **UNCONFIRMED** (combo points, cost segment, pet badge, aura entry animations, dashboard animations and the What's New popup need their first Forever session; `/st diag` receipts are the probe surface). Offline verification: `bash tests/run.sh` **67 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 120 files**.

## 🚀 Previous Release — What's New in v2.2.7

> **<span style="color:#FFD700">LibAnimate Integration — Animated UI Foundation!</span>** SwedgeTimer v2.2.7 wires the newly vendored **LibAnimate** keyframe animation library into the addon load order and adds a guarded `ST:animate_frame` helper (nil-safe, anchor-checked, restore-on-finish) in `main.lua`, with the `/st` dashboard now fading in over 0.25 s on open as the first live use. This release is the foundation for upcoming polish (dashboard exit fade, practice popup and HUD transitions are queued in `bench/libanimate_audit_2026-12-11.md`). Also fixed: **Warrior Battle Shout now tracks its buff duration properly on WoW Forever** (latched 180 s shadow instead of a countdown that reset on every aura walk, plus secret-regime identity capture), and the warrior desync spark no longer jumps mid-swing — nor does the swing-bar spark on any class: fill and spark now move as one locked leading edge on WoW Forever (stamp re-anchors glide instead of teleporting, backdated new swings snap, pauses freeze cleanly). **Hunter Auto Shot bar now ships white** — opaque white fill on a 0.75-alpha solid backdrop (melee hands keep class colour), with a one-time exact-match migration that only rewrites shipped defaults and a new **Auto Shot Bar** settings section; the cast bar stays blue by default. **Heroic Strike was removed from the Warrior Main HUD** (no cooldown to track — its queued tint on the mainhand bar and its guide cue remain). **Bar polish on WoW Forever:** the swing completion flash now fires on the landed strike (continuous combat no longer supersedes it away), out-of-range dimming waits for a definitive sustained out-of-range read — no-target/unknown states and brief boundary flickers never dim — and `/st diag` reports GCD-underlay sink counters so Forever sink acceptance can be probed in a single session.
> **In-client validation pending:** all v2.2.7 in-client behaviour on Forever/Camelot and classic clients is **UNCONFIRMED** (LibAnimate load, dashboard fade, hunter spark feel, white Auto Shot bar, Warrior HUD changes, and the Forever GCD underlay sink, strike-land flash and dim stability to confirm first). Offline verification: `bash tests/run.sh` **64 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 114 files**, `wowlua_ls check .` **0 errors / 0 warnings across 52 files**.

## 🚀 Previous Release — What's New in v2.2.6

> **<span style="color:#FFD700">WoW Forever Audit, Bar Accuracy & Latest APL Refresh!</span>** SwedgeTimer v2.2.6 focuses on **WoW Forever (Camelot 1.60.1)** raid readiness (Era/TBC/Wrath maintained):

> - **Standalone `/st` Dashboard (`dashboard.lua`):** Typing `/st` now opens SwedgeTimer's **Neon Magenta & Electric Violet** dashboard (matching [Logo.png](file:///home/sam/SwedgeTimer/Logo.png)) with **7 tabs** (**Overview**, **Bars & Power**, **Theme & Colors**, **HUD & Auras**, **Class & Guide**, **Diagnostics**, **About**), hover tooltips on every control, full bar/text/GCD/deadzone/out-of-range settings, a **Live Swing Bar Preview** with RGBA color pickers and **Class Color** / **Deep Hunter Green (`#068F2F`)** quick-fill buttons, HUD frame locks, active-class-only **Class & Guide** settings, and one-click **All Settings** (`/st options`), **Design Mode**, and **Practice Gym** access.
> - **Unified Bar Sizing & Hunter Cast Stack:** Warrior/Rogue secondary ranged bars ship `15 px` while Hunter's primary ranged bar stays `20 px` (`14 px` thin melee stack), split Hunter `8 px` Auto Shot strip (`+2 px` taller) + stacked cast bar, `25 px` aura icons (`2 px` gap) with **3 px progress bars** under both Buff/Proc and Debuff rows, `2 px` white swing spark matching bar height, and **Forever 1.60.1 racials** across both Buff/Proc auras and the Utility HUD.
> - **Cleaner Class HUDs & 6-Column Utility Bar:** Right Utility HUD now displays **6 icons per row** before wrapping, Hunter's Trap bar holds traps only, `Summon Hawk` sits **leftmost** in the Hunter Utility HUD with a **3 px active glow** (`Hunter's Mark` removed), and `Explosive Trap` / `Innervate` / `Elemental Mastery` are de-bloated from Forever Core Main HUD presets.
> - **Bar Accuracy & 6-Zone Hunter Range:** Fixes Forever `swing_source` stop-timer rescheduling on haste/slow/weapon swaps, wires `PLAYER_SWING_RANGE_UPDATE` for instant melee/ranged bar swaps, normalizes Druid form IDs for leveling Cat Druids, and upgrades the Hunter range helper to 6 zones (Melee Green, Deadzone Red, 8.5 yd Weave Gold, Ranged Blue, 45 yd Sniper Shot Purple, OOR Grey) with raid/instance Scatter Shot support.
> - **Practice Timing & Forever APLs:** Grade-colored practice icon flashes (`S`/`A`/`B`/`C`/`D`/`F`) + Forever Sniper Shot drill, and December `wowsims/forever` rotation updates across all 6 classes — including **Elemental Shaman** and **Balance Druid** on Forever (`bench/audit_forever_2026-12-10.md`; target-count AoE & MCP-swap arms remain fail-closed skeletons pending in-game producers).
> **In-client validation pending:** all v2.2.6 in-client behaviour on Forever/Camelot and classic clients is **UNCONFIRMED**. Offline verification: `bash tests/run.sh` **64 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 114 files**.

### 🧭 Previous Release Highlights (v2.2.5)

> [!IMPORTANT]
> **<span style="color:#FFD700">WoW Forever Live Summon Hawk Tracker, Cleaner Main HUDs & All-Class Raid Polish!</span>** SwedgeTimer v2.2.5 adds a live 2-slot 18 s `Summon Hawk` tracker right inside the Hunter Forever Buff/Proc icon row and Left Class Tools HUD, removes redundant `Serpent Sting` (Hunter) and `Sunder Armor` (Warrior) clutter from the Forever Main HUD core presets, and rounds out missing Forever 1.60.1 buffs, debuffs, and utility cooldowns across all six classes.

### 🦅 Forever Summon Hawk Tracker & Main HUD De-Bloat (v2.2.5)

- 🦅 **Live 2-Hawk Guardian Tracker (`class_tools_hud.lua`, `aura_icons.lua`, `classes/hunter.lua`):** Tracks up to `2` active 18 s `Summon Hawk` casts (`1293241–1293527`) directly from `UNIT_SPELLCAST_SUCCEEDED` with soonest-expiring countdown, `1`/`2` stack badge, gold cap border at `2/2`, and lazy Hunter-only display right in the Forever Buff/Proc icon row plus live `hawk_active_count` guide input. *(Later moved: 2.3.2 put the two per-guardian icons on the Main HUD; 2.3.3 keeps their timers through combat.)*
- 🧹 **De-Bloated Forever Main HUD (`config_presets.lua`):** Removes zero-CD DoT/upkeep clutter (`Serpent Sting` on Hunter, `Sunder Armor` on Warrior) from `Forever Core` defaults since both are already tracked in the debuff row / Class Tools HUD.
- 🛡️ **All-6-Class Forever Buff, Proc & Debuff Audit (`aura_icons.lua`, `utility_hud.lua`):** Completes missing `wowsims/forever`-verified triggered buff, proc, and debuff IDs across all 6 classes (e.g., `Maelstrom Ready!` `408501` & `Improved Stormstrike` `1238931`, `Bloodthrill` `1282733` / `Gore Drinker` / `Victory Rush` proc / `Deep Wounds` Forever, `Infusion of Light` `437063` / all 6 `Echo` seals / `Shieldsworn` / `Vindication`, `Eclipse` / `Nature's Grace` / `Poised` / `Moonfire` / `Insect Swarm`, `Ghostly Strike` `1329326` / Forever poisons / `Improved Expose Armor`, and `Rapid Killing` / `Rapid Recuperation` / `Trickster's Dance` / `Expose Prey` / `Lacerating Strikes`), plus utility slots (`Victory Rush`, `Taunt`, `Intercept`, `Repentance`, `Totemic Recall`, `Earthbind Totem`, `Growl`, `Kidney Shot`, `Gouge`).
- 🔍 **Zero warnings repo-wide:** `wowlua_ls check .` passes with **0 errors / 0 warnings**, and `luacheck .` passes with **0 warnings / 0 errors**.

> [!NOTE]
> **In-client validation pending:** all v2.2.5 in-client behaviour on Forever/Camelot and classic clients is **UNCONFIRMED**. Offline verification: `bash tests/run.sh` **63 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 112 files**, `wowlua_ls check .` **0 errors / 0 warnings across 51 files**.

### 🧭 Previous Release Highlights (v2.2.4)

- ➡️ **Right-Side Utility Cooldown HUD (`utility_hud.lua`):** Compact movable icon grid to the right of your swing/cast bars tracking defensive, interrupt, movement, and burst cooldowns per class, with unlearned spell auto-hide, Classic numeric cooldowns, and Forever secret-safe duration-object swipes.
- ⬅️ **Left-Side Class Tools / Trap / Totem HUD (`class_tools_hud.lua`):** Clean movable icon group on the left side slightly above the range/cast bar tailored to every class:
  - **Shaman:** Live 4-slot elemental Totem HUD (Fire / Earth / Water / Air) via `GetTotemInfo` + Forever secret-safe `GetTotemDuration`.
  - **Hunter:** Traps (with 60 s placed-trap timer), Hunter's Mark, and the Summon Hawk tracker (now on the Main HUD, 2.3.2/2.3.3).
  - **Warrior / Paladin / Druid / Rogue:** Dedicated shouts/debuffs, seals/Righteous Fury, Feral/base Faerie Fire + upkeep buffs, and Slice and Dice / Expose Armor / Feint / Distract.
- 🧹 **Cleaner Forever Main HUD:** De-bloats the Forever `core` preset by keeping utility, traps, totems, shouts, and seals on the side HUDs while keeping `Forever Full + Trinkets` and all Classic presets unchanged.

### 🏹 Forever Hunter Accuracy & Raid-Prep Updates (v2.2.4)

- 🎯 **Non-clipping Aimed Shot & Auto Shot accuracy:** Adds a `forever-source` Auto Shot ranged fallback, removes false clip penalties / red clip-zone tint for Forever Aimed Shot and Sniper Shot, ignores Forever `<= 1.51 s` GCD echoes on cooldown re-anchors, and adds secret-safe cast-bar timing via `UnitCastingDuration`.
- 🦅 **Expanded Forever buffs & debuffs (`aura_icons.lua`):** Adds Summon Hawk R1–R4, Immolation/Explosive Trap Effect DoTs, Wyvern/Viper/Scorpid Stings, Druid Berserk (`417141`), Rogue Death Mark / Shank / Garrote / Deadly Poison, Paladin Templar's Bulwark / Infusion of Light / Judgement of Justice, Shaman Molten Blast & 8 s Stormstrike swipe, and Warrior raid debuffs.
- 🔋 **Power Bar ranged fallback (`power_bar.lua`):** Anchors cleanly under the ranged bar when melee bars are disabled.
- 🔍 **Zero warnings repo-wide:** `wowlua_ls check .` passes with **0 errors / 0 warnings**, and `luacheck .` passes with **0 warnings / 0 errors**.

> [!NOTE]
> **In-client validation pending:** all v2.2.4 in-client behaviour on Forever/Camelot and classic clients is **UNCONFIRMED**. Offline verification: `bash tests/run.sh` **63 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 112 files**, `wowlua_ls check .` **0 errors / 0 warnings across 51 files**.

---

## 🎮 Supported Clients

| Client / Server | Interface | Swing Timer Engine | Special Features |
| :--- | :--- | :--- | :--- |
| **<span style="color:#FFD700">WoW Forever</span>** (Camelot) | `16001` | **<span style="color:#00FF00">● LIVE</span>** | Native swing engine, full 6-class Forever APL rotations, 2H Shaman, Melee Hunter, Tank rotations & leveling fallbacks |
| **<span style="color:#FFD700">Classic Era & SoD</span>** | `11509` | **<span style="color:#00FF00">● LIVE</span>** | Classic combat engine, Season of Discovery runes, Exodin & Shockadin builds, Hunter melee stack |
| **<span style="color:#FFD700">TBC Anniversary</span>** | `20506` | **<span style="color:#00FF00">● LIVE</span>** | Dedicated Paladin Seal-Twisting window, Hunter Auto Shot clipping bar, Windfury sync, Protection Paladin/Warrior & Feral Bear tank engines |
| **<span style="color:#FFD700">WotLK Titanforge</span>** | `38002` | **<span style="color:#00FF00">● LIVE</span>** | High-precision FCFS next-action rotation, Wrath utility band, rank consolidation |
| **<span style="color:#AAAAAA">Retail / Midnight</span>** | `12.1.x` | **<span style="color:#888888">○ UI Only</span>** | Cooldown HUD, layout designer, range checking & options active (swing bars static by design) |
| **<span style="color:#AAAAAA">Cataclysm / Mists</span>** | `40402` / `50500` | **<span style="color:#888888">○ UI Only</span>** | Cooldown HUD, design mode & options interface active |

> [!TIP]
> Playing on **WoW Forever**? SwedgeTimer connects directly to the client's native `C_SwingTimer` engine and `PLAYER_SWING` events for frame-accurate timing without combat log delay!

---

## ✨ Features You'll Love

### ⏱️ Cycle-Accurate Swing & Shot Timers

- **Main Hand & Off Hand**: Watch your weapon attacks glide across crisp, responsive bars with custom animated leading sparks and completion pulse flashes.
- **Ranged & Auto Shot**: Hunters see the exact windup, release, and red clipping zone so you never clip an Auto Shot again!
- **Dynamic Hand Hiding**: Off Hand and Ranged bars only show when you actually attack or arm a shot, keeping your screen uncluttered.
- **Hunter Melee Stack**: Automatically pins your thin melee bars directly underneath your ranged bar at identical width.

> [!TIP]
> **Hunter Auto Shot Mastery**: The <span style="color:#FF4500">solid red endzone</span> indicates the unshootable clip window. Wait for the <span style="color:#00FF00">green release phase</span> before moving or queueing spells to maximize your DPS.

### 🔋 Universal Primary Resource Bar

- Seamlessly tracks **Mana**, **Rage**, **Energy**, or **Focus** right below your weapon swings.
- Built-in energy tick tracking for **<span style="color:#FFF569">Rogues</span>** and **<span style="color:#FF7D0A">Druids</span>** in Cat Form so you can time your bursts with incoming energy ticks.
- **Spell Cost Segment (v2.2.8)**: while you cast, the power bar itself shows how much resource the cast will consume as a distinct segment of the fill (queued Heroic Strike / Cleave / Maul preview too) — no numbers to read, just watch the segment. Toggle it in Bars & Power.

### 🎯 Intelligent Next-Action Rotation Guide

- Real-time icon prompt showing you the exact best spell to cast next, calibrated directly from official simulation priority models.
- **Center-Screen Proc Alerts (v2.2.8)**: reactive procs (Overpower, Riposte, Counterattack) and action-needed warnings (Mend/Summon/Revive Pet, missing weapon enchants) alert big above your character — never miss a 5-second window again. Draggable in Design Mode, entry pulse, optional sound.
- **Dynamic Leveling Progression**: Works seamlessly from **Level 1 to 70**! As you learn new spells and talents, SwedgeTimer automatically detects them and smoothly updates your rotation in real time without needing a `/reload`.
- **Leveling Fallbacks**: Missing late-game talents? SwedgeTimer automatically falls back to baseline leveling abilities (Rend, Heroic Strike, Claw, Sinister Strike, baseline Holy Strike, totems, and shocks).

> [!NOTE]
> **<span style="color:#00FF00">Zero Reloads Needed</span>**: Visiting a class trainer? As soon as you purchase a new spell rank or allocate talent points, SwedgeTimer immediately recognizes it and updates your rotation on the very next frame tick!

### 🛡️ Full Tanking Support on <span style="color:#FFD700">WoW Forever</span> & <span style="color:#00BFFF">TBC Anniversary</span>

- Dedicated **<span style="color:#F58CBA">Protection Paladin</span>**, **<span style="color:#C79C6E">Protection Warrior</span>**, and **<span style="color:#FF7D0A">Feral Bear Tank</span>** rotation modes with defensive health triggers (Shield Wall, Last Stand, Barkskin, Frenzied Regeneration) and threat builders (Shield Slam, Primal Bite, Lacerate, Revenge).

> [!IMPORTANT]
> **Auto-Shield & Form Detection**: Equipping a shield or shifting into Bear Form automatically switches the guide to your class's dedicated tanking priority list without requiring manual menu toggles.

### 🥋 In-Game Practice Gym (`/st practice`)

- Step into the practice gym to rehearse your rotation, swing timing, and seal twists offline without wasting raid buffs or consumables!
- Features interactive scrolling timelines, mastery tiers (<span style="color:#CD7F32">Bronze</span> → <span style="color:#C0C0C0">Silver</span> → <span style="color:#FFD700">Gold</span> → <span style="color:#00FFFF">Platinum</span>), and graded performance scores!

---

## ⚔️ Class Rotations & Specializations

### 🛡️ **<span style="color:#F58CBA">Paladin</span>**

- **Retribution**: Immediate `Judgement` on cooldown → `Hammer of Wrath` execute → `Holy Strike` weaving (filling empty globals between judgements) → `Seal of Command` / `Seal of Righteousness` upkeep → `Consecration` & `Exorcism` mana-managed fillers.
- **Holy Shock (Shockadin)**: `Judgement` → `Consecration` → Seal upkeep → `Holy Strike` → `Divine Favor` + `Holy Shock` burst → `Hammer of Wrath` → `Exorcism`.
- **Protection (Tank)**: `Righteous Fury` upkeep → `Judgement` → `Seal of Fury` (or `Seal of Righteousness`) → `Consecration` → `Holy Shock` → `Holy Shield` → `Holy Strike` → `Exorcism`.
- **Leveling**: Smooth Level 1–60 progression using Seal of Righteousness, Judgement, baseline Holy Strike (Level 6), Consecration (Level 20), and Exorcism (Level 24).
- **TBC Seal-Twisting**: Dedicated seal-twist window band with live attempt and success detection!

> [!TIP]
> **Holy Strike Weaving**: Paladins on WoW Forever learn Holy Strike at level 6. SwedgeTimer prompts Holy Strike to fill empty global cooldowns while Judgement is on cooldown, delivering maximum DPS without clipping swing timers.

### ⚔️ **<span style="color:#C79C6E">Warrior</span>**

- **Arms**: `Overpower` on Bloodthrill procs and dodges (only 5 rage!) → `Mortal Strike` → `Whirlwind` → `Slam` → `Rend` upkeep → `Execute` burn phase → `Cleave` (multi-target) & `Heroic Strike` rage dump (90+ rage).
- **Fury**: `Whirlwind` on AoE → `Overpower` weaving on Bloodthrill procs (5–73 rage) → `Execute` phase → `Bloodthirst` → `Heroic Strike` queueing → `Rend` weaving & `Hamstring` utility.
- **Protection (Tank)**: Emergency defensives (`Shield Wall` at <= 35% HP, `Last Stand` at <= 40% HP) → `Shield Block` uptime → `Shield Slam` → Fury-Prot `Bloodthirst` & Arms-Prot `Mortal Strike` → `Revenge` procs → `Sunder Armor` 5-stack upkeep → `Thunder Clap` & `Demoralizing Shout` → `Cleave` / `Heroic Strike`.
- **Leveling**: High-priority Overpower procs, Execute, Rend bleed upkeep, Sunder Armor, and Heroic Strike rage dumping.

### 🏹 **<span style="color:#ABD473">Hunter</span>**

- **Melee Survival**: Gated on the **`Strider Kick`** talent → `Raptor Strike` → `Hunter's Mark` → `Mongoose Bite` (on dodge) → `Strider Kick` → `Immolation Trap` → `Summon Hawk` → `Wing Clip` → gap closers while moving into melee.
- **Ranged Weave & Turret**: Auto Shot clipping management → `Hunter's Mark` → `Serpent Sting` → `Arcane Shot` → `Multi-Shot` → `Aimed Shot` → **`Sniper Shot`** (4s heavy cast) → **`Summon Hawk`**. In melee range, immediately weaves `Raptor Strike`, `Strider Kick`, `Mongoose Bite`, and `Immolation Trap`.
- **Leveling**: Adaptable Level 1–19 baseline rotation smoothly evolving from Raptor Strike and Serpent Sting up to full ranged turret and trap utility.
- **Pet Care & Traps (v2.2.8)**: a **MEND badge** reminds you when your pet's health drops to the threshold (50% by default, slider in the dashboard — it only ever shows when the pet is actually low), a **FEED badge** when your pet is unhappy, an **ammo count** that glows when arrows run low, and placed traps carry a **vertical duration bar** that starts full and drains as the trap expires. The urgent versions (pet at/below 20%, missing, dead) also alert center-screen.

> [!NOTE]
> **Survival Melee Mode**: The melee rotation is strictly gated on having learned the **Strider Kick** talent (or manually enabling it in `/st`), ensuring ranged hunters are never erroneously prompted for melee abilities just for standing close.

### 🗡️ **<span style="color:#FFF569">Rogue</span>**

- **Mutilate (Assassination / Combat)**: 2-Combo-Point builder `Mutilate` → `Slice and Dice` 100% uptime → `Venom` / `Rupture` → `Eviscerate` at 4–5 Combo Points.
- **Combat Daggers**: Positional `Backstab` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Subtlety**: Low-cost `Hemorrhage` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Combat Swords / Maces**: `Sinister Strike` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Defense & Utility**: `Riposte` on parry (only 10 energy!) and `Expose Armor` maintenance.
- **Leveling**: Reliable Sinister Strike, Slice and Dice, Eviscerate, and Riposte progression.
- **Combo Points (v2.2.8)**: on-by-default combo-point display in three styles (pips, segments, or bar — pick in Class & Guide). On WoW Forever the default **segments** style stays accurate in combat even when the client hides the raw count from addons.

### 🐾 **<span style="color:#FF7D0A">Druid</span>**

- **Feral Bear (Tank)**: Emergency defensives (`Barkskin` at <= 40% HP, `Frenzied Regeneration` at <= 35% HP) → `Enrage` rage generation → `Faerie Fire (Feral)` → `Demoralizing Roar` → **`Primal Bite`** on cooldown → **`Lacerate`** 5-stack building and upkeep → `Swipe` on AoE → `Maul` queueing.
- **Feral Cat (DPS)**: Prowl `Ravage` opener → `Faerie Fire (Feral)` → Clearcasting proc `Shred` priority → 5-Combo-Point `Rip` bleed upkeep → `Ferocious Bite` finisher → `Tiger's Fury` damage buff → `Rake` bleed upkeep → `Shred` (behind target) or `Claw` builder.
- **Combo Points (v2.2.8)**: Cat Form combo points now shown by default in three styles (pips/segments/bar, Class & Guide settings) — same secret-safe segments default as Rogue.
- **Leveling**: Seamless shapeshifting progression covering Caster Wrath/Moonfire (Levels 1–9), Bear Maul/Enrage (Level 10+), and Cat Claw/Rip (Level 20+).

### ⚡ **<span style="color:#0070DE">Shaman</span>**

- **2H Enhancement**: Built purely for 2-Handed weapon combat (**no Dual Wield, no Lava Lash**) → `Flame Shock` debuff upkeep → `Stormstrike` on cooldown → 5-stack Maelstrom Weapon instant **`Lightning Bolt`** weave → `Earth Shock` → `Fire Nova` → Totem upkeep (Strength of Earth, Windfury/Grace of Air, Mana Spring, Searing Totem) → `Water Shield` / `Lightning Shield`.
- **Leveling**: Rockbiter / Flametongue weapon imbues → Lightning Shield upkeep → Flame Shock dot → Earth Shock burst → Searing Totem → Lightning Bolt finisher.
- **Totem Timers (v2.2.8)**: totem slots carry a **vertical duration bar** that starts full when the totem drops and drains as it expires — refresh timing at a glance.
- **Cast Bar (v2.2.8)**: Lightning Bolt / Chain Lightning get a proper cast bar (icon, name, progress) so weave timing is exact; the power bar's cost segment shows the mana the cast will consume.

> [!IMPORTANT]
> **Verified 2H Enhancement Mechanics**: On WoW Forever, Enhancement Shamans wield powerful Two-Handed weapons (**no Dual Wield, no Lava Lash**). SwedgeTimer models the exact 2H rotation with 5-stack Maelstrom Weapon instant Lightning Bolt weaves and totem maintenance.

---

## ⌨️ Slash Commands

| Command | Description |
| :--- | :--- |
| <span style="color:#FFD700">`/st`</span> | Opens the main configuration panel (bars, colors, sizing, fonts, layout). |
| <span style="color:#FFD700">`/st design`</span> | Toggles **Design Mode** — click and drag bars, HUD, and text anywhere on your screen! |
| <span style="color:#FFD700">`/st practice`</span> | Opens the **Practice Gym** to train your rotation on an interactive timeline. |
| <span style="color:#FFD700">`/st diag`</span> | Runs a live **Diagnostic Audit** in chat, verifying spellbook detection and engine health. (The dashboard **Diagnostics** tab shows the same report live — copy it with select-all + Ctrl+C.) |
| <span style="color:#FFD700">`/st whatsnew`</span> | Reopens the **What's New** popup with the latest release changes (also shown automatically once after updating). |

> [!TIP]
> Type `/st design` to unlock all frames, bars, and icons for easy drag-and-drop repositioning anywhere on your screen! Type `/st design` again when finished to lock everything in place.

---

## 📦 Installation

### Option 1: CurseForge App (Recommended)

1. Open the **CurseForge App**.
2. Search for [**<span style="color:#FF8000">SwedgeTimer</span>**](https://www.curseforge.com).
3. Click **Install**. The app will handle automatic updates!

### Option 2: Manual Install

1. Download the latest `.zip` release.
2. Extract the `SwedgeTimer` folder into your World of Warcraft AddOns directory:
   - **WoW Forever**: `World of Warcraft/Interface/AddOns/SwedgeTimer`
   - **Classic Era / SoD**: `World of Warcraft/_classic_era_/Interface/AddOns/SwedgeTimer`
   - **TBC Anniversary**: `World of Warcraft/_classic_/Interface/AddOns/SwedgeTimer`
   - **WotLK Titanforge**: `World of Warcraft/_classic_/Interface/AddOns/SwedgeTimer`
   - **Retail**: `World of Warcraft/_retail_/Interface/AddOns/SwedgeTimer`
3. Launch World of Warcraft. The addon ships one `SwedgeTimer.toc` that advertises every supported client, so there is no flavor file to pick.

> [!NOTE]
> **One TOC for every client (v2.1.8+):** the old per-flavor `.toc` files are gone. `SwedgeTimer.toc` lists `## Interface: 11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001`; the client picks its engine at runtime, and the classic swing library is gated off on Forever/Retail/Cata/Mists by `swing_lib_gate.lua` (so it is listed once, never duplicated per flavor).

---

## 🎨 Themes & Customization

Pick from ready-made visual presets under `/st` → **Bar Appearance**:

- **Midnight Velvet**: Modern dark aesthetic with refined contrasting borders.
- **Clean Glassmorphic**: Frosted glass translucent design with luminous accent lines.
- **Minimalist / ElvUI**: Ultra-thin flat borders tailored for minimalist UI suites.
- **Classic Retro**: Nostalgic Blizzard classic interface styling.

*All swing bars automatically inherit your character's official raid class color by default!*

---

## 📜 Credits & License

- **Paladin Seal-Twisting Research**: Credit to `forktale` ([SwedgeTimer TBC Anniversary Update](https://www.curseforge.com/wow/addons/swedgetimer-tbc-anniversary-update)).
- **Simulation Models**: Action Priority Lists and rotations powered by the [wowsims](https://github.com/wowsims) project ([<span style="color:#1E90FF">wowsims.com</span>](https://www.wowsims.com)).
- **Original Author**: `Swedge`; maintained by `AcidBomb`.
- **License**: MIT — see [LICENSE](LICENSE).
