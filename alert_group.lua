--=========================================================================================
-- Proc-alert group: the CENTER-SCREEN home for actionable proc/reminder alerts.
--
-- WHAT IT IS: spec bench/audit228_procs_2026-12-13.md section 0B/0C (operator rulings
-- 2026-12-13: "i wont see that" - the warrior bar flash alone is too peripheral, and
-- persistent conditions join the same group). One group frame anchored CENTER on
-- UIParent at a shipped above-character offset (proc_alerts_x/y profile keys, default
-- 0/+200, drag-placed through the design-mode seam below), MEDIUM strata set ONCE at
-- init, clamped to screen. Three pre-created rows with STATIC relative anchors, so the
-- layout never needs a SetPoint in combat:
--
--   Zone T (top row)    TRANSIENT procs (audit 0C.1): edge-open -> consume/expiry
--                       auto-hide. Icon + name + remaining-window StatusBar fed from
--                       the producer's own expiry stamp (our Lua number, arithmetic
--                       only on it). Latest-wins WITHIN the class: a new transient
--                       edge replaces the row contents in place; the older alert is
--                       never queued (it is always nearest expiry, audit 0B.4).
--   Zone P (two rows)   PERSISTENT conditions (audit 0C.2): shown while the condition
--                       holds, steady after one entry pulse, live-value text updates
--                       churn-guarded. Fixed order MEND row above ENCHANT row. The
--                       enchant row is ONE combined row (MH + OH in its text).
--
-- Overflow (audit 0C.2): at most 3 visible entries (1 transient + 2 persistent) - the
-- audited per-class maximum. Rows are pre-created, so a producer offering more
-- persistent entries than slots collapses the LOWEST priority first (extras beyond
-- mend/enchant, then enchant); Zone T is never overflowed.
--
-- PRODUCER CONTRACT (the only read this module makes into class state): the ACTIVE
-- class module - reached ONLY through ST[ST.active_class], never a class literal -
-- may publish `get_alert_state(self, now)` returning nil or
--   { transient = entry|nil, persistent = { entry, ... }|nil }
-- where entry = {
--   key      = string (stable identity; an edge is a key appearing/changing on a row),
--   label    = string (row name text, e.g. "OVERPOWER"),
--   text     = string|nil (live value text; defaults to label),
--   spell_id = number|nil (icon source, resolved lazily through api.GetSpellInfo),
--   icon     = string|nil (texture override; wins over spell_id),
--   until_at = number|nil (api.get_time() expiry stamp; transient window bar),
--   duration = number|nil (full window seconds for the bar max),
--   held     = boolean|nil (transient with no proven duration: show while the
--              producer keeps publishing it, bar parked full - never an invented
--              countdown),
-- }
-- Producers: warrior Overpower (the existing warrior_overpower_proc_until stamp),
-- rogue Riposte + missing poison, hunter Counterattack + pet mend/summon/revive,
-- shaman missing imbue. A producer that cannot answer returns NO entry: unknown is
-- hidden, never guessed (the whole tree's fail-closed rule). When the active
-- class publishes no producer, every row stays hidden and the tick is a no-op.
--
-- ENTRY ANIMATION + SOUND (audit 0B.1/0C.4): on a row's entry edge only (key appears
-- or changes), one finite alpha-only pulse through the ST:animate_frame door
-- (main.lua; the door owns the animate_ui reduced-motion gate and the Stop-on-finish
-- restore) plus, when proc_alert_sound_enabled is on, ONE sound through the paladin
-- PlaySoundFile guard shape (classes/paladin.lua play_twist_sound: rawget channel,
-- type gates, pcall). Sound defaults OFF (twist precedent: shipped false in
-- config_presets.lua; only an explicit true sounds). A held persistent never
-- re-sounds and never re-pulses; a flicker out/in re-arms (acceptable, audit 0C.4).
-- Exits: transient instant Hide on consume/expiry (a fade would soften the deadline);
-- persistent resolve edge gets a short fadeOut whose onFinished hides (the door's
-- Stop semantics apply; a re-entry mid-fade stops the animation and re-shows).
--
-- COMBAT DISCIPLINE (audit 0B.4): in combat the tick writes only Show/Hide, texture,
-- text, StatusBar value and door-mediated alpha. Anchor, strata, size and parent are
-- set once at init / out of combat only: place() returns early under lockdown like
-- stance_icon's place() (stance_icon.lua:501-503), and the DM save path calls place(),
-- so a combat-time drag defers its anchor write until combat ends. Creation itself is
-- an insecure frame (guide precedent); when init runs under lockdown the initial
-- anchor is skipped (rows start hidden) and the driver places it out of combat.
--
-- DRIVER: a separate never-hidden driver frame owns a 0.1 s OnUpdate poll (the stance
-- pattern): the group frame's own Show/Hide can never stop the tick that must hide it.
-- Every update runs under the shared st.guard contract when present.
--
-- TOGGLES (config_presets.lua class_defaults, nil-safe like their siblings):
--   proc_alerts_enabled       shipped true; === false hides the whole group.
--   proc_alert_sound_enabled  shipped false; only === true plays the entry sound.
--   proc_alerts_x / _y        shipped 0 / 200 (UIParent-unit centre offsets).
--=========================================================================================
local addon_name, st = ...

