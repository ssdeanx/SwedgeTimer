------------------------------------------------------------------------------------
-- Module to contain config default
------------------------------------------------------------------------------------
local addon_name, st = ...
-- No LSM/LWIN fetch here: defaults are plain media-key strings and positions; the
-- only LSM/LWIN handles live in option_table_presets.lua / option_tables.lua and
-- bars.lua, which resolve them at runtime.
---@class ST: AceAddon-3.0
---@field defaults table
---@field class_defaults table
---@field PRACTICE_DEFAULTS table
---@field THEME_PRESETS table
---@field DEATHKNIGHT table
---@field DRUID table
---@field HUNTER table
---@field MAGE table
---@field PALADIN table
---@field PRIEST table
---@field ROGUE table
---@field SHAMAN table
---@field WARLOCK table
---@field WARRIOR table
---@field APPEARANCE_DEFAULTS_MIGRATION_FLAG string
---@field APPEARANCE_OLD_BACKGROUND_COLOR number[]
---@field migrate_appearance_defaults fun(profile: table): number
---@field CLASS_COLOR_DEFAULTS_MIGRATION_FLAG string
---@field OLD_GENERIC_BAR_COLOR_90 number[]
---@field OLD_GENERIC_BAR_COLOR_85 number[]
---@field OLD_DRUID_BAR_COLOR number[]
---@field migrate_class_color_defaults fun(profile: table): number
---@field migrate_bar_color_alpha1_defaults fun(profile: table): number
---@field HUNTER_AUTOSHOT_MIGRATION_FLAG string
---@field migrate_hunter_autoshot_defaults fun(profile: table): number
---@field migrate_hunter_autoshot_colorfix fun(profile: table): number
---@field FOREVER_DEBUFF_BARS_228_FLAG string
---@field migrate_forever_debuff_bars_228 fun(profile: table): number
---@field BARS_POLISH_228_FLAG string
---@field migrate_bars_polish_228 fun(profile: table): number
---@field DRUID_COMBO_228_FLAG string
---@field migrate_druid_combo_228 fun(profile: table): number
local ST = LibStub("AceAddon-3.0"):GetAddon(addon_name)

------------------------------------------------------------------------------------
-- Default settings for the addon.
ST.defaults = {

	profile = {

		-- Top level
		welcome_message = true,
		enabled = true, -- top level control

		-- Per-tick budget counters (diag.lua). Off by default; true enables the counting
		-- wrappers for /st diag at the next login or reload (the off path installs the
		-- original OnUpdate handlers untouched).
		diag_tick_counters = false,

		-- UI animation (LibAnimate door, main.lua) + What's New login popup
		-- (whats_new.lua). Both ship ON; consumers read nil-safe (`~= false`),
		-- so a profile that predates these keys behaves exactly like a fresh
		-- one. whats_new_seen_version is deliberately unshipped: absent reads
		-- as "unseen" and is stamped with ST.addon_version when the popup shows.
		animate_ui = true,
		show_whats_new = true,

		-- Enemy swing bar (enemy_swing.lua). Off by default; the top-level toggle arms
		-- the hostile-target swing bar on the classic-line families (inert elsewhere).
		enemy_swing_enabled = false,

		-- Hide Blizzard's built-in swing timer (WoW Forever). Off by default (nil-safe);
		-- when true, suppresses Blizzard_SwingTimer frames on WoW Forever / Camelot.
		hide_blizzard_swing_timer = false,

		-- Practice progression + stats (practice_progress.lua / practice_stats.lua).
		-- The default shape of the saved blob: a fresh profile starts from a valid,
		-- fully-shaped practice state instead of an absent one. The table is the
		-- AceDB DEFAULT - it is never mutated: the hook (practice_ui.lua) REPLACES
		-- the profile key with the repaired blob
		-- (db.profile.practice = st.practice_progress.migrate(db.profile.practice)).
		practice = ST.PRACTICE_DEFAULTS,

		-- Frame strata/draw level
		frame_strata = "MEDIUM",
		draw_level = 10,

		-- Bar visual behaviour
		bar_full_delay = 0.05,

		-- Latency scale factors.
		latency_linear_offset = 0.0,
		latency_scale_factor = 1.0,

		-- GCD marker offsets
		gcd_marker_offset_mode = "None",

		-- Deadzone
		deadzone_scale_factor = 1.1,

		-- Class-specific defaults
		['**'] = ST.class_defaults,
		DEATHKNIGHT = ST.DEATHKNIGHT.defaults,
		DRUID = ST.DRUID.defaults,
		HUNTER = ST.HUNTER.defaults,
		MAGE = ST.MAGE.defaults,
		PALADIN = ST.PALADIN.defaults,
		PRIEST = ST.PRIEST.defaults,
		ROGUE = ST.ROGUE.defaults,
		SHAMAN = ST.SHAMAN.defaults,
		WARLOCK = ST.WARLOCK.defaults,
		WARRIOR = ST.WARRIOR.defaults,
	},

}

