------------------------------------------------------------------------------------
-- Module for all swing timer bar/widget code.
--
-- Contains:
--   - The function to initialise all the frames on addon load
--   - configuration functions that are used on init/setting change
--   - UIHANDLER objects to handle drag/drop etc behaviour
--   - OnUpdate scripts to handle the limited number of things that are
--      best done on a per-frame basis.
--   - functions to manipulate the widgets in predefined ways
------------------------------------------------------------------------------------
local addon_name, st = ...
-- Chat output policy: st.utils.print_msg (utils.lua) is the addon's single chat path,
-- and every message in this file names it explicitly. There is deliberately no local
-- alias for the client's raw global print here: a bare call to it would bypass the
-- addon's chat path, so the identifier is kept out of the file on purpose.
local LSM = LibStub("LibSharedMedia-3.0")
---@class LibCustomGlow
---@field PixelGlow_Start fun(frame: any, color?: table, N?: number, frequency?: number, length?: number, th?: number, xOffset?: number, yOffset?: number, border?: boolean, key?: any, frameLevel?: number)
---@field PixelGlow_Stop fun(frame: any, key?: any)
---@type LibCustomGlow
local LCG = LibStub("LibCustomGlow-1.0")
local floor = math.floor
local max = math.max
local format = string.format
local ST = LibStub("AceAddon-3.0"):GetAddon(addon_name)
local LWIN = LibStub("LibWindow-1.1")

-- A statusbar texture fetch must never leave a bar textureless. LibSharedMedia's
-- Fetch legitimately returns nil (the key is not in the registry - a registration
-- that failed on this client - or the registered path is empty), and a nil texture
-- is an INVISIBLE bar. The chain degrades instead of giving up: the requested key ->
-- the shipped fallback key ("Minimalist", registered in main.lua) -> the client's own
-- white pixel. The fetch is pcall-guarded too, so a throwing media library cannot
-- abort the configuration pass and leave the bar without a texture.
local FALLBACK_STATUSBAR_KEY = "Minimalist"
local CLIENT_WHITE_PIXEL = "Interface\\Buttons\\WHITE8X8"

---@param key string
local function fetch_statusbar_texture(key)
    local ok, texture = pcall(LSM.Fetch, LSM, 'statusbar', key)
    if not ok or texture == nil then
        local ok_fallback, fallback = pcall(LSM.Fetch, LSM, 'statusbar', FALLBACK_STATUSBAR_KEY)
        if ok_fallback and fallback ~= nil then
            texture = fallback
        else
            texture = CLIENT_WHITE_PIXEL
        end
    end
    return texture --[[@as string]]
end

-- Shared flash-colour fallback (was a fresh table per flash frame at both
-- call sites; hoisted 2026-12-17 - convert_color never mutates it).
local FLASH_COLOR_DEFAULT = { 255, 255, 255, 0.6 }

-- Initialize hand tables
ST.mainhand = {}
ST.offhand = {}
ST.ranged = {}

--=========================================================================================
-- Intialisation func (called once relevant libs are loaded once per hand)
--=========================================================================================
---@param hand string
function ST:init_visuals_template(hand)
    -- Get the relevant db table.
    local db = self:get_hand_table(hand)

    -- Initialize GCD state table if not already present.
    if not self.gcd then
        self.gcd = {
            expires = 0,
            gcd1_phys_time_before_swing = 0,
            gcd1_spell_time_before_swing = 0,
        }
    end

    -- Initialize form tracking field if not already present.
    if self.is_cat_or_bear == nil then
        self.is_cat_or_bear = false
    end

    -- Make the anchor frame, which is the top-level parent of the bar
    -- visual frames in our addon, and set its initial size/position properties.
	local anchor_frame = CreateFrame(
		"Frame",
        addon_name .. "_" .. hand .. "_" .. "AnchorFrame",
        UIParent
	)
    self[hand].anchor_frame = anchor_frame

    -- Configure drag and drop handlers with LibWindow, adding a callback
    -- to the config menu to let the panel know the coords have changed.
    LWIN.RegisterConfig(anchor_frame, db)
    anchor_frame:RegisterForDrag("LeftButton")
    anchor_frame:SetScript("OnDragStart", function()
            LWIN.OnDragStart(anchor_frame)
        end
    )
    anchor_frame:SetScript("OnDragStop", function()
            LWIN.OnDragStop(anchor_frame)
            local ACR = LibStub("AceConfigRegistry-3.0")
            ACR:NotifyChange(self.options_table_name)
        end
    )

    -- Make a frame, also the size of the anchor, that will receive
    -- calls to show and hide the bar, so other addons like WeakAuras
    -- can anchor to this frame and respect show/hide but not our bar's
    -- dim settings.
    local hiding_anchor_frame = CreateFrame(
        "Frame",
        addon_name .. "_" .. hand .. "_" .. "HidingAnchorFrame",
        anchor_frame
    )
    anchor_frame.hiding_anchor_frame = hiding_anchor_frame

    -- Make a frame to house the bar components in full.
    -- This frame has to inherit from BackdropTemplate.
    local bar_frame = CreateFrame(
        "Frame",
        addon_name .. "_" .. hand .. "_" .. "TimerFrame",
        anchor_frame,
        "BackdropTemplate"
    )
    anchor_frame.bar_frame = bar_frame

    -- Now make a frame to house the progress bar components
    local visuals_frame = CreateFrame(
        "Frame",
        nil,
        bar_frame
    )
    bar_frame.visuals_frame = visuals_frame

    -- Create the swing timer bar texture
    visuals_frame.bar = visuals_frame:CreateTexture(nil, "ARTWORK")
    visuals_frame.bar:SetPoint("TOPLEFT", 0, 0)

    -- Create the GCD timer bar
    visuals_frame.gcd_bar = visuals_frame:CreateTexture(nil, "ARTWORK")
    visuals_frame.gcd_bar:Hide()

    -- v2.2.2 (operator 2026-11-16, option b): on the RANGED swing bar only, a real Cooldown
    -- frame is the sanctioned sink for WoW Forever's opaque GCD duration object. While the
    -- client hides numeric cooldown timing in a restricted state, main.lua's LGC object
    -- channel carries gcd_object; that handle goes straight into the native sink and no
    -- number is ever read from it. The frame is inert on every classic-line client (no
    -- object ever arrives there) and the numeric gcd_bar below stays the legacy path.
    if hand == "ranged" then
        local gcd_cd = CreateFrame("Cooldown", nil, visuals_frame, "CooldownFrameTemplate")
        if type(gcd_cd.SetAllPoints) == "function" then
            gcd_cd:SetAllPoints(visuals_frame)
        end
        if gcd_cd.SetHideCountdownNumbers then
            gcd_cd:SetHideCountdownNumbers(true)
        end
        -- External countdown addons (OmniCC/ElvUI/Tukui) must not draw over the native swipe.
        gcd_cd.noCooldownCount = true
        gcd_cd.noOCC = true
        gcd_cd.hideText = true
        visuals_frame.gcd_cooldown = gcd_cd
        gcd_cd:Hide()
    end

    -- Create the deadzone bar
    visuals_frame.deadzone = visuals_frame:CreateTexture(nil, "ARTWORK")

    -- Create the spark texture (visual brainstorm item 1)
    visuals_frame.spark = visuals_frame:CreateTexture(nil, "OVERLAY")
    -- Operator order 2026-12-10: plain white slice, not the casting-bar glow.
    visuals_frame.spark:SetTexture("Interface\\Buttons\\WHITE8X8")
    if visuals_frame.spark.SetBlendMode then
        visuals_frame.spark:SetBlendMode("ADD")
    end
    visuals_frame.spark:Hide()

    -- Create the completion flash overlay (visual brainstorm item 2)
    visuals_frame.flash = visuals_frame:CreateTexture(nil, "OVERLAY")
    visuals_frame.flash:SetAllPoints(visuals_frame)
    if visuals_frame.flash.SetColorTexture then
        visuals_frame.flash:SetColorTexture(1, 1, 1, 1)
    else
        visuals_frame.flash:SetTexture("Interface\\Buttons\\WHITE8X8")
        visuals_frame.flash:SetVertexColor(1, 1, 1, 1)
    end
    if visuals_frame.flash.SetBlendMode then
        visuals_frame.flash:SetBlendMode("ADD")
    end
    visuals_frame.flash:Hide()

    -- Create the attack speed/swing timer texts and init them
    visuals_frame.left_text = visuals_frame:CreateFontString(nil, "OVERLAY")
    visuals_frame.center_text = visuals_frame:CreateFontString(nil, "OVERLAY")
    visuals_frame.right_text = visuals_frame:CreateFontString(nil, "OVERLAY")
    -- v2.3.0 text pass: guarded 1px black shadow fallback for outline=none
    -- users (matches the HUD/cast/power/aura text shadow language).
    for _, text in ipairs({ visuals_frame.left_text, visuals_frame.center_text, visuals_frame.right_text }) do
        if type(text.SetShadowColor) == "function" then
            pcall(text.SetShadowColor, text, 0, 0, 0, 1)
        end
        if type(text.SetShadowOffset) == "function" then
            pcall(text.SetShadowOffset, text, 1, -1)
        end
    end

    -- Create the line markers
    visuals_frame.gcd1a_marker = visuals_frame:CreateLine()
    visuals_frame.gcd1b_marker = visuals_frame:CreateLine()

    self:configure_frame_strata(hand)
    self:configure_draw_layers(hand)
    self:configure_bar_size_and_positions(hand)
    self:configure_bar_outline(hand)
    self:configure_bar_appearances(hand)
    self:configure_deadzone(hand)
    self:set_deadzone_width(hand)
    self:configure_texts(hand)
    self:configure_gcd_markers(hand)

end

--=========================================================================================
-- HU-22 lazy bars: a swing hand's frames exist only when the bar is enabled AND the
-- hand is in use. Frames are built once through ST:ensure_bar(hand) and never
-- destroyed (unequip / switch-off hides through the existing visibility paths, which
-- live in main.lua and already treat a disabled bar as hidden). Until the build
-- points land (init / equip / option-on, owned by the engine lane's main.lua
-- half), every getter and per-hand consumer below treats "not built" exactly like
-- a disabled bar: no show, no update, no text, no error.
--=========================================================================================
---@param hand string
function ST:bar_is_built(hand)
    -- Built-state is the full frame chain (never the option/weapon gate, which
    -- ensure_bar owns): init-built hands read true, a hand whose frames were
    -- never created reads false, and no caller can nil-index through it. The
    -- visuals frame is the read because it is what every per-hand consumer
    -- touches - an anchor without its children still reads unbuilt.
    return self:get_visuals_frame(hand) ~= nil
end

---@param hand string
function ST:ensure_bar(hand)
    -- One idempotent constructor for a hand's frames. The gate is exactly
    -- db.enabled AND (mainhand OR has_weapon); mainhand.has_weapon is
    -- permanently true (main.lua), so the mainhand gate reduces to db.enabled.
    -- A second call builds nothing; a gated-off call builds nothing and
    -- reports false so the caller skips the rest of the per-hand init.
    if self:bar_is_built(hand) then
        return true
    end
    local ok, db = pcall(self.get_hand_table, self, hand)
    if not ok or type(db) ~= "table" or not db.enabled then
        return false
    end
    if hand ~= "mainhand" then
        local state = self[hand]
        if type(state) ~= "table" or not state.has_weapon then
            return false
        end
    end
    self:init_visuals_template(hand)
    self:set_bar_texts(hand)
    return true
end

