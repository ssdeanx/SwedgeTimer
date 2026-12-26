-- tests/main_init_state.lua: offline execution tests for main.lua's runtime
-- initialisation and event dispatch over the real compat.lua + utils.lua in a sandbox.
--
-- main.lua's init arc was previously only checked as TEXT by tests/wiring_check.lua:
-- nothing executed the 5 s init deadline, the late-library recovery path, or the AceEvent
-- dispatch that once shifted every argument when the event name was dropped. This suite
-- loads the real main.lua under setfenv with the same mirroring discipline as
-- tests/hunter_state.lua / tests/practice_ui_state.lua (compat.lua reads several legacy
-- globals through rawget(_G)), and stubs the addon's external surface (Ace mixins, the
-- dependent libraries, bars.lua / config.lua / classes) so main.lua's calls into them
-- are observable.
--
-- Covered here:
--   1. The init deadline: LibRangeCheck never reports -> the captured C_Timer.After(5)
--      callback flips lrc_unavailable, prints exactly one notice, and init proceeds
--      exactly once. The both-never-ready variant swaps the engine for the stand-in.
--   2. The late-library recovery: a CHECKERS_CHANGED after the deadline lifts the
--      disable and brings the range finders up without a second initialisation.
--   3. Normal init in both callback orders: no notice, init once, and a later deadline
--      firing is a no-op.
--   4. Dispatch arg convention: the class hooks receive the EVENT NAME first, for the
--      spellcast chain and CLEU (the historical arg-shift bug class), plus the library
--      callbacks that were registered with callback_event_handler.
--   5. Init-order guards: the pre-init handlers do nothing and never touch frames or
--      class hooks, while the same dispatch works after init (the guards are the gate).
--   6. Swing-engine selection: vendored library / Forever source / inert stand-in, and
--      st.swing_engine's value for each (the diag line depends on it).
--   7. /st chat-command routing through the captured RegisterChatCommand handler.
--   8. Idempotence: late reports, repeated deadline firings, and double callbacks never
--      re-run init.
--   9. Defect pin (FOUND BY THIS SUITE, fixed in main.lua): init used to crash with
--      "attempt to perform arithmetic on a nil value" when LibGlobalCooldown had never
--      reported its gcd lengths - the exact situation the deadline rescue documents
--      ("a library that never reports ready"). The gcd bases now fall back to the
--      documented 1.5 s pre-report default.
--  10. rf_update's bounded dead-man (M1/M2): a throwing LRC poll (checker call or
--      GetRange) retries with backoff up to RF_MAX_POLL_FAILURES consecutive throws,
--      then disables range checking through the shared one-time notice and stops the
--      retry loop without erroring; a successful poll resets the streak; a checker that
--      never resolves is capped instead of re-arming forever. Also covers the init-poll
--      failure, where the disable must not double-print the deadline notice.
--  4c. Callback fan-out isolation (H3): a throwing lib callback is contained, counted
--      and reported once, and the handlers keep working after it.
--  11. Completion flash on a superseded Forever cycle (14c): the Forever engine's
--      START flashes when it lands on a live previous cycle; first-after-stop,
--      paused, synthetic-axis and classic STARTs never flash; the extra-attack
--      suppression pairing consumes without flashing.
-- Run from the repo root: lua5.1 tests/main_init_state.lua  (any cwd works).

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
local function near(got, want, label)
    checks = checks + 1
    if type(got) ~= "number" or math.abs(got - want) > 1e-9 then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end
local function contains(text, needle, label)
    check(type(text) == "string" and text:find(needle, 1, true) ~= nil,
        label .. "  (expected '" .. tostring(needle) .. "' in '" .. tostring(text) .. "')")
end
-- Reads a repo file as text (the static pins read main.lua itself).
local function read(path)
    local f = assert(io.open(ROOT .. path, "r"))
    local text = f:read("*a")
    f:close()
    return text
end
-- Positional argument capture (Lua 5.1 has no table.pack; main.lua defines its own).
local function capture_args(...)
    return { n = select("#", ...), ... }
end

-- The class hooks main.lua dispatches into. classes/<class>.lua attaches these to
-- ST.PALADIN (created empty by main.lua at load); the fixture replaces every one with a
-- counter so the dispatch arg lists are observable.
local HOOK_NAMES = {
    "post_init", "on_spellcast_event", "on_combat_log_unfiltered",
    "on_spellcast_succeeded", "on_spellcast_failed_quiet",
    "on_current_spell_cast_changed", "on_aura_change", "on_combat_exit",
    "on_talents_changed", "on_rage_update", "on_cooldown_update",
    "on_autorrepeat_event",
}

