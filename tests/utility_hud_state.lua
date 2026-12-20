-- tests/utility_hud_state.lua: offline tests for utility_hud.lua (Right-Side Utility
-- Cooldown HUD).
--
-- Covers:
--   * UH.DEFAULTS parity with config_presets.lua ST.class_defaults (x = +205, y = -96)
--   * All 6 supported classes + unsupported class (MAGE) safe no-op
--   * Spell-known auto-hide (confirmed not_known hides, unknown stays fail-visible, unlocked
--     Design Mode shows looping preview capped at 6 icons)
--   * Numeric cooldown swipe, GCD filter (<= 1.51 s ignored), countdown text & desaturate
--   * Forever secret-safe native duration-object pass-through (ignore_gcd = true passed
--     directly to api.get_spell_cooldown_duration, handed to SetCooldownFromDurationObject +
--     DurationTextBinding with zero secret number reads)
--   * Layout geometry (grid wrapping, horizontal, vertical) & visibility gates
--   * Design Mode registration (key = "utility_hud", save, reset, lock)
--   * Consumable item slots (2026-12-13 HU-12): family/class id resolution,
--     bag-count known gate, restricted/unknown/skeleton grey faces (unknown
--     is never ready), dashboard toggle gate, canaccess nil-guards
--
-- Plain Lua 5.1, no WoW client needed: lua5.1 tests/utility_hud_state.lua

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

local SECRETS = {}
local function secret(v)
    SECRETS[v] = true
    return v
end

