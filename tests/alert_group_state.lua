-- tests/alert_group_state.lua: offline tests for alert_group.lua - the center-screen
-- proc-alert group (bench/audit228_procs_2026-12-13.md sections 0B/0C/9).
--
-- One instrumented client sandbox (fake CreateFrame/UIParent/StatusBar regions, a
-- scripted st.api clock + spell data, and a stub ACTIVE class module publishing
-- alert state through the same get_alert_state contract the real producers use)
-- drives the REAL module: zone stacking (T above P, Mend above Enchant, max-3
-- overflow collapsing the lowest persistent), latest-wins transient replacement,
-- entry pulse + sound latches (once per edge), consume/expiry hide, persistent
-- fadeOut->Hide, the master toggle, combat-lockdown anchor discipline, the
-- design-mode registration, and the inert no-producer face.
--
-- RED-FIRST: bench/buildout228_alert_group_2026-12-13.md records the mutation
-- proofs (latest-wins->queue, sound latch removed, Mend condition inverted in the
-- hunter producer, lone-wolf suppression removed) run on isolated /tmp copies.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/alert_group_state.lua  (any cwd works; ROOT follows arg[0]).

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

--=========================================================================================
-- Sandbox
--=========================================================================================
local function build(opts)
    opts = opts or {}
    local sb = {
        clock = opts.clock or 100,
        in_combat = opts.in_combat == true,
        spell_icons = opts.spell_icons or {}, -- spell id -> texture string
        spell_reads = 0,
        printed = {},
        created = {},
        by_name = {},
        animate_calls = {},   -- { frame, name, opts }
        animate_stop_calls = 0,
        animate_ok = true,    -- false models the door returning false (reduced motion)
        sound_calls = {},     -- { path, channel }
        producer_state = nil, -- what the stub class module publishes
        producer_calls = 0,
        dm_registered = nil,
    }

    local RegionProto = {}
    -- All region methods live on the shared prototype (textures/fontstrings
    -- created off a region inherit the same surface).
    local function region_methods()
        local region = RegionProto
        function region:SetSize(w, h) self.width, self.height = w, h end
        function region:GetWidth() return self.width end
        function region:GetHeight() return self.height end
        function region:SetPoint(point, relative, relative_point, x, y)
            local entry = { point = point, relative = relative,
                relative_point = relative_point, x = x, y = y }
            self.points[#self.points + 1] = entry
            self.point_calls = self.point_calls + 1
            self.last_point = entry
            return entry
        end
        function region:GetPoint(index)
            local entry = self.points[index or 1]
            if entry == nil then return nil end
            return entry.point, entry.relative, entry.relative_point, entry.x, entry.y
        end
        function region:ClearAllPoints()
            self.points = {}
            self.last_point = nil
        end
        function region:Show() self.shown = true end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown == true end
        function region:IsVisible() return self.shown == true end
        function region:SetFrameStrata(strata)
            self.strata = strata
            self.strata_calls = (self.strata_calls or 0) + 1
        end
        function region:SetFrameLevel(level) self.frame_level = level end
        function region:GetFrameLevel() return self.frame_level end
        function region:GetScale() return 1 end
        function region:SetClampedToScreen(value) self.clamped = value end
        function region:EnableMouse(enabled) self.mouse_enabled = enabled end
        function region:SetScript(script, fn) self.scripts[script] = fn end
        function region:GetScript(script) return self.scripts[script] end
        function region:RegisterEvent(event) self.events[event] = true end
        function region:SetAllPoints()
            self.all_points = true
        end
        function region:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
        function region:SetTexture(texture) self.texture = texture end
        function region:SetTexCoord(l, r, t, b) self.texcoord = { l, r, t, b } end
        function region:SetText(text) self.text = text end
        function region:GetText() return self.text end
        function region:SetTextColor(r, g, b, a) self.text_color = { r, g, b, a } end
        function region:SetJustifyH(justify) self.justify = justify end
        function region:SetStatusBarTexture(texture) self.bar_texture = texture end
        function region:SetMinMaxValues(min_v, max_v)
            self.bar_min, self.bar_max = min_v, max_v
        end
        function region:SetValue(value) self.bar_value = value end
        function region:GetValue() return self.bar_value end
        function region:CreateTexture()
            local texture = setmetatable({ kind = "Texture", shown = true, points = {},
                point_calls = 0, scripts = {}, events = {} }, { __index = RegionProto })
            self.textures[#self.textures + 1] = texture
            return texture
        end
        function region:CreateFontString()
            local font = setmetatable({ kind = "FontString", shown = true, points = {},
                point_calls = 0, scripts = {}, events = {} }, { __index = RegionProto })
            self.fonts[#self.fonts + 1] = font
            return font
        end
        return region
    end

    local function new_region(kind, name, parent)
        local region = setmetatable({
            kind = kind or "Frame", name = name, parent = parent,
            shown = true, width = 0, height = 0, frame_level = 10, strata = nil,
            points = {}, point_calls = 0, scripts = {}, events = {},
            textures = {}, fonts = {},
        }, { __index = RegionProto })
        region_methods()
        sb.created[#sb.created + 1] = region
        if name ~= nil then
            sb.by_name[name] = region
        end
        return region
    end

    local env = setmetatable({}, { __index = _G })
    env.UIParent = new_region("Frame", "UIParent", nil)
    env.CreateFrame = function(kind, name, parent)
        return new_region(kind or "Frame", name, parent)
    end
    env.InCombatLockdown = function() return sb.in_combat == true end
    env.PlaySoundFile = function(path, channel)
        if sb.sound_throws == true then
            error("sound rejected")
        end
        sb.sound_calls[#sb.sound_calls + 1] = { path = path, channel = channel }
    end
    sb.env = env

    local st = {}
    st.family = opts.family or "ERA"
    st.api = {
        is_secret = function() return false end,
        get_class_color_table = function(_, _alpha) return { 255, 200, 0, 1 } end,
    }
    if opts.no_clock ~= true then
        st.api.get_time = function() return sb.clock end
    end
    st.api.GetSpellInfo = function(spell_id)
        sb.spell_reads = sb.spell_reads + 1
        local icon = sb.spell_icons[spell_id]
        if icon == nil then
            return nil
        end
        return "Spell " .. tostring(spell_id), nil, icon, 0, 0, 0, spell_id
    end
    -- Design-mode seam recorder (designmode.lua DM.register_element equivalent).
    st.designmode = {
        register_element = function(desc)
            sb.dm_registered = desc
            return desc
        end,
    }
    -- Font-chain recorder (utils.apply_font equivalent): the N4 pin counts calls.
    sb.font_applies = 0
    st.utils = {
        apply_font = function(fs)
            sb.font_applies = sb.font_applies + 1
            fs.font_applied = true
        end,
    }
    sb.st = st

    -- The REAL guard, when it loads in this sandbox (the module falls back to a
    -- direct pcall without one; the stance suite proves the guard path itself).
    local guard_chunk = loadfile(ROOT .. "guard.lua")
    if guard_chunk ~= nil then
        setfenv(guard_chunk, env)
        pcall(guard_chunk, "SwedgeTimer", st)
    end

    local AG_chunk = assert(loadfile(ROOT .. "alert_group.lua"))
    setfenv(AG_chunk, env)
    local mod_ok, mod_err = pcall(AG_chunk, "SwedgeTimer", st)
    sb.load_ok = mod_ok
    sb.load_error = mod_err
    if type(st.alert_group) ~= "table" then
        return sb
    end
    sb.AG = st.alert_group
    sb.AG.icon_cache = {}
    sb.AG.icon_retry_at = {}
    sb.AG._colour_cache = {}

    -- The addon stub: an ACTIVE class module publishing sb.producer_state, and the
    -- animate door as recording mocks following the real door's contract.
    local ST = {
        active_class = opts.class or "WARRIOR",
        player_class = opts.class or "WARRIOR",
        class_db = opts.class_db or {},
    }
    function ST:get_class_table() return self.class_db end
    function ST:Print(message) sb.printed[#sb.printed + 1] = message end
    function ST:animate_frame(frame, name, animate_opts)
        sb.animate_calls[#sb.animate_calls + 1] =
            { frame = frame, name = name, opts = animate_opts }
        return sb.animate_ok == true
    end
    function ST:animate_frame_stop(_frame)
        sb.animate_stop_calls = sb.animate_stop_calls + 1
        return true
    end
    local class_mod = {
        get_alert_state = function(_self, _now)
            sb.producer_calls = sb.producer_calls + 1
            if sb.producer_throws == true then
                error("producer boom")
            end
            return sb.producer_state
        end,
    }
    ST[ST.active_class] = class_mod
    sb.ST = ST
    sb.class_mod = class_mod
    return sb
end

local function rows_of(sb)
    -- AG.rows = { transient, persistent_top, persistent_bottom } frames.
    return sb.AG.rows[1].frame, sb.AG.rows[2].frame, sb.AG.rows[3].frame
end

local function shown(frame)
    return frame ~= nil and frame:IsShown() == true
end

local function animate_named(sb, name)
    local n = 0
    for i = 1, #sb.animate_calls do
        if sb.animate_calls[i].name == name then n = n + 1 end
    end
    return n
end

--=========================================================================================
-- 1) Init: group frame, strata once, rows pre-created hidden, DM registration
--=========================================================================================
do
    local sb = build({})
    check(sb.load_ok, "init: alert_group.lua loads in the sandbox")
    eq(sb.AG.init(sb.ST), true, "init: returns true")
    eq(sb.AG.init(sb.ST), true, "init: idempotent second call")
    -- N4/N2 (audit228 polish): alert rows route through the shared font chain;
    -- the dead fading_key field (no consumers) is gone.
    check(sb.font_applies >= 2, "N4 fonts: alert label/value strings route through apply_font (cast_bar shape)")
    local ag_src = assert(io.open(ROOT .. "alert_group.lua")):read("*a")
    check(ag_src:find("fading_key", 1, true) == nil, "N2: dead row.fading_key field and writes removed (no consumers)")
    local group = sb.by_name["SwedgeTimerProcAlertGroup"]
    check(group ~= nil, "init: group frame created on UIParent")
    eq(group.strata, "MEDIUM", "init: MEDIUM strata set at creation")
    eq(group.strata_calls, 1, "init: strata set exactly once")
    eq(group.clamped, true, "init: clamped to screen")
    local t_row, p_top, p_bottom = rows_of(sb)
    check(shown(t_row) == false and shown(p_top) == false and shown(p_bottom) == false,
        "init: all three rows start hidden")
    check(sb.dm_registered ~= nil and sb.dm_registered.key == "proc_alerts",
        "init: DM element proc_alerts registered")
    -- The shipped above-character offset is applied out of combat.
    eq(group.last_point.point, "CENTER", "init: group anchored CENTER")
    eq(group.last_point.y, 200, "init: shipped y offset +200")
    -- DM save writes profile keys and re-places; reset restores the shipped offset.
    sb.dm_registered.save(10, 220)
    eq(sb.ST.class_db.proc_alerts_x, 10, "DM save: x persisted")
    eq(sb.ST.class_db.proc_alerts_y, 220, "DM save: y persisted")
    eq(group.last_point.y, 220, "DM save: group re-placed at the dragged offset")
    sb.dm_registered.reset()
    eq(sb.ST.class_db.proc_alerts_y, 200, "DM reset: shipped offset restored")
end

--=========================================================================================
-- 2) Zone stacking + order + entry paint (icon/label/text/bar, class colour)
--=========================================================================================
do
    local sb = build({ spell_icons = { [7384] = "icon_op", [3662] = "icon_mend", [6694] = "icon_imbue" } })
    sb.AG.init(sb.ST)
    -- Producer deliberately lists enchant BEFORE mend: the group enforces Mend above.
    sb.producer_state = {
        transient = { key = "overpower", label = "OVERPOWER", spell_id = 7384,
            until_at = sb.clock + 5, duration = 5 },
        persistent = {
            { key = "enchant", label = "IMBUE", text = "NO IMBUE: MH", spell_id = 6694 },
            { key = "mend", label = "MEND PET", text = "18%", spell_id = 3662 },
        },
    }
    sb.AG.update(sb.ST)
    local t_row, p_top, p_bottom = rows_of(sb)
    check(shown(t_row) and shown(p_top) and shown(p_bottom), "zones: all three rows shown")
    eq(t_row.label_text.text, "OVERPOWER", "zones: transient label on the T row")
    eq(p_top.label_text.text, "MEND PET", "zones: mend on the TOP persistent row")
    eq(p_bottom.label_text.text, "IMBUE", "zones: enchant on the BOTTOM persistent row")
    eq(p_bottom.value_text.text, "NO IMBUE: MH", "zones: enchant live text")
    eq(p_top.value_text.text, "18%", "zones: mend live pct text")
    eq(t_row.icon_tex.texture, "icon_op", "zones: transient icon resolved from spell_id")
    eq(t_row.bar.bar_value, 5, "zones: window bar full at the edge tick")
    eq(t_row.bar.bar_max, 5, "zones: window bar max is the producer duration")
    local colour = t_row.label_text.text_color
    check(colour ~= nil and colour[1] == 1 and colour[2] > 0.78 and colour[2] < 0.79,
        "zones: label painted in the active class colour")
    -- Half-way through the window the bar reads the remaining seconds.
    sb.clock = sb.clock + 2
    sb.AG.update(sb.ST)
    eq(t_row.bar.bar_value, 3, "zones: window bar counts down from the stamp")
end

--=========================================================================================
-- 3) Latest-wins transient replacement + no queue residue
--=========================================================================================
do
    local sb = build({})
    sb.AG.init(sb.ST)
    local t_row = rows_of(sb)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER",
        until_at = sb.clock + 5, duration = 5 } }
    sb.AG.update(sb.ST)
    eq(t_row.label_text.text, "OVERPOWER", "latest-wins: first transient painted")
    sb.producer_state = { transient = { key = "counterattack", label = "COUNTERATTACK",
        held = true } }
    sb.AG.update(sb.ST)
    eq(t_row.label_text.text, "COUNTERATTACK", "latest-wins: new edge replaces contents in place")
    eq(animate_named(sb, "pulse"), 2, "latest-wins: replacement is a fresh entry edge (pulse)")
    sb.producer_state = nil
    sb.AG.update(sb.ST)
    check(shown(t_row) == false, "latest-wins: consumed transient hides instantly")
    eq(t_row.label_text.text, "COUNTERATTACK",
        "latest-wins: the older alert is NOT resurfaced after the winner ends (no queue)")
end

--=========================================================================================
-- 4) Entry pulse + sound latch: once per edge, held entries never re-fire
--=========================================================================================
do
    local sb = build({ class_db = { proc_alert_sound_enabled = true } })
    sb.AG.init(sb.ST)
    sb.producer_state = {
        transient = { key = "overpower", label = "OVERPOWER", until_at = sb.clock + 30, duration = 30 },
        persistent = { { key = "mend", label = "MEND PET", text = "10%" } },
    }
    sb.AG.update(sb.ST)
    sb.AG.update(sb.ST)
    sb.AG.update(sb.ST)
    eq(animate_named(sb, "pulse"), 2, "latch: one pulse per entry edge over three ticks (T + mend)")
    eq(#sb.sound_calls, 2, "latch: one sound per entry edge over three ticks")
    eq(sb.AG.sound_ok, 2, "P2 sound tallies: played sounds count sound_ok")
    eq(sb.AG.sound_fail, 0, "P2 sound tallies: no failures yet")
    eq(sb.sound_calls[1].channel, "Master", "latch: sound channel defaults to Master (rawget shape)")
    -- Resolve both, then re-enter: the latch re-arms (a flicker out/in re-fires).
    sb.producer_state = nil
    sb.AG.update(sb.ST)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER",
        until_at = sb.clock + 30, duration = 30 } }
    sb.AG.update(sb.ST)
    eq(animate_named(sb, "pulse"), 3, "latch: re-entry after resolve pulses again")
    eq(#sb.sound_calls, 3, "latch: re-entry after resolve sounds again")
    eq(sb.AG.sound_ok, 3, "P2 sound tallies: the re-entry sound counts too")
end

-- Sound off by default (twist precedent: only an explicit true sounds).
do
    local sb = build({ class_db = { proc_alert_sound_enabled = false } })
    sb.AG.init(sb.ST)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER", held = true } }
    sb.AG.update(sb.ST)
    eq(#sb.sound_calls, 0, "sound: shipped-off toggle never plays")
    sb.ST.class_db.proc_alert_sound_enabled = nil
    sb.producer_state = nil
    sb.AG.update(sb.ST)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER", held = true } }
    sb.AG.update(sb.ST)
    eq(#sb.sound_calls, 0, "sound: nil (pre-preset profile) never plays - truthy-gated like twist")
end

--=========================================================================================
-- 5) Expiry + consume hide; held entry lifecycle; unknown icon stays text-only
--=========================================================================================
do
    local sb = build({})
    sb.AG.init(sb.ST)
    local t_row = rows_of(sb)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER",
        spell_id = 999999, until_at = sb.clock + 2, duration = 2 } }
    sb.AG.update(sb.ST)
    check(shown(t_row), "expiry: transient shows inside its window")
    check(t_row.icon_tex:IsShown() == false, "expiry: unresolvable icon stays hidden (text-only row)")
    sb.clock = sb.clock + 2 -- until_at is now reached: window over
    sb.AG.update(sb.ST)
    check(shown(t_row) == false, "expiry: stamp passing hides the transient on that tick")
    eq(animate_named(sb, "fadeOut"), 0, "expiry: transient exit is instant, never a fade")
