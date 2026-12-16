-- tests/cast_bar_state.lua: offline tests for cast_bar.lua - the generic
-- cast bar for shaman + druid-balance (shipped ON) and paladin (opt-in),
-- hunter/warrior/rogue inert. Spec: bench/audit228_castbar_classes_2026-12-13.md.
--
-- Each scenario builds a FRESH sandbox (instrumented frames, scripted
-- st.api cast readers with counting stubs, secret sentinels whose arithmetic
-- and comparisons RAISE - the offline stand-in for a real secret value) and
-- loads the REAL cast_bar.lua into it, so driver lifecycle, the numeric and
-- duration-object faces, the per-class enable matrix and the secret
-- discipline are all checked against the shipped code.
--
-- MUTATION PROOFS (run on isolated /tmp/opencode copies; see
-- bench/buildout228_castbar_2026-12-13.md): hunter-skip removed (HUNTER in
-- SUPPORTED) fails the inert pins; arithmetic introduced on the duration
-- object fails the secret-face pin; the paladin preset flipped to true fails
-- the preset pin. Pristine passes all checks.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/cast_bar_state.lua  (any cwd works; ROOT follows arg[0]).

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
-- Sandbox builder: one fresh module + client stub per scenario
--=========================================================================================
local function build(opts)
    opts = opts or {}
    local sb = {
        clock = opts.clock or 100,
        in_combat = opts.in_combat == true,
        family = opts.family or "ERA",
        created = {},
        by_name = {},
        printed = {},
        reads = { cast = 0, duration = 0, spellinfo = 0 },
        cast = opts.cast,           -- { name, spell_id, start, finish } or nil
        secret_cast = opts.secret_cast, -- { dur, is_channel, raw_name, raw_spell_id } or nil
        spell_info = opts.spell_info or {
            [403] = { name = "Lightning Bolt", icon = "ICON_LB" },
            [16914] = { name = "Hurricane", icon = "ICON_HU" },
            [75] = { name = "Auto Shot", icon = "ICON_AS" },
        },
        secret_marks = {},          -- value -> true (api.is_secret answers true)
        timer_throws = false,
        text_throws = false,
        timer_arg = nil,
        timer_calls = 0,
        dm_registered = nil,
        reject_events = opts.reject_events or {}, -- event -> true (probe says invalid)
    }

    local RegionProto = {}
    local function region_methods()
        local region = RegionProto
        function region:SetSize(w, h) self.width, self.height = w, h end
        function region:GetWidth() return self.width end
        function region:GetHeight() return self.height end
        function region:SetWidth(w) self.width = w end
        function region:SetHeight(h) self.height = h end
        function region:SetPoint(point, relative, relative_point, x, y)
            self.points[#self.points + 1] = { point = point, relative = relative,
                relative_point = relative_point, x = x, y = y }
            self.point_calls = (self.point_calls or 0) + 1
        end
        function region:GetPoint(index)
            local p = self.points[index or 1]
            if not p then return nil end
            return p.point, p.relative, p.relative_point, p.x, p.y
        end
        function region:ClearAllPoints() self.points = {} end
        function region:Show() self.shown = true end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown == true end
        function region:SetFrameStrata(s) self.strata = s end
        function region:SetFrameLevel(l) self.frame_level = l end
        function region:GetFrameLevel() return self.frame_level or 10 end
        function region:GetScale() return 1 end
        function region:SetClampedToScreen(v) self.clamped = v end
        function region:EnableMouse(v) self.mouse_enabled = v end
        function region:SetScript(name, fn) self.scripts[name] = fn end
        function region:GetScript(name) return self.scripts[name] end
        function region:RegisterEvent(ev) self.events[ev] = true end
        function region:SetAllPoints() self.all_points = true end
        function region:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        function region:SetTexture(t) self.texture = t end
        function region:SetTextColor(r, g, b, a) self.text_color = { r, g, b, a } end
        function region:SetShadowColor(r, g, b, a) self.shadow_color = { r, g, b, a } end
        function region:SetShadowOffset(x, y) self.shadow_offset = { x, y } end
        function region:SetJustifyH(j) self.justify = j end
        function region:SetText(t) if sb.text_throws then error("SetText rejected the feed") end; self.text = t; self.text_sets = (self.text_sets or 0) + 1 end
        function region:GetText() return self.text end
        function region:SetStatusBarTexture(t) self.bar_texture = t end
        function region:SetStatusBarColor(r, g, b, a) self.bar_color = { r, g, b, a } end
        function region:SetMinMaxValues(lo, hi) self.bar_min, self.bar_max = lo, hi end
        function region:GetMinMaxValues() return self.bar_min, self.bar_max end
        function region:SetValue(v, interp) self.bar_value = v; self.bar_interp = interp end
        function region:GetValue() return self.bar_value end
        function region:SetTimerDuration(dur)
            sb.timer_calls = sb.timer_calls + 1
            sb.timer_arg = dur
            if sb.timer_throws then error("SetTimerDuration rejected the feed") end
            self.timer_duration = dur
        end
        function region:CreateTexture()
            local t = setmetatable({ kind = "Texture", shown = true, points = {},
                scripts = {}, events = {} }, { __index = RegionProto })
            return t
        end
        function region:CreateFontString()
            local f = setmetatable({ kind = "FontString", shown = true, points = {},
                scripts = {}, events = {} }, { __index = RegionProto })
            return f
        end
        return region
    end

    local function new_region(kind, name, parent)
        local region = setmetatable({
            kind = kind or "Frame", name = name, parent = parent,
            shown = true, width = 0, height = 0, frame_level = 10,
            points = {}, scripts = {}, events = {},
        }, { __index = RegionProto })
        region_methods()
        sb.created[#sb.created + 1] = region
        if name ~= nil then sb.by_name[name] = region end
        return region
    end
    sb.new_region = new_region

    local env = setmetatable({}, { __index = _G })
    env.UIParent = new_region("Frame", "UIParent", nil)
    env.CreateFrame = function(kind, name, parent) return new_region(kind or "Frame", name, parent) end
    env.InCombatLockdown = function() return sb.in_combat == true end
    if opts.with_event_probe == true then
        env.C_EventUtils = {
            IsEventValid = function(ev) return sb.reject_events[ev] ~= true end,
        }
    end
    sb.env = env
    sb.ui_parent = env.UIParent

    local st = {}
    st.family = sb.family
    st.api = {
        is_secret = function(v) return sb.secret_marks[v] == true end,
        get_time = function() return sb.clock end,
        UnitCastingSpell = function(_unit)
            sb.reads.cast = sb.reads.cast + 1
            local c = sb.cast
            if c == nil then return nil end
            return c.name, c.spell_id, c.start, c.finish
        end,
        UnitCastingDuration = function(_unit)
            sb.reads.duration = sb.reads.duration + 1
            local c = sb.secret_cast
            if c == nil then return nil end
            return c.dur, c.is_channel, c.raw_name, c.raw_spell_id
        end,
        GetSpellInfo = function(spell_id)
            sb.reads.spellinfo = sb.reads.spellinfo + 1
            local info = sb.spell_info[spell_id]
            if info == nil then return nil end
            return info.name, nil, info.icon
        end,
    }
    if opts.no_duration_reader == true then
        st.api.UnitCastingDuration = nil
    end
    st.utils = {
        apply_font = function(fs, _path, size) fs.font_size = size end,
    }
    st.designmode = {
        register_element = function(desc)
            sb.dm_registered = desc
            return desc
        end,
    }
    sb.st = st

    local guard_chunk = loadfile(ROOT .. "guard.lua")
    if guard_chunk ~= nil then
        setfenv(guard_chunk, env)
        pcall(guard_chunk, "SwedgeTimer", st)
    end

    local chunk = assert(loadfile(ROOT .. "cast_bar.lua"))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", st)
    sb.load_ok = ok
    sb.load_error = err
    sb.CB = st.cast_bar

    local ST = {
        active_class = opts.class or "SHAMAN",
        player_class = opts.class or "SHAMAN",
        class_db = opts.class_db or {},
        profile_db = opts.profile_db or { enabled = true },
    }
    function ST:get_class_table() return self.class_db end
    function ST:get_profile_table() return self.profile_db end
    function ST:Print(m) sb.printed[#sb.printed + 1] = m end
    sb.ST = ST
    sb.baseline_created = #sb.created
    return sb
end

-- A secret sentinel: any arithmetic or ordering comparison RAISES, the way a
-- real secret value does on the client. Identity (==) against a number does
-- not invoke metamethods in Lua 5.1, which is exactly why the module must
-- consult is_secret BEFORE touching the value at all.
local function secret_sentinel(sb)
    local v = setmetatable({}, {
        __add = function() error("arithmetic on a secret sentinel") end,
        __sub = function() error("arithmetic on a secret sentinel") end,
        __mul = function() error("arithmetic on a secret sentinel") end,
        __div = function() error("arithmetic on a secret sentinel") end,
        __lt = function() error("comparison on a secret sentinel") end,
        __le = function() error("comparison on a secret sentinel") end,
        __unm = function() error("unary on a secret sentinel") end,
    })
    sb.secret_marks[v] = true
    return v
end

local LB = { name = "Lightning Bolt", spell_id = 403, start = 99, finish = 101.5 }

--=========================================================================================
-- 1. Pure helpers + the supported-class matrix
--=========================================================================================
do
    local sb = build({ class = "SHAMAN" })
    check(sb.load_ok, "helpers: cast_bar.lua loads (" .. tostring(sb.load_error) .. ")")
    local CB = sb.CB
    check(CB ~= nil and type(CB) == "table", "helpers: st.cast_bar published")
    eq(CB.SUPPORTED.HUNTER, nil, "matrix: HUNTER not supported (own bar)")
    eq(CB.SUPPORTED.WARRIOR, nil, "matrix: WARRIOR not supported (Slam bar)")
    eq(CB.SUPPORTED.ROGUE, nil, "matrix: ROGUE not supported (no casts)")
    eq(CB.SUPPORTED.SHAMAN, true, "matrix: SHAMAN supported")
    eq(CB.SUPPORTED.DRUID, true, "matrix: DRUID supported")
    eq(CB.SUPPORTED.PALADIN, true, "matrix: PALADIN supported (opt-in)")
    eq(CB.DEFAULT_HEIGHT, 15, "helpers: default height is the shipped 15")
    eq(CB.height_for(nil), 15, "helpers: nil class row reads default height")
    eq(CB.height_for({ cast_bar_height = 20 }), 20, "helpers: configured height")
    eq(CB.height_for({ cast_bar_height = 99 }), 40, "helpers: height clamps to 40")
    eq(CB.height_for({ cast_bar_height = 1 }), 6, "helpers: height clamps to 6")
    eq(CB.height_for({ cast_bar_height = "x" }), 15, "helpers: garbage height reads default")
    check(CB.enabled_for(nil, nil) == false, "enable: missing class table is off")
    check(CB.enabled_for({}, { enabled = true }) == true, "enable: nil reads ON (consumer ~= false)")
    check(CB.enabled_for({ cast_bar_enabled = true }, { enabled = true }) == true, "enable: explicit true shows")
    check(CB.enabled_for({ cast_bar_enabled = false }, { enabled = true }) == false, "enable: explicit false hides")
    check(CB.enabled_for({ cast_bar_enabled = true }, { enabled = false }) == false, "enable: profile master switch")
    check(CB.enabled_for({ cast_bar_enabled = true, class_enabled = false }, {}) == false, "enable: class master switch")
    eq(CB.color_for(nil)[1], 1, "helpers: nil colour reads shipped white")
    eq(CB.color_for({ cast_bar_color = { 0.2, 0.4, 0.6, 0.9 } })[3], 0.6, "helpers: 0-1 colour channels")
    eq(CB.color_for({ cast_bar_color = { r = 0.1, g = 0.2, b = 0.3, a = 0.4 } })[4], 0.4, "helpers: named colour channels")
    eq(CB.color_for({ cast_bar_color = { 0.2 } })[1], 1, "helpers: partial colour falls back whole")
    near(CB.progress_fraction(1, 2.5), 0.4, 1e-9, "helpers: progress fraction")
    eq(CB.progress_fraction(9, 2.5), 1, "helpers: progress clamps to 1")
    eq(CB.progress_fraction(-1, 2.5), 0, "helpers: progress clamps to 0")
    eq(CB.progress_fraction(1, 0), nil, "helpers: zero duration is unknown")
    eq(CB.progress_fraction("x", 2.5), nil, "helpers: non-number elapsed is unknown")
end

--=========================================================================================
-- 2. Unsupported classes: init creates NOTHING and reads NOTHING, even toggled on
--=========================================================================================
for _, cls in ipairs({ "HUNTER", "WARRIOR", "ROGUE", "MAGE" }) do
    local sb = build({ class = cls, class_db = { cast_bar_enabled = true }, cast = LB })
    eq(sb.CB.init(sb.ST), false, "inert " .. cls .. ": init refuses")
    eq(#sb.created, sb.baseline_created, "inert " .. cls .. ": no frame created at init")
    sb.CB.update(sb.ST)
    eq(sb.reads.cast, 0, "inert " .. cls .. ": zero cast reads even when toggled on")
    eq(sb.reads.duration, 0, "inert " .. cls .. ": zero duration reads")
    eq(sb.CB.frame, nil, "inert " .. cls .. ": no bar frame exists")
end

-- A supported session whose class token flips unsupported hides + stops reading.
do
    local sb = build({ class = "SHAMAN", cast = LB })
    eq(sb.CB.init(sb.ST), true, "flip: shaman init")
    sb.CB.update(sb.ST)
    eq(sb.CB.frame.shown, true, "flip: bar paints as shaman")
    sb.ST.active_class = "HUNTER"
    sb.ST.player_class = "HUNTER"
    sb.reads.cast = 0
    sb.CB.update(sb.ST)
    eq(sb.CB.frame.shown, false, "flip: hunter token hides the bar")
    eq(sb.reads.cast, 0, "flip: hunter token performs zero cast reads")
    eq(sb.CB.last_state.why, "unsupported", "flip: receipt names unsupported")
end

--=========================================================================================
-- 3. Init anatomy: UIParent frame + never-hidden driver, DM registration, hidden idle
--=========================================================================================
do
    local sb = build({ class = "SHAMAN" })
    eq(sb.CB.init(sb.ST), true, "init: shaman init returns true")
    local bar = sb.by_name["SwedgeTimerCastBar"]
    local driver = sb.by_name["SwedgeTimerCastBarDriver"]
    local fill = sb.by_name["SwedgeTimerCastBarFill"]
    check(bar ~= nil and driver ~= nil and fill ~= nil, "init: bar, fill and driver exist by name")
    eq(bar.parent, sb.ui_parent, "init: bar is parented to UIParent (never a swing bar frame)")
    eq(driver.parent, sb.ui_parent, "init: driver is parented to UIParent")
    eq(bar.shown, false, "init: bar starts hidden with no cast")
    check(bar.strata == "MEDIUM", "init: MEDIUM strata set at init")
    eq(bar.width, 275, "init: shipped width 275")
    eq(bar.height, 15, "init: shipped height 15")
    local p, rel, relp, x, y = bar:GetPoint(1)
    eq(p, "CENTER", "init: anchored CENTER on UIParent")
    eq(rel, sb.ui_parent, "init: point relative is UIParent")
    eq(relp, "CENTER", "init: relative point CENTER")
    eq(x, 0, "init: default x offset 0")
    eq(y, 100, "init: default y offset +100 (below the alert group)")
    check(sb.dm_registered ~= nil, "init: design-mode element registered")
    if sb.dm_registered then
        eq(sb.dm_registered.key, "cast_bar", "init: DM key")
        eq(sb.dm_registered.enable_path, "cast_bar_enabled", "init: DM enable_path")
        eq(sb.dm_registered.get_frame(), bar, "init: DM get_frame returns the bar")
    end
    for _, ev in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
        eq(driver.events[ev], true, "init: driver registers " .. ev)
    end
    eq(driver.events["UNIT_SPELLCAST_CHANNEL_START"], true, "init: CHANNEL_START registered (no probe)")
    eq(driver.events["UNIT_SPELLCAST_CHANNEL_STOP"], true, "init: CHANNEL_STOP registered (no probe)")
    eq(sb.CB.init(sb.ST), true, "init: idempotent second call")
    -- Steady ticks (no cast) create no frames beyond the build.
    local before = #sb.created
    sb.CB.update(sb.ST)
    sb.CB.update(sb.ST)
    eq(#sb.created, before, "init: steady hidden ticks allocate no frames")
end

--=========================================================================================
-- 4. Numeric cast: icon + name/tenths + StatusBar progress; channel path; stop
--=========================================================================================
do
    local sb = build({ class = "SHAMAN", cast = LB })
    sb.CB.init(sb.ST)
    local bar = sb.by_name["SwedgeTimerCastBar"]
    local fill = bar.fill
    eq(bar.shown, true, "numeric: cast shows the bar")
    eq(fill.bar_min, 0, "numeric: fill min 0")
    near(fill.bar_max, 2.5, 1e-9, "numeric: fill max is the cast duration")
    near(fill.bar_value, 1.0, 1e-9, "numeric: elapsed 1.0s of 2.5s")
    eq(fill.bar_interp, nil, "numeric: fill uses Immediate interpolation (nil default in Enum-less sandbox)")
    near(fill.width, 275 - 15 - 2, 1e-9, "numeric: fill width leaves the icon slot + gap")
    eq(bar.text.text, "Lightning Bolt 1.5", "numeric: label is name + remaining tenth")
    eq(bar.icon.texture, "ICON_LB", "numeric: spell icon resolved and painted")
    eq(bar.icon.shown, true, "numeric: icon shown")
    eq(sb.CB.last_state.mode, "numeric", "numeric: receipt mode")
    eq(sb.CB.last_state.spell_id, 403, "numeric: receipt spell id")
    -- P2 drv stamp: guarded_update stamps last_tick_at on the api clock.
    sb.clock = 101.25
    sb.CB.guarded_update(sb.ST)
    eq(sb.CB.last_tick_at, 101.25, "P2 drv stamp: guarded_update stamps CB.last_tick_at")

    -- Advance the clock: progress + tenth update, same cast identity.
    sb.clock = 100.5
    sb.CB.update(sb.ST)
    near(fill.bar_value, 1.5, 1e-9, "numeric: elapsed advances with the clock")
    eq(bar.text.text, "Lightning Bolt 1.0", "numeric: remaining tenth follows")

    -- Stop: the reader goes nil and the bar hides.
    sb.cast = nil
    sb.CB.update(sb.ST)
    eq(bar.shown, false, "numeric: stop hides the bar")
    eq(sb.CB.last_state.why, "no-cast", "numeric: receipt names no-cast")

    -- Interrupt event for another unit: no read, no repaint decision.
    sb.cast = LB
    sb.CB.update(sb.ST)
    eq(bar.shown, true, "event: cast re-shows after re-read")
    sb.reads.cast = 0
    local handler = sb.by_name["SwedgeTimerCastBarDriver"].scripts.OnEvent
    handler(nil, "UNIT_SPELLCAST_INTERRUPTED", "target")
    eq(sb.reads.cast, 0, "event: another unit's interrupt performs no read")
    sb.cast = nil
    handler(nil, "UNIT_SPELLCAST_INTERRUPTED", "player")
    eq(sb.reads.cast, 1, "event: player interrupt re-reads once")
    eq(bar.shown, false, "event: player interrupt hides the bar")

    -- Channel (Hurricane): the compat fold delivers bounds; same numeric face.
    sb.cast = { name = "Hurricane", spell_id = 16914, start = 98, finish = 108 }
    sb.clock = 100
    sb.CB.update(sb.ST)
    eq(bar.shown, true, "channel: Hurricane shows on the numeric face")
    eq(bar.text.text, "Hurricane 8.0", "channel: label is name + remaining")
    eq(bar.icon.texture, "ICON_HU", "channel: icon follows the spell")
end

--=========================================================================================
-- 5. Auto Shot never paints (id AND name-only payloads), numeric and secret
--=========================================================================================
do
    local sb = build({ class = "DRUID", cast = { name = "Auto Shot", spell_id = 75, start = 99, finish = 101 } })
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "autoshot: id 75 never paints")
    sb.cast = { name = "Auto Shot", spell_id = nil, start = 99, finish = 101 }
    sb.CB.update(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "autoshot: name-only payload never paints")
end
do
    local dur = {}
    local sb = build({ class = "SHAMAN", family = "FOREVER",
        secret_cast = { dur = dur, is_channel = false, raw_name = "Auto Shot", raw_spell_id = 75 } })
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "autoshot: secret id 75 never paints")
    eq(sb.timer_calls, 0, "autoshot: sink never fed an Auto Shot duration")
end

--=========================================================================================
-- 6. Secret face: duration object handed untouched; name-only text; sink throws => hidden
--=========================================================================================
do
    local sb = build({ class = "DRUID", family = "FOREVER" })
    local dur = secret_sentinel(sb) -- arithmetic/comparison on it RAISES
    sb.secret_cast = { dur = dur, is_channel = false, raw_name = "Wrath", raw_spell_id = 5178 }
    sb.CB.init(sb.ST)
    local bar = sb.by_name["SwedgeTimerCastBar"]
    eq(bar.shown, true, "secret: restricted cast still shows the bar")
    check(bar.secret_bar ~= nil, "secret: lazy StatusBar created on demand")
    eq(bar.secret_bar.shown, true, "secret: secret StatusBar shown")
    eq(bar.fill.shown, false, "secret: numeric fill hidden on the secret face")
    check(sb.timer_arg == dur, "secret: duration object reaches the sink by identity (untouched)")
    eq(sb.timer_calls, 1, "secret: sink fed once per tick")
    eq(bar.secret_bar.text.text, "Wrath", "secret: raw name text only, no tenths arithmetic")
    eq(bar.secret_bar.bar_color and bar.secret_bar.bar_color[1], 1, "secret: shipped white applied to the sink face")
    -- v2.3.0: the secret face mirrors the numeric fill rectangle (left of it
    -- is the spell icon slot), never SetAllPoints(frame) which covered the icon.
    local sp1, sp2 = bar.secret_bar.points[1], bar.secret_bar.points[2]
    check(sp1 ~= nil and sp1.point == "TOPLEFT" and sp1.relative == bar.fill,
        "secret v230: secret bar TOPLEFT mirrors the fill (icon slot stays clear)")
    check(sp2 ~= nil and sp2.point == "BOTTOMRIGHT" and sp2.relative == bar.fill,
        "secret v230: secret bar BOTTOMRIGHT mirrors the fill")
    eq(sb.CB.last_state.mode, "secret", "secret: receipt mode")

    -- Review fix: a height change must re-anchor the fill's LEFT inset to the
    -- new height+2; SetSize alone left the stale inset, so the secret bar
    -- (mirrored to the fill) covered the icon at taller heights.
    sb.ST.class_db.cast_bar_height = 30
    sb.CB.update(sb.ST)
    local fp = bar.fill.points[#bar.fill.points]
    check(fp ~= nil and fp.point == "LEFT" and fp.relative == bar and fp.x == 32,
        "secret v230 fix: fill re-anchors to LEFT height+2 (32) at height 30")
    eq(bar.fill.width, 275 - 30 - 2, "secret v230 fix: fill width follows height 30")
    eq(bar.secret_bar.points[1].relative, bar.fill,
        "secret v230 fix: secret bar still mirrors the re-anchored fill")

    -- Sink throws (study P2 taint): hidden, no throw escapes, tick survives.
    sb.timer_throws = true
    local ok_throwcall = pcall(sb.CB.update, sb.ST)
    check(ok_throwcall, "secret: a throwing sink never escapes update")
    eq(bar.shown, false, "secret: throwing sink fails closed (hidden)")
    eq(sb.CB.last_state.why, "secret-sink-threw", "secret: receipt names the sink failure")
    sb.timer_throws = false
    sb.CB.update(sb.ST)
    eq(bar.shown, true, "secret: tick survives a sink throw and paints again")

    -- A secret raw name (sentinel table) is never SetText or compared.
    local secret_name = secret_sentinel(sb)
    sb.secret_cast = { dur = dur, is_channel = true, raw_name = secret_name, raw_spell_id = secret_sentinel(sb) }
    local ok_name = pcall(sb.CB.update, sb.ST)
    check(ok_name, "secret: secret raw name/spell id never throw")
    eq(bar.shown, true, "secret: bar still shows with an unreadable name")
    check(bar.secret_bar.text.text ~= secret_name, "secret: sentinel name never reaches SetText")

    -- S3 (audit228 polish): a secret STRING name is never fed to the sink and
    -- the previous cast's name must not stay painted (text hides); a SetText
    -- rejection hides too instead of leaving the stale name up.
    sb.secret_marks["Wrath"] = true
    sb.secret_cast = { dur = dur, is_channel = false, raw_name = "Wrath", raw_spell_id = 5178 }
    local ok_secstr = pcall(sb.CB.update, sb.ST)
    check(ok_secstr, "S3 secret-string: update does not throw")
    eq(bar.shown, true, "S3 secret-string: bar still shows")
    eq(bar.secret_bar.text.shown, false, "S3 secret-string: stale name hidden, never repainted")
    sb.secret_marks["Wrath"] = nil
    sb.secret_cast = { dur = dur, is_channel = false, raw_name = "Starfire", raw_spell_id = 2913 }
    sb.CB.update(sb.ST)
    eq(bar.secret_bar.text.text, "Starfire", "S3 recovery: a readable name paints again")
    eq(bar.secret_bar.text.shown, true, "S3 recovery: text shown again")
    sb.text_throws = true
    sb.secret_cast = { dur = dur, is_channel = false, raw_name = "Moonfire", raw_spell_id = 8921 }
    local ok_rej = pcall(sb.CB.update, sb.ST)
    check(ok_rej, "S3 rejection: a throwing SetText never escapes update")
    eq(bar.secret_bar.text.shown, false, "S3 rejection: text hides instead of keeping the stale name")
    eq(bar.shown, true, "S3 rejection: bar still shows (sink face intact)")
    sb.text_throws = false
end

-- Secret-marked numeric fields: discarded before any comparison/arithmetic.
do
    local sb = build({ class = "SHAMAN" })
    local secret_id = 888001
    sb.secret_marks[secret_id] = true
    sb.cast = { name = "Lightning Bolt", spell_id = secret_id, start = 99, finish = 101.5 }
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "secret-fields: secret spell id hides (no compare)")
    sb.cast = { name = "Lightning Bolt", spell_id = 403, start = 888002, finish = 101.5 }
    sb.secret_marks[888002] = true
    local ok_bounds = pcall(sb.CB.update, sb.ST)
    check(ok_bounds, "secret-fields: secret bounds never throw")
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "secret-fields: secret start hides (no arithmetic)")
end

--=========================================================================================
-- 7. Classic families: numeric primary; secret path gated off; missing reader inert
--=========================================================================================
do
    local sb = build({ class = "SHAMAN", family = "ERA",
        secret_cast = { dur = {}, is_channel = false, raw_name = "Lightning Bolt", raw_spell_id = 403 } })
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "classic: duration-object path gated off (ERA)")
    eq(sb.reads.duration, 0, "classic: duration reader never called off FOREVER")
    sb.cast = LB
    sb.CB.update(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, true, "classic: numeric face paints plain values")
