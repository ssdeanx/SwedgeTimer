--=========================================================================================
-- SwedgeTimer Standalone Dashboard (/st)
-- SwedgeTimer Crimson & Obsidian dark theme: lazy-built on first open, 6 sidebar tabs
-- (Overview / Bars & Power / Theme & Colors / HUD & Auras / Diagnostics / About),
-- hover tooltips on every control, live sliders, RGBA ColorPickerFrame swatches,
-- live bar preview, theme & HUD presets, and one-click AceConfig ("All Settings").
--=========================================================================================
local addon_name, st = ...
st = st or {}
st.addon_name = st.addon_name or addon_name

---@class STDashboardModule
local D = {}
st.dashboard = D

---@alias STDashValue boolean|number|string|table
local WHITE8X8 = "Interface\\Buttons\\WHITE8X8"
local LOGO_TEXTURE_PATH = "Interface\\AddOns\\SwedgeTimer\\Logo.tga"

-- Verified WoW class icons (wow_icon_search / wow_file_search FileDataIDs
-- 626008/626003/626000/626005/626006/625999, paths proven against the game
-- listfile). Used on the dashboard header, Overview and Class page headers so
-- each class has a clear identity. Unknown/custom classes simply get no icon.
local CLASS_ICON_TEXTURE = {
    WARRIOR = "Interface\\Icons\\classicon_warrior",
    PALADIN = "Interface\\Icons\\classicon_paladin",
    HUNTER  = "Interface\\Icons\\classicon_hunter",
    ROGUE   = "Interface\\Icons\\classicon_rogue",
    SHAMAN  = "Interface\\Icons\\classicon_shaman",
    DRUID   = "Interface\\Icons\\classicon_druid",
}

---@param class_token string
local function class_icon_texture(class_token)
    if type(class_token) ~= "string" then
        return nil
    end
    return CLASS_ICON_TEXTURE[string.upper(class_token)]
end

-- SwedgeTimer Neon Magenta & Electric Violet / Obsidian Theme (matching Logo.png)
local DASH_THEME = {
    windowBg      = { 0.068, 0.065, 0.088, 0.98 },
    headerBg      = { 0.050, 0.047, 0.068, 1.00 },
    sidebarBg     = { 0.058, 0.055, 0.078, 1.00 },
    cardBg        = { 0.095, 0.088, 0.125, 0.96 },
    cardHoverBg   = { 0.145, 0.098, 0.168, 0.98 },
    cardActiveBg  = { 0.220, 0.085, 0.245, 0.98 },
    inputBg       = { 0.044, 0.042, 0.058, 1.00 },
    trackBg       = { 0.055, 0.050, 0.075, 1.00 },
    borderSubtle  = { 0.200, 0.175, 0.265, 1.00 },
    borderCrimson = { 0.910, 0.212, 1.000, 1.00 }, -- #E836FF Logo Neon Magenta
    borderEmber   = { 0.561, 0.204, 0.918, 1.00 }, -- #8F34EA Logo Electric Violet
    borderEmerald = { 0.220, 0.820, 0.420, 1.00 },
    borderSteel   = { 0.420, 0.360, 0.560, 1.00 },
    crimson       = { 0.910, 0.212, 1.000 },
    ember         = { 0.561, 0.204, 0.918 },
    emerald       = { 0.220, 0.820, 0.420 },
}
D.THEME = DASH_THEME

D.TABS = {
    { key = "overview",   label = "Overview",       tip = "Session summary, HUD layout presets, and bar theme presets." },
    { key = "bars",       label = "Bars & Power",   tip = "Toggle swing hands, power bar, stance icon, and adjust bar dimensions." },
    { key = "appearance", label = "Theme & Colors", tip = "Live bar preview, RGBA color swatches, and scale controls." },
    { key = "hud",        label = "HUD & Auras",      tip = "Configure Main HUD, Trap/Tools, Utility Bar, and Aura rows." },
    { key = "class",      label = "Class & Guide",    tip = "Next-Action Guide and class-specific settings for your active class." },
    { key = "design",     label = "Design & Practice",tip = "Snap grid, Design Mode, and offline Practice Gym controls." },
    { key = "diag",       label = "Diagnostics",      tip = "Inspect live engine, hand, range, and Forever API diagnostics." },
    { key = "about",      label = "About",          tip = "Addon version, slash commands, and supported client families." },
}

local FAMILY_LABELS = {
    FOREVER = "WoW Forever (1.60.1)",
    ERA     = "Classic Era / SoD",
    TBC     = "TBC Anniversary",
    WRATH   = "Wrath / Titanforge",
    CATA    = "Cataclysm Classic",
    MISTS   = "Mists Classic",
    RETAIL  = "Retail / Midnight",
}

local dash_frame = nil
local active_tab = "overview"
local slider_seq = 0

local function get_addon()
    local ace = LibStub and LibStub("AceAddon-3.0", true)
    if type(ace) == "table" then
        ---@type function?
        local get_addon_fn = rawget(ace, "GetAddon")
        if type(get_addon_fn) == "function" then
            local ok, addon = pcall(get_addon_fn, ace, addon_name, true)
            if ok and type(addon) == "table" then
                return addon
            end
        end
    end
    return nil
end

---@param ST? table
---@return table?
local function get_class_db(ST)
    if not ST or type(ST) ~= "table" or type(ST.get_class_table) ~= "function" then
        return nil
    end
    local ok, tbl = pcall(ST.get_class_table, ST)
    if ok and type(tbl) == "table" then
        return tbl
    end
    return nil
end

---@param ST? table
---@param hand string
---@return table?
local function get_hand_db(ST, hand)
    if not ST or type(ST) ~= "table" or type(ST.get_hand_table) ~= "function" then
        return nil
    end
    local ok, tbl = pcall(ST.get_hand_table, ST, hand)
    if ok and type(tbl) == "table" then
        return tbl
    end
    return nil
end

---@param ST? table
---@return table?
local function get_profile(ST)
    if not ST or type(ST) ~= "table" or type(ST.db) ~= "table" or type(ST.db.profile) ~= "table" then
        return nil
    end
    return ST.db.profile
end

local function family_label()
    return FAMILY_LABELS[st.family] or tostring(st.family or "Unknown")
end

---@param tex table?
---@param c table?
local function set_tex_color(tex, c)
    if not tex or type(c) ~= "table" then
        return
    end
    -- Swatch/placeholder regions only: SetColorTexture REPLACES the region's
    -- texture (white square over any real icon), so prefer the vertex tint and
    -- fall back to the white placeholder texture only when no tint exists.
    if type(tex.SetVertexColor) == "function" then
        pcall(tex.SetVertexColor, tex, c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1)
    elseif type(tex.SetColorTexture) == "function" then
        pcall(tex.SetColorTexture, tex, c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1)
    elseif type(tex.SetTexture) == "function" then
        pcall(tex.SetTexture, tex, WHITE8X8)
        if type(tex.SetVertexColor) == "function" then
            pcall(tex.SetVertexColor, tex, c[1] or 0, c[2] or 0, c[3] or 0, c[4] or 1)
        end
    end
end

---@param frame table?
---@param nextBg? table
---@param nextBorder? table
local function set_flat_colors(frame, nextBg, nextBorder)
    if not frame then return end
    if nextBg and frame._flatBg then
        frame._flatBg:SetVertexColor(nextBg[1] or 0, nextBg[2] or 0, nextBg[3] or 0, nextBg[4] or 1)
    end
    if nextBorder and frame._flatBorders then
        for i = 1, #frame._flatBorders do
            frame._flatBorders[i]:SetVertexColor(nextBorder[1] or 1, nextBorder[2] or 1, nextBorder[3] or 1, nextBorder[4] or 1)
        end
    end
end

---@param frame table?
---@param bg? table
---@param border? table
local function paint_flat_box(frame, bg, border)
    if not frame then
        return
    end
    if not frame._flatBg then
        local tex = frame:CreateTexture(nil, "BACKGROUND")
        tex:SetTexture(WHITE8X8)
        tex:SetAllPoints(frame)
        frame._flatBg = tex
    end
    if bg then
        frame._flatBg:SetVertexColor(bg[1] or 0, bg[2] or 0, bg[3] or 0, bg[4] or 1)
    end
    if border then
        if not frame._flatBorders then
            local bTop = frame:CreateTexture(nil, "BORDER")
            bTop:SetTexture(WHITE8X8)
            bTop:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            bTop:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            bTop:SetHeight(1)

            local bBot = frame:CreateTexture(nil, "BORDER")
            bBot:SetTexture(WHITE8X8)
            bBot:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
            bBot:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
            bBot:SetHeight(1)

            local bLeft = frame:CreateTexture(nil, "BORDER")
            bLeft:SetTexture(WHITE8X8)
            bLeft:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
            bLeft:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
            bLeft:SetWidth(1)

            local bRight = frame:CreateTexture(nil, "BORDER")
            bRight:SetTexture(WHITE8X8)
            bRight:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
            bRight:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
            bRight:SetWidth(1)

            frame._flatBorders = { bTop, bBot, bLeft, bRight }
        end
        for i = 1, #frame._flatBorders do
            frame._flatBorders[i]:SetVertexColor(border[1] or 1, border[2] or 1, border[3] or 1, border[4] or 1)
        end
    end
end

---@param frame table?
---@param title? string
---@param text? string
local function show_hover_tooltip(frame, title, text)
    ---@type table?
    local tt = rawget(_G, "GameTooltip")
    if not tt or not frame or not text or text == "" then
        return
    end
    pcall(function()
        tt:SetOwner(frame, "ANCHOR_RIGHT")
        tt:ClearLines()
        if title and title ~= "" then
            tt:SetText(title, 0.91, 0.35, 1.00)
            tt:AddLine(text, 0.92, 0.93, 0.96, true)
        else
            tt:SetText(text, 0.92, 0.93, 0.96, 1)
        end
        tt:Show()
    end)
end

local function hide_hover_tooltip()
    ---@type table?
    local tt = rawget(_G, "GameTooltip")
    if tt and type(tt.Hide) == "function" then
        pcall(tt.Hide, tt)
    end
end

---@param frame table?
---@param title? string
---@param text? string
---@param on_enter_extra? fun(self: table)
---@param on_leave_extra? fun(self: table)
local function attach_tooltip(frame, title, text, on_enter_extra, on_leave_extra)
    if not frame then return end
    frame._tip_title = title
    frame._tip_text = text
    if type(frame.EnableMouse) == "function" then
        frame:EnableMouse(true)
    end
    frame:SetScript("OnEnter", function(self)
        if type(on_enter_extra) == "function" then on_enter_extra(self) end
        show_hover_tooltip(self, self._tip_title, self._tip_text)
    end)
    frame:SetScript("OnLeave", function(self)
        if type(on_leave_extra) == "function" then on_leave_extra(self) end
        hide_hover_tooltip()
    end)
end

local ACTION_STYLES = {
    crimson = { bg = { 0.22, 0.08, 0.26, 0.96 }, hover = { 0.32, 0.11, 0.38, 1.00 }, border = DASH_THEME.borderCrimson },
    ember   = { bg = { 0.16, 0.08, 0.26, 0.96 }, hover = { 0.24, 0.12, 0.36, 1.00 }, border = DASH_THEME.borderEmber },
    emerald = { bg = { 0.07, 0.16, 0.11, 0.96 }, hover = { 0.10, 0.23, 0.15, 1.00 }, border = DASH_THEME.borderEmerald },
    danger  = { bg = { 0.24, 0.08, 0.12, 0.96 }, hover = { 0.36, 0.11, 0.16, 1.00 }, border = DASH_THEME.borderCrimson },
    plain   = { bg = DASH_THEME.cardBg,          hover = DASH_THEME.cardHoverBg,     border = DASH_THEME.borderSubtle },
}

---@param parent table
---@param w number
---@param h number
---@param label string
---@param style_name string
---@param on_click? fun(self: table)
---@param tip_title? string
---@param tip_text? string
---@return table
local function create_action_btn(parent, w, h, label, style_name, on_click, tip_title, tip_text)
    local st_style = ACTION_STYLES[style_name] or ACTION_STYLES.plain
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, h)
    btn:EnableMouse(true)
    paint_flat_box(btn, st_style.bg, st_style.border)

    local txt = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    txt:SetPoint("CENTER", btn, "CENTER", 0, 0)
    txt:SetText(label)
    btn.txt = txt

    attach_tooltip(btn, tip_title or label, tip_text,
        function(self) set_flat_colors(self, st_style.hover, DASH_THEME.borderCrimson) end,
        function(self) set_flat_colors(self, st_style.bg, st_style.border) end)
    btn:SetScript("OnClick", function(self)
        if type(on_click) == "function" then
            on_click(self)
        end
    end)
    return btn
end

