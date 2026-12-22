-- tests/hud_state.lua: offline tests for the cooldown HUD (hud.lua) and its paladin
-- slot provider (classes/paladin.lua) over the real compat.lua + utils.lua +
-- nextaction.lua in a sandbox.
-- Pins the frozen slot/provider contract, the descriptor validation, the state ->
-- visual mapping (set-once swipes, the text rules including the 2 s GCD threshold,
-- the desaturate / mana / range / glow gates), the option gates (an off slot performs
-- no reads and runs no provider), pre-init and combat-lockdown safety, absent-API
-- inertness, the trinket state machine on a fake clock, and the paladin provider's
-- live + practice readers.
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
    if type(got) ~= "number" or math.abs(got - want) > tol then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end

-- Secret-value fixtures (SEC-10, 2026-11-06 secret-hud lane): `issecretvalue` is the only
-- question compat asks about a client value. Marking the RAW fixture returns as secret
-- makes the REAL compat wrapper perform its degrade (idle 0,0,0) and add its fourth
-- `restricted` return, so the HUD tests exercise the shipped wrapper, not a mock of it.
-- Sentinels are unique numbers (paladin_state's pattern) so no unrelated value is flagged.
local SECRETS = {}
local function secret(value)
    SECRETS[value] = true
    return value
end
local function is_secret(value)
    return SECRETS[value] == true
end

--=========================================================================================
-- Fixtures (reset per sandbox build; the env stubs read them at call time)
--=========================================================================================
local clock = 0
local aura_list = {}
local cooldowns = {}
local known_spells = {}
-- The spell-book probe declines (returns nil) when this is true: the
-- "unknown" state of compat.lua's api.is_spell_known_state.
local known_declines = false
local item_ids = {}
local item_textures = {}
local item_cooldowns = {}
local cooldown_reads = 0
local usable_reads = 0
local range_reads = 0
local usable_impl = nil
local range_impl = nil
local target_exists = false
local target_creature_type = nil
local target_health, target_health_max = nil, nil
local lockdown = false
local cleu_impl = nil
local lcg_starts, lcg_stops = 0, 0
local created_frames = 0
local class_db = nil
-- Forever native pass-through fixtures (SEC-13, 2026-11-08): the opaque duration object,
-- the two NeverSecret state fields, the native text binding and the colour curve. Every
-- fixture is reset per sandbox build and read at call time.
local duration_object_reads = 0
local duration_object_token, duration_object_ignore_gcd = nil, nil
local duration_object_fixture = nil
local duration_object_throws = false
local cooldown_info_calls = 0
local cooldown_on_gcd, cooldown_active = nil, nil
local cooldown_state_throws = false
local cooldown_secrecy_answer = nil
local cooldown_sink_calls, cooldown_sink_object, cooldown_sink_clear = 0, nil, nil
local binding_set_duration_calls, binding_enabled_calls = 0, 0
local binding_disable_calls = 0
local binding_instance = nil
local formatter_instance = nil
local lib_fired, lib_registered, lib_timers = {}, {}, {}

local SPELL_INFOS = {
    [35395] = { name = "Crusader Strike", icon = "icon_cs" },
    [20271] = { name = "Judgement", icon = "icon_judge" },
    [26573] = { name = "Consecration", icon = "icon_consec" },
    [879] = { name = "Exorcism", icon = "icon_exo" },
    [31884] = { name = "Avenging Wrath", icon = "icon_wings" },
    [20375] = { name = "Seal of Command", icon = "icon_soc" },
    [31892] = { name = "Seal of Blood", icon = "icon_sob" },
    [21084] = { name = "Seal of Righteousness", icon = "icon_sor" },
    [24275] = { name = "Hammer of Wrath", icon = "icon_how" },
    [20930] = { name = "Holy Shock", icon = "icon_hs" },
    [407624] = { name = "Aura Mastery", icon = "icon_am" },
    -- The WotLK APL's utility band (the HUD mirrors).
    [67485] = { name = "Hand of Reckoning", icon = "icon_hor" },
    [48806] = { name = "Hammer of Wrath", icon = "icon_howw" },
    -- Hunter HUD slots. The TBC client knows Steady Shot as 34120; 56641 is the
    -- vanilla rank and exists on no client past 2.2 (bench/rotation_gap_vs_apl_
    -- 2026-10-20.md §0.0 H3), so the fixture carries the TBC id.
    [34120] = { name = "Steady Shot", icon = "icon_steady" },
    [2973] = { name = "Raptor Strike", icon = "icon_raptor" },
    [34026] = { name = "Kill Command", icon = "icon_kc" },
    [2643] = { name = "Multi-Shot", icon = "icon_multi" },
    [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
    [3045] = { name = "Rapid Fire", icon = "icon_rf" },
    [19434] = { name = "Aimed Shot", icon = "icon_aimed" },
    [20904] = { name = "Aimed Shot", icon = "icon_aimed" },
    -- Warrior HUD slots.
    [7384] = { name = "Overpower", icon = "icon_op" },
    [5308] = { name = "Execute", icon = "icon_execute" },
    [1464] = { name = "Slam", icon = "icon_slam" },
    [78] = { name = "Heroic Strike", icon = "icon_hs" },
    [845] = { name = "Cleave", icon = "icon_cleave" },
    [23881] = { name = "Bloodthirst", icon = "icon_bt" },
    [1680] = { name = "Whirlwind", icon = "icon_ww" },
    -- Druid HUD slots.
    [6807] = { name = "Maul", icon = "icon_maul" },
    [33878] = { name = "Mangle", icon = "icon_mangle" },
    [1079] = { name = "Rip", icon = "icon_rip" },
    [1822] = { name = "Rake", icon = "icon_rake" },
    [22568] = { name = "Ferocious Bite", icon = "icon_bite" },
    [5221] = { name = "Shred", icon = "icon_shred" },
    -- Shaman HUD slots.
    [17364] = { name = "Stormstrike", icon = "icon_ss" },
    [8050] = { name = "Flame Shock", icon = "icon_fs" },
    [403] = { name = "Lightning Bolt", icon = "icon_lb" },
    [1535] = { name = "Fire Nova Totem", icon = "icon_firenova" },
    [8042] = { name = "Earth Shock", icon = "icon_earthshock" },
    [8512] = { name = "Windfury Totem", icon = "icon_wftotem" },
}

--=========================================================================================
-- Frame stubs (record what the HUD draws)
--=========================================================================================
local function make_fontstring()
    local f = { hidden = false }
    function f:SetPoint() end
    function f:SetJustifyH() end
    function f:SetShadowColor(r, g, b, a) f.shadow_color = { r, g, b, a } end
    function f:SetShadowOffset(x, y) f.shadow_offset = { x, y } end
    -- SoD-faithful: SetFont with a nil path latches nothing (false, like the
    -- client); SetText with no font throws ("Font not set"). Every HUD icon
    -- must carry a font before its first SetText.
    function f:SetFont(path, size, flags)
        if path == nil then
            return false
        end
        f.font = { path, size, flags }
        return true
    end
    function f:GetFont() return f.font and f.font[1] or nil end
    function f:SetText(text)
        if f.font == nil then
            error("Font not set", 2)
        end
        -- SEC-14: a FontString that has received the client's secret Text aspect
        -- (DurationTextBinding:SetFontString) refuses a tainted SetText. This models
        -- RequiresFontStringTextAccess so a binding aimed at the wrong string fails.
        if f.secret_text_aspect then
            error("secret Text aspect: SetText refused", 2)
        end
        f.text = text
    end
    function f:SetTextColor(r, g, b, a) f.color = { r, g, b, a } end
    function f:Hide() f.hidden = true end
    function f:Show() f.hidden = false end
    function f:IsShown() return not f.hidden end
    return f
end

local function make_texture()
    local t = { hidden = true }
    function t:SetAllPoints() end
    function t:SetTexCoord(...) t.texcoord = { ... } end
    function t:SetTexture(tex) t.texture = tex end
    function t:SetDesaturated(flag) t.desaturated = flag end
    function t:SetVertexColor(r, g, b, a) t.color = { r, g, b, a } end
    function t:Hide() t.hidden = true end
    function t:Show() t.hidden = false end
    function t:IsShown() return not t.hidden end
    return t
end

local function make_frame(name)
    local f = { name = name, shown = false }
    function f:SetSize(w, h) f.width, f.height = w, h end
    function f:SetPoint(point, anchor, rel_point, x, y)
        f.point = { point, anchor, rel_point, x, y }
    end
    function f:ClearAllPoints() f.point = nil end
    function f:SetFrameStrata() end
    function f:SetClampedToScreen() end
    function f:RegisterForDrag() end
    function f:SetScript(event, fn)
        f.scripts = f.scripts or {}
        f.scripts[event] = fn
    end
    function f:GetScript(event) return f.scripts and f.scripts[event] or nil end
    function f:Show() f.shown = true end
    function f:Hide() f.shown = false end
    function f:IsShown() return f.shown end
    function f:SetAlpha(a) f.alpha = a end
    function f:SetScale(s) f.scale = s end
    function f:GetScale() return f.scale or 1 end
    function f:SetMovable(m) f.movable = m end
    function f:EnableMouse(m) f.mouse = m end
    function f:GetFrameLevel() return 5 end
    function f:SetFrameLevel(l) f.level = l end
    function f:GetCenter() return 50, 60 end
    function f:StartMoving() end
    function f:StopMovingOrSizing() end
    function f:RegisterEvent(event)
        f.events = f.events or {}
        f.events[event] = true
    end
    function f:CreateTexture() return make_texture() end
    function f:CreateFontString() return make_fontstring() end
    function f:SetBackdrop(backdrop) f.backdrop = backdrop end
    function f:SetBackdropColor(r, g, b, a) f.bg_color = { r, g, b, a } end
    function f:SetBackdropBorderColor(r, g, b, a) f.border_color = { r, g, b, a } end
    -- Cooldown frame API (also present on plain frames: unreachable there).
    function f:SetCooldown(start, duration)
        f.cooldown_sets = (f.cooldown_sets or 0) + 1
        f.cooldown_start, f.cooldown_duration = start, duration
    end
    function f:SetReverse(reverse) f.reverse = reverse end
    function f:SetHideCountdownNumbers(flag) f.hide_numbers = flag end
    function f:SetDrawEdge(flag) f.draw_edge = flag end
    function f:SetAllPoints() end
    -- Forever native swipe sink: records the opaque handle. The handle in these fixtures
    -- raises on every numeric getter, so a read would fail the suite loudly.
    function f:SetCooldownFromDurationObject(object, clear_if_zero)
        cooldown_sink_calls = cooldown_sink_calls + 1
        cooldown_sink_object = object
        cooldown_sink_clear = clear_if_zero
        f.cd_from_object = object
        f.cd_clear_if_zero = clear_if_zero
    end
    function f:RegisterUnitEvent(event) f.events = f.events or {}; f.events[event] = true end
    function f:UnregisterEvent(event) if f.events then f.events[event] = nil end end
    return f
end

--=========================================================================================
-- Sandbox builder
--=========================================================================================
-- opts.bare_apis: omit the optional inventory / usable / combat-log globals (the
-- absent-API inertness case) and report the CLEU event invalid to the validity probe.
local function build(opts)
    opts = opts or {}
    clock = 0
    aura_list = {}
    cooldowns = {}
    -- A secret marker is per-build state: never leak one sandbox's flagged values into
    -- the next (the is_secret probe is global to the sandbox env).
    SECRETS = {}
    -- The spellbook the knowledge probe reads. opts.known_spells REPLACES the
    -- shared table (the hunter census uses it: the SoD build of the Era client
    -- knows the Chimera Shot rune). The default path is unchanged. The default
    -- book knows every spell the fixture's own spell data carries (ids AND
    -- names, so both the Era id path and the TBC name path answer): a fully
    -- trained book, so the layout pins below read cooldowns and glows, not
    -- leveling gates. Leveling (unknown) and client-cannot-answer (declined)
    -- legs set their own book explicitly.
    known_spells = opts.known_spells or (function()
        local known = { [35395] = true, ["Crusader Strike"] = true }
        for id, info in pairs(opts.spells or SPELL_INFOS) do
            known[id] = true
            if type(info) == "table" and type(info.name) == "string" then
                known[info.name] = true
            end
        end
        return known
    end)()
    item_ids = { [13] = nil, [14] = nil }
    item_textures = {}
    item_cooldowns = {}
    cooldown_reads, usable_reads, range_reads = 0, 0, 0
    usable_impl, range_impl = nil, nil
    target_exists, target_creature_type, lockdown = false, nil, false
    target_health, target_health_max = nil, nil
    cleu_impl = nil
    lcg_starts, lcg_stops = 0, 0
    created_frames = 0
    duration_object_reads = 0
    duration_object_token, duration_object_ignore_gcd = nil, nil
    duration_object_fixture, duration_object_throws = nil, false
    cooldown_info_calls = 0
    cooldown_on_gcd, cooldown_active, cooldown_state_throws = nil, nil, false
    cooldown_secrecy_answer = nil
    cooldown_sink_calls, cooldown_sink_object, cooldown_sink_clear = 0, nil, nil
    binding_set_duration_calls, binding_enabled_calls = 0, 0
    binding_disable_calls = 0
    binding_instance, formatter_instance = nil, nil
    lib_fired, lib_registered, lib_timers = {}, {}, {}

    class_db = {
        class_enabled = true,
        hud_enabled = true,
        hud_locked = true,
        hud_visibility_key = "always",
        hud_x = 0,
        hud_y = -236,
        hud_scale = 1,
        hud_icon_size = 36,
        hud_match_bar_width = false,
        hud_spacing = 2,
        hud_orientation = "horizontal",
        hud_show_text = true,
        hud_font = "Expressway",
        hud_text_size = 16,
        hud_text_outline = "outline",
        hud_text_color = { 250, 255, 0, 1 },
        hud_text_warn_color = { 255, 102, 107, 1 },
        hud_border_size = 2,
        hud_border_color = { 0, 0, 0, 1 },
        hud_glow_enabled = true,
        hud_desaturate = true,
        hud_mana_tint = true,
        hud_range_tint = true,
        hud_show_cs = true,
        hud_show_judgement = true,
        hud_show_consecration = true,
        hud_show_exorcism = true,
        hud_show_trinket1 = true,
        hud_show_trinket2 = true,
        hud_show_wings = true,
    }

    local env = {}
    for k, v in pairs(_G) do env[k] = v end
    env._G = env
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
    env.WOW_PROJECT_ID = opts.project or 5
    env.WOW_PROJECT_CLASSIC = 2
    env.WOW_PROJECT_BURNING_CRUSADE_CLASSIC = 5
    env.WOW_PROJECT_WRATH_CLASSIC = 11
    env.WOW_PROJECT_CATACLYSM_CLASSIC = 14
    env.WOW_PROJECT_MISTS_CLASSIC = 19
    env.WOW_PROJECT_MAINLINE = 1
    env.WOW_PROJECT_FOREVER = 18
    env.GetTimePreciseSec = function() return clock end
    env.GetTime = function() return clock end
    -- compat captures this global at load time (is_secret); the fixture marks raw secret
    -- returns with secret() so the wrapper's degrade + fourth return are the real ones.
    env.issecretvalue = function(value) return is_secret(value) end
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    if opts.no_std_font then
        env.STANDARD_TEXT_FONT = nil
    end
    env.GetLocale = function() return "enUS" end
    env.GetBuildInfo = function() return "0.0.0", "00000", "today", 20506 end
    env.UIParent = make_frame("UIParent")
    env.UIParent.GetCenter = function() return 0, 0 end
    env.CreateFrame = function(...)
        created_frames = created_frames + 1
        return make_frame(select(2, ...))
    end
    env.GetSpellInfo = function(spell)
        -- The client's own spell data. opts.spells REPLACES the shared table, so a
        -- per-family census can model exactly the ranks that family carries (the
        -- hunter census uses it: the TBC client knows the r7 Aimed Shot, the
        -- Forever client the r8 Raptor Strike, and so on).
        local info = (opts.spells or SPELL_INFOS)[spell]
        if info then
            return info.name, nil, info.icon, 0, 0, 0, spell
        end
        return nil
    end
    env.GetSpellCooldown = function(spell)
        cooldown_reads = cooldown_reads + 1
        local cd = cooldowns[spell]
        if cd then
            return cd.start or 0, cd.duration or 0, cd.enable or 1, 1
        end
        return 0, 0, 0, 0
    end
    env.IsSpellKnown = function(spell)
        -- The probe may DECLINE (nil): that is the "unknown" state of
        -- compat.lua's api.is_spell_known_state (no probe answered), as
        -- opposed to an answered "not known" (false).
        if known_declines then return nil end
        return known_spells[spell] == true
    end
    env.UnitAura = function(unit, index)
        if unit ~= "player" then return nil end
        local entry = aura_list[index]
        if not entry then return nil end
        return entry.name, entry.icon, entry.count, entry.dispel,
            entry.duration, entry.expiration, entry.source, nil, nil, entry.spell_id
    end
    env.UnitExists = function() return target_exists end
    env.UnitCanAttack = function() return target_exists end
    env.UnitCreatureType = function() return target_creature_type end
    env.UnitHealth = function() return target_health end
    env.UnitHealthMax = function() return target_health_max end
    env.UnitGUID = function() return "Player-1" end
    env.InCombatLockdown = function() return lockdown end
    env.UnitClass = function() return "Paladin", "PALADIN" end
    env.C_Timer = {
        After = function(delay, fn) lib_timers[#lib_timers + 1] = { delay = delay, fire = fn } end,
    }
    if opts.c_spell then
        -- The Forever C_Spell surface: the opaque duration reader plus the plain state
        -- fields. The returned SpellCooldownInfo carries no readable timing (secret in the
        -- restricted moment); only isOnGCD/isActive are meaningful here.
        env.C_Spell = {
            GetSpellCooldown = function(spell)
                cooldown_info_calls = cooldown_info_calls + 1
                if cooldown_state_throws then
                    error("restricted state")
                end
                return {
                    startTime = 0, duration = 0, isEnabled = true, modRate = 1,
                    isOnGCD = cooldown_on_gcd, isActive = cooldown_active,
                }
            end,
            GetSpellCooldownDuration = function(spell, ignore_gcd)
                duration_object_reads = duration_object_reads + 1
                duration_object_token = spell
                duration_object_ignore_gcd = ignore_gcd
                if duration_object_throws then
                    error("restricted")
                end
                return duration_object_fixture
            end,
            IsSpellUsable = function() return true, false end,
        }
    end
    if opts.c_secrets then
        env.C_Secrets = {
            HasSecretRestrictions = function() return true end,
            ShouldCooldownsBeSecret = function() return true end,
            ShouldSpellCooldownBeSecret = function()
                return cooldown_secrecy_answer
            end,
        }
    end
    if opts.duration_surface then
        -- The native duration-text surface: the binding formats the opaque object itself;
        -- the fixture binding writes the string to prove the CLIENT owns the text (the HUD
        -- never calls SetText on the object path).
        env.Enum = {
            SecondsFormatterAbbreviation = { None = 0, Truncate = 1, OneLetter = 2 },
            SecondsFormatterInterval = { Seconds = 0, Minutes = 1, Hours = 2, Days = 3 },
            SecondsFormatterRounding = { RoundUp = 0, Truncate = 1 },
            DurationTextBindingProperty = { RemainingDuration = 0, RemainingPercent = 1 },
        }
        env.C_StringUtil = {
            CreateSecondsFormatter = function()
                local formatter = { calls = {} }
                local function setter(name)
                    return function(_, value) formatter.calls[name] = value end
                end
                formatter.SetDefaultAbbreviation = setter("SetDefaultAbbreviation")
                formatter.SetMinInterval = setter("SetMinInterval")
                formatter.SetMaxInterval = setter("SetMaxInterval")
                formatter.SetRounding = setter("SetRounding")
                formatter.SetDesiredUnitCount = setter("SetDesiredUnitCount")
                formatter.SetCanRoundUpLastUnit = setter("SetCanRoundUpLastUnit")
                formatter.SetMillisecondsThreshold = setter("SetMillisecondsThreshold")
                formatter_instance = formatter
                return formatter
            end,
            CreateNumericRuleFormatter = function()
                local formatter = { calls = {} }
                formatter.AddBreakpoint = function(_, breakpoint)
                    formatter.breakpoint = breakpoint
                    formatter.calls.AddBreakpoint = true
                end
                formatter.Format = function(_, value) return tostring(math.floor(value)) end
                formatter_instance = formatter
                return formatter
            end,
        }
        env.C_CurveUtil = {
            CreateColorCurve = function()
                local curve = { points = {} }
                function curve:AddPoint(x, color)
                    curve.points[#curve.points + 1] = { x = x, color = color }
                end
                return curve
            end,
        }
        env.C_DurationUtil = {
            CreateDurationTextBinding = function()
                local b = { enabled = false }
                function b:SetFontString(fs)
                    b.font_string = fs
                    -- The client attaches the secret Text aspect to the inbound string.
                    if fs then
                        fs.secret_text_aspect = true
                    end
                end
                function b:SetFormatter(f) b.formatter = f end
                function b:SetTextFormat(fmt, components)
                    b.text_format = fmt
                    b.text_format_components = components
                end
                function b:SetUpdateInterval(v) b.update_interval = v end
                function b:SetZeroDurationText(t) b.zero_text = t end
                function b:SetExpiredText(t) b.expired_text = t end
                function b:SetDuration(object)
                    b.duration = object
                    binding_set_duration_calls = binding_set_duration_calls + 1
                end
                function b:SetEnabled(value)
                    b.enabled = value and true or false
                    binding_enabled_calls = binding_enabled_calls + 1
                    if b.enabled and b.font_string and b.duration then
                        -- The client formats; the addon handed it the opaque object only.
                        -- The client-side writer bypasses the tainted-caller SetText guard.
                        b.font_string.text = "4"
                    end
                end
                function b:Enable() b:SetEnabled(true) end
                function b:Disable()
                    b.enabled = false
                    binding_disable_calls = binding_disable_calls + 1
                end
                function b:SetTextColorCurve(curve, property)
                    b.curve, b.curve_property = curve, property
                end
                function b:HasSecretValues() return false end
                binding_instance = b
                return b
            end,
        }
    end
    env.IsSpellInRange = function(name, unit)
        range_reads = range_reads + 1
        if range_impl then return range_impl(name, unit) end
        return 1
    end
    if not opts.bare_apis then
        env.GetInventoryItemID = function(_, slot) return item_ids[slot] end
        env.GetInventoryItemTexture = function(_, slot) return item_textures[slot] end
        env.GetInventoryItemCooldown = function(_, slot)
            local cd = item_cooldowns[slot]
            if not cd then
                return 0, 0, 0
            end
            if cd.restricted then
                -- A secret-timing read (SEC-10): the raw client hands secret numbers;
                -- compat degrades them to the idle shape plus the fourth `restricted`
                -- return, and that is what the HUD must consume.
                return secret(900301), secret(900302), secret(900303)
            end
            if cd.table_shape then
                -- Mainline SpellCooldownInfo shape: the compat wrapper must unfold it.
                return { startTime = cd.start or 0, duration = cd.duration or 0,
                    isEnabled = cd.enable == 1 }
            end
            return cd.start or 0, cd.duration or 0, cd.enable or 1
        end
        env.CombatLogGetCurrentEventInfo = function()
            if cleu_impl then
                return cleu_impl()
            end
            return nil
        end
        env.IsSpellUsable = function(name)
            usable_reads = usable_reads + 1
            if usable_impl then return usable_impl(name) end
            return true, false
        end
        env.C_EventUtils = { IsEventValid = function() return true end }
    else
        env.C_EventUtils = { IsEventValid = function() return false end }
    end

    local ST = {
        PALADIN = {},
        HUNTER = {},
        WARRIOR = {},
        DRUID = {},
        SHAMAN = {},
        ROGUE = {},
        player_class = "PALADIN",
        interfaces_are_initialised = true,
        player_guid = "Player-1",
        in_combat = false,
        twist_active_seals_count = 0,
        gcd = {},
        db = { profile = { enabled = true } },
    }
    function ST.get_class_table() return class_db end
    function ST.get_hand_table()
        return { bar_width = 275, border_width = 2, text_font = "Expressway" }
    end
    function ST.convert_color(_, t)
        return t[1] / 255, t[2] / 255, t[3] / 255, t[4]
    end

    local LCG = {}
    function LCG.PixelGlow_Start() lcg_starts = lcg_starts + 1 end
    function LCG.PixelGlow_Stop() lcg_stops = lcg_stops + 1 end
    local LSM = {}
    if opts.lsm_throw then
        function LSM.Fetch() error("LSM probe throw") end
    elseif opts.lsm_font_nil then
        function LSM.Fetch() return nil end
    else
        function LSM.Fetch(_, mediatype)
            if mediatype == "font" then return "Fonts\\FRIZQT__.TTF" end
            return nil
        end
    end
    function LSM.HashTable() return {} end
    local libraries = {}
    env.LibStub = setmetatable({
        -- Real modules (LibGlobalCooldown) register themselves through LibStub:NewLibrary.
        NewLibrary = function(_, major)
            libraries[major] = libraries[major] or {}
            return libraries[major]
        end,
    }, {
        __call = function(_, major)
            if major == "AceAddon-3.0" then
                return { GetAddon = function() return ST end }
            elseif major == "LibCustomGlow-1.0" then
                return LCG
            elseif major == "LibSharedMedia-3.0" then
                if opts.no_lsm then
                    return nil
                end
                return LSM
            elseif major == "CallbackHandler-1.0" then
                return {
                    New = function()
                        local cb = {}
                        function cb:Fire(event, ...)
                            lib_fired[#lib_fired + 1] = { event = event, args = { ... } }
                            local fn = lib_registered[event]
                            if fn then fn(event, ...) end
                        end
                        function cb:RegisterCallback(event, fn)
                            lib_registered[event] = fn
                        end
                        return cb
                    end,
                }
            end
            return nil
        end,
    })

    local st = {}
    local modules = { "compat.lua", "utils.lua", "guard.lua", "nextaction.lua", "hud_shared.lua", "hud.lua", "classes/paladin.lua" }
    if opts.lib_gcd then
        modules[#modules + 1] = "LibGlobalCooldown.lua"
    end
    -- opts.class: build the sandbox for another class instead (player_class + its
    -- module). The paladin module always loads first so the shared-provider
    -- sections above keep their fixtures; the class module under test loads last.
    if opts.class and opts.class ~= "PALADIN" then
        ST.player_class = opts.class
        modules[#modules + 1] = "classes/" .. opts.class:lower() .. ".lua"
    end
    for i = 1, #modules do
        local chunk = assert(loadfile(ROOT .. modules[i]))
        setfenv(chunk, env)
        chunk("SwedgeTimer", st)
        -- Operator order 2026-10-21: a wrapped class file registers its body as a
        -- loader; the sandbox activates it exactly as main.lua does at init.
        local class = modules[i]:match("classes/(%a+)%.lua")
        if class and type(st.class_loaders) == "table"
            and type(st.class_loaders[class:upper()]) == "function" then
            st.class_loaders[class:upper()]()
        end
    end
    return { env = env, st = st, ST = ST, LCG = LCG }
end

--=========================================================================================
-- 1) Frozen contract: module surface + slot descriptor validation
--=========================================================================================
local main = build()
local st, ST = main.st, main.ST
local HUD = st.hud
check(type(HUD) == "table", "hud.lua defines st.hud")
check(type(HUD.init) == "function" and type(HUD.ensure_created) == "function"
    and type(HUD.on_update) == "function" and type(HUD.on_bar_update) == "function"
    and type(HUD.validate_slot) == "function" and type(HUD.paint) == "function"
    and type(HUD.trinket_state) == "function" and type(HUD.preview_state) == "function",
    "hud.lua exposes the documented entry points")
check(type(ST.PALADIN.get_hud_state) == "function", "classes/paladin.lua defines the provider")
check(type(ST.PALADIN.HUD_SLOTS) == "table", "classes/paladin.lua defines HUD_SLOTS")

eq(HUD.validate_slot({ key = "a", kind = "spell", spell = 1 }, true), true,
    "spell slot with provider is valid")
eq(HUD.validate_slot({ key = "a", kind = "spell", spell = 1 }, false), false,
    "spell slot without provider is rejected")
eq(HUD.validate_slot({ key = "a", kind = "spell" }, true), false,
    "spell slot without an icon source is rejected")
eq(HUD.validate_slot({ key = "a", texture = "T" }, true), true,
    "texture-only spell slot is valid")
eq(HUD.validate_slot({ key = "a", kind = "trinket", inv_slot = 13 }, false), true,
    "trinket slot needs no provider")
eq(HUD.validate_slot({ key = "a", kind = "trinket", inv_slot = 99 }, false), false,
    "trinket slot with a foreign inventory slot is rejected")
eq(HUD.validate_slot({ key = "", kind = "spell", spell = 1 }, true), false,
    "empty key is rejected")
eq(HUD.validate_slot({ key = "a", kind = "wat" }, true), false,
    "unknown kind is rejected")
eq(HUD.validate_slot(nil, true), false, "nil descriptor is rejected")

local paladin_slots = ST.PALADIN.HUD_SLOTS
eq(#paladin_slots, 14, "the paladin declares fourteen HUD slots (archive 7 + soc/sob/how/HS/AM mirror + the WotLK utility band)")
local expected_keys = { "cs", "judgement", "consecration", "exorcism", "trinket1", "trinket2", "wings",
    "soc", "sob", "how", "holy_shock", "aura_mastery", "hor", "how_wrath" }
local slot_by_key = {}
local order_ok, descriptors_ok = true, true
for i = 1, #paladin_slots do
    local slot = paladin_slots[i]
    slot_by_key[slot.key] = slot
    if slot.key ~= expected_keys[i] then order_ok = false end
    if not HUD.validate_slot(slot, true) then descriptors_ok = false end
end
check(order_ok, "the slot order is the archive's")
check(descriptors_ok, "every paladin descriptor passes the contract")
eq(paladin_slots[1].spell, 35395, "Crusader Strike keeps the archive id")
eq(paladin_slots[2].spell, 20271, "Judgement keeps the archive id")
eq(paladin_slots[3].spell, 26573, "Consecration keeps the archive id")
eq(paladin_slots[4].spell, 879, "Exorcism uses the rank-1 id that resolves on every family")
eq(paladin_slots[5].kind, "trinket", "slot 5 is a trinket slot")
eq(paladin_slots[5].inv_slot, 13, "trinket 1 reads inventory slot 13")
eq(paladin_slots[6].inv_slot, 14, "trinket 2 reads inventory slot 14")
eq(paladin_slots[7].spell, 31884, "Avenging Wrath keeps the archive id")
eq(paladin_slots[8].spell, 20375, "soc mirrors the guide's Seal of Command id")
eq(paladin_slots[9].spell, 31892, "sob mirrors the guide's twist-seal id (TBC Blood)")
eq(paladin_slots[10].spell, 24275, "how mirrors the guide's Hammer of Wrath rank-1 id")
eq(paladin_slots[11].spell, 20930, "holy_shock mirrors the guide's max-rank id")
eq(paladin_slots[12].spell, 407624, "aura_mastery mirrors the guide's legs-rune id")
eq(paladin_slots[13].key, "hor", "slot 13 is the WotLK APL's Hand of Reckoning")
eq(paladin_slots[13].spell, 67485, "hor carries the APL's Hand of Reckoning id")
eq(paladin_slots[14].key, "how_wrath", "slot 14 is the WotLK APL's Hammer of Wrath")
eq(paladin_slots[14].spell, 48806, "how_wrath carries the APL's WotLK Hammer of Wrath id")

-- Twist stays guide-only (deferred like shaman's 13→8): the composite timing cue
-- has no single live spell flag without engine coupling, and the guide frame
-- already covers it.
do
    local pal_keys = {}
    for i = 1, #paladin_slots do pal_keys[paladin_slots[i].key] = true end
    check(pal_keys.twist ~= true, "the HUD ships no twist slot (guide-only, deferred)")
    check(pal_keys.soc == true, "the HUD mirrors soc")
    check(pal_keys.sob == true, "the HUD mirrors sob")
    check(pal_keys.how == true, "the HUD mirrors how")
    check(pal_keys.holy_shock == true, "the HUD mirrors holy_shock")
    check(pal_keys.aura_mastery == true, "the HUD mirrors aura_mastery")
    check(pal_keys.hor == true, "the HUD mirrors the utility band's hor")
    check(pal_keys.how_wrath == true, "the HUD mirrors the utility band's how_wrath")
end

--=========================================================================================
-- 2) Pre-init and combat-lockdown safety
--=========================================================================================
local ok1, err1 = pcall(HUD.on_update, ST, 0.2)
check(ok1, "on_update before creation does not error (" .. tostring(err1) .. ")")
eq(HUD.frame, nil, "nothing is created before init")
local frames_before = created_frames
lockdown = true
local ok2, err2 = pcall(HUD.init, ST)
check(ok2, "init under combat lockdown does not error (" .. tostring(err2) .. ")")
eq(created_frames, frames_before, "no frames are created under lockdown")
eq(HUD.frame, nil, "the HUD stays uncreated under lockdown")
eq(HUD.pending_create, true, "the creation is deferred, not lost")
lockdown = false
HUD.on_bar_update(ST, "mainhand")
check(HUD.frame ~= nil, "the class hook retries the deferred creation")
eq(HUD.pending_create, false, "the deferral latch clears once created")
eq(#HUD.icons, 14, "all fourteen valid slots build an icon")
eq(created_frames, frames_before + 59,
    "exactly the HUD frame, the icon children, the event frame and the driver are created")

--=========================================================================================
-- 3) Construction, layout and the option-driven re-flow
--=========================================================================================
local icon_cs = HUD.icons[1]
eq(icon_cs.slot.key, "cs", "the icons follow the descriptor order")
eq(icon_cs.texture.texture, "icon_cs", "the icon shows the spell's texture")
eq(icon_cs.show_key, "hud_show_cs", "the per-slot toggle key is derived once")
check(HUD.frame.shown, "an enabled HUD shows")
-- the two empty trinkets + how/HS/AM (unknown on TBC) hide, so seven icons form the row
eq(HUD.frame.width, 7 * 36 + 6 * 2, "the row is sized to the shown icons plus spacing")
eq(HUD.frame.height, 36, "the row is one icon tall")
check(icon_cs.shown, "an enabled slot is shown")
eq(icon_cs.point[1], "LEFT", "the first icon anchors to the row's left edge")
near(icon_cs.point[4], 0, 1e-9, "the first icon sits at offset 0")
eq(HUD.icons[2].point[4], 38, "the second icon sits one icon + spacing over")

class_db.hud_show_cs = false
eq(HUD.layout_changed(ST), true, "a slot toggle registers as a layout change")
HUD.on_bar_update(ST, "mainhand")
eq(icon_cs.wanted, false, "the disabled slot is no longer wanted")
check(not icon_cs.shown, "the disabled slot hides")
near(HUD.icons[2].point[4], 0, 1e-9, "the row re-flows without the hidden slot")
class_db.hud_show_cs = true
HUD.apply_settings(ST)

class_db.hud_icon_size = 40
eq(HUD.layout_changed(ST), true, "an icon-size change registers as a layout change")
HUD.apply_settings(ST)
eq(HUD.frame.width, 7 * 40 + 6 * 2, "the new icon size re-flows the row")
class_db.hud_icon_size = 36
HUD.apply_settings(ST)

-- trinket occupancy drives its own re-flow (the archive's layout_key rule)
eq(HUD.icon_should_show(ST, HUD.icons[5], false), false, "an empty trinket slot hides")
item_ids[13] = 28830
item_textures[13] = "tex_dst"
HUD.read_trinkets()
eq(HUD.layout_changed(ST), true, "a filled trinket slot registers as a layout change")
HUD.apply_settings(ST)
eq(HUD.icon_should_show(ST, HUD.icons[5], false), true, "a filled trinket slot shows")
check(HUD.icons[5].shown, "the filled trinket icon is shown")
eq(HUD.icon_should_show(ST, HUD.icons[5], true), true, "design mode shows the slot regardless")

--=========================================================================================
-- 4) paint: swipe set-once, text rules, tints, glow
--=========================================================================================
do
    local icon = HUD.icons[1]
    local cd = icon.cooldown
    eq(cd.noCooldownCount, true, "the cooldown sets noCooldownCount")
    eq(cd.noOCC, true, "the cooldown sets noOCC")
    eq(cd.hideText, true, "the cooldown sets hideText")
    eq(icon.noCooldownCount, true, "the icon sets noCooldownCount")
    eq(icon.noOCC, true, "the icon sets noOCC")
    eq(icon.hideText, true, "the icon sets hideText")
    eq(cd.hide_numbers, true, "the cooldown hides native countdown numbers")
    clock = 100
    HUD.paint(ST, icon, { remaining = 5, duration = 6, text_remaining = 5, desaturate = true }, clock)
    eq(cd.cooldown_sets, 1, "a cooldown starts its swipe once")
    near(cd.cooldown_start, 99, 1e-9, "the swipe start is derived from remaining/duration")
    eq(cd.cooldown_duration, 6, "the swipe carries the full duration")
    eq(cd.reverse, false, "a plain cooldown is not reversed")
    check(cd.shown, "the swipe is shown")
    eq(icon.text.text, "5", "the countdown text shows the remaining seconds")
    near(icon.text.color[1], 250 / 255, 1e-6, "the normal text colour applies")
    eq(icon.texture.desaturated, true, "the icon desaturates while on cooldown")
    check(icon.texture.color == nil or icon.texture.color[1] == 1,
        "the icon keeps its white tint")

    -- the same cooldown one tick later: no second SetCooldown, same text
    clock = 100.05
    HUD.paint(ST, icon, { remaining = 4.95, duration = 6, text_remaining = 4.95, desaturate = true }, clock)
    eq(cd.cooldown_sets, 1, "the swipe is set once per cooldown, not per tick")
    eq(icon.text.text, "5", "an unchanged displayed value does not rebuild the text")

    -- a restarted cooldown re-sets the swipe
    clock = 106
    HUD.paint(ST, icon, { remaining = 6, duration = 6, text_remaining = 6, desaturate = true }, clock)
    eq(cd.cooldown_sets, 2, "a restarted cooldown re-sets the swipe")
    eq(icon.text.text, "6", "the restarted cooldown shows its full time")

    -- warning window: one decimal and the warn colour
    clock = 108
    HUD.paint(ST, icon, { remaining = 2.6, duration = 6, text_remaining = 2.6, desaturate = true }, clock)
    eq(icon.text.text, "2.6", "under 3 s the text keeps one decimal")
    near(icon.text.color[2], 102 / 255, 1e-6, "under 3 s the warn colour applies")

    -- a GCD-length swipe never carries text
    clock = 110
    HUD.paint(ST, icon, { remaining = 1.2, duration = 1.5, text_remaining = 1.2 }, clock)
    eq(cd.cooldown_duration, 1.5, "the GCD replaces the swipe")
    eq(icon.text.hidden, true, "a GCD-length swipe hides the text")

    -- show_text off hides the text of a real cooldown too
    class_db.hud_show_text = false
    HUD.paint(ST, icon, { remaining = 4, duration = 6, text_remaining = 4, desaturate = true }, clock)
    eq(icon.text.hidden, true, "show_text off: the text hides")
    class_db.hud_show_text = true

    -- expired cooldown clears the swipe
    clock = 111
    HUD.paint(ST, icon, {}, clock)
    eq(cd.cooldown_duration, 0, "an idle state clears the cooldown")
    eq(icon.text.hidden, true, "an idle state hides the text")
    eq(icon.texture.desaturated, false, "an idle state clears the desaturation")

    -- mana / range tints (mana wins)
    HUD.paint(ST, icon, { usable = false }, clock)
    eq(icon.texture.color[1], 0.5, "no mana tints the icon blue")
    HUD.paint(ST, icon, { in_range = false }, clock)
    eq(icon.texture.color[1], 1, "out of range tints the icon red")
    eq(icon.texture.color[2], 0.25, "the red tint uses the archive's component")
    HUD.paint(ST, icon, { usable = false, in_range = false }, clock)
    eq(icon.texture.color[3], 1, "with both cues up the no-mana tint wins")
    class_db.hud_mana_tint = false
    HUD.paint(ST, icon, { usable = false }, clock)
    eq(icon.texture.color[1], 1, "mana tint off: no blue tint")
    class_db.hud_mana_tint = true
    class_db.hud_range_tint = false
    HUD.paint(ST, icon, { in_range = false }, clock)
    eq(icon.texture.color[1], 1, "range tint off: no red tint")
    class_db.hud_range_tint = true
    HUD.paint(ST, icon, {}, clock)

    -- desaturate option gate
    class_db.hud_desaturate = false
    HUD.paint(ST, icon, { desaturate = true }, clock)
    eq(icon.texture.desaturated, false, "desaturate off: a grey state is not painted")
    class_db.hud_desaturate = true

    -- glow gate
    lcg_starts, lcg_stops = 0, 0
    HUD.paint(ST, icon, { glow = true }, clock)
    eq(lcg_starts, 1, "a glow state starts the proc glow")
    HUD.paint(ST, icon, { glow = true }, clock)
    eq(lcg_starts, 1, "the glow is not restarted every tick")
    HUD.paint(ST, icon, {}, clock)
    eq(lcg_stops, 1, "the glow stops when the state clears")
    class_db.hud_glow_enabled = false
    HUD.paint(ST, icon, { glow = true }, clock)
    eq(lcg_starts, 1, "glow option off: no glow starts")
    class_db.hud_glow_enabled = true

    -- hidden states are skipped by paint
    HUD.paint(ST, icon, { remaining = 5, duration = 6, text_remaining = 5 }, clock)
    local text_before = icon.text.text
    HUD.paint(ST, icon, { hidden = true }, clock)
    eq(icon.text.text, text_before, "a hidden state paints nothing")
    eq(cd.cooldown_duration, 6, "a hidden state leaves the swipe alone")

    -- the pure formatter
    eq(HUD.format_time(3.4), "3", "format_time rounds to whole seconds above 3")
    eq(HUD.format_time(2.96), "3.0", "format_time keeps one decimal under 3")
    eq(HUD.format_time(0.04), "0.0", "format_time floors tiny values to 0.0")
end

--=========================================================================================
-- 5) Option gates: off slots read nothing and run no provider
--=========================================================================================
do
    local all_keys = { "hud_show_cs", "hud_show_judgement", "hud_show_consecration",
        "hud_show_exorcism", "hud_show_trinket1", "hud_show_trinket2", "hud_show_wings",
        "hud_show_soc", "hud_show_sob", "hud_show_how", "hud_show_holy_shock",
        "hud_show_aura_mastery", "hud_show_hor", "hud_show_how_wrath" }
    local real_state = ST.PALADIN.get_hud_state
    local provider_calls = 0
    ST.PALADIN.get_hud_state = function(self2, slot2, now2)
        provider_calls = provider_calls + 1
        return real_state(self2, slot2, now2)
    end
    for i = 1, #all_keys do class_db[all_keys[i]] = false end
    HUD.apply_settings(ST)
    cooldown_reads, provider_calls = 0, 0
    HUD.update_display(ST)
    eq(cooldown_reads, 0, "all slots off: no cooldown API reads")
    eq(provider_calls, 0, "all slots off: the provider never runs")
    class_db.hud_show_cs = true
    HUD.apply_settings(ST)
    cooldown_reads, provider_calls = 0, 0
    HUD.update_display(ST)
    eq(provider_calls, 1, "one enabled slot: the provider runs exactly once")
    check(cooldown_reads >= 1, "one enabled slot: its cooldown is read")
    ST.PALADIN.get_hud_state = real_state
    for i = 1, #all_keys do class_db[all_keys[i]] = true end
    HUD.apply_settings(ST)
end

--=========================================================================================
-- 6) Trinket tracker and state machine (fake clock)
--=========================================================================================
do
    local slot13 = slot_by_key.trinket1
    clock = 200
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    HUD.read_trinket(13)
    local t13 = HUD.trinkets[13]
    eq(t13.item, 28830, "the tracker reads the equipped item id")
    eq(t13.buff, 34775, "the item's proc buff comes from the local table")
    eq(t13.icd, 20, "the item's internal cooldown comes from the local table")
    eq(t13.texture, "tex_dst", "the tracker latches the item texture")

    -- proc buff up: swipe counts down, no desaturation
    aura_list = { { name = "Lust for Battle", duration = 10, expiration = clock + 8, spell_id = 34775 } }
    local s = HUD.trinket_state(ST, slot13, clock)
    eq(s.duration, 10, "the proc's full duration is carried")
    near(s.remaining, 8, 1e-9, "the proc's remaining time is carried")
    near(s.start, clock + 8 - 10, 1e-9, "the proc swipe start is its application time")
    eq(s.reverse, nil, "a proc swipe counts down")
    eq(s.texture, "tex_dst", "the state carries the item texture")
    eq(s.desaturate, nil, "a proc does not grey the icon")

    -- the proc landing (CLEU) starts the internal cooldown
    HUD.on_aura_applied(ST, "Player-1", 34775, clock)
    near(t13.icd_expires, clock + 20, 1e-9, "the CLEU application starts the ICD")
    aura_list = {}
    s = HUD.trinket_state(ST, slot13, clock)
    eq(s.reverse, true, "the internal cooldown shows as a reversed swipe")
    eq(s.duration, 20, "the ICD swipe carries the ICD length")
    near(s.remaining, 20, 1e-9, "the ICD remaining counts down from the application")
    near(s.start, clock, 1e-9, "the ICD swipe start is the application time")

    -- foreign guid and unrelated spells are ignored
    local icd_before = t13.icd_expires
    HUD.on_aura_applied(ST, "Other-1", 34775, clock + 5)
    near(t13.icd_expires, icd_before, 1e-9, "a foreign destination guid is ignored")
    HUD.on_aura_applied(ST, "Player-1", 99999, clock + 5)
    near(t13.icd_expires, icd_before, 1e-9, "an unrelated spell id is ignored")

    -- on-use cooldown wins over the proc and the ICD
    item_cooldowns[13] = { start = clock - 5, duration = 120, enable = 1 }
    s = HUD.trinket_state(ST, slot13, clock)
    near(s.remaining, 115, 1e-9, "the on-use cooldown is what the icon counts")
    eq(s.duration, 120, "the on-use swipe carries the item's duration")
    eq(s.start, clock - 5, "the on-use swipe keeps the server's start")
    eq(s.desaturate, true, "an on-use cooldown greys the icon")

    -- a GCD-length cooldown is not an on-use cooldown
    item_cooldowns[13] = { start = clock, duration = 1.5, enable = 1 }
    s = HUD.trinket_state(ST, slot13, clock)
    near(s.remaining, 20, 1e-9, "a 1.5 s (GCD-length) cooldown is ignored")
    eq(s.reverse, true, "the ICD still shows behind it")

    -- a disabled cooldown is ignored too
    item_cooldowns[13] = { start = clock - 5, duration = 120, enable = 0 }
    s = HUD.trinket_state(ST, slot13, clock)
    eq(s.duration, 20, "an unenabled cooldown is ignored")
    item_cooldowns[13] = nil

    -- a Mainline SpellCooldownInfo-shaped reading (a table, not the classic
    -- multi-return) is unfolded by compat's wrapper and drives the same paths
    item_cooldowns[13] = { start = clock - 5, duration = 120, enable = 1, table_shape = true }
    local ws, wd, we = st.api.GetInventoryItemCooldown(13)
    near(ws, clock - 5, 1e-9, "a table-shaped item cooldown unwraps its start")
    eq(wd, 120, "a table-shaped item cooldown unwraps its duration")
    eq(we, 1, "a table-shaped item cooldown normalises its enabled flag")
    s = HUD.trinket_state(ST, slot13, clock)
    near(s.remaining, 115, 1e-9, "the unfolded cooldown drives the trinket state machine")
    item_cooldowns[13] = nil

    -- the ICD expires and clears its stamp
    clock = clock + 25
    s = HUD.trinket_state(ST, slot13, clock)
    eq(s.duration, nil, "an expired ICD clears the swipe")
    eq(t13.icd_expires, nil, "the expired ICD stamp is dropped")

    -- an item swap resets the tracker
    item_ids[13] = 29383
    item_textures[13] = "tex_brooch"
    HUD.read_trinket(13)
    eq(t13.item, 29383, "the swap is picked up")
    eq(t13.buff, 35166, "the new item's buff replaces the old one")
    eq(t13.icd, nil, "the new item has no ICD entry")
    eq(t13.icd_expires, nil, "the swap drops the old ICD stamp")
    HUD.on_aura_applied(ST, "Player-1", 35166, clock)
    eq(t13.icd_expires, nil, "no ICD entry: the CLEU application changes nothing")

    -- the CLEU event route unpacks the payload like the archive
    item_ids[13] = 28830
    HUD.read_trinket(13)
    cleu_impl = function()
        return 1, "SPELL_AURA_APPLIED", false, "Player-1", "Player", 0, 0,
            "Player-1", "Player", 0, 0, 34775, "Lust for Battle", 1, "BUFF"
    end
    HUD.on_combat_log_event(ST)
    near(t13.icd_expires, clock + 20, 1e-9, "the CLEU route starts the ICD")
    cleu_impl = nil

    -- an empty slot hides again
    item_ids[13] = nil
    HUD.read_trinket(13)
    eq(HUD.icon_should_show(ST, HUD.icons[5], false), false, "an emptied slot hides again")
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    HUD.read_trinket(13)
    HUD.apply_settings(ST)
end

--=========================================================================================
-- 7) Paladin provider: live readers
--=========================================================================================
do
    clock = 300
    ST.gcd = {}
    ST.in_combat = false
    ST.twist_active_seals_count = 0

    cooldowns["Crusader Strike"] = { start = clock - 3, duration = 6 }
    local s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    near(s.remaining, 3, 1e-9, "CS remaining comes from the client cooldown")
    eq(s.duration, 6, "CS carries its full cooldown")
    eq(s.desaturate, true, "an on-cooldown CS greys out")
    near(s.text_remaining, 3, 1e-9, "the cooldown text is the remaining time")

    -- the GCD echo: the real cooldown is remembered (the guide's latch) and the
    -- shorter echo only caps what is still shown
    cooldowns["Crusader Strike"] = { start = clock, duration = 1.3 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    near(s.remaining, 1.3, 1e-9, "a GCD echo caps the latched CS cooldown")

    -- unknown CS (no talent): nothing to count, and the GCD swipe takes over
    cooldowns["Crusader Strike"] = nil
    known_spells["Crusader Strike"] = false
    ST.gcd = { expires = clock + 1.2, spell_length = 1.5 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    near(s.remaining, 1.2, 1e-9, "an unknown CS falls through to the GCD swipe")
    eq(s.duration, 1.5, "the GCD swipe carries the GCD length")
    known_spells["Crusader Strike"] = true

    -- Judgement and Avenging Wrath never take the GCD swipe
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.judgement, clock)
    eq(s.remaining, nil, "Judgement never borrows the GCD")
    ST.in_combat = true
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.wings, clock)
    eq(s.remaining, nil, "Wings never borrow the GCD")
    eq(s.glow, true, "ready Wings glow in combat")
    ST.in_combat = false
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.wings, clock)
    eq(s.glow, false, "out of combat Wings do not glow")

    -- Consecration takes the GCD swipe, and its live cooldown is name-based
    ST.gcd = { expires = clock + 1.0, spell_length = 1.5 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.consecration, clock)
    near(s.remaining, 1.0, 1e-9, "Consecration takes the GCD swipe")
    cooldowns["Consecration"] = { start = clock - 2, duration = 8 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.consecration, clock)
    near(s.remaining, 6, 1e-9, "Consecration's real cooldown is read by name")
    eq(s.duration, 8, "Consecration carries its full cooldown")

    -- Wings' real cooldown ignores the GCD echo entirely
    cooldowns["Avenging Wrath"] = { start = clock, duration = 1.3 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.wings, clock)
    eq(s.remaining, nil, "a GCD echo on Wings is ignored")
    cooldowns["Avenging Wrath"] = { start = clock - 10, duration = 180 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.wings, clock)
    near(s.remaining, 170, 1e-9, "Wings' real cooldown is counted")
    eq(s.duration, 180, "Wings carries its real duration")

    -- Judgement greys without a seal
    cooldowns[20271] = nil
    ST.twist_active_seals_count = 0
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.judgement, clock)
    eq(s.desaturate, true, "Judgement greys without a seal")
    ST.twist_active_seals_count = 2
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.judgement, clock)
    eq(s.desaturate, nil, "Judgement with a seal is not greyed")

    -- Exorcism: grey unless Undead/Demon, glows then in combat and off cooldown
    target_exists = false
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.exorcism, clock)
    eq(s.desaturate, true, "Exorcism greys without a target")
    eq(s.glow, false, "no target: no glow")
    target_exists = true
    target_creature_type = "Humanoid"
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.exorcism, clock)
    eq(s.desaturate, true, "a Humanoid target does not enable Exorcism")
    target_creature_type = "Undead"
    ST.in_combat = true
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.exorcism, clock)
    eq(s.desaturate, nil, "an Undead target enables Exorcism")
    eq(s.glow, true, "an Undead target in combat makes Exorcism glow")
    cooldowns["Exorcism"] = { start = clock - 5, duration = 15 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.exorcism, clock)
    eq(s.glow, false, "on cooldown Exorcism does not glow")
    near(s.remaining, 10, 1e-9, "Exorcism's real cooldown is read by name")
    cooldowns["Exorcism"] = nil
    ST.in_combat = false

    -- Mirror slots (P-1): soc/sob aura swipe, how/HS/AM hidden on TBC (no signal).
    ST.gcd = {}
    ST.has_soc = true
    ST.soc_expires = clock + 20
    ST.soc_duration = 30
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.soc, clock)
    near(s.remaining, 20, 1e-9, "soc active shows the aura remaining")
    eq(s.duration, 30, "soc carries the tracked aura length")
    eq(s.hidden, nil, "soc with a live seal is not hidden")
    ST.has_soc = false
    ST.soc_expires = nil
    ST.soc_duration = nil
    ST.gcd = { expires = clock + 1.0, spell_length = 1.5 }
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.soc, clock)
    near(s.remaining, 1.0, 1e-9, "soc down borrows the GCD swipe (ready to cast)")
    eq(s.hidden, nil, "soc down is not hidden")
    ST.gcd = {}
    ST.has_sob = true
    ST.sob_expires = clock + 15
    ST.sob_duration = 30
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.sob, clock)
    near(s.remaining, 15, 1e-9, "sob active shows the aura remaining (TBC Blood)")
    eq(s.hidden, nil, "sob with a live seal is not hidden")
    ST.has_sob = false
    ST.sob_expires = nil
    ST.sob_duration = nil
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.how, clock)
    eq(s.hidden, true, "how hides on TBC (no execute signal)")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.holy_shock, clock)
    eq(s.hidden, true, "holy_shock hides on TBC (SoD-only)")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.aura_mastery, clock)
    eq(s.hidden, true, "aura_mastery hides on TBC (SoD-only)")

    -- The WotLK APL's UTILITY BAND (bench/paladin_apl_utility_build_2026-10-20.md
    -- §2): the two band mirrors hide on TBC. The toggle is ON here AND the book
    -- knows both spells (the TBC family queries by NAME - the class's name-vs-id
    -- rule), so the family gate is the only thing that can hide them - and a
    -- hidden slot performs no read at all.
    class_db.hud_show_hor = true
    class_db.hud_show_how_wrath = true
    known_spells["Hand of Reckoning"] = true
    known_spells["Hammer of Wrath"] = true
    local reads_before = cooldown_reads
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.hor, clock)
    eq(s.hidden, true, "hor hides on TBC even with the toggle on (the band is Wrath-only)")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.how_wrath, clock)
    eq(s.hidden, true, "how_wrath hides on TBC even with the toggle on (the band is Wrath-only)")
    eq(cooldown_reads, reads_before, "a hidden band slot performs no cooldown read")
    class_db.hud_show_hor = nil
    class_db.hud_show_how_wrath = nil
    known_spells["Hand of Reckoning"] = nil
    known_spells["Hammer of Wrath"] = nil
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.hor, clock)
    eq(s.hidden, true, "hor hides on TBC with the toggle unset (nil = off)")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.how_wrath, clock)
    eq(s.hidden, true, "how_wrath hides on TBC with the toggle unset (nil = off)")

    -- no-mana probe: gated by the option, degrades when absent
    ST.gcd = {}
    class_db.hud_mana_tint = false
    usable_reads = 0
    ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(usable_reads, 0, "mana tint off: no IsSpellUsable read")
    class_db.hud_mana_tint = true
    usable_reads = 0
    usable_impl = function() return false, true end
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(usable_reads, 1, "mana tint on: the probe is read once")
    eq(s.usable, false, "an insufficient-resource reading is reported")
    usable_impl = nil
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(s.usable, nil, "a usable reading reports nothing")

    -- range probe: gated by the option and by a target
    target_exists = false
    range_reads = 0
    ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(range_reads, 0, "no target: no range read")
    target_exists = true
    range_impl = function() return 0 end
    class_db.hud_range_tint = false
    range_reads = 0
    ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(range_reads, 0, "range tint off: no range read")
    class_db.hud_range_tint = true
    range_reads = 0
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    eq(range_reads, 1, "range tint on: the probe is read once")
    eq(s.in_range, false, "an out-of-range reading is reported")
    range_impl = nil
    target_exists = false