st.alert_group = st.alert_group or {}
local AG = st.alert_group

AG.GROUP_WIDTH = 260
AG.ROW_HEIGHT = 40
AG.ROW_GAP = 6
AG.ICON_SIZE = 36
AG.BAR_HEIGHT = 8
AG.DEFAULT_X = 0
AG.DEFAULT_Y = 200
AG.POLL_INTERVAL = 0.1
AG.ICON_RETRY_SECONDS = 5
AG.ENTRY_PULSE_SECONDS = 0.25
AG.EXIT_FADE_SECONDS = 0.2
AG.SOUND_PATH = "Interface\\AddOns\\SwedgeTimer\\Media\\Sounds\\pop.ogg"
AG.MAX_VISIBLE = 3

AG.ready = false
AG.inert = false
AG.frame = nil
AG.driver = nil
-- Diag-readable driver/producer health (observe-only; read by diag.lua's drv line):
-- last_tick_at is stamped by AG.guarded_update (the driver entry) on the
-- api.get_time() axis, so a frozen driver shows a growing age; producer_failures
-- counts the inner get_alert_state pcall below, whose throws guard.run never sees
-- (a permanently throwing producer otherwise reads exactly as "no alerts").
AG.last_tick_at = nil
AG.producer_failures = 0
-- Sound verdict tallies (diag expansion P2), written only by play_entry_sound.
AG.sound_ok = 0
AG.sound_fail = 0

-- The guard's chat label (guard.lua owns the contract; absent is fine).
if type(st.guard) == "table" and type(st.guard.label) == "function" then
    st.guard.label("alert_group", "Proc alerts")
end

local function api_table()
    ---@type STApi?
    local api = rawget(st, "api")
    if type(api) == "table" then
        return api
    end
    return nil
end

-- The api.get_time() clock domain (compat.lua): every expiry stamp the producers
-- publish lives in it. No clock = the module cannot age anything and stays inert.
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

---@param ST ST?
---@return table?
local function class_db(ST)
    if type(ST) ~= "table" then
        return nil
    end
    ---@cast ST ST
    if type(ST.get_class_table) ~= "function" then
        return nil
    end
    local ok, db = pcall(ST.get_class_table, ST)
    if ok and type(db) == "table" then
        return db
    end
    return nil
end

local function in_lockdown()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

--=========================================================================================
-- Sound (paladin play_twist_sound guard shape, classes/paladin.lua:1184-1208): the
-- option and channel reads go through rawget + type gates because an absent key on an
-- AceDB '**' profile row materialises a defaults TABLE instead of nil, and a table
-- must never reach PlaySoundFile as a channel. pcall contains a rejecting client.
--=========================================================================================
---@param db table?
local function play_entry_sound(db)
    if type(PlaySoundFile) ~= "function" then
        return
    end
    local channel = nil
    if type(db) == "table" then
        ---@type string?
        channel = rawget(db, "sound_channel")
    end
    if type(channel) ~= "string" then
        channel = "Master"
    end
    -- Sound outcome counters (diag expansion P2): the bare pcall used to
    -- discard its verdict, so a permanently rejecting PlaySoundFile read
    -- exactly like a working sound. Observe-only tallies beside the call.
    local ok_sound = pcall(PlaySoundFile, AG.SOUND_PATH, channel)
    if ok_sound then
        AG.sound_ok = (AG.sound_ok or 0) + 1
    else
        AG.sound_fail = (AG.sound_fail or 0) + 1
    end
end

--=========================================================================================
-- Icon resolution: entry.icon wins; else the spell_id's client icon, cached per id
-- with a bounded retry (a cold spell cache must never become a per-tick call storm).
-- A secret name/icon is "no answer yet", never a texture (the stance discipline).
--=========================================================================================
AG.icon_cache = {}
AG.icon_retry_at = {}

---@param entry table?
---@param now number?
---@return number|string?
function AG.resolve_icon(entry, now)
    if type(entry) ~= "table" then
        return nil
    end
    if type(entry.icon) == "string" or type(entry.icon) == "number" then
        -- Secret belt: a secret producer icon never reaches SetTexture;
        -- fall through to the spell-id resolution below instead.
        local api = api_table()
        local icon_secret = api ~= nil and type(api.is_secret) == "function"
            and api.is_secret(entry.icon)
        if not icon_secret then
            return entry.icon
        end
    end
    local spell_id = entry.spell_id
    if type(spell_id) ~= "number" then
        return nil
    end
    local cached = AG.icon_cache[spell_id]
    if cached ~= nil then
        return cached
    end
    if type(now) == "number" and AG.icon_retry_at[spell_id] ~= nil
        and now < AG.icon_retry_at[spell_id] then
        return nil
    end
    local api = api_table()
    if api == nil or type(api.GetSpellInfo) ~= "function" then
        return nil
    end
    local ok, _, _, icon = pcall(api.GetSpellInfo, spell_id)
    if ok and (type(icon) == "string" or type(icon) == "number")
        and (type(api.is_secret) ~= "function" or not api.is_secret(icon)) then
        AG.icon_cache[spell_id] = icon
        return icon
    end
    if type(now) == "number" then
        AG.icon_retry_at[spell_id] = now + AG.ICON_RETRY_SECONDS
    end
    return nil
end

--=========================================================================================
-- Entry normalisation: the producer shape -> the row-ready shape. An expired
-- transient (until stamp passed) is NO entry: the producer may keep publishing a
-- stale stamp for a tick, and the module's own clock retires it (audit 0B.1: shown
-- only while the window is open). Arithmetic touches only our own Lua numbers.
--=========================================================================================
---@param entry table?
---@param now number?
function AG.normalize_entry(entry, now)
    if type(entry) ~= "table" then
        return nil
    end
    ---@cast entry table
    if type(entry.key) ~= "string" or entry.key == "" then
        return nil
    end
    local label = entry.label
    if type(label) ~= "string" or label == "" then
        label = entry.key
    end
    local until_stamp = entry.until_at
    if type(until_stamp) == "number" and type(now) == "number" and until_stamp <= now then
        return nil
    end
    return {
        key = entry.key,
        label = label,
        text = type(entry.text) == "string" and entry.text or label,
        spell_id = entry.spell_id,
        icon = entry.icon,
        until_stamp = until_stamp,
        duration = entry.duration,
        held = entry.held == true,
    }
