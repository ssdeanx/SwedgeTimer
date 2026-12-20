--=========================================================================================
-- Left-Side Class Tools / Trap / Totem HUD (class_tools_hud.lua)
--
-- A separate, movable/lockable icon group anchored to the left of the swing/range bars
-- (default x = -205, y = -96) tailored for each of the six supported classes:
--   * SHAMAN:  4-slot live Totem HUD (Fire / Earth / Water / Air) via api.GetTotemInfo and
--              Forever secret-safe api.GetTotemDuration -> SetCooldownFromDurationObject,
--              plus a vertical full->empty duration bar per live totem slot.
--   * HUNTER:  Traps (Freezing / Frost / Immolation / Explosive) with live cooldown +
--              60 s placed-trap tracking and a vertical full->empty placed-trap bar.
--   * WARRIOR: Battle Shout, Demoralizing Shout, Thunder Clap, Sunder Armor (with stacks),
--              Expose Armor (any-source: shows a rogue's Expose Armor suppressing Sunder).
--   * PALADIN: Seal of Righteousness, Seal of Command, Seal of Fury, Righteous Fury,
--              Retribution Aura (permanent identity: present/absent, no countdown).
--   * DRUID:   Faerie Fire (Feral), Demoralizing Roar, Tiger's Fury, Omen of Clarity.
--   * ROGUE:   Slice and Dice, Expose Armor, Feint, Distract.
--
-- Keeps utility/defensives (Right Utility HUD) and rotational cadence (Main HUD) cleanly
-- separated. Cross-client & WoW Forever secret-safe throughout.
--=========================================================================================
local addon_name, st = ...
local ST = LibStub("AceAddon-3.0"):GetAddon(addon_name)
local api = st.api

st.class_tools_hud = st.class_tools_hud or {}
local CTH = st.class_tools_hud

local floor = math.floor
local ceil = math.ceil
local max = math.max

--=========================================================================================
-- Constants & Defaults (mirrored in config_presets.lua ST.class_defaults)
--=========================================================================================
local TICK = 0.10
local WARN_SECONDS = 3
local GCD_MAX = 1.51
local AURA_SCAN_LIMIT = 40
local DEFAULT_TRAP_DURATION = 60
local HAWK_DURATION = 18
local HAWK_MAX_ACTIVE = 2
local HAWK_SPELL_IDS = {
    [1293241] = true,
    [1293525] = true,
    [1293526] = true,
    [1293527] = true,
}

local OUTLINE_MAP = {
    _none = "",
    outline = "OUTLINE",
    thick_outline = "THICKOUTLINE",
}

local COLOR_BG = { 0, 0, 0, 0.75 }
local COLOR_BORDER = { 0.08, 0.08, 0.08, 0.95 }
local COLOR_ACTIVE_BORDER = { 0.25, 0.90, 0.35, 1.0 }
local COLOR_WARN_BORDER = { 0.95, 0.25, 0.20, 1.0 }
local COLOR_GOLD_BORDER = { 1.00, 0.78, 0.20, 1.0 }
local COLOR_TEXT = { 1, 1, 1, 1 }
local COLOR_WARN_TEXT = { 1, 0.40, 0.42, 1 }

-- Vertical duration bars (trap/totem): flat texture matching power_bar.lua's
-- STATUS_BAR_TEXTURE precedent; the StatusBar widget paints the fraction.
local VERT_BAR_TEXTURE = "Interface\\Buttons\\WHITE8X8"
local VERT_BAR_TRACK_COLOR = { 0, 0, 0, 0.45 }
local VERT_BAR_MIN_WIDTH = 3
local VERT_BAR_WIDTH_SCALE = 0.18

local TOTEM_COLORS = {
    [1] = { 0.95, 0.38, 0.18, 1.0 }, -- Fire
    [2] = { 0.76, 0.56, 0.26, 1.0 }, -- Earth
    [3] = { 0.25, 0.75, 1.00, 1.0 }, -- Water
    [4] = { 0.65, 0.88, 1.00, 1.0 }, -- Air
}

CTH.DEFAULTS = {
    class_tools_hud_enabled = true,
    class_tools_hud_locked = true,
    class_tools_hud_visibility_key = "always",
    class_tools_hud_x = -205,
    class_tools_hud_y = -96,
    class_tools_hud_scale = 1,
    class_tools_hud_icon_size = 28,
    class_tools_hud_spacing = 3,
    class_tools_hud_orientation = "horizontal",
    class_tools_hud_cols = 4,
    class_tools_hud_show_text = true,
    class_tools_hud_font = "Expressway",
    class_tools_hud_text_size = 13,
    class_tools_hud_text_outline = "outline",
    class_tools_hud_border_size = 1,
}

--=========================================================================================
-- Per-Class Left-Side Tool Catalog
--=========================================================================================
CTH.SLOTS = {
    SHAMAN = {
        { key = "totem_fire",  title = "Fire Totem",  kind = "totem", totem_slot = 1, spell = 3599 },
        { key = "totem_earth", title = "Earth Totem", kind = "totem", totem_slot = 2, spell = 8075 },
        { key = "totem_water", title = "Water Totem", kind = "totem", totem_slot = 3, spell = 5394 },
        { key = "totem_air",   title = "Air Totem",   kind = "totem", totem_slot = 4, spell = 8512 },
        { key = "lightning_shield", title = "Lightning Shield", kind = "buff", spell = 324, ids = { 324, 325, 905, 945, 8134, 10431, 10432 }, spell_name = "Lightning Shield", show_stacks = true },
        -- Weapon imbues (kind="enchant"): MH/OH temp-enchant presence+expiry via
        -- api.GetWeaponEnchantDetails; the stance icon owns shield identity/count,
        -- this row owns the shield's duration face (see config_presets dedupe flip).
        { key = "imbue_mh", title = "MH Imbue", kind = "enchant", hand = "mainhand", spell = 8024, spell_name = "Flametongue Weapon" },
        { key = "imbue_oh", title = "OH Imbue", kind = "enchant", hand = "offhand", spell = 8024, spell_name = "Flametongue Weapon" },
    },
    HUNTER = {
        { key = "freezing_trap",   title = "Freezing Trap",   kind = "trap", spell = 1499,    ids = { 1499, 14310, 14311 },                      spell_name = "Freezing Trap",   trap_duration = 60 },
        { key = "frost_trap",      title = "Frost Trap",      kind = "trap", spell = 13809,   ids = { 13809 },                                   spell_name = "Frost Trap",      trap_duration = 60 },
        { key = "immolation_trap", title = "Immolation Trap", kind = "trap", spell = 13795,   ids = { 13795, 14302, 14303, 14304, 14305 },       spell_name = "Immolation Trap", trap_duration = 60 },
        { key = "explosive_trap",  title = "Explosive Trap",  kind = "trap", spell = 13813,   ids = { 13813, 14316, 14317 },                     spell_name = "Explosive Trap",  trap_duration = 60 },
    },
    WARRIOR = {
        -- Ladder mirrors the canonical WARRIOR_BATTLE_SHOUT_IDS (classes/warrior.lua):
        -- the aura-row ladder minus nothing, r8 included now that CTH owns it.
        { key = "battle_shout", title = "Battle Shout",       kind = "buff",   spell = 6673, ids = { 6673, 5242, 6192, 11551, 25289, 2048, 47436 }, spell_name = "Battle Shout" },
        { key = "demo_shout",   title = "Demoralizing Shout", kind = "debuff", spell = 1160, ids = { 1160, 6190, 11554, 11555, 11556 },              spell_name = "Demoralizing Shout" },
        { key = "thunder_clap", title = "Thunder Clap",       kind = "debuff", spell = 6343, ids = { 6343, 8198, 8204, 8205, 11580, 11581 },       spell_name = "Thunder Clap", show_cd = true },
        { key = "sunder",       title = "Sunder Armor",       kind = "debuff", spell = 7386, ids = { 7386, 7405, 8380, 11596, 11597 },             spell_name = "Sunder Armor", show_stacks = true },
        -- Any-source suppressor display (audit228_debuffs_topend §7): a rogue's Expose Armor
        -- suppresses the warrior's Sunder, but the aura row's HARMFUL|PLAYER filter can never
        -- show it; this HARMFUL any-source scan can. Ladder mirrors the rogue slot plus the
        -- TBC rank the aura row carries (aura_icons.lua Expose Armor list).
        { key = "expose_armor", title = "Expose Armor",       kind = "debuff", spell = 8647, ids = { 8647, 8649, 8650, 11197, 11198, 26996 },        spell_name = "Expose Armor", any_source = true },
        -- Commanding Shout: the greater shout (Forever rank 403215, 300 s) rides the
        -- classic ladder (warrior.lua WARRIOR_COMMANDING_SHOUT_IDS); tracked here in
        -- the class-utility row, not the long aura row, so its 5-minute countdown
        -- stays readable (operator call 2026-12-14).
        { key = "commanding_shout", title = "Commanding Shout",   kind = "buff",   spell = 469,    ids = { 469, 3411, 11752, 12964, 12965, 47440, 403215 }, spell_name = "Commanding Shout" },
        { key = "oath_of_light", title = "Oath of Light", kind = "buff", spell = 1328548, ids = { 1328548 }, spell_name = "Oath of Light" },
    },
    PALADIN = {
        { key = "sor", title = "Seal of Righteousness", kind = "buff", spell = 21084, ids = { 21084, 20154, 20287, 20288, 20289, 20290, 20291, 20292, 20293 }, spell_name = "Seal of Righteousness" },
        { key = "soc", title = "Seal of Command",       kind = "buff", spell = 20375, ids = { 20375, 20915, 20918, 20919, 20920 },                          spell_name = "Seal of Command" },
        { key = "sof", title = "Seal of Fury",          kind = "buff", spell = 20423, ids = { 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 },          spell_name = "Seal of Fury" },
        { key = "rf",  title = "Righteous Fury",        kind = "buff", spell = 25780, ids = { 25780, 407627 },                                               spell_name = "Righteous Fury" },
        -- Permanent aura (DB2 duration -1 ms, audit228_debuffs_topend §2B): the buff row's
        -- max-duration filter can never paint it, so this identity slot is the only surface.
        -- The aura painter shows no countdown for a permanent aura (duration 0), so the
        -- slot is present/absent only, with no duration claim.
        { key = "retribution_aura", title = "Retribution Aura", kind = "buff", spell = 7294, ids = { 7294, 8990, 10298, 10299, 10300, 10301, 13008 }, spell_name = "Retribution Aura" },
        -- Long party/self buffs (600 s-3600 s, DB2 census): tracked in the class-
        -- utility row so the countdown stays readable (operator pattern, 2026-12-14).
        { key = "blessing_of_might", title = "Blessing of Might", kind = "buff", spell = 19740, ids = { 19740, 19834, 19835, 19836, 19837, 19838, 25291, 25782, 25916 }, spell_name = "Blessing of Might" },
        { key = "blessing_of_wisdom", title = "Blessing of Wisdom", kind = "buff", spell = 19742, ids = { 19742, 19850, 19853, 19854, 25290, 25894, 25918 }, spell_name = "Blessing of Wisdom" },
        { key = "blessing_of_kings", title = "Blessing of Kings", kind = "buff", spell = 20217, ids = { 20217, 25898 }, spell_name = "Blessing of Kings" },
        { key = "oath_of_light", title = "Oath of Light", kind = "buff", spell = 1328548, ids = { 1328548 }, spell_name = "Oath of Light" },
    },
    DRUID = {
        { key = "faerie_fire",     title = "Faerie Fire (Feral)", kind = "debuff", spell = 16857, ids = { 770, 778, 9749, 9907, 16857, 17390, 17391, 17392, 784, 1070, 13424, 13752 }, spell_name = "Faerie Fire (Feral)", alt_names = { "Faerie Fire" }, show_cd = true },
        { key = "demo_roar",       title = "Demoralizing Roar",   kind = "debuff", spell = 99,    ids = { 99, 1735, 9490, 9747, 9898 },                          spell_name = "Demoralizing Roar" },
        { key = "tigers_fury",     title = "Tiger's Fury",        kind = "buff",   spell = 5217,  ids = { 5217, 6793, 9845, 9846 },                              spell_name = "Tiger's Fury",        show_cd = true },
        { key = "omen_of_clarity", title = "Omen of Clarity",     kind = "buff",   spell = 16864, ids = { 16864 }, buff_ids = { 16864, 16870 },                  spell_name = "Omen of Clarity" },
        { key = "mark_of_the_wild", title = "Mark of the Wild",  kind = "buff",   spell = 1126,  ids = { 1126, 5232, 5234, 6756, 8907, 9884, 9885, 21849, 21850 }, spell_name = "Mark of the Wild" },
        { key = "thorns",           title = "Thorns",            kind = "buff",   spell = 467,   ids = { 467, 782, 1075, 8914, 9756, 9910 },                  spell_name = "Thorns" },
    },
    ROGUE = {
        { key = "snd",      title = "Slice and Dice", kind = "buff",   spell = 5171, ids = { 5171, 6774 },                    spell_name = "Slice and Dice" },
        { key = "expose",   title = "Expose Armor",   kind = "debuff", spell = 8647, ids = { 8647, 8649, 8650, 11197, 11198 }, spell_name = "Expose Armor" },
        { key = "feint",    title = "Feint",          kind = "spell",  spell = 1966, ids = { 1966, 6768, 8637, 11303, 25302 }, spell_name = "Feint" },
        { key = "distract", title = "Distract",       kind = "spell",  spell = 1725, ids = { 1725 },                          spell_name = "Distract" },
        -- Weapon poisons (kind="enchant"): MH/OH temp-enchant presence+expiry.
        -- Target poison DEBUFFS stay in the aura debuff row; this face owns the
        -- weapon-enchant half only (the bar cue + alert producer stay cue-gated).
        { key = "poison_mh", title = "MH Poison", kind = "enchant", hand = "mainhand", spell = 8679, spell_name = "Instant Poison" },
        { key = "poison_oh", title = "OH Poison", kind = "enchant", hand = "offhand", spell = 8679, spell_name = "Instant Poison" },
    },
}

-- Build fast lookup sets for aura matching & trap spell casts.
local TRAP_SPELL_TO_SLOT = {}
local TRAP_KEY_TO_SLOT = {}
for _, list in pairs(CTH.SLOTS) do
    for i = 1, #list do
        local slot = list[i]
        local match_ids = {}
        if type(slot.ids) == "table" then
            for j = 1, #slot.ids do
                local id = slot.ids[j]
                match_ids[id] = true
                if slot.kind == "trap" then
                    TRAP_SPELL_TO_SLOT[id] = slot
                    TRAP_KEY_TO_SLOT[slot.key] = slot
                end
            end
        end
        if type(slot.buff_ids) == "table" then
            for j = 1, #slot.buff_ids do
                match_ids[slot.buff_ids[j]] = true
            end
        end
        if slot.spell then
            match_ids[slot.spell] = true
            if slot.kind == "trap" then
                TRAP_SPELL_TO_SLOT[slot.spell] = slot
                TRAP_KEY_TO_SLOT[slot.key] = slot
            end
        end
        slot._match_ids = match_ids
    end
end

--=========================================================================================
-- Module State
--=========================================================================================
CTH.frame = CTH.frame or nil
CTH.driver = CTH.driver or nil
CTH.icons = CTH.icons or {}
CTH.ready = CTH.ready or false
CTH.inert = CTH.inert or false
CTH.pending_create = CTH.pending_create or false
CTH.known_cache = CTH.known_cache or {}
CTH.placed_trap = CTH.placed_trap or nil
-- Diag observability (diag expansion P1 residual 3 + P2 face counts): last_tick_at
-- stamped by CTH.update; face_counts recounts the update loop's faces.
-- Observe-only: no paint or layout decision reads either field.
CTH.last_tick_at = CTH.last_tick_at or nil
CTH.face_counts = CTH.face_counts or nil
CTH.active_hawks = CTH.active_hawks or {}
CTH.design_registered = CTH.design_registered or false
CTH.update_elapsed = 0

if st.guard and type(st.guard.label) == "function" then
    st.guard.label("class_tools_hud", "Class Tools HUD")
end

--=========================================================================================
-- Config & Helpers
--=========================================================================================
local function class_db(self)
    self = self or ST
    if type(self) == "table" and type(self.get_class_table) == "function" then
        local t = self:get_class_table()
        if type(t) == "table" then
            return t
        end
    end
    return {}
end

local function cfg_val(db, key)
    if type(db) == "table" and db[key] ~= nil then
        return db[key]
    end
    return CTH.DEFAULTS[key]
end

local function spell_icon(spell_id)
    if not spell_id or type(api.GetSpellInfo) ~= "function" then
        return nil
    end
    local ok, _, _, icon = pcall(api.GetSpellInfo, spell_id)
    if not ok then
        return nil
    end
    if type(api.is_secret) == "function" and api.is_secret(icon) then
        return nil
    end
    return icon
end

local function format_cd_text(remaining)
    if type(remaining) ~= "number" or remaining <= 0 then
        return ""
    end
    if remaining >= 60 then
        return string.format("%dm", ceil(remaining / 60))
    end
    return string.format("%d", ceil(remaining))
end

local function slot_query(slot)
    local name = slot.spell_name or slot.title
    local id = slot.spell
    if type(api.get_spell_query) == "function" then
        return api.get_spell_query(name, id)
    end
    return id or name
end

local function compute_spell_known(slot)
    if type(slot) ~= "table" or slot.kind == "totem" then
        return true
    end
    if slot.any_source then
        -- Any-source identity trackers (warrior Expose Armor, applied by a rogue): the
        -- wearer never learns the spell, so the known gate would hide the slot forever.
        -- The slot is display-only (the per-ability dashboard switch in layout still
        -- applies); the aura scan decides its present/absent face.
        return true
    end
    local ids = slot.ids
    if type(ids) == "table" and type(api.is_spell_known) == "function" then
        for i = 1, #ids do
            local ok, known = pcall(api.is_spell_known, ids[i])
            if ok and known == true then
                return true
            end
        end
    end
    local q = slot_query(slot)
    local fb = type(slot.spell) == "number" and slot.spell or nil
    if q == nil and fb == nil then
        return true
    end
    if type(api.is_spell_known_state) == "function" then
        local known, state = api.is_spell_known_state(q, fb)
        if state == "unknown" and fb and fb ~= q then
            known, state = api.is_spell_known_state(fb)
        end
        if state == "unknown" then
            return true
        end
        return known == true
    end
    if type(api.is_spell_known) == "function" then
        local ok, known = pcall(api.is_spell_known, q, fb)
        if (not ok or known == nil) and fb and fb ~= q then
            ok, known = pcall(api.is_spell_known, fb)
        end
        if not ok or known == nil then
            return true
        end
        return known == true
    end
    return true
end

local function is_slot_known(slot)
    local key = slot and slot.key
    if not key then
        return true
    end
    local cached = CTH.known_cache[key]
    if cached ~= nil then
        return cached
    end
    local known = compute_spell_known(slot)
    CTH.known_cache[key] = known
    return known
end

function CTH.invalidate_known_cache()
    for k in pairs(CTH.known_cache) do
        CTH.known_cache[k] = nil
    end
end

function CTH.get_slots(class)
    if type(class) ~= "string" then
        return nil
    end
    return CTH.SLOTS[class]
end

function CTH.options_visible(self)
    local target = self or ST
    local cls = type(target) == "table" and target.player_class or nil
    if type(cls) ~= "string" then
        return false
    end
    return CTH.SLOTS[cls] ~= nil
end

function CTH.should_show(self)
    self = self or ST
    if self.db and self.db.profile and self.db.profile.enabled == false then
        return false
    end
    local db = class_db(self)
    if db.class_enabled == false then
        return false
    end
    if db.class_tools_hud_enabled == false then
        return false
    end
    local cls = self.player_class
    if type(cls) ~= "string" or not CTH.SLOTS[cls] then
        return false
    end
    if db.class_tools_hud_locked == false then
        return true
    end
    local vis = cfg_val(db, "class_tools_hud_visibility_key")
    if vis == "in_combat" then
        return self.in_combat == true
    elseif vis == "in_combat_or_target" then
        if self.in_combat == true then
            return true
        end
        local u_exists = rawget(_G, "UnitExists")
        local u_attack = rawget(_G, "UnitCanAttack")
        if type(u_exists) == "function" and type(u_attack) == "function" then
            return (u_exists("target") and u_attack("player", "target")) and true or false
        end
        return false
    end
    return true
end

--=========================================================================================
-- Trap & Summon Hawk Cast Tracking
--=========================================================================================
local function prune_hawks(now)
    local hawks = CTH.active_hawks
    if type(hawks) ~= "table" then
        CTH.active_hawks = {}
        return CTH.active_hawks
    end
    local write_idx = 0
    for i = 1, #hawks do
        local entry = hawks[i]
        if type(entry) == "table" and type(entry.expires) == "number" and entry.expires > now then
            write_idx = write_idx + 1
            hawks[write_idx] = entry
        end
    end
    for i = write_idx + 1, #hawks do
        hawks[i] = nil
    end
    return hawks
end

function CTH.reset_hawks()
    CTH.active_hawks = {}
end

function CTH.record_hawk_cast(now, duration)
    now = now or (api.get_time and api.get_time() or 0)
    local dur = (type(duration) == "number" and duration > 0) and duration or HAWK_DURATION
    local hawks = prune_hawks(now)
    hawks[#hawks + 1] = {
        start = now,
        expires = now + dur,
        duration = dur,
    }
    while #hawks > HAWK_MAX_ACTIVE do
        table.remove(hawks, 1)
    end
    return #hawks
end

function CTH.get_active_hawks(now)
    now = now or (api.get_time and api.get_time() or 0)
    local hawks = prune_hawks(now)
    local count = #hawks
    if count == 0 then
        return 0, 0, nil, HAWK_DURATION, 0
    end
    local soonest = hawks[1]
    local newest = hawks[count]
    local rem = soonest.expires - now
    if rem < 0 then
        rem = 0
    end
    local newest_rem = newest.expires - now
    if newest_rem < 0 then
        newest_rem = 0
    end
    return count, rem, soonest.start, soonest.duration or HAWK_DURATION, newest_rem
end

-- Per-entry snapshot for the Utility HUD's two independent hawk icons:
-- positional, oldest first (index 1 = soonest to expire). Entries shift on
-- FIFO eviction, so paint by index, not identity. The aggregate API above
-- stays for the guide lanes and the aura badge.
function CTH.get_hawk_entries(now)
    now = now or (api.get_time and api.get_time() or 0)
    local hawks = prune_hawks(now)
    local entries = {}
    for i = 1, #hawks do
        local entry = hawks[i]
        local rem = entry.expires - now
        if rem < 0 then
            rem = 0
        end
        entries[i] = {
            start = entry.start,
            duration = entry.duration or HAWK_DURATION,
            expires = entry.expires,
            remaining = rem,
        }
    end
    return entries
end

local function is_summon_hawk_spell(spell_id)
    if HAWK_SPELL_IDS[spell_id] == true then
        return true
    end
    if type(api.GetSpellInfo) ~= "function" then
        return false
    end
    local ok, name = pcall(api.GetSpellInfo, spell_id)
    if not ok or type(name) ~= "string" then
        return false
    end
    if type(api.is_secret) == "function" and api.is_secret(name) then
        return false
    end
    return name == "Summon Hawk"
end

function CTH.on_spellcast_succeeded(unit, spell_id)
    if unit ~= "player" or type(spell_id) ~= "number" then
        return
    end
    if type(api.is_secret) == "function" and api.is_secret(spell_id) then
        return
    end
    if is_summon_hawk_spell(spell_id) then
        CTH.record_hawk_cast()
        if type(st.aura_icons) == "table" and type(st.aura_icons.update_hawk_badge) == "function" then
            pcall(st.aura_icons.update_hawk_badge, ST)
        end
        return
    end
    local slot = TRAP_SPELL_TO_SLOT[spell_id]
    if not slot then
        return
    end
    local now = api.get_time and api.get_time() or 0
    local dur = slot.trap_duration or DEFAULT_TRAP_DURATION
    CTH.placed_trap = {
        key = slot.key,
        start = now,
        duration = dur,
        expires = now + dur,
    }
end

-- Placed-trap lifetime (diag expansion P2, trap-lane R2): the single clear seam
-- for CTH.placed_trap. Expiry and trigger both clear through here; the trap
-- painter's own expiry clear stays as the paint-time backstop.
function CTH.clear_placed_trap(key)
    local placed = CTH.placed_trap
    if type(placed) ~= "table" then
        return false
    end
    if key ~= nil and placed.key ~= key then
        return false
    end
    CTH.placed_trap = nil
    return true
end

-- Trigger detection (R2): springing a trap applies its effect aura to the
-- victim and consumes the trap. The scan below (run from CTH.update's tick
-- entry, only while a trap is placed) looks for that aura on the target from
-- "player": name = the slot's localized spell name (api.GetSpellInfo) or its
-- shipped English spell_name, matched only after the secret guard. A secret
-- regime row never matches (api.UnitAura sanitizes), other hunters' traps
-- never match (source gate), so the worst case remains the expiry clear.
-- Returns true when this scan cleared the placed trap.
function CTH.check_trap_trigger()
    local placed = CTH.placed_trap
    if type(placed) ~= "table" or type(api.UnitAura) ~= "function" then
        return false
    end
    local slot = TRAP_KEY_TO_SLOT[placed.key]
    if type(slot) ~= "table" then
        return false
    end
    local localized = nil
    if type(api.GetSpellInfo) == "function" and slot.spell ~= nil then
        local ok_name, name = pcall(api.GetSpellInfo, slot.spell)
        if ok_name and type(name) == "string" then
            localized = name
        end
    end
    if localized ~= nil and type(api.is_secret) == "function" and api.is_secret(localized) then
        localized = nil
    end
    for index = 1, AURA_SCAN_LIMIT do
        local name, _, _, _, _, _, source = api.UnitAura("target", index, "HARMFUL")
        if type(name) == "string" and source == "player"
            and not (type(api.is_secret) == "function" and api.is_secret(name)) then
            if name == localized or name == slot.spell_name or name == slot.title then
                return CTH.clear_placed_trap(placed.key)
            end
        end
        if name == nil then
            break
        end
    end
    return false
end

--=========================================================================================
-- Forever Secret-Safe Native Duration-Object Sinks
--=========================================================================================
local function forever_spell_cd_enabled()
    return st.family == "FOREVER" and type(api.get_spell_cooldown_duration) == "function"
end

local function forever_totem_dur_enabled()
    return st.family == "FOREVER" and type(api.GetTotemDuration) == "function"
end

local function prepare_text_binding(icon)
    if icon.text_binding ~= nil then
        return icon.text_binding
    end
    if icon.text_binding_failed then
        return nil
    end
    if type(api.create_duration_text_binding) ~= "function"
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
        binding:SetUpdateInterval(TICK)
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

local function update_text_color_curve(binding, icon)
    if type(api.create_duration_text_color_curve) ~= "function" then
        return
    end
    if icon.text_curve_set then
        return
    end
    local ok, curve, property = pcall(api.create_duration_text_color_curve, WARN_SECONDS,
        { r = COLOR_WARN_TEXT[1], g = COLOR_WARN_TEXT[2], b = COLOR_WARN_TEXT[3], a = 1 },
        { r = COLOR_TEXT[1], g = COLOR_TEXT[2], b = COLOR_TEXT[3], a = 1 })
    if not ok or curve == nil then
        return
    end
    local applied = pcall(function()
        binding:SetTextColorCurve(curve, property)
    end)
    if applied then
        icon.text_curve_set = true
    end
end

local function release_text_binding(icon)
    if icon.text_binding ~= nil and icon.text_binding_owned then
        pcall(icon.text_binding.Disable, icon.text_binding)
        icon.text_binding_owned = false
        icon.text_value = nil
    end
    if icon.native_text ~= nil then
        icon.native_text:Hide()
    end
end

local function suppress_external_cd_text(icon)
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

local function apply_native_duration_object(icon, obj, show_text)
    if obj == nil or type(icon.cooldown.SetCooldownFromDurationObject) ~= "function" then
        return false
    end
    local sink_ok = pcall(icon.cooldown.SetCooldownFromDurationObject, icon.cooldown, obj, true)
    if not sink_ok then
        return false
    end
    suppress_external_cd_text(icon)
    icon.cooldown:Show()
    icon.text:Hide()
    if show_text then
        local binding = prepare_text_binding(icon)
        if binding ~= nil then
            update_text_color_curve(binding, icon)
            local dur_ok = pcall(binding.SetDuration, binding, obj)
            if dur_ok then
                pcall(binding.Enable, binding)
                icon.text_binding_owned = true
                icon.native_text:Show()
            end
        end
    else
        release_text_binding(icon)
    end
    return true
end

--=========================================================================================
-- Frame & Icon Construction
--=========================================================================================
local function set_border_color(icon, color)
    local borders = icon.borders
    if not borders then
        return
    end
    local c = color or COLOR_BORDER
    local k = icon._border_color
    if k and k[1] == c[1] and k[2] == c[2] and k[3] == c[3] and k[4] == c[4] then
        return
    end
    icon._border_color = c
    for _, tex in pairs(borders) do
        tex:SetColorTexture(c[1], c[2], c[3], c[4])
    end
end

local function apply_text_shadow(text)
    if text == nil then
        return
    end
    if type(text.SetShadowColor) == "function" then
        pcall(text.SetShadowColor, text, 0, 0, 0, 1)
    end
    if type(text.SetShadowOffset) == "function" then
        pcall(text.SetShadowOffset, text, 1, -1)
    end
end

local function apply_icon_font(icon, db)
    local font_key = cfg_val(db, "class_tools_hud_font")
    local size = tonumber(cfg_val(db, "class_tools_hud_text_size")) or 13
    local outline_key = cfg_val(db, "class_tools_hud_text_outline")
    local outline = type(outline_key) == "string" and OUTLINE_MAP[outline_key] or "OUTLINE"
    local path = st.utils and st.utils.fetch_font_path and st.utils.fetch_font_path(font_key) or nil
    if st.utils and st.utils.apply_font then
        st.utils.apply_font(icon.text, path, size, outline)
        if icon.native_text then
            st.utils.apply_font(icon.native_text, path, size, outline)
        end
        if icon.count_text then
            st.utils.apply_font(icon.count_text, path, max(10, size - 2), outline)
        end
    end
    -- v2.3.0 text pass: outline=none users otherwise get world-coloured text
    -- with no fallback; mirror the Main HUD's guarded shadow.
    apply_text_shadow(icon.text)
    apply_text_shadow(icon.native_text)
    apply_text_shadow(icon.count_text)
end

local function create_icon(parent, slot, index, db)
    local f = CreateFrame("Frame", addon_name .. "ClassToolsIcon" .. index, parent)
    f.slot = slot

    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    f.bg:SetColorTexture(COLOR_BG[1], COLOR_BG[2], COLOR_BG[3], COLOR_BG[4])

    f.texture = f:CreateTexture(nil, "ARTWORK")
    f.texture:SetAllPoints()
    f.texture:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local default_tex = spell_icon(slot.spell)
    f.default_texture = default_tex
    if default_tex ~= nil then
        f.texture:SetTexture(default_tex)
    end

    f.borders = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local b = f:CreateTexture(nil, "OVERLAY")
        b:SetColorTexture(COLOR_BORDER[1], COLOR_BORDER[2], COLOR_BORDER[3], COLOR_BORDER[4])
        f.borders[side] = b
    end

    f.cooldown = CreateFrame("Cooldown", addon_name .. "ClassToolsCd" .. index, f, "CooldownFrameTemplate")
    f.cooldown:SetAllPoints()
    f.cooldown:SetDrawEdge(false)
    f.cooldown:Hide()

    f.text_overlay = CreateFrame("Frame", nil, f)
    f.text_overlay:SetAllPoints()
    f.text_overlay:SetFrameLevel(f.cooldown:GetFrameLevel() + 2)

    f.text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.text:SetPoint("CENTER", f.text_overlay, "CENTER", 0, 0)
    f.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.text:Hide()

    f.native_text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.native_text:SetPoint("CENTER", f.text_overlay, "CENTER", 0, 0)
    f.native_text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.native_text:Hide()

    f.count_text = f.text_overlay:CreateFontString(nil, "OVERLAY")
    f.count_text:SetPoint("BOTTOMRIGHT", f.text_overlay, "BOTTOMRIGHT", -1, 1)
    f.count_text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], COLOR_TEXT[4])
    f.count_text:Hide()

    apply_icon_font(f, db)
    f:Hide()
    return f
