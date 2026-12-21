-- tests/aura_icons_state.lua: offline verification of aura_icons.lua, the WoW
-- Forever-only per-class buff/debuff aura icon row above the top swing bars, plus its
-- options/defaults/TOC wiring.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/aura_icons_state.lua  (any cwd works; ROOT follows arg[0]).
--
-- WHAT IS PINNED HERE (each check is a statement about the real module code, loaded in
-- an instrumented frame sandbox - nothing is re-implemented in the test):
--   1. load-time gate: the module answers false on ERA/TBC/WRATH/CATA/MISTS/RETAIL and
--      on any Forever client missing the aura-container surface, with ZERO frames,
--      events, AuraContainer attempts and aura reads;
--   2. Forever happy path: exactly one driver, three native AuraContainer frames, one
--      AddAuraGroup each with the exact filter/unit/group key/layout/sort/maxDuration;
--      a second init is a no-op;
--   3. per-class includeSpellIDs: the exact id SET (independent tables below), the
--      shared/racial merge at container creation only, no cross-class leak, no
--      27019, no stance id, class arrays unmodified (purity);
--   4. own-caster debuff filter is "HARMFUL|PLAYER";
--   5. native-only: no aura-data read ever (unit-aura globals are booby-trapped);
--      the secrecy predicate only feeds diagnostics and can never change behaviour;
--   6. placement: topmost VISIBLE bar from plain geometry only, hide fallback, lazy
--      hands, re-anchor on move, size/spacing/grow pushes, no container geometry read,
--      secret geometry skipped without a throw;
--   7. throttled maintenance (0.15 s), forced pass on PLAYER_ENTERING_WORLD;
--   8. combat deferral (no AuraContainer in lockdown, retried and succeeds) and a
--      failed container/group creation retried without a latch;
--   9. options: nil follows the shipped default, == false hides, frames survive, the
--      reserved debuff band collapses; option_tables widgets are hidden on every
--      non-Forever family and wired to apply_settings;
--  10. config_presets defaults match the module's runtime defaults (one source);
--  11. single-TOC registration of the module + the suite registry line;
--  12. entry animation (2.2.8 Study B i1): probe-gated native registration on
--      the icon child, animate_ui reduced-motion gate, re-style idempotence,
--      silent no-ops on probeless/raising surfaces (section 15);
--  13. expiry indicators (2.2.8, bench/audit228_auraglow_2026-12-13 ranked
--      #1/#2): SetDurationText nested textColor={curve,property} shape,
--      class-colour low-time curve points (red fallback), probe-gated
--      pandemic glow regions (class tint, idempotent, opt-out key,
--      animate_ui-independent static region) (section 16);
--  14. long-buff row (2.2.8, bench/buildout228_flasks_2026-12-13.md): separate
--      flask/elixir container, 7200 s cap vs the 181 s short-row cap, the
--      strict->/duration==0 client filter modelled in the sandbox, disjoint
--      include sets, stacking above the buff row (section 18);
--  15. /tmp mutation proofs are run by the implementation lane, not this suite.
--
-- The module is Forever-only by contract: every non-Forever section below proves the
-- module is COMPLETELY inert there (no frame, no event, no aura read, no option side
-- effect), which is the hard requirement of the operator brief.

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

-- Stand-ins for opaque secret values: the module must route them through
-- st.api.is_secret and never compare/arithmetic them. SECRET is an opaque table;
-- SECRET_NUMBER simulates a SECRET NUMBER (the real client's secret values keep their
-- Lua type, so `type(value) == "number"` alone can never be the guard - only the
-- documented probe may reject them).
local SECRET = {}
local SECRET_NUMBER = 1e308
local H = nil -- the current harness; fake frames read it at call time

local function read_source(rel)
    local file = assert(io.open(ROOT .. rel, "r"), "cannot open " .. rel)
    local text = file:read("*a")
    file:close()
    return text
end

--=========================================================================================
-- Fake client surface
--=========================================================================================
local function new_button()
    local b = { textures = {}, fontstrings = {}, calls = {} }
    local function count(key) b.calls[key] = (b.calls[key] or 0) + 1 end
    function b:SetSize(width, height)
        count("SetSize")
        self.width, self.height = width, height
    end
    function b:CreateTexture()
        local t = { points = {} }
        -- Dot functions with an explicit region parameter: a colon method here would
        -- shadow the button's own `self` upvalue (luacheck 421) for no benefit.
        function t.SetAllPoints(region) region.all_points = true end
        function t.SetTexCoord(region, ...) region.texcoord = { ... } end
        function t.SetColorTexture(region, ...) region.color = { ... } end
        function t.SetPoint(region, ...) region.points[#region.points + 1] = { ... } end
        function t.SetWidth(region, value) region.width = value end
        function t.SetHeight(region, value) region.height = value end
        function t.Hide(region) region.shown = false end
        function t.Show(region) region.shown = true end
        self.textures[#self.textures + 1] = t
        return t
    end
    function b:CreateFontString()
        local f = { points = {} }
        function f.SetPoint(region, ...) region.points[#region.points + 1] = { ... } end
        function f.SetJustifyH(region, value) region.justify = value end
        self.fontstrings[#self.fontstrings + 1] = f
        return f
    end
    function b:SetIcon(texture)
        count("SetIcon")
        if H and H.button_icon_raises then error("injected SetIcon failure") end
        if H and H.button_icon_raises_once then
            H.button_icon_raises_once = false
            error("injected SetIcon failure")
        end
        self.icon = texture
    end
    function b:SetDurationText(fontstring, options)
        count("SetDurationText")
        self.duration_text = fontstring
        self.duration_options = options
    end
    function b:SetApplicationCount(fontstring, options)
        count("SetApplicationCount")
        self.application_count = fontstring
        self.application_options = options
    end
    function b:SetDurationBar(statusbar, options)
        count("SetDurationBar")
        self.duration_bar = statusbar
        self.duration_bar_options = options
    end
    -- Native entry-animation surface (2.2.8 Study B lane i1), offered only when
    -- the harness asks for it: the legacy probeless buttons above stay the
    -- default so every pre-existing section keeps pinning the no-surface path.
    -- The two halves are independent flags so a missing register surface with
    -- a present CreateAnimationGroup (and vice versa) is a distinct pin.
    b.animation_groups = {}
    b.assigned_animations = {}
    if H and H.button_anim_create_group == true then
        function b:CreateAnimationGroup()
            count("CreateAnimationGroup")
            if H.button_anim_group_raises then error("injected CreateAnimationGroup failure") end
            local group = { animations = {}, owner = self }
            function group.CreateAnimation(g, kind)
                local a = { kind = kind, target = nil, from_alpha = nil, to_alpha = nil, duration = nil, smoothing = nil }
                function a.SetTarget(anim, target) anim.target = target; return true end
                function a.SetFromAlpha(anim, value) anim.from_alpha = value end
                function a.SetToAlpha(anim, value) anim.to_alpha = value end
                function a.SetDuration(anim, value) anim.duration = value end
                function a.SetSmoothing(anim, value) anim.smoothing = value end
                g.animations[#g.animations + 1] = a
                return a
            end
            self.animation_groups[#self.animation_groups + 1] = group
            return group
        end
    end
    if H and H.button_anim_register == true then
        function b:AddAuraAssignedAnimation(group)
            count("AddAuraAssignedAnimation")
            self.assigned_animations[#self.assigned_animations + 1] = group
        end
        function b:ClearAuraAssignedAnimations()
            count("ClearAuraAssignedAnimations")
            self.assigned_animations = {}
        end
    end
    -- Pandemic glow surface (2.2.8, bench/audit228_auraglow ranked #2),
    -- offered only when the harness asks: legacy probeless buttons stay the
    -- default for every pre-existing section. The mock deliberately has no
    -- aura-instance/spell-id getter -- styling must never need one.
    b.pandemic_regions = {}
    if H and H.button_pandemic_register == true then
        function b:AddPandemicRegion(region)
            count("AddPandemicRegion")
            if H.button_pandemic_raises then error("injected AddPandemicRegion failure") end
            self.pandemic_regions[#self.pandemic_regions + 1] = region
        end
        function b:ClearPandemicRegions()
            count("ClearPandemicRegions")
            self.pandemic_regions = {}
        end
    end
    return b
end

local function new_frame(kind, name, parent, template)
    local frame = {
        kind = kind, name = name, parent = parent, template = template,
        shown = false, points = {}, calls = {}, groups = {}, group_keys = {},
        events = {}, scripts = {}, layout_calls = {}, children = {},
        width = nil, height = nil, strata = nil, unit = nil, enabled = nil,
    }
    local function count(key) frame.calls[key] = (frame.calls[key] or 0) + 1 end

    function frame:SetSize(width, height) count("SetSize"); self.width, self.height = width, height end
    function frame:CreateTexture()
        local t = { points = {}, shown = true }
        function t.SetAllPoints(region) region.all_points = true end
        function t.SetTexCoord(region, ...) region.texcoord = { ... } end
        function t.SetTexture(region, val) region.texture = val end
        function t.SetColorTexture(region, ...) region.color = { ... } end
        function t.SetPoint(region, ...) region.points[#region.points + 1] = { ... } end
        function t.SetWidth(region, value) region.width = value end
        function t.SetHeight(region, value) region.height = value end
        return t
    end
    function frame:CreateFontString()
        local f = { points = {}, shown = true, text = nil }
        function f.SetFont(region, ...) region.font = { ... } end
        function f.SetTextColor(region, ...) region.color = { ... } end
        function f.SetShadowColor(region, ...) region.shadow_color = { ... } end
        function f.SetShadowOffset(region, ...) region.shadow_offset = { ... } end
        function f.SetPoint(region, ...) region.points[#region.points + 1] = { ... } end
        function f.SetJustifyH(region, value) region.justify = value end
        function f.SetText(region, value) region.text = value end
        function f.Show(region) region.shown = true end
        function f.Hide(region) region.shown = false end
        return f
    end
    function frame:SetAllPoints() count("SetAllPoints") end
    function frame:SetReverse(v) self.reverse = v end
    function frame:SetHideCountdownNumbers(v) self.hide_cd_nums = v end
    function frame:SetDrawEdge(v) self.draw_edge = v end
    function frame:SetCooldown(start_t, dur_t) self.cd_start, self.cd_dur = start_t, dur_t end
    function frame:SetFrameStrata(value) count("SetFrameStrata"); self.strata = value end
    function frame:SetUnit(value) count("SetUnit"); self.unit = value end
    function frame:AddAuraGroup(key, filter, options)
        count("AddAuraGroup")
        if H.fail_add_group then error("injected AddAuraGroup failure") end
        if self.groups[key] ~= nil then error("aura group already exists") end
        self.groups[key] = { filter = filter, options = options }
        self.group_keys[#self.group_keys + 1] = key
        -- The client allocates a batch of frames up-front and runs initializeFrame on
        -- each (FrameCreationBatchSize = 10 upstream); two is enough to prove the
        -- style callback reaches the button object table.
        self.children[key] = {}
        for index = 1, 2 do
            local button = new_button()
            if type(options.initializeFrame) == "function" then
                options.initializeFrame(button)
            end
            self.children[key][index] = button
        end
    end
    function frame:HasAuraGroup(key)
        count("HasAuraGroup")
        return self.groups[key] ~= nil
    end
    -- Native item-enchantment surface (2.2.8 weapon-enchant lane), offered only
    -- when the harness asks: probeless containers stay the default so every
    -- pre-existing section keeps pinning the no-surface path. The mock mirrors
    -- the client contract: a duplicate slot errors, and initializeFrame runs
    -- on a fresh button per registration.
    frame.enchantments = {}
    if H and H.container_enchant_register == true then
        function frame:AddItemEnchantment(slot, options)
            count("AddItemEnchantment")
            if H.fail_add_enchantment then error("injected AddItemEnchantment failure") end
            if H.fail_add_enchantment_once then
                H.fail_add_enchantment_once = false
                error("injected AddItemEnchantment failure")
            end
            if self.enchantments[slot] ~= nil then error("item enchantment already exists with this slot") end
            local button = new_button()
            if type(options.initializeFrame) == "function" then
                options.initializeFrame(button)
            end
            self.enchantments[slot] = { options = options, button = button }
        end
        function frame:GetItemEnchantmentFrame(slot)
            count("GetItemEnchantmentFrame")
            local entry = self.enchantments[slot]
            return entry and entry.button or nil
        end
        function frame:SetItemEnchantmentLayout(options)
            count("SetItemEnchantmentLayout")
            self.enchant_layout = options
        end
    end
    function frame:SetFlowLayoutAnchorPoint(value)
        count("SetFlowLayoutAnchorPoint")
        self.flow_anchor = value
    end
    function frame:SetFlowLayoutGrowthDirection(horizontal, vertical)
        count("SetFlowLayoutGrowthDirection")
        self.grow_direction = { horizontal, vertical }
    end
    function frame:SetAuraGroupLayout(key, options)
        count("SetAuraGroupLayout")
        self.layout_calls[#self.layout_calls + 1] = { key = key, options = options }
    end
    function frame:SetEnabled(value) count("SetEnabled"); self.enabled = value end
    function frame:Show() count("Show"); self.shown = true end
    function frame:Hide() count("Hide"); self.shown = false end
    function frame:ClearAllPoints() count("ClearAllPoints"); self.points = {} end
    function frame:SetPoint(...)
        count("SetPoint")
        if H.fail_setpoint then error("injected SetPoint failure") end
        local point, relative, relative_point, x, y = ...
        self.points = { { point = point, relative = relative, relative_point = relative_point, x = x, y = y } }
    end
    function frame:SetScript(script, fn) count("SetScript"); self.scripts[script] = fn end
    function frame:SetWidth(value) count("SetWidth"); self.width = value end
    function frame:SetHeight(value) count("SetHeight"); self.height = value end
    function frame:SetStatusBarTexture(value) count("SetStatusBarTexture"); self.statusbar_texture = value end
    function frame:SetStatusBarColor(...) count("SetStatusBarColor"); self.statusbar_color = { ... } end
    function frame:SetMinMaxValues(minimum, maximum)
        count("SetMinMaxValues")
        self.minimum, self.maximum = minimum, maximum
    end
    function frame:SetValue(value) count("SetValue"); self.value = value end
    function frame:RegisterEvent(event)
        count("RegisterEvent")
        self.events[#self.events + 1] = event
        H.events[#H.events + 1] = event
    end
    -- Aura frame enumeration: the sanctioned (and possibly secret) count/accessor.
    function frame:GetAuraGroupFrameCount(key)
        H.enumeration_reads = H.enumeration_reads + 1
        if H.enumeration_raises then error("injected enumeration failure") end
        if H.enumeration_secret then return SECRET_NUMBER end
        local frames = self.children[key]
        return frames and #frames or 0
    end
    function frame:GetAuraGroupFrame(key, index)
        H.enumeration_reads = H.enumeration_reads + 1
        if H.enumeration_raises then error("injected enumeration failure") end
        local frames = self.children[key]
        return frames and frames[index] or nil
    end
    -- Forbidden measurements: the client can write container geometry through
    -- secretwrap, so the module must NEVER read these. Counted, and they can be made
    -- to return a secret or raise to prove the module would not survive using them.
    local function geometry_read()
        H.container_geometry_reads = H.container_geometry_reads + 1
        if H.geometry_raises then error("injected container geometry read") end
        if H.geometry_secret then return SECRET_NUMBER end
        return nil
    end
    function frame:GetHeight() return geometry_read() or self.height end
    function frame:GetWidth() return geometry_read() or self.width end
    function frame:GetTop() return geometry_read() end
    function frame:GetBottom() return geometry_read() end
    function frame:GetLeft() return geometry_read() end
    function frame:GetPoint() geometry_read(); return nil end
    function frame:GetSize() return geometry_read() end
    function frame:IsShown()
        if self.kind == "AuraContainer" then
            H.container_geometry_reads = H.container_geometry_reads + 1
        end
        return self.shown
    end
    return frame
end

-- The always-shown per-hand anchor frame (main.lua ST:get_anchor_frame). The activity
-- gate hides the BAR frame, never this one, so it is the stable fallback geometry.
local function add_anchor(harness, hand, top)
    local frame = { hand = hand, top = top }
    function frame:GetTop() return self.top end
    harness.anchors[hand] = frame
    return frame
end

local function add_bar(harness, hand, top, visible)
    local bar = { hand = hand, top = top, visible = visible ~= false }
    function bar:IsShown()
        harness.bar_show_reads = harness.bar_show_reads + 1
        if self.shown_secret then return SECRET end
        if self.shown_raises then error("injected IsShown failure") end
        return self.visible
    end
    function bar:GetTop()
        harness.bar_top_reads = harness.bar_top_reads + 1
        if self.top_secret then return SECRET end
        if self.top_raises then error("injected GetTop failure") end
        return self.top
    end
    function bar:GetEffectiveScale() return 1 end
    harness.bars[hand] = bar
    return bar
end

local function new_harness(opts)
    opts = opts or {}
    local h = {
        created = {}, events = {}, prints = {}, bars = {}, anchors = {},
        clock = 100,
        combat = false,
        fail_container_create = false,
        fail_add_group = false,
        fail_setpoint = false,
        create_raises = false,
        enumeration_raises = false,
        enumeration_secret = false,
        enumeration_reads = 0,
        container_geometry_reads = 0,
        bar_top_reads = 0,
        bar_show_reads = 0,
        aura_reads = 0,
        secret_predicate_calls = 0,
        aura_secret = false,
        secret_raises = false,
        container_attempts = 0,
        create_calls = 0,
        bar_calls = 0,
        race_file = opts.race_file,
        race_localized = opts.race_localized,
        unit_race_calls = 0,
        unit_race_raises = false,
        button_icon_raises = false,
        button_anim_create_group = opts.anim_create_group == true,
        button_anim_register = opts.anim_register == true,
        button_anim_group_raises = false,
        button_pandemic_register = opts.pandemic_register == true,
        button_pandemic_raises = false,
        container_enchant_register = opts.enchant_register == true,
        fail_add_enchantment = false,
        fail_add_enchantment_once = false,
        class_color_tokens = {},
    }
    H = h

    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.UIParent = new_frame("UIParent", "UIParent", nil)
    env.CreateFrame = function(kind, name, parent, template)
        h.create_calls = h.create_calls + 1
        if h.create_raises then error("injected CreateFrame failure") end
        if kind == "AuraContainer" then
            h.container_attempts = h.container_attempts + 1
            if h.fail_container_create then return nil end
        end
        local frame = new_frame(kind, name, parent, template)
        -- Only TOP-LEVEL frames count as "the row's frames": the debuff duration bar is
        -- created on the aura button's object table by the style callback.
        if parent == env.UIParent then
            h.created[#h.created + 1] = frame
        end
        return frame
    end
    env.InCombatLockdown = function() return h.combat == true end
    env.UnitRace = function(unit)
        h.unit_race_calls = h.unit_race_calls + 1
        if h.unit_race_raises then error("injected UnitRace failure") end
        if unit ~= "player" then return nil end
        return h.race_localized, h.race_file
    end
    env.GetTime = function() return h.clock end
    if opts.curve_surface == true then
        -- C_CurveUtil colour-curve surface for the low-time duration text
        -- colour: a recording curve (points in AddPoint order), the branch
        -- RemainingDuration property value 0, and CreateColor as r/g/b/a.
        env.C_CurveUtil = {
            CreateColorCurve = function()
                local curve = { points = {} }
                function curve.AddPoint(self_curve, x, color)
                    self_curve.points[#self_curve.points + 1] = { x = x, color = color }
                end
                return curve
            end,
        }
        env.Enum = { DurationTextBindingProperty = { RemainingDuration = 0 } }
        env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    end
    if opts.no_util ~= true then env.C_AuraContainerUtil = {} end
    if opts.no_sort_method ~= true then env.AuraContainerSortMethod = { Default = 0, Expiration = 4 } end
    if opts.no_sort_direction ~= true then env.AuraContainerSortDirection = { Normal = 0, Reverse = 1 } end
    env.AuraContainerItemEnchantmentSlot = { MainHand = 0, OffHand = 1, Ranged = 2 }
    env.AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Up = 1, Down = -1 } }
    env.C_Secrets = {
        ShouldAurasBeSecret = function()
            h.secret_predicate_calls = h.secret_predicate_calls + 1
            if h.secret_raises then error("injected secrecy predicate failure") end
            return h.aura_secret == true
        end,
    }
    env.C_UnitAuras = {
        GetAuraDataByIndex = function() h.aura_reads = h.aura_reads + 1; error("C_UnitAuras must never be read") end,
        GetAuraDataBySlot = function() h.aura_reads = h.aura_reads + 1; error("C_UnitAuras must never be read") end,
        GetAuraDataByAuraInstanceID = function() h.aura_reads = h.aura_reads + 1; error("C_UnitAuras must never be read") end,
        GetPlayerAuraBySpellID = function() h.aura_reads = h.aura_reads + 1; error("C_UnitAuras must never be read") end,
        GetAuraDataBySpellName = function() h.aura_reads = h.aura_reads + 1; error("C_UnitAuras must never be read") end,
    }
    env.UnitAura = function() h.aura_reads = h.aura_reads + 1; error("UnitAura must never be called") end
    h.env = env

    h.st = {
        family = opts.family or "FOREVER",
        api = {
            get_time = function() return h.clock end,
            is_secret = function(value) return value == SECRET or value == SECRET_NUMBER end,
        },
        utils = { print_msg = function(message) h.prints[#h.prints + 1] = tostring(message) end },
    }
    -- Class-colour door (compat api.get_class_color float form). Installed
    -- only when a section asks: "absent" leaves the surface missing,
    -- "nilret"/"raises" model a broken stub, otherwise the rgb triple from
    -- opts.class_color_rgb is returned and the token is recorded.
    if opts.class_color_mode == "nilret" then
        h.st.api.get_class_color = function() return nil, nil, nil end
    elseif opts.class_color_mode == "raises" then
        h.st.api.get_class_color = function() error("injected get_class_color failure") end
    elseif opts.class_color_mode ~= "absent" and opts.class_color_rgb ~= nil then
        local rgb = opts.class_color_rgb
        h.st.api.get_class_color = function(token)
            h.class_color_tokens[#h.class_color_tokens + 1] = token
            return rgb[1], rgb[2], rgb[3]
        end
    end

    local class = opts.class or "WARRIOR"
    h.class_db = { class_enabled = true }
    h.ST = {
        player_class = class,
        hands = opts.hands or { "mainhand", "offhand", "ranged" },
        db = { profile = { frame_strata = "MEDIUM" } },
    }
    h.ST.db.profile[class] = h.class_db
    if opts.pandemic_glow ~= nil then h.class_db.aura_icons_pandemic_glow = opts.pandemic_glow end
    if opts.animate_ui ~= nil then h.ST.db.profile.animate_ui = opts.animate_ui end
    function h.ST:iter_hands()
        local hands = self.hands
        local index = 0
        return function()
            index = index + 1
            return hands[index]
        end
    end
    function h.ST:get_bar_frame(hand) return h.bars[hand] end
    function h.ST:get_anchor_frame(hand) return h.anchors[hand] end
    function h.ST:get_class_hands() return self.hands end
    function h.ST:get_class_table() return self.db.profile[self.player_class] end
    function h.ST:get_profile_table() return self.db.profile end
    function h.ST:show_bar() h.bar_calls = h.bar_calls + 1 end
    function h.ST:hide_bar() h.bar_calls = h.bar_calls + 1 end
    function h.ST:Print(message) h.prints[#h.prints + 1] = tostring(message) end

    if opts.no_bars ~= true then
        add_bar(h, "mainhand", 400, true)
        add_bar(h, "offhand", 380, true)
        add_bar(h, "ranged", 500, true)
        -- The anchor frames carry the bar rows' tops: they are what the rows fall back to
        -- when every bar is hidden.
        add_anchor(h, "mainhand", 400)
        add_anchor(h, "offhand", 380)
        add_anchor(h, "ranged", 500)
    end

    local chunk = assert(loadfile(ROOT .. "aura_icons.lua"))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", h.st)
    h.load_ok = ok
    h.load_error = err
    h.A = h.st.aura_icons
    return h
end

local function created_of_kind(h, kind)
    local list = {}
    for index = 1, #h.created do
        if h.created[index].kind == kind then list[#list + 1] = h.created[index] end
    end
    return list
end

local function find_frame(h, name)
    for index = 1, #h.created do
        if h.created[index].name == name then return h.created[index] end
    end
    return nil
end

local function boot(opts)
    local h = new_harness(opts)
    local ok, result = pcall(h.A.init, h.ST)
    h.init_ok = ok
    h.init_error = result
    h.inited = (ok and result == true)
    return h
end

local function pass(h, elapsed)
    h.A.on_update(elapsed or 0.15)
end

local function count_calls(h, kind)
    local total = 0
    for index = 1, #h.created do
        total = total + (h.created[index].calls[kind] or 0)
    end
    return total
end

local function set_of(list)
    local set = {}
    for index = 1, #(list or {}) do
        local id = list[index]
        set[id] = (set[id] or 0) + 1
    end
    return set
end

local function same_set(got, want, label)
    local got_set, want_set = set_of(got), set_of(want)
    local missing, extra = {}, {}
    for id in pairs(want_set) do
        if got_set[id] == nil then missing[#missing + 1] = tostring(id) end
    end
    for id in pairs(got_set) do
        if want_set[id] == nil then extra[#extra + 1] = tostring(id) end
    end
    table.sort(missing)
    table.sort(extra)
    check(#missing == 0 and #extra == 0,
        label .. "  (missing: " .. table.concat(missing, ",") ..
        "; extra: " .. table.concat(extra, ",") .. ")")
end

local function deep_copy(list)
    local out = {}
    for index = 1, #(list or {}) do out[index] = list[index] end
    return out
end

--=========================================================================================
-- Independent id tables (from bench/aura_row_reference_2026-11-08.md §4, post-merge)
--=========================================================================================
-- Written out separately from the module so the module cannot drift: a missing/extra id
-- in either file fails these checks. Order is the reference's; the module preserves its
-- class prefix and appends the shared/racial ids at build time.
local EXPECTED_BUFFS = {
    WARRIOR = {
        7384, 7887, 11584, 11585, 2565, 12319, 12320, 12966, 12967, 12968, 12969, 12970,
        12292, 1719, 12328, 20230, 871, 402913, 12975, 23920, 18499, 30033, 2687, 29131, 12317,
        12880, 14201, 14202, 14203, 14204, 23881, 23892, 23893, 23894,
        -- Battle Shout ladder removed 2026-12-17: Class Tools owns the maintain.
        1329555,
        1289681, 1289682, 1282733, 1323969, 16488, 12976, 402974, 402975, 1310318, 1323966,
        402927, 1310222, 1240193,
    },
    PALADIN = {
        31884, 407788, 425600, 642, 1020, 10278, 1022, 5599, 1044, 20925, 20927, 20928, 1239570, 498, 5573,
        20049, 20050, 20052, 20053, 20054, 20055, 20178, 20216, 1310735, 1311015, 54149,
        1311703, 1311704, 437063, 1311701, 1311705, 1328198, 1328206, 20128, 1326084, 1311033,
        456544, 1328551, 1310925, 1310911, 1311590, 1311595, 1310909, 1310912,
        1311591, 1311593, 1311596, 1311597, 1280353, 679, 1311606,
    },
    SHAMAN = {
        30823, 16280, 16257, 16277, 16278, 16279, 16256, 29180, 30165, 29177, 29178, 29179,
        16166, 16188, 16246, 425336, 408505, 408498, 1223031, 408501, 1238931, 16177,
        408521, 1239242, 1239243, 8179, 408341,
    },
    DRUID = {
        16870, 5217, 6793, 9845, 9846, 22842, 22895, 22896, 22812, 408024, 16689, 16810, 16811,
        16812, 16813, 17329, 27009, 17116, 1850, 9821, 5229, 29166, 9913, 417141, 1322605,
        408255, 16886, 1328829, 1330763, 408120, 1238214, 1238215, 17080, 17081, 417053,
        407995, 16958, 1223246, 417051,
    },
    ROGUE = {
        5171, 6774, 13750, 13877, 14177, 5277, 26669, 2983, 8696, 11305, 1856, 1857, 14179,
        14183, 14143, 14149, 36554, 31209, 14278, 1329328, 1310703, 462707, 1329326, 1329282,
        1310711, 1310710, 30918, 11327, 11329, 18461, 5302, 1329283, 399956, 1329256, 1328825,
    },
    HUNTER = {
        19574, 3045, 34692, 34471, 6150, 34949, 35098, 35099, 19263, 24604, 24597, 24603,
        24605, 34501, 34839, 34477, 19552, 415320, 19615,
        34460, 19577, 136, 3111, 3661, 3662, 13542, 13543, 13544, 415407, 1242512, 1242688,
        1310612, 1310617, 1221416, 409580, 409583, 1310532, 1310726,
        1317257, 19306, 1495, 2973,
    },
}

local EXPECTED_DEBUFFS = {
    WARRIOR = {
        772, 6546, 6547, 6548, 11572, 11573, 11574, 25208, 47465, 12721, 12834, 7386, 7405, 8380,
        11596, 11597, 25225, 6343, 8198, 8204, 8205, 11580, 11581, 1160, 6190, 11554,
        11555, 11556, 12294, 21551, 21552, 21553, 355, 1161, 694, 7400, 7402, 20559,
        20560, 1715, 7372, 7373, 12162, 412609, 676, 12809, 12323, 23694, 5246, 20511,
        20253, 20614, 20615, 402927, 1310222, 1240193,
    },
    PALADIN = {
        21183, 20188, 20300, 20301, 20302, 20303, 20185, 20344, 20345, 20346, 20186, 20354,
        20355, 20183, 20411, 20412, 20413, 20414, 20184, 440667, 853, 5588, 5589, 10308,
        20066, 679, 1311606,
    },
    SHAMAN = {
        8050, 8052, 8053, 10447, 10448, 29228, 25457, 17364, 8056, 8058, 10472, 10473, 8042,
        8044, 8045, 8046, 10412, 10413, 10414, 425339, 3600, 1238289, 408341,
    },
    DRUID = {
        1079, 9492, 9493, 9752, 9894, 9896, 27008, 1822, 1823, 1824, 9904, 27006,
        1328617, 1328616, 414644, 1235826, 1235827, 1299332, 770, 778, 9749, 9907, 99, 1735,
        9490, 9747, 9898, 6795, 5209, 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833,
        9834, 9835, 5570, 24974, 24975, 24976, 24977, 9005, 9823, 9827, 9007, 9824,
        9826, 5211, 6798, 8983, 339, 1062, 5195, 5196, 9852, 9853, 19675, 2637, 18657,
        18658, 414684, 414687, 414689, 407995, 16958, 1223246, 417051,
    },
    ROGUE = {
        1943, 8637, 8639, 8640, 11273, 11274, 11275, 26867, 8647, 8649, 8650, 11197,
        11198, 26996, 16511, 1316709, 1325756, 1325757, 1325758, 1329549, 703, 8631, 8632, 8633, 11289,
        11290, 2818, 2819, 11353, 11354, 25349, 408, 8643, 1833, 1776, 1777, 8629,
        11285, 11286, 1310697, 18425, 2094, 6770, 2070, 11297, 13218, 13222, 13223,
        13224, 3409, 11201, 5760, 8692, 11398, 439473, 439472, 458820, 1214170, 439471,
        1329283, 399956, 1329256, 1328825,
    },
    HUNTER = {
        1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 425728, 425729, 425730,
        425732, 425733, 425734, 425735, 425736, 425737, 2974, 14267, 14268, 19229, 5116,
        13585, 13586, 13587, 13588, 13589, 13590, 27068, 13795, 14302, 13797, 14298, 14299,
        14300, 14301, 13813, 14303, 14304, 14305, 14316, 14317, 13812, 14314, 14315, 1499,
        14310, 14311, 3355, 14308, 14309, 13809, 13810, 19185, 19503, 19386, 24132, 24133,
        24131, 24134, 24135, 3034, 14279, 14280, 3043, 14275, 14276, 14277, 24394, 20909,
        20910, 1242634, 19434, 20900, 20901, 20902, 20903, 20904, 1130, 14323, 14324, 14325, 1310533,
        1265831, 1310536, 1265065, 1265066, 1265067, 1265068, 1265069, 3674, 14296,
        19410, 24423, 24577, 24578, 24579, 24640, 24583, 24586, 24587, 1317257, 19306, 1495,
        2973,
    },
}

local EXPECTED_SHARED = {
    2825, 32182, 35476, 35477, 28507,
    20007, 28093, 25891, 26480, 26481, 28866, 28777, 29602, 29604,
    24352, 24658, 24659, 24662, 24427, 21153, 24388, 17528, 6615, 24364,
    -- Forever potion-buff auras (wago wowf DB2 1.60.1.71346 chain:
    -- item -> ItemEffect.SpellID is itself the APPLY_AURA spell, 30 s):
    1251919, 1251922, 1251923, 1251924, 1251931, 1251932, -- Spellblasting Minor..Major
    1251933, 1251935, 1251936, 1251937, 1251938, 1251940, -- Frenzy Minor..Major
}

-- Long-buff row (flask/elixir auras only; bench/audit228_reminders §3 table,
-- wago wowf DB2 1.60.1.71091 ItemXItemEffect->ItemEffect->APPLY_AURA chain,
-- durations via SpellMisc.DurationIndex->SpellDuration):
local EXPECTED_SHARED_LONG = {
    17628, 17626, 17627, 1293741, -- flasks, 7200 s
    17538, 1250931, 1250920, 7844, 1250972, 11474, 1310077, 1250985,
    1250948, 1250940, 1250941, 11371, 1245249, -- elixirs, 1800 s
    11405, 11348, 17539, 3223, -- elixirs, 3600 s
}

-- Per-class long buffs (follow-up): durations >181 s, moved out of the short
-- BUFFS lists so the strict-> filter can paint them (DB2 census durations).
local EXPECTED_LONG_CLASS = {
    SHAMAN = { 408510 }, -- Water Shield 600 s (2.3.2 review fix: was wrongly in the 181 s short row)
    PALADIN = { 25780 }, -- Righteous Fury 1800 s. Oath of Light 300 s moved to the class-utility row (CTH, 2026-12-14)
    HUNTER = { 5384 }, -- Feign Death 360 s
    WARRIOR = {}, -- Oath of Light + Commanding Shout moved to the warrior class-utility row (CTH, 2026-12-14)
}

-- The 18 FOREVER_NEW_ABILITY_CANDIDATES the reference merges into BOTH lists.
local CANDIDATES_BY_CLASS = {
    WARRIOR = { [402927] = true, [1310222] = true, [1240193] = true },
    PALADIN = { [679] = true, [1311606] = true },
    SHAMAN = { [408341] = true },
    DRUID = { [407995] = true, [16958] = true, [1223246] = true, [417051] = true },
    ROGUE = { [1329283] = true, [399956] = true, [1329256] = true, [1328825] = true },
    HUNTER = { [1317257] = true, [19306] = true, [1495] = true, [2973] = true },
}

local CLASSES = { "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "ROGUE", "HUNTER" }

local EXPECTED_COUNTS = {
    buffs = { WARRIOR = 48, PALADIN = 51, SHAMAN = 27, DRUID = 39, ROGUE = 35, HUNTER = 42 }, -- WARRIOR 48: Battle Shout ladder moved to Class Tools 2026-12-17
    debuffs = { WARRIOR = 56, PALADIN = 27, SHAMAN = 23, DRUID = 70, ROGUE = 63, HUNTER = 106 },
}

-- A representative stance id per class (the reference's single-slot tier; the row must
-- never show a stance). Not exhaustive - one id per stance family is enough to prove
-- the tiers stayed separate.
local STANCE_IDS = {
    2457, 71, 2458, -- warrior stances
    1787, 1786, 1785, 1784, -- rogue stealth
    9634, 5487, 768, 24858, 783, 1066, -- druid forms
    10432, 10431, 8134, 945, 905, 325, 324, 52127, -- shaman shields
    20920, 20375, 1311649, 20308, 20293, 20357, 20349, 20165, -- paladin seals
    27044, 25296, 13165, 34074, 13163, 5118, 13161, 20190, 20043, -- hunter aspects
}

-- An id unique to each class (never shared/racial/candidate) - proves no cross leak.
local SIGNATURE_BUFFS = { WARRIOR = 7384, PALADIN = 31884, SHAMAN = 30823, DRUID = 16870, ROGUE = 5171, HUNTER = 19574 }
local SIGNATURE_DEBUFFS = { WARRIOR = 772, PALADIN = 20188, SHAMAN = 8050, DRUID = 1079, ROGUE = 1943, HUNTER = 1978 }

--=========================================================================================
-- 1. Load-time gate: non-Forever families are COMPLETELY inert
--=========================================================================================
local NON_FOREVER = { "ERA", "TBC", "WRATH", "CATA", "MISTS", "RETAIL" }
for _, family in ipairs(NON_FOREVER) do
    local h = new_harness({ family = family })
    eq(h.load_ok, true, family .. ": the module loads in plain Lua")
    check(type(h.A) == "table", family .. ": the module namespace exists")
    eq(h.A.available, false, family .. ": available is false")
    local available, reason = h.A.gate()
    eq(available, false, family .. ": gate() answers false")
    eq(reason, "family", family .. ": gate() names the family as the reason")
    eq(h.A.options_visible(), false, family .. ": the option controls are hidden")
    local inited = h.A.init(h.ST)
    eq(inited, false, family .. ": init is a no-op")
    eq(#h.created, 0, family .. ": ZERO frames created")
    eq(#h.events, 0, family .. ": ZERO events registered")
    eq(h.container_attempts, 0, family .. ": ZERO AuraContainer creation attempts")
    eq(h.aura_reads, 0, family .. ": ZERO aura reads")
    eq(h.secret_predicate_calls, 0, family .. ": the secrecy predicate is not even consulted")
    h.A.apply_settings(h.ST)
    h.A.on_update(0)
    eq(#h.created, 0, family .. ": apply_settings/on_update stay inert")
    check(type(h.A.diagnostics()) == "table", family .. ": diagnostics still answers a table")
end

-- Forever WITHOUT the native surface: every layer of the gate fails closed.
do
    local missing = {
        { name = "C_AuraContainerUtil", opts = { no_util = true }, reason = "C_AuraContainerUtil" },
        { name = "AuraContainerSortMethod", opts = { no_sort_method = true }, reason = "AuraContainerSortMethod" },
        { name = "AuraContainerSortDirection", opts = { no_sort_direction = true }, reason = "AuraContainerSortDirection" },
    }
    for _, case in ipairs(missing) do
        local h = new_harness(case.opts)
        eq(h.A.available, false, "missing " .. case.name .. ": available is false")
        local available, reason = h.A.gate()
        eq(available, false, "missing " .. case.name .. ": gate() answers false")
        eq(reason, case.reason, "missing " .. case.name .. ": gate() names the missing global")
        eq(h.A.init(h.ST), false, "missing " .. case.name .. ": init is a no-op")
        eq(#h.created, 0, "missing " .. case.name .. ": zero frames")
        eq(h.container_attempts, 0, "missing " .. case.name .. ": no AuraContainer attempt")
    end
end

--=========================================================================================
-- 2. Forever happy path: exactly one driver + three native containers
--=========================================================================================
local function assert_happy_path(h, label)
    local containers = created_of_kind(h, "AuraContainer")
    eq(#containers, 3, label .. ": exactly three native AuraContainer frames")
    eq(#h.created, 4, label .. ": driver + three containers, nothing else")
    local driver = find_frame(h, "SwedgeTimerAuraIconsDriver")
    check(driver ~= nil, label .. ": the driver frame exists by name")
    eq(driver and driver.kind, "Frame", label .. ": the driver is a plain Frame")
    eq(driver and driver.parent, h.env.UIParent, label .. ": the driver is parented to UIParent")
    check(driver and type(driver.scripts.OnUpdate) == "function", label .. ": the driver owns OnUpdate")
    check(driver and type(driver.scripts.OnEvent) == "function", label .. ": the driver owns OnEvent")
    eq(h.events and #h.events, 1, label .. ": exactly one event is registered")
    eq(h.events[1], "PLAYER_ENTERING_WORLD", label .. ": the event is PLAYER_ENTERING_WORLD")

    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    local longbuffs = find_frame(h, "SwedgeTimerAuraIconsLongBuffs")
    local debuffs = find_frame(h, "SwedgeTimerAuraIconsDebuffs")
    check(buffs ~= nil and longbuffs ~= nil and debuffs ~= nil, label .. ": one container per row")
    eq(buffs and buffs.unit, "player", label .. ": the buff container's unit is player")
    eq(longbuffs and longbuffs.unit, "player", label .. ": the long-buff container's unit is player")
    eq(debuffs and debuffs.unit, "target", label .. ": the debuff container's unit is target")
    eq(#(buffs and buffs.group_keys or {}), 1, label .. ": one buff group")
    eq(#(longbuffs and longbuffs.group_keys or {}), 1, label .. ": one long-buff group")
    eq(#(debuffs and debuffs.group_keys or {}), 1, label .. ": one debuff group")
    eq(buffs and buffs.group_keys[1], "buffs", label .. ": the buff group key is buffs")
    eq(longbuffs and longbuffs.group_keys[1], "longbuffs", label .. ": the long-buff group key is longbuffs")
    eq(debuffs and debuffs.group_keys[1], "debuffs", label .. ": the debuff group key is debuffs")
    local buff_group = buffs and buffs.groups.buffs
    local longbuff_group = longbuffs and longbuffs.groups.longbuffs
    local debuff_group = debuffs and debuffs.groups.debuffs
    check(buff_group ~= nil and longbuff_group ~= nil and debuff_group ~= nil, label .. ": all groups were registered")
    if buff_group == nil or longbuff_group == nil or debuff_group == nil then return end
    eq(buff_group.filter, "HELPFUL", label .. ": the buff filter is HELPFUL")
    eq(longbuff_group.filter, "HELPFUL", label .. ": the long-buff filter is HELPFUL")
    eq(debuff_group.filter, "HARMFUL|PLAYER", label .. ": the debuff filter is HARMFUL|PLAYER (own caster)")
    local buff_options = buff_group.options
    local longbuff_options = longbuff_group.options
    local debuff_options = debuff_group.options
    check(type(buff_options.candidateFilters) == "table", label .. ": the buff group carries candidateFilters")
    check(type(longbuff_options.candidateFilters) == "table", label .. ": the long-buff group carries candidateFilters")
    check(type(buff_options.initializeFrame) == "function", label .. ": the buff group has an initializeFrame")
    check(type(longbuff_options.initializeFrame) == "function", label .. ": the long-buff group has an initializeFrame")
    check(type(debuff_options.initializeFrame) == "function", label .. ": the debuff group has an initializeFrame")
    eq(buff_options.candidateFilters.maxDuration, 181, label .. ": buff maxDuration is 181 (hides permanent auras; >180 so the 180 s Forever Battle Shout paints)")
    eq(longbuff_options.candidateFilters.maxDuration, 7200, label .. ": long-buff maxDuration is 7200 (admits exactly-7200 s flasks under the strict-> filter)")
    eq(debuff_options.candidateFilters.maxDuration, nil, label .. ": the debuff group has NO maxDuration")
    check(type(buff_options.candidateFilters.includeSpellIDs) == "table", label .. ": buff includeSpellIDs is a set")
    check(buff_options.candidateFilters.includeSpellIDs[7384] == true, label .. ": buff includeSpellIDs is keyed by id")
    eq(buff_options.candidateFilters.includeSpellIDs[1], nil, label .. ": includeSpellIDs is a map, not an array")
    eq(buff_options.layout.elementWidth, 25, label .. ": buff element width is the default 25")
    eq(buff_options.layout.elementHeight, 20, label .. ": buff element height is the default 20")
    eq(buff_options.layout.elementSpacing, 2, label .. ": buff element spacing is the default 2")
    eq(debuff_options.layout.elementWidth, 25, label .. ": debuff element width is 25")
    eq(debuff_options.layout.elementHeight, 20, label .. ": debuff element height is 20")
    eq(debuff_options.layout.elementSpacing, 2, label .. ": debuff element spacing is 2")
    eq(longbuff_options.layout.elementWidth, 25, label .. ": long-buff element width is 25")
    eq(longbuff_options.layout.elementHeight, 20, label .. ": long-buff element height is 20")
    eq(longbuff_options.layout.elementSpacing, 2, label .. ": long-buff element spacing is 2")
    eq(buff_options.sortMethod, h.env.AuraContainerSortMethod.Expiration, label .. ": buffs sort by expiration")
    eq(buff_options.sortDirection, h.env.AuraContainerSortDirection.Normal, label .. ": buffs sort normal")
    eq(longbuff_options.sortMethod, h.env.AuraContainerSortMethod.Expiration, label .. ": long buffs sort by expiration")
    eq(debuff_options.sortMethod, h.env.AuraContainerSortMethod.Expiration, label .. ": debuffs sort by expiration")
    eq(buffs.calls.SetEnabled or 0, 1, label .. ": the buff container is enabled once")
    eq(longbuffs.calls.SetEnabled or 0, 1, label .. ": the long-buff container is enabled once")
    eq(debuffs.calls.SetEnabled or 0, 1, label .. ": the debuff container is enabled once")
    eq(buffs.flow_anchor, "BOTTOMLEFT", label .. ": the buff row flow-anchors bottom-left")
    eq(longbuffs.flow_anchor, "BOTTOMLEFT", label .. ": the long-buff row flow-anchors bottom-left")
    eq(debuffs.flow_anchor, "BOTTOMLEFT", label .. ": the debuff row flow-anchors bottom-left")
    check(buffs.grow_direction ~= nil and buffs.grow_direction[1] == 1 and buffs.grow_direction[2] == -1,
        label .. ": the buff row grows right/down")
    check(longbuffs.grow_direction ~= nil and longbuffs.grow_direction[1] == 1 and longbuffs.grow_direction[2] == -1,
        label .. ": the long-buff row grows right/down")
    check(debuffs.grow_direction ~= nil and debuffs.grow_direction[1] == 1 and debuffs.grow_direction[2] == -1,
        label .. ": the debuff row grows right/down")
    check(buffs.shown == true, label .. ": the buff row is shown out of combat with a visible bar")
    check(longbuffs.shown == true, label .. ": the long-buff row is shown out of combat with a visible bar")
    check(debuffs.shown == true, label .. ": the debuff row is shown out of combat with a visible bar")
    eq(buffs.calls.SetFrameStrata or 0, 0, label .. ": the container sets no explicit frame strata")
    eq(buffs.strata, nil, label .. ": the container strata stays the client default")
    -- The placeholder size the client replaces through its own layout pass.
    eq(buffs.calls.SetSize or 0, 1, label .. ": the buff container is sized once at creation")
end

do
    local h = boot({})
    eq(h.init_ok, true, "happy path: init does not throw")
    eq(h.inited, true, "happy path: init returns true")
    check(type(h.A) == "table", "happy path: the module namespace exists")
    assert_happy_path(h, "happy path")
    eq(h.A.state.ready, true, "happy path: state.ready is true")
    eq(h.A.state.attempts, 1, "happy path: one creation attempt")
    eq(h.A.state.error, nil, "happy path: no error recorded")

    -- Idempotence: a second init creates nothing, registers nothing and does not bump
    -- the attempt counter.
    local frames_before, events_before = #h.created, #h.events
    local groups_before = count_calls(h, "AddAuraGroup")
    eq(h.A.init(h.ST), true, "idempotent: a second init still answers true")
    eq(#h.created, frames_before, "idempotent: a second init creates no frames")
    eq(#h.events, events_before, "idempotent: a second init registers no events")
    eq(count_calls(h, "AddAuraGroup"), groups_before, "idempotent: a second init adds no aura group")
    eq(h.A.state.attempts, 1, "idempotent: a second init does not count an attempt")
end

-- Two inits through a second entry point after a state reset cannot double-create the
-- named frames either: init is the only creator, and it is idempotent by state.
do
    local h = boot({})
    local before = #h.created
    for _ = 1, 5 do h.A.init(h.ST) end
    eq(#h.created, before, "idempotence under repeated calls: no frame growth")
end

--=========================================================================================
-- 3. Source discipline: native only, no aura-data code, no SuperSwingTimer names
--=========================================================================================
do
    local source = read_source("aura_icons.lua")
    check(not source:find("UnitAura", 1, true),
        "source: no UnitAura reference (it does not exist on Forever and must never be called)")
    check(not source:find("C_UnitAuras", 1, true),
        "source: no C_UnitAuras reference (native containers only; zero aura-data reads)")
    check(not source:find("AuraData", 1, true),
        "source: no AuraData field read anywhere")
    check(not source:find("GetPlayerAuraBySpellID", 1, true),
        "source: no GetPlayerAuraBySpellID (RequiresNonSecretAura)")
    for _, token in ipairs({
        "ns.isForever", "ns.hasAuraContainer", "ns.foreverAura", "ns.mhBar",
        "ns.rangedBar", "ns.WrapLegacyIconUpdaters", "ns.DB_DEFAULTS",
        "showWarriorBuffIcons", "DEBUFF_BARS_BY_CLASS",
    }) do
        check(not source:find(token, 1, true),
            "source: no SuperSwingTimer-only name '" .. token .. "'")
    end
    check(source:find("FOREVER", 1, true) ~= nil, "source: the Forever gate is visible in the module")
end

--=========================================================================================
-- 4. Per-class includeSpellIDs: exact sets, shared/racial merge, no leak, purity
--=========================================================================================
eq(#EXPECTED_SHARED, 36, "reference: shared buff ids (5 raid haste + 19 weapon/trinket/potion procs + 12 Forever potion auras)")
do
    local h = new_harness({})
    check(type(h.A.BUFFS) == "table" and type(h.A.DEBUFFS) == "table",
        "lists: the module publishes BUFFS and DEBUFFS")
    same_set(h.A.SHARED, EXPECTED_SHARED, "lists: A.SHARED equals the documented shared set")
    -- Consumable aura ids (steer 2026-12-13): the DB2-verified Forever potion
    -- BUFF spells ride the shared row so the buff duration shows; the item
    -- use/energize spells are never aura ids (healing/healthstone grant no
    -- aura; Rage/Great Rage are instant - only Mighty Rage 17528 applies one).
    local shared_set = set_of(h.A.SHARED)
    for _, id in ipairs({ 1251919, 1251922, 1251923, 1251924, 1251931, 1251932,
                          1251933, 1251935, 1251936, 1251937, 1251938, 1251940, 17528 }) do
        eq(shared_set[id], 1, "potion aura: shared buff list carries aura spell " .. id)
    end
    eq(shared_set[6612], nil, "potion aura: Rage energize spell is not an aura id")
    eq(shared_set[6613], nil, "potion aura: Great Rage energize spell is not an aura id")
    local racial_keys = 0
    for _ in pairs(h.A.RACIAL or {}) do racial_keys = racial_keys + 1 end
    eq(racial_keys, 18, "lists: A.RACIAL has the eighteen documented race keys")
    for _, class in ipairs(CLASSES) do
        eq(#(h.A.BUFFS[class] or {}), EXPECTED_COUNTS.buffs[class],
            "lists: " .. class .. " buff count matches the reference")
        eq(#(h.A.DEBUFFS[class] or {}), EXPECTED_COUNTS.debuffs[class],
            "lists: " .. class .. " debuff count matches the reference")
        same_set(h.A.BUFFS[class], EXPECTED_BUFFS[class],
            "lists: " .. class .. " buff ids are exactly the reference's")
        same_set(h.A.DEBUFFS[class], EXPECTED_DEBUFFS[class],
            "lists: " .. class .. " debuff ids are exactly the reference's")
    end
end

-- 2.2.8 P1 ids (bench/buildout228_dedupe_auras_2026-12-13.md): each id sits in the
-- correct class+tier row. The exact-set pins above already entail these; the named
-- checks keep a future drift readable. Battle Shout rides the buff cap: the client
-- filter excludes `duration > maxDuration or duration == 0` (origin/forever
-- Blizzard_AuraContainerUtil.lua), so a non-nil cap keeps permanent talent records
-- hidden at any value and 181 admits the 180 s Forever shout with margin.
do
    local h = new_harness({})
    local function has(list, id) return (set_of(list))[id] == 1 end
    check(has(h.A.DEBUFFS.ROGUE, 1325758), "P1: Death Mark r4 aura 1325758 is a rogue debuff")
    check(has(h.A.DEBUFFS.ROGUE, 1316709), "P1: Death Mark talent record 1316709 is a rogue debuff (harmless if not an aura)")
    check(has(h.A.BUFFS.DRUID, 9913), "P1: Prowl 9913 is a druid buff")
    check(has(h.A.BUFFS.PALADIN, 25780) == false, "P1 follow-up: Righteous Fury 25780 is NOT in the short paladin list (1800 s > 181 cap)")
    check(has(h.A.build_longbuff_list("PALADIN"), 25780), "P1 follow-up: Righteous Fury 25780 is a paladin LONG buff")
    check(has(h.A.DEBUFFS.PALADIN, 21183), "P1: JotC max rank 21183 is a paladin debuff")
    -- Battle Shout moved to Class Tools (2026-12-17 operator call): no rank of
    -- the shout may reappear in the aura buff row (single owner per signal).
    for _, id in ipairs({ 6673, 5242, 6192, 11549, 11550, 11551, 25289, 2048, 47436 }) do
        check(has(h.A.BUFFS.WARRIOR, id) == false, "P2 ownership: Battle Shout id " .. id .. " is NOT a warrior aura buff (Class Tools owns it)")
    end
    check(has(h.A.DEBUFFS.WARRIOR, 25208) and has(h.A.DEBUFFS.WARRIOR, 47465),
        "P1 coverage: the class Rend ranks 25208/47465 are warrior debuffs")
    check(has(h.A.DEBUFFS.SHAMAN, 25457), "P1 coverage: the class Flame Shock rank 25457 is a shaman debuff")
    eq(h.A.BUFF_MAX_DURATION, 181, "P1 cap: BUFF_MAX_DURATION is 181")
    check(h.A.BUFF_MAX_DURATION > 180, "P1 cap: the cap exceeds the 180 s Forever Battle Shout duration")
    eq(h.A.ROWS.buffs.max_duration, h.A.BUFF_MAX_DURATION, "P1 cap: the buff row carries the cap (non-nil keeps permanents hidden)")
    eq(h.A.ROWS.debuffs.max_duration, nil, "P1 cap: the debuff row stays uncapped")
end

-- 27019 (the TBC Serpent Sting rank) is excluded everywhere; 25295 is the Forever rank.
do
    local h = new_harness({})
    local found = false
    for _, class in ipairs(CLASSES) do
        if (set_of(h.A.DEBUFFS[class]))[27019] then found = true end
        if (set_of(h.A.BUFFS[class]))[27019] then found = true end
    end
    eq(found, false, "27019: the TBC-only rank never appears in any list")
    check((set_of(h.A.DEBUFFS.HUNTER))[25295] == 1, "27019: the Forever Serpent Sting rank 25295 is present")
    -- The removed druid ids must stay out (reference §4.5).
    for _, removed in ipairs({ 33876, 33878, 16857 }) do
        check((set_of(h.A.DEBUFFS.DRUID))[removed] == nil,
            "removed: druid " .. removed .. " is never in the debuff list")
        check((set_of(h.A.BUFFS.DRUID))[removed] == nil,
            "removed: druid " .. removed .. " is never in the buff list")
    end
end

-- Stance ids never leak into either row, and neither row carries the other's tier.
do
    local h = new_harness({})
    for _, class in ipairs(CLASSES) do
        local buffs, debuffs = set_of(h.A.BUFFS[class]), set_of(h.A.DEBUFFS[class])
        for _, stance in ipairs(STANCE_IDS) do
            check(buffs[stance] == nil and debuffs[stance] == nil,
                "stance segregation: " .. class .. " does not carry stance id " .. stance)
        end
    end
end

-- The buff/debuff overlap is exactly the documented 18 new-ability candidates, per class.
do
    local h = new_harness({})
    for _, class in ipairs(CLASSES) do
        local buffs, debuffs = set_of(h.A.BUFFS[class]), set_of(h.A.DEBUFFS[class])
        local overlap = {}
        for id in pairs(buffs) do
            if debuffs[id] then overlap[#overlap + 1] = id end
        end
        local expected = {}
        for id in pairs(CANDIDATES_BY_CLASS[class]) do expected[#expected + 1] = id end
        same_set(overlap, expected,
            "overlap: " .. class .. " buff/debuff overlap is exactly the merged candidates")
    end
end

-- Container creation: exact includeSpellIDs sets (class + shared + racial), per class.
do
    local racial_id = 20600 -- Human / Perception
    for _, class in ipairs(CLASSES) do
        local h = boot({ class = class, race_file = "Human", race_localized = "Human" })
        eq(h.inited, true, "class " .. class .. ": init succeeds")
        local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
        local longbuffs = find_frame(h, "SwedgeTimerAuraIconsLongBuffs")
        local debuffs = find_frame(h, "SwedgeTimerAuraIconsDebuffs")
        if buffs == nil or longbuffs == nil or debuffs == nil then
            check(false, "class " .. class .. ": all three containers exist")
        else
            local want_buffs = deep_copy(EXPECTED_BUFFS[class])
            for _, id in ipairs(EXPECTED_SHARED) do want_buffs[#want_buffs + 1] = id end
            want_buffs[#want_buffs + 1] = 20600
            want_buffs[#want_buffs + 1] = 1259718
            same_set(buffs.groups.buffs.options.candidateFilters.includeSpellIDs and
                (function()
                    local list = {}
                    for id in pairs(buffs.groups.buffs.options.candidateFilters.includeSpellIDs) do
                        list[#list + 1] = id
                    end
                    return list
                end)() or {}, want_buffs,
                "class " .. class .. ": buff includeSpellIDs = class + shared + racial")
            same_set(debuffs.groups.debuffs.options.candidateFilters.includeSpellIDs and
                (function()
                    local list = {}
                    for id in pairs(debuffs.groups.debuffs.options.candidateFilters.includeSpellIDs) do
                        list[#list + 1] = id
                    end
                    return list
                end)() or {}, EXPECTED_DEBUFFS[class],
                "class " .. class .. ": debuff includeSpellIDs = the class list only")
            local want_longbuffs = deep_copy(EXPECTED_SHARED_LONG)
            for _, id in ipairs(EXPECTED_LONG_CLASS[class] or {}) do want_longbuffs[#want_longbuffs + 1] = id end
            same_set(longbuffs.groups.longbuffs.options.candidateFilters.includeSpellIDs and
                (function()
                    local list = {}
                    for id in pairs(longbuffs.groups.longbuffs.options.candidateFilters.includeSpellIDs) do
                        list[#list + 1] = id
                    end
                    return list
                end)() or {}, want_longbuffs,
                "class " .. class .. ": long-buff includeSpellIDs = shared flask/elixir set + this class's long buffs")
            eq(longbuffs.groups.longbuffs.options.maxFrameCount, 16,
                "class " .. class .. ": long-buff maxFrameCount = min(list, 16)")
            for _, id in ipairs(want_longbuffs) do
                check(buffs.groups.buffs.options.candidateFilters.includeSpellIDs[id] == nil,
                    "class " .. class .. ": long-buff id " .. id .. " never paints on the short row")
            end
            eq(buffs.groups.buffs.options.maxFrameCount, math.min(#want_buffs, 16),
                "class " .. class .. ": buff maxFrameCount = min(list, 16)")
            eq(debuffs.groups.debuffs.options.maxFrameCount, math.min(#EXPECTED_DEBUFFS[class], 16),
                "class " .. class .. ": debuff maxFrameCount = min(list, 16)")
            -- No cross-class leak: the other classes' signature ids never appear.
            for _, other in ipairs(CLASSES) do
                if other ~= class then
                    check(buffs.groups.buffs.options.candidateFilters.includeSpellIDs[SIGNATURE_BUFFS[other]] == nil,
                        "no leak: " .. class .. " buff set excludes " .. other .. "'s signature")
                    check(debuffs.groups.debuffs.options.candidateFilters.includeSpellIDs[SIGNATURE_DEBUFFS[other]] == nil,
                        "no leak: " .. class .. " debuff set excludes " .. other .. "'s signature")
                end
            end
            -- Shared ids never appear in the debuff row; racial ids never either.
            check(debuffs.groups.debuffs.options.candidateFilters.includeSpellIDs[2825] == nil,
                "merge rule: shared ids are buff-only")
            check(debuffs.groups.debuffs.options.candidateFilters.includeSpellIDs[racial_id] == nil,
                "merge rule: racial ids are buff-only")
            check(buffs.groups.buffs.options.candidateFilters.includeSpellIDs[27019] == nil,
                "merge rule: the TBC-only id never reaches the client set")
        end
    end
end

-- Racial merge: file token first, localized name second, both keys for Undead, unknown
-- races add nothing, and the class arrays stay pure (the merge never mutates them).
do
    local h = new_harness({})
    same_set(h.A.racial_ids("Orc"), { 20572, 33697, 33702, 23234, 1299026 }, "racial: Orc -> Blood Fury + Shatter Curse aura")
    same_set(h.A.racial_ids("Troll"), { 26297, 20554, 26635, 20555, 20557, 20558 }, "racial: Troll -> Berserking")
    same_set(h.A.racial_ids("Human"), { 20600, 1259718 }, "racial: Human -> Perception + DB2 Will to Survive")
    same_set(h.A.racial_ids("Dwarf"), { 20594 }, "racial: Dwarf -> Stoneform only (Eureka-Warrior id removed)")
    same_set(h.A.racial_ids("Gnome"), { 20589, 1259812, 1259823 }, "racial: Gnome -> Escape Artist + Eureka!")
    same_set(h.A.racial_ids("Tauren"), { 20549 }, "racial: Tauren -> War Stomp")
    same_set(h.A.racial_ids("NightElf"), { 58984, 20580, 1259799 }, "racial: NightElf -> Shadowmeld + Elune's Light")
    same_set(h.A.racial_ids("Draenei"), { 28880 }, "racial: Draenei -> Gift of the Naaru")
    same_set(h.A.racial_ids("BloodElf"), { 28730 }, "racial: BloodElf -> Arcane Torrent")
    same_set(h.A.racial_ids("Undead"), { 7744 }, "racial: Undead -> Will of the Forsaken only (disproven candidate removed)")
    same_set(h.A.racial_ids("Scourge"), { 7744 }, "racial: Scourge (file token) -> Will of the Forsaken only")
    same_set(h.A.racial_ids("Skyborne"), { 1259705, 1259686, 1259416, 1259707, 1259710 }, "racial: Skyborne -> all actives + both passives")
    same_set(h.A.racial_ids("HighOrderSkyborne"), { 1259705, 1259416, 1259707, 1259710 }, "racial: HighOrderSkyborne -> Read Leyline / Walk on Air / passives")
    same_set(h.A.racial_ids("WindshaperSkyborne"), { 1259686, 1259688, 1259416, 1259707, 1259710 }, "racial: WindshaperSkyborne -> Skysight + buff / Walk on Air / passives")
    same_set(h.A.racial_ids("Windshaper"), { 1259686, 1259688, 1259416, 1259707, 1259710 }, "racial: Windshaper (bare token) -> Skysight + buff / Walk on Air / passives")
    -- Disproven ids are carried in NO aura racial list (DB2 verdicts).
    for token, list in pairs(h.A.RACIAL) do
        local present = {}
        for _, id in ipairs(list) do present[id] = true end
        check(present[59752] == nil and present[1259821] == nil and present[1259719] == nil,
            "racial hygiene: aura list " .. tostring(token) .. " carries no disproven id")
        check(not (token == "Dwarf" and present[1259813]),
            "racial hygiene: Dwarf aura list carries no Eureka-Warrior id")
    end
    same_set(h.A.racial_ids("Worgen"), {}, "racial: an unknown race adds nothing")
    same_set(h.A.racial_ids(nil), {}, "racial: nil is harmless")
    same_set(h.A.racial_ids(42), {}, "racial: a non-string token is harmless")

    local before = deep_copy(h.A.BUFFS.WARRIOR)
    local list = h.A.build_buff_list("WARRIOR", "Scourge", "Undead")
    same_set(h.A.BUFFS.WARRIOR, before, "purity: build_buff_list never mutates the class array")
    check((set_of(list))[7744] == 1, "purity: the merged list carries the racial id once")
    check((set_of(list))[2825] == 1, "purity: the merged list carries each shared id once")
    same_set(h.A.build_debuff_list("WARRIOR"), EXPECTED_DEBUFFS.WARRIOR,
        "purity: build_debuff_list is the class list only")
    local want_unknown = deep_copy(EXPECTED_SHARED)
    want_unknown[#want_unknown + 1] = 20600
    want_unknown[#want_unknown + 1] = 1259718
    same_set(h.A.build_buff_list("MAGE", "Human", "Human"), want_unknown,
        "purity: an unknown class gets shared + racial, never another class's list")
    same_set(h.A.build_debuff_list("MAGE"), {}, "purity: an unknown class has an empty debuff list")
end

-- player_racial_ids(): reads UnitRace, file token first, localized fallback, secret-safe.
do
    local h = new_harness({})
    h.race_file, h.race_localized = "Scourge", "Undead"
    same_set(h.A.player_racial_ids(), { 7744 }, "player racial: Scourge/Undead resolves")
    h.race_file, h.race_localized = "Unknown", "Troll"
    same_set(h.A.player_racial_ids(), { 26297, 20554, 26635, 20555, 20557, 20558 },
        "player racial: unknown file token falls back to the localized name")
    h.race_file, h.race_localized = "Unknown", "Unknown"
    same_set(h.A.player_racial_ids(), {}, "player racial: an unknown race adds nothing")
    h.unit_race_raises = true
    same_set(h.A.player_racial_ids(), {}, "player racial: a throwing UnitRace is harmless")
    h.unit_race_raises = false
    h.race_file, h.race_localized = SECRET, SECRET
    same_set(h.A.player_racial_ids(), {}, "player racial: a secret race token adds nothing (never indexed)")
    local h2 = new_harness({})
    h2.env.UnitRace = nil
    same_set(h2.A.player_racial_ids(), {}, "player racial: a client without UnitRace is harmless")
end

-- Race-token rebuild (2026-12-13, audit G13): lists latched while UnitRace is
-- secret/absent gain the racial merge when tokens become readable, with no
-- churn while stable and never a rebuild INTO secret.
do
    local function buffs_set(h)
        return set_of(h.A.state.lists.buffs)
    end
    local function live_buff_ids(h)
        local container = h.A.state.rows.buffs.container
        local group = container and container.groups[h.A.ROWS.buffs.group]
        local filters = group and group.options and group.options.candidateFilters
        return filters and filters.includeSpellIDs or {}
    end

    -- Secret at init -> readable: racial ids appear without reload, and the
    -- rebuilt buff container (hide + recreate; no RemoveAuraGroup exists)
    -- carries them in its securecopied includeSpellIDs.
    local h = boot({ race_file = SECRET, race_localized = SECRET })
    eq(h.A.state.race_rebuilds, 0, "R4: race_rebuilds starts at 0 (diag producer counts rebuilds only)")
    eq(h.inited, true, "race rebuild: secret-at-init still inits (class+shared lists)")
    eq(buffs_set(h)[20572], nil, "race rebuild: secret-at-init lists lack Blood Fury")
    eq(h.A.race_rebuild_pending(), false, "race rebuild: no rebuild pending while secret")
    local old_container = h.A.state.rows.buffs.container
    local groups_before = count_calls(h, "AddAuraGroup")
    h.race_file, h.race_localized = "Orc", "Orc"
    eq(h.A.race_rebuild_pending(), true, "race rebuild: readable transition is pending")
    h.A.maintain(h.ST)
    eq(h.A.state.race_rebuilds, 1, "R4: a successful race rebuild increments race_rebuilds (diag producer)")
    eq(buffs_set(h)[20572], 1, "race rebuild: Blood Fury appears after transition, no reload")
    eq(live_buff_ids(h)[20572], true, "race rebuild: live container includeSpellIDs carries Blood Fury")
    check(h.A.state.rows.buffs.container ~= old_container, "race rebuild: buff container recreated")
    eq(old_container.shown, false, "race rebuild: stale buff container hidden")
    check(count_calls(h, "AddAuraGroup") > groups_before, "race rebuild: group re-added with new filters")
    eq(h.A.race_rebuild_pending(), false, "race rebuild: settled after rebuild (no loop)")

    -- Readable at init: no churn on repeated maintain passes.
    local h2 = boot({ race_file = "Orc", race_localized = "Orc" })
    eq(buffs_set(h2)[20572], 1, "race rebuild: readable-at-init lists carry Blood Fury")
    local list_before = h2.A.state.lists.buffs
    local groups2 = count_calls(h2, "AddAuraGroup")
    pass(h2)
    pass(h2)
    eq(h2.A.state.race_rebuilds, 0, "R4: readable-at-init + stable tokens never count a rebuild")
    eq(h2.A.state.lists.buffs, list_before, "race rebuild: stable tokens never rebuild (same table)")
    eq(count_calls(h2, "AddAuraGroup"), groups2, "race rebuild: stable tokens add no aura group")

    -- Readable -> secret (combat identity restriction): keep the built list.
    h2.race_file, h2.race_localized = SECRET, SECRET
    pass(h2)
    eq(buffs_set(h2)[20572], 1, "race rebuild: transitioning INTO secret keeps the readable list")
    eq(h2.A.state.race_rebuilds, 0, "R4: never rebuilds into secret, so the counter does not move")
    eq(h2.A.race_rebuild_pending(), false, "race rebuild: secret current is never pending")

    -- Canonical Berserking ladder (standalone-load fallback literal here;
    -- in-game this table IS utility_hud's UH.BERSERKING_IDS - pinned there).
    same_set(h.A.racial_ids("Troll"), { 20554, 26297, 26635, 20555, 20557, 20558 },
        "berserking: aura Troll ladder equals the canonical union set")
    same_set(h.A.racial_ids("WindshaperSkyborne"), { 1259686, 1259688, 1259416, 1259707, 1259710 },
        "skyborne: aura Windshaper set = Skysight + Elemental Blessing buff / Walk on Air / both passives")
end

-- Fail closed: a class with no list creates NOTHING (not even the driver), and never
-- shows another class's auras.
do
    local h = new_harness({ class = "MAGE" })
    h.ST.db.profile.MAGE = {}
    eq(h.A.init(h.ST), false, "no class list: init answers false")
    eq(#h.created, 0, "no class list: zero frames")
    eq(h.container_attempts, 0, "no class list: no AuraContainer attempt")
    eq(h.A.state.no_class_list, true, "no class list: the reason is recorded (fail closed)")
    eq(#h.events, 0, "no class list: no event")
end

--=========================================================================================
-- 5. Native-only + secrecy: identical behaviour in both secrecy states, zero reads
--=========================================================================================
do
    local secret_on = boot({})
    secret_on.aura_secret = true
    local secret_off = boot({})

    eq(secret_on.aura_reads, 0, "secrecy: zero aura-data reads while auras are secret")
    eq(secret_off.aura_reads, 0, "secrecy: zero aura-data reads while auras are readable")
    eq(secret_on.secret_predicate_calls, 0,
        "secrecy: init never consults the secrecy predicate (the native path is secrecy-agnostic)")
    eq(secret_off.secret_predicate_calls, 0, "secrecy: same on the readable client")

    local function buff_set(h)
        local list = {}
        for id in pairs(find_frame(h, "SwedgeTimerAuraIconsBuffs").groups.buffs.options.candidateFilters.includeSpellIDs) do
            list[#list + 1] = id
        end
        return list
    end
    local function debuff_set(h)
        local list = {}
        for id in pairs(find_frame(h, "SwedgeTimerAuraIconsDebuffs").groups.debuffs.options.candidateFilters.includeSpellIDs) do
            list[#list + 1] = id
        end
        return list
    end
    same_set(buff_set(secret_on), buff_set(secret_off),
        "secrecy: the buff id set is identical in both states")
    same_set(debuff_set(secret_on), debuff_set(secret_off),
        "secrecy: the debuff id set is identical in both states")
    eq(find_frame(secret_on, "SwedgeTimerAuraIconsDebuffs").groups.debuffs.filter, "HARMFUL|PLAYER",
        "secrecy: the own-caster filter is identical in both states")

    -- The predicate feeds diagnostics only; it is fail-closed and never throws.
    eq(secret_on.A.aura_data_secret(), true, "secrecy: diagnostics reports the secret state")
    eq(secret_off.A.aura_data_secret(), false, "secrecy: diagnostics reports the readable state")
    secret_off.secret_raises = true
    eq(secret_off.A.aura_data_secret(), true, "secrecy: a throwing predicate fails closed")
    local no_secrets = new_harness({})
    no_secrets.env.C_Secrets = nil
    eq(no_secrets.A.aura_data_secret(), nil, "secrecy: a client without C_Secrets answers nil")
    check(no_secrets.A.diagnostics().aura_secret == nil, "secrecy: diagnostics carries the nil answer")
end

--=========================================================================================
-- 6. Placement: topmost VISIBLE bar, plain geometry only
--=========================================================================================
local buffs_row, debuffs_row
local function rows(h)
    return find_frame(h, "SwedgeTimerAuraIconsBuffs"), find_frame(h, "SwedgeTimerAuraIconsDebuffs")
end
local function clear_calls(h)
    for index = 1, #h.created do
        h.created[index].calls = {}
        h.created[index].layout_calls = {}
    end
    h.bar_top_reads = 0
    h.enumeration_reads = 0
end
local function point_of(frame)
    return frame.points[1]
end

do
    local h = boot({})
    -- The shipped aura row is a hunter feature; pin the hunter fallback (15 px) and the
    -- hunter widget anchor in this block.
    h.ST.player_class = "HUNTER"
    h.ST.db.profile.HUNTER = h.class_db
    h.A.anchor(h.ST, true)
    buffs_row, debuffs_row = rows(h)
    local buff_point, debuff_point = point_of(buffs_row), point_of(debuffs_row)
    check(buff_point ~= nil and debuff_point ~= nil, "anchor: both rows are anchored")
    eq(debuff_point.point, "BOTTOM", "anchor: the debuff row BOTTOM")
    eq(debuff_point.relative, h.bars.ranged, "anchor: the debuff row anchors to the topmost visible bar (ranged)")
    eq(debuff_point.relative_point, "TOP", "anchor: ... at that bar's TOP")
    eq(debuff_point.x, 0, "anchor: no horizontal nudge")
    eq(debuff_point.y, 37, "anchor: no visible cast bar means 22 + default cast height (15) = 37 px above the ranged bar (2026-12-17: BAR_GAP 6->4)")
    eq(buff_point.relative, h.bars.ranged, "anchor: the buff row uses the same topmost bar")
    eq(buff_point.y, 73, "anchor: the buff row reserves the debuff band above the 37 px gap (16px clearance)")
    eq(h.container_geometry_reads, 0, "anchor: the containers are NEVER measured")
    eq(h.enumeration_reads, 0, "anchor: no aura-frame enumeration on a plain pass")

    -- The hunter Auto Shot cast bar / Rapid Fire / target warning is the anchor when its
    -- plain GetTop is above the topmost swing bar, so the aura row cannot cover it
    -- (operator screenshot 2026-11-09). Also verify st.hunter_ui (the live namespace) works
    -- when ST.hunter_ui is nil.
    clear_calls(h)
    h.st.hunter_ui = {
        cast_frame = { IsShown = function() return true end, GetTop = function() return 900 end },
        rapid_fire_bar = { IsShown = function() return true end, GetTop = function() return 920 end },
        target_warning = { IsShown = function() return true end, GetTop = function() return 930 end },
    }
    h.A.anchor(h.ST, true)
    eq(point_of(debuffs_row).relative, h.st.hunter_ui.target_warning,
        "anchor: the debuff row rides the highest hunter widget on st.hunter_ui (target warning)")
    eq(point_of(debuffs_row).y, 10,
        "anchor: the debuff row adds the explicit hunter clearance (BAR_GAP 4 + HUNTER_GAP 6)")
    eq(point_of(buffs_row).relative, h.st.hunter_ui.target_warning,
        "anchor: the buff row uses the same hunter anchor")
    eq(point_of(buffs_row).y, 46,
        "anchor: the buff row stacks above the debuff band")
    eq(h.container_geometry_reads, 0,
        "anchor: anchoring to the hunter widget never measures an aura container")
    -- A hidden cast bar falls back to the exact cast-stack reserve: 22 + height.
    -- (2 gap + 8 strip + 2 stack + height + 4 BAR_GAP + 6 HUNTER_GAP).
    h.st.hunter_ui.cast_frame.IsShown = function() return false end
    h.st.hunter_ui.rapid_fire_bar.IsShown = function() return false end
    h.st.hunter_ui.target_warning.IsShown = function() return false end
    h.A.anchor(h.ST, true)
    eq(point_of(debuffs_row).relative, h.bars.ranged,
        "anchor: a hidden cast bar falls back to the ranged bar")
    eq(point_of(debuffs_row).y, 37, "anchor: the fallback is 22 + cast height (15) = 37 px")
    -- Window strip face (2026-12-17 jumping fix): the cast frame is SHOWN but
    -- in its thin Auto Shot window geometry; it must never anchor the rows -
    -- the idle reserve already covers the strip, so the row holds position.
    h.st.hunter_ui.cast_frame.IsShown = function() return true end
    h.st.hunter_ui.cast_is_window_face = true
    h.A.anchor(h.ST, true)
    eq(point_of(debuffs_row).relative, h.bars.ranged,
        "anchor: the window strip face does NOT anchor the rows (no hop on Auto Shot window)")
    eq(point_of(debuffs_row).y, 37, "anchor: window face keeps the exact reserve offset")
    h.st.hunter_ui.cast_is_window_face = nil
    h.st.hunter_ui.cast_frame.IsShown = function() return false end
    h.A.anchor(h.ST, true)
    -- Tall cast bar (28 px): the reserve must grow with the option (no overlap).
    h.class_db.hunter_cast_bar_height = 28
    h.A.anchor(h.ST, true)
    eq(point_of(debuffs_row).y, 50, "anchor: a 28 px cast bar raises the idle reserve to 50 px")
    eq(h.A.hunter_idle_reserve(h.class_db), 50, "anchor: helper returns 22 + 28")
    -- Review fix: the shipped AceConfig range is 6..40 (option_tables.lua) and
    -- hunter_ui clamps to the same bounds, so the reserve must NOT clamp at 28.
    h.class_db.hunter_cast_bar_height = 40
    eq(h.A.hunter_idle_reserve(h.class_db), 62, "anchor: a 40 px cast bar (AceConfig max) reserves 62 px")
    h.class_db.hunter_cast_bar_height = 6
    eq(h.A.hunter_idle_reserve(h.class_db), 28, "anchor: a 6 px cast bar (AceConfig min) reserves 28 px")
    -- Out-of-range/garbage values clamp to the same 6..40 bounds.
    h.class_db.hunter_cast_bar_height = 999
    eq(h.A.hunter_idle_reserve(h.class_db), 62, "anchor: an oversized height clamps to 40")
    h.class_db.hunter_cast_bar_height = 0
    eq(h.A.hunter_idle_reserve(h.class_db), 28, "anchor: a zero height clamps to 6")
    h.class_db.hunter_cast_bar_height = 15
    h.A.anchor(h.ST, true)
    h.st.hunter_ui = nil
    h.A.anchor(h.ST, true)
    eq(point_of(debuffs_row).relative, h.bars.ranged,
        "anchor: removing the hunter widgets restores the swing-bar anchor")
    eq(point_of(debuffs_row).y, 37, "anchor: the hunter fallback gap stays 22 + height (37 px)")
    clear_calls(h)

    -- Ranged hidden -> the row does NOT hop: the anchor rule reads the highest
    -- BUILT bar's stable frame, never the activity-gated IsShown (v2.3.0 fix for
    -- the operator's "auras jumping" report). A hidden bar keeps its band.
    clear_calls(h)
    h.bars.ranged.visible = false
    pass(h)
    eq(point_of(debuffs_row).relative, h.bars.ranged,
        "anchor: hiding the ranged bar does NOT move the row (no jump on the activity gate)")
    eq(buffs_row.calls.SetPoint, nil, "anchor: no re-point on a visibility flip (buff)")
    eq(debuffs_row.calls.SetPoint, nil, "anchor: no re-point on a visibility flip (debuff)")

    -- Unchanged geometry -> the pass is idempotent (no SetPoint at all).
    clear_calls(h)
    pass(h)
    eq(buffs_row.calls.SetPoint, nil, "anchor: an unchanged pass re-points nothing (buff)")
    eq(debuffs_row.calls.SetPoint, nil, "anchor: an unchanged pass re-points nothing (debuff)")

    -- A bar MOVE re-anchors (drag / layout policy / UI scale).
    clear_calls(h)
    h.bars.mainhand.top = h.bars.mainhand.top + 100
    pass(h)
    eq(buffs_row.calls.SetPoint, 1, "anchor: a bar move re-anchors the buff row")
    eq(debuffs_row.calls.SetPoint, 1, "anchor: a bar move re-anchors the debuff row")

    -- Every bar hidden -> rows STAY up on the stable stack (the 2026-11-14 report:
    -- the rows vanished whenever no bar was shown).
    h.bars.mainhand.visible = false
    h.bars.offhand.visible = false
    clear_calls(h)
    pass(h)
    eq(buffs_row.shown, true, "anchor: with every bar hidden the buff row STAYS up")
    eq(debuffs_row.shown, true, "anchor: with every bar hidden the debuff row STAYS up")
    eq(point_of(debuffs_row).relative, h.bars.mainhand,
        "anchor: the hunter falls back to the mainhand frame at the same band")
    eq(point_of(debuffs_row).y, 37, "anchor: the fallback keeps the hunter cast-stack reserve")
    eq(point_of(buffs_row).relative, h.bars.mainhand,
        "anchor: the buff row rides the same anchor frame")

    -- A lazy hand (no frame yet) is skipped, not an error: restore the full stack.
    h.bars.mainhand.visible = true
    h.bars.mainhand.top = 400
    h.bars.ranged.visible = true
    h.bars.offhand = nil
    local ok = pcall(pass, h)
    eq(ok, true, "anchor: a nil bar frame for an unbuilt hand is skipped without throwing")
    eq(point_of(buffs_row).relative, h.bars.ranged, "anchor: the remaining bars still resolve the top")
    eq(h.container_geometry_reads, 0, "anchor: still no container measurement")
end

-- Non-hunter placement (2026-11-14 operator: "make sure they work above mh bar for other
-- classes"). The anchor rule reads the highest BUILT bar's stable frame (v2.3.0: the
-- activity-gated IsShown is never read, so a show/hide flip cannot move the rows).
do
    local h = boot({ class = "WARRIOR" })
    local buffs, debuffs = rows(h)
    h.bars.mainhand.visible = false
    h.bars.offhand.visible = false
    h.bars.ranged.visible = false
    clear_calls(h)
    pass(h)
    eq(buffs.shown, true, "non-hunter: rows stay up with every bar hidden")
    eq(point_of(debuffs).relative, h.bars.ranged,
        "non-hunter: the anchor is the highest built bar, visibility ignored")
    eq(point_of(debuffs).y, h.A.BAR_GAP,
        "non-hunter: the debuff row keeps the standard swing-bar gap")
    local height = h.A.option_height(h.class_db)
    eq(point_of(buffs).y, h.A.BAR_GAP + height + h.A.TEXT_CLEARANCE,
        "non-hunter: the buff row still reserves the debuff band")
    -- v2.3.0: the reserved band is 18 px (was 16) -- clears the debuff row's
    -- above-icon duration text AND the buff row's own below-icon duration
    -- bar, which touched/overlapped by 1-2 px at 16.
    eq(h.A.TEXT_CLEARANCE, 16, "v240: TEXT_CLEARANCE ships at 16 px (bar inside icon; below-icon term gone)")
    -- A bar becoming visible changes nothing either (the flip is not a layout event).
    h.bars.mainhand.visible = true
    clear_calls(h)
    pass(h)
    eq(point_of(debuffs).relative, h.bars.ranged,
        "non-hunter: a visibility flip never re-anchors")
    eq(buffs.calls.SetPoint, nil, "non-hunter: no SetPoint on a visibility flip")
end

-- The pure selector: stable geometry only, deterministic tie-break, secret-safe.
do
    local h = new_harness({})
    local bar, top = h.A.topmost_visible_bar(h.ST)
    eq(bar, h.bars.ranged, "selector: the highest built top wins")
    eq(top, 500, "selector: the winning top is returned")
    h.bars.ranged.visible = false
    bar = h.A.topmost_visible_bar(h.ST)
    eq(bar, h.bars.ranged, "selector: a hidden bar is still considered (stable band)")
    h.bars.ranged.top = 100
    h.bars.offhand.top = 400
    h.bars.mainhand.top = 450
    bar = h.A.topmost_visible_bar(h.ST)
    eq(bar, h.bars.mainhand, "selector: the next-highest top wins")
    h.bars.mainhand.top = 400
    bar = h.A.topmost_visible_bar(h.ST)
    eq(bar, h.bars.mainhand, "selector: an exact tie keeps the first hand in class order")
    -- Secret / throwing geometry is skipped, never compared.
    h.bars.ranged.top = SECRET_NUMBER
    h.bars.mainhand.top_raises = true
    h.bars.offhand.top = 700
    local ok, result = pcall(h.A.topmost_visible_bar, h.ST)
    eq(ok, true, "selector: secret/throwing bar geometry never throws")
    eq(result, h.bars.offhand, "selector: secret geometry cannot choose a bar")
end

do
    local h = boot({})
    local buffs_here = rows(h)
    h.bars.ranged.top = SECRET_NUMBER
    h.bars.mainhand.top = 400
    clear_calls(h)
    pass(h)
    eq(point_of(buffs_here).relative, h.bars.mainhand,
        "secret: a secret bar top is skipped and the next plain bar is chosen")
    h.bars.ranged.top = SECRET_NUMBER
    h.bars.mainhand.visible = false
    h.bars.offhand.visible = false
    clear_calls(h)
    pass(h)
    eq(buffs_here.shown, true,
        "secret-only stack: the rows stay up on the plain anchor frame")
    eq(point_of(buffs_here).relative, h.bars.mainhand,
        "secret-only stack: the plain mainhand frame is the stable anchor (a hidden bar keeps its band)")
    eq(h.container_geometry_reads, 0, "secret-only stack: the containers are never measured")
end

--=========================================================================================
-- 7. Options drive layout and visibility; the reserved band collapses
--=========================================================================================
do
    local h = boot({})
    buffs_row, debuffs_row = rows(h)
    eq(h.A.option_enabled(nil), true, "options: nil enabled follows the shipped default (on)")
    eq(h.A.option_enabled({ aura_icons_enabled = false }), false, "options: explicit false disables")
    eq(h.A.option_debuffs(nil), true, "options: nil show_debuffs follows the shipped default (on)")
    eq(h.A.option_size(nil), 25, "options: nil width is the shipped 25")
    eq(h.A.option_size({ aura_icons_size = 30 }), 30, "options: a stored width is honoured")
    eq(h.A.option_size({ aura_icons_size = 1 }), 12, "options: a too-small width clamps to 12")
    eq(h.A.option_size({ aura_icons_size = 500 }), 48, "options: a too-large width clamps to 48")
    eq(h.A.option_height(nil), 20, "options: nil height is the shipped 20")
    eq(h.A.option_height({ aura_icons_height = 28 }), 28, "options: a stored height is honoured")
    eq(h.A.option_height({ aura_icons_height = 1 }), 12, "options: a too-small height clamps to 12")
    eq(h.A.option_height({ aura_icons_height = 500 }), 48, "options: a too-large height clamps to 48")
    eq(h.A.option_spacing(nil), 2, "options: nil spacing is the shipped 2")
    eq(h.A.option_spacing({ aura_icons_spacing = -4 }), 0, "options: negative spacing clamps to 0")
    eq(h.A.option_grow({ aura_icons_grow = "left" }), "left", "options: grow left is honoured")
    eq(h.A.option_grow({ aura_icons_grow = "up" }), "right", "options: an unknown grow direction falls back to right")

    -- Disabled hides both rows but never destroys the frames.
    clear_calls(h)
    h.class_db.aura_icons_enabled = false
    pass(h)
    eq(buffs_row.shown, false, "options: enabled == false hides the buff row")
    eq(debuffs_row.shown, false, "options: enabled == false hides the debuff row")
    check(h.A.state.rows.buffs.container ~= nil, "options: the frames survive being hidden")
    eq(#created_of_kind(h, "AuraContainer"), 3, "options: no container was destroyed")

    -- nil means on again (the shipped default).
    clear_calls(h)
    h.class_db.aura_icons_enabled = nil
    pass(h)
    eq(buffs_row.shown, true, "options: nil enabled shows the buff row again")
    eq(debuffs_row.shown, true, "options: nil enabled shows the debuff row again")

    -- Debuffs off: the debuff row hides and the reserved band collapses.
    clear_calls(h)
    h.class_db.aura_icons_show_debuffs = false
    pass(h)
    eq(debuffs_row.shown, false, "options: show_debuffs == false hides the debuff row")
    eq(buffs_row.shown, true, "options: the buff row stays")
    eq(point_of(buffs_row).y, 4, "options: with no debuff row the band collapses to BAR_GAP")
    eq(point_of(buffs_row).relative, h.bars.ranged, "options: the collapse keeps the top bar")

    h.class_db.aura_icons_show_debuffs = nil
    clear_calls(h)
    pass(h)
    eq(debuffs_row.shown, true, "options: nil show_debuffs shows the debuff row again")
    eq(point_of(buffs_row).y, 40, "options: the band is reserved again")

    -- Size change: layout pushed to both containers, frames resized, band re-anchored.
    clear_calls(h)
    h.class_db.aura_icons_size = 30
    pass(h)
    eq(#buffs_row.layout_calls, 1, "options: a size change pushes the buff layout once")
    eq(#debuffs_row.layout_calls, 1, "options: a size change pushes the debuff layout once")
    eq(buffs_row.layout_calls[1].options.elementWidth, 30, "options: the pushed element width is 30")
    eq(buffs_row.layout_calls[1].options.elementHeight, 20, "options: a width change keeps the height")
    eq(buffs_row.layout_calls[1].options.elementSpacing, 2, "options: the pushed spacing is unchanged")
    eq(buffs_row.children.buffs[1].calls.SetSize or 0, 2,
        "options: existing buff buttons are resized (init + resize)")
    eq(debuffs_row.children.debuffs[1].calls.SetSize or 0, 2,
        "options: existing debuff buttons are resized (init + resize)")
    eq(point_of(buffs_row).y, 40, "options: a width-only change does not move the band")
    eq(h.enumeration_reads, 9, "options: the resize enumerates each group once (1 count + 2 frames per row x 3 rows)")
    eq(h.container_geometry_reads, 0, "options: the resize never measures the container")

    -- Height change: layout pushed and the band re-anchored; the width is untouched.
    clear_calls(h)
    h.class_db.aura_icons_height = 30
    pass(h)
    eq(#buffs_row.layout_calls, 1, "options: a height change pushes the buff layout once")
    eq(buffs_row.layout_calls[1].options.elementWidth, 30, "options: a height change keeps the width")
    eq(buffs_row.layout_calls[1].options.elementHeight, 30, "options: the pushed element height is 30")
    eq(point_of(buffs_row).y, 50, "options: the buff band follows the new icon height")
    eq(h.enumeration_reads, 9, "options: the height resize enumerates each group once")

    -- Spacing-only change: layout pushed, but no re-anchor (the band did not change).
    clear_calls(h)
    h.class_db.aura_icons_spacing = 5
    pass(h)
    eq(#buffs_row.layout_calls, 1, "options: a spacing change pushes the buff layout")
    eq(buffs_row.layout_calls[1].options.elementSpacing, 5, "options: the pushed spacing is 5")
    eq(buffs_row.calls.SetPoint, nil, "options: a spacing-only change re-points nothing")
    eq(h.enumeration_reads, 0, "options: a spacing-only change does not enumerate frames")

    -- Grow change: flow-layout direction only.
    clear_calls(h)
    h.class_db.aura_icons_grow = "left"
    pass(h)
    eq(buffs_row.flow_anchor, "BOTTOMRIGHT", "options: grow left flow-anchors the buff row bottom-right")
    eq(debuffs_row.flow_anchor, "BOTTOMRIGHT", "options: grow left flow-anchors the debuff row bottom-right")
    check(buffs_row.grow_direction[1] == -1 and buffs_row.grow_direction[2] == -1,
        "options: grow left sets the left/down flow direction")
    eq(buffs_row.calls.SetPoint, nil, "options: grow left does not re-point the row")
    h.class_db.aura_icons_grow = "right"
    pass(h)
    eq(buffs_row.flow_anchor, "BOTTOMLEFT", "options: grow right restores the bottom-left anchor")

    -- A secret frame count must be skipped, never compared (the client can shroud it).
    h.class_db.aura_icons_size = 40
    h.enumeration_secret = true
    local ok = pcall(h.A.apply_settings, h.ST)
    eq(ok, true, "options: a secret aura-frame count is skipped without throwing")
    eq(h.container_geometry_reads, 0, "options: a secret count path still never measures the container")
    h.enumeration_secret = false

    -- A throwing SetPoint is isolated and retried; it never breaks the pass.
    h.fail_setpoint = true
    h.bars.ranged.top = h.bars.ranged.top + 50
    local pass_ok = pcall(pass, h)
    eq(pass_ok, true, "anchor: a throwing SetPoint never breaks the maintenance pass")
    h.fail_setpoint = false
    clear_calls(h)
    pass(h)
    eq(buffs_row.calls.SetPoint, 1, "anchor: the failed re-anchor is retried on the next pass")
end

--=========================================================================================
-- 8. Throttle: 0.15 s maintenance, 0 forces a pass, PLAYER_ENTERING_WORLD forces one
--=========================================================================================
do
    local h = boot({})
    buffs_row, debuffs_row = rows(h)
    clear_calls(h)
    h.A.on_update(0.05)
    eq(h.bar_top_reads, 0, "throttle: the first 0.05 s does no work")
    h.A.on_update(0.05)
    eq(h.bar_top_reads, 0, "throttle: 0.10 s still does no work")
    h.A.on_update(0.05)
    check(h.bar_top_reads > 0, "throttle: the 0.15 s boundary runs exactly one pass")
    clear_calls(h)
    h.A.on_update(0)
    check(h.bar_top_reads > 0, "throttle: elapsed 0 forces a pass")
    eq(h.A.MAINTAIN_INTERVAL, 0.15, "throttle: the maintenance interval is the documented 0.15 s")

    -- PLAYER_ENTERING_WORLD forces a re-anchor even when nothing measurable changed.
    clear_calls(h)
    h.A.on_event("PLAYER_ENTERING_WORLD")
    eq(buffs_row.calls.SetPoint, 1, "event: PLAYER_ENTERING_WORLD re-anchors the buff row")
    eq(debuffs_row.calls.SetPoint, 1, "event: PLAYER_ENTERING_WORLD re-anchors the debuff row")
    clear_calls(h)
    h.A.on_event("PLAYER_LOGIN")
    eq(buffs_row.calls.SetPoint, nil, "event: an unrelated event is a no-op")
end

--=========================================================================================
-- 9. Combat deferral and creation-failure retry (no latch)
--=========================================================================================
do
    local h = new_harness({})
    h.combat = true
    local ok, result = pcall(h.A.init, h.ST)
    eq(ok, true, "combat: init does not throw")
    eq(result, false, "combat: init answers false while locked down")
    eq(#created_of_kind(h, "AuraContainer"), 0, "combat: ZERO AuraContainer frames in lockdown")
    eq(h.container_attempts, 0, "combat: no AuraContainer creation is even attempted")
    eq(h.A.state.deferred, "combat", "combat: the deferral is recorded")
    check(h.A.state.driver ~= nil, "combat: the plain poll driver exists so the retry can happen")
    eq(#h.events, 1, "combat: the retry event registration is in place")

    h.combat = false
    local pass_ok = pcall(pass, h)
    eq(pass_ok, true, "combat: the deferred creation retries without throwing")
    eq(#created_of_kind(h, "AuraContainer"), 3, "combat: the retry creates all three containers out of combat")
    eq(h.A.state.ready, true, "combat: the retry reaches ready")
    eq(h.A.state.deferred, nil, "combat: the deferral is cleared")
end

do
    local h = new_harness({})
    h.fail_container_create = true
    local ok, result = pcall(h.A.init, h.ST)
    eq(ok, true, "create failure: init does not throw")
    eq(result, false, "create failure: init answers false")
    eq(h.container_attempts, 2, "create failure: both template variants are probed")
    check(h.A.state.inert ~= true, "create failure: no permanent latch on template failure")
    check(type(h.A.state.error) == "string", "create failure: the failure is recorded")
    check(h.A.state.driver ~= nil, "create failure: the retry driver exists")
    h.fail_container_create = false
    h.clock = h.clock + 1
    pass(h)
    eq(h.A.state.ready, true, "create failure: a later attempt succeeds (no latch)")
    eq(#created_of_kind(h, "AuraContainer"), 3, "create failure: exactly three containers after recovery")
    eq(h.A.state.error, nil, "create failure: the error clears on success")
end

do
    local h = new_harness({})
    h.fail_add_group = true
    local ok, result = pcall(h.A.init, h.ST)
    eq(ok, true, "group failure: init does not throw")
    eq(result, false, "group failure: init answers false")
    eq(#created_of_kind(h, "AuraContainer"), 3, "group failure: the containers were created once")
    check(h.A.state.ready ~= true, "group failure: the module is not ready")
    check(type(h.A.state.error) == "string", "group failure: the failure is recorded")
    h.fail_add_group = false
    h.clock = h.clock + 1
    pass(h)
    eq(h.A.state.ready, true, "group failure: the retry builds the rows")
    eq(#created_of_kind(h, "AuraContainer"), 3, "group failure: the retry REUSES the containers")
    eq(h.A.state.error, nil, "group failure: the error clears")
    eq(h.bar_calls, 0, "group failure: the swing bars are never shown/hidden by the module")
end

do
    local h = new_harness({})
    h.create_raises = true
    local ok, result = pcall(h.A.init, h.ST)
    eq(ok, true, "broken environment: init does not throw when CreateFrame throws")
    eq(result, false, "broken environment: init answers false")
    eq(#h.created, 0, "broken environment: nothing was created")
end

--=========================================================================================
-- 10. Button styling: the exact initializeFrame the client receives
--=========================================================================================
do
    local h = boot({})
    h.env.Enum = { StatusBarTimerDirection = { RemainingTime = 3 } }
    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    local debuffs = find_frame(h, "SwedgeTimerAuraIconsDebuffs")
    local buff_style = buffs.groups.buffs.options.initializeFrame
    local debuff_style = debuffs.groups.debuffs.options.initializeFrame

    local button = new_button()
    buff_style(button)
    eq(button.calls.SetSize or 0, 1, "style: the buff button is sized once")
    eq(button.width, 25, "style: the buff button uses the configured icon width")
    eq(button.height, 20, "style: the buff button uses the configured icon height")
    eq(button.calls.SetIcon or 0, 1, "style: the buff button hands the client an icon texture")
    check(button.icon ~= nil, "style: the icon texture was registered")
    check(#button.textures >= 2, "style: the button carries the icon and its border")
    eq(button.calls.SetDurationText or 0, 1, "style: the buff button carries the client-owned duration text")
    eq(button.calls.SetApplicationCount or 0, 1, "style: the buff button carries the client-owned stack count")
    eq(h.A.ROWS.buffs.with_bar, true, "style: A.ROWS.buffs.with_bar is enabled")
    eq(button.calls.SetDurationBar or 0, 1, "style: the buff row carries the duration bar")
    eq(button.duration_bar_options and button.duration_bar_options.direction, 3,
        "style: the buff duration bar counts remaining time")

    local dbutton = new_button()
    debuff_style(dbutton)
    eq(dbutton.calls.SetDurationBar or 0, 1, "style: the debuff button carries the duration bar")
    eq(dbutton.duration_bar_options and dbutton.duration_bar_options.direction, 3,
        "style: the debuff duration bar counts remaining time")
    eq(dbutton.width, 25, "style: the debuff button is the same width")
    eq(dbutton.height, 20, "style: the debuff button is the same height")

    -- The callback reads the CURRENT size, so buttons the client creates after a
    -- settings change are styled with the new edge (not a capture-time constant).
    h.class_db.aura_icons_size = 30
    local later = new_button()
    buff_style(later)
    eq(later.width, 30, "style: a later button is styled with the current icon width")
    eq(later.height, 20, "style: a later button keeps the current icon height")

    -- Every style step is isolated: a throwing setters aborts styling, never the init.
    check(pcall(buff_style, { SetSize = function() error("injected SetSize failure") end }),
        "style: a throwing SetSize never escapes the callback")
    h.button_icon_raises = true
    check(pcall(buff_style, new_button()),
        "style: a throwing SetIcon never escapes the callback")
    h.button_icon_raises = false
end

--=========================================================================================
-- 11. Diagnostics: one nil-safe read model (for a later /st diag lane and in-client probes)
--=========================================================================================
do
    local h = new_harness({})
    local ok, d = pcall(h.A.diagnostics)
    eq(ok, true, "diagnostics: answers on a never-initialised module")
    check(type(d) == "table", "diagnostics: returns a table")
    eq(d.available, true, "diagnostics: reports availability")
    eq(d.ready, false, "diagnostics: reports not-ready before init")
    eq(d.buff, false, "diagnostics: no buff container yet")
    eq(d.longbuff, false, "diagnostics: no long-buff container yet")
    eq(d.longbuff_shown, false, "diagnostics: long-buff row not shown before init")
    eq(d.debuff, false, "diagnostics: no debuff container yet")

    h = boot({})
    h.aura_secret = true
    d = h.A.diagnostics()
    eq(d.ready, true, "diagnostics: ready after init")
    eq(d.buff, true, "diagnostics: buff container present")
    eq(d.longbuff, true, "diagnostics: long-buff container present")
    eq(d.longbuff_built, true, "diagnostics: long-buff group built")
    eq(d.debuff, true, "diagnostics: debuff container present")
    eq(d.buff_shown, true, "diagnostics: buff row shown")
    eq(d.longbuff_shown, true, "diagnostics: long-buff row shown")
    eq(d.debuff_shown, true, "diagnostics: debuff row shown")
    eq(d.attempts, 1, "diagnostics: one attempt")
    eq(d.aura_secret, true, "diagnostics: the aura secrecy state is reported")
    eq(d.size, 25, "diagnostics: the effective icon width is reported")
    eq(d.height, 20, "diagnostics: the effective icon height is reported")
    eq(d.spacing, 2, "diagnostics: the effective spacing is reported")
    eq(d.grow, "right", "diagnostics: the effective grow direction is reported")
    eq(d.bar, true, "diagnostics: the top bar was resolved")
    eq(d.error, nil, "diagnostics: no error")

    local non_forever = new_harness({ family = "ERA" })
    d = non_forever.A.diagnostics()
    eq(d.available, false, "diagnostics: non-Forever reports unavailable")
    eq(d.ready, false, "diagnostics: non-Forever is never ready")
end

--=========================================================================================
-- 12. Option widgets: hidden on every non-Forever family, wired to apply_settings
--=========================================================================================
do
    local h = boot({})
    local libs = { ["LibSharedMedia-3.0"] = {}, ["LibWindow-1.1"] = {} }
    local LibStub = setmetatable({}, {
        __call = function(_, major)
            if major == "AceAddon-3.0" then
                return { GetAddon = function() return h.ST end }
            end
            return libs[major]
        end,
    })
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.LibStub = LibStub
    env.UnitClass = function() return "Warrior", "WARRIOR" end
    env.UnitRace = function() return "Human", "Human" end
    local chunk = assert(loadfile(ROOT .. "option_tables.lua"))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", h.st)
    eq(ok, true, "options: option_tables.lua loads in the sandbox (" .. tostring(err) .. ")")
    -- option_tables.lua's file-scope legacy lowercases the class token; main.lua's
    -- OnInitialize sets the uppercase token at runtime. Restore the runtime shape.
    h.ST.player_class = "WARRIOR"
    local args = h.ST:aura_icon_options_args()
    check(type(args) == "table", "options: the aura icon widget set builds")

    for _, key in ipairs({
        "aura_icons_desc", "aura_icons_header", "aura_icons_enabled",
        "aura_icons_show_debuffs", "aura_icons_size", "aura_icons_height",
        "aura_icons_spacing", "aura_icons_grow",
    }) do
        check(args[key] ~= nil, "options: the '" .. key .. "' widget exists")
    end

    local widgets = { "aura_icons_enabled", "aura_icons_show_debuffs", "aura_icons_size",
        "aura_icons_height", "aura_icons_spacing", "aura_icons_grow" }
    for _, key in ipairs(widgets) do
        local widget = args[key]
        check(widget ~= nil and type(widget.hidden) == "function",
            "options: " .. key .. " carries the family hidden rule")
        check(widget ~= nil and type(widget.order) == "number" and widget.order > 2.7,
            "options: " .. key .. " sits after the HUD block (order > 2.7)")
        check(widget ~= nil and type(widget.get) == "function", "options: " .. key .. " has a getter")
        check(widget ~= nil and type(widget.set) == "function", "options: " .. key .. " has a setter")
        check(widget ~= nil and type(widget.desc) == "string" and widget.desc ~= "",
            "options: " .. key .. " documents itself")
    end
    eq(args.aura_icons_header.type, "header", "options: the section header is a header")
    eq(args.aura_icons_size.type, "range", "options: the size widget is a range")
    eq(args.aura_icons_size.min, 12, "options: the size range starts at 12 px")
    eq(args.aura_icons_size.max, 48, "options: the size range ends at 48 px")
    eq(args.aura_icons_size.step, 1, "options: the size range steps by 1 px")
    eq(args.aura_icons_height.type, "range", "options: the height widget is a range")
    eq(args.aura_icons_height.min, 12, "options: the height range starts at 12 px")
    eq(args.aura_icons_height.max, 48, "options: the height range ends at 48 px")
    eq(args.aura_icons_height.step, 1, "options: the height range steps by 1 px")
    eq(args.aura_icons_spacing.min, 0, "options: the spacing range starts at 0 px")
    eq(args.aura_icons_spacing.max, 12, "options: the spacing range ends at 12 px")
    eq(args.aura_icons_grow.type, "select", "options: the grow widget is a select")
    eq(args.aura_icons_grow.values.right, "Grow right", "options: grow right is offered")
    eq(args.aura_icons_grow.values.left, "Grow left", "options: grow left is offered")

    -- Visible on a Forever client, hidden when the family is not Forever (the whole
    -- point of the gate: no control prints on a classic client).
    for _, key in ipairs(widgets) do
        eq(args[key].hidden(), false, "options: " .. key .. " is visible on WoW Forever")
    end
    h.st.family = "ERA"
    for _, key in ipairs(widgets) do
        eq(args[key].hidden(), true, "options: " .. key .. " is hidden on Era")
    end
    h.st.family = "FOREVER"
    local saved = h.st.aura_icons
    h.st.aura_icons = nil
    for _, key in ipairs(widgets) do
        eq(args[key].hidden(), true,
            "options: " .. key .. " fails closed when the module is absent")
    end
    h.st.aura_icons = saved

    -- Getters answer the shipped defaults through a nil class row.
    eq(args.aura_icons_enabled.get(), true, "options: enabled defaults on")
    eq(args.aura_icons_show_debuffs.get(), true, "options: show_debuffs defaults on")
    eq(args.aura_icons_size.get(), 25, "options: width defaults to 25")
    eq(args.aura_icons_height.get(), 20, "options: height defaults to 20")
    eq(args.aura_icons_spacing.get(), 2, "options: spacing defaults to 2")
    eq(args.aura_icons_grow.get(), "right", "options: grow defaults to right")

    -- Setters write the class row and apply immediately.
    clear_calls(h)
    args.aura_icons_enabled.set(nil, false)
    eq(h.class_db.aura_icons_enabled, false, "options: the enabled setter writes the db key")
    eq(find_frame(h, "SwedgeTimerAuraIconsBuffs").shown, false,
        "options: the enabled setter applies immediately (row hidden)")
    args.aura_icons_enabled.set(nil, true)
    eq(h.class_db.aura_icons_enabled, true, "options: the enabled setter writes true back")
    eq(find_frame(h, "SwedgeTimerAuraIconsBuffs").shown, true,
        "options: the enabled setter applies immediately (row shown)")

    args.aura_icons_show_debuffs.set(nil, false)
    eq(h.class_db.aura_icons_show_debuffs, false, "options: the show_debuffs setter writes the db key")
    eq(find_frame(h, "SwedgeTimerAuraIconsDebuffs").shown, false,
        "options: the show_debuffs setter applies immediately")
    args.aura_icons_show_debuffs.set(nil, true)

    clear_calls(h)
    args.aura_icons_size.set(nil, 30)
    eq(h.class_db.aura_icons_size, 30, "options: the size setter writes the db key")
    eq(find_frame(h, "SwedgeTimerAuraIconsBuffs").layout_calls[1].options.elementWidth, 30,
        "options: the width setter pushes the layout through apply_settings")
    eq(point_of(find_frame(h, "SwedgeTimerAuraIconsBuffs")).y, 40,
        "options: a width setter does not move the band")

    clear_calls(h)
    args.aura_icons_height.set(nil, 30)
    eq(h.class_db.aura_icons_height, 30, "options: the height setter writes the db key")
    eq(find_frame(h, "SwedgeTimerAuraIconsBuffs").layout_calls[1].options.elementHeight, 30,
        "options: the height setter pushes the layout through apply_settings")
    eq(point_of(find_frame(h, "SwedgeTimerAuraIconsBuffs")).y, 50,
        "options: the height setter re-anchors the row immediately")

    args.aura_icons_spacing.set(nil, 5)
    eq(h.class_db.aura_icons_spacing, 5, "options: the spacing setter writes the db key")
    args.aura_icons_grow.set(nil, "left")
    eq(h.class_db.aura_icons_grow, "left", "options: the grow setter writes the db key")
    eq(find_frame(h, "SwedgeTimerAuraIconsBuffs").flow_anchor, "BOTTOMRIGHT",
        "options: the grow setter pushes the flow direction immediately")
end

--=========================================================================================
-- 13. Shipped defaults: config_presets.lua matches the module's runtime defaults
--=========================================================================================
do
    local ST = {}
    for _, token in ipairs({
        "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN", "PRIEST",
        "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR",
    }) do ST[token] = {} end
    local st = { debug = false, utils = { print_msg = function() end } }
    local LibStub = setmetatable({}, {
        __call = function(_, major)
            if major == "AceAddon-3.0" then
                return { GetAddon = function() return ST end }
            end
            return {}
        end,
    })
    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.LibStub = LibStub
    env.UnitClass = function() return "Warrior", "WARRIOR" end
    env.UnitRace = function() return "Human", "Human" end
    local chunk = assert(loadfile(ROOT .. "config_presets.lua"))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", st)
    eq(ok, true, "defaults: config_presets.lua loads in the sandbox (" .. tostring(err) .. ")")
    local defaults = ST.class_defaults
    check(type(defaults) == "table", "defaults: ST.class_defaults exists")
    eq(defaults.aura_icons_enabled, true, "defaults: the aura row ships ON for Forever")
    eq(defaults.aura_icons_show_debuffs, true, "defaults: the debuff row ships ON")
    eq(defaults.aura_icons_size, 25, "defaults: the icon width ships at 25 px")
    eq(defaults.aura_icons_height, 20, "defaults: the icon height ships at 20 px")
    eq(defaults.aura_icons_spacing, 2, "defaults: the icon spacing ships at 2 px")
    eq(defaults.aura_icons_grow, "right", "defaults: the row grows right")

    local h = new_harness({})
    eq(defaults.aura_icons_enabled, h.A.DEFAULTS.enabled,
        "defaults: config_presets and the module agree on enabled")
    eq(defaults.aura_icons_show_debuffs, h.A.DEFAULTS.show_debuffs,
        "defaults: config_presets and the module agree on show_debuffs")
    eq(defaults.aura_icons_size, h.A.DEFAULTS.size,
        "defaults: config_presets and the module agree on width")
    eq(defaults.aura_icons_height, h.A.DEFAULTS.height,
        "defaults: config_presets and the module agree on height")

    -- A profile saved under the old 22 px default migrates once to the new 27 px edge.
    local mh = new_harness({})
    mh.class_db.aura_icons_size = 22
    eq(mh.A.init(mh.ST), true, "migration: init succeeds on an old profile")
    eq(mh.class_db.aura_icons_size, 27, "migration: the old 22 px edge becomes 27")
    eq(mh.class_db.aura_icons_size_27, true, "migration: the one-time marker is written")
    eq(defaults.aura_icons_spacing, h.A.DEFAULTS.spacing,
        "defaults: config_presets and the module agree on spacing")
    eq(defaults.aura_icons_grow, h.A.DEFAULTS.grow,
        "defaults: config_presets and the module agree on grow")
    -- The neighbouring shared defaults this lane must not move.
    eq(defaults.weave_range_enabled, false, "defaults: the shared weave_range default is untouched")
    eq(defaults.power_bar_enabled, true, "defaults: the shared power bar default is untouched")
    eq(defaults.hud_enabled, true, "defaults: the shared HUD default is untouched")
end

--=========================================================================================
-- 14. Single-TOC registration + harness registry + the main.lua init seam
--=========================================================================================
do
    local toc = read_source("SwedgeTimer.toc")
    local aura_count, aura_at, hud_at, line_index = 0, nil, nil, 0
    for line in toc:gmatch("[^\n]+") do
        line_index = line_index + 1
        local path = line:match("^%s*([^%s]+)%s*$")
        if path == "aura_icons.lua" then
            aura_count = aura_count + 1
            aura_at = line_index
        elseif path == "hud.lua" then
            hud_at = line_index
        end
    end
    eq(aura_count, 1, "toc: aura_icons.lua is listed exactly once")
    check(hud_at ~= nil and aura_at ~= nil and aura_at > hud_at,
        "toc: aura_icons.lua loads after hud.lua")
    check(aura_at ~= nil and aura_at < line_index, "toc: aura_icons.lua is not the TOC tail")
    check(not toc:find("aura_icons%.lua\r", 1), "toc: LF endings preserved (no CR before newline)")

    local run = read_source("tests/run.sh")
    local _, suite_hits = run:gsub('run "lua5%.1 tests/aura_icons_state%.lua" lua5%.1 tests/aura_icons_state%.lua', "")
    eq(suite_hits, 1, "harness: tests/aura_icons_state.lua is registered exactly once")

    local main = read_source("main.lua")
    local _, seams = main:gsub("function ST:init_aura_icons%(%)", "")
    eq(seams, 1, "main.lua: the guarded aura-row seam is defined exactly once")
    local _, calls = main:gsub("self:init_aura_icons%(%)", "")
    eq(calls, 1, "main.lua: the seam is called exactly once")
    local post_at = main:find("function ST:post_init%(%)")
    local call_at = main:find("self:init_aura_icons%(%)")
    local next_fn = post_at and main:find("\nfunction ST:", post_at) or nil
    check(post_at ~= nil and call_at ~= nil and call_at > post_at
        and (next_fn == nil or call_at < next_fn),
        "main.lua: the seam call sits inside post_init (after the bars exist)")
    check(main:find("pcall%(A%.init", 1) ~= nil,
        "main.lua: the seam pcall-isolates the module so a throw costs only the row")
    check(main:find("aura_icons", 1, true) ~= nil, "main.lua: the seam is wired")
end

--=========================================================================================
-- 10. Wave 1 Hunter Buffs / Procs / Trap Effect DoTs pins
--=========================================================================================
do
    local h = new_harness({ family = "FOREVER", class = "HUNTER", race = "Orc" })
    local buff_set = set_of(h.A.BUFFS.HUNTER)
    local debuff_set = set_of(h.A.DEBUFFS.HUNTER)
    for _, id in ipairs({ 19615, 34460, 19577 }) do
        check(buff_set[id] == 1, "wave1 hunter buff id present: " .. tostring(id))
    end
    -- 2.3.0: the Summon Hawk cast/guardian ids can never paint (DB2: no self
    -- aura; 1293248 is a creature summon) and left BUFFS.HUNTER; the count
    -- badge (section 12) replaces them. 1221416 stays: Enchanted Flare proc.
    for _, id in ipairs({ 1293241, 1293525, 1293526, 1293527, 1293248, 1312639 }) do
        eq(buff_set[id], nil, "2.3.0 hunter buff excludes dead hawk id " .. tostring(id))
    end
    check(buff_set[1221416] == 1, "2.3.0 hunter buff keeps Enchanted Flare triggered 1221416")
    eq(buff_set[5384], nil, "wave1 hunter follow-up: Feign Death 5384 (360 s) left the short list")
    check((set_of(h.A.build_longbuff_list("HUNTER")))[5384] == 1,
        "wave1 hunter follow-up: Feign Death 5384 is a hunter LONG buff")
    for _, id in ipairs({ 13797, 14298, 14299, 14300, 14301, 13812, 14314, 14315,
        425728, 425737, 19185, 19229, 19503, 19386, 3034, 3043, 24394 }) do
        check(debuff_set[id] == 1, "wave1 hunter debuff id present: " .. tostring(id))
    end
    eq(debuff_set[27019], nil, "wave1 hunter debuffs still exclude TBC 27019")
    for _, sid in ipairs(STANCE_IDS) do
        eq(buff_set[sid], nil, "wave1 hunter buffs exclude stance/aspect " .. tostring(sid))
        eq(debuff_set[sid], nil, "wave1 hunter debuffs exclude stance/aspect " .. tostring(sid))
    end
end

--=========================================================================================
-- 11. Wave 3 Forever Raid-Prep Class Pins
--=========================================================================================
do
    local d = new_harness({ family = "FOREVER", class = "DRUID" })
    check(set_of(d.A.BUFFS.DRUID)[417141] == 1, "wave3 druid buff includes Berserk 417141")
    local p = new_harness({ family = "FOREVER", class = "PALADIN" })
    check(set_of(p.A.BUFFS.PALADIN)[1311015] == 1, "wave3 paladin buff includes Templar's Bulwark 1311015")
    check(set_of(p.A.BUFFS.PALADIN)[54149] == 1, "wave3 paladin buff includes Infusion of Light 54149")
    check(set_of(p.A.DEBUFFS.PALADIN)[20184] == 1, "wave3 paladin debuff includes Judgement of Justice 20184")
    local r = new_harness({ family = "FOREVER", class = "ROGUE" })
    local rdeb = set_of(r.A.DEBUFFS.ROGUE)
    for _, id in ipairs({ 1325756, 1325757, 1329549, 11290, 25349 }) do
        check(rdeb[id] == 1, "wave3 rogue debuff id present: " .. tostring(id))
    end
    local w = new_harness({ family = "FOREVER", class = "WARRIOR" })
    local wdeb = set_of(w.A.DEBUFFS.WARRIOR)
    for _, id in ipairs({ 355, 1161, 21553, 20560 }) do
        check(wdeb[id] == 1, "wave3 warrior debuff id present: " .. tostring(id))
    end
    local s = new_harness({ family = "FOREVER", class = "SHAMAN" })
    check(set_of(s.A.DEBUFFS.SHAMAN)[425339] == 1, "wave3 shaman debuff includes Molten Blast 425339")
end

--=========================================================================================
-- 12. v2.2.5 Hunter Summon Hawk Buff-Row Proc Icon + Forever Class Raid Audit Pins
--=========================================================================================
do
    local w = new_harness({ family = "FOREVER", class = "WARRIOR" })
    check(set_of(w.A.BUFFS.WARRIOR)[1289681] == 1, "v2.2.5 warrior buff includes Bloodthrill 1289681")
    check(set_of(w.A.BUFFS.WARRIOR)[1289682] == 1, "v2.2.5 warrior buff includes Bloodthrill 1289682")
    check(set_of(w.A.DEBUFFS.WARRIOR)[1715] == 1, "v2.2.5 warrior debuff includes Hamstring 1715")

    local p = new_harness({ family = "FOREVER", class = "PALADIN" })
    check(set_of(p.A.BUFFS.PALADIN)[1311703] == 1, "v2.2.5 paladin buff includes Echo of Command 1311703")
    check(set_of(p.A.BUFFS.PALADIN)[1311704] == 1, "v2.2.5 paladin buff includes Echo of Righteousness 1311704")

    local d = new_harness({ family = "FOREVER", class = "DRUID" })
    check(set_of(d.A.BUFFS.DRUID)[1322605] == 1, "v2.2.5 druid buff includes Shifting Power 1322605")
    check(set_of(d.A.DEBUFFS.DRUID)[6795] == 1, "v2.2.5 druid debuff includes Growl 6795")
    check(set_of(d.A.DEBUFFS.DRUID)[5209] == 1, "v2.2.5 druid debuff includes Challenging Roar 5209")

    local r = new_harness({ family = "FOREVER", class = "ROGUE" })
    check(set_of(r.A.DEBUFFS.ROGUE)[408] == 1, "v2.2.5 rogue debuff includes Kidney Shot 408")
    check(set_of(r.A.DEBUFFS.ROGUE)[1833] == 1, "v2.2.5 rogue debuff includes Cheap Shot 1833")
    check(set_of(r.A.DEBUFFS.ROGUE)[1776] == 1, "v2.2.5 rogue debuff includes Gouge 1776")

    -- Triggered Forever proc/buff/debuff pins across all 6 classes (wowsims/forever)
    check(set_of(w.A.BUFFS.WARRIOR)[1282733] == 1, "v2.2.5 warrior buff includes Bloodthrill triggered 1282733")
    check(set_of(w.A.BUFFS.WARRIOR)[1323969] == 1, "v2.2.5 warrior buff includes Gore Drinker 1323969")
    check(set_of(w.A.BUFFS.WARRIOR)[402975] == 1, "v2.2.5 warrior buff includes Victory Rush proc 402975")
    check(set_of(w.A.DEBUFFS.WARRIOR)[412609] == 1, "v2.2.5 warrior debuff includes Deep Wounds Forever 412609")
    check(set_of(p.A.BUFFS.PALADIN)[437063] == 1, "v2.2.5 paladin buff includes Infusion of Light Forever 437063")
    check(set_of(p.A.BUFFS.PALADIN)[1311701] == 1, "v2.2.5 paladin buff includes Echo of Fury 1311701")
    check(set_of(p.A.BUFFS.PALADIN)[456544] == 1, "v2.2.5 paladin buff includes Shieldsworn 456544")
    check(set_of(p.A.DEBUFFS.PALADIN)[440667] == 1, "v2.2.5 paladin debuff includes Vindication 440667")
    local s = new_harness({ family = "FOREVER", class = "SHAMAN" })
    check(set_of(s.A.BUFFS.SHAMAN)[408501] == 1, "v2.2.5 shaman buff includes Maelstrom Ready! 408501")
    check(set_of(s.A.BUFFS.SHAMAN)[1238931] == 1, "v2.2.5 shaman buff includes Improved Stormstrike triggered 1238931")
    check(set_of(s.A.DEBUFFS.SHAMAN)[1238289] == 1, "v2.2.5 shaman debuff includes Earthbound 1238289")
    check(set_of(d.A.BUFFS.DRUID)[408255] == 1, "v2.2.5 druid buff includes Eclipse triggered 408255")
    check(set_of(d.A.BUFFS.DRUID)[16886] == 1, "v2.2.5 druid buff includes Nature's Grace 16886")
    check(set_of(d.A.BUFFS.DRUID)[1328829] == 1, "v2.2.5 druid buff includes Poised Feral 1328829")
    check(set_of(d.A.DEBUFFS.DRUID)[8921] == 1, "v2.2.5 druid debuff includes Moonfire 8921")
    check(set_of(d.A.DEBUFFS.DRUID)[5570] == 1, "v2.2.5 druid debuff includes Insect Swarm 5570")
    check(set_of(r.A.BUFFS.ROGUE)[1329326] == 1, "v2.2.5 rogue buff includes Ghostly Strike triggered 1329326")
    check(set_of(r.A.DEBUFFS.ROGUE)[1310697] == 1, "v2.2.5 rogue debuff includes Improved Expose Armor triggered 1310697")
    check(set_of(r.A.DEBUFFS.ROGUE)[439473] == 1, "v2.2.5 rogue debuff includes Atrophic Poison 439473")
    local hu = new_harness({ family = "FOREVER", class = "HUNTER" })
    check(set_of(hu.A.BUFFS.HUNTER)[415407] == 1, "v2.2.5 hunter buff includes Rapid Killing Forever 415407")
    check(set_of(hu.A.BUFFS.HUNTER)[1242512] == 1, "v2.2.5 hunter buff includes Rapid Recuperation 1242512")
    check(set_of(hu.A.BUFFS.HUNTER)[1310612] == 1, "v2.2.5 hunter buff includes Trickster's Dance 1310612")
    check(set_of(hu.A.DEBUFFS.HUNTER)[1310536] == 1, "v2.2.5 hunter debuff includes Lacerating Strikes triggered 1310536")
    -- v2.2.8 top-end (audit228_debuffs_topend §10.7): Expose Prey RE-TIERED to
    -- buffs - SpellEffect 1.60.1.71091 shows both ids self-target (Target1), so
    -- the timed aura can never paint on the target HARMFUL row.
    check(set_of(hu.A.BUFFS.HUNTER)[1310726] == 1, "v2.2.8 hunter buff includes Expose Prey 1310726 (self-target)")
    check(set_of(hu.A.BUFFS.HUNTER)[1310532] == 1, "v2.2.8 hunter buff includes Expose Prey trigger carrier 1310532")
    check(set_of(hu.A.DEBUFFS.HUNTER)[1310726] == nil, "v2.2.8 hunter debuff no longer carries Expose Prey 1310726")
    check(set_of(hu.A.DEBUFFS.HUNTER)[1310532] == nil, "v2.2.8 hunter debuff does not carry Expose Prey carrier 1310532")
    -- Druid Lacerate union (§10.2): bleed-only 1299332 joins the rank chain.
    local hd = new_harness({ family = "FOREVER", class = "DRUID" })
    check(set_of(hd.A.DEBUFFS.DRUID)[1299332] == 1, "v2.2.8 druid debuff includes Lacerate bleed-only 1299332")
    -- Rogue Cutthroat (§10.7): timed self buff in; different-effect 462708 out.
    local hr = new_harness({ family = "FOREVER", class = "ROGUE" })
    check(set_of(hr.A.BUFFS.ROGUE)[462707] == 1, "v2.2.8 rogue buff includes Cutthroat 462707")
    check(set_of(hr.A.BUFFS.ROGUE)[462708] == nil, "v2.2.8 rogue buff excludes Cutthroat 462708 (Aura4/DurIdx0, not a rank)")

    -- 2.3.0 census adds (bench/forever_census_2026-12-14.md sec 2, DB2-verified):
    -- correct list only, never the other tier.
    check(set_of(p.A.BUFFS.PALADIN)[407788] == 1, "2.3.0 paladin buff includes Avenging Wrath Forever 407788 (A1)")
    check(set_of(p.A.BUFFS.PALADIN)[425600] == 1, "2.3.0 paladin buff includes Horn of Lordaeron 425600 (B3)")
    check(set_of(d.A.BUFFS.DRUID)[408024] == 1, "2.3.0 druid buff includes Survival Instincts Forever 408024 (A2)")
    check(set_of(w.A.BUFFS.WARRIOR)[402913] == 1, "2.3.0 warrior buff includes Enraged Regeneration 402913 (A3)")
    check(set_of(hu.A.DEBUFFS.HUNTER)[1242634] == 1, "2.3.0 hunter debuff includes Counterattack landed 1242634 (A4)")
    for _, id in ipairs({ 414684, 414687, 414689 }) do
        check(set_of(d.A.DEBUFFS.DRUID)[id] == 1, "2.3.0 druid debuff includes Sunfire " .. tostring(id) .. " (A6)")
    end
    check(set_of(hu.A.BUFFS.HUNTER)[415320] == 1, "2.3.0 hunter buff includes Flanking Strike 415320 (B1)")
    eq((set_of(w.A.build_longbuff_list("WARRIOR")))[403215], nil, "2.3.0 warrior long list excludes Commanding Shout 403215 (class-utility row)")
    eq(set_of(w.A.BUFFS.WARRIOR)[403215], nil, "2.3.0 warrior short buffs exclude Commanding Shout 403215 (class-utility row)")
    eq(set_of(hu.A.BUFFS.HUNTER)[1242634], nil, "2.3.0 hunter buffs exclude Counterattack landed 1242634 (debuff row)")

    -- Hunter Summon Hawk badge (2.3.0): synthetic count badge seated beside
    -- the buff container, driven by CTH, talent-guarded fail-closed. Each
    -- subcase boots a fresh harness (the guard verdict caches per session).
    local function boot_hawk(probe, icon, count, rem)
        local hb = boot({ class = "HUNTER", race = "Orc" })
        hb.st.api.is_spell_known_state = probe
        hb.st.api.GetSpellInfo = function() return "Summon Hawk", nil, icon end
        hb.st.class_tools_hud = {
            get_active_hawks = function() return count, rem, 97, 18, rem end,
        }
        return hb
    end
    -- Ladder walk proof: only the OLDEST rank known still passes the guard.
    local ladder_probe = function(id)
        if id == 1293241 then return true, "known" end
        return false, "not_known"
    end
    local hb = boot_hawk(ladder_probe, "hawk_icon", 1, 15)
    eq(hb.A.update_hawk_badge(hb.ST, 100), true, "hawk badge: known talent + 1 hawk shows the badge")
    local badge = hb.A.state.hawk_badge
    check(badge ~= nil, "hawk badge: frame created on first show")
    if badge ~= nil then
        eq(badge.shown, true, "hawk badge: frame is shown at 1 hawk")
        eq(badge._hawk_count_text.text, "1", "hawk badge: count text paints 1")
        eq(badge._hawk_expiry_text.text, "15s", "hawk badge: expiry text paints soonest seconds")
        eq(badge._hawk_icon.texture, "hawk_icon", "hawk badge: icon comes from GetSpellInfo(1293527)")
        -- v2.3.0 text pass: OUTLINE flags + white colour + guarded 1px shadow.
        eq(badge._hawk_count_text.font and badge._hawk_count_text.font[3], "OUTLINE",
            "hawk badge v230: count text carries OUTLINE flags")
        eq(badge._hawk_expiry_text.font and badge._hawk_expiry_text.font[3], "OUTLINE",
            "hawk badge v230: expiry text carries OUTLINE flags")
        eq(badge._hawk_count_text.color and badge._hawk_count_text.color[1], 1,
            "hawk badge v230: count text colour is white")
        eq(badge._hawk_count_text.shadow_offset and badge._hawk_count_text.shadow_offset[1], 1,
            "hawk badge v230: count text shadow offset x is 1")
        eq(badge._hawk_count_text.shadow_offset and badge._hawk_count_text.shadow_offset[2], -1,
            "hawk badge v230: count text shadow offset y is -1")
        eq(badge._hawk_borders[1].color[1], 0.25, "hawk badge: 1-hawk border is the green face (utility_hud COLOR_HAWK_1)")
        local buffs_frame = find_frame(hb, "SwedgeTimerAuraIconsBuffs")
        check(badge.points[1] ~= nil and badge.points[1].relative == buffs_frame
            and badge.points[1].point == "BOTTOMRIGHT" and badge.points[1].relative_point == "BOTTOMLEFT",
            "hawk badge: seated left of the buff container (buff-row band, grow right)")
    end
    hb.st.class_tools_hud.get_active_hawks = function() return 2, 3, 97, 18, 3 end
    eq(hb.A.update_hawk_badge(hb.ST, 100), true, "hawk badge: 2 hawks keeps the badge shown")
    if badge ~= nil then
        eq(badge._hawk_count_text.text, "2", "hawk badge: count text paints 2")
        eq(badge._hawk_expiry_text.text, "3s", "hawk badge: expiry text paints 3s at 2 hawks")
        eq(badge._hawk_borders[1].color[1], 1.00, "hawk badge: 2-hawk border is gold (utility_hud COLOR_HAWK_2)")
        eq(badge._hawk_borders[1].color[2], 0.82, "hawk badge: gold border green channel matches")
    end
    hb.st.class_tools_hud.get_active_hawks = function() return 0, 0, nil, 18, 0 end
    eq(hb.A.update_hawk_badge(hb.ST, 100), false, "hawk badge: zero hawks hides the badge")
    check(badge == nil or badge.shown == false, "hawk badge: frame hidden at zero hawks")
    -- Guard fail-closed: not_known hides and never creates the frame.
    local hb2 = boot_hawk(function() return false, "not_known" end, "hawk_icon", 2, 10)
    eq(hb2.A.update_hawk_badge(hb2.ST, 100), false, "hawk badge: not_known guard hides the badge")
    eq(hb2.A.state.hawk_badge, nil, "hawk badge: not_known guard creates no frame")
    -- Guard unknown hides now but is not latched: a later known answer shows.
    local hb3 = boot_hawk(function() return false, "unknown" end, "hawk_icon", 1, 9)
    eq(hb3.A.update_hawk_badge(hb3.ST, 100), false, "hawk badge: unknown guard hides the badge")
    eq(hb3.A.state.hawk_badge, nil, "hawk badge: unknown guard creates no frame")
    hb3.st.api.is_spell_known_state = function() return true, "known" end
    eq(hb3.A.update_hawk_badge(hb3.ST, 100), true, "hawk badge: unknown is re-probed, a later known shows the badge")
    -- No resolved icon: fail-closed hide even with talent + hawks.
    local hb4 = boot_hawk(function() return true, "known" end, nil, 1, 12)
    eq(hb4.A.update_hawk_badge(hb4.ST, 100), false, "hawk badge: unresolved icon hides the badge (fail-closed)")
    check(hb4.A.state.hawk_badge == nil or hb4.A.state.hawk_badge.shown == false,
        "hawk badge: no-icon frame never shown")
    -- Non-hunter: the class gate hides regardless of probe/CTH.
    local hw = boot({ class = "WARRIOR" })
    hw.st.api.is_spell_known_state = function() return true, "known" end
    hw.st.api.GetSpellInfo = function() return "Summon Hawk", nil, "hawk_icon" end
    hw.st.class_tools_hud = { get_active_hawks = function() return 2, 10, 90, 18, 10 end }
    eq(hw.A.update_hawk_badge(hw.ST, 100), false, "hawk badge: non-hunter never shows the badge")
end

--=========================================================================================
-- 15. Native entry animation (2.2.8, Study B lane i1): probe-gated registration on
-- the icon child only, reduced-motion gated through `animate_ui`, idempotent
-- across re-styles, and silent on every probeless/failing surface. Playback is
-- the client's (assignment); exit fades are proven impossible and not built.
--=========================================================================================
do
    local function all_buttons(harness)
        local list = {}
        for _, name in ipairs({ "SwedgeTimerAuraIconsBuffs", "SwedgeTimerAuraIconsLongBuffs", "SwedgeTimerAuraIconsDebuffs" }) do
            local container = find_frame(harness, name)
            if container ~= nil then
                for _, kids in pairs(container.children) do
                    for index = 1, #kids do list[#list + 1] = kids[index] end
                end
            end
        end
        return list
    end

    -- Both probes present, animate_ui ABSENT (nil = animate): one registration
    -- per pooled button with the study shape (Alpha 0->1, 0.25 s, OUT, icon).
    local h = boot({ anim_create_group = true, anim_register = true })
    eq(h.inited, true, "entry anim: init succeeds with animation-capable buttons")
    eq(h.A.ui_animation_enabled(h.ST), true, "entry anim: absent animate_ui animates (nil-safe)")
    eq(h.A.ENTRY_ANIMATION_DURATION, 0.25, "entry anim: module duration constant is 0.25")
    check(h.A.ENTRY_ANIMATION_DURATION <= 0.3, "entry anim: duration inside the HUD <=0.3 s budget")
    eq(h.A.ENTRY_ANIMATION_SMOOTHING, "OUT", "entry anim: module smoothing constant is OUT")
    local buttons = all_buttons(h)
    eq(#buttons, 6, "entry anim: two pooled buttons per row were styled")
    for index, button in ipairs(buttons) do
        local label = "entry anim button " .. index .. ": "
        eq(button.calls.CreateAnimationGroup or 0, 1, label .. "one group created")
        eq(button.calls.ClearAuraAssignedAnimations or 0, 1, label .. "clear-first runs once before registering")
        eq(button.calls.AddAuraAssignedAnimation or 0, 1, label .. "registered exactly once")
        eq(#button.assigned_animations, 1, label .. "one assigned group held")
        check(button.assigned_animations[1] ~= nil
            and button.assigned_animations[1] == button.animation_groups[1],
            label .. "the created group is the registered group")
        eq(button.calls.SetIcon or 0, 1, label .. "icon bound exactly as before")
        local group = button.animation_groups[1]
        local anim = group and group.animations[1]
        check(group ~= nil and #group.animations == 1, label .. "exactly one animation in the group")
        if anim ~= nil then
            eq(anim.kind, "Alpha", label .. "the animation is an Alpha fade")
            check(anim.target == button.icon, label .. "target is the icon child texture")
            check(anim.target ~= button, label .. "target is NOT the button root")
            eq(anim.from_alpha, 0, label .. "from-alpha is 0")
            eq(anim.to_alpha, 1, label .. "to-alpha is 1")
            eq(anim.duration, 0.25, label .. "mock-recorded duration is exactly 0.25")
            check(type(anim.duration) == "number" and anim.duration <= 0.3,
                label .. "mock-recorded duration is within the <=0.3 s budget")
            eq(anim.smoothing, "OUT", label .. "mock-recorded smoothing is OUT")
        end
    end

    -- Re-style idempotence: re-running initializeFrame on a pooled button
    -- (simulating pooled reuse) must not stack a second group.
    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    local buff_style = buffs and buffs.groups.buffs.options.initializeFrame
    local pooled = buffs and buffs.children.buffs and buffs.children.buffs[1]
    check(type(buff_style) == "function" and pooled ~= nil, "entry anim idempotence: pooled button available")
    if type(buff_style) == "function" and pooled ~= nil then
        buff_style(pooled)
        buff_style(pooled)
        eq(pooled.calls.CreateAnimationGroup or 0, 1, "entry anim idempotence: re-style creates no second group")
        eq(pooled.calls.AddAuraAssignedAnimation or 0, 1, "entry anim idempotence: re-style registers nothing more")
        eq(pooled.calls.ClearAuraAssignedAnimations or 0, 1, "entry anim idempotence: re-style does not re-clear")
        eq(#pooled.assigned_animations, 1, "entry anim idempotence: still exactly one assigned group")
    end

    -- Reduced motion OFF (animate_ui == false): zero registrations, and the
    -- probe surfaces are never even touched; styling is otherwise unchanged.
    local h_off = boot({ anim_create_group = true, anim_register = true, animate_ui = false })
    eq(h_off.A.ui_animation_enabled(h_off.ST), false, "entry anim reduced motion: animate_ui == false disables")
    local off_buttons = all_buttons(h_off)
    eq(#off_buttons, 6, "entry anim reduced motion: buttons were still styled")
    for index, button in ipairs(off_buttons) do
        local label = "entry anim reduced motion button " .. index .. ": "
        eq(button.calls.CreateAnimationGroup or 0, 0, label .. "no group created")
        eq(button.calls.AddAuraAssignedAnimation or 0, 0, label .. "nothing registered")
        eq(#button.assigned_animations, 0, label .. "no assigned group held")
        eq(button.calls.SetIcon or 0, 1, label .. "icon still bound")
        eq(button.calls.SetDurationText or 0, 1, label .. "duration text still bound")
    end

    -- Explicit animate_ui == true animates, same as nil.
    local h_on = boot({ anim_create_group = true, anim_register = true, animate_ui = true })
    eq(h_on.A.ui_animation_enabled(h_on.ST), true, "entry anim: animate_ui == true animates")
    local on_buttons = all_buttons(h_on)
    eq(#on_buttons, 6, "entry anim explicit-on: buttons were styled")
    for index, button in ipairs(on_buttons) do
        eq(button.calls.AddAuraAssignedAnimation or 0, 1,
            "entry anim explicit-on button " .. index .. ": registered once")
    end

    -- Probe gate, register surface absent: CreateAnimationGroup is offered but
    -- AddAuraAssignedAnimation is not. The probe must stop the lane BEFORE any
    -- group creation (this count is what a removed probe breaks).
    local h_noreg = boot({ anim_create_group = true, anim_register = false })
    eq(h_noreg.inited, true, "entry anim probe (no register): init succeeds")
    local noreg_buttons = all_buttons(h_noreg)
    eq(#noreg_buttons, 6, "entry anim probe (no register): buttons were styled")
    for index, button in ipairs(noreg_buttons) do
        eq(button.calls.CreateAnimationGroup or 0, 0,
            "entry anim probe (no register) button " .. index .. ": probe stops before group creation")
        eq(button.calls.SetIcon or 0, 1, "entry anim probe (no register) button " .. index .. ": icon still bound")
        eq(button.calls.SetDurationText or 0, 1,
            "entry anim probe (no register) button " .. index .. ": styling completes")
    end

    -- Probe gate, creation surface absent: AddAuraAssignedAnimation is offered
    -- but CreateAnimationGroup is not. Nothing registers, nothing throws.
    local h_nocreate = boot({ anim_create_group = false, anim_register = true })
    eq(h_nocreate.inited, true, "entry anim probe (no create): init succeeds")
    local nocreate_buttons = all_buttons(h_nocreate)
    eq(#nocreate_buttons, 6, "entry anim probe (no create): buttons were styled")
    for index, button in ipairs(nocreate_buttons) do
        eq(button.calls.AddAuraAssignedAnimation or 0, 0,
            "entry anim probe (no create) button " .. index .. ": nothing registered")
        eq(button.calls.SetIcon or 0, 1, "entry anim probe (no create) button " .. index .. ": icon still bound")
    end

    -- Fully probeless (legacy) buttons: styling completes with no animation
    -- surface at all - the pre-existing happy-path boots pin this implicitly.
    local h_plain = boot({})
    eq(h_plain.inited, true, "entry anim probeless: init succeeds")
    local plain_buttons = all_buttons(h_plain)
    eq(#plain_buttons, 6, "entry anim probeless: buttons were styled")
    for index, button in ipairs(plain_buttons) do
        eq(button.calls.SetIcon or 0, 1, "entry anim probeless button " .. index .. ": icon bound")
        eq(#button.assigned_animations, 0, "entry anim probeless button " .. index .. ": nothing assigned")
    end

    -- A raising CreateAnimationGroup is swallowed by the step's own pcall:
    -- no registration, and every later styling step still runs.
    local h_raise = new_harness({ anim_create_group = true, anim_register = true })
    h_raise.button_anim_group_raises = true
    eq(h_raise.A.init(h_raise.ST), true, "entry anim raising group: init still succeeds")
    local raise_buttons = all_buttons(h_raise)
    eq(#raise_buttons, 6, "entry anim raising group: buttons were styled")
    for index, button in ipairs(raise_buttons) do
        local label = "entry anim raising group button " .. index .. ": "
        eq(button.calls.CreateAnimationGroup or 0, 1, label .. "creation was attempted once")
        eq(button.calls.AddAuraAssignedAnimation or 0, 0, label .. "nothing registered after the failure")
        eq(button.calls.SetIcon or 0, 1, label .. "icon bound before the failure")
        eq(button.calls.SetDurationBar or 0, 1, label .. "later styling steps still ran")
    end

    -- An unbound icon (SetIcon raises) never reaches registration.
    local h_icon = boot({ anim_create_group = true, anim_register = true })
    local icon_buffs = find_frame(h_icon, "SwedgeTimerAuraIconsBuffs")
    local icon_style = icon_buffs and icon_buffs.groups.buffs.options.initializeFrame
    h_icon.button_icon_raises = true
    local victim = new_button()
    check(pcall(icon_style, victim), "entry anim unbound icon: SetIcon failure never escapes the callback")
    eq(victim.calls.CreateAnimationGroup or 0, 0, "entry anim unbound icon: no group created")
    eq(victim.calls.AddAuraAssignedAnimation or 0, 0, "entry anim unbound icon: nothing registered")
    h_icon.button_icon_raises = false
end

--=========================================================================================
-- 16. Expiry indicators (2.2.8, bench/audit228_auraglow_2026-12-13 ranked
-- #1/#2): the duration-text colour curve uses the branch nested
-- textColor={curve,property} shape with class-colour low-time points, and
-- style_button registers 2 px class-colour pandemic glow edges. The border
-- semantics are the client's per-spell carry-over window (NOT absolute
-- 4 s); the absolute-4s warning is the recoloured text. The static region
-- is not animation, so animate_ui==false does NOT suppress it (pinned).
--=========================================================================================
do
    local WARRIOR_RGB = { 0.78, 0.61, 0.43 }
    local function glow_buttons(harness)
        local list = {}
        for _, name in ipairs({ "SwedgeTimerAuraIconsBuffs", "SwedgeTimerAuraIconsLongBuffs", "SwedgeTimerAuraIconsDebuffs" }) do
            local container = find_frame(harness, name)
            if container ~= nil then
                for _, kids in pairs(container.children) do
                    for index = 1, #kids do list[#list + 1] = kids[index] end
                end
            end
        end
        return list
    end
    local function curve_points(button)
        local options = button.duration_options
        local text_color = type(options) == "table" and options.textColor or nil
        local curve = type(text_color) == "table" and text_color.curve or nil
        return type(curve) == "table" and curve.points or nil
    end
    local function check_low_points(points, r, g, b, label)
        check(points ~= nil and #points == 4, label .. "curve carries exactly four points")
        if points == nil or #points ~= 4 then return end
        eq(points[1].x, 0.0, label .. "first point sits at 0 s")
        eq(points[2].x, 4.0, label .. "low-time point sits at the absolute 4 s threshold")
        eq(points[3].x, 4.01, label .. "white resumes just past the threshold")
        eq(points[4].x, 3600.0, label .. "white holds to the curve end")
        for index = 1, 2 do
            local color = points[index].color
            eq(color.r, r, label .. "low point " .. index .. " red channel")
            eq(color.g, g, label .. "low point " .. index .. " green channel")
            eq(color.b, b, label .. "low point " .. index .. " blue channel")
            eq(color.a, 1.0, label .. "low point " .. index .. " alpha")
        end
        for index = 3, 4 do
            local color = points[index].color
            eq(color.r, 1.0, label .. "high point " .. index .. " stays white (r)")
            eq(color.g, 1.0, label .. "high point " .. index .. " stays white (g)")
            eq(color.b, 1.0, label .. "high point " .. index .. " stays white (b)")
            eq(color.a, 0.95, label .. "high point " .. index .. " alpha")
        end
    end
    local function check_glow_tint(button, r, g, b, label)
        eq(#button.pandemic_regions, 4, label .. "four pandemic regions held")
        for index, region in ipairs(button.pandemic_regions) do
            local rlabel = label .. "region " .. index .. ": "
            check(type(region.color) == "table", rlabel .. "carries a colour")
            if type(region.color) == "table" then
                eq(region.color[1], r, rlabel .. "tint red channel")
                eq(region.color[2], g, rlabel .. "tint green channel")
                eq(region.color[3], b, rlabel .. "tint blue channel")
                eq(region.color[4], 0.95, rlabel .. "tint alpha is the glow alpha")
            end
            eq(region.shown, false, rlabel .. "starts hidden (client owns Shown)")
            eq(#region.points, 2, rlabel .. "anchored with two points like the static border")
            if index <= 2 then
                eq(region.height, 2, rlabel .. "horizontal edge is 2 px tall")
            else
                eq(region.width, 2, rlabel .. "vertical edge is 2 px wide")
            end
        end
    end

    -- Capable boot: curve surface + pandemic surface + stubbed class colour.
    local h = boot({
        curve_surface = true, pandemic_register = true, class_color_rgb = WARRIOR_RGB,
    })
    eq(h.inited, true, "expiry glow: init succeeds with capable buttons")
    eq(h.A.LOW_DURATION_THRESHOLD, 4.0, "expiry glow: absolute threshold constant stays 4.0")
    eq(h.A.PANDEMIC_GLOW_WIDTH, 2, "expiry glow: glow width constant is 2")
    eq(h.A.PANDEMIC_GLOW_ALPHA, 0.95, "expiry glow: glow alpha constant is 0.95")
    eq(h.A.LOW_TIME_FALLBACK_COLOR[1], 1.0, "expiry glow: fallback red channel kept")
    eq(h.A.LOW_TIME_FALLBACK_COLOR[2], 0.25, "expiry glow: fallback red green channel kept")
    eq(h.A.LOW_TIME_FALLBACK_COLOR[3], 0.25, "expiry glow: fallback red blue channel kept")
    check(#h.class_color_tokens >= 1, "expiry glow: class colour door was consulted")
    for _, token in ipairs(h.class_color_tokens) do
        eq(token, "WARRIOR", "expiry glow: colour resolved for the sandbox class token")
    end
    local buttons = glow_buttons(h)
    eq(#buttons, 6, "expiry glow: two pooled buttons per row were styled")
    local shared_curve = nil
    for index, button in ipairs(buttons) do
        local label = "expiry glow button " .. index .. ": "
        -- Curve options shape (branch CustomAuraButtonDurationTextOptions).
        eq(button.calls.SetDurationText or 0, 1, label .. "duration text bound once")
        local options = button.duration_options
        check(type(options) == "table", label .. "SetDurationText received an options table")
        if type(options) == "table" then
            check(type(options.textColor) == "table", label .. "options nest the colour under textColor")
            eq(options.colorCurve, nil, label .. "no flat colour-curve key on the options")
            eq(options.colorBindingProperty, nil, label .. "no flat binding-property key on the options")
            local text_color = options.textColor
            if type(text_color) == "table" then
                check(text_color.curve ~= nil, label .. "textColor.curve present")
                eq(text_color.property, 0, label .. "textColor.property is RemainingDuration (0)")
                if shared_curve == nil then shared_curve = text_color.curve end
                check(text_color.curve == shared_curve, label .. "the cached curve object is shared")
            end
        end
        check_low_points(curve_points(button), WARRIOR_RGB[1], WARRIOR_RGB[2], WARRIOR_RGB[3], label)
        -- Pandemic glow registration.
        eq(button.calls.ClearPandemicRegions or 0, 1, label .. "clear-first runs once")
        eq(button.calls.AddPandemicRegion or 0, 4, label .. "four regions registered")
        eq(#button.textures, 9, label .. "icon + static border + glow edges (no extra textures)")
        check_glow_tint(button, WARRIOR_RGB[1], WARRIOR_RGB[2], WARRIOR_RGB[3], label)
        local static_border = 0
        for _, tex in ipairs(button.textures) do
            if type(tex.color) == "table" and tex.color[1] == 0.05 and tex.color[2] == 0.05 then
                static_border = static_border + 1
            end
        end
        eq(static_border, 4, label .. "static 1 px border still built alongside the glow")
    end

    -- Re-style idempotence: a pooled button re-styled twice registers nothing more.
    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    local buff_style = buffs and buffs.groups.buffs.options.initializeFrame
    local pooled = buffs and buffs.children.buffs and buffs.children.buffs[1]
    check(type(buff_style) == "function" and pooled ~= nil, "expiry glow idempotence: pooled button available")
    if type(buff_style) == "function" and pooled ~= nil then
        buff_style(pooled)
        buff_style(pooled)
        eq(pooled.calls.AddPandemicRegion or 0, 4, "expiry glow idempotence: re-style registers nothing more")
        eq(pooled.calls.ClearPandemicRegions or 0, 1, "expiry glow idempotence: re-style does not re-clear")
        eq(#pooled.pandemic_regions, 4, "expiry glow idempotence: still exactly four regions")
    end

    -- animate_ui == false: entry animation off, STATIC pandemic region on
    -- (documented decision: the region is not an animation).
    local h_off = boot({
        curve_surface = true, pandemic_register = true,
        anim_create_group = true, anim_register = true, animate_ui = false,
        class_color_rgb = WARRIOR_RGB,
    })
    eq(h_off.A.ui_animation_enabled(h_off.ST), false, "expiry glow reduced motion: animate_ui == false")
    for index, button in ipairs(glow_buttons(h_off)) do
        local label = "expiry glow reduced motion button " .. index .. ": "
        eq(button.calls.AddAuraAssignedAnimation or 0, 0, label .. "entry animation suppressed")
        eq(button.calls.AddPandemicRegion or 0, 4, label .. "static pandemic region NOT suppressed")
        eq(button.calls.SetDurationText or 0, 1, label .. "duration text still bound")
    end

    -- Opt-out key: == false disables (nil/true enable), styling otherwise intact.
    eq(h.A.option_pandemic_glow(nil), true, "expiry glow opt-out: no db defaults on")
    eq(h.A.option_pandemic_glow({}), true, "expiry glow opt-out: absent key defaults on")
    eq(h.A.option_pandemic_glow({ aura_icons_pandemic_glow = true }), true, "expiry glow opt-out: true enables")
    eq(h.A.option_pandemic_glow({ aura_icons_pandemic_glow = false }), false, "expiry glow opt-out: false disables")
    local h_no = boot({
        pandemic_register = true, pandemic_glow = false, class_color_rgb = WARRIOR_RGB,
    })
    eq(h_no.inited, true, "expiry glow opt-out: init succeeds")
    for index, button in ipairs(glow_buttons(h_no)) do
        local label = "expiry glow opt-out button " .. index .. ": "
        eq(button.calls.AddPandemicRegion or 0, 0, label .. "nothing registered")
        eq(button.calls.ClearPandemicRegions or 0, 0, label .. "clear-first never runs")
        eq(#button.textures, 5, label .. "icon + static border only, no glow textures created")
        eq(button.calls.SetIcon or 0, 1, label .. "icon still bound")
        eq(button.calls.SetDurationText or 0, 1, label .. "duration text still bound")
    end

    -- Colour unavailable (surface absent): red fallback endpoint + tint.
    local h_absent = boot({
        curve_surface = true, pandemic_register = true, class_color_mode = "absent",
    })
    local absent_buttons = glow_buttons(h_absent)
    eq(#absent_buttons, 6, "expiry glow fallback: buttons were styled")
    if absent_buttons[1] ~= nil then
        check_low_points(curve_points(absent_buttons[1]), 1.0, 0.25, 0.25,
            "expiry glow fallback (absent colour): ")
        check_glow_tint(absent_buttons[1], 1.0, 0.25, 0.25, "expiry glow fallback (absent colour): ")
    end
    -- Colour door raising: swallowed by the resolver, red endpoint remains.
    local h_raises = boot({ curve_surface = true, class_color_mode = "raises" })
    local raises_buttons = glow_buttons(h_raises)
    if raises_buttons[1] ~= nil then
        check_low_points(curve_points(raises_buttons[1]), 1.0, 0.25, 0.25,
            "expiry glow fallback (raising colour): ")
    end

    -- Probeless buttons (no pandemic surface, no curve surface): styling
    -- completes, the probe precedes any glow texture creation, and the
    -- plain SetDurationText fallback is unchanged (options nil).
    local h_plain = boot({})
    eq(h_plain.inited, true, "expiry glow probeless: init succeeds")
    for index, button in ipairs(glow_buttons(h_plain)) do
        local label = "expiry glow probeless button " .. index .. ": "
        eq(button.AddPandemicRegion, nil, label .. "mock offers no pandemic surface")
        eq(#button.textures, 5, label .. "no glow texture created behind the probe")
        eq(button.calls.SetIcon or 0, 1, label .. "icon bound")
        eq(button.calls.SetDurationText or 0, 1, label .. "duration text bound")
        eq(button.duration_options, nil, label .. "plain duration-text fallback unchanged")
    end

    -- A raising AddPandemicRegion is swallowed: later styling steps still run.
    local h_raise = new_harness({
        curve_surface = true, pandemic_register = true, class_color_rgb = WARRIOR_RGB,
    })
    h_raise.button_pandemic_raises = true
    eq(h_raise.A.init(h_raise.ST), true, "expiry glow raising register: init still succeeds")
    for index, button in ipairs(glow_buttons(h_raise)) do
        local label = "expiry glow raising register button " .. index .. ": "
        eq(button.calls.AddPandemicRegion or 0, 1, label .. "registration attempted once, then swallowed")
        eq(#button.pandemic_regions, 0, label .. "no region held after the failure")
        eq(button.calls.SetDurationText or 0, 1, label .. "later styling steps still ran")
    end
end

--=========================================================================================
-- 17. Weapon-enchant native display REMOVED (operator correction + amendment,
-- 2026-12-13 rework): the always-on AddItemEnchantment registration landed
-- earlier this wave is gone - permanent enchant icons are clutter and the
-- actionable signal is definite absence, which now lives producer-side in
-- the class consumers (shaman weave_imbue_*_missing, rogue
-- rogue_poison_*_missing) for the center-screen alert group. There is no
-- public remove on the client container, so removal is by construction: the
-- module never registers. This mock deliberately OFFERS the surface so a
-- re-added registration fails these pins by call count.
--=========================================================================================
do
    -- Capable boot (surface offered): zero registrations, either container.
    local h = boot({ enchant_register = true })
    eq(h.inited, true, "enchant removed: init succeeds with the surface present")
    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    local longbuffs = find_frame(h, "SwedgeTimerAuraIconsLongBuffs")
    local debuffs = find_frame(h, "SwedgeTimerAuraIconsDebuffs")
    check(buffs ~= nil and longbuffs ~= nil and debuffs ~= nil, "enchant removed: all containers exist")
    eq(buffs.calls.AddItemEnchantment or 0, 0, "enchant removed: the buffs container never registers an enchantment")
    eq(longbuffs.calls.AddItemEnchantment or 0, 0, "enchant removed: the long-buffs container never registers an enchantment")
    eq(debuffs.calls.AddItemEnchantment or 0, 0, "enchant removed: the debuffs container never registers an enchantment")
    eq(buffs.enchantments[0], nil, "enchant removed: no MainHand enchantment frame is assigned")
    eq(buffs.enchantments[1], nil, "enchant removed: no OffHand enchantment frame is assigned")
    check(buffs.groups.buffs ~= nil, "enchant removed: the aura group still builds")

    -- Idempotent maintenance: passes never register late either.
    pass(h)
    pass(h)
    eq(buffs.calls.AddItemEnchantment or 0, 0, "enchant removed: maintenance passes never register")

    -- Probeless container: init unaffected (the no-surface path every other
    -- section already boots through).
    local h_plain = boot({})
    eq(h_plain.inited, true, "enchant removed probeless: init succeeds without the surface")
    local plain_buffs = find_frame(h_plain, "SwedgeTimerAuraIconsBuffs")
    eq(plain_buffs.calls.AddItemEnchantment or 0, 0, "enchant removed probeless: nothing registered")
end

--=========================================================================================
-- 18. Long-buff row (2.2.8, bench/audit228_reminders §3/§8 item 3,
-- bench/buildout228_flasks_2026-12-13.md): flask/elixir auras (1800-7200 s)
-- paint on their OWN container at cap 7200; the short row keeps cap 181.
-- The client filter modelled below is origin/forever
-- Blizzard_AuraContainerUtil.lua:159 verbatim in structure:
--   excluded iff duration > maxDuration OR duration == 0
-- (strict >, so an aura at exactly the cap paints; the duration==0 arm is
-- what keeps permanent auras hidden at ANY non-nil cap).
--=========================================================================================
do
    local function client_filter_passes(duration, cap)
        return not (duration > cap or duration == 0)
    end

    local h0 = new_harness({})
    eq(#EXPECTED_SHARED_LONG, 21, "long-buff: the reference flask/elixir set has 21 ids")
    eq(#h0.A.SHARED_LONG, 21, "long-buff: A.SHARED_LONG carries exactly 21 ids")
    same_set(h0.A.SHARED_LONG, EXPECTED_SHARED_LONG, "long-buff: A.SHARED_LONG equals the DB2 chain-proven set")
    eq(h0.A.LONG_BUFF_MAX_DURATION, 7200, "long-buff: LONG_BUFF_MAX_DURATION is 7200")
    eq(h0.A.BUFF_MAX_DURATION, 181, "long-buff: the short-row cap stays 181 (unchanged)")
    eq(h0.A.ROWS.longbuffs.max_duration, 7200, "long-buff: the row descriptor carries the 7200 cap")
    eq(h0.A.ROWS.buffs.max_duration, 181, "long-buff: the buff row descriptor keeps 181")
    same_set(h0.A.build_longbuff_list(), EXPECTED_SHARED_LONG, "long-buff: build_longbuff_list with no class returns the shared set only")
    same_set(h0.A.build_longbuff_list("DRUID"), EXPECTED_SHARED_LONG, "long-buff: a class with no long list gets the shared set only")
    local function with_long(class)
        local list = deep_copy(EXPECTED_SHARED_LONG)
        for _, id in ipairs(EXPECTED_LONG_CLASS[class] or {}) do list[#list + 1] = id end
        return list
    end
    same_set(h0.A.build_longbuff_list("SHAMAN"), with_long("SHAMAN"), "long-buff follow-up: shaman long list = shared + {408510}")
    same_set(h0.A.build_longbuff_list("PALADIN"), with_long("PALADIN"), "long-buff follow-up: paladin long list = shared + {25780}")
    same_set(h0.A.build_longbuff_list("HUNTER"), with_long("HUNTER"), "long-buff follow-up: hunter long list = shared + {5384}")
    same_set(h0.A.build_longbuff_list("WARRIOR"), with_long("WARRIOR"), "long-buff follow-up: warrior long list = shared + {} (Oath of Light in class-utility row)")
    same_set(h0.A.LONG_BUFFS.PALADIN, EXPECTED_LONG_CLASS.PALADIN, "long-buff follow-up: A.LONG_BUFFS.PALADIN exact set")
    same_set(h0.A.LONG_BUFFS.HUNTER, EXPECTED_LONG_CLASS.HUNTER, "long-buff follow-up: A.LONG_BUFFS.HUNTER exact set")
    same_set(h0.A.LONG_BUFFS.WARRIOR, EXPECTED_LONG_CLASS.WARRIOR, "long-buff follow-up: A.LONG_BUFFS.WARRIOR exact set")
    same_set(h0.A.LONG_BUFFS.SHAMAN, EXPECTED_LONG_CLASS.SHAMAN, "long-buff follow-up: A.LONG_BUFFS.SHAMAN exact set")
    eq(h0.A.LONG_BUFFS.DRUID, nil, "long-buff follow-up: no druid long list")
    eq(h0.A.LONG_BUFFS.ROGUE, nil, "long-buff follow-up: no rogue long list")
    -- Move-not-copy: none of the three census ids remains in ANY short list.
    for _, class in ipairs(CLASSES) do
        local short_set = set_of(h0.A.BUFFS[class])
        for _, id in ipairs({ 25780, 5384, 1328548, 408510 }) do
            eq(short_set[id], nil, "long-buff follow-up move: short " .. class .. " list carries no " .. id)
        end
    end
    local mutated = h0.A.build_longbuff_list("PALADIN")
    mutated[#mutated + 1] = 999999
    eq(#h0.A.SHARED_LONG, 21, "long-buff: build_longbuff_list returns a copy (shared source unmutated)")
    eq(#h0.A.LONG_BUFFS.PALADIN, 1, "long-buff: build_longbuff_list returns a copy (class source unmutated)")

    -- Filter semantics at the shipped caps (the mutation-proof core: revert
    -- LONG_BUFF_MAX_DURATION to 181 and the flask pins below fail).
    local long_cap, short_cap = h0.A.LONG_BUFF_MAX_DURATION, h0.A.BUFF_MAX_DURATION
    check(client_filter_passes(7200, long_cap), "long-buff filter: a 7200 s flask paints at cap 7200 (strict >)")
    check(client_filter_passes(3600, long_cap), "long-buff filter: a 3600 s elixir paints at cap 7200")
    check(client_filter_passes(1800, long_cap), "long-buff filter: an 1800 s elixir paints at cap 7200")
    check(not client_filter_passes(7200, short_cap), "long-buff filter: a 7200 s flask is hidden at the 181 short cap")
    check(not client_filter_passes(1800, short_cap), "long-buff filter: an 1800 s elixir is hidden at the 181 short cap")
    check(client_filter_passes(1800, long_cap) and not client_filter_passes(1800, short_cap),
        "long-buff filter: Righteous Fury (1800 s) paints on the long container and is filtered on the short row")
    check(client_filter_passes(360, long_cap) and not client_filter_passes(360, short_cap),
        "long-buff filter: Feign Death (360 s) paints on the long container and is filtered on the short row")
    check(client_filter_passes(300, long_cap) and not client_filter_passes(300, short_cap),
        "long-buff filter: Oath of Light (300 s) paints on the long container and is filtered on the short row")
    check(not client_filter_passes(0, long_cap), "long-buff filter: a permanent (0 s) aura stays hidden at cap 7200")
    check(not client_filter_passes(0, short_cap), "long-buff filter: a permanent (0 s) aura stays hidden at cap 181")
    check(client_filter_passes(180, short_cap), "long-buff filter: the 180 s Battle Shout still paints at cap 181")
    check(not client_filter_passes(7201, long_cap), "long-buff filter: >7200 s stays hidden at the long cap")

    -- Live container: exact set, disjoint from the short row, stacking above it.
    local h = boot({})
    eq(h.inited, true, "long-buff: init succeeds")
    local longbuffs = find_frame(h, "SwedgeTimerAuraIconsLongBuffs")
    local buffs = find_frame(h, "SwedgeTimerAuraIconsBuffs")
    check(longbuffs ~= nil, "long-buff: the container exists by name")
    if longbuffs ~= nil and buffs ~= nil then
        local long_set = longbuffs.groups.longbuffs.options.candidateFilters.includeSpellIDs
        for _, id in ipairs(EXPECTED_SHARED_LONG) do
            eq(long_set[id], true, "long-buff: live includeSpellIDs carries flask/elixir aura " .. id)
            eq(buffs.groups.buffs.options.candidateFilters.includeSpellIDs[id], nil,
                "long-buff: aura " .. id .. " is never in the short-row include set")
        end
        eq(longbuffs.groups.longbuffs.options.candidateFilters.maxDuration, 7200,
            "long-buff: live maxDuration is 7200")
        eq(long_set[1328548], nil, "long-buff follow-up: warrior live long set carries no Oath of Light 1328548 (class-utility row)")
        eq(long_set[25780], nil, "long-buff follow-up: warrior live long set carries no paladin Righteous Fury")
        eq(long_set[5384], nil, "long-buff follow-up: warrior live long set carries no hunter Feign Death")
        -- Stacking (warrior harness: ranged bar top is the anchor, base gap 4,
        -- height 20 + clearance 16 per band): debuff 4, buff 40, long 76.
        eq(point_of(longbuffs).y, 76, "long-buff: the row stacks one band above the buff row")
        eq(point_of(longbuffs).relative, h.bars.ranged, "long-buff: the row anchors to the same topmost bar")
        eq(longbuffs.shown, true, "long-buff: shown with a visible bar")
        -- Debuffs off collapses the debuff band only: buff 4, long 40.
        clear_calls(h)
        h.class_db.aura_icons_show_debuffs = false
        pass(h)
        eq(point_of(longbuffs).y, 40, "long-buff: with debuffs off the long row sits one band above the collapsed buff row")
        h.class_db.aura_icons_show_debuffs = nil
        pass(h)
        eq(point_of(longbuffs).y, 76, "long-buff: restoring debuffs restores the full stack")
        -- Master toggle hides the long row with the others (no new key).
        h.class_db.aura_icons_enabled = false
        pass(h)
        eq(longbuffs.shown, false, "long-buff: aura_icons_enabled == false hides the long row")
        h.class_db.aura_icons_enabled = nil
        pass(h)
        eq(longbuffs.shown, true, "long-buff: nil enabled shows the long row again")
    end

    -- Paladin live container: RF + Oath ride the long row only.
    local hp = boot({ class = "PALADIN" })
    eq(hp.inited, true, "long-buff follow-up: paladin init succeeds")
    local plong = find_frame(hp, "SwedgeTimerAuraIconsLongBuffs")
    local pbuffs = find_frame(hp, "SwedgeTimerAuraIconsBuffs")
    check(plong ~= nil and pbuffs ~= nil, "long-buff follow-up: paladin containers exist")
    if plong ~= nil and pbuffs ~= nil then
        local pset = plong.groups.longbuffs.options.candidateFilters.includeSpellIDs
        local pshort = pbuffs.groups.buffs.options.candidateFilters.includeSpellIDs
        eq(pset[25780], true, "long-buff follow-up: paladin live long set carries Righteous Fury 25780")
        eq(pset[1328548], nil, "long-buff follow-up: paladin live long set carries no Oath of Light 1328548 (class-utility row)")
        eq(pshort[25780], nil, "long-buff follow-up: paladin live short set carries no Righteous Fury")
        eq(pshort[1328548], nil, "long-buff follow-up: paladin live short set carries no Oath of Light")
        eq((set_of(hp.A.state.lists.longbuffs))[25780], 1, "long-buff follow-up: built paladin long list carries RF")
    end

    -- Classic families: the long id table is inert data (like BUFFS); the gate
    -- already proves zero frames/lists are built there (section 1). Pin that
    -- init stays a no-op with the long row present in the module.
    local hc = new_harness({ family = "ERA" })
    eq(hc.A.available, false, "long-buff classic: unavailable off Forever")
    eq(hc.A.init(hc.ST), false, "long-buff classic: init is a no-op off Forever")
    eq(#hc.created, 0, "long-buff classic: zero frames off Forever (no long container)")
end


print("")
print(string.format("%d checks, %d failures", checks, failures))
if failures > 0 then os.exit(1) end
os.exit(0)
