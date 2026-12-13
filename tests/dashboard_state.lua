-- tests/dashboard_state.lua: offline tests for the standalone SwedgeTimer Dashboard (/st)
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

local function make_widget(kind, name, parent)
    local w = {
        kind = kind,
        name = name,
        parent = parent,
        shown = true,
        points = {},
        scripts = {},
        children = {},
        value = 0,
    }
    function w:SetSize(width, height) self.w = width; self.h = height end
    function w:SetWidth(width) self.w = width end
    function w:SetHeight(height) self.h = height end
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:SetAllPoints() end
    function w:SetFrameStrata(s) self.strata = s end
    function w:SetMovable(v) self.movable = v end
    function w:EnableMouse(v) self.mouse = v end
    function w:SetClampedToScreen(v) self.clamped = v end
    function w:RegisterForDrag() end
    function w:SetOrientation(o) self.orient = o end
    function w:SetMinMaxValues(lo, hi) self.min_v = lo; self.max_v = hi end
    function w:SetValueStep(s) self.step_v = s end
    function w:SetObeyStepOnDrag(v) self.obey = v end
    function w:SetValue(v)
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
    function w:SetThumbTexture(t) self.thumb = t end
    function w:SetScript(ev, fn) self.scripts[ev] = fn end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown == true end
    function w:SetTexture(t) self.tex = t end
    function w:SetColorTexture(r, g, b, a) self.color = { r, g, b, a } end
    function w:SetVertexColor(r, g, b, a) self.vcolor = { r, g, b, a } end
    function w:SetText(t) self.text = t end
    function w:SetJustifyH(j) self.jh = j end
    function w:SetJustifyV(j) self.jv = j end
    function w:CreateTexture()
        local t = make_widget("Texture", nil, self)
        self.children[#self.children + 1] = t
        return t
    end
    function w:CreateFontString()
        local f = make_widget("FontString", nil, self)
        self.children[#self.children + 1] = f
        return f
    end
    return w
end

local created_frames = 0
local acd_opened = nil
local design_toggled = 0
local practice_toggled = 0
local hud_applied = 0
local bar_vis_calls = 0
local bar_size_calls = 0
local tooltip_shown = 0
local tooltip_hidden = 0
local tooltip_title = nil
local cpf_info = nil

local env = {}
for k, v in pairs(_G) do env[k] = v end
env._G = env
env.UIParent = make_widget("Frame", "UIParent")
env.UISpecialFrames = {}
env.GameTooltip = {
    SetOwner = function() end,
    ClearLines = function() end,
    SetText = function(_, t) tooltip_title = t end,
    AddLine = function() end,
    Show = function() tooltip_shown = tooltip_shown + 1 end,
    Hide = function() tooltip_hidden = tooltip_hidden + 1 end,
}
env.ColorPickerFrame = {
    SetupColorPickerAndShow = function(_, info) cpf_info = info end,
    GetColorRGB = function() return 0.5, 0.25, 0.75 end,
    GetColorAlpha = function() return 0.9 end,
}
env.CreateFrame = function(kind, name, parent)
    created_frames = created_frames + 1
    local w = make_widget(kind, name, parent)
    if type(parent) == "table" and type(parent.children) == "table" then
        parent.children[#parent.children + 1] = w
    end
    return w
end
env.LibStub = function(major)
    if major == "AceConfigDialog-3.0" then
        return { Open = function(_, n) acd_opened = n end }
    end
    return nil
end

local class_db = {
    timers_locked = false,
    power_bar_enabled = true,
    power_bar_height = 14,
    stance_icon_enabled = true,
    hunter_melee_stack = true,
    hud_enabled = true,
    hud_icon_size = 36,
    class_tools_hud_enabled = true,
    utility_hud_enabled = true,
    utility_hud_icon_size = 28,
    utility_hud_cols = 6,
    aura_icons_enabled = true,
    aura_icons_size = 25,
    aura_icons_spacing = 2,
    mainhand = { enabled = true, bar_width = 275, bar_height = 20, spark_width = 2, bar_color_default = { 171, 212, 115, 1 }, background_color = { 0, 0, 0, 1 }, border_color = { 40, 40, 40, 1 }, spark_color = { 255, 255, 255, 1 }, deadzone_bar_color = { 141, 59, 81, 0.8 } },
    offhand = { enabled = true, bar_width = 275, bar_height = 14, spark_width = 2 },
    ranged = { enabled = true, bar_width = 275, bar_height = 20, spark_width = 2, bar_color_default = { 171, 212, 115, 1 }, background_color = { 0, 0, 0, 1 }, border_color = { 40, 40, 40, 1 }, spark_color = { 255, 255, 255, 1 }, deadzone_bar_color = { 141, 59, 81, 0.8 } },
}

local ST = {
    addon_version = "2.2.7",
    player_class = "HUNTER",
    swing_engine = "forever-source",
    theme_presets = {
        midnight = {
            bar_texture_key = "Wglass",
            background_color = { 15, 18, 25, 0.90 },
            border_color = { 45, 55, 72, 1.0 },
            spark_color = { 255, 255, 255, 1.0 },
        },
    },
    HUNTER = {
        HUD_TEMPLATES_FOREVER = {
            core = {
                slots = { aimed = true, sniper = true },
                hud_icon_size = 36,
            },
        },
        -- Classic slot list: on this FOREVER fixture it must NOT render (the
        -- forever_guide list below wins); pins the 2026-12-12 source fix.
        HUD_SLOTS = {
            { key = "aimed", title = "Aimed Shot (classic)", kind = "spell", spell = 19434 },
            { key = "arcane", title = "Arcane Shot (classic)", kind = "spell", spell = 3044 },
        },
    },
    get_class_table = function() return class_db end,
    get_hand_table = function(_, hand) return class_db[hand] end,
    set_bar_visibilities = function() bar_vis_calls = bar_vis_calls + 1 end,
    configure_bar_size_and_positions = function() bar_size_calls = bar_size_calls + 1 end,
    set_bar_color = function() end,
    lock_frames = function() end,
    unlock_frames = function() end,
    build_runtime_diag_lines = function() return { "forever_diag=ok" } end,
}

local st = {
    family = "FOREVER",
    designmode = { toggle = function() design_toggled = design_toggled + 1 end },
    practice_ui = { toggle = function() practice_toggled = practice_toggled + 1 end },
    hud = { apply_settings = function() hud_applied = hud_applied + 1 end },
    class_tools_hud = {
        apply_settings = function() hud_applied = hud_applied + 1 end,
        get_slots = function()
            return {
                { key = "immolation_trap", title = "Immolation Trap", kind = "spell", spell = 13795 },
                { key = "explosive_trap", title = "Explosive Trap", kind = "spell", spell = 13813 },
            }
        end,
    },
    utility_hud = {
        apply_settings = function() hud_applied = hud_applied + 1 end,
        get_slots = function()
            return {
                { key = "freeze_trap", title = "Freeze Trap", kind = "spell", spell = 1499 },
                { key = "mend_pet", title = "Mend Pet", kind = "spell", spell = 136 },
                -- Consumable item-kind slot (2026-12-13 HU-12): derivation must
                -- enumerate it exactly like a spell slot (key/title only).
                { key = "consumable_healthstone", title = "Healthstone", kind = "item", items = { 9421 } },
            }
        end,
    },
    forever_guide = {
        get_hud_slots = function()
            return {
                { key = "aimed", title = "Aimed Shot", kind = "spell", spell = 19434 },
                { key = "sniper", title = "Sniper Training", kind = "spell", spell = 1310687 },
                { key = "trinket1", title = "Trinket 1", kind = "trinket", inv_slot = 13 },
            }
        end,
    },
    api = {
        GetSpellInfo = function(id) return "Spell " .. tostring(id), nil, "icon:" .. tostring(id) end,
        GetInventoryItemTexture = function(slot) return "trinketicon:" .. tostring(slot) end,
        is_secret = function() return false end,
    },
    aura_icons = { apply_settings = function() hud_applied = hud_applied + 1 end },
}

local chunk = assert(loadfile(ROOT .. "dashboard.lua"))
setfenv(chunk, env)
chunk("SwedgeTimer", st)

local D = st.dashboard
check(type(D) == "table", "dashboard: module table registered on st.dashboard")
check(D.THEME and D.THEME.borderCrimson and D.THEME.borderCrimson[1] > 0.8 and D.THEME.borderCrimson[3] > 0.9,
    "dashboard: uses SwedgeTimer Neon Magenta Logo.png accent theme")

-- 1) Lazy construction: zero frames created on load
eq(created_frames, 0, "dashboard: zero frames created before first open")
eq(D.get_frame(), nil, "dashboard: get_frame is nil before first open")

-- 2) Toggle opens lazily and registers in UISpecialFrames
eq(D.toggle(ST), true, "dashboard: first toggle returns true (shown)")
local frame = D.get_frame()
check(frame ~= nil and frame:IsShown(), "dashboard: frame created and shown on first toggle")
check(created_frames > 0, "dashboard: frames built lazily on first open")
eq(env.UISpecialFrames[1], "SwedgeTimerDashboard", "dashboard: registered in UISpecialFrames for ESC")

-- 3) Second toggle hides; third shows
eq(D.toggle(ST), false, "dashboard: second toggle hides frame")
eq(frame:IsShown(), false, "dashboard: frame is hidden")
eq(D.toggle(ST), true, "dashboard: third toggle shows frame again")
eq(frame:IsShown(), true, "dashboard: frame is visible again")