--=========================================================================================
-- One-time appearance migration: opaque bar backdrop
--=========================================================================================
-- Operator order 2026-10-25: "make the background alpha high so its not fully see
-- through" - the BACKDROP only. The coloured progress fill (bar_color_default), the
-- border (border_color) and the HUD background are not touched by this migration.
--
-- ST.bar_defaults.background_color moved from {0,0,0,0.85} to {0,0,0,1.0}
-- (config_presets.lua). AceDB only fills keys that are ABSENT, so every profile that
-- logged in before this build keeps its saved 0.85 forever unless it is migrated.
--
-- WHAT MAY BE RAISED: only the exact old default {0, 0, 0, 0.85}. Any other value is a
-- user pick or a theme preset (ST.THEME_PRESETS ships 0.90 / 0.65 / 0.95 / 0.85 alpha
-- with non-black RGB) and is left exactly as saved. A hand whose ACTIVE theme preset
-- owns the stored colour is skipped too: "Classic Retro" ships exactly
-- {0,0,0,0.85} (config_presets.lua), and applying it stores that colour plus
-- theme_preset = "classic" (option_tables.lua:1326-1329) - that is a preset choice, not
-- an untouched default.
--
-- STORED SHAPE (verified, not assumed): AceDB's copyDefaults
-- (Libs/AceDB-3.0/AceDB-3.0.lua:88-131) rawsets a NEW table for every default table and
-- copies the leaves in, so an untouched profile holds a plain 4-element array
-- {0, 0, 0, 0.85} and the defaults table is never aliased into the profile (:117-124).
-- Black reads the same in both storage conventions: this key ships 0-1 floats, while the
-- colour setter stores 0-255 (option_tables.lua:1364-1368), and 0 == 0.0. That is what
-- makes the exact-match test safe; it also bounds it.
--
-- RESIDUAL (accepted, stated on bench/appearance_options_2026-10-25.md): a user who
-- deliberately picked pure black at 0.85 alpha through the colour picker is
-- byte-identical to an untouched default, and a "Classic Retro" preset the user then
-- switched to Custom leaves {0,0,0,0.85} with theme_preset = nil. Both take the opaque
-- default. There is no saved signal that distinguishes them (no per-key
-- touched-tracking exists), so the alternative would be to migrate nothing.
--
-- WHEN: ST:set_opts() (option_tables.lua) calls this once, before any widget can read a
-- colour (the getters read lazily at panel render). main.lua creates AceDB and then calls
-- set_opts() (main.lua:416-424), and the bars are built later in init_libs, so that is the
-- first settings-aware seam on the init path. Idempotent: the profile flag makes a second
-- call a no-op - and the flag is READ WITH rawget (see the function), because a plain read
-- of an absent profile key is a WRITE on a real AceDB profile.
ST.APPEARANCE_DEFAULTS_MIGRATION_FLAG = "appearance_defaults_213"

-- The exact old default this migration may raise. A future default move adds its own
-- step (and its own flag) next to this one rather than editing this value.
ST.APPEARANCE_OLD_BACKGROUND_COLOR = { 0.0, 0.0, 0.0, 0.85 }

-- The class rows a profile can carry: the same ten tokens ST.defaults.profile lists
-- above. Literal on purpose - a class row is only descended into when the token is a
-- class the addon ships.
local APPEARANCE_CLASS_TOKENS = {
	"DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
	"PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
}