local function make_sandbox(opts)
    opts = opts or {}
    local sb = {
        now = opts.clock or 500,
        family = opts.family or "FOREVER",
        in_combat = opts.in_combat == true,
        target_attackable = opts.target_attackable == true,
        cooldowns = opts.cooldowns or {},
        known = opts.known or {},
        known_states = opts.known_states or {},
        secrecy = opts.secrecy or {},
        dur_objs = opts.dur_objs or {},
        item_counts = opts.item_counts or {},
        item_cooldowns = opts.item_cooldowns or {},
        race_file = opts.race_file,
        race_localized = opts.race_localized,
        dur_obj_calls = {},
        design_elements = {},
        class_db = opts.class_db or {},
        by_name = {},
        created = {},
    }

    local function new_tex()
        return {
            shown = true, desaturated = false, texture = nil, color = nil,
            SetAllPoints = function() end,
            SetTexCoord = function() end,
            SetTexture = function(self, t) self.texture = t end,
            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            SetDesaturated = function(self, d) self.desaturated = d == true end,
            ClearAllPoints = function() end,
            SetPoint = function() end,
            SetHeight = function(self, h) self.h = h end,
            SetWidth = function(self, w) self.w = w end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
        }
    end

    local function new_fs()
        return {
            shown = true, text = "", color = nil,
            SetPoint = function() end,
            SetFont = function() return true end,
            SetShadowColor = function(self, r, g, b, a) self.shadow_color = { r, g, b, a } end,
            SetShadowOffset = function(self, x, y) self.shadow_offset = { x, y } end,
            GetFont = function() return "Fonts\\FRIZQT__.TTF", 13, "OUTLINE" end,
            SetText = function(self, t) self.text = t end,
            SetTextColor = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
        }
    end

    local function new_frame(kind, name, parent)
        local f = {
            kind = kind, name = name, parent = parent,
            shown = true, width = 28, height = 28, scale = 1, level = 10,
            cx = 500, cy = 400, eff_scale = 1, mouse_enabled = false,
            movable = false, clamped = false, strata = nil, drag_btn = nil, moving = false,
            points = {}, events = {}, scripts = {},
            cd_start = nil, cd_dur = nil, cd_obj = nil, cd_clear_if_zero = nil,
        }
        function f:SetSize(w, h) self.width, self.height = w, h end
        function f:GetWidth() return self.width end
        function f:GetHeight() return self.height end
        function f:SetScale(s) self.scale = s end
        function f:GetScale() return self.scale end
        function f:GetEffectiveScale() return self.eff_scale end
        function f:GetCenter() return self.cx, self.cy end
        function f:SetFrameStrata(s) self.strata = s end
        function f:SetClampedToScreen(c) self.clamped = c == true end
        function f:SetMovable(m) self.movable = m == true end
        function f:RegisterForDrag(btn) self.drag_btn = btn end
        function f:EnableMouse(e) self.mouse_enabled = e == true end
        function f:StartMoving() self.moving = true end
        function f:StopMovingOrSizing() self.moving = false end
        function f:ClearAllPoints() self.points = {} end
        function f:SetPoint(pt, rel, rpt, x, y)
            self.points[#self.points + 1] = { pt, rel, rpt, x, y }
            self.last_point = self.points[#self.points]
        end
        function f:SetAllPoints() end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:IsShown() return self.shown end
        function f:GetFrameLevel() return self.level end
        function f:SetFrameLevel(l) self.level = l end
        function f:SetDrawEdge() end
        function f:SetHideCountdownNumbers() end
        function f:SetCooldown(s, d) self.cd_start, self.cd_dur = s, d end
        function f:SetCooldownFromDurationObject(obj, clear_if_zero)
            self.cd_obj = obj
            self.cd_clear_if_zero = clear_if_zero
        end
        function f:RegisterEvent(ev) self.events[ev] = true end
        function f:SetScript(sc, fn) self.scripts[sc] = fn end
        function f:CreateTexture() return new_tex() end
        function f:CreateFontString() return new_fs() end
        sb.created[#sb.created + 1] = f
        if name then sb.by_name[name] = f end
        return f
    end

    local ST = {
        player_class = opts.class or "HUNTER",
        in_combat = sb.in_combat,
        db = { profile = { enabled = opts.profile_enabled ~= false } },
        get_class_table = function() return sb.class_db end,
    }
    for _, c in ipairs({ "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
        "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }) do
        ST[c] = {}
    end

    local st = {
        family = sb.family,
        utils = {
            print_msg = function() end,
            apply_font = function() return true end,
            fetch_font_path = function() return "Fonts\\FRIZQT__.TTF" end,
        },
        guard = { label = function() end },
        designmode = {
            registry = { by_key = {} },
            register_element = function(desc)
                sb.design_elements[desc.key] = desc
                sb.design_registered_calls = (sb.design_registered_calls or 0) + 1
            end,
        },
        api = {
            get_class_color_table = function(_, a) return { 1, 1, 1, a or 1 } end,
            get_time = function() return sb.now end,
            is_secret = function(v) return SECRETS[v] == true end,
            GetSpellInfo = function(id) return "Spell_" .. tostring(id), nil, "icon_" .. tostring(id) end,
            get_spell_query = function(name, id)
                if sb.family == "TBC" or sb.family == "WRATH" then return name or id end
                return id or name
            end,
            GetSpellCooldown = function(q)
                local cd = sb.cooldowns[q]
                if cd == nil then return 0, 0, 1, 1, false end
                return cd.start, cd.duration, 1, 1, cd.restricted == true
            end,
            is_spell_known = function(q)
                if sb.known[q] ~= nil then return sb.known[q] end
                return opts.default_known ~= false
            end,
            is_spell_known_state = function(q, fb)
                local st_v = sb.known_states[q] or (fb and sb.known_states[fb])
                if st_v == "unknown" then return nil, "unknown" end
                if sb.known[q] ~= nil then return sb.known[q], sb.known[q] and "known" or "not_known" end
                if fb and sb.known[fb] ~= nil then return sb.known[fb], sb.known[fb] and "known" or "not_known" end
                local k = opts.default_known ~= false
                return k, k and "known" or "not_known"
            end,
            get_spell_cooldown_secrecy = function(q) return sb.secrecy[q] == true end,
            -- Consumable item reads (compat contract): count nil = unknown;
            -- cooldown (start, duration, enabled, restricted?) with the
            -- additive restricted flag.
            GetItemCount = function(id) return sb.item_counts[id] end,
            GetItemCooldown = function(id)
                local cd = sb.item_cooldowns[id]
                if cd == nil then return 0, 0, 0 end
                return cd.start or 0, cd.duration or 0, cd.enabled or 0, cd.restricted
            end,
            GetItemIcon = function(id) return "itemicon_" .. tostring(id) end,
            get_spell_cooldown_duration = function(spell, ignore_gcd)
                sb.dur_obj_calls[#sb.dur_obj_calls + 1] = { spell = spell, ignore_gcd = ignore_gcd }
                return sb.dur_objs[spell] or sb.dur_objs.default
            end,
            create_duration_text_binding = function()
                local b = { enabled = false, duration_obj = nil, zero_text = nil, expired_text = nil }
                function b:SetFontString() end
                function b:SetFormatter() end
                function b:SetUpdateInterval() end
                function b:SetZeroDurationText(t) self.zero_text = t end
                function b:SetExpiredText(t) self.expired_text = t end
                function b:SetTextColorCurve() end
                function b:SetDuration(obj) self.duration_obj = obj end
                function b:Enable() self.enabled = true end
                function b:Disable() self.enabled = false end
                sb.last_binding = b
                return b
            end,
            create_duration_number_formatter = function() return {} end,
            create_duration_text_color_curve = function() return {}, "remaining" end,
        },
    }

    local env = setmetatable({}, { __index = _G })
    env._G = env
    env.UIParent = new_frame("Frame", "UIParent")
    env.CreateFrame = function(kind, name, parent) return new_frame(kind, name, parent) end
    env.InCombatLockdown = function() return sb.in_combat end
    env.UnitRace = function() return sb.race_localized, sb.race_file end
    env.UnitExists = function(u) return u == "target" and sb.target_attackable end
    env.UnitCanAttack = function() return sb.target_attackable end
    if not opts.omit_canaccess then
        env.canaccessvalue = function(v) return SECRETS[v] ~= true end
        env.canaccessallvalues = function(a, b) return SECRETS[a] ~= true and SECRETS[b] ~= true end
    end
    env.LibStub = function(major)
        if major == "AceAddon-3.0" then return { GetAddon = function() return ST end } end
        return {}
    end

    for _, rel in ipairs({ "config_presets.lua", "utility_hud.lua" }) do
        local chunk = assert(loadfile(ROOT .. rel))
        setfenv(chunk, env)
        chunk("SwedgeTimer", st)
    end

    return { ST = ST, st = st, sb = sb, UH = st.utility_hud, env = env }
end

-- 1. Defaults parity between UH.DEFAULTS and ST.class_defaults
do
    local b = make_sandbox()
    for k, v in pairs(b.UH.DEFAULTS) do
        eq(b.ST.class_defaults[k], v, "defaults parity: ST.class_defaults." .. k)
    end
    eq(b.UH.DEFAULTS.utility_hud_x, 205, "default utility_hud_x is +205 (right of bars)")
    eq(b.UH.DEFAULTS.utility_hud_y, -96, "default utility_hud_y is -96")
end

-- 2. All 6 classes supported; MAGE unsupported safe no-op
do
    for _, cls in ipairs({ "HUNTER", "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "ROGUE" }) do
        local b = make_sandbox({ class = cls })
        local slots = b.UH.get_slots(cls)
        check(type(slots) == "table" and #slots >= 7, cls .. ": has >= 7 utility slots")
        eq(b.UH.options_visible(b.ST), true, cls .. ": options_visible is true")
        eq(b.UH.init(b.ST), true, cls .. ": init succeeds")
        check(b.UH.frame ~= nil and #b.UH.icons == #slots, cls .. ": built matching icon frames")
        -- v2.3.0 text pass: all three Utility text surfaces carry the house
        -- 1px shadow fallback (outline=none legibility).
        local ui_icon = b.UH.icons[1]
        if ui_icon then
            eq(ui_icon.text.shadow_offset and ui_icon.text.shadow_offset[1], 1,
                cls .. ": utility icon text shadow offset x is 1")
            eq(ui_icon.text.shadow_offset and ui_icon.text.shadow_offset[2], -1,
                cls .. ": utility icon text shadow offset y is -1")
            eq(ui_icon.count_text.shadow_offset and ui_icon.count_text.shadow_offset[1], 1,
                cls .. ": utility count text shadow offset is applied")
        end
    end

    local mage = make_sandbox({ class = "MAGE" })
    eq(mage.UH.options_visible(mage.ST), false, "MAGE: options_visible is false")
    eq(mage.UH.init(mage.ST), false, "MAGE: init safely returns false")
    eq(mage.UH.frame, nil, "MAGE: creates no frame")

    local function find_icon(icons, key)
        for i = 1, #icons do
            if icons[i].slot.key == key then
                return icons[i]
            end
        end
        return nil
    end

    -- Wave 3 Forever raid slots: Druid Berserk (417141). Rogue Death Mark is
    -- deliberately NOT a Utility slot (review fix): it is a Forever rotation
    -- finisher owned by the Main HUD, so only one cooldown swipe may exist.
    local dr = make_sandbox({ class = "DRUID", default_known = false, known = { [417141] = true } })
    dr.UH.init(dr.ST)
    local berserk_icon = find_icon(dr.UH.icons, "berserk")
    check(berserk_icon ~= nil, "DRUID Berserk slot exists")
    eq(berserk_icon:IsShown(), true, "DRUID Berserk (417141) shown when learned")
    dr.sb.known[417141] = false
    dr.UH.invalidate_known_cache()
    dr.UH.layout(dr.ST)
    eq(berserk_icon:IsShown(), false, "DRUID Berserk auto-hides when unlearned")

    local rg = make_sandbox({ class = "ROGUE", default_known = false, known = { [1325756] = true } })
    rg.UH.init(rg.ST)
    eq(find_icon(rg.UH.icons, "death_mark"), nil,
        "ROGUE Death Mark has no Utility slot (Main HUD owns the cooldown face)")
end

-- 3. Spell-known auto-hide + unlocked preview cap (6 icons)
do
    local b = make_sandbox({
        class = "HUNTER",
        default_known = false,
        known = { [3045] = true, [5384] = true }, -- Rapid Fire & Feign Death learned
        known_states = { [19263] = "unknown" },    -- Deterrence unknown -> fail-visible
    })
    b.UH.init(b.ST)
    local icons = b.UH.icons
    local by_key = {}
    for i = 1, #icons do by_key[icons[i].slot.key] = icons[i] end
    eq(by_key.rapid_fire:IsShown(), true, "known Rapid Fire shown")
    eq(by_key.feign_death:IsShown(), true, "known Feign Death shown")
    eq(by_key.deterrence:IsShown(), true, "unknown Deterrence fail-visible")
    eq(by_key.scatter_shot:IsShown(), false, "unlearned Scatter Shot hidden")
    eq(by_key.readiness:IsShown(), false, "unlearned Readiness hidden")

    -- Design mode / unlocked shows up to 6 preview slots even when unlearned
    b.sb.class_db.utility_hud_locked = false
    b.UH.apply_settings(b.ST)
    local shown_cnt = 0
    for i = 1, #icons do
        if icons[i]:IsShown() then shown_cnt = shown_cnt + 1 end
    end
    eq(shown_cnt, 6, "unlocked Design Mode shows 6-icon preview regardless of spellbook")
end

-- 4. Numeric cooldowns + GCD ignore + grid layout math
do
    local b = make_sandbox({
        class = "WARRIOR",
        family = "ERA",
        clock = 1000,
        cooldowns = {
            [871] = { start = 995, duration = 12 },   -- Shield Wall: 7s left
            [12975] = { start = 999, duration = 1.5 }, -- Last Stand: GCD-only (ignored)
        },
    })
    b.UH.init(b.ST)
    local sw, ls = b.UH.icons[1], b.UH.icons[2]
    eq(sw.cooldown.shown, true, "numeric CD: shows swipe")
    eq(sw.cooldown.cd_start, 995, "numeric CD: swipe start set")
    eq(sw.cooldown.cd_dur, 12, "numeric CD: swipe dur set")
    eq(sw.text.shown, true, "numeric CD: text shown")
    eq(sw.text.text, "7", "numeric CD: text reads 7s")
    eq(sw.texture.desaturated, true, "numeric CD: icon desaturated while on CD")
    eq(ls.cooldown.shown, false, "GCD read (<=1.51s) does not arm CD swipe")
    eq(ls.texture.desaturated, false, "GCD read does not desaturate")

    -- Grid 6-col geometry: icon 1 at (0,0), icon 5 at (4*31, 0), icon 7 wraps to (0, -31)
    eq(sw.last_point[4], 0, "grid slot 1 x = 0")
    eq(sw.last_point[5], 0, "grid slot 1 y = 0")
    local pummel = b.UH.icons[5] -- col 4, row 0 -> (124, 0)
    eq(pummel.last_point[4], 124, "grid slot 5 x = 124")
    eq(pummel.last_point[5], 0, "grid slot 5 y = 0")
end

-- 5. Forever secret-safe native DurationObject sink (ignore_gcd = true)
do
    local fake_obj = { opaque = "forever_cd_obj" }
    local sec_start, sec_dur = secret(990), secret(60)
    local b = make_sandbox({
        class = "HUNTER",
        family = "FOREVER",
        cooldowns = {
            [3045] = { start = sec_start, duration = sec_dur, restricted = true },
        },
        dur_objs = { [3045] = fake_obj },
    })
    b.UH.init(b.ST)
    local rf
    for i = 1, #b.UH.icons do
        if b.UH.icons[i].slot.key == "rapid_fire" then rf = b.UH.icons[i] break end
    end
    check(#b.sb.dur_obj_calls >= 1, "Forever restricted: calls get_spell_cooldown_duration")
    eq(b.sb.dur_obj_calls[1].spell, 3045, "Forever restricted: queried Rapid Fire spell id")
    eq(b.sb.dur_obj_calls[1].ignore_gcd, true, "Forever restricted: passes ignore_gcd = true")
    eq(rf.cooldown.cd_obj, fake_obj, "Forever restricted: passes opaque object to SetCooldownFromDurationObject")
    eq(rf.cooldown.cd_clear_if_zero, true, "Forever restricted: clearIfZero is true")
    check(b.sb.last_binding ~= nil and b.sb.last_binding.duration_obj == fake_obj and b.sb.last_binding.enabled,
        "Forever restricted: binds DurationTextBinding cleanly")
end

-- 6. Visibility gates + Design Mode registration
do
    local b = make_sandbox({ class = "ROGUE", in_combat = false, target_attackable = false })
    b.sb.class_db.utility_hud_visibility_key = "in_combat"
    b.UH.init(b.ST)
    eq(b.UH.frame:IsShown(), false, "visibility in_combat hides out of combat")
    b.ST.in_combat = true
    b.UH.update(b.ST, 500)
    eq(b.UH.frame:IsShown(), true, "visibility in_combat shows in combat")

    local desc = b.sb.design_elements.utility_hud
    check(desc ~= nil, "Design Mode registered utility_hud element")
    if desc then
        desc.save(240.4, -88.6)
        eq(b.sb.class_db.utility_hud_x, 240, "Design Mode save rounds X")
        eq(b.sb.class_db.utility_hud_y, -89, "Design Mode save rounds Y")
        desc.reset()
        eq(b.sb.class_db.utility_hud_x, 205, "Design Mode reset restores default X")
        eq(b.sb.class_db.utility_hud_y, -96, "Design Mode reset restores default Y")
        desc.lock.set(false)
        eq(desc.lock.get(), false, "Design Mode unlock propagates")
        desc.lock.set(true)
        eq(desc.lock.get(), true, "Design Mode re-lock propagates")
    end
    -- 7. Direct mouse drag when unlocked + Forever Hunter/Shaman raid utility CDs
    b.ST.in_combat = false
    b.UH.frame.cx, b.UH.frame.cy = 720, 310 -- UIParent center is (500, 400) -> +220, -90
    eq(b.UH.frame.mouse_enabled, false, "locked Utility HUD is click-through (mouse_enabled=false)")
    b.UH.frame.scripts.OnDragStart(b.UH.frame)
    eq(b.UH.frame.moving, false, "drag refuses when locked")
    b.sb.class_db.utility_hud_locked = false
    b.UH.apply_settings(b.ST)
    eq(b.UH.frame.mouse_enabled, true, "unlocked Utility HUD enables mouse for direct drag")
    b.UH.frame.scripts.OnDragStart(b.UH.frame)
    eq(b.UH.frame.moving, true, "unlocked Utility HUD starts moving on drag")
    b.UH.frame.scripts.OnDragStop(b.UH.frame)
    eq(b.UH.frame.moving, false, "drag stops cleanly")
    eq(b.sb.class_db.utility_hud_x, 220, "direct drag saves rounded X offset")
    eq(b.sb.class_db.utility_hud_y, -90, "direct drag saves rounded Y offset")

    local h_raid = make_sandbox({
        class = "HUNTER", family = "FOREVER", default_known = false,
        known = { [19552] = true, [34477] = true, [1543] = true },
    })
    h_raid.UH.init(h_raid.ST)
    local h_keys = {}
    for i = 1, #h_raid.UH.icons do
        local ic = h_raid.UH.icons[i]
        h_keys[ic.slot.key] = ic:IsShown()
    end
    eq(h_keys.deadly_aspects, true, "HUNTER Deadly Aspects (19552) slot present and shown when learned")
    eq(h_keys.misdirection, true, "HUNTER Misdirection (34477) slot present and shown when learned")
    eq(h_keys.flare, true, "HUNTER Flare (1543) slot present and shown when learned")

    local s_raid = make_sandbox({
        class = "SHAMAN", family = "FOREVER", default_known = false,
        known = { [425336] = true, [30823] = true },
    })
    s_raid.UH.init(s_raid.ST)
    local s_keys = {}
    for i = 1, #s_raid.UH.icons do
        local ic = s_raid.UH.icons[i]
        s_keys[ic.slot.key] = ic:IsShown()
    end
    eq(s_keys.rage_of_the_farseer, true, "SHAMAN Rage of the Farseer (425336) slot shown when learned")
    eq(s_keys.shamanistic_rage, true, "SHAMAN Shamanistic Rage (30823) slot shown when learned")

    -- v2.2.5 All-6-Class Forever utility additions
    local v225_checks = {
        { class = "WARRIOR", known = { [402927] = true, [355] = true, [20252] = true }, want = { "victory_rush", "taunt", "intercept" } },
        { class = "PALADIN", known = { [20066] = true }, want = { "repentance" } },
        { class = "SHAMAN",  known = { [36936] = true, [2484] = true }, want = { "totemic_recall", "earthbind_totem" } },
        { class = "DRUID",   known = { [6795] = true }, want = { "growl" } },
        { class = "ROGUE",   known = { [408] = true, [1776] = true }, want = { "kidney_shot", "gouge" } },
        { class = "HUNTER",  known = { [1293241] = true, [1259799] = true }, want = { "summon_hawk_1", "summon_hawk_2", "racial_elunes_light" } },
    }
    for _, spec in ipairs(v225_checks) do
        local m = make_sandbox({ class = spec.class, family = "FOREVER", default_known = false, known = spec.known })
        m.UH.init(m.ST)
        local keys = {}
        for i = 1, #m.UH.icons do
            keys[m.UH.icons[i].slot.key] = m.UH.icons[i]:IsShown()
        end
        for _, k in ipairs(spec.want) do
            eq(keys[k], true, spec.class .. " utility slot " .. k .. " present and shown when learned")
        end
    end

    -- 6 icons per row before wrapping to 2nd row
    local g = make_sandbox({ class = "HUNTER", family = "FOREVER", default_known = true })
    g.UH.init(g.ST)
    eq(g.UH.DEFAULTS.utility_hud_cols, 6, "utility_hud: default cols is 6")
    local row1_y, row2_y
    local visible_idx = 0
    for i = 1, #g.UH.icons do
        local ic = g.UH.icons[i]
        if ic:IsShown() then
            visible_idx = visible_idx + 1
            if visible_idx <= 6 then
                if row1_y == nil then row1_y = ic.last_point[5] end
                eq(ic.last_point[5], row1_y, "utility_hud: icon " .. visible_idx .. " stays on row 1")
            elseif visible_idx == 7 then
                row2_y = ic.last_point[5]
                check(row2_y < row1_y, "utility_hud: icon 7 wraps to row 2")
            end
        end
    end
    check(visible_idx >= 7, "utility_hud: Hunter has at least 7 visible icons to verify 2nd row wrap")

    -- Summon Hawk: two independent guardian icons on the Utility HUD, one per
    -- active hawk (positional entries from CTH.get_hawk_entries). Slot 1 keeps
    -- the shared spell-CD fall-through at zero hawks; slot 2 goes hard-empty so
    -- the shared cooldown never paints twice.
    local hawk_entries = {}
    g.st.class_tools_hud = {
        get_hawk_entries = function()
            return hawk_entries
        end,
    }
    local hawk_icon_1, hawk_icon_2
    local has_hunters_mark = false
    for i = 1, #g.UH.icons do
        if g.UH.icons[i].slot.key == "summon_hawk_1" then
            hawk_icon_1 = g.UH.icons[i]
        elseif g.UH.icons[i].slot.key == "summon_hawk_2" then
            hawk_icon_2 = g.UH.icons[i]
        elseif g.UH.icons[i].slot.key == "hunters_mark" then
            has_hunters_mark = true
        end
    end
    check(hawk_icon_1 ~= nil, "utility_hud: Hunter has summon_hawk_1 icon")
    check(hawk_icon_2 ~= nil, "utility_hud: Hunter has summon_hawk_2 icon")
    eq(g.UH.icons[1] and g.UH.icons[1].slot.key, "summon_hawk_1", "utility_hud: summon_hawk_1 is leftmost (index 1)")
    eq(g.UH.icons[2] and g.UH.icons[2].slot.key, "summon_hawk_2", "utility_hud: summon_hawk_2 is second (index 2)")
    eq(has_hunters_mark, false, "utility_hud: hunters_mark removed from Hunter utility slots")

    -- One active hawk: slot 1 lit green 3px with its own remaining; slot 2 empty.
    hawk_entries = { { start = 988, duration = 18, expires = 1006, remaining = 15 } }
    g.UH.update(g.ST, 1000)
    eq(hawk_icon_1.text.text, "15", "utility_hud summon_hawk_1: shows its own remaining 15s")
    eq(hawk_icon_1.borders.TOP.h, 3, "utility_hud summon_hawk_1: active glow border is 3px")
    eq(hawk_icon_1.count_text.shown, false, "utility_hud summon_hawk_1: no count badge with per-icon faces")
    eq(hawk_icon_2.cooldown.shown, false, "utility_hud summon_hawk_2: hard-empty (no swipe) while slot 1 is the only hawk")
    eq(hawk_icon_2.text.shown, false, "utility_hud summon_hawk_2: hard-empty (no text) while slot 1 is the only hawk")
    eq(hawk_icon_2.borders.TOP.h, 1, "utility_hud summon_hawk_2: 1px border while empty")

    -- Two active hawks: entries expire independently; slot 2 golds while both live.
    hawk_entries = {
        { start = 985, duration = 18, expires = 1003, remaining = 3 },
        { start = 997, duration = 18, expires = 1015, remaining = 15 },
    }
    g.UH.update(g.ST, 1000)
    eq(hawk_icon_1.text.text, "3", "utility_hud summon_hawk_1: shows soonest remaining 3s")
    eq(hawk_icon_2.text.text, "15", "utility_hud summon_hawk_2: shows newest remaining 15s")
    eq(hawk_icon_1.borders.TOP.h, 3, "utility_hud summon_hawk_1: glow border stays 3px at 2 hawks")
    eq(hawk_icon_2.borders.TOP.h, 3, "utility_hud summon_hawk_2: glow border 3px at 2 hawks")
    local h2c = hawk_icon_2._border_color
    check(type(h2c) == "table" and h2c[1] > 0.9 and h2c[2] > 0.7 and h2c[3] < 0.4,
        "utility_hud summon_hawk_2: gold border while both hawks active")
    local h1c = hawk_icon_1._border_color
    check(type(h1c) == "table" and h1c[1] < 0.5 and h1c[2] > 0.7,
        "utility_hud summon_hawk_1: green border while both hawks active")

    -- First hawk expires, second survives: slot 1 empties (falls through to the
    -- generic face), slot 2 keeps its own countdown and drops back to green.
    hawk_entries = { { start = 997, duration = 18, expires = 1015, remaining = 15 } }
    g.UH.update(g.ST, 1000)
    eq(hawk_icon_2.text.text, "15", "utility_hud summon_hawk_2: keeps its countdown after slot 1 expiry")
    hawk_entries = {}
    g.UH.update(g.ST, 1000)
    eq(hawk_icon_1.count_text.shown, false, "utility_hud summon_hawk_1: hides count_text when 0 active")
    eq(hawk_icon_1.borders.TOP.h, 1, "utility_hud summon_hawk_1: restores 1px border when 0 active")
    eq(hawk_icon_2.borders.TOP.h, 1, "utility_hud summon_hawk_2: restores 1px border when 0 active")
    -- P2: face recount + drv stamp from the same updates (diag util2/drv).
    eq(g.UH.last_tick_at, 1000, "P2 util2: UH.update stamps last_tick_at")
    check(type(g.UH.face_counts) == "table"
        and g.UH.face_counts.shown + g.UH.face_counts.hidden == #g.UH.icons,
        "P2 util2: face_counts partitions the icons")
end

-- Per-ability dashboard switch gate (2026-12-12): utility_hud_show_<key> is
-- nil-safe (absent = shown, == false hides) and read via rawget in layout.
do
    local b = make_sandbox({ class = "HUNTER", default_known = true })
    b.UH.init(b.ST)
    local by_key = {}
    for i = 1, #b.UH.icons do by_key[b.UH.icons[i].slot.key] = b.UH.icons[i] end
    check(by_key.rapid_fire ~= nil and by_key.rapid_fire:IsShown(),
        "utility switch: an absent key shows the slot (nil = on)")
    b.sb.class_db.utility_hud_show_rapid_fire = false
    b.UH.layout(b.ST)
    eq(by_key.rapid_fire:IsShown(), false, "utility switch: == false hides the slot")
    eq(by_key.feign_death:IsShown(), true, "utility switch: other slots are unaffected")
    b.sb.class_db.utility_hud_show_rapid_fire = true
    b.UH.layout(b.ST)
    eq(by_key.rapid_fire:IsShown(), true, "utility switch: == true shows the slot again")
    b.sb.class_db.utility_hud_show_rapid_fire = nil
end

-- 8. Consumable item slots (2026-12-13 HU-12): healing potion / DPS potion /
-- healthstone for all six classes, family-aware ids, fail-closed unknowns.
do
    local function find_icon(icons, key)
        for i = 1, #icons do
            if icons[i].slot.key == key then return icons[i] end
        end
        return nil
    end
    local function ids_eq(got, want, label)
        local ok = type(got) == "table" and #got == #want
        if ok then
            for i = 1, #want do if got[i] ~= want[i] then ok = false end end
        end
        check(ok, label .. " (got {" .. table.concat(
            (type(got) == "table" and got or {}), ",") .. "})")
    end
    local CLASSES = { "HUNTER", "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "ROGUE" }
    local CONSUMABLE_KEYS = { "consumable_healing_potion", "consumable_dps_potion",
        "consumable_healthstone" }

    -- 8a. Presence + exact family resolution for all six classes.
    local forever_dps = {
        WARRIOR = { 5631, 5633, 13442 }, DRUID = { 5631, 5633, 13442, 250937 },
        PALADIN = { 250937 }, SHAMAN = { 250937 },
        ROGUE = { 250938, 250939, 250940, 250941, 250942, 250943 },
        HUNTER = { 250938, 250939, 250940, 250941, 250942, 250943 },
    }
    local tbc_dps = {
        WARRIOR = { 22838, 22849 }, DRUID = { 22838, 22849 },
        PALADIN = { 22838, 22849 }, SHAMAN = { 22838, 22839 },
        ROGUE = { 22838 }, HUNTER = { 22838 },
    }
    for _, cls in ipairs(CLASSES) do
        local b = make_sandbox({ class = cls, family = "FOREVER" })
        local slots = b.UH.get_slots(cls)
        for _, key in ipairs(CONSUMABLE_KEYS) do
            local found = nil
            for i = 1, #slots do if slots[i].key == key then found = slots[i] end end
            check(found ~= nil, cls .. " FOREVER: slot " .. key .. " present in get_slots")
            check(found ~= nil and found.kind == "item",
                cls .. " FOREVER: slot " .. key .. " is kind=item")
            -- dashboard ability_section enumerates any {key,title} slot: the
            -- derivation rule the consumable keys rely on (dashboard.lua:1734).
            check(found ~= nil and type(found.title) == "string" and found.title ~= "",
                cls .. " FOREVER: slot " .. key .. " carries a dashboard title")
        end
        ids_eq(b.UH.consumable_items_for("consumable_healthstone", cls, "FOREVER"),
            { 9421 }, cls .. " FOREVER healthstone ids")
        ids_eq(b.UH.consumable_items_for("consumable_healing_potion", cls, "FOREVER"),
            { 118, 858, 929, 1710, 3928, 13446 },
            cls .. " FOREVER healing potion DB2 ladder (Major 13446, ascending like the rage ladder)")
        ids_eq(b.UH.consumable_items_for("consumable_healing_potion", cls, "CLASSIC"),
            {}, cls .. " CLASSIC healing potion stays a skeleton (bucket unchanged)")
        ids_eq(b.UH.consumable_items_for("consumable_dps_potion", cls, "FOREVER"),
            forever_dps[cls], cls .. " FOREVER DPS potion ids")
        ids_eq(b.UH.consumable_items_for("consumable_healthstone", cls, "TBC"),
            { 22105, 22788 }, cls .. " TBC healthstone ids")
        ids_eq(b.UH.consumable_items_for("consumable_healing_potion", cls, "TBC"),
            { 22797 }, cls .. " TBC healing potion ids (corpus-role inference)")
        ids_eq(b.UH.consumable_items_for("consumable_dps_potion", cls, "TBC"),
            tbc_dps[cls], cls .. " TBC DPS potion ids")
        for _, fam in ipairs({ "ERA", "WRATH", "CATA", "MISTS", "RETAIL", "UNKNOWN" }) do
            for _, key in ipairs(CONSUMABLE_KEYS) do
                ids_eq(b.UH.consumable_items_for(key, cls, fam), {},
                    cls .. " " .. fam .. " " .. key .. " is a skeleton (no cite)")
            end
        end
    end

    -- 8a-tea. Thistle Tea: rogue-only slot; FOREVER resolves DB2 item 7676,
    -- CLASSIC/TBC stay skeletons (no classic-family cite), and no other class
    -- enumerates the slot at all (no dead dashboard card).
    do
        local tea_seen = {}
        for _, cls in ipairs(CLASSES) do
            local b = make_sandbox({ class = cls, family = "FOREVER" })
            for i = 1, #b.UH.get_slots(cls) do
                if b.UH.get_slots(cls)[i].key == "consumable_thistle_tea" then tea_seen[cls] = true end
            end
            ids_eq(b.UH.consumable_items_for("consumable_thistle_tea", cls, "FOREVER"),
                cls == "ROGUE" and { 7676 } or {},
                cls .. " FOREVER Thistle Tea ids (7676 DB2-verified, rogue-only)")
            ids_eq(b.UH.consumable_items_for("consumable_thistle_tea", cls, "CLASSIC"), {},
                cls .. " CLASSIC Thistle Tea stays a skeleton (no cite)")
            ids_eq(b.UH.consumable_items_for("consumable_thistle_tea", cls, "TBC"), {},
                cls .. " TBC Thistle Tea stays a skeleton (no cite)")
        end
        eq(tea_seen.ROGUE, true, "Thistle Tea enumerates for ROGUE")
        for _, cls in ipairs(CLASSES) do
            if cls ~= "ROGUE" then
                eq(tea_seen[cls], nil, "Thistle Tea never enumerates for " .. cls)
            end
        end
        local rb = make_sandbox({ class = "ROGUE", family = "FOREVER" })
        local tea_slot = nil
        for i = 1, #rb.UH.get_slots("ROGUE") do
            if rb.UH.get_slots("ROGUE")[i].key == "consumable_thistle_tea" then tea_slot = rb.UH.get_slots("ROGUE")[i] end
        end
        check(tea_slot ~= nil and tea_slot.kind == "item" and tea_slot.title == "Thistle Tea",
            "Thistle Tea: kind=item with a dashboard title (derivation enumerates it)")
    end

    -- 8b. Carried DPS potion: shown, item icon, numeric swipe + count text.
    do
        local b = make_sandbox({
            class = "WARRIOR", family = "FOREVER", clock = 1000,
            item_counts = { [13442] = 2 },
            item_cooldowns = { [13442] = { start = 995, duration = 12 } },
        })
        b.UH.init(b.ST)
        local dps = find_icon(b.UH.icons, "consumable_dps_potion")
        check(dps ~= nil, "consumable: warrior DPS potion icon exists")
        eq(dps:IsShown(), true, "consumable: carried DPS potion (count 2) shows")
        eq(dps.texture.texture, "itemicon_13442",
            "consumable: texture is the carried item's icon")
        eq(dps.cooldown.shown, true, "consumable: on-CD potion shows the swipe")
        eq(dps.cooldown.cd_start, 995, "consumable: swipe start from GetItemCooldown")
        eq(dps.cooldown.cd_dur, 12, "consumable: swipe duration from GetItemCooldown")
        eq(dps.text.text, "7", "consumable: countdown text reads 7s")
        eq(dps.texture.desaturated, true, "consumable: on-CD potion desaturates")
        eq(dps.count_text.shown, true, "consumable: stack count shown")
        eq(dps.count_text.text, "2", "consumable: stack count reads 2")
    end

    -- 8c. Unknown count (compat nil) -> fail-visible grey unknown face, never ready.
    do
        local b = make_sandbox({ class = "HUNTER", family = "FOREVER", clock = 1000 })
        b.UH.init(b.ST)
        local hs = find_icon(b.UH.icons, "consumable_healthstone")
        eq(hs:IsShown(), true, "consumable: unknown bag count stays fail-visible")
        eq(hs.texture.desaturated, true,
            "consumable: unknown count paints grey (unknown is not ready)")
        eq(hs.cooldown.shown, false, "consumable: unknown count shows no swipe")
        eq(hs.text.shown, false, "consumable: unknown count shows no text")
    end

    -- 8d. Restricted item cooldown -> grey unknown face, never ready.
    do
        local b = make_sandbox({
            class = "HUNTER", family = "FOREVER", clock = 1000,
            item_counts = { [9421] = 1 },
            item_cooldowns = { [9421] = { start = 990, duration = 60, restricted = true } },
        })
        b.UH.init(b.ST)
        local hs = find_icon(b.UH.icons, "consumable_healthstone")
        eq(hs:IsShown(), true, "consumable: carried healthstone shows")
        eq(hs.texture.desaturated, true,
            "consumable: restricted cooldown paints grey (unknown is not ready)")
        eq(hs.cooldown.shown, false, "consumable: restricted cooldown shows no swipe")
        eq(hs.text.shown, false, "consumable: restricted cooldown shows no text")
    end

    -- 8e. Skeleton bucket (CLASSIC DPS potion, still unresolved): hidden by
    -- layout; if displayed, unknown face forever. (Rogue FOREVER DPS resolved
    -- to the Frenzy ladder in 8a/8j - the skeleton face is pinned here on a
    -- bucket that is genuinely still empty.)
    do
        local b = make_sandbox({ class = "ROGUE", family = "ERA", clock = 1000,
            item_counts = { [9421] = 1 } })
        b.UH.init(b.ST)
        local dps = find_icon(b.UH.icons, "consumable_dps_potion")
        check(dps ~= nil, "consumable: rogue CLASSIC DPS skeleton slot exists")
        eq(dps:IsShown(), false, "consumable: skeleton slot hidden by layout (no items)")
        dps:Show()
        b.UH.update(b.ST, 1000)
        eq(dps.texture.desaturated, true,
            "consumable: skeleton paints the unknown face, never ready")
        eq(dps.cooldown.shown, false, "consumable: skeleton shows no swipe")
        eq(dps.text.shown, false, "consumable: skeleton shows no text")
    end

    -- 8f. Not carried (readable 0, no CD) hides; post-use CD keeps it visible.
    do
        local b = make_sandbox({
            class = "HUNTER", family = "FOREVER", clock = 1000,
            item_counts = { [9421] = 0 },
        })
        b.UH.init(b.ST)
        local hs = find_icon(b.UH.icons, "consumable_healthstone")
        eq(hs:IsShown(), false, "consumable: readable count 0 hides the slot")
        b.sb.item_cooldowns[9421] = { start = 990, duration = 60 }
        b.UH.layout(b.ST)
        eq(hs:IsShown(), true, "consumable: live item cooldown keeps the slot visible")
        b.UH.update(b.ST, 1000)
        eq(hs.cooldown.shown, true, "consumable: post-use cooldown paints the swipe")
    end

    -- 8g. Dashboard per-ability toggle (nil-safe) gates consumable slots.
    do
        local b = make_sandbox({
            class = "HUNTER", family = "FOREVER", clock = 1000,
            item_counts = { [9421] = 3 },
        })
        b.UH.init(b.ST)
        local hs = find_icon(b.UH.icons, "consumable_healthstone")
        eq(hs:IsShown(), true, "consumable toggle: absent key shows (nil = on)")
        b.sb.class_db.utility_hud_show_consumable_healthstone = false
        b.UH.layout(b.ST)
        eq(hs:IsShown(), false, "consumable toggle: == false hides the slot")
        b.sb.class_db.utility_hud_show_consumable_healthstone = nil
        b.UH.layout(b.ST)
        eq(hs:IsShown(), true, "consumable toggle: nil again shows the slot")
    end

    -- 8h. No canaccessvalue/canaccessallvalues globals (classic): the tick
    -- must not throw (guarded pattern, forever_guide.lua precedent).
    do
        local b = make_sandbox({
            class = "WARRIOR", family = "ERA", clock = 1000, omit_canaccess = true,
            cooldowns = { [871] = { start = 995, duration = 12 } },
        })
        local ok = pcall(b.UH.init, b.ST)
        check(ok, "canaccess guard: init does not throw without the globals")
        local ok2 = pcall(b.UH.update, b.ST, 1000)
        check(ok2, "canaccess guard: update does not throw without the globals")
        eq(b.UH.icons[1].cooldown.shown, false,
            "canaccess guard: unreadable numeric read paints no swipe (never ready-by-swipe)")
    end

    -- 8i. BAG_UPDATE_DELAYED re-runs layout (pickup appears without reload).
    do
        local b = make_sandbox({
            class = "HUNTER", family = "FOREVER", clock = 1000,
            item_counts = { [9421] = 0 },
        })
        b.UH.init(b.ST)
        local hs = find_icon(b.UH.icons, "consumable_healthstone")
        eq(hs:IsShown(), false, "consumable bag: count 0 hidden before pickup")
        eq(b.UH.driver.events.BAG_UPDATE_DELAYED, true,
            "consumable bag: BAG_UPDATE_DELAYED registered (probe-less sandbox)")
        b.sb.item_counts[9421] = 1
        b.UH.driver.scripts.OnEvent(b.UH.driver, "BAG_UPDATE_DELAYED")
        eq(hs:IsShown(), true, "consumable bag: pickup event shows the slot")
    end

    -- 8j. DB2-resolved Forever ladders paint live when carried (rogue Frenzy,
    -- hunter healing) - the resolved buckets are not skeleton faces.
    do
        local b = make_sandbox({
            class = "ROGUE", family = "FOREVER", clock = 1000,
            item_counts = { [250943] = 1 },
            item_cooldowns = { [250943] = { start = 995, duration = 12 } },
        })
        b.UH.init(b.ST)
        local dps = find_icon(b.UH.icons, "consumable_dps_potion")
        eq(dps:IsShown(), true, "consumable: carried Major Frenzy (250943) shows")
        eq(dps.texture.texture, "itemicon_250943",
            "consumable: Frenzy texture is the carried item's icon")
    end
    do
        local b = make_sandbox({
            class = "HUNTER", family = "FOREVER", clock = 1000,
            item_counts = { [13446] = 2 },
        })
        b.UH.init(b.ST)
        local heal = find_icon(b.UH.icons, "consumable_healing_potion")
        eq(heal:IsShown(), true, "consumable: carried Major Healing (13446) shows")
        eq(heal.texture.texture, "itemicon_13446",
            "consumable: healing texture is the carried item's icon")
    end
end

-- 9. Racial slots (2026-12-13 Forever racials): per-family primaries, race-token
--    gating with secret fail-open-to-legacy, skeleton/candidate hygiene for
--    UNCONFIRMED ids, Skyborne coverage, canonical Berserking ladder.
do
    local function racial_keys(slots)
        local set = {}
        for i = 1, #slots do
            local k = slots[i].key
            if type(k) == "string" and k:sub(1, 7) == "racial_" then
                set[k] = true
            end
        end
        return set
    end
    local function set_eq(got, want, label)
        local g, w = {}, {}
        for _, v in ipairs(got or {}) do g[v] = true end
        for _, v in ipairs(want or {}) do w[v] = true end
        local same = true
        for k in pairs(g) do if not w[k] then same = false end end
        for k in pairs(w) do if not g[k] then same = false end end
        eq(same, true, label)
    end
    local function id_in(list, id)
        for i = 1, #(list or {}) do
            if list[i] == id then return true end
        end
        return false
    end

    -- 9a. Per-family primaries (DB2-verified Forever ids, 2026-12-13): FOREVER
    --     primaries on Forever, classic primaries unchanged; other-family ids
    --     never leak across. Eureka! resolves per class (Warrior/Rogue only).
    do
        local b = make_sandbox({ class = "HUNTER" })
        local sf_f = b.UH.racial_slot_for("racial_stoneform", "FOREVER")
        eq(sf_f.spell, 20594, "racials: Stoneform FOREVER primary is DB2-verified 20594")
        set_eq(sf_f.ids, { 20594 }, "racials: Stoneform FOREVER ids are family-only {20594}")
        check(sf_f.spell ~= 1259813 and not id_in(sf_f.ids, 1259813),
            "racials: Eureka-Warrior id absent from Stoneform ids entirely")
        local sf_c = b.UH.racial_slot_for("racial_stoneform", "CLASSIC")
        eq(sf_c.spell, 20594, "racials: Stoneform CLASSIC primary stays 20594")
        -- Eureka!: class-locked Forever variants (SkillLine 753).
        local eu_w = b.UH.racial_slot_for("racial_eureka", "FOREVER", "WARRIOR")
        eq(eu_w.spell, 1259813, "racials: Eureka FOREVER WARRIOR primary is 1259813")
        set_eq(eu_w.ids, { 1259813 }, "racials: Eureka WARRIOR ids are the warrior variant only")
        local eu_r = b.UH.racial_slot_for("racial_eureka", "FOREVER", "ROGUE")
        eq(eu_r.spell, 1259812, "racials: Eureka FOREVER ROGUE primary is 1259812")
        set_eq(eu_r.ids, { 1259812 }, "racials: Eureka ROGUE ids exclude 1259823 and the warrior variant")
        for _, cls in ipairs({ "HUNTER", "PALADIN", "SHAMAN", "DRUID" }) do
            local eu_o = b.UH.racial_slot_for("racial_eureka", "FOREVER", cls)
            eq(eu_o.skeleton, true, "racials: Eureka FOREVER " .. cls .. " is a skeleton (no variant exists)")
            eq(eu_o.spell, nil, "racials: Eureka FOREVER " .. cls .. " has no primary spell")
        end
        eq(b.UH.racial_slot_for("racial_eureka", "FOREVER").skeleton, true,
            "racials: Eureka with no class given resolves skeleton (fail-closed)")
        local eu_c = b.UH.racial_slot_for("racial_eureka", "CLASSIC", "WARRIOR")
        eq(eu_c.skeleton, true, "racials: Eureka CLASSIC is a skeleton (no classic Eureka)")
        eq(eu_c.spell, nil, "racials: Eureka CLASSIC skeleton has no primary spell")
        eq(b.UH.racial_slot_for("racial_eureka", "CLASSIC", "ROGUE").skeleton, true,
            "racials: Eureka CLASSIC ROGUE stays skeleton (bucket unchanged)")
        -- Escape Artist keeps its own UH slot on both buckets (20589).
        eq(b.UH.racial_slot_for("racial_escape_artist", "FOREVER").spell, 20589,
            "racials: Escape Artist FOREVER own slot primary 20589")
        set_eq(b.UH.racial_slot_for("racial_escape_artist", "CLASSIC").ids, { 20589 },
            "racials: Escape Artist CLASSIC ids {20589} (unchanged)")
        local el_f = b.UH.racial_slot_for("racial_elunes_light", "FOREVER")
        eq(el_f.spell, 1259799, "racials: Elune's Light FOREVER primary 1259799")
        eq(b.UH.racial_slot_for("racial_elunes_light", "CLASSIC").skeleton, true,
            "racials: Elune's Light CLASSIC is a skeleton")
        -- Shatter Curse (DB2 wowf 1.60.1.71309): Forever Orc primary 1299026,
        -- skeleton on CLASSIC; bench/swing_plus_shatter_2026-12-17.md.
        local sc_f = b.UH.racial_slot_for("racial_shatter_curse", "FOREVER")
        eq(sc_f.spell, 1299026, "racials: Shatter Curse FOREVER primary 1299026")
        eq(sc_f.skeleton, nil, "racials: Shatter Curse FOREVER resolves (no skeleton)")
        eq(b.UH.racial_slot_for("racial_shatter_curse", "CLASSIC").skeleton, true,
            "racials: Shatter Curse CLASSIC is a skeleton")
        -- TBC resolves through the CLASSIC bucket (consumable bucket precedent).
        eq(b.UH.racial_slot_for("racial_stoneform", "TBC").spell, 20594,
            "racials: TBC bucket resolves to CLASSIC primary")
    end

    -- 9b. Hygiene after DB2 verification (2026-12-13): disproven ids are
    --     carried NOWHERE (no resolved spell/ids, no candidates); the Priest
    --     Eureka! variant is never resolved for a shipped class; promoted ids
    --     resolve primary on FOREVER only, CLASSIC buckets byte-unchanged.
    do
        local b = make_sandbox({ class = "HUNTER" })
        local removed = { 1259821, 1259719, 59752 }
        for i = 1, #b.UH.RACIAL_SLOTS do
            local t = b.UH.RACIAL_SLOTS[i]
            for _, fam in ipairs({ "FOREVER", "CLASSIC" }) do
                for _, cls in ipairs({ "WARRIOR", "ROGUE", "HUNTER" }) do
                    local r = b.UH.resolve_racial_slot(t, fam, cls)
                    check(r.spell ~= 1259823 and not id_in(r.ids, 1259823),
                        "racials hygiene: " .. t.key .. " " .. fam .. "/" .. cls .. " never resolves Priest Eureka! 1259823")
                    for j = 1, #removed do
                        local id = removed[j]
                        check(r.spell ~= id and not id_in(r.ids, id) and not id_in(r.candidates, id),
                            "racials hygiene: " .. t.key .. " " .. fam .. "/" .. cls .. " carries disproven id " .. id .. " nowhere")
                    end
                end
            end
        end
        set_eq(b.UH.racial_slot_for("racial_eureka", "FOREVER", "WARRIOR").candidates, { 1259823 },
            "racials: Eureka candidate 1259823 (Priest variant) retained, never resolved")
        local wotfs_f = b.UH.racial_slot_for("racial_wotfs", "FOREVER")
        eq(wotfs_f.spell, 7744, "racials: WOTF FOREVER primary is 7744 (DB2-verified)")
        check(wotfs_f.candidates == nil or #wotfs_f.candidates == 0,
            "racials: WOTF candidates empty (disproven id removed)")
        eq(b.UH.racial_slot_for("racial_wotfs", "CLASSIC").spell, 7744,
            "racials: WOTF CLASSIC primary stays 7744")
        local wts = b.UH.racial_slot_for("racial_will_to_survive", "FOREVER")
        eq(wts.spell, 1259718, "racials: Will to Survive FOREVER primary promoted to 1259718")
        set_eq(wts.ids, { 1259718 }, "racials: Will to Survive FOREVER ids are {1259718} only")
        eq(wts.skeleton, nil, "racials: Will to Survive FOREVER is no longer a skeleton")
        check(wts.candidates == nil or #wts.candidates == 0,
            "racials: WTS candidates empty (both former ids disproven)")
        eq(b.UH.racial_slot_for("racial_will_to_survive", "CLASSIC").skeleton, true,
            "racials: Will to Survive CLASSIC stays skeleton (bucket unchanged)")
        local rl_f = b.UH.racial_slot_for("racial_read_leyline", "FOREVER")
        eq(rl_f.spell, 1259705, "racials: Read Leyline FOREVER resolves 1259705 (promoted)")
        set_eq(rl_f.ids, { 1259705 }, "racials: Read Leyline FOREVER ids are {1259705}")
        eq(b.UH.racial_slot_for("racial_read_leyline", "CLASSIC").skeleton, true,
            "racials: Read Leyline CLASSIC stays skeleton (bucket unchanged)")
    end

    -- 9c. Skyborne slots (DB2-verified actives, 2026-12-13): Read Leyline,
    --     Skysight (Windshaper), Walk on Air (both variants) all ship as
    --     FOREVER-resolved slots; CLASSIC buckets skeleton.
    do
        local b = make_sandbox({ class = "HUNTER" })
        local found = {}
        for i = 1, #b.UH.RACIAL_SLOTS do
            found[b.UH.RACIAL_SLOTS[i].key] = true
        end
        eq(found.racial_read_leyline, true, "skyborne: Read Leyline utility slot exists")
        eq(found.racial_skysight, true, "skyborne: Skysight utility slot exists (DB2-verified active)")
        eq(found.racial_walk_on_air, true, "skyborne: Walk on Air utility slot exists (DB2-verified active)")
        eq(#b.UH.RACIAL_SLOTS, 17, "racials: 17 templates (16 + Shatter Curse, DB2-verified 2026-12-17)")
        local sk = b.UH.racial_slot_for("racial_skysight", "FOREVER")
        eq(sk.spell, 1259686, "skyborne: Skysight FOREVER primary is 1259686")
        set_eq(sk.ids, { 1259686 }, "skyborne: Skysight FOREVER ids are {1259686}")
        eq(b.UH.racial_slot_for("racial_skysight", "CLASSIC").skeleton, true,
            "skyborne: Skysight CLASSIC is a skeleton")
        local wa = b.UH.racial_slot_for("racial_walk_on_air", "FOREVER")
        eq(wa.spell, 1259416, "skyborne: Walk on Air FOREVER primary is 1259416")
        set_eq(wa.ids, { 1259416 }, "skyborne: Walk on Air FOREVER ids are {1259416}")
        eq(b.UH.racial_slot_for("racial_walk_on_air", "CLASSIC").skeleton, true,
            "skyborne: Walk on Air CLASSIC is a skeleton")
    end

    -- 9d. Canonical Berserking ladder: single source, both families equal.
    do
        local b = make_sandbox({ class = "HUNTER" })
        set_eq(b.UH.BERSERKING_IDS, { 20554, 26297, 26635, 20555, 20557, 20558 },
            "berserking: canonical ladder is the union set")
        set_eq(b.UH.racial_slot_for("racial_berserking", "FOREVER").ids, b.UH.BERSERKING_IDS,
            "berserking: FOREVER slot ids equal the canonical ladder")
        set_eq(b.UH.racial_slot_for("racial_berserking", "CLASSIC").ids, b.UH.BERSERKING_IDS,
            "berserking: CLASSIC slot ids equal the canonical ladder")
    end

    -- 9e. Race-token gating: readable token merges ONLY own-race racials;
    --     consumables unaffected; readable unknown race merges none.
    do
        local human = make_sandbox({ class = "HUNTER", race_file = "Human", race_localized = "Human" })
        local slots = human.UH.get_slots("HUNTER")
        local rk = racial_keys(slots)
        eq(rk.racial_will_to_survive, true, "gating: Human merges Will to Survive")
        eq(rk.racial_perception, true, "gating: Human merges Perception")
        eq(rk.racial_blood_fury, nil, "gating: Human does NOT merge Blood Fury")
        eq(rk.racial_stoneform, nil, "gating: Human does NOT merge Stoneform")
        local has_cons = false
        for i = 1, #slots do
            if slots[i].key == "consumable_healthstone" then has_cons = true end
        end
        eq(has_cons, true, "gating: consumables unaffected by race gating")

        local dwarf = make_sandbox({ class = "WARRIOR", race_file = "Dwarf", race_localized = "Dwarf" })
        local drk = racial_keys(dwarf.UH.get_slots("WARRIOR"))
        eq(drk.racial_stoneform, true, "gating: Dwarf merges Stoneform")
        eq(drk.racial_blood_fury, nil, "gating: Dwarf does NOT merge Blood Fury")

        -- Localized-only match (file token unknown to the table).
        local ne = make_sandbox({ class = "DRUID", race_file = "UnknownFile", race_localized = "Night Elf" })
        local nrk = racial_keys(ne.UH.get_slots("DRUID"))
        eq(nrk.racial_shadowmeld, true, "gating: localized 'Night Elf' merges Shadowmeld")
        eq(nrk.racial_elunes_light, true, "gating: localized 'Night Elf' merges Elune's Light")

        local worgen = make_sandbox({ class = "WARRIOR", race_file = "Worgen", race_localized = "Worgen" })
        local wrk = racial_keys(worgen.UH.get_slots("WARRIOR"))
        local any = false
        for _ in pairs(wrk) do any = true end
        eq(any, false, "gating: readable unknown race merges zero racials")

        -- Skyborne variants gate separately.
        local ho = make_sandbox({ class = "MAGE", race_file = "HighOrderSkyborne", race_localized = "High Order Skyborne" })
        eq(ho.UH.get_slots("MAGE"), nil, "gating: unsupported class still nil")
        local ho2 = make_sandbox({ class = "DRUID", race_file = "HighOrderSkyborne", race_localized = "High Order Skyborne" })
        eq(racial_keys(ho2.UH.get_slots("DRUID")).racial_read_leyline, true,
            "gating: High Order Skyborne merges Read Leyline")
        local ws = make_sandbox({ class = "DRUID", race_file = "WindshaperSkyborne", race_localized = "Windshaper Skyborne" })
        local wsk = racial_keys(ws.UH.get_slots("DRUID"))
        eq(wsk.racial_read_leyline, nil,
            "gating: Windshaper Skyborne does NOT merge Read Leyline")
        eq(wsk.racial_skysight, true, "gating: Windshaper Skyborne merges Skysight")
        eq(wsk.racial_walk_on_air, true, "gating: Windshaper Skyborne merges Walk on Air")
        local hok = racial_keys(ho2.UH.get_slots("DRUID"))
        eq(hok.racial_walk_on_air, true, "gating: High Order Skyborne merges Walk on Air (both variants)")
        eq(hok.racial_skysight, nil, "gating: High Order Skyborne does NOT merge Skysight")
    end

    -- 9f. Secret/unreadable token: legacy ungated fallback (never empty).
    do
        local b = make_sandbox({ class = "HUNTER" })
        b.sb.race_file, b.sb.race_localized = secret("Orc"), secret("Orc")
        local slots = b.UH.get_slots("HUNTER")
        local rk = racial_keys(slots)
        local n = 0
        for _ in pairs(rk) do n = n + 1 end
        eq(n, #b.UH.RACIAL_SLOTS, "gating: secret token falls back to legacy ungated merge")
        eq(rk.racial_blood_fury, true, "gating: secret fallback includes Blood Fury")
        eq(b.UH.get_slots("HUNTER"), slots, "gating: stable secret signature reuses the cached table")

        local absent = make_sandbox({ class = "HUNTER" })
        absent.sb.race_file, absent.sb.race_localized = nil, nil
        local n2 = 0
        for _ in pairs(racial_keys(absent.UH.get_slots("HUNTER"))) do n2 = n2 + 1 end
        eq(n2, #absent.UH.RACIAL_SLOTS, "gating: absent UnitRace falls back to legacy ungated merge")
    end

    -- 9g. Cache transition: unreadable -> readable rebuilds the merged list;
    --     readable -> stable reuses it (no churn).
    do
        local b = make_sandbox({ class = "HUNTER" })
        b.sb.race_file, b.sb.race_localized = secret("Orc"), secret("Orc")
        local before = b.UH.get_slots("HUNTER")
        eq(racial_keys(before).racial_blood_fury, true, "transition: secret-at-read merges all (legacy)")
        b.sb.race_file, b.sb.race_localized = "NightElf", "Night Elf"
        local after = b.UH.get_slots("HUNTER")
        check(after ~= before, "transition: token becoming readable rebuilds the cache")
        eq(racial_keys(after).racial_blood_fury, nil, "transition: rebuilt list drops other races")
        eq(racial_keys(after).racial_elunes_light, true, "transition: rebuilt list has own race")
        eq(b.UH.get_slots("HUNTER"), after, "transition: stable readable signature reuses cache (no churn)")
    end

    -- 9h. Skeleton racial: hidden by the known gate even when spells read
    --     known; forced paint shows the unknown grey face, never ready.
    do
        local b = make_sandbox({ class = "HUNTER", family = "FOREVER", clock = 1000, default_known = true })
        b.UH.init(b.ST)
        local function find(icons, key)
            for i = 1, #icons do
                if icons[i].slot.key == key then return icons[i] end
            end
            return nil
        end
        -- Eureka! for a HUNTER on FOREVER is the live skeleton case now (no
        -- hunter variant exists; WTS promoted to 1259718 in 9b).
        local eu = find(b.UH.icons, "racial_eureka")
        check(eu ~= nil, "skeleton: Eureka icon built (enumerates)")
        eq(eu.slot.skeleton, true, "skeleton: Eureka slot is a skeleton for HUNTER on FOREVER")
        eq(eu:IsShown(), false, "skeleton: known gate hides skeleton despite default_known")
        eu:Show()
        b.UH.update(b.ST, 1000)
        eq(eu.texture.desaturated, true, "skeleton: forced paint is desaturated unknown face")
        eq(eu.cooldown.shown, false, "skeleton: forced paint shows no cooldown swipe (never ready)")
    end

    -- 9i. Icon rebuild on race transition (absent at init -> readable):
    --     PLAYER_REGEN_ENABLED rebuilds icons to own-race only.
    do
        local b = make_sandbox({ class = "HUNTER", family = "FOREVER", clock = 1000 })
        b.UH.init(b.ST)
        local function has_icon(key)
            for i = 1, #b.UH.icons do
                if b.UH.icons[i].slot.key == key then return true end
            end
            return false
        end
        eq(has_icon("racial_blood_fury"), true, "icon rebuild: ungated icons at init (no race read)")
        eq(b.UH.race_rebuilds, 0, "R5: race_rebuilds starts at 0 (diag producer counts rebuilds only)")
        local before_icons = b.UH.icons
        -- NB: "Orc" was secret()-marked in 9f/9g (shared SECRETS table), so
        -- use Troll here - a plain "Orc" flip would still read as secret.
        b.sb.race_file, b.sb.race_localized = "Troll", "Troll"
        b.UH.driver.scripts.OnEvent(b.UH.driver, "PLAYER_REGEN_ENABLED")
        eq(b.UH.race_rebuilds, 1, "R5: a successful race rebuild increments race_rebuilds (diag producer)")
        check(b.UH.icons ~= before_icons, "icon rebuild: transition rebuilds the icon set")
        eq(has_icon("racial_berserking"), true, "icon rebuild: own-race racial kept")
        eq(has_icon("racial_will_to_survive"), false, "icon rebuild: other-race racial icon gone")
        -- No churn when the signature is stable.
        local stable_icons = b.UH.icons
        b.UH.driver.scripts.OnEvent(b.UH.driver, "PLAYER_REGEN_ENABLED")
        eq(b.UH.race_rebuilds, 1, "R5: a stable signature rebuilds nothing and does not count")
        eq(b.UH.icons, stable_icons, "icon rebuild: stable signature does not churn icons")
    end
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/utility_hud_state.lua")
