-- tests/appearance_defaults_state.lua: offline pins for the appearance/defaults side of
-- the 2026-10-25 operator orders - (1) the bar BACKDROP ships opaque and a one-time
-- migration raises only an untouched old default, (2) the ranged distance bar defaults ON
-- for hunters and stays opt-in for every other class.
--
-- Loads the REAL config_presets.lua and config.lua in a sandbox, and (section 8) the
-- SHIPPED Libs/AceDB-3.0/AceDB-3.0.lua, so the migration is driven both over plain shaped
-- fixtures and over a real AceDB profile object - the root carries the '**' defaults
-- metatable that CREATES a defaults table on a missing-key read (:88-107), which is the
-- F2 defect this suite now pins against. AceDB's copy defaults one fresh table per defaults
-- table with the leaves copied in, never aliasing the defaults table (:88-131).
--
-- What is pinned here:
--   1. shipped defaults: opaque black backdrop; the coloured fill, the border, the GCD
--      underlay and every theme preset keep their own colours;
--   2. a fresh profile (AceDB-shaped) is already opaque and the migration changes nothing
--      in it, nor does anything mutate ST.bar_defaults;
--   3. the migration raises ONLY exactly {0,0,0,0.85} - custom colours, near-miss alphas,
--      non-black RGB and an active "Classic Retro" preset are preserved;
--   4. idempotence: second run = 0 changes, and a seeded old default is not re-raised
--      after the flag exists (once per profile);
--   5. nil-safety: nil / non-table profile, corrupt class rows, non-table hands and
--      colours are skipped, never thrown on;
--   6. hunter default semantics: the shared default stays false for other classes, the
--      hunter default is true, and ST.weave_range_default_enabled (the options getter's
--      single source of truth) answers ON for a nil hunter value and OFF for nil on every
--      other class;
--   7. the real AceDB profile: the flag is read with rawget (a plain read creates and
--      persists a table), the marker is the plain boolean this migration writes - a table
--      left by the pre-fix read is NOT accepted as done - the raise applies across a
--      reload, and the run leaves no other key behind.
--
-- The option WIDGET's runtime behaviour (nil -> ON for HUNTER, explicit false -> off, and
-- the set_opts migration call) is pinned against the real generated options tree in
-- tests/options_load_state.lua - this suite never builds the options tree.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/appearance_defaults_state.lua  (any cwd works).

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

local CLASS_TOKENS = {
    "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
    "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
}
local HANDS = { "mainhand", "offhand", "ranged" }

-- The old default this migration is allowed to raise, written out independently of the
-- module so a drift in ST.APPEARANCE_OLD_BACKGROUND_COLOR is caught (the suite compares
-- the two below).
local OLD_DEFAULT = { 0.0, 0.0, 0.0, 0.85 }
local NEW_DEFAULT = { 0.0, 0.0, 0.0, 1.0 }

--=========================================================================================
-- Sandbox: the real config modules
--=========================================================================================
-- The addon object's class tables: main.lua seeds ST.<TOKEN> = {} at file scope before
-- any config module loads (every TOC), and config_presets.lua writes .defaults onto them.
local ST = {}
for _, token in ipairs(CLASS_TOKENS) do ST[token] = {} end
local st = { debug = false, utils = { print_msg = function() end } }

-- A LibStub that answers BOTH shapes the real tree uses: `LibStub("AceAddon-3.0")` (the
-- config modules' GetAddon) and `LibStub:NewLibrary/GetLibrary` (the vendored AceDB-3.0
-- loaded below, so the '**'-shaped fixture is the SHIPPED database, not a hand-built
-- lookalike). Section 8 needs the real AceDB; every other section only uses the config
-- modules and is unaffected by it.
local libs = {}
local LibStub = {}
function LibStub:NewLibrary(major, minor)
    if libs[major] then return nil end -- the real LibStub refuses a duplicate major
    libs[major] = { major = major, minor = minor }
    return libs[major]
end
function LibStub:GetLibrary(major)
    return libs[major]
end
setmetatable(LibStub, { __call = function(_, major)
    if major == "AceAddon-3.0" then return { GetAddon = function() return ST end } end
    return libs[major]
end })

-- The four client globals AceDB-3.0 touches at load (it builds its character/realm keys at
-- file scope) plus the frame it registers PLAYER_LOGOUT on. Only the library's own needs.
local function CreateFrame()
    local frame = { events = {}, scripts = {} }
    function frame:RegisterEvent(event) self.events[#self.events + 1] = event end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    return frame
end

local env = setmetatable({}, { __index = _G })
env._G = env -- the sandbox owns its globals (the tests/bars_state.lua convention)
env.LibStub = LibStub
env.CreateFrame = CreateFrame
env.GetRealmName = function() return "TestRealm" end
env.UnitName = function() return "Tester" end
env.UnitClass = function() return "Warrior", "WARRIOR" end
env.UnitRace = function() return "Human", "Human" end
env.UnitFactionGroup = function() return "Alliance" end
env.GetLocale = function() return "enUS" end
env.GetCurrentRegion = function() return 1 end
env.GetCurrentRegionName = function() return "US" end

-- Load order: the vendored database first (config.lua's defaults feed it in section 8),
-- then the two real config modules exactly as the TOC loads them.
for _, path in ipairs({ "Libs/AceDB-3.0/AceDB-3.0.lua", "config_presets.lua", "config.lua" }) do
    local chunk = assert(loadfile(ROOT .. path))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", st)
    if not ok then
        print("FAIL  " .. path .. " does not load: " .. tostring(err))
        print(string.format("%d checks, %d failed", checks, failures + 1))
        os.exit(1)
    end
end
check(type(ST.defaults) == "table", "config.lua declares ST.defaults")
check(type(ST.bar_defaults) == "table", "config_presets.lua declares ST.bar_defaults")
check(type(ST.THEME_PRESETS) == "table", "config_presets.lua declares ST.THEME_PRESETS")
check(type(ST.migrate_appearance_defaults) == "function",
    "config.lua defines ST.migrate_appearance_defaults")
check(type(ST.weave_range_default_enabled) == "function",
    "config_presets.lua defines ST.weave_range_default_enabled")

local function colors_equal(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4]
end

--=========================================================================================
-- 1) Shipped defaults: the backdrop is opaque, everything else is untouched
--=========================================================================================
do
    local bg = ST.bar_defaults.background_color
    check(type(bg) == "table" and #bg == 4, "bar_defaults.background_color is a 4-element colour")
    eq(bg[1], 0.0, "backdrop red is black")
    eq(bg[2], 0.0, "backdrop green is black")
    eq(bg[3], 0.0, "backdrop blue is black")
    eq(bg[4], 1.0, "backdrop alpha ships OPAQUE (1.0) - the operator order")
    check(colors_equal(bg, NEW_DEFAULT), "the shipped backdrop is exactly {0,0,0,1.0}")

    -- The BACKDROP only: the coloured fill, its sibling textures and the border keep the
    -- values they shipped with. A change here means the wrong surface was made opaque.
    -- 2026-10-28: one opacity for every bar. The shared fill moved 0.85 -> 0.9 so it
    -- equals every per-hand fill (the hunter's three hands and the class rows all ship
    -- 0.9); the backdrop order above is still the thing this test guards.
    check(colors_equal(ST.bar_defaults.bar_color_default, { 93, 58, 207, 0.9 }),
        "the coloured progress FILL keeps colour and the harmonised 0.9 alpha")
    check(colors_equal(ST.bar_defaults.bar_color_gcd, { 140, 140, 140, 0.85 }),
        "the GCD underlay colour is untouched")
    check(colors_equal(ST.bar_defaults.border_color, { 40, 40, 40, 0.95 }),
        "the border colour is untouched")
    eq(ST.bar_defaults.background_texture_key, "Solid", "the backdrop texture is untouched")

    -- Theme presets keep their own backdrop alphas (the migration must never rewrite a
    -- preset - config_presets.lua declares 0.90 / 0.65 / 0.95 / 0.85).
    local want_alpha = { midnight = 0.90, glass = 0.65, elvui = 0.95, classic = 0.85 }
    local n_presets = 0
    for key, alpha in pairs(want_alpha) do
        local preset = ST.THEME_PRESETS[key]
        check(type(preset) == "table", "theme preset '" .. key .. "' exists")
        local color = type(preset) == "table" and preset.background_color or nil
        check(type(color) == "table" and color[4] == alpha,
            "theme preset '" .. key .. "' keeps its own backdrop alpha (" .. alpha .. ")")
        if type(color) == "table" and color[4] == 0.85 then
            check(colors_equal(color, OLD_DEFAULT),
                "the only preset colliding with the old default is 'classic' {0,0,0,0.85}")
        end
        n_presets = n_presets + 1
    end
    eq(n_presets, 4, "all four theme presets are pinned")

    -- The migration's own constants: the flag name is the versioned key the brief names,
    -- and the old default is the shipped pre-change value.
    eq(ST.APPEARANCE_DEFAULTS_MIGRATION_FLAG, "appearance_defaults_213",
        "the migration flag is the versioned profile key")
    check(colors_equal(ST.APPEARANCE_OLD_BACKGROUND_COLOR, OLD_DEFAULT),
        "ST.APPEARANCE_OLD_BACKGROUND_COLOR is exactly the old {0,0,0,0.85} default")

    -- No class block overrides the backdrop EXCEPT the hunter (2026-12-12): the hunter
    -- hands ship their own translucent backdrop {0,0,0,0.75} behind the white Auto Shot
    -- fill (section 5d pins the values; ST.migrate_hunter_autoshot_defaults moves saved
    -- profiles there). Every other class block must stay clean or it would silently
    -- defeat the opaque default and the appearance migration's exact-match rule.
    local f = assert(io.open(ROOT .. "config_presets.lua", "r"))
    local presets_src = f:read("*a")
    f:close()
    presets_src = presets_src:gsub("\r\n", "\n")
    local n_blocks = 0
    for _, token in ipairs(CLASS_TOKENS) do
        local block = presets_src:match("ST%." .. token .. "%.defaults%s*=%s*{(.-)\n%}") or ""
        check(block ~= "", token .. ": the defaults block is found")
        n_blocks = n_blocks + 1
        if token == "HUNTER" then
            local n_bg = 0
            for _ in block:gmatch("background_color%s*=%s*{0%.0,%s*0%.0,%s*0%.0,%s*0%.75}") do
                n_bg = n_bg + 1
            end
            eq(n_bg, 3, "HUNTER: all three hand blocks ship the {0,0,0,0.75} backdrop")
        else
            check(block:find("%f[%a_]background_color") == nil,
                token .. ": the defaults block overrides no backdrop colour")
        end
    end
    eq(n_blocks, #CLASS_TOKENS, "every class defaults block is walked")
end

--=========================================================================================
-- 2) Fresh profile: AceDB-shaped, already opaque, migration is a no-op
--=========================================================================================
-- Emulates AceDB's copyDefaults (Libs/AceDB-3.0/AceDB-3.0.lua:88-131): a NEW table per
-- defaults table, leaves copied in, and the shared class_defaults fill whatever the class
-- defaults leave absent (the profile-level '**' pass, :121-123).
local function fill_missing(dest, src)
    for k, v in pairs(src) do
        if k ~= "**" then
            if type(v) == "table" then
                if type(dest[k]) ~= "table" then dest[k] = {} end
                fill_missing(dest[k], v)
            elseif dest[k] == nil then
                dest[k] = v
            end
        end
    end
end

local function fresh_class_row(token)
    local row = {}
    fill_missing(row, ST[token].defaults)   -- class defaults win
    fill_missing(row, ST.class_defaults)    -- shared defaults fill the rest
    for _, hand in ipairs(HANDS) do
        if type(row[hand]) == "table" then
            fill_missing(row[hand], ST.bar_defaults)
        end
    end
    return row
end

local function fresh_profile()
    local profile = {}
    for _, token in ipairs(CLASS_TOKENS) do
        profile[token] = fresh_class_row(token)
    end
    return profile
end

do
    local profile = fresh_profile()
    local hunter = profile.HUNTER
    check(type(hunter) == "table", "the fresh profile carries a HUNTER row")
    for _, hand in ipairs(HANDS) do
        local row = hunter[hand]
        check(type(row) == "table", "fresh HUNTER." .. hand .. " exists")
        check(type(row) == "table" and colors_equal(row.background_color, { 0.0, 0.0, 0.0, 0.75 }),
            "fresh HUNTER." .. hand .. " backdrop ships translucent (0.75, section 5d)")
    end
    check(colors_equal(profile.PALADIN.mainhand.background_color, NEW_DEFAULT),
        "fresh PALADIN.mainhand backdrop is opaque")

    -- AceDB copies into a NEW table: the profile must never alias the defaults table, or
    -- a user colour pick would rewrite the shipped default for the rest of the session.
    check(hunter.mainhand.background_color ~= ST.bar_defaults.background_color,
        "the profile colour is a copy, not an alias of ST.bar_defaults")
    hunter.mainhand.background_color[4] = 0.5
    eq(ST.bar_defaults.background_color[4], 1.0,
        "mutating a profile colour leaves the shipped default alone")
    hunter.mainhand.background_color[4] = 0.75

    local raised = ST.migrate_appearance_defaults(profile)
    eq(raised, 0, "the migration raises nothing on a fresh profile")
    eq(profile.appearance_defaults_213, true, "the migration marks a fresh profile done")
    for _, token in ipairs(CLASS_TOKENS) do
        for _, hand in ipairs(HANDS) do
            local row = profile[token][hand]
            if type(row) == "table" then
                local want = (token == "HUNTER") and { 0.0, 0.0, 0.0, 0.75 } or NEW_DEFAULT
                check(colors_equal(row.background_color, want),
                    "fresh " .. token .. "." .. hand .. " keeps its shipped backdrop after the migration")
            end
        end
    end
end

--=========================================================================================
-- 3) Migration: only the exact old default moves; every other colour is preserved
--=========================================================================================
local function profile_with(rows)
    -- rows: { TOKEN = { hand = { background_color = {...}, theme_preset = ... } } }
    local profile = {}
    for token, hands in pairs(rows) do
        profile[token] = {}
        for hand, spec in pairs(hands) do
            profile[token][hand] = {
                background_color = spec.color,
                theme_preset = spec.preset,
            }
        end
    end
    return profile
end

do
    -- (a) the untouched old default on every hand of two classes: all raised.
    local profile = profile_with({
        HUNTER = {
            mainhand = { color = { 0.0, 0.0, 0.0, 0.85 } },
            offhand = { color = { 0.0, 0.0, 0.0, 0.85 } },
            ranged = { color = { 0.0, 0.0, 0.0, 0.85 } },
        },
        ROGUE = {
            mainhand = { color = { 0.0, 0.0, 0.0, 0.85 } },
            offhand = { color = { 0.0, 0.0, 0.0, 0.85 } },
        },
    })
    local raised = ST.migrate_appearance_defaults(profile)
    eq(raised, 5, "five untouched old defaults are raised")
    for _, token in ipairs({ "HUNTER", "ROGUE" }) do
        for _, hand in ipairs(HANDS) do
            local row = profile[token][hand]
            if type(row) == "table" then
                check(colors_equal(row.background_color, NEW_DEFAULT),
                    token .. "." .. hand .. " old default became opaque black")
            end
        end
    end
    eq(profile.appearance_defaults_213, true, "the run marks the profile")

    -- (b) custom colours are preserved - the user's pick AND every preset colour.
    local customs = {
        { name = "midnight preset", color = { 15, 18, 25, 0.90 } },
        { name = "glass preset", color = { 20, 25, 35, 0.65 } },
        { name = "flat preset", color = { 10, 10, 10, 0.95 } },
        { name = "opaque black", color = { 0, 0, 0, 1.0 } },
        { name = "black at 0.84", color = { 0, 0, 0, 0.84 } },
        { name = "black at 0.86", color = { 0, 0, 0, 0.86 } },
        { name = "red at the old alpha", color = { 1, 0, 0, 0.85 } },
        { name = "green at the old alpha", color = { 0, 1, 0, 0.85 } },
        { name = "blue at the old alpha", color = { 0, 0, 1, 0.85 } },
        { name = "user translucent", color = { 0, 0, 0, 0.30 } },
    }
    local preserved = profile_with({})
    preserved.PALADIN = {}
    for i, custom in ipairs(customs) do
        preserved.PALADIN["hand" .. i] = { background_color = custom.color }
    end
    local raised2 = ST.migrate_appearance_defaults(preserved)
    eq(raised2, 0, "no custom colour is raised")
    for i, custom in ipairs(customs) do
        check(colors_equal(preserved.PALADIN["hand" .. i].background_color, custom.color),
            "custom colour preserved: " .. custom.name)
    end

    -- (c) an ACTIVE theme preset owns its colour: 'Classic Retro' is exactly the old
    -- default, so the preset - not the migration - must win.
    local presets_profile = profile_with({
        PALADIN = {
            mainhand = { color = { 0, 0, 0, 0.85 }, preset = "classic" },
            offhand = { color = { 15, 18, 25, 0.90 }, preset = "midnight" },
            -- A stale/unknown preset name has no colour to own the value: the untouched
            -- old default is still the old default.
            ranged = { color = { 0, 0, 0, 0.85 }, preset = "removed-preset" },
        },
    })
    local raised3 = ST.migrate_appearance_defaults(presets_profile)
    eq(raised3, 1, "only the hand with no real preset owner is raised")
    check(colors_equal(presets_profile.PALADIN.mainhand.background_color, OLD_DEFAULT),
        "an active 'Classic Retro' preset keeps its 0.85 backdrop")
    check(colors_equal(presets_profile.PALADIN.offhand.background_color, { 15, 18, 25, 0.90 }),
        "an active 'Midnight Velvet' preset keeps its 0.90 backdrop")
    check(colors_equal(presets_profile.PALADIN.ranged.background_color, NEW_DEFAULT),
        "an unknown preset name does not block the migration")
end

--=========================================================================================
-- 4) Idempotence: once per profile, and a second run changes nothing
--=========================================================================================
do
    local profile = profile_with({
        HUNTER = { mainhand = { color = { 0, 0, 0, 0.85 } } },
    })
    eq(ST.migrate_appearance_defaults(profile), 1, "first run raises the old default")
    eq(ST.migrate_appearance_defaults(profile), 0, "second run changes nothing")
    check(colors_equal(profile.HUNTER.mainhand.background_color, NEW_DEFAULT),
        "the raised value survives the second run")

    -- The flag is what makes it once-per-profile: a value re-seeded behind the flag (an
    -- old copy restored by a profile tool, say) is NOT raised on a later login.
    profile.HUNTER.mainhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    eq(ST.migrate_appearance_defaults(profile), 0, "the flag blocks a later re-run")
    check(colors_equal(profile.HUNTER.mainhand.background_color, OLD_DEFAULT),
        "a post-flag old value is left alone (the migration ran once)")
