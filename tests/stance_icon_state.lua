-- tests/stance_icon_state.lua: offline tests for stance_icon.lua - the single left-side
-- aspect / stance / seal / shield / form / stealth icon.
--
-- One instrumented client sandbox (fake CreateFrame/UIParent, a scripted st.api and the
-- REAL guard.lua) drives the REAL module: the reference id provenance, the three-value
-- state contract (nil | false | string), the documented eleven-value aura unpack, the
-- secret-value ordering (is_secret BEFORE any nil test / table key / format), the
-- restricted-row rules, the lazy spell-data resolve, the frame/placement/paint paths,
-- the driver throttle + failsafe, the shared guard, and the in-combat refusal.
--
-- THE SECRET CONTRACT (WoW Forever / Mainline-code clients): a restricted aura read is
-- an opaque value whose type() still reports the underlying type, while a comparison
-- used as a value test, arithmetic, formatting or TABLE INDEXING with one raises
-- (compat.lua's is_secret doc block; the compat UnitAuraRaw shape is the ten classic
-- UnitAura values plus an eleventh `restricted` flag). This suite models a secret as an
-- ordinary value flagged through st.api.is_secret, and - for the table-key pin - installs
-- a protected stance map whose __index raises when a secret is used as a key, which is
-- exactly the client behaviour the ordering guard exists for.
--
-- RED-FIRST: this file is the proof that each pin can fail; the mutation proofs in
-- bench/stance_icon_2026-11-18.md apply one defect at a time to an isolated /tmp copy and
-- require the named FAIL + non-zero exit recorded there.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/stance_icon_state.lua  (any cwd works; ROOT follows arg[0]).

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
-- The secret model
--=========================================================================================
local SECRETS = {}
local function secret(value)
    SECRETS[value] = true
    return value
end
local function is_secret_value(value)
    return SECRETS[value] == true
end
local SECRET_NAME = secret("SECRET_STANCE_NAME")
local SECRET_ID = secret(90777)
local SECRET_COUNT = secret(90778)

--=========================================================================================
-- Sandbox: one instrumented client per build()
--=========================================================================================
-- The texture prototype shared by every faked region (a plain table so a SetPoint call is
-- inspectable). Defined at file scope so the method names never shadow another method's
-- implicit self.
local TextureProto = {}
function TextureProto:SetAllPoints() self.all_points = true end
function TextureProto:SetTexCoord(left, right, top, bottom)
    self.texcoord = { left, right, top, bottom }
end
function TextureProto:SetDrawLayer(layer, sub_layer)
    self.layer, self.sub_layer = layer, sub_layer
end
function TextureProto:SetColorTexture(red, green, blue, alpha)
    self.color = { red, green, blue, alpha }
end
function TextureProto:SetTexture(asset) self.texture = asset end
function TextureProto:SetPoint(point, relative, relative_point, x, y)
    self.point = { point, relative, relative_point, x, y }
end

