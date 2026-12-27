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
    function w:GetPoint(n) local pt = self.points[n or 1]; if pt then return unpack(pt) end return nil end
    function w:SetAlpha(a) self.alpha = a end
    function w:GetAlpha() return self.alpha or 1 end
    function w:GetWidth() return self.w or 0 end
    function w:GetHeight() return self.h or 0 end
    function w:SetStatusBarTexture(t) self.sb_texture = t end
    function w:SetStatusBarColor(r, g, b, a) self.sb_color = { r, g, b, a } end
    function w:SetFrameLevel(l) self.frame_level = l end
    function w:SetValue(v)
        self.value = v
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end
    end
    function w:SetThumbTexture(t) self.thumb = t end
    function w:SetMultiLine(v) self.multi_line = v end
    function w:SetFontObject(o) self.font_object = o end
    function w:SetFont(...) self.font_args = { ... } end
    function w:HighlightText(a, b)
        self.highlight_args = { a, b }
        self.highlight_count = (self.highlight_count or 0) + 1
    end
    function w:SetFocus() self.focused = true end
    function w:ClearFocus() self.focused = false end
    function w:HasFocus() return self.focused == true end
    function w:GetText() return self.text or "" end
    function w:SetAutoFocus(v) self.auto_focus = v end
    function w:SetChecked(v) self.checked = v == true end
    function w:GetChecked() return self.checked == true end
    function w:SetScrollChild(c) self.scroll_child = c end
    function w:GetVerticalScroll() return self.vscroll or 0 end
    function w:SetVerticalScroll(v) self.vscroll = v end
    function w:GetVerticalScrollRange() return self.vscroll_range or 0 end
    function w:EnableMouseWheel(v) self.mouse_wheel = v end
    -- Client-faithful script validation (repair 2026-12-14): the real client
    -- raises bad-argument when SetScript gets a handler name the widget type
    -- does not support (e.g. "OnMouseButtonUp" exists on NO widget in any
    -- branch; the mouse-release handler is "OnMouseUp"). The old permissive
    -- mock let that bug ship. Allowed sets encode the standard FrameXML
    -- script objects per widget kind (Slider: OnValueChanged + generic frame
    -- mouse/show scripts, no OnClick; regions accept none).
    local ALLOWED_SCRIPTS = {
        Frame = { OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnEvent = 1, OnDragStart = 1, OnDragStop = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1 },
        Button = { OnClick = 1, OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnEvent = 1, OnDragStart = 1, OnDragStop = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1 },
        CheckButton = { OnClick = 1, OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnEvent = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1 },
        Slider = { OnValueChanged = 1, OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1 },
        ScrollFrame = { OnMouseWheel = 1, OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1 },
        EditBox = { OnEnterPressed = 1, OnEscapePressed = 1, OnEditFocusLost = 1, OnEditFocusGained = 1, OnTextChanged = 1, OnEnter = 1, OnLeave = 1, OnMouseDown = 1, OnMouseUp = 1, OnUpdate = 1, OnShow = 1, OnHide = 1 },
        StatusBar = { OnEnter = 1, OnLeave = 1, OnUpdate = 1, OnShow = 1, OnHide = 1, OnMouseDown = 1, OnMouseUp = 1, OnMouseWheel = 1 },
    }
    local function validate_script(self, ev, fn, verb)
        local allowed = ALLOWED_SCRIPTS[self.kind]
        if not allowed or not allowed[ev] then
            error("bad argument #2 to '" .. verb .. "' (invalid script name '" .. tostring(ev) .. "' for widget type " .. tostring(self.kind) .. ")", 2)
        end
        if fn ~= nil and type(fn) ~= "function" then
            error("bad argument #3 to '" .. verb .. "' (function expected, got " .. type(fn) .. ")", 2)
        end
    end
    function w:SetScript(ev, fn)
        validate_script(self, ev, fn, "SetScript")
        self.scripts[ev] = fn
    end
    function w:HookScript(ev, fn)
        validate_script(self, ev, fn, "HookScript")
        self.hooks = self.hooks or {}
        self.hooks[ev] = fn
    end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown == true end
    function w:SetTexture(t) self.tex = t end
    -- Real client semantics: SetColorTexture REPLACES the region texture with a
    -- flat colour (this is the white-square bug dX fixed). Model it faithfully
    -- so any dashboard path tinting an icon this way fails the pin below.
    function w:SetColorTexture(r, g, b, a) self.color = { r, g, b, a }; self.tex = "COLOR_TEXTURE" end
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
local practice_opened = 0
local hud_applied = 0
local bar_vis_calls = 0
local bar_size_calls = 0
local tooltip_shown = 0
local tooltip_hidden = 0
local tooltip_title = nil
local cpf_info = nil
local picker_opens = 0
local diag_menu_arg = nil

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
    SetupColorPickerAndShow = function(_, info) cpf_info = info; picker_opens = picker_opens + 1 end,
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
    addon_version = "2.2.8",
    player_class = "HUNTER",
    swing_engine = "forever-source",
    db = { profile = {
        enabled = true,
        welcome_message = true,
        enemy_swing_enabled = false,
        hide_blizzard_swing_timer = false,
        diag_tick_counters = false,
        class_activation = "Auto",
        gcd_marker_offset_mode = "None",
        frame_strata = "MEDIUM",
        draw_level = 10,
        bar_full_delay = 0.05,
        latency_linear_offset = 0,
        latency_scale_factor = 1,
        deadzone_scale_factor = 1.1,
    } },
    -- The shipped preset table is ST.THEME_PRESETS (config_presets.lua); the
    -- dashboard read a lowercase theme_presets for years and every Overview
    -- theme button silently no-opped (fixed 2026-12-13, pinned below).
    THEME_PRESETS = {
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
    open_menu = function(_, arg) diag_menu_arg = arg end,
}

local st = {
    family = "FOREVER",
    designmode = { toggle = function() design_toggled = design_toggled + 1 end },
    practice_ui = { toggle = function() practice_toggled = practice_toggled + 1 end,
        open = function() practice_opened = practice_opened + 1 end },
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
                -- Rank-ladder fallback fixture (2026-12-15): the primary spell id is
                -- absent on the client (GetSpellInfo(16857) -> nil) while a rank id in
                -- `ids` resolves. The dashboard card must fall back to that rank icon.
                { key = "faerie_fire", title = "Faerie Fire (Feral)", kind = "debuff", spell = 16857, ids = { 770, 9907 } },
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
        GetSpellInfo = function(id)
            if id == 16857 then return nil end
            return "Spell " .. tostring(id), nil, "icon:" .. tostring(id)
        end,
        GetInventoryItemTexture = function(slot) return "trinketicon:" .. tostring(slot) end,
        GetItemIcon = function(id) return "itemicon:" .. tostring(id) end,
        is_secret = function() return false end,
    },
    aura_icons = { apply_settings = function() hud_applied = hud_applied + 1 end },
    -- The single-source diag builder seam (diag.lua collect_lines in production):
    -- the pane pin asserts this sentinel reaches the EditBox verbatim.
    diag = {
        collect_lines = function() return { "DIAG_COLLECT_SENTINEL" } end,
    },
}

local wn_chunk = assert(loadfile(ROOT .. "whats_new.lua"))
setfenv(wn_chunk, env)
wn_chunk("SwedgeTimer", st)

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
check(diag_text:find("SwedgeTimer 2.2.8", 1, true) ~= nil, "dashboard: diag text includes version")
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
    eq(ability_card_count(), 9,
        "dashboard abilities: 3 Main + 4 Utility (incl. item-kind consumable + rank-ladder fallback) + 2 Class Tools icon cards")
    eq(find_ability_card("Arcane Shot (classic)"), nil,
        "dashboard abilities: the classic Main list does not render on Forever (fg source wins)")
    local faerie = find_ability_card("Faerie Fire (Feral)")
    check(faerie ~= nil, "dashboard abilities: the rank-fallback Faerie Fire card exists")
    if faerie then
        eq(faerie.icon.tex, "icon:770",
            "dashboard abilities: an absent primary spell falls back to the first resolvable id in slot.ids")
    end

    local aimed = find_ability_card("Aimed Shot")
    check(aimed ~= nil, "dashboard abilities: the Forever Aimed card exists")
    if aimed then
        eq(aimed.icon.tex, "icon:19434", "dashboard abilities: the spell icon resolves from the slot spell")
        eq(aimed.icon.color, nil, "dashboard abilities: a resolved icon is never SetColorTexture-replaced (white-square bug)")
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
        eq(hs_card.icon.tex, "itemicon:9421",
            "dashboard abilities: the item-kind icon resolves via api.GetItemIcon (not the placeholder swatch)")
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

-- 9b) Dashboard class + ability icons (2026-12-15): verified classicon_* on the
-- header/Overview/Class page, and class-page ability toggles carry their ability
-- icon (Rapid Fire 3045) while non-ability switches stay plain cards.
eq(frame.class_icon and frame.class_icon.tex, "Interface\\Icons\\classicon_hunter",
    "dashboard icons: header shows the active class icon (classicon_hunter)")
eq(frame.overview_class_icon and frame.overview_class_icon.tex, "Interface\\Icons\\classicon_hunter",
    "dashboard icons: Overview status card shows the active class icon")
eq(frame.class_page_icon and frame.class_page_icon.tex, "Interface\\Icons\\classicon_hunter",
    "dashboard icons: Class & Guide header shows the active class icon")
do
    local rf_card, proc_card = nil, nil
    for _, ch in ipairs(frame.pages.class.body.children or {}) do
        local t = ch.title and ch.title.text
        if t == "Rapid Fire Aura Bar" then rf_card = ch end
        if t == "Proc Alerts" then proc_card = ch end
    end
    check(rf_card ~= nil and rf_card.icon ~= nil,
        "dashboard icons: class ability toggle (Rapid Fire Aura Bar) renders an icon card")
    eq(rf_card and rf_card.icon.tex, "icon:3045",
        "dashboard icons: Rapid Fire toggle icon resolves from spell 3045")
    check(proc_card ~= nil and proc_card.icon == nil,
        "dashboard icons: non-ability toggle (Proc Alerts) stays a plain card")