end

--=========================================================================================
-- 5) Nil-safety and corrupt saved data
--=========================================================================================
do
    for _, bad in ipairs({ false, 42, "profile", function() end }) do
        local ok, raised = pcall(ST.migrate_appearance_defaults, bad)
        check(ok, "a non-table profile does not throw (" .. type(bad) .. ")")
        eq(raised, 0, "a non-table profile migrates nothing (" .. type(bad) .. ")")
    end
    local ok_nil, raised_nil = pcall(ST.migrate_appearance_defaults, nil)
    check(ok_nil, "a nil profile does not throw")
    eq(raised_nil, 0, "a nil profile migrates nothing")

    -- Corrupt rows: a class row that is not a table, a hand that is not a table, and a
    -- colour that is not a table are all skipped - the sibling hands still migrate.
    local profile = {
        HUNTER = "corrupt",
        ROGUE = {
            mainhand = 7,
            offhand = { background_color = "black" },
            ranged = { background_color = { 0, 0, 0 } },
        },
        PALADIN = {
            mainhand = { background_color = { 0, 0, 0, 0.85 } },
        },
    }
    local ok_corrupt, raised_corrupt = pcall(ST.migrate_appearance_defaults, profile)
    check(ok_corrupt, "corrupt rows do not throw")
    eq(raised_corrupt, 1, "only the well-formed old default is raised")
    check(colors_equal(profile.PALADIN.mainhand.background_color, NEW_DEFAULT),
        "a well-formed sibling hand still migrates")
    eq(profile.appearance_defaults_213, true, "a corrupt profile is still marked done")
    eq(type(profile.ROGUE.offhand.background_color), "string",
        "a corrupt colour is left exactly as saved")

    -- An empty profile is a valid profile: nothing to raise, marked done.
    local empty = {}
    eq(ST.migrate_appearance_defaults(empty), 0, "an empty profile raises nothing")
    eq(empty.appearance_defaults_213, true, "an empty profile is marked done")
end

--=========================================================================================
-- 5b) 2.2.3 full-alpha class colour: every swing hand moves to the class colour at 1
--=========================================================================================
do
    -- The sandbox learns the client's class-colour source only now: config_presets was
    -- loaded through its own fallback table, so the shipped defaults already used the same
    -- canonical colours this stub answers.
    local CLASS_COLORS = {
        DEATHKNIGHT = { 196, 31, 59 }, DRUID = { 255, 125, 10 }, HUNTER = { 171, 212, 115 },
        MAGE = { 105, 204, 240 }, PALADIN = { 245, 140, 186 }, PRIEST = { 255, 255, 255 },
        ROGUE = { 255, 245, 105 }, SHAMAN = { 0, 112, 222 }, WARLOCK = { 148, 130, 201 },
        WARRIOR = { 199, 156, 110 },
    }
    st.api = {
        get_class_color_table = function(token, alpha)
            local c = CLASS_COLORS[token] or { 93, 58, 207 }
            return { c[1], c[2], c[3], alpha or 0.9 }
        end,
    }

    check(type(ST.migrate_bar_color_alpha1_defaults) == "function",
        "config.lua defines ST.migrate_bar_color_alpha1_defaults")

    -- Every colour an older build shipped: dimmed class colour (mainhand/ranged), teal
    -- off hand, violet caster wand, dark-red rogue/warrior ranged hand, generic purple.
    local profile = {
        WARRIOR = {
            mainhand = { bar_color_default = { 199, 156, 110, 0.9 } },
            offhand = { bar_color_default = { 13, 79, 115, 0.8 } },
            ranged = { bar_color_default = { 112, 8, 11, 0.8 } },
        },
        MAGE = { ranged = { bar_color_default = { 125, 10, 201, 1.0 } } },
        HUNTER = { offhand = { bar_color_default = { 13, 79, 115, 0.9 } } },
        PALADIN = { mainhand = { bar_color_default = { 93, 58, 207, 0.9 } } },
    }
    eq(ST.migrate_bar_color_alpha1_defaults(profile), 6,
        "every shipped hand colour migrates to the class colour")
    check(colors_equal(profile.WARRIOR.mainhand.bar_color_default, { 199, 156, 110, 1 }),
        "a dimmed class colour moves to alpha 1")
    check(colors_equal(profile.WARRIOR.offhand.bar_color_default, { 199, 156, 110, 1 }),
        "the teal off hand moves to the class colour at alpha 1")
    check(colors_equal(profile.WARRIOR.ranged.bar_color_default, { 199, 156, 110, 1 }),
        "the dark-red ranged hand moves to the class colour at alpha 1")
    check(colors_equal(profile.MAGE.ranged.bar_color_default, { 105, 204, 240, 1 }),
        "the violet caster wand moves to the class colour at alpha 1")
    check(colors_equal(profile.HUNTER.offhand.bar_color_default, { 171, 212, 115, 1 }),
        "the hunter off hand moves to the class colour at alpha 1")
    check(colors_equal(profile.PALADIN.mainhand.bar_color_default, { 245, 140, 186, 1 }),
        "the generic purple moves to the class colour at alpha 1")
    eq(profile.bar_color_alpha1_223, true, "the migration latches once per profile")
    eq(ST.migrate_bar_color_alpha1_defaults(profile), 0, "a second run changes nothing")

    -- A player's own colour is preserved: a near-miss RGB and a custom alpha.
    local custom = {
        WARRIOR = {
            mainhand = { bar_color_default = { 199, 156, 111, 1 } },
            offhand = { bar_color_default = { 199, 156, 110, 0.75 } },
        },
    }
    eq(ST.migrate_bar_color_alpha1_defaults(custom), 0, "custom colours are never rewritten")
    check(colors_equal(custom.WARRIOR.mainhand.bar_color_default, { 199, 156, 111, 1 }),
        "a custom RGB stays exactly as saved")

    -- No class-colour source this session: nothing moves AND the flag is not latched, so
    -- the migration still runs on the next session that can resolve it.
    local saved_api = st.api
    st.api = nil
    local unsourced = { WARRIOR = { mainhand = { bar_color_default = { 199, 156, 110, 0.9 } } } }
    eq(ST.migrate_bar_color_alpha1_defaults(unsourced), 0,
        "no class-colour source migrates nothing")
    eq(unsourced.bar_color_alpha1_223, nil, "no class-colour source does not latch the flag")
    st.api = saved_api

    -- nil / corrupt input is skipped, never thrown on.
    local ok_bad, count_bad = pcall(ST.migrate_bar_color_alpha1_defaults, false)
    check(ok_bad, "a non-table profile does not throw")
    eq(count_bad, 0, "a non-table profile migrates nothing")
    local corrupt = { ROGUE = { mainhand = 7, offhand = { bar_color_default = "red" } } }
    check(pcall(ST.migrate_bar_color_alpha1_defaults, corrupt), "corrupt rows do not throw")
