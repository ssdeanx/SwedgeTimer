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
--   4. `core` is exactly the evaluator-derived vocabulary minus documented
--      exclusions: the HUD slots whose spell the Forever evaluator can actually
--      return (an action with no HUD icon would be a cue that cannot be tracked;
--      a core slot the evaluator never calls would be dead weight). The emitted
--      set is DERIVED at test time two ways that must agree - FG.HUD_SPEC_ACTIONS
--      (the per-spec table get_hud_slots filters on) and a source scan of every
--      out.action literal in the evaluate_<class> bodies - never a frozen copy
--      of the template data (the pre-Dec-2026 frozen lists this replaces listed
--      envenom/soc/enrage as emitted long after the rebuild retired them);
--   5. `minimal` is the first five core slots in the HUD's own declaration order;
--   9. the shipped Forever defaults ARE the core set (v2.2.8): every
--      hud_forever_show_<key> default equals its core-template value, so a
--      profile that never picked a template resolves core, while saved
--      deliberate values (AceDB fills only absent keys) survive a merge;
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

-- Rotation-only Main HUD (operator rule 2026-12-15): class cooldowns, defensive
-- cooldowns, totems/shields and long buffs are NOT Main HUD slots. They live on
-- the right Utility HUD, left Class Tools HUD, stance icon or aura rows; the
-- guide frame still prompts them. Expected set mirrors FG.MAIN_HUD_EXCLUDE.
local MAIN_HUD_EXCLUDED = {
    HUNTER  = { rapid_fire = true, aspect_hawk = true },
    WARRIOR = { shield_wall = true, last_stand = true, reckless_swings = true,
        battle_shout = true, bloodthrill = true },
    PALADIN = { divine_favor = true, rf = true },
    ROGUE   = { vanish = true },
    DRUID   = { barkskin = true, frenzied_regen = true, innervate = true,
        enrage = true, tigers_fury = true },
    SHAMAN  = { elemental_mastery = true, searing = true, windfury_totem = true,
        strength_of_earth = true, mana_spring_totem = true, watershield = true,
        lightningshield = true },
}

-- HUD keys the evaluator EMITS but `core` deliberately leaves off the Main HUD
-- (Wave 2 de-bloat: traps, shouts, upkeep etc. live on the Utility HUD / Class
-- Tools HUD / stance-aspect icon / guide frame; the cross-check block below
-- verifies a real covering surface for every key here).
-- Expected core = (union of FG.HUD_SPEC_ACTIONS over every spec) - MAIN_HUD_EXCLUDED
-- - this list. Keys the evaluator never emits at all need no exclusion entry.
local EXCLUDED_FROM_CORE = {
    HUNTER  = { serpent = true, immolation_trap = true, explosive_trap = true,
        hunters_mark = true },
    WARRIOR = { hs = true, sunder = true,
        demo_shout = true, thunder_clap = true },
    PALADIN = { sor = true, soc = true, sof = true },
    ROGUE   = { expose = true, snd = true },
    DRUID   = { demo_roar = true, faerie_fire = true },
    SHAMAN  = {},
}

-- Keys intentionally off Forever core: the excluded-but-emitted set above
-- (covered by a side/stance/guide surface, verified below) PLUS the keys the
-- evaluator never emits (no action arm; they stay reachable via `full` and
-- their side surface). Every key here must be a Main HUD slot, read false in
-- `core` and true in `full`.
local DEBLOATED_KEYS = {
    HUNTER  = { "serpent", "immolation_trap", "explosive_trap", "hunters_mark" },
    WARRIOR = { "sunder", "demo_shout", "thunder_clap", "hs" },
    PALADIN = { "sor", "soc", "sof", "sotc" },
    ROGUE   = { "expose", "snd", "envenom" },
    DRUID   = { "demo_roar", "faerie_fire" },
    SHAMAN  = {},
}