-- 4) Tab switching across all 8 tabs
for _, tab_name in ipairs({ "bars", "appearance", "hud", "class", "design", "diag", "about", "overview" }) do
    D.select_tab(tab_name)
    eq(frame.pages[tab_name]:IsShown(), true, "dashboard: " .. tab_name .. " tab shows its page")
end

local diag_text = D.build_diag_text(ST)
check(diag_text:find("SwedgeTimer 2.2.7", 1, true) ~= nil, "dashboard: diag text includes version")
check(diag_text:find("WoW Forever", 1, true) ~= nil, "dashboard: diag text includes Forever label")
check(diag_text:find("forever_diag=ok", 1, true) ~= nil, "dashboard: diag text includes runtime lines")

-- 5) Hover tooltips fire on OnEnter and hide on OnLeave
D.select_tab("bars")
local mh_card = frame.pages.bars.body.children[1]
check(mh_card and mh_card.scripts and mh_card.scripts.OnEnter, "dashboard: toggle card has OnEnter tooltip")
mh_card.scripts.OnEnter(mh_card)
check(tooltip_shown > 0, "dashboard: hovering card shows GameTooltip")
eq(tooltip_title, "Main Hand Swing Bar", "dashboard: tooltip title matches control")
mh_card.scripts.OnLeave(mh_card)
check(tooltip_hidden > 0, "dashboard: leaving card hides GameTooltip")