end

--=========================================================================================
-- 5c) 2.2.6 sizing: ranged hands 20 -> 15 px, aura width 27 -> 25 px (exact only)
--=========================================================================================
do
    check(type(ST.migrate_sizing_defaults_226) == "function",
        "config.lua defines ST.migrate_sizing_defaults_226")
    local profile = {
        HUNTER = { ranged = { bar_height = 20, spark_width = 4 }, mainhand = { bar_height = 20, spark_width = 4 }, offhand = { bar_height = 14 }, aura_icons_size = 27, aura_icons_spacing = 3 },
        WARRIOR = { ranged = { bar_height = 15, spark_width = 7 }, aura_icons_size = 25 },
        ROGUE = { ranged = { bar_height = 18 }, aura_icons_size = 30 },
    }
    eq(ST.migrate_sizing_defaults_226(profile), 4,
        "sizing migration rewrites only the exact shipped values (spark 4 x2, aura 27 + spacing 3)")
    eq(profile.HUNTER.ranged.bar_height, 20, "sizing: hunter ranged 20 stays 20")
    eq(profile.HUNTER.aura_icons_size, 25, "sizing: aura width 27 becomes 25")
    eq(profile.HUNTER.ranged.spark_width, 2, "sizing: ranged spark 4 becomes 2")
    eq(profile.HUNTER.mainhand.spark_width, 2, "sizing: mainhand spark 4 becomes 2")
    eq(profile.HUNTER.aura_icons_spacing, 2, "sizing: aura spacing 3 becomes 2")
    eq(profile.WARRIOR.ranged.spark_width, 7, "sizing: a player-picked spark width is preserved")
    eq(profile.HUNTER.mainhand.bar_height, 20, "sizing: melee heights are never touched")
    eq(profile.HUNTER.offhand.bar_height, 14, "sizing: the hunter thin-stack 14 is never touched")
    eq(profile.WARRIOR.ranged.bar_height, 15, "sizing: an already-15 ranged row is untouched")
    eq(profile.ROGUE.ranged.bar_height, 18, "sizing: a player-picked ranged height is preserved")
    eq(profile.ROGUE.aura_icons_size, 30, "sizing: a player-picked aura width is preserved")
    eq(profile.sizing_226, true, "sizing: the one-time flag is latched")
    eq(ST.migrate_sizing_defaults_226(profile), 0, "sizing: a second run changes nothing")
    local ok_bad, count_bad = pcall(ST.migrate_sizing_defaults_226, false)
    check(ok_bad, "sizing: a non-table profile does not throw")
    eq(count_bad, 0, "sizing: a non-table profile migrates nothing")
    local corrupt = { HUNTER = { ranged = 7 } }
    check(pcall(ST.migrate_sizing_defaults_226, corrupt), "sizing: corrupt rows do not throw")
    -- Fresh-profile defaults: hunter ranged ships 20; shared melee stays 20.
    eq(rawget(ST.HUNTER.defaults.ranged, "bar_height"), 20,
        "sizing: the hunter ranged default ships 20 px")
    eq(ST.bar_defaults.bar_height, 20,
        "sizing: the shared melee default stays 20 px (roles keep their sizes)")
    -- Already-migrated profile whose hunter ranged was set to 15 bounces back to 20 once.
    local prior = { sizing_226 = true, HUNTER = { ranged = { bar_height = 15 } } }
    eq(ST.migrate_sizing_defaults_226(prior), 1,
        "sizing: prior sizing_226 profile restores hunter ranged 15 -> 20")
    eq(prior.HUNTER.ranged.bar_height, 20, "sizing: restored hunter ranged is 20")
    eq(prior.hunter_ranged_height_226, true, "sizing: hunter ranged restore flag latched")
    eq(ST.migrate_sizing_defaults_226(prior), 0, "sizing: restore is idempotent")

    -- utility_hud_cols 3 -> 6 migration (preserves custom column counts).
    local uprof = {
        sizing_226 = true,
        hunter_ranged_height_226 = true,
        HUNTER = { utility_hud_cols = 3 },
        WARRIOR = { utility_hud_cols = 4 },
    }
    eq(ST.migrate_sizing_defaults_226(uprof), 1, "sizing: utility_hud_cols 3 -> 6 migrates once")
    eq(uprof.HUNTER.utility_hud_cols, 6, "sizing: hunter utility_hud_cols 3 becomes 6")
    eq(uprof.WARRIOR.utility_hud_cols, 4, "sizing: custom utility_hud_cols 4 preserved")
    eq(uprof.utility_cols_226, true, "sizing: utility_cols_226 flag latched")
    eq(ST.migrate_sizing_defaults_226(uprof), 0, "sizing: utility_cols_226 is idempotent")
end

--=========================================================================================
-- 5e) 2.2.8 bars polish: spark 2 -> 4 px, power height 14 -> 15 px (exact only)
--=========================================================================================
do
    check(type(ST.migrate_bars_polish_228) == "function",
        "config.lua defines ST.migrate_bars_polish_228")
    eq(ST.BARS_POLISH_228_FLAG, "bars_polish_228",
        "bars polish: the migration flag is the versioned profile key")
    -- Shipped defaults, read off the real defaults tables (what AceDB fills into a
    -- fresh profile): the shared bar defaults carry the spark; the shared class
    -- defaults carry the power height; no per-class block overrides either key.
    eq(ST.bar_defaults.spark_width, 4, "bars polish: spark_width ships 4 px")
    eq(ST.class_defaults.power_bar_height, 15, "bars polish: power_bar_height ships 15 px")
    for _, token in ipairs(CLASS_TOKENS) do
        eq(rawget(ST[token].defaults, "spark_width"), nil,
            "bars polish: no per-class spark_width override (" .. token .. ")")
        eq(rawget(ST[token].defaults, "power_bar_height"), nil,
            "bars polish: no per-class power_bar_height override (" .. token .. ")")
        eq(rawget(ST[token].defaults, "**"), ST.bar_defaults,
            "bars polish: " .. token .. " inherits the shared bar defaults")
    end
    -- Exact-match matrix over the real stored shapes: spark per hand
    -- (profile[CLASS][hand].spark_width), power height per class
    -- (profile[CLASS].power_bar_height).
    local profile = {
        WARRIOR = {
            power_bar_height = 14,
            mainhand = { spark_width = 2 },
            offhand = { spark_width = 3 },
            ranged = { spark_width = 5 },
        },
        HUNTER = {
            power_bar_height = 16.5,
            mainhand = { spark_width = 4 },
            offhand = { spark_width = 2 },
        },
        ROGUE = { mainhand = { spark_width = "2" } },
        DRUID = { power_bar_height = 15 },
    }
    eq(ST.migrate_bars_polish_228(profile), 3,
        "bars polish: only exact old shipped values flip (warrior power 14, warrior mh spark 2, hunter oh spark 2)")
    eq(profile.WARRIOR.power_bar_height, 15, "bars polish: power height 14 becomes 15")
    eq(profile.WARRIOR.mainhand.spark_width, 4, "bars polish: spark 2 becomes 4")
    eq(profile.WARRIOR.offhand.spark_width, 3, "bars polish: a deliberate spark 3 stays 3")
    eq(profile.WARRIOR.ranged.spark_width, 5, "bars polish: a deliberate spark 5 stays 5")
    eq(profile.HUNTER.power_bar_height, 16.5, "bars polish: a deliberate power height 16.5 stays 16.5")
    eq(profile.HUNTER.mainhand.spark_width, 4, "bars polish: an already-4 spark is untouched")
    eq(profile.HUNTER.offhand.spark_width, 4, "bars polish: hunter offhand spark 2 becomes 4")
    eq(profile.ROGUE.mainhand.spark_width, "2", "bars polish: a corrupt string spark is never matched")
    eq(profile.DRUID.power_bar_height, 15, "bars polish: an already-15 power height is untouched")
    eq(profile.bars_polish_228, true, "bars polish: the one-time flag is latched")
    eq(ST.migrate_bars_polish_228(profile), 0, "bars polish: a second run changes nothing (idempotent)")
    -- Once-per-profile: a deliberate i2 seeded after the flag is not re-flipped.
    profile.WARRIOR.mainhand.spark_width = 2
    eq(ST.migrate_bars_polish_228(profile), 0, "bars polish: the flag makes later runs no-ops")
    eq(profile.WARRIOR.mainhand.spark_width, 2, "bars polish: a post-flag deliberate 2 stays 2")
    -- nil / corrupt input is skipped, never thrown on.
    local ok_bad, count_bad = pcall(ST.migrate_bars_polish_228, false)
    check(ok_bad, "bars polish: a non-table profile does not throw")
    eq(count_bad, 0, "bars polish: a non-table profile migrates nothing")
    local corrupt = { WARRIOR = { mainhand = 7, power_bar_height = "x" }, HUNTER = 5 }
    check(pcall(ST.migrate_bars_polish_228, corrupt), "bars polish: corrupt rows do not throw")
    eq(corrupt.WARRIOR.power_bar_height, "x", "bars polish: a corrupt power height is preserved")
end