end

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
eq(practice_opened, 1, "dashboard v230: footer Practice button calls practice_ui.open (never toggle-stops a running session)")
eq(practice_toggled, 0, "dashboard v230: footer Practice button does NOT call toggle")
-- The footer handler hides the dashboard first (v230 behind-window fix);
-- later sections drive the Diag pane against a shown frame, so re-show it.
check(frame:IsShown() == false, "dashboard v230: footer Practice button hides the dashboard")
D.show(ST)
eq(class_db.timers_locked, true, "dashboard: footer Lock button toggles timers_locked")
eq(acd_opened, "SwedgeTimer_Options", "dashboard: footer All Settings opens AceConfigDialog")

--=========================================================================================
-- 11) 2026-12-13 census sweep: drive EVERY control (setter -> db key -> getter
-- round-trip). Generic sweeps first (they restore state), then targeted pins
-- for each G3 wrong-key fix and each census-gap addition.
--=========================================================================================
local function page_children(tab)
    local pg = frame.pages[tab]
    if tab == "bars" or tab == "appearance" or tab == "hud" or tab == "class" or tab == "design" then
        return pg.body.children or {}
    end
    return pg.children or {}
end
local function find_card_by_title(tab, title)
    for _, ch in ipairs(page_children(tab)) do
        if ch.title and ch.title.text == title then return ch end
    end
    return nil
end
local function find_card_by_tip(tab, tip)
    for _, ch in ipairs(page_children(tab)) do
        if ch._tip_title == tip then return ch end
    end
    return nil
end
local function find_button_by_text(widget, needle, depth)
    if type(widget) ~= "table" then return nil end
    if widget.txt and type(widget.txt.text) == "string" and widget.txt.text:find(needle, 1, true) then
        return widget
    end
    if (depth or 0) > 4 or type(widget.children) ~= "table" then return nil end
    for _, ch in ipairs(widget.children) do
        local hit = find_button_by_text(ch, needle, (depth or 0) + 1)
        if hit then return hit end
    end
    return nil
end
local function state_is_on(card)
    return card.state_txt and card.state_txt.text and card.state_txt.text:find("38d16aON", 1, true) ~= nil
end
local function approx(got, want, label)
    checks = checks + 1
    if type(got) ~= "number" or math.abs(got - want) > 0.011 then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want ~" .. tostring(want) .. ")")
    end
end

-- Execution order note: the targeted pins (11e/11f) run BEFORE the generic
-- sweeps (11a-11d, physically below) because the sweeps legitimately mutate
-- shared state (target-hand cycle, slider mids, cycle positions).
-- 11e) G3 pins: wrong-key / wrong-namespace controls fixed 2026-12-13.
do
    -- hud_zoom (was hud_zoom_icons, a key hud.lua never reads)
    local zoom = find_card_by_title("hud", "Zoomed / Borderless Icons")
    check(zoom ~= nil, "G3 hud_zoom: the Zoomed / Borderless Icons toggle exists")
    if zoom then
        class_db.hud_zoom = true
        zoom:Sync()
        zoom.scripts.OnClick(zoom)
        eq(class_db.hud_zoom, false, "G3 hud_zoom: toggle writes hud_zoom")
        eq(rawget(class_db, "hud_zoom_icons"), nil, "G3 hud_zoom: toggle never writes hud_zoom_icons")
        zoom.scripts.OnClick(zoom)
    end

    -- Hide Blizzard: profile hide_blizzard_swing_timer (was class-table hide_default_swing_timer)
    local hideb = find_card_by_title("bars", "Hide Blizzard Swing Timer")
    check(hideb ~= nil, "G3 hide-blizzard: the toggle exists on Bars & Power")
    if hideb then
        hideb.scripts.OnClick(hideb)
        eq(ST.db.profile.hide_blizzard_swing_timer, true, "G3 hide-blizzard: toggle writes profile.hide_blizzard_swing_timer")
        eq(rawget(class_db, "hide_default_swing_timer"), nil, "G3 hide-blizzard: toggle never writes the class-table key")
        hideb.scripts.OnClick(hideb)
        eq(ST.db.profile.hide_blizzard_swing_timer, false, "G3 hide-blizzard: second click restores")
    end

    -- Enemy swing: profile enemy_swing_enabled (was class-table show_enemy_swing)
    local enemy = find_card_by_title("bars", "Enemy Swing Bar")
    check(enemy ~= nil, "G3 enemy-swing: the toggle exists on Bars & Power")
    if enemy then
        enemy.scripts.OnClick(enemy)
        eq(ST.db.profile.enemy_swing_enabled, true, "G3 enemy-swing: toggle writes profile.enemy_swing_enabled")
        eq(rawget(class_db, "show_enemy_swing"), nil, "G3 enemy-swing: toggle never writes the class-table key")
        enemy.scripts.OnClick(enemy)
    end

    -- Tick counters: profile diag_tick_counters (was class-table show_tick_counters)
    local tick_btn = find_button_by_text(frame.pages.overview, "Tick Counters")
    check(tick_btn ~= nil, "G3 tick-counters: the Overview button exists")
    if tick_btn then
        tick_btn.scripts.OnClick(tick_btn)
        eq(ST.db.profile.diag_tick_counters, true, "G3 tick-counters: button writes profile.diag_tick_counters")
        eq(rawget(class_db, "show_tick_counters"), nil, "G3 tick-counters: button never writes the class-table key")
        tick_btn.scripts.OnClick(tick_btn)
    end

    -- Design keys: design_grid_enabled / design_snap / design_grid (were invented names)
    local grid_t = find_card_by_title("design", "Show Snap Grid")
    check(grid_t ~= nil, "G3 design: Show Snap Grid toggle exists")
    if grid_t then
        class_db.design_grid_enabled = true
        grid_t:Sync()
        grid_t.scripts.OnClick(grid_t)
        eq(class_db.design_grid_enabled, false, "G3 design: toggle writes design_grid_enabled")
        eq(rawget(class_db, "design_show_grid"), nil, "G3 design: toggle never writes design_show_grid")
    end
    local snap_t = find_card_by_title("design", "Snap to Elements")
    if snap_t then
        class_db.design_snap = true
        snap_t:Sync()
        snap_t.scripts.OnClick(snap_t)
        eq(class_db.design_snap, false, "G3 design: toggle writes design_snap")
        eq(rawget(class_db, "design_snap_enabled"), nil, "G3 design: toggle never writes design_snap_enabled")
    end
    local mouse_t = find_card_by_title("design", "Mouse-Anchor Drag")
    if mouse_t then
        class_db.design_mouse_anchor = nil
        mouse_t:Sync()
        check(not state_is_on(mouse_t), "G3 design: mouse-anchor renders OFF at nil (consumer gates == true)")
        mouse_t.scripts.OnClick(mouse_t)
        eq(class_db.design_mouse_anchor, true, "G3 design: mouse-anchor click writes true")
    end
    local grid_s = find_card_by_tip("design", "Grid Step (px)")
    check(grid_s ~= nil and grid_s.slider, "G3 design: Grid Step slider exists")
    if grid_s then
        grid_s.slider:SetValue(32)
        eq(class_db.design_grid, 32, "G3 design: slider writes design_grid")
        eq(rawget(class_db, "design_grid_step"), nil, "G3 design: slider never writes design_grid_step")
    end

    -- Practice keys: badge/DST real keys; invented rotation/timeline toggles removed
    eq(find_card_by_title("design", "Rotation Display"), nil, "G3 practice: dead Rotation Display toggle removed")
    eq(find_card_by_title("design", "Fight Timeline"), nil, "G3 practice: dead Fight Timeline toggle removed")
    local badge_t = find_card_by_title("design", "Practice Badge")
    check(badge_t ~= nil, "G3 practice: Practice Badge toggle exists")
    if badge_t then
        class_db.practice_panel_badge = true
        badge_t:Sync()
        badge_t.scripts.OnClick(badge_t)
        eq(class_db.practice_panel_badge, false, "G3 practice: badge toggle writes practice_panel_badge")
        eq(rawget(class_db, "practice_show_level_badge"), nil, "G3 practice: badge never writes practice_show_level_badge")
        badge_t.scripts.OnClick(badge_t)
    end
    local dst_t = find_card_by_title("design", "Dragonspine Proc")
    if dst_t then
        dst_t.scripts.OnClick(dst_t)
        eq(class_db.practice_dst_enabled, true, "G3 practice: DST toggle writes practice_dst_enabled")
        eq(rawget(class_db, "practice_dst_proc"), nil, "G3 practice: DST never writes practice_dst_proc")
        dst_t.scripts.OnClick(dst_t)
    end
    local pqueue = find_card_by_tip("design", "Spell Queue Window")
    check(pqueue ~= nil and pqueue.slider, "G3 practice: Spell Queue Window slider exists")
    if pqueue then
        pqueue.slider:SetValue(250)
        approx(class_db.practice_spell_queue_window, 0.25, "G3 practice: slider writes practice_spell_queue_window in seconds")
        eq(rawget(class_db, "practice_spell_queue_ms"), nil, "G3 practice: slider never writes practice_spell_queue_ms")
    end
    -- Practice result colors store 0-1 (consumer feeds SetTextColor directly)
    local hit_c = find_card_by_tip("design", "Result Hit Color")
    check(hit_c ~= nil, "G3 practice: Result Hit Color swatch exists")
    if hit_c then
        cpf_info = nil
        hit_c.scripts.OnClick(hit_c)
        if cpf_info then cpf_info.swatchFunc() end
        local c = class_db.practice_result_color_hit
        check(type(c) == "table", "G3 practice: hit-color swatch writes practice_result_color_hit")
        if type(c) == "table" then
            approx(c[1], 0.5, "G3 practice: hit color stored 0-1 (picker 0.5 -> 0.5, not 128)")
        end
    end

    -- Melee pair height: bars.lua reads melee_bar_height (was melee_pair_height)
    local pair = find_card_by_tip("bars", "Melee Pair Height (0=Auto)")
    check(pair ~= nil and pair.slider, "G3 melee-pair: slider exists")
    if pair then
        pair.slider:SetValue(18)
        eq(class_db.melee_bar_height, 18, "G3 melee-pair: slider writes melee_bar_height")
        eq(rawget(class_db, "melee_pair_height"), nil, "G3 melee-pair: slider never writes melee_pair_height")
        pair.slider:SetValue(0)
        eq(rawget(class_db, "melee_bar_height"), nil, "G3 melee-pair: 0 clears the key (auto)")
    end

    -- Font Outline cycle: bars.lua maps thickoutline (was writing "thick" -> nil)
    local out_c = find_card_by_tip("appearance", "Font Outline")
    check(out_c ~= nil, "G3 font-outline: the Font Outline cycle exists")
    if out_c then
        class_db.ranged.text_outline_key = "outline"
        out_c:Sync()
        out_c.scripts.OnClick(out_c)
        eq(class_db.ranged.text_outline_key, "thickoutline",
            "G3 font-outline: cycle writes the consumer token thickoutline (not thick)")
    end

    -- Theme presets: ST.THEME_PRESETS (was lowercase theme_presets; buttons were dead)
    local theme_btn = find_button_by_text(frame.pages.overview, "Midnight Velvet")
    check(theme_btn ~= nil, "G3 theme: the Midnight Velvet preset button exists")
    if theme_btn then
        theme_btn.scripts.OnClick(theme_btn)
        eq(class_db.ranged.background_color and class_db.ranged.background_color[1], 15,
            "G3 theme: Midnight Velvet writes background_color via THEME_PRESETS")
        eq(class_db.mainhand.background_color and class_db.mainhand.background_color[1], 15,
            "G3 theme: preset applies to every hand")
        eq(class_db.ranged.bar_texture_key, "Wglass", "G3 theme: preset writes bar_texture_key")
    end