end

local function layout_icon_borders(icon, border_size)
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

--=========================================================================================
-- Vertical Duration Bars (hunter placed trap / shaman live totem)
--
-- One lazily-created StatusBar strip per icon (trap/totem painters only, so
-- other classes never allocate one), anchored inside the icon's LEFT edge:
-- TOPLEFT+BOTTOMLEFT points make the height follow the icon size option for
-- free, and the layout pass re-anchors + re-widths on resize. Inside-edge
-- placement keeps the bar out of the inter-icon spacing (no neighbour
-- overlap, no layout-flow fight). The bar starts FULL at placement/drop and
-- drains as the duration expires. Painters pass a PLAIN fraction in [0,1]
-- only; a secret or malformed fraction hides the bar and keeps the icon
-- (fail-closed, never fabricated). No per-frame allocation: the bar and its
-- track texture are created once per icon and reused.
--=========================================================================================
local function vertical_bar_width(size)
    local s = type(size) == "number" and size or CTH.DEFAULTS.class_tools_hud_icon_size
    if type(api.is_secret) == "function" and api.is_secret(s) then
        s = CTH.DEFAULTS.class_tools_hud_icon_size
    end
    local w = floor(s * VERT_BAR_WIDTH_SCALE)
    if w < VERT_BAR_MIN_WIDTH then
        w = VERT_BAR_MIN_WIDTH
    end
    return w