--=========================================================================================
-- 5f) 2.2.8 polish M2: druid deliberate-off preservation (show_druid_pips=false)
--=========================================================================================
do
    check(type(ST.migrate_druid_combo_228) == "function",
        "config.lua defines ST.migrate_druid_combo_228")
    eq(ST.DRUID_COMBO_228_FLAG, "druid_combo_points_228",
        "druid combo migration: the flag is the versioned profile key")
    -- Legacy deliberate-off (AceDB has already filled the shipped true) flips off.
    local off_profile = { DRUID = { show_druid_pips = false, combo_points_enabled = true } }
    eq(ST.migrate_druid_combo_228(off_profile), 1,
        "druid combo migration: a legacy deliberate-off is rewritten once")
    eq(rawget(off_profile.DRUID, "combo_points_enabled"), false,
        "druid combo migration: legacy false disables combo points after migration")
    eq(rawget(off_profile, "druid_combo_points_228"), true,
        "druid combo migration: the one-time flag is latched")
    -- Marker idempotence: a post-migration re-toggle ON is never flipped again.
    off_profile.DRUID.combo_points_enabled = true
    eq(ST.migrate_druid_combo_228(off_profile), 0,
        "druid combo migration: a second run changes nothing (marker idempotent)")
    eq(rawget(off_profile.DRUID, "combo_points_enabled"), true,
        "druid combo migration: a post-migration user ON survives later logins")
    -- Legacy true and legacy absent both keep the shipped default untouched.
    local on_profile = { DRUID = { show_druid_pips = true } }
    eq(ST.migrate_druid_combo_228(on_profile), 0,
        "druid combo migration: legacy true is untouched")
    eq(rawget(on_profile.DRUID, "combo_points_enabled"), nil,
        "druid combo migration: legacy true leaves the shipped default to fill")
    local druid_fresh_profile = { DRUID = {} }
    eq(ST.migrate_druid_combo_228(druid_fresh_profile), 0,
        "druid combo migration: absent legacy is untouched")
    eq(rawget(druid_fresh_profile.DRUID, "combo_points_enabled"), nil,
        "druid combo migration: absent legacy keeps combo points enabled by default")
    -- DRUID-table-only scoping: other class rows are never read or written.
    local scoped = { ROGUE = { show_druid_pips = false }, DRUID = {} }
    eq(ST.migrate_druid_combo_228(scoped), 0,
        "druid combo migration: non-DRUID rows are out of scope")
    eq(rawget(scoped.ROGUE, "combo_points_enabled"), nil,
        "druid combo migration: the ROGUE row is never written")
    -- Chained into migrate_bars_polish_228 (the ST:set_opts login path), under
    -- its own flag even when the bars-polish flag latched earlier.
    local chained = { DRUID = { show_druid_pips = false, combo_points_enabled = true } }
    ST.migrate_bars_polish_228(chained)
    eq(rawget(chained.DRUID, "combo_points_enabled"), false,
        "druid combo migration: the bars-polish chain applies the deliberate-off")
    local latched = { bars_polish_228 = true,
        DRUID = { show_druid_pips = false, combo_points_enabled = true } }
    eq(ST.migrate_bars_polish_228(latched), 1,
        "druid combo migration: still runs once when bars_polish latched earlier")
    eq(rawget(latched.DRUID, "combo_points_enabled"), false,
        "druid combo migration: the own-flag pass applies after bars_polish latched")
    -- nil / corrupt input is skipped, never thrown on.
    local ok_bad, count_bad = pcall(ST.migrate_druid_combo_228, false)
    check(ok_bad, "druid combo migration: a non-table profile does not throw")
    eq(count_bad, 0, "druid combo migration: a non-table profile migrates nothing")
    check(pcall(ST.migrate_druid_combo_228, { DRUID = 5 }),
        "druid combo migration: a corrupt DRUID row does not throw")
end

--=========================================================================================
-- 5d) Hunter Auto Shot appearance (2.2.7): white ranged fill, translucent hunter
--     backdrop, blue cast bar; exact-match migration for saved profiles
--=========================================================================================
do
    check(type(ST.migrate_hunter_autoshot_defaults) == "function",
        "config.lua defines ST.migrate_hunter_autoshot_defaults")
    eq(ST.HUNTER_AUTOSHOT_MIGRATION_FLAG, "hunter_autoshot_227",
        "autoshot: the migration flag is the versioned profile key")

    -- Shipped defaults, read raw off the real HUNTER block (this sandbox loads with no
    -- st.api, so the melee hands carry the config_presets fallback hunter colour).
    local hd = ST.HUNTER.defaults
    check(colors_equal(hd.ranged.bar_color_default, { 171, 212, 115, 1.0 }),
        "autoshot: the ranged swing fill ships the hunter class colour (2026-12-13 colour fix)")
    check(colors_equal(hd.mainhand.bar_color_default, { 171, 212, 115, 1.0 }),
        "autoshot: the melee fill keeps the hunter class colour (white is ranged-only)")
    check(colors_equal(hd.offhand.bar_color_default, { 171, 212, 115, 1.0 }),
        "autoshot: the offhand fill keeps the hunter class colour")
    for _, hand_name in ipairs(HANDS) do
        check(colors_equal(hd[hand_name].background_color, { 0.0, 0.0, 0.0, 0.75 }),
            "autoshot: the hunter " .. hand_name .. " backdrop ships {0,0,0,0.75}")
    end
    eq(hd.ranged.background_texture_key, "Solid",
        "autoshot: the ranged backdrop texture ships Solid (a real backdrop texture)")
    check(colors_equal(hd.hunter_cast_bar_color, { 1, 1, 1, 1 }),
        "autoshot: the cast (Auto Shot) bar colour ships WHITE {1,1,1,1} (2026-12-13 colour fix)")

    -- Untouched profile: class-colour fill + opaque generic backdrops -> white + 0.75.
    local untouched = {
        HUNTER = {
            mainhand = { background_color = { 0.0, 0.0, 0.0, 1.0 } },
            offhand = { background_color = { 0.0, 0.0, 0.0, 1.0 } },
            ranged = { bar_color_default = { 171, 212, 115, 1.0 },
                       background_color = { 0.0, 0.0, 0.0, 1.0 } },
        },
    }
    -- Force the literal-old-fill branch (no client class-colour source): the dynamic
    -- branch is pinned separately below, and the sandbox stub from section 5b would
    -- otherwise mask a broken ST.HUNTER_AUTOSHOT_OLD_FILL literal.
    local api_before_untouched = st.api
    st.api = nil
    eq(ST.migrate_hunter_autoshot_defaults(untouched), 4,
        "autoshot: untouched profile migrates fill + three backdrops")
    check(colors_equal(untouched.HUNTER.ranged.bar_color_default, { 255, 255, 255, 1.0 }),
        "autoshot: the saved class-colour fill became white")
    for _, hand_name in ipairs(HANDS) do
        check(colors_equal(untouched.HUNTER[hand_name].background_color, { 0.0, 0.0, 0.0, 0.75 }),
            "autoshot: the saved opaque " .. hand_name .. " backdrop became 0.75 alpha")
    end
    st.api = api_before_untouched
    eq(untouched.hunter_autoshot_227, true, "autoshot: the flag latches once per profile")
    eq(ST.migrate_hunter_autoshot_defaults(untouched), 0, "autoshot: a second run changes nothing")

    -- Every previously shipped fill reaches white: dimmed class colour, old generic
    -- purple (a profile that skipped the 2.2.3 alpha1 pass), deep hunter green.
    for _, old_fill in ipairs({
        { 171, 212, 115, 0.9 }, { 93, 58, 207, 0.9 }, { 93, 58, 207, 0.85 }, { 6, 143, 47, 0.9 },
    }) do
        local prof = { HUNTER = { ranged = { bar_color_default = { unpack(old_fill) } } } }
        eq(ST.migrate_hunter_autoshot_defaults(prof), 1,
            "autoshot: shipped fill {" .. table.concat(old_fill, ",") .. "} migrates")
        check(colors_equal(prof.HUNTER.ranged.bar_color_default, { 255, 255, 255, 1.0 }),
            "autoshot: shipped fill became white")
    end

    -- Player picks are never rewritten: custom fill, custom/preset/near-miss backdrops.
    local custom = {
        HUNTER = {
            mainhand = { background_color = { 15, 18, 25, 0.90 } },
            offhand = { background_color = { 0.0, 0.0, 0.0, 0.85 }, theme_preset = "classic" },
            ranged = { bar_color_default = { 10, 20, 30, 1.0 },
                       background_color = { 0.0, 0.0, 0.0, 0.86 } },
        },
    }
    eq(ST.migrate_hunter_autoshot_defaults(custom), 0, "autoshot: player picks are never rewritten")
    check(colors_equal(custom.HUNTER.ranged.bar_color_default, { 10, 20, 30, 1.0 }),
        "autoshot: a custom fill stays exactly as saved")
    check(colors_equal(custom.HUNTER.offhand.background_color, { 0.0, 0.0, 0.0, 0.85 }),
        "autoshot: a preset-owned backdrop keeps its colour")
    check(colors_equal(custom.HUNTER.ranged.background_color, { 0.0, 0.0, 0.0, 0.86 }),
        "autoshot: a near-miss backdrop alpha is preserved")

    -- The un-owned pre-2026-10-25 generic backdrop also reaches the hunter default.
    local old_bg = { HUNTER = { ranged = { background_color = { 0.0, 0.0, 0.0, 0.85 } } } }
    eq(ST.migrate_hunter_autoshot_defaults(old_bg), 1, "autoshot: the old 0.85 backdrop migrates")
    check(colors_equal(old_bg.HUNTER.ranged.background_color, { 0.0, 0.0, 0.0, 0.75 }),
        "autoshot: the old 0.85 backdrop became 0.75")

    -- Live client class colour (dynamic branch): a fill saved from a client whose
    -- hunter colour differs from the fallback literal still migrates.
    local saved_api = st.api
    st.api = { get_class_color_table = function(_, alpha) return { 170, 212, 115, alpha } end }
    local dynamic = { HUNTER = { ranged = { bar_color_default = { 170, 212, 115, 1.0 } } } }
    eq(ST.migrate_hunter_autoshot_defaults(dynamic), 1,
        "autoshot: the live client hunter colour migrates")
    check(colors_equal(dynamic.HUNTER.ranged.bar_color_default, { 255, 255, 255, 1.0 }),
        "autoshot: the live-colour fill became white")
    st.api = saved_api

    -- Absent HUNTER row stays absent (rawget: a plain read would create it); the flag
    -- still latches. Corrupt rows are skipped without throwing.
    local no_hunter = {}
    eq(ST.migrate_hunter_autoshot_defaults(no_hunter), 0, "autoshot: no hunter row migrates nothing")
    eq(rawget(no_hunter, "HUNTER"), nil, "autoshot: the absent hunter row is NOT created")
    eq(no_hunter.hunter_autoshot_227, true, "autoshot: the flag still latches")
    local ok_bad, n_bad = pcall(ST.migrate_hunter_autoshot_defaults, false)
    check(ok_bad, "autoshot: a non-table profile does not throw")
    eq(n_bad, 0, "autoshot: a non-table profile migrates nothing")
    local corrupt = { HUNTER = { ranged = 7, mainhand = { background_color = "black" } } }
    check(pcall(ST.migrate_hunter_autoshot_defaults, corrupt), "autoshot: corrupt rows do not throw")

    -- Re-seeding behind the flag is not re-migrated (once per profile).
    untouched.HUNTER.ranged.bar_color_default = { 171, 212, 115, 1.0 }
    eq(ST.migrate_hunter_autoshot_defaults(untouched), 0, "autoshot: the flag blocks a later re-run")

    -- Wiring: set_opts calls it, after the alpha1 pass it depends on.
    local f = assert(io.open(ROOT .. "option_tables.lua", "r"))
    local src = f:read("*a")
    f:close()
    src = src:gsub("\r\n", "\n")
    local _, n_calls = src:gsub("self%.migrate_hunter_autoshot_defaults", "")
    check(n_calls >= 1, "autoshot: option_tables.lua resolves and calls the migration")
    local set_opts_at = src:find("function ST:set_opts()", 1, true)
    local alpha1_at = src:find("migrate_bar_color_alpha1_defaults", set_opts_at or 1, true)
    local hunter_at = src:find("migrate_hunter_autoshot_defaults", set_opts_at or 1, true)
    check(set_opts_at ~= nil and alpha1_at ~= nil and hunter_at ~= nil
        and hunter_at > alpha1_at,
        "autoshot: the call sits in ST:set_opts after the alpha1 migration")
end