end

--=========================================================================================
-- 7b) Paladin mirror slots on Era: how/HS/AM lit, sob shows Righteousness
--=========================================================================================
do
    local e = build({ project = 2 })
    local est, EST = e.st, e.ST
    eq(est.family, "ERA", "mirror Era: the sandbox runs the ERA family")
    local eslots = EST.PALADIN.HUD_SLOTS
    local eby_key = {}
    for i = 1, #eslots do eby_key[eslots[i].key] = eslots[i] end
    eq(#eslots, 14, "mirror Era: fourteen slots ship on Era too")
    clock = 900
    EST.gcd = {}
    EST.in_combat = false
    EST.has_soc = true
    EST.soc_expires = clock + 20
    EST.soc_duration = 30
    local s = EST.PALADIN.get_hud_state(EST, eby_key.soc, clock)
    near(s.remaining, 20, 1e-9, "mirror Era: soc active shows the aura")
    EST.has_sor = true
    EST.sor_expires = clock + 12
    EST.sor_duration = 30
    s = EST.PALADIN.get_hud_state(EST, eby_key.sob, clock)
    near(s.remaining, 12, 1e-9, "mirror Era: sob shows Righteousness (twist seal)")
    EST.has_sor = false
    EST.sor_expires = nil
    EST.has_soc = false
    EST.soc_expires = nil
    -- how lit: known HoW on cooldown, then ready + glow in combat.
    known_spells[24275] = true
    cooldowns[24275] = { start = clock - 2, duration = 6 }
    s = EST.PALADIN.get_hud_state(EST, eby_key.how, clock)
    near(s.remaining, 4, 1e-9, "mirror Era: how remaining comes from the client cooldown")
    eq(s.desaturate, true, "mirror Era: on-cooldown how greys out")
    eq(s.glow, false, "mirror Era: on-cooldown how does not glow")
    cooldowns[24275] = nil
    EST.gcd = {}
    EST.in_combat = true
    s = EST.PALADIN.get_hud_state(EST, eby_key.how, clock)
    eq(s.remaining, nil, "mirror Era: ready how with no GCD shows no swipe")
    eq(s.glow, true, "mirror Era: ready how glows in combat")
    EST.in_combat = false
    s = EST.PALADIN.get_hud_state(EST, eby_key.how, clock)
    eq(s.glow, false, "mirror Era: out of combat how does not glow")
    -- HS lit: known max rank on cooldown, then ready + glow.
    known_spells[24275] = nil
    known_spells[20930] = true
    cooldowns[20930] = { start = clock - 5, duration = 30 }
    s = EST.PALADIN.get_hud_state(EST, eby_key.holy_shock, clock)
    near(s.remaining, 25, 1e-9, "mirror Era: HS remaining comes from the client cooldown")
    eq(s.desaturate, true, "mirror Era: on-cooldown HS greys out")
    cooldowns[20930] = nil
    EST.in_combat = true
    s = EST.PALADIN.get_hud_state(EST, eby_key.holy_shock, clock)
    eq(s.glow, true, "mirror Era: ready HS glows in combat")
    EST.in_combat = false
    -- AM lit: known rune on cooldown, then ready + glow; unknown hides.
    known_spells[20930] = nil
    known_spells[407624] = true
    cooldowns[407624] = { start = clock - 10, duration = 120 }
    s = EST.PALADIN.get_hud_state(EST, eby_key.aura_mastery, clock)
    near(s.remaining, 110, 1e-9, "mirror Era: AM remaining comes from the client cooldown")
    cooldowns[407624] = nil
    EST.in_combat = true
    s = EST.PALADIN.get_hud_state(EST, eby_key.aura_mastery, clock)
    eq(s.glow, true, "mirror Era: ready AM glows in combat")
    EST.in_combat = false
    known_spells[407624] = nil
    s = EST.PALADIN.get_hud_state(EST, eby_key.aura_mastery, clock)
    eq(s.hidden, true, "mirror Era: unknown AM hides (no signal)")
    cooldowns[24275] = nil
    cooldowns[20930] = nil
    cooldowns[407624] = nil
    known_spells[24275] = nil
    known_spells[20930] = nil
end

--=========================================================================================
-- 7c) Paladin utility-band mirrors on Wrath: hor (67485) + how_wrath (48806)
--=========================================================================================
-- The WotLK APL's UTILITY BAND (bench/paladin_apl_utility_build_2026-10-20.md §2):
-- Hand of Reckoning (the APL's i=1) and the WotLK Hammer of Wrath (i=2). The HUD
-- mirrors are display-only, the druid Claw shape (classes/druid.lua:2685): the
-- slot hides unless hud_show_<key> reads exactly true (nil = off), so a fresh
-- profile's row is unchanged.
do
    local w = build({ project = 11 })
    local W = w.ST
    local wslots = W.PALADIN.HUD_SLOTS
    local wby_key = {}
    for i = 1, #wslots do wby_key[wslots[i].key] = wslots[i] end
    eq(w.st.family, "WRATH", "mirror Wrath: the sandbox runs the WRATH family")
    eq(#wslots, 14, "mirror Wrath: fourteen slots ship on Wrath too")
    eq(wby_key.hor.spell, 67485, "mirror Wrath: hor carries the APL's Hand of Reckoning id")
    eq(wby_key.how_wrath.spell, 48806,
        "mirror Wrath: how_wrath carries the APL's WotLK Hammer of Wrath id")
    clock = 1000
    W.gcd = {}
    W.in_combat = false
    -- The book's answer is set FIRST, so each gate below is the ONLY thing that
    -- can hide the slot: the option gate, then the spell-book gate.
    known_spells[67485] = true
    known_spells[48806] = true

    -- The option gate: the toggle is unset on a fresh profile, so the slot hides
    -- and the row never grows.
    local s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    eq(s.hidden, true, "mirror Wrath: hor hides while hud_show_hor is unset (nil = off)")
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.hidden, true, "mirror Wrath: how_wrath hides while hud_show_how_wrath is unset")
    class_db.hud_show_hor = false
    s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    eq(s.hidden, true, "mirror Wrath: hor hides while hud_show_hor reads false")
    class_db.hud_show_hor = nil

    -- The spell-book gate: a build without the talent answers "not known" and
    -- the slot hides (never a wrong icon). The gate reads the STATE
    -- (compat.lua's api.is_spell_known_state), not the binary, so it tells the
    -- two answers apart: "not_known" (the player has no such spell - hides)
    -- and "unknown" (this client could not answer the question - fail-visible,
    -- shows, and the next tick asks again).
    class_db.hud_show_hor = true
    class_db.hud_show_how_wrath = true
    -- RE-CUT (2026-10-25, operator ruling): the Wrath/Titanforge book probe carries
    -- the localized NAME, so "unknown" must clear BOTH forms - the fixture's default
    -- book knows every spell's id AND name.
    known_spells[67485] = nil
    known_spells[48806] = nil
    known_spells["Hand of Reckoning"] = nil
    known_spells["Hammer of Wrath"] = nil
    s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    eq(s.hidden, true, "mirror Wrath: an unknown Hand of Reckoning hides (no signal)")
    eq(W.PALADIN.hud_band_spell_state.hor, "not_known",
        "mirror Wrath: the gate reads the state (the build has no talent)")
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.hidden, true, "mirror Wrath: an unknown WotLK Hammer of Wrath hides (no signal)")
    eq(W.PALADIN.hud_band_spell_state.how_wrath, "not_known",
        "mirror Wrath: the gate reads the state for the WotLK Hammer of Wrath")
    -- The client cannot answer: the probe declines (nil), so the state is
    -- "unknown". Fail-visible: the slot SHOWS (never hide on a question the
    -- client could not answer) and the next tick asks again.
    known_declines = true
    s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    eq(s.hidden, nil, "mirror Wrath: an unanswerable book SHOWS the slot (fail-visible)")
    eq(W.PALADIN.hud_band_spell_state.hor, "unknown",
        "mirror Wrath: the gate tells 'the client cannot answer' from 'not known'")
    known_declines = false
    known_spells[67485] = true
    known_spells[48806] = true
    known_spells["Hand of Reckoning"] = true
    known_spells["Hammer of Wrath"] = true

    -- Known + enabled: the cooldown reads BY NAME (rank-agnostic) and the client's
    -- own duration drives the swipe.
    cooldowns["Hand of Reckoning"] = { start = clock - 4, duration = 8 }
    s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    eq(s.hidden, nil, "mirror Wrath: a known, enabled hor is not hidden")
    eq(W.PALADIN.hud_band_spell_state.hor, "known",
        "mirror Wrath: the gate records the known answer")
    near(s.remaining, 4, 1e-9, "mirror Wrath: hor's cooldown reads by name")
    eq(s.duration, 8, "mirror Wrath: hor carries the client's own cooldown length")
    eq(s.desaturate, true, "mirror Wrath: an on-cooldown hor greys out")
    cooldowns["Hand of Reckoning"] = nil
    W.gcd = { expires = clock + 1.0, spell_length = 1.5 }
    s = W.PALADIN.get_hud_state(W, wby_key.hor, clock)
    near(s.remaining, 1.0, 1e-9, "mirror Wrath: a ready hor borrows the GCD swipe")
    W.gcd = {}

    -- The WotLK Hammer of Wrath is an execute-phase cast (the sim's own gate:
    -- IsExecutePhase20), so the mirror greys above 20 % target health. The spell
    -- is READY here: the on-cooldown grey must not mask the execute gate.
    cooldowns["Hammer of Wrath"] = { start = clock - 1, duration = 6 }
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.hidden, nil, "mirror Wrath: a known, enabled how_wrath is not hidden")
    near(s.remaining, 5, 1e-9, "mirror Wrath: how_wrath's cooldown reads by name")
    eq(s.duration, 6, "mirror Wrath: how_wrath carries the client's own cooldown length")
    cooldowns["Hammer of Wrath"] = nil
    target_exists = true
    target_health, target_health_max = 50, 100
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.desaturate, true, "mirror Wrath: how_wrath greys above the 20 % execute gate")
    target_health, target_health_max = 10, 100
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.desaturate, nil, "mirror Wrath: below 20 % target health how_wrath is not greyed")
    -- An unknown health claims nothing (the slot keeps its own state).
    target_health, target_health_max = nil, nil
    s = W.PALADIN.get_hud_state(W, wby_key.how_wrath, clock)
    eq(s.desaturate, nil, "mirror Wrath: an unknown target health claims nothing")
    target_exists = false
    target_health, target_health_max = nil, nil
    cooldowns["Hammer of Wrath"] = nil
    known_spells[67485] = nil
    known_spells[48806] = nil
    class_db.hud_show_hor = nil
    class_db.hud_show_how_wrath = nil
