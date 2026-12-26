-- tests/hunter_state.lua: offline tests for the hunter module (classes/hunter.lua) over the
-- real compat.lua + utils.lua in a sandbox.
-- Pins post_init flag initialisation, the Raptor Strike and Steady Shot queue detection
-- and their option gates, the spellcast clear paths, the pre-init guards, the
-- on-next-attack colour matrix, the config/option wiring of the new keys, the
-- hunter_ui hook wiring (post_init/on_bar_update dispatch), the Multi-Shot cast-grace
-- classifier, and the hunter_ui sandbox (frame creation, off-gates skipping their
-- scans/API reads, deferred creation under lockdown, inert ranged hands), including the
-- HU-37 decouple: the visual set ticks from the hand's anchor frame while the activity
-- gate hides the ranged bar (14n).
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
local function near(got, want, label)
    checks = checks + 1
    if type(got) ~= "number" or math.abs(got - want) > 1e-9 then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end
-- Compares the colour the module handed to the bar with a 0-255 db table, through the
-- same convert_color scaling main.lua applies.
local function colour_eq(vertex, db_table, label)
    checks = checks + 1
    if type(vertex) ~= "table" then
        failures = failures + 1
        print("FAIL  " .. label .. "  (no vertex colour was applied)")
        return
    end
    near(vertex[1], db_table[1] / 255, label .. " (red)")
    near(vertex[2], db_table[2] / 255, label .. " (green)")
    near(vertex[3], db_table[3] / 255, label .. " (blue)")
    near(vertex[4], db_table[4], label .. " (alpha)")
end

-- HU-37 (2026-10-28): the hunter visual set is ticked by a hunter-installed hook on the
-- hand's anchor frame whenever the ranged bar's own OnUpdate cannot run (the activity
-- gate hid the bar). A pin that exercises the set in that state calls the host's real
-- OnUpdate, exactly like the client's frame loop; `sb` is a build_ui sandbox.
local function tick_host(sb)
    local ui = sb.st and sb.st.hunter_ui
    local host = ui and ui.tick_host
    check(host ~= nil, "fixture: the hunter UI tick host exists")
    local onupdate = host and host.scripts and host.scripts.OnUpdate
    check(type(onupdate) == "function",
        "fixture: the hunter UI tick host carries its OnUpdate")
    if type(onupdate) == "function" then
        onupdate(host, 0.001)
    end
end

-- The Raptor Strike ranks in classes/hunter.lua, as of this revision. Used to size the
-- IsCurrentSpell probe count so the option gate can be measured without pinning a
-- specific probe order (pairs() order is not deterministic).
-- Eleven since the APL UTILITY lane (2026-10-20): the rank 8 the SoD and Forever
-- clients carry (14266) joined the table, so the queue probe covers it too.
local RAPTOR_RANKS = 11

-- The Steady Shot ranks in classes/hunter.lua, same purpose.
local STEADY_RANKS = 4

-- The queue families' localized names: one name per rank family. TBC Anniversary and
-- Wrath/Titanforge state queries take that name (operator ruling), so the queue blocks
-- opt in to a client that can answer it - the default sandbox client answers ids only,
-- which is the shape those families do NOT have.
local QUEUE_NAMES = {}
for _, id in ipairs({ 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266,
    27014, 48995, 48996 }) do
    QUEUE_NAMES[id] = "Raptor Strike"
end
for _, id in ipairs({ 56641, 34120, 49051, 49052 }) do
    QUEUE_NAMES[id] = "Steady Shot"
end
local QUEUE_ID_BY_NAME = {}
for id, name in pairs(QUEUE_NAMES) do
    QUEUE_ID_BY_NAME[name] = id
end
local function queue_spell_info(query)
    local id = query
    if type(query) == "string" then
        id = QUEUE_ID_BY_NAME[query]
    end
    local name = id and QUEUE_NAMES[id]
    if name then
        return name, nil, "icon", 0, 0, 0, id
    end
    return nil
end

-- The Era Aimed Shot ranks in classes/hunter.lua (the six verified vanilla ranks).
local AIMED_RANKS = 6

-- The live main-hand melee cycle the queue tint now requires (hunter-tint 2026-10-28,
-- B1): the reference's IsHunterMeleeActive shape - in combat plus a live mh cycle -
-- expressed on the tree's swing fields. The tint-matrix sections opt in through this
-- helper; the ranged-play negatives use its absence.
local function arm_melee_cycle(sb, opts)
    opts = opts or {}
    local now = opts.now or 10
    sb.clock = now
    sb.ST.in_combat = true
    sb.ST.mainhand = {
        start = opts.start or (now - 1),
        speed = opts.speed or 2.6,
        ends_at = opts.ends_at or (now + 1.6),
        is_full = opts.is_full or false,
        engine_dead = opts.engine_dead,
    }
    return sb
end

--=========================================================================================
-- Sandbox builder
--=========================================================================================
-- One throwaway client profile per call: a fresh environment (a metatable over _G, so an
-- absent global is shadowed with nil rather than removed), the real compat.lua + utils.lua
-- loaded into it, then classes/hunter.lua on top.
local function build(opts)
    opts = opts or {}

    -- Mutable fixture state, shared with the stub closures.
    local sb = {
        clock = 0, -- suite time behind GetTime (the compat clock axis)
        player_auras = {}, -- [{ name, id, count, duration, expiration }] for "player"
        target_auras = nil, -- [{ name, id, count, duration, expiration, secret }] for "target"
        target_aura_queries = 0, -- every HARMFUL row read on the target
        current_spell = opts.current_spell, -- the only id IsCurrentSpell answers true for
        is_current_spell_calls = 0,
        is_current_spell_tokens = {}, -- every token IsCurrentSpell was probed with
        is_spell_known_tokens = {}, -- every token IsSpellKnown was probed with
        channel_spell = opts.channel_spell, -- the spell id UnitChannelInfo reports, or nil
        channel_name = opts.channel_name, -- the channel name (nil = "Steady Shot")
        channel_idless = opts.channel_idless, -- true: a live channel with no numeric id (R1)
        channel_calls = 0,
        bar_color_calls = 0,
        set_vertex_calls = 0,
        last_hand = nil,
        vertex = nil,
        -- Every GetSpellInfo query, in order (the name-vs-id direction proof).
        spell_queries = {},
        get_spell_info_calls = 0,
        -- The spell ids this client knows (they answer under their synthetic
        -- "Spell <id>" name, like a real client answers under its own name).
        known = opts.known or {},
        -- A client that cannot answer: its spell reads come back RESTRICTED (secret),
        -- so the resolver reports "unresolved" (retryable) instead of "absent"
        -- (final). The marker is the only value the secret check answers for.
        secret_spell_info = false,
        secret_marker = "<secret spell data>",
        -- The resolver counters (audit F4: the class resolves through the state API,
        -- never through the plain two-valued resolver).
        get_family_spell_id_calls = 0,
        get_family_spell_id_state_calls = 0,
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
    -- Suite clock + player HELPFUL auras (R4 lust-gate pins drive gather through
    -- the real compat scan; nothing else here reads them) and the target's
    -- HARMFUL debuffs (the Serpent Sting target scan). A debuff entry marked
    -- secret answers with the restricted marker, which compat's whole-entry
    -- degrade turns into an absent row (the R2 shape: a hidden row, not a
    -- truncated list).
    env.GetTime = function() return sb.clock end
    env.UnitAura = function(unit, index, filter)
        if unit == "player" and filter == "HELPFUL" then
            local entry = sb.player_auras[index]
            if not entry then return nil end
            return entry.name, nil, entry.count, nil, entry.duration, entry.expiration,
                nil, nil, nil, entry.id
        end
        if unit == "target" and filter == "HARMFUL" then
            sb.target_aura_queries = sb.target_aura_queries + 1
            local entry = sb.target_auras and sb.target_auras[index]
            if not entry then return nil end
            if entry.secret then return sb.secret_marker end
            return entry.name, nil, entry.count, nil, entry.duration, entry.expiration,
                "player", nil, nil, entry.id
        end
        return nil
    end
    -- Minimal client spell data: the reference Multi-Shot ranks resolve their localized
    -- name (get_cast_grace's name fallback); everything else is unknown to this fixture.
    -- Every query is recorded (the name-vs-id direction proof), and the client's shape
    -- is opt-in: opts.GetSpellInfo replaces the answers, opts.known adds spell ids
    -- under their synthetic "Spell <id>" names, opts.name_only_client builds the TBC
    -- client (names only, the C_Spell bridge carries the id -> name mapping) and the
    -- restricted client answers every read with a secret value (so the resolver
    -- reports "unresolved" - retryable - instead of "absent" - final).
    local name_only_client = opts.name_only_client == true
    -- The fixture's spell data is remembered in BOTH directions, like a real client:
    -- a name the id form has answered resolves back to the same spell. The TBC/Wrath
    -- state paths ask by name (operator ruling), so an id-only fixture would otherwise
    -- model a client that cannot exist.
    local id_by_name = {}
    env.GetSpellInfo = function(query)
        sb.get_spell_info_calls = sb.get_spell_info_calls + 1
        sb.spell_queries[#sb.spell_queries + 1] = query
        if sb.secret_spell_info then
            return sb.secret_marker
        end
        if opts.GetSpellInfo then
            local name, rank, icon, cast, minr, maxr, answered_id = opts.GetSpellInfo(query)
            if type(query) == "number" and type(name) == "string"
                and type(answered_id) == "number" then
                id_by_name[name] = answered_id
            elseif type(query) == "string" and name == nil then
                local back_id = id_by_name[query]
                if back_id ~= nil then
                    return opts.GetSpellInfo(back_id)
                end
            end
            return name, rank, icon, cast, minr, maxr, answered_id
        end
        if type(query) == "string" then
            -- The client's own name for a spell answers too: a name it has already
            -- handed out for an id resolves back to that spell (spell data is
            -- bidirectional), and a client that named a spell answers to that name.
            local known_id = id_by_name[query]
            if known_id ~= nil then
                return query, nil, "icon", 0, 0, 0, known_id
            end
            local back = query:match("^Spell (%d+)$")
            local back_id = back and tonumber(back)
            if back_id and sb.known[back_id] then
                return query, nil, "icon", 0, 0, 0, back_id
            end
            return nil
        end
        if name_only_client then
            -- The TBC client indexes names only: an id query finds nothing.
            return nil
        end
        if sb.known[query] then
            local spell_name = "Spell " .. tostring(query)
            id_by_name[spell_name] = query
            return spell_name, nil, "icon", 0, 0, 0, query
        end
        -- A spell the player KNOWS is a spell the client can also name: spell data is
        -- independent of the book, but a known id always resolves. The TBC/Wrath state
        -- paths derive their name token here (operator ruling: names there, never ids).
        if type(opts.known_spells) == "table" and opts.known_spells[query] then
            local spell_name = "Spell " .. tostring(query)
            id_by_name[spell_name] = query
            return spell_name, nil, "icon", 0, 0, 0, query
        end
        if query == 2643 or query == 27021 then
            id_by_name["Multi-Shot"] = query
            return "Multi-Shot", nil, "icon", 0, 0, 0, query
        end
        return nil
    end
    if name_only_client then
        -- The C_Spell namespace carries the id -> name mapping (the shape the compat
        -- lane verified on the client source: C_Spell.GetSpellInfo takes an id and
        -- answers with that spell's data).
        env.C_Spell = {
            GetSpellInfo = function(id)
                if sb.known[id] then
                    return { name = "Spell " .. tostring(id), spellID = id }
                end
                return nil
            end,
        }
    end
    -- The restricted-read marker: only the marker value is "secret", so every other
    -- read (numbers, booleans, names) keeps its normal meaning.
    env.issecretvalue = function(value)
        return value == sb.secret_marker
    end
    env.IsCurrentSpell = function(id)
        if id == nil then
            error("bad argument #1 to 'IsCurrentSpell' (a spell token is required)", 2)
        end
        sb.is_current_spell_calls = sb.is_current_spell_calls + 1
        sb.is_current_spell_tokens[#sb.is_current_spell_tokens + 1] = id
        return id == sb.current_spell
    end
    -- Spell knowledge for the Wrath spec detector (Chimera = MM, Explosive = SV)
    -- and the SoD rune detector: opts.known_spells maps id -> true, defaulting to
    -- "nothing learned" so existing fixtures resolve nothing new. A function
    -- form records the probed token (used by the TBC name-resolution pins).
    env.IsSpellKnown = function(id)
        sb.is_spell_known_tokens[#sb.is_spell_known_tokens + 1] = id
        local known = opts.known_spells
        if type(known) == "function" then
            return known(id)
        end
        if known == nil then
            return false
        end
        if known[id] == true then
            return true
        end
        -- A name token resolves to the id the client names it by: the TBC/Wrath state
        -- probes carry the localized name (operator ruling), so the fixture answers the
        -- same spell under both forms like a real client.
        if type(id) == "string" then
            local back = id:match("^Spell (%d+)$")
            local resolved = back and tonumber(back) or nil
            if resolved == nil then
                local _, _, _, _, _, _, answered_id = env.GetSpellInfo(id)
                resolved = type(answered_id) == "number" and answered_id or nil
            end
            if resolved ~= nil then
                return known[resolved] == true
            end
        end
        return false
    end
    -- UnitChannelInfo returns the spell id as the 8th value and has no castID (unlike
    -- UnitCastingInfo). nil models "not channelling", the classic non-channel payload;
    -- channel_idless models the R1 shape (a live channel whose payload carries no
    -- numeric id), channel_name overrides the reported name (default "Steady Shot").
    env.UnitChannelInfo = function()
        sb.channel_calls = sb.channel_calls + 1
        if sb.channel_spell == nil and sb.channel_name == nil and not sb.channel_idless then
            return nil
        end
        if sb.channel_idless then
            return sb.channel_name or "Steady Shot", "", "icon", 1000, 2000, false, false, nil
        end
        return sb.channel_name or "Steady Shot", "", "icon", 1000, 2000, false, false, sb.channel_spell
    end

    -- Target identity for the queue-tint target-change clear (hunter-tint 2026-10-28).
    -- Opt-in: the default sandbox has no UnitGUID, which models a client that cannot
    -- answer (both sides nil = no change).
    if opts.unit_guid ~= nil then
        sb.target_guid = opts.unit_guid
        env.UnitGUID = function(unit)
            if unit == "target" then
                return sb.target_guid
            end
            return nil
        end
    end

    -- Opt-in mana fixture for the OOM Viper probe (compat reads UnitPower through
    -- _G; absent reads the unknown 0/0 shape, which the probe maps to nil).
    if opts.mana ~= nil then
        env.UnitPower = function() return opts.mana.cur end
        env.UnitPowerMax = function() return opts.mana.max end
    end

    -- H1/H2 scripted reads: unit tokens for the target warning (H1) and a scripted
    -- live-cast payload for the clip sampler (H2, a function returning the 9-tuple or
    -- nil per call, so multi-frame casts can be scripted). Absent by default, which is
    -- the "client answers nothing" shape.
    if opts.unit_exists ~= nil then
        env.UnitExists = opts.unit_exists
    end
    if opts.unit_is_unit ~= nil then
        env.UnitIsUnit = opts.unit_is_unit
    end
    if opts.live_cast ~= nil then
        local scripted = opts.live_cast
        env.UnitCastingInfo = function(unit)
            if unit ~= "player" then
                return nil
            end
            if type(scripted) == "function" then
                return scripted()
            end
            return nil
        end
    end

    -- Opt-in state-API spies (absent = the client's answerless shape, as before).
    if opts.GetSpellCooldown ~= nil then
        env.GetSpellCooldown = opts.GetSpellCooldown
    end
    if opts.IsAutoRepeatSpell ~= nil then
        env.IsAutoRepeatSpell = opts.IsAutoRepeatSpell
    end
    if opts.IsSpellInRange ~= nil then
        env.IsSpellInRange = opts.IsSpellInRange
    end
    -- Opt-in movement spies for the weave-prog lane (absent = the client's
    -- answerless shape: compat reports nil, the prog holds).
    if opts.GetUnitSpeed ~= nil then
        env.GetUnitSpeed = opts.GetUnitSpeed
    end
    if opts.IsPlayerMoving ~= nil then
        env.IsPlayerMoving = opts.IsPlayerMoving
    end

    -- compat.lua reads several legacy globals through _G (annotation-safe on
    -- Mainline-code clients); mirror EVERY sandbox stub for the duration of its load,
    -- then restore _G exactly. Keys absent from _G are tracked by name: assigning nil
    -- into the mirrored table stores nothing (pairs skips it), so without the name
    -- list a stub for an absent global would leak permanently and a later sandbox
    -- without that stub would read a foreign function instead of nil.
    local mirrored = {}
    local mirrored_names = {}
    for name, value in pairs(env) do
        mirrored[name] = rawget(_G, name)
        mirrored_names[#mirrored_names + 1] = name
        _G[name] = value
    end

    local st = {}
    local compat = assert(loadfile(ROOT .. "compat.lua"))
    setfenv(compat, env)
    compat("SwedgeTimer", st)

    for _, name in ipairs(mirrored_names) do
        _G[name] = mirrored[name]
    end

    -- The addon object: only the surface classes/hunter.lua touches.
    local ST = { HUNTER = {} }
    -- The real HUNTER defaults (config_presets.lua), so a wrong colour is a module bug
    -- and not a fixture bug. The Steady Shot queue colour ships off, mirroring the real
    -- defaults: a test must opt in before the steady paths do anything.
    local class_db = {
        enable_raptor_strike_color = true,
        raptor_strike_color = { 207, 58, 83, 1.0 },
        enable_steady_shot_color = false,
        steady_shot_color = { 211, 145, 12, 1.0 },
    }
    local visuals = {
        bar = {
            SetVertexColor = function(_, r, g, b, a)
                sb.set_vertex_calls = sb.set_vertex_calls + 1
                sb.vertex = { r, g, b, a }
            end,
        },
    }
    ST.interfaces_are_initialised = false
    -- The real main.lua always creates the hand tables at post_init (main.lua:582-591:
    -- start/speed/ends_at nil, is_full true). Mirror that idle shape so the tint gate
    -- reads the client's state instead of a nil table; the melee fixtures replace it
    -- through arm_melee_cycle.
    ST.mainhand = { is_full = true }
    ST.get_class_table = function() return class_db end
    -- The game client answers this (main.lua); the sandbox default is "every hand
    -- enabled", so a test opts out explicitly (the H2 sampler reads the gate).
    ST.bar_is_enabled = function(_, hand) return true end
    ST.get_visuals_frame = function()
        if opts.no_visuals then return nil end
        return visuals
    end
    -- main.lua declares convert_color as a method (ST:convert_color), so the leading self
    -- must be swallowed here too.
    ST.convert_color = function(_, t, new_alpha)
        local r, g, b, a = unpack(t)
        a = new_alpha or a
        return r / 255, g / 255, b / 255, a
    end
    -- bars.lua dispatches the class hook as ST[player_class].set_bar_color(ST, hand);
    -- mirror that, recording every dispatch.
    ST.set_bar_color = function(self, hand)
        sb.bar_color_calls = sb.bar_color_calls + 1
        sb.last_hand = hand
        return ST.HUNTER.set_bar_color(self, hand)
    end

    env.LibStub = function(major)
        if major == "AceAddon-3.0" then
            return { GetAddon = function() return ST end }
        end
        return {}
    end

    local utils = assert(loadfile(ROOT .. "utils.lua"))
    setfenv(utils, env)
    utils("SwedgeTimer", st)

    -- Count resolver calls: the module calls api.get_family_spell_id_state through the
    -- api table, so wrapping the table entry after load is enough. The plain resolver
    -- is counted too: the class must not use it any more (audit F4).
    local real_resolver = st.api.get_family_spell_id
    local real_state_resolver = st.api.get_family_spell_id_state
    st.api.get_family_spell_id = function(ids)
        sb.get_family_spell_id_calls = sb.get_family_spell_id_calls + 1
        return real_resolver(ids)
    end
    st.api.get_family_spell_id_state = function(ids)
        sb.get_family_spell_id_state_calls = sb.get_family_spell_id_state_calls + 1
        return real_state_resolver(ids)
    end

    -- The real TOC order: the pure hunter_window module loads before the class module,
    -- which resolves its pure maths once at load time (the phase-1 foundation).
    local hunter_window_mod = assert(loadfile(ROOT .. "hunter_window.lua"))
    setfenv(hunter_window_mod, env)
    hunter_window_mod("SwedgeTimer", st)

    -- Extra namespace entries a test wants in place before the class module loads
    -- (e.g. a recording st.hunter_ui stand-in, exactly as the real TOC provides it).
    if opts.st_extras then
        for key, value in pairs(opts.st_extras) do
            st[key] = value
        end
    end

    local mod = assert(loadfile(ROOT .. "classes/hunter.lua"))
    setfenv(mod, env)
    mod("SwedgeTimer", st)
    -- classes/hunter.lua registers its body as a loader (operator order 2026-10-21:
    -- only the selected class executes). Activate it here, right after its file
    -- loads - the same load-time position its body occupied before the wrapper.
    assert(type(st.class_loaders) == "table"
        and type(st.class_loaders["HUNTER"]) == "function",
        "classes/hunter.lua registers the HUNTER loader")
    st.class_loaders["HUNTER"]()

    sb.st = st
    sb.ST = ST
    sb.class_db = class_db
    return sb
end

--=========================================================================================
-- 0) The module loads and exposes every hook
--=========================================================================================
local base = build()
check(type(base.ST.HUNTER) == "table", "classes/hunter.lua loads and defines ST.HUNTER")
for _, hook in ipairs({
    "post_init", "on_spellcast_failed_quiet", "on_spellcast_succeeded",
    "on_current_spell_cast_changed", "on_combat_exit", "set_bar_color",
    "on_bar_update", "get_cast_grace", "get_target_warning",
    "track_live_cast", "record_shot_sample", "reset_shot_log",
    "get_readiness_window", "get_iss_remaining", "is_viper_known",
    "is_viper_active", "get_mana_fraction", "get_oom_viper_prompt",
    "get_lnl_remaining", "get_lnl_prompt",
    "note_trap_cast", "update_trap", "get_trap_remaining",
    "clever_traps_mult", "get_trap_active_duration",
    "practice_cast_time", "practice_shot_label", "practice_shot_spell_id",
    "get_practice_scenario_key", "practice_new_session", "practice_begin_session",
    "practice_end_session", "practice_cast", "practice_tick", "practice_status",
    "practice_fight_elapsed", "practice_shift_pause",
}) do
    check(type(base.ST.HUNTER[hook]) == "function", "HUNTER." .. hook .. " is defined")
end

--=========================================================================================
-- 1) post_init creates the flag before any spellcast event can read it
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    eq(ST.raptor_strike_queued, nil, "the queue flag does not exist before post_init")
    eq(ST.steady_shot_queued, nil, "the steady queue flag does not exist before post_init")
    check(type(ST.HUNTER.post_init) == "function", "post_init is the flag initialiser")

    local ok, err = pcall(ST.HUNTER.post_init, ST)
    check(ok, "post_init runs in the sandbox (" .. tostring(err) .. ")")
    eq(ST.raptor_strike_queued, false, "post_init initialises raptor_strike_queued to false")
    eq(ST.steady_shot_queued, false, "post_init initialises steady_shot_queued to false")

    -- Idempotent, and it must also clear a flag left over from a previous session.
    ST.raptor_strike_queued = true
    ST.steady_shot_queued = true
    ST.HUNTER.post_init(ST)
    eq(ST.raptor_strike_queued, false, "post_init clears a stale queue flag")
    eq(ST.steady_shot_queued, false, "post_init clears a stale steady queue flag")
    ST.HUNTER.post_init(ST)
    eq(ST.raptor_strike_queued, false, "post_init is idempotent")
    eq(ST.steady_shot_queued, false, "post_init is idempotent for the steady flag")
end

--=========================================================================================
-- 2) The spellcast hooks clear the queue they own, and nothing else
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    ST.raptor_strike_queued = true
    sb.vertex = nil

    local ok, err = pcall(ST.HUNTER.on_spellcast_succeeded, ST, "target", nil, 48996)
    check(ok, "a landed WotLK Raptor Strike does not error (" .. tostring(err) .. ")")
    eq(ST.raptor_strike_queued, false, "a landed Raptor Strike clears raptor_strike_queued")
    eq(sb.bar_color_calls, 1, "a landed Raptor Strike recolours once")
    eq(sb.last_hand, "mainhand", "the recolour targets the mainhand bar")
    -- The flag is cleared *before* the recolour, so the queue colour is handed straight
    -- back to the default: clearing a queue must not leave the RS colour on the bar.
    eq(sb.set_vertex_calls, 0, "clearing the queue hands the bar back to the default colour")

    -- Any rank of the family works, on both the landed and the failed-quiet path.
    for _, spell_id in ipairs({ 2973, 14261, 27014, 48995 }) do
        ST.raptor_strike_queued = true
        sb.bar_color_calls = 0
        ST.HUNTER.on_spellcast_succeeded(ST, "target", nil, spell_id)
        eq(ST.raptor_strike_queued, false, "rank " .. spell_id .. " clears the queue on success")
        eq(sb.bar_color_calls, 1, "rank " .. spell_id .. " recolours once on success")
    end

    ST.raptor_strike_queued = true
    sb.bar_color_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_spellcast_failed_quiet(ST, "target", nil, 14260)
    eq(ST.raptor_strike_queued, false, "a failed Raptor Strike clears raptor_strike_queued")
    eq(sb.bar_color_calls, 1, "a failed Raptor Strike recolours once")
    eq(sb.set_vertex_calls, 0, "a failed cast hands the bar back to the default colour")

    -- A foreign spell id must change nothing.
    ST.raptor_strike_queued = true
    sb.bar_color_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_spellcast_succeeded(ST, "target", "cast-9", 12345)
    eq(ST.raptor_strike_queued, true, "an unrelated spell id leaves raptor_strike_queued alone")
    eq(sb.bar_color_calls, 0, "an unrelated spell id does not recolour")
    eq(sb.vertex, nil, "an unrelated spell id does not touch the vertex colour")

    ST.HUNTER.on_spellcast_failed_quiet(ST, "target", nil, 12345)
    eq(ST.raptor_strike_queued, true, "an unrelated failed spell id leaves the flag alone")
    eq(sb.bar_color_calls, 0, "an unrelated failed spell id does not recolour")

    -- A nil spell id (interrupted cast with no id) must be ignored, not crash.
    local ok2, err2 = pcall(ST.HUNTER.on_spellcast_failed_quiet, ST, "target", nil, nil)
    check(ok2, "a nil spell id does not error (" .. tostring(err2) .. ")")
    eq(ST.raptor_strike_queued, true, "a nil spell id leaves the flag alone")
    eq(sb.bar_color_calls, 0, "a nil spell id does not recolour")
end

--=========================================================================================
-- 3) Pre-init safety: every hook runs with no init and no visuals frame
--=========================================================================================
-- The real pre-init state: nothing queued yet, so no hook may reach for the bar texture
-- that does not exist yet. (A queued ability can only exist after init - UNIT_SPELLCAST_*
-- only arrives in combat, and bars.lua's own dispatcher needs the frame too.)
do
    local sb = build({ no_visuals = true })
    local ST = sb.ST
    ST.interfaces_are_initialised = false
    -- post_init has not run: the flag is still nil, which is the worst case.
    eq(ST.raptor_strike_queued, nil, "the pre-init sandbox starts with no queue flag")

    local hooks = {
        -- A real cast guid, never nil: # on a table with an embedded nil is
        -- implementation-defined in Lua 5.1, so the arg lists stay hole-free.
        { "on_spellcast_succeeded", { "target", "cast-1", 48996 } },
        { "on_spellcast_failed_quiet", { "target", "cast-1", 48996 } },
        { "on_current_spell_cast_changed", { false } },
        { "set_bar_color", { "mainhand" } },
        { "on_combat_exit", {} },
    }
    for _, entry in ipairs(hooks) do
        for pass = 1, 2 do
            local ok, err = pcall(ST.HUNTER[entry[1]], ST, unpack(entry[2]))
            check(ok, "pre-init " .. entry[1] .. " (pass " .. pass .. ") does not error ("
                .. tostring(err) .. ")")
        end
    end

    -- Nothing queued means nothing painted: the guards fire before any frame access.
    -- RE-CUT (hunter-tint 2026-10-28, B2): the combat-exit repaint carries the
    -- interfaces_are_initialised guard (wiring_check check 3), so the two pre-init
    -- on_combat_exit passes dispatch no recolour - only the spellcast clear paths do.
    eq(sb.bar_color_calls, 4, "the pre-init spellcast clear paths dispatch a recolour")
    eq(sb.set_vertex_calls, 0, "a pre-init dispatch with nothing queued paints nothing")
    eq(ST.raptor_strike_queued, false, "combat exit leaves the flag down pre-init")

    -- The colour option off is the other pre-init path: an immediate return, no probing.
    sb.class_db.enable_raptor_strike_color = false
    sb.is_current_spell_calls = 0
    local ok2, err2 = pcall(ST.HUNTER.on_current_spell_cast_changed, ST, false)
    check(ok2, "pre-init hook with the colour option off does not error (" .. tostring(err2) .. ")")
    eq(sb.is_current_spell_calls, 0, "pre-init hook with the option off probes nothing")

    -- A dirty flag entering combat exit pre-init is cleared without any frame access.
    ST.raptor_strike_queued = true
    local ok3, err3 = pcall(ST.HUNTER.on_combat_exit, ST)
    check(ok3, "pre-init combat exit with a dirty flag does not error (" .. tostring(err3) .. ")")
    eq(ST.raptor_strike_queued, false, "pre-init combat exit clears raptor_strike_queued")

    -- An unrelated spell id pre-init changes nothing.
    local recolours_before = sb.bar_color_calls
    ST.HUNTER.on_spellcast_succeeded(ST, "target", nil, 12345)
    ST.HUNTER.on_spellcast_failed_quiet(ST, "target", nil, 12345)
    eq(sb.bar_color_calls, recolours_before, "an unrelated spell id does not recolour pre-init")
    eq(sb.set_vertex_calls, 0, "no pre-init path ever painted the bar")

    -- The Steady Shot paths pre-init: option on, nothing queued, no visuals frame.
    -- Flags can only be nil or false here, the worst real case before bars.lua builds
    -- the frames.
    sb.class_db.enable_steady_shot_color = true
    sb.class_db.enable_raptor_strike_color = false
    sb.current_spell = nil
    sb.channel_spell = nil
    local steady_hooks = {
        { "on_spellcast_succeeded", { "target", "cast-2", 49052 } },
        { "on_spellcast_failed_quiet", { "target", "cast-2", 49052 } },
        { "on_current_spell_cast_changed", { false } },
        { "set_bar_color", { "mainhand" } },
        { "on_combat_exit", {} },
    }
    for _, entry in ipairs(steady_hooks) do
        local ok4, err4 = pcall(ST.HUNTER[entry[1]], ST, unpack(entry[2]))
        check(ok4, "pre-init steady " .. entry[1] .. " does not error ("
            .. tostring(err4) .. ")")
    end
    eq(ST.steady_shot_queued, false, "every pre-init steady path leaves the flag down")
    eq(sb.set_vertex_calls, 0, "no pre-init steady path ever painted the bar")

    -- A dirty steady flag entering combat exit pre-init is cleared without frame access.
    ST.steady_shot_queued = true
    local ok5, err5 = pcall(ST.HUNTER.on_combat_exit, ST)
    check(ok5, "pre-init steady combat exit does not error (" .. tostring(err5) .. ")")
    eq(ST.steady_shot_queued, false, "pre-init combat exit clears steady_shot_queued")
end

--=========================================================================================
-- 4) Queue detection and the enable_raptor_strike_color gate
--=========================================================================================
do
    local sb = build({ GetSpellInfo = queue_spell_info })
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    -- RE-CUT (hunter-tint 2026-10-28, B1): the queue tint rides a live main-hand melee
    -- cycle now. The tint matrix arms one; the ranged-play negative in section 10c
    -- proves its absence refuses the colour.
    arm_melee_cycle(sb)
    ST.raptor_strike_queued = false

    -- Option on, nothing queued: every rank is probed and the flag stays down.
    -- RE-CUT (2026-10-25, operator ruling): on Wrath/Titanforge the state query takes
    -- the localized NAME, so the eleven ranks collapse into ONE name probe (the same
    -- shape the TBC pin below already asserts) - not eleven id probes.
    local ok, err = pcall(ST.HUNTER.on_current_spell_cast_changed, ST, false)
    check(ok, "the queue probe does not error (" .. tostring(err) .. ")")
    eq(sb.is_current_spell_calls, 1, "an empty cast probes the Raptor Strike family by NAME")
    eq(ST.raptor_strike_queued, false, "an empty cast leaves the queue flag down")
    eq(sb.bar_color_calls, 0, "an empty cast does not recolour")

    -- Option on, a Raptor Strike rank queued: the flag goes up and the bar is repainted.
    sb.current_spell = "Raptor Strike"
    sb.is_current_spell_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.raptor_strike_queued, true, "a queued Raptor Strike sets raptor_strike_queued")
    eq(sb.bar_color_calls, 1, "a queued Raptor Strike recolours once")
    eq(sb.last_hand, "mainhand", "queuing Raptor Strike recolours the mainhand bar")
    colour_eq(sb.vertex, sb.class_db.raptor_strike_color, "a queued Raptor Strike paints the RS colour")
    check(sb.is_current_spell_calls >= 1, "the probe ran against the family name")

    -- Any rank of the family is detected, including the vanilla rank (every rank
    -- shares the family name, which is all the client query carries).
    sb.current_spell = "Raptor Strike"
    ST.raptor_strike_queued = false
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.raptor_strike_queued, true, "the vanilla rank 2973 is detected as a queue")

    -- Queuing something else clears the flag.
    sb.current_spell = "Bogus Spell"
    ST.raptor_strike_queued = true
    sb.bar_color_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.raptor_strike_queued, false, "an unrelated queued spell clears raptor_strike_queued")
    -- RE-CUT (hunter-tint 2026-10-28, B2): the clear branch repaints in the same path,
    -- so a stale tint cannot survive the queue going away.
    eq(sb.bar_color_calls, 1, "clearing a stale queue repaints the fill immediately")

    -- Option off: no probing at all, and the existing flag is left untouched.
    sb.class_db.enable_raptor_strike_color = false
    sb.current_spell = "Raptor Strike"
    ST.raptor_strike_queued = true
    sb.is_current_spell_calls = 0
    sb.bar_color_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(sb.is_current_spell_calls, 0, "the colour option off means zero IsCurrentSpell calls")
    eq(ST.raptor_strike_queued, true, "the colour option off leaves the queue flag untouched")
    eq(sb.bar_color_calls, 0, "the colour option off does not recolour")

    -- is_cancelled is accepted and behaves like any other dispatch argument.
    sb.class_db.enable_raptor_strike_color = true
    sb.current_spell = nil
    sb.is_current_spell_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, true)
    eq(sb.is_current_spell_calls, 1, "a cancelled-cast dispatch still runs the name probe")
    eq(ST.raptor_strike_queued, false, "an empty cast clears a stale queue flag")
end

--=========================================================================================
-- 5) Combat exit wipes the queue
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    ST.raptor_strike_queued = true

    local ok, err = pcall(ST.HUNTER.on_combat_exit, ST)
    check(ok, "on_combat_exit does not error (" .. tostring(err) .. ")")
    eq(ST.raptor_strike_queued, false, "combat exit clears raptor_strike_queued")
    -- RE-CUT (hunter-tint 2026-10-28, B2): combat exit repaints the main-hand fill in
    -- the same path, so the last tint cannot outlive the fight.
    eq(sb.bar_color_calls, 1, "combat exit repaints the main-hand fill")

    -- Pre-init combat exit is safe too, and idempotent.
    ST.interfaces_are_initialised = false
    ST.raptor_strike_queued = true
    local ok2, err2 = pcall(ST.HUNTER.on_combat_exit, ST)
    check(ok2, "pre-init combat exit does not error (" .. tostring(err2) .. ")")
    eq(ST.raptor_strike_queued, false, "pre-init combat exit clears raptor_strike_queued")
    ST.HUNTER.on_combat_exit(ST)
    eq(ST.raptor_strike_queued, false, "combat exit is idempotent")
end

--=========================================================================================
-- 6) The on-next-attack colour matrix
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    -- RE-CUT (hunter-tint 2026-10-28, B1): a live main-hand cycle is the tint's context.
    arm_melee_cycle(sb)

    -- Offhand is never a class override.
    ST.raptor_strike_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "offhand"), false, "the offhand bar returns false")

    -- Queued and enabled -> the configured Raptor Strike colour.
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "a queued Raptor Strike claims the bar colour")
    colour_eq(sb.vertex, sb.class_db.raptor_strike_color, "a queued Raptor Strike paints the RS colour")

    -- Idle -> hand the bar back to the default behaviour.
    ST.raptor_strike_queued = false
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "an idle hunter returns false (default colour)")
    eq(sb.set_vertex_calls, 1, "the idle case does not paint a vertex colour")

    -- A queued flag that only exists because post_init never ran (nil) is not a queue.
    ST.raptor_strike_queued = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "a nil queue flag is treated as idle")

    -- Option off -> the queued ability is not a colour override at all.
    ST.raptor_strike_queued = true
    sb.class_db.enable_raptor_strike_color = false
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "a disabled Raptor Strike colour returns false")
    eq(sb.set_vertex_calls, 1, "the disabled case does not paint a vertex colour")
end

--=========================================================================================
-- 7) Spell-table hygiene: the rank family is intact and Mortal Strike is not in it
--=========================================================================================
do
    local f = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
    local source = f:read("*a")
    f:close()

    -- Drop comments so a source-level scan does not trip on the module's own prose.
    local function strip_comments(text)
        local out, i, n, quote = {}, 1, #text, nil
        while i <= n do
            local c = text:sub(i, i)
            local two = text:sub(i, i + 1)
            if quote then
                out[#out + 1] = c
                if c == "\\" then
                    out[#out + 1] = text:sub(i + 1, i + 1)
                    i = i + 2
                else
                    if c == quote then quote = nil end
                    i = i + 1
                end
            elseif two == "--" then
                local _, level_end = text:find("^%-%-%[(=*)%[", i)
                if level_end then
                    local _, _, level = text:find("^%-%-%[(=*)%[", i)
                    local close = "]" .. level .. "]"
                    local stop = text:find(close, level_end, true)
                    i = (stop and (stop + #close - 1)) or (n + 1)
                else
                    local nl = text:find("\n", i)
                    i = nl or (n + 1)
                end
            else
                if c == '"' or c == "'" then quote = c end
                out[#out + 1] = c
                i = i + 1
            end
        end
        return table.concat(out)
    end

    local code = strip_comments(source)
    local block = code:match("local%s+raptor_strike_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(block) == "string", "the Raptor Strike id table is found in the source")
    block = block or ""
    local ids = {}
    for n in block:gmatch("%d+") do ids[tonumber(n)] = true end
    local count = 0
    for _ in pairs(ids) do count = count + 1 end
    eq(count, RAPTOR_RANKS, "the Raptor Strike table still holds every rank")
    eq(ids[2973], true, "the table keeps the vanilla rank 2973")
    eq(ids[48996], true, "the table keeps the WotLK rank 48996")
    eq(ids[48995], true, "the table keeps 48995")
    eq(ids[27014], true, "the table keeps the TBC rank 27014")
    eq(ids[14266], true, "the table keeps the SoD/Forever rank 14266 (the APL utility lane)")
    check(ids[48996] and ids[2973], "the probe covers both ends of the rank ladder")

    -- The Steady Shot table follows the same discipline: every rank present and the
    -- module resolves it through the shared lookup helper.
    local steady_block = code:match("local%s+steady_shot_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(steady_block) == "string", "the Steady Shot id table is found in the source")
    steady_block = steady_block or ""
    local steady_ids = {}
    for n in steady_block:gmatch("%d+") do steady_ids[tonumber(n)] = true end
    local steady_count = 0
    for _ in pairs(steady_ids) do steady_count = steady_count + 1 end
    eq(steady_count, STEADY_RANKS, "the Steady Shot table holds every rank")
    eq(steady_ids[56641], true, "the table keeps 56641")
    eq(steady_ids[34120], true, "the table keeps the TBC-era 34120")
    eq(steady_ids[49051], true, "the table keeps 49051")
    eq(steady_ids[49052], true, "the table keeps the WotLK top rank 49052")

    -- The Era Aimed Shot table follows the same discipline: the six vanilla ranks,
    -- verified against classicdb.ch (19434 rank 1 through 20904 rank 6). No TBC/Wrath
    -- rank is listed: the guide's Aimed rule and slot are Era-only, so a later rank
    -- would never be read, and an id missing here simply never detects.
    local aimed_block = code:match("local%s+aimed_shot_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(aimed_block) == "string", "the Aimed Shot id table is found in the source")
    aimed_block = aimed_block or ""
    local aimed_ids = {}
    for n in aimed_block:gmatch("%d+") do aimed_ids[tonumber(n)] = true end
    local aimed_count = 0
    for _ in pairs(aimed_ids) do aimed_count = aimed_count + 1 end
    eq(aimed_count, AIMED_RANKS, "the Aimed Shot table holds the six vanilla ranks")
    eq(aimed_ids[19434], true, "the table keeps the rank-1 19434")
    eq(aimed_ids[20900], true, "the table keeps 20900 (rank 2)")
    eq(aimed_ids[20901], true, "the table keeps 20901 (rank 3)")
    eq(aimed_ids[20902], true, "the table keeps 20902 (rank 4)")
    eq(aimed_ids[20903], true, "the table keeps 20903 (rank 5)")
    eq(aimed_ids[20904], true, "the table keeps 20904 (rank 6)")
    check(aimed_ids[3034] ~= true and aimed_ids[14279] ~= true,
        "the table holds no Viper Sting id (3034/14279 are not Aimed ranks)")

    -- The TBC guide tables follow the same discipline: single-id families, so one
    -- numeric id each. A missing id would leave that guide prompt permanently inert.
    for _, entry in ipairs({
        { name = "kill_command_ids", id = 34026 },
        { name = "bestial_wrath_ids", id = 19574 },
        { name = "rapid_fire_ids", id = 3045 },
    }) do
        local entry_block = code:match("local%s+" .. entry.name .. "%s*=%s*get_tab%s*%((.-)%)")
        check(type(entry_block) == "string", "the " .. entry.name .. " table is found in the source")
        entry_block = entry_block or ""
        local entry_ids = {}
        for n in entry_block:gmatch("%d+") do entry_ids[tonumber(n)] = true end
        local entry_count = 0
        for _ in pairs(entry_ids) do entry_count = entry_count + 1 end
        eq(entry_count, 1, "the " .. entry.name .. " table holds its single id")
        eq(entry_ids[entry.id], true, "the " .. entry.name .. " table keeps " .. entry.id)
    end

    -- TBC WeakAura cross-check (docs/hunter-wa.json, wago eEJOoHci, toc 20505,
    -- CLIENT-OBSERVED): the pack's Auto/Multi castbar tracks CB.spellIDs
    -- multiShot {2643, 14288, 14289, 14290, 25294, 27021} with reset on Auto
    -- 75, and its cast tick resolves the weave names
    -- GetSpellInfo(2643/19434/34120). Every one of those ids already lives in
    -- its family table here; the WA set and the sim set (wowsims/tbc-new
    -- Steady 34120, Multi 27021, Arcane 27019) agree, and the APL UTILITY lane
    -- (2026-10-20) added the ranks the SoD/Forever/WotLK APLs cast: the Multi
    -- 49048 and the Arcane 14287 (the SoD APL i=23 and the Forever APL i=12).
    local multi_block = code:match("local%s+multi_shot_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(multi_block) == "string", "the Multi-Shot id table is found in the source")
    multi_block = multi_block or ""
    local multi_ids = {}
    for n in multi_block:gmatch("%d+") do multi_ids[tonumber(n)] = true end
    local multi_count = 0
    for _ in pairs(multi_ids) do multi_count = multi_count + 1 end
    eq(multi_count, 7, "the Multi-Shot table holds seven ranks (the WotLK rank joined)")
    for _, id in ipairs({ 2643, 14288, 14289, 14290, 25294, 27021, 49048 }) do
        eq(multi_ids[id], true, "the Multi-Shot table keeps " .. id)
    end
    -- Re-cut twice. The APL rotation lane (2026-10-20) re-scoped the scan to the
    -- arcane id TABLE itself (the ROTATION TABLE's citation of 14287 is a
    -- documentation id, not a rank-table entry). The APL UTILITY lane then ADDED
    -- 14287 to the table: the SoD and Forever clients carry that rank and their
    -- APLs cast it, so the utility layer's Arcane Shot read needs it. The TBC
    -- sim-optimal 27019 stays in the table beside it.
    local arcane_block = code:match("local%s+arcane_shot_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(arcane_block) == "string", "the Arcane Shot id table is found in the source")
    arcane_block = arcane_block or ""
    check(arcane_block:find("14287", 1, true) ~= nil,
        "the Arcane table keeps the SoD/Forever rank 14287 (the APL utility lane)")
    check(arcane_block:find("27019", 1, true) ~= nil,
        "the Arcane table keeps the sim-optimal 27019")
    check(arcane_block:find("49045", 1, true) ~= nil,
        "the Arcane table keeps the WotLK rank 49045")

    -- Summon Hawk ids are DB2-verified (wowf 1.60.1.71091, census sec 1.1):
    -- the ladder is filled newest-first. Sniper Shot stays deliberately EMPTY
    -- (UNCONFIRMED): an empty table resolves nothing, so that prompt stays
    -- inert until an id confirms in-client - never a guessed id.
    local hawk_block = code:match("local%s+summon_hawk_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(hawk_block) == "string", "the summon_hawk_ids table is found in the source")
    local hawk_ladder = {}
    for n in (hawk_block or ""):gmatch("%d+") do hawk_ladder[#hawk_ladder + 1] = tonumber(n) end
    eq(table.concat(hawk_ladder, ","), "1293527,1293526,1293525,1293241",
        "summon_hawk_ids holds the DB2 rank ladder newest-first")
    local sniper_block = code:match("local%s+sniper_shot_ids%s*=%s*get_tab%s*%((.-)%)")
    check(type(sniper_block) == "string", "the sniper_shot_ids table is found in the source")
    local sniper_count = 0
    for _ in (sniper_block or ""):gmatch("%d+") do sniper_count = sniper_count + 1 end
    eq(sniper_count, 0, "the sniper_shot_ids table holds no id (UNCONFIRMED)")
    check(source:find("DB2-verified on wowf 1.60.1.71091", 1, true) ~= nil,
        "the Summon Hawk table carries its DB2 provenance note")
    check(source:find("MCP-silent (Forever-custom", 1, true) ~= nil,
        "the Summon Hawk table records its MCP-silent status")
    check(source:find("UNCONFIRMED, same rule as Summon Hawk above") ~= nil,
        "the Sniper Shot table carries its UNCONFIRMED provenance note")
end

--=========================================================================================
-- 8) Steady Shot queue detection and the enable_steady_shot_color gate
--=========================================================================================
do
    local sb = build({ GetSpellInfo = queue_spell_info })
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    -- RE-CUT (hunter-tint 2026-10-28, B1): a live main-hand cycle is the tint's context.
    arm_melee_cycle(sb)
    ST.steady_shot_queued = false

    -- Option off (the real default): the raptor probe still runs, but the steady branch
    -- adds no IsCurrentSpell calls, never reads the channel and leaves the flag down.
    local ok, err = pcall(ST.HUNTER.on_current_spell_cast_changed, ST, false)
    check(ok, "the steady probe does not error with the option off (" .. tostring(err) .. ")")
    -- RE-CUT (2026-10-25, operator ruling): Wrath/Titanforge state queries take the
    -- localized NAME, so the raptor family is one name probe - the steady branch still
    -- adds zero.
    eq(sb.is_current_spell_calls, 1, "the option off adds zero Steady Shot probes")
    eq(ST.steady_shot_queued, false, "the option off leaves steady_shot_queued down")
    eq(sb.channel_calls, 0, "the option off never reads the player channel")

    -- Option off with a queued Steady Shot still detects nothing.
    sb.current_spell = "Steady Shot"
    sb.is_current_spell_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.steady_shot_queued, false, "a queued Steady Shot is ignored while the option is off")

    -- Option on, raptor off (the two gates are independent), nothing queued: the
    -- Steady Shot family name is probed once and the flag stays down.
    sb.class_db.enable_steady_shot_color = true
    sb.class_db.enable_raptor_strike_color = false
    sb.current_spell = nil
    sb.is_current_spell_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(sb.is_current_spell_calls, 1, "an empty cast probes the Steady Shot family by NAME")
    eq(ST.steady_shot_queued, false, "an empty cast leaves the steady queue flag down")
    eq(sb.bar_color_calls, 0, "an empty cast does not recolour")

    -- Every rank of the family is detected (all ranks share the family name).
    for _, spell_id in ipairs({ 56641, 34120, 49051, 49052 }) do
        sb.current_spell = QUEUE_NAMES[spell_id]
        ST.steady_shot_queued = false
        ST.HUNTER.on_current_spell_cast_changed(ST, false)
        eq(ST.steady_shot_queued, true, "rank " .. spell_id .. " is detected as a steady queue")
    end

    -- The WotLK top rank queued: the flag goes up and the bar is repainted in the
    -- configured Steady Shot colour.
    sb.current_spell = QUEUE_NAMES[49052]
    sb.bar_color_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.steady_shot_queued, true, "a queued Steady Shot sets steady_shot_queued")
    eq(sb.bar_color_calls, 1, "a queued Steady Shot recolours once")
    eq(sb.last_hand, "mainhand", "queuing Steady Shot recolours the mainhand bar")
    colour_eq(sb.vertex, sb.class_db.steady_shot_color, "a queued Steady Shot paints the SS colour")

    -- Queuing something else clears the flag.
    sb.current_spell = "Bogus Spell"
    ST.steady_shot_queued = true
    sb.bar_color_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.steady_shot_queued, false, "an unrelated queued spell clears steady_shot_queued")
    -- RE-CUT (hunter-tint 2026-10-28, B2): the clear branch repaints in the same path.
    eq(sb.bar_color_calls, 1, "clearing a stale steady queue repaints the fill immediately")

    -- Mainline-code clients surface the queued Steady Shot as a channel instead of
    -- IsCurrentSpell. The channel spell id is the 8th value (no castID).
    sb.current_spell = nil
    sb.channel_spell = 49051
    ST.steady_shot_queued = false
    sb.bar_color_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.steady_shot_queued, true, "a matching player channel sets steady_shot_queued")
    eq(sb.bar_color_calls, 1, "the channel path recolours once")
    colour_eq(sb.vertex, sb.class_db.steady_shot_color, "the channel path paints the SS colour")

    -- A foreign channel id must not match.
    sb.channel_spell = 12345
    sb.channel_name = "Frostbolt"
    ST.steady_shot_queued = false
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.steady_shot_queued, false, "an unrelated channel id leaves the flag down")

    -- R1 id-less channel: a live Steady channel with no numeric id still queues
    -- through the client's localized name (the fixture book resolves the Steady
    -- ranks); a foreign name with an unknown id queues nothing.
    do
        local function steady_book(id)
            if id == 34120 or id == 56641 then
                return "Steady Shot", nil, "icon_" .. id, 1500, 0, 0, id
            end
            return nil
        end
        local tbc = build({ project = 5, GetSpellInfo = steady_book })
        tbc.class_db.enable_steady_shot_color = true
        -- RE-CUT (hunter-tint 2026-10-28, B1): the channel queue rides a live melee cycle.
        arm_melee_cycle(tbc)
        tbc.channel_idless = true
        tbc.ST.steady_shot_queued = false
        tbc.ST.HUNTER.on_current_spell_cast_changed(tbc.ST, false)
        eq(tbc.ST.steady_shot_queued, true, "TBC: an id-less Steady channel queues by name")
        tbc.channel_name = "Frostbolt"
        tbc.ST.steady_shot_queued = false
        tbc.ST.HUNTER.on_current_spell_cast_changed(tbc.ST, false)
        eq(tbc.ST.steady_shot_queued, false, "TBC: a foreign channel name queues nothing")
    end

    -- No live channel (nil payload): no error, flag down.
    sb.channel_spell = nil
    local ok2, err2 = pcall(ST.HUNTER.on_current_spell_cast_changed, ST, false)
    check(ok2, "a nil channel payload does not error (" .. tostring(err2) .. ")")
    eq(ST.steady_shot_queued, false, "a nil channel payload leaves the flag down")

    -- The channel is only consulted when the IsCurrentSpell probe missed.
    sb.current_spell = QUEUE_NAMES[49052]
    sb.channel_spell = 49052
    sb.channel_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(sb.channel_calls, 0, "an IsCurrentSpell hit short-circuits the channel read")
end

--=========================================================================================
-- 9) The Steady Shot spellcast clears and combat exit
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    ST.steady_shot_queued = true
    sb.vertex = nil

    local ok, err = pcall(ST.HUNTER.on_spellcast_succeeded, ST, "target", nil, 49052)
    check(ok, "a landed Steady Shot does not error (" .. tostring(err) .. ")")
    eq(ST.steady_shot_queued, false, "a landed Steady Shot clears steady_shot_queued")
    eq(sb.bar_color_calls, 1, "a landed Steady Shot recolours once")
    eq(sb.last_hand, "mainhand", "the steady recolour targets the mainhand bar")
    eq(sb.set_vertex_calls, 0, "clearing the steady queue hands the bar back to the default colour")

    -- Any rank clears on both the landed and the failed-quiet path.
    for _, spell_id in ipairs({ 56641, 34120, 49051, 49052 }) do
        ST.steady_shot_queued = true
        sb.bar_color_calls = 0
        ST.HUNTER.on_spellcast_succeeded(ST, "target", nil, spell_id)
        eq(ST.steady_shot_queued, false, "rank " .. spell_id .. " clears the steady queue on success")
        eq(sb.bar_color_calls, 1, "rank " .. spell_id .. " recolours once on success")

        ST.steady_shot_queued = true
        sb.bar_color_calls = 0
        ST.HUNTER.on_spellcast_failed_quiet(ST, "target", nil, spell_id)
        eq(ST.steady_shot_queued, false, "rank " .. spell_id .. " clears the steady queue on failure")
        eq(sb.bar_color_calls, 1, "rank " .. spell_id .. " recolours once on failure")
    end

    -- A foreign id must change neither flag.
    ST.steady_shot_queued = true
    ST.raptor_strike_queued = true
    sb.bar_color_calls = 0
    sb.vertex = nil
    ST.HUNTER.on_spellcast_succeeded(ST, "target", "cast-9", 12345)
    eq(ST.steady_shot_queued, true, "an unrelated spell id leaves steady_shot_queued alone")
    eq(ST.raptor_strike_queued, true, "an unrelated spell id leaves raptor_strike_queued alone")
    eq(sb.bar_color_calls, 0, "an unrelated spell id does not recolour")
    eq(sb.vertex, nil, "an unrelated spell id does not touch the vertex colour")

    ST.HUNTER.on_spellcast_failed_quiet(ST, "target", nil, 12345)
    eq(ST.steady_shot_queued, true, "an unrelated failed spell id leaves the steady flag alone")

    -- A raptor id must not clear the steady flag, and vice versa.
    ST.HUNTER.on_spellcast_succeeded(ST, "target", nil, 48996)
    eq(ST.raptor_strike_queued, false, "the raptor path still clears raptor_strike_queued")
    eq(ST.steady_shot_queued, true, "the raptor path leaves steady_shot_queued alone")

    ST.raptor_strike_queued = true
    ST.steady_shot_queued = true
    ST.HUNTER.on_spellcast_succeeded(ST, "target", nil, 56641)
    eq(ST.steady_shot_queued, false, "the steady path clears steady_shot_queued")
    eq(ST.raptor_strike_queued, true, "the steady path leaves raptor_strike_queued alone")

    -- A nil spell id (interrupted cast with no id) must be ignored, not crash.
    ST.steady_shot_queued = true
    local ok2, err2 = pcall(ST.HUNTER.on_spellcast_failed_quiet, ST, "target", nil, nil)
    check(ok2, "a nil spell id does not error on the steady path (" .. tostring(err2) .. ")")
    eq(ST.steady_shot_queued, true, "a nil spell id leaves the steady flag alone")

    -- Combat exit wipes the steady queue and repaints the fill in the same path.
    sb.bar_color_calls = 0
    local ok3, err3 = pcall(ST.HUNTER.on_combat_exit, ST)
    check(ok3, "on_combat_exit does not error with a queued Steady Shot (" .. tostring(err3) .. ")")
    eq(ST.steady_shot_queued, false, "combat exit clears steady_shot_queued")
    -- RE-CUT (hunter-tint 2026-10-28, B2): combat exit repaints.
    eq(sb.bar_color_calls, 1, "combat exit repaints the main-hand fill")
end

--=========================================================================================
-- 10) The Steady Shot colour matrix
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    sb.class_db.enable_raptor_strike_color = false
    sb.class_db.enable_steady_shot_color = true
    -- RE-CUT (hunter-tint 2026-10-28, B1): a live main-hand cycle is the tint's context.
    arm_melee_cycle(sb)

    -- Offhand is never a class override.
    ST.steady_shot_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "offhand"), false, "the offhand bar returns false for a queued Steady Shot")

    -- Queued and enabled -> the configured Steady Shot colour.
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "a queued Steady Shot claims the bar colour")
    colour_eq(sb.vertex, sb.class_db.steady_shot_color, "a queued Steady Shot paints the SS colour")

    -- Idle -> hand the bar back to the default behaviour.
    ST.steady_shot_queued = false
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "an idle hunter returns false (default colour)")
    eq(sb.set_vertex_calls, 1, "the idle case does not paint a vertex colour")

    -- A nil flag (post_init never ran) is idle, not a queue.
    ST.steady_shot_queued = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "a nil steady flag is treated as idle")

    -- Option off -> the queued ability is not a colour override at all.
    ST.steady_shot_queued = true
    sb.class_db.enable_steady_shot_color = false
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false, "a disabled Steady Shot colour returns false")
    eq(sb.set_vertex_calls, 1, "the disabled steady case does not paint a vertex colour")

    -- With both queued and both enabled the raptor branch still wins (branch order).
    sb.class_db.enable_raptor_strike_color = true
    sb.class_db.enable_steady_shot_color = true
    ST.raptor_strike_queued = true
    ST.steady_shot_queued = true
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "the raptor branch claims the bar first")
    colour_eq(sb.vertex, sb.class_db.raptor_strike_color, "the raptor colour wins over the steady colour")
end

--=========================================================================================
-- 10c) hunter-tint (2026-10-28): the queue tint is a MELEE-cycle read
--=========================================================================================
-- Operator report on 2.1.3 (TBC Anniversary, family TBC): "why is mh changing colors
-- for hunter when using ranged" / "the only thing the bar does is change color when im
-- using ranged". The flags are set by the current-spell probe and cleared by several
-- paths that used to drop the flag WITHOUT repainting, so the last tint could survive
-- into a ranged stretch.
--   B1: the tint may only apply while a live main-hand melee cycle exists.
--   B2: every clear path repaints in the same path (swing consumed / combat exit /
--       target change / the current-spell clear branch).
--   B4: nothing here may read self.ranged - a live ranged cycle must not keep the tint.
do
    -- B1: a queued tint with a live RANGED cycle but no main-hand cycle never paints.
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    ST.in_combat = true
    ST.ranged = { start = 10, speed = 2.8, ends_at = 12.8, is_full = false }
    ST.in_ranged_range = true
    ST.raptor_strike_queued = true
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false,
        "B1: a queued tint with no main-hand cycle claims no colour (ranged play)")
    eq(sb.set_vertex_calls, 0,
        "B1: the main-hand fill is never recoloured during ranged play")

    -- B1: the same flag with a live main-hand cycle DOES paint (the control).
    arm_melee_cycle(sb)
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true,
        "B1 control: a live main-hand cycle lets the queued tint paint")
    colour_eq(sb.vertex, sb.class_db.raptor_strike_color,
        "B1 control: the Raptor colour is applied in melee")

    -- B1: every non-live shape is refused: out of combat, a full/idle bar, an expired
    -- cycle, a dead engine. (The live-cycle gate is a conjunction of all of them.)
    for _, shape in ipairs({
        { label = "out of combat", set = function() ST.in_combat = false end },
        { label = "a full bar", set = function() ST.mainhand.is_full = true end },
        { label = "an expired cycle", set = function() sb.clock = ST.mainhand.ends_at + 0.01 end },
        { label = "a dead engine", set = function() ST.mainhand.engine_dead = true end },
    }) do
        arm_melee_cycle(sb)
        ST.raptor_strike_queued = true
        sb.set_vertex_calls = 0
        shape.set()
        eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false,
            "B1: " .. shape.label .. " claims no colour")
        eq(sb.set_vertex_calls, 0, "B1: " .. shape.label .. " paints nothing")
    end

    -- B2 (swing consumed): a new main-hand cycle `start` is a new swing, which consumes
    -- the queued next-attack - the fill goes back to the default in that same call.
    arm_melee_cycle(sb)
    ST.raptor_strike_queued = true
    sb.set_vertex_calls = 0
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "B2: the tint paints on the current swing")
    ST.mainhand.start = ST.mainhand.start + 2.6
    ST.mainhand.ends_at = ST.mainhand.ends_at + 2.6
    sb.vertex = nil
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), false,
        "B2: the swing that consumes the queue restores the default fill")
    eq(ST.raptor_strike_queued, false, "B2: the consumed queue flag is dropped")
    eq(sb.set_vertex_calls, 1,
        "B2: the consuming swing paints nothing itself (bars.lua draws the default)")

    -- B2 (the current-spell clear branch): dropping a live queue repaints immediately.
    arm_melee_cycle(sb)
    ST.HUNTER.set_bar_color(ST, "mainhand") -- record this cycle's start (no queue yet)
    ST.raptor_strike_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true,
        "B2: the queue paints on the recorded live swing")
    sb.current_spell = nil
    sb.bar_color_calls = 0
    ST.HUNTER.on_current_spell_cast_changed(ST, false)
    eq(ST.raptor_strike_queued, false, "B2: the current-spell clear drops the flag")
    eq(sb.bar_color_calls, 1, "B2: the current-spell clear repaints the main-hand fill")

    -- B2 (combat exit): the fill is repainted with the flags dropped.
    arm_melee_cycle(sb)
    ST.HUNTER.set_bar_color(ST, "mainhand") -- record this cycle's start (no queue yet)
    ST.raptor_strike_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "B2: the queue paints before combat exit")
    sb.bar_color_calls = 0
    ST.HUNTER.on_combat_exit(ST)
    eq(sb.bar_color_calls, 1, "B2: combat exit repaints the main-hand fill")

    -- B2 (target change): the maintenance tick clears a tint painted against the old
    -- target, even though the melee cycle is still live.
    local tb = build({ unit_guid = "target-a" })
    local TST = tb.ST
    TST.interfaces_are_initialised = true
    arm_melee_cycle(tb)
    TST.raptor_strike_queued = true
    eq(TST.HUNTER.set_bar_color(TST, "mainhand"), true,
        "B2: the tint paints against the live target")
    tb.target_guid = "target-b"
    tb.bar_color_calls = 0
    TST.HUNTER.on_bar_update(TST, "ranged")
    eq(TST.raptor_strike_queued, false, "B2: a target change drops the queue flag")
    eq(tb.bar_color_calls, 1,
        "B2: a target change repaints from the RANGED tick (the main-hand bar may be hidden)")

    -- B1 (cycle gone): the maintenance tick clears a tint whose cycle ended, and does
    -- nothing while the cycle is live.
    local mb = build()
    local MST = mb.ST
    MST.interfaces_are_initialised = true
    arm_melee_cycle(mb)
    MST.raptor_strike_queued = true
    mb.bar_color_calls = 0
    MST.HUNTER.on_bar_update(MST, "ranged")
    eq(MST.raptor_strike_queued, true,
        "B1: a live cycle keeps the queued tint across a tick")
    eq(mb.bar_color_calls, 0, "B1: a live cycle does not repaint")
    MST.mainhand.is_full = true
    MST.HUNTER.on_bar_update(MST, "ranged")
    eq(MST.raptor_strike_queued, false, "B1: the tick clears the flag when the cycle is gone")
    eq(mb.bar_color_calls, 1, "B1: the tick repaints the fill when the cycle is gone")

    -- B4: a LIVE ranged cycle must not keep a main-hand tint alive (nothing reads it).
    local rb = build()
    local RST = rb.ST
    RST.interfaces_are_initialised = true
    arm_melee_cycle(rb)
    RST.ranged = { start = rb.clock, speed = 2.8, ends_at = rb.clock + 2.8, is_full = false }
    RST.in_ranged_range = true
    RST.raptor_strike_queued = true
    RST.mainhand.is_full = true
    rb.bar_color_calls = 0
    RST.HUNTER.on_bar_update(RST, "mainhand")
    eq(RST.raptor_strike_queued, false,
        "B4: a live ranged cycle does not keep the main-hand tint alive")
    eq(rb.bar_color_calls, 1, "B4: the ranged state is not consulted; the fill repaints")

    -- B3: this lane does not flip a shipped default - the two tint keys keep their
    -- shipped values (raptor ON, steady OFF); a change is an operator decision.
    local pf = assert(io.open(ROOT .. "config_presets.lua", "r"))
    local presets = pf:read("*a")
    pf:close()
    check(presets:find("enable_raptor_strike_color = true", 1, true) ~= nil,
        "B3: the shipped Raptor tint default is still ON")
    check(presets:find("enable_steady_shot_color = false", 1, true) ~= nil,
        "B3: the shipped Steady tint default is still OFF")

    -- B4 (structural): the new gate, the tint painter and the maintenance read the
    -- main-hand cycle and the target only - never self.ranged.
    local hf = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
    local hsource = hf:read("*a")
    hf:close()
    for _, entry in ipairs({
        { label = "the live-cycle gate",
          body = hsource:match("local function hunter_mainhand_cycle_live%(self%)(.-)\nend") },
        { label = "set_bar_color",
          body = hsource:match("function ST%.HUNTER%.set_bar_color%(self, hand%)(.-)\nend") },
        { label = "maintain_queue_tint",
          body = hsource:match("function ST%.HUNTER%.maintain_queue_tint%(self%)(.-)\nend") },
    }) do
        check(type(entry.body) == "string", "B4: " .. entry.label .. " is found in the source")
        check(type(entry.body) == "string"
            and entry.body:find("self.ranged", 1, true) == nil,
            "B4: " .. entry.label .. " never reads self.ranged")
    end
end

--=========================================================================================
-- 10b) TBC name-resolution vs Era id-resolution (operator client fact)
--=========================================================================================
-- TBC Anniversary spell-state queries take NAMES, never bare ids; Classic Era
-- takes ids. spell_token()/queue_tokens() (classes/hunter.lua) implement the
-- split; the WA pack (docs/hunter-wa.json) proves the id->name leg with
-- GetSpellInfo(75/2973/2974/2643/19434/34120/34026/19574/3045/23989/34074).
do
    local TBC_SPELLS = {
        [75] = { "Auto Shot", 0 },
        [2973] = { "Raptor Strike", 0 },
        [2974] = { "Wing Clip", 0 },
        [2643] = { "Multi-Shot", 500 },
        [27021] = { "Multi-Shot", 500 },
        [19434] = { "Aimed Shot", 3000 },
        [20904] = { "Aimed Shot", 3000 },
        [34120] = { "Steady Shot", 1500 },
        [56641] = { "Steady Shot", 1500 },
        [34026] = { "Kill Command", 0 },
        [19574] = { "Bestial Wrath", 0 },
        [3045] = { "Rapid Fire", 0 },
        [23989] = { "Readiness", 0 },
        [34074] = { "Aspect of the Viper", 0 },
    }
    local function tbc_spell_info(id)
        local entry = TBC_SPELLS[id]
        if entry then
            return entry[1], nil, "icon_" .. id, entry[2], 0, 0, id
        end
        return nil
    end
    -- The same client asked by NAME: a real classic client answers the localized name
    -- its own id form hands back (the TBC/Wrath state-query form). The old fixture
    -- answered ids only, which is why the removed id fallback used to carry the
    -- name-family walk; a client that cannot answer its own name does not exist.
    local TBC_BY_NAME = {}
    for id, entry in pairs(TBC_SPELLS) do
        TBC_BY_NAME[entry[1]] = id
    end
    local function tbc_spell_lookup(query)
        if type(query) == "string" then
            query = TBC_BY_NAME[query]
        end
        return tbc_spell_info(query)
    end
    local function token_types(tokens)
        local strings, numbers = 0, 0
        for _, token in ipairs(tokens) do
            if type(token) == "string" then
                strings = strings + 1
            elseif type(token) == "number" then
                numbers = numbers + 1
            end
        end
        return strings, numbers
    end

    -- Queue probes: TBC reads one distinct family name (ten Raptor ranks share
    -- one read); Era reads every rank id.
    do
        local tbc = build({ project = 5, GetSpellInfo = tbc_spell_lookup,
            current_spell = "Raptor Strike" })
        tbc.ST.interfaces_are_initialised = true
        local ok, err = pcall(tbc.ST.HUNTER.on_current_spell_cast_changed, tbc.ST, false)
        check(ok, "the TBC name probe does not error (" .. tostring(err) .. ")")
        eq(tbc.ST.raptor_strike_queued, true, "TBC: the family name detects the queue")
        eq(tbc.is_current_spell_calls, 1, "TBC: ten Raptor ranks share one name read")
        local strings, numbers = token_types(tbc.is_current_spell_tokens)
        eq(numbers, 0, "TBC: no bare id reaches IsCurrentSpell")
        check(strings > 0, "TBC: the probe ran by name")
    end
    do
        -- Unknown spell data hides: no name, no probe, no crash.
        local cold = build({ project = 5, current_spell = "Raptor Strike" })
        cold.ST.interfaces_are_initialised = true
        local ok, err = pcall(cold.ST.HUNTER.on_current_spell_cast_changed, cold.ST, false)
        check(ok, "a cold TBC spell cache does not error (" .. tostring(err) .. ")")
        eq(cold.ST.raptor_strike_queued, false, "TBC: unknown names never queue")
        -- HU-34: a cold name now probes the rank ids, so the queue is still
        -- detectable when the client's spell data has not answered yet.
        eq(cold.is_current_spell_calls, 11,
            "TBC: a cold name spends one probe per rank id (id fallback)")
        local cold_strings, cold_numbers = token_types(cold.is_current_spell_tokens)
        eq(cold_strings, 0, "TBC: a cold cache sends no name token")
        eq(cold_numbers, 11, "TBC: a cold cache sends the rank ids")
    end
    do
        -- Era control: the same fixture by id (the default spell data answers
        -- nothing, so the id path needs no names at all). The loop returns on
        -- the first match, so only the recorded tokens' types are asserted.
        local era = build({ project = 2, current_spell = 2973 })
        era.ST.interfaces_are_initialised = true
        local ok, err = pcall(era.ST.HUNTER.on_current_spell_cast_changed, era.ST, false)
        check(ok, "the Era id probe does not error (" .. tostring(err) .. ")")
        eq(era.ST.raptor_strike_queued, true, "Era: the rank id detects the queue")
        local strings, numbers = token_types(era.is_current_spell_tokens)
        eq(strings, 0, "Era: only bare ids reach IsCurrentSpell")
        check(numbers > 0, "Era: the probe ran by id")
    end
    do
        -- Era probes every rank id when nothing matches (no early return).
        local sweep = build({ project = 2 })
        sweep.ST.interfaces_are_initialised = true
        pcall(sweep.ST.HUNTER.on_current_spell_cast_changed, sweep.ST, false)
        eq(sweep.is_current_spell_calls, 11, "Era: every Raptor rank id is probed")
    end

    -- Viper knowledge: TBC asks for the name, Era for the id.
    do
        local tbc = build({ project = 5, GetSpellInfo = tbc_spell_lookup,
            known_spells = { ["Aspect of the Viper"] = true } })
        eq(tbc.ST.HUNTER.is_viper_known(), true, "TBC: the Viper name reads known")
        local strings, numbers = token_types(tbc.is_spell_known_tokens)
        eq(numbers, 0, "TBC: no bare id reaches IsSpellKnown")
        check(strings > 0, "TBC: the knowledge probe ran by name")
        local era = build({ project = 2, known_spells = { [34074] = true } })
        eq(era.ST.HUNTER.is_viper_known(), true, "Era: the TBC Viper id reads known")
        local _, enumbers = token_types(era.is_spell_known_tokens)
        check(enumbers > 0, "Era: the knowledge probe ran by id")
    end

    -- Auto Shot sync + repeat: the cooldown read is name-based on TBC / id on Era; the
    -- auto-repeat probe is ALWAYS the numeric id (A-4, 2026-11-06: the client's own
    -- IsAutoRepeatSpell form - compat's name->id fallback only fires for numeric tokens).
    do
        local cd_tokens, repeat_tokens = {}, {}
        local tbc = build({ project = 5, GetSpellInfo = tbc_spell_lookup,
            GetSpellCooldown = function(spell)
                cd_tokens[#cd_tokens + 1] = spell
                return 0, 0, 0, 0
            end,
            IsAutoRepeatSpell = function(spell)
                repeat_tokens[#repeat_tokens + 1] = spell
                return true
            end })
        tbc.ST.ranged = { start = 90, speed = 3.0 }
        tbc.ST.HUNTER.on_cooldown_update(tbc.ST)
        eq(#cd_tokens, 1, "TBC: the Auto sync spends one cooldown read")
        eq(cd_tokens[1], "Auto Shot", "TBC: the Auto sync reads by name")
        eq(#repeat_tokens, 1, "A-4: the cooldown path probes auto-repeat once")
        eq(repeat_tokens[1], 75, "A-4: the repeat probe always uses the numeric id")
        eq(tbc.ST.ranged.auto_repeat_active, true,
            "TBC: the repeat reading lands from the cooldown path")
        tbc.ST.HUNTER.on_autorrepeat_event(tbc.ST, false)
        eq(#repeat_tokens, 2, "TBC: the autorrepeat event probes once more")
        eq(repeat_tokens[2], 75, "A-4: the autorrepeat probe uses the numeric id too")
        local era_cd, era_repeat = {}, {}
        local era = build({ project = 2,
            GetSpellCooldown = function(spell)
                era_cd[#era_cd + 1] = spell
                return 0, 0, 0, 0
            end,
            IsAutoRepeatSpell = function(spell)
                era_repeat[#era_repeat + 1] = spell
                return true
            end })
        era.ST.ranged = { start = 90, speed = 3.0 }
        era.ST.HUNTER.on_cooldown_update(era.ST)
        eq(era_cd[1], 75, "Era: the Auto sync reads by id")
        eq(era_repeat[1], 75, "Era: the cooldown path probes the numeric repeat id")
        era.ST.HUNTER.on_autorrepeat_event(era.ST, false)
        eq(#era_repeat, 2, "Era: the autorrepeat event probes once more")
        eq(era_repeat[2], 75, "Era: the autorrepeat probe reads the numeric id")
    end

    -- Gather cooldown + range reads: TBC by name, Era by id.
    do
        local cd_tokens, range_tokens = {}, {}
        local tbc = build({ project = 5, GetSpellInfo = tbc_spell_lookup,
            known_spells = { [34026] = true, ["Kill Command"] = true },
            GetSpellCooldown = function(spell)
                cd_tokens[#cd_tokens + 1] = spell
                return 0, 0, 0, 0
            end,
            IsSpellInRange = function(spell)
                range_tokens[#range_tokens + 1] = spell
                return 1
            end })
        tbc.ST.HUNTER.post_init(tbc.ST)
        local gathered = tbc.ST.HUNTER.gather_guide_inputs(tbc.ST, {})
        eq(#cd_tokens, 5, "TBC: one cooldown read per prompt (steady/kc/bw/rf/multi)")
        local strings, numbers = token_types(cd_tokens)
        eq(numbers, 0, "TBC: no bare id reaches GetSpellCooldown")
        eq(strings, 5, "TBC: every cooldown read is by name")
        local want = { ["Steady Shot"] = true, ["Kill Command"] = true,
            ["Bestial Wrath"] = true, ["Rapid Fire"] = true, ["Multi-Shot"] = true }
        local covered = true
        for _, token in ipairs(cd_tokens) do
            if not want[token] then
                covered = false
            end
        end
        check(covered, "TBC: the cooldown reads cover the five TBC prompts by name")
        eq(#range_tokens, 1, "TBC: the range probe runs once per gather")
        eq(range_tokens[1], "Steady Shot", "TBC: the range probe reads by name")
        eq(gathered.target_in_range, 1, "TBC: the named range reading lands")
        eq(gathered.kc_known, true, "TBC: Kill Command still resolves")
        local era_cd, era_range = {}, {}
        local era = build({ project = 2,
            GetSpellCooldown = function(spell)
                era_cd[#era_cd + 1] = spell
                return 0, 0, 0, 0
            end,
            IsSpellInRange = function(spell)
                era_range[#era_range + 1] = spell
                return 1
            end })
        era.ST.HUNTER.post_init(era.ST)
        local egathered = era.ST.HUNTER.gather_guide_inputs(era.ST, {})
        local _, enumbers = token_types(era_cd)
        check(enumbers > 0, "Era: cooldown reads stay by id")
        eq(#era_range, 1, "Era: the range probe runs once per gather")
        eq(era_range[1], 56641, "Era: the range probe reads the steady rank id")
        eq(egathered.target_in_range, 1, "Era: the id range reading lands")
    end

    -- R1 name-carrying payloads (TBC: the name rides the guid slot when the id
    -- is absent): the landed shot and the quiet failure clear their queue tint
    -- by name. Id-carrying payloads pin the same clears by id above.
    do
        local tbc = build({ project = 5, GetSpellInfo = tbc_spell_lookup })
        local sb, T = tbc, tbc.ST
        T.steady_shot_queued = true
        T.raptor_strike_queued = true
        sb.bar_color_calls = 0
        T.HUNTER.on_spellcast_succeeded(T, "player", "Steady Shot", nil)
        eq(T.steady_shot_queued, false,
            "TBC: a name-carrying Steady success clears the steady tint")
        eq(T.raptor_strike_queued, true,
            "TBC: a Steady success leaves the Raptor tint alone")
        eq(sb.bar_color_calls, 1, "TBC: the name clear recolours once")
        T.HUNTER.on_spellcast_failed_quiet(T, "player", "Raptor Strike", nil)
        eq(T.raptor_strike_queued, false,
            "TBC: a name-carrying quiet Raptor failure clears the raptor tint")
        eq(T.steady_shot_queued, false,
            "TBC: a Raptor failure leaves the steady tint down")
        -- A foreign name must change nothing.
        T.steady_shot_queued = true
        sb.bar_color_calls = 0
        T.HUNTER.on_spellcast_succeeded(T, "player", "Scare Beast", nil)
        eq(T.steady_shot_queued, true,
            "TBC: an unrelated name leaves the steady tint alone")
        eq(sb.bar_color_calls, 0, "TBC: an unrelated name triggers no recolour")
    end
end

--=========================================================================================
-- 11) Config and options wiring: inert by default, widgets present
--=========================================================================================
do
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end

    -- config_presets.lua: the HUNTER defaults block carries the new keys, and the
    -- enable flag ships false so the feature is inert until the owner opts in.
    local presets = read("config_presets.lua")
    local hunter_defaults = presets:match("ST%.HUNTER%.defaults%s*=%s*%{(.-)ST%.MAGE%.defaults")
    check(hunter_defaults ~= nil, "the HUNTER defaults block is found in config_presets.lua")
    hunter_defaults = hunter_defaults or ""
    check(hunter_defaults:find("enable_steady_shot_color%s*=%s*false") ~= nil,
        "enable_steady_shot_color ships false (inert by default)")
    local sr, sg, sbl = hunter_defaults:match(
        "steady_shot_color%s*=%s*{%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)%s*,%s*[%d%.]+%s*}")
    check(sr ~= nil and sg ~= nil and sbl ~= nil,
        "steady_shot_color is a 0-255 colour table in the HUNTER defaults")
    local rr, rg, rb = hunter_defaults:match(
        "raptor_strike_color%s*=%s*{%s*(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
    check(not (sr == rr and sg == rg and sbl == rb),
        "the Steady Shot colour is distinct from the Raptor Strike colour")

    -- option_tables.lua: the toggle and picker mirror the raptor widgets, with the
    -- orders continuing the section's numbering (2.x after the raptor 1.x group).
    local options = read("option_tables.lua")
    local hunter_opts = options:match(
        "function ST%.class_opts_funcs%.HUNTER%((.-)function ST%.class_opts_funcs%.")
    check(hunter_opts ~= nil, "the HUNTER options function is found in option_tables.lua")
    hunter_opts = hunter_opts or ""
    local toggle = hunter_opts:match("enable_steady_shot_color%s*=%s*{(.-)}")
    check(toggle ~= nil and toggle:find("type%s*=%s*\"toggle\"") ~= nil,
        "the steady option is a toggle")
    local picker = hunter_opts:match("%ssteady_shot_color%s*=%s*{(.-)}")
    check(picker ~= nil and picker:find("type%s*=%s*\"color\"") ~= nil,
        "the steady colour is a colour picker")
    check(picker ~= nil and picker:find("get%s*=%s*\"color_getter\"") ~= nil
        and picker:find("set%s*=%s*\"color_setter\"") ~= nil,
        "the steady colour uses the class colour get/set pair")
    local order = toggle and toggle:match("order%s*=%s*([%d%.]+)")
    check(order ~= nil and tonumber(order) >= 2,
        "the steady widgets continue the section's numbering")
end

--=========================================================================================
-- 12) hunter_ui hook wiring: post_init creates, on_bar_update dispatches
--=========================================================================================
do
    local calls = { init = 0, hands = {} }
    local hunter_ui = {
        init = function() calls.init = calls.init + 1 end,
        on_bar_update = function(_, hand) calls.hands[#calls.hands + 1] = hand end,
    }
    local sb = build({ st_extras = { hunter_ui = hunter_ui } })
    local ST = sb.ST

    eq(calls.init, 0, "hunter_ui.init is not called before post_init")
    local ok, err = pcall(ST.HUNTER.post_init, ST)
    check(ok, "post_init with hunter_ui present does not error (" .. tostring(err) .. ")")
    eq(calls.init, 1, "post_init drives st.hunter_ui.init once")

    local ok2, err2 = pcall(ST.HUNTER.on_bar_update, ST, "ranged")
    local ok3, err3 = pcall(ST.HUNTER.on_bar_update, ST, "mainhand")
    local ok4, err4 = pcall(ST.HUNTER.on_bar_update, ST, "offhand")
    check(ok2 and ok3 and ok4, "the per-frame hook dispatches without error ("
        .. tostring(err2 or err3 or err4) .. ")")
    eq(#calls.hands, 2, "only the ranged and mainhand ticks dispatch into hunter_ui")
    eq(calls.hands[1], "ranged", "the ranged tick dispatches first")
    eq(calls.hands[2], "mainhand", "the mainhand tick follows")

    -- Without st.hunter_ui the whole wiring stays inert (a flavor without hunter_ui).
    local plain = build()
    local ok5, err5 = pcall(plain.ST.HUNTER.post_init, plain.ST)
    local ok6, err6 = pcall(plain.ST.HUNTER.on_bar_update, plain.ST, "ranged")
    check(ok5 and ok6, "post_init and on_bar_update stay no-ops without st.hunter_ui ("
        .. tostring(err5 or err6) .. ")")
end

--=========================================================================================
-- 13) get_cast_grace: Multi-Shot carries no steady-shot grace
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    local hw = sb.st.hunter_window
    eq(ST.HUNTER.get_cast_grace(ST, 2643, nil), hw.MULTI_SHOT_GRACE,
        "Multi-Shot rank 1 (2643) reads the 0 grace")
    eq(ST.HUNTER.get_cast_grace(ST, 27021, nil), hw.MULTI_SHOT_GRACE,
        "the TBC top rank (27021) reads the 0 grace")
    eq(ST.HUNTER.get_cast_grace(ST, nil, "Multi-Shot"), hw.MULTI_SHOT_GRACE,
        "the localized Multi-Shot name reads the 0 grace")
    eq(ST.HUNTER.get_cast_grace(ST, 34120, "Steady Shot"), hw.STEADY_SHOT_GRACE,
        "Steady Shot reads the steady-shot grace")
    eq(ST.HUNTER.get_cast_grace(ST, 19434, "Aimed Shot"), hw.STEADY_SHOT_GRACE,
        "Aimed Shot reads the steady-shot grace (not a Multi-Shot rank: no 0 grace)")
    eq(ST.HUNTER.get_cast_grace(ST, 20904, nil), hw.STEADY_SHOT_GRACE,
        "the Aimed top rank reads the steady-shot grace by id alone")
    eq(ST.HUNTER.get_cast_grace(ST, 12345, "Aimed Shot"), hw.STEADY_SHOT_GRACE,
        "an unknown cast reads the steady-shot grace")
    eq(ST.HUNTER.get_cast_grace(ST, nil, nil), hw.STEADY_SHOT_GRACE,
        "no cast info at all reads the steady-shot grace")
    eq(ST.HUNTER.get_cast_grace(ST, nil, "Sniper Shot"), hw.STEADY_SHOT_GRACE,
        "the future Sniper Shot cast reads the steady-shot grace (not a Multi rank)")
    eq(ST.HUNTER.get_cast_grace(ST, nil, "Summon Hawk"), hw.STEADY_SHOT_GRACE,
        "the future Summon Hawk cast reads the steady-shot grace (unknown id)")
    eq(hw.MULTI_SHOT_GRACE, 0, "the multi-shot grace is 0")
    eq(hw.STEADY_SHOT_GRACE, 0.5, "the steady-shot grace is 0.5")
end

--=========================================================================================
-- 13b) Feign Death ranged-state clear and the Readiness Rapid Fire refresh
--=========================================================================================
do
    local refresh_calls = 0
    local sb = build({ st_extras = { hunter_ui = {
        force_rapid_fire_refresh = function() refresh_calls = refresh_calls + 1 end,
    } } })
    local ST = sb.ST

    -- Feign Death (5384): the class-owned ranged display state is cleared; the
    -- engine-owned fields are never touched (bars.lua's OnUpdate runs over them).
    ST.ranged = {
        auto_repeat_active = true,
        hidden_window_start = 1.5,
        hidden_window_duration = 0.55,
        synced_duration = 2.4,
        last_restart_at = 5,
        start = 1.0, speed = 2.4, ends_at = 3.4,
    }
    ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 5384)
    eq(ST.ranged.auto_repeat_active, false, "FD: the auto-repeat reading drops")
    eq(ST.ranged.hidden_window_start, nil, "FD: the cached hidden window is dropped")
    eq(ST.ranged.hidden_window_duration, nil, "FD: the cached window width is dropped")
    eq(ST.ranged.synced_duration, nil, "FD: the synced cycle length is dropped")
    eq(ST.ranged.last_restart_at, nil, "FD: the restart dedupe stamp is dropped")
    eq(ST.ranged.start, 1.0, "FD: the engine-owned anchor is never touched")
    eq(ST.ranged.speed, 2.4, "FD: the engine-owned speed is never touched")
    eq(ST.ranged.ends_at, 3.4, "FD: the engine-owned ends_at is never touched")

    -- Unrelated casts leave the ranged state alone.
    ST.ranged.hidden_window_start = 1.5
    ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 34120)
    eq(ST.ranged.hidden_window_start, 1.5, "a Steady Shot cast never clears the window")
    -- A nil ranged state is a safe no-op (pre-init).
    local plain = build()
    local ok, err = pcall(plain.ST.HUNTER.on_spellcast_succeeded, plain.ST, "player", nil, 5384)
    check(ok, "FD without a ranged state does not error (" .. tostring(err) .. ")")

    -- Readiness (23989) forces the Rapid Fire refresh through hunter_ui.
    eq(refresh_calls, 0, "Readiness: no refresh before the cast")
    ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 23989)
    eq(refresh_calls, 1, "Readiness: the cast forces the Rapid Fire refresh")
    ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 3045)
    eq(refresh_calls, 1, "an unrelated cast never forces the refresh")
    -- A flavor without hunter_ui stays inert.
    local no_ui = build()
    local ok2, err2 = pcall(no_ui.ST.HUNTER.on_spellcast_succeeded, no_ui.ST, "player", nil, 23989)
    check(ok2, "Readiness without hunter_ui does not error (" .. tostring(err2) .. ")")

    -- R1 name-carrying payloads (the name rides the guid slot when the id is
    -- absent): a TBC Feign Death by name clears the same display state, and a
    -- TBC Readiness by name forces the same refresh. The fixture book resolves
    -- both names, so these legs pin the live-resolution path (the English
    -- fallback path is pinned on the WRATH build below). A foreign name changes
    -- nothing.
    do
        local function tbc_book(id)
            if id == 5384 then
                return "Feign Death", nil, "icon_5384", 0, 0, 0, id
            end
            if id == 23989 then
                return "Readiness", nil, "icon_23989", 0, 0, 0, id
            end
            return nil
        end
        local tbc = build({ project = 5, GetSpellInfo = tbc_book, st_extras = { hunter_ui = {
            force_rapid_fire_refresh = function() refresh_calls = refresh_calls + 1 end,
        } } })
        local T = tbc.ST
        T.ranged = {
            auto_repeat_active = true,
            hidden_window_start = 1.5,
            hidden_window_duration = 0.55,
            synced_duration = 2.4,
            last_restart_at = 5,
            start = 1.0, speed = 2.4, ends_at = 3.4,
        }
        T.HUNTER.on_spellcast_succeeded(T, "player", "Feign Death", nil)
        eq(T.ranged.auto_repeat_active, false, "TBC: a name-carrying FD drops auto-repeat")
        eq(T.ranged.hidden_window_start, nil, "TBC: a name-carrying FD drops the window")
        eq(T.ranged.start, 1.0, "TBC: a name-carrying FD never touches the engine anchor")
        local before = refresh_calls
        T.HUNTER.on_spellcast_succeeded(T, "player", "Readiness", nil)
        eq(refresh_calls, before + 1, "TBC: a name-carrying Readiness forces the refresh")
        T.HUNTER.on_spellcast_succeeded(T, "player", "Scare Beast", nil)
        eq(refresh_calls, before + 1, "TBC: an unrelated name never forces the refresh")
        T.ranged.hidden_window_start = 1.5
        T.HUNTER.on_spellcast_succeeded(T, "player", "Scare Beast", nil)
        eq(T.ranged.hidden_window_start, 1.5, "TBC: an unrelated name never clears the window")
    end

    -- The English fallback path: a client whose book has not answered (the
    -- minimal fixture resolves nothing) still matches both names through the
    -- literals, so a cold book never drops the clear or the refresh.
    do
        local cold = build({ project = 5, st_extras = { hunter_ui = {
            force_rapid_fire_refresh = function() refresh_calls = refresh_calls + 1 end,
        } } })
        local C = cold.ST
        C.ranged = { auto_repeat_active = true, hidden_window_start = 1.5 }
        C.HUNTER.on_spellcast_succeeded(C, "player", "Feign Death", nil)
        eq(C.ranged.auto_repeat_active, false, "TBC: a cold book still drops auto-repeat by name")
        local before = refresh_calls
        C.HUNTER.on_spellcast_succeeded(C, "player", "Readiness", nil)
        eq(refresh_calls, before + 1, "TBC: a cold book still forces the refresh by name")
    end
end

--=========================================================================================
-- 14) hunter_ui sandbox: frames created, off-gates skip scans, inert paths
--=========================================================================================
-- A WoW-free region mock: only the members hunter_ui actually reads are real, every
-- other region method is a cached no-op. SetPoint/GetPoint track the anchors (the melee
-- re-anchor assertions read the resulting CENTER y), and the clock is a mutable field so
-- the throttled scans can be exercised deterministically.
--
-- build_ui is hoisted to file scope so the font section at the end of this file can
-- build the same sandbox.
local build_ui
do
    local function new_region(kind, name, parent)
        -- Child regions default one frame level above their parent, exactly like the
        -- client's CreateFrame; an explicit SetFrameLevel wins from then on.
        local region = {
            kind = kind, name = name, parent = parent,
            shown = true, width = 200, height = 15, scale = 1,
            frame_level = (parent and parent.frame_level and parent.frame_level + 1) or 1,
            center_y = 0, bottom = 0, points = {}, restored = 0,
            scripts = {},
        }
        setmetatable(region, {
            __index = function(t, key)
                -- WoW region methods are cached no-ops; data fields stay nil when a
                -- fixture leaves them unset (so bar_frame/text/tex read back nil, not a
                -- fabricated function).
                if type(key) ~= "string" or not key:match("^[A-Z]") then
                    return nil
                end
                local fn = function() end
                rawset(t, key, fn)
                return fn
            end,
        })
        function region:CreateTexture() return new_region("Texture", nil, self) end
        function region:CreateFontString() return new_region("FontString", nil, self) end
        function region:CreateFrame() return new_region("Frame", nil, self) end
        function region:SetPoint(point, relative, relative_point, x, y)
            self.points[#self.points + 1] = {
                point = point, relative = relative, relative_point = relative_point,
                x = x, y = y,
            }
            if point == "CENTER" then
                self.center_y = y or 0
            end
        end
        function region:SetScript(event, fn) self.scripts[event] = fn end
        function region:GetScript(event) return self.scripts[event] end
        function region:ClearAllPoints() self.points = {} end
        function region:GetPoint(index)
            local p = self.points[index or 1]
            if not p then
                return nil
            end
            return p.point, p.relative, p.relative_point, p.x or 0, p.y or 0
        end
        function region:SetWidth(w) self.width = w end
        function region:GetWidth() return self.width end
        function region:SetHeight(h) self.height = h end
        function region:GetHeight() return self.height end
        function region:SetSize(w, h) self.width, self.height = w, h end
        function region:SetScale(s) self.scale = s end
        function region:GetScale() return self.scale end
        function region:SetFrameLevel(l) self.frame_level = l end
        function region:GetFrameLevel() return self.frame_level end
        function region:GetBottom() return self.bottom end
        function region:GetCenter() return 0, self.center_y end
        function region:Show() self.shown = true end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown end
        function region:IsVisible() return self.shown end
        -- SoD-faithful FontString: SetFont(nil) latches nothing (false, like the
        -- client) and SetText with no font throws ("Font not set"). Every FontString
        -- the hunter UI creates must carry a font BEFORE its first SetText.
        function region:SetFont(path, size, flags)
            if kind ~= "FontString" then
                return true
            end
            if path == nil then
                return false
            end
            self.font = { path, size, flags }
            return true
        end
        function region:GetFont() return self.font and self.font[1] or nil end
        function region:SetText(text)
            if kind == "FontString" and self.font == nil then
                error("Font not set", 2)
            end
            self.text = text
        end
        function region:SetTexture(texture) self.texture = texture end
        function region:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        function region:SetVertexColor(r, g, b, a) self.vertex = { r, g, b, a } end
        if kind == "StatusBar" then
            function region:SetTimerDuration(dur) self.timer_duration = dur end
            function region:SetStatusBarColor(r, g, b, a) self.sb_color = { r, g, b, a } end
        end
        return region
    end

    build_ui = function(opts)
        opts = opts or {}
        local sb = {
            now = opts.now or 0,
            calls = { cast = 0, aura = 0, in_range = 0, distance = 0, restore = 0 },
            configure_calls = {},
            live_cast = opts.live_cast,
            auras = opts.auras,
            pet_auras = opts.pet_auras,
            pet_health = opts.pet_health,
            pet_happiness = opts.pet_happiness,
            ammo_slot = opts.ammo_slot,
            item_counts = opts.item_counts,
            in_range = opts.in_range,
            target_yards = opts.target_yards,
            in_combat = opts.in_combat == true,
            ranged_available = opts.ranged_available ~= false,
            regions = {},
            -- SEC wave (2026-11-06): the one value the sandbox treats as a restricted
            -- (secret) read. Mutable after build; every other value reads honest.
            secret_marker = nil,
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
        env.WOW_PROJECT_CAMELOT = 18
        env.UIParent = new_region("Frame", "UIParent", nil)
        env.CreateFrame = function(kind, name, parent)
            local region = new_region(kind or "Frame", name, parent)
            sb.regions[#sb.regions + 1] = region
            return region
        end
        env.InCombatLockdown = function() return sb.in_combat end
        env.GetTime = function() return sb.now end
        env.GetTimePreciseSec = function() return sb.now end
        -- Restricted-read marker for the compat wrappers loaded below (SEC wave).
        env.issecretvalue = function(value)
            return sb.secret_marker ~= nil and value == sb.secret_marker
        end
        -- The client's own standard font. The shared chain (utils.lua) reads it as
        -- the middle step: the LSM path, then STANDARD_TEXT_FONT, then the classic
        -- client font. A distinctive value proves which step carried the label.
        env.STANDARD_TEXT_FONT = "Fonts\\STANDARD.TTF"
        if opts.no_std_font then
            env.STANDARD_TEXT_FONT = nil
        end

        -- H1 scripted unit tokens (absent by default = the client answers nothing).
        if opts.unit_exists ~= nil then
            env.UnitExists = opts.unit_exists
        end
        if opts.unit_is_unit ~= nil then
            env.UnitIsUnit = opts.unit_is_unit
        end

        -- Minimal client spell data: the hunter tokens, the reference Multi-Shot ranks and
        -- the aspect table, so the token/name matchers resolve against a real client shape.
        local spell_data = {
            [75] = "Auto Shot", [2973] = "Raptor Strike", [2974] = "Wing Clip",
            [3045] = "Rapid Fire", [2643] = "Multi-Shot", [27021] = "Multi-Shot",
            [13165] = "Aspect of the Hawk", [14318] = "Aspect of the Hawk",
            [25296] = "Aspect of the Hawk", [27044] = "Aspect of the Hawk",
            [5118] = "Aspect of the Cheetah", [13163] = "Aspect of the Monkey",
            [13159] = "Aspect of the Pack", [20043] = "Aspect of the Wild",
            [20190] = "Aspect of the Wild",
            [34074] = "Aspect of the Viper", [13171] = "Aspect of the Beast",
            [19574] = "Bestial Wrath", [19615] = "Frenzy Effect", [13544] = "Mend Pet",
            [1584] = "Feed Pet",
            [19434] = "Aimed Shot", [1310687] = "Sniper Shot",
        }
        env.GetSpellInfo = function(id)
            if opts.missing_spells and opts.missing_spells[id] then
                return nil
            end
            local name = spell_data[id]
            if not name then
                return nil
            end
            return name, nil, "icon_" .. id, 0, 0, 0, id
        end
        env.UnitCastingInfo = opts.live_cast_fn or function()
            sb.calls.cast = sb.calls.cast + 1
            local cast = sb.live_cast
            if not cast then
                return nil
            end
            return cast.name, "", "cast_icon", cast.start_ms, cast.end_ms,
                false, 1, false, cast.spell_id
        end
        if opts.unit_casting_duration then
            env.UnitCastingDuration = opts.unit_casting_duration
        end
        env.UnitChannelInfo = function() return nil end
        env.UnitAura = function(unit, index, filter)
            sb.calls.aura = sb.calls.aura + 1
            local list = sb.auras
            if unit ~= "player" then
                list = sb.pet_auras
            end
            local aura = list and list[index]
            if not aura then
                return nil
            end
            return aura.name, "", aura.count or 0, "", aura.duration, aura.expiration,
                nil, nil, nil, aura.spell_id
        end
        env.IsSpellInRange = function(spell, unit)
            sb.calls.in_range = sb.calls.in_range + 1
            if not sb.in_range then
                return nil
            end
            return sb.in_range[spell]
        end
        -- Exact target distance: the sweet spot is a yards band now (R3, 2026-10-21).
        -- nil yards = the client cannot answer (unknown), never a guess or a zero.
        env.UnitDistanceSquared = function(unit)
            sb.calls.distance = sb.calls.distance + 1
            if sb.target_yards == nil then
                return 0, false
            end
            return sb.target_yards * sb.target_yards, true
        end

        -- Opt-in mana + spell-knowledge fixtures for the OOM Viper probe (compat
        -- reads both through _G; absent reads the unknown shape). Placed before
        -- the compat load so the probes resolve like the class build() above.
        if opts.mana ~= nil then
            env.UnitPower = function() return opts.mana.cur end
            env.UnitPowerMax = function() return opts.mana.max end
        end
        -- Opt-in pet-health fixture for the pet-low badge (compat reads both
        -- through _G; a nil field answers the nil read compat gives a secret
        -- value, and sb.secret_marker values degrade to nil through the real
        -- compat wrapper like a restricted client read). Mutable via sb.
        if opts.pet_health ~= nil then
            env.UnitHealth = function(unit)
                if unit == "pet" and sb.pet_health then return sb.pet_health.cur end
                return nil
            end
            env.UnitHealthMax = function(unit)
                if unit == "pet" and sb.pet_health then return sb.pet_health.max end
                return nil
            end
        end
        -- Opt-in pet-happiness fixture for the FEED badge (compat resolves
        -- C_PetInfo.GetPetHappiness at load; through the real compat wrapper a
        -- sb.secret_marker value degrades to nil like a restricted read).
        if opts.pet_happiness ~= nil then
            env.C_PetInfo = {
                GetPetHappiness = function()
                    local h = sb.pet_happiness
                    if h == nil then
                        return nil
                    end
                    return h.happiness, h.damage, h.loyalty
                end,
            }
        end
        -- Opt-in ammo fixtures for the ammo badge: slot-0 item id (the classic
        -- global compat resolves at load) and C_Item counts/icons (the probes
        -- compat prefers). Mutable via sb.
        if opts.ammo ~= nil then
            env.GetInventoryItemID = function(unit, slot)
                if unit == "player" and slot == 0 then
                    return sb.ammo_slot
                end
                return nil
            end
            env.C_Item = {
                GetItemCount = function(id)
                    return sb.item_counts and sb.item_counts[id]
                end,
                GetItemIconByID = function(id)
                    return "itemicon_" .. tostring(id)
                end,
            }
        end
        if opts.known_spells ~= nil then
            -- The fixture answers either form of the same spell (a real client does):
            -- the TBC/Wrath state token is the localized name, the Era token the id.
            env.IsSpellKnown = function(token)
                if opts.known_spells[token] == true then
                    return true
                end
                if type(token) == "string" then
                    for id, name in pairs(spell_data) do
                        if name == token then
                            return opts.known_spells[id] == true
                        end
                    end
                end
                return false
            end
        end

        -- compat.lua reads several legacy globals through _G; mirror EVERY stub for the
        -- duration of its load, then restore _G exactly. Absent keys are tracked by
        -- name (same discipline as build()): a nil entry stores nothing in the mirrored
        -- table and would otherwise leak the stub into every later sandbox.
        local mirrored = {}
        local mirrored_names = {}
        for name, value in pairs(env) do
            mirrored[name] = rawget(_G, name)
            mirrored_names[#mirrored_names + 1] = name
            _G[name] = value
        end

        local st = {}
        local compat = assert(loadfile(ROOT .. "compat.lua"))
        setfenv(compat, env)
        compat("SwedgeTimer", st)

        for _, name in ipairs(mirrored_names) do
            _G[name] = mirrored[name]
        end

        local ST = { HUNTER = {} }
        local class_db = {
            class_enabled = true,
            timers_locked = true,
            hunter_cast_bar_enabled = true,
            hunter_cast_bar_height = 15,
            hunter_cast_bar_color = { 0.35, 0.65, 0.95, 1.0 },
            hunter_range_helper_enabled = true,
            hunter_rapid_fire_bar_enabled = true,
            hunter_aspect_icon_enabled = true,
            -- H1 target warning ships off (nil = off); a test opts in explicitly.
            hunter_target_warning_enabled = opts.target_warning_enabled,
        }
        local hand_db = {
            ranged = { bar_texture_key = "Minimalist", text_font = "Expressway", text_size = 14 },
            mainhand = { bar_width = 200, bar_height = 14 },
            offhand = { bar_width = 200, bar_height = 14 },
        }
        local ranged_bar_frame = new_region("Frame", "RangedBarFrame", env.UIParent)
        ranged_bar_frame.width = 275
        ranged_bar_frame.height = 20
        ranged_bar_frame.bottom = opts.ranged_bottom or -120
        -- The bar's visuals frame is where bars.lua keeps the fill textures and the
        -- paladin/hunter overlays draw (the hunter cast zone parents here).
        ranged_bar_frame.visuals_frame = new_region("Frame", "RangedVisualsFrame", ranged_bar_frame)
        ranged_bar_frame.visuals_frame.width = 273
        ranged_bar_frame.visuals_frame.height = 18
        local ranged_anchor = new_region("Frame", "RangedAnchorFrame", env.UIParent)
        if not opts.no_ranged_frame then
            ranged_anchor.bar_frame = ranged_bar_frame
        end
        local mh_anchor = new_region("Frame", "MHAnchorFrame", env.UIParent)
        mh_anchor.height = 14
        mh_anchor.center_y = -142
        mh_anchor.points[1] = { point = "CENTER", relative = env.UIParent, x = 0, y = -142 }
        local oh_anchor = new_region("Frame", "OHAnchorFrame", env.UIParent)
        oh_anchor.height = 14
        oh_anchor.center_y = -158
        oh_anchor.points[1] = { point = "CENTER", relative = env.UIParent, x = 0, y = -158 }
        ST.latency = { world_ms = opts.world_ms or 0 }
        ST.has_attackable_target = opts.has_target ~= false
        ST.ranged = {
            anchor_frame = ranged_anchor,
            start = opts.ranged_start,
            speed = opts.ranged_speed,
            synced_duration = opts.ranged_synced,
        }
        ST.mainhand = { anchor_frame = mh_anchor }
        ST.offhand = { anchor_frame = oh_anchor }
        ST.get_class_table = function() return class_db end
        ST.get_hand_table = function(_, hand) return hand_db[hand] end
        ST.bar_is_enabled = function(_, hand) return hand == "ranged" and sb.ranged_available end
        -- The melee stack resizes through the real bars.lua entry point; this fixture
        -- records the override and models the frame geometry it would produce.
        ST.configure_bar_size_and_positions = function(_, hand, width_override)
            sb.configure_calls[#sb.configure_calls + 1] = {
                hand = hand, width = width_override,
            }
            local hdb = hand_db[hand]
            local width = width_override or (hdb and hdb.bar_width)
            local anchor = (hand == "mainhand" and mh_anchor)
                or (hand == "offhand" and oh_anchor) or nil
            if anchor then
                anchor.width = width
                anchor.restored = (anchor.restored or 0) + 1
                sb.calls.restore = sb.calls.restore + 1
            end
        end

        env.LibStub = function(major)
            if major == "AceAddon-3.0" then
                return { GetAddon = function() return ST end }
            end
            -- The swing engine is opt-in: nil = the library is absent (Retail's own
            -- shape, and every sandbox that does not test the engine seam).
            if major == "LibClassicSwingTimerAPI" then
                return opts.swing_lib
            end
            if major == "LibSharedMedia-3.0" then
                return {
                    Fetch = function(_, kind, key)
                        if kind == "font" then
                            -- The font chain (utils.lua) has to survive a key that no
                            -- longer resolves (the operator's font lives in another
                            -- addon's LSM registration) and a Fetch that throws.
                            if opts.lsm_throw then
                                error("LSM fetch failed", 2)
                            end
                            if opts.lsm_font_nil then
                                return nil
                            end
                            return "Fonts\\FIXEDFONT.TTF"
                        end
                        return key
                    end,
                }
            end
            if major == "LibWindow-1.1" then
                return {
                    RestorePosition = function(frame)
                        sb.calls.restore = sb.calls.restore + 1
                        frame.restored = frame.restored + 1
                    end,
                }
            end
            return {}
        end

        -- The real TOC order: hunter_window before hunter_ui before classes/hunter.
        local utils = assert(loadfile(ROOT .. "utils.lua"))
        setfenv(utils, env)
        utils("SwedgeTimer", st)

        local hw_mod = assert(loadfile(ROOT .. "hunter_window.lua"))
        setfenv(hw_mod, env)
        hw_mod("SwedgeTimer", st)

        -- hunter_ui registers its per-subfeature guard labels/sites at load (R3).
        local guard_mod = assert(loadfile(ROOT .. "guard.lua"))
        setfenv(guard_mod, env)
        guard_mod("SwedgeTimer", st)

        local ui_mod = assert(loadfile(ROOT .. "hunter_ui.lua"))
        setfenv(ui_mod, env)
        ui_mod("SwedgeTimer", st)

        local class_mod = assert(loadfile(ROOT .. "classes/hunter.lua"))
        setfenv(class_mod, env)
        class_mod("SwedgeTimer", st)
        -- Same activation as build(): classes/hunter.lua registers its body as a
        -- loader (operator order 2026-10-21), so this sandbox must run it too.
        assert(type(st.class_loaders) == "table"
            and type(st.class_loaders["HUNTER"]) == "function",
            "classes/hunter.lua registers the HUNTER loader (build_ui)")
        st.class_loaders["HUNTER"]()

        sb.st = st
        sb.ST = ST
        sb.env = env
        sb.class_db = class_db
        sb.hand_db = hand_db
        sb.mh_anchor = mh_anchor
        sb.oh_anchor = oh_anchor
        sb.ranged_bar_frame = ranged_bar_frame
        sb.ranged_anchor = ranged_anchor
        return sb
    end

    -- 10c) Hunter UI range tokens: the operator's family matrix. Era (SoD
    -- included) probes by numeric id; TBC Anniversary and Wrath/Titanforge probe
    -- the localized name first and the id second (HU-34: the id fallback is
    -- approved). A cold spell cache on a name family therefore yields the id,
    -- never a nil token. build_ui is defined above, so these pins live here.
    do
        local tbc = build_ui({})
        tbc.st.family = "TBC" -- compat sets this before post_init in-game
        tbc.st.hunter_ui.build(tbc.ST, tbc.ranged_bar_frame)
        eq(tbc.st.hunter_ui.wing_clip_token, "Wing Clip", "TBC: the melee token is the name")
        eq(tbc.st.hunter_ui.raptor_token, "Raptor Strike", "TBC: the raptor token is the name")
        eq(tbc.st.hunter_ui.auto_shot_token, "Auto Shot", "TBC: the ranged token is the name")
        eq(tbc.st.hunter_ui.auto_shot_name, "Auto Shot", "TBC: the display name resolves too")

        local cold = build_ui({ missing_spells = { [2974] = true } })
        cold.st.family = "TBC"
        cold.st.hunter_ui.build(cold.ST, cold.ranged_bar_frame)
        eq(cold.st.hunter_ui.wing_clip_token, 2974,
            "TBC: a cold name falls back to the id (never nil)")
        eq(cold.st.hunter_ui.raptor_token, "Raptor Strike",
            "TBC: answered tokens still resolve by name")

        local wrath = build_ui({})
        wrath.st.family = "WRATH"
        wrath.st.hunter_ui.build(wrath.ST, wrath.ranged_bar_frame)
        eq(wrath.st.hunter_ui.wing_clip_token, "Wing Clip", "Wrath: the melee token is the name")
        eq(wrath.st.hunter_ui.auto_shot_token, "Auto Shot", "Wrath: the ranged token is the name")

        local era = build_ui({})
        era.st.family = "ERA"
        era.st.hunter_ui.build(era.ST, era.ranged_bar_frame)
        eq(era.st.hunter_ui.wing_clip_token, 2974,
            "Era: the probe token is the id even when the spell data answers")
        eq(era.st.hunter_ui.auto_shot_token, 75, "Era: the ranged probe token is the id")
        eq(era.st.hunter_ui.auto_shot_name, "Auto Shot",
            "Era: the display name still resolves for the label")

        local era_cold = build_ui({ missing_spells = { [2974] = true } })
        era_cold.st.family = "ERA"
        era_cold.st.hunter_ui.build(era_cold.ST, era_cold.ranged_bar_frame)
        eq(era_cold.st.hunter_ui.wing_clip_token, 2974, "Era: a cold name keeps the id")
    end

    -- 14a) the creation is deferred under combat lockdown and runs on the next tick.
    do
        local sb = build_ui({ in_combat = true })
        sb.ST.HUNTER.post_init(sb.ST)
        eq(sb.st.hunter_ui.ready, nil, "no frames are created under combat lockdown")
        eq(sb.st.hunter_ui.cast_frame, nil, "the cast frame is deferred under lockdown")
        local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
        check(ok, "an in-combat ranged tick does not error (" .. tostring(err) .. ")")
        eq(sb.st.hunter_ui.ready, nil, "an in-combat tick still creates nothing")
        sb.in_combat = false
        local ok2, err2 = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
        check(ok2, "the out-of-combat tick that creates the frames does not error ("
            .. tostring(err2) .. ")")
        eq(sb.st.hunter_ui.ready, true, "the next out-of-combat tick creates the widget set")
        check(sb.st.hunter_ui.cast_frame ~= nil, "the cast bar frame exists")
        check(sb.st.hunter_ui.range_helper ~= nil, "the range helper frame exists")
        check(sb.st.hunter_ui.rapid_fire_bar ~= nil, "the Rapid Fire bar exists")
        check(sb.st.hunter_ui.aspect_icon ~= nil, "the aspect icon frame exists")
    end

    -- 14b) a disabled ranged hand keeps everything inert (the Retail shape).
    do
        local sb = build_ui({ ranged_available = false })
        local ok, err = pcall(sb.ST.HUNTER.post_init, sb.ST)
        check(ok, "post_init with the ranged hand disabled does not error (" .. tostring(err) .. ")")
        eq(sb.st.hunter_ui.ready, nil, "no frames are created for a disabled ranged hand")
        local ok2, err2 = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
        check(ok2, "the ranged tick with the hand disabled does not error (" .. tostring(err2) .. ")")
        eq(sb.st.hunter_ui.ready, nil, "the ranged tick stays inert for a disabled ranged hand")
        eq(sb.calls.cast, 0, "no casting reads while the ranged hand is disabled")
        eq(sb.calls.aura, 0, "no aura scans while the ranged hand is disabled")
        eq(sb.calls.in_range, 0, "no range reads while the ranged hand is disabled")
    end

    -- 14c) off-gates: every option off skips its widget's scans/API reads.
    do
        local sb = build_ui()
        sb.class_db.hunter_cast_bar_enabled = false
        sb.class_db.hunter_range_helper_enabled = false
        sb.class_db.hunter_rapid_fire_bar_enabled = false
        sb.class_db.hunter_aspect_icon_enabled = false
        sb.class_db.hunter_cast_zone_enabled = false
        sb.class_db.hunter_bw_badge_enabled = false
        sb.class_db.hunter_frenzy_stacks_enabled = false
        sb.auras = {
            { name = "Rapid Fire", spell_id = 3045, duration = 15, expiration = 10 },
            { name = "Aspect of the Hawk", spell_id = 13165, duration = 60, expiration = 60 },
        }
        sb.ST.HUNTER.post_init(sb.ST)
        local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
        check(ok, "an all-off tick does not error (" .. tostring(err) .. ")")
        eq(sb.calls.cast, 0, "the cast bar off means zero casting reads")
        eq(sb.calls.aura, 0, "the Rapid Fire and aspect options off mean zero aura scans")
        eq(sb.calls.in_range, 0, "the range helper off means zero spell-range reads")
        eq(sb.calls.distance, 0, "the range helper off means zero exact-distance reads")
        eq(sb.st.hunter_ui.cast_frame.shown, false, "the cast bar stays hidden")
        eq(sb.st.hunter_ui.range_helper.shown, false, "the range helper stays hidden")
        eq(sb.st.hunter_ui.rapid_fire_bar.shown, false, "the Rapid Fire bar stays hidden")
        eq(sb.st.hunter_ui.aspect_icon.shown, false, "the aspect icon stays hidden")
    end

    -- 14d) the Auto Shot window renders and hands over to a live cast; the thin melee
    -- bars are stacked under the ranged bar once and never move with the cast bar.
    do
        local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2 })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui

        check(sb.calls.cast > 0, "the cast bar reads the live cast every tick")
        eq(ui.cast_frame.shown, true, "the hidden Auto Shot window shows the cast bar")
        eq(ui.cast_frame.text.text, "Auto Shot 0.4", "the window label counts the remaining seconds")
        eq(ui.cast_frame.tint.shown, false, "the Auto Shot window carries no no-clip tint")
        -- 2026-12-10 sizing split: the window face is a 6 px strip anchored 2 px
        -- above the ranged bar (the normal cast face sits above it - see below).
        eq(ui.cast_frame.height, 8, "sizing: the Auto Shot window face is the 8 px strip")
        do
            local wp, _, _, _, wy = ui.cast_frame:GetPoint(1)
            eq(wp, "BOTTOMLEFT", "sizing: the strip anchors off the ranged bar top")
            near(wy, 2, "sizing: the strip bottom gap is CAST_BAR_GAP")
        end
        eq(ui.cast_frame.text.shown, false, "sizing: the 6 px strip face carries no label")
        local vertex = ui.cast_frame.bar.vertex
        check(vertex ~= nil and math.abs(vertex[1] - 0.35) < 1e-9
            and math.abs(vertex[2] - 0.65) < 1e-9 and math.abs(vertex[3] - 0.95) < 1e-9
            and math.abs(vertex[4] - 1.0) < 1e-9,
            "the window keeps the configured cast-bar colour (never the window colours)")
        near(sb.ST.ranged.hidden_window_start, -0.1,
            "the hidden window start is cached on the ranged state")
        near(sb.ST.ranged.hidden_window_duration, 0.5,
            "the hidden window duration is cached on the ranged state")

        -- 2026-10-27 layout: the thin melee bars are stacked once under the ranged
        -- bar at the ranged width. The stack is a layout policy, not a cast-window
        -- state, so the Auto Shot window cannot move it.
        eq(#sb.configure_calls, 2, "the first tick sizes both melee hands")
        eq(sb.configure_calls[1].hand, "mainhand", "the mainhand is sized first")
        eq(sb.configure_calls[1].width, 275, "the mainhand takes the ranged width")
        eq(sb.configure_calls[2].hand, "offhand", "the offhand follows the mainhand")
        eq(sb.configure_calls[2].width, 275, "the offhand takes the ranged width too")
        eq(sb.mh_anchor.width, 275, "the mainhand anchor is the ranged width")
        eq(sb.oh_anchor.width, 275, "the offhand anchor is the ranged width")
        local mh_point, mh_rel, mh_rel_point, mh_x, mh_y = sb.mh_anchor:GetPoint(1)
        eq(mh_point, "TOPLEFT", "the mainhand anchors below the ranged bar")
        eq(mh_rel, sb.ranged_bar_frame, "the mainhand anchor target is the ranged bar")
        eq(mh_rel_point, "BOTTOMLEFT", "the mainhand hangs off the ranged bar's bottom")
        near(mh_x, 0, "the mainhand is left-aligned with the ranged bar")
        near(mh_y, -2, "the mainhand gap is MELEE_STACK_GAP")
        local oh_point, oh_rel, oh_rel_point, oh_x, oh_y = sb.oh_anchor:GetPoint(1)
        eq(oh_point, "TOPLEFT", "the offhand anchors below the mainhand")
        eq(oh_rel, sb.mh_anchor, "the offhand anchor target is the mainhand")
        eq(oh_rel_point, "BOTTOMLEFT", "the offhand hangs off the mainhand's bottom")
        near(oh_x, 0, "the offhand keeps the mainhand's left edge")
        near(oh_y, -2, "the offhand gap is MELEE_STACK_GAP")
        local restored_after_stack = sb.mh_anchor.restored

        -- An id-less live Auto Shot reading with a cold spell cache is still
        -- excluded (reference IsAutoShotSpell: id OR name): the window face
        -- persists instead of a bogus "Auto Shot" live cast.
        local saved_auto_name = ui.auto_shot_name
        ui.auto_shot_name = nil
        sb.live_cast = { name = "Auto Shot", start_ms = -500, end_ms = 1500 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.text.text, "Auto Shot 0.4",
            "an id-less Auto Shot with a cold cache keeps the window face")
        eq(ui.cast_frame.tint.shown, false,
            "an excluded Auto Shot carries no no-clip tint")
        ui.auto_shot_name = saved_auto_name
        sb.live_cast = nil
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")

        -- The AUTO SHOT WINDOW FACE (cast bar visible, no live cast) must not move the
        -- stack. This is the 2026-10-25 regression pin, re-cut for the stable stack:
        -- the old cast-bar-gated re-anchor fired once per ranged cycle.
        local wx, wr, wrp, _, wy = sb.mh_anchor:GetPoint(1)
        eq(wx, "TOPLEFT", "the window face leaves the mainhand stacked")
        eq(wr, sb.ranged_bar_frame, "the window face keeps the ranged-bar target")
        eq(wrp, "BOTTOMLEFT", "the window face keeps the bottom-left point")
        near(wy, -2, "the window face keeps the stack gap")
        eq(sb.mh_anchor.restored, restored_after_stack,
            "the window face issues no further LibWindow restore for the mainhand")
        local restored_after_show = sb.mh_anchor.restored

        -- A live cast hands the bar over in the very next tick, no event needed.
        sb.live_cast = { name = "Steady Shot", spell_id = 34120, start_ms = -500, end_ms = 1500 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.text.text, "Steady Shot 1.5", "a live cast hands over to its own label")
        -- Normal cast face: 15 px, anchored above the strip (2 + 6 + 2 = 10 px).
        eq(ui.cast_frame.height, 15, "sizing: the live cast face is the 15 px cast bar")
        do
            local cp, _, _, _, cy = ui.cast_frame:GetPoint(1)
            eq(cp, "BOTTOMLEFT", "sizing: the cast face anchors off the ranged bar top")
            near(cy, 12, "sizing: the cast face sits above the strip plus both gaps")
        end
        eq(ui.cast_frame.text.shown, true, "sizing: the cast face keeps its label")
        eq(ui.cast_frame.tint.shown, true, "an unsafe live cast carries the no-clip tint")
        local tint = ui.cast_frame.tint.color
        check(tint ~= nil and tint[1] == 1 and tint[2] == 0 and tint[3] == 0
            and math.abs(tint[4] - 0.4) < 1e-9, "the tint is the reference red for a clipping cast")
        do
            local lp, lr, lrp, _, ly = sb.mh_anchor:GetPoint(1)
            eq(lp, "TOPLEFT", "a live cast leaves the mainhand stacked")
            eq(lr, sb.ranged_bar_frame, "a live cast keeps the ranged-bar target")
            eq(lrp, "BOTTOMLEFT", "a live cast keeps the bottom-left point")
            near(ly, -2, "a live cast keeps the stack gap")
        end

        -- Review fix: the cast height is clamped to the shipped AceConfig
        -- range (6..40 in option_tables.lua) — the same bounds
        -- aura_icons.hunter_idle_reserve uses, so 24+height always matches
        -- this bar's actual top (no overlap at 29..40, no clamp at 28).
        sb.class_db.hunter_cast_bar_height = 40
        sb.live_cast = { name = "Steady Shot", spell_id = 34120, start_ms = -500, end_ms = 1500 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.height, 40, "sizing v230 fix: a 40 px configured height renders at 40 px")
        sb.class_db.hunter_cast_bar_height = 999
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.height, 40, "sizing v230 fix: an oversized height clamps to the AceConfig max 40")
        sb.class_db.hunter_cast_bar_height = 6
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.height, 6, "sizing v230 fix: a 6 px configured height renders at 6 px")
        sb.class_db.hunter_cast_bar_height = 15

        sb.live_cast = nil
        sb.class_db.hunter_cast_bar_enabled = false
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.shown, false, "disabling the option hides the cast bar")
        eq(sb.mh_anchor.restored, restored_after_show,
            "casting does not re-run the LibWindow restore (the stack is already applied)")
        eq(sb.oh_anchor.restored, restored_after_show,
            "the offhand restore count is stable too")
    end

    -- 14d2b) the stack tolerates a hairline width read (2026-10-28) ---------------
    -- The exact compare re-ran the resize - and with it the fill-width reset - once
    -- per tick whenever the live width read drifted by a fraction (a float or a scaled
    -- frame). That pinned the mainhand fill at 100%: the operator's "bar stays full, it
    -- never starts" report. Half a UI unit of tolerance, and a whole-unit change still
    -- resizes.
    do
        local tb = build_ui({ ranged_start = -1.6, ranged_speed = 2 })
        tb.ST.HUNTER.post_init(tb.ST)
        tb.ST.HUNTER.on_bar_update(tb.ST, "ranged")
        eq(#tb.configure_calls, 2, "tolerance: the first tick sizes both melee hands")
        local before_tolerance = #tb.configure_calls
        tb.mh_anchor.width = 274.8
        tb.ST.HUNTER.on_bar_update(tb.ST, "ranged")
        eq(#tb.configure_calls, before_tolerance,
            "tolerance: a sub-unit width read is not a new target (no per-tick resize)")
        tb.mh_anchor.width = 200
        tb.ST.HUNTER.on_bar_update(tb.ST, "ranged")
        eq(#tb.configure_calls, before_tolerance + 1,
            "tolerance: a whole-unit mismatch is still a real resize")
        near(tb.mh_anchor.width, 275, 1e-9, "tolerance: the resize lands on the ranged width")
    end

    -- 14d3) the stack off switch: no geometry work, then the explicit restore.
    do
        local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2 })
        sb.class_db.hunter_melee_stack = false
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(#sb.configure_calls, 0, "stack off: no hand is resized")
        eq(#sb.mh_anchor.points, 1, "stack off: the mainhand keeps its own point")
        eq(sb.mh_anchor.points[1].relative, sb.env.UIParent,
            "stack off: the mainhand keeps its LibWindow parent")
        near(sb.mh_anchor.center_y, -142, "stack off: the mainhand keeps its saved y")
        sb.st.hunter_ui.restore_melee_layout(sb.ST)
        eq(#sb.configure_calls, 2,
            "stack off + restore: both melee hands are configured from their own db")
        eq(sb.configure_calls[1].width, nil, "restore passes no width override")
        eq(sb.configure_calls[2].width, nil, "restore passes no width override twice")
    end

    -- 14d2) a ranged re-anchor drops the previous cycle's cache: the cast bar
    -- hides instead of showing the dead window (the reference clears the cache
    -- on every StartSwing; the engine's START stamp is the re-anchor here).
    do
        local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2 })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        eq(ui.cast_frame.shown, true, "the live window shows the cast bar first")
        sb.ST.ranged.start = 0.0
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.shown, false,
            "a re-anchored cycle drops the previous window cache")
        eq(sb.ST.ranged.hidden_window_start, nil,
            "the re-anchor clears the cached window start")
        eq(sb.ST.ranged.hidden_window_duration, nil,
            "the re-anchor clears the cached window width")
    end

    -- 14e) the range helper colour follows range_state's priority ladder.
    do
        local sb = build_ui({ has_target = true, in_range = { ["Auto Shot"] = 1 } })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local helper = sb.st.hunter_ui.range_helper
        check(helper.shown == true, "the range helper shows with an attackable target")
        check(helper.tex.color ~= nil and math.abs(helper.tex.color[3] - 1.00) < 1e-9,
            "a ranged-only reading paints the ranged colour")

        -- 7 yd with Auto Shot out of range = 5-8 yd deadzone (Red, never Gold).
        sb.in_range = { ["Wing Clip"] = 0, ["Auto Shot"] = 0 }
        sb.target_yards = 7
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "deadzone",
            "a 7 yd reading outside melee and ranged paints deadzone")
        near(helper.tex.color[1], 0.90, "deadzone paints red")

        -- 8.5 yd with Auto Shot in range = Weave Sweet Spot (Gold).
        sb.in_range = { ["Wing Clip"] = 0, ["Auto Shot"] = 1 }
        sb.target_yards = 8.5
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "sweet_spot",
            "an 8.5 yd reading with ranged in band paints sweet_spot")
        near(helper.tex.color[1], 0.98, "sweet_spot paints gold")

        sb.in_range = { ["Wing Clip"] = 1 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        near(helper.tex.color[2], 0.85, "melee range wins over the sweet spot")

        -- 25 yd: known, but outside the 8 <= yards <= 10 band.
        sb.in_range = { ["Auto Shot"] = 0 }
        sb.target_yards = 25
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        near(helper.tex.color[1], 0.50, "a known distance outside every band paints out of range")

        -- Raid/instance (yards == nil) with Scatter Shot:
        -- melee=false, ranged=false, scatter=1 -> deadzone (Red);
        -- melee=false, ranged=true,  scatter=1 -> sweet_spot (Gold).
        sb.target_yards = nil
        sb.in_range = { ["Wing Clip"] = 0, ["Auto Shot"] = 0, [19503] = 1 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "deadzone",
            "raid (nil yards): Scatter in range with melee/ranged false -> deadzone")
        sb.in_range = { ["Wing Clip"] = 0, ["Auto Shot"] = 1, [19503] = 1 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "sweet_spot",
            "raid (nil yards): Scatter + Auto Shot in range -> sweet_spot")

        -- Forever 41-45 yd Sniper Shot band + native is_target_in_swing_range precedence.
        local prev_family = sb.st.family
        local prev_swing_range = sb.st.api.is_target_in_swing_range
        sb.st.family = "FOREVER"
        sb.st.api.is_target_in_swing_range = function() return false end
        sb.in_range = { [1310687] = 1 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "sniper_only",
            "forever: Sniper Shot in range outside Auto Shot -> sniper_only")
        near(helper.tex.color[3], 0.90, "sniper_only paints purple")
        sb.st.api.is_target_in_swing_range = function(h) return h == "mainhand" end
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(sb.st.hunter_ui.helper_state, "melee",
            "forever: native is_target_in_swing_range(mainhand) wins over spell probes")
        sb.st.family = prev_family
        sb.st.api.is_target_in_swing_range = prev_swing_range

        -- Every probe answerless (nil) hides the strip instead of guessing.
        sb.in_range = nil
        sb.target_yards = nil
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(helper.shown, false, "every probe unknown hides the strip")

        sb.in_range = { ["Auto Shot"] = 1 }
        sb.target_yards = 12
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(helper.shown, true, "an answering probe brings the strip back")

        sb.ST.has_attackable_target = false
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(helper.shown, false, "no attackable target hides the strip")
    end

    -- 14f) Rapid Fire bar and aspect icon render from the player's helpful auras, with
    -- the scans throttled on the api.get_time() clock.
    do
        local sb = build_ui({ auras = {
            { name = "Rapid Fire", spell_id = 3045, duration = 15, expiration = 10 },
        } })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        check(sb.calls.aura > 0, "the aura scans ran")
        eq(ui.rapid_fire_bar.shown, true, "the Rapid Fire bar shows while the aura is up")
        eq(ui.rapid_fire_bar.label.text, "10s", "the Rapid Fire label counts whole seconds")
        eq(ui.aspect_icon.shown, false, "no aspect aura means no aspect icon")

        -- The next scan is throttled to 0.1 s; the changed aura list is only seen after
        -- the clock has advanced (now = 1 s), and the aspect icon follows the new aura.
        sb.now = 1
        sb.auras = {
            { name = "Aspect of the Cheetah", spell_id = 5118, duration = 60, expiration = 61 },
        }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.rapid_fire_bar.shown, false, "a dropped Rapid Fire aura hides the bar")
        eq(ui.aspect_icon.shown, true, "the aspect aura shows the icon")
        eq(ui.aspect_icon.tex.texture, "icon_5118", "the icon uses the aspect's own texture")

        sb.auras = nil
        sb.now = 2
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.aspect_icon.shown, false, "a dropped aspect hides the icon")
    end

    -- 14g) without a ranged bar frame the cast bar still anchors (UIParent centre) and
    -- the whole set stays error-free.
    do
        local sb = build_ui({
            no_ranged_frame = true,
            live_cast = { name = "Aimed Shot", spell_id = 19434, start_ms = -500, end_ms = 2000 },
        })
        local ok, err = pcall(sb.ST.HUNTER.post_init, sb.ST)
        check(ok, "post_init without a ranged bar frame does not error (" .. tostring(err) .. ")")
        eq(sb.st.hunter_ui.ready, true, "the widget set still builds without a ranged bar frame")
        local ok2, err2 = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
        check(ok2, "the ranged tick without a ranged bar frame does not error ("
            .. tostring(err2) .. ")")
        local ui = sb.st.hunter_ui
        eq(ui.cast_frame.shown, true, "a live cast shows the fallback-anchored cast bar")
        eq(ui.cast_frame.text.text, "Aimed Shot 2.0", "the fallback cast bar keeps its live label")
        local first_point = ui.cast_frame.points[1]
        eq(first_point and first_point.point, "CENTER",
            "the fallback cast bar anchors at the UIParent centre")
        check(sb.calls.in_range > 0, "the range helper still probes on the fallback path")
    end

    -- 14h) the Auto Shot cast window (red zone): fixed geometry at the END of the
    -- ranged bar, latency never added to the width (operator ruling 2026-10-22), the
    -- green/red movement repaint, the threshold marker and the off-gate.
    do
        local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2, world_ms = 100 })
        sb.class_db.hunter_cast_zone_enabled = true
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        check(ui.cast_zone ~= nil, "the cast zone texture is created on the visuals frame")
        eq(ui.cast_zone.parent.name, "RangedVisualsFrame",
            "the cast zone parents to the ranged visuals frame")
        eq(ui.cast_zone.shown, true, "the cast zone shows with a live ranged cycle")
        -- Fixed 0.5 s window over a 2 s cycle on a 275 px bar: 0.25 * 275, never
        -- widened by the 100 ms latency.
        near(ui.cast_zone.width, 0.25 * 275, "the zone width is the fixed 0.5 s window fraction")
        near(ui.cast_zone.color[1], 1, "the endzone is red")
        near(ui.cast_zone.color[2], 0, "the endzone green channel is 0 (red)")
        near(ui.cast_zone.color[4], 0.4, "the endzone alpha is 0.4")
        eq(ui.cast_zone_marker.shown, true, "the threshold marker shows with the zone")
        near(ui.cast_zone_marker.points[1].x, 275 - 0.25 * 275 - 1.5,
            "the marker sits on the window boundary at the end of the bar")

        -- Still moving: remains red.
        sb.ST.is_moving = true
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        near(ui.cast_zone.color[1], 1, "still moving stays red")
        near(ui.cast_zone.color[2], 0, "the red's second channel stays 0")
        -- Stopped after the window opened (open = -1.6 + 2 - 0.5 = -0.1): remains red.
        sb.ST.is_moving = false
        sb.ST.last_stopped_moving_at = 0.5
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        near(ui.cast_zone.color[1], 1, "a late stop stays red")
        -- Stopped at or before the open: remains red.
        sb.ST.last_stopped_moving_at = -0.3
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        near(ui.cast_zone.color[1], 1, "an early stop stays red")
        near(ui.cast_zone.color[2], 0, "an early stop keeps green channel at 0 (red)")

        -- No live ranged cycle: the zone hides rather than guessing.
        sb.ST.ranged.start = nil
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_zone.shown, false, "no ranged cycle hides the zone")
        eq(ui.cast_zone_marker.shown, false, "no ranged cycle hides the marker")
        sb.ST.ranged.start = -1.6

        -- The off-gate hides the zone again.
        sb.class_db.hunter_cast_zone_enabled = false
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_zone.shown, false, "the option off hides the zone")
        eq(ui.cast_zone_marker.shown, false, "the option off hides the marker")
    end

    -- 14i) the H6 pet badges: BW duration + glow window, Frenzy stacks, the throttle
    -- and the off-gates.
    do
        local sb = build_ui({
            auras = { { name = "Bestial Wrath", spell_id = 19574, duration = 18, expiration = 18 } },
            pet_auras = { { name = "Frenzy Effect", spell_id = 19615, count = 3, duration = 8, expiration = 8 } },
        })
        sb.class_db.hunter_bw_badge_enabled = true
        sb.class_db.hunter_frenzy_stacks_enabled = true
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        eq(ui.bw_badge.shown, true, "the BW badge shows with the aura")
        eq(ui.bw_badge.tex.texture, "icon_19574", "the BW badge icon comes from the spell data")
        eq(ui.bw_badge.text.text, "18", "the BW countdown reads whole seconds at/above 3 s")
        eq(ui.bw_badge.glow.shown, false, "no glow outside the final 4 s")
        eq(ui.frenzy_badge.shown, true, "the Frenzy badge shows with the pet aura")
        eq(ui.frenzy_badge.tex.texture, "icon_19615", "the Frenzy badge icon from the spell data")
        eq(ui.frenzy_badge.text.text, "3", "the Frenzy stack count")

        -- Inside the final 4 s the glow shows; below 3 s the text switches to decimals.
        sb.auras = { { name = "Bestial Wrath", spell_id = 19574, duration = 18, expiration = 3.4 } }
        sb.now = 0.25
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.bw_badge.glow.shown, true, "the gold glow shows inside the final 4 s")
        eq(ui.bw_badge.text.text, "3", "3.15 s remaining still reads whole seconds")
        sb.auras = { { name = "Bestial Wrath", spell_id = 19574, duration = 18, expiration = 2.7 } }
        sb.now = 0.5
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.bw_badge.text.text, "2.2", "below 3 s the countdown reads one decimal")

        -- The 0.2 s throttle: a dropped aura is only seen on the next poll.
        sb.auras = nil
        sb.pet_auras = nil
        sb.now = 0.55
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.bw_badge.shown, true, "the throttled tick keeps the stale badge")
        eq(ui.frenzy_badge.shown, true, "the throttled tick keeps the stale Frenzy badge")
        sb.now = 0.75
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.bw_badge.shown, false, "the next poll sees the dropped BW aura")
        eq(ui.bw_badge.glow.shown, false, "a hidden BW badge hides its glow")
        eq(ui.frenzy_badge.shown, false, "the next poll sees the dropped Frenzy aura")

        -- A single stack reads its count; a client without a count shows no text.
        sb.pet_auras = { { name = "Frenzy Effect", spell_id = 19615, count = 1, duration = 8, expiration = 9 } }
        sb.now = 1.0
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.frenzy_badge.shown, true, "the Frenzy badge shows at one stack")
        eq(ui.frenzy_badge.text.text, "1", "a single stack reads 1")
        sb.pet_auras = { { name = "Frenzy Effect", spell_id = 19615, duration = 8, expiration = 9.2 } }
        sb.now = 1.25
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.frenzy_badge.text.shown, false, "a client without a count shows no number")

        -- Off-gates: neither badge scans (the 14c all-off tick already pins the zero
        -- aura reads; this pins the per-widget hides).
        sb.class_db.hunter_bw_badge_enabled = false
        sb.class_db.hunter_frenzy_stacks_enabled = false
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.bw_badge.shown, false, "the BW option off hides the badge")
        eq(ui.frenzy_badge.shown, false, "the Frenzy option off hides the badge")
    end

    -- 14j) Readiness forces the Rapid Fire scan throttle (the reference's
    -- ForceHunterRapidFireRefresh translated to this architecture).
    do
        local sb = build_ui({
            auras = { { name = "Rapid Fire", spell_id = 3045, duration = 15, expiration = 5 } },
        })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        eq(ui.rapid_fire_bar.shown, true, "the Rapid Fire bar shows before the refresh")
        -- The aura drops; inside the 0.1 s throttle the bar keeps its state.
        sb.auras = nil
        sb.now = 0.05
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.rapid_fire_bar.shown, true, "the throttled tick keeps the stale bar")
        -- Readiness forces the next scan immediately.
        ui.force_rapid_fire_refresh(sb.ST)
        eq(ui.rf_scan_at, nil, "the forced refresh clears the scan throttle")
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.rapid_fire_bar.shown, false, "the forced tick sees the dropped aura")
    end
        -- 14k) H1 target warning: option gate, show truth, unknown hides.
    do
        local function built_ui(opts)
            local sb = build_ui(opts)
            sb.ST.HUNTER.post_init(sb.ST)
            sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
            return sb
        end

        -- The widget is built with the set and starts hidden.
        do
            local sb = built_ui({ ranged_start = 0, ranged_speed = 3.0 })
            check(sb.st.hunter_ui.target_warning ~= nil, "H1: the warning label is built")
            eq(sb.st.hunter_ui.target_warning:IsShown(), false, "H1: the label starts hidden")
        end

        -- Off (nil = off): no unit reads at all, even while targeted.
        do
            local sb = built_ui({
                ranged_start = 0, ranged_speed = 3.0,
                unit_exists = function() error("H1: the disabled widget must not read units") end,
                unit_is_unit = function() error("H1: the disabled widget must not read units") end,
            })
            local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
            check(ok, "H1: the disabled widget ticks cleanly (" .. tostring(err) .. ")")
            eq(sb.st.hunter_ui.target_warning:IsShown(), false, "H1: nil = off hides the label")
        end

        -- On and targeted: shown.
        do
            local sb = built_ui({
                ranged_start = 0, ranged_speed = 3.0,
                target_warning_enabled = true,
                unit_exists = function() return true end,
                unit_is_unit = function() return true end,
            })
            sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
            eq(sb.st.hunter_ui.target_warning:IsShown(), true, "H1: targeted shows the label")
        end

        -- On but looking elsewhere, or unknown: hidden.
        do
            local sb = built_ui({
                ranged_start = 0, ranged_speed = 3.0,
                target_warning_enabled = true,
                unit_exists = function() return true end,
                unit_is_unit = function() return false end,
            })
            sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
            eq(sb.st.hunter_ui.target_warning:IsShown(), false, "H1: not targeted hides the label")
            local sb2 = built_ui({
                ranged_start = 0, ranged_speed = 3.0,
                target_warning_enabled = true,
            })
            sb2.ST.HUNTER.on_bar_update(sb2.ST, "ranged")
            eq(sb2.st.hunter_ui.target_warning:IsShown(), false, "H1: unknown hides the label")
        end
    end

    -- Readiness 2x readout (hunter_open §1): the same RF bar + label, toggle-gated
    -- nil = off (no new widget, so the build census holds).
    do
        local ui_sb = build_ui()
        ui_sb.ST.HUNTER.post_init(ui_sb.ST)
        ui_sb.ST.HUNTER.on_spellcast_succeeded(ui_sb.ST, "player", nil, 23989)
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        local rf = ui_sb.st.hunter_ui.rapid_fire_bar
        check(rf.shown == false, "readiness: the unset toggle hides the bar with no aura (legacy)")
        ui_sb.class_db.hunter_readiness_badge_enabled = true
        ui_sb.now = 0.2
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        check(rf.shown == true, "readiness: the toggle on shows the bar while the window is live")
        eq(rf.label.text, "2x", "readiness: the bar reads 2x while the window is live")
        -- A live RF aura hands the bar back to the countdown.
        ui_sb.auras = { { name = "Rapid Fire", spell_id = 3045, duration = 15, expiration = 15 } }
        ui_sb.now = 5
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        eq(rf.label.text, "10s", "readiness: a live RF aura restores the countdown")
        -- An elapsed window hides the bar again (no aura).
        ui_sb.auras = nil
        ui_sb.now = 61
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        check(rf.shown == false, "readiness: an elapsed window hides the bar")
    end

    -- OOM Viper badge (hunter_open §2): lazily created only while enabled (nil =
    -- off creates nothing, so the build census holds), VIPER text while OOM.
    do
        local ui_sb = build_ui({ mana = { cur = 3, max = 100 }, known_spells = { [34074] = true } })
        ui_sb.ST.HUNTER.post_init(ui_sb.ST)
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        eq(ui_sb.st.hunter_ui.oom_badge, nil, "OOM: the unset toggle creates no widget (census holds)")
        ui_sb.class_db.hunter_oom_viper_badge_enabled = true
        ui_sb.now = 0.3
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        local badge = ui_sb.st.hunter_ui.oom_badge
        check(badge ~= nil, "OOM: the enabled tick creates the badge lazily")
        check(badge.shown == true, "OOM: low mana shows the badge")
        eq(badge.text.text, "VIPER", "OOM: the badge prompts the swap")
        eq(badge.text.font and badge.text.font[2], 10,
            "OOM v230: lazy 20px badge text defaults to 10px (fits inside the icon)")
        -- An active Viper hides the badge; high or unknown mana hides it too.
        ui_sb.auras = { { name = "Aspect of the Viper", spell_id = 34074, duration = 60, expiration = 100 } }
        ui_sb.now = 0.6
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        check(badge.shown == false, "OOM: an active Viper hides the badge")
        local rich = build_ui({ mana = { cur = 80, max = 100 }, known_spells = { [34074] = true } })
        rich.ST.HUNTER.post_init(rich.ST)
        rich.class_db.hunter_oom_viper_badge_enabled = true
        rich.ST.HUNTER.on_bar_update(rich.ST, "ranged")
        check(rich.st.hunter_ui.oom_badge == nil or rich.st.hunter_ui.oom_badge.shown == false,
            "OOM: high mana never shows the badge")
        local strange = build_ui({ known_spells = { [34074] = true } })
        strange.ST.HUNTER.post_init(strange.ST)
        strange.class_db.hunter_oom_viper_badge_enabled = true
        strange.ST.HUNTER.on_bar_update(strange.ST, "ranged")
        check(strange.st.hunter_ui.oom_badge == nil or strange.st.hunter_ui.oom_badge.shown == false,
            "OOM: unknown mana never shows the badge")
    end

    -- LnL trap-proc badge (hunter_open §1): lazily created only while enabled
    -- (nil = off creates nothing, so the build census holds), LnL text while
    -- the trap-proc window is live.
    do
        local ui_sb = build_ui()
        ui_sb.auras = { { name = "Lock and Load", spell_id = 56344, duration = 22, expiration = 20 } }
        ui_sb.ST.HUNTER.post_init(ui_sb.ST)
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        eq(ui_sb.st.hunter_ui.lnl_badge, nil, "LnL: the unset toggle creates no widget (census holds)")
        ui_sb.class_db.hunter_lnl_badge_enabled = true
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        local badge = ui_sb.st.hunter_ui.lnl_badge
        check(badge ~= nil, "LnL: the enabled tick creates the badge lazily")
        check(badge.shown == true, "LnL: a live proc window shows the badge")
        eq(badge.text.text, "LnL", "LnL: the badge names the window")
        -- A spent window hides the badge again (past the rescan interval so the
        -- throttled probe re-reads).
        ui_sb.auras = {}
        ui_sb.now = 1
        ui_sb.ST.HUNTER.on_bar_update(ui_sb.ST, "ranged")
        check(badge.shown == false, "LnL: a spent window hides the badge")
    end

    -- Trap badge (hunter_wa_map §6 placed-phase display, nil = off):
    -- lazily created only while enabled (nil = off creates no widget, so the
    -- build census holds); countdown while a trap is armed.
    do
        local tui = build_ui()
        tui.ST.HUNTER.post_init(tui.ST)
        tui.ST.HUNTER.on_spellcast_succeeded(tui.ST, "player", nil, 1499)
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        eq(tui.st.hunter_ui.trap_badge, nil, "trap badge: the unset toggle creates no widget (census holds)")
        tui.class_db.hunter_trap_badge_enabled = true
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        local tbadge = tui.st.hunter_ui.trap_badge
        check(tbadge ~= nil, "trap badge: the enabled tick creates the badge lazily")
        check(tbadge.shown == true, "trap badge: an armed trap shows the badge")
        eq(tbadge.text.text, "60s", "trap badge: the countdown reads whole seconds")
        -- The throttled re-poll counts down; an expired window hides the badge.
        tui.now = 1
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        eq(tbadge.text.text, "59s", "trap badge: the re-poll counts down")
        tui.now = 61
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        check(tbadge.shown == false, "trap badge: an expired window hides the badge")
        -- Off again hides; unknown (no trap) hides too.
        tui.class_db.hunter_trap_badge_enabled = nil
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        check(tbadge.shown == false, "trap badge: the toggle off hides the badge")
        -- P2: the badge tick expires the tracker even while the badge is off.
        tui.ST.HUNTER.on_spellcast_succeeded(tui.ST, "player", nil, 1499)
        check(tui.ST.hunter_trap ~= nil, "P2 trap badge tick: the re-armed trap tracks")
        tui.now = 200
        tui.ST.HUNTER.on_bar_update(tui.ST, "ranged")
        eq(tui.ST.hunter_trap, nil, "P2 trap badge tick: expiry clears the tracker with the badge disabled")
    end

    -- Pet-low Mend badge (audit228_debuffs_topend §8): SHIPPED ON nil-safe
    -- (explicit false hides; nil/true show - deliberate difference from the
    -- BW/Frenzy == true opt-in siblings, this badge paints only at/below the
    -- health threshold). Lazy-created on the first low tick (a healthy first
    -- tick creates nothing, census holds), MEND text + Mend icon + glow while
    -- low; healthy/no-pet/dead/unknown-secret all hide (the state field
    -- distinguishes unknown from no-pet even though both paint hidden).
    do
        -- Census shape under shipped-on: a healthy first tick creates no widget.
        local hb = build_ui({ pet_health = { cur = 90, max = 100 } })
        hb.ST.HUNTER.post_init(hb.ST)
        hb.ST.HUNTER.on_bar_update(hb.ST, "ranged")
        eq(hb.st.hunter_ui.pet_low_badge, nil, "pet-low: a healthy shipped-on tick creates no widget (census holds)")
        eq(hb.st.hunter_ui.pet_low_state, "healthy", "pet-low: nil toggle runs the logic (healthy at 90%)")

        local pb = build_ui({ pet_health = { cur = 40, max = 100 } })
        pb.ST.HUNTER.post_init(pb.ST)
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        local badge = pb.st.hunter_ui.pet_low_badge
        check(badge ~= nil, "pet-low: the nil toggle is shipped-on (low tick creates the badge lazily)")
        if badge then
            check(badge.shown == true, "pet-low: nil toggle + 40% pet health shows the badge")
            eq(badge.text.text, "MEND", "pet-low: the badge names the Mend Pet action")
            eq(badge.tex.texture, "icon_13544", "pet-low: the badge icon is Mend Pet")
            check(badge.glow.shown == true, "pet-low: the glow shows under threshold")
        end
        eq(pb.st.hunter_ui.pet_low_state, "low", "pet-low: nil toggle state is low (active, not off)")
        near(pb.st.hunter_ui.pet_low_pct, 0.4, "pet-low: pct reads 0.4")

        -- Boundary: exactly at the default 50% threshold is low (at or below).
        pb.pet_health.cur = 50
        pb.now = 0.3
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "low", "pet-low: exactly 50% is low (at-or-below)")

        -- Healthy hides.
        pb.pet_health.cur = 80
        pb.now = 0.6
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "healthy", "pet-low: 80% reads healthy")
        check(badge.shown == false, "pet-low: healthy hides the badge")
        check(badge.glow.shown == false, "pet-low: healthy hides the glow")

        -- Custom threshold: 40% is healthy under a 25% threshold key.
        pb.pet_health.cur = 40
        pb.class_db.hunter_pet_low_threshold = 0.25
        pb.now = 0.9
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "healthy", "pet-low: 40% is healthy under a 0.25 threshold")
        check(badge.shown == false, "pet-low: custom threshold hides the badge")
        pb.class_db.hunter_pet_low_threshold = nil

        -- No pet (zero max) hides with the no-pet state, never a Mend cue.
        pb.pet_health = { cur = 0, max = 0 }
        pb.now = 1.2
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "no_pet", "pet-low: zero max reads no-pet")
        check(badge.shown == false, "pet-low: no pet hides the badge")

        -- Dead pet (zero current, positive max) hides: Mend cannot heal it.
        pb.pet_health = { cur = 0, max = 100 }
        pb.now = 1.5
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "dead", "pet-low: zero current reads dead")
        check(badge.shown == false, "pet-low: a dead pet hides the badge")

        -- Unknown (nil reads, the compat secret degradation) hides as unknown,
        -- distinct from no-pet, and never paints a fake-low badge.
        pb.pet_health = {}
        pb.now = 1.8
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "unknown", "pet-low: nil health reads unknown")
        check(badge.shown == false, "pet-low: unknown hides the badge")

        -- Secret-marker reads degrade through real compat to nil => unknown.
        local sentinel = {}
        pb.secret_marker = sentinel
        pb.pet_health = { cur = 40, max = sentinel }
        pb.now = 2.1
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "unknown", "pet-low: secret max degrades to unknown via compat")
        check(badge.shown == false, "pet-low: secret read never paints fake-low")
        pb.secret_marker = nil

        -- Explicit true is active (the ==true case stays on).
        pb.pet_health = { cur = 40, max = 100 }
        pb.class_db.hunter_pet_low_badge_enabled = true
        pb.now = 2.4
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "low", "pet-low: explicit true reads low (active)")
        check(badge.shown == true, "pet-low: explicit true shows the badge at low health")

        -- Explicit false is the only off state.
        pb.pet_health = { cur = 10, max = 100 }
        pb.class_db.hunter_pet_low_badge_enabled = false
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "off", "pet-low: explicit false reads off")
        check(badge.shown == false, "pet-low: explicit false hides the badge at low health")

        -- Clearing back to nil re-activates (shipped-on), it does not stay off.
        pb.class_db.hunter_pet_low_badge_enabled = nil
        pb.now = 2.7
        pb.ST.HUNTER.on_bar_update(pb.ST, "ranged")
        eq(pb.st.hunter_ui.pet_low_state, "low", "pet-low: nil after false re-activates (low)")
        check(badge.shown == true, "pet-low: nil after false shows the badge again")
    end

    -- Pet-happiness FEED badge (audit228_reminders §5A/§8 #1): SHIPPED ON
    -- nil-safe (explicit false hides), paints only at happiness 1 (Mad) with
    -- the client-reported damage percentage; neutral/happy/no-pet/unknown/
    -- out-of-domain all hide. Lazy-created on the first Mad tick.
    do
        -- Census shape under shipped-on: a happy first tick creates no widget.
        local hb = build_ui({ pet_happiness = { happiness = 3, damage = 0, loyalty = 0 } })
        hb.ST.HUNTER.post_init(hb.ST)
        hb.ST.HUNTER.on_bar_update(hb.ST, "ranged")
        eq(hb.st.hunter_ui.pet_feed_badge, nil, "pet-feed: a happy shipped-on tick creates no widget (census holds)")
        eq(hb.st.hunter_ui.pet_feed_state, "ok", "pet-feed: nil toggle runs the logic (happy reads ok)")

        local fb = build_ui({ pet_happiness = { happiness = 1, damage = -25, loyalty = 0 } })
        fb.ST.HUNTER.post_init(fb.ST)
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        local badge = fb.st.hunter_ui.pet_feed_badge
        check(badge ~= nil, "pet-feed: the Mad tick creates the badge lazily")
        if badge then
            check(badge.shown == true, "pet-feed: happiness 1 (Mad) shows the badge")
            eq(badge.text.text, "FEED -25%", "pet-feed: the badge names the feed action with the client damage percentage")
            eq(badge.tex.texture, "icon_1584", "pet-feed: the badge icon is Feed Pet")
            check(badge.glow.shown == true, "pet-feed: the glow shows while Mad")
        end
        eq(fb.st.hunter_ui.pet_feed_state, "mad", "pet-feed: state reads mad at happiness 1")
        eq(fb.st.hunter_ui.pet_feed_happiness, 1, "pet-feed: happiness reads 1")
        eq(fb.st.hunter_ui.pet_feed_damage, -25, "pet-feed: damage percentage passes through")

        -- Neutral hides.
        fb.pet_happiness = { happiness = 2, damage = 0, loyalty = 0 }
        fb.now = 0.3
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "ok", "pet-feed: happiness 2 (Neutral) reads ok")
        check(badge.shown == false, "pet-feed: Neutral hides the badge")

        -- Mad with no damage answer paints plain FEED (never an invented number).
        fb.pet_happiness = { happiness = 1 }
        fb.now = 0.6
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "mad", "pet-feed: Mad without a damage answer still reads mad")
        eq(badge.text.text, "FEED", "pet-feed: no damage answer paints plain FEED")
        check(badge.shown == true, "pet-feed: Mad without a damage answer shows the badge")

        -- No pet (nil answer) hides as unknown, never a fake FEED cue.
        fb.pet_happiness = nil
        fb.now = 0.9
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "unknown", "pet-feed: nil happiness reads unknown")
        check(badge.shown == false, "pet-feed: unknown hides the badge")

        -- Out-of-domain happiness hides as unknown (Blizzard hides it too).
        fb.pet_happiness = { happiness = 0, damage = -25 }
        fb.now = 1.2
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "unknown", "pet-feed: happiness 0 reads unknown (out of domain)")
        check(badge.shown == false, "pet-feed: out-of-domain hides the badge")

        -- Secret-marker reads degrade through real compat to unknown.
        local sentinel = {}
        fb.secret_marker = sentinel
        fb.pet_happiness = { happiness = sentinel, damage = -25 }
        fb.now = 1.5
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "unknown", "pet-feed: secret happiness degrades to unknown via compat")
        check(badge.shown == false, "pet-feed: secret read never paints fake FEED")
        fb.secret_marker = nil

        -- Explicit false is the only off state; nil re-activates (shipped-on).
        fb.pet_happiness = { happiness = 1, damage = -25 }
        fb.class_db.hunter_pet_feed_badge_enabled = false
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "off", "pet-feed: explicit false reads off")
        check(badge.shown == false, "pet-feed: explicit false hides the badge while Mad")
        fb.class_db.hunter_pet_feed_badge_enabled = nil
        fb.now = 1.8
        fb.ST.HUNTER.on_bar_update(fb.ST, "ranged")
        eq(fb.st.hunter_ui.pet_feed_state, "mad", "pet-feed: nil after false re-activates (mad)")
        check(badge.shown == true, "pet-feed: nil after false shows the badge again")
        -- Pet-low untouched by the feed gate.
        eq(fb.st.hunter_ui.pet_low_state, "unknown", "pet-feed: pet-low state is independent (no pet-health fixture)")
    end

    -- S2 (audit228 polish): icon ladders carry the is_secret belt — a secret
    -- first-ladder icon is never painted (ladder falls through), and the ammo
    -- badge icon degrades through compat's GetItemIcon belt to no texture.
    do
        local mb = build_ui({ pet_health = { cur = 40, max = 100 } })
        mb.secret_marker = "icon_13544"
        mb.ST.HUNTER.post_init(mb.ST)
        mb.ST.HUNTER.on_bar_update(mb.ST, "ranged")
        local mbadge = mb.st.hunter_ui.pet_low_badge
        check(mbadge ~= nil and mbadge.shown == true, "S2 mend ladder: low tick still shows the badge")
        if mbadge then
            eq(mbadge.text.text, "MEND", "S2 mend ladder: text face unaffected")
            check(mbadge.tex.texture ~= "icon_13544", "S2 mend ladder: secret Mend icon never reaches SetTexture")
        end
        local fb2 = build_ui({ pet_happiness = { happiness = 1, damage = -25, loyalty = 0 } })
        fb2.secret_marker = "icon_1584"
        fb2.ST.HUNTER.post_init(fb2.ST)
        fb2.ST.HUNTER.on_bar_update(fb2.ST, "ranged")
        local fbadge = fb2.st.hunter_ui.pet_feed_badge
        check(fbadge ~= nil and fbadge.shown == true, "S2 feed ladder: Mad tick still shows the badge")
        if fbadge then
            check(fbadge.tex.texture ~= "icon_1584", "S2 feed ladder: secret Feed icon never reaches SetTexture")
        end
        local ab2 = build_ui({ ammo = true, ammo_slot = 18042, item_counts = { [18042] = 250 } })
        ab2.secret_marker = "itemicon_18042"
        ab2.ST.HUNTER.post_init(ab2.ST)
        ab2.ST.HUNTER.on_bar_update(ab2.ST, "ranged")
        local abadge = ab2.st.hunter_ui.ammo_badge
        check(abadge ~= nil and abadge.shown == true, "S2 ammo icon: badge still shows on a known count")
        if abadge then
            eq(abadge.text.text, "250", "S2 ammo icon: count text unaffected")
            check(abadge.tex.texture ~= "itemicon_18042", "S2 ammo icon: secret item icon degrades via compat (never SetTexture(secret))")
        end
    end

    -- Ammo count badge (audit228_reminders §5B/§8 #4): SHIPPED ON nil-safe,
    -- plain slot-0 item count (never derived shots); nil count hides as
    -- unknown (never fake 0); a real answered 0 renders as the low "0".
    do
        local ab = build_ui({ ammo = true, ammo_slot = 18042,
            item_counts = { [18042] = 250 } })
        ab.ST.HUNTER.post_init(ab.ST)
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        local badge = ab.st.hunter_ui.ammo_badge
        check(badge ~= nil, "ammo: the ready tick creates the badge lazily")
        if badge then
            check(badge.shown == true, "ammo: a known count shows the badge")
            eq(badge.text.text, "250", "ammo: the badge shows the plain item count")
            eq(badge.tex.texture, "itemicon_18042", "ammo: the badge icon is the counted item")
            check(badge.glow.shown == false, "ammo: 250 above the default low threshold paints no glow")
        end
        eq(ab.st.hunter_ui.ammo_state, "ready", "ammo: slot-0 count reads ready")
        eq(ab.st.hunter_ui.ammo_count, 250, "ammo: count reads 250")
        eq(ab.st.hunter_ui.ammo_low, false, "ammo: 250 is not low under the default threshold")

        -- Below/at the default threshold (100) the glow low state paints.
        ab.item_counts = { [18042] = 42 }
        ab.now = 0.3
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(badge.text.text, "42", "ammo: the count re-reads at the throttled poll")
        eq(ab.st.hunter_ui.ammo_low, true, "ammo: 42 is low under the default threshold")
        check(badge.glow.shown == true, "ammo: low count shows the glow")

        ab.item_counts = { [18042] = 100 }
        ab.now = 0.6
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_low, true, "ammo: exactly 100 is low (at-or-below)")

        -- A real answered zero renders as "0" low - distinguished from nil.
        ab.item_counts = { [18042] = 0 }
        ab.now = 0.9
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "ready", "ammo: an answered 0 reads ready (not unknown)")
        eq(ab.st.hunter_ui.ammo_count, 0, "ammo: an answered 0 reads as count 0")
        eq(badge.text.text, "0", "ammo: an answered 0 renders as 0")
        eq(ab.st.hunter_ui.ammo_low, true, "ammo: 0 is low")
        check(badge.shown == true, "ammo: an answered 0 shows the badge")

        -- Nil count (API cannot answer) hides as unknown, never a fake 0.
        ab.item_counts = {}
        ab.now = 1.2
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "unknown", "ammo: nil count reads unknown")
        eq(ab.st.hunter_ui.ammo_count, nil, "ammo: nil count stores no count")
        check(badge.shown == false, "ammo: nil count hides the badge (never fake 0)")

        -- Secret count degrades through real compat to unknown.
        local sentinel = {}
        ab.secret_marker = sentinel
        ab.item_counts = { [18042] = sentinel }
        ab.now = 1.5
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "unknown", "ammo: secret count degrades to unknown via compat")
        check(badge.shown == false, "ammo: secret count never paints fake 0")
        ab.secret_marker = nil

        -- Custom low threshold key: 42 is not low under a 10 threshold.
        ab.item_counts = { [18042] = 42 }
        ab.class_db.hunter_ammo_low_threshold = 10
        ab.now = 1.8
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_low, false, "ammo: 42 is not low under a custom 10 threshold")
        check(badge.glow.shown == false, "ammo: custom threshold hides the glow")
        ab.class_db.hunter_ammo_low_threshold = nil

        -- Slot 0 empty: the 18042 fallback answers only on a positive count.
        ab.ammo_slot = nil
        ab.item_counts = { [18042] = 77 }
        ab.now = 2.1
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "ready", "ammo: slot-0 empty falls back to the 18042 count")
        eq(ab.st.hunter_ui.ammo_count, 77, "ammo: fallback count reads 77")
        eq(badge.text.text, "77", "ammo: fallback count paints")
        ab.item_counts = { [18042] = 0 }
        ab.now = 2.4
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "no_ammo", "ammo: slot-0 empty + zero 18042 reads no-ammo (never fake low)")
        check(badge.shown == false, "ammo: no-ammo hides the badge")

        -- Explicit false is the only off state; nil re-activates (shipped-on).
        ab.ammo_slot = 18042
        ab.item_counts = { [18042] = 5 }
        ab.class_db.hunter_ammo_badge_enabled = false
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "off", "ammo: explicit false reads off")
        check(badge.shown == false, "ammo: explicit false hides the badge")
        ab.class_db.hunter_ammo_badge_enabled = nil
        ab.now = 2.7
        ab.ST.HUNTER.on_bar_update(ab.ST, "ranged")
        eq(ab.st.hunter_ui.ammo_state, "ready", "ammo: nil after false re-activates (ready)")
        check(badge.shown == true, "ammo: nil after false shows the badge again")
    end

    -- 14l) Shot cast guard (operator ruling 2026-10-25: NO hunter shot may ever restart
    -- the melee hands, at any range). The engine resets both melee hands when a tracked
    -- cast completes (LibClassicSwingTimerAPI.lua:596-604); the vendored lib is
    -- upstream-clean, so the guard is entirely ours. It arms the engine's own
    -- `preventSwingReset` for every hunter shot id in the module's own tables, with no
    -- in-melee exception.
    do
        local function stub_engine()
            local unit = {
                casting = false, lastCastSpellId = nil, lastCastName = nil,
                preventSwingReset = false, auraPreventSwingReset = false,
            }
            local lib = {
                getUnit = function(_, id)
                    if id == "player" then
                        return unit
                    end
                end,
            }
            return lib, unit
        end

        -- No engine (Retail's inert stand-in, Forever's source): never touches anything.
        do
            local sb = build_ui({})
            sb.ST.swing_engine = "inert-standin"
            local ok, err = pcall(sb.ST.HUNTER.suppress_shot_melee_reset, sb.ST)
            check(ok, "guard: no engine never throws (" .. tostring(err) .. ")")
            eq(sb.ST.hunter_shot_guard_count, nil, "guard: no engine arms nothing")
        end

        -- Classical engine, no cast live: the early exit writes nothing.
        do
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
            eq(unit.preventSwingReset, false, "guard: no live cast arms nothing")
            eq(sb.ST.hunter_shot_guard_count, nil, "guard: no live cast counts nothing")
        end

        -- Every hunter shot id in the module's own tables arms the flag. These are the
        -- ids the cast path can report (Auto/Steady/Aimed/Multi/Arcane/Serpent/Kill/
        -- Chimera/Explosive); a non-shot cast never does.
        do
            local shot_ids = { 75, 34120, 19434, 2643, 3044, 1978, 53351, 53209, 53301 }
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            unit.casting = true
            for i = 1, #shot_ids do
                unit.preventSwingReset = false
                unit.lastCastSpellId = shot_ids[i]
                unit.lastCastName = nil
                sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
                eq(unit.preventSwingReset, true,
                    "guard: shot " .. tostring(shot_ids[i]) .. " arms the flag")
            end
            eq(sb.ST.hunter_shot_guard_count, #shot_ids, "guard: every shot arm is counted")
        end

        -- The ruling removed the in-melee exception: the shot arms at ANY range.
        do
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            sb.ST.in_melee_range = true
            unit.casting = true
            unit.lastCastSpellId = 75
            unit.lastCastName = "Auto Shot"
            sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
            eq(unit.preventSwingReset, true, "guard: an in-melee shot still arms (no exception)")
            eq(sb.ST.hunter_shot_guard_count, 1, "guard: the in-melee arm is counted")
        end

        -- A cast that is not a hunter shot is left to the engine.
        do
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            unit.casting = true
            unit.lastCastSpellId = 5384 -- Feign Death, not a shot
            unit.lastCastName = "Feign Death"
            sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
            eq(unit.preventSwingReset, false, "guard: a non-shot cast is not touched")
        end

        -- The event arm: UNIT_SPELLCAST_START for a shot arms before SUCCEEDED, which
        -- is the only way an instant shot can be covered.
        do
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            sb.ST.interfaces_are_initialised = true
            sb.ST.HUNTER.on_spellcast_event(sb.ST, "UNIT_SPELLCAST_START", "player", "g", 2643)
            eq(unit.preventSwingReset, true, "guard event: Multi-Shot START arms the flag")
            unit.preventSwingReset = false
            sb.ST.HUNTER.on_spellcast_event(sb.ST, "UNIT_SPELLCAST_START", "player", "g", 5384)
            eq(unit.preventSwingReset, false, "guard event: a non-shot START arms nothing")
            sb.ST.HUNTER.on_spellcast_event(sb.ST, "UNIT_SPELLCAST_START", "target", "g", 2643)
            eq(unit.preventSwingReset, false, "guard event: a non-player START arms nothing")
        end

        -- The localized-name fallback: an id-less lib reading still matches Auto Shot.
        do
            local lib, unit = stub_engine()
            local sb = build_ui({ swing_lib = lib })
            sb.ST.swing_engine = "vendored-lib"
            unit.casting = true
            unit.lastCastSpellId = nil
            unit.lastCastName = "Auto Shot"
            sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
            eq(unit.preventSwingReset, true, "guard: the name form matches Auto Shot")
        end

        -- No library at all: the cached lookup stays nil and the guard is a no-op.
        do
            local sb = build_ui({})
            sb.ST.swing_engine = "vendored-lib"
            local ok, err = pcall(sb.ST.HUNTER.suppress_shot_melee_reset, sb.ST)
            check(ok, "guard: a missing library never throws (" .. tostring(err) .. ")")
            eq(sb.ST.HUNTER.swing_unit_cache, nil, "guard: no unit is cached without a library")
        end
    end

    -- 14m) Shot cast guard against the REAL vendored engine (lesson 11: a proof for
    -- an engine contract runs the SHIPPED library, not a fixture). Three legs:
    --   (1) the defect is real: START(75)+SUCCEEDED(75) restarts mainhand AND offhand,
    --   (2) the guard kills exactly that: with the class hook armed, only ranged fires,
    --   (3) a Steady Shot cast fires nothing (the lib's own BCC exemption), so the guard
    --       is not papering over a lib that never reset.
    do
        local function real_engine()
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
            env._G = env
            env.strmatch = string.match
            local real_xpcall = xpcall
            env.xpcall = function(f, errfunc, ...)
                local a = { n = select("#", ...), ... }
                return real_xpcall(function() return f(unpack(a, 1, a.n)) end, errfunc)
            end
            env.geterrorhandler = function() return function(e) return e end end
            env.WOW_PROJECT_ID = 5
            env.WOW_PROJECT_CLASSIC = 2
            env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
            env.WOW_PROJECT_WRATH_CLASSIC = 11
            env.WOW_PROJECT_CATACLYSM_CLASSIC = 14
            env.WOW_PROJECT_MISTS_CLASSIC = 19
            env.WOW_PROJECT_MAINLINE = 1
            env.LE_EXPANSION_LEVEL_CURRENT = 1
            env.LE_EXPANSION_BURNING_CRUSADE = 1
            env.LE_EXPANSION_WRATH_OF_THE_LICH_KING = 2
            env.LE_EXPANSION_CATACLYSM = 3
            env.LE_EXPANSION_MISTS_OF_PANDARIA = 4
            env.GetTimePreciseSec = function() return 100 end
            env.GetTimeBase = function() return 100 end
            env.UnitGUID = function(unit)
                if unit == "player" then return "Player-0001" end
                if unit == "target" then return "Target-0001" end
            end
            env.GetPlayerInfoByGUID = function() return "Hunter", "HUNTER" end
            env.UnitAttackSpeed = function() return 2.6, 1.7 end
            env.UnitRangedDamage = function() return 3.0 end
            env.UnitAura = function() return nil end
            env.UnitIsPlayer = function() return false end
            env.GetSpellInfo = function(id)
                local names = { [75] = "Auto Shot", [34120] = "Steady Shot" }
                if names[id] then
                    return names[id], "", "icon_" .. id, 0, 0, 0, id
                end
                return nil
            end
            env.GetSpellCooldown = function() return 0, 0, 0 end
            env.GetInventoryItemID = function() return nil end
            env.INVSLOT_RANGED = 18
            env.SPEED = "Speed"
            env.WorldFrame = {}
            env.CombatLogGetCurrentEventInfo = function() return nil end
            env.C_Timer = {
                After = function() return { Cancel = function() end } end,
                NewTimer = function()
                    local t = { cancelled = false }
                    function t:Cancel() self.cancelled = true end
                    function t:IsCancelled() return self.cancelled end
                    return t
                end,
                NewTicker = function() return { Cancel = function() end } end,
            }
            local lib_frame
            local function frame_stub()
                local f = { scripts = {} }
                function f:RegisterEvent() end
                function f:RegisterUnitEvent() end
                function f:SetScript(script, fn) self.scripts[script] = fn end
                function f:GetScript(script) return self.scripts[script] end
                function f:SetOwner() end
                function f:ClearLines() end
                function f:SetItemByID() end
                function f:NumLines() return 0 end
                return f
            end
            env.CreateFrame = function(kind)
                if kind == "GameTooltip" then return frame_stub() end
                lib_frame = lib_frame or frame_stub()
                return lib_frame
            end

            local stub = assert(loadfile(ROOT .. "Libs/LibStub/LibStub.lua"))
            setfenv(stub, env)
            stub("SwedgeTimer")
            local ch = assert(loadfile(ROOT .. "Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua"))
            setfenv(ch, env)
            ch("SwedgeTimer")
            local chunk = assert(loadfile(ROOT .. "Libs/LibClassicSwingTimerAPI/LibClassicSwingTimerAPI.lua"))
            setfenv(chunk, env)
            chunk("SwedgeTimer")

            local lib = env.LibStub("LibClassicSwingTimerAPI")
            lib:ADDON_LOADED("ADDON_LOADED", "SwedgeTimer")
            lib:PLAYER_ENTERING_WORLD("PLAYER_ENTERING_WORLD")
            local fired = {}
            -- The lib fires (unitId, speed, expiration, hand) for START/UPDATE and
            -- (unitId, hand) for STOP; the hand is the LAST argument in both shapes.
            local function record(event, ...)
                local args = { ... }
                local hand = args[#args]
                fired[#fired + 1] = (event:gsub("^.*SWING_TIMER_", "")) .. ":" .. tostring(hand)
            end
            lib.RegisterCallback(lib, "SWING_TIMER_START", record)
            lib.RegisterCallback(lib, "SWING_TIMER_UPDATE", record)
            lib.RegisterCallback(lib, "SWING_TIMER_STOP", record)
            local function reset() fired = {} end
            local function flat()
                local out = {}
                for i = 1, #fired do out[i] = fired[i] end
                return table.concat(out, ",")
            end
            return lib, reset, flat
        end

        local lib, reset_fired, flat = real_engine()
        local unit = lib:getUnit("player")

        -- (1) The defect, on the shipped engine.
        lib:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "g", 75)
        lib:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 75)
        local unguarded = flat()
        check(unguarded:find("START:mainhand", 1, true) ~= nil
            and unguarded:find("START:offhand", 1, true) ~= nil
            and unguarded:find("START:ranged", 1, true) ~= nil,
            "real engine: an unguarded Auto Shot restarts BOTH melee hands and ranged (got "
            .. unguarded .. ")")

        -- (2) The guard: the class tick hook on the same live cast, then the same
        -- SUCCEEDED. The operator ruling removed the range exception, so this arms at
        -- any distance (in_melee_range is irrelevant and deliberately not set).
        reset_fired()
        local sb = build_ui({ swing_lib = lib })
        sb.ST.swing_engine = "vendored-lib"
        lib:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "g", 75)
        sb.ST.HUNTER.suppress_shot_melee_reset(sb.ST)
        eq(unit.preventSwingReset, true, "real engine: the hook arms the engine's own flag")
        lib:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 75)
        local guarded = flat()
        eq(guarded:find("mainhand", 1, true), nil,
            "real engine: the armed guard leaves the mainhand alone (got " .. guarded .. ")")
        eq(guarded:find("offhand", 1, true), nil,
            "real engine: the armed guard leaves the offhand alone (got " .. guarded .. ")")
        check(guarded:find("START:ranged", 1, true) ~= nil,
            "real engine: the ranged cycle still starts (got " .. guarded .. ")")
        eq(unit.preventSwingReset, false, "real engine: the lib clears the flag at SUCCEEDED")

        -- (3) An instant shot (Multi-Shot): the stock lib resets both melee hands, and
        -- the EVENT arm (UNIT_SPELLCAST_START) is what covers it (no tick between
        -- START and SUCCEEDED on an instant).
        reset_fired()
        lib:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "g", 2643)
        lib:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 2643)
        local multi_unguarded = flat()
        check(multi_unguarded:find("START:mainhand", 1, true) ~= nil,
            "real engine: an unguarded Multi-Shot restarts the mainhand (got "
            .. multi_unguarded .. ")")
        reset_fired()
        sb.ST.interfaces_are_initialised = true
        lib:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "g", 2643)
        sb.ST.HUNTER.on_spellcast_event(sb.ST, "UNIT_SPELLCAST_START", "player", "g", 2643)
        eq(unit.preventSwingReset, true, "real engine: the event arm arms Multi-Shot")
        lib:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 2643)
        eq(flat(), "", "real engine: an armed Multi-Shot fires no swing event")

        -- (4) Steady Shot is exempt in the lib's own BCC table: nothing to guard.
        reset_fired()
        lib:UNIT_SPELLCAST_START("UNIT_SPELLCAST_START", "player", "g", 34120)
        lib:UNIT_SPELLCAST_SUCCEEDED("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 34120)
        eq(flat(), "", "real engine: an exempt Steady Shot cast fires no swing event")
    end

    -- 14n) HU-37 (audit P2): the visual set ticks from a hunter-installed hook that keeps
    -- running while the activity gate hides the ranged bar, so a cast / proc badge / range
    -- reading paints. The bar's own tick stays the single source while it is visible (no
    -- double tick). RED-FIRST: reverting to the ranged-tick-only wiring (no anchor hook)
    -- fails the "cast paints while the bar is hidden" leg below.
    do
        local sb = build_ui({
            ranged_start = -10, ranged_speed = 2,
            live_cast = { name = "Steady Shot", spell_id = 34120,
                start_ms = -500, end_ms = 1500 },
        })
        -- The profile-wide draw level is applied to the bar frame before the hunter UI
        -- builds: the tick host must start on the same layering (child creation then
        -- defaults to bar-level + 1, what the widgets had as the bar's children).
        sb.ranged_bar_frame.frame_level = 4
        sb.ST.HUNTER.post_init(sb.ST)
        local ui = sb.st.hunter_ui
        local host = ui.tick_host

        -- The host: the hand's anchor frame - bars.lua's per-hand top-level frame and
        -- the one hide_bar() never hides. The hook on it is hunter-installed.
        eq(host, sb.ranged_anchor, "HU-37: the tick rides the ranged hand's anchor frame")
        eq(host and host.parent, sb.env.UIParent,
            "HU-37: the tick host is the UIParent-owned anchor the gate cannot hide")
        eq(host and host.shown, true, "HU-37: the tick host is shown")
        check(host and type(host.scripts.OnUpdate) == "function",
            "HU-37: the anchor frame carries the hunter tick")
        eq(host and host.frame_level, 4,
            "HU-37: the tick host starts on the ranged bar's frame level")
        eq(ui.cast_frame.frame_level, 6,
            "HU-37: the cast bar keeps bar-level + 2 (its explicit level)")
        eq(ui.rapid_fire_bar.frame_level, 5,
            "HU-37: a widget keeps the bar-level + 1 it had as the bar's child")
        eq(ui.range_helper.frame_level, 5,
            "HU-37: the range helper keeps the bar-level + 1 it had as the bar's child")

        -- The widgets render from the anchor frame; the bar frame is only their anchor.
        eq(ui.cast_frame.parent, host, "HU-37: the cast bar parents to the tick host")
        eq(ui.range_helper.parent, host, "HU-37: the range helper parents to the tick host")
        eq(ui.rapid_fire_bar.parent, host,
            "HU-37: the Rapid Fire bar parents to the tick host")
        eq(ui.aspect_icon.parent, host, "HU-37: the aspect icon parents to the tick host")
        eq(ui.bw_badge.parent, host, "HU-37: the BW badge parents to the tick host")
        eq(ui.frenzy_badge.parent, host, "HU-37: the Frenzy badge parents to the tick host")
        local point, relative, relative_point = ui.cast_frame:GetPoint(1)
        eq(point, "BOTTOMLEFT", "HU-37: the cast bar keeps its point")
        eq(relative, sb.ranged_bar_frame,
            "HU-37: the cast bar still anchors to the ranged bar frame")
        eq(relative_point, "TOPLEFT", "HU-37: the cast bar keeps its relative point")

        -- The host mirrors the bar's effective layering, including a later option pass.
        sb.ranged_bar_frame.frame_level = 7
        tick_host(sb)
        eq(host and host.frame_level, 7,
            "HU-37: the tick host follows the bar's frame level")
        sb.ranged_bar_frame.frame_level = 4

        -- THE DEFECT: the activity gate hid the ranged bar (no shot receipt and no Auto
        -- Shot auto-repeat). The bar's tick cannot run; feed the ANCHOR TICK instead.
        sb.ranged_bar_frame:Hide()
        ui.cast_frame:Hide()
        tick_host(sb)
        eq(sb.ranged_bar_frame.shown, false,
            "HU-37: the anchor tick never resurrects the ranged bar (the gate owns it)")
        eq(ui.cast_frame.shown, true,
            "HU-37: a Steady Shot cast paints while the ranged bar is hidden")
        eq(ui.cast_frame.text.text, "Steady Shot 1.5",
            "HU-37: the hidden-bar cast carries the live cast's own label")
        eq(ui.cast_frame.tint.shown, true,
            "HU-37: the hidden-bar cast still paints its no-clip tint")
        eq(ui.rapid_fire_bar.width, 275,
            "HU-37: the Rapid Fire bar width still follows the ranged bar")
        eq(ui.range_helper.width, 7, "HU-37: the range helper keeps its width")
        local rf_point, rf_relative = ui.rapid_fire_bar:GetPoint(1)
        eq(rf_point, "BOTTOM", "HU-37: the Rapid Fire bar keeps its point")
        eq(rf_relative, ui.cast_frame,
            "HU-37: the Rapid Fire bar still stacks above the cast bar")
        local helper_bottom = ui.range_helper.points[2]
        eq(helper_bottom and helper_bottom.relative, sb.ranged_bar_frame,
            "HU-37: the range helper's bottom edge still reads the ranged bar")
        near(helper_bottom and helper_bottom.x, -3,
            "HU-37: the range helper keeps its gap")

        -- A proc badge and the range helper paint from the same anchor tick.
        sb.ST.has_attackable_target = true
        sb.in_range = { ["Auto Shot"] = 1 }
        sb.class_db.hunter_bw_badge_enabled = true
        sb.auras = {
            { name = "Bestial Wrath", spell_id = 19574, duration = 18, expiration = 18 },
        }
        sb.now = 0.5 -- past the 0.2 s badge scan throttle
        tick_host(sb)
        eq(ui.range_helper.shown, true,
            "HU-37: the range helper paints while the ranged bar is hidden")
        eq(ui.bw_badge.shown, true,
            "HU-37: a proc badge paints while the ranged bar is hidden")

        -- NO DOUBLE TICK: a visible bar that carries its own tick owns the frame; the
        -- anchor tick defers to it, which is the pre-fix wiring for the state it always
        -- had - so the set is updated exactly once per frame in both states.
        ui.cast_frame:Hide()
        sb.ranged_bar_frame.shown = true
        sb.ranged_bar_frame:SetScript("OnUpdate", function() end)
        tick_host(sb)
        eq(ui.cast_frame.shown, false,
            "HU-37: the anchor tick defers while the visible bar's own tick is live")
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.cast_frame.shown, true,
            "HU-37: the visible bar's tick still drives the set exactly as before")

        -- A visible bar WITHOUT its tick (a fixture build, or frames that came up
        -- without bring_up_hand) leaves the frame to the anchor tick, not blank.
        sb.ranged_bar_frame:SetScript("OnUpdate", nil)
        ui.cast_frame:Hide()
        tick_host(sb)
        eq(ui.cast_frame.shown, true,
            "HU-37: a visible bar with no tick leaves the frame to the anchor tick")

        -- ... and the anchor tick takes the very next frame the bar's tick stops running.
        ui.cast_frame:Hide()
        sb.ranged_bar_frame:Hide()
        tick_host(sb)
        eq(ui.cast_frame.shown, true,
            "HU-37: the anchor tick takes over the frame the bar's tick stops running")

        -- The CONFIGURED half of the visibility rule still hides the set: ignoring the
        -- activity gate must not surface what the user's own configuration hides.
        sb.class_db.class_enabled = false
        tick_host(sb)
        eq(ui.cast_frame.shown, false, "HU-37: the class switch-off hides the set")
        sb.class_db.class_enabled = true
        sb.ST.hand_show_condition_met = function() return false end
        tick_host(sb)
        eq(ui.cast_frame.shown, false,
            "HU-37: the hand's show rule hides the set while the bar is idle")
        sb.ST.hand_show_condition_met = function() return true end
        tick_host(sb)
        eq(ui.cast_frame.shown, true, "HU-37: a met show rule lets the set paint")
        sb.ST.check_bar_enable_settings = function() return false end
        tick_host(sb)
        eq(ui.cast_frame.shown, false, "HU-37: the hand/spec enable gate hides the set")
        sb.ST.check_bar_enable_settings = nil
        sb.ST.hand_show_condition_met = nil

        -- INERT: the ranged hand switched off after the build. The anchor hook keeps
        -- running (the anchor is never hidden) but the tick is a silent no-op: no
        -- engine reads at all.
        sb.ranged_available = false
        local cast_reads, aura_reads, range_reads =
            sb.calls.cast, sb.calls.aura, sb.calls.in_range
        local ok, err = pcall(tick_host, sb)
        check(ok, "HU-37: a disabled ranged hand leaves the anchor tick silent ("
            .. tostring(err) .. ")")
        eq(sb.calls.cast, cast_reads, "HU-37: the disabled hand reads no casts")
        eq(sb.calls.aura, aura_reads, "HU-37: the disabled hand reads no auras")
        eq(sb.calls.in_range, range_reads, "HU-37: the disabled hand reads no ranges")
        eq(ui.cast_frame.shown, false, "HU-37: the disabled hand hides the cast bar")
        sb.ranged_available = true

        -- INERT: no ranged hand state at all (a profile without the hand).
        local saved_ranged = sb.ST.ranged
        sb.ST.ranged = nil
        local ok2, err2 = pcall(tick_host, sb)
        check(ok2, "HU-37: a missing ranged hand leaves the anchor tick silent ("
            .. tostring(err2) .. ")")
        eq(ui.cast_frame.shown, false, "HU-37: no ranged hand hides the set")
        sb.ST.ranged = saved_ranged
    end

    -- 14n-ii) the anchor hook is guarded (H3, the power_bar/weave_range pattern): a
    -- throwing tick never escapes the OnUpdate, and after the shared quarantine
    -- threshold the hook uninstalls and the set hides instead of erroring every frame.
    do
        local sb = build_ui({ ranged_start = 0, ranged_speed = 2 })
        sb.ST.HUNTER.post_init(sb.ST)
        local ui = sb.st.hunter_ui
        local saved_update = ui.update
        ui.update = function() error("hunter ui tick exploded", 0) end
        sb.ranged_bar_frame:Hide()
        ui.cast_frame:Show()
        for _ = 1, 25 do
            tick_host(sb)
        end
        ui.update = saved_update
        eq(ui.tick_failures, 25, "HU-37: every throwing anchor tick is counted")
        eq(sb.ranged_anchor.scripts.OnUpdate, nil,
            "HU-37: the hook gives up after the shared quarantine threshold")
        eq(ui.cast_frame.shown, false, "HU-37: a quarantined tick hides the set")
    end

    -- 14n-i) Retail / disabled-ranged-hand shape: nothing is built, so no anchor hook is
    -- installed and nothing can tick (the first-wave inert contract).
    do
        local sb = build_ui({ ranged_available = false })
        local ok, err = pcall(sb.ST.HUNTER.post_init, sb.ST)
        check(ok, "HU-37: post_init without a ranged hand does not error ("
            .. tostring(err) .. ")")
        eq(sb.st.hunter_ui.ready, nil, "HU-37: the set stays unbuilt (Retail inert)")
        eq(sb.st.hunter_ui.tick_host, nil,
            "HU-37: no tick host is claimed for a disabled ranged hand")
        eq(sb.ranged_anchor.scripts.OnUpdate, nil,
            "HU-37: no hunter hook is installed on the anchor (nothing can tick)")
        eq(sb.calls.cast, 0, "HU-37: no casting reads are performed at all")
    end
end

--=========================================================================================
-- 15) New option keys: defaults and widgets exist in both directions
--=========================================================================================
do
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end

    local presets = read("config_presets.lua")
    local hunter_defaults = presets:match("ST%.HUNTER%.defaults%s*=%s*{(.-)ST%.MAGE%.defaults")
    check(hunter_defaults ~= nil, "the HUNTER defaults block is still found in config_presets.lua")
    hunter_defaults = hunter_defaults or ""

    local options = read("option_tables.lua")
    local hunter_opts = options:match(
        "function ST%.class_opts_funcs%.HUNTER%((.-)function ST%.class_opts_funcs%.")
    check(hunter_opts ~= nil, "the HUNTER options function is still found in option_tables.lua")
    hunter_opts = hunter_opts or ""

    local toggles = {
        "hunter_cast_bar_enabled", "hunter_range_helper_enabled",
        "hunter_rapid_fire_bar_enabled", "hunter_aspect_icon_enabled",
    }
    for i = 1, #toggles do
        local key = toggles[i]
        check(hunter_defaults:find(key .. "%s*=%s*true") ~= nil,
            key .. " ships true in the HUNTER defaults")
        local widget = hunter_opts:match("%f[%w_]" .. key .. "%s*=%s*{(.-)}")
        check(widget ~= nil and widget:find("type%s*=%s*\"toggle\"") ~= nil,
            key .. " is a toggle in the HUNTER options")
    end

    check(hunter_defaults:find("hunter_cast_bar_height%s*=%s*15%s*,") ~= nil,
        "hunter_cast_bar_height ships 15 in the HUNTER defaults")
    local height = hunter_opts:match("hunter_cast_bar_height%s*=%s*{(.-)}")
    check(height ~= nil and height:find("type%s*=%s*\"range\"") ~= nil,
        "hunter_cast_bar_height is a range widget in the HUNTER options")

    check(hunter_defaults:find(
        "hunter_cast_bar_color%s*=%s*{%s*1%s*,%s*1%s*,%s*1%s*,%s*1%s*}") ~= nil,
        "hunter_cast_bar_color ships the white 0-1 default in the HUNTER defaults")
    local color = hunter_opts:match("hunter_cast_bar_color%s*=%s*{(.-)}")
    check(color ~= nil and color:find("type%s*=%s*\"color\"") ~= nil,
        "hunter_cast_bar_color is a colour picker in the HUNTER options")
    check(color ~= nil and color:find("get%s*=%s*\"hunter_cast_color_getter\"") ~= nil
        and color:find("set%s*=%s*\"hunter_cast_color_setter\"") ~= nil,
        "the cast-bar colour uses the 0-1 storage get/set pair")

    -- 2026-12-13 colour fix: the ranged SWING fill ships the hunter class colour
    -- (the white sits on the Auto Shot cast bar instead); the panel desc points
    -- at both pickers. Behavioural/default pins live in
    -- tests/appearance_defaults_state.lua section 5d/9.
    check(hunter_defaults:find("bar_color_default%s*=%s*get_default_class_color%(\"HUNTER\",%s*1%)") ~= nil,
        "the ranged swing fill ships the hunter class colour in the HUNTER defaults")
    local autoshot_desc = hunter_opts:match("hunter_autoshot_desc%s*=%s*{(.-)\n%s*}") or ""
    check(autoshot_desc:find("type%s*=%s*\"description\"") ~= nil
        and autoshot_desc:find("WHITE") ~= nil
        and autoshot_desc:find("Background Appearance") ~= nil,
        "the HUNTER panel explains the white Auto Shot fill + background pickers")
end

--=========================================================================================
-- 16) Wrath/SoD spell-table hygiene: the new rank families resolve, the Era
--     Aimed table stays vanilla-only
--=========================================================================================
do
    local f = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
    local source = f:read("*a")
    f:close()

    local function strip_comments(text)
        local out, i, n, quote = {}, 1, #text, nil
        while i <= n do
            local c = text:sub(i, i)
            local two = text:sub(i, i + 1)
            if quote then
                out[#out + 1] = c
                if c == "\\" then
                    out[#out + 1] = text:sub(i + 1, i + 1)
                    i = i + 2
                else
                    if c == quote then quote = nil end
                    i = i + 1
                end
            elseif two == "--" then
                local _, level_end = text:find("^%-%-%[(=*)%[", i)
                if level_end then
                    local _, _, level = text:find("^%-%-%[(=*)%[", i)
                    local close = "]" .. level .. "]"
                    local stop = text:find(close, level_end, true)
                    i = (stop and (stop + #close - 1)) or (n + 1)
                else
                    local nl = text:find("\n", i)
                    i = nl or (n + 1)
                end
            else
                if c == '"' or c == "'" then quote = c end
                out[#out + 1] = c
                i = i + 1
            end
        end
        return table.concat(out)
    end

    local code = strip_comments(source)
    local function table_ids(name)
        local block = code:match("local%s+" .. name .. "%s*=%s*get_tab%s*%((.-)%)")
        check(type(block) == "string", "the " .. name .. " table is found in the source")
        block = block or ""
        local ids = {}
        for n in block:gmatch("%d+") do ids[tonumber(n)] = true end
        return ids
    end
    local function table_count(ids)
        local count = 0
        for _ in pairs(ids) do count = count + 1 end
        return count
    end

    local kill_shot = table_ids("kill_shot_ids")
    eq(table_count(kill_shot), 3, "the Kill Shot table holds both wotlk ids and the SoD rune")
    eq(kill_shot[53351], true, "the Kill Shot table keeps 53351")
    eq(kill_shot[34104], true, "the Kill Shot table keeps the older 34104")
    eq(kill_shot[409593], true, "the Kill Shot table keeps the SoD rune 409593 (the APL utility lane)")

    local chimera_wrath = table_ids("chimera_shot_wrath_ids")
    eq(table_count(chimera_wrath), 1, "the Wrath Chimera table holds its single id")
    eq(chimera_wrath[53209], true, "the Wrath Chimera table keeps 53209")

    local explosive = table_ids("explosive_shot_ids")
    eq(table_count(explosive), 3, "the Explosive table holds the base plus the downrank pair")
    eq(explosive[53301], true, "the Explosive table keeps 53301")
    eq(explosive[60052], true, "the Explosive table keeps the SIM-CONFIRMED R3 60052")
    eq(explosive[60053], true, "the Explosive table keeps the SIM-CONFIRMED R4 60053")

    local aimed_wrath = table_ids("aimed_shot_wrath_ids")
    eq(table_count(aimed_wrath), 2, "the Wrath Aimed table holds two ranks")
    eq(aimed_wrath[49050], true, "the Wrath Aimed table keeps 49050")
    eq(aimed_wrath[27065], true, "the Wrath Aimed table keeps the TBC 27065")

    local arcane = table_ids("arcane_shot_ids")
    eq(table_count(arcane), 4, "the Arcane table holds four ranks")
    eq(arcane[49045], true, "the Arcane table keeps 49045")
    eq(arcane[27019], true, "the Arcane table keeps the TBC 27019")
    eq(arcane[14287], true, "the Arcane table keeps the SoD/Forever 14287 (the APL utility lane)")
    eq(arcane[3044], true, "the Arcane table keeps rank 1 (the shot guard's low-level coverage)")

    local chimera_sod = table_ids("chimera_shot_sod_ids")
    eq(table_count(chimera_sod), 1, "the SoD Chimera table holds the rune id")
    eq(chimera_sod[409433], true, "the SoD Chimera table keeps 409433")

    -- The Era Aimed table stays vanilla-only: the Wrath ranks live in
    -- aimed_shot_wrath_ids, so the Era weave can never read a Wrath rank.
    local aimed = table_ids("aimed_shot_ids")
    eq(table_count(aimed), AIMED_RANKS, "the Era Aimed table still holds six ranks")
    check(aimed[49050] ~= true and aimed[27065] ~= true,
        "the Era Aimed table holds no Wrath rank (49050/27065 live elsewhere)")
    check(chimera_wrath[409433] ~= true and chimera_sod[53209] ~= true,
        "the Wrath and SoD Chimera tables never share an id")
end

--=========================================================================================
-- 17) Family slot sets, the knowledge-gated resolve and the SoD slot swap
--=========================================================================================
-- The guide slot set is picked by family at load (Wrath six, Era three, base six
-- elsewhere); the Wrath/SoD prompt ranks resolve at post_init only when the
-- player KNOWS them (data presence alone never prompts a talent). Fixtures spell
-- data below mirrors a client spell cache; known_spells mirrors the spellbook.
do
    local WRATH_SPELLS = {
        [53351] = "Kill Shot", [53209] = "Chimera Shot",
        [53301] = "Explosive Shot", [49050] = "Aimed Shot",
        [49045] = "Arcane Shot", [49052] = "Steady Shot", [48996] = "Raptor Strike",
    }
    local ERA_SPELLS = {
        [20904] = "Aimed Shot", [14265] = "Raptor Strike",
        [14290] = "Multi-Shot", [409433] = "Chimera Shot",
    }
    local function spell_info(map)
        return function(id)
            if map[id] then
                return map[id], nil, "icon_" .. id, 0, 0, 0, id
            end
            return nil
        end
    end
    local function slot_keys(ST)
        local keys = {}
        for i = 1, #ST.HUNTER.guide.slots do keys[#keys + 1] = ST.HUNTER.guide.slots[i].key end
        return table.concat(keys, ",")
    end

    -- The slot set is picked at load, before any post_init resolve. Every set
    -- now covers the actions its family's APL asks for (the APL UTILITY layer
    -- included), so the guide can light every line the engine can emit.
    eq(slot_keys(build({ project = 11 }).ST),
        "kill_shot,chimera,explosive,aimed,arcane,steady,aspect_viper,aspect_dragonhawk,"
            .. "silencing_shot,serpent,explosive_trap,multi,black_arrow",
        "WRATH loads the thirteen-slot Wrath set (the six arms plus the APL's utility spine)")
    eq(slot_keys(build({ project = 2 }).ST), "aimed,raptor_strike,multi,rapid_fire,serpent",
        "ERA loads the Era set with the Rapid Fire and Serpent rows")
    eq(slot_keys(build({ project = 5 }).ST),
        "steady,raptor_strike,kill_command,multi,bestial_wrath,rapid_fire,aspect_viper,aspect_hawk,aimed,arcane,serpent",
        "TBC keeps the base set plus its mana-swap rows")
    eq(slot_keys(build({ project = 14 }).ST),
        "steady,raptor_strike,kill_command,multi,bestial_wrath,rapid_fire,aimed",
        "Cata keeps the frozen base set")

    -- Wrath MM: Chimera learned -> chimera_known, Explosive dark.
    do
        local sb = build({ project = 11, GetSpellInfo = spell_info(WRATH_SPELLS),
            known_spells = { [53209] = true, [49052] = true, [49050] = true } })
        local ST = sb.ST
        ST.HUNTER.post_init(ST)
        local slots = ST.HUNTER.guide.slots
        eq(#slots, 13, "Wrath MM declares the thirteen slots its APL asks for")
        eq(slots[2].spell_id, 53209, "Wrath MM resolves the Chimera icon")
        eq(slots[1].spell_id, 53351, "an unlearned Kill Shot keeps the rank-1 fallback")
        local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
        eq(gathered.chimera_known, true, "Wrath MM: Chimera is known (the MM detector)")
        eq(gathered.explosive_known, false, "Wrath MM: Explosive is unknown")
        eq(gathered.killshot_known, false, "an unlearned Kill Shot never prompts")
        eq(gathered.steady_known, true, "Steady stays data-gated (trained by all)")
        -- Diag reason latch (P2): the known gather published the diag table
        -- with nothing filed.
        local hun_diag = ST.HUNTER.guide_unknown_diag
        check(type(hun_diag) == "table" and type(hun_diag.counts) == "table",
            "P2 latch: the hunter gather publishes guide_unknown_diag")
        eq(hun_diag.reason, nil, "P2 latch: a known hunter gather leaves no current reason")
        eq(hun_diag.unknown_count or 0, 0, "P2 latch: a known hunter gather increments nothing")
    end

    -- Diag reason latch (P2): restricted cooldown reads file under cd.
    do
        local sb = build({ project = 11, GetSpellInfo = spell_info(WRATH_SPELLS),
            known_spells = { [53209] = true, [49052] = true, [49050] = true },
            GetSpellCooldown = function()
                return "<secret spell data>", "<secret spell data>", 1, 1
            end })
        local ST = sb.ST
        ST.HUNTER.post_init(ST)
        local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
        eq(gathered.inputs_unknown, true,
            "P2 latch: restricted hunter cooldowns mark the tick unknown")
        local hun_diag = ST.HUNTER.guide_unknown_diag
        eq(hun_diag.reason, "cd", "P2 latch: restricted hunter cooldowns latch reason cd")
        eq(hun_diag.counts.cd, 1, "P2 latch: the hunter cd counter increments")
        eq(hun_diag.unknown_count, 1, "P2 latch: one unknown hunter gather increments once")
    end
    -- Wrath SV: Explosive learned -> explosive_known, Chimera dark.
    do
        local sb = build({ project = 11, GetSpellInfo = spell_info(WRATH_SPELLS),
            known_spells = { [53301] = true, [49052] = true } })
        local ST = sb.ST
        ST.HUNTER.post_init(ST)
        eq(ST.HUNTER.guide.slots[3].spell_id, 53301, "Wrath SV resolves the Explosive icon")
        local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
        eq(gathered.explosive_known, true, "Wrath SV: Explosive is known (the SV detector)")
        eq(gathered.chimera_known, false, "Wrath SV: Chimera is unknown")
    end

    -- Wrath SV downrank coverage (the sim's 434 pair, R4 60053 / R3 60052):
    -- the highest rank the client knows resolves, so a downranking client
    -- prompts through its own rank.
    do
        local downrank_spells = {
            [53301] = "Explosive Shot", [60052] = "Explosive Shot",
            [60053] = "Explosive Shot", [49052] = "Steady Shot",
        }
        local full = build({ project = 11, GetSpellInfo = spell_info(downrank_spells),
            known_spells = { [60053] = true, [49052] = true } })
        full.ST.HUNTER.post_init(full.ST)
        eq(full.ST.HUNTER.guide.slots[3].spell_id, 60053,
            "Wrath SV resolves the R4 icon when the client knows it")
        eq(full.ST.HUNTER.gather_guide_inputs(full.ST, {}).explosive_known, true,
            "Wrath SV: the R4 rank prompts")
        -- Data alone never prompts (the knowledge gate): a client whose cache
        -- stops at R3 resolves R3, never the unknown R4.
        local r3_spells = {
            [53301] = "Explosive Shot", [60052] = "Explosive Shot",
            [49052] = "Steady Shot",
        }
        local partial = build({ project = 11, GetSpellInfo = spell_info(r3_spells),
            known_spells = { [60052] = true, [49052] = true } })
        partial.ST.HUNTER.post_init(partial.ST)
        eq(partial.ST.HUNTER.guide.slots[3].spell_id, 60052,
            "Wrath SV resolves the R3 icon when the cache stops there")
        eq(partial.ST.HUNTER.gather_guide_inputs(partial.ST, {}).explosive_known, true,
            "Wrath SV: the R3 rank prompts")
    end

    -- Wrath data without knowledge (levelling): no prompt rank resolves, the
    -- Steady filler alone survives.
    do
        local sb = build({ project = 11, GetSpellInfo = spell_info(WRATH_SPELLS) })
        local ST = sb.ST
        ST.HUNTER.post_init(ST)
        local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
        eq(gathered.chimera_known, false, "unlearned Chimera never prompts (data is not enough)")
        eq(gathered.explosive_known, false, "unlearned Explosive never prompts")
        eq(gathered.killshot_known, false, "unlearned Kill Shot never prompts")
        eq(gathered.wrath_aimed_known, false, "unlearned Aimed never prompts")
        eq(gathered.arcane_known, false, "unlearned Arcane never prompts")
        eq(gathered.steady_known, true, "Steady still resolves from data alone")
        eq(gathered.target_hp_frac, nil, "no Kill Shot rank means no health probe either")
    end

    -- SoD (ERA token, rune learned): the Era set swaps to the SoD set.
    do
        local sb = build({ project = 2, GetSpellInfo = spell_info(ERA_SPELLS),
            known_spells = { [409433] = true } })
        local ST = sb.ST
        ST.HUNTER.post_init(ST)
        eq(slot_keys(ST),
            "chimera,aimed,multi,rapid_fire,bestial_wrath,kill_shot,raptor_strike,"
                .. "wyvern_strike,aspect_viper,arcane,aspect_falcon,wing_clip",
            "SoD swaps the Era set to the SoD set (the APL's utility spine included)")
        eq(ST.HUNTER.guide.slots[1].spell_id, 409433, "SoD resolves the Chimera rune icon")
        -- The SoD client HAS the Bestial Wrath (the 1.15.9 client's own spell data
        -- maps 19574 to the Beast Mastery skill line), so the SoD set declares the
        -- slot the Era-base set does not - and both surfaces carry the same id.
        local sod_bw
        for i = 1, #ST.HUNTER.guide.slots do
            if ST.HUNTER.guide.slots[i].key == "bestial_wrath" then sod_bw = ST.HUNTER.guide.slots[i] end
        end
        check(sod_bw ~= nil, "SoD declares the Bestial Wrath slot the Era-base set drops")
        eq(sod_bw and sod_bw.spell_id, 19574,
            "the SoD Bestial Wrath slot carries the client's own rank")
        local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
        eq(gathered.chimera_known, true, "SoD: the learned rune weaves")
        eq(gathered.aimed_known, true, "SoD keeps the Era Aimed weave below Chimera")
    end

    -- Every non-SoD shape keeps the plain Era set: rune in data but unlearned,
    -- and the rune learned on a non-Era family (the family gate).
    do
        local unlearned = build({ project = 2, GetSpellInfo = spell_info(ERA_SPELLS) })
        unlearned.ST.HUNTER.post_init(unlearned.ST)
        eq(slot_keys(unlearned.ST), "aimed,raptor_strike,multi,rapid_fire,serpent",
            "Era without the rune keeps the plain Era set")
        eq(unlearned.ST.HUNTER.gather_guide_inputs(unlearned.ST, {}).chimera_known, false,
            "Era without the rune never weaves Chimera")

        local tbc = build({ project = 5, GetSpellInfo = spell_info(ERA_SPELLS),
            known_spells = { [409433] = true } })
        tbc.ST.HUNTER.post_init(tbc.ST)
        eq(slot_keys(tbc.ST),
            "steady,raptor_strike,kill_command,multi,bestial_wrath,rapid_fire,aspect_viper,aspect_hawk,aimed,arcane,serpent",
            "TBC never takes the SoD set even with the rune known")
    end
end

--=========================================================================================
-- H-HUD-1: the Era HUD ships the live slots (no dead Steady/KC) - and the pick is
-- BUILD-aware. The Era-BASE game never uses the 2.1 Bestial Wrath talent, but the
-- SoD build of the SAME 1.15.9 client HAS the spell (that client's own spell data
-- maps 19574 to the Beast Mastery skill line), so the SoD build keeps the slot.
-- bench/rogue_hunter_eratbc_2026-10-19.md §5. Same descriptors, same order.
--
-- The pick is decided at post_init (the class's own SoD probe - the Chimera Shot
-- rune), so every measurement below is taken AFTER the decision: the shipped
-- state, not the load-time one.
--=========================================================================================
do
    local function hud_keys(ST)
        local keys = {}
        for i = 1, #ST.HUNTER.HUD_SLOTS do keys[#keys + 1] = ST.HUNTER.HUD_SLOTS[i].key end
        return table.concat(keys, ",")
    end
    local function hud_slot(ST, key)
        for i = 1, #ST.HUNTER.HUD_SLOTS do
            if ST.HUNTER.HUD_SLOTS[i].key == key then return ST.HUNTER.HUD_SLOTS[i] end
        end
        return nil
    end
    eq(hud_keys(build({ project = 5 }).ST),
        "steady,raptor,kill_command,multi,aimed,counterattack,trinket1,trinket2",
        "TBC keeps the eight-slot rotation HUD set (Bestial Wrath + Rapid Fire are Utility-owned)")
    -- The Era-BASE build (the SoD rune is not known): the Bestial Wrath is dropped.
    local era = build({ project = 2 })
    era.ST.HUNTER.post_init(era.ST)
    eq(#era.ST.HUNTER.HUD_SLOTS, 6, "Era HUD: six live rotation slots")
    eq(hud_keys(era.ST), "raptor,multi,aimed,counterattack,trinket1,trinket2",
        "Era HUD: only the live rotation slots ship, guide order kept")
    local dead_ok = true
    for i = 1, #era.ST.HUNTER.HUD_SLOTS do
        local k = era.ST.HUNTER.HUD_SLOTS[i].key
        if k == "steady" or k == "kill_command" or k == "bestial_wrath" or k == "rapid_fire" then dead_ok = false end
    end
    check(dead_ok, "Era HUD: no dead or Utility-owned slot ships on Main")
    -- The SoD build (the Chimera Shot rune known): the same client HAS the Bestial
    -- Wrath, so the slot ships there - carrying the client's own id.
    local sod = build({ project = 2,
        known_spells = { [409433] = true },
        known = { [409433] = true, [19574] = true } })
    sod.ST.HUNTER.post_init(sod.ST)
    eq(hud_keys(sod.ST), "raptor,multi,aimed,counterattack,trinket1,trinket2",
        "SoD Main HUD is the same rotation set (Bestial Wrath is Utility-owned)")
    eq(#sod.ST.HUNTER.HUD_SLOTS, 6, "SoD HUD: six live rotation slots")
    local sod_bw = hud_slot(sod.ST, "bestial_wrath")
    eq(sod_bw, nil, "SoD HUD: no Bestial Wrath slot on Main (Utility owns it)")
    eq(hud_slot(sod.ST, "rapid_fire"), nil, "SoD HUD: no Rapid Fire slot on Main (Utility owns it)")
    -- The guide's SoD slot set declares Bestial Wrath with the SoD rank; the
    -- Utility slot carries the same id, so the surfaces cannot disagree.
    local sod_guide_bw = nil
    for i = 1, #sod.ST.HUNTER.guide.slots do
        if sod.ST.HUNTER.guide.slots[i].key == "bestial_wrath" then
            sod_guide_bw = sod.ST.HUNTER.guide.slots[i]
        end
    end
    check(sod_guide_bw ~= nil, "SoD guide: the Bestial Wrath slot is declared")
    eq(sod_guide_bw and sod_guide_bw.spell_id, 19574,
        "SoD: the guide carries the SoD Bestial Wrath rank (Utility owns the HUD face)")
end

--=========================================================================================
-- H-HUD-2: the HUD's Steady Shot id is FAMILY-CORRECT (the release-gate blocker
-- B2). The HUD used to carry ONE family-blind id (56641 - the vanilla rank),
-- which does not exist on the TBC client at all: the slot resolved to nothing
-- there (no name, no icon) and the suite never noticed, because it pinned the
-- slot KEYS and never a slot's id. bench/rogue_hunter_eratbc_2026-10-19.md §5
-- (H-HUD-2, settled by the corpus correction of 2026-10-20),
-- bench/rotation_gap_vs_apl_2026-10-20.md §0.0 H3 (TBC) and H4 (Forever).
--=========================================================================================
do
    local function hud_slot(ST, key)
        for i = 1, #ST.HUNTER.HUD_SLOTS do
            if ST.HUNTER.HUD_SLOTS[i].key == key then
                return ST.HUNTER.HUD_SLOTS[i]
            end
        end
        return nil
    end
    local function hud_keys(ST)
        local keys = {}
        for i = 1, #ST.HUNTER.HUD_SLOTS do keys[#keys + 1] = ST.HUNTER.HUD_SLOTS[i].key end
        return table.concat(keys, ",")
    end

    -- (a) TBC: the Steady slot carries the TBC rank (34120), never the vanilla
    --     56641 that the TBC client does not have.
    local tbc = build({ project = 5 })
    local tbc_steady = hud_slot(tbc.ST, "steady")
    check(tbc_steady ~= nil, "TBC HUD: the Steady slot ships")
    eq(tbc_steady.spell, 34120, "TBC HUD: the Steady slot carries the TBC rank 34120")
    check(tbc_steady.spell ~= 56641,
        "TBC HUD: the Steady slot never carries the vanilla rank 56641")

    -- (b) WRATH: the slot carries the 3.x rank (49052) before the client's own
    --     rank resolves, and the client's own rank after it does.
    local wrath = build({ project = 11 })
    eq(hud_slot(wrath.ST, "steady").spell, 49052,
        "Wrath HUD: the Steady slot carries the WotLK rank 49052")
    local wsb = build({ project = 11, known = { [49052] = true } })
    wsb.ST.HUNTER.resolve_guide_icons()
    eq(hud_slot(wsb.ST, "steady").spell, 49052,
        "Wrath HUD: the Steady slot carries the WotLK rank once the client confirms it")
    local wsb2 = build({ project = 11, known = { [49051] = true } })
    wsb2.ST.HUNTER.resolve_guide_icons()
    eq(hud_slot(wsb2.ST, "steady").spell, 49051,
        "Wrath HUD: the client's own Steady rank re-points the HUD slot")

    -- (c) FOREVER: the client has NO Steady Shot at all (§0.0 H4), so the slot
    --     is filtered out - the same rule the Era pick follows.
    local forever = build({ project = 18 })
    eq(forever.st.family, "FOREVER", "the project-18 fixture reads the FOREVER token")
    eq(hud_slot(forever.ST, "steady"), nil,
        "Forever HUD: no Steady slot ships (the client has no Steady Shot)")
    eq(hud_keys(forever.ST),
        "raptor,multi,aimed,counterattack,trinket1,trinket2",
        "Forever HUD: the six live rotation slots ship in guide order")

    -- (d) ERA: unchanged - the Steady slot never shipped there.
    local era = build({ project = 2 })
    eq(hud_slot(era.ST, "steady"), nil, "Era HUD: no Steady slot ships (unchanged)")

    -- (e) The TBC-name / Era-id discipline holds for the HUD's own resolution:
    --     the TBC client resolves the Steady rank BY NAME and the Era client by
    --     ID - the same rule the guide slot follows (the class resolves the rank
    --     once and both surfaces read that verdict).
    local tbc_name = build({ project = 5, name_only_client = true, known = { [34120] = true } })
    tbc_name.spell_queries = {}
    tbc_name.ST.HUNTER.resolve_guide_icons()
    eq(hud_slot(tbc_name.ST, "steady").spell, 34120,
        "TBC HUD: the Steady rank resolves through the NAME path")
    local asked_by_name = false
    for i = 1, #tbc_name.spell_queries do
        if type(tbc_name.spell_queries[i]) == "string" then asked_by_name = true end
    end
    check(asked_by_name, "TBC HUD: the client is asked for the Steady rank by NAME")
    local era_id = build({ project = 2, known = { [56641] = true } })
    era_id.spell_queries = {}
    era_id.ST.HUNTER.resolve_guide_icons()
    local era_asked_by_name = false
    for i = 1, #era_id.spell_queries do
        if type(era_id.spell_queries[i]) == "string" then era_asked_by_name = true end
    end
    check(not era_asked_by_name, "Era HUD: the client is never asked for a rank by name")
    -- Even a client that DOES know the vanilla rank ships no Steady slot on Era
    -- (the Era pick is a family decision, not a spell-data probe).
    eq(hud_slot(era_id.ST, "steady"), nil,
        "Era HUD: no Steady slot ships even when the client knows the rank")
end

--=========================================================================================
-- H-HUD-3: EVERY HUD spell slot is family-correct (the residual filed in
-- bench/hunter_steady_family_2026-10-20.md §6.1). The Steady slot was the only
-- family-correct one; every other slot carried ONE family-blind id, so a slot
-- could point at a spell the running client does not have - the WotLK client has
-- no vanilla Aimed Shot 19434 as its own shot and no vanilla Multi-Shot 2643 or
-- Raptor Strike 2973 as its own ranks, the Forever client has no Kill Command at
-- all. The ids below are the client's OWN rank per family (the evidence of record
-- is bench/hunter_hud_family_2026-10-20.md §2).
--
-- The four pins of this block:
--   (1) the EFFECTIVE id per family per slot;
--   (2) the per-family slot COUNT (a slot the client cannot have is dropped);
--   (3) the dead-slot rule: the shipped keys are exactly the live ones;
--   (4) the guide and the HUD agree (one owner for both surfaces).
--=========================================================================================
do
    local function hud_by_key(ST)
        local by_key = {}
        for i = 1, #ST.HUNTER.HUD_SLOTS do
            by_key[ST.HUNTER.HUD_SLOTS[i].key] = ST.HUNTER.HUD_SLOTS[i]
        end
        return by_key
    end
    local function guide_by_key(ST)
        local by_key = {}
        for i = 1, #ST.HUNTER.guide.slots do
            by_key[ST.HUNTER.guide.slots[i].key] = ST.HUNTER.guide.slots[i]
        end
        return by_key
    end

    -- The ERA family is picked per BUILD: the Era-BASE game drops the Bestial
    -- Wrath, the SoD build of the same 1.15.9 client keeps it (that client HAS
    -- the spell). Both rows are measured after the build decision, which the
    -- class's own SoD probe makes at post_init.
    local EXPECT = {
        { project = 2, family = "ERA", count = 6, sod = false,
          ids = { raptor = 14266, multi = 25294, aimed = 20904,
            counterattack = 19306 },
          dead = { "steady", "kill_command", "bestial_wrath", "rapid_fire" } },
        { project = 2, family = "ERA", count = 6, sod = true,
          ids = { raptor = 14266, multi = 25294, aimed = 20904, counterattack = 19306 },
          dead = { "steady", "kill_command", "bestial_wrath", "rapid_fire" } },
        { project = 5, family = "TBC", count = 8,
          ids = { steady = 34120, raptor = 27014, kill_command = 34026, multi = 27021,
            aimed = 27065, counterattack = 19306 },
          dead = { "bestial_wrath", "rapid_fire" } },
        { project = 11, family = "WRATH", count = 8,
          ids = { steady = 49052, raptor = 48996, kill_command = 34026, multi = 49048,
            aimed = 49050, counterattack = 19306 },
          dead = { "bestial_wrath", "rapid_fire" } },
        { project = 18, family = "FOREVER", count = 6,
          ids = { raptor = 14266, multi = 2643, aimed = 20904, counterattack = 19306 },
          dead = { "steady", "kill_command", "bestial_wrath", "rapid_fire" } },
        { project = 14, family = "CATA", count = 8,
          ids = { steady = 56641, raptor = 2973, kill_command = 34026, multi = 2643,
            aimed = 19434, counterattack = 19306 },
          dead = { "bestial_wrath", "rapid_fire" } },
        -- The Mists client has no Raptor Strike id this tree knows, so the slot
        -- is DROPPED there (never pointed at a spell that client cannot have).
        { project = 19, family = "MISTS", count = 7,
          ids = { steady = 56641, kill_command = 34026, multi = 2643,
            aimed = 19434, counterattack = 19306 },
          dead = { "raptor", "bestial_wrath", "rapid_fire" } },
        { project = 1, family = "RETAIL", count = 8,
          ids = { steady = 56641, raptor = 186270, kill_command = 34026, multi = 2643,
            aimed = 19434, counterattack = 19306 },
          dead = { "bestial_wrath", "rapid_fire" } },
    }

    for _, case in ipairs(EXPECT) do
        -- A client whose spell data answers only the ids the SoD rows need, so
        -- the runtime re-point cannot move a slot the row is measuring.
        local function only(ids)
            return function(id)
                local name = ids[id]
                if name then return name, nil, "icon", 0, 0, 0, id end
                return nil
            end
        end
        local fixture_spell_info = nil
        if case.sod ~= nil then
            fixture_spell_info = only(case.sod
                and { [409433] = "Chimera Shot", [19574] = "Bestial Wrath" } or {})
        end
        local sb = build({ project = case.project,
            known_spells = case.sod and { [409433] = true } or nil,
            known = case.sod and { [409433] = true, [19574] = true } or nil,
            GetSpellInfo = fixture_spell_info })
        local label = case.family .. (case.sod and "/SoD" or (case.sod == false and "/base" or ""))
        eq(sb.st.family, case.family, label .. " HUD: the fixture reads the family token")
        -- The Era family's pick is decided at post_init (the class's own SoD
        -- probe), so the measurement below is taken after that decision.
        if case.sod ~= nil then
            sb.ST.HUNTER.post_init(sb.ST)
        end
        local by_key = hud_by_key(sb.ST)
        -- (1) the effective id per family per slot
        for key, id in pairs(case.ids) do
            check(by_key[key] ~= nil, label .. " HUD: the " .. key .. " slot ships")
            if by_key[key] then
                eq(by_key[key].spell, id, label .. " HUD: the " .. key .. " slot carries the client's own rank")
            end
        end
        -- (2) the per-family slot COUNT
        eq(#sb.ST.HUNTER.HUD_SLOTS, case.count,
            label .. " HUD: the family ships " .. case.count .. " slots")
        -- (3) the dead-slot rule: the shipped keys are exactly the live ones
        for _, dead in ipairs(case.dead) do
            eq(by_key[dead], nil,
                label .. " HUD: no " .. dead .. " slot ships (the client cannot have it)")
        end
        for key, id in pairs(case.ids) do
            check(by_key[key] ~= nil and by_key[key].spell == id,
                label .. " HUD: every live slot points at a spell the client has")
        end
        -- (4) the guide and the HUD agree on every key they share
        local g_by_key = guide_by_key(sb.ST)
        local shared, agree = 0, true
        for key, slot in pairs(by_key) do
            if slot.spell and g_by_key[key] then
                shared = shared + 1
                if g_by_key[key].spell_id ~= slot.spell then agree = false end
            end
        end
        check(shared > 0, label .. " HUD: the guide and the HUD share at least one slot")
        check(agree, label .. " HUD: the guide and the HUD carry the same id for every shared slot")
        -- The guide never declares a slot for a spell the client cannot have.
        -- bestial_wrath/rapid_fire are Utility-owned on Main, but the GUIDE
        -- still declares both (it prompts long cooldowns) - only truly dead
        -- keys (steady/kill_command/raptor per family) must be absent there.
        local guide_dead = true
        for _, dead in ipairs(case.dead) do
            if dead ~= "bestial_wrath" and dead ~= "rapid_fire" and g_by_key[dead] then
                guide_dead = false
            end
        end
        check(guide_dead, label .. " guide: no dead slot is declared")
    end

    -- The Mists Raptor rank is UNKNOWN, so the per-family table carries NO Mists
    -- cell for it: an id is never guessed, and the dead-slot filter drops the
    -- slot there (the Mists row above). The source pin keeps that contract
    -- checkable - a Mists cell in that table is the one thing that must not
    -- reappear.
    local src = (function()
        local f = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
        local s = f:read("*a")
        f:close()
        return s
    end)()
    local raptor_block = src:match("raptor = {(.-)\n    },") or ""
    check(raptor_block ~= "", "the per-family table's Raptor Strike block is found")
    check(raptor_block:find("MISTS%s*=") == nil,
        "the per-family table carries no Mists Raptor rank (an id is never guessed)")

    -- The family-blind ids the correction removed: no slot may carry them on a
    -- client that does not have that rank.
    local wrath = build({ project = 11 }).ST
    local w_by_key = hud_by_key(wrath)
    for _, blind in ipairs({ 19434, 2643, 2973 }) do
        local carries = false
        for _, slot in pairs(w_by_key) do
            if slot.spell == blind then carries = true end
        end
        check(not carries, "Wrath HUD: no slot carries the vanilla id " .. blind)
    end
    local forever = build({ project = 18 }).ST
    eq(hud_by_key(forever).kill_command, nil,
        "Forever HUD: the Kill Command slot is dropped (the client has no Kill Command)")
    eq(#forever.HUNTER.HUD_SLOTS, 6,
        "Forever HUD: the family ships six rotation slots (dead + Utility-owned dropped)")
end

--=========================================================================================
-- H2 CUT: the lust scan is gone (operator order 2026-10-19,
-- bench/hunter_open_2026-10-19.md section 5). An aura on the player writes no
-- window and spends no scan, whatever the compat surface says. A reintroduced
-- producer fails the nil pins; the source pins prove the gate spelling is gone.
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    -- Bloodlust on the player with 30 s left on the suite clock (the old window).
    sb.player_auras = { { name = "Bloodlust", id = 2825, duration = 40, expiration = 30 } }

    -- Armed, unknown (pre-C2) and closed compat surfaces all yield no window.
    sb.st.lust_supported = true
    local out = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(out.lust_remaining, nil, "H2 CUT: an armed compat yields no window")

    sb.st.lust_supported = nil
    out = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(out.lust_remaining, nil, "H2 CUT: a pre-C2 compat yields no window")

    sb.st.lust_supported = false
    out = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(out.lust_remaining, nil, "H2 CUT: a closed compat yields no window")

    -- Source pins: the gate spelling and the producer machinery are gone.
    local src = (function()
        local f = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
        local s = f:read("*a")
        f:close()
        return s
    end)()
    check(src:find("if st.lust_supported == true and lust_ids", 1, true) == nil,
        "H2 CUT: the lust gate spelling is gone from classes/hunter.lua")
    check(src:find("lust_remaining", 1, true) == nil,
        "H2 CUT: no lust field write remains in classes/hunter.lua")
    check(src:find("hunter_lust", 1, true) == nil,
        "H2 CUT: no lust throttle state remains in classes/hunter.lua")
end

--=========================================================================================
-- 18) H1: target-of-target warning state (two unit-token reads, no CLEU)
--=========================================================================================
do
    -- No unit APIs at all: unknown, never an error.
    do
        local sb = build()
        local ok, state = pcall(sb.ST.HUNTER.get_target_warning, sb.ST)
        check(ok, "get_target_warning without unit APIs does not error")
        eq(state, nil, "H1: no unit APIs read unknown")
    end

    -- No target: unknown, and the ToT token is never probed.
    do
        local sb = build({
            unit_exists = function() return false end,
            unit_is_unit = function() error("H1: UnitIsUnit must not run without a target") end,
        })
        local ok, state = pcall(sb.ST.HUNTER.get_target_warning, sb.ST)
        check(ok, "get_target_warning without a target does not error")
        eq(state, nil, "H1: no target reads unknown")
    end

    -- Target without a target-of-target: present but looking elsewhere.
    do
        local sb = build({
            unit_exists = function(unit)
                return unit == "target"
            end,
            unit_is_unit = function() error("H1: UnitIsUnit must not run without a ToT") end,
        })
        eq(sb.ST.HUNTER.get_target_warning(sb.ST), false, "H1: no ToT reads false")
    end

    -- Target on someone else: false.
    do
        local sb = build({
            unit_exists = function() return true end,
            unit_is_unit = function() return false end,
        })
        eq(sb.ST.HUNTER.get_target_warning(sb.ST), false, "H1: a target looking elsewhere reads false")
    end

    -- Target on the player: true (boolean and 1 spellings).
    do
        local sb = build({
            unit_exists = function() return true end,
            unit_is_unit = function() return true end,
        })
        eq(sb.ST.HUNTER.get_target_warning(sb.ST), true, "H1: the player's ToT reads true")
        local sb1 = build({
            unit_exists = function() return true end,
            unit_is_unit = function() return 1 end,
        })
        eq(sb1.ST.HUNTER.get_target_warning(sb1.ST), true, "H1: the 1 spelling reads true")
    end

    -- An unanswered comparison: unknown, never a guess.
    do
        local sb = build({
            unit_exists = function() return true end,
            unit_is_unit = function() return nil end,
        })
        eq(sb.ST.HUNTER.get_target_warning(sb.ST), nil, "H1: an unanswered comparison reads unknown")
    end
end

--=========================================================================================
-- 19) H2: shot log, clip sampler and combat-exit hygiene
--=========================================================================================
do
    -- record_shot_sample: first use creates the log; counters accumulate.
    do
        local sb = build()
        local ST = sb.ST
        eq(ST.hunter_shot_log, nil, "H2: no log before the first sample")
        ST.HUNTER.record_shot_sample(ST, false, 0.1)
        eq(#ST.hunter_shot_log, 1, "H2: the first sample creates the log")
        eq(ST.hunter_shots_total, 1, "H2: the total counts the first sample")
        eq(ST.hunter_shots_clipped, nil, "H2: a clean sample leaves the clip counter unset")
        ST.HUNTER.record_shot_sample(ST, true, nil)
        eq(#ST.hunter_shot_log, 2, "H2: samples append")
        eq(ST.hunter_shots_total, 2, "H2: the total accumulates")
        eq(ST.hunter_shots_clipped, 1, "H2: clips accumulate")
        eq(ST.hunter_shot_log[2].latency, nil, "H2: a non-number latency stores nil")
        -- A non-table owner is ignored, never an error.
        local ok, err = pcall(ST.HUNTER.record_shot_sample, nil, true, 0.1)
        check(ok, "H2: record on a non-table owner does not error (" .. tostring(err) .. ")")
    end

    -- The ring caps the stored samples while the counters stay cumulative.
    do
        local sb = build()
        local ST = sb.ST
        local max = ST.HUNTER.SHOT_LOG_MAX
        check(type(max) == "number" and max > 10, "H2: SHOT_LOG_MAX is a usable cap")
        for i = 1, max + 5 do
            ST.HUNTER.record_shot_sample(ST, i % 2 == 0, 0.1)
        end
        eq(#ST.hunter_shot_log, max, "H2: the log rings at SHOT_LOG_MAX")
        eq(ST.hunter_shots_total, max + 5, "H2: the total counts every sample")
    end

    -- reset_shot_log clears the log, the counters and any in-flight track.
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.record_shot_sample(ST, true, 0.1)
        ST.hunter_live_cast = { key = "k", clipped = true, judged = true }
        ST.HUNTER.reset_shot_log(ST)
        eq(#ST.hunter_shot_log, 0, "H2: reset empties the log")
        eq(ST.hunter_shots_total, 0, "H2: reset zeroes the total")
        eq(ST.hunter_shots_clipped, 0, "H2: reset zeroes the clip counter")
        eq(ST.hunter_live_cast, nil, "H2: reset clears the in-flight track")
        local ok, err = pcall(ST.HUNTER.reset_shot_log, nil)
        check(ok, "H2: reset on a non-table owner does not error (" .. tostring(err) .. ")")
    end

    -- A safe Steady Shot cast completes as a clean judged sample.
    do
        local live = { active = false, start_ms = 1000, end_ms = 2500 }
        local sb = build({
            live_cast = function()
                if not live.active then
                    return nil
                end
                return "Steady Shot", "", "icon", live.start_ms, live.end_ms,
                    false, 1, false, 56641
            end,
        })
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 2.0
        live.active = true
        ST.HUNTER.track_live_cast(ST)
        check(ST.hunter_live_cast ~= nil, "H2: the live shot cast is tracked")
        live.active = false
        ST.HUNTER.track_live_cast(ST)
        eq(ST.hunter_live_cast, nil, "H2: the finished cast untracks")
        eq(#ST.hunter_shot_log, 1, "H2: the finished safe cast records one sample")
        eq(ST.hunter_shot_log[1].clipped, false, "H2: the safe cast is not a clip")
        eq(ST.hunter_shots_total, 1, "H2: the safe cast counts once")
        eq(ST.hunter_shots_clipped, nil, "H2: the safe cast clips nothing")
    end

    -- Id-less live Steady Shot (R1 name-carrying payloads): the sampler tracks the
    -- cast through the client's own localized names, Era and TBC separately. The
    -- numbers mirror the id-carrying safe cast above; only the payload shape differs.
    for _, tc in ipairs({
        { project = 2, fam = "Era", known = { [56641] = true }, name = "Spell 56641" },
        { project = 5, fam = "TBC", known = { [34120] = true }, name = "Steady Shot",
            spell_info = function(id)
                if id == 34120 then
                    return "Steady Shot", nil, "icon_steady", 1500, 0, 0, id
                end
                return nil
            end },
    }) do
        local live = { active = false }
        local opts = { project = tc.project, known = tc.known,
            live_cast = function()
                if not live.active then
                    return nil
                end
                return tc.name, "", "icon", 1000, 2500, false, 1, false, nil
            end,
        }
        if tc.spell_info ~= nil then
            opts.GetSpellInfo = tc.spell_info
        end
        local sb = build(opts)
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 2.0
        live.active = true
        ST.HUNTER.track_live_cast(ST)
        check(ST.hunter_live_cast ~= nil,
            "H2 " .. tc.fam .. ": the id-less shot cast is tracked")
        live.active = false
        ST.HUNTER.track_live_cast(ST)
        eq(ST.hunter_live_cast, nil, "H2 " .. tc.fam .. ": the finished id-less cast untracks")
        -- The `or {}` keeps a red leg a FAIL instead of a hard abort: an
        -- untracked cast never creates the log.
        local samples = ST.hunter_shot_log or {}
        eq(#samples, 1,
            "H2 " .. tc.fam .. ": the id-less safe cast records one sample")
        eq(samples[1] ~= nil and samples[1].clipped, false,
            "H2 " .. tc.fam .. ": the id-less safe cast is not a clip")
    end

    -- An unsafe cast (remaining past ttl + grace - buffer) records clipped.
    do
        local live = { active = false }
        local sb = build({
            live_cast = function()
                if not live.active then
                    return nil
                end
                return "Steady Shot", "", "icon", 1000, 4500, false, 1, false, 56641
            end,
        })
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 2.0
        live.active = true
        ST.HUNTER.track_live_cast(ST)
        live.active = false
        ST.HUNTER.track_live_cast(ST)
        eq(#ST.hunter_shot_log, 1, "H2: the finished unsafe cast records one sample")
        eq(ST.hunter_shot_log[1].clipped, true, "H2: the unsafe cast is a clip")
        eq(ST.hunter_shots_clipped, 1, "H2: the clip counter counts the unsafe cast")
    end

    -- Latency compensation flips a boundary clip verdict: the same cast is safe on
    -- raw 50 ms but clips once the calibrated 300 ms is honored, and the stored
    -- sample keeps the compensated reading (ttl 1.0 + 0.5 grace: the raw 0.05
    -- buffer leaves 1.45 s of room, the calibrated 0.3 buffer only 1.2 s, and the
    -- 1.3 s remaining falls between them).
    do
        local function sample_with_latency(lat)
            local live = { active = true }
            local sb = build({ live_cast = function()
                if not live.active then
                    return nil
                end
                return "Steady Shot", "", "icon", 2000, 3300, false, 1, false, 56641
            end })
            local ST = sb.ST
            ST.latency = lat
            ST.ranged = { start = 0, speed = 3.0 }
            sb.clock = 2.0
            ST.HUNTER.track_live_cast(ST)
            live.active = false
            ST.HUNTER.track_live_cast(ST)
            return ST.hunter_shot_log[1]
        end
        local raw_sample = sample_with_latency({ world_ms = 50 })
        eq(raw_sample.clipped, false, "H2: the boundary cast is safe on raw latency")
        near(raw_sample.latency, 0.05, 1e-9, "H2: the sample keeps the raw reading")
        local comp_sample = sample_with_latency({ world_ms = 50, calibrated_world_ms = 300 })
        eq(comp_sample.clipped, true, "H2: the same cast clips on compensated latency")
        near(comp_sample.latency, 0.3, 1e-9, "H2: the sample keeps the compensated reading")
    end

    -- A foreign cast never tracks and never samples.
    do
        local sb = build({
            live_cast = function()
                return "Fireball", "", "icon", 1000, 2500, false, 1, false, 133
            end,
        })
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 2.0
        ST.HUNTER.track_live_cast(ST)
        eq(ST.hunter_live_cast, nil, "H2: a foreign cast is not tracked")
        eq(ST.hunter_shot_log, nil, "H2: a foreign cast samples nothing")
    end

    -- No readable swing cycle: the cast drops its sample instead of recording clean.
    do
        local live = { active = true }
        local sb = build({
            live_cast = function()
                if not live.active then
                    return nil
                end
                return "Steady Shot", "", "icon", 1000, 2500, false, 1, false, 56641
            end,
        })
        local ST = sb.ST
        sb.clock = 2.0
        ST.HUNTER.track_live_cast(ST)
        live.active = false
        ST.HUNTER.track_live_cast(ST)
        eq(ST.hunter_live_cast, nil, "H2: the unjudged cast untracks")
        eq(ST.hunter_shot_log, nil, "H2: the unjudged cast drops its sample")
    end

    -- Chain-casts (no cast-free frame between) keep both samples.
    do
        local cast = 1
        local sb = build({
            live_cast = function()
                if cast == 0 then
                    return nil
                end
                if cast == 1 then
                    return "Steady Shot", "", "icon", 1000, 2500, false, 1, false, 56641
                end
                return "Steady Shot", "", "icon", 2600, 4100, false, 2, false, 56641
            end,
        })
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 2.0
        ST.HUNTER.track_live_cast(ST)
        sb.clock = 2.6
        cast = 2
        ST.HUNTER.track_live_cast(ST)
        eq(#ST.hunter_shot_log, 1, "H2: the replaced judged cast records on swap")
        cast = 0
        ST.HUNTER.track_live_cast(ST)
        eq(#ST.hunter_shot_log, 2, "H2: chain-casts keep both samples")
    end

    -- on_bar_update drives the sampler on the ranged tick only.
    do
        local live = { active = true }
        local sb = build({
            live_cast = function()
                if not live.active then
                    return nil
                end
                return "Multi-Shot", "", "icon", 1000, 1500, false, 1, false, 2643
            end,
        })
        local ST = sb.ST
        ST.ranged = { start = 0, speed = 3.0 }
        sb.clock = 1.2
        ST.HUNTER.on_bar_update(ST, "mainhand")
        eq(ST.hunter_live_cast, nil, "H2: the mainhand tick never samples")
        ST.HUNTER.on_bar_update(ST, "ranged")
        check(ST.hunter_live_cast ~= nil, "H2: the ranged tick tracks the live cast")
        live.active = false
        ST.HUNTER.on_bar_update(ST, "ranged")
        eq(#ST.hunter_shot_log, 1, "H2: the ranged tick records the finished cast")
    end

    -- Combat exit clears the in-flight track but keeps the log for the report.
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.record_shot_sample(ST, true, 0.1)
        ST.hunter_live_cast = { key = "k", clipped = false, judged = true }
        ST.HUNTER.on_combat_exit(ST)
        eq(ST.hunter_live_cast, nil, "H2: combat exit clears the in-flight track")
        eq(#ST.hunter_shot_log, 1, "H2: combat exit keeps the log for the report")
    end
end

--=========================================================================================
-- Readiness double-RF window (hunter_open §1): the stamp, the pure window and the
-- RF bar 2x readout on the readiness toggle (nil = off, no default-visible change)
--=========================================================================================
do
    -- The pure window: armed, elapsed, unknown and custom-window branches.
    local H = build().ST.HUNTER
    eq(H.READINESS_DOUBLE_WINDOW, 60, "readiness: the provisional window is 60s")
    eq(H.get_readiness_window(0, 10), 50, "readiness: the window counts from the stamp")
    eq(H.get_readiness_window(0, 60), nil, "readiness: an exactly-elapsed window closes")
    eq(H.get_readiness_window(0, 61), nil, "readiness: an elapsed window closes")
    eq(H.get_readiness_window(nil, 10), nil, "readiness: a missing stamp opens no window")
    eq(H.get_readiness_window(0, nil), nil, "readiness: an unknown clock opens no window")
    eq(H.get_readiness_window(0, 10, 5), nil, "readiness: a custom window can already be shut")
    eq(H.get_readiness_window(0, 3, 5), 2, "readiness: a custom window counts when live")
    eq(H.get_readiness_window(0 / 0, 10), nil, "readiness: a NaN stamp opens no window")

    -- The stamp: post_init starts empty; Readiness fires it (alongside the RF
    -- refresh); combat exit clears it. The refresh stub carries no init, so the
    -- post_init pin runs in a plain sandbox (exactly like the 13b split).
    local plain = build()
    plain.ST.HUNTER.post_init(plain.ST)
    eq(plain.ST.hunter_readiness_at, nil, "readiness: no stamp after post_init")
    local refresh_calls = 0
    local sb = build({ st_extras = { hunter_ui = {
        force_rapid_fire_refresh = function() refresh_calls = refresh_calls + 1 end,
    } } })
    local ST = sb.ST
    ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 23989)
    eq(refresh_calls, 1, "readiness: the cast still forces the Rapid Fire refresh")
    eq(ST.hunter_readiness_at, 0, "readiness: the cast stamps the window (clock 0)")
    ST.HUNTER.on_combat_exit(ST)
    eq(ST.hunter_readiness_at, nil, "readiness: combat exit clears the stamp")
end

--=========================================================================================
-- ISS tint (hunter_open §1): the throttled proc probe and the Steady/Aimed HUD glow
-- (HUD only - the guide engine never reads it)
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    -- Id match, the rescan cache, re-scan, the name fallback and unrelated auras.
    sb.player_auras = { { name = "Improved Steady Shot", id = 53220, duration = 12, expiration = 10 } }
    sb.clock = 0
    eq(ST.HUNTER.get_iss_remaining(ST, 0), 10, "ISS: the id match returns the remaining window")
    sb.player_auras = {}
    eq(ST.HUNTER.get_iss_remaining(ST, 0.1), 10, "ISS: the rescan interval serves the cache")
    sb.clock = 1
    eq(ST.HUNTER.get_iss_remaining(ST, 1), nil, "ISS: past the interval the scan re-runs")
    sb.player_auras = { { name = "Improved Steady Shot", id = 999999, duration = 12, expiration = 9 } }
    sb.clock = 2
    eq(ST.HUNTER.get_iss_remaining(ST, 2), 7, "ISS: the English fallback matches by name")
    sb.player_auras = { { name = "Rapid Fire", id = 3045, duration = 15, expiration = 20 } }
    sb.clock = 3
    eq(ST.HUNTER.get_iss_remaining(ST, 3), nil, "ISS: an unrelated aura never matches")

    -- HUD glow: the steady + aimed slots only, toggle-gated nil = off.
    local by_key = {}
    for i = 1, #ST.HUNTER.HUD_SLOTS do
        by_key[ST.HUNTER.HUD_SLOTS[i].key] = ST.HUNTER.HUD_SLOTS[i]
    end
    sb.player_auras = { { name = "Improved Steady Shot", id = 53220, duration = 12, expiration = 30 } }
    sb.clock = 20
    local s = ST.HUNTER.get_hud_state(ST, by_key.steady, 20)
    eq(s.glow, nil, "ISS: the unset toggle never glows")
    sb.class_db.hunter_iss_badge_enabled = true
    s = ST.HUNTER.get_hud_state(ST, by_key.steady, 20)
    eq(s.glow, true, "ISS: the steady slot glows while banked")
    s = ST.HUNTER.get_hud_state(ST, by_key.aimed, 20)
    eq(s.glow, true, "ISS: the aimed slot glows while banked")
    s = ST.HUNTER.get_hud_state(ST, by_key.multi, 20)
    eq(s.glow, nil, "ISS: unrelated slots never glow")
    sb.player_auras = {}
    sb.clock = 21
    s = ST.HUNTER.get_hud_state(ST, by_key.steady, 21)
    eq(s.glow, nil, "ISS: a missing proc never glows")
end

--=========================================================================================
-- OOM Viper badge (hunter_open §2): the pure prompt and the lazily created widget
-- (nil = off - the build-time census holds until reconcile hoists it)
--=========================================================================================
do
    local H = build().ST.HUNTER
    eq(H.OOM_VIPER_FRAC, 0.05, "OOM: the swap band is 5%")
    eq(H.get_oom_viper_prompt(0.04, false, true, true), "VIPER", "OOM: low mana prompts")
    eq(H.get_oom_viper_prompt(0.05, false, true, true), "VIPER", "OOM: the band edge prompts")
    eq(H.get_oom_viper_prompt(0.06, false, true, true), nil, "OOM: mana above the band stays quiet")
    eq(H.get_oom_viper_prompt(0.01, true, true, true), nil, "OOM: an active Viper stays quiet")
    eq(H.get_oom_viper_prompt(0.01, false, false, true), nil, "OOM: an unknown Viper never prompts")
    eq(H.get_oom_viper_prompt(0.01, false, true, nil), nil, "OOM: the toggle off never prompts")
    eq(H.get_oom_viper_prompt(0.01, false, true, false), nil, "OOM: an explicit off never prompts")
    eq(H.get_oom_viper_prompt(nil, false, true, true), nil, "OOM: unknown mana never prompts")
    eq(H.get_oom_viper_prompt(0 / 0, false, true, true), nil, "OOM: NaN mana never prompts")

    -- Mana fraction + Viper knowledge/activity probes.
    local sb = build({ mana = { cur = 3, max = 100 } })
    eq(sb.ST.HUNTER.get_mana_fraction(), 0.03, "OOM: the fraction reads the power pair")
    eq(build().ST.HUNTER.get_mana_fraction(), nil, "OOM: an unreadable client hides")
    eq(sb.ST.HUNTER.is_viper_known(), false, "OOM: nothing learned means unknown Viper")
    eq(build({ known_spells = { [34074] = true } }).ST.HUNTER.is_viper_known(), true,
        "OOM: the TBC id reads known")
    eq(build({ known_spells = { [415423] = true } }).ST.HUNTER.is_viper_known(), true,
        "OOM: the SoD id reads known")
    eq(sb.ST.HUNTER.is_viper_active(), false, "OOM: no aura means inactive")
    sb.player_auras = { { name = "Aspect of the Viper", id = 34074, duration = 60, expiration = 100 } }
    sb.clock = 0
    eq(sb.ST.HUNTER.is_viper_active(), true, "OOM: the aura reads active")
end

--=========================================================================================
-- Lock and Load trap-proc badge (hunter_open §1): the throttled proc probe and the
-- pure prompt (badge layer only - the guide engine never reads it)
--=========================================================================================
do
    local H = build().ST.HUNTER
    eq(H.get_lnl_prompt(8, true), "LnL", "LnL: a live window prompts")
    eq(H.get_lnl_prompt(0.1, true), "LnL", "LnL: a nearly-spent window still prompts")
    eq(H.get_lnl_prompt(0, true), nil, "LnL: a spent window stays quiet")
    eq(H.get_lnl_prompt(-1, true), nil, "LnL: a negative window stays quiet")
    eq(H.get_lnl_prompt(8, nil), nil, "LnL: the toggle off never prompts")
    eq(H.get_lnl_prompt(8, false), nil, "LnL: an explicit off never prompts")
    eq(H.get_lnl_prompt(nil, true), nil, "LnL: an unknown window never prompts")
    eq(H.get_lnl_prompt(0 / 0, true), nil, "LnL: a NaN window never prompts")

    -- Throttled probe: the Wrath id, the rescan cache, re-scan, the SoD id, the
    -- English fallback and unrelated auras.
    local sb = build()
    local ST = sb.ST
    sb.player_auras = { { name = "Lock and Load", id = 56344, duration = 22, expiration = 10 } }
    sb.clock = 0
    eq(ST.HUNTER.get_lnl_remaining(ST, 0), 10, "LnL: the Wrath id returns the window")
    sb.player_auras = {}
    eq(ST.HUNTER.get_lnl_remaining(ST, 0.1), 10, "LnL: the rescan interval serves the cache")
    sb.clock = 1
    eq(ST.HUNTER.get_lnl_remaining(ST, 1), nil, "LnL: past the interval the scan re-runs")
    sb.player_auras = { { name = "Lock and Load", id = 415413, duration = 20, expiration = 19 } }
    sb.clock = 2
    eq(ST.HUNTER.get_lnl_remaining(ST, 2), 17, "LnL: the SoD id returns the window")
    sb.player_auras = { { name = "Lock and Load", id = 999999, duration = 20, expiration = 18 } }
    sb.clock = 3
    eq(ST.HUNTER.get_lnl_remaining(ST, 3), 15, "LnL: the English fallback matches by name")
    sb.player_auras = { { name = "Rapid Fire", id = 3045, duration = 15, expiration = 20 } }
    sb.clock = 4
    eq(ST.HUNTER.get_lnl_remaining(ST, 4), nil, "LnL: an unrelated aura never matches")
    -- The id matches without the name (a localized client renames the aura).
    sb.player_auras = { { name = "Unknown Aura", id = 415413, duration = 20, expiration = 25 } }
    sb.clock = 5
    eq(ST.HUNTER.get_lnl_remaining(ST, 5), 20, "LnL: the SoD id matches without the name")
end

--=========================================================================================
-- 19b) The class-side feature closures (the audit's H-03/H-05/H-16/H-17/H-18 rows):
-- the sourced ids and the gather wiring they close.
--=========================================================================================
do
    local sb = build()
    local ST = sb.ST
    local H = ST.HUNTER

    -- Serpent Sting: the sourced ranks (Era r1, the later rank, the Wrath rank).
    check(type(H.SERPENT_STING_IDS) == "table", "the Serpent Sting ranks are exported")
    eq(H.SERPENT_STING_IDS[13554], true, "serpent: the Era rank 13554 is listed")
    eq(H.SERPENT_STING_IDS[25295], true, "serpent: the later rank 25295 is listed")
    eq(H.SERPENT_STING_IDS[49001], true, "serpent: the Wrath rank 49001 is listed")
    eq(H.SERPENT_STING_IDS[1978], true, "serpent: rank 1 is listed (the shot guard's coverage)")
    -- Forever ranks (v2.2.8 top-end §10.3; DB2 SpellName 1.60.1.71091).
    for _, fid in ipairs({ 425728, 425729, 425730, 425732, 425733, 425734, 425735, 425736, 425737 }) do
        eq(H.SERPENT_STING_IDS[fid], true, "serpent: Forever rank " .. fid .. " is listed")
    end
    eq(H.SERPENT_STING_IDS[425731], nil, "serpent: 425731 has no DB2 SpellName row and stays unlisted")
    local serpent_count = 0
    for _ in pairs(H.SERPENT_STING_IDS) do serpent_count = serpent_count + 1 end
    eq(serpent_count, 13, "serpent: the sourced ranks plus rank 1 plus the Forever ranks are listed")

    -- Improved Steady Shot: the sourced aura id and the sim's duration.
    eq(H.ISS_AURA_ID, 53220, "ISS: the aura id is the sim's 53220")
    eq(H.ISS_DURATION_SECONDS, 12, "ISS: the sim's window is 12 s")

    -- Readiness: the sim's cooldown, the smart double-RF delay and the reset list.
    eq(H.READINESS_COOLDOWN_SECONDS, 180, "readiness: the sim's cooldown is 3 minutes")
    eq(H.READINESS_RF_HOLD_SECONDS, 10, "readiness: the smart double-RF delay is 10 s")
    check(H.READINESS_RESET_COOLDOWNS.rapid_fire == true, "readiness: Rapid Fire is reset")
    check(H.READINESS_RESET_COOLDOWNS.chimera == true, "readiness: Chimera Shot is reset")
    check(H.READINESS_RESET_COOLDOWNS.multi == true, "readiness: Multi-Shot is reset")
    check(H.READINESS_RESET_COOLDOWNS.kill_shot == true, "readiness: Kill Shot is reset")

    -- The Wrath Lock and Load source traps: the sourced ids and their durations.
    eq(H.TRAP_SPELLS[63672], "black_arrow", "trap: the Wrath Black Arrow 63672 is tracked")
    eq(H.TRAP_SPELLS[49067], "explosive_trap", "trap: the Wrath Explosive Trap 49067 is tracked")
    eq(H.TRAP_ACTIVE_DURATIONS.black_arrow, 30, "trap: the Black Arrow runs 30 s")
    eq(H.TRAP_ACTIVE_DURATIONS.explosive_trap, 30, "trap: the Explosive Trap runs 30 s")

    -- The gather: the LnL window is wired to the class's own throttled probe, so the
    -- engine's W-LnL arm can fire; without the aura it stays unknown (nil).
    local lnl_sb = build()
    lnl_sb.clock = 0
    lnl_sb.player_auras = { { name = "Lock and Load", id = 56344, duration = 22, expiration = 10 } }
    local gathered = lnl_sb.ST.HUNTER.gather_guide_inputs(lnl_sb.ST, {})
    check(gathered.lnl_ready == true or gathered.lnl_ready == nil,
        "gather: the LnL window reads the probe (a live aura or unknown)")
    -- The probe answers a boolean: the class writes true when the window is live.
    eq(gathered.lnl_ready, true, "gather: a live Lock and Load aura opens the window")
    -- Without the aura the window is unknown (nil), never a guess.
    local plain_sb = build()
    plain_sb.clock = 0
    local plain = plain_sb.ST.HUNTER.gather_guide_inputs(plain_sb.ST, {})
    eq(plain.lnl_ready, nil, "gather: no Lock and Load aura leaves the window unknown")
    -- The Serpent knowledge is nil until the client confirms a rank; with no known
    -- rank the debuff scan does not run at all, so the debuff stays unknown and
    -- the guard never withholds.
    eq(plain.serpent_known, nil, "gather: an unconfirmed Serpent rank stays unknown")
    eq(plain.serpent_active, nil, "gather: an unconfirmed Serpent rank leaves the debuff unknown")
    eq(plain_sb.target_aura_queries, 0, "gather: an unconfirmed Serpent rank costs no target scan")
    -- A client that knows a Serpent rank reports the knowledge.
    local sting_sb = build({ known = { [13554] = true } })
    sting_sb.clock = 0
    local sting = sting_sb.ST.HUNTER.gather_guide_inputs(sting_sb.ST, {})
    check(sting.serpent_known == true or sting.serpent_known == nil,
        "gather: the Serpent knowledge is a boolean or unknown")
end

--=========================================================================================
-- 19c) The Serpent Sting TARGET-DEBUFF feed (BS-3): the three-state scan that gives
-- the naked-Chimera guard its debuff source.
--   true  = the sting is up on the target
--   false = the scan ran against a real target and the sting is not on it
--   nil   = unknown (no target, or the secret-aura regime can hide the row)
-- The predicate matches the NAME first and the id second (the TBC Anniversary
-- client resolves by name, so its Serpent rank ids are not the sourced ones), and
-- the guard's semantics do not change: only a KNOWN-down sting withholds the
-- prompt, an unknown debuff never does.
--=========================================================================================
do
    -- A client that knows a Serpent rank (the knowledge gate the guard reads):
    -- the spell data carries 13554 and this player has learned it.
    local function serpent_client(opts)
        opts = opts or {}
        opts.known = opts.known or { [13554] = true }
        opts.known_spells = opts.known_spells or { [13554] = true }
        local sb = build(opts)
        sb.clock = 0
        sb.ST.HUNTER.resolve_guide_icons()
        return sb
    end
    local function gather(sb)
        return sb.ST.HUNTER.gather_guide_inputs(sb.ST, {})
    end

    -- The knowledge gate: a client that knows a rank reports it.
    local known_sb = serpent_client({ unit_exists = function() return true end })
    eq(gather(known_sb).serpent_known, true,
        "serpent: a client that knows a Serpent rank reports the knowledge")

    -- The sting is up on the target: the NAME leg matches (the TBC-shaped client,
    -- whose Serpent rank id is not one of the sourced ids).
    local up = serpent_client({ unit_exists = function() return true end })
    up.target_auras = { { name = "Serpent Sting", id = 99999, count = 1,
        duration = 16, expiration = 12 } }
    eq(gather(up).serpent_active, true, "serpent: the sting on the target reads as up (by name)")

    -- The id leg: a localized client renames the debuff, but the sourced rank id
    -- still matches it.
    local by_id = serpent_client({ unit_exists = function() return true end })
    by_id.target_auras = { { name = "Giftnatternbiss", id = 49001, count = 1,
        duration = 16, expiration = 12 } }
    eq(gather(by_id).serpent_active, true,
        "serpent: a sourced rank id matches without the English name")

    -- The Forever rank leg (v2.2.8 top-end §10.3): a Forever-only rank id on a
    -- localized client matches by id alone - this fires only because the class
    -- id table now carries the Forever ranks (425731 excluded: no DB2 row).
    local forever_id = serpent_client({ unit_exists = function() return true end })
    forever_id.target_auras = { { name = "Giftnatternbiss", id = 425736, count = 1,
        duration = 15, expiration = 12 } }
    eq(gather(forever_id).serpent_active, true,
        "serpent: a Forever rank id (425736 only) matches without the English name")

    -- The scan ran and the sting is not on the target: false (a known-down sting).
    local down = serpent_client({ unit_exists = function() return true end })
    down.target_auras = { { name = "Corruption", id = 11563, count = 1,
        duration = 6, expiration = 3 } }
    eq(gather(down).serpent_active, false,
        "serpent: a target without the sting reads as down")

    -- An unrelated debuff never matches (the scan is not an "any debuff" probe,
    -- and the name match is exact, never a prefix).
    local other = serpent_client({ unit_exists = function() return true end })
    other.target_auras = { { name = "Serpent Fang", id = 99998, count = 1,
        duration = 6, expiration = 3 } }
    eq(gather(other).serpent_active, false, "serpent: an unrelated debuff never matches")

    -- No target: there is nothing to scan, so the state is UNKNOWN (never "down").
    local no_target = serpent_client()
    no_target.target_auras = { { name = "Corruption", id = 11563, count = 1,
        duration = 6, expiration = 3 } }
    eq(gather(no_target).serpent_active, nil,
        "serpent: no target leaves the debuff unknown")
    eq(no_target.target_aura_queries, 0,
        "serpent: a client with no target spends no debuff scan")

    -- The secret-aura regime: a restricted row can hide the sting, so a missing
    -- sting is UNKNOWN, never "down".
    local secret = serpent_client({ unit_exists = function() return true end })
    secret.target_auras = { { name = "Serpent Sting", id = 49001, secret = true } }
    secret.st.api.auras_may_be_secret = function() return true end
    eq(gather(secret).serpent_active, nil,
        "serpent: a hidden debuff row reads as unknown, not as down")

    -- The same regime with a READABLE row: the scan still finds the sting (the
    -- regime alone does not blind the scan, only a hidden row does).
    local secret_readable = serpent_client({ unit_exists = function() return true end })
    secret_readable.target_auras = { { name = "Serpent Sting", id = 49001, count = 1,
        duration = 16, expiration = 12 } }
    secret_readable.st.api.auras_may_be_secret = function() return true end
    eq(gather(secret_readable).serpent_active, true,
        "serpent: a readable row still reads as up under the secret regime")

    -- The regime is off (the client says auras are not secret): a missing sting is
    -- an honest "down" again.
    local open = serpent_client({ unit_exists = function() return true end })
    open.target_auras = { { name = "Corruption", id = 11563, count = 1,
        duration = 6, expiration = 3 } }
    open.st.api.auras_may_be_secret = function() return false end
    eq(gather(open).serpent_active, false,
        "serpent: outside the secret regime a missing sting reads as down")

    -- With no known Serpent rank the guard can never withhold, so the scan does
    -- not run at all: no client pays for a scan it cannot use.
    local unknown_sb = build({ unit_exists = function() return true end })
    unknown_sb.clock = 0
    unknown_sb.target_auras = { { name = "Serpent Sting", id = 49001, count = 1,
        duration = 16, expiration = 12 } }
    local unknown_inputs = gather(unknown_sb)
    eq(unknown_inputs.serpent_known, nil,
        "serpent: an unlearned Serpent rank stays unknown")
    eq(unknown_inputs.serpent_active, nil,
        "serpent: an unlearned Serpent rank leaves the debuff unknown")
    eq(unknown_sb.target_aura_queries, 0,
        "serpent: an unlearned Serpent rank costs no target scan")
end

--=========================================================================================
-- 20) Melee-weave distance approximation (hunter_wa_map Secs 1-3, wago J3U7jOhMI)
--=========================================================================================
-- The WA's Dynamic switch (rotLogicMode 3) mapped onto our model: the live
-- band from main's LibRangeCheck poll (get_weave_band over ST's published
-- fields -- no new probe, no family branch, no C_ spell calls; TBC addon paths
-- stay NAME-based per operator ruling, WA-context C_-with-id is not addon
-- evidence). The inter-poll prog integrator is filed as a build spec (no live
-- caller without the widget lane -- see the note at the end of this block).
-- The engine reads the band but no rule yet (filed arm); the 50% tick, +/-0.7
-- geometry and red/purple WA colours are filed with the widget (our strip
-- keeps its palette).
do
    local H = build().ST.HUNTER

    -- Band: melee wins (the Mode-2 trigger analog), then ranged, then a known
    -- band beyond both, else unknown (never a guess).
    eq(H.get_weave_band(true, true, 0, 5), "melee",
        "band: melee wins over ranged")
    eq(H.get_weave_band(true, false, nil, nil), "melee",
        "band: melee alone reads melee")
    eq(H.get_weave_band(false, true, 0, 5), "ranged",
        "band: the hunter checker reads ranged")
    eq(H.get_weave_band(false, true, nil, nil), "ranged",
        "band: ranged needs no band")
    eq(H.get_weave_band(false, false, 40, nil), "out_of_range",
        "band: a known band beyond both checkers reads out of range")
    eq(H.get_weave_band(0, 0, 0, 5), "out_of_range",
        "band: 0/false probes read out of band, not unknown")
    eq(H.get_weave_band(false, false, nil, nil), nil,
        "band: all-false with no band reads unknown (hides, never far)")
    eq(H.get_weave_band(nil, nil, nil, nil), nil,
        "band: all-unknown reads unknown (hides, never far)")

    -- Family-independence: the same lib fields give the same band on TBC and
    -- Era (no family branch in the hunter path -- the lib's init is main-owned).
    do
        local tbc = build({ project = 5 })
        tbc.ST.in_melee_range = true
        eq(tbc.ST.HUNTER.get_weave_band(tbc.ST.in_melee_range,
            tbc.ST.in_ranged_range, tbc.ST.target_min_range,
            tbc.ST.target_max_range), "melee",
            "band: TBC melee reads melee with no spell probe")
        local era = build({ project = 2 })
        era.ST.in_melee_range = true
        eq(era.ST.HUNTER.get_weave_band(era.ST.in_melee_range,
            era.ST.in_ranged_range, era.ST.target_min_range,
            era.ST.target_max_range), "melee",
            "band: Era melee reads melee with no spell probe")
    end

    -- Gather end-to-end: the band rides the published lib fields, nothing else.
    do
        local sb = build()
        local ST = sb.ST
        eq(ST.HUNTER.gather_guide_inputs(ST, {}).weave_band, nil,
            "gather: no lib state reads unknown (never a guess)")
        ST.in_melee_range = true
        eq(ST.HUNTER.gather_guide_inputs(ST, {}).weave_band, "melee",
            "gather: the lib melee flip lands in the inputs")
        ST.in_melee_range = false
        ST.in_ranged_range = true
        eq(ST.HUNTER.gather_guide_inputs(ST, {}).weave_band, "ranged",
            "gather: the hunter checker lands in the inputs")
        ST.in_ranged_range = false
        ST.target_min_range, ST.target_max_range = 40, nil
        eq(ST.HUNTER.gather_guide_inputs(ST, {}).weave_band, "out_of_range",
            "gather: a known far band lands in the inputs")
        -- Every field is written on every call (the frozen input discipline).
        local out = { weave_band = "stale" }
        ST.in_melee_range, ST.in_ranged_range = nil, nil
        ST.target_min_range, ST.target_max_range = nil, nil
        eq(ST.HUNTER.gather_guide_inputs(ST, out).weave_band, nil,
            "gather: a stale band is cleared when the lib goes quiet")
    end

    -- Full-band zone publish + gather producers (audit228 hunter range):
    -- the strip publishes zone/tier/edges; the gather publishes exact
    -- yards, zones the weave band through the same edges, and produces
    -- the sniper tri-state (true only in the sniper band).
    do
        local sb = build_ui({ has_target = true, in_range = { ["Auto Shot"] = 1 }, target_yards = 8.5 })
        sb.ST.HUNTER.post_init(sb.ST)
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        local ui = sb.st.hunter_ui
        eq(ui.zone_state, "sweet_spot", "zone publish: 8.5 yd reads the sweet zone")
        eq(ui.zone_tier, "exact", "zone publish: yards answered -> exact tier")
        eq(ui.zone_edges.auto_max, 35, "zone publish: unreadable spellinfo falls back to DB2 35")
        eq(ui.zone_edges.sniper_max, 35,
            "zone publish: a non-Forever family collapses the sniper edge onto Auto")

        sb.target_yards = nil
        sb.in_range = { ["Wing Clip"] = 0, ["Auto Shot"] = 0, [19503] = 1 }
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.zone_state, "deadzone", "zone publish: probe-tier deadzone")
        eq(ui.zone_tier, "probe", "zone publish: spell probes answered -> probe tier")

        sb.in_range = nil
        sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
        eq(ui.zone_state, nil, "zone publish: all-unknown clears the zone, never out")
        eq(ui.zone_tier, nil, "zone publish: all-unknown clears the tier")

        -- Learned edges: a Hawk Eye 41 in the client spell data moves the
        -- Auto edge (never hardcoded); a cold read keeps the last learned.
        local prev_family = sb.st.family
        sb.st.family = "FOREVER"
        local prev_gsi = sb.st.api.GetSpellInfo
        sb.st.api.GetSpellInfo = function(id)
            if id == 75 then
                return "Auto Shot", nil, "icon", 0, 8, 41, 75
            end
            if id == 1310687 then
                return "Sniper Shot", nil, "icon", 4000, 8, 45, 1310687
            end
            return prev_gsi(id)
        end
        local bounds = ui.range_bounds()
        eq(bounds.auto_max, 41, "learned edges: Hawk Eye 41 read from client spell data")
        eq(bounds.sniper_max, 45, "learned edges: Sniper 45 on Forever")
        eq(bounds.shot_min, 8, "learned edges: shot min 8 learned")
        sb.st.api.GetSpellInfo = function() return nil end
        eq(ui.range_bounds().auto_max, 41,
            "learned edges: a cold spellinfo keeps the last learned edge")
        sb.st.api.GetSpellInfo = prev_gsi
        sb.st.family = prev_family

        -- Band helper: the sniper flag slots under melee/ranged.
        local band_hunter = sb.ST.HUNTER
        eq(band_hunter.get_weave_band(false, false, nil, nil, true), "sniper_only",
            "band: sniper flag reads sniper_only")
        eq(band_hunter.get_weave_band(false, true, nil, nil, true), "ranged",
            "band: ranged wins over sniper")
        eq(band_hunter.get_weave_band(true, false, nil, nil, true), "melee",
            "band: melee wins over sniper")

        -- Exact-tier gather on Forever: yards publish, zone, sniper producer.
        local fw = build_ui({ project = 18, has_target = true })
        fw.ST.HUNTER.post_init(fw.ST)
        local FST = fw.ST
        FST.target_distance = 40
        local inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.unit_distance, 40, "gather: unit_distance publishes the exact yards")
        eq(inp.weave_band, "sniper_only", "gather: 40 yd on Forever zones sniper_only")
        eq(inp.use_sniper_shot, true, "gather: the sniper-band producer fires")
        FST.target_distance = 20
        inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.weave_band, "ranged", "gather: 20 yd zones ranged")
        eq(inp.use_sniper_shot, nil, "gather: no sniper band at 20 yd (nil, never a guess)")
        FST.target_distance = 7
        inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.weave_band, "deadzone", "gather: 7 yd zones deadzone")
        FST.target_distance = 0 / 0
        inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.unit_distance, nil, "gather: a NaN distance publishes unknown (nil)")

        -- Probe-tier producer: no yards, sniper in range while auto is out.
        FST.target_distance = nil
        FST.in_melee_range, FST.in_ranged_range = false, false
        fw.in_range = { [75] = 0, [1310687] = 1 }
        inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.use_sniper_shot, true,
            "gather: probe-tier sniper producer (auto out, sniper in)")
        fw.in_range = { [75] = 1, [1310687] = 1 }
        inp = FST.HUNTER.gather_guide_inputs(FST, {})
        eq(inp.use_sniper_shot, nil, "gather: auto in range -> no sniper producer")

        -- Sniper knowledge probe (tri-state publish, Forever only).
        local known_sb = build({ project = 18, known_spells = { [1310687] = true } })
        eq(known_sb.ST.HUNTER.gather_guide_inputs(known_sb.ST, {}).sniper_known, true,
            "gather: a learned Sniper Shot publishes sniper_known true")
        local unknown_sb = build({ project = 18 })
        eq(unknown_sb.ST.HUNTER.gather_guide_inputs(unknown_sb.ST, {}).sniper_known, false,
            "gather: an unlearned Sniper Shot publishes false (not_known)")
    end

    -- Prog (the WA's per-frame integrator: speed/7*delta, 4.6 flip, cross
    -- reset, target-motion snap, +/-0.7 range) is FILED as a build spec in
    -- bench/hunter_weave_distance_2026-10-19.md: its live inputs (player
    -- speed/direction, target motion) need compat probes and its only caller
    -- is the filed widget, so landing it here would be a dead hook
    -- (wiring_check check 2). The band above is the wired half.
end

--=========================================================================================
-- 20b) Filed WA leftovers: no hand-rolled item probe, no C_Spell, no CLEU in scope
--=========================================================================================
-- The 5 yd item leg lives in the vendored LibRangeCheck-2.0 (item 8149 is
-- its 5-yard checker) and main's rf_update publishes it -- the hunter scope
-- spends no item probe of its own. TBC addon paths stay NAME-based with no
-- exceptions (operator ruling: the WA's C_Spell-with-id works in the WA
-- context, not the addon context -- take the MODEL, never the call shapes).
-- The live trap active-phase machines need main.lua CLEU registration (out of
-- scope, and only the active phase: the placed phase arms off the existing
-- spellcast hook).
-- This block pins the filed state in the three implementation files.
do
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end
    local impl = read("classes/hunter.lua") .. read("hunter_guide.lua")
        .. read("hunter_ui.lua")
    -- Comment-blind: the scope's own prose names the client API it routes through
    -- compat (A-4 names the numeric IsAutoRepeatSpell form); only real code counts.
    local impl_code = {}
    for line in impl:gmatch("[^\r\n]+") do
        if not line:match("^%s*%-%-") then
            impl_code[#impl_code + 1] = line
        end
    end
    local impl_exec = table.concat(impl_code, "\n")
    check(impl_exec:find("IsItemInRange") == nil,
        "filed: no IsItemInRange probe in the hunter scope (lib owns 8149)")
    check(impl_exec:find("item:8149") == nil,
        'filed: no "item:8149" query in the hunter scope (lib owns 8149)')
    check(impl_exec:find("C_Spell") == nil,
        "filed: no C_Spell call in the hunter scope (TBC addon paths stay name-based)")
    check(impl_exec:find("COMBAT_LOG_EVENT_UNFILTERED") == nil,
        "filed: no CLEU registration in the hunter scope (trap active-phase stays filed)")
end

--=========================================================================================
-- 20c) Melee-weave prog: the pure step (operator-reported WA dynamics, verbatim)
--=========================================================================================
-- bench/hunter_weave_distance_2026-10-19.md prog spec: prog in [-0.7, +0.7], melee
-- negative / ranged positive, re-anchor (lib melee flip -> 0, beats everything) >
-- target snap (+/-0.7 on the current side, +0.7 from exactly 0) > unknown/degenerate
-- hold (prev, defaults 0) > integrate (dir * (speed/7) * delta, clamped) with the
-- backpedal flip (speed < 4.6 flips dir, boundary-exact: 4.6 keeps).
do
    local H = build().ST.HUNTER
    local LIM, RUN, BACK = H.WEAVE_PROG_LIMIT, H.WEAVE_PROG_RUN_SPEED,
        H.WEAVE_PROG_BACKPEDAL_SPEED
    eq(LIM, 0.7, "prog: the bar range is +/-0.7")
    eq(RUN, 7, "prog: the step normalises by full run speed 7")
    eq(BACK, 4.6, "prog: the backpedal band sits below 4.6")

    -- Unknown inputs default: prev 0, dir +1 (the ranged side, matching the snap).
    do
        local prog, dir = H.step_weave_prog(nil, nil, nil, nil, nil, nil, nil)
        eq(prog, 0, "prog: all-unknown holds at the 0 default")
        eq(dir, 1, "prog: an unknown dir defaults to +1")
        prog, dir = H.step_weave_prog(0, 0, nil, nil, nil, nil, nil)
        eq(prog, 0, "prog: a non-sign dir still holds at 0")
        eq(dir, 1, "prog: a non-sign dir reads as +1")
        prog, dir = H.step_weave_prog(0 / 0, 1, 7, 0.5, false, false, nil)
        near(prog, 0.5, "prog: a NaN prev restarts from 0, then integrates")
        eq(dir, 1, "prog: run speed keeps dir after a NaN prev")
    end

    -- Integrate: dir * (speed/7) * delta, clamped to the bar.
    do
        local prog, dir = H.step_weave_prog(0, 1, 7, 0.5, false, false, nil)
        near(prog, 0.5, "prog: full run speed covers 0.5 in half a second")
        eq(dir, 1, "prog: run speed keeps dir")
        prog, dir = H.step_weave_prog(0.5, -1, 7, 0.5, false, false, nil)
        near(prog, 0, "prog: dir -1 walks back toward melee")
        eq(dir, -1, "prog: run speed keeps a -1 dir")
        prog = H.step_weave_prog(0.6, 1, 7, 1, false, false, nil)
        eq(prog, 0.7, "prog: the top clamp holds +0.7")
        prog = H.step_weave_prog(-0.6, -1, 7, 1, false, false, nil)
        eq(prog, -0.7, "prog: the bottom clamp holds -0.7")
    end

    -- Backpedal band: speed < 4.6 flips dir for the next tick; 4.6 itself keeps.
    do
        local prog, dir = H.step_weave_prog(0, 1, 3.5, 1, false, false, nil)
        near(prog, 0.5, "prog: the slow step still integrates")
        eq(dir, -1, "prog: backpedal speed flips dir")
        prog, dir = H.step_weave_prog(0, 1, 4.59, 1, false, false, nil)
        near(prog, 4.59 / 7, "prog: 4.59 still integrates the slow step")
        eq(dir, -1, "prog: 4.59 flips (just inside the band)")
        prog, dir = H.step_weave_prog(0, 1, 4.6, 1, false, false, nil)
        near(prog, 4.6 / 7, "prog: 4.6 still integrates the step")
        eq(dir, 1, "prog: 4.6 keeps dir (boundary-exact)")
        prog, dir = H.step_weave_prog(0.3, 1, 0, 0.5, false, false, nil)
        eq(prog, 0.3, "prog: standing still moves nothing")
        eq(dir, -1, "prog: standing still still flips dir (spec-literal)")
    end

    -- Re-anchor: a lib melee flip forces 0, beating the snap and the integrate.
    do
        local prog, dir = H.step_weave_prog(0.5, 1, 7, 0.5, true, false, nil)
        eq(prog, 0, "prog: melee enter re-anchors to 0")
        eq(dir, 1, "prog: melee enter keeps dir")
        prog, dir = H.step_weave_prog(-0.5, -1, 7, 0.5, false, true, nil)
        eq(prog, 0, "prog: melee exit re-anchors to 0")
        eq(dir, -1, "prog: melee exit keeps dir")
        prog, dir = H.step_weave_prog(0.5, 1, 7, 0.5, true, false, true)
        eq(prog, 0, "prog: re-anchor beats the target snap")
        eq(dir, 1, "prog: re-anchor keeps dir")
        prog = H.step_weave_prog(0.5, 1, 7, 0.5, nil, false, nil)
        near(prog, 0.7, "prog: an unknown flip is no edge (integrates, clamped)")
        prog = H.step_weave_prog(0.5, 1, 7, 0.5, true, nil, nil)
        near(prog, 0.7, "prog: an unknown previous flip is no edge")
    end

    -- Target-motion snap on the current side (+0.7 from exactly 0); only == true snaps.
    do
        local prog, dir = H.step_weave_prog(-0.2, 1, 7, 0.5, false, false, true)
        eq(prog, -0.7, "prog: a moving target snaps the melee side to -0.7")
        eq(dir, 1, "prog: the melee snap keeps dir")
        prog, dir = H.step_weave_prog(0.2, -1, 7, 0.5, false, false, true)
        eq(prog, 0.7, "prog: a moving target snaps the ranged side to +0.7")
        eq(dir, -1, "prog: the snap keeps dir")
        prog = H.step_weave_prog(0, 1, 7, 0.5, false, false, true)
        eq(prog, 0.7, "prog: the snap from exactly 0 takes the ranged side")
        prog, dir = H.step_weave_prog(0.2, 1, 0, 0.5, false, false, 1)
        eq(prog, 0.2, "prog: a non-true target flag never snaps (integrates the 0 step)")
        eq(dir, -1, "prog: the 0 step still flips dir")
    end

    -- Unknown/degenerate inputs hold prev with dir unchanged.
    do
        local prog, dir = H.step_weave_prog(0.3, -1, nil, 0.5, false, false, nil)
        eq(prog, 0.3, "prog: unanswered speed holds prev")
        eq(dir, -1, "prog: the hold keeps dir")
        prog, dir = H.step_weave_prog(0.3, -1, 0 / 0, 0.5, false, false, nil)
        eq(prog, 0.3, "prog: NaN speed holds")
        eq(dir, -1, "prog: NaN speed keeps dir")
        prog = H.step_weave_prog(0.3, -1, -1, 0.5, false, false, nil)
        eq(prog, 0.3, "prog: negative speed holds")
        prog = H.step_weave_prog(0.3, -1, math.huge, 0.5, false, false, nil)
        eq(prog, 0.3, "prog: infinite speed holds (never a clamped slam)")
        prog = H.step_weave_prog(0.3, -1, 7, nil, false, false, nil)
        eq(prog, 0.3, "prog: an unknown delta holds (first tick after enable)")
        prog = H.step_weave_prog(0.3, -1, 7, 0, false, false, nil)
        eq(prog, 0.3, "prog: a 0 delta holds (same-frame double tick)")
        prog = H.step_weave_prog(0.3, -1, 7, -0.5, false, false, nil)
        eq(prog, 0.3, "prog: a negative delta holds")
        prog = H.step_weave_prog(0.3, -1, 7, 0 / 0, false, false, nil)
        eq(prog, 0.3, "prog: a NaN delta holds")
    end
end

--=========================================================================================
-- 20d) Melee-weave prog: live wiring (toggle gate, lib flip, combat-exit clear)
--=========================================================================================
-- update_weave_prog is the pure step's only caller (wiring_check check 2) and runs from
-- on_bar_update; the toggle reads == true (nil = off: no reads, no state), the lib flip
-- re-anchors, combat exit clears the per-fight state.
do
    -- Toggle off (the shipped default, nil): no state is created and no client probe
    -- runs at all (a disabled widget performs no reads).
    do
        local reads = 0
        local sb = build({
            GetUnitSpeed = function() reads = reads + 1 end,
            IsPlayerMoving = function() reads = reads + 1 end,
        })
        local ST = sb.ST
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, nil, "prog: disabled creates no prog state")
        eq(ST.hunter_weave_dir, nil, "prog: disabled creates no dir state")
        eq(ST.hunter_weave_last_t, nil, "prog: disabled stamps no clock")
        eq(reads, 0, "prog: disabled performs no client reads")
    end

    -- Nil-safe on degenerate selves.
    do
        local ok, err = pcall(build().ST.HUNTER.update_weave_prog, {})
        check(ok, "prog: a self without a class table does not error ("
            .. tostring(err) .. ")")
        ok, err = pcall(build().ST.HUNTER.update_weave_prog, nil)
        check(ok, "prog: a nil self does not error (" .. tostring(err) .. ")")
    end

    -- Toggle on: the first tick holds at the 0 default (no last stamp yet), the next
    -- tick integrates live speed over the suite clock.
    do
        local speeds = { player = 7, target = 0 }
        local sb = build({
            GetUnitSpeed = function(unit) return speeds[unit] end,
            IsPlayerMoving = function() return true end,
        })
        local ST = sb.ST
        sb.class_db.hunter_weave_prog_enabled = true
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0, "prog: the first tick holds at 0 (unknown delta)")
        eq(ST.hunter_weave_dir, 1, "prog: the first tick carries dir +1")
        sb.clock = 0.5
        ST.HUNTER.update_weave_prog(ST)
        near(ST.hunter_weave_prog, 0.5, "prog: run speed integrates over delta")
        -- The lib flip re-anchors mid-fight.
        ST.in_melee_range = false
        sb.clock = 1.0
        ST.HUNTER.update_weave_prog(ST)
        near(ST.hunter_weave_prog, 0.7, "prog: no flip, no snap: integrates to the clamp")
        ST.in_melee_range = true
        sb.clock = 1.5
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0, "prog: the lib melee flip re-anchors live")
        -- A moving target snaps live (from re-anchored 0 to the ranged side).
        speeds.target = 3
        sb.clock = 2.0
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0.7, "prog: target motion snaps live")
        -- Unanswered speed while the player is known-moving holds prev (no 0-fill:
        -- the player may be moving; only a confirmed-not-moving reads as 0).
        speeds.player = nil
        speeds.target = 0
        sb.clock = 2.5
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0.7, "prog: unanswered speed + moving player holds")
        eq(ST.hunter_weave_dir, 1, "prog: the hold keeps dir")
    end

    -- The not-moving 0-fill: no speed probe, player confirmed still -> 0 speed.
    do
        local sb = build({
            GetUnitSpeed = function() return nil end,
            IsPlayerMoving = function() return false end,
        })
        local ST = sb.ST
        sb.class_db.hunter_weave_prog_enabled = true
        ST.hunter_weave_prog = 0.3
        ST.hunter_weave_dir = 1
        ST.hunter_weave_last_t = 0
        sb.clock = 0.5
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0.3, "prog: confirmed still holds prog")
        eq(ST.hunter_weave_dir, -1, "prog: the 0 step still flips dir")
    end

    -- Unanswered speed with unknown motion holds prev (never a 0 guess).
    do
        local sb = build({
            GetUnitSpeed = function() return nil end,
            IsPlayerMoving = function() return nil end,
        })
        local ST = sb.ST
        sb.class_db.hunter_weave_prog_enabled = true
        ST.hunter_weave_prog = 0.3
        ST.hunter_weave_dir = -1
        ST.hunter_weave_last_t = 0
        sb.clock = 0.5
        ST.HUNTER.update_weave_prog(ST)
        eq(ST.hunter_weave_prog, 0.3, "prog: unknown speed + unknown motion holds prev")
        eq(ST.hunter_weave_dir, -1, "prog: the hold keeps dir")
    end

    -- on_bar_update drives the update (the live caller): the ranged tick advances prog.
    do
        local speeds = { player = 7, target = 0 }
        local sb = build({
            GetUnitSpeed = function(unit) return speeds[unit] end,
            IsPlayerMoving = function() return true end,
        })
        local ST = sb.ST
        ST.interfaces_are_initialised = true
        sb.class_db.hunter_weave_prog_enabled = true
        ST.HUNTER.on_bar_update(ST, "ranged")
        eq(ST.hunter_weave_prog, 0, "prog: the ranged tick seeds the state")
        sb.clock = 0.5
        ST.HUNTER.on_bar_update(ST, "ranged")
        near(ST.hunter_weave_prog, 0.5, "prog: the ranged tick integrates")
        ST.HUNTER.on_bar_update(ST, "offhand")
        near(ST.hunter_weave_prog, 0.5, "prog: other hands never drive the update")
    end

    -- Combat exit clears the per-fight state (a minutes-old stamp must not slam the
    -- next pull to a limit); the band repopulates from the lib poll.
    do
        local sb = build()
        local ST = sb.ST
        ST.hunter_weave_prog = 0.5
        ST.hunter_weave_dir = -1
        ST.hunter_weave_prev_melee = true
        ST.hunter_weave_last_t = 90
        ST.HUNTER.on_combat_exit(ST)
        eq(ST.hunter_weave_prog, nil, "prog: combat exit clears prog")
        eq(ST.hunter_weave_dir, nil, "prog: combat exit clears dir")
        eq(ST.hunter_weave_prev_melee, nil, "prog: combat exit clears the melee leg")
        eq(ST.hunter_weave_last_t, nil, "prog: combat exit clears the stamp")
    end
end

--=========================================================================================
-- 21) Trap data hygiene (hunter_wa_map §6, wago eEJOoHci- TBC pack)
--=========================================================================================
-- WA CLIENT-OBSERVED (the pack ran on a TBC client), SIM-UNCONFIRMED as timings:
-- the five castable trap ids, the 60 s placed window, the per-trap active
-- lengths and the Clever-adjusted Freezing/Frost pair. Effect ids ride comments
-- only (the filed CLEU lane's plug-in point).
do
    local f = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
    local source = f:read("*a")
    f:close()

    local block = source:match("ST%.HUNTER%.TRAP_SPELLS%s*=%s*{(.-)}")
    check(type(block) == "string", "the TRAP_SPELLS table is found in the source")
    block = block or ""
    local ids = {}
    for n in block:gmatch("%[(%d+)%]") do ids[tonumber(n)] = true end
    local count = 0
    for _ in pairs(ids) do count = count + 1 end
    eq(count, 7, "TRAP_SPELLS holds the five WA trap ids plus the two Wrath LnL sources")
    for _, id in ipairs({ 34600, 13813, 13795, 1499, 13809 }) do
        eq(ids[id], true, "TRAP_SPELLS keeps " .. id .. " (WA CLIENT-OBSERVED)")
    end
    eq(source:find("TRAP_PLACED_DURATION%s*=%s*60[^%.%d]", 1) ~= nil, true,
        "the placed window is the WA 60 s")
    for _, pair in ipairs({ { "snake", 15 }, { "explosive", 20 },
        { "immolation", 15 }, { "freezing", 20 }, { "frost", 30 } }) do
        check(source:find(pair[1] .. "%s*=%s*" .. pair[2], 1) ~= nil,
            "the " .. pair[1] .. " active length is the WA " .. pair[2] .. " s")
    end
    for _, id in ipairs({ 13812, 13797, 3355, 13810 }) do
        check(source:find(tostring(id), 1, true) ~= nil,
            "effect id " .. id .. " is recorded for the filed CLEU lane")
    end
    check(source:find('TRAP_CLEVER_KEYS%s*=%s*{%s*freezing%s*=%s*true%s*,%s*frost%s*=%s*true%s*}', 1) ~= nil,
        "only Freezing/Frost ride the Clever multiplier (WA)")
    check(source:find("CLEVER_TRAPS_BONUS%s*=%s*0%.15", 1) ~= nil,
        "the Clever bonus is the WA 0.15 per rank")
    check(source:find("19239", 1, true) ~= nil,
        "the Clever probe id 19239 is recorded (filed compat probe)")
end

--=========================================================================================
-- 22) Clever Traps math + active durations (pure, nil-safe)
--=========================================================================================
do
    local H = build().ST.HUNTER
    eq(H.clever_traps_mult(nil), 1.0, "clever: unknown rank reads 1.0 (never guess)")
    eq(H.clever_traps_mult(0), 1.0, "clever: rank 0 reads 1.0")
    eq(H.clever_traps_mult(-1), 1.0, "clever: a negative rank reads 1.0")
    eq(H.clever_traps_mult(0 / 0), 1.0, "clever: NaN reads 1.0")
    eq(H.clever_traps_mult("2"), 1.0, "clever: a non-number reads 1.0")
    eq(H.clever_traps_mult(1), 1.15, "clever: rank 1 reads 1.15 (WA 1 + 0.15 x rank)")
    eq(H.clever_traps_mult(2), 1.30, "clever: rank 2 reads 1.30")
    eq(H.clever_traps_mult(3), 1.45, "clever: rank 3 reads 1.45")

    eq(H.get_trap_active_duration("freezing", nil), 20, "active: Freezing untalented is 20 s")
    eq(H.get_trap_active_duration("freezing", 1), 23, "active: Freezing rank 1 is 23 s")
    eq(H.get_trap_active_duration("frost", 2), 39, "active: Frost rank 2 is 39 s")
    eq(H.get_trap_active_duration("snake", 3), 15, "active: Snake ignores the talent")
    eq(H.get_trap_active_duration("explosive", 2), 20, "active: Explosive ignores the talent")
    eq(H.get_trap_active_duration("immolation", 1), 15, "active: Immolation ignores the talent")
    eq(H.get_trap_active_duration("bogus", 2), nil, "active: an unknown key never guesses")
    eq(H.get_trap_active_duration(nil, 2), nil, "active: a nil key never guesses")
end

--=========================================================================================
-- 23) Trap placed-phase wiring (spellcast hook arms, bar tick expires)
--=========================================================================================
do
    -- post_init starts empty (no live trap, no Clever rank until the filed probe).
    do
        local sb = build()
        sb.ST.HUNTER.post_init(sb.ST)
        eq(sb.ST.hunter_trap, nil, "trap: no trap after post_init")
        eq(sb.ST.hunter_clever_rank, nil, "trap: no Clever rank after post_init")
    end

    -- A landed trap cast arms the tracker with the WA 60 s window.
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 1499)
        check(type(ST.hunter_trap) == "table", "trap: a Freezing cast arms the tracker")
        eq(ST.hunter_trap.key, "freezing", "trap: the 1499 cast arms Freezing")
        eq(ST.hunter_trap.phase, "placed", "trap: the wired phase is placed")
        eq(ST.hunter_trap.spell_id, 1499, "trap: the cast id is kept for the icon lane")
        eq(ST.hunter_trap.placed_at, 0, "trap: the stamp is the suite clock")
        eq(ST.hunter_trap.duration, 60, "trap: the window is the WA 60 s")
        eq(ST.hunter_trap.active_duration, 20, "trap: the Clever-adjusted active length is stamped")
    end

    -- A second trap replaces the first (one trap at a time, WA otherTraps verbatim).
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 1499)
        sb.clock = 10
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 13813)
        eq(ST.hunter_trap.key, "explosive", "trap: the second cast replaces the first")
        eq(ST.hunter_trap.placed_at, 10, "trap: the replacement re-stamps the clock")
    end

    -- Foreign and nil ids arm nothing; failed casts arm nothing.
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 12345)
        eq(ST.hunter_trap, nil, "trap: a foreign id arms nothing")
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, nil)
        eq(ST.hunter_trap, nil, "trap: a nil id arms nothing")
        ST.HUNTER.on_spellcast_failed_quiet(ST, "player", nil, 1499)
        eq(ST.hunter_trap, nil, "trap: a failed cast arms nothing")
        local ok, err = pcall(ST.HUNTER.note_trap_cast, nil, 1499)
        check(ok, "trap: a nil self does not error (" .. tostring(err) .. ")")
        ok, err = pcall(ST.HUNTER.update_trap, nil)
        check(ok, "trap: expiry on a nil self does not error (" .. tostring(err) .. ")")
    end

    -- R1 name-carrying payloads: the name rides the guid slot when the id is
    -- absent, so the same cast arms the same key by name. The fixture book
    -- resolves the trap names, so these legs pin the live-resolution path.
    -- Both Explosive ranks share one English name, so the family picks the key
    -- (Wrath takes the WotLK rank, TBC the classic rank). A foreign name arms
    -- nothing.
    do
        local function trap_book(id)
            local names = {
                [1499] = "Freezing Trap",
                [13813] = "Explosive Trap",
                [13795] = "Immolation Trap",
            }
            if names[id] then
                return names[id], nil, "icon_" .. id, 0, 0, 0, id
            end
            return nil
        end
        local tbc = build({ project = 5, GetSpellInfo = trap_book })
        local T = tbc.ST
        T.HUNTER.on_spellcast_succeeded(T, "player", "Freezing Trap", nil)
        check(type(T.hunter_trap) == "table", "trap: a TBC name-carrying Freezing cast arms the tracker")
        eq((T.hunter_trap or {}).key, "freezing", "trap: the Freezing name arms Freezing")
        T.HUNTER.on_spellcast_succeeded(T, "player", "Explosive Trap", nil)
        eq((T.hunter_trap or {}).key, "explosive", "trap: TBC takes the classic Explosive rank by name")
        local wrath = build()
        local W = wrath.ST
        W.HUNTER.on_spellcast_succeeded(W, "player", "Explosive Trap", nil)
        check(type(W.hunter_trap) == "table", "trap: a Wrath name-carrying Explosive cast arms the tracker")
        eq((W.hunter_trap or {}).key, "explosive_trap", "trap: Wrath takes the WotLK Explosive rank by name")
        T.HUNTER.on_spellcast_succeeded(T, "player", "Scare Beast", nil)
        eq((T.hunter_trap or {}).key, "explosive", "trap: a foreign name replaces nothing")
        local fresh = build()
        fresh.ST.HUNTER.on_spellcast_succeeded(fresh.ST, "player", "Scare Beast", nil)
        eq(fresh.ST.hunter_trap, nil, "trap: a foreign name arms nothing")
    end

    -- Expiry: holds inside the window, clears on its edge; malformed clears, an
    -- unknown clock holds.
    do
        local sb = build()
        local ST = sb.ST
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 1499)
        ST.HUNTER.update_trap(ST, 59.9)
        check(ST.hunter_trap ~= nil, "trap: 59.9 s holds the placed trap")
        near(ST.HUNTER.get_trap_remaining(ST, 59.9), 0.1, "trap: the remaining counts down")
        -- P2 trigger clear (R2): the placed trap's effect aura on the target
        -- from the player springs it inside the window.
        sb.target_auras = { { name = "Freezing Trap", id = 1499, duration = 20, expiration = 30 } }
        ST.HUNTER.update_trap(ST, 20)
        eq(ST.hunter_trap, nil, "trap: the effect aura springs the placed trap inside its window (P2 trigger clear)")
        sb.target_auras = nil
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 1499)
        ST.HUNTER.update_trap(ST, 30)
        check(ST.hunter_trap ~= nil, "trap: no effect aura holds the placed trap (expiry still owns the tail)")
        ST.HUNTER.update_trap(ST, 60)
        eq(ST.hunter_trap, nil, "trap: the 60 s edge expires the trap")
        eq(ST.HUNTER.get_trap_remaining(ST, 60), nil, "trap: an expired window reads nil")
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 1499)
        ST.HUNTER.update_trap(ST, 0 / 0)
        check(ST.hunter_trap ~= nil, "trap: an unknown clock holds (never guess)")
        eq(ST.HUNTER.get_trap_remaining(ST, 0 / 0), nil, "trap: an unknown clock reads nil")
        eq(ST.HUNTER.get_trap_remaining(ST, nil), 60, "trap: a nil now reads the live clock")
        ST.hunter_trap = {}
        ST.HUNTER.update_trap(ST, 10)
        eq(ST.hunter_trap, nil, "trap: a malformed state clears")
        ST.hunter_trap = {}
        eq(ST.HUNTER.get_trap_remaining(ST, 10), nil, "trap: a malformed state reads nil")
        eq(ST.HUNTER.get_trap_remaining(nil, 10), nil, "trap: a nil self reads nil")
    end

    -- on_bar_update drives the expiry on the live tick; combat exit keeps the
    -- armed trap (it must survive the pull; the 60 s window bounds it).
    do
        local sb = build()
        local ST = sb.ST
        ST.interfaces_are_initialised = true
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 13809)
        sb.clock = 61
        ST.HUNTER.on_bar_update(ST, "mainhand")
        eq(ST.hunter_trap, nil, "trap: the bar tick expires the window")
        ST.HUNTER.on_spellcast_succeeded(ST, "player", nil, 13809)
        ST.HUNTER.on_combat_exit(ST)
        check(ST.hunter_trap ~= nil, "trap: combat exit keeps the armed trap (documented)")
    end

    -- Sim wins by construction: the engine never reads trap state (no APL
    -- branches on trap timing, hunter_open §1). No gather input, no rule arm.
    -- The subject is the class's FREEZING TRAP placement state (the armed-trap
    -- timer the class keeps): the APL UTILITY layer's Explosive Trap and
    -- Immolation Trap rows are their own SPELLS with their own cooldowns (the
    -- WotLK mm/sv APLs' i=6 and the Forever APL's i=5), not the placement
    -- state, so the pin reads the placement names.
    do
        local f = assert(io.open(ROOT .. "hunter_guide.lua", "r"))
        local guide_src = f:read("*a")
        f:close()
        check(guide_src:find("inputs%.trap", 1, true) == nil,
            "trap: the pure engine declares no trap input")
        check(guide_src:find("trap_placed", 1, true) == nil,
            "trap: the pure engine declares no trap gate")
        check(guide_src:find("hunter_trap", 1, true) == nil,
            "trap: the pure engine never reads the class's armed-trap state")
        check(guide_src:find("inputs%.rotation_tier", 1, true) == nil,
            "trap: the tier readout stays out of the engine too (display-only)")
        local f2 = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
        local class_src = f2:read("*a")
        f2:close()
        check(class_src:find("inputs%.trap", 1, true) == nil,
            "trap: the gather writes no trap input")
        check(class_src:find("inputs%.hunter_trap", 1, true) == nil,
            "trap: the gather leaks no trap state")
    end
end

--=========================================================================================
-- M1: filed prog row - the weave prog state is write-only until the widget lane.
-- No frame reads hunter_weave_prog (grep-pin pattern): the toggle-gated writer
-- (classes/hunter.lua update_weave_prog) owns it, hunter_ui.lua never consumes it.
--=========================================================================================
do
    local f = assert(io.open(ROOT .. "hunter_ui.lua", "r"))
    local ui_src = f:read("*a")
    f:close()
    check(ui_src:find("hunter_weave_prog", 1, true) == nil,
        "M1: no frame reads hunter_weave_prog (prog stays write-only until the widget lane)")
end

--=========================================================================================
-- P: forced-move drill shot table (the panel's simulated casts)
--=========================================================================================
-- The drill's simulated shots: keys, labels and cast times. Cast times mirror the
-- guide's frozen base casts (no invented numbers); spell ids ride the class rank
-- tables (icon resolution only).
do
    local sb = build()
    local H = sb.ST.HUNTER

    eq(H.PRACTICE_SCENARIO_KEY, "hunter_forced_move",
        "drill: the registry scenario key")
    eq(H.get_practice_scenario_key(), "hunter_forced_move",
        "drill: the key accessor (the UI routing consumer)")

    check(type(H.PRACTICE_SHOTS) == "table", "drill: the shot table exists")
    eq(#H.PRACTICE_SHOTS, 4, "drill: four simulated shots (steady/multi/aimed/sniper)")
    eq(H.PRACTICE_SHOT_ORDER[1], "steady", "drill: shot order starts with steady")
    eq(H.PRACTICE_SHOT_ORDER[2], "multi", "drill: shot order continues with multi")
    eq(H.PRACTICE_SHOT_ORDER[3], "aimed", "drill: shot order ends with aimed")
    do
        local saved_family = sb.st.family
        sb.st.family = "ERA"
        local era_order = H.practice_shot_order()
        eq(#era_order, 3, "drill order: non-FOREVER keeps the shipped three-shot order")
        eq(era_order[1], "steady", "drill order: non-FOREVER still starts with steady")
        sb.st.family = "FOREVER"
        local fv_order = H.practice_shot_order()
        -- The drill must be RUNNABLE: practice_start_drill refuses an order
        -- with an unresolved key, so every offered Forever shot resolves and
        -- the order keeps the sniper->aimed->multi priority among those that do.
        check(#fv_order > 0, "drill order: FOREVER offers at least one shot")
        local priority = { sniper = 1, aimed = 2, multi = 3 }
        local last = 0
        for i = 1, #fv_order do
            local key = fv_order[i]
            eq(priority[key] ~= nil and priority[key] > last, true,
                "drill order: FOREVER keeps priority order at " .. tostring(key))
            last = priority[key] or last
            check(H.practice_shot_spell_id(key) ~= nil,
                "drill order: FOREVER shot resolves an icon " .. tostring(key))
        end
        eq(fv_order[1] ~= "steady", true, "drill order: FOREVER never offers Steady Shot")
        sb.st.family = saved_family
    end

    eq(H.practice_cast_time("steady"), 1.5, "drill: steady sim cast 1.5 s")
    eq(H.practice_cast_time("multi"), 0.5, "drill: multi sim cast 0.5 s")
    eq(H.practice_cast_time("aimed"), 3.0, "drill: aimed sim cast 3.0 s")
    eq(H.practice_cast_time("sniper"), 4.0, "drill: sniper sim cast 4.0 s (the guide frozen fallback)")
    eq(H.practice_cast_time("bogus"), nil,
        "drill: unknown shot reads nil (never a guessed cast)")
    eq(H.practice_cast_time(nil), nil, "drill: nil shot reads nil")

    eq(H.practice_shot_label("steady"), "Steady Shot", "drill: steady label")
    eq(H.practice_shot_label("multi"), "Multi-Shot", "drill: multi label")
    eq(H.practice_shot_label("aimed"), "Aimed Shot", "drill: aimed label")
    eq(H.practice_shot_label("sniper"), "Sniper Shot", "drill: sniper label")
    eq(H.practice_shot_label("bogus"), nil, "drill: unknown shot has no label")

    -- Cast times match the guide's frozen base casts exactly (loaded pure here so
    -- the drill cannot drift from the engine it practices).
    local genv = setmetatable({}, { __index = _G })
    local gmod = assert(loadfile(ROOT .. "hunter_guide.lua"))
    setfenv(gmod, genv)
    local okg, errg = pcall(function() gmod("SwedgeTimer", sb.st) end)
    check(okg, "drill: hunter_guide.lua loads pure (" .. tostring(errg) .. ")")
    local hg = sb.st.hunter_guide
    eq(H.practice_cast_time("steady"), hg.STEADY_CAST_SECONDS_DEFAULT,
        "drill: steady mirrors the guide base cast")
    eq(H.practice_cast_time("multi"), hg.MULTI_CAST_SECONDS_DEFAULT,
        "drill: multi mirrors the guide base cast")
    eq(H.practice_cast_time("aimed"), hg.AIMED_CAST_SECONDS_DEFAULT,
        "drill: aimed mirrors the guide base cast")
    eq(H.practice_cast_time("steady"), H.CAST_TIME_FALLBACK.steady.TBC,
        "drill: steady mirrors the per-client TBC fallback")
    eq(H.practice_cast_time("multi"), H.CAST_TIME_FALLBACK.multi.ERA,
        "drill: multi mirrors the per-client Era fallback")
    eq(H.practice_cast_time("aimed"), H.CAST_TIME_FALLBACK.aimed.ERA,
        "drill: aimed mirrors the per-client Era fallback")
end

--=========================================================================================
-- Per-client cast-time fallbacks (the hunter seam's cast-time table)
--=========================================================================================
-- ST.HUNTER.CAST_TIME_FALLBACK scopes the cold-cache fallback by family (sim/archive
-- sourced, CLIENT-UNCONFIRMED where tagged in classes/hunter.lua); the live
-- GetSpellInfo probe always wins when the spell data answers. TBC-name / Era-id
-- discipline holds throughout: the table is keyed by the compat family token, and
-- the state queries behind every probe already run by name on TBC and by id on
-- Era (§10b above).
do
    local tbc = build({ project = 5 })
    eq(tbc.st.family, "TBC", "the project-5 fixture reads the TBC family token")
    eq(tbc.ST.HUNTER.cast_time_fallback("steady"), 1.5,
        "TBC: the Steady fallback reads 1.5 s")
    eq(tbc.ST.HUNTER.cast_time_fallback("multi"), 0.5,
        "TBC: the Multi fallback reads 0.5 s")
    eq(tbc.ST.HUNTER.cast_time_fallback("aimed"), nil,
        "TBC: no Aimed fallback (the Era weave never fires here)")
    eq(tbc.ST.HUNTER.cast_time_fallback("sniper"), nil,
        "TBC: no Sniper fallback (the Forever cast never fires here)")
    local era = build({ project = 2 })
    eq(era.st.family, "ERA", "the project-2 fixture reads the ERA family token")
    eq(era.ST.HUNTER.cast_time_fallback("steady"), nil,
        "Era: no Steady fallback (the spell does not exist here)")
    eq(era.ST.HUNTER.cast_time_fallback("multi"), 0.5,
        "Era: the Multi fallback reads 0.5 s")
    eq(era.ST.HUNTER.cast_time_fallback("aimed"), 3.0,
        "Era: the Aimed fallback reads 3.0 s")
    local wrath = build({ project = 11 })
    eq(wrath.ST.HUNTER.cast_time_fallback("steady"), 1.5,
        "Wrath: the Steady fallback reads 1.5 s")
    eq(wrath.ST.HUNTER.cast_time_fallback("multi"), 0.5,
        "Wrath: the Multi fallback reads 0.5 s")
    eq(wrath.ST.HUNTER.cast_time_fallback("aimed"), nil,
        "Wrath: no Aimed fallback (the Wrath prompt is instant)")
    local fw = build({ project = 18 })
    eq(fw.ST.HUNTER.cast_time_fallback("steady"), nil,
        "Forever: no Steady fallback (the client has no Steady Shot at all)")
    eq(fw.ST.HUNTER.cast_time_fallback("sniper"), 4.0,
        "Forever: the Sniper fallback reads 4.0 s")
    eq(fw.ST.HUNTER.cast_time_fallback("multi"), nil,
        "Forever: no Multi fallback (Multi never prompts here)")
    eq(tbc.ST.HUNTER.cast_time_fallback("bogus"), nil,
        "an unknown shot reads nil (never a guessed cast)")
    eq(tbc.ST.HUNTER.cast_time_fallback(nil), nil,
        "a nil shot reads nil")
end

--=========================================================================================
-- Q: drill icon spell ids (family rank, unknown hides)
--=========================================================================================
do
    -- Default fixture spell data knows Multi-Shot ranks 2643/27021 only.
    local sb = build()
    local H = sb.ST.HUNTER
    eq(H.practice_shot_spell_id("multi"), 27021,
        "drill: multi resolves the highest known rank")
    eq(H.practice_shot_spell_id("steady"), nil,
        "drill: steady unknown hides (never a guessed id)")
    eq(H.practice_shot_spell_id("aimed"), nil,
        "drill: aimed unknown hides (never a guessed id)")
    eq(H.practice_shot_spell_id("bogus"), nil,
        "drill: unknown shot resolves nil")
    eq(H.practice_shot_spell_id(nil), nil,
        "drill: nil shot resolves nil")

    -- A client that knows a Steady rank resolves it (TBC Anniversary shape).
    local tbc = build({ project = 5,
        GetSpellInfo = function(id)
            if id == 34120 then return "Steady Shot", nil, "icon", 0, 0, 0, id end
            return nil
        end,
    })
    eq(tbc.ST.HUNTER.practice_shot_spell_id("steady"), 34120,
        "drill: TBC steady resolves the client rank")

    -- An absent resolver answers nil instead of throwing. The class resolves through
    -- the state API (audit F4), so that is the entry point the guard reads; a fresh
    -- sandbox keeps the cached resolution above out of the answer.
    local bare = build()
    bare.st.api.get_family_spell_id_state = nil
    eq(bare.ST.HUNTER.practice_shot_spell_id("multi"), nil,
        "drill: absent resolver hides (never throws)")
end

--=========================================================================================
-- R: drill session lifecycle (through the real harness shell)
--=========================================================================================
-- Start/run/grade exactly as the panel drives it: new session, begun windows run,
-- simulated casts grade S/A/B/C/D/F, ticks report window transitions, stop ends it.
local function load_practice(st)
    local penv = setmetatable({}, { __index = _G })
    local pmod = assert(loadfile(ROOT .. "practice.lua"))
    setfenv(pmod, penv)
    local ok, err = pcall(function() pmod("SwedgeTimer", st) end)
    check(ok, "drill: practice.lua loads (" .. tostring(err) .. ")")
end

do
    local sb = build({ project = 5 })
    load_practice(sb.st)
    local H = sb.ST.HUNTER
    local pr = sb.st.practice
    check(pr ~= nil and pr.harness ~= nil, "drill: the harness shell exists")

    -- Registry discovery: the top-level Practice tab lists this drill for hunters.
    local found = pr.harness.scenarios_for_class("HUNTER")
    eq(#found, 1, "drill: one hunter scenario is registered")
    eq(found[1].key, "hunter_forced_move",
        "drill: the hunter scenario is the forced-move drill")

    local now = 1000
    local sess = H.practice_new_session(now)
    check(type(sess) == "table", "drill: new session")
    eq(sess.active, false, "drill: a new session is unbegun (no windows yet)")
    eq(H.practice_begin_session(sess, now), true, "drill: begin runs the windows")
    check(sess.active == true and #sess.windows == 5,
        "drill: begun session carries the five windows")
    eq(H.practice_begin_session(sess, now), false,
        "drill: re-begin is rejected (no double run)")
    eq(H.practice_begin_session(nil, now), false,
        "drill: begin on nil is rejected")

    -- Grades: inside a window is F, running into the next is C, margin bands the rest.
    local w1, w2 = sess.windows[1], sess.windows[2]
    eq(H.practice_cast(sess, w1.start_time + 0.1, "steady"), "F",
        "drill: casting inside a move window is F")
    eq(H.practice_cast(sess, w2.start_time - 1.0, "steady"), "C",
        "drill: a cast running into the next window is C")
    eq(H.practice_cast(sess, w2.start_time - 1.8, "steady"), "B",
        "drill: a 0.3 s margin is B")
    eq(H.practice_cast(sess, w2.start_time - 2.5, "steady"), "A",
        "drill: a 1.0 s margin is A")
    local last = sess.windows[#sess.windows]
    eq(H.practice_cast(sess, last.end_time + 10, "steady"), "S",
        "drill: a clear cast with margin is S")

    -- Unscorable casts never grade (unknown shot, idle run, malformed session).
    eq(H.practice_cast(sess, now, "bogus"), nil,
        "drill: unknown shot never grades")
    local idle = H.practice_new_session(now)
    eq(H.practice_cast(idle, now, "steady"), nil,
        "drill: casts outside a run never score")
    eq(H.practice_cast(nil, now, "steady"), nil,
        "drill: nil session never grades")

    -- Ticks report the window transitions; the info clock reads the fight start.
    local out = H.practice_tick(sess, w1.start_time, 0.05, {})
    eq(out.move_started, true, "drill: the tick opens the window")
    out = H.practice_tick(sess, w1.end_time + 0.01, 0.05, {})
    eq(out.move_ended, true, "drill: the tick closes the window")
    local idle_out = H.practice_tick(idle, now, 0.05, nil)
    check(type(idle_out) == "table", "drill: idle tick answers a table")
    eq(idle_out.move_started, nil, "drill: idle tick reports no transition")

    -- Status line: idle / press-fight / MOVE / countdown / clear.
    eq(H.practice_status(nil, now), "Drill idle",
        "drill: nil session reads idle")
    eq(H.practice_status(idle, now), "Press Start Fight",
        "drill: unbegun session prompts the fight")
    eq(H.practice_status(sess, w1.start_time + 0.1), "MOVE - hold casts!",
        "drill: open window prompts the move")
    check(H.practice_status(sess, w1.end_time + 1, now):find("Move in") ~= nil,
        "drill: closed window counts the next move down")
    eq(H.practice_status(sess, last.end_time + 10), "Windows clear - cast freely",
        "drill: no windows left reads clear")

    -- Fight clock and the combat-pause shift.
    near(H.practice_fight_elapsed(sess, now + 5), 5,
        "drill: the fight clock reads the run start")
    eq(H.practice_fight_elapsed(idle, now), nil,
        "drill: idle run has no fight clock")
    eq(H.practice_fight_elapsed(nil, now), nil,
        "drill: nil session has no fight clock")
    local started_at, first_start = sess.started_at, sess.windows[1].start_time
    H.practice_shift_pause(sess, 5)
    eq(sess.started_at, started_at + 5,
        "drill: the pause shifts the fight start")
    eq(sess.windows[1].start_time, first_start + 5,
        "drill: the pause shifts the windows")
    H.practice_shift_pause(sess, 0)
    eq(sess.windows[1].start_time, first_start + 5,
        "drill: a zero shift is a no-op")
    H.practice_shift_pause(sess, 0 / 0)
    eq(sess.windows[1].start_time, first_start + 5,
        "drill: a NaN shift is a no-op")
    H.practice_shift_pause(nil, 5)
    check(true, "drill: shifting nil never throws")

    -- Scoring rides the shared accumulator (session score + bests downstream).
    local score = pr.new_score()
    local grade = H.practice_cast(sess, last.end_time + 10, "multi")
    pr.record_attempt(score, grade, nil)
    local summary = pr.score_summary(score)
    eq(summary.attempts, 1, "drill: the graded cast records one attempt")
    eq(summary.hits, 1, "drill: a clean cast is a hit")
    pr.harness.record_session_attempt(sess,
        H.practice_cast(sess, w1.start_time + 0.1, "steady"))
    local sess_summary = pr.harness.session_summary(sess)
    eq(sess_summary.attempts, 1, "drill: the session scores the F attempt")
    eq(sess_summary.hits, 0, "drill: the F attempt is not a hit")

    -- Stop ends the run; casts after stop never score again.
    eq(H.practice_end_session(sess, now), true, "drill: stop ends the run")
    eq(H.practice_end_session(sess, now), false,
        "drill: double stop is rejected")
    eq(H.practice_end_session(nil, now), false,
        "drill: stop on nil is rejected")
    eq(H.practice_cast(sess, last.end_time + 10, "steady"), nil,
        "drill: casts after stop never score")

    -- Absent shell degrades to nil/false (never throws, never half-runs).
    sb.st.practice = nil
    eq(H.practice_new_session(now), nil, "drill: absent shell news nil")
    eq(H.practice_begin_session(sess, now), false,
        "drill: absent shell begins nothing")
    eq(H.practice_end_session(sess, now), false,
        "drill: absent shell ends nothing")
    eq(H.practice_cast(sess, now, "steady"), nil,
        "drill: absent shell grades nothing")
    check(type(H.practice_tick(sess, now, 0.05, nil)) == "table",
        "drill: absent shell ticks a table")
    eq(H.practice_status(sess, now), "Drill idle",
        "drill: absent shell reads idle")
end

--=========================================================================================
-- S: post_init wires the practice panel (guarded, idempotent)
--=========================================================================================
do
    -- The spy stand-in proves post_init calls practice_ui.init once per run.
    local calls = 0
    local sb = build({ st_extras = {
        practice_ui = { init = function() calls = calls + 1 end },
    } })
    local ok, err = pcall(sb.ST.HUNTER.post_init, sb.ST)
    check(ok, "drill: post_init holds with the practice module ("
        .. tostring(err) .. ")")
    eq(calls, 1, "drill: post_init builds the practice panel")
    sb.ST.HUNTER.post_init(sb.ST)
    eq(calls, 2, "drill: post_init re-inits cleanly (ui.init guards the rebuild)")

    -- Absent module stays inert: no panel call, no throw, no state.
    local bare = build()
    local ok2, err2 = pcall(bare.ST.HUNTER.post_init, bare.ST)
    check(ok2, "drill: post_init holds without the practice module ("
        .. tostring(err2) .. ")")
end

--=========================================================================================
-- T: three-runtime matrix (Era / TBC Anniversary / Forever)
--=========================================================================================
-- The drill is family-independent (pure shell + compat shims, no combat log, no new
-- event registration), so the same session runs and grades on all three runtimes.
-- Client-unknown spell data hides (nil) on every one; nothing throws on any client.
do
    local want_family = { [2] = "ERA", [5] = "TBC", [18] = "FOREVER" }
    for _, project in ipairs({ 2, 5, 18 }) do
        local sb = build({ project = project })
        eq(sb.st.family, want_family[project],
            "drill: project " .. project .. " maps to " .. want_family[project])
        load_practice(sb.st)
        local H = sb.ST.HUNTER
        local now = 500
        local sess = H.practice_new_session(now)
        check(sess ~= nil, "drill: session news on " .. want_family[project])
        eq(H.practice_begin_session(sess, now), true,
            "drill: run begins on " .. want_family[project])
        local w1 = sess.windows[1]
        eq(H.practice_cast(sess, w1.start_time + 0.1, "steady"), "F",
            "drill: window cast grades F on " .. want_family[project])
        local out = H.practice_tick(sess, w1.start_time, 0.05, {})
        eq(out.move_started, true,
            "drill: window opens on " .. want_family[project])
        eq(H.practice_end_session(sess, now), true,
            "drill: run ends on " .. want_family[project])
        local ok, err = pcall(sb.ST.HUNTER.post_init, sb.ST)
        check(ok, "drill: post_init holds on " .. want_family[project]
            .. " (" .. tostring(err) .. ")")

        -- Cold spell cache on every runtime: unknown hides, never throws.
        local cold = build({ project = project,
            GetSpellInfo = function() return nil end,
        })
        eq(cold.ST.HUNTER.practice_shot_spell_id("steady"), nil,
            "drill: cold steady hides on " .. want_family[project])
        eq(cold.ST.HUNTER.practice_shot_spell_id("multi"), nil,
            "drill: cold multi hides on " .. want_family[project])
        eq(cold.ST.HUNTER.practice_shot_spell_id("aimed"), nil,
            "drill: cold aimed hides on " .. want_family[project])
        local okc, errc = pcall(cold.ST.HUNTER.post_init, cold.ST)
        check(okc, "drill: cold-cache post_init holds on " .. want_family[project]
            .. " (" .. tostring(errc) .. ")")
    end
end

--=========================================================================================
-- U: designer coverage (every hunter element rides a registry descriptor)
--=========================================================================================
-- Diffed against docs/swedge/SwedgeTimer_TBC/editmode.lua ELEMENTS (bar, seal icons,
-- success text, NAG, HUD, rotation text, virtual effects, practice rotation, practice
-- timeline): this build registers bars/HUD/rottext/NAG/practice panel + the two
-- delegated practice displays, and hunter's bar children move with the bar overlay
-- (the registry doctrine, not separate targets). Pins: hunter resolves each of its
-- five elements, and the registry holds their descriptors.
do
    local sb = build({ project = 5 })
    local ST = sb.ST
    local H = ST.HUNTER

    -- Cooldown HUD: slots + provider (the hud descriptor's frame source).
    check(type(H.HUD_SLOTS) == "table" and #H.HUD_SLOTS > 0,
        "designer: hunter HUD slots exist")
    check(type(H.get_hud_state) == "function",
        "designer: hunter HUD provider exists")

    -- Next Action Guide: family slot set + gather + evaluate (the nag descriptor).
    check(type(H.guide) == "table" and type(H.guide.slots) == "table"
        and #H.guide.slots > 0,
        "designer: hunter guide slots exist")
    check(type(H.gather_guide_inputs) == "function"
        and type(H.guide.evaluate) == "function",
        "designer: hunter guide gather/evaluate exist")

    -- Rotation label: the contract resolves (idle reads nil, never a guess).
    check(type(H.get_rotation_key) == "function",
        "designer: hunter rotation-key contract exists")
    eq(H.get_rotation_key(ST), nil,
        "designer: idle hunter reads no rotation key (unknown hides)")

    -- Practice panel: post_init builds it (section S) and the drill key routes it.
    eq(H.get_practice_scenario_key(), "hunter_forced_move",
        "designer: the practice panel runs the hunter drill")

    -- Registry shape: the five hunter-ridden descriptors exist in designmode.lua.
    -- Bars register through the bar_descriptor(hand) constructor (one per hand),
    -- the rest by literal key.
    local f = assert(io.open(ROOT .. "designmode.lua", "r"))
    local dm_src = f:read("*a")
    f:close()
    check(dm_src:find('bar_descriptor("ranged")', 1, true) ~= nil,
        "designer: designmode holds the bar_ranged descriptor")
    for _, key in ipairs({ "hud", "rottext", "nag", "practice_panel" }) do
        check(dm_src:find('"' .. key .. '"', 1, true) ~= nil,
            "designer: designmode holds the " .. key .. " descriptor")
    end

    -- Hunter visual set (cast bar, range helper, Rapid Fire bar, aspect icon,
    -- badges): children of the ranged bar frame, so they move with the bar_ranged
    -- overlay - no separate descriptors (the registry doctrine). The shot report
    -- frame is filed: it needs a registry entry plus the central count update
    -- (bench report), so no descriptor ships from this lane.
    local f2 = assert(io.open(ROOT .. "bench/hunter_practice_designer_2026-10-19.md", "r"))
    local bench_note = f2:read("*a")
    f2:close()
    check(bench_note:find("hunter_report", 1, true) ~= nil,
        "designer: the shot-report follow-up is filed with its descriptor spec")
end

--=========================================================================================
-- 24) Shared class order: the per-frame hook and the post_init init order (F8 + F9)
--=========================================================================================
-- The six class modules are copy-paste siblings and used to diverge on two orders:
-- the hunter ticked the HUD before the guide, and the paladin built the practice
-- surface before the HUD. The shared contract is now pinned here, per class:
--   * the per-frame class hook ticks the guide BEFORE the HUD;
--   * post_init builds the guide, then the HUD, then the practice surface.
-- Both the runtime order (spies record the calls) and the source order (the call
-- sites) are pinned, so a reordering in either place fails this suite.
do
    local fh = assert(io.open(ROOT .. "classes/hunter.lua", "r"))
    local src = fh:read("*a")
    fh:close()
    -- Comment lines are dropped first: a call quoted inside a comment (the paladin
    -- HUD block quotes st.hud.init(self)) must not be read as the call itself.
    local code = {}
    for line in src:gmatch("[^\r\n]+") do
        if line:match("^%s*%-%-") == nil then
            code[#code + 1] = line
        end
    end
    code = table.concat(code, "\n")
    local at_guide_tick = code:find("st.nextaction_ui.on_bar_update(self, hand)", 1, true)
    local at_hud_tick = code:find("st.hud.on_bar_update(self, hand)", 1, true)
    local at_guide_init = code:find("st.nextaction_ui.init(self)", 1, true)
    local at_hud_init = code:find("st.hud.init(self)", 1, true)
    local at_practice_init = code:find("st.practice_ui.init(self)", 1, true)
    check(at_guide_tick ~= nil and at_hud_tick ~= nil,
        "order: the class hook drives both the guide and the HUD")
    check(at_guide_init ~= nil and at_hud_init ~= nil and at_practice_init ~= nil,
        "order: post_init drives the guide, the HUD and the practice surface")
    check(at_guide_tick < at_hud_tick,
        "order: the guide tick comes before the HUD tick")
    check(at_guide_init < at_hud_init and at_hud_init < at_practice_init,
        "order: post_init builds the guide, then the HUD, then the practice surface")

    -- Runtime order: the spies record the calls the class actually makes.
    local sbox = build()
    local T = sbox.ST
    local init_order = {}
    local saved = {
        nextaction_ui = sbox.st.nextaction_ui,
        hud = sbox.st.hud,
        practice_ui = sbox.st.practice_ui,
    }
    sbox.st.nextaction_ui = { init = function() init_order[#init_order + 1] = "guide" end }
    sbox.st.hud = { init = function() init_order[#init_order + 1] = "hud" end }
    sbox.st.practice_ui = {
        init = function() init_order[#init_order + 1] = "practice" end,
        is_active = function() return false end,
    }
    local ok_init, err_init = pcall(T.HUNTER.post_init, T)
    check(ok_init, "order: post_init runs with the order spies (" .. tostring(err_init) .. ")")
    eq(init_order[1], "guide", "order: post_init builds the guide first")
    eq(init_order[2], "hud", "order: post_init builds the HUD second")
    eq(init_order[3], "practice", "order: post_init builds the practice surface third")
    eq(#init_order, 3, "order: post_init builds exactly the three surfaces")

    local tick_order = {}
    sbox.st.nextaction_ui = {
        apply_settings = function() end,
        on_bar_update = function() tick_order[#tick_order + 1] = "guide" end,
    }
    sbox.st.hud = { on_bar_update = function() tick_order[#tick_order + 1] = "hud" end }
    local ok_tick, err_tick = pcall(T.HUNTER.on_bar_update, T, "mainhand")
    check(ok_tick, "order: the class hook runs with the order spies (" .. tostring(err_tick) .. ")")
    eq(tick_order[1], "guide", "order: the guide ticks before the HUD")
    eq(tick_order[2], "hud", "order: the HUD ticks after the guide")
    eq(#tick_order, 2, "order: the class hook ticks the guide and the HUD once each")

    sbox.st.nextaction_ui = saved.nextaction_ui
    sbox.st.hud = saved.hud
    sbox.st.practice_ui = saved.practice_ui

end

--=========================================================================================
-- 25) Audit F4 (plain-resolver callers): the guide's rank resolution tells "absent"
--     from "unresolved"
--     The resolver's verdict is three-valued (bench/f4_family_spell_id_2026-10-19.md):
--     a client that refutes every candidate is FINAL (the negative latches), a client
--     that cannot answer is RETRYABLE (nothing latches, the next attempt asks again).
--     Both resolution directions are pinned too: the TBC client resolves by NAME, the
--     Era client by ID.
--=========================================================================================
do
    -- The guide slot a key names (the slot set is family-dependent, so the pins read
    -- the slot by its key instead of by its index).
    local function slot_by_key(slots, key)
        for i = 1, #slots do
            if slots[i].key == key then
                return slots[i]
            end
        end
        return nil
    end

    -- (a) The class resolves through the state API, never through the plain resolver.
    local sb = build({ known = { [34120] = true } })
    local ST = sb.ST
    ST.HUNTER.resolve_guide_icons()
    eq(sb.get_family_spell_id_calls, 0,
        "F4 guide: the class never uses the plain resolver")
    check(sb.get_family_spell_id_state_calls > 0,
        "F4 guide: the class resolves through the state API")
    eq(slot_by_key(ST.HUNTER.guide.slots, "steady").spell_id, 34120,
        "F4 guide: the Steady slot carries the client's rank")
    -- The drill's shot icon shares the guide's verdict: no second walk.
    local after_guide = sb.get_family_spell_id_state_calls
    eq(ST.HUNTER.practice_shot_spell_id("steady"), 34120,
        "F4 drill: the drill icon reads the resolved rank")
    eq(sb.get_family_spell_id_state_calls, after_guide,
        "F4 drill: the drill shares the guide's verdict (no second walk)")

    -- (b) ABSENT: the client refutes every Steady rank. The negative is FINAL - the
    --     table is never walked again, not even after the retry window.
    --     Pinned on Era, where the id form is the query and a refutation is final
    --     (name families resolve by name first, then fall back to the id).
    local ab = build({ project = 2 })
    local ABT = ab.ST
    ABT.HUNTER.resolve_guide_icons()
    local after_absent = ab.get_family_spell_id_state_calls
    check(after_absent > 0, "F4 absent: the client is asked")
    ab.clock = 6
    ABT.HUNTER.gather_guide_inputs(ABT, {})
    eq(ab.get_family_spell_id_state_calls, after_absent,
        "F4 absent: the negative is final (never re-walked)")

    -- (c) UNRESOLVED: the client cannot answer (its spell reads come back restricted).
    --     Nothing is latched, so the per-frame path asks again once the retry backoff
    --     has passed - a cold spell book can no longer poison the rank for the session.
    local us = build()
    us.secret_spell_info = true
    local UST = us.ST
    UST.HUNTER.resolve_guide_icons()
    local after_unresolved = us.get_family_spell_id_state_calls
    check(after_unresolved > 0, "F4 unresolved: the client is asked")
    -- Still silent: the retry backoff holds the walk (no hot loop per frame).
    UST.HUNTER.gather_guide_inputs(UST, {})
    eq(us.get_family_spell_id_state_calls, after_unresolved,
        "F4 unresolved: the retry backoff holds the walk")
    -- The drill's own read is bounded by the same backoff (it is not the per-frame path,
    -- but it must not walk the table either while the client cannot answer).
    UST.HUNTER.practice_shot_spell_id("steady")
    eq(us.get_family_spell_id_state_calls, after_unresolved,
        "F4 unresolved: the drill's read inside the backoff window does not walk")
    -- The client answers again after the backoff: the rank resolves and the guide's
    -- known-flag flips (the prompt that was hidden while the client could not answer).
    us.secret_spell_info = false
    us.known[34120] = true
    us.clock = 6
    local us_inputs = UST.HUNTER.gather_guide_inputs(UST, {})
    check(us.get_family_spell_id_state_calls > after_unresolved,
        "F4 unresolved: the attempt after the backoff asks again")
    eq(us_inputs.steady_known, true,
        "F4 unresolved: the late answer reaches the guide (the rank is known)")
    eq(slot_by_key(UST.HUNTER.guide.slots, "steady").spell_id, 34120,
        "F4 unresolved: the late answer re-points the guide slot")

    -- (d) ERA: the rank resolves by ID - the client is never asked by name.
    local era = build({ project = 2, known = { [19434] = true } })
    local ERT = era.ST
    era.spell_queries = {}
    ERT.HUNTER.resolve_guide_icons()
    eq(slot_by_key(ERT.HUNTER.guide.slots, "aimed").spell_id, 19434,
        "F4 Era: the rank resolves by ID and latches")
    local era_asked_by_name = false
    for i = 1, #era.spell_queries do
        if type(era.spell_queries[i]) == "string" then
            era_asked_by_name = true
        end
    end
    check(not era_asked_by_name, "F4 Era: the client is never asked by name")

    -- (e) TBC: a client that answers NO id resolves the rank through the NAME path
    --     (the operator rule: the TBC client indexes names, never bare ids).
    local tbc = build({ project = 5, name_only_client = true, known = { [34120] = true } })
    local TBT = tbc.ST
    tbc.spell_queries = {}
    TBT.HUNTER.resolve_guide_icons()
    eq(slot_by_key(TBT.HUNTER.guide.slots, "steady").spell_id, 34120,
        "F4 TBC: the rank resolves through the NAME path (the client answers no id)")
    local tbc_asked_by_name = false
    for i = 1, #tbc.spell_queries do
        if type(tbc.spell_queries[i]) == "string" then
            tbc_asked_by_name = true
        end
    end
    check(tbc_asked_by_name, "F4 TBC: the client is asked by NAME")
end

--=========================================================================================
-- 26) The APL rotation layer's READ contract (the APL utility rows, 2026-10-20)
--=========================================================================================
-- The rotation table carries the APL's utility/spine rows (the Serpent Sting
-- upkeep, the aspect swaps, the Kill Shot execute - the APL gap analysis,
-- bench/rotation_gap_vs_apl_2026-10-20.md §2). Two flags, cross-class (HU-13,
-- the orchestrator ruling of 2026-10-20):
--   live   the line's READ exists in the shipped tree today AND the line can be
--          evaluated from it
--   engine the frozen guide engine has an arm that can ask for it
-- After the APL UTILITY lane every row of every family but one carries both:
--   live = true, engine ~= false   the read landed and the arm landed
--   live = false, engine = false    the row still waits for a read, and it
--                                    names that exact read in `needs`
-- The ONE row still filed is the Forever Aimed Shot: its read needs the
-- gather's aimed block ungated for the Forever family, which the lane did not
-- touch (the guide's own Forever set declares no Aimed slot either).
do
    local sb = build({ project = 11 })
    local rotations = sb.ST.HUNTER.PRACTICE_ROTATIONS
    local compat_f = assert(io.open(ROOT .. "compat.lua", "r"))
    local compat_source = compat_f:read("*a")
    compat_f:close()

    -- The rows still waiting for a read (the family and the action key).
    local FILED_ROWS = {
        FOREVER = { aimed = true },
    }
    local filed_seen = {}
    for family in pairs(rotations) do
        for i = 1, #rotations[family] do
            local entry = rotations[family][i]
            local filed = FILED_ROWS[family] ~= nil and FILED_ROWS[family][entry.action] == true
            -- HU-13's two flags are STRICT BOOLEANS on every row: a truthiness
            -- test (entry.engine ~= false) would pass for nil, 0 and any truthy
            -- string, and a row with no arm must never look engine-facing.
            check(type(entry.live) == "boolean",
                family .. ": the row " .. tostring(entry.action) .. " declares the live flag")
            check(type(entry.engine) == "boolean",
                family .. ": the row " .. tostring(entry.action) .. " declares the engine flag")
            -- The cross-row rule (the other five classes enforce it): a row that
            -- waits for a read names that read - never an empty `needs`.
            if entry.live == false then
                check(type(entry.needs) == "string" and entry.needs ~= "",
                    family .. ": the row " .. tostring(entry.action)
                        .. " names the read it waits for")
            end
            if filed then
                filed_seen[family .. ":" .. entry.action] = true
                eq(entry.live, false,
                    family .. ": the row " .. tostring(entry.action) .. " still waits for its read")
                eq(entry.engine, false,
                    family .. ": the row " .. tostring(entry.action) .. " has no engine arm yet")
            else
                eq(entry.live, true,
                    family .. ": the row " .. tostring(entry.action) .. " has its read")
                check(entry.engine == true,
                    family .. ": the row " .. tostring(entry.action) .. " is engine-facing")
            end
        end
    end
    for family in pairs(FILED_ROWS) do
        for action in pairs(FILED_ROWS[family]) do
            eq(filed_seen[family .. ":" .. action], true,
                family .. ": the filed row " .. tostring(action) .. " is in the table")
        end
    end

    -- Every filed read uses a compat wrapper that exists today (no new client API).
    for family in pairs(rotations) do
        for i = 1, #rotations[family] do
            local entry = rotations[family][i]
            if entry.live == false then
                check(type(entry.needs) == "string" and entry.needs ~= "",
                    family .. ": the row " .. tostring(entry.action)
                        .. " files the read it needs")
                local wrappers = {}
                for name in tostring(entry.needs):gmatch("api%.([A-Za-z_]+)") do
                    wrappers[name] = true
                end
                check(next(wrappers) ~= nil,
                    family .. ": the filed read of " .. tostring(entry.action)
                        .. " names a compat wrapper")
                for name in pairs(wrappers) do
                    local defined = compat_source:find("function api." .. name .. "(", 1, true) ~= nil
                        or compat_source:find("api." .. name .. " =", 1, true) ~= nil
                    check(defined,
                        family .. ": the filed read of " .. tostring(entry.action)
                            .. " uses the existing compat wrapper api." .. name)
                end
            end
        end
    end
end

--=========================================================================================
-- 27) The APL UTILITY layer's live reads (the utility lane, 2026-10-20)
--=========================================================================================
-- Every line the engine can now ask for is read from the live client through
-- the EXISTING compat wrappers (no new client API):
--   api.GetSpellCooldown   the cooldown lines (the ability off cooldown)
--   api.scan_player_aura    the aspect swaps (a player BUFF, three-state)
--   api.scan_unit_aura      the Hunter's Mark (a target DEBUFF, three-state)
-- The gather writes one known flag, one cooldown and one aura state per line,
-- and every field is written on EVERY call (the frozen input discipline): a
-- line that does not apply to this family reads false/nil, never a stale value.
do
    -- A client whose spell data and spellbook carry the utility lines (the
    -- ranks the APLs cite), so the resolver and the knowledge gate both answer.
    local UTILITY_WRATH_SPELLS = {
        [34074] = "Aspect of the Viper", [61847] = "Aspect of the Dragonhawk",
        [34490] = "Silencing Shot", [49001] = "Serpent Sting",
        [49067] = "Explosive Trap", [63672] = "Black Arrow",
        [49048] = "Multi-Shot", [49052] = "Steady Shot",
    }
    local function utility_spell_info(map)
        return function(id)
            if map[id] then
                return map[id], nil, "icon_" .. id, 0, 0, 0, id
            end
            return nil
        end
    end
    local UTILITY_WRATH_KNOWN = {
        [34074] = true, [61847] = true, [34490] = true, [49001] = true,
        [49067] = true, [63672] = true, [49048] = true, [49052] = true,
    }
    local sb = build({ project = 11, GetSpellInfo = utility_spell_info(UTILITY_WRATH_SPELLS),
        known_spells = UTILITY_WRATH_KNOWN })
    local ST = sb.ST
    ST.HUNTER.post_init(ST)
    local gathered = ST.HUNTER.gather_guide_inputs(ST, {})

    -- The cooldown lines: known and off cooldown (the client answers no
    -- cooldown, so the read is 0 = ready).
    eq(gathered.silencing_shot_known, true, "the WotLK Silencing Shot resolves on a client that knows it")
    eq(gathered.silencing_shot_remaining_cd, 0, "the Silencing Shot reads its cooldown")
    eq(gathered.explosive_trap_known, true, "the WotLK Explosive Trap resolves on a client that knows it")
    eq(gathered.explosive_trap_remaining_cd, 0, "the Explosive Trap reads its cooldown")
    eq(gathered.black_arrow_known, true, "the WotLK Black Arrow resolves on a client that knows it")
    eq(gathered.black_arrow_remaining_cd, 0, "the Black Arrow reads its cooldown")
    -- The utility Multi-Shot (the WotLK rank): known and off cooldown.
    eq(gathered.utility_multi_known, true, "the WotLK Multi-Shot resolves for the utility layer")
    eq(gathered.utility_multi_remaining_cd, 0, "the utility Multi-Shot reads its cooldown")
    -- The aura lines: the buff is KNOWN DOWN (the scan ran and the buff is not
    -- up), so the engine may ask for the line.
    eq(gathered.aspect_viper_known, true, "the Aspect of the Viper resolves on a client that knows it")
    eq(gathered.aspect_viper_active, false, "the Aspect of the Viper reads down (the buff is not up)")
    eq(gathered.aspect_dragonhawk_known, true, "the Aspect of the Dragonhawk resolves")
    eq(gathered.aspect_dragonhawk_active, false, "the Aspect of the Dragonhawk reads down")
    -- The SAME read with the buff UP: the scan finds it, so the line is never
    -- asked for (the buff-up rule). A read that always answered "down" would
    -- break this pin.
    do
        local up = build({ project = 11, GetSpellInfo = utility_spell_info(UTILITY_WRATH_SPELLS),
            known_spells = UTILITY_WRATH_KNOWN })
        up.player_auras = {
            { name = "Aspect of the Viper", id = 34074, count = 1, duration = 20, expiration = 120 },
        }
        up.ST.HUNTER.post_init(up.ST)
        local up_gathered = up.ST.HUNTER.gather_guide_inputs(up.ST, {})
        eq(up_gathered.aspect_viper_active, true,
            "the Aspect of the Viper reads UP when the buff is on the player")
    end
    -- The Serpent Sting: the knowledge flag and the three-state target read.
    eq(gathered.serpent_known, true, "the Serpent Sting knowledge flag resolves")
    check(gathered.serpent_active == nil or gathered.serpent_active == false,
        "the Serpent Sting target read is three-state")
    -- A line that does not apply to this family reads false, never a stale value.
    eq(gathered.aspect_hawk_known, false,
        "the TBC Aspect of the Hawk never reads on a Wrath client")
    eq(gathered.hunters_mark_known, false,
        "the Forever Hunter's Mark never reads on a Wrath client")
    eq(gathered.wing_clip_known, false,
        "the SoD/Forever Wing Clip never reads on a Wrath client")

    -- The SoD client: the ERA token with the Chimera rune known. The SoD's own
    -- utility lines (the Raptor Strike, the Wyvern Strike, the Aspect of the
    -- Falcon) read on that family and only there.
    local sod_sb = build({ project = 2 })
    sod_sb.ST.HUNTER.post_init(sod_sb.ST)
    local sod_gathered = sod_sb.ST.HUNTER.gather_guide_inputs(sod_sb.ST, {})
    eq(sod_gathered.aspect_hawk_known, false,
        "the TBC Aspect of the Hawk never reads on an Era client")
    eq(sod_gathered.hunters_mark_known, false,
        "the Forever Hunter's Mark never reads on an Era client")

    -- The TBC client: the mana-swap rows.
    local tbc = build({ project = 5 })
    tbc.ST.HUNTER.post_init(tbc.ST)
    local tbc_gathered = tbc.ST.HUNTER.gather_guide_inputs(tbc.ST, {})
    check(tbc_gathered.aspect_hawk_known ~= nil,
        "the gather writes the known flag for the Aspect of the Hawk")
    eq(tbc_gathered.aspect_dragonhawk_known, false,
        "the WotLK Aspect of the Dragonhawk never reads on a TBC client")
    -- The Rapid Fire read now covers the Era family too (the ERA APL's i=1).
    local era = build({ project = 2 })
    era.ST.HUNTER.post_init(era.ST)
    local era_gathered = era.ST.HUNTER.gather_guide_inputs(era.ST, {})
    check(era_gathered.rf_known ~= nil,
        "the gather writes the Rapid Fire known flag on the Era family")

    -- The Hunter's Mark (the Forever APL's i=2): the mark on the TARGET, read
    -- through the target scan. The same read with the mark UP proves the scan
    -- really looks (a read that always answered "down" would break it).
    local FOREVER_SPELLS = {
        [14325] = "Hunter's Mark", [14305] = "Immolation Trap",
        [14271] = "Mongoose Bite", [14268] = "Wing Clip",
        [14266] = "Raptor Strike", [2643] = "Multi-Shot",
    }
    local forever = build({ project = 18,
        GetSpellInfo = utility_spell_info(FOREVER_SPELLS),
        known_spells = { [14325] = true, [14305] = true, [14271] = true,
            [14268] = true, [14266] = true, [2643] = true },
        unit_exists = function() return true end })
    forever.ST.HUNTER.post_init(forever.ST)
    local forever_gathered = forever.ST.HUNTER.gather_guide_inputs(forever.ST, {})
    eq(forever_gathered.hunters_mark_known, true,
        "the Forever Hunter's Mark resolves on a client that knows it")
    forever.target_auras = {
        { name = "Hunter's Mark", id = 14325, count = 1, duration = 20, expiration = 120 },
    }
    local up_gathered = forever.ST.HUNTER.gather_guide_inputs(forever.ST, {})
    eq(up_gathered.hunters_mark_active, true,
        "the Hunter's Mark reads UP when the mark is on the target")
end

--=========================================================================================
-- U: the NEUTRAL action set and the practice-panel ability list
--
-- The class publishes ST.HUNTER.practice_neutral_actions (the contract fixed by the
-- orchestrator, practice.lua's class contract block): the keys the practice panel
-- offers but the rotation never grades. A key that is neither a rotation action nor
-- neutral stays a mis-pick, so the set is a deliberate, CLOSED list.
--
-- The publish is FAMILY-SCOPED (a family key -> a set of action keys, resolved for the
-- running client family - st.family). The Raptor Strike is the one key a BUILD can
-- change: the SoD build runs on the Era client (the engine's publish reads st.family
-- only) and the SoD rotation DOES ask for the Raptor Strike - so the class's own
-- build decision drops the key there. A rotation action can never be neutral.
--=========================================================================================
do
    local published = base.ST.HUNTER.practice_neutral_actions
    eq(type(published), "table", "neutral: the hunter publishes a neutral action set")

    local COMMON = { "concussive_shot", "food", "healthstone", "healing_potion", "sprint" }
    local BUCKETS = {
        ERA = { "concussive_shot", "food", "healthstone", "healing_potion", "raptor_strike", "sprint" },
        TBC = { "concussive_shot", "food", "healthstone", "healing_potion", "raptor_strike", "sprint" },
        WRATH = { "concussive_shot", "food", "healthstone", "healing_potion", "sprint" },
        FOREVER = { "concussive_shot", "food", "healthstone", "healing_potion", "sprint" },
    }
    local function sorted(list)
        local out = {}
        for i = 1, #list do out[i] = list[i] end
        table.sort(out)
        return out
    end
    local function same_set(a, b)
        if #a ~= #b then return false end
        for i = 1, #a do
            if a[i] ~= b[i] then return false end
        end
        return true
    end
    local function bucket_keys(bucket)
        local out = {}
        for k, v in pairs(bucket) do
            if v == true then out[#out + 1] = k end
        end
        return sorted(out)
    end

    for family, want in pairs(BUCKETS) do
        local bucket = published[family]
        eq(type(bucket), "table", "neutral: the " .. family .. " bucket is a set")
        if type(bucket) == "table" then
            local want_sorted = sorted(want)
            check(same_set(bucket_keys(bucket), want_sorted),
                "neutral: the " .. family .. " bucket is exactly {"
                .. table.concat(want_sorted, ", ") .. "}")
            for k, v in pairs(bucket) do
                check(type(k) == "string" and k ~= "" and v == true,
                    "neutral: the " .. family .. " bucket holds key = true entries")
            end
        end
    end

    -- NO ROTATION ACTION IS EVER PUBLISHED AS NEUTRAL: the engine grades the
    -- EXPECTED action first, so a rotation press still hits - but a rotation
    -- action published as neutral would make a WRONG rotation press free.
    -- The SoD slice runs on the Era client, so its bucket is the ERA one - and it
    -- is the PICKED one (the SoD build's rotation asks for the Raptor Strike), so
    -- the SoD slice is checked on a SoD sandbox.
    local era = build({ project = 2 })
    era.ST.HUNTER.post_init(era.ST)
    local sod = build({ project = 2,
        known_spells = { [409433] = true },
        known = { [409433] = true, [19574] = true } })
    sod.ST.HUNTER.post_init(sod.ST)
    for _, family in ipairs({ "ERA", "SOD", "TBC", "WRATH", "FOREVER" }) do
        local is_sod = (family == "SOD")
        local module = is_sod and sod.ST.HUNTER or base.ST.HUNTER
        local bucket = is_sod and sod.ST.HUNTER.practice_neutral_actions.ERA
            or published[family]
        local entries = module.practice_rotation_for(family)
        check(type(entries) == "table" and #entries > 0,
            "neutral: the " .. family .. " rotation slice resolves")
        if type(entries) == "table" and type(bucket) == "table" then
            for i = 1, #entries do
                local entry = entries[i]
                if type(entry) == "table" and type(entry.action) == "string" then
                    check(bucket[entry.action] ~= true,
                        "neutral: the rotation action " .. entry.action
                        .. " is not published as neutral on " .. family)
                end
            end
        end
    end

    -- THE BUILD PICK: the Era-base build keeps the Raptor Strike (its rotation
    -- never asks for that spell), the SoD build drops it (the SoD rotation asks
    -- for it, under the key `raptor_strike`).
    eq(era.ST.HUNTER.practice_neutral_actions.ERA.raptor_strike, true,
        "neutral: the Era-base build publishes the Raptor Strike")
    eq(sod.ST.HUNTER.practice_rotation_family(), "SOD",
        "neutral: the SoD build is the SoD rotation family")
    eq(sod.ST.HUNTER.practice_neutral_actions.ERA.raptor_strike, nil,
        "neutral: the SoD build drops the Raptor Strike (a rotation action there)")

    -- THE PRACTICE-PANEL ABILITY LIST: the common abilities the panel offers but
    -- the rotation never grades. Every entry names the client's spell, carries a
    -- label and cites at least one spell id - an ability whose id nobody can
    -- source is not published at all.
    local common = base.ST.HUNTER.practice_common_actions
    eq(type(common), "table", "panel: the hunter publishes a practice-panel ability list")
    check(#common > 0, "panel: the practice-panel ability list is not empty")
    for i = 1, #common do
        local action = common[i]
        eq(type(action), "table", "panel: common action " .. tostring(i) .. " is a table")
        eq(type(action.key), "string", "panel: common action " .. tostring(i) .. " carries a key")
        eq(type(action.label), "string", "panel: common action " .. tostring(action.key)
            .. " carries a label")
        eq(type(action.names), "table", "panel: common action " .. tostring(action.key)
            .. " carries the client's spell name")
        check(#action.names > 0, "panel: common action " .. tostring(action.key)
            .. " names the client's spell")
        eq(type(action.ids), "table", "panel: common action " .. tostring(action.key)
            .. " cites a spell id")
        check(#action.ids > 0, "panel: common action " .. tostring(action.key)
            .. " cites at least one spell id")
        for j = 1, #action.ids do
            eq(type(action.ids[j]), "number", "panel: common action " .. tostring(action.key)
                .. " cites a numeric spell id")
        end
        -- Published as neutral on every family the class publishes a bucket for.
        for _, family in ipairs({ "ERA", "TBC", "WRATH", "FOREVER" }) do
            eq(published[family][action.key], true, "panel: " .. tostring(action.key)
                .. " is published as neutral on " .. family)
        end
        -- Never a rotation action on any family the hunter plays.
        for _, family in ipairs({ "ERA", "SOD", "TBC", "WRATH", "FOREVER" }) do
            local entries = base.ST.HUNTER.practice_rotation_for(family)
            local rotation = false
            for k = 1, #entries do
                if entries[k].action == action.key then rotation = true end
            end
            check(not rotation, "panel: the common ability " .. tostring(action.key)
                .. " is not a rotation action on " .. family)
        end
    end
    -- The five common abilities are exactly the ones the publish names.
    eq(#common, 5, "panel: the hunter publishes five common abilities")
    local common_keys = {}
    for i = 1, #common do common_keys[common[i].key] = true end
    for _, key in ipairs(COMMON) do
        eq(common_keys[key], true, "panel: the common ability " .. key .. " is published")
    end

    -- THE WIDENING SEAM: the class publishes the widened slot list and applies it
    -- to the guide slot list (the shaman's apply_family_slots precedent), so the
    -- practice panel offers the common abilities.
    eq(type(base.ST.HUNTER.practice_panel_slots), "function",
        "panel: the class publishes the panel slot list")
    eq(type(base.ST.HUNTER.apply_practice_panel_actions), "function",
        "panel: the class publishes the widening seam")
    local seam = build({ project = 11,
        known = { [5116] = true, [2983] = true, [5720] = true, [439] = true, [433] = true } })
    local seamST = seam.ST
    local before = #seamST.HUNTER.guide.slots
    local widened = seamST.HUNTER.practice_panel_slots()
    eq(type(widened), "table", "panel: the panel slot list is a table")
    eq(#widened, before + 5, "panel: the panel slot list carries the common abilities")
    seamST.HUNTER.apply_practice_panel_actions()
    eq(#seamST.HUNTER.guide.slots, before + 5,
        "panel: the widening seam appends the common abilities to the slot list")
    seamST.HUNTER.apply_practice_panel_actions()
    eq(#seamST.HUNTER.guide.slots, before + 5,
        "panel: the widening seam is idempotent")
    -- The widened slots carry their own icons (the client's own rank) and the
    -- common marker the seam looks for.
    local common_slot = nil
    for i = 1, #seamST.HUNTER.guide.slots do
        local slot = seamST.HUNTER.guide.slots[i]
        if type(slot) == "table" and slot.key == "concussive_shot" then common_slot = slot end
    end
    check(common_slot ~= nil, "panel: the Concussive Shot joins the slot list")
    eq(common_slot and common_slot.spell_id, 5116,
        "panel: the Concussive Shot carries the client's own spell id")
    eq(common_slot and common_slot.practice_common, true,
        "panel: the common slot carries the common marker")
    -- UNKNOWN-HIDES: a client that does not have the spell never gets the button.
    local blind = build({ project = 11 })
    eq(#blind.ST.HUNTER.practice_panel_slots(), #blind.ST.HUNTER.guide.slots,
        "panel: a client without the spells is offered no common ability")
    -- The WIRING: post_init widens the panel's slot list (the seam runs inside the
    -- practice block, after the guide frame has built its icons).
    local wired = build({ project = 11,
        known = { [5116] = true, [2983] = true, [5720] = true, [439] = true, [433] = true },
        st_extras = { practice_ui = { init = function() end } } })
    local before_wired = #wired.ST.HUNTER.guide.slots
    wired.ST.HUNTER.post_init(wired.ST)
    eq(#wired.ST.HUNTER.guide.slots, before_wired + 5,
        "panel: post_init widens the panel's slot list with the common abilities")
end

-- ---- the shipped comment matches the code (the final-gate claim) -------------
-- The FOR THE RECORD note claimed "the NAME-first resolution finds the client's
-- own rank": the classic-line name leg is UNCONFIRMED in-client (the audit's
-- §6 C1) and the id table is the citation and the fallback - the client's own
-- rank only where that id still exists on it. The pins keep the stale claim OUT
-- and the corrected statement IN (source-shape pins, so a correct rewording
-- still passes).
--
-- THE MATCH IS ON PROSE, NOT ON SOURCE LINES: the claim is wrapped across
-- three source lines here, so the file is flattened (the line-leading comment
-- marker dropped, the lines joined with one space) and the sentence is matched
-- whole.
do
    local function prose(path)
        local fh = io.open(path, "r")
        local src = fh and fh:read("*a") or ""
        if fh then fh:close() end
        local parts = {}
        for line in (src:gsub("\r\n", "\n")):gmatch("[^\n]*") do
            parts[#parts + 1] = (line:gsub("^%s*%-%-%s*", ""))
        end
        return (table.concat(parts, " "):gsub("%s+", " "))
    end
    local p = prose(ROOT .. "classes/hunter.lua")
    check(p:find("every client family answers its own rank art", 1, true) == nil,
        "comment: the stale 'every client family answers its own rank art' claim is gone")
    check(p:find("the NAME-first resolution finds the client's own rank", 1, true) == nil,
        "comment: the stale 'the NAME-first resolution finds the client's own rank' claim is gone")
    check(p:find("answers its own rank id", 1, true) ~= nil,
        "comment: the resolver note says what the code does")
    check(p:find("the NAME-first leg finds the client's own rank only where the client ANSWERS the name", 1, true) ~= nil,
        "comment: the FOR THE RECORD note states the name leg as conditional and UNCONFIRMED")
end

--=========================================================================================
-- 28) The font chain: no FontString is ever given text without a font
--
-- The operator's TBC client reported `FontString:SetText(): Font not set` at
-- hunter_ui.lua:309 - the H1 target-warning label was given its text before any
-- SetFont, so the client rejected the text. The sandbox above is SoD-faithful
-- (SetText with no font throws, SetFont(nil) latches nothing), so a font-stripped
-- build dies in this section.
--
-- The chain is shared (utils.lua): the LSM path, then STANDARD_TEXT_FONT, then
-- the classic client font - every step pcall-guarded, never throwing.
--=========================================================================================
do
    -- The target warning is written once, at creation: a build without a font
    -- throws "Font not set" right here.
    local sb = build_ui({ target_warning_enabled = true })
    local ok_build, err_build = pcall(sb.ST.HUNTER.post_init, sb.ST)
    check(ok_build, "font: the hunter UI builds with no font error (" .. tostring(err_build) .. ")")

    local ui = sb.st.hunter_ui
    check(ui.target_warning ~= nil, "font: the target-warning label exists")
    eq(ui.target_warning:GetFont(), "Fonts\\FIXEDFONT.TTF",
        "font: the target-warning label carries the LSM font path")
    eq(ui.target_warning.text, ">> TARGETING YOU <<",
        "font: the target-warning label still carries its text")
    eq(ui.cast_frame.text:GetFont(), "Fonts\\FIXEDFONT.TTF",
        "font: the cast-bar text carries the LSM font path")
    eq(ui.rapid_fire_bar.label:GetFont(), "Fonts\\FIXEDFONT.TTF",
        "font: the Rapid Fire label carries a font (it is written per frame)")
    eq(ui.bw_badge.text:GetFont(), "Fonts\\FIXEDFONT.TTF",
        "font: the Blood Frenzy badge text carries a font")
    eq(ui.frenzy_badge.text:GetFont(), "Fonts\\FIXEDFONT.TTF",
        "font: the Frenzy badge text carries a font")

    -- A key that no longer resolves (the operator's font lives in another addon's
    -- LSM registration): the chain falls back and the build still works.
    local n = build_ui({ lsm_font_nil = true })
    local ok_n, err_n = pcall(n.ST.HUNTER.post_init, n.ST)
    check(ok_n, "font: an unresolvable LSM font never throws (" .. tostring(err_n) .. ")")
    eq(n.st.hunter_ui.target_warning:GetFont(), "Fonts\\STANDARD.TTF",
        "font: an unresolvable LSM font falls back to STANDARD_TEXT_FONT")

    -- STANDARD missing too: the classic client font carries the label.
    local m = build_ui({ lsm_font_nil = true, no_std_font = true })
    local ok_m, err_m = pcall(m.ST.HUNTER.post_init, m.ST)
    check(ok_m, "font: no LSM font and no STANDARD never throws (" .. tostring(err_m) .. ")")
    eq(m.st.hunter_ui.target_warning:GetFont(), "Fonts\\FRIZQT__.TTF",
        "font: the classic client font is the last resort")

    -- A throwing Fetch: pcall-guarded, falls back, never throws.
    local t = build_ui({ lsm_throw = true })
    local ok_t, err_t = pcall(t.ST.HUNTER.post_init, t.ST)
    check(ok_t, "font: a throwing LSM Fetch never throws (" .. tostring(err_t) .. ")")
    check(t.st.hunter_ui.target_warning:GetFont() ~= nil,
        "font: a throwing Fetch still leaves a font latched")

    -- The shared chain (utils.lua) on its own: it never throws, and it always
    -- leaves a font that exists.
    local u = build_ui({})
    local ok_fetch, path = pcall(u.st.utils.fetch_font_path, "Expressway")
    check(ok_fetch, "font: the LSM key resolution never throws")
    eq(path, "Fonts\\FIXEDFONT.TTF", "font: the LSM key resolves to the registered path")
    local ok_none, none = pcall(u.st.utils.fetch_font_path, nil)
    check(ok_none and none == nil, "font: a nil key resolves to nil and never throws")
    local ok_empty, empty = pcall(u.st.utils.fetch_font_path, "")
    check(ok_empty and empty == nil, "font: an empty key resolves to nil and never throws")

    -- A missing LSM library: type-guarded, never throws.
    local saved_libstub = u.env.LibStub
    u.env.LibStub = function() return nil end
    local ok_nolsm, nolsm = pcall(u.st.utils.fetch_font_path, "Expressway")
    u.env.LibStub = saved_libstub
    check(ok_nolsm and nolsm == nil,
        "font: a missing LSM library resolves to nil and never throws")

    -- A FontString that cannot take a font: the chain reports it and never throws.
    local hostile = {}
    local ok_hostile, applied = pcall(u.st.utils.apply_font, hostile, "Fonts\\X.TTF", 12, "")
    check(ok_hostile and applied == false,
        "font: a FontString without SetFont is refused and never thrown")

    -- A FontString whose SetFont throws: the chain degrades and never throws.
    local throwing = {
        SetFont = function() error("no font", 2) end,
        GetFont = function() return nil end,
    }
    local ok_throw, applied_throw = pcall(u.st.utils.apply_font, throwing, "Fonts\\X.TTF", 12, "")
    check(ok_throw, "font: a throwing SetFont never escapes the chain")
    check(applied_throw == false, "font: a throwing SetFont is reported as not applied")

    -- A FontString that refuses the first path (SetFont returns false) still gets
    -- the next candidate.
    local refusing = { font = nil }
    function refusing:SetFont(font_path)
        if font_path == "Fonts\\X.TTF" then
            return false
        end
        self.font = font_path
        return true
    end
    function refusing:GetFont() return self.font end
    local ok_ref, applied_ref = pcall(u.st.utils.apply_font, refusing, "Fonts\\X.TTF", 12, "")
    check(ok_ref and applied_ref == true, "font: a refused path degrades to the next candidate")
    eq(refusing.font, "Fonts\\STANDARD.TTF",
        "font: the refused path falls back to STANDARD_TEXT_FONT")

    -- The last resort: with STANDARD missing, the classic client font carries it.
    local saved_std = u.env.STANDARD_TEXT_FONT
    u.env.STANDARD_TEXT_FONT = nil
    local last = { font = nil }
    function last:SetFont(font_path) self.font = font_path return true end
    function last:GetFont() return self.font end
    local ok_last, applied_last = pcall(u.st.utils.apply_font, last, nil, 12, "")
    u.env.STANDARD_TEXT_FONT = saved_std
    check(ok_last and applied_last == true, "font: a nil path still leaves a font")
    eq(last.font, "Fonts\\FRIZQT__.TTF", "font: the classic client font is the last resort")

    -- Source order: the font goes on before the first SetText, in the source too.
    local fh = assert(io.open(ROOT .. "hunter_ui.lua", "r"))
    local src = fh:read("*a")
    fh:close()
    local apos = src:find("st.utils.apply_font(label, font_path, TARGET_WARNING_TEXT_SIZE", 1, true)
    local tpos = src:find("label:SetText(TARGET_WARNING_TEXT)", 1, true)
    check(apos ~= nil and tpos ~= nil and apos < tpos,
        "font: the target-warning label is fonted before its first SetText (source order)")
    check(src:find(":SetFont(", 1, true) == nil,
        "font: hunter_ui.lua has no direct SetFont call (the shared chain owns every font)")
end

--=========================================================================================
-- NILSWEEP (2026-10-22): nil class-table / slot guards on the per-frame and
-- per-event entries. A nil get_class_table return means the profile has no table
-- for the class; a nil slot means a caller that does not pass one. Neither may
-- throw.
--=========================================================================================
do
    -- H1: on_current_spell_cast_changed with no class table.
    local sb = build()
    local ST = sb.ST
    ST.get_class_table = function() return nil end
    local ok, err = pcall(ST.HUNTER.on_current_spell_cast_changed, ST)
    check(ok, "NILSWEEP H1 on_current_spell_cast_changed tolerates a nil class table (error: " .. tostring(err) .. ")")
end

do
    -- H2: on_bar_update with no class table skips the settings block, never throws.
    local sb = build()
    local ST = sb.ST
    ST.get_class_table = function() return nil end
    local ok, err = pcall(ST.HUNTER.on_bar_update, ST, "ranged")
    check(ok, "NILSWEEP H2 on_bar_update tolerates a nil class table (error: " .. tostring(err) .. ")")
end

do
    -- H3a: set_bar_color with no class table declines (false) and throws nothing.
    local sb = build()
    local ST = sb.ST
    ST.get_class_table = function() return nil end
    local ok, res = pcall(ST.HUNTER.set_bar_color, ST, "mainhand")
    check(ok, "NILSWEEP H3a set_bar_color tolerates a nil class table")
    if ok then
        eq(res, false, "NILSWEEP H3a set_bar_color returns false without a class table")
    end
end

do
    -- H3b: set_bar_color with no visuals frame declines (false) and throws nothing.
    -- The raptor queue is armed so the colour branch actually runs (otherwise neither
    -- tree touches the missing frame and the leg would pass on unguarded code too).
    local sb = build({ no_visuals = true })
    local ST = sb.ST
    ST.raptor_strike_queued = true
    local ok, res = pcall(ST.HUNTER.set_bar_color, ST, "mainhand")
    check(ok, "NILSWEEP H3b set_bar_color tolerates a nil visuals frame")
    if ok then
        eq(res, false, "NILSWEEP H3b set_bar_color returns false without a visuals frame")
    end
end

do
    -- H4a: get_hud_state with no class table skips the tints and throws nothing.
    local sb = build()
    local ST = sb.ST
    ST.get_class_table = function() return nil end
    local ok, s = pcall(ST.HUNTER.get_hud_state, ST, { key = "kill_command" }, 100)
    check(ok, "NILSWEEP H4a get_hud_state tolerates a nil class table")
    if ok then
        eq(s.usable, nil, "NILSWEEP H4a get_hud_state leaves usable alone without a class table")
        eq(s.in_range, nil, "NILSWEEP H4a get_hud_state leaves in_range alone without a class table")
    end
end

do
    -- H4b: get_hud_state with no slot hides instead of throwing.
    local sb = build()
    local ST = sb.ST
    local ok, s = pcall(ST.HUNTER.get_hud_state, ST, nil, 100)
    check(ok, "NILSWEEP H4b get_hud_state tolerates a nil slot")
    if ok then
        eq(s.hidden, true, "NILSWEEP H4b get_hud_state hides a nil slot")
    end
end

--=========================================================================================
-- NILSWEEP (2026-10-22): the hunter UI's boot and per-frame entries with no ranged
-- hand row / no class row. Absence is legitimate (no configuration to build or paint),
-- so build reports "not ready" and the tick hides; the unguarded code indexes the nil
-- table and throws, so each leg is red-first.
--=========================================================================================
do
    local sb = build_ui({})
    sb.ST.get_hand_table = function() return nil end
    local ok, res = pcall(sb.st.hunter_ui.build, sb.ST, sb.ranged_bar_frame)
    check(ok, "NILSWEEP HU1 build tolerates a missing ranged hand row (error: " .. tostring(res) .. ")")
    eq(res, false, "NILSWEEP HU1 build reports not-ready without a ranged hand row")
end

do
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    check(sb.st.hunter_ui.ready == true, "fixture: the hunter UI built")
    sb.ST.get_class_table = function() return nil end
    local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok, "NILSWEEP HU2 the ranged tick tolerates a missing class row (error: " .. tostring(err) .. ")")
    check(sb.st.hunter_ui.cast_frame == nil or sb.st.hunter_ui.cast_frame:IsShown() == false,
        "NILSWEEP HU2 the ranged tick hides the UI without a class row")
    check(sb.ST.bar_hook_errors == nil or (sb.ST.bar_hook_errors.count or 0) == 0,
        "NILSWEEP HU2 no sub-feature site runs (and none errors) without a class row")
    -- HU-37 re-cut: the same nil class row through the anchor tick (the source the set
    -- uses while the ranged bar is hidden) stays contained and hidden.
    sb.ranged_bar_frame:Hide()
    sb.st.hunter_ui.cast_frame:Show()
    local ok_host, err_host = pcall(tick_host, sb)
    check(ok_host, "NILSWEEP HU2 the anchor tick tolerates a missing class row (error: "
        .. tostring(err_host) .. ")")
    check(sb.st.hunter_ui.cast_frame:IsShown() == false,
        "NILSWEEP HU2 the anchor tick hides the UI without a class row")
    -- The re-anchor branch reads the lock setting only while the cast bar is up, so
    -- show it: that is the live state the guard protects (nil row = shipped locked).
    if sb.st.hunter_ui.cast_frame then
        sb.st.hunter_ui.cast_frame:Show()
    end
    local ok2, err2 = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "mainhand")
    check(ok2, "NILSWEEP HU2 the mainhand tick tolerates a missing class row (error: " .. tostring(err2) .. ")")
end

--=========================================================================================
-- V) Forever mana producer (audit wave 2026-11-05): the FG Serpent Sting mana gate
-- reads inputs.mana_frac, but the gather only wrote it on SOD/TBC/WRATH. Forever now
-- reads the same UnitPower/UnitPowerMax pair; an unavailable read stays nil.
--=========================================================================================
do
    local forever = build({ project = 18, mana = { cur = 30, max = 100 } })
    forever.ST.HUNTER.post_init(forever.ST)
    local gathered = forever.ST.HUNTER.gather_guide_inputs(forever.ST, {})
    near(gathered.mana_frac, 0.3,
        "forever mana: the gather publishes the live mana fraction")

    local unavailable = build({ project = 18 })
    unavailable.ST.HUNTER.post_init(unavailable.ST)
    eq(unavailable.ST.HUNTER.gather_guide_inputs(unavailable.ST, {}).mana_frac, nil,
        "forever mana: an unreadable power pair stays unknown (nil)")

    local era = build({ project = 2, mana = { cur = 30, max = 100 } })
    era.ST.HUNTER.post_init(era.ST)
    eq(era.ST.HUNTER.gather_guide_inputs(era.ST, {}).mana_frac, nil,
        "non-forever mana: a family without an aspect row still skips the read")
end

--=========================================================================================
-- W) 2026-11-06 display-fix: red-zone display-only contract + Auto Shot armed refresh
--=========================================================================================
-- Operator ruling (2026-11-06): the Auto Shot red zone is a DISPLAY-ONLY indicator. Its
-- absence, its disable and a throwing zone updater must never hide, gate, quarantine or
-- short-circuit the ranged bar, the ranged swing state, or the hunter tick host. The
-- module previously verified PASS structurally (forever_display_audit §8); this pins it.
do
    -- Enabled + a live ranged cycle: the zone draws, and nothing it writes touches the
    -- bar frame or the swing state.
    local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2 })
    sb.class_db.hunter_cast_zone_enabled = true
    sb.ST.HUNTER.post_init(sb.ST)
    sb.ranged_bar_frame.shown = true
    local start_before, speed_before = sb.ST.ranged.start, sb.ST.ranged.speed
    sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
    local ui = sb.st.hunter_ui
    eq(ui.cast_zone.shown, true, "red zone: it draws inside a live ranged cycle")
    eq(sb.ranged_bar_frame.shown, true, "red zone: the ranged bar is untouched")
    eq(sb.ST.ranged.start, start_before, "red zone: it never rewrites the swing anchor")
    eq(sb.ST.ranged.speed, speed_before, "red zone: it never rewrites the swing speed")

    -- Disabled: the zone hides and the bar/state/tick host are still untouched.
    sb.class_db.hunter_cast_zone_enabled = false
    sb.ranged_bar_frame.shown = true
    sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
    eq(ui.cast_zone.shown, false, "red zone: a disabled zone is hidden")
    eq(sb.ranged_bar_frame.shown, true, "red zone: disabling it never hides the ranged bar")
    eq(sb.ST.ranged.start, start_before, "red zone: a disabled zone leaves the swing state")
    eq(ui.cast_frame.shown, true, "red zone: the rest of the hunter set still paints")

    -- Absent (degenerate build): the tick never throws and never hides the bar.
    ui.cast_zone, ui.cast_zone_marker = nil, nil
    sb.ranged_bar_frame.shown = true
    local ok_absent, err_absent = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok_absent, "red zone: an absent zone never throws out of the tick ("
        .. tostring(err_absent) .. ")")
    eq(sb.ranged_bar_frame.shown, true, "red zone: an absent zone never hides the ranged bar")

    -- Throwing zone updater: isolated to its own guard site, and the rest of the set
    -- (including the cast bar) keeps running in the same tick.
    local saved_zone = sb.st.hunter_ui.update_cast_zone
    sb.st.hunter_ui.update_cast_zone = function() error("zone updater exploded") end
    sb.st.hunter_ui.cast_frame:Hide()
    sb.ranged_bar_frame.shown = true
    local ok_throw, err_throw = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok_throw, "red zone: a throwing zone updater never escapes the tick ("
        .. tostring(err_throw) .. ")")
    eq(sb.ranged_bar_frame.shown, true, "red zone: a throwing zone never hides the bar")
    eq(sb.st.hunter_ui.cast_frame.shown, true,
        "red zone: the cast bar still paints when the zone updater throws")
    sb.st.hunter_ui.update_cast_zone = saved_zone
end

-- A-4: the shared Auto Shot armed-state probe uses the numeric id and is throttled on
-- the tick path while the event path forces it.
do
    local probes = {}
    local repeat_state = true
    local sb = build({ project = 18,
        IsAutoRepeatSpell = function(spell)
            probes[#probes + 1] = spell
            return repeat_state
        end })
    local T = sb.ST
    T.ranged = { start = 0, speed = 2.5 }

    T.HUNTER.on_cooldown_update(T)
    eq(#probes, 1, "A-4: the cooldown path forces one auto-repeat probe")
    eq(probes[1], 75, "A-4: the probe uses the numeric Auto Shot id")
    eq(T.ranged.auto_repeat_active, true, "A-4: the armed reading lands from the cooldown path")

    -- The tick path is throttled: no second probe inside the interval.
    sb.clock = 0.1
    eq(T.HUNTER.refresh_auto_repeat(T, false), nil, "A-4: the tick probe is throttled")
    eq(#probes, 1, "A-4: a throttled probe reads nothing")

    -- After the interval it probes again, and a changed reading is reported so the caller
    -- can open/close the bar in the same tick.
    sb.clock = 0.3
    repeat_state = false
    eq(T.HUNTER.refresh_auto_repeat(T, false), true,
        "A-4: the tick probe reports a changed armed state")
    eq(#probes, 2, "A-4: the post-interval probe runs")
    eq(T.ranged.auto_repeat_active, false, "A-4: the disarmed reading lands")

    -- A clock rewind (a reload/zone transition) forces the probe instead of stalling the
    -- cache behind a future stamp.
    sb.clock = 0.05
    repeat_state = true
    eq(T.HUNTER.refresh_auto_repeat(T, false), true,
        "A-4: a rewound clock re-probes instead of trusting the old stamp")
    eq(#probes, 3, "A-4: the rewound-clock probe runs")

    -- The event path stays forced: an autorrepeat event is exact and never throttled.
    T.HUNTER.on_autorrepeat_event(T, false)
    eq(#probes, 4, "A-4: the autorrepeat event forces its own probe")
    eq(T.ranged.auto_repeat_active, true, "A-4: the event updates the cache")

    -- The class tick carries the throttled backstop (a missed START/STOP event would
    -- otherwise leave the activity gate without its designed armed backstop).
    sb.clock = 10.0
    local probes_before_tick = #probes
    T.HUNTER.on_bar_update(T, "ranged")
    eq(#probes, probes_before_tick + 1,
        "A-4: the class tick runs the throttled armed-state backstop")
    eq(probes[#probes], 75, "A-4: the tick backstop uses the numeric id too")
end

--=========================================================================================
-- Y) 2026-11-06 secret-core: raw secret comparisons, ToT pass-through, aura-scan walk
--=========================================================================================
-- The Forever secret regime returns opaque values that pass type() and raise on the first
-- comparison. Plain Lua cannot create a real secret, so the fixture builds a table with a
-- raising __eq (only two tables invoke __eq) and marks it as the sandbox's restricted
-- value; the raw comparison then raises exactly like the client.
local RAISING_EQ = { __eq = function() error("restricted value compared") end }
local function restricted_table()
    return setmetatable({}, RAISING_EQ)
end

do
    -- SEC-1/H6: the hunter queue tint must route target identity through api.UnitGUID.
    local sb = build({ unit_guid = "target-a" })
    local ST = sb.ST
    ST.interfaces_are_initialised = true
    arm_melee_cycle(sb)
    ST.raptor_strike_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true,
        "SEC-1: fixture: the tint paints against a readable target")
    eq(ST.hunter_tint_target, "target-a", "SEC-1: the readable identity is snapshotted")

    -- Readable identity change still clears (the existing contract, kept).
    sb.target_guid = "target-b"
    sb.bar_color_calls = 0
    ST.HUNTER.on_bar_update(ST, "ranged")
    eq(ST.raptor_strike_queued, false, "SEC-1: a readable target change still clears the tint")
    eq(sb.bar_color_calls, 1, "SEC-1: the readable target change repaints")

    -- Restricted identity: the raw `~=` would raise on the opaque pair. The wrapper
    -- answers nil, so the tick keeps the tint (identity unknown: no false clear) and
    -- never throws; the cycle-end backstop still ends it.
    arm_melee_cycle(sb)
    ST.raptor_strike_queued = true
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "SEC-1: fixture: tint painted")
    local secret_guid = restricted_table()
    local other_secret = restricted_table()
    sb.secret_marker = secret_guid
    sb.target_guid = secret_guid
    ST.hunter_tint_target = other_secret
    sb.bar_color_calls = 0
    local ok_tick, err_tick = pcall(ST.HUNTER.on_bar_update, ST, "ranged")
    check(ok_tick, "SEC-1: a restricted target identity never throws out of the tick ("
        .. tostring(err_tick) .. ")")
    eq(ST.raptor_strike_queued, true,
        "SEC-1: an unreadable identity keeps the tint (no comparison, no false clear)")
    eq(sb.bar_color_calls, 0, "SEC-1: an unreadable identity repaints nothing")
    ST.mainhand.is_full = true
    ST.HUNTER.on_bar_update(ST, "ranged")
    eq(ST.raptor_strike_queued, false,
        "SEC-1: the cycle-end backstop still clears a tint kept across an unreadable identity")

    -- SEC-1 (store side): arming the tint under a restricted identity stores nil, never
    -- the opaque value (nothing gets baselined/compared later).
    arm_melee_cycle(sb)
    ST.raptor_strike_queued = true
    ST.hunter_tint_target = "stale"
    eq(ST.HUNTER.set_bar_color(ST, "mainhand"), true, "SEC-1: fixture: tint paints again")
    eq(ST.hunter_tint_target, nil,
        "SEC-1: a restricted identity is never stored as the tint target")

    -- A client with no UnitGUID at all: no compare, tint kept, no throw.
    local nb = build()
    local NST = nb.ST
    NST.interfaces_are_initialised = true
    arm_melee_cycle(nb)
    NST.raptor_strike_queued = true
    eq(NST.HUNTER.set_bar_color(NST, "mainhand"), true, "SEC-1: fixture: no-GUID tint paints")
    eq(NST.hunter_tint_target, nil, "SEC-1: no identity is stored without a UnitGUID probe")
    local ok_none = pcall(NST.HUNTER.on_bar_update, NST, "ranged")
    check(ok_none, "SEC-1: a client without UnitGUID never throws out of the tick")
    eq(NST.raptor_strike_queued, true,
        "SEC-1: no identity source keeps the tint (no false clear)")
end

do
    -- SEC-2/M1: UnitIsUnit is secret-capable. The class hook returns (warn, restricted):
    -- an opaque comparison is passed through for the alpha sink, never compared/nilled.
    local secret_bool = restricted_table()
    local sb = build({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return secret_bool end,
    })
    sb.secret_marker = secret_bool
    local warn, restricted = sb.ST.HUNTER.get_target_warning(sb.ST)
    eq(warn, secret_bool, "SEC-2: the opaque comparison is passed through to the caller")
    eq(restricted, true, "SEC-2: the restricted flag is raised for the alpha sink")

    -- Readable shapes keep exactly the pre-existing behaviour.
    local tb = build({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return true end,
    })
    local w, r = tb.ST.HUNTER.get_target_warning(tb.ST)
    eq(w, true, "SEC-2 control: a readable true keeps its boolean")
    eq(r, false, "SEC-2 control: a readable true is not restricted")
    local fb = build({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return false end,
    })
    w, r = fb.ST.HUNTER.get_target_warning(fb.ST)
    eq(w, false, "SEC-2 control: a readable false keeps its boolean")
    eq(r, false, "SEC-2 control: a readable false is not restricted")
    local nb = build({
        unit_exists = function(unit) return unit == "target" end,
        unit_is_unit = function() error("must not run without a ToT") end,
    })
    w, r = nb.ST.HUNTER.get_target_warning(nb.ST)
    eq(w, false, "SEC-2: no ToT reads false")
    eq(r, false, "SEC-2: no ToT is not restricted")
end

do
    -- SEC-2/M1 (UI): the restricted opaque boolean reaches SetAlphaFromBoolean(x, 1, 0) -
    -- the sanctioned secret-boolean sink - with the frame shown and no text/colour branch.
    local secret_bool = restricted_table()
    local sb = build_ui({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return secret_bool end,
        target_warning_enabled = true,
    })
    sb.secret_marker = secret_bool
    sb.ST.HUNTER.post_init(sb.ST)
    local label = sb.st.hunter_ui.target_warning
    check(label ~= nil, "SEC-2: the target warning label exists")
    local applied = {}
    label.SetAlphaFromBoolean = function(_, value, true_alpha, false_alpha)
        applied[#applied + 1] = { value = value, t = true_alpha, f = false_alpha }
    end
    local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok, "SEC-2: a restricted ToT never throws out of the tick (" .. tostring(err) .. ")")
    eq(#applied, 1, "SEC-2: the opaque boolean is applied through SetAlphaFromBoolean once")
    local first = applied[1] or {}
    eq(first.value, secret_bool, "SEC-2: the secret boolean itself is passed through")
    eq(first.t, 1, "SEC-2: the true alpha is 1")
    eq(first.f, 0, "SEC-2: the false alpha is 0")
    eq(label.shown, true, "SEC-2: the frame stays shown while the alpha carries the claim")

    -- Readable control: the classic show/hide path is unchanged (no alpha sink).
    local rb = build_ui({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return true end,
        target_warning_enabled = true,
    })
    rb.ST.HUNTER.post_init(rb.ST)
    local rlabel = rb.st.hunter_ui.target_warning
    local sink_calls = 0
    rlabel.SetAlphaFromBoolean = function() sink_calls = sink_calls + 1 end
    rb.ST.HUNTER.on_bar_update(rb.ST, "ranged")
    eq(rlabel.shown, true, "SEC-2 control: a readable true shows the label")
    eq(sink_calls, 0, "SEC-2 control: the readable path never uses the alpha sink")

    -- No sink on the client: fall back to hiding (never branch on the secret).
    local xb = build_ui({
        unit_exists = function(unit) return unit == "target" or unit == "targettarget" end,
        unit_is_unit = function() return secret_bool end,
        target_warning_enabled = true,
    })
    xb.secret_marker = secret_bool
    xb.ST.HUNTER.post_init(xb.ST)
    local xlabel = xb.st.hunter_ui.target_warning
    xlabel.SetAlphaFromBoolean = false
    local ok_fb, err_fb = pcall(xb.ST.HUNTER.on_bar_update, xb.ST, "ranged")
    check(ok_fb, "SEC-2: an absent alpha sink never throws (" .. tostring(err_fb) .. ")")
    eq(xlabel.shown, false,
        "SEC-2: without the sink the restricted warning hides (honest fallback)")
end

do
    -- SEC-7/H5: a restricted aura row (api.UnitAura -> nil) must not truncate the scan.
    -- The three scans walk to the 40-row cap, so a tracked aura below the restricted row
    -- is still found (the pre-2026-11-06 loops broke on the first nil).
    local rapid = { name = "Rapid Fire", spell_id = 3045, duration = 15, expiration = 15 }
    local frenzy = { name = "Frenzy Effect", spell_id = 19615, count = 2, duration = 8, expiration = 8 }
    local aspect = { name = "Aspect of the Hawk", spell_id = 13165, duration = 60, expiration = 60 }
    -- Rows 1/2/4 model a RESTRICTED row the way api.UnitAuraRaw really reports one: the
    -- ten values pass through plus the eleventh `restricted` flag, which compat derives
    -- from any secret field (here the secret count). A nil hole is NOT a restricted row -
    -- under the 2026-11-18 read shape an all-nil row is the genuine end of the list.
    local SECRET_COUNT = 7777
    local restricted_row = { name = "Restricted Row", spell_id = 999, count = SECRET_COUNT }
    local sb = build_ui({
        auras = { [1] = restricted_row, [2] = restricted_row, [3] = rapid,
            [4] = restricted_row, [5] = aspect },
        pet_auras = { [3] = frenzy },
    })
    sb.secret_marker = SECRET_COUNT
    sb.class_db.hunter_frenzy_stacks_enabled = true
    sb.now = 50
    sb.ST.HUNTER.post_init(sb.ST)
    sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
    local ui = sb.st.hunter_ui
    eq(ui.rapid_fire_bar.shown, true, "SEC-7: the RF bar survives a restricted row above it")
    eq(ui.frenzy_badge.shown, true, "SEC-7: the Frenzy badge survives a restricted row above it")
    eq(ui.aspect_icon.shown, true, "SEC-7: the aspect icon survives a restricted row above it")
end

do
    -- Source-shape pins (plain Lua cannot raise on a secret string/boolean): the raw
    -- calls must be gone and the wrapped calls present.
    local function read(rel)
        local fh = assert(io.open(ROOT .. rel, "r"))
        local text = fh:read("*a")
        fh:close()
        return text
    end
    local function code_only(text)
        local out = {}
        for line in text:gmatch("[^\r\n]+") do
            if not line:match("^%s*%-%-") then
                out[#out + 1] = line
            end
        end
        return table.concat(out, "\n")
    end
    local hsrc = code_only(read("classes/hunter.lua"))
    local function has_raw_call(code, name)
        local raw_pattern = name .. "%("
        local api_pattern = "api%." .. name .. "%("
        for line in code:gmatch("[^\r\n]+") do
            local _, all_count = line:gsub(raw_pattern, "")
            local _, api_count = line:gsub(api_pattern, "")
            if all_count > api_count then
                return true
            end
        end
        return false
    end
    check(not has_raw_call(hsrc, "UnitGUID"),
        "SEC-1: classes/hunter.lua has no raw UnitGUID call")
    check(not has_raw_call(hsrc, "UnitIsUnit"),
        "SEC-2: classes/hunter.lua has no raw UnitIsUnit call")
    check(hsrc:find("api%.UnitGUID%(") ~= nil,
        "SEC-1: classes/hunter.lua routes identity through api.UnitGUID")
    check(hsrc:find("api%.UnitIsUnit%(") ~= nil,
        "SEC-2: classes/hunter.lua routes the comparison through api.UnitIsUnit")
    local usize = code_only(read("hunter_ui.lua"))
    check(usize:find("if not name then%s*break") == nil,
        "SEC-7: hunter_ui.lua has no break-on-nil aura scan left")
    check(usize:find("for index = 1, AURA_SCAN_LIMIT") ~= nil,
        "SEC-7: the capped aura scans are still present")
end

--=========================================================================================
-- SEC (2026-11-06 H1/H2/H4/M2): restricted reads are UNKNOWN, never 0/"absent"
--=========================================================================================
-- Wow Forever restricted reads: the spell cooldowns, the power pair, the target aura
-- rows and the target health max come back opaque. The gather must publish
-- inputs_unknown (nextaction_ui.lua:638 suppresses every advice target on it) and never
-- hand the engine a 0 = "ready" or a missing-debuff "absent" claim. The marker value is
-- the only one the sandbox's issecretvalue flags, exactly like compat's suite.
do
    local SECRET_MARKER = "<secret spell data>"
    local forever_spells = {
        [14287] = "Arcane Shot", [20904] = "Aimed Shot", [2643] = "Multi-Shot",
        [14266] = "Raptor Strike", [1978] = "Serpent Sting",
    }
    local function spell_info(id)
        local name = forever_spells[id]
        if name then
            return name, nil, "icon_" .. id, 0, 0, 0, id
        end
        return nil
    end
    local function restricted_cooldown()
        return SECRET_MARKER, SECRET_MARKER, SECRET_MARKER, SECRET_MARKER
    end
    local sb = build({
        project = 18,
        interface = 16001,
        GetSpellInfo = spell_info,
        known_spells = { [14287] = true, [20904] = true, [2643] = true, [14266] = true },
        GetSpellCooldown = restricted_cooldown,
        unit_exists = function(unit) return unit == "target" end,
    })
    local S = sb.ST
    sb.target_auras = {}
    local prev_secrets = rawget(_G, "C_Secrets")
    _G.C_Secrets = {
        ShouldCooldownsBeSecret = function() return true end,
        ShouldAurasBeSecret = function() return true end,
        ShouldSpellAuraBeSecret = function() return true end,
        ShouldUnitPowerBeSecret = function() return true end,
        ShouldUnitHealthMaxBeSecret = function() return true end,
    }
    S.HUNTER.post_init(S)
    local gathered = S.HUNTER.gather_guide_inputs(S, {})
    _G.C_Secrets = prev_secrets

    eq(gathered.inputs_unknown, true,
        "secret gather: a restricted tick is marked unknown (the display suppression path)")
    -- H2: a restricted cooldown is UNKNOWN, never 0 = "ready".
    eq(gathered.arcane_remaining_cd, nil,
        "secret H2: a restricted Arcane Shot cooldown is nil, not 0 (ready)")
    eq(gathered.multi_remaining_cd, nil,
        "secret H2: every resolved gather cooldown degrades to nil, never a ready 0")
    -- H1: an unreadable power pair is unknown, never 0/100 %.
    eq(gathered.mana_frac, nil, "secret H1: a restricted mana read is nil, not 0 %")
    -- H4: a hidden target-aura row is unknown, never "the sting is absent".
    eq(gathered.serpent_active, nil,
        "secret H4: a hidden Serpent Sting row is nil (unknown), not false (absent)")

    -- Control: the same fixture without the regime keeps the readable shapes.
    local plain = build({
        project = 18,
        interface = 16001,
        GetSpellInfo = spell_info,
        known_spells = { [14287] = true, [20904] = true, [2643] = true, [14266] = true,
            [1978] = true },
        unit_exists = function(unit) return unit == "target" end,
    })
    plain.target_auras = {}
    plain.ST.HUNTER.post_init(plain.ST)
    local plain_inputs = plain.ST.HUNTER.gather_guide_inputs(plain.ST, {})
    check(plain_inputs.inputs_unknown ~= true,
        "control: an unrestricted gather keeps inputs_unknown clear")
    eq(plain_inputs.arcane_remaining_cd, 0,
        "control: a readable idle cooldown is 0 = ready (unchanged)")

    -- H4 on its own: only the target-aura list is restricted (cooldowns/power readable),
    -- so the hidden Serpent Sting miss is the ONLY unknown source.
    local prev_aura_secrets = rawget(_G, "C_Secrets")
    _G.C_Secrets = {
        ShouldAurasBeSecret = function() return true end,
        ShouldSpellAuraBeSecret = function() return true end,
    }
    local aura_inputs = plain.ST.HUNTER.gather_guide_inputs(plain.ST, {})
    _G.C_Secrets = prev_aura_secrets
    eq(aura_inputs.serpent_active, nil,
        "aura-only H4: a hidden Serpent Sting row reads nil, not false")
    eq(aura_inputs.inputs_unknown, true,
        "aura-only H4: the hidden aura row is the unknown source")
end

--=========================================================================================
-- T9 / v2.2.2: per-tick inputs_unknown + the GCD-underlay handoff boundary
--=========================================================================================
-- (a) nextaction_ui passes ONE reused ui.inputs table to every gather (373/907). A
-- restricted read must flag that tick unknown, and a later readable tick must CLEAR it,
-- or the whole guide stays suppressed for the session after a single secret read.
do
    local restricted = true
    local sb
    sb = build({
        project = 18,
        interface = 16001,
        GetSpellInfo = function(id)
            return "Spell " .. tostring(id), nil, "icon", 0, 0, 0, id
        end,
        known_spells = { [14287] = true, [2643] = true, [14266] = true },
        GetSpellCooldown = function()
            if restricted then
                local marker = sb.secret_marker
                return marker, marker, marker, marker
            end
            return 0, 0, 0
        end,
        unit_exists = function(unit) return unit == "target" end,
    })
    sb.target_auras = {}
    local S = sb.ST
    S.HUNTER.post_init(S)

    local reused = {}
    restricted = true
    S.HUNTER.gather_guide_inputs(S, reused)
    eq(reused.inputs_unknown, true,
        "T9: a restricted cooldown tick marks the reused gather table unknown")

    restricted = false
    S.HUNTER.gather_guide_inputs(S, reused)
    eq(reused.inputs_unknown, false,
        "T9: a later readable tick clears inputs_unknown on the SAME reused table")
end

-- (b) GCD-underlay handoff contract (operator ruling 2026-11-16, option b). The hunter
-- HUD provider derives the GCD swipe ONLY from the plain numeric self.gcd.expires (the
-- out-of-restriction face). On Forever restricted states the numeric writer is absent
-- and only the opaque gcd_object handle carries timing; hunter.lua must NOT derive a
-- number from that object (no numeric read of a LuaDurationObject). The sanctioned
-- duration-object consumer for the ranged swing-bar underlay is owned by t22; this pin
-- proves the hunter-local boundary holds so that consumer is the only new path.
do
    local S = build({ GetSpellCooldown = function() return 0, 0, 0 end }).ST
    local by_key = {}
    for i = 1, #S.HUNTER.HUD_SLOTS do
        by_key[S.HUNTER.HUD_SLOTS[i].key] = S.HUNTER.HUD_SLOTS[i]
    end
    local slot = by_key.steady -- borrows the GCD swipe (not in HUD_SKIP_GCD)

    S.gcd = { expires = 12.5, duration = 1.5 }
    local s = S.HUNTER.get_hud_state(S, slot, 12.0)
    near(s.remaining, 0.5, "T9: a numeric gcd.expires drives the HUD GCD swipe")
    near(s.duration, 1.5, "T9: the GCD length is the swipe duration")

    local opaque = { HasSecretValues = function() return true end }
    S.gcd = { gcd_object = opaque, gcd_on_gcd = true }
    s = S.HUNTER.get_hud_state(S, slot, 12.0)
    eq(s.remaining, nil,
        "T9: an opaque gcd_object never becomes a numeric GCD swipe inside hunter.lua")
    eq(s.duration, nil,
        "T9: no duration is fabricated from the opaque handle (t22 owns the sink)")
end

--=========================================================================================
-- L1 / L3 / L4 (2026-11-18 layout wave): melee-stack stabilisation, the range hand rule
-- and the out-of-combat, secret-safe aspect icon. Operator report: the melee stack
-- "pops in at the old location, then jumps" on combat start; the aspect icon must be
-- visible in and out of combat; the hunter MH bar must hide at ranged and the ranged bar
-- in melee.
--=========================================================================================
do
    -- L1a: the melee stack is applied AT BUILD, before any visible bar tick. The old
    -- wiring only ran it from the visible-bar hook, so the MH anchor kept its stale
    -- LibWindow row until the first tick after Show() - the pop-then-jump.
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    local ui = sb.st.hunter_ui
    eq(ui.ready, true, "L1a: the hunter set built")
    local point, relative, relative_point, x, y = sb.mh_anchor:GetPoint(1)
    eq(point, "TOPLEFT", "L1a: the mainhand is already stacked after post_init (no tick)")
    eq(relative, sb.ranged_bar_frame, "L1a: the mainhand anchors to the ranged bar frame")
    eq(relative_point, "BOTTOMLEFT", "L1a: the mainhand hangs off the ranged bar's bottom")
    near(x, 0, "L1a: the mainhand keeps the left edge")
    near(y, -2, "L1a: the mainhand gap is MELEE_STACK_GAP")
    near(sb.mh_anchor.width, 275, "L1a: the mainhand takes the ranged width at build")
    local op, orel, orelp, ox, oy = sb.oh_anchor:GetPoint(1)
    eq(op, "TOPLEFT", "L1a: the offhand is stacked at build too")
    eq(orel, sb.mh_anchor, "L1a: the offhand anchors under the mainhand")
    eq(orelp, "BOTTOMLEFT", "L1a: the offhand hangs off the mainhand's bottom")
    near(ox, 0, "L1a: the offhand keeps the mainhand's left edge")
    near(oy, -2, "L1a: the offhand gap is MELEE_STACK_GAP")
    near(sb.oh_anchor.width, 275, "L1a: the offhand takes the ranged width at build")
    eq(#sb.configure_calls, 2, "L1a: exactly one sizing pass per melee hand at build")
    -- Idempotent/cheap: the exact-point/width compare means a second init does nothing.
    ui.init(sb.ST)
    eq(#sb.configure_calls, 2, "L1a: a second init is an idempotent no-op")
end

do
    -- L1b: the always-running anchor tick re-pins the stack while the melee bar itself
    -- is hidden/idle (an out-of-combat ranged drag must not leave the rows stale).
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    sb.mh_anchor:ClearAllPoints()
    sb.mh_anchor:SetPoint("CENTER", sb.env.UIParent, nil, 0, -142)
    sb.mh_anchor.width = 200
    tick_host(sb)
    local point, relative, relative_point, _, y = sb.mh_anchor:GetPoint(1)
    eq(point, "TOPLEFT", "L1b: the idle anchor tick re-pins a stale mainhand")
    eq(relative, sb.ranged_bar_frame, "L1b: the tick keeps the ranged-bar target")
    eq(relative_point, "BOTTOMLEFT", "L1b: the tick keeps the bottom-left point")
    near(y, -2, "L1b: the tick keeps the stack gap")
    near(sb.mh_anchor.width, 275, "L1b: the idle tick re-applies the ranged width")
end

do
    -- L1c: ST.HUNTER.prepare_bar_show repairs the layout on demand (main.lua calls it
    -- from ST:show_bar BEFORE the frame is shown) and is a nil-safe no-op otherwise.
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    local prepare = sb.ST.HUNTER.prepare_bar_show
    check(type(prepare) == "function", "L1c: the hunter exposes prepare_bar_show")
    if type(prepare) == "function" then
        sb.mh_anchor:ClearAllPoints()
        sb.mh_anchor:SetPoint("CENTER", sb.env.UIParent, nil, 0, -142)
        local ok, err = pcall(prepare, sb.ST, "mainhand")
        check(ok, "L1c: prepare_bar_show never throws (" .. tostring(err) .. ")")
        local point, relative, relative_point = sb.mh_anchor:GetPoint(1)
        eq(point, "TOPLEFT", "L1c: prepare repairs the stale mainhand point")
        eq(relative, sb.ranged_bar_frame, "L1c: prepare targets the ranged bar")
        eq(relative_point, "BOTTOMLEFT", "L1c: prepare uses the stack bottom-left point")

        -- Stack off: no opinion, geometry untouched.
        sb.class_db.hunter_melee_stack = false
        sb.mh_anchor:ClearAllPoints()
        sb.mh_anchor:SetPoint("CENTER", sb.env.UIParent, nil, 0, -142)
        local ok_off = pcall(prepare, sb.ST, "mainhand")
        check(ok_off, "L1c: prepare with the stack off never throws")
        eq(select(1, sb.mh_anchor:GetPoint(1)), "CENTER",
            "L1c: with the stack off prepare leaves the row alone")
        sb.class_db.hunter_melee_stack = nil

        -- Module absent: the seam is harmless (the TOC may lose hunter_ui in a flavor).
        local saved_ui = sb.st.hunter_ui
        sb.st.hunter_ui = nil
        local ok_missing = pcall(prepare, sb.ST, "mainhand")
        check(ok_missing, "L1c: prepare is nil-safe without the hunter_ui module")
        sb.st.hunter_ui = saved_ui
    end
end

do
    -- L3: the hunter's hand visibility rule - melee hides at ranged, ranged hides in
    -- melee (the dead zone), and an armed Auto Shot cannot keep the ranged bar up.
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    local S = sb.ST
    local override = S.HUNTER.bar_visibility_override
    check(type(override) == "function", "L3: the hunter exposes bar_visibility_override")
    if type(override) == "function" then
        S.has_attackable_target = true
        S.target_distance = 30
        S.in_melee_range = false
        S.in_ranged_range = true
        eq(override(S, "mainhand"), false, "L3: 30 yd hides the mainhand")
        eq(override(S, "offhand"), false, "L3: 30 yd hides the offhand")
        eq(override(S, "ranged"), nil, "L3: 30 yd leaves the ranged bar to its own rules")

        S.target_distance = 3
        S.in_melee_range = true
        S.in_ranged_range = false
        eq(override(S, "ranged"), false, "L3: 3 yd hides the ranged bar")
        eq(override(S, "mainhand"), nil, "L3: 3 yd leaves the mainhand to its own rules")
        eq(override(S, "offhand"), nil, "L3: 3 yd leaves the offhand to its own rules")
        S.ranged.auto_repeat_active = true
        eq(override(S, "ranged"), false,
            "L3: an armed Auto Shot cannot keep the ranged bar up in melee")
        S.ranged.auto_repeat_active = false

        -- Unknown distance is no opinion (never a guess/force-hide).
        S.target_distance = nil
        S.in_melee_range = false
        eq(override(S, "mainhand"), nil, "L3: an unknown distance changes nothing (mainhand)")
        eq(override(S, "ranged"), nil, "L3: an unknown distance changes nothing (ranged)")

        -- No attackable target: no rule (the shared show/fight gates decide).
        S.has_attackable_target = false
        eq(override(S, "mainhand"), nil, "L3: no attackable target means no opinion")
        S.has_attackable_target = true

        -- Practice owns the mainhand: leave the whole hand set alone.
        sb.st.practice_ui = { is_active = function() return true end }
        S.target_distance = 30
        S.in_melee_range = false
        eq(override(S, "mainhand"), nil, "L3: practice active leaves the mainhand alone")
        eq(override(S, "offhand"), nil, "L3: practice active leaves the offhand alone")
        eq(override(S, "ranged"), nil, "L3: practice active leaves the ranged bar alone")
        sb.st.practice_ui = nil
    end
end

do
    -- L3-native (2026-11-18 operator: "on forever it should be using blizzard api"):
    -- the Blizzard C_SwingTimer auto-attack range query is the PRIMARY source. Each hand
    -- asks its own swing type; the distance state only fills in when the client answers
    -- nil (classic line / restricted read). The distance melee state is a hide-only
    -- backstop for the ranged hand.
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    local S = sb.ST
    local override = S.HUNTER.bar_visibility_override
    check(type(override) == "function", "L3-native: the hunter exposes the rule")
    if type(override) == "function" then
        S.has_attackable_target = true
        S.target_distance = 30
        S.in_melee_range = false
        -- Blizzard: melee in range, ranged not in range.
        sb.st.api.is_target_in_swing_range = function(hand)
            if hand == "ranged" then return false end
            return true
        end
        eq(override(S, "mainhand"), nil,
            "L3-native: Blizzard melee true wins over the distance state")
        eq(override(S, "offhand"), nil, "L3-native: Blizzard offhand true wins")
        eq(override(S, "ranged"), false,
            "L3-native: Blizzard ranged false hides the ranged bar")
        -- Blizzard: melee out of range, ranged in range.
        sb.st.api.is_target_in_swing_range = function(hand)
            if hand == "ranged" then return true end
            return false
        end
        eq(override(S, "mainhand"), false,
            "L3-native: Blizzard melee false hides the melee hand")
        eq(override(S, "ranged"), nil, "L3-native: Blizzard ranged true keeps the ranged hand")
        -- A build that answers ranged true inside the melee band: the distance melee
        -- state is still a hide-only backstop.
        S.in_melee_range = true
        eq(override(S, "ranged"), false,
            "L3-native: the melee distance backstop still hides ranged")
        -- nil answer (classic line): the distance rule decides.
        sb.st.api.is_target_in_swing_range = nil
        S.in_melee_range = false
        eq(override(S, "mainhand"), false,
            "L3-native: classic fallback hides melee at ranged distance")
        eq(override(S, "ranged"), nil,
            "L3-native: classic fallback keeps ranged at ranged distance")
        S.in_melee_range = true
        eq(override(S, "ranged"), false,
            "L3-native: classic fallback hides ranged at melee distance")
    end
end

do
    -- L4a: the aspect icon is an IDENTITY display and must stay visible out of combat /
    -- with the hand's show rule off, while the ranged widget set stays hidden.
    local sb = build_ui({ auras = {
        { name = "Aspect of the Hawk", spell_id = 13165, duration = 60, expiration = 61 },
    } })
    sb.ST.HUNTER.post_init(sb.ST)
    local ui = sb.st.hunter_ui
    sb.ranged_bar_frame:Hide()
    sb.ST.hand_show_condition_met = function() return false end
    local show_rule_false = sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
    eq(show_rule_false, nil, "L4a: the out-of-combat tick returns normally")
    eq(ui.aspect_icon.shown, true,
        "L4a: the aspect icon shows with the ranged show rule off (out of combat)")
    eq(ui.aspect_icon.tex.texture, "icon_13165", "L4a: the icon uses the aspect's texture")
    eq(ui.cast_frame.shown, false, "L4a: the ranged widget set stays hidden")
    eq(ui.range_helper.shown, false, "L4a: the range helper stays hidden")
    -- The option still owns the icon.
    sb.class_db.hunter_aspect_icon_enabled = false
    sb.now = 1
    sb.ST.HUNTER.on_bar_update(sb.ST, "ranged")
    eq(ui.aspect_icon.shown, false, "L4a: the aspect option off still hides the icon")
    sb.class_db.hunter_aspect_icon_enabled = true
end

do
    -- L4b: the secret-safe read shape: (1) the scan stops at a genuinely absent row,
    -- (2) a restricted row is keep-scanning (never "absent"), (3) a secret identity is
    -- never a table key / never a match.
    local sb = build_ui({})
    sb.ST.HUNTER.post_init(sb.ST)
    local ui = sb.st.hunter_ui
    sb.class_db.hunter_rapid_fire_bar_enabled = false
    local reads = 0
    local real_reader = sb.st.api.UnitAuraRaw
    sb.st.api.UnitAuraRaw = function(unit, index, filter)
        reads = reads + 1
        if index == 1 then
            return "Some Other Buff", nil, nil, nil, 5, 5, nil, nil, nil, 999, false
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    local ok, err = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok, "L4b: the aspect scan never throws (" .. tostring(err) .. ")")
    eq(reads, 2, "L4b: the aspect scan stops at the first genuinely absent row")
    eq(ui.aspect_icon.shown, false, "L4b: a non-aspect buff shows no icon")

    -- A restricted pass-through row (all ten values nil + restricted) is NOT the end of
    -- the list: the aspect row below it must still be found.
    reads = 0
    sb.st.api.UnitAuraRaw = function(unit, index, filter)
        reads = reads + 1
        if index == 1 then
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, true
        end
        if index == 2 then
            return "Aspect of the Hawk", nil, nil, nil, 60, 61, nil, nil, nil, 13165, false
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    sb.now = 2
    local ok_restricted = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok_restricted, "L4b: a restricted row above the aspect never throws")
    eq(reads, 2, "L4b: a restricted row is keep-scanning, never the end of the list")
    eq(ui.aspect_icon.shown, true,
        "L4b: the aspect below a restricted row still shows")
    eq(ui.aspect_icon.tex.texture, "icon_13165", "L4b: the icon resolves from the readable id")

    -- A secret name equal to a real aspect name is never a table key: no match, no throw.
    sb.secret_marker = "Aspect of the Hawk"
    reads = 0
    sb.st.api.UnitAuraRaw = function(unit, index, filter)
        reads = reads + 1
        if index == 1 then
            return "Aspect of the Hawk", nil, nil, nil, 60, 61, nil, nil, nil, 999, true
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    sb.now = 3
    local ok_secret = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok_secret, "L4b: a secret name never throws")
    eq(ui.aspect_icon.shown, true,
        "L4b: a secret-only scan is unknown, never absent - the icon keeps its last face")
    eq(ui.aspect_icon.tex.texture, "icon_13165",
        "L4b: the kept face is the last readable aspect (no table key on a secret)")
    -- The other half of the tri-state: a READABLE row with no aspect match is a
    -- completed scan, so the icon hides (never a stale face over a swapped buff).
    sb.st.api.UnitAuraRaw = function(unit, index, filter)
        reads = reads + 1
        if index == 1 then
            return "Some Other Buff", nil, nil, nil, 5, 5, nil, nil, nil, 999, false
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    sb.now = 4
    local ok_absent = pcall(sb.ST.HUNTER.on_bar_update, sb.ST, "ranged")
    check(ok_absent, "L4b: a readable non-aspect scan never throws")
    eq(ui.aspect_icon.shown, false,
        "L4b: a readable scan without an aspect hides the icon (absent, not unknown)")
    sb.secret_marker = nil
    sb.st.api.UnitAuraRaw = real_reader
end

--=========================================================================================
-- Z) v2.2.4 Wave 1: Forever cooldown sync, auto-repeat seed, non-clipping Aimed/Sniper,
--    lazy secret cast bar, and expanded Hunter Aspect IDs
--=========================================================================================
do
    -- Z1: Forever on_cooldown_update uses numeric 75, ignores <= 1.51s GCD reads,
    -- preserves live forever-source cycles, tolerates secret values, and sets speed/is_full.
    local cd_tokens = {}
    local cd_resp = { s = 0, d = 0, e = 1 }
    local sb = build({
        project = 18,
        GetSpellCooldown = function(spell)
            cd_tokens[#cd_tokens + 1] = spell
            return cd_resp.s, cd_resp.d, cd_resp.e, 1
        end,
        IsAutoRepeatSpell = function() return true end,
    })
    local T = sb.ST
    T.swing_engine = "forever-source"
    T.ranged = { start = 10, speed = 2.8, ends_at = 12.8, is_full = false, synced_duration = 2.8 }
    sb.clock = 11.0

    -- GCD-length read (1.5s) is ignored on Forever.
    cd_resp = { s = 11.0, d = 1.5, e = 1 }
    T.HUNTER.on_cooldown_update(T)
    eq(cd_tokens[1], 75, "Z1: Forever Auto Shot cooldown probe uses numeric 75")
    near(T.ranged.synced_duration, 2.8, "Z1: Forever ignores 1.5s GCD cooldown read")
    near(T.ranged.ends_at, 12.8, "Z1: Forever GCD read leaves live ends_at untouched")

    -- Live forever-source cycle is NOT overwritten by a 2.9s cooldown read while active.
    cd_resp = { s = 10.5, d = 2.9, e = 1 }
    T.HUNTER.on_cooldown_update(T)
    near(T.ranged.start, 10.0, "Z1: live Forever cycle start is not overwritten")
    near(T.ranged.ends_at, 12.8, "Z1: live Forever cycle ends_at is preserved")

    -- GCD-length read (1.5s) is ignored on Forever even when the ranged bar is idle.
    T.ranged = { start = 1.0, speed = 2.8, ends_at = 3.8, is_full = true, synced_duration = 2.8 }
    cd_resp = { s = 11.0, d = 1.5, e = 1 }
    T.HUNTER.on_cooldown_update(T)
    near(T.ranged.synced_duration, 2.8, "Z1: Forever idle bar ignores 1.5s GCD cooldown read")
    near(T.ranged.ends_at, 3.8, "Z1: Forever idle bar GCD read leaves ends_at untouched")

    -- Idle cycle (is_full = true, nil speed) adopts reanchored duration, sets speed, clears is_full.
    T.ranged = { start = 1.0, speed = nil, ends_at = 3.8, is_full = true, is_paused = true }
    cd_resp = { s = 11.0, d = 2.9, e = 1 }
    T.HUNTER.on_cooldown_update(T)
    near(T.ranged.speed, 2.9, "Z1: idle reanchor populates ranged.speed")
    eq(T.ranged.is_full, false, "Z1: idle reanchor clears is_full")
    eq(T.ranged.is_paused, false, "Z1: idle reanchor clears is_paused")

    -- Secret cooldown values do not throw or corrupt state.
    sb.secret_marker = 999001
    cd_resp = { s = 999001, d = 999001, e = 999001 }
    local ok_sec, err_sec = pcall(T.HUNTER.on_cooldown_update, T)
    check(ok_sec, "Z1: secret cooldown never throws (" .. tostring(err_sec) .. ")")
    near(T.ranged.speed, 2.9, "Z1: secret cooldown preserves existing speed")
    sb.secret_marker = nil
end

do
    -- Z2: Forever on_autorrepeat_event populates speed/is_full when idle and preserves live cycles.
    local sb = build({
        project = 18,
        IsAutoRepeatSpell = function() return true end,
    })
    local T = sb.ST
    T.swing_engine = "forever-source"
    sb.clock = 20.0
    T.ranged = { start = nil, speed = nil, ends_at = nil, is_full = true, is_paused = true }
    T.HUNTER.on_autorrepeat_event(T, true)
    eq(T.ranged.start, 20.0, "Z2: idle autorrepeat start seeds start")
    check(type(T.ranged.speed) == "number" and T.ranged.speed > 0,
        "Z2: idle autorrepeat start populates positive speed")
    eq(T.ranged.is_full, false, "Z2: idle autorrepeat start clears is_full")

    -- Live cycle preserved:
    sb.clock = 21.0
    T.ranged.start = 20.0
    T.ranged.ends_at = 22.8
    T.ranged.speed = 2.8
    T.ranged.last_restart_at = nil
    T.HUNTER.on_autorrepeat_event(T, true)
    eq(T.ranged.start, 20.0, "Z2: live Forever cycle is not clobbered by autorrepeat event")
end

do
    -- Z3: Forever Aimed Shot and Sniper Shot do NOT clip Auto Shot (pure predicate, cast bar tint, track_live_cast).
    local f_sb = build_ui({ project = 18, now = 10.0 })
    local F_ST, F_UI = f_sb.ST, f_sb.st.hunter_ui
    F_ST.HUNTER.post_init(F_ST)
    F_ST.interfaces_are_initialised = true
    eq(F_ST.HUNTER.cast_does_not_clip_auto_shot(19434, "Aimed Shot"), true,
        "Z3: Forever Aimed Shot does not clip Auto Shot")
    eq(F_ST.HUNTER.cast_does_not_clip_auto_shot(1310687, "Sniper Shot"), true,
        "Z3: Forever Sniper Shot does not clip Auto Shot")
    eq(F_ST.HUNTER.cast_does_not_clip_auto_shot(2643, "Multi-Shot"), false,
        "Z3: Forever Multi-Shot still checks clipping")

    -- On Forever, casting Aimed Shot right across next Auto Shot must NOT tint red (clipZone).
    F_ST.ranged.start = 9.0
    F_ST.ranged.speed = 2.0
    F_ST.ranged.synced_duration = 2.0 -- next Auto Shot at t=11.0 (1.0s away)
    f_sb.live_cast = { name = "Aimed Shot", spell_id = 19434, start_ms = 9800, end_ms = 11800 }
    F_ST.HUNTER.on_bar_update(F_ST, "ranged")
    eq(F_UI.cast_frame.shown, true, "Z3: Aimed Shot cast bar shows on Forever")
    eq(F_UI.cast_frame.tint.shown, false,
        "Z3: Forever Aimed Shot suppresses false red clipZone tint")
    eq(F_UI.tint_key, nil, "Z3: Forever Aimed Shot leaves tint_key nil")

    -- track_live_cast must NOT log Forever Aimed Shot as a clipped shot.
    F_ST.HUNTER.track_live_cast(F_ST)
    eq(F_ST.hunter_live_cast, nil, "Z3: Forever Aimed Shot is not tracked as a clipping cast")
    f_sb.live_cast = nil
    F_ST.HUNTER.track_live_cast(F_ST)
    eq(F_ST.hunter_shots_clipped, 0, "Z3: Forever Aimed Shot logs zero clips")

    -- Multi-Shot on Forever across Auto Shot still shows clipZone tint.
    f_sb.live_cast = { name = "Multi-Shot", spell_id = 2643, start_ms = 9800, end_ms = 11800 }
    F_ST.HUNTER.on_bar_update(F_ST, "ranged")
    eq(F_UI.tint_key, "clipZone", "Z3: Forever Multi-Shot still tints clipZone when overlapping")

    -- Era keeps classic Aimed Shot clipping behavior untouched.
    local e_sb = build_ui({ project = 2, now = 10.0 })
    local E_ST, E_UI = e_sb.ST, e_sb.st.hunter_ui
    E_ST.HUNTER.post_init(E_ST)
    E_ST.interfaces_are_initialised = true
    eq(E_ST.HUNTER.cast_does_not_clip_auto_shot(19434, "Aimed Shot"), false,
        "Z3: Era Aimed Shot still checks Auto Shot clipping")
    E_ST.ranged.start = 9.0
    E_ST.ranged.speed = 2.0
    E_ST.ranged.synced_duration = 2.0
    e_sb.live_cast = { name = "Aimed Shot", spell_id = 19434, start_ms = 9800, end_ms = 11800 }
    E_ST.HUNTER.on_bar_update(E_ST, "ranged")
    eq(E_UI.tint_key, "clipZone", "Z3: Era Aimed Shot still paints clipZone tint")
end

do
    -- Z4: Lazy secret-safe cast bar fallback on Forever via UnitCastingDuration + SetTimerDuration.
    local dur_handle = { __dur = true }
    local secret_cast = { active = true, name = "SECRET_CAST_NAME", start_ms = 999111, end_ms = 999222 }
    local sb = build_ui({
        project = 18,
        now = 10.0,
        live_cast_fn = function()
            if not secret_cast.active then return nil end
            return secret_cast.name, "", "icon", secret_cast.start_ms, secret_cast.end_ms,
                false, 1, false, 19434
        end,
        unit_casting_duration = function(unit)
            if unit == "player" and secret_cast.active then
                return dur_handle
            end
            return nil
        end,
    })
    sb.secret_marker = 999111
    -- Ensure issecretvalue flags both 999111 and 999222 and the secret cast name.
    sb.st.api.is_secret = function(v)
        return v == 999111 or v == 999222 or v == "SECRET_CAST_NAME"
    end
    local T, ui = sb.ST, sb.st.hunter_ui
    T.HUNTER.post_init(T)
    T.interfaces_are_initialised = true
    -- Note: build-time census in bars_state stays intact because secret_bar is nil at init.
    eq(ui.cast_frame.secret_bar, nil, "Z4: secret_bar is NOT created eagerly at init")
    T.HUNTER.on_bar_update(T, "ranged")
    check(ui.cast_frame.secret_bar ~= nil, "Z4: secret_bar is created lazily on restricted Forever cast")
    eq(ui.cast_frame.shown, true, "Z4: cast frame shows during restricted cast")
    eq(ui.cast_frame.secret_bar.shown, true, "Z4: secret_bar shows during restricted cast")
    eq(ui.cast_frame.secret_bar.timer_duration, dur_handle, "Z4: secret_bar received LuaDurationObject")
    eq(ui.cast_frame.secret_bar.text.text, "SECRET_CAST_NAME", "Z4: raw cast name passed to SetText")
    eq(ui.cast_frame.bar.shown, false, "Z4: numeric bar hidden while secret_bar renders")

    -- Ending the secret cast hides both frame and secret_bar.
    secret_cast.active = false
    T.HUNTER.on_bar_update(T, "ranged")
    eq(ui.cast_frame.shown, false, "Z4: cast frame hides when secret cast ends")
    eq(ui.cast_frame.secret_bar.shown, false, "Z4: secret_bar hides when secret cast ends")
end

do
    -- Z4b: compat's UnitCastingInfo already folds a secret cast payload to nil,
    -- so this pins the guard inside read_live_cast itself: a caller handing it a
    -- secret identity must get the window face, never a compare/format of it.
    local secret = "<z4b secret>"
    local sb = build_ui({ ranged_start = -1.6, ranged_speed = 2, now = 0 })
    sb.secret_marker = secret
    local T, ui = sb.ST, sb.st.hunter_ui
    local real_casting_spell = sb.st.api.UnitCastingSpell
    sb.st.api.UnitCastingSpell = function()
        return secret, secret, -0.5, 1.5
    end
    T.HUNTER.post_init(T)
    T.interfaces_are_initialised = true
    local ok, err = pcall(T.HUNTER.on_bar_update, T, "ranged")
    sb.st.api.UnitCastingSpell = real_casting_spell
    check(ok, "Z4b: a secret live-cast identity does not throw (" .. tostring(err) .. ")")
    check(ui.cast_frame.text.text == nil
        or string.find(tostring(ui.cast_frame.text.text), secret, 1, true) == nil,
        "Z4b: the secret cast name is never formatted into the label")
    eq(ui.cast_frame.height, 8, "Z4b: the identity-unknown cast falls back to the window face")

    -- Z4c (review fix): a legitimately ABSENT spell_id (older classic payloads
    -- fold it to nil) with a readable name is a normal cast, never "restricted".
    sb.live_cast = nil
    sb.st.api.UnitCastingSpell = function()
        return "Steady Shot", nil, -0.5, 1.5
    end
    local ok2, err2 = pcall(T.HUNTER.on_bar_update, T, "ranged")
    sb.st.api.UnitCastingSpell = real_casting_spell
    check(ok2, "Z4c: an id-less classic cast does not throw (" .. tostring(err2) .. ")")
    eq(ui.cast_frame.text.text, "Steady Shot 1.5", "Z4c: an absent spell_id still paints its named cast")
    check(ui.cast_frame.height == 15, "Z4c: the id-less cast draws the cast face, not the window strip")
end

do
    -- Z5: Expanded Hunter Aspect IDs (Hawk ranks 14318..25296 and Wild 20043).
    local sb = build_ui({ project = 18, now = 1.0 })
    local T, ui = sb.ST, sb.st.hunter_ui
    T.HUNTER.post_init(T)
    T.interfaces_are_initialised = true
    sb.st.api.UnitAuraRaw = function(_, index)
        if index == 1 then
            return "Aspect of the Hawk", nil, nil, nil, 0, 0, nil, nil, nil, 14318, false
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    T.HUNTER.on_bar_update(T, "ranged")
    eq(ui.aspect_icon.shown, true, "Z5: Aspect of the Hawk rank 14318 shows")
    eq(ui.aspect_icon.tex.texture, "icon_14318", "Z5: Aspect of the Hawk rank 14318 texture set")

    sb.now = 2.0
    sb.st.api.UnitAuraRaw = function(_, index)
        if index == 1 then
            return "Aspect of the Wild", nil, nil, nil, 0, 0, nil, nil, nil, 20043, false
        end
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
    end
    T.HUNTER.on_bar_update(T, "ranged")
    eq(ui.aspect_icon.shown, true, "Z5: Aspect of the Wild rank 20043 shows")
    eq(ui.aspect_icon.tex.texture, "icon_20043", "Z5: Aspect of the Wild rank 20043 texture set")
end

do
    -- Z6: the SPELL_RANGE_CHECK_UPDATE cache (main.lua's spell_range_cache) is
    -- preferred over the per-frame IsSpellInRange poll, and only while fresh.
    -- Forever keys the probes by spell NAME (the classic globals are absent),
    -- so the cache keys are names here. The poll is counted on the api table:
    -- compat captures the client global at load, so re-assigning the env global
    -- later would prove nothing.
    local sb = build_ui({ project = 18, has_target = true })
    local T, ui = sb.ST, sb.st.hunter_ui
    T.HUNTER.post_init(T)
    sb.now = 100
    sb.st.api.get_time = function() return sb.now end
    local polled = 0
    local polled_auto_shot = 0
    local real_poll = sb.st.api.IsSpellInRange
    sb.st.api.IsSpellInRange = function(spell, ...)
        polled = polled + 1
        if spell == ui.auto_shot_token or spell == 75 then
            polled_auto_shot = polled_auto_shot + 1
        end
        return real_poll(spell, ...)
    end
    ui.auto_shot_token = ui.auto_shot_token or "Auto Shot"
    T.spell_range_cache = { [ui.auto_shot_token] = { in_range = true, at = sb.now } }
    local band = ui.spell_range_band()
    eq(band, "ranged", "Z6: a fresh Auto Shot in-range answer paints the ranged band")
    eq(polled_auto_shot, 0, "Z6: the fresh cache answer means Auto Shot is never polled")
    T.spell_range_cache = { [ui.auto_shot_token] = { in_range = 1, at = sb.now } }
    polled = 0
    ui.spell_range_band()
    check(polled > 0, "Z6: a non-boolean cached answer is ignored (only plain booleans store)")
    T.spell_range_cache = { [ui.auto_shot_token] = { in_range = true, at = sb.now } }
    polled = 0
    sb.now = sb.now + 5
    ui.spell_range_band()
    check(polled > 0, "Z6: past the freshness window the poll resumes")
    T.spell_range_cache = { [ui.auto_shot_token] = { in_range = true, at = sb.now - 5 } }
    polled = 0
    ui.spell_range_band()
    check(polled > 0, "Z6: a stale entry is ignored (same window as the swing cache)")
end

--=========================================================================================
-- Proc-alert group feed (2026-12-13): Counterattack usable probe (gather ->
-- guide input arm + alert state + HUD glow key) and the three-state pet entry
-- (MEND <=20% urgent tier / SUMMON no-pet / REVIVE dead) with the Lone Wolf
-- tri-state suppression, all read from hunter_ui's published pet fields.
--=========================================================================================
do
    local sb = build({})
    local ST = sb.ST
    local gathered = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(gathered.counterattack_usable, nil,
        "alert CA: a client that cannot answer usable publishes nil (unknown)")
    eq(ST.counterattack_usable, nil, "alert CA: producer state stays nil on unknown")
    sb.st.api.IsSpellUsable = function(query)
        if query == "Counterattack" then return true end
        return false
    end
    gathered = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(gathered.counterattack_usable, true,
        "alert CA: usable probe publishes the guide input arm")
    eq(ST.counterattack_usable, true, "alert CA: usable probe publishes the producer state")
    local state = ST.HUNTER.get_alert_state(ST, 0)
    check(state ~= nil and state.transient ~= nil
        and state.transient.key == "counterattack" and state.transient.held == true,
        "alert CA: usable publishes the held Zone T entry (no invented duration)")
    sb.st.api.IsSpellUsable = function() return false end
    gathered = ST.HUNTER.gather_guide_inputs(ST, {})
    eq(gathered.counterattack_usable, nil, "alert CA: usable drop clears the guide arm")
    eq(ST.HUNTER.get_alert_state(ST, 0), nil,
        "alert CA: usable drop clears the alert entry (edge->cast/drop clearing)")
    local hud_on = ST.HUNTER.get_hud_state(ST, { key = "counterattack" }, 0)
    check(hud_on.glow ~= true, "alert CA: HUD glow key dark while not usable")
    ST.counterattack_usable = true
    local hud_glow = ST.HUNTER.get_hud_state(ST, { key = "counterattack" }, 0)
    eq(hud_glow.glow, true, "alert CA: HUD glow key lit while usable")
    ST.counterattack_usable = nil
end

do
    local fake_ui = { pet_low_state = nil, pet_low_pct = nil, mend_texture = "icon_mend" }
    local sb = build({ st_extras = { hunter_ui = fake_ui } })
    local ST = sb.ST
    local function reset_verdict()
        ST.HUNTER.lone_wolf_latched = nil
        ST.HUNTER.lone_wolf_retry_at = nil
    end
    local function mend_entry()
        local state = ST.HUNTER.get_alert_state(ST, 100)
        if state ~= nil and state.persistent ~= nil then
            return state.persistent[1]
        end
        return nil
    end
    -- MEND urgent tier: producer "low" AND pct <= 0.20 (boundary inclusive).
    fake_ui.pet_low_state, fake_ui.pet_low_pct = "low", 0.20
    local entry = mend_entry()
    check(entry ~= nil and entry.key == "mend" and entry.text == "20%",
        "alert mend: pct exactly 0.20 shows (producer <= semantics)")
    eq(entry ~= nil and entry.icon or nil, "icon_mend",
        "alert mend: icon rides the published mend texture")
    fake_ui.pet_low_pct = 0.21
    eq(mend_entry(), nil, "alert mend: pct 0.21 is badge-tier only, alert stays hidden")
    fake_ui.pet_low_pct = nil
    eq(mend_entry(), nil, "alert mend: nil pct never reads low (hidden, never fake)")
    fake_ui.pet_low_state, fake_ui.pet_low_pct = "healthy", 0.9
    eq(mend_entry(), nil, "alert mend: healthy publishes nothing")
    -- SUMMON: no_pet + affirmatively not Lone Wolf.
    fake_ui.pet_low_state, fake_ui.pet_low_pct = "no_pet", nil
    sb.st.api.is_spell_known_state = function() return false, "not_known" end
    reset_verdict()
    entry = mend_entry()
    check(entry ~= nil and entry.key == "summon" and entry.spell_id == 883,
        "alert summon: no_pet + not-known shows SUMMON PET (Call Pet 883)")
    -- SUMMON suppressed when Lone Wolf is affirmatively known.
    sb.st.api.is_spell_known_state = function() return true, "known" end
    reset_verdict()
    eq(mend_entry(), nil, "alert summon: Lone Wolf known suppresses (no false alarm)")
    -- SUMMON hidden while the verdict is unknown (fail-closed).
    sb.st.api.is_spell_known_state = function() return false, "unknown" end
    reset_verdict()
    eq(mend_entry(), nil, "alert summon: unknown verdict hides (fail-closed tri-state)")
    -- REVIVE: dead pet, same suppression rule.
    sb.st.api.is_spell_known_state = function() return false, "not_known" end
    reset_verdict()
    fake_ui.pet_low_state, fake_ui.pet_low_pct = "dead", 0
    entry = mend_entry()
    check(entry ~= nil and entry.key == "revive" and entry.spell_id == 982,
        "alert revive: dead pet shows REVIVE PET (982) when not Lone Wolf")
    sb.st.api.is_spell_known_state = function() return true, "known" end
    reset_verdict()
    eq(mend_entry(), nil, "alert revive: Lone Wolf known suppresses identically")
    -- Master gate: the badge toggle governs both surfaces.
    sb.st.api.is_spell_known_state = function() return false, "not_known" end
    reset_verdict()
    fake_ui.pet_low_state, fake_ui.pet_low_pct = "low", 0.10
    sb.class_db.hunter_pet_low_badge_enabled = false
    eq(mend_entry(), nil, "alert mend: badge gate off hides the alert too (one toggle)")
    sb.class_db.hunter_pet_low_badge_enabled = nil
    check(mend_entry() ~= nil, "alert mend: gate back on re-shows the urgent entry")
    -- Mutual exclusion: exactly one persistent entry per state (never two rows).
    local state = ST.HUNTER.get_alert_state(ST, 100)
    check(state ~= nil and state.persistent ~= nil and #state.persistent == 1,
        "alert pet: exactly one Zone P entry at a time")
end

if failures == 0 then
    print("PASS  hunter_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  hunter_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end