-- 6) Toggle cards and sliders on Bars & Power mutate live settings
mh_card.scripts.OnClick(mh_card)
eq(class_db.mainhand.enabled, false, "dashboard: clicking Main Hand card toggles mainhand.enabled")
check(bar_vis_calls > 0, "dashboard: toggling bar triggers set_bar_visibilities")

-- Primary Bar Width slider
local width_card
for _, ch in ipairs(frame.pages.bars.body.children or {}) do
    if ch.slider then
        width_card = ch
        break
    end
end
check(width_card and width_card.slider, "dashboard: Primary Bar Width slider exists")
width_card.slider:SetValue(310)
eq(class_db.ranged.bar_width, 310, "dashboard: Primary Bar Width slider updates ranged.bar_width")
check(bar_size_calls > 0, "dashboard: slider updates configure_bar_size_and_positions")

-- 7) Theme & Colors tab: RGBA color swatch opens ColorPickerFrame and updates bar_color_default
D.select_tab("appearance")
local fill_swatch = frame.pages.appearance.body.children[2]
check(fill_swatch and fill_swatch.scripts and fill_swatch.scripts.OnClick, "dashboard: color swatch has OnClick")
fill_swatch.scripts.OnClick(fill_swatch)
check(cpf_info ~= nil and cpf_info.hasOpacity == true, "dashboard: ColorPickerFrame opened with opacity")
cpf_info.swatchFunc()
eq(class_db.ranged.bar_color_default[1], 128, "dashboard: ColorPickerFrame updates R channel (0..255)")