end

--=========================================================================================
-- 7d) Leveling gate: unknown spells hide, client-cannot-answer shows.
-- HUD.spell_known_allows (hud.lua) gates every spell icon per tick; a
-- provider-hidden verdict always wins (the gate only ADDS hides, never
-- revives). Binding: Era probes the spell ID, Anniversary the spell NAME -
-- separate legs below.
--=========================================================================================
do
    -- Unit pins: the gate's own truth table on the default TBC sandbox.
    eq(HUD.spell_known_allows(nil), true, "known gate: a nil slot shows (never a guess)")
    eq(HUD.spell_known_allows({}), true, "known gate: a slot without a spell defers to the provider")
    eq(HUD.spell_known_allows({ key = "trinket1", kind = "trinket", inv_slot = 13 }), true,
        "known gate: trinket slots are not gated")
    eq(HUD.spell_known_allows({ key = "cs", spell = 35395 }), true,
        "known gate: a known spell shows")
    -- TBC probes the NAME: nil-ing the name alone hides even while the id is
    -- still known (the id is never consulted on Anniversary).
    known_spells["Crusader Strike"] = nil
    eq(HUD.spell_known_allows({ key = "cs", spell = 35395 }), false,
        "known gate TBC: the probe is the name, so an unknown name hides (leveling)")
    eq(HUD.known_names[35395], "Crusader Strike",
        "known gate TBC: the id resolved through the client's own spell data")
    known_spells["Crusader Strike"] = true
    eq(HUD.spell_known_allows({ key = "cs", spell = 35395 }), true,
        "known gate TBC: a known name shows even while the id reads unknown")
    known_spells[35395] = nil
    known_spells["Crusader Strike"] = nil
    eq(HUD.spell_known_allows({ key = "cs", spell = 35395 }), false,
        "known gate TBC: a confirmed-unknown spell hides (leveling)")
    known_declines = true
    eq(HUD.spell_known_allows({ key = "cs", spell = 35395 }), true,
        "known gate TBC: client-cannot-answer shows (fail-visible)")
    known_declines = false
    known_spells[35395] = true
    known_spells["Crusader Strike"] = true
end

do
    -- Era leg: the probe is the numeric ID (no name resolution, no cache).
    local e = build({ project = 2 })
    local est, EST = e.st, e.ST
    local EHUD = est.hud
    eq(est.family, "ERA", "known gate Era: the sandbox runs the ERA family")
    EHUD.init(EST)
    check(EHUD.frame ~= nil, "known gate Era: the HUD builds")
    clock = 1100
    EST.gcd = {}
    EST.in_combat = false
    EHUD.update_display(EST)
    local full_width = EHUD.frame.width
    local judge_icon = nil
    for i = 1, #EHUD.icons do
        if EHUD.icons[i].slot.key == "judgement" then judge_icon = EHUD.icons[i] end
    end
    check(judge_icon ~= nil, "known gate Era: the Judgement icon exists")
    check(judge_icon:IsShown(), "known gate Era: a known Judgement shows")
    -- Leveling: the player has not learned Judgement yet (id unknown).
    known_spells[20271] = nil
    -- The known answer is cached for a second between spellbook changes; drop it here.
    EHUD.invalidate_known_cache()
    EHUD.update_display(EST)
    check(not judge_icon:IsShown(), "known gate Era: an unknown Judgement hides (leveling)")
    eq(judge_icon.last_hidden, true, "known gate Era: the hide is recorded liveness")
    eq(EHUD.frame.width, full_width - 38, "known gate Era: the row reflows into the gap")
    eq(EHUD.known_names[20271], nil, "known gate Era: no name resolution runs on Era")
    -- Client-cannot-answer: the probe declines, so the icon stays (fail-visible).
    known_declines = true
    EHUD.invalidate_known_cache()
    EHUD.update_display(EST)
    check(judge_icon:IsShown(), "known gate Era: client-cannot-answer shows (fail-visible)")
    eq(EHUD.frame.width, full_width, "known gate Era: the reflow restores on fail-visible")
    known_declines = false
    known_spells[20271] = true
    EHUD.invalidate_known_cache()
    EHUD.update_display(EST)
    check(judge_icon:IsShown(), "known gate Era: a learned Judgement shows again")
    eq(EHUD.frame.width, full_width, "known gate Era: the row is whole once learned")
end

--=========================================================================================
-- 8) Paladin provider: practice-mode branches (archive parity)
--=========================================================================================
do
    clock = 400
    ST.gcd = {}
    ST.in_combat = false
    local sim = {
        cs_cooldown_expires = clock + 2,
        judge_cooldown_expires = clock + 5,
        consec_cooldown_expires = 0,
        aw_cooldown_expires = clock + 100,
    }
    st.practice_ui = {
        is_active = function() return true end,
        sim = sim,
    }
    local s = ST.PALADIN.get_hud_state(ST, slot_by_key.cs, clock)
    near(s.remaining, 2, 1e-9, "practice CS comes from the simulated cooldown")
    eq(s.duration, 6, "practice CS keeps the full length")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.judgement, clock)
    near(s.remaining, 5, 1e-9, "practice Judgement comes from the simulated cooldown")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.consecration, clock)
    eq(s.remaining, nil, "an expired practice Consecration reads as ready")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.exorcism, clock)
    eq(s.remaining, nil, "practice Exorcism reads as ready (archive parity)")
    eq(s.desaturate, nil, "practice counts as a valid Exorcism target")
    s = ST.PALADIN.get_hud_state(ST, slot_by_key.wings, clock)
    eq(s.remaining, nil, "practice leaves Wings ready (archive parity)")
    st.practice_ui = nil
    HUD.on_update(ST, 0.06)
end

--=========================================================================================
-- 9) Position drag maths and the scale
--=========================================================================================
do
    class_db.hud_scale = 2
    class_db.hud_x, class_db.hud_y = 0, -236
    HUD.apply_settings(ST)
    eq(HUD.frame.scale, 2, "the row scale is applied")
    near(HUD.frame.point[4], 0, 1e-9, "the scaled anchor divides the stored x")
    near(HUD.frame.point[5], -118, 1e-9, "the scaled anchor divides the stored y")
    HUD.save_position(ST)
    eq(class_db.hud_x, 100, "a drag saves the scaled centre back into hud_x")
    eq(class_db.hud_y, 120, "a drag saves the scaled centre back into hud_y")
    near(HUD.frame.point[4], 50, 1e-9, "the re-anchor round-trips through the scale")
    class_db.hud_scale = 1
    class_db.hud_x, class_db.hud_y = 0, -236
    HUD.apply_settings(ST)

    -- visibility keys
    class_db.hud_locked = true
    class_db.hud_visibility_key = "in_combat"
    ST.in_combat = false
    eq(HUD.should_show(ST), false, "in-combat visibility hides out of combat")
    ST.in_combat = true
    eq(HUD.should_show(ST), true, "in-combat visibility shows in combat")
    class_db.hud_visibility_key = "in_combat_or_target"
    ST.in_combat = false
    target_exists = false
    eq(HUD.should_show(ST), false, "in-combat-or-target hides without either")
    target_exists = true
    eq(HUD.should_show(ST), true, "an attackable target shows the HUD")
    target_exists = false
    class_db.hud_visibility_key = "always"
    class_db.hud_locked = false
    class_db.hud_enabled = false
    eq(HUD.should_show(ST), false, "a disabled HUD is hidden even unlocked")
    class_db.hud_enabled = true
    eq(HUD.should_show(ST), true, "an unlocked HUD stays visible for positioning")
    HUD.apply_settings(ST)
    eq(HUD.frame.movable, true, "an unlocked HUD is movable")
    eq(HUD.frame.mouse, true, "an unlocked HUD has mouse enabled")
    class_db.class_enabled = false
    eq(HUD.should_show(ST), false, "a disabled class hides the HUD")
    class_db.class_enabled = true
    class_db.hud_locked = true
    HUD.apply_settings(ST)
    eq(HUD.frame.movable, false, "a locked HUD is not movable")
    eq(HUD.frame.mouse, false, "a locked HUD is click-through")

    -- hud_zoom edge masking (visual brainstorm item 5)
    class_db.hud_zoom = true
    HUD.apply_settings(ST)
    near(HUD.icons[1].texture.texcoord[1], 0.07, 1e-6, "hud_zoom true crops icon 0.07")
    near(HUD.icons[1].texture.texcoord[2], 0.93, 1e-6, "hud_zoom true crops icon 0.93")
    class_db.hud_zoom = false
    HUD.apply_settings(ST)
    near(HUD.icons[1].texture.texcoord[1], 0.0, 1e-6, "hud_zoom false uncrops icon 0.0")
    near(HUD.icons[1].texture.texcoord[2], 1.0, 1e-6, "hud_zoom false uncrops icon 1.0")
    class_db.hud_zoom = true
    HUD.apply_settings(ST)

    -- design mode renders the archive's sample states
    local preview = HUD.preview_state(ST, slot_by_key.cs, 2)
    near(preview.remaining, 4, 1e-9, "the design sample starts CS on a 6 s cooldown")
    eq(preview.desaturate, true, "the design sample greys CS")
    preview = HUD.preview_state(ST, slot_by_key.trinket2, 2)
    eq(preview.desaturate, true, "the design sample shows the second trinket on use")
    preview = HUD.preview_state(ST, { key = "unrelated" }, 2)
    eq(preview, nil, "an unknown slot has no sample state")
end

--=========================================================================================
-- 10) A class without descriptors / without a provider is a silent no-op
--=========================================================================================
do
    local quiet = build()
    quiet.ST.PALADIN.HUD_SLOTS = nil
    quiet.st.hud.init(quiet.ST)
    eq(quiet.st.hud.frame, nil, "no descriptors: no frame is created")
    eq(quiet.st.hud.inert, true, "no descriptors: the module goes inert")
    eq(quiet.st.hud.ensure_created(quiet.ST), false, "an inert module never retries creation")

    local noprov = build()
    noprov.ST.PALADIN.get_hud_state = nil
    noprov.st.hud.init(noprov.ST)
    check(noprov.st.hud.frame ~= nil, "trinket-only classes still build")
    eq(#noprov.st.hud.icons, 2, "without a provider only the trinket slots are created")
end

--=========================================================================================
-- 11) Absent-API inertness (no inventory / usable / combat-log globals)
--=========================================================================================
do
    local bare = build({ bare_apis = true })
    bare.st.hud.init(bare.ST)
    check(bare.st.hud.frame ~= nil, "the HUD still builds without the optional APIs")
    local ok = pcall(bare.ST.PALADIN.get_hud_state, bare.ST, bare.ST.PALADIN.HUD_SLOTS[1], 0)
    check(ok, "the provider runs without the optional APIs")
    local s = bare.ST.PALADIN.get_hud_state(bare.ST, bare.ST.PALADIN.HUD_SLOTS[1], 0)
    eq(s.usable, nil, "no usable probe: the mana tint is skipped")
    local tr = bare.st.hud.trinket_state(bare.ST, bare.ST.PALADIN.HUD_SLOTS[5], 0)
    check(tr ~= nil and tr.remaining == nil, "no inventory APIs: the trinket slot reads as idle")
    local ok_cleu =
        pcall(bare.st.hud.on_combat_log_event, bare.ST)
    check(ok_cleu, "no combat-log getter: the CLEU hook is a silent no-op")
    local events = bare.st.hud.event_frame.events
    check(events == nil or events["COMBAT_LOG_EVENT_UNFILTERED"] == nil,
        "an invalid CLEU event is never registered")
    local ok_tick = pcall(bare.st.hud.on_update, bare.ST, 0.06)
    check(ok_tick, "the driver tick runs without the optional APIs")
end

