--=========================================================================================
-- Aura icon row: per-class buff/debuff icons above the topmost visible swing bar.
--
-- WOW FOREVER ONLY. On every other client the module is COMPLETELY inert: its gate
-- answers false at load, and no frame, event, aura read or option side effect exists
-- (the option widgets are hidden by the same family check in option_tables.lua).
--
-- WHAT IT IS. Three native `AuraContainer` frames (the WoW Forever aura-container system,
-- `origin/forever`: Blizzard_AuraContainer/Blizzard_CustomAuraContainer.xml, declared
-- `allowUntaintedCreation="true"` for addons):
--   * a HELPFUL row on unit "player"  - temporary procs / short self buffs (cap 181 s)
--   * a HELPFUL long-buff row on unit "player", above the short buff row - flask/elixir
--     consumable auras + per-class long self buffs (cap 7200 s; bench/buildout228_flasks_2026-12-13.md)
--   * a HARMFUL row on unit "target"  - the player's OWN target debuffs ("HARMFUL|PLAYER":
--     `PLAYER` is the client's own-caster filter, Blizzard_FrameXMLUtil/AuraUtil.lua:274,
--     which includes the player's pet/vehicle). No combat log and no aura bookkeeping is
--     needed for that identity check: the client does it.
-- The addon DECLARES the spell ids per class (includeSpellIDs); the client matches them,
-- fills the icons, and writes the duration text / stacks / duration bar through
-- secret-safe widget setters. The module therefore reads ZERO aura data: no aura entry,
-- no spell id, no expiration, no stack count. That is the whole point of the native path
-- and it is what keeps the row working while Forever shrouds auras as secret values.
--
-- SECRET-GEOMETRY RULE (the biggest porting hazard). The client sizes aura containers
-- through `secretwrap` (Blizzard_CustomAuraContainer.lua:794-801: ApplyElementLayout and
-- OnLayoutComplete -> `container:SetSize(secretwrap(width, height))`), so a container's
-- height/top/width can be a SECRET value: measuring one would raise or produce an
-- unusable number. The module NEVER measures an aura container. It reserves a fixed band
-- from the configured icon width/height instead:
--
--        +------------------ long-buff row (HELPFUL, player, flasks) -----+
--        +------------------ buff row (HELPFUL, player) ------------------+
--        +------------------ debuff row (HARMFUL|PLAYER) -----------------+   bottom = anchor top + BAR_GAP + (hunter anchor ? HUNTER_GAP : 0)
--        ======================= topmost visible swing bar =====================
--   buff bottom = anchor top + BAR_GAP + hunter gap + (debuff row visible ? icon height + TEXT_CLEARANCE : 0)
--   long-buff bottom = buff bottom + (buff row visible ? icon height + TEXT_CLEARANCE : 0)
--   anchor = topmost of the visible swing bar, hunter cast bar, Rapid Fire bar and target warning
--
-- Cosmetic consequence (documented, not a bug): with the debuff row hidden the buff row
-- sits one band lower than it strictly needs to; with it visible the 18 px clearance
-- leaves room for the client's duration text above the debuff icons.
--
-- PLACEMENT. The top bar is chosen from PLAIN GEOMETRY of the addon's own swing bars:
-- `ST:iter_hands()` + `ST:get_bar_frame(hand)` (bars.lua), highest visible `GetTop()`
-- wins, an exact tie keeps the first hand in class order. When the hunter cast bar /
-- Rapid Fire / target-warning top is higher, that widget becomes the anchor (plain
-- `GetTop`; aura-container geometry is still never read). A secret or unreadable
-- `GetTop`/`IsShown` is skipped, never compared. A throttled 0.15 s pass re-anchors when
-- the anchor identity/top, the icon width/height or a toggle changed; a 0.5 s retry builds
-- the containers when the first attempt failed or was deferred by combat lockdown. The
-- driver is a plain (non-secure) Frame: it is the only frame created while locked down,
-- and it exists precisely so the native containers are never created inside combat.
--
-- SERVER BEHAVIOUR THE OPERATOR SHOULD KNOW. Identity matching is privilege-gated by the
-- client (Blizzard_AuraContainerUtil.lua:52-110): includeSpellIDs works for helpful auras
-- on player/group units and harmful auras on NON-assistable (hostile) targets. On a
-- friendly/assistable target the client rejects every harmful candidate, so the debuff row
-- is EMPTY there by design - it is not a bug in this module.
--
-- NO SuperSwingTimer names: this file is a port of the mechanics from
-- bench/aura_row_reference_2026-11-08.md, not of that addon's state model; its legacy
-- namespace, per-class toggles and debuff-bar bookkeeping do not exist here.
--=========================================================================================
local addon_name, st = ...

st.aura_icons = st.aura_icons or {}
local A = st.aura_icons

--=========================================================================================
-- Forever-only gate (pure reads; nothing is created here)
--=========================================================================================
-- Three layers, cheapest first: the repo's own family discriminator, then the native
-- aura-container globals, then (at init) the CreateFrame probe itself. On a non-Forever
-- client the first check answers false before any aura API is reachable, which is the
-- operator's hard requirement ("the aura thing should be wow forever only").
local function global_table(name)
	local ok, value = pcall(rawget, _G, name)
	if not ok then
		return nil
	end
	return type(value) == "table" and value or nil
end

local function client_can_have_aura_rows()
	if st.family ~= "FOREVER" then
		return false, "family"
	end
	if global_table("C_AuraContainerUtil") == nil then
		return false, "C_AuraContainerUtil"
	end
	if global_table("AuraContainerSortMethod") == nil then
		return false, "AuraContainerSortMethod"
	end
	if global_table("AuraContainerSortDirection") == nil then
		return false, "AuraContainerSortDirection"
	end
	return true, "ok"
end

function A.gate()
	return client_can_have_aura_rows()
end

A.available, A.gate_reason = client_can_have_aura_rows()

-- The options layer hides every aura-row control on this answer (plus its own family
-- check). Fail closed: a non-Forever client, or a Forever client missing the native
-- surface, never sees a control for a row that cannot exist.
function A.options_visible()
	return A.available == true
end

--=========================================================================================
-- Shipped defaults (config_presets.lua carries the AceDB copy; tests pin them together)
--=========================================================================================
-- Nil-safe everywhere: nil = this shipped default, `== false` disables.
A.DEFAULTS = {
	enabled = true, -- operator order 2026-11-08: the Forever row ships ON
	show_debuffs = true,
	size = 25, -- width (px); the option label is "Icon width" (2026-12-10: 25 px)
	height = 20, -- height (px); the option label is "Icon height"
	spacing = 2, -- 25 px icons: ten fit a 275 px bar (10*25 + 9*2 = 268); reference default was 3
	grow = "right",
}

