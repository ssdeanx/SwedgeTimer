-- tests/forever_hud_templates_state.lua: pins the Forever HUD layout presets
-- (ST.<CLASS>.HUD_TEMPLATES_FOREVER, config_presets.lua) against the Forever slot set
-- (st.forever_guide.get_hud_slots, forever_guide.lua) - the ONE authority for which
-- icons the Forever HUD draws.
--
-- Why the Forever client needs its own presets: the classic tables (HUD_TEMPLATES) name
-- classic-only spells (Kill Command, Cold Blood, Bestial Wrath...). On Forever the option
-- writer used to resolve them through the family-aware hud_forever_show_<key> namespace,
-- so it wrote keys for icons that do not exist there and could never hide the Forever-only
-- icons (holy_strike, sor, sotc, rf...). The Forever presets are keyed on the Forever slot
-- set itself, so a pick really curates the row.
--
-- What is pinned here, per Forever class:
--   1. exactly three presets (core / full / minimal), each with a label;
--   2. each preset toggles EVERY Forever HUD key explicitly, true or false - the
--      "switching a preset never leaves a stale slot on" contract (a key missing from a
--      preset would inherit its previous value);
--   3. `full` is every icon on, both trinkets included;
--   4. `core` is exactly the evaluator-derived vocabulary: the HUD slots whose spell the
--      Forever evaluator can actually return (an action with no HUD icon would be a cue
--      that cannot be tracked; a core slot the evaluator never calls would be dead weight).
--      The expected list is an INDEPENDENT copy here, so either side drifting fails;
--   5. `minimal` is the first five core slots in the HUD's own declaration order;
--   6. the geometry fields (size / spacing / orientation / match-bar-width) match the
--      classic preset shapes they were modelled on;
--   7. the classic HUD_TEMPLATES tables are untouched (they still carry classic-only keys,
--      so the Forever presets did not overwrite the legacy sets);
--   8. a class with no Forever set (MAGE) has no HUD_TEMPLATES_FOREVER at all, so the
--      options helper falls back to the classic table there.
--
-- Plain Lua 5.1, no WoW client needed. Run from the repo root:
-- lua5.1 tests/forever_hud_templates_state.lua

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

-- The expected evaluator vocabulary per Forever class, as Main HUD slot keys after
-- Wave 2 de-bloat (defensives, traps, totems, shouts, seals, and upkeep moved to
-- Utility HUD / Class Tools HUD / stance-aspect icons; kept in `full`).
local EXPECTED_CORE = {
    HUNTER = {
        "raptor", "strider_kick", "mongoose_bite", "arcane",
        "multi", "wing_clip", "aimed", "sniper",
        "volley", "rapid_fire",
    },
    WARRIOR = {
        "rend", "op", "ms", "bt", "ww", "execute", "slam",
        "revenge", "shield_slam", "shield_block", "hamstring", "cleave",
        "spearing_strike",
    },
    PALADIN = {
        "holy_strike", "judge", "consecration", "exorcism", "how",
        "holy_shock", "holy_shield",
    },
    ROGUE = {
        "ss", "eviscerate", "rupture", "mutilate", "hemo", "backstab",
        "riposte", "envenom", "death_mark", "garrote", "shank", "vanish",
    },
    DRUID = {
        "maul", "swipe", "claw", "shred", "rip",
        "bite", "lacerate", "primal_bite", "rake", "ravage", "shifting_power",
        "moonfire", "insect_swarm", "starfire", "wrath", "hurricane",
    },
    SHAMAN = {
        "flameshock", "stormstrike", "earthshock", "firenova", "weave",
        "chain_lightning", "windfury_totem",
    },
}

-- Keys intentionally offloaded from Forever core to the Side HUDs / stance-aspect icons.
local DEBLOATED_KEYS = {
    HUNTER  = { "serpent", "immolation_trap", "explosive_trap", "hawk", "aspect_hawk", "hunters_mark" },
    WARRIOR = { "sunder", "shield_wall", "last_stand", "demo_shout", "thunder_clap", "battle_shout", "hs" },
    PALADIN = { "divine_favor", "sor", "soc", "sof", "rf" },
    ROGUE   = { "expose", "snd" },
    DRUID   = { "barkskin", "frenzied_regen", "enrage", "demo_roar", "faerie_fire", "innervate" },
    SHAMAN  = { "searing", "strength_of_earth", "lightningshield", "watershield", "elemental_mastery" },
}

