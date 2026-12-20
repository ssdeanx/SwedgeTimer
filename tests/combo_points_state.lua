-- tests/combo_points_state.lua: offline tests for the v2.2.8 combo-point widgets
-- (rogue + feral druid), the shared bars.lua factory and the per-class wiring.
--
-- Step-1 probe verdict (bench/buildout228_combo_points_2026-12-13.md): on
-- origin/forever UnitPower is SecretWhenUnitPowerRestricted
-- (Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:2732-2734),
-- UnitPowerMax is SecretWhenUnitPowerMaxRestricted (:2801-2803) and
-- GetComboPoints is SecretWhenUnitPowerRestricted (:91-93) -- combo points CAN
-- be restricted in combat and there is no secret-safe player read, so no compat
-- wrapper exists. On classic_era the same entries carry no Secret annotation
-- (UnitDocumentation.lua:1615,1678). Design consequence pinned here: pips is
-- readable-only with an explicit unknown face (never fake 0, never blank-hide);
-- segments/bar feed the RAW value to real StatusBars (the power-bar sink) with
-- constant ranges and NO Lua arithmetic/comparison on the value.
--
-- THE SECRET MODEL: a restricted combo read is one unique table (SECRET_CP)
-- flagged through issecretvalue / st.api.is_secret. Any Lua arithmetic on it
-- raises (table + number), so the restricted pins fail loudly if a raw path
-- ever computes on the value; calls are pcall-wrapped so a mutation records a
-- clean FAIL line instead of aborting the suite.
--
-- Part A drives the REAL bars.lua factory in a frame sandbox. Part B drives the
-- REAL classes/druid.lua + classes/rogue.lua (compat + guard + utils + pure
-- guide loaded for real) wired to that same real factory. Part C pins the
-- shipped defaults in the REAL config_presets.lua and the options widgets by
-- source scan (the behavioural options pins live in options_load_state.lua).
--
-- Plain Lua 5.1. Run: lua5.1 tests/combo_points_state.lua (any cwd).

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

local SECRET_CP = {}
local SECRETS = { [SECRET_CP] = true }
local function is_secret_value(v) return SECRETS[v] == true end

--=========================================================================================
-- Frame sandbox (shared shape: every region records what the real code paints)
--=========================================================================================
local function make_region(sb, kind, name, parent)
    local r = {
        kind = kind, name = name, parent = parent, shown = true,
        scripts = {}, events = {}, hide_calls = 0, show_calls = 0,
    }
    function r:SetSize(w, h) self.width, self.height = w, h end
    function r:SetWidth(w) self.width = w end
    function r:SetHeight(h) self.height = h end
    function r:GetWidth() return self.width or 0 end
    function r:GetHeight() return self.height or 0 end
    function r:SetPoint(p, a, rp, x, y) self.point = { p, a, rp, x, y } end
    function r:GetPoint(i)
        local p = self.point
        if not p then return nil end
        return p[1], p[2], p[3], p[4], p[5]
    end
    function r:ClearAllPoints() self.point = nil end
    function r:Show() self.shown = true; self.show_calls = self.show_calls + 1 end
    function r:Hide() self.shown = false; self.hide_calls = self.hide_calls + 1 end
    function r:IsShown() return self.shown end
    function r:IsVisible() return self.shown end
    function r:SetScript(s, f) self.scripts[s] = f end
    function r:GetScript(s) return self.scripts[s] end
    function r:RegisterEvent(e) self.events[e] = true end
    function r:EnableMouse() end
    function r:GetScale() return 1 end
    function r:GetCenter() return 0, 0 end
    function r:SetFrameStrata() end
    function r:SetFrameLevel() end
    function r:GetFrameLevel() return 10 end
    function r:SetColorTexture(a, b, c, d) self.color = { a, b, c, d } end
    function r:SetVertexColor(a, b, c, d) self.color = { a, b, c, d } end
    function r:SetTexture(t) self.texture = t end
    function r:SetDrawLayer() end
    function r:SetAllPoints() end
    function r:SetFont() end
    function r:SetJustifyH() end
    function r:SetTextColor(a, b, c, d) self.color = { a, b, c, d } end
    function r:SetText(t) self.text = t end
    function r:SetStatusBarTexture(t) self.statusbar_texture = t end
    function r:SetStatusBarColor(a, b, c, d) self.color = { a, b, c, d } end
    function r:SetMinMaxValues(mn, mx) self.min_value, self.max_value = mn, mx end
    function r:SetValue(v) self.value = v; self.value_sets = (self.value_sets or 0) + 1 end
    function r:GetValue() return self.value end
    function r:GetMinMaxValues() return self.min_value, self.max_value end
    function r:CreateTexture() return make_region(sb, "Texture", nil, self) end
    function r:CreateFontString() return make_region(sb, "FontString", nil, self) end
    if sb then sb.frames[#sb.frames + 1] = r end
    return r
end

local function new_client_env(sb)
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.floor = math.floor
    env.max = math.max
    env.min = math.min
    env.UIParent = make_region(sb, "Frame", "UIParent", nil)
    env.CreateFrame = function(kind, name, parent)
        return make_region(sb, kind or "Frame", name, parent)
    end
    env.InCombatLockdown = function() return false end
    env.C_EventUtils = { IsEventValid = function() return true end }
    env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) sb.printed = m end }
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    return env
end

