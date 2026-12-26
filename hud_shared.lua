--=========================================================================================
-- hud_shared.lua: shared icon helpers for the three cooldown HUDs
-- (hud.lua Main, utility_hud.lua right, class_tools_hud.lua left).
--
-- F1 dedupe (2026-12-21): prepare_text_binding / update_text_color_curve /
-- release_text_binding / layout_icon_borders / suppress_external_cd_text /
-- hud_save_position were copy-pasted (byte-identical in Utility/Class Tools;
-- Main's variants differ only in tick + colour sources, which are parameters
-- here). One implementation, three consumers. No state lives here: every
-- function works on the caller's icon/db values, exactly as the copies did.
--=========================================================================================
local _, st = ...
st = st or {}

local shared = {}
st.hud_shared = shared

local floor = math.floor
local max = math.max

-- Lazily build the native countdown binding for an icon. Failure is latched
-- per icon (text_binding_failed): a client that cannot build it keeps the
-- manual text path and simply shows no fabricated text.
---@param icon table
---@param api table
---@param tick number
---@return table?
function shared.prepare_text_binding(icon, api, tick)
    if icon.text_binding ~= nil then
        return icon.text_binding
    end
    if icon.text_binding_failed then
        return nil
    end
    if type(api) ~= "table" or type(api.create_duration_text_binding) ~= "function"
        or type(api.create_duration_number_formatter) ~= "function" then
        icon.text_binding_failed = true
        return nil
    end
    local ok_b, binding = pcall(api.create_duration_text_binding)
    local ok_f, formatter = pcall(api.create_duration_number_formatter)
    if not ok_b or binding == nil or not ok_f or formatter == nil then
        icon.text_binding_failed = true
        return nil
    end
    local applied = pcall(function()
        binding:SetFontString(icon.native_text or icon.text)
        binding:SetFormatter(formatter)
        binding:SetUpdateInterval(tick)
        binding:SetZeroDurationText("")
        binding:SetExpiredText("")
    end)
    if not applied then
        icon.text_binding_failed = true
        return nil
    end
    icon.text_binding = binding
    return binding
end

-- The warn colour without reading the number: the binding evaluates this
-- curve against the (possibly secret-valued) remaining duration natively.
-- `key` is the caller's change guard (nil = always try once via text_curve_set).
---@param binding table
---@param icon table
---@param api table
---@param warn_seconds number
---@param warn_color table
---@param normal_color table
---@param key? table|string|number|boolean
function shared.update_text_color_curve(binding, icon, api, warn_seconds, warn_color, normal_color, key)
    if type(api) ~= "table" or type(api.create_duration_text_color_curve) ~= "function" then
        return
    end
    if key ~= nil then
        local prev = icon.text_curve_key
        if prev ~= nil and prev[1] == warn_color and prev[2] == normal_color then
            return
        end
    elseif icon.text_curve_set then
        return
    end
    local ok, curve, property = pcall(api.create_duration_text_color_curve, warn_seconds,
        { r = warn_color[1], g = warn_color[2], b = warn_color[3], a = warn_color[4] or 1 },
        { r = normal_color[1], g = normal_color[2], b = normal_color[3], a = normal_color[4] or 1 })
    if not ok or curve == nil then
        return
    end
    local applied = pcall(function()
        binding:SetTextColorCurve(curve, property)
    end)
    if applied then
        icon.text_curve_set = true
        if key ~= nil then
            icon.text_curve_key = { warn_color, normal_color }
        end
    end
end

---@param icon table
function shared.release_text_binding(icon)
    if icon.text_binding ~= nil and icon.text_binding_owned then
        pcall(icon.text_binding.Disable, icon.text_binding)
        icon.text_binding_owned = false
        icon.text_value = nil
    end
    if icon.native_text ~= nil then
        icon.native_text:Hide()
    end
end

-- House 1px text shadow (outline=none legibility fallback, v2.3.0 text pass).
---@param text table?
function shared.apply_text_shadow(text)
    if text == nil then
        return
    end
    ---@cast text table
    if type(text.SetShadowColor) == "function" then
        pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    end
    if type(text.SetShadowOffset) == "function" then
        pcall(text.SetShadowOffset, text, 1, -1)
    end
end

---@param icon table
function shared.suppress_external_cd_text(icon)
    if icon.cooldown.SetHideCountdownNumbers then
        icon.cooldown:SetHideCountdownNumbers(true)
    end
    icon.cooldown.noCooldownCount = true
    icon.cooldown.noOCC = true
    icon.cooldown.hideText = true
    icon.noCooldownCount = true
    icon.noOCC = true
    icon.hideText = true
end

-- Border colour with change latch (identical in Utility/Class Tools).
---@param icon table
---@param color table
---@param fallback? table
function shared.set_border_color(icon, color, fallback)
    local borders = icon.borders
    if not borders then
        return
    end
    local c = color or fallback
    local prev = icon._border_color
    if prev and prev[1] == c[1] and prev[2] == c[2] and prev[3] == c[3] and prev[4] == c[4] then
        return
    end
    icon._border_color = c
    for _, tex in pairs(borders) do
        tex:SetColorTexture(c[1], c[2], c[3], c[4])
    end
