-- tests/power_bar_state.lua: offline tests for power_bar.lua - the primary-resource
-- bar under the bottom-most visible melee swing bar.
--
-- One instrumented frame sandbox (fake CreateFrame/UIParent and a stubbed st.api)
-- records every draw call, so the module's pure rules, frame creation, anchor choice,
-- layout, power-type colours, text, hide paths, event filter and the restricted
-- (secret) paint path are checked against the REAL module code.
--
-- THE SECRET CONTRACT (WoW Forever / Mainline-code clients): UnitPower and UnitPowerMax
-- are SecretWhenUnitPowerRestricted / SecretWhenUnitPowerMaxRestricted
-- (origin/forever Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua
-- ~2732-2747 / ~2801-2824). A StatusBar accepts those opaque values directly:
-- SetMinMaxValues and SetValue are SecretArguments = "AllowedWhenTainted" with
-- SecretArgumentsAddAspect = { Enum.SecretAspect.BarValue }
-- (SimpleStatusBarAPIDocumentation.lua ~229-236 / ~354-361), which is exactly what
-- Blizzard's own mana bar does (Blizzard_UnitFrame/Mainline/UnitFrame.lua:948-970 on
-- origin/forever). So the bar must hand the RAW readings to the StatusBar, never compare,
-- fraction or format them, and must stay visible while the client hides the number.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/power_bar_state.lua  (any cwd works; ROOT follows arg[0]).