end

local function layout_vertical_bar(icon, size)
    local bar = icon.vbar
    if bar == nil then
        return
    end
    local w = vertical_bar_width(size)
    local objs = { icon.vbar_bg, bar }
    for i = 1, #objs do
        local obj = objs[i]
        if obj ~= nil then
            obj:ClearAllPoints()
            obj:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
            obj:SetPoint("BOTTOMLEFT", icon, "BOTTOMLEFT", 0, 0)
            if type(obj.SetWidth) == "function" then
                obj:SetWidth(w)
            end
        end
    end
end

local function ensure_vertical_bar(icon)
    if icon.vbar ~= nil then
        return icon.vbar
    end
    if type(CreateFrame) ~= "function" then
        return nil
    end
    local bar = CreateFrame("StatusBar", nil, icon)
    if bar == nil then
        return nil
    end
    bar:SetStatusBarTexture(VERT_BAR_TEXTURE)
    if type(bar.SetOrientation) == "function" then
        bar:SetOrientation("VERTICAL")
    end
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    if type(bar.EnableMouse) == "function" then
        bar:EnableMouse(false)
    end
    if type(icon.GetFrameLevel) == "function" and type(bar.SetFrameLevel) == "function" then
        bar:SetFrameLevel(icon:GetFrameLevel() + 1)
    end
    local bg = icon:CreateTexture(nil, "BACKGROUND")
    if bg ~= nil then
        bg:SetColorTexture(VERT_BAR_TRACK_COLOR[1], VERT_BAR_TRACK_COLOR[2],
            VERT_BAR_TRACK_COLOR[3], VERT_BAR_TRACK_COLOR[4])
    end
    icon.vbar = bar
    icon.vbar_bg = bg
    local w = nil
    if type(icon.GetWidth) == "function" then
        local ok, iw = pcall(icon.GetWidth, icon)
        if ok then
            w = iw
        end
    end
    layout_vertical_bar(icon, w)
    bar:Hide()
    if bg ~= nil then
        bg:Hide()
    end
    return bar