local deep_btn
for _, child in ipairs(frame.pages.appearance.body.children or {}) do
    for _, sub in ipairs(child.children or {}) do
        if sub.txt and sub.txt.text == "Deep Hunter Green" then
            deep_btn = sub
            break
        end
    end
end
check(deep_btn ~= nil and deep_btn.scripts and deep_btn.scripts.OnClick, "dashboard: Deep Hunter Green quick-fill button exists")
if deep_btn then
    deep_btn.scripts.OnClick(deep_btn)
    eq(class_db.ranged.bar_color_default[1], 6, "dashboard: Deep Hunter Green sets R=6")
    eq(class_db.ranged.bar_color_default[2], 143, "dashboard: Deep Hunter Green sets G=143")
    eq(class_db.ranged.bar_color_default[3], 47, "dashboard: Deep Hunter Green sets B=47")
end

-- 8) HUD & Auras toggle + footer actions
D.select_tab("hud")
local util_card = frame.pages.hud.body.children[3]
util_card.scripts.OnClick(util_card)
eq(class_db.utility_hud_enabled, false, "dashboard: clicking Utility HUD card toggles utility_hud_enabled")
check(hud_applied > 0, "dashboard: toggling HUD triggers apply_settings")
class_db.utility_hud_enabled = true

-- 8b) Per-ability HUD switches with icons (2026-12-12): every Main/Utility/Tools
-- slot of the active class gets an icon toggle card writing its consumer key.
do
    local function find_ability_card(title)
        for _, ch in ipairs(frame.pages.hud.body.children or {}) do
            if ch.icon and ch.title and ch.title.text == title then
                return ch
            end
        end
        return nil
    end
    local function ability_card_count()
        local n = 0
        for _, ch in ipairs(frame.pages.hud.body.children or {}) do
            if ch.icon then n = n + 1 end
        end
        return n
    end
    eq(ability_card_count(), 8,
        "dashboard abilities: 3 Main + 3 Utility (incl. item-kind consumable) + 2 Class Tools icon cards")
    eq(find_ability_card("Arcane Shot (classic)"), nil,
        "dashboard abilities: the classic Main list does not render on Forever (fg source wins)")

    local aimed = find_ability_card("Aimed Shot")
    check(aimed ~= nil, "dashboard abilities: the Forever Aimed card exists")
    if aimed then
        eq(aimed.icon.tex, "icon:19434", "dashboard abilities: the spell icon resolves from the slot spell")
        -- Main-HUD contract: shipped defaults materialise hud_forever_show_<key>
        -- (getter is rawget == true); simulate the materialised default.
        class_db.hud_forever_show_aimed = true
        aimed:Sync()
        local applied_before = hud_applied
        aimed.scripts.OnClick(aimed)
        eq(class_db.hud_forever_show_aimed, false,
            "dashboard abilities: Forever toggle writes hud_forever_show_<key>")
        eq(rawget(class_db, "hud_show_aimed"), nil,
            "dashboard abilities: Forever toggle never writes the classic namespace")
        check(hud_applied > applied_before, "dashboard abilities: toggling refreshes the HUD")
        aimed.scripts.OnClick(aimed)
        eq(class_db.hud_forever_show_aimed, true, "dashboard abilities: second click restores the slot")
    end

    local trinket = find_ability_card("Trinket 1")
    check(trinket ~= nil, "dashboard abilities: the trinket card exists")
    if trinket then
        eq(trinket.icon.tex, "trinketicon:13",
            "dashboard abilities: the trinket icon reads the equipped item texture")
    end

    -- Utility/Tools keys are nil-safe ON: absent key renders ON, click writes false.
    local freeze = find_ability_card("Freeze Trap")
    check(freeze ~= nil, "dashboard abilities: the Utility Freeze Trap card exists")
    if freeze then
        check(freeze.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "dashboard abilities: an absent utility key renders ON (nil-safe contract)")
        freeze.scripts.OnClick(freeze)
        eq(class_db.utility_hud_show_freeze_trap, false,
            "dashboard abilities: Utility toggle writes utility_hud_show_<key> = false")
    end
    -- Item-kind consumable slots derive from get_slots with no dashboard
    -- special-casing (2026-12-13): card exists, nil-safe ON, writes its key.
    local hs_card = find_ability_card("Healthstone")
    check(hs_card ~= nil, "dashboard abilities: the item-kind Healthstone card exists")
    if hs_card then
        check(hs_card.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "dashboard abilities: an absent consumable key renders ON (nil-safe)")
        hs_card.scripts.OnClick(hs_card)
        eq(class_db.utility_hud_show_consumable_healthstone, false,
            "dashboard abilities: consumable toggle writes utility_hud_show_<key> = false")
    end
    local immolation = find_ability_card("Immolation Trap")
    check(immolation ~= nil, "dashboard abilities: the Class Tools Immolation card exists")
    if immolation then
        immolation.scripts.OnClick(immolation)
        eq(class_db.class_tools_hud_show_immolation_trap, false,
            "dashboard abilities: Tools toggle writes class_tools_hud_show_<key> = false")
    end