end

--=========================================================================================
-- 6) Persistent resolve: fadeOut -> Hide through the door; door-false -> instant
--=========================================================================================
do
    local sb = build({})
    sb.AG.init(sb.ST)
    local _, p_top = rows_of(sb)
    sb.producer_state = { persistent = { { key = "mend", label = "MEND PET", text = "9%" } } }
    sb.AG.update(sb.ST)
    check(shown(p_top), "fade: mend row shown while held")
    sb.producer_state = nil
    sb.AG.update(sb.ST)
    eq(animate_named(sb, "fadeOut"), 1, "fade: resolve edge starts the door fadeOut")
    check(shown(p_top), "fade: row still shown until the fade finishes")
    local fade = sb.animate_calls[#sb.animate_calls]
    check(fade.opts ~= nil and type(fade.opts.onFinished) == "function",
        "fade: fadeOut carries an onFinished hide")
    fade.opts.onFinished(fade.frame)
    check(shown(p_top) == false, "fade: onFinished hides the resolved row")
    -- Reduced-motion door (animate returns false): instant hide fallback.
    sb.producer_state = { persistent = { { key = "mend", label = "MEND PET", text = "9%" } } }
    sb.AG.update(sb.ST)
    sb.animate_ok = false
    sb.producer_state = nil
    sb.AG.update(sb.ST)
    check(shown(p_top) == false, "fade: rejected fadeOut falls back to instant Hide")
end

--=========================================================================================
-- 7) Overflow: max 3 visible, lowest persistent collapses first, T never dropped
--=========================================================================================
do
    local sb = build({})
    sb.AG.init(sb.ST)
    sb.producer_state = {
        transient = { key = "overpower", label = "OVERPOWER", held = true },
        persistent = {
            { key = "mend", label = "MEND PET", text = "5%" },
            { key = "enchant", label = "IMBUE", text = "NO IMBUE: MH" },
            { key = "extra", label = "EXTRA", text = "EXTRA" },
        },
    }
    sb.AG.update(sb.ST)
    local t_row, p_top, p_bottom = rows_of(sb)
    check(shown(t_row) and shown(p_top) and shown(p_bottom), "overflow: exactly three rows visible")
    eq(p_top.label_text.text, "MEND PET", "overflow: mend kept (highest persistent)")
    eq(p_bottom.label_text.text, "IMBUE", "overflow: enchant kept above the extra")
    eq(p_bottom.value_text.text, "NO IMBUE: MH", "overflow: the extra entry collapsed, never painted")