end

-- Persistent priority (audit 0C.2): the mend row always outranks the enchant row;
-- anything else keeps producer order behind both. Overflow collapses from the END
-- of this order (lowest persistent first); the transient slot is separate and is
-- never overflowed.
---@param entry table
local function persistent_rank(entry)
    if entry.key == "mend" then
        return 1
    end
    if entry.key == "enchant" then
        return 2
    end
    return 3
end

---@param state table?
---@param now number?
---@return table?, table[]
function AG.compose(state, now)
    local transient, persistent_list = nil, {}
    if type(state) == "table" then
        transient = AG.normalize_entry(state.transient, now)
        if type(state.persistent) == "table" then
            for i = 1, #state.persistent do
                local entry = AG.normalize_entry(state.persistent[i], now)
                if entry ~= nil then
                    persistent_list[#persistent_list + 1] = entry
                end
            end
        end
    end
    -- Stable sort by rank: mend, enchant, then producer order.
    for i = 2, #persistent_list do
        local entry = persistent_list[i]
        local j = i - 1
        while j >= 1 and persistent_rank(persistent_list[j])
            > persistent_rank(entry) do
            persistent_list[j + 1] = persistent_list[j]
            j = j - 1
        end
        persistent_list[j + 1] = entry
    end
    -- Cap at MAX_VISIBLE total; drop lowest-priority persistents first, never the
    -- transient. With the pre-created rows (T + 2P) anything past two persistents
    -- has no row to paint on and collapses here.
    local budget = AG.MAX_VISIBLE - (transient ~= nil and 1 or 0)
    if #persistent_list > budget then
        local trimmed = {}
        for i = 1, budget do
            trimmed[i] = persistent_list[i]
        end
        persistent_list = trimmed
    end
    return transient, persistent_list
end

-- The active class colour as 0-1 channels, cached per class token. Reading goes
-- through compat's get_class_color_table (0-255 storage, the presets shape);
-- a missing/foreign answer caches nothing and paints no colour - never a guess.
AG._colour_cache = {}
---@param ST table
---@return number[]?
function AG.class_colour(ST)
    local class = type(ST) == "table" and ST.active_class or nil
    if type(class) ~= "string" then
        class = type(ST) == "table" and ST.player_class or nil
    end
    if type(class) ~= "string" then
        return nil
    end
    local cached = AG._colour_cache[class]
    if cached ~= nil then
        return cached
    end
    local api = api_table()
    if api == nil or type(api.get_class_color_table) ~= "function" then
        return nil
    end
    local ok, colour = pcall(api.get_class_color_table, class, 1)
    if not ok or type(colour) ~= "table" then
        return nil
    end
    local r, g, b, a = tonumber(colour[1]), tonumber(colour[2]), tonumber(colour[3]),
        tonumber(colour[4])
    if r == nil or g == nil or b == nil then
        return nil
    end
    if a == nil then a = 255 end
    -- compat answers in the 0-255 storage range (presets convention); values
    -- already in 0-1 pass through untouched.
    ---@param value number
    local function channel(value)
        if value > 1 then
            return value / 255
        end
        return value
    end
    local result = { channel(r), channel(g), channel(b), channel(a) }
    AG._colour_cache[class] = result
    return result
end

--=========================================================================================
-- Row paint. Rows are plain child frames built once; paint writes texture/text/bar
-- only, churn-guarded, so a steady held entry costs no per-tick widget churn beyond
-- the window bar value.
--=========================================================================================
---@param ST table
---@param row table
local function stop_row_animation(ST, row)
    if type(ST) == "table" and type(ST.animate_frame_stop) == "function" then
        pcall(ST.animate_frame_stop, ST, row.frame)
    end
end

---@param ST table
---@param row table
local function hide_row_instant(ST, row)
    stop_row_animation(ST, row)
    if row.frame:IsShown() then
        row.frame:Hide()
    end
end

-- Entry edge: one door pulse (alpha-only preset) + the latched sound. The door owns
-- the animate_ui gate, so reduced-motion profiles simply never animate (the row
-- still appears). Sound fires on the same edge, only when the option is on.
---@param ST table
---@param row table
---@param db table?
local function entry_edge(ST, row, db)
    if type(ST) == "table" and type(ST.animate_frame) == "function" then
        pcall(ST.animate_frame, ST, row.frame, "pulse", { duration = AG.ENTRY_PULSE_SECONDS })
    end
    if type(db) == "table" and rawget(db, "proc_alert_sound_enabled") == true then
        play_entry_sound(db)
    end
end

---@param ST table
---@param row table
---@param entry table
---@param now number?
---@param db table?
local function paint_row(ST, row, entry, now, db)
    local frame = row.frame
    -- A re-entry mid-fade cancels the exit animation (door Stop semantics) so the
    -- row can never be hidden by a stale onFinished.
    stop_row_animation(ST, row)
    local icon = AG.resolve_icon(entry, now)
    if row.icon ~= icon then
        row.icon = icon
        if icon ~= nil and frame.icon_tex ~= nil then
            frame.icon_tex:SetTexture(icon)
        end
    end
    if frame.icon_tex ~= nil then
        if icon ~= nil then
            if not frame.icon_tex:IsShown() then frame.icon_tex:Show() end
        elseif frame.icon_tex:IsShown() then
            frame.icon_tex:Hide()
        end
    end
    if row.label ~= entry.label and frame.label_text ~= nil then
        row.label = entry.label
        frame.label_text:SetText(entry.label)
        -- Name text in the active class colour (audit 0B.1 contents (b)): the
        -- compat class-colour table (0-255 storage), converted once per class
        -- and cached; any unreadable answer leaves the fontstring's own colour.
        if type(frame.label_text.SetTextColor) == "function" then
            local colour = AG.class_colour(ST)
            if colour ~= nil and row.colour ~= colour then
                row.colour = colour
                frame.label_text:SetTextColor(colour[1], colour[2], colour[3], colour[4])
            end
        end
    end
    if row.text ~= entry.text and frame.value_text ~= nil then
        row.text = entry.text
        frame.value_text:SetText(entry.text)
    end
    if frame.bar ~= nil then
        if entry.until_stamp ~= nil and type(now) == "number" then
            local duration = entry.duration
            if type(duration) ~= "number" or duration <= 0 then
                duration = entry.until_stamp - row.opened_at
            end
            if type(duration) ~= "number" or duration <= 0 then
                duration = 1
            end
            local remaining = entry.until_stamp - now
            if remaining < 0 then remaining = 0 end
            if remaining > duration then remaining = duration end
            frame.bar:SetMinMaxValues(0, duration)
            frame.bar:SetValue(remaining)
            if not frame.bar:IsShown() then frame.bar:Show() end
            row.bar_shown = true
        elseif entry.held then
            -- No proven duration (audit section 9 item 6 shape): the bar parks full
            -- while the producer holds the entry; usable-drop/cast clears it.
            frame.bar:SetMinMaxValues(0, 1)
            frame.bar:SetValue(1)
            if not frame.bar:IsShown() then frame.bar:Show() end
            row.bar_shown = true
        elseif row.bar_shown then
            frame.bar:Hide()
            row.bar_shown = false
        end
    end
    if not frame:IsShown() then
        frame:Show()
    end
end

-- One row's tick: entry edge -> paint; same key -> repaint value only (paint_row is
-- churn-guarded); resolve -> transient instant hide / persistent fadeOut->Hide.
---@param ST table
---@param row table
---@param entry table?
---@param now number?
---@param db table?
---@param persistent boolean
local function tick_row(ST, row, entry, now, db, persistent)
    if entry == nil then
        if row.key ~= nil then
            row.key = nil
            row.label = nil
            row.text = nil
            if persistent and type(ST) == "table" and type(ST.animate_frame) == "function"
                and row.frame:IsShown() then
                local frame = row.frame
                local started
                local ok, result = pcall(ST.animate_frame, ST, frame, "fadeOut",
                    { duration = AG.EXIT_FADE_SECONDS, onFinished = function(f)
                        if f ~= nil and f.Hide ~= nil then f:Hide() end
                    end })
                started = ok and result == true
                if not started then
                    hide_row_instant(ST, row)
                end
            else
                hide_row_instant(ST, row)
            end
        end
        return
    end
    if row.key ~= entry.key then
        row.key = entry.key
        row.opened_at = now
        paint_row(ST, row, entry, now, db)
        entry_edge(ST, row, db)
    else
        paint_row(ST, row, entry, now, db)
    end