-- Cadences and geometry (px). MAINTAIN_INTERVAL is the reference's 0.15 s pass.
A.MAINTAIN_INTERVAL = 0.15
A.RETRY_INTERVAL = 0.5
-- A row shows at most 16 icons (the reference's min(spellCount, 16)); one line.
A.MAX_FRAMES = 16
-- Any non-nil maxDuration implicitly hides permanent auras, so passive/talent record ids
-- in the lists below can never paint a permanent icon. The client filter is strict:
-- origin/forever Blizzard_AuraContainerUtil.lua DoesAuraPassCandidateFilters excludes an
-- aura when `duration > maxDuration or duration == 0`, so permanent (0 s) exclusion holds
-- for ANY non-nil cap and an aura at exactly the cap still paints. 181 (was the reference's
-- 180) keeps Forever Battle Shout - listed at 180 s (classes/warrior.lua
-- WARRIOR_BATTLE_SHOUT_FOREVER_FALLBACK) - painting with margin instead of on the edge.
A.BUFF_MAX_DURATION = 181
-- Long-buff cap for the separate flask/elixir row (bench/audit228_reminders §3/§8,
-- bench/buildout228_flasks_2026-12-13.md): the client filter is the same strict
-- `duration > maxDuration or duration == 0` at any cap (origin/forever
-- Blizzard_AuraContainerUtil.lua:159, verified), so permanent auras stay hidden
-- here too and an aura at exactly 7200 s (every flask) still paints. 7200 admits
-- the 1800-3600 s elixirs and 3600 s blessings/MotW-class durations; the row's
-- includeSpellIDs are the flask/elixir auras (A.SHARED_LONG) plus the active
-- class's own long buffs (A.LONG_BUFFS, follow-up), so nothing else can paint
-- there - short buffs never compete with a flask for the 16-icon cap or the
-- expiration sort on the 181 s row (the rejected raise-the-main-cap shape,
-- audit §3(i)).
A.LONG_BUFF_MAX_DURATION = 7200
-- Space from the top bar's top edge to the debuff icons' bottom edge. The
-- duration bar now sits INSIDE the icon (2026-12-17), so nothing hangs below
-- the icon; 4 px of visual separation under the icon edge is enough (was 6 =
-- 5 px below-icon bar/gap + 1). The hunter reserve base tracks this value.
A.BAR_GAP = 4
-- Extra clearance when the anchor is a hunter widget (cast bar / Rapid Fire / target
-- warning). The 2026-11-09 screenshot showed the aura icon only ~2 px above the Auto Shot
-- bar: the row was correctly above the cast bar but visually touching it. This is added
-- only for the hunter-widget anchor; the swing-bar gap stays A.BAR_GAP.
A.HUNTER_GAP = 6
-- Fallback when the hunter cast bar is not visible: computed from the SAME
-- stack the cast-visible anchor sits above (2 px CAST_BAR_GAP + 8 px Auto Shot
-- strip + 2 px stack gap + cast height + 4 px BAR_GAP + 6 px HUNTER_GAP =
-- 22 + cast_height). The old fixed 37 assumed a 6 px strip and a 15 px cast
-- bar, so the row jumped 2 px on every cast at the default height and was
-- covered by a 28 px cast bar. Reading the configured height makes the idle
-- reserve identical to the cast-visible anchor (no jump, no overlap).
A.HUNTER_RESERVE_BASE = 22
A.HUNTER_CAST_HEIGHT_MIN = 6
A.HUNTER_CAST_HEIGHT_MAX = 40
A.HUNTER_CAST_HEIGHT_DEFAULT = 15
function A.hunter_idle_reserve(db)
	local height = A.HUNTER_CAST_HEIGHT_DEFAULT
	local raw = type(db) == "table" and db.hunter_cast_bar_height or nil
	if raw ~= nil then
		local parsed = tonumber(raw)
		if type(parsed) == "number" and parsed == parsed then
			height = parsed
		end
	end
	if height < A.HUNTER_CAST_HEIGHT_MIN then
		height = A.HUNTER_CAST_HEIGHT_MIN
	elseif height > A.HUNTER_CAST_HEIGHT_MAX then
		height = A.HUNTER_CAST_HEIGHT_MAX
	end
	return A.HUNTER_RESERVE_BASE + height
end
-- Clearance above the debuff row for the client's duration text (the reference's
-- DEBUFF_TEXT_CLEARANCE; the buff row is anchored above this fixed band, never above a
-- measured container). 16 px clears the debuff row's above-icon duration text
-- (~12 px font + 2 px anchor gap + slack). v2.3.0 raised this to 18 because the
-- buff row's duration bar hung 5 px below its icons; 2026-12-17 moved the bar
-- inside the icon, so the second term is gone and the band returns to 16. The
-- long-buff row inherits the same saving by stacking on this constant.
A.TEXT_CLEARANCE = 16
A.DURATION_BAR_HEIGHT = 3
A.DURATION_BAR_GAP = 2
-- The comma-joined template string is ONE argument - Blizzard joins templates the same
-- way (Blizzard_AuraContainerFrameProviders.lua:34). The second template opts the frame
-- into the forbidden-aspect discipline the container needs once a group exists.
A.TEMPLATE = "CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate"
A.TEMPLATE_FALLBACK = "CustomAuraContainerTemplate"
A.DRIVER_NAME = addon_name .. "AuraIconsDriver"
A.ICON_TEXCOORD = { 0.07, 0.93, 0.07, 0.93 }
A.BORDER_COLOR = { 0.05, 0.05, 0.05, 0.90 }
A.DURATION_BAR_BG_COLOR = { 0.0, 0.0, 0.0, 0.75 }
A.DURATION_BAR_COLOR = { 0.95, 0.25, 0.20, 0.95 }
A.TEXT_FONT = "Fonts\\FRIZQT__.TTF"
A.DURATION_FONT_SIZE = 12
A.COUNT_FONT_SIZE = 11
A.LOW_DURATION_THRESHOLD = 4.0
A.HAWK_BADGE_NAME = addon_name .. "AuraIconsHawkBadge"
A.HAWK_SPELL_ID = 1293527 -- newest Summon Hawk rank (icon source); ladder below is the talent probe
A.HAWK_SPELL_IDS = { 1293527, 1293526, 1293525, 1293241 } -- Summon Hawk ranks, newest first
A.HAWK_FALLBACK_ICON = "Interface\\Icons\\Ability_Hunter_Pet_Owl"
-- Border colours mirror utility_hud.lua's hawk faces (COLOR_HAWK_1/2): green = 1 active, gold = 2.
A.HAWK_ONE_BORDER_COLOR = { 0.25, 0.85, 0.35, 0.95 }
A.HAWK_MAX_BORDER_COLOR = { 1.00, 0.82, 0.18, 0.95 }
-- Native entry fade (2.2.8, bench/audit228_libanimate_taco_2026-12-13 Study B
-- lane i1): one Alpha animation on the icon texture, played by the client on
-- aura assignment. 0.25 s is inside the HUD <=0.3 s guardrail budget; the
-- client stops it on clear, so there is no exit fade (proven impossible:
-- release hides the button in the same tick).
A.ENTRY_ANIMATION_DURATION = 0.25
A.ENTRY_ANIMATION_FROM_ALPHA = 0
A.ENTRY_ANIMATION_TO_ALPHA = 1
A.ENTRY_ANIMATION_SMOOTHING = "OUT"
-- Expiry indicators (2.2.8, bench/audit228_auraglow_2026-12-13 ranked #1/#2):
-- the duration TEXT adopts the class colour inside the absolute <=4 s window
-- the colour curve already encodes (LOW_DURATION_THRESHOLD), and a 2 px
-- class-colour edge set is registered as pandemic regions so the client
-- shows it during its per-spell refresh carry-over window (honest limit:
-- NOT an absolute 4 s, and absent for auras with no carry-over data). The
-- red endpoint below is kept only for when no class colour resolves.
A.LOW_TIME_FALLBACK_COLOR = { 1.0, 0.25, 0.25, 1.0 }
A.PANDEMIC_GLOW_WIDTH = 2
A.PANDEMIC_GLOW_ALPHA = 0.95

-- One descriptor per row. `group` is the AddAuraGroup key (asserted unique by the
-- client); `container` the global frame name (unique - a second init reuses the frame).
A.ROWS = {
	buffs = {
		key = "buffs",
		group = "buffs",
		unit = "player",
		filter = "HELPFUL",
		container = addon_name .. "AuraIconsBuffs",
		with_bar = true,
		with_cooldown = true,
		max_duration = A.BUFF_MAX_DURATION,
	},
	longbuffs = {
		key = "longbuffs",
		group = "longbuffs",
		unit = "player",
		filter = "HELPFUL",
		container = addon_name .. "AuraIconsLongBuffs",
		with_bar = true,
		with_cooldown = true,
		max_duration = A.LONG_BUFF_MAX_DURATION,
	},
	debuffs = {
		key = "debuffs",
		group = "debuffs",
		unit = "target",
		filter = "HARMFUL|PLAYER",
		container = addon_name .. "AuraIconsDebuffs",
		with_bar = true,
		with_cooldown = false,
	},
}

local ROW_KEYS = { "buffs", "longbuffs", "debuffs" }

-- Runtime state (one table; no file-scope mutable locals, so a reload of the file cannot
-- leave a half-initialised closure behind - and the offline suite can inspect it).
A.state = {
	addon = nil,
	driver = nil,
	rows = {
		buffs = { container = nil, built = false, enabled = false },
		longbuffs = { container = nil, built = false, enabled = false },
		debuffs = { container = nil, built = false, enabled = false },
	},
	hawk_badge = nil,
	hawk_talent = nil, -- cached Summon Hawk talent verdict (true/false) once definitively probed; nil = not yet probed
	hawk_talent_state = nil, -- "known" | "not_known" | "unknown" from the last probe (unknown re-probes; see update_hawk_badge)
	lists = nil,
	race_tokens = nil, -- { file=, localized= } snapshot the lists were built with (rebuild seam below)
	race_rebuilds = 0, -- session count of successful race-token rebuilds (diag receipt; initial build not counted)
	class = nil,
	shown = { buffs = false, longbuffs = false, debuffs = false },
	layout = nil,
	last = { bar = nil, bar_top = nil, buff_offset = nil, longbuff_offset = nil, debuff_offset = nil },
	ready = false,
	inert = false,
	no_class_list = false,
	attempts = 0,
	error = nil,
	deferred = nil,
	elapsed = 0,
	next_retry = nil,
	failures = 0,
	last_error = nil,
	anchor_error = nil,
	layout_error = nil,
	-- Buttons that already carry a registered entry fade (weak keys: pooled
	-- buttons are client-owned and must not be pinned by this module).
	entry_animations = setmetatable({}, { __mode = "k" }),
	-- Buttons that already carry registered pandemic glow regions (weak keys,
	-- same reason as entry_animations above).
	pandemic_regions = setmetatable({}, { __mode = "k" }),
}

--=========================================================================================
-- Per-class Forever spell-id lists (provenance: bench/aura_row_reference_2026-11-08.md §4)
--=========================================================================================
-- These are the POST-MERGE lists the reference ships: the class's own list followed by the
-- new-Forever ability candidates (an id that never applies an aura of the other kind is a
-- harmless set member; the reference merges candidates into both tiers because offline it
-- cannot tell which tier a candidate belongs to - pinned by tests/aura_icons_state.lua).
-- The class arrays stay PURE: the shared and racial ids are merged into a copy at
-- container-creation time only (the client securecopies includeSpellIDs, so mutating our
-- table after AddAuraGroup would be invisible to it anyway).
--
-- 27019 (the TBC Serpent Sting rank) is DELIBERATELY EXCLUDED - the reference keeps it
-- only for TBC Anniversary. Do not "restore parity" by re-adding it.
-- The reference's stance tier (aspects/stances/seals/shields/forms/stealth) is NOT ported
-- here and must never leak into either list (pinned by the suite).
A.BUFFS = {
	WARRIOR = {
		7384, 7887, 11584, 11585, -- Overpower r1-r4
		2565, -- Shield Block (Forever: 7 s)
		12319, 12320, 12966, 12967, 12968, 12969, 12970, -- Flurry talent + r1-r5 buff auras
		12292, -- Death Wish (Forever: 30 s)
		1719, -- Recklessness (Forever: 15 s)
		12328, -- Sweeping Strikes
		20230, -- Retaliation
		871, -- Shield Wall (Forever: 12 s)
		402913, -- Enraged Regeneration (Forever: 10 s)
		12975, -- Last Stand
		23920, -- Spell Reflection
		18499, -- Berserker Rage
		30033, -- Rampage
		2687, 29131, -- Bloodrage cast + buff aura
		12317, 12880, 14201, 14202, 14203, 14204, -- Enrage talent + r1-r5 buff auras
		23881, 23892, 23893, 23894, -- Bloodthirst r1-r4 (Forever: new 10 s self buff)
		-- Battle Shout deliberately absent (2026-12-17): a long maintain, owned by
		-- the Class Tools row on every family so its countdown stays readable.
		-- (was: 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048, 47436)
		1329555, -- Reckless Swings (Forever: new, 8 s)
		1289681, 1289682, -- Bloodthrill (Forever)
		1282733, 1323969, 16488, 12976, 402974, 402975, 1310318, 1323966, -- Bloodthrill/Offensive State triggered, Gore Drinker, Blood Craze, Last Stand buff, Victory Rush proc, Shield Spec, Lingering Rage
		402927, 1310222, 1240193, -- candidates
	},
	PALADIN = {
		31884, -- Avenging Wrath
		407788, -- Avenging Wrath (Forever rank, 20 s)
		425600, -- Horn of Lordaeron (Forever: 120 s party buff)
		642, 1020, -- Divine Shield r1-r2
		10278, 1022, 5599, -- Blessing of Protection r1-r3
		1044, -- Blessing of Freedom
		20925, 20927, 20928, 1239570, -- Holy Shield r1-r4 (r4 new in Forever)
		498, 5573, -- Divine Protection r1-r2
		20049, 20050, 20052, 20053, 20054, 20055, -- Vengeance talent + r1-r5 buff auras
		20178, -- Reckoning proc buff
		20216, -- Divine Favor
		1310735, -- Unsealed Wrath (Forever: new, 15 s / 3 stacks)
		1311015, -- Templar's Bulwark (Forever)
		54149, -- Infusion of Light
		1311703, 1311704, -- Echo of Command / Echo of Righteousness (Forever)
		437063, 1311701, 1311705, 1328198, 1328206, 20128, 1326084, 1311033, 456544, 1328551, 1310925, 1310911, 1311590, 1311595, 1310909, 1310912, 1311591, 1311593, 1311596, 1311597, 1280353, -- Infusion of Light Forever, Echo Fury/Justice/Light/Wisdom, Redoubt, Reckoning, Iron Creed, Shieldsworn, Shield Spec, Oath/Vigil, Consecrated Ground
		679, 1311606, -- candidates
	},
	SHAMAN = {
		30823, -- Shamanistic Rage
		16280, 16257, 16277, 16278, 16279, -- Flurry r1-r5 buff auras
		16256, -- Flurry (Forever talent; buff aura is server-side)
		29180, 30165, 29177, 29178, 29179, -- Elemental Devastation r1-r3 buff auras
		16166, -- Elemental Mastery
		16188, -- Nature's Swiftness
		16246, -- Clearcasting
		425336, -- Rage of the Farseer (Forever: new, +30% attack speed, 25 s)
		408505, -- Maelstrom Weapon aura (Instant, 30 s, -20% Lightning Bolt)
		408498, -- Maelstrom Weapon talent/buff record (passive; harmless if not an aura)
		1223031, -- Improved Stormstrike (Forever: 15 s mana-regen buff)
		408501, 1238931, 16177, 408521, 1239242, 1239243, 8179, -- Maelstrom Ready! (5-stack proc), Improved Stormstrike triggered, Ancestral Fortitude, Riptide, Grounding Totem
		408341, -- candidate
	},
	DRUID = {
		16870, -- Clearcasting
		5217, 6793, 9845, 9846, -- Tiger's Fury r1-r4
		22842, 22895, 22896, -- Frenzied Regeneration r1-r3
		22812, -- Barkskin
		408024, -- Survival Instincts (Forever: 20 s)
		16689, 16810, 16811, 16812, 16813, 17329, 27009, -- Nature's Grasp r1-r7
		17116, -- Nature's Swiftness
		1850, 9821, -- Dash r1-r2
		5229, -- Enrage
		29166, -- Innervate
		9913, -- Prowl (Forever feral opener; class FOREVER prowl def classes/druid.lua)
		417141, -- Berserk (Forever 31-pt Feral talent, 15 s)
		1322605, -- Shifting Power (Forever Feral)
		408255, 16886, 1328829, 1330763, 408120, 1238214, 1238215, 17080, 17081, 417053, -- Eclipse, Nature's Grace, Poised, Wild Growth, Improved Enrage, Natural Reaction triggered
		407995, 16958, 1223246, 417051, -- candidates
	},
	ROGUE = {
		5171, 6774, -- Slice and Dice r1-r2 (Forever: 9-21 s by CP)
		13750, -- Adrenaline Rush
		13877, -- Blade Flurry (Forever: +20% attack speed, 15 s)
		14177, -- Cold Blood
		5277, 26669, -- Evasion r1-r2
		2983, 8696, 11305, -- Sprint r1-r3
		1856, 1857, -- Vanish r1-r2
		14179, -- Premeditation (Classic rank)
		14183, -- Premeditation (Forever: 20 s)
		14143, 14149, -- Remorseless Attacks r1-r2 proc buff
		36554, -- Shadowstep
		31209, -- Cloak of Shadows
		14278, -- Ghostly Strike (Forever: 7 s)
		1329328, 1310703, -- Venom ability + triggered buff aura
		462707, -- Cutthroat (Forever: 10 s self buff, Aura275; 462708 excluded - different effect Aura4/DurIdx0, no rank evidence)
		1329326, 1329282, 1310711, 1310710, 30918, 11327, 11329, 18461, 5302, -- Ghostly Strike triggered, Quick Getaway, Flawless Execution, Puncturing Wounds, Improved Sprint, Vanish triggered, Riposte/Defensive State
		1329283, 399956, 1329256, 1328825, -- candidates
	},
	HUNTER = {
		19574, -- Bestial Wrath
		3045, -- Rapid Fire
		34692, 34471, -- The Beast Within (34692 + 34471 player buff aura)
		6150, -- Quick Shots (Improved Aspect of the Hawk proc)
		34949, 35098, 35099, -- Rapid Killing talent + r1-r2 buff auras
		19263, -- Deterrence
		24604, 24597, 24603, 24605, -- Furious Howl r1-r4 pet buff
		34501, -- Expose Weakness proc buff
		34839, -- Master Tactician proc buff
		34477, -- Misdirection
		19552, -- Deadly Aspects (Forever: new, +30% melee haste, 12 s)
		415320, -- Flanking Strike (Forever: 10 s)
		19615, -- Frenzy
		34460, -- Ferocious Inspiration
		19577, -- Intimidation
		136, 3111, 3661, 3662, 13542, 13543, 13544, -- Mend Pet r1-r7
		415407, 1242512, 1242688, 1310612, 1310617, 1221416, 409580, 409583, -- Rapid Killing Forever, Rapid Recuperation, Resourcefulness, Trickster's Dance, Enchanted Flare triggered (2 s proc, DB2), Heart of the Lion
		1310532, 1310726, -- Expose Prey (Forever: SELF-target buffs per SpellEffect Target1 - 1310532 Aura42 trigger carrier fires the timed 1310726; moved out of DEBUFFS, where a self aura can never paint)
		1317257, 19306, 1495, 2973, -- candidates
	},
}

A.DEBUFFS = {
	WARRIOR = {
		772, 6546, 6547, 6548, 11572, 11573, 11574, 25208, 47465, -- Rend (Forever: unchanged; 25208/47465 = class rend_ids TBC/WotLK ranks)
		12721, 12834, -- Deep Wounds aura + talent candidate
		7386, 7405, 8380, 11596, 11597, 25225, -- Sunder Armor (unchanged, 5 stacks)
		6343, 8198, 8204, 8205, 11580, 11581, -- Thunder Clap (10 s, 20% slow)
		1160, 6190, 11554, 11555, 11556, -- Demoralizing Shout (Forever: 45 s)
		12294, 21551, 21552, 21553, -- Mortal Strike debuff r1-r4
		355, -- Taunt
		1161, -- Challenging Shout
		694, 7400, 7402, 20559, 20560, -- Mocking Blow r1-r5
		1715, 7372, 7373, -- Hamstring r1-r3
		12162, 412609, 676, 12809, 12323, 23694, 5246, 20511, 20253, 20614, 20615, -- Deep Wounds Forever bleed, Disarm, Concussion Blow, Piercing Howl, Improved Hamstring, Intimidating Shout, Intercept stun
		402927, 1310222, 1240193, -- candidates (merged into both tiers)
	},
	PALADIN = {
		21183, 20188, 20300, 20301, 20302, 20303, -- Judgement of the Crusader (21183 = max rank; class full length 20 s, JOTC_MAX_RANK_FULL classes/paladin.lua - the row is client-timed, no Forever length asserted)
		20185, 20344, 20345, 20346, -- Judgement of Light r1-r4 (Forever: 40 s)
		20186, 20354, 20355, -- Judgement of Wisdom r1-r3 (Forever: 40 s)
		20183, 20411, 20412, 20413, 20414, -- Judgement of Fury r3-r7 (Forever: new 3 s taunt)
		20184, -- Judgement of Justice
		440667, 853, 5588, 5589, 10308, 20066, -- Vindication Forever AP debuff, Hammer of Justice r1-r4, Repentance
		679, 1311606, -- candidates
		-- Seal of Vengeance / Seal of Corruption do not exist in Forever: never add them.
	},
	SHAMAN = {
		8050, 8052, 8053, 10447, 10448, 29228, 25457, -- Flame Shock (Forever: 12 s; 25457 = class WEAVE_FLAME_SHOCK_IDS TBC rank)
		17364, -- Stormstrike (Forever: 12 s)
		8056, 8058, 10472, 10473, -- Frost Shock (Forever: 8 s slow)
		8042, 8044, 8045, 8046, 10412, 10413, 10414, -- Earth Shock r1-r7
		425339, -- Molten Blast (Forever)
		3600, 1238289, -- Earthbind Totem slow, Earthbound triggered
		408341, -- candidate
	},
	DRUID = {
		1079, 9492, 9493, 9752, 9894, 9896, 27008, -- Rip (Forever: 12 s)
		1822, 1823, 1824, 9904, 27006, -- Rake (r4 = 9904; 9907 is Faerie Fire)
		1328617, 1328616, 414644, 1235826, 1235827, 1299332, -- Lacerate (Forever r1-r5, 15 s / 5, SkillLine 134 Supercedes chain; + 1299332 = separate bleed-only Forever Lacerate spell, SkillLine 51, single Aura3 effect, 21 s - union mirrors guide LACERATE ids forever_guide.lua)
		770, 778, 9749, 9907, -- Faerie Fire (Forever: usable in forms, 40 s)
		99, 1735, 9490, 9747, 9898, -- Demoralizing Roar (Forever: 30 s)
		6795, 5209, -- Growl, Challenging Roar
		8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835, 5570, 24974, 24975, 24976, 24977, 9005, 9823, 9827, 9007, 9824, 9826, 5211, 6798, 8983, 339, 1062, 5195, 5196, 9852, 9853, 19675, 2637, 18657, 18658, -- Moonfire r1-r10, Insect Swarm r1-r5, Pounce + Bleed, Bash, Roots, Feral Charge root, Hibernate
		414684, 414687, 414689, -- Sunfire r1-r3 (Forever: 12 s)
		407995, 16958, 1223246, 417051, -- candidates
		-- Mangle 33876/33878 and Faerie Fire (Feral) 16857 were REMOVED from Forever
		-- 1.60.1 (Primal Bite 407995 replaces Mangle and has no debuff): never add back.
	},
	ROGUE = {
		1943, 8637, 8639, 8640, 11273, 11274, 11275, 26867, -- Rupture (Forever r6 = 11275)
		8647, 8649, 8650, 11197, 11198, 26996, -- Expose Armor (Forever: 30 s)
		16511, -- Hemorrhage (Forever: 15 s)
		1316709, 1325756, 1325757, 1325758, -- Death Mark (1325758 = Forever r4 aura, APL cast; 1316709 = talent record per guide DEATH_MARK ids, harmless if not an aura - the 408498 buff-row precedent)
		1329549, -- Shank higher rank (Forever)
		703, 8631, 8632, 8633, 11289, 11290, -- Garrote r1-r6
		2818, 2819, 11353, 11354, 25349, -- Deadly Poison r1-r5
		408, 8643, 1833, 1776, 1777, 8629, 11285, 11286, -- Kidney Shot, Cheap Shot, Gouge
		1310697, 18425, 2094, 6770, 2070, 11297, 13218, 13222, 13223, 13224, 3409, 11201, 5760, 8692, 11398, 439473, 439472, 458820, 1214170, 439471, -- Improved Expose Armor triggered, Improved Kick, Blind, Sap, Wound/Crippling/Mind-Numbing/Atrophic/Numbing/Occult/Sebacious Poisons
		1329283, 399956, 1329256, 1328825, -- candidates
	},
	HUNTER = {
		1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, -- Serpent Sting (r9 = 25295)
		425728, 425729, 425730, 425732, 425733, 425734, 425735, 425736, 425737, -- Forever Serpent Sting ranks
		-- 27019 is the TBC rank: EXCLUDED (the reference keeps it only for TBC Anniversary).
		2974, 14267, 14268, -- Wing Clip (Forever r2/r3 = 14267/14268)
		19229, -- Improved Wing Clip
		5116, 13585, 13586, 13587, 13588, 13589, 13590, 27068, -- Concussion Shot
		13795, 14302, 14303, 14304, 14305, -- Immolation Trap cast r1-r5
		13797, 14298, 14299, 14300, 14301, -- Immolation Trap Effect DoTs r1-r5
		13813, 14316, 14317, -- Explosive Trap cast r1-r3
		13812, 14314, 14315, -- Explosive Trap Effect DoTs r1-r3
		1499, 14310, 14311, 3355, 14308, 14309, -- Freezing Trap
		13809, 13810, -- Frost Trap
		19185, -- Entrapment
		19503, -- Scatter Shot
		19386, 24132, 24133, 24131, 24134, 24135, -- Wyvern Sting sleep + DoT r1-r3
		3034, 14279, 14280, -- Viper Sting r1-r3
		3043, 14275, 14276, 14277, -- Scorpid Sting r1-r4
		24394, -- Intimidation stun
		20909, 20910, -- Counterattack r2-r3 cast ranks (landed root only; the cast window is the hunter usable probe, audit228_procs §0)
		1242634, -- Counterattack landed (Forever: 5 s root)
		19434, 20900, 20901, 20902, 20903, 20904, -- Aimed Shot healing reduction debuff r1-r6
		1130, 14323, 14324, 14325, -- Hunter's Mark (Forever ranks 1-4, 120 s)
		1310533, -- Lacerating Strikes (Forever: 21 s bleed)
		1265831, -- Savage Rend (Forever pet bleed, 18 s)
		1310536, 1265065, 1265066, 1265067, 1265068, 1265069, 3674, 14296, 19410, 24423, 24577, 24578, 24579, 24640, 24583, 24586, 24587, -- Lacerating Strikes triggered, Savage Rend triggered r1-r5, Black Arrow, Improved Concussive, Demoralizing Screech, Scorpid Poison (Expose Prey lives in BUFFS: self-target spell, see there)
		1317257, 19306, 1495, 2973, -- candidates
	},
}

-- Shared buffs are merged into the BUFF row only, never into a class list (the
-- reference's deliberate rule). Includes Forever raid haste buffs plus Classic/Forever
-- weapon/trinket/potion procs (Crusader, Mongoose, Earthstrike, Badge of the Swarmguard,
-- Kiss of the Spider, Slayer's Crest, Jom Gabbar, Devilsaur Eye, ZHC, Diamond Flask, etc.).
A.SHARED = {
	2825, 32182, 35476, 35477, 28507,
	20007, -- Holy Strength (Crusader)
	28093, -- Lightning Speed (Mongoose)
	25891, -- Earthstrike
	26480, 26481, -- Badge of the Swarmguard
	28866, -- Kiss of the Spider
	28777, -- Slayer's Crest
	29602, 29604, -- Jom Gabbar
	24352, -- Devilsaur Fury (Devilsaur Eye)
	24658, 24659, 24662, -- Zandalarian Hero Charm / Medallion
	24427, -- Diamond Flask
	21153, -- Bonereaver's Edge
	24388, -- Brain Hacker / Fury of Forgewright
	17528, -- Mighty Rage Potion (aura half of the item spell; Rage/Great Rage are instant energizes with no aura)
	6615, -- Free Action Potion
	24364, -- Living Action Potion
	1251919, 1251922, 1251923, 1251924, 1251931, 1251932, -- Spellblasting Potion auras, Minor..Major (30 s; DB2 item->aura chain, see bench/buildout228_forever_ids)
	1251933, 1251935, 1251936, 1251937, 1251938, 1251940, -- Frenzy Potion auras, Minor..Major (30 s)
}

-- Long-buff row ids (flask/elixir consumable auras ONLY; bench/audit228_reminders
-- §3 chain-proven table, re-verified this lane against wago wowf DB2
-- 1.60.1.71091: ItemXItemEffect (item) -> ItemEffect.SpellID is the APPLY_AURA
-- (Effect 6) self spell named below, SpellMisc.DurationIndex -> SpellDuration
-- gives the duration; these item-granted auras have no SkillLineAbility row,
-- which is expected - the item chain is the proof). Disjoint from A.SHARED by
-- construction: a flask paints on the long row (cap 7200) and never on the
-- 181 s short row. Shared by every class (consumables are not class-gated) and
-- never merged with racial ids. Note 28093 above is the Mongoose WEAPON proc,
-- not Elixir of the Mongoose (17538).
A.SHARED_LONG = {
	17628, -- Supreme Power (Flask of Supreme Power 13512; 7200 s)
	17626, -- Flask of the Titans (item 13510; 7200 s)
	17627, -- Distilled Wisdom (Flask of Distilled Wisdom 13511; 7200 s)
	1293741, -- Flask of Natural Aggression (item 274274; 7200 s)
	17538, -- Elixir of the Mongoose (item 13452; 1800 s)
	1250931, -- Elixir of Greater Fortitude (item 250335; 1800 s)
	11405, -- Greater Strength (Elixir of Greater Strength 9206; 3600 s)
	1250920, -- Elixir of the Phalanx (item 250329; 1800 s)
	11348, -- Greater Armor (Elixir of Greater Defense 13445; 3600 s)
	7844, -- Fire Power (Elixir of Fire Power 6373; 1800 s)
	1250972, -- Elixir of Nature Power (item 250343; 1800 s)
	11474, -- Shadow Power (Elixir of Shadow Power 9264; 1800 s)
	1310077, -- Holy Power (Elixir of Holy Power 21546; 1800 s)
	1250985, -- Elixir of Ferocity (item 250350; 1800 s)
	17539, -- Greater Arcane Elixir (item 13454; 3600 s)
	1250948, -- Greater Mageblood Elixir (item 250341; 1800 s)
	1250940, -- Elixir of the Owl (item 250337; 1800 s)
	1250941, -- Elixir of Sages (item 250338; 1800 s)
	11371, -- Gift of Arthas (item 9088; 1800 s; trigger 11374 is not the aura)
	3223, -- Troll's Blood Elixir (item 3826; 3600 s)
	1245249, -- Elixir of Minor Force (item 247755; 1800 s)
}

-- Per-class long buffs (follow-up 2026-12-13, bench/buildout228_flasks
-- FOLLOW-UP): class self-buff auras whose DB2 duration exceeds the short
-- row's 181 s cap (wowf 1.60.1.71091 SpellMisc.DurationIndex ->
-- SpellDuration, census in the bench report). They formerly sat in A.BUFFS
-- where the client's strict `duration > maxDuration` filter could never
-- paint them; moved (never copied - one container only, no double-paint)
-- into the long row's per-class assembly below. Durations: Righteous Fury
-- 1800 s (DurIdx 30), Feign Death 360 s (DurIdx 41). Oath of Light (300 s,
-- DurIdx 5) is deliberately NOT here: the Class Tools row owns it (operator
-- call 2026-12-14) so its countdown stays readable. Merged with
-- A.SHARED_LONG at build time only, like the
-- class/shared merge on the short row; class arrays stay pure.
A.LONG_BUFFS = {
	SHAMAN = {
		408510, -- Water Shield (Forever; 600 s duration face; stance icon owns identity/count only; moved here from BUFFS: the 181 s short-row cap can never paint a 600 s aura)
	},
	PALADIN = {
		25780, -- Righteous Fury (1800 s; Forever prot prepull; class has_rf scan classes/paladin.lua; moved from BUFFS.PALADIN)
	},
	HUNTER = {
		5384, -- Feign Death (360 s; moved from BUFFS.HUNTER)
	},
	WARRIOR = {
	},
}

-- The player's OWN race only; `UnitRace`'s file token is probed first, then the
-- localized name (clients disagree; `Scourge` and `Undead` are both Undead's tokens).
-- Includes Classic 1.15 and Forever racial spell IDs (e.g. Troll Berserking melee 20554
-- and ranged bow/gun/crossbow 26635).
A.RACIAL = {
	Orc = { 20572, 33697, 33702, 23234, 1299026 }, -- + Shatter Curse (Forever 8 s immunity aura; DB2-verified 2026-12-17)
	-- Berserking: THE canonical ladder lives in utility_hud.lua
	-- (UH.BERSERKING_IDS, loaded before this file via the TOC) - one
	-- definition site for UH slot + aura racial list (audit G9). The literal
	-- fallback only serves standalone loads where utility_hud is absent
	-- (offline suites); tests/aura_icons_state.lua pins it to the same set.
	Troll = (type(st.utility_hud) == "table" and st.utility_hud.BERSERKING_IDS)
		or { 20554, 26297, 26635, 20555, 20557, 20558 },
	Draenei = { 28880 },
	BloodElf = { 28730 },
	Human = { 20600, 1259718 }, -- Perception + DB2-verified Forever Will to Survive; the former candidates are disproven and carried nowhere
	Dwarf = { 20594 }, -- Stoneform (DB2-verified Forever id, same as classic); the former Forever entry is Eureka! (Warrior), not a Dwarf spell
	Gnome = { 20589, 1259812, 1259823 }, -- Escape Artist + Eureka! aura candidates (1259823 is the Priest variant; UH resolves per-class primaries)
	Undead = { 7744 }, -- Will of the Forsaken (DB2-verified Forever id); the former candidate was disproven (a Eureka! variant) and is carried nowhere
	Scourge = { 7744 },
	Tauren = { 20549 },
	NightElf = { 58984, 20580, 1259799 }, -- Shadowmeld + Forever Elune's Light (1259799)
	["Night Elf"] = { 58984, 20580, 1259799 },
	-- Skyborne ids are DB2-verified Forever racials (audit228 BUILD-READY):
	-- Read Leyline 1259705 (High Order active), Skysight 1259686 (Windshaper
	-- active; buff Elemental Blessing 1259688, Windshaper lists only), Walk
	-- on Air 1259416 (both variants), passives Elemental Insight 1259707 +
	-- Wind Blessed 1259710 (both variants). Aura rows are client-timed: the
	-- container paints only if such an aura actually applies.
	Skyborne = { 1259705, 1259686, 1259416, 1259707, 1259710 },
	HighOrderSkyborne = { 1259705, 1259416, 1259707, 1259710 },
	["High Order Skyborne"] = { 1259705, 1259416, 1259707, 1259710 },
	WindshaperSkyborne = { 1259686, 1259688, 1259416, 1259707, 1259710 },
	["Windshaper Skyborne"] = { 1259686, 1259688, 1259416, 1259707, 1259710 },
	Windshaper = { 1259686, 1259688, 1259416, 1259707, 1259710 },
}

--=========================================================================================
-- Small helpers (no WoW API except where named)
--=========================================================================================
local function copy_list(list)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for index = 1, #list do
		local value = list[index]
		if type(value) == "number" then
			out[#out + 1] = value
		end
	end
	return out
end

-- In-place unique append (numbers only), the reference's AppendUnique semantics.
local function append_unique(target, values)
	if type(values) ~= "table" then
		return target
	end
	local seen = {}
	for index = 1, #target do
		seen[target[index]] = true
	end
	for index = 1, #values do
		local value = values[index]
		if type(value) == "number" and not seen[value] then
			seen[value] = true
			target[#target + 1] = value
		end
	end
	return target
end

-- Never upper-case/index a value the client could have made secret.
local function is_secret(value)
	local api = st.api
	if type(api) ~= "table" or type(api.is_secret) ~= "function" then
		return false
	end
	local ok, secret = pcall(api.is_secret, value)
	if not ok then
		return true
	end
	return secret == true
end

local function plain_upper(token)
	if type(token) ~= "string" or is_secret(token) then
		return nil
	end
	local ok, upper = pcall(string.upper, token)
	if not ok or type(upper) ~= "string" then
		return nil
	end
	return upper
end

local function now_seconds()
	local api = st.api
	if type(api) ~= "table" or type(api.get_time) ~= "function" then
		return nil
	end
	local ok, value = pcall(api.get_time)
	if not ok or type(value) ~= "number" or is_secret(value) then
		return nil
	end
	return value
end

local function in_combat()
	local lockdown = rawget(_G, "InCombatLockdown")
	if type(lockdown) ~= "function" then
		return false
	end
	local ok, combat = pcall(lockdown)
	return ok and combat == true
end

local function class_db(ST)
	if type(ST) ~= "table" or type(ST.get_class_table) ~= "function" then
		return nil
	end
	local ok, db = pcall(ST.get_class_table, ST)
	if ok and type(db) == "table" then
		return db
	end
	return nil
end

local function profile_table(ST)
	ST = ST or A.state.addon
	if type(ST) ~= "table" then
		return nil
	end
	if type(ST.get_profile_table) == "function" then
		local ok, profile = pcall(ST.get_profile_table, ST)
		if ok and type(profile) == "table" then
			return profile
		end
	end
	local db = ST.db
	if type(db) == "table" and type(db.profile) == "table" then
		return db.profile
	end
	return nil
end

-- Reduced-motion read for the native entry fade: the same profile key and
-- nil-safe contract as ST:animate_ui_enabled in main.lua (`animate_ui`
-- ~= false animates; absent db/profile animates). Read at registration time
-- only: buttons already created keep their groups until reload, and buttons
-- created while it is off stay unanimated until reload (Study B lane i1).
function A.ui_animation_enabled(ST)
	local profile = profile_table(ST)
	if profile == nil then
		return true
	end
	-- rawget: a plain read of an absent top-level key on a real AceDB profile
	-- creates junk via the '**' trap (see config.lua).
	return rawget(profile, "animate_ui") ~= false
end

local function announce(message)
	local utils = st.utils
	if type(utils) == "table" and type(utils.print_msg) == "function" then
		pcall(utils.print_msg, message)
	end
end

--=========================================================================================
-- Option resolution (nil = shipped default, == false disables)
--=========================================================================================
function A.option_enabled(db)
	if type(db) ~= "table" then
		return A.DEFAULTS.enabled == true
	end
	return db.aura_icons_enabled ~= false
end

function A.option_debuffs(db)
	if type(db) ~= "table" then
		return A.DEFAULTS.show_debuffs == true
	end
	return db.aura_icons_show_debuffs ~= false
end

-- Pandemic glow opt-out (nil = on, == false = off), read at registration
-- time only; buttons created while off stay off until reload, matching the
-- entry-fade creation-time caveat. Shipped ON: preset true (shared aura
-- block in config_presets.lua) with dashboard + options toggles; keys ship
-- nil-safe in the class_db, like the aura toggles.
function A.option_pandemic_glow(db)
	if type(db) ~= "table" then
		return true
	end
	return db.aura_icons_pandemic_glow ~= false
end

local function clamped_number(value, fallback, minimum, maximum)
	local number = tonumber(value)
	if number == nil then
		number = fallback
	end
	number = math.floor(number + 0.5)
	if number < minimum then
		number = minimum
	end
	if number > maximum then
		number = maximum
	end
	return number
end

function A.option_size(db)
	local value = type(db) == "table" and db.aura_icons_size or nil
	return clamped_number(value, A.DEFAULTS.size, 12, 48)
end

function A.option_height(db)
	local value = type(db) == "table" and db.aura_icons_height or nil
	return clamped_number(value, A.DEFAULTS.height, 12, 48)
end

function A.option_spacing(db)
	local value = type(db) == "table" and db.aura_icons_spacing or nil
	return clamped_number(value, A.DEFAULTS.spacing, 0, 12)
end

function A.option_grow(db)
	local value = type(db) == "table" and db.aura_icons_grow or nil
	if value == "left" then
		return "left"
	end
	return A.DEFAULTS.grow
end

--=========================================================================================
-- Pure list builders (unit-tested without a frame)
--=========================================================================================
function A.spell_set(list)
	local set = {}
	if type(list) ~= "table" then
		return set
	end
	for index = 1, #list do
		local id = list[index]
		if type(id) == "number" then
			set[id] = true
		end
	end
	return set
end

function A.racial_ids(token)
	if type(token) ~= "string" or is_secret(token) then
		return {}
	end
	local list = A.RACIAL[token]
	if list == nil then
		return {}
	end
	return copy_list(list)
end

-- Build the buff row's includeSpellIDs list: class list + shared + the player's race.
-- Returns a NEW list; the class/shared/racial tables are never mutated.
function A.build_buff_list(class_token, race_token, race_localized)
	local class = plain_upper(class_token)
	local base = class and A.BUFFS[class] or nil
	local list = copy_list(base)
	append_unique(list, A.SHARED)
	if race_token ~= nil then
		append_unique(list, A.racial_ids(race_token))
	end
	if race_localized ~= nil and race_localized ~= race_token then
		append_unique(list, A.racial_ids(race_localized))
	end
	return list
end

function A.build_debuff_list(class_token)
	local class = plain_upper(class_token)
	local base = class and A.DEBUFFS[class] or nil
	return copy_list(base)
end

-- Build the long-buff row's includeSpellIDs list: the shared flask/elixir auras
-- plus the active class's own long buffs (A.LONG_BUFFS; classes without an
-- entry get the shared set only). No racial merge - consumables and these
-- class buffs are not race-gated. Returns a NEW list; A.SHARED_LONG and
-- A.LONG_BUFFS are never mutated.
function A.build_longbuff_list(class_token)
	local class = plain_upper(class_token)
	local list = copy_list(A.SHARED_LONG)
	if class ~= nil then
		append_unique(list, A.LONG_BUFFS[class])
	end
	return list
end

-- UnitRace returns (localizedName, raceFile). Read both, never index a secret token.
function A.player_race_tokens()
	local read = rawget(_G, "UnitRace")
	if type(read) ~= "function" then
		return nil, nil
	end
	local ok, localized, file_token = pcall(read, "player")
	if not ok then
		return nil, nil
	end
	if is_secret(localized) or type(localized) ~= "string" then
		localized = nil
	end
	if is_secret(file_token) or type(file_token) ~= "string" then
		file_token = nil
	end
	return file_token, localized
end

function A.player_racial_ids()
	local file_token, localized = A.player_race_tokens()
	local list = {}
	append_unique(list, A.racial_ids(file_token))
	if localized ~= file_token then
		append_unique(list, A.racial_ids(localized))
	end
	return list
end

--=========================================================================================
-- Plain-geometry helpers: the swing bars are addon frames, their geometry is plain
--=========================================================================================
local function frame_is_shown(frame)
	if frame == nil or type(frame.IsShown) ~= "function" then
		return false
	end
	local ok, shown = pcall(function()
		return frame:IsShown() == true
	end)
	return ok and shown == true
end

local function frame_top(frame)
	if frame == nil or type(frame.GetTop) ~= "function" then
		return nil
	end
	local ok, top = pcall(function()
		return frame:GetTop()
	end)
	if not ok or type(top) ~= "number" or is_secret(top) then
		return nil
	end
	return top
end

--=========================================================================================
-- Button styling: every step isolated (the client validates each widget it is handed)
--=========================================================================================
local function current_icon_size()
	return A.option_size(class_db(A.state.addon))
end

local function current_icon_height()
	return A.option_height(class_db(A.state.addon))
end

local function current_spacing()
	return A.option_spacing(class_db(A.state.addon))
end

local function current_grow()
	return A.option_grow(class_db(A.state.addon))
end

local function add_border(button)
	local edges = {
		{ "TOPLEFT", "TOPRIGHT", true },
		{ "BOTTOMLEFT", "BOTTOMRIGHT", true },
		{ "TOPLEFT", "BOTTOMLEFT", false },
		{ "TOPRIGHT", "BOTTOMRIGHT", false },
	}
	for index = 1, #edges do
		local edge = edges[index]
		local line = button:CreateTexture(nil, "OVERLAY")
		line:SetColorTexture(A.BORDER_COLOR[1], A.BORDER_COLOR[2], A.BORDER_COLOR[3], A.BORDER_COLOR[4])
		line:SetPoint(edge[1], button, edge[1], 0, 0)
		line:SetPoint(edge[2], button, edge[2], 0, 0)
		if edge[3] then
			line:SetHeight(1)
		else
			line:SetWidth(1)
		end
	end
end

local function font_path()
	local global_font = rawget(_G, "STANDARD_TEXT_FONT")
	if type(global_font) == "string" and global_font ~= "" then
		return global_font
	end
	return A.TEXT_FONT
end

-- Class colour in the float form (compat.lua api.get_class_color:
-- RAID_CLASS_COLORS / C_ClassColor / canonical fallback, violet default;
-- never the 0-255 table form). Returns r,g,b only when every component is a
-- plain in-range number; any missing/raising/invalid surface returns nil so
-- callers fall back to LOW_TIME_FALLBACK_COLOR. Reads only our own plain
-- class token, never aura data.
local function class_color_floats()
	local api = st.api
	if type(api) ~= "table" or type(api.get_class_color) ~= "function" then
		return nil
	end
	local class_token = nil
	local addon = A.state.addon
	if type(addon) == "table" and type(addon.player_class) == "string" then
		class_token = addon.player_class
	elseif type(st.player_class) == "string" then
		class_token = st.player_class
	end
	local ok, r, g, b = pcall(api.get_class_color, class_token)
	if not ok then
		return nil
	end
	for _, value in ipairs({ r, g, b }) do
		if type(value) ~= "number" or value ~= value or is_secret(value)
			or value < 0 or value > 1 then
			return nil
		end
	end
	return r, g, b
end

local function duration_color_curve()
	if A.state.color_curve ~= nil then
		return A.state.color_curve
	end
	local curve_util = global_table("C_CurveUtil")
	local enum = global_table("Enum")
	local prop = enum and type(enum.DurationTextBindingProperty) == "table"
		and enum.DurationTextBindingProperty.RemainingDuration or nil
	if curve_util == nil or type(curve_util.CreateColorCurve) ~= "function" or prop == nil then
		return nil
	end
	local ok, curve = pcall(function()
		local c = curve_util.CreateColorCurve()
		local create_color = rawget(_G, "CreateColor")
		if type(create_color) == "function" and type(c.AddPoint) == "function" then
			-- Low-time points (0 s .. the absolute 4 s threshold) carry the
			-- class colour; resolved once here because the curve is cached.
			local r, g, b = class_color_floats()
			local low_r = r or A.LOW_TIME_FALLBACK_COLOR[1]
			local low_g = g or A.LOW_TIME_FALLBACK_COLOR[2]
			local low_b = b or A.LOW_TIME_FALLBACK_COLOR[3]
			c:AddPoint(0.0, create_color(low_r, low_g, low_b, A.LOW_TIME_FALLBACK_COLOR[4]))
			c:AddPoint(A.LOW_DURATION_THRESHOLD, create_color(low_r, low_g, low_b, A.LOW_TIME_FALLBACK_COLOR[4]))
			c:AddPoint(A.LOW_DURATION_THRESHOLD + 0.01, create_color(1.0, 1.0, 1.0, 0.95))
			c:AddPoint(3600.0, create_color(1.0, 1.0, 1.0, 0.95))
			return { curve = c, property = prop }
		end
		return nil
	end)
	if ok and type(curve) == "table" then
		A.state.color_curve = curve
		return curve
	end
	return nil
end

-- Native entry fade (Study B lane i1, FEASIBLE-SAFE): register ONE alpha
-- AnimationGroup on the button, targeting only our icon texture (a descendant
-- Region, which the client's own validation accepts), and let the client play
-- it on aura assignment (origin/forever Blizzard_CustomAuraButton.lua
-- AddAuraAssignedAnimation / ApplyAuraAssignmentAnimations). No LibAnimate
-- call ever touches a pooled client button, no exit fade is attempted (the
-- client stops + hides in the same tick), and no aura data is read. The
-- pandemic-window pulse (Study B option B) is deferred: it is P2 behind this
-- channel proving itself in-client (UNVERIFIED #B4 in the study).
-- Probe-gated and fully pcall-isolated: any missing surface or client error
-- leaves the button styled exactly as before, with no animation.
-- This only runs from style_button, which the Forever-only module gate makes
-- unreachable on every classic family.
local function register_entry_animation(button, icon)
	if icon == nil or type(A.state.entry_animations) ~= "table" then
		return false
	end
	if A.state.entry_animations[button] == true then
		return false
	end
	if not A.ui_animation_enabled() then
		return false
	end
	if type(button.CreateAnimationGroup) ~= "function" or type(button.AddAuraAssignedAnimation) ~= "function" then
		return false
	end
	-- Clear-first is best-effort de-duplication for a button that somehow
	-- already carries assigned groups; the per-button flag above is the
	-- primary idempotence guard across re-styles of a pooled button.
	if type(button.ClearAuraAssignedAnimations) == "function" then
		pcall(button.ClearAuraAssignedAnimations, button)
	end
	local ok = pcall(function()
		local group = button:CreateAnimationGroup()
		local anim = group:CreateAnimation("Alpha")
		if anim:SetTarget(icon) == false then
			error("entry animation target rejected")
		end
		anim:SetFromAlpha(A.ENTRY_ANIMATION_FROM_ALPHA)
		anim:SetToAlpha(A.ENTRY_ANIMATION_TO_ALPHA)
		anim:SetDuration(A.ENTRY_ANIMATION_DURATION)
		anim:SetSmoothing(A.ENTRY_ANIMATION_SMOOTHING)
		button:AddAuraAssignedAnimation(group)
	end)
	if ok then
		A.state.entry_animations[button] = true
	end
	return ok
end

-- Pandemic glow border (bench/audit228_auraglow_2026-12-13 ranked #2): four
-- 2 px OVERLAY edge textures mirroring add_border's geometry, tinted with
-- the class colour (red fallback when it does not resolve), initially
-- hidden, each registered via AddPandemicRegion. The client then shows them
-- only inside its per-spell refresh carry-over window and re-evaluates on
-- every assignment, so pooled reuse cannot leave a stale glow. Semantics
-- are the client's carry-over seconds -- NOT an absolute 4 s, and absent
-- for auras without carry-over data; the absolute-4s warning is the curve
-- recoloured TEXT above, since no border sink reads remaining seconds.
-- The static region is not animation and is deliberately NOT gated on the
-- reduced-motion preference (animate_ui gates animations only); the
-- pandemic pulse stays deferred (study UNVERIFIED #B4: loop semantics).
-- Probe-gated and pcall-isolated like register_entry_animation; clear-first
-- plus the per-button weak-key flag keep re-styles idempotent. Reachable
-- only from style_button, hence Forever-only by the module gate.
local function register_pandemic_glow(button)
	if type(A.state.pandemic_regions) ~= "table" then
		return false
	end
	if A.state.pandemic_regions[button] == true then
		return false
	end
	if type(button.AddPandemicRegion) ~= "function" then
		return false
	end
	if not A.option_pandemic_glow(class_db(A.state.addon)) then
		return false
	end
	if type(button.ClearPandemicRegions) == "function" then
		pcall(button.ClearPandemicRegions, button)
	end
	local r, g, b = class_color_floats()
	local glow_r = r or A.LOW_TIME_FALLBACK_COLOR[1]
	local glow_g = g or A.LOW_TIME_FALLBACK_COLOR[2]
	local glow_b = b or A.LOW_TIME_FALLBACK_COLOR[3]
	local ok = pcall(function()
		local edges = {
			{ "TOPLEFT", "TOPRIGHT", true },
			{ "BOTTOMLEFT", "BOTTOMRIGHT", true },
			{ "TOPLEFT", "BOTTOMLEFT", false },
			{ "TOPRIGHT", "BOTTOMRIGHT", false },
		}
		for index = 1, #edges do
			local edge = edges[index]
			local line = button:CreateTexture(nil, "OVERLAY")
			line:SetColorTexture(glow_r, glow_g, glow_b, A.PANDEMIC_GLOW_ALPHA)
			line:SetPoint(edge[1], button, edge[1], 0, 0)
			line:SetPoint(edge[2], button, edge[2], 0, 0)
			if edge[3] then
				line:SetHeight(A.PANDEMIC_GLOW_WIDTH)
			else
				line:SetWidth(A.PANDEMIC_GLOW_WIDTH)
			end
			-- Hidden before registration: a texture whose registration fails
			-- part-way must never paint a glow the client did not ask for.
			if type(line.Hide) == "function" then
				line:Hide()
			end
			button:AddPandemicRegion(line)
		end
	end)
	if ok then
		A.state.pandemic_regions[button] = true
	end
	return ok
end

-- The client calls this once per aura button it creates (through securecallfunction, with
-- the button's object table). Nothing here reads aura data: the icon, duration text,
-- stacks and bar are all written by the client's own binding afterwards.
local function style_button(button, with_bar, with_cooldown)
	if type(button) ~= "table" then
		return
	end
	local width = current_icon_size()
	local height = current_icon_height()
	local ok_size = pcall(function()
		button:SetSize(width, height)
	end)
	if not ok_size then
		-- A button that cannot be sized would render as an unanchored blob; leave it bare.
		return
	end
	local icon_texture = nil
	local icon_bound = false
	pcall(function()
		local icon = button:CreateTexture(nil, "BACKGROUND")
		icon_texture = icon
		icon:SetAllPoints(button)
		icon:SetTexCoord(A.ICON_TEXCOORD[1], A.ICON_TEXCOORD[2], A.ICON_TEXCOORD[3], A.ICON_TEXCOORD[4])
		button:SetIcon(icon)
		icon_bound = true
	end)
	-- Entry fade on the bound icon child only (never the button root: the
	-- flow layout re-points the button, an alpha on its texture cannot fight
	-- anchors). Skipped silently when the client surface or the reduced-
	-- motion preference does not offer it.
	if icon_bound then
		register_entry_animation(button, icon_texture)
	end
	if with_cooldown and type(button.SetDurationCooldown) == "function" then
		pcall(function()
			local cd = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
			cd:SetAllPoints(button)
			if type(cd.SetReverse) == "function" then
				cd:SetReverse(true)
			end
			if type(cd.SetHideCountdownNumbers) == "function" then
				cd:SetHideCountdownNumbers(true)
			end
			if type(cd.SetDrawEdge) == "function" then
				cd:SetDrawEdge(true)
			end
			button:SetDurationCooldown(cd)
		end)
	end
	pcall(add_border, button)
	-- Pandemic glow edges are created after the static border so their
	-- OVERLAY layering wins; silent when the surface or opt-out says no.
	register_pandemic_glow(button)
	pcall(function()
		local text = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		if type(text.SetFont) == "function" then
			pcall(text.SetFont, text, font_path(), A.DURATION_FONT_SIZE, "OUTLINE")
		end
		if type(text.SetTextColor) == "function" then
			pcall(text.SetTextColor, text, 1.0, 1.0, 1.0, 0.95)
		end
		if type(text.SetShadowColor) == "function" then
			pcall(text.SetShadowColor, text, 0, 0, 0, 1)
		end
		if type(text.SetShadowOffset) == "function" then
			pcall(text.SetShadowOffset, text, 1, -1)
		end
		text:SetPoint("BOTTOM", button, "TOP", 0, 2)
		text:SetJustifyH("CENTER")
		local curve_info = duration_color_curve()
		if curve_info ~= nil then
			-- Branch option shape (origin/forever CustomAuraButtonDurationTextOptions
			-- / DurationTextBindingColorOptions): the colour config nests under
			-- textColor as {curve=, property=}; flat keys are silently ignored.
			local ok_curve = pcall(button.SetDurationText, button, text, {
				textColor = { curve = curve_info.curve, property = curve_info.property },
			})
			if not ok_curve then
				button:SetDurationText(text)
			end
		else
			button:SetDurationText(text)
		end
	end)
	pcall(function()
		local count = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		if type(count.SetFont) == "function" then
			pcall(count.SetFont, count, font_path(), A.COUNT_FONT_SIZE, "OUTLINE")
		end
		if type(count.SetTextColor) == "function" then
			pcall(count.SetTextColor, count, 1.0, 0.92, 0.25, 1.0)
		end
		if type(count.SetShadowColor) == "function" then
			pcall(count.SetShadowColor, count, 0, 0, 0, 1)
		end
		if type(count.SetShadowOffset) == "function" then
			pcall(count.SetShadowOffset, count, 1, -1)
		end
		-- Lifted by the duration-bar height (2026-12-17): the bar now overlays
		-- the icon's bottom 3 px, so the count sits above it instead of on it.
		count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1 + A.DURATION_BAR_HEIGHT)
		count:SetJustifyH("RIGHT")
		button:SetApplicationCount(count)
	end)
	if with_bar then
		pcall(function()
			local bar = CreateFrame("StatusBar", nil, button)
			-- Inside the icon's bottom edge (2026-12-17): the bar overlays the
			-- texture's lower 3 px instead of hanging 2 px below it, reclaiming
			-- 5 px of vertical band under every row (operator screenshot).
			bar:SetPoint("BOTTOMLEFT", button, "BOTTOMLEFT", 0, 0)
			bar:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 0, 0)
			bar:SetHeight(A.DURATION_BAR_HEIGHT)
			bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
			if type(bar.SetStatusBarColor) == "function" then
				pcall(bar.SetStatusBarColor, bar,
					A.DURATION_BAR_COLOR[1], A.DURATION_BAR_COLOR[2],
					A.DURATION_BAR_COLOR[3], A.DURATION_BAR_COLOR[4])
			end
			if type(bar.CreateTexture) == "function" then
				pcall(function()
					local bg = bar:CreateTexture(nil, "BACKGROUND")
					bg:SetAllPoints(bar)
					bg:SetColorTexture(
						A.DURATION_BAR_BG_COLOR[1], A.DURATION_BAR_BG_COLOR[2],
						A.DURATION_BAR_BG_COLOR[3], A.DURATION_BAR_BG_COLOR[4])
				end)
			end
			bar:SetMinMaxValues(0, 1)
			bar:SetValue(0)
			local enum = rawget(_G, "Enum")
			local timer_direction = type(enum) == "table" and type(enum.StatusBarTimerDirection) == "table"
				and enum.StatusBarTimerDirection.RemainingTime or nil
			if timer_direction ~= nil then
				button:SetDurationBar(bar, { direction = timer_direction })
			else
				button:SetDurationBar(bar)
			end
		end)
	end
end

--=========================================================================================
-- Container construction
--=========================================================================================
local function create_container(name)
	if type(CreateFrame) ~= "function" or UIParent == nil then
		return nil
	end
	local ok, frame = pcall(CreateFrame, "AuraContainer", name, UIParent, A.TEMPLATE)
	if ok and frame ~= nil then
		return frame
	end
	local ok_plain, plain = pcall(CreateFrame, "AuraContainer", name, UIParent, A.TEMPLATE_FALLBACK)
	if ok_plain and plain ~= nil then
		return plain
	end
	return nil
end

local function has_group(container, key)
	if type(container.HasAuraGroup) ~= "function" then
		return false
	end
	local ok, has = pcall(container.HasAuraGroup, container, key)
	return ok and has == true
end

local function flow_direction(name, fallback)
	local anchor_util = rawget(_G, "AnchorUtil")
	if type(anchor_util) == "table" and type(anchor_util.FlowDirection) == "table" then
		local value = anchor_util.FlowDirection[name]
		if type(value) == "number" then
			return value
		end
	end
	return fallback
end

local function apply_flow(container, grow)
	if container == nil then
		return false
	end
	local point = "BOTTOMLEFT"
	local horizontal = flow_direction("Right", 1)
	if grow == "left" then
		point = "BOTTOMRIGHT"
		horizontal = flow_direction("Left", -1)
	end
	local vertical = flow_direction("Down", -1)
	local ok_point = pcall(container.SetFlowLayoutAnchorPoint, container, point)
	local ok_grow = pcall(container.SetFlowLayoutGrowthDirection, container, horizontal, vertical)
	return ok_point and ok_grow
end

local function group_options(row_key, list)
	local row = A.ROWS[row_key]
	if row == nil then
		return nil
	end
	local width = current_icon_size()
	local height = current_icon_height()
	local spacing = current_spacing()
	local candidate_filters = { includeSpellIDs = A.spell_set(list) }
	if row.max_duration ~= nil then
		candidate_filters.maxDuration = row.max_duration
	end
	local sort_method = global_table("AuraContainerSortMethod")
	local sort_direction = global_table("AuraContainerSortDirection")
	return {
		candidateFilters = candidate_filters,
		maxFrameCount = math.min(#list, A.MAX_FRAMES),
		layout = { elementWidth = width, elementHeight = height, elementSpacing = spacing },
		initializeFrame = function(button)
			style_button(button, row.with_bar, row.with_cooldown)
		end,
		sortMethod = sort_method and sort_method.Expiration or nil,
		sortDirection = sort_direction and sort_direction.Normal or nil,
	}
end

-- The client's frame provider allocates a batch of buttons up-front; a layout change has to
-- resize the ones that already exist (the group layout only positions them). The count is
-- derived from aura frames and can be secret - skip it, never compare it.
local function resize_group_frames(container, group_key, width, height)
	if container == nil or type(container.GetAuraGroupFrameCount) ~= "function" then
		return true
	end
	local ok_count, count = pcall(container.GetAuraGroupFrameCount, container, group_key)
	if not ok_count or type(count) ~= "number" or is_secret(count) then
		return ok_count
	end
	local ok_all = true
	for index = 1, count do
		local ok_frame, frame = pcall(container.GetAuraGroupFrame, container, group_key, index)
		if ok_frame and frame ~= nil then
			local ok_size = pcall(function()
				frame:SetSize(width, height)
			end)
			ok_all = ok_all and ok_size
		end
	end
	return ok_all
end

local function set_shown(row_key, want)
	local state = A.state.rows[row_key]
	if state == nil then
		A.state.shown[row_key] = false
		return true
	end
	local container = state.container
	if container == nil then
		A.state.shown[row_key] = false
		return true
	end
	local ok
	if want then
		ok = pcall(container.Show, container)
	else
		ok = pcall(container.Hide, container)
	end
	if ok then
		A.state.shown[row_key] = want == true
	end
	return ok
end

local function set_row_point(container, bar, offset)
	if container == nil then
		return true
	end
	return (pcall(function()
		container:ClearAllPoints()
		container:SetPoint("BOTTOM", bar, "TOP", 0, offset)
	end))
end

--=========================================================================================
-- Weapon-enchant alarms: NOT a buff-row display (operator correction,
-- 2026-12-13 rework). The always-on native AddItemEnchantment registration
-- landed earlier this wave was removed: permanent enchant icons are clutter,
-- and the actionable signal is definite ABSENCE. There is no public
-- remove/clear for a registered item enchantment on the inbound mixin
-- (ClearItemEnchantments is private), so the removal is one-way by
-- construction: this module simply never registers anymore (frames a
-- previous build created are session-scoped and die with the reload).
-- The producer side lives with the consumers instead:
-- compat api.GetWeaponEnchantDetails(slot) tri-state, published expectation-
-- applied by classes/shaman.lua (weave_imbue_*_missing) and
-- classes/rogue.lua (rogue_poison_*_missing, behind show_rogue_poison_cue)
-- for the center-screen alert group to consume.
--=========================================================================================

-- Push the wanted icon layout to every existing row; returns true when nothing was due.
local function sync_layout(ST)
	local width = A.option_size(class_db(ST))
	local height = A.option_height(class_db(ST))
	local spacing = A.option_spacing(class_db(ST))
	local grow = A.option_grow(class_db(ST))
	local current = A.state.layout
	if current ~= nil and current.width == width and current.height == height
		and current.spacing == spacing and current.grow == grow then
		return false
	end
	local size_changed = current ~= nil and (current.width ~= width or current.height ~= height)
	local grow_changed = current == nil or current.grow ~= grow
	local ok_all = true
	for index = 1, #ROW_KEYS do
		local key = ROW_KEYS[index]
		local container = A.state.rows[key].container
		local row = A.ROWS[key]
		if container ~= nil and row ~= nil and row.group ~= nil then
			local ok_layout = pcall(container.SetAuraGroupLayout, container, row.group, {
				elementWidth = width,
				elementHeight = height,
				elementSpacing = spacing,
			})
			ok_all = ok_all and ok_layout
			if grow_changed then
				ok_all = apply_flow(container, grow) and ok_all
			end
			if size_changed then
				ok_all = resize_group_frames(container, row.group, width, height) and ok_all
			end
		end
	end
	A.state.layout = { width = width, height = height, spacing = spacing, grow = grow }
	A.state.layout_error = ok_all and nil or "layout"
	return true
end

--=========================================================================================
-- Driver / event frame (plain Frame; created before any native container)
--=========================================================================================
local function ensure_driver()
	if A.state.driver ~= nil then
		return A.state.driver
	end
	if type(CreateFrame) ~= "function" or UIParent == nil then
		A.state.inert = true
		return nil
	end
	local ok, frame = pcall(CreateFrame, "Frame", A.DRIVER_NAME, UIParent)
	if not ok or frame == nil then
		-- The client cannot create frames at all: no retry can change that.
		A.state.inert = true
		return nil
	end
	A.state.driver = frame
	local ok_update = pcall(frame.SetScript, frame, "OnUpdate", function(_, elapsed)
		A.on_update(elapsed)
	end)
	if not ok_update then
		A.state.driver = nil
		A.state.inert = true
		return nil
	end
	pcall(frame.SetScript, frame, "OnEvent", function(_, event)
		A.on_event(event)
	end)
	pcall(frame.RegisterEvent, frame, "PLAYER_ENTERING_WORLD")
	return frame
end

--=========================================================================================
-- Row construction (resumable: a failed attempt retries the same frame, never a latch)
--=========================================================================================
local function build_row(ST, row_key)
	local row = A.ROWS and A.ROWS[row_key] or nil
	if type(row) ~= "table" then
		return true, false, false
	end
	local state = A.state.rows and A.state.rows[row_key] or nil
	if type(state) ~= "table" then
		return true, false, false
	end
	local list = A.state.lists and A.state.lists[row_key] or nil
	if type(list) ~= "table" then
		return true, false, false
	end
	if #list == 0 then
		return true, false, false
	end
	if state.container == nil then
		local container = create_container(row.container)
		if container == nil then
			A.state.error = "container:" .. row_key
			return false, false, true
		end
		local ok_setup = pcall(function()
			container:SetSize(1, 1)
			container:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 0)
			container:SetUnit(row.unit)
		end)
		if not ok_setup then
			pcall(container.Hide, container)
			A.state.error = "setup:" .. row_key
			return false, false, true
		end
		state.container = container
		state.created = true
	end
	local container = state.container
	if container == nil then
		return false, false, true
	end
	if not state.built then
		if not has_group(container, row.group) then
			local ok_group = pcall(container.AddAuraGroup, container, row.group, row.filter,
				group_options(row_key, list))
			if not ok_group or not has_group(container, row.group) then
				pcall(container.Hide, container)
				A.state.error = "group:" .. row_key
				return false, false, false
			end
		end
		state.built = true
	end
	if not state.flow_configured then
		state.flow_configured = apply_flow(container, current_grow()) and true or nil
	end
	if not state.enabled then
		state.enabled = (pcall(container.SetEnabled, container, true)) and true or nil
		if type(container.SetAuraProcessingPolicy) == "function" then
			pcall(container.SetAuraProcessingPolicy, container, 0)
		end
		if type(container.UpdateAllAuras) == "function" then
			pcall(container.UpdateAllAuras, container)
		end
	end
	return true, state.created == true, false
end

local function refresh_container_auras(container)
	if container == nil then
		return
	end
	if type(container.SetAuraProcessingPolicy) == "function" then
		pcall(container.SetAuraProcessingPolicy, container, 0)
	end
	if type(container.UpdateAllAuras) == "function" then
		pcall(container.UpdateAllAuras, container)
	end
end

--=========================================================================================
-- Anchor: topmost visible bar from plain geometry, fixed-band rows, no container measures
--=========================================================================================
-- The row must clear the hunter Auto Shot cast bar while it is SHOWN. When the visible
-- cast/Rapid Fire/target-warning top is above the topmost swing bar, anchor above that
-- widget (BAR_GAP + HUNTER_GAP). When no cast widget is visible, use
-- A.hunter_idle_reserve(db) (22 + configured cast height) above the ranged bar so the
-- idle and cast-visible anchors match exactly. Reading GetTop/IsShown is plain frame
-- geometry (not aura-container geometry), so it is secret-safe; the cast height is a
-- plain profile number.
-- Hot-path tables are module constants, not per-poll allocations: A.anchor() runs on
-- every 0.15 s maintenance pass, and these key/order lists were rebuilt each pass
-- (string literals + a table header). They are read-only; never mutate them.
local HUNTER_WIDGET_KEYS = { "cast_frame", "rapid_fire_bar", "target_warning" }
local HUNTER_ANCHOR_ORDER = { "ranged", "mainhand", "offhand" }
local STANDARD_ANCHOR_ORDER = { "mainhand", "offhand", "ranged" }

-- The bar frame a hand's rows sit above: the bar when it is built, else the hand's
-- always-shown anchor frame (same geometry band). It does NOT read IsShown: the
-- activity gate shows/hides the bar every cycle, and a row that followed it would
-- hop between hands each time (operator report 2026-12-16: auras jumping).
local function hand_stable_frame(ST, hand)
	local ok_bar, bar = pcall(ST.get_bar_frame, ST, hand)
	if ok_bar and bar ~= nil then
		return bar
	end
	local ok_anchor, anchor = pcall(ST.get_anchor_frame, ST, hand)
	if ok_anchor and anchor ~= nil then
		return anchor
	end
	return nil
end
local function topmost_hunter_widget(ST)
	local ui = (type(ST) == "table" and ST.hunter_ui) or st.hunter_ui
	if type(ui) ~= "table" then
		return nil, nil
	end
	local best, best_top
	for index = 1, #HUNTER_WIDGET_KEYS do
		local frame = ui[HUNTER_WIDGET_KEYS[index]]
		-- The Auto Shot window strip face must never anchor the rows
		-- (2026-12-17): the idle reserve already covers the strip's space, so
		-- anchoring to its top dropped the rows ~17 px on every shot window.
		if HUNTER_WIDGET_KEYS[index] == "cast_frame" and ui.cast_is_window_face == true then
			frame = nil
		end
		if frame ~= nil and frame_is_shown(frame) then
			local top = frame_top(frame)
			if top ~= nil and (best_top == nil or top > best_top) then
				best, best_top = frame, top
			end
		end
	end
	return best, best_top
end

function A.topmost_visible_bar(ST)
	if type(ST) ~= "table" or type(ST.iter_hands) ~= "function"
		or type(ST.get_bar_frame) ~= "function" then
		return nil, nil
	end
	local ok_iterator, iterator = pcall(ST.iter_hands, ST)
	if not ok_iterator or type(iterator) ~= "function" then
		return nil, nil
	end
	local best, best_top = nil, nil
	while true do
		local ok_hand, hand = pcall(iterator)
		if not ok_hand or hand == nil then
			break
		end
		-- Stable frames only (never the activity-gated IsShown): a hidden bar
		-- keeps its band, so the rows stay put through the show/hide cycle.
		local frame = hand_stable_frame(ST, hand)
		if frame ~= nil then
			local top = frame_top(frame)
			if top ~= nil and (best_top == nil or top > best_top) then
				best, best_top = frame, top
			end
		end
	end
	return best, best_top
end

-- The stable fallback geometry: the hand's ANCHOR frame. The activity gate hides the
-- BAR frame (main.lua ST:hide_bar hides bar_frame and the hiding anchor), never the
-- anchor frame, so its top is always readable and always the row the bar occupies. A row
-- pinned above it therefore stays put - and stays VISIBLE - while the swing bar is hidden
-- (idle, out of combat, the hunter cast bar down, or the ranged bar switched off), which
-- is the operator's 2026-11-14 report: the aura rows vanished whenever no bar was shown.
-- Hand preference: the hunter stack hangs under its ranged bar, every other class anchors
-- above its mainhand.
function A.static_anchor(ST)
	if type(ST) ~= "table" or type(ST.get_anchor_frame) ~= "function" then
		return nil, nil
	end
	local is_hunter = type(ST.player_class) == "string" and ST.player_class == "HUNTER"
	local order = is_hunter and HUNTER_ANCHOR_ORDER or STANDARD_ANCHOR_ORDER
	for index = 1, #order do
		local ok, frame = pcall(ST.get_anchor_frame, ST, order[index])
		if ok and frame ~= nil then
			local top = frame_top(frame)
			if top ~= nil then
				return frame, top
			end
		end
	end
	return nil, nil
end

function A.anchor(ST, force)
	if A.state.ready ~= true then
		return false
	end
	ST = ST or A.state.addon
	local db = class_db(ST)
	local enabled = A.option_enabled(db)
	local debuffs_on = A.option_debuffs(db)
	local height = A.option_height(db)
	local bar, bar_top = A.topmost_visible_bar(ST)
	local hunter_anchor, hunter_top = topmost_hunter_widget(ST)
	local hunter_anchored = hunter_top ~= nil and (bar_top == nil or hunter_top > bar_top)
	if hunter_anchored then
		bar, bar_top = hunter_anchor, hunter_top
	end
	local is_hunter = type(ST.player_class) == "string" and ST.player_class == "HUNTER"
	-- Nothing visible (idle / out of combat / every bar switched off): keep the rows up on
	-- the always-shown anchor frame instead of hiding them. This is geometry, not a
	-- visibility claim - the anchor frame is never hidden by the activity gate.
	if bar == nil then
		bar, bar_top = A.static_anchor(ST)
	end
	local base_gap
	if hunter_anchored then
		-- Visible Auto Shot cast bar / Rapid Fire / target warning: sit above it.
		base_gap = A.BAR_GAP + A.HUNTER_GAP
	elseif is_hunter then
		-- No visible cast widget: reserve exactly the space the cast-visible
		-- anchor would occupy at the configured cast-bar height (no jump/overlap).
		base_gap = A.hunter_idle_reserve(db)
	else
		base_gap = A.BAR_GAP
	end

	local want_buffs = enabled and A.state.rows.buffs.container ~= nil and bar ~= nil
	local want_longbuffs = enabled and A.state.rows.longbuffs.container ~= nil and bar ~= nil
	local want_debuffs = enabled and debuffs_on and A.state.rows.debuffs.container ~= nil and bar ~= nil
	local ok = true
	if not bar or (not want_buffs and not want_longbuffs and not want_debuffs) then
		if A.state.shown.buffs ~= want_buffs then
			ok = set_shown("buffs", want_buffs) and ok
		end
		if A.state.shown.longbuffs ~= want_longbuffs then
			ok = set_shown("longbuffs", want_longbuffs) and ok
		end
		if A.state.shown.debuffs ~= want_debuffs then
			ok = set_shown("debuffs", want_debuffs) and ok
		end
		A.state.last.bar, A.state.last.bar_top = nil, nil
		A.state.last.buff_offset, A.state.last.longbuff_offset, A.state.last.debuff_offset = nil, nil, nil
		A.update_hawk_badge(ST)
		return ok
	end

	-- RESERVED BAND: never measure the debuff row (its geometry can be secret); the buff
	-- row sits above a fixed band computed from the configured icon height.
	local debuff_offset = base_gap
	local buff_offset = base_gap + (want_debuffs and (height + A.TEXT_CLEARANCE) or 0)
	-- The long-buff row stacks above the short buff row with the same reserved
	-- band (icon height + duration-text clearance), so a buff row's duration
	-- text never collides with a flask icon above it.
	local longbuff_offset = buff_offset + (want_buffs and (height + A.TEXT_CLEARANCE) or 0)
	local buffs_shown_changed = A.state.shown.buffs ~= want_buffs
	local longbuffs_shown_changed = A.state.shown.longbuffs ~= want_longbuffs
	local debuffs_shown_changed = A.state.shown.debuffs ~= want_debuffs
	local changed = force == true
		or A.state.last.bar ~= bar
		or A.state.last.bar_top ~= bar_top
		or A.state.last.buff_offset ~= buff_offset
		or A.state.last.longbuff_offset ~= longbuff_offset
		or A.state.last.debuff_offset ~= debuff_offset
		or A.state.last.buffs_container ~= A.state.rows.buffs.container
		or A.state.last.longbuffs_container ~= A.state.rows.longbuffs.container
		or A.state.last.debuffs_container ~= A.state.rows.debuffs.container
	local anchor_ok = true
	if changed then
		if want_debuffs then
			anchor_ok = set_row_point(A.state.rows.debuffs.container, bar, debuff_offset) and anchor_ok
		end
		if want_buffs then
			anchor_ok = set_row_point(A.state.rows.buffs.container, bar, buff_offset) and anchor_ok
		end
		if want_longbuffs then
			anchor_ok = set_row_point(A.state.rows.longbuffs.container, bar, longbuff_offset) and anchor_ok
		end
		if anchor_ok then
			A.state.last.bar, A.state.last.bar_top = bar, bar_top
			A.state.last.buff_offset, A.state.last.longbuff_offset, A.state.last.debuff_offset = buff_offset, longbuff_offset, debuff_offset
			A.state.last.buffs_container = A.state.rows.buffs.container
			A.state.last.longbuffs_container = A.state.rows.longbuffs.container
			A.state.last.debuffs_container = A.state.rows.debuffs.container
			A.state.anchor_error = nil
		else
			-- Taint rules can refuse a container SetPoint in combat; retry on the next pass.
			A.state.anchor_error = "setpoint"
		end
	end
	if buffs_shown_changed then
		ok = set_shown("buffs", want_buffs) and ok
	end
	if longbuffs_shown_changed then
		ok = set_shown("longbuffs", want_longbuffs) and ok
	end
	if debuffs_shown_changed then
		ok = set_shown("debuffs", want_debuffs) and ok
	end
	if force == true or (buffs_shown_changed and want_buffs) then
		refresh_container_auras(A.state.rows.buffs.container)
	end
	if force == true or (longbuffs_shown_changed and want_longbuffs) then
		refresh_container_auras(A.state.rows.longbuffs.container)
	end
	if force == true or (debuffs_shown_changed and want_debuffs) then
		refresh_container_auras(A.state.rows.debuffs.container)
	end
	A.update_hawk_badge(ST)
	return ok and anchor_ok
end

--=========================================================================================
-- Hunter Summon Hawk badge: synthetic count badge in the buff-row band (2.3.0).
-- DB2 wowf 1.60.1.71091 (bench/forever_census_2026-12-14.md sec 1.1) proves no
-- player aura can paint a hawk count: the cast ranks apply no self aura and
-- 1293248 is an 18 s creature summon, so the count comes from the CTH cast
-- recorder (class_tools_hud.lua get_active_hawks), never from aura reads.
-- Talent guard (hard requirement): the newest-first rank ladder is probed
-- through api.is_spell_known_state; only known == true passes. not_known AND
-- unknown (no probe could answer) both fail closed and hide the badge. A
-- definitive verdict is cached for the session (respec needs a /reload, the
-- same caveat as the aura lists built once at init); an "unknown" verdict is
-- NOT latched, so a spellbook that answers late can still turn the badge on.
--=========================================================================================
local function hawk_badge_hide()
	if A.state.hawk_badge ~= nil then
		pcall(A.state.hawk_badge.Hide, A.state.hawk_badge)
	end
	return false
end

local function hawk_talent_known(_ST)
	if A.state.hawk_talent == true then
		return true
	end
	if A.state.hawk_talent == false and A.state.hawk_talent_state == "not_known" then
		return false
	end
	local api = st.api
	if type(api) ~= "table" then
		A.state.hawk_talent, A.state.hawk_talent_state = false, "unknown"
		return false
	end
	local verdict, state = false, "unknown"
	for index = 1, #A.HAWK_SPELL_IDS do
		local spell_id = A.HAWK_SPELL_IDS[index]
		if type(api.is_spell_known_state) == "function" then
			local ok, known, answer_state = pcall(api.is_spell_known_state, spell_id)
			if ok and known == true and not is_secret(known) then
				verdict, state = true, "known"
				break
			elseif ok and answer_state == "not_known" then
				state = "not_known"
			end
		elseif type(api.is_spell_known) == "function" then
			local ok, known = pcall(api.is_spell_known, spell_id)
			if ok and known == true and not is_secret(known) then
				verdict, state = true, "known"
				break
			elseif ok then
				state = "not_known"
			end
		else
			break
		end
	end
	A.state.hawk_talent, A.state.hawk_talent_state = verdict, state
	return verdict
end

local function ensure_hawk_badge(ST)
	if A.state.hawk_badge ~= nil then
		return A.state.hawk_badge
	end
	if type(CreateFrame) ~= "function" or UIParent == nil then
		return nil
	end
	local width = A.option_size(class_db(ST))
	local height = A.option_height(class_db(ST))
	local ok, frame = pcall(function()
		local badge = CreateFrame("Frame", A.HAWK_BADGE_NAME, UIParent)
		badge:SetSize(width, height)
		badge:Hide()
		local icon = badge:CreateTexture(nil, "OVERLAY")
		icon:SetAllPoints(badge)
		if type(icon.SetTexCoord) == "function" then
			icon:SetTexCoord(A.ICON_TEXCOORD[1], A.ICON_TEXCOORD[2], A.ICON_TEXCOORD[3], A.ICON_TEXCOORD[4])
		end
		local borders = {}
		local edges = {
			{ "TOPLEFT", "TOPRIGHT", true },
			{ "BOTTOMLEFT", "BOTTOMRIGHT", true },
			{ "TOPLEFT", "BOTTOMLEFT", false },
			{ "TOPRIGHT", "BOTTOMRIGHT", false },
		}
		for index = 1, #edges do
			local edge = edges[index]
			local line = badge:CreateTexture(nil, "OVERLAY")
			line:SetColorTexture(A.HAWK_ONE_BORDER_COLOR[1], A.HAWK_ONE_BORDER_COLOR[2],
				A.HAWK_ONE_BORDER_COLOR[3], A.HAWK_ONE_BORDER_COLOR[4])
			local pt_a = edge[1] --[[@as "TOPLEFT" | "TOPRIGHT" | "BOTTOMLEFT" | "BOTTOMRIGHT"]]
			local pt_b = edge[2] --[[@as "TOPLEFT" | "TOPRIGHT" | "BOTTOMLEFT" | "BOTTOMRIGHT"]]
			line:SetPoint(pt_a, badge, pt_a, 0, 0)
			line:SetPoint(pt_b, badge, pt_b, 0, 0)
			if edge[3] then line:SetHeight(1) else line:SetWidth(1) end
			borders[#borders + 1] = line
		end
		local count_text = badge:CreateFontString(nil, "OVERLAY")
		count_text:SetPoint("BOTTOMLEFT", badge, "BOTTOMLEFT", 2, 1)
		local expiry_text = badge:CreateFontString(nil, "OVERLAY")
		expiry_text:SetPoint("BOTTOMRIGHT", badge, "BOTTOMRIGHT", -2, 1)
		expiry_text:SetJustifyH("RIGHT")
		-- v2.3.0 text pass: sibling aura texts are OUTLINE + 1px shadow + white;
		-- the badge text shipped flags=nil with no shadow/colour, so it washed
		-- out over bright icons/glow. Guarded like every sibling setter.
		local function style_badge_text(text)
			if type(text.SetFont) == "function" then
				pcall(text.SetFont, text, font_path(), A.COUNT_FONT_SIZE, "OUTLINE")
			end
			if type(text.SetTextColor) == "function" then
				pcall(text.SetTextColor, text, 1, 1, 1, 1)
			end
			if type(text.SetShadowColor) == "function" then
				pcall(text.SetShadowColor, text, 0, 0, 0, 1)
			end
			if type(text.SetShadowOffset) == "function" then
				pcall(text.SetShadowOffset, text, 1, -1)
			end
		end
		style_badge_text(count_text)
		style_badge_text(expiry_text)
		badge._hawk_icon, badge._hawk_borders = icon, borders
		badge._hawk_count_text, badge._hawk_expiry_text = count_text, expiry_text
		return badge
	end)
	if ok and frame ~= nil then
		A.state.hawk_badge = frame
		return frame
	end
	return nil
end

-- Seat the badge in the buff-row band, immediately outside the buff container
-- on the grow side's opposite edge (leftmost slot for the default right grow):
-- relative points only, so no (possibly secret) container geometry is ever
-- measured. Re-seats only when grow, size, spacing or the container changes
-- (the sync_layout latch pattern); the badge follows the container's anchor.
local function seat_hawk_badge(ST, badge)
	local container = A.state.rows.buffs.container
	if container == nil then
		return false
	end
	local db = class_db(ST)
	local grow = A.option_grow(db)
	local width = A.option_size(db)
	local height = A.option_height(db)
	local spacing = A.option_spacing(db)
	local seat_key = grow .. "|" .. tostring(container) .. "|" .. width .. "x" .. height .. "+" .. spacing
	if badge._hawk_seat_key == seat_key then
		return true
	end
	local ok = pcall(function()
		badge:ClearAllPoints()
		badge:SetSize(width, height)
		if grow == "left" then
			badge:SetPoint("BOTTOMLEFT", container, "BOTTOMRIGHT", spacing, 0)
		else
			badge:SetPoint("BOTTOMRIGHT", container, "BOTTOMLEFT", -spacing, 0)
		end
	end)
	if ok then
		badge._hawk_seat_key = seat_key
	end
	return ok
end

function A.update_hawk_badge(ST, now)
	ST = ST or A.state.addon
	if A.available ~= true or type(ST) ~= "table" then
		return hawk_badge_hide()
	end
	if plain_upper(ST.player_class) ~= "HUNTER" then
		return hawk_badge_hide()
	end
	if not hawk_talent_known(ST) then
		return hawk_badge_hide()
	end
	local cth = st.class_tools_hud
	if type(cth) ~= "table" or type(cth.get_active_hawks) ~= "function" then
		return hawk_badge_hide()
	end
	if A.state.ready ~= true or A.state.shown.buffs ~= true then
		return hawk_badge_hide()
	end
	local at = now
	if type(at) ~= "number" or is_secret(at) then
		at = nil
	end
	local ok, count, remaining = pcall(cth.get_active_hawks, at)
	if not ok or type(count) ~= "number" or is_secret(count) or count <= 0 then
		return hawk_badge_hide()
	end
	count = math.floor(count)
	local badge = ensure_hawk_badge(ST)
	if badge == nil then
		return hawk_badge_hide()
	end
	local icon = badge._hawk_icon_value
	if icon == nil then
		local api = st.api
		if type(api) == "table" and type(api.GetSpellInfo) == "function" then
			local ok_icon, _, _, resolved = pcall(api.GetSpellInfo, A.HAWK_SPELL_ID)
			if ok_icon and (type(resolved) == "string" or type(resolved) == "number")
				and not is_secret(resolved) then
				icon = resolved
				badge._hawk_icon_value = resolved
				if badge._hawk_icon ~= nil and type(badge._hawk_icon.SetTexture) == "function" then
					pcall(badge._hawk_icon.SetTexture, badge._hawk_icon, resolved)
				end
			end
		end
	end
	if icon == nil then
		return hawk_badge_hide()
	end
	if not seat_hawk_badge(ST, badge) then
		return hawk_badge_hide()
	end
	if badge._hawk_count_text ~= nil then
		pcall(badge._hawk_count_text.SetText, badge._hawk_count_text, string.format("%d", count))
	end
	if badge._hawk_expiry_text ~= nil then
		local expiry = ""
		if type(remaining) == "number" and not is_secret(remaining) and remaining > 0 then
			expiry = string.format("%ds", math.ceil(remaining))
		end
		pcall(badge._hawk_expiry_text.SetText, badge._hawk_expiry_text, expiry)
	end
	local color = count >= 2 and A.HAWK_MAX_BORDER_COLOR or A.HAWK_ONE_BORDER_COLOR
	if badge._hawk_border_color ~= color then
		badge._hawk_border_color = color
		if type(badge._hawk_borders) == "table" then
			for index = 1, #badge._hawk_borders do
				local line = badge._hawk_borders[index]
				if type(line.SetColorTexture) == "function" then
					pcall(line.SetColorTexture, line, color[1], color[2], color[3], color[4])
				end
			end
		end
	end
	local shown = pcall(badge.Show, badge)
	return shown == true
end

function A.on_target_changed()
	if A.available ~= true or A.state.inert == true or A.state.ready ~= true then
		return
	end
	if A.state.shown.debuffs == true then
		refresh_container_auras(A.state.rows.debuffs.container)
	end
end

--=========================================================================================
-- Init and lifecycle
--=========================================================================================
function A.retry_create(ST)
	local now = now_seconds()
	if type(now) == "number" and type(A.state.next_retry) == "number" and now < A.state.next_retry then
		return false
	end
	local ok, result = pcall(A.init, ST or A.state.addon)
	if not ok then
		A.state.error = tostring(result)
		result = false
	end
	if result == true then
		A.state.next_retry = nil
	else
		A.state.next_retry = type(now) == "number" and (now + A.RETRY_INTERVAL) or nil
	end
	return result == true
end

--=========================================================================================
-- Race-token rebuild (2026-12-13, audit G13): UnitRace is
-- SecretWhenUnitIdentityRestricted on Forever (origin/forever
-- UnitDocumentation.lua:2928), so lists latched at init while the identity
-- was restricted lack the racial merge all session. Rebuild only on a
-- token transition INTO readable: current differs from the build-time
-- snapshot AND current has a readable token. Never rebuild into
-- secret/nil (a readable-at-init list is kept through combat), and never
-- churn while stable (snapshot equality short-circuits). OOC only.
--=========================================================================================
local function race_rebuild_pending()
	local prev = A.state.race_tokens
	if type(prev) ~= "table" then
		return false
	end
	local cur_file, cur_localized = A.player_race_tokens()
	if cur_file == nil and cur_localized == nil then
		return false
	end
	return prev.file ~= cur_file or prev.localized ~= cur_localized
end
A.race_rebuild_pending = race_rebuild_pending

local function rebuild_lists_for_race(ST)
	if not race_rebuild_pending() then
		return false
	end
	if in_combat() then
		return false
	end
	if type(A.state.lists) ~= "table" then
		return false
	end
	local class = A.state.class or plain_upper(type(ST) == "table" and ST.player_class or nil)
	if class == nil then
		return false
	end
	local cur_file, cur_localized = A.player_race_tokens()
	A.state.lists.buffs = A.build_buff_list(class, cur_file, cur_localized)
	A.state.race_tokens = { file = cur_file, localized = cur_localized }
	-- includeSpellIDs is securecopied at AddAuraGroup time and the Forever
	-- API has no RemoveAuraGroup (origin/forever
	-- Blizzard_CustomAuraContainer.lua:286 - AddAuraGroup asserts the key
	-- is new): when the buff row already exists, hide + drop its container
	-- state and rebuild it now (OOC guard above makes creation legal).
	local row_state = A.state.rows and A.state.rows.buffs
	if type(row_state) == "table" and row_state.container ~= nil then
		pcall(row_state.container.Hide, row_state.container)
		row_state.container = nil
		row_state.built = false
		row_state.created = nil
		row_state.enabled = false
		row_state.flow_configured = nil
		A.state.shown.buffs = false
		build_row(ST, "buffs")
		A.state.layout = nil
	end
	-- Diag receipt (R4, 2026-12-13): count successful rebuilds only (this return-true
	-- path); the initial list build above never reaches here. Session-lifetime.
	A.state.race_rebuilds = A.state.race_rebuilds + 1
	return true
end

function A.init(ST)
	if A.available ~= true or A.state.inert == true then
		return false
	end
	if A.state.ready == true then
		rebuild_lists_for_race(type(ST) == "table" and ST or A.state.addon)
		return true
	end
	if type(ST) == "table" then
		A.state.addon = ST
	end
	ST = A.state.addon
	if type(ST) ~= "table" then
		return false
	end
	-- 2026-11-09 operator: the aura icon width was raised by 5 px (22 -> 27). A profile
	-- saved under the old 22 px width default is migrated once; a later explicit width is kept.
	local size_db = class_db(ST)
	if type(size_db) == "table" and tonumber(size_db.aura_icons_size) == 22
		and size_db.aura_icons_size_27 ~= true then
		size_db.aura_icons_size = 27
		size_db.aura_icons_size_27 = true
	end
	if type(CreateFrame) ~= "function" or UIParent == nil then
		A.state.inert = true
		A.state.error = "environment"
		return false
	end

	-- Lists built on an earlier deferred attempt may predate readable race
	-- tokens: rebuild the racial portion before any row is (re)created below.
	rebuild_lists_for_race(ST)

	if A.state.lists == nil then
		local class = plain_upper(ST.player_class)
		-- Fail closed: the row is per-class. A class with no list is never shown another
		-- class's auras and never leaves an empty frame behind - the module is inert for
		-- it, even though the shared ids alone would be technically valid.
		if class == nil or (A.BUFFS[class] == nil and A.DEBUFFS[class] == nil) then
			A.state.no_class_list = true
			return false
		end
		local race_token, race_localized = A.player_race_tokens()
		A.state.class = class
		A.state.lists = {
			buffs = A.build_buff_list(class, race_token, race_localized),
			longbuffs = A.build_longbuff_list(class),
			debuffs = A.build_debuff_list(class),
		}
		A.state.race_tokens = { file = race_token, localized = race_localized }
	end
	if #A.state.lists.buffs == 0 and #A.state.lists.debuffs == 0 then
		A.state.no_class_list = true
		return false
	end

	-- The plain driver comes first: it is the only frame that may exist during combat
	-- lockdown, and it is what retries the native containers once combat ends.
	if ensure_driver() == nil then
		A.state.error = "driver"
		return false
	end
	if in_combat() then
		-- Native aura containers are never created in combat lockdown. The driver's
		-- throttled pass retries; PLAYER_ENTERING_WORLD retries too.
		A.state.deferred = "combat"
		return false
	end
	A.state.deferred = nil
	A.state.attempts = A.state.attempts + 1

	local buff_ok, buff_created, buff_fatal = build_row(ST, "buffs")
	if buff_fatal then
		return false
	end
	local longbuff_ok, longbuff_created, longbuff_fatal = build_row(ST, "longbuffs")
	if longbuff_fatal then
		return false
	end
	local debuff_ok, debuff_created, debuff_fatal = build_row(ST, "debuffs")
	if debuff_fatal then
		return false
	end
	if not buff_ok and not longbuff_ok and not debuff_ok then
		A.state.error = A.state.error or "row"
		return false
	end

	-- A row created in this attempt already received the current layout through
	-- AddAuraGroup; forcing one explicit push afterwards keeps a container that survived
	-- an earlier failed attempt in sync with the current settings.
	if buff_created or longbuff_created or debuff_created then
		A.state.layout = nil
	end
	A.state.ready = true
	A.state.error = nil
	sync_layout(ST)
	A.anchor(ST, true)
	return true
end

function A.maintain(ST)
	ST = ST or A.state.addon
	if A.available ~= true or A.state.inert == true then
		return
	end
	if A.state.ready ~= true then
		A.retry_create(ST)
		return
	end
	rebuild_lists_for_race(ST)
	sync_layout(ST)
	A.anchor(ST, false)
	A.update_hawk_badge(ST)
end

function A.apply_settings(ST)
	if A.available ~= true or A.state.inert == true then
		return false
	end
	ST = ST or A.state.addon
	if type(ST) ~= "table" or A.state.ready ~= true then
		return false
	end
	sync_layout(ST)
	A.anchor(ST, true)
	return true
end

function A.on_update(elapsed)
	if A.available ~= true or A.state.inert == true then
		return
	end
	local delta = tonumber(elapsed) or 0
	if is_secret(delta) then
		delta = 0
	end
	if delta <= 0 then
		A.state.elapsed = 0
	else
		A.state.elapsed = A.state.elapsed + delta
		if A.state.elapsed < A.MAINTAIN_INTERVAL then
			return
		end
		A.state.elapsed = 0
	end
	local ok, err = pcall(A.maintain, A.state.addon)
	if not ok then
		A.state.failures = (A.state.failures or 0) + 1
		A.state.last_error = tostring(err)
		if A.state.failures == 1 then
			announce("The aura icon row update failed and was isolated: " .. tostring(err))
		end
	end
end

function A.on_event(event)
	if event ~= "PLAYER_ENTERING_WORLD" then
		return
	end
	if A.available ~= true or A.state.inert == true then
		return
	end
	A.state.elapsed = 0
	if A.state.ready == true then
		-- World entry / UI scale / resolution: force a fresh anchor.
		A.anchor(A.state.addon, true)
	else
		pcall(A.init, A.state.addon)
	end
end

--=========================================================================================
-- Diagnostics (a later /st diag lane can print these; nothing here is required to render)
--=========================================================================================
function A.aura_data_secret()
	local secrets = rawget(_G, "C_Secrets")
	if type(secrets) ~= "table" or type(secrets.ShouldAurasBeSecret) ~= "function" then
		return nil
	end
	local ok, secret = pcall(secrets.ShouldAurasBeSecret)
	if not ok then
		return true
	end
	return secret == true
end

function A.diagnostics()
	local ST = A.state.addon
	local db = class_db(ST)
	return {
		available = A.available == true,
		ready = A.state.ready == true,
		buff = A.state.rows.buffs.container ~= nil,
		longbuff = A.state.rows.longbuffs.container ~= nil,
		debuff = A.state.rows.debuffs.container ~= nil,
		buff_built = A.state.rows.buffs.built == true,
		longbuff_built = A.state.rows.longbuffs.built == true,
		debuff_built = A.state.rows.debuffs.built == true,
		buff_shown = A.state.shown.buffs == true,
		longbuff_shown = A.state.shown.longbuffs == true,
		debuff_shown = A.state.shown.debuffs == true,
		bar = A.state.last.bar ~= nil,
		attempts = A.state.attempts or 0,
		error = A.state.error,
		deferred = A.state.deferred,
		anchor_error = A.state.anchor_error,
		layout_error = A.state.layout_error,
		aura_secret = A.aura_data_secret(),
		size = A.option_size(db),
		height = A.option_height(db),
		spacing = A.option_spacing(db),
		grow = A.option_grow(db),
	}
end

if st.debug then st.utils.print_msg('-- Parsed aura_icons.lua correctly') end
