-- tests/swing_source_state.lua: offline tests for the WoW Forever swing engine
-- (swing_source.lua). Sandbox-loads the module with fake CallbackHandler / frame /
-- timer / Enum / UnitAttackSpeed stubs and drives the exact event shapes main.lua
-- consumes, so the callback contract, supersession and attack-speed rescale are
-- pinned without a client.
--
-- Sections 8-11 extend the Forever-path hardening for the 1.60.1 release:
--   8. UnitAttackSpeed shapes on a live cycle (nil / zero / throwing / missing
--      reader keep the schedule, never throw).
--   9. Classic families (ERA, WRATH, RETAIL) stay inert even with an approving
--      event probe: the FOREVER family gate dominates the probe.
--  10. Family mapping (project 18, interface 16001 -> FOREVER) plus the C_Spell
--      unknown-id fallback behind the real compat.lua (highest known wins,
--      all-unknown resolves nil so callers keep their rank-1 fallback).
--  11. Enum-absent numeric fallback for the swing-type mapping.
--  12. H5 observability: payload-reject / speed-read-keep counters, the one-time
--      sustained-reject notice, and the /st diag text.
--  13. B1 idle nil-shape: no cycle returns (nil, nil, nil) like
--      main.lua's make_swing_stub(); a live cycle still reports its triple.
--  14. B2 WEAPON_SLOT_CHANGED: re-times live cycles, clears invalidated hands
--      with STOP traffic, never counts a reject, probe-gated registration.
--  15. B3 UNIT_ATTACK_SPEED unit filter: non-player units ignored, player/nil
--      re-read, RegisterUnitEvent used when the frame offers it.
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

-- Fake clock and timer queue -------------------------------------------------------------
local clock = 0
local timers = {}
local function advance(seconds)
    clock = clock + seconds
    local ran = true
    while ran do
        ran = false
        for i = 1, #timers do
            local t = timers[i]
            if t and t.due <= clock then
                timers[i] = nil
                ran = true
                t.fn()
            end
        end
    end
end

-- Fake CallbackHandler registry: Fire records every call and forwards function
-- callbacks as (eventname, ...) like the real CallbackHandler does.
local fired = {}
local registered = {}
local registry = {}
function registry:RegisterCallback(event, cb)
    registered[event] = cb