local function build(opts)
    opts = opts or {}
    local sb = {
        clock = opts.clock or 100,
        reads = 0,          -- api.UnitAuraRaw calls
        spell_reads = 0,    -- api.GetSpellInfo calls
        in_combat = opts.in_combat == true,
        rows = {},          -- aura rows by index (see the reader below)
        spell_data = {},    -- spell id -> { name, icon }
        printed = {},
        created = {},
        by_name = {},
    }

    local function new_region(kind, name, parent)
        local region = {
            kind = kind, name = name, parent = parent,
            shown = true, width = 0, height = 0, frame_level = 10, strata = nil,
            points = {}, point_calls = 0, scripts = {}, events = {}, textures = {}, fontstrings = {},
        }
        function region:SetSize(width, height) self.width, self.height = width, height end
        function region:GetWidth() return self.width end
        function region:GetHeight() return self.height end
        function region:SetPoint(point, relative, relative_point, x, y)
            local entry = { point = point, relative = relative, relative_point = relative_point,
                x = x, y = y }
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
        function region:ClearAllPoints() self.points = {}; self.last_point = nil end
        function region:Show() self.shown = true; self.show_calls = (self.show_calls or 0) + 1 end
        function region:Hide() self.shown = false end
        function region:IsShown() return self.shown end
        function region:IsVisible() return self.shown end
        function region:SetFrameStrata(strata) self.strata = strata end
        function region:SetFrameLevel(level) self.frame_level = level end
        function region:GetFrameLevel() return self.frame_level end
        function region:SetScript(script, fn) self.scripts[script] = fn end
        function region:GetScript(script) return self.scripts[script] end
        function region:RegisterEvent(event) self.events[event] = true end
        function region:EnableMouse(enabled) self.mouse_enabled = enabled end
        function region:CreateTexture()
            local texture = setmetatable({ kind = "Texture" }, { __index = TextureProto })
            self.textures[#self.textures + 1] = texture
            return texture
        end
        -- Shield-charge count text (2.2.8): a recording fontstring, kept off
        -- sb.created (a child region, not a frame) so the frame-count pins
        -- above are untouched.
        function region:CreateFontString()
            local fs = { kind = "FontString", shown = true, text = nil, points = {} }
            -- Dot functions with an explicit region parameter: a colon method
            -- here would shadow the enclosing region's `self` (luacheck 421).
            function fs.SetFont(font_region, ...) font_region.font = { ... } end
            function fs.SetTextColor(font_region, ...) font_region.color = { ... } end
            function fs.SetShadowColor(font_region, ...) font_region.shadow_color = { ... } end
            function fs.SetShadowOffset(font_region, x, y) font_region.shadow_offset = { x, y } end
            function fs.SetJustifyH(font_region, value) font_region.justify = value end
            function fs.SetPoint(font_region, point, relative, relative_point, x, y)
                local entry = { point = point, relative = relative,
                    relative_point = relative_point, x = x, y = y }
                font_region.points[#font_region.points + 1] = entry
                font_region.last_point = entry
            end
            function fs.SetText(font_region, value) font_region.text = value end
            function fs.Show(font_region) font_region.shown = true end
            function fs.Hide(font_region) font_region.shown = false end
            self.fontstrings[#self.fontstrings + 1] = fs
            return fs
        end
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
    env.C_EventUtils = { IsEventValid = function() return true end }
    sb.env = env

    local st = {}
    st.family = opts.family
    st.api = {
        get_time = function() return sb.clock end,
        is_secret = function(value) return is_secret_value(value) end,
        GetSpellInfo = function(spell_id)
            sb.spell_reads = sb.spell_reads + 1
            local entry = sb.spell_data[spell_id]
            if entry == nil then
                return nil
            end
            return entry.name, nil, entry.icon, 0, 0, 0, spell_id
        end,
    }
    -- The reader models compat.api.UnitAuraRaw: the documented ten values plus the
    -- eleventh restricted flag. A row that is not restricted returns restricted=false;
    -- a nil flag is also possible (the ten-value classic shape).
    st.api.UnitAuraRaw = function(_, index, _filter)
        sb.reads = sb.reads + 1
        local row = sb.rows[index]
        if row == nil then
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
        end
        return row.name, row.icon, row.count, row.dispel, row.duration, row.expiration,
            row.source, row.stealable, row.nameplate, row.spell_id, row.restricted
    end

    -- The REAL guard (the house isolation contract) and the REAL module under test.
    local guard_chunk = assert(loadfile(ROOT .. "guard.lua"))
    setfenv(guard_chunk, env)
    local guard_ok, guard_err = pcall(guard_chunk, "SwedgeTimer", st)
    local mod_chunk = assert(loadfile(ROOT .. "stance_icon.lua"))
    setfenv(mod_chunk, env)
    local mod_ok, mod_err = pcall(mod_chunk, "SwedgeTimer", st)
    sb.load_ok = guard_ok and mod_ok
    sb.load_error = (not guard_ok) and guard_err or mod_err
    sb.st = st
    if type(st.stance_icon) ~= "table" then
        return sb
    end
    sb.S = st.stance_icon

    -- The client's own spell data for every reference id: the label is the localized
    -- name (the same string the aura row carries) and the icon a plain texture string.
    for _, stances in pairs(sb.S.CLASS_STANCES) do
        for spell_id, key in pairs(stances) do
            local label = sb.S.KEY_LABELS[key]
            if label ~= nil then
                sb.spell_data[spell_id] = {
                    name = label,
                    icon = "Interface\\Icons\\" .. key,
                }
            end
        end
    end

    local ST = {
        player_class = opts.class or "WARRIOR",
        class_db = opts.class_db or { class_enabled = true },
        profile_db = opts.profile_db or { frame_strata = "MEDIUM" },
    }
    function ST:get_class_table() return self.class_db end
    function ST:get_profile_table() return self.profile_db end
    function ST:Print(message) sb.printed[#sb.printed + 1] = message end
    sb.ST = ST

    sb.mh_anchor = new_region("Frame", "MainhandAnchor", env.UIParent)
    sb.mh_anchor.frame_level = 10
    sb.mh_bar = new_region("Frame", "MainhandBar", sb.mh_anchor)
    sb.ranged_anchor = new_region("Frame", "RangedAnchor", env.UIParent)
    sb.ranged_anchor.frame_level = 12
    sb.ranged_bar = new_region("Frame", "RangedBar", sb.ranged_anchor)
    ST.mainhand = { anchor_frame = sb.mh_anchor }
    ST.ranged = { anchor_frame = sb.ranged_anchor }

    return sb
end

local function frame_named(sb, name)
    return sb.by_name[name]
end

-- The state + the aura reads one update cost (the throttle / skip pins read both).
local function update(sb)
    local before = sb.reads
    local state = sb.S.update(sb.ST)
    return state, sb.reads - before
end

local function update_guarded(sb)
    return sb.S.guarded_update(sb.ST)
end

local function icon_frame(sb)
    return frame_named(sb, "SwedgeTimerStanceIcon")
end

local function last_point(frame)
    local point = frame.last_point
    if point == nil then
        return nil
    end
    return point.point, point.relative, point.relative_point, point.x, point.y
end

local function sorted_keys(map)
    local keys = {}
    for key in pairs(map) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    return keys
end

local function same_list(got, want)
    if #got ~= #want then
        return false
    end
    for i = 1, #got do
        if got[i] ~= want[i] then
            return false
        end
    end
    return true
end

--=========================================================================================
-- 0. Load
--=========================================================================================
local ok_build, base = pcall(build, {})
check(ok_build and type(base) == "table",
    "the sandbox builds (stance_icon.lua + guard.lua load): " .. tostring(ok_build and "" or base))
if not ok_build or type(base) ~= "table" or type(base.S) ~= "table" then
    print("FAIL  stance_icon_state: the module is loadable - cannot continue")
    print(string.format("\n%d checks, %d failed", checks, failures + 1))
    os.exit(1)
end
base.ST.class_db.stance_icon_enabled = true
check(base.load_ok, "the module loads cleanly: " .. tostring(base.load_error))
local S = base.S

--=========================================================================================
-- 1. Reference id provenance (bench/aura_row_reference_2026-11-08.md section 4.8)
--=========================================================================================
-- The exact id sets, sorted. A typo'd, missing or added id fails here before any
-- behaviour is exercised.
local EXPECTED_IDS = {
    WARRIOR = { 71, 2457, 2458 },
    PALADIN = {
        20154, 20162, 20163, 20164, 20165, 20166,
        20287, 20288, 20289, 20290, 20291, 20292, 20293,
        20305, 20306, 20307, 20308, 20347, 20348, 20349, 20356, 20357, 20375,
        20419, 20421, 20422, 20423, 20915, 20918, 20919, 20920, 21082, 21084,
        1311647, 1311649, 1311656,
    },
    SHAMAN = { 324, 325, 905, 945, 8134, 10431, 10432, 52127 },
    DRUID = { 768, 783, 1066, 5487, 9634, 24858 },
    ROGUE = { 1784, 1785, 1786, 1787 },
}
local EXPECTED_KEY_COUNTS = {
    WARRIOR = 3, PALADIN = 7, SHAMAN = 2, DRUID = 6, ROGUE = 1,
}
for _, class in ipairs({ "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "ROGUE" }) do
    local stances = S.CLASS_STANCES[class]
    check(type(stances) == "table", "provenance: " .. class .. " has an id table")
    if type(stances) == "table" then
        local ids = sorted_keys(stances)
        check(same_list(ids, EXPECTED_IDS[class]),
            "provenance: " .. class .. " carries exactly the reference ids (got "
            .. #ids .. ", want " .. #EXPECTED_IDS[class] .. ")")
        local keys = {}
        for _, key in pairs(stances) do
            keys[key] = true
        end
        local keys_sorted = sorted_keys(keys)
        eq(#keys_sorted, EXPECTED_KEY_COUNTS[class],
            "provenance: " .. class .. " collapses its ranks onto the reference key count")
        for _, key in ipairs(keys_sorted) do
            check(type(S.KEY_LABELS[key]) == "string" and S.KEY_LABELS[key] ~= "",
                "provenance: " .. class .. " key " .. key .. " has a user-facing label")
        end
    end
end
-- Multi-rank collapse, explicitly (one key per spell family).
for _, spell_id in ipairs({ 20920, 20919, 20918, 20915, 20375 }) do
    eq(S.CLASS_STANCES.PALADIN[spell_id], "seal_of_command",
        "provenance: Seal of Command rank " .. spell_id .. " collapses to one key")
end
for _, spell_id in ipairs({ 1787, 1786, 1785, 1784 }) do
    eq(S.CLASS_STANCES.ROGUE[spell_id], "stealth",
        "provenance: Stealth rank " .. spell_id .. " collapses to one key")
end
for _, spell_id in ipairs({ 10432, 10431, 8134, 945, 905, 325, 324 }) do
    eq(S.CLASS_STANCES.SHAMAN[spell_id], "lightning_shield",
        "provenance: Lightning Shield rank " .. spell_id .. " collapses to one key")
end
-- Every label is used by at least one id (no orphan copy) and every id has a label.
local used_keys = {}
for _, stances in pairs(S.CLASS_STANCES) do
    for _, key in pairs(stances) do
        used_keys[key] = true
    end
end
local label_count = 0
for key in pairs(S.KEY_LABELS) do
    label_count = label_count + 1
    check(used_keys[key] == true, "provenance: label " .. key .. " is used by an id")
end
eq(label_count, 19, "provenance: exactly the 19 reference state keys carry labels")
-- No stance id appears in two class tables.
local seen_ids = {}
local duplicated = 0
for _, stances in pairs(S.CLASS_STANCES) do
    for spell_id in pairs(stances) do
        if seen_ids[spell_id] ~= nil then
            duplicated = duplicated + 1
        end
        seen_ids[spell_id] = true
    end
end
eq(duplicated, 0, "provenance: no spell id is claimed by two classes")
-- The HUNTER boundary: no hunter list, no hunter support, and not one hunter aspect id.
eq(S.CLASS_STANCES.HUNTER, nil, "provenance: no HUNTER stance list exists (hunter_ui owns that icon)")
eq(S.SUPPORTED.HUNTER, nil, "provenance: HUNTER is not supported")
local supported_count = 0
for _, class in ipairs({ "WARRIOR", "PALADIN", "SHAMAN", "DRUID", "ROGUE" }) do
    check(S.SUPPORTED[class] == true, "provenance: " .. class .. " is supported")
end
for _, value in pairs(S.SUPPORTED) do
    if value == true then supported_count = supported_count + 1 end
end
eq(supported_count, 5, "provenance: exactly the five state-carrying classes are supported")
local HUNTER_ASPECT_IDS = {
    27044, 25296, 14322, 14321, 14320, 14319, 14318, 13165, 34074, 13163,
    5118, 13159, 1299447, 1299446, 1299445, 13161, 13171, 20190, 20043,
}
local leaked_hunter_ids = 0
for _, spell_id in ipairs(HUNTER_ASPECT_IDS) do
    for _, stances in pairs(S.CLASS_STANCES) do
        if stances[spell_id] ~= nil then
            leaked_hunter_ids = leaked_hunter_ids + 1
        end
    end
end
eq(leaked_hunter_ids, 0, "provenance: no hunter aspect id leaks into a stance table")

--=========================================================================================
-- 2. evaluate: the nil | false | string state contract
--=========================================================================================
local ST = base.ST
base.rows = {}
local state, detail = S.evaluate(ST)
eq(state, false, "state: a complete empty scan answers false (no stance)")
eq(detail, nil, "state: no match has no detail")

-- No reader / no secret probe: the client cannot answer -> nil.
local saved_reader = base.st.api.UnitAuraRaw
base.st.api.UnitAuraRaw = nil
eq(S.evaluate(ST), nil, "state: no api.UnitAuraRaw answers nil (cannot answer)")
base.st.api.UnitAuraRaw = saved_reader
local saved_secret = base.st.api.is_secret
base.st.api.is_secret = nil
eq(S.evaluate(ST), nil, "state: no api.is_secret answers nil (the secret contract cannot run)")
base.st.api.is_secret = saved_secret
local saved_api = base.st.api
base.st.api = nil
eq(S.evaluate(ST), nil, "state: no st.api answers nil (cannot answer)")
base.st.api = saved_api

-- Unsupported classes: nil, no frame, no stances.
local saved_class = ST.player_class
ST.player_class = "MAGE"
eq(S.evaluate(ST), nil, "state: a class with no stance state answers nil")
ST.player_class = nil
eq(S.evaluate(ST), nil, "state: no player class answers nil")
ST.player_class = saved_class
eq(S.evaluate(42), nil, "state: a non-table addon object answers nil")

-- A complete readable scan with no stance is false, not nil.
base.rows = {
    { name = "Arcane Intellect", spell_id = 1459 },
    { name = "Battle Shout", spell_id = 6673 },
}
eq(S.evaluate(ST), false, "state: readable rows with no stance answer false")

-- Match by id: the state string + the detail identity.
base.rows = { { name = "Battle Stance", spell_id = 2457 } }
state, detail = S.evaluate(ST)
eq(state, "battle_stance", "state: a stance row matches by spell id")
check(type(detail) == "table", "detail: a match carries the detail table")
eq(detail and detail.key, "battle_stance", "detail: key is the state string")
eq(detail and detail.spell_id, 2457, "detail: spell id is readable")
eq(detail and detail.name, "Battle Stance", "detail: name comes from the client's spell data")
eq(detail and detail.icon, "Interface\\Icons\\battle_stance", "detail: icon is a plain texture string")
eq(detail and detail.count, nil, "detail: a non-stacking row has no count")

-- Match by localized name when the id is absent or unknown (the TBC/triggered-buff shape).
base.rows = { { name = "Battle Stance", spell_id = 999999 } }
state, detail = S.evaluate(ST)
eq(state, "battle_stance", "state: an unknown non-stance id still matches by localized name")
eq(detail and detail.spell_id, 2457, "detail: a name match resolves the reference id")
base.rows = { { name = "Battle Stance" } }
local nil_id_state, nil_id_detail = S.evaluate(ST)
eq(nil_id_state, "battle_stance", "state: a nil spell id matches by localized name")
eq(nil_id_detail and nil_id_detail.spell_id, 2457,
    "detail: a nil-id name match still resolves the reference id")

-- The other classes resolve through the same walk (shields carry the stack count).
base.rows = { { name = "Lightning Shield", spell_id = 325, count = 3 } }
ST.player_class = "SHAMAN"
state, detail = S.evaluate(ST)
eq(state, "lightning_shield", "state: shaman shield resolves")

-- Water Shield id family split (v2.2.8 top-end §10.1): classic sandbox carries
-- 52127 only; a FOREVER sandbox carries 408510 only (52127 has no Forever DB2
-- SpellName row) and resolves a 408510 aura row to water_shield.
eq(S.CLASS_STANCES.SHAMAN[52127], "water_shield", "water shield: the classic bucket carries 52127")
eq(S.CLASS_STANCES.SHAMAN[408510], nil, "water shield: the classic bucket does not carry 408510")
local forever_sb = build({ family = "FOREVER", class = "SHAMAN" })
check(forever_sb.load_ok, "water shield: the Forever sandbox loads the module")
eq(forever_sb.S.CLASS_STANCES.SHAMAN[408510], "water_shield",
    "water shield: the Forever bucket carries 408510")
eq(forever_sb.S.CLASS_STANCES.SHAMAN[52127], nil,
    "water shield: the Forever bucket drops the absent 52127")
forever_sb.rows = { { name = "Water Shield", spell_id = 408510 } }
forever_sb.ST.class_db.stance_icon_enabled = true
eq(forever_sb.S.evaluate(forever_sb.ST), "water_shield",
    "water shield: a Forever 408510 aura row resolves the stance")
eq(detail and detail.count, 3, "detail: the shield's remaining charges ride the count")
ST.player_class = "ROGUE"
base.rows = { { name = "Stealth", spell_id = 1784 } }
eq(S.evaluate(ST), "stealth", "state: rogue stealth resolves")
ST.player_class = "DRUID"
base.rows = { { name = "Dire Bear Form", spell_id = 9634 } }
eq(S.evaluate(ST), "dire_bear_form", "state: druid form resolves")
ST.player_class = "PALADIN"
base.rows = { { name = "Seal of Command", spell_id = 20375 } }
eq(S.evaluate(ST), "seal_of_command", "state: paladin seal resolves")
ST.player_class = saved_class

-- The detail table is reused (the contract): two matches hand back the same table.
base.rows = { { name = "Battle Stance", spell_id = 2457 } }
local _, detail_a = S.evaluate(ST)
base.rows = { { name = "Berserker Stance", spell_id = 2458 } }
local _, detail_b = S.evaluate(ST)
check(detail_a == detail_b, "detail: the same re-used table is handed out (documented contract)")
eq(detail_b and detail_b.key, "berserker_stance", "detail: the re-used table carries the newest match")

-- A scan longer than the limit with no match still answers false once rows were readable.
local many_rows = {}
for index = 1, S.SCAN_LIMIT do
    many_rows[index] = { name = "Raid Buff " .. index, spell_id = 100000 + index }
end
base.rows = many_rows
eq(S.evaluate(ST), false, "state: a capped scan of readable rows answers false")
base.rows = {}

--=========================================================================================
-- 3. The eleven-value unpack and the secret ordering
--=========================================================================================
-- A reader that returns exactly ten values (no eleventh flag) must not shift spell_id.
base.st.api.UnitAuraRaw = function(_, index, _filter)
    base.reads = base.reads + 1
    if index == 1 then
        return "Battle Stance", "icon", nil, nil, nil, nil, nil, nil, nil, 2457
    end
    return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
end
base.rows = {}
eq(S.evaluate(ST), "battle_stance",
    "unpack: a ten-value reader keeps spell_id in the tenth slot (no shift)")
-- An eleven-value reader with an explicit restricted flag works.
base.st.api.UnitAuraRaw = function(_, index, _filter)
    base.reads = base.reads + 1
    if index == 1 then
        return "Battle Stance", "icon", nil, nil, nil, nil, nil, nil, nil, 2457, false
    end
    return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
end
eq(S.evaluate(ST), "battle_stance", "unpack: an eleven-value reader works identically")
-- The documented reader shape again (rows), for the remaining sections.
local function restore_reader(sb)
    sb.st.api.UnitAuraRaw = function(_, index, _filter)
        sb.reads = sb.reads + 1
        local row = sb.rows[index]
        if row == nil then
            return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
        end
        return row.name, row.icon, row.count, row.dispel, row.duration, row.expiration,
            row.source, row.stealable, row.nameplate, row.spell_id, row.restricted
    end
end
restore_reader(base)

-- A restricted row (all ten values nil, flag set) is opaque, not absent: the scan
-- continues and the stance below it is found. This is the "restricted row above" pin.
base.rows = {
    { restricted = true },
    { name = "Battle Stance", spell_id = 2457 },
}
eq(S.evaluate(ST), "battle_stance",
    "restricted: a restricted row above the stance does not truncate the scan")
-- A second restricted row between readable rows too.
base.rows = {
    { name = "Arcane Intellect", spell_id = 1459 },
    { restricted = true },
    { name = "Battle Stance", spell_id = 2457 },
}
eq(S.evaluate(ST), "battle_stance",
    "restricted: the scan walks past a mid-list restricted row as well")

-- Every row restricted and unidentifiable: nil (cannot answer), not false (not "no stance").
base.rows = { { restricted = true } }
eq(S.evaluate(ST), nil,
    "restricted: all-restricted unidentifiable rows answer nil (cannot answer)")
local restricted_rows = {}
for index = 1, S.SCAN_LIMIT do
    restricted_rows[index] = { restricted = true }
end
base.rows = restricted_rows
eq(S.evaluate(ST), nil,
    "restricted: a capped scan of restricted-only rows answers nil")

-- A secret name and id on a row never throw, never match by that field, and the scan
-- still ends at the absent row with nil (no readable identity at all).
base.rows = { { name = SECRET_NAME, spell_id = SECRET_ID, restricted = true } }
local ok_secret, secret_state = pcall(S.evaluate, ST)
check(ok_secret, "secret: a secret name/id never throws (" .. tostring(secret_state) .. ")")
eq(secret_state, nil, "secret: an unreadable restricted row answers nil (cannot answer)")

-- A readable id on the same row still matches, even with a secret name.
base.rows = { { name = SECRET_NAME, spell_id = 2457, restricted = true } }
state, detail = S.evaluate(ST)
eq(state, "battle_stance", "secret: a readable id matches despite the secret name")
eq(detail and detail.spell_id, 2457, "secret: the readable id is the detail identity")

-- A readable name on the same row still matches, even with a secret id.
base.rows = { { name = "Battle Stance", spell_id = SECRET_ID, restricted = true } }
state, detail = S.evaluate(ST)
eq(state, "battle_stance", "secret: a readable name matches despite the secret id")
eq(detail and detail.spell_id, 2457, "secret: the secret id is never used as a table key")

-- A secret stack count never reaches the detail.
base.rows = { { name = "Lightning Shield", spell_id = 325, count = SECRET_COUNT,
    restricted = true } }
ST.player_class = "SHAMAN"
state, detail = S.evaluate(ST)
eq(state, "lightning_shield", "secret: a row with a secret count still matches by id")
eq(detail and detail.count, nil, "secret: a secret count is never copied into the detail")
ST.player_class = saved_class

-- The table-key proof: a stance map whose __index raises when a secret is used as a key.
-- A correct implementation never indexes a secret, so this walk is silent; an
-- implementation that drops the is_secret guard raises here (the mutation-proof target).
local real_warrior_map = S.CLASS_STANCES.WARRIOR
local protected_map = setmetatable({}, {
    __index = function(_, key)
        if is_secret_value(key) then
            error("secret value used as a table key", 0)
        end
        return real_warrior_map[key]
    end,
})
for spell_id, key in pairs(real_warrior_map) do
    protected_map[spell_id] = key
end
S.CLASS_STANCES.WARRIOR = protected_map
base.rows = {
    { name = SECRET_NAME, spell_id = SECRET_ID, restricted = true },
    { name = "Battle Stance", spell_id = 2457 },
}
local ok_map, map_state = pcall(S.evaluate, ST)
check(ok_map, "secret: no secret is ever used as a stance-map key")
eq(map_state, "battle_stance", "secret: the readable row below still matches")
S.CLASS_STANCES.WARRIOR = real_warrior_map
base.rows = {}

--=========================================================================================
-- 4. Lazy spell data: a cold id never paints a placeholder, and retries once per update
--=========================================================================================
local cold = build({})
cold.rows = { { name = "Berserker Stance", spell_id = 2458 } }
cold.spell_data[2458] = nil -- the client cannot answer this id yet
check(cold.S.init(cold.ST), "cold: the icon frame is created")
local cold_state = cold.S.update(cold.ST)
eq(cold_state, "berserker_stance", "cold: the state is still reported from the id table")
eq(icon_frame(cold).shown, false,
    "cold: a texture-less match is not painted as a placeholder")
-- The client answers on the next update: exactly one retry per update, then it paints.
cold.spell_data[2458] = { name = "Berserker Stance", icon = "Interface\\Icons\\berserker_stance" }
cold.spell_reads = 0
cold.S.update(cold.ST)
eq(cold.spell_reads, 1, "cold: one unresolved id is retried ONCE per update (no GetSpellInfo loop)")
eq(icon_frame(cold).shown, true, "cold: the icon paints as soon as the texture resolves")
eq(icon_frame(cold).tex.texture, "Interface\\Icons\\berserker_stance",
    "cold: the resolved texture is applied")

--=========================================================================================
-- 5. init: one UIParent frame, no hunter frame, refusals
--=========================================================================================
local fresh = build({})
eq(fresh.S.ready, false, "init: starts not ready")
eq(fresh.S.frame, nil, "init: starts without a frame")
local before_frames = #fresh.created
eq(fresh.S.init(fresh.ST), true, "init: returns true with a frame environment")
eq(#fresh.created - before_frames, 2,
    "init: creates the icon frame AND the separate never-hidden driver frame")
local icon = icon_frame(fresh)
local driver = frame_named(fresh, "SwedgeTimerStanceIconDriver")
check(icon ~= nil, "init: the icon frame is named SwedgeTimerStanceIcon")
check(driver ~= nil, "init: the driver frame is named SwedgeTimerStanceIconDriver")
eq(icon and icon.parent, fresh.env.UIParent, "init: the icon is parented to UIParent (never a swing bar)")
eq(driver and driver.parent, fresh.env.UIParent, "init: the driver is parented to UIParent")
eq(icon and icon.width, 20, "init: 20 px wide")
eq(icon and icon.height, 20, "init: 20 px tall")
eq(icon and icon.mouse_enabled, false, "init: the icon never takes the mouse")
eq(icon and #icon.textures, 2, "init: a texture plus the 1 px border")
local border = icon and icon.textures[2]
check(border ~= nil and border.sub_layer == -1,
    "init: the border is the overlay underlay (same visual language as the hunter icon)")
check(border ~= nil and border.color and border.color[4] == 0.65,
    "init: the border is translucent black (the hunter aspect icon's border)")
eq(icon and icon.tex.texcoord and icon.tex.texcoord[1], 0.07,
    "init: the icon texture trims the standard 7% edge")
eq(icon and icon.shown, false, "init: the icon is hidden until the first state string")
eq(fresh.S.ready, true, "init: ready after a successful creation")
-- The driver must NEVER hide: OnUpdate does not run on a hidden frame, so its
-- show/hide would silently kill the failsafe (the hidden-icon defect this design fixes).
eq(driver and driver.shown, true, "init: the driver is shown")
local frames_after_init = #fresh.created
eq(fresh.S.init(fresh.ST), true, "init: idempotent second call returns true")
eq(#fresh.created, frames_after_init, "init: a second call creates nothing")

-- The driver scripts and the core event set are registered.
check(type(driver and driver.scripts.OnEvent) == "function",
    "driver: the OnEvent handler is installed")
check(type(driver and driver.scripts.OnUpdate) == "function",
    "driver: the OnUpdate failsafe is installed")
check(driver and driver.events.UNIT_AURA == true, "driver: UNIT_AURA is registered")
check(driver and driver.events.UPDATE_SHAPESHIFT_FORM == true,
    "driver: UPDATE_SHAPESHIFT_FORM is registered")
check(driver and driver.events.PLAYER_ENTERING_WORLD == true,
    "driver: PLAYER_ENTERING_WORLD is registered")
check(driver and driver.events.PLAYER_TALENT_UPDATE == true,
    "driver: PLAYER_TALENT_UPDATE is registered when the probe accepts it")
check(driver and driver.events.SPELLS_CHANGED == true,
    "driver: SPELLS_CHANGED is registered when the probe accepts it")

-- Hunter: no list, no frame, nil state (the hunter keeps its own aspect icon).
local hunter = build({ class = "HUNTER" })
local hunter_before = #hunter.created
eq(hunter.S.init(hunter.ST), false, "init: HUNTER refuses creation (never a second hunter icon)")
eq(#hunter.created, hunter_before, "init: HUNTER creates no frame at all")
eq(hunter.S.frame, nil, "init: HUNTER has no frame")
eq(hunter.S.evaluate(hunter.ST), nil, "state: HUNTER answers nil (hunter_ui owns its aspect icon)")
hunter.rows = { { name = "Aspect of the Hawk", spell_id = 13165 } }
eq(hunter.S.evaluate(hunter.ST), nil, "state: a hunter aspect row never matches this module")

-- No CreateFrame / no UIParent: refused, marked inert, never a throw.
local bare = build({})
bare.env.CreateFrame = nil
eq(bare.S.init(bare.ST), false, "init: without CreateFrame it refuses")
eq(bare.S.inert, true, "init: the refusal is recorded (inert)")
eq(bare.S.frame, nil, "init: no frame exists without CreateFrame")
local no_parent = build({})
no_parent.env.UIParent = nil
eq(no_parent.S.init(no_parent.ST), false, "init: without UIParent it refuses")
eq(no_parent.S.frame, nil, "init: no frame exists without UIParent")
eq(no_parent.S.evaluate(no_parent.ST) ~= nil, true,
    "state: evaluate still answers without a client frame environment")

--=========================================================================================
-- 6. Placement: the primary anchor, in AND out of combat
--=========================================================================================
fresh.rows = { { name = "Battle Stance", spell_id = 2457 } }
eq(fresh.S.update(fresh.ST), "battle_stance", "placement: the match paints")
eq(icon.shown, true, "placement: the icon is visible")
local point, relative, relative_point, x, y = last_point(icon)
eq(point, "RIGHT", "placement: the icon's RIGHT edge anchors the frame")
eq(relative, fresh.mh_anchor, "placement: to the primary hand's anchor frame")
eq(relative_point, "LEFT", "placement: at the anchor's LEFT edge")
eq(x, -2, "placement: 2 px left of the bar (the hunter aspect icon's gap)")
eq(y, 0, "placement: vertically centred")
-- The point is re-made only when the anchor IDENTITY changes.
local point_calls = icon.point_calls
fresh.S.update(fresh.ST)
eq(icon.point_calls, point_calls, "placement: an unchanged anchor is not re-pointed")
-- The icon survives both swing bars hiding: it is anchored to the never-hidden anchor
-- frame, so the out-of-combat path is not gated by bar visibility.
fresh.mh_bar:Hide()
fresh.ranged_bar:Hide()
eq(fresh.S.update(fresh.ST), "battle_stance", "outside combat: both swing bar frames hidden...")
eq(icon.shown, true, "...the icon is still shown (it is NOT a swing-bar child)")
-- The primary anchor falls back to the ranged hand...
fresh.ST.mainhand = nil
fresh.S.update(fresh.ST)
local _, fallback_relative, fallback_point = last_point(icon)
eq(fallback_relative, fresh.ranged_anchor,
    "placement: with no mainhand the ranged anchor is the primary hand")
eq(fallback_point, "LEFT", "placement: the ranged fallback uses the same relative point")
-- ...and with NO anchor at all the icon hides instead of guessing a screen corner (the
-- operator asked for the LEFT side of the bars, not the middle of the screen edge).
fresh.ST.ranged = nil
local no_anchor_state = fresh.S.update(fresh.ST)
eq(no_anchor_state, nil, "placement: with no anchor frame the update cannot render (nil)")
eq(icon.shown, false, "placement: no anchor frame hides the icon (no guessed position)")
eq(#icon.points, 0, "placement: no anchor frame sets no point at all")
-- The anchor appears (the swing bars finish building): the next refresh places the icon
-- RIGHT of the primary anchor's LEFT edge and shows it.
fresh.ST.mainhand = { anchor_frame = fresh.mh_anchor }
fresh.ST.ranged = { anchor_frame = fresh.ranged_anchor }
eq(fresh.S.update(fresh.ST), "battle_stance", "placement: the anchor appearing renders the state")
eq(icon.shown, true, "placement: the icon shows again once the anchor exists")
point, relative, relative_point, x, y = last_point(icon)
eq(point, "RIGHT", "placement: the restored point is RIGHT")
eq(relative, fresh.mh_anchor, "placement: on the primary anchor frame")
eq(relative_point, "LEFT", "placement: at the anchor's LEFT edge")
eq(x, -2, "placement: with the -2 px gap")
eq(y, 0, "placement: vertically centred")

-- Strata / level follow the bars, out of combat only.
eq(icon.strata, "MEDIUM", "placement: the shipped strata default is MEDIUM")
eq(icon.frame_level, 11, "placement: the level defaults to the anchor's level + 1")
fresh.ST.profile_db.frame_strata = "HIGH"
fresh.ST.profile_db.draw_level = 17
fresh.S.update(fresh.ST)
eq(icon.strata, "HIGH", "placement: the profile strata is applied out of combat")
eq(icon.frame_level, 18, "placement: the profile draw_level + 1 is applied out of combat")
-- In combat: no strata/level change, but the icon still shows the state.
fresh.in_combat = true
fresh.ST.profile_db.frame_strata = "LOW"
fresh.ST.profile_db.draw_level = 3
eq(fresh.S.update(fresh.ST), "battle_stance", "combat: the state still paints in combat")
eq(icon.strata, "HIGH", "combat: no strata change in combat")
eq(icon.frame_level, 18, "combat: no frame-level change in combat")
fresh.in_combat = false
fresh.ST.profile_db.frame_strata = "MEDIUM"
fresh.ST.profile_db.draw_level = nil
fresh.S.update(fresh.ST)
eq(icon.frame_level, 11, "placement: dropping draw_level falls back to the anchor's level + 1")

--=========================================================================================
-- 7. Paint / hide / the nil-safe toggle
--=========================================================================================
eq(fresh.S.update(fresh.ST), "battle_stance", "paint: a match shows")
    eq(fresh.S.last_state, "battle_stance", "P2 stance publish: a match stores last_state")
    eq(fresh.S.last_count, nil, "P2 stance publish: a count-less match stores no last_count")
eq(icon.tex.texture, "Interface\\Icons\\battle_stance", "paint: the matched icon texture is applied")
fresh.rows = {}
eq(fresh.S.update(fresh.ST), false, "paint: false (scan complete, no stance) hides")
eq(fresh.S.last_state, "none", "P2 stance publish: a false scan stores none (distinct from unknown)")
eq(icon.shown, false, "paint: the false state hides the icon")
fresh.rows = { { restricted = true } }
eq(fresh.S.update(fresh.ST), nil, "paint: nil (cannot answer) hides")
eq(fresh.S.last_state, "unknown", "P2 stance publish: a nil scan stores unknown, never none")
eq(icon.shown, false, "paint: the nil state hides the icon (no placeholder face)")
fresh.rows = { { name = "Battle Stance", spell_id = 2457 } }
-- The explicit false toggle hides and skips the scan entirely.
fresh.ST.class_db.stance_icon_enabled = false
local _, reads_off = update(fresh)
eq(reads_off, 0, "toggle: an explicit false skips the aura scan")
eq(fresh.S.last_state, "off", "P2 stance publish: the explicit false toggle stores off")
eq(icon.shown, false, "toggle: an explicit false hides the icon")
-- nil reads ON (nil-safe: only an explicit false hides).
fresh.ST.class_db.stance_icon_enabled = nil
local state_nil_toggle, reads_on = update(fresh)
eq(state_nil_toggle, "battle_stance", "toggle: nil reads ON")
eq(reads_on > 0, true, "toggle: nil runs the scan")
eq(icon.shown, true, "toggle: nil shows the icon")
-- Explicit true reads ON.
fresh.ST.class_db.stance_icon_enabled = true
eq(fresh.S.update(fresh.ST), "battle_stance", "toggle: an explicit true reads ON")
eq(icon.shown, true, "toggle: an explicit true shows the icon")

--=========================================================================================
-- 8. Driver: throttled events, the failsafe, gated registrations
--=========================================================================================
-- A non-player UNIT_AURA is ignored.
fresh.rows = { { name = "Battle Stance", spell_id = 2457 } }
fresh.clock = 1000
local function driver_frame(sb)
    return frame_named(sb, "SwedgeTimerStanceIconDriver")
end

local function fire(sb, event, unit)
    local driver_ref = driver_frame(sb)
    local on_event = driver_ref and driver_ref.scripts.OnEvent
    if on_event then
        on_event(driver_ref, event, unit)
    end
end

-- The client's own rule this suite models: OnUpdate does NOT run on a hidden frame. A
-- tick helper that honours it is what makes the hidden-icon failsafe pin bite.
local function client_tick(sb, elapsed)
    local driver_ref = driver_frame(sb)
    if driver_ref == nil or driver_ref.shown ~= true
        or type(driver_ref.scripts.OnUpdate) ~= "function" then
        return false
    end
    driver_ref.scripts.OnUpdate(driver_ref, elapsed)
    return true
end
fresh.S.next_scan_at = nil
fresh.reads = 0
fire(fresh, "UNIT_AURA", "target")
eq(fresh.reads, 0, "driver: UNIT_AURA for another unit is ignored")
fire(fresh, "UNIT_AURA", "player")
eq(fresh.reads > 0, true, "driver: UNIT_AURA for the player scans")
eq(fresh.S.last_tick_at, fresh.clock, "P2 drv stamp: request stamps last_tick_at beside next_scan_at")
local reads_after_first = fresh.reads
fire(fresh, "UNIT_AURA", "player")
eq(fresh.reads, reads_after_first, "driver: a second event inside 0.15 s is throttled")
fresh.clock = fresh.clock + 0.10
fire(fresh, "UNIT_AURA", "player")
eq(fresh.reads, reads_after_first, "driver: the throttle still holds at 0.10 s")
fresh.clock = fresh.clock + 0.10
fire(fresh, "UNIT_AURA", "player")
eq(fresh.reads > reads_after_first, true, "driver: the scan runs again past 0.15 s")
-- The other refresh events drive the same throttled entry.
fresh.clock = fresh.clock + 1
fresh.reads = 0
fire(fresh, "UPDATE_SHAPESHIFT_FORM")
eq(fresh.reads > 0, true, "driver: UPDATE_SHAPESHIFT_FORM refreshes")
fresh.clock = fresh.clock + 1
fresh.reads = 0
fire(fresh, "PLAYER_TALENT_UPDATE")
eq(fresh.reads > 0, true, "driver: PLAYER_TALENT_UPDATE refreshes")
fresh.clock = fresh.clock + 1
fresh.reads = 0
fire(fresh, "PLAYER_ENTERING_WORLD")
eq(fresh.reads > 0, true, "driver: PLAYER_ENTERING_WORLD refreshes")
-- The 1.0 s failsafe: a lost event cannot freeze the icon.
fresh.clock = fresh.clock + 5
fresh.reads = 0
eq(client_tick(fresh, 0.5), true, "driver: the never-hidden driver ticks")
eq(fresh.reads, 0, "driver: the failsafe does not fire early")
client_tick(fresh, 0.6)
eq(fresh.reads > 0, true, "driver: the 1.0 s failsafe forces a refresh")
-- THE HIDDEN-ICON PIN (the Lead's review): the icon frame hides with no stance, and the
-- failsafe lives on the separate never-hidden driver, so it keeps running while the icon
-- is hidden. Client facts this pins: OnUpdate does not run on a hidden frame, and on TBC
-- UNIT_AURA is unreliable - so a stance gained with no event must still re-show the icon.
fresh.rows = {}
update(fresh)
eq(icon.shown, false, "hidden icon: no stance keeps the icon hidden")
eq(driver_frame(fresh).shown, true, "hidden icon: the driver is still shown")
fresh.rows = { { name = "Battle Stance", spell_id = 2457 } }
fresh.clock = fresh.clock + 5
fresh.reads = 0
client_tick(fresh, 1.2)
eq(fresh.reads > 0, true, "hidden icon: the failsafe still scans while the icon is hidden")
eq(icon.shown, true, "hidden icon: a stance found by the failsafe shows the icon with NO event")

-- A probe that rejects the optional events keeps the core trio only (fresh client).
local gated = build({})
gated.env.C_EventUtils = { IsEventValid = function(event)
    return event ~= "SPELLS_CHANGED"
end }
eq(gated.S.init(gated.ST), true, "driver: the gated client still initialises")
local gated_driver = driver_frame(gated)
check(gated_driver.events.UNIT_AURA == true, "driver: the core events are unconditional")
check(gated_driver.events.UPDATE_SHAPESHIFT_FORM == true,
    "driver: UPDATE_SHAPESHIFT_FORM is unconditional")
check(gated_driver.events.PLAYER_ENTERING_WORLD == true,
    "driver: PLAYER_ENTERING_WORLD is unconditional")
check(gated_driver.events.PLAYER_TALENT_UPDATE == true,
    "driver: PLAYER_TALENT_UPDATE is kept when the probe accepts it")
eq(gated_driver.events.SPELLS_CHANGED, nil,
    "driver: a rejected optional event is not registered")
-- A THROWING probe registers neither optional event but never breaks init.
local throwing = build({})
throwing.env.C_EventUtils = { IsEventValid = function() error("invalid probe") end }
eq(throwing.S.init(throwing.ST), true, "driver: a throwing event probe never breaks init")
local throwing_driver = driver_frame(throwing)
eq(throwing_driver.events.SPELLS_CHANGED, nil,
    "driver: a throwing probe registers no optional event")
check(throwing_driver.events.UNIT_AURA == true,
    "driver: the core events survive a throwing probe")
-- A probe-less classic client registers the optional events too.
local classic_events = build({})
classic_events.env.C_EventUtils = nil
eq(classic_events.S.init(classic_events.ST), true, "driver: a class with no probe initialises")
check(driver_frame(classic_events).events.PLAYER_TALENT_UPDATE == true,
    "driver: a probe-less classic client keeps PLAYER_TALENT_UPDATE")
check(driver_frame(classic_events).events.SPELLS_CHANGED == true,
    "driver: a probe-less classic client keeps SPELLS_CHANGED")

--=========================================================================================
-- 9. The shared guard: one throwing tick is isolated, counted and quarantined
--=========================================================================================
local guarded = build({})
guarded.rows = { { name = "Battle Stance", spell_id = 2457 } }
eq(guarded.S.init(guarded.ST), true, "guard: the sandbox initialises")
local real_update = guarded.S.update
guarded.S.update = function() error("stance boom") end
eq(update_guarded(guarded), nil, "guard: a throwing update answers nil, not a crash")
local errors = guarded.ST.bar_hook_errors
check(type(errors) == "table" and errors.count == 1, "guard: the throw is counted once")
check(guarded.printed[#guarded.printed] ~= nil
    and tostring(guarded.printed[#guarded.printed]):find("Stance icon", 1, true) ~= nil,
    "guard: the first throw is announced once with the module label")
eq(update_guarded(guarded), nil, "guard: a second throw is isolated too")
eq(guarded.ST.bar_hook_errors.count, 2, "guard: the second throw is counted")
local printed_after_two = #guarded.printed
eq(update_guarded(guarded), nil, "guard: further throws are isolated")
eq(#guarded.printed, printed_after_two, "guard: only the FIRST throw of the site prints")
for _ = 1, 22 do
    update_guarded(guarded)
end
eq(guarded.ST.bar_hook_errors.count, 25, "guard: 25 throws reached")
check(guarded.printed[#guarded.printed] ~= nil
    and tostring(guarded.printed[#guarded.printed]):find("quarantined", 1, true) ~= nil,
    "guard: the quarantine is announced, never silent")
guarded.S.update = real_update
local count_before_quarantine = guarded.ST.bar_hook_errors.count
update_guarded(guarded)
eq(guarded.ST.bar_hook_errors.count, count_before_quarantine,
    "guard: a quarantined site is not called again")

--=========================================================================================
-- 10. In-combat creation is refused, and retried out of combat
--=========================================================================================
local combat = build({ in_combat = true })
local combat_before = #combat.created
eq(combat.S.init(combat.ST), false, "combat: creation is refused under InCombatLockdown")
eq(combat.S.frame, nil, "combat: no frame exists after the refusal")
eq(#combat.created, combat_before, "combat: nothing was created under lockdown")
eq(combat.S.ready, false, "combat: the refusal does not mark the module ready")
combat.rows = { { name = "Battle Stance", spell_id = 2457 } }
eq(combat.S.update(combat.ST), nil, "combat: an update without a frame answers nil")
-- Out of combat the retry creates it (main.lua's world-entry retry calls this seam).
combat.in_combat = false
eq(combat.S.init(combat.ST), true, "combat: the retry out of combat creates the frame")
eq(#combat.created - combat_before, 2,
    "combat: the retry creates the icon frame plus the separate driver frame")
eq(combat.S.ready, true, "combat: the retry marks the module ready")
eq(combat.S.update(combat.ST), "battle_stance", "combat: the retried icon paints")

--=========================================================================================
-- 12. Shield charge count paint (2.2.8, bench/audit228_reminders §4 S-gap,
-- bench/buildout228_flasks_2026-12-13.md): detail.count was captured but
-- never painted. Now a readable shield count (>= 1) paints as bottom-right
-- text on the icon; secret/absent/zero paints nothing (never a fake 0, never
-- a stale count) and the stance state/identity paint is unchanged. Earth
-- Shield is not stance-tracked (friendly-target aura) and paints nothing.
--=========================================================================================
do
    local sb = build({ class = "SHAMAN" })
    check(sb.S.init(sb.ST), "count paint: the shaman sandbox initialises")
    local sicon = icon_frame(sb)
    eq(sicon and #sicon.fontstrings, 1, "count paint: exactly one count fontstring is created at init")
    local ct = sicon and sicon.count_text
    check(ct ~= nil, "count paint: frame.count_text exists")
    eq(ct.shown, false, "count paint: the count text starts hidden (no fake count)")
    eq(ct.text, "", "count paint: the count text starts empty")
    eq(sb.S.COUNT_FONT_SIZE, 11, "count paint: the count font size constant is 11")
    check(ct.font ~= nil and ct.font[2] == 11 and ct.font[3] == "OUTLINE",
        "count paint: the font is set (size + outline) before any text")
    eq(ct.last_point.point, "BOTTOMRIGHT", "count paint: the text anchors bottom-right (application-count convention)")

    -- Readable Lightning Shield charges paint; a change repaints.
    sb.rows = { { name = "Lightning Shield", spell_id = 325, count = 3 } }
    eq(sb.S.update(sb.ST), "lightning_shield", "count paint: lightning shield resolves")
eq(sb.S.last_count, 3, "P2 stance publish: readable charges store last_count")
    eq(sicon.shown, true, "count paint: the icon shows")
    eq(ct.text, "3", "count paint: 3 charges paint as '3'")
    eq(ct.shown, true, "count paint: the count text shows with a readable count")
    sb.rows = { { name = "Lightning Shield", spell_id = 325, count = 1 } }
    sb.S.update(sb.ST)
    eq(ct.text, "1", "count paint: a charge spent repaints to '1'")

    -- Secret count: clears (never stale, never a fake 0); identity still shows.
    sb.rows = { { name = "Lightning Shield", spell_id = 325, count = SECRET_COUNT, restricted = true } }
    eq(sb.S.update(sb.ST), "lightning_shield", "count paint: a secret-count shield still resolves by id")
eq(sb.S.last_count, nil, "P2 stance publish: a secret count stores no last_count (never stale, never fake 0)")
    eq(ct.text, "", "count paint: a secret count paints nothing (no fake 0)")
    eq(ct.shown, false, "count paint: a secret count hides the text")
    eq(sicon.shown, true, "count paint: the icon identity still shows with a secret count")

    -- Absent count and zero count: nothing paints, state unchanged.
    sb.rows = { { name = "Lightning Shield", spell_id = 325 } }
    eq(sb.S.update(sb.ST), "lightning_shield", "count paint: a count-less shield row still resolves")
    eq(ct.text, "", "count paint: an absent count paints nothing")
    eq(ct.shown, false, "count paint: an absent count hides the text")
    sb.rows = { { name = "Lightning Shield", spell_id = 325, count = 0 } }
    eq(sb.S.update(sb.ST), "lightning_shield", "count paint: a zero-count row keeps the stance state")
    eq(ct.text, "", "count paint: zero never paints as '0'")

    -- Water Shield, classic bucket (52127).
    sb.rows = { { name = "Water Shield", spell_id = 52127, count = 2 } }
    eq(sb.S.update(sb.ST), "water_shield", "count paint: classic water shield resolves")
    eq(ct.text, "2", "count paint: water shield charges paint")

    -- Zero-charge shield ABSENT: no aura row at all -> false, icon hides
    -- (the pre-existing state semantics, unchanged by the count paint).
    sb.rows = {}
    eq(sb.S.update(sb.ST), false, "count paint: an absent shield answers false (state unchanged)")
    eq(sicon.shown, false, "count paint: an absent shield hides the icon")

    -- Water Shield, Forever bucket (408510); Earth Shield stays untracked.
    local fsb = build({ family = "FOREVER", class = "SHAMAN" })
    check(fsb.S.init(fsb.ST), "count paint: the Forever shaman sandbox initialises")
    local ficon = icon_frame(fsb)
    local fct = ficon and ficon.count_text
    fsb.rows = { { name = "Water Shield", spell_id = 408510, count = 2 } }
    eq(fsb.S.update(fsb.ST), "water_shield", "count paint: Forever water shield (408510) resolves")
    eq(fct.text, "2", "count paint: Forever water shield charges paint")
    eq(fsb.S.CLASS_STANCES.SHAMAN[408514], nil, "count paint: Earth Shield (408514) is not stance-tracked")
    fsb.rows = { { name = "Earth Shield", spell_id = 408514, count = 1 } }
    eq(fsb.S.evaluate(fsb.ST), false, "count paint: an Earth Shield row alone answers false (no self stance)")

    -- A non-shield stance never paints a count, even with a stacks field.
    local wb = build({})
    check(wb.S.init(wb.ST), "count paint: the warrior sandbox initialises")
    local wicon = icon_frame(wb)
    local wct = wicon and wicon.count_text
    wb.rows = { { name = "Battle Stance", spell_id = 2457, count = 3 } }
    eq(wb.S.update(wb.ST), "battle_stance", "count paint: battle stance resolves")
    eq(wicon.shown, true, "count paint: the stance icon shows")
    eq(wct.text, "", "count paint: a non-shield stance paints no count")
    eq(wct.shown, false, "count paint: a non-shield stance hides the count text")
end

--=========================================================================================
-- 13. TOC / harness registration (the single-TOC contract)
--=========================================================================================
local toc_file = assert(io.open(ROOT .. "SwedgeTimer.toc", "r"))
local toc_text = toc_file:read("*a")
toc_file:close()
local toc_lines = {}
for line in toc_text:gmatch("[^\n]+") do
    toc_lines[#toc_lines + 1] = (line:gsub("\r$", ""))
end
local stance_line, power_line
for index, line in ipairs(toc_lines) do
    if line == "stance_icon.lua" then stance_line = index end
    if line == "power_bar.lua" then power_line = index end
end
check(stance_line ~= nil, "toc: stance_icon.lua is listed in the single SwedgeTimer.toc")
check(power_line ~= nil and stance_line ~= nil and stance_line == power_line + 1,
    "toc: stance_icon.lua loads directly after power_bar.lua")
-- The .toc is the ONLY authoritative load order in this repo (no flavour tocs).
local toc_count = 0
local pipe = io.popen('ls -1 "' .. ROOT .. '"SwedgeTimer*.toc 2>/dev/null')
if pipe then
    for _ in pipe:lines() do toc_count = toc_count + 1 end
    pipe:close()
end
eq(toc_count, 1, "toc: exactly one authoritative TOC exists (single-TOC release)")
-- The harness registry runs the suite in the same form as its neighbours.
local run_file = assert(io.open(ROOT .. "tests/run.sh", "r"))
local run_text = run_file:read("*a")
run_file:close()
check(run_text:find("lua5.1 tests/stance_icon_state.lua", 1, true) ~= nil,
    "harness: tests/run.sh registers the stance_icon_state suite")
-- toc_check pins the module by name (the explicit newest-module list), so a dropped TOC
-- line fails even if the disk-completeness sweep is somehow bypassed.
local check_file = assert(io.open(ROOT .. "tests/toc_check.lua", "r"))
local check_text = check_file:read("*a")
check_file:close()
check(check_text:find('"stance_icon.lua"', 1, true) ~= nil,
    "toc_check: stance_icon.lua is in the REQUIRED_MODULES pin")
-- The explicit newest-module pin in toc_check is checked above; the config/options
-- wiring this lane also owns is pinned here so a dropped default or an altered widget
-- cannot pass silently (the walking suites validate the tree shape, not these words).
local function literal_text(source, from, to)
    local pieces = {}
    for piece in source:sub(from, to):gmatch('"(.-)"') do
        pieces[#pieces + 1] = piece
    end
    return table.concat(pieces)
end
local presets_file = assert(io.open(ROOT .. "config_presets.lua", "r"))
local presets_text = presets_file:read("*a")
presets_file:close()
local class_defaults = presets_text:match("ST%.class_defaults%s*=%s*{(.-)\n%}") or ""
check(class_defaults ~= "", "config: the shared class_defaults block is found")
check(class_defaults:find("stance_icon_enabled = true", 1, true) ~= nil,
    "config: stance_icon_enabled ships ON in the shared class defaults")
local options_file = assert(io.open(ROOT .. "option_tables.lua", "r"))
local options_text = options_file:read("*a")
options_file:close()
local stance_widget = options_text:find("self.opts_table.args.stance_icon_enabled = {", 1, true)
check(stance_widget ~= nil, "options: the stance_icon_enabled toggle exists")
if stance_widget ~= nil then
    local widget_block = options_text:sub(stance_widget, stance_widget + 1600)
    check(widget_block:find('type = "toggle"', 1, true) ~= nil,
        "options: the stance icon widget is a toggle")
    check(widget_block:find('name = "Stance icon"', 1, true) ~= nil,
        "options: the stance icon widget is named Stance icon")
    check(widget_block:find("stance_icon_enabled ~= false", 1, true) ~= nil,
        "options: the stance icon getter is nil-safe (~= false)")
    check(widget_block:find("value and true or false", 1, true) ~= nil,
        "options: the stance icon setter stores a strict boolean")
    check(widget_block:find('ST.player_class == "HUNTER"', 1, true) ~= nil,
        "options: the stance icon toggle is hidden for HUNTER")
    check(widget_block:find("not ST:get_class_table().class_enabled", 1, true) ~= nil,
        "options: the stance icon toggle is disabled with the class master switch")
    check(widget_block:find("pcall(S.update, ST)", 1, true) ~= nil,
        "options: the setter repaints through a guarded update")
    local desc_at = widget_block:find("desc =", 1, true)
    local get_at = desc_at and widget_block:find("get =", desc_at, true) or nil
    local desc_text = (desc_at and get_at) and literal_text(widget_block, desc_at, get_at - 1) or ""
    eq(desc_text, "Show your active aspect, stance, seal, shield, form or stealth as a "
        .. "single icon to the left of the swing bars. Visible in and out of combat.",
        "options: the stance icon description is the brief's exact copy")
end
-- The power bar description states the final in/out-of-combat contract (Lead's exact
-- wording for this wave; the power bar itself is the layout lane's implementation).
local power_name = options_text:find('name = "Power bar"', 1, true)
local power_desc = power_name and options_text:find("desc =", power_name, true)
local power_get = power_desc and options_text:find("get =", power_desc, true)
local power_text = (power_desc and power_get) and literal_text(options_text, power_desc,
    power_get - 1) or ""
eq(power_text, "Show your primary resource under the bottom-most enabled melee bar: mana, "
    .. "rage, energy or focus as the client reports it. Visible in and out of combat; it "
    .. "hides only when the class has no enabled melee bar or the client cannot answer the "
    .. "power read.",
    "options: the power bar description carries the wave's final wording")

--=========================================================================================
-- Summary
--=========================================================================================
if failures == 0 then
    print("PASS  stance_icon_state.lua (" .. tostring(checks) .. " checks)")
    os.exit(0)
end
print("FAIL  stance_icon_state.lua: " .. tostring(failures) .. " of " .. tostring(checks)
    .. " checks failed")
os.exit(1)
