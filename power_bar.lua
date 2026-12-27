--=========================================================================================
-- Power bar: the player's primary resource, under the bottom-most melee swing bar.
--
-- WHAT IT IS: a thin horizontal bar showing the CURRENT primary power (mana, rage,
-- energy, focus, runic power, ...) with the numeric value centred. Operator request
-- 2026-10-27: "can we implement a power bar, for mana for hunter, also check and make
-- sure warrior have rage bar, rogue energy, etc. That should be underneath the mh/oh
-- bar depending on if its being used" and "power bar should be like 14-15".
--
-- WHY IT IS GENERIC: the type comes from UnitPowerType("player") and the values from
-- st.api.GetPlayerPower (compat.lua). No class switch and no id table, so the same code
-- paints mana for hunter/paladin/shaman, rage for warrior/bear, energy for rogue/cat and
-- focus wherever that is the primary power. Druid forms repaint through
-- UNIT_DISPLAYPOWER / UPDATE_SHAPESHIFT_FORM; nothing caches the type.
--
-- WHY THE FILL IS A REAL StatusBar (WoW Forever / Mainline-code secret fix): on the
-- Mainline clients UnitPower/UnitPowerMax are SecretWhenUnitPowerRestricted /
-- SecretWhenUnitPowerMaxRestricted (origin/forever
-- Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:2732-2747, :2801-2824), so a
-- restricted combat read is an opaque value that raises on comparison/arithmetic. The old
-- fill was a plain texture whose width this module computed with Lua arithmetic, and
-- compat's nil-on-secret wrappers turned the read into nil, so the bar hid (the operator's
-- "being blocked becuz its secret"). A StatusBar may RECEIVE a restricted value:
-- SetMinMaxValues (SimpleStatusBarAPIDocumentation.lua:229-236) and SetValue (:354-361)
-- are SecretArguments = "AllowedWhenTainted" with SecretArgumentsAddAspect =
-- { Enum.SecretAspect.BarValue }, and Blizzard's own mana bar feeds the raw UnitPower /
-- UnitPowerMax straight into them without arithmetic
-- (Blizzard_UnitFrame/Mainline/UnitFrame.lua:948-970, origin/forever). So the fill is
-- CreateFrame("StatusBar", ...) and the raw pair goes to SetMinMaxValues/SetValue; while
-- the read is restricted nothing compares, divides or formats it - the value text passes
-- the same raw number straight to FontString:SetText (AllowedWhenTainted, Text aspect:
-- Blizzard's own unit frames do statusText:SetText(UnitHealth(unit))), or hides with the
-- text option, and the bar is still painted. On classic clients there are no secret
-- values, so the same path is a plain render.
--
-- PLACEMENT: in the slot directly below the bottom-most melee ROW - the offhand row
-- when the class uses an offhand, else the mainhand row, else the ranged row as a
-- fallback when both melee rows are disabled (e.g. a ranged-only Hunter). The owning ROW
-- is picked from the hand being ENABLED, never from whether its bar is on screen: the
-- melee/ranged bars are activity-driven and hide while idle, and the power bar must not
-- vanish or hop between hands every time they do.
-- The bar mounts on that hand's ANCHOR frame - bars.lua's position carrier, which
-- hide_bar() never hides (it hides the bar frame and the hiding proxy) - with a RELATIVE
-- TOPLEFT/BOTTOMLEFT point, so it is visible in and out of combat and follows a drag, a
-- resize or the hunter melee stack automatically (2026-11-18 operator request: "power bar
-- visible in AND out of combat"). Width equals the owning row's width; height defaults to
-- 15 px (operator range 10-30; was 14 until 2.2.8). The bar hides only when the class has no enabled melee
-- row, the module/option is off, or the power read is unknown (no API/type/value). A
-- restricted read is NOT unknown: it is painted raw, never a guess.
--
-- DEFAULT: ON. The operator request is the explicit gate for a default-visible
-- change; an explicit false hides it (class table key power_bar_enabled), and the
-- profile/class master switches also gate it.
--
-- COST SEGMENT (v2.2.8, bench/audit228_castcost_2026-12-13.md): a reverse-fill
-- StatusBar overlay shows the part of the CURRENT fill the casting (or queued)
-- spell will consume - Blizzard PRD's ManaCostPredictionBar geometry
-- (SetupPowerBar anchors TOPRIGHT/BOTTOMRIGHT to the fill texture's right edge,
-- track width), so the widget paints [current - cost, current] with NO Lua
-- arithmetic on any value. The cost is the type-matched api.GetSpellPowerCost
-- entry's full `cost`, handed RAW to SetMinMaxValues/SetValue; every
-- possibly-secret field sits behind is_secret fail-closed guards (secret type,
-- aura fields or cast id => that entry / the whole segment hides, never a guess,
-- never a throw). Percent-cost spells (plain cost 0, costPercent > 0) paint
-- MinMax(0,100)/Value(costPercent). Toggle power_bar_costseg_enabled ships
-- ON (preset true, dashboard + options toggles); the gate is == true, so an
-- unfilled/absent key reads OFF until AceDB fills the shipped default. The
-- in-client geometry probe (P-geo) is still UNCONFIRMED pending the Forever
-- sea trial -- the segment face is fail-closed until then only in the sense
-- that unreadable costs hide it, never that the toggle defaults off.
-- Triggers, cast first: the player UNIT_SPELLCAST_START/CHANNEL_START spellID
-- latch, the api.UnitCastingSpell poll backstop, then the shared
-- st.power_bar_preview latch the warrior/druid queued hooks publish (phase
-- ii-a: Heroic Strike/Cleave, Maul). The segment hangs off the bar itself: it
-- paints only when the power bar paints, and its toggle hides the segment only.
--
-- EVENTS: UNIT_POWER_FREQUENT / UNIT_POWER_UPDATE / UNIT_DISPLAYPOWER /
-- UPDATE_SHAPESHIFT_FORM / PLAYER_ENTERING_WORLD / PLAYER_EQUIPMENT_CHANGED. The
-- 0.25 s driver is the layout/failsafe paint (it also picks up a hand being enabled/
-- disabled between power events; visibility no longer depends on a melee bar's own
-- show state). Every read goes through st.api (compat.lua):
-- GetPlayerPower returns the raw values + the restricted flag, and only a genuinely
-- unknown read degrades to nil (then the bar hides).
--
-- CROSS-CLIENT: UnitPower / UnitPowerMax / UnitPowerType are documented on
-- classic_era, classic_anniversary, classic_titan, origin/forever and live (see
-- compat.lua's wrappers); the six events are documented on all five branches. No
-- protected call, no taint risk: the frame is insecure and only SetPoint/SetSize/
-- SetHeight/SetFrameLevel on the container plus the StatusBar widget methods
-- (SetStatusBarTexture/SetMinMaxValues/SetValue/SetStatusBarColor) are used.
--
-- DIAGNOSTICS: every refresh resolves through pb.resolve (read-only) and stores the
-- result in pb.last_state - why the bar hides this tick (or nil when painted), the
-- owning hand, the power reading, the fraction (readable reads only) and the restricted
-- flag. The verbose /st diag power line reads that receipt instead of re-deriving the
-- decision, so the report and the bar cannot disagree. Nothing on that path writes a
-- frame or a profile key.
--=========================================================================================
local addon_name, st = ...

st.power_bar = st.power_bar or {}
local pb = st.power_bar

pb.DEFAULT_HEIGHT = 15 -- mirrors the shipped preset default (ST.class_defaults.power_bar_height, config_presets.lua); tests/power_bar_state.lua pins the two equal
-- Width default: the swing bars' own default (ST.bar_defaults.bar_width = 275). The
-- rendered width still follows the owning row's anchor on every layout pass; this is the
-- creation/fallback width so a fresh or unreadable anchor can never flash a narrower
-- face than the bars (operator request 2026-11-18: "same size default as rest of the bars").
pb.DEFAULT_WIDTH = 275
pb.MIN_HEIGHT = 10
pb.MAX_HEIGHT = 30
pb.GAP = 2
pb.BAR_PADDING = 1
pb.PAINT_INTERVAL = 0.25
pb.QUARANTINE_ROWS = 25
-- Driver-quarantine recovery (mirror weave_range.lua B-6): the quarantine is
-- RECOVERABLE - the driver stays armed, skips the body for a backoff window
-- (10 s doubling to 60 s), keeps the last paint, and retries. The old shape
-- removed the OnUpdate and hid the bar for the rest of the session.
pb.RECOVERY_SECONDS = 10
pb.RECOVERY_MAX_SECONDS = 60
-- Diag-readable driver health (observe-only; read by diag.lua's pbq/drv lines):
-- last_tick_at is stamped by pb.poll on the api.get_time() axis at every driver
-- attempt, so a frozen driver shows a GROWING age instead of looking merely
-- quiet; quarantined mirrors the threshold latch below (set at QUARANTINE_ROWS,
-- cleared when the backoff window closes and a poll succeeds). failures /
-- last_error keep their diag semantics (consecutive-throw streak + last text).
pb.last_tick_at = nil
pb.quarantined = false
pb.quarantine_until = nil
pb.quarantine_streak = 0

-- The flat white texture the StatusBar track tints with the power colour (the old fill
-- was a flat-coloured texture). LibSharedMedia lists it as the "Solid" statusbar texture
-- on every client family, so it is the client-canonical flat asset.
pb.STATUS_BAR_TEXTURE = "Interface\\Buttons\\WHITE8X8"

-- PowerType constants (Enum.PowerType values; the raw numbers are the stable API,
-- Enum is not present on every classic client).
pb.POWER_MANA = 0
pb.POWER_RAGE = 1
pb.POWER_FOCUS = 2
pb.POWER_ENERGY = 3
pb.POWER_RUNIC_POWER = 6

-- 0-1 texture colours. Mana blue, rage red, energy yellow, focus orange; the rest
-- get the neutral grey (never a class guess).
pb.COLOR_MANA = { 0.10, 0.40, 1.00, 0.90 }
pb.COLOR_RAGE = { 0.90, 0.10, 0.10, 0.90 }
pb.COLOR_FOCUS = { 1.00, 0.50, 0.20, 0.90 }
pb.COLOR_ENERGY = { 1.00, 0.85, 0.10, 0.90 }
pb.COLOR_RUNIC = { 0.20, 0.80, 1.00, 0.90 }
pb.COLOR_OTHER = { 0.60, 0.60, 0.60, 0.90 }
pb.BG_COLOR = { 0.0, 0.0, 0.0, 1.0 }
pb.TEXT_COLOR = { 1.0, 1.0, 1.0, 1.0 }
-- Cost-segment colours: the affordability warning (dark red, shown when
-- api.IsSpellUsable reports insufficientPower) - the ghost "about to be
-- consumed" tint is a lightened variant of the power colour, computed and
-- cached per power type in pb.costseg_color_for below.
pb.COSTSEG_WARN_COLOR = { 0.50, 0.08, 0.08, 0.95 }

--=========================================================================================
-- Pure helpers (WoW-free; unit-tested by tests/power_bar_state.lua)
--=========================================================================================

-- Fill fraction in [0, 1], or nil when either value is not a usable number or the
-- maximum is not positive (unknown is not "empty").
---@param value number?
---@param max_value number?
---@return number?
function pb.fraction(value, max_value)
    local current = tonumber(value)
    local maximum = tonumber(max_value)
    if current == nil or maximum == nil or maximum <= 0 then
        return nil
    end
    if current <= 0 then
        return 0
    end
    if current >= maximum then
        return 1
    end
    return current / maximum
end

---@param power_type number?
---@return number[]
function pb.color_for(power_type)
    if power_type == pb.POWER_MANA then return pb.COLOR_MANA end
    if power_type == pb.POWER_RAGE then return pb.COLOR_RAGE end
    if power_type == pb.POWER_FOCUS then return pb.COLOR_FOCUS end
    if power_type == pb.POWER_ENERGY then return pb.COLOR_ENERGY end
    if power_type == pb.POWER_RUNIC_POWER then return pb.COLOR_RUNIC end
    return pb.COLOR_OTHER
end

-- Whole-number label: power is reported as an integer, but a float reading is
-- rounded rather than truncated (the same rule the swing bar texts use).
---@param value number?
---@return string?
function pb.format_value(value)
    local number = tonumber(value)
    if number == nil then
        return nil
    end
    if number < 0 then
        number = 0
    end
    return tostring(math.floor(number + 0.5))
end

-- Nil-safe enable rule: only an explicit false turns the bar off; the profile and
-- class master switches also gate it. A sandbox without either table is off.
---@param class_db table?
---@param profile_db table?
---@return boolean
function pb.enabled_for(class_db, profile_db)
    if type(class_db) ~= "table" then
        return false
    end
    if class_db.class_enabled == false then
        return false
    end
    if profile_db ~= nil and profile_db.enabled == false then
        return false
    end
    return class_db.power_bar_enabled ~= false
end

-- Which bar row owns the bar: the offhand when the class uses one (the bottom-most
-- melee row), else the mainhand, else the ranged row when both melee rows are disabled.
-- nil when none is available - the caller hides.
---@param mainhand_available boolean
---@param offhand_available boolean
---@param ranged_available boolean
---@return string?
function pb.anchor_choice(mainhand_available, offhand_available, ranged_available)
    if offhand_available == true then
        return "offhand"
    end
    if mainhand_available == true then
        return "mainhand"
    end
    if ranged_available == true then
        return "ranged"
    end
    return nil
end

-- Clamp the configured height into the shipped range; a nil/garbage value reads the
-- shipped default height (pb.DEFAULT_HEIGHT).
---@param class_db table?
---@return number
function pb.height_for(class_db)
    local height = class_db and tonumber(class_db.power_bar_height)
    if height == nil then
        height = pb.DEFAULT_HEIGHT
    end
    if height < pb.MIN_HEIGHT then
        height = pb.MIN_HEIGHT
    elseif height > pb.MAX_HEIGHT then
        height = pb.MAX_HEIGHT
    end
    return height
end

-- Size of the StatusBar track inside the bar frame: the old hand-painted fill's 1 px
-- inset on every side, clamped so a tiny configured height still yields a paintable
-- track. Keeping the inset means the fraction the StatusBar paints is
-- fraction * (width - 2 * BAR_PADDING) - exactly the pixel width the old SetWidth path
-- computed - so the visible geometry does not change with the secret-safe widget.
---@param width number
---@param height number
function pb.fill_dimensions(width, height)
    local track_width = tonumber(width) or pb.DEFAULT_WIDTH
    local track_height = tonumber(height) or pb.DEFAULT_HEIGHT
    track_width = track_width - (pb.BAR_PADDING * 2)
    track_height = track_height - (pb.BAR_PADDING * 2)
    if track_width < 1 then
        track_width = 1
    end
    if track_height < 1 then
        track_height = 1
    end
    return track_width, track_height
end

-- Cost-segment toggle: only an explicit true shows (== true gate; an
-- unfilled profile reads OFF until AceDB fills the shipped true). Shipped ON
-- via config_presets.lua with dashboard + options toggles; the reverse-fill
-- geometry remains UNCONFIRMED in-client until the P-geo probe passes on
-- Forever (bench/audit228_castcost §7 phase i).
---@param class_db table?
---@return boolean
function pb.costseg_enabled_for(class_db)
    return type(class_db) == "table" and class_db.power_bar_costseg_enabled == true
end

-- Segment colour for one power type: the warning colour when the spell is
-- unaffordable, otherwise a ghost tint (the power colour lightened halfway to
-- white, cached per type so the paint latch can compare table identity).
-- Arithmetic here touches only the module's own plain colour constants.
---@param power_type number
---@param insufficient boolean?
---@return number[]
function pb.costseg_color_for(power_type, insufficient)
    if insufficient == true then
        return pb.COSTSEG_WARN_COLOR
    end
    pb._costseg_ghost_colors = pb._costseg_ghost_colors or {}
    local cached = pb._costseg_ghost_colors[power_type]
    if cached ~= nil then
        return cached
    end
    local base = pb.color_for(power_type)
    local ghost = {
        base[1] + (1 - base[1]) * 0.5,
        base[2] + (1 - base[2]) * 0.5,
        base[3] + (1 - base[3]) * 0.5,
        base[4],
    }
    pb._costseg_ghost_colors[power_type] = ghost
    return ghost
end

-- Pick the segment's cost entry from one api.GetSpellPowerCost result: the
-- first entry whose `type` matches the bar's primary power type and whose
-- aura precondition holds (WeakAuras' type-match shape, audit §1.3/§5.3).
-- Returns { mode = "flat", cost = <RAW full cost> } (full `cost`, not
-- `minCost`), { mode = "percent", cost = <costPercent> } for a provably
-- plain-zero flat cost with a positive plain percent, or nil (hide).
-- SECRET DISCIPLINE: `secret_fn` is consulted BEFORE any comparison on
-- type/requiredAuraID/hasRequiredAura/cost/costPercent; a secret guard skips
-- the entry (fail-closed). The returned flat cost is the entry's value
-- untouched - the caller hands it raw to the StatusBar sink, never compares,
-- divides or formats it. A type match with no numeric (or secret-opaque) cost
-- hides rather than falling through to a later entry: one spell, one primary
-- cost.
---@param costs table
---@param power_type number?
---@param secret_fn fun(value: table|string|number|boolean|nil): boolean
---@return table?
function pb.select_cost_entry(costs, power_type, secret_fn)
    if type(costs) ~= "table" then
        return nil
    end
    ---@param value number
    local function secret(value)
        if type(secret_fn) == "function" then
            return secret_fn(value) == true
        end
        return false
    end
    for i = 1, #costs do
        local info = costs[i]
        if type(info) == "table" then
            local skip = false
            if secret(info.type) then
                skip = true
            elseif info.type ~= power_type then
                skip = true
            end
            if not skip and (secret(info.requiredAuraID) or secret(info.hasRequiredAura)) then
                skip = true
            end
            if not skip and info.requiredAuraID ~= nil and info.hasRequiredAura == false then
                skip = true
            end
            if not skip then
                local cost = info.cost
                local pct = info.costPercent
                if not secret(cost) and type(cost) == "number" and cost == 0
                    and not secret(pct) and type(pct) == "number" and pct > 0 then
                    return { mode = "percent", cost = pct }
                end
                if type(cost) == "number" or secret(cost) then
                    return { mode = "flat", cost = cost }
                end
                return nil
            end
        end
    end
    return nil
end

--=========================================================================================
-- Frame driver
--=========================================================================================

-- The hand's ANCHOR frame when the hand is ENABLED (built, bar on, weapon present); nil
-- otherwise. The anchor is the hand's position carrier: bars.lua moves/resizes it and
-- hide_bar() never hides it (only the bar frame and the hiding proxy), so it answers the
-- layout even while the bar itself is idle/hidden. Visibility is deliberately not part of
-- this test: the offhand row owns the bottom slot for as long as the class can use an
-- offhand, so an idle (hidden) offhand keeps the power bar where the offhand appears
-- instead of letting the bar hop between the hands every time the offhand idles out.
---@param ST table
---@param hand string
---@return table?
local function usable_hand_frame(ST, hand)
    local state = ST and ST[hand]
    local anchor = state and state.anchor_frame
    if anchor == nil then
        return nil
    end
    if ST ~= nil and type(ST.bar_is_enabled) == "function" and ST:bar_is_enabled(hand) ~= true then
        return nil
    end
    return anchor
end

---@param ST table
---@return table?, string?
local function choose_anchor(ST)
    -- Resolve each hand's enabled row ONCE per poll (the bar_is_enabled reads are
    -- the only cost; no screen-rect or visibility query).
    local mainhand_row = usable_hand_frame(ST, "mainhand")
    local offhand_row = usable_hand_frame(ST, "offhand")
    local ranged_row = (mainhand_row == nil and offhand_row == nil) and usable_hand_frame(ST, "ranged") or nil
    -- The slot directly below the bottom-most melee bar ROW belongs to the power bar
    -- (operator order 2026-10-28: "ranged bar shouldnt be below mh/oh bar because thats
    -- where power bar should be"). The offhand row owns it when the class uses an
    -- offhand (whether or not that hand is on screen at this instant), else the
    -- mainhand row, else the ranged row when both melee rows are disabled.
    local choice = pb.anchor_choice(mainhand_row ~= nil, offhand_row ~= nil, ranged_row ~= nil)
    if choice == "offhand" then
        return offhand_row, "offhand"
    end
    if choice == "mainhand" then
        return mainhand_row, "mainhand"
    end
    if choice == "ranged" then
        return ranged_row, "ranged"
    end
    return nil, nil
end

-- Fail-closed secret probe for every value the cost segment touches: compat's
-- api.is_secret already refuses-to-answer => secret; a missing probe (classic
-- clients, sandboxes) is the documented no-secret no-op. type()/== nil only.
---@param value table|string|number|boolean|nil
local function is_secret_value(value)
    local api = st.api ---@type STApi
    if type(api) == "table" and type(api.is_secret) == "function" then
        local ok, answer = pcall(api.is_secret, value)
        if not ok then
            return true
        end
        return answer == true
    end
    return false
end

local function hide_costseg()
    local frame = pb.frame
    if frame ~= nil and frame.costseg ~= nil and frame.costseg:IsShown() then
        frame.costseg:Hide()
    end
end

local function hide()
    local frame = pb.frame
    if frame ~= nil and frame:IsShown() then
        frame:Hide()
    end
    hide_costseg()
    pb.last_anchor = nil
    pb.last_width = nil
    pb.last_height = nil
    pb.last_fill_width = nil
    pb.last_fill_height = nil
    pb.last_value = nil
    pb.last_max_value = nil
    pb.last_text = nil
    pb.last_color = nil
    pb.last_costseg_color = nil
end

-- Layout only when an input changed: width follows the owning row's anchor, height the
-- option, and the point is the anchor's bottom-left. The point is RELATIVE, so a drag, a
-- resize or the hunter melee stack follows with no re-point (the owning frame is the
-- same frame; its rect change is already reflected by the client). Strata/level are
-- changed out of combat (a non-secure frame, but the profile pass owns those fields).
---@param ST table
---@param anchor table
local function layout(ST, anchor)
    local frame = pb.frame
    if type(ST) ~= "table" then
        return
    end
    local class_db = type(ST.get_class_table) == "function" and ST:get_class_table() or nil
    local profile_db = type(ST.get_profile_table) == "function" and ST:get_profile_table() or nil
    local width_raw = type(anchor.GetWidth) == "function" and anchor:GetWidth() or nil
    -- Secret-safety (WoW Forever): type() is safe on a secret, the <= comparison is not.
    -- A restricted geometry read degrades to the bars' default width instead of throwing
    -- the whole power-bar tick (and eventually quarantining it).
    local width_is_secret = type(st.api) == "table"
        and type(st.api.is_secret) == "function" and st.api.is_secret(width_raw)
    local width = pb.DEFAULT_WIDTH
    if type(width_raw) == "number" and not width_is_secret and width_raw > 0 then
        width = width_raw
    end
    local height = pb.height_for(class_db)
    if pb.last_width ~= width then
        pb.last_width = width
        frame:SetWidth(width)
    end
    if pb.last_height ~= height then
        pb.last_height = height
        frame:SetHeight(height)
    end
    -- The StatusBar track keeps the old fill's 1 px inset, so the widget paints exactly
    -- the pixel width the previous SetWidth path computed. Resizing the track does not
    -- touch the value: the bar repaints itself.
    local fill_width, fill_height = pb.fill_dimensions(width, height)
    if pb.last_fill_width ~= fill_width or pb.last_fill_height ~= fill_height then
        pb.last_fill_width, pb.last_fill_height = fill_width, fill_height
        if frame.fill and type(frame.fill.SetSize) == "function" then
            frame.fill:SetSize(fill_width, fill_height)
        end
        -- The cost segment shares the track size: its right edge stays pinned to
        -- the fill texture's right edge, so only the width follows a resize.
        if frame.costseg and type(frame.costseg.SetSize) == "function" then
            frame.costseg:SetSize(fill_width, fill_height)
        end
    end
    if pb.last_anchor ~= anchor then
        pb.last_anchor = anchor
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -pb.GAP)
    end
    local in_combat = type(InCombatLockdown) == "function" and InCombatLockdown()
    if not in_combat then
        local strata = profile_db and profile_db.frame_strata or "MEDIUM"
        if type(strata) == "string" and (pb.last_strata ~= strata)
            and type(frame.SetFrameStrata) == "function" then
            pb.last_strata = strata
            frame:SetFrameStrata(strata)
        end
        local level = nil
        if type(anchor.GetFrameLevel) == "function" then
            local raw_level = anchor:GetFrameLevel()
            local base_level = raw_level or 0
            level = base_level + 1
        end
        if type(level) == "number" and pb.last_level ~= level
            and type(frame.SetFrameLevel) == "function" then
            pb.last_level = level
            frame:SetFrameLevel(level)
        end
    end
end

-- Paint the cost segment for one resolved state. Flat mode repeats the raw
-- pass-through EVERY paint (the values may be opaque, so there is nothing safe
-- to latch-compare - the same discipline as the restricted fill above):
-- SetMinMaxValues(0, state.max_value) + SetValue(raw cost). Percent mode never
-- touches the max at all. Affordability comes ONLY from the api.IsSpellUsable
-- insufficientPower bool (compat degrades a secret answer to nil = default
-- ghost tint); current power is never read here. Any missing piece hides the
-- segment and leaves the base bar untouched.
---@param state table
local function paint_costseg(state)
    local frame = pb.frame
    if frame == nil or frame.costseg == nil then
        return
    end
    if not pb.costseg_enabled_for(state.class_db) then
        hide_costseg()
        return
    end
    local query = state.cost_query
    if query == nil then
        hide_costseg()
        return
    end
    local api = st.api ---@type STApi
    if type(api) ~= "table" or type(api.GetSpellPowerCost) ~= "function" then
        hide_costseg()
        return
    end
    local ok, costs = pcall(api.GetSpellPowerCost, query)
    if not ok or type(costs) ~= "table" then
        hide_costseg()
        return
    end
    local selected = pb.select_cost_entry(costs, state.power_type, is_secret_value)
    if selected == nil then
        hide_costseg()
        return
    end
    local insufficient = nil
    local usable = nil
    if type(api.IsSpellUsable) == "function" then
        local usable_ok, usable_answer, insufficient_power = pcall(api.IsSpellUsable, query)
        if usable_ok then
            usable = usable_answer
            insufficient = insufficient_power
        end
    end
    state.costseg_mode = selected.mode
    state.costseg_usable = usable
    state.costseg_insufficient = insufficient
    local color = pb.costseg_color_for(state.power_type, insufficient == true)
    if pb.last_costseg_color ~= color then
        pb.last_costseg_color = color
        frame.costseg:SetStatusBarColor(color[1], color[2], color[3], color[4])
    end
    -- SetValue's interpolation argument is the Enum.StatusBarInterpolation
    -- enum (present on every supported client, classic_era included);
    -- rawget so a client without the table passes nil (the API default,
    -- Immediate) instead of indexing a missing Enum.
    ---@type table?
    local enum = rawget(_G, "Enum")
    local sb_interpolation = enum and enum.StatusBarInterpolation
    local immediate = nil
    if type(sb_interpolation) == "table" then
        immediate = sb_interpolation.Immediate
    end
    if selected.mode == "percent" then
        frame.costseg:SetMinMaxValues(0, 100)
        frame.costseg:SetValue(selected.cost, immediate)
    else
        frame.costseg:SetMinMaxValues(0, state.max_value)
        frame.costseg:SetValue(selected.cost, immediate)
    end
    if not frame.costseg:IsShown() then
        frame.costseg:Show()
    end
end

-- Paint one resolved state (pb.resolve) through the StatusBar track. A readable state is
-- handed to the widget as value/max (it clamps exactly like pb.fraction did); a
-- RESTRICTED state hands the raw secret reading straight through and never compares,
-- divides or formats it - that is what the sanctioned sinks accept (SetMinMaxValues/
-- SetValue: AllowedWhenTainted, BarValue aspect; SetText: AllowedWhenTainted, Text
-- aspect). The colour is a constant palette entry keyed by the (non-secret) power type.
---@param state table
local function paint(state)
    local frame = pb.frame
    if frame == nil then
        return false
    end
    local color = pb.color_for(state.power_type)
    if pb.last_color ~= color then
        pb.last_color = color
        frame.fill:SetStatusBarColor(color[1], color[2], color[3], color[4])
    end
    if state.restricted then
        -- Raw pass-through. Both calls are repeated every restricted tick on purpose: the
        -- values are opaque, so there is nothing safe to compare them with.
        frame.fill:SetMinMaxValues(0, state.max_value)
        frame.fill:SetValue(state.value)
        pb.last_value, pb.last_max_value = nil, nil
    else
        if pb.last_max_value ~= state.max_value then
            frame.fill:SetMinMaxValues(0, state.max_value)
        end
        if pb.last_value ~= state.value then
            frame.fill:SetValue(state.value)
        end
        pb.last_value, pb.last_max_value = state.value, state.max_value
    end
    local text_on = state.class_db == nil or state.class_db.power_bar_text_enabled ~= false
    if state.restricted then
        -- SEC-11 (2026-11-07, operator in-client): pass the RAW restricted reading to
        -- the font string. FontString:SetText is `SecretArguments = AllowedWhenTainted`
        -- with the Text aspect on WoW Forever (wow-ui-source origin/forever,
        -- SimpleFontStringAPIDocumentation.lua, Name = "SetText"), and Blizzard's own
        -- unit frames hand it a raw number
        -- (CompactUnitFrame_UpdateStatusText: statusText:SetText(UnitHealth(unit))).
        -- The client renders the number; this code never reads, formats, compares or
        -- divides it. There is deliberately no latch: a secret cannot be compared, so
        -- the write repeats every restricted tick (the same shape as the StatusBar
        -- pass-through above).
        if text_on then
            frame.text:SetText(state.value)
            if not frame.text:IsShown() then
                frame.text:Show()
            end
        elseif frame.text:IsShown() then
            frame.text:Hide()
        end
        pb.last_text = nil
    else
        local label = text_on and pb.format_value(state.value) or nil
        if label ~= nil then
            if pb.last_text ~= label then
                pb.last_text = label
                frame.text:SetText(label)
            end
            if not frame.text:IsShown() then
                frame.text:Show()
            end
        else
            pb.last_text = nil
            if frame.text:IsShown() then
                frame.text:Hide()
            end
        end
    end
    if not frame:IsShown() then
        frame:Show()
    end
    paint_costseg(state)
    return true
end

-- Resolve the cost segment's spell query for this tick, cast first: the event
-- latch (pb.cast_query, already secret-validated when latched and re-validated
-- here), then the api.UnitCastingSpell poll backstop (a missed event self-heals
-- within one tick; compat degrades a secret cast payload to nil), then the
-- shared st.power_bar_preview latch the warrior/druid queued hooks publish
-- (phase ii-a). A preview stamped for another class is ignored, so a stale
-- latch can never paint for a class that did not queue it. Read-only.
---@param state table
---@param api table
---@param ST table
local function resolve_cost_query(state, api, ST)
    local latch = pb.cast_query
    if type(latch) == "number" and not is_secret_value(latch) then
        state.cost_query = latch
        state.cost_query_source = "cast"
        return
    end
    if type(api) == "table" and type(api.UnitCastingSpell) == "function" then
        local ok, cast_name, spell_id_raw = pcall(api.UnitCastingSpell, "player")
        local spell_id = spell_id_raw
        if ok and type(spell_id) == "number" and not is_secret_value(spell_id) then
            state.cost_query = spell_id
            state.cost_query_source = "backstop"
            state.cast_name = type(cast_name) == "string" and cast_name or nil
            return
        end
    end
    local preview = st.power_bar_preview
    if type(preview) == "table" then
        if preview.class ~= nil and type(ST) == "table" and type(ST.player_class) == "string"
            and preview.class ~= ST.player_class then
            return
        end
        local query = preview.query
        if (type(query) == "number" or type(query) == "string") and not is_secret_value(query) then
            state.cost_query = query
            state.cost_query_source = "preview"
        end
    end
end

-- Resolve what one refresh would render from. READ-ONLY: it reads frames and the power
-- API but never shows, hides or creates a frame and never writes a profile key. pb.update
-- renders from this result and stores it in pb.last_state, so the verbose /st diag power
-- line (diag.lua) reports the SAME decision the driver just made instead of re-deriving
-- it. `why` is the reason this tick hides the bar; nil means "painted".
--   no-frame / no-addon / off / no-anchor / no-api / no-type / no-value / no-fraction
-- A restricted (secret) reading is a PAINTED state: restricted=true, the raw values, and
-- why=nil. It is never compared, divided or formatted - only handed to the StatusBar and
-- the font string, whose bindings do the rendering.
---@param ST table
function pb.resolve(ST)
    local state = { why = nil }
    if pb.frame == nil then
        state.why = "no-frame"
        return state
    end
    if type(ST) ~= "table" then
        state.why = "no-addon"
        return state
    end
    local class_db = type(ST.get_class_table) == "function" and ST:get_class_table() or nil
    local profile_db = type(ST.get_profile_table) == "function" and ST:get_profile_table() or nil
    state.class_db = class_db
    if not pb.enabled_for(class_db, profile_db) then
        state.why = "off"
        return state
    end
    local anchor, anchor_hand = choose_anchor(ST)
    if anchor == nil then
        state.why = "no-anchor"
        return state
    end
    state.anchor = anchor
    state.anchor_hand = anchor_hand
    local api = st.api ---@type STApi
    if type(api) ~= "table" or type(api.UnitPowerType) ~= "function"
        or type(api.GetPlayerPower) ~= "function" then
        state.why = "no-api"
        return state
    end
    local power_type = api.UnitPowerType("player")
    if type(power_type) ~= "number" then
        state.why = "no-type"
        return state
    end
    state.power_type = power_type
    local value
    local max_value
    local restricted
    value, max_value, restricted = api.GetPlayerPower(power_type)
    -- The restricted branch may only use type(): type() is safe on a secret and rejects an
    -- unreadable shape, while a comparison, arithmetic or format would raise on the real
    -- client. Anything else about the two values is left to the StatusBar.
    if restricted == true then
        if type(value) ~= "number" or type(max_value) ~= "number" then
            state.why = "no-value"
            return state
        end
        state.restricted = true
        state.value = value
        state.max_value = max_value
        resolve_cost_query(state, api, ST)
        return state
    end
    state.restricted = false
    ---@cast max_value number
    if type(value) ~= "number" or type(max_value) ~= "number" or max_value <= 0 then
        state.why = "no-value"
        return state
    end
    state.value = value
    state.max_value = max_value
    local fraction = pb.fraction(value, max_value)
    if fraction == nil then
        state.why = "no-fraction"
        return state
    end
    state.fraction = fraction
    resolve_cost_query(state, api, ST)
    return state
end

-- One refresh: gate settings, pick the owning bar, read the primary power through
-- compat, then lay out and paint. Every genuinely unknown path hides; a restricted read
-- is painted.
---@param ST table
---@param now? number
function pb.update(ST, now)
    if pb.frame == nil then
        return
    end
    local state = pb.resolve(ST)
    -- The diag receipt: the last resolution (read-only for diag.lua, written only here).
    pb.last_state = state
    if state.why ~= nil then
        hide()
        return
    end
    layout(ST, state.anchor)
    if not paint(state) then
        hide()
        return
    end
end

-- Options call this after an appearance change so the fill/height repaint now
-- rather than at the next driver tick.
---@param ST table
function pb.refresh(ST)
    if pb.frame == nil then
        return false
    end
    pb.last_value = nil
    pb.last_max_value = nil
    pb.last_height = nil
    pb.last_costseg_color = nil
    pb.update(ST)
    return true
end

-- Guarded driver entry (H3 discipline): one throwing tick must not break OnUpdate.
-- Counts consecutive throws, announces the first of each burst once, and
-- quarantines after QUARANTINE_ROWS CONSECUTIVE throws (a success resets the
-- streak). The quarantine is RECOVERABLE (weave_range B-6 mirror): the driver
-- stays armed, keeps the last paint, skips the body for a backoff window
-- (10 s doubling to 60 s) and retries. The old shape removed the OnUpdate and
-- hid the bar for the rest of the session.
---@param ST table
function pb.poll(ST)
    local now
    if st.api and type(st.api.get_time) == "function" then
        now = st.api.get_time()
    end
    if type(now) == "number" then
        pb.last_tick_at = now
    end
    -- Quarantine window: the driver keeps ticking (cheap) and retries when the
    -- window closes. The last paint stays on screen - a transient must not
    -- blank the session. Events route through here too (register_events), so a
    -- throwing event tick is counted exactly like a driver tick.
    if pb.quarantined then
        if type(now) ~= "number"
            or (type(pb.quarantine_until) == "number" and type(now) == "number" and now < pb.quarantine_until) then
            return
        end
        pb.quarantined = false
        pb.quarantine_until = nil
        pb.failures = nil
    end
    local ok, err = pcall(pb.update, ST, now)
    if ok then
        pb.failures = nil
        pb.quarantined = false
        pb.quarantine_until = nil
        pb.quarantine_streak = 0
        return
    end
    local failures = (pb.failures or 0) + 1
    pb.failures = failures
    pb.last_error = tostring(err)
    if failures == 1 and st.utils and type(st.utils.print_msg) == "function" then
        st.utils.print_msg("Power bar update failed and was isolated: " .. tostring(err))
    end
    if failures >= pb.QUARANTINE_ROWS then
        pb.quarantined = true
        pb.quarantine_streak = (pb.quarantine_streak or 0) + 1
        local backoff = pb.RECOVERY_SECONDS * (2 ^ (pb.quarantine_streak - 1))
        if backoff > pb.RECOVERY_MAX_SECONDS then
            backoff = pb.RECOVERY_MAX_SECONDS
        end
        pb.quarantine_until = (type(now) == "number") and (now + backoff) or nil
    end
end

local POWER_EVENTS = {
    "UNIT_POWER_FREQUENT",
    "UNIT_POWER_UPDATE",
    "UNIT_DISPLAYPOWER",
    "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_ENTERING_WORLD",
    "PLAYER_EQUIPMENT_CHANGED",
}

-- Player cast lifecycle for the cost segment's latch (phase i). Registered on
-- this frame, not via main.lua's dispatch: the power bar owns its driver the
-- same way the stance icon owns its events. Payload shape (main.lua:3011):
-- (event, unit, castGUID, spellID). A secret or absent spellID latches NOTHING
-- (fail-closed: the segment hides, the poll backstop and queued previews still
-- carry the feature - probe P-cast).
local CAST_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_CHANNEL_START",
    "UNIT_SPELLCAST_CHANNEL_STOP",
}

---@param frame table
---@param ST table
local function register_events(frame, ST)
    ---@param event string
    local function register_one(event)
        local valid = true
        if type(C_EventUtils) == "table" and type(C_EventUtils.IsEventValid) == "function" then
            -- Pcall parity with cast_bar.lua: a throwing probe is not-valid,
            -- never an error escaping registration.
            local ok, answer = pcall(C_EventUtils.IsEventValid, event)
            valid = ok and answer == true
        end
        if valid then
            frame:RegisterEvent(event)
        end
    end
    for i = 1, #POWER_EVENTS do
        register_one(POWER_EVENTS[i])
    end
    for i = 1, #CAST_EVENTS do
        register_one(CAST_EVENTS[i])
    end
    frame:SetScript("OnEvent", function(_, event, unit, cast_guid, spell_id)
        if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
            if unit ~= "player" then
                return
            end
            if type(spell_id) == "number" and not is_secret_value(spell_id) then
                pb.cast_query = spell_id
            else
                pb.cast_query = nil
            end
        elseif event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_SUCCEEDED"
            or event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED"
            or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if unit ~= "player" then
                return
            end
            pb.cast_query = nil
        -- Only the unit events carry a unit token in argument 2. PLAYER_ENTERING_WORLD
        -- passes isInitialLogin and PLAYER_EQUIPMENT_CHANGED passes a GUID there, so a
        -- generic "unit ~= player" filter would silently drop those refreshes.
        elseif event == "UNIT_POWER_FREQUENT" or event == "UNIT_POWER_UPDATE"
            or event == "UNIT_DISPLAYPOWER" then
            if unit ~= "player" then
                return
            end
        end
        pb.poll(ST)
    end)
end

-- Build the bar, the driver and the event frame once. Called from main.lua's
-- post_init after the swing bars are built and shown.
---@param ST table
function pb.init(ST)
    if pb.ready then
        return true
    end
    if type(CreateFrame) ~= "function" or UIParent == nil then
        pb.inert = true
        return false
    end
    local frame = CreateFrame("Frame", addon_name .. "PowerBar", UIParent)
    frame:SetSize(pb.DEFAULT_WIDTH, pb.DEFAULT_HEIGHT)
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, -200)
    frame:SetFrameStrata("MEDIUM")
    frame:EnableMouse(false)
    frame.bg = frame:CreateTexture(nil, "BACKGROUND")
    frame.bg:SetAllPoints(frame)
    frame.bg:SetColorTexture(pb.BG_COLOR[1], pb.BG_COLOR[2], pb.BG_COLOR[3], pb.BG_COLOR[4])
    -- The track is a REAL StatusBar: a restricted power reading may only be rendered
    -- through the widget's SetMinMaxValues/SetValue (AllowedWhenTainted, BarValue aspect),
    -- and the widget paints the fraction itself - no Lua arithmetic, no texture width.
    -- The 1 px inset is the old hand-computed fill geometry, kept so the pixels match.
    local fill_width, fill_height = pb.fill_dimensions(pb.DEFAULT_WIDTH, pb.DEFAULT_HEIGHT)
    frame.fill = CreateFrame("StatusBar", addon_name .. "PowerBarFill", frame)
    frame.fill:SetPoint("LEFT", frame, "LEFT", pb.BAR_PADDING, 0)
    frame.fill:SetSize(fill_width, fill_height)
    frame.fill:SetStatusBarTexture(pb.STATUS_BAR_TEXTURE)
    frame.fill:SetStatusBarColor(pb.COLOR_MANA[1], pb.COLOR_MANA[2], pb.COLOR_MANA[3],
        pb.COLOR_MANA[4])
    -- A sane range before the first paint: a restricted reading replaces both raw, and a
    -- readable one overwrites them on the same tick.
    frame.fill:SetMinMaxValues(0, 1)
    frame.fill:SetValue(0)
    frame.fill:EnableMouse(false)
    -- Cost-segment overlay (v2.2.8): a reverse-fill StatusBar sibling of the
    -- fill, anchored TOPRIGHT/BOTTOMRIGHT to the FILL TEXTURE's right edge at
    -- track width (Blizzard PRD SetupPowerBar geometry), so the widget paints
    -- the rightmost cost/max share ending exactly at the end of the current
    -- fill - no Lua value ever computes that interval. The container clips
    -- children, so an unaffordable preview (cost > current) clips at the track
    -- edge instead of overflowing. Hidden until a paint with an active query.
    frame.costseg = CreateFrame("StatusBar", addon_name .. "PowerBarCostSeg", frame)
    frame.costseg:SetSize(fill_width, fill_height)
    frame.costseg:SetStatusBarTexture(pb.STATUS_BAR_TEXTURE)
    local seed_color = pb.costseg_color_for(pb.POWER_MANA, false)
    frame.costseg:SetStatusBarColor(seed_color[1], seed_color[2], seed_color[3], seed_color[4])
    frame.costseg:SetMinMaxValues(0, 1)
    frame.costseg:SetValue(0)
    if type(frame.costseg.SetReverseFill) == "function" then
        frame.costseg:SetReverseFill(true)
    end
    local fill_texture = nil
    if type(frame.fill.GetStatusBarTexture) == "function" then
        local tex_ok, tex = pcall(frame.fill.GetStatusBarTexture, frame.fill)
        if tex_ok then
            fill_texture = tex
        end
    end
    if fill_texture ~= nil then
        frame.costseg:SetPoint("TOPRIGHT", fill_texture, "TOPRIGHT", 0, 0)
        frame.costseg:SetPoint("BOTTOMRIGHT", fill_texture, "BOTTOMRIGHT", 0, 0)
    else
        -- Fallback geometry R2 (audit §5.2): no fill texture to anchor to, so
        -- pin the track's right edge instead - same width, positioned at
        -- max-end. Zero anchor-secret risk; strictly worse semantics.
        frame.costseg:SetPoint("TOPRIGHT", frame.fill, "TOPRIGHT", 0, 0)
        frame.costseg:SetPoint("BOTTOMRIGHT", frame.fill, "BOTTOMRIGHT", 0, 0)
    end
    frame.costseg:EnableMouse(false)
    frame.costseg:Hide()
    -- Draw one sublevel above the fill texture (StatusBarOverlaySegment pattern),
    -- so the segment paints over the fill, under the value text (a child frame).
    local seg_texture = nil
    if type(frame.costseg.GetStatusBarTexture) == "function" then
        local tex_ok, tex = pcall(frame.costseg.GetStatusBarTexture, frame.costseg)
        if tex_ok then
            seg_texture = tex
        end
    end
    if fill_texture ~= nil and seg_texture ~= nil
        and type(fill_texture.GetDrawLayer) == "function"
        and type(seg_texture.SetDrawLayer) == "function" then
        local layer_ok, layer, sublevel = pcall(fill_texture.GetDrawLayer, fill_texture)
        if layer_ok and type(layer) == "string" and type(sublevel) == "number" then
            seg_texture:SetDrawLayer(layer, (sublevel) + 1)
        end
    end
    if type(frame.SetClipsChildren) == "function" then
        frame:SetClipsChildren(true)
    end
    -- The text is parented to the StatusBar: a child FRAME always draws above its
    -- parent's own regions, so a font string on the container would sit behind the track.
    frame.text = frame.fill:CreateFontString(nil, "OVERLAY")
    if frame.text.SetFontObject then
        pcall(frame.text.SetFontObject, frame.text, nil)
    end
    -- A FontString with no font throws on the first SetText. The shared chain is a
    -- no-op on a template that already carries one and repairs a client that does not.
    if st.utils and type(st.utils.apply_font) == "function" then
        st.utils.apply_font(frame.text, nil, 12, "")
    end
    frame.text:SetPoint("CENTER", frame, "CENTER", 0, 0)
    frame.text:SetJustifyH("CENTER")
    frame.text:SetTextColor(pb.TEXT_COLOR[1], pb.TEXT_COLOR[2], pb.TEXT_COLOR[3], pb.TEXT_COLOR[4])
    -- v2.3.0 fine-tuning (operator order): white value text over the bright
    -- energy/focus fills washed out with no shadow (the aura-row and HUD
    -- duration texts already carry one: aura_icons.lua style_button).
    -- Black 1px offset shadow, guarded/pcall'd like every sibling text so a
    -- client or stub without the setters simply paints shadowless.
    if type(frame.text.SetShadowColor) == "function" then
        pcall(frame.text.SetShadowColor, frame.text, 0, 0, 0, 1)
    end
    if type(frame.text.SetShadowOffset) == "function" then
        pcall(frame.text.SetShadowOffset, frame.text, 1, -1)
    end
    frame:Hide()
    pb.frame = frame

    local driver = CreateFrame("Frame", addon_name .. "PowerBarDriver", UIParent)
    pb.driver = driver
    pb.gate_interval = pb.PAINT_INTERVAL
    local accumulator = 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        accumulator = accumulator + (elapsed or 0)
        if accumulator < pb.gate_interval then
            return
        end
        accumulator = 0
        pb.poll(ST)
    end)

    local events = CreateFrame("Frame", addon_name .. "PowerBarEvents", UIParent)
    pb.events = events
    register_events(events, ST)

    pb.ready = true
    pb.update(ST)
    return true
end