-- Actions intentionally covered by the class's dedicated stance/aspect icon rather
-- than Main HUD `core` or the two Side HUDs.
local STANCE_COVERED = {
    HUNTER = { aspect_hawk = true },
    SHAMAN = { lightningshield = true, watershield = true },
}

-- Actions whose cue is carried by the guide frame's own slot icon
-- (forever_guide.get_guide_slots) rather than a Main HUD icon: Heroic Strike
-- has no cooldown to track (next-swing queue, off the GCD), so its Main HUD
-- icon shipped off (hud_forever_show_hs = false, core/minimal false); the
-- evaluator's hs action still cues on the guide frame and the queued state
-- still tints the mainhand bar.
local GUIDE_COVERED = {
    WARRIOR = { hs = true },
}

-- A couple of classic-only slot keys per class: the legacy presets must still carry them,
-- which proves the Forever presets are a separate table, not a rewrite of the old one.
local CLASSIC_ONLY_KEY = {
    HUNTER = "steady",
    WARRIOR = "bladestorm",
    PALADIN = "judgement",
    ROGUE = "coldblood",
    DRUID = "mangle",
    SHAMAN = "coe",
}

-- Sandbox: config_presets.lua creates the ST.<CLASS> default tables (main.lua normally
-- creates the class rows first, TOC order), forever_guide.lua provides the Main HUD
-- slots, and utility_hud.lua + class_tools_hud.lua provide the Side HUD slots.
local st = {
    debug = false,
    utils = { print_msg = function() end, apply_font = function() end, fetch_font_path = function() end },
    guard = { label = function() end },
    family = "FOREVER",
    api = { get_class_color_table = function(_, alpha) return { 1, 2, 3, alpha or 1 } end },
}
local ST = {}
for _, cls in ipairs({ "DEATHKNIGHT", "DRUID", "HUNTER", "MAGE", "PALADIN",
    "PRIEST", "ROGUE", "SHAMAN", "WARLOCK", "WARRIOR" }) do
    ST[cls] = {}
end
local env = setmetatable({}, { __index = _G })
env._G = env
env.LibStub = function(major)
    if major == "AceAddon-3.0" then
        return { GetAddon = function() return ST end }
    end
    return {}
end
env.canaccessvalue = function() return true end
env.canaccessallvalues = function() return true end

for _, path in ipairs({ "config_presets.lua", "forever_guide.lua", "utility_hud.lua", "class_tools_hud.lua", "aura_icons.lua" }) do
    local chunk = assert(loadfile(ROOT .. path))
    setfenv(chunk, env)
    local ok, err = pcall(chunk, "SwedgeTimer", st)
    if not ok then
        print("FAIL  " .. path .. " does not load: " .. tostring(err))
        print(string.format("\n%d checks, %d failed", checks, failures + 1))
        os.exit(1)
    end
end

local fg = st.forever_guide
check(type(fg) == "table" and type(fg.get_hud_slots) == "function",
    "forever_guide.lua exposes get_hud_slots")

local FAMILIES = { "HUNTER", "WARRIOR", "PALADIN", "ROGUE", "DRUID", "SHAMAN" }