end
do
    local sb = build({ class = "DRUID", family = "FOREVER", no_duration_reader = true })
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "classic-shape: no duration reader hides cleanly")
    sb.cast = { name = "Wrath", spell_id = 5178, start = 99, finish = 101 }
    sb.CB.update(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, true, "classic-shape: numeric still paints without the reader")
end

--=========================================================================================
-- 8. Toggle matrix at runtime + shipped presets (the paladin-off pin)
--=========================================================================================
do
    local sb = build({ class = "PALADIN", cast = { name = "Hammer of Wrath", spell_id = 24275, start = 99, finish = 100 } })
    sb.ST.class_db = { cast_bar_enabled = false }
    sb.CB.init(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "paladin-off: shipped-off preset hides")
    eq(sb.reads.cast, 0, "paladin-off: zero cast reads while off")
    sb.ST.class_db.cast_bar_enabled = true
    sb.CB.update(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, true, "paladin-off: toggling on paints Hammer of Wrath")
    check(sb.reads.cast > 0, "paladin-off: toggling on resumes reads")
    sb.ST.class_db.cast_bar_enabled = false
    sb.CB.update(sb.ST)
    eq(sb.by_name["SwedgeTimerCastBar"].shown, false, "paladin-off: toggling back off hides mid-cast")
