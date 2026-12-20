--=========================================================================================
-- Right-Side Utility Cooldown HUD (utility_hud.lua)
--
-- A separate, movable/lockable icon group anchored to the right of the swing/cast bars
-- (default x = +205, y = -96) dedicated to defensive, interrupt, movement, and burst
-- utility cooldowns across the six supported classes. Keeps the main rotation HUD focused
-- cleanly on rotational cadence.
--
-- Cross-client & WoW Forever safety:
--   * Numeric GetSpellCooldown reads use api.get_spell_query (localized name on TBC/Wrath,
--     spell ID on Era/Forever) and ignore GCD-length reads (<= 1.51 s).
--   * When Forever shrouds cooldowns (restricted = true or get_spell_cooldown_secrecy = true),
--     an opaque LuaDurationObject from api.get_spell_cooldown_duration(spell, true) is
--     handed directly to Cooldown:SetCooldownFromDurationObject(obj, true) and native
--     DurationTextBinding — zero secret numbers are ever read or compared in Lua.
--   * Unlearned spells stay hidden (fail-visible on unknown); Design Mode / unlocked shows a
--     looping sample preview for clean positioning.
--=========================================================================================
local addon_name, st = ...
local ST = LibStub("AceAddon-3.0"):GetAddon(addon_name)
local api = st.api

st.utility_hud = st.utility_hud or {}
local UH = st.utility_hud

local floor = math.floor
local ceil = math.ceil
local max = math.max

--=========================================================================================
-- Constants & Defaults (mirrored in config_presets.lua ST.class_defaults)
--=========================================================================================
local TICK = 0.10
local WARN_SECONDS = 3
local GCD_MAX = 1.51
local PREVIEW_COUNT = 6

local OUTLINE_MAP = {
    _none = "",
    outline = "OUTLINE",
    thick_outline = "THICKOUTLINE",
}

local COLOR_BG = { 0, 0, 0, 0.75 }
local COLOR_BORDER = { 0.08, 0.08, 0.08, 0.95 }
local COLOR_TEXT = { 1, 1, 1, 1 }
local COLOR_WARN_TEXT = { 1, 0.40, 0.42, 1 }

UH.DEFAULTS = {
    utility_hud_enabled = true,
    utility_hud_locked = true,
    utility_hud_visibility_key = "always",
    utility_hud_x = 205,
    utility_hud_y = -96,
    utility_hud_scale = 1,
    utility_hud_icon_size = 28,
    utility_hud_spacing = 3,
    utility_hud_orientation = "grid",
    utility_hud_cols = 6,
    utility_hud_show_text = true,
    utility_hud_font = "Expressway",
    utility_hud_text_size = 13,
    utility_hud_text_outline = "outline",
    utility_hud_border_size = 1,
    utility_hud_desaturate = true,
}

--=========================================================================================
-- Per-Class Utility Cooldown Catalog
--=========================================================================================
UH.SLOTS = {
    HUNTER = {
        { key = "summon_hawk_1",  title = "Summon Hawk 1",       spell = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 },      spell_name = "Summon Hawk", hawk_index = 1 },
        { key = "summon_hawk_2",  title = "Summon Hawk 2",       spell = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 },      spell_name = "Summon Hawk", hawk_index = 2 },
        { key = "rapid_fire",     title = "Rapid Fire",          spell = 3045,    ids = { 3045 },                                    spell_name = "Rapid Fire" },
        { key = "feign_death",    title = "Feign Death",         spell = 5384,    ids = { 5384 },                                    spell_name = "Feign Death" },
        { key = "deterrence",     title = "Deterrence",          spell = 19263,   ids = { 19263 },                                   spell_name = "Deterrence" },
        { key = "scatter_shot",   title = "Scatter Shot",        spell = 19503,   ids = { 19503 },                                   spell_name = "Scatter Shot" },
        { key = "tranq_shot",     title = "Tranquilizing Shot",  spell = 19801,   ids = { 19801 },                                   spell_name = "Tranquilizing Shot" },
        { key = "intimidation",   title = "Intimidation",        spell = 19577,   ids = { 19577 },                                   spell_name = "Intimidation" },
        { key = "bestial_wrath",  title = "Bestial Wrath",       spell = 19574,   ids = { 19574 },                                   spell_name = "Bestial Wrath" },
        { key = "readiness",      title = "Readiness",           spell = 23989,   ids = { 23989 },                                   spell_name = "Readiness" },
        { key = "deadly_aspects", title = "Deadly Aspects",      spell = 19552,   ids = { 19552 },                                   spell_name = "Deadly Aspects" },
        { key = "misdirection",   title = "Misdirection",        spell = 34477,   ids = { 34477 },                                   spell_name = "Misdirection" },
        { key = "flare",          title = "Flare",               spell = 1543,    ids = { 1543 },                                    spell_name = "Flare" },
    },
    WARRIOR = {
        { key = "shield_wall",       title = "Shield Wall",       spell = 871,   ids = { 871 },   spell_name = "Shield Wall" },
        { key = "last_stand",        title = "Last Stand",        spell = 12975, ids = { 12975 }, spell_name = "Last Stand" },
        { key = "recklessness",      title = "Recklessness",      spell = 1719,  ids = { 1719 },  spell_name = "Recklessness" },
        { key = "reckless_swings",   title = "Reckless Swings",   spell = 1329555, ids = { 1329555 }, spell_name = "Reckless Swings" },
        { key = "death_wish",        title = "Death Wish",        spell = 12292, ids = { 12292 }, spell_name = "Death Wish" },
        { key = "pummel",            title = "Pummel",            spell = 6552,  ids = { 6552 },  spell_name = "Pummel" },
        { key = "bloodrage",         title = "Bloodrage",         spell = 2687,  ids = { 2687 },  spell_name = "Bloodrage" },
        { key = "berserker_rage",    title = "Berserker Rage",    spell = 18499, ids = { 18499 }, spell_name = "Berserker Rage" },
        { key = "challenging_shout", title = "Challenging Shout", spell = 1161,  ids = { 1161 },  spell_name = "Challenging Shout" },
        { key = "sweeping_strikes",  title = "Sweeping Strikes",  spell = 12328, ids = { 12328 }, spell_name = "Sweeping Strikes" },
        { key = "retaliation",       title = "Retaliation",       spell = 20230,  ids = { 20230 },              spell_name = "Retaliation" },
        { key = "spell_reflection",  title = "Spell Reflection",  spell = 23920,  ids = { 23920 },              spell_name = "Spell Reflection" },
        { key = "victory_rush",      title = "Victory Rush",      spell = 402927, ids = { 402927, 34428 },      spell_name = "Victory Rush" },
        { key = "taunt",             title = "Taunt",             spell = 355,    ids = { 355 },                spell_name = "Taunt" },
        { key = "intercept",         title = "Intercept",         spell = 20252,  ids = { 20252, 20616, 20617 }, spell_name = "Intercept" },
    },
    PALADIN = {
        { key = "divine_shield",     title = "Divine Shield",          spell = 642,   ids = { 642 },              spell_name = "Divine Shield" },
        { key = "lay_on_hands",      title = "Lay on Hands",           spell = 633,   ids = { 633 },              spell_name = "Lay on Hands" },
        { key = "bop",               title = "Blessing of Protection", spell = 1022,  ids = { 1022, 5599, 10278 }, spell_name = "Blessing of Protection" },
        { key = "sac",               title = "Blessing of Sacrifice",  spell = 6940,  ids = { 6940, 20729 },      spell_name = "Blessing of Sacrifice" },
        { key = "hoj",               title = "Hammer of Justice",      spell = 853,   ids = { 853, 5588, 5589, 10308 }, spell_name = "Hammer of Justice" },
        { key = "divine_favor",      title = "Divine Favor",           spell = 20216, ids = { 20216 },            spell_name = "Divine Favor" },
        { key = "divine_protection", title = "Divine Protection",      spell = 498,   ids = { 498, 5573 },        spell_name = "Divine Protection" },
        { key = "freedom",           title = "Blessing of Freedom",    spell = 1044,  ids = { 1044 },             spell_name = "Blessing of Freedom" },
        { key = "avenging_wrath",    title = "Avenging Wrath",         spell = 31884, ids = { 31884 },            spell_name = "Avenging Wrath" },
        { key = "repentance",        title = "Repentance",             spell = 20066, ids = { 20066 },            spell_name = "Repentance" },
    },
    SHAMAN = {
        { key = "natures_swiftness",   title = "Nature's Swiftness",  spell = 16188,  ids = { 16188 },               spell_name = "Nature's Swiftness" },
        { key = "elemental_mastery",   title = "Elemental Mastery",   spell = 16166,  ids = { 16166 },               spell_name = "Elemental Mastery" },
        { key = "rage_of_the_farseer", title = "Rage of the Farseer", spell = 425336, ids = { 425336 },              spell_name = "Rage of the Farseer" },
        { key = "shamanistic_rage",    title = "Shamanistic Rage",    spell = 30823,  ids = { 30823 },               spell_name = "Shamanistic Rage" },
        { key = "grounding_totem",     title = "Grounding Totem",     spell = 8177,   ids = { 8177 },                spell_name = "Grounding Totem" },
        { key = "tremor_totem",        title = "Tremor Totem",        spell = 8143,   ids = { 8143 },                spell_name = "Tremor Totem" },
        { key = "mana_tide",           title = "Mana Tide Totem",     spell = 16190,  ids = { 16190, 17354, 17359 }, spell_name = "Mana Tide Totem" },
        { key = "bloodlust",           title = "Bloodlust",           spell = 2825,   ids = { 2825 },                spell_name = "Bloodlust" },
        { key = "heroism",             title = "Heroism",             spell = 32182,  ids = { 32182 },               spell_name = "Heroism" },
        { key = "totemic_recall",      title = "Totemic Recall",      spell = 36936,  ids = { 36936 },               spell_name = "Totemic Recall" },
        { key = "earthbind_totem",     title = "Earthbind Totem",     spell = 2484,   ids = { 2484 },                spell_name = "Earthbind Totem" },
    },
    DRUID = {
        { key = "barkskin",          title = "Barkskin",              spell = 22812,  ids = { 22812 },                           spell_name = "Barkskin" },
        { key = "frenzied_regen",    title = "Frenzied Regeneration", spell = 22842,  ids = { 22842, 22895, 22896 },             spell_name = "Frenzied Regeneration" },
        { key = "enrage",            title = "Enrage",                spell = 5229,   ids = { 5229 },                            spell_name = "Enrage" },
        { key = "innervate",         title = "Innervate",             spell = 29166,  ids = { 29166 },                           spell_name = "Innervate" },
        { key = "rebirth",           title = "Rebirth",               spell = 20484,  ids = { 20484, 20739, 20742, 20747, 20748 }, spell_name = "Rebirth" },
        { key = "bash",              title = "Bash",                  spell = 5211,   ids = { 5211, 6798, 8983 },                spell_name = "Bash" },
        { key = "dash",              title = "Dash",                  spell = 1850,   ids = { 1850, 9821 },                      spell_name = "Dash" },
        { key = "feral_charge",      title = "Feral Charge",          spell = 16979,  ids = { 16979 },                           spell_name = "Feral Charge" },
        { key = "challenging_roar",  title = "Challenging Roar",      spell = 5209,   ids = { 5209 },                            spell_name = "Challenging Roar" },
        { key = "natures_swiftness", title = "Nature's Swiftness",    spell = 17116,  ids = { 17116 },                           spell_name = "Nature's Swiftness" },
        { key = "berserk",           title = "Berserk",               spell = 417141, ids = { 417141, 50334 },                   spell_name = "Berserk" },
        { key = "growl",             title = "Growl",                 spell = 6795,   ids = { 6795 },                            spell_name = "Growl" },
    },
    ROGUE = {
        { key = "evasion",          title = "Evasion",          spell = 5277,    ids = { 5277 },                   spell_name = "Evasion" },
        { key = "sprint",           title = "Sprint",           spell = 2983,    ids = { 2983, 8696, 11305 },      spell_name = "Sprint" },
        { key = "vanish",           title = "Vanish",           spell = 1856,    ids = { 1856, 1857 },             spell_name = "Vanish" },
        { key = "kick",             title = "Kick",             spell = 1766,    ids = { 1766, 1767, 1768, 1769 }, spell_name = "Kick" },
        { key = "blind",            title = "Blind",            spell = 2094,    ids = { 2094 },                   spell_name = "Blind" },
        { key = "blade_flurry",     title = "Blade Flurry",     spell = 13877,   ids = { 13877 },                  spell_name = "Blade Flurry" },
        { key = "adrenaline_rush",  title = "Adrenaline Rush",  spell = 13750,   ids = { 13750 },                  spell_name = "Adrenaline Rush" },
        { key = "preparation",      title = "Preparation",      spell = 14185,   ids = { 14185 },                  spell_name = "Preparation" },
        { key = "cold_blood",       title = "Cold Blood",       spell = 14177,   ids = { 14177 },                  spell_name = "Cold Blood" },
        { key = "cloak_of_shadows", title = "Cloak of Shadows", spell = 31209,   ids = { 31209 },                  spell_name = "Cloak of Shadows" },
        { key = "shadowstep",       title = "Shadowstep",       spell = 36554,   ids = { 36554 },                  spell_name = "Shadowstep" },
        -- Death Mark is deliberately NOT a Utility slot: it is a Forever
        -- rotation finisher (CP>=4 in the APL) owned by the Main HUD cooldown
        -- face, and its on-target duration is owned by the aura debuff row.
        -- A Utility copy rendered the same GetSpellCooldown swipe twice.
        { key = "kidney_shot",      title = "Kidney Shot",      spell = 408,     ids = { 408, 8643 },              spell_name = "Kidney Shot" },
        { key = "gouge",            title = "Gouge",            spell = 1776,    ids = { 1776, 1777, 8629, 11285, 11286 }, spell_name = "Gouge" },
    },
}

