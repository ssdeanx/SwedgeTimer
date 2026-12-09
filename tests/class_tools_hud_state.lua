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
--   * Warrior (Sunder stacks + Battle/Demo/Thunder Clap), Paladin (Seals + RF + Sof auto-hide),
--     Druid (Faerie Fire + Demo Roar + Tiger's Fury + Omen of Clarity), Rogue (SnD/Expose/Feint/Distract)
--   * Design Mode registration (key = "class_tools_hud", save, reset, lock)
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
        totems = opts.totems or {},
        totem_durs = opts.totem_durs or {},
        player_auras = opts.player_auras or {},
        target_auras = opts.target_auras or {},
        cooldowns = opts.cooldowns or {},
        known = opts.known or {},
        known_states = opts.known_states or {},
        secrecy = opts.secrecy or {},
        dur_objs = opts.dur_objs or {},
        design_elements = {},
        class_db = opts.class_db or {},
        by_name = {},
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
            SetHeight = function() end,
            SetWidth = function() end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
        }
    end

    local function new_fs()
        return {
            shown = true, text = "", color = nil,
            SetPoint = function() end,
            SetFont = function() return true end,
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
            UnitAura = function(unit, idx, filter)
                local list = (unit == "target" and filter == "HARMFUL") and sb.target_auras
                    or ((unit == "player" and filter == "HELPFUL") and sb.player_auras or {})
                local row = list[idx]
                if not row then return nil end
                return row.name, row.icon, row.count or 1, nil, row.duration or 0, row.expires or 0, "player", nil, nil, row.spell_id
            end,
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

    for _, rel in ipairs({ "config_presets.lua", "class_tools_hud.lua" }) do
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
    eq(#b.CTH.icons, 4, "SHAMAN: 4 elemental totem slots created")
    eq(fire.texture.texture, "searing_tex", "SHAMAN fire: shows active totem texture")
    eq(fire:GetAlpha(), 1, "SHAMAN fire: active alpha is 1")
    eq(fire.texture.desaturated, false, "SHAMAN fire: active not desaturated")
    eq(fire.cooldown.shown, true, "SHAMAN fire: active shows cooldown swipe")
    eq(fire.text.text, "40", "SHAMAN fire: shows 40s remaining")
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

    local sec_start, sec_dur = secret(990), secret(18)
    local fake_hawk_obj = { opaque = "forever_hawk_obj" }
    local fh = make_sandbox({
        class = "HUNTER",
        family = "FOREVER",
        cooldowns = { [1293241] = { start = sec_start, duration = sec_dur, restricted = true } },
        dur_objs = { [1293241] = fake_hawk_obj },
    })
    fh.CTH.init(fh.ST)
    eq(fh.CTH.icons[5].cooldown.cd_obj, fake_hawk_obj,
        "HUNTER Forever: restricted Summon Hawk uses native DurationObject sink")
end

-- 3. Hunter Traps (60s placed tracking + replacement + expiry) + Summon Hawk + Mark
do
    local b = make_sandbox({
        class = "HUNTER",
        family = "FOREVER",
        clock = 200,
        player_auras = {
            [1] = { name = "Summon Hawk", spell_id = 1293527, count = 2, duration = 18, expires = 212 },
        },
        target_auras = {
            [1] = { name = "Hunter's Mark", spell_id = 14325, duration = 120, expires = 300 },
        },
    })
    b.CTH.init(b.ST)
    eq(#b.CTH.icons, 6, "HUNTER: 6 left-side tool slots (4 traps + Hawk + Mark)")
    local immo, explo, hawk, mark = b.CTH.icons[3], b.CTH.icons[4], b.CTH.icons[5], b.CTH.icons[6]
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
    -- When 0 hawks are recorded, the legacy/optional aura or CD path runs; once summoned,
    -- each cast queues an 18s hawk capped at 2 with gold border and stack badge 1 / 2.
    b.sb.now = 200
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h1", 1293241)
    b.CTH.update(b.ST, 200)
    eq(hawk.count_text.shown, true, "HUNTER Summon Hawk: stack badge shown at 1 hawk")
    eq(hawk.count_text.text, "1", "HUNTER Summon Hawk: stack count reads 1")
    eq(hawk.text.text, "18", "HUNTER Summon Hawk: 1st hawk timer reads 18s")
    check(hawk._border_color ~= nil and hawk._border_color[2] >= 0.85,
        "HUNTER Summon Hawk: 1 active hawk uses green border")

    b.sb.now = 206
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h2", 1293527)
    b.CTH.update(b.ST, 206)
    eq(hawk.count_text.text, "2", "HUNTER Summon Hawk: 2nd hawk raises stack count to 2")
    eq(hawk.text.text, "12", "HUNTER Summon Hawk: shows soonest-expiring hawk (12s)")
    check(hawk._border_color ~= nil and hawk._border_color[1] == 1.0,
        "HUNTER Summon Hawk: 2/2 hawks uses gold cap border")

    -- Casting a 3rd hawk caps active count at 2 and evicts the oldest (exp=218)
    b.sb.now = 212
    driver.scripts.OnEvent(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "h3", 1293527)
    b.CTH.update(b.ST, 212)
    eq(hawk.count_text.text, "2", "HUNTER Summon Hawk: 3rd cast remains capped at 2")
    eq(hawk.text.text, "12", "HUNTER Summon Hawk: oldest evicted, new soonest expires at 224 (12s rem)")

    -- At t=225, the 2nd cast (exp=224) expires, leaving 1 hawk (exp=230, rem=5)
    b.sb.now = 225
    b.CTH.update(b.ST, 225)
    eq(hawk.count_text.text, "1", "HUNTER Summon Hawk: expiry drops stack count from 2 to 1")
    eq(hawk.text.text, "5", "HUNTER Summon Hawk: surviving hawk reads 5s remaining")
    check(hawk._border_color ~= nil and hawk._border_color[2] >= 0.85,
        "HUNTER Summon Hawk: 1 remaining hawk reverts border to green")

    -- At t=231, all hawks expired (reverts to empty / fallback aura or CD)
    b.sb.player_auras = {}
    b.sb.now = 231
    b.CTH.update(b.ST, 231)
    eq(hawk.count_text.shown, false, "HUNTER Summon Hawk: stack badge hides after all hawks expire")
    eq(mark:GetAlpha(), 1, "HUNTER Hunter's Mark: active target debuff alpha 1")

    -- Era skips Summon Hawk cleanly when unlearned
    local era = make_sandbox({
        class = "HUNTER",
        family = "ERA",
        default_known = false,
        known = { [1499] = true, [13795] = true, [1130] = true },
    })
    era.CTH.init(era.ST)
    eq(era.CTH.icons[5]:IsShown(), false, "HUNTER Era: unlearned Summon Hawk auto-hides")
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
    eq(#p.CTH.icons, 4, "PALADIN: 4 seal/RF slots")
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
    eq(#d.CTH.icons, 4, "DRUID: 4 left-side tool slots")
    eq(d.CTH.icons[1]:GetAlpha(), 1, "DRUID Forever: base Faerie Fire (9907) activates left-side tool slot")
    eq(d.CTH.icons[1].text.text, "32", "DRUID Forever: base Faerie Fire countdown reads 32s")

    -- Name-only "Faerie Fire" (without Feral suffix or rank ID) also matches via alt_names
    d.sb.target_auras[1] = { name = "Faerie Fire", spell_id = nil, duration = 40, expires = 425 }
    d.CTH.update(d.ST, 400)
    eq(d.CTH.icons[1]:GetAlpha(), 1, "DRUID alt_names: name-only Faerie Fire activates slot")
    eq(d.CTH.icons[1].text.text, "25", "DRUID alt_names: name-only Faerie Fire countdown reads 25s")

    local r = make_sandbox({ class = "ROGUE" })
    r.CTH.init(r.ST)
    eq(#r.CTH.icons, 4, "ROGUE: 4 left-side tool slots")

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

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/class_tools_hud_state.lua")