end

-- 11f) Census-gap additions (consumer+options keys that had no dashboard surface).
do
    local power_t = find_card_by_title("bars", "Power Bar")
    check(power_t ~= nil, "G1 power_bar_enabled: the Power Bar toggle exists")
    if power_t then
        power_t.scripts.OnClick(power_t)
        eq(class_db.power_bar_enabled, false, "G1 power_bar_enabled: toggle writes power_bar_enabled=false")
        power_t.scripts.OnClick(power_t)
    end
    local weave_t = find_card_by_title("bars", "Ranged Distance Bar")
    check(weave_t ~= nil, "G1 weave_range_enabled: the Ranged Distance Bar toggle exists")
    if weave_t then
        weave_t.scripts.OnClick(weave_t)
        eq(class_db.weave_range_enabled, true, "G1 weave_range_enabled: toggle writes the explicit key")
        weave_t.scripts.OnClick(weave_t)
    end
    local tune_t = find_card_by_title("bars", "Left Text Hide Inactive")
    check(tune_t ~= nil, "G1 hand tuning: Left Text Hide Inactive exists")
    if tune_t then
        tune_t.scripts.OnClick(tune_t)
        eq(class_db.ranged.left_text_hide_inactive, true, "G1 hand tuning: writes the target (ranged) hand key")
        tune_t.scripts.OnClick(tune_t)
    end
    local behav_c = find_card_by_tip("bars", "Show Behaviour")
    check(behav_c ~= nil, "G1 hand tuning: Show Behaviour cycle exists")
    if behav_c then
        behav_c.scripts.OnClick(behav_c)
        eq(class_db.ranged.show_behaviour, "always", "G1 hand tuning: cycle advances conditional(fallback) -> always and writes the hand key")
    end
    local delay_s = find_card_by_tip("bars", "Bar Full Delay")
    check(delay_s ~= nil and delay_s.slider, "G2 global: Bar Full Delay slider exists (Bars page global section)")
    if delay_s then
        delay_s.slider:SetValue(200)
        approx(ST.db.profile.bar_full_delay, 0.2, "G2 global: slider writes profile.bar_full_delay in seconds")
    end
    local act_c = find_card_by_tip("bars", "Class Module")
    check(act_c ~= nil, "G1 class_activation: the Class Module cycle exists")
    if act_c then
        act_c.scripts.OnClick(act_c)
        eq(ST.db.profile.class_activation, "DRUID", "G1 class_activation: cycle writes profile.class_activation")
    end

    local cd_t = find_card_by_title("hud", "Countdown Text")
    check(cd_t ~= nil, "G1 hud_show_text: the Countdown Text toggle exists")
    if cd_t then
        cd_t.scripts.OnClick(cd_t)
        eq(class_db.hud_show_text, false, "G1 hud_show_text: nil renders ON, click writes false")
        cd_t.scripts.OnClick(cd_t)
    end
    local mbw_t = find_card_by_title("hud", "Match Bar Width")
    check(mbw_t ~= nil, "G1 hud_match_bar_width: the toggle exists")
    if mbw_t then
        mbw_t.scripts.OnClick(mbw_t)
        eq(class_db.hud_match_bar_width, true, "G1 hud_match_bar_width: toggle writes true")
        mbw_t.scripts.OnClick(mbw_t)
    end
    local udesat = find_card_by_title("hud", "Utility Desaturate")
    check(udesat ~= nil, "G2 utility_hud_desaturate: the toggle exists")
    if udesat then
        udesat.scripts.OnClick(udesat)
        eq(class_db.utility_hud_desaturate, false, "G2 utility_hud_desaturate: nil renders ON, click writes false")
        udesat.scripts.OnClick(udesat)
    end
    local rot_t = find_card_by_title("hud", "Rotation Label")
    check(rot_t ~= nil, "G1 rotation_label_enabled: the Rotation Label toggle exists")
    if rot_t then
        rot_t.scripts.OnClick(rot_t)
        eq(class_db.rotation_label_enabled, false, "G1 rotation_label_enabled: toggle writes the key")
        rot_t.scripts.OnClick(rot_t)
    end
    local flash_c = find_card_by_tip("appearance", "Bar Flash Color")
    check(flash_c ~= nil, "G1 flash_color: the appearance swatch exists")
    if flash_c then
        cpf_info = nil
        flash_c.scripts.OnClick(flash_c)
        if cpf_info then cpf_info.swatchFunc() end
        eq(class_db.ranged.flash_color and class_db.ranged.flash_color[1], 128,
            "G1 flash_color: picker writes the primary hand flash_color (0-255 domain)")
    end
    local steady = find_card_by_title("class", "Steady Shot Tint")
    check(steady ~= nil, "G1 enable_steady_shot_color: the hunter toggle exists")
    -- B-only universe (options-widget keys with no shipped default, == true gates)
    local bw = find_card_by_title("class", "Bestial Wrath Badge")
    check(bw ~= nil, "G1 hunter_bw_badge_enabled: the badge toggle exists")
    if bw then
        bw.scripts.OnClick(bw)
        eq(class_db.hunter_bw_badge_enabled, true, "G1 hunter_bw_badge_enabled: nil renders OFF, click writes true")
        bw.scripts.OnClick(bw)
    end
    local trap_b = find_card_by_title("class", "Trap Badge")
    check(trap_b ~= nil, "G2 hunter_trap_badge_enabled: the trap badge toggle exists (consumer-only key)")
    if trap_b then
        trap_b.scripts.OnClick(trap_b)
        eq(class_db.hunter_trap_badge_enabled, true, "G2 hunter_trap_badge_enabled: click writes true")
        trap_b.scripts.OnClick(trap_b)
    end
    local space_s = find_card_by_tip("hud", "Utility Icon Spacing")
    check(space_s ~= nil and space_s.slider, "G1 utility_hud_spacing: the slider exists")
    if space_s then
        space_s.slider:SetValue(7)
        eq(class_db.utility_hud_spacing, 7, "G1 utility_hud_spacing: slider writes the key")
    end
    local cls_t = find_card_by_title("bars", "Class Module Enabled")
    check(cls_t ~= nil, "G1 class_enabled: the master toggle exists")
    if cls_t then
        cls_t.scripts.OnClick(cls_t)
        eq(class_db.class_enabled, false, "G1 class_enabled: toggle writes class_enabled=false")
        cls_t.scripts.OnClick(cls_t)
    end
    local spec1_t = find_card_by_title("bars", "Talent Spec 1")
    local spec2_t = find_card_by_title("bars", "Talent Spec 2")
    check(spec1_t ~= nil and spec2_t ~= nil, "G1 enable_spec1/2: both spec toggles exist")
    if spec1_t and spec2_t then
        class_db.enable_spec1, class_db.enable_spec2 = false, true
        spec1_t:Sync()
        spec1_t.scripts.OnClick(spec1_t)
        eq(class_db.enable_spec1, true, "G1 enable_spec1: toggle writes true")
        eq(class_db.enable_spec2, false, "G1 enable_spec1: picking spec 1 clears spec 2 (options parity)")
    end
    local aw_t = find_card_by_title("design", "AW Macro: Haste Pot")
    check(aw_t ~= nil, "G1 practice_aw_includes_pot: the toggle exists")
    if aw_t then
        aw_t.scripts.OnClick(aw_t)
        eq(class_db.practice_aw_includes_pot, true, "G1 practice_aw_includes_pot: click writes true")
        aw_t.scripts.OnClick(aw_t)
    end
    local pmode_c = find_card_by_tip("design", "Practice Mode")
    check(pmode_c ~= nil, "G1 practice_mode: the cycle exists")
    if pmode_c then
        pmode_c.scripts.OnClick(pmode_c)
        eq(class_db.practice_mode, "scenario", "G1 practice_mode: class(fallback) -> scenario on click")
    end
    local bl_s = find_card_by_tip("design", "Bloodlust Delay")
    check(bl_s ~= nil and bl_s.slider, "G1 practice_bl_delay: the slider exists")
    if bl_s then
        bl_s.slider:SetValue(30)
        eq(class_db.practice_bl_delay, 30, "G1 practice_bl_delay: slider writes seconds")
    end
end