end

--=========================================================================================
-- Placement: CENTER on UIParent at the profile offset. The point is re-made only
-- when the offset changes and never under combat lockdown (stance place() shape);
-- strata are set once at init and never here.
--=========================================================================================
---@param ST table
function AG.place(ST)
    local frame = AG.frame
    if frame == nil then
        return false
    end
    if in_lockdown() then
        return true
    end
    local db = class_db(ST)
    -- Offset reads narrow by type() guard at the source (guide-nil-safety):
    -- the shipped defaults stand unless the profile holds a readable number
    -- (absent key, unreadable value and NaN all keep the default, exactly as
    -- the previous nil-check did - a stored 0 still lands via its own branch).
    local x = AG.DEFAULT_X
    local y = AG.DEFAULT_Y
    if type(db) == "table" then
        local raw_x = tonumber(db.proc_alerts_x)
        if type(raw_x) == "number" and raw_x == raw_x then x = raw_x end
        local raw_y = tonumber(db.proc_alerts_y)
        if type(raw_y) == "number" and raw_y == raw_y then y = raw_y end
    end
    local scale = 1
    if type(frame.GetScale) == "function" then
        local ok, value = pcall(frame.GetScale, frame)
        if ok and type(value) == "number" and value > 0 then
            scale = value
        end
    end
    x, y = x / scale, y / scale
    if AG.last_x == x and AG.last_y == y and AG.anchored == true then
        return true
    end
    AG.last_x, AG.last_y, AG.anchored = x, y, true
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x, y)
    return true