-- Exact 4-element colour equality. Non-tables never match, so a corrupt saved colour is
-- skipped instead of indexed.
local function colors_equal(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

-- Is the stored backdrop owned by the hand's ACTIVE theme preset? Only then is it a
-- preset choice rather than the old default (the one collision is "Classic Retro").
local function preset_owns_background_color(hand)
	local presets = ST.THEME_PRESETS
	local key = hand.theme_preset
	if type(presets) ~= "table" or type(key) ~= "string" then
		return false
	end
	local preset = presets[key]
	return type(preset) == "table"
		and colors_equal(hand.background_color, preset.background_color)
end

-- Raises ONLY the untouched old default on every hand of every class row, then marks the
-- profile. Returns the number of hand colours it changed (0 on a second run). Nil-safe
-- by construction: a nil profile, a corrupt class row, a non-table hand or a non-table
-- colour is skipped, never thrown on - this runs on the login path.
--
-- THE FLAG IS READ WITH rawget, NOT A PLAIN INDEX. The live profile root is an AceDB table
-- carrying the '**' defaults metatable (ST.defaults.profile['**'] = ST.class_defaults;
-- Libs/AceDB-3.0/AceDB-3.0.lua:88-107): its __index CREATES a defaults-filled table, rawsets
-- it on the profile and returns it. A plain read is therefore truthy on the very FIRST
-- login and rawsets junk - which is exactly how the 2026-10-25 order (0.85 -> 1.0 backdrop)
-- silently never reached a single saved profile: this function returned 0 forever. rawget
-- reads only what was actually saved.
--
-- ONLY THE PLAIN BOOLEAN THIS FUNCTION WRITES COUNTS AS DONE. A table at the key is not a
-- run marker: it is what the defective read created, and the defective code returned 0
-- before it could ever reach its own write. Accepting any truthy value would leave every
-- profile that logged in with that build at 0.85 forever - the same silent failure in a new
-- shape - so a table (or any non-true value) runs the migration, then is replaced by `true`.
function ST.migrate_appearance_defaults(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.APPEARANCE_DEFAULTS_MIGRATION_FLAG) == true then
		return 0
	end
	local old = ST.APPEARANCE_OLD_BACKGROUND_COLOR
	local raised = 0
	for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
		-- rawget for the same reason: a class row the profile does not carry must stay
		-- absent (AceDB fills the shipped rows itself); a plain read would create one.
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			for _, hand in pairs(class_db) do
				-- A hand table carries no '**' metatable of its own (bar_defaults has no
				-- '*'/'**' entry, so AceDB only copies leaves into it), which is why the
				-- leaf reads here stay plain - they cannot create anything.
				if type(hand) == "table"
					and colors_equal(hand.background_color, old)
					and not preset_owns_background_color(hand) then
					hand.background_color = { 0.0, 0.0, 0.0, 1.0 }
					raised = raised + 1
				end
			end
		end
	end
	-- rawset: the marker is this function's own plain value, never a metatable write path.
	rawset(profile, ST.APPEARANCE_DEFAULTS_MIGRATION_FLAG, true)
	return raised
end

--=========================================================================================
-- One-time class color migration: raid class color progress fill (2.1.4)
--=========================================================================================
ST.CLASS_COLOR_DEFAULTS_MIGRATION_FLAG = "class_color_defaults_214"
ST.CLASS_COLOR_RANGED_MIGRATION_FLAG = "class_color_ranged_214"
ST.OLD_GENERIC_BAR_COLOR_90 = { 93, 58, 207, 0.9 }
ST.OLD_GENERIC_BAR_COLOR_85 = { 93, 58, 207, 0.85 }
ST.OLD_DRUID_BAR_COLOR = { 18, 85, 201, 1.0 }
ST.OLD_HUNTER_RANGED_BAR_COLOR = { 6, 143, 47, 0.9 }

function ST.migrate_class_color_defaults(profile)
	if type(profile) ~= "table" then
		return 0
	end
	local count = 0
	if rawget(profile, ST.CLASS_COLOR_DEFAULTS_MIGRATION_FLAG) ~= true then
		for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
			local class_db = rawget(profile, token)
			if type(class_db) == "table" then
				local mh = rawget(class_db, "mainhand")
				if type(mh) == "table" and type(mh.bar_color_default) == "table" then
					local c = mh.bar_color_default
					if colors_equal(c, ST.OLD_GENERIC_BAR_COLOR_90)
						or colors_equal(c, ST.OLD_GENERIC_BAR_COLOR_85)
						or colors_equal(c, ST.OLD_DRUID_BAR_COLOR) then
						if st and st.api and type(st.api.get_class_color_table) == "function" then
							mh.bar_color_default = st.api.get_class_color_table(token, 0.9)
							count = count + 1
						end
					end
				end
			end
		end
		rawset(profile, ST.CLASS_COLOR_DEFAULTS_MIGRATION_FLAG, true)
	end
	if rawget(profile, ST.CLASS_COLOR_RANGED_MIGRATION_FLAG) ~= true then
		local hunter_db = rawget(profile, "HUNTER")
		if type(hunter_db) == "table" then
			local ranged = rawget(hunter_db, "ranged")
			if type(ranged) == "table" and type(ranged.bar_color_default) == "table" then
				local c = ranged.bar_color_default
				if colors_equal(c, ST.OLD_HUNTER_RANGED_BAR_COLOR)
					or colors_equal(c, ST.OLD_GENERIC_BAR_COLOR_90)
					or colors_equal(c, ST.OLD_GENERIC_BAR_COLOR_85) then
					if st and st.api and type(st.api.get_class_color_table) == "function" then
						ranged.bar_color_default = st.api.get_class_color_table("HUNTER", 0.9)
						count = count + 1
					end
				end
			end
		end
		rawset(profile, ST.CLASS_COLOR_RANGED_MIGRATION_FLAG, true)
	end
	return count
end

--=========================================================================================
-- One-time full-alpha class colour migration (2.2.3)
--=========================================================================================
-- Operator order (2026-11-28, v2.2.3): every swing hand - ranged, mainhand and offhand -
-- ships the player's CLASS colour at FULL alpha. Older builds shipped class colours dimmed
-- (0.9 on the mainhand/ranged) and non-class colours for the off hand (teal 0.8/0.9), the
-- caster wand (violet 1.0) and the rogue/warrior ranged hand (dark red 0.8), so this
-- migration rewrites ONLY an exact match to one of those shipped values (or to the
-- class colour at a dimmed alpha) into get_class_color_table(token, 1). A colour the
-- player picked is never touched: a near-miss alpha, a custom RGB or a corrupt value is
-- preserved as-is.
ST.BAR_COLOR_ALPHA1_MIGRATION_FLAG = "bar_color_alpha1_223"
ST.OLD_OFFHAND_BAR_COLOR_80 = { 13, 79, 115, 0.8 }
ST.OLD_OFFHAND_BAR_COLOR_90 = { 13, 79, 115, 0.9 }
ST.OLD_RANGED_VIOLET = { 125, 10, 201, 1.0 }
ST.OLD_RANGED_DARK_RED = { 112, 8, 11, 0.8 }

-- The shipped NON-class colours in one list, so the migration never grows a branch per
-- hand. Every entry is a colour some build shipped as a default; anything else was chosen
-- by the player.
local OLD_SHIPPED_BAR_COLORS = {
	ST.OLD_GENERIC_BAR_COLOR_90,
	ST.OLD_GENERIC_BAR_COLOR_85,
	ST.OLD_DRUID_BAR_COLOR,
	ST.OLD_HUNTER_RANGED_BAR_COLOR,
	ST.OLD_OFFHAND_BAR_COLOR_80,
	ST.OLD_OFFHAND_BAR_COLOR_90,
	ST.OLD_RANGED_VIOLET,
	ST.OLD_RANGED_DARK_RED,
}

local function bar_color_is_old_shipped(color)
	for _, old in ipairs(OLD_SHIPPED_BAR_COLORS) do
		if colors_equal(color, old) then
			return true
		end
	end
	return false
end

-- The class colour at the ONE alpha a previous build shipped (0.9 - the value
-- migrate_class_color_defaults wrote, and the mainhand/ranged default before 2.2.3).
-- Deliberately an EXACT alpha match: a player who dimmed the class colour to any other
-- alpha made a choice, and the operator rule is that a choice is never overwritten.
local OLD_CLASS_COLOR_ALPHA = 0.9

local function bar_color_is_dimmed_class_color(color, class_color)
	return type(color) == "table" and type(class_color) == "table"
		and color[1] == class_color[1]
		and color[2] == class_color[2]
		and color[3] == class_color[3]
		and color[4] == OLD_CLASS_COLOR_ALPHA
end

function ST.migrate_bar_color_alpha1_defaults(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.BAR_COLOR_ALPHA1_MIGRATION_FLAG) == true then
		return 0
	end
	local get_class_color_table = st and st.api and st.api.get_class_color_table
	if type(get_class_color_table) ~= "function" then
		-- No class-colour source this session: leave the profile untouched and do NOT
		-- latch the flag, so the migration runs on the next session that can resolve it.
		return 0
	end
	local hands = { "mainhand", "offhand", "ranged" }
	local changed = 0
	for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
		-- rawget for the AceDB trap: a class row the profile does not carry must stay
		-- absent instead of being created by a plain read.
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			local target = get_class_color_table(token, 1)
			if type(target) == "table" then
				for _, hand_name in ipairs(hands) do
					-- Hand tables carry no '**' metatable of their own, so these leaf
					-- reads cannot create anything (see migrate_appearance_defaults).
					local hand = rawget(class_db, hand_name)
					if type(hand) == "table" then
						local color = hand.bar_color_default
						if type(color) == "table"
							and not colors_equal(color, target)
							and (bar_color_is_old_shipped(color)
								or bar_color_is_dimmed_class_color(color, target)) then
							hand.bar_color_default = target
							changed = changed + 1
						end
					end
				end
			end
		end
	end
	rawset(profile, ST.BAR_COLOR_ALPHA1_MIGRATION_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time hunter Auto Shot appearance migration (2.2.7, 2026-12-12)
--=========================================================================================
-- The hunter RANGED (Auto Shot) hand now ships WHITE {255,255,255,1} and every hunter
-- hand ships a translucent black backdrop {0,0,0,0.75} (config_presets.lua). AceDB only
-- fills ABSENT keys, so a saved profile keeps its saved class-colour fill and opaque
-- backdrop forever unless migrated. This pass rewrites ONLY exact matches to a
-- previously shipped default:
--   fill  - the hunter class colour at alpha 1 (the sandbox fallback literal and, when
--           the client can resolve it, the live get_class_color_table("HUNTER", 1)), the
--           same colour dimmed to 0.9, or any entry of OLD_SHIPPED_BAR_COLORS. Runs after
--           migrate_bar_color_alpha1_defaults in set_opts, so a profile still carrying
--           the old generic purple is first resolved to the class colour and then here.
--   backdrop - the generic shipped defaults {0,0,0,1.0} (current) and {0,0,0,0.85}
--           (pre-2026-10-25), unless the hand's ACTIVE theme preset owns the colour
--           ("Classic Retro" ships exactly {0,0,0,0.85}).
-- Any other value is a player pick (custom RGB, near-miss alpha, preset colour) and is
-- never touched. Residual, accepted as with the migrations above: a player who
-- deliberately picked byte-identical values is indistinguishable from an untouched
-- default and takes the new default. The hunter class table is read with rawget (the
-- '**' trap: a plain read creates and persists a defaults-filled row), the flag is read
-- with rawget and only the plain boolean true counts as done, and fresh tables are
-- written - never aliases of the constants below.
ST.HUNTER_AUTOSHOT_MIGRATION_FLAG = "hunter_autoshot_227"
-- The hunter class colour at alpha 1 as the no-api fallback in config_presets.lua
-- ships it; the live client value is matched dynamically when resolvable.
ST.HUNTER_AUTOSHOT_OLD_FILL = { 171, 212, 115, 1.0 }

local function hunter_autoshot_fill_is_old_shipped(color, hunter_class_color)
	if colors_equal(color, ST.HUNTER_AUTOSHOT_OLD_FILL) then
		return true
	end
	if bar_color_is_old_shipped(color) then
		return true
	end
	if type(hunter_class_color) == "table" then
		return colors_equal(color, hunter_class_color)
			or bar_color_is_dimmed_class_color(color, hunter_class_color)
	end
	return false
end

function ST.migrate_hunter_autoshot_defaults(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.HUNTER_AUTOSHOT_MIGRATION_FLAG) == true then
		return 0
	end
	local changed = 0
	local hunter_db = rawget(profile, "HUNTER")
	if type(hunter_db) == "table" then
		local get_class_color_table = st and st.api and st.api.get_class_color_table
		local hunter_class_color
		if type(get_class_color_table) == "function" then
			hunter_class_color = get_class_color_table("HUNTER", 1)
		end
		-- Backdrop first on each hand: exact generic defaults only, preset-owned kept.
		for _, hand_name in ipairs({ "mainhand", "offhand", "ranged" }) do
			local hand = rawget(hunter_db, hand_name)
			if type(hand) == "table"
				and (colors_equal(hand.background_color, { 0.0, 0.0, 0.0, 1.0 })
					or colors_equal(hand.background_color, ST.APPEARANCE_OLD_BACKGROUND_COLOR))
				and not preset_owns_background_color(hand) then
				hand.background_color = { 0.0, 0.0, 0.0, 0.75 }
				changed = changed + 1
			end
		end
		-- Auto Shot fill: ranged hand only (melee hands keep the class colour).
		local ranged = rawget(hunter_db, "ranged")
		if type(ranged) == "table" and type(ranged.bar_color_default) == "table"
			and not colors_equal(ranged.bar_color_default, { 255, 255, 255, 1.0 })
			and hunter_autoshot_fill_is_old_shipped(ranged.bar_color_default, hunter_class_color) then
			ranged.bar_color_default = { 255, 255, 255, 1.0 }
			changed = changed + 1
		end
	end
	rawset(profile, ST.HUNTER_AUTOSHOT_MIGRATION_FLAG, true)
	return changed
end

-- Colour-fix pass (2026-12-13, operator order): the 2.2.7 white fill landed on
-- the WRONG bar. The ranged SWING bar shipped white {255,255,255,1} while the
-- Auto Shot (cast) bar stayed blue {0.35,0.65,0.95,1}. Correction: the swing
-- fill returns to the hunter class colour and the cast bar takes the white.
-- Exact shipped values only (a player-picked colour is never rewritten); runs
-- after the pass above at the same call site, so a never-migrated profile nets
-- out unchanged on the fill and still gains the white cast bar.
ST.HUNTER_AUTOSHOT_COLORFIX_FLAG = "hunter_autoshot_colorfix_227"

function ST.migrate_hunter_autoshot_colorfix(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.HUNTER_AUTOSHOT_COLORFIX_FLAG) == true then
		return 0
	end
	local changed = 0
	local hunter_db = rawget(profile, "HUNTER")
	if type(hunter_db) == "table" then
		local ranged = rawget(hunter_db, "ranged")
		if type(ranged) == "table" and colors_equal(ranged.bar_color_default, { 255, 255, 255, 1.0 }) then
			local hunter_class_color
			local get_class_color_table = st and st.api and st.api.get_class_color_table
			if type(get_class_color_table) == "function" then
				hunter_class_color = get_class_color_table("HUNTER", 1)
			end
			if type(hunter_class_color) ~= "table" then
				hunter_class_color = ST.HUNTER_AUTOSHOT_OLD_FILL
			end
			ranged.bar_color_default = { hunter_class_color[1], hunter_class_color[2],
				hunter_class_color[3], hunter_class_color[4] }
			changed = changed + 1
		end
		if colors_equal(rawget(hunter_db, "hunter_cast_bar_color"), { 0.35, 0.65, 0.95, 1.0 }) then
			hunter_db.hunter_cast_bar_color = { 1, 1, 1, 1 }
			changed = changed + 1
		end
	end
	rawset(profile, ST.HUNTER_AUTOSHOT_COLORFIX_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time sizing migration (2.2.6, operator order 2026-12-10)
--=========================================================================================
-- The ranged hand ships 15 px on every class with one (hunter was inheriting the
-- shared 20 px melee default; warrior/rogue already shipped 15), the Forever
-- aura icon width ships 25 px (was 27), aura spacing ships 2 px (was the
-- reference 3 - ten 25 px icons then fit the 275 px bar exactly) and the swing
-- spark ships 2 px wide (was 4). ONLY an exact match to those shipped values
-- is rewritten: a size the player picked (any other number) is never touched.
-- Melee (20 shared / hunter thin-stack 14), power bar (14) and the cast bar
-- (15) keep their own sizes by design. The flag latches after a full pass;
-- exact-match makes re-runs harmless.
ST.SIZING_226_MIGRATION_FLAG = "sizing_226"
ST.HUNTER_RANGED_HEIGHT_226_FLAG = "hunter_ranged_height_226"
ST.UTILITY_COLS_226_FLAG = "utility_cols_226"

function ST.migrate_sizing_defaults_226(profile)
	if type(profile) ~= "table" then
		return 0
	end
	local changed = 0
	-- 2.2.8 Forever debuff-bar dedupe chained at the top (see
	-- migrate_forever_debuff_bars_228 below): ST:set_opts already calls THIS pass
	-- last on every login (option_tables.lua), and this lane may not edit that
	-- file, so the dedupe rides this call instead of a new set_opts line. The
	-- chained pass is family-gated (FOREVER only) and flag-gated (one-time), so
	-- classic profiles pay one rawget per login and sizing counts are unchanged
	-- off-Forever.
	if type(ST.migrate_forever_debuff_bars_228) == "function" then
		changed = changed + ST.migrate_forever_debuff_bars_228(profile)
	end
	if type(ST.migrate_forever_cth_ownership_240) == "function" then
		changed = changed + ST.migrate_forever_cth_ownership_240(profile)
	end
	if type(ST.migrate_forever_rf_ownership_233) == "function" then
		changed = changed + ST.migrate_forever_rf_ownership_233(profile)
	end
	if type(ST.migrate_ranged_strip_240) == "function" then
		changed = changed + ST.migrate_ranged_strip_240(profile)
	end
	if type(ST.migrate_ranged_font_size_232) == "function" then
		changed = changed + ST.migrate_ranged_font_size_232(profile)
	end
	if rawget(profile, ST.UTILITY_COLS_226_FLAG) ~= true then
		for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
			local class_db = rawget(profile, token)
			if type(class_db) == "table" and rawget(class_db, "utility_hud_cols") == 3 then
				class_db.utility_hud_cols = 6
				changed = changed + 1
			end
		end
		rawset(profile, ST.UTILITY_COLS_226_FLAG, true)
	end
	if rawget(profile, ST.HUNTER_RANGED_HEIGHT_226_FLAG) ~= true then
		if rawget(profile, ST.SIZING_226_MIGRATION_FLAG) == true then
			local hunter_db = rawget(profile, "HUNTER")
			if type(hunter_db) == "table" then
				local hunter_ranged = rawget(hunter_db, "ranged")
				if type(hunter_ranged) == "table" and hunter_ranged.bar_height == 15 then
					hunter_ranged.bar_height = 20
					changed = changed + 1
				end
			end
		end
		rawset(profile, ST.HUNTER_RANGED_HEIGHT_226_FLAG, true)
	end
	if rawget(profile, ST.SIZING_226_MIGRATION_FLAG) == true then
		return changed
	end
	for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			local ranged = rawget(class_db, "ranged")
			if token ~= "HUNTER" and type(ranged) == "table" and ranged.bar_height == 20 then
				ranged.bar_height = 15
				changed = changed + 1
			end
			for _, hand_name in ipairs({ "mainhand", "offhand", "ranged" }) do
				local hand = rawget(class_db, hand_name)
				if type(hand) == "table" and hand.spark_width == 4 then
					hand.spark_width = 2
					changed = changed + 1
				end
			end
			if rawget(class_db, "aura_icons_size") == 27 then
				class_db.aura_icons_size = 25
				changed = changed + 1
			end
			if rawget(class_db, "aura_icons_spacing") == 3 then
				class_db.aura_icons_spacing = 2
				changed = changed + 1
			end
		end
	end
	rawset(profile, ST.SIZING_226_MIGRATION_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time Forever debuff-bar dedupe (2.2.8, operator order 2026-12-13)
--=========================================================================================
-- Operator order: "class debuff bars should be off and it should be using the
-- auras" - on WoW Forever the native aura rows (aura_icons.lua) own debuff duration
-- display, so the class-internal bars duplicate them. Fresh Forever defaults ship
-- false (config_presets.lua FOREVER_DEDUPED_BARS_OFF); classic families unchanged.
--
-- EXISTING PROFILES: AceDB never overwrites a saved key, so a Forever profile saved
-- under the old shipped default `true` keeps showing the duplicate bar unless it is
-- migrated. This pass flips ONLY an exact saved `true` on the deduped keys to
-- `false` (the same exact-match discipline as every pass above), FOREVER family
-- only (st.family, set by compat.lua before config.lua loads). A deliberate `false`
-- stays false; a nil (never saved) stays nil and reads through the new shipped
-- default; neighbouring true-valued keys are never touched.
--
-- RESIDUAL (accepted, same shape as the appearance pass): a player who deliberately
-- ticked one of these bars ON Forever is byte-identical to an untouched old default
-- - no per-key touched-tracking exists to tell them apart - so their pick flips off
-- once and can be re-ticked in the options (the toggle itself is unchanged).
--
-- PALADIN JotC mini-bar: deliberately NOT in the key list. jotc_bar_enabled has no
-- shipped default anywhere (nil = off; the paint gate is `== true`,
-- classes/paladin.lua), so a saved `true` there is provably a player pick, never an
-- old default - and the bar already ships off by default on every family.
--
-- WIRING: chained at the top of migrate_sizing_defaults_226 (called last by
-- ST:set_opts on every login), because this lane may not edit option_tables.lua.
-- The pass is standalone: lifting the call into set_opts needs only
-- `pcall(self.migrate_forever_debuff_bars_228, profile)` after the sizing call.
-- Class rows are addressed by rawget(profile, token) with literal tokens - never
-- ST.<CLASS> tables (the class-isolation guard) and never a plain read, which on a
-- real AceDB profile would CREATE the absent row (see migrate_appearance_defaults).
ST.FOREVER_DEBUFF_BARS_228_FLAG = "forever_debuff_bars_228"

local FOREVER_DEDUPED_BAR_KEYS = {
	WARRIOR = {
		"show_warrior_deep_wounds_bar",
		"show_warrior_sunder_armor_bar",
		"show_warrior_rend_bar",
		"show_warrior_thunder_clap_bar",
		"show_warrior_demo_shout_bar",
	},
	DRUID = {
		"show_druid_rip_bar",
		"show_druid_rake_bar",
	},
	SHAMAN = {
		"show_shaman_flame_shock_bar",
	},
}

function ST.migrate_forever_debuff_bars_228(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if not st or st.family ~= "FOREVER" then
		return 0
	end
	if rawget(profile, ST.FOREVER_DEBUFF_BARS_228_FLAG) == true then
		return 0
	end
	local changed = 0
	for token, keys in pairs(FOREVER_DEDUPED_BAR_KEYS) do
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			for _, key in ipairs(keys) do
				if rawget(class_db, key) == true then
					class_db[key] = false
					changed = changed + 1
				end
			end
		end
	end
	rawset(profile, ST.FOREVER_DEBUFF_BARS_228_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time Forever Class Tools ownership refresh (2.3.1, operator order 2026-12-17)
--=========================================================================================
-- Long maintains moved INTO the Class Tools row (Battle Shout, Lightning
-- Shield duration) and two faces moved OUT to the aura rows (CTH Sunder,
-- warrior shield-block bar). Fresh Forever defaults ship the new shape in
-- config_presets.lua; existing profiles keep saved keys, so this pass flips
-- ONLY exact matches to the previously shipped Forever defaults:
--   class_tools_hud_show_battle_shout == false    -> key removed (new default
--                                                    true applies; aura row no
--                                                    longer carries the shout)
--   class_tools_hud_show_lightning_shield == false -> key removed (ditto;
--                                                    duration was shown nowhere)
--   class_tools_hud_show_sunder == nil            -> written false (the aura
--                                                    debuff row owns it now; a
--                                                    saved true is a player pick
--                                                    and is never touched)
--   show_warrior_shield_block_bar == true         -> false (aura buff row owns
--                                                    Shield Block on Forever)
-- FOREVER family only. Battle Shout / Lightning Shield flips remove the key
-- rather than writing true: a player who later hand-saves false keeps it,
-- and AceDB's default-fill then matches the shipped default exactly.
-- Same accepted residual as the 228 pass: byte-identical old defaults flip
-- once and can be re-ticked.
ST.FOREVER_CTH_OWNERSHIP_240_FLAG = "forever_cth_ownership_240"

function ST.migrate_forever_cth_ownership_240(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if not st or st.family ~= "FOREVER" then
		return 0
	end
	if rawget(profile, ST.FOREVER_CTH_OWNERSHIP_240_FLAG) == true then
		return 0
	end
	local changed = 0
	local warrior_db = rawget(profile, "WARRIOR")
	if type(warrior_db) == "table" then
		if rawget(warrior_db, "class_tools_hud_show_battle_shout") == false then
			warrior_db.class_tools_hud_show_battle_shout = nil
			changed = changed + 1
		end
		if rawget(warrior_db, "class_tools_hud_show_sunder") == nil then
			warrior_db.class_tools_hud_show_sunder = false
			changed = changed + 1
		end
		if rawget(warrior_db, "show_warrior_shield_block_bar") == true then
			warrior_db.show_warrior_shield_block_bar = false
			changed = changed + 1
		end
	end
	local shaman_db = rawget(profile, "SHAMAN")
	if type(shaman_db) == "table" then
		if rawget(shaman_db, "class_tools_hud_show_lightning_shield") == false then
			shaman_db.class_tools_hud_show_lightning_shield = nil
			changed = changed + 1
		end
	end
	rawset(profile, ST.FOREVER_CTH_OWNERSHIP_240_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time Righteous Fury ownership restore (2.3.3, operator ruling)
--=========================================================================================
-- The removed long-buff aura row was the only default-visible RF duration face
-- on Forever (1800 s > the 181 s short-row cap), and Class Tools ships rf OFF
-- there from the earlier dedupe. RF is class utility, so Class Tools owns it on
-- every family now (config_presets ships true); this pass removes a saved
-- Forever false - the old shipped default - so existing profiles match.
-- A saved true is the same as the new default and is left alone; the key is
-- removed rather than written true so a later hand-saved false survives.
ST.FOREVER_RF_OWNERSHIP_233_FLAG = "forever_rf_ownership_233"

function ST.migrate_forever_rf_ownership_233(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if not st or st.family ~= "FOREVER" then
		return 0
	end
	if rawget(profile, ST.FOREVER_RF_OWNERSHIP_233_FLAG) == true then
		return 0
	end
	local changed = 0
	local paladin_db = rawget(profile, "PALADIN")
	if type(paladin_db) == "table"
		and rawget(paladin_db, "class_tools_hud_show_rf") == false then
		paladin_db.class_tools_hud_show_rf = nil
		changed = changed + 1
	end
	rawset(profile, ST.FOREVER_RF_OWNERSHIP_233_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time warrior/rogue ranged strip (2.3.1, operator order 2026-12-17)
--=========================================================================================
-- The ranged hand ships ON at 5 px for warrior and rogue (thin auto-attack
-- strip; the engine state always existed). Existing profiles carry the old
-- shipped defaults saved (enabled=false, bar_height=15), so this pass flips
-- ONLY that exact pair per class; any hand-set value (enabled=true at any
-- height, or a custom height while off) is a player pick and survives.
-- Runs on every family (the strip is wanted on classic too), chained from
-- migrate_sizing_defaults_226 beside the ownership pass.
ST.RANGED_STRIP_240_FLAG = "ranged_strip_240"

function ST.migrate_ranged_strip_240(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.RANGED_STRIP_240_FLAG) == true then
		return 0
	end
	local changed = 0
	for _, token in ipairs({ "WARRIOR", "ROGUE" }) do
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			local ranged = rawget(class_db, "ranged")
			if type(ranged) == "table"
				and rawget(ranged, "enabled") == false
				and rawget(ranged, "bar_height") == 15 then
				ranged.enabled = true
				ranged.bar_height = 5
				changed = changed + 1
			end
		end
	end
	rawset(profile, ST.RANGED_STRIP_240_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time bars-polish migration (2.2.8, operator order 2026-12-13)
--=========================================================================================
-- Operator order: "can we set the default spark width to 4px, power bar height
-- should be 15px". The shipped defaults moved in config_presets.lua
-- (ST.bar_defaults.spark_width 2 -> 4; ST.class_defaults.power_bar_height
-- 14 -> 15); AceDB only fills ABSENT keys, so a saved profile keeps its saved
-- 2 / 14 forever unless migrated. This pass rewrites ONLY an exact match to
-- the old shipped default:
--   spark_width == 2  -> 4   (per hand: profile[CLASS][hand], every class row)
--   power_bar_height == 14 -> 15 (class level: profile[CLASS], every class row)
-- Any other number is a player pick (3, 5, 16.5...) and is never touched.
--
-- STORED SHAPE (traced, not assumed): spark_width is a bar_defaults leaf,
-- inherited by every class through ['**'] = ST.bar_defaults and stored per
-- hand (option widgets and bars.lua read profile[CLASS][hand].spark_width);
-- power_bar_height is a class_defaults leaf stored on the class table itself
-- (ST:get_class_table().power_bar_height, option_tables.lua). There are no
-- per-class spark_width / power_bar_height overrides in config_presets.lua.
--
-- INTERACTION WITH THE 2.2.6 SIZING PASS: migrate_sizing_defaults_226 flipped
-- the then-shipped spark 4 -> 2, so a profile that already ran it carries
-- spark_width == 2 here and takes the new default; a profile that never ran
-- it and still carries the pre-2.2.6 shipped 4 already equals the new
-- default and is untouched (4 ~= 2). set_opts calls this pass AFTER the
-- sizing pass, so a never-migrated profile nets 4 -> 2 -> 4 in one login.
--
-- RESIDUAL (accepted, same shape as every pass above): a player who
-- deliberately picked spark 2 px or power height 14 px is byte-identical to
-- an untouched old default - no per-key touched-tracking exists - so their
-- pick takes the new default once and can be re-picked in the options.
--
-- WIRING: the established seam for config.lua passes is ST:set_opts
-- (option_tables.lua), which pcalls each migration beside the others before
-- any widget reads a value; this pass is added there (after the sizing
-- call), not chained into another pass. Class rows and leaves are read with
-- rawget (the AceDB '**' trap: a plain read of an absent row/key CREATES
-- it); the flag is the plain boolean true this function writes, latched
-- after a full pass, so a second run changes nothing.
ST.BARS_POLISH_228_FLAG = "bars_polish_228"

--=========================================================================================
-- One-time druid combo-points deliberate-off preservation (2.2.8 polish, M2)
--=========================================================================================
-- The 2.2.7 druid pips toggle (show_druid_pips == false = deliberately off) was
-- superseded by combo_points_enabled (shipped true, config_presets.lua). AceDB
-- copyDefaults fills that shipped true into every existing profile at login, so
-- the consumer resolver's legacy branch (classes/druid.lua) can never fire
-- in-client and a deliberate off would flip ON at upgrade. This pass runs BEFORE
-- the resolver ever reads (chained at the top of migrate_bars_polish_228, which
-- ST:set_opts pcalls on every login): a legacy exact false in the DRUID row only
-- writes combo_points_enabled = false once. Order-safe against the AceDB fill
-- (an explicit false is never overwritten by filling an absent key, and after
-- the fill this overwrites the filled true). Legacy true/absent is untouched
-- and reads the shipped default. The flag latches after one pass, so a player
-- who toggles combo points back ON afterwards is never flipped again; a player
-- who toggled ON before this first pass while legacy false still sat in the
-- profile flips off once (accepted one-time residual, re-toggleable).
ST.DRUID_COMBO_228_FLAG = "druid_combo_points_228"

function ST.migrate_druid_combo_228(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.DRUID_COMBO_228_FLAG) == true then
		return 0
	end
	local changed = 0
	local druid_db = rawget(profile, "DRUID")
	if type(druid_db) == "table" and rawget(druid_db, "show_druid_pips") == false then
		druid_db.combo_points_enabled = false
		changed = changed + 1
	end
	rawset(profile, ST.DRUID_COMBO_228_FLAG, true)
	return changed
end

function ST.migrate_bars_polish_228(profile)
	if type(profile) ~= "table" then
		return 0
	end
	local changed = 0
	-- Druid deliberate-off pass first, under its OWN flag: a profile that already
	-- latched bars_polish_228 during 2.2.8 development must still get its one
	-- druid pass, and this pass must never re-run after latching.
	if type(ST.migrate_druid_combo_228) == "function" then
		changed = changed + ST.migrate_druid_combo_228(profile)
	end
	if rawget(profile, ST.BARS_POLISH_228_FLAG) == true then
		return changed
	end
	for _, token in ipairs(APPEARANCE_CLASS_TOKENS) do
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			if rawget(class_db, "power_bar_height") == 14 then
				class_db.power_bar_height = 15
				changed = changed + 1
			end
			for _, hand_name in ipairs({ "mainhand", "offhand", "ranged" }) do
				local hand = rawget(class_db, hand_name)
				if type(hand) == "table" and rawget(hand, "spark_width") == 2 then
					hand.spark_width = 4
					changed = changed + 1
				end
			end
		end
	end
	rawset(profile, ST.BARS_POLISH_228_FLAG, true)
	return changed
end

--=========================================================================================
-- One-time ranged font_size -> text_size rename (2.3.2 review fix)
--=========================================================================================
-- The warrior/rogue ranged presets mistakenly shipped `font_size = 10`, a key
-- nothing reads (bars.lua reads `text_size`). AceDB never overwrites a saved
-- key, so existing profiles keep font_size=10 and read the class default (14)
-- for text_size. This pass carries the intended 10px over: if a class's OWN
-- ranged hand row (rawget) still holds font_size == 10 and has no text_size
-- saved row yet, write text_size = 10 there. A saved text_size (any value a
-- player picked in the options) is never overwritten; a hand-set font_size
-- other than the exact shipped 10 is left alone. Runs on every family,
-- flag-gated once.
ST.RANGED_FONT_SIZE_232_FLAG = "ranged_font_size_232"

function ST.migrate_ranged_font_size_232(profile)
	if type(profile) ~= "table" then
		return 0
	end
	if rawget(profile, ST.RANGED_FONT_SIZE_232_FLAG) == true then
		return 0
	end
	local changed = 0
	for _, token in ipairs({ "WARRIOR", "ROGUE" }) do
		local class_db = rawget(profile, token)
		if type(class_db) == "table" then
			local ranged = rawget(class_db, "ranged")
			if type(ranged) == "table"
				and rawget(ranged, "font_size") == 10
				and rawget(ranged, "text_size") == nil then
				ranged.text_size = 10
				changed = changed + 1
			end
		end
	end
	rawset(profile, ST.RANGED_FONT_SIZE_232_FLAG, true)
	return changed
end

--=========================================================================================
-- End, if debug verify module was read.
--=========================================================================================
if st.debug then st.utils.print_msg('-- Parsed config.lua module correctly') end