local script_dir = (arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = script_dir .. "/../"

local checks, failures = 0, 0
local function check(cond, label)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL  " .. label) end
end
local function eq(got, want, label)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end
local function near(got, want, tol, label)
    checks = checks + 1
    if type(got) ~= "number" or math.abs(got - want) > (tol or 1e-9) then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end

--=========================================================================================
-- Frame sandbox
--=========================================================================================
local created = {}
local by_name = {}
local function record_statusbar(region, method, entry)
    entry.method = method
    region.statusbar_log = region.statusbar_log or {}
    local log = region.statusbar_log
    log[#log + 1] = entry
end
local function new_region(kind, name, parent)
    local r = {
        kind = kind, name = name, parent = parent,
        shown = true, width = 200, height = 14, frame_level = 10,
        points = {}, scripts = {}, events = {},
        -- Screen rect: the client answers GetLeft/GetBottom for a laid-out frame, and the
        -- power bar compares that rect (a moved owning bar re-points it).
        left = 0, bottom = 0, setpoint_count = 0,
    }
    function r:SetSize(w, h) self.width, self.height = w, h end
    function r:SetWidth(w) self.width = w end
    function r:SetHeight(h) self.height = h end
    function r:GetWidth() return self.width end
    function r:GetHeight() return self.height end
    function r:GetLeft() return self.left end
    function r:GetBottom() return self.bottom end
    function r:SetPoint(point, relative, relative_point, x, y)
        self.setpoint_count = self.setpoint_count + 1
        -- Append (client semantics): a frame carries several points; index 1 stays
        -- the first point the bar tests read after a ClearAllPoints re-point.
        self.points[#self.points + 1] = { point = point, relative = relative,
            relative_point = relative_point, x = x, y = y }
    end
    function r:GetPoint(index)
        local p = self.points[index or 1]
        if not p then return nil end
        return p.point, p.relative, p.relative_point, p.x, p.y
    end
    function r:ClearAllPoints() self.points = {} end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown end
    function r:SetFrameStrata(strata) self.strata = strata end
    function r:SetFrameLevel(level) self.frame_level = level end
    function r:GetFrameLevel() return self.frame_level end
    function r:SetScript(event, fn) self.scripts[event] = fn end
    function r:GetScript(event) return self.scripts[event] end
    function r:RegisterEvent(event) self.events[event] = true end
    function r:EnableMouse() end
    function r:CreateTexture()
        local t = new_region("Texture", nil, self)
        self.textures = self.textures or {}
        self.textures[#self.textures + 1] = t
        return t
    end
    function r:CreateFontString()
        local f = new_region("FontString", nil, self)
        self.fontstrings = self.fontstrings or {}
        self.fontstrings[#self.fontstrings + 1] = f
        return f
    end
    function r:SetAllPoints() end
    function r:SetColorTexture(rr, gg, bb, aa) self.color = { rr, gg, bb, aa } end
    function r:SetTextColor(rr, gg, bb, aa) self.text_color = { rr, gg, bb, aa } end
    function r:SetShadowColor(rr, gg, bb, aa) self.shadow_color = { rr, gg, bb, aa } end
    function r:SetShadowOffset(xo, yo) self.shadow_offset = { xo, yo } end
    function r:SetJustifyH(justify) self.justify = justify end
    function r:SetText(text) self.text = text; self.text_sets = (self.text_sets or 0) + 1 end
    -- StatusBar surface: the fill is a REAL StatusBar, and one instrumented log proves
    -- what a paint hands it (the restricted case hands the raw secret values through).
    function r:SetStatusBarTexture(asset) self.statusbar_texture = asset end
    function r:SetStatusBarColor(rr, gg, bb, aa)
        self.statusbar_color = { rr, gg, bb, aa }
        record_statusbar(self, "SetStatusBarColor", { r = rr, g = gg, b = bb, a = aa })
    end
    function r:SetMinMaxValues(min_value, max_value)
        self.min_value, self.max_value = min_value, max_value
        record_statusbar(self, "SetMinMaxValues", { min = min_value, max = max_value })
    end
    function r:SetValue(value, interpolation)
        self.value = value
        record_statusbar(self, "SetValue", { value = value, interpolation = interpolation })
    end
    function r:GetValue() return self.value end
    function r:GetMinMaxValues() return self.min_value, self.max_value end
    -- Cost-segment surface (v2.2.8): reverse fill, child clipping, the fill
    -- texture region and draw-layer stacking- all recorded for the pins below.
    function r:SetReverseFill(reverse) self.reverse_fill = reverse end
    function r:SetClipsChildren(clips) self.clips_children = clips end
    function r:GetStatusBarTexture()
        if self._sb_texture == nil then
            self._sb_texture = new_region("Texture", nil, self)
        end
        return self._sb_texture
    end
    function r:GetDrawLayer() return self._draw_layer or "BACKGROUND", self._draw_sub or 0 end
    function r:SetDrawLayer(layer, sublevel)
        self._draw_layer, self._draw_sub = layer, sublevel
    end
    if kind == "Frame" then
        created[#created + 1] = r
    end
    if name ~= nil then
        by_name[name] = r
    end
    return r
end

local env = setmetatable({}, { __index = _G })
env.UIParent = new_region("Frame", "UIParent", nil)
-- Real clients ship Enum.StatusBarInterpolation (Immediate = 0); the
-- costseg paint passes the enum value, never the string name.
_G.Enum = { StatusBarInterpolation = { Immediate = 0 } } -- production rawget(_G, "Enum") skips the env metatable
env.CreateFrame = function(kind, name, parent) return new_region(kind or "Frame", name, parent) end
env.InCombatLockdown = function() return false end

-- The real module under test.
local st = {}
local mod = assert(loadfile(ROOT .. "power_bar.lua"))
setfenv(mod, env)
local ok, err = pcall(function() mod("SwedgeTimer", st) end)
check(ok, "power_bar.lua loads in the frame sandbox (" .. tostring(err) .. ")")
local pb = st.power_bar

local function frame_named(name)
    local found = by_name[name]
    if found ~= nil then return found end
    for _, f in ipairs(created) do
        if f.name == name then return f end
    end
    return nil
end

-- The most recent call of one StatusBar method on a region (nil if never called).
local function statusbar_last(region, method)
    local log = region and region.statusbar_log
    if type(log) ~= "table" then return nil end
    for i = #log, 1, -1 do
        if log[i].method == method then return log[i] end
    end
    return nil
end

-- The width a StatusBar actually paints: (value - min) / (max - min) * track width,
-- clamped the way the widget clamps. This is the pixel contract the old hand-computed
-- texture width had to satisfy (fraction * padded inner width).
-- The StatusBar colour a paint most recently set (an empty table when the fill is not a
-- real StatusBar, so a regression reports FAILs instead of aborting the run).
local function track_colour(region)
    return (region and region.statusbar_color) or {}
end

local function painted_width(region)
    local min_value, max_value = region:GetMinMaxValues()
    local value = region:GetValue()
    if type(min_value) ~= "number" or type(max_value) ~= "number" then return nil end
    if type(value) ~= "number" or max_value <= min_value then return nil end
    local fraction = (value - min_value) / (max_value - min_value)
    if fraction < 0 then fraction = 0 end
    if fraction > 1 then fraction = 1 end
    return fraction * (region:GetWidth() or 0)
end

-- The primary power the stub client answers. Counts every call so the disabled and
-- unknown paths can assert ZERO reads. `restricted=true` models the Mainline-code
-- secret regime: the raw reader hands an opaque value back with the flag set.
local power = { type = 0, token = "MANA", value = 3000, max = 3000, restricted = false }
local reads = { type = 0, raw = 0, legacy = 0, legacy_max = 0 }
st.api = {
    get_time = function() return 100 end,
    UnitPowerType = function(unit)
        reads.type = reads.type + 1
        check(unit == "player", "power type is read for the player")
        return power.type, power.token
    end,
    -- The secret-safe reader compat gains: (value, max_value, restricted) with the raw
    -- client readings, never nil'd.
    GetPlayerPower = function(power_type)
        reads.raw = reads.raw + 1
        check(power_type == power.type, "the raw power read uses the resolved power type")
        return power.value, power.max, power.restricted
    end,
    -- The old nil-on-secret pair stays on st.api for arithmetic consumers; the bar must
    -- NOT use it (a nil would hide the bar, which is the defect this suite pins).
    UnitPower = function(unit, power_type)
        reads.legacy = reads.legacy + 1
        return power.value
    end,
    UnitPowerMax = function(unit, power_type)
        reads.legacy_max = reads.legacy_max + 1
        return power.max
    end,
}
local function read_total()
    return reads.type + reads.raw + reads.legacy + reads.legacy_max
end
local function reset_reads()
    reads = { type = 0, raw = 0, legacy = 0, legacy_max = 0 }
end

-- The addon object: one enabled melee ROW by default. The power bar mounts on the hand's
-- ANCHOR frame - bars.lua's position carrier, which hide_bar() never hides - while the
-- child bar_frame is the activity-gated surface that can be off screen.
local mh_anchor = new_region("Frame", "MHAnchor", env.UIParent)
mh_anchor.width, mh_anchor.height = 275, 14
mh_anchor.left, mh_anchor.bottom = 10, -140
local mh_bar = new_region("Frame", "MHBar", mh_anchor)
mh_bar.width, mh_bar.height = 275, 14
mh_bar:Hide()
local oh_anchor = new_region("Frame", "OHAnchor", env.UIParent)
oh_anchor.width, oh_anchor.height = 275, 14
oh_anchor.left, oh_anchor.bottom = 10, -160
local oh_bar = new_region("Frame", "OHBar", oh_anchor)
oh_bar.width, oh_bar.height = 275, 14
oh_bar:Hide()
local ST = {
    player_class = "HUNTER",
    class_db = { class_enabled = true, power_bar_enabled = nil, power_bar_height = nil,
        power_bar_text_enabled = nil },
    profile_db = { enabled = true, frame_strata = "MEDIUM" },
    mainhand = { anchor_frame = mh_anchor },
    offhand = { anchor_frame = oh_anchor },
}
function ST:get_class_table() return self.class_db end
function ST:get_profile_table() return self.profile_db end
-- Enablement is NOT visibility: a real class enables a hand (built + on + weapon) and
-- the hand's own activity rule decides whether it is on screen. The power bar picks its
-- owning ROW from enablement, so the two are separate here (2026-10-28 contract). The
-- fixture starts as a single melee row (no offhand bar); section 5 enables the offhand
-- row to pin the bottom-slot ownership, and turns it back off for the later sections.
local hand_enabled = { mainhand = true, offhand = false }
function ST:bar_is_enabled(hand)
    return hand_enabled[hand] == true
end

--=========================================================================================
-- 1. Pure helpers
--=========================================================================================
eq(pb.fraction(0, 100), 0, "fraction: empty is 0")
eq(pb.fraction(50, 100), 0.5, "fraction: half is 0.5")
eq(pb.fraction(100, 100), 1, "fraction: full is 1")
eq(pb.fraction(150, 100), 1, "fraction: over max clamps to 1")
eq(pb.fraction(nil, 100), nil, "fraction: nil value is unknown")
eq(pb.fraction(50, 0), nil, "fraction: zero max is unknown")
eq(pb.fraction(50, nil), nil, "fraction: nil max is unknown")
eq(pb.color_for(pb.POWER_MANA), pb.COLOR_MANA, "colour: mana blue")
eq(pb.color_for(pb.POWER_RAGE), pb.COLOR_RAGE, "colour: rage red")
eq(pb.color_for(pb.POWER_ENERGY), pb.COLOR_ENERGY, "colour: energy yellow")
eq(pb.color_for(99), pb.COLOR_OTHER, "colour: unknown is neutral")
eq(pb.format_value(56.6), "57", "format: rounds to a whole number")
eq(pb.format_value(-3), "0", "format: negatives clamp to 0")
eq(pb.format_value(nil), nil, "format: nil is unknown")
-- Fallback alignment (2.2.8 follow-up): pb.DEFAULT_HEIGHT is the module's
-- nil/corrupt-row fallback and must equal the SHIPPED preset default. Derived
-- from the real config_presets.lua loaded in a scratch sandbox (its own
-- LibStub/addon stub, the appearance_defaults_state pattern) - never a second
-- literal here - so the module fallback and the shipped default cannot drift.
local shipped_power_height = (function()
    local scratch_addon = {}
    for _, token in ipairs({ "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
        "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }) do
        scratch_addon[token] = {}
    end
    local scratch_env = setmetatable({}, { __index = _G })
    scratch_env.LibStub = function(major)
        if major == "AceAddon-3.0" then
            return { GetAddon = function() return scratch_addon end }
        end
        return nil
    end
    local presets = assert(loadfile(ROOT .. "config_presets.lua"))
    setfenv(presets, scratch_env)
    local ok_presets, err_presets = pcall(presets, "SwedgeTimer", {})
    check(ok_presets, "power fallback: config_presets.lua loads for the shipped-default derivation ("
        .. tostring(err_presets) .. ")")
    local defaults = scratch_addon.class_defaults
    return type(defaults) == "table" and defaults.power_bar_height or nil
end)()
check(type(shipped_power_height) == "number", "power fallback: the presets ship a numeric power_bar_height")
if type(shipped_power_height) == "number" then
    eq(pb.DEFAULT_HEIGHT, shipped_power_height,
        "power fallback: DEFAULT_HEIGHT equals the shipped preset default")
end
eq(pb.height_for(nil), shipped_power_height, "height: a nil class row reads the shipped preset default fallback")
eq(pb.height_for({ power_bar_height = 99 }), 30, "height: clamps to 30")
eq(pb.height_for({ power_bar_height = 1 }), 10, "height: clamps to 10")
eq(pb.height_for({ power_bar_height = 20 }), 20, "height: accepts 20")
eq(pb.height_for({ power_bar_height = 15 }), 15, "height: accepts the 2.2.8 shipped default 15 (clamp 10-30 unchanged)")
eq(pb.anchor_choice(false, false), nil, "anchor: no available hand is nil")
eq(pb.anchor_choice(true, false), "mainhand", "anchor: mainhand only")
eq(pb.anchor_choice(true, true), "offhand", "anchor: the offhand row wins when available")
eq(pb.anchor_choice(false, true), "offhand", "anchor: offhand alone")
eq(pb.anchor_choice(false, false, true), "ranged", "anchor: ranged fallback when melee rows are absent")
eq(pb.anchor_choice(true, false, true), "mainhand", "anchor: mainhand beats ranged fallback")
eq(pb.anchor_choice(false, true, true), "offhand", "anchor: offhand beats ranged fallback")
check(type(pb.fill_dimensions) == "function",
    "the fill-dimensions helper exists (the StatusBar track keeps the old padded geometry)")
if type(pb.fill_dimensions) == "function" then
    local inner_width, inner_height = pb.fill_dimensions(275, 14)
    eq(inner_width, 273, "fill dimensions: the old 1 px inset each side")
    eq(inner_height, 12, "fill dimensions: the old 1 px inset top/bottom")
    inner_width, inner_height = pb.fill_dimensions(nil, nil)
    eq(inner_width, 273, "fill dimensions: a missing width falls back to the bars' 275")
    eq(inner_height, (shipped_power_height or 0) - 2, "fill dimensions: a missing height falls back to the shipped default (minus padding)")
    inner_width, inner_height = pb.fill_dimensions(2, 2)
    eq(inner_width, 1, "fill dimensions: never a zero/negative track")
    eq(inner_height, 1, "fill dimensions: never a zero/negative track (height)")
end

check(pb.enabled_for(nil, nil) == false, "enable: missing class table is off")
check(pb.enabled_for({ class_enabled = false }, { enabled = true }) == false,
    "enable: class master switch")
check(pb.enabled_for({ class_enabled = true, power_bar_enabled = false }, { enabled = true }) == false,
    "enable: explicit false hides")
check(pb.enabled_for({ class_enabled = true, power_bar_enabled = nil }, { enabled = true }) == true,
    "enable: nil reads ON")
check(pb.enabled_for({ class_enabled = true, power_bar_enabled = true }, { enabled = false }) == false,
    "enable: profile master switch")

--=========================================================================================
-- 2. Init: three frames + a real StatusBar track, default geometry, hidden off-anchor
--=========================================================================================
local before = #created
eq(pb.init(ST), true, "init returns true with a frame environment")
eq(#created - before, 3, "init creates the bar, driver and event frame")
eq(pb.init(ST), true, "init is idempotent")
eq(#created - before, 3, "a second init creates nothing")
local bar = frame_named("SwedgeTimerPowerBar")
local driver = frame_named("SwedgeTimerPowerBarDriver")
local events = frame_named("SwedgeTimerPowerBarEvents")
local fill = bar and bar.fill
check(bar ~= nil and driver ~= nil and events ~= nil, "the three frames exist by name")
check(fill ~= nil and fill.kind == "StatusBar",
    "the fill is a real StatusBar (the only secret-safe paint surface)")
eq(fill and fill.statusbar_texture, pb.STATUS_BAR_TEXTURE,
    "the track uses the flat white StatusBar texture")
eq(bar.shown, true,
    "the bar shows at init even with both melee bar frames hidden (visible out of combat)")
check(events.events.UNIT_POWER_FREQUENT == true, "the event frame registers power events")
check(events.events.UNIT_DISPLAYPOWER == true, "the event frame registers form changes")
check(events.events.PLAYER_EQUIPMENT_CHANGED == true, "the event frame registers weapon changes")

--=========================================================================================
-- 3. Paint: hunter mana under the mainhand
--=========================================================================================
mh_bar:Show()
reset_reads()
pb.update(ST)
eq(bar.shown, true, "an enabled mainhand shows the power bar")
eq(reads.type, 1, "one power-type read")
eq(reads.raw, 1, "one raw power read")
eq(reads.legacy + reads.legacy_max, 0,
    "the bar does not fall back to the nil-on-secret UnitPower pair")
near(bar.width, 275, 1e-9, "width follows the owning melee anchor")
near(bar.height, shipped_power_height, 1e-9, "default height is the shipped preset default")
near(fill.width, 273, 1e-9, "the StatusBar track keeps the padded width")
near(fill.height, shipped_power_height - 2, 1e-9, "the StatusBar track keeps the padded height")
local point, relative, relative_point, x, y = bar:GetPoint(1)
eq(point, "TOPLEFT", "the bar anchors at its top-left")
eq(relative, mh_anchor, "the bar mounts on the mainhand anchor frame")
eq(relative_point, "BOTTOMLEFT", "the bar hangs off the mainhand anchor's bottom")
near(x, 0, 1e-9, "the bar keeps the owning anchor's left edge")
near(y, -2, 1e-9, "the bar gap is 2 px")
local min_value, max_value = fill:GetMinMaxValues()
eq(min_value, 0, "the track minimum is 0")
eq(max_value, 3000, "the track max is the power max")
eq(fill:GetValue(), 3000, "the track value is the current power")
near(painted_width(fill), 273, 1e-9, "full mana paints the full padded width")
eq(track_colour(fill)[1], pb.COLOR_MANA[1], "mana uses the blue fill")
eq(track_colour(fill)[2], pb.COLOR_MANA[2], "mana uses the blue fill (green)")
eq(bar.text.text, "3000", "the value text is the current power")
eq(bar.text.shown, true, "the value text is shown")
-- v2.3.0: the value text carries a black 1px-offset shadow (white text washed
-- out on the bright energy/focus fills without one; aura_icons parity).
check(type(bar.text.shadow_color) == "table", "the value text shadow colour is set")
if type(bar.text.shadow_color) == "table" then
    eq(bar.text.shadow_color[1], 0, "value text shadow is black (r)")
    eq(bar.text.shadow_color[4], 1, "value text shadow is opaque")
end
check(type(bar.text.shadow_offset) == "table", "the value text shadow offset is set")
if type(bar.text.shadow_offset) == "table" then
    eq(bar.text.shadow_offset[1], 1, "value text shadow offset x is 1")
    eq(bar.text.shadow_offset[2], -1, "value text shadow offset y is -1")
end

-- Half mana.
power.value = 1500
pb.update(ST)
near(painted_width(fill), 136.5, 1e-9, "half mana paints half the padded width")
eq(bar.text.text, "1500", "the value text follows the reading")

--=========================================================================================
-- 4. Power types: rage red, energy yellow, focus orange
--=========================================================================================
power.type, power.token, power.value, power.max = pb.POWER_RAGE, "RAGE", 55, 100
pb.update(ST)
eq(track_colour(fill)[1], pb.COLOR_RAGE[1], "rage uses the red fill")
eq(bar.text.text, "55", "rage text is the current rage")
power.type, power.token, power.value, power.max = pb.POWER_ENERGY, "ENERGY", 70, 100
pb.update(ST)
eq(track_colour(fill)[1], pb.COLOR_ENERGY[1], "energy uses the yellow fill")
power.type, power.token, power.value, power.max = pb.POWER_FOCUS, "FOCUS", 100, 100
pb.update(ST)
eq(track_colour(fill)[1], pb.COLOR_FOCUS[1], "focus uses the orange fill")

--=========================================================================================
-- 5. Rows and visibility: the bar mounts on the ANCHOR frame - visible in and out of
-- combat; only an enabled melee ROW is required (the offhand row owns the bottom slot)
--=========================================================================================
-- Operator request 2026-11-18: "power bar visible in and out of combat". The old rule
-- required a VISIBLE melee bar_frame and re-pointed on the poll; both bar frames are
-- hidden out of combat by the activity gate, so the bar vanished. It now mounts on the
-- hand's anchor frame (bars.lua never hides it) with a relative point, and chooses the
-- row from enablement alone.
power.type, power.token, power.value, power.max = pb.POWER_MANA, "MANA", 100, 100
hand_enabled.offhand = false
pb.update(ST)
eq(bar.shown, true, "both melee bar frames hidden: the power bar stays visible")
local p, rel, relp, px, py = bar:GetPoint(1)
eq(p, "TOPLEFT", "the bar keeps the top-left point")
eq(rel, mh_anchor, "with no offhand row the mainhand anchor owns the bar")
eq(relp, "BOTTOMLEFT", "the point hangs off the anchor's bottom-left")
near(px, 0, 1e-9, "the bar keeps the anchor's left edge")
near(py, -2, 1e-9, "the bar gap is 2 px")
local resolved = pb.resolve(ST)
eq(resolved.why, nil, "an enabled hidden melee row is a painted state, not no-anchor")
eq(resolved.anchor, mh_anchor, "resolve names the anchor row")
eq(resolved.anchor_hand, "mainhand", "resolve names the owning hand")

-- The offhand ROW owns the bottom slot, whether or not its bar frame is on screen.
hand_enabled.offhand = true
pb.update(ST)
local op, orel, orelp = bar:GetPoint(1)
eq(op, "TOPLEFT", "the offhand row keeps the top-left point")
eq(orel, oh_anchor, "an enabled offhand owns the bar (bottom-most row)")
eq(orelp, "BOTTOMLEFT", "the offhand anchor uses its bottom-left point")
near(bar.width, 275, 1e-9, "the width follows the offhand anchor")
eq(bar.shown, true, "an idle (hidden) offhand row keeps the power bar up")
eq(pb.resolve(ST).anchor_hand, "offhand", "resolve names the offhand row")
-- A hidden offhand bar frame changes nothing: the row is chosen from enablement.
oh_bar:Hide()
pb.update(ST)
eq(select(2, bar:GetPoint(1)), oh_anchor,
    "a hidden offhand bar frame does not move the bar to the mainhand")

-- No enabled melee row: the only honest state is hidden, with zero reads.
hand_enabled.offhand = false
hand_enabled.mainhand = false
reset_reads()
pb.update(ST)
eq(bar.shown, false, "no enabled melee row hides the power bar")
eq(pb.resolve(ST).why, "no-anchor", "resolve reports no-anchor when no row exists")
eq(read_total(), 0, "no anchor performs no power reads")
hand_enabled.mainhand = true

--=========================================================================================
-- 5b. The point is RELATIVE to the anchor: a move/resize follows with no re-point and
-- no screen-rect poll; a row switch re-points exactly once
--=========================================================================================
pb.update(ST) -- re-show after the no-row case: the first paint re-points once
local setpoints_before = bar.setpoint_count
pb.update(ST)
eq(bar.setpoint_count, setpoints_before, "a still owner does not re-point the bar")
mh_anchor.left, mh_anchor.bottom = 80, -200
pb.update(ST)
eq(bar.setpoint_count, setpoints_before,
    "a moved anchor needs no re-point (the relative point follows it)")
mh_anchor.width = 320
pb.update(ST)
near(bar.width, 320, 1e-9, "a resized anchor re-lays-out the width")
mh_anchor.width = 275
pb.update(ST)
hand_enabled.offhand = true
pb.update(ST)
check(bar.setpoint_count > setpoints_before, "an owning-row switch re-points the bar")
eq(select(2, bar:GetPoint(1)), oh_anchor, "the re-point follows the new owning row")
local after_switch = bar.setpoint_count
pb.update(ST)
eq(bar.setpoint_count, after_switch, "a switched owner latches (no per-tick re-point)")
hand_enabled.offhand = false
pb.update(ST)
mh_anchor.left, mh_anchor.bottom = 10, -140

--=========================================================================================
-- 6. Disabled path: zero reads
--=========================================================================================
mh_bar:Show()
ST.class_db.power_bar_enabled = false
reset_reads()
pb.update(ST)
eq(bar.shown, false, "explicit false hides the bar")
eq(read_total(), 0, "disabled performs zero power reads")
ST.class_db.power_bar_enabled = nil
ST.profile_db.enabled = false
reset_reads()
pb.update(ST)
eq(bar.shown, false, "profile off hides the bar")
eq(read_total(), 0, "profile off performs zero power reads")
ST.profile_db.enabled = true

--=========================================================================================
-- 7. Unknown power shapes hide, never paint 0
--=========================================================================================
power.type, power.token, power.value, power.max = nil, nil, 100, 100
pb.update(ST)
eq(bar.shown, false, "a nil power type hides even with numeric power values")
power.type, power.token, power.value, power.max = 0, "MANA", nil, 100
pb.update(ST)
eq(bar.shown, false, "a nil value hides")
power.value, power.max = 100, 0
pb.update(ST)
eq(bar.shown, false, "a zero max hides")
power.value, power.max = 100, 100
power.type = 0
pb.update(ST)
eq(bar.shown, true, "a complete read shows again")
-- The raw reader absent (a client/API shape without it) is still a hard hide, never a
-- throw: compat always defines it, so this is the defensive no-api path.
local reader = st.api.GetPlayerPower
st.api.GetPlayerPower = nil
pb.update(ST)
eq(bar.shown, false, "no raw reader hides (no-api)")
st.api.GetPlayerPower = reader

--=========================================================================================
-- 8. Text toggle, height option and width re-layout
--=========================================================================================
ST.class_db.power_bar_text_enabled = false
pb.update(ST)
eq(bar.text.shown, false, "text off hides the value label")
ST.class_db.power_bar_text_enabled = nil
pb.update(ST)
eq(bar.text.shown, true, "text nil reads on")
ST.class_db.power_bar_height = 20
pb.update(ST)
near(bar.height, 20, 1e-9, "the height option applies")
near(fill.height, 18, 1e-9, "the track height follows the bar height")
ST.class_db.power_bar_height = nil
pb.update(ST)
near(bar.height, shipped_power_height, 1e-9, "nil height reads the shipped preset default")
near(fill.height, shipped_power_height - 2, 1e-9, "the track height returns to the shipped default minus padding")
mh_anchor.width = 320
pb.update(ST)
near(bar.width, 320, 1e-9, "a resized owning anchor re-layouts the power bar")
near(fill.width, 318, 1e-9, "the track follows the owning anchor width")

--=========================================================================================
-- 9. Event filter: player only
--=========================================================================================
local handler = events.scripts.OnEvent
check(type(handler) == "function", "the event frame has an OnEvent handler")
reset_reads()
handler(events, "UNIT_POWER_FREQUENT", "target")
eq(reads.type, 0, "another unit's power event performs no read")
handler(events, "UNIT_POWER_FREQUENT", "player")
eq(reads.type, 1, "the player's power event repaints")
reset_reads()
handler(events, "UPDATE_SHAPESHIFT_FORM")
eq(reads.type, 1, "a unit-less event (shapeshift) repaints")
reset_reads()
handler(events, "PLAYER_EQUIPMENT_CHANGED", "Player-1", 16)
eq(reads.type, 1, "equipment changes are not filtered as another unit")
reset_reads()
handler(events, "PLAYER_ENTERING_WORLD", false, false)
eq(reads.type, 1, "world entry is not filtered as another unit")

--=========================================================================================
-- 10. refresh
--=========================================================================================
check(pb.refresh(ST) == true, "refresh repaints an existing bar")
near(painted_width(fill), 318, 1e-9, "refresh repaints the fill at the new width")

--=========================================================================================
-- 11. Wiring pin: main.lua's post_init calls the module
--=========================================================================================
local main_file = io.open(ROOT .. "main.lua", "r")
local main_src = main_file and main_file:read("*a") or ""
if main_file then main_file:close() end
check(main_src:find("st.power_bar.init(self)", 1, true) ~= nil,
    "main.lua post_init initialises st.power_bar (the bar is not dead wiring)")

--=========================================================================================
-- 12. Restricted (secret) readings on the Mainline-code clients: raw pass-through
--=========================================================================================
-- On WoW Forever UnitPower/UnitPowerMax are SecretWhenUnitPowerRestricted /
-- SecretWhenUnitPowerMaxRestricted (origin/forever UnitDocumentation.lua ~2732-2747,
-- ~2801-2824). Blizzard's own mana bar passes the RAW UnitPower/UnitPowerMax into
-- SetMinMaxValues/SetValue (Blizzard_UnitFrame/Mainline/UnitFrame.lua:948-970), and those
-- two are SecretArguments = "AllowedWhenTainted" with the BarValue aspect
-- (SimpleStatusBarAPIDocumentation.lua ~229-236 / ~354-361). The bar must therefore hand
-- the values straight to the StatusBar: no nil (that hides the bar), no comparison, no
-- fraction, no formatting.
mh_anchor.width = 275
hand_enabled.offhand = false
local SECRET_VALUE = 777001
local SECRET_MAX = 777002
-- The formatting/fraction helpers are the only places a readable reading is consumed for
-- text or a value; spying on them proves the restricted path never reaches them (a real
-- secret would raise on arithmetic/formatting, a Lua fixture cannot).
local fraction_calls, format_calls = 0, 0
local real_fraction, real_format = pb.fraction, pb.format_value
pb.fraction = function(value, maximum)
    fraction_calls = fraction_calls + 1
    return real_fraction(value, maximum)
end
pb.format_value = function(value)
    format_calls = format_calls + 1
    return real_format(value)
end

power.type, power.token, power.value, power.max, power.restricted =
    pb.POWER_MANA, "MANA", SECRET_VALUE, SECRET_MAX, true
fill.statusbar_log = nil
reset_reads()
local restricted_ok, restricted_err = pcall(pb.update, ST)
check(restricted_ok, "a restricted reading never throws (" .. tostring(restricted_err) .. ")")
eq(bar.shown, true, "a restricted (secret) reading STILL SHOWS the bar")
local minmax_call = statusbar_last(fill, "SetMinMaxValues")
check(minmax_call ~= nil, "the restricted read reaches StatusBar:SetMinMaxValues")
eq(minmax_call and minmax_call.min, 0, "SetMinMaxValues keeps the fixed 0 minimum")
eq(minmax_call and minmax_call.max, SECRET_MAX,
    "SetMinMaxValues receives the RAW secret max, never a computed value")
local value_call = statusbar_last(fill, "SetValue")
check(value_call ~= nil, "the restricted read reaches StatusBar:SetValue")
eq(value_call and value_call.value, SECRET_VALUE,
    "SetValue receives the RAW secret value, never a fraction")
eq(pb.last_state.restricted, true, "last_state carries restricted=true")
eq(pb.last_state.value, SECRET_VALUE, "last_state carries the raw value")
eq(pb.last_state.max_value, SECRET_MAX, "last_state carries the raw max")
eq(pb.last_state.why, nil, "a restricted read is PAINTED (why=nil), not hidden")
-- SEC-11 (2026-11-07): FontString:SetText is AllowedWhenTainted with the Text aspect on
-- Forever, so the RAW number is handed to the widget and the client renders it. The
-- fixture value is a plain number; a real secret would be rendered by the client.
eq(bar.text.text, SECRET_VALUE,
    "the RAW restricted number is handed to FontString:SetText (the client renders it)")
eq(bar.text.shown, true, "the raw value label is shown when the text option is on")
eq(format_calls, 0, "nothing formats a restricted value")
eq(fraction_calls, 0, "nothing computes a fraction from a restricted value")
eq(reads.raw, 1, "one raw power read")
eq(reads.legacy + reads.legacy_max, 0, "the restricted path never touches the nil-on-secret pair")

-- A restricted max that LOOKS unusable (0) must still be painted: comparing a secret is
-- exactly what the client forbids, so no value test may gate the restricted path.
power.value, power.max = SECRET_VALUE, 0
fill.statusbar_log = nil
pcall(pb.update, ST)
eq(bar.shown, true, "a restricted read is shown even when the opaque max would look empty")
eq(pb.last_state.restricted, true, "the opaque-max read is still flagged restricted")
minmax_call = statusbar_last(fill, "SetMinMaxValues")
eq(minmax_call and minmax_call.max, 0, "the raw opaque max still reaches SetMinMaxValues")
eq(format_calls, 0, "the opaque-max case still formats nothing")
eq(fraction_calls, 0, "the opaque-max case still computes no fraction")

-- The text option still governs the restricted label (the constant is not forced on).
ST.class_db.power_bar_text_enabled = false
pcall(pb.update, ST)
eq(bar.text.shown, false, "text off hides the raw value label while restricted")
ST.class_db.power_bar_text_enabled = nil

-- Non-restricted contract: the same StatusBar path keeps the old text and fraction.
power.type, power.token, power.value, power.max, power.restricted =
    pb.POWER_MANA, "MANA", 1500, 3000, false
fraction_calls, format_calls = 0, 0
fill.statusbar_log = nil
pb.update(ST)
eq(pb.last_state.restricted, false, "a readable read is marked not restricted")
near(pb.last_state.fraction, 0.5, 1e-9, "the readable fraction is resolved as before")
eq(bar.text.text, "1500", "the readable value text is unchanged")
eq(bar.text.shown, true, "the readable value text is shown")
minmax_call = statusbar_last(fill, "SetMinMaxValues")
eq(minmax_call and minmax_call.min, 0, "readable min is 0")
eq(minmax_call and minmax_call.max, 3000, "readable max is the power max")
value_call = statusbar_last(fill, "SetValue")
eq(value_call and value_call.value, 1500, "readable value is the power value")
near(painted_width(fill), 136.5, 1e-9, "readable half fills exactly the old padded width")
eq(format_calls, 1, "the readable path still formats the label")
eq(fraction_calls, 1, "the readable path still resolves the fraction")

-- Restore the real helpers so nothing later can observe the spies.
pb.fraction, pb.format_value = real_fraction, real_format

--=========================================================================================
-- 9. Width default and a secret geometry read (2026-11-18)
-- Operator: the power bar must default to the swing bars' own width. Forever: a restricted
-- (secret) GetWidth must degrade to that default, never throw and quarantine the tick.
--=========================================================================================
eq(pb.DEFAULT_WIDTH, 275, "width: the creation/fallback default is the bars' 275")
mh_anchor.width = 275
pb.last_width = nil
pb.update(ST)
near(bar.width, 275, 1e-9, "width: the bar renders at the owning bar's width")

local SECRET_WIDTH = 777004
st.api.is_secret = function(value) return value == SECRET_WIDTH end
mh_anchor.width = SECRET_WIDTH
pb.last_width = nil
local ok_width, err_width = pcall(pb.update, ST)
check(ok_width, "secret width: update never throws (" .. tostring(err_width) .. ")")
eq(bar.shown, true, "secret width: the bar still paints")
near(bar.width, pb.DEFAULT_WIDTH, 1e-9,
    "secret width: a restricted geometry read degrades to the 275 default")
mh_anchor.width = 275
st.api.is_secret = nil
pb.last_width = nil
pb.update(ST)

--=========================================================================================
-- 10. Ranged fallback anchor when both melee rows are disabled/absent
--=========================================================================================
local ranged_anchor = new_region("Frame", "RangedAnchor", env.UIParent)
ranged_anchor.width, ranged_anchor.height = 290, 18
ranged_anchor.left, ranged_anchor.bottom = 10, -180
ST.ranged = { anchor_frame = ranged_anchor }
hand_enabled.mainhand = false
hand_enabled.offhand = false
hand_enabled.ranged = true
pb.update(ST)
eq(bar.shown, true, "ranged fallback: power bar shows when only ranged row is enabled")
eq(pb.resolve(ST).anchor_hand, "ranged", "ranged fallback: resolve names ranged")
eq(select(2, bar:GetPoint(1)), ranged_anchor, "ranged fallback: mounts on ranged anchor")
near(bar.width, 290, 1e-9, "ranged fallback: matches ranged anchor width")

hand_enabled.ranged = false
pb.update(ST)
eq(bar.shown, false, "ranged fallback: hides when all three rows are disabled")
eq(pb.resolve(ST).why, "no-anchor", "ranged fallback: reports no-anchor when all three disabled")

hand_enabled.mainhand = true
ST.ranged = nil
pb.update(ST)

--=========================================================================================
-- 13. Cost segment (v2.2.8, bench/audit228_castcost_2026-12-13.md): reverse-fill
-- overlay anchored to the fill texture, RAW pass-through feeds, type-matched
-- selection, cast latch + poll backstop, queued previews (phase ii-a), tint.
--=========================================================================================
-- Secret fakes: opaque tables whose arithmetic/comparison metamethods RAISE, the
-- sandbox stand-in for a real secret value (a Lua number cannot raise). Any Lua
-- arithmetic or comparison reintroduced on the cost path fails these pins loudly.
local SECRET = {}
local function secret_sentinel()
    local v = setmetatable({}, {
        __add = function() error("arithmetic on a secret sentinel") end,
        __sub = function() error("arithmetic on a secret sentinel") end,
        __mul = function() error("arithmetic on a secret sentinel") end,
        __div = function() error("arithmetic on a secret sentinel") end,
        __mod = function() error("arithmetic on a secret sentinel") end,
        __pow = function() error("arithmetic on a secret sentinel") end,
        __unm = function() error("arithmetic on a secret sentinel") end,
        __lt = function() error("comparison on a secret sentinel") end,
        __le = function() error("comparison on a secret sentinel") end,
    })
    SECRET[v] = true
    return v
end
local SECRET_COST = secret_sentinel()
local SECRET_TYPE = secret_sentinel()
local SECRET_AURA = secret_sentinel()
local SECRET_CASTID_NUM = 888001
SECRET[SECRET_CASTID_NUM] = true
local SECRET_QUERY_NUM = 888002
SECRET[SECRET_QUERY_NUM] = true
local function secret_fn(value) return SECRET[value] == true end
local function no_secret_fn() return false end

local cost_by_query = {}
local usable_by_query = {}
local backstop_spell_id = nil
st.api.is_secret = secret_fn
st.api.GetSpellPowerCost = function(query) return cost_by_query[query] end
st.api.IsSpellUsable = function(query)
    local answer = usable_by_query[query]
    if answer == nil then return true, false end
    return answer[1], answer[2]
end
st.api.UnitCastingSpell = function(unit)
    if backstop_spell_id == nil then return nil end
    return "Backstop Spell", backstop_spell_id
end

power.type, power.token, power.value, power.max, power.restricted =
    pb.POWER_MANA, "MANA", 1500, 3000, false
pb.cast_query = nil
st.power_bar_preview = nil
pb.update(ST)
local costseg = bar.costseg
local function seg_last(method) return statusbar_last(costseg, method) end

-- 13a. Geometry: PRD texture-edge anchoring, reverse fill, clipping, draw order.
check(costseg ~= nil and costseg.kind == "StatusBar",
    "costseg: the overlay is a real StatusBar sibling of the fill")
eq(costseg and costseg.statusbar_texture, pb.STATUS_BAR_TEXTURE,
    "costseg: uses the same flat StatusBar texture as the fill")
eq(costseg.reverse_fill, true, "costseg: reverse fill is set at init")
eq(bar.clips_children, true, "costseg: the container clips children at the track edge")
local seg_fill_texture = fill:GetStatusBarTexture()
local cpt, crel, crelp, cx_off, cy_off = costseg:GetPoint(1)
eq(cpt, "TOPRIGHT", "costseg: first point is TOPRIGHT")
eq(crel, seg_fill_texture,
    "costseg: TOPRIGHT anchors to the FILL TEXTURE (PRD pattern), never the bar frame")
eq(crelp, "TOPRIGHT", "costseg: the anchor pins the texture's own top-right")
near(cx_off, 0, 1e-9, "costseg: zero x offset from the texture edge")
near(cy_off, 0, 1e-9, "costseg: zero y offset from the texture edge")
local cpt2, crel2, crelp2 = costseg:GetPoint(2)
eq(cpt2, "BOTTOMRIGHT", "costseg: second point is BOTTOMRIGHT")
eq(crel2, seg_fill_texture, "costseg: BOTTOMRIGHT anchors to the fill texture too")
eq(crelp2, "BOTTOMRIGHT", "costseg: the anchor pins the texture's own bottom-right")
local fill_layer, fill_sub = seg_fill_texture:GetDrawLayer()
local seg_layer, seg_sub = costseg:GetStatusBarTexture():GetDrawLayer()
eq(seg_sub, fill_sub + 1, "costseg: texture draws one sublevel above the fill texture")
eq(seg_layer, fill_layer, "costseg: segment texture stays on the fill texture's draw layer")
eq(costseg.shown, false, "costseg: hidden until a paint with an active query")
near(costseg.width, fill.width, 1e-9, "costseg: shares the track width at layout")
mh_anchor.width = 320
pb.update(ST)
near(costseg.width, 318, 1e-9, "costseg: follows a track resize in the same layout pass")
mh_anchor.width = 275
pb.update(ST)
for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    eq(events.events[ev], true, "costseg: the events frame registers " .. ev)
end

-- 13b. Pure entry selection (type match, aura gate, full cost, percent, secrecy).
check(pb.costseg_enabled_for(nil) == false, "toggle: no class table reads off")
check(pb.costseg_enabled_for({}) == false, "toggle: nil reads OFF (ships off until P-geo)")
check(pb.costseg_enabled_for({ power_bar_costseg_enabled = true }) == true, "toggle: explicit true shows")
check(pb.costseg_enabled_for({ power_bar_costseg_enabled = false }) == false, "toggle: explicit false hides")
local rip_shape = { { type = pb.POWER_ENERGY, cost = 30, minCost = 30 },
    { type = 8, cost = 5, minCost = 1 } }
eq(pb.select_cost_entry(rip_shape, pb.POWER_ENERGY, no_secret_fn).cost, 30,
    "select: energy primary picks the energy entry, not the combo entry")
eq(pb.select_cost_entry({ rip_shape[2], rip_shape[1] }, pb.POWER_ENERGY, no_secret_fn).cost, 30,
    "select: entry order does not matter (combo listed first still picks energy)")
eq(pb.select_cost_entry(rip_shape, pb.POWER_MANA, no_secret_fn), nil,
    "select: no entry for the primary type hides")
eq(pb.select_cost_entry({ { type = 0, cost = 50, minCost = 10 } }, 0, no_secret_fn).cost, 50,
    "select: full cost paints, not minCost")
eq(pb.select_cost_entry({ { type = SECRET_TYPE, cost = 99 } }, 0, secret_fn), nil,
    "select: a secret type skips the entry (fail-closed, no throw)")
eq(pb.select_cost_entry({ { type = SECRET_TYPE, cost = 99 }, { type = 0, cost = 40 } }, 0, secret_fn).cost, 40,
    "select: a secret-typed entry is skipped for the next readable match")
eq(pb.select_cost_entry({ { type = 0, cost = 40, requiredAuraID = 99, hasRequiredAura = false } }, 0, no_secret_fn), nil,
    "select: aura precondition unmet hides")
eq(pb.select_cost_entry({ { type = 0, cost = 40, requiredAuraID = 99, hasRequiredAura = true } }, 0, no_secret_fn).cost, 40,
    "select: aura precondition met paints")
eq(pb.select_cost_entry({ { type = 0, cost = 40, requiredAuraID = SECRET_AURA, hasRequiredAura = true } }, 0, secret_fn), nil,
    "select: secret requiredAuraID skips the entry")
eq(pb.select_cost_entry({ { type = 0, cost = 40, requiredAuraID = 99, hasRequiredAura = SECRET_AURA } }, 0, secret_fn), nil,
    "select: secret hasRequiredAura skips the entry")
local pct_sel = pb.select_cost_entry({ { type = 0, cost = 0, costPercent = 60 } }, 0, no_secret_fn)
eq(pct_sel and pct_sel.mode, "percent", "select: plain-zero cost + positive percent is percent mode")
eq(pct_sel and pct_sel.cost, 60, "select: percent mode carries costPercent")
local secret_cost_sel = pb.select_cost_entry({ { type = 0, cost = SECRET_COST, costPercent = 60 } }, 0, secret_fn)
eq(secret_cost_sel and secret_cost_sel.mode, "flat", "select: secret cost forces flat mode (no percent compare)")
check(secret_cost_sel ~= nil and secret_cost_sel.cost == SECRET_COST,
    "select: secret cost returned untouched (identity)")
eq(pb.select_cost_entry({ { type = 0, cost = 50, costPercent = 60 } }, 0, no_secret_fn).mode, "flat",
    "select: mixed flat+percent paints flat only in v1")
eq(pb.select_cost_entry({ { type = 0, cost = 0, costPercent = 0, costPerSec = 5 } }, 0, no_secret_fn).cost, 0,
    "select: channel-only entry paints flat 0 (nothing) in v1")
eq(pb.select_cost_entry(nil, 0, no_secret_fn), nil, "select: nil cost table hides")
eq(pb.select_cost_entry("nope", 0, no_secret_fn), nil, "select: non-table cost result hides")
eq(pb.select_cost_entry({ { type = 0, cost = "lots" } }, 0, no_secret_fn), nil,
    "select: a non-numeric plain cost hides")
eq(pb.select_cost_entry({ { type = 0 } }, 0, no_secret_fn), nil, "select: a missing cost hides")
eq(pb.select_cost_entry({ 42, { type = 0, cost = 7 } }, 0, no_secret_fn).cost, 7,
    "select: non-table entries are skipped")
eq(pb.costseg_color_for(0, true), pb.COSTSEG_WARN_COLOR, "colour: unaffordable is the warning colour")
check(pb.costseg_color_for(0, false) == pb.costseg_color_for(0, false),
    "colour: ghost tint is cached per type (identity latch works)")
check(pb.costseg_color_for(pb.POWER_MANA, false)[1] > pb.COLOR_MANA[1],
    "colour: ghost tint is lightened relative to the fill colour")

-- 13c. Paint: toggle semantics, raw feeds (flat/percent/secret), tint, lifetimes.
cost_by_query[403] = { { type = 0, cost = 300, minCost = 300 } }
usable_by_query[403] = { true, false }
pb.cast_query = 403
ST.class_db.power_bar_costseg_enabled = nil
pb.update(ST)
eq(costseg.shown, false, "paint: nil toggle reads OFF (segment hidden while casting)")
eq(bar.shown, true, "paint: base bar unaffected while the segment is off")
eq(fill:GetValue(), 1500, "paint: fill value untouched while the segment is off")
ST.class_db.power_bar_costseg_enabled = false
pb.update(ST)
eq(costseg.shown, false, "paint: explicit false hides the segment only")
ST.class_db.power_bar_costseg_enabled = true
costseg.statusbar_log = nil
pb.update(ST)
eq(costseg.shown, true, "paint: latched cast + enabled toggle shows the segment")
eq(seg_last("SetMinMaxValues").min, 0, "paint: flat MinMax minimum is 0")
eq(seg_last("SetMinMaxValues").max, 3000, "paint: flat MinMax max is the RAW power max")
eq(seg_last("SetValue").value, 300, "paint: flat value is the RAW spell cost")
eq(seg_last("SetValue").interpolation, 0, "paint: segment uses Enum.StatusBarInterpolation.Immediate (0)")
near(painted_width(costseg), 27.3, 1e-9, "paint: segment paints cost/max of the track width")
eq(costseg.statusbar_color[1], pb.costseg_color_for(0, false)[1],
    "paint: an affordable cast paints the ghost tint")
eq(pb.last_state.cost_query, 403, "receipt: cost_query carries the cast latch")
eq(pb.last_state.cost_query_source, "cast", "receipt: the cast source is named")
eq(pb.last_state.costseg_mode, "flat", "receipt: the segment mode is recorded")
cost_by_query[403] = { { type = 3, cost = 30 } }
pb.update(ST)
eq(costseg.shown, false, "paint: no entry for the primary type hides the segment only")
eq(bar.shown, true, "paint: base bar still paints on a type mismatch")
cost_by_query[403] = { { type = 0, cost = SECRET_COST } }
costseg.statusbar_log = nil
local ok_secret_cost, err_secret_cost = pcall(pb.update, ST)
check(ok_secret_cost, "paint: a secret cost never throws (" .. tostring(err_secret_cost) .. ")")
eq(costseg.shown, true, "paint: a secret cost still paints (widget-side render)")
check(seg_last("SetValue") ~= nil and seg_last("SetValue").value == SECRET_COST,
    "paint: the RAW secret cost reaches SetValue untouched (identity, no arithmetic)")
power.restricted, power.value, power.max = true, 777001, 777002
cost_by_query[403] = { { type = 0, cost = 300 } }
costseg.statusbar_log = nil
local ok_secret_max, err_secret_max = pcall(pb.update, ST)
check(ok_secret_max, "paint: a restricted max never throws (" .. tostring(err_secret_max) .. ")")
eq(seg_last("SetMinMaxValues").max, 777002, "paint: the RAW restricted max reaches MinMax untouched")
eq(seg_last("SetValue").value, 300, "paint: the plain cost reaches SetValue on a restricted read")
power.restricted, power.value, power.max = false, 1500, 3000
cost_by_query[403] = { { type = 0, cost = 0, costPercent = 20 } }
costseg.statusbar_log = nil
pb.update(ST)
eq(seg_last("SetMinMaxValues").max, 100, "paint: percent mode MinMax is (0,100) - the max is not touched")
eq(seg_last("SetValue").value, 20, "paint: percent mode value is costPercent")
near(painted_width(costseg), 54.6, 1e-9, "paint: percent segment paints 20% of the track")
eq(pb.last_state.costseg_mode, "percent", "receipt: percent mode is recorded")
cost_by_query[403] = { { type = 0, cost = 300 } }
usable_by_query[403] = { false, true }
pb.update(ST)
eq(costseg.statusbar_color[1], pb.COSTSEG_WARN_COLOR[1],
    "tint: insufficientPower true paints the warning colour (wrapper bool only)")
usable_by_query[403] = { true, false }
pb.update(ST)
eq(costseg.statusbar_color[1], pb.costseg_color_for(0, false)[1], "tint: usable paints the ghost tint")
usable_by_query[403] = { nil, nil }
pb.update(ST)
eq(costseg.statusbar_color[1], pb.costseg_color_for(0, false)[1],
    "tint: an unknown (nil,nil) answer degrades to the default tint, never a claim")
usable_by_query[403] = { true, false }
ST.class_db.power_bar_enabled = false
pb.update(ST)
eq(bar.shown, false, "paint: a disabled bar hides")
eq(costseg.shown, false, "paint: a hidden bar hides the segment with it")
ST.class_db.power_bar_enabled = nil
pb.update(ST)
eq(costseg.shown, true, "paint: the segment returns with the bar")

-- 13d. Cast lifecycle through the events frame (player-only latch, fail-closed).
cost_by_query[403] = { { type = 0, cost = 300 } }
usable_by_query[403] = { true, false }
pb.cast_query = nil
handler(events, "UNIT_SPELLCAST_START", "player", "cast-guid-1", 403)
eq(pb.cast_query, 403, "lifecycle: a player START latches the spellID")
eq(costseg.shown, true, "lifecycle: the segment paints on START")
handler(events, "UNIT_SPELLCAST_START", "target", "cast-guid-2", 999)
eq(pb.cast_query, 403, "lifecycle: another unit's START leaves the latch untouched")
handler(events, "UNIT_SPELLCAST_STOP", "player", "cast-guid-1", 403)
eq(pb.cast_query, nil, "lifecycle: a player STOP clears the latch")
eq(costseg.shown, false, "lifecycle: the segment hides on STOP")
for _, ev in ipairs({ "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_SUCCEEDED" }) do
    handler(events, "UNIT_SPELLCAST_START", "player", "g", 403)
    handler(events, ev, "player", "g", 403)
    eq(pb.cast_query, nil, "lifecycle: " .. ev .. " clears the latch")
end
handler(events, "UNIT_SPELLCAST_CHANNEL_START", "player", "g", 403)
eq(pb.cast_query, 403, "lifecycle: CHANNEL_START latches")
handler(events, "UNIT_SPELLCAST_CHANNEL_STOP", "player", "g", 403)
eq(pb.cast_query, nil, "lifecycle: CHANNEL_STOP clears")
handler(events, "UNIT_SPELLCAST_START", "player", "g", SECRET_CASTID_NUM)
eq(pb.cast_query, nil, "lifecycle: a secret spellID latches nothing (P-cast fail-closed)")
eq(costseg.shown, false, "lifecycle: the segment stays hidden on a secret cast id")

-- 13e. Poll backstop: api.UnitCastingSpell carries the latch when no event did.
pb.cast_query = nil
backstop_spell_id = 403
pb.update(ST)
eq(pb.last_state.cost_query, 403, "backstop: the poll resolves the casting spell")
eq(pb.last_state.cost_query_source, "backstop", "backstop: the source is named")
eq(costseg.shown, true, "backstop: the segment paints from the poll read")
backstop_spell_id = SECRET_CASTID_NUM
pb.update(ST)
eq(pb.last_state.cost_query, nil, "backstop: a secret poll id hides (fail-closed)")
eq(costseg.shown, false, "backstop: segment hidden on a secret poll id")
backstop_spell_id = 403
cost_by_query[999] = { { type = 0, cost = 111 } }
pb.cast_query = 999
costseg.statusbar_log = nil
pb.update(ST)
eq(pb.last_state.cost_query, 999, "backstop: the event latch wins when present")
eq(seg_last("SetValue").value, 111, "backstop: the latched spell's cost paints")
pb.cast_query = nil
backstop_spell_id = nil

-- 13f. Queued previews (phase ii-a): warrior HS, druid Maul by name, cast wins.
power.type, power.value, power.max = pb.POWER_RAGE, 55, 100
ST.player_class = "WARRIOR"
cost_by_query[78] = { { type = 1, cost = 15 } }
usable_by_query[78] = { true, false }
st.power_bar_preview = { query = 78, class = "WARRIOR" }
costseg.statusbar_log = nil
pb.update(ST)
eq(costseg.shown, true, "preview: a queued Heroic Strike paints the segment")
eq(seg_last("SetValue").value, 15, "preview: the segment carries the queued spell's cost")
eq(pb.last_state.cost_query_source, "preview", "preview: the source is named")
st.power_bar_preview = { query = 78, class = "DRUID" }
pb.update(ST)
eq(costseg.shown, false, "preview: another class's stale latch is ignored")
st.power_bar_preview = { query = 78 }
pb.update(ST)
eq(costseg.shown, true, "preview: an unstamped latch still paints")
st.power_bar_preview = { query = SECRET_QUERY_NUM, class = "WARRIOR" }
pb.update(ST)
eq(costseg.shown, false, "preview: a secret query hides (fail-closed)")
ST.player_class = "DRUID"
cost_by_query["Maul"] = { { type = 1, cost = 18 } }
usable_by_query["Maul"] = { true, false }
st.power_bar_preview = { query = "Maul", class = "DRUID" }
costseg.statusbar_log = nil
pb.update(ST)
eq(costseg.shown, true, "preview: a queued Maul (name query) paints the segment")
eq(seg_last("SetValue").value, 18, "preview: the segment carries Maul's cost")
ST.player_class = "WARRIOR"
st.power_bar_preview = { query = 78, class = "WARRIOR" }
cost_by_query[403] = { { type = 1, cost = 30 } }
usable_by_query[403] = { true, false }
pb.cast_query = 403
costseg.statusbar_log = nil
pb.update(ST)
eq(pb.last_state.cost_query, 403, "preview: an active cast wins over the queued preview")
eq(seg_last("SetValue").value, 30, "preview: the cast's cost paints while casting")
pb.cast_query = nil
st.power_bar_preview = nil
pb.update(ST)
eq(costseg.shown, false, "preview: a cleared latch hides the segment")
ST.player_class = "HUNTER"
power.type, power.value, power.max = pb.POWER_MANA, 1500, 3000

--=========================================================================================
-- Diag P1: pb.poll driver-health stamps (pb.last_tick_at / pb.quarantined /
-- pb.failures / pb.last_error) - the fields diag.lua's pbq/drv lines read. A
-- throwing UnitPowerType walks the real poll quarantine: stamp on every attempt,
-- failures counted, quarantined latched at QUARANTINE_ROWS. The quarantine is
-- RECOVERABLE (F1, weave_range B-6 mirror): the driver stays armed, the body
-- is skipped until the backoff window closes, then a success clears all.
-- (The harness clock is pinned at 100, so quarantine_until is forced elapsed
-- below to simulate the window closing.)
--=========================================================================================
do
    local orig_type = st.api.UnitPowerType
    st.api.UnitPowerType = function() error("unit power type boom") end
    pb.failures = nil
    pb.quarantined = false
    pb.quarantine_until = nil
    pb.quarantine_streak = 0
    pb.poll(ST)
    eq(pb.failures, 1, "diag-p1 pbq: one throwing tick counts one failure")
    eq(pb.quarantined, false, "diag-p1 pbq: one failure does not quarantine")
    check(type(pb.last_error) == "string"
        and pb.last_error:find("unit power type boom", 1, true) ~= nil,
        "diag-p1 pbq: the poll records the error text for the pbq line")
    eq(pb.last_tick_at, 100, "diag-p1 drv: pb.poll stamps last_tick_at on every attempt")
    for _ = 2, pb.QUARANTINE_ROWS do
        pb.poll(ST)
    end
    eq(pb.failures, pb.QUARANTINE_ROWS,
        "diag-p1 pbq: consecutive throws accumulate to the quarantine threshold")
    eq(pb.quarantined, true, "diag-p1 pbq: the threshold latches quarantined")
    check(type(pb.quarantine_until) == "number",
        "F1 pbq: quarantine sets a backoff window (recoverable, driver stays armed)")
    eq(pb.quarantine_until, 100 + pb.RECOVERY_SECONDS,
        "F1 pbq: the first backoff window is RECOVERY_SECONDS past the pinned clock")
    st.api.UnitPowerType = orig_type
    pb.poll(ST)
    eq(pb.quarantined, true, "F1 pbq: inside the backoff window the body is skipped (still quarantined)")
    eq(pb.failures, pb.QUARANTINE_ROWS, "F1 pbq: inside the window no new failure is counted")
    pb.quarantine_until = nil -- simulate the window closing (pinned clock)
    pb.poll(ST)
    eq(pb.failures, nil, "diag-p1 pbq: a success clears the failure streak")
    eq(pb.quarantined, false, "diag-p1 pbq: a success clears the quarantine latch")
    eq(pb.quarantine_until, nil, "F1 pbq: a success clears the backoff window")
    eq(pb.quarantine_streak, 0, "F1 pbq: a success resets the backoff streak")
    eq(pb.last_tick_at, 100, "diag-p1 drv: the successful poll restamps last_tick_at")
end

print(string.format("PASS  power_bar_state.lua (%d checks)", checks))
if failures > 0 then
    print(string.format("FAIL  power_bar_state.lua: %d of %d checks failed", failures, checks))
    os.exit(1)
end