end

--=========================================================================================
-- The tick
--=========================================================================================
---@param ST table
---@return table?
function AG.update(ST)
    if AG.frame == nil or type(ST) ~= "table" then
        return nil
    end
    local rows = AG.rows
    if rows == nil then
        return nil
    end
    local db = class_db(ST)
    -- Master toggle: shipped-on nil-safe (only an explicit false hides, matching the
    -- stance/power precedent). Hiding is instant and clears the edge latches, so a
    -- later re-enable re-pulses a still-held entry exactly once.
    if type(db) == "table" and db.proc_alerts_enabled == false then
        for i = 1, #rows do
            rows[i].key = nil
            rows[i].label = nil
            rows[i].text = nil
            hide_row_instant(ST, rows[i])
        end
        return nil
    end
    local now = now_time()
    if now == nil then
        return nil
    end
    AG.place(ST)
    -- The ACTIVE class's producer only (ST[ST.active_class]; the player_class
    -- fallback is inert-safe because a non-activated module publishes no
    -- get_alert_state). No producer = no entries = every row hides: unknown and
    -- absent are the same quiet face.
    local class_mod = nil
    local active = ST.active_class
    if type(active) == "string" then
        local candidate = ST[active]
        if type(candidate) == "table" then class_mod = candidate end
    end
    if class_mod == nil and type(ST.player_class) == "string" then
        local candidate = ST[ST.player_class]
        if type(candidate) == "table" and type(candidate.get_alert_state) == "function" then
            class_mod = candidate
        end
    end
    local state = nil
    if class_mod ~= nil and type(class_mod.get_alert_state) == "function" then
        local ok, result = pcall(function()
            return class_mod.get_alert_state(ST, now)
        end)
        if not ok then
            AG.producer_failures = (AG.producer_failures or 0) + 1
        elseif type(result) == "table" then
            state = result
        end
    end
    local transient, persistent_list = AG.compose(state, now)
    AG.last_transient_key = transient ~= nil and transient.key or nil
    AG.last_persistent_keys = {}
    for i = 1, #persistent_list do
        AG.last_persistent_keys[i] = persistent_list[i].key
    end
    -- Zone T: rows[1]. Zone P: rows[2] (top persistent) above rows[3] (bottom).
    tick_row(ST, rows[1], transient, now, db, false)
    tick_row(ST, rows[2], persistent_list[1], now, db, true)
    tick_row(ST, rows[3], persistent_list[2], now, db, true)
    return state