end

---@param icon table
---@param obj DurationObject|table?
---@param show_text boolean
---@param api table
---@param tick number
---@param warn_seconds number
---@param warn_color table
---@param normal_color table
function shared.apply_native_duration_object(icon, obj, show_text, api, tick, warn_seconds, warn_color, normal_color)
    if obj == nil or type(icon.cooldown.SetCooldownFromDurationObject) ~= "function" then
        return false
    end
    local sink_ok = pcall(icon.cooldown.SetCooldownFromDurationObject, icon.cooldown, obj, true)
    if not sink_ok then
        return false
    end
    shared.suppress_external_cd_text(icon)
    icon.cooldown:Show()
    icon.text:Hide()
    if show_text then
        local binding = shared.prepare_text_binding(icon, api, tick)
        if binding ~= nil then
            shared.update_text_color_curve(binding, icon, api, warn_seconds, warn_color, normal_color)
            local dur_ok = pcall(binding.SetDuration, binding, obj)
            if dur_ok then
                pcall(binding.Enable, binding)
                icon.text_binding_owned = true
                icon.native_text:Show()
            end
        end
    else
        shared.release_text_binding(icon)
    end
    return true
end

---@param icon table
---@param border_size number?
function shared.layout_icon_borders(icon, border_size)
    local b = max(0, floor(border_size or 1))
    local borders = icon.borders
    if not borders then
        return
    end
    for _, tex in pairs(borders) do
        if b == 0 then
            tex:Hide()
        else
            tex:Show()
        end
    end
    if b == 0 then
        return
    end
    borders.TOP:ClearAllPoints()
    borders.TOP:SetPoint("TOPLEFT", icon, "TOPLEFT", -b, b)
    borders.TOP:SetPoint("TOPRIGHT", icon, "TOPRIGHT", b, b)
    borders.TOP:SetHeight(b)

    borders.BOTTOM:ClearAllPoints()
    borders.BOTTOM:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", -b, -b)
    borders.BOTTOM:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", b, -b)
    borders.BOTTOM:SetHeight(b)

    borders.LEFT:ClearAllPoints()
    borders.LEFT:SetPoint("TOPLEFT", icon, "TOPLEFT", -b, 0)
    borders.LEFT:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", -b, 0)
    borders.LEFT:SetWidth(b)

    borders.RIGHT:ClearAllPoints()
    borders.RIGHT:SetPoint("TOPRIGHT", icon, "TOPRIGHT", b, 0)
    borders.RIGHT:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", b, 0)
    borders.RIGHT:SetWidth(b)
end

-- Shared drag-save geometry: centre offsets from UIParent's centre, converted
-- through the effective-scale ratio. Returns x, y (or nil when the geometry
-- cannot be read safely - secret or non-numeric reads never do arithmetic).
-- True when `start` may be touched (compared/tested) without raising: on
-- clients without canaccessallvalues a plain number is readable by definition
-- (no value is ever secret there); with the probe present, pcall it and treat
-- any refusal as unreadable. Shared by the two side-HUD cooldown fallbacks.
---@param api table
---@param canaccessallvalues_fn function?
---@param start? number
function shared.start_readable(api, canaccessallvalues_fn, start)
    if start == nil then
        return true
    end
    if type(canaccessallvalues_fn) == "function" then
        local ok, ans = pcall(canaccessallvalues_fn, start)
        if ok then
            return ans == true
        end
        return false
    end
    local is_secret_fn = type(api) == "table" and api.is_secret or nil
    if type(is_secret_fn) == "function" then
        local ok, ans = pcall(is_secret_fn, start)
        if ok then
            return ans ~= true
        end
        return false
    end
    return type(start) == "number"
end

---@param frame table|Frame|nil
---@param api table?
function shared.hud_save_position(frame, api)
    if type(frame) ~= "table" then
        return nil, nil
    end
    ---@cast frame table
    if type(frame.GetCenter) ~= "function" then
        return nil, nil
    end
    local cx, cy = frame:GetCenter()
    local ux, uy
    if type(UIParent) == "table" and type(UIParent.GetCenter) == "function" then
        ux, uy = UIParent:GetCenter()
    end
    if type(cx) ~= "number" or type(cy) ~= "number" or type(ux) ~= "number" or type(uy) ~= "number" then
        return nil, nil
    end
    local is_secret_fn = type(api) == "table" and api.is_secret or nil
    if type(is_secret_fn) == "function"
        and (is_secret_fn(cx) or is_secret_fn(cy) or is_secret_fn(ux) or is_secret_fn(uy)) then
        return nil, nil
    end
    local fs = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
    local us = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local s = (type(fs) == "number" and type(us) == "number" and us > 0) and (fs / us) or 1
    return floor((cx * s - ux) + 0.5), floor((cy * s - uy) + 0.5)
end

if st.debug and st.utils then st.utils.print_msg('-- Parsed hud_shared.lua module correctly') end