end
do
    local sb = build({ class = "SHAMAN", cast = LB, class_db = { cast_bar_enabled = false } })
    sb.CB.init(sb.ST)
    local before = sb.reads.cast
    sb.CB.update(sb.ST)
    eq(sb.reads.cast, before, "toggle: explicit false performs zero cast reads")
    sb.ST.class_db.cast_bar_enabled = nil
    sb.CB.update(sb.ST)
    check(sb.reads.cast > before, "toggle: nil reads on (consumer rule) and resumes reads")
end

-- Shipped presets derived from the REAL config_presets.lua (power_bar pattern).
do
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
    check(ok_presets, "presets: config_presets.lua loads (" .. tostring(err_presets) .. ")")
    local function cdef(token, key) return scratch_addon[token].defaults[key] end
    eq(cdef("SHAMAN", "cast_bar_enabled"), true, "presets: shaman ships cast bar ON")
    eq(cdef("DRUID", "cast_bar_enabled"), true, "presets: druid ships cast bar ON")
    eq(cdef("PALADIN", "cast_bar_enabled"), false, "presets: paladin ships cast bar OFF (explicit)")
    eq(rawget(scratch_addon.WARRIOR.defaults, "cast_bar_enabled"), nil, "presets: warrior grows no row")
    eq(rawget(scratch_addon.ROGUE.defaults, "cast_bar_enabled"), nil, "presets: rogue grows no row")
    eq(rawget(scratch_addon.HUNTER.defaults, "cast_bar_enabled"), nil, "presets: hunter grows no (generic) row")
    eq(cdef("SHAMAN", "cast_bar_height"), 15, "presets: shaman height 15")
    eq(cdef("DRUID", "cast_bar_height"), 15, "presets: druid height 15")
    eq(cdef("PALADIN", "cast_bar_height"), 15, "presets: paladin height 15")
    eq(cdef("SHAMAN", "cast_bar_x"), 0, "presets: shaman x 0")
    eq(cdef("PALADIN", "cast_bar_y"), 100, "presets: paladin y 100")
    eq(scratch_addon.class_defaults.cast_bar_enabled, nil, "presets: shared class_defaults carry no enabled row")