end

local function hide_vertical_bar(icon)
    if icon == nil then
        return
    end
    if icon.vbar ~= nil then
        icon.vbar:Hide()
    end
    if icon.vbar_bg ~= nil then
        icon.vbar_bg:Hide()
    end
end

local function set_vertical_bar(icon, fraction, color)
    if type(fraction) ~= "number" then
        hide_vertical_bar(icon)
        return
    end
    if type(api.is_secret) == "function" and api.is_secret(fraction) then
        hide_vertical_bar(icon)
        return
    end
    local bar = ensure_vertical_bar(icon)
    if bar == nil then
        return
    end
    local frac = fraction
    if frac < 0 then
        frac = 0
    elseif frac > 1 then
        frac = 1
    end
    local c = color or COLOR_ACTIVE_BORDER
    local k = icon._vbar_color
    if k == nil or k[1] ~= c[1] or k[2] ~= c[2] or k[3] ~= c[3] or k[4] ~= c[4] then
        icon._vbar_color = c
        if type(bar.SetStatusBarColor) == "function" then
            bar:SetStatusBarColor(c[1], c[2], c[3], c[4])
        end
    end
    bar:SetValue(frac)
    bar:Show()
    if icon.vbar_bg ~= nil then
        icon.vbar_bg:Show()
    end