end

--=========================================================================================
-- 8) Master toggle nil-safe shipped-on; combat lockdown defers anchor writes only
--=========================================================================================
do
    local sb = build({})
    sb.AG.init(sb.ST)
    local t_row, p_top, p_bottom = rows_of(sb)
    sb.producer_state = {
        transient = { key = "overpower", label = "OVERPOWER", held = true },
        persistent = { { key = "mend", label = "MEND PET", text = "5%" } },
    }
    sb.AG.update(sb.ST)
    check(shown(t_row) and shown(p_top), "toggle: nil master toggle shows (nil-safe on)")
    sb.ST.class_db.proc_alerts_enabled = false
    sb.AG.update(sb.ST)
    check(shown(t_row) == false and shown(p_top) == false and shown(p_bottom) == false,
        "toggle: explicit false hides the whole group")
    sb.ST.class_db.proc_alerts_enabled = nil
    sb.AG.update(sb.ST)
    check(shown(t_row), "toggle: clearing the toggle re-shows a held entry")
end

do
    local sb = build({})
    sb.AG.init(sb.ST)
    local group = sb.by_name["SwedgeTimerProcAlertGroup"]
    local points_before = group.point_calls
    sb.in_combat = true
    sb.ST.class_db.proc_alerts_x = 55
    sb.ST.class_db.proc_alerts_y = 310
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER", held = true } }
    sb.AG.update(sb.ST)
    eq(group.point_calls, points_before, "lockdown: no anchor write in combat")
    local t_row = rows_of(sb)
    check(shown(t_row), "lockdown: rows still paint in combat (Show/text writes only)")
    sb.in_combat = false
    sb.AG.update(sb.ST)
    eq(group.last_point.x, 55, "lockdown: deferred offset applies after combat")
    eq(group.last_point.y, 310, "lockdown: deferred y applies after combat")
