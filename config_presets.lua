------------------------------------------------------------------------------------
-- Module to contain config default settings for the addon, per class and global
------------------------------------------------------------------------------------
local addon_name, st = ...
-- No LSM fetch here: this file only declares default values (plain media-key
-- strings); this file's only LSM handle lives in option_table_presets.lua
-- (values = LSM:HashTable), which resolves them when the widgets are built.
---@class ST: AceAddon-3.0
---@field class_defaults table
---@field bar_defaults table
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
local ST = LibStub("AceAddon-3.0"):GetAddon(addon_name)

-- WoW Forever debuff-bar dedupe (2.2.8, operator order 2026-12-13): on FOREVER the
-- native aura rows (aura_icons.lua) own debuff durations, so the class-internal
-- debuff-bar defaults below ship OFF there; every other family keeps its shipped ON
-- default. Evaluated at load - compat.lua runs before this file in the TOC and sets
-- st.family. A nil family (offline sandboxes that load this file without compat)
-- reads as NOT Forever, preserving the classic defaults exactly. Existing Forever
-- profiles are handled by ST.migrate_forever_debuff_bars_228 (config.lua); the
-- paladin JotC mini-bar has no shipped default (nil = off, gate `== true`), so it
-- needs neither branch here nor a migration flip.
local FOREVER_DEDUPED_BARS_OFF = st ~= nil and st.family == "FOREVER"

-- Default progress-fill colour per class (using the raid class color API)
local function get_default_class_color(class_filename, alpha)
    if st and st.api and type(st.api.get_class_color_table) == "function" then
        return st.api.get_class_color_table(class_filename, alpha)
    end
    -- Fallback for test sandboxes where compat.lua was not loaded
    local c = {
        WARRIOR     = { 199, 156, 110, alpha or 0.9 },
        PALADIN     = { 245, 140, 186, alpha or 0.9 },
        HUNTER      = { 171, 212, 115, alpha or 0.9 },
        ROGUE       = { 255, 245, 105, alpha or 0.9 },
        PRIEST      = { 255, 255, 255, alpha or 0.9 },
        DEATHKNIGHT = { 196, 31, 59, alpha or 0.9 },
        SHAMAN      = { 0, 112, 222, alpha or 0.9 },
        MAGE        = { 105, 204, 240, alpha or 0.9 },
        WARLOCK     = { 148, 130, 201, alpha or 0.9 },
        DRUID       = { 255, 125, 10, alpha or 0.9 },
    }
    return c[class_filename] or { 93, 58, 207, alpha or 0.9 }
end