end

--=========================================================================================
-- 9. Height option, DM save/reset, driver throttle, channel probe gating
--=========================================================================================
do
    local sb = build({ class = "DRUID", cast = LB, class_db = { cast_bar_height = 20 } })
    sb.CB.init(sb.ST)
    local bar = sb.by_name["SwedgeTimerCastBar"]
    eq(bar.height, 20, "height: option applies at init")
    eq(bar.fill.height, 20, "height: fill follows")
    eq(bar.icon.width, 20, "height: icon slot follows")
end
do
    local sb = build({ class = "SHAMAN" })
    sb.CB.init(sb.ST)
    local bar = sb.by_name["SwedgeTimerCastBar"]
    sb.dm_registered.save(10, 120)
    eq(sb.ST.class_db.cast_bar_x, 10, "dm: save writes cast_bar_x")
    eq(sb.ST.class_db.cast_bar_y, 120, "dm: save writes cast_bar_y")
    local _, _, _, x, y = bar:GetPoint(1)
    eq(x, 10, "dm: save re-places x")
    eq(y, 120, "dm: save re-places y")
    sb.dm_registered.reset()
    eq(sb.ST.class_db.cast_bar_x, 0, "dm: reset restores x")
    eq(sb.ST.class_db.cast_bar_y, 100, "dm: reset restores y")