end

---@param ST table
function AG.guarded_update(ST)
    if type(ST) ~= "table" then
        return nil
    end
    local stamp = now_time()
    if type(stamp) == "number" then
        AG.last_tick_at = stamp
    end
    local ok, state
    if type(st.guard) == "table" and type(st.guard.run) == "function" then
        ok, state = st.guard.run(ST, "alert_group:update", AG.update, ST)
    else
        ok, state = pcall(AG.update, ST)
    end
    if ok then
        return state
    end
    return nil
end

--=========================================================================================
-- Build + init
--=========================================================================================
---@param group table
---@param name string
---@param y_offset number
local function build_row(group, name, y_offset)
    local row = CreateFrame("Frame", addon_name .. name, group)
    row:SetSize(AG.GROUP_WIDTH, AG.ROW_HEIGHT)
    row:SetPoint("BOTTOMLEFT", group, "BOTTOMLEFT", 0, y_offset)
    row:EnableMouse(false)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(row)
    bg:SetColorTexture(0, 0, 0, 0.55)
    local icon_tex = row:CreateTexture(nil, "ARTWORK")
    icon_tex:SetSize(AG.ICON_SIZE, AG.ICON_SIZE)
    icon_tex:SetPoint("LEFT", row, "LEFT", 2, 0)
    icon_tex:Hide()
    local label_text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    -- Shared font chain (cast_bar shape): the user's font choice applies here
    -- too instead of the template face surviving alone. Guarded: a missing
    -- chain keeps the template font, which always renders (fail-safe).
    if st.utils and type(st.utils.apply_font) == "function" then
        st.utils.apply_font(label_text, nil, 12, "")
    end
    -- v2.3.0 text pass: font flags "" carry no outline, and the row backdrop
    -- is only 0.55 alpha over a bright world -- same black 1px shadow as
    -- the power-bar/cast-bar texts. Guarded like every sibling setter.
    if type(label_text.SetShadowColor) == "function" then
        label_text:SetShadowColor(0, 0, 0, 1)
    end
    if type(label_text.SetShadowOffset) == "function" then
        label_text:SetShadowOffset(1, -1)
    end
    label_text:SetPoint("LEFT", row, "LEFT", 2 + AG.ICON_SIZE + 6, 8)
    label_text:SetJustifyH("LEFT")
    local value_text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if st.utils and type(st.utils.apply_font) == "function" then
        st.utils.apply_font(value_text, nil, 12, "")
    end
    if type(value_text.SetShadowColor) == "function" then
        value_text:SetShadowColor(0, 0, 0, 1)
    end
    if type(value_text.SetShadowOffset) == "function" then
        value_text:SetShadowOffset(1, -1)
    end
    value_text:SetPoint("RIGHT", row, "RIGHT", -6, 8)
    value_text:SetJustifyH("RIGHT")
    local bar = CreateFrame("StatusBar", addon_name .. name .. "Bar", row)
    bar:SetSize(AG.GROUP_WIDTH - (2 + AG.ICON_SIZE + 6) - 6, AG.BAR_HEIGHT)
    bar:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 2 + AG.ICON_SIZE + 6, 2)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    bar:Hide()
    row.icon_tex = icon_tex
    row.label_text = label_text
    row.value_text = value_text
    row.bar = bar
    row:Hide()
    return { frame = row, key = nil, label = nil, text = nil, icon = nil,
        opened_at = nil, bar_shown = false }
