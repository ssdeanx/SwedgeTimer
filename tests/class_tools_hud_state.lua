-- tests/class_tools_hud_state.lua: offline tests for class_tools_hud.lua (Left-Side
-- Class Tools / Trap / Totem HUD).
--
-- Covers:
--   * CTH.DEFAULTS parity with ST.class_defaults (x = -205, y = -96)
--   * All 6 classes have tailored left-side sets; MAGE is a safe no-op
--   * Shaman 4-slot live Totem HUD: Classic numeric GetTotemInfo + empty slot dim (0.45)
--     AND Forever secret-safe GetTotemDuration -> SetCooldownFromDurationObject
--   * Hunter Traps: Freezing/Frost/Immolation/Explosive cooldowns + 60 s placed-trap timer
--     armed on UNIT_SPELLCAST_SUCCEEDED, replacement, expiry, Summon Hawk buff+stacks+CD,
--     and Hunter's Mark target debuff
--   * Warrior (Sunder stacks + Battle/Demo/Thunder Clap + Expose Armor any-source), Paladin (Seals + RF + Sof auto-hide + Retribution Aura identity),
--     Druid (Faerie Fire + Demo Roar + Tiger's Fury + Omen of Clarity), Rogue (SnD/Expose/Feint/Distract)
--   * Design Mode registration (key = "class_tools_hud", save, reset, lock)
--   * Vertical duration bars: hunter placed-trap own-clock (full->empty) and
--     shaman totem GetTotemInfo (plain only behind is_secret guards; secret or
--     Forever duration-object faces hide the bar, keep the icon)
--
-- Plain Lua 5.1, no WoW client needed: lua5.1 tests/class_tools_hud_state.lua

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

local function make_sandbox(opts)
    opts = opts or {}
    local sb = {
        now = opts.clock or 500,
        family = opts.family or "FOREVER",
        in_combat = opts.in_combat == true,
        totems = opts.totems or {},
        totem_durs = opts.totem_durs or {},
        player_auras = opts.player_auras or {},
        target_auras = opts.target_auras or {},
        cooldowns = opts.cooldowns or {},
        known = opts.known or {},
        known_states = opts.known_states or {},
        secrecy = opts.secrecy or {},
        dur_objs = opts.dur_objs or {},
        auras_may_be_secret = opts.auras_may_be_secret == true,
        enchants = opts.enchants or {},
        inv_items = opts.inv_items or {},
        design_elements = {},
        class_db = opts.class_db or {},
        by_name = {},
    }

    local function new_tex()
        return {
            shown = true, desaturated = false, texture = nil, color = nil,
            width = nil, height = nil, points = {},
            SetAllPoints = function() end,
            SetTexCoord = function() end,
            SetTexture = function(self, t) self.texture = t end,
            SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
            SetDesaturated = function(self, d) self.desaturated = d == true end,
            ClearAllPoints = function(self) self.points = {} end,
            SetPoint = function(self, pt, rel, rpt, x, y)
                self.points[#self.points + 1] = { pt, rel, rpt, x, y }
            end,
            SetHeight = function(self, h) self.height = h end,
            SetWidth = function(self, w) self.width = w end,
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
            shown = true, alpha = 1, width = 28, height = 28, scale = 1, level = 10,
            cx = 500, cy = 400, eff_scale = 1, mouse_enabled = false,
            movable = false, clamped = false, strata = nil, drag_btn = nil, moving = false,
            points = {}, events = {}, scripts = {},
            cd_start = nil, cd_dur = nil, cd_obj = nil, cd_clear_if_zero = nil,
        }
        function f:SetSize(w, h) self.width, self.height = w, h end
        function f:SetWidth(w) self.width = w end
        function f:SetHeight(h) self.height = h end
        function f:GetWidth() return self.width end
        function f:GetHeight() return self.height end
        function f:SetOrientation(o) self.orientation = o end
        function f:SetStatusBarTexture(t) self.sb_texture = t end
        function f:SetStatusBarColor(r, g, b, a) self.sb_color = { r, g, b, a } end
        function f:SetMinMaxValues(lo, hi) self.sb_min, self.sb_max = lo, hi end
        function f:SetValue(v) self.sb_value = v end
        function f:GetValue() return self.sb_value end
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
        function f:SetAlpha(a) self.alpha = a end
        function f:GetAlpha() return self.alpha end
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
        if name then sb.by_name[name] = f end
        return f
    end

    local ST = {
        player_class = opts.class or "SHAMAN",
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
            get_spell_cooldown_duration = function(spell, ignore_gcd)
                sb.last_cd_ignore_gcd = ignore_gcd
                return sb.dur_objs[spell] or sb.dur_objs.default
            end,
            GetTotemInfo = function(slot)
                local t = sb.totems[slot]
                if t == nil then return nil end
                if t.have == false then return false end
                return true, t.name, t.start, t.duration, t.icon, 1, t.spell_id
            end,
            GetTotemDuration = function(slot)
                if sb.family ~= "FOREVER" then return nil end
                return sb.totem_durs[slot]
            end,
            GetWeaponEnchantDetails = function(slot)
                return sb.enchants[slot]
            end,
            GetInventoryItemID = function(slot)
                return sb.inv_items[slot]
            end,
            UnitAura = function(unit, idx, filter)
                local list = (unit == "target" and filter == "HARMFUL") and sb.target_auras
                    or ((unit == "player" and filter == "HELPFUL") and sb.player_auras or {})
                local row = list[idx]
                if not row then return nil end
                if row.secret_row then return nil end -- sanitized absent (compat whole-or-nothing)
                return row.name, row.icon, row.count or 1, nil, row.duration or 0, row.expires or 0, "player", nil, nil, row.spell_id
            end,
            UnitAuraRaw = function(unit, idx, filter)
                local list = (unit == "target" and filter == "HARMFUL") and sb.target_auras
                    or ((unit == "player" and filter == "HELPFUL") and sb.player_auras or {})
                local row = list[idx]
                if not row then return nil end
                return row.name, row.icon, row.count or 1, nil, row.duration or 0, row.expires or 0, "player", nil, nil, row.spell_id, row.secret_row == true
            end,
            auras_may_be_secret = function() return sb.auras_may_be_secret == true end,
            create_duration_text_binding = function()
                local b = { enabled = false, duration_obj = nil }
                function b:SetFontString() end
                function b:SetFormatter() end
                function b:SetUpdateInterval() end
                function b:SetZeroDurationText() end
                function b:SetExpiredText() end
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
    env.canaccessvalue = function(v) return SECRETS[v] ~= true end
    env.canaccessallvalues = function(a, b) return SECRETS[a] ~= true and SECRETS[b] ~= true end
    env.LibStub = function(major)
        if major == "AceAddon-3.0" then return { GetAddon = function() return ST end } end
        return {}
    end

    for _, rel in ipairs({ "config_presets.lua", "hud_shared.lua", "class_tools_hud.lua" }) do
        local chunk = assert(loadfile(ROOT .. rel))
        setfenv(chunk, env)
        chunk("SwedgeTimer", st)
    end

    return { ST = ST, st = st, sb = sb, CTH = st.class_tools_hud }
end

-- 1. Defaults parity + MAGE safe no-op
do
    local b = make_sandbox({ class = "HUNTER" })
    for k, v in pairs(b.CTH.DEFAULTS) do
        eq(b.ST.class_defaults[k], v, "defaults parity: ST.class_defaults." .. k)
    end
    eq(b.CTH.DEFAULTS.class_tools_hud_x, -205, "default class_tools_hud_x is -205 (left side)")
    eq(b.CTH.DEFAULTS.class_tools_hud_y, -96, "default class_tools_hud_y is -96")

    local mage = make_sandbox({ class = "MAGE" })
    eq(mage.CTH.options_visible(mage.ST), false, "MAGE: options_visible is false")
    eq(mage.CTH.init(mage.ST), false, "MAGE: init safely returns false")
end

-- 2. Shaman 4-slot live Totem HUD (Classic numeric + Forever secret-safe GetTotemDuration)
do
    local b = make_sandbox({
        class = "SHAMAN",
        family = "ERA",
        clock = 100,
        totems = {
            [1] = { have = true, name = "Searing Totem", start = 85, duration = 55, icon = "searing_tex", spell_id = 3599 },
            [2] = { have = false },
            [3] = { have = false },
            [4] = { have = true, name = "Windfury Totem", start = 90, duration = 120, icon = "wf_tex", spell_id = 8512 },
        },
    })
    b.CTH.init(b.ST)
    local fire, earth, water, air = b.CTH.icons[1], b.CTH.icons[2], b.CTH.icons[3], b.CTH.icons[4]
    eq(#b.CTH.icons, 8, "SHAMAN: 8 slots created (4 totems + Lightning/Water Shield + MH/OH imbues)")
    eq(fire.texture.texture, "searing_tex", "SHAMAN fire: shows active totem texture")
    eq(fire:GetAlpha(), 1, "SHAMAN fire: active alpha is 1")
    eq(fire.texture.desaturated, false, "SHAMAN fire: active not desaturated")
    eq(fire.cooldown.shown, true, "SHAMAN fire: active shows cooldown swipe")
    eq(fire.text.text, "40", "SHAMAN fire: shows 40s remaining")
    -- v2.3.0 text pass: Class Tools texts carry the guarded 1px shadow fallback.
    eq(fire.text.shadow_offset and fire.text.shadow_offset[1], 1,
        "Class Tools v230: icon text shadow offset x is 1")
    eq(fire.text.shadow_offset and fire.text.shadow_offset[2], -1,
        "Class Tools v230: icon text shadow offset y is -1")
    eq(fire.count_text.shadow_offset and fire.count_text.shadow_offset[1], 1,
        "Class Tools v230: count text shadow offset is applied")
    eq(earth:GetAlpha(), 0.45, "SHAMAN earth empty: dim 0.45 alpha")
    eq(earth.texture.desaturated, true, "SHAMAN earth empty: desaturated")
    eq(water:GetAlpha(), 0.45, "SHAMAN water empty: dim 0.45 alpha")
    eq(air.text.text, "2m", "SHAMAN air: 110s shows as 2m")

    -- Forever restricted Totem slot (GetTotemInfo returns nil -> GetTotemDuration sink,
    -- skipping empty slots when IsZero() == true) and restricted Summon Hawk
    local fake_totem_obj = { opaque = "forever_totem_obj", IsZero = function() return false end }
    local zero_totem_obj = { opaque = "empty_forever_totem_obj", IsZero = function() return true end }
    local f = make_sandbox({
        class = "SHAMAN",
        family = "FOREVER",
        totems = { [1] = nil, [2] = nil, [3] = { have = false }, [4] = { have = false } },
        totem_durs = { [1] = fake_totem_obj, [2] = zero_totem_obj },
    })
    f.CTH.init(f.ST)
    local ff, fe = f.CTH.icons[1], f.CTH.icons[2]
    eq(ff.cooldown.cd_obj, fake_totem_obj, "SHAMAN Forever: feeds active GetTotemDuration object to cooldown sink")
    eq(ff.cooldown.cd_clear_if_zero, true, "SHAMAN Forever: clearIfZero is true")
    eq(ff:GetAlpha(), 1, "SHAMAN Forever: active totem keeps alpha 1")
    check(f.sb.last_binding ~= nil and f.sb.last_binding.duration_obj == fake_totem_obj,
        "SHAMAN Forever: binds native DurationTextBinding")
    eq(fe.cooldown.cd_obj, nil, "SHAMAN Forever: IsZero()==true totem slot stays empty (no active sink)")
    eq(fe:GetAlpha(), 0.45, "SHAMAN Forever: IsZero()==true totem slot dims to 0.45 alpha")
    eq(fe.texture.desaturated, true, "SHAMAN Forever: IsZero()==true totem slot desaturated")
end

-- 3. Hunter Traps (4 traps only, 60s placed tracking + replacement + expiry) + 2-Hawk FIFO queue
do
    local b = make_sandbox({
        class = "HUNTER",
        family = "FOREVER",
        clock = 200,
    })
    b.CTH.init(b.ST)
    eq(#b.CTH.icons, 4, "HUNTER: 4 left-side trap slots only (Freezing/Frost/Immolation/Explosive)")
    local immo, explo = b.CTH.icons[3], b.CTH.icons[4]
    local driver = b.CTH.driver
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast1", 13795)
    b.CTH.update(b.ST, 210)
    eq(immo.text.shown, true, "HUNTER trap: placed Immolation Trap shows countdown")
    eq(immo.text.text, "50", "HUNTER trap: placed countdown reads 50s at +10s")
    check(immo._border_color ~= nil and immo._border_color[1] == 1.0,
        "HUNTER trap: active placed trap gets gold border")

    -- Casting Explosive Trap replaces Immolation Trap as the placed trap
    b.sb.now = 215
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "cast2", 13813)
    b.CTH.update(b.ST, 220)
    eq(immo.text.shown, false, "HUNTER trap: previous Immolation Trap cleared on new trap")
    eq(explo.text.text, "55", "HUNTER trap: Explosive Trap reads 55s remaining")

    -- Summon Hawk active-guardian FIFO tracker (2-slot 18s queue via UNIT_SPELLCAST_SUCCEEDED)
    b.sb.now = 200
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 1293241)
    local h_cnt, h_rem = b.CTH.get_active_hawks(200)
    eq(h_cnt, 1, "HUNTER Summon Hawk: 1 active hawk recorded")
    eq(h_rem, 18, "HUNTER Summon Hawk: 1st hawk timer reads 18s")

    b.sb.now = 206
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h2", 1293527)
    h_cnt, h_rem = b.CTH.get_active_hawks(206)
    eq(h_cnt, 2, "HUNTER Summon Hawk: 2nd hawk raises active count to 2")
    eq(h_rem, 12, "HUNTER Summon Hawk: shows soonest-expiring hawk (12s)")

    -- Casting a 3rd hawk caps active count at 2 and evicts the oldest (exp=218)
    b.sb.now = 212
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h3", 1293527)
    h_cnt, h_rem = b.CTH.get_active_hawks(212)
    eq(h_cnt, 2, "HUNTER Summon Hawk: 3rd cast remains capped at 2")
    eq(h_rem, 12, "HUNTER Summon Hawk: oldest evicted, new soonest expires at 224 (12s rem)")

    -- At t=225, the 2nd cast (exp=224) expires, leaving 1 hawk (exp=230, rem=5)
    h_cnt, h_rem = b.CTH.get_active_hawks(225)
    eq(h_cnt, 1, "HUNTER Summon Hawk: expiry drops count from 2 to 1")
    eq(h_rem, 5, "HUNTER Summon Hawk: surviving hawk reads 5s remaining")

    -- At t=231, all hawks expired
    h_cnt = b.CTH.get_active_hawks(231)
    eq(h_cnt, 0, "HUNTER Summon Hawk: count returns 0 after all hawks expire")

    -- get_hawk_entries: positional per-icon snapshot for the two Utility icons
    b.sb.now = 300
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "hx1", 1293241)
    b.sb.now = 309
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "hx2", 1293527)
    local entries = b.CTH.get_hawk_entries(309)
    eq(#entries, 2, "HUNTER Summon Hawk entries: two active entries at t=309")
    eq(entries[1].remaining, 9, "HUNTER Summon Hawk entries: slot 1 is the soonest (9s left)")
    eq(entries[2].remaining, 18, "HUNTER Summon Hawk entries: slot 2 is the newest (18s left)")
    eq(entries[1].start, 300, "HUNTER Summon Hawk entries: slot 1 start stamped")
    eq(entries[2].duration, 18, "HUNTER Summon Hawk entries: slot 2 duration stamped")
    eq(entries[2].expires, 327, "HUNTER Summon Hawk entries: slot 2 expiry stamped")
    -- Independent expiry: slot 1 dies at 318, slot 2 survives with its own clock.
    entries = b.CTH.get_hawk_entries(320)
    eq(#entries, 1, "HUNTER Summon Hawk entries: slot 1 expired independently by t=320")
    eq(entries[1].remaining, 7, "HUNTER Summon Hawk entries: survivor reads 7s at t=320")
    entries = b.CTH.get_hawk_entries(400)
    eq(#entries, 0, "HUNTER Summon Hawk entries: empty snapshot after full expiry")

    -- Era skips unlearned traps cleanly
    local era = make_sandbox({
        class = "HUNTER",
        family = "ERA",
        default_known = false,
        known = { [1499] = true, [13795] = true },
    })
    era.CTH.init(era.ST)
    eq(era.CTH.icons[4]:IsShown(), false, "HUNTER Era: unlearned Explosive Trap auto-hides")
end

-- 4. Warrior, Paladin, Druid, Rogue left-side slots + Design Mode
do
    local w = make_sandbox({
        class = "WARRIOR",
        clock = 300,
        target_auras = {
            [1] = { name = "Sunder Armor", spell_id = 11597, count = 5, duration = 30, expires = 320 },
        },
    })
    w.CTH.init(w.ST)
    local sunder = w.CTH.icons[4]
    eq(sunder.count_text.shown, true, "WARRIOR Sunder Armor: shows stack badge")
    eq(sunder.count_text.text, "5", "WARRIOR Sunder Armor: stack text reads 5")
    eq(sunder.text.text, "20", "WARRIOR Sunder Armor: remaining text reads 20")

    local p = make_sandbox({
        class = "PALADIN",
        default_known = true,
        known = { [1311649] = false, [20423] = false }, -- test Seal of Fury unlearned hide
    })
    p.known = { [20423] = false }
    for _, id in ipairs({ 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 }) do
        p.sb.known[id] = false
    end
    p.CTH.invalidate_known_cache()
    p.CTH.init(p.ST)
    eq(#p.CTH.icons, 9, "PALADIN: 9 slots (seals/RF/Retribution + blessings + Oath of Light)")
    eq(p.CTH.icons[3]:IsShown(), false, "PALADIN: unlearned Seal of Fury hides")

    local d = make_sandbox({
        class = "DRUID",
        family = "FOREVER",
        clock = 400,
        target_auras = {
            [1] = { name = "Faerie Fire", spell_id = 9907, duration = 40, expires = 432 },
        },
    })
    d.CTH.init(d.ST)
    eq(#d.CTH.icons, 6, "DRUID: 6 left-side tool slots (Mark of the Wild + Thorns added)")
    eq(d.CTH.icons[1]:GetAlpha(), 1, "DRUID Forever: base Faerie Fire (9907) activates left-side tool slot")
    eq(d.CTH.icons[1].text.text, "32", "DRUID Forever: base Faerie Fire countdown reads 32s")

    -- Name-only "Faerie Fire" (without Feral suffix or rank ID) also matches via alt_names
    d.sb.target_auras[1] = { name = "Faerie Fire", spell_id = nil, duration = 40, expires = 425 }
    d.CTH.update(d.ST, 400)
    eq(d.CTH.icons[1]:GetAlpha(), 1, "DRUID alt_names: name-only Faerie Fire activates slot")
    eq(d.CTH.icons[1].text.text, "25", "DRUID alt_names: name-only Faerie Fire countdown reads 25s")

    local r = make_sandbox({ class = "ROGUE" })
    r.CTH.init(r.ST)
    eq(#r.CTH.icons, 6, "ROGUE: 6 left-side tool slots (SnD/Expose/Feint/Distract + MH/OH poisons)")

    local desc = r.sb.design_elements.class_tools_hud
    check(desc ~= nil, "Design Mode registered class_tools_hud element")
    if desc then
        desc.save(-230.2, -90.4)
        eq(r.sb.class_db.class_tools_hud_x, -230, "Design Mode save rounds X")
        eq(r.sb.class_db.class_tools_hud_y, -90, "Design Mode save rounds Y")
        desc.reset()
        eq(r.sb.class_db.class_tools_hud_x, -205, "Design Mode reset restores -205")
        eq(r.sb.class_db.class_tools_hud_y, -96, "Design Mode reset restores -96")
    end
    -- Direct mouse drag when unlocked
    r.CTH.frame.cx, r.CTH.frame.cy = 285, 315 -- UIParent center (500, 400) -> -215, -85
    eq(r.CTH.frame.mouse_enabled, false, "locked Class Tools HUD is click-through")
    r.sb.class_db.class_tools_hud_locked = false
    r.CTH.apply_settings(r.ST)
    eq(r.CTH.frame.mouse_enabled, true, "unlocked Class Tools HUD enables mouse")
    r.CTH.frame.scripts.OnDragStart(r.CTH.frame)
    eq(r.CTH.frame.moving, true, "unlocked Class Tools HUD starts moving on drag")
    r.CTH.frame.scripts.OnDragStop(r.CTH.frame)
    eq(r.sb.class_db.class_tools_hud_x, -215, "direct drag saves rounded X offset")
    eq(r.sb.class_db.class_tools_hud_y, -85, "direct drag saves rounded Y offset")
end

-- Per-ability dashboard switch gate (2026-12-12): class_tools_hud_show_<key>
-- nil-safe (absent = shown, == false hides), read via rawget in layout.
do
    local b = make_sandbox({ class = "HUNTER" })
    b.CTH.init(b.ST)
    local trap = b.CTH.icons[4]
    eq(trap:IsShown(), true, "tools switch: Explosive Trap shown by default (absent key = on)")
    b.sb.class_db.class_tools_hud_show_explosive_trap = false
    b.CTH.layout(b.ST)
    eq(trap:IsShown(), false, "tools switch: == false hides the slot")
    b.sb.class_db.class_tools_hud_show_explosive_trap = true
    b.CTH.layout(b.ST)
    eq(trap:IsShown(), true, "tools switch: == true shows the slot again")
    b.sb.class_db.class_tools_hud_show_explosive_trap = nil
end

-- Warrior Expose Armor any-source slot + Paladin Retribution Aura identity slot
-- (audit228_debuffs_topend §7/§2B) and the dead guardian painter removal (§7,
-- audit228_hud §5): the painter had zero declaring slots, so it and its dispatch
-- arms are gone; the hawk tracker feeding Utility stays (get_active_hawks).
do
    local function find_slot(sandbox, cls, key)
        for _, slot in ipairs(sandbox.CTH.get_slots(cls) or {}) do
            if slot.key == key then return slot end
        end
        return nil
    end
    local probe = make_sandbox({ class = "WARRIOR" })
    local ea = find_slot(probe, "WARRIOR", "expose_armor")
    check(ea ~= nil, "WARRIOR: Expose Armor slot declared (any-source suppressor display)")
    if ea then
        eq(ea.kind, "debuff", "WARRIOR EA slot: kind is debuff (target HARMFUL scan)")
        eq(ea.any_source, true, "WARRIOR EA slot: any_source bypasses the spell-known gate")
        eq(ea.show_cd, nil, "WARRIOR EA slot: no show_cd (identity face, no cast-cd claim)")
        check(ea._match_ids[8647] == true and ea._match_ids[11198] == true
            and ea._match_ids[26996] == true, "WARRIOR EA slot: ladder carries 8647/11198/26996")
    end
    local ret_decl = find_slot(probe, "PALADIN", "retribution_aura")
    check(ret_decl ~= nil, "PALADIN: Retribution Aura identity slot declared")
    if ret_decl then
        eq(ret_decl.kind, "buff", "PALADIN Retribution slot: kind is buff (player HELPFUL scan)")
        eq(ret_decl.show_cd, nil, "PALADIN Retribution slot: no show_cd (permanent identity only)")
        check(ret_decl._match_ids[7294] == true and ret_decl._match_ids[10301] == true
            and ret_decl._match_ids[13008] == true, "PALADIN Retribution slot: DB2 ladder carried")
    end
    local cs_decl = find_slot(probe, "WARRIOR", "commanding_shout")
    check(cs_decl ~= nil, "WARRIOR: Commanding Shout slot declared (class-utility row, 300 s)")
    if cs_decl then
        eq(cs_decl.kind, "buff", "WARRIOR Commanding slot: kind is buff (player HELPFUL scan)")
        check(cs_decl._match_ids[403215] == true and cs_decl._match_ids[469] == true,
            "WARRIOR Commanding slot: ladder carries Forever 403215 + classic 469")
    end
    local function decl_pin(cls, key, kind, ids, label)
        local d = find_slot(probe, cls, key)
        check(d ~= nil, label .. " declared")
        if d then
            eq(d.kind, kind, label .. ": kind")
            for _, id in ipairs(ids) do
                check(d._match_ids[id] == true, label .. ": ladder carries " .. id)
            end
        end
        return d
    end
    decl_pin("PALADIN", "blessing_of_might", "buff", { 19740, 25782, 25916, 25291 }, "PALADIN Blessing of Might (class-utility long buff)")
    decl_pin("PALADIN", "blessing_of_wisdom", "buff", { 19742, 25894, 25918, 25290 }, "PALADIN Blessing of Wisdom (class-utility long buff)")
    decl_pin("PALADIN", "blessing_of_kings", "buff", { 20217, 25898 }, "PALADIN Blessing of Kings (class-utility long buff)")
    decl_pin("PALADIN", "oath_of_light", "buff", { 1328548 }, "PALADIN Oath of Light (class-utility long buff)")
    decl_pin("WARRIOR", "oath_of_light", "buff", { 1328548 }, "WARRIOR Oath of Light (class-utility long buff)")
    decl_pin("DRUID", "mark_of_the_wild", "buff", { 1126, 21849, 9885 }, "DRUID Mark/Gift of the Wild (class-utility long buff)")
    decl_pin("DRUID", "thorns", "buff", { 467, 9910 }, "DRUID Thorns (class-utility long buff)")
    local ls_decl = decl_pin("SHAMAN", "lightning_shield", "buff", { 324, 10432 }, "SHAMAN Lightning Shield (class-utility long buff)")
    if ls_decl then
        eq(ls_decl.show_stacks, nil, "SHAMAN Lightning Shield slot: no stack paint (stance icon owns the count)")
    end
    -- Water Shield duration moved here from the removed long-buff aura row (2.3.3):
    -- Forever id 408510 plus the classic ladder; the stance icon keeps identity/count.
    local ws_decl = decl_pin("SHAMAN", "water_shield", "buff", { 408510, 52127, 24398, 57960 }, "SHAMAN Water Shield (class-utility long buff)")
    if ws_decl then
        eq(ws_decl.show_stacks, nil, "SHAMAN Water Shield slot: no stack paint (stance icon owns the count)")
    end

    -- Known-gate bypass: the warrior never learns Expose Armor, so with every EA id
    -- unknown the slot must still lay out (the scan decides present/absent).
    local w = make_sandbox({
        class = "WARRIOR",
        clock = 300,
        default_known = false,
        known = { [6673] = true, [1160] = true, [6343] = true, [7386] = true,
            [8647] = false, [8649] = false, [8650] = false, [11197] = false, [11198] = false, [26996] = false },
        target_auras = {
            [1] = { name = "Expose Armor", spell_id = 11198, duration = 30, expires = 325 },
        },
    })
    w.CTH.init(w.ST)
    eq(#w.CTH.icons, 7, "WARRIOR: 7 left-side slots (4 upkeep + Expose Armor + Commanding Shout + Oath of Light)")
    local ea_icon = w.CTH.icons[5]
    check(ea_icon ~= nil and ea_icon.slot.key == "expose_armor", "WARRIOR: slot 5 is Expose Armor")
    if ea_icon then
        eq(ea_icon:IsShown(), true, "WARRIOR EA: slot lays out despite the spell being unknown to a warrior")
        eq(ea_icon:GetAlpha(), 1, "WARRIOR EA present (readable): active face")
        check(ea_icon._border_color ~= nil and ea_icon._border_color[2] == 0.90,
            "WARRIOR EA present (readable): active border")
        -- Absent: dim identity face, no active claim.
        w.sb.target_auras = {}
        w.CTH.update(w.ST, 300)
        eq(ea_icon:GetAlpha(), 0.55, "WARRIOR EA absent: dim face")
        check(ea_icon._border_color ~= nil and ea_icon._border_color[1] == 0.08,
            "WARRIOR EA absent: inactive border")
        -- Secret row (sanitized UnitAura reports absent; the raw fallback finds the
        -- identity): active identity face with NO countdown fabricated.
        w.sb.auras_may_be_secret = true
        w.sb.target_auras = {
            [1] = { name = "Expose Armor", spell_id = 11198, duration = 30, expires = 325, secret_row = true },
        }
        w.CTH.update(w.ST, 300)
        eq(ea_icon:GetAlpha(), 1, "WARRIOR EA present (secret row): identity face active via raw fallback")
        eq(ea_icon.cooldown.shown, false, "WARRIOR EA secret row: no cooldown swipe fabricated")
        eq(ea_icon.text.shown, false, "WARRIOR EA secret row: no countdown text fabricated")
        -- Unknown-secret row (name and id both restricted): no identity can be
        -- proven, so the slot must not claim active.
        local secret_name, secret_id = {}, {}
        SECRETS[secret_name] = true
        SECRETS[secret_id] = true
        w.sb.target_auras = {
            [1] = { name = secret_name, spell_id = secret_id, duration = 30, expires = 325, secret_row = true },
        }
        w.CTH.update(w.ST, 300)
        eq(ea_icon:GetAlpha(), 0.55, "WARRIOR EA unknown-secret: dim face (no fake active)")
        -- The dashboard switch still hides the slot (bypass is layout-gate only).
        w.sb.target_auras = {}
        w.sb.class_db.class_tools_hud_show_expose_armor = false
        w.CTH.layout(w.ST)
        eq(ea_icon:IsShown(), false, "WARRIOR EA: dashboard switch == false still hides the slot")
    end

    -- Paladin Retribution Aura: permanent (duration 0) paints identity only.
    local p = make_sandbox({
        class = "PALADIN",
        clock = 300,
        player_auras = {
            [1] = { name = "Retribution Aura", spell_id = 10301, duration = 0, expires = 0 },
        },
    })
    p.CTH.init(p.ST)
    eq(#p.CTH.icons, 9, "PALADIN: 9 slots (seals/RF/Retribution + blessings + Oath of Light)")
    local ret_icon = p.CTH.icons[5]
    check(ret_icon ~= nil and ret_icon.slot.key == "retribution_aura", "PALADIN: slot 5 is Retribution Aura")
    if ret_icon then
        eq(ret_icon:GetAlpha(), 1, "PALADIN Retribution present (permanent): active identity face")
        eq(ret_icon.cooldown.shown, false, "PALADIN Retribution permanent: no cooldown swipe claimed")
        eq(ret_icon.text.shown, false, "PALADIN Retribution permanent: no countdown claimed")
        p.sb.player_auras = {}
        p.CTH.update(p.ST, 300)
        eq(ret_icon:GetAlpha(), 0.55, "PALADIN Retribution absent: dim face")
    end

    -- Dead painter removal: no guardian surface remains in the module text.
    local fh = io.open(ROOT .. "class_tools_hud.lua", "r")
    check(fh ~= nil, "CTH source readable for the guardian grep pin")
    if fh then
        local text = fh:read("*a"):lower()
        fh:close()
        check(text:find("guardian", 1, true) == nil,
            "CTH: dead guardian painter fully removed (grep-zero, case-insensitive)")
        check(text:find("paint_guardian", 1, true) == nil, "CTH: paint_guardian_slot gone")
    end
    -- The hawk tracker the Utility group reads stays alive.
    check(probe.CTH.get_active_hawks ~= nil, "CTH: get_active_hawks tracker survives the painter removal")
end

-- Vertical duration bars (2026-12-13): hunter placed-trap own-clock bar and
-- shaman totem bar. Both start FULL, drain with remaining/duration, hide on
-- empty/expired/hidden-slot faces. Totem secrecy: SecretWhenTotemSlotSecret
-- (Forever) -> compat nils the whole read; the painter re-guards with
-- is_secret (secret => bar hidden, icon kept, no Lua arithmetic on secrets).
do
    -- TRAP: full at placement -> 0.75 at +15s -> 0.5 at +30s -> hidden at expiry;
    -- replacement moves the bar; no-trap slots never allocate one; hidden slot hides it.
    local b = make_sandbox({ class = "HUNTER", family = "FOREVER", clock = 200 })
    b.CTH.init(b.ST)
    local frost, immo, explo = b.CTH.icons[2], b.CTH.icons[3], b.CTH.icons[4]
    local driver = b.CTH.driver
    check(immo.vbar == nil, "trap bar: no bar allocated before any trap is placed")
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "v1", 13795)
    b.CTH.update(b.ST, 200)
    check(immo.vbar ~= nil, "trap bar: placed Immolation Trap allocates the vertical bar")
    if immo.vbar then
        eq(immo.vbar.sb_value, 1, "trap bar: FULL at placement (60/60)")
        eq(immo.vbar.parent, immo, "trap bar: parented to the slot icon frame")
        eq(immo.vbar.kind, "StatusBar", "trap bar: element is a StatusBar")
        eq(immo.vbar.orientation, "VERTICAL", "trap bar: vertical orientation")
        eq(immo.vbar.sb_min, 0, "trap bar: min is 0")
        eq(immo.vbar.sb_max, 1, "trap bar: max is 1 (fraction semantics)")
        eq(immo.vbar.shown, true, "trap bar: shown while the trap is down")
        check(immo.vbar.sb_color ~= nil and immo.vbar.sb_color[1] == 1.0
            and immo.vbar.sb_color[2] == 0.78, "trap bar: gold fill follows the active trap border colour")
        eq(immo.vbar.width, 5, "trap bar: width derives from icon size 28 (floor(28*0.18))")
        eq(immo.vbar_bg.shown, true, "trap bar: dark track shown with the bar")
    end
    b.CTH.update(b.ST, 215)
    eq(immo.vbar.sb_value, 0.75, "trap bar: 45/60 remains at +15s (inversion would read 0.25)")
    b.CTH.update(b.ST, 230)
    eq(immo.vbar.sb_value, 0.5, "trap bar: half at 50% elapsed (30/60)")

    -- Replacement: casting Explosive Trap moves the bar and clears Immolation's.
    b.sb.now = 215
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "v2", 13813)
    b.CTH.update(b.ST, 220)
    eq(immo.vbar.shown, false, "trap bar: replaced trap's bar hides")
    check(explo.vbar ~= nil, "trap bar: replacement trap allocates its bar")
    if explo.vbar then
        eq(explo.vbar.sb_value, 55 / 60, "trap bar: Explosive reads 55/60 at +5s")
        eq(explo.vbar.parent, explo, "trap bar: replacement bar parented to its own icon")
    end
    check(frost.vbar == nil, "trap bar: never-placed Frost Trap slot allocates no bar")

    -- Expiry at exactly start+60 clears placed_trap and the bar with it.
    b.CTH.update(b.ST, 275)
    eq(b.CTH.placed_trap, nil, "trap bar: placed trap cleared at expiry (existing logic)")
    eq(explo.vbar.shown, false, "trap bar: hidden at expiry")
    eq(explo.vbar_bg.shown, false, "trap bar: track hidden at expiry")

    -- Icon-size option drives the bar width through layout (no hardcoded 28px).
    b.sb.now = 280
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "v3", 13813)
    b.CTH.update(b.ST, 280)
    eq(explo.vbar.shown, true, "trap bar: fresh trap shows the bar again")
    -- P2 trap trigger clear (R2): an unrelated target aura does not spring
    -- the trap; the placed trap's own effect aura from the player does, at
    -- the CTH.update tick entry.
    b.sb.target_auras = { { name = "Sunder Armor", spell_id = 7386, duration = 30, expires = 400 } }
    b.CTH.update(b.ST, 282)
    check(b.CTH.placed_trap ~= nil, "P2 trap trigger: an unrelated target aura does not spring the trap")
    b.sb.target_auras = { { name = "Explosive Trap", spell_id = 13813, duration = 20, expires = 400 } }
    b.CTH.update(b.ST, 285)
    eq(b.CTH.placed_trap, nil, "P2 trap trigger: the effect aura clears placed_trap at the tick entry")
    eq(b.CTH.last_tick_at, 285, "P2 drv stamp: CTH.update stamps last_tick_at")
    check(type(b.CTH.face_counts) == "table"
        and b.CTH.face_counts.shown + b.CTH.face_counts.hidden == #b.CTH.icons,
        "P2 cth2: face_counts partitions the icons")
    b.sb.target_auras = {}
    b.sb.class_db.class_tools_hud_icon_size = 40
    b.CTH.layout(b.ST)
    eq(explo.vbar.width, 7, "trap bar: width follows icon_size 40 (floor(40*0.18)) after layout")
    eq(explo.vbar_bg.width, 7, "trap bar track: width follows icon_size 40 after layout")

    -- Hidden slot (dashboard switch == false) hides the bar with the icon.
    b.sb.class_db.class_tools_hud_show_explosive_trap = false
    b.CTH.layout(b.ST)
    eq(explo:IsShown(), false, "trap bar: dashboard switch hides the slot icon")
    eq(explo.vbar.shown, false, "trap bar: hidden slot hides its bar")
    -- P2 expiry at the entry: an expired placed trap clears even while its
    -- slot icon is hidden (the painter never runs for a hidden icon).
    b.CTH.placed_trap = { key = "explosive_trap", start = 100, duration = 60, expires = 160 }
    b.CTH.update(b.ST, 300)
    eq(b.CTH.placed_trap, nil, "P2 trap expiry: entry clear runs while the slot is hidden")

    -- TOTEM plain path (Era numeric): full at drop, drains with remaining.
    local t = make_sandbox({
        class = "SHAMAN", family = "ERA", clock = 100,
        totems = {
            [1] = { have = true, name = "Searing Totem", start = 100, duration = 55, icon = "searing_tex", spell_id = 3599 },
            [2] = { have = false },
            [3] = { have = true, name = "Healing Stream Totem", start = 85, duration = 55, icon = "hs_tex", spell_id = 5394 },
            [4] = { have = false },
        },
    })
    t.CTH.init(t.ST)
    local tfire, fearth, twater = t.CTH.icons[1], t.CTH.icons[2], t.CTH.icons[3]
    check(tfire.vbar ~= nil, "totem bar: live Fire Totem allocates the vertical bar")
    if tfire.vbar then
        eq(tfire.vbar.sb_value, 1, "totem bar: FULL at drop (55/55)")
        eq(tfire.vbar.parent, tfire, "totem bar: parented to the slot icon frame")
        eq(tfire.vbar.orientation, "VERTICAL", "totem bar: vertical orientation")
        eq(tfire.vbar.sb_min, 0, "totem bar: min is 0")
        eq(tfire.vbar.sb_max, 1, "totem bar: max is 1 (fraction semantics)")
        eq(tfire.vbar.shown, true, "totem bar: shown while the totem is down")
        check(tfire.vbar.sb_color ~= nil and tfire.vbar.sb_color[1] == 0.95
            and tfire.vbar.sb_color[2] == 0.38, "totem bar: Fire fill follows the totem border colour")
    end
    eq(twater.vbar.sb_value, 40 / 55, "totem bar: Water reads 40/55 at 15s elapsed")
    check(fearth.vbar == nil, "totem bar: empty Earth slot allocates no bar (hidden face)")
    t.CTH.update(t.ST, 128)
    eq(twater.vbar.sb_value, 12 / 55, "totem bar: drains with remaining (12/55 at t=128)")

    -- TOTEM Forever restricted face (have==nil -> GetTotemDuration object):
    -- icon paints via the duration-object sink, bar stays hidden (no numerics).
    local fake_totem_obj = { opaque = "forever_totem_obj", IsZero = function() return false end }
    local f = make_sandbox({
        class = "SHAMAN", family = "FOREVER",
        totems = { [1] = nil, [2] = nil, [3] = { have = false }, [4] = { have = false } },
        totem_durs = { [1] = fake_totem_obj },
    })
    f.CTH.init(f.ST)
    eq(f.CTH.icons[1]:GetAlpha(), 1, "totem bar Forever face: icon stays active via duration object")
    check(f.CTH.icons[1].vbar == nil, "totem bar Forever face: no bar without plain numerics (hidden, icon kept)")

    -- TOTEM secret fakes: is_secret guard FIRST. A secret NUMBER pair must hide
    -- the bar (arithmetic on it would paint a sharp-looking wrong bar); a secret
    -- TABLE must not throw. Icon stays active either way. Registry cleaned after.
    SECRETS[85] = true
    SECRETS[55] = true
    local snum = make_sandbox({
        class = "SHAMAN", family = "ERA", clock = 100,
        totems = {
            [1] = { have = true, name = "Searing Totem", start = 85, duration = 55, icon = "sec_tex", spell_id = 3599 },
            [2] = { have = false }, [3] = { have = false }, [4] = { have = false },
        },
    })
    snum.CTH.init(snum.ST)
    eq(snum.CTH.icons[1]:GetAlpha(), 1, "totem bar secret numbers: icon stays active")
    check(snum.CTH.icons[1].vbar == nil, "totem bar secret numbers: bar hidden (is_secret fail-closed, no arithmetic)")
    -- S1 (audit228 polish): the plain gate covers the WHOLE cooldown branch,
    -- not only the vertical bar: secret numbers are never fed to SetCooldown,
    -- the swipe stays hidden and no countdown text paints.
    eq(snum.CTH.icons[1].cooldown.cd_start, nil, "S1 secret numbers: cooldown never fed (no arithmetic path)")
    eq(snum.CTH.icons[1].cooldown.shown, false, "S1 secret numbers: cooldown swipe hidden")
    eq(snum.CTH.icons[1].text.shown, false, "S1 secret numbers: countdown text hidden")
    SECRETS[85] = nil
    SECRETS[55] = nil

    local fake_start = {}
    SECRETS[fake_start] = true
    local stab = make_sandbox({
        class = "SHAMAN", family = "ERA", clock = 100,
        totems = {
            [1] = { have = true, name = "Searing Totem", start = fake_start, duration = 55, icon = "sec_tex", spell_id = 3599 },
            [2] = { have = false }, [3] = { have = false }, [4] = { have = false },
        },
    })
    local ok_tab, err_tab = pcall(stab.CTH.init, stab.ST)
    check(ok_tab, "totem bar secret table: painter does not throw (got " .. tostring(err_tab) .. ")")
    eq(stab.CTH.icons[1]:GetAlpha(), 1, "totem bar secret table: icon stays active")
    check(stab.CTH.icons[1].vbar == nil, "totem bar secret table: bar hidden")
    SECRETS[fake_start] = nil

    -- Design preview never paints bars (registration/layout untouched).
    local d = make_sandbox({
        class = "SHAMAN", family = "ERA", clock = 100,
        totems = {
            [1] = { have = true, name = "Searing Totem", start = 100, duration = 55, icon = "x", spell_id = 3599 },
            [2] = { have = false }, [3] = { have = false }, [4] = { have = false },
        },
    })
    d.sb.class_db.class_tools_hud_locked = false
    d.CTH.init(d.ST)
    check(d.CTH.icons[1].vbar == nil, "preview: design-mode paint allocates/hides no vertical bar")
end

-- Weapon temp-enchant faces (kind="enchant", 2026-12-17): present paints lit
-- with expiry/charges; definite-absent on an equipped weapon paints the warn
-- face; unknown/unequipped dims and never claims missing.
do
    local e = make_sandbox({
        class = "ROGUE", family = "FOREVER", clock = 500,
        enchants = {
            mainhand = { present = true, timeLeftMs = 1740000, charges = 20 },
            offhand = { present = false },
        },
        inv_items = { [16] = 12345, [17] = 23456 },
    })
    e.CTH.init(e.ST)
    local mh, oh
    for i = 1, #e.CTH.icons do
        if e.CTH.icons[i].slot.key == "poison_mh" then mh = e.CTH.icons[i] end
        if e.CTH.icons[i].slot.key == "poison_oh" then oh = e.CTH.icons[i] end
    end
    check(mh ~= nil and oh ~= nil, "enchant: ROGUE has poison_mh/poison_oh icons")
    e.CTH.update(e.ST, 500)
    eq(mh:GetAlpha(), 1, "enchant present: alpha 1")
    eq(mh.texture.desaturated, false, "enchant present: not desaturated")
    eq(mh.text.text, "29m", "enchant present: expiry minutes text (1740000ms -> 29m)")
    eq(mh.text.shown, true, "enchant present: text shown")
    eq(oh:GetAlpha(), 1, "enchant missing on equipped OH: alpha 1 (warn face, not dimmed)")
    eq(oh.texture.desaturated, true, "enchant missing: desaturated warn face")
    eq(oh.text.text, "!", "enchant missing: '!' warn text")
    local bc = oh._border_color
    check(type(bc) == "table" and bc[1] > 0.9 and bc[2] < 0.4, "enchant missing: red warn border")

    -- Charges-only detail (no timeLeftMs) reads the charge count.
    e.sb.enchants.mainhand = { present = true, charges = 17 }
    e.CTH.update(e.ST, 500)
    eq(mh.text.text, "17", "enchant present: charges text when no timeLeftMs")

    -- Unknown detail (nil) dims and never claims missing.
    e.sb.enchants.offhand = nil
    e.CTH.update(e.ST, 500)
    eq(oh:GetAlpha(), 0.55, "enchant unknown: dimmed inactive face")
    eq(oh.text.shown, false, "enchant unknown: no warn text")

    -- Definite-absent but NO weapon equipped: not missing, dims.
    e.sb.enchants.offhand = { present = false }
    e.sb.inv_items[17] = nil
    e.CTH.update(e.ST, 500)
    eq(oh:GetAlpha(), 0.55, "enchant absent+unequipped: dimmed (nothing to enchant)")
    eq(oh.text.shown, false, "enchant absent+unequipped: no warn text")
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/class_tools_hud_state.lua")