end

-- 9) Class & Guide tab: Next-Action Guide + active class only (HUNTER)
D.select_tab("class")
local na_card = frame.pages.class.body.children[1]
check(na_card and na_card.scripts and na_card.scripts.OnClick, "dashboard: Next-Action Guide toggle exists")
na_card.scripts.OnClick(na_card)
eq(class_db.nextaction_enabled, false, "dashboard: Next-Action Guide toggle updates nextaction_enabled")

local found_hunter_stack, found_paladin_twist = false, false
for _, ch in ipairs(frame.pages.class.body.children or {}) do
    local t = ch.title and ch.title.text
    if t == "Hunter Melee Stack" then found_hunter_stack = true end
    if t == "Seal Twisting" then found_paladin_twist = true end
end
eq(found_hunter_stack, true, "dashboard: Class & Guide shows Hunter Melee Stack for HUNTER")
eq(found_paladin_twist, false, "dashboard: Class & Guide hides Paladin Seal Twisting for HUNTER")

-- 10) Design & Practice tab
D.select_tab("design")
local found_grid, found_dst = false, false
for _, ch in ipairs(frame.pages.design.body.children or {}) do
    local t = ch.title and ch.title.text
    if t == "Show Snap Grid" then found_grid = true end
    if t == "Dragonspine Proc" then found_dst = true end
end
eq(found_grid, true, "dashboard: Design & Practice shows Show Snap Grid")
eq(found_dst, true, "dashboard: Design & Practice shows Dragonspine Proc")

local design_btn = frame.footer_btns.design
local practice_btn = frame.footer_btns.practice
local lock_btn = frame.footer_btns.lock
local all_opts_btn = frame.footer_btns.all_opts
design_btn.scripts.OnClick(design_btn)
practice_btn.scripts.OnClick(practice_btn)
lock_btn.scripts.OnClick(lock_btn)
all_opts_btn.scripts.OnClick(all_opts_btn)
eq(design_toggled, 1, "dashboard: footer Design Mode button calls designmode.toggle")
eq(practice_toggled, 1, "dashboard: footer Practice button calls practice_ui.toggle")
eq(class_db.timers_locked, true, "dashboard: footer Lock button toggles timers_locked")
eq(acd_opened, "SwedgeTimer_Options", "dashboard: footer All Settings opens AceConfigDialog")

print(string.format("%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/dashboard_state.lua")