--=========================================================================================
-- 5e) Colour-fix pass (2026-12-13): white moves from the ranged swing fill to
-- the Auto Shot cast bar. Exact shipped values only; player picks untouched.
--=========================================================================================
do
    check(type(ST.migrate_hunter_autoshot_colorfix) == "function",
        "colorfix: config.lua defines ST.migrate_hunter_autoshot_colorfix")
    eq(ST.HUNTER_AUTOSHOT_COLORFIX_FLAG, "hunter_autoshot_colorfix_227",
        "colorfix: the migration flag is the versioned profile key")

    local api_before = st.api
    st.api = nil
    local prof = {
        HUNTER = {
            ranged = { bar_color_default = { 255, 255, 255, 1.0 } },
            hunter_cast_bar_color = { 0.35, 0.65, 0.95, 1.0 },
        },
    }
    eq(ST.migrate_hunter_autoshot_colorfix(prof), 2,
        "colorfix: white swing fill + blue cast bar both rewrite")
    check(colors_equal(prof.HUNTER.ranged.bar_color_default, { 171, 212, 115, 1.0 }),
        "colorfix: the swing fill returns to the hunter class colour")
    check(colors_equal(prof.HUNTER.hunter_cast_bar_color, { 1, 1, 1, 1 }),
        "colorfix: the cast bar becomes white")
    eq(prof.hunter_autoshot_colorfix_227, true, "colorfix: the flag latches")
    eq(ST.migrate_hunter_autoshot_colorfix(prof), 0, "colorfix: a second run changes nothing")

    -- Sequence pin: a never-migrated legacy profile runs pass 1 then pass 2 and
    -- nets out on the class colour (cast bar value absent: defaults supply white).
    local legacy = {
        HUNTER = {
            ranged = { bar_color_default = { 171, 212, 115, 1.0 },
                       background_color = { 0.0, 0.0, 0.0, 1.0 } },
            mainhand = { background_color = { 0.0, 0.0, 0.0, 1.0 } },
            offhand = { background_color = { 0.0, 0.0, 0.0, 1.0 } },
        },
    }
    ST.migrate_hunter_autoshot_defaults(legacy)
    eq(ST.migrate_hunter_autoshot_colorfix(legacy), 1,
        "colorfix: after pass 1 only the fill nets back (cast value absent)")
    check(colors_equal(legacy.HUNTER.ranged.bar_color_default, { 171, 212, 115, 1.0 }),
        "colorfix: the legacy fill ends on the class colour")

    -- Player picks are never rewritten.
    local custom = {
        HUNTER = {
            ranged = { bar_color_default = { 10, 20, 30, 1.0 } },
            hunter_cast_bar_color = { 0.2, 0.3, 0.4, 1.0 },
        },
    }
    eq(ST.migrate_hunter_autoshot_colorfix(custom), 0, "colorfix: player picks are never rewritten")
    check(colors_equal(custom.HUNTER.ranged.bar_color_default, { 10, 20, 30, 1.0 }),
        "colorfix: a custom swing fill stays exactly as saved")
    check(colors_equal(custom.HUNTER.hunter_cast_bar_color, { 0.2, 0.3, 0.4, 1.0 }),
        "colorfix: a custom cast colour stays exactly as saved")

    -- Absent/corrupt rows: nothing created, nothing thrown.
    local no_hunter = {}
    eq(ST.migrate_hunter_autoshot_colorfix(no_hunter), 0, "colorfix: no hunter row migrates nothing")
    eq(rawget(no_hunter, "HUNTER"), nil, "colorfix: the absent hunter row is NOT created")
    check(pcall(ST.migrate_hunter_autoshot_colorfix, false), "colorfix: a non-table profile does not throw")
    st.api = api_before

    -- Wiring: set_opts calls it after the pass-1 migration.
    local f = assert(io.open(ROOT .. "option_tables.lua", "r"))
    local src = f:read("*a")
    f:close()
    src = src:gsub("\r\n", "\n")
    local set_opts_at = src:find("function ST:set_opts()", 1, true)
    local pass1_at = src:find("migrate_hunter_autoshot_defaults", set_opts_at or 1, true)
    local pass2_at = src:find("migrate_hunter_autoshot_colorfix", set_opts_at or 1, true)
    check(set_opts_at ~= nil and pass1_at ~= nil and pass2_at ~= nil and pass2_at > pass1_at,
        "colorfix: the call sits in ST:set_opts after the pass-1 migration")
end

--=========================================================================================
-- 6) Ranged distance bar: hunter ON, every other class opt-in
--=========================================================================================
do
    -- Shipped defaults, read raw (the AceDB class_defaults fill happens at login, so the
    -- shared table must say false on its own).
    eq(ST.class_defaults.weave_range_enabled, false,
        "the shared weave_range default stays false (opt-in for other classes)")
    eq(ST.HUNTER.defaults.weave_range_enabled, true,
        "the HUNTER defaults turn the ranged distance bar ON (the operator gate)")

    -- The options getter's single source of truth: the class's own defaults.
    eq(ST.weave_range_default_enabled("HUNTER"), true, "nil hunter value reads ON")
    eq(ST.weave_range_default_enabled("hunter"), true, "the reader tolerates a lowercase token")
    for _, token in ipairs(CLASS_TOKENS) do
        if token ~= "HUNTER" then
            eq(ST.weave_range_default_enabled(token), false,
                "nil " .. token .. " value reads OFF (opt-in)")
        end
    end
    for _, bad in ipairs({ nil, 42, false, "NOT_A_CLASS" }) do
        local ok, value = pcall(ST.weave_range_default_enabled, bad)
        check(ok, "the reader does not throw on " .. type(bad))
        eq(value, false, "the reader answers OFF for an unknown token (" .. tostring(bad) .. ")")
    end

    -- The migration never touches the toggle: an appearance migration must not change
    -- which bar is enabled.
    local profile = profile_with({
        HUNTER = { mainhand = { color = { 0, 0, 0, 0.85 } } },
    })
    profile.HUNTER.weave_range_enabled = false
    ST.migrate_appearance_defaults(profile)
    eq(profile.HUNTER.weave_range_enabled, false,
        "the appearance migration leaves the weave_range toggle alone")
end

--=========================================================================================
-- 7) Wiring: set_opts runs the migration (the behavioural pin is in options_load_state)
--=========================================================================================
do
    local f = assert(io.open(ROOT .. "option_tables.lua", "r"))
    local src = f:read("*a")
    f:close()
    src = src:gsub("\r\n", "\n")
    local _, n_calls = src:gsub("migrate_appearance_defaults", "")
    check(n_calls >= 2,
        "option_tables.lua both resolves and calls the migration (got " .. n_calls .. ")")
    local set_opts_at = src:find("function ST:set_opts()", 1, true)
    local call_at = src:find("migrate_appearance_defaults", set_opts_at or 1, true)
    check(set_opts_at ~= nil and call_at ~= nil and call_at > set_opts_at,
        "the call sits inside ST:set_opts (the seam main.lua:424 invokes after AceDB)")

    local g = assert(io.open(ROOT .. "config_presets.lua", "r"))
    local presets = g:read("*a")
    g:close()
    presets = presets:gsub("\r\n", "\n")
    local hunter_block = presets:match("ST%.HUNTER%.defaults%s*=%s*{(.-)\n%}") or ""
    check(hunter_block:find("%f[%a_]weave_range_enabled%s*=%s*true") ~= nil,
        "the HUNTER defaults block ships weave_range_enabled = true (source pin)")
    local class_block = presets:match("ST%.class_defaults%s*=%s*{(.-)\n%}") or ""
    check(class_block:find("%f[%a_]weave_range_enabled%s*=%s*false") ~= nil,
        "the shared class_defaults block ships weave_range_enabled = false (source pin)")
end

--=========================================================================================
-- 8) The REAL AceDB profile: the '**' metatable, the flag read, and the reload path
--=========================================================================================
-- Sections 2-5 build plain profile tables. That is exactly why the shipped defect (F2)
-- survived them: on a live profile the root is an AceDB table carrying the '**' defaults
-- metatable (ST.defaults.profile['**'] = ST.class_defaults; Libs/AceDB-3.0/AceDB-3.0.lua:
-- 88-107), whose __index CREATES a defaults-filled table, rawsets it on the profile and
-- returns it. `if profile[FLAG] then` was therefore truthy on the FIRST login, the
-- migration returned 0 forever, and the 2026-10-25 order (backdrop 0.85 -> 1.0) never
-- reached a saved profile. This section drives the real vendored AceDB object, so the
-- fixture cannot drift from the client's own database behaviour.
local AceDB = assert(libs["AceDB-3.0"], "the vendored AceDB-3.0 is loaded into the sandbox")
local FLAG = ST.APPEARANCE_DEFAULTS_MIGRATION_FLAG

-- One boot/reload of the real database. `sv` is the SavedVariables table: passing the SAME
-- table back to AceDB:New is a reload (the defaults changed but AceDB only fills keys that
-- are ABSENT - which is precisely why a saved 0.85 leaf needed a migration at all).
local function ace_boot(sv)
    local db = AceDB:New(sv, ST.defaults, true)
    return db, db.profile, sv
end

local function raw_key_count(t)
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n
end