end
do
    local sb = build({ class = "SHAMAN", cast = LB })
    sb.CB.init(sb.ST)
    local driver = sb.by_name["SwedgeTimerCastBarDriver"]
    local onupdate = driver.scripts.OnUpdate
    check(type(onupdate) == "function", "driver: OnUpdate installed")
    sb.reads.cast = 0
    onupdate(driver, 0.01)
    eq(sb.reads.cast, 0, "driver: sub-interval elapsed performs no read")
    onupdate(driver, 0.05)
    eq(sb.reads.cast, 1, "driver: reaching 0.05s polls once")
end
do
    local sb = build({ class = "SHAMAN", with_event_probe = true,
        reject_events = { UNIT_SPELLCAST_CHANNEL_START = true } })
    eq(sb.CB.init(sb.ST), true, "probe: init survives a rejecting probe")
    local driver = sb.by_name["SwedgeTimerCastBarDriver"]
    eq(driver.events["UNIT_SPELLCAST_CHANNEL_START"], nil, "probe: rejected CHANNEL_START not registered")
    eq(driver.events["UNIT_SPELLCAST_CHANNEL_STOP"], true, "probe: accepted CHANNEL_STOP registered")
    eq(driver.events["UNIT_SPELLCAST_START"], true, "probe: core START registered")
