--=========================================================================================
-- Stance icon: ONE left-side icon for the player's active aspect / stance / seal /
-- shield / form / stealth.
--
-- WHAT IT IS: the reference addon's third aura tier (SuperSwingTimer's
-- FOREVER_STANCE_SPELLS - a single left-side slot beside the bar, reproduced in
-- bench/aura_row_reference_2026-11-08.md section 4.8) ported as our own module. Operator
-- request 2026-11-18: "aspect/stance display on the LEFT side, visible in AND out of
-- combat, secret-safe with an explicit nil|false|string return shape." It covers the
-- five classes that carry such a state: WARRIOR (stances), PALADIN (seals), SHAMAN
-- (shields), DRUID (forms) and ROGUE (stealth). HUNTER is deliberately EXCLUDED - the
-- hunter's existing renderer is hunter_ui.update_aspect_icon, and this module must never
-- create a second hunter icon (S.CLASS_STANCES has no HUNTER row; S.init refuses and
-- S.evaluate answers nil there).
--
-- WHERE IT SITS: one 20x20 icon frame parented to UIParent - NEVER to a swing bar,
-- because the bars' activity gate hides them and this icon must stay visible while they
-- are hidden. It anchors RIGHT of the class's primary-hand anchor_frame at that anchor's
-- LEFT edge, -2 px, vertically centred. The anchor frame is never hidden by the activity
-- gate, so the icon stays visible in and out of combat and follows a drag; the point is
-- re-made only when the anchor frame IDENTITY changes. With NO built primary anchor
-- frame there is no defensible left-side position, so the icon stays HIDDEN until one
-- exists (it never guesses a screen corner) and re-appears as soon as the anchor does.
-- Frame strata / level follow the bars (profile frame_strata / draw_level, defaults
-- MEDIUM and the anchor's level + 1) and are only applied out of combat.
--
-- STATE CONTRACT (the operator's explicit shape; consumers MUST branch on all three):
--   nil    = the client could not answer: no api.UnitAuraRaw / api.is_secret reader, a
--            reader call threw, or every row was restricted and no identity was
--            readable. The icon hides - unknown is not a guess and there is no
--            placeholder face.
--   false  = the scan completed over readable rows and no stance is active. The icon hides.
--   string = the matched stance key (e.g. "battle_stance", "seal_of_command"). Shows.
-- `if state then` conflates nil and false, and string.format("%s", state) throws on the
-- boolean. S.evaluate returns (state, detail); detail is a reused table (S.detail) with
-- { key, spell_id, name, icon, count }, may carry nil fields, and NEVER carries a secret
-- value. The shield keys also paint that count (remaining charges) as a small
-- bottom-right number on the icon when it is readable; a secret, absent or
-- zero count paints nothing - the icon identity alone is the face then, and
-- the stance state itself is unchanged.
--
-- SECRET CONTRACT (WoW Forever / Mainline-code clients; every classic-line client is an
-- exact no-op because issecretvalue is absent there and no value is ever secret):
-- every aura row is read through st.api.UnitAuraRaw - compat.lua's documented
-- eleven-value shape, the ten classic UnitAura values plus the `restricted` flag - and
-- the FULL eleven values are unpacked. Under the secret regime a restricted read is an
-- opaque value whose type() still reports the underlying type while a comparison used
-- as a value test, arithmetic, formatting or TABLE INDEXING with one raises. So:
--   * api.is_secret(value) runs BEFORE any == nil / value test / table key / format /
--     arithmetic. type() itself is safe on a secret (it cannot raise);
--   * a value is never used as a table key until it is BOTH readable and of the expected
--     type: a readable spell id is a number, a readable name is a string;
--   * no string.format, concatenation or comparison is ever run on a secret;
--   * end of list is ONLY "all ten values nil AND restricted == false". A restricted row
--     is opaque, not absent: the scan continues past it and a restricted row above the
--     stance can never truncate the walk;
--   * the answer is false only when at least one row was readable; a scan that saw rows
--     but could read no identity at all answers nil (cannot answer, not "no stance").
-- The icon texture is a plain string from api.GetSpellInfo, resolved lazily per class;
-- an id the client cannot answer yet (cold cache / unknown id) is skipped in the name
-- index, retried once per update, and never painted as a placeholder.
--
-- DRUID FALLBACK: NOT IMPLEMENTED, and that is a decision, not an oversight. The aura
-- walk above is primary for every class (the six classic form auras are player buffs on
-- the branches this repo targets), and the optional _G.GetShapeshiftFormInfo fallback
-- (texture / is_active / is_castable / spell_id for api.GetShapeshiftForm()) is left out
-- because its exact return arity across classic_era / classic_anniversary / classic_titan
-- / origin/forever / live could not be proven offline from this lane: UNVERIFIED. A guard
-- written against a guessed shape would either never match or misclassify a form, and a
-- wrong druid answer is worse than the documented nil. Re-open only with a per-branch
-- source citation or an in-client probe.
--
-- DRIVER: a SEPARATE always-shown driver frame (parented to UIParent, never hidden)
-- owns the events and the failsafe. It must be its own frame: the client does NOT run
-- OnUpdate on a hidden frame, so a driver baked into the icon frame stops exactly when
-- the icon hides - and on TBC (where UNIT_AURA is unreliable; main.lua runs a 0.05 s
-- aura poll for that reason) a stance gained while the icon was hidden would never
-- re-show it. The driver registers UNIT_AURA (player only), UPDATE_SHAPESHIFT_FORM and
-- PLAYER_ENTERING_WORLD always; PLAYER_TALENT_UPDATE / SPELLS_CHANGED only when
-- C_EventUtils.IsEventValid accepts them (a probe that throws registers only the optional
-- pair off, never aborts init). At most one scan per S.SCAN_INTERVAL (0.15 s) from the
-- event path, plus a 1.0 s OnUpdate failsafe so a lost event cannot freeze the icon.
-- Every update runs under the shared st.guard contract (first-throw notice once, counter,
-- quarantine at 25). No protected calls, no secure frames, no parent/strata level changes
-- in combat; creation refuses under InCombatLockdown and main.lua's PLAYER_ENTERING_WORLD
-- retry creates it once combat ends (a module with no frame receives no events of its
-- own).
--=========================================================================================
local addon_name, st = ...

st.stance_icon = st.stance_icon or {}
local S = st.stance_icon

S.ICON_SIZE = 20
S.GAP = 2
S.SCAN_LIMIT = 40
S.SCAN_INTERVAL = 0.15
S.FAILSAFE_INTERVAL = 1.0
S.BORDER_ALPHA = 0.65
S.TEXCOORD_INSET = 0.07
S.COUNT_FONT_SIZE = 11

-- The stance keys whose aura stack count is a remaining-charge count worth
-- painting (bench/audit228_reminders §4): Lightning/Water Shield charges.
-- Earth Shield is deliberately absent - it is a friendly-target maintenance
-- aura (Target21), never a self stance in this module, so no count exists
-- here to paint. Every other key (stances, seals, forms, stealth) paints no
-- count even if its aura row happens to carry a stacks field.
S.COUNT_KEYS = {
    lightning_shield = true,
    water_shield = true,
}

-- The reference stance tier (bench/aura_row_reference_2026-11-08.md section 4.8): class
-- token -> { [spell id] = state key }. Every rank of a spell family collapses onto ONE
-- key; the key is this module's public state string and the label lives in KEY_LABELS.
-- HUNTER is absent on purpose (see the header).
S.CLASS_STANCES = {
    WARRIOR = {
        [2457] = "battle_stance",
        [71] = "defensive_stance",
        [2458] = "berserker_stance",
    },
    PALADIN = {
        -- Seal of Command r1-r5
        [20920] = "seal_of_command",
        [20919] = "seal_of_command",
        [20918] = "seal_of_command",
        [20915] = "seal_of_command",
        [20375] = "seal_of_command",
        -- Seal of Fury (Forever ability + triggered buff ranks)
        [1311649] = "seal_of_fury",
        [1311656] = "seal_of_fury",
        [1311647] = "seal_of_fury",
        [20423] = "seal_of_fury",
        [20422] = "seal_of_fury",
        [20421] = "seal_of_fury",
        [20419] = "seal_of_fury",
        [20163] = "seal_of_fury",
        -- Seal of the Crusader r1-r6
        [20308] = "seal_of_the_crusader",
        [20307] = "seal_of_the_crusader",
        [20306] = "seal_of_the_crusader",
        [20305] = "seal_of_the_crusader",
        [20162] = "seal_of_the_crusader",
        [21082] = "seal_of_the_crusader",
        -- Seal of Righteousness r1-r8 + the two extra ids the reference tracks
        [20293] = "seal_of_righteousness",
        [20292] = "seal_of_righteousness",
        [20291] = "seal_of_righteousness",
        [20290] = "seal_of_righteousness",
        [20289] = "seal_of_righteousness",
        [20288] = "seal_of_righteousness",
        [20287] = "seal_of_righteousness",
        [21084] = "seal_of_righteousness",
        [20154] = "seal_of_righteousness",
        -- Seal of Wisdom r1-r3
        [20357] = "seal_of_wisdom",
        [20356] = "seal_of_wisdom",
        [20166] = "seal_of_wisdom",
        -- Seal of Light r1-r3 (+ the r4 id the reference tracks)
        [20349] = "seal_of_light",
        [20348] = "seal_of_light",
        [20347] = "seal_of_light",
        -- Seal of Justice r1-r2
        [20165] = "seal_of_justice",
        [20164] = "seal_of_justice",
    },
    SHAMAN = {
        -- Lightning Shield r1-r7 (the count is the remaining charge count)
        [10432] = "lightning_shield",
        [10431] = "lightning_shield",
        [8134] = "lightning_shield",
        [945] = "lightning_shield",
        [905] = "lightning_shield",
        [325] = "lightning_shield",
        [324] = "lightning_shield",
        -- Water Shield joins below: its id is family-split (52127 is ABSENT from
        -- Forever DB2 SpellName 1.60.1.71091; Forever answers 408510 instead).
    },
    DRUID = {
        [9634] = "dire_bear_form",
        [5487] = "bear_form",
        [768] = "cat_form",
        [24858] = "moonkin_form",
        [783] = "travel_form",
        [1066] = "aquatic_form",
    },
    ROGUE = {
        -- Stealth r1-r4
        [1787] = "stealth",
        [1786] = "stealth",
        [1785] = "stealth",
        [1784] = "stealth",
    },
}

-- Water Shield (shaman): family-split id. Classic answers 52127; Forever DB2
-- SpellName 1.60.1.71091 has NO 52127 row and names 408510 "Water Shield"
-- (600 s) - the same id the guide probes (FG.SPELLS.WATER_SHIELD). compat.lua
-- sets st.family at load (TOC line 26, before this module at line 64); an unset
-- family reads as classic, preserving the historical bucket off-client.
if st and st.family == "FOREVER" then
    S.CLASS_STANCES.SHAMAN[408510] = "water_shield"
else
    S.CLASS_STANCES.SHAMAN[52127] = "water_shield"
end

-- The user-facing label per state key (the report's id provenance table, the options
-- copy and a future tooltip all read this one source).
S.KEY_LABELS = {
    battle_stance = "Battle Stance",
    defensive_stance = "Defensive Stance",
    berserker_stance = "Berserker Stance",
    seal_of_command = "Seal of Command",
    seal_of_fury = "Seal of Fury",
    seal_of_the_crusader = "Seal of the Crusader",
    seal_of_righteousness = "Seal of Righteousness",
    seal_of_wisdom = "Seal of Wisdom",
    seal_of_light = "Seal of Light",
    seal_of_justice = "Seal of Justice",
    lightning_shield = "Lightning Shield",
    water_shield = "Water Shield",
    dire_bear_form = "Dire Bear Form",
    bear_form = "Bear Form",
    cat_form = "Cat Form",
    moonkin_form = "Moonkin Form",
    travel_form = "Travel Form",
    aquatic_form = "Aquatic Form",
    stealth = "Stealth",
}

-- The classes this module renders for. HUNTER is not one of them (its own renderer
-- owns the hunter aspect icon).
S.SUPPORTED = {
    WARRIOR = true,
    PALADIN = true,
    SHAMAN = true,
    DRUID = true,
    ROGUE = true,
}

-- Module state: S.ready / S.frame are the public pair. S.detail is the reused detail
-- table, S.lookups the lazily resolved name/texture index per class.
S.ready = false
S.frame = nil
S.detail = nil
S.lookups = nil
-- Observe-only published face (diag expansion P2): last_state is the last
-- S.update outcome ("off" | "unanchored" | "none" | "unknown" | a stance/stage
-- key) and last_count its readable stack count (nil = unreadable/none). Written
-- only by S.update's existing transitions above; diag reads them, never writes.
S.last_state = nil
S.last_count = nil
S.last_tick_at = nil

-- The guard's chat label (guard.lua owns the contract; a sandbox without it is fine).
if type(st.guard) == "table" and type(st.guard.label) == "function" then
    st.guard.label("stance_icon", "Stance icon")
end

--=========================================================================================
-- Pure helpers (frameless; exercised by tests/stance_icon_state.lua without a client)
--=========================================================================================

-- True when one aura field is present: a secret is opaque (so it IS a field) and must
-- only ever be inspected through api.is_secret, never compared to nil.
---@param api table
---@param value table|string|number|boolean|nil
local function field_present(api, value)
    if api.is_secret(value) then
        return true
    end
    return value ~= nil
end

-- True only when the row is the documented end of list: all ten values nil AND the
-- restricted flag is not set. A restricted row is opaque, never absent.
---@param api table
---@param name table|string|number|boolean|nil
---@param icon table|string|number|boolean|nil
---@param count table|string|number|boolean|nil
---@param dispel table|string|number|boolean|nil
---@param duration table|string|number|boolean|nil
---@param expiration table|string|number|boolean|nil
---@param source table|string|number|boolean|nil
---@param stealable table|string|number|boolean|nil
---@param nameplate table|string|number|boolean|nil
---@param spell_id table|string|number|boolean|nil
---@return boolean
local function row_is_absent(api, name, icon, count, dispel, duration, expiration, source,
    stealable, nameplate, spell_id)
    return not field_present(api, name)
        and not field_present(api, icon)
        and not field_present(api, count)
        and not field_present(api, dispel)
        and not field_present(api, duration)
        and not field_present(api, expiration)
        and not field_present(api, source)
        and not field_present(api, stealable)
        and not field_present(api, nameplate)
        and not field_present(api, spell_id)
end

-- The completed-scan answer: false once at least one row was readable (the walk really
-- covered the list), nil when rows existed but none could be identified, false for a
-- fully empty list (the client answered "no auras").
---@param readable_rows number
---@param saw_row boolean
---@return boolean?
local function scan_answer(readable_rows, saw_row)
    if readable_rows > 0 then
        return false
    end
    if saw_row then
        return nil
    end
    return false
end

--=========================================================================================
-- Lazy spell data (name + icon per reference id)
--=========================================================================================
-- The first pass for a class resolves every id; every later pass retries ONE unresolved
-- id per update, so a cold cache or an id this client cannot answer never becomes a
-- GetSpellInfo loop. A resolve never throws into the aura path (the shim is pcalled), and
-- a secret name/icon is "no answer yet", never a table key or a texture.

---@param lookup table
---@param resolve_all boolean
function S.resolve_ids(lookup, resolve_all)
    ---@type STApi
    local api = rawget(st, "api")
    if type(api) ~= "table" or type(api.GetSpellInfo) ~= "function" then
        return
    end
    local is_secret = api.is_secret
    local pending = lookup.pending
    local attempts = resolve_all and #pending or 1
    for _ = 1, attempts do
        if #pending == 0 then
            break
        end
        local spell_id = pending[1]
        local ok, name, _, icon = pcall(api.GetSpellInfo, spell_id)
        local resolved = false
        if ok and type(name) == "string"
            and (type(is_secret) ~= "function" or not is_secret(name)) then
            lookup.names[name] = spell_id
            lookup.names_by_id[spell_id] = name
            if (type(icon) == "string" or type(icon) == "number") and (type(is_secret) ~= "function" or not is_secret(icon)) then
                lookup.textures[spell_id] = icon
                resolved = true
            end
        end
        if resolved then
            table.remove(pending, 1)
        elseif resolve_all then
            -- One full pass only: rotate the unresolved id to the back and move on.
            table.remove(pending, 1)
            pending[#pending + 1] = spell_id
        else
            -- The bounded retry: one id per update. Rotate the unanswered id to the back
            -- so a permanently unresolvable id cannot starve the rest of the queue.
            table.remove(pending, 1)
            pending[#pending + 1] = spell_id
            return
        end
    end
    if #pending == 0 then
        lookup.complete = true
    end
end

-- The per-class lookup, built on first use. Frameless: tests can call this directly.
---@param class string
function S.ensure_lookup(class)
    local lookups = S.lookups
    if lookups == nil then
        lookups = {}
        S.lookups = lookups
    end
    local lookup = lookups[class]
    if lookup == nil then
        lookup = {
            names = {},
            names_by_id = {},
            textures = {},
            pending = {},
            complete = false,
        }
        lookups[class] = lookup
        local stances = S.CLASS_STANCES[class]
        if type(stances) == "table" then
            for spell_id in pairs(stances) do
                lookup.pending[#lookup.pending + 1] = spell_id
            end
            table.sort(lookup.pending)
        else
            lookup.complete = true
        end
        S.resolve_ids(lookup, true)
    elseif not lookup.complete then
        S.resolve_ids(lookup, false)
    end
    return lookup
end

--=========================================================================================
-- evaluate: the secret-safe aura walk (the state contract's source of truth)
--=========================================================================================

-- Returns state, detail. READ-ONLY: it never touches a frame and never writes the
-- profile. See the header for the nil | false | string contract; detail is the reused
-- S.detail table on a match and nil otherwise.
---@param ST ST?
---@return false|string|nil, table?
function S.evaluate(ST)
    if type(ST) ~= "table" then
        return nil, nil
    end
    local class = ST.player_class
    if type(class) ~= "string" then
        return nil, nil
    end
    local stances = S.CLASS_STANCES[class]
    if type(stances) ~= "table" then
        -- Unsupported class (HUNTER and every class without a stance state): nothing to
        -- answer and no frame is ever created for them.
        return nil, nil
    end
    ---@type STApi
    local api = rawget(st, "api")
    if type(api) ~= "table" or type(api.UnitAuraRaw) ~= "function"
        or type(api.is_secret) ~= "function" then
        return nil, nil
    end
    local lookup = S.ensure_lookup(class)
    local readable_rows = 0
    local saw_row = false
    for index = 1, S.SCAN_LIMIT do
        -- The documented eleven-value shape: ten aura values + the restricted flag. The
        -- full unpack is deliberate - a shorter name list would shift spell_id into the
        -- flag's slot on a reader that returns the flag.
        local ok, name, icon, count, dispel, duration, expiration, source,
            stealable, nameplate, spell_id, restricted =
            pcall(api.UnitAuraRaw, "player", index, "HELPFUL")
        if not ok then
            -- A reader that throws cannot answer: nil, never "no stance".
            return nil, nil
        end
        if restricted ~= true
            and row_is_absent(api, name, icon, count, dispel, duration, expiration,
                source, stealable, nameplate, spell_id) then
            -- End of list: all ten values nil and the row is not restricted.
            return scan_answer(readable_rows, saw_row), nil
        end
        saw_row = true
        -- Identity match: id first (numeric, localized-safe), then the client's own name.
        -- A secret is never used as a table key: is_secret runs BEFORE the type branch
        -- that indexes a table.
        local matched_key, matched_id, matched_name
        if type(spell_id) == "number" and not api.is_secret(spell_id) then
            ---@cast spell_id number
            matched_key = stances[spell_id]
            if matched_key ~= nil then
                matched_id = spell_id
            end
        end
        if matched_key == nil and type(name) == "string" and not api.is_secret(name) then
            ---@cast name string
            local id_for_name = lookup.names[name]
            if id_for_name ~= nil then
                local key_for_name = stances[id_for_name]
                if key_for_name ~= nil then
                    matched_key = key_for_name
                    matched_id = id_for_name
                    matched_name = name
                end
            end
        end
        if matched_key ~= nil then
            local detail = S.detail
            if detail == nil then
                detail = {}
                S.detail = detail
            end
            detail.key = matched_key
            detail.spell_id = matched_id
            detail.name = matched_name
                or (matched_id ~= nil and lookup.names_by_id[matched_id] or nil)
            detail.icon = matched_id ~= nil and lookup.textures[matched_id] or nil
            local readable_count = type(count) == "number" and not api.is_secret(count)
            detail.count = readable_count and count or nil
            return matched_key, detail
        end
        -- A row we could actually read (even without a match) proves the scan reached the
        -- list rather than being blocked out of it.
        if (type(spell_id) == "number" and not api.is_secret(spell_id))
            or (type(name) == "string" and not api.is_secret(name)) then
            readable_rows = readable_rows + 1
        end
    end
    -- The walk was capped, not completed; the same answer rule applies.
    return scan_answer(readable_rows, saw_row), nil
end

--=========================================================================================
-- Frame, placement and paint
--=========================================================================================

local function hide()
    local frame = S.frame
    if frame ~= nil and frame:IsShown() then
        frame:Hide()
    end
end

-- The primary-hand anchor: the mainhand anchor frame when the hand is built, else the
-- ranged one. The anchor frame is never hidden by the activity gate, which is what keeps
-- this icon visible out of combat.
---@param ST table
---@return table?
local function primary_anchor(ST)
    local mainhand = ST.mainhand
    local anchor = type(mainhand) == "table" and mainhand.anchor_frame or nil
    if anchor == nil then
        local ranged = ST.ranged
        anchor = type(ranged) == "table" and ranged.anchor_frame or nil
    end
    return anchor
end

-- Point/strata/level. The point is re-made only when the anchor frame IDENTITY changes
-- (the relative point makes a drag follow for free); strata/level only out of combat.
-- Returns TRUE only when a primary anchor exists: with none there is no defensible
-- left-side position, so the caller hides the icon and never guesses a screen corner.
---@param ST table
function S.place(ST)
    local frame = S.frame
    if frame == nil then
        return false
    end
    local anchor = primary_anchor(ST)
    if anchor ~= S.anchor then
        S.anchor = anchor
        frame:ClearAllPoints()
        if anchor ~= nil then
            frame:SetPoint("RIGHT", anchor, "LEFT", -S.GAP, 0)
        end
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return anchor ~= nil
    end
    local profile = type(ST.get_profile_table) == "function" and ST:get_profile_table() or nil
    local strata = type(profile) == "table" and profile.frame_strata or nil
    if type(strata) ~= "string" then
        strata = "MEDIUM"
    end
    if S.last_strata ~= strata then
        S.last_strata = strata
        frame:SetFrameStrata(strata)
    end
    local level
    if type(profile) == "table" and type(profile.draw_level) == "number" then
        level = profile.draw_level + 1
    elseif anchor ~= nil and type(anchor.GetFrameLevel) == "function" then
        level = (anchor:GetFrameLevel() or 0) + 1
    end
    if type(level) == "number" and S.last_level ~= level then
        S.last_level = level
        frame:SetFrameLevel(level)
    end
    return anchor ~= nil
end

-- Paint the shield charge count onto the icon's count text, when there is one
-- to paint. evaluate already secret-guards the count into detail.count (a
-- plain number or nil); this re-guards before any formatting so a future
-- caller handing paint a raw detail can never format a secret or fake a 0:
-- only a shield key with a readable count >= 1 paints, everything else
-- clears the text. Change-detected like the texture (S.last_count_text), so
-- a stale count can never survive a transition to secret/absent/non-shield.
---@param detail table?
local function paint_count(detail)
    local frame = S.frame
    local text = frame ~= nil and frame.count_text or nil
    if text == nil then
        return
    end
    local want = nil
    if type(detail) == "table" and S.COUNT_KEYS[detail.key] == true then
        local count = detail.count
        -- Secret ordering mirrors evaluate: type, then is_secret, and only
        -- then arithmetic on the number.
        ---@type STApi
        local api = type(count) == "number" and rawget(st, "api") or nil
        if type(count) == "number"
            and not (type(api) == "table" and type(api.is_secret) == "function"
                and api.is_secret(count) == true)
            and count == count and count >= 1 then
            want = tostring(math.floor(count))
        end
    end
    if want == S.last_count_text then
        return
    end
    S.last_count_text = want
    if want == nil then
        if type(text.SetText) == "function" then
            text:SetText("")
        end
        if type(text.Hide) == "function" then
            text:Hide()
        end
    else
        if type(text.SetText) == "function" then
            text:SetText(want)
        end
        if type(text.Show) == "function" then
            text:Show()
        end
    end
end

-- Paint a matched detail. A key without a resolved texture is reported by evaluate but
-- never painted as a placeholder: the icon stays hidden until the client answers the
-- spell data (the lazy resolve retries once per update).
---@param detail table?
local function paint(detail)
    local frame = S.frame
    if frame == nil then
        return false
    end
    local texture = type(detail) == "table" and detail.icon or nil
    if type(texture) ~= "string" and type(texture) ~= "number" then
        hide()
        return false
    end
    if S.last_texture ~= texture then
        S.last_texture = texture
        frame.tex:SetTexture(texture)
    end
    paint_count(detail)
    if not frame:IsShown() then
        frame:Show()
    end
    return true
end

-- One refresh: the toggle gate, the placement, the aura walk, then the paint/hide. The
-- toggle is nil-safe: only an explicit false hides (a profile written before the key
-- existed reads exactly like a fresh one). Answers the evaluated state value when it
-- renders, and nil when it cannot render at all - no frame, the toggle is off, or no
-- primary anchor frame exists (S.evaluate stays the state source for that case).
---@param ST table
function S.update(ST)
    local frame = S.frame
    if frame == nil then
        return nil
    end
    if type(ST) ~= "table" then
        return nil
    end
    local class_db = type(ST.get_class_table) == "function" and ST:get_class_table() or nil
    if type(class_db) == "table" and class_db.stance_icon_enabled == false then
        -- Observe-only published state (diag expansion P2): the last evaluated
        -- face plus its readable stack count, written at the same transitions
        -- S.update already makes. Diag reads these two fields only - never
        -- S.detail alone (a stale detail survives a nil evaluate, trap T12).
        S.last_state = "off"
        S.last_count = nil
        hide()
        return nil
    end
    local anchored = S.place(ST)
    if not anchored then
        -- No built primary anchor frame (the swing bars are not built yet): there is no
        -- left-side position to use, so hide instead of guessing a screen corner. The
        -- always-shown driver re-runs this as soon as the anchor exists.
        S.last_state = "unanchored"
        S.last_count = nil
        hide()
        return nil
    end
    local state, detail = S.evaluate(ST)
    if type(state) ~= "string" then
        -- nil (cannot answer) and false (no stance) stay distinct faces; the
        -- count clears with the state (a stale count beside "none" would lie).
        S.last_state = state == false and "none" or "unknown"
        S.last_count = nil
        hide()
        return state
    end
    S.last_state = state
    local readable_count = type(detail) == "table" and detail.count or nil
    if type(readable_count) == "number" then
        ---@type STApi
        local api = rawget(st, "api")
        if type(api) == "table" and type(api.is_secret) == "function"
            and api.is_secret(readable_count) then
            readable_count = nil
        end
    end
    S.last_count = readable_count
    paint(detail)
    return state
end

--=========================================================================================
-- Driver: throttled events + the 1.0 s failsafe
--=========================================================================================

-- The throttled entry the driver and the options setter use. At most one scan per
-- S.SCAN_INTERVAL; a client without api.get_time degrades to "no throttle" rather than
-- skipping refreshes. Always runs under the shared guard.
---@param ST table
function S.guarded_update(ST)
    if type(ST) ~= "table" then
        return nil
    end
    local ok, state
    if type(st.guard) == "table" and type(st.guard.run) == "function" then
        ok, state = st.guard.run(ST, "stance_icon:update", S.update, ST)
    else
        ok, state = pcall(S.update, ST)
    end
    if ok then
        return state
    end
    return nil
end

---@param ST table
function S.request(ST)
    local now
    ---@type STApi
    local api = rawget(st, "api")
    if type(api) == "table" and type(api.get_time) == "function" then
        local ok, value = pcall(api.get_time)
        if ok and type(value) == "number" then
            now = value
        end
    end
    if now ~= nil and S.next_scan_at ~= nil and now < S.next_scan_at then
        return nil
    end
    if now ~= nil then
        S.next_scan_at = now + S.SCAN_INTERVAL
        -- Driver stamp (diag expansion P1 residual 3 polish): diag's drv line
        -- prefers last_tick_at over the derived next_scan_at stamp.
        S.last_tick_at = now
    end
    return S.guarded_update(ST)
end

-- Register the driver events. The three core events exist on every targeted client and
-- are registered directly; the two optional ones (talent / spellbook changes) register
-- only when a present C_EventUtils.IsEventValid accepts them - a probe-less classic
-- client keeps them (the house pattern), a throwing probe drops only the optional pair
-- instead of aborting init.
local STANCE_EVENTS = { "UNIT_AURA", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }
local STANCE_OPTIONAL_EVENTS = { "PLAYER_TALENT_UPDATE", "SPELLS_CHANGED" }

---@param frame table
---@param ST table
function S.register_events(frame, ST)
    ---@param event string
    ---@param optional boolean
    local function register(event, optional)
        if optional and type(C_EventUtils) == "table"
            and type(C_EventUtils.IsEventValid) == "function" then
            local ok, answer = pcall(C_EventUtils.IsEventValid, event)
            if not ok or answer ~= true then
                return
            end
        end
        frame:RegisterEvent(event)
    end
    for i = 1, #STANCE_EVENTS do
        register(STANCE_EVENTS[i], false)
    end
    for i = 1, #STANCE_OPTIONAL_EVENTS do
        register(STANCE_OPTIONAL_EVENTS[i], true)
    end
    frame:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_AURA" then
            if unit ~= "player" then
                return
            end
            S.request(ST)
            return
        end
        if event == "PLAYER_ENTERING_WORLD" then
            -- The recovery shape: finish a creation that was refused earlier. (A module
            -- with no frame receives no events; main.lua's world-entry retry is the
            -- documented recovery for that case.)
            if S.ready ~= true then
                S.init(ST)
            end
            S.request(ST)
            return
        end
        S.request(ST)
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        S.failsafe_elapsed = (S.failsafe_elapsed or 0) + (elapsed or 0)
        if S.failsafe_elapsed < S.FAILSAFE_INTERVAL then
            return
        end
        S.failsafe_elapsed = 0
        if S.ready ~= true then
            S.init(ST)
            return
        end
        S.request(ST)
    end)
end

--=========================================================================================
-- Init
--=========================================================================================

-- Build the icon frame, its driver and its event handlers once. Refuses under
-- InCombatLockdown (main.lua retries at world entry), for an unsupported class (HUNTER in
-- particular: no second hunter icon) and without CreateFrame/UIParent. Idempotent: a
-- second call after a successful init is a true no-op.
---@param ST table
function S.init(ST)
    if S.ready == true then
        return true
    end
    if type(ST) ~= "table" then
        return false
    end
    local class = ST.player_class
    if type(class) ~= "string" or S.SUPPORTED[class] ~= true then
        return false
    end
    if type(InCombatLockdown) == "function" and InCombatLockdown() then
        return false
    end
    local frame = S.frame
    if frame == nil then
        if type(CreateFrame) ~= "function" or UIParent == nil then
            S.inert = true
            return false
        end
        frame = CreateFrame("Frame", addon_name .. "StanceIcon", UIParent)
        frame:SetSize(S.ICON_SIZE, S.ICON_SIZE)
        frame:EnableMouse(false)
        frame.tex = frame:CreateTexture(nil, "ARTWORK")
        frame.tex:SetAllPoints(frame)
        frame.tex:SetTexCoord(S.TEXCOORD_INSET, 1 - S.TEXCOORD_INSET,
            S.TEXCOORD_INSET, 1 - S.TEXCOORD_INSET)
        frame.border = frame:CreateTexture(nil, "OVERLAY")
        frame.border:SetDrawLayer("OVERLAY", -1)
        frame.border:SetColorTexture(0, 0, 0, S.BORDER_ALPHA)
        frame.border:SetPoint("TOPLEFT", frame, "TOPLEFT", -1, 1)
        frame.border:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)
        -- Shield charge count text (bottom-right, the aura rows' application
        -- count convention). Guarded creation: a client/sandbox without
        -- CreateFontString simply gets no count face - the icon identity
        -- still paints (paint_count is a no-op without frame.count_text).
        if type(frame.CreateFontString) == "function" then
            local ok_count, count_text = pcall(function()
                local text = (frame --[[@as Frame]]):CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                ---@type string?
                local font = rawget(_G, "STANDARD_TEXT_FONT")
                if type(font) ~= "string" or font == "" then
                    font = "Fonts\\FRIZQT__.TTF"
                end
                if type(text.SetFont) == "function" then
                    ---@cast font string
                    text:SetFont(font, S.COUNT_FONT_SIZE, "OUTLINE")
                end
                if type(text.SetTextColor) == "function" then
                    text:SetTextColor(1.0, 0.92, 0.25, 1.0)
                end
                if type(text.SetShadowColor) == "function" then
                    text:SetShadowColor(0, 0, 0, 1)
                end
                if type(text.SetShadowOffset) == "function" then
                    text:SetShadowOffset(1, -1)
                end
                text:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
                if type(text.SetJustifyH) == "function" then
                    text:SetJustifyH("RIGHT")
                end
                if type(text.SetText) == "function" then
                    text:SetText("")
                end
                if type(text.Hide) == "function" then
                    text:Hide()
                end
                return text
            end)
            if ok_count and count_text ~= nil then
                frame.count_text = count_text
            end
        end
        frame:Hide()
        S.frame = frame
    end
    local driver = S.driver
    if driver == nil then
        -- A SEPARATE, never-hidden driver: OnUpdate does not run on a hidden frame, so
        -- the failsafe must live on a frame that the icon's own show/hide cannot hide.
        driver = CreateFrame("Frame", addon_name .. "StanceIconDriver", UIParent)
        S.driver = driver
    end
    S.register_events(driver, ST)
    S.ready = true
    S.update(ST)
    return true
end