------------------------------------------------------------------------------------
-- Bar configuration functions (called on frame inits and setting changes)
-- These all operate on a given hand.
------------------------------------------------------------------------------------
---@param hand string
function ST:configure_draw_layers(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- Sets the draw layers within the visuals frame for the swing timer
    -- bar sub-components.
    local f = self:get_visuals_frame(hand)
    if not f then return end
    if f.gcd_bar then f.gcd_bar:SetDrawLayer("ARTWORK", -2) end
    if f.deadzone then f.deadzone:SetDrawLayer("ARTWORK", -1) end
    if f.gcd1a_marker then f.gcd1a_marker:SetDrawLayer("OVERLAY", -1) end
    if f.gcd1b_marker then f.gcd1b_marker:SetDrawLayer("OVERLAY", -1) end
end

-- width_override / height_override are for per-hand layout policies that must resize a
-- hand without writing its saved bar_width/bar_height (the hunter melee stack: the MH/OH
-- bars follow the ranged bar's width). They change only this pass's geometry; the saved
-- keys are the authority again on the next call without an override, which is exactly how
-- the stack toggle restores the user's own size.
--
-- Offhand size invariant (operator order 2026-10-28: "off hand should be same size as
-- mh", for every class): the offhand is the same bar one hand later, so its rendered
-- width and height are the MAINHAND's on every pass - not its own saved keys. A profile
-- saved before this rule (or an offhand key left at an old default) can therefore never
-- leave the two hands different sizes. An explicit override still wins for that pass,
-- because a layout policy (the hunter stack) owns the whole row while it applies.
--
-- Melee pair height (operator order 2026-10-28: "off hand should always be same width as
-- main hand. maybe have it so u can adjust the height for both"): ONE class-level key,
-- `melee_bar_height` (documented in config_presets.lua as a comment because nil is its
-- shipped value - AceDB stores no default for it). While it is a positive number BOTH
-- melee hands render at exactly that height, which makes the offhand-follows-mainhand
-- rule trivially true for the pair; nil, false or any non-positive value keeps the
-- shipped behaviour (each hand's own bar_height, offhand following the mainhand's
-- effective height). The ranged hand is never part of the pair, and an explicit per-pass
-- height override still wins (a layout policy owns the whole row while it applies).
function ST:melee_pair_height()
    local class_db = self:get_class_table()
    if type(class_db) ~= "table" then
        return nil
    end
    -- rawget, NOT a plain read: AceDB gives every class row a '**' metatable whose __index
    -- CREATES a defaults-filled sub-table and rawsets it for any missing key
    -- (Libs/AceDB-3.0/AceDB-3.0.lua:88-107). A plain read here would persist a junk
    -- melee_bar_height table in SavedVariables on the first layout pass.
    -- tonumber() reads false (the "use each hand's own height" reset in the options) and
    -- any junk as nil, so the nil-safe gate is one comparison.
    local height = tonumber(rawget(class_db, "melee_bar_height"))
    if height == nil or height <= 0 then
        return nil
    end
    return height
end

---@param hand string
---@param width_override? number
---@param height_override? number
---@return number?, number?
function ST:hand_bar_size(hand, width_override, height_override)
    local db = self:get_hand_table(hand)
    if type(db) ~= "table" then
        return nil, nil
    end
    local width_override_on = type(width_override) == "number" and width_override > 0
    local height_override_on = type(height_override) == "number" and height_override > 0
    -- The melee pair height is authoritative for the two melee hands only.
    local pair_height = nil
    if hand == "mainhand" or hand == "offhand" then
        pair_height = self:melee_pair_height()
    end
    local bar_width = width_override_on and width_override or db.bar_width
    local bar_height = height_override_on and height_override or pair_height or db.bar_height
    if hand == "offhand" then
        local mainhand = self:get_hand_table("mainhand")
        if type(mainhand) == "table" then
            if not width_override_on and type(mainhand.bar_width) == "number" then
                bar_width = mainhand.bar_width
            end
            if not height_override_on then
                -- The mainhand's EFFECTIVE height: the pair height when set, else its own
                -- saved key. Reading the raw key here would silently undo the pair.
                bar_height = pair_height
                    or ((type(mainhand.bar_height) == "number") and mainhand.bar_height or bar_height)
            end
        end
    end
    return bar_width, bar_height
end

--=========================================================================================
-- Ranged row placement policy (operator order 2026-10-28; brief ranged-forced)
--
-- The slot directly below the bottom-most melee row belongs to the POWER BAR
-- (power_bar.lua: "ranged bar shouldnt be below mh/oh bar because thats where power bar
-- should be for each class"). The ranged hand is a separate widget and must never sit in
-- that row. A FRESH profile ships above the melee stack, but AceDB never rewrites a saved
-- key: a profile created before that default move (or one whose row the user dragged or
-- scaled) keeps a legacy row. The operator's ruling of 2026-10-28 closes that: the ranged
-- bar "should stay with the rest, aka the new way" - a legacy saved position does not win.
--
-- The rule (ST:migrate_ranged_placement, called once from main.lua's OnInitialize before
-- any frame or options table exists) therefore NORMALISES the ranged row to the new
-- layout for EVERY class that owns a ranged hand:
--   * the anchor becomes x = 0, point = CENTER, scale = 1 (the shipped LibWindow anchor),
--     so a legacy drag and a legacy scale are replaced, not preserved;
--   * y becomes the class's shipped ranged row when that row clears the melee stack and
--     the power slot by RANGED_PLACEMENT_GAP, else the lowest integer y that clears them -
--     the same row a fresh profile gets, so a migrated row never lands between two
--     layouts;
--   * the band is read from the melee rows' own SAVED geometry (melee_reserved_band),
--     including a dragged anchor point or a scale, so a profile whose melee row was
--     dragged still gets the ranged row above the stack instead of being skipped;
--   * the row is written only while it is not already exactly the target row, so a fresh
--     profile is never touched (AceDB's own defaults already ARE the new layout) and
--     nothing is rewritten after the first pass;
--   * a per-class profile latch, stored as the rule's VERSION, makes it a once-per-profile
--     pass: no per-tick work, no geometry hopping, at most one notice per class per
--     session, and a drag made AFTER the pass is never fought.
-- The version matters: the first, weaker pass (version 1, stored as `true`) skipped a
-- dragged/scaled row, so a profile that already ran it is evaluated exactly once more
-- under this ruling and then latched at the current version - otherwise the operator's own
-- profile would keep its legacy row forever.
--=========================================================================================
-- Latch, per profile (the appearance migration's shape: config.lua owns that precedent).
ST.RANGED_PLACEMENT_FLAG = "ranged_placement_213"
-- The placement rule's own version. 1 was the first pass (shipped-default rows only, a
-- drag won); 2 is this forced pass. Any other stored value - including the `true` the
-- first pass wrote - is evaluated exactly once more, then latched here.
ST.RANGED_PLACEMENT_VERSION = 2
-- The shipped LibWindow anchor of an untouched row (ST.bar_defaults in config_presets.lua).
ST.SHIPPED_HAND_X = 0
ST.SHIPPED_HAND_POINT = "CENTER"
ST.SHIPPED_HAND_SCALE = 1
-- Clearance kept between the ranged row and the band it must not enter (px).
ST.RANGED_PLACEMENT_GAP = 2

-- One saved row's vertical extent (top, bottom) in the db's own units, read from the row's
-- LibWindow anchor. LibWindow-1.1 stores the offset of the ANCHORED EDGE from the same edge
-- of the parent (LibWindow-1.1.lua SavePosition/RestorePosition; the bar anchor frame's
-- parent is UIParent, so the stored units are UIParent units), which means a TOP row's
-- saved y IS its top edge, a BOTTOM row's saved y is its bottom edge, and every other
-- point (CENTER/LEFT/RIGHT) stores the vertical centre. The row is as tall as the hand
-- renders (hand_bar_size) times the row's scale, because LibWindow scales the anchor
-- frame - so a dragged anchor and a scaled row are read at their real size instead of
-- being refused. nil only when the row is missing or its y/height is unreadable: the
-- anchor point is never guessed, because every point LibWindow can save has a defined
-- vertical edge.
---@param hand string
function ST:saved_row_extent(hand)
    local db = self:get_hand_table(hand)
    if type(db) ~= "table" then
        return nil
    end
    local y = tonumber(db.y)
    local _, height = self:hand_bar_size(hand)
    height = tonumber(height)
    if y == nil or height == nil or height <= 0 then
        return nil
    end
    local scale = tonumber(db.scale)
    if scale == nil or scale <= 0 then
        -- LibWindow restores a missing/garbage scale with the frame's own (1 at creation).
        scale = 1
    end
    local row_height = height * (scale or 0)
    local vertical = nil
    if type(db.point) == "string" then
        vertical = db.point:match("^TOP") or db.point:match("^BOTTOM")
    end
    if vertical == "TOP" then
        return y, y - row_height
    end
    if vertical == "BOTTOM" then
        return y + row_height, y
    end
    return y + (row_height / 2), y - (row_height / 2)
end

-- The enabled-hand signature, stored beside the version latch under its own key (the
-- version latch keeps its historical numeric shape, so every pinned assertion and every
-- saved profile keeps reading the same value). It exists because shipping
-- `offhand.enabled = false` CHANGES the reserved band: the version latch alone would keep
-- a profile latched forever and the ranged row would never be re-checked against the new
-- hand set. The signature is the set of hands whose bar is switched on, in the class's
-- own hand order, joined by "+".
ST.RANGED_PLACEMENT_HANDS_FLAG = "ranged_placement_hands"

-- One hand's saved row participates in the reserved band only while its bar is switched
-- on: a disabled hand has no frames and no fill (HU-22 lazy bars), so reserving its stale
-- row would push the ranged bar above empty space. `~= false` is deliberate - a profile
-- saved before the key existed has no value there and keeps the old reserved-row reading.
---@param hand string?
function ST:hand_row_is_reserved(hand)
    if hand == nil then
        return false
    end
    ---@cast hand string
    local db = self:get_hand_table(hand)
    return type(db) == "table" and db.enabled ~= false
end

-- The enabled-MELEE-hand signature (see RANGED_PLACEMENT_HANDS_FLAG): exactly the hands
-- that feed the reserved band, so a change in the set is a change in what the ranged row
-- has to clear. The ranged hand is excluded on purpose - it is the row being placed, and
-- whether its own bar is switched on must not force a re-check. Iterates the class hand
-- set, so it needs no class name and no frame: it is safe at OnInitialize, before any
-- frame or options table exists.
function ST:ranged_placement_signature()
    local parts = {}
    for hand in self:iter_hands() do
        if hand ~= "ranged" and self:hand_row_is_reserved(hand) then
            parts[#parts + 1] = hand
        end
    end
    return table.concat(parts, "+")
end

-- Does the class render ANY melee row? A caster class ships `mainhand.enabled = false`
-- and owns no offhand, so it has no stack to clear - the ranged row is then placed by the
-- class's own shipped row alone, never refused as "unknown". Used to tell "there is no
-- melee row" apart from "a melee row exists but cannot be read".
function ST:has_reserved_melee_row()
    for hand in self:iter_hands() do
        if hand ~= "ranged" and self:hand_row_is_reserved(hand) then
            return true
        end
    end
    return false
end

-- The band the ranged row must stay out of: the melee stack (every owned hand except the
-- ranged one) plus the power-bar slot hanging under its bottom edge. Returns (top, bottom),
-- or nil when any involved row is unreadable or the class has no melee row. The extents
-- come from the rows' SAVED geometry (saved_row_extent), so a dragged or scaled melee row
-- is read at its real position and the rule still lands the ranged row above the stack.
function ST:melee_reserved_band()
    local top, bottom
    for hand in self:iter_hands() do
        if hand ~= "ranged" and self:hand_row_is_reserved(hand) then
            local row_top, row_bottom = self:saved_row_extent(hand)
            if row_top == nil or row_bottom == nil then
                return nil
            end
            if top == nil or row_top > top then
                top = row_top
            end
            if bottom == nil or row_bottom < bottom then
                bottom = row_bottom
            end
        end
    end
    if top == nil or bottom == nil then
        return nil
    end
    -- The power slot: one gap under the bottom-most melee row, at the class's own height.
    -- power_bar.lua is loaded after this file in the TOC, so the module is read at call
    -- time (a sandbox without it keeps the shipped constants). The slot is reserved even
    -- while the power bar itself is switched off: the operator's rule is about the row,
    -- and a reserved slot cannot start colliding when the bar is switched back on.
    local gap = ST.RANGED_PLACEMENT_GAP
    local power_height = 14
    ---@type table?
    local pb = rawget(st, "power_bar")
    if type(pb) == "table" then
        if tonumber(pb.GAP) ~= nil then
            gap = tonumber(pb.GAP)
        end
        if type(pb.height_for) == "function" then
            local ok, height = pcall(pb.height_for, self:get_class_table())
            if ok and tonumber(height) ~= nil then
                power_height = tonumber(height)
            end
        end
    end
    return top, bottom - (gap or 0) - (power_height or 0)
end

-- Does a row (top, bottom) intersect a band (band_top, band_bottom)? Touching edges do not
-- intersect; only a real overlap counts, so a row parked exactly one gap away is left alone.
---@param row_top number?
---@param row_bottom number?
---@param band_top number?
---@param band_bottom number?
function ST:row_intersects_band(row_top, row_bottom, band_top, band_bottom)
    if type(row_top) ~= "number" or type(row_bottom) ~= "number" then
        return false
    end
    if type(band_top) ~= "number" or type(band_bottom) ~= "number" then
        return false
    end
    return row_top > band_bottom and row_bottom < band_top
end

-- The class's shipped ranged y (its own default, else the shared bar default), or nil when
-- the assembled defaults are unreadable. Read-only: the defaults table is never mutated.
function ST:shipped_ranged_y()
    local defaults = self.defaults
    local profile_defaults = type(defaults) == "table" and defaults.profile or nil
    local class_defaults = type(profile_defaults) == "table"
        and profile_defaults[self.player_class] or nil
    if type(class_defaults) ~= "table" then
        return nil
    end
    local ranged_defaults = class_defaults.ranged
    if type(ranged_defaults) == "table" and tonumber(ranged_defaults.y) ~= nil then
        return tonumber(ranged_defaults.y)
    end
    local bar_defaults = class_defaults["**"]
    if type(bar_defaults) == "table" then
        return tonumber(bar_defaults.y)
    end
    return nil
end

-- The one-time rule. Returns an outcome token (tests pin it, and the bench report quotes
-- it): "moved" | "kept" | "done" | "no-ranged" | "unknown". Only "moved" writes a position,
-- and the version latch is written BEFORE the geometry is read, so every outcome - an
-- unreadable layout included - is evaluated at most once and an unreadable layout is left
-- alone for good, because the user owns it. The latch lives on the CLASS row, not on the
-- profile: the rows being corrected are the class's own, so a second class in the same
-- profile must still get its own evaluation. `profile` is the profile table the addon runs
-- on (main.lua passes get_profile_table()); the geometry is read back through
-- get_hand_table, which is the same row in production.
--
-- THE LATCH MUST BE READ WITH rawget. AceDB gives the profile root and every class row a
-- '**' metatable whose __index CREATES a defaults-filled sub-table and rawsets it for any
-- missing key (Libs/AceDB-3.0/AceDB-3.0.lua:88-107). A plain `class_row[flag]` read would
-- therefore be truthy on the first login, would persist a junk table in SavedVariables and
-- would make the rule dead exactly as production runs it. The class row itself is only
-- trusted when the shipped defaults name it (a real class); an unsupported class answers
-- "unknown" instead of writing a phantom row.
---@param profile table?
function ST:migrate_ranged_placement(profile)
    if type(profile) ~= "table" then
        return "unknown"
    end
    local defaults = self.defaults
    local profile_defaults = type(defaults) == "table" and defaults.profile or nil
    if type(profile_defaults) ~= "table" or type(profile_defaults[self.player_class]) ~= "table" then
        return "unknown"
    end
    ---@type table?
    local class_row = rawget(profile, self.player_class)
    if type(class_row) ~= "table" then
        return "unknown"
    end
    -- The exact VERSION, not a truthy read: a profile that ran the first, weaker pass holds
    -- `true` and must be evaluated once more under this ruling (the operator's own profile
    -- is exactly that case), while a profile that already ran this pass holds the number
    -- and is never touched again.
    --
    -- The HAND SIGNATURE rides beside the version. The version alone latches a profile
    -- forever, so a change to which hands are switched on (the shipped
    -- `offhand.enabled = false` is exactly that) would never be re-checked against the
    -- reserved band. A stored signature means this class already ran the enforced pass, so
    -- a later pass is a RE-CHECK, not a first placement: it only moves a row that actually
    -- sits in the band, and never fights a drag that is already clear (the standing
    -- "a drag made AFTER the pass is never fought" contract). A profile with no stored
    -- signature is the first enforced pass and keeps the operator's FORCED behaviour.
    local signature = self:ranged_placement_signature()
    local stored_version = rawget(class_row, ST.RANGED_PLACEMENT_FLAG)
    local stored_signature = rawget(class_row, ST.RANGED_PLACEMENT_HANDS_FLAG)
    if stored_version == ST.RANGED_PLACEMENT_VERSION and stored_signature == signature then
        return "done"
    end
    local re_evaluating = stored_version == ST.RANGED_PLACEMENT_VERSION
        and stored_signature ~= nil
    -- Both latches are written BEFORE the geometry is read, so every outcome - an
    -- unreadable layout included - is evaluated at most once per hand set.
    class_row[ST.RANGED_PLACEMENT_FLAG] = ST.RANGED_PLACEMENT_VERSION
    class_row[ST.RANGED_PLACEMENT_HANDS_FLAG] = signature
    if not self:has_hand("ranged") then
        -- Paladin/shaman/druid have no ranged bar at all (main.lua class_hands): there is
        -- nothing to place. The check is the hand set, never the class name, so a class
        -- that ever gains a ranged bar picks the rule up with no edit here.
        return "no-ranged"
    end
    -- rawget: a plain read of a missing hand row would CREATE a defaults table through the
    -- class row's '**' metatable (AceDB-3.0.lua:88-107) and persist it. A ranged-owning
    -- class always has the row, because the shipped defaults name it.
    ---@type table?
    local ranged = rawget(class_row, "ranged")
    if type(ranged) ~= "table" then
        return "unknown"
    end
    local band_top, band_bottom = self:melee_reserved_band()
    local _, ranged_height = self:hand_bar_size("ranged")
    ranged_height = tonumber(ranged_height)
    if ranged_height == nil or ranged_height <= 0 then
        return "unknown"
    end
    -- The new layout's row: the class's own shipped ranged y when it clears the band by
    -- RANGED_PLACEMENT_GAP, else the lowest integer y that does - the same arithmetic a
    -- fresh profile ships, so a migrated row lands exactly where a new one starts.
    local target
    if band_top == nil or band_bottom == nil then
        -- An unreadable band is only acceptable when there is no melee row to clear. A
        -- class that renders NO melee bar (every caster class ships mainhand.enabled
        -- false) has nothing to collide with, so the shipped ranged row is the whole rule.
        -- A reserved melee row that merely could not be READ stays "unknown": no guess.
        if self:has_reserved_melee_row() then
            return "unknown"
        end
        target = self:shipped_ranged_y()
    else
        local minimum = band_top + ST.RANGED_PLACEMENT_GAP + (ranged_height / 2)
        target = self:shipped_ranged_y()
        if target == nil or target < minimum then
            target = math.ceil(minimum)
        end
    end
    if target == nil then
        return "unknown"
    end
    -- Already the target row: no write and no notice. This is every fresh profile (AceDB
    -- filled the shipped row, which is the new layout) and every profile this pass already
    -- moved, so a login never rewrites a row that is already right.
    if tonumber(ranged.x) == ST.SHIPPED_HAND_X
        and tonumber(ranged.y) == target
        and ranged.point == ST.SHIPPED_HAND_POINT
        and tonumber(ranged.scale) == ST.SHIPPED_HAND_SCALE then
        return "kept"
    end
    -- Why the row moves, for the notice: a row whose SAVED extent sits inside the reserved
    -- band was occupying the power-bar slot; anything else is a legacy drag/scale that the
    -- new layout replaces. Read before the write, from the row's own geometry.
    local row_top, row_bottom = self:saved_row_extent("ranged")
    local was_in_band = self:row_intersects_band(row_top, row_bottom, band_top, band_bottom)
    -- A signature re-check only corrects a row the new hand set put IN the band. A row the
    -- user dragged somewhere clear stays exactly where the user put it.
    if re_evaluating and not was_in_band then
        return "kept"
    end
    ranged.x = ST.SHIPPED_HAND_X
    ranged.y = target
    ranged.point = ST.SHIPPED_HAND_POINT
    ranged.scale = ST.SHIPPED_HAND_SCALE
    -- No silent paths: the rule changed a saved position, so say so ONCE. Best-effort
    -- through the addon's single chat path (utils.print_msg) and pcall'd: a missing/broken
    -- chat frame must never undo the placement or throw out of login.
    if type(st.utils) == "table" and type(st.utils.print_msg) == "function" then
        local notice
        if was_in_band then
            notice = "the ranged bar was moved above the melee bars (that row belongs to "
                .. "the power bar). Drag it to reposition it; your position is never "
                .. "changed again."
        else
            notice = "the ranged bar was placed in the standard layout above the melee "
                .. "bars. Drag it to reposition it; your position is never changed again."
        end
        pcall(st.utils.print_msg, notice)
    end
    return "moved"
end

---@param hand string
---@param width_override? number
---@param height_override? number
function ST:configure_bar_size_and_positions(hand, width_override, height_override)
    if not self:bar_is_built(hand) then
        return
    end
    local db = self:get_hand_table(hand)
    if type(db) ~= "table" then
        return
    end
    local bar_width, bar_height = self:hand_bar_size(hand, width_override, height_override)
    ---@cast bar_width number
    ---@cast bar_height number

    -- First set the anchor frame and bar frames
    -- to the full size in the settings, and restore their
    -- positions with LibWindow
    local anchor_frame = self:get_anchor_frame(hand)
    if anchor_frame then
        anchor_frame:ClearAllPoints()
        anchor_frame:SetWidth(bar_width)
        anchor_frame:SetHeight(bar_height)
        LWIN.RestorePosition(anchor_frame)
        anchor_frame:Show()
    end

    -- And also the hiding anchor frame.
    local hiding_anchor_frame = self:get_hiding_anchor_frame(hand)
    if hiding_anchor_frame then
        hiding_anchor_frame:ClearAllPoints()
        hiding_anchor_frame:SetPoint("CENTER")
        hiding_anchor_frame:SetWidth(bar_width)
        hiding_anchor_frame:SetHeight(bar_height)
        hiding_anchor_frame:Show()
    end

    -- Might need to set the width/height of the bar_frame too
    local bar_frame = self:get_bar_frame(hand)
    if bar_frame then
        bar_frame:ClearAllPoints()
        bar_frame:SetPoint("CENTER")
        bar_frame:SetWidth(bar_width)
        bar_frame:SetHeight(bar_height)
    end

    -- For the visuals frame, we calculate a reduced size
    -- based on the backplane settings.
    -- Set it internally for use elsewhere
    local visuals_frame = self:get_visuals_frame(hand)
    local vf_width = bar_width - (db.border_width * 2)
    local vf_height = bar_height - (db.border_width * 2)
    if self[hand] then
        self[hand].vf_width = vf_width
        self[hand].vf_height = vf_height
    end
    if visuals_frame then
        visuals_frame:SetHeight(vf_height)
        visuals_frame:SetWidth(vf_width)

        -- And set the subcomponent anchors (where appropriate)
        -- and sizes.
        if visuals_frame.bar then
            visuals_frame.bar:SetPoint("TOPLEFT", 0, 0)
            visuals_frame.bar:SetHeight(vf_height)
            -- A resize is not a progress reset (2026-10-28, hunter mainhand report: "the
            -- bar stays full ... it never starts"). The tick owns the fill width and
            -- paints it from the live progress; this function runs BETWEEN two ticks
            -- whenever a layout policy re-applies a hand (the hunter melee stack sizes
            -- the melee bars from the ranged bar on every pass). Painting the fill full
            -- here left a full-width fill owning the rest of the cycle - the fill texture
            -- then showed the tick's cropped TexCoord stretched across the whole bar,
            -- which reads exactly like a bar that never animates. Repaint the hand's own
            -- progress instead, so a configure pass cannot outlive one frame. A fresh
            -- hand (or one whose state has no progress yet) keeps the full-width
            -- default; its first tick paints the real value.
            local progress
            local state = self[hand]
            if type(state) == "table" then
                progress = tonumber(state.current_progress)
            end
            if progress ~= nil then
                if progress < 0 then
                    progress = 0
                elseif progress > 1 then
                    progress = 1
                end
                visuals_frame.bar:SetWidth(max(1, vf_width * progress))
                visuals_frame.bar:SetTexCoord(0, progress, 0, 1)
            else
                visuals_frame.bar:SetWidth(vf_width)
            end
        end
        if visuals_frame.gcd_bar then
            visuals_frame.gcd_bar:SetHeight(vf_height)
        end
        if visuals_frame.deadzone then
            visuals_frame.deadzone:SetHeight(vf_height)
            visuals_frame.deadzone:SetPoint("TOPRIGHT")
        end
        visuals_frame:ClearAllPoints()
        visuals_frame:SetPoint("CENTER")
    end
    self:configure_texts(hand)
    self:configure_gcd_markers(hand)
    self:configure_bar_outline(hand)
    -- A mainhand size change IS an offhand size change (the invariant above), and the
    -- options call this for one hand only, so re-apply the paired hand here. Guarded on
    -- no override: a layout policy pass (the hunter stack) sizes both hands itself.
    if hand == "mainhand" and width_override == nil and height_override == nil
        and self:bar_is_built("offhand") then
        self:configure_bar_size_and_positions("offhand")
    end
end

---@param hand string
function ST:configure_frame_strata(hand)
    if not self:bar_is_built(hand) then
        return
    end
    local frame = self:get_bar_frame(hand)
    -- Draw level and frame strata are profile-wide settings: config.lua ships both in
    -- ST.defaults.profile and the strata option setter writes them through
    -- get_profile_table. They are not per-hand keys (AceDB expands the hand tables from
    -- ST.bar_defaults, which carries neither), so reading them off the hand table made
    -- db.draw_level nil here - a nil-arithmetic crash in init_timers -> init_libs on
    -- every fresh profile (see tests/bars_state.lua, which reproduces it).
    local db = self:get_profile_table()
    if frame and db and db.draw_level then
        frame:SetFrameLevel(db.draw_level + 1)
        if db.frame_strata then
            frame:SetFrameStrata(db.frame_strata)
        end
    end
end

---@param hand string
function ST:configure_bar_appearances(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- COnfigure textures/colors for bar and GCD underlay
    local frame = self:get_visuals_frame(hand)
    local db = self:get_hand_table(hand)
    if not frame or not db then
        return
    end
    if frame.bar then
        frame.bar:SetTexture(fetch_statusbar_texture(db.bar_texture_key))
    end
    if frame.gcd_bar then
        frame.gcd_bar:SetTexture(fetch_statusbar_texture(db.gcd_texture_key))
        frame.gcd_bar:SetVertexColor(
            self:convert_color(db.bar_color_gcd)
        )
    end
    self:set_bar_color(hand)
end

---@param hand string
function ST:configure_gcd_markers(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- Configure textures and marker widths.
    local db = self:get_hand_table(hand)
    local f = self:get_visuals_frame(hand)
    if not f or not db then
        return
    end
    if f.gcd1a_marker then
        f.gcd1a_marker:SetColorTexture(
            self:convert_color(db.gcd1a_marker_color)
        )
        f.gcd1a_marker:SetThickness(db.gcd1a_marker_width or 1)
    end
    if f.gcd1b_marker then
        f.gcd1b_marker:SetColorTexture(
            self:convert_color(db.gcd1b_marker_color)
        )
        f.gcd1b_marker:SetThickness(db.gcd1b_marker_width or 1)
    end
end

---@param hand string
function ST:configure_deadzone(hand)
    if not self:bar_is_built(hand) then
        return
    end
	local db = self:get_hand_table(hand)
	local vf = self:get_visuals_frame(hand)
	local f = vf and vf.deadzone
	if not f or not db then
		return
	end
    if not db.enable_deadzone then
        f:Hide()
    else
        f:Show()
    end
    f:SetTexture(fetch_statusbar_texture(db.deadzone_texture_key))
	f:SetVertexColor(
        self:convert_color(db.deadzone_bar_color)
    )
end

---@param hand string
function ST:configure_texts(hand)
    if not self:bar_is_built(hand) then
        return
    end
    local db = self:get_hand_table(hand)
	local frame = self:get_visuals_frame(hand)
    if not frame or not db then
        return
    end
	local font_path = st.utils.fetch_font_path(db.text_font)
    local outlines = {
        none = "",
        outline = "OUTLINE",
        thickoutline = "THICKOUTLINE",
        monochrome = "MONOCHROME",
    }
	local opt_string = outlines[db.text_outline_key]
    local w, h = self:get_bar_visuals_width_and_height(hand)
    ---@cast w number
    ---@cast h number

    -------------------------------------
    -- Left text
    -------------------------------------
    if frame.left_text then
        local left_text_x_offset = ((db.left_text_x_percent_offset + 1)/ 100) * w
        local left_text_y_offset = ((db.left_text_y_percent_offset - 1)/ 100) * h
        frame.left_text:SetPoint(
            "LEFT",
            left_text_x_offset,
            left_text_y_offset
        )
        st.utils.apply_font(frame.left_text, font_path, db.text_size, opt_string)
        frame.left_text:SetTextColor(
            self:convert_color(db.text_color)
        )
        if db.left_text_enabled then
            frame.left_text:Show()
        else
            frame.left_text:Hide()
        end
    end

    -------------------------------------
    -- Center text
    -------------------------------------
    if frame.center_text then
        local center_text_x_offset = ((db.center_text_x_percent_offset + 1)/ 100) * w
        local center_text_y_offset = ((db.center_text_y_percent_offset - 1)/ 100) * h
        frame.center_text:SetPoint(
            "CENTER",
            center_text_x_offset,
            center_text_y_offset
        )
        st.utils.apply_font(frame.center_text, font_path, db.text_size, opt_string)
        frame.center_text:SetTextColor(
            select(1, self:convert_color(db.text_color))
        )
        if db.center_text_enabled then
            frame.center_text:Show()
        else
            frame.center_text:Hide()
        end
    end

    -------------------------------------
    -- Right text
    -------------------------------------
    if frame.right_text then
        local right_text_x_offset = ((db.right_text_x_percent_offset -1)/ 100) * w
        local right_text_y_offset = ((db.right_text_y_percent_offset - 1)/ 100) * h
        frame.right_text:SetPoint(
            "RIGHT",
            right_text_x_offset,
            right_text_y_offset
        )
        st.utils.apply_font(frame.right_text, font_path, db.text_size, opt_string)
        frame.right_text:SetTextColor(
            self:convert_color(db.text_color)
        )
        if db.right_text_enabled then
            frame.right_text:Show()
        else
            frame.right_text:Hide()
        end
    end
end

---@param hand string
function ST:configure_bar_outline(hand)
    if not self:bar_is_built(hand) then
        return
    end
	local frame = self:get_bar_frame(hand)
    local db = self:get_hand_table(hand)
    if not frame or not db then
        return
    end
    frame.backdropInfo = {
        bgFile = fetch_statusbar_texture(db.background_texture_key),
		edgeFile = LSM:Fetch('border', db.border_texture_key),
        tile = true, tileSize = 16, edgeSize = db.border_width,
    }
    if frame.ApplyBackdrop then
        frame:ApplyBackdrop()
    end
    if frame.SetBackdropBorderColor then
        frame:SetBackdropBorderColor(
            self:convert_color(db.border_color)
        )
    end
    if frame.SetBackdropColor then
        frame:SetBackdropColor(
            self:convert_color(db.background_color)
        )
    end
end

---@param hand string
function ST:configure_gcd_underlay(hand)
    if not self:bar_is_built(hand) then
        return
    end
    local db = self:get_hand_table(hand)
	local frame = self:get_visuals_frame(hand)
    if not frame or not frame.gcd_bar or not db then
        return
    end
    frame.gcd_bar:SetTexture(fetch_statusbar_texture(db.gcd_texture_key))
    frame.gcd_bar:SetVertexColor(
        self:convert_color(db.bar_color_gcd)
    )
    frame.gcd_bar:SetDrawLayer("ARTWORK", -2)
end

-- ST:convert_color is defined once, in main.lua (array input, 0-255 -> 0-1 scale, optional
-- alpha override). A second definition used to live HERE, reading {r=, g=, b=, a=} keys
-- instead; bars.lua loads after main.lua on every toc, so it won and every caller - all of
-- which pass 0-255 arrays - silently got 0, 0, 0, 0 for every bar/text/border/glow colour
-- (see tests/bars_state.lua). Do not re-add it: never call a cross-module colour converter
-- anything but main.lua's array contract.

--=========================================================================================
-- Property funcs
--=========================================================================================
---@param hand string
---@return number?, number?
function ST:get_bar_visuals_width_and_height(hand)
    local state = self[hand]
    if type(state) ~= "table" then
        return nil, nil
    end
    return state.vf_width, state.vf_height
end

---@param hand string
---@return Frame?
function ST:get_anchor_frame(hand)
    local state = self[hand]
    if type(state) ~= "table" then
        return nil
    end
    return state.anchor_frame
end

---@param hand string
---@return Frame?
function ST:get_hiding_anchor_frame(hand)
    local anchor = self:get_anchor_frame(hand)
    if anchor == nil then
        return nil
    end
    return anchor.hiding_anchor_frame
end

---@param hand string
---@return Frame?
function ST:get_visuals_frame(hand)
    local anchor = self:get_anchor_frame(hand)
    if anchor == nil or anchor.bar_frame == nil then
        return nil
    end
    return anchor.bar_frame.visuals_frame
end

---@param hand string
---@return Frame?
function ST:get_bar_frame(hand)
    local anchor = self:get_anchor_frame(hand)
    if anchor == nil then
        return nil
    end
    return anchor.bar_frame
end

-- Bar entry fade (2.2.8, operator order 2026-12-13: bars should fade in instead
-- of jumping in). Alpha-only fadeIn (0.25 s) on the hand's VISUALS frame,
-- through the ST:animate_frame door ONLY (main.lua: pcall + Stop-restore +
-- the animate_ui reduced-motion gate). Triggered edge-only by ST:show_bar
-- (main.lua) on the hidden -> shown transition - never per-frame and never
-- while continuously shown, so the 0.05 s visibility poll cannot restart it.
-- Alpha-only is the safe class here (bench/libanimate_audit_2026-12-11.md
-- guardrails 1-4): visuals frames re-anchor constantly (configure passes,
-- hunter stack), so no translate/scale ever touches them; LibAnimate stops
-- any in-flight fade on the same frame when a fresh one starts, so a re-show
-- during a fade restarts cleanly. Out-of-range dimming writes the PARENT
-- bar_frame's alpha (main.lua handle_oor_hand), never the visuals frame's,
-- so the fade cannot fight the dim. Suppressed entirely while design mode
-- is active (frames are being dragged/measured there). Nil-safe: an
-- unbuilt hand, a missing door or a throwing design probe reads false.
---@param hand string
function ST:bar_entry_fade(hand)
    local dm = st.designmode
    if dm and type(dm.is_active) == "function" and dm.is_active() == true then
        return false
    end
    if type(self.animate_frame) ~= "function" then
        return false
    end
    local visuals_frame = self:get_visuals_frame(hand)
    if visuals_frame == nil then
        return false
    end
    return self:animate_frame(visuals_frame, "fadeIn", { duration = 0.25 })
end

--=========================================================================================
-- C3: unified swing-safe overlay service (registered zones)
--
-- A small registration seam for per-hand bar overlays (clip / slam / twist-style bands).
-- Additive by design: the existing band call sites (classes/*.lua) keep drawing exactly
-- as they do today; zones registered here are invoked once per bar tick by
-- onupdate_common, after the class hook. This is the differentiator against
-- SuperSwingTimer's hardcoded overlay consolidation (verify_bank C3 / §6.4): a
-- registered service instead of one fixed layout.
--
--   local handle = self:register_zone(zone_id, draw_fn, priority)
--     zone_id   unique non-empty string
--     draw_fn   function(ctx), called once per bar tick for every hand
--     priority  number, lower runs first (ties keep registration order; default 0)
--   handle = { zone_id, priority, unregister(), set_priority(p) }
--
-- ctx is one reused table (no per-tick allocation): hand, frame (the hand's visuals
-- frame), state (self[hand]), db (the hand table), width, height, time
-- (st.api.get_time()), progress (the bar fill fraction). Draw calls are isolated per
-- zone through the guarded dispatcher below (H2): a throwing zone cannot freeze the
-- bar, and the first throw per zone is reported once.
--=========================================================================================
---@param zone_id string
---@param draw_fn fun(ctx: table): nil?
---@param priority? number
function ST:register_zone(zone_id, draw_fn, priority)
    if type(zone_id) ~= "string" or zone_id == "" then
        return nil, "zone_id must be a non-empty string"
    end
    if type(draw_fn) ~= "function" then
        return nil, "draw_fn must be a function(ctx)"
    end
    local zones = self.zones
    if not zones then
        zones = { list = {}, by_id = {}, count = 0, seq = 0, ctx = {} }
        self.zones = zones
    end
    if zones.by_id[zone_id] then
        return nil, "duplicate zone id '" .. zone_id .. "'"
    end
    zones.seq = zones.seq + 1
    local entry = {
        zone_id = zone_id,
        draw_fn = draw_fn,
        priority = tonumber(priority) or 0,
        seq = zones.seq,
    }

    -- Ascending priority, stable by registration seq. Slots shift; the list stays dense.
    ---@param e table
    local function insert(e)
        local list = zones.list
        local at = zones.count
        while at > 1 do
            local prev = list[at - 1]
            if prev.priority > e.priority
                or (prev.priority == e.priority and prev.seq > e.seq) then
                list[at] = prev
                at = at - 1
            else
                break
            end
        end
        list[at] = e
    end

    local function remove()
        local list = zones.list
        for i = 1, zones.count do
            if list[i] == entry then
                for j = i, zones.count - 1 do
                    list[j] = list[j + 1]
                end
                list[zones.count] = nil
                zones.count = zones.count - 1
                return true
            end
        end
        return false
    end

    zones.count = zones.count + 1
    insert(entry)
    zones.by_id[zone_id] = entry

    local handle = { zone_id = zone_id, priority = entry.priority }
    function handle.unregister()
        if not zones.by_id[zone_id] then return false end
        remove()
        zones.by_id[zone_id] = nil
        return true
    end
    ---@param _ table
    ---@param p number?
    function handle.set_priority(_, p)
        if not zones.by_id[zone_id] then return false end
        local np = tonumber(p)
        if not np then return false end
        entry.priority = np
        handle.priority = np
        remove()
        zones.count = zones.count + 1
        insert(entry)
        return true
    end
    return handle
end

--=========================================================================================
-- Per-tick isolation (H2): a class hook or zone must never freeze the bar.
--
-- The contract itself lives in guard.lua (one implementation for the whole addon): the
-- bar fill/text are painted before these calls, so the visual stays correct even when a
-- hook throws. The first throw per site is reported once in chat; every throw is
-- counted (self.bar_hook_errors, printed by /st diag's runtime line). After
-- st.guard.QUARANTINE_THROWS the site is quarantined for the session, so a permanently
-- broken hook cannot burn a pcall every frame - the quarantine is announced, never a
-- silent removal.
--
-- What stays here is this module's own wording ("Bar update ...") and its own site
-- keys; the shared module owns the counting, the once-only report and the quarantine.
--=========================================================================================
st.guard.label("zone", "Bar update")
st.guard.label("class", "Bar update")
st.guard.label("ldb", "Bar update")

---@param hand string
---@param t number?
function ST:update_zones(hand, t)
    if not self:bar_is_built(hand) then
        return
    end
    -- Dispatches the registered zones for one hand, ascending priority. No-op (and no
    -- clock read) while nothing is registered.
    local zones = self.zones
    if not zones or zones.count == 0 then
        return
    end
    local ctx = zones.ctx
    local state = self[hand]
    if not state then
        return
    end
    local w, h = self:get_bar_visuals_width_and_height(hand)
    ---@cast w number
    ---@cast h number
    ctx.hand = hand
    ctx.frame = self:get_visuals_frame(hand)
    ctx.state = state
    ctx.db = self:get_hand_table(hand)
    ctx.width = w
    ctx.height = h
    ctx.time = t or st.api.get_time() -- tick time passed in (no second clock read); fallback for direct calls
    ctx.progress = state and state.current_progress or nil
    local list = zones.list
    for i = 1, zones.count do
        st.guard.run(self, "zone:" .. tostring(list[i].zone_id), list[i].draw_fn, ctx)
    end
end

--=========================================================================================
-- OnUpdate funcs
--=========================================================================================
---@param hand string
---@param elapsed number
function ST:onupdate_common(hand, elapsed)
    if not self:bar_is_built(hand) then
        -- No frames (HU-22 lazy rule): behave exactly like a disabled bar -
        -- no show, no update, no text, no error.
        return
    end
    -- Template OnUpdate function for each bar.
    local frame = self:get_visuals_frame(hand)
    if frame == nil then
        return
    end
    local d = self[hand]
    if type(d) ~= "table" then
        return
    end
    -- One live clock read for the whole tick (A1). Do NOT accumulate the OnUpdate delta:
    -- a bar's OnUpdate pauses while its frame is hidden (and across loading screens), so a
    -- cached delta resumes stale and the fill sits at zero until it replays the hidden
    -- gap. Absolute client time is the only correct source; the read is shared by the
    -- flash fade, the text timers and every paint path in this tick.
    local t = st.api.get_time()
    local db = self:get_hand_table(hand)
    if type(db) ~= "table" then
        return
    end
    if d.engine_dead then
        -- H1-render: no engine. Never impersonate a live 1 s cycle; paint a dim bar
        -- with an explicit degraded label instead. This is terminal for the session.
        frame.bar:SetWidth(1)
        frame.bar:SetTexCoord(0, 0, 0, 1)
        self:set_bar_texts(hand, t)
        if not frame._engine_dead_rendered then
            frame._engine_dead_rendered = true
            frame.bar:SetAlpha(0.35)
            frame.center_text:SetAlpha(0.8)
        end
        return
    end
    if type(d.speed) ~= "number" or type(d.start) ~= "number"
        or type(d.ends_at) ~= "number" or d.speed <= 0 then
        -- No cycle yet (idle engine before its first start): neutral sliver, no maths
        -- on nil - the old path divided nil and froze the tick.
        frame.bar:SetWidth(1)
        frame.bar:SetTexCoord(0, 0, 0, 1)
        self:set_bar_texts(hand, t)
        return
    end
    if not d.is_paused then
        local duration = (d.ends_at > d.start) and (d.ends_at - d.start) or (d.speed > 0 and d.speed or 2.0)
        d.current_progress = math.max(0, math.min(1, (t - d.start) / duration))
    end

    local progress = d.current_progress or 0
    local w, h = self:get_bar_visuals_width_and_height(hand)
    ---@cast w number
    ---@cast h number
    -- Displayed progress (2026-12-12, hunter spark pass): ONE smoothed fraction drives
    -- BOTH the fill and the spark anchor, so the spark can never detach from the fill's
    -- leading edge. The 2026-12-12 spark-only smoothing left the fill raw: on any
    -- progress discontinuity the fill teleported while the spark crawled (or froze on a
    -- backwards jump), which reads as a jumpy spark. Rules: within a swing the display
    -- never moves backwards and never advances faster than 4x the physical swing rate
    -- measured on THIS TICK's clock delta (t - last painted tick), never on the OnUpdate
    -- elapsed parameter (elapsed <= 0 used to snap-teleport, a hitch lurches). A new
    -- cycle snaps: a START stamping d.start at/after our last painted tick, OR a
    -- backdated fresh START (a compat clock re-anchor landing between the last tick
    -- and the stamp can push the stamp below it) whose raw progress sits far below
    -- the stale display. A rescale (SWING_TIMER_UPDATE re-derives
    -- d.start = expiration - speed, always at or before the event that fired it)
    -- preserves progress, so its raw progress stays continuous with the display and
    -- it glides/holds across it instead of teleporting. A backward or same-instant
    -- clock read (a compat clock re-anchor) holds position for that tick, and a
    -- paused swing freezes the display in place.
    local shown_progress = progress
    if progress >= 1 then
        -- Cycle complete: paint full and retire the latch for the next swing.
        d.disp_fraction = nil
        d.disp_t = nil
        d.disp_start = nil
    elseif d.disp_fraction ~= nil and type(t) == "number" and type(d.disp_t) == "number" then
        shown_progress = d.disp_fraction
        if not d.is_paused and d.disp_start ~= d.start
            and (d.start >= d.disp_t or shown_progress - progress > 0.25) then
            -- New cycle. The second clause catches a fresh START backdated below the
            -- last painted tick by a clock re-anchor: raw progress near a fresh
            -- cycle's start sits far below the stale display, a discontinuity a
            -- progress-preserving rescale (continuous raw progress) and a ~0.05s
            -- clock re-anchor (a few percent of a swing) cannot produce.
            shown_progress = progress
        elseif not d.is_paused and progress > shown_progress then
            local dt = t - d.disp_t
            if dt > 0 then
                local duration = (d.ends_at > d.start)
                    and (d.ends_at - d.start) or d.speed
                if type(duration) == "number" and duration > 0 then
                    local max_step = (dt / duration) * 4
                    if progress - shown_progress > max_step then
                        shown_progress = shown_progress + max_step
                    else
                        shown_progress = progress
                    end
                else
                    shown_progress = progress
                end
            end
            -- dt <= 0: same-instant or backwards clock read - hold, never teleport.
        end
    end
    if progress < 1 then
        d.disp_fraction = shown_progress
        d.disp_t = t
        d.disp_start = d.start
    end
    -- The fill's geometry for this tick. The write itself happens ONCE, at the end of this
    -- function (see the block there): the fill is this hand's own progress and the tick's
    -- last word, so a mid-tick resize can never own it.
    local timer_width = w * shown_progress

    -- Leading edge spark (visual brainstorm item 1). Size and colour are a
    -- configured decoration: they change only with the hand's config
    -- (spark_width / spark_color / bar height), so applying them is cached
    -- per hand, with the key re-read from the live db every tick (a theme
    -- preset or an options change repaints on the next frame without any
    -- setter hook here). The ANCHOR is per-tick: the spark is placed at the
    -- DISPLAYED fraction computed above (shown_progress, the same fraction
    -- the fill paints), never parented to the fill texture's RIGHT edge -
    -- see the displayed-progress block for the smoothing rules.
    if frame.spark then
        if db.show_spark ~= false and not d.is_full and shown_progress > 0 and shown_progress < 1 then
            local spark_w = db.spark_width or 4 -- shipped default (config_presets ST.bar_defaults); AceDB fills it, so this only guards a corrupt row
            if spark_w < 2 then spark_w = 2 end
            local spark_h = h
            local sc = db.spark_color
            local cr, cg, cb, ca = 255, 255, 255, 1
            if type(sc) == "table" then
                cr, cg, cb, ca = sc[1], sc[2], sc[3], sc[4]
            end
            local deco_dirty = d.spark_deco_applied ~= true
                or d.spark_deco_w ~= spark_w or d.spark_deco_h ~= spark_h
                or d.spark_deco_r ~= cr or d.spark_deco_g ~= cg
                or d.spark_deco_b ~= cb or d.spark_deco_a ~= ca
            if deco_dirty then
                frame.spark:SetSize(spark_w, spark_h)
                local sr, sg, sb, sa = 1, 1, 1, 1
                if type(sc) == "table" then
                    -- select(1, ...) presents convert_color's returns as varargs, matching
                    -- the file's existing colour call sites (the linter reads the cross-
                    -- module definition as a single return).
                    sr, sg, sb, sa = self:convert_color(sc)
                end
                frame.spark:SetVertexColor(sr, sg, sb, sa)
                d.spark_deco_applied = true
                d.spark_deco_w, d.spark_deco_h = spark_w, spark_h
                d.spark_deco_r, d.spark_deco_g = cr, cg
                d.spark_deco_b, d.spark_deco_a = cb, ca
            end
            frame.spark:ClearAllPoints()
            frame.spark:SetPoint("CENTER", frame, "LEFT", shown_progress * w, 0)
            if d._spark_shown ~= true then
                d._spark_shown = true
                frame.spark:Show()
            end
        else
            if d._spark_shown ~= false then
                d._spark_shown = false
                frame.spark:Hide()
            end
            if db.show_spark == false then
                -- Turning the option off invalidates the cache, so turning it back on
                -- repaints the decoration once instead of trusting a key nothing has
                -- rendered since.
                d.spark_deco_applied = false
            end
        end
    end

    -- Completion flash fade (visual brainstorm item 2)
    if frame.flash and frame.flash:IsShown() then
        local flash_elapsed = t - (frame.flash_start or t)
        local dur = frame.flash_duration or 0.15
        if flash_elapsed >= dur then
            frame.flash:Hide()
        else
            local alpha_pct = 1 - (flash_elapsed / dur)
            local fc = db.flash_color or FLASH_COLOR_DEFAULT
            local fr, fg, fb, fa = self:convert_color(fc)
            frame.flash:SetVertexColor(fr or 1, fg or 1, fb or 1, (fa or 1) * alpha_pct)
        end
    end

    -- Update the GCD underlay if necessary.
    -- Legacy numeric path (every classic-line client, and Forever out of restriction) stays
    -- exactly as before. v2.2.2 adds the Forever restricted path: when no numeric expiry
    -- exists the opaque gcd_object drives the native Cooldown sink instead. The two are
    -- mutually exclusive in practice (LGC's object channel and numeric channel never carry
    -- a GCD at the same time), but each retires the other's surface explicitly so a stale
    -- swipe can never outlive the state that painted it.
    if db.show_gcd_underlay and self.gcd then
        if type(self.gcd.expires) == "number" then
            self:set_gcd_width(hand, timer_width, shown_progress)
            if frame.gcd_cooldown and frame.gcd_cooldown_obj ~= nil then
                frame.gcd_cooldown:Hide()
                frame.gcd_cooldown_obj = nil
            end
        elseif st.family == "FOREVER" and self.gcd.gcd_object ~= nil then
            self:note_gcd_diag("present")
            local obj = self.gcd.gcd_object
            if frame.gcd_cooldown and frame.gcd_cooldown_obj ~= obj then
                if self:set_gcd_object_underlay(hand, obj) then
                    frame.gcd_cooldown_obj = obj
                    frame.gcd_cooldown:Show()
                end
            end
        elseif frame.gcd_cooldown and frame.gcd_cooldown_obj ~= nil then
            frame.gcd_cooldown:Hide()
            frame.gcd_cooldown_obj = nil
        end
    elseif frame.gcd_cooldown and frame.gcd_cooldown_obj ~= nil then
        frame.gcd_cooldown:Hide()
        frame.gcd_cooldown_obj = nil
    end

    -- If any gcd marker is anchored to the swing, handle
    -- that here.
    if db.gcd1a_marker_enabled and db.gcd1a_marker_anchor == "swing" and frame.gcd1a_marker then
        local gcd_d = self:get_gcd_marker_duration(hand, '1a')
        if gcd_d and d.speed and d.speed > 0 then
            local gcd_additional_progress = gcd_d / d.speed
            local combined_progress = shown_progress + gcd_additional_progress
            -- Hide it only if the bar is full and hide_inactive is enabled,
            -- otherwise show.
            if d.is_full and db.gcd1a_marker_hide_inactive then
                frame.gcd1a_marker:Hide()
            else
                frame.gcd1a_marker:Show()
            end
            if combined_progress > 1.0 then
                if db.gcd1a_swing_anchor_wrap then
                    while combined_progress > 1.0 do
                        combined_progress = combined_progress - 1.0
                    end
                else
                    combined_progress = 1.0
                    frame.gcd1a_marker:Hide()
                end
            end
            local offset = combined_progress * w
            local frac = db.gcd1a_marker_fractional_height or 0.5
            local v_offset = h * frac * -1
            frame.gcd1a_marker:SetStartPoint("TOPLEFT", offset, 0)
            frame.gcd1a_marker:SetEndPoint("TOPLEFT", offset, v_offset)
        end
    end
    if db.gcd1b_marker_enabled and db.gcd1b_marker_anchor == "swing" and frame.gcd1b_marker then
        local gcd_d = self:get_gcd_marker_duration(hand, '1b')
        if gcd_d and d.speed and d.speed > 0 then
            local gcd_additional_progress = gcd_d / d.speed
            local combined_progress = shown_progress + gcd_additional_progress
            if d.is_full and db.gcd1b_marker_hide_inactive then
                frame.gcd1b_marker:Hide()
            else
                frame.gcd1b_marker:Show()
            end
            if combined_progress > 1.0 then
                if db.gcd1b_swing_anchor_wrap then
                    while combined_progress > 1.0 do
                        combined_progress = combined_progress - 1.0
                    end
                else
                    combined_progress = 1.0
                    frame.gcd1b_marker:Hide()
                end
            end
            local offset = combined_progress * w
            local frac = db.gcd1b_marker_fractional_height or 0.5
            local v_offset = h * frac
            frame.gcd1b_marker:SetStartPoint("BOTTOMLEFT", offset, 0)
            frame.gcd1b_marker:SetEndPoint("BOTTOMLEFT", offset, v_offset)
        end
    end

    -- Set texts (with this tick's clock: the text path must not re-read it)
    self:set_bar_texts(hand, t)

    -- Generic class hook for per-frame bar visuals (e.g. the paladin twist band).
    -- Isolated per tick (H2): the fill/text above already painted, so a throwing hook
    -- costs its own visuals, not the bar.
    local class = self[self.player_class]
    if class and class.on_bar_update then
        local site = self.class_bar_hook_site
        if not site or self.class_bar_hook_class ~= self.player_class then
            self.class_bar_hook_class = self.player_class
            site = "class:" .. tostring(self.player_class) .. ":on_bar_update"
            self.class_bar_hook_site = site
        end
        st.guard.run(self, site,
            class.on_bar_update, self, hand)
    end

    -- C3: registered overlay zones (additive service; one table read when unused).
    if self.zones and self.zones.count > 0 then
        self:update_zones(hand, t)
    end

    -- LibDataBroker feed (see ldb.lua): the broker publishes the MAINHAND swing state and
    -- ldb.update owns the throttle and the "mainhand only" rule, so the feed is driven by
    -- whichever of the two visible bars can run a tick. 2026-11-18 (audit LOW L3): the
    -- hunter mainhand now hides at range (and the melee hands hide in the dead zone), so a
    -- mainhand-only trigger stalled the feed; the ranged tick passes the mainhand hand token
    -- because that is the state ldb.update publishes - the ranged bar has no swing state of
    -- its own to feed it with.
    if st.ldb and (hand == "mainhand" or hand == "ranged") then
        -- Isolated like the class hook and the zones above: a throwing broker feed
        -- must not escape the tick. The bar is already painted above, so an isolated
        -- feed throw costs the feed and nothing else.
        st.guard.run(self, "ldb:update", st.ldb.update, self, "mainhand")
    end

    -- The fill is this hand's OWN progress, and this is the tick's ONE fill write: it is
    -- structurally the last word of the frame. Everything above can resize the hand while
    -- the tick runs - the class hook (the hunter melee stack sizes the melee rows from the
    -- ranged bar) and a layout pass both call configure_bar_size_and_positions, whose own
    -- fill repaint lands client-side in the middle of this pass. That is how the thin
    -- mainhand bar read as permanently full (2026-10-28: the fill texture stayed at the
    -- full visuals width while the tick's TexCoord crop shrank, so the bar showed a
    -- squeezed full-width fill). Painting here makes the last write per frame the real
    -- progress, whatever ran in between. Until 2026-11-06 the same width/texcoord pair was
    -- written twice per tick (at the top of the tick and again here); the top write was
    -- always overwritten by this one, so removing it keeps the identical final pixels for
    -- one SetWidth/SetTexCoord pair per hand per frame.
    if frame.bar then
        frame.bar:SetWidth(max(1, timer_width))
        frame.bar:SetTexCoord(0, shown_progress, 0, 1)
    end
end

---@param elapsed number
ST.mainhand.onupdate = function(elapsed)
    ST:onupdate_common("mainhand", elapsed)
end

---@param elapsed number
ST.offhand.onupdate = function(elapsed)
    ST:onupdate_common("offhand", elapsed)
end

---@param elapsed number
ST.ranged.onupdate = function(elapsed)
    ST:onupdate_common("ranged", elapsed)
end

--=========================================================================================
-- Collections of widget altering funcs to be called on specific events/conditions
-- Some operate generally, others on a given hand.
--=========================================================================================
function ST:on_latency_update()
    -- Only the player's own hands have frames: init_timers builds iter_hands(), and the
    -- single-hand classes (PALADIN, DRUID) have no offhand/ranged anchor frame, so the
    -- old hardcoded three-hand list made post_init index a nil anchor_frame and crash on
    -- every login (see tests/bars_state.lua). Mirrors option_tables.lua's latency_setter.
    for hand in self:iter_hands() do
        self:set_deadzone_width(hand)
    end
end

function ST:on_gcd_length_change()
    -- This function fires when the *predicted length* of a GCD
    -- changes, and doesn't refer to any active GCD.
    -- Same frame set as on_latency_update: iterate the hands that exist.
    for hand in self:iter_hands() do
        self:set_gcd_marker_positions(hand)
    end
end

---@param hand string
function ST:on_attack_speed_change(hand)
    self:set_deadzone_width(hand)
    self:set_bar_texts(hand)
    self:set_gcd_marker_positions(hand)
end

---@param hand string
function ST:on_bar_active(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- Called when the bar enters the active state.
    -- This is whenever the player goes from a persistently idle state
    -- to actively swinging.
    local db = self:get_hand_table(hand)
    local frame = self:get_visuals_frame(hand)
    if not frame or not db then
        return
    end
    if db.gcd1a_marker_enabled or db.gcd1b_marker_enabled then
        self:set_gcd_marker_positions(hand)
    end
    if db.enable_deadzone and frame.deadzone then
        frame.deadzone:Show()
    end
    if db.left_text_hide_inactive and frame.left_text then
        frame.left_text:Hide()
    end
    if db.right_text_hide_inactive and frame.right_text then
        frame.right_text:Hide()
    end
end

---@param hand string
function ST:on_bar_inactive(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- Called when the bar enters the inactive state.
    -- This is when the player stops swinging with a full timer for
    -- some finite and configurable period of time.
    -- st.utils.print_msg("TRIGGERING BAR INACTIVE")
    local db = self:get_hand_table(hand)
    local frame = self:get_visuals_frame(hand)
    if not frame or not db then
        return
    end
    if db.gcd1a_marker_hide_inactive and frame.gcd1a_marker then
        frame.gcd1a_marker:Hide()
    end
    if db.gcd1b_marker_hide_inactive and frame.gcd1b_marker then
        frame.gcd1b_marker:Hide()
    end
    if db.deadzone_hide_inactive and frame.deadzone then
        frame.deadzone:Hide()
    end
    if db.left_text_hide_inactive and frame.left_text then
        frame.left_text:Hide()
    end
    if db.right_text_hide_inactive and frame.right_text then
        frame.right_text:Hide()
    end
    if frame.spark then
        frame.spark:Hide()
    end
end

-- Tactile visual feedback pulse (visual brainstorm item 2)
---@param hand string
function ST:trigger_swing_flash(hand)
    if not self:bar_is_built(hand) then
        return
    end
    local db = self:get_hand_table(hand)
    if not db or db.enable_flash == false then
        return
    end
    local frame = self:get_visuals_frame(hand)
    if not frame or not frame.flash then
        return
    end
    frame.flash_start = st.api.get_time()
    frame.flash_duration = db.flash_duration or 0.15
    local fc = db.flash_color or FLASH_COLOR_DEFAULT
    local fr, fg, fb, fa = self:convert_color(fc)
    frame.flash:SetVertexColor(fr, fg, fb, fa)
    frame.flash:Show()
end

--=========================================================================================
-- Funcs to alter widgets outside of configuration changes.
-- These all operate on a given hand.
--=========================================================================================
-- In-memory diagnostics for the Forever GCD object sink (read by diag.lua's gcd line;
-- never persisted). The writer is the bar tick / this sink path, the report only reads -
-- the same split as diag.tick_sites. Keys: present = ticks that entered the Forever
-- object branch; attempts = sink calls reached; probe_throw/probe_secret = the compat
-- is_secret probe outcome (telemetry only, see below); sink_ok/sink_refused = the native
-- sink pcall outcome; no_sink = attempts refused before the sink (unbuilt bar, no
-- Cooldown frame or no sink method).
---@param owner ST
---@return table
local function gcd_diag_table(owner)
    local counters = owner.gcd_diag
    if type(counters) == "table" then
        return counters
    end
    counters = {}
    owner.gcd_diag = counters
    return counters
end

---@param key string
function ST:note_gcd_diag(key)
    local counters = gcd_diag_table(self)
    local value = counters[key]
    counters[key] = (type(value) == "number" and value or 0) + 1
end

-- v2.2.2 (option b): drive the ranged bar's GCD underlay from the opaque duration object
-- when the numeric expires gate cannot (Forever restricted). LibGlobalCooldown stores the
-- handle with NO HasSecretValues gate (poll_gcd keeps the handle from
-- api.get_spell_cooldown_duration, whose second return is that probe's answer, ignored):
-- on origin/forever the handle itself is not a secret return (C_Spell.GetSpellCooldownDuration
-- carries SecretArguments AllowedWhenTainted and no SecretWhen*/SecretReturns -
-- SpellDocumentation.lua:327), while HasSecretValues() (ReturnsNeverSecret,
-- LuaDurationObjectAPIDocumentation.lua:351) probes the object's VALUES, which no Lua code
-- here ever reads. The native sink is protected (IsProtectedFunction, SecretArguments
-- AllowedWhenUntainted, no aspect - FrameAPICooldownDocumentation.lua:308): its own refusal
-- is the gate, pcall contains a Lua error but is NOT proof the client permitted the call in
-- combat (a blocked protected call can fail silently); the /st diag gcd counters plus the
-- operator in-client probe (U1) close that. The compat is_secret probe is therefore
-- telemetry only: its outcome is counted (probe_throw/probe_secret) but never refuses the
-- handle before the sink - the HUD acquire path sinks the same handle with no probe
-- (hud.lua acquire_cooldown_object), and a secret-valued object is exactly what this sink
-- exists to evaluate natively. Returns true only when the sink accepted the handle (so the
-- frame may be shown).
---@param hand string
---@param object table?
function ST:set_gcd_object_underlay(hand, object)
    if object == nil then
        return false
    end
    if not self:bar_is_built(hand) then
        self:note_gcd_diag("no_sink")
        return false
    end
    local frame = self:get_visuals_frame(hand)
    local cd = frame and frame.gcd_cooldown
    if not cd or type(cd.SetCooldownFromDurationObject) ~= "function" then
        self:note_gcd_diag("no_sink")
        return false
    end
    self:note_gcd_diag("attempts")
    if st.api and type(st.api.is_secret) == "function" then
        local ok_probe, secret = pcall(st.api.is_secret, object)
        if not ok_probe then
            self:note_gcd_diag("probe_throw")
        elseif secret == true then
            self:note_gcd_diag("probe_secret")
        end
    end
    -- clearIfZero=true: a ready/expired object clears the swipe instead of leaving a stale
    -- one painted. The handle is passed through untouched; no getter/read is called on it.
    local ok = pcall(cd.SetCooldownFromDurationObject, cd, object, true)
    if ok == true then
        self:note_gcd_diag("sink_ok")
    else
        self:note_gcd_diag("sink_refused")
    end
    return ok == true
end

---@param hand string
---@param timer_width number?
---@param progress number?
function ST:set_gcd_width(hand, timer_width, progress)
    ---@cast timer_width number
    ---@cast progress number
    if not self:bar_is_built(hand) then
        return
    end
    local frame = self:get_visuals_frame(hand)
    if not frame or not frame.gcd_bar then return end
    local tab = self[hand]
    if not self.gcd or not self.gcd.expires or not tab or not tab.start or not tab.ends_at or tab.ends_at <= tab.start then
        return
    end
    local gcd_progress = (self.gcd.expires - tab.start) / (tab.ends_at - tab.start)
    -- if gcd would go over the end of the bar, instead use the swing timer
    -- bar progress to evalute texture coords and gcd bar width
    local w = self:get_bar_visuals_width_and_height(hand)
    ---@cast w number
    if gcd_progress > 1 then
        local gcd_width = w - timer_width
        frame.gcd_bar:SetWidth(max(1, gcd_width))
        if gcd_width == 0 then
            frame.gcd_bar:Hide()
        else
            frame.gcd_bar:Show()
        end
        -- st.utils.print_msg(gcd_width)
        -- st.utils.print_msg(string.format("%f %f", progress, gcd_width))
        frame.gcd_bar:SetTexCoord(progress, 1, 0, 1)
    else
        local gcd_width = (w * gcd_progress) - timer_width
        frame.gcd_bar:Show()
        frame.gcd_bar:SetWidth(max(1, gcd_width))
        frame.gcd_bar:SetTexCoord(progress, gcd_progress, 0, 1)
    end
    frame.gcd_bar:SetPoint("TOPLEFT", timer_width, 0)
end

---@param hand string
---@param marker string
function ST:get_gcd_marker_duration(hand, marker)
    local db = self:get_hand_table(hand)
    if not db or not self.gcd then return 0 end
    if marker == '1a' then
        local t = self.gcd.gcd1_phys_time_before_swing
        if db.gcd1a_marker_mode == "spell" then
            t = self.gcd.gcd1_spell_time_before_swing
        elseif db.gcd1a_marker_mode == "form" then
            if not self.is_cat_or_bear then
                t = self.gcd.gcd1_spell_time_before_swing
            end
        end
        return t or 0
    elseif marker == '1b' then
        local t = self.gcd.gcd1_phys_time_before_swing
        if db.gcd1b_marker_mode == "spell" then
            t = self.gcd.gcd1_spell_time_before_swing
        elseif db.gcd1b_marker_mode == "form" then
            if not self.is_cat_or_bear then
                t = self.gcd.gcd1_spell_time_before_swing
            end
        end
        return t or 0
    end
    return 0
end

---@param hand string
function ST:set_gcd_marker_positions(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- This function's task is to first check if any GCD markers should
    -- be shown. It then calculates the necessary offsets from the end of the bar,
    -- and sets them.
    -- st.utils.print_msg('Setting marker positions for hand: ' .. tostring(hand))
    local db_hand = self:get_hand_table(hand)
    local frame = self:get_visuals_frame(hand)
    if not db_hand or not frame or not frame.gcd1a_marker or not frame.gcd1b_marker then
        return
    end
    local hand_data = self[hand]
    local s = hand_data and hand_data.speed
    if type(s) ~= "number" or s <= 0 then
        -- No engine cycle: no marker can be positioned. Hide both, never divide nil.
        frame.gcd1a_marker:Hide()
        frame.gcd1b_marker:Hide()
        return
    end

    local w, h = self:get_bar_visuals_width_and_height(hand)

    ---@cast w number

    ---@cast h number

    -- Only process if enabled
    if db_hand.gcd1a_marker_enabled then
        if db_hand.gcd1a_marker_anchor == "endofswing" then
            local t_before = self:get_gcd_marker_duration(hand, '1a')
            local progress = t_before / s
            -- If progress > 1 then the marker is pushed off the side of the bar,
            -- more than one standard swing, so *always* hide it.
            if progress >= 1 then
                frame.gcd1a_marker:Hide()
            else
                -- If the bar is full and hide_when_inactive, also hide
                if (hand_data and hand_data.is_full and db_hand.gcd1a_marker_hide_inactive) then
                    frame.gcd1a_marker:Hide()
                else
                    -- If we get here, show it
                    local frac_a = db_hand.gcd1a_marker_fractional_height or 0.5
                    local offset = progress * w * -1
                    local v_offset = h * frac_a * -1
                    frame.gcd1a_marker:SetStartPoint("TOPRIGHT", offset, 0)
                    frame.gcd1a_marker:SetEndPoint("TOPRIGHT", offset, v_offset)
                    frame.gcd1a_marker:Show()
                end
            end
        end
    else
        frame.gcd1a_marker:Hide()
    end
    if db_hand.gcd1b_marker_enabled then
        if db_hand.gcd1b_marker_anchor == "endofswing" then
            local t_before = self:get_gcd_marker_duration(hand, '1b')
            local progress = t_before / s
            if progress >= 1 or (hand_data and hand_data.is_full and db_hand.gcd1b_marker_hide_inactive) then
                frame.gcd1b_marker:Hide()
            else
                frame.gcd1b_marker:Show()
            end
            local frac_b = db_hand.gcd1b_marker_fractional_height or 0.5
            local offset = progress * w * -1
            local v_offset = h * frac_b
            frame.gcd1b_marker:SetStartPoint("BOTTOMRIGHT", offset, 0)
            frame.gcd1b_marker:SetEndPoint("BOTTOMRIGHT", offset, v_offset)
        end
    else
        frame.gcd1b_marker:Hide()
    end
end

---@param hand string
function ST:needs_range_string(hand)
    local db = self:get_hand_table(hand)
    if not db then return false end
    if db.left_text_enabled and db.left_text_key == "range_finder" then
        return true
    elseif db.center_text_enabled and db.center_text_key == "range_finder" then
        return true
    elseif db.right_text_enabled and db.right_text_key == "range_finder" then
        return true
    end
    return false
end

---@param font_string table
---@param enabled boolean
---@param hide_inactive boolean
---@param is_full boolean
---@param text string
local function update_bar_text_slot(font_string, enabled, hide_inactive, is_full, text)
    if not font_string then
        return
    end
    if enabled and not (hide_inactive and is_full) then
        if font_string._st_last_text ~= text then
            font_string._st_last_text = text
            font_string:SetText(text)
        end
        if font_string._st_shown ~= true then
            font_string._st_shown = true
            font_string:Show()
        end
    else
        if font_string._st_shown ~= false then
            font_string._st_shown = false
            font_string:Hide()
        end
    end
end

---@param hand string
---@param now? number
function ST:set_bar_texts(hand, now)
    if not self:bar_is_built(hand) then
        return
    end
    -- Function to set the requisite texts on the bar.
    local frame = self:get_visuals_frame(hand)
    if not frame then return end
    local hand_tab = self[hand]
    if not hand_tab then return end
    if hand_tab.engine_dead then
        -- H1-render: an explicit degraded label instead of blank/pretend values.
        if frame.left_text then frame.left_text:Hide() end
        if frame.right_text then frame.right_text:Hide() end
        if frame.center_text then
            if frame.center_text._st_last_text ~= "engine offline" then
                frame.center_text._st_last_text = "engine offline"
                frame.center_text:SetText("engine offline")
            end
            frame.center_text:Show()
        end
        return
    end
    if hand_tab.is_paused then return end
    local db = self:get_hand_table(hand)
    if not db then return end
    -- The caller's clock when it has one (the tick reads it once at the top), else read it
    -- here. api.get_time() is two C calls on every client with GetTimePreciseSec (the
    -- precise read plus the GetTime() domain reference), so a per-tick caller hands its
    -- own reading through instead of paying for a second pair.
    local t = now
    if type(t) ~= "number" then
        t = st.api.get_time()
    end
    ---@cast t number
    local speed = hand_tab.speed
    local ends_at = hand_tab.ends_at
    local timer = type(ends_at) == "number" and max(0, ends_at - t) or nil

    local rounded_speed = type(speed) == "number" and st.utils.simple_round(speed, 0.1) or nil
    if hand_tab._last_rounded_speed ~= rounded_speed or hand_tab._last_speed_str == nil then
        hand_tab._last_rounded_speed = rounded_speed
        hand_tab._last_speed_str = type(rounded_speed) == "number" and format("%.1f", rounded_speed) or ""
    end

    local rounded_timer = type(timer) == "number" and st.utils.simple_round(timer, 0.1) or nil
    if hand_tab._last_rounded_timer ~= rounded_timer or hand_tab._last_timer_str == nil then
        hand_tab._last_rounded_timer = rounded_timer
        hand_tab._last_timer_str = type(rounded_timer) == "number" and format("%.1f", rounded_timer) or ""
    end

    local lookup = self.bar_text_lookup
    if not lookup then
        lookup = {}
        self.bar_text_lookup = lookup
    end
    lookup.attack_speed = hand_tab._last_speed_str
    lookup.swing_timer = hand_tab._last_timer_str
    lookup.range_finder = nil

    if self:needs_range_string(hand) then
        local raw_min = self.target_min_range
        local raw_max = self.target_max_range
        if hand_tab._last_min_range ~= raw_min or hand_tab._last_max_range ~= raw_max
            or hand_tab._last_range_str == nil then
            hand_tab._last_min_range = raw_min
            hand_tab._last_max_range = raw_max
            if raw_min == nil and raw_max == nil then
                hand_tab._last_range_str = ""
            elseif raw_min == nil then
                hand_tab._last_range_str = format("N/A - %s", tostring(raw_max))
            elseif raw_max == nil then
                hand_tab._last_range_str = format("%s - N/A", tostring(raw_min))
            else
                hand_tab._last_range_str = format("%s - %s", tostring(raw_min), tostring(raw_max))
            end
        end
        lookup.range_finder = hand_tab._last_range_str
    end

    update_bar_text_slot(frame.left_text, db.left_text_enabled, db.left_text_hide_inactive, hand_tab.is_full,
        lookup[db.left_text_key])
    update_bar_text_slot(frame.center_text, db.center_text_enabled, db.center_text_hide_inactive, hand_tab.is_full,
        lookup[db.center_text_key])
    update_bar_text_slot(frame.right_text, db.right_text_enabled, db.right_text_hide_inactive, hand_tab.is_full,
        lookup[db.right_text_key])
end

---@param hand string
function ST:set_deadzone_width(hand)
    if not self:bar_is_built(hand) then
        return
    end
    -- st.utils.print_msg('call to set deadzone width for '..hand)
    local db = self:get_hand_table(hand)
    local vf = self:get_visuals_frame(hand)
    local frame = vf and vf.deadzone
    if not frame or not db then
        return
    end
    local hand_tab = self[hand]
    local speed = hand_tab and hand_tab.speed
    if type(speed) ~= "number" or speed <= 0 then
        -- No engine cycle to scale against (the inert stand-in): hide, never divide nil.
        frame:Hide()
        return
    end
    local db_shared = self.db and self.db.profile
    local latency_ms = (self.latency and self.latency.world_ms) or 0
    local scale_factor = (db_shared and db_shared.deadzone_scale_factor) or 1.0
    local frac = ((latency_ms / 1000) / speed) * scale_factor
    local w = self:get_bar_visuals_width_and_height(hand)
    ---@cast w number
    frame:SetWidth(max(1, frac * w))

    -- Determine if to show or hide.
    if not db.enable_deadzone then
        frame:Hide()
        return
    end
    if db.deadzone_hide_inactive and hand_tab and hand_tab.is_full then
        frame:Hide()
        return
    end
    frame:Show()
end

---@param hand string
---@param color_table? table
function ST:set_bar_color(hand, color_table)
    if not self:bar_is_built(hand) then
        return
    end
    local db = self:get_hand_table(hand)
    local frame = self:get_visuals_frame(hand)
    if not frame or not frame.bar or not db then
        return
    end

    -- If given a manual color, set that.
    if color_table then
        frame.bar:SetVertexColor(
            unpack(color_table)
        )
        return
    end

    -- If a class override exists, use it.
    local result = false
    local class = self[self.player_class]
    if type(class) == "table" and class.set_bar_color then
        result = class.set_bar_color(self, hand)
    end

    -- If no special behaviour was triggered, revert to the default.
    if not result then
        frame.bar:SetVertexColor(
            self:convert_color(db.bar_color_default)
        )
    end
end

--=========================================================================================
-- D3: generic combo-point pips (frozen contract for the parallel druid lane)
--
--   local pips = ST:new_pips(parent, opts)
--     -> a frame with :set(count 0-5) and :glow_full(bool)
--
-- Five-rect row (verify_bank D3 row: the Wago feral-pack standard). Filled pips take
-- opts.color (default gold), empty pips the same hue dimmed; glow_full(true) arms the
-- gold pulse (LibCustomGlow PixelGlow), shown while the count is full. All opts are
-- optional: count, size, gap, point, x, y, color, empty_color, glow_color (0-255 rgb
-- + 0-1 alpha arrays), texture, and design = false | { key, title, save, reset }.
-- set() is nil-safe: a non-number reads as 0 (empty row, never stale pips).
--=========================================================================================
local PIPS_COUNT = 5
local PIPS_SIZE = 10
local PIPS_GAP = 2
local PIPS_COLOR = { 255, 210, 64, 1 }        -- filled pip: gold (the D3 standard)
local PIPS_EMPTY_ALPHA = 0.15                 -- empty pip: the same hue, dimmed
local PIPS_GLOW_LINES = 8
local PIPS_GLOW_FREQUENCY = 0.5
local PIPS_GLOW_LENGTH = 8
local PIPS_GLOW_THICKNESS = 1

local pips_serial = 0

---@param parent table
---@param opts? table
function ST:new_pips(parent, opts)
    if type(parent) ~= "table" or type(parent.CreateTexture) ~= "function" then
        return nil
    end
    opts = opts or {}
    local count = floor(tonumber(opts.count) or PIPS_COUNT)
    if count < 1 then count = 1 end
    local size = tonumber(opts.size) or PIPS_SIZE
    local gap = tonumber(opts.gap) or PIPS_GAP

    pips_serial = pips_serial + 1
    local frame = CreateFrame("Frame", nil, parent)
    local total_w = count * size + (count - 1) * gap
    frame:SetSize(total_w, size)
    local point = opts.point or "BOTTOM"
    local x = tonumber(opts.x) or 0
    local y = tonumber(opts.y) or 0
    frame:SetPoint(point, parent, point, x, y)

    -- convert_color takes a 0-255 RGBA table and returns FOUR values (main.lua:195
    -- unpacks it), never a table: the earlier table-style read indexed a number and the
    -- missing `fill` local made it unpack(nil), which threw inside every pips build.
    local fill = opts.color or PIPS_COLOR
    local fill_r, fill_g, fill_b, fill_a = self:convert_color(fill)
    local empty_r, empty_g, empty_b, empty_a
    if opts.empty_color then
        empty_r, empty_g, empty_b, empty_a = self:convert_color(opts.empty_color)
    else
        empty_r, empty_g, empty_b = fill_r, fill_g, fill_b
        empty_a = PIPS_EMPTY_ALPHA
    end

    local cells = {}
    for i = 1, count do
        local cell = frame:CreateTexture(nil, "ARTWORK")
        if opts.texture then
            cell:SetTexture(opts.texture)
        else
            cell:SetColorTexture(1, 1, 1, 1)
        end
        cell:SetSize(size, size)
        cell:SetPoint("LEFT", frame, "LEFT", (i - 1) * (size + gap), 0)
        cells[i] = cell
    end

    local state = { current = 0, glow = false, glowing = false }

    local function glow_update()
        local want = state.glow and state.current >= count
        if want and not state.glowing then
            state.glowing = true
            if LCG and LCG.PixelGlow_Start then
                local gr, gg, gb, ga = self:convert_color(opts.glow_color or PIPS_COLOR)
                LCG.PixelGlow_Start(frame, { gr, gg, gb, ga or 1 },
                    PIPS_GLOW_LINES, PIPS_GLOW_FREQUENCY, PIPS_GLOW_LENGTH,
                    PIPS_GLOW_THICKNESS, 0, 0, false)
            end
        elseif not want and state.glowing then
            state.glowing = false
            if LCG and LCG.PixelGlow_Stop then
                LCG.PixelGlow_Stop(frame)
            end
        end
    end

    ---@param n number
    local function pips_set(n)
        n = floor((tonumber(n) or 0) + 0.5)
        if n < 0 then n = 0 elseif n > count then n = count end
        state.current = n
        for i = 1, count do
            local cell = cells[i]
            if i <= n then
                cell:SetVertexColor(fill_r, fill_g, fill_b, fill_a or 1)
            else
                cell:SetVertexColor(empty_r, empty_g, empty_b, empty_a or 1)
            end
        end
        glow_update()
    end

    ---@param on boolean
    local function pips_glow(on)
        state.glow = on == true
        glow_update()
    end

    -- The contract is called colon-style (pips:set(3) / pips:glow_full(true)), so the
    -- attached methods drop the self argument; the inner helpers stay (n) / (on).
    ---@param _ table
    ---@param n number
    frame.set = function(_, n) pips_set(n) end
    ---@param _ table
    ---@param on boolean
    frame.glow_full = function(_, on) pips_glow(on) end

    pips_set(0)

    -- Design target (C6): every new widget registers so design mode can select/move it.
    -- opts.design = false opts out; a caller table supplies key/title and (optionally)
    -- its own save/reset db seam. Without them the drop centres the row on the offsets
    -- (session-only) and reset re-anchors it to its construction point.
    local dm = st.designmode
    local design = opts.design
    if design ~= false and dm and dm.registry then
        local dcfg = type(design) == "table" and design or {}
        local key = dcfg.key or ("pips_" .. pips_serial)
        local desc = {
            key = key,
            title = dcfg.title or "Combo points",
            get_frame = function() return frame end,
            save = dcfg.save or function(sx, sy)
                local scale = frame:GetScale() or 1
                if scale <= 0 then scale = 1 end
                frame:ClearAllPoints()
                frame:SetPoint("CENTER", UIParent, "CENTER", sx / scale, sy / scale)
            end,
            reset = dcfg.reset or function()
                frame:ClearAllPoints()
                frame:SetPoint(point, parent, point, x, y)
            end,
        }
        local _, err = dm.registry:register(desc)
        if err then
            st.utils.print_msg("Design mode: pips element not registered - " .. tostring(err))
        end

        -- Snap-to-row template (C6): the row's own cells join the drag magnets, so a
        -- dragged element can land on the pip rhythm. The slots are reused per tick.
        if dm.register_template and st.design and st.design.row_boxes then
            -- The row's cells sit centred on the frame: the first pip's centre is half a
            -- pip in from the frame's left edge.
            local base = st.design.row_boxes(count, size, gap, (size - total_w) / 2, 0, "x")
            local slots = {}
            for i = 1, count do
                slots[i] = { l = 0, r = 0, t = 0, b = 0 }
            end
            dm.register_template({
                id = key .. "_cells",
                get_cells = function()
                    -- Degenerate geometry (size <= 0) leaves row_boxes without cells:
                    -- return nil, the template's "not readable" contract, instead of
                    -- indexing a nil table from inside the design-mode drag handler.
                    if not base then return nil end
                    local up_scale = (UIParent and UIParent.GetEffectiveScale) and UIParent:GetEffectiveScale() or 1
                    local s = (frame:GetEffectiveScale() or 1) / (up_scale > 0 and up_scale or 1)
                    local cx, cy = frame:GetCenter()
                    local ux, uy = 0, 0
                    if UIParent and UIParent.GetCenter then
                        ux, uy = UIParent:GetCenter()
                    end
                    if not (cx and cy and ux and uy) then return nil end
                    local ox, oy = cx * s - ux, cy * s - uy
                    for i = 1, count do
                        local b, c = base[i], slots[i]
                        c.l = ox + b.l * s
                        c.r = ox + b.r * s
                        c.t = oy + b.t * s
                        c.b = oy + b.b * s
                    end
                    return slots
                end,
            })
        end
    end

    return frame
end

--=========================================================================================
-- Combo points (v2.2.8, operator order): shared three-style widget for rogue + feral
-- druid. ONE factory, both classes (classes/rogue.lua + classes/druid.lua supply only
-- the parent anchor frame, the enable/style keys and their driver ticks).
--
--   local widget = ST:new_combo_points(parent, opts)
--     opts: style ("pips" | "segments" | "bar", default "segments"), size/gap/height,
--           point/x/y, color/empty_color (0-255), texture, design = { key, title }
--     methods (colon-callable, self dropped exactly like new_pips):
--       widget:set(n) / widget:set_readable(n)  readable count; non-number or a
--           secret-flagged value paints the UNKNOWN face, never a fake 0
--       widget:set_raw(value, restricted)       segments/bar feed the RAW value to
--           real StatusBars (the power-bar sink, power_bar.lua paint()); pips treats
--           restricted as unknown (its arithmetic cannot consume an opaque value)
--       widget:set_unknown()                    explicit unknown face (dim grey)
--       widget:set_style(style)                 switch subgroup, repainting last state
--       widget:glow_full(on)                    pips 5-point glow (readable only)
--
-- WHY segments is the default: branch-verified 2026-12-13 (bench/
-- buildout228_combo_points_2026-12-13.md Step 1). On origin/forever
-- UnitDocumentation.lua marks UnitPower SecretWhenUnitPowerRestricted (:2732-2734),
-- UnitPowerMax SecretWhenUnitPowerMaxRestricted (:2801-2803) AND GetComboPoints
-- SecretWhenUnitPowerRestricted (:91-93) -- there is no verified secret-safe player
-- combo read, so no compat wrapper was added. A restricted read is opaque: pips:set
-- arithmetic (floor((tonumber(n) or 0) + 0.5) above) raises on it. StatusBars may
-- RECEIVE it client-side (SetMinMaxValues/SetValue, BarValue aspect -- the power-bar
-- contract), so each segment i is a StatusBar with constant min/max (i-1, i) fed the
-- raw value: the CLIENT fills it, Lua never compares the value. On classic_era the
-- same entries carry no Secret annotation (UnitDocumentation.lua:1615,1678; no
-- GetComboPoints entry) and the raw path is a plain readable render.
--=========================================================================================
ST.COMBO_POINT_STYLES = {
    pips = "Pips",
    segments = "Segments",
    bar = "Bar",
}
ST.COMBO_POINT_STYLE_DEFAULT = "segments"
ST.COMBO_POINT_COUNT = 5

---@param parent table
---@param opts? table
function ST:new_combo_points(parent, opts)
    if type(parent) ~= "table" or type(parent.CreateTexture) ~= "function" then
        return nil
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end
    opts = opts or {}
    local count = ST.COMBO_POINT_COUNT
    local size = tonumber(opts.size) or PIPS_SIZE
    local gap = tonumber(opts.gap) or PIPS_GAP
    local height = tonumber(opts.height) or size
    if size <= 0 then size = PIPS_SIZE end
    if height <= 0 then height = size end
    if gap < 0 then gap = 0 end
    local total_w = count * size + (count - 1) * gap

    ---@param style string|number|nil
    ---@return string
    local function normalize_style(style)
        if style == "pips" or style == "segments" or style == "bar" then
            return style
        end
        return ST.COMBO_POINT_STYLE_DEFAULT
    end

    ---@param value table|string|number|boolean|nil
    ---@return boolean
    local function value_is_secret(value)
        local api = st.api ---@type STApi
        if api and type(api.is_secret) == "function" then
            local ok, answer = pcall(api.is_secret, value)
            if ok and answer == true then
                return true
            end
        end
        return false
    end

    -- Colour conversion mirrors new_pips (convert_color returns FOUR values); a
    -- missing/broken converter degrades to the same gold constants, never nil.
    local fill_r, fill_g, fill_b, fill_a = 1, 210 / 255, 64 / 255, 1
    if type(self.convert_color) == "function" then
        local ok, r, g, b, a = pcall(self.convert_color, self, opts.color or PIPS_COLOR)
        if ok and type(r) == "number" then
            ---@cast g number
            ---@cast b number
            fill_r, fill_g, fill_b, fill_a = r, g, b, a or 1
        end
    end
    local empty_r, empty_g, empty_b, empty_a = fill_r, fill_g, fill_b, PIPS_EMPTY_ALPHA
    if opts.empty_color and type(self.convert_color) == "function" then
        local ok, r, g, b, a = pcall(self.convert_color, self, opts.empty_color)
        if ok and type(r) == "number" then
            ---@cast g number
            ---@cast b number
            empty_r, empty_g, empty_b, empty_a = r, g, b, a or PIPS_EMPTY_ALPHA
        end
    end
    local texture = fetch_statusbar_texture(opts.texture)

    local point = opts.point or "BOTTOMLEFT"
    -- v2.3.0 (agent P1-1): callers may anchor to a frame other than the
    -- parent (rogue/druid combos hang under the power bar, which itself
    -- owns the band under the anchor). Defaults keep the parent anchoring.
    local relative_to = opts.relative_to or parent
    local relative_point = opts.relative_point or point
    local x = tonumber(opts.x) or 0
    local y = tonumber(opts.y) or 0
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(total_w, height)
    -- v2.3.0: one canonical anchor setter (design reset + live power-bar
    -- re-point reuse it so the natural anchor always stays the source of truth).
    -- Dot form with an explicit receiver name: every call site passes this same
    -- frame (colon-call convention), and `anchored` avoids shadowing the outer
    -- method's `self` (the ST addon object).
    ---@param anchored boolean
    ---@param point_name? string
    ---@param relative? table
    ---@param anchor_rel_point? string
    ---@param xx? number
    ---@param yy? number
    function frame.set_anchor(anchored, point_name, relative, anchor_rel_point, xx, yy)
        point_name = point_name or "BOTTOMLEFT"
        relative = relative or parent
        anchor_rel_point = anchor_rel_point or point_name
        xx = tonumber(xx) or 0
        yy = tonumber(yy) or 0
        frame.combo_anchor_point = point_name
        frame.combo_anchor_relative = relative
        frame.combo_anchor_relative_point = anchor_rel_point
        frame.combo_anchor_x = xx
        frame.combo_anchor_y = yy
        if type(anchored.ClearAllPoints) == "function" then
            anchored:ClearAllPoints()
        end
        anchored:SetPoint(point_name, relative, anchor_rel_point, xx, yy)
    end
    frame:set_anchor(point, relative_to, relative_point, x, y)
    if type(frame.EnableMouse) == "function" then
        frame:EnableMouse(false)
    end

    -- Style "pips": five rects, the new_pips geometry and colours.
    local cells = {}
    for i = 1, count do
        local cell = frame:CreateTexture(nil, "ARTWORK")
        if opts.texture then
            cell:SetTexture(opts.texture)
        else
            cell:SetColorTexture(1, 1, 1, 1)
        end
        cell:SetSize(size, size)
        cell:SetPoint("LEFT", frame, "LEFT", (i - 1) * (size + gap), 0)
        cells[i] = cell
    end

    -- Style "segments": five mini StatusBars over dark tracks. Segment i keeps the
    -- CONSTANT range (i-1, i); the raw combo value is fed to SetValue and the client
    -- decides full/empty -- no Lua comparison ever touches the value.
    local segments = {}
    for i = 1, count do
        local track = frame:CreateTexture(nil, "BACKGROUND")
        track:SetColorTexture(0, 0, 0, 0.45)
        track:SetSize(size, height)
        track:SetPoint("LEFT", frame, "LEFT", (i - 1) * (size + gap), 0)
        local seg = CreateFrame("StatusBar", nil, frame)
        seg:SetSize(size, height)
        seg:SetPoint("LEFT", frame, "LEFT", (i - 1) * (size + gap), 0)
        seg:SetStatusBarTexture(texture)
        seg:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
        seg:SetMinMaxValues(0, 1)
        seg:SetValue(0)
        if type(seg.EnableMouse) == "function" then
            seg:EnableMouse(false)
        end
        segments[i] = seg
    end

    -- Style "bar": one 0-5 StatusBar over a dark track, plus the numeric text.
    local bar_track = frame:CreateTexture(nil, "BACKGROUND")
    bar_track:SetColorTexture(0, 0, 0, 0.45)
    bar_track:SetSize(total_w, height)
    bar_track:SetPoint("LEFT", frame, "LEFT", 0, 0)
    local bar = CreateFrame("StatusBar", nil, frame)
    bar:SetSize(total_w, height)
    bar:SetPoint("LEFT", frame, "LEFT", 0, 0)
    bar:SetStatusBarTexture(texture)
    bar:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
    bar:SetMinMaxValues(0, 5)
    bar:SetValue(0)
    if type(bar.EnableMouse) == "function" then
        bar:EnableMouse(false)
    end
    local text = bar:CreateFontString(nil, "OVERLAY")
    if text and type(st.utils) == "table" and type(st.utils.apply_font) == "function" then
        pcall(st.utils.apply_font, text, nil, 12, "")
    end
    if text and type(text.SetPoint) == "function" then
        text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    end
    if text and type(text.SetJustifyH) == "function" then
        text:SetJustifyH("CENTER")
    end
    if text and type(text.SetTextColor) == "function" then
        text:SetTextColor(1, 1, 1, 1)
    end
    -- v2.3.0 consistency: white bar text over the coloured fill carries the
    -- same black 1px shadow as the power-bar value text (power_bar.lua);
    -- guarded so stubs/clients without the setters paint shadowless.
    if text and type(text.SetShadowColor) == "function" then
        pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    end
    if text and type(text.SetShadowOffset) == "function" then
        pcall(text.SetShadowOffset, text, 1, -1)
    end

    local state = {
        style = normalize_style(opts.style),
        style_painted = false, -- S7 latch: set_style repaints only on a real switch
        mode = "unknown", -- "unknown" | "readable" | "raw"
        n = nil,
        value = nil,
        restricted = false,
        glow_on = false,
        glowing = false,
        readable_latch_key = nil, -- F2 latch: last painted readable "<style>:<n>" (repaint only on change)
        unknown_latch_style = nil, -- F2 latch: style the unknown face was last painted in
    }

    local function glow_stop()
        if state.glowing then
            state.glowing = false
            if LCG and type(LCG.PixelGlow_Stop) == "function" then
                pcall(LCG.PixelGlow_Stop, frame)
            end
        end
    end

    local function glow_update()
        local want = state.glow_on and state.mode == "readable"
            and type(state.n) == "number" and state.n >= count
        if want and not state.glowing then
            state.glowing = true
            if LCG and type(LCG.PixelGlow_Start) == "function" then
                pcall(LCG.PixelGlow_Start, frame, { fill_r, fill_g, fill_b, fill_a or 1 },
                    PIPS_GLOW_LINES, PIPS_GLOW_FREQUENCY, PIPS_GLOW_LENGTH,
                    PIPS_GLOW_THICKNESS, 0, 0, false)
            end
        elseif not want then
            glow_stop()
        end
    end

    -- Unknown face (house convention): dim grey everywhere + "--" on the bar text.
    -- Distinct from filled (solid gold) and from empty (near-invisible gold), so an
    -- unreadable/restricted pips read never masquerades as 0.
    local function paint_unknown()
        -- F2 latch: already showing the unknown face in this style - the
        -- constants/text persist, so repainting every tick only churns. The
        -- style is part of the latch, so a style switch repaints first.
        if state.mode == "unknown" and state.unknown_latch_style == state.style then
            glow_stop()
            return
        end
        state.unknown_latch_style = state.style
        state.mode = "unknown"
        state.n = nil
        state.value = nil
        state.restricted = false
        frame.combo_unknown = true
        frame.combo_mode = "unknown"
        frame.combo_restricted = false
        frame.combo_count = nil
        for i = 1, count do
            cells[i]:SetVertexColor(0.55, 0.55, 0.55, 0.5)
            segments[i]:SetStatusBarColor(0.55, 0.55, 0.55, 0.5)
            segments[i]:SetMinMaxValues(0, 1)
            segments[i]:SetValue(0)
        end
        bar:SetStatusBarColor(0.55, 0.55, 0.55, 0.5)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        if text then text:SetText("--"); text:Show() end
        glow_stop()
    end

    -- Readable paint: n is a proven Lua number (the caller number-guards and the
    -- secret probe passed), so arithmetic here is the sanctioned readable path.
    ---@param n number?
    local function paint_readable(n)
        n = floor((n --[[@as number]]) + 0.5)
        if n < 0 then n = 0 elseif n > count then n = count end
        -- F2 latch: same mode+n+style already painted - skip the repaint.
        -- glow_update still runs (a glow toggle since the last paint must
        -- take effect); the style is part of the key, so a style switch
        -- (set_style clears by changing state.style before its repaint)
        -- always repaints. paint_raw stays unlatched: a restricted value
        -- cannot be compared and must repaint raw every tick.
        local latch_key = state.style .. ":" .. n
        if state.mode == "readable" and state.readable_latch_key == latch_key then
            glow_update()
            return
        end
        state.readable_latch_key = latch_key
        state.mode = "readable"
        state.n = n
        state.value = n
        state.restricted = false
        frame.combo_unknown = false
        frame.combo_mode = "readable"
        frame.combo_restricted = false
        frame.combo_count = n
        for i = 1, count do
            if i <= n then
                cells[i]:SetVertexColor(fill_r, fill_g, fill_b, fill_a or 1)
            else
                cells[i]:SetVertexColor(empty_r, empty_g, empty_b, empty_a or 1)
            end
            segments[i]:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
            segments[i]:SetMinMaxValues(i - 1, i)
            segments[i]:SetValue(n)
        end
        bar:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
        bar:SetMinMaxValues(0, count)
        bar:SetValue(n)
        -- Readable mode: the pips/segments/bar ARE the readout; the count
        -- text over them was pure duplication (removed 2026-12-17). The text
        -- surface stays for the unknown/restricted faces, where it is the
        -- only readable readout.
        if text then text:Hide() end
        glow_update()
    end

    -- Raw paint (segments/bar styles): the value goes straight to the StatusBar
    -- sinks and, while restricted, straight to SetText -- exactly the power-bar
    -- contract. NO comparison, division or format touches a restricted value; the
    -- ranges are constants. For the pips style a restricted/secret value is the
    -- unknown face instead (pips arithmetic is the banned pattern there).
    ---@param value table|string|number|boolean|nil
    ---@param restricted? boolean
    local function paint_raw(value, restricted)
        if value == nil then
            paint_unknown()
            return
        end
        ---@cast value number
        if state.style == "pips" then
            if restricted == true or type(value) ~= "number" or value_is_secret(value) then
                paint_unknown()
            else
                paint_readable(value)
            end
            return
        end
        state.readable_latch_key = nil
        state.unknown_latch_style = nil
        state.mode = "raw"
        state.value = value
        state.restricted = restricted == true
        state.n = nil
        frame.combo_unknown = false
        frame.combo_mode = "raw"
        frame.combo_restricted = state.restricted == true
        frame.combo_count = nil
        for i = 1, count do
            segments[i]:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
            segments[i]:SetMinMaxValues(i - 1, i)
            segments[i]:SetValue(value)
        end
        -- Pips cells ride along only when readable (they are hidden in this style;
        -- a later style switch repaints from state, so leave them on the last
        -- readable face rather than computing from a possibly opaque value).
        bar:SetStatusBarColor(fill_r, fill_g, fill_b, fill_a or 1)
        bar:SetMinMaxValues(0, count)
        bar:SetValue(value)
        if text then
            if restricted == true or value_is_secret(value) then
                text:SetText(value --[[@as string]])
                text:Show()
            else
                -- Readable raw value: the bar/segments show it; no text
                -- duplicate (2026-12-17).
                text:Hide()
            end
        end
        glow_stop()
    end

    ---@param n number?
    local function paint_readable_or_unknown(n)
        if type(n) ~= "number" or value_is_secret(n) then
            paint_unknown()
        else
            paint_readable(n)
        end
    end

    ---@param style string
    local function show_only(style)
        local show_pips = style == "pips"
        for i = 1, count do
            if show_pips then cells[i]:Show() else cells[i]:Hide() end
            if style == "segments" then segments[i]:Show() else segments[i]:Hide() end
        end
        if style == "bar" then
            bar:Show()
            bar_track:Show()
        else
            bar:Hide()
            bar_track:Hide()
        end
    end

    ---@param style string?
    local function set_style(style)
        -- S7 latch (audit228 polish): both class drivers call set_style every
        -- tick before painting the value. A same-style call must not repaint:
        -- the caller's set/set_raw in the same tick repaints the value, so
        -- only a real style switch (or the first build paint) shows/repaints.
        local normalized = normalize_style(style)
        if state.style_painted and state.style == normalized then
            return
        end
        state.style = normalized
        state.style_painted = true
        frame.combo_style = state.style
        show_only(state.style)
        if state.mode == "readable" then
            paint_readable(state.n)
        elseif state.mode == "raw" then
            paint_raw(state.value, state.restricted)
        else
            paint_unknown()
        end
    end

    frame.combo_cells = cells
    frame.combo_segments = segments
    frame.combo_bar = bar
    frame.combo_text = text
    frame.combo_style = state.style
    frame.combo_unknown = true
    frame.combo_mode = "unknown"
    frame.combo_restricted = false
    frame.combo_count = nil

    ---@param _ table
    ---@param n number?
    frame.set = function(_, n) paint_readable_or_unknown(n) end
    ---@param _ table
    ---@param n number?
    frame.set_readable = function(_, n) paint_readable_or_unknown(n) end
    ---@param _ table
    ---@param value table|string|number|boolean|nil
    ---@param restricted boolean?
    frame.set_raw = function(_, value, restricted) paint_raw(value, restricted) end
    ---@param _ table
    frame.set_unknown = function(_) paint_unknown() end
    ---@param _ table
    ---@param style string?
    frame.set_style = function(_, style) set_style(style) end
    ---@param _ table
    ---@param on boolean
    frame.glow_full = function(_, on)
        state.glow_on = on == true
        glow_update()
    end

    set_style(state.style)

    -- Design target (same seam as new_pips): opts.design = false opts out; a caller
    -- table supplies key/title (and optionally its own save/reset). Registration
    -- prefers DM.register_element, falling back to the registry new_pips uses.
    local dm = st.designmode
    local design = opts.design
    if design ~= false and dm then
        local dcfg = type(design) == "table" and design or {}
        local desc = {
            key = dcfg.key or "combo_points",
            title = dcfg.title or "Combo Points",
            get_frame = function() return frame end,
            save = dcfg.save or function(sx, sy)
                local scale = frame:GetScale() or 1
                if scale <= 0 then scale = 1 end
                frame:ClearAllPoints()
                frame:SetPoint("CENTER", UIParent, "CENTER", sx / scale, sy / scale)
            end,
            reset = dcfg.reset or function()
                frame:set_anchor(frame.combo_anchor_point, frame.combo_anchor_relative,
                    frame.combo_anchor_relative_point, frame.combo_anchor_x, frame.combo_anchor_y)
            end,
        }
        if type(dm.register_element) == "function" then
            -- register_element prints its own one-line notice on refusal.
            dm.register_element(desc)
        elseif dm.registry and type(dm.registry.register) == "function" then
            local _, err = dm.registry:register(desc)
            if err then
                st.utils.print_msg("Design mode: combo points element not registered - " .. tostring(err))
            end
        end
    end

    return frame
end


if st.debug then st.utils.print_msg('-- Parsed bars.lua module correctly') end