--=========================================================================================
-- Racial Slots (2026-12-13, Forever racials build; spec bench/audit228_racials_2026-12-13.md)
--
-- Family-resolved like the consumables below: FOREVER carries the Forever
-- corpus-cast ids, CLASSIC (every other family, TBC included) carries the
-- classic-line ids. ids[1] is the primary (icon + cooldown query fallback);
-- a resolved slot contains ONLY its family's ids, so an id valid on another
-- family can never paint fake-ready here. An empty bucket is a fail-closed
-- skeleton (enumerates, known gate hides it, paint shows the unknown face).
-- `candidates` holds ids never resolved for a shipped class (currently only
-- the Priest Eureka! variant): carried on the template for the probe trail,
-- NEVER copied into a resolved slot's spell/ids, so they can never be
-- primary-resolved-ready on any family. Forever ids were DB2-verified
-- 2026-12-13 (bench/audit228_ids_web_2026-12-13.md BUILD-READY table);
-- disproven ids were removed entirely, CLASSIC buckets unchanged.
-- `races` gates the merge in UH.get_slots (UnitRace file token or localized
-- name, mirroring A.RACIAL keys in aura_icons.lua); an unreadable/secret
-- token falls back to the legacy ungated merge (see get_slots).
--=========================================================================================

-- THE canonical Berserking ladder (single definition site; audit G9). The
-- aura row's Troll list references this exact table (aura_icons.lua loads
-- after this file, SwedgeTimer.toc) and the aura suite pins the fallback
-- literal there to this set. Union of the two pre-existing ladders so no
-- consumer loses an id: UH {20554,26297,26635} + aura-only {20555,20557,
-- 20558} (ranged variants; names UNCONFIRMED offline, probe P2).
-- [classes/shaman.lua weave set is class-local and off-lane; see bench report.]
UH.BERSERKING_IDS = { 20554, 26297, 26635, 20555, 20557, 20558 }