end

--=========================================================================================
-- 10. Source pins: wiring + class isolation (module reads the active class only)
--=========================================================================================
local function read_file(path)
    local f = io.open(ROOT .. path, "r")
    if not f then return "" end
    local text = f:read("*a")
    f:close()
    return text
end
do
    local src = read_file("cast_bar.lua")
    check(src:find('CreateFrame("Frame", addon_name .. "CastBar", UIParent)', 1, true) ~= nil,
        "source: bar parented to UIParent at construction")
    check(src:find("%.anchor_frame") == nil,
        "source: no anchor_frame mount (UIParent movable frame by design)")
    check(src:find("ST%.HUNTER", 1, true) == nil and src:find("ST%.SHAMAN", 1, true) == nil
        and src:find("ST%.DRUID", 1, true) == nil and src:find("ST%.PALADIN", 1, true) == nil,
        "source: no literal class-module reach (active-class token only)")
    check(src:find("st%.hunter_ui") == nil and src:find("require%(") == nil,
        "source: hunter_ui never imported (copy-extract patterns only)")
    local main_src = read_file("main.lua")
    check(main_src:find("st.cast_bar.init(self)", 1, true) ~= nil,
        "source: main.lua post_init initialises st.cast_bar beside the alert group")
    for _, cls in ipairs({ "shaman", "druid", "paladin" }) do
        local class_src = read_file("classes/" .. cls .. ".lua")
        check(class_src:find("st.cast_bar.init(self)", 1, true) ~= nil,
            "source: classes/" .. cls .. ".lua post_init carries the cast-bar seam")
    end
    for _, cls in ipairs({ "warrior", "rogue", "hunter" }) do
        local class_src = read_file("classes/" .. cls .. ".lua")
        check(class_src:find("st.cast_bar", 1, true) == nil,
            "source: classes/" .. cls .. ".lua has no cast-bar wiring")
    end
    local dash_src = read_file("dashboard.lua")
    local _, row_count = dash_src:gsub('key = "cast_bar_enabled"', "")
    eq(row_count, 3, "source: dashboard carries exactly the shaman/druid/paladin Cast Bar toggles")
    local toc_src = read_file("SwedgeTimer.toc")
    check(toc_src:find("cast_bar.lua", 1, true) ~= nil, "source: TOC lists cast_bar.lua")
end

-- N1 (audit228 polish): CB.class is published at init/update so diag's
-- never-ticked castbar line names the class instead of class=?.
do
    local sb = build({ class = "SHAMAN" })
    eq(sb.CB.class, nil, "N1: no class published before init")
    sb.CB.init(sb.ST)
    eq(sb.CB.class, "SHAMAN", "N1: init publishes CB.class for the diag never-ticked face")
end

print(string.format("cast_bar_state: %d checks, %d failures", checks, failures))
os.exit(failures > 0 and 1 or 0)
