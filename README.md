<h1 style="text-align:center;">⚔️ <span style="color:#E03E2D;">**__SwedgeTimer 2__**</span> ⚔️</h1>

<p style="text-align:center;">**The Universal Swing Timer, Next-Action Guide & Cooldown HUD for World of Warcraft**  </p>
<p style="text-align:center;">_One single download — automatically optimized for every client flavor!_</p>

![hunter](https://media.forgecdn.net/attachments/2203/260/hunter-png.png)

<p style="text-align:center;">![Status](<https://img.shields.io/badge/Status-Feature Complete-brightgreen?style=for-the-badge>) ![WoW Forever](<https://img.shields.io/badge/WoW Forever-1.60.1 Ready-blueviolet?style=for-the-badge>) ![Classic Support](<https://img.shields.io/badge/Classic-Era | SoD | TBC | Wrath-blue?style=for-the-badge>) ![License](https://img.shields.io/badge/License-GPLv3-orange?style=for-the-badge)</p>

---

## 🌟 Overview

<span style="color:#E03E2D;">****SwedgeTimer 2****</span> gives you frame-perfect combat timing and rotation guidance across all your characters. Designed for competitive raiders, levelers, and PvPers alike, SwedgeTimer combines cycle-accurate swing bars, dynamic Auto Shot tracking, an intelligent Next-Action priority engine, and an offline Practice Gym into a lightweight, plug-and-play addon.

No more separate downloads for Era, TBC, Wrath, or **WoW Forever** — SwedgeTimer automatically detects your client and loads the exact right engine, spell data, and priority rules on login!

SwedgeTimer provides dedicated, cycle-accurate rotation engines and real-time leveling support for **6 classes** across **16 distinct raid specializations and leveling paths**:

- **<span style="color:#F58CBA">Paladin</span>** (3 specs + leveling): Retribution, Holy Shock (Shockadin), Protection Tank
- **<span style="color:#C79C6E">Warrior</span>** (3 specs + leveling): Arms, Fury, Protection Tank
- **<span style="color:#ABD473">Hunter</span>** (2 specs + leveling): Melee Survival, Ranged Weave & Turret
- **<span style="color:#FFF569">Rogue</span>** (4 specs + leveling): Mutilate, Combat Daggers, Subtlety Hemorrhage, Combat Swords / Maces
- **<span style="color:#FF7D0A">Druid</span>** (2 specs + leveling): Feral Bear Tank, Feral Cat DPS
- **<span style="color:#0070DE">Shaman</span>** (2 specs + leveling): 2H Enhancement DPS, Elemental Spell-Weaving

> [!NOTE]
> **Universal Flavor Dispatch**: SwedgeTimer automatically detects whether you're playing on WoW Forever, Era, SoD, TBC, or Wrath, loading the exact right engine, spell tables, and rotation models on login with zero manual configuration.

---

## 🚀 What's New in v2.2.4

> [!IMPORTANT]
> **<span style="color:#FFD700">WoW Forever Raid Prep, Dedicated Left/Right Side HUDs, Aimed Shot / Auto Shot Accuracy & Zero Analyzer Warnings!</span>** SwedgeTimer v2.2.4 separates utility cooldowns and per-class tools/traps/totems into clean movable left/right side HUDs, fixes Forever Hunter Auto Shot firing alongside non-clipping Aimed Shot/Sniper Shot casts, expands Forever raid buffs/debuffs across all six classes, and clears every `wowlua_ls` and `luacheck` warning across the entire repo.

### 🧭 Separate Side HUDs & Main HUD De-Bloat (v2.2.4)

- ➡️ **Right-Side Utility Cooldown HUD (`utility_hud.lua`):** Compact movable icon grid to the right of your swing/cast bars tracking defensive, interrupt, movement, and burst cooldowns per class, with unlearned spell auto-hide, Classic numeric cooldowns, and Forever secret-safe duration-object swipes.
- ⬅️ **Left-Side Class Tools / Trap / Totem HUD (`class_tools_hud.lua`):** Clean movable icon group on the left side slightly above the range/cast bar tailored to every class:
  - **Shaman:** Live 4-slot elemental Totem HUD (Fire / Earth / Water / Air) via `GetTotemInfo` + Forever secret-safe `GetTotemDuration`.
  - **Hunter:** Traps (with 60 s placed-trap timer), Summon Hawk tracker, and Hunter's Mark.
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

## 📜 Previous Release (v2.2.3)

> [!IMPORTANT]
> **<span style="color:#FFD700">Class-Coloured Full-Opacity Bars, Practice On Your Own Keys & a Clean Analyzer!</span>** SwedgeTimer v2.2.3 paints every swing hand in your class colour at full alpha, makes practice detect the abilities you actually press by reading your action-bar keybinds, and clears the analyzer across the whole addon. In-client validation is **pending** — the offline gate is green, but no in-client pass is recorded yet.

### 🎨 Class Colour, Full Opacity (v2.2.3)

- 🌈 **Every hand, your class colour, alpha 1:** the mainhand, offhand and ranged bars all default to your class colour at full opacity. Previously the melee bars were class-coloured at 90 %, the off hands were teal, the caster wands violet and the rogue/warrior ranged bars dark red.
- 🔁 **One-time migration:** an existing profile moves to the new look automatically, but only a colour that exactly matches a previously shipped default is rewritten — a colour you picked yourself is never touched.

### ⌨️ Practice Reads Your Real Keybinds (v2.2.3)

- 🎯 **Your keys, detected:** practice resolves each rotation ability to the key you actually press by reading your action bars through Blizzard's own action-button data (`GetActionInfo` + `GetBindingKey`), so the panel icons show your real bindings and pressing them grades the attempt.
- 🧩 **Nothing to set up:** abilities that are not on a bar keep their old default (or stay click-only), macros and items are left alone, and a manual capture still overrides any key for the session.

### 🧩 Forever HUD Presets (v2.2.3)

- 🎛️ **Layout templates that actually work on Forever:** the HUD's "Layout template" select now offers three Forever presets — **Forever Core** (exactly the abilities the Forever rotation can call for), **Forever Full + Trinkets** (every icon) and **Forever Minimal** (the first five core icons). Each one toggles every Forever slot explicitly, so picking it hides the rest instead of leaving a stale icon. The classic presets are untouched on the classic clients.

### 🔍 Analyzer Clean (v2.2.3)

- 🧹 **Zero warnings, per file:** every module now reports clean `wowlua_ls` diagnostics. The fixes are real declarations, not silencers — the glow library type is declared where it is used, the addon-object contract is declared per file and once for the whole project, optional client globals are read through `_G`, and the deprecated item-icon global now goes through compat.
- 📉 **Repo-wide gate:** the whole-project `wowlua_ls check .` dropped from 341 warnings to 56, and every remaining one is a recorded analyzer narrowing limit (a guard the whole-project pass cannot see through), not a live defect.

### 🛡️ Correctness (v2.2.3)

- 🔒 **Forever Execute / Hammer of Wrath cues are secret-safe:** the two glow cues now probe restricted health readings with `canaccessvalue` and stay dark on an unreadable pair instead of raising.
- 🐻 **Druid name path fixed:** four abilities (Lacerate, Swipe, Demoralizing Roar, Frenzied Regeneration) were read through undefined name constants; they are declared now, so name-resolving clients issue real name queries.
- 🧰 **Small cleanups:** removed a shadowed `api` local and dead cast-zone aliases in the hunter modules, and the swing-library gate release reaches the LibStub registry through `rawget`.

> [!NOTE]
> **In-client validation pending:** all v2.2.3 in-client behaviour on Forever/Camelot and the classic clients is **UNCONFIRMED**. Offline verification: `bash tests/run.sh` **61 steps / 0 failed**, `luacheck .` **0 warnings / 0 errors in 108 files**, per-file `wowlua_ls` **0 warnings**, repo-wide `wowlua_ls check .` **56 warnings / 0 errors**.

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

### 🎯 Intelligent Next-Action Rotation Guide

- Real-time icon prompt showing you the exact best spell to cast next, calibrated directly from official simulation priority models.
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

> [!NOTE]
> **Survival Melee Mode**: The melee rotation is strictly gated on having learned the **Strider Kick** talent (or manually enabling it in `/st`), ensuring ranged hunters are never erroneously prompted for melee abilities just for standing close.

### 🗡️ **<span style="color:#FFF569">Rogue</span>**

- **Mutilate (Assassination / Combat)**: 2-Combo-Point builder `Mutilate` → `Slice and Dice` 100% uptime → `Venom` / `Rupture` → `Eviscerate` at 4–5 Combo Points.
- **Combat Daggers**: Positional `Backstab` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Subtlety**: Low-cost `Hemorrhage` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Combat Swords / Maces**: `Sinister Strike` builder → `Slice and Dice` → `Rupture` / `Eviscerate`.
- **Defense & Utility**: `Riposte` on parry (only 10 energy!) and `Expose Armor` maintenance.
- **Leveling**: Reliable Sinister Strike, Slice and Dice, Eviscerate, and Riposte progression.

### 🐾 **<span style="color:#FF7D0A">Druid</span>**

- **Feral Bear (Tank)**: Emergency defensives (`Barkskin` at <= 40% HP, `Frenzied Regeneration` at <= 35% HP) → `Enrage` rage generation → `Faerie Fire (Feral)` → `Demoralizing Roar` → **`Primal Bite`** on cooldown → **`Lacerate`** 5-stack building and upkeep → `Swipe` on AoE → `Maul` queueing.
- **Feral Cat (DPS)**: Prowl `Ravage` opener → `Faerie Fire (Feral)` → Clearcasting proc `Shred` priority → 5-Combo-Point `Rip` bleed upkeep → `Ferocious Bite` finisher → `Tiger's Fury` damage buff → `Rake` bleed upkeep → `Shred` (behind target) or `Claw` builder.
- **Leveling**: Seamless shapeshifting progression covering Caster Wrath/Moonfire (Levels 1–9), Bear Maul/Enrage (Level 10+), and Cat Claw/Rip (Level 20+).

### ⚡ **<span style="color:#0070DE">Shaman</span>**

- **2H Enhancement**: Built purely for 2-Handed weapon combat (**no Dual Wield, no Lava Lash**) → `Flame Shock` debuff upkeep → `Stormstrike` on cooldown → 5-stack Maelstrom Weapon instant **`Lightning Bolt`** weave → `Earth Shock` → `Fire Nova` → Totem upkeep (Strength of Earth, Windfury/Grace of Air, Mana Spring, Searing Totem) → `Water Shield` / `Lightning Shield`.
- **Leveling**: Rockbiter / Flametongue weapon imbues → Lightning Shield upkeep → Flame Shock dot → Earth Shock burst → Searing Totem → Lightning Bolt finisher.

> [!IMPORTANT]
> **Verified 2H Enhancement Mechanics**: On WoW Forever, Enhancement Shamans wield powerful Two-Handed weapons (**no Dual Wield, no Lava Lash**). SwedgeTimer models the exact 2H rotation with 5-stack Maelstrom Weapon instant Lightning Bolt weaves and totem maintenance.

---

## ⌨️ Slash Commands

| Command | Description |
| :--- | :--- |
| <span style="color:#FFD700">`/st`</span> | Opens the main configuration panel (bars, colors, sizing, fonts, layout). |
| <span style="color:#FFD700">`/st design`</span> | Toggles **Design Mode** — click and drag bars, HUD, and text anywhere on your screen! |
| <span style="color:#FFD700">`/st practice`</span> | Opens the **Practice Gym** to train your rotation on an interactive timeline. |
| <span style="color:#FFD700">`/st diag`</span> | Runs a live **Diagnostic Audit** in chat, verifying spellbook detection and engine health. |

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