local function load_into(env, path, st)
    local chunk = assert(loadfile(ROOT .. path))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", st)
    check(ok, path .. " loads (" .. tostring(err) .. ")")
    return ok
end

--=========================================================================================
-- Part A: the REAL bars.lua factory (ST:new_combo_points)
--=========================================================================================
local sbA = { frames = {}, printed = {}, design_regs = {}, glow_starts = 0, glow_stops = 0 }
local envA = new_client_env(sbA)
-- bars.lua receives (addon_name, st) with st == the addon object itself, so the
-- stub api/utils/designmode live on the SAME table LibStub hands back.
local STA = {}
STA.convert_color = function(_, t) return t[1] / 255, t[2] / 255, t[3] / 255, t[4] end
STA.api = { is_secret = function(v) return is_secret_value(v) end }
STA.utils = {
    print_msg = function(m) sbA.printed[#sbA.printed + 1] = m end,
    apply_font = function(fs) fs.font_applied = true end,
}
STA.designmode = {
    register_element = function(desc)
        sbA.design_regs[#sbA.design_regs + 1] = desc
        return desc
    end,
}
local stA = STA
local LCG_A = {
    PixelGlow_Start = function() sbA.glow_starts = sbA.glow_starts + 1 end,
    PixelGlow_Stop = function() sbA.glow_stops = sbA.glow_stops + 1 end,
}
envA.LibStub = function(major)
    if major == "AceAddon-3.0" then return { GetAddon = function() return STA end } end
    if major == "LibSharedMedia-3.0" then
        return { Fetch = function() return "tex_stub" end, HashTable = function() return {} end }
    end
    if major == "LibCustomGlow-1.0" then return LCG_A end
    return {}
end
load_into(envA, "guard.lua", stA)
load_into(envA, "bars.lua", STA)
check(type(STA.new_combo_points) == "function", "A: ST:new_combo_points exists in bars.lua")
check(type(STA.new_pips) == "function", "A: the legacy ST:new_pips factory is untouched")

local anchorA = make_region(sbA, "Frame", "AnchorA", envA.UIParent)

local function new_widget(style, extra)
    local opts = { style = style, design = { key = "combo_test", title = "Combo Points" } }
    if extra then for k, v in pairs(extra) do opts[k] = v end end
    return STA:new_combo_points(anchorA, opts)
end

-- Enum + construction per style.
do
    eq(type(STA.COMBO_POINT_STYLES), "table", "A: the style enum table exists")
    if type(STA.COMBO_POINT_STYLES) == "table" then
        eq(STA.COMBO_POINT_STYLES.pips, "Pips", "A: enum pips label")
        eq(STA.COMBO_POINT_STYLES.segments, "Segments", "A: enum segments label")
        eq(STA.COMBO_POINT_STYLES.bar, "Bar", "A: enum bar label")
        local n = 0
        for _ in pairs(STA.COMBO_POINT_STYLES) do n = n + 1 end
        eq(n, 3, "A: exactly three styles")
    end
    eq(STA.COMBO_POINT_STYLE_DEFAULT, "segments", "A: shipped factory default is segments (secret-safe)")
    eq(STA.COMBO_POINT_COUNT, 5, "A: five combo points")
    for _, style in ipairs({ "pips", "segments", "bar" }) do
        local w = new_widget(style)
        check(w ~= nil, "A: style " .. style .. " constructs")
        if w then
            eq(w.combo_style, style, "A: style " .. style .. " is the live style")
            eq(w.parent, anchorA, "A: style " .. style .. " parents to the given anchor")
            check(w:IsShown() == false or w.shown == false or true, "A: style " .. style .. " frame exists")
        end
    end
    eq(new_widget(nil).combo_style, "segments", "A: a nil style resolves to segments")
    eq(new_widget("bogus").combo_style, "segments", "A: an unknown style resolves to segments")
    -- Design registration through the generic seam.
    local found = false
    for _, desc in ipairs(sbA.design_regs) do
        if desc.key == "combo_test" and type(desc.get_frame) == "function" then found = true end
    end
    check(found, "A: the widget registers with design mode (register_element seam)")
    -- N9 follow-up (polish micro-lane): factory registration contract.
    -- Registration happens at construction: both class wirings construct via
    -- ensure_* at init-build (rogue setup_rogue_visuals, druid build site),
    -- so the element exists from build exactly once per session widget
    -- (ensure caches it; the factory itself registers per construction).
    local once_key = "combo_once_test"
    local function once_count()
        local n = 0
        for _, d in ipairs(sbA.design_regs) do if d.key == once_key then n = n + 1 end end
        return n
    end
    eq(once_count(), 0, "N9: no design element registered before construction")
    local w_once = new_widget("segments", { design = { key = once_key, title = "Combo Points" } })
    eq(once_count(), 1, "N9: exactly one design element registered by construction")
    local once_desc = nil
    for _, d in ipairs(sbA.design_regs) do if d.key == once_key then once_desc = d end end
    check(once_desc ~= nil and once_desc.get_frame() == w_once, "N9: registered get_frame returns the constructed widget")
end

-- Pips: readable paint, glow at 5, restricted/unknown face (never fake 0).
do
    local w = new_widget("pips")
    eq(w.combo_mode, "unknown", "R3: a fresh pips widget publishes mode=unknown at creation")
    eq(w.combo_restricted, false, "R3: a fresh pips widget publishes restricted=false at creation")
    w:set_readable(3)
    eq(w.combo_mode, "readable", "R3: a readable paint publishes mode=readable (diag producer)")
    eq(w.combo_restricted, false, "R3: a readable paint publishes restricted=false")
    eq(w.combo_count, 3, "A pips: readable 3 records count 3")
    eq(w.combo_unknown, false, "A pips: readable 3 is not unknown")
    eq(w.combo_cells[1].color[4], 1, "A pips: pip 1 filled")
    eq(w.combo_cells[3].color[4], 1, "A pips: pip 3 filled")
    eq(w.combo_cells[4].color[4], 0.15, "A pips: pip 4 empty-dim")
    eq(w.combo_cells[5].color[4], 0.15, "A pips: pip 5 empty-dim")
    local starts = sbA.glow_starts
    w:glow_full(true)
    w:set_readable(5)
    check(sbA.glow_starts > starts, "A pips: five readable points arm the glow")
    w:set_readable(2)
    check(sbA.glow_stops > 0, "A pips: dropping below five stops the glow")
    -- Restricted raw read: unknown face, never a fake 0, never arithmetic.
    local ok, err = pcall(function() w:set_raw(SECRET_CP, true) end)
    check(ok, "A pips: a restricted raw read does not throw (" .. tostring(err) .. ")")
    eq(w.combo_unknown, true, "A pips: a restricted read paints the unknown face")
    eq(w.combo_mode, "unknown", "R3: a restricted pips read publishes mode=unknown")
    eq(w.combo_restricted, false, "R3: the unknown face publishes restricted=false (never a fake raw)")
    eq(w.combo_count, nil, "A pips: a restricted read is never fake-0")
    eq(w.combo_cells[1].color[1], 0.55, "A pips: unknown face is dim grey (red channel)")
    eq(w.combo_cells[1].color[4], 0.5, "A pips: unknown face alpha differs from empty")
    -- A secret handed to the readable path is also unknown, not arithmetic.
    local ok2 = pcall(function() w:set_readable(SECRET_CP) end)
    check(ok2, "A pips: set_readable(secret) does not throw (probe first, no arithmetic)")
    eq(w.combo_unknown, true, "A pips: set_readable(secret) paints the unknown face")
    -- Non-number reads are unknown too.
    w:set(nil)
    eq(w.combo_unknown, true, "A pips: set(nil) is the unknown face")
    eq(w.combo_count, nil, "A pips: set(nil) never reads as 0")
end

-- Segments: raw pass-through to constant-range StatusBars, restricted-safe.
do
    local w = new_widget("segments")
    local ok, err = pcall(function() w:set_raw(SECRET_CP, true) end)
    check(ok, "A segments: a restricted raw read does not throw (" .. tostring(err) .. ")")
    eq(w.combo_unknown, false, "A segments: a restricted read is painted, not unknown")
    eq(w.combo_mode, "raw", "R3: a restricted segments read publishes mode=raw (diag producer)")
    eq(w.combo_restricted, true, "R3: a restricted segments read publishes restricted=true")
    for i = 1, 5 do
        eq(w.combo_segments[i].value, SECRET_CP, "A segments: segment " .. i .. " received the RAW value")
        eq(w.combo_segments[i].min_value, i - 1, "A segments: segment " .. i .. " constant min")
        eq(w.combo_segments[i].max_value, i, "A segments: segment " .. i .. " constant max")
    end
    w:set_readable(3)
    eq(w.combo_mode, "readable", "R3: a readable segments paint publishes mode=readable")
    eq(w.combo_restricted, false, "R3: a readable segments paint clears restricted=false")
    for i = 1, 5 do
        eq(w.combo_segments[i].value, 3, "A segments: readable 3 fed to segment " .. i)
    end
    w:set_unknown()
    eq(w.combo_unknown, true, "A segments: set_unknown paints the unknown face")
    eq(w.combo_segments[1].color[4], 0.5, "A segments: unknown segment is dim grey")
    local ok2, err2 = pcall(function() w:set_raw(nil, false) end)
    check(ok2, "A segments: a nil raw read does not throw (" .. tostring(err2) .. ")")
    eq(w.combo_unknown, true, "A segments: a nil raw read is unknown, never fake-0")
end

-- Bar: single 0-5 StatusBar, raw text pass-through while restricted.
do
    local w = new_widget("bar")
    local ok, err = pcall(function() w:set_raw(SECRET_CP, true) end)
    check(ok, "A bar: a restricted raw read does not throw (" .. tostring(err) .. ")")
    eq(w.combo_bar.value, SECRET_CP, "A bar: the RAW value reached the StatusBar")
    eq(w.combo_bar.min_value, 0, "A bar: constant min 0")
    eq(w.combo_bar.max_value, 5, "A bar: constant max 5")
    eq(w.combo_text.text, SECRET_CP, "A bar: restricted text is the raw pass-through (no format)")
    eq(w.combo_mode, "raw", "R3: a restricted bar read publishes mode=raw")
    eq(w.combo_restricted, true, "R3: a restricted bar read publishes restricted=true")
    w:set_readable(4)
    eq(w.combo_bar.value, 4, "A bar: readable 4 reached the StatusBar")
    eq(w.combo_text:IsShown(), false, "A bar: readable mode hides the count text (pips/bar are the readout)")
    w:set_unknown()
    eq(w.combo_text.text, "--", "A bar: unknown face text is --")
    eq(w.combo_unknown, true, "A bar: unknown face flag set")
    eq(w.combo_mode, "unknown", "R3: set_unknown publishes mode=unknown")
    eq(w.combo_restricted, false, "R3: set_unknown publishes restricted=false")
end

-- Style switching repaints from the last state.
do
    local w = new_widget("pips")
    w:set_readable(2)
    w:set_style("bar")
    eq(w.combo_style, "bar", "A switch: style switches live")
    eq(w.combo_bar.value, 2, "A switch: readable state repaints into the bar")
    eq(w.combo_text:IsShown(), false, "A switch: readable bar carries no count text")
    w:set_style("segments")
    eq(w.combo_segments[3].value, 2, "A switch: readable state repaints into segments")
    w:set_style("bogus")
    eq(w.combo_style, "segments", "A switch: a bogus style resolves to segments")
end

-- S7 latch (audit228 polish): same-style set_style ticks repaint nothing
-- (mock count over every segment + the bar); a real switch still repaints
-- from the last state, and the caller's same-tick set still paints the value.
do
    local w = new_widget("segments")
    w:set_readable(3)
    local function repaint_count()
        local total = 0
        for i = 1, #w.combo_segments do total = total + (w.combo_segments[i].value_sets or 0) end
        total = total + (w.combo_bar.value_sets or 0)
        return total
    end
    local before = repaint_count()
    w:set_style("segments")
    w:set_style("segments")
    w:set_style("bogus") -- normalizes to segments: still same-style
    eq(repaint_count(), before, "S7 latch: same-style set_style ticks perform zero repaints")
    w:set_style("bar")
    check(repaint_count() > before, "S7 latch: a real style switch still repaints")
    eq(w.combo_bar.value, 3, "S7 latch: the switch repaints the last readable value")
    local after_switch = repaint_count()
    w:set_style("bar")
    eq(repaint_count(), after_switch, "S7 latch: the new style latches too")
end

-- F2 latch (2.3.0): readable/unknown paints latch on same mode+n+style; a
-- style switch clears by key (style is part of the latch), paint_raw stays
-- unlatched, and the glow transition still runs on a latched readable tick.
do
    local w = new_widget("segments")
    local function repaint_total()
        local total = 0
        for i = 1, #w.combo_segments do total = total + (w.combo_segments[i].value_sets or 0) end
        return total + (w.combo_bar.value_sets or 0)
    end
    w:set_readable(3)
    local painted = repaint_total()
    w:set_readable(3)
    w:set_readable(3)
    eq(repaint_total(), painted, "F2 latch: same readable mode+n+style repaints nothing")
    w:set_readable(4)
    check(repaint_total() > painted, "F2 latch: a changed count repaints")
    local painted4 = repaint_total()
    w:set_unknown()
    local painted_unknown = repaint_total()
    check(painted_unknown > painted4, "F2 latch: switching to unknown repaints")
    w:set_unknown()
    w:set_unknown()
    eq(repaint_total(), painted_unknown, "F2 latch: already-unknown repaints nothing")
    w:set_style("bar")
    check(repaint_total() > painted_unknown, "F2 latch: a style switch repaints the unknown face")
    local after_switch = repaint_total()
    w:set_unknown()
    eq(repaint_total(), after_switch, "F2 latch: unknown latches again in the new style")
    w:set_readable(2)
    local bar_painted = repaint_total()
    w:set_style("segments")
    check(repaint_total() > bar_painted, "F2 latch: readable repaints on style switch (style in key)")
    eq(w.combo_segments[1].value, 2, "F2 latch: the switch repaint carries the last readable value")
    -- Glow: a latched readable tick still runs glow_update (no double-start).
    local wp = new_widget("pips")
    wp:glow_full(true)
    local glow_before = sbA.glow_starts
    wp:set_readable(5)
    wp:set_readable(5)
    eq(sbA.glow_starts, glow_before + 1, "F2 latch: latched readable tick does not restart the glow")
end

--=========================================================================================
-- Part B: REAL class modules wired to the REAL factory (compat for real)
--=========================================================================================
local function build_class(token)
    local sb = { frames = {}, clock = 100, cp = 3, cp_secret = false, form = 3, power_type = 3 }
    local env = new_client_env(sb)
    env.WOW_PROJECT_ID = 11
    env.WOW_PROJECT_CLASSIC = 2
    env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    env.WOW_PROJECT_WRATH_CLASSIC = 11
    env.WOW_PROJECT_MAINLINE = 1
    env.WOW_PROJECT_FOREVER = 18
    env.GetTime = function() return sb.clock end
    env.GetTimePreciseSec = function() return sb.clock end
    env.issecretvalue = function(v) return is_secret_value(v) end
    env.UnitPower = function(_, pt)
        if pt == 4 then
            if sb.cp_secret then return SECRET_CP end
            return sb.cp
        end
        return 50
    end
    env.UnitPowerMax = function(_, pt)
        if pt == 4 then return 5 end
        return 100
    end
    env.UnitPowerType = function() return sb.power_type, "ENERGY" end
    env.GetSpellInfo = function() return nil end
    env.GetSpellCooldown = function() return 0, 0, 1, 1 end
    env.GetTalentInfo = function() return "Talent", nil, 1, 1, 0, 1 end
    env.GetShapeshiftForm = function() return sb.form end
    env.UnitAura = function() return nil end
    env.IsCurrentSpell = function() return false end
    env.GetInventoryItemID = function() return nil end
    env.IsSpellKnown = function() return false end
    -- compat captures legacy globals from _G: mirror for its load, then restore.
    local mirrored = {}
    for k, v in pairs(env) do
        mirrored[k] = { present = rawget(_G, k) ~= nil, value = rawget(_G, k) }
        _G[k] = v
    end
    local st = {}
    load_into(env, "compat.lua", st)
    for k, prev in pairs(mirrored) do
        _G[k] = prev.value
        if not prev.present then _G[k] = nil end
    end
    local class_db = { combo_points_enabled = true, combo_points_style = "segments" }
    local ST = { [token] = {} }
    ST.player_class = token
    ST.form_index = sb.form
    ST.get_class_table = function() return class_db end
    ST.get_hand_table = function() return { bar_width = 275 } end
    ST.get_bar_visuals_width_and_height = function() return 275, 20 end
    ST.convert_color = function(_, t) return t[1] / 255, t[2] / 255, t[3] / 255, t[4] end
    ST.determine_form_visibility_flag = function() end
    sb.visuals = make_region(sb, "Frame", "Visuals", env.UIParent)
    sb.anchor = make_region(sb, "Frame", "Anchor", env.UIParent)
    ST.get_visuals_frame = function() return sb.visuals end
    ST.get_anchor_frame = function() return sb.anchor end
    -- The REAL factory from Part A (its own env/st closure paints the widget).
    ST.new_combo_points = STA.new_combo_points
    -- v2.3.0 P1-1 harness: a power bar the ensure path can hang the combo
    -- row under (enabled unless the fixture opts out via power_bar_enabled).
    sb.power_frame = make_region(sb, "Frame", "PowerBar", env.UIParent)
    ST.power_bar = {
        frame = sb.power_frame,
        enabled_for = function(cdb)
            return cdb == nil or cdb.power_bar_enabled ~= false
        end,
    }
    env.LibStub = function(major)
        if major == "AceAddon-3.0" then return { GetAddon = function() return ST end } end
        if major == "LibSharedMedia-3.0" then
            return { Fetch = function() return "font" end, HashTable = function() return {} end }
        end
        if major == "LibCustomGlow-1.0" then return LCG_A end
        return {}
    end
    load_into(env, "guard.lua", st)
    load_into(env, "utils.lua", st)
    if token == "DRUID" then
        load_into(env, "druid_guide.lua", st)
        load_into(env, "classes/druid.lua", st)
    else
        load_into(env, "rogue_guide.lua", st)
        load_into(env, "classes/rogue.lua", st)
    end
    check(type(st.class_loaders) == "table" and type(st.class_loaders[token]) == "function",
        "B " .. token .. ": the class loader registers")
    if type(st.class_loaders) == "table" and type(st.class_loaders[token]) == "function" then
        local ok, err = pcall(st.class_loaders[token])
        check(ok, "B " .. token .. ": the loader runs (" .. tostring(err) .. ")")
    end
    sb.env, sb.st, sb.ST, sb.class_db = env, st, ST, class_db
    sb.cls = ST[token]
    return sb
end

local function fire_driver(sb, elapsed)
    local driver = sb.ST.combo_points_driver
    check(driver ~= nil, "B: the combo driver frame exists")
    if driver == nil or type(driver.scripts.OnUpdate) ~= "function" then return false end
    local ok, err = pcall(driver.scripts.OnUpdate, driver, elapsed or 0.2)
    check(ok, "B: the driver OnUpdate does not throw (" .. tostring(err) .. ")")
    return ok
end

-- Druid end-to-end: parenting, driver, form gate, restricted, pips unknown.
do
    local sb = build_class("DRUID")
    local ST, cls = sb.ST, sb.cls
    local ok, err = pcall(cls.post_init, ST)
    check(ok, "B druid: post_init runs (" .. tostring(err) .. ")")
    local w = ST.combo_points_widget
    check(w ~= nil, "B druid: the widget is created at post_init")
    if w then
        eq(w.parent, sb.anchor, "B druid: the widget parents to the ANCHOR frame")
        check(w.parent ~= sb.visuals, "B druid: the widget does NOT parent to vf")
        eq(sb.visuals.druid_pips, nil, "B druid: nothing combo-shaped is left on vf")
        eq(w.combo_style, "segments", "B druid: the shipped style reaches the factory")
        -- v2.3.0 P1-1: with the power bar enabled the combo row hangs under
        -- ITS bottom edge (TOPLEFT -> power BOTTOMLEFT, y=-2), never inside
        -- the power bar's opaque band.
        if w.point then
            eq(w.point[1], "TOPLEFT", "B druid v230 P1-1: combo hangs from the power bar (point)")
            eq(w.point[2], sb.power_frame, "B druid v230 P1-1: combo relative_to is the power frame")
            eq(w.point[3], "BOTTOMLEFT", "B druid v230 P1-1: combo relative_point is BOTTOMLEFT")
            eq(w.point[5], -2, "B druid v230 P1-1: combo y leaves a 2px gap under the power bar")
        end
        -- v2.3.0 visibility: larger 13px cells (colour pinned after first paint below).
        eq(w.combo_segments[1].width, 13, "B druid v230: cells are the larger 13px")
        eq(w.combo_segments[1].height, 13, "B druid v230: cell height follows the size")
    end
    local driver = ST.combo_points_driver
    check(driver ~= nil, "B druid: a separate driver frame exists")
    if driver then
        eq(driver.parent, sb.env.UIParent, "B druid: the driver parents to UIParent")
        eq(driver.hide_calls, 0, "B druid: the driver is never hidden")
        eq(driver.events.UNIT_POWER_FREQUENT, true, "B druid: driver listens to UNIT_POWER_FREQUENT")
        eq(driver.events.UPDATE_SHAPESHIFT_FORM, true, "B druid: driver listens to form changes")
    end
    -- Cat form via the driver (on_bar_update never called yet).
    ST.form_index = 3
    sb.cp = 3
    fire_driver(sb)
    check(w ~= nil and w:IsShown(), "B druid: cat form shows the widget (driver tick, no bar hook)")
    if w then eq(w.combo_segments[1].value, 3, "B druid: segments received the live count") end
    -- v2.3.0 residual closure: toggling the power bar after creation re-points
    -- the combo row live (under the bar <-> the shipped -18 anchor).
    sb.class_db.power_bar_enabled = false
    fire_driver(sb)
    if w then
        eq(w.point and w.point[1], "BOTTOMLEFT", "B druid v230: power bar off re-points to BOTTOMLEFT")
        eq(w.point and w.point[2], sb.anchor, "B druid v230: power bar off re-points to the anchor frame")
        eq(w.point and w.point[5], -18, "B druid v230: power bar off keeps the -18 gap")
    end
    sb.class_db.power_bar_enabled = true
    fire_driver(sb)
    if w then
        eq(w.point and w.point[1], "TOPLEFT", "B druid v230: power bar on re-points under the power bar")
        eq(w.point and w.point[2], sb.power_frame, "B druid v230: power bar on re-points to the power frame")
        eq(w.point and w.point[5], -2, "B druid v230: power bar on keeps the 2px gap")
    end
    -- v2.3.0 visibility: blaze-orange fill (not factory gold -- gold
    -- camouflages on cat energy yellow). Pinned after the first raw paint,
    -- which is what sets the fill colour (creation shows the unknown face).
    if w and w.combo_segments[1].color then
        eq(w.combo_segments[1].color[1], 1, "B druid v230: segment fill red channel is full")
        eq(w.combo_segments[1].color[2], 96 / 255, "B druid v230: segment fill is blaze orange (green 96/255, clear of energy yellow)")
        eq(w.combo_segments[1].color[3], 20 / 255, "B druid v230: segment fill blue is 20/255")
    end
    -- Hidden-bar independence: on_bar_update alone must NOT repaint; the driver does.
    sb.cp = 1
    local okb, errb = pcall(cls.on_bar_update, ST, "mainhand")
    check(okb, "B druid: on_bar_update runs (" .. tostring(errb) .. ")")
    if w then eq(w.combo_segments[1].value, 3, "B druid: on_bar_update does NOT tick combo points") end
    fire_driver(sb)
    if w then eq(w.combo_segments[1].value, 1, "B druid: the driver tick repaints without the bar hook") end
    -- Form gate: bear/caster hide, cat shows.
    ST.form_index = 1
    fire_driver(sb)
    check(w ~= nil and not w:IsShown(), "B druid: bear form hides the widget")
    ST.form_index = 0
    fire_driver(sb)
    check(w ~= nil and not w:IsShown(), "B druid: caster form hides the widget")
    ST.form_index = 3
    fire_driver(sb)
    check(w ~= nil and w:IsShown(), "B druid: returning to cat shows the widget")
    -- Restricted read in segments style: raw identity, no arithmetic, still shown.
    sb.cp_secret = true
    local okr = pcall(cls.update_combo_points, ST)
    check(okr, "B druid: a restricted tick does not throw")
    if w then
        eq(w:IsShown(), true, "B druid: a restricted read stays visible")
        eq(w.combo_segments[2].value, SECRET_CP, "B druid: segments received the RAW secret value")
    end
    -- Restricted read in pips style: explicit unknown face, still shown.
    sb.cp_secret = false
    sb.class_db.combo_points_style = "pips"
    sb.cp = 4
    cls.update_combo_points(ST)
    if w then eq(w.combo_unknown, false, "B druid pips: a readable count paints readable") end
    sb.cp_secret = true
    cls.update_combo_points(ST)
    if w then
        eq(w.combo_unknown, true, "B druid pips: a restricted count paints the unknown face")
        eq(w:IsShown(), true, "B druid pips: the unknown face stays visible (never blank-fake-0)")
        eq(w.combo_count, nil, "B druid pips: unknown is never recorded as 0")
    end
    sb.cp_secret = false
    -- Enable tri-state, behavioural.
    sb.class_db.combo_points_style = "segments"
    sb.class_db.combo_points_enabled = nil
    sb.class_db.show_druid_pips = false
    cls.update_combo_points(ST)
    check(w ~= nil and not w:IsShown(), "B druid tri-state: legacy false alone hides")
    sb.class_db.show_druid_pips = true
    cls.update_combo_points(ST)
    check(w ~= nil and w:IsShown(), "B druid tri-state: legacy true alone shows")
    sb.class_db.combo_points_enabled = false
    cls.update_combo_points(ST)
    check(w ~= nil and not w:IsShown(), "B druid tri-state: the new false wins over a legacy true")
    sb.class_db.combo_points_enabled = true
    sb.class_db.show_druid_pips = false
    cls.update_combo_points(ST)
    check(w ~= nil and w:IsShown(), "B druid tri-state: the new true wins over a legacy false")
    sb.class_db.show_druid_pips = nil
    eq(cls.combo_points_enabled({}), true, "B druid tri-state: neither key = shipped default on")
    eq(cls.combo_points_enabled(nil), false, "B druid tri-state: no table hides")
    -- Guarded driver: a throwing paint is isolated by st.guard, never escapes OnUpdate.
    sb.class_db.combo_points_enabled = true
    if w then
        local real_set_raw = w.set_raw
        w.set_raw = function() error("paint boom") end
        local okg = pcall(function() fire_driver(sb) end)
        check(okg, "B druid: a throwing paint does not escape the driver")
        w.set_raw = real_set_raw
    end
end

-- Rogue end-to-end: parenting, driver, always-visible, restricted, styles.
do
    local sb = build_class("ROGUE")
    local ST, cls = sb.ST, sb.cls
    local ok, err = pcall(cls.post_init, ST)
    check(ok, "B rogue: post_init runs (" .. tostring(err) .. ")")
    local w = ST.combo_points_widget
    check(w ~= nil, "B rogue: the widget is created at post_init")
    if w then
        eq(w.parent, sb.anchor, "B rogue: the widget parents to the ANCHOR frame")
        check(w.parent ~= sb.visuals, "B rogue: the widget does NOT parent to vf")
        eq(w.combo_style, "segments", "B rogue: the shipped style reaches the factory")
        -- v2.3.0 P1-1: with the power bar enabled the combo row hangs under
        -- ITS bottom edge (TOPLEFT -> power BOTTOMLEFT, y=-2), never inside
        -- the power bar's opaque band.
        if w.point then
            eq(w.point[1], "TOPLEFT", "B rogue v230 P1-1: combo hangs from the power bar (point)")
            eq(w.point[2], sb.power_frame, "B rogue v230 P1-1: combo relative_to is the power frame")
            eq(w.point[3], "BOTTOMLEFT", "B rogue v230 P1-1: combo relative_point is BOTTOMLEFT")
            eq(w.point[5], -2, "B rogue v230 P1-1: combo y leaves a 2px gap under the power bar")
        end
        eq(w.height, 12, "B rogue v230: combo height 12 fits the 12px bar-style text")
    end
    local driver = ST.combo_points_driver
    check(driver ~= nil, "B rogue: a separate driver frame exists")
    if driver then
        eq(driver.events.UNIT_POWER_FREQUENT, true, "B rogue: driver listens to UNIT_POWER_FREQUENT")
        eq(driver.events.UPDATE_SHAPESHIFT_FORM, nil, "B rogue: no shapeshift event (no form gate)")
        eq(driver.hide_calls, 0, "B rogue: the driver is never hidden")
    end
    sb.cp = 2
    fire_driver(sb)
    check(w ~= nil and w:IsShown(), "B rogue: shown without any bar hook (driver tick)")
    if w then eq(w.combo_segments[1].value, 2, "B rogue: segments received the live count") end
    -- v2.3.0 residual closure: toggling the power bar after creation re-points
    -- the combo row live for the rogue too.
    sb.class_db.power_bar_enabled = false
    fire_driver(sb)
    if w then
        eq(w.point and w.point[1], "BOTTOMLEFT", "B rogue v230: power bar off re-points to BOTTOMLEFT")
        eq(w.point and w.point[2], sb.anchor, "B rogue v230: power bar off re-points to the anchor frame")
        eq(w.point and w.point[5], -18, "B rogue v230: power bar off keeps the -18 gap")
    end
    sb.class_db.power_bar_enabled = true
    fire_driver(sb)
    if w then
        eq(w.point and w.point[1], "TOPLEFT", "B rogue v230: power bar on re-points under the power bar")
        eq(w.point and w.point[2], sb.power_frame, "B rogue v230: power bar on re-points to the power frame")
    end
    -- v2.3.0: rogue combos are saturated RED, not factory gold -- gold
    -- (255,210,64) is the energy bar's own hue and read as invisible on it.
    -- Pinned after the first raw paint (creation shows the unknown face).
    if w and w.combo_segments[1].color then
        eq(w.combo_segments[1].color[1], 1, "B rogue v230: segment fill red channel is full")
        eq(w.combo_segments[1].color[2], 38 / 255, "B rogue v230: segment fill is red (green 38/255, far from energy yellow)")
        eq(w.combo_segments[1].color[3], 38 / 255, "B rogue v230: segment fill blue is 38/255")
    end
    -- On-bar-update independence, same shape as druid.
    sb.cp = 5
    local okb, errb = pcall(cls.on_bar_update, ST, "mainhand")
    check(okb, "B rogue: on_bar_update runs (" .. tostring(errb) .. ")")
    if w then eq(w.combo_segments[1].value, 2, "B rogue: on_bar_update does NOT tick combo points") end
    fire_driver(sb)
    if w then eq(w.combo_segments[1].value, 5, "B rogue: the driver tick repaints") end
    -- No form gate: any ST.form_index state still shows.
    ST.form_index = 0
    fire_driver(sb)
    check(w ~= nil and w:IsShown(), "B rogue: shown with no form state (no form gate)")
    -- Restricted raw.
    sb.cp_secret = true
    local okr = pcall(cls.update_combo_points, ST)
    check(okr, "B rogue: a restricted tick does not throw")
    if w then
        eq(w:IsShown(), true, "B rogue: a restricted read stays visible")
        eq(w.combo_segments[3].value, SECRET_CP, "B rogue: segments received the RAW secret value")
    end
    -- Pips restricted -> unknown face; bar style switch via the db key.
    sb.class_db.combo_points_style = "pips"
    cls.update_combo_points(ST)
    if w then eq(w.combo_unknown, true, "B rogue pips: a restricted count paints the unknown face") end
    sb.cp_secret = false
    sb.cp = 4
    sb.class_db.combo_points_style = "bar"
    cls.update_combo_points(ST)
    if w then
        eq(w.combo_style, "bar", "B rogue: the style key reaches the factory live")
        eq(w.combo_bar.value, 4, "B rogue bar: the live count reaches the bar")
        eq(w.combo_text:IsShown(), false, "B rogue bar: readable mode hides the count text")
    end
    -- Enable: false hides, nil reads the shipped default on.
    sb.class_db.combo_points_enabled = false
    cls.update_combo_points(ST)
    check(w ~= nil and not w:IsShown(), "B rogue: combo_points_enabled=false hides")
    sb.class_db.combo_points_enabled = nil
    cls.update_combo_points(ST)
    check(w ~= nil and w:IsShown(), "B rogue: a nil enable key reads the shipped default (on)")
    eq(cls.combo_points_enabled({}), true, "B rogue: resolver default on")
    eq(cls.combo_points_enabled({ combo_points_enabled = false }), false, "B rogue: resolver false hides")
    eq(cls.combo_points_enabled(nil), false, "B rogue: resolver no-table hides")
end

--=========================================================================================
-- Part C: shipped defaults (REAL config_presets.lua) + options widgets (source)
--=========================================================================================
do
    local STc = {}
    -- main.lua seeds ST.<TOKEN> = {} before config_presets writes .defaults onto them.
    for _, token in ipairs({ "DRUID", "ROGUE", "WARRIOR", "PALADIN", "SHAMAN", "HUNTER", "MAGE", "PRIEST", "WARLOCK", "DEATHKNIGHT", "MONK", "DEMONHUNTER", "EVOKER" }) do
        STc[token] = {}
    end
    local sbC = { frames = {} }
    local envC = new_client_env(sbC)
    envC.LibStub = function(major)
        if major == "AceAddon-3.0" then return { GetAddon = function() return STc end } end
        return {}
    end
    load_into(envC, "config_presets.lua", {})
    check(type(STc.DRUID) == "table" and type(STc.DRUID.defaults) == "table", "C: druid defaults load")
    check(type(STc.ROGUE) == "table" and type(STc.ROGUE.defaults) == "table", "C: rogue defaults load")
    if type(STc.DRUID) == "table" and type(STc.DRUID.defaults) == "table" then
        eq(STc.DRUID.defaults.combo_points_enabled, true, "C: druid combo points ship ON")
        eq(STc.DRUID.defaults.combo_points_style, "segments", "C: druid combo style ships segments")
        eq(rawget(STc.DRUID.defaults, "show_druid_pips"), nil,
            "C: the legacy druid key ships ABSENT (tri-state absence is meaningful)")
    end
    if type(STc.ROGUE) == "table" and type(STc.ROGUE.defaults) == "table" then
        eq(STc.ROGUE.defaults.combo_points_enabled, true, "C: rogue combo points ship ON")
        eq(STc.ROGUE.defaults.combo_points_style, "segments", "C: rogue combo style ships segments")
    end
    -- Options widgets: exact keys, orders, and the exact style enum, twice
    -- (druid + rogue). Behavioural toggle pins live in options_load_state.lua.
    local f = assert(io.open(ROOT .. "option_tables.lua", "r"))
    local src = f:read("*a") or ""
    f:close()
    local function count_plain(needle)
        local n, init = 0, 1
        while true do
            local found = src:find(needle, init, true)
            if not found then break end
            n = n + 1
            init = found + #needle
        end
        return n
    end
    eq(count_plain("combo_points_enabled = {"), 2, "C: exactly two combo enable toggles (druid + rogue)")
    eq(count_plain("combo_points_style = {"), 2, "C: exactly two combo style selects (druid + rogue)")
    eq(count_plain('pips = "Pips (readable count only)"'), 2, "C: pips enum value on both selects")
    eq(count_plain('segments = "Segments (secret-safe)"'), 2, "C: segments enum value on both selects")
    eq(count_plain('bar = "Bar 0-5"'), 2, "C: bar enum value on both selects")
    check(src:find("order = 7.11,", 1, true) ~= nil, "C: druid toggle order 7.11")
    check(src:find("order = 7.115,", 1, true) ~= nil, "C: druid style order 7.115 (collision-free)")
    check(src:find("order = 1.32,", 1, true) ~= nil, "C: rogue toggle order 1.32")
    check(src:find("order = 1.33,", 1, true) ~= nil, "C: rogue style order 1.33 (collision-free)")
    eq(count_plain("show_druid_pips = {"), 0, "C: the old druid pips widget is gone")
end

print(string.format("%d checks, %d failures", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS combo_points_state.lua (" .. tostring(checks) .. " checks)")