---@param parent table
---@param w number
---@param title_text string
---@param desc_text? string
---@param getter fun(): boolean?
---@param setter fun(v: boolean)
---@param tip_text? string
---@return table
local function create_toggle_card(parent, w, title_text, desc_text, getter, setter, tip_text)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(w, 44)
    card:EnableMouse(true)
    paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local ind = card:CreateTexture(nil, "ARTWORK")
    ind:SetSize(11, 11)
    ind:SetPoint("LEFT", card, "LEFT", 12, 0)
    card.ind = ind

    local title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 31, -7)
    title:SetText(title_text)
    card.title = title

    local desc = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    desc:SetPoint("RIGHT", card, "RIGHT", -56, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText(desc_text)
    card.desc = desc

    local state_txt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    state_txt:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.state_txt = state_txt

    function card:Sync()
        local on = getter() == true
        if on then
            set_tex_color(self.ind, { 0.88, 0.25, 0.18, 1 })
            self.state_txt:SetText("|cff38d16aON|r")
            set_flat_colors(self, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
        else
            set_tex_color(self.ind, { 0.38, 0.41, 0.48, 1 })
            self.state_txt:SetText("|cff8b93a6OFF|r")
            set_flat_colors(self, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        end
    end

    attach_tooltip(card, title_text, tip_text or desc_text,
        function(self) set_flat_colors(self, DASH_THEME.cardHoverBg, DASH_THEME.borderEmber) end,
        function(self) self:Sync() end)

    card:SetScript("OnClick", function(self)
        setter(getter() ~= true)
        self:Sync()
        if dash_frame and dash_frame.RefreshAll then
            dash_frame:RefreshAll()
        end
    end)
    card:Sync()
    return card
end

-- Spell/item icon for a HUD slot descriptor (Main/Utility/Class-Tools share the
-- {key,title,kind,spell,texture,inv_slot} contract): native texture override
-- wins, trinkets read the equipped item's texture (fallback icons when empty),
-- spells resolve through compat's family-normalised GetSpellInfo third return.
-- Every read is pcall'd and secret-checked (a secret texture id raises on use);
-- nil renders the placeholder swatch. No st.api (test fixtures) -> nil.
---@param slot table?
---@return number|string?
local function dashboard_slot_icon(slot)
    if type(slot) ~= "table" then
        return nil
    end
    if type(slot.texture) == "string" and slot.texture ~= "" then
        return slot.texture
    end
    local api = st and st.api ---@type STApi?
    if type(api) ~= "table" then
        return nil
    end
    ---@param v table|string|number|boolean|nil
    ---@return boolean
    local function is_secret(v)
        return type(api.is_secret) == "function" and api.is_secret(v) == true
    end
    if slot.kind == "trinket" then
        local tex_fn = api.GetInventoryItemTexture
        if type(tex_fn) == "function" then
            local ok, tex = pcall(tex_fn, slot.inv_slot)
            if ok and tex ~= nil and not is_secret(tex) then
                return tex
            end
        end
        return slot.inv_slot == 14 and 133448 or 133450
    end
    if slot.kind == "item" then
        -- Consumable slots (Utility HUD): first carried item's icon wins,
        -- mirroring the HUD-side paint order.
        local get_icon = api.GetItemIcon
        local items = slot.items
        if type(items) == "table" and type(get_icon) == "function" then
            for i = 1, #items do
                local ok, tex = pcall(get_icon, items[i])
                if ok and tex ~= nil and not is_secret(tex) then
                    return tex
                end
            end
        end
        return nil
    end
    local spell = slot.spell
    if spell == nil and not (type(slot.ids) == "table" and #slot.ids > 0)
        and type(slot.spell_name) ~= "string" then
        if type(slot.fallback_texture) == "string" and slot.fallback_texture ~= "" then
            return slot.fallback_texture
        end
        return nil
    end
    local get_info = api.GetSpellInfo
    if type(get_info) ~= "function" then
        if type(slot.fallback_texture) == "string" and slot.fallback_texture ~= "" then
            return slot.fallback_texture
        end
        return nil
    end
    ---@param query number|string|nil
    ---@return number|string?
    local function try_icon(query)
        if query == nil or query == "" then
            return nil
        end
        local ok, _, _, icon = pcall(get_info, query)
        if ok and icon ~= nil and not is_secret(icon) then
            return icon
        end
        return nil
    end
    local icon = try_icon(spell)
    -- Rank-ladder fallback (e.g. Class Tools Faerie Fire's primary 16857 is
    -- absent on Forever while its 770/9907 ranks exist) and the localized
    -- name as the last spell resolution leg.
    if icon == nil and type(slot.ids) == "table" then
        for i = 1, #slot.ids do
            icon = try_icon(slot.ids[i])
            if icon ~= nil then
                break
            end
        end
    end
    if icon == nil and type(slot.spell_name) == "string" then
        icon = try_icon(slot.spell_name)
    end
    if icon == nil and type(slot.fallback_texture) == "string" and slot.fallback_texture ~= "" then
        return slot.fallback_texture
    end
    return icon
end

-- Ability toggle card (2026-12-12): create_toggle_card's contract with the
-- indicator replaced by the ability's own icon (24px, zoom-cropped like every
-- HUD icon). The icon resolver runs on every Sync, so late spell resolution
-- (rogue ids filled after post_init) and trinket swaps land without a rebuild.
---@param parent table
---@param w number
---@param title_text string
---@param desc_text? string
---@param getter fun(): boolean?
---@param setter fun(v: boolean)
---@param tip_text? string
---@param icon_resolver fun(): number|string|nil
---@return table
local function create_ability_toggle_card(parent, w, title_text, desc_text, getter, setter, tip_text, icon_resolver)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(w, 44)
    card:EnableMouse(true)
    paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(24, 24)
    icon:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
    if type(icon.SetTexCoord) == "function" then
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    card.icon = icon

    local title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 44, -7)
    title:SetText(title_text)
    card.title = title

    local desc = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    desc:SetPoint("RIGHT", card, "RIGHT", -56, 0)
    desc:SetJustifyH("LEFT")
    desc:SetText(desc_text)
    card.desc = desc

    local state_txt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    state_txt:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.state_txt = state_txt

    function card:Sync()
        local on = getter() == true
        local tex = type(icon_resolver) == "function" and icon_resolver() or nil
        if tex ~= nil then
            self.icon:SetTexture(tex)
            -- Identity vertex color: a real spell icon must never be re-coloured.
            -- SetColorTexture(1,1,1,1) REPLACES the texture on modern clients and
            -- paints a white square instead (the reported blank-icon bug); clear
            -- any tint with SetVertexColor, never SetColorTexture.
            if type(self.icon.SetVertexColor) == "function" then
                self.icon:SetVertexColor(1, 1, 1, 1)
            end
        else
            self.icon:SetTexture(WHITE8X8)
            set_tex_color(self.icon, { 0.38, 0.41, 0.48, 1 })
        end
        if on then
            self.state_txt:SetText("|cff38d16aON|r")
            set_flat_colors(self, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
        else
            self.state_txt:SetText("|cff8b93a6OFF|r")
            set_flat_colors(self, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        end
    end

    attach_tooltip(card, title_text, tip_text or desc_text,
        function(self) set_flat_colors(self, DASH_THEME.cardHoverBg, DASH_THEME.borderEmber) end,
        function(self) self:Sync() end)

    card:SetScript("OnClick", function(self)
        setter(getter() ~= true)
        self:Sync()
        if dash_frame and dash_frame.RefreshAll then
            dash_frame:RefreshAll()
        end
    end)
    card:Sync()
    return card
end

-- Section header (TacoTip addSectionHeader pattern, dashboard.lua:3150 in the
-- TacoTip tree): a presence band with a crimson accent pill, the header text,
-- a rule to the band's right edge, and a one-line description under the band
-- grouping the controls that follow. Returns (band, desc_fontstring); callers
-- anchor their first row to the DESC (so the band never overlaps the row) and
-- the next section to the last row/desc exactly like the old bare FontString
-- headers did. Paint-only: placer offsets stay in the callers.
---@param parent table
---@param anchor table
---@param y_off number
---@param title_text string
---@param desc_text? string
---@param width? number
---@param anchor_point? string
---@return table, FontString
local function create_section_header(parent, anchor, y_off, title_text, desc_text, width, anchor_point)
    local band = CreateFrame("Frame", nil, parent)
    band:SetPoint("TOPLEFT", anchor, anchor_point or "BOTTOMLEFT", 0, y_off)
    if type(width) == "number" then
        band:SetSize(width, 22)
    else
        band:SetHeight(22)
    end
    paint_flat_box(band, { 0.140, 0.060, 0.170, 0.90 }, DASH_THEME.borderSubtle)
    band._section_header = true
    band._section_title = title_text
    band._section_desc = desc_text or ""

    local pill = band:CreateTexture(nil, "ARTWORK")
    pill:SetTexture(WHITE8X8)
    pill:SetSize(4, 16)
    pill:SetPoint("TOPLEFT", band, "TOPLEFT", 6, -3)
    set_tex_color(pill, DASH_THEME.borderCrimson)

    local title = band:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", pill, "TOPRIGHT", 6, 1)
    title:SetText(title_text)
    band._title_fs = title

    local rule = band:CreateTexture(nil, "ARTWORK")
    rule:SetTexture(WHITE8X8)
    rule:SetPoint("LEFT", title, "RIGHT", 8, -1)
    rule:SetPoint("RIGHT", band, "RIGHT", -6, -1)
    rule:SetHeight(1)
    set_tex_color(rule, DASH_THEME.borderSubtle)

    local desc = band:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    desc:SetPoint("TOPLEFT", band, "BOTTOMLEFT", 12, -3)
    desc:SetPoint("RIGHT", band, "RIGHT", -8, -3)
    desc:SetJustifyH("LEFT")
    desc:SetText(desc_text or "")
    band._desc_fs = desc
    return band, desc
end

---@param parent table
---@param w number
---@param title_text string
---@param min_v number
---@param max_v number
---@param step_v number
---@param unit_fmt? string
---@param getter fun(): number
---@param setter fun(v: number)
---@param tip_text? string
---@param default_v? number
---@return table
local function create_slider_card(parent, w, title_text, min_v, max_v, step_v, unit_fmt, getter, setter, tip_text, default_v)
    slider_seq = slider_seq + 1
    local card = CreateFrame("Frame", nil, parent)
    card:SetSize(w, 48)
    paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local lbl = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    lbl:SetPoint("TOPLEFT", card, "TOPLEFT", 12, -7)
    lbl:SetText(title_text)

    -- Inline numeric entry (TacoTip createDashboardSlider pattern): a small
    -- EditBox replaces the old read-only value text. Typed values parse
    -- sanitised (unit suffixes stripped), clamp + snap like the drag path,
    -- and commit on Enter; Escape / focus-loss revert to the stored value.
    -- Sync never overwrites the box while it has focus (TacoTip HasFocus
    -- guard), so typing is never clobbered by a refresh.
    local val_edit = CreateFrame("EditBox", nil, card)
    val_edit:SetSize(64, 18)
    val_edit:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -5)
    if type(val_edit.SetAutoFocus) == "function" then val_edit:SetAutoFocus(false) end
    if type(val_edit.SetMaxLetters) == "function" then val_edit:SetMaxLetters(12) end
    ---@type table?
    local val_font = rawget(_G, "GameFontHighlightSmall")
    if type(val_edit.SetFontObject) == "function" and val_font ~= nil then
        val_edit:SetFontObject(val_font)
    end
    card.val_edit = val_edit
    -- Back-compat alias: older pins read the value widget under this name.
    card.val_txt = val_edit

    -- Modified-from-default dot (only on sliders wired with a default).
    local reset_dot = nil
    if default_v ~= nil then
        reset_dot = card:CreateTexture(nil, "ARTWORK")
        reset_dot:SetTexture(WHITE8X8)
        reset_dot:SetSize(6, 6)
        reset_dot:SetPoint("TOPRIGHT", card, "TOPRIGHT", -82, -10)
        set_tex_color(reset_dot, DASH_THEME.borderCrimson)
        reset_dot:Hide()
        card._reset_dot = reset_dot
    end

    local sl = CreateFrame("Slider", "SwedgeTimerDashSlider" .. slider_seq, card)
    sl:SetPoint("TOPLEFT", lbl, "BOTTOMLEFT", 0, -5)
    sl:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    sl:SetHeight(14)
    if type(sl.SetOrientation) == "function" then sl:SetOrientation("HORIZONTAL") end
    if type(sl.SetMinMaxValues) == "function" then sl:SetMinMaxValues(min_v, max_v) end
    if type(sl.SetValueStep) == "function" then sl:SetValueStep(step_v) end
    if type(sl.SetObeyStepOnDrag) == "function" then sl:SetObeyStepOnDrag(true) end
    paint_flat_box(sl, DASH_THEME.trackBg, DASH_THEME.borderSubtle)

    -- Progress-bar fill as a real StatusBar widget (TacoTip's fillBar): the
    -- client drives the fill width from min/max/value, replacing the old
    -- manual `track_w * frac` texture width that assumed the card width.
    local fill = CreateFrame("StatusBar", nil, sl)
    fill:SetPoint("TOPLEFT", sl, "TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", sl, "BOTTOMRIGHT", -1, 1)
    if type(fill.SetMinMaxValues) == "function" then fill:SetMinMaxValues(min_v, max_v) end
    if type(fill.SetStatusBarTexture) == "function" then fill:SetStatusBarTexture(WHITE8X8) end
    if type(fill.SetStatusBarColor) == "function" then
        fill:SetStatusBarColor(DASH_THEME.crimson[1], DASH_THEME.crimson[2], DASH_THEME.crimson[3], 0.85)
    end
    sl.fill = fill

    if type(sl.SetThumbTexture) == "function" then
        local thumb = sl:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture(WHITE8X8)
        thumb:SetSize(10, 16)
        thumb:SetVertexColor(1, 1, 1, 0.95)
        sl:SetThumbTexture(thumb)
    end

    ---@param v number
    local function snap_value(v)
        local snapped = math.floor(((v - min_v) / step_v) + 0.5) * step_v + min_v
        if snapped < min_v then snapped = min_v end
        if snapped > max_v then snapped = max_v end
        return snapped
    end

    ---@param v number
    local function update_visual(v)
        local snapped = snap_value(v)
        if type(fill.SetValue) == "function" then fill:SetValue(snapped) end
        local focused = type(val_edit.HasFocus) == "function" and val_edit:HasFocus() == true
        if not focused and type(val_edit.SetText) == "function" then
            val_edit:SetText(string.format(unit_fmt or "%d", snapped))
        end
        if reset_dot then
            if math.abs(snapped - (default_v or 0)) > 0.000001 then
                if type(reset_dot.Show) == "function" then reset_dot:Show() end
            else
                if type(reset_dot.Hide) == "function" then reset_dot:Hide() end
            end
        end
    end

    -- Shared commit path for wheel / reset / typed entry: move the thumb
    -- under the _syncing guard (so OnValueChanged does not double-write),
    -- then write through the setter exactly once.
    ---@param v number
    local function commit_value(v)
        local snapped = snap_value(v)
        sl._syncing = true
        if type(sl.SetValue) == "function" then sl:SetValue(snapped) end
        sl._syncing = false
        setter(snapped)
        update_visual(snapped)
    end

    sl._syncing = false
    function card:Sync()
        local cur = tonumber(getter()) or min_v
        if cur < min_v then cur = min_v end
        if cur > max_v then cur = max_v end
        sl._syncing = true
        if type(sl.SetValue) == "function" then sl:SetValue(cur) end
        sl._syncing = false
        update_visual(cur)
    end

    sl:SetScript("OnValueChanged", function(_, val)
        local snapped = snap_value(val)
        update_visual(snapped)
        if not sl._syncing then
            setter(snapped)
        end
    end)

    -- Typed entry: sanitising parse (keep digits, dot, minus), then the same
    -- clamp/snap/commit as the drag. Unparseable text reverts via Sync.
    val_edit:SetScript("OnEnterPressed", function(self)
        local raw = ""
        if type(self.GetText) == "function" then raw = self:GetText() or "" end
        local num = tonumber((string.gsub(raw, "[^0-9.%-]", "")))
        if num ~= nil then
            commit_value(num)
        else
            card:Sync()
        end
        if type(self.ClearFocus) == "function" then self:ClearFocus() end
    end)
    val_edit:SetScript("OnEscapePressed", function(self)
        card:Sync()
        if type(self.ClearFocus) == "function" then self:ClearFocus() end
    end)
    val_edit:SetScript("OnEditFocusLost", function()
        card:Sync()
    end)

    -- Mouse-wheel stepping over the track (Shift = 5 steps, TacoTip pattern).
    if type(sl.EnableMouseWheel) == "function" then sl:EnableMouseWheel(true) end
    sl:SetScript("OnMouseWheel", function(_, delta)
        if type(delta) ~= "number" or delta == 0 then return end
        ---@type function?
        local shift_fn = rawget(_G, "IsShiftKeyDown")
        local mult = (type(shift_fn) == "function" and shift_fn() == true) and 5 or 1
        local cur = tonumber(getter()) or min_v
        commit_value(cur + ((delta > 0) and step_v or -step_v) * mult)
    end)

    -- Right-click reset to the wired default (sliders without a default_v
    -- simply have no reset handler). The handler is OnMouseUp (self, button):
    -- "OnMouseButtonUp" is not a script name on any widget in any client
    -- branch (origin/forever, origin/live, classic_era all have zero hits;
    -- SetScript raises bad-argument on it in-client). A bare CreateFrame
    -- Slider has no template script to clobber (UISliderTemplate declares
    -- none; drag/value are widget-native), so SetScript is safe here.
    if default_v ~= nil then
        sl:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" then
                commit_value(default_v)
            end
        end)
    end

    local eff_tip = tip_text
    if default_v ~= nil and type(tip_text) == "string" and tip_text ~= "" then
        eff_tip = tip_text .. "\nRight-click the slider to reset it to its default."
    end
    attach_tooltip(card, title_text, eff_tip)
    attach_tooltip(sl, title_text, eff_tip)
    attach_tooltip(val_edit, title_text, eff_tip)
    card.slider = sl
    card:Sync()
    return card
end

---@param c table
---@return number, number, number, number
local function db_color_to_rgb(c)
    if type(c) ~= "table" then return 1, 1, 1, 1 end
    local r = tonumber(c[1]) or 255
    local g = tonumber(c[2]) or 255
    local b = tonumber(c[3]) or 255
    local a = tonumber(c[4]) or 1
    if r > 1 or g > 1 or b > 1 then
        r, g, b = r / 255, g / 255, b / 255
    end
    return r, g, b, a
end

---@param cur_color table
---@param on_changed fun(color: number[])
local function open_color_picker(cur_color, on_changed)
    ---@type table?
    local cpf = rawget(_G, "ColorPickerFrame")
    if not cpf then return end
    local orig_r, orig_g, orig_b, orig_a = db_color_to_rgb(cur_color)

    local function apply_now()
        local r, g, b = cpf:GetColorRGB()
        local a = orig_a
        if type(cpf.GetColorAlpha) == "function" then
            local ok, alpha = pcall(cpf.GetColorAlpha, cpf)
            if ok and type(alpha) == "number" then a = alpha end
        end
        on_changed({ math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5), a })
    end

    local function cancel_now()
        on_changed({ math.floor(orig_r * 255 + 0.5), math.floor(orig_g * 255 + 0.5), math.floor(orig_b * 255 + 0.5), orig_a })
    end

    if type(cpf.SetupColorPickerAndShow) == "function" then
        cpf:SetupColorPickerAndShow({
            r = orig_r, g = orig_g, b = orig_b, opacity = orig_a,
            hasOpacity = true,
            swatchFunc = apply_now,
            opacityFunc = apply_now,
            cancelFunc = cancel_now,
        })
    end
end

---@param parent table
---@param w number
---@param title_text string
---@param desc_text? string
---@param getter fun(): table?
---@param setter fun(v: table)
---@param tip_text? string
---@return table
local function create_color_swatch_card(parent, w, title_text, desc_text, getter, setter, tip_text)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(w, 44)
    card:EnableMouse(true)
    paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local swatch_bg = CreateFrame("Frame", nil, card)
    swatch_bg:SetSize(24, 24)
    swatch_bg:SetPoint("LEFT", card, "LEFT", 12, 0)
    paint_flat_box(swatch_bg, { 0, 0, 0, 1 }, DASH_THEME.borderSteel)

    local swatch = swatch_bg:CreateTexture(nil, "ARTWORK")
    swatch:SetPoint("TOPLEFT", swatch_bg, "TOPLEFT", 2, -2)
    swatch:SetPoint("BOTTOMRIGHT", swatch_bg, "BOTTOMRIGHT", -2, 2)
    swatch:SetTexture(WHITE8X8)
    card.swatch = swatch

    local title = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOPLEFT", card, "TOPLEFT", 46, -7)
    title:SetText(title_text)

    local desc = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    desc:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    desc:SetText(desc_text)

    local hex_txt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hex_txt:SetPoint("RIGHT", card, "RIGHT", -12, 0)

    function card:Sync()
        local r, g, b, a = db_color_to_rgb(getter() or {})
        swatch:SetVertexColor(r, g, b, a)
        hex_txt:SetText(string.format("|cff9ba3ae#%02X%02X%02X|r",
            math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5)))
    end

    attach_tooltip(card, title_text, tip_text or desc_text,
        function(self) set_flat_colors(self, DASH_THEME.cardHoverBg, DASH_THEME.borderCrimson) end,
        function(self) set_flat_colors(self, DASH_THEME.cardBg, DASH_THEME.borderSubtle) end)

    card:SetScript("OnClick", function(self)
        open_color_picker(getter() or {}, function(new_col)
            setter(new_col)
            self:Sync()
            if dash_frame and dash_frame.RefreshAll then
                dash_frame:RefreshAll()
            end
        end)
    end)
    card:Sync()
    return card
end

---@param parent table
---@param w number
---@param label_text string
---@param choices table
---@param getter fun(): string?
---@param setter fun(v: string)
---@param tip_text? string
---@return table
local function create_cycle_card(parent, w, label_text, choices, getter, setter, tip_text)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(w, 44)
    card:EnableMouse(true)
    paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local lbl = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    lbl:SetPoint("LEFT", card, "LEFT", 12, 0)
    lbl:SetText(label_text)

    local val_txt = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    val_txt:SetPoint("RIGHT", card, "RIGHT", -12, 0)
    card.val_txt = val_txt

    ---@param v string?
    ---@return string?
    local function find_label(v)
        for i = 1, #choices do
            if choices[i].value == v then
                return choices[i].label
            end
        end
        return tostring(v or (choices[1] and choices[1].label) or "")
    end

    function card:Sync()
        val_txt:SetText("|cffe836ff" .. (find_label(getter()) or "") .. "|r")
    end

    attach_tooltip(card, label_text, tip_text,
        function(self) set_flat_colors(self, DASH_THEME.cardHoverBg, DASH_THEME.borderCrimson) end,
        function(self) set_flat_colors(self, DASH_THEME.cardBg, DASH_THEME.borderSubtle) end)

    card:SetScript("OnClick", function(self)
        local cur = getter()
        local idx = 1
        for i = 1, #choices do
            if choices[i].value == cur then
                idx = (i % #choices) + 1
                break
            end
        end
        setter(choices[idx].value)
        self:Sync()
        if dash_frame and dash_frame.RefreshAll then
            dash_frame:RefreshAll()
        end
    end)
    card:Sync()
    return card
end

-- LSM-backed cycle choices (textures/fonts/sounds): the AceConfig widgets read
-- LSM:HashTable(<mediatype>) at build time; the dashboard mirrors that with a
-- static fallback so a missing LSM (or an offline sandbox) still cycles safely.
---@param mediatype string
---@param fallback table
---@return table
local function lsm_choices(mediatype, fallback)
    local choices = {}
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if LSM and type(LSM.HashTable) == "function" then
        local ok, hash = pcall(LSM.HashTable, LSM, mediatype)
        if ok and type(hash) == "table" then
            local keys = {}
            for k in pairs(hash) do keys[#keys + 1] = k end
            table.sort(keys)
            for i = 1, #keys do
                choices[#choices + 1] = { value = keys[i], label = tostring(hash[keys[i]] or keys[i]) }
            end
        end
    end
    if #choices == 0 then
        return fallback
    end
    return choices
end

---@param parent table
---@param w number
---@return table
local function create_scroll_page(parent, w)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf:SetAllPoints(parent)
    if type(sf.EnableMouseWheel) == "function" then
        sf:EnableMouseWheel(true)
    end
    local body = CreateFrame("Frame", nil, sf)
    body:SetSize(w, 800)
    if type(sf.SetScrollChild) == "function" then
        sf:SetScrollChild(body)
    end
    sf:SetScript("OnMouseWheel", function(self, delta)
        if type(self.GetVerticalScroll) ~= "function" or type(self.SetVerticalScroll) ~= "function" then
            return
        end
        local cur = self:GetVerticalScroll() or 0
        local max_r = (type(self.GetVerticalScrollRange) == "function" and self:GetVerticalScrollRange()) or 0
        local nxt = cur - (delta * 38)
        if nxt < 0 then nxt = 0 end
        if nxt > max_r then nxt = max_r end
        self:SetVerticalScroll(nxt)
    end)
    sf.body = body
    sf:Hide()
    return sf
end

---@param ST? table
local function refresh_bars_ui(ST)
    if type(ST) ~= "table" then return end
    if type(ST.set_bar_visibilities) == "function" then
        pcall(ST.set_bar_visibilities, ST)
    end
    for _, hand in ipairs({ "mainhand", "offhand", "ranged" }) do
        if type(ST.configure_bar_size_and_positions) == "function" then
            pcall(ST.configure_bar_size_and_positions, ST, hand)
        end
        if type(ST.set_bar_color) == "function" then
            pcall(ST.set_bar_color, ST, hand)
        end
    end
    if st.power_bar and type(st.power_bar.update) == "function" then
        pcall(st.power_bar.update, ST)
    end
    if st.stance_icon and type(st.stance_icon.update) == "function" then
        pcall(st.stance_icon.update, ST)
    end
    if st.cast_bar and type(st.cast_bar.update) == "function" then
        pcall(st.cast_bar.update, ST)
    end
end

---@param ST? table
local function refresh_hud_ui(ST)
    if type(ST) ~= "table" then return end
    if st.hud and type(st.hud.apply_settings) == "function" then
        pcall(st.hud.apply_settings, ST)
    end
    if st.class_tools_hud and type(st.class_tools_hud.apply_settings) == "function" then
        pcall(st.class_tools_hud.apply_settings, ST)
    end
    if st.utility_hud and type(st.utility_hud.apply_settings) == "function" then
        pcall(st.utility_hud.apply_settings, ST)
    end
    if st.aura_icons and type(st.aura_icons.apply_settings) == "function" then
        pcall(st.aura_icons.apply_settings, ST)
    end
    if st.nextaction_ui and type(st.nextaction_ui.apply_settings) == "function" then
        pcall(st.nextaction_ui.apply_settings, ST)
    end
    if st.rotation_text and type(st.rotation_text.apply_settings) == "function" then
        pcall(st.rotation_text.apply_settings, ST)
    end
end

---@param ST? table
---@param preset_key string
local function apply_hud_preset(ST, preset_key)
    local cls = ST and ST.player_class
    local db = get_class_db(ST)
    local cls_tbl = cls and ST and ST[cls]
    if type(db) ~= "table" or type(cls_tbl) ~= "table" then
        return false
    end
    local is_forever = st.family == "FOREVER" and type(cls_tbl.HUD_TEMPLATES_FOREVER) == "table"
    local templates = is_forever and cls_tbl.HUD_TEMPLATES_FOREVER or cls_tbl.HUD_TEMPLATES
    local tpl = type(templates) == "table" and templates[preset_key] or nil
    if tpl == nil and type(templates) == "table" then
        -- Classic template names differ per class (fury_core, twist_core,
        -- bleed_core, shot_rotation, full_trinkets, ...): the Overview buttons
        -- ask for core/full/minimal, which only exist verbatim on Forever (and
        -- rogue classic). Fall back to the class's equivalent named template
        -- instead of silently doing nothing on classic clients.
        local aliases = {
            core    = { "fury_core", "twist_core", "bleed_core", "shot_rotation" },
            full    = { "full_trinkets", "full_ret", "full_bm", "full_weave", "full_feral", "full_cds" },
            minimal = { "minimal_glow" },
        }
        local list = aliases[preset_key]
        if list then
            for i = 1, #list do
                if type(templates[list[i]]) == "table" then
                    tpl = templates[list[i]]
                    break
                end
            end
        end
    end
    if type(tpl) ~= "table" or type(tpl.slots) ~= "table" then
        return false
    end
    local prefix = is_forever and "hud_forever_show_" or "hud_show_"
    for k, v in pairs(tpl.slots) do
        db[prefix .. tostring(k)] = v == true
    end
    if tpl.hud_icon_size ~= nil then db.hud_icon_size = tpl.hud_icon_size end
    if tpl.hud_spacing ~= nil then db.hud_spacing = tpl.hud_spacing end
    if tpl.hud_orientation ~= nil then db.hud_orientation = tpl.hud_orientation end
    if tpl.hud_match_bar_width ~= nil then db.hud_match_bar_width = tpl.hud_match_bar_width end
    refresh_hud_ui(ST)
    return true
end

---@param ST? table
---@param theme_key string
local function apply_bar_theme_preset(ST, theme_key)
    -- The preset table is ST.THEME_PRESETS (config_presets.lua); a lowercase
    -- read here silently no-opped every Overview theme button.
    local themes = ST and ST.THEME_PRESETS
    local tpl = type(themes) == "table" and themes[theme_key] or nil
    if type(tpl) ~= "table" then
        return false
    end
    for _, hand in ipairs({ "mainhand", "offhand", "ranged" }) do
        local h = get_hand_db(ST, hand)
        if h then
            if tpl.bar_texture_key then h.bar_texture_key = tpl.bar_texture_key end
            if tpl.background_color then h.background_color = { tpl.background_color[1], tpl.background_color[2], tpl.background_color[3], tpl.background_color[4] } end
            if tpl.border_color then h.border_color = { tpl.border_color[1], tpl.border_color[2], tpl.border_color[3], tpl.border_color[4] } end
            if tpl.border_width ~= nil then h.border_width = tpl.border_width end
            if tpl.show_spark ~= nil then h.show_spark = tpl.show_spark end
            if tpl.spark_color then h.spark_color = { tpl.spark_color[1], tpl.spark_color[2], tpl.spark_color[3], tpl.spark_color[4] } end
            if tpl.enable_flash ~= nil then h.enable_flash = tpl.enable_flash end
            if tpl.flash_color then h.flash_color = { tpl.flash_color[1], tpl.flash_color[2], tpl.flash_color[3], tpl.flash_color[4] } end
            h.theme_preset = theme_key
        end
    end
    refresh_bars_ui(ST)
    return true
end

-- Diagnostics pane auto-refresh throttle (seconds): the pane rebuilds at most this
-- often, only while the dashboard is shown with Diagnostics active (see the pane's
-- OnUpdate in create_dashboard). Exposed for the offline pins.
D.DIAG_PANE_INTERVAL = 0.5

---@param ST? table
---@return string
function D.build_diag_text(ST)
    ST = ST or get_addon()
    ---@cast ST table
    local ver = (ST and ST.addon_version) or "?"
    local cls = (ST and ST.player_class) or "?"
    local eng = (ST and ST.swing_engine) or "?"
    local lines = {
        "SwedgeTimer " .. tostring(ver) .. " | " .. family_label(),
        "Class: " .. tostring(cls) .. " | Swing Engine: " .. tostring(eng),
    }
    if ST and type(ST.build_runtime_diag_lines) == "function" then
        local ok, rlines = pcall(ST.build_runtime_diag_lines, ST)
        if ok and type(rlines) == "table" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "-- Runtime --"
            for i = 1, #rlines do
                lines[#lines + 1] = tostring(rlines[i])
            end
        end
    end
    if st.diag and type(st.diag.collect_lines) == "function" then
        local ok, dlines = pcall(st.diag.collect_lines, ST, true)
        if ok and type(dlines) == "table" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = "-- Modules --"
            for i = 1, #dlines do
                lines[#lines + 1] = tostring(dlines[i])
            end
        end
    end
    return table.concat(lines, "\n")
end

local function open_ace_options()
    local ACD = LibStub and LibStub("AceConfigDialog-3.0", true)
    if ACD and type(ACD.Open) == "function" then
        pcall(ACD.Open, ACD, addon_name .. "_Options")
    end
end

---@param ST? table
---@return string
local function primary_hand_for(ST)
    if ST and ST.player_class == "HUNTER" then
        return "ranged"
    end
    return "mainhand"
end

---@param frame table
---@param p table
---@param CARD_W number
---@param refresh_hooks table
local function build_bars_page(frame, p, CARD_W, refresh_hooks)
    local sync_list = {}
    local edit_hand = nil -- nil = primary_hand_for(cur)
    ---@param cur table?
    ---@return string
    local function target_hand(cur)
        return edit_hand or primary_hand_for(cur)
    end
    local specs = {
        {
            title = "Main Hand Swing Bar",
            desc = "Primary weapon swing bar.",
            tip = "Enable or disable the primary main-hand swing timer bar.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, "mainhand"); return h and h.enabled == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, "mainhand"); if h then h.enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Off Hand Swing Bar",
            desc = "Secondary melee weapon swing bar when dual-wielding.",
            tip = "Enable or disable the off-hand swing timer bar.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, "offhand"); return h and h.enabled == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, "offhand"); if h then h.enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Ranged / Auto Shot Bar",
            desc = "Ranged weapon / wand / Auto Shot swing timer.",
            tip = "Enable or disable the ranged / Auto Shot / Wand swing bar.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, "ranged"); return h and h.enabled == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, "ranged"); if h then h.enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Power Bar",
            desc = "Primary resource bar under the swing bars.",
            tip = "Show or hide the primary-resource bar (power_bar_enabled; nil reads as on).",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.power_bar_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.power_bar_enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Power Bar Value Text",
            desc = "Numeric resource value on the power bar.",
            tip = "Show or hide the numeric power value inside the resource bar.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.power_bar_text_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.power_bar_text_enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Spell Cost Segment",
            desc = "Power the current cast will consume.",
            tip = "Show how much power the current cast will consume, as a segment of the power bar (a live cast wins over the queued-ability preview). Paints nothing outside casts/queues.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.power_bar_costseg_enabled == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.power_bar_costseg_enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Stance / Seal / Shield Icon",
            desc = "Left-side active stance/form/seal icon.",
            tip = "Show or hide the left-side active stance, seal, form, or shield icon.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.stance_icon_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.stance_icon_enabled = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Enemy Swing Bar",
            desc = "Track target NPC/player melee swing (profile setting).",
            tip = "Show or hide the enemy swing timer bar. This is the profile-level enemy_swing_enabled switch enemy_swing.lua reads (classic-line only).",
            ---@param cur table?
            get = function(cur) return cur and cur.db and cur.db.profile and cur.db.profile.enemy_swing_enabled == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) if cur and cur.db and cur.db.profile then cur.db.profile.enemy_swing_enabled = v end end,
        },
        {
            title = "GCD Underlay",
            desc = "Show global cooldown fill on bar.",
            tip = "Render the global cooldown progress underlay on the primary swing bar.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, primary_hand_for(cur)); return h and h.show_gcd_underlay == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, primary_hand_for(cur)); if h then h.show_gcd_underlay = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "GCD Markers",
            desc = "Show 1.5s / 1.0s GCD tick lines.",
            tip = "Show GCD marker ticks relative to the end of your swing.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, primary_hand_for(cur)); return h and (h.gcd1a_marker_enabled == true or h.gcd1b_marker_enabled == true) end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v)
                local h = get_hand_db(cur, primary_hand_for(cur))
                if h then
                    h.gcd1a_marker_enabled = v
                    h.gcd1b_marker_enabled = v
                    refresh_bars_ui(cur)
                end
            end,
        },
        {
            title = "Latency Deadzone",
            desc = "Shaded latency region at swing end.",
            tip = "Show the latency deadzone marker on the primary swing bar.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, primary_hand_for(cur)); return h and h.enable_deadzone == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, primary_hand_for(cur)); if h then h.enable_deadzone = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Dim Out-of-Range",
            desc = "Fade bar when target is out of range.",
            tip = "Automatically dim the swing bar when your target is out of weapon range.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, primary_hand_for(cur)); return h and h.dim_oor == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, primary_hand_for(cur)); if h then h.dim_oor = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Require Target In-Range",
            desc = "Hide bar when target is out of range.",
            tip = "Only show the swing bar while your target is within attack range.",
            ---@param cur table?
            get = function(cur) local h = get_hand_db(cur, primary_hand_for(cur)); return h and h.require_in_range == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local h = get_hand_db(cur, primary_hand_for(cur)); if h then h.require_in_range = v; refresh_bars_ui(cur) end end,
        },
        {
            title = "Ranged Distance Bar",
            desc = "Standalone range bar (hunter: off by shipped migration).",
            tip = "Show the standalone ranged-distance bar. An explicit pick wins; with none saved, your class's shipped default applies (hunter default ON in presets, migrated OFF for existing hunter profiles).",
            ---@param cur table?
            get = function(cur)
                local d = get_class_db(cur)
                if not d then return false end
                ---@type boolean?
                local v = rawget(d, "weave_range_enabled")
                if v ~= nil then return v == true end
                if cur and type(cur.weave_range_default_enabled) == "function" and cur.player_class then
                    return cur.weave_range_default_enabled(cur.player_class) == true
                end
                return false
            end,
            ---@param cur ST
            ---@param v boolean
            set = function(cur, v)
                local d = get_class_db(cur)
                if d then
                    d.weave_range_enabled = v
                    if st.weave_range and type(st.weave_range.update) == "function" then
                        pcall(st.weave_range.update, cur, 0)
                    end
                    refresh_bars_ui(cur)
                end
            end,
        },
        {
            title = "Hide Blizzard Swing Timer",
            desc = "Suppress default client swing bar (WoW Forever).",
            tip = "Hide Blizzard's built-in swing timer on WoW Forever. This is the profile-level hide_blizzard_swing_timer switch main.lua applies.",
            ---@param cur table?
            get = function(cur) return cur and cur.db and cur.db.profile and cur.db.profile.hide_blizzard_swing_timer == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v)
                if cur and cur.db and cur.db.profile then
                    cur.db.profile.hide_blizzard_swing_timer = v
                    if type(cur.apply_blizzard_swing_timer_visibility) == "function" then
                        pcall(cur.apply_blizzard_swing_timer_visibility, cur)
                    end
                end
            end,
        },
        {
            title = "Class Module Enabled",
            desc = "Master switch for this class's features.",
            tip = "Enable or disable SwedgeTimer features for your active class (class_enabled). The profile-wide Addon Enabled switch on Overview is separate.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.class_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.class_enabled = v; refresh_bars_ui(cur); refresh_hud_ui(cur) end end,
        },
        {
            title = "Talent Spec 1",
            desc = "Show bars under Talent Spec 1.",
            tip = "Gate the swing bars to Talent Specialization 1 (picking one spec clears the other, like the options panel).",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.enable_spec1 == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v)
                local d = get_class_db(cur)
                if d then
                    d.enable_spec1 = v
                    if v then d.enable_spec2 = false end
                    refresh_bars_ui(cur)
                end
            end,
        },
        {
            title = "Talent Spec 2",
            desc = "Show bars under Talent Spec 2.",
            tip = "Gate the swing bars to Talent Specialization 2 (picking one spec clears the other, like the options panel).",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.enable_spec2 == true end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v)
                local d = get_class_db(cur)
                if d then
                    d.enable_spec2 = v
                    if v then d.enable_spec1 = false end
                    refresh_bars_ui(cur)
                end
            end,
        },
    }
    local half_w = math.floor((CARD_W - 10) / 2)
    for i = 1, #specs do
        local sp = specs[i]
        local card = create_toggle_card(p, half_w, sp.title, sp.desc,
            function() return sp.get(frame.ST or get_addon()) end,
            function(v) sp.set(frame.ST or get_addon(), v) end,
            sp.tip)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", col * (half_w + 10), -(row * 48))
        sync_list[#sync_list + 1] = card
    end
    local toggle_rows = math.ceil(#specs / 2)

    local w_slider = create_slider_card(p, half_w, "Primary Bar Width", 150, 450, 5, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.bar_width) or 275
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            if h then h.bar_width = v; refresh_bars_ui(cur) end
        end,
        "Adjust the width (in pixels) of your primary swing bar.", 275)
    w_slider:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(toggle_rows * 48) - 4)
    sync_list[#sync_list + 1] = w_slider

    local h_slider = create_slider_card(p, half_w, "Primary Bar Height", 8, 36, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.bar_height) or 20
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            if h then h.bar_height = v; refresh_bars_ui(cur) end
        end,
        "Adjust the height (in pixels) of your primary swing bar.", 20)
    h_slider:SetPoint("LEFT", w_slider, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = h_slider

    local ph_slider = create_slider_card(p, half_w, "Power Bar Height", 6, 28, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.power_bar_height) or 15
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.power_bar_height = v; refresh_bars_ui(cur) end
        end,
        "Adjust the height of the primary resource bar.", 15)
    ph_slider:SetPoint("TOPLEFT", w_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = ph_slider

    local sw_slider = create_slider_card(p, half_w, "Bar Font Size", 8, 24, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.text_size) or 14
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.text_size = v end
            end
            refresh_bars_ui(cur)
        end,
        "Adjust the font size of the attack speed, range, and swing timer text.", 14)
    sw_slider:SetPoint("LEFT", ph_slider, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = sw_slider

    local oor_slider = create_slider_card(p, half_w, "Out-of-Range Alpha", 10, 100, 5, "%d%%",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return math.floor((((h and h.dim_alpha) or 0.6) * 100) + 0.5)
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.dim_alpha = v / 100 end
            end
            refresh_bars_ui(cur)
        end,
        "Set bar opacity percentage when target is out of weapon range.", 60)
    oor_slider:SetPoint("TOPLEFT", ph_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = oor_slider

    local spk_slider = create_slider_card(p, half_w, "Swing Spark Width", 2, 8, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            return (h and h.spark_width) or 2
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.spark_width = v end
            end
            refresh_bars_ui(cur)
        end,
        "Adjust the width of the leading-edge swing spark slice.", 2)
    spk_slider:SetPoint("LEFT", oor_slider, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = spk_slider

    local scale_slider = create_slider_card(p, half_w, "Bar Scale", 50, 200, 5, "%d%%",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            return math.floor((((h and h.scale) or 1.0) * 100) + 0.5)
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            if h then h.scale = v / 100; refresh_bars_ui(cur) end
        end,
        "Scale the selected swing bar (50% to 200%).", 100)
    scale_slider:SetPoint("TOPLEFT", oor_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = scale_slider

    local pair_slider = create_slider_card(p, half_w, "Melee Pair Height (0=Auto)", 0, 36, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            -- bars.lua's ST:melee_pair_height reads melee_bar_height (rawget);
            -- there is deliberately no shipped default for it.
            return (d and d.melee_bar_height) or 0
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then
                d.melee_bar_height = (v > 0) and v or nil
                refresh_bars_ui(cur)
            end
        end,
        "Force both Mainhand and Offhand bars to share one height (0 = use each hand's height).", 0)
    pair_slider:SetPoint("LEFT", scale_slider, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = pair_slider

    local x_slider = create_slider_card(p, half_w, "Bar X Offset", -500, 500, 5, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            return (h and h.x) or 0
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            if h then h.x = v; refresh_bars_ui(cur) end
        end,
        "Horizontal offset of the selected swing bar.", 0)
    x_slider:SetPoint("TOPLEFT", scale_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = x_slider

    local y_slider = create_slider_card(p, half_w, "Bar Y Offset", -400, 400, 5, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            return (h and h.y) or -120
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, target_hand(cur))
            if h then h.y = v; refresh_bars_ui(cur) end
        end,
        "Vertical offset of the selected swing bar.", -120)
    y_slider:SetPoint("LEFT", x_slider, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = y_slider

    local hand_cycle = create_cycle_card(p, CARD_W, "Target Hand for Width / Height / Scale / Pos",
        {
            { value = "auto",     label = "Primary Hand (Auto)" },
            { value = "mainhand", label = "Mainhand" },
            { value = "offhand",  label = "Offhand" },
            { value = "ranged",   label = "Ranged / Auto Shot" },
        },
        function() return edit_hand or "auto" end,
        function(v) edit_hand = (v ~= "auto") and v or nil end,
        "Choose which swing bar the dimension and position sliders above edit.")
    hand_cycle:SetPoint("TOPLEFT", x_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = hand_cycle

    -- Advanced per-hand tuning (2026-12-13 census): consumer keys with
    -- AceConfig widgets that had no dashboard surface. Every control reads
    -- and writes the target hand selected above.
    local _, tune_hdr = create_section_header(p, hand_cycle, -12,
        "|cffe836ffAdvanced|r |cffffffffBar Tuning (target hand)|r",
        "Per-hand tuning for the swing bar selected above.", CARD_W)
    local tune_row = 0
    local last_tune = nil
    ---@param card table
    ---@return table
    local function tune_place(card)
        tune_row = tune_row + 1
        local col = (tune_row - 1) % 2
        local row = math.floor((tune_row - 1) / 2)
        card:SetPoint("TOPLEFT", tune_hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 54))
        sync_list[#sync_list + 1] = card
        last_tune = card
        return card
    end
    ---@param title string
    ---@param desc string
    ---@param key string
    ---@param tip? string
    ---@return table
    local function tune_toggle(title, desc, key, tip)
        return tune_place(create_toggle_card(p, half_w, title, desc,
            function()
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                return h and h[key] == true
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                if h then h[key] = v; refresh_bars_ui(cur) end
            end,
            tip))
    end
    ---@param title string
    ---@param key string
    ---@param choices table
    ---@param fallback string
    ---@param tip? string
    ---@return table
    local function tune_cycle(title, key, choices, fallback, tip)
        return tune_place(create_cycle_card(p, half_w, title, choices,
            function()
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                return (h and h[key]) or fallback
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                if h then h[key] = v; refresh_bars_ui(cur) end
            end,
            tip))
    end
    local statusbar_choices = lsm_choices("statusbar", {
        { value = "Wglass", label = "Wglass" },
        { value = "Blizzard", label = "Blizzard" },
        { value = "Solid", label = "Solid" },
        { value = "Minimalist", label = "Minimalist" },
        { value = "Flat", label = "Flat" },
    })
    tune_toggle("Left Text Hide Inactive", "Hide left text when bar full.", "left_text_hide_inactive", "Hide the left bar text while the swing is full.")
    tune_toggle("Center Text Hide Inactive", "Hide center text when full.", "center_text_hide_inactive", "Hide the center bar text while the swing is full.")
    tune_toggle("Right Text Hide Inactive", "Hide right text when full.", "right_text_hide_inactive", "Hide the right bar text while the swing is full.")
    tune_toggle("GCD 1.5s Marker Hide When Full", "Top GCD marker.", "gcd1a_marker_hide_inactive", "Hide the 1.5s GCD marker tick while the swing is full.")
    tune_toggle("GCD 1.0s Marker Hide When Full", "Bottom GCD marker.", "gcd1b_marker_hide_inactive", "Hide the 1.0s GCD marker tick while the swing is full.")
    tune_toggle("Deadzone Hide When Full", "Hide latency deadzone.", "deadzone_hide_inactive", "Hide the latency deadzone overlay while the swing is full.")
    tune_toggle("GCD 1.5s Marker Swing Wrap", "Wrap at swing start.", "gcd1a_swing_anchor_wrap", "Wrap the 1.5s GCD marker back to the bar start when anchored to the swing.")
    tune_toggle("GCD 1.0s Marker Swing Wrap", "Wrap at swing start.", "gcd1b_swing_anchor_wrap", "Wrap the 1.0s GCD marker back to the bar start when anchored to the swing.")
    tune_cycle("Show Behaviour", "show_behaviour",
        { { value = "always", label = "Always" }, { value = "conditional", label = "Conditionally" } },
        "conditional", "Whether this bar always shows or only under its show condition.")
    tune_cycle("Show Condition", "show_condition",
        { { value = "in_combat", label = "In Combat" }, { value = "has_target", label = "Has target" }, { value = "either", label = "In Combat or target" }, { value = "both", label = "In Combat and target" } },
        "either", "Condition under which a conditional bar shows.")
    tune_cycle("Center Text Mode", "center_text_key",
        { { value = "attack_speed", label = "Attack Speed" }, { value = "swing_timer", label = "Swing Timer" }, { value = "range_finder", label = "Range Finder" } },
        "range_finder", "What the center text slot displays.")
    tune_cycle("GCD 1.5s Marker Anchor", "gcd1a_marker_anchor",
        { { value = "endofswing", label = "End of Swing" }, { value = "swing", label = "Swing" } },
        "endofswing", "Anchor point for the 1.5s GCD marker.")
    tune_cycle("GCD 1.0s Marker Anchor", "gcd1b_marker_anchor",
        { { value = "endofswing", label = "End of Swing" }, { value = "swing", label = "Swing" } },
        "endofswing", "Anchor point for the 1.0s GCD marker.")
    tune_cycle("GCD 1.5s Marker Mode", "gcd1a_marker_mode",
        { { value = "phys", label = "Physical GCD" }, { value = "spell", label = "Spell GCD" }, { value = "form", label = "Form-dependent (druid)" } },
        "phys", "Which GCD the 1.5s marker tracks. Form-dependent only affects druids.")
    tune_cycle("GCD 1.0s Marker Mode", "gcd1b_marker_mode",
        { { value = "phys", label = "Physical GCD" }, { value = "spell", label = "Spell GCD" }, { value = "form", label = "Form-dependent (druid)" } },
        "phys", "Which GCD the 1.0s marker tracks. Form-dependent only affects druids.")
    tune_cycle("Bar Anchor Point", "point",
        { { value = "CENTER", label = "CENTER" }, { value = "TOPLEFT", label = "TOPLEFT" }, { value = "TOPRIGHT", label = "TOPRIGHT" }, { value = "BOTTOMLEFT", label = "BOTTOMLEFT" }, { value = "BOTTOMRIGHT", label = "BOTTOMRIGHT" }, { value = "TOP", label = "TOP" }, { value = "BOTTOM", label = "BOTTOM" }, { value = "LEFT", label = "LEFT" }, { value = "RIGHT", label = "RIGHT" } },
        "CENTER", "Screen anchor point of this bar frame.")
    tune_cycle("Background Texture", "background_texture_key", statusbar_choices, "Solid", "Texture of the bar backdrop.")
    tune_cycle("Border Texture", "border_texture_key",
        lsm_choices("border", { { value = "Square Full White", label = "Square Full White" }, { value = "Solid", label = "Solid" }, { value = "None", label = "None" } }),
        "Square Full White", "Texture of the bar border.")
    tune_cycle("GCD Underlay Texture", "gcd_texture_key", statusbar_choices, "Wglass", "Texture of the GCD underlay fill.")
    tune_cycle("Deadzone Texture", "deadzone_texture_key", statusbar_choices, "Solid", "Texture of the latency deadzone overlay.")
    tune_cycle("Bar Text Font", "text_font",
        lsm_choices("font", { { value = "Expressway", label = "Expressway" }, { value = "Friz Quadrata TT", label = "Friz Quadrata TT" } }),
        "Expressway", "Font of the swing bar texts.")
    ---@param title string
    ---@param key string
    ---@param min_v number
    ---@param max_v number
    ---@param step_v number
    ---@param fmt string
    ---@param fallback number
    ---@param tip? string
    ---@param to_display? fun(v: number): number
    ---@param from_display? fun(v: number): number
    ---@return table
    local function tune_slider(title, key, min_v, max_v, step_v, fmt, fallback, tip, to_display, from_display)
        return tune_place(create_slider_card(p, half_w, title, min_v, max_v, step_v, fmt,
            function()
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                local v = (h and tonumber(h[key])) or fallback
                if to_display then v = to_display(v) end
                return v
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                if h then
                    h[key] = from_display and from_display(v) or v
                    refresh_bars_ui(cur)
                end
            end,
            tip, to_display and to_display(fallback) or fallback))
    end
    tune_slider("Flash Duration", "flash_duration", 0, 1, 0.05, "%0.2f s", 0.15, "How long the bar-end flash pulse lasts.")
    tune_slider("Left Text X Offset %", "left_text_x_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Left text horizontal offset, percent of bar width.")
    tune_slider("Left Text Y Offset %", "left_text_y_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Left text vertical offset, percent of bar width.")
    tune_slider("Center Text X Offset %", "center_text_x_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Center text horizontal offset, percent of bar width.")
    tune_slider("Center Text Y Offset %", "center_text_y_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Center text vertical offset, percent of bar width.")
    tune_slider("Right Text X Offset %", "right_text_x_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Right text horizontal offset, percent of bar width.")
    tune_slider("Right Text Y Offset %", "right_text_y_percent_offset", -100, 100, 0.5, "%0.1f%%", 0, "Right text vertical offset, percent of bar width.")
    tune_slider("GCD 1.5s Marker Width", "gcd1a_marker_width", 1, 6, 1, "%d px", 2, "Width of the 1.5s GCD marker tick.")
    tune_slider("GCD 1.0s Marker Width", "gcd1b_marker_width", 1, 6, 1, "%d px", 2, "Width of the 1.0s GCD marker tick.")
    tune_slider("GCD 1.5s Marker Height", "gcd1a_marker_fractional_height", 1, 100, 1, "%d%%", 0.25, "Height of the 1.5s GCD marker as a percent of the bar.",
        function(v) return v * 100 end, function(v) return v / 100 end)
    tune_slider("GCD 1.0s Marker Height", "gcd1b_marker_fractional_height", 1, 100, 1, "%d%%", 0.25, "Height of the 1.0s GCD marker as a percent of the bar.",
        function(v) return v * 100 end, function(v) return v / 100 end)
    ---@param title string
    ---@param desc string
    ---@param key string
    ---@return table
    local function tune_color(title, desc, key)
        return tune_place(create_color_swatch_card(p, half_w, title, desc,
            function()
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                return (h and h[key]) or { 255, 255, 255, 1 }
            end,
            function(new_col)
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, target_hand(cur))
                if h then h[key] = new_col; refresh_bars_ui(cur) end
            end,
            "Click to customize " .. title .. "."))
    end
    tune_color("GCD 1.5s Marker Color", "Top GCD marker tick color.", "gcd1a_marker_color")
    tune_color("GCD 1.0s Marker Color", "Bottom GCD marker tick color.", "gcd1b_marker_color")

    -- Global latency / strata / class-module controls (2026-12-13 census):
    -- profile-level keys whose AceConfig widgets sat in preset tables that
    -- generate_top_level_options_table overwrites (see option_tables.lua),
    -- leaving consumers with no reachable surface. All read/write
    -- cur.db.profile; setters re-run the same refresh calls the options
    -- latency/strata setters make.
    local _, glob_hdr = create_section_header(p, last_tune or tune_hdr, -14,
        "|cffe836ffGlobal|r |cffffffffLatency, Strata & Class Module|r",
        "Profile-wide latency, frame strata and class-module settings.", CARD_W)
    local glob_row = 0
    ---@param card table
    ---@return table
    local function glob_place(card)
        glob_row = glob_row + 1
        local col = (glob_row - 1) % 2
        local row = math.floor((glob_row - 1) / 2)
        card:SetPoint("TOPLEFT", glob_hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 54))
        sync_list[#sync_list + 1] = card
        return card
    end
    ---@param cur table?
    ---@return table?
    local function profile_db(cur)
        return cur and cur.db and cur.db.profile or nil
    end
    ---@param cur table?
    local function refresh_latency(cur)
        if cur then
            if type(cur.set_adjusted_latencies) == "function" then pcall(cur.set_adjusted_latencies, cur) end
            if type(cur.set_gcd_times_before_swing_seconds) == "function" then pcall(cur.set_gcd_times_before_swing_seconds, cur) end
        end
        refresh_bars_ui(cur)
    end
    ---@param cur table?
    local function refresh_strata(cur)
        if cur and type(cur.configure_frame_strata) == "function" then
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                pcall(cur.configure_frame_strata, cur, hn)
            end
        end
    end
    ---@param title string
    ---@param key string
    ---@param choices table
    ---@param fallback string
    ---@param tip? string
    ---@param on_set? fun(cur: table?)
    ---@return table
    local function glob_cycle(title, key, choices, fallback, tip, on_set)
        return glob_place(create_cycle_card(p, half_w, title, choices,
            function()
                local prof = profile_db(frame.ST or get_addon())
                return (prof and prof[key]) or fallback
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local prof = profile_db(cur)
                if prof then
                    prof[key] = v
                    if on_set then on_set(cur) else refresh_bars_ui(cur) end
                end
            end,
            tip))
    end
    ---@param title string
    ---@param key string
    ---@param min_v number
    ---@param max_v number
    ---@param step_v number
    ---@param fmt string
    ---@param fallback number
    ---@param tip? string
    ---@param to_display? fun(v: number): number
    ---@param from_display? fun(v: number): number
    ---@param on_set? fun(cur: table?)
    ---@return table
    local function glob_slider(title, key, min_v, max_v, step_v, fmt, fallback, tip, to_display, from_display, on_set)
        return glob_place(create_slider_card(p, half_w, title, min_v, max_v, step_v, fmt,
            function()
                local prof = profile_db(frame.ST or get_addon())
                local v = (prof and tonumber(prof[key])) or fallback
                if to_display then v = to_display(v) end
                return v
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local prof = profile_db(cur)
                if prof then
                    prof[key] = from_display and from_display(v) or v
                    if on_set then on_set(cur) else refresh_bars_ui(cur) end
                end
            end,
            tip, to_display and to_display(fallback) or fallback))
    end
    glob_cycle("Class Module", "class_activation", {
        { value = "Auto", label = "Auto (your class)" },
        { value = "DRUID", label = "Druid" }, { value = "HUNTER", label = "Hunter" },
        { value = "PALADIN", label = "Paladin" }, { value = "ROGUE", label = "Rogue" },
        { value = "SHAMAN", label = "Shaman" }, { value = "WARRIOR", label = "Warrior" },
    }, "Auto", "Which class module activates. Applies at the next login or reload.", function() end)
    glob_cycle("GCD Marker Offset Mode", "gcd_marker_offset_mode", {
        { value = "None", label = "None" }, { value = "Fixed", label = "Fixed" },
        { value = "Dynamic", label = "Dynamic" }, { value = "Calibrated", label = "Calibrated" },
    }, "None", "Fixed applies the ms offset below; Dynamic scales with latency; Calibrated combines both.", refresh_latency)
    glob_cycle("Frame Strata", "frame_strata", {
        { value = "BACKGROUND", label = "BACKGROUND" }, { value = "LOW", label = "LOW" }, { value = "MEDIUM", label = "MEDIUM" },
    }, "MEDIUM", "Frame strata for the addon's timers. Anything above MEDIUM is not offered.", refresh_strata)
    glob_slider("Bar Full Delay", "bar_full_delay", 0, 1000, 10, "%d ms", 0.05,
        "Delay before a filled bar flips to its inactive state (smooths latency flicker).",
        function(v) return v * 1000 end, function(v) return v / 1000 end, refresh_bars_ui)
    glob_slider("Fixed Latency Offset", "latency_linear_offset", 0, 200, 1, "%d ms", 0,
        "Fixed millisecond offset added to latency marker positions.", nil, nil, refresh_latency)
    glob_slider("Latency Scale", "latency_scale_factor", 50, 200, 5, "%d%%", 1,
        "Scale factor applied to measured latency.",
        function(v) return v * 100 end, function(v) return v / 100 end, refresh_latency)
    glob_slider("Deadzone Scale", "deadzone_scale_factor", 50, 200, 5, "%d%%", 1.1,
        "Scale factor for the latency deadzone width.",
        function(v) return v * 100 end, function(v) return v / 100 end, refresh_bars_ui)
    glob_slider("Draw Level", "draw_level", 1, 100, 1, "%d", 10,
        "Draw level of the timer frames within their strata.", nil, nil, refresh_strata)

    p:SetHeight(670 + (math.ceil(tune_row / 2) * 54) + 30 + (math.ceil(glob_row / 2) * 54) + 42)

    refresh_hooks[#refresh_hooks + 1] = function()
        for i = 1, #sync_list do sync_list[i]:Sync() end
    end
end

---@param frame table
---@param p table
---@param CARD_W number
---@param refresh_hooks table
local function build_appearance_page(frame, p, CARD_W, refresh_hooks)
    local sync_list = {}

    local preview_card = CreateFrame("Frame", nil, p)
    preview_card:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
    preview_card:SetSize(CARD_W, 74)
    paint_flat_box(preview_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local prev_lbl = preview_card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    prev_lbl:SetPoint("TOPLEFT", preview_card, "TOPLEFT", 12, -8)
    prev_lbl:SetText("|cffe836ffLive Swing Bar Preview|r")

    local prev_bar_bg = CreateFrame("Frame", nil, preview_card)
    prev_bar_bg:SetPoint("TOPLEFT", prev_lbl, "BOTTOMLEFT", 0, -8)
    prev_bar_bg:SetSize(CARD_W - 24, 24)
    paint_flat_box(prev_bar_bg, { 0, 0, 0, 1 }, DASH_THEME.borderSteel)

    local prev_fill = prev_bar_bg:CreateTexture(nil, "ARTWORK")
    prev_fill:SetTexture(WHITE8X8)
    prev_fill:SetPoint("TOPLEFT", prev_bar_bg, "TOPLEFT", 1, -1)
    prev_fill:SetPoint("BOTTOMLEFT", prev_bar_bg, "BOTTOMLEFT", 1, 1)
    prev_fill:SetWidth(math.floor((CARD_W - 26) * 0.65))

    local prev_spark = prev_bar_bg:CreateTexture(nil, "OVERLAY")
    prev_spark:SetTexture(WHITE8X8)
    prev_spark:SetSize(2, 22)
    prev_spark:SetPoint("CENTER", prev_fill, "RIGHT", 0, 0)

    local color_specs = {
        {
            title = "Primary Bar Fill Color",
            desc = "Main fill color of your primary swing bar.",
            tip = "Click to open the RGBA color picker for your primary swing bar fill.",
            key = "bar_color_default",
        },
        {
            title = "Bar Background Color",
            desc = "Backdrop color behind the active swing progress fill.",
            tip = "Click to customize the swing bar background color and opacity.",
            key = "background_color",
        },
        {
            title = "Bar Border Color",
            desc = "Outer frame border around each swing bar.",
            tip = "Click to customize the swing bar border color.",
            key = "border_color",
        },
        {
            title = "Swing Spark Color",
            desc = "Color of the leading-edge swing spark indicator.",
            tip = "Click to customize the leading-edge spark color.",
            key = "spark_color",
        },
        {
            title = "Deadzone / Clip Zone Color",
            desc = "Color of the unsafe end-zone / deadzone overlay.",
            tip = "Click to customize the deadzone / Auto Shot clip zone tint.",
            key = "deadzone_bar_color",
        },
        {
            title = "GCD Underlay Color",
            desc = "Fill color of the global cooldown underlay.",
            tip = "Click to customize the GCD underlay bar color.",
            key = "bar_color_gcd",
        },
        {
            title = "Bar Text Color",
            desc = "Font color for speed, range, and timer text.",
            tip = "Click to customize the swing bar text color.",
            key = "text_color",
        },
        {
            title = "Bar Flash Color",
            desc = "Color of the bar-end flash pulse.",
            tip = "Click to customize the swing-end flash pulse color.",
            key = "flash_color",
        },
    }
    for i = 1, #color_specs do
        local cs = color_specs[i]
        local sw = create_color_swatch_card(p, CARD_W, cs.title, cs.desc,
            function()
                local cur = frame.ST or get_addon()
                local h = get_hand_db(cur, primary_hand_for(cur))
                return h and h[cs.key]
            end,
            function(new_col)
                local cur = frame.ST or get_addon()
                if cs.key == "bar_color_default" then
                    local h = get_hand_db(cur, primary_hand_for(cur))
                    if h then h[cs.key] = new_col end
                else
                    for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                        local h = get_hand_db(cur, hn)
                        if h then h[cs.key] = { new_col[1], new_col[2], new_col[3], new_col[4] } end
                    end
                end
                refresh_bars_ui(cur)
            end,
            cs.tip)
        sw:SetPoint("TOPLEFT", preview_card, "BOTTOMLEFT", 0, -8 - ((i - 1) * 48))
        sync_list[#sync_list + 1] = sw
    end

    local quick_card = CreateFrame("Frame", nil, p)
    quick_card:SetPoint("TOPLEFT", preview_card, "BOTTOMLEFT", 0, -8 - (#color_specs * 48))
    quick_card:SetSize(CARD_W, 44)
    paint_flat_box(quick_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local q_lbl = quick_card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    q_lbl:SetPoint("LEFT", quick_card, "LEFT", 12, 0)
    q_lbl:SetText("Quick Fill Color:")

    local class_col_btn = create_action_btn(quick_card, 145, 26, "Class Color", "plain", function()
        local cur = frame.ST or get_addon()
        local cls = cur and cur.player_class
        if cls and st.api and type(st.api.get_class_color_table) == "function" then
            local c = st.api.get_class_color_table(cls, 1)
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.bar_color_default = { c[1], c[2], c[3], c[4] } end
            end
            refresh_bars_ui(cur)
            frame:RefreshAll()
        end
    end, "Blizzard Class Color", "Apply your class's official Blizzard RAID_CLASS_COLORS tint to all hands.")
    class_col_btn:SetPoint("LEFT", q_lbl, "RIGHT", 12, 0)

    local hunter_deep_btn = create_action_btn(quick_card, 165, 26, "Deep Hunter Green", "emerald", function()
        local cur = frame.ST or get_addon()
        for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
            local h = get_hand_db(cur, hn)
            if h then h.bar_color_default = { 6, 143, 47, 1.0 } end
        end
        refresh_bars_ui(cur)
        frame:RefreshAll()
    end, "Deep Hunter Green (#068F2F)", "Apply classic vibrant Hunter Green instead of Blizzard's pale olive #ABD473.")
    hunter_deep_btn:SetPoint("LEFT", class_col_btn, "RIGHT", 8, 0)

    local text_card = CreateFrame("Frame", nil, p)
    text_card:SetPoint("TOPLEFT", quick_card, "BOTTOMLEFT", 0, -8)
    text_card:SetSize(CARD_W, 44)
    paint_flat_box(text_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    attach_tooltip(text_card, "Bar Text Overlays", "Toggle Left (Attack Speed), Center (Range), and Right (Swing Timer) text.")

    local t_lbl = text_card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    t_lbl:SetPoint("LEFT", text_card, "LEFT", 12, 0)
    t_lbl:SetText("Bar Texts:")

    local text_specs = {
        { key = "left_text_enabled",   label = "Left (Speed)" },
        { key = "center_text_enabled", label = "Center (Range)" },
        { key = "right_text_enabled",  label = "Right (Timer)" },
    }
    local text_btns = {}
    for idx = 1, #text_specs do
        local ts = text_specs[idx]
        local tb = create_action_btn(text_card, 128, 26, ts.label, "plain", function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            if h then
                h[ts.key] = (h[ts.key] == false)
                refresh_bars_ui(cur)
                frame:RefreshAll()
            end
        end, ts.label, "Toggle " .. ts.label .. " text on the primary swing bar.")
        tb:SetPoint("RIGHT", text_card, "RIGHT", -12 - ((#text_specs - idx) * 134), 0)
        text_btns[ts.key] = tb
    end

    local bw_slider = create_slider_card(p, CARD_W, "Bar Border Width", 0, 6, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.border_width) or 2
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.border_width = v end
            end
            refresh_bars_ui(cur)
        end,
        "Adjust the border thickness (in pixels) around the swing bars.")
    bw_slider:SetPoint("TOPLEFT", text_card, "BOTTOMLEFT", 0, -8)
    sync_list[#sync_list + 1] = bw_slider

    local half_w = math.floor((CARD_W - 10) / 2)
    local tex_cycle = create_cycle_card(p, half_w, "Bar Texture",
        {
            { value = "Wglass",     label = "Wglass" },
            { value = "Blizzard",   label = "Blizzard" },
            { value = "Solid",      label = "Solid" },
            { value = "Minimalist", label = "Minimalist" },
        },
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.bar_texture_key) or "Wglass"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.bar_texture_key = v end
            end
            refresh_bars_ui(cur)
        end,
        "Cycle the statusbar fill texture across your swing bars.")
    tex_cycle:SetPoint("TOPLEFT", bw_slider, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = tex_cycle

    local out_cycle = create_cycle_card(p, half_w, "Font Outline",
        {
            -- bars.lua's outline map keys are none/outline/thickoutline/
            -- monochrome; this cycle used to write "thick", which maps to nil.
            { value = "outline",      label = "Outline" },
            { value = "thickoutline", label = "Thick Outline" },
            { value = "none",         label = "None" },
            { value = "monochrome",   label = "Monochrome" },
        },
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.text_outline_key) or "outline"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            for _, hn in ipairs({ "mainhand", "offhand", "ranged" }) do
                local h = get_hand_db(cur, hn)
                if h then h.text_outline_key = v end
            end
            refresh_bars_ui(cur)
        end,
        "Cycle the font outline style for swing bar text.")
    out_cycle:SetPoint("LEFT", tex_cycle, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = out_cycle

    local ltxt_cycle = create_cycle_card(p, half_w, "Left Text Mode",
        {
            { value = "attack_speed", label = "Attack Speed" },
            { value = "swing_timer",  label = "Swing Timer" },
            { value = "range_finder", label = "Range Finder" },
        },
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.left_text_key) or "attack_speed"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            if h then h.left_text_key = v; refresh_bars_ui(cur) end
        end,
        "Choose what the left text slot on your primary bar displays.")
    ltxt_cycle:SetPoint("TOPLEFT", tex_cycle, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = ltxt_cycle

    local rtxt_cycle = create_cycle_card(p, half_w, "Right Text Mode",
        {
            { value = "swing_timer",  label = "Swing Timer" },
            { value = "attack_speed", label = "Attack Speed" },
            { value = "range_finder", label = "Range Finder" },
        },
        function()
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            return (h and h.right_text_key) or "swing_timer"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local h = get_hand_db(cur, primary_hand_for(cur))
            if h then h.right_text_key = v; refresh_bars_ui(cur) end
        end,
        "Choose what the right text slot on your primary bar displays.")
    rtxt_cycle:SetPoint("LEFT", ltxt_cycle, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = rtxt_cycle

    p:SetHeight(720)

    refresh_hooks[#refresh_hooks + 1] = function(cur_st)
        for i = 1, #sync_list do sync_list[i]:Sync() end
        local h = get_hand_db(cur_st, primary_hand_for(cur_st))
        if h then
            local br, bg, bb, ba = db_color_to_rgb(h.bar_color_default)
            prev_fill:SetVertexColor(br, bg, bb, ba)
            local bgr, bgg, bgb, bga = db_color_to_rgb(h.background_color)
            local bdr, bdg, bdb, bda = db_color_to_rgb(h.border_color)
            set_flat_colors(prev_bar_bg, { bgr, bgg, bgb, bga }, { bdr, bdg, bdb, bda })
            local sr, sg, sb, sa = db_color_to_rgb(h.spark_color)
            prev_spark:SetVertexColor(sr, sg, sb, sa)
            prev_spark:SetWidth(math.max(2, tonumber(h.spark_width) or 2))
            for k, tb in pairs(text_btns) do
                if h[k] ~= false then
                    set_flat_colors(tb, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
                else
                    set_flat_colors(tb, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                end
            end
        end
    end
end

---@param frame table
---@param p table
---@param CARD_W number
---@param refresh_hooks table
---@param ST? table
local function build_hud_page(frame, p, CARD_W, refresh_hooks, ST)
    local sync_list = {}
    local specs = {
        {
            title = "Main Cooldown HUD",
            desc = "Main cooldown & rotation icon row.",
            tip = "Toggle the Main Cooldown HUD.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.hud_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.hud_enabled = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Left Trap / Tools Bar",
            desc = "Traps, totems, shouts, or seals.",
            tip = "Toggle the left-side Class Tools / Trap / Totem bar.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.class_tools_hud_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.class_tools_hud_enabled = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Right Utility Cooldown Bar",
            desc = "Defensives, interrupts & racials.",
            tip = "Toggle the right-side Utility Cooldown grid.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.utility_hud_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.utility_hud_enabled = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Buffs / Procs Row",
            desc = "Centered player buffs & procs.",
            tip = "Toggle the centered Buffs/Procs aura row above your bar.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.aura_icons_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.aura_icons_enabled = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Target Debuffs Row",
            desc = "Own-caster debuffs on target.",
            tip = "Toggle the centered Target Debuffs aura row.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.aura_icons_show_debuffs ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.aura_icons_show_debuffs = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Pandemic Border Glow",
            desc = "Class-colour border in the refresh window.",
            tip = "Class-colour border while an aura is in its pandemic (carry-over) window — the last-refresh zone. Duration text also takes class colour in the final 4s. Read when aura icons are created, so reload to re-apply.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.aura_icons_pandemic_glow ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.aura_icons_pandemic_glow = v; refresh_hud_ui(cur) end end,
        },
        {
            title = "Zoomed / Borderless Icons",
            desc = "Trim inner icon borders on HUD.",
            tip = "Crop Blizzard's outer icon edge on the Main Cooldown HUD.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.hud_zoom ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.hud_zoom = v; refresh_hud_ui(cur) end end,
        },
    }
    local half_w = math.floor((CARD_W - 10) / 2)
    for i = 1, #specs do
        local sp = specs[i]
        local card = create_toggle_card(p, half_w, sp.title, sp.desc,
            function() return sp.get(frame.ST or get_addon()) end,
            function(v) sp.set(frame.ST or get_addon(), v) end,
            sp.tip)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", col * (half_w + 10), -(row * 48))
        sync_list[#sync_list + 1] = card
    end
    local hud_rows = math.ceil(#specs / 2)

    local hud_sz = create_slider_card(p, half_w, "Main HUD Icon Size", 20, 56, 2, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.hud_icon_size) or 36
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.hud_icon_size = v; refresh_hud_ui(cur) end
        end,
        "Adjust the icon size of the Main Cooldown HUD.")
    hud_sz:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -(hud_rows * 48) - 4)
    sync_list[#sync_list + 1] = hud_sz

    local util_sz = create_slider_card(p, half_w, "Utility Icon Size", 20, 48, 2, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.utility_hud_icon_size) or 28
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.utility_hud_icon_size = v; refresh_hud_ui(cur) end
        end,
        "Adjust the icon size of the Right Utility Cooldown Bar.")
    util_sz:SetPoint("LEFT", hud_sz, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = util_sz

    local aura_sz = create_slider_card(p, half_w, "Aura Icon Width", 18, 40, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.aura_icons_size) or 25
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.aura_icons_size = v; refresh_hud_ui(cur) end
        end,
        "Adjust the width of Buff/Proc and Target Debuff aura icons.")
    aura_sz:SetPoint("TOPLEFT", hud_sz, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = aura_sz

    local aura_ht = create_slider_card(p, half_w, "Aura Icon Height", 14, 36, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.aura_icons_height) or 20
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.aura_icons_height = v; refresh_hud_ui(cur) end
        end,
        "Adjust the height of Buff/Proc and Target Debuff aura icons.")
    aura_ht:SetPoint("LEFT", aura_sz, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = aura_ht

    local aura_sp = create_slider_card(p, half_w, "Aura Icon Spacing", 0, 10, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.aura_icons_spacing) or 2
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.aura_icons_spacing = v; refresh_hud_ui(cur) end
        end,
        "Adjust the horizontal spacing between aura icons.")
    aura_sp:SetPoint("TOPLEFT", aura_sz, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = aura_sp

    local hud_sc = create_slider_card(p, half_w, "Main HUD Scale", 50, 200, 5, "%d%%",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return math.floor((((d and d.hud_scale) or 1.0) * 100) + 0.5)
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.hud_scale = v / 100; refresh_hud_ui(cur) end
        end,
        "Scale the overall size of the Main Cooldown HUD.")
    hud_sc:SetPoint("LEFT", aura_sp, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = hud_sc

    local cols_card = CreateFrame("Frame", nil, p)
    cols_card:SetPoint("TOPLEFT", aura_sp, "BOTTOMLEFT", 0, -6)
    cols_card:SetSize(CARD_W, 44)
    paint_flat_box(cols_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    attach_tooltip(cols_card, "Utility Bar Icons Per Row",
        "Choose how many icons appear on each row of the Right Utility HUD before wrapping.")

    local cols_lbl = cols_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    cols_lbl:SetPoint("LEFT", cols_card, "LEFT", 12, 0)
    cols_lbl:SetText("Utility Bar Icons Per Row")

    local col_btns = {}
    local choices = { 3, 4, 6 }
    for idx = 1, #choices do
        local n = choices[idx]
        local b = create_action_btn(cols_card, 48, 26, tostring(n), "plain", function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then
                d.utility_hud_cols = n
                refresh_hud_ui(cur)
                frame:RefreshAll()
            end
        end, tostring(n) .. " Icons Per Row", "Wrap Utility HUD to a new row after " .. tostring(n) .. " icons.")
        b:SetPoint("RIGHT", cols_card, "RIGHT", -12 - ((#choices - idx) * 56), 0)
        col_btns[n] = b
    end

    local locks_card = CreateFrame("Frame", nil, p)
    locks_card:SetPoint("TOPLEFT", cols_card, "BOTTOMLEFT", 0, -6)
    locks_card:SetSize(CARD_W, 44)
    paint_flat_box(locks_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
    attach_tooltip(locks_card, "HUD Frame Locks",
        "Unlock any HUD frame to drag it directly with the mouse, then lock it again to make it click-through.")

    local locks_lbl = locks_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    locks_lbl:SetPoint("LEFT", locks_card, "LEFT", 12, 0)
    locks_lbl:SetText("HUD Frame Locks:")

    local lock_specs = {
        { key = "hud_locked",             label = "Main HUD" },
        { key = "class_tools_hud_locked", label = "Tools Bar" },
        { key = "utility_hud_locked",     label = "Utility Bar" },
    }
    local lock_btns = {}
    for idx = 1, #lock_specs do
        local ls = lock_specs[idx]
        local b = create_action_btn(locks_card, 118, 26, ls.label, "plain", function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then
                d[ls.key] = (d[ls.key] == false)
                refresh_hud_ui(cur)
                frame:RefreshAll()
            end
        end, "Lock / Unlock " .. ls.label, "Toggle mouse dragging and click-through state for " .. ls.label .. ".")
        b:SetPoint("RIGHT", locks_card, "RIGHT", -12 - ((#lock_specs - idx) * 124), 0)
        lock_btns[ls.key] = b
    end

    local hud_sp = create_slider_card(p, half_w, "Main HUD Spacing", 0, 14, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.hud_spacing) or 4
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.hud_spacing = v; refresh_hud_ui(cur) end
        end,
        "Horizontal or vertical gap between Main HUD icons.")
    hud_sp:SetPoint("TOPLEFT", locks_card, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = hud_sp

    local util_sc = create_slider_card(p, half_w, "Utility Bar Scale", 50, 200, 5, "%d%%",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return math.floor((((d and d.utility_hud_scale) or 1.0) * 100) + 0.5)
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.utility_hud_scale = v / 100; refresh_hud_ui(cur) end
        end,
        "Scale the Right Utility Cooldown Bar.")
    util_sc:SetPoint("LEFT", hud_sp, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = util_sc

    local tools_sz = create_slider_card(p, half_w, "Tools Bar Icon Size", 20, 48, 2, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.class_tools_hud_icon_size) or 28
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.class_tools_hud_icon_size = v; refresh_hud_ui(cur) end
        end,
        "Adjust the icon size of the Left Class Tools / Trap / Totem bar.")
    tools_sz:SetPoint("TOPLEFT", hud_sp, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = tools_sz

    local util_bd = create_slider_card(p, half_w, "Utility Border Size", 0, 4, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.utility_hud_border_size) or 1
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.utility_hud_border_size = v; refresh_hud_ui(cur) end
        end,
        "Adjust the border thickness around Utility HUD icons.")
    util_bd:SetPoint("LEFT", tools_sz, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = util_bd

    local orient_cycle = create_cycle_card(p, half_w, "Main HUD Orientation",
        {
            { value = "horizontal", label = "Horizontal" },
            { value = "vertical",   label = "Vertical" },
        },
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.hud_orientation) or "horizontal"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.hud_orientation = v; refresh_hud_ui(cur) end
        end,
        "Switch Main Cooldown HUD between a horizontal row and vertical column.")
    orient_cycle:SetPoint("TOPLEFT", tools_sz, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = orient_cycle

    local aura_dir = create_cycle_card(p, half_w, "Aura Row Growth",
        {
            { value = "right", label = "Grow Right" },
            { value = "left",  label = "Grow Left" },
        },
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.aura_icons_grow) or "right"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.aura_icons_grow = v; refresh_hud_ui(cur) end
        end,
        "Direction new Buff/Debuff icons grow inside each aura row.")
    aura_dir:SetPoint("LEFT", orient_cycle, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = aura_dir

    -- Per-ability HUD switches with icons (2026-12-12): Main HUD, Utility HUD
    -- and Class Tools HUD slots for the active class, each card toggling the
    -- exact db key its consumer gates on. Main HUD keeps its shipped-defaults
    -- contract (getter rawget == true, the shape hud.lua/providers read);
    -- Utility/Tools keys are NEW and ship nil-safe: absent = ON (== false hides),
    -- so existing profiles keep today's always-shown behaviour with no migration.
    -- Read rawget everywhere (AceDB '**' trap: a plain read of a missing key on a
    -- '**' row materialises junk); setters write the explicit boolean.
    -- Forever Main-HUD source is forever_guide.get_hud_slots with the
    -- hud_forever_show_ namespace (the pre-2026-12-12 HUD_SLOTS_FOREVER read was
    -- dead - that field never existed - so Forever toggles wrote hud_show_ keys
    -- the Forever HUD never reads; mirrors option_tables hud_slot_toggles_for).
    local active_cls = (ST and ST.player_class) or "WARRIOR"
    local cls_tbl = ST and ST[active_cls]
    local total_slot_rows = 0
    local section_anchor = orient_cycle

    ---@param fetch fun(): table?
    ---@return table
    local function safe_slot_list(fetch)
        local ok, list = pcall(fetch)
        if ok and type(list) == "table" then
            return list
        end
        return {}
    end

    local header_count = 0
    ---@param header_text string
    ---@param slots table?
    ---@param prefix string
    ---@param nil_means_on? boolean
    ---@param desc_text? string
    ---@param tip_suffix string
    ---@param section_desc? string
    ---@return number
    local function ability_section(header_text, slots, prefix, nil_means_on, desc_text, tip_suffix, section_desc)
        local _, hdr = create_section_header(p, section_anchor, -10, header_text, section_desc, CARD_W)
        header_count = header_count + 1
        local count = 0
        local last_row_first = nil
        if type(slots) == "table" then
            for idx = 1, #slots do
                local sl = slots[idx]
                if type(sl) == "table" and type(sl.key) == "string" and sl.key ~= "" then
                    count = count + 1
                    local skey = prefix .. sl.key
                    local slot_ref = sl
                    local scard = create_ability_toggle_card(p, half_w,
                        sl.title or sl.key, desc_text,
                        function()
                            local cur = frame.ST or get_addon()
                            local d = get_class_db(cur)
                            if not d then
                                return false
                            end
                            if nil_means_on then
                                return rawget(d, skey) ~= false
                            end
                            return rawget(d, skey) == true
                        end,
                        function(v)
                            local cur = frame.ST or get_addon()
                            local d = get_class_db(cur)
                            if d then d[skey] = v; refresh_hud_ui(cur) end
                        end,
                        "Toggle " .. tostring(sl.title or sl.key) .. tip_suffix,
                        function()
                            return dashboard_slot_icon(slot_ref)
                        end)
                    local col = (count - 1) % 2
                    local row = math.floor((count - 1) / 2)
                    scard:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -6 - (row * 48))
                    if col == 0 then
                        last_row_first = scard
                    end
                    sync_list[#sync_list + 1] = scard
                end
            end
        end
        local rows = math.ceil(count / 2)
        total_slot_rows = total_slot_rows + rows
        section_anchor = last_row_first or hdr
        return rows
    end

    -- Main HUD slots.
    local main_slots = nil
    local main_prefix = "hud_show_"
    if st.family == "FOREVER" then
        main_prefix = "hud_forever_show_"
        local fg = st.forever_guide
        if type(fg) == "table" and type(fg.get_hud_slots) == "function" then
            local fg_slots = safe_slot_list(function()
                return fg.get_hud_slots(active_cls)
            end)
            if #fg_slots > 0 then
                main_slots = fg_slots
            end
        end
    end
    if main_slots == nil then
        main_slots = (type(cls_tbl) == "table" and cls_tbl.HUD_SLOTS) or {}
    end
    ability_section("|cffe836ff" .. active_cls .. "|r |cffffffffMain HUD Slots|r",
        main_slots, main_prefix, false, "Show on Main HUD",
        " on your Main Cooldown HUD.",
        "Cooldown icons shown on the Main HUD strip.")

    -- Utility HUD slots (new per-ability keys; consumers gate in layout).
    local uh_mod = st.utility_hud
    local utility_slots = {}
    if type(uh_mod) == "table" and type(uh_mod.get_slots) == "function" then
        utility_slots = safe_slot_list(function()
            return uh_mod.get_slots(active_cls)
        end)
    end
    ability_section("|cffe836ff" .. active_cls .. "|r |cffffffffUtility HUD Slots|r",
        utility_slots, "utility_hud_show_", true, "Show on Utility HUD",
        " on your Utility HUD.",
        "Defensives, interrupts and consumables on the right Utility HUD.")

    -- Class Tools HUD slots (new per-ability keys; consumers gate in layout).
    local cth_mod = st.class_tools_hud
    local tools_slots = {}
    if type(cth_mod) == "table" and type(cth_mod.get_slots) == "function" then
        tools_slots = safe_slot_list(function()
            return cth_mod.get_slots(active_cls)
        end)
    end
    ability_section("|cffe836ff" .. active_cls .. "|r |cffffffffClass Tools HUD Slots|r",
        tools_slots, "class_tools_hud_show_", true, "Show on Class Tools HUD",
        " on your Class Tools HUD.",
        "Traps, totems and class tools on the left Class Tools HUD.")

    -- HUD styling, side-HUD text/style, and the rotation label (2026-12-13
    -- census): consumer keys with AceConfig widgets that had no dashboard
    -- surface. Reads use rawget like ability_section ('**' trap); every key
    -- here ships a class_defaults value, so materialised profiles answer
    -- exactly. Frame positions (x/y) stay with Design Mode drag.
    local extra_rows = 0
    local extra_anchor = section_anchor
    ---@param text string
    ---@param section_desc? string
    ---@return fun(card: table): table
    local function begin_section(text, section_desc)
        local _, hdr = create_section_header(p, extra_anchor, -14, text, section_desc, CARD_W)
        header_count = header_count + 1
        extra_anchor = hdr
        local n = 0
        return function(card)
            n = n + 1
            local col = (n - 1) % 2
            local row = math.floor((n - 1) / 2)
            card:SetPoint("TOPLEFT", hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 54))
            if col == 0 then
                extra_rows = extra_rows + 1
                extra_anchor = card
            end
            sync_list[#sync_list + 1] = card
            return card
        end
    end
    ---@param place fun(card: table): table
    ---@param title string
    ---@param desc string
    ---@param key string
    ---@param nil_means_on? boolean
    ---@param tip? string
    ---@return table
    local function style_toggle(place, title, desc, key, nil_means_on, tip)
        return place(create_toggle_card(p, half_w, title, desc,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if not d then return false end
                if nil_means_on then return rawget(d, key) ~= false end
                return rawget(d, key) == true
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[key] = v; refresh_hud_ui(cur) end
            end,
            tip))
    end
    ---@param place fun(card: table): table
    ---@param title string
    ---@param key string
    ---@param cycle_choices table
    ---@param fallback string
    ---@param tip? string
    ---@return table
    local function style_cycle(place, title, key, cycle_choices, fallback, tip)
        return place(create_cycle_card(p, half_w, title, cycle_choices,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                return (d and d[key]) or fallback
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[key] = v; refresh_hud_ui(cur) end
            end,
            tip))
    end
    ---@param place fun(card: table): table
    ---@param title string
    ---@param key string
    ---@param min_v number
    ---@param max_v number
    ---@param step_v number
    ---@param fmt string
    ---@param fallback number
    ---@param tip? string
    ---@param to_display? fun(v: number): number
    ---@param from_display? fun(v: number): number
    ---@return table
    local function style_slider(place, title, key, min_v, max_v, step_v, fmt, fallback, tip, to_display, from_display)
        return place(create_slider_card(p, half_w, title, min_v, max_v, step_v, fmt,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                local v = (d and tonumber(d[key])) or fallback
                if to_display then v = to_display(v) end
                return v
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then
                    d[key] = from_display and from_display(v) or v
                    refresh_hud_ui(cur)
                end
            end,
            tip, to_display and to_display(fallback) or fallback))
    end
    ---@param place fun(card: table): table
    ---@param title string
    ---@param desc string
    ---@param key string
    ---@return table
    local function style_color(place, title, desc, key)
        return place(create_color_swatch_card(p, half_w, title, desc,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                return (d and d[key]) or { 255, 255, 255, 1 }
            end,
            function(new_col)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[key] = new_col; refresh_hud_ui(cur) end
            end,
            "Click to customize " .. title .. "."))
    end
    local outline_choices = {
        { value = "_none", label = "None" },
        { value = "outline", label = "Outline" },
        { value = "thick_outline", label = "Thick Outline" },
    }
    local font_choices = lsm_choices("font", {
        { value = "Expressway", label = "Expressway" },
        { value = "Friz Quadrata TT", label = "Friz Quadrata TT" },
    })
    local visibility_choices = {
        { value = "always", label = "Always" },
        { value = "in_combat", label = "In Combat" },
    }
    local visibility3_choices = {
        { value = "always", label = "Always" },
        { value = "in_combat", label = "In Combat" },
        { value = "in_combat_or_target", label = "In Combat or Target" },
    }
    local orientation_choices = {
        { value = "grid", label = "Grid" },
        { value = "horizontal", label = "Horizontal" },
        { value = "vertical", label = "Vertical" },
    }

    local style_place = begin_section("|cffe836ffHUD|r |cffffffffStyling|r",
        "Countdown text, glow and tints for Main HUD icons.")
    style_toggle(style_place, "Countdown Text", "Show remaining-time numbers on Main HUD icons.", "hud_show_text", true, "Show the remaining-time text on Main Cooldown HUD icons.")
    style_toggle(style_place, "Match Bar Width", "Stretch the row to the swing bar width.", "hud_match_bar_width", false, "Make the horizontal Main HUD row match your swing bar width.")
    style_toggle(style_place, "Proc Glow", "Glow icons while their proc is up.", "hud_glow_enabled", true, "Glow Main HUD icons while their proc/glow state is active.")
    style_toggle(style_place, "Desaturate Ready Icons", "Grey icons on cooldown or unusable.", "hud_desaturate", true, "Desaturate Main HUD icons that are on cooldown or unusable.")
    style_toggle(style_place, "Mana Tint", "Tint icons when out of mana.", "hud_mana_tint", true, "Apply the mana tint to Main HUD icons you cannot afford.")
    style_toggle(style_place, "Range Tint", "Tint icons when out of range.", "hud_range_tint", true, "Apply the range tint to Main HUD icons out of range.")
    style_cycle(style_place, "Main HUD Visibility", "hud_visibility_key", visibility3_choices, "always", "When the Main Cooldown HUD is visible.")
    style_cycle(style_place, "Countdown Font", "hud_font", font_choices, "Expressway", "Font of the Main HUD countdown numbers.")
    style_cycle(style_place, "Countdown Outline", "hud_text_outline", outline_choices, "outline", "Outline style of the Main HUD countdown numbers.")
    style_slider(style_place, "Countdown Text Size", "hud_text_size", 8, 40, 1, "%d px", 16, "Size of the Main HUD countdown numbers.")
    style_slider(style_place, "Main HUD Border Size", "hud_border_size", 0, 8, 1, "%d px", 2, "Border thickness around Main HUD icons.")
    style_color(style_place, "Countdown Text Color", "Remaining-time number color.", "hud_text_color")
    style_color(style_place, "Countdown Warn Color", "Number color when about to fire.", "hud_text_warn_color")
    style_color(style_place, "Main HUD Border Color", "Border around Main HUD icons.", "hud_border_color")

    local side_place = begin_section("|cffe836ffSide HUDs|r |cffffffffText & Style|r",
        "Text, layout and spacing for the Utility and Class Tools HUDs.")
    style_toggle(side_place, "Utility Countdown Text", "Show remaining-time numbers on Utility icons.", "utility_hud_show_text", true, "Show countdown numbers on the Right Utility HUD.")
    style_toggle(side_place, "Tools Countdown Text", "Show remaining-time numbers on Tools icons.", "class_tools_hud_show_text", true, "Show countdown numbers on the Left Class Tools HUD.")
    style_toggle(side_place, "Utility Desaturate", "Grey Utility icons on cooldown.", "utility_hud_desaturate", true, "Desaturate Right Utility HUD icons that are on cooldown.")
    style_cycle(side_place, "Utility Visibility", "utility_hud_visibility_key", visibility_choices, "always", "When the Right Utility HUD is visible.")
    style_cycle(side_place, "Tools Visibility", "class_tools_hud_visibility_key", visibility_choices, "always", "When the Left Class Tools HUD is visible.")
    style_cycle(side_place, "Utility Layout", "utility_hud_orientation", orientation_choices, "grid", "Icon arrangement of the Right Utility HUD.")
    style_cycle(side_place, "Tools Layout", "class_tools_hud_orientation", orientation_choices, "horizontal", "Icon arrangement of the Left Class Tools HUD.")
    style_cycle(side_place, "Utility Font", "utility_hud_font", font_choices, "Expressway", "Font of the Right Utility HUD countdown numbers.")
    style_cycle(side_place, "Tools Font", "class_tools_hud_font", font_choices, "Expressway", "Font of the Left Class Tools HUD countdown numbers.")
    style_cycle(side_place, "Utility Text Outline", "utility_hud_text_outline", outline_choices, "outline", "Outline style of the Right Utility HUD countdown numbers.")
    style_cycle(side_place, "Tools Text Outline", "class_tools_hud_text_outline", outline_choices, "outline", "Outline style of the Left Class Tools HUD countdown numbers.")
    style_slider(side_place, "Utility Text Size", "utility_hud_text_size", 8, 24, 1, "%d px", 13, "Size of the Right Utility HUD countdown numbers.")
    style_slider(side_place, "Tools Text Size", "class_tools_hud_text_size", 8, 24, 1, "%d px", 13, "Size of the Left Class Tools HUD countdown numbers.")
    style_slider(side_place, "Tools Bar Scale", "class_tools_hud_scale", 50, 200, 5, "%d%%", 1, "Scale of the Left Class Tools HUD.",
        function(v) return v * 100 end, function(v) return v / 100 end)
    style_slider(side_place, "Tools Icons Per Row", "class_tools_hud_cols", 1, 8, 1, "%d", 4, "Icons per row in the Left Class Tools HUD grid layout.")
    style_slider(side_place, "Tools Border Size", "class_tools_hud_border_size", 0, 4, 1, "%d px", 1, "Border thickness around Class Tools icons.")
    style_slider(side_place, "Utility Icon Spacing", "utility_hud_spacing", 0, 12, 1, "%d px", 3, "Gap between Right Utility HUD icons.")
    style_slider(side_place, "Tools Icon Spacing", "class_tools_hud_spacing", 0, 12, 1, "%d px", 3, "Gap between Left Class Tools HUD icons.")

    local rot_place = begin_section("|cffe836ffRotation Label|r |cffffffffText|r",
        "The rotation counter text shown under the bars.")
    style_toggle(rot_place, "Rotation Label", "Show the rotation text label.", "rotation_label_enabled", true, "Show the rotation label (e.g. 2/3) under the bar. Position it by dragging in Design Mode.")
    style_toggle(rot_place, "Lock Rotation Label", "Click-through when locked.", "rotation_label_locked", true, "Lock the rotation label against accidental drags.")
    style_cycle(rot_place, "Label Visibility", "rotation_label_visibility_key", visibility_choices, "always", "When the rotation label is visible.")
    style_cycle(rot_place, "Label Format", "rotation_label_format",
        { { value = "key", label = "2/3" }, { value = "labelled", label = "Rotation: 2/3" }, { value = "steps", label = "CS, Twist, Twist" }, { value = "both", label = "2/3 - Steps" } },
        "key", "What the rotation label says.")
    style_cycle(rot_place, "Label Align", "rotation_label_align",
        { { value = "left", label = "Left" }, { value = "center", label = "Center" }, { value = "right", label = "Right" } },
        "center", "Which edge of the label anchors at its position.")
    style_cycle(rot_place, "Label Font", "rotation_label_font", font_choices, "Expressway", "Font of the rotation label.")
    style_cycle(rot_place, "Label Outline", "rotation_label_outline", outline_choices, "outline", "Outline style of the rotation label.")
    style_slider(rot_place, "Label Scale", "rotation_label_scale", 50, 200, 5, "%d%%", 1, "Scale of the rotation label.",
        function(v) return v * 100 end, function(v) return v / 100 end)
    style_slider(rot_place, "Label Text Size", "rotation_label_size", 8, 40, 1, "%d px", 16, "Font size of the rotation label.")
    style_color(rot_place, "Label Text Color", "Rotation label font color.", "rotation_label_color")

    p:SetHeight(650 + (total_slot_rows * 48) + 40 + (extra_rows * 54) + (header_count * 30))

    refresh_hooks[#refresh_hooks + 1] = function(cur_st)
        for i = 1, #sync_list do sync_list[i]:Sync() end
        local d = get_class_db(cur_st)
        local cur_cols = (d and d.utility_hud_cols) or 6
        for n, b in pairs(col_btns) do
            if n == cur_cols then
                set_flat_colors(b, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
            else
                set_flat_colors(b, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
            end
        end
        for k, b in pairs(lock_btns) do
            local is_locked = not d or d[k] ~= false
            if is_locked then
                set_flat_colors(b, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                b.txt:SetText("|cff9ba3ae" .. (k == "hud_locked" and "Main: Locked" or k == "class_tools_hud_locked" and "Tools: Locked" or "Util: Locked") .. "|r")
            else
                set_flat_colors(b, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
                b.txt:SetText("|cffffffff" .. (k == "hud_locked" and "Main: Unlocked" or k == "class_tools_hud_locked" and "Tools: Unlocked" or "Util: Unlocked") .. "|r")
            end
        end
    end
end

---@param frame table
---@param p table
---@param CARD_W number
---@param refresh_hooks table
---@param ST? table
local function build_class_page(frame, p, CARD_W, refresh_hooks, ST)
    local sync_list = {}
    local half_w = math.floor((CARD_W - 10) / 2)
    local active_cls = (ST and ST.player_class) or "WARRIOR"

    ---@param cur table?
    local function refresh_class_ui(cur)
        refresh_hud_ui(cur)
        refresh_bars_ui(cur)
        if cur and type(cur.apply_all_settings) == "function" then
            pcall(cur.apply_all_settings, cur)
        end
    end

    local guide_specs = {
        {
            title = "Enable Next-Action Guide",
            desc = "Show on-screen rotation prompt.",
            tip = "Enable or disable the Next-Action Guide icon frame.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.nextaction_enabled ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.nextaction_enabled = v; refresh_class_ui(cur) end end,
        },
        {
            title = "Lock Guide Frame",
            desc = "Click-through when locked.",
            tip = "Unlock to drag the Next-Action Guide frame; lock to prevent accidental clicks.",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.nextaction_locked ~= false end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.nextaction_locked = v; refresh_class_ui(cur) end end,
        },
        {
            title = "Always Show Guide",
            desc = "Show out of combat as well.",
            tip = "Toggle between Always visible (on) and In Combat only (off).",
            ---@param cur table?
            get = function(cur) local d = get_class_db(cur); return d and d.nextaction_visibility_key == "always" end,
            ---@param cur table?
            ---@param v boolean
            set = function(cur, v) local d = get_class_db(cur); if d then d.nextaction_visibility_key = v and "always" or "in_combat"; refresh_class_ui(cur) end end,
        },
    }
    for i = 1, #guide_specs do
        local sp = guide_specs[i]
        local card = create_toggle_card(p, half_w, sp.title, sp.desc,
            function() return sp.get(frame.ST or get_addon()) end,
            function(v) sp.set(frame.ST or get_addon(), v) end,
            sp.tip)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", p, "TOPLEFT", col * (half_w + 10), -(row * 48))
        sync_list[#sync_list + 1] = card
    end

    local guide_sz = create_slider_card(p, half_w, "Guide Icon Size", 24, 72, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.nextaction_icon_size) or 45
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.nextaction_icon_size = v; refresh_class_ui(cur) end
        end,
        "Adjust the size of the Next-Action Guide icon in pixels.")
    guide_sz:SetPoint("TOPLEFT", p, "TOPLEFT", half_w + 10, -48)
    sync_list[#sync_list + 1] = guide_sz

    local CLASS_TOGGLES = {
        HUNTER = {
            { key = "hunter_melee_stack",          title = "Hunter Melee Stack",    desc = "Pin thin MH/OH under ranged.", tip = "Pin mainhand/offhand bars directly below the ranged bar at its width." },
            { key = "hunter_cast_bar_enabled",     title = "Hunter Cast Bar",       desc = "Aimed/Steady/Multi cast bar.", tip = "Show the Hunter cast bar stacked above the ranged bar." },
            { key = "hunter_cast_zone_enabled",    title = "Auto Shot Clip Zone",  desc = "0.5s red stop-and-cast band.", tip = "Show the red 0.5s Auto Shot clip window at the end of the ranged bar." },
            { key = "hunter_range_helper_enabled", title = "6-Zone Range Helper",   desc = "Melee/Deadzone/Weave/Sniper.", tip = "Show the 6-zone Hunter range helper badge." },
            { key = "hunter_rapid_fire_bar_enabled", title = "Rapid Fire Aura Bar", desc = "Track Rapid Fire haste.",      tip = "Show the Rapid Fire duration strip." },
            { key = "hunter_aspect_icon_enabled",  title = "Aspect Icon",           desc = "Left-side active aspect.",     tip = "Show the active Hunter Aspect icon beside the bar." },
            { key = "enable_raptor_strike_color",  title = "Raptor Strike Tint",    desc = "Highlight queued Raptor.",     tip = "Tint the melee bar when Raptor Strike is queued." },
            { key = "enable_steady_shot_color",    title = "Steady Shot Tint",    desc = "Highlight queued Steady.",       tip = "Tint the bar when Steady Shot is queued." },
            { key = "hunter_bw_badge_enabled",     title = "Bestial Wrath Badge",   desc = "BW ready badge.",              tip = "Show the Bestial Wrath readiness badge." },
            { key = "hunter_frenzy_stacks_enabled", title = "Frenzy Stacks",        desc = "Pet Frenzy stacks.",           tip = "Show your pet's Frenzy stack count." },
            { key = "hunter_pet_low_badge_enabled", title = "Pet Low Warning",     desc = "MEND reminder when pet is low.", tip = "Show a MEND reminder badge when pet health falls at or below the Pet Low Threshold; hidden when healthy, unknown, dead or no pet." },
            { key = "proc_alerts_enabled",          title = "Proc Alerts",         desc = "Center-screen proc alerts.",   tip = "Show the center-screen proc-alert group (Counterattack, urgent Mend/Summon/Revive). Off hides the whole group." },
            { key = "proc_alert_sound_enabled",     title = "Proc Alert Sound",    desc = "Sound on proc-alert entry.",   tip = "Play a short sound when a proc alert first appears. Off by default." },
            { key = "hunter_pet_feed_badge_enabled", title = "Pet Feed Warning",   desc = "FEED badge when pet is Mad.",   tip = "Show a FEED reminder badge while your pet is unhappy (Mad happiness, the damage penalty); hidden when content, no pet or unknown." },
            { key = "hunter_ammo_badge_enabled",   title = "Ammo Badge",           desc = "Carried ammo count; glows low.", tip = "Show the carried arrow/bullet count for your equipped ranged weapon; it glows when the count is at or below the Ammo Low Threshold. Hidden when the count cannot be read — never a fake 0." },
            { key = "hunter_iss_badge_enabled",    title = "Improved Steady Shot Badge", desc = "ISS proc badge.",         tip = "Show the Improved Steady Shot badge." },
            { key = "hunter_lnl_badge_enabled",    title = "Lock and Load Badge",   desc = "LnL proc badge.",              tip = "Show the Lock and Load proc badge." },
            { key = "hunter_oom_viper_badge_enabled", title = "Viper OOM Badge",    desc = "Viper-aspect OOM warning.",    tip = "Warn when Aspect of the Viper is needed for mana." },
            { key = "hunter_readiness_badge_enabled", title = "Readiness Badge",    desc = "Readiness ready badge.",       tip = "Show the Readiness readiness badge." },
            { key = "hunter_target_warning_enabled", title = "Target Warning",     desc = "Range/target warnings.",       tip = "Show target/range warnings on the cast bar." },
            { key = "hunter_weave_prog_enabled",   title = "Melee-Weave Progression", desc = "Weave prog readout.",         tip = "Show the melee-weave progression readout." },
            { key = "hunter_trap_badge_enabled",   title = "Trap Badge",            desc = "Placed-trap badge.",           tip = "Show the placed-trap badge." },
        },
        PALADIN = {
            { key = "twist_enabled",               title = "Seal Twisting",         desc = "Twist timing & cues.",         tip = "Enable Paladin seal-twisting window and feedback helpers." },
            { key = "twist_marker_enabled",        title = "Twist Window Band",     desc = "0.4s end-of-swing band.",      tip = "Show the seal-twist window band on the swing bar." },
            { key = "use_seal_colors",             title = "Seal Context Colors",   desc = "Tint bar by active seal.",     tip = "Color the swing bar according to your active Seal." },
            { key = "seal_icons_enabled",          title = "Seal & Judge Icons",    desc = "Seal/Judgement trackers.",     tip = "Show standalone Seal and Judgement tracker icons." },
            { key = "nextaction_hold_enabled",     title = "HOLD / RIDE Overlay",   desc = "Show twist hold cues.",        tip = "Display HOLD/RIDE twist overlays on the Next-Action Guide." },
            { key = "nextaction_show_fillers",     title = "Filler Suggestions",    desc = "Consecration / Exorcism.",     tip = "Include mana-gated filler spells in the Next-Action Guide." },
            { key = "twist_feedback_enabled",      title = "Twist Feedback",        desc = "Window timing feedback.",      tip = "Enable seal-twist timing feedback cues." },
            { key = "twist_success_text_enabled",  title = "Twist Success Text",    desc = "Show success popup text.",     tip = "Show text feedback when a seal twist lands." },
            { key = "judgement_marker_enabled",    title = "Judgement Marker",      desc = "Judge window marker.",         tip = "Show the Judgement timing marker on the swing bar." },
            { key = "twist_success_glow_enabled",  title = "Twist Success Glow",    desc = "Flash on landed twist.",       tip = "Flash the bar glow when a seal twist lands." },
            { key = "twist_sound_enabled",         title = "Twist Window Sound",    desc = "Sound at twist window.",       tip = "Play a sound when the twist window opens." },
            { key = "twist_success_sound_enabled", title = "Twist Success Sound",   desc = "Sound on landed twist.",       tip = "Play a sound when a seal twist lands." },
            { key = "lag_detection_enabled",       title = "Impossible-Twist Warning", desc = "Warn when twist cannot land.", tip = "Warn (color) when a twist cannot land within the current swing." },
            { key = "use_aow_glow",                title = "Art of War Glow",       desc = "Glow on AoW proc.",            tip = "Glow the bar when Art of War procs." },
            { key = "require_exo_ready",           title = "Exorcism Ready Gate",   desc = "Filler needs Exorcism ready.",  tip = "Only suggest Exorcism filler while Exorcism is ready." },
            { key = "nextaction_show_rotation_text", title = "Guide Rotation Text",   desc = "Show rotation text in guide.", tip = "Show the rotation-pattern text inside the Next-Action Guide." },
            { key = "nextaction_show_judgement",   title = "Guide Judgement Slot",  desc = "Show Judgement in guide.",     tip = "Show the Judgement suggestion inside the Next-Action Guide." },
            { key = "aow_exo_pulse_enabled",       title = "AoW Exorcism Pulse",    desc = "Pulse on AoW Exorcism.",       tip = "Pulse the bar when Art of War makes Exorcism free and usable." },
            { key = "cd_icons_enabled",            title = "Seal Cooldown Icons",   desc = "Standalone CD icons.",         tip = "Show the standalone seal cooldown icons." },
            { key = "jotc_bar_enabled",            title = "Judgement of the Crusader Bar", desc = "JotC mini-bar on target.", tip = "Show the Judgement of the Crusader mini-bar (off by default; the Forever aura row tracks JotC)." },
            { key = "cast_bar_enabled",            title = "Cast Bar",            desc = "Hammer of Wrath progress.", tip = "Show the generic cast bar (opt-in for Paladin: ships OFF; only Hammer of Wrath is a timed rotation cast).",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); local prof = get_profile(cur); return d and d.class_enabled ~= false and (prof == nil or prof.enabled ~= false) and d.cast_bar_enabled ~= false or false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.cast_bar_enabled = v; refresh_class_ui(cur) end end },
            { key = "reseal_marker_enabled",       title = "Reseal Marker",         desc = "Reseal timing marker.",        tip = "Show the reseal timing marker on the swing bar." },
            { key = "twist_score_enabled",         title = "Twist Score Badge",     desc = "Hit-rate badge in combat.",    tip = "Show the twist hit-rate badge while in combat." },
            { key = "twist_score_persist",         title = "Persist Twist Score",   desc = "Keep hit rate across sessions.", tip = "Restore and mirror the twist hit-rate counts in your profile instead of resetting each session." },
            { key = "twist_lust_override_enabled", title = "Lust Twist Override",   desc = "Narrow window on Bloodlust.",  tip = "Use the narrower twist window during Bloodlust/Heroism." },
        },
        SHAMAN = {
            { key = "weave_enabled",                 title = "Spell Weaving Assist", desc = "Breakpoint & clip math.",     tip = "Enable Shaman Enhancement spell-weaving breakpoint markers." },
            { key = "weave_mw_enabled",              title = "Maelstrom Weaving",    desc = "Adjust for Maelstrom stacks.",tip = "Scale weave markers dynamically with Maelstrom Weapon stacks." },
            { key = "show_shaman_breakpoint_markers",title = "Breakpoint Markers",   desc = "LB/CL safe-cast ticks.",      tip = "Show spell-weaving breakpoint ticks on the swing bar." },
            { key = "show_shaman_windfury_icd",      title = "Windfury ICD Strip",   desc = "3s internal cooldown.",       tip = "Show the Windfury Weapon internal cooldown bar." },
            { key = "show_shaman_flame_shock_bar",   title = "Flame Shock Bar",      desc = "Target DoT tracker.",         tip = "Show the target Flame Shock duration bar." },
            { key = "show_shaman_shield_charges",    title = "Shield Charge Row",    desc = "Lightning/Water charges.",    tip = "Show active Elemental Shield charge pips." },
            { key = "show_shaman_cooldown_badges",   title = "Cooldown Badges",      desc = "Stormstrike/Rage badges.",    tip = "Show the Stormstrike / Shamanistic Rage cooldown badges." },
            { key = "show_shaman_dw_sync",           title = "Down-Rank Sync Cue",   desc = "DW sync indicator.",           tip = "Show the down-rank weave synchronization cue." },
            { key = "show_shaman_lust_status",       title = "Bloodlust Status",     desc = "Lust ready/up status.",        tip = "Show the Bloodlust/Heroism ready-or-active status." },
            { key = "show_shaman_rockbiter_badge",   title = "Rockbiter Badge",      desc = "Rockbiter imbue badge.",       tip = "Show the Rockbiter Weapon imbue badge." },
            { key = "proc_alerts_enabled",           title = "Proc Alerts",          desc = "Center-screen proc alerts.",   tip = "Show the center-screen proc-alert group (missing imbue). Off hides the whole group." },
            { key = "proc_alert_sound_enabled",      title = "Proc Alert Sound",     desc = "Sound on proc-alert entry.",   tip = "Play a short sound when a proc alert first appears. Off by default." },
            { key = "cast_bar_enabled",              title = "Cast Bar",            desc = "Lightning Bolt / Chain Lightning progress.", tip = "Show the generic cast bar with spell icon, name and progress while casting (ships ON for Shaman).",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); local prof = get_profile(cur); return d and d.class_enabled ~= false and (prof == nil or prof.enabled ~= false) and d.cast_bar_enabled ~= false or false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.cast_bar_enabled = v; refresh_class_ui(cur) end end },
            { key = "show_shaman_spell_positions",   title = "Spell Weave Positions", desc = "Cast position markers.",      tip = "Show spell-weave position markers (needs Spell Weaving Assist)." },
            { key = "show_shaman_stormstrike_bar",   title = "Stormstrike Bar",      desc = "Stormstrike cooldown bar.",    tip = "Show the Stormstrike cooldown bar." },
            { key = "show_shaman_wf_hold_tint",      title = "Windfury Hold Tint",   desc = "Hold-for-WF tint.",            tip = "Tint the bar while holding for the Windfury proc." },
            { key = "weave_family_LB", title = "Weave: Lightning Bolt", desc = "Track LB breakpoints.",
                tip = "Track Lightning Bolt weave breakpoints.",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); if type(d) ~= "table" then return false end; local f = d.weave_families; if type(f) ~= "table" then return true end; return f.LB ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.weave_families = d.weave_families or {}; d.weave_families.LB = v and true or false; refresh_class_ui(cur) end end },
            { key = "weave_family_CL", title = "Weave: Chain Lightning", desc = "Track CL breakpoints.",
                tip = "Track Chain Lightning weave breakpoints.",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); if type(d) ~= "table" then return false end; local f = d.weave_families; if type(f) ~= "table" then return true end; return f.CL ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.weave_families = d.weave_families or {}; d.weave_families.CL = v and true or false; refresh_class_ui(cur) end end },
            { key = "weave_family_HW", title = "Weave: Healing Wave", desc = "Track HW breakpoints.",
                tip = "Track Healing Wave weave breakpoints.",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); if type(d) ~= "table" then return false end; local f = d.weave_families; if type(f) ~= "table" then return true end; return f.HW ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.weave_families = d.weave_families or {}; d.weave_families.HW = v and true or false; refresh_class_ui(cur) end end },
            { key = "weave_family_LHW", title = "Weave: Lesser Healing Wave", desc = "Track LHW breakpoints.",
                tip = "Track Lesser Healing Wave weave breakpoints.",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); if type(d) ~= "table" then return false end; local f = d.weave_families; if type(f) ~= "table" then return true end; return f.LHW ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.weave_families = d.weave_families or {}; d.weave_families.LHW = v and true or false; refresh_class_ui(cur) end end },
            { key = "weave_family_CH", title = "Weave: Chain Heal", desc = "Track CH breakpoints.",
                tip = "Track Chain Heal weave breakpoints.",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); if type(d) ~= "table" then return false end; local f = d.weave_families; if type(f) ~= "table" then return true end; return f.CH ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.weave_families = d.weave_families or {}; d.weave_families.CH = v and true or false; refresh_class_ui(cur) end end },
        },
        DRUID = {
            { key = "enable_maul_color",       title = "Maul Swing Tint",     desc = "Highlight queued Maul.",       tip = "Tint the swing bar when Maul is queued." },
            { key = "show_druid_energy_tick",  title = "Cat Energy Tick",     desc = "2s energy tick spark.",        tip = "Show the Cat Form 2-second energy tick spark." },
            { key = "show_druid_mangle_bar",   title = "Mangle Target Bar",   desc = "Track Mangle debuff.",         tip = "Show the target Mangle debuff bar." },
            { key = "show_druid_rip_bar",      title = "Rip Target Bar",      desc = "Track Rip bleed.",             tip = "Show the target Rip bleed duration bar." },
            { key = "show_druid_rake_bar",     title = "Rake Target Bar",     desc = "Track Rake bleed.",            tip = "Show the target Rake bleed duration bar." },
            { key = "combo_points_enabled",    title = "Combo Points",        desc = "Show combo points in Cat Form.",
                tip = "Show the combo-point widget (Cat Form). Ships ON; the class resolver also honours the legacy show_druid_pips key on profiles that predate combo_points_enabled.",
                ---@param cur table?
                get = function(cur)
                    local d = get_class_db(cur)
                    local m = cur and cur.player_class and cur[cur.player_class]
                    if m and type(m.combo_points_enabled) == "function" and type(d) == "table" then
                        return m.combo_points_enabled(d) == true
                    end
                    return d and d.combo_points_enabled ~= false
                end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v)
                    local d = get_class_db(cur)
                    if d then d.combo_points_enabled = v; refresh_class_ui(cur) end
                end },
            { key = "use_form_colors",         title = "Form Colors",         desc = "Tint bar by current form.",     tip = "Tint the swing bar with your current form's color." },
            { key = "form_vis_normal",         title = "Show In No Form",     desc = "Bar visibility, no form.",      tip = "Show swing bars while shapeshifted into no form." },
            { key = "form_vis_bear",           title = "Show In Bear Form",   desc = "Bar visibility, Bear/Dire Bear.", tip = "Show swing bars in Bear / Dire Bear form." },
            { key = "form_vis_cat",            title = "Show In Cat Form",    desc = "Bar visibility, Cat.",          tip = "Show swing bars in Cat form." },
            { key = "form_vis_moonkin",        title = "Show In Moonkin",     desc = "Bar visibility, Moonkin.",       tip = "Show swing bars in Moonkin form." },
            { key = "form_vis_tree",           title = "Show In Tree Form",   desc = "Bar visibility, Tree of Life.",  tip = "Show swing bars in Tree of Life form." },
            { key = "form_vis_travel",         title = "Show In Travel Form", desc = "Bar visibility, Travel.",        tip = "Show swing bars in Travel form." },
            { key = "form_vis_flight",         title = "Show In Flight Form", desc = "Bar visibility, Flight.",        tip = "Show swing bars in Flight form." },
            { key = "show_druid_gcd_tick",     title = "GCD Tick Spark",        desc = "GCD-ready tick spark.",        tip = "Show the GCD-ready tick spark in Cat Form." },
            { key = "show_druid_maul_badge",   title = "Maul Badge",            desc = "Queued Maul badge.",           tip = "Show the queued Maul badge." },
            { key = "show_druid_omen_glow",    title = "Omen of Clarity Glow",  desc = "Omen proc glow.",              tip = "Glow the bar on Omen of Clarity procs." },
            { key = "cast_bar_enabled",        title = "Cast Bar",            desc = "Wrath / Starfire / Hurricane progress.", tip = "Show the generic cast bar with spell icon, name and progress while casting or channeling (ships ON for Druid).",
                ---@param cur table?
                get = function(cur) local d = get_class_db(cur); local prof = get_profile(cur); return d and d.class_enabled ~= false and (prof == nil or prof.enabled ~= false) and d.cast_bar_enabled ~= false or false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) local d = get_class_db(cur); if d then d.cast_bar_enabled = v; refresh_class_ui(cur) end end },
            { key = "show_druid_shred_countdown", title = "Shred Countdown",     desc = "Shred window countdown.",      tip = "Show the Shred window countdown." },
            { key = "show_druid_ttd_readout",  title = "Time-To-Die Readout",   desc = "TTD text readout.",            tip = "Show the time-to-die readout in Cat Form." },
        },
        ROGUE = {
            { key = "show_rogue_energy_tick",  title = "Energy Tick Bar",     desc = "2s energy tick spark.",        tip = "Show the Rogue 2-second energy tick spark." },
            { key = "show_rogue_pool_tint",    title = "Pool Tint Band",      desc = "Highlight energy pooling.",    tip = "Tint the bar during optimal energy pooling bands." },
            { key = "show_rogue_ss_window",    title = "Sinister Window",     desc = "Post-swing SS band.",          tip = "Show the Sinister Strike post-swing window band." },
            { key = "show_rogue_swap_cue",     title = "Weapon-Swap Cue",     desc = "Swap timing band.",            tip = "Show the weapon-swap timing indicator." },
            { key = "show_rogue_poison_cue",   title = "Poison Reminder",     desc = "Missing MH/OH poison.",        tip = "Warn when mainhand or offhand weapon poison is missing." },
            { key = "proc_alerts_enabled",     title = "Proc Alerts",         desc = "Center-screen proc alerts.",   tip = "Show the center-screen proc-alert group (Riposte, missing poison). Off hides the whole group." },
            { key = "proc_alert_sound_enabled", title = "Proc Alert Sound",   desc = "Sound on proc-alert entry.",   tip = "Play a short sound when a proc alert first appears. Off by default." },
            { key = "rogue_ea_duty",           title = "Expose Armor Duty",   desc = "Guide maintains EA.",          tip = "Tell the Next-Action Guide to prioritize Expose Armor upkeep." },
            { key = "combo_points_enabled",    title = "Combo Points",        desc = "Show combo points on target.",
                tip = "Show the combo-point widget. Ships ON.",
                ---@param cur table?
                get = function(cur)
                    local d = get_class_db(cur)
                    local m = cur and cur.player_class and cur[cur.player_class]
                    if m and type(m.combo_points_enabled) == "function" and type(d) == "table" then
                        return m.combo_points_enabled(d) == true
                    end
                    return d and d.combo_points_enabled ~= false
                end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v)
                    local d = get_class_db(cur)
                    if d then d.combo_points_enabled = v; refresh_class_ui(cur) end
                end },
        },
        WARRIOR = {
            { key = "enable_hs_color",               title = "Heroic Strike Tint",  desc = "Highlight queued HS.",        tip = "Tint the swing bar when Heroic Strike is queued." },
            { key = "enable_cleave_color",           title = "Cleave Tint",         desc = "Highlight queued Cleave.",    tip = "Tint the swing bar when Cleave is queued." },
            { key = "use_bloodsurge_glow",           title = "Bloodsurge Glow",     desc = "Slam proc glow.",             tip = "Glow the bar when Bloodsurge / Slam! procs." },
            { key = "show_warrior_slam_cast_bar",    title = "Slam Cast Bar",       desc = "Slam swing-pause bar.",       tip = "Show the Warrior Slam cast bar." },
            { key = "show_warrior_overpower_flash",  title = "Overpower Flash",     desc = "Dodge proc alert.",           tip = "Flash when Overpower becomes usable." },
            { key = "proc_alerts_enabled",           title = "Proc Alerts",         desc = "Center-screen proc alerts.",  tip = "Show the center-screen proc-alert group (Overpower above your character). Off hides the whole group." },
            { key = "proc_alert_sound_enabled",      title = "Proc Alert Sound",    desc = "Sound on proc-alert entry.",  tip = "Play a short sound when a proc alert first appears. Off by default." },
            { key = "show_warrior_shield_block_bar", title = "Shield Block Bar",    desc = "Active block duration.",      tip = "Show the Shield Block duration bar." },
            { key = "show_warrior_deep_wounds_bar",  title = "Deep Wounds Bar",     desc = "Target Deep Wounds.",         tip = "Show the target Deep Wounds duration bar (off by default on WoW Forever: the aura row owns it)." },
            { key = "show_warrior_sunder_armor_bar", title = "Sunder Armor Bar",    desc = "Target Sunder stacks.",       tip = "Show the target Sunder Armor bar (off by default on WoW Forever: the aura row owns it)." },
            { key = "show_warrior_rend_bar",         title = "Rend Bar",            desc = "Target Rend DoT.",            tip = "Show the target Rend duration bar (off by default on WoW Forever: the aura row owns it)." },
            { key = "show_warrior_thunder_clap_bar", title = "Thunder Clap Bar",    desc = "Target Thunder Clap.",        tip = "Show the target Thunder Clap bar (off by default on WoW Forever: the aura row owns it)." },
            { key = "show_warrior_demo_shout_bar",   title = "Demoralizing Shout Bar", desc = "Target Demo Shout.",        tip = "Show the target Demoralizing Shout bar (off by default on WoW Forever: the aura row owns it)." },
            { key = "show_warrior_rampage_badge",    title = "Rampage Badge",       desc = "Rampage proc badge.",         tip = "Show the Rampage proc badge." },
            { key = "hide_in_tank_spec",             title = "Hide In Tank Spec",   desc = "Hide bars as Protection.",    tip = "Hide the swing bars while in a tank specialization." },
            { key = "hide_in_arms_spec",             title = "Hide In Arms Spec",   desc = "Hide bars as Arms.",          tip = "Hide the swing bars while in the Arms specialization." },
            { key = "show_warrior_bank_cue",         title = "Rage Bank Cue",         desc = "Bank-enough cue.",            tip = "Cue when waiting to bank rage before a swing." },
            { key = "show_warrior_battle_shout_badge", title = "Battle Shout Badge",  desc = "Battle Shout up badge.",      tip = "Show the Battle Shout upkeep badge." },
            { key = "show_warrior_commanding_suppression", title = "Commanding Suppression", desc = "Cmd Shout suppression.", tip = "Suppress Commanding Shout suggestions while its buff is covered." },
            { key = "show_warrior_desync_alert",     title = "Desync Alert",          desc = "MH/OH desync warning.",       tip = "Alert when mainhand/offhand swings desynchronize." },
            { key = "guide_forever_rend_upkeep",     title = "Forever Rend Upkeep",   desc = "Guide keeps Rend up.",         tip = "On WoW Forever, have the Next-Action Guide maintain Rend." },
        },
    }

    local CLASS_SLIDERS = {
        HUNTER = {
            { key = "hunter_cast_bar_height", label = "Hunter Cast Bar Height", min = 8, max = 28, step = 1, fmt = "%d px", tip = "Height of the stacked Hunter cast bar above Auto Shot." },
            -- Pet-low threshold is stored as a 0..1 fraction (consumer
            -- hunter_ui.lua pet_low_threshold: valid only in (0,1], else
            -- 0.5); the slider edits percent and converts both ways, staying
            -- inside the consumer's valid band (5%-90%).
            { key = "hunter_pet_low_threshold", label = "Pet Low Threshold", min = 5, max = 90, step = 5, fmt = "%d%%", default = 0.5,
              to_display = function(v) v = tonumber(v); if type(v) ~= "number" then return 50 end; if v ~= v or v <= 0 or v > 1 then return 50 end; return v * 100 end,
              from_display = function(v) return v / 100 end,
              tip = "Pet health fraction at or below which the MEND reminder badge appears." },
            -- Ammo low threshold is a plain count (consumer ammo_low_threshold:
            -- any number >= 0, floored; nil/invalid -> 100). The slider range
            -- 0-1000 step 10 stays inside that accepted domain; to_display
            -- mirrors the consumer validation for display.
            { key = "hunter_ammo_low_threshold", label = "Ammo Low Threshold", min = 0, max = 1000, step = 10, fmt = "%d", default = 100,
              to_display = function(v) v = tonumber(v); if type(v) ~= "number" then return 100 end; if v ~= v or v < 0 then return 100 end; return math.floor(v) end,
              tip = "Carried ammo count at or below which the ammo badge glows." },
        },
        PALADIN = {
            { key = "nextaction_cs_max_delay_ms",     label = "CS Max Delay",         min = 0,  max = 1500, step = 50, fmt = "%d ms", tip = "Maximum Crusader Strike delay before delaying for a Seal Twist." },
            { key = "nextaction_reaction_time_ms",    label = "Reaction Time",        min = 0,  max = 300,  step = 10, fmt = "%d ms", tip = "Reaction buffer for Next-Action twist prompts." },
            { key = "nextaction_filler_mana_consecration", label = "Consecration Mana %", min = 0, max = 100, step = 5, fmt = "%d%%", tip = "Minimum mana % to suggest Consecration." },
            { key = "nextaction_filler_mana_exorcism",   label = "Exorcism Mana %",     min = 0,  max = 100,  step = 5,  fmt = "%d%%", tip = "Minimum mana % to suggest Exorcism." },
            { key = "twist_mana_threshold_pct",       label = "Twist Mana Floor %",   min = 0,  max = 100,  step = 5,  fmt = "%d%%", tip = "Stop twisting below this mana percentage." },
            { key = "lag_offset",                     label = "Twist Lag Offset",     min = -100, max = 200, step = 5, fmt = "%d ms", tip = "Manual millisecond offset added to latency compensation." },
            { key = "twist_window_padding_ms",        label = "Twist Window Padding", min = 0,  max = 400, step = 10, fmt = "%d ms", tip = "Padding added to the seal-twist window." },
            { key = "lag_multiplier",                 label = "Lag Multiplier",       min = 1,  max = 3,   step = 0.1, fmt = "%0.1f", tip = "World latency multiplier for impossible-twist detection calibration." },
            { key = "twist_success_text_size",        label = "Twist Success Text Size", min = 12, max = 48, step = 1, fmt = "%d px", tip = "Font size of the twist success popup text." },
            { key = "twist_success_text_duration",    label = "Twist Success Text Time", min = 0.5, max = 5, step = 0.1, fmt = "%0.1f s", tip = "How long the twist success popup stays up." },
            { key = "aow_glow_nlines",                label = "AoW Glow Lines",       min = 1,  max = 200, step = 1, fmt = "%d", tip = "Number of glow lines in the Art of War glow effect." },
            { key = "aow_glow_freq",                  label = "AoW Glow Frequency",   min = 0.01, max = 1, step = 0.01, fmt = "%0.2f", tip = "Rotation frequency of the Art of War glow effect." },
            { key = "aow_glow_line_length",           label = "AoW Glow Line Length", min = 1,  max = 30, step = 1, fmt = "%d px", tip = "Length of the Art of War glow lines." },
            { key = "twist_success_glow_duration",    label = "Success Glow Duration", min = 0.2, max = 2, step = 0.1, fmt = "%0.1f s", tip = "How long the twist attempt glow stays on screen." },
            { key = "cast_bar_height", label = "Cast Bar Height", min = 6, max = 40, step = 1, fmt = "%d px", default = 15, tip = "Height of the generic cast bar (icon, name and progress). Consumer clamp is 6-40 px." },
        },
        SHAMAN = {
            { key = "guide_flameshock_refresh", label = "Flame Shock Refresh", min = 0, max = 6,  step = 1, fmt = "%d s",  tip = "Seconds remaining on Flame Shock before refreshing." },
            { key = "weave_marker_size",        label = "Weave Marker Size",   min = 2, max = 12, step = 1, fmt = "%d px", tip = "Size of the spell-weaving breakpoint markers." },
            { key = "weave_spark_width",        label = "Weave Spark Width",   min = 1, max = 8,  step = 1, fmt = "%d px", tip = "Width of the cast-time weave spark." },
            { key = "weave_spark_height",       label = "Weave Spark Height",  min = 8, max = 28, step = 1, fmt = "%d px", tip = "Height of the cast-time weave spark." },
            { key = "weave_marker_alpha",       label = "Weave Marker Alpha",  min = 0, max = 1, step = 0.05, fmt = "%0.2f", tip = "Opacity of the breakpoint spell icon (dimmed while the cast would clip)." },
            { key = "weave_spark_alpha",        label = "Weave Spark Alpha",   min = 0, max = 1, step = 0.05, fmt = "%0.2f", tip = "Opacity of the moving cast spark." },
            { key = "cast_bar_height", label = "Cast Bar Height", min = 6, max = 40, step = 1, fmt = "%d px", default = 15, tip = "Height of the generic cast bar (icon, name and progress). Consumer clamp is 6-40 px." },
        },
        DRUID = {
            { key = "guide_rip_min_cp",   label = "Rip Min Combo Pts", min = 2, max = 5, step = 1, fmt = "%d CP", tip = "Minimum combo points required before suggesting Rip." },
            { key = "guide_rip_refresh",  label = "Rip Refresh",       min = 0, max = 8, step = 1, fmt = "%d s",  tip = "Seconds remaining on Rip before refreshing." },
            { key = "guide_rake_refresh", label = "Rake Refresh",      min = 0, max = 8, step = 1, fmt = "%d s",  tip = "Seconds remaining on Rake before refreshing." },
            { key = "cast_bar_height", label = "Cast Bar Height", min = 6, max = 40, step = 1, fmt = "%d px", default = 15, tip = "Height of the generic cast bar (icon, name and progress). Consumer clamp is 6-40 px." },
        },
        ROGUE = {
            { key = "rogue_finisher_min_cp",  label = "Finisher Min CP",     min = 1,  max = 5,  step = 1, fmt = "%d CP", tip = "Minimum combo points before Eviscerate/Envenom." },
            { key = "rogue_pool_band_pre",    label = "Pre-Tick Pool Band",  min = 40, max = 90, step = 1, fmt = "%d E",  tip = "Energy threshold before tick for pooling." },
            { key = "rogue_pool_band_post",   label = "Post-Tick Pool Band", min = 50, max = 95, step = 1, fmt = "%d E",  tip = "Energy threshold after tick for pooling." },
            { key = "rogue_rupture_refresh",  label = "Rupture Refresh",     min = 0,  max = 8,  step = 1, fmt = "%d s",  tip = "Seconds remaining on Rupture before refreshing." },
            { key = "rogue_ea_refresh",       label = "Expose Armor Refresh",min = 0,  max = 20, step = 1, fmt = "%d s",  tip = "Seconds remaining on Expose Armor before refreshing." },
            { key = "rogue_tea_energy_max",   label = "Thistle Tea Max E",   min = 10, max = 60, step = 5, fmt = "%d E",  tip = "Drink Thistle Tea when energy is at or below this value." },
            { key = "rogue_rupture_min_ttd",  label = "Rupture Min TTD",     min = 0, max = 30, step = 1, fmt = "%d s",  tip = "Do not refresh Rupture when time-to-die is at or below this many seconds." },
            { key = "rogue_shiv_refresh",     label = "Shiv Refresh",        min = 0, max = 10, step = 0.5, fmt = "%0.1f s", tip = "Seconds remaining on Shiv-slowed debuff before refreshing." },
        },
        WARRIOR = {
            { key = "guide_execute_pct", label = "Execute Phase (%)", min = 5, max = 35, step = 1, fmt = "%d%%", tip = "Target health percentage threshold for Execute priority." },
            { key = "bloodsurge_glow_nlines", label = "Bloodsurge Glow Lines", min = 1, max = 200, step = 1, fmt = "%d", tip = "Number of glow lines in the Bloodsurge glow effect." },
            { key = "bloodsurge_glow_freq", label = "Bloodsurge Glow Frequency", min = 0.01, max = 1, step = 0.01, fmt = "%0.2f", tip = "Rotation frequency of the Bloodsurge glow effect." },
            { key = "bloodsurge_glow_line_length", label = "Bloodsurge Glow Line Length", min = 1, max = 30, step = 1, fmt = "%d px", tip = "Length of the Bloodsurge glow lines." },
        },
    }

    local CLASS_COLORS = {
        HUNTER = {
            { key = "raptor_strike_color", title = "Raptor Strike Color", desc = "Queued Raptor Strike bar tint." },
            { key = "steady_shot_color",   title = "Steady Shot Color",   desc = "Queued Steady Shot bar tint." },
            { key = "hunter_cast_bar_color", title = "Auto Shot Cast Bar Color", desc = "Cast bar above the ranged bar." },
        },
        DRUID = {
            { key = "maul_color",              title = "Maul Swing Color",      desc = "Queued Maul bar tint." },
            { key = "druid_energy_tick_color", title = "Cat Energy Tick Color", desc = "2s energy tick spark color." },
            { key = "insufficient_rage_color", title = "Insufficient Rage Color", desc = "Tint when rage is too low." },
            { key = "druid_mangle_bar_color",  title = "Mangle Bar Color",      desc = "Mangle target bar color." },
            { key = "druid_rip_bar_color",     title = "Rip Bar Color",         desc = "Rip target bar color." },
            { key = "druid_rake_bar_color",    title = "Rake Bar Color",        desc = "Rake target bar color." },
            { key = "form_color_bear",         title = "Bear Form Color",       desc = "Bar tint in Bear form." },
            { key = "form_color_cat",          title = "Cat Form Color",        desc = "Bar tint in Cat form." },
            { key = "form_color_moonkin",      title = "Moonkin Form Color",    desc = "Bar tint in Moonkin form." },
            { key = "form_color_tree",         title = "Tree Form Color",       desc = "Bar tint in Tree of Life." },
            { key = "form_color_travel",       title = "Travel Form Color",     desc = "Bar tint in Travel form." },
            { key = "form_color_flight",       title = "Flight Form Color",     desc = "Bar tint in Flight form." },
            { key = "cast_bar_color", title = "Cast Bar Color", desc = "Generic cast bar fill color." },
        },
        ROGUE = {
            { key = "rogue_energy_tick_color", title = "Energy Tick Color", desc = "2s energy tick spark color." },
            { key = "rogue_pool_tint_color",   title = "Pool Tint Color",   desc = "Energy pooling band tint." },
            { key = "rogue_ss_color",          title = "Sinister Window Color", desc = "Post-swing SS band tint." },
            { key = "rogue_swap_color",        title = "Weapon-Swap Cue Color", desc = "Swap timing band tint." },
            { key = "rogue_poison_color",      title = "Poison Reminder Color", desc = "Missing poison warning tint." },
        },
        WARRIOR = {
            { key = "hs_color",     title = "Heroic Strike Color", desc = "Queued Heroic Strike bar tint." },
            { key = "cleave_color", title = "Cleave Color",        desc = "Queued Cleave bar tint." },
            { key = "insufficient_rage_color", title = "Insufficient Rage Color", desc = "Tint when rage is too low." },
            { key = "bloodsurge_glow_color", title = "Bloodsurge Glow Color", desc = "Slam proc glow color." },
            { key = "warrior_deep_wounds_bar_color", title = "Deep Wounds Bar Color", desc = "Deep Wounds target bar." },
            { key = "warrior_sunder_armor_bar_color", title = "Sunder Armor Bar Color", desc = "Sunder target bar." },
            { key = "warrior_rend_bar_color", title = "Rend Bar Color", desc = "Rend target bar." },
            { key = "warrior_thunder_clap_bar_color", title = "Thunder Clap Bar Color", desc = "Thunder Clap target bar." },
            { key = "warrior_demo_shout_bar_color", title = "Demo Shout Bar Color", desc = "Demoralizing Shout target bar." },
            { key = "warrior_shield_block_bar_color", title = "Shield Block Bar Color", desc = "Shield Block duration bar." },
        },
        PALADIN = {
            { key = "soc_color", title = "Seal of Command Color", desc = "Bar tint with Seal of Command." },
            { key = "sov_color", title = "Seal of Vengeance Color", desc = "Bar tint with Seal of Vengeance." },
            { key = "sol_color", title = "Seal of Light Color", desc = "Bar tint with Seal of Light." },
            { key = "sow_color", title = "Seal of Wisdom Color", desc = "Bar tint with Seal of Wisdom." },
            { key = "sor_color", title = "Seal of Righteousness Color", desc = "Bar tint with Seal of Righteousness." },
            { key = "soj_color", title = "Seal of Justice Color", desc = "Bar tint with Seal of Justice." },
            { key = "sob_color", title = "Seal of Blood Color", desc = "Bar tint with Seal of Blood." },
            { key = "sotc_color", title = "Seal of the Crusader Color", desc = "Bar tint with Seal of the Crusader." },
            { key = "twist_marker_color", title = "Twist Marker Color", desc = "Twist window marker color." },
            { key = "twist_color_twisting", title = "Twisting Color", desc = "Bar tint while twisting." },
            { key = "twist_color_cant", title = "Cannot-Twist Color", desc = "Bar tint when twist cannot land." },
            { key = "twist_success_text_color", title = "Twist Success Text Color", desc = "Success popup text color." },
            { key = "twist_success_glow_color", title = "Twist Success Glow Color", desc = "Success glow flash color." },
            { key = "aow_glow_color", title = "Art of War Glow Color", desc = "AoW proc glow color." },
            { key = "cast_bar_color", title = "Cast Bar Color", desc = "Generic cast bar fill color." },
        },
        SHAMAN = {
            { key = "cast_bar_color", title = "Cast Bar Color", desc = "Generic cast bar fill color." },
        },
    }

    local sound_choices = lsm_choices("sound", {
        { value = "pop", label = "Pop" },
        { value = "TadaFanfare", label = "Tada Fanfare" },
        { value = "AirHorn", label = "Air Horn" },
        { value = "ErrorBeep", label = "Error Beep" },
        { value = "RingingPhone", label = "Ringing Phone" },
        { value = "RobotBlip", label = "Robot Blip" },
    })
    local CLASS_CYCLES = {
        DRUID = {
            { key = "combo_points_style", label = "Combo Point Style", choices = {
                { value = "pips", label = "Pips" }, { value = "segments", label = "Segments" }, { value = "bar", label = "Bar" } },
                fallback = "segments", tip = "Combo-point widget style: discrete pips, joined segments, or a fill bar." },
            { key = "druid_spec", label = "Druid Specialization", choices = {
                { value = "auto", label = "Auto (Form / Talents)" }, { value = "cat", label = "Cat (Feral)" }, { value = "bear", label = "Bear (Tank)" } },
                fallback = "auto", tip = "Which druid specialization the HUD slots resolve for. Applies on reload." },
        },
        ROGUE = {
            { key = "combo_points_style", label = "Combo Point Style", choices = {
                { value = "pips", label = "Pips" }, { value = "segments", label = "Segments" }, { value = "bar", label = "Bar" } },
                fallback = "segments", tip = "Combo-point widget style: discrete pips, joined segments, or a fill bar." },
        },
        WARRIOR = {
            { key = "warrior_spec", label = "Warrior Specialization", choices = {
                { value = "auto", label = "Auto (Shield / Talents)" }, { value = "protection", label = "Protection" }, { value = "arms", label = "Arms" }, { value = "fury", label = "Fury" } },
                fallback = "auto", tip = "Which warrior specialization rotation to run. Applies on reload." },
        },
        PALADIN = {
            { key = "paladin_spec", label = "Paladin Specialization", choices = {
                { value = "auto", label = "Auto (Shield / Talents)" }, { value = "retribution", label = "Retribution" }, { value = "protection", label = "Protection" } },
                fallback = "auto", tip = "Which paladin specialization rotation to run. Applies on reload." },
            { key = "twist_padding_mode", label = "Twist Padding Mode", choices = {
                { value = "None", label = "None" }, { value = "Fixed", label = "Fixed" }, { value = "Dynamic", label = "Dynamic" } },
                fallback = "None", tip = "How the twist-window padding amount is calculated." },
            { key = "sound_channel", label = "Sound Channel", choices = {
                { value = "Master", label = "Master" }, { value = "SFX", label = "SFX" }, { value = "Music", label = "Music" }, { value = "Ambience", label = "Ambience" } },
                fallback = "Master", tip = "Audio channel for twist sounds." },
            { key = "twist_sound_choice", label = "Twist Window Sound", choices = sound_choices,
                fallback = "pop", tip = "Sound played when the twist window opens." },
            { key = "twist_success_sound_choice", label = "Twist Success Sound", choices = sound_choices,
                fallback = "TadaFanfare", tip = "Sound played when a seal twist lands." },
        },
        SHAMAN = {
            { key = "guide_filler_shock", label = "Shock Filler", choices = {
                { value = "earth", label = "Earth Shock" }, { value = "frost", label = "Frost Shock" } },
                fallback = "earth", tip = "Which shock the guide suggests as the TBC filler shock." },
        },
    }

    local cls_band, cls_header = create_section_header(p, p, -104,
        "|cffe836ff" .. active_cls .. "|r |cffffffffClass Settings|r",
        "Settings for your active class module.", CARD_W, "TOPLEFT")
    local cls_header_tex = class_icon_texture(active_cls)
    if cls_header_tex ~= nil then
        local cls_icon = cls_band:CreateTexture(nil, "ARTWORK")
        cls_icon:SetSize(16, 16)
        cls_icon:SetPoint("RIGHT", cls_band, "RIGHT", -6, 0)
        if type(cls_icon.SetTexCoord) == "function" then
            cls_icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        cls_icon:SetTexture(cls_header_tex)
        cls_band.class_icon = cls_icon
        frame.class_page_icon = cls_icon
    end

    -- Ability/dashboard card icon map for the class page: toggles that name a
    -- concrete ability carry its spell id (resolved per client through
    -- api.GetSpellInfo) plus a WoW MCP-verified fallback texture when the id
    -- is absent on a client family (e.g. Steady Shot on Era, Art of War on Era,
    -- Reckless Swings/Rampage on Era). Non-ability switches stay plain cards.
    local CLASS_TOGGLE_ICONS = {
        HUNTER = {
            hunter_cast_bar_enabled = { spell = 75 },
            hunter_cast_zone_enabled = { spell = 75 },
            hunter_range_helper_enabled = { spell = 1130 },
            hunter_rapid_fire_bar_enabled = { spell = 3045 },
            hunter_aspect_icon_enabled = { spell = 13165, fallback_texture = "Interface\\Icons\\spell_hunter_aspectofthehawk" },
            enable_raptor_strike_color = { spell = 2973 },
            enable_steady_shot_color = { spell = 34120, fallback_texture = "Interface\\Icons\\ability_hunter_steadyshot" },
            hunter_bw_badge_enabled = { spell = 19574 },
            hunter_frenzy_stacks_enabled = { spell = 19615 },
            hunter_pet_low_badge_enabled = { spell = 136 },
            hunter_pet_feed_badge_enabled = { spell = 6991 },
            hunter_ammo_badge_enabled = { fallback_texture = "Interface\\Icons\\inv_ammo_arrow_02" },
            hunter_iss_badge_enabled = { spell = 53220, fallback_texture = "Interface\\Icons\\ability_hunter_improvedsteadyshot" },
            hunter_lnl_badge_enabled = { spell = 56344, fallback_texture = "Interface\\Icons\\ability_hunter_lockandload" },
            hunter_oom_viper_badge_enabled = { spell = 34074, fallback_texture = "Interface\\Icons\\ability_hunter_aspectoftheviper" },
            hunter_readiness_badge_enabled = { spell = 23989, fallback_texture = "Interface\\Icons\\ability_hunter_readiness" },
            hunter_target_warning_enabled = { spell = 1130 },
            hunter_weave_prog_enabled = { spell = 2973 },
            hunter_trap_badge_enabled = { spell = 1499 },
        },
        PALADIN = {
            twist_enabled = { spell = 20375 },
            twist_marker_enabled = { spell = 20375 },
            use_seal_colors = { spell = 21084 },
            seal_icons_enabled = { spell = 20375 },
            nextaction_hold_enabled = { spell = 20375 },
            nextaction_show_fillers = { spell = 26573 },
            twist_feedback_enabled = { spell = 20375 },
            twist_success_text_enabled = { spell = 20271 },
            judgement_marker_enabled = { spell = 20271 },
            twist_success_glow_enabled = { spell = 679, fallback_texture = "Interface\\Icons\\spell_holy_crusaderstrike" },
            use_aow_glow = { spell = 59578, fallback_texture = "Interface\\Icons\\ability_paladin_artofwar" },
            require_exo_ready = { spell = 879 },
            nextaction_show_judgement = { spell = 20271 },
            aow_exo_pulse_enabled = { spell = 879 },
            cd_icons_enabled = { spell = 853 },
            jotc_bar_enabled = { spell = 21183 },
            cast_bar_enabled = { spell = 24275 },
            reseal_marker_enabled = { spell = 20375 },
            twist_lust_override_enabled = { spell = 2825, fallback_texture = "Interface\\Icons\\spell_nature_bloodlust" },
        },
        SHAMAN = {
            weave_enabled = { spell = 403 },
            weave_mw_enabled = { spell = 408505, fallback_texture = "Interface\\Icons\\spell_shaman_maelstromweapon" },
            show_shaman_breakpoint_markers = { spell = 403 },
            show_shaman_windfury_icd = { spell = 8232, fallback_texture = "Interface\\Icons\\spell_nature_windfury" },
            show_shaman_flame_shock_bar = { spell = 8050 },
            show_shaman_shield_charges = { spell = 324 },
            show_shaman_cooldown_badges = { spell = 17364, fallback_texture = "Interface\\Icons\\ability_shaman_stormstrike" },
            show_shaman_dw_sync = { spell = 8232, fallback_texture = "Interface\\Icons\\spell_nature_windfury" },
            show_shaman_lust_status = { spell = 2825, fallback_texture = "Interface\\Icons\\spell_nature_bloodlust" },
            show_shaman_rockbiter_badge = { spell = 8017, fallback_texture = "Interface\\Icons\\spell_nature_rockbiter" },
            cast_bar_enabled = { spell = 403 },
            show_shaman_spell_positions = { spell = 403 },
            show_shaman_stormstrike_bar = { spell = 17364, fallback_texture = "Interface\\Icons\\ability_shaman_stormstrike" },
            show_shaman_wf_hold_tint = { spell = 8232, fallback_texture = "Interface\\Icons\\spell_nature_windfury" },
            weave_family_LB = { spell = 403 },
            weave_family_CL = { spell = 10605, fallback_texture = "Interface\\Icons\\spell_nature_chainlightning" },
            weave_family_HW = { spell = 331, fallback_texture = "Interface\\Icons\\spell_nature_healingwavegreater" },
            weave_family_LHW = { spell = 8004, fallback_texture = "Interface\\Icons\\spell_nature_healingwavelesser" },
            weave_family_CH = { spell = 1064 },
        },
        DRUID = {
            enable_maul_color = { spell = 6807 },
            show_druid_energy_tick = { spell = 768, fallback_texture = "Interface\\Icons\\ability_druid_catform" },
            show_druid_mangle_bar = { spell = 33878, fallback_texture = "Interface\\Icons\\ability_druid_mangle" },
            show_druid_rip_bar = { spell = 1079 },
            show_druid_rake_bar = { spell = 1822 },
            combo_points_enabled = { spell = 22568 },
            use_form_colors = { spell = 768 },
            form_vis_normal = { spell = 768 },
            form_vis_bear = { spell = 5487, fallback_texture = "Interface\\Icons\\ability_racial_bearform" },
            form_vis_cat = { spell = 768, fallback_texture = "Interface\\Icons\\ability_druid_catform" },
            form_vis_moonkin = { spell = 24858 },
            form_vis_tree = { spell = 33891, fallback_texture = "Interface\\Icons\\ability_druid_treeoflife" },
            form_vis_travel = { spell = 783, fallback_texture = "Interface\\Icons\\ability_druid_travelform" },
            form_vis_flight = { spell = 33943, fallback_texture = "Interface\\Icons\\ability_druid_flightform" },
            show_druid_gcd_tick = { spell = 768 },
            show_druid_maul_badge = { spell = 6807 },
            show_druid_omen_glow = { spell = 16864 },
            cast_bar_enabled = { spell = 5176 },
            show_druid_shred_countdown = { spell = 5221 },
        },
        ROGUE = {
            show_rogue_energy_tick = { spell = 1752 },
            show_rogue_pool_tint = { spell = 1752 },
            show_rogue_ss_window = { spell = 1752 },
            show_rogue_poison_cue = { spell = 2818 },
            rogue_ea_duty = { spell = 8647 },
            combo_points_enabled = { spell = 2098 },
        },
        WARRIOR = {
            enable_hs_color = { spell = 78 },
            enable_cleave_color = { spell = 845 },
            use_bloodsurge_glow = { spell = 1464 },
            show_warrior_slam_cast_bar = { spell = 1464 },
            show_warrior_overpower_flash = { spell = 7384 },
            show_warrior_shield_block_bar = { spell = 2565 },
            show_warrior_deep_wounds_bar = { spell = 12721 },
            show_warrior_sunder_armor_bar = { spell = 7386 },
            show_warrior_rend_bar = { spell = 772 },
            show_warrior_thunder_clap_bar = { spell = 6343 },
            show_warrior_demo_shout_bar = { spell = 1160 },
            show_warrior_rampage_badge = { spell = 30033, fallback_texture = "Interface\\Icons\\ability_warrior_rampage" },
            show_warrior_battle_shout_badge = { spell = 6673, fallback_texture = "Interface\\Icons\\ability_warrior_battleshout" },
            show_warrior_commanding_suppression = { spell = 469, fallback_texture = "Interface\\Icons\\ability_warrior_commandingshout" },
            guide_forever_rend_upkeep = { spell = 772 },
        },
    }

    local cls_list = CLASS_TOGGLES[active_cls] or {}
    if #cls_list == 0 then
        local empty_card = CreateFrame("Frame", nil, p)
        empty_card:SetPoint("TOPLEFT", cls_header, "BOTTOMLEFT", -12, -8)
        empty_card:SetSize(CARD_W, 56)
        paint_flat_box(empty_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        local empty_txt = empty_card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        empty_txt:SetPoint("LEFT", empty_card, "LEFT", 12, 0)
        empty_txt:SetText("No class-specific SwedgeTimer modules exist for " .. tostring(active_cls) .. ".")
        p:SetHeight(261)
    else
        for i = 1, #cls_list do
            local sp = cls_list[i]
            ---@return boolean?
            local function get_value()
                local cur = frame.ST or get_addon()
                if type(sp.get) == "function" then
                    return sp.get(cur)
                end
                local d = get_class_db(cur)
                return d and d[sp.key] == true
            end
            ---@param v boolean
            local function set_value(v)
                local cur = frame.ST or get_addon()
                if type(sp.set) == "function" then
                    sp.set(cur, v)
                    return
                end
                local d = get_class_db(cur)
                if d then d[sp.key] = v; refresh_class_ui(cur) end
            end
            local icon_spec = (CLASS_TOGGLE_ICONS[active_cls] or {})[sp.key]
            local card
            if icon_spec ~= nil then
                card = create_ability_toggle_card(p, half_w, sp.title, sp.desc,
                    get_value, set_value, sp.tip,
                    function()
                        return dashboard_slot_icon({
                            spell = icon_spec.spell,
                            ids = icon_spec.ids,
                            fallback_texture = icon_spec.fallback_texture,
                        })
                    end)
            else
                card = create_toggle_card(p, half_w, sp.title, sp.desc,
                    get_value, set_value, sp.tip)
            end
            local col = (i - 1) % 2
            local row = math.floor((i - 1) / 2)
            card:SetPoint("TOPLEFT", cls_header, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 48))
            sync_list[#sync_list + 1] = card
        end

        local next_idx = #cls_list
        local sl_list = CLASS_SLIDERS[active_cls] or {}
        for s_i = 1, #sl_list do
            local sl = sl_list[s_i]
            local sl_default_display = nil
            if sl.default ~= nil then
                sl_default_display = type(sl.to_display) == "function" and sl.to_display(sl.default) or sl.default
            end
            local sl_card = create_slider_card(p, half_w, sl.label, sl.min, sl.max, sl.step, sl.fmt,
                function()
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    local v = (d and d[sl.key]) or sl.default or sl.min
                    if type(sl.to_display) == "function" then v = sl.to_display(v) end
                    return v
                end,
                function(v)
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    if type(sl.from_display) == "function" then v = sl.from_display(v) end
                    if d then d[sl.key] = v; refresh_class_ui(cur) end
                end,
                sl.tip, sl_default_display)
            next_idx = next_idx + 1
            local col = (next_idx - 1) % 2
            local row = math.floor((next_idx - 1) / 2)
            sl_card:SetPoint("TOPLEFT", cls_header, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 48))
            sync_list[#sync_list + 1] = sl_card
        end

        local cy_list = CLASS_CYCLES[active_cls] or {}
        for cy_i = 1, #cy_list do
            local cy = cy_list[cy_i]
            local cy_card = create_cycle_card(p, half_w, cy.label, cy.choices,
                function()
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    return (d and d[cy.key]) or cy.fallback
                end,
                function(v)
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    if d then d[cy.key] = v; refresh_class_ui(cur) end
                end,
                cy.tip)
            next_idx = next_idx + 1
            local col = (next_idx - 1) % 2
            local row = math.floor((next_idx - 1) / 2)
            cy_card:SetPoint("TOPLEFT", cls_header, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 48))
            sync_list[#sync_list + 1] = cy_card
        end

        local col_list = CLASS_COLORS[active_cls] or {}
        for c_i = 1, #col_list do
            local cs = col_list[c_i]
            local sw = create_color_swatch_card(p, half_w, cs.title, cs.desc,
                function()
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    return (d and d[cs.key]) or { 255, 255, 255, 1 }
                end,
                function(new_col)
                    local cur = frame.ST or get_addon()
                    local d = get_class_db(cur)
                    if not d then return end
                    if cs.key == "hunter_cast_bar_color" or cs.key == "cast_bar_color" then
                        -- hunter_ui.lua / cast_bar.lua read these keys in the
                        -- 0-1 domain (their options widgets store 0-1); the
                        -- dashboard picker produces 0-255, so convert on write.
                        -- (The getter needs no conversion: db_color_to_rgb
                        -- reads 0-1 tables raw.)
                        d[cs.key] = { new_col[1] / 255, new_col[2] / 255, new_col[3] / 255, new_col[4] }
                    else
                        d[cs.key] = new_col
                    end
                    refresh_class_ui(cur)
                end,
                "Click to customize " .. cs.title .. ".")
            next_idx = next_idx + 1
            local col = (next_idx - 1) % 2
            local row = math.floor((next_idx - 1) / 2)
            sw:SetPoint("TOPLEFT", cls_header, "BOTTOMLEFT", col * (half_w + 10) - 12, -8 - (row * 48))
            sync_list[#sync_list + 1] = sw
        end
        local total_rows = math.ceil(next_idx / 2)
        p:SetHeight(161 + (total_rows * 52))
    end

    refresh_hooks[#refresh_hooks + 1] = function()
        for i = 1, #sync_list do sync_list[i]:Sync() end
    end
end

---@param frame table
---@param p table
---@param CARD_W number
---@param refresh_hooks table
local function build_design_page(frame, p, CARD_W, refresh_hooks)
    local sync_list = {}
    local half_w = math.floor((CARD_W - 10) / 2)

    local _, d_hdr = create_section_header(p, p, 0,
        "|cffe836ffDesign Mode|r |cffffffffLayout & Snap Grid|r",
        "Drag-and-drop layout editing and the snap grid.", CARD_W, "TOPLEFT")

    local d_toggles = {
        { key = "design_grid_enabled", title = "Show Snap Grid",      desc = "Overlay alignment grid.",     tip = "Show the alignment grid while Design Mode is active." },
        { key = "design_snap",         title = "Snap to Elements",    desc = "Snap to frames & center.",    tip = "Snap dragged frames to screen center and nearby elements." },
        { key = "design_mouse_anchor", title = "Mouse-Anchor Drag",   desc = "Keep cursor offset on drag.", tip = "Anchor dragged frames smoothly to the mouse cursor." },
    }
    for i = 1, #d_toggles do
        local sp = d_toggles[i]
        local card = create_toggle_card(p, half_w, sp.title, sp.desc,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if sp.key == "design_mouse_anchor" then
                    -- designmode.lua gates this one on == true (nil = off).
                    return d and d[sp.key] == true
                end
                return d and d[sp.key] ~= false
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[sp.key] = v end
            end,
            sp.tip)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", d_hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -6 - (row * 48))
        sync_list[#sync_list + 1] = card
    end

    local grid_step = create_slider_card(p, half_w, "Grid Step (px)", 8, 64, 8, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.design_grid) or 24
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.design_grid = v end
        end,
        "Spacing between grid lines in Design Mode.")
    grid_step:SetPoint("TOPLEFT", d_hdr, "BOTTOMLEFT", half_w + 10 - 12, -54)
    sync_list[#sync_list + 1] = grid_step

    local snap_th = create_slider_card(p, half_w, "Snap Threshold (px)", 2, 24, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.design_snap_threshold) or 8
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.design_snap_threshold = v end
        end,
        "Distance in pixels before a dragged frame snaps to a guide.")
    snap_th:SetPoint("TOPLEFT", d_hdr, "BOTTOMLEFT", -12, -106)
    sync_list[#sync_list + 1] = snap_th

    local _, p_hdr = create_section_header(p, snap_th, -14,
        "|cffe836ffPractice Gym|r |cffffffffSimulation & Feedback|r",
        "Offline rotation practice: modes, timing and result feedback.", CARD_W)

    -- practice_panel_badge / practice_dst_enabled are the keys practice_ui.lua
    -- actually reads (badge gate == true, shipped ON; DST seeds the session
    -- toggle from practice_dst_enabled == true). The rotation/timeline aids
    -- are in-panel buttons with no db key, so they carry no dashboard toggle.
    local p_toggles = {
        { key = "practice_panel_badge", title = "Practice Badge",    desc = "Show mastery level badge.",   tip = "Display your Practice Gym mastery level badge." },
        { key = "practice_dst_enabled", title = "Dragonspine Proc",  desc = "Simulate DST haste procs.",   tip = "Include Dragonspine Trophy haste procs in practice drills (seeds the in-panel DST toggle at session start)." },
        { key = "practice_aw_includes_pot", title = "AW Macro: Haste Pot", desc = "AW macro uses haste pot.", tip = "Paladin practice: the AW macro also activates the haste potion." },
        { key = "practice_aw_includes_sob", title = "AW Macro: Seal of Blood", desc = "AW macro casts SoB.", tip = "Paladin practice: the AW macro also casts Seal of Blood." },
    }
    for i = 1, #p_toggles do
        local sp = p_toggles[i]
        local card = create_toggle_card(p, half_w, sp.title, sp.desc,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                return d and d[sp.key] == true
            end,
            function(v)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[sp.key] = v end
            end,
            sp.tip)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        card:SetPoint("TOPLEFT", p_hdr, "BOTTOMLEFT", col * (half_w + 10) - 12, -6 - (row * 48))
        sync_list[#sync_list + 1] = card
    end

    local p_queue = create_slider_card(p, half_w, "Spell Queue Window", 0, 1000, 10, "%d ms",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            -- practice_ui.lua reads practice_spell_queue_window in SECONDS
            -- (default 0.4); the slider shows milliseconds like the options widget.
            return math.floor((((d and tonumber(d.practice_spell_queue_window)) or 0.4) * 1000) + 0.5)
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_spell_queue_window = v / 1000 end
        end,
        "Spell queue tolerance window in Practice Gym drills.")
    p_queue:SetPoint("TOPLEFT", p_hdr, "BOTTOMLEFT", -12, -104)
    sync_list[#sync_list + 1] = p_queue

    local p_txtsz = create_slider_card(p, half_w, "Grade Text Size", 14, 42, 1, "%d px",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and d.practice_result_text_size) or 28
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_result_text_size = v end
        end,
        "Font size of S/A/B/C/D/F grade popups in Practice Gym.")
    p_txtsz:SetPoint("LEFT", p_queue, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = p_txtsz

    local p_wspeed = create_slider_card(p, half_w, "Practice Weapon Speed", 0, 4, 0.1, "%0.1f s",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and tonumber(d.practice_weapon_speed)) or 0
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_weapon_speed = v end
        end,
        "Forced swing base speed for practice drills (0 = your equipped weapon). Read at session start.")
    p_wspeed:SetPoint("TOPLEFT", p_queue, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = p_wspeed

    local p_rdur = create_slider_card(p, half_w, "Result Popup Duration", 0.3, 3, 0.1, "%0.1f s",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and tonumber(d.practice_result_duration)) or 0.8
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_result_duration = v end
        end,
        "How long the S/A/B/C/D/F grade popup stays on screen.")
    p_rdur:SetPoint("LEFT", p_wspeed, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = p_rdur

    -- Result colors are stored 0-1 (practice_ui feeds them straight to
    -- SetTextColor); the dashboard picker produces 0-255, so convert on write.
    ---@param title string
    ---@param desc string
    ---@param key string
    ---@return table
    local function practice_color(title, desc, key)
        return create_color_swatch_card(p, half_w, title, desc,
            function()
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                return (d and d[key]) or { 255, 255, 255, 1 }
            end,
            function(new_col)
                local cur = frame.ST or get_addon()
                local d = get_class_db(cur)
                if d then d[key] = { new_col[1] / 255, new_col[2] / 255, new_col[3] / 255, new_col[4] } end
            end,
            "Click to customize " .. title .. ".")
    end
    local p_chit = practice_color("Result Hit Color", "Popup color on a hit/correct.", "practice_result_color_hit")
    p_chit:SetPoint("TOPLEFT", p_wspeed, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = p_chit

    local p_cmiss = practice_color("Result Miss Color", "Popup color on a miss.", "practice_result_color_miss")
    p_cmiss:SetPoint("TOPLEFT", p_chit, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = p_cmiss

    local p_mode = create_cycle_card(p, half_w, "Practice Mode",
        {
            { value = "class", label = "Class Session" },
            { value = "scenario", label = "Rotation Scenario" },
            { value = "drills", label = "Drill List" },
        },
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            local saved = d and d.practice_mode
            if saved == "class" or saved == "scenario" or saved == "drills" then
                return saved
            end
            -- Mirrors practice_ui's default: the main rotation opens practice
            -- wherever it can run, the class session stays the default otherwise.
            local pui = cur and cur.practice_ui
            if type(pui) == "table" and type(pui.practice_rotation_default_available) == "function"
                and pui.practice_rotation_default_available(cur) then
                return "scenario"
            end
            return "class"
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_mode = v end
        end,
        "Which session the Practice Gym Start/Stop toggle runs.")
    p_mode:SetPoint("TOPLEFT", p_cmiss, "BOTTOMLEFT", 0, -6)
    sync_list[#sync_list + 1] = p_mode

    local p_bl = create_slider_card(p, half_w, "Bloodlust Delay", 0, 120, 1, "%d s",
        function()
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            return (d and tonumber(d.practice_bl_delay)) or 0
        end,
        function(v)
            local cur = frame.ST or get_addon()
            local d = get_class_db(cur)
            if d then d.practice_bl_delay = v end
        end,
        "During a boss fight Bloodlust auto-fires after this many seconds (0 = fight start).")
    p_bl:SetPoint("LEFT", p_mode, "RIGHT", 10, 0)
    sync_list[#sync_list + 1] = p_bl

    p:SetHeight(662)
    refresh_hooks[#refresh_hooks + 1] = function()
        for i = 1, #sync_list do sync_list[i]:Sync() end
    end
end

--=========================================================================================
-- What's New popup (2.2.8): lazy singleton rendered from whats_new.lua's
-- embedded release table. Structure ported from TacoTip's createWhatsNewPopup
-- (dashboard.lua:6157 in the TacoTip tree): version chips, hero card, pooled
-- scrollable item cards, footer auto-show checkbox. Animations go through
-- ST:animate_frame (its Stop-restore semantics make an exit callback safe
-- without TacoTip's SetAlpha(1) patch); drag start cancels via the Stop door.
--=========================================================================================
local wn_frame = nil

local WN_TAG_COLORS = {
    NEW = "|cffe836ffNEW|r",
    ["UI-UX"] = "|cff8f34eaUI/UX|r",
    FIX = "|cff38d16aFIX|r",
    PERF = "|cffffb020PERF|r",
}

---@param ST? table
local function create_whats_new_popup(ST)
    local releases = (st.whats_new and st.whats_new.releases) or {}
    local POP_W, POP_H = 660, 540
    local frame = CreateFrame("Frame", "SwedgeTimerWhatsNewFrame", UIParent)
    frame:SetSize(POP_W, POP_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if type(frame.SetClampedToScreen) == "function" then frame:SetClampedToScreen(true) end
    if type(frame.RegisterForDrag) == "function" then frame:RegisterForDrag("LeftButton") end
    frame:SetScript("OnDragStart", function(self)
        local cur = self.ST or get_addon()
        if cur and type(cur.animate_frame_stop) == "function" then
            pcall(cur.animate_frame_stop, cur, self)
        end
        if type(self.StartMoving) == "function" then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        if type(self.StopMovingOrSizing) == "function" then self:StopMovingOrSizing() end
    end)
    paint_flat_box(frame, DASH_THEME.windowBg, DASH_THEME.borderCrimson)
    frame:Hide()
    frame.ST = ST

    ---@type table?
    local ui_special = rawget(_G, "UISpecialFrames")
    if type(ui_special) == "table" then
        ui_special[#ui_special + 1] = "SwedgeTimerWhatsNewFrame"
    end

    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(58)
    paint_flat_box(header, DASH_THEME.headerBg)

    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(36, 36)
    logo:SetPoint("LEFT", header, "LEFT", 12, 0)
    logo:SetTexture(LOGO_TEXTURE_PATH)

    local title = header:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2)
    title:SetText("What's New")

    local subtitle = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetText("|cff9ba3aeSwedgeTimer release notes|r")
    frame._wn_subtitle = subtitle

    local close_btn = create_action_btn(header, 28, 24, "X", "danger", function()
        D.hide_whats_new(frame.ST or get_addon())
    end, "Close", "Close this popup (ESC also works).")
    close_btn:SetPoint("RIGHT", header, "RIGHT", -12, 0)
    frame._wn_close_btn = close_btn

    local chips_row = CreateFrame("Frame", nil, frame)
    chips_row:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 12, -8)
    chips_row:SetPoint("TOPRIGHT", header, "BOTTOMRIGHT", -12, -8)
    chips_row:SetHeight(24)
    local chips = {}

    local hero = CreateFrame("Frame", nil, frame)
    hero:SetPoint("TOPLEFT", chips_row, "BOTTOMLEFT", 0, -8)
    hero:SetPoint("TOPRIGHT", chips_row, "BOTTOMRIGHT", 0, -8)
    hero:SetHeight(72)
    paint_flat_box(hero, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local hero_head = hero:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    hero_head:SetPoint("TOPLEFT", hero, "TOPLEFT", 12, -8)
    hero_head:SetPoint("RIGHT", hero, "RIGHT", -12, -8)
    hero_head:SetJustifyH("LEFT")

    local hero_sum = hero:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    hero_sum:SetPoint("TOPLEFT", hero_head, "BOTTOMLEFT", 0, -4)
    hero_sum:SetPoint("BOTTOMRIGHT", hero, "BOTTOMRIGHT", -12, 8)
    hero_sum:SetJustifyH("LEFT")
    hero_sum:SetJustifyV("TOP")
    frame._wn_hero_headline = hero_head
    frame._wn_hero_summary = hero_sum

    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    footer:SetHeight(42)
    paint_flat_box(footer, DASH_THEME.headerBg)

    local auto_box = CreateFrame("CheckButton", nil, footer, "UICheckButtonTemplate")
    auto_box:SetSize(26, 26)
    auto_box:SetPoint("LEFT", footer, "LEFT", 12, 0)
    attach_tooltip(auto_box, "Show on login",
        "Show this popup automatically on the first login after an update (the Overview 'Show What's New' switch).")
    auto_box:SetScript("OnClick", function(self)
        local prof = get_profile(frame.ST or get_addon())
        local nxt = not (prof and rawget(prof, "show_whats_new") ~= false)
        if prof then prof.show_whats_new = nxt end
        if type(self.SetChecked) == "function" then self:SetChecked(nxt) end
    end)
    local auto_label = footer:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    auto_label:SetPoint("LEFT", auto_box, "RIGHT", 4, 0)
    auto_label:SetJustifyH("LEFT")
    auto_label:SetText("Show on login")
    frame._wn_auto_box = auto_box

    local dash_btn = create_action_btn(footer, 130, 26, "Open Dashboard", "plain", function()
        D.hide_whats_new(frame.ST or get_addon())
        D.show(frame.ST or get_addon())
    end, "Open Dashboard", "Close this popup and open the /st dashboard.")
    dash_btn:SetPoint("RIGHT", footer, "RIGHT", -12, 0)
    frame._wn_dash_btn = dash_btn

    local got_btn = create_action_btn(footer, 90, 26, "Got It", "crimson", function()
        D.hide_whats_new(frame.ST or get_addon())
    end, "Got It", "Close this popup.")
    got_btn:SetPoint("RIGHT", dash_btn, "LEFT", -8, 0)
    frame._wn_got_btn = got_btn

    local useful = CreateFrame("Frame", nil, frame)
    useful:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 12, 8)
    useful:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -12, 8)
    useful:SetHeight(96)
    paint_flat_box(useful, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

    local useful_fs = useful:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    useful_fs:SetPoint("TOPLEFT", useful, "TOPLEFT", 12, -8)
    useful_fs:SetPoint("BOTTOMRIGHT", useful, "BOTTOMRIGHT", -12, 8)
    useful_fs:SetJustifyH("LEFT")
    useful_fs:SetJustifyV("TOP")
    local useful_lines = (st.whats_new and st.whats_new.useful_lines) or {}
    useful_fs:SetText("|cffff9b54Useful:|r\n" .. table.concat(useful_lines, "\n"))
    frame._wn_useful_fs = useful_fs

    local scroll_holder = CreateFrame("Frame", nil, frame)
    scroll_holder:SetPoint("TOPLEFT", hero, "BOTTOMLEFT", 12, -8)
    scroll_holder:SetPoint("BOTTOMRIGHT", useful, "TOPRIGHT", -12, 8)
    local PAGE_W = POP_W - 56
    local scroll_page = create_scroll_page(scroll_holder, PAGE_W)
    local body = scroll_page.body

    local max_items = 0
    for i = 1, #releases do
        if type(releases[i].items) == "table" and #releases[i].items > max_items then
            max_items = #releases[i].items
        end
    end
    local pool = {}
    for i = 1, max_items do
        local card = CreateFrame("Frame", nil, body)
        card:SetSize(PAGE_W - 8, 56)
        paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
        local tag = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        tag:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -7)
        tag:SetWidth(52)
        local ttl = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        ttl:SetPoint("TOPLEFT", tag, "TOPRIGHT", 6, 1)
        ttl:SetPoint("RIGHT", card, "RIGHT", -10, 0)
        ttl:SetJustifyH("LEFT")
        local dsc = card:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        dsc:SetPoint("TOPLEFT", tag, "BOTTOMLEFT", 0, -3)
        dsc:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -10, 6)
        dsc:SetJustifyH("LEFT")
        dsc:SetJustifyV("TOP")
        card._wn_item = true
        card.tag_fs = tag
        card.title_fs = ttl
        card.desc_fs = dsc
        card:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -((i - 1) * 64))
        card:Hide()
        pool[i] = card
    end
    frame._wn_pool = pool

    local function sync_auto_box()
        local prof = get_profile(frame.ST or get_addon())
        local on = (prof and rawget(prof, "show_whats_new") ~= false) or false
        if type(auto_box.SetChecked) == "function" then auto_box:SetChecked(on) end
    end

    ---@param release table
    local function render(release)
        if type(release) ~= "table" then return end
        hero_head:SetText("|cffe836ff" .. tostring(release.headline or "") .. "|r")
        hero_sum:SetText(tostring(release.summary or ""))
        subtitle:SetText("|cff9ba3aeSwedgeTimer v" .. tostring(release.version or "?")
            .. (release.pending and " · in development" or "") .. "|r")
        for i = 1, #chips do
            local chip = chips[i]
            if chip.release == release then
                set_flat_colors(chip.btn, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
            else
                set_flat_colors(chip.btn, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
            end
        end
        local items = type(release.items) == "table" and release.items or {}
        for i = 1, #pool do
            local card = pool[i]
            local item = items[i]
            if type(item) == "table" then
                card:Show()
                card.tag_fs:SetText(WN_TAG_COLORS[item.tag] or tostring(item.tag or ""))
                card.title_fs:SetText(tostring(item.title or ""))
                card.desc_fs:SetText(tostring(item.desc or ""))
            else
                card:Hide()
            end
        end
        if type(body.SetHeight) == "function" then
            body:SetHeight(math.max(200, (#items * 64) + 16))
        end
        sync_auto_box()
    end
    frame._wn_render = render

    for i = 1, #releases do
        local release = releases[i]
        local label = "v" .. tostring(release.version or "?") .. (release.pending and " *" or "")
        local chip_btn = create_action_btn(chips_row, 104, 24, label, "plain", function()
            if frame._wn_render then frame._wn_render(release) end
        end, "SwedgeTimer " .. tostring(release.version or ""), tostring(release.headline or ""))
        chip_btn:SetPoint("TOPLEFT", chips_row, "TOPLEFT", (i - 1) * 112, 0)
        chips[i] = { btn = chip_btn, release = release }
    end
    frame._wn_chips = chips
    return frame
end

---@return table?
function D.get_whats_new_frame()
    return wn_frame
end

-- Presents the popup for ST's current version. Non-force runs the
-- whats_new.lua version gate (toggle off or already-seen => false); force
-- (footer button / /st whatsnew) bypasses the gate. The seen version is
-- stamped before the frame shows. Returns true when shown.
---@param ST? table
---@param force? boolean
function D.show_whats_new(ST, force)
    ST = ST or get_addon()
    if not ST then
        return false
    end
    local wn = st.whats_new
    if type(wn) ~= "table" then
        return false
    end
    local profile = get_profile(ST)
    if not force and not wn.should_show(profile, ST.addon_version) then
        return false
    end
    if type(profile) == "table" and type(wn.mark_seen) == "function" then
        wn.mark_seen(profile, ST.addon_version)
    end
    if not wn_frame then
        wn_frame = create_whats_new_popup(ST)
    end
    wn_frame.ST = ST
    wn_frame._wn_hiding = false
    if type(ST.animate_frame_stop) == "function" then
        pcall(ST.animate_frame_stop, ST, wn_frame)
    end
    if wn_frame._wn_render then
        wn_frame._wn_render(wn.resolve_release(ST.addon_version))
    end
    if type(wn_frame.SetAlpha) == "function" then
        wn_frame:SetAlpha(1)
    end
    wn_frame:Show()
    if type(ST.animate_frame) == "function" then
        ST:animate_frame(wn_frame, "fadeInUp", { duration = 0.24, distance = 18 })
    end
    return true
end

---@param ST? table
function D.hide_whats_new(ST)
    if not wn_frame then
        return false
    end
    if type(wn_frame.IsShown) == "function" and not wn_frame:IsShown() then
        return false
    end
    local cur = ST or wn_frame.ST or get_addon()
    wn_frame._wn_hiding = true
    local started = false
    if cur and type(cur.animate_frame) == "function" then
        started = cur:animate_frame(wn_frame, "fadeOutDown", {
            duration = 0.16, distance = 14,
            ---@param f table
            onFinished = function(f)
                if f and f._wn_hiding then
                    f._wn_hiding = false
                    f:Hide()
                end
            end,
        }) == true
    end
    if not started then
        wn_frame._wn_hiding = false
        wn_frame:Hide()
    end
    return true
end

---@param ST table
local function create_dashboard(ST)
    local WIN_W, WIN_H = 880, 610
    local SIDEBAR_W = 168
    local CARD_W = WIN_W - SIDEBAR_W - 44

    local frame = CreateFrame("Frame", "SwedgeTimerDashboard", UIParent)
    frame:SetSize(WIN_W, WIN_H)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    if type(frame.SetClampedToScreen) == "function" then
        frame:SetClampedToScreen(true)
    end
    if type(frame.RegisterForDrag) == "function" then
        frame:RegisterForDrag("LeftButton")
    end
    frame:SetScript("OnDragStart", function(self)
        -- Sanctioned Stop door (main.lua): a drag starting mid-entrance must
        -- cancel the animation first, or the frame stays stranded at the
        -- translated anchor/alpha the tween left behind.
        local cur = self.ST or get_addon()
        if cur and type(cur.animate_frame_stop) == "function" then
            pcall(cur.animate_frame_stop, cur, self)
        end
        if type(self.StartMoving) == "function" then self:StartMoving() end
    end)
    frame:SetScript("OnDragStop", function(self)
        if type(self.StopMovingOrSizing) == "function" then self:StopMovingOrSizing() end
    end)
    paint_flat_box(frame, DASH_THEME.windowBg, DASH_THEME.borderCrimson)
    frame:Hide()

    ---@type table?
    local ui_special = rawget(_G, "UISpecialFrames")
    if type(ui_special) == "table" then
        ui_special[#ui_special + 1] = "SwedgeTimerDashboard"
    end

    -- Header (58 px)
    local header = CreateFrame("Frame", nil, frame)
    header:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
    header:SetHeight(58)
    paint_flat_box(header, DASH_THEME.headerBg)

    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetSize(40, 40)
    logo:SetPoint("LEFT", header, "LEFT", 12, 0)
    logo:SetTexture(LOGO_TEXTURE_PATH)

    local title = header:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2)
    title:SetText("|cffe836ffSWEDGE|r|cffffffffTIMER|r  |cffb070ffv" ..
        tostring((ST and ST.addon_version) or "2.3.1") .. "|r")

    local subtitle = header:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -2)
    subtitle:SetText("|cff9ba3ae" .. family_label() .. " · Engine: "
        .. tostring((ST and ST.swing_engine) or "?") .. "|r")
    frame.subtitle = subtitle

    local close = create_action_btn(header, 28, 24, "X", "danger", function()
        D.hide(frame.ST or get_addon())
    end, "Close Dashboard", "Close SwedgeTimer Dashboard (ESC also works).")
    close:SetPoint("RIGHT", header, "RIGHT", -12, 0)

    -- Active-class identity icon beside the close button (verified classicon_*
    -- texture; unknown classes simply omit it).
    local header_class_tex = class_icon_texture(ST and ST.player_class)
    if header_class_tex ~= nil then
        local class_icon = header:CreateTexture(nil, "ARTWORK")
        class_icon:SetSize(24, 24)
        class_icon:SetPoint("RIGHT", close, "LEFT", -10, 0)
        if type(class_icon.SetTexCoord) == "function" then
            class_icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        class_icon:SetTexture(header_class_tex)
        frame.class_icon = class_icon
    end

    -- Footer (42 px)
    local footer = CreateFrame("Frame", nil, frame)
    footer:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 1, 1)
    footer:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    footer:SetHeight(42)
    paint_flat_box(footer, DASH_THEME.headerBg)

    local design_btn = create_action_btn(footer, 118, 26, "Design Mode", "plain", function()
        if st.designmode and type(st.designmode.toggle) == "function" then
            st.designmode.toggle()
        end
    end, "Design Mode", "Toggle interactive drag-and-drop layout mode for bars and HUDs.")
    design_btn:SetPoint("LEFT", footer, "LEFT", 12, 0)

    local practice_btn = create_action_btn(footer, 118, 26, "Practice Gym", "emerald", function()
        -- v2.3.0 behind-window fix: hide the dashboard first (it owns DIALOG
        -- strata; a practice window launched from here painted UNDER it),
        -- then OPEN the trainer -- never toggle-stop a running session from
        -- a button labelled "Practice Gym" (ui.open is the options-entry
        -- contract; the panel's own X is the single exit). Toggle remains
        -- the fallback only on a hypothetical build without open().
        if type(D.hide) == "function" then
            pcall(D.hide, frame.ST or get_addon())
        end
        local pui = st.practice_ui
        if pui and type(pui.open) == "function" then
            pui.open(frame.ST or get_addon())
        elseif pui and type(pui.toggle) == "function" then
            pui.toggle(frame.ST or get_addon())
        end
    end, "Practice Gym", "Open the offline rotation & swing-timing practice trainer.")
    practice_btn:SetPoint("LEFT", design_btn, "RIGHT", 8, 0)

    local lock_btn = create_action_btn(footer, 118, 26, "Lock / Unlock", "plain", function()
        local cur_st = frame.ST or get_addon()
        local db = get_class_db(cur_st)
        if db and cur_st then
            db.timers_locked = not db.timers_locked
            if db.timers_locked and cur_st.lock_frames then
                cur_st:lock_frames()
            elseif not db.timers_locked and cur_st.unlock_frames then
                cur_st:unlock_frames()
            end
            frame:RefreshAll()
        end
    end, "Lock / Unlock Frames", "Toggle frame dragging and scroll-wheel scaling on swing bars.")
    lock_btn:SetPoint("LEFT", practice_btn, "RIGHT", 8, 0)
    frame.lock_btn = lock_btn

    local all_opts_btn = create_action_btn(footer, 128, 26, "All Settings", "crimson", function()
        open_ace_options()
    end, "All Settings (/st options)", "Open the full AceConfig tree for advanced per-spell and per-class tuning.")
    all_opts_btn:SetPoint("RIGHT", footer, "RIGHT", -12, 0)

    local whatsnew_btn = create_action_btn(footer, 118, 26, "What's New", "ember", function()
        if type(D.show_whats_new) == "function" then
            D.show_whats_new(frame.ST or get_addon(), true)
        end
    end, "What's New", "Show the release-notes popup for this version (/st whatsnew).")
    whatsnew_btn:SetPoint("RIGHT", all_opts_btn, "LEFT", -8, 0)

    -- Left Sidebar
    local sidebar = CreateFrame("Frame", nil, frame)
    sidebar:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, 0)
    sidebar:SetPoint("BOTTOMLEFT", footer, "TOPLEFT", 0, 0)
    sidebar:SetWidth(SIDEBAR_W)
    paint_flat_box(sidebar, DASH_THEME.sidebarBg)

    local content = CreateFrame("Frame", nil, frame)
    content:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 14, -12)
    content:SetPoint("BOTTOMRIGHT", footer, "TOPRIGHT", -14, 12)

    local pages = {}
    local nav_btns = {}
    local refresh_hooks = {}

    local SCROLL_TABS = { bars = true, appearance = true, hud = true, class = true, design = true }

    ---@param tab_key string?
    local function select_tab(tab_key)
        active_tab = tab_key
        for k, page in pairs(pages) do
            if k == tab_key then
                page:Show()
                if type(page.SetVerticalScroll) == "function" then
                    page:SetVerticalScroll(0)
                end
                -- Tab crossfade (alpha-only: pages are SetAllPoints, so only
                -- the alpha-only class is anchor-safe). Skipped while the
                -- dashboard itself is hidden (TacoTip's hidden-frame guard).
                if frame:IsShown() then
                    local cur = frame.ST or get_addon()
                    if cur and type(cur.animate_frame) == "function" then
                        cur:animate_frame(page, "fadeIn", { duration = 0.15 })
                    end
                end
            else
                page:Hide()
            end
        end
        for k, btn in pairs(nav_btns) do
            if k == tab_key then
                set_flat_colors(btn, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
                btn.txt:SetText("|cffffffff" .. btn.label_text .. "|r")
            else
                set_flat_colors(btn, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                btn.txt:SetText("|cff9ba3ae" .. btn.label_text .. "|r")
            end
        end
        if frame.RefreshAll then
            frame:RefreshAll()
        end
    end

    for i = 1, #D.TABS do
        local tab = D.TABS[i]
        local btn = create_action_btn(sidebar, SIDEBAR_W - 20, 32, tab.label, "plain", function()
            select_tab(tab.key)
        end, tab.label, tab.tip)
        btn.label_text = tab.label
        btn:SetPoint("TOPLEFT", sidebar, "TOPLEFT", 10, -12 - ((i - 1) * 38))
        nav_btns[tab.key] = btn

        local page
        if SCROLL_TABS[tab.key] then
            page = create_scroll_page(content, CARD_W)
        else
            page = CreateFrame("Frame", nil, content)
            page:SetAllPoints(content)
            page:Hide()
        end
        pages[tab.key] = page
    end

    -- 1) Overview Page
    do
        local p = pages.overview
        local status_card = CreateFrame("Frame", nil, p)
        status_card:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        status_card:SetSize(CARD_W, 78)
        paint_flat_box(status_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local status_icon = status_card:CreateTexture(nil, "ARTWORK")
        status_icon:SetSize(40, 40)
        status_icon:SetPoint("RIGHT", status_card, "RIGHT", -12, 0)
        if type(status_icon.SetTexCoord) == "function" then
            status_icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
        local initial_status_tex = class_icon_texture(ST and ST.player_class)
        if initial_status_tex ~= nil then
            status_icon:SetTexture(initial_status_tex)
        else
            status_icon:Hide()
        end
        status_card.class_icon = status_icon
        frame.overview_class_icon = status_icon

        local s_title = status_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        s_title:SetPoint("TOPLEFT", status_card, "TOPLEFT", 12, -10)
        s_title:SetText("|cffe03e2dActive Session Summary|r")

        local s_body = status_card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        s_body:SetPoint("TOPLEFT", s_title, "BOTTOMLEFT", 0, -6)
        s_body:SetPoint("RIGHT", status_card, "RIGHT", -62, 0)
        s_body:SetJustifyH("LEFT")

        local preset_card = CreateFrame("Frame", nil, p)
        preset_card:SetPoint("TOPLEFT", status_card, "BOTTOMLEFT", 0, -10)
        preset_card:SetSize(CARD_W, 82)
        paint_flat_box(preset_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local p_title = preset_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        p_title:SetPoint("TOPLEFT", preset_card, "TOPLEFT", 12, -10)
        p_title:SetText("Quick HUD Layout Presets")

        local core_btn = create_action_btn(preset_card, 160, 28, "Forever Core", "crimson", function()
            apply_hud_preset(frame.ST or get_addon(), "core")
        end, "Forever Core Preset", "Curated rotation-only icons for your active class (de-bloated from Side HUD duplicates).")
        core_btn:SetPoint("TOPLEFT", p_title, "BOTTOMLEFT", 0, -10)

        local full_btn = create_action_btn(preset_card, 180, 28, "Full + Trinkets", "ember", function()
            apply_hud_preset(frame.ST or get_addon(), "full")
        end, "Full + Trinkets Preset", "Show every tracked class spell plus both trinket slots on the Main HUD.")
        full_btn:SetPoint("LEFT", core_btn, "RIGHT", 10, 0)

        local min_btn = create_action_btn(preset_card, 150, 28, "Minimal", "plain", function()
            apply_hud_preset(frame.ST or get_addon(), "minimal")
        end, "Minimal Preset", "Compact 5-icon core rotation strip.")
        min_btn:SetPoint("LEFT", full_btn, "RIGHT", 10, 0)

        local theme_card = CreateFrame("Frame", nil, p)
        theme_card:SetPoint("TOPLEFT", preset_card, "BOTTOMLEFT", 0, -10)
        theme_card:SetSize(CARD_W, 82)
        paint_flat_box(theme_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local t_title = theme_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        t_title:SetPoint("TOPLEFT", theme_card, "TOPLEFT", 12, -10)
        t_title:SetText("Bar Visual Theme Presets")

        local theme_defs = {
            { key = "midnight", label = "Midnight Velvet", tip = "Deep navy/velvet dark background with slate borders and crisp white spark." },
            { key = "glass",    label = "Clean Glass",     tip = "Translucent frosted background with clean light borders." },
            { key = "elvui",    label = "Minimalist Flat", tip = "Flat statusbar with sharp 1 px black outline." },
            { key = "classic",  label = "Classic",         tip = "Traditional solid black/grey swing bar look." },
        }
        for idx = 1, #theme_defs do
            local td = theme_defs[idx]
            local tb = create_action_btn(theme_card, 145, 28, td.label, "plain", function()
                apply_bar_theme_preset(frame.ST or get_addon(), td.key)
                frame:RefreshAll()
            end, td.label, td.tip)
            tb:SetPoint("TOPLEFT", t_title, "BOTTOMLEFT", (idx - 1) * 155, -10)
        end

        local global_card = CreateFrame("Frame", nil, p)
        global_card:SetPoint("TOPLEFT", theme_card, "BOTTOMLEFT", 0, -10)
        global_card:SetSize(CARD_W, 82)
        paint_flat_box(global_card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local g_title = global_card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        g_title:SetPoint("TOPLEFT", global_card, "TOPLEFT", 12, -10)
        g_title:SetText("Global Addon Controls  |cff9ba3ae(Mouse wheel scrolls inside tabs)|r")

        local g_specs = {
            {
                label = "Addon Enabled",
                tip = "Master switch for SwedgeTimer on this profile.",
                ---@param cur table?
                get = function(cur) return cur and cur.db and cur.db.profile and cur.db.profile.enabled ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v)
                    if cur and cur.db and cur.db.profile then
                        cur.db.profile.enabled = v
                        refresh_bars_ui(cur)
                        refresh_hud_ui(cur)
                    end
                end,
            },
            {
                label = "Welcome Message",
                tip = "Show SwedgeTimer version banner in chat on login.",
                ---@param cur table?
                get = function(cur) return cur and cur.db and cur.db.profile and cur.db.profile.welcome_message ~= false end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v)
                    if cur and cur.db and cur.db.profile then
                        cur.db.profile.welcome_message = v
                    end
                end,
            },
            {
                label = "Tick Counters",
                tip = "Enable diagnostic swing/event tick counters (profile diag_tick_counters; diag.lua decides the gate at init, so it applies on reload).",
                ---@param cur table?
                get = function(cur) return cur and cur.db and cur.db.profile and cur.db.profile.diag_tick_counters == true end,
                ---@param cur table?
                ---@param v boolean
                set = function(cur, v) if cur and cur.db and cur.db.profile then cur.db.profile.diag_tick_counters = v end end,
            },
        }
        local g_btns = {}
        for idx = 1, #g_specs do
            local gs = g_specs[idx]
            local gb = create_action_btn(global_card, 165, 28, gs.label, "plain", function()
                local cur = frame.ST or get_addon()
                gs.set(cur, not gs.get(cur))
                frame:RefreshAll()
            end, gs.label, gs.tip)
            gb:SetPoint("TOPLEFT", g_title, "BOTTOMLEFT", (idx - 1) * 175, -10)
            g_btns[idx] = { btn = gb, spec = gs }
        end

        -- Interface motion + What's New preferences (2.2.8): profile keys,
        -- nil-safe ON reads (`~= false`) matching the consumers in main.lua
        -- (animate_frame gate) and whats_new.lua (popup gate).
        local ov_half_w = math.floor((CARD_W - 10) / 2)
        local animate_card = create_toggle_card(p, ov_half_w, "Animate UI",
            "Fade dashboard, tabs and popups in and out.",
            function()
                local prof = get_profile(frame.ST or get_addon())
                return prof and rawget(prof, "animate_ui") ~= false or false
            end,
            function(v)
                local prof = get_profile(frame.ST or get_addon())
                if prof then prof.animate_ui = v end
            end,
            "Reduced-motion switch: when OFF, ST:animate_frame is a no-op and every animation becomes instant.")
        animate_card:SetPoint("TOPLEFT", global_card, "BOTTOMLEFT", 0, -10)

        local whatsnew_card = create_toggle_card(p, ov_half_w, "Show What's New",
            "Release-notes popup on the first login after an update.",
            function()
                local prof = get_profile(frame.ST or get_addon())
                return prof and rawget(prof, "show_whats_new") ~= false or false
            end,
            function(v)
                local prof = get_profile(frame.ST or get_addon())
                if prof then prof.show_whats_new = v end
            end,
            "Show the What's New popup once per release at login. Reopen it any time with the footer button or /st whatsnew.")
        whatsnew_card:SetPoint("LEFT", animate_card, "RIGHT", 10, 0)
        frame.overview_toggles = { animate_ui = animate_card, show_whats_new = whatsnew_card }

        refresh_hooks[#refresh_hooks + 1] = function(cur_st)
            local cls = cur_st and cur_st.player_class or "?"
            local status_tex = class_icon_texture(cur_st and cur_st.player_class)
            if status_tex ~= nil then
                status_icon:SetTexture(status_tex)
                status_icon:Show()
            else
                status_icon:Hide()
            end
            local eng = cur_st and cur_st.swing_engine or "?"
            local db = get_class_db(cur_st)
            local locked = db and db.timers_locked and "Locked" or "Unlocked"
            s_body:SetText(string.format(
                "Client: %s   |   Class: %s   |   Swing Engine: %s   |   Frames: %s",
                family_label(), tostring(cls), tostring(eng), locked))
            for i = 1, #g_btns do
                local item = g_btns[i]
                if item.spec.get(cur_st) then
                    set_flat_colors(item.btn, DASH_THEME.cardActiveBg, DASH_THEME.borderCrimson)
                    item.btn.txt:SetText("|cffffffff" .. item.spec.label .. ": ON|r")
                else
                    set_flat_colors(item.btn, DASH_THEME.cardBg, DASH_THEME.borderSubtle)
                    item.btn.txt:SetText("|cff9ba3ae" .. item.spec.label .. ": OFF|r")
                end
            end
            animate_card:Sync()
            whatsnew_card:Sync()
        end
    end

    build_bars_page(frame, pages.bars.body, CARD_W, refresh_hooks)

    build_appearance_page(frame, pages.appearance.body, CARD_W, refresh_hooks)

    build_hud_page(frame, pages.hud.body, CARD_W, refresh_hooks, ST)

    build_class_page(frame, pages.class.body, CARD_W, refresh_hooks, ST)

    build_design_page(frame, pages.design.body, CARD_W, refresh_hooks)

    -- 5) Diagnostics Page: the live, copyable pane (2.2.8 diag lane). The text is the
    -- single-source builder output (D.build_diag_text -> st.diag.collect_lines) held in a
    -- multiline EditBox: Copy focuses it and selects all, ready for Ctrl+C. WoW exposes
    -- no clipboard API, so the copy itself is the client's Ctrl+C over the highlight.
    -- Auto-refresh rebuilds at most D.DIAG_PANE_INTERVAL apart and only while this page
    -- is the visible one: the tick lives on the page frame's OnUpdate, which the client
    -- never fires while the page/dashboard is hidden, so a closed dashboard pays zero
    -- rebuild cost. (There is no pre-existing dashboard tick seam to reuse - RefreshAll
    -- is interaction-driven only - so the gated page script is the cheapest honest hook.)
    -- Rebuilds are guard-isolated so a pane fault can never break the dashboard.
    do
        local p = pages.diag
        local box = CreateFrame("Frame", nil, p)
        box:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
        box:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, 38)
        paint_flat_box(box, DASH_THEME.inputBg, DASH_THEME.borderSubtle)

        local scroll = CreateFrame("ScrollFrame", nil, box)
        scroll:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -6)
        scroll:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -6, 24)
        if type(scroll.EnableMouseWheel) == "function" then
            scroll:EnableMouseWheel(true)
        end
        local scroll_child = CreateFrame("Frame", nil, scroll)
        scroll_child:SetSize(600, 400)
        if type(scroll.SetScrollChild) == "function" then
            pcall(scroll.SetScrollChild, scroll, scroll_child)
        end
        scroll:SetScript("OnMouseWheel", function(self, delta)
            if type(self.GetVerticalScroll) ~= "function" or type(self.SetVerticalScroll) ~= "function" then
                return
            end
            local cur = self:GetVerticalScroll() or 0
            local max_r = (type(self.GetVerticalScrollRange) == "function" and self:GetVerticalScrollRange()) or 0
            local nxt = cur - (delta * 38)
            if nxt < 0 then nxt = 0 end
            if nxt > max_r then nxt = max_r end
            self:SetVerticalScroll(nxt)
        end)

        local edit = CreateFrame("EditBox", nil, scroll_child)
        edit:SetPoint("TOPLEFT", scroll_child, "TOPLEFT", 4, -4)
        edit:SetPoint("TOPRIGHT", scroll_child, "TOPRIGHT", -4, -4)
        if type(edit.SetMultiLine) == "function" then
            pcall(edit.SetMultiLine, edit, true)
        end
        if type(edit.SetAutoFocus) == "function" then
            pcall(edit.SetAutoFocus, edit, false)
        end
        ---@type table?
        local font_obj = rawget(_G, "GameFontHighlightSmall")
        if type(edit.SetFontObject) == "function" and font_obj ~= nil then
            pcall(edit.SetFontObject, edit, font_obj)
        end

        local help_txt = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        help_txt:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 10, 6)
        help_txt:SetJustifyH("LEFT")
        help_txt:SetText("Copy selects all text here - press Ctrl+C to copy it (WoW has no clipboard API).")

        local diag_pane = { auto = true, acc = 0, since = 0, stamp_sec = -1 }

        local function select_all_diag()
            if type(edit.HighlightText) ~= "function" then
                return
            end
            local text = ""
            if type(edit.GetText) == "function" then
                local ok_text, got = pcall(edit.GetText, edit)
                if ok_text and type(got) == "string" then
                    text = got
                end
            end
            pcall(edit.HighlightText, edit, 0, #text)
        end
        edit:SetScript("OnEditFocusGained", function()
            select_all_diag()
        end)

        ---@param cur_override? table
        local function rebuild_diag(cur_override)
            local cur = cur_override or frame.ST or get_addon()
            local function apply()
                local text = D.build_diag_text(cur)
                edit:SetText(text)
                local line_count = 1
                for _ in string.gmatch(text, "\n") do
                    line_count = line_count + 1
                end
                local content_h = line_count * 13 + 16
                if type(scroll_child.SetHeight) == "function" then
                    scroll_child:SetHeight(content_h)
                end
                if type(edit.SetHeight) == "function" then
                    edit:SetHeight(content_h)
                end
                diag_pane.since = 0
                diag_pane.stamp_sec = -1
            end
            if st.guard and type(st.guard.run) == "function" and type(cur) == "table" then
                st.guard.run(cur, "dashboard:diag_pane", apply)
            else
                pcall(apply)
            end
        end

        local stamp = p:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
        stamp:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -2, 8)
        stamp:SetJustifyH("RIGHT")
        stamp:SetText("updated 0s ago")

        local refresh_btn = create_action_btn(p, 110, 26, "Refresh", "crimson", function()
            rebuild_diag()
        end, "Refresh Diagnostics", "Re-run live engine, hand, range, and module diagnostics now.")
        refresh_btn:SetPoint("BOTTOMLEFT", p, "BOTTOMLEFT", 0, 0)

        local copy_btn = create_action_btn(p, 96, 26, "Copy", "plain", function()
            if type(edit.SetFocus) == "function" then
                pcall(edit.SetFocus, edit)
            end
            select_all_diag()
        end, "Copy Diagnostics", "Selects all diagnostic text; press Ctrl+C to copy it (WoW has no clipboard API).")
        copy_btn:SetPoint("LEFT", refresh_btn, "RIGHT", 8, 0)

        local auto_box = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
        auto_box:SetSize(26, 26)
        if type(auto_box.SetChecked) == "function" then
            pcall(auto_box.SetChecked, auto_box, true)
        end
        attach_tooltip(auto_box, "Auto-refresh",
            "Rebuild the diagnostics text every 0.5s while this tab is open (uncheck to pause).")
        auto_box:SetScript("OnClick", function(self)
            diag_pane.auto = diag_pane.auto ~= true
            if type(self.SetChecked) == "function" then
                pcall(self.SetChecked, self, diag_pane.auto)
            end
        end)
        auto_box:SetPoint("LEFT", copy_btn, "RIGHT", 8, 0)
        local auto_label = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        auto_label:SetPoint("LEFT", auto_box, "RIGHT", 2, 0)
        auto_label:SetJustifyH("LEFT")
        auto_label:SetText("Auto-refresh")

        local chat_btn = create_action_btn(p, 130, 26, "Print to Chat", "plain", function()
            local cur = frame.ST or get_addon()
            if cur and type(cur.open_menu) == "function" then
                cur:open_menu("diag")
            end
        end, "Print to Chat", "Print the full verbose diagnostic report to your chat frame.")
        chat_btn:SetPoint("LEFT", auto_label, "RIGHT", 10, 0)

        p:SetScript("OnUpdate", function(_, elapsed)
            local step = type(elapsed) == "number" and elapsed or 0
            diag_pane.since = diag_pane.since + step
            local sec = math.floor(diag_pane.since)
            if sec ~= diag_pane.stamp_sec then
                diag_pane.stamp_sec = sec
                stamp:SetText("updated " .. tostring(sec) .. "s ago"
                    .. (diag_pane.auto and "" or " (paused)"))
            end
            if not diag_pane.auto then
                return
            end
            if active_tab ~= "diag" then
                return
            end
            if type(frame.IsShown) == "function" and not frame:IsShown() then
                return
            end
            if type(edit.HasFocus) == "function" then
                local ok_focus, focused = pcall(edit.HasFocus, edit)
                if ok_focus and focused == true then
                    return
                end
            end
            diag_pane.acc = diag_pane.acc + step
            if diag_pane.acc >= (D.DIAG_PANE_INTERVAL or 0.5) then
                diag_pane.acc = 0
                rebuild_diag()
            end
        end)

        refresh_hooks[#refresh_hooks + 1] = function(cur_st)
            rebuild_diag(cur_st)
        end

        p.diag_edit = edit
        p.diag_pane = diag_pane
        p.diag_stamp = stamp
        p.diag_copy_btn = copy_btn
        p.diag_refresh_btn = refresh_btn
        p.diag_auto_box = auto_box
    end

    -- 6) About Page
    do
        local p = pages.about
        local card = CreateFrame("Frame", nil, p)
        card:SetAllPoints(p)
        paint_flat_box(card, DASH_THEME.cardBg, DASH_THEME.borderSubtle)

        local body = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -14)
        body:SetPoint("BOTTOMRIGHT", card, "BOTTOMRIGHT", -14, 14)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        body:SetText(
            "|cffe03e2dSwedgeTimer 2|r — Universal Swing Timer, Next-Action Guide & Cooldown HUD\n\n"
            .. "|cffff9b54Slash Commands:|r\n"
            .. "  /st              Toggle this Dashboard\n"
            .. "  /st options      Open full AceConfig Options\n"
            .. "  /st design       Toggle Design Mode layout editor\n"
            .. "  /st practice     Toggle Practice Gym\n"
            .. "  /st diag         Print verbose runtime diagnostics\n"
            .. "  /st whatsnew     Show the release-notes popup\n\n"
            .. "|cffff9b54Supported Clients:|r\n"
            .. "  WoW Forever (1.60.1), Classic Era / SoD, TBC Anniversary, Wrath Titanforge\n\n"
            .. "|cff9ba3aeMaintained by AcidBomb (MIT License).|r"
        )
    end

    function frame:RefreshAll()
        local cur_st = self.ST or get_addon()
        if self.subtitle then
            self.subtitle:SetText("|cff9ba3ae" .. family_label() .. " · Engine: "
                .. tostring((cur_st and cur_st.swing_engine) or "?") .. "|r")
        end
        if self.lock_btn and self.lock_btn.txt then
            local db = get_class_db(cur_st)
            self.lock_btn.txt:SetText((db and db.timers_locked) and "Unlock Frames" or "Lock Frames")
        end
        for i = 1, #refresh_hooks do
            pcall(refresh_hooks[i], cur_st)
        end
    end

    frame.pages = pages
    frame.nav_btns = nav_btns
    frame.footer_btns = {
        design = design_btn,
        practice = practice_btn,
        lock = lock_btn,
        all_opts = all_opts_btn,
        whats_new = whatsnew_btn,
    }
    frame.select_tab = select_tab
    frame.ST = ST
    select_tab(active_tab)
    return frame
end

---@return table?
function D.get_frame()
    return dash_frame
end

---@param ST? table
---@param tab? string
function D.show(ST, tab)
    ST = ST or get_addon()
    ---@cast ST table
    if not dash_frame then
        dash_frame = create_dashboard(ST)
    else
        dash_frame.ST = ST
    end
    if tab and dash_frame.select_tab then
        dash_frame.select_tab(tab)
    elseif dash_frame.RefreshAll then
        dash_frame:RefreshAll()
    end
    -- Re-entry safety: cancel any in-flight exit fade before showing again
    -- (the Stop door restores the pre-animation anchor/alpha), and clear the
    -- hiding flag so a stale exit onFinished can never hide a re-shown frame.
    if ST and type(ST.animate_frame_stop) == "function" then
        pcall(ST.animate_frame_stop, ST, dash_frame)
    end
    dash_frame._dash_hiding = false
    dash_frame:Show()
    if ST and ST.animate_frame then
        ST:animate_frame(dash_frame, "fadeIn", { duration = 0.25 })
    end
    return dash_frame
end

-- Exit fade (2.2.8, prior-audit P1): fadeOutDown through the door with
-- onFinished -> Hide(); the door's Stop-restore runs first, so no stranded
-- translate/alpha. Falls back to instant Hide() whenever the door cannot
-- animate (no lib, reduced motion, no anchor). Returns true when the frame
-- was shown (hide started), false otherwise.
---@param ST? table
function D.hide(ST)
    if not dash_frame then
        return false
    end
    if type(dash_frame.IsShown) == "function" and not dash_frame:IsShown() then
        return false
    end
    local cur = ST or dash_frame.ST or get_addon()
    dash_frame._dash_hiding = true
    local started = false
    if cur and type(cur.animate_frame) == "function" then
        started = cur:animate_frame(dash_frame, "fadeOutDown", {
            duration = 0.16, distance = 12,
            ---@param f table
            onFinished = function(f)
                if f and f._dash_hiding then
                    f._dash_hiding = false
                    f:Hide()
                end
            end,
        }) == true
    end
    if not started then
        dash_frame._dash_hiding = false
        dash_frame:Hide()
    end
    return true
end

---@param ST? table
---@param tab? string
function D.toggle(ST, tab)
    if dash_frame and dash_frame:IsShown() then
        D.hide(ST)
        return false
    end
    D.show(ST, tab)
    return true
end

---@param tab string?
function D.select_tab(tab)
    if dash_frame and dash_frame.select_tab then
        dash_frame.select_tab(tab)
    else
        active_tab = tab
    end
end

---@param ST? table
function D.refresh(ST)
    if dash_frame and dash_frame.RefreshAll then
        dash_frame.ST = ST or dash_frame.ST
        dash_frame:RefreshAll()
    end
end