-- 11a) Generic toggle sweep: every toggle/ability card on every tab flips its
-- rendered state on click and flips back on a second click (setter wrote a
-- real key the getter reads; a no-op or wrong-key setter fails the flip).
do
    local tabs = { "bars", "appearance", "hud", "class", "design" }
    local swept = 0
    for _, tab in ipairs(tabs) do
        D.select_tab(tab)
        for _, ch in ipairs(page_children(tab)) do
            if (ch.ind or ch.icon) and ch.state_txt and ch.scripts and ch.scripts.OnClick then
                local label = (ch.title and ch.title.text) or (tab .. "?")
                local before = state_is_on(ch)
                swept = swept + 1
                ch.scripts.OnClick(ch)
                eq(state_is_on(ch), not before, "sweep toggle: " .. tab .. "/" .. tostring(label) .. " flips ON->OFF/OFF->ON")
                ch.scripts.OnClick(ch)
                eq(state_is_on(ch), before, "sweep toggle: " .. tab .. "/" .. tostring(label) .. " flips back")
            end
        end
    end
    check(swept >= 40, "sweep toggle: enumerated " .. swept .. " toggle/ability cards across all tabs (floor 40)")
end

-- 11b) Generic slider sweep: set every slider to a mid value; after Sync the
-- slider must read back the snapped value (setter+getter round-trip).
do
    local tabs = { "bars", "appearance", "hud", "class", "design" }
    local swept = 0
    for _, tab in ipairs(tabs) do
        D.select_tab(tab)
        for _, ch in ipairs(page_children(tab)) do
            if ch.slider and ch.slider.scripts and ch.slider.scripts.OnValueChanged then
                local sl = ch.slider
                local label = ch._tip_title or (tab .. " slider?")
                local lo, hi, step = sl.min_v, sl.max_v, sl.step_v
                if type(lo) == "number" and type(hi) == "number" and step then
                    local target = lo + math.floor((((hi - lo) / 2) / step) + 0.5) * step
                    if math.abs((tonumber(sl.value) or lo) - target) < 0.0001 then
                        target = target + step
                        if target > hi then target = target - (2 * step) end
                    end
                    swept = swept + 1
                    sl:SetValue(target)
                    ch:Sync()
                    approx(tonumber(sl.value), target, "sweep slider: " .. tab .. "/" .. tostring(label) .. " round-trips " .. tostring(target))
                end
            end
        end
    end
    check(swept >= 25, "sweep slider: enumerated " .. swept .. " sliders across all tabs (floor 25)")
end

-- 11c) Generic cycle sweep: every cycle card changes its displayed value on
-- click (setter wrote a choice the getter reads back).
do
    local tabs = { "bars", "appearance", "hud", "class", "design" }
    local swept = 0
    for _, tab in ipairs(tabs) do
        D.select_tab(tab)
        for _, ch in ipairs(page_children(tab)) do
            if ch.val_txt and ch.scripts and ch.scripts.OnClick then
                local label = ch._tip_title or (tab .. " cycle?")
                local before = ch.val_txt.text
                swept = swept + 1
                ch.scripts.OnClick(ch)
                check(ch.val_txt.text ~= before, "sweep cycle: " .. tab .. "/" .. tostring(label) .. " advances to the next choice")
            end
        end
    end
    check(swept >= 15, "sweep cycle: enumerated " .. swept .. " cycle cards across all tabs (floor 15)")
end

-- 11d) Generic color sweep: every swatch card opens the picker and the
-- picker's apply writes without error.
do
    local tabs = { "appearance", "hud", "class", "design" }
    local swept = 0
    for _, tab in ipairs(tabs) do
        D.select_tab(tab)
        for _, ch in ipairs(page_children(tab)) do
            if ch.swatch and ch.scripts and ch.scripts.OnClick then
                swept = swept + 1
                local opens_before = picker_opens
                ch.scripts.OnClick(ch)
                check(picker_opens > opens_before and cpf_info ~= nil and cpf_info.swatchFunc ~= nil,
                    "sweep color: " .. tab .. "/" .. tostring(ch._tip_title or ch.title and ch.title.text or "?") .. " opens the picker")
                if cpf_info then cpf_info.swatchFunc() end
            end
        end
    end
    check(swept >= 10, "sweep color: enumerated " .. swept .. " swatch cards across all tabs (floor 10)")
end