end

-- Design-mode descriptor (designmode.lua DM.register_element seam, paladin shape):
-- drag writes the profile offsets through place(); reset restores the shipped
-- above-character offset. Registration is guarded: a client without the seam
-- simply keeps the shipped offset.
---@param ST table
local function register_design_element(ST)
    if type(st.designmode) ~= "table"
        or type(st.designmode.register_element) ~= "function" then
        return
    end
    st.designmode.register_element({
        key = "proc_alerts",
        title = "Proc Alerts",
        get_frame = function()
            return AG.frame
        end,
        ---@param x number
        ---@param y number
        save = function(x, y)
            local db = class_db(ST)
            if type(db) == "table" then
                db.proc_alerts_x = math.floor((tonumber(x) or 0) + 0.5)
                db.proc_alerts_y = math.floor((tonumber(y) or 0) + 0.5)
            end
            AG.place(ST)
        end,
        reset = function()
            local db = class_db(ST)
            if type(db) == "table" then
                db.proc_alerts_x = AG.DEFAULT_X
                db.proc_alerts_y = AG.DEFAULT_Y
            end
            AG.place(ST)
        end,
        enable_path = "proc_alerts_enabled",
        card = { "proc_alerts_enabled", "proc_alert_sound_enabled" },
        settings = { page = "class" },
    })
end

---@param ST table
function AG.init(ST)
    if AG.ready == true then
        return true
    end
    if type(ST) ~= "table" then
        return false
    end
    if type(CreateFrame) ~= "function" or UIParent == nil then
        AG.inert = true
        return false
    end
    local frame = CreateFrame("Frame", addon_name .. "ProcAlertGroup", UIParent)
    frame:SetSize(AG.GROUP_WIDTH, (AG.ROW_HEIGHT + AG.ROW_GAP) * 3 - AG.ROW_GAP)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)
    -- The group frame itself stays SHOWN (a hidden parent hides its children); the
    -- rows carry the visibility and all start hidden, so nothing paints until an
    -- entry opens.
    AG.frame = frame
    local step = AG.ROW_HEIGHT + AG.ROW_GAP
    AG.rows = {
        build_row(frame, "ProcAlertTransient", step * 2),
        build_row(frame, "ProcAlertPersistentTop", step),
        build_row(frame, "ProcAlertPersistentBottom", 0),
    }
    -- A SEPARATE never-hidden driver: OnUpdate does not run on a hidden frame, and
    -- the tick that must hide an expired row cannot live on the row itself.
    local driver = CreateFrame("Frame", addon_name .. "ProcAlertDriver", UIParent)
    driver:SetScript("OnUpdate", function(_, elapsed)
        AG.poll_elapsed = (AG.poll_elapsed or 0) + (elapsed or 0)
        if AG.poll_elapsed < AG.POLL_INTERVAL then
            return
        end
        AG.poll_elapsed = 0
        AG.guarded_update(ST)
    end)
    driver:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_ENTERING_WORLD" then
            AG.place(ST)
            AG.guarded_update(ST)
        end
    end)
    if type(driver.RegisterEvent) == "function" then
        driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
    AG.driver = driver
    AG.ready = true
    register_design_element(ST)
    AG.place(ST)
    AG.guarded_update(ST)
    return true
end