end

--=========================================================================================
-- Layout & Settings
--=========================================================================================
function CTH.layout(self)
    local frame = CTH.frame
    if not frame then
        return
    end
    local db = class_db(self)
    local designing = db.class_tools_hud_locked == false
    local size = max(12, tonumber(cfg_val(db, "class_tools_hud_icon_size")) or 28)
    local spacing = max(0, tonumber(cfg_val(db, "class_tools_hud_spacing")) or 3)
    local orient = cfg_val(db, "class_tools_hud_orientation") or "horizontal"
    local cols = max(1, floor(tonumber(cfg_val(db, "class_tools_hud_cols")) or 4))
    local border = max(0, floor(tonumber(cfg_val(db, "class_tools_hud_border_size")) or 1))

    local visible = {}
    for i = 1, #CTH.icons do
        local icon = CTH.icons[i]
        -- Per-ability dashboard switch (2026-12-12): class_tools_hud_show_<key>
        -- nil-safe (absent = shown, == false hides); design preview unaffected.
        -- rawget only (AceDB '**' trap).
        local want = designing
            or (is_slot_known(icon.slot)
                and rawget(db, "class_tools_hud_show_" .. tostring(icon.slot.key)) ~= false)
        if want then
            visible[#visible + 1] = icon
        else
            icon:Hide()
            if icon.cooldown then
                icon.cooldown:Hide()
            end
            hide_vertical_bar(icon)
            release_text_binding(icon)
        end
    end

    local count = #visible
    if count == 0 then
        frame:SetSize(size, size)
        return
    end

    local used_cols, used_rows
    if orient == "horizontal" then
        used_cols = count
        used_rows = 1
    elseif orient == "vertical" then
        used_cols = 1
        used_rows = count
    else
        used_cols = count < cols and count or cols
        used_rows = ceil(count / used_cols)
    end

    local total_w = used_cols * size + (used_cols - 1) * spacing
    local total_h = used_rows * size + (used_rows - 1) * spacing
    frame:SetSize(max(1, total_w), max(1, total_h))

    for i = 1, count do
        local icon = visible[i]
        local col, row
        if orient == "horizontal" then
            col, row = i - 1, 0
        elseif orient == "vertical" then
            col, row = 0, i - 1
        else
            col = (i - 1) % used_cols
            row = floor((i - 1) / used_cols)
        end
        icon:SetSize(size, size)
        icon:ClearAllPoints()
        icon:SetPoint("TOPLEFT", frame, "TOPLEFT", col * (size + spacing), -row * (size + spacing))
        layout_icon_borders(icon, border)
        layout_vertical_bar(icon, size)
        icon:Show()
    end
end

function CTH.save_position(self)
    local frame = CTH.frame
    if not frame or type(frame.GetCenter) ~= "function" then
        return
    end
    local cx, cy = frame:GetCenter()
    local ux, uy
    if type(UIParent.GetCenter) == "function" then
        ux, uy = UIParent:GetCenter()
    end
    if type(cx) ~= "number" or type(cy) ~= "number" or type(ux) ~= "number" or type(uy) ~= "number" then
        return
    end
    if type(api.is_secret) == "function"
        and (api.is_secret(cx) or api.is_secret(cy) or api.is_secret(ux) or api.is_secret(uy)) then
        return
    end
    local fs = frame.GetEffectiveScale and frame:GetEffectiveScale() or 1
    local us = UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local s = (type(fs) == "number" and type(us) == "number" and us > 0) and (fs / us) or 1
    local db = class_db(self)
    db.class_tools_hud_x = floor((cx * s - ux) + 0.5)
    db.class_tools_hud_y = floor((cy * s - uy) + 0.5)
    CTH.apply_settings(self)
end

function CTH.apply_settings(self)
    self = self or ST
    local frame = CTH.frame
    if not frame then
        return
    end
    local db = class_db(self)
    local scale = tonumber(cfg_val(db, "class_tools_hud_scale")) or 1
    if scale <= 0 then
        scale = 1
    end
    local x = tonumber(cfg_val(db, "class_tools_hud_x")) or CTH.DEFAULTS.class_tools_hud_x
    local y = tonumber(cfg_val(db, "class_tools_hud_y")) or CTH.DEFAULTS.class_tools_hud_y

    if type(frame.EnableMouse) == "function" then
        frame:EnableMouse(db.class_tools_hud_locked == false)
    end
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "CENTER", x / scale, y / scale)

    for i = 1, #CTH.icons do
        apply_icon_font(CTH.icons[i], db)
    end

    CTH.layout(self)
    CTH.update(self)
end

--=========================================================================================
-- Aura, Spell Cooldown & Totem Painters
--=========================================================================================
local function ensure_icon_texture(icon, explicit_tex)
    local tex = explicit_tex
    if not tex then
        if not icon.default_texture then
            icon.default_texture = spell_icon(icon.slot.spell)
        end
        tex = icon.default_texture
    end
    if tex ~= nil and icon._tex_key ~= tex then
        icon._tex_key = tex
        icon.texture:SetTexture(tex)
    end
end