--=========================================================================================
-- Sandbox builder
--=========================================================================================
-- One throwaway client per call. opts:
--   engine       "vendored" (default) | "forever" | "forever-inert" | "absent"
--   project      WOW_PROJECT_ID (default 11 = Wrath)
--   interface    GetBuildInfo's toc (default 38002)
--   report_login false skips the LibGlobalCooldown PLAYER_LOGIN report in boot()
--   class        the class token the client plays (default PALADIN). F2: a class
--                whose class_hands list holds "offhand" (WARRIOR, ROGUE, HUNTER,
--                SHAMAN) is needed to exercise the offhand bar paths - a paladin
--                or a druid has an offhand weapon but no offhand bar.
--   use_offhand  true makes UnitAttackSpeed report an offhand speed, i.e. the
--                player has an offhand weapon (the probe check_weapons reads).
local function build(opts)
    opts = opts or {}
    local engine_mode = opts.engine or "vendored"
    local class_token = opts.class or "PALADIN"
    local class_pretty = class_token:sub(1, 1):upper() .. class_token:sub(2):lower()

    local sb = {
        clock = 100,
        notices = {},        -- self:Print captures (the init_libs notices)
        chatter = {},        -- DEFAULT_CHAT_FRAME:AddMessage captures
        -- Every call that reaches the CLIENT's global print (not the addon's chat path)
        -- lands here. The sandbox has no global print of its own, so this spy is what
        -- turns "the module printed through the global" into an assertion instead of
        -- stray console output - see section 18.
        raw_prints = {},
        after = {},          -- captured C_Timer.After timers
        new_timers = {},     -- captured C_Timer.NewTimer timers
        events = {},         -- RegisterEvent captures
        unit_events = {},    -- RegisterUnitEvent captures
        commands = {},       -- RegisterChatCommand captures
        lrc_cb = {},
        lgc_cb = {},
        llm_cb = {},
        stl_cb = {},         -- callbacks on the vendored engine
        source_cb = {},      -- callbacks on the Forever source
        lsm = {},
        acedb_new = {},
        acd_opened = {},
        touches = {},        -- every frame-method call, in order
        hooks = {},          -- class hook call counts
        hook_args = {},      -- class hook argument captures
        hook_order = {},     -- activation vs class post_init, in call order
        class_loaded = 0,    -- the class loader's call count
        counts = {},         -- fixture-level counters
        lrc_stats = { harm_max = 0, harm_min = 0, range = 0 },
        checker_calls = 0,
        in_melee = true,     -- what the LRC checker stub answers
        target_yards = 12,   -- exact yards api.UnitDistance reports (nil = unknown)
        target_exists = true, -- UnitExists("target") answer (range tests script a target)
        unit_distance_calls = 0,
        use_offhand = opts.use_offhand == true,
        diag = { calls = 0, verbose_calls = 0, installs = 0, uninstalls = 0 },
        engine_mode = engine_mode,
    }
    local function bump(key)
        sb.counts[key] = (sb.counts[key] or 0) + 1
    end

    -- The live range checker the LRC stub hands out (melee and ranged both).
    sb.checker = function(unit)
        sb.checker_calls = sb.checker_calls + 1
        return sb.in_melee
    end

    -- Frame stub: every call is recorded so the init-order guards can assert that a
    -- pre-init handler never touched a frame. Only the members main.lua's own code
    -- paths call are real; data fields stay plain values.
    local function make_frame(label)
        local f = { label = label, scripts = {}, shown = false, unit_events = {} }
        local function touch(op)
            sb.touches[#sb.touches + 1] = label .. ":" .. op
        end
        function f:SetScript(event, fn)
            touch("SetScript(" .. tostring(event) .. ")")
            self.scripts[event] = fn
        end
        function f:GetScript(event) return self.scripts[event] end
        function f:Show() self.shown = true; touch("Show") end
        function f:Hide() self.shown = false; touch("Hide") end
        function f:IsShown() return self.shown end
        function f:SetMovable(v) touch("SetMovable(" .. tostring(v) .. ")") end
        function f:EnableMouse(v) touch("EnableMouse") end
        function f:SetAlpha(v) touch("SetAlpha") end
        function f:SetPoint(...) touch("SetPoint") end
        function f:ClearAllPoints() touch("ClearAllPoints") end
        function f:RegisterUnitEvent(event, unit)
            self.unit_events[#self.unit_events + 1] = { event = event, unit = unit }
            touch("RegisterUnitEvent(" .. tostring(event) .. ")")
        end
        function f:SetWidth(w) touch("SetWidth") end
        function f:SetHeight(h) touch("SetHeight") end
        function f:RegisterForDrag(...) touch("RegisterForDrag") end
        return f
    end
    sb.make_frame = make_frame

    -- The addon object LibStub("AceAddon-3.0"):NewAddon returns: the Ace mixin surface
    -- main.lua calls (AceConsole Print, AceEvent RegisterEvent, AceConsole commands).
    -- main.lua itself then attaches every handler it defines.
    local ST = {}
    function ST:RegisterEvent(event) sb.events[event] = (sb.events[event] or 0) + 1 end
    function ST:RegisterUnitEvent(event) sb.unit_events[event] = (sb.unit_events[event] or 0) + 1 end
    function ST:RegisterChatCommand(command, method) sb.commands[command] = method end
    function ST:Print(msg) sb.notices[#sb.notices + 1] = tostring(msg) end

    -- Library fixtures ------------------------------------------------------------------
    local LRC = {
        CHECKERS_CHANGED = "CHECKERS_CHANGED",
        MeleeRange = -1,
        RegisterCallback = function(_, event, fn) sb.lrc_cb[event] = fn end,
        GetHarmMaxChecker = function(_, range)
            sb.lrc_stats.harm_max = sb.lrc_stats.harm_max + 1
            return sb.checker
        end,
        GetHarmMinChecker = function(_, range)
            sb.lrc_stats.harm_min = sb.lrc_stats.harm_min + 1
            return sb.checker
        end,
        GetRange = function(_, unit)
            sb.lrc_stats.range = sb.lrc_stats.range + 1
            return 0, 8
        end,
    }
    local LLM = {
        LATENCY_CHANGED = "LATENCY_CHANGED",
        RegisterCallback = function(_, event, fn) sb.llm_cb[event] = fn end,
    }
    local LGC = {
        GCD_STARTED = "GCD_STARTED",
        GCD_OVER = "GCD_OVER",
        GCD_DURATIONS_UPDATED = "GCD_DURATIONS_UPDATED",
        GCD_OBJECT_STARTED = "GCD_OBJECT_STARTED",
        GCD_OBJECT_OVER = "GCD_OBJECT_OVER",
        RegisterCallback = function(_, event, fn) sb.lgc_cb[event] = fn end,
    }
    sb.LRC, sb.LLM, sb.LGC = LRC, LLM, LGC

    local LSM = {
        Register = function(_, mediatype, key, path)
            sb.lsm[#sb.lsm + 1] = { media = mediatype, key = key, path = path }
        end,
        Fetch = function() return nil end,
    }
    local LWIN = { OnMouseWheel = function() end }

    local vendored_engine = {
        RegisterCallback = function(_, event, fn) sb.stl_cb[event] = fn end,
        UnregisterCallback = function() end,
        SwingTimerInfo = function(_, hand)
            bump("stl_info")
            return 2.6, sb.clock + 2.6, sb.clock
        end,
    }
    local source_engine = {
        available = engine_mode == "forever",
        RegisterCallback = function(_, event, fn) sb.source_cb[event] = fn end,
        UnregisterCallback = function() end,
        SwingTimerInfo = function(_, hand)
            bump("source_info")
            return 3.4, sb.clock + 3.4, sb.clock
        end,
    }

    -- The addon database AceDB would have built (config.lua's defaults are irrelevant
    -- here; only the keys main.lua's own code reads appear).
    local class_db = {
        class_enabled = true,
        timers_locked = false,
        enable_spec1 = true,
        enable_spec2 = true,
        form_vis_normal = true,
    }
    local function make_hand_db()
        return { enabled = true, dim_oor = false, dim_alpha = 0.5 }
    end
    class_db.mainhand = make_hand_db()
    class_db.offhand = make_hand_db()
    class_db.ranged = make_hand_db()
    local profile = {
        welcome_message = false,
        latency_scale_factor = 1,
        latency_linear_offset = 0,
        gcd_marker_offset_mode = "Off",
    }
    profile[class_token] = class_db
    sb.db = { profile = profile, profilename = "Default" }
    sb.profile = profile
    sb.class_db = class_db

    local AC = { RegisterOptionsTable = function() bump("ac_register") end }
    local ACD = {
        AddToBlizOptions = function() bump("acd_bliz") end,
        Open = function(_, name) sb.acd_opened[#sb.acd_opened + 1] = name end,
    }
    local ACDO = { GetOptionsTable = function() return {} end }
    local ACE_DB = {
        New = function(_, name, defaults)
            sb.acedb_new[#sb.acedb_new + 1] = { name = name, defaults = defaults }
            return sb.db
        end,
    }

    local env = setmetatable({}, { __index = _G })
    -- WoW client secret-value access probes: the hardening calls these directly.
    env.canaccessvalue = function(value)
        local probe = env.issecretvalue
        return not (probe and probe(value))
    end
    env.canaccessallvalues = function(...)
        local probe = env.issecretvalue
        for i = 1, select("#", ...) do
            if probe and probe((select(i, ...))) then return false end
        end
        return true
    end
    env.WOW_PROJECT_ID = opts.project or 11
    env.WOW_PROJECT_CLASSIC = 2
    env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    env.WOW_PROJECT_WRATH_CLASSIC = 11
    env.WOW_PROJECT_CATACLYSM_CLASSIC = 14
    env.WOW_PROJECT_MISTS_CLASSIC = 19
    env.WOW_PROJECT_MAINLINE = 1
    env.WOW_PROJECT_FOREVER = 18
    -- main.lua defines table.pack at load: give the sandbox its own facade so the
    -- shared _G.table is not written to.
    env.table = setmetatable({}, { __index = _G.table })
    env.GetTime = function() return sb.clock end
    env.GetTimePreciseSec = function() return sb.clock end
    -- Exact target distance (compat.api.UnitDistance's source; R1). The flag is the
    -- client's "the reading was actually checked" bit: false (or nil yards) = unknown.
    env.UnitDistanceSquared = function(unit)
        sb.unit_distance_calls = sb.unit_distance_calls + 1
        if sb.target_yards == nil then
            return 0, false
        end
        return sb.target_yards * sb.target_yards, true
    end
    -- The live pull clock's source (BS-8 item 2): the player's target casting (the
    -- pre-pull projection reads the cast's end), and the two guards a pull needs -
    -- a group and an instance. opts.target_casting / cast_end_ms script the cast;
    -- opts.in_group / opts.in_instance script the guards.
    env.UnitCastingInfo = function(unit)
        if unit ~= "target" or not opts.target_casting then
            return nil
        end
        return "Some Boss Spell", nil, nil, 0, opts.cast_end_ms or 0, false, nil, false, 1234
    end
    env.IsInGroup = function() return opts.in_group ~= false end
    env.IsInInstance = function() return opts.in_instance ~= false end
    env.GetBuildInfo = function() return "3.3.5", "12340", "today", opts.interface or 38002 end
    env.floor = math.floor
    env.UnitClass = function() return class_pretty, class_token end
    env.UnitGUID = function() return "Player-0000-0001" end
    env.UnitExists = function(unit) return unit == "target" and sb.target_exists == true end
    env.UnitCanAttack = function() return false end
    env.GetActiveTalentGroup = function() return 1 end
    env.GetShapeshiftForm = function() return 0 end
    env.IsCurrentSpell = function() return false end
    env.UnitAttackSpeed = function(unit)
        bump("attack_speed")
        return 3.6, sb.use_offhand and 1.5 or 0
    end
    env.UnitRangedDamage = function() return 0 end
    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, msg) sb.chatter[#sb.chatter + 1] = tostring(msg) end,
    }
    -- The client's global print, spied. The addon's chat path is st.utils.print_msg
    -- (utils.lua -> DEFAULT_CHAT_FRAME:AddMessage), so a module that reaches the global
    -- instead shows up here - and never as stray console output.
    env.print = function(...)
        local first = select(1, ...)
        sb.raw_prints[#sb.raw_prints + 1] = tostring(first)
    end
    env.C_Timer = {
        After = function(delay, fn) sb.after[#sb.after + 1] = { delay = delay, cb = fn } end,
        NewTimer = function(delay, fn)
            local timer = { delay = delay, cb = fn, cancelled = false }
            function timer:Cancel() self.cancelled = true end
            sb.new_timers[#sb.new_timers + 1] = timer
            return timer
        end,
    }
    env.CreateFrame = function(kind, name)
        bump("create_frame")
        return make_frame(tostring(name or kind or "frame"))
    end
    env.LibStub = function(major)
        if major == "AceAddon-3.0" then
            return { NewAddon = function() return ST end, GetAddon = function() return ST end }
        elseif major == "LibSharedMedia-3.0" then
            return LSM
        elseif major == "LibClassicSwingTimerAPI" then
            if engine_mode == "vendored" then
                return vendored_engine
            end
            return nil
        elseif major == "LibRangeCheck-2.0" then
            return LRC
        elseif major == "LibLatencyMonitor" then
            return LLM
        elseif major == "LibGlobalCooldown" then
            return LGC
        elseif major == "LibWindow-1.1" then
            return LWIN
        elseif major == "AceDB-3.0" then
            return ACE_DB
        elseif major == "AceConfig-3.0" then
            return AC
        elseif major == "AceConfigDialog-3.0" then
            return ACD
        elseif major == "AceDBOptions-3.0" then
            return ACDO
        end
        return nil
    end

    -- compat.lua reads several legacy globals through rawget(_G, ...); mirror every stub
    -- into _G for the duration of its load, then restore _G exactly.
    local mirrored = {}
    for name, value in pairs(env) do
        mirrored[name] = rawget(_G, name)
        _G[name] = value
    end
    local st = {}
    local compat = assert(loadfile(ROOT .. "compat.lua"))
    setfenv(compat, env)
    compat("SwedgeTimer", st)
    for name, previous in pairs(mirrored) do
        _G[name] = previous
    end

    local utils = assert(loadfile(ROOT .. "utils.lua"))
    setfenv(utils, env)
    utils("SwedgeTimer", st)

    -- The house error contract (guard.lua) loads BEFORE main.lua in every TOC, so
    -- the sandbox mirrors that order: main.lua's logout flush runs under the real
    -- guard, and a failure lands in the counter /st diag reads.
    local guard = assert(loadfile(ROOT .. "guard.lua"))
    setfenv(guard, env)
    local ok_guard, err_guard = pcall(guard, "SwedgeTimer", st)
    check(ok_guard, "guard.lua loads under the sandbox (" .. tostring(err_guard) .. ")")
    check(type(st.guard) == "table" and type(st.guard.run) == "function",
        "the house error contract is available to main.lua")

    -- The module-parse trailers are st.debug-gated, and utils.lua sets that switch to
    -- false as it loads. opts.debug flips it back on AFTER utils.lua has loaded (so
    -- utils.lua's own trailer stays silent) but BEFORE main.lua loads, so main.lua's
    -- trailer is reachable and its output path is observable. Section 18 uses it.
    if opts.debug then
        st.debug = true
    end

    -- The namespace contents main.lua's load reads beyond compat/utils. The Forever
    -- swing source only exists where the real swing_source.lua would have set it; the
    -- diagnostic module is stubbed (diag.lua loads earlier in the real TOC; here only
    -- the call has to be observable).
    if engine_mode == "forever" or engine_mode == "forever-inert" then
        st.swing_source = source_engine
    end
    st.diag = {
        report = function(self, verbose)
            sb.diag.calls = sb.diag.calls + 1
            if verbose then sb.diag.verbose_calls = sb.diag.verbose_calls + 1 end
            sb.diag.last_self = self
        end,
        -- F1: the chained error handler's install/uninstall calls are observable.
        install_error_handler = function()
            sb.diag.installs = sb.diag.installs + 1
            return true
        end,
        uninstall_error_handler = function()
            sb.diag.uninstalls = sb.diag.uninstalls + 1
            return true
        end,
    }

    local main_chunk = assert(loadfile(ROOT .. "main.lua"))
    setfenv(main_chunk, env)
    local ok, err = pcall(main_chunk, "SwedgeTimer", st)
    if not ok then
        print("FAIL  main.lua does not load under the sandbox: " .. tostring(err))
        os.exit(1)
    end

    -- main.lua has run: ST now owns every handler it defines. Attach the external
    -- surface the rest of the TOC provides (config.lua sets the defaults, bars.lua adds
    -- the visual update entry points, classes/* attach their hooks).
    ST.defaults = {}
    ST.set_opts = function(self)
        bump("set_opts")
        self.opts_table = {}
    end
    ST.init_visuals_template = function() bump("init_visuals") end
    ST.set_bar_texts = function() bump("set_texts") end
    ST.on_latency_update = function() bump("latency_update") end
    ST.set_gcd_marker_positions = function() bump("gcd_marker") end
    ST.on_bar_inactive = function() bump("bar_inactive") end
    ST.on_bar_active = function() bump("bar_active") end
    ST.on_attack_speed_change = function() bump("attack_speed_change") end
    ST.on_gcd_length_change = function() bump("gcd_length_change") end
    ST.set_bar_color = function() bump("bar_color") end

    -- The class loader the real classes/<class>.lua registers (operator order
    -- 2026-10-21: only the SELECTED class's module executes). main.lua activates the
    -- selected loader during init, so the hooks live INSIDE this loader: their absence
    -- before activation is the order proof, exactly as the real class body installs its
    -- hooks only when its loader runs.
    st.class_loaders = st.class_loaders or {}
    st.class_loaders[class_token] = function()
        sb.class_loaded = sb.class_loaded + 1
        sb.hook_order[#sb.hook_order + 1] = "activate"
        ST[class_token] = ST[class_token] or {}
        for i = 1, #HOOK_NAMES do
            local name = HOOK_NAMES[i]
            sb.hooks[name] = sb.hooks[name] or 0
            ST[class_token][name] = function(...)
                if name == "post_init" then
                    sb.hook_order[#sb.hook_order + 1] = "post_init"
                end
                sb.hooks[name] = sb.hooks[name] + 1
                sb.hook_args[name] = capture_args(...)
            end
        end
    end

    -- The hand containers exist on ST (main.lua built them); the anchor frames are
    -- normally created by bars.lua - one per hand of the class (the class hands
    -- list is the authority, the same one main.lua's iter_hands() walks).
    local hands = ST.class_hands[class_token] or { "mainhand" }
    for i = 1, #hands do
        local hand = hands[i]
        ST[hand].anchor_frame = make_frame(hand .. ".anchor")
        local anchor = ST[hand].anchor_frame
        anchor.hiding_anchor_frame = make_frame(hand .. ".hiding")
        anchor.bar_frame = make_frame(hand .. ".bar")
        anchor.bar_frame.visuals_frame = make_frame(hand .. ".visuals")
        anchor.bar_frame.visuals_frame.gcd_bar = make_frame(hand .. ".gcd_bar")
        ST[hand].onupdate = function() end
    end

    sb.ST = ST
    sb.st = st
    return { env = env, st = st, ST = ST, sb = sb }
end

--=========================================================================================
-- Boot helpers
--=========================================================================================
-- Models PLAYER_LOGIN: LibGlobalCooldown's first GCD_DURATIONS_UPDATED report, which the
-- real library fires from its PLAYER_LOGIN handler (LibGlobalCooldown.lua:152-175).
local function report_login(b)
    local cb = b.sb.lgc_cb["GCD_DURATIONS_UPDATED"]
    assert(cb, "OnInitialize registered the GCD_DURATIONS_UPDATED callback")
    cb("GCD_DURATIONS_UPDATED", 1.5, 1.5)
end

local function boot(opts)
    local b = build(opts)
    b.ST:OnInitialize()
    if not (opts and opts.report_login == false) then
        report_login(b)
    end
    return b
end

local function find_timer(b, delay)
    for i = 1, #b.sb.after do
        if b.sb.after[i].delay == delay then
            return b.sb.after[i]
        end
    end
    return nil
end

local function fire_deadline(b)
    local timer = find_timer(b, 5)
    assert(timer, "the 5 s init deadline is armed")
    timer.cb()
end

local function fire_stl_ready(b)
    local cb = b.sb.stl_cb["SWING_TIMER_INFO_INITIALIZED"]
    assert(cb, "the vendored engine's SWING_TIMER_INFO_INITIALIZED callback is registered")
    cb()
end

local function fire_source_ready(b)
    local cb = b.sb.source_cb["SWING_TIMER_INFO_INITIALIZED"]
    assert(cb, "the Forever source's SWING_TIMER_INFO_INITIALIZED callback is registered")
    cb()
end

local function fire_lrc_checkers(b)
    local cb = b.sb.lrc_cb[b.sb.LRC.CHECKERS_CHANGED]
    assert(cb, "the LRC CHECKERS_CHANGED callback is registered")
    cb()
end

-- Resolves and runs a captured chat command exactly like AceConsole does for a string
-- method name: self[method](self, input).
local function run_cmd(b, command, input)
    local method = b.sb.commands[command]
    assert(method, "the /" .. tostring(command) .. " chat command is registered")
    local fn = b.ST[method]
    assert(type(fn) == "function", "the registered method " .. tostring(method) .. " exists on ST")
    return fn(b.ST, input)
end

local function hook_snapshot(b)
    local out = {}
    for k, v in pairs(b.sb.hooks) do
        out[k] = v
    end
    return out
end

local function hooks_unchanged(b, before, label)
    local changed = {}
    for k, v in pairs(b.sb.hooks) do
        if before[k] ~= v then
            changed[#changed + 1] = k
        end
    end
    eq(#changed, 0, label .. "  (changed: " .. table.concat(changed, ",") .. ")")
end

local function touched_since(b, mark, needle)
    for i = mark + 1, #b.sb.touches do
        if b.sb.touches[i]:find(needle, 1, true) then
            return true
        end
    end
    return false
end

--=========================================================================================
-- 1) The init deadline: LibRangeCheck never reports
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb

    eq(T.interfaces_are_initialised, false, "init has not run before the libraries report")
    eq(T.lrc_ready, false, "LRC is not ready before its callback")
    eq(T.stl_ready, false, "a vendored engine is not ready before its callback")
    eq(T.init_deadline_fired, nil, "the deadline flag is not set before the deadline")
    check(find_timer(b, 5) ~= nil, "the 5 s init deadline is armed by OnInitialize")

    -- The engine reports ready in time; LRC never does.
    fire_stl_ready(b)
    eq(T.stl_ready, true, "the engine callback marks the engine ready")
    eq(T.interfaces_are_initialised, false, "init still waits for LRC")

    fire_deadline(b)
    eq(T.init_deadline_fired, true, "the deadline records that it fired")
    eq(T.lrc_unavailable, true, "the deadline flips lrc_unavailable")
    eq(T.lrc_ready, true, "the deadline treats LRC as settled")
    eq(T.interfaces_are_initialised, true, "initialisation proceeds after the deadline")

    -- No notice: range state no longer depends on LibRangeCheck (R1, 2026-10-21), so a
    -- missing library is a /st diag fact, not a disabled feature.
    eq(#F.notices, 0, "the deadline rescue prints no range-disable notice")

    -- Range finders start anyway and read exact yards; the library is untouched.
    eq(F.lrc_stats.harm_max, 0, "no harm checker is requested without LRC")
    eq(F.lrc_stats.range, 0, "no LRC range read without LRC")
    eq(T.rangefinder_interval, 0.05, "init_range_finders starts without LRC")
    eq(T.target_distance, 12, "the exact-yards probe answers")
    eq(T.in_melee_range, false, "12 yd is outside the 5 yd melee band")
    eq(T.in_ranged_range, true, "12 yd is inside the 30 yd ranged band")
    eq(T.target_min_range, 12, "the text min is the floor of the exact reading")
    eq(T.target_max_range, 12, "the text max is the ceil of the exact reading")

    --  and init ran exactly once.
    eq(F.counts.init_visuals, 1, "the visual template is initialised once")
    eq(F.counts.set_texts, 1, "the bar texts are initialised once")
    eq(F.hooks.post_init, 1, "the class post_init hook ran once")
    eq(F.diag.calls, 1, "the diagnostic self-report ran once")
    near(T.mainhand.speed, 2.6, "the vendored engine's swing speed was used")

    -- The deadline callback is idempotent once init has run.
    fire_deadline(b)
    eq(F.hooks.post_init, 1, "re-firing the deadline does not re-run init")
    eq(#F.notices, 0, "re-firing the deadline does not re-print a notice")
    eq(F.diag.calls, 1, "re-firing the deadline does not re-report diag")
end

--=========================================================================================
-- 1b) The init deadline: neither library ever reports
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_deadline(b)
    eq(T.lrc_unavailable, true, "LRC is disabled by the deadline")
    eq(T.stl_ready, true, "the deadline settles the engine flag")
    eq(T.swing_engine, "inert-standin", "a never-ready engine is replaced by the inert stand-in")
    eq(T.interfaces_are_initialised, true, "init proceeds once the deadline settles both sides")
    eq(#F.notices, 1, "the rescue prints only the engine notice (range no longer depends on LRC)")
    eq(F.notices[1], "Swing timer bars are unavailable on this client; range and GCD features remain active.",
        "the engine loss is the only notice")
    eq(T.mainhand.speed, nil, "init_timers reads the replacement stub's unknown shape (no fake cycle)")
    eq(T.mainhand.ends_at, nil, "the stand-in has no invented expiration")
    eq(T.mainhand.engine_dead, true, "the stand-in marks the hand engine_dead for the bar render")

    -- A late report from the engine that never made it changes nothing now.
    fire_stl_ready(b)
    eq(F.hooks.post_init, 1, "a late engine report does not re-run init")
    eq(#F.notices, 1, "a late engine report does not re-print the notices")
end

--=========================================================================================
-- 2) Late-library recovery: LRC reports after the deadline
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_deadline(b)
    local notices_after_deadline = #F.notices
    local post_init_calls = F.hooks.post_init
    local diag_calls = F.diag.calls

    -- The callback lifts the fallback flag so /st diag stops reporting lrc=fallback.
    -- It must not look like a second initialisation: range state already runs from
    -- exact yards and never consulted the library (R1, 2026-10-21).
    fire_lrc_checkers(b)
    eq(T.lrc_ready, true, "a late CHECKERS_CHANGED marks LRC ready")
    eq(T.lrc_unavailable, false, "a late CHECKERS_CHANGED lifts the lrc=fallback flag")
    eq(T.rangefinder_interval, 0.05, "the range finder interval is unchanged by recovery")
    eq(T.target_distance, 12, "the exact-yards reading survives the late report")
    eq(T.in_ranged_range, true, "the range state survives the late report")
    eq(F.lrc_stats.harm_max, 0, "recovery requests no LRC checker")
    eq(F.checker_calls, 0, "recovery runs no checker")
    eq(F.lrc_stats.range, 0, "recovery reads no LRC range")

    -- The poll loop is alive: the first poll re-armed a fresh interval timer, and firing
    -- it reads the exact distance again and arms the next interval.
    local poll = find_timer(b, 0.05)
    check(poll ~= nil, "the range poll re-arms itself")
    local polls_before = F.unit_distance_calls
    local timers_before = #F.after
    if poll then
        poll.cb()
    end
    eq(#F.after, timers_before + 1, "the followed-up poll arms the next interval")
    eq(F.unit_distance_calls, polls_before + 1, "the followed-up poll probes the distance once")

    -- Recovery must not look like a second initialisation.
    eq(F.hooks.post_init, post_init_calls, "recovery does not re-run post_init")
    eq(#F.notices, notices_after_deadline, "recovery does not re-print the notice")
    eq(F.diag.calls, diag_calls, "recovery does not re-report diag")
end

--=========================================================================================
-- 3) Normal init in both callback orders; the deadline stays silent
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, true, "both libraries ready -> init runs")
    eq(T.lrc_unavailable, false, "no disable without the deadline")
    eq(T.init_deadline_fired, nil, "the deadline did not fire")
    eq(#F.notices, 0, "a healthy init prints no notices")
    eq(F.hooks.post_init, 1, "post_init ran once")
    eq(F.diag.calls, 1, "diag ran once")
    eq(F.lrc_stats.harm_max, 0, "no LRC checker was requested (exact-yards source)")
    eq(F.checker_calls, 0, "no checker ran")
    eq(T.target_distance, 12, "the exact-yards probe answered")
    eq(T.in_ranged_range, true, "12 yd is inside the ranged band")
    near(T.mainhand.speed, 2.6, "the vendored engine's speed was read")
    eq(F.counts.stl_info, 1, "SwingTimerInfo was read once (one hand)")

    -- Firing the deadline after a successful init is a no-op.
    fire_deadline(b)
    eq(T.init_deadline_fired, nil, "the deadline may not fire after init")
    eq(F.hooks.post_init, 1, "no second init after the deadline")
    eq(#F.notices, 0, "no notice after the deadline")
end
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, false, "LRC alone does not initialise")
    fire_stl_ready(b)
    eq(T.interfaces_are_initialised, true, "the engine's late report completes init")
    eq(F.hooks.post_init, 1, "init still ran exactly once")
    eq(#F.notices, 0, "no notice")
end

--=========================================================================================
-- 4) Dispatch arg convention: the EVENT NAME is the first forwarded argument
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    -- Spellcast lifecycle through the real AceEvent dispatch entry.
    T.callback_event_handler("UNIT_SPELLCAST_START", "player", "cast-guid-1", 12345)
    local a = F.hook_args.on_spellcast_event
    check(a ~= nil, "the class spellcast hook received the dispatch")
    if a then
        eq(a.n, 5, "the class hook is called with self + event + three payload args")
        eq(a[1], T, "the class hook receives the addon object first")
        eq(a[2], "UNIT_SPELLCAST_START", "the EVENT NAME is the first forwarded argument")
        eq(a[3], "player", "the unit follows the event name")
        eq(a[4], "cast-guid-1", "the cast guid follows the unit")
        eq(a[5], 12345, "the spell id follows the cast guid")
    end
    eq(F.hooks.on_spellcast_event, 1, "the hook ran once")

    -- Nilable trailing args are passed through untouched (UNIT_SPELLCAST_STOP may omit
    -- the spell id) and a direct handler call dispatches identically.
    T:UNIT_SPELLCAST_STOP("UNIT_SPELLCAST_STOP", "player", "cast-guid-2", nil)
    a = F.hook_args.on_spellcast_event
    eq(a.n, 5, "the nil spell id keeps the argument count")
    eq(a[2], "UNIT_SPELLCAST_STOP", "the event name is preserved for STOP")
    eq(a[5], nil, "the nil spell id stays nil")
    eq(F.hooks.on_spellcast_event, 2, "the direct handler call dispatches too")

    -- Non-player units never reach the class hook.
    T.callback_event_handler("UNIT_SPELLCAST_START", "target", "cast-guid-3", 999)
    eq(F.hooks.on_spellcast_event, 2, "a non-player unit is filtered before the class hook")

    -- CLEU forwards the event name into the paladin twist chain.
    T.callback_event_handler("COMBAT_LOG_EVENT_UNFILTERED", "SPELL_DAMAGE",
        "Player-1", "Caster", 111, 222, 333, 0)
    local c = F.hook_args.on_combat_log_unfiltered
    check(c ~= nil, "the CLEU chain reached the class hook")
    if c then
        eq(c[1], T, "the CLEU hook receives the addon object first")
        eq(c[2], "COMBAT_LOG_EVENT_UNFILTERED", "the CLEU hook receives the EVENT NAME first")
        eq(c[3], "SPELL_DAMAGE", "the CLEU hook receives the payload after the event name")
    end
end

--=========================================================================================
-- 4b) Library callbacks registered with callback_event_handler keep the convention
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    -- LibGlobalCooldown.
    F.lgc_cb["GCD_STARTED"]("GCD_STARTED", 1.2, 101.2)
    eq(T.gcd.duration, 1.2, "GCD_STARTED stores the duration")
    eq(T.gcd.expires, 101.2, "GCD_STARTED stores the expiry")
    F.lgc_cb["GCD_DURATIONS_UPDATED"]("GCD_DURATIONS_UPDATED", 1.6, 1.4)
    eq(T.gcd.phys_length, 1.6, "GCD_DURATIONS_UPDATED stores the physical length")
    eq(T.gcd.spell_length, 1.4, "GCD_DURATIONS_UPDATED stores the spell length")
    near(T.gcd.gcd1_phys_time_before_swing, 1.6, "the marker time is rebuilt from the new length")
    eq(F.counts.gcd_length_change, 1, "the post-init length change reaches its handler")
    local touches = #F.touches
    F.lgc_cb["GCD_OVER"]("GCD_OVER")
    eq(T.gcd.expires, nil, "GCD_OVER clears the expiry")
    check(touched_since(b, touches, "gcd_bar:Hide"), "GCD_OVER hides the gcd bar through the visuals frame")

    -- Forever object channel: the opaque handle and plain isOnGCD flag feed the HUD
    -- provider; the over event clears both. A stale numeric branch is untouched.
    local gcd_object = {}
    F.lgc_cb["GCD_OBJECT_STARTED"]("GCD_OBJECT_STARTED", gcd_object, true)
    eq(T.gcd.gcd_object, gcd_object, "GCD_OBJECT_STARTED stores the opaque handle")
    eq(T.gcd.gcd_on_gcd, true, "GCD_OBJECT_STARTED stores the plain on-GCD flag")
    F.lgc_cb["GCD_OBJECT_OVER"]("GCD_OBJECT_OVER")
    eq(T.gcd.gcd_object, nil, "GCD_OBJECT_OVER clears the handle")
    eq(T.gcd.gcd_on_gcd, nil, "GCD_OBJECT_OVER clears the on-GCD flag")

    -- LibLatencyMonitor: the calibrated latencies and the marker rebuild.
    local latency_before = F.counts.latency_update
    F.llm_cb[F.LLM.LATENCY_CHANGED]("LATENCY_CHANGED", 60, 150)
    eq(T.latency.home_ms, 60, "LATENCY_CHANGED stores the home latency")
    eq(T.latency.world_ms, 150, "LATENCY_CHANGED stores the world latency")
    eq(T.latency.calibrated_world_ms, 150, "the calibrated latency applies the profile scale")
    eq(F.counts.latency_update, latency_before + 1, "the post-init latency change runs on_latency_update")
end

--=========================================================================================
-- 4b-ii) HU-22 lazy bars: GCD_OVER skips hands with no visuals frame
--=========================================================================================
do
    -- Three hands, one never built: the offhand anchor is torn down after the
    -- init arc, which is exactly how bar_is_built reads an unbuilt hand (its
    -- anchor frame was never created). The fixture does not load bars.lua, so
    -- the leg wires the seam main.lua reads as the exact bars.lua mirror.
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.bar_is_built = function(self, hand)
        return self:get_anchor_frame(hand) ~= nil
    end
    T.offhand.anchor_frame = nil
    check(not T:bar_is_built("offhand"), "fixture: the torn-down offhand reads unbuilt")
    check(T:bar_is_built("mainhand"), "fixture: the mainhand still reads built")

    F.lgc_cb["GCD_STARTED"]("GCD_STARTED", 1.2, 101.2)
    local touches = #F.touches
    local ok, err = pcall(T.GCD_OVER, T)
    check(ok, "GCD_OVER with an unbuilt hand does not throw (" .. tostring(err) .. ")")
    eq(T.gcd.expires, nil, "GCD_OVER still clears the expiry")
    check(touched_since(b, touches, "mainhand.gcd_bar:Hide"),
        "GCD_OVER still hides a built hand's gcd bar")
    check(touched_since(b, touches, "ranged.gcd_bar:Hide"),
        "GCD_OVER still hides the other built hand's gcd bar")
    check(not touched_since(b, touches, "offhand.gcd_bar:Hide"),
        "GCD_OVER never touches the unbuilt hand's gcd bar")
end

--=========================================================================================
-- 4b-iii) audit-core: main.lua getters never index through nil (bars.lua absent)
--=========================================================================================
do
    -- This fixture does not load bars.lua, so these are main.lua's own getters.
    local b = boot({ class = "HUNTER" })
    local T = b.ST
    eq(T:get_anchor_frame("nope"), nil, "unknown hand has no anchor frame")
    eq(T:get_hiding_anchor_frame("nope"), nil, "unknown hand has no hiding anchor")
    eq(T:get_bar_frame("nope"), nil, "unknown hand has no bar frame")
    eq(T:get_visuals_frame("nope"), nil, "unknown hand has no visuals frame")
end

--=========================================================================================
-- 4c) Callback fan-out isolation (H3): one throwing handler is contained and counted
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    local notices_before = #F.notices

    local original = T.GCD_STARTED
    T.GCD_STARTED = function() error("handler exploded") end
    local ok, err = pcall(T.callback_event_handler, "GCD_STARTED", 1.2, 101.2)
    check(ok, "a throwing lib callback does not escape the fan-out (" .. tostring(err) .. ")")
    eq(type(T.callback_errors), "table", "the fan-out keeps a per-event error counter")
    eq(T.callback_errors.GCD_STARTED, 1, "the first throw is counted")
    eq(#F.notices, notices_before + 1, "the first throw prints one chat notice")
    contains(F.notices[#F.notices], "GCD_STARTED", "the notice names the failing callback")
    check(T.gcd.duration == nil, "the throwing handler's own state change did not happen")

    T.callback_event_handler("GCD_STARTED", 1.2, 101.2)
    eq(T.callback_errors.GCD_STARTED, 2, "the second throw increments the same counter")
    eq(#F.notices, notices_before + 1, "repeated throws do not spam the chat")

    -- A missing handler is ignored (a stale registration must not throw into the
    -- library's Fire), and the healthy handlers keep working afterwards.
    local ok_missing = pcall(T.callback_event_handler, "NOT_A_HANDLER")
    check(ok_missing, "a callback with no handler does not throw")
    T.GCD_STARTED = original
    T.callback_event_handler("GCD_STARTED", 1.5, 102.5)
    eq(T.gcd.duration, 1.5, "the restored handler runs normally after the isolated throws")
end

--=========================================================================================
-- 5) Init-order guards: pre-init handlers do nothing and touch nothing
--=========================================================================================
-- Phase A: before OnInitialize even ran (the worst case).
do
    local b = build({ report_login = false })
    local T, F = b.ST, b.sb
    -- F2: the suite no longer hand-sets has_oh to defeat the offhand guard - the
    -- flag is derived by check_weapons (see section 15). Here the init guard alone
    -- has to stop the handler.
    local PRE = {
        { "UNIT_POWER_FREQUENT", { "UNIT_POWER_FREQUENT", "player", "RAGE" } },
        { "UNIT_SPELLCAST_SUCCEEDED", { "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 48996 } },
        { "UNIT_SPELLCAST_START", { "UNIT_SPELLCAST_START", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_DELAYED", { "UNIT_SPELLCAST_DELAYED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_STOP", { "UNIT_SPELLCAST_STOP", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_INTERRUPTED", { "UNIT_SPELLCAST_INTERRUPTED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_FAILED", { "UNIT_SPELLCAST_FAILED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_CHANNEL_START", { "UNIT_SPELLCAST_CHANNEL_START", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_CHANNEL_STOP", { "UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-2", 403 } },
        { "CURRENT_SPELL_CAST_CHANGED", { "CURRENT_SPELL_CAST_CHANGED", false } },
        { "PLAYER_EQUIPMENT_CHANGED", { "PLAYER_EQUIPMENT_CHANGED", 16, true } },
        { "PLAYER_TARGET_SET_ATTACKING", { "PLAYER_TARGET_SET_ATTACKING" } },
    }
    local before = hook_snapshot(b)
    for i = 1, #PRE do
        local ok, err = pcall(T[PRE[i][1]], T, unpack(PRE[i][2]))
        check(ok, "pre-OnInitialize " .. PRE[i][1] .. " does not error (" .. tostring(err) .. ")")
    end
    local ok_gcd, err_gcd = pcall(T.GCD_OVER, T)
    check(ok_gcd, "pre-OnInitialize GCD_OVER does not error (" .. tostring(err_gcd) .. ")")

    eq(#F.touches, 0, "no pre-OnInitialize handler touched a frame")
    hooks_unchanged(b, before, "no pre-OnInitialize handler reached a class hook")
    eq(T.interfaces_are_initialised, false, "init still has not run")
    eq(T.gcd, nil, "GCD_OVER did not create the gcd container before OnInitialize")
    eq(T.offhand.start, nil, "PLAYER_TARGET_SET_ATTACKING left the offhand timer alone")
    eq(F.counts.attack_speed or 0, 0, "PLAYER_EQUIPMENT_CHANGED did not re-check the weapons")
    eq(F.counts.bar_color or 0, 0, "no pre-init recolour")
end

-- Phase B: inside the real init window (OnInitialize ran, libraries have not reported).
do
    local b = boot()
    local T, F = b.ST, b.sb
    T.gcd.expires = 123
    local PRE = {
        { "UNIT_POWER_FREQUENT", { "UNIT_POWER_FREQUENT", "player", "RAGE" } },
        { "UNIT_SPELLCAST_SUCCEEDED", { "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 48996 } },
        { "UNIT_SPELLCAST_START", { "UNIT_SPELLCAST_START", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_DELAYED", { "UNIT_SPELLCAST_DELAYED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_STOP", { "UNIT_SPELLCAST_STOP", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_INTERRUPTED", { "UNIT_SPELLCAST_INTERRUPTED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_FAILED", { "UNIT_SPELLCAST_FAILED", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_CHANNEL_START", { "UNIT_SPELLCAST_CHANNEL_START", "player", "cast-2", 403 } },
        { "UNIT_SPELLCAST_CHANNEL_STOP", { "UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-2", 403 } },
        { "CURRENT_SPELL_CAST_CHANGED", { "CURRENT_SPELL_CAST_CHANGED", false } },
        { "PLAYER_EQUIPMENT_CHANGED", { "PLAYER_EQUIPMENT_CHANGED", 16, true } },
        { "PLAYER_TARGET_SET_ATTACKING", { "PLAYER_TARGET_SET_ATTACKING" } },
    }
    local touches = #F.touches
    local before = hook_snapshot(b)
    for i = 1, #PRE do
        local ok, err = pcall(T[PRE[i][1]], T, unpack(PRE[i][2]))
        check(ok, "init-window " .. PRE[i][1] .. " does not error (" .. tostring(err) .. ")")
    end
    local ok_gcd, err_gcd = pcall(F.lgc_cb["GCD_OVER"], "GCD_OVER")
    check(ok_gcd, "init-window GCD_OVER does not error (" .. tostring(err_gcd) .. ")")

    eq(#F.touches, touches, "no init-window handler touched a frame")
    hooks_unchanged(b, before, "no init-window handler reached a class hook")
    eq(T.interfaces_are_initialised, false, "init still has not run")
    eq(T.gcd.expires, 123, "GCD_OVER left the init-window expiry alone")
    eq(T.offhand.start, nil, "PLAYER_TARGET_SET_ATTACKING left the offhand timer alone")
    eq(F.counts.attack_speed or 0, 0, "PLAYER_EQUIPMENT_CHANGED did not re-check the weapons")
    eq(F.counts.bar_color or 0, 0, "no init-window recolour")

    -- The events really are registered dispatch targets: the guards are the gate.
    check(F.events["UNIT_POWER_FREQUENT"] ~= nil, "UNIT_POWER_FREQUENT is registered by OnInitialize")
    check(F.events["UNIT_SPELLCAST_SUCCEEDED"] ~= nil, "UNIT_SPELLCAST_SUCCEEDED is registered")
    check(F.events["CURRENT_SPELL_CAST_CHANGED"] ~= nil, "CURRENT_SPELL_CAST_CHANGED is registered")
    check(F.events["PLAYER_EQUIPMENT_CHANGED"] ~= nil, "PLAYER_EQUIPMENT_CHANGED is registered")
    check(F.events["PLAYER_TARGET_SET_ATTACKING"] ~= nil, "PLAYER_TARGET_SET_ATTACKING is registered")
    check(F.lgc_cb["GCD_OVER"] ~= nil, "GCD_OVER is registered on LibGlobalCooldown")
end

-- Phase C: the same dispatches work after init - the guard was the only blocker.
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    T:UNIT_POWER_FREQUENT("UNIT_POWER_FREQUENT", "player", "RAGE")
    eq(F.hooks.on_rage_update, 1, "post-init rage events reach the class hook")
    T:UNIT_POWER_FREQUENT("UNIT_POWER_FREQUENT", "player", "MANA")
    eq(F.hooks.on_rage_update, 1, "a non-rage power type is filtered")

    local speed_before = F.counts.attack_speed
    T:PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED", 16, true)
    eq(F.counts.attack_speed, speed_before + 1, "equipping a weapon re-checks the weapons post-init")
    eq(F.counts.attack_speed_change, 1, "the re-check repaints the hand")
    T:PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED", 1, true)
    eq(F.counts.attack_speed, speed_before + 1, "an unrelated slot is ignored")

    T:CURRENT_SPELL_CAST_CHANGED("CURRENT_SPELL_CAST_CHANGED", true)
    eq(F.hooks.on_current_spell_cast_changed, 1, "post-init cast-queue changes reach the class hook")
    eq(F.hook_args.on_current_spell_cast_changed[2], true, "the is_cancelled flag is forwarded")

    T:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-9", 48996)
    eq(F.hooks.on_spellcast_succeeded, 1, "post-init cast successes reach the class hook")
    local s = F.hook_args.on_spellcast_succeeded
    eq(s[2], "player", "the unit is the first payload argument")
    eq(s[3], "cast-9", "the cast guid follows")
    eq(s[4], 48996, "the spell id follows")

    -- The seven lifecycle handlers reach the same class hook once init is done: the
    -- early return is the only gate (H6).
    T:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "cast-10", 403)
    eq(F.hooks.on_spellcast_event, 1, "post-init START reaches the lifecycle class hook")
    eq(F.hook_args.on_spellcast_event[2], "UNIT_SPELLCAST_START",
        "the lifecycle hook still receives the event name first")
    T:UNIT_SPELLCAST_CHANNEL_STOP("UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-10", nil)
    eq(F.hooks.on_spellcast_event, 2, "post-init CHANNEL_STOP reaches the lifecycle class hook")

    -- F2: a paladin has an offhand weapon but no offhand bar, so the offhand
    -- re-sync must leave the offhand alone (the positive path lives in section 15,
    -- on a class that has an offhand bar).
    T.offhand.speed = 3.6
    T.offhand.start = 0
    T:PLAYER_TARGET_SET_ATTACKING("PLAYER_TARGET_SET_ATTACKING")
    eq(T.offhand.start, 0, "a class without an offhand bar leaves the offhand timer alone")
    eq(F.counts.bar_color, nil, "a class without an offhand bar does not recolour")
end

--=========================================================================================
-- 6) Swing-engine selection (the diag line's engine field)
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    eq(T.swing_engine, "vendored-lib", "the vendored library wins when present")
    eq(T.stl_ready, false, "a vendored engine waits for SWING_TIMER_INFO_INITIALIZED")
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(F.counts.stl_info, 1, "SwingTimerInfo was served by the vendored library")
    check(F.stl_cb["SWING_TIMER_UPDATE"] ~= nil, "the timer callbacks register on the vendored library")
end
do
    local b = boot({ engine = "forever", project = 18, interface = 16001 })
    local T, F = b.ST, b.sb
    eq(F.st.family, "FOREVER", "the fixture runs the Forever family")
    eq(T.swing_engine, "forever-source", "the Forever source is selected when the library is absent")
    eq(T.stl_ready, false, "the source engine waits for SWING_TIMER_INFO_INITIALIZED")
    check(F.source_cb["SWING_TIMER_INFO_INITIALIZED"] ~= nil,
        "the init-ready callback is registered on the source")
    fire_source_ready(b)
    eq(T.interfaces_are_initialised, false, "the source alone does not initialise")
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, true, "the source engine completes init")
    near(T.mainhand.speed, 3.4, "SwingTimerInfo comes from the source engine")
    eq(F.counts.source_info, 1, "the source engine served the one hand")
    check(F.source_cb["SWING_TIMER_UPDATE"] ~= nil, "the timer callbacks register on the source engine")
    eq(#F.notices, 0, "a working source engine prints no engine notice")
    T:print_runtime_diag()
    contains(F.notices[#F.notices], "swing_engine=swing_source(PLAYER_SWING)",
        "the diag runtime line names the Forever source engine")
    check(not F.events["COMBAT_LOG_EVENT_UNFILTERED"], "no classic combat log on Mainline-code clients")
    check(not F.events["PLAYER_TARGET_SET_ATTACKING"], "no PLAYER_TARGET_SET_ATTACKING on Mainline-code clients")
    check(not F.events["START_AUTOREPEAT_SPELL"], "no auto-repeat events on Mainline-code clients")
end
do
    local b = boot({ engine = "forever-inert", project = 18, interface = 16001 })
    local T, F = b.ST, b.sb
    eq(T.swing_engine, "inert-standin", "an unavailable source falls back to the stand-in")
    eq(T.stl_ready, true, "the stand-in counts as ready")
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, true, "the stand-in client inits on LRC alone")
    eq(#F.notices, 1, "the stand-in prints the engine notice once")
    eq(F.notices[1], "Swing timer bars are unavailable on this client; range and GCD features remain active.",
        "the engine notice explains the stand-in")
    eq(T.mainhand.speed, nil, "the stand-in reports unknown, never a plausible 1 s cycle")
    eq(T.mainhand.engine_dead, true, "the stand-in marks the hand engine_dead")
end
do
    local b = boot({ engine = "absent", project = 1, interface = 120100 })
    local T, F = b.ST, b.sb
    eq(F.st.family, "RETAIL", "the fixture runs the Retail family")
    eq(T.swing_engine, "inert-standin", "no engine at all -> the inert stand-in")
    eq(T.stl_ready, true, "the stand-in counts as ready")
    check(F.events["PLAYER_EQUIPMENT_CHANGED"] ~= nil, "the Retail client still registers its events")
    check(not F.events["COMBAT_LOG_EVENT_UNFILTERED"], "Retail registers no classic combat log")
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, true, "init completes without any swing engine")
    eq(#F.notices, 1, "the Retail stand-in prints the engine notice once")
    T:print_runtime_diag()
    contains(F.notices[#F.notices], "swing_engine=inert(no-feed)",
        "the diag runtime line names the inert stand-in on Retail")
end

--=========================================================================================
-- 7) /st chat-command routing through the captured registration
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb

    eq(F.commands["st"], "open_menu", "the /st command routes to open_menu")
    eq(F.commands["swedgetimer"], "open_menu", "the /swedgetimer alias routes to open_menu")
    eq(F.commands["test1"], "test1", "the /test1 probe command is registered")

    -- No argument (and whitespace-only input) opens the options.
    run_cmd(b, "st", "")
    eq(F.acd_opened[1], "SwedgeTimer_Options", "an empty input opens the options window")
    run_cmd(b, "st", "   ")
    eq(F.acd_opened[2], "SwedgeTimer_Options", "whitespace-only input opens the options window")
    run_cmd(b, "swedgetimer", nil)
    eq(F.acd_opened[3], "SwedgeTimer_Options", "a nil input opens the options window through the alias")

    -- practice toggles st.practice_ui, else a notice.
    local practice = { toggles = 0, last_self = nil }
    F.st.practice_ui = {
        toggle = function(self)
            practice.toggles = practice.toggles + 1
            practice.last_self = self
        end,
    }
    run_cmd(b, "st", "practice")
    eq(practice.toggles, 1, "practice routes into st.practice_ui.toggle")
    eq(practice.last_self, T, "the toggle receives the addon object")
    run_cmd(b, "st", "  PRACTICE  ")
    eq(practice.toggles, 2, "the argument is trimmed and case-folded")
    F.st.practice_ui = nil
    run_cmd(b, "st", "practice")
    eq(F.notices[#F.notices], "Practice mode is not available on this client.",
        "without the module the practice route reports unavailability")

    -- design toggles st.designmode, else a notice.
    local design = { toggles = 0 }
    F.st.designmode = { toggle = function() design.toggles = design.toggles + 1 end }
    run_cmd(b, "st", "design")
    eq(design.toggles, 1, "design routes into st.designmode.toggle")
    F.st.designmode = nil
    run_cmd(b, "st", "design")
    eq(F.notices[#F.notices], "Design mode is not available on this client.",
        "without the module the design route reports unavailability")

    -- diag calls the verbose report, else a notice.
    local diag_before = F.diag.calls
    run_cmd(b, "st", "diag")
    eq(F.diag.calls, diag_before + 1, "diag routes into st.diag.report")
    eq(F.diag.verbose_calls, 1, "the diag route asks for the verbose report")
    eq(F.diag.last_self, T, "the report receives the addon object")
    contains(F.notices[#F.notices], "diag runtime",
        "the verbose diag route prints the runtime error counters")
    local diag_stub = F.st.diag
    F.st.diag = nil
    run_cmd(b, "st", "diag")
    eq(F.notices[#F.notices], "Diagnostics are not available on this client.",
        "without the module the diag route reports unavailability")
    F.st.diag = diag_stub

    -- Unknown arguments print the usage line.
    run_cmd(b, "st", "bogus")
    local usage = F.notices[#F.notices]
    contains(usage, "Unknown argument 'bogus'.", "the unknown argument is echoed")
    contains(usage, "Usage: /st (dashboard)", "the usage line lists the routes")
    contains(usage, "/st options", "the usage line lists /st options")
    contains(usage, "/st practice", "the usage line lists /st practice")
    run_cmd(b, "st", "DiAg ")
    eq(F.diag.calls, diag_before + 2, "the diag route is case-insensitive too")

    -- The test probe resolves and runs.
    check(type(T.test1) == "function", "ST:test1 exists for the registered probe command")
    local ok_test, err_test = pcall(run_cmd, b, "test1", "")
    check(ok_test, "the test1 probe command runs (" .. tostring(err_test) .. ")")
end

--=========================================================================================
-- 8) Idempotence: late reports and repeated callbacks never re-run init
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    fire_deadline(b)
    eq(T.interfaces_are_initialised, true, "init stays initialised")
    eq(F.hooks.post_init, 1, "repeated reports never re-run post_init")
    eq(F.counts.init_visuals, 1, "repeated reports never re-init the visuals")
    eq(F.diag.calls, 1, "repeated reports never re-report diag")
    eq(#F.notices, 0, "repeated reports never print")
end

--=========================================================================================
-- 9) Defect pin: init completes even when LibGlobalCooldown never reported
--=========================================================================================
-- FOUND BY THIS SUITE: init_libs -> post_init -> set_gcd_times_before_swing_seconds
-- used to do `nil + offset` on the gcd bases, crashing the WHOLE init after
-- interfaces_are_initialised was already set. The rescue path exists precisely for a
-- library that never reports ready, and LibGlobalCooldown has no readiness gate, so a
-- broken LGC + healthy range/swing libraries produced a hard error instead of the
-- graceful degradation the init comments promise. main.lua now defaults both bases to
-- the documented 1.5 s pre-report value (the same fallback get_spell_gcd_duration
-- already applies to the spell gcd).
do
    -- 9a: the normal reports arrive (STL + LRC) while LGC stays silent.
    local b = boot({ report_login = false })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    local ok, err = pcall(fire_lrc_checkers, b)
    check(ok, "init must not crash when LibGlobalCooldown never reported (" .. tostring(err) .. ")")
    check(T.interfaces_are_initialised, "init completed without a LibGlobalCooldown report")
    eq(F.hooks.post_init, 1, "post_init ran through the nil-safe gcd default")
    near(T.gcd.gcd1_phys_time_before_swing, 1.5, "the physical marker uses the 1.5 default")
    near(T.gcd.gcd1_spell_time_before_swing, 1.5, "the spell marker uses the 1.5 default")
    eq(T.gcd.phys_length, nil, "the container still waits for the library's own report")

    -- The late report still corrects every value.
    F.lgc_cb["GCD_DURATIONS_UPDATED"]("GCD_DURATIONS_UPDATED", 2.0, 1.2)
    eq(T.gcd.phys_length, 2.0, "the late report overwrites the physical length")
    near(T.gcd.gcd1_phys_time_before_swing, 2.0, "the markers recompute from the reported value")
end
do
    -- 9b: the deadline rescue runs with LGC silent (and no engine report either).
    local b = boot({ report_login = false })
    local T, F = b.ST, b.sb
    local ok, err = pcall(fire_deadline, b)
    check(ok, "the deadline rescue must not crash without a LibGlobalCooldown report ("
        .. tostring(err) .. ")")
    check(T.interfaces_are_initialised, "the deadline rescue completed")
    eq(F.hooks.post_init, 1, "the rescued init ran post_init once")
    near(T.gcd.gcd1_phys_time_before_swing, 1.5, "the rescued init keeps the 1.5 default")
    eq(#F.notices, 1, "the rescued init prints only the engine notice (range is exact-yards)")
    eq(F.notices[1], "Swing timer bars are unavailable on this client; range and GCD features remain active.",
        "range is never reported as unavailable for a missing library")
end

--=========================================================================================
-- 10) rf_update dead-man: a throwing distance probe disables range checking, never errors
--=========================================================================================
-- The exact-yards probe itself is pcall-wrapped in compat, but the state writes around
-- it are not allowed to kill the poll loop either. A transient throw retries with
-- bounded backoff; three consecutive throws disable the session through ONE one-time
-- notice; a nil reading is the honest "unknown" answer, never a failure.
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    -- Healthy baseline: the init poll wrote the exact-yards state and re-armed.
    eq(T.target_distance, 12, "the healthy init poll read exact yards")
    eq(T.in_melee_range, false, "12 yd is outside melee")
    eq(T.in_ranged_range, true, "12 yd is inside ranged")
    eq(T.target_min_range, 12, "the min text is the floor")
    eq(T.target_max_range, 12, "the max text is the ceil")
    check(find_timer(b, 0.05) ~= nil, "the healthy poll armed the next interval")
    eq(#F.notices, 0, "the healthy poll printed nothing")

    -- The probe explodes: bounded retry with backoff (M1), then session-disable.
    local healthy_probe = b.st.api.UnitDistance
    local touches_before = #F.touches
    local timers_before = #F.after
    b.st.api.UnitDistance = function() error("distance probe exploded") end

    local ok, err = pcall(T.rf_update, T)
    check(ok, "a throwing probe does not error (" .. tostring(err) .. ")")
    eq(T.rf_disabled, nil, "the first throw retries instead of disabling")
    eq(T.rf_failure_count, 1, "the first throw is counted")
    eq(#F.notices, 0, "the retry path prints nothing yet")
    eq(#F.after, timers_before + 1, "the first throw arms a backoff retry")
    eq(F.after[#F.after].delay, 0.05, "the first retry uses the base interval")
    eq(#F.touches, touches_before, "the transient retry path touches no frames")

    -- Second consecutive throw: longer backoff, still no disable.
    F.after[#F.after].cb()
    eq(T.rf_disabled, nil, "the second throw still retries")
    eq(T.rf_failure_count, 2, "the second throw is counted")
    eq(F.after[#F.after].delay, 0.1, "the retry backs off exponentially (0.1 s)")

    -- Third consecutive throw: the bounded retry exhausts and disables the session -
    -- but A-2/R1 (2026-11-06) changed the terminal path: the heartbeat keeps a timer
    -- armed and the visibility pass still runs, so the bars can never freeze for the
    -- session just because the range probe died.
    F.after[#F.after].cb()
    eq(T.rf_disabled, true, "the third consecutive throw disables range checking")
    eq(T.rf_failure_count, 3, "the exhausted retry keeps its count")
    eq(T.rf_disabled_after_failures, true, "the failure path records its terminal state")
    eq(#F.notices, 1, "the exhausted retry prints exactly one notice")
    eq(F.notices[1], "Range checking is unavailable on this client; the range display is disabled.",
        "the retry-exhaustion notice is the range-checking disable")
    eq(#F.after, timers_before + 3, "A-2: the terminal failure still arms the heartbeat")
    eq(F.after[#F.after].delay, 0.05, "A-2: the heartbeat runs at the base poll interval")

    -- A disabled poll is NOT a dead poll: no probe, but visibility AND the out-of-range
    -- alpha still run, and the next heartbeat is always armed.
    local probes = F.unit_distance_calls
    local vis_calls, oor_calls = 0, 0
    local real_vis, real_oor = T.set_bar_visibilities, T.handle_oor
    T.set_bar_visibilities = function(self)
        vis_calls = vis_calls + 1
        return real_vis(self)
    end
    T.handle_oor = function(self)
        oor_calls = oor_calls + 1
        return real_oor(self)
    end
    ok = pcall(T.rf_update, T)
    check(ok, "a poll after the disable still does not error")
    eq(F.unit_distance_calls, probes, "a disabled poll never probes")
    eq(#F.after, timers_before + 4, "A-2: a disabled poll re-arms the heartbeat")
    eq(F.after[#F.after].delay, 0.05, "A-2: the disabled heartbeat keeps the poll cadence")
    eq(vis_calls, 1, "A-2: a disabled poll still runs the visibility pass")
    eq(oor_calls, 1, "A-2: a disabled poll still runs the out-of-range alpha pass")
    eq(#F.notices, 1, "the notice stays one-time")

    -- A throw inside the visibility pass must not stop the heartbeat and must not take
    -- the alpha pass with it: the two live in their own guarded units.
    local hb_before = #F.after
    T.set_bar_visibilities = function() error("visibility exploded") end
    local ok_vis, err_vis = pcall(T.rf_update, T)
    check(ok_vis, "A-2: a throwing visibility pass never escapes the heartbeat ("
        .. tostring(err_vis) .. ")")
    eq(#F.after, hb_before + 1, "A-2: a throwing visibility pass still re-arms the heartbeat")
    eq(oor_calls, 2, "A-2: the alpha pass runs even when the visibility pass throws")
    eq(T.rf_heartbeat_errors, 1, "A-2: the isolated heartbeat throw is counted")
    T.set_bar_visibilities, T.handle_oor = real_vis, real_oor

    -- A throw in the ALPHA pass is the mirror image: visibility still runs, heartbeat
    -- still arms, and the error is counted rather than printed per poll.
    hb_before = #F.after
    local alpha_vis_calls = 0
    T.set_bar_visibilities = function(self)
        alpha_vis_calls = alpha_vis_calls + 1
        return real_vis(self)
    end
    T.handle_oor = function() error("alpha exploded") end
    local ok_alpha, err_alpha = pcall(T.rf_update, T)
    check(ok_alpha, "A-2: a throwing alpha pass never escapes the heartbeat ("
        .. tostring(err_alpha) .. ")")
    eq(#F.after, hb_before + 1, "A-2: a throwing alpha pass still re-arms the heartbeat")
    eq(alpha_vis_calls, 1, "A-2: the visibility pass runs even when the alpha pass throws")
    eq(T.rf_heartbeat_errors, 2, "A-2: the alpha throw is counted too")
    T.handle_oor = real_oor
    T.set_bar_visibilities = real_vis

    -- The success path of the same heartbeat (before the disable) also runs both passes.
    b.st.api.UnitDistance = healthy_probe
end
do
    -- A successful poll between throws resets the consecutive counter.
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    local healthy_probe = b.st.api.UnitDistance
    b.st.api.UnitDistance = function() error("transient") end
    T.rf_update(T)
    eq(T.rf_failure_count, 1, "the transient throw starts the streak")
    b.st.api.UnitDistance = healthy_probe
    F.after[#F.after].cb() -- retry succeeds
    eq(T.rf_failure_count, 0, "a successful retry resets the consecutive counter")
    eq(T.rf_disabled, nil, "range checking stays alive after a recovered poll")
    eq(T.in_ranged_range, true, "the recovered poll rewrote the state")
end
do
    -- Unknown is NOT a failure: the client not answering must not burn the retry budget
    -- or the session, and must clear both text fields (never a guess).
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    F.target_yards = nil
    local timers_before = #F.after
    local ok, err = pcall(T.rf_update, T)
    check(ok, "an unknown reading does not error (" .. tostring(err) .. ")")
    eq(T.rf_failure_count, 0, "a nil reading is not counted as a failure")
    eq(T.rf_disabled, nil, "a nil reading never disables range checking")
    eq(T.target_distance, nil, "the unknown distance is published as nil")
    eq(T.in_melee_range, false, "unknown is not melee")
    eq(T.in_ranged_range, false, "unknown is not ranged")
    eq(T.target_min_range, nil, "unknown clears the min text")
    eq(T.target_max_range, nil, "unknown clears the max text")
    eq(#F.after, timers_before + 1, "the loop keeps polling after an unknown")
    eq(F.after[#F.after].delay, 0.05, "the next poll keeps the base interval")
end
do
    -- The same failure inside the init poll: init still completes, the disable lands
    -- before post_init, and the notice is printed exactly once through the shared path.
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    b.st.api.UnitDistance = function() error("init poll exploded") end
    fire_lrc_checkers(b)
    check(T.interfaces_are_initialised, "init completes despite the throwing first poll")
    eq(T.rf_disabled, nil, "the init poll retries first")
    eq(T.rf_failure_count, 1, "the init poll counts its first throw")
    check(find_timer(b, 0.05) ~= nil, "the failing init poll arms its retry")
    F.after[#F.after].cb()
    F.after[#F.after].cb()
    eq(T.rf_disabled, true, "the sustained init-poll failure disables range checking")
    eq(#F.notices, 1, "the init poll failure prints the notice exactly once")
    eq(F.notices[1], "Range checking is unavailable on this client; the range display is disabled.",
        "the init poll notice is the range-checking disable")
    eq(F.hooks.post_init, 1, "post_init still runs after the disable")
end

--=========================================================================================
-- 11) TBC aura poll: 0.05 s re-parse of the player aura path (UNIT_AURA is unreliable there)
--=========================================================================================
-- Archive docs/swedge/SwedgeTimer_TBC/player.lua:913-918 polls
-- st.player.on_player_aura_change() every 0.05 s unconditionally (no combat gate, no
-- state-change skip). The live driver (ST:start_aura_poll / ST:aura_poll_tick in
-- main.lua) re-runs the UNIT_AURA handler's exact path (ST:class_on_aura_change,
-- with its interfaces_are_initialised guard) on the same cadence through the
-- rf_update-style C_Timer.After loop, TBC family only.
local function count_timers(b, delay)
    local n = 0
    for i = 1, #b.sb.after do
        if b.sb.after[i].delay == delay then
            n = n + 1
        end
    end
    return n
end
local function timers_at(b, delay)
    local out = {}
    for i = 1, #b.sb.after do
        if b.sb.after[i].delay == delay then
            out[#out + 1] = b.sb.after[i]
        end
    end
    return out
end
do
    -- 11a: TBC arms the loop at init; exactly one of the two 0.05 loops re-parses
    -- auras, and both loops persist.
    local b = boot({ project = 5, interface = 20506 })
    local T, F = b.ST, b.sb
    eq(F.st.family, "TBC", "the fixture runs the TBC family")
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    check(T.interfaces_are_initialised, "TBC init completed")
    eq(T.aura_poll_running, true, "TBC starts the aura poll at init")
    near(T.aura_poll_interval, 0.05, "the aura poll cadence is 0.05 s")
    local armed = timers_at(b, 0.05)
    eq(#armed, 2, "TBC arms both the range poll and the aura poll")
    local timers_before = #F.after
    local hooks_before = F.hooks.on_aura_change
    armed[1].cb()
    armed[2].cb()
    eq(F.hooks.on_aura_change, hooks_before + 1, "exactly one of the two 0.05 loops re-parses the player auras")
    eq(#F.after, timers_before + 2, "both 0.05 loops re-arm after firing")
    -- The re-armed pair keeps parsing: the aura loop persists across intervals.
    local rearmed = {}
    for i = timers_before + 1, #F.after do
        rearmed[#rearmed + 1] = F.after[i]
    end
    eq(#rearmed, 2, "both loops re-armed exactly one timer each")
    local hooks_mid = F.hooks.on_aura_change
    rearmed[1].cb()
    rearmed[2].cb()
    eq(F.hooks.on_aura_change, hooks_mid + 1, "the aura loop persists across intervals")
    -- The event path is unchanged on TBC.
    local hooks_event = F.hooks.on_aura_change
    T:UNIT_AURA("UNIT_AURA", "player")
    eq(F.hooks.on_aura_change, hooks_event + 1, "UNIT_AURA for the player still parses on TBC")
    T:UNIT_AURA("UNIT_AURA", "target")
    eq(F.hooks.on_aura_change, hooks_event + 1, "a non-player UNIT_AURA is still filtered on TBC")
    -- Starting twice never builds a second loop.
    local armed_before = #F.after
    T:start_aura_poll()
    eq(#F.after, armed_before, "a second start_aura_poll arms nothing")
end
do
    -- 11b: off TBC the driver is byte-identical -- no state, only the range poll is
    -- armed, and no 0.05 timer ever reaches the aura hook (Wrath is the regression
    -- baseline; Era/Retail/Forever spot-check the family gate).
    local b = boot()
    local T, F = b.ST, b.sb
    eq(F.st.family, "WRATH", "the fixture runs the Wrath family")
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.aura_poll_running, nil, "Wrath never starts the aura poll")
    eq(T.aura_poll_interval, nil, "Wrath sets no aura cadence")
    eq(count_timers(b, 0.05), 1, "only the range poll is armed off TBC")
    local hooks_before = F.hooks.on_aura_change
    for _ = 1, 3 do
        local pending = timers_at(b, 0.05)
        pending[#pending].cb()
    end
    eq(F.hooks.on_aura_change, hooks_before, "no 0.05 loop reaches the aura hook off TBC")
    eq(count_timers(b, 0.05), 4, "the off-TBC 0.05 loop re-arms exactly once per firing")
    -- The event path still works off TBC (it is the only aura trigger there).
    T:UNIT_AURA("UNIT_AURA", "player")
    eq(F.hooks.on_aura_change, hooks_before + 1, "UNIT_AURA still parses off TBC")
end
do
    -- Family-gate spot checks: Era, Retail (stand-in engine) and Forever arm nothing.
    local gates = {
        { name = "era", opts = { project = 2, interface = 11509 }, ready = "stl" },
        { name = "retail", opts = { engine = "absent", project = 1, interface = 120100 }, ready = "none" },
        { name = "forever", opts = { engine = "forever", project = 18, interface = 16001 }, ready = "source" },
    }
    for i = 1, #gates do
        local g = gates[i]
        local b = boot(g.opts)
        local T = b.ST
        if g.ready == "stl" then
            fire_stl_ready(b)
        elseif g.ready == "source" then
            fire_source_ready(b)
        end
        fire_lrc_checkers(b)
        check(T.interfaces_are_initialised, "the " .. g.name .. " client initialised")
        eq(T.aura_poll_running, nil, "the " .. g.name .. " client never starts the aura poll")
        eq(T.aura_poll_interval, nil, "the " .. g.name .. " client sets no aura cadence")
        eq(count_timers(b, 0.05), 1, "the " .. g.name .. " client arms only the range poll")
    end
end
do
    -- 11c: a TBC tick inside the init window parses nothing (the guard is the gate)
    -- but keeps the loop alive, exactly like the UNIT_AURA handler.
    local b = build({ project = 5, interface = 20506 })
    local T, F = b.ST, b.sb
    T:OnInitialize()
    eq(F.st.family, "TBC", "the guard fixture runs the TBC family")
    local before = hook_snapshot(b)
    local timers_before = #F.after
    local ok, err = pcall(T.aura_poll_tick, T)
    check(ok, "an init-window aura tick does not error (" .. tostring(err) .. ")")
    hooks_unchanged(b, before, "an init-window tick never reaches the class hook")
    eq(#F.after, timers_before + 1, "an init-window tick still re-arms the loop")
    local ok_aura, err_aura = pcall(T.UNIT_AURA, T, "UNIT_AURA", "player")
    check(ok_aura, "an init-window UNIT_AURA does not error (" .. tostring(err_aura) .. ")")
    hooks_unchanged(b, before, "an init-window UNIT_AURA never reaches the class hook either")
end
do
    -- 12) Combat-enter resets the hunter shot log (H2 fight-scoping): entering combat
    -- on a hunter clears the rolling log so the post-fight report covers the new
    -- fight only; any other class (or a missing HUNTER module) leaves it alone.
    local b = boot()
    local T = b.ST
    local resets = 0
    T.player_class = "HUNTER"
    T.HUNTER = {
        reset_shot_log = function(self)
            resets = resets + 1
        end,
    }
    local ok, err = pcall(T.PLAYER_REGEN_DISABLED, T)
    check(ok, "combat-enter does not error on a hunter (" .. tostring(err) .. ")")
    eq(T.in_combat, true, "combat-enter marks in_combat")
    eq(resets, 1, "combat-enter resets the hunter shot log once")

    -- A second fight-start resets again (no one-shot latch).
    local ok2, err2 = pcall(T.PLAYER_REGEN_DISABLED, T)
    check(ok2, "a second combat-enter does not error (" .. tostring(err2) .. ")")
    eq(resets, 2, "each combat-enter resets the hunter shot log")

    -- Non-hunters never touch the log: the seeded HUNTER table carries no hook.
    local c = boot()
    local U = c.ST
    eq(U.player_class, "PALADIN", "the guard fixture runs a paladin")
    eq(U.HUNTER.reset_shot_log, nil, "the guard fixture wires no hunter reset hook")
    local ok3, err3 = pcall(U.PLAYER_REGEN_DISABLED, U)
    check(ok3, "combat-enter does not error on a non-hunter (" .. tostring(err3) .. ")")
    eq(U.in_combat, true, "combat-enter marks in_combat on a non-hunter too")
    eq(U.HUNTER.reset_shot_log, nil, "combat-enter adds no reset hook on a non-hunter")
end

--=========================================================================================
-- 13) Retail stub classes: MONK / DEMONHUNTER / EVOKER never nil-index a dispatch
--=========================================================================================
-- Hunter resweep ses_eaaf2f3b7ffeuygfA6RMet8AyF (HIGH, CONFIRMED): a Retail login for a
-- class with no class module used to nil-index at the unguarded dispatch sites (the
-- post_init guard, the rage/spellcast forwarders, the class_on_* wrappers, and the
-- bars set_bar_color guard). main.lua now ships inert ST.MONK / ST.DEMONHUNTER /
-- ST.EVOKER stub tables in token order, so every site resolves to a table and skips
-- its absent hook. In-game the AceDB ['**'] wildcard (config.lua) seeds the per-class
-- profile table and get_class_hands falls back to {}, so no class_hands or db change
-- is needed; this section seeds the same shape explicitly, then drives the login,
-- aura, cast, rage and swing dispatches for all 13 classes. CLEU registration is
-- class-independent on the classic line (G2: every classic-line class registers for
-- the neutral extra-attack/parry pre-pass; the class dispatch still forwards only to
-- the paladin/warrior readers), so no CLEU leg is needed here - the matrix lives in
-- bars_state §6 and the functional legs in real_wire_state.
do
    local ALL_CLASSES = {
        "DEATHKNIGHT", "DEMONHUNTER", "DRUID", "EVOKER", "HUNTER", "MAGE",
        "MONK", "PALADIN", "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
    }
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    -- Stub presence: every class token resolves to a table (the three new stubs are
    -- the pin; the rest guards against a future stub going missing the same way).
    for i = 1, #ALL_CLASSES do
        eq(type(T[ALL_CLASSES[i]]), "table", "ST." .. ALL_CLASSES[i] .. " exists for the dispatch sites")
    end

    -- Mirror the in-game shape the login path expects: the AceDB ['**'] seed for the
    -- profile table, and the anchor frames bars.lua builds for every hand.
    for i = 1, #ALL_CLASSES do
        if F.profile[ALL_CLASSES[i]] == nil then
            F.profile[ALL_CLASSES[i]] = F.class_db
        end
    end
    for _, hand in ipairs({ "mainhand", "offhand", "ranged" }) do
        local anchor = F.make_frame(hand .. ".anchor")
        anchor.hiding_anchor_frame = F.make_frame(hand .. ".hiding")
        anchor.bar_frame = F.make_frame(hand .. ".bar")
        anchor.bar_frame.visuals_frame = F.make_frame(hand .. ".visuals")
        anchor.bar_frame.visuals_frame.gcd_bar = F.make_frame(hand .. ".gcd_bar")
        T[hand].anchor_frame = anchor
        T[hand].onupdate = function() end
    end

    local before = hook_snapshot(b)
    for i = 1, #ALL_CLASSES do
        local cls = ALL_CLASSES[i]
        T.player_class = cls
        local function trial(name, fn, ...)
            local ok, err = pcall(fn, ...)
            check(ok, cls .. " " .. name .. " does not error (" .. tostring(err) .. ")")
        end
        trial("login (post_init)", T.post_init, T)
        trial("aura", T.UNIT_AURA, T, "UNIT_AURA", "player")
        trial("cast succeeded", T.UNIT_SPELLCAST_SUCCEEDED, T, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast-1", 403)
        trial("cast failed-quiet", T.UNIT_SPELLCAST_FAILED_QUIET, T, "UNIT_SPELLCAST_FAILED_QUIET", "player", "cast-1", 403)
        trial("lifecycle START", T.UNIT_SPELLCAST_START, T, "UNIT_SPELLCAST_START", "player", "cast-1", 403)
        trial("lifecycle DELAYED", T.UNIT_SPELLCAST_DELAYED, T, "UNIT_SPELLCAST_DELAYED", "player", "cast-1", 403)
        trial("lifecycle STOP", T.UNIT_SPELLCAST_STOP, T, "UNIT_SPELLCAST_STOP", "player", "cast-1", nil)
        trial("lifecycle INTERRUPTED", T.UNIT_SPELLCAST_INTERRUPTED, T, "UNIT_SPELLCAST_INTERRUPTED", "player", "cast-1", 403)
        trial("lifecycle FAILED", T.UNIT_SPELLCAST_FAILED, T, "UNIT_SPELLCAST_FAILED", "player", "cast-1", 403)
        trial("lifecycle CHANNEL_START", T.UNIT_SPELLCAST_CHANNEL_START, T, "UNIT_SPELLCAST_CHANNEL_START", "player", "cast-1", 403)
        trial("lifecycle CHANNEL_STOP", T.UNIT_SPELLCAST_CHANNEL_STOP, T, "UNIT_SPELLCAST_CHANNEL_STOP", "player", "cast-1", nil)
        trial("cast-queue change", T.CURRENT_SPELL_CAST_CHANGED, T, "CURRENT_SPELL_CAST_CHANGED", false)
        trial("rage update", T.UNIT_POWER_FREQUENT, T, "UNIT_POWER_FREQUENT", "player", "RAGE")
        trial("non-rage power", T.UNIT_POWER_FREQUENT, T, "UNIT_POWER_FREQUENT", "player", "MANA")
        trial("equipment change", T.PLAYER_EQUIPMENT_CHANGED, T, "PLAYER_EQUIPMENT_CHANGED", 16, true)
        trial("cooldown update", T.SPELL_UPDATE_COOLDOWN, T)
        trial("autorepeat start", T.START_AUTOREPEAT_SPELL, T)
        trial("autorepeat stop", T.STOP_AUTOREPEAT_SPELL, T)
        trial("talent group", T.ACTIVE_TALENT_GROUP_CHANGED, T, "ACTIVE_TALENT_GROUP_CHANGED", 1)
        trial("talent points", T.CHARACTER_POINTS_CHANGED, T, "CHARACTER_POINTS_CHANGED")
        trial("swing start", T.SWING_TIMER_START, T, "SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
        trial("swing update", T.SWING_TIMER_UPDATE, T, "SWING_TIMER_UPDATE", 2.6, F.clock + 2.6, "mainhand")
        trial("swing stop", T.SWING_TIMER_STOP, T, "SWING_TIMER_STOP", "mainhand")
        trial("combat exit", T.PLAYER_REGEN_ENABLED, T)
        trial("combat enter", T.PLAYER_REGEN_DISABLED, T)
    end

    -- The wired class reached its hooks exactly once per dispatch; every other class
    -- (stubs included) stayed silent, so the stubs are inert.
    eq(F.hooks.post_init, before.post_init + 1, "the login dispatch reached the wired post_init once")
    eq(F.hooks.on_aura_change, before.on_aura_change + 1, "the aura dispatch reached the wired hook once")
    eq(F.hooks.on_spellcast_succeeded, before.on_spellcast_succeeded + 1, "the succeeded dispatch reached the wired hook once")
    eq(F.hooks.on_spellcast_failed_quiet, before.on_spellcast_failed_quiet + 1, "the failed-quiet dispatch reached the wired hook once")
    eq(F.hooks.on_spellcast_event, before.on_spellcast_event + 7, "the seven lifecycle dispatches reached the wired hook")
    eq(F.hooks.on_current_spell_cast_changed, before.on_current_spell_cast_changed + 1, "the cast-queue dispatch reached the wired hook once")
    eq(F.hooks.on_rage_update, before.on_rage_update + 1, "the rage dispatch reached the wired hook once")
    eq(F.hooks.on_cooldown_update, before.on_cooldown_update + 1, "the cooldown dispatch reached the wired hook once")
    eq(F.hooks.on_autorrepeat_event, before.on_autorrepeat_event + 2, "both autorepeat dispatches reached the wired hook")
    eq(F.hooks.on_talents_changed, before.on_talents_changed + 2, "both talent dispatches reached the wired hook")
    eq(F.hooks.on_combat_exit, before.on_combat_exit + 1, "the combat-exit dispatch reached the wired hook once")
end

--=========================================================================================
-- 14) SWING_TIMER_* nil-bar guards: an unknown hand never errors, notices once
--=========================================================================================
-- Live errors (operator screenshot): SWING_TIMER_START indexed a nil self[hand] and the
-- SWING_TIMER_STOP deferred callback touched a bar that was gone. Every guarded handler
-- takes the same shape -- local bar, one-time notice, return -- and the STOP callback
-- re-checks the bar at fire time.
do
    -- Each guarded handler prints the one-time notice on its own first unknown
    -- hand: a fresh boot per handler, so stripping any single notice fails.
    local cases = {
        { "START", "SWING_TIMER_START", function(T, clock)
            return pcall(T.SWING_TIMER_START, T, "SWING_TIMER_START", 2.6, clock + 2.6, "bogus")
        end },
        { "STOP", "SWING_TIMER_STOP", function(T)
            return pcall(T.SWING_TIMER_STOP, T, "SWING_TIMER_STOP", "bogus")
        end },
        { "UPDATE", "SWING_TIMER_UPDATE", function(T, clock)
            return pcall(T.SWING_TIMER_UPDATE, T, "SWING_TIMER_UPDATE", 2.6, clock + 2.6, "bogus")
        end },
        { "PAUSED", "SWING_TIMER_PAUSED", function(T)
            return pcall(T.SWING_TIMER_PAUSED, T, "SWING_TIMER_PAUSED", "bogus")
        end },
    }
    for i = 1, #cases do
        local b = boot()
        local T, F = b.ST, b.sb
        fire_stl_ready(b)
        fire_lrc_checkers(b)
        local notices_before = #F.notices
        local ok, err = cases[i][3](T, F.clock)
        check(ok, "unknown-hand " .. cases[i][1] .. " does not error (" .. tostring(err) .. ")")
        eq(#F.notices, notices_before + 1, "the first unknown hand prints exactly one notice (" .. cases[i][2] .. ")")
        contains(F.notices[#F.notices], "bogus", "the unknown-hand notice names the hand (" .. cases[i][2] .. ")")
    end
end
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    local notices_before = #F.notices

    -- Unknown hands on all four guarded handlers: no error, no state.
    local ok_start, err_start = pcall(T.SWING_TIMER_START, T, "SWING_TIMER_START", 2.6, F.clock + 2.6, "bogus")
    check(ok_start, "unknown-hand START does not error (" .. tostring(err_start) .. ")")
    local ok_stop, err_stop = pcall(T.SWING_TIMER_STOP, T, "SWING_TIMER_STOP", "bogus")
    check(ok_stop, "unknown-hand STOP does not error (" .. tostring(err_stop) .. ")")
    local ok_update, err_update = pcall(T.SWING_TIMER_UPDATE, T, "SWING_TIMER_UPDATE", 2.6, F.clock + 2.6, "bogus")
    check(ok_update, "unknown-hand UPDATE does not error (" .. tostring(err_update) .. ")")
    local ok_paused, err_paused = pcall(T.SWING_TIMER_PAUSED, T, "SWING_TIMER_PAUSED", "bogus")
    check(ok_paused, "unknown-hand PAUSED does not error (" .. tostring(err_paused) .. ")")
    eq(#F.notices, notices_before + 1, "four unknown hands still print exactly one notice")
    eq(#F.new_timers, 0, "an unknown-hand STOP arms no deferred timer")
    near(T.mainhand.speed, 2.6, "an unknown-hand START leaves the real bar alone")

    -- A second unknown hand (different name): still no error, still one notice.
    local ok_again, err_again = pcall(T.SWING_TIMER_START, T, "SWING_TIMER_START", 2.6, F.clock + 2.6, "nope")
    check(ok_again, "a second unknown hand still does not error (" .. tostring(err_again) .. ")")
    eq(#F.notices, notices_before + 1, "later unknown hands do not re-print the notice")

    -- Valid hands still work after the guards tripped.
    local ok_valid, err_valid = pcall(T.SWING_TIMER_START, T, "SWING_TIMER_START", 3.0, F.clock + 3.0, "mainhand")
    check(ok_valid, "a valid START still runs (" .. tostring(err_valid) .. ")")
    near(T.mainhand.speed, 3.0, "a valid START writes the bar speed")
    near(T.mainhand.ends_at, F.clock + 3.0, "a valid START writes the bar expiry")
    T:SWING_TIMER_PAUSED("SWING_TIMER_PAUSED", "mainhand")
    eq(T.mainhand.is_paused, true, "a valid PAUSED pauses the bar")
    T:SWING_TIMER_UPDATE("SWING_TIMER_UPDATE", 3.0, F.clock + 3.0, "mainhand")
    eq(T.mainhand.is_paused, false, "a valid UPDATE unpauses the bar")
    near(T.mainhand.speed, 3.0, "a valid UPDATE writes the bar speed")
    local timers_before = #F.new_timers
    T:SWING_TIMER_STOP("SWING_TIMER_STOP", "mainhand")
    eq(#F.new_timers, timers_before + 1, "a valid STOP arms the deferred timer")
    F.new_timers[#F.new_timers].cb()
    eq(T.mainhand.is_full, true, "the fired STOP timer marks the bar full")

    -- The bar vanishes between arm and fire: the deferred callback stays silent.
    T:SWING_TIMER_STOP("SWING_TIMER_STOP", "mainhand")
    local deferred = F.new_timers[#F.new_timers].cb
    local saved = T.mainhand
    T.mainhand = nil
    local ok_gone, err_gone = pcall(deferred)
    check(ok_gone, "a STOP timer firing after the bar is gone does not error (" .. tostring(err_gone) .. ")")
    eq(#F.notices, notices_before + 1, "the vanished-bar fire adds no second notice")
    T.mainhand = saved
    T:SWING_TIMER_START("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    near(T.mainhand.speed, 2.6, "the restored bar takes swings again")
end

--=========================================================================================
-- 14b) Swing-engine wire shapes: the dispatcher drops the classic unit-id lead
--=========================================================================================
-- TBC hunter ranged bar, 2026-10-21: the vendored classic library re-fires its
-- UNIT_SWING_TIMER_* events as SWING_TIMER_* WITH the unit id leading
-- (Fire(legacy, unitId, speed, ...)), while swing_source fires speed-first; the
-- app's handlers take speed-first. Without the dispatcher's normalisation the
-- classic payloads misalign by one argument (bar.speed becomes "player", a STOP
-- names a hand that is really an expiry timestamp) and the bars render their
-- init seed once, then freeze - with no error, because nothing throws. These
-- pins drive T.callback_event_handler with both engines' exact wire shapes.
do
    local b = boot({ class = "HUNTER", engine = "vendored", interface = 20506, project = 5 })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    check(T.interfaces_are_initialised, "wire: the TBC hunter fixture reached a full init")

    -- Classic wire (vendored lib): the unit id leads. The dispatcher strips it,
    -- so the ranged bar takes the cycle and the wire counters record receipt.
    T.callback_event_handler("SWING_TIMER_START", "player", 3.1, F.clock + 3.1, "ranged")
    eq(type(T.ranged.speed), "number", "wire: a classic START writes a numeric speed")
    near(T.ranged.speed, 3.1, "wire: a classic START writes the bar speed")
    near(T.ranged.ends_at, F.clock + 3.1, "wire: a classic START writes the bar expiry")
    eq(T.swing_wire_counts.ranged.start, 1, "wire: a classic START is counted")

    T.callback_event_handler("SWING_TIMER_UPDATE", "player", 3.1, F.clock + 3.1, "ranged")
    near(T.ranged.speed, 3.1, "wire: a classic UPDATE writes the bar speed")
    eq(T.swing_wire_counts.ranged.update, 1, "wire: a classic UPDATE is counted")

    local timers_before = #F.new_timers
    T.callback_event_handler("SWING_TIMER_STOP", "player", "ranged")
    eq(#F.new_timers, timers_before + 1, "wire: a classic STOP arms the deferred timer")
    eq(T.swing_wire_counts.ranged.stop, 1, "wire: a classic STOP is counted")

    -- Forever wire (swing_source): speed leads, no unit id. The dispatcher leaves
    -- it untouched - stripping here would eat the speed itself.
    T.callback_event_handler("SWING_TIMER_START", 2.4, F.clock + 2.4, "ranged")
    near(T.ranged.speed, 2.4, "wire: a Forever START writes the bar speed")
    eq(T.swing_wire_counts.ranged.start, 2, "wire: a Forever START is counted")

    -- A non-swing callback keeps its exact args through the same dispatcher.
    T.callback_event_handler("GCD_STARTED", 1.2, 101.2)
    near(T.gcd.duration, 1.2, "wire: a plain GCD_STARTED keeps its args")
    eq(T.swing_wire_counts.ranged.start, 2, "wire: a GCD callback touches no wire count")

    -- A Forever STOP (hand only, no unit id) must survive the strip: the hand
    -- itself is a string, so the normalisation keys on the unit-id tokens,
    -- never on "any leading string".
    local timers_before_2 = #F.new_timers
    T.callback_event_handler("SWING_TIMER_STOP", "ranged")
    eq(#F.new_timers, timers_before_2 + 1, "wire: a Forever STOP arms the deferred timer")
    eq(T.swing_wire_counts.ranged.stop, 2, "wire: a Forever STOP is counted")

    -- The diag runtime line exposes the wire.
    local notices_before = #F.notices
    b.env.LE_EXPANSION_LEVEL_CURRENT = 1
    T:print_runtime_diag()
    eq(#F.notices, notices_before + 1, "wire: the diag line prints")
    contains(F.notices[#F.notices], "swing_ranged=2/1/2", "wire: the diag line carries the ranged counts")
    contains(F.notices[#F.notices], "swing_last=STOP:ranged", "wire: the diag line carries the last cycle event")
    contains(F.notices[#F.notices], "proj=5", "wire: the diag line carries the project id")
    contains(F.notices[#F.notices], "exp=1", "wire: the diag line carries the expansion level")
    contains(F.notices[#F.notices], "bcc=5", "wire: the diag line carries the BCC project constant")
    contains(F.notices[#F.notices], "swing_engine=vendored-lib(lib)",
        "wire: the diag line names the active engine and why it won")
end

--=========================================================================================
-- 14c) Completion flash on a superseded Forever cycle (bar-polish pass 2)
--=========================================================================================
-- The Forever engine fires SWING_TIMER_START per landed PLAYER_SWING and supersedes
-- the previous cycle's scheduled STOP (swing_source.lua), so the STOP-triggered flash
-- never fired during continuous combat. main.lua now flashes from the START handler
-- when the Forever engine's START supersedes a live previous cycle. These pins drive
-- the real dispatcher with the engine's speed-first wire shape and spy on
-- trigger_swing_flash (bars.lua's seam, which carries the enable_flash gate itself;
-- bars_state.lua pins that gate and the fade). The classic engine must not flash on
-- START (its STOP already does - a second flash would double-fire), a first swing
-- after init/stop must not flash, a paused cycle has not landed yet, a synthetic
-- on_our_axis fallback START keeps its own STOP flash, and the extra-attack
-- suppression pairing must consume an armed START without flashing or re-anchoring.
do
    local b = boot({ engine = "forever", project = 18, interface = 16001, class = "HUNTER" })
    local T, F = b.ST, b.sb
    fire_source_ready(b)
    fire_lrc_checkers(b)
    check(T.interfaces_are_initialised, "flash: the Forever fixture reached a full init")
    eq(T.swing_engine, "forever-source", "flash: the fixture runs the Forever source engine")
    local flashes = {}
    T.trigger_swing_flash = function(_, hand) flashes[#flashes + 1] = hand end

    -- Init seeds every hand from SwingTimerInfo and post_init marks them full, so the
    -- seeded cycle reads finished: the first real swing flashes nothing.
    eq(T.mainhand.is_full, true, "flash: the init-seeded mainhand reads full (finished)")
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 0, "flash: the first swing after init does not flash")
    near(T.mainhand.speed, 2.6, "flash: the first swing still anchors the cycle")

    -- Continuous combat: each new swing supersedes the live previous cycle, whose
    -- landing is exactly what the new PLAYER_SWING announces.
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 1, "flash: a superseding Forever START flashes the landed swing")
    eq(flashes[1], "mainhand", "flash: the flash names the superseded hand")
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 2, "flash: every landed strike in continuous combat flashes")

    -- The ranged hand follows the same rule (its first START meets the full seed).
    T.callback_event_handler("SWING_TIMER_START", 2.8, F.clock + 2.8, "ranged")
    eq(#flashes, 2, "flash: the ranged first swing after init does not flash")
    F.clock = F.clock + 2.8
    T.callback_event_handler("SWING_TIMER_START", 2.8, F.clock + 2.8, "ranged")
    eq(#flashes, 3, "flash: a superseding ranged START flashes")
    eq(flashes[3], "ranged", "flash: the ranged flash names the ranged hand")

    -- A cycle that ends with no next swing still flashes from STOP, exactly once, and
    -- the deferred full timer then makes the next swing a first-after-stop (no flash).
    local timers_before = #F.new_timers
    T.callback_event_handler("SWING_TIMER_STOP", "mainhand")
    eq(#flashes, 4, "flash: the expiry STOP still flashes")
    check(T.mainhand.is_full_timer ~= nil, "flash: the STOP arms the deferred full timer")
    F.new_timers[timers_before + 1].cb()
    eq(T.mainhand.is_full, true, "flash: the fired STOP timer marks the bar full")
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 4, "flash: the first swing after a stop does not flash")

    -- Supersede flashes resume once a live cycle exists again; a paused previous
    -- cycle has not landed, so it never flashes.
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 5, "flash: supersede flashes resume on the next landed swing")
    T.mainhand.is_paused = true
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 5, "flash: a paused previous cycle does not flash")

    -- A synthetic fallback START (on_our_axis) never flashes on START: its own
    -- scheduled STOP carries that flash. The engine START that supersedes the
    -- fallback-anchored cycle flashes normally.
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand", true)
    eq(#flashes, 5, "flash: a synthetic fallback START does not flash")
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 6, "flash: the engine START superseding it flashes")
    check(T.callback_errors == nil, "flash: no Forever swing handler threw into the fan-out")
end
do
    -- Classic engine: START never flashes (the cycle-end STOP does), so no double
    -- flash and no flash on the library's reset STARTs.
    local b = boot({ class = "HUNTER", engine = "vendored", interface = 20506, project = 5 })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.swing_engine, "vendored-lib", "flash: the classic fixture runs the vendored library")
    local flashes = {}
    T.trigger_swing_flash = function(_, hand) flashes[#flashes + 1] = hand end

    T.callback_event_handler("SWING_TIMER_START", "player", 3.1, F.clock + 3.1, "mainhand")
    eq(#flashes, 0, "flash: the classic first START does not flash")
    F.clock = F.clock + 3.1
    T.callback_event_handler("SWING_TIMER_START", "player", 3.1, F.clock + 3.1, "mainhand")
    eq(#flashes, 0, "flash: a classic START superseding a live cycle does not flash")
    T.callback_event_handler("SWING_TIMER_STOP", "player", "mainhand")
    eq(#flashes, 1, "flash: the classic STOP flashes exactly once")
    eq(flashes[1], "mainhand", "flash: the classic STOP flash names the hand")
    check(T.callback_errors == nil, "flash: no classic swing handler threw into the fan-out")
end
do
    -- Pending STOP completion cancelled by a prompt swing: the STOP already flashed,
    -- the prompt START (inside the defer window) must not flash again, and its cycle
    -- flashes normally when the next swing supersedes it (the cancelled timer handle
    -- must not read as a permanent completion).
    local b = boot({ engine = "forever", project = 18, interface = 16001, class = "HUNTER" })
    local T, F = b.ST, b.sb
    fire_source_ready(b)
    fire_lrc_checkers(b)
    local flashes = {}
    T.trigger_swing_flash = function(_, hand) flashes[#flashes + 1] = hand end

    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 1, "flash-pending: the superseding swing flashes")
    T.callback_event_handler("SWING_TIMER_STOP", "mainhand")
    eq(#flashes, 2, "flash-pending: the expiry STOP flashes")
    check(T.mainhand.is_full_timer ~= nil, "flash-pending: the STOP completion is pending")
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 2, "flash-pending: the prompt swing does not re-flash the STOP landing")
    eq(T.mainhand.is_full_timer, nil, "flash-pending: the cancelled handle is spent")
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 3, "flash-pending: the prompt cycle flashes when its swing lands")
    check(T.callback_errors == nil, "flash-pending: no swing handler threw into the fan-out")
end
do
    -- Extra-attack suppression pairing survives the seam: an armed suppressed START
    -- is consumed without flashing or re-anchoring, and its tail STOP is swallowed
    -- without flashing (the classic pairing, unchanged, on the Forever engine too).
    local b = boot({ engine = "forever", project = 18, interface = 16001, class = "HUNTER" })
    local T, F = b.ST, b.sb
    fire_source_ready(b)
    fire_lrc_checkers(b)
    local flashes = {}
    T.trigger_swing_flash = function(_, hand) flashes[#flashes + 1] = hand end

    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    F.clock = F.clock + 2.6
    T.callback_event_handler("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(#flashes, 1, "flash-suppress: a live cycle is established (one supersede flash)")

    -- Arm exactly what the interrupted-cycle STOP pairing leaves behind.
    T.suppress_armed = { mainhand = true }
    T.extra_attack_pending = 1
    local ends_before = T.mainhand.ends_at
    T.callback_event_handler("SWING_TIMER_START", 1.9, F.clock + 1.9, "mainhand")
    eq(#flashes, 1, "flash-suppress: the suppressed extra START does not flash")
    eq(T.extra_attack_pending, 0, "flash-suppress: the pending extra is consumed")
    eq(T.suppress_armed.mainhand, nil, "flash-suppress: the arm is consumed")
    check(T.suppress_next_stop ~= nil and T.suppress_next_stop.mainhand == true,
        "flash-suppress: the tail STOP is armed")
    near(T.mainhand.speed, 2.6, "flash-suppress: the suppressed START does not re-anchor")
    near(T.mainhand.ends_at, ends_before, "flash-suppress: the live cycle keeps its expiry")

    local timers_before = #F.new_timers
    T.callback_event_handler("SWING_TIMER_STOP", "mainhand")
    eq(#flashes, 1, "flash-suppress: the tail STOP does not flash")
    eq(T.suppress_next_stop.mainhand, nil, "flash-suppress: the tail arm is consumed")
    eq(#F.new_timers, timers_before, "flash-suppress: the tail STOP arms no full timer")
    check(T.callback_errors == nil, "flash-suppress: no swing handler threw into the fan-out")
end

--=========================================================================================
-- 15) F2: the PLAYER_TARGET_SET_ATTACKING guard has a real production path
--=========================================================================================
-- Deep audit (bench/deep_audit_2026-10-19.md, F2): the event was registered on every
-- classic-line client, but self.has_oh was initialised false and never set again, so
-- the handler body always returned at its guard - a registered dead event. The suite
-- used to defeat the guard by hand (T.has_oh = true), which is exactly what hid the
-- defect. These pins drive the production path instead: check_weapons derives has_oh
-- from the offhand-presence probe (api.UnitAttackSpeed's offhand speed), and the
-- guard opens on its own.
do
    -- A warrior with an offhand weapon: the class has an offhand bar and the probe
    -- reports an offhand speed.
    local b = boot({ class = "WARRIOR", use_offhand = true })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    check(T.interfaces_are_initialised, "F2: the fixture reached a full init")
    eq(T.player_class, "WARRIOR", "F2: the fixture plays a warrior")
    eq(T.offhand.has_weapon, true, "F2: check_weapons detects the offhand weapon")
    eq(T.has_oh, true, "F2: has_oh is derived from the offhand probe, not hand-set")
    eq(T:has_hand("offhand"), true, "F2: a warrior has an offhand bar")

    -- The guard opens on its own: an overdue offhand cycle is re-synced.
    T.offhand.speed = 3.6
    T.offhand.start = 0
    T:PLAYER_TARGET_SET_ATTACKING("PLAYER_TARGET_SET_ATTACKING")
    eq(F.counts.bar_color, 1, "F2: the offhand recolour runs on the production path")
    near(T.offhand.start, F.clock - 3.6, "F2: the offhand timer is snapped to now minus speed")
    near(T.offhand.ends_at, F.clock, "F2: the offhand cycle end moves with the start")

    -- A cycle that is not overdue is left alone (no false re-sync).
    T.offhand.start = F.clock
    T.offhand.ends_at = F.clock + 3.6
    T:PLAYER_TARGET_SET_ATTACKING("PLAYER_TARGET_SET_ATTACKING")
    eq(F.counts.bar_color, 1, "F2: a live offhand cycle is not re-synced")
    near(T.offhand.start, F.clock, "F2: a live offhand cycle keeps its start")

    -- Before the first swing (and on the inert stand-in) the cycle fields are nil:
    -- there is nothing to re-sync, and the handler must not error.
    T.offhand.speed = nil
    T.offhand.start = nil
    local ok_nil, err_nil = pcall(T.PLAYER_TARGET_SET_ATTACKING, T, "PLAYER_TARGET_SET_ATTACKING")
    check(ok_nil, "F2: a nil offhand cycle does not error (" .. tostring(err_nil) .. ")")
    eq(F.counts.bar_color, 1, "F2: a nil offhand cycle triggers no recolour")

    -- A zero-length cycle would divide by zero in the bar's progress maths.
    T.offhand.speed = 0
    T.offhand.start = 0
    local ok_zero, err_zero = pcall(T.PLAYER_TARGET_SET_ATTACKING, T, "PLAYER_TARGET_SET_ATTACKING")
    check(ok_zero, "F2: a zero-length offhand cycle does not error (" .. tostring(err_zero) .. ")")
    eq(T.offhand.start, 0, "F2: a zero-length offhand cycle is left alone")
end

do
    -- No offhand weapon: the guard stays shut, and the handler does nothing.
    local b = boot({ class = "WARRIOR" })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.offhand.has_weapon, false, "F2: a two-hander has no offhand weapon")
    eq(T.has_oh, false, "F2: without an offhand weapon the guard stays shut")
    T.offhand.speed = 3.6
    T.offhand.start = 0
    T:PLAYER_TARGET_SET_ATTACKING("PLAYER_TARGET_SET_ATTACKING")
    eq(T.offhand.start, 0, "F2: without an offhand weapon the offhand timer is untouched")
    eq(F.counts.bar_color, nil, "F2: without an offhand weapon nothing is recoloured")

    -- Equipping and unequipping an offhand weapon opens and closes the guard
    -- through the same production path (PLAYER_EQUIPMENT_CHANGED -> check_weapons).
    F.use_offhand = true
    T:PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED", 17, true)
    eq(T.has_oh, true, "F2: equipping an offhand weapon opens the guard")
    eq(T.offhand.has_weapon, true, "F2: the offhand weapon state follows the equip")
    F.use_offhand = false
    T:PLAYER_EQUIPMENT_CHANGED("PLAYER_EQUIPMENT_CHANGED", 17, true)
    eq(T.has_oh, false, "F2: unequipping the offhand weapon closes the guard again")
end

do
    -- A paladin has an offhand weapon but no offhand bar: the recolour would touch
    -- frames that were never created, so the handler must leave the offhand alone.
    local b = boot({ class = "PALADIN", use_offhand = true })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.has_oh, true, "F2: the paladin fixture detects the offhand weapon")
    eq(T:has_hand("offhand"), false, "F2: a paladin has no offhand bar")
    T.offhand.speed = 3.6
    T.offhand.start = 0
    local ok, err = pcall(T.PLAYER_TARGET_SET_ATTACKING, T, "PLAYER_TARGET_SET_ATTACKING")
    check(ok, "F2: a class without an offhand bar does not error (" .. tostring(err) .. ")")
    eq(T.offhand.start, 0, "F2: a class without an offhand bar leaves the offhand timer alone")
    eq(F.counts.bar_color, nil, "F2: a class without an offhand bar does not recolour")
end

--=========================================================================================
-- 16) F1: the chained error handler is installed at init and removed at logout
--=========================================================================================
-- Deep audit (bench/deep_audit_2026-10-19.md, F1): install_error_handler had no
-- caller in the whole tree, so the ring was never written and /st diag printed
-- "errors none" as a fact when nothing could have been observed.
do
    local b = boot()
    local T, F = b.ST, b.sb
    eq(F.diag.installs, 0, "F1: the chain is not installed before the init")
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(F.diag.installs, 1, "F1: init installs the chained error handler once")
    check(F.events["PLAYER_LOGOUT"] ~= nil, "F1: PLAYER_LOGOUT is registered")

    -- Idempotence: a late library report must not install a second chain.
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(F.diag.installs, 1, "F1: a repeated init report does not install the chain twice")

    -- The session's end removes the chain again.
    T:PLAYER_LOGOUT()
    eq(F.diag.uninstalls, 1, "F1: PLAYER_LOGOUT removes the chained error handler")
    T:PLAYER_LOGOUT()
    eq(F.diag.uninstalls, 2, "F1: the removal is unconditional (a second logout repeats it)")
end

--=========================================================================================
-- 16b) H2: the logout flushes the practice progression session
--=========================================================================================
-- Deep audit (2026-10-20, H2): the progression session's completion bonus, its daily
-- streak, its run, its time active and its bounded history row were written by ONE
-- caller - the practice session's stop. A player who practised and then logged out
-- (or reloaded) kept the per-attempt XP and lost everything else, with no error and
-- no notice. The logout handler must call the flush, and the flush must be reached
-- even when the practice module is not loaded at all.
do
    local b = boot()
    local T, F = b.ST, b.sb
    local calls, seen_self = 0, nil
    F.st.practice_ui = {
        flush_progress_session = function(self)
            calls = calls + 1
            seen_self = self
            return true
        end,
    }
    T:PLAYER_LOGOUT()
    eq(calls, 1, "H2: the logout handler flushes the practice progression session")
    eq(seen_self, T, "H2: the flush receives the addon object")

    -- A second logout (the client can fire it twice) flushes again - the flush
    -- itself is idempotent, the handler is unconditional.
    T:PLAYER_LOGOUT()
    eq(calls, 2, "H2: the logout handler flushes unconditionally")

    -- Without the practice module the handler still runs cleanly.
    F.st.practice_ui = nil
    local ok, err = pcall(function() T:PLAYER_LOGOUT() end)
    check(ok, "H2: the logout handler survives a missing practice UI module (" .. tostring(err) .. ")")
end

--=========================================================================================
-- 16c) M1: the logout flush's failure is COUNTED, not swallowed (re-audit 2026-10-20)
--=========================================================================================
-- The flush used to run under a bare pcall and the error was thrown away - the very
-- data class H2 was filed for (the completion bonus, the daily streak, the run, the
-- time active and the history row) went silent again, with no counter and no notice.
-- The house contract (st.guard.run) counts the failure, reports the FIRST one once
-- (never a chat flood) and shows the count in /st diag's bar_hook_errors line.
do
    local b = boot()
    local T, F = b.ST, b.sb
    local thrown = 0
    F.st.practice_ui = {
        flush_progress_session = function()
            thrown = thrown + 1
            error("flush boom")
        end,
    }
    local ok, err = pcall(function() T:PLAYER_LOGOUT() end)
    check(ok, "M1: the logout handler survives a throwing flush (" .. tostring(err) .. ")")
    eq(thrown, 1, "M1: the throwing flush is called once")
    check(type(T.bar_hook_errors) == "table", "M1: the failure leaves a counter behind")
    eq(type(T.bar_hook_errors) == "table" and T.bar_hook_errors.by_site["practice:logout"] or nil, 1,
        "M1: the counter names the logout flush site")
    eq(type(T.bar_hook_errors) == "table" and T.bar_hook_errors.count or nil, 1,
        "M1: the failure is counted once")
    -- The first failure of the site is announced once, through the addon's own chat path.
    local function announcements()
        local n = 0
        for _, notice in ipairs(F.notices) do
            if notice:find("practice:logout", 1, true) then n = n + 1 end
        end
        return n
    end
    eq(announcements(), 1, "M1: the first failure is announced once")
    -- A second logout counts again and does NOT announce again.
    pcall(function() T:PLAYER_LOGOUT() end)
    eq(T.bar_hook_errors.by_site["practice:logout"], 2, "M1: every failure keeps counting")
    eq(announcements(), 1, "M1: the site is announced once, not per failure")
    -- The /st diag runtime line is the reader of that counter.
    run_cmd(b, "st", "diag")
    contains(F.notices[#F.notices], "bar_hook_errors=2",
        "M1: the diag runtime line shows the counted failure")
end

--=========================================================================================
-- 16d) Guard quarantine reset (2.3.1 review fix): PLAYER_ENTERING_WORLD clears
-- the quarantine + throw counters so a loading-screen burst cannot condemn a
-- hook for the session, but first_reported SURVIVES - a permanently broken
-- site must not re-print its isolated-error line on every world entry.
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    local guard = F.st.guard
    check(type(guard.reset_quarantine) == "function", "guard reset: reset_quarantine exists")
    local SITE = "test:reset-site"
    local function site_announcements()
        local n = 0
        for _, notice in ipairs(F.notices) do
            if notice:find(SITE, 1, true) then n = n + 1 end
        end
        return n
    end
    -- Drive the site to quarantine (first-error announcement + quarantine line).
    for _ = 1, (guard.QUARANTINE_THROWS or 25) do
        guard.note(T, SITE, "boom")
    end
    eq(guard.quarantined(T, SITE), true, "guard reset: the site quarantines at the threshold")
    local announced_at_quarantine = site_announcements()
    check(announced_at_quarantine >= 2, "guard reset: first-error + quarantine lines announced")
    -- The PEW reset clears the quarantine and the throw counter...
    guard.reset_quarantine(T)
    eq(guard.quarantined(T, SITE), false, "guard reset: the quarantine clears")
    eq(T.bar_hook_errors.by_site[SITE], nil, "guard reset: the throw counter clears")
    -- ...but first_reported survives: the next throw counts without re-announcing.
    guard.note(T, SITE, "boom again")
    eq(T.bar_hook_errors.by_site[SITE], 1, "guard reset: throwing re-arms the counter from zero")
    eq(site_announcements(), announced_at_quarantine,
        "guard reset: no second first-error announcement after the reset")
    -- Nil/junk owners never throw.
    check(pcall(guard.reset_quarantine, nil), "guard reset: a nil owner does not throw")
end

--=========================================================================================
-- 17) F5 / F7 / F11: the runtime diag line, the dead helper, the tautology asserts
--=========================================================================================
do
    -- F5: the HUD's combat-log registration counter was write-only - hud.lua's
    -- comment named a /st diag reader that did not exist. The runtime line is it.
    local b = boot()
    local F = b.sb
    F.st.hud = { cleu_register_errors = 3 }
    run_cmd(b, "st", "diag")
    contains(F.notices[#F.notices], "hud_cleu_register_errors=3",
        "F5: the runtime diag line reads the HUD's combat-log registration counter")
    F.st.hud = nil
    run_cmd(b, "st", "diag")
    contains(F.notices[#F.notices], "hud_cleu_register_errors=0",
        "F5: without the HUD module the counter renders zero")
end

do
    -- F7: needs_gcd had no callers, and its per-hand table reads auto-created
    -- synthetic AceDB tables - a future caller would have read a plausible
    -- non-real table. The helper is gone.
    local main_src = read("main.lua")
    check(main_src:find("needs_gcd", 1, true) == nil,
        "F7: the dead needs_gcd helper is gone from main.lua")

    -- F11: the "assert(event == event)" tautologies were runtime asserts doing a
    -- linter's job. The handlers name their unused arguments instead.
    local code_only = {}
    for line in main_src:gmatch("[^\r\n]+") do
        if not line:match("^%s*%-%-") then
            code_only[#code_only + 1] = line
        end
    end
    local main_code = table.concat(code_only, "\n")
    check(main_code:find("assert(event", 1, true) == nil,
        "F11: main.lua has no unused-argument tautology asserts")
    local handlers = {
        "ST:CURRENT_SPELL_CAST_CHANGED(_event, is_cancelled)",
        "ST:PLAYER_ENTERING_WORLD(_event, _is_initial_login, _is_reloading_ui)",
        "ST:PLAYER_EQUIPMENT_CHANGED(_event, slot, _has_current)",
        "ST:UNIT_AURA(_event, unit_id, _is_full_update, _updated_auras)",
        "ST:UNIT_POWER_FREQUENT(_event, unit_id, powerType)",
        "ST:UNIT_SPELLCAST_FAILED_QUIET(_event, unit_id, cast_guid, spell_id)",
        "ST:UNIT_SPELLCAST_SUCCEEDED(_event, unit_id, cast_guid, spell_id)",
    }
    for i = 1, #handlers do
        check(main_src:find("function " .. handlers[i], 1, true) ~= nil,
            "F11: " .. handlers[i] .. " names its unused arguments")
    end
end

--=========================================================================================
-- 18) Output policy: main.lua reaches the chat path, never the client's global print
--=========================================================================================
-- The bars lane (bench/bars_print_policy_2026-10-19.md) removed the
-- `local print = st.utils.print_msg` alias from bars.lua and routed its module-parse
-- trailer through st.utils.print_msg explicitly. main.lua carried the same alias shape
-- and the same bare global print in its trailer; the policy that replaced it is pinned
-- here:
--   - no bare print call survives anywhere in main.lua (source scan, comments included),
--   - main.lua defines no print alias (the ambiguous identifier is gone),
--   - the module-parse trailer reaches the chat frame when the debug switch is on,
--   - the client's global print is never called.
do
    -- The source scan: "st.utils.print_msg(" never contains "print(", so every hit here
    -- is a bare call to the client's global print - live code or a commented-out debug
    -- line alike.
    local src_file = io.open(ROOT .. "main.lua", "r")
    local src = src_file and src_file:read("*a") or nil
    if src_file then src_file:close() end
    check(src ~= nil, "output policy: main.lua is readable")
    local bare = 0
    if src then
        for line in src:gmatch("[^\n]+") do
            if line:find("print%(") then
                bare = bare + 1
            end
        end
    end
    eq(bare, 0, "output policy: main.lua calls no bare print (chat output is st.utils.print_msg)")
    check(src ~= nil and src:find("\nlocal print =", 1, true) == nil,
        "output policy: main.lua defines no print alias")

    -- The trailer itself: with st.debug on, main.lua's module-parse line must arrive
    -- through the chat frame and never through the client's global print.
    local b = build({ debug = true })
    local F = b.sb
    eq(#F.raw_prints, 0,
        "output policy: the client's global print is never called by main.lua")
    local reported = false
    for i = 1, #F.chatter do
        if F.chatter[i]:find("Parsed main1.lua module correctly", 1, true) then
            reported = true
        end
    end
    check(reported, "output policy: main.lua's module trailer reaches the chat frame")
end

--=========================================================================================
-- 19) BS-8 item 1: the paladin's LCD.Register degrade is visible on the runtime line
--=========================================================================================
-- JE-1 (deep audit 2026-10-19): the class counted every failed LibClassicDurations
-- registration (ST.PALADIN.lcd_register_errors) and NOTHING read it, so a degraded
-- guide frame showed no diagnostic at all. The runtime diag line is that reader, in
-- the same shape as the HUD's counter.
do
    local b = boot()
    local F = b.sb
    b.ST.PALADIN.lcd_register_errors = 2
    run_cmd(b, "st", "diag")
    contains(F.notices[#F.notices], "paladin_lcd_register_errors=2",
        "JE-1: the runtime diag line reads the paladin's LCD registration counter")
    b.ST.PALADIN.lcd_register_errors = nil
    run_cmd(b, "st", "diag")
    contains(F.notices[#F.notices], "paladin_lcd_register_errors=0",
        "JE-1: without a counter the line renders zero")
end

--=========================================================================================
-- 20) BS-8 item 2: the live pull clock
--=========================================================================================
-- The prepull rule needs a pull countdown (nextaction.lua's
-- PREPULL_SEAL_LEAD_SECONDS / out.prepull_ready read inputs.time_to_pull_seconds).
-- The shipped clients have no pull-timer API, so main.lua publishes the addon's own
-- clock: a TIMESTAMP the guide can read, armed by the pull moments the client
-- reports.
do
    local b = boot()
    local T, F = b.ST, b.sb
    -- Unknown by default: the clock is never a guess.
    eq(T.pull_at, nil, "the pull clock starts unknown")
    eq(T:pull_in_seconds(F.clock), nil, "an unknown pull reads no countdown")
    -- Arming it: the absolute moment and the relative one.
    T:set_pull_at(120)
    eq(T.pull_at, 120, "the clock keeps the absolute pull moment")
    eq(T:pull_in_seconds(100), 20, "the countdown is the distance to the pull")
    eq(T:pull_in_seconds(130), -10, "the countdown is negative after the pull")
    T:set_pull_in(5)
    eq(T.pull_at, F.clock + 5, "the relative arming counts from now")
    T:set_pull_at(nil)
    eq(T.pull_at, nil, "the clock disarms")
    eq(T:pull_in_seconds(F.clock), nil, "a disarmed clock reads no countdown")
    -- A non-number is ignored (the clock is never a guess).
    T:set_pull_at("soon")
    eq(T.pull_at, nil, "a non-numeric pull moment is ignored")
    -- The fight's own pull: combat enter stamps it, combat exit clears it.
    T:PLAYER_REGEN_DISABLED()
    eq(T.pull_at, F.clock, "combat enter stamps the pull")
    eq(T:pull_in_seconds(F.clock), 0, "the pull reads zero once it happened")
    T:PLAYER_REGEN_ENABLED()
    eq(T.pull_at, nil, "combat exit clears the clock (the next pull is unknown)")
end

do
    -- The pre-pull projection: the player's target starts a cast out of combat, so
    -- the pull is that cast's end. The cast's own times come from the client.
    local b = boot({ target_casting = true, cast_end_ms = 102000 })
    local T = b.ST
    T:update_pull_clock("target")
    eq(T.pull_at, 102, "the target's cast end is the projected pull")
    eq(T:pull_in_seconds(100), 2, "the countdown shrinks towards the pull")
    -- A cast by anybody else never arms the clock (a pull is the boss's cast).
    T:set_pull_at(nil)
    T:update_pull_clock("player")
    eq(T.pull_at, nil, "the player's own cast never arms the pull clock")
    -- In combat the projection is refused (the pull already happened).
    T.in_combat = true
    T:update_pull_clock("target")
    eq(T.pull_at, nil, "in combat the pull clock is not armed")
end

do
    -- The source's guards: a pull is a group event inside an instance, so neither a
    -- solo player nor a player in the open world arms the clock.
    local solo = boot({ in_group = false })
    solo.ST:update_pull_clock("target")
    eq(solo.ST.pull_at, nil, "a solo player never arms the pull clock")
    local open_world = boot({ in_instance = false })
    open_world.ST:update_pull_clock("target")
    eq(open_world.ST.pull_at, nil, "outside an instance the pull clock stays unknown")
end

--=========================================================================================
-- 7c) Class activation (operator order 2026-10-21): only the selected module runs
--=========================================================================================
-- The class files register their body as a loader at load; main.lua activates the
-- SELECTED loader in init_libs. The order is the contract: activation must precede the
-- class post_init hook (which is what brings up the practice panel and the HUD), and
-- the fail-closed paths must never abort init or leave a half-populated class table.
do
    -- Auto (the default): the PLAYING class's loader runs, once, before post_init.
    local b = boot()
    local T, F = b.ST, b.sb
    eq(F.class_loaded, 0, "the class loader is not run at load - the SavedVariables are not readable yet")
    eq(#F.hook_order, 0, "no class hook exists before activation")
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(F.class_loaded, 1, "Auto activates the playing class's loader exactly once")
    eq(F.hooks.post_init, 1, "the class post_init hook ran once")
    eq(#F.hook_order, 2, "activation then post_init - nothing else in the order")
    eq(F.hook_order[1], "activate", "activation comes FIRST")
    eq(F.hook_order[2], "post_init", "the class post_init hook comes after activation")
    eq(T.interfaces_are_initialised, true, "a healthy activation lets init complete")
    eq(#F.notices, 0, "Auto prints no activation notice")
    eq(T.active_class, T.player_class,
        "Auto records the playing class as the ACTIVE class (the shared layer's fact)")

    -- Idempotence: a late library report cannot re-run the loader.
    fire_lrc_checkers(b)
    eq(F.class_loaded, 1, "a late report does not re-activate the class")
    eq(F.hooks.post_init, 1, "a late report does not re-run post_init")
end

do
    -- An explicit pick activates THAT class's loader instead of the playing class's.
    local b = build({ report_login = false })
    b.sb.class_db.class_activation = "ROGUE"
    b.st.class_loaders["ROGUE"] = function()
        b.ST.ROGUE.test_marker = true
    end
    b.ST:OnInitialize()
    report_login(b)
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(b.sb.class_loaded, 0, "the playing class's loader did NOT run when another class is selected")
    eq(b.ST.ROGUE.test_marker, true, "the selected class's loader ran")
    eq(b.sb.hooks.post_init, nil, "the unselected playing class has no post_init hook to run")
    eq(b.ST.interfaces_are_initialised, true, "init still completes under an explicit selection")
    eq(#b.sb.notices, 0, "a resolvable explicit selection prints no notice")
    eq(b.ST.active_class, "ROGUE",
        "an explicit pick records THAT class as the ACTIVE class")
end

do
    -- Fail closed: an explicit class with no module -> one clear line, no crash, no
    -- half-state. Init (and the shared layer) still completes.
    local b = build({ report_login = false })
    b.sb.class_db.class_activation = "WARRIOR"
    b.ST:OnInitialize()
    report_login(b)
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(b.ST.interfaces_are_initialised, true, "a missing module does not abort init")
    eq(b.sb.class_loaded, 0, "the playing class's loader did not run")
    eq(b.sb.hooks.post_init, nil, "no class post_init hook ran for the missing class")
    eq(#b.sb.notices, 1, "the missing module prints exactly one notice")
    contains(b.sb.notices[1], "no class module is available for WARRIOR",
        "the notice names the missing class")
    check(next(b.ST.WARRIOR) == nil, "the missing class table stays empty (no half-state)")
    eq(b.ST.active_class, nil, "no loader -> no ACTIVE class (the shared layer degrades)")
    eq(b.sb.diag.calls, 1, "init's own self-report still ran")
end

do
    -- Fail closed: a loader that throws -> one clear line, no crash, and the class
    -- table is reset so a half-populated module cannot survive.
    local b = build({ report_login = false })
    b.st.class_loaders["PALADIN"] = function()
        b.ST.PALADIN.partial = true
        error("loader exploded")
    end
    b.ST:OnInitialize()
    report_login(b)
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(b.ST.interfaces_are_initialised, true, "a throwing loader does not abort init")
    eq(#b.sb.notices, 1, "the throwing loader prints exactly one notice")
    contains(b.sb.notices[1], "PALADIN class module failed to load",
        "the notice names the failing class")
    contains(b.sb.notices[1], "loader exploded", "the notice carries the error")
    check(next(b.ST.PALADIN) == nil, "the half-populated class table was rolled back")
    eq(b.ST.active_class, nil, "a throwing loader -> no ACTIVE class (fail closed)")
    eq(b.sb.hooks.post_init, nil, "the throwing loader never reached the post_init hook")
    eq(b.sb.diag.calls, 1, "init's own self-report still ran")
end

do
    -- Auto on a class with no module (an unsupported class, or a pre-loader class
    -- file in the A1/A2 transition) stays silent: that is today's unsupported-class
    -- path, and a notice there would be a user-visible change unrelated to the order.
    local b = build({ report_login = false })
    b.st.class_loaders["PALADIN"] = nil
    b.ST:OnInitialize()
    report_login(b)
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(b.ST.interfaces_are_initialised, true, "init completes without any class module")
    eq(#b.sb.notices, 0, "Auto without a module prints no notice")
    eq(b.sb.hooks.post_init, nil, "no class post_init hook ran")
end

--=========================================================================================
-- NILSWEEP (2026-10-22): nil class/hand rows and the inactive class module on the
-- per-event and per-tick entry points. A missing class row is the accessors'
-- documented nil answer (unsupported class / pre-AceDB caller); an inactive module is
-- the operator's selected-class rule (only the selected module is populated). Each leg
-- asserts both "no throw" and the fail-safe state; the unguarded code throws, so the
-- leg is red-first.
--=========================================================================================
do
    -- N1: the accessors answer nil, they never index through the missing row.
    local b = boot()
    local T, F = b.ST, b.sb
    F.profile["PALADIN"] = nil
    local ok, got = pcall(T.get_class_table, T)
    check(ok, "NILSWEEP N1 get_class_table tolerates a missing class row (error: " .. tostring(got) .. ")")
    eq(got, nil, "NILSWEEP N1 get_class_table answers nil for a missing class row")
    local ok2, got2 = pcall(T.get_hand_table, T, "mainhand")
    check(ok2, "NILSWEEP N1 get_hand_table tolerates a missing class row (error: " .. tostring(got2) .. ")")
    eq(got2, nil, "NILSWEEP N1 get_hand_table answers nil for a missing class row")
end

do
    -- LATENT L2: a '**'-shaped profile (AceDB defaults metatable) must not make
    -- get_class_table return a junk defaults table for a missing class token.
    local b = boot()
    local T, F = b.ST, b.sb
    F.profile["PALADIN"] = nil
    local defaults = { enabled = true, sound_channel = "Master" }
    local mt = { __index = function(t, k) return rawget(t, "**") end }
    F.profile["**"] = defaults
    setmetatable(F.profile, mt)
    local got = T.get_class_table(T)
    check(got == nil, "LATENT L2 get_class_table rawgets past a '**' defaults row (got " .. tostring(got) .. ")")
    -- cleanup
    setmetatable(F.profile, nil)
    F.profile["**"] = nil
    F.profile["PALADIN"] = b.sb.class_db
end

do
    -- N2: the 0.05 s visibility pass hides every hand with no class row (the
    -- disabled-bar state), instead of indexing db_class.class_enabled.
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    F.profile["HUNTER"] = nil
    local mark = #F.touches
    local ok, err = pcall(T.set_bar_visibilities, T)
    check(ok, "NILSWEEP N2 set_bar_visibilities tolerates a missing class row (error: " .. tostring(err) .. ")")
    check(touched_since(b, mark, "mainhand.bar:Hide"), "NILSWEEP N2 the mainhand bar hides with no class row")
    check(touched_since(b, mark, "ranged.bar:Hide"), "NILSWEEP N2 the ranged bar hides with no class row")
end

do
    -- N3/N4/N5: the per-hand visibility path answers "disabled" and hides; the
    -- enable check declines. No hand row means no hand configuration.
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    F.profile["HUNTER"] = nil
    local ok3, enabled = pcall(T.bar_is_enabled, T, "mainhand")
    check(ok3, "NILSWEEP N3 bar_is_enabled tolerates a missing hand row (error: " .. tostring(enabled) .. ")")
    eq(enabled, false, "NILSWEEP N3 bar_is_enabled answers false for a missing hand row")
    local mark = #F.touches
    local ok4, err4 = pcall(T.handle_bar_visibility, T, "mainhand")
    check(ok4, "NILSWEEP N4 handle_bar_visibility tolerates a missing hand row (error: " .. tostring(err4) .. ")")
    check(touched_since(b, mark, "mainhand.bar:Hide"), "NILSWEEP N4 handle_bar_visibility hides without settings")
    local ok5, res5 = pcall(T.check_bar_enable_settings, T, nil, "mainhand")
    check(ok5, "NILSWEEP N5 check_bar_enable_settings tolerates a nil class row (error: " .. tostring(res5) .. ")")
    eq(res5, false, "NILSWEEP N5 check_bar_enable_settings declines a nil class row")
end

do
    -- N6: a form change with no class row leaves the flag false (hidden), no throw.
    local b = boot({ class = "DRUID" })
    local T, F = b.ST, b.sb
    F.profile["DRUID"] = nil
    T.should_show_bar_this_form = true
    local ok, err = pcall(T.determine_form_visibility_flag, T)
    check(ok, "NILSWEEP N6 determine_form_visibility_flag tolerates a missing class row (error: " .. tostring(err) .. ")")
    eq(T.should_show_bar_this_form, false, "NILSWEEP N6 the form flag fails closed (hidden)")
end

do
    -- N7: the init arc (lib ready -> init_libs -> post_init) completes with no class
    -- row, keeps the shipped locked default, and still publishes the class hook.
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    F.profile["HUNTER"] = nil
    local ok, err = pcall(function()
        fire_stl_ready(b)
        fire_lrc_checkers(b)
    end)
    check(ok, "NILSWEEP N7 init completes with no class row (error: " .. tostring(err) .. ")")
    eq(T.interfaces_are_initialised, true, "NILSWEEP N7 the interfaces initialised")
    check(touched_since(b, 0, "mainhand.anchor:SetMovable(false)"),
        "NILSWEEP N7 the shipped locked default keeps the frames locked")
    eq(F.hook_order[#F.hook_order], "post_init", "NILSWEEP N7 the class post_init still runs")
end

do
    -- N8: class activation with no class row reads "Auto" (nil selection) and
    -- activates the class being played.
    local b = boot()
    local T, F = b.ST, b.sb
    F.profile["PALADIN"] = nil
    T.class_activated = nil
    local ok, res = pcall(T.activate_class, T)
    check(ok, "NILSWEEP N8 activate_class tolerates a missing class row (error: " .. tostring(res) .. ")")
    eq(res, true, "NILSWEEP N8 activate_class falls back to Auto")
    eq(T.active_class, "PALADIN", "NILSWEEP N8 Auto activates the playing class")
end

do
    -- N9: CLEU with the playing class's module empty (another class selected). The
    -- neutral pre-pass still runs; the class dispatch is skipped, never a nil call.
    local b = boot()
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.PALADIN = {}
    local ok, err = pcall(T.COMBAT_LOG_EVENT_UNFILTERED, T, "COMBAT_LOG_EVENT_UNFILTERED")
    check(ok, "NILSWEEP N9 CLEU tolerates an inactive playing-class module (error: " .. tostring(err) .. ")")
    local dispatched = 0
    T.PALADIN = { on_combat_log_unfiltered = function() dispatched = dispatched + 1 end }
    local ok2, err2 = pcall(T.COMBAT_LOG_EVENT_UNFILTERED, T, "COMBAT_LOG_EVENT_UNFILTERED")
    check(ok2, "NILSWEEP N9 control: CLEU dispatches to a present hook (error: " .. tostring(err2) .. ")")
    eq(dispatched, 1, "NILSWEEP N9 control: the present hook runs exactly once")
end

do
    -- N10: rage updates with the playing class's module empty.
    local b = boot({ class = "WARRIOR" })
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.WARRIOR = {}
    local ok, err = pcall(T.UNIT_POWER_FREQUENT, T, "UNIT_POWER_FREQUENT", "player", "RAGE")
    check(ok, "NILSWEEP N10 UNIT_POWER_FREQUENT tolerates an inactive class module (error: " .. tostring(err) .. ")")
    local handled = 0
    T.WARRIOR = { on_rage_update = function() handled = handled + 1 end }
    local ok2, err2 = pcall(T.UNIT_POWER_FREQUENT, T, "UNIT_POWER_FREQUENT", "player", "RAGE")
    check(ok2, "NILSWEEP N10 control: the rage hook runs when present (error: " .. tostring(err2) .. ")")
    eq(handled, 1, "NILSWEEP N10 control: the rage hook ran exactly once")
    -- No class token at all (the dispatch table itself may not be indexed).
    T.player_class = nil
    local ok3, err3 = pcall(T.UNIT_POWER_FREQUENT, T, "UNIT_POWER_FREQUENT", "player", "RAGE")
    check(ok3, "NILSWEEP N10 UNIT_POWER_FREQUENT tolerates no class token (error: " .. tostring(err3) .. ")")
end

do
    -- N11: the three class-dispatch helpers (aura / queue colour / spellcast) with
    -- no class token: nothing to dispatch to, no throw. Nil here is the "no class"
    -- contract (a token-less caller); the table lookup itself may not be indexed.
    local b = boot()
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.player_class = nil
    local ok1, err1 = pcall(T.class_on_aura_change, T)
    check(ok1, "NILSWEEP N11 class_on_aura_change tolerates no class token (error: " .. tostring(err1) .. ")")
    local ok2, err2 = pcall(T.class_on_current_spell_cast_changed, T, false)
    check(ok2, "NILSWEEP N11 class_on_current_spell_cast_changed tolerates no class token (error: " .. tostring(err2) .. ")")
    local ok3, err3 = pcall(T.class_on_spellcast_event, T, "UNIT_SPELLCAST_START", "player", 0, 75)
    check(ok3, "NILSWEEP N11 class_on_spellcast_event tolerates no class token (error: " .. tostring(err3) .. ")")
    -- The two spellcast lifecycle handlers dispatch through the same guarded shape.
    local ok4, err4 = pcall(T.UNIT_SPELLCAST_FAILED_QUIET, T, "UNIT_SPELLCAST_FAILED_QUIET", "player", 0, 75)
    check(ok4, "NILSWEEP N11 UNIT_SPELLCAST_FAILED_QUIET tolerates no class token (error: " .. tostring(err4) .. ")")
    local ok5, err5 = pcall(T.UNIT_SPELLCAST_SUCCEEDED, T, "UNIT_SPELLCAST_SUCCEEDED", "player", 0, 75)
    check(ok5, "NILSWEEP N11 UNIT_SPELLCAST_SUCCEEDED tolerates no class token (error: " .. tostring(err5) .. ")")
end

do
    -- N12: post_init with no class token still completes and still publishes the
    -- shared widgets; the class post_init hook is simply absent (no class -> no hook).
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    T.player_class = nil
    local hooks_before = F.hooks.post_init or 0
    local ok, err = pcall(T.post_init, T)
    check(ok, "NILSWEEP N12 post_init tolerates no class token (error: " .. tostring(err) .. ")")
    eq(F.hooks.post_init or 0, hooks_before, "NILSWEEP N12 no class hook runs without a class token")
    eq(T.should_show_bar_this_form, false,
        "NILSWEEP N12 the shared widget pass still ran (the form flag was reset)")
end

do
    -- LATENT L2/L3: get_class_table and bar_full_delay reads use rawget.
    local src = read("main.lua")
    check(src:find('return rawget(profile, self.player_class)', 1, true) ~= nil,
        "LATENT L2 get_class_table uses rawget")
    check(src:find('bar_full_delay = rawget(db_shared, "bar_full_delay")', 1, true) ~= nil,
        "LATENT L3 bar_full_delay uses rawget")
    check(src:find('local bar_full_delay = db_shared and db_shared.bar_full_delay', 1, true) == nil,
        "LATENT L3 no plain metatable-triggering bar_full_delay read remains")
end

--=========================================================================================
-- 21) 2026-11-06 display-fix wave: weapon probes, ranged activity, weave init + diag
--=========================================================================================
-- A-3/A-4: has_weapon means "no weapon", never "unknown". A restricted stat read keeps
-- the last value; a readable 0 still clears it. The engine's own ranged/offhand START is
-- proof of a weapon and re-opens the lazy build.
do
    local b = boot({ class = "WARRIOR" })
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    local real_attack, real_ranged = b.st.api.UnitAttackSpeed, b.st.api.UnitRangedDamage

    -- Unknown (restricted/absent) read: keep the previous answer on both hands.
    T.offhand.has_weapon = true
    T.ranged.has_weapon = true
    b.st.api.UnitAttackSpeed = function() return nil end
    b.st.api.UnitRangedDamage = function() return nil end
    T:check_weapons()
    eq(T.offhand.has_weapon, true, "A-3: an unreadable offhand read keeps the known weapon")
    eq(T.ranged.has_weapon, true, "A-3: an unreadable ranged read keeps the known weapon")
    eq(T.has_oh, true, "A-3: has_oh follows the kept offhand value")

    -- A readable zero is a real "no weapon" and still clears the flag (a genuine unequip).
    b.st.api.UnitAttackSpeed = function() return 3.6, 0 end
    b.st.api.UnitRangedDamage = function() return 0 end
    T:check_weapons()
    eq(T.offhand.has_weapon, false, "A-3: a readable zero offhand clears the flag")
    eq(T.ranged.has_weapon, false, "A-3: a readable zero ranged clears the flag")
    eq(T.has_oh, false, "A-3: has_oh follows the readable zero")

    -- A readable weapon restores it, then a restricted read keeps the restored value.
    b.st.api.UnitAttackSpeed = function() return 3.6, 1.5 end
    b.st.api.UnitRangedDamage = function() return 2.4 end
    T:check_weapons()
    eq(T.offhand.has_weapon, true, "A-3: a readable offhand speed sets the flag")
    eq(T.ranged.has_weapon, true, "A-3: a readable ranged speed sets the flag")
    b.st.api.UnitAttackSpeed = function() return nil end
    b.st.api.UnitRangedDamage = function() return nil end
    T:check_weapons()
    eq(T.offhand.has_weapon, true, "A-3: a restricted read after a weapon keeps it")
    eq(T.ranged.has_weapon, true, "A-3: a restricted ranged read after a weapon keeps it")

    -- PLAYER_ENTERING_WORLD re-probes the weapons (the reliable read point).
    local probes = 0
    local real_check = T.check_weapons
    T.check_weapons = function(self)
        probes = probes + 1
        return real_check(self)
    end
    T:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)
    eq(probes, 1, "A-3: world entry re-probes the equipped weapons once")
    b.st.api.UnitAttackSpeed = real_attack
    b.st.api.UnitRangedDamage = real_ranged
    T.check_weapons = real_check
end

-- A-4: the Forever engine's ranged/offhand START proves the hand has a weapon, opens the
-- bar in the same event, and the activity receipt is written there (A-2).
do
    local b = boot({ engine = "forever", project = 18, interface = 16001, class = "WARRIOR" })
    local T, F = b.ST, b.sb
    fire_source_ready(b)
    fire_lrc_checkers(b)
    eq(T.swing_engine, "forever-source", "A-4: the fixture runs the Forever engine")

    local vis_calls = {}
    local real_vis = T.handle_bar_visibility
    T.handle_bar_visibility = function(self, hand)
        vis_calls[#vis_calls + 1] = hand
        return real_vis(self, hand)
    end
    local ensured = {}
    T.ensure_bar = function(self, hand)
        ensured[#ensured + 1] = hand
        return true
    end
    T.ranged.has_weapon = false
    T:SWING_TIMER_START("SWING_TIMER_START", 2.8, F.clock + 2.8, "ranged")
    eq(T.ranged.has_activity, true, "A-2: a Forever ranged START is an activity receipt")
    eq(vis_calls[#vis_calls], "ranged",
        "A-2: the ranged START opens the bar in the same event (no poll wait)")
    eq(T.ranged.has_weapon, true, "A-4: the engine START proves the ranged weapon")
    eq(ensured[#ensured], "ranged", "A-4: the proven hand is built lazily in the same event")

    vis_calls = {}
    T:SWING_TIMER_UPDATE("SWING_TIMER_UPDATE", 2.8, F.clock + 2.8, "ranged")
    eq(vis_calls[#vis_calls], "ranged",
        "A-2: the ranged UPDATE refreshes the receipt and opens the bar at once")
    eq(T.ranged.has_activity, true, "A-2: the ranged UPDATE is a receipt too")

    vis_calls = {}
    T:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 75)
    eq(vis_calls[#vis_calls], "ranged",
        "A-2: a completed Auto Shot receipt opens the bar in the same event")

    -- The vendored engine's UPDATE is NOT a receipt (it also re-times reset cycles).
    local vendored = boot({ class = "WARRIOR" })
    fire_stl_ready(vendored)
    fire_lrc_checkers(vendored)
    vendored.ST.ranged.has_activity = false
    vendored.ST:SWING_TIMER_UPDATE("SWING_TIMER_UPDATE", 2.6, vendored.sb.clock + 2.6, "ranged")
    eq(vendored.ST.ranged.has_activity, false,
        "A-2: the classic library's UPDATE is not promoted to an activity receipt")
    T.handle_bar_visibility = real_vis
end

do
    -- Hunter Auto Shot arming/stopping re-evaluates the bar in the same event (A-4).
    local b = boot({ engine = "forever", project = 18, interface = 16001, class = "HUNTER" })
    local T = b.ST
    fire_source_ready(b)
    fire_lrc_checkers(b)
    local vis_calls = {}
    local real_vis = T.handle_bar_visibility
    T.handle_bar_visibility = function(self, hand)
        vis_calls[#vis_calls + 1] = hand
        return real_vis(self, hand)
    end
    T:START_AUTOREPEAT_SPELL("START_AUTOREPEAT_SPELL")
    eq(vis_calls[#vis_calls], "ranged", "A-4: arming Auto Shot opens the bar once")
    vis_calls = {}
    T:STOP_AUTOREPEAT_SPELL("STOP_AUTOREPEAT_SPELL")
    eq(vis_calls[#vis_calls], "ranged", "A-4: stopping Auto Shot re-evaluates the bar once")
    T.handle_bar_visibility = real_vis
end

-- A-3: the ranged activity window covers at least one full known cycle.
do
    local b = boot()
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.ranged.speed = 2.8
    near(T:hand_activity_window("ranged"), 5.6, "A-3: two known cycles keep the ranged window")
    T.ranged.speed = nil
    T.ranged.synced_duration = 2.5
    near(T:hand_activity_window("ranged"), 5.0,
        "A-3: before an engine stamp the hunter sync's cycle covers the window")
    T.ranged.synced_duration = nil
    near(T:hand_activity_window("ranged"), 1.5, "A-3: no cycle known keeps the documented floor")
    T.ranged.speed = 9
    near(T:hand_activity_window("ranged"), 8, "A-3: the documented ceiling still clamps")
end

-- B-1: weave_range init is a guarded, retry-once seam; B-7: its diag token is rendered.
do
    local b = boot()
    local T, F = b.ST, b.sb
    local attempts = 0
    local frame = {}
    b.st.weave_range = {
        init = function()
            attempts = attempts + 1
            error("weave init exploded")
        end,
    }
    fire_stl_ready(b)
    fire_lrc_checkers(b) -- init_libs -> post_init: must not abort on the throwing weave init
    eq(attempts, 1, "B-1: post_init attempts the weave init")
    eq(T.interfaces_are_initialised, true, "B-1: a throwing weave init cannot abort init")
    check(#F.notices >= 1 and tostring(F.notices[#F.notices]):find("distance bar", 1, true) ~= nil,
        "B-1: the isolated weave init failure is announced")
    eq(F.hooks.post_init, 1, "B-1: the steps after the weave init still ran")

    -- A later successful init from PLAYER_ENTERING_WORLD creates the frame; the retry is
    -- used exactly once, and a second world entry is a no-op.
    b.st.weave_range.init = function()
        attempts = attempts + 1
        b.st.weave_range.frame = frame
        return true
    end
    T:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)
    eq(attempts, 2, "B-1: world entry retries the failed weave init once")
    eq(b.st.weave_range.frame, frame, "B-1: the retry creates the missing bar frame")
    T:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)
    eq(attempts, 2, "B-1: the world-entry retry is used exactly once")
    eq(T:init_weave_range(), true, "B-1: the seam reports the live frame without re-initing")
    eq(attempts, 2, "B-1: an already-initialised bar is never re-inited")

    -- B-7: the diag runtime line carries the weave token.
    b.st.weave_range.diagnostic_text = function()
        return "weave=on:yes:shown:12yd:in_range:fail=0:q=no"
    end
    T:print_runtime_diag()
    contains(F.notices[#F.notices], "weave=on:yes:shown:12yd:in_range",
        "B-7: the runtime diag line carries the range bar's receipt")
    b.st.weave_range.diagnostic_text = function()
        error("diag exploded")
    end
    T:print_runtime_diag()
    contains(F.notices[#F.notices], "diag runtime",
        "B-7: a throwing weave diag never takes the runtime line down")
end

-- v2.2.2 (operator 2026-11-16): the hunter bottom distance bar is retired at the wiring
-- layer — no frame is created for a hunter, the saved key is migrated OFF exactly once,
-- and the runtime diag carries an explicit retirement receipt. Other classes keep the bar.
do
    -- (a) A hunter: init_weave_range never creates the bar frame (left helper only).
    local h = boot({ class = "HUNTER" })
    local HT = h.ST
    h.st.weave_range = {
        init = function()
            h.st.weave_range.frame = {}
            return true
        end,
    }
    eq(HT:init_weave_range(), false,
        "v2.2.2: a hunter's init_weave_range is a no-op (bottom bar retired)")
    eq(h.st.weave_range.frame, nil,
        "v2.2.2: no hunter weave frame is ever created")

    -- (b) Migration: a saved ON key is forced OFF once, and the flag makes it idempotent.
    h.sb.profile.weave_hunter_retired_v222 = nil
    h.sb.class_db.weave_range_enabled = true
    eq(HT:migrate_weave_range_hunter(), true, "v2.2.2: the hunter migration runs once")
    eq(h.sb.class_db.weave_range_enabled, false, "v2.2.2: the saved hunter key is forced OFF")
    eq(h.sb.profile.weave_hunter_retired_v222, true, "v2.2.2: the migration flag is set")
    h.sb.class_db.weave_range_enabled = true
    eq(HT:migrate_weave_range_hunter(), false, "v2.2.2: the migration is a one-shot (idempotent)")
    eq(h.sb.class_db.weave_range_enabled, true,
        "v2.2.2: after migration a hand-set key is left alone")

    -- (c) Non-hunters are untouched by the gate or the migration.
    local p = boot() -- PALADIN
    p.st.weave_range = {
        init = function() p.st.weave_range.frame = {}; return true end,
    }
    eq(p.ST:init_weave_range(), true, "v2.2.2: a non-hunter still creates the bar frame")
    local flag_before = p.sb.profile.weave_hunter_retired_v222
    eq(p.ST:migrate_weave_range_hunter(), false, "v2.2.2: the migration is a no-op for non-hunters")
    eq(p.sb.profile.weave_hunter_retired_v222, flag_before,
        "v2.2.2: a non-hunter profile gets no migration flag")

    -- (d) The runtime diag names the retirement for a hunter.
    HT:print_runtime_diag()
    local hunter_notices = h.sb.notices
    contains(hunter_notices[#hunter_notices] or "",
        "weave_hunter=retired", "v2.2.2: the hunter diag names the bar retirement")
end

-- R1 (2026-12-13): ST:build_runtime_diag_lines is the single runtime producer -
-- the dashboard pane and print_runtime_diag both consume its lines verbatim, with
-- the swing-source line and Forever spell-resolution lines folded into the same
-- table, and secret counters degrading per-field instead of raising.
do
    local b = boot() -- PALADIN, vendored-lib engine
    local T, F = b.ST, b.sb
    check(type(T.build_runtime_diag_lines) == "function",
        "R1: ST:build_runtime_diag_lines exists (the dashboard pane producer)")
    local lines = T:build_runtime_diag_lines()
    check(type(lines) == "table" and #lines >= 1, "R1: the builder returns a lines table")
    contains(lines[1] or "", "diag runtime swing_engine=vendored-lib(lib)",
        "R1: builder line 1 is the runtime line")
    contains(lines[1] or "", "bar_hook_errors=0 callback_errors=0",
        "R1: builder line 1 carries the hook/callback counters")
    contains(lines[1] or "", "swing_mainhand=0/0/0", "R1: builder line 1 carries the wire triples")
    contains(lines[1] or "", "swing_last=none", "R1: builder line 1 carries swing_last")
    local before = #F.notices
    T:print_runtime_diag()
    eq(#F.notices - before, #lines, "R1: print_runtime_diag prints exactly the builder line count")
    local same = true
    for i = 1, #lines do
        if F.notices[before + i] ~= lines[i] then same = false end
    end
    check(same, "R1: printed notices ARE the builder output verbatim (single producer)")

    -- The swing-source diagnostic folds into the same table as its own line.
    b.st.swing_source = {
        available = true,
        diagnostic_text = function() return "diag swing_source fake=ok" end,
    }
    local lines2 = T:build_runtime_diag_lines()
    eq(lines2[2], "diag swing_source fake=ok",
        "R1: the swing-source line folds into the builder table after the runtime line")
    b.st.swing_source = nil

    -- Forever spell resolution folds in too: one MISSING line per unresolved
    -- tracked ability, else the all-resolved summary.
    local orig_gsi = b.st.api.GetSpellInfo
    local orig_is_secret = b.st.api.is_secret
    b.st.family = "FOREVER"
    b.st.forever_guide = { SPELLS_BY_CLASS = { PALADIN = {
        { name = "Definitely Missing Spell", id = 999001 },
        { name = "Known Spell", id = 999002 },
    } } }
    b.st.api.GetSpellInfo = function(id)
        if id == 999002 or id == "Known Spell" then return "Known Spell" end
        return nil
    end
    local lines3 = T:build_runtime_diag_lines()
    local has_missing, has_summary = false, false
    for i = 1, #lines3 do
        if lines3[i]:find("diag MISSING spell: 'Definitely Missing Spell' (id=999001)", 1, true) then
            has_missing = true
        end
        if lines3[i]:find("diag spells:", 1, true) then has_summary = true end
    end
    check(has_missing, "R1: an unresolved Forever spell folds in as its MISSING line")
    check(not has_summary, "R1: no all-resolved summary while a spell is missing")
    b.st.api.GetSpellInfo = function(id) return "Resolved " .. tostring(id) end
    local lines4 = T:build_runtime_diag_lines()
    local summary = false
    for i = 1, #lines4 do
        if lines4[i] == "diag spells: all 2 tracked abilities for PALADIN resolved cleanly" then
            summary = true
        end
    end
    check(summary, "R1: the all-resolved Forever summary folds into the builder table")
    b.st.forever_guide = nil
    b.st.api.GetSpellInfo = orig_gsi

    -- Secret counters degrade per-field to "?" and never throw.
    local SECRET_RT = 424242.25
    b.st.api.is_secret = function(v) return v == SECRET_RT end
    T.rf_failure_count = SECRET_RT
    T.swing_wire_counts = { mainhand = { start = SECRET_RT, update = 1, stop = 0 } }
    local ok_s, lines_s = pcall(function() return T:build_runtime_diag_lines() end)
    check(ok_s, "R1 secret: the builder does not throw on secret counters")
    contains((lines_s and lines_s[1]) or "", "rf_failures=?",
        "R1 secret: a secret failure count renders ?")
    contains((lines_s and lines_s[1]) or "", "swing_mainhand=?/1/0",
        "R1 secret: a secret wire count renders ? inside its triple")
    b.st.api.is_secret = orig_is_secret
    T.rf_failure_count = nil
    T.swing_wire_counts = nil
end

--=========================================================================================
-- 22) 2026-11-18 layout wave: the pre-Show prepare hook, the class visibility override,
-- and the stance-icon init seam (Lead integration note)
--=========================================================================================
do
    -- L1: ST:show_bar asks the playing class to prepare the hand BEFORE Show(), so the
    -- hunter's melee stack is already settled when the frame becomes visible (the
    -- operator's pop-then-jump). The fixture class hook performs the class's own frame
    -- touch (SetPoint) so the ordering is provable from the frame-call trace.
    local b = boot({ class = "HUNTER" })
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.in_combat = true
    T.has_attackable_target = true
    local prepared = {}
    T.HUNTER.prepare_bar_show = function(self, hand)
        prepared[#prepared + 1] = hand
        self:get_anchor_frame(hand):SetPoint("TOPLEFT", self:get_bar_frame("ranged"),
            "BOTTOMLEFT", 0, -2)
    end
    local mh_anchor = T:get_anchor_frame("mainhand")
    local mh_bar = T:get_bar_frame("mainhand")
    mh_anchor:ClearAllPoints()
    mh_anchor:SetPoint("CENTER", nil, nil, 0, -142)
    mh_bar:Hide()
    local mark = #F.touches
    T:show_bar("mainhand")
    eq(prepared[1], "mainhand", "L1: show_bar asks the class to prepare the hand first")
    local setpoint_at, show_at
    for i = mark + 1, #F.touches do
        local entry = F.touches[i]
        if entry == "mainhand.anchor:SetPoint" and setpoint_at == nil then
            setpoint_at = i
        end
        if entry == "mainhand.bar:Show" and show_at == nil then
            show_at = i
        end
    end
    check(setpoint_at ~= nil and show_at ~= nil and setpoint_at < show_at,
        "L1: the hand geometry is repaired BEFORE the bar frame's Show()")
    eq(mh_bar.shown, true, "L1: the hand ends up shown")

    -- A throwing hook is isolated by the house guard: the show still happens.
    T.HUNTER.prepare_bar_show = function() error("prepare exploded") end
    mh_bar:Hide()
    local ok_throw, err_throw = pcall(T.show_bar, T, "mainhand")
    check(ok_throw, "L1: a throwing prepare hook never aborts show_bar ("
        .. tostring(err_throw) .. ")")
    eq(mh_bar.shown, true,
        "L1: the bar still shows after an isolated prepare failure")
    local site = T.bar_hook_errors and T.bar_hook_errors.by_site
        and T.bar_hook_errors.by_site["class:HUNTER:prepare_bar_show"]
    eq(site, 1, "L1: the prepare failure is counted under the class site")

    -- No class hook at all is a harmless no-op (the class may not ship one).
    T.HUNTER.prepare_bar_show = nil
    local ok_none = pcall(T.show_bar, T, "mainhand")
    check(ok_none, "L1: a class without prepare_bar_show is a no-op")
end

do
    -- L3: after the shared gates pass, a class may veto ONE hand (only an explicit
    -- false hides, true continues, nil is no opinion) - and true can never force-show
    -- past a failing show rule.
    local b = boot({ class = "HUNTER" })
    local T = b.ST
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    T.in_combat = true
    T.has_attackable_target = true

    check(type(T.class_bar_visibility_override) == "function",
        "L3 dispatch: main.lua exposes class_bar_visibility_override")
    if type(T.class_bar_visibility_override) == "function" then
        T.HUNTER.bar_visibility_override = function(self, hand) return false end
        eq(T:class_bar_visibility_override("mainhand"), false,
            "L3 dispatch: an explicit false is passed through")
        T.HUNTER.bar_visibility_override = function(self, hand) return true end
        eq(T:class_bar_visibility_override("mainhand"), true,
            "L3 dispatch: true continues to the normal show path")
        T.HUNTER.bar_visibility_override = function(self, hand) return "opinion" end
        eq(T:class_bar_visibility_override("mainhand"), nil,
            "L3 dispatch: a non-boolean answer is no opinion")
        T.HUNTER.bar_visibility_override = function() error("override exploded") end
        local ok_throw = pcall(T.class_bar_visibility_override, T, "mainhand")
        check(ok_throw, "L3 dispatch: a throwing class override is isolated")
        T.HUNTER.bar_visibility_override = nil
        eq(T:class_bar_visibility_override("mainhand"), nil,
            "L3 dispatch: no class hook is a harmless nil")
    end

    -- An explicit false hides the hand with the new "range" token.
    local mh_bar = T:get_bar_frame("mainhand")
    T.HUNTER.bar_visibility_override = function(self, hand) return false end
    T:handle_bar_visibility("mainhand")
    eq(T.mainhand.hide_reason, "range", "L3: the vetoed hand records the range hide token")
    eq(mh_bar.shown, false, "L3: the vetoed hand is hidden")

    -- nil leaves the normal path alone.
    T.HUNTER.bar_visibility_override = function(self, hand) return nil end
    T:handle_bar_visibility("mainhand")
    eq(mh_bar.shown, true, "L3: nil lets the normal show path run")
    eq(T.mainhand.hide_reason, nil, "L3: a shown hand clears its hide reason")

    -- true never force-shows: a failing show rule still wins.
    T.HUNTER.bar_visibility_override = function(self, hand) return true end
    T.in_combat = false
    T.has_attackable_target = false
    T:handle_bar_visibility("mainhand")
    eq(mh_bar.shown, false, "L3: true cannot resurrect a show-rule-hidden hand")
    eq(T.mainhand.hide_reason, "show-rule", "L3: the show rule still records its own reason")
    T.HUNTER.bar_visibility_override = nil
end

do
    -- Audit LOW L3 (2026-11-18): post_init routes every hand through the SAME visibility
    -- decision the 0.05 s poll uses instead of an unconditional show_bar(). A hunter
    -- logging in at 30 yd must not re-show the melee hands for one poll tick: the class
    -- hand veto (and the show rule / activity gate) apply at login too.
    local b = boot({ class = "HUNTER" })
    local T = b.ST
    local class_token = "HUNTER"
    local real_loader = b.st.class_loaders[class_token]
    assert(type(real_loader) == "function", "fixture: the HUNTER class loader exists")
    b.st.class_loaders[class_token] = function()
        real_loader()
        -- The state the first range poll records: an attackable target at 30 yd.
        T.has_attackable_target = true
        T.in_combat = true
        T.target_distance = 30
        T.in_melee_range = false
        T.HUNTER.bar_visibility_override = function(self, hand)
            if hand == "mainhand" or hand == "offhand" then
                return false
            end
            return nil
        end
    end
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    local mh = T:get_bar_frame("mainhand")
    check(mh ~= nil, "post_init: the hunter mainhand frame exists")
    if mh ~= nil then
        eq(mh.shown, false, "post_init: the hunter mainhand is not re-shown at ranged")
        eq(T.mainhand.hide_reason, "range",
            "post_init: the ranged veto records its hide token through the shared pass")
    end
end

do
    -- Lead integration: the stance-icon seam is guarded exactly like init_aura_icons and
    -- is a harmless no-op until the stance lane lands its module in the TOC.
    local b = boot()
    local T, F = b.ST, b.sb
    check(type(T.init_stance_icon) == "function", "stance: main.lua exposes the init seam")
    if type(T.init_stance_icon) == "function" then
        b.st.stance_icon = nil
        eq(T:init_stance_icon(), false, "stance: an absent module is a harmless no-op")

        b.st.stance_icon = { init = function() error("stance exploded") end }
        eq(T:init_stance_icon(), false, "stance: a throwing init reports false")
        eq(T.stance_icon_init_notice_shown, true, "stance: the isolation notice is latched")
        local function stance_notices()
            local count = 0
            for _, notice in ipairs(F.notices) do
                if tostring(notice):find("stance icon", 1, true) ~= nil then
                    count = count + 1
                end
            end
            return count
        end
        eq(stance_notices(), 1, "stance: the isolation failure is announced once")
        T:init_stance_icon()
        eq(stance_notices(), 1, "stance: a repeat failure does not re-announce")

        b.st.stance_icon = { init = function() return true end }
        eq(T:init_stance_icon(), true, "stance: a live module reports created")
    end
end

do
    -- Lead integration: post_init initialises the stance seam right AFTER the aura row,
    -- and PLAYER_ENTERING_WORLD retries it exactly once.
    local b = boot()
    local order = {}
    b.st.aura_icons = {
        init = function()
            order[#order + 1] = "aura"
            return true
        end,
    }
    b.st.stance_icon = {
        init = function()
            order[#order + 1] = "stance"
            return true
        end,
    }
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(order[1], "aura", "stance: post_init initialises the aura row first")
    eq(order[2], "stance", "stance: post_init initialises the stance icon right after it")

    -- The world-entry retry: a module that threw at post_init gets one more attempt.
    local w = boot()
    local attempts = 0
    w.st.stance_icon = {
        init = function()
            attempts = attempts + 1
            error("deferred stance init")
        end,
    }
    fire_stl_ready(w)
    fire_lrc_checkers(w)
    eq(attempts, 1, "stance: post_init attempts the init")
    w.st.stance_icon = {
        init = function()
            attempts = attempts + 1
            return true
        end,
    }
    w.ST:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)
    eq(attempts, 2, "stance: world entry retries the failed init once")
    w.ST:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD", false, false)
    eq(attempts, 2, "stance: the world-entry retry is used exactly once")
end

--=========================================================================================
-- 23) 2026-12-12 range freshness wave: TARGET_CHANGED refresh, RANGE_UPDATE payload
-- cache, and the no-target poll skip (bench/rgx_lrc3_audit_2026-12-12.md)
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)
    eq(T.interfaces_are_initialised, true, "range freshness: the fixture booted initialised")

    -- Bundled-font registration (2026-12-12 RGX asset borrow): Lato Regular/Bold
    -- register through the same LSM font registry as Expressway.
    local lato_paths = {}
    for i = 1, #F.lsm do
        if F.lsm[i].media == "font" then
            lato_paths[F.lsm[i].key] = F.lsm[i].path
        end
    end
    eq(lato_paths["Lato"], [[Interface\Addons\SwedgeTimer\Media\Fonts\Lato-Regular.ttf]],
        "fonts: Lato Regular registers with LSM")
    eq(lato_paths["Lato Bold"], [[Interface\Addons\SwedgeTimer\Media\Fonts\Lato-Bold.ttf]],
        "fonts: Lato Bold registers with LSM")

    -- No-target skip: event state says no target and UnitExists agrees, so the
    -- exact-yards probe never runs and the published state is the nil/unknown one.
    T.has_target = false
    F.target_exists = false
    F.unit_distance_calls = 0
    T:update_range_state()
    eq(F.unit_distance_calls, 0, "range skip: no target -> no distance probe")
    eq(T.target_distance, nil, "range skip: no target -> unknown distance")
    eq(T.in_melee_range, false, "range skip: no target -> melee flag false")

    -- Existence heals a stale has_target: UnitExists true -> the probe runs.
    F.target_exists = true
    T:update_range_state()
    eq(F.unit_distance_calls, 1, "range skip: an existing target probes despite stale has_target")
    eq(T.target_distance, 12, "range skip: the healed probe publishes exact yards")

    -- has_target=true always probes, even if UnitExists would now say false.
    T.has_target = true
    F.target_exists = false
    T:update_range_state()
    eq(F.unit_distance_calls, 2, "range skip: has_target=true always probes")

    -- Payload cache: at 3 yd the poll fallback says melee-in-range for every hand;
    -- the client's just-signalled mainhand answer (out of range) must win.
    F.target_yards = 3
    T.has_attackable_target = true
    T:update_range_state()
    eq(T:get_in_range("mainhand"), true, "payload cache: uncached hand reads the poll fallback")
    T:note_swing_range_payload(0, false, true)
    eq(T:get_in_range("mainhand"), false, "payload cache: the client answer wins over the poll fallback")
    eq(T.swing_range_cache_hits, 1, "payload cache: the cache serve is counted")

    -- Past the freshness window the native/fallback path resumes.
    F.clock = F.clock + 1
    eq(T:get_in_range("mainhand"), true, "payload cache: a stale entry is not served")

    -- checksRange=false voids the cached answer for that swing type.
    T:note_swing_range_payload(0, false, true)
    eq(T:get_in_range("mainhand"), false, "payload cache: re-signalled out-of-range serves again")
    T:note_swing_range_payload(0, true, false)
    eq(T:get_in_range("mainhand"), true, "payload cache: checksRange=false voids the cached answer")

    -- Junk and secret payloads store nothing (secret is checked before any
    -- comparison or table-key use, so nothing downstream can throw on it).
    T:note_swing_range_payload("mainhand", false, true)
    eq(T.swing_range_cache["mainhand"], nil, "payload cache: a non-numeric swing type stores nothing")
    local real_is_secret = b.st.api.is_secret
    b.st.api.is_secret = function() return true end
    T:note_swing_range_payload(0, false, true)
    b.st.api.is_secret = real_is_secret
    eq(T.swing_range_cache["mainhand"], nil, "payload cache: a secret payload stores nothing")

    -- Target change: exact yards refresh in the handler (not the next 50 ms poll),
    -- cached native answers for the old target are voided, the refresh is counted.
    F.target_yards = 30
    T:note_swing_range_payload(2, true, true)
    check(T.swing_range_cache["ranged"] ~= nil, "target change: a ranged payload was cached")
    local refreshes_before = T.target_change_refreshes or 0
    T:PLAYER_TARGET_CHANGED()
    eq(T.target_distance, 30, "target change: exact yards refresh in the handler")
    eq(T.in_melee_range, false, "target change: the melee band follows the new target")
    eq(next(T.swing_range_cache), nil, "target change: cached native answers are voided")
    eq(T.target_change_refreshes, refreshes_before + 1, "target change: the refresh is counted")

    -- Pre-init, the handler is a no-op.
    T.interfaces_are_initialised = false
    T:PLAYER_TARGET_CHANGED()
    eq(T.target_change_refreshes, refreshes_before + 1,
        "target change: a pre-init signal refreshes nothing")
    T.interfaces_are_initialised = true

    -- Spell range payload cache (C_Spell.EnableSpellRangeCheck ->
    -- SPELL_RANGE_CHECK_UPDATE): the same secret-before-compare discipline, keyed by
    -- the spell identifier the hunter probes.
    T.spell_range_cache = {}
    T:note_spell_range_payload(75, true, true)
    eq(T.spell_range_cache[75].in_range, true, "spell payload: a plain answer is cached")
    F.clock = F.clock + 1
    T:note_spell_range_payload(75, false, true)
    eq(T.spell_range_cache[75].in_range, false,
        "spell payload: a newer answer replaces the older one")
    T:note_spell_range_payload(75, true, false)
    eq(T.spell_range_cache[75], nil,
        "spell payload: checksRange=false voids the cached answer")
    T:note_spell_range_payload({}, true, true)
    eq(next(T.spell_range_cache), nil,
        "spell payload: a table (non number/string) identifier stores nothing")
    -- A secret is proven PER OPERAND (a blanket "everything is secret" spy would
    -- let one operand's check mask the other's): only the marked NUMBER is secret -
    -- a real secret still answers type() == "number", so the marker must be a
    -- number too (a table would be rejected by the type guard, proving nothing).
    local SECRET_MARK = 987654
    local real_is_secret2 = b.st.api.is_secret
    b.st.api.is_secret = function(v) return v == SECRET_MARK end
    T:note_spell_range_payload(SECRET_MARK, true, true)
    eq(next(T.spell_range_cache), nil, "spell payload: a secret identifier stores nothing")
    T:note_spell_range_payload(75, SECRET_MARK, true)
    eq(next(T.spell_range_cache), nil, "spell payload: a secret in-range value stores nothing")
    b.st.api.is_secret = real_is_secret2
    T:note_spell_range_payload(75, true, true)
    eq(T.spell_range_cache[75].in_range, true,
        "spell payload: a clean payload stores after the secret cases")
    T.spell_range_cache = {}

    -- Pre-init, the handler is a no-op.
    T.interfaces_are_initialised = false
    T:SPELL_RANGE_CHECK_UPDATE("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
    eq(next(T.spell_range_cache), nil, "spell payload: a pre-init signal caches nothing")
    T.interfaces_are_initialised = true
end

do
    -- Registration gate: PLAYER_TARGET_CHANGED registers only when the client's
    -- own validity probe passes (registering an unknown event throws in-client).
    local b = build()
    b.env.C_EventUtils = {
        IsEventValid = function(ev) return ev == "PLAYER_TARGET_CHANGED" end,
    }
    b.ST:OnInitialize()
    check(b.sb.events["PLAYER_TARGET_CHANGED"] ~= nil,
        "target-changed gate: a valid event registers")
    check(b.sb.events["PLAYER_SWING_RANGE_UPDATE"] == nil,
        "target-changed gate: an invalid swing-range event does not register")
    check(b.sb.events["SPELL_RANGE_CHECK_UPDATE"] == nil,
        "target-changed gate: an invalid spell-range event does not register")

    local b2 = build()
    b2.env.C_EventUtils = { IsEventValid = function() return false end }
    b2.ST:OnInitialize()
    check(b2.sb.events["PLAYER_TARGET_CHANGED"] == nil,
        "target-changed gate: an invalid event never registers")

    -- A THROWING probe (the restricted client shape) is contained: OnInitialize
    -- completes and the events whose absent-policy is "register" still register.
    local b3 = build()
    b3.env.C_EventUtils = { IsEventValid = function() error("probe refused") end }
    local ok3, err3 = pcall(b3.ST.OnInitialize, b3.ST)
    check(ok3, "event probe: a throwing IsEventValid does not abort OnInitialize ("
        .. tostring(err3) .. ")")
    check(b3.sb.events["SPELLS_CHANGED"] ~= nil,
        "event probe: SPELLS_CHANGED registers when the probe cannot answer")
    check(b3.sb.events["PLAYER_TARGET_CHANGED"] == nil,
        "event probe: PLAYER_TARGET_CHANGED stays unregistered when the probe cannot answer")
    check(b3.sb.events["SPELL_RANGE_CHECK_UPDATE"] == nil,
        "event probe: SPELL_RANGE_CHECK_UPDATE stays unregistered when the probe cannot answer")
end

--=========================================================================================
-- 24) 2026-12-12 UNIT_COMBAT parry haste + Forever paladin auto stamp (D1/D3/D4):
-- Forever has no combat log, so incoming-parry haste rides UNIT_COMBAT("player",
-- "PARRY") with the secret amount ignored, and the paladin guide's last-auto
-- stamp rides the Forever engine's genuine swing receipts.
--=========================================================================================
do
    local b = boot()
    local T, F = b.ST, b.sb
    fire_stl_ready(b)
    fire_lrc_checkers(b)

    -- Parry haste: a player PARRY shortens the mainhand cycle via the shared
    -- apply_parry_haste; target-side and non-PARRY events never touch it.
    T.mainhand.speed = 2.6
    T.mainhand.ends_at = F.clock + 2.0
    T.mainhand.start = F.clock - 0.6
    T:UNIT_COMBAT("UNIT_COMBAT", "player", "PARRY", nil, 123, 1)
    check(T.mainhand.ends_at < F.clock + 2.0,
        "unit_combat: a player PARRY applies parry haste (ends_at moves in)")
    T.mainhand.ends_at = F.clock + 2.0
    T:UNIT_COMBAT("UNIT_COMBAT", "target", "PARRY", nil, 123, 1)
    eq(T.mainhand.ends_at, F.clock + 2.0, "unit_combat: a target-side PARRY is ignored")
    T:UNIT_COMBAT("UNIT_COMBAT", "player", "WOUND", "CRITICAL", 999, 1)
    eq(T.mainhand.ends_at, F.clock + 2.0, "unit_combat: a non-PARRY player event is ignored")
    local real_is_secret = b.st.api.is_secret
    b.st.api.is_secret = function() return true end
    T:UNIT_COMBAT("UNIT_COMBAT", "player", "PARRY", nil, 123, 1)
    b.st.api.is_secret = real_is_secret
    eq(T.mainhand.ends_at, F.clock + 2.0,
        "unit_combat: a secret payload is ignored before any comparison")

    -- Paladin Forever stamp: vendored engine never stamps (classic CLEU owns
    -- it); the Forever engine stamps guide_last_auto_at on mainhand receipts
    -- only, and clears the twist sound latch on the same receipt.
    T.player_class = "PALADIN"
    T.PALADIN = { twist_sound_played = true }
    T.in_combat = true
    T:SWING_TIMER_START("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(T.PALADIN.guide_last_auto_at, nil,
        "auto stamp: the vendored engine never stamps (classic landing stamp owns it)")
    T.swing_engine = "forever-source"
    T:SWING_TIMER_START("SWING_TIMER_START", 2.6, F.clock + 2.6, "mainhand")
    eq(T.PALADIN.guide_last_auto_at, F.clock,
        "auto stamp: a Forever mainhand swing stamps guide_last_auto_at")
    eq(T.PALADIN.twist_sound_played, false,
        "auto stamp: the twist sound latch clears on the same receipt")
    T.PALADIN.guide_last_auto_at = nil
    T.PALADIN.twist_sound_played = true
    T:SWING_TIMER_START("SWING_TIMER_START", 2.6, F.clock + 2.6, "offhand")
    eq(T.PALADIN.guide_last_auto_at, nil, "auto stamp: offhand swings never stamp")
    eq(T.PALADIN.twist_sound_played, true, "auto stamp: offhand swings never clear the latch")
end

do
    -- Registration gate: unit-filtered UNIT_COMBAT registers only on the FOREVER
    -- family with an exactly-true validity probe (classic keeps CLEU-only parry).
    local function uc_boot(project, valid)
        local bx = build({ project = project })
        bx.env.C_EventUtils = {
            IsEventValid = function(ev) return valid and ev == "UNIT_COMBAT" end,
        }
        bx.ST:OnInitialize()
        return bx
    end
    local bx = uc_boot(18, true)
    check(bx.ST.unit_combat_frame ~= nil,
        "unit_combat gate: Forever + a valid probe registers the dedicated frame")
    local regs = bx.ST.unit_combat_frame.unit_events
    eq(#regs, 1, "unit_combat gate: exactly one unit-event registration")
    eq(regs[1].event, "UNIT_COMBAT", "unit_combat gate: the registered event is UNIT_COMBAT")
    eq(regs[1].unit, "player", "unit_combat gate: the registration is player-filtered")

    local bx_invalid = uc_boot(18, false)
    eq(bx_invalid.ST.unit_combat_frame, nil,
        "unit_combat gate: an invalid probe never registers (registration throws in-client)")

    local bx_classic = uc_boot(11, true)
    eq(bx_classic.ST.unit_combat_frame, nil,
        "unit_combat gate: classic families never register (CLEU owns parry there)")
end

do
    -- Bundled-font registration guard (2026-12-13 operator error): LSM rejects
    -- font paths C_UIFileAsset.IsKnownFile cannot see (a partial addon copy
    -- missing Media/Fonts/Lato-*.ttf errored at login). OnInitialize must skip
    -- unknown fonts silently and register the known ones.
    local function font_keys_with(known_fn)
        local bx = build()
        bx.env.C_UIFileAsset = { IsKnownFile = known_fn }
        bx.ST:OnInitialize()
        local keys = {}
        for i = 1, #bx.sb.lsm do
            if bx.sb.lsm[i].media == "font" then
                keys[bx.sb.lsm[i].key] = true
            end
        end
        return keys
    end
    local lato_missing = font_keys_with(function(path)
        return not tostring(path):find("Lato")
    end)
    eq(lato_missing["Lato"], nil, "font guard: an unseen Lato-Regular is not registered")
    eq(lato_missing["Lato Bold"], nil, "font guard: an unseen Lato-Bold is not registered")
    eq(lato_missing["Expressway"], true, "font guard: a seen Expressway still registers")

    local all_known = font_keys_with(function() return true end)
    eq(all_known["Lato"], true, "font guard: a seen Lato-Regular registers")
    eq(all_known["Lato Bold"], true, "font guard: a seen Lato-Bold registers")

    local throwing = font_keys_with(function() error("probe exploded") end)
    eq(throwing["Lato"], true, "font guard: a throwing probe falls through to plain registration")
end

if failures == 0 then
    print("PASS  main_init_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  main_init_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end