-- Emitted/excluded HUD keys intentionally covered by the class's dedicated
-- stance/aspect icon rather than Main HUD or the two Side HUDs (keyed by HUD key).
-- watershield: the stance icon owns identity/count; its DURATION is the aura
-- buff row's 408510 entry (A.BUFFS.SHAMAN), so the stance face is the covering one here.
local STANCE_COVERED = {
    SHAMAN = { watershield = true },
    HUNTER = { aspect_hawk = true },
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

for _, path in ipairs({ "config_presets.lua", "forever_guide.lua", "hud_shared.lua", "utility_hud.lua", "class_tools_hud.lua", "aura_icons.lua" }) do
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

-- Pin the rotation-only exclusion table itself: every expected key must be
-- excluded and no surprise key may appear.
do
    check(type(fg.MAIN_HUD_EXCLUDE) == "table", "FG.MAIN_HUD_EXCLUDE exists")
    for _, cls in ipairs(FAMILIES) do
        local got = fg.MAIN_HUD_EXCLUDE[cls] or {}
        local want = MAIN_HUD_EXCLUDED[cls] or {}
        for k in pairs(want) do
            check(got[k] == true, cls .. ": MAIN_HUD_EXCLUDE has " .. k)
        end
        for k in pairs(got) do
            check(want[k] == true, cls .. ": MAIN_HUD_EXCLUDE unexpected key " .. k)
        end
    end
    -- Utility HUD must own every excluded class cooldown that is an actual
    -- cooldown (Rapid Fire, Vanish, Shield Wall, Last Stand, Reckless Swings,
    -- Divine Favor, Elemental Mastery, defensive CDs).
    local function utility_has(cls, key)
        for _, slot in ipairs(st.utility_hud.get_slots(cls) or {}) do
            if slot.key == key then return true end
        end
        return false
    end
    local UTILITY_OWNED = {
        HUNTER = { "rapid_fire" },
        WARRIOR = { "shield_wall", "last_stand", "reckless_swings" },
        PALADIN = { "divine_favor" },
        ROGUE = { "vanish" },
        DRUID = { "barkskin", "frenzied_regen", "innervate", "enrage" },
        SHAMAN = { "elemental_mastery" },
    }
    for cls, keys in pairs(UTILITY_OWNED) do
        for _, key in ipairs(keys) do
            check(utility_has(cls, key), cls .. ": Utility HUD owns excluded class cooldown " .. key)
        end
    end
    local reckless_spell = nil
    for _, slot in ipairs(st.utility_hud.get_slots("WARRIOR") or {}) do
        if slot.key == "reckless_swings" then reckless_spell = slot.spell end
    end
    eq(reckless_spell, 1329555, "WARRIOR Utility: reckless_swings carries Forever spell 1329555")
end

-- Forever aura-row dedupe defaults (2026-12-15; ownership refresh 2026-12-17):
-- secondary Class Tools faces that duplicate an aura-row duration ship false
-- on Forever and stay true on classic (the source token is
-- not FOREVER_DEDUPED_BARS_OFF). Battle Shout + Lightning Shield LEFT this set:
-- Class Tools owns those maintains on every family now (dedupe token gone,
-- shipped true). Sunder JOINED: the aura debuff row owns it on Forever.
do
    local DEDUPED = {
        DRUID = { "faerie_fire", "demo_roar", "tigers_fury", "omen_of_clarity" },
        ROGUE = { "snd", "expose" },
        WARRIOR = { "demo_shout", "thunder_clap", "sunder" },
    }
    local src_file = assert(io.open(ROOT .. "config_presets.lua", "r"))
    local src = src_file:read("*a")
    src_file:close()
    for cls, keys in pairs(DEDUPED) do
        local defaults = ST[cls].defaults or {}
        for _, key in ipairs(keys) do
            eq(defaults["class_tools_hud_show_" .. key], false,
                cls .. ": Forever default class_tools_hud_show_" .. key .. " is false (aura row owns duration)")
            local needle = "class_tools_hud_show_" .. key .. " = not FOREVER_DEDUPED_BARS_OFF"
            check(src:find(needle, 1, true) ~= nil,
                cls .. ": " .. key .. " uses the Forever-only dedupe gate (classic stays ON)")
        end
    end
    -- Review fix: seal countdowns must NOT be Forever-deduped. The stance icon
    -- is identity-only and the standalone paladin seal icons track SoC + Seal
    -- of Blood on non-Era (Forever mapping unverified in classes/paladin.lua),
    -- so Class Tools is the only readable SoR/SoF duration face on Forever.
    local pal_defaults = ST.PALADIN.defaults or {}
    eq(pal_defaults.class_tools_hud_show_sor, nil,
        "PALADIN: no Forever dedupe for sor (nil = ON; Class Tools owns the SoR countdown)")
    eq(pal_defaults.class_tools_hud_show_soc, nil,
        "PALADIN: no Forever dedupe for soc (nil = ON)")
    eq(pal_defaults.class_tools_hud_show_sof, nil,
        "PALADIN: no Forever dedupe for sof (nil = ON)")
    check(src:find("class_tools_hud_show_sor = not FOREVER_DEDUPED_BARS_OFF", 1, true) == nil,
        "PALADIN: config_presets carries no Forever dedupe gate for sor")
    -- Ownership refresh (2026-12-17): the two moved maintains ship ON (true)
    -- with no dedupe gate on any family - Class Tools is their only face.
    eq(ST.WARRIOR.defaults.class_tools_hud_show_battle_shout, true,
        "WARRIOR: battle_shout ships ON everywhere (Class Tools owns the maintain)")
    eq(ST.SHAMAN.defaults.class_tools_hud_show_lightning_shield, true,
        "SHAMAN: lightning_shield ships ON everywhere (Class Tools owns the duration)")
    check(src:find("class_tools_hud_show_battle_shout = not FOREVER_DEDUPED_BARS_OFF", 1, true) == nil,
        "WARRIOR: no Forever dedupe gate on battle_shout")
    check(src:find("class_tools_hud_show_lightning_shield = not FOREVER_DEDUPED_BARS_OFF", 1, true) == nil,
        "SHAMAN: no Forever dedupe gate on lightning_shield")
    -- 2.3.3 (operator ruling): rf is class utility too - the removed long-buff
    -- aura row was its only other Forever face, so Class Tools owns it everywhere.
    eq(pal_defaults.class_tools_hud_show_rf, true,
        "PALADIN: rf ships ON everywhere (Class Tools owns the RF duration)")
    check(src:find("class_tools_hud_show_rf = not FOREVER_DEDUPED_BARS_OFF", 1, true) == nil,
        "PALADIN: no Forever dedupe gate on rf")
end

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
        -- Expected core DERIVED from the evaluator's emitted vocabulary
        -- (FG.HUD_SPEC_ACTIONS union over specs) minus the documented
        -- exclusions; minimal = first five of those in declaration order.
        local emitted = {}
        local by_spec = fg.HUD_SPEC_ACTIONS and fg.HUD_SPEC_ACTIONS[cls]
        check(type(by_spec) == "table", cls .. ": FG.HUD_SPEC_ACTIONS exists")
        for _, actions in pairs(by_spec or {}) do
            for _, key in ipairs(actions) do
                emitted[key] = true
            end
        end
        local excluded_not_main = MAIN_HUD_EXCLUDED[cls] or {}
        for key in pairs(emitted) do
            local excluded_from_main = excluded_not_main[key] == true
            check(not excluded_from_main or not full_want[key],
                cls .. ": excluded class cooldown is not a Main HUD slot (" .. key .. ")")
            if not excluded_from_main
                and not (EXCLUDED_FROM_CORE[cls] and EXCLUDED_FROM_CORE[cls][key]) then
                core_want[key] = true
            end
        end
        for i = 1, #order do
            if core_want[order[i]] and not minimal_want[order[i]] then
                local n = 0
                for _ in pairs(minimal_want) do n = n + 1 end
                if n < 5 then minimal_want[order[i]] = true end
            end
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

-- Cross-check the derivation independently of FG.HUD_SPEC_ACTIONS: scan the
-- evaluator source for every out.action literal per evaluate_<class> body, map
-- guide actions to HUD keys through the guide/HUD spell join, and require exact
-- agreement with the spec table's union. Then every emitted HUD key must be
-- tracked by Main HUD `core` OR Utility HUD OR Class Tools HUD OR the debuff
-- row OR stance/guide coverage, the emitted-minus-core set must be exactly the
-- documented exclusions, no de-bloated key may linger in `core`, and the
-- shipped Forever defaults must equal `core` (fresh-profile pin, item 9).
do
    -- Source scan: direct assignments (`out.action = "x"`) plus the ternary
    -- forms (`out.action = <cond> and "soc" or "sor"` - operands after the
    -- LAST ` and "` on the line; spell_name lines carry `out.action ==` and
    -- are skipped). Region = one evaluate_<class> body.
    local src_file = assert(io.open(ROOT .. "forever_guide.lua", "r"))
    local src = src_file:read("*a")
    src_file:close()
    local source_actions = {} -- class -> set of guide action names
    local current = nil
    for line in src:gmatch("[^\n]*") do
        local fn = line:match("^function FG%.evaluate_(%w+)")
        if fn then
            current = fn:upper()
        elseif line:match("^function FG%.") and current then
            current = nil
        end
        if current and not line:find("out%.action%s*==", 1) then
            -- Direct literal first; then the ternary tail. The tail pattern must
            -- not swallow the leading `and` of the ternary condition itself.
            local direct = line:match("out%.action%s*=%s*\"([^\"]+)\"")
            if direct then
                source_actions[current] = source_actions[current] or {}
                source_actions[current][direct] = true
            elseif line:find("out%.action%s*=", 1) then
                -- Ternary arms (`cond and "a" or "b"`): the greedy last-`and`
                -- tail (the original pattern) - operands can also sit after
                -- `or` with no `and` on the line (the per-guardian hawk arm
                -- is covered by the same greedy match).
                local tail = line:match("^.* and (\".*)$")
                if tail then
                    source_actions[current] = source_actions[current] or {}
                    for a in tail:gmatch("\"([^\"]+)\"") do
                        source_actions[current][a] = true
                    end
                end
            end
        end
    end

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
    -- AceDB absent-key merge for the flat Forever defaults: a saved value
    -- always wins, an absent key takes the shipped default.
    local function merged_with_defaults(cls, saved)
        local out = {}
        for k, v in pairs(saved) do out[k] = v end
        for k, v in pairs(ST[cls].defaults or {}) do
            if out[k] == nil then out[k] = v end
        end
        return out
    end
    for _, cls in ipairs(FAMILIES) do
        local core = ST[cls].HUD_TEMPLATES_FOREVER.core.slots
        local full = ST[cls].HUD_TEMPLATES_FOREVER.full.slots
        local hud = fg.get_hud_slots(cls)
        local guide = fg.get_guide_slots(cls)
        local by_spell, slot_by_key = {}, {}
        for _, slot in ipairs(hud) do
            if slot.kind == "spell" and slot.spell ~= nil then
                by_spell[slot.spell] = slot.key
                slot_by_key[slot.key] = slot
            end
        end
        -- Guide action -> HUD key through the primary-spell join (this is the
        -- GUIDE_KEY_OVERRIDE mapping, derived from the slot tables). The two
        -- per-guardian hawk slots share one spell id (one ladder), so the join
        -- cannot tell them apart - and must not claim to: an action whose key
        -- IS a HUD slot key maps to itself first. The by_spell join stays the
        -- fallback for guide keys that differ from HUD keys (raptor_strike).
        local action_hud = {}
        for _, slot in ipairs(guide) do
            if slot.key ~= nil and slot.spell_id ~= nil then
                if slot_by_key[slot.key] ~= nil then
                    action_hud[slot.key] = slot.key
                else
                    action_hud[slot.key] = by_spell[slot.spell_id]
                end
            end
        end
        local unmapped = {}
        local source_hud = {}
        local excluded_not_main = MAIN_HUD_EXCLUDED[cls] or {}
        local excluded_emitted = {}
        local guide_by_key = {}
        for _, slot in ipairs(guide) do
            if slot.key ~= nil then guide_by_key[slot.key] = slot end
        end
        for action in pairs(source_actions[cls] or {}) do
            local hud_key = action_hud[action]
            if hud_key ~= nil then
                source_hud[hud_key] = true
            elseif excluded_not_main[action] == true then
                excluded_emitted[action] = true
            else
                unmapped[#unmapped + 1] = action
            end
        end
        table.sort(unmapped)
        eq(#unmapped, 0, cls .. ": every source-scanned action maps to a HUD slot or MAIN_HUD_EXCLUDE (unmapped: "
            .. table.concat(unmapped, " ") .. ")")
        -- The spec table's union (minus the rotation-only exclusions) must equal
        -- the source scan's Main HUD union.
        local table_hud = {}
        for _, actions in pairs(fg.HUD_SPEC_ACTIONS[cls] or {}) do
            for _, key in ipairs(actions) do
                if excluded_not_main[key] ~= true then table_hud[key] = true end
            end
        end
        local function sorted_keys(set)
            local ks = {}
            for k in pairs(set) do ks[#ks + 1] = k end
            table.sort(ks)
            return ks
        end
        eq(table.concat(sorted_keys(table_hud), ","), table.concat(sorted_keys(source_hud), ","),
            cls .. ": HUD_SPEC_ACTIONS union minus exclusions equals the evaluator source scan")
        check(source_hud.trinket1 == nil and source_hud.trinket2 == nil,
            cls .. ": trinkets are never evaluator actions (core-off by template)")

        local side_spells = {}
        add_side_spells(side_spells, st.utility_hud.get_slots(cls))
        add_side_spells(side_spells, st.class_tools_hud.get_slots(cls))
        local debuff_spells = {}
        if st.aura_icons and st.aura_icons.DEBUFFS and st.aura_icons.DEBUFFS[cls] then
            for _, id in ipairs(st.aura_icons.DEBUFFS[cls]) do
                debuff_spells[id] = true
            end
        end
        local buff_spells = {}
        if st.aura_icons and st.aura_icons.BUFFS and st.aura_icons.BUFFS[cls] then
            for _, id in ipairs(st.aura_icons.BUFFS[cls]) do
                buff_spells[id] = true
            end
        end
        local function any_id_in(slot, set)
            if slot == nil then return false end
            if slot.spell ~= nil and set[slot.spell] then return true end
            for _, id in ipairs(slot.ids or {}) do
                if set[id] then return true end
            end
            return false
        end
        local function slot_covered(cls_name, key, slot)
            local in_side = any_id_in(slot, side_spells)
            local in_debuff_row = any_id_in(slot, debuff_spells)
            local in_buff_row = any_id_in(slot, buff_spells)
            if not in_side and cls_name == "SHAMAN"
                and (key == "searing" or key == "strength_of_earth" or key == "mana_spring_totem") then
                -- Live 4-slot Totem HUD tracks Fire/Earth/Water slots directly
                -- via GetTotemInfo (the water slot's icon spell differs from
                -- the FG mana-spring ladder; the surface is the slot clock).
                in_side = true
            end
            local in_stance = STANCE_COVERED[cls_name] and STANCE_COVERED[cls_name][key] == true or false
            local in_guide = GUIDE_COVERED[cls_name] and GUIDE_COVERED[cls_name][key] == true or false
            return in_side or in_debuff_row or in_buff_row or in_stance or in_guide
        end
        -- Every rotation-only exclusion that the evaluator can emit must have a
        -- real covering face (Utility/Class Tools/aura row/stance) - never a
        -- dangling class cooldown removed from the Main HUD with nowhere to live.
        local uncovered_excluded = {}
        for action in pairs(excluded_emitted) do
            local gslot = guide_by_key[action]
            local covered = gslot ~= nil and slot_covered(cls, action, { spell = gslot.spell_id, ids = gslot.ids })
            if not covered then uncovered_excluded[#uncovered_excluded + 1] = action end
        end
        table.sort(uncovered_excluded)
        eq(#uncovered_excluded, 0, cls .. ": every excluded class cooldown has a covering side/aura face (missing: "
            .. table.concat(uncovered_excluded, " ") .. ")")

        -- Included HUD slots must all be real rotation slots (not in MAIN_HUD_EXCLUDED).
        for _, slot in ipairs(hud) do
            if slot.kind == "spell" then
                check(excluded_not_main[slot.key] ~= true,
                    cls .. ": Main HUD slot is not a class cooldown (" .. tostring(slot.key) .. ")")
            end
        end

        local dead, not_core = {}, {}
        for _, key in ipairs(sorted_keys(table_hud)) do
            local slot = slot_by_key[key]
            check(slot ~= nil, cls .. ": spec-table key " .. key .. " is a real HUD slot")
            local in_core = core[key] == true
            local covered = slot_covered(cls, key, slot)
            if not in_core then
                not_core[#not_core + 1] = key
                if not covered then
                    dead[#dead + 1] = key
                end
            end
        end
        table.sort(dead)
        eq(#dead, 0, cls .. ": every evaluator-emitted key has core/side/stance coverage (dead: "
            .. table.concat(dead, " ") .. ")")
        -- Emitted-minus-core is exactly the documented exclusion set.
        local excluded_keys = {}
        for k in pairs(EXCLUDED_FROM_CORE[cls] or {}) do excluded_keys[#excluded_keys + 1] = k end
        table.sort(excluded_keys)
        eq(table.concat(not_core, ","), table.concat(excluded_keys, ","),
            cls .. ": emitted-minus-core equals the documented exclusions")

        -- De-bloat pin: offloaded keys are false in `core` (not duplicated), still true in `full`.
        for _, k in ipairs(DEBLOATED_KEYS[cls] or {}) do
            eq(core[k], false, cls .. ".core: de-bloated key " .. k .. " is false")
            eq(full[k], true, cls .. ".full: keeps key " .. k .. " enabled")
        end

        -- Fresh-profile pin (item 9): the shipped Forever defaults ARE the
        -- core values, the stored template id stays nil (Custom - the core
        -- ships as slot values, not a stored pick), and saved deliberate
        -- values survive an absent-key merge untouched.
        local defaults = ST[cls].defaults or {}
        eq(defaults.hud_template, nil, cls .. ": hud_template ships nil (core ships as values)")
        for _, slot in ipairs(hud) do
            eq(defaults["hud_forever_show_" .. slot.key], core[slot.key],
                cls .. ": fresh default for " .. slot.key .. " equals its core value")
        end
        local template_saved = {}
        for k, v in pairs(full) do template_saved["hud_forever_show_" .. k] = v end
        local merged_full = merged_with_defaults(cls, template_saved)
        for _, slot in ipairs(hud) do
            eq(merged_full["hud_forever_show_" .. slot.key], true,
                cls .. ": a saved full-template pick stays full (" .. slot.key .. ")")
        end
        local first_core_key, first_off_key = nil, nil
        for _, slot in ipairs(hud) do
            if slot.kind == "spell" and first_core_key == nil and core[slot.key] == true then
                first_core_key = slot.key
            end
            if first_off_key == nil and core[slot.key] == false then
                first_off_key = slot.key
            end
        end
        check(first_core_key ~= nil and first_off_key ~= nil,
            cls .. ": core has both a shown and a hidden slot to pin")
        if first_core_key then
            local saved = merged_with_defaults(cls, { ["hud_forever_show_" .. first_core_key] = false })
            eq(saved["hud_forever_show_" .. first_core_key], false,
                cls .. ": a deliberate false survives under the core default (" .. first_core_key .. ")")
        end
        if first_off_key then
            local saved = merged_with_defaults(cls, { ["hud_forever_show_" .. first_off_key] = true })
            eq(saved["hud_forever_show_" .. first_off_key], true,
                cls .. ": a deliberate true survives under the core default (" .. first_off_key .. ")")
        end
    end
    -- Named pin for the headline fix (also covered by the derived sets above).
    eq(ST.ROGUE.HUD_TEMPLATES_FOREVER.core.slots.envenom, false,
        "ROGUE.core: envenom is false (the Dec-2026 evaluator never emits it)")
    eq(ST.ROGUE.HUD_TEMPLATES_FOREVER.full.slots.envenom, true,
        "ROGUE.full: envenom stays reachable in the full template")
end

print(string.format("\n%d checks, %d failed", checks, failures))
if failures > 0 then
    os.exit(1)
end
print("PASS  tests/forever_hud_templates_state.lua")