-- This table is used for any per-class settings that should apply globally.
ST.class_defaults = {
    class_enabled = true,
    timers_locked = true,
    enable_spec1 = true,
    enable_spec2 = false,

    -- Cooldown HUD (hud.lua): shared defaults for every class. The per-slot toggles
    -- (hud_show_<key>) and any class-specific descriptors live in the class's own
    -- defaults - ST.PALADIN.defaults below for the paladin slot set. On by default
    -- (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: hud.lua should_show hides on == false and
    -- apply_settings enables on ~= false, so nil reads as on, matching true.
    hud_enabled = true,
    hud_visibility_key = "always",
    hud_locked = true,
    hud_x = 0,
    hud_y = -236,
    hud_scale = 1,
    hud_icon_size = 36,
    hud_match_bar_width = false,
    hud_spacing = 2,
    hud_orientation = "horizontal",
    hud_show_text = true,
    hud_font = "Expressway",
    hud_text_size = 16,
    hud_text_outline = "outline",
    -- Text/border colours follow the addon's 0-255 storage convention (so the standard
    -- color_getter/color_setter option widgets apply); hud.lua converts through
    -- convert_color. Defaults are the archive's (hud.lua:567-570) converted up.
    hud_text_color = {250, 255, 0, 1},
    hud_text_warn_color = {255, 102, 107, 1},
    hud_border_size = 2,
    hud_border_color = {0, 0, 0, 1},
    hud_glow_enabled = true,
    hud_desaturate = true,
    hud_mana_tint = true,
    hud_range_tint = true,
    hud_zoom = true,

    -- Proc-alert group (alert_group.lua, 2026-12-13): the center-screen home for
    -- transient proc windows + persistent reminders, shared by every class. The
    -- master toggle ships ON, nil-safe (alert_group hides only on === false).
    -- The entry sound ships OFF (twist precedent, config_presets below: all off
    -- by default); only an explicit true plays it (rawget-gated in the module,
    -- so nil reads off even before this preset fills the key). proc_alerts_x/y
    -- are UIParent-unit centre offsets for the group's CENTER anchor (the
    -- shipped above-character offset; design-mode drag rewrites them).
    proc_alerts_enabled = true,
    proc_alert_sound_enabled = false,
    proc_alerts_x = 0,
    proc_alerts_y = 200,

    -- Rotation label (rotationtext.lua): shared defaults for every class - the module
    -- stays inert for classes that do not provide get_rotation_key, so the keys are
    -- harmless there. Off by default; the paladin's options section edits them.
    -- rotation_label_x/y are the offsets of the label's anchor point (its left, centre
    -- or right edge, per rotation_label_align) from the screen centre, in screen pixels.
    rotation_label_enabled = false,
    rotation_label_visibility_key = "always",
    rotation_label_format = "key",
    rotation_label_align = "center",
    rotation_label_x = 0,
    rotation_label_y = -150,
    rotation_label_scale = 1,
    rotation_label_locked = true,
    rotation_label_font = "Expressway",
    rotation_label_size = 16,
    rotation_label_outline = "outline",
    -- 0-255 RGB + 0-1 alpha (the addon's storage convention, so the standard
    -- color_getter/color_setter widgets apply); the archive's {1.0, 0.82, 0.0, 1.0}
    -- converted up.
    rotation_label_color = {255, 209, 0, 1},

    -- Design mode (designmode.lua): the persisted grid / snap settings, shared for every
    -- class. The enabled state is a session state and is deliberately NOT stored. The
    -- grid step treats anything below 8 px as off (design.MIN_GRID - the archive rule);
    -- snap_threshold is the alignment magnet in pixels (the archive's CENTER_MAGNET).
    design_grid_enabled = true,
    design_grid = 24,
    design_snap = true,
    design_snap_threshold = 8,

    -- Ranged distance bar (weave_range.lua): shared default for every class, OFF -
    -- opt-in. The HUNTER block below overrides it to true (operator order 2026-10-25:
    -- the ranged distance bar ships default-visible for hunters, who live at range);
    -- every other class keeps opting in through the top-level options toggle. Nil-safe:
    -- an explicit false always reads off, and a nil (a profile saved before the key had
    -- a per-class default) reads as THIS class's default through
    -- ST.weave_range_default_enabled below, which the options getter shares.
    weave_range_enabled = false,

    -- Power bar (power_bar.lua): the primary resource bar under the bottom-most visible
    -- melee bar. ON by default - the operator request of 2026-10-27 ("can we implement a
    -- power bar, for mana for hunter ... warrior have rage bar, rogue energy") is the
    -- explicit gate for this default-visible change. Nil-safe: only an explicit false
    -- hides it, and the profile/class master switches still gate it.
    power_bar_enabled = true,
    power_bar_height = 15, -- 2.2.8 operator order 2026-12-13 (was 14); existing profiles migrated by ST.migrate_bars_polish_228 (config.lua)
    power_bar_text_enabled = true,
    -- Spell-cost segment (power_bar.lua pb.costseg_enabled_for, gate == true
    -- on the per-class table): ships ON because the segment only ever paints
    -- during an actual cast (or queued-ability preview) and paints nothing
    -- otherwise, so default-on can never clutter an idle bar. A dashboard
    -- false hides it; nil (pre-key profiles) reads false until AceDB fills
    -- this shipped default.
    power_bar_costseg_enabled = true,

    -- Stance icon (stance_icon.lua): ONE left-side icon showing the active aspect /
    -- stance / seal / shield / form / stealth, visible in AND out of combat. ON by
    -- default - the operator request of 2026-11-18 is the explicit gate for this
    -- default-visible change. Nil-safe: only an explicit false hides it, and the
    -- profile/class master switches still gate it. No per-class override: the hunter
    -- never uses this icon (its own aspect icon is the hunter renderer), and the module
    -- answers "no state" for every class without a stance.
    stance_icon_enabled = true,

    -- Aura icon row (aura_icons.lua): WoW FOREVER ONLY. The module's gate answers false
    -- on every other family before a frame exists, so these values are unreachable
    -- there and no classic-client default or behaviour changes. Nil-safe: the module
    -- hides on == false and treats nil as the shipped default, so a profile written
    -- before the keys existed reads exactly like a fresh one. The module's own DEFAULTS
    -- table carries the same values as the runtime fallback; tests/aura_icons_state.lua
    -- pins the two sources against each other so they cannot drift.
    aura_icons_enabled = true, -- operator order 2026-11-08: the Forever row ships ON
    aura_icons_show_debuffs = true, -- own-caster target debuffs ("HARMFUL|PLAYER")
    aura_icons_size = 25, -- icon WIDTH, px (operator order 2026-12-10: 25 px; height stays 20)
    aura_icons_height = 20, -- icon HEIGHT, px (operator order 2026-11-12: 20h x 27w)
    aura_icons_spacing = 2, -- px between icons (2026-12-10: 25 px icons + 2 px = ten fit the 275 px bar exactly; was the reference 3)
    aura_icons_grow = "right", -- "right" | "left": the row's internal growth direction
    aura_icons_pandemic_glow = true, -- class-colour border inside the pandemic carry-over window (register_pandemic_glow); read at icon creation

    -- Melee pair height (bars.lua: ST:melee_pair_height, hand_bar_size). Operator order
    -- 2026-10-28: "off hand should always be same width as main hand. maybe have it so u
    -- can adjust the height for both". ONE class-level key that sizes the mainhand AND
    -- the offhand together; the offhand width invariant (the mainhand's) is untouched.
    -- SHIPPED VALUE: nil, so there is deliberately NO entry in this table (AceDB stores no
    -- default for it and a profile saved before the key existed reads the shipped
    -- behaviour). Nil-safe by construction: nil, false and any non-positive value all mean
    -- "off" and each melee hand keeps its own saved bar_height (the offhand still follows
    -- the mainhand); a positive number is the height both melee bars render at. The ranged
    -- hand is never part of the pair. Options -> Positioning -> "Melee pair height (both
    -- hands)" sets it, and the widget's "Use each hand's own height" button (or an explicit
    -- false) clears it back to this shipped behaviour - nothing rewrites a saved key.
    -- Read by bars.lua only; no other module caches the value.
    -- melee_bar_height = <number>,

    -- Class activation (main.lua: ST:activate_class). Operator order 2026-10-21: only
    -- the SELECTED class's module executes. "Auto" is the default: it activates the
    -- class being played, so a rogue session is unchanged. An explicit class token
    -- (DRUID/HUNTER/PALADIN/ROGUE/SHAMAN/WARRIOR) activates that class's module
    -- instead. Read at init, so a change applies at the next login/reload. Nil-safe:
    -- a stored false hides the options widget, and nil reads as "Auto".
    class_activation = "Auto",

    -- Practice progression visibility (practice_ui.lua): the panel's level badge and
    -- the session XP bar, plus the level-up and achievement chat notices, all ride
    -- THIS ONE db key on the class table (practice_panel_badge). The read is
    -- nil-safe (practice_ui.lua: ui.badge_is_enabled compares == true), so nil and
    -- false both hide the badge and silence the notices.
    --
    -- ON by default. GATE: the operator order of 2026-10-19 ("start at lvl 1, gain
    -- xp each practice, level up") is the explicit gate for this default-visible
    -- change - the request IS the gate, so a fresh profile shows the level badge,
    -- the session XP bar and the notices. The default only reaches a FRESH profile:
    -- a profile that saved false keeps false (the saved value wins over the
    -- default), and an old profile with no key at all still hides the surface
    -- (nil reads as off).
    practice_panel_badge = true,

    -- Right-Side Utility Cooldown HUD (utility_hud.lua): defaults mirrored in UH.DEFAULTS.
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

    -- Left-Side Class Tools / Trap / Totem HUD (class_tools_hud.lua): mirrored in CTH.DEFAULTS.
    class_tools_hud_enabled = true,
    class_tools_hud_locked = true,
    class_tools_hud_visibility_key = "always",
    class_tools_hud_x = -205,
    class_tools_hud_y = -96,
    class_tools_hud_scale = 1,
    class_tools_hud_icon_size = 28,
    class_tools_hud_spacing = 3,
    class_tools_hud_orientation = "horizontal",
    class_tools_hud_cols = 4,
    class_tools_hud_show_text = true,
    class_tools_hud_font = "Expressway",
    class_tools_hud_text_size = 13,
    class_tools_hud_text_outline = "outline",
    class_tools_hud_border_size = 1,
}

-- This table is used by AceDB's smart defaults feature
-- so we only have to override behaviour in class-specific tables.
ST.bar_defaults = {

    -- Visibility behaviour
    enabled = true,
    show_behaviour = "conditional",  -- can be conditional or always
    show_condition = "either",
    require_in_range = false,

    -- Out of range behaviour
    dim_oor = true,
    dim_alpha = 0.6,

    -- Bar dimensions
    bar_height = 20,
    bar_width = 275,

    -- Bar positions (handled by LibWindow-1.1)
    x = 0,
    y = -120,
    point = "CENTER",
    scale = 1,

    -- Timer bar appearance
    -- The swing bar and the GCD underlay are the addon's PROGRESS bars, so they take
    -- the operator's texture as their default (operator order, 2026-10-20 - that order
    -- IS the gate for the default-visible change). "Wglass" is registered as a
    -- statusbar medium in main.lua, so it is selectable in the texture dropdown.
    bar_texture_key = "Wglass",
    bar_color_default = {93, 58, 207, 0.9},

    -- Background and border appearance
    -- The BACKDROP fill behind the progress bar (bars.lua:499-526 applies it through
    -- ApplyBackdrop + SetBackdropColor; the coloured progress fill is bar_color_default,
    -- a separate key). Opaque by default: operator order 2026-10-25 - "make the
    -- background alpha high so it's not fully see through". RGB stays black; only the
    -- alpha moved (0.85 -> 1.0). The border and the HUD background are untouched.
    -- STORAGE: this key ships as 0-1 floats (unlike border_color's 0-255), while the
    -- colour setter (option_tables.lua:1364-1368) rewrites ANY touched colour as
    -- 0-255 RGB + 0-1 alpha. Black is 0 in both conventions, so a saved black carries
    -- no convention signal - the one-time migration in config.lua
    -- (ST.migrate_appearance_defaults) is written against that fact.
    background_color = {0.0, 0.0, 0.0, 1.0},
    background_texture_key = "Solid",

    border_color = {40, 40, 40, 0.95},
    border_texture_key = "Square Full White",
    border_width = 2,

    -- Bar Texts
    text_size = 14,
    text_color = {255, 255, 255, 1.0},
    text_font = "Expressway",
    text_outline_key = "outline",

    left_text_key  = "attack_speed",
    left_text_enabled = true,
    left_text_hide_inactive = false,
    left_text_x_percent_offset = 0,
    left_text_y_percent_offset = 0,

    center_text_key = "range_finder",
    center_text_enabled = false,
    center_text_hide_inactive = false,
    center_text_x_percent_offset = 0,
    center_text_y_percent_offset = 0,

    right_text_key = "swing_timer",
    right_text_enabled = true,
    right_text_hide_inactive = true,
    right_text_x_percent_offset = 0,
    right_text_y_percent_offset = 0,

    -- GCD underlay
    show_gcd_underlay = true,
    bar_color_gcd = {140, 140, 140, 0.85},
    -- The GCD underlay is a progress bar (it fills with the GCD), so it shares the
    -- swing bar's default texture - the operator's, per the order above.
    gcd_texture_key = "Wglass",

    -- GCD markers
    gcd1a_marker_enabled = true,
    gcd1a_marker_anchor = "endofswing",
    gcd1a_marker_hide_inactive = true,
    gcd1a_marker_mode = "phys",
    gcd1a_marker_color = {230, 230, 230, 1.0},
    gcd1a_marker_width = 2,
    gcd1a_marker_fractional_height = 0.25,
    gcd1a_swing_anchor_wrap = true,

    gcd1b_marker_enabled = true,
    gcd1b_marker_anchor = "endofswing",
    gcd1b_marker_hide_inactive = true,
    gcd1b_marker_mode = "phys",
    gcd1b_marker_color = {230, 230, 230, 1.0},
    gcd1b_marker_width = 2,
    gcd1b_marker_fractional_height = 0.25,
    gcd1b_swing_anchor_wrap = true,

    -- Deadzone settings
    enable_deadzone = false,
    -- The deadzone is a MARKER (a shaded latency region), not a progress bar, so it
    -- deliberately keeps the plain "Solid" fill and does not follow the progress
    -- bars' texture default.
    deadzone_texture_key = "Solid",
    deadzone_bar_color = {141, 59, 81, 0.82},
    deadzone_hide_inactive = true,

    -- Leading edge spark & completion flash (visual brainstorm items 1 & 2).
    -- Operator order 2026-12-10: a crisp white slice (WHITE8X8 texture in
    -- bars.lua) at the same spark height (2.2x bar height) - reads cleaner than
    -- the wide casting-bar glow spark. Width raised 2 -> 4 px in 2.2.8
    -- (operator order 2026-12-13); existing profiles migrated by
    -- ST.migrate_bars_polish_228 (config.lua).
    show_spark = true,
    spark_width = 4,
    spark_color = {255, 255, 255, 1.0},

    enable_flash = true,
    flash_duration = 0.15,
    flash_color = {255, 255, 255, 0.6},
    theme_preset = nil,

}

-- Ready-made visual theme presets (visual brainstorm item 3)
ST.THEME_PRESETS = {
    midnight = {
        name = "Midnight Velvet",
        desc = "Deep navy/velvet dark background, crisp slate borders, bright white leading edge spark.",
        bar_texture_key = "Wglass",
        background_color = {15, 18, 25, 0.90},
        border_color = {45, 55, 72, 1.0},
        border_width = 2,
        show_spark = true,
        spark_color = {255, 255, 255, 1.0},
        enable_flash = true,
        flash_color = {200, 220, 255, 0.6},
    },
    glass = {
        name = "Clean Glassmorphic",
        desc = "Modern frosted translucent look with clean light borders and responsive pulse.",
        bar_texture_key = "Wglass",
        background_color = {20, 25, 35, 0.65},
        border_color = {160, 175, 200, 0.8},
        border_width = 1,
        show_spark = true,
        spark_color = {230, 245, 255, 0.95},
        enable_flash = true,
        flash_color = {255, 255, 255, 0.5},
    },
    elvui = {
        name = "Minimalist / Flat",
        desc = "Flat statusbar with sharp 1px black outline and razor-sharp feedback.",
        bar_texture_key = "Flat",
        background_color = {10, 10, 10, 0.95},
        border_color = {0, 0, 0, 1.0},
        border_width = 1,
        show_spark = true,
        spark_color = {255, 255, 255, 1.0},
        enable_flash = true,
        flash_color = {255, 255, 255, 0.7},
    },
    classic = {
        name = "Classic Retro",
        desc = "Traditional Blizzard styling with classic solid textures and gray borders.",
        bar_texture_key = "Blizzard",
        background_color = {0, 0, 0, 0.85},
        border_color = {128, 128, 128, 1.0},
        border_width = 2,
        show_spark = false,
        enable_flash = false,
    },
}

------------------------------------------------------------------------------------
-- DEATHKNIGHT
------------------------------------------------------------------------------------
ST.DEATHKNIGHT.defaults = {
    -- Bar options
    ['**'] = ST.bar_defaults,
	mainhand = {
        enable_deadzone = true,
        bar_color_default = get_default_class_color("DEATHKNIGHT", 1),
        gcd1a_marker_mode = "phys",
        gcd1b_marker_mode = "spell",
    },
	offhand = {
        enabled = false,
        y = -142,
		bar_color_default = get_default_class_color("DEATHKNIGHT", 1),
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
}

------------------------------------------------------------------------------------
-- DRUID
------------------------------------------------------------------------------------
ST.DRUID.defaults = {
    -- Generic cast bar (cast_bar.lua): shipped ON for druid (balance
    -- Wrath/Starfire/Hurricane are the rotation; the same widget incidentally
    -- covers heal casts). Consumer rule is nil-safe
    -- `cast_bar_enabled ~= false`. Colour is 0-1 floats; position is the
    -- UIParent-centre offset (0/+100, below the proc-alert group).
    cast_bar_enabled = true,
    cast_bar_height = 15,
    cast_bar_color = {1, 1, 1, 1},
    cast_bar_x = 0,
    cast_bar_y = 100,

    -- Class-level options
    enable_maul_color = true,
    maul_color = {112, 19, 189, 1.0},
    insufficient_rage_color = {140, 140, 140, 1.0},

    -- Druid trackers (reference SuperSwingTimer_ClassMods.lua druid block 4514-5524):
    -- the cat-form energy tick bar, the mainhand form label and the Mangle/Rip/Rake
    -- target debuff bars. All default on - except Rip/Rake on WoW FOREVER, where the
    -- aura row owns the duration (FOREVER_DEDUPED_BARS_OFF above). Colours are 0-255 RGB + 0-1 alpha like the
    -- other class colours (converted through the same convert_color path); the tree
    -- defaults mirror the reference's fills (ClassMods.lua:4814, 4946, 5091 and the
    -- druidEnergyTick colour, Constants.lua:982).
    show_druid_energy_tick = true,
    druid_energy_tick_color = {255, 209, 46, 1.0},
    -- Combo points (v2.2.8, operator order: ON by default; this explicitly
    -- overrides the standing nil=off rule for this enable key). Cat form only
    -- (ST.DRUID.update_combo_points). Style ships "segments": on origin/forever
    -- UnitPower(4) is SecretWhenUnitPowerRestricted (UnitDocumentation.lua:
    -- 2732-2734), so the raw-fed segments paint in restricted combat where pips
    -- arithmetic cannot (bench/buildout228_combo_points_2026-12-13.md Step 1).
    -- Legacy show_druid_pips is deliberately NOT shipped: the consumer tri-state
    -- (new key wins, else legacy true/false, else this default) needs its absence
    -- to mean "never chose". AceDB copyDefaults fills combo_points_enabled=true
    -- into existing profiles on upgrade, so the one-time druid_combo_points_228
    -- migration (config.lua, chained into migrate_bars_polish_228) rewrites a
    -- legacy deliberate-off (show_druid_pips == false) to
    -- combo_points_enabled=false before the resolver reads; toggling off writes
    -- combo_points_enabled=false, which wins thereafter.
    combo_points_enabled = true,
    combo_points_style = "segments",
    show_druid_mangle_bar = true,
    druid_mangle_bar_color = {230, 153, 26, 0.90},
    show_druid_rip_bar = not FOREVER_DEDUPED_BARS_OFF,
    druid_rip_bar_color = {51, 191, 51, 0.90},
    show_druid_rake_bar = not FOREVER_DEDUPED_BARS_OFF,
    druid_rake_bar_color = {217, 102, 26, 0.90},
    -- Omen of Clarity halo (classes/druid.lua update_druid_omen_glow): the
    -- attention-shaped Clearcasting face ships ON from 2.2.8 (audit228_procs
    -- section 6 - the producer and dashboard toggle already existed; only the
    -- shipped default was missing, so the halo was dark on fresh profiles).
    -- The gate reads == true, so an explicit false still hides it.
    show_druid_omen_glow = true,

    -- Next Action Guide (the shared nextaction_ui frame driven by ST.DRUID.guide in
    -- classes/druid.lua; the decision model is the pure druid_guide.lua). Default ON
    -- (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: nextaction_ui.should_show hides on == false,
    -- so nil reads as on, matching true. Key names match the paladin's/warrior's so the shared frame reads
    -- them unchanged; guide_rip_refresh/guide_rake_refresh are the druid-only debuff
    -- refresh thresholds (seconds). Sim standing
    -- (bench/druid_rotation_audit_2026-10-19.md): TBC ripNow/rakeNow,
    -- Wrath ripNow/rakeNow, Forever F3/F4 and SoD canRip are all expiry-only
    -- (recast-when-missing, window 0) — the TBC/SoD/WRATH/FOREVER chains in
    -- druid_guide.lua already refresh on expiry and never read these windows.
    -- The shipped 4s windows only run on the legacy fallback chain (unknown
    -- families such as Cata/Mists, which have no sim among the in-scope repos),
    -- so they are kept as the legacy fallback, not a sim value.
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,
    guide_rip_refresh = 4,
    guide_rake_refresh = 4,
    -- TBC Rip combo-point floor (T1 override: nil falls back to the frozen
    -- RIP_MIN_CP_TBC = 4 at druid_guide.lua:515-520). Ships 4 = archived.
    guide_rip_min_cp = 4,

    -- Practice knobs (paladin parity, owner order 2026-10-19): the shared session
    -- (practice_ui.lua) reads these unprefixed keys from the class table
    -- (practice_weapon_speed at fight start, practice_result_* for the grade
    -- popup, practice_panel_x/y for the shared panel), so the druid panel edits
    -- them directly. Nil-safe: the session falls back to these same values when
    -- nil (0 speed = equipped, 0.8 s / 28 / green-red / 0,0), so shipping them
    -- changes no fresh-profile behaviour.
    practice_result_duration = 0.8,
    practice_result_text_size = 28,
    practice_result_color_hit = {0, 1, 0, 1},
    practice_result_color_miss = {1, 0.2, 0.2, 1},
    practice_weapon_speed = 0,
    practice_panel_x = 0,
    practice_panel_y = 0,

    -- Cooldown HUD: the druid slot toggles (the shared hud_* keys live in
    -- ST.class_defaults; the descriptors they gate are ST.DRUID.HUD_SLOTS in
    -- classes/druid.lua). Slot toggles ship on: the HUD master hud_enabled
    -- ships on in the shared defaults (owner order 2026-10-19 on-by-default
    -- package), so a fresh profile shows bars+HUD+guide together.
    hud_show_maul = true,
    hud_show_mangle = true,
    hud_show_rip = true,
    hud_show_rake = true,
    hud_show_bite = true,
    hud_show_shred = true,
    -- D-1 Claw mirror (bench/hud_parity_2026-10-19.md D-1): provider
    -- classes/druid.lua:2217-2222 reads == true (nil = off). Ship false = hidden
    -- (no default-visible change).
    hud_show_claw = false,
    -- D2: Tiger's Fury / Berserk join the row. Hide-on-false shape like every other
    -- slot toggle (nil behaves identically); shipping true only makes the options
    -- checkbox match the effective default.
    hud_show_tf = true,
    hud_show_berserk = true,
    hud_show_lacerate = true,
    hud_show_swipe = true,
    hud_show_faerie_fire = true,
    hud_show_demo_roar = true,
    hud_show_frenzied_regen = true,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    -- Forever Main HUD defaults = the Forever core template's slot values
    -- (v2.2.8): a profile that never picks a template shows the core set, not
    -- the full union nil used to imply (hud.lua hides only on == false).
    -- AceDB fills only ABSENT keys, so a saved deliberate pick (a template
    -- pick writes every key, a manual toggle writes its own) is never
    -- overridden; the classic hud_show_* keys above are untouched.
    hud_forever_show_maul = true,
    hud_forever_show_swipe = true,
    hud_forever_show_claw = true,
    hud_forever_show_shred = true,
    hud_forever_show_rip = true,
    hud_forever_show_bite = true,
    hud_forever_show_lacerate = true,
    hud_forever_show_primal_bite = true,
    hud_forever_show_rake = true,
    hud_forever_show_ravage = true,
    hud_forever_show_shifting_power = true,
    hud_forever_show_moonfire = true,
    hud_forever_show_insect_swarm = true,
    hud_forever_show_starfire = true,
    hud_forever_show_wrath = true,
    hud_forever_show_hurricane = true,
    -- Rotation-only Main HUD (operator rule 2026-12-15): class cooldowns,
    -- defensive cooldowns, totems/shields and long buffs are NOT Main HUD slots
    -- (forever_guide.MAIN_HUD_EXCLUDE). They live on the Utility HUD, Class
    -- Tools HUD, stance icon or aura rows.
    hud_forever_show_demo_roar = false,
    hud_forever_show_faerie_fire = false,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Forever aura-row dedupe (2026-12-15): the native debuff/buff rows own
    -- these durations, so the duplicate Class Tools faces ship off on Forever
    -- (Classic has no aura rows and keeps them on). Still toggleable per-slot.
    class_tools_hud_show_faerie_fire = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_demo_roar = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_tigers_fury = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_omen_of_clarity = not FOREVER_DEDUPED_BARS_OFF,
    druid_spec = "auto",
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.DRUID.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Form-dependent visibility defaults
    form_vis_normal = true,
    form_vis_bear = true,
    form_vis_cat = true,
    form_vis_moonkin = true,
    form_vis_tree = true,
    form_vis_travel = true,
    form_vis_flight = true,

    use_form_colors = true,
    form_color_bear = {159, 4, 44, 1.0},
    form_color_cat = {189, 126, 9, 1.0},
    form_color_moonkin = {4, 148, 214, 1.0},
    form_color_tree = {4, 204, 124, 1.0},
    form_color_travel = {18, 85, 201, 1.0},
    form_color_flight = {18, 85, 201, 1.0},

    -- Bar options
    ['**'] = ST.bar_defaults,
    mainhand = {
        enable_deadzone = true,
        bar_color_default = get_default_class_color("DRUID", 1),
        gcd1a_marker_mode = "form",
        gcd1b_marker_mode = "form",
    },
    offhand = {
        enabled = false,
    },
    ranged = {
        enabled = false,
    },
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§4/7-8: D-T1 Bleed Core, D-T2 Full Feral + Pops, D-T3 Bear Guard). Curated
-- visible-slot subsets + geometry over the existing hud_* db keys only (the HUD
-- renders in HUD_SLOTS declaration order; templates never reorder). Applied by
-- the hud_template options select on explicit user pick only; nil (Custom)
-- leaves every key untouched. D-T3 bear fit is UNCONFIRMED in-client (design
-- §4: no bear-tank source in corpus). Gallery shortlist 3/4
-- (bench/weakaura_templates_2026-10-19.md): Core rows are the Luxthos Era-line
-- visual-check target, Minimal cites the minimalist-bars precedent (in-client only).
-- Claw (bench/druid_styles_2026-10-19.md shortlist #3, Meatslab D3 density):
-- D-T1 stays the 4-icon minimal core (no new slots), D-T2 takes the builder,
-- D-T3 (bear) leaves it off.
ST.DRUID.HUD_TEMPLATES = {
    bleed_core = {
        label = "D-T1 Bleed Core",
        slots = {
            maul = false, mangle = true, rip = true, rake = true, bite = false,
            shred = true, claw = false, tf = false, berserk = false,
            trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_feral = {
        label = "D-T2 Full Feral + Pops",
        slots = {
            maul = true, mangle = true, rip = true, rake = true, bite = true,
            shred = true, claw = true, tf = true, berserk = true,
            trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    bear_guard = {
        label = "D-T3 Bear Guard",
        slots = {
            maul = true, mangle = true, rip = false, rake = false, bite = false,
            shred = false, claw = false, tf = false, berserk = true,
            trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 32, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.DRUID.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            maul = true, swipe = true, demo_roar = false, faerie_fire = false,
            claw = true, shred = true, rip = true, bite = true, lacerate = true,
            primal_bite = true, rake = true, ravage = true,
            trinket1 = false, trinket2 = false, shifting_power = true,
            moonfire = true, insect_swarm = true, starfire = true, wrath = true,
            hurricane = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            maul = true, swipe = true, demo_roar = true, faerie_fire = true,
            claw = true, shred = true, rip = true, bite = true, lacerate = true,
            primal_bite = true, rake = true, ravage = true,
            trinket1 = true, trinket2 = true, shifting_power = true,
            moonfire = true, insect_swarm = true, starfire = true, wrath = true,
            hurricane = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            maul = true, swipe = true, demo_roar = false, faerie_fire = false,
            claw = true, shred = true, rip = true, bite = false, lacerate = false,
            primal_bite = false, rake = false,
            ravage = false, trinket1 = false, trinket2 = false, shifting_power = false,
            moonfire = false, insect_swarm = false, starfire = false, wrath = false,
            hurricane = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

------------------------------------------------------------------------------------
-- HUNTER
------------------------------------------------------------------------------------
ST.HUNTER.defaults = {

    enable_raptor_strike_color = true,
    raptor_strike_color = {207, 58, 83, 1.0},

    -- Steady Shot queueing colour. Off by default: the detection is opt-in until
    -- the Steady Shot rank ids have been confirmed in-client.
    enable_steady_shot_color = false,
    steady_shot_color = {211, 145, 12, 1.0},

    -- Hunter melee stack (hunter_ui.lua, operator request 2026-10-27): pin the thin
    -- mainhand/offhand bars under the ranged bar at the ranged bar's width (ranged ->
    -- MH -> OH). ON by default; nil reads on (a profile saved before the key existed
    -- gets the requested layout), and only an explicit false turns it off and restores
    -- each hand's own width + LibWindow position.
    hunter_melee_stack = true,

    -- Hunter visual set (hunter_ui.lua): the cast bar above the ranged bar, the 4-state
    -- range helper strip, the Rapid Fire aura bar and the aspect icon. All enabled by
    -- default; the widgets only appear while the ranged bar is usable (never on clients
    -- without a ranged swing, e.g. Retail). The cast-bar colour is stored as 0-1 floats
    -- (it feeds SetVertexColor directly, unlike the 0-255 class colours).
    hunter_cast_bar_enabled = true,
    hunter_cast_bar_height = 15,
    -- Cast bar fill: WHITE by default (2026-12-13, operator order: the Auto
    -- Shot bar is the white one - the earlier white shipped on the ranged swing
    -- fill by mistake and is reverted there). Matches hunter_ui.lua's
    -- CAST_BAR_FALLBACK_COLOR; the colour-fix migration rewrites saved copies
    -- of the old blue shipped default, never a player pick.
    hunter_cast_bar_color = {1, 1, 1, 1},
    -- The red Auto Shot cast window at the END of the ranged bar: a fixed 0.5 s band,
    -- never widened by latency (operator ruling 2026-10-22). Ships on: the zone is the
    -- stop-and-cast reference the hunter rotation is read against.
    hunter_cast_zone_enabled = true,
    hunter_range_helper_enabled = true,
    hunter_rapid_fire_bar_enabled = true,
    hunter_aspect_icon_enabled = true,

    -- Ranged distance bar (weave_range.lua): ON for hunters - operator order 2026-10-25
    -- ("the ranged distance bar becomes its own standalone bar ... ON by default for
    -- HUNTER, opt-in for other classes"). THIS entry is the explicit gate for the
    -- default-visible change; the shared sibling above
    -- (ST.class_defaults.weave_range_enabled) stays false, so every other class keeps
    -- the bar opt-in. Existing hunter profiles with no saved key pick this up through
    -- AceDB's defaults copy at login (copyDefaults fills absent keys,
    -- Libs/AceDB-3.0/AceDB-3.0.lua:117-129), and a saved explicit false still reads
    -- off. A nil read still means ON for hunters: the options getter
    -- (option_tables.lua) and ST.weave_range_default_enabled below both fall back to
    -- this default instead of treating nil as off.
    -- v2.2.2 (operator 2026-11-16): the standalone bottom bar is RETIRED for hunters —
    -- they use the left-side range helper exclusively. The default value and the
    -- ST.weave_range_default_enabled helper below are KEPT (the nil-safe getter contract
    -- and the appearance/options source pins depend on them), but main.lua's init gate no
    -- longer creates a hunter frame and the saved key is migrated OFF once. Net effect: a
    -- hunter never sees the bottom bar regardless of this legacy default.
    weave_range_enabled = true,

    -- Next Action Guide (the shared nextaction_ui frame driven by ST.HUNTER.guide in
    -- classes/hunter.lua; the decision model is the pure hunter_guide.lua). Default ON
    -- (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: nextaction_ui.should_show hides on == false,
    -- so nil reads as on, matching true. Key names match the paladin's so the shared frame reads them
    -- unchanged; the hunter guide carries no class-specific thresholds (all
    -- hunter sim gaps are slots/inputs, not tunables:
    -- bench/hunter_rotation_audit_2026-10-19.md ranks LnL/Serpent/Arcane/Sniper
    -- as missing inputs/slots, with no threshold number to ship — filed
    -- follow-ups, not defaults).
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,

    -- Cooldown HUD: the hunter slot toggles (the shared hud_* keys live in
    -- ST.class_defaults; the descriptors they gate are ST.HUNTER.HUD_SLOTS in
    -- classes/hunter.lua). Slot toggles ship on: the HUD master hud_enabled
    -- ships on in the shared defaults (owner order 2026-10-19 on-by-default
    -- package), so a fresh profile shows bars+HUD+guide together.
    hud_show_steady = true,
    hud_show_raptor = true,
    hud_show_kill_command = true,
    hud_show_multi = true,
    hud_show_bestial_wrath = true,
    hud_show_rapid_fire = true,
    hud_show_aimed = true,
    hud_show_counterattack = true,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    -- Forever Main HUD defaults = the Forever core template's slot values
    -- (v2.2.8, core-true keys ship true so the panel reads the effective
    -- default; AceDB fills only absent keys, deliberate picks preserved).
    hud_forever_show_raptor = true,
    hud_forever_show_strider_kick = true,
    hud_forever_show_mongoose_bite = true,
    hud_forever_show_counterattack = true,
    hud_forever_show_arcane = true,
    hud_forever_show_multi = true,
    hud_forever_show_wing_clip = true,
    hud_forever_show_aimed = true,
    hud_forever_show_sniper = true,
    hud_forever_show_volley = true,
    hud_forever_show_serpent = false,
    hud_forever_show_immolation_trap = false,
    hud_forever_show_explosive_trap = false,
    hud_forever_show_hawk = false,
    hud_forever_show_hunters_mark = false,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.HUNTER.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Practice knobs (paladin parity, owner order 2026-10-19): the shared session
    -- (practice_ui.lua) reads these unprefixed keys from the class table
    -- (practice_result_* for the grade popup, practice_panel_x/y for the shared
    -- panel), so the hunter panel edits them directly. No practice_weapon_speed:
    -- the forced-move drill runs no drill swing (practice_ui.lua:4115), so the
    -- key would be an orphan here. Nil-safe: the session falls back to these
    -- same values when nil (0.8 s / 28 / green-red / 0,0), so shipping them
    -- changes no fresh-profile behaviour.
    practice_result_duration = 0.8,
    practice_result_text_size = 28,
    practice_result_color_hit = {0, 1, 0, 1},
    practice_result_color_miss = {1, 0.2, 0.2, 1},
    practice_panel_x = 0,
    practice_panel_y = 0,

    -- Pet-low Mend reminder (hunter_ui.lua): ships ON unlike the nil-off
    -- badge keys below, because it only ever paints when pet health is
    -- actually at or below the threshold (hidden when healthy, unknown,
    -- dead or no pet), so default-on can never nag a healthy pet. The
    -- threshold key (hunter_pet_low_threshold) stays unshipped: the
    -- consumer falls back to 0.5 for nil/invalid values.
    hunter_pet_low_badge_enabled = true,

    -- Pet FEED + ammo reminders (hunter_ui.lua): ship ON like pet-low —
    -- FEED only paints when the pet is Mad (happiness 1, damage penalty
    -- active); ammo paints the carried count and only glows at/below the
    -- threshold. Consumer gates are nil-safe (explicit false hides); a
    -- nil/secret count hides the ammo badge, never a fake 0.
    hunter_pet_feed_badge_enabled = true,
    hunter_ammo_badge_enabled = true,
    hunter_ammo_low_threshold = 100,

    -- Nil-off keys (no entry ships: nil stays off, read with == true in
    -- classes/hunter.lua and hunter_ui.lua): hunter_target_warning_enabled, hunter_bw_badge_enabled,
    -- hunter_frenzy_stacks_enabled,
    -- hunter_readiness_badge_enabled (Readiness 2x window),
    -- hunter_iss_badge_enabled (ISS tint), hunter_oom_viper_badge_enabled
    -- (OOM Viper badge), hunter_lnl_badge_enabled (Lock and Load badge) and
    -- hunter_weave_prog_enabled (melee-weave progress tracking state).

    -- Bar options
    ['**'] = ST.bar_defaults,
    mainhand = {
        require_in_range = false,
        show_condition = "either",
        bar_color_default = get_default_class_color("HUNTER", 1),
        -- Hunter backdrop (2026-12-12): the track behind the hunter bars ships as
        -- translucent black so the white Auto Shot fill reads against a dark but
        -- see-through track. Same storage shape as bar_defaults.background_color
        -- (0-1 floats; the colour picker rewrites a touched colour as 0-255 RGB,
        -- and black is 0 in both conventions). The existing per-hand Background
        -- Appearance widgets (option_table_presets.lua) expose colour+alpha+texture.
        background_color = {0.0, 0.0, 0.0, 0.75},
        bar_height = 14,
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
        text_size = 10,
        y = -142,
    },
    offhand = {
        enabled = false,
        require_in_range = false,
        show_condition = "either",
		bar_color_default = get_default_class_color("HUNTER", 1),
        background_color = {0.0, 0.0, 0.0, 0.75},
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
        bar_height = 14,
        text_size = 10,
        y = -158,
	},
	ranged = {
        enable_deadzone = true,
        require_in_range = false,
        -- Hunter's ranged bar is the primary bar (20 px); thin melee stack stays 14 px.
        -- Secondary ranged hands on Warrior/Rogue keep 15 px.
        bar_height = 20,
        -- Ranged swing fill: the hunter class colour, like the melee hands.
        -- (The 2026-12-12 white default was retired 2026-12-13, operator order:
        -- it landed here instead of on the Auto Shot cast bar above; the
        -- colour-fix migration rewrites saved copies of the white shipped
        -- default back to the class colour, never a player pick.)
        bar_color_default = get_default_class_color("HUNTER", 1),
        background_color = {0.0, 0.0, 0.0, 0.75},
        background_texture_key = "Solid",
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
        show_gcd_underlay = true,
        center_text_enabled = true,
	},
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§3/7-8: H-T1 Shot Rotation, H-T2 Full BM + Trinkets, H-T3 Minimal + Glow).
-- Curated visible-slot subsets + geometry over the existing hud_* db keys only
-- (the HUD renders in HUD_SLOTS declaration order; templates never reorder).
-- Applied by the hud_template options select on explicit user pick only; nil
-- (Custom) leaves every key untouched. Gallery shortlist 3/4
-- (bench/weakaura_templates_2026-10-19.md): Core rows are the Luxthos Era-line
-- visual-check target, Minimal cites the minimalist-bars precedent (in-client only).
ST.HUNTER.HUD_TEMPLATES = {
    shot_rotation = {
        label = "H-T1 Shot Rotation",
        slots = {
            steady = true, raptor = false, kill_command = true, multi = true,
            bestial_wrath = false, rapid_fire = false, aimed = true,
            counterattack = false, trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_bm = {
        label = "H-T2 Full BM + Trinkets",
        slots = {
            steady = true, raptor = true, kill_command = true, multi = true,
            bestial_wrath = true, rapid_fire = true, aimed = true,
            counterattack = true, trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal_glow = {
        label = "H-T3 Minimal + Glow",
        slots = {
            steady = true, raptor = false, kill_command = true, multi = false,
            bestial_wrath = false, rapid_fire = false, aimed = false,
            counterattack = false, trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.HUNTER.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            serpent = false, raptor = true, strider_kick = true, mongoose_bite = true,
            counterattack = true, hunters_mark = false, arcane = true, multi = true, wing_clip = true,
            immolation_trap = false, aimed = true, sniper = true, hawk = false,
            trinket1 = false, trinket2 = false, explosive_trap = false, volley = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            serpent = true, raptor = true, strider_kick = true, mongoose_bite = true,
            counterattack = true, hunters_mark = true, arcane = true, multi = true, wing_clip = true,
            immolation_trap = true, aimed = true, sniper = true, hawk = true,
            trinket1 = true, trinket2 = true, explosive_trap = true, volley = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            serpent = false, raptor = true, strider_kick = true, mongoose_bite = true,
            counterattack = true, hunters_mark = false, arcane = true, multi = false, wing_clip = false,
            immolation_trap = false, aimed = false, sniper = false, hawk = false,
            trinket1 = false, trinket2 = false, explosive_trap = false, volley = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

------------------------------------------------------------------------------------
-- MAGE
------------------------------------------------------------------------------------
ST.MAGE.defaults = {
    class_enabled = false,
    -- Bar options
    ['**'] = ST.bar_defaults,
    mainhand = {
        enabled = false,
        bar_color_default = get_default_class_color("MAGE", 1),
        y = -142,
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",

    },
    ranged = {
		bar_y_offset = -102,
        bar_color_default = get_default_class_color("MAGE", 1),
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",
    }
}

------------------------------------------------------------------------------------
-- PALADIN
------------------------------------------------------------------------------------
ST.PALADIN.defaults = {
    tag = "PALADIN",
    has_class_options = true,

    -- Generic cast bar (cast_bar.lua): OPT-IN for paladin - shipped OFF.
    -- The only timed rotation cast is Hammer of Wrath (1 s, execute window);
    -- Holy Shock is instant (DB2-proven), so the bar is a nice-to-have the
    -- player turns on. The false here is explicit, not absent: with the
    -- consumer rule `cast_bar_enabled ~= false` an absent key would read ON,
    -- so the shipped default must be this row. Toggling to true in the
    -- dashboard writes the key and the bar arms on the next tick.
    cast_bar_enabled = false,
    cast_bar_height = 15,
    cast_bar_color = {1, 1, 1, 1},
    cast_bar_x = 0,
    cast_bar_y = 100,

    use_seal_colors = true,
    soc_color = {47, 128, 10, 1.0},
    sov_color = {192, 60, 38, 1.0},
    sol_color = {6, 140, 104, 1.0},
    sow_color = {22, 100, 117, 1.0},
    sor_color = {207, 58, 165, 1.0},
    soj_color = {204, 185, 18, 1.0},
    sob_color = {219, 97, 28, 1.0},
    sotc_color = {230, 191, 107, 1.0},

    -- Seal twisting (per the archived build's feature set).
    twist_enabled = true,
    twist_feedback_enabled = true,
    twist_marker_enabled = true,
    twist_padding_mode = "None",
    twist_window_padding_ms = 0,
    lag_detection_enabled = true,
    lag_multiplier = 1.4,
    lag_offset = 15,

    -- Twist helper visuals (window band, state colors, success text).
    twist_marker_color = {255, 255, 255, 0.35},
    twist_color_twisting = {179, 26, 153, 1.0},
    twist_color_cant = {212, 212, 3, 1.0},
    twist_success_text_enabled = true,
    twist_success_text_color = {90, 255, 90, 1.0},
    twist_success_text_size = 24,
    twist_success_text_duration = 1.5,

    -- Judgement marker line + standalone seal icons (archived TBC bar visuals,
    -- docs/swedge/SwedgeTimer_TBC/bar.lua:270-272/1750-1786 and 826-910). Core
    -- rotation feedback, so all default on; the colours/sizes are constants in
    -- classes/paladin.lua (only the enables are options).
    judgement_marker_enabled = true,
    seal_icons_enabled = true,

    -- Twist-success glow (archived bar.lua:551-616, Pixel at minimum). Fires on
    -- the twist attempt like the archive; the lines/frequency/thickness are
    -- constants in classes/paladin.lua (the HUD's Pixel parameters).
    twist_success_glow_enabled = true,
    twist_success_glow_color = {0, 255, 0, 0.8},
    twist_success_glow_duration = 0.4,

    -- Twist feedback sounds (ported from the archived build; all off by default).
    twist_sound_enabled = false,
    twist_sound_choice = "pop",
    twist_success_sound_enabled = false,
    twist_success_sound_choice = "TadaFanfare",
    sound_channel = "Master",

    -- Next Action Guide (archived rotation prompt ported to the live addon).
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,
    nextaction_reaction_time_ms = 100,
    -- TBC: researched CS delay is under 1 s (was 1700). CONFLICT: Wrath wants
    -- ~0 (no twist to protect); revisit with a family branch if needed. The
    -- option range is unchanged. Sim standing
    -- (bench/paladin_rotation_audit_2026-10-19.md TBC CONFLICT): the TBC sim
    -- holds CS via the 11 s "Delay Major CDs" variable (no explicit CS entry),
    -- so 900 is the researched pull-phase compromise, not a sim value — kept
    -- with reason; the TBC pull-hold latch lives engine-side
    -- (classes/paladin.lua TBC pull-hold + nextaction.lua cs_hold_remaining).
    nextaction_cs_max_delay_ms = 900,
    nextaction_hold_enabled = true,
    nextaction_show_rotation_text = true,
    nextaction_show_judgement = true,
    nextaction_show_fillers = true,
    -- Filler mana thresholds: no single sim value exists, so both are kept
    -- with reason (bench/paladin_rotation_audit_2026-10-19.md TBC + Forever
    -- GAPs). TBC sim defaults Use Exorcism/Consecrate to false (opt-in); the
    -- engine matches that whenever the target count is known (withholds) and
    -- only suggests into the unknown-target default. Forever sim gates fillers
    -- on mana >= 10% + autoTimeToNext > 1.5s; the shipped 35/30 are the
    -- conservative TBC-era sustain lines, not the Forever 10% line — lowering
    -- to 10 would over-prompt on TBC without the sim's consumes support.
    nextaction_filler_mana_consecration = 35,
    nextaction_filler_mana_exorcism = 30,
    -- Twist mana-sustain governor (P-22). The widget is the 0-100 percent range on
    -- the paladin panel (option_tables.lua); the provider forwards this key
    -- (classes/paladin.lua:3281-3285) into inputs.twist_mana_threshold and the
    -- engine plug keeps the reseal's mana and rides the swing below it
    -- (nextaction.lua:556-557). DEFAULT 0 = OFF = the archived behaviour.
    --
    -- Why off: the cited source (docs/research/tbc_minmax.md:27 - "twisting at
    -- 100% uptime ooms in 1-2 min without mana support", Reddit r/classicwowtbc
    -- + Warmane) establishes the risk but names NO percentage, and the TBC sim
    -- APLs manage mana through their disabled-by-default fillers + consumes
    -- (bench/paladin_rotation_audit_2026-10-19.md TBC GAP) rather than through a
    -- twist pause. A non-zero default would change the live TBC guide's prompts
    -- with no operator gate, so the shipped value is the documented off state and
    -- the player sets the percent deliberately. 0 and nil behave identically
    -- (mana_pct never reads below 0, so the governor never fires at 0).
    twist_mana_threshold_pct = 0,

    use_aow_glow = true,
    require_exo_ready = true,
    aow_glow_color = {209, 198, 115, 1.0},
    aow_glow_nlines = 12,
    aow_glow_freq = 0.1,
    aow_glow_line_length = 12,

    -- Twist Practice (phase 2 UI; the key names stay archive-compatible for the later
    -- phases). practice_weapon_speed is the practice swing base speed: 0 uses the
    -- equipped weapon speed. practice_panel_x/y are offsets from the panel's anchor,
    -- added to the archive's 8 px gap right of the mainhand bar.
    practice_result_duration = 0.8,
    practice_result_text_size = 28,
    practice_result_color_hit = {0, 1, 0, 1},
    practice_result_color_miss = {1, 0.2, 0.2, 1},
    practice_weapon_speed = 0,
    practice_panel_x = 0,
    practice_panel_y = 0,

    -- Cooldown HUD: the paladin slot toggles (the shared hud_* keys live in
    -- ST.class_defaults above; the descriptors they gate are ST.PALADIN.HUD_SLOTS in
    -- classes/paladin.lua). Other classes add their own hud_show_<key> keys here in
    -- their own defaults when they declare slots.
    hud_show_cs = true,
    hud_show_judgement = true,
    hud_show_consecration = true,
    hud_show_exorcism = true,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    hud_show_wings = true,
    -- SoD/shockadin mirror slots (the guide->HUD mirror bench/hud_parity_2026-10-19.md
    -- P-1; descriptors + provider in classes/paladin.lua:3396-3409/:3657-3774).
    -- Gallery bench/paladin_styles_2026-10-19.md §0: SoD-native slots extend P-T2,
    -- not P-T1. All ship on: the HUD master hud_enabled ships on in the shared
    -- defaults (owner order 2026-10-19 on-by-default package); unknown clients hide
    -- provider-side (how/holy_shock/aura_mastery).
    hud_show_soc = true,
    hud_show_sob = true,
    hud_show_how = true,
    hud_show_holy_shock = true,
    hud_show_aura_mastery = true,
    -- The WotLK APL's UTILITY BAND (bench/paladin_apl_utility_build_2026-10-20.md
    -- §2): Hand of Reckoning (67485) + the WotLK Hammer of Wrath (48806).
    -- Consumers: classes/paladin.lua's HUD_SLOTS descriptors + the provider gate
    -- in get_hud_state, which reads hud_show_<key> == true (nil = off). The
    -- druid Claw shape: the display-only mirror ships FALSE (hidden, no
    -- default-visible change) and the player turns it on in the panel.
    hud_show_hor = false,
    hud_show_how_wrath = false,
    hud_show_holy_shield = false,
    hud_show_holy_strike = false,
    -- Classic prot-only slots (ST.PALADIN.HUD_SLOTS_PROT) ship ON like the ret
    -- set: the keys were nil before (nil reads shown), so true preserves the
    -- visible row exactly and makes the panel toggles read the effective
    -- default. hud_show_holy_shield above keeps its shipped false.
    hud_show_as = true,
    hud_show_rf = true,
    hud_show_sor = true,
    -- Forever Main HUD defaults = the Forever core template's slot values
    -- (v2.2.8; AceDB fills only absent keys, deliberate picks preserved).
    hud_forever_show_holy_strike = true,
    hud_forever_show_judge = true,
    hud_forever_show_consecration = true,
    hud_forever_show_exorcism = true,
    hud_forever_show_how = true,
    hud_forever_show_holy_shock = true,
    hud_forever_show_holy_shield = true,
    hud_forever_show_sor = false,
    hud_forever_show_soc = false,
    hud_forever_show_sotc = false,
    hud_forever_show_sof = false,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Forever aura-row dedupe (2026-12-15): only Righteous Fury is covered
    -- elsewhere on Forever (long-buff row + guide). The seal countdowns stay
    -- ON everywhere: the stance icon is identity-only, and the standalone
    -- paladin seal icons track SoC + Seal of Blood on non-Era families (their
    -- Forever mapping is unverified), so Class Tools is the only readable
    -- SoR/SoF duration face until an in-client Forever seal-icon pass proves
    -- a replacement.
    class_tools_hud_show_rf = not FOREVER_DEDUPED_BARS_OFF,
    -- Paladin Specialization (auto = detect from shield/talents, retribution, protection)
    paladin_spec = "auto",
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.PALADIN.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Bar options
    ['**'] = ST.bar_defaults,
	mainhand = {
        bar_color_default = get_default_class_color("PALADIN", 1),
        enable_deadzone = true,
        gcd1a_marker_mode = "phys",
        gcd1b_marker_mode = "spell",
        -- gcd1a_marker_anchor = "swing",
        -- gcd1b_marker_anchor = "swing",
        gcd1a_swing_anchor_wrap = false,
        gcd1b_swing_anchor_wrap = false,
    },
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§1/7-8: P-T1 Twist Core, P-T2 Full Ret + Trinkets, P-T3 Minimal). Curated
-- visible-slot subsets + geometry over the existing hud_* db keys only (the HUD
-- renders in HUD_SLOTS declaration order; templates never reorder). Applied by
-- the hud_template options select on explicit user pick only; nil (Custom)
-- leaves every key untouched. SoD-native slots (soc/sob/how/holy_shock/
-- aura_mastery) extend P-T2, not P-T1 (bench/paladin_styles_2026-10-19.md §0;
-- S2 Faelor density + S8 Sealor pack + S10 Malamo minimal row). The WotLK APL's
-- UTILITY BAND (hor / how_wrath - bench/paladin_apl_utility_build_2026-10-20.md
-- §2) follows the same rule: the family-specific slots extend P-T2 ("all
-- visible", bench/hud_templates_2026-10-19.md §1) and stay off in P-T1/P-T3 -
-- the druid's Claw shape (a display-only mirror, false in the defaults, on in
-- the "full" template). Gallery shortlist 3/4
-- (bench/weakaura_templates_2026-10-19.md): Core rows are the Luxthos Era-line
-- visual-check target, Minimal cites the minimalist-bars precedent (in-client only).
ST.PALADIN.HUD_TEMPLATES = {
    twist_core = {
        label = "P-T1 Twist Core",
        slots = {
            cs = true, judgement = true, consecration = false, exorcism = true,
            trinket1 = false, trinket2 = false, wings = true,
            soc = false, sob = false, how = false,
            holy_shock = false, aura_mastery = false,
            hor = false, how_wrath = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_ret = {
        label = "P-T2 Full Ret + Trinkets",
        slots = {
            cs = true, judgement = true, consecration = true, exorcism = true,
            trinket1 = true, trinket2 = true, wings = true,
            soc = true, sob = true, how = true,
            holy_shock = true, aura_mastery = true,
            hor = true, how_wrath = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "P-T3 Minimal",
        slots = {
            cs = true, judgement = true, consecration = false, exorcism = false,
            trinket1 = false, trinket2 = false, wings = false,
            soc = false, sob = false, how = false,
            holy_shock = false, aura_mastery = false,
            hor = false, how_wrath = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.PALADIN.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            holy_strike = true, judge = true, sor = false, soc = false, sotc = false, sof = false,
            consecration = true, exorcism = true, how = true, holy_shock = true,
            holy_shield = true, trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            holy_strike = true, judge = true, sor = true, soc = true, sotc = true, sof = true,
            consecration = true, exorcism = true, how = true, holy_shock = true,
            holy_shield = true, trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            holy_strike = true, judge = true, sor = false, soc = false, sotc = false, sof = false,
            consecration = true, exorcism = true, how = true, holy_shock = false,
            holy_shield = false, trinket1 = false,
            trinket2 = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

------------------------------------------------------------------------------------
-- PRIEST
------------------------------------------------------------------------------------
ST.PRIEST.defaults = {
    class_enabled = false,
    -- Bar options
    ['**'] = ST.bar_defaults,
    mainhand = {
        enabled = false,
        bar_color_default = get_default_class_color("PRIEST", 1),
        y = -142,
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",

    },
    ranged = {
		bar_y_offset = -102,
        bar_color_default = get_default_class_color("PRIEST", 1),
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",
    }
}

------------------------------------------------------------------------------------
-- ROGUE
------------------------------------------------------------------------------------
ST.ROGUE.defaults = {
    -- Energy/pooling presentation. Nil-safe per the standing rule: == false hides,
    -- nil = off, so every behaviour toggle below ships false and nothing is visible
    -- by default.
    -- The 65/85 bands are the sourced never-pool-above thresholds (rogue_research
    -- §1.3): 65 pre-tick on Era/TBC, 85 post-tick. Sim comparison
    -- (bench/rogue_rotation_audit_2026-10-19.md T-M1/V-G6/W-M1): TBC sim pools
    -- at a single 71, Forever caps at 75 post-tick, Wrath caps at 85 — those
    -- per-client numbers live in rogue_guide.lua POOL_BANDS (TBC 71/71,
    -- FOREVER 65/75, ERA/WRATH 65/85) and win whenever the db override below
    -- is nil. The shipped 65/85 is the unknown-family fallback (ERA/WRATH
    -- shape); it is kept so a profile that predates the family tables keeps
    -- its choice. Tuning is options-driven; the data lives here so a profile
    -- keeps its choice.
    show_rogue_energy_tick = false,
    -- v2.3.0: gold -> red (see ROGUE_ENERGY_TICK_FALLBACK_COLOR, classes/rogue.lua).
    rogue_energy_tick_color = {255, 38, 38, 0.90},
    show_rogue_pool_tint = false,
    rogue_pool_tint_color = {255, 128, 0, 0.85},
    rogue_pool_band_pre = 65,
    rogue_pool_band_post = 85,

    -- Upkeep cues REMOVED (rogue-parity 2026-10-19): the HUD slots
    -- (snd/rupture/ea/tea, with the final-seconds glow and the greyed-missing
    -- render) and the guide actions (expose/shiv/tea) already cover every
    -- upkeep state these keys promised, so a second bar presentation would
    -- duplicate live state without new signal. The duty toggle below is the
    -- only upkeep key the guide consumes.

    -- Expose Armor duty opt-in (TBC Improved Expose Armor): when on, the guide treats
    -- EA upkeep as the rogue's job. nil-safe: nil = off.
    rogue_ea_duty = false,

    -- Post-swing window cues. Family/loadout gating lives in classes/rogue.lua: the
    -- Sinister Strike window is Classic Era only and needs a readable sword mainhand;
    -- the weapon-swap band runs Era/TBC/Forever and its caption carries the cost
    -- (GCD + swing reset); the poison line reports MH/OH poison presence only (no
    -- charge counts). Colours are 0-255 RGB + 0-1 alpha via convert_color.
    -- OWNER ORDER 2026-10-19 (rogue-redzone): the SS window ships RED and VISIBLE
    -- by default on Era - the explicit gate for this default-visible exception to
    -- the standing off-by-default rule. Nil-safe reads hold: == true shows, so
    -- nil/false/off-family/unknown-weapon still hide.
    show_rogue_ss_window = true,
    rogue_ss_color = {255, 64, 48, 0.85},
    show_rogue_swap_cue = false,
    rogue_swap_color = {89, 140, 191, 0.85},
    show_rogue_poison_cue = false,
    rogue_poison_color = {214, 64, 54, 0.95},
    -- Combo points (v2.2.8, operator order: ON by default; this explicitly
    -- overrides the standing nil=off rule for this enable key). Shown whenever
    -- enabled (in/out of stealth; combo points are player state, no target
    -- needed). Style ships "segments" for the same Forever secrecy reason as
    -- the druid key above (UnitPower(4) restricted; raw StatusBar sink).
    -- No legacy key ever existed for the rogue, so the shipped default applies.
    combo_points_enabled = true,
    combo_points_style = "segments",

    -- Guide thresholds (the pure rogue_guide defaults; the options ranges tune them).
    -- Each ships the engine's documented default so a profile round-trips its value;
    -- a nil read still falls back to the engine default (profiles that predate the
    -- keys), and the ranges render that effective value instead of an empty field.
    -- Sim standing per bench/rogue_rotation_audit_2026-10-19.md (engine-side
    -- per-family tables in rogue_guide.lua already carry the sim numbers, so
    -- these shipped values are the unknown-family fallback only):
    -- rupture_refresh 4 = ERA/WRATH shape (no sim refresh row there,
    -- UNCONFIRMED); TBC/FOREVER sims recast-when-missing (window 0 in
    -- RUPTURE_REFRESH_BY_FAMILY, audit T-G3/H9). rupture_min_ttd 8 = the
    -- sourced 1CP Rupture duration (rogue_research §5.2, audit W-M2 MATCH at
    -- 1CP); TBC 5 / WRATH 4 / FOREVER 6 live in RUPTURE_MIN_TTD_BY_FAMILY
    -- (audit T-C1/W-M2/V-G3). finisher_min_cp 5 = ERA/TBC shape (audit E-M1
    -- MATCH); WRATH 4 / FOREVER 3 live in FINISHER_MIN_CP_BY_FAMILY (audit
    -- V-G3/W-G2). ea_refresh 3 = ERA IEA shape (audit E-G4 MATCH at 3s);
    -- TBC 6 / FOREVER 16 live in EA_REFRESH_BY_FAMILY (audit H4/T-G2/V-G2).
    -- shiv_refresh 2 = the §4 watch-list window (no sim window row; Mutilate+
    -- EA context filed, audit T-G4/H7). tea_energy_max 40 = WRATH shape (the
    -- sim's 50 line is potion, not Tea); ERA 29 / TBC 30 / FOREVER 15 live in
    -- TEA_ENERGY_MAX_BY_FAMILY (audit H10/E-G3/T-G5/V-G4).
    rogue_rupture_refresh = 4,
    rogue_rupture_min_ttd = 8,
    rogue_finisher_min_cp = 5,
    rogue_ea_refresh = 3,
    rogue_shiv_refresh = 2,
    rogue_tea_energy_max = 40,

    -- Next Action Guide (the shared nextaction_ui frame driven by ST.ROGUE.guide in
    -- classes/rogue.lua; the decision model is the pure rogue_guide.lua). Default
    -- ON (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: nextaction_ui.should_show hides on == false,
    -- so nil reads as on, matching true. Key names match the paladin's/shaman's so the shared frame reads
    -- them unchanged. The provider reports inputs_unknown when the swing/energy/CP
    -- reads cannot be trusted, so the frame shows "…" instead of a guessed prompt.
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,

    -- Cooldown HUD: the rogue slot toggles (the shared hud_* keys live in
    -- ST.class_defaults; the descriptors they gate are ST.ROGUE.HUD_SLOTS in
    -- classes/rogue.lua). Slot toggles ship on: the HUD master hud_enabled ships
    -- on in the shared defaults (owner order 2026-10-19 on-by-default package),
    -- so a fresh profile shows bars+HUD+guide together.
    hud_show_snd = true,
    hud_show_rupture = true,
    hud_show_ea = true,
    hud_show_ar = true,
    hud_show_bf = true,
    hud_show_tea = true,
    hud_show_kick = true,
    -- R-M1 short-CD row (bench/settings_audit_2026-10-19.md R-M1): provider
    -- classes/rogue.lua:442 shortcd_wanted reads == true (nil = off). Ship false
    -- = hidden (no default-visible change; R-T3 template turns them on).
    hud_show_kidney = false,
    hud_show_restealth = false,
    hud_show_bandage = false,
    hud_show_coldblood = true,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    -- Forever Main HUD defaults = the Forever core template's slot values
    -- (v2.2.8; envenom ships false with the core - the Dec-2026 evaluator
    -- never emits it. AceDB fills only absent keys, deliberate picks kept).
    hud_forever_show_ss = true,
    hud_forever_show_eviscerate = true,
    hud_forever_show_rupture = true,
    hud_forever_show_mutilate = true,
    hud_forever_show_hemo = true,
    hud_forever_show_backstab = true,
    hud_forever_show_riposte = true,
    hud_forever_show_death_mark = true,
    hud_forever_show_garrote = true,
    hud_forever_show_shank = true,
    hud_forever_show_expose = false,
    hud_forever_show_snd = false,
    hud_forever_show_envenom = false,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Forever aura-row dedupe (2026-12-15): SnD buff row + Expose debuff row
    -- own these durations; Class Tools focus stays on feint/distract.
    class_tools_hud_show_snd = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_expose = not FOREVER_DEDUPED_BARS_OFF,
    -- Weapon poison faces (MH/OH temp enchants): on by default everywhere. The
    -- bar-text cue (show_rogue_poison_cue) and its alert producer stay opt-in;
    -- this Class Tools face is the always-available surface.
    class_tools_hud_show_poison_mh = true,
    class_tools_hud_show_poison_oh = true,
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.ROGUE.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Bar options
    ['**'] = ST.bar_defaults,
	mainhand = {
        enable_deadzone = true,
        bar_color_default = get_default_class_color("ROGUE", 1),
    },
	offhand = {
        enabled = false,
        y = -142,
		bar_color_default = get_default_class_color("ROGUE", 1),
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
	ranged = {
        enabled = true,
        show_behaviour = "conditional",
        show_condition = "either",
        require_in_range = false,
		bar_height = 5, -- thin ranged-auto strip (operator order 2026-12-17; was disabled at 15 px)
        -- ABOVE the melee row, never below it (operator order 2026-10-28: "ranged bar
        -- shouldnt be below mh/oh bar because thats where power bar should be for each
        -- class"). The slot under the bottom-most melee row belongs to power_bar.lua;
        -- the shipped -166 put the ranged hand exactly there. -98 clears the mainhand
        -- row (y -120, 20 px) by ~4 px, the same order the hunter ships (ranged above
        -- MH/OH). A FRESH profile starts here; an existing profile is moved once by the
        -- runtime rule in bars.lua (ST:migrate_ranged_placement). That rule is FORCED -
        -- operator: "it should stay with the rest, aka the new way" - so a dragged or
        -- scaled row is re-placed once into this layout too, then latched at
        -- RANGED_PLACEMENT_VERSION; a drag made AFTER that pass is preserved.
        y = -98,
		bar_color_default = get_default_class_color("ROGUE", 1),
		font_size = 10,
        show_gcd_underlay = false,
        show_gcd_markers = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§6/7-8: R-T1 UxkIny-style Core, R-T2 Full + CDs + Trinkets, R-T3 PvP
-- Utility). Curated visible-slot subsets + geometry over the existing hud_* db
-- keys only (the HUD renders in HUD_SLOTS declaration order; templates never
-- reorder). Applied by the hud_template options select on explicit user pick
-- only; nil (Custom) leaves every key untouched. R-T3 is PROVISIONAL (design
-- §6): kidney/restealth/bandage now have widgets (option_tables.lua R-M1 row)
-- and shipped false defaults (nil-safe: the provider hides them unless exactly
-- true). The template still writes their hud_show_<key> db keys on explicit
-- pick; the suite pins this exemption list, not the keys.
-- Gallery shortlist 1/4 (bench/weakaura_templates_2026-10-19.md): R-T1
-- UxkIny-style Core is the anchor (A3, TBC 2.4.3 — no change); Minimal cites
-- the minimalist-bars precedent.
ST.ROGUE.HUD_TEMPLATES = {
    core = {
        label = "R-T1 UxkIny-style Core",
        slots = {
            snd = true, rupture = true, ea = true, ar = false, bf = false,
            tea = true, kick = true, kidney = false, restealth = false,
            bandage = false, coldblood = false, trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_cds = {
        label = "R-T2 Full + CDs + Trinkets",
        slots = {
            snd = true, rupture = true, ea = true, ar = true, bf = true,
            tea = true, kick = true, kidney = false, restealth = false,
            bandage = false, coldblood = true, trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    pvp_utility = {
        label = "R-T3 PvP Utility (provisional)",
        slots = {
            snd = false, rupture = false, ea = true, ar = false, bf = false,
            tea = false, kick = true, kidney = true, restealth = true,
            bandage = true, coldblood = false, trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 32, hud_spacing = 4,
        hud_orientation = "vertical", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.ROGUE.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            ss = true, eviscerate = true, snd = false, rupture = true, mutilate = true, hemo = true,
            backstab = true, riposte = true, envenom = false, expose = false, trinket1 = false,
            trinket2 = false, death_mark = true, garrote = true, shank = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            ss = true, eviscerate = true, snd = true, rupture = true, mutilate = true, hemo = true,
            backstab = true, riposte = true, envenom = true, expose = true, trinket1 = true,
            trinket2 = true, death_mark = true, garrote = true, shank = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            ss = true, eviscerate = true, snd = false, rupture = true, mutilate = true,
            hemo = true, backstab = false, riposte = false, envenom = false, expose = false,
            trinket1 = false, trinket2 = false, death_mark = false, garrote = false, shank = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

------------------------------------------------------------------------------------
-- SHAMAN
------------------------------------------------------------------------------------
ST.SHAMAN.defaults = {
    -- Generic cast bar (cast_bar.lua): shipped ON for shaman (LB/CL are the
    -- elemental rotation; MW Lightning Bolt for enhancement). Consumer rule
    -- is nil-safe `cast_bar_enabled ~= false`; this row is the shipped
    -- default AceDB fills into fresh/upgraded profiles. Colour is 0-1 floats
    -- (the hunter cast-colour contract). Position is the UIParent-centre
    -- offset (0/+100: below the proc-alert group, above the character).
    cast_bar_enabled = true,
    cast_bar_height = 15,
    cast_bar_color = {1, 1, 1, 1},
    cast_bar_x = 0,
    cast_bar_y = 100,

    -- Spell weaving assist (Enhancement shaman LB weaving; math lives in weave.lua).
    weave_enabled = true,
    weave_mw_enabled = true,
    weave_marker_size = 6,
    weave_marker_alpha = 1,
    weave_spark_width = 3,
    weave_spark_height = 15,
    weave_spark_alpha = 0.95,
    weave_families = {
        LB = true,
        CL = true,
        HW = true,
        LHW = true,
        CH = true,
    },

    -- Enhancement trackers (ported from the reference's shaman block): the reference
    -- breakpoint markers + offhand spark mirror, the Windfury Weapon ICD strip, the
    -- Flame Shock target bar, the Stormstrike / Shamanistic Rage badges and the shield
    -- charge row. All default on - except Flame Shock on WoW FOREVER (aura row owns it).
    show_shaman_breakpoint_markers = true,
    show_shaman_windfury_icd = true,
    show_shaman_flame_shock_bar = not FOREVER_DEDUPED_BARS_OFF,
    show_shaman_cooldown_badges = true,
    show_shaman_shield_charges = true,

    -- Next Action Guide (the shared nextaction_ui frame driven by ST.SHAMAN.guide in
    -- classes/shaman.lua; the decision model is the pure shaman_guide.lua). Default
    -- ON (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: nextaction_ui.should_show hides on == false,
    -- so nil reads as on, matching true. Key names match the paladin's/warrior's so the shared frame reads
    -- them unchanged; guide_flameshock_refresh is the shaman-only refresh threshold.
    -- Sim standing (bench/shaman_rotation_audit_2026-10-19.md cross-sim
    -- finding 3): every sim re-applies Flame Shock only when the dot is
    -- INACTIVE (SoD P6/P4, Era default, TBC default, Forever testing.build
    -- all use `not dotIsActive`; none refresh early), so the SIM-EXACT value
    -- is 0 (expiry-only; the engine honors explicit 0 as recast-when-missing,
    -- shaman_guide.lua rule 6). The shipped 3 was kept only because the
    -- tests/shaman_guide_state.lua pin could not move with it; that pin moves
    -- with this edit (BS-4c, one writer per file), so the value is now the
    -- sim-exact 0. The prior 3 clipped ~3 s of dot every cycle.
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,
    guide_flameshock_refresh = 0,
    -- The TBC APL's "Filler Shock" choice (the Shocks group picks ONE filler: the
    -- valueVariables default is Earth Shock 25454 r8, the ALTERNATIVE is Frost Shock
    -- 25464 r5 - wowsims/tbc-new ui/specs/shaman/enhancement/apls/default.apl.json
    -- i=6 group Shocks rows 2-3). The class reads this key and states the choice to
    -- the frozen engine's `filler_shock` input (classes/shaman.lua's gather).
    -- DEFAULT: "earth" - the APL's own default, so a fresh profile behaves exactly
    -- as before (the Earth Shock filler, no Frost Shock prompt). NIL-SAFE: a missing
    -- or unknown value reads as the same default (the engine treats anything but the
    -- Frost Shock token as "the APL's default"), so the choice never arms the Frost
    -- Shock arm by accident.
    guide_filler_shock = "earth",

    -- Cooldown HUD: the shaman slot toggles (the shared hud_* keys live in
    -- ST.class_defaults; the descriptors they gate are ST.SHAMAN.HUD_SLOTS in
    -- classes/shaman.lua). Slot toggles ship on: the HUD master hud_enabled
    -- ships on in the shared defaults (owner order 2026-10-19 on-by-default
    -- package), so a fresh profile shows bars+HUD+guide together.
    hud_show_stormstrike = true,
    hud_show_flameshock = true,
    hud_show_weave = true,
    hud_show_firenova = true,
    hud_show_earthshock = true,
    hud_show_twist = true,
    -- The three maintain mirrors (bench/shaman_slots_2026-10-19.md §2, plus the
    -- Call of the Elements mirror - S-20 / U-10): the provider
    -- classes/shaman.lua ST.SHAMAN.get_hud_state reads == true (nil = off, so a nil
    -- toggle hides too). Ship false = hidden (no default-visible change), the druid
    -- Claw mirror's shape.
    hud_show_lightningshield = false,
    hud_show_searing = false,
    hud_show_coe = false,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    -- Forever Main HUD defaults = the Forever core template's slot values
    -- (v2.2.8; searing & lightningshield now ship false with the core -
    -- Class Tools / stance icon own them. AceDB fills only absent keys).
    hud_forever_show_flameshock = true,
    hud_forever_show_stormstrike = true,
    hud_forever_show_earthshock = true,
    hud_forever_show_firenova = true,
    hud_forever_show_weave = true,
    hud_forever_show_chain_lightning = true,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Forever aura-row dedupe (2026-12-15; ownership refresh 2026-12-17): the
    -- stance icon owns shield identity/count only, so the Class Tools face owns
    -- the shield DURATION on every family (it was shown nowhere on Forever).
    class_tools_hud_show_lightning_shield = true,
    -- Weapon imbue faces (MH/OH temp enchants): on by default everywhere; the
    -- weave alert producer stays as-is (center-screen persistent alarming).
    class_tools_hud_show_imbue_mh = true,
    class_tools_hud_show_imbue_oh = true,
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.SHAMAN.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Bar options
    ['**'] = ST.bar_defaults,
	mainhand = {
        enable_deadzone = true,
        bar_color_default = get_default_class_color("SHAMAN", 1),
        gcd1a_marker_mode = "phys",
        gcd1b_marker_mode = "spell",
    },
	offhand = {
        enabled = false,
        y = -142,
		bar_color_default = get_default_class_color("SHAMAN", 1),
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§5/7-8: S-T1 Twist Core, S-T2 Full Enhance + Weave, S-T3 Minimal). Curated
-- visible-slot subsets + geometry over the existing hud_* db keys only (the HUD
-- renders in HUD_SLOTS declaration order; templates never reorder). Applied by
-- the hud_template options select on explicit user pick only; nil (Custom)
-- leaves every key untouched. Gallery shortlist 2
-- (bench/weakaura_templates_2026-10-19.md): the Sabimaru SoD+Era suite (A2) is
-- the S-T1/S-T2 visual-check target; the Dora TBC suite (§D4) covers the same
-- kit. Shortlist 6/7 bar-side borrows (hand colors, Delta readout, WF shading,
-- cast-zone bracket) are out of template scope — UNCONFIRMED until in-client;
-- per-spell weave toggles already ship as weave_families. WOTLK-flagged D2/D3
-- are NOT gallery inputs.
ST.SHAMAN.HUD_TEMPLATES = {
    -- The three maintain mirrors (lightningshield/searing/coe, ship-false
    -- defaults above) ride every template explicitly OFF: the full-set promise
    -- (no stale slot on switch, exact dirty-detect) holds for all 11 slots,
    -- and no template pick surfaces upkeep icons unasked.
    twist_core = {
        label = "S-T1 Twist Core",
        slots = {
            stormstrike = true, flameshock = true, weave = false,
            firenova = false, earthshock = true, twist = true,
            lightningshield = false, searing = false, coe = false,
            trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_weave = {
        label = "S-T2 Full Enhance + Weave",
        slots = {
            stormstrike = true, flameshock = true, weave = true,
            firenova = true, earthshock = true, twist = true,
            lightningshield = false, searing = false, coe = false,
            trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "S-T3 Minimal",
        slots = {
            stormstrike = true, flameshock = true, weave = false,
            firenova = false, earthshock = false, twist = false,
            lightningshield = false, searing = false, coe = false,
            trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.SHAMAN.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            flameshock = true, stormstrike = true, earthshock = true, firenova = true,
            weave = true, trinket1 = false, trinket2 = false, chain_lightning = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            flameshock = true, stormstrike = true, earthshock = true, firenova = true,
            weave = true, trinket1 = true, trinket2 = true, chain_lightning = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            flameshock = true, stormstrike = true, earthshock = true, firenova = true,
            weave = true, trinket1 = false, trinket2 = false, chain_lightning = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

------------------------------------------------------------------------------------
-- WARLOCK
------------------------------------------------------------------------------------
ST.WARLOCK.defaults = {
    class_enabled = false,
    -- Bar options
    ['**'] = ST.bar_defaults,
    mainhand = {
        y = -142,
        enabled = false,
        bar_color_default = get_default_class_color("WARLOCK", 1),
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",

    },
    ranged = {
		bar_y_offset = -102,
        bar_color_default = get_default_class_color("WARLOCK", 1),
        gcd1a_marker_mode = "spell",
        gcd1b_marker_mode = "spell",
    }
}

------------------------------------------------------------------------------------
-- WARRIOR
------------------------------------------------------------------------------------
ST.WARRIOR.defaults = {
    -- Class-level options
    warrior_spec = "auto",
    enable_hs_color = true,
    hs_color = {130, 7, 9, 1.0},
    enable_cleave_color = true,
    cleave_color = {64, 130, 7, 1.0},
    insufficient_rage_color = {140, 140, 140, 1.0},

    use_bloodsurge_glow = true,
    bloodsurge_glow_color = {227, 57, 74, 1.0},
    bloodsurge_glow_nlines = 12,
    bloodsurge_glow_freq = 0.1,
    bloodsurge_glow_line_length = 12,

    -- Warrior trackers (reference SuperSwingTimer_ClassMods.lua warrior block 1689-3333):
    -- the Shield Block bar, the Slam cast bar, the Overpower proc flash and the Deep
    -- Wounds / Sunder Armor / Rend / Thunder Clap / Demo Shout target debuff bars. All
    -- default on - except those five debuff bars on WoW FOREVER (aura row owns them).
    -- Colours are 0-255 RGB + 0-1 alpha like the other class colours
    -- (converted through the same convert_color path); the fills mirror the reference's
    -- (ClassMods.lua:2273, 2413, 2565, 2705, 2844 and the shieldBlockBar colour,
    -- Constants.lua:1006).
    show_warrior_deep_wounds_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_deep_wounds_bar_color = {179, 38, 38, 0.90},
    show_warrior_sunder_armor_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_sunder_armor_bar_color = {140, 89, 38, 0.90},
    show_warrior_rend_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_rend_bar_color = {217, 38, 26, 0.90},
    show_warrior_thunder_clap_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_thunder_clap_bar_color = {89, 140, 191, 0.90},
    show_warrior_demo_shout_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_demo_shout_bar_color = {166, 128, 77, 0.90},
    -- Shield Block: the Forever aura buff row owns its duration, so the
    -- internal bar ships off on Forever only (classic keeps it on).
    show_warrior_shield_block_bar = not FOREVER_DEDUPED_BARS_OFF,
    warrior_shield_block_bar_color = {51, 140, 255, 0.90},
    show_warrior_slam_cast_bar = true,
    show_warrior_overpower_flash = true,
    show_warrior_rampage_badge = true,

    -- Nil-off keys (no entry ships: nil stays off, read with ~= true in
    -- classes/warrior.lua like the bank cue): show_warrior_bank_cue,
    -- show_warrior_battle_shout_badge, show_warrior_desync_alert (W1 desync
    -- spark) and show_warrior_commanding_suppression (W2 Commanding coverage -
    -- suppresses the Battle Shout badge while covered).

    -- Next Action Guide (the shared nextaction_ui frame driven by ST.WARRIOR.guide in
    -- classes/warrior.lua; the decision model is the pure warrior_guide.lua). Default
    -- ON (owner order 2026-10-19 on-by-default package: a fresh profile shows
    -- bars+HUD+guide). Nil-safe: nextaction_ui.should_show hides on == false,
    -- so nil reads as on, matching true. Key names match the paladin's so the shared frame reads them
    -- unchanged; guide_execute_pct is the warrior-only Execute-range threshold.
    -- Sim-exact 20 (bench/warrior_rotation_audit_2026-10-19.md §2 M4: Era
    -- isExecutePhase E20 on both APLs; TBC execute.go E20-only; SoD E20 or
    -- Sudden-Death aura; Forever Victory Rush is Victorious-gated, not a
    -- threshold — the shipped 20 is the sim value on every client with an
    -- Execute phase). HS floors (Era 40 / TBC 40, Forever 40-gated) already
    -- live engine-side (classes/warrior.lua hs_rage_floor feeds + the TBC HS
    -- ranks 29707/30324 in hs_ids); no floor default ships here by design.
    nextaction_enabled = true,
    nextaction_locked = true,
    nextaction_visibility_key = "in_combat",
    nextaction_icon_size = 45,
    nextaction_x = 127,
    nextaction_y = -65,
    guide_execute_pct = 20,

    -- Nil-off key: guide_forever_rend_upkeep (no entry ships - nil stays off).
    -- The Forever Rend upkeep toggle (W-15; bench/class_features_drills_2026-10-19.md:292
    -- "Rend upkeep (SoD 11574 + rune 412507; Forever 11574 toggle <= 3 s)"; the
    -- Forever APL's Rend-weave group is toggle-gated). The PURE rule is live
    -- (warrior_guide.lua's should_maintain_rend_outside_arms with
    -- REND_REFRESH_DEFAULT = 3, wired into rule R), but the provider feeds
    -- rend_upkeep_enabled only on SoD with the Blood Frenzy rune known, so the
    -- rule is dormant on the Forever client.
    -- The widget lives on the warrior panel (option_tables.lua); the read that
    -- carries the key into the guide inputs is the FILED line
    -- (classes/warrior.lua:3049-3053 - the warrior lane's file). OFF by default:
    -- the rule has never run on Forever, so arming it is the player's deliberate
    -- choice, not a fresh profile's default (and no operator order gates a new
    -- prompt on that family). The key is read as == true, so nil and false both
    -- leave the rule dormant.

    hide_in_tank_spec = false,
    hide_in_arms_spec = false,

    -- Cooldown HUD: the warrior slot toggles (the shared hud_* keys live in
    -- ST.class_defaults; the descriptors they gate are ST.WARRIOR.HUD_SLOTS in
    -- classes/warrior.lua). The union of the family sets ships on (cleave is
    -- the non-TBC slot, bt/ww the TBC ones, rend/ms/bladestorm the arms set,
    -- raging_blow the SoD set, hamstring the base/Forever slot and sunder the
    -- Forever upkeep slot): the HUD
    -- master hud_enabled ships
    -- on in the shared defaults (owner order 2026-10-19 on-by-default package),
    -- so a fresh profile shows bars+HUD+guide together.
    hud_show_op = true,
    hud_show_execute = true,
    hud_show_slam = true,
    hud_show_cleave = true,
    hud_show_bt = true,
    hud_show_ww = true,
    hud_show_rend = true,
    hud_show_ms = true,
    hud_show_bladestorm = true,
    hud_show_raging_blow = true,
    hud_show_hamstring = true,
    -- Sunder upkeep slot (the HUD mirror: the TBC row classes/warrior.lua:3291-3293
    -- and the Forever row :3280-3282). Ships OFF - the druid-Claw shape (the
    -- provider hides the mirror unless hud_show_sunder reads exactly true, so
    -- false and nil both hide): the mirror ships (one click to enable) and a
    -- fresh profile's HUD row is unchanged. The W-T2 template still turns it on
    -- on an explicit pick.
    hud_show_sunder = false,
    hud_show_trinket1 = true,
    hud_show_trinket2 = true,
    -- Forever Main HUD de-bloat: offloaded to Utility HUD / Class Tools HUD.
    -- Heroic Strike joins them: it has no cooldown to track (a next-swing
    -- queue, off the GCD - its HUD provider could only borrow the GCD swipe),
    -- and the queued state already rides the mainhand bar colour + the guide.
    -- Existing profiles never saved this key, so the new default fills false;
    -- a profile that toggled the icon on keeps its explicit choice.
    hud_forever_show_rend = true,
    hud_forever_show_op = true,
    hud_forever_show_ms = true,
    hud_forever_show_bt = true,
    hud_forever_show_ww = true,
    hud_forever_show_execute = true,
    hud_forever_show_slam = true,
    hud_forever_show_revenge = true,
    hud_forever_show_shield_slam = true,
    hud_forever_show_shield_block = true,
    hud_forever_show_hamstring = true,
    hud_forever_show_cleave = true,
    hud_forever_show_spearing_strike = true,
    hud_forever_show_hs = false,
    hud_forever_show_sunder = false,
    hud_forever_show_demo_shout = false,
    hud_forever_show_thunder_clap = false,
    hud_forever_show_trinket1 = false,
    hud_forever_show_trinket2 = false,
    -- Forever aura-row dedupe (2026-12-15; ownership refresh 2026-12-17): the
    -- native debuff row owns Demo Shout / Thunder Clap / Sunder durations, so
    -- those Class Tools faces ship off on Forever. Battle Shout is a long
    -- maintain (operator call 2026-12-17), so Class Tools owns it on EVERY
    -- family and the aura buff row no longer carries it. EA (any-source) /
    -- Commanding / Oath are unique faces and stay on everywhere.
    class_tools_hud_show_battle_shout = true,
    class_tools_hud_show_demo_shout = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_thunder_clap = not FOREVER_DEDUPED_BARS_OFF,
    class_tools_hud_show_sunder = not FOREVER_DEDUPED_BARS_OFF,
    -- Layout template selection (bench/hud_templates_2026-10-19.md §7): nil =
    -- Custom (current behavior, zero default-visible change). The curated sets
    -- live in ST.WARRIOR.HUD_TEMPLATES below; the options select applies one on
    -- explicit user pick only.
    hud_template = nil,

    -- Bar options
    ['**'] = ST.bar_defaults,
	mainhand = {
        enable_deadzone = true,
        bar_color_default = get_default_class_color("WARRIOR", 1),
    },
	offhand = {
        enabled = false,
        y = -142,
		bar_color_default = get_default_class_color("WARRIOR", 1),
        show_gcd_underlay = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
	ranged = {
        enabled = true,
        show_behaviour = "conditional",
        show_condition = "either",
        require_in_range = false,
		bar_height = 5, -- thin ranged-auto strip (operator order 2026-12-17; was disabled at 15 px)
        -- ABOVE the melee row, never below it (operator order 2026-10-28: "ranged bar
        -- shouldnt be below mh/oh bar because thats where power bar should be for each
        -- class"). The slot under the bottom-most melee row belongs to power_bar.lua;
        -- the shipped -166 put the ranged hand exactly there. -98 clears the mainhand
        -- row (y -120, 20 px) by ~4 px, the same order the hunter ships (ranged above
        -- MH/OH). A FRESH profile starts here; an existing profile is moved once by the
        -- runtime rule in bars.lua (ST:migrate_ranged_placement). That rule is FORCED -
        -- operator: "it should stay with the rest, aka the new way" - so a dragged or
        -- scaled row is re-placed once into this layout too, then latched at
        -- RANGED_PLACEMENT_VERSION; a drag made AFTER that pass is preserved.
        y = -98,
		bar_color_default = get_default_class_color("WARRIOR", 1),
		font_size = 10,
        show_gcd_underlay = false,
        show_gcd_markers = false,
        gcd1a_marker_enabled = false,
        gcd1b_marker_enabled = false,
	},
}

-- Ready-made Cooldown HUD layout templates (bench/hud_templates_2026-10-19.md
-- §§2/7-8: W-T1 Fury Core, W-T2 Full + Trinkets, W-T3 Arms / SoD). Curated
-- visible-slot subsets + geometry over the existing hud_* db keys only (the HUD
-- renders in HUD_SLOTS declaration order; templates never reorder). Applied by
-- the hud_template options select on explicit user pick only; nil (Custom)
-- leaves every key untouched. W-T3 is PROVISIONAL (design §2): the arms set
-- (op/execute/rend/ms/bladestorm) and the SoD set
-- (execute/slam/ww/raging_blow) are family-conditional in
-- classes/warrior.lua resolve_guide_slots, which a static template cannot
-- branch on — so W-T3 ships their union + trinkets until the in-flight
-- warrior-followups lane wires the arms/SoD toggles. Sunder rides the union
-- (bench/warrior_styles_2026-10-19.md shortlist #2: W-T2 is family-full):
-- on in Full, off in the Fury/Arms cores (not their kits). Gallery shortlist 4/5
-- (bench/weakaura_templates_2026-10-19.md): W-T1 copy names the yellow/green
-- queue-color reads (B1 — already shipped as the HS tint); Minimal cites the
-- minimalist-bars precedent (in-client only).
ST.WARRIOR.HUD_TEMPLATES = {
    fury_core = {
        label = "W-T1 Fury Core",
        slots = {
            op = true, execute = true, slam = false, cleave = false,
            bt = true, ww = true, rend = false, ms = false, bladestorm = false,
            raging_blow = false, hamstring = false, sunder = false,
            trinket1 = false, trinket2 = false,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full_trinkets = {
        label = "W-T2 Full + Trinkets",
        slots = {
            op = true, execute = true, slam = true, cleave = true,
            bt = true, ww = true, rend = true, ms = true, bladestorm = true,
            raging_blow = true, hamstring = true, sunder = true,
            trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    arms_sod = {
        label = "W-T3 Arms / SoD (provisional)",
        slots = {
            op = true, execute = true, slam = true, cleave = false,
            bt = false, ww = true, rend = true, ms = true, bladestorm = true,
            raging_blow = true, hamstring = false, sunder = false,
            trinket1 = true, trinket2 = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

-- Forever presets (v2.2.3). The classic templates above name classic-only spells
-- (Kill Command, Cold Blood, Bestial Wrath...), so the Forever client ships its own three,
-- keyed on the icons its HUD actually draws - forever_guide.get_hud_slots is that one
-- authority. Every template lists EVERY Forever key with an explicit true/false, so
-- switching one hides the rest instead of leaving a stale slot on:
--   core    = the slots the Forever evaluator can actually emit (every action it can
--             return maps to one of these; 0 dead actions, pinned by
--             tests/forever_hud_templates_state.lua)
--   full    = every Forever slot, both trinkets included
--   minimal = the first five core slots in the HUD's own declaration order
ST.WARRIOR.HUD_TEMPLATES_FOREVER = {
    core = {
        label = "Forever Core",
        slots = {
            hs = false, rend = true, op = true, ms = true, bt = true,
            ww = true, execute = true, slam = true, sunder = false, thunder_clap = false,
            demo_shout = false, revenge = true, shield_slam = true, shield_block = true,
            hamstring = true, cleave = true,
            trinket1 = false, trinket2 = false, spearing_strike = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
    full = {
        label = "Forever Full + Trinkets",
        slots = {
            hs = true, rend = true, op = true, ms = true, bt = true, ww = true,
            execute = true, slam = true, sunder = true, thunder_clap = true, demo_shout = true,
            revenge = true, shield_slam = true, shield_block = true,
            hamstring = true, cleave = true,
            trinket1 = true, trinket2 = true, spearing_strike = true,
        },
        hud_icon_size = 36, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = true,
    },
    minimal = {
        label = "Forever Minimal",
        slots = {
            hs = false, rend = true, op = true, ms = true, bt = true,
            ww = true, execute = false, slam = false, sunder = false, thunder_clap = false,
            demo_shout = false, revenge = false, shield_slam = false, shield_block = false,
            hamstring = false, cleave = false,
            trinket1 = false, trinket2 = false, spearing_strike = false,
        },
        hud_icon_size = 28, hud_spacing = 2,
        hud_orientation = "horizontal", hud_match_bar_width = false,
    },
}

--=========================================================================================
-- Practice progression + stats (practice_progress.lua / practice_stats.lua)
--=========================================================================================
-- The saved shape of SwedgeTimerDB.profile.practice (spec §6 "Persistence": the
-- progress/stat state of the practice minigame). The two pure modules own the value
-- semantics and the load-time validation/repair path
-- (st.practice_progress.migrate / .validate); this table is the AceDB DEFAULT for
-- the key, so a fresh profile starts from a valid, fully-shaped practice state
-- instead of an absent one.
--
-- Nil-safe by construction: every leaf is a concrete value, never nil, so a reader
-- never has to guess a missing field. The table is READ-ONLY in practice - the hook
-- lane (design spec §7 step 2) REPLACES the profile key with the repaired blob
-- (db.profile.practice = st.practice_progress.migrate(db.profile.practice)), so the
-- default is never mutated in place.
--
-- The per-class scopes are created on demand by the pure modules (a class only gets
-- a scope once it is played), so the defaults carry empty maps rather than one
-- entry per class.
--
-- NOTE: adding this to the AceDB defaults is the hook lane's step - config.lua owns
-- ST.defaults and is outside the foundation lane's scope.
ST.PRACTICE_DEFAULTS = {
    schema_version = 1,
    progress = {
        version = 1,
        classes = {},
        global = {
            daily_streak = 0,
            unlocks = {},
        },
    },
    stats = {
        version = 1,
        classes = {},
        global = {
            runs = 0,
            attempts = 0,
            hits = 0,
            misses = 0,
            points = 0,
            best_session_score = 0,
            best_s_streak = 0,
            s_run = 0,
            time_active_seconds = 0,
            drills = {},
            recent = {},
            history = {},
        },
    },
}

--=========================================================================================
-- Per-class default readers (consumed by the options getters)
--=========================================================================================
-- The options getters must answer what a FRESH profile would get from these defaults,
-- including when the saved key is nil (a profile written before the key had a per-class
-- default). Deriving the answer from the class's own defaults table keeps one source of
-- truth: this reader can never drift from the shipped default blocks above.
--
-- Takes the class TOKEN ("HUNTER", not "Hunter") - the token main.lua keeps in
-- ST.player_class (UnitClass's second return, main.lua:392).
function ST.weave_range_default_enabled(class_token)
    local class = type(class_token) == "string" and ST[string.upper(class_token)] or nil
    local defaults = type(class) == "table" and class.defaults or nil
    return type(defaults) == "table" and defaults.weave_range_enabled == true
end

--=========================================================================================
-- End, if debug verify module was read.
--=========================================================================================
if st.debug then st.utils.print_msg('-- Parsed config_presets.lua module correctly') end