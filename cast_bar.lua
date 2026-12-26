--=========================================================================================
-- Generic cast bar: icon + spell name + progress for casts that have no class
-- surface of their own. Spec: bench/audit228_castbar_classes_2026-12-13.md
-- (ranked P1 generic widget on the power-bar pattern; operator order 2026-12-13
-- "check if any of the other classes could use a cast bar similar to hunters").
--
-- PER-CLASS MATRIX (the module's whole class contract; ONE consumer rule):
--   SHAMAN   shipped ON  (preset cast_bar_enabled = true)  - LB/CL every GCD
--   DRUID    shipped ON  (preset cast_bar_enabled = true)  - Wrath/Starfire/Hurricane
--   PALADIN  shipped OFF (preset cast_bar_enabled = false, opt-in) - HoW 1 s execute
--            window only; Holy Shock is instant (DB2-proven, study section 2.5).
--   HUNTER / WARRIOR / ROGUE (and every other class): INERT. No frame is created
--            (init refuses), no cast is ever read, even if a profile row somehow
--            carries cast_bar_enabled = true. Hunter keeps its own strictly
--            richer bar (hunter_ui.lua: window face, no-clip tint, latency
--            slice - none of that is copied here); warrior keeps its dedicated
--            Slam bar (classes/warrior.lua); rogue has no timed casts at all.
-- The consumer rule for the three supported classes is the standing nil-safe
-- one: `cast_bar_enabled ~= false` shows. The per-class SHIPPED defaults live
-- in config_presets.lua (ST.SHAMAN/DRUID/PALADIN .defaults); there is no
-- cast_bar_enabled row in the shared class_defaults, so unsupported classes
-- never grow one. Paladin ships off because its preset ships false explicitly.
--
-- PLACEMENT: a UIParent-anchored movable frame (the alert_group pattern,
-- alert_group.lua place/register_design_element), CENTER at the profile
-- cast_bar_x / cast_bar_y offsets, shipped 0 / +100 - below the proc-alert
-- group (whose shipped +200 centre puts its bottom row near +131) and clear
-- of the centre-alert zone, above the character. Position is drag-placed
-- through designmode.lua DM.register_element ("cast_bar"); the save path
-- writes cast_bar_x/_y and re-places. This deliberately differs from the
-- study section 4 sketch (mount on the primary hand's anchor_frame above the
-- swing stack): the build brief mandates the UIParent movable frame, which
-- also keeps the widget independent of swing-bar visibility entirely.
-- Width is the swing bars' 275 px default (power_bar.lua DEFAULT_WIDTH);
-- height is cast_bar_height (shipped 15, the hunter precedent), clamped
-- 6..40. Strata MEDIUM set once at init; the anchor point is re-made only out
-- of combat lockdown (place() returns early under lockdown, alert shape).
--
-- DRIVER: a SEPARATE never-hidden driver frame (parented to UIParent, stance
-- pattern - OnUpdate does not run on a hidden frame, and the tick that must
-- hide a finished cast cannot live on the bar itself). It owns the cast
-- lifecycle events (UNIT_SPELLCAST_START/SUCCEEDED/STOP/FAILED/INTERRUPTED,
-- plus UNIT_SPELLCAST_CHANNEL_START/STOP probe-gated through
-- C_EventUtils.IsEventValid when the probe exists - the power_bar house
-- pattern) and a throttled OnUpdate poll backstop at 0.05 s (a 1.0-1.5 s
-- cast needs finer than the power bar's 0.25 s PAINT_INTERVAL). Events wake
-- an immediate guarded tick; the poll covers a lost event. Every tick runs
-- under the shared st.guard contract when present (first-throw notice once,
-- quarantine at 25). Creation is an insecure frame; init does not refuse
-- under lockdown (rows start hidden, place() defers) - the alert_group shape.
--
-- FACES:
--   Numeric (primary, every family): api.UnitCastingSpell (compat fold:
--     cast first, channel second - Hurricane/Tranquility ride it unchanged)
--     gives name/spell_id/start/end in seconds. Progress is a real StatusBar
--     (SetMinMaxValues 0..duration, SetValue elapsed) so a long cast paints
--     smoothly; the cast clock is re-anchored on our own api.get_time() axis
--     exactly like the hunter bar (hunter_ui.lua cast anchor: the client's
--     stamp axis can sit at an offset from get_time(), and now-start would
--     freeze the bar at zero). Label is "name tenths" with one SetText per
--     tenth per spell (hunter update_cast_text shape), formatted only after
--     every field passed type + is_secret guards. The icon resolves lazily
--     per spell id through api.GetSpellInfo with a bounded retry.
--   Secret (WoW Forever fallback only): when the numeric read is nil,
--     api.UnitCastingDuration's opaque duration object feeds a lazily created
--     StatusBar through pcall(SetTimerDuration) - the hunter secret-face shape
--     (hunter_ui.lua ensure_secret_cast_bar / read_secret_cast). Tint, tenths
--     and latency are absent on this face by construction (there is nothing
--     readable to compute them from). The sink is pcall'd because
--     StatusBar:SetTimerDuration is SecretArguments = "AllowedWhenUntainted"
--     (study P2, UNVERIFIED in-client): a throw hides the bar and the tick
--     survives - fail closed, never an error surface.
--   No cast / unreadable: hidden. Unknown is never painted as a guess.
--
-- SECRET DISCIPLINE (per field; compat is the only cast reader - no bare
-- UnitCastingInfo/UnitChannelInfo/UnitCastingDuration global is touched here):
--   name / spell_id / start / end from api.UnitCastingSpell: compat already
--     nil-degrades a secret payload whole (compat.lua:1526-1550) and nils
--     non-accessible bounds (:1577-1588); this module still re-guards with
--     type() + api.is_secret BEFORE any comparison, arithmetic, format or
--     table key. A secret name/spell_id/bound discards the numeric face.
--   Auto Shot (id 75 OR the client's own Auto Shot name) never paints: the
--     generic bar has no hunter window face, and the exclusion makes that
--     structural instead of tabular. The comparison runs only on readable
--     values (is_secret first) - a secret id/name is never compared.
--   duration object: opaque. It is handed UNTOUCHED to SetTimerDuration and
--     to nothing else - no arithmetic, no comparison, no formatting (the
--     offline sentinel in tests/cast_bar_state.lua raises on contact, which
--     is what makes a regression loud). The raw name it rides with is copied
--     to the FontString only when it is a plain string type, behind pcall,
--     and never compared unless readable.
--   Per-spell always-secret flags (study P1) simply route that spell to the
--     secret face or to hidden; the widget behaviour is unchanged either way.
--
-- COST SEGMENT COEXISTENCE (no coupling, by design): the power bar's cost
-- segment (power_bar.lua) already reacts to the same casts through its own
-- event latch + poll backstop. This module is a second independent reader of
-- the same compat fold (0.05 s vs its 0.25 s); the two surfaces show
-- different quantities (name+progress here, mana slice there) and neither
-- reads the other's state.
--
-- KEYS (per-class presets in config_presets.lua; runtime fallbacks here):
--   cast_bar_enabled  shaman/druid true, paladin false (consumer ~= false)
--   cast_bar_height   15 (clamp 6..40)
--   cast_bar_color    {1,1,1,1} (0-1 floats, the hunter cast-colour contract)
--   cast_bar_x / _y   0 / 100 (UIParent-unit centre offsets)
--
-- CLASSIC FAMILIES: classic UnitCastingInfo/UnitChannelInfo exist with zero
-- secret annotations (study section 3.3), so the numeric face is the whole
-- story there; the duration-object fallback is gated to st.family ==
-- "FOREVER" (hunter :969-971 precedent) and inerts when the compat reader is
-- absent. When api.UnitCastingSpell is unavailable entirely, the bar hides.
--=========================================================================================
local addon_name, st = ...

st.cast_bar = st.cast_bar or {}
local CB = st.cast_bar

CB.DEFAULT_WIDTH = 275
CB.DEFAULT_HEIGHT = 15
CB.MIN_HEIGHT = 6
CB.MAX_HEIGHT = 40
CB.DEFAULT_X = 0
CB.DEFAULT_Y = 100
CB.POLL_INTERVAL = 0.05
CB.ICON_RETRY_SECONDS = 5
CB.AUTO_SHOT_ID = 75
CB.STATUS_BAR_TEXTURE = "Interface\\Buttons\\WHITE8X8"
CB.BG_COLOR = { 0.0, 0.0, 0.0, 0.8 }
CB.TEXT_COLOR = { 1.0, 1.0, 1.0, 1.0 }
CB.DEFAULT_COLOR = { 1.0, 1.0, 1.0, 1.0 }

-- The only classes this module renders for (see the header matrix). HUNTER is
-- absent on purpose (its own bar owns the hunter cast surface); WARRIOR and
-- ROGUE are absent (dedicated Slam bar / no casts). init refuses every class
-- not listed here and update() re-checks, so a toggled-on profile row on an
-- unsupported class still reads nothing and paints nothing.
CB.SUPPORTED = {
    SHAMAN = true,
    DRUID = true,
    PALADIN = true,
}

CB.ready = false
CB.inert = false
CB.frame = nil
CB.driver = nil
CB.last_state = nil
CB.class = nil -- diag never-ticked face (diag.lua castbar_line reads cb.class there); ticked states carry class in last_state
CB.icon_cache = {}
CB.icon_retry_at = {}

-- The guard's chat label (guard.lua owns the contract; absent is fine).
if type(st.guard) == "table" and type(st.guard.label) == "function" then
    st.guard.label("cast_bar", "Cast bar")
end

--=========================================================================================
-- Pure helpers (frameless; exercised by tests/cast_bar_state.lua without a client)
--=========================================================================================
local function api_table()
    ---@type STApi?
    local api = rawget(st, "api")
    if type(api) == "table" then
        return api
    end
    return nil
end

-- Fail-closed secret probe: compat's api.is_secret refuses-to-answer => secret;
-- a missing probe (classic clients, sandboxes) is the documented no-secret
-- no-op. type() itself is safe on a secret; this only ever feeds a boolean
-- branch, never a value test on the probed value.
---@param api table?
---@param value table|string|number|boolean|nil
local function is_secret_value(api, value)
    if type(api) == "table" and type(api.is_secret) == "function" then
        local ok, answer = pcall(api.is_secret, value)
        if not ok then
            return true
        end
        return answer == true
    end
    return false
end

local function now_time()
    local api = api_table()
    if api == nil or type(api.get_time) ~= "function" then
        return nil
    end
    local ok, value = pcall(api.get_time)
    if ok and type(value) == "number" and value == value then
        return value
    end
    return nil
end

---@param ST table
function CB.class_of(ST)
    if type(ST) ~= "table" then
        return nil
    end
    local class = ST.active_class
    if type(class) ~= "string" then
        class = ST.player_class
    end
    if type(class) ~= "string" then
        return nil
    end
    return class
end

---@param ST table
function CB.supported_class(ST)
    local class = CB.class_of(ST)
    if class == nil then
        return false
    end
    return CB.SUPPORTED[class] == true
end

-- The ONE consumer rule (see header): a supported class shows unless an
-- explicit false (or a master switch) turns it off; nil reads on, which is
-- what the shaman/druid shipped true and the paladin shipped false presets
-- resolve to on a fresh or upgraded profile.
---@param class_db table?
---@param profile_db table?
function CB.enabled_for(class_db, profile_db)
    if type(class_db) ~= "table" then
        return false
    end
    if class_db.class_enabled == false then
        return false
    end
    if profile_db ~= nil and profile_db.enabled == false then
        return false
    end
    return class_db.cast_bar_enabled ~= false
end

-- Configured height clamped to the shipped range; nil/garbage/NaN reads the
-- shipped default (CB.DEFAULT_HEIGHT, pinned equal to the preset value).
---@param class_db table?
---@return number
function CB.height_for(class_db)
    local height = type(class_db) == "table" and tonumber(class_db.cast_bar_height) or nil
    if height == nil or height ~= height then
        return CB.DEFAULT_HEIGHT
    end
    if height < CB.MIN_HEIGHT then
        return CB.MIN_HEIGHT
    end
    if height > CB.MAX_HEIGHT then
        return CB.MAX_HEIGHT
    end
    return height
end

-- 0-1 colour channels from a stored cast_bar_color (the hunter 0-1 float
-- contract; a {r,g,b,a} named table reads identically). Any unreadable
-- channel falls the whole colour back to the shipped white - never a guess
-- per channel.
---@param class_db table?
---@return number[]
function CB.color_for(class_db)
    local color = type(class_db) == "table" and class_db.cast_bar_color or nil
    if type(color) == "table" then
        local r = tonumber(color[1]) or tonumber(color.r)
        local g = tonumber(color[2]) or tonumber(color.g)
        local b = tonumber(color[3]) or tonumber(color.b)
        local a = tonumber(color[4]) or tonumber(color.a)
        if r ~= nil and g ~= nil and b ~= nil and a ~= nil
            and r == r and g == g and b == b and a == a then
            return { r, g, b, a }
        end
    end
    local d = CB.DEFAULT_COLOR
    return { d[1], d[2], d[3], d[4] }
end

-- Cast progress fraction in [0, 1] from our own clock anchor; nil when the
-- window is not a usable positive span (unknown is not "empty").
---@param elapsed number
---@param duration number
function CB.progress_fraction(elapsed, duration)
    if type(elapsed) ~= "number" or type(duration) ~= "number" then
        return nil
    end
    if elapsed ~= elapsed or duration ~= duration or duration <= 0 then
        return nil
    end
    local fraction = elapsed / duration
    if fraction < 0 then
        return 0
    end
    if fraction > 1 then
        return 1
    end
    return fraction
end

--=========================================================================================
-- Icon resolution: the spell id's client icon, cached per id with a bounded
-- retry (a cold spell cache must never become a per-tick call storm). A secret
-- icon is "no answer yet", never a texture (the alert/stance discipline).
--=========================================================================================
---@param spell_id number?
---@param now? number
function CB.resolve_icon(spell_id, now)
    if type(spell_id) ~= "number" then
        return nil
    end
    local cached = CB.icon_cache[spell_id]
    if cached ~= nil then
        return cached
    end
    if type(now) == "number" and CB.icon_retry_at[spell_id] ~= nil
        and now < CB.icon_retry_at[spell_id] then
        return nil
    end
    local api = api_table()
    if api == nil or type(api.GetSpellInfo) ~= "function" then
        return nil
    end
    local ok, _, _, icon = pcall(api.GetSpellInfo, spell_id)
    if ok and (type(icon) == "string" or type(icon) == "number") and not is_secret_value(api, icon) then
        CB.icon_cache[spell_id] = icon
        return icon
    end
    if type(now) == "number" then
        CB.icon_retry_at[spell_id] = now + CB.ICON_RETRY_SECONDS
    end
    return nil
end

-- The client's own Auto Shot name (for the name-only exclusion on payloads
-- without a numeric id), resolved once and cached; the English literal is
-- the cold-cache fallback (hunter_ui.lua auto_shot_name precedent).
function CB.auto_shot_name()
    if CB._auto_name ~= nil then
        return CB._auto_name
    end
    local name = "Auto Shot"
    local api = api_table()
    if api ~= nil and type(api.GetSpellInfo) == "function" then
        local ok, answered = pcall(api.GetSpellInfo, CB.AUTO_SHOT_ID)
        if ok and type(answered) == "string" and not is_secret_value(api, answered) then
            name = answered
        end
    end
    CB._auto_name = name
    return name
end

--=========================================================================================
-- Cast reads (compat only). Both readers return nil for "nothing readable";
-- neither ever compares, formats or does arithmetic on a secret. The Auto
-- Shot exclusion runs only on readable values (is_secret BEFORE the test).
--=========================================================================================
function CB.read_live_cast()
    local api = api_table()
    if api == nil or type(api.UnitCastingSpell) ~= "function" then
        return nil
    end
    local ok, name, spell_id, cast_start, cast_end = pcall(api.UnitCastingSpell, "player")
    if not ok or type(name) ~= "string" or name == "" then
        return nil
    end
    -- Secret discipline first: a secret name/spell id is never compared,
    -- formatted or used as an identity. spell_id may legitimately be nil
    -- (older classic payloads); the name check then carries the exclusion.
    if is_secret_value(api, name) then
        return nil
    end
    if spell_id ~= nil and (type(spell_id) ~= "number" or is_secret_value(api, spell_id)) then
        return nil
    end
    if type(cast_start) ~= "number" or type(cast_end) ~= "number" then
        return nil
    end
    if is_secret_value(api, cast_start) or is_secret_value(api, cast_end) then
        return nil
    end
    if cast_start ~= cast_start or cast_end ~= cast_end then
        return nil
    end
    if cast_end <= cast_start then
        return nil
    end
    if spell_id == CB.AUTO_SHOT_ID or name == CB.auto_shot_name() then
        return nil
    end
    return name, spell_id, cast_start, cast_end
end

---@return DurationObject?, boolean?, string?
function CB.read_secret_cast()
    if st.family ~= "FOREVER" then
        return nil
    end
    local api = api_table()
    if api == nil or type(api.UnitCastingDuration) ~= "function" then
        return nil
    end
    local ok, dur_obj, is_channel, raw_name, raw_spell_id =
        pcall(api.UnitCastingDuration, "player")
    if not ok or dur_obj == nil then
        return nil
    end
    -- Auto Shot exclusion on readable values only: a secret id/name is never
    -- compared (and never formatted). The duration object itself is opaque
    -- and returned untouched for the SetTimerDuration sink.
    if type(raw_spell_id) == "number" and not is_secret_value(api, raw_spell_id)
        and raw_spell_id == CB.AUTO_SHOT_ID then
        return nil
    end
    if type(raw_name) == "string" and not is_secret_value(api, raw_name)
        and raw_name == CB.auto_shot_name() then
        return nil
    end
    return dur_obj, is_channel, raw_name
end

--=========================================================================================
-- Frame helpers
--=========================================================================================
---@param ST table
local function class_db_of(ST)
    if type(ST) ~= "table" then
        return nil
    end
    if type(ST.get_class_table) ~= "function" then
        return nil
    end
    local ok, db = pcall(ST.get_class_table, ST)
    if ok and type(db) == "table" then
        return db
    end
    return nil
end

---@param ST table
local function profile_db_of(ST)
    if type(ST) ~= "table" then
        return nil
    end
    if type(ST.get_profile_table) ~= "function" then
        return nil
    end
    local ok, db = pcall(ST.get_profile_table, ST)
    if ok and type(db) == "table" then
        return db
    end
    return nil
end

local function in_lockdown()
    return (type(InCombatLockdown) == "function" and InCombatLockdown() == true)
end

local function hide()
    local frame = CB.frame
    if frame ~= nil and frame:IsShown() then
        frame:Hide()
    end
    if frame ~= nil and frame.secret_bar ~= nil and frame.secret_bar:IsShown() then
        frame.secret_bar:Hide()
    end
    CB._cast_key = nil
    CB._cast_anchor = nil
    CB._text_tenth = nil
    CB._text_key = nil
    CB._fill_duration = nil
end

-- Point/strata: CENTER on UIParent at the profile offset (alert_group place()
-- shape). The point is re-made only when the offset changes and never under
-- combat lockdown; strata are set once at init and never here.
---@param ST table
function CB.place(ST)
    local frame = CB.frame
    if frame == nil then
        return false
    end
    if in_lockdown() then
        return true
    end
    local db = class_db_of(ST)
    local x = type(db) == "table" and tonumber(db.cast_bar_x) or CB.DEFAULT_X
    local y = type(db) == "table" and tonumber(db.cast_bar_y) or CB.DEFAULT_Y
    if x ~= x then x = CB.DEFAULT_X end
    if y ~= y then y = CB.DEFAULT_Y end
    local scale = 1
    if type(frame.GetScale) == "function" then
        local ok, value = pcall(frame.GetScale, frame)
        if ok and type(value) == "number" and value > 0 then
            scale = value
        end
    end
    x, y = x / scale, y / scale
    if CB._last_x == x and CB._last_y == y and CB._anchored == true then
        return true
    end
    CB._last_x, CB._last_y, CB._anchored = x, y, true
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    return true
end

-- Height-driven geometry, applied only on a real change: frame height, the
-- square icon, and the fill track (full width minus the icon slot + gap).
---@param db table
local function layout(db)
    local frame = CB.frame
    if frame == nil then
        return
    end
    local height = CB.height_for(db)
    if CB._layout_height == height then
        return
    end
    CB._layout_height = height
    frame:SetHeight(height)
    if frame.icon ~= nil and type(frame.icon.SetSize) == "function" then
        frame.icon:SetSize(height, height)
    end
    if frame.fill ~= nil and type(frame.fill.SetSize) == "function" then
        -- Re-anchor the fill whenever the height changes: its LEFT inset is
        -- height+2 (icon slot + gap). SetSize alone left the old inset in
        -- place, so the secret StatusBar mirrored to the fill (v2.3.0)
        -- inherited a stale, too-small inset and covered the spell icon.
        if type(frame.fill.ClearAllPoints) == "function"
            and type(frame.fill.SetPoint) == "function" then
            frame.fill:ClearAllPoints()
            frame.fill:SetPoint("LEFT", frame, "LEFT", height + 2, 0)
        end
        frame.fill:SetSize(CB.DEFAULT_WIDTH - height - 2, height)
    end
end

-- The lazy secret StatusBar (hunter ensure_secret_cast_bar shape): created
-- only on the first secret cast, so supported sessions that never go secret
-- never pay for it and the build-time frame census stays at two frames.
---@param frame table
---@return table
local function ensure_secret_bar(frame)
    if frame.secret_bar ~= nil then
        return frame.secret_bar
    end
    local sb = CreateFrame("StatusBar", nil, frame)
    -- v2.3.0: mirror the numeric fill rectangle (left inset = height + 2) instead
    -- of SetAllPoints(frame), which painted the secret fill over the spell icon.
    -- Anchoring to frame.fill follows layout()'s height changes automatically.
    sb:SetPoint("TOPLEFT", frame.fill, "TOPLEFT", 0, 0)
    sb:SetPoint("BOTTOMRIGHT", frame.fill, "BOTTOMRIGHT", 0, 0)
    sb:SetFrameLevel(frame:GetFrameLevel())
    sb:SetMinMaxValues(0, 1)
    sb:SetValue(0)
    sb:EnableMouse(false)
    if type(sb.SetStatusBarTexture) == "function" then
        sb:SetStatusBarTexture(CB.STATUS_BAR_TEXTURE)
    end
    sb.text = sb:CreateFontString(nil, "OVERLAY")
    if st.utils and type(st.utils.apply_font) == "function" then
        st.utils.apply_font(sb.text, nil, 12, "")
    end
    sb.text:SetPoint("CENTER", sb, "CENTER", 0, 0)
    sb.text:SetTextColor(CB.TEXT_COLOR[1], CB.TEXT_COLOR[2], CB.TEXT_COLOR[3], CB.TEXT_COLOR[4])
    if type(sb.text.SetShadowColor) == "function" then
        sb.text:SetShadowColor(0, 0, 0, 1)
    end
    if type(sb.text.SetShadowOffset) == "function" then
        sb.text:SetShadowOffset(1, -1)
    end
    sb:Hide()
    frame.secret_bar = sb
    return sb
end

---@param db table
local function apply_color(db)
    local color = CB.color_for(db)
    local key = color[1] .. "|" .. color[2] .. "|" .. color[3] .. "|" .. color[4]
    local frame = CB.frame
    -- Per-surface latches: the secret StatusBar is created lazily, after the
    -- fill's latch may already hold this colour, so one shared latch would
    -- leave the secret face uncoloured.
    if CB._color_key ~= key and frame ~= nil and frame.fill ~= nil
        and type(frame.fill.SetStatusBarColor) == "function" then
        CB._color_key = key
        frame.fill:SetStatusBarColor(color[1], color[2], color[3], color[4])
    end
    if CB._secret_color_key ~= key and frame ~= nil and frame.secret_bar ~= nil
        and type(frame.secret_bar.SetStatusBarColor) == "function" then
        CB._secret_color_key = key
        frame.secret_bar:SetStatusBarColor(color[1], color[2], color[3], color[4])
    end
end

--=========================================================================================
-- Paints
--=========================================================================================
---@param ST table
---@param db table
---@param now number
---@param name string
---@param spell_id number?
---@param cast_start number
---@param cast_end number
---@return boolean?
local function paint_numeric(ST, db, now, name, spell_id, cast_start, cast_end)
    if type(now) ~= "number" or type(cast_start) ~= "number" or type(cast_end) ~= "number" then
        return
    end
    local frame = CB.frame
    local duration = cast_end - cast_start
    -- Cast clock re-anchor (hunter_ui.lua :1181-1204): a cast is identified by
    -- (name, spell id, end stamp); on first sight the anchor is back-dated by
    -- the elapsed the two clocks agree on, or starts now when they do not.
    local cast_key = tostring(name) .. "|" .. tostring(spell_id) .. "|" .. tostring(cast_end)
    if CB._cast_key ~= cast_key then
        CB._cast_key = cast_key
        CB._text_tenth = nil
        CB._text_key = nil
        local stamped = now - cast_start
        if stamped > 0 and stamped <= duration then
            CB._cast_anchor = now - stamped
        else
            CB._cast_anchor = now
        end
    end
    local elapsed = now - (CB._cast_anchor or now)
    local fraction = CB.progress_fraction(elapsed, duration)
    if fraction == nil then
        fraction = 0
    end
    local remaining = duration - fraction * duration

    layout(db)
    apply_color(db)
    if frame.secret_bar ~= nil and frame.secret_bar:IsShown() then
        frame.secret_bar:Hide()
    end
    if CB._fill_duration ~= duration then
        CB._fill_duration = duration
        frame.fill:SetMinMaxValues(0, duration)
    end
    ---@type table?
    local enum = rawget(_G, "Enum")
    local sb_interpolation = enum and enum.StatusBarInterpolation
    local immediate = nil
    if type(sb_interpolation) == "table" then
        immediate = sb_interpolation.Immediate
    end
    frame.fill:SetValue(fraction * duration, immediate)
    if not frame.fill:IsShown() then
        frame.fill:Show()
    end
    -- Icon (lazy per spell id; a cold cache hides the slot, never a guess).
    local icon = spell_id ~= nil and CB.resolve_icon(spell_id, now) or nil
    if frame.icon ~= nil then
        if icon ~= nil then
            if CB._icon ~= icon then
                CB._icon = icon
                frame.icon:SetTexture(icon)
            end
            if not frame.icon:IsShown() then
                frame.icon:Show()
            end
        elseif frame.icon:IsShown() then
            CB._icon = nil
            frame.icon:Hide()
        end
    end
    -- Label: one SetText per tenth per spell identity (guarded plain values
    -- only - read_live_cast has already refused every secret field).
    local tenth = math.floor(remaining * 10 + 0.5)
    local text_key = spell_id or name
    if CB._text_tenth ~= tenth or CB._text_key ~= text_key then
        CB._text_tenth, CB._text_key = tenth, text_key
        frame.text:SetText(string.format("%s %.1f", name, remaining))
    end
    if not frame.text:IsShown() then
        frame.text:Show()
    end
    if not frame:IsShown() then
        frame:Show()
    end
    CB.last_state = { why = nil, mode = "numeric", class = CB.class_of(ST),
        name = name, spell_id = spell_id, duration = duration,
        remaining = remaining, fraction = fraction }
    return true
end

---@param ST table
---@param db table
---@param dur_obj table
---@param raw_name string?
---@return boolean?
local function paint_secret(ST, db, dur_obj, raw_name)
    local frame = CB.frame
    layout(db)
    local sb = ensure_secret_bar(frame)
    if type(sb.SetTimerDuration) ~= "function" then
        hide()
        CB.last_state = { why = "secret-no-sink", class = CB.class_of(ST) }
        return false
    end
    if dur_obj == nil then
        hide()
        CB.last_state = { why = "secret-no-duration", class = CB.class_of(ST) }
        return false
    end
    apply_color(db)
    if frame.fill:IsShown() then
        frame.fill:Hide()
    end
    if frame.icon ~= nil and frame.icon:IsShown() then
        frame.icon:Hide()
    end
    if frame.text:IsShown() then
        frame.text:Hide()
    end
    CB._cast_key = nil
    CB._cast_anchor = nil
    CB._text_tenth = nil
    CB._text_key = nil
    CB._fill_duration = nil
    CB._icon = nil
    -- The duration object goes to the sink UNTOUCHED (secret discipline):
    -- no arithmetic, no comparison on it anywhere in this module.
    local ok_dur = pcall(sb.SetTimerDuration, sb, dur_obj)
    if not ok_dur then
        -- Study P2: the sink may reject a tainted feed. Fail closed (hidden),
        -- never a throw surface; the driver tick survives untouched.
        hide()
        CB.last_state = { why = "secret-sink-threw", class = CB.class_of(ST) }
        return false
    end
    -- Name face: a secret string is never fed to the font sink (mirrors
    -- read_secret_cast's readable-only compare). A SetText rejection also
    -- hides the text: either way a previous cast's name can never stay
    -- painted on this face.
    if type(raw_name) == "string" and not is_secret_value(api_table(), raw_name) then
        local ok_text = pcall(sb.text.SetText, sb.text, raw_name)
        if ok_text then
            if not sb.text:IsShown() then
                sb.text:Show()
            end
        elseif sb.text:IsShown() then
            sb.text:Hide()
        end
    elseif sb.text:IsShown() then
        sb.text:Hide()
    end
    if not sb:IsShown() then
        sb:Show()
    end
    if not frame:IsShown() then
        frame:Show()
    end
    CB.last_state = { why = nil, mode = "secret", class = CB.class_of(ST) }
    return true
end

--=========================================================================================
-- The tick
--=========================================================================================
---@param ST table
function CB.update(ST)
    if CB.frame == nil or type(ST) ~= "table" then
        return nil
    end
    local class = CB.class_of(ST)
    CB.class = class
    if class == nil or CB.SUPPORTED[class] ~= true then
        hide()
        CB.last_state = { why = "unsupported", class = class }
        return nil
    end
    local db = class_db_of(ST)
    if not CB.enabled_for(db, profile_db_of(ST)) then
        hide()
        CB.last_state = { why = "off", class = class }
        return nil
    end
    ---@cast db table
    local now = now_time()
    if now == nil then
        hide()
        CB.last_state = { why = "no-clock", class = class }
        return nil
    end
    CB.place(ST)
    local name, spell_id, cast_start, cast_end = CB.read_live_cast()
    if name ~= nil then
        paint_numeric(ST, db, now, name, spell_id, cast_start, cast_end)
        return CB.last_state
    end
    local dur_obj, _, raw_name = CB.read_secret_cast()
    if dur_obj ~= nil then
        if paint_secret(ST, db, dur_obj, raw_name) then
            return CB.last_state
        end
        return CB.last_state
    end
    hide()
    CB.last_state = { why = "no-cast", class = class }
    return nil
end

---@param ST table
function CB.guarded_update(ST)
    if type(ST) ~= "table" then
        return nil
    end
    -- Driver stamp (diag expansion P1 residual 3): diag's drv line reads
    -- CB.last_tick_at; stamped on every guarded attempt, success or throw.
    local stamp = now_time()
    if type(stamp) == "number" then
        CB.last_tick_at = stamp
    end
    local ok, state
    if type(st.guard) == "table" and type(st.guard.run) == "function" then
        ok, state = st.guard.run(ST, "cast_bar:update", CB.update, ST)
    else
        ok, state = pcall(CB.update, ST)
    end
    if ok then
        return state
    end
    return nil
end

-- Options call this after an appearance change so height/colour repaint now
-- rather than at the next driver tick.
---@param ST table
function CB.refresh(ST)
    if CB.frame == nil then
        return false
    end
    CB._color_key = nil
    CB._secret_color_key = nil
    CB._layout_height = nil
    CB._text_tenth = nil
    CB._text_key = nil
    CB.guarded_update(ST)
    return true
end

--=========================================================================================
-- Driver: cast-lifecycle events + the 0.05 s poll backstop
--=========================================================================================
local CAST_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED",
}
local CHANNEL_EVENTS = {
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}

---@param frame table
---@param ST table
function CB.register_events(frame, ST)
    ---@param event string
    ---@param optional boolean
    local function register_one(event, optional)
        if optional and type(C_EventUtils) == "table"
            and type(C_EventUtils.IsEventValid) == "function" then
            local ok, answer = pcall(C_EventUtils.IsEventValid, event)
            if not ok or answer ~= true then
                return
            end
        end
        frame:RegisterEvent(event)
    end
    for i = 1, #CAST_EVENTS do
        register_one(CAST_EVENTS[i], false)
    end
    for i = 1, #CHANNEL_EVENTS do
        register_one(CHANNEL_EVENTS[i], true)
    end
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    frame:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_ENTERING_WORLD" then
            if CB.ready ~= true then
                CB.init(ST)
                return
            end
            CB.place(ST)
            CB.guarded_update(ST)
            return
        end
        -- Cast-lifecycle payloads carry the unit token in argument 2.
        if unit ~= "player" then
            return
        end
        CB.poll_elapsed = 0
        CB.guarded_update(ST)
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        CB.poll_elapsed = (CB.poll_elapsed or 0) + (elapsed or 0)
        if CB.poll_elapsed < CB.POLL_INTERVAL then
            return
        end
        CB.poll_elapsed = 0
        CB.guarded_update(ST)
    end)
end

--=========================================================================================
-- Build + init
--=========================================================================================
-- Design-mode descriptor (designmode.lua DM.register_element seam, alert
-- shape): drag writes cast_bar_x/_y through place(); reset restores the
-- shipped offset. Registration is guarded: a client without the seam simply
-- keeps the shipped offset.
---@param ST table
local function register_design_element(ST)
    if type(st.designmode) ~= "table"
        or type(st.designmode.register_element) ~= "function" then
        return
    end
    st.designmode.register_element({
        key = "cast_bar",
        title = "Cast Bar",
        get_frame = function()
            return CB.frame
        end,
        ---@param x number
        ---@param y number
        save = function(x, y)
            local db = class_db_of(ST)
            if type(db) == "table" then
                db.cast_bar_x = math.floor((tonumber(x) or CB.DEFAULT_X) + 0.5)
                db.cast_bar_y = math.floor((tonumber(y) or CB.DEFAULT_Y) + 0.5)
            end
            CB.place(ST)
        end,
        reset = function()
            local db = class_db_of(ST)
            if type(db) == "table" then
                db.cast_bar_x = CB.DEFAULT_X
                db.cast_bar_y = CB.DEFAULT_Y
            end
            CB.place(ST)
        end,
        enable_path = "cast_bar_enabled",
        card = { "cast_bar_enabled" },
        settings = { page = "class" },
    })
end

-- Build the bar and its never-hidden driver once. Refuses (creating NOTHING)
-- for an unsupported class - hunter/warrior/rogue in particular - and without
-- CreateFrame/UIParent. Idempotent: a second call is a true no-op.
---@param ST table
function CB.init(ST)
    if CB.ready == true then
        return true
    end
    if type(ST) ~= "table" then
        return false
    end
    CB.class = CB.class_of(ST)
    if not CB.supported_class(ST) then
        return false
    end
    if type(CreateFrame) ~= "function" or UIParent == nil then
        CB.inert = true
        return false
    end
    local db = class_db_of(ST)
    local height = CB.height_for(db)
    local frame = CreateFrame("Frame", addon_name .. "CastBar", UIParent)
    frame:SetSize(CB.DEFAULT_WIDTH, height)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints(frame)
    frame.bg:SetColorTexture(CB.BG_COLOR[1], CB.BG_COLOR[2], CB.BG_COLOR[3], CB.BG_COLOR[4])
    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetPoint("LEFT", frame, "LEFT", 0, 0)
    frame.icon:SetSize(height, height)
    frame.icon:Hide()
    frame.fill = CreateFrame("StatusBar", addon_name .. "CastBarFill", frame)
    frame.fill:SetPoint("LEFT", frame, "LEFT", height + 2, 0)
    frame.fill:SetSize(CB.DEFAULT_WIDTH - height - 2, height)
    frame.fill:SetStatusBarTexture(CB.STATUS_BAR_TEXTURE)
    local color = CB.color_for(db)
    frame.fill:SetStatusBarColor(color[1], color[2], color[3], color[4])
    CB._color_key = color[1] .. "|" .. color[2] .. "|" .. color[3] .. "|" .. color[4]
    frame.fill:SetMinMaxValues(0, 1)
    frame.fill:SetValue(0)
    frame.fill:EnableMouse(false)
    frame.fill:Hide()
    frame.text = frame.fill:CreateFontString(nil, "OVERLAY")
    if st.utils and type(st.utils.apply_font) == "function" then
        st.utils.apply_font(frame.text, nil, 12, "")
    end
    frame.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    frame.text:SetJustifyH("CENTER")
    frame.text:SetTextColor(CB.TEXT_COLOR[1], CB.TEXT_COLOR[2], CB.TEXT_COLOR[3], CB.TEXT_COLOR[4])
    if type(frame.text.SetShadowColor) == "function" then
        frame.text:SetShadowColor(0, 0, 0, 1)
    end
    if type(frame.text.SetShadowOffset) == "function" then
        frame.text:SetShadowOffset(1, -1)
    end
    frame:Hide()
    CB.frame = frame
    CB._layout_height = height

    -- A SEPARATE never-hidden driver: OnUpdate does not run on a hidden frame,
    -- and the tick that must hide a finished cast cannot live on the bar.
    local driver = CreateFrame("Frame", addon_name .. "CastBarDriver", UIParent)
    CB.driver = driver
    CB.register_events(driver, ST)
    CB.ready = true
    register_design_element(ST)
    CB.place(ST)
    CB.guarded_update(ST)
    return true
end