local function set_countdown_text(icon, rem, show_text)
    if not show_text or type(rem) ~= "number" or rem <= 0 then
        icon.text:Hide()
        return
    end
    local label = format_cd_text(rem)
    if icon.text_value ~= label then
        icon.text_value = label
        icon.text:SetText(label)
    end
    if rem < WARN_SECONDS then
        icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
    else
        icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
    end
    icon.text:Show()
end

local function scan_slot_aura(unit, slot, filter, now)
    if type(api.UnitAura) ~= "function" then
        return false, nil, nil, nil
    end
    local match_ids = slot._match_ids
    local match_name = slot.spell_name or slot.title
    for index = 1, AURA_SCAN_LIMIT do
        local name, _, count, _, duration, expiration, _, _, _, spell_id = api.UnitAura(unit, index, filter)
        if name ~= nil then
            local sid = type(spell_id) == "number" and spell_id or nil
            local hit = (sid ~= nil and match_ids and match_ids[sid] == true)
                or (type(match_name) == "string" and name == match_name)
            if not hit and type(slot.alt_names) == "table" and type(name) == "string" then
                for i = 1, #slot.alt_names do
                    if name == slot.alt_names[i] then
                        hit = true
                        break
                    end
                end
            end
            if hit then
                local rem
                local dur_n = type(duration) == "number" and duration or nil
                local exp_n = type(expiration) == "number" and expiration or nil
                if exp_n and exp_n > 0 then
                    rem = exp_n - now
                    if rem < 0 then
                        rem = 0
                    end
                end
                local stacks = (type(count) == "number" and count > 1) and count or nil
                return true, rem, dur_n, stacks
            end
        end
    end
    -- Restricted-row identity fallback (Forever, the hunter aspect pattern):
    -- the sanitized read above reports a row carrying any secret field as
    -- absent, so every buff/debuff slot read down whenever the client hid
    -- aura timing. The raw reader passes the row through; identity is matched
    -- secret-safely (api.is_secret FIRST - a comparison or table key on a
    -- secret raises) and reported found with no timing, so the slot shows
    -- active and hides its countdown instead of fabricating one. Gated on
    -- compat's may-be-secret probe: an exact no-op on the classic families.
    local raw_reader = api.UnitAuraRaw
    local raw_is_secret = api.is_secret
    local may_be_secret = api.auras_may_be_secret
    if type(raw_reader) == "function" and type(raw_is_secret) == "function"
        and type(may_be_secret) == "function" and may_be_secret() == true then
        for index = 1, AURA_SCAN_LIMIT do
            local raw_name, raw_icon, raw_count, raw_dispel, raw_duration,
                raw_expiration, raw_source, raw_stealable, raw_nameplate,
                raw_spell_id, raw_restricted =
                raw_reader(unit, index, filter)
            local row_restricted = raw_restricted == true
                or raw_is_secret(raw_name) or raw_is_secret(raw_spell_id)
            if not row_restricted and raw_name == nil and raw_icon == nil
                and raw_count == nil and raw_dispel == nil
                and raw_duration == nil and raw_expiration == nil
                and raw_source == nil and raw_stealable == nil
                and raw_nameplate == nil and raw_spell_id == nil then
                break
            end
            if not raw_is_secret(raw_name) and not raw_is_secret(raw_spell_id) then
                local sid = type(raw_spell_id) == "number" and raw_spell_id or nil
                local hit = (sid ~= nil and match_ids and match_ids[sid] == true)
                    or (type(match_name) == "string" and raw_name == match_name)
                if not hit and type(slot.alt_names) == "table"
                    and type(raw_name) == "string" then
                    for i = 1, #slot.alt_names do
                        if raw_name == slot.alt_names[i] then
                            hit = true
                            break
                        end
                    end
                end
                if hit then
                    return true, nil, nil, nil
                end
            end
        end
    end
    return false, nil, nil, nil
end

local function read_spell_cd(slot, now)
    local query = slot_query(slot)
    local start, duration, restricted
    if type(api.GetSpellCooldown) == "function" and query ~= nil then
        local _
        start, duration, _, _, restricted = api.GetSpellCooldown(query)
        local fb = slot.spell
        if canaccessvalue(duration) and (not start or duration == 0) and fb ~= nil and fb ~= query then
            local fb_restricted
            start, duration, _, _, fb_restricted = api.GetSpellCooldown(fb)
            if restricted then
                restricted = fb_restricted == true
            end
        end
    end
    local is_secret_fn = api.is_secret
    local is_restricted = restricted == true
    if not is_restricted and type(is_secret_fn) == "function"
        and (is_secret_fn(start) or is_secret_fn(duration)) then
        is_restricted = true
    end
    if not is_restricted and type(api.get_spell_cooldown_secrecy) == "function" and query ~= nil then
        local ok_sec, sec = pcall(api.get_spell_cooldown_secrecy, query)
        if ok_sec and sec == true then
            is_restricted = true
        end
    end
    if is_restricted then
        return true, nil, nil, 0, query
    end
    local start_n, dur_n
    if canaccessallvalues(start, duration) then
        start_n = type(start) == "number" and start or nil
        dur_n = type(duration) == "number" and duration or nil
    end
    local rem = 0
    if start_n and dur_n and dur_n > GCD_MAX and start_n > 0 then
        rem = (start_n + dur_n) - now
        if rem < 0 then
            rem = 0
        end
    end
    return false, start_n, dur_n, rem, query
end

local function paint_totem_slot(icon, now, show_text)
    local slot = icon.slot
    local t_slot = slot.totem_slot
    local have_totem, _, start_time, duration, totem_icon = api.GetTotemInfo(t_slot)
    icon.count_text:Hide()

    if have_totem == true then
        release_text_binding(icon)
        ensure_icon_texture(icon, totem_icon)
        icon:SetAlpha(1)
        icon.texture:SetDesaturated(false)
        set_border_color(icon, TOTEM_COLORS[t_slot] or COLOR_ACTIVE_BORDER)
        local st_n = type(start_time) == "number" and start_time or nil
        local dur_n = type(duration) == "number" and duration or nil
        -- Vertical-bar plain gate: GetTotemInfo is SecretWhenTotemSlotSecret on
        -- Forever (TotemDocumentation.lua) and compat degrades a secret read to
        -- nil whole-read, so have_totem==true here is proven plain in-client.
        -- The is_secret re-guard keeps the whole cooldown face fail-closed
        -- (hidden, icon kept) if a secret value ever reaches this seam: the
        -- branch below is plain-gated, so secret => NO Lua arithmetic or
        -- comparisons on the values at all. The restricted Forever face has
        -- no numeric source at all (duration object) and also hides the bar.
        local plain = st_n ~= nil and dur_n ~= nil
        if plain and type(api.is_secret) == "function"
            and (api.is_secret(start_time) or api.is_secret(duration)) then
            plain = false
        end
        if plain and st_n and dur_n and dur_n > 0 and st_n > 0 then
            local rem = (st_n + dur_n) - now
            if rem < 0 then
                rem = 0
            end
            icon.cooldown:SetCooldown(st_n, dur_n)
            suppress_external_cd_text(icon)
            icon.cooldown:Show()
            set_countdown_text(icon, rem, show_text)
            if plain then
                set_vertical_bar(icon, rem / dur_n, TOTEM_COLORS[t_slot] or COLOR_ACTIVE_BORDER)
            else
                hide_vertical_bar(icon)
            end
        else
            icon.cooldown:Hide()
            icon.text:Hide()
            hide_vertical_bar(icon)
        end
        return
    end

    if have_totem == nil and forever_totem_dur_enabled() then
        local dur_obj = api.GetTotemDuration(t_slot)
        local empty_forever = false
        if dur_obj ~= nil and type(dur_obj.IsZero) == "function" then
            local ok_z, is_zero = pcall(dur_obj.IsZero, dur_obj)
            if ok_z and not (type(api.is_secret) == "function" and api.is_secret(is_zero))
                and is_zero == true then
                empty_forever = true
            end
        end
        if dur_obj ~= nil and not empty_forever and apply_native_duration_object(icon, dur_obj, show_text) then
            ensure_icon_texture(icon, nil)
            icon:SetAlpha(1)
            icon.texture:SetDesaturated(false)
            set_border_color(icon, TOTEM_COLORS[t_slot] or COLOR_ACTIVE_BORDER)
            hide_vertical_bar(icon)
            return
        end
    end

    release_text_binding(icon)
    ensure_icon_texture(icon, nil)
    icon:SetAlpha(0.45)
    icon.texture:SetDesaturated(true)
    set_border_color(icon, COLOR_BORDER)
    icon.cooldown:Hide()
    icon.text:Hide()
    hide_vertical_bar(icon)