-- 11g) Second sandboxes: class-specific sections the HUNTER fixture cannot
-- reach (combo resolver/style, classic preset fallback, weave families).
local function boot_dashboard(class_token, family, class_db2, cls_extra)
    local env2 = {}
    for k, v in pairs(_G) do env2[k] = v end
    env2._G = env2
    env2.UIParent = make_widget("Frame", "UIParent2")
    env2.UISpecialFrames = {}
    env2.GameTooltip = {
        SetOwner = function() end, ClearLines = function() end,
        SetText = function() end, AddLine = function() end,
        Show = function() end, Hide = function() end,
    }
    env2.ColorPickerFrame = {
        SetupColorPickerAndShow = function(_, info)
            env2._picker_info = info
            env2._picker_opens = (env2._picker_opens or 0) + 1
        end,
        GetColorRGB = function() return 0.5, 0.25, 0.75 end,
        GetColorAlpha = function() return 0.9 end,
    }
    env2.CreateFrame = function(kind, name, parent)
        local w = make_widget(kind, name, parent)
        if type(parent) == "table" and type(parent.children) == "table" then
            parent.children[#parent.children + 1] = w
        end
        return w
    end
    env2.LibStub = function() return nil end
    local st2 = {
        family = family,
        api = {
            GetSpellInfo = function(id) return "Spell", nil, "icon:" .. tostring(id) end,
            GetItemIcon = function(id) return "itemicon:" .. tostring(id) end,
            is_secret = function() return false end,
        },
        hud = { apply_settings = function() end },
        class_tools_hud = { apply_settings = function() end, get_slots = function() return {} end },
        utility_hud = { apply_settings = function() end, get_slots = function() return {} end },
        forever_guide = { get_hud_slots = function() return nil end },
        aura_icons = { apply_settings = function() end },
        designmode = { toggle = function() end },
        practice_ui = { toggle = function() end },
    }
    local ST2 = {
        addon_version = "2.2.8",
        player_class = class_token,
        swing_engine = "test",
        db = { profile = {} },
        get_class_table = function() return class_db2 end,
        get_hand_table = function(_, hand) return class_db2[hand] end,
        set_bar_visibilities = function() end,
        configure_bar_size_and_positions = function() end,
        set_bar_color = function() end,
        lock_frames = function() end,
        unlock_frames = function() end,
    }
    ST2[class_token] = cls_extra or {}
    local chunk2 = assert(loadfile(ROOT .. "dashboard.lua"))
    setfenv(chunk2, env2)
    chunk2("SwedgeTimer", st2)
    local D2 = st2.dashboard
    local frame2 = D2.show(ST2)
    return D2, frame2, ST2, env2
end

do
    -- DRUID on a classic family: combo resolver + style cycle + spec cycle +
    -- classic HUD preset-name fallback (bleed_core for the core button).
    local db_druid = {
        mainhand = { enabled = true }, offhand = { enabled = true }, ranged = { enabled = true },
        show_druid_pips = true, -- legacy key only; combo_points_enabled absent
        HUD_SLOTS = {},
    }
    local D2, frame_d, ST_druid, env_druid = boot_dashboard("DRUID", "ERA", db_druid, {
        HUD_SLOTS = {},
        HUD_TEMPLATES = {
            bleed_core = { slots = { claw = true, rip = true }, hud_icon_size = 40 },
        },
        combo_points_enabled = function(db)
            if type(db) ~= "table" then return false end
            local v = rawget(db, "combo_points_enabled")
            if v ~= nil then return v == true end
            return rawget(db, "show_druid_pips") == true
        end,
    })
    local function druid_card(title)
        for _, ch in ipairs(frame_d.pages.class.body.children or {}) do
            if ch.title and ch.title.text == title then return ch end
        end
        return nil
    end
    local combo = druid_card("Combo Points")
    check(combo ~= nil, "G1 combo_points_enabled: the druid Combo Points toggle exists (Class & Guide)")
    if combo then
        combo:Sync()
        check(state_is_on(combo), "G1 combo_points_enabled: legacy show_druid_pips=true renders ON via the resolver")
        combo.scripts.OnClick(combo)
        eq(db_druid.combo_points_enabled, false, "G1 combo_points_enabled: click writes combo_points_enabled=false")
    end
    local style_c = nil
    for _, ch in ipairs(frame_d.pages.class.body.children or {}) do
        if ch._tip_title == "Combo Point Style" then style_c = ch end
    end
    check(style_c ~= nil, "G1 combo_points_style: the druid style cycle exists")
    if style_c then
        style_c.scripts.OnClick(style_c)
        eq(db_druid.combo_points_style, "bar", "G1 combo_points_style: segments(fallback) -> bar on click")
        style_c.scripts.OnClick(style_c)
        eq(db_druid.combo_points_style, "pips", "G1 combo_points_style: bar -> pips on next click")
    end
    local spec_c = nil
    for _, ch in ipairs(frame_d.pages.class.body.children or {}) do
        if ch._tip_title == "Druid Specialization" then spec_c = ch end
    end
    check(spec_c ~= nil and spec_c.val_txt, "G2 druid_spec: the spec cycle exists")
    if spec_c then
        spec_c.scripts.OnClick(spec_c)
        eq(db_druid.druid_spec, "cat", "G2 druid_spec: auto(fallback) -> cat on click")
    end
    local core_btn = find_button_by_text(frame_d.pages.overview, "Forever Core")
    check(core_btn ~= nil, "G3 hud-preset: the core preset button exists on classic")
    if core_btn then
        core_btn.scripts.OnClick(core_btn)
        eq(db_druid.hud_show_claw, true, "G3 hud-preset: classic core falls back to bleed_core and writes hud_show_<key>")
        eq(db_druid.hud_show_rip, true, "G3 hud-preset: the fallback template writes every slot")
        eq(rawget(db_druid, "hud_forever_show_claw"), nil, "G3 hud-preset: classic writes never touch the Forever namespace")
        eq(db_druid.hud_icon_size, 40, "G3 hud-preset: the fallback template applies its layout fields")
    end
    -- A druid class-color swatch round-trips through this sandbox's picker.
    local maul_c = nil
    for _, ch in ipairs(frame_d.pages.class.body.children or {}) do
        if ch.swatch and ch._tip_title == "Maul Swing Color" then maul_c = ch end
    end
    check(maul_c ~= nil, "sandbox2: druid Maul Swing Color swatch exists")
    if maul_c then
        maul_c.scripts.OnClick(maul_c)
        eq(env_druid._picker_opens, 1, "sandbox2: druid swatch opens its picker exactly once")
        check(env_druid._picker_info ~= nil and env_druid._picker_info.swatchFunc ~= nil,
            "sandbox2: druid picker info carries swatchFunc")
        if env_druid._picker_info then env_druid._picker_info.swatchFunc() end
        eq(db_druid.maul_color and db_druid.maul_color[1], 128,
            "sandbox2: druid picker writes maul_color (0.5 -> 128, 0-255 domain)")
    end
    check(D2 ~= nil, "sandbox2: druid dashboard built")
    eq(ST_druid.player_class, "DRUID", "sandbox2: druid sandbox boots as DRUID on a classic family")
end

do
    -- SHAMAN: nested weave_families toggles + filler-shock cycle.
    local db_shaman = {
        mainhand = { enabled = true }, offhand = { enabled = true }, ranged = { enabled = true },
    }
    local _, frame_s = boot_dashboard("SHAMAN", "ERA", db_shaman, { HUD_SLOTS = {} })
    local function shaman_card(title)
        for _, ch in ipairs(frame_s.pages.class.body.children or {}) do
            if ch.title and ch.title.text == title then return ch end
        end
        return nil
    end
    local lb = shaman_card("Weave: Lightning Bolt")
    check(lb ~= nil, "G2 weave_families: the LB family toggle exists")
    if lb then
        lb:Sync()
        check(state_is_on(lb), "G2 weave_families: absent weave_families renders ON (consumer nil-safe)")
        lb.scripts.OnClick(lb)
        check(type(db_shaman.weave_families) == "table" and db_shaman.weave_families.LB == false,
            "G2 weave_families: click writes weave_families.LB=false into the nested table")
        lb.scripts.OnClick(lb)
        eq(db_shaman.weave_families.LB, true, "G2 weave_families: second click writes LB=true")
    end
    local shock_c = nil
    for _, ch in ipairs(frame_s.pages.class.body.children or {}) do
        if ch._tip_title == "Shock Filler" then shock_c = ch end
    end
    check(shock_c ~= nil, "G1 guide_filler_shock: the Shock Filler cycle exists")
    if shock_c then
        shock_c.scripts.OnClick(shock_c)
        eq(db_shaman.guide_filler_shock, "frost", "G1 guide_filler_shock: earth(fallback) -> frost on click")
    end
end

do
    -- PALADIN: B-only twist toggles (== true gates, no shipped defaults) and
    -- the success-glow duration slider.
    local db_pal = {
        mainhand = { enabled = true }, offhand = { enabled = true }, ranged = { enabled = true },
        twist_success_glow_duration = 0.4,
    }
    local _, frame_p = boot_dashboard("PALADIN", "ERA", db_pal, { HUD_SLOTS = {} })
    local function paladin_card(title)
        for _, ch in ipairs(frame_p.pages.class.body.children or {}) do
            if ch.title and ch.title.text == title then return ch end
        end
        return nil
    end
    local score_t = paladin_card("Twist Score Badge")
    check(score_t ~= nil, "G1 twist_score_enabled: the toggle exists")
    if score_t then
        score_t.scripts.OnClick(score_t)
        eq(db_pal.twist_score_enabled, true, "G1 twist_score_enabled: nil renders OFF, click writes true")
        score_t.scripts.OnClick(score_t)
    end
    local lust_t = paladin_card("Lust Twist Override")
    check(lust_t ~= nil, "G1 twist_lust_override_enabled: the toggle exists")
    if lust_t then
        lust_t.scripts.OnClick(lust_t)
        eq(db_pal.twist_lust_override_enabled, true, "G1 twist_lust_override_enabled: click writes true")
        lust_t.scripts.OnClick(lust_t)
    end
    local glow_s = nil
    for _, ch in ipairs(frame_p.pages.class.body.children or {}) do
        if ch._tip_title == "Success Glow Duration" then glow_s = ch end
    end
    check(glow_s ~= nil and glow_s.slider, "G1 twist_success_glow_duration: the slider exists")
    if glow_s then
        glow_s.slider:SetValue(1.2)
        approx(db_pal.twist_success_glow_duration, 1.2, "G1 twist_success_glow_duration: slider round-trips seconds")
    end
end

do
    -- DIAG PANE (2.2.8): live copyable Diagnostics surface over the single-source
    -- builder. Pins: the EditBox holds build_diag_text output (sentinel via the
    -- collect_lines seam), the 0.5s throttle rebuilds once per interval only while
    -- the dashboard is shown with Diagnostics active and auto-refresh is on, a
    -- focused EditBox is never rebuilt under the caret, Copy focuses + highlights,
    -- Refresh forces a rebuild while paused, and Print to Chat still routes.
    D.select_tab("diag")
    local pane_page = frame.pages.diag
    check(pane_page.diag_edit ~= nil, "diag-pane: the copyable EditBox exists on the Diagnostics page")
    check(pane_page.diag_pane ~= nil and pane_page.diag_stamp ~= nil
        and pane_page.diag_copy_btn ~= nil and pane_page.diag_refresh_btn ~= nil
        and pane_page.diag_auto_box ~= nil, "diag-pane: pane state, stamp, buttons and checkbox exist")
    eq(D.DIAG_PANE_INTERVAL, 0.5, "diag-pane: the throttle interval is exposed as 0.5s")
    local edit = pane_page.diag_edit
    eq(edit.multi_line, true, "diag-pane: the EditBox is multiline")
    check(type(edit.text) == "string" and edit.text:find("DIAG_COLLECT_SENTINEL", 1, true) ~= nil,
        "diag-pane: the EditBox holds the collect_lines builder output verbatim")
    check(edit.text:find("forever_diag=ok", 1, true) ~= nil,
        "diag-pane: the runtime section still renders above the builder output")

    local orig_build = D.build_diag_text
    local builds = 0
    D.build_diag_text = function(cur_st)
        builds = builds + 1
        return orig_build(cur_st)
    end
    local function tick(sec)
        pane_page.scripts.OnUpdate(pane_page, sec)
    end
    check(type(pane_page.scripts.OnUpdate) == "function", "diag-pane: the page tick seam exists")

    local before = builds
    tick(0.2)
    tick(0.2)
    eq(builds, before, "diag-pane throttle: two sub-interval ticks rebuild nothing")
    tick(0.2)
    eq(builds, before + 1, "diag-pane throttle: crossing 0.5s rebuilds exactly once")
    tick(0.2)
    tick(0.2)
    eq(builds, before + 1, "diag-pane throttle: the interval re-arms after a rebuild")

    D.select_tab("overview")
    before = builds
    tick(1.0)
    eq(builds, before, "diag-pane: a hidden Diagnostics tab rebuilds nothing")
    D.select_tab("diag")

    pane_page.diag_auto_box.scripts.OnClick(pane_page.diag_auto_box)
    eq(pane_page.diag_pane.auto, false, "diag-pane: the checkbox pauses auto-refresh")
    before = builds
    tick(1.0)
    tick(1.0)
    eq(builds, before, "diag-pane: paused ticks rebuild nothing")
    check(pane_page.diag_stamp.text ~= nil
        and pane_page.diag_stamp.text:find("(paused)", 1, true) ~= nil,
        "diag-pane: the stamp shows the paused state")
    pane_page.diag_refresh_btn.scripts.OnClick(pane_page.diag_refresh_btn)
    eq(builds, before + 1, "diag-pane: Refresh forces a rebuild while paused")
    pane_page.diag_auto_box.scripts.OnClick(pane_page.diag_auto_box)
    eq(pane_page.diag_pane.auto, true, "diag-pane: the checkbox resumes auto-refresh")

    pane_page.diag_copy_btn.scripts.OnClick(pane_page.diag_copy_btn)
    eq(edit.focused, true, "diag-pane copy: Copy focuses the EditBox")
    check(edit.highlight_args ~= nil and edit.highlight_args[1] == 0,
        "diag-pane copy: Copy highlights from the start")
    edit.highlight_count = 0
    edit.scripts.OnEditFocusGained(edit)
    eq(edit.highlight_count, 1, "diag-pane copy: focusing the EditBox selects all text")

    before = builds
    tick(1.0)
    eq(builds, before, "diag-pane: a focused EditBox is not rebuilt under the caret")
    edit.focused = false
    tick(1.0)
    eq(builds, before + 1, "diag-pane: blurring the EditBox resumes auto-refresh")

    D.hide()
    before = builds
    tick(1.0)
    eq(builds, before, "diag-pane: a hidden dashboard rebuilds nothing")
    D.show(ST)
    D.select_tab("diag")

    local chat_btn_found = nil
    for _, ch in ipairs(pane_page.children or {}) do
        if ch.txt and ch.txt.text == "Print to Chat" then
            chat_btn_found = ch
        end
    end
    check(chat_btn_found ~= nil, "diag-pane: the Print to Chat button still exists")
    if chat_btn_found then
        chat_btn_found.scripts.OnClick(chat_btn_found)
        eq(diag_menu_arg, "diag", "diag-pane: Print to Chat still routes open_menu('diag')")
    end
    D.build_diag_text = orig_build
end

--=========================================================================================
-- 12) 2.2.8 dash-styling wave: whats_new data + gate controller, section
-- headers with descriptions, slider progress/edit/wheel/reset deltas, exit
-- fade + tab crossfade + Stop door, What's New popup E2E, Overview
-- motion/popup toggles, and main.lua door/trigger source pins (the door
-- itself lives in main.lua, which this sandbox cannot load; its gate is
-- pinned by position + the toggle round-trip below).
--=========================================================================================
do
    local WN = st.whats_new
    check(type(WN) == "table", "whatsnew: whats_new.lua registers st.whats_new")
    eq(WN.releases[1].version, "2.3.5", "whatsnew data: newest entry is the shipped 2.3.5")
    eq(WN.releases[1].pending, false, "whatsnew data: newest entry shipped (pending = false after the release flip)")
    eq(WN.releases[1].date, "2026-12", "whatsnew data: newest entry carries the release-flip date (not in-development)")
    eq(WN.releases[1].summary:find("In development: ", 1, true), nil, "whatsnew data: newest entry summary prefix stripped at release flip")
    eq(WN.resolve_release("2.3.1").version, "2.3.1", "whatsnew data: exact version match wins over the newest entry")
    eq(WN.resolve_release("2.3.1").pending, false, "whatsnew data: resolve_release(2.3.1) returns the flipped entry")
    eq(WN.resolve_release("2.3.1").version, "2.3.1", "whatsnew data: 2.3.1 resolves once shipped")
    eq(WN.resolve_release("9.9.9").version, "2.3.5", "whatsnew data: unknown version falls back to newest entry")
    local tag_ok = true
    local shapes_ok = true
    for _, rel in ipairs(WN.releases) do
        if type(rel.headline) ~= "string" or rel.headline == "" or type(rel.summary) ~= "string" or rel.summary == ""
            or type(rel.items) ~= "table" or #rel.items < 3 then
            shapes_ok = false
        end
        for _, it in ipairs(rel.items or {}) do
            if it.tag ~= "NEW" and it.tag ~= "UI-UX" and it.tag ~= "FIX" and it.tag ~= "PERF" then tag_ok = false end
            if type(it.title) ~= "string" or it.title == "" or type(it.desc) ~= "string" or it.desc == "" then
                shapes_ok = false
            end
        end
    end
    check(shapes_ok, "whatsnew data: every release has headline/summary and >=3 complete items")
    check(tag_ok, "whatsnew data: every item tag is inside the popup palette set")
    check(table.concat(WN.useful_lines, "\n"):find("/st diag", 1, true) ~= nil,
        "whatsnew data: useful-info lines include /st diag")

    -- Version-gate matrix (pure).
    local prof = {}
    eq(WN.should_show(prof, "2.2.7"), true, "whatsnew gate: unseen release shows")
    eq(WN.should_show(nil, "2.2.7"), false, "whatsnew gate: nil profile never shows")
    eq(WN.should_show(prof, nil), false, "whatsnew gate: nil version never shows")
    rawset(prof, "whats_new_seen_version", "2.2.7")
    eq(WN.should_show(prof, "2.2.7"), false, "whatsnew gate: seen current version suppresses")
    rawset(prof, "whats_new_seen_version", "2.2.6")
    eq(WN.should_show(prof, "2.2.7"), true, "whatsnew gate: seen older version shows again")
    rawset(prof, "show_whats_new", false)
    eq(WN.should_show(prof, "2.2.7"), false, "whatsnew gate: toggle off suppresses permanently")
    -- Release-flip gate (2.2.8): a profile stamped with the previous release
    -- sees the new release exactly once, then suppresses.
    local upgraded = { whats_new_seen_version = "2.2.7" }
    eq(WN.should_show(upgraded, "2.2.8"), true, "whatsnew gate: stored 2.2.7 seen shows 2.2.8 once")
    WN.mark_seen(upgraded, "2.2.8")
    eq(WN.should_show(upgraded, "2.2.8"), false, "whatsnew gate: 2.2.8 stamp suppresses thereafter")

    -- Login controller: stamp-before-show, combat deferral + regen flush,
    -- force semantics (bypasses gate + combat, per TacoTip), session latch.
    local function fake_owner(profile)
        return { addon_version = "2.2.8", db = { profile = profile or {} } }
    end
    local show_calls, stamped_at_show = 0, nil
    local function fake_show(s)
        show_calls = show_calls + 1
        stamped_at_show = rawget(s.db.profile, "whats_new_seen_version")
        return true
    end
    local combat = false
    local deps = { in_combat = function() return combat end, show = fake_show }
    local o1 = fake_owner()
    eq(WN.try_show(o1, deps), "shown", "whatsnew login: unseen + peaceful shows")
    eq(stamped_at_show, "2.2.8", "whatsnew login: seen stamped BEFORE show runs")
    eq(rawget(o1.db.profile, "whats_new_seen_version"), "2.2.8", "whatsnew login: stamp persists after show")

    local o2 = fake_owner()
    combat = true
    show_calls = 0
    eq(WN.try_show(o2, deps), "deferred", "whatsnew login: combat defers instead of dropping")
    eq(o2._whats_new_pending, true, "whatsnew login: deferral latches pending")
    eq(rawget(o2.db.profile, "whats_new_seen_version"), nil, "whatsnew login: deferral does NOT stamp")
    eq(WN.flush_pending(o2, deps), "deferred", "whatsnew login: flush under combat re-defers")
    combat = false
    eq(WN.flush_pending(o2, deps), "shown", "whatsnew login: regen flush shows the deferred popup")
    eq(o2._whats_new_pending, false, "whatsnew login: flush clears pending")
    eq(show_calls, 1, "whatsnew login: deferred popup shows exactly once")
    eq(WN.flush_pending(o2, deps), "skipped", "whatsnew login: second flush is a no-op")

    local o3 = fake_owner({ show_whats_new = false })
    eq(WN.try_show(o3, deps), "skipped", "whatsnew login: toggle off skips auto-show")
    combat = true
    eq(WN.try_show(o3, { in_combat = deps.in_combat, show = fake_show, force = true }), "shown",
        "whatsnew login: force bypasses toggle + combat (manual reopen semantics)")
    combat = false

    local o4 = fake_owner()
    local timer_delay, timer_fn = nil, nil
    local sdeps = {
        after = function(d, fn) timer_delay = d; timer_fn = fn end,
        in_combat = function() return false end,
        show = fake_show,
    }
    eq(WN.schedule_login(o4, sdeps), "scheduled", "whatsnew schedule: unseen release schedules the login timer")
    eq(timer_delay, 2, "whatsnew schedule: 2s deferral after world entry")
    eq(WN.schedule_login(o4, sdeps), "skipped", "whatsnew schedule: once-per-session latch holds")
    timer_fn()
    eq(rawget(o4.db.profile, "whats_new_seen_version"), "2.2.8", "whatsnew schedule: timer fire shows + stamps")
    eq(WN.schedule_login(fake_owner({ whats_new_seen_version = "2.2.8" }), sdeps), "skipped",
        "whatsnew schedule: seen current version never schedules")
    local o6 = fake_owner()
    eq(WN.schedule_login(o6, {}), "skipped", "whatsnew schedule: missing timer seam skips")
    eq(o6._whats_new_login_scheduled, nil, "whatsnew schedule: skip leaves the latch unset for a retry")

    -- Section headers (bands + descriptions) where sections exist.
    local function band_counts(tab)
        local bands, descs = 0, 0
        for _, ch in ipairs(page_children(tab)) do
            if ch._section_header then
                bands = bands + 1
                if type(ch._section_desc) == "string" and ch._section_desc ~= "" then descs = descs + 1 end
            end
        end
        return bands, descs
    end
    local hb, hd = band_counts("hud")
    eq(hb, 6, "headers: HUD page sections are bands (3 ability + 3 styling)")
    eq(hd, 6, "headers: every HUD section band carries a one-line description")
    local bb, bd = band_counts("bars")
    eq(bb, 2, "headers: Bars page tuning/global sections are bands")
    eq(bd, 2, "headers: Bars section bands carry descriptions")
    local cb = band_counts("class")
    eq(cb, 1, "headers: Class page section is a band")
    local db2, dd2 = band_counts("design")
    eq(db2, 2, "headers: Design page sections are bands")
    eq(dd2, 2, "headers: Design section bands carry descriptions")

    -- Slider deltas on the Primary Bar Width card (default wired: 275).
    check(width_card.slider.fill ~= nil and width_card.slider.fill.kind == "StatusBar",
        "slider: progress fill is a StatusBar widget (not the manual texture strip)")
    eq(width_card.slider.fill.sb_texture, "Interface\\Buttons\\WHITE8X8", "slider: StatusBar fill texture set")
    width_card.slider:SetValue(310)
    eq(class_db.ranged.bar_width, 310, "slider: drag path still writes through the setter")
    eq(width_card.slider.fill.value, 310, "slider: StatusBar fill value tracks the slider value")
    check(width_card.val_edit ~= nil, "slider: inline numeric EditBox exists")
    width_card.val_edit:SetText("400")
    width_card.val_edit.scripts.OnEnterPressed(width_card.val_edit)
    eq(class_db.ranged.bar_width, 400, "slider edit: typed 400 commits through the setter")
    width_card.val_edit:SetText("9999 px")
    width_card.val_edit.scripts.OnEnterPressed(width_card.val_edit)
    eq(class_db.ranged.bar_width, 450, "slider edit: typed value clamps to max")
    width_card.val_edit:SetText("abc")
    width_card.val_edit.scripts.OnEnterPressed(width_card.val_edit)
    eq(class_db.ranged.bar_width, 450, "slider edit: unparseable text writes nothing")
    check(width_card.val_edit.text:find("450", 1, true) ~= nil, "slider edit: unparseable entry reverts to the stored value")
    width_card.val_edit.focused = true
    width_card.val_edit:SetText("123")
    width_card:Sync()
    eq(width_card.val_edit.text, "123", "slider edit: Sync never overwrites a focused box")
    width_card.val_edit.focused = false
    width_card:Sync()
    eq(width_card.val_edit.text, "450 px", "slider edit: Sync restores the formatted value after blur")

    env.IsShiftKeyDown = function() return false end
    width_card.slider.scripts.OnMouseWheel(width_card.slider, -1)
    eq(class_db.ranged.bar_width, 445, "slider wheel: -1 steps down by one step")
    env.IsShiftKeyDown = function() return true end
    width_card.slider.scripts.OnMouseWheel(width_card.slider, 1)
    eq(class_db.ranged.bar_width, 450, "slider wheel: Shift multiplies the step (445+25 clamps to 450)")
    env.IsShiftKeyDown = function() return false end

    check(width_card._reset_dot ~= nil and width_card._reset_dot.shown == true,
        "slider dot: modified-from-default shows the dot")
    width_card.slider.scripts.OnMouseUp(width_card.slider, "RightButton")
    eq(class_db.ranged.bar_width, 275, "slider reset: right-click restores the wired default")
    check(width_card._reset_dot.shown == false, "slider dot: value at default hides the dot")
    check(type(width_card.slider.scripts.OnMouseUp) == "function",
        "slider reset: wired slider registers the legal OnMouseUp handler")
    -- Mock fidelity (repair 2026-12-14): the mock now raises like the client
    -- on handler names the widget type does not support, so the shipped
    -- OnMouseButtonUp bug class fails offline instead of passing silently.
    local bad_ok, bad_err = pcall(function() width_card.slider:SetScript("OnMouseButtonUp", function() end) end)
    check(not bad_ok and tostring(bad_err):find("bad argument #2", 1, true) ~= nil,
        "mock fidelity: SetScript rejects OnMouseButtonUp on a Slider like the client")
    local bad2_ok = pcall(function() width_card.slider:SetScript("OnClick", function() end) end)
    check(not bad2_ok, "mock fidelity: SetScript rejects OnClick on a Slider (widget-type script set)")
    local unwired = nil
    for _, ch in ipairs(page_children("design")) do
        if ch.slider and ch._tip_title == "Practice Weapon Speed" then unwired = ch end
    end
    check(unwired ~= nil and unwired.slider.scripts.OnMouseUp == nil,
        "slider reset: sliders without a wired default expose no reset handler")

    -- Animations: entrance stop-cancel, tab crossfade, exit fade lifecycle,
    -- stale-finish immunity, drag-stop, hidden guard, instant fallback.
    local anim_calls, stop_calls = {}, 0
    ST.animate_frame = function(_, f, name, opts)
        anim_calls[#anim_calls + 1] = { frame = f, name = name, opts = opts }
        return true
    end
    ST.animate_frame_stop = function() stop_calls = stop_calls + 1; return true end
    D.show(ST)
    check(stop_calls >= 1, "anim: D.show cancels any in-flight animation via the Stop door")
    eq(anim_calls[#anim_calls].name, "fadeIn", "anim: dashboard entrance still fadeIn 0.25")
    local n0 = #anim_calls
    D.select_tab("bars")
    eq(#anim_calls, n0 + 1, "anim: tab switch fades the incoming page")
    eq(anim_calls[#anim_calls].name, "fadeIn", "anim: tab crossfade is alpha-only fadeIn")
    eq(anim_calls[#anim_calls].opts.duration, 0.15, "anim: tab crossfade runs 0.15s")
    eq(anim_calls[#anim_calls].frame, frame.pages.bars, "anim: tab crossfade targets the incoming page")
    n0 = #anim_calls
    eq(D.hide(ST), true, "anim: D.hide starts the exit fade")
    eq(#anim_calls, n0 + 1, "anim: exit fade recorded")
    local exit_call = anim_calls[#anim_calls]
    eq(exit_call.name, "fadeOutDown", "anim: exit uses fadeOutDown")
    eq(exit_call.opts.duration, 0.16, "anim: exit fade runs 0.16s")
    check(frame:IsShown(), "anim: frame stays visible until the exit finish")
    D.show(ST)
    check(frame:IsShown(), "anim: re-show during exit keeps the frame visible")
    exit_call.opts.onFinished(frame)
    check(frame:IsShown(), "anim: stale exit onFinished cannot hide a re-shown frame")
    eq(D.hide(ST), true, "anim: second hide starts a fresh exit")
    anim_calls[#anim_calls].opts.onFinished(frame)
    check(not frame:IsShown(), "anim: exit onFinished hides the frame (no strand)")
    local stops_before = stop_calls
    frame.scripts.OnDragStart(frame)
    check(stop_calls > stops_before, "anim: drag start cancels animation via the Stop door")
    n0 = #anim_calls
    D.select_tab("hud")
    eq(#anim_calls, n0, "anim: hidden dashboard tab switch does not fade (hidden-frame guard)")
    ST.animate_frame = nil
    D.show(ST)
    check(frame:IsShown(), "anim fallback: show works without the door")
    eq(D.hide(ST), true, "anim fallback: hide reports true")
    check(not frame:IsShown(), "anim fallback: instant hide when the door cannot animate")
    ST.animate_frame_stop = nil

    -- What's New popup E2E against the real dashboard builder.
    ST.db.profile.whats_new_seen_version = nil
    ST.db.profile.show_whats_new = nil
    eq(D.get_whats_new_frame(), nil, "whatsnew popup: frame is lazy (absent before first show)")
    eq(D.show_whats_new(ST, false), true, "whatsnew popup: unseen release shows via the login path")
    local wn = D.get_whats_new_frame()
    check(wn ~= nil and wn:IsShown(), "whatsnew popup: frame shown")
    check(wn._wn_hero_headline.text:find("2.3.5", 1, true) ~= nil,
        "whatsnew popup: hero renders the CURRENT version entry (2.2.8 fixture falls back to newest)")
    eq(ST.db.profile.whats_new_seen_version, "2.2.8", "whatsnew popup: seen version stamped on show")
    local in_special = false
    for _, n in ipairs(env.UISpecialFrames) do
        if n == "SwedgeTimerWhatsNewFrame" then in_special = true end
    end
    check(in_special, "whatsnew popup: registered in UISpecialFrames (ESC closes)")
    eq(#wn._wn_chips, 5, "whatsnew popup: one version chip per release entry")
    check(#wn._wn_pool >= 8, "whatsnew popup: pooled item cards cover the largest entry")
    check(wn._wn_pool[1]:IsShown() and wn._wn_pool[1].title_fs.text ~= "",
        "whatsnew popup: first pooled item card renders title text")
    check(wn._wn_useful_fs.text:find("/st diag", 1, true) ~= nil,
        "whatsnew popup: useful-info block lists the diag copy hint")
    eq(D.show_whats_new(ST, false), false, "whatsnew gate: seen version suppresses a second auto-show")
    eq(D.show_whats_new(ST, true), true, "whatsnew gate: force reopens manually")
    ST.db.profile.show_whats_new = false
    ST.db.profile.whats_new_seen_version = "2.2.6"
    eq(D.show_whats_new(ST, false), false, "whatsnew gate: toggle off suppresses auto-show")
    eq(D.show_whats_new(ST, true), true, "whatsnew gate: force bypasses the toggle (explicit reopen)")
    ST.db.profile.show_whats_new = nil
    wn._wn_chips[1].btn.scripts.OnClick(wn._wn_chips[1].btn)
    check(wn._wn_hero_headline.text:find("2.3.5", 1, true) ~= nil,
        "whatsnew popup: chip renders the shipped 2.3.5 entry")
    check(wn._wn_subtitle.text:find("in development", 1, true) == nil,
        "whatsnew popup: shipped entry carries no in-development label")
    check(wn._wn_subtitle.text:find("SwedgeTimer v2.3.5", 1, true) ~= nil,
        "whatsnew popup: subtitle shows the shipped version cleanly")
    check(wn._wn_auto_box:GetChecked() == true, "whatsnew popup: footer checkbox reflects profile (nil = on)")
    wn._wn_auto_box.scripts.OnClick(wn._wn_auto_box)
    eq(ST.db.profile.show_whats_new, false, "whatsnew popup: footer checkbox writes show_whats_new=false")
    wn._wn_auto_box.scripts.OnClick(wn._wn_auto_box)
    eq(ST.db.profile.show_whats_new, true, "whatsnew popup: footer checkbox writes true again")
    ST.db.profile.show_whats_new = nil
    wn._wn_got_btn.scripts.OnClick(wn._wn_got_btn)
    check(not wn:IsShown(), "whatsnew popup: Got It closes the popup")
    check(frame.footer_btns.whats_new ~= nil, "whatsnew footer: dashboard footer button exists")
    frame.footer_btns.whats_new.scripts.OnClick(frame.footer_btns.whats_new)
    check(wn:IsShown(), "whatsnew footer: footer button forces the popup open")
    wn._wn_dash_btn.scripts.OnClick(wn._wn_dash_btn)
    check(not wn:IsShown() and frame:IsShown(),
        "whatsnew popup: Open Dashboard closes the popup and opens the dashboard")

    -- Overview reduced-motion + What's New toggles (profile round-trip).
    local ov = frame.overview_toggles
    check(ov ~= nil and ov.animate_ui ~= nil and ov.show_whats_new ~= nil,
        "overview toggles: Animate UI + Show What's New cards exist")
    eq(ST.db.profile.animate_ui, nil, "overview: animate_ui starts nil (house default on)")
    check(ov.animate_ui.state_txt.text:find("38d16aON", 1, true) ~= nil,
        "overview: Animate UI renders ON while nil")
    ov.animate_ui.scripts.OnClick(ov.animate_ui)
    eq(ST.db.profile.animate_ui, false, "overview: Animate UI click writes animate_ui=false")
    check(ov.animate_ui.state_txt.text:find("8b93a6OFF", 1, true) ~= nil,
        "overview: Animate UI renders OFF")
    ov.animate_ui.scripts.OnClick(ov.animate_ui)
    eq(ST.db.profile.animate_ui, true, "overview: Animate UI second click writes true")
    ov.show_whats_new.scripts.OnClick(ov.show_whats_new)
    eq(ST.db.profile.show_whats_new, false, "overview: Show What's New click writes false")
    ov.show_whats_new.scripts.OnClick(ov.show_whats_new)
    eq(ST.db.profile.show_whats_new, true, "overview: Show What's New second click restores")

    -- Steer follow-throughs (orchestrator reconcile): the hunter pet-low
    -- badge + threshold and the power-bar spell-cost segment both shipped
    -- consumer-first with no reachable surface. Each paints only in its
    -- trigger state, so both ship default ON; getters mirror the consumer
    -- gates exactly (pet-low will flip to ~= false with its preset true;
    -- costseg stays == true).
    local petlow = find_card_by_title("class", "Pet Low Warning")
    check(petlow ~= nil, "steer pet-low: dashboard toggle exists beside the BW/Frenzy badges")
    if petlow then
        class_db.hunter_pet_low_badge_enabled = true -- materialized shipped default
        petlow:Sync()
        check(petlow.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "steer pet-low: shipped default true renders ON")
        petlow.scripts.OnClick(petlow)
        eq(class_db.hunter_pet_low_badge_enabled, false,
            "steer pet-low: click writes hunter_pet_low_badge_enabled=false")
        petlow.scripts.OnClick(petlow)
        eq(class_db.hunter_pet_low_badge_enabled, true, "steer pet-low: second click writes true")
    end
    local petlow_slider = nil
    for _, ch in ipairs(page_children("class")) do
        if ch.slider and ch._tip_title == "Pet Low Threshold" then petlow_slider = ch end
    end
    check(petlow_slider ~= nil, "steer pet-low: threshold slider exists on Class & Guide")
    if petlow_slider then
        class_db.hunter_pet_low_threshold = 0.25
        petlow_slider:Sync()
        eq(petlow_slider.slider.value, 25, "steer pet-low: stored fraction 0.25 displays as 25")
        petlow_slider.slider:SetValue(30)
        approx(class_db.hunter_pet_low_threshold, 0.3, "steer pet-low: slider 30 writes fraction 0.3")
        petlow_slider.slider.scripts.OnMouseUp(petlow_slider.slider, "RightButton")
        approx(class_db.hunter_pet_low_threshold, 0.5,
            "steer pet-low: right-click reset restores the 0.5 consumer default")
        class_db.hunter_pet_low_threshold = nil
        petlow_slider:Sync()
        eq(petlow_slider.slider.value, 50, "steer pet-low: absent threshold displays the 0.5 default")
    end
    -- Hunter reminders follow-through (feed + ammo badges, shipped-on
    -- nil-safe consumers; generic == true dashboard getters are truthful
    -- once the shipped preset defaults materialize).
    local feed_card = find_card_by_title("class", "Pet Feed Warning")
    check(feed_card ~= nil, "steer feed: Pet Feed Warning toggle exists beside Pet Low Warning")
    if feed_card then
        class_db.hunter_pet_feed_badge_enabled = true -- materialized shipped default
        feed_card:Sync()
        check(feed_card.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "steer feed: shipped default true renders ON")
        feed_card.scripts.OnClick(feed_card)
        eq(class_db.hunter_pet_feed_badge_enabled, false, "steer feed: click writes hunter_pet_feed_badge_enabled=false")
        feed_card.scripts.OnClick(feed_card)
        eq(class_db.hunter_pet_feed_badge_enabled, true, "steer feed: second click writes true")
    end
    local ammo_card = find_card_by_title("class", "Ammo Badge")
    check(ammo_card ~= nil, "steer ammo: Ammo Badge toggle exists beside Pet Feed Warning")
    if ammo_card then
        class_db.hunter_ammo_badge_enabled = true -- materialized shipped default
        ammo_card:Sync()
        check(ammo_card.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "steer ammo: shipped default true renders ON")
        ammo_card.scripts.OnClick(ammo_card)
        eq(class_db.hunter_ammo_badge_enabled, false, "steer ammo: click writes hunter_ammo_badge_enabled=false")
        ammo_card.scripts.OnClick(ammo_card)
        eq(class_db.hunter_ammo_badge_enabled, true, "steer ammo: second click writes true")
    end
    local ammo_slider = nil
    for _, ch in ipairs(page_children("class")) do
        if ch.slider and ch._tip_title == "Ammo Low Threshold" then ammo_slider = ch end
    end
    check(ammo_slider ~= nil, "steer ammo: threshold slider exists on Class & Guide")
    if ammo_slider then
        eq(ammo_slider.slider.min_v, 0, "steer ammo: slider min 0 stays in the consumer-accepted domain (>= 0)")
        eq(ammo_slider.slider.max_v, 1000, "steer ammo: slider max 1000 (consumer accepts any >= 0, floored)")
        class_db.hunter_ammo_low_threshold = 250
        ammo_slider:Sync()
        eq(ammo_slider.slider.value, 250, "steer ammo: stored 250 displays as 250")
        ammo_slider.slider:SetValue(120)
        eq(class_db.hunter_ammo_low_threshold, 120, "steer ammo: slider 120 writes the exact count 120")
        ammo_slider.slider.scripts.OnMouseUp(ammo_slider.slider, "RightButton")
        eq(class_db.hunter_ammo_low_threshold, 100, "steer ammo: right-click reset restores the 100 consumer default")
        class_db.hunter_ammo_low_threshold = nil
        ammo_slider:Sync()
        eq(ammo_slider.slider.value, 100, "steer ammo: absent threshold displays the 100 default")
        class_db.hunter_ammo_low_threshold = -5
        ammo_slider:Sync()
        eq(ammo_slider.slider.value, 100, "steer ammo: invalid negative displays the 100 default (consumer mirror)")
        class_db.hunter_ammo_low_threshold = nil
    end
    check(find_card_by_title("class", "Pet Feed Warning") ~= nil and find_card_by_title("class", "Ammo Badge") ~= nil,
        "steer reminders: both toggles live in the hunter Class & Guide section only")

    local costseg = find_card_by_title("bars", "Spell Cost Segment")
    check(costseg ~= nil, "steer costseg: Spell Cost Segment toggle exists beside the power-bar controls")
    if costseg then
        class_db.power_bar_costseg_enabled = nil
        costseg:Sync()
        check(costseg.state_txt.text:find("8b93a6OFF", 1, true) ~= nil,
            "steer costseg: unset renders OFF exactly like the == true consumer gate")
        costseg.scripts.OnClick(costseg)
        eq(class_db.power_bar_costseg_enabled, true, "steer costseg: click writes power_bar_costseg_enabled=true")
        costseg.scripts.OnClick(costseg)
        eq(class_db.power_bar_costseg_enabled, false, "steer costseg: second click writes false (segment hidden)")
        class_db.power_bar_costseg_enabled = true -- materialized shipped default
        costseg:Sync()
        check(costseg.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "steer costseg: shipped default true renders ON")
    end
    local pandemic = find_card_by_title("hud", "Pandemic Border Glow")
    check(pandemic ~= nil, "steer pandemic: Pandemic Border Glow toggle exists beside the aura rows")
    if pandemic then
        class_db.aura_icons_pandemic_glow = nil
        pandemic:Sync()
        check(pandemic.state_txt.text:find("38d16aON", 1, true) ~= nil,
            "steer pandemic: nil renders ON exactly like the ~= false consumer")
        pandemic.scripts.OnClick(pandemic)
        eq(class_db.aura_icons_pandemic_glow, false, "steer pandemic: click writes aura_icons_pandemic_glow=false")
        pandemic.scripts.OnClick(pandemic)
        eq(class_db.aura_icons_pandemic_glow, true, "steer pandemic: second click writes true")
    end
    local presets_src = assert(io.open(ROOT .. "config_presets.lua")):read("*a")
    check(presets_src:find("hunter_pet_low_badge_enabled = true", 1, true) ~= nil,
        "steer pet-low: preset ships hunter_pet_low_badge_enabled = true")
    check(presets_src:find("power_bar_costseg_enabled = true", 1, true) ~= nil,
        "steer costseg: preset ships power_bar_costseg_enabled = true (shared class_defaults)")
    check(presets_src:find("aura_icons_pandemic_glow = true", 1, true) ~= nil,
        "steer pandemic: preset ships aura_icons_pandemic_glow = true (shared class_defaults aura block)")
    check(presets_src:find("hunter_pet_feed_badge_enabled = true", 1, true) ~= nil,
        "steer feed: preset ships hunter_pet_feed_badge_enabled = true (HUNTER defaults)")
    check(presets_src:find("hunter_ammo_badge_enabled = true", 1, true) ~= nil,
        "steer ammo: preset ships hunter_ammo_badge_enabled = true (HUNTER defaults)")
    check(presets_src:find("hunter_ammo_low_threshold = 100", 1, true) ~= nil,
        "steer ammo: preset ships hunter_ammo_low_threshold = 100 (HUNTER defaults)")
    local function preset_occurrences(needle)
        local n, init = 0, 1
        while true do
            local s = presets_src:find(needle, init, true)
            if not s then return n end
            n = n + 1
            init = s + 1
        end
    end
    eq(preset_occurrences("hunter_pet_feed_badge_enabled = true"), 1,
        "steer feed: shipped exactly once (hunter-only, other classes unaffected)")
    eq(preset_occurrences("hunter_ammo_badge_enabled = true"), 1,
        "steer ammo: shipped exactly once (hunter-only, other classes unaffected)")
    eq(preset_occurrences("hunter_ammo_low_threshold = 100"), 1,
        "steer ammo threshold: shipped exactly once (hunter-only)")
    -- N7 (audit228 polish): all three generic Cast Bar toggle gets mirror the
    -- CB.enabled_for masters (class_enabled + profile enabled), so a card can
    -- never read ON while a master hides the bar.
    local dash_src = assert(io.open(ROOT .. "dashboard.lua")):read("*a")
    local function dash_occurrences(needle)
        local n, init = 0, 1
        while true do
            local s = dash_src:find(needle, init, true)
            if not s then return n end
            n = n + 1
            init = s + 1
        end
    end
    eq(dash_occurrences("d.class_enabled ~= false and (prof == nil or prof.enabled ~= false) and d.cast_bar_enabled"), 3,
        "N7 cast gets: all three Cast Bar toggles mirror the CB.enabled_for masters")

    -- main.lua door/trigger source pins (main.lua is not loadable in this
    -- sandbox; the gate position + wiring strings are the contract).
    local main_src = assert(io.open(ROOT .. "main.lua")):read("*a")
    local gate_pos = main_src:find("if not self:animate_ui_enabled() then", 1, true)
    local call_pos = main_src:find("pcall(LibAnimate.Animate", 1, true)
    check(gate_pos ~= nil and call_pos ~= nil and gate_pos < call_pos,
        "main door: reduced-motion gate runs before any LibAnimate call")
    check(main_src:find('rawget(profile, "animate_ui")', 1, true) ~= nil,
        "main door: gate reads animate_ui with rawget (AceDB '**' trap-safe)")
    check(main_src:find("function ST:animate_frame_stop", 1, true) ~= nil,
        "main door: sanctioned Stop door exists beside animate_frame")
    check(main_src:find("schedule_login", 1, true) ~= nil and main_src:find("flush_pending", 1, true) ~= nil,
        "main trigger: PEW schedules and REGEN_ENABLED flushes the login popup")
    check(main_src:find('"whatsnew"', 1, true) ~= nil, "main slash: /st whatsnew branch exists")
    local cfg_src = assert(io.open(ROOT .. "config.lua")):read("*a")
    check(cfg_src:find("animate_ui = true", 1, true) ~= nil and cfg_src:find("show_whats_new = true", 1, true) ~= nil,
        "config: animate_ui and show_whats_new ship default true")
end

print(string.format("%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/dashboard_state.lua")