--=========================================================================================
-- 12) Config, options and TOC wiring
--=========================================================================================
do
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end

    local presets = read("config_presets.lua")
    local shared = presets:match("ST%.class_defaults%s*=%s*%{(.-)\n}")
    check(shared ~= nil, "the class_defaults block is found in config_presets.lua")
    shared = shared or ""
    local shared_keys = {
        "hud_enabled", "hud_visibility_key", "hud_locked", "hud_x", "hud_y", "hud_scale",
        "hud_icon_size", "hud_match_bar_width", "hud_spacing", "hud_orientation",
        "hud_show_text", "hud_font", "hud_text_size", "hud_text_outline",
        "hud_text_color", "hud_text_warn_color", "hud_border_size", "hud_border_color",
        "hud_glow_enabled", "hud_desaturate", "hud_mana_tint", "hud_range_tint",
    }
    for i = 1, #shared_keys do
        check(shared:find("%f[%a_]" .. shared_keys[i] .. "%s*=") ~= nil,
            shared_keys[i] .. " ships in the shared class defaults")
    end
    check(shared:find("hud_enabled%s*=%s*true") ~= nil, "the HUD ships on by default (owner order)")
    check(shared:find("hud_locked%s*=%s*true") ~= nil, "the HUD ships locked by default")

    local paladin_defaults = presets:match("ST%.PALADIN%.defaults%s*=%s*%{(.-)ST%.PRIEST%.defaults")
    check(paladin_defaults ~= nil, "the PALADIN defaults block is found")
    paladin_defaults = paladin_defaults or ""
    local slot_keys = { "hud_show_cs", "hud_show_judgement", "hud_show_consecration",
        "hud_show_exorcism", "hud_show_trinket1", "hud_show_trinket2", "hud_show_wings",
        "hud_show_soc", "hud_show_sob", "hud_show_how", "hud_show_holy_shock",
        "hud_show_aura_mastery" }
    for i = 1, #slot_keys do
        check(paladin_defaults:find("%f[%a_]" .. slot_keys[i] .. "%s*=%s*true") ~= nil,
            slot_keys[i] .. " ships true in the PALADIN defaults")
    end
    -- The WotLK APL's UTILITY BAND (hor / how_wrath): display-only mirrors, so
    -- they ship FALSE (the druid Claw shape) - hidden until the player turns
    -- them on in the panel, no default-visible change.
    local band_keys = { "hud_show_hor", "hud_show_how_wrath" }
    for i = 1, #band_keys do
        check(paladin_defaults:find("%f[%a_]" .. band_keys[i] .. "%s*=%s*false") ~= nil,
            band_keys[i] .. " ships false in the PALADIN defaults (hidden, no default-visible change)")
        check(paladin_defaults:find("%f[%a_]" .. band_keys[i] .. "%s*=%s*true") == nil,
            band_keys[i] .. " ships no true default")
    end

    local warrior_defaults = presets:match("ST%.WARRIOR%.defaults%s*=%s*%{(.-)ST%.WARRIOR%.HUD_TEMPLATES")
    check(warrior_defaults ~= nil, "the WARRIOR defaults block is found")
    warrior_defaults = warrior_defaults or ""
    local warrior_slot_keys = { "hud_show_op", "hud_show_execute", "hud_show_slam",
        "hud_show_cleave", "hud_show_bt", "hud_show_ww",
        "hud_show_rend", "hud_show_ms", "hud_show_bladestorm", "hud_show_raging_blow",
        "hud_show_hamstring", "hud_show_trinket1", "hud_show_trinket2" }
    for i = 1, #warrior_slot_keys do
        check(warrior_defaults:find("%f[%a_]" .. warrior_slot_keys[i] .. "%s*=%s*true") ~= nil,
            warrior_slot_keys[i] .. " ships true in the WARRIOR defaults")
    end
    -- The Sunder mirror ships OFF (operator ruling): the provider hides it unless
    -- hud_show_sunder reads exactly true, so false and nil both hide - the mirror
    -- ships (one click to enable) and a fresh profile's HUD row is unchanged.
    check(warrior_defaults:find("%f[%a_]hud_show_sunder%s*=%s*false") ~= nil,
        "hud_show_sunder ships false in the WARRIOR defaults (hidden, no default-visible change)")
    check(warrior_defaults:find("%f[%a_]hud_show_sunder%s*=%s*true") == nil,
        "hud_show_sunder ships no true default")
    -- Heroic Strike has no HUD slot on any family (no cooldown to track - a
    -- next-swing queue off the GCD): the classic toggle ships no default at
    -- all, and the Forever icon (forever_guide slots) ships OFF like Sunder.
    check(warrior_defaults:find("%f[%a_]hud_show_hs%s*=%s*true") == nil,
        "hud_show_hs ships no true default (the classic HS slot is gone)")
    check(warrior_defaults:find("%f[%a_]hud_show_hs%s*=%s*false") == nil,
        "hud_show_hs ships no false default either (dead key removed)")
    check(warrior_defaults:find("%f[%a_]hud_forever_show_hs%s*=%s*false") ~= nil,
        "hud_forever_show_hs ships false in the WARRIOR defaults (Forever de-bloat)")

    local druid_defaults = presets:match("ST%.DRUID%.defaults%s*=%s*%{(.-)ST%.HUNTER%.defaults")
    check(druid_defaults ~= nil, "the DRUID defaults block is found")
    druid_defaults = druid_defaults or ""
    local druid_slot_keys = { "hud_show_maul", "hud_show_mangle", "hud_show_rip",
        "hud_show_rake", "hud_show_bite", "hud_show_shred",
        "hud_show_tf", "hud_show_berserk", "hud_show_trinket1", "hud_show_trinket2" }
    for i = 1, #druid_slot_keys do
        check(druid_defaults:find("%f[%a_]" .. druid_slot_keys[i] .. "%s*=%s*true") ~= nil,
            druid_slot_keys[i] .. " ships true in the DRUID defaults")
    end
    check(druid_defaults:find("%f[%a_]hud_show_claw%s*=%s*false") ~= nil,
        "hud_show_claw ships false in the DRUID defaults (display-only, no default-visible change)")

    local hunter_defaults = presets:match("ST%.HUNTER%.defaults%s*=%s*%{(.-)ST%.MAGE%.defaults")
    check(hunter_defaults ~= nil, "the HUNTER defaults block is found")
    hunter_defaults = hunter_defaults or ""
    local hunter_slot_keys = { "hud_show_steady", "hud_show_raptor", "hud_show_kill_command",
        "hud_show_multi",
        "hud_show_aimed", "hud_show_counterattack", "hud_show_trinket1", "hud_show_trinket2" }
    for i = 1, #hunter_slot_keys do
        check(hunter_defaults:find("%f[%a_]" .. hunter_slot_keys[i] .. "%s*=%s*true") ~= nil,
            hunter_slot_keys[i] .. " ships true in the HUNTER defaults")
    end

    local shaman_defaults = presets:match("ST%.SHAMAN%.defaults%s*=%s*%{(.-)ST%.WARLOCK%.defaults")
    check(shaman_defaults ~= nil, "the SHAMAN defaults block is found")
    shaman_defaults = shaman_defaults or ""
    local shaman_slot_keys = { "hud_show_stormstrike", "hud_show_flameshock", "hud_show_weave",
        "hud_show_firenova", "hud_show_earthshock", "hud_show_twist",
        "hud_show_trinket1", "hud_show_trinket2" }
    for i = 1, #shaman_slot_keys do
        check(shaman_defaults:find("%f[%a_]" .. shaman_slot_keys[i] .. "%s*=%s*true") ~= nil,
            shaman_slot_keys[i] .. " ships true in the SHAMAN defaults")
    end

    local rogue_defaults = presets:match("ST%.ROGUE%.defaults%s*=%s*%{(.-)ST%.SHAMAN%.defaults")
    check(rogue_defaults ~= nil, "the ROGUE defaults block is found")
    rogue_defaults = rogue_defaults or ""
    local rogue_slot_keys = { "hud_show_snd", "hud_show_rupture", "hud_show_ea",
        "hud_show_ar", "hud_show_bf", "hud_show_tea", "hud_show_kick",
        "hud_show_coldblood", "hud_show_trinket1", "hud_show_trinket2" }
    for i = 1, #rogue_slot_keys do
        check(rogue_defaults:find("%f[%a_]" .. rogue_slot_keys[i] .. "%s*=%s*true") ~= nil,
            rogue_slot_keys[i] .. " ships true in the ROGUE defaults")
    end
    local rogue_off_keys = { "hud_show_kidney", "hud_show_restealth", "hud_show_bandage" }
    for i = 1, #rogue_off_keys do
        check(rogue_defaults:find("%f[%a_]" .. rogue_off_keys[i] .. "%s*=%s*false") ~= nil,
            rogue_off_keys[i] .. " ships false in the ROGUE defaults (no default-visible change)")
    end
    -- The practice feedback / panel keys ship in the defaults AND have widgets below:
    -- together the two directions pin the option <-> default parity.
    local practice_keys = { "practice_result_duration", "practice_result_text_size",
        "practice_result_color_hit", "practice_result_color_miss",
        "practice_panel_x", "practice_panel_y" }
    for i = 1, #practice_keys do
        check(paladin_defaults:find("%f[%a_]" .. practice_keys[i] .. "%s*=") ~= nil,
            practice_keys[i] .. " ships in the PALADIN defaults")
    end

    local options = read("option_tables.lua")
    local paladin_opts = options:match("function ST%.class_opts_funcs%.PALADIN%((.*)$")
    check(paladin_opts ~= nil, "the PALADIN options function is found")
    paladin_opts = paladin_opts or ""
    local widget_types = {
        hud_enabled = "toggle", hud_locked = "toggle", hud_visibility_key = "select",
        hud_icon_size = "range", hud_match_bar_width = "toggle", hud_spacing = "range",
        hud_orientation = "select", hud_scale = "range", hud_x = "input", hud_y = "input",
        hud_show_text = "toggle", hud_font = "select", hud_text_size = "range",
        hud_text_outline = "select", hud_text_color = "color", hud_text_warn_color = "color",
        hud_border_size = "range", hud_border_color = "color", hud_glow_enabled = "toggle",
        hud_desaturate = "toggle", hud_mana_tint = "toggle", hud_range_tint = "toggle",
        hud_show_cs = "toggle", hud_show_judgement = "toggle", hud_show_consecration = "toggle",
        hud_show_exorcism = "toggle", hud_show_trinket1 = "toggle", hud_show_trinket2 = "toggle",
        hud_show_wings = "toggle", hud_show_soc = "toggle", hud_show_sob = "toggle",
        hud_show_how = "toggle", hud_show_holy_shock = "toggle", hud_show_aura_mastery = "toggle",
        hud_show_hor = "toggle", hud_show_how_wrath = "toggle",
        practice_result_duration = "range", practice_result_text_size = "range",
        practice_result_color_hit = "color", practice_result_color_miss = "color",
        practice_panel_x = "input", practice_panel_y = "input",
        practice_reset_position = "execute",
    }
    for key, widget_type in pairs(widget_types) do
        local widget = paladin_opts:match("%f[%a_]" .. key .. "%s*=%s*{(.-)\n%s*}")
        check(widget ~= nil and widget:find("type%s*=%s*\"" .. widget_type .. "\"") ~= nil,
            key .. " has a " .. widget_type .. " widget in the PALADIN options")
    end

    local paladin_src = read("classes/paladin.lua")
    check(paladin_src:find("st.hud.init(self)", 1, true) ~= nil,
        "post_init initialises the HUD")
    check(paladin_src:find("st.hud.on_bar_update(self, hand)", 1, true) ~= nil,
        "the per-frame hook syncs the HUD layout")
    -- The WotLK band's spell-book gate reads the STATE accessor (compat.lua's
    -- api.is_spell_known_state), not the binary: the boolean folds "the player
    -- does not know it" and "this client cannot answer" into one false, so the
    -- gate could not tell the two apart.
    check(paladin_src:find("api.is_spell_known_state(spell_query(", 1, true) ~= nil,
        "the paladin band gate reads the spell-knowledge state")
    check(paladin_src:find("is_spell_known_query(slot.spell)", 1, true) == nil,
        "the paladin band gate does not use the binary spell-knowledge probe")
    -- The gate tells the two answers apart: the "unknown" state (this client
    -- could not answer - fail-visible, shows) and the "not known" answer (the
    -- player has no such spell - hides). Only the shape carries the
    -- distinction.
    local band_at = paladin_src:find('if slot.key == "hor" or slot.key == "how_wrath" then', 1, true)
    check(band_at ~= nil, "the paladin band gate block is found")
    if band_at then
        local band_stop = paladin_src:find("\n    end", band_at, true)
        local band_block = band_stop and paladin_src:sub(band_at, band_stop + 6) or ""
        check(band_block:find('known_state ~= "unknown"', 1, true) ~= nil,
            "the band gate branches on the 'unknown' state (fail-visible: shows)")
        check(band_block:find("known ~= true", 1, true) ~= nil,
            "the band gate branches on the answer ('not known' hides too)")
        check(band_block:find("hud_band_spell_state[slot.key] = known_state", 1, true) ~= nil,
            "the band gate records the state it read")
    end

    -- Cross-client reads live in compat (the AGENTS.md contract): neither the HUD nor
    -- the paladin provider may capture the client globals directly again.
    local hud_src = read("hud.lua")
    local client_globals = { "GetInventoryItemID", "GetInventoryItemTexture",
        "GetInventoryItemCooldown", "CombatLogGetCurrentEventInfo" }
    for i = 1, #client_globals do
        check(hud_src:find('rawget(_G, "' .. client_globals[i] .. '")', 1, true) == nil,
            "hud.lua reaches " .. client_globals[i] .. " through compat, not rawget")
    end
    local usability_globals = { "C_Spell", "IsSpellUsable", "IsUsableSpell" }
    for i = 1, #usability_globals do
        check(paladin_src:find('rawget(_G, "' .. usability_globals[i] .. '")', 1, true) == nil,
            "classes/paladin.lua reaches " .. usability_globals[i] .. " through compat, not rawget")
    end

    local tocs = { "SwedgeTimer.toc" }
    for i = 1, #tocs do
        local text = read(tocs[i])
        local hud_at = text:find("\nhud%.lua")
        local class_at = text:find("classes\\paladin%.lua")
        check(hud_at ~= nil and class_at ~= nil and hud_at < class_at,
            tocs[i] .. " lists hud.lua before the class modules")
    end
end