do
    -- (a) The fixture is genuinely '**'-shaped, or nothing below would prove anything.
    local _, profile = ace_boot({})
    local root_mt = getmetatable(profile)
    check(type(root_mt) == "table" and type(root_mt.__index) == "function",
        "ACEDB: the profile root carries AceDB's '**' __index metatable")
    check(getmetatable(rawget(profile, "WARRIOR")) ~= nil,
        "ACEDB: a class row carries its own '**' metatable")
    eq(getmetatable(rawget(rawget(profile, "WARRIOR"), "mainhand")), nil,
        "ACEDB: a hand table has NO metatable (the migration's leaf reads cannot create)")
    -- The trap, on the real object: a plain read of an absent key CREATES a defaults
    -- table and rawsets it. This is the shape that killed the migration.
    eq(rawget(profile, "appearance_probe_absent"), nil, "ACEDB: the probe key starts absent")
    local created = profile.appearance_probe_absent
    check(type(created) == "table", "ACEDB: a plain read of an absent key answers a TABLE")
    check(rawget(profile, "appearance_probe_absent") == created,
        "ACEDB: that plain read PERSISTED the table on the profile (rawget sees it)")
    rawset(profile, "appearance_probe_absent", nil)

    -- (b) F2.1: the migration's flag read does not trigger the metatable, the flag write
    -- stores the plain boolean, and the migration therefore RUNS on a live profile.
    eq(rawget(profile, FLAG), nil, "ACEDB: a fresh real profile carries no migration flag")
    profile.WARRIOR.mainhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    profile.WARRIOR.offhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    profile.WARRIOR.ranged.background_color = { 0.0, 0.0, 0.0, 0.85 }
    local root_keys_before = raw_key_count(profile)
    local warrior_keys_before = raw_key_count(rawget(profile, "WARRIOR"))
    eq(ST.migrate_appearance_defaults(profile), 3,
        "ACEDB: the migration raises the saved old defaults (F2: it returned 0 forever)")
    check(colors_equal(profile.WARRIOR.mainhand.background_color, NEW_DEFAULT)
        and colors_equal(profile.WARRIOR.offhand.background_color, NEW_DEFAULT)
        and colors_equal(profile.WARRIOR.ranged.background_color, NEW_DEFAULT),
        "ACEDB: every saved 0.85 hand became opaque")

    -- F2.1: the stored marker is a plain value. A boolean is the only shape this
    -- migration writes; a table here is what the defective read created instead.
    eq(rawget(profile, FLAG), true, "ACEDB: the flag is the plain boolean true")
    eq(type(rawget(profile, FLAG)), "boolean",
        "ACEDB: the flag value is a boolean, NOT a created defaults table")
    -- No silent junk: the run adds the flag and touches nothing else at the root, and a
    -- class row never gains a hand/section the migration did not find.
    eq(raw_key_count(profile), root_keys_before + 1,
        "ACEDB: the migration adds exactly one profile-root key (the flag)")
    eq(raw_key_count(rawget(profile, "WARRIOR")), warrior_keys_before,
        "ACEDB: the migration adds no class-row key")
    eq(rawget(rawget(profile, "PALADIN"), "offhand"), nil,
        "ACEDB: a hand the class row does not carry stays ABSENT (no read created it)")
    check(getmetatable(rawget(profile, "WARRIOR")) ~= nil,
        "ACEDB: the class row still carries its metatable after the run")

    -- (c) F2.2 on the real object: only the exact untouched old default moves. A custom
    -- colour, a preset-owned old default and a near-miss alpha are all preserved.
    local _, profile_c = ace_boot({})
    profile_c.ROGUE.mainhand.background_color = { 15, 18, 25, 0.90 }
    profile_c.ROGUE.offhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    profile_c.ROGUE.offhand.theme_preset = "classic" -- ships exactly {0,0,0,0.85}
    profile_c.ROGUE.ranged.background_color = { 0.0, 0.0, 0.0, 0.86 }
    eq(ST.migrate_appearance_defaults(profile_c), 0,
        "ACEDB: a custom colour, a preset-owned old default and a near-miss are untouched")
    check(colors_equal(profile_c.ROGUE.mainhand.background_color, { 15, 18, 25, 0.90 }),
        "ACEDB: the custom colour is preserved")
    check(colors_equal(profile_c.ROGUE.offhand.background_color, OLD_DEFAULT),
        "ACEDB: the active 'Classic Retro' preset keeps its 0.85 backdrop")
    check(colors_equal(profile_c.ROGUE.ranged.background_color, { 0.0, 0.0, 0.0, 0.86 }),
        "ACEDB: a near-miss alpha is not touched")
    -- The same stored colour with NO preset owner: the old default is raised (a separate
    -- profile - the first one is already marked done, which is the next check).
    local _, profile_c2 = ace_boot({})
    profile_c2.ROGUE.offhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    eq(ST.migrate_appearance_defaults(profile_c2), 1,
        "ACEDB: an un-owned old default on the same row migrates")
    check(colors_equal(profile_c2.ROGUE.offhand.background_color, NEW_DEFAULT),
        "ACEDB: the un-owned old default became opaque")

    -- (d) F2.3 + the reason the migration exists: AceDB keeps a saved 0.85 across a
    -- reload onto the new defaults, and the flag makes the raise once-per-profile.
    local _, profile_old, sv_old = ace_boot({})
    profile_old.HUNTER.mainhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    local _, profile_reload = ace_boot(sv_old)
    eq(profile_reload.HUNTER.mainhand.background_color[4], 0.85,
        "ACEDB: a reload onto the new defaults KEEPS the saved 0.85 (why F2 mattered)")
    eq(rawget(profile_reload, FLAG), nil, "ACEDB: the reloaded profile starts unmarked")
    eq(ST.migrate_appearance_defaults(profile_reload), 1,
        "ACEDB: the fixed build raises the saved old default after the reload")
    eq(profile_reload.HUNTER.mainhand.background_color[4], 1.0,
        "ACEDB: the reloaded hand is opaque")
    -- A second login over the same SavedVariables: the flag is a real saved boolean and
    -- the migration is a no-op.
    local _, profile_second = ace_boot(sv_old)
    eq(rawget(profile_second, FLAG), true,
        "ACEDB: the flag survives the reload as the plain boolean true")
    eq(profile_second.HUNTER.mainhand.background_color[4], 1.0,
        "ACEDB: the raised value survives the reload")
    eq(ST.migrate_appearance_defaults(profile_second), 0,
        "ACEDB: a second login returns 0 (once per profile)")
    -- Re-seeding an old default behind the flag is not raised again.
    profile_second.HUNTER.mainhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    eq(ST.migrate_appearance_defaults(profile_second), 0,
        "ACEDB: the saved flag blocks a later re-run")

    -- (e) THE POLLUTED FLAG. The defective build's read left a created defaults table at
    -- the flag key in every session it ran (AceDB strips it on the logout that follows,
    -- but a profile tool / hand-copied SavedVariables / a client that skips the handler
    -- can hand one back). A table is not a run marker: the defective code returned 0
    -- BEFORE its own write, so it never marked anything. A truthy test would leave those
    -- profiles at 0.85 forever - the same silent failure in a new shape.
    local _, profile_p = ace_boot({})
    profile_p.WARRIOR.mainhand.background_color = { 0.0, 0.0, 0.0, 0.85 }
    local junk = profile_p[FLAG] -- exactly what config.lua:162 did before the fix
    eq(type(junk), "table", "ACEDB: the pre-fix read creates a table at the flag key")
    eq(type(rawget(profile_p, FLAG)), "table", "ACEDB: and persists it on the profile")
    eq(ST.migrate_appearance_defaults(profile_p), 1,
        "ACEDB: a created table is NOT a run marker - the migration still raises the default")
    eq(rawget(profile_p, FLAG), true,
        "ACEDB: the run REPLACES the junk table with the plain true")
    eq(profile_p.WARRIOR.mainhand.background_color[4], 1.0,
        "ACEDB: the polluted profile finally gets the 2026-10-25 order")

    -- (f) ONE LEVEL DOWN: the class-row read has the same trap shape (the class row carries
    -- its own '**' = ST.bar_defaults metatable). A row a profile does not carry must stay
    -- ABSENT - a plain profile[token] read would create a defaults-filled row through
    -- '__index' and persist it.
    local _, profile_r = ace_boot({})
    rawset(profile_r, "MAGE", nil) -- e.g. a profile restored without that class row
    eq(rawget(profile_r, "MAGE"), nil, "ACEDB: the removed class row starts absent")
    local r_keys_before = raw_key_count(profile_r)
    eq(ST.migrate_appearance_defaults(profile_r), 0,
        "ACEDB: a profile without a class row still migrates (nothing to raise)")
    eq(rawget(profile_r, "MAGE"), nil,
        "ACEDB: the migration did NOT recreate the absent class row")
    eq(raw_key_count(profile_r), r_keys_before + 1,
        "ACEDB: it added the flag key and nothing else")
end

--=========================================================================================
-- 9) Hunter Auto Shot migration on the REAL AceDB profile (the '**' trap, again)
--=========================================================================================
do
    local HFLAG = ST.HUNTER_AUTOSHOT_MIGRATION_FLAG

    -- (a) A fresh profile already carries the new shipped defaults (AceDB copies them),
    --     as copies - mutating the profile must not reach the defaults table.
    local _, fresh = ace_boot({})
    check(colors_equal(fresh.HUNTER.ranged.bar_color_default, { 171, 212, 115, 1.0 }),
        "ACEDB: a fresh profile ranged fill is the shipped class colour")
    check(colors_equal(fresh.HUNTER.ranged.background_color, { 0.0, 0.0, 0.0, 0.75 }),
        "ACEDB: a fresh profile ranged backdrop is the shipped 0.75 alpha")
    fresh.HUNTER.ranged.bar_color_default[1] = 1
    eq(ST.HUNTER.defaults.ranged.bar_color_default[1], 171,
        "ACEDB: the profile fill is a copy, never an alias of the defaults table")

    -- (b) A saved legacy profile on the real '**' root: the rawget flag read lets the
    --     migration actually run, and it adds exactly one root key (the flag).
    local _, legacy = ace_boot({})
    legacy.HUNTER.ranged.bar_color_default = { 171, 212, 115, 1.0 }
    legacy.HUNTER.mainhand.background_color = { 0.0, 0.0, 0.0, 1.0 }
    legacy.HUNTER.offhand.background_color = { 0.0, 0.0, 0.0, 1.0 }
    legacy.HUNTER.ranged.background_color = { 0.0, 0.0, 0.0, 1.0 }
    eq(rawget(legacy, HFLAG), nil, "ACEDB: the legacy profile carries no autoshot flag")
    local root_before = raw_key_count(legacy)
    eq(ST.migrate_hunter_autoshot_defaults(legacy), 4,
        "ACEDB: the migration runs on a live profile (fill + three backdrops)")
    check(colors_equal(legacy.HUNTER.ranged.bar_color_default, { 255, 255, 255, 1.0 }),
        "ACEDB: the legacy fill became white")
    check(colors_equal(legacy.HUNTER.mainhand.background_color, { 0.0, 0.0, 0.0, 0.75 })
        and colors_equal(legacy.HUNTER.offhand.background_color, { 0.0, 0.0, 0.0, 0.75 })
        and colors_equal(legacy.HUNTER.ranged.background_color, { 0.0, 0.0, 0.0, 0.75 }),
        "ACEDB: every legacy hunter backdrop became 0.75 alpha")
    eq(type(rawget(legacy, HFLAG)), "boolean",
        "ACEDB: the flag is the plain boolean true, not a created table")
    eq(raw_key_count(legacy), root_before + 1,
        "ACEDB: the run adds exactly one profile-root key (the flag)")
    eq(ST.migrate_hunter_autoshot_defaults(legacy), 0, "ACEDB: a second run changes nothing")

    -- (c) The polluted flag: a table at the flag key is what a plain read creates; it is
    --     NOT a run marker and the migration still runs, replacing it with true.
    local _, polluted = ace_boot({})
    polluted.HUNTER.ranged.bar_color_default = { 171, 212, 115, 1.0 }
    local junk = polluted[HFLAG]
    eq(type(junk), "table", "ACEDB: a plain read creates a table at the autoshot flag key")
    eq(ST.migrate_hunter_autoshot_defaults(polluted), 1,
        "ACEDB: a created table is NOT a run marker - the fill still migrates")
    eq(rawget(polluted, HFLAG), true, "ACEDB: the run REPLACES the junk table with plain true")

    -- (d) An absent HUNTER row on the real root stays absent (rawget, never a plain read).
    local _, no_hunter = ace_boot({})
    rawset(no_hunter, "HUNTER", nil)
    local no_hunter_keys = raw_key_count(no_hunter)
    eq(ST.migrate_hunter_autoshot_defaults(no_hunter), 0,
        "ACEDB: a profile without a hunter row migrates nothing")
    eq(rawget(no_hunter, "HUNTER"), nil,
        "ACEDB: the migration did NOT recreate the absent hunter row")
    eq(raw_key_count(no_hunter), no_hunter_keys + 1,
        "ACEDB: it added the flag key and nothing else")
end