end

local function paint_trap_slot(icon, now, show_text)
    local slot = icon.slot
    ensure_icon_texture(icon, nil)
    icon.count_text:Hide()

    local placed = CTH.placed_trap
    local trap_active = false
    local trap_rem = 0
    if type(placed) == "table" and placed.key == slot.key then
        if type(placed.expires) == "number" and placed.expires > now then
            trap_active = true
            trap_rem = placed.expires - now
        else
            CTH.placed_trap = nil
        end
    end

    -- Vertical placed-trap bar (own clock: placed timestamps are ours, never
    -- secret). Painted before the restricted-CD early return below so the bar
    -- survives the Forever duration-object face; clears with placed_trap.
    if trap_active and type(placed) == "table"
        and type(placed.duration) == "number" and placed.duration > 0
        and type(trap_rem) == "number" then
        set_vertical_bar(icon, trap_rem / placed.duration, COLOR_GOLD_BORDER)
    else
        hide_vertical_bar(icon)
    end

    local is_restricted, start_n, dur_n, cd_rem, query = read_spell_cd(slot, now)
    set_border_color(icon, trap_active and COLOR_GOLD_BORDER or COLOR_BORDER)
    icon:SetAlpha(1)
    icon.texture:SetDesaturated(false)

    if is_restricted and forever_spell_cd_enabled() then
        local cd_target = query ~= nil and query or slot.spell
        local obj = cd_target ~= nil and api.get_spell_cooldown_duration(cd_target, true) or nil
        if apply_native_duration_object(icon, obj, show_text) then
            return
        end
    end

    release_text_binding(icon)
    if cd_rem > 0 and start_n and dur_n then
        icon.cooldown:SetCooldown(start_n, dur_n)
        suppress_external_cd_text(icon)
        icon.cooldown:Show()
        set_countdown_text(icon, cd_rem, show_text)
    elseif trap_active and placed and placed.start and placed.duration then
        icon.cooldown:SetCooldown(placed.start, placed.duration)
        suppress_external_cd_text(icon)
        icon.cooldown:Show()
        set_countdown_text(icon, trap_rem, show_text)
    else
        icon.cooldown:Hide()
        icon.text:Hide()
    end
end

local function paint_aura_slot(icon, now, show_text)
    local slot = icon.slot
    ensure_icon_texture(icon, nil)
    local unit = (slot.kind == "debuff") and "target" or "player"
    local filter = (slot.kind == "debuff") and "HARMFUL" or "HELPFUL"
    local active, rem, dur_n, stacks = scan_slot_aura(unit, slot, filter, now)

    if slot.show_stacks and type(stacks) == "number" and stacks > 1 then
        icon.count_text:SetText(tostring(stacks))
        icon.count_text:Show()
    else
        icon.count_text:Hide()
    end

    if active then
        release_text_binding(icon)
        icon:SetAlpha(1)
        icon.texture:SetDesaturated(false)
        set_border_color(icon, COLOR_ACTIVE_BORDER)
        local rem_n = type(rem) == "number" and rem or 0
        local full_n = type(dur_n) == "number" and dur_n or 0
        if rem_n > 0 and full_n > 0 then
            local start_t = now - (full_n - rem_n)
            icon.cooldown:SetCooldown(start_t, full_n)
            suppress_external_cd_text(icon)
            icon.cooldown:Show()
            set_countdown_text(icon, rem_n, show_text)
        else
            icon.cooldown:Hide()
            icon.text:Hide()
        end
        return
    end

    set_border_color(icon, COLOR_BORDER)
    if slot.show_cd then
        local is_restricted, start_n, cd_dur, cd_rem, query = read_spell_cd(slot, now)
        if is_restricted and forever_spell_cd_enabled() then
            local cd_target = query ~= nil and query or slot.spell
            local obj = cd_target ~= nil and api.get_spell_cooldown_duration(cd_target, true) or nil
            if apply_native_duration_object(icon, obj, show_text) then
                icon:SetAlpha(0.70)
                icon.texture:SetDesaturated(false)
                return
            end
        end
        release_text_binding(icon)
        if cd_rem > 0 and start_n and cd_dur then
            icon:SetAlpha(0.75)
            icon.texture:SetDesaturated(true)
            icon.cooldown:SetCooldown(start_n, cd_dur)
            suppress_external_cd_text(icon)
            icon.cooldown:Show()
            set_countdown_text(icon, cd_rem, show_text)
            return
        end
    else
        release_text_binding(icon)
    end

    icon:SetAlpha(0.55)
    icon.texture:SetDesaturated(false)
    icon.cooldown:Hide()
    icon.text:Hide()
end

-- Weapon temp-enchant face (kind="enchant"): one icon per hand. Present paints
-- lit with the readable remainder (expiry preferred, charges otherwise);
-- definite-absent on an EQUIPPED weapon paints the warn face; unknown
-- (nil detail / unequipped / throwing read) never claims missing - it dims to
-- the inactive face, matching paint_aura_slot's absent rendering.
local function paint_enchant_slot(icon, now, show_text)
    local slot = icon.slot
    ensure_icon_texture(icon, nil)
    icon.count_text:Hide()
    local detail = nil
    if type(api.GetWeaponEnchantDetails) == "function" and slot.hand then
        local ok, d = pcall(api.GetWeaponEnchantDetails, slot.hand)
        if ok and type(d) == "table" then
            detail = d
        end
    end
    if type(detail) == "table" and detail.present == true then
        release_text_binding(icon)
        icon:SetAlpha(1)
        icon.texture:SetDesaturated(false)
        set_border_color(icon, COLOR_ACTIVE_BORDER)
        icon.cooldown:Hide()
        if show_text then
            local label = nil
            if type(detail.timeLeftMs) == "number" and detail.timeLeftMs > 0 then
                if detail.timeLeftMs >= 60000 then
                    label = tostring(math.ceil(detail.timeLeftMs / 60000)) .. "m"
                else
                    label = tostring(math.ceil(detail.timeLeftMs / 1000))
                end
            elseif type(detail.charges) == "number" and detail.charges >= 0 then
                label = tostring(math.floor(detail.charges))
            end
            if label ~= nil then
                if icon.text_value ~= label then
                    icon.text_value = label
                    icon.text:SetText(label)
                end
                icon.text:SetTextColor(COLOR_TEXT[1], COLOR_TEXT[2], COLOR_TEXT[3], 1)
                icon.text:Show()
            else
                icon.text:Hide()
            end
        else
            icon.text:Hide()
        end
        return
    end
    if type(detail) == "table" and detail.present == false then
        local inv_slot = (slot.hand == "offhand") and 17 or 16
        local item_id = nil
        if type(api.GetInventoryItemID) == "function" then
            local ok, v = pcall(api.GetInventoryItemID, inv_slot)
            if ok and type(v) == "number" then
                item_id = v
            end
        end
        if item_id ~= nil then
            release_text_binding(icon)
            icon:SetAlpha(1)
            icon.texture:SetDesaturated(true)
            set_border_color(icon, COLOR_WARN_BORDER)
            icon.cooldown:Hide()
            if show_text then
                if icon.text_value ~= "!" then
                    icon.text_value = "!"
                    icon.text:SetText("!")
                end
                icon.text:SetTextColor(COLOR_WARN_TEXT[1], COLOR_WARN_TEXT[2], COLOR_WARN_TEXT[3], 1)
                icon.text:Show()
            else
                icon.text:Hide()
            end
            return
        end
    end
    release_text_binding(icon)
    set_border_color(icon, COLOR_BORDER)
    icon:SetAlpha(0.55)
    icon.texture:SetDesaturated(false)
    icon.cooldown:Hide()
    icon.text:Hide()
end

local function paint_spell_slot(icon, now, show_text)
    local slot = icon.slot
    ensure_icon_texture(icon, nil)
    icon.count_text:Hide()
    set_border_color(icon, COLOR_BORDER)

    local is_restricted, start_n, dur_n, cd_rem, query = read_spell_cd(slot, now)
    if is_restricted and forever_spell_cd_enabled() then
        local cd_target = query ~= nil and query or slot.spell
        local obj = cd_target ~= nil and api.get_spell_cooldown_duration(cd_target, true) or nil
        if apply_native_duration_object(icon, obj, show_text) then
            icon:SetAlpha(1)
            icon.texture:SetDesaturated(false)
            return
        end
    end

    release_text_binding(icon)
    icon:SetAlpha(1)
    if cd_rem > 0 and start_n and dur_n then
        icon.texture:SetDesaturated(true)
        icon.cooldown:SetCooldown(start_n, dur_n)
        suppress_external_cd_text(icon)
        icon.cooldown:Show()
        set_countdown_text(icon, cd_rem, show_text)
    else
        icon.texture:SetDesaturated(false)
        icon.cooldown:Hide()
        icon.text:Hide()
    end