UH.RACIAL_SLOTS = {
    { key = "racial_blood_fury",        title = "Blood Fury",           spell_name = "Blood Fury",           races = { "Orc" },
        ids_by_family = { FOREVER = { 20572, 33697, 33702, 23234 }, CLASSIC = { 20572, 33697, 33702, 23234 } } },
    -- Shatter Curse: the Forever Orc defensive racial. DB2-verified wowf
    -- 1.60.1.71309 (wago.tools SpellName/SpellMisc/SpellCooldowns/SpellEffect):
    -- name Shatter Curse, SpellIconFileDataID 136082, RecoveryTime 180 s,
    -- applies an 8 s immunity aura (EffectAura 87). No SpellClassOptions row
    -- (no class restriction). Forever bucket only; CLASSIC skeleton-hides.
    -- bench/swing_plus_shatter_2026-12-17.md carries the full citation.
    { key = "racial_shatter_curse",     title = "Shatter Curse",        spell_name = "Shatter Curse",        races = { "Orc" },
        ids_by_family = { FOREVER = { 1299026 }, CLASSIC = {} } },
    { key = "racial_berserking",        title = "Berserking",           spell_name = "Berserking",           races = { "Troll" },
        ids_by_family = { FOREVER = UH.BERSERKING_IDS, CLASSIC = UH.BERSERKING_IDS } },
    { key = "racial_war_stomp",         title = "War Stomp",            spell_name = "War Stomp",            races = { "Tauren" },
        ids_by_family = { FOREVER = { 20549 }, CLASSIC = { 20549 } } },
    -- Forever primary stays the classic 7744 (DB2-verified Forever id, wowf
    -- SpellName); the former Forever candidate was disproven (a Gnome
    -- Eureka! variant) and is carried nowhere.
    { key = "racial_wotfs",             title = "Will of the Forsaken", spell_name = "Will of the Forsaken", races = { "Undead", "Scourge" },
        ids_by_family = { FOREVER = { 7744 }, CLASSIC = { 7744 } } },
    -- DB2-verified Forever Stoneform is 20594 (same id as classic); the former
    -- Forever primary belongs to Eureka! (Warrior) - see the Eureka! slot below.
    { key = "racial_stoneform",         title = "Stoneform",            spell_name = "Stoneform",            races = { "Dwarf" },
        ids_by_family = { FOREVER = { 20594 }, CLASSIC = { 20594 } } },
    { key = "racial_escape_artist",     title = "Escape Artist",        spell_name = "Escape Artist",        races = { "Gnome" },
        ids_by_family = { FOREVER = { 20589 }, CLASSIC = { 20589 } } },
    -- DB2-verified Forever Eureka! variants are class-locked (SkillLine 753):
    -- Warrior 1259813, Rogue 1259812 (per-class primaries below). No variant
    -- exists for hunter/paladin/shaman/druid in wowf SpellName - those classes
    -- resolve skeleton on FOREVER, as on CLASSIC (no classic Eureka: the
    -- classic Gnome racial is Escape Artist above). 1259823 is the Priest
    -- variant - candidate-only, never resolved for a shipped class.
    { key = "racial_eureka",            title = "Eureka!",              spell_name = "Eureka!",              races = { "Gnome" },
        ids_by_class_family = {
            WARRIOR = { FOREVER = { 1259813 }, CLASSIC = {} },
            ROGUE   = { FOREVER = { 1259812 }, CLASSIC = {} },
        }, candidates = { 1259823 } },
    { key = "racial_shadowmeld",        title = "Shadowmeld",           spell_name = "Shadowmeld",           races = { "NightElf", "Night Elf" },
        ids_by_family = { FOREVER = { 20580, 58984 }, CLASSIC = { 20580, 58984 } } },
    { key = "racial_elunes_light",      title = "Elune's Light",        spell_name = "Elune's Light",        races = { "NightElf", "Night Elf" },
        ids_by_family = { FOREVER = { 1259799 }, CLASSIC = {} } },
    -- DB2-verified Forever Will to Survive 1259718 (SkillLine 754) is primary;
    -- the former candidates are disproven (one is a Dwarf passive, the other
    -- is absent from the Forever SpellName/SkillLineAbility) and are carried
    -- nowhere. CLASSIC stays skeleton, exactly as shipped.
    { key = "racial_will_to_survive",   title = "Will to Survive",      spell_name = "Will to Survive",      races = { "Human" },
        ids_by_family = { FOREVER = { 1259718 }, CLASSIC = {} } },
    { key = "racial_perception",        title = "Perception",           spell_name = "Perception",           races = { "Human" },
        ids_by_family = { FOREVER = { 20600 }, CLASSIC = { 20600 } } },
    { key = "racial_gift_of_the_naaru", title = "Gift of the Naaru",    spell_name = "Gift of the Naaru",    races = { "Draenei" },
        ids_by_family = { FOREVER = { 28880 }, CLASSIC = { 28880 } } },
    { key = "racial_arcane_torrent",    title = "Arcane Torrent",       spell_name = "Arcane Torrent",       races = { "BloodElf" },
        ids_by_family = { FOREVER = { 28730 }, CLASSIC = { 28730 } } },
    -- Read Leyline: DB2-verified High Order Skyborne active 1259705 promoted
    -- from candidate to the resolved FOREVER id. High Order Skyborne only.
    { key = "racial_read_leyline",      title = "Read Leyline",         spell_name = "Read Leyline",         races = { "HighOrderSkyborne", "High Order Skyborne" },
        ids_by_family = { FOREVER = { 1259705 }, CLASSIC = {} } },
    -- Skysight: DB2-verified Windshaper Skyborne active 1259686 (its buff is
    -- Elemental Blessing, aura-side). Windshaper-gated; tokens as shipped in
    -- aura_icons.lua. Skyborne variant tokens remain UNCONFIRMED (DB2
    -- ClientFileString is "Skyborne" for both variants) - an unmatched token
    -- falls back to the legacy ungated merge in get_slots, never to a guess.
    { key = "racial_skysight",          title = "Skysight",             spell_name = "Skysight",             races = { "WindshaperSkyborne", "Windshaper Skyborne", "Windshaper" },
        ids_by_family = { FOREVER = { 1259686 }, CLASSIC = {} } },
    -- Walk on Air: DB2-verified Skyborne active 1259416, BOTH variants gated
    -- (tokens as shipped in aura_icons.lua; same UNCONFIRMED-token residual).
    { key = "racial_walk_on_air",       title = "Walk on Air",          spell_name = "Walk on Air",          races = { "HighOrderSkyborne", "High Order Skyborne", "WindshaperSkyborne", "Windshaper Skyborne", "Windshaper" },
        ids_by_family = { FOREVER = { 1259416 }, CLASSIC = {} } },
}