end
function registry:Fire(event, ...)
    fired[#fired + 1] = { event = event, a = { ... } }
    local cb = registered[event]
    if cb then cb(event, ...) end
end

-- Fake engine frame ----------------------------------------------------------------------
local frame = nil
local frame_events = {}
local frame_unit_events = {}
local function make_frame(events, unit_events)
    events = events or frame_events
    unit_events = unit_events or frame_unit_events
    local f = {}
    function f:RegisterEvent(name) events[#events + 1] = name end
    function f:RegisterUnitEvent(name, unit)
        events[#events + 1] = name
        unit_events[#unit_events + 1] = { name = name, unit = unit }
    end
    function f:UnregisterEvent() end
    function f:SetScript(script, fn) self.scripts = self.scripts or {}; self.scripts[script] = fn end
    function f:Hide() end
    return f
end

-- Sandbox -------------------------------------------------------------------------------
local env = {}
for k, v in pairs(_G) do env[k] = v end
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
env.LibStub = function(major)
    if major == "CallbackHandler-1.0" then
        return { New = function(_, target) return registry end }
    end
    return {}
end
env.CreateFrame = function() frame = make_frame(); return frame end
env.C_Timer = {
    After = function(delay, fn)
        timers[#timers + 1] = { due = clock + delay, fn = fn }
    end,
}
env.Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } }
env.UnitAttackSpeed = function() return 2.6, nil, nil end
env.GetTime = function() return clock end
-- A-1 restricted-value sentinel: a secret number passes every type() check and raises on
-- the first comparison, so the fixture can hand the engine a real secret-shaped payload.
-- Every other value is not secret (the module's probe reads this stub at load).
local SECRET = {}
env.issecretvalue = function(value) return value == SECRET end

local notices = {}
local st = {
    family = "FOREVER",
    api = { get_time = function() return clock end },
    utils = { print_msg = function(message) notices[#notices + 1] = tostring(message) end },
}

local mod = assert(loadfile(ROOT .. "swing_source.lua"))
setfenv(mod, env)
local ok, err = pcall(function() mod("SwedgeTimer", st) end)
check(ok, "swing_source.lua loads under the sandbox (" .. tostring(err) .. ")")

local src = st.swing_source
check(type(src) == "table", "st.swing_source exists")
eq(src.available, true, "available on FOREVER when the event probe is missing")
check(type(frame) == "table", "engine frame created")
check(frame.scripts ~= nil and frame.scripts.OnEvent ~= nil, "engine frame has an OnEvent script")
eq(#frame_events, 5, "engine registers exactly five events")
eq(table.concat(frame_events, ","),
    "PLAYER_SWING,UNIT_ATTACK_SPEED,WEAPON_SLOT_CHANGED,PLAYER_IN_COMBAT_CHANGED,PLAYER_ENTERING_WORLD",
    "engine registers exactly the five engine events, in order")
eq(#frame_unit_events, 1, "exactly one event uses the unit-filtered registration")
eq(frame_unit_events[1].name, "UNIT_ATTACK_SPEED", "the unit-filtered event is UNIT_ATTACK_SPEED")
eq(frame_unit_events[1].unit, "player", "the unit filter is the player unit")

local function fire(event, ...)
    frame.scripts.OnEvent(frame, event, ...)
end
local function count_event(name)
    local n = 0
    for i = 1, #fired do
        if fired[i].event == name then n = n + 1 end
    end
    return n
end
local function last_event()
    return fired[#fired]
end

-- 1) PLAYER_SWING => SWING_TIMER_START(speed, expiration, hand) -------------------------
fire("PLAYER_SWING", 2.6, 0)
eq(last_event().event, "SWING_TIMER_START", "PLAYER_SWING fires SWING_TIMER_START")
eq(last_event().a[1], 2.6, "START arg1 is the swing duration")
eq(last_event().a[2], clock + 2.6, "START arg2 is the expiration")
eq(last_event().a[3], "mainhand", "START arg3 is the hand")

local speed, expiration, start_time = src:SwingTimerInfo("mainhand")
eq(speed, 2.6, "SwingTimerInfo speed while swinging")
eq(expiration, 0 + 2.6, "SwingTimerInfo expiration while swinging")
eq(start_time, 0, "SwingTimerInfo start while swinging")

-- 2) A newer swing supersedes the scheduled stop ----------------------------------------
advance(2.0) -- t=2.0
fire("PLAYER_SWING", 2.6, 0) -- second cycle: expiration 4.6, stop due 4.7
eq(count_event("SWING_TIMER_START"), 2, "second swing fires a second START")
advance(0.8) -- t=2.8: first stop timer (due 2.7) runs, must be a no-op
eq(count_event("SWING_TIMER_STOP"), 0, "superseded stop timer does not fire STOP")
advance(2.0) -- t=4.8: second stop timer (due 4.7) runs for the live cycle
eq(count_event("SWING_TIMER_STOP"), 1, "current stop timer fires STOP once")

speed, expiration, start_time = src:SwingTimerInfo("mainhand")
eq(speed, nil, "B1: idle SwingTimerInfo returns the nil-shape (speed)")
eq(expiration, nil, "B1: idle SwingTimerInfo returns the nil-shape (expiration)")
eq(start_time, nil, "B1: idle SwingTimerInfo returns the nil-shape (start)")
eq(src:SwingTimerInfo("offhand"), nil, "B1: an untouched hand is nil-shaped too")

-- 3) UNIT_ATTACK_SPEED rescales the REMAINING time proportionally -----------------------
fire("PLAYER_SWING", 2.6, 0) -- t=4.8: expiration 7.4
advance(1.2) -- t=6.0
env.UnitAttackSpeed = function() return 1.3 end
fire("UNIT_ATTACK_SPEED")
eq(last_event().event, "SWING_TIMER_UPDATE", "UNIT_ATTACK_SPEED fires SWING_TIMER_UPDATE")
eq(last_event().a[1], 1.3, "UPDATE arg1 is the new speed")
eq(last_event().a[2], 6.0 + (7.4 - 6.0) * (1.3 / 2.6), "UPDATE arg2 scales the remaining time")
eq(last_event().a[3], "mainhand", "UPDATE arg3 is the hand")

-- 4) Leaving combat ends the cycle exactly once -----------------------------------------
fire("PLAYER_IN_COMBAT_CHANGED", false)
eq(last_event().event, "SWING_TIMER_STOP", "combat exit fires STOP")
eq(last_event().a[1], "mainhand", "combat-exit STOP carries the hand")
eq(count_event("SWING_TIMER_STOP"), 2, "combat-exit STOP is the second STOP overall")
advance(2.0) -- t=8.0: the cycle's old stop timer fires against a cleared cycle
eq(count_event("SWING_TIMER_STOP"), 2, "cleared cycle does not produce a second STOP")

-- 5) SWING_TIMER_INFO_INITIALIZED fires on EVERY world entry (2026-12-17:
-- mirrors the classic lib; the once-per-session latch could fire before
-- main.lua registered and strand the engine behind the inert stub).
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_ENTERING_WORLD")
eq(count_event("SWING_TIMER_INFO_INITIALIZED"), 2, "INFO_INITIALIZED fires once per world entry (2 PEWs = 2 fires)")

-- 6) Swing type mapping and malformed payloads ------------------------------------------
fire("PLAYER_SWING", 2.0, 1)
eq(last_event().a[3], "offhand", "swing type 1 maps to offhand")
fire("PLAYER_SWING", 2.0, 2)
eq(last_event().a[3], "ranged", "swing type 2 maps to ranged")
local before = #fired
local notices_before_first_reject = #notices
fire("PLAYER_SWING", 2.0, 9)
eq(#fired, before, "unknown swing type is ignored")
-- A-1 (2026-11-06 HIGH): one rejected payload used to be completely silent (the chat
-- notice only fired after 5 s of sustained rejects in combat), so a single dropped shot
-- looked exactly like "the shot was consumed". The FIRST reject is now announced once
-- per session, and the counters stay in /st diag.
eq(#notices, notices_before_first_reject + 1,
    "A-1: the first rejected payload is announced once per session")
check(type(notices[#notices]) == "string" and notices[#notices]:find("rejected", 1, true) ~= nil,
    "A-1: the first-reject notice names the rejection")
eq(src.stats.first_reject_notice_shown, true, "A-1: the first-reject notice is latched")
-- A malformed duration on a KNOWN hand is not dropped any more: the cycle is recovered
-- from the equipped speed (the payload only repeats what the client already reports).
env.UnitAttackSpeed = function() return 2.6, nil, nil end -- the equipped mainhand speed
fire("PLAYER_SWING", 0, 0)
eq(#fired, before + 1, "A-1: zero duration recovers the cycle instead of dropping the shot")
eq(last_event().a[1], 2.6, "A-1: the recovered cycle uses the equipped mainhand speed")
fire("PLAYER_SWING", "x", 0)
eq(#fired, before + 2, "A-1: a non-numeric duration recovers too")
eq(last_event().a[1], 2.6, "A-1: the non-numeric recovery keeps the equipped speed")
fire("PLAYER_SWING", 0, 9)
eq(#fired, before + 2, "A-1: an unknown type has no hand to recover, so it is still dropped")

-- 7) Event probe gating ------------------------------------------------------------------
-- swing_source.lua gates itself on C_EventUtils.IsEventValid (falling back to the FOREVER
-- family when the probe is absent). Two extra sandbox loads pin both probe directions:
-- rejected events must leave the engine inert, and a selective probe must register only
-- the approved event.
local function load_with_probe(probe)
    local probe_frames, probe_events = 0, {}
    local env2 = {}
    for k, v in pairs(_G) do env2[k] = v end
    env2.LibStub = function(major)
        if major == "CallbackHandler-1.0" then
            return { New = function()
                return { RegisterCallback = function() end,
                         UnregisterCallback = function() end,
                         Fire = function() end }
            end }
        end
        return {}
    end
    env2.CreateFrame = function()
        probe_frames = probe_frames + 1
        return make_frame(probe_events, {})
    end
    env2.C_Timer = { After = function() end }
    env2.Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } }
    env2.UnitAttackSpeed = function() return 2.6 end
    env2.GetTime = function() return 0 end
    env2.C_EventUtils = { IsEventValid = probe }
    local st2 = { family = "FOREVER", api = { get_time = function() return 0 end } }
    local mod2 = assert(loadfile(ROOT .. "swing_source.lua"))
    setfenv(mod2, env2)
    local loaded, err2 = pcall(function() mod2("SwedgeTimer", st2) end)
    return st2, probe_frames, probe_events, loaded, err2
end

local st_reject, reject_frames, reject_events, reject_ok, reject_err =
    load_with_probe(function() return false end)
check(reject_ok, "probe-reject sandbox: swing_source.lua loads (" .. tostring(reject_err) .. ")")
eq(st_reject.swing_source.available, false, "probe rejecting PLAYER_SWING: engine unavailable")
eq(reject_frames, 0, "probe-reject: no engine frame created")
eq(#reject_events, 0, "probe-reject: no event registered")

local st_sel, sel_frames, sel_events = load_with_probe(function(name)
    return name == "PLAYER_SWING"
end)
eq(st_sel.swing_source.available, true, "probe approving PLAYER_SWING: engine available")
eq(sel_frames, 1, "selective probe: engine frame created")
eq(table.concat(sel_events, ","), "PLAYER_SWING",
    "selective probe: only the approved event is registered")

-- 8) UnitAttackSpeed shapes on a live cycle -------------------------------------------
-- main.lua:654 check_weapons reads through the compat wrapper (nil-safe via or 0),
-- but this engine reads the raw global. Every non-usable shape - all-nil (weapon
-- removed), all-zero, a throwing reader, a missing reader - must keep the in-flight
-- cycle on its scheduled speed instead of throwing or rescaling.
fire("PLAYER_SWING", 2.6, 0) -- fresh mainhand cycle, expiration clock + 2.6
local shape_speed, shape_expiration = src:SwingTimerInfo("mainhand")
eq(shape_speed, 2.6, "attack-speed shapes: the cycle starts at the payload speed")
local updates_before_shapes = count_event("SWING_TIMER_UPDATE")
local function check_shape_keeps_schedule(label)
    local s, e = src:SwingTimerInfo("mainhand")
    eq(s, 2.6, "attack-speed shapes: " .. label .. " keeps the scheduled speed")
    eq(e, shape_expiration, "attack-speed shapes: " .. label .. " keeps the scheduled expiration")
    eq(count_event("SWING_TIMER_UPDATE"), updates_before_shapes,
        "attack-speed shapes: " .. label .. " fires no update")
end

env.UnitAttackSpeed = function() return nil end
check(pcall(fire, "UNIT_ATTACK_SPEED"), "attack-speed shapes: an all-nil read does not throw")
check_shape_keeps_schedule("an all-nil read")

env.UnitAttackSpeed = function() return 0, 0, 0 end
check(pcall(fire, "UNIT_ATTACK_SPEED"), "attack-speed shapes: an all-zero read does not throw")
check_shape_keeps_schedule("an all-zero read")

env.UnitAttackSpeed = function() error("attack-speed reader threw") end
check(pcall(fire, "UNIT_ATTACK_SPEED"), "attack-speed shapes: a throwing reader does not throw")
check_shape_keeps_schedule("a throwing reader")

env.UnitAttackSpeed = nil
check(pcall(fire, "UNIT_ATTACK_SPEED"), "attack-speed shapes: a missing reader does not throw")
check_shape_keeps_schedule("a missing reader")

env.UnitAttackSpeed = function() return 2.6, nil, nil end -- restore the honest partial shape

-- 9) Classic families stay inert ------------------------------------------------------
-- The engine must report itself unavailable on every non-FOREVER family however the
-- event probe answers: the family gate dominates, so a classic client never arms a
-- second engine next to the vendored library (or the inert stand-in on Retail).
local function load_with_family(family, probe)
    local inert_frames, inert_events = 0, {}
    local envF = {}
    for k, v in pairs(_G) do envF[k] = v end
    envF.LibStub = function(major)
        if major == "CallbackHandler-1.0" then
            return { New = function()
                return { RegisterCallback = function() end,
                         UnregisterCallback = function() end,
                         Fire = function() end }
            end }
        end
        return {}
    end
    envF.CreateFrame = function()
        inert_frames = inert_frames + 1
        return make_frame(inert_events, {})
    end
    envF.C_Timer = { After = function() end }
    envF.Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } }
    envF.UnitAttackSpeed = function() return 2.6 end
    envF.GetTime = function() return 0 end
    if probe then
        envF.C_EventUtils = { IsEventValid = probe }
    end
    local stF = { family = family, api = { get_time = function() return 0 end } }
    local modF = assert(loadfile(ROOT .. "swing_source.lua"))
    setfenv(modF, envF)
    local loaded, errF = pcall(function() modF("SwedgeTimer", stF) end)
    return stF, inert_frames, inert_events, loaded, errF
end

for _, family in ipairs({ "WRATH", "ERA", "RETAIL" }) do
    local stF, framesF, eventsF, loadedF, errF = load_with_family(family, nil)
    check(loadedF, family .. " sandbox: swing_source.lua loads (" .. tostring(errF) .. ")")
    eq(stF.swing_source.available, false, family .. ": engine unavailable without a probe")
    eq(framesF, 0, family .. ": no engine frame created")
    eq(#eventsF, 0, family .. ": no event registered")
end
do
    -- An approving probe must not arm the engine off-family either.
    local stW, framesW, eventsW, loadedW, errW = load_with_family("WRATH", function() return true end)
    check(loadedW, "wrath probe-approving sandbox: swing_source.lua loads (" .. tostring(errW) .. ")")
    eq(stW.swing_source.available, false, "wrath: an approving probe still leaves the engine unavailable")
    eq(framesW, 0, "wrath: an approving probe still creates no engine frame")
    eq(#eventsW, 0, "wrath: an approving probe still registers no event")
end
do
    -- 9b) A REFUSED secret probe is contained. issecretvalue can raise under a
    -- restricted-taint caller on Forever; the engine must ask compat's throw-aware
    -- api.is_secret and degrade to "no update", never let the throw escape OnEvent.
    -- Fresh sandbox: the probe is installed BEFORE the module loads (the module
    -- captures canaccessvalue at load, not issecretvalue itself).
    local refused = {}
    local envF = {}
    for k, v in pairs(_G) do envF[k] = v end
    envF.canaccessvalue = function(value)
        if value == refused then return false end
        return true
    end
    local firedF, frameF = {}, nil
    envF.LibStub = function(major)
        if major == "CallbackHandler-1.0" then
            return { New = function(_, target)
                return { RegisterCallback = function() end, UnregisterCallback = function() end,
                         Fire = function(_, name, ...)
                             firedF[#firedF + 1] = { event = name, a = { ... } }
                         end }
            end }
        end
        return {}
    end
    envF.CreateFrame = function() frameF = make_frame({}, {}); return frameF end
    envF.C_Timer = { After = function() end }
    envF.Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } }
    envF.UnitAttackSpeed = function() return 2.6 end
    envF.GetTime = function() return 0 end
    envF.issecretvalue = function(value)
        if value == refused then error("secret probe refused") end
        return false
    end
    local stF = { family = "FOREVER", api = { get_time = function() return 0 end } }
    -- compat's throw-aware probe, exactly as compat defines it.
    stF.api.is_secret = function(value)
        local probed, answer = pcall(envF.issecretvalue, value)
        return (not probed) or answer == true
    end
    local modF = assert(loadfile(ROOT .. "swing_source.lua"))
    setfenv(modF, envF)
    local loadedF, errF = pcall(function() modF("SwedgeTimer", stF) end)
    check(loadedF and frameF ~= nil and frameF.scripts.OnEvent ~= nil,
        "refused-probe sandbox: swing_source.lua loads (" .. tostring(errF) .. ")")
    local ok_swing = pcall(frameF.scripts.OnEvent, frameF, "PLAYER_SWING", refused, 0)
    check(ok_swing, "a refused secret probe on PLAYER_SWING does not throw")
    -- A restricted duration on a known hand recovers the cycle from the equipped
    -- speed (A-1) - it never swallows the shot, and it never compares the secret.
    local startsF, start_speed = 0, nil
    for i = 1, #firedF do
        if firedF[i].event == "SWING_TIMER_START" then
            startsF = startsF + 1
            start_speed = firedF[i].a[1]
        end
    end
    eq(startsF, 1, "a refused probe still times the swing from the equipped speed")
    eq(start_speed, 2.6, "the recovered duration is the equipped speed, never the refused value")
end

-- 10) Family mapping and the C_Spell unknown-id fallback ------------------------------
-- swing_source.lua trusts st.family from compat.lua, so the 16001 -> FOREVER mapping
-- (interface fallback and project 18) is pinned here against the real compat.lua,
-- together with the rank-resolution fallback the Forever spell DB must satisfy: the
-- highest known id wins, and an all-unknown table resolves nil so every caller keeps
-- its rank-1 fallback instead of prompting an unknown spell.
local function load_compat(envC)
    local stC = {}
    local modC = assert(loadfile(ROOT .. "compat.lua"))
    setfenv(modC, envC)
    local loaded, errC = pcall(function() modC("SwedgeTimer", stC) end)
    return stC, loaded, errC
end
local function compat_env(opts)
    opts = opts or {}
    local e = {}
    for k, v in pairs(_G) do e[k] = v end
    e._G = e -- compat.lua reads several legacy globals through _G
    e.WOW_PROJECT_CLASSIC = 2
    e.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    e.WOW_PROJECT_WRATH_CLASSIC = 11
    e.WOW_PROJECT_CATACLYSM_CLASSIC = 14
    e.WOW_PROJECT_MISTS_CLASSIC = 19
    e.WOW_PROJECT_MAINLINE = 1
    e.WOW_PROJECT_CAMELOT = 18
    e.WOW_PROJECT_ID = opts.project
    if opts.interface then
        e.GetBuildInfo = function() return "1.60.1", "00000", "today", opts.interface end
    end
    if opts.spell_db then
        local db = opts.spell_db
        e.C_Spell = {
            GetSpellInfo = function(id)
                if db[id] then
                    return { name = "Spell " .. tostring(id), originalIconID = 1,
                             castTime = 0, minRange = 0, maxRange = 0, spellID = id }
                end
                return nil
            end,
        }
    end
    return e
end

do
    local stF, loadedF, errF = load_compat(compat_env({ project = 18,
        spell_db = { [25286] = true, [9881] = true } }))
    check(loadedF, "forever compat sandbox: compat.lua loads (" .. tostring(errF) .. ")")
    eq(stF.family, "FOREVER", "forever: project 18 maps to FOREVER")
    eq(stF.is_mainline, true, "forever: a Mainline-code client")
    eq(stF.gcd_probe_spell_id, 61304, "forever: gcd probe is 61304")
    eq(stF.api.get_family_spell_id({ 47450, 30324, 29707, 25286, 78 }), 25286,
        "forever C_Spell DB: HS resolves to the highest known id")
    eq(stF.api.get_family_spell_id({ [25286] = true, [47450] = true }), 25286,
        "forever C_Spell DB: lookup-table form resolves to the highest known id")
    eq(stF.api.get_family_spell_id({ 47450, 26996 }), nil,
        "forever C_Spell DB: all-unknown ids resolve nil (callers keep rank-1)")
end
do
    local stF, loadedF, errF = load_compat(compat_env({ interface = 16001 }))
    check(loadedF, "16001 compat sandbox: compat.lua loads (" .. tostring(errF) .. ")")
    eq(stF.family, "FOREVER", "legacy 16001: interface fallback maps to FOREVER, not ERA")
    eq(stF.interface_number, 16001, "legacy 16001: interface number recorded")
    eq(stF.is_mainline, true, "legacy 16001: mainline-code client")
    eq(stF.gcd_probe_spell_id, 61304, "legacy 16001: gcd probe is 61304")
end
do
    local stE, loadedE, errE = load_compat(compat_env({ interface = 11509 }))
    check(loadedE, "era compat sandbox: compat.lua loads (" .. tostring(errE) .. ")")
    eq(stE.family, "ERA", "era 11509: interface fallback still maps to ERA")
end
do
    local stW, loadedW, errW = load_compat(compat_env({ project = 11 }))
    check(loadedW, "wrath compat sandbox: compat.lua loads (" .. tostring(errW) .. ")")
    eq(stW.family, "WRATH", "wrath: project 11 still maps to WRATH")
end

-- 11) Enum-absent numeric fallback -----------------------------------------------------
-- hand_for_swing_type prefers Enum.PlayerSwingType but mirrors its MainHand = 0 /
-- OffHand = 1 / Ranged = 2 values numerically, so clients without the Enum table
-- still time every hand.
do
    local enum_keep = env.Enum
    env.Enum = nil
    fire("PLAYER_SWING", 2.0, 0)
    eq(last_event().a[3], "mainhand", "no Enum: swing type 0 still maps to mainhand")
    fire("PLAYER_SWING", 2.0, 1)
    eq(last_event().a[3], "offhand", "no Enum: swing type 1 still maps to offhand")
    fire("PLAYER_SWING", 2.0, 2)
    eq(last_event().a[3], "ranged", "no Enum: swing type 2 still maps to ranged")
    local before_fallback = #fired
    fire("PLAYER_SWING", 2.0, 9)
    eq(#fired, before_fallback, "no Enum: unknown swing type is still ignored")
    fire("PLAYER_SWING", 2.0, "0")
    eq(#fired, before_fallback, "no Enum: non-numeric swing type is still ignored")
    env.Enum = enum_keep
end

-- 12) H5 observability: reject/speed-read counters + the one-time sustained notice -----
-- The recoverable path is counted separately (speed_fallbacks); a payload with no
-- readable fallback speed keeps the pre-2026-11-06 behaviour (dropped, counted).
do
    local stats = src.stats
    check(type(stats) == "table", "H5: the engine exposes its session counters")
    local rejects_before = stats.payload_rejects
    local unknown_before = stats.unknown_swing_type
    local malformed_before = stats.malformed_duration
    -- No readable equipped speed: these payloads really cannot be timed and are dropped.
    env.UnitAttackSpeed = function() return nil end
    env.UnitRangedDamage = nil
    fire("PLAYER_SWING", 2.0, 9)
    fire("PLAYER_SWING", 0, 0)
    fire("PLAYER_SWING", "x", 0)
    eq(stats.payload_rejects, rejects_before + 3, "H5: every rejected payload is counted")
    eq(stats.unknown_swing_type, unknown_before + 1, "H5: unknown swing types are attributed")
    eq(stats.malformed_duration, malformed_before + 2, "H5: malformed durations are attributed")
    env.UnitAttackSpeed = function() return 2.6, nil, nil end

    -- Sustained rejects in combat, with no valid swing for 5+ s: one chat notice ever.
    fire("PLAYER_IN_COMBAT_CHANGED", true)
    clock = clock + 10
    local notices_before = #notices
    fire("PLAYER_SWING", 2.0, 9)
    eq(#notices, notices_before + 1, "H5: sustained combat rejects print one notice")
    check(notices[#notices]:find("rejected PLAYER_SWING", 1, true) ~= nil,
        "H5: the notice names the rejecting feed")
    env.UnitAttackSpeed = function() return nil end
    local rejects_after_sustained = stats.payload_rejects
    fire("PLAYER_SWING", 0, 0)
    eq(#notices, notices_before + 1, "H5: the sustained-reject notice is one-time")
    eq(stats.payload_rejects, rejects_after_sustained + 1,
        "H5: a later unrecoverable payload is still counted")
    eq(stats.reject_notice_shown, true, "H5: the notice state is recorded")
    env.UnitAttackSpeed = function() return 2.6, nil, nil end

    -- Speed-read keeps are counted, and the old cycle keeps its schedule.
    local keeps_before = stats.speed_read_keeps
    local speed_before, expiration_before = src:SwingTimerInfo("mainhand")
    env.UnitAttackSpeed = function() error("attack-speed reader threw") end
    check(pcall(fire, "UNIT_ATTACK_SPEED"), "H5: a throwing speed read still does not throw")
    eq(stats.speed_read_keeps, keeps_before + 1, "H5: the kept speed read is counted")
    local speed_after, expiration_after = src:SwingTimerInfo("mainhand")
    eq(speed_after, speed_before, "H5: a kept speed read leaves the cycle speed alone")
    eq(expiration_after, expiration_before, "H5: a kept speed read leaves the expiration alone")
    env.UnitAttackSpeed = function() return 2.6, nil, nil end

    local text = src:diagnostic_text()
    check(type(text) == "string" and text:find("payload_rejects=", 1, true) ~= nil
        and text:find("speed_read_keeps=", 1, true) ~= nil
        and text:find("valid_swings=", 1, true) ~= nil,
        "H5: /st diag text reports payload, speed and valid-swing counters")
    check(text:find("speed_fallbacks=", 1, true) ~= nil,
        "A-1: /st diag reports the recovered-cycle counter too")
end

-- 13) B1 idle nil-shape ------------------------------------------------------------
-- The engine mirrors main.lua's make_swing_stub(): with no active cycle every hand
-- reports (nil, nil, nil) so init_timers takes the engine_dead idle path instead of
-- seeding a phantom 1 s live cycle. A live cycle still reports its triple.
do
    fire("PLAYER_IN_COMBAT_CHANGED", false) -- drain any live cycle left above
    for _, hand in ipairs({ "mainhand", "offhand", "ranged" }) do
        local s, e, st_ = src:SwingTimerInfo(hand)
        eq(s, nil, "B1: idle " .. hand .. " speed is nil")
        eq(e, nil, "B1: idle " .. hand .. " expiration is nil")
        eq(st_, nil, "B1: idle " .. hand .. " start is nil")
    end
    eq(src:SwingTimerInfo("bogus-hand"), nil, "B1: an unknown hand is nil-shaped too")
    fire("PLAYER_SWING", 2.6, 0)
    local s, e, st_ = src:SwingTimerInfo("mainhand")
    eq(s, 2.6, "B1: a live cycle still reports its speed")
    eq(e, st_ + 2.6, "B1: a live cycle still reports start + speed")
    fire("PLAYER_IN_COMBAT_CHANGED", false) -- back to idle for the next section
    local fh = io.open(ROOT .. "swing_source.lua", "r")
    local text = fh and fh:read("*a") or ""
    if fh then fh:close() end
    check(text:find("make_swing_stub", 1, true) ~= nil
        and text:find("nil, nil, nil", 1, true) ~= nil,
        "B1: the idle comment matches the shipped stub shape")
end

-- 14) B2 WEAPON_SLOT_CHANGED -------------------------------------------------------
-- Mirror Blizzard's swap arm (forever Blizzard_SwingTimer.lua:151-153, 319-330) and the
-- classic lib's equipment path (SwingStart(..., true)): a swap RESTARTS every live cycle
-- at the newly equipped duration (each bar handles the shared event); a hand with no
-- usable speed is cleared with a STOP.
do
    local stops_before = count_event("SWING_TIMER_STOP")
    local updates_before = count_event("SWING_TIMER_UPDATE")
    local rejects_before = src.stats.payload_rejects
    fire("PLAYER_SWING", 2.6, 0) -- live mainhand cycle at the current clock
    fire("PLAYER_SWING", 2.0, 1) -- live offhand cycle at the current clock
    advance(0.5) -- the swap lands mid-cycle: a rescale would differ from a restart
    env.UnitAttackSpeed = function() return 1.3, 2.0, nil end
    fire("WEAPON_SLOT_CHANGED")
    eq(count_event("SWING_TIMER_UPDATE"), updates_before + 2,
        "B2: a swap restarts every live hand")
    local mh_update = fired[#fired - 1]
    local oh_update = fired[#fired]
    eq(mh_update.event, "SWING_TIMER_UPDATE", "B2: the mainhand restart fires UPDATE")
    eq(mh_update.a[1], 1.3, "B2: the mainhand UPDATE carries the equipped speed")
    eq(mh_update.a[2], clock + 1.3, "B2: the mainhand UPDATE restarts a FULL cycle (not a rescale)")
    eq(mh_update.a[3], "mainhand", "B2: the UPDATE names the mainhand")
    eq(oh_update.event, "SWING_TIMER_UPDATE", "B2: the offhand restart fires UPDATE")
    eq(oh_update.a[2], clock + 2.0, "B2: the offhand UPDATE restarts its own full cycle")
    eq(oh_update.a[3], "offhand", "B2: the UPDATE names the offhand")
    eq(src:SwingTimerInfo("mainhand"), 1.3, "B2: the swapped hand runs at the new speed")
    eq(src:SwingTimerInfo("offhand"), 2.0, "B2: the unchanged hand keeps its speed")
    local _, _, mh_start = src:SwingTimerInfo("mainhand")
    eq(mh_start, clock, "B2: the restart re-anchors the cycle start at the swap")
    -- A same-speed swap still restarts the cycles (Blizzard always resets on swap).
    advance(0.5)
    local same_updates = count_event("SWING_TIMER_UPDATE")
    env.UnitAttackSpeed = function() return 1.3, 2.0, nil end
    fire("WEAPON_SLOT_CHANGED")
    eq(count_event("SWING_TIMER_UPDATE"), same_updates + 2,
        "B2: a same-speed swap still restarts both hands")
    eq(fired[#fired - 1].a[2], clock + 1.3,
        "B2: the same-speed mainhand restart is a full cycle from now")
    eq(fired[#fired].a[2], clock + 2.0,
        "B2: the same-speed offhand restart is a full cycle from now")
    env.UnitAttackSpeed = function() return nil, nil, nil end
    fire("WEAPON_SLOT_CHANGED")
    eq(count_event("SWING_TIMER_STOP"), stops_before + 2,
        "B2: removing the weapons stops both live hands")
    local cs, ce, cst = src:SwingTimerInfo("mainhand")
    eq(cs, nil, "B2: a cleared hand speed is nil")
    eq(ce, nil, "B2: a cleared hand expiration is nil")
    eq(cst, nil, "B2: a cleared hand start is nil")
    eq(src.stats.payload_rejects, rejects_before, "B2: a swap-clear counts no reject")
    local traffic_before = #fired
    fire("WEAPON_SLOT_CHANGED")
    eq(#fired, traffic_before, "B2: a swap with no live cycle fires nothing")
    -- A throwing reader keeps the cycle instead of clearing it.
    fire("PLAYER_SWING", 2.6, 0)
    local keeps_before = src.stats.speed_read_keeps
    local ks, ke = src:SwingTimerInfo("mainhand")
    env.UnitAttackSpeed = function() error("attack-speed reader threw") end
    check(pcall(fire, "WEAPON_SLOT_CHANGED"), "B2: a throwing reader does not throw")
    eq(src.stats.speed_read_keeps, keeps_before + 1, "B2: the kept swap read is counted")
    local ks2, ke2 = src:SwingTimerInfo("mainhand")
    eq(ks2, ks, "B2: a kept swap read leaves the cycle speed alone")
    eq(ke2, ke, "B2: a kept swap read leaves the expiration alone")
    fire("PLAYER_IN_COMBAT_CHANGED", false) -- drain for the next section
    env.UnitAttackSpeed = function() return 2.6, nil, nil end -- restore
end

-- B2 world-entry clear: a live cycle is STOPped, never silently dropped.
do
    fire("PLAYER_SWING", 2.6, 0)
    local stops_before = count_event("SWING_TIMER_STOP")
    local info_before = count_event("SWING_TIMER_INFO_INITIALIZED")
    fire("PLAYER_ENTERING_WORLD")
    eq(count_event("SWING_TIMER_STOP"), stops_before + 1,
        "B2: PLAYER_ENTERING_WORLD STOPs a live cycle (never a silent clear)")
    eq(src:SwingTimerInfo("mainhand"), nil, "B2: the world-entry clear leaves no cycle")
    eq(count_event("SWING_TIMER_INFO_INITIALIZED"), info_before + 1,
        "B2: the world-entry clear re-fires INFO_INITIALIZED (every entry)")
end

-- B2 probe-gating: a probe that rejects WEAPON_SLOT_CHANGED never registers it,
-- while frames without RegisterUnitEvent still register UNIT_ATTACK_SPEED.
do
    local _, _, eventsW, loadedW, errW = load_with_probe(function(name)
        return name ~= "WEAPON_SLOT_CHANGED"
    end)
    check(loadedW, "B2 probe sandbox: swing_source.lua loads (" .. tostring(errW) .. ")")
    local found_swap, found_uas = false, false
    for i = 1, #eventsW do
        if eventsW[i] == "WEAPON_SLOT_CHANGED" then found_swap = true end
        if eventsW[i] == "UNIT_ATTACK_SPEED" then found_uas = true end
    end
    check(not found_swap, "B2: probe-absent clients never register WEAPON_SLOT_CHANGED")
    check(found_uas, "B3: frames without RegisterUnitEvent still register UNIT_ATTACK_SPEED")
end

-- 15) B3 UNIT_ATTACK_SPEED unit filter ----------------------------------------------
do
    fire("PLAYER_SWING", 2.6, 0) -- live mainhand cycle at the current clock
    local updates_before = count_event("SWING_TIMER_UPDATE")
    env.UnitAttackSpeed = function() return 1.3 end
    fire("UNIT_ATTACK_SPEED", "target")
    eq(count_event("SWING_TIMER_UPDATE"), updates_before,
        "B3: a non-player unit fires no update")
    eq(src:SwingTimerInfo("mainhand"), 2.6, "B3: a non-player unit leaves the cycle alone")
    fire("UNIT_ATTACK_SPEED", "player")
    eq(count_event("SWING_TIMER_UPDATE"), updates_before + 1,
        "B3: the player unit re-times the cycle")
    env.UnitAttackSpeed = function() return 0.65 end
    fire("UNIT_ATTACK_SPEED")
    eq(count_event("SWING_TIMER_UPDATE"), updates_before + 2,
        "B3: a unit-less call still re-times (direct-call shape)")
    fire("PLAYER_IN_COMBAT_CHANGED", false) -- drain
    env.UnitAttackSpeed = function() return 2.6, nil, nil end -- restore
end

-- 16) A-1 payload resolution: restricted/malformed duration no longer drops the cycle -
-- The Forever client can hand PLAYER_SWING restricted (secret) values: type() answers,
-- every comparison raises. Before this fix a secret duration threw out of the OnEvent
-- handler (uncounted) and one shot was lost. A malformed duration on a known hand is
-- recovered from the equipped speed, because the payload only repeats what the client
-- already reports for that hand.
--
-- NOTE ON SIMULATION: plain Lua has no secret values, so a "secret" here is an ordinary
-- value the issecretvalue stub answers for - it cannot raise on comparison. The guards
-- are therefore pinned two ways: behaviourally (no throw / no invented cycle) AND at
-- source level (the is_restricted/usable_duration calls must exist), because deleting a
-- guard is invisible to behaviour in this sandbox but is exactly the defect.
do
    local fh = io.open(ROOT .. "swing_source.lua", "r")
    local source = fh and fh:read("*a") or ""
    if fh then fh:close() end
    check(source:find("if is_restricted(swing_type) then", 1, true) ~= nil,
        "A-1: the restricted swing-type guard exists before the enum mapping")
    check(source:find("local duration = usable_duration(swing_duration)", 1, true) ~= nil,
        "A-1: the payload duration is normalised through usable_duration")
    check(source:find("if is_secret(value) then", 1, true) ~= nil,
        "A-1: usable_duration refuses a restricted value before any comparison")
    check(source:find("local function read_equipped_speed(hand)", 1, true) ~= nil,
        "A-1: the equipped-speed recovery helper exists")
    check(source:find("stats.speed_fallbacks = stats.speed_fallbacks + 1", 1, true) ~= nil,
        "A-1: the recovered cycle is counted")
end
do
    fire("PLAYER_IN_COMBAT_CHANGED", false) -- start idle
    env.UnitAttackSpeed = function() return 2.6, 1.8, 2.9 end
    env.UnitRangedDamage = nil
    local stats = src.stats
    local fallbacks_before = stats.speed_fallbacks
    local malformed_at_start = stats.malformed_duration

    -- a) A restricted duration: no throw, cycle recovered from the equipped mainhand.
    local starts_before = count_event("SWING_TIMER_START")
    local ok_secret = pcall(fire, "PLAYER_SWING", SECRET, 0)
    check(ok_secret, "A-1: a secret duration never throws out of the engine")
    eq(count_event("SWING_TIMER_START"), starts_before + 1,
        "A-1: a secret duration still starts the cycle")
    eq(last_event().event, "SWING_TIMER_START", "A-1: the recovered payload fires a START")
    eq(last_event().a[1], 2.6, "A-1: the recovered cycle uses the equipped mainhand speed")
    eq(last_event().a[3], "mainhand", "A-1: the recovered cycle keeps its hand")
    eq(stats.speed_fallbacks, fallbacks_before + 1,
        "A-1: the recovered cycle is counted as a fallback")
    eq(stats.malformed_duration, malformed_at_start,
        "A-1: a recovered payload is not counted as an unrecoverable malformed one")

    -- b) Ranged: UnitAttackSpeed's third return first, UnitRangedDamage second.
    starts_before = count_event("SWING_TIMER_START")
    env.UnitAttackSpeed = function() return 2.6, 1.8, nil end
    env.UnitRangedDamage = function() return 2.9 end
    fire("PLAYER_SWING", 0, 2)
    eq(count_event("SWING_TIMER_START"), starts_before + 1,
        "A-1: a malformed ranged duration recovers")
    eq(last_event().a[1], 2.9, "A-1: ranged falls back to UnitRangedDamage")
    eq(last_event().a[3], "ranged", "A-1: the recovered ranged cycle keeps its hand")

    -- c) A restricted swing type cannot be mapped: counted, never thrown.
    local fired_before = #fired
    local unknown_before = stats.unknown_swing_type
    local ok_type = pcall(fire, "PLAYER_SWING", 2.0, SECRET)
    check(ok_type, "A-1: a secret swing type never throws")
    eq(#fired, fired_before, "A-1: a secret swing type starts nothing")
    eq(stats.unknown_swing_type, unknown_before + 1,
        "A-1: a secret swing type is attributed as unknown")

    -- d) No readable fallback speed: dropped, counted, never invented.
    env.UnitAttackSpeed = function() return nil end
    env.UnitRangedDamage = nil
    local malformed_before = stats.malformed_duration
    fired_before = #fired
    fire("PLAYER_SWING", 0, 0)
    eq(#fired, fired_before, "A-1: no readable fallback speed means no invented cycle")
    eq(stats.malformed_duration, malformed_before + 1,
        "A-1: the unrecoverable payload is counted")

    -- e) A throwing speed reader must not turn into a throw from PLAYER_SWING.
    env.UnitAttackSpeed = function() error("speed reader threw") end
    ok_secret = pcall(fire, "PLAYER_SWING", SECRET, 0)
    check(ok_secret, "A-1: a throwing fallback reader never throws out of the engine")
    env.UnitAttackSpeed = function() return 2.6, nil, nil end -- restore
end

-- 16) Stop-timer rescheduling on speed/weapon changes & nil canaccessvalue --------------
do
    fire("PLAYER_IN_COMBAT_CHANGED", false)
    timers = {}

    -- a) Mid-swing slowdown via UNIT_ATTACK_SPEED: 1.5s -> 3.0s at t+0.5s.
    -- Remaining 1.0s rescales to 2.0s (expiration = t+2.5s, stop = t+2.6s).
    -- The original stop timer at t+1.6s must NOT kill the cycle early.
    env.UnitAttackSpeed = function() return 1.5, nil, nil end
    fire("PLAYER_SWING", 1.5, 0)
    local stops_before = count_event("SWING_TIMER_STOP")
    advance(0.5)
    env.UnitAttackSpeed = function() return 3.0, nil, nil end
    fire("UNIT_ATTACK_SPEED", "player")
    local s1, e1 = src:SwingTimerInfo("mainhand")
    eq(s1, 3.0, "stop-resched speed: speed updated to 3.0")
    check(math.abs(e1 - (clock + 2.0)) < 1e-9, "stop-resched speed: expiration rescaled to +2.0s")
    advance(1.2) -- past original 1.5 + 0.1 = 1.6s stop timer
    eq(count_event("SWING_TIMER_STOP"), stops_before,
        "stop-resched speed: original shorter stop timer does not kill cycle early")
    check(src:SwingTimerInfo("mainhand") ~= nil,
        "stop-resched speed: cycle stays alive past original stop deadline")
    advance(1.0) -- past rescheduled +2.0 + 0.1s grace
    eq(count_event("SWING_TIMER_STOP"), stops_before + 1,
        "stop-resched speed: rescheduled stop timer ends cycle after new expiration")
    eq(src:SwingTimerInfo("mainhand"), nil, "stop-resched speed: cycle cleared after rescheduled stop")

    -- b) Mid-swing weapon swap to slower weapon via WEAPON_SLOT_CHANGED: 1.5s -> 2.8s.
    timers = {}
    env.UnitAttackSpeed = function() return 1.5, nil, nil end
    fire("PLAYER_SWING", 1.5, 0)
    stops_before = count_event("SWING_TIMER_STOP")
    advance(0.5)
    env.UnitAttackSpeed = function() return 2.8, nil, nil end
    fire("WEAPON_SLOT_CHANGED")
    local s2, e2 = src:SwingTimerInfo("mainhand")
    eq(s2, 2.8, "stop-resched swap: speed updated to 2.8")
    check(math.abs(e2 - (clock + 2.8)) < 1e-9, "stop-resched swap: expiration restarted at +2.8s")
    advance(1.2) -- past original 1.5 + 0.1 = 1.6s stop timer
    eq(count_event("SWING_TIMER_STOP"), stops_before,
        "stop-resched swap: original shorter stop timer does not kill swapped cycle")
    check(src:SwingTimerInfo("mainhand") ~= nil,
        "stop-resched swap: swapped cycle stays alive past original stop deadline")
    advance(1.8) -- past rescheduled +2.8 + 0.1s grace
    eq(count_event("SWING_TIMER_STOP"), stops_before + 1,
        "stop-resched swap: rescheduled stop timer ends swapped cycle")
    eq(src:SwingTimerInfo("mainhand"), nil, "stop-resched swap: swapped cycle cleared")

    -- c) Sandbox with nil canaccessvalue does not throw on swing/speed/swap.
    local envN = {}
    for k, v in pairs(_G) do envN[k] = v end
    envN.canaccessvalue = nil
    envN.issecretvalue = nil
    local n_events = {}
    local n_frame = nil
    envN.LibStub = function(major)
        if major == "CallbackHandler-1.0" then
            return { New = function()
                return { RegisterCallback = function() end,
                         UnregisterCallback = function() end,
                         Fire = function() end }
            end }
        end
        return {}
    end
    envN.CreateFrame = function() n_frame = make_frame(n_events, {}); return n_frame end
    envN.C_Timer = { After = function() end }
    envN.Enum = { PlayerSwingType = { MainHand = 0, OffHand = 1, Ranged = 2 } }
    envN.UnitAttackSpeed = function() return 2.0, nil, nil end
    envN.GetTime = function() return 100 end
    envN.C_EventUtils = { IsEventValid = function() return true end }
    local stN = { family = "FOREVER", api = { get_time = function() return 100 end } }
    local modN = assert(loadfile(ROOT .. "swing_source.lua"))
    setfenv(modN, envN)
    local okN, errN = pcall(modN, "SwedgeTimer", stN)
    check(okN, "nil canaccessvalue: swing_source.lua loads (" .. tostring(errN) .. ")")
    local fireN = n_frame and n_frame.scripts and n_frame.scripts.OnEvent
    check(pcall(fireN, n_frame, "PLAYER_SWING", 2.0, 0),
        "nil canaccessvalue: PLAYER_SWING does not throw")
    envN.UnitAttackSpeed = function() return 2.5, nil, nil end
    check(pcall(fireN, n_frame, "UNIT_ATTACK_SPEED", "player"),
        "nil canaccessvalue: UNIT_ATTACK_SPEED does not throw")
    check(pcall(fireN, n_frame, "WEAPON_SLOT_CHANGED"),
        "nil canaccessvalue: WEAPON_SLOT_CHANGED does not throw")

    env.UnitAttackSpeed = function() return 2.6, nil, nil end -- restore
end

if failures == 0 then
    print("PASS  swing_source_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  swing_source_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end