end

local function paint_preview(icon, index, now, show_text)
    local slot = icon.slot
    hide_vertical_bar(icon)
    release_text_binding(icon)
    ensure_icon_texture(icon, nil)
    icon.count_text:Hide()
    icon:SetAlpha(1)
    icon.texture:SetDesaturated(false)
    if slot.kind == "totem" and slot.totem_slot then
        set_border_color(icon, TOTEM_COLORS[slot.totem_slot] or COLOR_ACTIVE_BORDER)
    elseif slot.kind == "trap" and index == 1 then
        set_border_color(icon, COLOR_GOLD_BORDER)
    else
        set_border_color(icon, COLOR_ACTIVE_BORDER)
    end
    local rem = 15 - ((now + index * 3) % 15)
    icon.cooldown:SetCooldown(now - (15 - rem), 15)
    suppress_external_cd_text(icon)
    icon.cooldown:Show()
    set_countdown_text(icon, rem, show_text)
end

function CTH.update(self, now)
    self = self or ST
    local frame = CTH.frame
    if not frame then
        return
    end
    -- Driver stamp (P1 residual 3): every update attempt stamps, even a
    -- toggle-hidden early return below (diag drv line).
    local stamp = now
    if stamp == nil and type(api.get_time) == "function" then
        stamp = api.get_time()
    end
    if type(stamp) == "number" then
        CTH.last_tick_at = stamp
    end
    -- Placed-trap lifetime (P2, trap R2): expiry and trigger clear at this
    -- tick entry, not only inside the trap painter, so a trap that sprang
    -- (or expired) while the HUD was hidden cannot strand a stale
    -- placed_trap in diag's trap line until the next paint.
    if type(CTH.placed_trap) == "table" and type(stamp) == "number" then
        local placed = CTH.placed_trap
        if type(placed.expires) == "number" and stamp >= placed.expires then
            CTH.clear_placed_trap(placed.key)
        else
            CTH.check_trap_trigger()
        end
    end
    if not CTH.should_show(self) then
        if frame:IsShown() then
            frame:Hide()
        end
        return
    end
    if not frame:IsShown() then
        frame:Show()
    end
    now = now or (api.get_time and api.get_time() or 0)
    local db = class_db(self)
    local designing = db.class_tools_hud_locked == false
    local show_text = cfg_val(db, "class_tools_hud_show_text") ~= false

    -- Face recount (P2): shown faces by kind, recomputed on the loop the
    -- painters already walk (preview faces count by their built kind too).
    local fc = { shown = 0, hidden = 0, totem = 0, trap = 0, aura = 0, spell = 0, unknown = 0 }
    for i = 1, #CTH.icons do
        local icon = CTH.icons[i]
        if icon:IsShown() then
            fc.shown = fc.shown + 1
            local kind = type(icon.slot) == "table" and icon.slot.kind or nil
            if kind == "totem" then
                fc.totem = fc.totem + 1
            elseif kind == "trap" then
                fc.trap = fc.trap + 1
            elseif kind == "buff" or kind == "debuff" then
                fc.aura = fc.aura + 1
            elseif kind == "enchant" then
                fc.aura = fc.aura + 1
            elseif kind == "spell" then
                fc.spell = fc.spell + 1
            else
                fc.unknown = fc.unknown + 1
            end
            if designing then
                paint_preview(icon, i, now, show_text)
            elseif icon.slot.kind == "totem" then
                paint_totem_slot(icon, now, show_text)
            elseif icon.slot.kind == "trap" then
                paint_trap_slot(icon, now, show_text)
            elseif icon.slot.kind == "buff" or icon.slot.kind == "debuff" then
                paint_aura_slot(icon, now, show_text)
            elseif icon.slot.kind == "enchant" then
                paint_enchant_slot(icon, now, show_text)
            else
                paint_spell_slot(icon, now, show_text)
            end
        else
            fc.hidden = fc.hidden + 1
        end
    end
    CTH.face_counts = fc
end

--=========================================================================================
-- Init & Design Mode Registration
--=========================================================================================
local function register_design_element()
    if CTH.design_registered then
        return
    end
    local dm = st.designmode
    if type(dm) ~= "table" or type(dm.register_element) ~= "function" then
        return
    end
    if type(dm.registry) == "table" and type(dm.registry.by_key) == "table"
        and dm.registry.by_key.class_tools_hud ~= nil then
        CTH.design_registered = true
        return
    end
    dm.register_element({
        key = "class_tools_hud",
        title = "Class Tools HUD",
        get_frame = function()
            return CTH.frame
        end,
        available = function()
            return CTH.ready == true and CTH.options_visible(ST)
        end,
        save = function(x, y)
            local db = class_db(ST)
            db.class_tools_hud_x = floor(x + 0.5)
            db.class_tools_hud_y = floor(y + 0.5)
            CTH.apply_settings(ST)
        end,
        reset = function()
            local db = class_db(ST)
            db.class_tools_hud_x = CTH.DEFAULTS.class_tools_hud_x
            db.class_tools_hud_y = CTH.DEFAULTS.class_tools_hud_y
            CTH.apply_settings(ST)
        end,
        lock = {
            get = function()
                return class_db(ST).class_tools_hud_locked ~= false
            end,
            set = function(locked)
                class_db(ST).class_tools_hud_locked = locked
                CTH.apply_settings(ST)
            end,
        },
    })
    CTH.design_registered = true
end

function CTH.init(self)
    self = self or ST
    if CTH.ready or CTH.inert then
        return CTH.ready
    end
    if type(self) ~= "table" then
        return false
    end
    local slots = CTH.get_slots(self.player_class)
    if slots == nil or type(slots) ~= "table" then
        return false
    end
    if #slots == 0 then
        return false
    end
    if InCombatLockdown and InCombatLockdown() then
        CTH.pending_create = true
        return false
    end
    if type(CreateFrame) ~= "function" or UIParent == nil then
        CTH.inert = true
        return false
    end

    local db = class_db(self)
    local frame = CreateFrame("Frame", addon_name .. "ClassToolsHudFrame", UIParent)
    frame:SetSize(28, 28)
    if type(frame.SetFrameStrata) == "function" then
        frame:SetFrameStrata("MEDIUM")
    end
    if type(frame.SetClampedToScreen) == "function" then
        frame:SetClampedToScreen(true)
    end
    if type(frame.SetMovable) == "function" then
        frame:SetMovable(true)
    end
    if type(frame.RegisterForDrag) == "function" then
        frame:RegisterForDrag("LeftButton")
    end
    frame:SetScript("OnDragStart", function(f)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        if class_db(self).class_tools_hud_locked ~= false then
            return
        end
        if type(f.StartMoving) == "function" then
            f:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(f)
        if type(f.StopMovingOrSizing) == "function" then
            f:StopMovingOrSizing()
        end
        CTH.save_position(self)
    end)
    frame:Hide()
    CTH.frame = frame

    CTH.icons = {}
    for i = 1, #slots do
        CTH.icons[i] = create_icon(frame, slots[i], i, db)
    end

    local driver = CreateFrame("Frame", addon_name .. "ClassToolsHudDriver", UIParent)
    CTH.driver = driver
    driver:RegisterEvent("UNIT_AURA")
    driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    driver:RegisterEvent("SPELLS_CHANGED")
    driver:RegisterEvent("PLAYER_TOTEM_UPDATE")
    driver:RegisterEvent("PLAYER_TARGET_CHANGED")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
    driver:SetScript("OnEvent", function(_, event, arg1, _, arg3)
        if event == "UNIT_SPELLCAST_SUCCEEDED" then
            CTH.on_spellcast_succeeded(arg1, arg3)
        elseif event == "UNIT_AURA" and arg1 ~= "player" and arg1 ~= "target" then
            return
        elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
            CTH.invalidate_known_cache()
            CTH.layout(self)
        end
        CTH.update(self)
    end)
    driver:SetScript("OnUpdate", function(_, elapsed)
        CTH.update_elapsed = (CTH.update_elapsed or 0) + (elapsed or 0)
        if CTH.update_elapsed < TICK then
            return
        end
        CTH.update_elapsed = 0
        CTH.update(self)
    end)

    CTH.pending_create = false
    CTH.ready = true
    register_design_element()
    CTH.apply_settings(self)
    return true
end
