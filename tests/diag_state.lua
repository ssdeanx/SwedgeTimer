-- tests/diag_state.lua: offline tests for diag.lua (the print-only diagnostic report).
--
-- diag.lua is pure (no WoW API, no frames), so it is loaded into a plain sandbox and
-- exercised directly. This suite pins:
--   * it never throws: nil/garbage self, empty namespace, missing LibStub, absent or
--     throwing printers, hostile metatables - and it always emits at least the login line;
--   * "?" for every unknown (family, iface, version, engine, lrc, lcd, ldb, flags, guide
--     profile);
--   * the fields of the one-line login form and of the verbose extra lines, exactly;
--   * the fixed output cap and the numeric fallback when MAX_LINES is junk;
--   * the secrets line: api=no without C_Secrets (and for a non-table C_Secrets), api=yes
--     with the six restriction probes rendered true/false/?, including a throwing probe
--     and a hostile C_Secrets metatable;
--   * the ticks line: "?" sites in a default OFF session, the per-site counts and the
--     seconds attribution after wrap_onupdate ran with the profile gate on, the on=yes/no
--     marker, and a junk tick_sites never throwing;
--   * the per-hand BAR STATE section (2026-10-28): one line per hand the class owns (the
--     addon's class_hands read, with the three-hand fallback when it is unreadable), every
--     field of a fully populated hand exactly, the offhand/ranged lines, the hunter queue
--     flags on the mainhand line only, a hidden/dimmed/unticked/stalled hand, a hostile or
--     partial frame degrading to "?", and the section's cap behaviour;
--   * wrap_onupdate: the disabled gate returns the original function object untouched
--     (flat-zero overhead), the enabled gate counts per hand, passes elapsed through,
--     sums st.api.get_time attribution, and degrades when the clock is absent;
--   * family rendering for all eight compat families and the three swing-engine modes;
--   * the guide summary for all six provider classes (on/off/none/?) and the provider
--     count;
--   * the ids section: UNRESOLVED without an api, resolved name/icon/cast/known with a
--     stub api, throwing/partial probes degrade, and cap truncation with a +N count line;
--   * the error ring: record/install/chaining/restore never throw, the ring is bounded,
--     the verbose report prints newest-last and truncates inside MAX_LINES, login stays
--     one line, and the two empty states are distinguishable (F1: "nothing threw" with
--     the handler installed vs "nothing was watched" without it);
--   * the printer fallback (F3): an absent or shadowed global print hands the report to
--     the addon's chat printer and announces the switch once;
--   * static wiring: main.lua's init report call, the /st diag route, the OnUpdate hook
--     line's st.diag.wrap_onupdate gate, the engine tokens, addon_version exposure,
--     init_deadline_fired, diag.lua's purity, and its TOC placement.
-- Run from the repo root: lua5.1 tests/diag_state.lua  (any cwd works).

local script_dir = (arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = script_dir .. "/../"

local checks, failures = 0, 0
local function check(cond, label)
    checks = checks + 1
    if not cond then
        failures = failures + 1
        print("FAIL  " .. label)
    end
end
local function eq(got, want, label)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end
local function contains(text, needle, label)
    check(type(text) == "string" and text:find(needle, 1, true) ~= nil,
        label .. "  (expected '" .. tostring(needle) .. "' in '" .. tostring(text) .. "')")
end
local function read(path)
    local f = assert(io.open(ROOT .. path, "r"))
    local text = f:read("*a")
    f:close()
    return text
end

--=========================================================================================
-- Sandbox
--=========================================================================================
local captured = {}

local function capture_line(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[#parts + 1] = tostring(select(i, ...))
    end
    captured[#captured + 1] = table.concat(parts, "\t")
end

-- A copy of the global environment with env._G = env, so a probe that nils a global cannot
-- leak into the harness and vice versa.
local function make_env()
    local env = {}
    for k, v in pairs(_G) do
        env[k] = v
    end
    env._G = env
    return env
end

-- Loads diag.lua into a fresh sandbox.
-- opts.print: print replacement; nil = the line-capture function, false = no printer.
-- opts.libstub: LibStub replacement; nil = no LibStub global at all.
-- opts.st: namespace table to load into (default: a fresh table).
local function load_diag(opts)
    opts = opts or {}
    local env = make_env()
    if opts.print == nil then
        env.print = capture_line
    else
        env.print = opts.print
    end
    if opts.libstub ~= nil then
        env.LibStub = opts.libstub
    end
    local st = opts.st or {}
    local chunk = assert(loadfile(ROOT .. "diag.lua"))
    setfenv(chunk, env)
    chunk("SwedgeTimer", st)
    return st, env
end

-- Runs report and returns (ok, err); `captured` holds the printed lines afterwards.
local function run_report(st, self, verbose)
    captured = {}
    return pcall(st.diag.report, self, verbose)
end

--=========================================================================================
-- Fixtures
--=========================================================================================
local function provider()
    return { gather = function() end, evaluate = function() end }
end

local function healthy_self()
    return {
        addon_version = "9.9.9",
        swing_engine = "vendored-lib",
        stl_ready = true,
        llm_ready = false,
        lrc_ready = true,
        lrc_unavailable = false,
        init_deadline_fired = false,
        interfaces_are_initialised = true,
        db = {
            profile = {
                PALADIN = { nextaction_enabled = true },
                WARRIOR = { nextaction_enabled = false },
                DRUID = { nextaction_enabled = true },
                SHAMAN = { nextaction_enabled = false },
                HUNTER = {},
                ROGUE = {},
            },
        },
        PALADIN = { guide = provider() },
        WARRIOR = { guide = provider() },
        DRUID = { guide = provider() },
        SHAMAN = { guide = provider() },
        HUNTER = { guide = provider() },
        ROGUE = { guide = provider() },
    }
end

local function healthy_st()
    return {
        family = "WRATH",
        interface_number = 38002,
        practice_ui = {},
        hud = {},
        rotation_text = {},
        designmode = {},
        ldb = { obj = {} },
    }
end

local HEALTHY_LINE = table.concat({
    "SwedgeTimer diag: family=WRATH iface=38002 version=9.9.9 engine=vendored-lib",
    "lrc=ready/lrc3:n/a lcd=absent ldb=object",
    "guides=PALADIN:on WARRIOR:off DRUID:on SHAMAN:off HUNTER:on ROGUE:on",
}, " ")

--=========================================================================================
-- 1. Module shape and idempotent load
--=========================================================================================
do
    local st = load_diag()
    check(type(st.diag) == "table", "diag.lua defines st.diag")
    check(type(st.diag.report) == "function", "st.diag.report is a function")
    check(type(st.diag.MAX_LINES) == "number" and st.diag.MAX_LINES >= 3,
        "diag.MAX_LINES is a number of at least 3 lines")
    check(st.diag.sink == nil, "no test sink is installed by default (production uses print)")
    local again = load_diag({ st = st })
    check(again.diag == st.diag, "loading diag.lua twice keeps the same st.diag table")
end

--=========================================================================================
-- 2. The healthy login form: one line, exact fields
--=========================================================================================
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self = healthy_self()
    local ok = run_report(st, self, false)
    check(ok, "report(self) does not throw on a fully populated state")
    eq(#captured, 1, "the login form prints exactly one line")
    eq(captured[1], HEALTHY_LINE, "the login line matches the exact expected field list")
    contains(captured[1], "SwedgeTimer diag:", "the report is prefixed for chat identification")
end

--=========================================================================================
-- 3. Never throws; "?" for unknowns
--=========================================================================================
do
    local st = load_diag()
    local ok = run_report(st, nil, false)
    check(ok, "report(nil) does not throw")
    eq(#captured, 1, "report(nil) still prints the login line")
    contains(captured[1], "family=?", "empty state: family renders ?")
    contains(captured[1], "iface=?", "empty state: interface renders ?")
    contains(captured[1], "version=?", "empty state: version renders ?")
    contains(captured[1], "engine=?", "empty state: engine renders ?")
    contains(captured[1], "lrc=?", "empty state: LibRangeCheck renders ?")
    contains(captured[1], "lcd=?", "empty state: LibClassicDurations renders ?")
    contains(captured[1], "ldb=?", "empty state: LibDataBroker renders ?")
    for _, class in ipairs({ "PALADIN", "WARRIOR", "DRUID", "SHAMAN", "HUNTER", "ROGUE" }) do
        contains(captured[1], class .. ":none", "empty state: " .. class .. " has no provider")
    end

    check(run_report(st, false, false), "report(false) does not throw")
    check(run_report(st, "garbage", false), "report('garbage') does not throw")
    check(run_report(st, 0, false), "report(0) does not throw")
    check(run_report(st, {}, true), "report({}) verbose does not throw")
end

do
    local st = load_diag()
    local self = {
        addon_version = function() end,
        swing_engine = {},
        db = "junk",
        PALADIN = { guide = provider() },
    }
    check(run_report(st, self, false), "report with garbage field types does not throw")
    contains(captured[1], "version=?", "a function version renders ?")
    contains(captured[1], "engine=?", "a table engine renders ?")
    contains(captured[1], "PALADIN:?", "a provider with an unreadable profile renders ?")

    local module = {
        PALADIN = { guide = { gather = function() end } }, -- evaluate missing
        db = { profile = { PALADIN = {} } },
    }
    check(run_report(st, module, false), "report with an incomplete provider does not throw")
    contains(captured[1], "PALADIN:none", "a provider without evaluate() counts as none")

    local st2 = load_diag()
    st2.family = {}
    st2.interface_number = function() end
    check(run_report(st2, {}, false), "report with garbage namespace fields does not throw")
    contains(captured[1], "family=?", "a table family renders ?")
    contains(captured[1], "iface=?", "a function interface renders ?")
end

--=========================================================================================
-- 4. Read-only: a strict metatable must never see a method call
--=========================================================================================
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self = setmetatable(healthy_self(), {
        __index = function() error("diag must never call a self method") end,
    })
    local ok = run_report(st, self, false)
    check(ok, "report against a strict self does not throw")
    eq(captured[1], HEALTHY_LINE, "strict self: no method call was attempted (exact line)")
end

--=========================================================================================
-- 5. Printer robustness
--=========================================================================================
do
    local st = load_diag({ print = false })
    check(run_report(st, healthy_self(), false), "an absent print global does not throw")
    check(run_report(st, healthy_self(), true), "an absent print global: verbose does not throw")

    -- F3 (deep audit 2026-10-19): the global print was the report's only output path,
    -- so a client (or another addon) that removed it made the whole report vanish
    -- silently. The fallback is the addon's own chat printer, and the switch is
    -- announced once.
    local chat = {}
    local st_fb = load_diag({ print = false, st = healthy_st(), libstub = function() return nil end })
    st_fb.utils = {
        print_msg = function(msg) chat[#chat + 1] = tostring(msg) end,
    }
    check(run_report(st_fb, healthy_self(), false), "F3: a report without a global print does not throw")
    check(#chat > 0, "F3: the report falls back to the addon's chat printer")
    contains(chat[1], "the global print is unavailable",
        "F3: the fallback announces that it took over")
    eq(#chat, 2, "F3: the fallback announces the switch once, then prints the line")
    contains(chat[2], HEALTHY_LINE, "F3: the fallback prints the whole report line")
    check(run_report(st_fb, healthy_self(), false), "F3: a second report without a global print does not throw")
    eq(#chat, 3, "F3: the fallback is announced only once per session")

    -- A broken (non-function) print is the same case: the fallback takes over.
    local chat2 = {}
    local st_brk = load_diag({ print = "not a function", st = healthy_st(), libstub = function() return nil end })
    st_brk.utils = {
        print_msg = function(msg) chat2[#chat2 + 1] = tostring(msg) end,
    }
    check(run_report(st_brk, healthy_self(), false), "F3: a non-function print does not throw")
    check(#chat2 > 0, "F3: a shadowed print falls back to the chat printer too")

    -- No fallback available at all: degrade to silence, never to an error.
    local st_none = load_diag({ print = false, st = healthy_st(), libstub = function() return nil end })
    check(run_report(st_none, healthy_self(), false),
        "F3: with neither print nor a chat printer the report degrades to silence")

    st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st.diag.sink = function() error("broken sink") end
    check(run_report(st, healthy_self(), false), "a throwing sink does not throw")

    st.diag.sink = function(text) captured[#captured + 1] = "sink:" .. text end
    local ok = run_report(st, healthy_self(), false)
    check(ok and captured[1] == "sink:" .. HEALTHY_LINE,
        "the sink hook receives the login line when installed")
end

--=========================================================================================
-- 6. Families (all eight compat families) and the three swing-engine modes
--=========================================================================================
do
    local families = { "ERA", "TBC", "WRATH", "CATA", "MISTS", "RETAIL", "FOREVER", "UNKNOWN" }
    for i = 1, #families do
        local st = load_diag()
        st.family = families[i]
        check(run_report(st, {}, false), "family " .. families[i] .. ": report does not throw")
        contains(captured[1], "family=" .. families[i], "family " .. families[i] .. " renders")
    end

    local engines = { "vendored-lib", "forever-source", "inert-standin" }
    for i = 1, #engines do
        local st = load_diag()
        check(run_report(st, { swing_engine = engines[i] }, false),
            "engine " .. engines[i] .. ": report does not throw")
        contains(captured[1], "engine=" .. engines[i], "engine " .. engines[i] .. " renders")
    end
end

--=========================================================================================
-- 7. LibRangeCheck / LibClassicDurations / LibDataBroker states
--=========================================================================================
do
    local st = load_diag()
    check(run_report(st, { lrc_ready = true, lrc_unavailable = false }, false),
        "lrc ready: no throw")
    contains(captured[1], "lrc=ready", "lrc_ready without the deadline renders ready")
    check(run_report(st, { lrc_ready = true, lrc_unavailable = true }, false),
        "lrc fallback: no throw")
    contains(captured[1], "lrc=fallback", "the deadline fallback renders fallback")
    check(run_report(st, { lrc_ready = false, lrc_unavailable = false }, false),
        "lrc pending: no throw")
    contains(captured[1], "lrc=?", "a pending LibRangeCheck renders ?")

    st = load_diag({ libstub = function(major)
        if major == "LibClassicDurations" then
            return {}
        end
        return nil
    end })
    check(run_report(st, {}, false), "lcd present: no throw")
    contains(captured[1], "lcd=present", "a registered LibClassicDurations renders present")

    st = load_diag({ libstub = function() return nil end })
    check(run_report(st, {}, false), "lcd absent: no throw")
    contains(captured[1], "lcd=absent", "an unregistered LibClassicDurations renders absent")

    st = load_diag({ libstub = function() error("LibStub exploded") end })
    check(run_report(st, {}, false), "lcd erroring LibStub: no throw")
    contains(captured[1], "lcd=?", "a throwing LibStub renders ?")

    st = load_diag()
    st.ldb = { obj = {} }
    check(run_report(st, {}, false), "ldb object: no throw")
    contains(captured[1], "ldb=object", "a created LibDataBroker object renders object")
    st.ldb = { init_attempted = true }
    check(run_report(st, {}, false), "ldb absent: no throw")
    contains(captured[1], "ldb=absent", "a failed creation attempt renders absent")
    st.ldb = {}
    check(run_report(st, {}, false), "ldb pending: no throw")
    contains(captured[1], "ldb=pending", "an un-attempted lazy init renders pending")
    st.ldb = nil
    check(run_report(st, {}, false), "ldb missing module: no throw")
    contains(captured[1], "ldb=?", "a missing ldb module renders ?")
end

--=========================================================================================
-- 8. Guides: per-class on/off/none/? and the provider count
--=========================================================================================
do
    local st = load_diag()
    local self = healthy_self()
    check(run_report(st, self, false), "healthy guides: no throw")
    contains(captured[1], "guides=PALADIN:on WARRIOR:off DRUID:on SHAMAN:off HUNTER:on ROGUE:on",
        "all six guide states render in provider order")
    local expected = {
        PALADIN = "on", WARRIOR = "off", DRUID = "on", SHAMAN = "off", HUNTER = "on",
        ROGUE = "on",
    }
    for class, state in pairs(expected) do
        contains(captured[1], class .. ":" .. state, class .. " renders " .. state)
    end

    -- A class whose module did not load its provider.
    self = healthy_self()
    self.SHAMAN = {}
    check(run_report(st, self, true), "missing provider: no throw")
    contains(captured[1], "SHAMAN:none", "a missing provider renders none")
    contains(captured[3], "providers=5/6", "the provider count drops with a missing provider")

    -- ROGUE absent degrades the same way: none in the guide summary, count 5/6.
    self = healthy_self()
    self.ROGUE = {}
    check(run_report(st, self, true), "rogue missing provider: no throw")
    contains(captured[1], "ROGUE:none", "a missing ROGUE provider renders none")
    contains(captured[3], "providers=5/6", "the provider count drops with ROGUE absent")

    -- A provider present, but no profile table for it.
    self = healthy_self()
    self.db.profile.WARRIOR = nil
    check(run_report(st, self, false), "missing profile: no throw")
    contains(captured[1], "WARRIOR:?", "a provider without a readable profile renders ?")

    -- nextaction_enabled = nil counts as on (nextaction_ui's ~= false gate).
    self = healthy_self()
    self.db.profile.HUNTER = { nextaction_enabled = nil }
    check(run_report(st, self, false), "nil nextaction_enabled: no throw")
    contains(captured[1], "HUNTER:on", "nil nextaction_enabled counts as on")

    -- No providers at all.
    check(run_report(st, {}, true), "no providers: no throw")
    contains(captured[3], "providers=0/6", "the provider count is 0/6 with no class modules")
end

--=========================================================================================
-- 9. Verbose form: the extra lines and the cap
--=========================================================================================
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self = healthy_self()

    check(run_report(st, self, false), "non-verbose: no throw")
    local login_line = captured[1]
    eq(#captured, 1, "non-verbose: exactly one line")

    check(run_report(st, self, true), "verbose: no throw")
    -- 5 base lines + 3 BAR STATE lines (the three-hand fallback: this fixture has no
    -- class_hands) + 1 power line + 1 quarantine line + 1 gcd line + 5 2.2.8 lines
    -- (hud/auras/combo/utility/migration) + 67 ids + 1 errors-none. The runtime
    -- counters line is NOT built here (R1): main.lua's ST:build_runtime_diag_lines is
    -- its single producer, so the pane cannot double-print it. The per-hand section
    -- was added 2026-10-28; the power and quarantine lines by the publish-audit P4
    -- pass; the gcd line in pass 2; the 2.2.8 sections with the single-source
    -- collect_lines builder; the diag-expansion P1 core-health sections (drv/pbq/
    -- libs/trap) after them, then the diag-expansion P2 sections (guide2/class/cth2/
    -- stance/castbar/alerts/ench/profile = 8 lines; worst case
    -- 5+3+1+1+1+1+5+4+8+67+9 = 104 <= 112).
    eq(#captured, 96,
        "verbose: exactly 96 lines (5 base + 3 bars + 1 power + 1 quarantine + 1 gcd + 5 new + 4 P1 core + 8 P2 + 67 ids + 1 errors-none)")
    eq(captured[1], login_line, "verbose: line 1 is the same login line")
    eq(captured[2],
        "SwedgeTimer diag: flags stl_ready=true llm_ready=false lrc_ready=true "
        .. "lrc_unavailable=false deadline=no init=yes wire=none rngcache=0 tgtchg=0 rgx=?",
        "verbose line 2 is the exact readiness-flag line")
    eq(captured[3],
        "SwedgeTimer diag: modules practice=yes hud=yes rotation=yes design=yes providers=6/6",
        "verbose line 3 is the exact module/provider line")
    eq(captured[4],
        "SwedgeTimer diag: ticks on=no mainhand=? offhand=? ranged=? cpu=?",
        "verbose line 4 is the exact ticks line (default OFF session: no counters installed)")
    eq(captured[5],
        "SwedgeTimer diag: secrets api=no",
        "verbose line 5 is the exact secrets line (no C_Secrets in this sandbox)")
    contains(captured[6], "SwedgeTimer diag: bar mainhand", "verbose line 6 opens the bar section")
    contains(captured[8], "SwedgeTimer diag: bar ranged", "the bar section covers the three hands")
    contains(captured[9], "SwedgeTimer diag: power ", "the power line follows the bar section")
    contains(captured[10], "SwedgeTimer diag: quarantine ",
        "the quarantine line follows the power line")
    contains(captured[11], "SwedgeTimer diag: gcd ", "the gcd line follows the quarantine line")
    contains(captured[12], "SwedgeTimer diag: hud ", "verbose line 12 opens the 2.2.8 sections (hud; runtime moved to main's builder, R1)")
    contains(captured[17], "SwedgeTimer diag: drv ", "verbose line 17 opens the P1 core-health sections (drv)")
    contains(captured[29], "SwedgeTimer diag: ids ", "verbose line 29 opens the ids section (P2 sections inserted 8 lines before it)")
    contains(captured[95], "SwedgeTimer diag: ids 60052", "verbose: last wanted id (60052) renders")
    eq(captured[96], "SwedgeTimer diag: errors not observed total=0 dropped=0 attempted=no install_ok=? (no error handler installed)",
        "verbose line 96 reports that no error handler was installed (F1; P2 install tokens ride along)")

    -- The swing WIRE counters: the engine-to-handler receipts. This is the link that
    -- separates "the engine was selected but never delivered a cycle" (the frozen-bar
    -- fault) from "it delivered and the tick is not painting" - a bar line alone cannot
    -- tell them apart. `none` until the first receipt; then one START/UPDATE/STOP triple
    -- per hand, with 0 for a hand that has not ticked yet.
    do
        local wire_self = healthy_self()
        wire_self.swing_wire_counts = {
            mainhand = { start = 3, update = 12, stop = 3 },
            ranged = { start = 1, update = 4, stop = 1 },
        }
        check(run_report(st, wire_self, true), "wire counts: verbose does not throw")
        contains(captured[2], "wire=mh:3/12/3,oh:0/0/0,r:1/4/1",
            "wire counts: every hand reports its START/UPDATE/STOP receipts")
        wire_self.swing_wire_counts = { mainhand = { start = 0, update = 0, stop = 0 } }
        run_report(st, wire_self, true)
        contains(captured[2], "wire=mh:0/0/0,oh:0/0/0,r:0/0/0",
            "wire counts: a zeroed counter renders as zero, never as unknown")
    end

    self = healthy_self()
    self.init_deadline_fired = true
    check(run_report(st, self, true), "verbose with the deadline fired: no throw")
    contains(captured[2], "deadline=fired", "the fired init deadline is reported")

    check(run_report(st, {}, true), "verbose over an empty state: no throw")
    eq(#captured, 96, "verbose over an empty state still prints 96 lines")
    contains(captured[2], "stl_ready=? llm_ready=? lrc_ready=? lrc_unavailable=?",
        "unset readiness flags render ?")
    contains(captured[2], "deadline=no init=no", "empty state: deadline/init render no")

    local empty_st = load_diag()
    run_report(empty_st, {}, true)
    contains(captured[3], "practice=no hud=no rotation=no design=no",
        "unloaded UI modules render no")
    contains(captured[3], "providers=0/6", "an empty namespace has no providers")

    -- The hard cap: the report must never exceed MAX_LINES, and MAX_LINES must fall back
    -- to a safe default when it is not a number.
    st.diag.MAX_LINES = 1
    check(run_report(st, healthy_self(), true), "capped verbose: no throw")
    eq(#captured, 1, "MAX_LINES = 1 caps the verbose report at one line")
    st.diag.MAX_LINES = 2
    run_report(st, healthy_self(), true)
    eq(#captured, 2, "MAX_LINES = 2 caps the verbose report at two lines")
    st.diag.MAX_LINES = 6
    run_report(st, healthy_self(), true)
    eq(#captured, 6, "MAX_LINES = 6 truncates the first section with an explicit +N count line")
    -- At cap 6 the five base lines leave one line, which the bar section owns: it prints
    -- its +N count line instead of a silent cut ("never a silent cut", diag.lua's rule).
    contains(captured[6], "+3 more (cap 6)", "the bar section carries the remaining count")
    st.diag.MAX_LINES = "junk"
    run_report(st, healthy_self(), true)
    eq(#captured, 96, "a non-numeric MAX_LINES falls back to the default cap")
    st.diag.MAX_LINES = 104
end

--=========================================================================================
-- 10. The secrets line: C_Secrets absent, present, and hostile
--=========================================================================================
do
    -- Absent (every classic client, and the offline harness): api=no, no probes touched.
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(run_report(st, healthy_self(), true), "no C_Secrets: verbose does not throw")
    eq(#captured, 96, "no C_Secrets: verbose still prints 96 lines")
    eq(captured[5], "SwedgeTimer diag: secrets api=no",
        "no C_Secrets: the secrets line reports api=no")

    -- Present: readable booleans render true/false; a throwing probe, a non-boolean
    -- probe and a missing probe all render ?.
    local st2, env2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    env2.C_Secrets = {
        HasSecretRestrictions = function() return true end,
        ShouldCooldownsBeSecret = function() return false end,
        ShouldAurasBeSecret = function() error("probe exploded") end,
        ShouldUnitPowerBeSecret = function(unit) return unit == "player" end,
        ShouldUnitStatsBeSecret = function() return "junk" end,
        -- ShouldUnitSpellCastingBeSecret missing on purpose.
    }
    check(run_report(st2, healthy_self(), true), "C_Secrets present: verbose does not throw")
    eq(captured[5],
        "SwedgeTimer diag: secrets api=yes restrictions=true cd=false aura=? power=true stats=? cast=?",
        "the secrets line renders api=yes and every predicate (readable/missing/throwing)")

    -- Non-table C_Secrets (a broken global) must degrade to api=no, never error.
    local st3, env3 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    env3.C_Secrets = "junk"
    check(run_report(st3, healthy_self(), true), "non-table C_Secrets: verbose does not throw")
    eq(captured[5], "SwedgeTimer diag: secrets api=no",
        "a non-table C_Secrets renders api=no")

    -- A hostile C_Secrets whose probe access throws: every probe renders ?.
    local st4, env4 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    env4.C_Secrets = setmetatable({}, {
        __index = function() error("hostile C_Secrets") end,
    })
    check(run_report(st4, healthy_self(), true), "hostile C_Secrets: verbose does not throw")
    eq(captured[5],
        "SwedgeTimer diag: secrets api=yes restrictions=? cd=? aura=? power=? stats=? cast=?",
        "a hostile C_Secrets renders ? for every probe")
end

--=========================================================================================
-- 11. Per-tick counters: wrap_onupdate and the ticks line
--=========================================================================================
do
    local original = function(elapsed) end

    -- Disabled gate: every non-true value (nil default, false, junk) installs the original
    -- function object untouched - the hook is byte-identical and adds zero per-tick cost.
    local st = load_diag()
    check(st.diag.wrap_onupdate({}, "mainhand", original) == original,
        "wrap_onupdate without a profile gate returns the original function")
    check(st.diag.wrap_onupdate({ db = { profile = {} } }, "mainhand", original) == original,
        "wrap_onupdate with an unset gate returns the original function")
    check(st.diag.wrap_onupdate(
            { db = { profile = { diag_tick_counters = false } } }, "mainhand", original) == original,
        "wrap_onupdate with the gate false returns the original function")
    check(st.diag.wrap_onupdate(
            { db = { profile = { diag_tick_counters = "yes" } } }, "mainhand", original) == original,
        "wrap_onupdate with a non-boolean gate returns the original function")
    check(st.diag.wrap_onupdate({}, "mainhand", nil) == nil,
        "wrap_onupdate passes through a missing original")
    eq(next(st.diag.tick_sites), nil, "a default OFF session never records a tick site")
    check(run_report(st, {}, true), "verbose over an OFF session: no throw")
    eq(captured[4], "SwedgeTimer diag: ticks on=no mainhand=? offhand=? ranged=? cpu=?",
        "the OFF ticks line renders ? per site and ? cpu")
end

do
    -- Enabled gate: the wrapper counts per hand, forwards elapsed, and measures seconds
    -- through the injected st.api clock.
    local st = load_diag()
    local ran = {}
    local original = function(elapsed) ran[#ran + 1] = elapsed end
    local now = 100.0
    st.api = { get_time = function() now = now + 0.001; return now end }
    local self = { db = { profile = { diag_tick_counters = true } } }
    local mainhand = st.diag.wrap_onupdate(self, "mainhand", original)
    check(type(mainhand) == "function" and mainhand ~= original,
        "wrap_onupdate with the gate true installs a counting wrapper")
    mainhand(0.016)
    mainhand(0.017)
    mainhand(0.018)
    local offhand_local = st.diag.wrap_onupdate(self, "offhand", original)
    offhand_local(0.019)
    eq(ran[1], 0.016, "the wrapper forwards the elapsed argument to the original")
    eq(#ran, 4, "the original ran exactly once per wrapped tick")
    eq(st.diag.tick_sites.mainhand.ticks, 3,
        "the mainhand counter counts every wrapped tick")
    eq(st.diag.tick_sites.offhand.ticks, 1, "the offhand counter counts separately")
    check(type(st.diag.tick_sites.mainhand.seconds) == "number"
        and math.abs(st.diag.tick_sites.mainhand.seconds - 0.003) < 1e-9,
        "the measured seconds accumulate across the wrapped ticks")
    check(st.diag.tick_sites.ranged == nil,
        "an unwrapped hand has no tick site")

    -- The ticks line: stable labels, per-site counts, unknown hands as ?, seconds summed.
    run_report(st, self, true)
    eq(captured[4], "SwedgeTimer diag: ticks on=yes mainhand=3 offhand=1 ranged=? cpu=0.00s",
        "the ON ticks line renders the counts and the summed seconds at two decimals")
    eq(st.diag.tick_sites.mainhand.ticks, 3,
        "the report is print-only: reading it never advances a counter")
end

do
    -- Degraded attribution: no st.api clock - ticks keep counting, seconds stay unknown.
    local st = load_diag()
    local original = function() end
    local self = { db = { profile = { diag_tick_counters = true } } }
    local wrapper = st.diag.wrap_onupdate(self, "ranged", original)
    wrapper(nil)
    wrapper(nil)
    eq(st.diag.tick_sites.ranged.ticks, 2, "the counter runs without a clock")
    check(st.diag.tick_sites.ranged.seconds == nil,
        "an unmeasured clock leaves the seconds unknown, not zero")
    run_report(st, self, true)
    eq(captured[4], "SwedgeTimer diag: ticks on=yes mainhand=? offhand=? ranged=2 cpu=?",
        "without a clock the seconds render ? instead of a fake zero")
end

do
    -- Never throws: junk module state degrades to "?" rather than erroring.
    local st = load_diag()
    st.diag.tick_sites = "junk"
    check(run_report(st, {}, true), "a junk tick_sites table: verbose does not throw")
    contains(captured[4], "ticks on=no mainhand=?", "a junk tick_sites renders the ? line")
    st.diag.tick_sites = setmetatable({}, { __index = function() error("hostile") end })
    check(run_report(st, {}, true), "a hostile tick_sites metatable: verbose does not throw")
    contains(captured[4], "mainhand=?", "a hostile tick_sites renders ? per site")
end

--=========================================================================================
-- 11b. Per-hand BAR STATE lines (2026-10-28): the silent-fault surface
--=========================================================================================
-- "/st diag works better, because it said there was no errors, meaning something was
-- missed/silent". A clean error ring proves nothing about the bars, so each owned hand gets
-- one line with the state the tick actually renders from. These pins are exact for a fully
-- populated hand and "?"-degrading for every unreadable one.
local function bar_state_fixture(anchor_point, anchor_x, anchor_y)
    local fill = {
        width = 135.5,
        GetWidth = function(self) return self.width end,
    }
    local visuals = { bar = fill }
    local bar_frame = {
        visible = true,
        alpha = 1.0,
        script = function() end,
        IsVisible = function(self) return self.visible end,
        IsShown = function(self) return self.visible end,
        GetAlpha = function(self) return self.alpha end,
        GetScript = function(self, kind) return kind == "OnUpdate" and self.script or nil end,
        visuals_frame = visuals,
    }
    -- The LIVE anchor: point / relative frame / x,y, the field a layout report reads to
    -- tell a saved row from a runtime pin (the hunter melee stack re-anchors a hand).
    local parent = { GetName = function() return "UIParent" end }
    local anchor = {
        bar_frame = bar_frame,
        GetPoint = function(_, index)
            if index ~= 1 then
                return nil
            end
            local point = anchor_point or "CENTER"
            return point, parent, point, anchor_x or 0, anchor_y or -120
        end,
    }
    local state = {
        anchor_frame = anchor,
        start = 100,
        speed = 2.6,
        ends_at = 102.6,
        current_progress = 0.5,
        is_full = false,
        is_paused = false,
        engine_dead = false,
        vf_width = 271,
    }
    return state, bar_frame
end

local function hand_self(className, hands)
    local self = healthy_self()
    self.player_class = className
    self.class_hands = { [className] = hands }
    self.db.profile[className] = {
        mainhand = { x = 0, y = -120 },
        offhand = { x = 0, y = -142 },
        ranged = { x = 0, y = -98 },
    }
    return self
end

do
    -- A fully populated three-hand class: every field, exact.
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st.api = { get_time = function() return 101.3 end }
    local self = hand_self("HUNTER", { "mainhand", "offhand", "ranged" })
    -- The mainhand fixture carries the melee-stack pin, so the new field is proven: the
    -- live anchor differs from the saved row (pos=0,-120) on purpose.
    local mainhand, mainhand_frame = bar_state_fixture("TOPLEFT", 0, -2)
    -- Only the mainhand frame is mutated below; the other two hands just need a state table
    -- (the fixture returns the frame as its second value, which those two do not read).
    local offhand = bar_state_fixture()
    local ranged = bar_state_fixture()
    self.mainhand = mainhand
    self.offhand = offhand
    self.ranged = ranged
    self.HUNTER.raptor_strike_queued = false
    self.HUNTER.steady_shot_queued = true
    check(run_report(st, self, true), "populated hands: verbose does not throw")
    eq(captured[6],
        "SwedgeTimer diag: bar mainhand built=yes shown=yes why=- gate=n/a active=? win=? "
        .. "left=none src=none alpha=1.00 tick=yes start=100.00 "
        .. "speed=2.60 ends_at=102.60 now=101.30 progress=0.500 full=no paused=no dead=no "
        .. "vf_width=271.00 fill=135.50 pos=0,-120 anchor=TOPLEFT/UIParent/0,-2 "
        .. "queue=raptor:no,steady:yes",
        "the mainhand BAR STATE line carries every field, in order, with the queue flags")
    eq(captured[7],
        "SwedgeTimer diag: bar offhand built=yes shown=yes why=- gate=n/a active=? win=? "
        .. "left=none src=none alpha=1.00 tick=yes start=100.00 "
        .. "speed=2.60 ends_at=102.60 now=101.30 progress=0.500 full=no paused=no dead=no "
        .. "vf_width=271.00 fill=135.50 pos=0,-142 anchor=CENTER/UIParent/0,-120",
        "the offhand line is the same fields with its own saved row and no queue flags")
    contains(captured[8], "bar ranged built=yes", "the ranged hand gets its own line")
    contains(captured[8], "pos=0,-98", "the ranged line reports its saved row")

    -- Hidden, dimmed, unticked, stalled: the four silent faults the operator cannot see.
    mainhand_frame.visible = false
    mainhand_frame.alpha = 0.6
    mainhand_frame.script = nil
    mainhand.current_progress = 0
    mainhand.is_full = true
    mainhand.is_paused = true
    mainhand.engine_dead = true
    self.HUNTER.raptor_strike_queued = true
    self.HUNTER.steady_shot_queued = nil
    check(run_report(st, self, true), "hidden hand: verbose does not throw")
    contains(captured[6], "shown=no", "a hidden bar reports shown=no")
    contains(captured[6], "why=?", "an unrecorded hide reason is unknown, never a guess")
    -- main.lua records the reason at the point it hides (this fixture stamps the field the
    -- same way): the line then names it instead of leaving shown=no unexplained.
    mainhand.hide_reason = "idle"
    check(run_report(st, self, true), "recorded hide reason: verbose does not throw")
    contains(captured[6], "shown=no why=idle gate=n/a",
        "a recorded hide reason renders as a token (P4-1: shown=no must say WHY)")
    contains(captured[6], "alpha=0.60", "the out-of-range dim is visible on the line")
    contains(captured[6], "tick=no", "a bar with no OnUpdate script reports tick=no")
    contains(captured[6], "progress=0.000", "a stalled bar reports progress=0.000")
    contains(captured[6], "full=yes paused=yes dead=yes", "the state flags render together")
    contains(captured[6], "queue=raptor:yes,steady:?", "an unset queue flag is unknown, not no")

    -- The hand list comes from the addon: a single-melee-hand class gets one line, not three.
    local st2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local paladin = hand_self("PALADIN", { "mainhand" })
    paladin.mainhand = bar_state_fixture()
    check(run_report(st2, paladin, true), "single-hand class: verbose does not throw")
    eq(captured[6], "SwedgeTimer diag: bar mainhand built=yes shown=yes why=- gate=n/a "
        .. "active=? win=? left=none src=none alpha=1.00 tick=yes "
        .. "start=100.00 speed=2.60 ends_at=102.60 now=? progress=0.500 full=no paused=no "
        .. "dead=no vf_width=271.00 fill=135.50 pos=0,-120 "
        .. "anchor=CENTER/UIParent/0,-120",
        "a one-hand class prints exactly one BAR STATE line")
    contains(captured[28], "ids ", "the ids section follows the single hand line (P2 sections precede it)")
    eq(#captured, 94, "5 base + 1 bar + power + quarantine + gcd + 5 new + 4 P1 core + 8 P2 + 67 ids + 1 errors-none")

    -- A frame that throws from every read must degrade to "?" per field, never throw.
    local st3 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local hostile = hand_self("ROGUE", { "mainhand", "offhand", "ranged" })
    local state = {
        start = 1, speed = 2, ends_at = 3,
        anchor_frame = { bar_frame = setmetatable({}, {
            __index = function() error("hostile frame") end,
        }) },
    }
    hostile.mainhand = state
    hostile.ROGUE.raptor_strike_queued = "junk"
    check(run_report(st3, hostile, true), "hostile frame: verbose does not throw")
    contains(captured[6], "bar mainhand built=no", "a frame whose reads throw renders unbuilt")
    contains(captured[6], "queue=raptor:?,steady:?", "a non-boolean queue flag renders ?")

    -- A hand with no frames at all (HU-22 lazy build) is "no" / "?", never an error.
    local st4 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local lazy = hand_self("WARRIOR", { "mainhand", "offhand", "ranged" })
    lazy.mainhand = { speed = 2.6, start = 100, ends_at = 102.6 }
    check(run_report(st4, lazy, true), "unbuilt hand: verbose does not throw")
    contains(captured[6], "bar mainhand built=no", "an unbuilt hand reports built=no")
    contains(captured[6], "shown=? why=unbuilt",
        "an unbuilt hand answers shown=? and why=unbuilt (no visibility decision ran)")
    contains(captured[6], "speed=2.60", "the seeded cycle still renders for an unbuilt hand")

    -- The section is capped like every other section: an explicit count, never a silent cut.
    local st5 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st5.diag.MAX_LINES = 6
    check(run_report(st5, healthy_self(), true), "capped bar section: verbose does not throw")
    contains(captured[6], "+3 more (cap 6)", "the capped bar section closes with its count")

    -- The saved row is read with rawget: AceDB's profile root and class rows carry a '**'
    -- metatable whose __index CREATES a defaults-filled sub-table for any missing key
    -- (Libs/AceDB-3.0/AceDB-3.0.lua:88-107). A /st diag must never write through a read -
    -- with a plain `profile[class]` this fixture would persist a phantom class row.
    local st6 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local created = 0
    local phantom_db = setmetatable({}, {
        __index = function(t, key)
            created = created + 1
            local row = setmetatable({}, {
                __index = function(row_table, hand_key)
                    created = created + 1
                    local tbl = { phantom = true }
                    rawset(row_table, hand_key, tbl)
                    return tbl
                end,
            })
            rawset(t, key, row)
            return row
        end,
    })
    -- DEMONHUNTER: a class token the guide summary does NOT iterate (only the six shipped
    -- provider classes are), so the ONLY reader of that profile key is the hand-row path
    -- under test. With rawget the key stays absent; a plain read would persist it.
    local phantom = hand_self("DEMONHUNTER", { "mainhand" })
    phantom.db.profile = phantom_db
    -- Seed the six guide rows the summary legitimately reads (the guide path is not the
    -- subject here; an absent row there is a separate, pre-existing read).
    for _, token in ipairs({ "PALADIN", "WARRIOR", "DRUID", "SHAMAN", "HUNTER", "ROGUE" }) do
        rawset(phantom_db, token, { nextaction_enabled = true })
    end
    phantom.mainhand = bar_state_fixture()
    check(run_report(st6, phantom, true), "AceDB-shaped profile: verbose does not throw")
    eq(created, 0, "the report indexes no missing profile key (rawget only, no phantom row)")
    eq(rawget(phantom_db, "DEMONHUNTER"), nil, "no class row was persisted by the report")
    contains(captured[6], "pos=?,?", "an unreadable saved row renders pos=?,?")


    -- Static wiring: the report is the ONLY caller and the section is pcall-guarded.
    local diag_src = read("diag.lua")
    check(diag_src:find("local function bar_lines(self)", 1, true) ~= nil,
        "diag.lua owns the bar-section builder")
    check(diag_src:find('append_section, out, bars, cap_inner, "bars"', 1, true) ~= nil,
        "the bar section goes through the capped append_section path")
    check(diag_src:find("class_hands", 1, true) ~= nil,
        "the hand list is read from the addon's class_hands table")
    check(diag_src:find("class_hands", 1, true) ~= nil and diag_src:find("BAR_HANDS", 1, true) ~= nil,
        "the three-hand fallback exists for an unreadable class_hands")
end

--=========================================================================================
-- 11c. The P4 additions (2026-10-28): power line, gate/receipt fields, quarantine sites
--=========================================================================================
-- The publish audit named four blind spots: no power-bar line at all, no activity-gate /
-- receipt fields (a gated hand looked switched off), no reason for shown=no, and
-- quarantine site names absent (only the total). Each is pinned here against the real
-- module in the same sandbox (print-only: no frame is created and no profile key written).
local function power_fixture()
    local frame = {
        visible = true,
        width = 275,
        height = 14,
        IsVisible = function(self) return self.visible end,
        IsShown = function(self) return self.visible end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
    }
    local anchor_frame = {
        visible = true,
        IsVisible = function(self) return self.visible end,
        IsShown = function(self) return self.visible end,
    }
    return {
        ready = true,
        frame = frame,
        -- The bar's own pure fill maths (power_bar.fraction shape): the report calls it so
        -- its fraction matches the painted fraction instead of re-implementing the clamp.
        fraction = function(value, max_value)
            if type(value) ~= "number" or type(max_value) ~= "number" or max_value <= 0 then
                return nil
            end
            if value >= max_value then
                return 1
            end
            return value / max_value
        end,
        last_state = {
            why = nil,
            anchor = anchor_frame,
            anchor_hand = "offhand",
            power_type = 0,
            value = 3000,
            max_value = 3000,
            fraction = 1,
        },
    }, frame, anchor_frame
end

do
    -- --- The power line: a painted bar, exact -----------------------------------------
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local pb = power_fixture()
    st.power_bar = pb
    st.api = {
        UnitPowerType = function(unit) return 0, "MANA" end,
        UnitPower = function(unit, power_type) return 3000 end,
        UnitPowerMax = function(unit, power_type) return 3000 end,
    }
    check(run_report(st, healthy_self(), true), "power painted: verbose does not throw")
    eq(captured[9],
        "SwedgeTimer diag: power ready=yes anchor=offhand anchor_shown=yes shown=yes "
        .. "width=275.00 height=14.00 type=0 token=MANA value=3000/3000 fraction=1.000 why=- "
        .. "restricted=? costseg=none costseg_on=? costseg_shown=no",
        "the power line names the anchor hand, the geometry, the live reading and why=- "
        .. "(P1: a fixture state without restricted/costseg fields renders ?/none honestly)")

    -- --- The power line: every hide reason is named -----------------------------------
    local frame
    pb, frame = power_fixture()
    frame.visible = false
    pb.last_state = { why = "no-anchor", anchor = nil, anchor_hand = nil }
    st.power_bar = pb
    check(run_report(st, healthy_self(), true), "power no-anchor: verbose does not throw")
    contains(captured[9], "anchor=none anchor_shown=no shown=no",
        "an unanchored power bar reports anchor=none and anchor_shown=no")
    contains(captured[9], "why=no-anchor",
        "the power line names the hide reason instead of only shown=no")

    local reasons = { "no-frame", "no-addon", "off", "no-api", "no-type", "no-value",
        "no-fraction" }
    for _, reason in ipairs(reasons) do
        pb.last_state = { why = reason }
        check(run_report(st, healthy_self(), true), "power reason " .. reason .. ": no throw")
        contains(captured[9], "why=" .. reason,
            "every pb.resolve hide token is named (" .. reason .. ")")
    end
    pb.last_state = { why = "unexpected-token" }
    check(run_report(st, healthy_self(), true), "power unknown reason: no throw")
    contains(captured[9], "why=?",
        "an unknown resolve token renders ? instead of leaking an unexpected field")

    -- --- The power line: module absent, never initialised, unreadable ---------------------------------
    local st2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(run_report(st2, healthy_self(), true), "no power module: verbose does not throw")
    eq(captured[9], "SwedgeTimer diag: power module=no",
        "an absent power_bar module is named (never silently skipped)")

    local pb2 = power_fixture()
    pb2.ready = false
    st2.power_bar = pb2
    check(run_report(st2, healthy_self(), true), "power not ready: verbose does not throw")
    contains(captured[9], "power ready=no", "a bar that never initialised reports ready=no")
    contains(captured[9], "type=unknown token=unknown value=unknown fraction=?",
        "without st.api the power reading degrades to unknown (never a fake zero)")

    local pb3 = { ready = true, frame = {}, last_state = { why = "no-frame" } }
    st2.power_bar = pb3
    check(run_report(st2, healthy_self(), true), "power frame without reads: no throw")
    contains(captured[9], "shown=? width=? height=?",
        "a frame that cannot answer renders ? per field, never throws")

    -- --- The quarantine line: explicit empty state --------------------------------------
    local st3 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self3 = healthy_self()
    self3.bar_hook_errors = { count = 0, by_site = {}, quarantined = {} }
    check(run_report(st3, self3, true), "quarantine empty: verbose does not throw")
    eq(captured[10], "SwedgeTimer diag: quarantine total=0 sites=none q=0 qerr=-",
        "a clean session says sites=none instead of printing a bare zero (P1: q counts quarantined sites)")

    -- --- The quarantine line: named sites, quarantined first, counts, [q] ---------------
    local self4 = healthy_self()
    self4.bar_hook_errors = {
        count = 31,
        by_site = { ["practice:tick"] = 4, ["hud:cs"] = 25, ["bars:mainhand:2"] = 2 },
        quarantined = { ["hud:cs"] = true },
    }
    check(run_report(st3, self4, true), "quarantine sites: verbose does not throw")
    eq(captured[10],
        "SwedgeTimer diag: quarantine total=31 sites=hud:cs=25[q],practice:tick=4,"
        .. "bars:mainhand:2=2 q=1 qerr=hud:cs:?",
        "every counted site is named with its count; quarantined first, then by volume (P1: q= tombstone count)")

    -- --- The quarantine line: a bounded tail, never a silent cut ------------------------
    local self5 = healthy_self()
    local by_site = { count = 0, by_site = {}, quarantined = {} }
    for i = 1, 10 do
        by_site.by_site["site:" .. tostring(i)] = i
        by_site.count = by_site.count + i
    end
    self5.bar_hook_errors = by_site
    check(run_report(st3, self5, true), "quarantine capped: verbose does not throw")
    contains(captured[10], "sites=site:10=10,site:9=9", "sites sort by volume, highest first")
    contains(captured[10], ",+2 more sites",
        "more than eight counted sites close with an explicit +N count, not a silent cut")

    -- --- The quarantine line: an unreadable counter is unknown, not zero ---------------
    local self6 = healthy_self()
    self6.bar_hook_errors = "junk"
    check(run_report(st3, self6, true), "quarantine unreadable: verbose does not throw")
    eq(captured[10], "SwedgeTimer diag: quarantine total=? sites=? q=? qerr=?",
        "an unreadable counter renders ? (never a misleading clean total)")

    local self6b = healthy_self()
    self6b.bar_hook_errors = { count = "junk", by_site = { ["hud:cs"] = 2 }, quarantined = {} }
    check(run_report(st3, self6b, true), "quarantine broken count: verbose does not throw")
    eq(captured[10], "SwedgeTimer diag: quarantine total=? sites=hud:cs=2 q=0 qerr=hud:cs:?",
        "an unreadable total stays unknown while the named sites still print")

    local self6c = healthy_self()
    self6c.bar_hook_errors = { count = 5 }
    check(run_report(st3, self6c, true), "quarantine no site map: verbose does not throw")
    eq(captured[10], "SwedgeTimer diag: quarantine total=5 sites=? q=? qerr=?",
        "a counter without its per-site map says sites=? instead of claiming none")

    -- --- Gate / receipt fields per hand -------------------------------------------------
    local st4 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st4.api = { get_time = function() return 101.3 end }
    local self7 = hand_self("HUNTER", { "mainhand", "offhand", "ranged" })
    local in_use = { offhand = true, ranged = false }
    self7.hand_visibility_needs_activity = function(_, hand)
        return hand == "offhand" or hand == "ranged"
    end
    self7.hand_is_in_use = function(_, hand) return in_use[hand] == true end
    self7.hand_activity_window = function(_, hand)
        if hand == "mainhand" then
            return nil
        end
        return 2.6
    end
    self7.mainhand = bar_state_fixture()
    self7.offhand = bar_state_fixture()
    self7.ranged = bar_state_fixture()
    self7.offhand.has_activity = true
    self7.offhand.last_activity_at = 100
    self7.offhand.activity_source = "cleu"
    self7.ranged.has_activity = false
    self7.ranged.auto_repeat_active = true
    check(run_report(st4, self7, true), "gate/receipt: verbose does not throw")
    contains(captured[6], "why=- gate=n/a active=? win=? left=none src=none",
        "the mainhand has no activity gate (gate=n/a) and no receipt")
    contains(captured[7], "gate=open active=yes win=2.60 left=1.30 src=cleu",
        "an offhand receipt opens the gate, names its source and shows the window left")
    contains(captured[8], "gate=closed active=no win=2.60 left=none src=auto-repeat",
        "an idle ranged hand closes the gate; Auto Shot armed is named as the in-use reason")

    -- A receipt older than the window floors at 0.00; a receipt with no named source is ?.
    self7.offhand.last_activity_at = 90
    self7.offhand.activity_source = nil
    check(run_report(st4, self7, true), "expired receipt: verbose does not throw")
    contains(captured[7], "left=0.00", "an expired receipt floors the remaining window at 0.00")
    contains(captured[7], "src=?", "a receipt with no recorded source renders ?, never none")

    -- No clock: left is ? (unknown is never a fake zero) while the receipt still renders.
    st4.api = {}
    check(run_report(st4, self7, true), "clockless receipt: verbose does not throw")
    contains(captured[7], "active=yes win=2.60 left=? src=?",
        "without a clock the window-left field is ?, never 0")

    -- Static wiring of the new readers (each builder is called under its own pcall).
    local diag_src = read("diag.lua")
    check(diag_src:find("local function power_line(self)", 1, true) ~= nil,
        "diag.lua owns the power-line builder")
    check(diag_src:find("local function quarantine_line(self)", 1, true) ~= nil,
        "diag.lua owns the quarantine-line builder")
    check(diag_src:find("pcall(power_line, self)", 1, true) ~= nil,
        "the power line is wired into the report under a pcall")
    check(diag_src:find("pcall(quarantine_line, self)", 1, true) ~= nil,
        "the quarantine line is wired into the report under a pcall")
    check(diag_src:find("local function gcd_line(self)", 1, true) ~= nil,
        "diag.lua owns the gcd-line builder")
    check(diag_src:find("pcall(gcd_line, self)", 1, true) ~= nil,
        "the gcd line is wired into the report under a pcall")
    check(diag_src:find("hide_reason_text", 1, true) ~= nil,
        "the bar line reads the recorded hide reason")
    check(diag_src:find("activity_source", 1, true) ~= nil,
        "the bar line reads the receipt source token")
end

--=========================================================================================
-- 12. Static wiring: main.lua hooks, purity, TOC placement
--=========================================================================================
do
    local main = read("main.lua")
    check(main:find("ST.addon_version = version", 1, true) ~= nil,
        "main.lua exposes the addon version for the report")
    check(main:find('"vendored-lib"', 1, true) ~= nil,
        "main.lua records the vendored-lib engine")
    check(main:find('"forever-source"', 1, true) ~= nil,
        "main.lua records the forever-source engine")
    check(main:find('"inert-standin"', 1, true) ~= nil,
        "main.lua records the inert-standin engine")
    check(main:find("init_deadline_fired = true", 1, true) ~= nil,
        "main.lua records the init deadline firing")
    check(main:find("st.diag.report(self)", 1, true) ~= nil,
        "init_libs calls the login report")
    check(main:find("st.diag.report(self, true)", 1, true) ~= nil,
        "/st diag calls the verbose report")
    check(main:find('arg == "diag"', 1, true) ~= nil,
        "main.lua handles the diag argument")
    check(main:find('if st.diag and st.diag.wrap_onupdate then', 1, true) ~= nil,
        "main.lua's OnUpdate hook line gates the counting wrapper on st.diag")
    check(main:find('st.diag.wrap_onupdate(self, hand, onupdate)', 1, true) ~= nil,
        "main.lua passes the addon self, the hand and the original to wrap_onupdate")
    check(main:find('SetScript("OnUpdate", function(_, elapsed)', 1, true) ~= nil,
        "main.lua installs the (possibly counted) onupdate as the bar frame's script")
    -- F1: the error-handler chain has one installer and one remover, both in main.lua.
    check(main:find("st.diag.install_error_handler()", 1, true) ~= nil,
        "main.lua installs the chained error handler")
    check(main:find("st.diag.uninstall_error_handler()", 1, true) ~= nil,
        "main.lua removes the chained error handler again")
    check(main:find('self:RegisterEvent("PLAYER_LOGOUT")', 1, true) ~= nil,
        "main.lua registers PLAYER_LOGOUT for the uninstall")
    -- P4-1 wiring: the hide reason is recorded where the decision hides the bar, and the
    -- receipt writer names its source. Both are read by the bar lines above.
    check(main:find("function ST:note_hand_hide_reason", 1, true) ~= nil,
        "main.lua records the hide reason at the visibility decision")
    for _, token in ipairs({ '"class-off"', '"off"', '"no-weapon"', '"spec"', '"form"',
            '"show-rule"', '"idle"', '"range"' }) do
        check(main:find(token, 1, true) ~= nil,
            "the hide-reason token " .. token .. " is written in main.lua")
    end
    check(main:find("state.hide_reason = reason", 1, true) ~= nil,
        "note_hand_hide_reason stores the token on the hand state (the diag reads it)")
    -- Every branch that hides must record its reason right before the hide: a token that
    -- exists but is not wired to a hide would make the diag's why= field a lie.
    for _, token in ipairs({ "class-off", "off", "form", "spec", "show-rule", "idle",
            "range" }) do
        local callsite = 'note_hand_hide_reason(hand, "' .. token .. '")'
        local start = main:find(callsite, 1, true)
        check(start ~= nil, "the hide-reason token " .. token .. " is wired at a decision point")
        if start then
            local window = main:sub(start, start + 160)
            check(window:find("hide_bar(hand)", 1, true) ~= nil,
                "the " .. token .. " reason is recorded immediately before the hide it explains")
        end
    end
    -- The disabled branch routes the reason through hand_disabled_reason (off / no-weapon).
    check(main:find('return "no-weapon"', 1, true) ~= nil,
        "the disabled branch distinguishes a missing weapon from a switched-off hand")
    local disabled_call = main:find("note_hand_hide_reason(hand, self:hand_disabled_reason(hand))", 1, true)
    check(disabled_call ~= nil, "the disabled branch records the routed reason")
    if disabled_call then
        check(main:sub(disabled_call, disabled_call + 160):find("hide_bar(hand)", 1, true) ~= nil,
            "the disabled branch records its reason immediately before the hide")
    end
    check(main:find("state.activity_source = source", 1, true) ~= nil,
        "note_hand_activity records the receipt source")
    for _, token in ipairs({ '"cleu"', '"forever"', '"shot"' }) do
        check(main:find(token, 1, true) ~= nil,
            "the receipt source token " .. token .. " is passed by its writer")
    end
    local power_bar_src = read("power_bar.lua")
    check(power_bar_src:find("function pb.resolve(ST)", 1, true) ~= nil,
        "power_bar.lua exposes the read-only state resolver the diag reads")
    check(power_bar_src:find("pb.last_state = state", 1, true) ~= nil,
        "pb.update stores the resolved state (the only writer of pb.last_state)")

    local diag_src = read("diag.lua")
    check(diag_src:find("function diag.wrap_onupdate", 1, true) ~= nil,
        "diag.lua exposes the OnUpdate counting wrapper")
    check(diag_src:find('rawget(utils, "print_msg")', 1, true) ~= nil,
        "diag.lua falls back to the addon's chat printer when print is gone")
    -- Purity is checked against executable code: whole-line comments (the header explains
    -- these rules and may name them) are stripped first.
    local code_only = {}
    for line in diag_src:gmatch("[^\r\n]+") do
        if not line:match("^%s*%-%-") then
            code_only[#code_only + 1] = line
        end
    end
    local diag_code = table.concat(code_only, "\n")
    check(diag_code:find("CreateFrame") == nil, "diag.lua creates no frames")
    check(diag_code:find("GetTime") == nil, "diag.lua uses no clock")
    check(diag_code:find("RegisterEvent") == nil, "diag.lua registers no events")
    check(diag_code:find("RegisterCallback") == nil, "diag.lua registers no lib callbacks")
    check(diag_code:find("SavedVariables") == nil, "diag.lua never names SavedVariables in code")
    check(diag_code:find("DEFAULT_CHAT_FRAME") == nil, "diag.lua never touches the chat frame directly")

    local tocs = { "SwedgeTimer.toc" }
    for i = 1, #tocs do
        local text = read(tocs[i])
        local diag_at = text:find("\ndiag.lua", 1, true)
        local hud_at = text:find("\nhud.lua", 1, true)
        check(diag_at ~= nil and hud_at ~= nil and hud_at < diag_at,
            tocs[i] .. " lists diag.lua after hud.lua (with the UI modules)")
    end

    -- Single-TOC release (2026-11-07): the one TOC ships LibClassicSwingTimerAPI for the
    -- classic line; swing_lib_gate.lua neutralises it on Cata/Mists and the Mainline
    -- clients (where the library's spell tables are incomplete or it would displace the
    -- native engine). The gate line must load before the library line.
    do
        local text = read("SwedgeTimer.toc")
        check(text:find("LibClassicSwingTimerAPI", 1, true) ~= nil,
            "the single TOC ships LibClassicSwingTimerAPI for the classic line")
        local gate_at = text:find("\nswing_lib_gate.lua", 1, true)
        local lib_at = text:find("Libs\\LibClassicSwingTimerAPI\\", 1, true)
        check(gate_at ~= nil and lib_at ~= nil and gate_at < lib_at,
            "swing_lib_gate.lua loads before LibClassicSwingTimerAPI")
    end
end

--=========================================================================================
-- 13. Wanted-id resolution: UNRESOLVED, resolved, hostile, truncation
--=========================================================================================
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(run_report(st, healthy_self(), true), "ids no-api: verbose does not throw")
    eq(#captured, 96,
        "ids no-api: 5 base + 3 bars + 1 power + 1 quarantine + 1 gcd + 5 new + 4 P1 core + 67 UNRESOLVED + 1 errors-none")
    contains(captured[29], "ids 1310785=UNRESOLVED", "ids no-api: first wanted id UNRESOLVED")
    contains(captured[95], "ids 60052=UNRESOLVED", "ids no-api: last wanted id UNRESOLVED")
    check(run_report(st, nil, true), "ids nil-self: verbose does not throw")
    contains(captured[29], "UNRESOLVED", "ids nil-self still degrades to UNRESOLVED")

    local st2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st2.api = {
        GetSpellInfo = function(id)
            if id == 1310785 then
                return "Sniper Shot", nil, 999, 1500, 0, 30, id
            end
            if id == 34428 then
                error("probe exploded")
            end
            if id == 32216 then
                return "Victorious", nil, nil, "junk", 0, 0, id
            end
            return nil
        end,
        is_spell_known = function(id)
            if id == 1310785 then
                return true
            end
            if id == 32216 then
                error("known exploded")
            end
            return false
        end,
    }
    check(run_report(st2, healthy_self(), true), "ids stub-api: verbose does not throw")
    contains(captured[29], "ids 1310785 name=Sniper Shot", "resolved id renders the name")
    contains(captured[29], "icon=999", "resolved id renders the icon")
    contains(captured[29], "cast=1500", "resolved id renders the cast time")
    contains(captured[29], "known=true", "resolved id renders known=true")
    contains(captured[36], "ids 34428=UNRESOLVED", "a throwing GetSpellInfo degrades to UNRESOLVED")
    contains(captured[37], "ids 32216 name=Victorious", "partial probe still renders the name")
    contains(captured[37], "known=?", "a throwing is_spell_known renders ?")

    local st3 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st3.api = { GetSpellInfo = "junk", is_spell_known = "junk" }
    check(run_report(st3, healthy_self(), true), "ids junk-api: verbose does not throw")
    contains(captured[29], "UNRESOLVED", "a non-function GetSpellInfo degrades to UNRESOLVED")

    -- The ids tail is what the cap truncates once the fixed block is 28 lines (5 base +
    -- 3 bars + power + quarantine + gcd + 5 new sections + 4 P1 core sections + 8 P2
    -- sections): at cap 31 two ids fit and the count line closes it.
    local st4 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st4.diag.MAX_LINES = 31
    check(run_report(st4, healthy_self(), true), "ids capped: verbose does not throw")
    eq(#captured, 31, "MAX_LINES = 31 caps at thirty-one lines")
    contains(captured[29], "ids 1310785", "the first wanted id fits at cap 31")
    contains(captured[31], "+65 more (cap 31)", "ids truncation carries the remaining count")
    -- Below the fixed block a cap cannot reach the ids at all: the bar section closes with
    -- its own explicit count line instead (pinned at MAX_LINES = 6 in section 9).
    st4.diag.MAX_LINES = 10
    run_report(st4, healthy_self(), true)
    eq(#captured, 10, "MAX_LINES = 10 stops at the fixed lines (no ids room)")
    contains(captured[10], "quarantine ", "the last fixed line printed under a small cap")
    st4.diag.MAX_LINES = 112

    local diag_src = read("diag.lua")
    check(diag_src:find("WANTED_IDS", 1, true) ~= nil, "diag.lua keeps the DATA-only wanted-id list")
    check(diag_src:find("bench/ids_research_2026-10-19.md", 1, true) ~= nil,
        "diag.lua cites the ids research bench file")
end

--=========================================================================================
-- 14. Error ring: record, chain/restore, bound, report prints + truncates
--=========================================================================================
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(pcall(st.diag.record_error, nil), "record nil: never throws")
    check(pcall(st.diag.record_error, {}), "record table: never throws")
    st.diag.error_ring = {}
    st.diag.record_error("first\nsecond")
    eq(st.diag.error_ring[1], "first second", "record flattens newlines to one chat line")
    st.diag.record_error(string.rep("x", 500))
    check(#st.diag.error_ring[2] <= 200, "record truncates long messages")

    st.diag.error_ring = {}
    st.diag.ERROR_MAX = 3
    st.diag.record_error("e1")
    st.diag.record_error("e2")
    st.diag.record_error("e3")
    st.diag.record_error("e4")
    st.diag.record_error("e5")
    eq(#st.diag.error_ring, 3, "the ring respects ERROR_MAX")
    eq(st.diag.error_ring[1], "e3", "the ring evicts oldest first")
    eq(st.diag.error_ring[3], "e5", "the ring keeps newest last")
    st.diag.ERROR_MAX = 8

    local st2, env2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(st2.diag.install_error_handler() == false,
        "install without seterrorhandler returns false")
    local set_arg
    local prev_called = {}
    local fake_prev = function(msg) prev_called[#prev_called + 1] = msg end
    env2.seterrorhandler = function(h) set_arg = h end
    env2.geterrorhandler = function() return fake_prev end
    check(st2.diag.install_error_handler() == true, "install with fakes returns true")
    check(type(set_arg) == "function", "install sets a chained handler")
    st2.diag.error_ring = {}
    set_arg("boom")
    eq(#prev_called, 1, "the chained handler calls the previous handler")
    eq(prev_called[1], "boom", "the previous handler gets the same message")
    eq(st2.diag.error_ring[1], "boom", "the chained handler records the message")
    check(st2.diag.uninstall_error_handler() == true, "uninstall returns true")
    check(set_arg == fake_prev, "uninstall restores the previous handler")
    check(st2.diag.install_error_handler() == true, "re-install after uninstall returns true")
    st2.diag.uninstall_error_handler()

    local st3 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st3.diag.error_ring = {}
    st3.diag.record_error("err-one")
    st3.diag.record_error("err-two")
    check(run_report(st3, healthy_self(), false), "errors login: non-verbose does not throw")
    eq(#captured, 1, "errors login: non-verbose stays one line")
    check(run_report(st3, healthy_self(), true), "errors verbose: does not throw")
    contains(captured[#captured - 1], "err-one", "the ring prints oldest first")
    contains(captured[#captured], "err-two", "the ring prints newest last")

    local st4 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st4.diag.error_ring = {}
    for i = 1, 8 do
        st4.diag.record_error("e" .. tostring(i))
    end
    -- The errors tail is what the cap truncates here: 5 base + 3 bars + power + quarantine
    -- + gcd + 5 new + 4 P1 core + 8 P2 + 67 ids = 95 lines, so at MAX_LINES = 98 the
    -- errors section (summary + eight entries) keeps two lines plus an explicit count
    -- (the arithmetic moves with every added section).
    st4.diag.MAX_LINES = 98
    check(run_report(st4, healthy_self(), true), "errors capped: verbose does not throw")
    eq(#captured, 98, "errors truncation respects MAX_LINES")
    contains(captured[98], "errors +7 more (cap 98)", "errors truncation carries the remaining count")
    st4.diag.MAX_LINES = 112
end

--=========================================================================================
-- 14b. F1: the two empty states are distinguishable
--=========================================================================================
-- The chain was never installed, so "errors none" was a false negative: with no
-- handler there was nothing that could ever have been observed. The report must say
-- which of the two empty states it is - "nothing threw" (handler installed) is not
-- "nothing was watched" (no handler).
do
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st.diag.error_ring = {}
    check(run_report(st, healthy_self(), true), "F1: no handler: verbose does not throw")
    contains(captured[#captured], "errors not observed total=0 dropped=0 attempted=no install_ok=? (no error handler installed)",
        "F1: without a handler the empty ring reports that nothing was watched (P1 totals + P2 install outcome ride along)")

    local st2, env2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    env2.seterrorhandler = function() end
    env2.geterrorhandler = function() return nil end
    check(st2.diag.install_error_handler() == true, "F1: the handler installs with a fake client")
    eq(st2.diag._error_handler_installed, true, "F1: the install flag records the installed chain")
    st2.diag.error_ring = {}
    check(run_report(st2, healthy_self(), true), "F1: installed handler: verbose does not throw")
    contains(captured[#captured], "errors none total=0 dropped=0 attempted=yes install_ok=yes (handler installed, nothing thrown)",
        "F1: with the handler installed the empty ring reports that nothing threw (P2: attempted/install_ok)")
    check(st2.diag.uninstall_error_handler() == true, "F1: the handler uninstalls again")
    eq(st2.diag._error_handler_installed, false, "F1: the install flag is cleared by the uninstall")
    check(run_report(st2, healthy_self(), true), "F1: after the uninstall: verbose does not throw")
    contains(captured[#captured], "errors not observed total=0 dropped=0 attempted=yes install_ok=yes (no error handler installed)",
        "F1: after the uninstall the empty ring reports that nothing is watched (attempt stays recorded, P2)")
end

--=========================================================================================
-- 15. SECRET-SAFE RENDERERS (v2.2.2, Forever/Camelot 16001)
--=========================================================================================
-- A secret keeps type "number"/"string"/"boolean" but tostring/string.format/branching on
-- it RAISE on the client (origin/forever predicates are SecretArguments AllowedWhenUntainted;
-- the value itself is opaque). compat's api.is_secret is the never-throwing probe, so diag
-- routes every scalar renderer through it and shows "?" instead of throwing out of its
-- line. The control run without a working probe keeps the historical render: classic-line
-- clients (where issecretvalue is absent) are byte-identical.
do
    local SECRET_FAMILY = "SECRET_FAMILY_VALUE"
    local SECRET_NUMBER = 424242.25
    local SECRET_BOOL = {}
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st.api = {
        is_secret = function(v)
            return v == SECRET_FAMILY or v == SECRET_NUMBER or v == SECRET_BOOL
        end,
        get_time = function() return 101.3 end,
    }
    st.family = SECRET_FAMILY
    local self = hand_self("HUNTER", { "mainhand" })
    self.stl_ready = SECRET_BOOL
    local mh = bar_state_fixture()
    mh.start = SECRET_NUMBER
    self.mainhand = mh
    check(run_report(st, self, true), "secret renderers: verbose report does not throw")
    contains(captured[1], "family=?", "secret show(): a secret family renders ? not its value")
    contains(captured[2], "stl_ready=?", "secret flag(): a secret readiness flag renders ?")
    contains(captured[6], "start=?", "secret number_text(): a secret bar start renders ?")
    -- A hostile probe must not make diag throw either; it degrades to "not secret" and the
    -- historical value renders (exactly the classic-line behaviour).
    st.api.is_secret = function() error("hostile secret probe") end
    check(run_report(st, self, true), "secret renderers: a throwing probe still does not throw")
    contains(captured[1], "family=SECRET_FAMILY_VALUE",
        "a hostile probe degrades to not-secret, keeping the historical render")
end

--=========================================================================================
-- 16. GCD LINE (pass 2): the Forever ranged-bar GCD object-sink counters
--=========================================================================================
-- bars.lua writes ST.gcd_diag and LibGlobalCooldown writes lib.gcd_diag; the report
-- only reads. The line separates the three U1 answers in one operator session: the
-- object never arrived (present=0), the probe refused (probe_throw/probe_secret), or
-- the protected sink refused/accepted (sink_refused/sink_ok).
do
    local fake_lgc = {
        gcd_diag = {
            forever_polls = 7, on_gcd_true = 3, stored = 2, object_nil = 1, cleared = 1,
            replaced = 2,
        },
    }
    local st = load_diag({
        st = healthy_st(),
        libstub = function(name)
            if name == "LibGlobalCooldown" then
                return fake_lgc
            end
            return nil
        end,
    })
    local self = hand_self("HUNTER", { "mainhand", "ranged" })
    self.db.profile.HUNTER.ranged.show_gcd_underlay = true
    self.gcd_diag = {
        present = 12, attempts = 4, probe_throw = 1, probe_secret = 2,
        sink_ok = 1, sink_refused = 3, no_sink = 0,
    }
    self.gcd = { gcd_object = {} }
    local ranged_state = bar_state_fixture()
    ranged_state.anchor_frame.bar_frame.visuals_frame.gcd_cooldown_obj = {}
    self.ranged = ranged_state
    check(run_report(st, self, true), "gcd line: verbose does not throw")
    -- 5 base + 2 bars + power + quarantine = 9 fixed lines; gcd is line 10.
    eq(captured[10],
        "SwedgeTimer diag: gcd present=12 attempts=4 probe_throw=1 probe_secret=2 "
        .. "sink_ok=1 sink_refused=3 no_sink=0 object=yes latched=yes underlay=yes "
        .. "lgc_polls=7 lgc_on_gcd=3 lgc_stored=2 lgc_nil=1 lgc_cleared=1 lgc_replaced=2",
        "gcd line: exact counters, live object/latched/underlay and LGC counters")
    -- Print-only: the report reads the counters, it never writes them.
    eq(self.gcd_diag.present, 12, "gcd line: reporting does not mutate the bars counters")
    eq(self.gcd_diag.sink_ok, 1, "gcd line: reporting does not mutate the sink counter")
    eq(fake_lgc.gcd_diag.stored, 2, "gcd line: reporting does not mutate the LGC counters")

    -- No writer has run yet: an absent counter table is a truthful zero, an absent
    -- library is unknown, and absent live reads degrade per-field.
    local st2 = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local bare = hand_self("HUNTER", { "mainhand", "ranged" })
    check(run_report(st2, bare, true), "gcd line bare: verbose does not throw")
    contains(captured[10], "gcd present=0 attempts=0 probe_throw=0 probe_secret=0 "
        .. "sink_ok=0 sink_refused=0 no_sink=0",
        "gcd line bare: absent counters render as truthful zeros")
    contains(captured[10], "object=? latched=? underlay=?",
        "gcd line bare: absent live reads are ?")
    contains(captured[10], "lgc_polls=? lgc_on_gcd=? lgc_stored=? lgc_nil=? lgc_cleared=? lgc_replaced=?",
        "gcd line bare: an absent LGC library renders ?")

    -- A junk counter field is unknown, never a fake clean zero.
    local junk = hand_self("HUNTER", { "mainhand", "ranged" })
    junk.gcd_diag = { present = "junk", sink_ok = 2 }
    check(run_report(st2, junk, true), "gcd line junk: verbose does not throw")
    contains(captured[10], "present=?", "gcd line junk: a junk counter is ?")
    contains(captured[10], "sink_ok=2", "gcd line junk: a readable counter still renders")
end

--=========================================================================================
-- 17. RANGE-FRESHNESS TOKENS (2026-12-12): rngcache/tgtchg counters on the flags line
-- and the lrc3 client-truth probe on the lrc state. The probe answers, from the
-- client itself, whether the event LibRangeCheck-3.0 registers unconditionally
-- still exists (bench/rgx_lrc3_audit_2026-12-12.md) - diag never adopts the lib.
--=========================================================================================
do
    local st = load_diag({ st = healthy_st() })
    local self = hand_self("HUNTER", { "mainhand", "ranged" })
    self.swing_range_cache_hits = 41
    self.target_change_refreshes = 3
    check(run_report(st, self, true), "range tokens: verbose does not throw")
    contains(captured[2], "rngcache=41 tgtchg=3",
        "range tokens: the payload-cache and target-change counters render")

    local junk = hand_self("HUNTER", { "mainhand", "ranged" })
    junk.swing_range_cache_hits = "junk"
    junk.target_change_refreshes = true
    check(run_report(st, junk, true), "range tokens junk: verbose does not throw")
    contains(captured[2], "rngcache=? tgtchg=?",
        "range tokens junk: unreadable counters are ?, never a fake zero")

    -- Absent counters are truthful zeros (the writers have not run yet).
    local fresh = hand_self("HUNTER", { "mainhand", "ranged" })
    check(run_report(st, fresh, true), "range tokens fresh: verbose does not throw")
    contains(captured[2], "rngcache=0 tgtchg=0",
        "range tokens fresh: absent counters render as zeros")

    -- RGX seam token (compat api.aura_state): ready/off from the namespace api
    -- table, ? when unprobed or api absent.
    local function rgx_token(state)
        local stx = load_diag({ st = healthy_st() })
        if state ~= nil then
            stx.api = { _rgx_aura_state = state }
        end
        local selfx = hand_self("HUNTER", { "mainhand", "ranged" })
        check(run_report(stx, selfx, true), "rgx token: verbose does not throw")
        return captured[2]
    end
    contains(rgx_token("ready"), "rgx=ready", "rgx token: a ready RGX renders ready")
    contains(rgx_token("off"), "rgx=off", "rgx token: a latched-off RGX renders off")
    contains(rgx_token(nil), "rgx=?", "rgx token: an unprobed seam renders ?")
    contains(rgx_token("junk"), "rgx=?", "rgx token: an unknown state value renders ?")
end

do
    local function lrc3_probe(is_valid)
        local st, env = load_diag({ st = healthy_st() })
        env.C_EventUtils = { IsEventValid = is_valid }
        local self = hand_self("HUNTER", { "mainhand", "ranged" })
        check(run_report(st, self, false), "lrc3 probe: report does not throw")
        return captured[1]
    end
    contains(lrc3_probe(function(ev) return ev == "LEARNED_SPELL_IN_TAB" end),
        "lrc=ready/lrc3:event-ok", "lrc3 probe: a surviving event renders event-ok")
    contains(lrc3_probe(function() return false end),
        "lrc=ready/lrc3:event-gone", "lrc3 probe: a renamed event renders event-gone")
    contains(lrc3_probe(function() error("probe exploded") end),
        "lrc=ready/lrc3:n/a", "lrc3 probe: a throwing validity probe renders n/a")
    contains(lrc3_probe(function() return "junk" end),
        "lrc=ready/lrc3:n/a", "lrc3 probe: a non-boolean answer renders n/a")

    -- No C_EventUtils at all (classic-line clients): n/a, and the base state is intact.
    local st = load_diag({ st = healthy_st() })
    local self = hand_self("HUNTER", { "mainhand", "ranged" })
    check(run_report(st, self, false), "lrc3 probe absent: report does not throw")
    contains(captured[1], "lrc=ready/lrc3:n/a", "lrc3 probe absent: no validity API renders n/a")
end

--=========================================================================================
-- 18. SINGLE-SOURCE BUILDER + 2.2.8 SECTIONS (collect_lines): the dashboard pane and
-- /st diag consume ONE builder. Pins: collect_lines exists; report prints its output
-- verbatim; login collect is exactly the shipped one-liner; each new section renders
-- its exact line from fixture state; a throwing producer degrades to <section>=error
-- and the builder continues.
--=========================================================================================
do
    local function find_captured(needle)
        for i = 1, #captured do
            if captured[i]:find(needle, 1, true) ~= nil then
                return captured[i]
            end
        end
        return nil
    end

    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    check(type(st.diag.collect_lines) == "function", "collect: st.diag.collect_lines is a function")
    eq(st.diag.MAX_LINES, 112, "collect: the default cap is 112 (104 worst case + headroom)")

    local self = healthy_self()
    local login = st.diag.collect_lines(self, false)
    eq(#login, 1, "collect: non-verbose is exactly the login line")
    eq(login[1], HEALTHY_LINE, "collect: the login line is byte-identical to the shipped token line")

    local lines = st.diag.collect_lines(self, true)
    check(run_report(st, self, true), "collect: report after collect does not throw")
    eq(#captured, #lines, "collect: report prints exactly the collect_lines count")
    local same = true
    for i = 1, #lines do
        if captured[i] ~= lines[i] then
            same = false
        end
    end
    check(same, "single-source: the chat report IS the builder output, verbatim (no second formatter)")

    -- R1 single-source: the runtime counters line is main.lua's
    -- ST:build_runtime_diag_lines (pinned exactly in main_init_state); diag must NOT
    -- also build it, or the dashboard pane double-prints it.
    eq(find_captured("runtime swing_engine="), nil,
        "runtime R1: collect_lines builds no runtime line (main's builder is the single producer)")
    eq(find_captured("hud icons="), "SwedgeTimer diag: hud icons=? spec=? shown=? hidden=? unknown=? trinket=?",
        "hud: an unaudited hud module renders icons/faces ? (hud2 P2 enumeration; no created_spec stored)")
    eq(find_captured("auras module="), "SwedgeTimer diag: auras module=no",
        "auras: an absent aura module is named, never silently skipped")
    eq(find_captured("combo "), "SwedgeTimer diag: combo na",
        "combo: a class without combo widgets renders na")
    eq(find_captured("utility module="), "SwedgeTimer diag: utility module=no",
        "utility: an absent utility module is named")
    eq(find_captured("migration debuffbars228="),
        "SwedgeTimer diag: migration debuffbars228=no app=no cc=no ccr=no alpha=no hs=no "
        .. "hsc=no siz=no hrh=no uc=no bp=no outline=? rp=? weaveret=no wn=no rec=?",
        "migration: an unlatched profile renders every latch no (P1 census; rp=? with no player class)")

    local ok_nil, nil_lines = pcall(st.diag.collect_lines, nil, true)
    check(ok_nil and type(nil_lines) == "table" and #nil_lines >= 1,
        "collect: nil self never throws and still returns lines")
    check(pcall(st.diag.collect_lines, "garbage", true), "collect: garbage self never throws")

    -- runtime (R1): even a fully populated counter fixture renders NO runtime line
    -- from collect_lines - the tokens live only in main's builder (main_init pins).
    local st_r, env_r = load_diag({ st = healthy_st(), libstub = function() return nil end })
    env_r.WOW_PROJECT_ID = 2
    st_r.hud = { cleu_register_errors = 4 }
    local self_r = healthy_self()
    self_r.swing_engine = "forever-source"
    self_r.rf_failure_count = 9
    self_r.swing_wire_counts = { mainhand = { start = 3, update = 12, stop = 3 } }
    check(run_report(st_r, self_r, true), "runtime R1 fixture: verbose does not throw")
    eq(find_captured("runtime swing_engine="), nil,
        "runtime R1: a populated counter fixture still renders no diag-built runtime line")

    -- hud: the created icon count + the stored Forever creation spec (R2).
    local st_h = load_diag({ libstub = function() return nil end })
    st_h.hud = { icons = { {}, {}, {} }, created_spec = "fury" }
    check(run_report(st_h, healthy_self(), true), "hud fixture: verbose does not throw")
    eq(find_captured("hud icons="), "SwedgeTimer diag: hud icons=3 spec=fury shown=0 hidden=0 unknown=3 trinket=0",
        "hud: the created icon count and stored spec render (R2 created_spec); plain-table icons face unknown (P2 hud2)")
    local st_h2 = load_diag({ libstub = function() return nil end })
    run_report(st_h2, healthy_self(), true)
    eq(find_captured("hud module="), "SwedgeTimer diag: hud module=no",
        "hud: an absent hud module is named")

    -- auras: class tables, merged lists, caps, race mode.
    local st_a = load_diag({ libstub = function() return nil end })
    st_a.aura_icons = {
        BUFFS = { ROGUE = { 1, 2, 3 } },
        DEBUFFS = { ROGUE = { 1, 2 } },
        MAX_FRAMES = 16,
        BUFF_MAX_DURATION = 181,
        state = { race_tokens = { file = "Orc", localized = "Orc" }, race_rebuilds = 2 },
    }
    local self_a = healthy_self()
    self_a.player_class = "ROGUE"
    check(run_report(st_a, self_a, true), "auras fixture: verbose does not throw")
    eq(find_captured("auras class="),
        "SwedgeTimer diag: auras class=ROGUE buffs=3 debuffs=2 cap=16 buffcap=181 race=Orc|Orc rebuilds=2",
        "auras: class list sizes, caps, race signature and rebuild count render (R4)")
    st_a.aura_icons.state.lists = { buffs = { 1, 2, 3, 4, 5 }, debuffs = { 1 } }
    run_report(st_a, self_a, true)
    contains(find_captured("auras class="), "buffs=5 debuffs=1",
        "auras: built merged lists win over the class source tables")
    st_a.aura_icons.state.lists = nil
    st_a.aura_icons.state.race_tokens = {}
    self_a.player_class = "MAGE"
    run_report(st_a, self_a, true)
    eq(find_captured("auras class="),
        "SwedgeTimer diag: auras class=MAGE buffs=? debuffs=? cap=16 buffcap=181 race=unreadable rebuilds=2",
        "auras: a class with no lists and no race tokens renders ?/unreadable (rebuild count still reads)")

    -- combo: resolver path, legacy fallback, absent widget, throwing resolver.
    local st_c = load_diag({ libstub = function() return nil end })
    local self_c = healthy_self()
    self_c.player_class = "ROGUE"
    self_c.db.profile.ROGUE = { combo_points_enabled = true, combo_points_style = "bar" }
    self_c.ROGUE.combo_points_enabled = function(db)
        return rawget(db, "combo_points_enabled") ~= false
    end
    self_c.combo_points_widget = {
        combo_style = "bar", combo_unknown = false,
        combo_mode = "raw", combo_restricted = true,
        IsShown = function() return true end,
    }
    self_c.combo_points_shown = true
    check(run_report(st_c, self_c, true), "combo rogue fixture: verbose does not throw")
    eq(find_captured("combo class="),
        "SwedgeTimer diag: combo class=ROGUE enabled=yes style=bar widget=yes shown=yes unknown=no mode=raw restricted=yes",
        "combo: resolver, db style, widget faces and factory mode/restricted render (R3)")

    local st_c2 = load_diag({ libstub = function() return nil end })
    local self_c2 = healthy_self()
    self_c2.player_class = "DRUID"
    self_c2.db.profile.DRUID = { show_druid_pips = true, combo_points_style = "pips" }
    run_report(st_c2, self_c2, true)
    eq(find_captured("combo class="),
        "SwedgeTimer diag: combo class=DRUID enabled=yes style=pips widget=no shown=? unknown=? mode=? restricted=?",
        "combo: the druid legacy show_druid_pips tri-state renders when no resolver is loaded (absent widget: mode/restricted ?)")
    self_c2.db.profile.DRUID.show_druid_pips = false
    run_report(st_c2, self_c2, true)
    contains(find_captured("combo class="), "enabled=no",
        "combo: a deliberate legacy off renders no")

    local st_c3 = load_diag({ libstub = function() return nil end })
    local self_c3 = healthy_self()
    self_c3.player_class = "ROGUE"
    self_c3.db.profile.ROGUE = {}
    self_c3.ROGUE.combo_points_enabled = function() error("resolver exploded") end
    run_report(st_c3, self_c3, true)
    contains(find_captured("combo class="), "enabled=?",
        "combo: a throwing resolver degrades the field, not the line")

    -- utility: consumable + racial counts, both race modes.
    local function utility_fixture(signature)
        local st_u = load_diag({ libstub = function() return nil end })
        st_u.utility_hud = {
            CONSUMABLE_SLOTS = {
                { key = "consumable_a" }, { key = "consumable_b" }, { key = "consumable_c" },
            },
            consumable_items_for = function(key)
                return key == "consumable_a" and { 11 } or {}
            end,
            get_slots = function()
                return {
                    { key = "racial_blood_fury", skeleton = false },
                    { key = "racial_berserking", skeleton = true },
                    { key = "freeze_trap" },
                }
            end,
            race_signature = function() return signature end,
            built_race_signature = "Orc|Orc",
            race_rebuilds = 3,
        }
        local self_u = healthy_self()
        self_u.player_class = "ROGUE"
        return st_u, self_u
    end
    local st_u, self_u = utility_fixture("Orc|Orc")
    check(run_report(st_u, self_u, true), "utility fixture: verbose does not throw")
    eq(find_captured("utility class="),
        "SwedgeTimer diag: utility class=ROGUE slots=3 cons_resolved=1 cons_skeleton=2 "
        .. "racial_resolved=1 racial_skeleton=1 race=gated:Orc|Orc built=Orc|Orc rebuilds=3 "
        .. "us2shown=? us2hidden=?",
        "utility: resolved/skeleton counts, gated race mode and rebuild count render (R5); us2 faces ? until UH.update publishes them (P2)")
    local st_u2, self_u2 = utility_fixture(nil)
    run_report(st_u2, self_u2, true)
    contains(find_captured("utility class="), "race=fallback",
        "utility: an unreadable race renders the legacy fallback mode")

    -- migration: latched, unlatched, junk, custom flag name.
    local st_m = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self_m = healthy_self()
    self_m.db.profile.forever_debuff_bars_228 = true
    run_report(st_m, self_m, true)
    eq(find_captured("migration debuffbars228="),
        "SwedgeTimer diag: migration debuffbars228=yes app=no cc=no ccr=no alpha=no hs=no "
        .. "hsc=no siz=no hrh=no uc=no bp=no outline=? rp=? weaveret=no wn=no rec=?",
        "migration: a latched profile renders yes (other latches still read from the same profile)")
    self_m.db.profile.forever_debuff_bars_228 = "junk"
    run_report(st_m, self_m, true)
    contains(find_captured("migration debuffbars228="), "debuffbars228=?",
        "migration: a junk latch value renders ?")
    self_m.FOREVER_DEBUFF_BARS_228_FLAG = "custom_flag_228"
    self_m.db.profile.custom_flag_228 = true
    run_report(st_m, self_m, true)
    contains(find_captured("migration debuffbars228="), "debuffbars228=yes",
        "migration: the addon's own flag constant name is honoured")

    -- Section throw: a throwing merged-slot producer costs only its own token.
    local st_x, self_x = utility_fixture("Orc|Orc")
    st_x.utility_hud.get_slots = function() error("slots exploded") end
    check(run_report(st_x, self_x, true), "section throw: verbose does not throw")
    eq(find_captured("utility=error"), "SwedgeTimer diag: utility=error",
        "section throw: the section degrades to its =error token")
    check(find_captured("migration debuffbars228=") ~= nil,
        "section throw: the builder continues past the failed section (migration still renders)")
    check(find_captured("ids 1310785") ~= nil,
        "section throw: the ids section still renders after the failed section")
end

--=========================================================================================
-- 19. SECRET HARDENING (2.2.8): renderers that used to raise on a secret number and cost
-- their whole line now degrade per-field. Sentinel values + a matching is_secret probe
-- (the section 15 pattern): the client raise is reproduced offline by the probe.
--=========================================================================================
do
    local SECRET_NUMBER = 424242.25
    local function secret_st()
        local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
        st.api = {
            is_secret = function(v) return v == SECRET_NUMBER end,
            get_time = function() return 101.3 end,
        }
        return st
    end
    local function find_captured(needle)
        for i = 1, #captured do
            if captured[i]:find(needle, 1, true) ~= nil then
                return captured[i]
            end
        end
        return nil
    end

    -- window/left: a secret activity window renders ? per field, bar line intact.
    local st = secret_st()
    local self = hand_self("HUNTER", { "mainhand" })
    self.hand_visibility_needs_activity = function() return true end
    self.hand_is_in_use = function() return true end
    self.hand_activity_window = function() return SECRET_NUMBER end
    local mh = bar_state_fixture()
    mh.has_activity = true
    mh.last_activity_at = 100
    mh.activity_source = "cleu"
    self.mainhand = mh
    check(run_report(st, self, true), "secret window: verbose does not throw")
    contains(find_captured("bar mainhand"), "built=yes shown=yes",
        "secret window: the bar line itself survives")
    contains(find_captured("bar mainhand"), "gate=open active=yes win=? left=? src=cleu",
        "secret window: win/left degrade to ? instead of costing the line")

    -- swing wire: a secret counter renders ? inside its triple, flags line intact.
    local self_w = healthy_self()
    self_w.swing_wire_counts = { mainhand = { start = SECRET_NUMBER, update = 2, stop = 1 } }
    check(run_report(st, self_w, true), "secret wire: verbose does not throw")
    contains(find_captured("flags stl_ready="), "wire=mh:?/2/1",
        "secret wire: the secret count is ? and the flags line survives")

    -- ticks: secret ticks/seconds degrade per site; readable sites still render.
    st.diag.tick_sites = {
        mainhand = { ticks = SECRET_NUMBER, seconds = SECRET_NUMBER },
        offhand = { ticks = 3, seconds = 0.25 },
    }
    check(run_report(st, healthy_self(), true), "secret ticks: verbose does not throw")
    local ticks_line = find_captured("ticks on=")
    contains(ticks_line, "mainhand=? offhand=3", "secret ticks: the secret site is ?")
    contains(ticks_line, "cpu=0.25s", "secret ticks: cpu sums only the readable seconds")

    -- quarantine: secret total/counts render ? and sort safely.
    local self_q = healthy_self()
    self_q.bar_hook_errors = {
        count = SECRET_NUMBER,
        by_site = { ["a:one"] = SECRET_NUMBER, ["b:two"] = 2 },
        quarantined = {},
    }
    check(run_report(st, self_q, true), "secret quarantine: verbose does not throw")
    contains(find_captured("quarantine total="), "total=? sites=b:two=2,a:one=?",
        "secret quarantine: total and the secret site render ? in safe order")

    -- ids: secret icon/cast degrade per field; the name still renders.
    local st_i = secret_st()
    st_i.api.GetSpellInfo = function(id)
        if id == 1310785 then
            return "Sniper Shot", nil, SECRET_NUMBER, SECRET_NUMBER, 0, 30, id
        end
        return nil
    end
    st_i.api.is_spell_known = function() return true end
    check(run_report(st_i, healthy_self(), true), "secret ids: verbose does not throw")
    local ids_line = find_captured("ids 1310785")
    contains(ids_line, "name=Sniper Shot", "secret ids: the readable name renders")
    contains(ids_line, "icon=? cast=? known=true", "secret ids: icon/cast degrade to ?")

    -- power: a secret power TYPE renders the restricted face, never a format raise.
    local st_p = secret_st()
    st_p.power_bar = power_fixture()
    st_p.api.UnitPowerType = function() return SECRET_NUMBER, "MANA" end
    st_p.api.GetPlayerPower = function() return 10, 20, false end
    check(run_report(st_p, healthy_self(), true), "secret power type: verbose does not throw")
    contains(find_captured("power ready="), "type=? token=MANA value=restricted fraction=?",
        "secret power type: the restricted face renders instead of a tostring raise")

    -- R2-R5 fields: secret producer values degrade per-field to "?", never throw,
    -- never leak into the line (the secret-state snapshot pin for the new tokens).
    local SECRET_TOKEN = "SECRET_TOKEN_SENTINEL"
    local st_s = load_diag({ libstub = function() return nil end })
    st_s.api = {
        is_secret = function(v) return v == SECRET_NUMBER or v == SECRET_TOKEN end,
        get_time = function() return 101.3 end,
    }
    st_s.hud = { icons = { {} }, created_spec = SECRET_TOKEN }
    st_s.aura_icons = {
        BUFFS = {}, DEBUFFS = {}, MAX_FRAMES = 16, BUFF_MAX_DURATION = 181,
        state = { race_tokens = { file = "Orc", localized = "Orc" }, race_rebuilds = SECRET_NUMBER },
    }
    st_s.utility_hud = {
        CONSUMABLE_SLOTS = {}, consumable_items_for = function() return {} end,
        get_slots = function() return {} end,
        race_signature = function() return "Orc|Orc" end,
        built_race_signature = "Orc|Orc", race_rebuilds = SECRET_NUMBER,
    }
    local self_s = healthy_self()
    self_s.player_class = "ROGUE"
    self_s.db.profile.ROGUE = { combo_points_enabled = true }
    self_s.combo_points_widget = {
        combo_style = "segments", combo_unknown = false,
        combo_mode = SECRET_TOKEN, combo_restricted = SECRET_TOKEN,
        IsShown = function() return true end,
    }
    check(run_report(st_s, self_s, true), "secret R2-R5: verbose does not throw")
    contains(find_captured("hud icons="), "spec=?",
        "secret R2: a secret created_spec renders ?")
    contains(find_captured("auras class="), "rebuilds=?",
        "secret R4: a secret race_rebuilds renders ?")
    contains(find_captured("utility class="), "rebuilds=?",
        "secret R5: a secret race_rebuilds renders ?")
    contains(find_captured("combo class="), "mode=? restricted=?",
        "secret R3: secret combo_mode/combo_restricted render ?")
    check(find_captured("SECRET_TOKEN_SENTINEL") == nil,
        "secret R2-R5: no secret token value leaks into any line")
end

--=========================================================================================
-- 20. PRINT-ONLY PROFILE READS + USERDATA FRAMES (2.2.8): guide_state uses rawget (an
-- AceDB-shaped profile must never gain a phantom class row from a report), and read()
-- accepts userdata so real WoW frames (userdata, not tables) answer bar reads in-client.
--=========================================================================================
do
    local created = 0
    local profile = setmetatable({}, {
        __index = function(t, key)
            created = created + 1
            local row = { nextaction_enabled = true }
            rawset(t, key, row)
            return row
        end,
    })
    for _, token in ipairs({ "WARRIOR", "DRUID", "SHAMAN", "HUNTER", "ROGUE" }) do
        rawset(profile, token, { nextaction_enabled = true })
    end
    local st = load_diag({ st = healthy_st(), libstub = function() return nil end })
    local self = healthy_self()
    self.db = { profile = profile }
    check(run_report(st, self, false), "rawget guides: login report does not throw")
    contains(captured[1], "PALADIN:?", "rawget guides: a missing class row renders ?")
    eq(created, 0, "rawget guides: the report creates no phantom profile row")
    eq(rawget(profile, "PALADIN"), nil, "rawget guides: no PALADIN row was persisted")

    -- A userdata frame (newproxy: the sandbox stand-in for a real WoW frame) must
    -- answer the bar reads instead of degrading the whole line to unbuilt.
    local st_u = load_diag({ st = healthy_st(), libstub = function() return nil end })
    st_u.api = { get_time = function() return 101.3 end }
    local fill = { GetWidth = function() return 10 end }
    local frame = newproxy(true)
    local frame_mt = getmetatable(frame)
    frame_mt.__index = {
        IsVisible = function() return true end,
        IsShown = function() return true end,
        GetAlpha = function() return 1 end,
        GetScript = function(_, kind) return kind == "OnUpdate" and function() end or nil end,
        visuals_frame = { bar = fill },
    }
    local self_u = hand_self("HUNTER", { "mainhand" })
    self_u.mainhand = {
        anchor_frame = { bar_frame = frame },
        start = 100, speed = 2.6, ends_at = 102.6, current_progress = 0.5,
        is_full = false, is_paused = false, engine_dead = false, vf_width = 271,
    }
    check(run_report(st_u, self_u, true), "userdata frame: verbose does not throw")
    local bar_line = nil
    for i = 1, #captured do
        if captured[i]:find("bar mainhand", 1, true) ~= nil then
            bar_line = captured[i]
        end
    end
    contains(bar_line, "built=yes shown=yes", "userdata frame: a real-shaped frame reads built/shown")
    contains(bar_line, "tick=yes", "userdata frame: the OnUpdate probe answers on userdata")
end

--=========================================================================================
-- 21. DIAG EXPANSION P1 CORE HEALTH (2026-12-13): drv driver ages, pbq power-bar
-- private quarantine, libs silent-lib census, trap placed-trap state, the full
-- migration census with recorder outcomes, power restricted/costseg tokens,
-- and error-ring totals. Fixtures pin exact rendered lines; producer-side
-- stamps/counters are pinned in power_bar_state/alert_group_state/
-- options_load_state (the wire is pinned at both ends).
--=========================================================================================
do
    local function find_captured(needle)
        for i = 1, #captured do
            if captured[i]:find(needle, 1, true) ~= nil then
                return captured[i]
            end
        end
        return nil
    end
    local function registry_stub(libs)
        return function(name)
            return libs[name]
        end
    end

    -- Full fixture: every driver present with a readable stamp (or honestly none).
    local libs_registry = {
        ["AceAddon-3.0"] = {},
        ["LibClassicSwingTimerAPI"] = { __st_gate_stub = true },
        ["LibDataBroker-1.1"] = {},
        ["LibSharedMedia-3.0"] = {},
        ["AceConfigRegistry-3.0"] = {},
    }
    local st = load_diag({ libstub = registry_stub(libs_registry) })
    st.api = { get_time = function() return 1000 end }
    st.stance_icon = { ready = true, SCAN_INTERVAL = 1, next_scan_at = 991 }
    st.power_bar = {
        ready = true,
        frame = { IsShown = function() return true end },
        last_tick_at = 995,
        failures = 3,
        quarantined = false,
        last_error = "power_bar.lua:42: boom\nbad thing",
    }
    st.alert_group = { ready = true, last_tick_at = 998, producer_failures = 4 }
    st.cast_bar = { ready = true }
    st.weave_range = { inert = true }
    st.nextaction_ui = {
        frame = {},
        last_compute = 990,
        inputs = { inputs_unknown = true },
    }
    st.utility_hud = { ready = true }
    st.class_tools_hud = {
        ready = true,
        placed_trap = { key = "freeze_trap", start = 980, duration = 60, expires = 1040 },
    }
    local self = healthy_self()
    self.hunter_trap = { key = "immolation_trap", phase = "placed",
        placed_at = 970, duration = 60 }
    check(run_report(st, self, true), "P1 fixture: verbose does not throw")
    eq(find_captured("drv stance="),
        "SwedgeTimer diag: drv stance=yes:10s power=yes:5s alert=yes:2s cast=yes:? "
        .. "weave=inert:? guide=yes:10s uh=yes:? cth=yes:? alertpf=4 gunk=yes",
        "P1 drv: stance age derives from next_scan_at-SCAN_INTERVAL, power/alert/guide "
        .. "read their stamps, stamp-less drivers render ?, alertpf and gunk ride along")
    eq(find_captured("pbq failures="),
        "SwedgeTimer diag: pbq failures=3 quarantined=no "
        .. "err=power_bar.lua:42:_boom_bad_thing",
        "P1 pbq: failures/quarantined read from pb fields, error sanitized one-line")
    eq(find_captured("libs aceaddon="),
        "SwedgeTimer diag: libs aceaddon=present stl=gated lcd=absent ldb=present "
        .. "lsm=present acd=absent acr=present animate=absent anim_calls=0 anim_suppressed=0 anim_fails=0",
        "P1 libs: silent-form census names gated/absent/present per library (P2 anim tallies ride along, zero here)")
    eq(find_captured("trap cth="),
        "SwedgeTimer diag: trap cth=freeze_trap cage=20s cleft=40s "
        .. "hun=immolation_trap hphase=placed hage=30s hleft=30s",
        "P1 trap: CTH placed trap and hunter tracker both render key/age/remaining")

    -- Frozen driver: the same stance stamp at a later build shows a grown age.
    st.api.get_time = function() return 2000 end
    run_report(st, self, true)
    contains(find_captured("drv stance="), "stance=yes:1010s",
        "P1 drv: a frozen stance driver shows a growing age, never a quiet ?")

    -- Never ticked: a ready power bar without a stamp renders age=? (unknown token).
    local st_n = load_diag({ libstub = registry_stub(libs_registry) })
    st_n.api = { get_time = function() return 1000 end }
    st_n.power_bar = { ready = true, frame = {} }
    run_report(st_n, healthy_self(), true)
    contains(find_captured("drv stance="), "power=yes:?",
        "P1 drv: a never-ticked driver renders the unknown age token")
    eq(find_captured("pbq failures="),
        "SwedgeTimer diag: pbq failures=0 quarantined=no err=-",
        "P1 pbq: no failure ever recorded renders failures=0 err=- (nil streak = clean)")

    -- Quarantine latch: threshold-derived even when the flag field is absent.
    st_n.power_bar.failures = 25
    st_n.power_bar.last_error = "kaboom"
    run_report(st_n, healthy_self(), true)
    eq(find_captured("pbq failures="),
        "SwedgeTimer diag: pbq failures=25 quarantined=yes err=kaboom",
        "P1 pbq: failures at the threshold render quarantined=yes")
    st_n.power_bar = nil
    run_report(st_n, healthy_self(), true)
    eq(find_captured("pbq module="), "SwedgeTimer diag: pbq module=no",
        "P1 pbq: an absent power module is named")

    -- Absent everything: the healthy-fixture drv/libs/trap faces.
    local st_a = load_diag({ st = healthy_st(), libstub = function() return nil end })
    run_report(st_a, healthy_self(), true)
    eq(find_captured("drv stance="),
        "SwedgeTimer diag: drv stance=absent:? power=absent:? alert=absent:? cast=absent:? "
        .. "weave=absent:? guide=absent:? uh=absent:? cth=absent:? alertpf=0 gunk=?",
        "P1 drv: absent driver modules render absent:? (never a fake ready)")
    eq(find_captured("trap cth="),
        "SwedgeTimer diag: trap cth=none cage=? cleft=? hun=none hphase=- hage=? hleft=?",
        "P1 trap: no placed trap anywhere renders the none face")

    -- LibStub missing or throwing: every census token degrades to ?, never a throw.
    local st_l = load_diag()
    run_report(st_l, healthy_self(), true)
    contains(find_captured("libs aceaddon="), "acd=? acr=? animate=?",
        "P1 libs: a missing LibStub renders ? per library")
    local st_lt = load_diag({ libstub = function() error("stub boom") end })
    check(run_report(st_lt, healthy_self(), true), "P1 libs: a throwing LibStub never throws the report")
    contains(find_captured("libs aceaddon="), "stl=?",
        "P1 libs: a throwing LibStub probe renders ?")

    -- Migration census + recorder outcomes on one fixture profile.
    local st_m = load_diag({ libstub = function() return nil end })
    local self_m = healthy_self()
    self_m.player_class = "ROGUE"
    self_m.RANGED_PLACEMENT_VERSION = 2
    self_m.db.profile.appearance_defaults_213 = true
    self_m.db.profile.whats_new_seen_version = "9.9.9"
    self_m.db.profile.ROGUE = { ranged_placement_213 = 2 }
    self_m.migration_outcomes = {
        appearance = "ok",
        outline = "ok",
        sizing = "fail",
        ["sizing:err"] = "boom\nbad",
    }
    run_report(st_m, self_m, true)
    eq(find_captured("migration debuffbars228="),
        "SwedgeTimer diag: migration debuffbars228=no app=yes cc=no ccr=no alpha=no hs=no "
        .. "hsc=no siz=no hrh=no uc=no bp=no outline=ok rp=yes weaveret=no wn=yes "
        .. "recok=2 recfail=1 fails=sizing:boom_bad",
        "P1 migration: latches and recorder outcomes render together (failures listed, "
        .. "successes counted)")

    -- Power restricted/costseg tokens from a populated last_state.
    local st_p = load_diag({ libstub = function() return nil end })
    st_p.api = {
        UnitPowerType = function() return 0, "MANA" end,
        GetPlayerPower = function() return 1, 2, true end,
    }
    st_p.power_bar = {
        ready = true,
        frame = {
            IsVisible = function() return true end,
            IsShown = function() return true end,
            GetWidth = function() return 275 end,
            GetHeight = function() return 14 end,
            costseg = { IsShown = function() return true end },
        },
        last_state = {
            why = nil,
            anchor_hand = "offhand",
            restricted = true,
            costseg_mode = "percent",
            class_db = { power_bar_costseg_enabled = true },
        },
    }
    run_report(st_p, healthy_self(), true)
    contains(find_captured("power ready="),
        "restricted=yes costseg=percent costseg_on=yes costseg_shown=yes",
        "P1 power: restricted flag, costseg mode/toggle/visibility render from last_state")

    -- Error-ring totals: ten records into an eight-deep ring.
    local st_e = load_diag({ libstub = function() return nil end })
    st_e.diag.error_ring = {}
    for i = 1, 10 do
        st_e.diag.record_error("e" .. tostring(i))
    end
    eq(st_e.diag.error_total, 10, "P1 errors: record_error counts every record")
    eq(st_e.diag.error_dropped, 2, "P1 errors: evictions count as dropped")
    run_report(st_e, healthy_self(), true)
    eq(find_captured("errors total="),
        "SwedgeTimer diag: errors total=10 dropped=2 installed=no shown=8 attempted=no install_ok=?",
        "P1 errors: the summary line names total/dropped/installed/shown (P2 attempted/install_ok ride along)")
    contains(find_captured("errors [1]="), "errors [1]=e3",
        "P1 errors: entries still print oldest-first after the summary")

    -- Secret stamps degrade to ? ages without throwing (the §19 pattern).
    local SECRET_STAMP = 424242.25
    local st_s = load_diag({ libstub = function() return nil end })
    st_s.api = {
        is_secret = function(v) return v == SECRET_STAMP end,
        get_time = function() return SECRET_STAMP end,
    }
    st_s.stance_icon = { ready = true, SCAN_INTERVAL = 1, next_scan_at = SECRET_STAMP }
    st_s.power_bar = { ready = true, frame = {}, last_tick_at = SECRET_STAMP }
    check(run_report(st_s, healthy_self(), true), "P1 secret stamps: verbose does not throw")
    contains(find_captured("drv stance="), "stance=yes:?",
        "P1 secret stamps: a secret stamp renders age=? (never arithmetic on it)")
    contains(find_captured("drv stance="), "power=yes:?",
        "P1 secret stamps: a secret power stamp renders age=?")

    -- Hostile driver modules degrade per-field; the builder never throws.
    local st_h = load_diag({ libstub = function() return nil end })
    local hostile = setmetatable({}, { __index = function() error("hostile module") end })
    st_h.stance_icon = hostile
    st_h.power_bar = hostile
    st_h.class_tools_hud = hostile
    check(run_report(st_h, healthy_self(), true),
        "P1 hostile modules: verbose does not throw")

    -- Wiring pins: each new section is built under its own pcall in collect_lines.
    local diag_src = read("diag.lua")
    check(diag_src:find("pcall(drv_line, self)", 1, true) ~= nil,
        "P1 wiring: the drv section runs under its section pcall")
    check(diag_src:find("pcall(pbq_line)", 1, true) ~= nil,
        "P1 wiring: the pbq section runs under its section pcall")
    check(diag_src:find("pcall(libs_line, self)", 1, true) ~= nil,
        "P1 wiring: the libs section runs under its section pcall")
    check(diag_src:find("pcall(trap_line, self)", 1, true) ~= nil,
        "P1 wiring: the trap section runs under its section pcall")
end

--=========================================================================================
-- 22. DIAG EXPANSION P2 PER-CLASS + FACES (2026-12-13): guide2 reason latch,
-- per-class tracker lines (war/pal/sha/dru/rog/hun), cth2 faces, stance
-- published face, castbar face, alert faces, enchant tri-state, profile
-- sanity, qerr last-error token, anim tallies on the libs line, install
-- outcome tokens. Producer-side stores are pinned in the home suites; this
-- section pins the diag readers against seeded sandbox state.
--=========================================================================================
do
    local function find_captured(needle)
        for i = 1, #captured do
            if captured[i]:find(needle, 1, true) ~= nil then
                return captured[i]
            end
        end
        return nil
    end

    -- guide2: never gathered + no player class = the honest ? face.
    local st = load_diag({ libstub = function() return nil end })
    run_report(st, healthy_self(), true)
    eq(find_captured("guide2 class="),
        "SwedgeTimer diag: guide2 class=? unknown=? reason=- counts=? action=- hold=?",
        "P2 guide2: no player class / never gathered renders the ? face")
    eq(find_captured("class2 na"), "SwedgeTimer diag: class2 na",
        "P2 class section: no player class renders na")
    eq(find_captured("cth2 module="), "SwedgeTimer diag: cth2 module=no",
        "P2 cth2: an absent class-tools module is named")
    eq(find_captured("stance module="), "SwedgeTimer diag: stance module=no",
        "P2 stance: an absent stance module is named")
    eq(find_captured("castbar module="), "SwedgeTimer diag: castbar module=no",
        "P2 castbar: an absent cast-bar module is named")
    eq(find_captured("alerts module="), "SwedgeTimer diag: alerts module=no",
        "P2 alerts: an absent alert-group module is named")
    eq(find_captured("ench mh="), "SwedgeTimer diag: ench mh=unknown oh=unknown",
        "P2 ench: no accessor answers unknown per hand (never fake absent)")

    -- guide2 latch + last-emitted action/hold.
    local st_g = load_diag({ libstub = function() return nil end })
    st_g.nextaction_ui = { out = { action = "slam", hold = true } }
    local self_g = healthy_self()
    self_g.player_class = "WARRIOR"
    self_g.WARRIOR.guide_unknown_diag = {
        reason = "cd", last_reason = "cd", unknown_count = 4,
        counts = { cd = 3, power = 1, hp = 2, aura = 5, swing = 1, engine = 1, unknown = 1 },
    }
    run_report(st_g, self_g, true)
    eq(find_captured("guide2 class="),
        "SwedgeTimer diag: guide2 class=WARRIOR unknown=yes reason=cd counts=cd:3,power:1,hp:2,aura:5,swing:1,engine:1,unknown:1 action=slam hold=yes",
        "P2 guide2: latched reason, per-reason counts and last action/hold render")
    self_g.WARRIOR.guide_unknown_diag = { counts = {}, unknown_count = 4, last_reason = "cd" }
    run_report(st_g, self_g, true)
    eq(find_captured("guide2 class="),
        "SwedgeTimer diag: guide2 class=WARRIOR unknown=no reason=- counts=none action=slam hold=yes",
        "P2 guide2: a known gather renders unknown=no with the lifetime counts kept")

    -- Per-class tracker lines against seeded ST fields (clock pinned at 1000).
    local function class_fixture(class)
        local st_c = load_diag({ libstub = function() return nil end })
        st_c.api = { get_time = function() return 1000 end }
        local self_c = healthy_self()
        self_c.player_class = class
        return st_c, self_c
    end

    local st_w, self_w = class_fixture("WARRIOR")
    self_w.warrior_slam_casting = true
    self_w.warrior_overpower_proc_until = 1005
    self_w.warrior_battle_shout_expires = 1120
    self_w.warrior_commanding_expires = 1060
    self_w.warrior_desync_verdict = "in-sync"
    self_w.hs_queued = true
    self_w.cleave_queued = false
    run_report(st_w, self_w, true)
    eq(find_captured(" war slam="),
        "SwedgeTimer diag: war slam=yes op_left=5s shout_b=120s shout_c=60s desync=in-sync hs=yes cleave=no",
        "P2 war: slam/op/shout expiries/desync/queues render from ST fields")

    local st_p, self_p = class_fixture("PALADIN")
    self_p.twist_score_attempts = 7
    self_p.twist_score_successes = 5
    self_p.twist_attempt_pending = true
    self_p.twist_impossible = false
    self_p.twist_active_seals_count = 2
    self_p.db.profile.PALADIN.twist_score_persist = true
    run_report(st_p, self_p, true)
    eq(find_captured(" pal att="),
        "SwedgeTimer diag: pal att=7 succ=5 persist=yes pending=yes impossible=no seals=2",
        "P2 pal: twist score/persist/pending/impossible/seals render")

    local st_s, self_s = class_fixture("SHAMAN")
    self_s.weave_mw_stacks = 3
    self_s.weave_mw_observed = true
    self_s.weave_storm_active = true
    self_s.weave_windfury_active = false
    self_s.weave_flurry_stacks = 2
    self_s.weave_shield_type = "lightning"
    self_s.weave_imbue_mh_present = true
    self_s.weave_imbue_oh_present = false
    self_s.weave_twist_last_drop = 970
    run_report(st_s, self_s, true)
    eq(find_captured(" sha mw="),
        "SwedgeTimer diag: sha mw=3 mw_unknown=no storm=present wf=no flurry=2 shield=lightning imbue_mh=present imbue_oh=absent drop_age=30s",
        "P2 sha: MW/storm/windfury/flurry/shield/imbue tri-states render")
    self_s.weave_mw_stacks = nil
    self_s.weave_storm_active = nil
    run_report(st_s, self_s, true)
    contains(find_captured(" sha mw="), "mw=? mw_unknown=yes storm=unknown",
        "P2 sha: a nil MW after observation is unknown (never a fake 0); storm nil is unknown")

    local st_d, self_d = class_fixture("DRUID")
    st_d.nextaction_ui = { inputs = { omen_icd_ready = true } }
    self_d.form_index = 3
    self_d.druid_energy_anchor = 990
    self_d.druid_last_power_type = 3
    run_report(st_d, self_d, true)
    eq(find_captured(" dru form="),
        "SwedgeTimer diag: dru form=3 anchor_age=10s powertype=3 omen=ready",
        "P2 dru: form/anchor age/power type/omen render")

    local st_r, self_r = class_fixture("ROGUE")
    self_r.rogue_tick_unknown = true
    self_r.rogue_tick_in = 1.5
    self_r.rogue_riposte_alert_until = 1004
    self_r.rogue_poison_mh_present = true
    self_r.rogue_poison_oh_present = nil
    run_report(st_r, self_r, true)
    eq(find_captured(" rog tick_unknown="),
        "SwedgeTimer diag: rog tick_unknown=yes tick_in=1.50 riposte_left=4s poison_mh=present poison_oh=unknown",
        "P2 rog: tick ambiguity/tick-in/riposte/poison tri-state render")

    local st_h, self_h = class_fixture("HUNTER")
    st_h.hunter_ui = {
        cast_key = "Steady Shot|1234", pet_low_state = "low", pet_low_pct = 0.4,
        pet_feed_state = "mad", pet_feed_happiness = 1,
        ammo_state = "ready", ammo_count = 37,
        zone_state = "sweet", zone_tier = "exact", zone_yards = 20,
    }
    st_h.nextaction_ui = { inputs = { hawk_active_count = 1 } }
    self_h.hunter_trap = { key = "freezing", phase = "placed" }
    run_report(st_h, self_h, true)
    eq(find_captured(" hun cast="),
        "SwedgeTimer diag: hun cast=1234 petlow=low petpct=0.40 petfeed=mad happy=1 ammo=ready ammo_n=37 trap=freezing hphase=placed zone=sweet tier=exact yards=20.00 hawk=1",
        "P2 hun: cast id/pet-low/feed/happiness/ammo/trap/range/hawk render")

    -- cth2 / stance / castbar / alerts faces.
    local st_f = load_diag({ libstub = function() return nil end })
    st_f.class_tools_hud = {
        icons = { {}, {} },
        face_counts = { shown = 1, hidden = 1, totem = 1, trap = 0, aura = 0, spell = 0, unknown = 0 },
    }
    st_f.stance_icon = { ready = true, last_state = "bear", last_count = 2 }
    st_f.cast_bar = { ready = true, last_state = { mode = "numeric", spell_id = 1234, class = "SHAMAN" } }
    st_f.alert_group = {
        last_transient_key = "op", last_persistent_keys = { "mend", "enchant" },
        sound_ok = 3, sound_fail = 1,
    }
    run_report(st_f, healthy_self(), true)
    eq(find_captured("cth2 slots="),
        "SwedgeTimer diag: cth2 slots=2 shown=1 hidden=1 totem=1 trap=0 aura=0 spell=0 unknown=0",
        "P2 cth2: producer face recount renders beside the slot count")
    eq(find_captured("stance ready="),
        "SwedgeTimer diag: stance ready=yes state=bear count=2",
        "P2 stance: published state/count render")
    eq(find_captured("castbar mode="),
        "SwedgeTimer diag: castbar mode=numeric why=- spell=1234 class=SHAMAN",
        "P2 castbar: last_state mode/spell/class render")
    eq(find_captured("alerts transient="),
        "SwedgeTimer diag: alerts transient=op persistent=2 keys=mend,enchant sound_ok=3 sound_fail=1",
        "P2 alerts: zone faces and sound tallies render")

    -- Never-ticked cast bar + quiet alert faces.
    local st_q = load_diag({ libstub = function() return nil end })
    st_q.cast_bar = { ready = true }
    st_q.alert_group = { ready = true, last_persistent_keys = {} }
    run_report(st_q, healthy_self(), true)
    eq(find_captured("castbar mode="),
        "SwedgeTimer diag: castbar mode=? why=never-ticked spell=- class=?",
        "P2 castbar: no tick yet renders the never-ticked face")
    eq(find_captured("alerts transient="),
        "SwedgeTimer diag: alerts transient=none persistent=0 keys=none sound_ok=0 sound_fail=0",
        "P2 alerts: a ticked-quiet alert group renders none faces with zero tallies")

    -- ench accessor tri-state (diag-build live reads).
    local st_e = load_diag({ libstub = function() return nil end })
    st_e.api = {
        GetWeaponEnchantDetails = function(slot)
            if slot == "mainhand" then
                return { present = true }
            end
            return nil
        end,
    }
    run_report(st_e, healthy_self(), true)
    eq(find_captured("ench mh="), "SwedgeTimer diag: ench mh=present oh=unknown",
        "P2 ench: accessor present renders present; nil slot renders unknown")

    -- profile sanity: healthy rows, then latch keys as the unknown sample.
    local st_pr = load_diag({ libstub = function() return nil end })
    run_report(st_pr, healthy_self(), true)
    eq(find_captured("profile classes="),
        "SwedgeTimer diag: profile classes=6/6 rootkeys=6 unknown=none",
        "P2 profile: six class rows over six root keys render clean")
    local self_pr = healthy_self()
    self_pr.db.profile.forever_debuff_bars_228 = true
    self_pr.db.profile.whats_new_seen_version = "2.2.8"
    run_report(st_pr, self_pr, true)
    eq(find_captured("profile classes="),
        "SwedgeTimer diag: profile classes=6/6 rootkeys=8 unknown=forever_debuff_bars_228,whats_new_seen_version",
        "P2 profile: non-class root keys list sorted (the migration latch census surface)")

    -- qerr: guard last_err store beside the top site.
    local self_q = healthy_self()
    self_q.bar_hook_errors = {
        count = 2, by_site = { ["hud:cs"] = 2 }, quarantined = {},
        last_err = { ["hud:cs"] = "boom\nbad" },
    }
    run_report(st_pr, self_q, true)
    contains(find_captured("quarantine total="), "qerr=hud:cs:boom_bad",
        "P2 qerr: the top site's last failure renders sanitized one-line")

    -- anim tallies ride the libs line.
    local self_a = healthy_self()
    self_a._anim_diag = { calls = 4, suppressed = 1, fails = 2 }
    run_report(st_pr, self_a, true)
    contains(find_captured("libs aceaddon="), "anim_calls=4 anim_suppressed=1 anim_fails=2",
        "P2 anim: animate-door tallies render on the libs line")

    -- hud2 enumeration: shown/hidden/unknown/trinket faces.
    local st_hu = load_diag({ libstub = function() return nil end })
    st_hu.hud = { icons = {
        { slot = { inv_slot = 13 }, IsShown = function() return true end },
        { IsShown = function() return false end },
        {},
    } }
    run_report(st_hu, healthy_self(), true)
    contains(find_captured("hud icons="), "icons=3 spec=? shown=1 hidden=1 unknown=1 trinket=1",
        "P2 hud2: diag-build face enumeration partitions shown/hidden/unknown + trinkets")

    -- util2 faces read the producer recount.
    local st_u = load_diag({ libstub = function() return nil end })
    st_u.utility_hud = { face_counts = { shown = 2, hidden = 1 } }
    local self_u = healthy_self()
    self_u.player_class = "ROGUE"
    run_report(st_u, self_u, true)
    contains(find_captured("utility class="), "us2shown=2 us2hidden=1",
        "P2 util2: UH.face_counts renders on the utility line")

    -- Hostile P2 modules degrade per section; the builder never throws.
    local st_ho = load_diag({ libstub = function() return nil end })
    local hostile = setmetatable({}, { __index = function() error("hostile module") end })
    st_ho.stance_icon = hostile
    st_ho.cast_bar = hostile
    st_ho.alert_group = hostile
    st_ho.class_tools_hud = hostile
    check(run_report(st_ho, healthy_self(), true),
        "P2 hostile modules: verbose does not throw")

    -- Wiring pins: each P2 section runs under its own collect_lines pcall.
    local diag_src = read("diag.lua")
    local wiring = {
        { "pcall(guide2_line, self)", "guide2" },
        { "pcall(class_section_line, self)", "class section" },
        { "pcall(cth2_line)", "cth2" },
        { "pcall(stance_line)", "stance" },
        { "pcall(castbar_line)", "castbar" },
        { "pcall(alerts_line)", "alerts" },
        { "pcall(ench_line)", "ench" },
        { "pcall(profile_line, self)", "profile" },
    }
    for i = 1, #wiring do
        check(diag_src:find(wiring[i][1], 1, true) ~= nil,
            "P2 wiring: the " .. wiring[i][2] .. " section runs under its section pcall")
    end
end
if failures == 0 then
    print("PASS  diag_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  diag_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end