end

--=========================================================================================
-- 9) Inert faces: no producer, throwing producer, no clock - all quiet, no crash
--=========================================================================================
do
    local sb = build({ class = "PALADIN" })
    sb.class_mod.get_alert_state = nil -- a class with no producer at all
    sb.AG.init(sb.ST)
    local t_row = rows_of(sb)
    eq(sb.AG.update(sb.ST), nil, "inert: no producer publishes nothing")
    check(shown(t_row) == false, "inert: row stays hidden with no producer")
    eq(#sb.animate_calls, 0, "inert: no animations without entries")
    eq(#sb.sound_calls, 0, "inert: no sounds without entries")
end

do
    local sb = build({})
    sb.AG.init(sb.ST)
    sb.producer_throws = true
    local ok = pcall(sb.AG.update, sb.ST)
    check(ok, "inert: a throwing producer cannot crash the tick")
    local t_row = rows_of(sb)
    check(shown(t_row) == false, "inert: throwing producer leaves rows hidden")
    -- Diag P1: the inner producer pcall is counted (guard.run never sees it) and
    -- the guarded driver entry stamps last_tick_at for the drv line.
    eq(sb.AG.producer_failures, 1,
        "diag-p1 alertpf: one throwing producer tick counts one producer failure")
    pcall(sb.AG.update, sb.ST)
    eq(sb.AG.producer_failures, 2,
        "diag-p1 alertpf: a permanently throwing producer keeps counting (never fake-quiet)")
    sb.producer_throws = false
    sb.clock = sb.clock + 7
    sb.AG.guarded_update(sb.ST)
    eq(sb.AG.last_tick_at, sb.clock,
        "diag-p1 drv: guarded_update stamps last_tick_at on the api clock")
    eq(sb.AG.producer_failures, 2,
        "diag-p1 alertpf: a clean tick adds no producer failure")
    -- P2: a rejecting PlaySoundFile counts sound_fail (the bare pcall used to
    -- discard its verdict, reading exactly like a working sound).
    local sb2 = build({ class_db = { proc_alert_sound_enabled = true } })
    sb2.AG.init(sb2.ST)
    sb2.sound_throws = true
    sb2.producer_state = { transient = { key = "overpower", label = "OVERPOWER", held = true } }
    sb2.AG.update(sb2.ST)
    eq(sb2.AG.sound_fail, 1, "P2 sound tallies: a rejecting PlaySoundFile counts sound_fail")
    eq(sb2.AG.sound_ok, 0, "P2 sound tallies: a rejecting PlaySoundFile never counts sound_ok")
    -- P2 guard last_err: note stores the newest failure text per site (diag
    -- qerr); refusals share the counter table but store no last_err.
    check(type(sb2.st.guard) == "table" and type(sb2.st.guard.note) == "function",
        "P2 guard: the real guard loaded in this sandbox")
    sb2.st.guard.note(sb2.ST, "alert_group:update", "boom one")
    eq(sb2.ST.bar_hook_errors.last_err["alert_group:update"], "boom one",
        "P2 guard: note stores last_err per site")
    sb2.st.guard.note(sb2.ST, "alert_group:update", "boom two")
    eq(sb2.ST.bar_hook_errors.last_err["alert_group:update"], "boom two",
        "P2 guard: the newest failure overwrites last_err")
    sb2.st.guard.refusal(sb2.ST, "alert_group:update", "refused")
    eq(sb2.ST.bar_hook_errors.last_err["alert_group:update"], "boom two",
        "P2 guard: a refusal stores no last_err (throw evidence only)")
end

do
    local sb = build({ no_clock = true })
    sb.AG.init(sb.ST)
    sb.producer_state = { transient = { key = "overpower", label = "OVERPOWER", held = true } }
    eq(sb.AG.update(sb.ST), nil, "inert: no api clock ages nothing and paints nothing")
    local t_row = rows_of(sb)
    check(shown(t_row) == false, "inert: clockless client stays hidden")
end

--=========================================================================================
-- 10) Driver poll throttle: the always-shown driver ticks the module at 0.1 s
--=========================================================================================
do
    local sb = build({})
    local before = sb.producer_calls
    sb.AG.init(sb.ST)
    local after_init = sb.producer_calls
    check(after_init > before, "driver: init runs one update")
    local driver = sb.by_name["SwedgeTimerProcAlertDriver"]
    check(driver ~= nil and type(driver.scripts.OnUpdate) == "function",
        "driver: separate driver frame owns OnUpdate")
    driver.scripts.OnUpdate(driver, 0.05)
    eq(sb.producer_calls, after_init, "driver: sub-interval tick does not poll")
    driver.scripts.OnUpdate(driver, 0.06)
    eq(sb.producer_calls, after_init + 1, "driver: accumulated interval polls once")
end

-- 11) F5 secret belt: a secret producer icon never resolves (falls through
-- to the spell-id path / nil); a plain icon still wins outright.
do
    local sb = build({ spell_icons = { [7384] = "icon_op" } })
    eq(sb.AG.resolve_icon({ icon = "plain_icon" }, 100), "plain_icon",
        "F5: a plain producer icon still wins")
    sb.st.api.is_secret = function(v) return v == "secret_icon" end
    eq(sb.AG.resolve_icon({ icon = "secret_icon" }, 100), nil,
        "F5: a secret producer icon resolves to nil, never a texture")
    eq(sb.AG.resolve_icon({ icon = "secret_icon", spell_id = 7384 }, 100), "icon_op",
        "F5: a secret producer icon falls through to the spell-id icon")
end
if failures == 0 then
    print("PASS  alert_group_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  alert_group_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end