--=========================================================================================
-- 13) Hunter provider: slots, creation and live readers
--=========================================================================================
-- The hunter HUD census runs PER FAMILY: every spell slot carries the FAMILY's own
-- id (the client's own rank - bench/hunter_hud_family_2026-10-20.md §2), so a slot
-- never points at a spell the running client does not have. Each family's fixture
-- answers with ITS OWN ranks (HUNTER_SPELLS below), so the rank a slot points at is
-- always one the family's client can resolve.
local HUNTER_SPELLS = {
    TBC = {
        [34120] = { name = "Steady Shot", icon = "icon_steady" },
        [27014] = { name = "Raptor Strike", icon = "icon_raptor" },
        [34026] = { name = "Kill Command", icon = "icon_kc" },
        [27021] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [27065] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
    ERA = {
        [2973] = { name = "Raptor Strike", icon = "icon_raptor" },
        [2643] = { name = "Multi-Shot", icon = "icon_multi" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [19434] = { name = "Aimed Shot", icon = "icon_aimed" },
        [20904] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
    FOREVER = {
        [14266] = { name = "Raptor Strike", icon = "icon_raptor" },
        [2643] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [20904] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
    WRATH = {
        [49052] = { name = "Steady Shot", icon = "icon_steady" },
        [48996] = { name = "Raptor Strike", icon = "icon_raptor" },
        [34026] = { name = "Kill Command", icon = "icon_kc" },
        [49048] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [49050] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
    RETAIL = {
        [56641] = { name = "Steady Shot", icon = "icon_steady" },
        [186270] = { name = "Raptor Strike", icon = "icon_raptor" },
        [34026] = { name = "Kill Command", icon = "icon_kc" },
        [2643] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [257044] = { name = "Rapid Fire", icon = "icon_rf" },
        [19434] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
    -- The SoD BUILD of the Era client: the same 1.15.9 client, running the SoD
    -- game. It carries the Chimera Shot rune (409433 - the class's own SoD
    -- detector) and the Bestial Wrath (19574: the client's own spell data maps
    -- it to the Beast Mastery skill line), so the HUD ships the Bestial Wrath
    -- slot there - the slot the Era-BASE pick drops.
    SOD = {
        [14266] = { name = "Raptor Strike", icon = "icon_raptor" },
        [25294] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [20904] = { name = "Aimed Shot", icon = "icon_aimed" },
        [409433] = { name = "Chimera Shot", icon = "icon_chimera" },
    },
    -- The Cata and the Mists Classic clients keep the CLASSIC spell ids for the
    -- hunter's classic abilities (wowsims/cata sim/hunter/* - the Cata client's
    -- Steady Shot is 56641, its Raptor Strike 48996 - and wowhead's own Mists
    -- pages: /mop-classic/spell=2643, /mop-classic/spell=19434,
    -- /mop-classic/spell=3045, /mop-classic/spell=56641).
    CATA = {
        [56641] = { name = "Steady Shot", icon = "icon_steady" },
        [48996] = { name = "Raptor Strike", icon = "icon_raptor" },
        [34026] = { name = "Kill Command", icon = "icon_kc" },
        [2643] = { name = "Multi-Shot", icon = "icon_multi" },
        [19574] = { name = "Bestial Wrath", icon = "icon_bw" },
        [3045] = { name = "Rapid Fire", icon = "icon_rf" },
        [19434] = { name = "Aimed Shot", icon = "icon_aimed" },
    },
}
-- Counterattack's single id resolves on every fixture family (its slot ships
-- family-blind at 19306; the usable probe, not the fixture, gates the glow).
for _, fam_spells in pairs(HUNTER_SPELLS) do
    fam_spells[19306] = { name = "Counterattack", icon = "icon_counterattack" }
end
HUNTER_SPELLS.MISTS = HUNTER_SPELLS.CATA
do
    local h = build({ class = "HUNTER", spells = HUNTER_SPELLS.TBC })
    local hst, HST = h.st, h.ST
    local HHUD = hst.hud
    check(type(HST.HUNTER.get_hud_state) == "function", "hunter: the class defines the provider")
    check(type(HST.HUNTER.HUD_SLOTS) == "table", "hunter: the class defines HUD_SLOTS")
    local slots = HST.HUNTER.HUD_SLOTS
    eq(#slots, 8, "hunter: six rotation ability slots plus the two trinket slots")
    local expected = { "steady", "raptor", "kill_command", "multi",
        "aimed", "counterattack", "trinket1", "trinket2" }
    local by_key, keys_ok, desc_ok = {}, true, true
    for i = 1, #slots do
        by_key[slots[i].key] = slots[i]
        if slots[i].key ~= expected[i] then keys_ok = false end
        if not HHUD.validate_slot(slots[i], true) then desc_ok = false end
    end
    check(keys_ok, "hunter: the slot order follows the guide's")
    check(desc_ok, "hunter: every descriptor passes the contract")
    -- Every spell slot carries the TBC client's own rank - the family-correct ids,
    -- never one family-blind id (bench/hunter_hud_family_2026-10-20.md §2).
    eq(by_key.steady.spell, 34120,
        "hunter TBC: the Steady slot carries the TBC rank (not the vanilla 56641)")
    eq(by_key.raptor.spell, 27014,
        "hunter TBC: the Raptor slot carries the TBC client's own rank")
    eq(slots[3].spell, 34026, "hunter TBC: the Kill Command slot carries the TBC id")
    eq(by_key.multi.spell, 27021,
        "hunter TBC: the Multi-Shot slot carries the TBC client's own rank")
    eq(by_key.bestial_wrath, nil,
        "hunter TBC: no Bestial Wrath slot on Main (Utility-owned long cooldown)")
    eq(by_key.rapid_fire, nil,
        "hunter TBC: no Rapid Fire slot on Main (Utility-owned long cooldown)")
    eq(by_key.aimed.spell, 27065,
        "hunter TBC: the Aimed Shot slot carries the TBC client's own rank")
    eq(by_key.counterattack.spell, 19306,
        "hunter TBC: the Counterattack slot carries the producer's single id 19306")
    eq(slots[5].key, "aimed", "hunter: Aimed Shot keeps its slot position")
    eq(slots[6].key, "counterattack", "hunter: Counterattack is the last ability slot, before the trinkets")
    eq(slots[7].inv_slot, 13, "hunter: trinket 1 reads inventory slot 13")

    HHUD.init(HST)
    check(HHUD.frame ~= nil, "hunter: the HUD builds")
    -- v2.3.0 visual pass: the countdown text carries the house 1,-1 shadow
    -- offset (was 0,0 -- colour-only shadow was inert for outline=none users).
    eq(HHUD.icons[1].text.shadow_offset and HHUD.icons[1].text.shadow_offset[1], 1,
        "hud v230: countdown text shadow offset x is 1")
    eq(HHUD.icons[1].text.shadow_offset and HHUD.icons[1].text.shadow_offset[2], -1,
        "hud v230: countdown text shadow offset y is -1")
    eq(#HHUD.icons, 8, "hunter: all eight valid slots build an icon")
    eq(HHUD.icons[1].show_key, "hud_show_steady", "hunter: the per-slot toggle key is derived")
    eq(HHUD.icons[5].show_key, "hud_show_aimed", "hunter: the aimed toggle key is derived")
    eq(HHUD.icons[6].show_key, "hud_show_counterattack", "hunter: the counterattack toggle key is derived")
    eq(HHUD.icons[1].wanted, true, "hunter: a slot without a defaults key still shows")
    eq(HHUD.frame.width, 6 * 36 + 5 * 2, "hunter: the row sizes to the six shown slots")

    clock = 500
    HST.gcd = {}
    HST.in_combat = false
    cooldowns["Kill Command"] = { start = clock - 10, duration = 60 }
    local s = HST.HUNTER.get_hud_state(HST, by_key.kill_command, clock)
    near(s.remaining, 50, 1e-9, "hunter: KC remaining comes from the client cooldown")
    eq(s.duration, 60, "hunter: KC carries its full cooldown")
    eq(s.desaturate, true, "hunter: an on-cooldown KC greys out")
    near(s.text_remaining, 50, 1e-9, "hunter: the cooldown text is the remaining time")

    -- the GCD echo is filtered: the slot falls through to the GCD swipe
    cooldowns["Kill Command"] = { start = clock, duration = 1.3 }
    HST.gcd = { expires = clock + 1.2, spell_length = 1.5 }
    s = HST.HUNTER.get_hud_state(HST, by_key.kill_command, clock)
    near(s.remaining, 1.2, 1e-9, "hunter: a GCD echo falls through to the GCD swipe")
    -- Long-cooldown slots live on Utility now; the provider must still never
    -- lend them the GCD swipe when handed a synthetic descriptor.
    s = HST.HUNTER.get_hud_state(HST, { key = "bestial_wrath", kind = "spell", spell = 19574 }, clock)
    eq(s.remaining, nil, "hunter: Bestial Wrath never borrows the GCD")
    s = HST.HUNTER.get_hud_state(HST, { key = "rapid_fire", kind = "spell", spell = 3045 }, clock)
    eq(s.remaining, nil, "hunter: Rapid Fire never borrows the GCD")

    -- Kill Command glows when ready, in combat (the paladin's wings rule)
    cooldowns["Kill Command"] = nil
    HST.in_combat = true
    s = HST.HUNTER.get_hud_state(HST, by_key.kill_command, clock)
    eq(s.glow, true, "hunter: ready KC glows in combat")
    HST.in_combat = false
    s = HST.HUNTER.get_hud_state(HST, by_key.kill_command, clock)
    eq(s.glow, false, "hunter: out of combat KC does not glow")
    cooldowns["Kill Command"] = { start = clock - 10, duration = 60 }
    HST.in_combat = true
    s = HST.HUNTER.get_hud_state(HST, by_key.kill_command, clock)
    eq(s.glow, false, "hunter: on-cooldown KC does not glow")
    HST.in_combat = false
    cooldowns["Kill Command"] = nil

    -- Counterattack slot glows while the producer's usable probe holds
    -- (the alert lane's self.counterattack_usable state, read by the slot).
    HST.counterattack_usable = true
    s = HST.HUNTER.get_hud_state(HST, by_key.counterattack, clock)
    eq(s.glow, true, "hunter: counterattack slot glows while usable")
    HST.counterattack_usable = nil
    s = HST.HUNTER.get_hud_state(HST, by_key.counterattack, clock)
    check(s.glow ~= true, "hunter: counterattack slot stays dark while not usable")

    -- Aimed Shot: the real Era cooldown is read by localized name (rank-agnostic);
    -- off-Era clients report none and the slot borrows the GCD swipe.
    clock = 500
    cooldowns["Aimed Shot"] = { start = clock - 2, duration = 6 }
    HST.gcd = {}
    s = HST.HUNTER.get_hud_state(HST, by_key.aimed, clock)
    near(s.remaining, 4, 1e-9, "hunter: Aimed remaining comes from the client cooldown")
    eq(s.duration, 6, "hunter: Aimed carries its full cooldown")
    eq(s.desaturate, true, "hunter: an on-cooldown Aimed greys out")
    near(s.text_remaining, 4, 1e-9, "hunter: the Aimed text is the remaining time")

    -- the GCD echo is filtered: the slot falls through to the GCD swipe
    cooldowns["Aimed Shot"] = { start = clock, duration = 1.3 }
    HST.gcd = { expires = clock + 1.2, spell_length = 1.5 }
    s = HST.HUNTER.get_hud_state(HST, by_key.aimed, clock)
    near(s.remaining, 1.2, 1e-9, "hunter: a GCD echo on Aimed falls through to the GCD swipe")

    -- ready with no cooldown anywhere: no swipe at all
    cooldowns["Aimed Shot"] = nil
    HST.gcd = {}
    s = HST.HUNTER.get_hud_state(HST, by_key.aimed, clock)
    eq(s.remaining, nil, "hunter: a ready Aimed with no GCD shows no swipe")
    eq(s.desaturate, nil, "hunter: a ready Aimed is not greyed")

    -- mana / range gates ride the shared options
    HST.gcd = {}
    usable_impl = function() return false, true end
    s = HST.HUNTER.get_hud_state(HST, by_key.steady, clock)
    eq(s.usable, false, "hunter: an insufficient-resource reading is reported")
    usable_impl = nil
    target_exists = true
    range_impl = function() return 0 end
    s = HST.HUNTER.get_hud_state(HST, by_key.steady, clock)
    eq(s.in_range, false, "hunter: an out-of-range reading is reported")
    range_impl = nil
    target_exists = false

    -- the aimed toggle gates its icon like every other per-slot toggle
    local hdb = h.ST.get_class_table()
    hdb.hud_show_aimed = false
    eq(HHUD.icon_should_show(HST, HHUD.icons[5], false), false,
        "hunter: hud_show_aimed off hides the aimed icon")
    hdb.hud_show_aimed = true
    eq(HHUD.icon_should_show(HST, HHUD.icons[5], false), true,
        "hunter: hud_show_aimed on shows the aimed icon")

    -- the HUD aimed icon rank-resolves through the guide's pattern: this client
    -- knows the TBC r7 27065 here, so the descriptor stays on the family's own
    -- rank while the name-based provider keeps counting the same localized spell.
    HST.HUNTER.resolve_guide_icons()
    eq(by_key.aimed.spell, 27065,
        "hunter TBC: the HUD aimed icon resolves to the client's current rank")
    clock = 500
    cooldowns["Aimed Shot"] = { start = clock - 2, duration = 6 }
    HST.gcd = {}
    s = HST.HUNTER.get_hud_state(HST, by_key.aimed, clock)
    near(s.remaining, 4, 1e-9, "hunter: the re-pointed Aimed still reads by name")
    cooldowns["Aimed Shot"] = nil
end

--=========================================================================================
-- 13b) Hunter Era HUD census (H-HUD-1): seven live slots, no dead ones.
-- bench/rogue_hunter_eratbc_2026-10-19.md §5. Same descriptors, same order;
-- Steady Shot / Kill Command never prompt on Era, so the HUD filters them
-- instead of shipping them dark, and the Bestial Wrath is dropped on the
-- ERA-BASE build (the game never uses the 2.1 talent). The pick is decided at
-- post_init (the class's own SoD probe), so the census is taken AFTER that
-- decision: the shipped state, not the load-time one.
--=========================================================================================
do
    local e = build({ class = "HUNTER", project = 2, spells = HUNTER_SPELLS.ERA })
    local est, EST = e.st, e.ST
    local EH = est.hud
    local eslots = EST.HUNTER.HUD_SLOTS
    local eby_key = {}
    for i = 1, #eslots do eby_key[eslots[i].key] = eslots[i] end
    -- The DECLARED ids, before the runtime re-point and before the build
    -- decision: the live slots carry the ERA family's own rank (never one
    -- family-blind id).
    eq(eby_key.raptor.spell, 14266,
        "hunter Era: the Raptor slot carries the Era client's own rank")
    eq(eby_key.multi.spell, 25294,
        "hunter Era: the Multi-Shot slot carries the Era client's own rank")
    eq(eby_key.rapid_fire, nil,
        "hunter Era: no Rapid Fire slot on Main (Utility-owned long cooldown)")
    eq(eby_key.aimed.spell, 20904,
        "hunter Era: the Aimed Shot slot carries the Era client's own rank")
    eq(eby_key.counterattack.spell, 19306,
        "hunter Era: the Counterattack slot carries the producer's single id 19306")
    -- The build decision: the Era-BASE game never uses the 2.1 Bestial Wrath
    -- talent, so the slot is dropped (the same decision the guide's Era slot
    -- set follows).
    EST.HUNTER.resolve_guide_icons()
    eslots = EST.HUNTER.HUD_SLOTS
    eby_key = {}
    for i = 1, #eslots do eby_key[eslots[i].key] = eslots[i] end
    eq(#eslots, 6, "hunter Era: six live HUD slots (dead + Utility-owned filtered)")
    local eexpected = { "raptor", "multi", "aimed", "counterattack", "trinket1", "trinket2" }
    local ekeys_ok, edesc_ok = true, true
    for i = 1, #eslots do
        if eslots[i].key ~= eexpected[i] then ekeys_ok = false end
        if not EH.validate_slot(eslots[i], true) then edesc_ok = false end
    end
    check(ekeys_ok, "hunter Era: the live slots keep guide order")
    check(edesc_ok, "hunter Era: every live descriptor passes the contract")
    eq(eby_key.steady, nil, "hunter Era: no Steady slot ships")
    eq(eby_key.kill_command, nil, "hunter Era: no Kill Command slot ships")
    eq(eby_key.bestial_wrath, nil, "hunter Era: no Bestial Wrath slot ships")
    -- The client's own rank re-points the slot at runtime: this client knows the
    -- raptor r1 2973 and the multi r1 2643, so the slots land on those.
    eq(eby_key.raptor.spell, 2973,
        "hunter Era: the client's own Raptor rank re-points the HUD slot")
    eq(eby_key.multi.spell, 2643,
        "hunter Era: the client's own Multi-Shot rank re-points the HUD slot")

    EH.init(EST)
    check(EH.frame ~= nil, "hunter Era: the HUD builds")
    eq(#EH.icons, 6, "hunter Era: all six live slots build an icon")
    -- The two empty trinket slots hide, so four ability icons form the row.
    eq(EH.frame.width, 4 * 36 + 3 * 2, "hunter Era: the row sizes to the four shown slots")

    -- Live reads ride the same name-based provider as the TBC set.
    clock = 500
    EST.gcd = {}
    cooldowns["Aimed Shot"] = { start = clock - 2, duration = 6 }
    local es = EST.HUNTER.get_hud_state(EST, eby_key.aimed, clock)
    near(es.remaining, 4, 1e-9, "hunter Era: Aimed remaining comes from the client cooldown")
    eq(es.duration, 6, "hunter Era: Aimed carries its full cooldown")
    cooldowns["Aimed Shot"] = nil
end

--=========================================================================================
-- 13g) Hunter SoD HUD census: the BUILD-aware row. The SoD build of the same
-- 1.15.9 client HAS the Bestial Wrath (that client's own spell data maps 19574
-- to the Beast Mastery skill line), so the HUD ships the slot the Era-BASE pick
-- drops - with the SoD id. The build is the class's own SoD probe (the Chimera
-- Shot rune), decided at post_init, so the census is taken after that decision.
--=========================================================================================
do
    local s = build({ class = "HUNTER", project = 2, spells = HUNTER_SPELLS.SOD,
        known_spells = { [409433] = true } })
    local sst, SST = s.st, s.ST
    local SH = sst.hud
    eq(sst.family, "ERA", "hunter SoD: the fixture reads the ERA family token")
    SST.HUNTER.resolve_guide_icons()
    local sslots = SST.HUNTER.HUD_SLOTS
    eq(#sslots, 6, "hunter SoD: six HUD slots (Bestial Wrath + Rapid Fire are Utility-owned)")
    local sby_key, skeys_ok, sdesc_ok = {}, true, true
    local sexpected = { "raptor", "multi", "aimed",
        "counterattack", "trinket1", "trinket2" }
    for i = 1, #sslots do
        sby_key[sslots[i].key] = sslots[i]
        if sslots[i].key ~= sexpected[i] then skeys_ok = false end
        if not SH.validate_slot(sslots[i], true) then sdesc_ok = false end
    end
    check(skeys_ok, "hunter SoD: the live slots keep the declaration order")
    check(sdesc_ok, "hunter SoD: every live descriptor passes the contract")
    eq(sby_key.steady, nil,
        "hunter SoD: no Steady slot ships (the 1.15.9 client has no Steady Shot)")
    eq(sby_key.kill_command, nil,
        "hunter SoD: no Kill Command slot ships (the 1.15.9 client has no Kill Command)")
    eq(sby_key.bestial_wrath, nil, "hunter SoD: no Bestial Wrath slot on Main (Utility-owned)")
    eq(sby_key.rapid_fire, nil, "hunter SoD: no Rapid Fire slot on Main (Utility-owned)")
    eq(sby_key.raptor.spell, 14266,
        "hunter SoD: the Raptor slot carries the Era client's own rank")
    eq(sby_key.multi.spell, 25294,
        "hunter SoD: the Multi-Shot slot carries the Era client's own rank")
    eq(sby_key.aimed.spell, 20904,
        "hunter SoD: the Aimed Shot slot carries the Era client's own rank")
    eq(sby_key.counterattack.spell, 19306,
        "hunter SoD: the Counterattack slot carries the producer's single id 19306")
    -- The guide's SoD slot set declares the same slot with the same id.
    local guide_bw = nil
    for i = 1, #SST.HUNTER.guide.slots do
        if SST.HUNTER.guide.slots[i].key == "bestial_wrath" then
            guide_bw = SST.HUNTER.guide.slots[i]
        end
    end
    check(guide_bw ~= nil, "hunter SoD: the guide declares the Bestial Wrath slot")
    eq(guide_bw and guide_bw.spell_id, 19574,
        "hunter SoD: the guide carries the SoD Bestial Wrath rank (Utility owns the HUD face)")
    SH.init(SST)
    check(SH.frame ~= nil, "hunter SoD: the HUD builds")
    eq(#SH.icons, 6, "hunter SoD: all six live slots build an icon")
end

--=========================================================================================
-- 13c) Hunter Forever HUD census: no Steady slot and no Kill Command slot (the
-- client has neither: bench/rotation_gap_vs_apl_2026-10-20.md §0.0 H4 - no Steady
-- Shot at all - and the Forever client's own hunter spell table carries no Kill
-- Command entry, wowsims/forever sim/hunter/spell_data_auto_gen.go). The HUD
-- filters both slots instead of shipping a dead cell for a spell the client
-- cannot have (the same rule the Era pick follows).
--=========================================================================================
do
    local f = build({ class = "HUNTER", project = 18, spells = HUNTER_SPELLS.FOREVER })
    local fst, FST = f.st, f.ST
    local FH = fst.hud
    eq(fst.family, "FOREVER", "hunter Forever: the project-18 fixture reads the FOREVER token")
    local fslots = FST.HUNTER.HUD_SLOTS
    eq(#fslots, 6, "hunter Forever: six HUD slots (dead Steady/Kill Command + Utility-owned filtered)")
    local fexpected = { "raptor", "multi",
        "aimed", "counterattack", "trinket1", "trinket2" }
    local fby_key, fkeys_ok, fdesc_ok = {}, true, true
    for i = 1, #fslots do
        fby_key[fslots[i].key] = fslots[i]
        if fslots[i].key ~= fexpected[i] then fkeys_ok = false end
        if not FH.validate_slot(fslots[i], true) then fdesc_ok = false end
    end
    check(fkeys_ok, "hunter Forever: the live slots keep guide order")
    check(fdesc_ok, "hunter Forever: every live descriptor passes the contract")
    eq(fby_key.steady, nil,
        "hunter Forever: no Steady slot ships (the client has no Steady Shot)")
    eq(fby_key.kill_command, nil,
        "hunter Forever: no Kill Command slot ships (the client has no Kill Command)")
    -- The live slots carry the Forever client's own rank.
    eq(fby_key.raptor.spell, 14266,
        "hunter Forever: the Raptor slot carries the Forever client's own rank")
    eq(fby_key.multi.spell, 2643,
        "hunter Forever: the Multi-Shot slot carries the Forever client's own rank")
    eq(fby_key.bestial_wrath, nil,
        "hunter Forever: no Bestial Wrath slot on Main (Utility-owned)")
    eq(fby_key.rapid_fire, nil,
        "hunter Forever: no Rapid Fire slot on Main (Utility-owned)")
    eq(fby_key.aimed.spell, 20904,
        "hunter Forever: the Aimed Shot slot carries the Forever client's own rank")
    eq(fby_key.counterattack.spell, 19306,
        "hunter Forever: the Counterattack slot carries the producer's single id 19306")

    FH.init(FST)
    check(FH.frame ~= nil, "hunter Forever: the HUD builds")
    eq(#FH.icons, 6, "hunter Forever: all six live slots build an icon")
    -- The two empty trinket slots hide, so four ability icons form the row.
    eq(FH.frame.width, 4 * 36 + 3 * 2, "hunter Forever: the row sizes to the four shown slots")
end

--=========================================================================================
-- 13d) Hunter Wrath HUD census: every slot carries the WotLK client's own rank
-- (the vanilla ids the HUD used to ship - 2973 / 2643 / 19434 - are not the
-- WotLK client's Aimed Shot, Multi-Shot and Raptor Strike ranks).
--=========================================================================================
do
    local w = build({ class = "HUNTER", project = 11, spells = HUNTER_SPELLS.WRATH })
    local wst, WST = w.st, w.ST
    local WH = wst.hud
    eq(wst.family, "WRATH", "hunter Wrath: the project-11 fixture reads the WRATH token")
    local wslots = WST.HUNTER.HUD_SLOTS
    eq(#wslots, 8, "hunter Wrath: eight HUD slots (six rotation ability slots plus the trinkets)")
    local wby_key = {}
    for i = 1, #wslots do wby_key[wslots[i].key] = wslots[i] end
    eq(wby_key.steady.spell, 49052,
        "hunter Wrath: the Steady slot carries the WotLK rank")
    eq(wby_key.raptor.spell, 48996,
        "hunter Wrath: the Raptor slot carries the WotLK client's own rank")
    eq(wby_key.kill_command.spell, 34026,
        "hunter Wrath: the Kill Command slot carries the WotLK id")
    eq(wby_key.multi.spell, 49048,
        "hunter Wrath: the Multi-Shot slot carries the WotLK client's own rank")
    eq(wby_key.bestial_wrath, nil, "hunter Wrath: no Bestial Wrath slot on Main (Utility-owned)")
    eq(wby_key.rapid_fire, nil, "hunter Wrath: no Rapid Fire slot on Main (Utility-owned)")
    eq(wby_key.aimed.spell, 49050,
        "hunter Wrath: the Aimed Shot slot carries the WotLK instant shot")
    check(wby_key.aimed.spell ~= 19434,
        "hunter Wrath: the Aimed Shot slot never carries the vanilla rank 19434")
    eq(wby_key.counterattack.spell, 19306,
        "hunter Wrath: the Counterattack slot carries the producer's single id 19306")
    WH.init(WST)
    check(WH.frame ~= nil, "hunter Wrath: the HUD builds")
    eq(#WH.icons, 8, "hunter Wrath: all eight live slots build an icon")
end

--=========================================================================================
-- 13f) Hunter Cata / Mists HUD census: the retail-line classic clients keep the
-- CLASSIC spell ids, so every slot carries the client's own rank there too.
--
-- The two rows differ in ONE place: the Raptor Strike. The Cata CLASSIC client
-- (interface 40402) carries the classic rank 2973 - the retail Cata rank 48996
-- is NOT in that client's spell table - while the Mists client has no Raptor
-- Strike id this tree knows at all, so the slot is DROPPED there (a slot for a
-- spell the client cannot have is never offered).
--=========================================================================================
do
    for _, case in ipairs({ { 14, "Cata", "CATA", 8, 2973 }, { 19, "Mists", "MISTS", 7, nil } }) do
        local project, name, key, count, raptor_id = case[1], case[2], case[3], case[4], case[5]
        local c = build({ class = "HUNTER", project = project, spells = HUNTER_SPELLS[key] })
        local cst, CST = c.st, c.ST
        local CH = cst.hud
        eq(cst.family, key, "hunter " .. name .. ": the fixture reads the " .. key .. " token")
        local cslots = CST.HUNTER.HUD_SLOTS
        eq(#cslots, count, "hunter " .. name .. ": " .. count .. " HUD slots")
        local cby_key = {}
        for i = 1, #cslots do cby_key[cslots[i].key] = cslots[i] end
        eq(cby_key.steady.spell, 56641,
            "hunter " .. name .. ": the Steady slot carries the client's own rank")
        if raptor_id then
            eq(cby_key.raptor.spell, raptor_id,
                "hunter " .. name .. ": the Raptor slot carries the client's own rank")
        else
            eq(cby_key.raptor, nil,
                "hunter " .. name .. ": no Raptor slot ships (the client's Raptor Strike id is unknown)")
        end
        eq(cby_key.kill_command.spell, 34026,
            "hunter " .. name .. ": the Kill Command slot carries the client's own rank")
        eq(cby_key.multi.spell, 2643,
            "hunter " .. name .. ": the Multi-Shot slot carries the client's own rank")
        eq(cby_key.bestial_wrath, nil,
            "hunter " .. name .. ": no Bestial Wrath slot on Main (Utility-owned)")
        eq(cby_key.rapid_fire, nil,
            "hunter " .. name .. ": no Rapid Fire slot on Main (Utility-owned)")
        eq(cby_key.aimed.spell, 19434,
            "hunter " .. name .. ": the Aimed Shot slot carries the client's own rank")
        eq(cby_key.counterattack.spell, 19306,
            "hunter " .. name .. ": the Counterattack slot carries the producer's single id 19306")
        CH.init(CST)
        check(CH.frame ~= nil, "hunter " .. name .. ": the HUD builds")
        eq(#CH.icons, count, "hunter " .. name .. ": all " .. count .. " live slots build an icon")
    end
end

--=========================================================================================
-- 13e) Hunter retail HUD census: every slot carries the retail client's own rank
-- (the retail client renamed two of them: the Raptor Strike is 186270 and the
-- Rapid Fire 257044 - wowhead's own retail pages).
--=========================================================================================
do
    local t = build({ class = "HUNTER", project = 1, spells = HUNTER_SPELLS.RETAIL })
    local tst, TST = t.st, t.ST
    local TH = tst.hud
    eq(tst.family, "RETAIL", "hunter retail: the project-1 fixture reads the RETAIL token")
    local tslots = TST.HUNTER.HUD_SLOTS
    eq(#tslots, 8, "hunter retail: eight HUD slots (six rotation ability slots plus the trinkets)")
    local tby_key = {}
    for i = 1, #tslots do tby_key[tslots[i].key] = tslots[i] end
    eq(tby_key.steady.spell, 56641,
        "hunter retail: the Steady slot carries the client's own rank")
    eq(tby_key.raptor.spell, 186270,
        "hunter retail: the Raptor slot carries the retail client's own rank")
    eq(tby_key.kill_command.spell, 34026,
        "hunter retail: the Kill Command slot carries the retail id")
    eq(tby_key.multi.spell, 2643,
        "hunter retail: the Multi-Shot slot carries the client's own rank")
    eq(tby_key.bestial_wrath, nil, "hunter retail: no Bestial Wrath slot on Main (Utility-owned)")
    eq(tby_key.rapid_fire, nil, "hunter retail: no Rapid Fire slot on Main (Utility-owned)")
    eq(tby_key.aimed.spell, 19434,
        "hunter retail: the Aimed Shot slot carries the client's own rank")
    eq(tby_key.counterattack.spell, 19306,
        "hunter retail: the Counterattack slot carries the producer's single id 19306")
    TH.init(TST)
    check(TH.frame ~= nil, "hunter retail: the HUD builds")
    eq(#TH.icons, 8, "hunter retail: all eight live slots build an icon")
end

--=========================================================================================
-- 14) Warrior provider: TBC slot set, creation and live readers
--=========================================================================================
do
    local w = build({ class = "WARRIOR" })
    local wst, WST = w.st, w.ST
    local WHUD = wst.hud
    check(type(WST.WARRIOR.get_hud_state) == "function", "warrior: the class defines the provider")
    check(type(WST.WARRIOR.HUD_SLOTS) == "table", "warrior: the class defines HUD_SLOTS")
    eq(wst.family, "TBC", "warrior: the sandbox runs the TBC family")
    local slots = WST.WARRIOR.HUD_SLOTS
    eq(#slots, 8, "warrior: the TBC set is six ability slots plus the two trinkets")
    local expected = { "op", "execute", "slam", "bt", "ww", "sunder",
        "trinket1", "trinket2" }
    local by_key, keys_ok, desc_ok = {}, true, true
    for i = 1, #slots do
        by_key[slots[i].key] = slots[i]
        if slots[i].key ~= expected[i] then keys_ok = false end
        if not WHUD.validate_slot(slots[i], true) then desc_ok = false end
    end
    check(keys_ok, "warrior: the TBC slot order matches the guide's")
    check(desc_ok, "warrior: every descriptor passes the contract")
    eq(slots[1].spell, 7384, "warrior: Overpower keeps the module's id")
    eq(slots[4].spell, 23881, "warrior: Bloodthirst keeps the module's rank-1 id")
    eq(by_key.hs, nil, "warrior: Heroic Strike has no HUD slot (no cooldown to track)")
    eq(by_key.sunder.spell, 7386, "warrior: the Sunder mirror keeps the rank-1 id")

    WHUD.init(WST)
    check(WHUD.frame ~= nil, "warrior: the HUD builds")
    eq(#WHUD.icons, 8, "warrior: all eight valid slots build an icon")
    -- The Sunder mirror is provider-hidden by default (no hud_show_sunder key in
    -- the sandbox: nil = off, the druid Claw shape), so the row still sizes to
    -- the five shown slots (sunder + the two empty trinkets hidden).
    eq(WHUD.frame.width, 5 * 36 + 4 * 2, "warrior: the row sizes to the five shown slots")

    clock = 600
    WST.gcd = {}
    WST.in_combat = false
    cooldowns["Bloodthirst"] = { start = clock - 2, duration = 6 }
    local s = WST.WARRIOR.get_hud_state(WST, by_key.bt, clock)
    near(s.remaining, 4, 1e-9, "warrior: BT remaining comes from the client cooldown")
    eq(s.duration, 6, "warrior: BT carries its full cooldown")
    eq(s.desaturate, true, "warrior: an on-cooldown BT greys out")

    -- a cooldown-less slot borrows the GCD swipe
    WST.gcd = { expires = clock + 1.0, spell_length = 1.5 }
    s = WST.WARRIOR.get_hud_state(WST, by_key.slam, clock)
    near(s.remaining, 1.0, 1e-9, "warrior: Slam takes the GCD swipe")

    -- Overpower glows while its dodge window is live (the module's own stamp)
    WST.warrior_overpower_proc_until = clock + 3
    s = WST.WARRIOR.get_hud_state(WST, by_key.op, clock)
    eq(s.glow, true, "warrior: Overpower glows inside the dodge window")
    WST.warrior_overpower_proc_until = clock - 1
    s = WST.WARRIOR.get_hud_state(WST, by_key.op, clock)
    eq(s.glow, false, "warrior: an elapsed window stops the glow")
    WST.warrior_overpower_proc_until = nil

    -- Execute glows when ready, in combat, with the target in Execute range
    target_exists = true
    target_health, target_health_max = 15, 100
    WST.in_combat = true
    s = WST.WARRIOR.get_hud_state(WST, by_key.execute, clock)
    eq(s.glow, true, "warrior: Execute glows at 15% target health in combat")
    target_health = 80
    s = WST.WARRIOR.get_hud_state(WST, by_key.execute, clock)
    eq(s.glow, false, "warrior: Execute does not glow at 80% target health")
    target_health, target_health_max = nil, nil
    s = WST.WARRIOR.get_hud_state(WST, by_key.execute, clock)
    eq(s.glow, false, "warrior: an unreadable target never glows Execute")
    WST.in_combat = false
    target_exists = false

    -- The Sunder mirror (W-21): display-only and hidden unless its
    -- hud_show_sunder toggle reads exactly true (nil = off, the druid Claw
    -- shape). It carries no cooldown of its own to ride, so it reads neither a
    -- cooldown nor the GCD swipe.
    local wdb = WST.get_class_table()
    wdb.hud_show_sunder = nil
    s = WST.WARRIOR.get_hud_state(WST, by_key.sunder, clock)
    eq(s.hidden, true, "warrior: a nil hud_show_sunder hides the Sunder mirror")
    wdb.hud_show_sunder = true
    WST.gcd = { expires = clock + 1.0, spell_length = 1.5 }
    s = WST.WARRIOR.get_hud_state(WST, by_key.sunder, clock)
    eq(s.hidden, nil, "warrior: hud_show_sunder true shows the Sunder mirror")
    eq(s.remaining, nil, "warrior: the Sunder mirror reports no cooldown")
    eq(s.duration, nil, "warrior: the Sunder mirror carries no duration")
    eq(s.glow, nil, "warrior: the Sunder mirror is display-only (no glow)")
    WST.gcd = {}
    wdb.hud_show_sunder = nil
    s = WST.WARRIOR.get_hud_state(WST, by_key.sunder, clock)
    eq(s.hidden, true, "warrior: clearing the toggle hides the Sunder mirror again")
    wdb.hud_show_sunder = nil
end

--=========================================================================================
-- 15) Druid provider: slots, creation and live readers
--=========================================================================================
do
    local d = build({ class = "DRUID" })
    local dst, DST = d.st, d.ST
    local DHUD = dst.hud
    check(type(DST.DRUID.get_hud_state) == "function", "druid: the class defines the provider")
    check(type(DST.DRUID.HUD_SLOTS) == "table", "druid: the class defines HUD_SLOTS")
    local slots = DST.DRUID.HUD_SLOTS
    eq(#slots, 11, "druid: nine ability slots plus the two trinket slots")
    local expected = { "maul", "mangle", "rip", "rake", "bite", "shred", "claw",
        "tf", "berserk", "trinket1", "trinket2" }
    local by_key, keys_ok, desc_ok = {}, true, true
    for i = 1, #slots do
        by_key[slots[i].key] = slots[i]
        if slots[i].key ~= expected[i] then keys_ok = false end
        if not DHUD.validate_slot(slots[i], true) then desc_ok = false end
    end
    check(keys_ok, "druid: the slot order follows the guide's")
    check(desc_ok, "druid: every descriptor passes the contract")
    eq(slots[1].spell, 6807, "druid: Maul keeps the module's rank-1 id")
    eq(by_key.claw.spell, 9850, "druid: Claw ships the sim Forever id")

    DHUD.init(DST)
    check(DHUD.frame ~= nil, "druid: the HUD builds")
    eq(#DHUD.icons, 11, "druid: all eleven valid slots build an icon")
    -- The creation paint (apply_settings' trailing update_display) already observes
    -- the dead Claw toggle + TF/Berserk probes and reflows: six live slots, no gap.
    eq(DHUD.frame.width, 6 * 36 + 5 * 2, "druid: the row sizes to the six live slots")

    clock = 700
    DST.gcd = {}
    DST.in_combat = false
    DST.insufficient_rage = false
    -- no native cooldowns: a ready slot reports nothing without a GCD
    local s = DST.DRUID.get_hud_state(DST, by_key.rip, clock)
    eq(s.remaining, nil, "druid: a ready Rip reports no cooldown")
    eq(s.duration, nil, "druid: a ready Rip reports no duration")
    -- the GCD swipe still shows on every rotational slot
    DST.gcd = { expires = clock + 1.4, spell_length = 1.5 }
    s = DST.DRUID.get_hud_state(DST, by_key.mangle, clock)
    near(s.remaining, 1.4, 1e-9, "druid: Mangle takes the GCD swipe")
    -- a GCD echo on the ability itself is filtered, not counted
    cooldowns["Rip"] = { start = clock, duration = 1.5 }
    DST.gcd = {}
    s = DST.DRUID.get_hud_state(DST, by_key.rip, clock)
    eq(s.remaining, nil, "druid: a GCD-length reading is not a cooldown")
    cooldowns["Rip"] = nil
    -- the Maul slot greys while the queued Maul is unaffordable
    DST.insufficient_rage = true
    s = DST.DRUID.get_hud_state(DST, by_key.maul, clock)
    eq(s.desaturate, true, "druid: Maul greys on insufficient rage")
    DST.insufficient_rage = false
    s = DST.DRUID.get_hud_state(DST, by_key.maul, clock)
    eq(s.desaturate, nil, "druid: an affordable Maul is not greyed")
    -- Claw display mirror: nil toggle hides (no default-visible change), true
    -- takes the rotational GCD path; no probe, no rule.
    s = DST.DRUID.get_hud_state(DST, by_key.claw, clock)
    eq(s.hidden, true, "druid: nil hud_show_claw hides the Claw slot")
    local claw_db = DST.get_class_table()
    claw_db.hud_show_claw = true
    DST.gcd = {}
    s = DST.DRUID.get_hud_state(DST, by_key.claw, clock)
    eq(s.hidden, nil, "druid: hud_show_claw true shows the Claw slot")
    eq(s.remaining, nil, "druid: a ready Claw with no GCD reports no cooldown")
    DST.gcd = { expires = clock + 1.4, spell_length = 1.5 }
    s = DST.DRUID.get_hud_state(DST, by_key.claw, clock)
    near(s.remaining, 1.4, 1e-9, "druid: Claw takes the GCD swipe")
    DST.gcd = {}
    claw_db.hud_show_claw = nil
    s = DST.DRUID.get_hud_state(DST, by_key.claw, clock)
    eq(s.hidden, true, "druid: clearing the toggle hides Claw again")
end

--=========================================================================================
-- 16) Shaman provider: slots, creation and live readers
--=========================================================================================
do
    local m = build({ class = "SHAMAN" })
    local mst, MST = m.st, m.ST
    local MHUD = mst.hud
    check(type(MST.SHAMAN.get_hud_state) == "function", "shaman: the class defines the provider")
    check(type(MST.SHAMAN.HUD_SLOTS) == "table", "shaman: the class defines HUD_SLOTS")
    local slots = MST.SHAMAN.HUD_SLOTS
    eq(#slots, 11, "shaman: nine ability slots plus the two trinket slots")
    local expected = { "stormstrike", "flameshock", "weave", "firenova",
        "earthshock", "twist", "lightningshield", "searing", "coe",
        "trinket1", "trinket2" }
    local by_key, keys_ok, desc_ok = {}, true, true
    for i = 1, #slots do
        by_key[slots[i].key] = slots[i]
        if slots[i].key ~= expected[i] then keys_ok = false end
        if not MHUD.validate_slot(slots[i], true) then desc_ok = false end
    end
    check(keys_ok, "shaman: the slot order follows the guide's")
    check(desc_ok, "shaman: every descriptor passes the contract")
    eq(slots[1].spell, 17364, "shaman: Stormstrike keeps the module's id")
    eq(slots[4].spell, 1535, "shaman: Fire Nova keeps the module's rank-1 id")

    MHUD.init(MST)
    check(MHUD.frame ~= nil, "shaman: the HUD builds")
    eq(#MHUD.icons, 11, "shaman: all eleven valid slots build an icon")
    eq(MHUD.frame.width, 6 * 36 + 5 * 2, "shaman: the row sizes to the six shown slots")

    clock = 800
    MST.gcd = {}
    MST.in_combat = false
    cooldowns["Stormstrike"] = { start = clock - 4, duration = 10 }
    local s = MST.SHAMAN.get_hud_state(MST, by_key.stormstrike, clock)
    near(s.remaining, 6, 1e-9, "shaman: SS remaining comes from the client cooldown")
    eq(s.duration, 10, "shaman: SS carries its full cooldown")
    eq(s.desaturate, true, "shaman: an on-cooldown SS greys out")

    -- Stormstrike glows when ready, in combat (the paladin's wings rule)
    cooldowns["Stormstrike"] = nil
    MST.in_combat = true
    s = MST.SHAMAN.get_hud_state(MST, by_key.stormstrike, clock)
    eq(s.glow, true, "shaman: ready Stormstrike glows in combat")
    MST.in_combat = false
    s = MST.SHAMAN.get_hud_state(MST, by_key.stormstrike, clock)
    eq(s.glow, false, "shaman: out of combat Stormstrike does not glow")

    -- Fire Nova's real cooldown is read by name with its 15 s length
    cooldowns["Fire Nova Totem"] = { start = clock - 5, duration = 15 }
    s = MST.SHAMAN.get_hud_state(MST, by_key.firenova, clock)
    near(s.remaining, 10, 1e-9, "shaman: Fire Nova's real cooldown is read by name")
    eq(s.duration, 15, "shaman: Fire Nova carries its full cooldown")
    cooldowns["Fire Nova Totem"] = nil

    -- The two maintain mirrors (S-19 / S-17): display-only, hidden until their
    -- hud_show_<key> toggle reads exactly true (nil = off - the HUD treats a nil
    -- toggle as wanted, so the provider-level hide is the no-default-visible gate).
    MST.in_combat = true
    s = MST.SHAMAN.get_hud_state(MST, by_key.lightningshield, clock)
    eq(s.hidden, true, "shaman: the Lightning Shield mirror hides without its toggle")
    s = MST.SHAMAN.get_hud_state(MST, by_key.searing, clock)
    eq(s.hidden, true, "shaman: the Searing mirror hides without its toggle")
    s = MST.SHAMAN.get_hud_state(MST, by_key.coe, clock)
    eq(s.hidden, true, "shaman: the Call of the Elements mirror hides without its toggle")
    class_db.hud_show_lightningshield = true
    MST.weave_shield_scanned = false
    s = MST.SHAMAN.get_hud_state(MST, by_key.lightningshield, clock)
    eq(s.hidden, true, "shaman: an unrun aura walk draws nothing (unknown-hides)")
    MST.weave_shield_scanned = true
    MST.weave_shield_type = "lightning"
    s = MST.SHAMAN.get_hud_state(MST, by_key.lightningshield, clock)
    eq(s.hidden, nil, "shaman: an up-to-date shield shows its slot")
    eq(s.glow, false, "shaman: an up-to-date shield never glows")
    MST.weave_shield_type = nil
    s = MST.SHAMAN.get_hud_state(MST, by_key.lightningshield, clock)
    eq(s.glow, true, "shaman: a missing shield glows (the cast is needed)")
    MST.in_combat = false
    s = MST.SHAMAN.get_hud_state(MST, by_key.lightningshield, clock)
    eq(s.glow, false, "shaman: out of combat the shield never glows")
    class_db.hud_show_lightningshield = nil
    class_db.hud_show_searing = true
    s = MST.SHAMAN.get_hud_state(MST, by_key.searing, clock)
    eq(s.hidden, true, "shaman: an unknown Searing Totem draws nothing (the known gate)")
    class_db.hud_show_searing = nil
end

--=========================================================================================
-- 17) Non-paladin wiring: post_init initialises the HUD, the class hook syncs it
--=========================================================================================
do
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end

    local wired = { "hunter", "warrior", "druid", "shaman", "rogue" }
    for i = 1, #wired do
        local src = read("classes/" .. wired[i] .. ".lua")
        check(src:find("st.hud.init(self)", 1, true) ~= nil,
            "classes/" .. wired[i] .. ".lua initialises the HUD from post_init")
        check(src:find("st.hud.on_bar_update(self, hand)", 1, true) ~= nil,
            "classes/" .. wired[i] .. ".lua syncs the HUD layout from its class hook")
        check(src:find("get_hud_state", 1, true) ~= nil,
            "classes/" .. wired[i] .. ".lua defines the HUD provider")
        check(src:find("get_rotation_key", 1, true) ~= nil,
            "classes/" .. wired[i] .. ".lua defines the rotation source")
    end
end

--=========================================================================================
-- 18) Hidden-flip reflow: provider-hidden slots reserve no row width
--=========================================================================================
do
    -- Druid end-to-end (no stubbing): the sandbox client carries no TF/Berserk
    -- spell data, so both probes stay negative and both slots hide on the tick;
    -- Claw hides on its nil toggle (no default-visible change).
    local d = build({ class = "DRUID" })
    local dst, DST = d.st, d.ST
    local DHUD = dst.hud
    DHUD.init(DST)
    -- The creation paint (apply_settings' trailing update_display) already observes
    -- the dead Claw toggle + TF/Berserk probes and reflows: six live slots, no gap.
    eq(DHUD.frame.width, 6 * 36 + 5 * 2,
        "reflow: the first paint already closes the dead slots' gap")
    eq(DHUD.icons[7].last_hidden, true, "reflow: the dead Claw slot records its liveness")
    eq(DHUD.icons[8].last_hidden, true, "reflow: the dead TF slot records its liveness")
    eq(DHUD.icons[9].last_hidden, true, "reflow: the dead Berserk slot records its liveness")
    eq(DHUD.icons[2].last_hidden, false, "reflow: the live Mangle slot records its liveness")
    check(not DHUD.icons[7]:IsShown(), "reflow: the dead Claw icon hides")
    check(not DHUD.icons[8]:IsShown(), "reflow: the dead TF icon hides")
    check(not DHUD.icons[9]:IsShown(), "reflow: the dead Berserk icon hides")
    near(DHUD.icons[3].point[4], 2 * (36 + 2), 1e-9,
        "reflow: survivors shift left into the closed gap")

    -- A further identical tick flips nothing: providers still run exactly once
    -- each, and the row stays put.
    clock = 800
    DST.gcd = {}
    DST.in_combat = false
    local provider_calls = 0
    local real_druid = DST.DRUID.get_hud_state
    DST.DRUID.get_hud_state = function(self2, slot2, now2)
        provider_calls = provider_calls + 1
        return real_druid(self2, slot2, now2)
    end
    DHUD.update_display(DST)
    eq(provider_calls, 9, "reflow: a tick still runs each wanted provider exactly once")
    eq(DHUD.frame.width, 6 * 36 + 5 * 2, "reflow: a flip-less tick leaves the row alone")
    DST.DRUID.get_hud_state = real_druid
end

do
    -- Hide / revive / combat-deferral on a fresh paladin row (stubbed provider).
    local r = build()
    local rst, RST = r.st, r.ST
    local RHUD = rst.hud
    RHUD.init(RST)
    eq(RHUD.frame.width, 7 * 36 + 6 * 2, "reflow: the paladin row starts seven wide")
    local real_paladin = RST.PALADIN.get_hud_state
    local hide_cs = false
    RST.PALADIN.get_hud_state = function(self2, slot2, now2)
        if slot2.key == "cs" and hide_cs then
            return { hidden = true }
        end
        return real_paladin(self2, slot2, now2)
    end
    clock = 900
    RST.gcd = {}
    local provider_calls = 0
    local counting = RST.PALADIN.get_hud_state
    RST.PALADIN.get_hud_state = function(self2, slot2, now2)
        provider_calls = provider_calls + 1
        return counting(self2, slot2, now2)
    end
    hide_cs = true
    RHUD.update_display(RST)
    eq(provider_calls, 12, "reflow: the hiding tick runs each wanted provider exactly once")
    check(not RHUD.icons[1]:IsShown(), "reflow: the hidden CS icon hides on the tick")
    eq(RHUD.frame.width, 6 * 36 + 5 * 2, "reflow: the row closes the hidden slot's gap")
    near(RHUD.icons[2].point[4], 0, 1e-9, "reflow: the row re-flows without the hidden slot")

    -- Revive rejoins the row without a settings change.
    hide_cs = false
    provider_calls = 0
    RHUD.update_display(RST)
    eq(provider_calls, 12, "reflow: the revive tick runs each wanted provider exactly once")
    check(RHUD.icons[1]:IsShown(), "reflow: the revived slot re-shows without a settings change")
    eq(RHUD.frame.width, 7 * 36 + 6 * 2, "reflow: the revive restores the row width")
    near(RHUD.icons[2].point[4], 38, 1e-9, "reflow: the revive pushes survivors back over")

    -- Combat: the icon still hides (non-secure frames), but the geometry waits.
    hide_cs = true
    lockdown = true
    RHUD.update_display(RST)
    eq(RHUD.pending_apply, true, "reflow: a combat flip defers through the pending latch")
    eq(RHUD.frame.width, 7 * 36 + 6 * 2,
        "reflow: the row geometry never shifts mid-fight")
    check(not RHUD.icons[1]:IsShown(), "reflow: the icon itself still hides in combat")
    lockdown = false
    RHUD.on_update(RST, 0.06)
    eq(RHUD.pending_apply, false, "reflow: the combat exit clears the pending latch")
    eq(RHUD.frame.width, 6 * 36 + 5 * 2,
        "reflow: the combat exit applies the deferred reflow")
    RST.PALADIN.get_hud_state = real_paladin
end

--=========================================================================================
-- 19) Rogue provider: trinket inputs on the shared ICD row (X1)
--=========================================================================================
-- The rogue is the only class without hud_state coverage: its spell slots resolve
-- their ids from the client's spell data (apply_spell_ids) before the HUD builds,
-- while the two trinket slots are HUD-served like every other class. This section
-- pins the shared-row half: the 13 descriptors, the trinket inputs, the
-- provider's cleared (never invented) trinket state, and the unknown-duration
-- discipline (no icd entry -> no stamp, no swipe) through the rogue row.
do
    local r = build({ class = "ROGUE" })
    local rst, RST = r.st, r.ST
    local RHUD = rst.hud
    check(type(RST.ROGUE.get_hud_state) == "function", "rogue: the class defines the provider")
    check(type(RST.ROGUE.HUD_SLOTS) == "table", "rogue: the class defines HUD_SLOTS")
    local slots = RST.ROGUE.HUD_SLOTS
    eq(#slots, 13, "rogue: eleven ability slots plus the two trinket slots")
    local expected = { "snd", "rupture", "ea", "ar", "bf", "tea", "kick",
        "kidney", "restealth", "bandage", "coldblood", "trinket1", "trinket2" }
    local by_key, keys_ok = {}, true
    for i = 1, #slots do
        by_key[slots[i].key] = slots[i]
        if slots[i].key ~= expected[i] then keys_ok = false end
    end
    check(keys_ok, "rogue: the slot order follows the teardown")
    -- The shared-row inputs validate with and without a provider (the frozen
    -- contract: trinket slots are HUD-served) and read the trinket slots.
    eq(RHUD.validate_slot(by_key.trinket1, true), true,
        "rogue: trinket 1 validates with a provider")
    eq(RHUD.validate_slot(by_key.trinket1, false), true,
        "rogue: trinket 1 validates without a provider")
    eq(RHUD.validate_slot(by_key.trinket2, false), true,
        "rogue: trinket 2 validates without a provider")
    eq(by_key.trinket1.inv_slot, 13, "rogue: trinket 1 reads inventory slot 13")
    eq(by_key.trinket2.inv_slot, 14, "rogue: trinket 2 reads inventory slot 14")
    -- Spell slots ship unresolved: the ids come from apply_spell_ids before the
    -- HUD builds (a slot with no icon source never builds, per the contract).
    for i = 1, 11 do
        eq(slots[i].spell, nil, "rogue: " .. slots[i].key .. " ships without a remembered id")
    end
    eq(RHUD.validate_slot(by_key.snd, true), false,
        "rogue: an unresolved spell slot does not validate")

    -- Resolve the spell slots the way apply_spell_ids does (a known fixture id
    -- stands in for the client's spell data), keep only the trinket inputs
    -- wanted, and build: the X1 row is the two trinket icons.
    for i = 1, 11 do
        slots[i].spell = 35395
    end
    local spell_keys = { "snd", "rupture", "ea", "ar", "bf", "tea", "kick",
        "kidney", "restealth", "bandage", "coldblood" }
    for i = 1, #spell_keys do
        class_db["hud_show_" .. spell_keys[i]] = false
    end
    clock = 900
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    item_ids[14] = 29383
    item_textures[14] = "tex_brooch"
    RHUD.init(RST)
    check(RHUD.frame ~= nil, "rogue: the HUD builds")
    eq(#RHUD.icons, 13, "rogue: all thirteen valid slots build an icon")
    eq(RHUD.icons[12].show_key, "hud_show_trinket1",
        "rogue: the trinket toggle key is derived")
    eq(RHUD.frame.width, 2 * 36 + 2, "rogue: the row sizes to the two trinket slots")

    -- The provider reports nothing for the HUD-served slots: the cleared table,
    -- never an invented state (the X1 never-guess rule at the provider level).
    local s = RST.ROGUE.get_hud_state(RST, by_key.trinket1, clock)
    eq(s.remaining, nil, "rogue: the provider reports no trinket remaining")
    eq(s.duration, nil, "rogue: the provider reports no trinket duration")
    eq(s.hidden, nil, "rogue: the provider does not hide the trinket slot")
    eq(s.texture, nil, "rogue: the provider reports no trinket texture")

    -- Unknown-duration discipline through the rogue row: an item with no icd
    -- entry stamps nothing on the proc landing and reads idle (hide, no swipe).
    local t14 = RHUD.trinkets[14]
    eq(t14.icd, nil, "rogue: the unknown item carries no ICD length")
    RHUD.on_aura_applied(RST, "Player-1", 35166, clock)
    eq(t14.icd_expires, nil, "rogue: no icd entry -> the CLEU application stamps nothing")
    s = RHUD.trinket_state(RST, by_key.trinket2, clock)
    eq(s.remaining, nil, "rogue: the unknown ICD reads idle (no countdown)")
    eq(s.duration, nil, "rogue: the unknown ICD carries no swipe")
    item_ids[14] = nil
    RHUD.read_trinket(14)
    eq(RHUD.icon_should_show(RST, RHUD.icons[13], false), false,
        "rogue: an emptied trinket slot hides again")
end

--=========================================================================================
-- H2/M1/M2: hunter-proctor-fixes pins (hud.lua + ldb.lua)
--=========================================================================================
do
    -- H2: secret-hole - a proc buff above a nil row is still detected, and the
    -- walk stays capped at 40 rows.
    local b = build()
    local bHUD, bST = b.st.hud, b.ST
    bHUD.init(bST)
    local tslot = nil
    for i = 1, #bST.PALADIN.HUD_SLOTS do
        if bST.PALADIN.HUD_SLOTS[i].key == "trinket1" then
            tslot = bST.PALADIN.HUD_SLOTS[i]
        end
    end
    check(tslot ~= nil, "H2: the trinket1 descriptor exists")
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    bHUD.read_trinket(13)
    clock = 400
    aura_list = {}
    aura_list[3] = { name = "Lust for Battle", duration = 10,
        expiration = clock + 8, spell_id = 34775 }
    local s = bHUD.trinket_state(bST, tslot, clock)
    near(s.remaining, 8, 1e-9, "H2: a proc above a nil row is still detected")
    eq(s.duration, 10, "H2: the proc duration survives the hole")
    -- Cap: an empty list still walks the full 40-row cap (no early break).
    aura_list = {}
    local aura_calls = 0
    local real_unit_aura = b.env.UnitAura
    b.env.UnitAura = function(unit, index, filter)
        aura_calls = aura_calls + 1
        return real_unit_aura(unit, index, filter)
    end
    bHUD.trinket_state(bST, tslot, clock)
    b.env.UnitAura = real_unit_aura
    eq(aura_calls, 40, "H2: the scan walks the full 40-row cap")
end

do
    -- M1: a throwing CLEU registration is counted and chats exactly once.
    local b = build()
    local bHUD, bST = b.st.hud, b.ST
    bHUD.init(bST)
    eq(bHUD.cleu_register_errors, 0, "M1: a clean registration records no error")
    local notices = {}
    b.st.utils.print_msg = function(msg) notices[#notices + 1] = msg end
    bHUD.event_frame = nil
    local real_create = b.env.CreateFrame
    b.env.CreateFrame = function(...)
        local f = real_create(...)
        local real_register = f.RegisterEvent
        f.RegisterEvent = function(self, event)
            if event == "COMBAT_LOG_EVENT_UNFILTERED" then
                error("M1 probe throw")
            end
            return real_register(self, event)
        end
        return f
    end
    bHUD.build_event_frame()
    eq(bHUD.cleu_register_errors, 1, "M1: a failed CLEU registration is counted")
    eq(#notices, 1, "M1: the failure chats once")
    check((notices[1] or ""):find("trinket internal cooldowns", 1, true) ~= nil,
        "M1: the notice names the degraded feed")
    bHUD.event_frame = nil
    bHUD.build_event_frame()
    b.env.CreateFrame = real_create
    eq(bHUD.cleu_register_errors, 2, "M1: every failure counts")
    eq(#notices, 1, "M1: the notice stays one-time")
end

do
    -- M2: no swing state publishes the "--" sentinel (ldb.lua; no ldb_state file
    -- ships, so the pin lives here per the dispatch).
    local broker_obj = nil
    local broker = {
        NewDataObject = function(_, name, obj) broker_obj = obj return obj end,
        GetDataObjectByName = function() return broker_obj end,
    }
    local real_libstub = main.env.LibStub
    main.env.LibStub = function(major, silent)
        if major == "LibDataBroker-1.1" then return broker end
        return real_libstub(major, silent)
    end
    local chunk = assert(loadfile(ROOT .. "ldb.lua"))
    setfenv(chunk, main.env)
    chunk("SwedgeTimer", main.st)
    main.env.LibStub = real_libstub
    local ldb = main.st.ldb
    check(ldb ~= nil and type(ldb.update) == "function", "M2: ldb.lua loads over the hud sandbox")
    clock = 500
    ST.mainhand = { speed = 2.6, ends_at = clock + 2.6 }
    ldb.update(ST, "mainhand")
    check(broker_obj ~= nil, "M2: the first tick creates the data object")
    eq(broker_obj.value, "2.60", "M2: live swing publishes the remaining")
    -- Swing gone: the stale number is replaced, not left up.
    ST.mainhand = nil
    clock = clock + 1
    ldb.update(ST, "mainhand")
    eq(broker_obj.value, "--", "M2: no swing state publishes the sentinel")
    eq(ldb.last_value, "--", "M2: the sentinel updates the write cache")
    -- A second stateless tick republishes nothing new (the sentinel is stable).
    clock = clock + 1
    ldb.update(ST, "mainhand")
    eq(broker_obj.value, "--", "M2: the sentinel is stable across ticks")
    -- Live swing returns: the sentinel is replaced by the new remaining.
    clock = clock + 1
    ST.mainhand = { speed = 2.6, ends_at = clock + 2.6 }
    ldb.update(ST, "mainhand")
    eq(broker_obj.value, "2.60", "M2: live swing replaces the sentinel")
end

--=========================================================================================
-- 20) Trinket usable-only gate (operator order): on-use/proc show, passive/unknown hide
--=========================================================================================
do
    local u = build()
    local uHUD, uST = u.st.hud, u.ST
    uHUD.init(uST)
    local tslot = nil
    for i = 1, #uST.PALADIN.HUD_SLOTS do
        if uST.PALADIN.HUD_SLOTS[i].key == "trinket1" then
            tslot = uST.PALADIN.HUD_SLOTS[i]
        end
    end
    check(tslot ~= nil, "usable gate: the trinket1 descriptor exists")
    check(type(uHUD.trinket_usable) == "function", "usable gate: the helper ships")
    clock = 1000
    -- Known proc shows (TRINKET_DATA buff, no on-use cooldown).
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    item_cooldowns[13] = nil
    aura_list = {}
    uHUD.read_trinket(13)
    eq(uHUD.trinket_usable(uHUD.trinkets[13], 13), true, "usable gate: a known proc is usable")
    eq(uHUD.icon_should_show(uST, uHUD.icons[5], false), true, "usable gate: a known proc shows")
    local s = uHUD.trinket_state(uST, tslot, clock)
    eq(s.hidden, nil, "usable gate: a known proc is not hidden")
    -- Live proc shows with its swipe.
    aura_list = { { name = "Lust for Battle", duration = 10, expiration = clock + 8, spell_id = 34775 } }
    s = uHUD.trinket_state(uST, tslot, clock)
    near(s.remaining, 8, 1e-9, "usable gate: a live proc counts down")
    eq(s.hidden, nil, "usable gate: a live proc is not hidden")
    aura_list = {}
    -- On-use shows via the live enable flag (unknown id, never guessed from the table).
    item_ids[13] = 99999
    item_textures[13] = "tex_use"
    item_cooldowns[13] = { start = 0, duration = 0, enable = 1 }
    uHUD.read_trinket(13)
    eq(uHUD.trinket_usable(uHUD.trinkets[13], 13), true, "usable gate: a ready on-use is usable")
    eq(uHUD.icon_should_show(uST, uHUD.icons[5], false), true, "usable gate: a ready on-use shows")
    s = uHUD.trinket_state(uST, tslot, clock)
    eq(s.hidden, nil, "usable gate: a ready on-use is not hidden")
    eq(s.remaining, nil, "usable gate: a ready on-use reads idle (no swipe)")
    -- On-use on cooldown shows with its swipe.
    item_cooldowns[13] = { start = clock - 5, duration = 120, enable = 1 }
    s = uHUD.trinket_state(uST, tslot, clock)
    near(s.remaining, 115, 1e-9, "usable gate: an on-use cooldown is counted")
    eq(s.hidden, nil, "usable gate: an on-use cooldown is not hidden")
    -- Passive stat stick hides (unknown id, disabled cooldown, no buff).
    item_ids[13] = 77777
    item_textures[13] = "tex_stat"
    item_cooldowns[13] = nil
    uHUD.read_trinket(13)
    eq(uHUD.trinket_usable(uHUD.trinkets[13], 13), false, "usable gate: a passive stat stick is not usable")
    eq(uHUD.icon_should_show(uST, uHUD.icons[5], false), false, "usable gate: a passive stat stick hides")
    s = uHUD.trinket_state(uST, tslot, clock)
    eq(s.hidden, true, "usable gate: a passive stat stick reports hidden")
    -- Unknown effect hides too (never guess): a different unknown id, same shape.
    item_ids[13] = 88888
    item_textures[13] = "tex_unknown"
    item_cooldowns[13] = nil
    aura_list = { { name = "Something Else", duration = 10, expiration = clock + 8, spell_id = 99999 } }
    uHUD.read_trinket(13)
    eq(uHUD.trinket_usable(uHUD.trinkets[13], 13), false, "usable gate: an unknown effect is not usable")
    eq(uHUD.icon_should_show(uST, uHUD.icons[5], false), false, "usable gate: an unknown effect hides")
    s = uHUD.trinket_state(uST, tslot, clock)
    eq(s.hidden, true, "usable gate: an unknown effect reports hidden")
    aura_list = {}
    -- Empty hides (nil-safe, no item).
    item_ids[13] = nil
    uHUD.read_trinket(13)
    eq(uHUD.trinket_usable(uHUD.trinkets[13], 13), false, "usable gate: an empty slot is not usable")
    eq(uHUD.icon_should_show(uST, uHUD.icons[5], false), false, "usable gate: an empty slot hides")
end

--=========================================================================================
-- 20b) SEC-10 (2026-11-06 secret-hud lane): a restricted item-cooldown read is UNKNOWN,
-- not passive. compat's api.GetInventoryItemCooldown returns its idle shape (0,0,0) plus
-- a fourth `restricted = true` when the client hid any raw field. The old gate read
-- `use_enable == 1` -> false and an equipped on-use trinket's HUD slot silently
-- disappeared on Forever. The slot must stay visible in the restricted face (grey, no
-- swipe, no fabricated countdown) while a READABLE passive still hides and a readable
-- on-use still shows exactly as before.
--=========================================================================================
do
    local r = build()
    local rHUD, rST = r.st.hud, r.ST
    rHUD.init(rST)
    local notices = {}
    r.st.utils.print_msg = function(msg) notices[#notices + 1] = tostring(msg) end
    local tslot = nil
    for i = 1, #rST.PALADIN.HUD_SLOTS do
        if rST.PALADIN.HUD_SLOTS[i].key == "trinket1" then
            tslot = rST.PALADIN.HUD_SLOTS[i]
        end
    end
    check(tslot ~= nil, "SEC-10: the trinket1 descriptor exists")
    clock = 2000

    -- An equipped on-use trinket whose cooldown timing the client hides.
    item_ids[13] = 99999
    item_textures[13] = "tex_use"
    item_cooldowns[13] = { restricted = true }
    aura_list = {}
    rHUD.read_trinket(13)

    -- The real compat wrapper's contract (the HUD consumes this, not a mock): idle
    -- zeros + the additive fourth return.
    local start_time, duration, enabled, restricted = r.st.api.GetInventoryItemCooldown(13)
    eq(start_time, 0, "SEC-10: a restricted start degrades to the idle zero")
    eq(duration, 0, "SEC-10: a restricted duration degrades to the idle zero")
    eq(enabled, 0, "SEC-10: a restricted enabled degrades to the idle zero")
    eq(restricted, true, "SEC-10: the wrapper flags the restricted read (fourth return)")

    -- (a) tri-state helpers: unknown keeps the slot, never hides it.
    eq(rHUD.trinket_usable(rHUD.trinkets[13], 13), nil,
        "SEC-10: a restricted on-use probe is unknown (nil), not passive (false)")
    eq(rHUD.icon_should_show(rST, rHUD.icons[5], false), true,
        "SEC-10: a restricted on-use trinket keeps its HUD slot visible")
    local s = rHUD.trinket_state(rST, tslot, clock)
    eq(s.hidden, nil, "SEC-10: the restricted slot is not hidden")
    eq(s.restricted, true, "SEC-10: the state carries restricted = true")
    eq(s.remaining, nil, "SEC-10: no countdown value is invented")
    eq(s.duration, nil, "SEC-10: no swipe duration is invented")
    eq(s.text_remaining, nil, "SEC-10: no countdown text is invented")
    eq(#notices, 1, "SEC-10: the first restricted trinket paints one chat notice")
    check((notices[1] or ""):find("restricted", 1, true) ~= nil,
        "SEC-10: the notice names the restricted read")
    rHUD.trinket_state(rST, tslot, clock)
    rHUD.trinket_state(rST, tslot, clock)
    eq(#notices, 1, "SEC-10: the notice is once per session, never per tick")

    -- (a2) end to end through the real display driver: the slot is shown, no swipe and
    -- no text (the existing restricted paint face). refresh_layout_cache is the driver's
    -- live occupancy pass (the trinket was equipped after init, so wanted flips here).
    rHUD.refresh_layout_cache(rST)
    rHUD.update_display(rST)
    check(rHUD.icons[5]:IsShown(), "SEC-10 tick: the trinket slot stays shown on the restricted read")
    local cd = rHUD.icons[5].cooldown
    check(cd.cooldown_duration == nil or cd.cooldown_duration == 0,
        "SEC-10 tick: the tick paints no cooldown swipe for the unknown read")
    eq(rHUD.icons[5].text.hidden, true, "SEC-10 tick: the tick paints no countdown text")
    eq(rHUD.icons[5].texture.desaturated, true, "SEC-10 tick: the unknown face is greyed")

    -- The restricted flag owns the visual even over a state that carries timing: the
    -- swipe is cleared (never replaced) and the text stays hidden.
    clock = 2001
    local icon = rHUD.icons[5]
    rHUD.paint(rST, icon, { remaining = 5, duration = 6, text_remaining = 5, desaturate = true }, clock)
    eq(icon.cooldown.cooldown_sets, 1, "SEC-10 paint control: a readable state starts a swipe")
    eq(icon.text.hidden, false, "SEC-10 paint control: a readable state shows its text")
    clock = 2002
    rHUD.paint(rST, icon, { restricted = true, remaining = 5, duration = 6, text_remaining = 5 }, clock)
    eq(icon.cooldown.cooldown_duration, 0, "SEC-10 paint: the restricted state clears the swipe")
    check(icon.cooldown.shown == false, "SEC-10 paint: the cooldown frame hides")
    eq(icon.text.hidden, true, "SEC-10 paint: the restricted state paints no countdown text")
    eq(icon.texture.desaturated, true, "SEC-10 paint: the restricted state is greyed")
    -- A FRESH icon (no prior swipe) gets no SetCooldown call at all.
    local fresh = rHUD.icons[6]
    rHUD.paint(rST, fresh, { restricted = true, remaining = 5, duration = 6 }, clock)
    check(fresh.cooldown.cooldown_sets == nil,
        "SEC-10 paint: a fresh restricted icon issues no SetCooldown")
    check(not fresh.cooldown.shown, "SEC-10 paint: a fresh restricted icon shows no cooldown frame")

    -- (a3) SEC-12 (2026-11-07): defence in depth. A provider that forgets
    -- restricted=true and hands the paint a SECRET number must still land on the
    -- grey-unknown face - the first comparison would otherwise raise on the real client
    -- and take the whole HUD tick down. The sentinels are unique (see secret()).
    clock = 2003
    local leaky = rHUD.icons[5]
    rHUD.paint(rST, leaky, {
        remaining = secret(424242), duration = 424243,
        text_remaining = secret(424244),
    }, clock)
    eq(leaky.cooldown.cooldown_duration, 0,
        "SEC-12: a leaked secret state clears the swipe")
    check(leaky.cooldown.shown == false,
        "SEC-12: a leaked secret state hides the cooldown frame")
    eq(leaky.text.hidden, true, "SEC-12: a leaked secret state paints no countdown text")
    eq(leaky.texture.desaturated, true, "SEC-12: a leaked secret state is greyed")

    -- (b) a READABLE passive stat stick still hides (the fourth return is absent/nil).
    item_ids[13] = 77777
    item_textures[13] = "tex_stat"
    item_cooldowns[13] = { start = 0, duration = 0, enable = 0 }
    rHUD.read_trinket(13)
    eq(rHUD.trinket_usable(rHUD.trinkets[13], 13), false,
        "SEC-10 control: a readable passive probe is false")
    eq(rHUD.icon_should_show(rST, rHUD.icons[5], false), false,
        "SEC-10 control: a readable passive trinket still hides")
    s = rHUD.trinket_state(rST, tslot, clock)
    eq(s.hidden, true, "SEC-10 control: the readable passive reports hidden")
    eq(s.restricted, nil, "SEC-10 control: a readable passive is not marked restricted")

    -- (c) a READABLE on-use trinket shows as today (the restricted flag must not latch).
    item_ids[13] = 99999
    item_cooldowns[13] = { start = 0, duration = 0, enable = 1 }
    rHUD.read_trinket(13)
    eq(rHUD.trinket_usable(rHUD.trinkets[13], 13), true,
        "SEC-10 control: a readable on-use probe stays true")
    eq(rHUD.icon_should_show(rST, rHUD.icons[5], false), true,
        "SEC-10 control: a readable on-use trinket shows as today")
    s = rHUD.trinket_state(rST, tslot, clock)
    eq(s.hidden, nil, "SEC-10 control: a readable on-use is not hidden")
    eq(s.restricted, nil, "SEC-10 control: the restricted flag does not latch on a readable read")

    -- A known proc buff is readable evidence and still wins over an unknown cooldown.
    item_ids[13] = 28830
    item_textures[13] = "tex_dst"
    item_cooldowns[13] = { restricted = true }
    rHUD.read_trinket(13)
    eq(rHUD.trinket_usable(rHUD.trinkets[13], 13), true,
        "SEC-10: a known proc buff stays usable even when the cooldown read is restricted")

    item_ids[13] = nil
    item_cooldowns[13] = nil
    aura_list = {}
end

--=========================================================================================
-- N2: per-icon isolation - a throwing provider costs only its own icon, never the row.
-- First throw prints once, every throw counts in ST.bar_hook_errors (the /st diag
-- counter), the site quarantines after 25. Degrade hides the failed icon.
--=========================================================================================
do
    local b = build()
    local bST, bHUD = b.ST, b.st.hud
    bHUD.init(bST)
    local notices = {}
    bST.Print = function(_, msg) notices[#notices + 1] = tostring(msg) end
    local real = bST.PALADIN.get_hud_state
    bST.PALADIN.get_hud_state = function(self2, slot2, now2)
        if slot2.key == "cs" then error("N2 probe throw") end
        return real(self2, slot2, now2)
    end
    clock = 600
    bST.gcd = {}
    local ok, err = pcall(bHUD.update_display, bST)
    check(ok, "N2: a throwing slot does not break the row (" .. tostring(err) .. ")")
    eq(bST.bar_hook_errors.count, 1, "N2: the throw is counted")
    eq(bST.bar_hook_errors.by_site["hud:cs"], 1, "N2: the counter is attributed per slot")
    eq(#notices, 1, "N2: the first throw prints exactly one chat line")
    check((notices[1] or ""):find("hud:cs", 1, true) ~= nil, "N2: the notice names the failed slot")
    check(not bHUD.icons[1]:IsShown(), "N2: the failed icon hides, never stale")
    check(bHUD.icons[2]:IsShown(), "N2: the rest of the row still paints")
    for _ = 1, 3 do bHUD.update_display(bST) end
    eq(bST.bar_hook_errors.by_site["hud:cs"], 4, "N2: every throw keeps counting")
    eq(#notices, 1, "N2: repeated throws do not spam chat")
    for _ = 5, 25 do bHUD.update_display(bST) end
    eq(bST.bar_hook_errors.by_site["hud:cs"], 25, "N2: the site reaches the quarantine threshold")
    eq(bST.bar_hook_errors.quarantined["hud:cs"], true, "N2: the site is quarantined for the session")
    check((notices[#notices] or ""):find("quarantined for this session", 1, true) ~= nil,
        "N2: the quarantine is announced, never silent")
    local counted = bST.bar_hook_errors.count
    bHUD.update_display(bST)
    eq(bST.bar_hook_errors.count, counted, "N2: a quarantined slot is not called again")
    eq(bST.bar_hook_errors.by_site["hud:cs"], 25, "N2: a quarantined slot does not keep counting")
    bST.PALADIN.get_hud_state = real
end

--=========================================================================================
-- 21) SoD live crash: FontString:SetText(): Font not set (hud.lua create_icon).
-- The SoD client throws when SetText runs before any SetFont; the stub above is
-- SoD-faithful (SetText without a font errors, SetFont(nil) latches nothing).
-- The fix sets a real font BEFORE the first SetText at creation, then
-- apply_settings re-applies the LSM/db font (the single restyle path). The
-- fallback chain is LSM font -> STANDARD_TEXT_FONT -> the classic client font,
-- pcall-guarded so a missing LSM / throwing Fetch / missing STANDARD never
-- throws out of the HUD build.
--=========================================================================================
do
    -- Strict creation: the fixed build carries a font on every icon, so the
    -- SoD-faithful SetText never throws. A font-stripped create_icon mutant
    -- (no apply_font before SetText) dies here on the first icon.
    local s = build()
    local ok_init, err_init = pcall(s.st.hud.init, s.ST)
    check(ok_init, "SoD font: HUD.init never throws (" .. tostring(err_init) .. ")")
    check(s.st.hud.frame ~= nil, "SoD font: the HUD still builds")
    local all_have_font = true
    for i = 1, #s.st.hud.icons do
        if s.st.hud.icons[i].text:GetFont() == nil then
            all_have_font = false
        end
    end
    check(all_have_font, "SoD font: every icon carries a font after creation")
    local ok_tick, err_tick = pcall(s.st.hud.update_display, s.ST)
    check(ok_tick, "SoD font: the first paint never throws (" .. tostring(err_tick) .. ")")

    -- LSM Fetch nil: the STANDARD fallback carries the row, never throws.
    local n = build({ lsm_font_nil = true })
    local ok_n, err_n = pcall(n.st.hud.init, n.ST)
    check(ok_n, "SoD font: a nil LSM font never throws (" .. tostring(err_n) .. ")")
    local got_n = n.st.hud.icons[1] and n.st.hud.icons[1].text
        and n.st.hud.icons[1].text:GetFont() or nil
    eq(got_n, "Fonts\\FRIZQT__.TTF",
        "SoD font: a nil LSM font falls back to STANDARD_TEXT_FONT")

    -- STANDARD missing: the classic literal carries the row, never throws.
    local m = build({ no_std_font = true })
    local ok_m, err_m = pcall(m.st.hud.init, m.ST)
    check(ok_m, "SoD font: a missing STANDARD_TEXT_FONT never throws (" .. tostring(err_m) .. ")")
    local got_m = m.st.hud.icons[1] and m.st.hud.icons[1].text
        and m.st.hud.icons[1].text:GetFont() or nil
    check(got_m ~= nil,
        "SoD font: a missing STANDARD still leaves a font latched")
    eq(got_m, "Fonts\\FRIZQT__.TTF",
        "SoD font: a missing STANDARD falls back to the classic client font")

    -- Both missing: the literal still carries the row, never throws.
    local b2 = build({ lsm_font_nil = true, no_std_font = true })
    local ok_b2, err_b2 = pcall(b2.st.hud.init, b2.ST)
    check(ok_b2, "SoD font: nil LSM + nil STANDARD never throws (" .. tostring(err_b2) .. ")")
    local got_b2 = b2.st.hud.icons[1] and b2.st.hud.icons[1].text
        and b2.st.hud.icons[1].text:GetFont() or nil
    eq(got_b2, "Fonts\\FRIZQT__.TTF",
        "SoD font: nil LSM + nil STANDARD still latches the literal")

    -- Throwing Fetch: pcall-guarded, falls back, never throws.
    local t = build({ lsm_throw = true })
    local ok_t, err_t = pcall(t.st.hud.init, t.ST)
    check(ok_t, "SoD font: a throwing LSM Fetch never throws (" .. tostring(err_t) .. ")")
    local got_t = t.st.hud.icons[1] and t.st.hud.icons[1].text
        and t.st.hud.icons[1].text:GetFont() or nil
    check(got_t ~= nil,
        "SoD font: a throwing Fetch still leaves a font latched")

    -- Missing LSM lib: type-guarded, falls back, never throws.
    local l = build({ no_lsm = true })
    local ok_l, err_l = pcall(l.st.hud.init, l.ST)
    check(ok_l, "SoD font: a missing LSM lib never throws (" .. tostring(err_l) .. ")")
    local got_l = l.st.hud.icons[1] and l.st.hud.icons[1].text
        and l.st.hud.icons[1].text:GetFont() or nil
    check(got_l ~= nil,
        "SoD font: a missing LSM lib still leaves a font latched")

    -- Single restyle path: creation fonts through apply_font before the first
    -- SetText, and apply_settings re-applies through the same helper.
    local function read(path)
        local f = assert(io.open(ROOT .. path, "r"))
        local text = f:read("*a")
        f:close()
        return text
    end
    local hud_src = read("hud.lua")
    local apos = hud_src:find("apply_font(f.text", 1, true)
    local tpos = hud_src:find('f.text:SetText("")', 1, true)
    check(apos ~= nil and tpos ~= nil and apos < tpos,
        "SoD font: creation fonts through apply_font before the first SetText")
    check(hud_src:find("apply_font(icon.text, db)", 1, true) ~= nil,
        "SoD font: apply_settings re-applies through the same helper")
    local setfont_uses = 0
    local from = 1
    while true do
        local at = hud_src:find("pcall(text.SetFont", from, true)
        if not at then break end
        setfont_uses = setfont_uses + 1
        from = at + 1
    end
    eq(setfont_uses, 2, "SoD font: exactly two guarded SetFont sites, both inside apply_font")
    check(hud_src:find("text:SetFont", 1, true) == nil,
        "SoD font: no unguarded SetFont call survives outside pcall")
end

--=========================================================================================
-- 22) F10: the HUD's per-icon isolation is the shared guard (one implementation)
--=========================================================================================
do
    local function read_file(path)
        local f = io.open(ROOT .. path, "r")
        local text = f and f:read("*a") or nil
        if f then f:close() end
        return text
    end
    local hud_src = read_file("hud.lua")
    check(hud_src ~= nil, "hud.lua is readable")
    check(hud_src:find("st.guard.run", 1, true) ~= nil,
        "the HUD isolates a throwing provider through the shared guard")
    check(hud_src:find("QUARANTINE_THROWS = ", 1, true) == nil,
        "the HUD keeps no second quarantine threshold")
    check(hud_src:find("errors.by_site", 1, true) == nil,
        "the HUD keeps no second counter bookkeeping")
    check(hud_src:find('st.guard.label("hud", "HUD")', 1, true) ~= nil,
        "the HUD wording stays at the call site")
    check(hud_src:find("HUD error in ", 1, true) == nil,
        "the HUD wording lives in the shared module's parameter, not in a second copy")
end

--=========================================================================================
-- NILSWEEP (2026-10-22): a missing class row on the boot entry and on both per-frame
-- entries. No row means no HUD settings: the row is not created / is hidden, never a
-- nil read out of the driver or the class hook. The unguarded code throws in
-- apply_settings/layout_changed, so each leg is red-first.
--=========================================================================================
do
    local nb = build()
    local NHUD, NST = nb.st.hud, nb.ST
    NST.get_class_table = function() return nil end
    local ok, err = pcall(NHUD.init, NST)
    check(ok, "NILSWEEP H1 init tolerates a missing class row (error: " .. tostring(err) .. ")")
    eq(NHUD.frame, nil, "NILSWEEP H1 no HUD frame is created without a class row")
end

do
    -- The main sandbox already has the HUD built: prove the two per-frame entries
    -- stop cleanly and hide the live row.
    local saved = ST.get_class_table
    ST.get_class_table = function() return nil end
    HUD.frame:Show()
    local ok, err = pcall(HUD.on_update, ST, 0.2)
    check(ok, "NILSWEEP H2 on_update tolerates a missing class row (error: " .. tostring(err) .. ")")
    eq(HUD.frame:IsShown(), false, "NILSWEEP H2 on_update hides the row without a class row")
    HUD.frame:Show()
    local h3ok, h3err = pcall(HUD.on_bar_update, ST, "mainhand")
    check(h3ok, "NILSWEEP H3 on_bar_update tolerates a missing class row (error: " .. tostring(h3err) .. ")")
    eq(HUD.frame:IsShown(), true, "NILSWEEP H3 on_bar_update leaves the row alone (no layout pass)")
    ST.get_class_table = saved
end


--=========================================================================================
-- SEC-13 (2026-11-08, team swedge-forever-hud t3): Forever secret-safe cooldown/GCD.
--
-- While a WoW Forever client hides cooldown timing (combat, encounter, challenge mode, PvP)
-- C_Spell.GetSpellCooldown returns secret fields and the provider flags the slot
-- `restricted`. T1 (bench/forever_hud_api_2026-11-08.md §4-§7) proves the sanctioned
-- readable source is the opaque LuaDurationObject from C_Spell.GetSpellCooldownDuration,
-- fed to CooldownFrame:SetCooldownFromDurationObject and a C_DurationUtil text binding - the
-- addon must never read a number out of it. These legs pin the whole path, the GCD case,
-- the untouched non-Forever numeric path, the missing-API faces and the cache hygiene.
--=========================================================================================

-- A duration object whose every numeric getter RAISES: the client owns the values, so any
-- read the addon performs fails this suite loudly instead of passing silently.
local function duration_object_stub(has_secret)
    local object = { has_secret_values = has_secret }
    function object:HasSecretValues() return self.has_secret_values end
    function object:GetRemainingDuration() error("the addon read a duration object value") end
    function object:GetTotalDuration() error("the addon read a duration object value") end
    function object:GetStartTime() error("the addon read a duration object value") end
    function object:IsZero() error("the addon read a duration object value") end
    function object:IsActive() error("the addon read a duration object value") end
    return object
end

local function lib_fire_count(event)
    local n = 0
    for i = 1, #lib_fired do
        if lib_fired[i].event == event then
            n = n + 1
        end
    end
    return n
end

--=========================================================================================
-- 23) Forever restricted ability cooldown: the native duration-object pass-through
--=========================================================================================
do
    local b = build({ c_spell = true, c_secrets = true, duration_surface = true })
    b.st.family = "FOREVER"
    local BH, BST = b.st.hud, b.ST
    BH.init(BST)
    check(BH.frame ~= nil, "forever object: the HUD builds")
    local icon = BH.icons[1]
    eq(icon.slot.spell, 35395, "forever object: icon 1 is the paladin Crusader Strike slot")
    clock = 100

    local object = duration_object_stub(true)
    duration_object_fixture = object
    cooldown_on_gcd, cooldown_active = false, true

    -- (a) restricted ability cooldown on a Forever client.
    local state = { restricted = true }
    local ok = pcall(BH.paint, BST, icon, state, clock)
    check(ok, "forever object: painting a restricted state does not throw")
    eq(duration_object_reads, 1, "forever object: the duration object is acquired once")
    eq(duration_object_token, 35395, "forever object: the slot's own spell is queried")
    eq(duration_object_ignore_gcd, false,
        "forever object: ignoreGCD=false (the GCD rides the same object)")
    eq(cooldown_sink_calls, 1, "forever object: the native swipe sink is used")
    eq(cooldown_sink_object, object, "forever object: the opaque handle reaches the sink")
    eq(cooldown_sink_clear, true, "forever object: clearIfZero=true clears an ended cooldown")
    eq(icon.cd_object, object, "forever object: the icon keeps the handle, never a number")
    eq(icon.cooldown.cooldown_sets, nil,
        "forever object: no numeric SetCooldown is fabricated from the unknown read")
    eq(icon.cooldown.shown, true, "forever object: the native swipe is shown")
    eq(icon.texture.desaturated, true, "forever object: an active cooldown greys the icon")
    -- The native text binding owns a DEDICATED string: the fixture binding writes it,
    -- the HUD never formats or reads the object's value, and the custom string stays
    -- untainted (it never receives the client's secret Text aspect).
    check(icon.text_binding ~= nil, "forever object: the native text binding is created")
    check(icon.native_text ~= nil, "forever object: the dedicated native string exists")
    check(binding_instance ~= nil and binding_instance.font_string == icon.native_text,
        "forever object: the binding targets the dedicated native string")
    eq(binding_set_duration_calls, 1, "forever object: the binding is fed the opaque object")
    check(binding_instance ~= nil and binding_instance.enabled == true,
        "forever object: the binding is enabled")
    eq(icon.native_text.text, "4", "forever object: the client writes the unitless countdown")
    eq(icon.native_text.hidden, false, "forever object: the native string is shown")
    check(icon.native_text.secret_text_aspect == true,
        "forever object: the client aspect is attached to the native string")
    check(icon.text.secret_text_aspect ~= true,
        "forever object: the custom string never receives the secret Text aspect")
    eq(icon.text_hidden, true, "forever object: the custom string is hidden")
    check(binding_instance ~= nil and binding_instance.curve_property == 0,
        "forever object: the warn colour curve evaluates from the remaining duration")
    check(formatter_instance ~= nil, "forever object: the native number formatter is configured")
    check(formatter_instance ~= nil and formatter_instance.calls.AddBreakpoint == true,
        "forever object: the integer rule is added to the formatter")
    check(formatter_instance ~= nil and formatter_instance.breakpoint.step == 1,
        "forever object: the rule steps to whole seconds")
    check(formatter_instance ~= nil and formatter_instance.breakpoint.rounding == 2,
        "forever object: the rule truncates down")
    check(formatter_instance ~= nil and formatter_instance.breakpoint.format == "%.0f",
        "forever object: the rule formats an integer")
    check(binding_instance ~= nil and binding_instance.formatter == formatter_instance,
        "forever object: the binding is fed the integer numeric formatter")

    -- Every restricted tick re-acquires the handle so the native frame always tracks the
    -- live cooldown (the object is opaque; its values are never inspected).
    local ok_next = pcall(BH.paint, BST, icon, state, clock)
    check(ok_next, "forever object: a second restricted tick does not throw")
    eq(duration_object_reads, 2, "forever object: each restricted tick re-acquires the handle")
    eq(cooldown_sink_calls, 2, "forever object: the sink is re-fed with the fresh object")

    -- (b) Forever plain cooldown: the existing numeric path and exact visuals are unchanged.
    duration_object_reads, cooldown_sink_calls = 0, 0
    local plain = { remaining = 5, duration = 10, start = 95, text_remaining = 5, desaturate = true }
    BH.paint(BST, icon, plain, clock)
    eq(duration_object_reads, 0, "forever plain: no duration object is touched")
    eq(cooldown_sink_calls, 0, "forever plain: the native sink is not used")
    eq(icon.cooldown.cooldown_sets, 1, "forever plain: the numeric SetCooldown path runs")
    eq(icon.cooldown.cooldown_start, 95, "forever plain: the numeric start is exact")
    eq(icon.cooldown.cooldown_duration, 10, "forever plain: the numeric duration is exact")
    eq(icon.text.text, "5", "forever plain: the custom text face is unchanged")
    check(icon.text.secret_text_aspect ~= true,
        "forever plain: the custom string stayed untainted through the object path")
    eq(icon.texture.desaturated, true, "forever plain: the provider's desaturate is unchanged")
    check(binding_instance ~= nil and binding_instance.enabled == false,
        "forever plain: the native binding is released when the numeric path owns the text")
    check(binding_disable_calls >= 1, "forever plain: the binding is disabled, not left running")

    -- (c) Forever GCD: the per-spell object carries the global cooldown (ignoreGCD=false)
    -- and the plain NeverSecret isOnGCD suppresses the countdown text (the 2 s rule).
    duration_object_reads, cooldown_sink_calls, binding_set_duration_calls = 0, 0, 0
    local gcd_object = duration_object_stub(true)
    duration_object_fixture = gcd_object
    cooldown_on_gcd, cooldown_active = true, true
    BH.paint(BST, icon, { restricted = true }, clock + 0.1)
    eq(duration_object_reads, 1, "forever GCD: the object is acquired")
    eq(duration_object_ignore_gcd, false, "forever GCD: ignoreGCD=false carries the GCD")
    eq(cooldown_sink_calls, 1, "forever GCD: the native swipe is painted on the icon")
    eq(cooldown_sink_object, gcd_object, "forever GCD: the GCD object reaches the sink")
    eq(binding_set_duration_calls, 0, "forever GCD: no countdown text is set for the GCD")
    eq(icon.text_hidden, true, "forever GCD: the 2 s GCD text rule holds (no text)")
    eq(icon.texture.desaturated, true, "forever GCD: the icon is greyed like a cooldown")

    -- (d) GCD end / cooldown end: the same object sink clears the swipe through
    -- clearIfZero, and the plain state stops the grey - the end observation is exact
    -- without ever reading the opaque value.
    cooldown_on_gcd, cooldown_active = false, false
    BH.paint(BST, icon, { restricted = true }, clock + 0.2)
    eq(cooldown_sink_calls, 2, "forever GCD end: the sink is re-fed (clearIfZero clears)")
    eq(cooldown_sink_clear, true, "forever GCD end: clearIfZero stays the contract")
    eq(icon.texture.desaturated, false,
        "forever GCD end: the object's zero state is ready, not the unknown grey")

    -- (c2) Provider-supplied LGC GCD handle: a ready slot shows the GCD without a
    -- per-slot re-query. The handle is opaque; the sink and text rule are identical.
    duration_object_reads, cooldown_sink_calls = 0, 0
    local supplied_gcd = duration_object_stub(true)
    duration_object_fixture = supplied_gcd
    cooldown_on_gcd, cooldown_active = true, true
    BH.paint(BST, icon, { cooldown_object = supplied_gcd, on_gcd = true }, clock + 0.3)
    eq(duration_object_reads, 0, "provider GCD: no per-slot re-query")
    eq(cooldown_sink_calls, 1, "provider GCD: the supplied handle reaches the sink")
    eq(cooldown_sink_object, supplied_gcd, "provider GCD: the exact handle reaches the sink")
    eq(icon.text_hidden, true, "provider GCD: the 2 s text rule holds")
    eq(icon.texture.desaturated, true, "provider GCD: the icon is greyed")

    -- (d2) The client's own secrecy predicate overrides a numeric provider face: when the
    -- client says this spell's cooldown is secret right now, the object path is the only
    -- trusted face (a checkable plain answer, never a secret).
    duration_object_reads, cooldown_sink_calls = 0, 0
    cooldown_secrecy_answer = true
    BH.paint(BST, icon, { remaining = 5, duration = 10, start = 95, text_remaining = 5 },
        clock + 0.25)
    eq(duration_object_reads, 1,
        "forever secrecy: the client predicate forces the duration-object path")
    eq(cooldown_sink_calls, 1, "forever secrecy: the native swipe wins over the numeric face")

    -- (d3) A recorder face (2.3.3, Summon Hawk guardian clock) is addon-tracked timing:
    -- the client's secrecy predicate for the shared ability cooldown must NOT repaint it.
    -- Same true secrecy answer as (d2), but the state carries recorder = true.
    duration_object_reads, cooldown_sink_calls = 0, 0
    local recorder_state = { remaining = 8, duration = 18, start = 92, text_remaining = 8, recorder = true }
    BH.paint(BST, icon, recorder_state, clock + 0.26)
    eq(duration_object_reads, 0, "recorder face: the secrecy predicate is not consulted")
    eq(cooldown_sink_calls, 0, "recorder face: the native object sink is not used")
    eq(icon.cooldown.cooldown_duration, 18, "recorder face: the guardian swipe paints numerically")
    -- Control: the same state without the marker still takes the object path.
    duration_object_reads, cooldown_sink_calls = 0, 0
    BH.paint(BST, icon, { remaining = 8, duration = 18, start = 92, text_remaining = 8 }, clock + 0.27)
    eq(duration_object_reads, 1, "recorder control: without the marker the predicate still forces the object path")
    cooldown_secrecy_answer = nil

    -- (e) A poison-tripwire: a provider state carrying a SECRET numeric field must take the
    -- same object path (never a comparison), and the object's getters still stay unread.
    duration_object_reads, cooldown_sink_calls = 0, 0
    local secret_state = { remaining = secret(980001), duration = secret(980002), start = secret(980003) }
    local ok_third = pcall(BH.paint, BST, icon, secret_state, clock + 0.3)
    check(ok_third, "forever object: a secret-carrying state does not throw")
    eq(duration_object_reads, 1, "forever object: the secret-carrying state takes the object path")
    eq(cooldown_sink_calls, 1, "forever object: the real swipe is painted, not a fabricated ready")
end

--=========================================================================================
-- 24) Non-Forever clients: zero duration-object calls, exact numeric sequence preserved
--=========================================================================================
do
    local b = build({ c_spell = true, c_secrets = true, duration_surface = true })
    eq(b.st.family, "TBC", "non-forever: the sandbox runs the TBC family")
    local NH, NST = b.st.hud, b.ST
    NH.init(NST)
    local icon = NH.icons[1]
    clock = 300
    duration_object_fixture = duration_object_stub(true)

    -- A hostile restricted state (this client has no secret regime): the documented grey
    -- unknown face, never the Forever object path.
    local ok = pcall(NH.paint, NST, icon, { restricted = true }, clock)
    check(ok, "non-forever: a restricted state never throws")
    eq(duration_object_reads, 0, "non-forever: the duration-object API is never called")
    eq(cooldown_sink_calls, 0, "non-forever: the native duration-object sink is never used")
    eq(binding_set_duration_calls, 0, "non-forever: no native binding is ever fed")
    eq(icon.texture.desaturated, true, "non-forever: the grey unknown face holds")

    -- The readable cooldown keeps the exact old sequence, including set-once.
    local state = { remaining = 5, duration = 10, start = 295, text_remaining = 5, desaturate = true }
    NH.paint(NST, icon, state, clock)
    eq(icon.cooldown.cooldown_sets, 1, "non-forever: one numeric SetCooldown on appearance")
    eq(icon.cooldown.cooldown_start, 295, "non-forever: the numeric start is exact")
    eq(icon.cooldown.cooldown_duration, 10, "non-forever: the numeric duration is exact")
    eq(icon.text.text, "5", "non-forever: the custom text is exact")
    NH.paint(NST, icon, { remaining = 4.95, duration = 10, start = 295, text_remaining = 4.95,
        desaturate = true }, clock + 0.05)
    eq(icon.cooldown.cooldown_sets, 1, "non-forever: set-once is preserved across ticks")
    eq(duration_object_reads, 0, "non-forever: still zero duration-object calls")
end

--=========================================================================================
-- 25) Missing-API Forever faces: silent fallback, no throw, no fabricated numbers
--=========================================================================================
do
    -- Forever without C_Spell at all: the provider's restricted flag keeps the grey face.
    local b = build({ duration_surface = true })
    b.st.family = "FOREVER"
    local BH, BST = b.st.hud, b.ST
    BH.init(BST)
    local icon = BH.icons[1]
    local ok = pcall(BH.paint, BST, icon, { restricted = true }, 400)
    check(ok, "missing API: a Forever client without C_Spell never throws")
    eq(duration_object_reads, 0, "missing API: the absent reader is never called")
    eq(cooldown_sink_calls, 0, "missing API: the native sink is never reached")
    eq(icon.texture.desaturated, true, "missing API: the documented grey unknown face holds")
    eq(icon.text_hidden, true, "missing API: no text is fabricated")
    check(icon.text_binding == nil, "missing API: no text binding is built without an object")

    -- Forever with the object surface but without the native text surface: the swipe is
    -- still real; the text is simply absent (never a fabricated countdown).
    local sb = build({ c_spell = true })
    sb.st.family = "FOREVER"
    local SH, SST = sb.st.hud, sb.ST
    SH.init(SST)
    local sicon = SH.icons[1]
    duration_object_fixture = duration_object_stub(true)
    cooldown_on_gcd, cooldown_active = false, true
    local ok_next = pcall(SH.paint, SST, sicon, { restricted = true }, 500)
    check(ok_next, "missing text surface: painting does not throw")
    eq(cooldown_sink_calls, 1, "missing text surface: the native swipe is still painted")
    eq(sicon.text_hidden, true, "missing text surface: the text stays hidden (no fabrication)")
    check(sicon.text_binding == nil, "missing text surface: no binding is latched")

    -- Forever with the object reader throwing: the grey face, no propagated error.
    local tb = build({ c_spell = true, duration_surface = true })
    tb.st.family = "FOREVER"
    local TH, TST = tb.st.hud, tb.ST
    TH.init(TST)
    local ticon = TH.icons[1]
    duration_object_throws = true
    local ok_third = pcall(TH.paint, TST, ticon, { restricted = true }, 600)
    check(ok_third, "throwing reader: painting does not throw")
    eq(cooldown_sink_calls, 0, "throwing reader: the sink is never reached")
    eq(ticon.texture.desaturated, true, "throwing reader: the grey unknown face holds")

    -- Forever with a throwing isOnGCD read: the state fields decline, the object still
    -- paints (unknown GCD state -> no text suppression, the native text is the truth).
    local pb = build({ c_spell = true, duration_surface = true })
    pb.st.family = "FOREVER"
    local PH, PST = pb.st.hud, pb.ST
    PH.init(PST)
    local picon = PH.icons[1]
    duration_object_throws = false
    duration_object_fixture = duration_object_stub(true)
    cooldown_state_throws = true
    local ok_fourth = pcall(PH.paint, PST, picon, { restricted = true }, 700)
    check(ok_fourth, "throwing state: painting does not throw")
    eq(cooldown_sink_calls, 1, "throwing state: the real swipe is still painted")
end

--=========================================================================================
-- 26) Cache hygiene: no secret in known_names / known_cache / trinkets / a state hand-off
--=========================================================================================
do
    -- known_names: a secret spell id may not become a cache key, a secret name may not
    -- become a cached value. The fixture's GetSpellInfo answers for both ids, so the
    -- pre-guard tree WOULD cache them (this is the red-first bite).
    local spells = {
        [950001] = { name = "Secret Key Spell", icon = "icon_sk" },
        [950002] = { name = "Secret Name", icon = "icon_sv" },
    }
    local b = build({ spells = spells })
    -- Flagged AFTER build(): each sandbox build resets the SECRETS registry, so a
    -- sentinel created in the build arguments would be a plain value again.
    spells[950002].name = secret("Secret Name")
    local secret_spell = secret(950001)
    local BH = b.st.hud
    BH.invalidate_known_cache()
    local key_slot = { key = "sk", kind = "spell", spell = secret_spell }
    eq(BH.spell_known_allows(key_slot), true,
        "known_names: a secret spell id stays fail-visible")
    eq(BH.known_names[950001], nil,
        "known_names: a secret spell id is never a cache key")
    local value_slot = { key = "sv", kind = "spell", spell = 950002 }
    eq(BH.spell_known_allows(value_slot), true,
        "known_names: a secret name keeps the fail-visible face")
    eq(BH.known_names[950002], nil,
        "known_names: a secret spell name is never a cached value")

    -- known_cache: a poisoned entry that a later tick WOULD consume (a plain TTL time and
    -- a secret value) must be dropped and recomputed - a cached entry is proven plain
    -- before it is read, never trusted because an earlier tick wrote it.
    local slot = { key = "poisoned", kind = "spell", spell = 35395 }
    BH.invalidate_known_cache()
    BH.known_cache[slot] = { at = clock, value = secret(950011) }
    local ok = pcall(BH.spell_known_allows, slot)
    check(ok, "known_cache: a poisoned entry is never consumed unchecked")
    local answer = BH.spell_known_allows(slot)
    eq(b.st.api.is_secret(answer), false,
        "known_cache: a secret cached value is never returned to the tick")
    local entry = BH.known_cache[slot]
    check(type(entry) == "table", "known_cache: the entry is rewritten after the poison")
    eq(b.st.api.is_secret(entry.at), false, "known_cache: the rewritten time is plain")
    eq(b.st.api.is_secret(entry.value), false, "known_cache: the rewritten value is plain")
    eq(type(entry.value), "boolean", "known_cache: the rewritten value is a plain boolean")

    -- A poisoned entry whose TIME is secret never reaches the TTL comparison either.
    BH.invalidate_known_cache()
    BH.known_cache[slot] = { at = secret(950012), value = false }
    local ok_next = pcall(BH.spell_known_allows, slot)
    check(ok_next, "known_cache: a secret time is never compared")
    entry = BH.known_cache[slot]
    eq(b.st.api.is_secret(entry.at), false, "known_cache: the time is rewritten plain")

    -- Trinkets: a poisoned tracker record is dropped before any field is compared, and
    -- the record is re-read from the client's (plain) wrappers.
    local tb = build()
    local TH, TST = tb.st.hud, tb.ST
    TH.init(TST)
    clock = 800
    local t = TH.trinkets[13]
    t.item = secret(950020)
    t.proc_expires = secret(950021)
    t.proc_duration = secret(950022)
    t.icd_expires = secret(950023)
    local tslot = nil
    for i = 1, #TST.PALADIN.HUD_SLOTS do
        if TST.PALADIN.HUD_SLOTS[i].key == "trinket1" then
            tslot = TST.PALADIN.HUD_SLOTS[i]
        end
    end
    local ok_third = pcall(TH.trinket_state, TST, tslot, clock)
    check(ok_third, "trinkets: a poisoned tracker record is never compared")
    eq(tb.st.api.is_secret(t.item), false, "trinkets: the poisoned item id is dropped")
    eq(tb.st.api.is_secret(t.proc_expires), false, "trinkets: the poisoned proc stamp is dropped")
    eq(tb.st.api.is_secret(t.icd_expires), false, "trinkets: the poisoned ICD stamp is dropped")

    -- The SEC-10 tri-state is unchanged by the new guards: a restricted on-use read keeps
    -- the slot visible as the unknown face; a readable passive still hides it.
    local rb = build()
    local RH, RST = rb.st.hud, rb.ST
    RH.init(RST)
    item_ids[13] = 99999
    item_textures[13] = "tex_use"
    item_cooldowns[13] = { restricted = true }
    aura_list = {}
    RH.read_trinket(13)
    eq(RH.trinket_usable(RH.trinkets[13], 13), nil,
        "trinket tri-state: a restricted read is unknown (nil), not passive")
    eq(RH.icon_should_show(RST, RH.icons[5], false), true,
        "trinket tri-state: a restricted on-use trinket keeps its slot")
    local state = RH.trinket_state(RST, tslot, clock)
    eq(state.restricted, true, "trinket tri-state: the unknown face is flagged")
    eq(state.remaining, nil, "trinket tri-state: no fabricated countdown")
    item_cooldowns[13] = nil
    item_ids[13] = 77777
    item_textures[13] = "tex_stat"
    RH.read_trinket(13)
    eq(RH.trinket_usable(RH.trinkets[13], 13), false,
        "trinket tri-state: a readable passive is still not usable")
    eq(RH.icon_should_show(RST, RH.icons[5], false), false,
        "trinket tri-state: a readable passive still hides")
end

--=========================================================================================
-- 27) Poisoned provider state is rejected at the paint boundary (boolean fields too)
--=========================================================================================
do
    local b = build()
    b.st.family = "FOREVER"
    local BH, BST = b.st.hud, b.ST
    BH.init(BST)
    local icon = BH.icons[1]
    clock = 900

    -- A secret boolean cue must land on the unknown/no-cue face, never reach `== false`
    -- (a comparison on a secret raises). The numeric timing stays plain here.
    local state = {
        remaining = 5, duration = 10, start = 895, text_remaining = 5,
        usable = secret(990001), in_range = secret(990002), glow = secret(990003),
        desaturate = secret(990004),
    }
    local ok = pcall(BH.paint, BST, icon, state, clock)
    check(ok, "poisoned state: secret boolean cues never reach a comparison")
    check(icon.tint[1] == 1 and icon.tint[2] == 1 and icon.tint[3] == 1,
        "poisoned state: no mana/range tint is invented")
    eq(icon.glowing, false, "poisoned state: no glow is invented")
    eq(icon.cooldown.cooldown_sets, 1, "poisoned state: the plain numeric swipe still paints")

    -- A secret `hidden` cannot be branched on: the module's degrade is to draw nothing.
    local hidden_state = { hidden = secret(990005), remaining = 1, duration = 5, start = 899 }
    local ok_next = pcall(BH.paint, BST, icon, hidden_state, clock)
    check(ok_next, "poisoned state: a secret hidden never reaches a branch")

    -- A secret `texture` may not be handed to SetTexture.
    local tex_state = { remaining = 1, duration = 5, start = 899, texture = secret("SECRET_TEX") }
    local ok_third = pcall(BH.paint, BST, icon, tex_state, clock)
    check(ok_third, "poisoned state: a secret texture is never handed to SetTexture")
    check(icon.texture.texture ~= "SECRET_TEX", "poisoned state: the default texture is kept")

    -- The full per-frame path (update_display) normalises a poisoned provider state before
    -- any branch: the provider is the Forever guide stub here, and the tick must not throw.
    local nb = build({ c_spell = true, duration_surface = true })
    nb.st.family = "FOREVER"
    local NH, NST = nb.st.hud, nb.ST
    NH.init(NST)
    nb.st.forever_guide = {
        get_hud_state = function()
            return {
                remaining = secret(990010), duration = secret(990011), start = secret(990012),
                restricted = secret(990013), usable = secret(990014), glow = secret(990015),
            }
        end,
    }
    duration_object_fixture = duration_object_stub(true)
    cooldown_on_gcd, cooldown_active = false, false
    local ok_fourth = pcall(NH.update_display, NST)
    check(ok_fourth, "poisoned provider: the per-frame tick normalises the state and does not throw")
    -- The two empty trinket slots hide, so the twelve ability slots paint; every one of
    -- them takes the object path instead of branching on a secret.
    eq(duration_object_reads, #NH.icons - 2,
        "poisoned provider: every painted ability slot takes the object path")
end

--=========================================================================================
-- 28) LibGlobalCooldown on Forever: the object channel and the restricted cache rule
--=========================================================================================
do
    local b = build({ project = 18, lib_gcd = true, c_spell = true })
    local lib = b.env.LibStub.NewLibrary(nil, "LibGlobalCooldown")
    check(type(lib) == "table" and type(lib.poll_gcd) == "function",
        "LGC forever: the real library loads over the Forever sandbox")
    clock = 100

    -- Control: a readable numeric GCD still arms the numeric lock exactly as before.
    cooldowns[61304] = { start = 100, duration = 1.5, enable = 1 }
    lib:poll_gcd()
    eq(lib.gcd_duration, 1.5, "LGC control: the readable GCD locks the numeric duration")
    eq(lib.gcd_object, nil, "LGC control: no object channel on a readable client")
    check(lib_fire_count("GCD_STARTED") == 1, "LGC control: GCD_STARTED fires as before")

    -- Restricted: the plain NeverSecret state carries the GCD; the object is stored and
    -- announced, and NO number is derived from it.
    lib.gcd_duration, lib.gcd_started, lib.gcd_expires = nil, nil, nil
    lib_fired = {}
    cooldowns[61304] = { start = secret(970001), duration = secret(970002), enable = 1 }
    cooldown_on_gcd, cooldown_active = true, true
    local object = duration_object_stub(true)
    duration_object_fixture = object
    lib:poll_gcd()
    eq(lib.gcd_object, object, "LGC forever: the opaque GCD object is stored")
    eq(lib.gcd_on_gcd, true, "LGC forever: the plain isOnGCD field is stored")
    eq(lib.gcd_duration, nil, "LGC forever: no numeric duration is derived from the object")
    eq(lib.gcd_expires, nil, "LGC forever: no expiry is computed from the object")
    eq(duration_object_token, 61304, "LGC forever: the Forever GCD probe spell is queried")
    eq(duration_object_ignore_gcd, false, "LGC forever: ignoreGCD=false carries the GCD")
    check(lib_fire_count("GCD_OBJECT_STARTED") == 1,
        "LGC forever: GCD_OBJECT_STARTED fires with the handle")
    local started_event
    for i = 1, #lib_fired do
        if lib_fired[i].event == "GCD_OBJECT_STARTED" then
            started_event = lib_fired[i]
        end
    end
    check(started_event ~= nil and started_event.args[1] == object,
        "LGC forever: the event carries the opaque handle")
    check(started_event ~= nil and started_event.args[2] == true,
        "LGC forever: the event carries the plain on-GCD flag")

    -- A second poll while carrying with a DIFFERENT handle re-announces the start
    -- (chained-GCD rule, 2026-12-12): consumers store their copy only from this
    -- event, so a silent refresh strands main/bars on the expired previous object
    -- when the intervening clear poll was coalesced away.
    local refreshed = duration_object_stub(true)
    duration_object_fixture = refreshed
    lib:poll_gcd()
    eq(lib.gcd_object, refreshed, "LGC forever: the handle is refreshed while carrying")
    check(lib_fire_count("GCD_OBJECT_STARTED") == 2,
        "LGC forever: an identity-changed handle re-announces GCD_OBJECT_STARTED")
    eq(lib.gcd_diag.replaced, 1, "LGC diag: the identity swap is counted once")

    -- A poll answering the SAME handle does not re-announce: one start per GCD.
    lib:poll_gcd()
    check(lib_fire_count("GCD_OBJECT_STARTED") == 2,
        "LGC forever: the same handle does not re-announce")
    eq(lib.gcd_diag.replaced, 1, "LGC diag: a same-handle poll is not a replacement")

    -- GCD diag counters (pass 2): the poll path counts Forever polls, running-state
    -- polls and stores; diag.lua's gcd line only reads these.
    check(type(lib.gcd_diag) == "table", "LGC diag: the counter table exists")
    eq(lib.gcd_diag.stored, 3, "LGC diag: all three carrying polls stored a handle")
    eq(lib.gcd_diag.on_gcd_true, 3, "LGC diag: all three carrying polls saw the running state")
    eq(lib.gcd_diag.forever_polls, 4, "LGC diag: control + carrying polls entered the Forever branch")

    -- The client says the GCD ended: the channel clears and the over event fires once.
    cooldown_on_gcd, cooldown_active = false, false
    lib:poll_gcd()
    eq(lib.gcd_object, nil, "LGC forever: the ended GCD clears the stored handle")
    eq(lib.gcd_on_gcd, nil, "LGC forever: the on-GCD flag clears with it")
    check(lib_fire_count("GCD_OBJECT_OVER") == 1, "LGC forever: GCD_OBJECT_OVER fires once")
    lib:poll_gcd()
    check(lib_fire_count("GCD_OBJECT_OVER") == 1,
        "LGC forever: a repeated idle poll does not re-fire the over event")
    eq(lib.gcd_diag.cleared, 1, "LGC diag: the ended GCD clears exactly once")
    eq(lib.gcd_diag.forever_polls, 6, "LGC diag: ended + idle polls are counted")

    -- Running state but the duration call answers nil: counted, nothing stored.
    cooldown_on_gcd, cooldown_active = true, true
    duration_object_fixture = nil
    local nil0, on0 = lib.gcd_diag.object_nil, lib.gcd_diag.on_gcd_true
    lib:poll_gcd()
    eq(lib.gcd_diag.object_nil, nil0 + 1, "LGC diag: a nil duration answer is counted")
    eq(lib.gcd_diag.on_gcd_true, on0 + 1, "LGC diag: the running state is counted before the nil answer")
    eq(lib.gcd_object, nil, "LGC diag: a nil duration answer stores nothing")

    -- A restricted numeric read with no object surface: the timing cache is never fed a
    -- partial number from the degraded idle shape.
    local rb = build({ project = 18, lib_gcd = true })
    local rlib = rb.env.LibStub.NewLibrary(nil, "LibGlobalCooldown")
    clock = 200
    cooldowns[61304] = { start = secret(970003), duration = secret(970004), enable = 1 }
    rlib.gcd_duration, rlib.gcd_started, rlib.gcd_expires = nil, 195, 196.5
    rlib.gcd_object, rlib.gcd_on_gcd = {}, true
    lib_fired = {}
    local ok = pcall(rlib.poll_gcd, rlib)
    check(ok, "LGC restricted: polling a hidden read does not throw")
    eq(rlib.gcd_duration, nil, "LGC restricted: no partial numeric duration is stored")
    check(rlib.gcd_started == 195 and rlib.gcd_expires == 196.5,
        "LGC restricted: the timing fields are left untouched, never overwritten with zeros")
    eq(rlib.gcd_object, nil, "LGC restricted: a stale object channel is cleared")
    eq(rlib.gcd_on_gcd, nil, "LGC restricted: the stale on-GCD flag is cleared")
    eq(lib_fire_count("GCD_STARTED"), 0, "LGC restricted: no numeric GCD_STARTED is invented")
end

-- Spec-resolved Forever creation (v2.2.8): HUD.create on FOREVER resolves the
-- player's spec through the guide's resolvers and passes it to get_hud_slots,
-- so the built row is that spec's evaluator vocabulary (trinkets included),
-- not the spec-blind union. This sandbox never loads forever_guide.lua (the
-- hunter-Forever census above pins the classic path), so the wiring is pinned
-- at the source; the filtering itself is pinned in forever_guide_state §17.
do
    local f = assert(io.open(ROOT .. "hud.lua", "r"))
    local hud_src = f:read("*a")
    f:close()
    check(hud_src:find("resolve_hud_spec(self.player_class)", 1, true) ~= nil,
        "hud create: Forever spec resolves at creation via the guide resolvers")
    check(hud_src:find("get_hud_slots(self.player_class, hud_spec)", 1, true) ~= nil,
        "hud create: the resolved spec is passed to get_hud_slots")
end

-- R2 (2026-12-13): HUD.create stores the resolved Forever spec on the module
-- (HUD.created_spec) so diag's hud line renders the real creation spec instead of
-- a permanent "?"; classic creation never sets it.
do
    local b = build({ project = 18 })
    local FH, FST, fst = b.st.hud, b.ST, b.st
    local slot = FST.PALADIN.HUD_SLOTS[1]
    local seen_spec = "unset"
    fst.family = "FOREVER"
    fst.forever_guide = {
        resolve_hud_spec = function() return "ret_pinned_spec" end,
        get_hud_slots = function(_, spec)
            seen_spec = spec
            return { slot }
        end,
        get_hud_state = function() return {} end,
    }
    check(FH.init(FST) == true or FH.icons ~= nil, "R2: the Forever HUD builds over the stub guide")
    eq(seen_spec, "ret_pinned_spec", "R2: get_hud_slots receives the resolved spec")
    eq(FH.created_spec, "ret_pinned_spec",
        "R2: HUD.create stores the resolved spec on HUD.created_spec (diag producer)")

    local c = build({})
    local CH, CST = c.st.hud, c.ST
    CH.init(CST)
    eq(CH.created_spec, nil, "R2: classic creation never stores a spec (diag renders ? honestly)")
end

if failures == 0 then
    print("PASS  hud_state.lua (" .. tostring(checks) .. " checks)")
else
    print("FAIL  hud_state.lua: " .. tostring(failures) .. " of " .. tostring(checks) .. " checks failed")
    os.exit(1)
end