-- Exact SHOWN-set equality: a preset lists every Forever key with an explicit boolean,
-- so the pinned contract is "exactly these keys read true, every other key reads false".
local function same_slots(got, want_shown, label)
    if type(got) ~= "table" then
        check(false, label .. ": slots is a table")
        return
    end
    local shown = {}
    for key, show in pairs(got) do
        if type(show) ~= "boolean" then
            check(false, label .. ": " .. tostring(key) .. " is an explicit boolean")
        end
        if show == true then
            shown[#shown + 1] = key
        end
    end
    table.sort(shown)
    local want = {}
    for key in pairs(want_shown) do want[#want + 1] = key end
    table.sort(want)
    eq(table.concat(shown, ","), table.concat(want, ","), label .. ": shown slot set")
    for key in pairs(got) do
        local is_hud_key = false
        for _, w in ipairs(want) do
            if w == key then is_hud_key = true end
        end
        if not is_hud_key and got[key] == true then
            check(false, label .. ": unexpected shown key " .. tostring(key))
        end
    end
end

for _, cls in ipairs(FAMILIES) do
    local class_tbl = ST[cls]
    local presets = class_tbl and class_tbl.HUD_TEMPLATES_FOREVER
    check(type(presets) == "table", cls .. ": HUD_TEMPLATES_FOREVER exists")
    if type(presets) == "table" then
        -- 1. exactly the three presets, each labelled
        local ids = {}
        for id in pairs(presets) do ids[#ids + 1] = id end
        table.sort(ids)
        eq(table.concat(ids, ","), "core,full,minimal", cls .. ": exactly core/full/minimal")
        for _, id in ipairs({ "core", "full", "minimal" }) do
            local tmpl = presets[id]
            check(type(tmpl) == "table", cls .. "." .. id .. ": preset is a table")
            check(type(tmpl.label) == "string" and tmpl.label ~= "",
                cls .. "." .. id .. ": preset has a label")
        end

        -- The Forever slot set for this class, in the HUD's own declaration order.
        local slots = fg.get_hud_slots(cls)
        check(type(slots) == "table" and #slots > 3, cls .. ": get_hud_slots answers")
        local order = {}
        local full_want, core_want, minimal_want = {}, {}, {}
        for i = 1, #(slots or {}) do
            local key = slots[i].key
            order[i] = key
            full_want[key] = true
        end
        for _, key in ipairs(EXPECTED_CORE[cls] or {}) do
            core_want[key] = true
        end
        for i = 1, math.min(5, #(EXPECTED_CORE[cls] or {})) do
            minimal_want[EXPECTED_CORE[cls][i]] = true
        end

        -- 2/3/4/5: every preset toggles every icon, full = all, core = vocabulary,
        -- minimal = the first five core slots.
        for _, id in ipairs({ "core", "full", "minimal" }) do
            for i = 1, #order do
                if presets[id].slots == nil or presets[id].slots[order[i]] == nil then
                    check(false, cls .. "." .. id .. ": every Forever icon is toggled (" .. order[i] .. ")")
                end
            end
        end
        same_slots(presets.full.slots, full_want, cls .. ".full")
        same_slots(presets.core.slots, core_want, cls .. ".core")
        same_slots(presets.minimal.slots, minimal_want, cls .. ".minimal")

        -- 6. geometry shapes (core 36, full 36 + match width, minimal 28)
        eq(presets.core.hud_icon_size, 36, cls .. ".core: icon size")
        eq(presets.hud_spacing, nil, cls .. ": no accidental top-level spacing")
        eq(presets.core.hud_spacing, 2, cls .. ".core: spacing")
        eq(presets.core.hud_orientation, "horizontal", cls .. ".core: orientation")
        eq(presets.core.hud_match_bar_width, false, cls .. ".core: match bar width")
        eq(presets.full.hud_icon_size, 36, cls .. ".full: icon size")
        eq(presets.full.hud_match_bar_width, true, cls .. ".full: match bar width")
        eq(presets.minimal.hud_icon_size, 28, cls .. ".minimal: icon size")
        eq(presets.minimal.hud_match_bar_width, false, cls .. ".minimal: match bar width")

        -- 7. the classic tables are untouched and still carry classic-only keys
        local classic = class_tbl.HUD_TEMPLATES
        check(type(classic) == "table", cls .. ": classic HUD_TEMPLATES still present")
        local classic_keys, found = {}, false
        for _, tmpl in pairs(classic or {}) do
            for key in pairs((type(tmpl) == "table" and tmpl.slots) or {}) do
                classic_keys[key] = true
                if key == CLASSIC_ONLY_KEY[cls] then found = true end
            end
        end
        check(found, cls .. ": the classic presets still carry the classic-only key "
            .. tostring(CLASSIC_ONLY_KEY[cls]))
        if classic_keys.serpent ~= nil or classic_keys.holy_strike ~= nil then
            -- A classic table carrying a Forever-only key would mean the two data sets
            -- were merged by mistake (checked where the names are unambiguous).
            if cls == "HUNTER" then
                check(classic_keys.serpent == nil, "HUNTER: classic presets do not gain Forever keys")
            elseif cls == "PALADIN" then
                check(classic_keys.holy_strike == nil, "PALADIN: classic presets do not gain Forever keys")
            end
        end
    end
end

-- 8. a class with no Forever set keeps the legacy fallback path.
do
    local mage = ST.MAGE
    check(type(mage) == "table", "MAGE class row exists")
    eq(mage.HUD_TEMPLATES_FOREVER, nil, "MAGE: no Forever presets (fallback to classic)")
end

-- Cross-check the derivation once more, independently of the hardcoded lists: every
-- evaluator-emitted action must be tracked by Main HUD `core` OR Utility HUD OR Class
-- Tools HUD OR dedicated stance/aspect icon OR the guide frame's own slot icon, and
-- no de-bloated key may linger in `core`.
do
    local ACTIONS = {
        HUNTER = { "aimed", "arcane", "aspect_hawk", "hawk", "hunters_mark",
            "immolation_trap", "mongoose_bite", "multi", "raptor_strike", "serpent",
            "sniper", "strider_kick", "wing_clip" },
        WARRIOR = { "bt", "cleave", "demo_shout", "execute", "hamstring", "hs",
            "last_stand", "ms", "op", "rend", "revenge", "shield_block", "shield_slam",
            "shield_wall", "slam", "sunder", "thunder_clap", "ww" },
        PALADIN = { "consecration", "divine_favor", "exorcism", "holy_shield",
            "holy_shock", "holy_strike", "how", "judge", "rf", "soc", "sof", "sor" },
        ROGUE = { "backstab", "ea", "envenom", "eviscerate", "hemo", "mutilate",
            "riposte", "rupture", "snd", "ss" },
        DRUID = { "barkskin", "claw", "demoralizing_roar", "enrage", "faerie_fire",
            "ferocious_bite", "frenzied_regen", "lacerate", "maul", "primal_bite", "rake",
            "ravage", "rip", "shred", "swipe" },
        SHAMAN = { "earthshock", "firenova", "flameshock", "lightningshield", "searing",
            "stormstrike", "strength_of_earth", "watershield", "weave" },
    }
    local function add_side_spells(set, list)
        for _, slot in ipairs(list or {}) do
            if slot.spell ~= nil then
                set[slot.spell] = true
            end
            for _, id in ipairs(slot.ids or {}) do
                set[id] = true
            end
        end
    end
    for _, cls in ipairs(FAMILIES) do
        local core = ST[cls].HUD_TEMPLATES_FOREVER.core.slots
        local full = ST[cls].HUD_TEMPLATES_FOREVER.full.slots
        local hud = fg.get_hud_slots(cls)
        local guide = fg.get_guide_slots(cls)
        local by_spell = {}
        for _, slot in ipairs(hud) do
            if slot.kind == "spell" and slot.spell ~= nil then
                by_spell[slot.spell] = slot.key
            end
        end
        local side_spells = {}
        add_side_spells(side_spells, st.utility_hud.get_slots(cls))
        add_side_spells(side_spells, st.class_tools_hud.get_slots(cls))
        local debuff_spells = {}
        if st.aura_icons and st.aura_icons.DEBUFFS and st.aura_icons.DEBUFFS[cls] then
            for _, id in ipairs(st.aura_icons.DEBUFFS[cls]) do
                debuff_spells[id] = true
            end
        end
        local action_spell = {}
        local action_ids = {}
        for _, slot in ipairs(guide) do
            if slot.key ~= nil then
                action_spell[slot.key] = slot.spell_id
                action_ids[slot.key] = slot.ids
            end
        end
        local dead = {}
        for _, action in ipairs(ACTIONS[cls]) do
            local spell = action_spell[action]
            local hud_key = spell and by_spell[spell] or nil
            local in_core = hud_key ~= nil and core[hud_key] == true
            local in_side = (spell ~= nil and side_spells[spell] == true)
            local in_debuff_row = (spell ~= nil and debuff_spells[spell] == true)
            if (not in_side or not in_debuff_row) and action_ids[action] then
                for _, id in ipairs(action_ids[action]) do
                    if side_spells[id] then
                        in_side = true
                    end
                    if debuff_spells[id] then
                        in_debuff_row = true
                    end
                end
            end
            if not in_side and cls == "SHAMAN" and (action == "searing" or action == "strength_of_earth") then
                -- Live 4-slot Totem HUD tracks Fire & Earth slots directly via GetTotemInfo.
                in_side = true
            end
            local in_stance = STANCE_COVERED[cls] and STANCE_COVERED[cls][action] == true or false
            local in_guide = GUIDE_COVERED[cls] and GUIDE_COVERED[cls][action] == true or false
            if not in_core and not in_side and not in_stance and not in_debuff_row and not in_guide then
                dead[#dead + 1] = action
            end
        end
        table.sort(dead)
        eq(#dead, 0, cls .. ": every evaluator action has core/side/stance coverage (dead: "
            .. table.concat(dead, " ") .. ")")

        -- De-bloat pin: offloaded keys are false in `core` (not duplicated), still true in `full`.
        for _, k in ipairs(DEBLOATED_KEYS[cls] or {}) do
            eq(core[k], false, cls .. ".core: de-bloated key " .. k .. " is false")
            eq(full[k], true, cls .. ".full: keeps key " .. k .. " enabled")
        end
    end
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/forever_hud_templates_state.lua")