--=========================================================================================
-- Common Consumable Slots (2026-12-13, HU-12: operator ruled YES)
--
-- Item-based by design: the APL corpus rows are item casts (`castSpell itemId`,
-- `other.*_potion`, `offensivePotId`), and the documented item cooldown/count/icon
-- readers exist on both branches (origin/forever ItemDocumentation.lua:434
-- C_Item.GetItemCooldown triple, no SecretWhen* predicate; classic_era
-- ContainerDocumentation.lua:292 C_Container.GetItemCooldown + the deprecated
-- global alias Deprecated_ItemScript.lua:52). The spell use-effect ids cited for
-- the practice common abilities (classes/*.lua, e.g. healing potion 439 ladder)
-- are NOT slot-known spellbook spells, so a spell slot would hide forever.
--
-- Family-aware resolution (one global id list is never applied to all families):
-- bucket = FOREVER | TBC | CLASSIC (ERA/WRATH/CATA/MISTS/RETAIL/UNKNOWN). An empty
-- bucket is a fail-closed skeleton: the resolved slot carries no items, layout
-- hides it like an unlearned racial, and paint (design preview / forced) shows
-- the desaturated unknown face - never a fabricated ready state. Every numeric
-- id below is cited at its row; anything without a corpus cite is left empty
-- for its bucket rather than guessed (probes named in
-- bench/buildout228_consumables_2026-12-13.md).
--=========================================================================================
UH.CONSUMABLE_SLOTS = {
    -- Healing (health-restoring) potion. FOREVER resolved from wowf DB2
    -- ItemSparse (bench/audit228_ids_web_2026-12-13.md A1): Major Healing
    -- Potion 13446 with the lower ladder 3928/1710/929/858/118, ascending
    -- weakest-first exactly like the warrior rage DPS ladder below (paint
    -- shows the first carried item). CLASSIC: no numeric name->item cite in
    -- the classic corpora - skeleton. TBC 22797: cast at <=30% health
    -- immediately after the cited healthstone 22105 in
    -- docs/apls_tbc_2026-12-10 warrior/protection/default.apl.json:20-21
    -- and druid/feralbear/default.apl.json:16-17 (corpus-role inference,
    -- INFERRED not name-confirmed; probe GetItemInfo(22797) in report).
    { key = "consumable_healing_potion", title = "Healing Potion", kind = "item",
        items = { FOREVER = { 118, 858, 929, 1710, 3928, 13446 }, TBC = { 22797 }, CLASSIC = {} } },
    -- DPS (offensive) potion: the item differs by class/role in every corpus.
    -- FOREVER: warrior/druid rage ladder 5631/5633/13442 (selectedPotion
    -- "Offensive Potion: Rage", warrior/dps/arms.apl.json:69-70; druid presets
    -- name MightyRagePotion feralbear/presets.ts:48, feralcat/presets.ts:41);
    -- spellblasting 250937 (warlock/dps/builds offensivePotId numeric +
    -- warlock/dps/presets.ts:82 offensivePotId = MajorSpellblastingPotion).
    -- Rogue/hunter Forever offensive is the Frenzy ladder, DB2-verified in
    -- wowf ItemSparse (audit A2): Major Frenzy Potion 250943 with lower tiers
    -- 250938-250942, ascending weakest-first like the rage ladder above.
    -- TBC: potId numerics with name comments in presets.ts
    -- (22838 Haste Potion hunter/dps/presets.ts:270 + shaman/enhancement:146;
    -- 22839 Destruction Potion shaman/elemental:126; 22849 Ironshield
    -- druid/feralbear:114 + paladin/protection:127; warrior shared/presets.ts:42,
    -- rogue/dps/presets.ts:65, paladin/retribution/presets.ts:134 carry 22838).
    { key = "consumable_dps_potion", title = "DPS Potion", kind = "item",
        items_by_class = {
            WARRIOR = { FOREVER = { 5631, 5633, 13442 },       TBC = { 22838, 22849 }, CLASSIC = {} },
            ROGUE   = { FOREVER = { 250938, 250939, 250940, 250941, 250942, 250943 }, TBC = { 22838 },        CLASSIC = {} },
            HUNTER  = { FOREVER = { 250938, 250939, 250940, 250941, 250942, 250943 }, TBC = { 22838 },        CLASSIC = {} },
            PALADIN = { FOREVER = { 250937 },                  TBC = { 22838, 22849 }, CLASSIC = {} },
            SHAMAN  = { FOREVER = { 250937 },                  TBC = { 22838, 22839 }, CLASSIC = {} },
            DRUID   = { FOREVER = { 5631, 5633, 13442, 250937 }, TBC = { 22838, 22849 }, CLASSIC = {} },
        } },
    -- Healthstone. FOREVER 9421 (MajorHealthstone9421 name-encoded,
    -- druid/feralbear/presets.ts:38 + warrior/protection/presets.ts:110, cast
    -- warrior/protection/default.apl.json:23). TBC 22105 (// Healthstone
    -- druid/feralbear/presets.ts:115) + 22788 (conjuredId, warrior/shared/
    -- presets.ts:45, shaman/enhancement/presets.ts:150, warlock/dps/presets.ts:229).
    -- CLASSIC (Era/Wrath/...): no Era-corpus numeric cite in this repo - skeleton.
    { key = "consumable_healthstone", title = "Healthstone", kind = "item",
        items = { FOREVER = { 9421 }, TBC = { 22105, 22788 }, CLASSIC = {} } },
    -- Thistle Tea (rogue energy restore). FOREVER 7676: wowf DB2 ItemSparse
    -- 1.60.1.71091 names item 7676 "Thistle Tea" (orchestrator-verified;
    -- bench/audit228_reminders_2026-12-13 §7 filed gap). Rogue-only: the
    -- classes gate keeps the slot out of every other class's merged list (and
    -- its dashboard card). CLASSIC/TBC: no classic-family id cited in the
    -- audit - skeleton + probe (GetItemInfo(7676) on a classic client; named
    -- in bench/buildout228_weapon_enchants_2026-12-13.md).
    { key = "consumable_thistle_tea", title = "Thistle Tea", kind = "item", classes = { ROGUE = true },
        items_by_class = {
            ROGUE = { FOREVER = { 7676 }, TBC = {}, CLASSIC = {} },
        } },
}

local function consumable_bucket(family)
    if family == "FOREVER" then
        return "FOREVER"
    end
    if family == "TBC" then
        return "TBC"
    end
    return "CLASSIC"
end

-- Resolve one consumable template for (class, family) into a live slot copy
-- { key, title, kind = "item", items = {...} }. The template is never mutated
-- (merged_slots_cache holds the resolved copy). family defaults to the running
-- client's st.family; tests pass it explicitly.
function UH.resolve_consumable_slot(template, class, family)
    local bucket = consumable_bucket(family or st.family)
    local src = nil
    if type(template) == "table" and type(template.items_by_class) == "table" then
        local per = template.items_by_class[class]
        src = type(per) == "table" and per[bucket] or nil
    elseif type(template) == "table" and type(template.items) == "table" then
        src = template.items[bucket]
    end
    local out = { key = template and template.key, title = template and template.title,
        kind = "item", items = {} }
    if type(src) == "table" then
        for i = 1, #src do
            out.items[i] = src[i]
        end
    end
    return out
end

-- Resolved item ids for a consumable key (test/inspection seam; {} = skeleton).
function UH.consumable_items_for(key, class, family)
    for i = 1, #UH.CONSUMABLE_SLOTS do
        local t = UH.CONSUMABLE_SLOTS[i]
        if t.key == key then
            return UH.resolve_consumable_slot(t, class, family).items
        end
    end
    return {}
end

--=========================================================================================
-- Racial family resolution + race-token read (2026-12-13)
--=========================================================================================
local function racial_bucket(family)
    if family == "FOREVER" then
        return "FOREVER"
    end
    return "CLASSIC"
end

-- Resolve one RACIAL_SLOTS template for a family into a live slot copy
-- { key, title, spell_name, races, spell, ids[, skeleton][, candidates] }.
-- spell = ids[1] of the family's bucket; an empty/absent bucket resolves to
-- a skeleton (spell=nil, ids={}, skeleton=true) that enumerates but can
-- never be known/ready. candidates are copied for inspection only - no
-- consumer reads them as spell/ids. The template is never mutated.
-- A template carrying ids_by_class_family (Eureka!-style class-locked
-- variants) resolves from the class entry instead; a class with no entry
-- (or no class given) resolves skeleton - fail-closed, never another
-- class's variant.
-- family defaults to the running client's st.family; tests pass it explicitly.
function UH.resolve_racial_slot(template, family, class)
    local bucket = racial_bucket(family or st.family)
    local src = nil
    if type(template) == "table" and type(template.ids_by_class_family) == "table" then
        local per = type(class) == "string" and template.ids_by_class_family[class] or nil
        src = type(per) == "table" and per[bucket] or nil
    elseif type(template) == "table" and type(template.ids_by_family) == "table" then
        src = template.ids_by_family[bucket]
    end
    local out = {
        key = template and template.key,
        title = template and template.title,
        spell_name = template and template.spell_name,
        races = {},
        ids = {},
    }
    if type(template) == "table" and type(template.races) == "table" then
        for i = 1, #template.races do
            out.races[i] = template.races[i]
        end
    end
    if type(src) == "table" and #src > 0 then
        for i = 1, #src do
            out.ids[i] = src[i]
        end
        out.spell = src[1]
    else
        out.skeleton = true
    end
    if type(template) == "table" and type(template.candidates) == "table" then
        out.candidates = {}
        for i = 1, #template.candidates do
            out.candidates[i] = template.candidates[i]
        end
    end
    return out
end

-- Resolved racial slot for a key (test/inspection seam; nil = unknown key).
-- class matters only for ids_by_class_family templates (Eureka!); omit it
-- there and the slot resolves skeleton for every class.
function UH.racial_slot_for(key, family, class)
    for i = 1, #UH.RACIAL_SLOTS do
        local t = UH.RACIAL_SLOTS[i]
        if t.key == key then
            return UH.resolve_racial_slot(t, family, class)
        end
    end
    return nil
end

-- Player race tokens via the house rawget seam (aura_icons.lua
-- A.player_race_tokens, :697-713): compat.lua has NO UnitRace wrapper
-- (verified by grep; a wrapper is filed in the bench report, not added
-- here), so UH mirrors the aura read exactly - rawget(_G,"UnitRace")
-- pcall'd, secret values refused via api.is_secret before any use.
-- Returns (file_token, localized) or (nil, nil) when unreadable/secret.
function UH.player_race_tokens()
    local read = rawget(_G, "UnitRace")
    if type(read) ~= "function" then
        return nil, nil
    end
    local ok, localized, file_token = pcall(read, "player")
    if not ok then
        return nil, nil
    end
    local function clean(v)
        if type(v) ~= "string" then
            return nil
        end
        if type(api.is_secret) == "function" then
            local sok, secret = pcall(api.is_secret, v)
            if not sok or secret == true then
                return nil
            end
        end
        return v
    end
    return clean(file_token), clean(localized)
end

-- Cache/icon signature for the current tokens: nil when unreadable (legacy
-- ungated merge), else "file|localized" with either side possibly empty.
function UH.race_signature()
    local file_token, localized = UH.player_race_tokens()
    if file_token == nil and localized == nil then
        return nil
    end
    return (file_token or "") .. "|" .. (localized or "")
end

local function slot_matches_race(template, file_token, localized)
    local races = type(template) == "table" and template.races or nil
    if type(races) ~= "table" then
        return false
    end
    for i = 1, #races do
        if races[i] == file_token or races[i] == localized then
            return true
        end
    end
    return false
end

--=========================================================================================
-- Module State
--=========================================================================================
UH.frame = UH.frame or nil
UH.driver = UH.driver or nil
UH.icons = UH.icons or {}
UH.ready = UH.ready or false
UH.inert = UH.inert or false
UH.pending_create = UH.pending_create or false
UH.known_cache = UH.known_cache or {}
UH.known_names = UH.known_names or {}
UH.design_registered = UH.design_registered or false
UH.update_elapsed = 0
UH.built_race_signature = UH.built_race_signature or "?"
UH.race_rebuilds = UH.race_rebuilds or 0 -- session count of successful race rebuilds (diag receipt; initial build not counted)
-- Diag observability (diag expansion P1 residual 3 + P2 face counts): last_tick_at
-- is stamped by UH.update on every attempt (diag drv line); face_counts is the
-- shown/hidden recount the update loop already walks (diag util2 tokens).
-- Observe-only: no paint or layout decision reads either field.
UH.last_tick_at = UH.last_tick_at or nil
UH.face_counts = UH.face_counts or nil

if st.guard and type(st.guard.label) == "function" then
    st.guard.label("utility_hud", "Utility HUD")
end

--=========================================================================================
-- Config & Helpers
--=========================================================================================
local function class_db(self)
    self = self or ST
    if type(self) == "table" and type(self.get_class_table) == "function" then
        local t = self:get_class_table()
        if type(t) == "table" then
            return t
        end
    end
    return {}
end

local function cfg_val(db, key)
    if type(db) == "table" and db[key] ~= nil then
        return db[key]
    end
    return UH.DEFAULTS[key]
end

local function spell_icon(spell_id)
    if not spell_id or type(api.GetSpellInfo) ~= "function" then
        return nil
    end
    local ok, _, _, icon = pcall(api.GetSpellInfo, spell_id)
    if not ok then
        return nil
    end
    if type(api.is_secret) == "function" and api.is_secret(icon) then
        return nil
    end
    return icon
end

local function item_icon(item_id)
    if not item_id or type(api.GetItemIcon) ~= "function" then
        return nil
    end
    local ok, icon = pcall(api.GetItemIcon, item_id)
    if not ok then
        return nil
    end
    if type(api.is_secret) == "function" and api.is_secret(icon) then
        return nil
    end
    return icon
end

-- Read one item's (count, start, duration, restricted) through compat only.
-- count nil = unknown (compat contract); restricted comes from compat's
-- additive 4th return, so a secret read is never confused with "ready".
local function read_item(item_id)
    local count = nil
    if type(api.GetItemCount) == "function" then
        local ok, c = pcall(api.GetItemCount, item_id)
        if ok and type(c) == "number" then
            count = c
        end
    end
    local start_t, dur
    local restricted = true
    if type(api.GetItemCooldown) == "function" then
        local ok, s, d, _, r = pcall(api.GetItemCooldown, item_id)
        if ok then
            start_t, dur, restricted = s, d, r
        end
    end
    return count, start_t, dur, restricted == true
end

local function format_cd_text(remaining)
    if type(remaining) ~= "number" or remaining <= 0 then
        return ""
    end
    if remaining >= 60 then
        return string.format("%dm", ceil(remaining / 60))
    end
    return string.format("%d", ceil(remaining))
end

local function slot_query(slot)
    local name = slot.spell_name or slot.title
    local id = slot.spell
    if type(api.get_spell_query) == "function" then
        return api.get_spell_query(name, id)
    end
    return id or name
end

-- Item-slot known gate (consumables): bag contents, not the spellbook.
--   * no resolved items (skeleton bucket) -> false (hidden everywhere; the
--     slot still enumerates in get_slots/dashboard and paints the unknown
--     face if ever displayed)
--   * any readable count > 0 -> true
--   * any unknown count / restricted cooldown -> true (fail-visible, the
--     spell unknown rule)
--   * otherwise a live cooldown on any tracked item keeps it visible
--     (post-use: the last potion was just drunk, its CD still matters)
local function compute_item_known(slot)
    local ids = slot.items
    if type(ids) ~= "table" or #ids == 0 then
        return false
    end
    local unknown = false
    for i = 1, #ids do
        local count, _, _, restricted = read_item(ids[i])
        if count == nil or restricted then
            unknown = true
        elseif count > 0 then
            return true
        end
    end
    if unknown then
        return true
    end
    for i = 1, #ids do
        local _, start_t, dur, restricted = read_item(ids[i])
        if restricted then
            return true
        end
        if type(start_t) == "number" and type(dur) == "number" and start_t > 0 and dur > GCD_MAX then
            return true
        end
    end
    return false
end

local function compute_spell_known(slot)
    if type(slot) ~= "table" then
        return true
    end
    if slot.kind == "item" then
        return compute_item_known(slot)
    end
    -- Fail-closed skeleton (unresolved family/candidate racial): hidden like
    -- an unlearned spell, never fail-visible - an unverified id must not
    -- reach the paint path where an unknown read could paint fake-ready.
    if slot.skeleton == true then
        return false
    end
    local ids = slot.ids
    if type(ids) == "table" and type(api.is_spell_known) == "function" then
        for i = 1, #ids do
            local ok, known = pcall(api.is_spell_known, ids[i])
            if ok and known == true then
                return true
            end
        end
    end
    local q = slot_query(slot)
    local fb = type(slot.spell) == "number" and slot.spell or nil
    if q == nil and fb == nil then
        return true
    end
    if type(api.is_spell_known_state) == "function" then
        local known, state = api.is_spell_known_state(q, fb)
        if state == "unknown" and fb and fb ~= q then
            known, state = api.is_spell_known_state(fb)
        end
        if state == "unknown" then
            return true
        end
        return known == true
    end
    if type(api.is_spell_known) == "function" then
        local ok, known = pcall(api.is_spell_known, q, fb)
        if (not ok or known == nil) and fb and fb ~= q then
            ok, known = pcall(api.is_spell_known, fb)
        end
        if not ok or known == nil then
            return true
        end
        return known == true
    end
    return true
end

local function is_slot_known(slot)
    if type(slot) == "table" and slot.kind == "item" then
        -- Bag counts change without SPELLS_CHANGED; never cache item slots
        -- (layout re-runs on BAG_UPDATE_DELAYED, see UH.init).
        return compute_item_known(slot)
    end
    local key = slot and slot.key
    if not key then
        return true
    end
    local cached = UH.known_cache[key]
    if cached ~= nil then
        return cached
    end
    local known = compute_spell_known(slot)
    UH.known_cache[key] = known
    return known
end

function UH.invalidate_known_cache()
    for k in pairs(UH.known_cache) do
        UH.known_cache[k] = nil
    end
end

local merged_slots_cache = {}
-- Merge base + racials + consumables for (class, family, race). The cache
-- key carries class|bucket|race-signature, so a token transition
-- unreadable -> readable (or a race change) rebuilds instead of serving
-- the stale ungated list, while a stable signature reuses the same table.
-- Readable race: only that race's racials merge (file token or localized
-- name against the template's races). Unreadable/secret race: the legacy
-- ungated merge (fail-open-to-legacy) - never an empty racial section
-- caused by secrecy alone; the known gate still hides unlearned spells.
-- family defaults to st.family; tests pass it explicitly.
function UH.get_slots(class, family)
    if type(class) ~= "string" or not UH.SLOTS[class] then
        return nil
    end
    local bucket = racial_bucket(family or st.family)
    local file_token, localized = UH.player_race_tokens()
    local readable = file_token ~= nil or localized ~= nil
    local sig = readable and ((file_token or "") .. "|" .. (localized or "")) or "?"
    local cache_key = class .. "|" .. bucket .. "|" .. sig
    if not merged_slots_cache[cache_key] then
        local out = {}
        local base = UH.SLOTS[class]
        for i = 1, #base do
            out[#out + 1] = base[i]
        end
        for i = 1, #UH.RACIAL_SLOTS do
            local template = UH.RACIAL_SLOTS[i]
            if not readable or slot_matches_race(template, file_token, localized) then
                out[#out + 1] = UH.resolve_racial_slot(template, family or st.family, class)
            end
        end
        for i = 1, #UH.CONSUMABLE_SLOTS do
            local template = UH.CONSUMABLE_SLOTS[i]
            -- Class-locked templates (e.g. Thistle Tea, rogue-only) merge only
            -- for their class: other classes never enumerate a dead skeleton
            -- card for an item they cannot use.
            if type(template.classes) ~= "table" or template.classes[class] == true then
                out[#out + 1] = UH.resolve_consumable_slot(template, class)
            end
        end
        merged_slots_cache[cache_key] = out
    end
    return merged_slots_cache[cache_key]
end

function UH.options_visible(self)
    local target = self or ST
    local cls = type(target) == "table" and target.player_class or nil
    if type(cls) ~= "string" then
        return false
    end
    return UH.SLOTS[cls] ~= nil
end

function UH.should_show(self)
    self = self or ST
    if self.db and self.db.profile and self.db.profile.enabled == false then
        return false
    end
    local db = class_db(self)
    if db.class_enabled == false then
        return false
    end
    if db.utility_hud_enabled == false then
        return false
    end
    local cls = self.player_class
    if type(cls) ~= "string" or not UH.SLOTS[cls] then
        return false
    end
    if db.utility_hud_locked == false then
        return true
    end
    local vis = cfg_val(db, "utility_hud_visibility_key")
    if vis == "in_combat" then
        return self.in_combat == true
    elseif vis == "in_combat_or_target" then
        if self.in_combat == true then
            return true
        end
        local u_exists = rawget(_G, "UnitExists")
        local u_attack = rawget(_G, "UnitCanAttack")
        if type(u_exists) == "function" and type(u_attack) == "function" then
            return (u_exists("target") and u_attack("player", "target")) and true or false
        end
        return false
    end
    return true
end

--=========================================================================================
-- Forever Secret-Safe Native Duration-Object Sink
--=========================================================================================
local function forever_native_enabled()
    return st.family == "FOREVER" and type(api.get_spell_cooldown_duration) == "function"
end

local function prepare_text_binding(icon)
    if icon.text_binding ~= nil then
        return icon.text_binding
    end
    if icon.text_binding_failed then
        return nil
    end
    if type(api.create_duration_text_binding) ~= "function"
        or type(api.create_duration_number_formatter) ~= "function" then
        icon.text_binding_failed = true
        return nil
    end
    local ok_b, binding = pcall(api.create_duration_text_binding)
    local ok_f, formatter = pcall(api.create_duration_number_formatter)
    if not ok_b or binding == nil or not ok_f or formatter == nil then
        icon.text_binding_failed = true
        return nil
    end
    local applied = pcall(function()
        binding:SetFontString(icon.native_text or icon.text)
        binding:SetFormatter(formatter)
        binding:SetUpdateInterval(TICK)
        binding:SetZeroDurationText("")
        binding:SetExpiredText("")
    end)
    if not applied then
        icon.text_binding_failed = true
        return nil
    end
    icon.text_binding = binding
    return binding
end

local function update_text_color_curve(binding, icon)
    if type(api.create_duration_text_color_curve) ~= "function" then
        return
    end
    if icon.text_curve_set then
        return
    end
    local ok, curve, property = pcall(api.create_duration_text_color_curve, WARN_SECONDS,
        { r = COLOR_WARN_TEXT[1], g = COLOR_WARN_TEXT[2], b = COLOR_WARN_TEXT[3], a = 1 },
        { r = COLOR_TEXT[1], g = COLOR_TEXT[2], b = COLOR_TEXT[3], a = 1 })
    if not ok or curve == nil then
        return
    end
    local applied = pcall(function()
        binding:SetTextColorCurve(curve, property)
    end)
    if applied then
        icon.text_curve_set = true
    end
end

local function release_text_binding(icon)
    if icon.text_binding ~= nil and icon.text_binding_owned then
        pcall(icon.text_binding.Disable, icon.text_binding)
        icon.text_binding_owned = false
        icon.text_value = nil
    end
    if icon.native_text ~= nil then
        icon.native_text:Hide()
    end
end

local function suppress_external_cd_text(icon)
    if icon.cooldown.SetHideCountdownNumbers then
        icon.cooldown:SetHideCountdownNumbers(true)
    end
    icon.cooldown.noCooldownCount = true
    icon.cooldown.noOCC = true
    icon.cooldown.hideText = true
    icon.noCooldownCount = true
    icon.noOCC = true
    icon.hideText = true
end

--=========================================================================================
-- Frame & Icon Construction
--=========================================================================================
local function apply_icon_shadow(text)
    if text == nil then
        return
    end
    if type(text.SetShadowColor) == "function" then
        pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    end
    if type(text.SetShadowOffset) == "function" then
        pcall(text.SetShadowOffset, text, 1, -1)
    end
end

local function apply_icon_font(icon, db)
    local font_key = cfg_val(db, "utility_hud_font")
    local size = tonumber(cfg_val(db, "utility_hud_text_size")) or 13
    local outline_key = cfg_val(db, "utility_hud_text_outline")
    local outline = type(outline_key) == "string" and OUTLINE_MAP[outline_key] or "OUTLINE"
    local path = st.utils and st.utils.fetch_font_path and st.utils.fetch_font_path(font_key) or nil
    if st.utils and st.utils.apply_font then
        st.utils.apply_font(icon.text, path, size, outline)
        if icon.native_text then
            st.utils.apply_font(icon.native_text, path, size, outline)
        end
        -- v2.3.0 parity with Class Tools: restyle the stack count too (it used
        -- to stay at the creation font) and give all three strings the house
        -- 1px shadow fallback for outline=none users.
        if icon.count_text then
            st.utils.apply_font(icon.count_text, path, max(10, size - 2), outline)
        end
    end
    apply_icon_shadow(icon.text)
    apply_icon_shadow(icon.native_text)
    apply_icon_shadow(icon.count_text)
end

local function create_icon(parent, slot, index, db)
    local f = CreateFrame("Frame", addon_name .. "UtilityHudIcon" .. index, parent)
    f.slot = slot

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(COLOR_BG[1], COLOR_BG[2], COLOR_BG[3], COLOR_BG[4])

    f.texture = f:CreateTexture(nil, "ARTWORK")
    f.texture:SetAllPoints()
    f.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local default_tex = slot.kind == "item"
        and (type(slot.items) == "table" and item_icon(slot.items[1]) or nil)
        or spell_icon(slot.spell)
    f.default_texture = default_tex
    if default_tex ~= nil then
        f.texture:SetTexture(default_tex)
    end

    f.borders = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local b = f:CreateTexture(nil, "OVERLAY")
        b:SetColorTexture(COLOR_BORDER[1], COLOR_BORDER[2], COLOR_BORDER[3], COLOR_BORDER[4])
        f.borders[side] = b
    end

    f.cooldown = CreateFrame("Cooldown", addon_name .. "UtilityHudCd" .. index, f, "CooldownFrameTemplate")
    f.cooldown:SetAllPoints()
    f.cooldown:SetDrawEdge(false)
    f.cooldown:Hide()

    f.text_overlay = CreateFrame("Frame", nil, f)
    f.text_overlay:SetAllPoints()
    f.text_overlay:SetFrameLevel(f.cooldown:GetFrameLevel() + 2)

    f.text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.text:SetPoint("CENTER", f.text_overlay, "CENTER", 0, 0)
    f.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.text:Hide()

    f.native_text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.native_text:SetPoint("CENTER", f.text_overlay, "CENTER", 0, 0)
    f.native_text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.native_text:Hide()

    f.count_text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.count_text:SetPoint("BOTTOMRIGHT", f.text_overlay, "BOTTOMRIGHT", -1, 1)
    if type(f.count_text.SetFont) == "function" then
        pcall(f.count_text.SetFont, f.count_text, "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
    end
    f.count_text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.count_text:Hide()

    apply_icon_font(f, db)
    f:Hide()
    return f
end

local function layout_icon_borders(icon, border_size)
    local b = max(0, floor(border_size or 1))
    local borders = icon.borders
    if not borders then
        return
    end
    for _, tex in pairs(borders) do
        if b == 0 then
            tex:Hide()
        else
            tex:Show()
        end
    end
    if b == 0 then
        return
    end
    borders.TOP:ClearAllPoints()
    borders.TOP:SetPoint("TOPLEFT", icon, "TOPLEFT", -b, b)
    borders.TOP:SetPoint("TOPRIGHT", icon, "TOPRIGHT", b, b)
    borders.TOP:SetHeight(b)

    borders.BOTTOM:ClearAllPoints()
    borders.BOTTOM:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", -b, -b)
    borders.BOTTOM:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", b, -b)
    borders.BOTTOM:SetHeight(b)

    borders.LEFT:ClearAllPoints()
    borders.LEFT:SetPoint("TOPLEFT", icon, "TOPLEFT", -b, 0)
    borders.LEFT:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", -b, 0)
    borders.LEFT:SetWidth(b)

    borders.RIGHT:ClearAllPoints()
    borders.RIGHT:SetPoint("TOPRIGHT", icon, "TOPRIGHT", b, 0)
    borders.RIGHT:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", b, 0)
    borders.RIGHT:SetWidth(b)
end

--=========================================================================================
-- Layout & Settings
--=========================================================================================
function UH.layout(self)
    local frame = UH.frame
    if not frame then
        return
    end
    local db = class_db(self)
    local designing = db.utility_hud_locked == false
    local size = max(12, tonumber(cfg_val(db, "utility_hud_icon_size")) or 28)
    local spacing = max(0, tonumber(cfg_val(db, "utility_hud_spacing")) or 3)
    local orient = cfg_val(db, "utility_hud_orientation") or "grid"
    local cols = max(1, floor(tonumber(cfg_val(db, "utility_hud_cols")) or 6))
    local border = max(0, floor(tonumber(cfg_val(db, "utility_hud_border_size")) or 1))

    local visible = {}
    for i = 1, #UH.icons do
        local icon = UH.icons[i]
        local want
        if designing then
            want = #visible < PREVIEW_COUNT
        else
            -- Per-ability dashboard switch (2026-12-12): utility_hud_show_<key>
            -- nil-safe (absent = shown, == false hides). rawget only - a plain
            -- read of a missing key on the '**' class row materialises junk.
            want = is_slot_known(icon.slot)
                and rawget(db, "utility_hud_show_" .. tostring(icon.slot.key)) ~= false
        end
        if want then
            visible[#visible + 1] = icon
        else
            icon:Hide()
            if icon.cooldown then
                icon.cooldown:Hide()
            end
            release_text_binding(icon)
        end
    end

    local count = #visible
    if count == 0 then
        frame:SetSize(size, size)
        return
    end

    local used_cols, used_rows
    if orient == "horizontal" then
        used_cols = count
        used_rows = 1
    elseif orient == "vertical" then
        used_cols = 1
        used_rows = count
    else
        used_cols = count < cols and count or cols
        used_rows = ceil(count / used_cols)
    end

    local total_w = used_cols * size + (used_cols - 1) * spacing
    local total_h = used_rows * size + (used_rows - 1) * spacing
    frame:SetSize(max(1, total_w), max(1, total_h))

    for i = 1, count do
        local icon = visible[i]
        local col, row
        if orient == "horizontal" then
            col, row = i - 1, 0
        elseif orient == "vertical" then
            col, row = 0, i - 1
        else
            col = (i - 1) % used_cols
            row = floor((i - 1) / used_cols)
        end
        icon:SetSize(size, size)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", col * (size + spacing), -row * (size + spacing))
        layout_icon_borders(icon, border)
        icon:Show()
    end
end

function UH.save_position(self)
    local frame = UH.frame
    if not frame or type(frame.GetCenter) ~= "function" then
        return
    end
    local cx, cy = frame:GetCenter()
    local ux, uy
    if type(UIParent.GetCenter) == "function" then
        ux, uy = UIParent:GetCenter()
    end
    if type(cx) ~= "number" or type(cy) ~= "number" or type(ux) ~= "number" or type(uy) ~= "number" then
        return
    end
    if type(api.is_secret) == "function"
        and (api.is_secret(cx) or api.is_secret(cy) or api.is_secret(ux) or api.is_secret(uy)) then
        return
    end
    local fs = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
    local us = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local s = (type(fs) == "number" and type(us) == "number" and us > 0) and (fs / us) or 1
    local db = class_db(self)
    db.utility_hud_x = floor((cx * s - ux) + 0.5)
    db.utility_hud_y = floor((cy * s - uy) + 0.5)
    UH.apply_settings(self)
end

function UH.apply_settings(self)
    self = self or ST
    local frame = UH.frame
    if not frame then
        return
    end
    local db = class_db(self)
    local scale = tonumber(cfg_val(db, "utility_hud_scale")) or 1
    if scale <= 0 then
        scale = 1
    end
    local x = tonumber(cfg_val(db, "utility_hud_x")) or UH.DEFAULTS.utility_hud_x
    local y = tonumber(cfg_val(db, "utility_hud_y")) or UH.DEFAULTS.utility_hud_y

    if type(frame.EnableMouse) == "function" then
        frame:EnableMouse(db.utility_hud_locked == false)
    end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x / scale, y / scale)

    for i = 1, #UH.icons do
        apply_icon_font(UH.icons[i], db)
    end

    UH.layout(self)
    UH.update(self)
end

--=========================================================================================
-- Painting & Tick Update
--=========================================================================================
local function paint_preview(icon, index, now, db)
    if not icon.default_texture then
        local tex = spell_icon(icon.slot.spell)
        if tex == nil and icon.slot.kind == "item" and type(icon.slot.items) == "table" then
            tex = item_icon(icon.slot.items[1])
        end
        if tex then
            icon.default_texture = tex
            icon.texture:SetTexture(tex)
        end
    end
    release_text_binding(icon)
    icon.texture:SetDesaturated(false)
    local cycle = 12
    local phase = (now + index * 2) % cycle
    if phase < 8 then
        local rem = 8 - phase
        icon.cooldown:SetCooldown(now - (8 - rem), 8)
        icon.cooldown:Show()
        if cfg_val(db, "utility_hud_show_text") ~= false then
            icon.text:SetText(format_cd_text(rem))
            if rem < WARN_SECONDS then
                icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
            else
                icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
            end
            icon.text:Show()
        else
            icon.text:Hide()
        end
    else
        icon.cooldown:Hide()
        icon.text:Hide()
    end
end

local COLOR_HAWK_1 = { 0.25, 0.85, 0.35, 0.95 }
local COLOR_HAWK_2 = { 1.00, 0.82, 0.18, 0.95 }

local function set_border_color(icon, color)
    local c = color or COLOR_BORDER
    local prev = icon._border_color
    if prev and prev[1] == c[1] and prev[2] == c[2] and prev[3] == c[3] and prev[4] == c[4] then
        return
    end
    icon._border_color = c
    if type(icon.borders) == "table" then
        for _, b in pairs(icon.borders) do
            b:SetColorTexture(c[1], c[2], c[3], c[4])
        end
    end
end

-- Consumable (kind = "item") paint: the numeric/grey faces of the spell path,
-- fed by compat's item reads. Restricted, unknown-count or skeleton (no
-- resolved items) always paint the desaturated unknown face - never ready,
-- never a fabricated number. There is no item duration-object API on either
-- branch (ItemDocumentation/ContainerDocumentation carry no duration-object
-- return), so restricted has no opaque sink here; grey is the terminal face.
local function paint_item_slot(icon, now, db)
    local slot = icon.slot
    local ids = (type(slot.items) == "table") and slot.items or {}

    local function paint_unknown()
        release_text_binding(icon)
        icon.cooldown:Hide()
        icon.text:Hide()
        if icon.count_text then
            icon.count_text:Hide()
        end
        icon.texture:SetDesaturated(true)
    end

    if #ids == 0 then
        paint_unknown()
        return
    end

    local active_id, active_count, active_start, active_dur, active_restricted
    local cd_id, cd_start, cd_dur = nil, nil, nil
    local any_unknown = false
    for i = 1, #ids do
        local id = ids[i]
        local count, start_t, dur, restricted = read_item(id)
        if count == nil or restricted then
            any_unknown = true
        end
        if active_id == nil and count ~= nil and count > 0 then
            active_id, active_count = id, count
            active_start, active_dur, active_restricted = start_t, dur, restricted
        end
        if cd_id == nil and not restricted and type(dur) == "number" and dur > 0
            and type(start_t) == "number" and start_t > 0 then
            cd_id, cd_start, cd_dur = id, start_t, dur
        end
    end

    local tex_id = active_id or cd_id or ids[1]
    if tex_id ~= nil and icon._item_tex_id ~= tex_id then
        local tex = item_icon(tex_id)
        if tex ~= nil then
            icon.texture:SetTexture(tex)
            icon.default_texture = tex
            icon._item_tex_id = tex_id
        end
    end

    local use_start, use_dur, use_restricted = active_start, active_dur, active_restricted
    if active_id == nil and cd_id ~= nil then
        use_start, use_dur, use_restricted = cd_start, cd_dur, false
    end

    if use_restricted == true or (active_id == nil and cd_id == nil and any_unknown) then
        paint_unknown()
        return
    end

    release_text_binding(icon)
    local rem = 0
    if type(use_start) == "number" and type(use_dur) == "number"
        and use_start > 0 and use_dur > GCD_MAX then
        rem = (use_start + use_dur) - now
        if rem < 0 then
            rem = 0
        end
    end

    if rem > 0 and use_dur then
        if icon.cd_start ~= use_start or icon.cd_dur ~= use_dur then
            icon.cd_start, icon.cd_dur = use_start, use_dur
            icon.cooldown:SetCooldown(use_start, use_dur)
        end
        suppress_external_cd_text(icon)
        icon.cooldown:Show()
        icon.texture:SetDesaturated(cfg_val(db, "utility_hud_desaturate") ~= false)
        if cfg_val(db, "utility_hud_show_text") ~= false then
            local label = format_cd_text(rem)
            if icon.text_value ~= label then
                icon.text_value = label
                icon.text:SetText(label)
            end
            if rem < WARN_SECONDS then
                icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
            else
                icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
            end
            icon.text:Show()
        else
            icon.text:Hide()
        end
    else
        if icon.cd_start ~= nil then
            icon.cd_start, icon.cd_dur = nil, nil
            icon.cooldown:SetCooldown(0, 0)
        end
        icon.cooldown:Hide()
        icon.text:Hide()
        icon.texture:SetDesaturated(false)
    end

    if icon.count_text then
        if active_count ~= nil and active_count > 0 then
            icon.count_text:SetText(tostring(active_count))
            icon.count_text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
            icon.count_text:Show()
        else
            icon.count_text:Hide()
        end
    end
end

local function paint_live_slot(icon, now, db)
    local slot = icon.slot
    if not icon.default_texture then
        local tex = spell_icon(slot.spell)
        if tex then
            icon.default_texture = tex
            icon.texture:SetTexture(tex)
        end
    end

    if type(slot.hawk_index) == "number" and st.class_tools_hud
        and type(st.class_tools_hud.get_hawk_entries) == "function" then
        local ok_entries, entries = pcall(st.class_tools_hud.get_hawk_entries, now)
        local entry = (ok_entries and type(entries) == "table") and entries[slot.hawk_index] or nil
        if type(entry) == "table" and type(entry.remaining) == "number" and entry.remaining > 0 then
            release_text_binding(icon)
            icon.texture:SetDesaturated(false)
            layout_icon_borders(icon, 3)
            local both_active = type(entries) == "table" and #entries >= 2
            set_border_color(icon, (slot.hawk_index == 2 and both_active) and COLOR_HAWK_2 or COLOR_HAWK_1)
            local start_t, dur = entry.start, entry.duration
            if type(start_t) == "number" and type(dur) == "number" and dur > 0 then
                if icon.cd_start ~= start_t or icon.cd_dur ~= dur then
                    icon.cd_start, icon.cd_dur = start_t, dur
                    icon.cooldown:SetCooldown(start_t, dur)
                end
                suppress_external_cd_text(icon)
                icon.cooldown:Show()
            else
                icon.cooldown:Hide()
            end
            local rem = entry.remaining
            if cfg_val(db, "utility_hud_show_text") ~= false then
                local label = format_cd_text(rem)
                if icon.text_value ~= label then
                    icon.text_value = label
                    icon.text:SetText(label)
                end
                if rem < WARN_SECONDS then
                    icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
                else
                    icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
                end
                icon.text:Show()
            else
                icon.text:Hide()
            end
            if icon.count_text then
                icon.count_text:Hide()
            end
            return
        end
        if slot.hawk_index == 2 then
            -- Second guardian slot empty: hard-empty face. Falling through
            -- would paint the shared Summon Hawk spell cooldown on both icons.
            release_text_binding(icon)
            icon.texture:SetDesaturated(false)
            layout_icon_borders(icon, max(0, floor(tonumber(cfg_val(db, "utility_hud_border_size")) or 1)))
            set_border_color(icon, COLOR_BORDER)
            icon.cooldown:Hide()
            icon.text:Hide()
            if icon.count_text then
                icon.count_text:Hide()
            end
            return
        end
        -- Slot 1 empty: fall through so the shared spell cooldown shows once.
    end
    if icon.count_text then
        icon.count_text:Hide()
    end
    layout_icon_borders(icon, max(0, floor(tonumber(cfg_val(db, "utility_hud_border_size")) or 1)))
    set_border_color(icon, COLOR_BORDER)

    if slot.kind == "item" then
        paint_item_slot(icon, now, db)
        return
    end

    -- Fail-closed skeleton (unresolved racial): the desaturated unknown
    -- face if ever forced visible - never a fabricated ready/cooldown.
    if slot.skeleton == true then
        release_text_binding(icon)
        icon.cooldown:Hide()
        icon.text:Hide()
        if icon.count_text then
            icon.count_text:Hide()
        end
        icon.texture:SetDesaturated(true)
        return
    end

    local query = slot_query(slot)
    local start, duration, restricted
    if type(api.GetSpellCooldown) == "function" and query ~= nil then
        local _
        start, duration, _, _, restricted = api.GetSpellCooldown(query)
        local fb = slot.spell
        if canaccessvalue and canaccessvalue(duration) and (not start or duration == 0) and fb ~= nil and fb ~= query then
            local fb_restricted
            start, duration, _, _, fb_restricted = api.GetSpellCooldown(fb)
            if restricted then
                restricted = fb_restricted == true
            end
        end
    end

    local is_secret_fn = api.is_secret
    local has_secret_probe = type(is_secret_fn) == "function"
    local is_restricted = restricted == true
    if not is_restricted and has_secret_probe and (is_secret_fn(start) or is_secret_fn(duration)) then
        is_restricted = true
    end
    if not is_restricted and type(api.get_spell_cooldown_secrecy) == "function" and query ~= nil then
        local ok_sec, sec = pcall(api.get_spell_cooldown_secrecy, query)
        if ok_sec and sec == true then
            is_restricted = true
        end
    end

    -- Forever native duration-object pass-through (secret-safe, ignore_gcd = true).
    if is_restricted and forever_native_enabled() then
        local cd_target = query ~= nil and query or slot.spell
        local obj = cd_target ~= nil and api.get_spell_cooldown_duration(cd_target, true) or nil
        if obj ~= nil and type(icon.cooldown.SetCooldownFromDurationObject) == "function" then
            local sink_ok = pcall(icon.cooldown.SetCooldownFromDurationObject, icon.cooldown, obj, true)
            if sink_ok then
                suppress_external_cd_text(icon)
                icon.cooldown:Show()
                icon.text:Hide()
                if cfg_val(db, "utility_hud_show_text") ~= false then
                    local binding = prepare_text_binding(icon)
                    if binding ~= nil then
                        update_text_color_curve(binding, icon)
                        local dur_ok = pcall(binding.SetDuration, binding, obj)
                        if dur_ok then
                            pcall(binding.Enable, binding)
                            icon.text_binding_owned = true
                            icon.native_text:Show()
                        end
                    end
                else
                    release_text_binding(icon)
                end
                local is_active = false
                if type(api.get_spell_cooldown_state) == "function" and cd_target ~= nil then
                    local s_ok, on_gcd, active = pcall(api.get_spell_cooldown_state, cd_target)
                    if s_ok and active == true and on_gcd ~= true then
                        is_active = true
                    end
                end
                icon.texture:SetDesaturated(is_active and (cfg_val(db, "utility_hud_desaturate") ~= false) or false)
                return
            end
        end
        -- Restricted without duration object -> unknown grey face, never fabricate numbers.
        release_text_binding(icon)
        icon.cooldown:Hide()
        icon.text:Hide()
        icon.texture:SetDesaturated(true)
        return
    end

    -- Numeric path (Classic / TBC / Wrath / readable Forever out-of-combat).
    release_text_binding(icon)
    local start_n, dur_n
    if canaccessallvalues and canaccessallvalues(start, duration) then
        start_n = type(start) == "number" and start or nil
        dur_n = type(duration) == "number" and duration or nil
    end
    local rem = 0
    if start_n and dur_n and dur_n > GCD_MAX and start_n > 0 then
        rem = (start_n + dur_n) - now
        if rem < 0 then
            rem = 0
        end
    end

    if rem > 0 and dur_n then
        if icon.cd_start ~= start_n or icon.cd_dur ~= dur_n then
            icon.cd_start, icon.cd_dur = start_n, dur_n
            icon.cooldown:SetCooldown(start_n, dur_n)
        end
        suppress_external_cd_text(icon)
        icon.cooldown:Show()
        icon.texture:SetDesaturated(cfg_val(db, "utility_hud_desaturate") ~= false)
        if cfg_val(db, "utility_hud_show_text") ~= false then
            local label = format_cd_text(rem)
            if icon.text_value ~= label then
                icon.text_value = label
                icon.text:SetText(label)
            end
            if rem < WARN_SECONDS then
                icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
            else
                icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
            end
            icon.text:Show()
        else
            icon.text:Hide()
        end
    else
        if icon.cd_start ~= nil then
            icon.cd_start, icon.cd_dur = nil, nil
            icon.cooldown:SetCooldown(0, 0)
        end
        icon.cooldown:Hide()
        icon.text:Hide()
        icon.texture:SetDesaturated(false)
    end
end

function UH.update(self, now)
    self = self or ST
    local frame = UH.frame
    if not frame then
        return
    end
    -- Driver stamp (P1 residual 3): every update attempt stamps, even a
    -- toggle-hidden early return below, so diag's drv age stays honest.
    local stamp = now
    if stamp == nil and type(api.get_time) == "function" then
        stamp = api.get_time()
    end
    if type(stamp) == "number" then
        UH.last_tick_at = stamp
    end
    if not UH.should_show(self) then
        if frame:IsShown() then
            frame:Hide()
        end
        return
    end
    if not frame:IsShown() then
        frame:Show()
    end
    now = now or (api.get_time and api.get_time() or 0)
    local db = class_db(self)
    local designing = db.utility_hud_locked == false

    -- Face recount (P2): the loop already visits every icon; shown/hidden are
    -- the IsShown faces this tick (preview included - the faces are built).
    local shown_count, hidden_count = 0, 0
    for i = 1, #UH.icons do
        local icon = UH.icons[i]
        if icon:IsShown() then
            shown_count = shown_count + 1
            if designing then
                paint_preview(icon, i, now, db)
            else
                paint_live_slot(icon, now, db)
            end
        else
            hidden_count = hidden_count + 1
        end
    end
    UH.face_counts = { shown = shown_count, hidden = hidden_count }
end

--=========================================================================================
-- Init & Design Mode Registration
--=========================================================================================
local function register_design_element()
    if UH.design_registered then
        return
    end
    local dm = st.designmode
    if type(dm) ~= "table" or type(dm.register_element) ~= "function" then
        return
    end
    if type(dm.registry) == "table" and type(dm.registry.by_key) == "table"
        and dm.registry.by_key.utility_hud ~= nil then
        UH.design_registered = true
        return
    end
    dm.register_element({
        key = "utility_hud",
        title = "Utility Cooldown HUD",
        get_frame = function()
            return UH.frame
        end,
        available = function()
            return UH.ready == true and UH.options_visible(ST)
        end,
        save = function(x, y)
            local db = class_db(ST)
            db.utility_hud_x = floor(x + 0.5)
            db.utility_hud_y = floor(y + 0.5)
            UH.apply_settings(ST)
        end,
        reset = function()
            local db = class_db(ST)
            db.utility_hud_x = UH.DEFAULTS.utility_hud_x
            db.utility_hud_y = UH.DEFAULTS.utility_hud_y
            UH.apply_settings(ST)
        end,
        lock = {
            get = function()
                return class_db(ST).utility_hud_locked ~= false
            end,
            set = function(locked)
                class_db(ST).utility_hud_locked = locked
                UH.apply_settings(ST)
            end,
        },
    })
    UH.design_registered = true
end

-- Rebuild the icon set when the race signature transitions INTO readable
-- (secret/absent at init -> readable later, e.g. combat-end on Forever).
-- Never rebuilds into an unreadable signature: built icons are kept and
-- the spell-known gate remains the filter, so secrecy alone can neither
-- churn frames in combat lockdown nor empty the group. OOC only.
local function maybe_rebuild_for_race(self)
    local sig = UH.race_signature()
    if sig == nil or UH.built_race_signature == sig then
        return false
    end
    if UH.frame == nil then
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    local slots = UH.get_slots(self and self.player_class)
    if slots == nil then
        return false
    end
    local db = class_db(self)
    for i = 1, #UH.icons do
        local icon = UH.icons[i]
        if icon then
            icon:Hide()
            if icon.cooldown then
                icon.cooldown:Hide()
            end
            release_text_binding(icon)
        end
    end
    UH.icons = {}
    for i = 1, #slots do
        UH.icons[i] = create_icon(UH.frame, slots[i], i, db)
    end
    UH.built_race_signature = sig
    UH.race_rebuilds = (UH.race_rebuilds or 0) + 1
    UH.invalidate_known_cache()
    return true
end

function UH.init(self)
    self = self or ST
    if UH.ready or UH.inert then
        return UH.ready
    end
    if type(self) ~= "table" then
        return false
    end
    local slots = UH.get_slots(self.player_class)
    if slots == nil or type(slots) ~= "table" then
        return false
    end
    if #slots == 0 then
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        UH.pending_create = true
        return false
    end
    if type(CreateFrame) ~= "function" or UIParent == nil then
        UH.inert = true
        return false
    end

    local db = class_db(self)
    local frame = CreateFrame("Frame", addon_name .. "UtilityHudFrame", UIParent)
    frame:SetSize(28, 28)
    if type(frame.SetFrameStrata) == "function" then
        frame:SetFrameStrata("MEDIUM")
    end
    if type(frame.SetClampedToScreen) == "function" then
        frame:SetClampedToScreen(true)
    end
    if type(frame.SetMovable) == "function" then
        frame:SetMovable(true)
    end
    if type(frame.RegisterForDrag) == "function" then
        frame:RegisterForDrag("LeftButton")
    end
    frame:SetScript("OnDragStart", function(f)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        if class_db(self).utility_hud_locked ~= false then
            return
        end
        if type(f.StartMoving) == "function" then
            f:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(f)
        if type(f.StopMovingOrSizing) == "function" then
            f:StopMovingOrSizing()
        end
        UH.save_position(self)
    end)
    frame:Hide()
    UH.frame = frame

    UH.icons = {}
    for i = 1, #slots do
        UH.icons[i] = create_icon(frame, slots[i], i, db)
    end
    UH.built_race_signature = UH.race_signature() or "?"

    local driver = CreateFrame("Frame", addon_name .. "UtilityHudDriver", UIParent)
    UH.driver = driver
    driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    driver:RegisterEvent("SPELLS_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    driver:RegisterEvent("PLAYER_TARGET_CHANGED")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    -- Consumable slots (kind = "item") show/hide with bag contents, which no
    -- spellbook event announces: re-enter layout on bag changes so a potion
    -- picked up (or spent to zero) appears/disappears without a reload.
    -- Optional-event registration follows stance_icon.lua's house pattern: a
    -- present C_EventUtils.IsEventValid must accept it, a probe-less classic
    -- client registers directly, a throwing probe drops only this event.
    do
        local bag_ok = true
        if type(C_EventUtils) == "table" and type(C_EventUtils.IsEventValid) == "function" then
            local ok, answer = pcall(C_EventUtils.IsEventValid, "BAG_UPDATE_DELAYED")
            bag_ok = ok and answer == true
        end
        if bag_ok then
            driver:RegisterEvent("BAG_UPDATE_DELAYED")
        end
    end
    driver:SetScript("OnEvent", function(_, event)
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
            UH.invalidate_known_cache()
            if maybe_rebuild_for_race(self) then
                UH.layout(self)
            end
        elseif event == "PLAYER_REGEN_ENABLED" then
            -- Combat end is when a secret race token can become readable.
            if maybe_rebuild_for_race(self) then
                UH.layout(self)
            end
        elseif event == "BAG_UPDATE_DELAYED" then
            UH.layout(self)
        end
        UH.update(self)
    end)
    driver:SetScript("OnUpdate", function(_, elapsed)
        UH.update_elapsed = (UH.update_elapsed or 0) + (elapsed or 0)
        if UH.update_elapsed < TICK then
            return
        end
        UH.update_elapsed = 0
        UH.update(self)
    end)

    UH.pending_create = false
    UH.ready = true
    register_design_element()
    UH.apply_settings(self)
    return true
end