--=========================================================================================
-- 9) Forever debuff-bar dedupe (2.2.8): fresh defaults + one-time migration
--=========================================================================================
-- On WoW FOREVER the aura rows own debuff durations, so the class-internal debuff
-- bars ship OFF (config_presets FOREVER_DEDUPED_BARS_OFF, evaluated at load with
-- compat's st.family); classic families keep the shipped ON defaults. Existing
-- Forever profiles at the old default `true` flip once via
-- ST.migrate_forever_debuff_bars_228 (chained into the sizing pass set_opts calls).
-- The paladin JotC bar has no shipped default (nil = off), so a saved true there is
-- a player pick and must survive untouched on every family.
do
    local WARRIOR_KEYS = {
        "show_warrior_deep_wounds_bar", "show_warrior_sunder_armor_bar",
        "show_warrior_rend_bar", "show_warrior_thunder_clap_bar",
        "show_warrior_demo_shout_bar",
    }
    -- (a) Classic load (this suite's main sandbox has no family): shipped ON.
    for _, key in ipairs(WARRIOR_KEYS) do
        eq(ST.WARRIOR.defaults[key], true, "dedupe classic: " .. key .. " ships true off-Forever")
    end
    eq(ST.DRUID.defaults.show_druid_rip_bar, true, "dedupe classic: druid Rip bar ships true")
    eq(ST.DRUID.defaults.show_druid_rake_bar, true, "dedupe classic: druid Rake bar ships true")
    eq(ST.SHAMAN.defaults.show_shaman_flame_shock_bar, true, "dedupe classic: shaman Flame Shock bar ships true")
    eq(rawget(ST.PALADIN.defaults, "jotc_bar_enabled"), nil,
        "dedupe classic: jotc_bar_enabled has NO shipped default (nil = off)")

    -- (b) Forever load: a second sandbox with st.family preset, the way compat.lua
    -- sets it before config_presets loads in the real TOC order.
    local ST2 = {}
    for _, token in ipairs(CLASS_TOKENS) do ST2[token] = {} end
    local st2 = { debug = false, family = "FOREVER", utils = { print_msg = function() end } }
    local env2 = setmetatable({}, { __index = _G })
    env2._G = env2
    env2.LibStub = function()
        return { GetAddon = function() return ST2 end }
    end
    local chunk2 = assert(loadfile(ROOT .. "config_presets.lua"))
    setfenv(chunk2, env2)
    local ok2, err2 = pcall(chunk2, "SwedgeTimer", st2)
    check(ok2, "dedupe forever: config_presets loads under a FOREVER family" .. (ok2 and "" or ": " .. tostring(err2)))
    if ok2 then
        for _, key in ipairs(WARRIOR_KEYS) do
            eq(ST2.WARRIOR.defaults[key], false, "dedupe forever: " .. key .. " ships false on FOREVER")
        end
        eq(ST2.DRUID.defaults.show_druid_rip_bar, false, "dedupe forever: druid Rip bar ships false")
        eq(ST2.DRUID.defaults.show_druid_rake_bar, false, "dedupe forever: druid Rake bar ships false")
        eq(ST2.SHAMAN.defaults.show_shaman_flame_shock_bar, false, "dedupe forever: shaman Flame Shock bar ships false")
        -- Shield Block bar deduped 2026-12-17 (2.3.1): the aura buff row owns
        -- its duration on Forever now.
        eq(ST2.WARRIOR.defaults.show_warrior_shield_block_bar, false,
            "dedupe forever: the Shield Block bar ships false on FOREVER (aura row owns it)")
        eq(ST2.DRUID.defaults.show_druid_mangle_bar, true,
            "dedupe forever: the Mangle default is unchanged (its Forever off-gate lives in classes/druid.lua)")
        eq(rawget(ST2.PALADIN.defaults, "jotc_bar_enabled"), nil,
            "dedupe forever: jotc_bar_enabled still has no shipped default")
    end

    -- (c) Migration over shaped profiles. The suite sandbox st is the very table
    -- config.lua's closure reads, so flipping its family drives the family gate.
    check(type(ST.migrate_forever_debuff_bars_228) == "function",
        "dedupe migration: config.lua defines ST.migrate_forever_debuff_bars_228")
    eq(ST.FOREVER_DEBUFF_BARS_228_FLAG, "forever_debuff_bars_228",
        "dedupe migration: the flag is the versioned profile key")
    local DEDUPE_FLAG = ST.FOREVER_DEBUFF_BARS_228_FLAG
    local function dedupe_profile()
        return {
            WARRIOR = {
                show_warrior_deep_wounds_bar = true,
                show_warrior_sunder_armor_bar = true,
                show_warrior_rend_bar = true,
                show_warrior_thunder_clap_bar = true,
                show_warrior_demo_shout_bar = true,
                show_warrior_shield_block_bar = true,
            },
            DRUID = { show_druid_rip_bar = true, show_druid_rake_bar = true },
            SHAMAN = { show_shaman_flame_shock_bar = true },
            PALADIN = { jotc_bar_enabled = true },
        }
    end

    st.family = "FOREVER"
    local prof = dedupe_profile()
    eq(ST.migrate_forever_debuff_bars_228(prof), 8,
        "dedupe migration: FOREVER old-default true flips on all eight deduped keys")
    for _, key in ipairs(WARRIOR_KEYS) do
        eq(prof.WARRIOR[key], false, "dedupe migration: " .. key .. " is now false")
    end
    eq(prof.DRUID.show_druid_rip_bar, false, "dedupe migration: druid Rip is now false")
    eq(prof.DRUID.show_druid_rake_bar, false, "dedupe migration: druid Rake is now false")
    eq(prof.SHAMAN.show_shaman_flame_shock_bar, false, "dedupe migration: shaman Flame Shock is now false")
    eq(prof.WARRIOR.show_warrior_shield_block_bar, true,
        "dedupe migration: a neighbouring non-deduped true key is untouched")
    eq(prof.PALADIN.jotc_bar_enabled, true,
        "dedupe migration: a deliberate jotc_bar_enabled=true (no shipped default) is untouched")
    eq(rawget(prof, DEDUPE_FLAG), true, "dedupe migration: the flag latches")
    eq(ST.migrate_forever_debuff_bars_228(prof), 0, "dedupe migration: a second run changes nothing")

    local deliberate = dedupe_profile()
    deliberate.WARRIOR.show_warrior_rend_bar = false
    deliberate.DRUID.show_druid_rip_bar = false
    eq(ST.migrate_forever_debuff_bars_228(deliberate), 6,
        "dedupe migration: deliberate false values are not counted or flipped")
    eq(deliberate.WARRIOR.show_warrior_rend_bar, false, "dedupe migration: deliberate false stays false")
    eq(rawget(deliberate, DEDUPE_FLAG), true, "dedupe migration: the flag latches even with deliberate falses")

    local no_rows = {}
    eq(ST.migrate_forever_debuff_bars_228(no_rows), 0, "dedupe migration: absent class rows migrate nothing")
    eq(rawget(no_rows, "WARRIOR"), nil, "dedupe migration: an absent WARRIOR row is NOT created")
    check(pcall(ST.migrate_forever_debuff_bars_228, false), "dedupe migration: a non-table profile does not throw")

    -- (d) Classic family: nothing flips, nothing latches.
    st.family = "ERA"
    local classic = dedupe_profile()
    eq(ST.migrate_forever_debuff_bars_228(classic), 0, "dedupe migration: a classic profile changes nothing")
    eq(classic.WARRIOR.show_warrior_rend_bar, true, "dedupe migration: classic true stays true")
    eq(rawget(classic, DEDUPE_FLAG), nil, "dedupe migration: classic runs do not latch the flag")

    -- (e) The chain: set_opts reaches the pass through migrate_sizing_defaults_226.
    st.family = "FOREVER"
    local chained = { WARRIOR = { show_warrior_rend_bar = true } }
    -- 2, not 1: the 2.3.1 ownership pass chained beside it writes the sunder
    -- key false on this minimal profile (nil meant the old Forever default).
    eq(ST.migrate_sizing_defaults_226(chained), 2,
        "dedupe chain: the sizing pass carries the dedupe flip on FOREVER")
    eq(chained.WARRIOR.show_warrior_rend_bar, false, "dedupe chain: the Rend bar flipped through the chain")
    eq(rawget(chained, DEDUPE_FLAG), true, "dedupe chain: the dedupe flag latched through the chain")

    st.family = "ERA"
    local chained_classic = { WARRIOR = { show_warrior_rend_bar = true } }
    eq(ST.migrate_sizing_defaults_226(chained_classic), 0,
        "dedupe chain: the sizing pass changes nothing classic for deduped keys")
    eq(chained_classic.WARRIOR.show_warrior_rend_bar, true, "dedupe chain: classic Rend stays true")
    st.family = nil
end

--=========================================================================================
-- 2.3.1 Forever Class Tools ownership refresh (operator order 2026-12-17):
-- Battle Shout + Lightning Shield duration moved INTO Class Tools (shipped
-- false on Forever until now -> key removed so the new true default applies);
-- CTH Sunder + warrior shield-block bar moved OUT to the aura rows (sunder:
-- previously nil on Forever -> written false, a saved true is a player pick;
-- shield-block bar: saved true -> false). ST.migrate_forever_cth_ownership_240
-- runs chained from the sizing pass, FOREVER only, exact-match flips.
--=========================================================================================
do
    check(type(ST.migrate_forever_cth_ownership_240) == "function",
        "ownership240 migration: config.lua defines ST.migrate_forever_cth_ownership_240")
    eq(ST.FOREVER_CTH_OWNERSHIP_240_FLAG, "forever_cth_ownership_240",
        "ownership240 migration: the flag is the versioned profile key")
    local OWN_FLAG = ST.FOREVER_CTH_OWNERSHIP_240_FLAG
    local function ownership_profile()
        return {
            WARRIOR = {
                class_tools_hud_show_battle_shout = false,
                show_warrior_shield_block_bar = true,
            },
            SHAMAN = { class_tools_hud_show_lightning_shield = false },
        }
    end

    st.family = "FOREVER"
    local prof = ownership_profile()
    eq(ST.migrate_forever_cth_ownership_240(prof), 4,
        "ownership240 migration: all four exact-match flips land on FOREVER")
    eq(rawget(prof.WARRIOR, "class_tools_hud_show_battle_shout"), nil,
        "ownership240 migration: battle_shout key removed (new true default applies)")
    eq(rawget(prof.SHAMAN, "class_tools_hud_show_lightning_shield"), nil,
        "ownership240 migration: lightning_shield key removed (new true default applies)")
    eq(prof.WARRIOR.class_tools_hud_show_sunder, false,
        "ownership240 migration: sunder written false (nil meant the old Forever default)")
    eq(prof.WARRIOR.show_warrior_shield_block_bar, false,
        "ownership240 migration: shield-block bar flipped false")
    eq(rawget(prof, OWN_FLAG), true, "ownership240 migration: the flag latches")
    eq(ST.migrate_forever_cth_ownership_240(prof), 0, "ownership240 migration: a second run changes nothing")

    -- Player picks survive: saved-true sunder (hand-ticked) and saved-false
    -- shield block are byte-distinct from the old shipped defaults.
    local picks = ownership_profile()
    picks.WARRIOR.class_tools_hud_show_sunder = true
    picks.WARRIOR.show_warrior_shield_block_bar = false
    eq(ST.migrate_forever_cth_ownership_240(picks), 2,
        "ownership240 migration: only the two moved-in keys flip when picks are saved")
    eq(picks.WARRIOR.class_tools_hud_show_sunder, true,
        "ownership240 migration: a deliberate sunder=true pick survives untouched")
    eq(picks.WARRIOR.show_warrior_shield_block_bar, false,
        "ownership240 migration: a deliberate shield-block false stays false")

    local no_rows = {}
    eq(ST.migrate_forever_cth_ownership_240(no_rows), 0, "ownership240 migration: absent class rows migrate nothing")
    eq(rawget(no_rows, "WARRIOR"), nil, "ownership240 migration: an absent WARRIOR row is NOT created")
    eq(rawget(no_rows, "SHAMAN"), nil, "ownership240 migration: an absent SHAMAN row is NOT created")
    check(pcall(ST.migrate_forever_cth_ownership_240, false), "ownership240 migration: a non-table profile does not throw")

    st.family = "ERA"
    local classic = ownership_profile()
    eq(ST.migrate_forever_cth_ownership_240(classic), 0, "ownership240 migration: a classic profile changes nothing")
    eq(classic.WARRIOR.class_tools_hud_show_battle_shout, false, "ownership240 migration: classic false stays false")
    eq(classic.WARRIOR.show_warrior_shield_block_bar, true, "ownership240 migration: classic shield-block stays true")
    eq(rawget(classic, OWN_FLAG), nil, "ownership240 migration: classic runs do not latch the flag")

    -- The chain: set_opts reaches the pass through migrate_sizing_defaults_226.
    st.family = "FOREVER"
    local chained = ownership_profile()
    local n = ST.migrate_sizing_defaults_226(chained)
    check(n >= 4, "ownership240 chain: the sizing pass carries the ownership flips on FOREVER")
    eq(rawget(chained.WARRIOR, "class_tools_hud_show_battle_shout"), nil,
        "ownership240 chain: battle_shout key removed through the chain")
    eq(rawget(chained, OWN_FLAG), true, "ownership240 chain: the ownership flag latched through the chain")
    st.family = nil
end

--=========================================================================================
-- 2.3.3 Righteous Fury ownership restore (operator ruling): the removed
-- long-buff aura row was the only default-visible RF duration on Forever, so
-- Class Tools owns rf on every family (preset true) and a saved Forever false
-- (the old shipped default) is removed once. Pins: the preset default, the
-- exact-match flip, the latch, picks surviving, classic untouched.
--=========================================================================================
do
    check(type(ST.migrate_forever_rf_ownership_233) == "function",
        "rf233 migration: config.lua defines ST.migrate_forever_rf_ownership_233")
    eq(ST.FOREVER_RF_OWNERSHIP_233_FLAG, "forever_rf_ownership_233",
        "rf233 migration: the flag is the versioned profile key")
    eq(ST.PALADIN.defaults.class_tools_hud_show_rf, true,
        "rf233 default: Class Tools shows Righteous Fury on every family")
    local RF_FLAG = ST.FOREVER_RF_OWNERSHIP_233_FLAG

    st.family = "FOREVER"
    local prof = { PALADIN = { class_tools_hud_show_rf = false } }
    eq(ST.migrate_forever_rf_ownership_233(prof), 1,
        "rf233 migration: the old Forever false is flipped")
    eq(rawget(prof.PALADIN, "class_tools_hud_show_rf"), nil,
        "rf233 migration: the key is removed so the true default applies")
    eq(rawget(prof, RF_FLAG), true, "rf233 migration: the flag latches")
    -- A post-migration opt-out must survive: re-save false, rerun, and the
    -- latched flag (not the missing key) is what keeps it. An implementation
    -- that ignored the flag would clear it again here.
    prof.PALADIN.class_tools_hud_show_rf = false
    eq(ST.migrate_forever_rf_ownership_233(prof), 0,
        "rf233 migration: a later opt-out is not migrated again")
    eq(prof.PALADIN.class_tools_hud_show_rf, false,
        "rf233 migration: the player's later false survives")

    local picks = { PALADIN = { class_tools_hud_show_rf = true } }
    eq(ST.migrate_forever_rf_ownership_233(picks), 0,
        "rf233 migration: a saved true matches the new default and is left alone")
    eq(picks.PALADIN.class_tools_hud_show_rf, true, "rf233 migration: the saved true survives")

    local no_rows = {}
    eq(ST.migrate_forever_rf_ownership_233(no_rows), 0, "rf233 migration: absent class rows migrate nothing")
    eq(rawget(no_rows, "PALADIN"), nil, "rf233 migration: an absent PALADIN row is NOT created")
    check(pcall(ST.migrate_forever_rf_ownership_233, false), "rf233 migration: a non-table profile does not throw")

    st.family = "ERA"
    local classic = { PALADIN = { class_tools_hud_show_rf = false } }
    eq(ST.migrate_forever_rf_ownership_233(classic), 0, "rf233 migration: a classic profile changes nothing")
    eq(classic.PALADIN.class_tools_hud_show_rf, false, "rf233 migration: classic false stays false")
    eq(rawget(classic, RF_FLAG), nil, "rf233 migration: classic runs do not latch the flag")

    -- The chain: the sizing pass carries the pass on Forever.
    st.family = "FOREVER"
    local chained = { PALADIN = { class_tools_hud_show_rf = false } }
    ST.migrate_sizing_defaults_226(chained)
    eq(rawget(chained.PALADIN, "class_tools_hud_show_rf"), nil,
        "rf233 chain: the rf key is removed through the sizing pass")
    eq(rawget(chained, RF_FLAG), true, "rf233 chain: the rf flag latched through the chain")
    st.family = nil
end

--=========================================================================================
-- 2.3.1 warrior/rogue ranged strip (operator order 2026-12-17): the ranged
-- hand ships ON at 5 px. Existing profiles flip ONLY the exact old shipped
-- pair (enabled=false AND bar_height=15); hand-set values survive. All
-- families (not Forever-gated), chained from the sizing pass.
--=========================================================================================
do
    check(type(ST.migrate_ranged_strip_240) == "function",
        "ranged240 migration: config.lua defines ST.migrate_ranged_strip_240")
    eq(ST.RANGED_STRIP_240_FLAG, "ranged_strip_240",
        "ranged240 migration: the flag is the versioned profile key")
    local STRIP_FLAG = ST.RANGED_STRIP_240_FLAG
    local function strip_profile()
        return {
            WARRIOR = { ranged = { enabled = false, bar_height = 15 } },
            ROGUE = { ranged = { enabled = false, bar_height = 15 } },
            HUNTER = { ranged = { enabled = true, bar_height = 20 } },
        }
    end

    -- Fresh defaults ship the strip (both classes).
    eq(ST.WARRIOR.defaults.ranged.enabled, true, "ranged240 defaults: warrior ranged ships ON")
    eq(ST.WARRIOR.defaults.ranged.bar_height, 5, "ranged240 defaults: warrior ranged ships at 5 px")
    eq(ST.ROGUE.defaults.ranged.enabled, true, "ranged240 defaults: rogue ranged ships ON")
    eq(ST.ROGUE.defaults.ranged.bar_height, 5, "ranged240 defaults: rogue ranged ships at 5 px")

    local prof = strip_profile()
    eq(ST.migrate_ranged_strip_240(prof), 2,
        "ranged240 migration: both exact old-default pairs flip")
    eq(prof.WARRIOR.ranged.enabled, true, "ranged240 migration: warrior strip enabled")
    eq(prof.WARRIOR.ranged.bar_height, 5, "ranged240 migration: warrior strip at 5 px")
    eq(prof.ROGUE.ranged.enabled, true, "ranged240 migration: rogue strip enabled")
    eq(prof.ROGUE.ranged.bar_height, 5, "ranged240 migration: rogue strip at 5 px")
    eq(prof.HUNTER.ranged.bar_height, 20, "ranged240 migration: hunter ranged untouched")
    eq(rawget(prof, STRIP_FLAG), true, "ranged240 migration: the flag latches")
    eq(ST.migrate_ranged_strip_240(prof), 0, "ranged240 migration: a second run changes nothing")

    -- Player picks survive: enabled=true at any height, or off at a custom height.
    local picks = strip_profile()
    picks.WARRIOR.ranged.enabled = true
    picks.WARRIOR.ranged.bar_height = 12
    picks.ROGUE.ranged.bar_height = 9
    eq(ST.migrate_ranged_strip_240(picks), 0,
        "ranged240 migration: hand-set pairs never flip")
    eq(picks.WARRIOR.ranged.bar_height, 12, "ranged240 migration: custom warrior height survives")
    eq(picks.ROGUE.ranged.enabled, false, "ranged240 migration: deliberate off at custom height survives")

    local no_rows = {}
    eq(ST.migrate_ranged_strip_240(no_rows), 0, "ranged240 migration: absent class rows migrate nothing")
    eq(rawget(no_rows, "WARRIOR"), nil, "ranged240 migration: an absent WARRIOR row is NOT created")
    check(pcall(ST.migrate_ranged_strip_240, false), "ranged240 migration: a non-table profile does not throw")

    -- The chain: the sizing pass carries it on every family.
    local chained = strip_profile()
    local n = ST.migrate_sizing_defaults_226(chained)
    check(n >= 2, "ranged240 chain: the sizing pass carries the strip flips")
    eq(chained.ROGUE.ranged.bar_height, 5, "ranged240 chain: rogue strip flipped through the chain")
    eq(rawget(chained, STRIP_FLAG), true, "ranged240 chain: the strip flag latched through the chain")
end

--=========================================================================================
-- 2.3.2 review fix: warrior/rogue ranged font_size -> text_size carry-over.
-- The presets shipped font_size=10 (a key nothing reads; bars.lua reads
-- text_size). Existing profiles keep font_size=10 and must gain text_size=10
-- once; a player-saved text_size is never overwritten.
--=========================================================================================
do
    check(type(ST.migrate_ranged_font_size_232) == "function",
        "font232 migration: config.lua defines ST.migrate_ranged_font_size_232")
    eq(ST.RANGED_FONT_SIZE_232_FLAG, "ranged_font_size_232",
        "font232 migration: the flag is the versioned profile key")
    local FONT_FLAG = ST.RANGED_FONT_SIZE_232_FLAG
    local function font_profile()
        return {
            WARRIOR = { ranged = { font_size = 10 } },
            ROGUE = { ranged = { font_size = 10 } },
            HUNTER = { ranged = { font_size = 10 } },
        }
    end
    local prof = font_profile()
    eq(ST.migrate_ranged_font_size_232(prof), 2,
        "font232 migration: warrior+rogue exact font_size=10 carries to text_size")
    eq(prof.WARRIOR.ranged.text_size, 10, "font232 migration: warrior gained text_size=10")
    eq(prof.ROGUE.ranged.text_size, 10, "font232 migration: rogue gained text_size=10")
    eq(prof.HUNTER.ranged.text_size, nil, "font232 migration: hunter untouched (no ranged preset bug)")
    eq(rawget(prof, FONT_FLAG), true, "font232 migration: the flag latches")
    eq(ST.migrate_ranged_font_size_232(prof), 0, "font232 migration: a second run changes nothing")

    local picks = font_profile()
    picks.WARRIOR.ranged.text_size = 12
    picks.ROGUE.ranged.font_size = 13
    eq(ST.migrate_ranged_font_size_232(picks), 0,
        "font232 migration: a saved text_size / non-10 font_size never flips")
    eq(picks.WARRIOR.ranged.text_size, 12, "font232 migration: player text_size survives")

    local chained = font_profile()
    local n = ST.migrate_sizing_defaults_226(chained)
    check(n >= 2, "font232 chain: the sizing pass carries the carry-over")
    eq(chained.WARRIOR.ranged.text_size, 10, "font232 chain: warrior text_size written through the chain")
    eq(rawget(chained, FONT_FLAG), true, "font232 chain: the flag latched through the chain")
end


--=========================================================================================
-- 2026-12-13 cleanup lane: dead preset keys stay absent
--=========================================================================================
-- bench/buildout228_cleanup_2026-12-13.md: zero-consumer shipped defaults
-- removed from config_presets.lua (grep-proven: no reader in product,
-- dashboard, options or tests incl. dynamic-key construction). These pins
-- fail the moment any of them is re-shipped. The two dead GCD sibling keys
-- (gcd_marker_offset_scale_factor / gcd_marker_fixed_offset) shipped in
-- config.lua's profile defaults and were removed there in the follow-up
-- (2026-12-13, config.lua authorized); gcd_marker_offset_mode is LIVE
-- (main.lua get_gcd_marker_time_offset_seconds) and stays shipped.
check(ST.class_defaults.bar_movement_mode == nil,
    "cleanup228: class_defaults ships no bar_movement_mode (dead key)")
check(ST.bar_defaults.show_range_finder == nil,
    "cleanup228: bar_defaults ships no show_range_finder (dead key)")
check(ST.ROGUE.defaults.ranged.show_range_finder == nil,
    "cleanup228: ROGUE ranged hand ships no show_range_finder override (dead key)")
check(ST.WARRIOR.defaults.ranged.show_range_finder == nil,
    "cleanup228: WARRIOR ranged hand ships no show_range_finder override (dead key)")
check(ST.HUNTER.defaults.ranged.force_show_in_combat == nil,
    "cleanup228: HUNTER ranged hand ships no force_show_in_combat (dead key)")
for _, token in ipairs({ "MAGE", "PRIEST", "WARLOCK" }) do
    check(ST[token].defaults.ranged.bar_x_offset == nil,
        "cleanup228: " .. token .. " ranged hand ships no bar_x_offset (dead key)")
end
check(rawget(ST.defaults.profile, "gcd_marker_offset_scale_factor") == nil,
    "cleanup228-followup: profile defaults ship no gcd_marker_offset_scale_factor (dead key)")
check(rawget(ST.defaults.profile, "gcd_marker_fixed_offset") == nil,
    "cleanup228-followup: profile defaults ship no gcd_marker_fixed_offset (dead key)")
eq(ST.defaults.profile.gcd_marker_offset_mode, "None",
    "cleanup228-followup: the live gcd_marker_offset_mode default stays shipped")

print(string.format("%d checks, %d failed", checks, failures))
if failures > 0 then os.exit(1) end
os.exit(0)
