# **SwedgeTimer 2 — WoW: Forever (Patch 1.60.1) AI Coding Assistant Specification**

**Document Purpose:** Authoritative technical specification and class-mechanics blueprint for upgrading **SwedgeTimer 2** (`ssdeanx/SwedgeTimer`) on *World of Warcraft: Forever* (Live Build `1.60.1.71346`, Interface `16001`, Project `WOW_PROJECT_CAMELOT = 18`). Designed to be supplied directly to an AI coding assistant alongside the SwedgeTimer 2 repository.

**Meta Currency:** Reflects Phase 1 Raid Launch (December 9–10, 2026: *The Barrow Deeps* \[10-man\], *Hyjal Summit* \[20-man\], *Onyxia's Lair* \[40-man\]) plus the December 1, December 4, and December 7, 2026 server-side hotfix waves.

# **1\. Hard Engineering Constraints (Instructions for AI Coding Assistants)**

Before modifying any Lua file in SwedgeTimer 2, obey these non-negotiable rules for Interface `16001`:

* **Forever Runs the Retail 12.1.5+ ("Midnight") Engine — NOT Classic Era:** Always route Forever onto modern Retail engine paths. Never use `TOC_VERSION >= 100000` to detect modern APIs (`GetBuildInfo()` returns `16001` on Forever).  
* **Midnight Secret Values Are Fully Active:** `COMBAT_LOG_EVENT_UNFILTERED` (`CLEU`) is permanently restricted and unavailable to addons. Never perform arithmetic (`+ - * /`), comparisons (`== ~= < >`), boolean branches (`if v then`, `v or x`), string operations (`..`, `:find`, `strsplit`), or table indexing on any potentially secret value. Note that `tostring(secret)` returns a secret string.  
* **Zero Classic Compatibility Shims:** `Blizzard_Deprecated/Classic/*` does not load on `camelot`. Globals like `UnitBuff`, `UnitDebuff`, `GetSpellInfo`, `GetSpellCooldown`, `GetTalentInfo`, `GetSpecialization`, `GetCoinIcon`, and `OnTooltipSet*` are `nil`.  
* **Never Match Spells by Name Alone:** Patch `1.60.1` mixes Classic IDs, SoD-range IDs (`40xxxx–43xxxx`), and new 7-digit IDs (`123xxxx–132xxxx`), and retains unused SoD/NPC spells sharing identical English names (e.g., *Sniper Shot*, *Shadow Word: Death*, *Arcane Blast*). Always key by verified Spell ID tables and resolve active learned ranks dynamically via `IsSpellKnown` / `C_SpellBook`.  
* **Prevent the 100-Error Silent Halt:** Forever pauses all error reporting after 100 Lua errors in a session. Never put unguarded secret-value reads inside `OnUpdate` scripts.  
* **Never Disable `C_SwingTimer` Range Checking:** `C_SwingTimer.EnableRangeCheck` shares global state with Blizzard's native swing timer (`showSwingTimer`). Only ever call enable; never disable it.  
* **Key Units by GUID, Never `Name-Realm`:** Forever characters use First Name \+ Surname without realm suffixes. Guard `UnitGUID` / `UnitName` / `UnitIsUnit` with `C_Secrets` identity/comparison checks.  
* **Protect Combat Lockdown & Frame APIs:** `ReloadUI()` and `Frame:SetPropagateKeyboardInput()` are protected. Use `UISpecialFrames` for Escape closing and guard frame/event changes behind `InCombatLockdown()`. Queue any `C_ChatInfo.SendAddonMessage` calls when encountering `Enum.SendAddonMessageResult.AddOnMessageLockdown` (`11`) in instances.  
* **Respect Removed Classic Mechanics:** Do NOT implement or prompt for Warrior Heroic Strike off-hand queuing (removed Oct 1), Druid Powershifting (removed), Hunter Aimed Shot \-\> Feign Death swing reset (removed), Shaman Dual Wield / Lava Burst / Totem Twisting (removed), shared Rolling Ignite (now personal), or downranked spell proc-fishing (penalized).

# **2\. Interface 16001 Engine & API Reference**

## **2.1 TOC Directives and Authoritative Flavor Detection**

Use a universal `.toc` advertising `## Interface: 120105, 16001` (or `16001` first for Forever-primary builds) and `## AllowLoadGameType: standard, camelot`. Guard `WOW_PROJECT_CAMELOT` against nil to prevent nil \== nil false positives on non-Forever clients or headless unit tests:a  
local \_, \_, \_, TOC\_VERSION \= GetBuildInfo()

local IS\_FOREVER \= (WOW\_PROJECT\_CAMELOT \~= nil and WOW\_PROJECT\_ID \== WOW\_PROJECT\_CAMELOT)  
or (TOC\_VERSION \>= 16000 and TOC\_VERSION \< 20000\)

local IS\_RETAIL \= (WOW\_PROJECT\_MAINLINE \~= nil and WOW\_PROJECT\_ID \== WOW\_PROJECT\_MAINLINE)  
local IS\_MODERN\_ENGINE \= IS\_RETAIL or IS\_FOREVER  
local HAS\_SECRETS \= (C\_Secrets \~= nil) and C\_Secrets.HasSecretRestrictions and C\_Secrets.HasSecretRestrictions()

````

### 2.2 Removed Classic Globals and Live 16001 Replacements

| Legacy Classic API (`nil` / Blocked on 16001) | Live Forever 16001 Replacement | Notes & Caveats |
|---|---|---|
| `UnitBuff`, `UnitDebuff`, `UnitAura` | `C_UnitAuras.GetPlayerAuraBySpellID`, `GetUnitAuraBySpellID`, `GetAuraDataByAuraInstanceID`, `GetAuraSlots` + `GetAuraDataBySlot` | Check `C_Secrets.GetSpellAuraSecrecy(spellID)` per spell rather than globally. |
| `GetSpellInfo`, `GetSpellCooldown`, `IsCurrentSpell`, `IsSpellInRange` | `C_Spell.GetSpellInfo`, `GetSpellName`, `GetSpellCooldown`, `GetSpellCooldownDuration`, `IsCurrentSpell`, `IsSpellInRange` | `C_Spell.GetOverrideSpell` is removed. Normalize `C_Spell.IsSpellInRange` across boolean `true/false` and numeric `1/0`. Exclude Warlock pet summons from `IsCurrentSpell` queue checks (always returns `true` while summoned). |
| `GetTalentInfo`, `GetNumTalentTabs`, `GetSpecialization` | `C_ClassTalents.GetActiveConfigID()` + `C_Traits.GetConfigInfo` / `GetTreeNodes` / `GetNodeInfo` | Class Talents and Legacy Perks run on 17 `C_Traits` trees. `GetSpecialization()` does not exist; infer active spec out of combat by summing spent ranks per tree. |
| `GetItemInfo`, `GetMerchantItemInfo`, `GetCoinIcon` | `C_Item.GetItemInfo`, `C_MerchantFrame.GetItemInfo`, `C_CurrencyInfo` | Guard `GetCoinIcon` everywhere. |
| `OnTooltipSetItem/Spell/Unit` | `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.*, fn)` + `TooltipUtil` | Guard `UnitName`/`UnitIsUnit` inside tooltip hooks against secret values. |
| `COMBAT_LOG_EVENT_UNFILTERED` | `PLAYER_SWING`, `UNIT_COMBAT`, `UNIT_SPELLCAST_*`, `C_DamageMeter`, `C_LossOfControl` | `UNIT_COMBAT` numeric amounts became secret in build `70783`; do not do math on them. |

### 2.3 Three-Lane Secret Values Architecture

Design all SwedgeTimer 2 modules around three strict data lanes:

* **Lane 1 — Blocked Legacy Surface (Never Use):** `CLEU`, Lua math/conditionals on secret values, in-instance `C_ChatInfo.SendAddonMessage` sync.
* **Lane 2 — Opaque Engine Display Sinks (Zero Lua Inspection):** Pipe restricted combat values straight into C++ UI widgets:
  * **Cooldowns & Auras:** `C_Spell.GetSpellCooldownDuration(id)` or `C_UnitAuras.GetAuraDuration(unit, instanceID)` -> `Cooldown:SetCooldownFromDurationObject(dur)` or `StatusBar:SetTimerDuration(dur)`. Stacks -> `C_UnitAuras.GetAuraApplicationDisplayCount` -> `FontString:SetText`. Cache `auraInstanceID` (`NeverSecret`) out of combat.
  * **Unit Health / Execute Thresholds (<20%):** `UnitHealth(unit)` / `UnitHealthMax(unit)` -> `StatusBar:SetMinMaxValues` / `SetValue`. Drive execute-phase bar color/glow via `C_CurveUtil.CreateColorCurve()` (`Enum.LuaCurveType.Step`).
  * **Enemy Cast Bars:** `UnitCastingDuration(unit)` -> `StatusBar:SetTimerDuration(dur, direction)`. Key casts by `UnitCastingInfo`'s 10th return `barID` (`castID` is secret). Pipe `notInterruptible` into `Texture:SetAlphaFromBoolean` or `C_CurveUtil.EvaluateColorFromBoolean`.
  * **Threat:** Guard `UnitThreatSituation("player", "target")` with `if not issecretvalue(status)`.
* **Lane 3 — Plain / NeverSecret Native Path (Full Custom Rotation Logic):**
  * `PLAYER_SWING(swingDuration, swingType)` — plain authoritative durations for `Enum.PlayerSwingType` (`MainHand = 0`, `OffHand = 1`, `Ranged = 2`, where `2` covers **both Hunter Auto Shot and Caster Wand Shoot**).
  * `GetComboPoints("player", "target")` — `NeverSecret` for the player (hostile queries are restricted).
  * `UNIT_SPELLCAST_SUCCEEDED("player", castGUID, spellID)`, `UNIT_SPELLCAST_START`, `UNIT_SPELLCAST_CHANNEL_START`, `UNIT_SPELLCAST_SENT` (needed for Hunter Multi-Shot, which may omit `START`), and `CURRENT_SPELL_CAST_CHANGED`.
  * Per-spell readable auras where `C_Secrets.GetSpellAuraSecrecy(spellID) == 0` (`Enum.SecrecyLevel.NeverSecret`).
  * **Hybrid Predictive State Machines:** For self-originated mechanics that lock down in combat (Retribution Unsealed Wrath Echoes, Arcane Mage 18s non-refreshing Arcane Blast window, Demo Warlock 10s Demonic Brand, Holy Priest Litany of Light last-heal name, Energy 2.0s tick & Mana 5SR clock), advance deterministic timers off plain `PLAYER_SWING` and `UNIT_SPELLCAST_SUCCEEDED("player", ...)` events and reconcile against `C_UnitAuras` on `PLAYER_REGEN_ENABLED`.

### 2.4 Core Swing, Queue, and Self-Cast Skeleton

```lua
local SWING_TYPE = Enum.PlayerSwingType or { MainHand = 0, OffHand = 1, Ranged = 2 }
local swings = { [0] = { endTime = 0, dur = 0 }, [1] = { endTime = 0, dur = 0 }, [2] = { endTime = 0, dur = 0 } }

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_SWING")
f:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
f:RegisterEvent("CURRENT_SPELLCAST_CHANGED")

f:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
    if event == "PLAYER_SWING" then
        local duration, swingType = arg1, arg2
        if not (issecretvalue and issecretvalue(duration)) and duration and duration > 0 then
            local now = GetTime()
            swings[swingType] = { startTime = now, endTime = now + duration, dur = duration }
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and arg1 == "player" then
        local spellID = arg3
        if not (issecretvalue and issecretvalue(spellID)) then
            -- Advance predictive self-cast state machines here
        end
    elseif event == "CURRENT_SPELLCAST_CHANGED" then
        -- Poll C_Spell.IsCurrentSpell for HS / Cleave / Maul / Raptor Strike
    end
end)
````

## **2.5 Global Combat Math & Raid Baseline**

* **Boss Caps (Level 63):** Physical/Ranged yellow hit \= **8%** (27% DW white); Spell hit \= **17%** (`170` rating); Expertise \= **6.5%** behind (Dodge), **14%** front (Dodge \+ Parry); Tank uncrittability \= **440 Defense** (Onyxia tanks also target 150+ Fire Resistance).  
* **Stamina & Regen (Dec 1 Hotfix):** Stamina above 20 grants **15 HP/point** (up from 10). World buffs are stripped on raid entry.  
* **Energy & 5SR Lockdown Handling:** When `C_Secrets.ShouldUnitPowerBeSecret("player")` is true, do not compute `currPower - prevPower`. Anchor the 2.0s Energy tick phase OOC (or on readable `UNIT_POWER_FREQUENT` ticks) and reset the 5.0s Mana Five-Second Rule timer on mana-spending `UNIT_SPELLCAST_SUCCEEDED` casts.  
* **Out-of-Combat Pre-Indexing (`PLAYER_REGEN_ENABLED` / `TRAIT_CONFIG_UPDATED` / `PLAYER_EQUIPMENT_CHANGED`):** Scan `C_Traits` ranks (to infer active spec & talents), equipped Tier 1 set piece counts, learned multi-rank Spell IDs, `C_Secrets.GetSpellAuraSecrecy(id)` levels, and initial `auraInstanceID` handles.

# **3\. Tier 1 Set Bonus Dynamic Cooldown Modifiers (Post-Dec 4 Hotfix)**

Inspect equipped Tier 1 piece counts out of combat and dynamically adjust cooldown/cost constants inside SwedgeTimer 2's rotation and timer modules:

| Class / Spec | 3-Piece Bonus (Live Post-Dec 4\) | 5-Piece Bonus (Live Post-Dec 4\) | Rotation / Timer Impact |
| :---- | :---- | :---- | :---- |
| **Warrior (DPS)** | Intimidating Shout CD \-30s | Bloodrage CD \-30s | Faster Rage injection timer. |
| **Warrior (Prot)** | Challenging Shout CD \-300s | Last Stand CD \-60s | Defensive CD bar update. |
| **Paladin (Ret)** | Hammer of Justice CD \-5s | **Judgement CD \-0.5s** | Shorten Judgement marker on swing bar & APL priority. |
| **Paladin (Prot)** | Turn Undead cast \-1.5s | Forbearance duration \-10s | Shorten Templar's Bulwark/DS lockout tracker. |
| **Paladin (Holy)** | Blessing of Protection CD \-30s | **Holy Shock CD \-1s** | 9s base Holy Shock CD. |
| **Hunter (All)** | **All Trap CDs \-3s** | **Aimed Shot & Multi-Shot CD \-1s** | 5s shared CD (note Strider Kick also shares this 6s/5s CD). |
| **Rogue (All)** | Kidney Shot CD \-3s | **Eviscerate & Death Mark cost \-5 Energy** | Death Mark drops to 10E after Boot Knife (-10E). |
| **Priest (Shadow)** | Shackle Undead dur \+10s | **Devouring Plague CD \-60s** | Effectively removes 24s CD for unrestricted multi-dotting. |
| **Priest (Healer)** | Fear Ward CD \-60s | **Penance & Prayer of Mending CD \-1s** | Penance 11s CD, PoM 9s CD. |
| **Shaman (Enh)** | Beneficial Air/Earth Totem radius \+10 yds | **Stormstrike CD \-0.5s** | 7.5s Stormstrike CD. |
| **Shaman (Ele)** | Earthbind Totem CD \-2s | **Lightning Mastery CD \-30s** | 90s Lightning Mastery CD (down from 2m). |
| **Shaman (Resto)** | Beneficial Fire/Water Totem radius \+10 yds | **Riptide CD \-1s** | 11s Riptide CD. |
| **Mage (All)** | Counterspell CD \-5s | **Arcane Power CD \-60s; Combustion 4 crits; FoF \+5%** | Adjust AP CD timer & Combustion crit counter (3 \-\> 4). |
| **Warlock (All)** | Banish cast \-1.5s | Life Tap \+20% Mana at no extra HP cost | Improves Life Tap threshold math. |
| **Druid (Balance)** | Nature's Grasp CD \-15s | **Insect Swarm duration \+3s** | Extend no-clip IS timer (14s \-\> 17s; 19s w/ Swarming Idol). |
| **Druid (Cat)** | Hibernate in Cat (-1.5s, 15s CD) | **Shifting Power CD \-1s** | 7s Shifting Power CD (down from 8s talented). |
| **Druid (Bear)** | Challenging Roar CD \-300s | **Barkskin CD \-20s** | Shorter defensive CD bar. |
| **Druid (Resto)** | Rebirth \+15 yd range & \-50% Mana | **Swiftmend CD \-3s** | Shorter Swiftmend CD. |

# **4\. Class-by-Class SwedgeTimer 2 Implementation Specifications**

## **4.1 HUNTER — Top Raid Spec: Survival Melee-Weaving (`0/20/31` Lone Wolf, \#1 Sim DPS: 1,064)**

*Alternate Raid Specs:* Marksmanship Pet-Out (`7/39/5`, 976 DPS); Beast Mastery (`31/20/0`, 956 DPS).

* **Visual HUD & Range Bar Spec (Critical Upgrade):**  
  * **Horizontal Distance / Weave Bar:** Display discrete color-coded yardage zones using `C_Spell.IsSpellInRange` (normalized `1/0/true/false`) on Wing Clip (`2974`) / Raptor Strike (`2973`), Auto Shot (`75`), plus Hawk Eye / Sniper Shot extensions:  
    * `0–5 yd`: **Melee Zone** (active melee contact corroborated by recent `MainHand` `PLAYER_SWING` timestamp — never trust `0–0` yard melee spells alone).  
    * `5–8 yd`: **Red Deadzone** (unshootable, out of melee — highlight urgent step-in or step-out).  
    * `8.5 yd`: **Weave Sweet Spot** marker (optimal parking edge for rapid step-in melee weaving).  
    * `8–35 yd`: **Standard Ranged Zone**.  
    * `41 yd` (`Hawk Eye` talented) & `45 yd` (`Sniper Shot` Rank 3 `1310786` \+ temporary \+10 yd buff on next 3 shots).  
  * **Auto Shot Clip Endzone:** Render solid red **0.5-second wind-up clip zone** at the end of the `Ranged` (`swingType = 2`) bar. Clipped Auto Shots suffer a 0.5s retry delay. Show green release phase immediately after shot release indicating safe movement / melee weave-in window.  
  * **Pinned Melee Stack:** Pin thin `MainHand` (and `OffHand` if DW) swing bars directly underneath the `Ranged` bar at matching width; highlight `Raptor Strike` queued state via `CURRENT_SPELL_CAST_CHANGED` \+ `C_Spell.IsCurrentSpell`.  
* **Next-Action APL & Dec 4 Hotfix Logic:**  
  * Gate melee-weave prompts on having `Strider Kick` (`1317257`) learned (or manual `/st` override).  
  * **Shared 6s Cooldown Group (Dec 4 Hotfix):** `Strider Kick`, `Aimed Shot` (2.0s cast in Forever, NOT 3.0s), and `Multi-Shot` (`2643`) now share a **6-second cooldown** (5s with 5p Tier 1). Weigh Strider Kick melee weaves against Aimed/Multi-Shot CD availability.  
  * **Survival Weave Priority:** Wait for Auto Shot release \-\> step \<5 yds \-\> `Raptor Strike` (6s CD) / `Mongoose Bite` (procced continuously via `Expose Prey` on Hunter's Mark targets) / `Strider Kick` (if shared CD open and melee-weaving) / `Immolation Trap` \-\> step \>8 yds before 0.5s Auto Shot wind-up.  
  * **Marksmanship:** Fit `Sniper Shot` (4s cast, 15s CD) and `Aimed Shot` (2.0s cast) cleanly between Auto Shots without delaying white shots; track `Rapid Killing` (`415405`) buff.  
  * **Beast Mastery:** Track `Summon Hawk` (`1293527`, 6s CD shared with Arcane Shot, up to 2 active hawks for 18s) and `Deadly Aspects` (`19552`, \+30% haste/12s).  
  * **Multi-Shot Event Hook:** Listen to `UNIT_SPELLCAST_SENT` in addition to `START` because Multi-Shot may omit `UNIT_SPELLCAST_START`.

## **4.2 SHAMAN — Top Raid Spec: 2H Enhancement (`17/32/2`, \#2 Overall Sim DPS: 1,008)**

*Alternate Raid Specs:* Elemental (`32/11/8`, 879 ST / S-Tier AoE); Restoration (`0/10/41`).

* **Visual HUD & Swing Timer Spec:**  
  * **Strict Two-Handed Engine:** Enhancement has NO Dual Wield and NO Lava Burst in Forever. Hide Off-Hand bar by default for Shamans.  
  * **Maelstrom Weapon 5-Pip Tracker \+ Hard-Cast Warning:** Display 5 pips for Maelstrom Weapon (`5/5` gives \+9% spell hit and \+15% LB dmg/stack \= \+75% at 5 stacks). **CRITICAL RULE:** Hard-casting ANY spell (including 1–4 stack Lightning Bolt) resets the 2H melee swing timer on completion. Never prompt Lightning Bolt below 5 stacks; flash a high-priority instant Lightning Bolt prompt at exactly **5 stacks** (preserves swing timer).  
  * **Stormstrike Reset Flash:** `Stormstrike` (`17364`, 8s CD; 7.5s w/ 5p T1) resets immediately on Dodge/Parry via *Improved Stormstrike* — monitor cooldown duration object / readiness for instant reset glow.  
* **Next-Action APL & Tracking:**  
  * **Enhancement (`17/32/2`):** Maintain `Magma Totem` (40s w/ Trial by Fire; fallback Searing Totem if low mana) and `Flame Shock` (21s w/ Call of Flame; suppress if target dies \<9s; never clip early) \-\> `Stormstrike` on CD \-\> **5-Stack MSW Lightning Bolt** \-\> `Earth Shock` (with high-threat caution) or `Fire Nova`. Pop `Rage of the Farseer` (`425336`, 3m CD, \+30% haste/25s). Note raid relic `Totem of the Maelstrom` (`1291078`) allows Lightning Bolt casts to proc MSW at 50%.  
  * **Totem Rules:** Buff totems (Windfury, Grace of Air, Strength of Earth, Mana Spring, Flametongue) are **raid-wide (30 yds, 5 min)** — remove any Classic totem-twisting prompts\! Utility totems (Tremor, Poison/Disease Cleansing, Grounding) remain party-only.  
  * **Elemental (`32/11/8`):** Maintain Flame Shock (21s) \+ Fire Totem \-\> pop `Lightning Mastery` (`16166`, 2m CD; 90s w/ 5p T1) to spam **0s CD Chain Lightning** for 15s \-\> Chain Lightning on Clearcasting/multi-target \-\> Lightning Bolt filler.  
  * **Restoration (`0/10/41`):** Track `Water Shield` (`408510`, 3 globes; procs on spell crits) and `Riptide` (`1239243`, 12s CD / 11s w/ 5p T1; \+25% Chain Heal output on target).

## **4.3 PALADIN — Top Raid Specs: Retribution (`12/8/31`), Protection (`0/35/16` Shieldsworn), Holy (`32/11/8`)**

* **Visual HUD & Unsealed Wrath Twist Engine (Retribution):**  
  * **Predictive Echo Counter (0–3 Pips \+ 15s Rolling Timer):** `Unsealed Wrath` stores 1 Echo of the active Seal per white swing (up to 3 stacks, 15s rolling window; persists across trash-to-boss pulls). Swapping to a *different* Seal and landing a swing detonates all stored Echoes simultaneously. Drive the counter directly off plain `PLAYER_SWING` (`MainHand = 0`) \+ active Seal tracked via `UNIT_SPELLCAST_SUCCEEDED("player", ...)`.  
  * **Weapon-Speed Adaptive Twist Modes:**  
    * Slow 2H weapons (e.g., 3.5+ speed): **`3 Command -> 1 Righteousness`** (build 3 Command Echoes \-\> swap to Righteousness for 1 detonating swing \-\> immediately swap back to Command).  
    * Faster high-SP 2H weapons (\~2.7 speed): **`3 Command -> 3 Righteousness`**.  
    * Expose a `/st` toggle (`Auto by Weapon Speed` / `3-1` / `3-3`) and update `/st practice` gym to simulate Unsealed Wrath Echo stacking and detonation instead of TBC 400ms seal twisting when `IS_FOREVER` is true.  
  * **Next-Action APL (Retribution):** Judgement does NOT consume Seals. Priority: Detonate Echoes per active twist pattern \-\> `Judgement` on CD (CD \-0.5s w/ 5p T1; **NEVER prompt Judgement of Fury in DPS mode — it taunts\!**; note `Judgement of Command` `20968` counts as melee and triggers WF/Crusader) \-\> `Holy Strike` (`10333`, 10s CD; refreshes all active Judgements via *Sacred Arbiter*) \-\> `Exorcism` (Undead/Demons) \-\> `Hammer of Wrath` (\<20% HP via `C_CurveUtil` step curve).  
* **Protection Tank Auto-Mode (Equip Shield Detection):**  
  * **Shieldsworn 6-Second Heartbeat Bar:** With `Shieldsworn` \+ `Iron Creed` (`1311034`), `Holy Strike` drops to a **6-second cooldown** and maintains **100% uptime on \-15% DR AND Spell Blocking** while triggering free Holy Shield and Shield Spec mana returns (without consuming charges or ICD). Make Holy Strike the \#1 unmissable prompt every 6.0s.  
  * **Defensive & Snap-Threat Trackers:** Track `Holy Shield` (4 charges), `Seal of Fury` (`20423`, Dec 4/7: 100% Holy damage absorb), `Templar's Bulwark` (`1311015`, 5m CD, 100% max HP absorb \+ 1m Forbearance), and `Reckoning` banked swings (for pre-pull 2H burst swap). Flag active Disarm alert (Disarm currently locks out Shieldsworn Holy Strike).  
* **Holy Healer Mode:**  
  * No downranking prompts (max-rank Flash of Light is peak HPM). Track `Oath of Light` (`1328548`) dynamically from live aura duration (tooltip says 5m vs 1h in some guides — never hardcode), `Infusion of Light` (1.5s Holy Light proc), `Light's Vigil` (`1311595`, 6s CD \-\> makes next Holy Shock 0s CD party heal), and `Holy Shock` (10s CD; 9s w/ 5p T1; \+30% crit on non-Oath targets via *Boundless Light*).

## **4.4 WARRIOR — Top Raid Specs: Fury (`17/34/0`, 964 DPS), Arms (`32/19/0`, 921 DPS), Protection (`4/15/32`)**

* **Critical Retired-Mechanic Guard:** Heroic Strike / Cleave queuing **no longer removes off-hand miss penalty** (patched Oct 1). Highlight queued HS/Cleave on the `MainHand` bar via `CURRENT_SPELL_CAST_CHANGED` \+ `C_Spell.IsCurrentSpell`, and **strictly suppress HS dump prompts below 65 Rage (Fury) or 40 Rage (Prot)**.  
* **Fury (`17/34/0`) APL:** Stay Berserker Stance; keep raid-wide `Battle Shout` active. Priority: `Execute` (\<20% HP) \-\> `Whirlwind` (hits with both hands) \-\> `Bloodthirst` (`23894`, 6s CD) \-\> Stance-dance Battle Stance for `Overpower` (\<40 Rage on dodge) and `Spearing Strike` (`1310222`, 20s CD; \+75% weapon dmg vs Dragonkin/Giants — check `UnitCreatureType("target")` when readable) \-\> `Sunder Armor` (if \<5 stacks) \-\> `Heroic Strike` (\>65 Rage) \-\> `Hamstring` (\>85 Rage to fish Flurry/WF). Pop `Reckless Swings` (`1329555`, 15s CD) only when player HP is safe; note `Shield Wall`, `Retaliation`, and `Recklessness` no longer share cooldowns.  
* **Arms (`32/19/0`) APL:** Stay Battle Stance. Keep `Rend` ticking strictly to enable `Bloodthrill` (`1289681` — procs Overpower strictly off MH melee hits/HS/Cleave, NOT Rend ticks). Priority: `Overpower` proc \-\> `Mortal Strike` (`21553`, 6s CD) \-\> `Spearing Strike` (Dragonkin/Giants) \-\> `Improved Slam` (10s CD, **ZERO swing delay — do NOT reset or warn on Slam\!**) \-\> `Sweeping Strikes` on 2 targets.  
* **Protection (`4/15/32`) Auto-Shield Mode:** Switch automatically when a shield is equipped. Track `Shield Block` **2-charge counter** (not just 7s timer), `Revenge` (5s CD), `Shield Slam` (6s CD), `Sunder Armor` (5 stacks / \<5s), `Thunder Clap` (`11581`, \-20% boss attack speed), `Demoralizing Shout`, `Imp Shield Wall` (4m CD), and `Last Stand` (3m CD; 2m w/ 5p T1). Dump HS \>40 Rage / Cleave \>35–50 Rage.

## **4.5 ROGUE — Top Raid Specs: Subtlety (`12/8/31`), Assassination (`31/19/1`), Combat (`16/35/0`)**

*(Note: Dec 4/7 buffs to Mutilate, Hemorrhage, Boot Knife, Death Mark, and Poisons pushed Subtlety & Assassination to the top of live raid rankings.)*

* **Visual HUD Elements:**  
  * **Plain Combo Points Bar:** Use `GetComboPoints("player", "target")` (`NeverSecret` for player) — note CPs persist on primary target across temporary target swaps (e.g., Kicking an add) unless a CP is generated on the second target.  
  * **2.0s Energy Tick Bar:** Run OOC-anchored phase ticker during secret power lockdown.  
  * **Poison & Buff Checks (OOC):** Warn if MH Instant Poison VI or OH Deadly Poison IV–V is missing (poisons stack with sharpening stones in Forever).  
* **Subtlety (`12/8/31`) APL:** Highest-APM spec. Track `Death Mark` (`1325758`, 10s CD, 25E base / 15E after Boot Knife / **10E w/ Boot Knife \+ 5p T1**; stores 6s dmg; **Garrote & Rupture store at 2x rate** — suppress Death Mark if target dies \<6s). Maintain `Slice and Dice`, `Hemorrhage` (210% dmg w/ dagger MH, \+40% bleed amp/15s), and `Rupture` (`11275`). Fire `Shank` (`1329283`, 10s CD, \+20 net Energy; `Boot Knife` adds \+2 CPs & \-10E next finisher) on CD. Prompt `Ghostly Strike` \-\> out-of-stealth `Garrote` (`11290`, usable from front w/ Dirty Deeds).  
* **Assassination (`31/19/1`) APL:** Maintain `Slice and Dice` (cheap 1-CP refreshes) \-\> fire `Shank` on CD below 75 Energy to trigger 6-second `Venom` (`1329328`, \+30% poison dmg, \+20% apply) \-\> `Mutilate` (`1241584`, \+50% dmg vs poisoned) to 4–5 CPs \-\> `Cold Blood` \+ `Eviscerate` (-5E w/ 5p T1). Warn user on Poison-immune bosses.  
* **Combat (`16/35/0`) APL:** Check for non-dagger MH (two daggers lose \~12% DPS). Maintain `Slice and Dice` \-\> `Shank` on CD \-\> `Sinister Strike` (`11294`) \-\> `Eviscerate`; align `Blade Flurry` \+ `Adrenaline Rush`.

## **4.6 WARLOCK — Top Raid Specs: Affliction (`35/11/5`, \#3 Sim DPS: 977), Demonology (`2/31/18`, 957), Destruction (`18/0/33`, 909\)**

* **Engine & Utility Notes:** Wand `Shoot` fires `PLAYER_SWING` with `swingType = 2` (enforce 0.5s stationary wind-up marker). Track **Banes** (Agony, Doom, Havoc) separately from **Curses** (Elements, Shadow, Recklessness). Exclude active pet summon spells from `IsCurrentSpell` checks.  
* **Affliction (`35/11/5` Wrack) HUD & APL:**  
  * Track `Corruption`, `Siphon Life`, `Bane of Agony` (`11713`, paired with off-GCD `Amplify Curse` `18288`) or `Bane of Doom` (`603`, if boss lives \>60s), and assigned Curse.  
  * **Wrack Channel Bar (`1316697`, 6s):** Wrack doubles tick speed of Corruption/Siphon Life/BoA. **CRITICAL INTERRUPT PROMPT:** Flash immediate clip warning if any core DoT expires mid-channel OR if `Shadow Trance` (Nightfall) procs\! Prompt `Life Tap` (`11689`) at 30–40% mana immediately after a finished channel.  
* **Demonology (`2/31/18` Demonic Pact) HUD & APL:**  
  * **10-Second Demonic Brand Predictive Bar (`1293695`):** Reset 10.0s countdown strictly on `UNIT_SPELLCAST_SUCCEEDED("player", ...)` for `Searing Pain` (`17923`) — flash urgent refresh at \<1.5s.  
  * Verify Imp sacrificed (+15% Shadow) \+ Succubus/Incubus active (+10% Shadow). Maintain Curse, Bane, Corruption \-\> spam `Shadow Bolt`. **Never prompt Soul Fire** (Decimation is taken purely for \+6% passive SB/SP damage).  
* **Destruction (`18/0/33` Shadow & Flame) HUD & APL:**  
  * **Dual-School 20s Buff Timers:** Track `Conflagrate` (+20% Shadow dmg/20s; does NOT consume Immolate) and `Shadowburn` (+20% Fire dmg/20s; 100% Soul Shard refund at 5/5 Shadow and Flame) — prompt both strictly on CD.  
  * **No-Clip DoT Windows:** Highlight refresh window at 1.5s left on `Immolate` and 2.0s left on `Corruption`. Fill with `Incinerate` (`1293813`). On 2+ targets, track `Bane of Havoc` (`1225228`, 15% cleave copy). Remind Shard check (\>=2 Shards pre-pull).

## **4.7 MAGE — Top Raid Specs: Arcane/Pyro (`32/16/3`, 948 DPS), Deep Fire (`16/32/3`, 947), Frost (`18/0/33`, 878 — Onyxia Standard)**

* **Engine Note:** `Ignite`, `Improved Scorch`, and `Winter's Chill` are **personal debuffs** (zero cross-Mage theft). Wand uses `PLAYER_SWING` type `2`.  
* **Arcane / Pyroblast (`32/16/3`) HUD & APL:**  
  * **Non-Refreshing 18-Second Arcane Blast Window (`400574` / `1239700`):** Predictive timer triggered on the 1st Arcane Blast cast. Subsequent casts (stacks 2–4) increment stack count (+12% Int \-\> SP per stack, \+100% AB mana cost per stack) **WITHOUT resetting the 18.0s countdown**. Display clear countdown \+ stack pips so the player fits `Arcane Wrath` (`1326082`, 6s CD) and `Pyroblast` inside stack 4 before expiry.  
  * **Heating Up (`400624`) 0–3 Stack Counter:** `Fire Blast` on CD adds \+1 stack (+2 on crit); at 3 stacks, `Pyroblast` drops to \~1.5s cast (never instant). Prompt Pyroblast at 3 stacks (prefer 4 AB stacks, or immediately if Heating Up \<1.5s).  
  * **Missile Barrage (`400588`) vs Clearcasting (`11213`):** Missile Barrage does NOT consume Clearcasting; prompt Missile Barrage Arcane Missiles immediately and hold Clearcasting for 4-stack AB or Arcane Wrath. Track `Arcane Power` (CD \-60s w/ 5p T1) \+ `Presence of Mind`.  
* **Deep Fire (`16/32/3`) APL:** Maintain 1 stack of `Arcane Blast` (+12% Int SP) \+ 5 personal `Improved Scorch` stacks \-\> `Pyroblast` at 3 Heating Up \-\> `Fire Blast` on CD \-\> `Missile Barrage` \-\> `Fireball` filler (weave Scorch if Fire Blast CD \<3s). Track `Combustion` remaining crits (3 base; **4 with 5p Tier 1**).  
* **Frost (`18/0/33`) HUD & APL:**  
  * Track `Ice Barrier` as an offensive steroid (+15% Frost dmg/1m \+ 5% while shield holds).  
  * **Fingers of Frost Shatter Double-Dip Alert:** On a 2-charge FoF proc, prompt `Frostbolt` (consumes charge 1). On the **final 1 charge**, flash a combo prompt: **`Frostbolt -> Instant Ice Lance (1240047)`** so both spells Shatter off the last charge. Prompt `Cone of Cold` at 5 Winter's Chill stacks.

## **4.8 PRIEST — Top Raid Specs: Shadow (`17/0/34`, 912 DPS), Holy (`18/33/0`), Discipline (`31/20/0`)**

* **Shadow (`17/0/34`) HUD & APL:**  
  * **NO-CLIP MIND FLAY CHANNEL BAR (`18807`):** Mark tick boundaries clearly and flash "DO NOT CLIP" warning. Post-Dec 4/7 *Improved Mind Flay* scales \+18%/25% per consecutive tick, AND `Dark Inspiration` (+15% party Spirit/10s) refreshes ONLY on `Mind Blast` or a **completed** Mind Flay channel.  
  * **Rotation & Safety Guards:** Maintain `Shadow Word: Pain` (24s) and `Devouring Plague` (`19280`, 24s CD; **0s CD w/ 5p T1**; highlight add-sniping for `Devouring Contagion` `1309950` spread) \-\> `Mind Blast` on CD \-\> `Shadow Word: Death` (`1309636`, 18s CD — guard prompt against 30% max HP recoil unless player HP is safe or target \<20% HP for `Early Demise` `1310076`) \-\> 2x full Mind Flays.  
* **Holy (`18/33/0`) & Discipline (`31/20/0`) HUD:**  
  * **Litany of Light Tracker (`1317006`):** Display the last heal spell name cast (via `UNIT_SPELLCAST_SUCCEEDED`) so Holy Priests see which spells qualify for alternate-cast mana refunds. Track `Prayer of Mending` (`1240827`, 10s CD / 9s w/ 5p T1).  
  * **Discipline Renewed Hope (`425303`):** Track Weakened Soul remaining duration adjusted by \-5s whenever `Penance` (`1316995`, 12s CD / 11s w/ 5p T1), Flash Heal, or Greater Heal lands on a shielded tank; `Soul Warding` (`402000`) removes PW:S cooldown.  
  * Include 5SR Mana Tick bar (`Meditation` `14521` grants 50% in-combat Spirit regen).

## **4.9 DRUID — Top Raid Specs: Feral Hybrid (`9/32/10` Bear/Cat), Balance (`38/0/13`, 881 DPS), Restoration (`11/0/40`)**

* **Form Auto-Dispatch:** Switch rotation profiles automatically on `UPDATE_SHAPESHIFT_FORM` (`GetShapeshiftFormID()`). **Powershifting is gone** — remove all Furor/powershift prompts.  
* **Feral Bear Tank HUD & APL:**  
  * Track `Lacerate` (`414644`, 5-stack bleed, 2.3x threat, Dec 4/7 doubled direct scaling) \-\> `Primal Bite` (`407995`, 6s CD, 2.1x threat; drops to **0s CD 3-target cleave during 15s `Berserk` `417141`**) \-\> `Maul` (`6807`, 1.2x threat — highlight queued state via `CURRENT_SPELL_CAST_CHANGED` \+ `C_Spell.IsCurrentSpell` strictly as Rage dump). Track `Barkskin` (-20s CD w/ 5p T1).  
* **Feral Cat DPS HUD & APL:**  
  * Plain `GetComboPoints("player", "target")` \+ 2.0s Energy tick bar.  
  * Priority: `Rake` (`9904`) first to activate *Rend and Tear* (+12% melee ability dmg) \-\> 5-CP `Rip` (if target lives \>=6s) \-\> `Shred` (top priority on `Omen of Clarity` `16864` Clearcasting) \-\> `Ferocious Bite` \-\> **`Shifting Power` (`1322605`, 8s CD / 7s w/ 5p T1) STRICTLY below 60 Energy** (grants 40 Energy). Pop `Berserk` (`417141`, 100% builder crit for 15s).  
* **Balance (`38/0/13`) HUD & APL:**  
  * **Eclipse Charge Bar (0–4 Pips, 15s timer):** Each landed `Wrath` adds \+2 charges (max 4); each `Starfire` consumes 1 charge (-0.5s cast). Prompt **1 Wrath \-\> 2 Starfires** loop so Starfire never hard-casts at 3.0s.  
  * **Omen of Clarity Carry Rule:** `Wrath` does **NOT** consume Clearcasting (`16864`) — keep the Clearcasting glow active through Wrath so players spend it on free Starfire/Hurricane.  
  * **No-Clip DoTs:** Track `Insect Swarm` (`5570`, 14s base / \+3s w/ 5p T1 / \+2s w/ Swarming Idol) and `Moonfire` (15s); prioritize IS if both drop together. Prompt `Innervate` on a raid healer (*Dreamstate* mirrors 100% back to caster).  
* **Restoration (`11/0/40`) HUD:**  
  * **NO-CLIP BLOOM BAR:** `Bloom` bursts for 100% Spirit when `Rejuvenation` or `Regrowth` expires naturally — mark final 3s green "LET EXPIRE" instead of prompting early refresh.  
  * Track `Swiftmend` (does NOT consume HoTs; CD \-3s w/ 5p T1) and `Wild Growth` (`408120`, 2.5s stationary cast, 6s CD, subgroup HoT that rolls Omen of Clarity per healed target).

# **5\. Verified Patch 1.60.1 Spell ID Registry (Lua Reference)**

Validate active player ranks dynamically with `IsSpellKnown` / `C_SpellBook`. For unlisted proc-aura IDs (e.g., exact Unsealed Wrath Echo or Maelstrom Weapon buff aura IDs), resolve dynamically via OOC C\_UnitAuras scan or live /dump on build `1.60.1.71346`.

```
-- Verified WoW: Forever Patch 1.60.1 Spell ID Registry
local FOREVER_SPELLS = {
    WARRIOR = {
        HEROIC_STRIKE_R9 = 25286, BLOODTHIRST_R4 = 23894, MORTAL_STRIKE_R4 = 21553,
        SPEARING_STRIKE = 1310222, RECKLESS_SWINGS = 1329555, BLOODTHRILL = 1289681,
        THUNDER_CLAP = 11581, PUMMEL = 6554,
    },
    PALADIN = {
        HOLY_STRIKE = { 679, 678, 1866, 680, 2495, 5569, 10332, 10333 },
        SEAL_OF_FURY_R7 = 20423, JUDGEMENT_OF_FURY_R7 = 20414,
        JUDGEMENT_OF_COMMAND_R5 = 20968, JUDGEMENT_OF_RIGHTEOUSNESS_R8 = 20286,
        JUDGEMENT_OF_WISDOM_R3 = 20355, SEAL_OF_LIGHT_R4 = 20349,
        OATH_OF_LIGHT = 1328548, LIGHTS_VIGIL_R3 = 1311595,
        TEMPLARS_BULWARK = 1311015, IRON_CREED = 1311034,
        SANCTIFIED_JUDGEMENT = 1311074, FLASH_OF_LIGHT = 19993,
    },
    HUNTER = {
        AUTO_SHOT = 75, RAPTOR_STRIKE = { 2973, 14266 }, WING_CLIP = 2974,
        MULTI_SHOT = 2643, CONCUSSIVE_SHOT = 5116, TRUESHOT_AURA = 20906,
        SNIPER_SHOT = { 1310687, 1310785, 1310786 }, STRIDER_KICK = 1317257,
        SUMMON_HAWK = { 1293241, 1293525, 1293526, 1293527 },
        LONE_WOLF = 415370, DEADLY_ASPECTS = 19552, RAPID_KILLING = 415405,
        PREDATORS_EDGE = 1310627, READINESS = 23989,
    },
    ROGUE = {
        SINISTER_STRIKE = { 1752, 11294 }, KICK = 1766, SPRINT = 2983,
        STEALTH = 1784, VANISH = 1856, REDIRECT = 438040, SHANK_R1 = 1329283,
        MUTILATE_R4 = 1241584, VENOM = 1329328, DEATH_MARK_R4 = 1325758,
        RUPTURE_R6 = 11275, GARROTE = 11290, COUP_DE_GRACE = 14162,
        EVASION = 5277, GOUGE = 11286, T1_5P = 1301708,
    },
    PRIEST = {
        DEVOURING_PLAGUE = { 2944, 19276, 19279, 19280 },
        SHADOW_WORD_DEATH = { 1309595, 1309633, 1309635, 1309636 },
        MIND_FLAY_R6 = 18807, DEVOURING_CONTAGION = 1309950, EARLY_DEMISE = 1310076,
        PENANCE = { 402174, 1316995, 1316993 },
        PRAYER_OF_MENDING = { 401863, 1240826, 1240827 },
        LITANY_OF_LIGHT = 1317006, SOUL_WARDING = 402000, MEDITATION = 14521,
        RENEWED_HOPE = 425303, RENEWED_HOPE_AURA = 425280, SEARING_LIGHT = 14909,
        T1_HEAL_5P = 1301703,
    },
    SHAMAN = {
        STORMSTRIKE = 17364, RAGE_OF_THE_FARSEER = 425336,
        LIGHTNING_MASTERY = 16166, WATER_SHIELD = 408510,
        RIPTIDE = { 408521, 1239242, 1239243 }, ROCKBITER = 16316,
        TOTEM_OF_THE_MAELSTROM_PROC = 1291078, T1_RESTO_5P = 1301713,
    },
    MAGE = {
        ARCANE_BLAST = { 400574, 1239696, 1239697, 1239699, 1239700 },
        ARCANE_WRATH = { 1326079, 1326080, 1326081, 1326082 },
        MISSILE_BARRAGE = 400588, HEATING_UP = 400624, ACCELERANT = 11069,
        FROSTFIRE_BOLT = { 1237312, 1237313 }, ICE_LANCE_R6 = 1240047,
        FROSTBOLT = 25304, ARCANE_CONCENTRATION = 11213,
        ARCANE_BRILLIANCE = 23028, IMPROVED_CHANNELING = 11237,
    },
    WARLOCK = {
        WRACK_R1 = 1316697, BANE_OF_AGONY = { 11711, 11713 },
        BANE_OF_DOOM = 603, BANE_OF_HAVOC = 1225228,
        INCINERATE = { 1293812, 1293813 }, PANDEMIC = 427712,
        SOUL_SIPHON = 17804, AMPLIFY_CURSE = 18288, DEMONIC_BRAND = 1293695,
        LIFE_TAP = 11689, SEARING_PAIN = 17923, RAIN_OF_FIRE_R4 = 11678,
        SOUL_HARVEST = 437032,
    },
    DRUID = {
        LACERATE = 414644, LACERATE_BLEED = 414647, PRIMAL_BITE = 407995,
        MAUL = 6807, SHIFTING_POWER = 1322605, BERSERK = 417141,
        OMEN_OF_CLARITY = 16864, INSECT_SWARM_R1 = 5570, WILD_GROWTH = 408120,
        NATURES_SWIFTNESS = 17116, HEALING_TOUCH_R11 = 25297,
        REBIRTH_R5 = 20748, MARK_OF_THE_WILD = 9885, FEROCITY = 16934,
        SHREDDING_ATTACKS = 16966, RAKE = 9904,
    },
}
```

# **6\. Prioritized Implementation Roadmap & Verification Checklist for SwedgeTimer 2**

Hand these milestones sequentially to the coding assistant:

## **Phase A — Core Engine Hardening (Zero-Taint 16001 Compliance)**

* Audit flavor dispatch to guarantee `IS_FOREVER` (`WOW_PROJECT_CAMELOT`) routes to `IS_MODERN_ENGINE` everywhere; purge any remaining `TOC >= 100000` checks and unguarded Classic globals.  
* Add an OOC Context Cache (`PLAYER_REGEN_ENABLED`, `TRAIT_CONFIG_UPDATED`, `PLAYER_EQUIPMENT_CHANGED`) that reads `C_Traits` spent ranks to infer active spec, counts equipped Tier 1 pieces to apply Section 3 cooldown/cost offsets, and records per-spell `C_Secrets.GetSpellAuraSecrecy(id)` plus initial `auraInstanceID` handles.  
* Verify all `OnUpdate` frames and `UNIT_COMBAT` handlers contain zero unguarded arithmetic/comparisons on potentially secret values; verify `C_SwingTimer.EnableRangeCheck` is never called with `false`.  
* Add Warlock pet-summon exclusion to `C_Spell.IsCurrentSpell` queue detection and support `PLAYER_SWING` type `2` for Caster Wand `Shoot` (with 0.5s stationary wind-up indicator).

## **Phase B — High-Impact Melee & Hybrid Class Upgrades**

* **Hunter:** Implement the multi-zone horizontal range bar (`0–5` / `5–8` red deadzone / `8.5` sweet spot / `8–35` / `41` Hawk Eye / `45` Sniper Shot), update Aimed Shot cast math to 2.0s, wire the Dec 4 shared 6s CD (`Aimed Shot` / `Multi-Shot` / `Strider Kick`, 5s w/ 5p T1), and add `UNIT_SPELLCAST_SENT` tracking for Multi-Shot.  
* **Paladin:** Build the predictive `Unsealed Wrath` 0–3 Echo counter \+ 15s rolling window off `PLAYER_SWING` (`MainHand = 0`) with speed-adaptive `3-1` vs `3-3` twist prompts; add Shieldsworn 6s `Holy Strike` heartbeat bar when wearing a shield; suppress Judgement of Fury prompts in DPS mode.  
* **Shaman:** Enforce 2H-only Enforcement (hide OH bar), add 5-pip Maelstrom Weapon tracker with strict **no-hard-cast below 5 stacks** swing-reset warning, Stormstrike Dodge/Parry reset highlight, and remove any legacy totem-twisting logic.  
* **Warrior:** Enforce strict Rage thresholds for HS prompts (\>65 Fury / \>40 Prot — no HS OH queuing), add Arms `Bloodthrill` Overpower alert \+ zero-delay `Improved Slam` (10s CD), and add Prot `Shield Block` 2-charge indicator \+ `Spearing Strike` Dragonkin/Giant bonus check.  
* **Rogue & Druid (Feral):** Wire plain `GetComboPoints("player", "target")` \+ OOC-anchored 2.0s Energy ticker; implement Subtlety `Death Mark` 6s window \+ `Shank`/`Boot Knife` CP & Energy discount, Assassination `Venom` 6s window, Feral Cat `Shifting Power` (\<60E) \+ `Rake` Rend-and-Tear opener, and Feral Bear `Lacerate` 5-stack \+ `Primal Bite`/`Berserk` 0s CD mode (removing all Powershifting prompts).

## **Phase C — Caster & Healer Modules \+ Practice Gym (`/st practice`)**

* **Warlock:** Add Affliction `Wrack` channel bar with DoT-drop / Nightfall clip alerts, Demonology 10s predictive `Demonic Brand` timer, and Destruction `Conflagrate`/`Shadowburn` 20s dual-school trackers.  
* **Mage:** Add non-refreshing 18s `Arcane Blast` stack/timer, `Heating Up` 0–3 stack counter, `Missile Barrage` \+ `Clearcasting` dual indicator, and Frost `Fingers of Frost` 1-charge Shatter Double-Dip prompt.  
* **Priest & Resto/Balance Druid:** Add Shadow Priest no-clip `Mind Flay` tick bar \+ `Dark Inspiration` timer, Balance `Eclipse` 0–4 charge tracker (with Omen carry through Wrath), Resto Druid no-clip `Bloom` bar, and Holy Priest `Litany of Light` last-heal display.  
* **Practice Gym & Diagnostic Audit (`/st practice`):** Update `/st practice` to support Forever's `Unsealed Wrath` Echo twisting, Hunter `8.5 yd` melee-weave timing, and 2H Enhancement 5-stack MSW discipline. Extend `/st audit` to print detected `WOW_PROJECT_ID`, `HAS_SECRETS`, inferred `C_Traits` spec, Tier 1 piece count, and live `C_Secrets.GetSpellAuraSecrecy` status for all tracked class spell IDs.

## **Verification Checklist Before Release**

* Test inside an active Phase 1 raid instance (*The Barrow Deeps*, *Hyjal Summit*, or *Onyxia's Lair*) to confirm zero Lua errors under full Secret Values lockdown (`0` errors across a 3-minute boss pull).  
* Verify `C_Spell.IsSpellInRange` returns normalized range states on Hunter deadzone boundaries (`5 yd` and `8 yd`).  
* Verify equipping/unequipping a shield (Warrior/Paladin) and shifting Bear/Cat/Moonkin (Druid) swaps rotation modules cleanly out of combat without `/reload`.  
* Confirm newly added textures/fonts document the full client-restart requirement (never `/reload` alone).

