--=========================================================================================
-- WoW Forever (Camelot 1.60.1 / Interface 16001) Rotation Engine & Spec Guides
-- Pure decision model: maps class + spec + inputs -> action, spell_name, hold, hold_text
-- Completely isolated from Era / TBC / Wrath legacy logic.
-- Name-first resolution with fallback rank IDs; smooth leveling progression before talents.
--=========================================================================================
local addon_name, st = ...
st = st or {}
st.addon_name = st.addon_name or addon_name
st.forever_guide = st.forever_guide or {}
local FG = st.forever_guide

-- restricted_seen: this tick read at least one cooldown the client reported as restricted
-- (secret timing, no readable fallback). Declared at file scope so BOTH live_cooldown (the
-- HUD/guide-frame reader) and the is_ready helper below can flag it. FG.evaluate clears it
-- before the decision model runs and ORs it into out.inputs_unknown afterwards, so a
-- restricted read never turns into a "ready" claim (M6: unknown suppresses the advice).
local restricted_seen = false

-- Helper: check if a cooldown is ready (<= 0 or nil)
-- Secret-shape contract (v2.2.2 / T1 D3): a secret keeps type() == "number" but EVERY
-- comparison on it raises on a restricted Forever client, so the numeric branch must probe
-- with canaccessvalue before cd <= 0. An unreadable cd is UNKNOWN, never "ready": it sets
-- restricted_seen and answers false, and the caller's inputs_unknown bit suppresses the
-- tick. compat's GetSpellCooldown fifth return is the restricted flag (FOREVER only); the
-- name-first fallback captures it (6 pcall results: ok + 5 cooldown returns) instead of
-- silently answering "ready". Classic-line callers pass plain numbers/nil and keep the
-- exact historical answer (canaccessvalue is a no-op there; the fifth return is nil).
---@param sp_def table
---@return number?
local function resolve_known_id(sp_def)
    local api = st and st.api ---@type STApi?
    if type(sp_def) ~= "table" then
        return nil
    end
    if api and type(api.is_spell_known) == "function" and type(sp_def.ids) == "table" then
        for i = #sp_def.ids, 1, -1 do
            if api.is_spell_known(sp_def.ids[i]) == true then
                return sp_def.ids[i]
            end
        end
    end
    return sp_def.id
end

---@param cd number?
---@param spell_name string?
local function is_ready(cd, spell_name)
    if type(cd) == "number" then
        if not (canaccessvalue and canaccessvalue(cd)) then
            restricted_seen = true
            return false
        end
        return cd <= 0
    end
    if spell_name then
        local api = st and st.api ---@type STApi?
        if api and api.GetSpellCooldown then
            local sp_def = FG.SPELLS_BY_NAME and FG.SPELLS_BY_NAME[spell_name]
            local query = (sp_def and resolve_known_id(sp_def)) or spell_name
            local ok, start, duration, _, _, restricted = pcall(api.GetSpellCooldown, query)
            if restricted == true then
                restricted_seen = true
                return false
            end
            if canaccessallvalues(duration, start) then
                local dur_n = tonumber(duration)
                local start_n = tonumber(start)
                if ok and start_n and dur_n and dur_n > 1.51 and start_n > 0 then
                    local now = api.get_time and api.get_time() or 0
                    return (start_n + dur_n - now) <= 0
                end
            else
                -- An unreadable timing pair is unknown, not ready.
                restricted_seen = true
                return false
            end
            return true
        end
    end
    return cd == nil or (type(cd) == "number" and cd <= 0)
end

-- Helper: check if a spell is known (strictly boolean true from exact name or legacy flag)
---@param inputs table?
---@param name string?
---@param flag string?
local function is_known(inputs, name, flag)
    if type(inputs) == "table" then
        if name and inputs[name] == true then return true end
        if flag and inputs[flag] == true then return true end
        if name and inputs[name] == false then return false end
        if flag and inputs[flag] == false then return false end
    end
    local api = st and st.api ---@type STApi?
    if api and type(api.is_spell_known) == "function" and name then
        local sp_def = FG.SPELLS_BY_NAME and FG.SPELLS_BY_NAME[name]
        if sp_def then
            if sp_def.id and api.is_spell_known(sp_def.id) == true then
                return true
            end
            if sp_def.ids then
                for i = 1, #sp_def.ids do
                    if api.is_spell_known(sp_def.ids[i]) == true then
                        return true
                    end
                end
            end
            -- Verified ID table exists: never fall through to name-only matching
            -- (1.60.1 retains unused SoD/NPC spells sharing the same English name).
            return false
        end
        local ok, known = pcall(api.is_spell_known, name)
        if ok and known == true then
            return true
        end
    end
    return false
end

--=========================================================================================
-- Tracked Spell Metadata Dictionary (Name-First with Multi-Rank ID Tables)
--=========================================================================================
FG.SPELLS = {
    -- Hunter
    SERPENT_STING   = { name = "Serpent Sting",    id = 1978,    ids = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 425728, 425729, 425730, 425732, 425733, 425734, 425735, 425736, 425737 } },
    RAPTOR_STRIKE   = { name = "Raptor Strike",    id = 2973,    ids = { 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266 } },
    STRIDER_KICK    = { name = "Strider Kick",     id = 1317257, ids = { 1317257 } },
    MONGOOSE_BITE   = { name = "Mongoose Bite",    id = 1495,    ids = { 1495, 14269, 14270, 14271 } },
    -- Counterattack cast ranks (DB2 wowf 1.60.1.71091, audit228_procs §0):
    -- 19306/20909/20910 are CAST ranks (the 5 s DurIdx is the target root,
    -- never a self window); rank 1 id 19306 is the alert producer's spell_id
    -- (classes/hunter.lua get_alert_state), the single source for the slots.
    COUNTERATTACK   = { name = "Counterattack",    id = 19306,   ids = { 19306, 20909, 20910 } },
    HUNTERS_MARK    = { name = "Hunter's Mark",    id = 1130,    ids = { 1130, 14323, 14324, 14325 } },
    ARCANE_SHOT     = { name = "Arcane Shot",      id = 3044,    ids = { 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287 } },
    MULTI_SHOT      = { name = "Multi-Shot",       id = 2643,    ids = { 2643 } },
    WING_CLIP       = { name = "Wing Clip",        id = 2974,    ids = { 2974, 14267, 14268 } },
    IMMOLATION_TRAP = { name = "Immolation Trap",  id = 13795,   ids = { 13795, 14302, 14303, 14304, 14305 } },
    AIMED_SHOT      = { name = "Aimed Shot",       id = 19434,   ids = { 19434, 20900, 20901, 20902, 20903, 20904 } },
    RAPID_FIRE      = { name = "Rapid Fire",       id = 3045,    ids = { 3045 } },
    SNIPER_SHOT     = { name = "Sniper Shot",      id = 1310687, ids = { 1310687, 1310786 } },
    -- Per-guardian Main HUD slots (operator order 2026-12-21): the two active
    -- Summon Hawk guardians each own a Main HUD icon with its own countdown,
    -- driven by the CTH cast recorder (class_tools_hud.get_hawk_entries).
    -- ONE ladder, two faces: the ids table is shared by reference so the
    -- no-id-claimed-by-two-names invariant stays honest (identical lists).
    SUMMON_HAWK_1   = { name = "Summon Hawk 1",    id = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 } },
    SUMMON_HAWK_2   = { name = "Summon Hawk 2",    id = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 } },
    ASPECT_HAWK     = { name = "Aspect of the Hawk", id = 13165, ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296 } },
    -- Dec 2026 APL additions (wowsims/forever spell_data_auto_gen.go Ranked tables,
    -- pinned commit 0bc8bf0): Explosive Trap + Volley power the AoE arms below.
    EXPLOSIVE_TRAP  = { name = "Explosive Trap",  id = 13813,   ids = { 13813, 14316, 14317 } },
    VOLLEY          = { name = "Volley",          id = 1510,    ids = { 1510, 14294, 14295 } },

    -- Warrior
    HEROIC_STRIKE   = { name = "Heroic Strike",    id = 78,      ids = { 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286 } },
    REND            = { name = "Rend",             id = 772,     ids = { 772, 6546, 6547, 6548, 11572, 11573, 11574 } },
    OVERPOWER       = { name = "Overpower",        id = 7384,    ids = { 7384, 7887, 11584, 11585 } },
    BLOODTHRILL     = { name = "Bloodthrill",      id = 1289682, ids = { 1289681, 1289682 } },
    MORTAL_STRIKE   = { name = "Mortal Strike",    id = 12294,   ids = { 12294, 21551, 21552, 21553 } },
    BLOODTHIRST     = { name = "Bloodthirst",      id = 23881,   ids = { 23881, 23892, 23893, 23894 } },
    WHIRLWIND       = { name = "Whirlwind",        id = 1680,    ids = { 1680 } },
    EXECUTE         = { name = "Execute",          id = 5308,    ids = { 5308, 20658, 20660, 20661, 20662 } },
    SLAM            = { name = "Slam",             id = 1240193, ids = { 1240193, 1464, 8820, 11604, 11605 } },
    SUNDER_ARMOR    = { name = "Sunder Armor",     id = 7386,    ids = { 7386, 7405, 8380, 11596, 11597 } },
    THUNDER_CLAP    = { name = "Thunder Clap",     id = 6343,    ids = { 6343, 8198, 8204, 8205, 11580, 11581 } },
    DEMO_SHOUT      = { name = "Demoralizing Shout", id = 1160,  ids = { 1160, 6190, 11554, 11555, 11556 } },
    REVENGE         = { name = "Revenge",          id = 6572,    ids = { 6572, 6574, 7379, 11600, 11601, 25288 } },
    SHIELD_SLAM     = { name = "Shield Slam",      id = 23922,   ids = { 23922, 23923, 23924, 23925 } },
    SHIELD_BLOCK    = { name = "Shield Block",     id = 2565,    ids = { 2565 } },
    SHIELD_WALL     = { name = "Shield Wall",      id = 871,     ids = { 871 } },
    LAST_STAND      = { name = "Last Stand",       id = 12975,   ids = { 12975 } },
    HAMSTRING       = { name = "Hamstring",        id = 1715,    ids = { 1715, 7372, 7373 } },
    CLEAVE          = { name = "Cleave",           id = 845,     ids = { 845, 7369, 11608, 11609, 20569 } },
    BATTLE_SHOUT    = { name = "Battle Shout",     id = 6673,    ids = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 } },
    -- Dec 2026 APL additions (spell_data_auto_gen.go): Reckless Swings is a
    -- cooldown-group cast (HUD-tracked; no guide arm yet - its Dec gate context
    -- is unverified). Spearing Strike is gated in the arms/fury evaluators.
    RECKLESS_SWINGS = { name = "Reckless Swings",  id = 1329555, ids = { 1329555 } },
    SPEARING_STRIKE = { name = "Spearing Strike",  id = 1310222, ids = { 1310222 } },

    -- Paladin
    HOLY_STRIKE     = { name = "Holy Strike",      id = 679,     ids = { 679, 678, 1866, 680, 2495, 5569, 10332, 10333 } },
    JUDGEMENT       = { name = "Judgement",        id = 20271,   ids = { 20271 } },
    SEAL_RIGHTEOUSNESS = { name = "Seal of Righteousness", id = 21084, ids = { 21084, 20154, 20287, 20288, 20289, 20290, 20291, 20292, 20293 } },
    SEAL_COMMAND    = { name = "Seal of Command",  id = 20375,   ids = { 20375, 20915, 20918, 20919, 20920 } },
    SEAL_CRUSADER   = { name = "Seal of the Crusader", id = 21082, ids = { 21082, 20162, 20305, 20306, 20307, 20308 } },
    CONSECRATION    = { name = "Consecration",     id = 26573,   ids = { 26573, 20116, 20922, 20923, 20924 } },
    EXORCISM        = { name = "Exorcism",         id = 879,     ids = { 879, 5614, 5615, 10312, 10313, 10314, 415068, 415069, 415070, 415071, 415072, 415073 } },
    -- Forever ladder: 27180 (the TBC rank in classes/paladin.lua how_ids) is
    -- deliberately absent here - this table is Forever's own spell data, and
    -- merging the TBC rank in would claim an id this client does not carry.
    HAMMER_OF_WRATH = { name = "Hammer of Wrath",  id = 24275,   ids = { 24275, 24274, 24239 } },
    HOLY_SHOCK      = { name = "Holy Shock",       id = 20473,   ids = { 20473, 20929, 20930, 25903 } },
    DIVINE_FAVOR    = { name = "Divine Favor",     id = 20216,   ids = { 20216 } },
    HOLY_SHIELD     = { name = "Holy Shield",      id = 20925,   ids = { 20925 } },
    RIGHTEOUS_FURY  = { name = "Righteous Fury",   id = 25780,   ids = { 25780, 407627 } },
    SEAL_FURY       = { name = "Seal of Fury",      id = 20423,   ids = { 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 } },

    -- Rogue
    SINISTER_STRIKE = { name = "Sinister Strike",  id = 1752,    ids = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 } },
    EVISCERATE      = { name = "Eviscerate",       id = 2098,    ids = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300, 31016 } },
    SLICE_AND_DICE  = { name = "Slice and Dice",   id = 5171,    ids = { 5171, 6774 } },
    RUPTURE         = { name = "Rupture",          id = 1943,    ids = { 1943, 8639, 8640, 11273, 11274, 11275 } },
    MUTILATE        = { name = "Mutilate",         id = 1241584, ids = { 399960, 399961, 1241582, 1241584, 1241585, 1241586, 1241588, 1241590 } },
    HEMORRHAGE      = { name = "Hemorrhage",       id = 16511,   ids = { 16511 } },
    BACKSTAB        = { name = "Backstab",         id = 53,      ids = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300 } },
    RIPOSTE         = { name = "Riposte",          id = 14251,   ids = { 14251 } },
    ENVENOM         = { name = "Venom",            id = 1310703, ids = { 1310703 } },
    EXPOSE_ARMOR    = { name = "Expose Armor",     id = 8647,    ids = { 8647, 8649, 8650, 11197, 11198 } },
    -- Dec 2026 APL additions (spell_data_auto_gen.go Ranked tables).
    DEATH_MARK      = { name = "Death Mark",       id = 1325758, ids = { 1316709, 1325756, 1325757, 1325758 } },
    GARROTE         = { name = "Garrote",          id = 11290,   ids = { 703, 8631, 8632, 8633, 11289, 11290 } },
    SHANK           = { name = "Shank",            id = 1329549, ids = { 1329283, 1329549 } },
    -- Vanish rank 2 is the Dec APL's cast (1857; rogue gather cites
    -- spell_data_auto_gen.go Ranked(1856, 1857)).
    VANISH          = { name = "Vanish",           id = 1857,    ids = { 1856, 1857 } },

    -- Druid
    MAUL            = { name = "Maul",             id = 6807,    ids = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 } },
    SWIPE           = { name = "Swipe",            id = 779,     ids = { 779, 780, 769, 9754, 9908, 1264494, 1264497, 1264498, 1264501, 1264502 } },
    DEMO_ROAR       = { name = "Demoralizing Roar", id = 99,     ids = { 99, 1735, 9490, 9747, 9898 } },
    ENRAGE          = { name = "Enrage",           id = 5229,    ids = { 5229 } },
    -- UNVERIFIED: not present in the Wowhead Forever DB. 16857/17390-17392 are the
    -- classic fallback ladder; 784/1070/13424/13752 are the unverified Forever
    -- candidate variants (operator order: "use all the ids for now").
    FAERIE_FIRE_FERAL = { name = "Faerie Fire (Feral)", id = 16857, ids = { 16857, 17390, 17391, 17392, 784, 1070, 13424, 13752 } },
    CLAW            = { name = "Claw",             id = 1082,    ids = { 1082, 3029, 5201, 9849, 9850 } },
    SHRED           = { name = "Shred",            id = 5221,    ids = { 5221, 6800, 8992, 9829, 9830 } },
    RIP             = { name = "Rip",              id = 1079,    ids = { 1079, 9492, 9493, 9752, 9894, 9896 } },
    FEROCIOUS_BITE  = { name = "Ferocious Bite",   id = 22568,   ids = { 1328618, 22568, 22827, 22828, 22829, 31018 } },
    LACERATE        = { name = "Lacerate",         id = 1235827, ids = { 1328617, 1328616, 414644, 1235826, 1235827, 1299332 } },
    PRIMAL_BITE     = { name = "Primal Bite",      id = 1238070, ids = { 407995, 1238069, 1238070, 1238073 } },
    BARKSKIN        = { name = "Barkskin",         id = 22812,   ids = { 22812 } },
    FRENZIED_REGEN  = { name = "Frenzied Regeneration", id = 22842, ids = { 22842 } },
    RAKE            = { name = "Rake",             id = 1822,    ids = { 1822, 1823, 1824, 9904 } },
    RAVAGE          = { name = "Ravage",           id = 6785,    ids = { 6785, 6787, 9866, 9867 } },
    TIGERS_FURY     = { name = "Tiger's Fury",     id = 5217,    ids = { 5217 } },
    -- Dec 2026 adaptive APL (spell_data Talent 1322605; cat-only, energy ceiling).
    SHIFTING_POWER  = { name = "Shifting Power",   id = 1322605, ids = { 1322605 } },
    -- Balance Druid (wowsims/forever druid/balance/defaults.siml)
    MOONKIN_FORM    = { name = "Moonkin Form",     id = 24858,   ids = { 24858 } },
    MOONFIRE        = { name = "Moonfire",         id = 8921,    ids = { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 } },
    INSECT_SWARM    = { name = "Insect Swarm",     id = 5570,    ids = { 5570, 24974, 24975, 24976, 24977 } },
    STARFIRE        = { name = "Starfire",         id = 2912,    ids = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 } },
    WRATH           = { name = "Wrath",            id = 5176,    ids = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 } },
    HURRICANE       = { name = "Hurricane",        id = 16914,   ids = { 16914, 17401, 17402 } },
    INNERVATE       = { name = "Innervate",        id = 29166,   ids = { 29166 } },

    -- Shaman
    FLAME_SHOCK     = { name = "Flame Shock",      id = 8050,    ids = { 8050, 8052, 8053, 10447, 10448, 29228 } },
    STORMSTRIKE     = { name = "Stormstrike",      id = 17364,   ids = { 17364 } },
    EARTH_SHOCK     = { name = "Earth Shock",      id = 8042,    ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 } },
    FIRE_NOVA       = { name = "Fire Nova",        id = 408345,  ids = { 408341, 408342, 408343, 408344, 408345 } },
    LIGHTNING_BOLT  = { name = "Lightning Bolt",   id = 403,     ids = { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208, 408439, 408440, 408441, 408442, 408443, 408472, 408473, 408474, 408475, 408477 } },
    LIGHTNING_SHIELD = { name = "Lightning Shield", id = 324,    ids = { 324, 325, 905, 945, 8134, 10431, 10432 } },
    WATER_SHIELD    = { name = "Water Shield",     id = 408510,  ids = { 408510 } },
    SEARING_TOTEM   = { name = "Searing Totem",    id = 3599,    ids = { 3599, 6363, 6364, 6365, 10437, 10438 } },
    STRENGTH_OF_EARTH = { name = "Strength of Earth Totem", id = 8075, ids = { 8075, 8160, 8161, 10442, 25361 } },
    -- Dec 2026 AoE rotation (spell_data Ranked ladder).
    CHAIN_LIGHTNING = { name = "Chain Lightning",  id = 10605,   ids = { 421, 930, 2860, 10605 } },
    ELEMENTAL_MASTERY = { name = "Elemental Mastery", id = 16166, ids = { 16166 } },
    -- Dec-2026 totem-upkeep rows (ladders cited in classes/shaman.lua:243,382
    -- from spell_data_auto_gen.go Ranked tables).
    WINDFURY_TOTEM  = { name = "Windfury Totem",   id = 8512,  ids = { 8512, 10613, 10614 } },
    MANA_SPRING_TOTEM = { name = "Mana Spring Totem", id = 10497, ids = { 5675, 10495, 10496, 10497 } },
}

-- Registry by Class for /st diag in-game auditing
FG.SPELLS_BY_CLASS = {
    HUNTER = {
        FG.SPELLS.SERPENT_STING, FG.SPELLS.RAPTOR_STRIKE, FG.SPELLS.STRIDER_KICK,
        FG.SPELLS.MONGOOSE_BITE, FG.SPELLS.COUNTERATTACK, FG.SPELLS.HUNTERS_MARK, FG.SPELLS.ARCANE_SHOT,
        FG.SPELLS.MULTI_SHOT, FG.SPELLS.WING_CLIP, FG.SPELLS.IMMOLATION_TRAP,
        FG.SPELLS.AIMED_SHOT, FG.SPELLS.SNIPER_SHOT,
        FG.SPELLS.SUMMON_HAWK_1, FG.SPELLS.SUMMON_HAWK_2,
        FG.SPELLS.ASPECT_HAWK, FG.SPELLS.EXPLOSIVE_TRAP, FG.SPELLS.RAPID_FIRE, FG.SPELLS.VOLLEY,
    },
    WARRIOR = {
        FG.SPELLS.HEROIC_STRIKE, FG.SPELLS.REND, FG.SPELLS.OVERPOWER,
        FG.SPELLS.BLOODTHRILL, FG.SPELLS.MORTAL_STRIKE, FG.SPELLS.BLOODTHIRST,
        FG.SPELLS.WHIRLWIND, FG.SPELLS.EXECUTE, FG.SPELLS.SLAM,
        FG.SPELLS.SUNDER_ARMOR, FG.SPELLS.THUNDER_CLAP, FG.SPELLS.DEMO_SHOUT,
        FG.SPELLS.REVENGE, FG.SPELLS.SHIELD_SLAM, FG.SPELLS.SHIELD_BLOCK,
        FG.SPELLS.SHIELD_WALL, FG.SPELLS.LAST_STAND, FG.SPELLS.HAMSTRING, FG.SPELLS.CLEAVE,
        FG.SPELLS.BATTLE_SHOUT, FG.SPELLS.RECKLESS_SWINGS, FG.SPELLS.SPEARING_STRIKE,
    },
    PALADIN = {
        FG.SPELLS.HOLY_STRIKE, FG.SPELLS.JUDGEMENT, FG.SPELLS.SEAL_RIGHTEOUSNESS,
        FG.SPELLS.SEAL_COMMAND, FG.SPELLS.SEAL_CRUSADER, FG.SPELLS.SEAL_FURY,
        FG.SPELLS.CONSECRATION, FG.SPELLS.EXORCISM, FG.SPELLS.HAMMER_OF_WRATH,
        FG.SPELLS.HOLY_SHOCK, FG.SPELLS.DIVINE_FAVOR, FG.SPELLS.HOLY_SHIELD,
        FG.SPELLS.RIGHTEOUS_FURY,
    },
    ROGUE = {
        FG.SPELLS.SINISTER_STRIKE, FG.SPELLS.EVISCERATE, FG.SPELLS.SLICE_AND_DICE,
        FG.SPELLS.RUPTURE, FG.SPELLS.MUTILATE, FG.SPELLS.HEMORRHAGE,
        FG.SPELLS.BACKSTAB, FG.SPELLS.RIPOSTE, FG.SPELLS.ENVENOM, FG.SPELLS.EXPOSE_ARMOR,
        FG.SPELLS.DEATH_MARK, FG.SPELLS.GARROTE, FG.SPELLS.SHANK, FG.SPELLS.VANISH,
    },
    DRUID = {
        FG.SPELLS.MAUL, FG.SPELLS.SWIPE, FG.SPELLS.DEMO_ROAR, FG.SPELLS.ENRAGE,
        FG.SPELLS.FAERIE_FIRE_FERAL, FG.SPELLS.CLAW, FG.SPELLS.SHRED,
        FG.SPELLS.RIP, FG.SPELLS.FEROCIOUS_BITE, FG.SPELLS.LACERATE,
        FG.SPELLS.PRIMAL_BITE, FG.SPELLS.BARKSKIN, FG.SPELLS.FRENZIED_REGEN,
        FG.SPELLS.RAKE, FG.SPELLS.RAVAGE, FG.SPELLS.TIGERS_FURY, FG.SPELLS.SHIFTING_POWER,
        FG.SPELLS.MOONFIRE, FG.SPELLS.INSECT_SWARM, FG.SPELLS.STARFIRE,
        FG.SPELLS.WRATH, FG.SPELLS.HURRICANE, FG.SPELLS.INNERVATE,
    },
    SHAMAN = {
        FG.SPELLS.FLAME_SHOCK, FG.SPELLS.STORMSTRIKE, FG.SPELLS.EARTH_SHOCK,
        FG.SPELLS.FIRE_NOVA, FG.SPELLS.LIGHTNING_BOLT, FG.SPELLS.LIGHTNING_SHIELD,
        FG.SPELLS.WATER_SHIELD, FG.SPELLS.SEARING_TOTEM, FG.SPELLS.STRENGTH_OF_EARTH,
        FG.SPELLS.CHAIN_LIGHTNING, FG.SPELLS.ELEMENTAL_MASTERY,
        FG.SPELLS.WINDFURY_TOTEM, FG.SPELLS.MANA_SPRING_TOTEM,
    },
}

local SPELL_KEY_BY_NAME = {
    -- Paladin
    ["Holy Strike"] = "holy_strike",
    ["Judgement"] = "judge",
    ["Seal of Righteousness"] = "sor",
    ["Seal of Command"] = "soc",
    ["Seal of the Crusader"] = "sotc",
    ["Seal of Fury"] = "sof",
    ["Consecration"] = "consecration",
    ["Exorcism"] = "exorcism",
    ["Hammer of Wrath"] = "how",
    ["Holy Shock"] = "holy_shock",
    ["Divine Favor"] = "divine_favor",
    ["Holy Shield"] = "holy_shield",
    ["Righteous Fury"] = "rf",
    ["Crusader Strike"] = "cs",

    -- Warrior
    ["Heroic Strike"] = "hs",
    ["Rend"] = "rend",
    ["Overpower"] = "op",
    ["Bloodthrill"] = "bloodthrill",
    ["Mortal Strike"] = "ms",
    ["Bloodthirst"] = "bt",
    ["Whirlwind"] = "ww",
    ["Execute"] = "execute",
    ["Slam"] = "slam",
    ["Sunder Armor"] = "sunder",
    ["Thunder Clap"] = "thunder_clap",
    ["Demoralizing Shout"] = "demo_shout",
    ["Revenge"] = "revenge",
    ["Shield Slam"] = "shield_slam",
    ["Shield Block"] = "shield_block",
    ["Shield Wall"] = "shield_wall",
    ["Last Stand"] = "last_stand",
    ["Hamstring"] = "hamstring",
    ["Cleave"] = "cleave",
    ["Battle Shout"] = "battle_shout",
    ["Reckless Swings"] = "reckless_swings",
    ["Spearing Strike"] = "spearing_strike",

    -- Hunter
    ["Serpent Sting"] = "serpent",
    ["Raptor Strike"] = "raptor",
    ["Strider Kick"] = "strider_kick",
    ["Mongoose Bite"] = "mongoose_bite",
    ["Counterattack"] = "counterattack",
    ["Hunter's Mark"] = "hunters_mark",
    ["Arcane Shot"] = "arcane",
    ["Multi-Shot"] = "multi",
    ["Wing Clip"] = "wing_clip",
    ["Immolation Trap"] = "immolation_trap",
    ["Aimed Shot"] = "aimed",
    ["Sniper Shot"] = "sniper",
    ["Summon Hawk"] = "hawk",
    ["Summon Hawk 1"] = "summon_hawk_1",
    ["Summon Hawk 2"] = "summon_hawk_2",
    ["Aspect of the Hawk"] = "aspect_hawk",
    ["Explosive Trap"] = "explosive_trap",
    ["Volley"] = "volley",

    -- Rogue
    ["Sinister Strike"] = "ss",
    ["Eviscerate"] = "eviscerate",
    ["Slice and Dice"] = "snd",
    ["Rupture"] = "rupture",
    ["Mutilate"] = "mutilate",
    ["Hemorrhage"] = "hemo",
    ["Backstab"] = "backstab",
    ["Riposte"] = "riposte",
    ["Venom"] = "envenom",
    ["Expose Armor"] = "expose",
    ["Death Mark"] = "death_mark",
    ["Garrote"] = "garrote",
    ["Shank"] = "shank",
    ["Vanish"] = "vanish",

    -- Druid
    ["Maul"] = "maul",
    ["Swipe"] = "swipe",
    ["Demoralizing Roar"] = "demo_roar",
    ["Enrage"] = "enrage",
    ["Faerie Fire (Feral)"] = "faerie_fire",
    ["Claw"] = "claw",
    ["Shred"] = "shred",
    ["Rip"] = "rip",
    ["Ferocious Bite"] = "bite",
    ["Lacerate"] = "lacerate",
    ["Primal Bite"] = "primal_bite",
    ["Barkskin"] = "barkskin",
    ["Frenzied Regeneration"] = "frenzied_regen",
    ["Rake"] = "rake",
    ["Ravage"] = "ravage",
    ["Tiger's Fury"] = "tigers_fury",
    ["Shifting Power"] = "shifting_power",
    ["Moonfire"] = "moonfire",
    ["Insect Swarm"] = "insect_swarm",
    ["Starfire"] = "starfire",
    ["Wrath"] = "wrath",
    ["Hurricane"] = "hurricane",
    ["Innervate"] = "innervate",

    -- Shaman
    ["Flame Shock"] = "flameshock",
    ["Stormstrike"] = "stormstrike",
    ["Earth Shock"] = "earthshock",
    ["Fire Nova"] = "firenova",
    ["Lightning Bolt"] = "weave",
    ["Lightning Shield"] = "lightningshield",
    ["Water Shield"] = "watershield",
    ["Searing Totem"] = "searing",
    ["Strength of Earth Totem"] = "strength_of_earth",
    ["Windfury Totem"] = "windfury_totem",
    ["Mana Spring Totem"] = "mana_spring_totem",
    ["Chain Lightning"] = "chain_lightning",
    ["Elemental Mastery"] = "elemental_mastery",
}

FG.SPELLS_BY_NAME = {}
for _, sp in pairs(FG.SPELLS) do
    if type(sp) == "table" and sp.name then
        FG.SPELLS_BY_NAME[sp.name] = sp
    end
end

-- Spec membership for the Forever Main HUD, derived from the evaluators below:
-- each list is the HUD keys (SPELL_KEY_BY_NAME) of every out.action the matching
-- evaluate_<class> arm can emit, guide-action names mapped through the same
-- overrides get_guide_slots uses (raptor_strike -> raptor, ea -> expose,
-- demoralizing_roar -> demo_roar, ferocious_bite -> bite). Rogue's shared rows
-- (riposte..eviscerate, spec-independent) repeat per spec with that spec's
-- builder; shaman "general" is evaluate_shaman's enhancement fallthrough;
-- druid "caster" emits no action (hold-only arm), so its empty list resolves
-- to the full union in get_hud_slots instead of an empty HUD. Pinned against
-- the evaluator source by tests/forever_hud_templates_state.lua.
FG.HUD_SPEC_ACTIONS = {
    WARRIOR = {
        prot = { "last_stand", "shield_wall", "shield_block", "shield_slam", "bt", "ms",
            "revenge", "sunder", "thunder_clap", "demo_shout", "rend", "cleave", "hs" },
        arms = { "op", "spearing_strike", "sunder", "ms", "ww", "slam", "rend",
            "execute", "cleave", "hs", "hamstring" },
        fury = { "op", "spearing_strike", "execute", "sunder", "bt", "ww", "cleave",
            "hs", "rend", "hamstring" },
        general = { "op", "execute", "rend", "sunder", "hs" },
    },
    PALADIN = {
        prot = { "rf", "judge", "sof", "sor", "consecration", "holy_shock",
            "holy_shield", "holy_strike", "exorcism" },
        shockadin = { "judge", "consecration", "soc", "sor", "holy_strike",
            "divine_favor", "holy_shock", "how", "exorcism" },
        ret = { "judge", "how", "holy_strike", "sof", "sor", "soc",
            "consecration", "exorcism" },
        general = { "sor", "judge", "holy_strike", "how", "consecration", "exorcism" },
    },
    HUNTER = {
        melee = { "explosive_trap", "raptor", "hunters_mark", "immolation_trap",
            "mongoose_bite", "counterattack", "strider_kick", "summon_hawk_1", "summon_hawk_2", "wing_clip" },
        ranged = { "rapid_fire", "hunters_mark", "explosive_trap", "raptor",
            "strider_kick", "mongoose_bite", "counterattack", "immolation_trap", "wing_clip",
            "volley", "multi", "serpent", "summon_hawk_1", "summon_hawk_2", "arcane", "aimed", "sniper" },
    },
    ROGUE = {
        combat_ss = { "riposte", "expose", "garrote", "vanish", "shank", "death_mark",
            "rupture", "snd", "eviscerate", "ss" },
        combat_bs = { "riposte", "expose", "garrote", "vanish", "shank", "death_mark",
            "rupture", "snd", "eviscerate", "backstab" },
        sub_bs = { "riposte", "expose", "garrote", "vanish", "shank", "death_mark",
            "rupture", "snd", "eviscerate", "backstab" },
        mutilate = { "riposte", "expose", "garrote", "vanish", "shank", "death_mark",
            "rupture", "snd", "eviscerate", "mutilate" },
        hemo = { "riposte", "expose", "garrote", "vanish", "shank", "death_mark",
            "rupture", "snd", "eviscerate", "hemo" },
    },
    DRUID = {
        bear = { "barkskin", "frenzied_regen", "faerie_fire", "demo_roar",
            "primal_bite", "lacerate", "swipe", "maul" },
        cat = { "ravage", "faerie_fire", "rip", "bite", "shifting_power", "shred",
            "rake", "claw" },
        balance = { "innervate", "hurricane", "moonfire", "insect_swarm", "starfire",
            "wrath" },
        caster = {},
    },
    SHAMAN = {
        elemental = { "strength_of_earth", "searing", "mana_spring_totem",
            "windfury_totem", "elemental_mastery", "chain_lightning", "firenova",
            "flameshock", "weave" },
        enhancement = { "watershield", "windfury_totem", "strength_of_earth",
            "mana_spring_totem", "chain_lightning", "firenova", "flameshock",
            "stormstrike", "earthshock", "weave" },
        general = { "watershield", "windfury_totem", "strength_of_earth",
            "mana_spring_totem", "chain_lightning", "firenova", "flameshock",
            "stormstrike", "earthshock", "weave" },
    },
}

-- MAIN HUD IS ROTATION-ONLY (operator rule 2026-12-15): the Main HUD tracks
-- low-cooldown rotational abilities only. Long class cooldowns live on the
-- right Utility HUD (utility_hud.lua), totems/shields on the left Class Tools
-- HUD or the stance icon, and buff/proc/debuff durations on the aura rows.
-- These evaluator actions still prompt through the guide frame but are never
-- offered as Main HUD slots (get_hud_slots filters them from both the union
-- and the spec-resolved sets; FG.SPELLS_BY_CLASS keeps them for the guide).
-- Adding a key here requires an existing covering face (see audit check in
-- tests/forever_hud_templates_state.lua).
FG.MAIN_HUD_EXCLUDE = {
    HUNTER = {
        rapid_fire = true,   -- 5 min class cooldown -> right Utility HUD (+ buff aura duration)
        aspect_hawk = true,  -- permanent aspect identity -> hunter aspect icon / stance surface
    },
    WARRIOR = {
        shield_wall = true,    -- long defensive cooldown -> Utility HUD
        last_stand = true,     -- long defensive cooldown -> Utility HUD
        reckless_swings = true, -- Forever burst cooldown -> Utility HUD
        battle_shout = true,   -- maintained shout buff -> Class Tools / aura buff row
        bloodthrill = true,    -- proc state -> aura buff row
    },
    PALADIN = {
        divine_favor = true, -- long burst cooldown -> Utility HUD
        rf = true,           -- long duration buff -> Class Tools (owned there on every family since 2.3.3)
    },
    ROGUE = {
        vanish = true, -- long class cooldown -> Utility HUD
    },
    DRUID = {
        barkskin = true,       -- defensive cooldown -> Utility HUD
        frenzied_regen = true, -- defensive cooldown -> Utility HUD
        innervate = true,      -- long mana cooldown -> Utility HUD
        enrage = true,         -- 1 min bear cooldown -> Utility HUD
        tigers_fury = true,    -- absent on Forever; Class Tools / aura buff row
    },
    SHAMAN = {
        elemental_mastery = true, -- long burst cooldown -> Utility HUD
        searing = true,           -- fire totem maintenance -> Class Tools totem clock
        windfury_totem = true,    -- air totem maintenance -> Class Tools totem clock
        strength_of_earth = true, -- earth totem maintenance -> Class Tools totem clock
        mana_spring_totem = true, -- water totem maintenance -> Class Tools totem clock
        watershield = true,       -- shield identity/count -> stance icon; duration -> Class Tools (408510, 2.3.3)
        lightningshield = true,   -- shield identity/count -> stance icon; duration -> Class Tools
    },
}

-- True when a key is a Main HUD rotation slot for the class (not in the
-- class-cooldown / non-rotation exclusion table).
---@param class string
---@param key string
function FG.is_main_hud_key(class, key)
    local excluded = FG.MAIN_HUD_EXCLUDE[class]
    return excluded == nil or excluded[key] ~= true
end

-- Forever Main HUD slots for a class. With a resolved spec the spell slots are
-- filtered to that spec's evaluator-emitted actions (HUD_SPEC_ACTIONS above),
-- and FG.MAIN_HUD_EXCLUDE always drops class cooldowns / non-rotation entries
-- (rotation-only Main HUD rule); the trinkets always ride along (visibility is
-- the toggle's job, not the slot list's). A nil spec, an unknown spec, or a
-- spec whose arm emits nothing (druid caster) returns the full spec-blind
-- union, so the HUD can never come up empty from an unresolvable spec.
-- Callers that curate toggles (the options panel, the dashboard) call with no
-- spec and keep the union (rotation slots only).
---@param class string
---@param spec string?
function FG.get_hud_slots(class, spec)
    class = class or "WARRIOR"
    local list = FG.SPELLS_BY_CLASS[class]
    if not list then return nil end
    local allow = nil
    if type(spec) == "string" then
        local by_spec = FG.HUD_SPEC_ACTIONS[class]
        local actions = by_spec and by_spec[spec]
        if type(actions) == "table" and #actions > 0 then
            allow = {}
            for i = 1, #actions do
                allow[actions[i]] = true
            end
        end
    end
    local slots = {}
    for i = 1, #list do
        local sp = list[i]
        local key = SPELL_KEY_BY_NAME[sp.name] or string.lower(sp.name:gsub("%s+", "_"))
        if FG.is_main_hud_key(class, key) and (allow == nil or allow[key] == true) then
            slots[#slots + 1] = {
                key = key,
                title = sp.name,
                kind = "spell",
                spell = sp.id,
                spell_name = sp.name,
                ids = sp.ids,
            }
        end
    end
    slots[#slots + 1] = { key = "trinket1", title = "Trinket 1", kind = "trinket", inv_slot = 13 }
    slots[#slots + 1] = { key = "trinket2", title = "Trinket 2", kind = "trinket", inv_slot = 14 }
    return slots
end

-- The spec the Forever HUD rows are built for at creation time: the same
-- per-class resolvers the evaluators fall back to, run over the given inputs
-- (empty when the caller has no gather inputs yet, so the answers ride the
-- resolvers' spell-known probes). Nil for a class with no resolver.
---@param class string
---@param inputs table?
function FG.resolve_hud_spec(class, inputs)
    inputs = inputs or {}
    if class == "WARRIOR" then
        return FG.resolve_warrior_spec(inputs)
    elseif class == "PALADIN" then
        return FG.resolve_paladin_spec(inputs)
    elseif class == "HUNTER" then
        return FG.resolve_hunter_spec(inputs)
    elseif class == "ROGUE" then
        return FG.resolve_rogue_spec(inputs)
    elseif class == "DRUID" then
        return FG.resolve_druid_spec(inputs)
    elseif class == "SHAMAN" then
        return FG.resolve_shaman_spec(inputs)
    end
    return nil
end

-- The guide's slot keys are the evaluator's action names; a few differ from the
-- HUD slot keys (SPELL_KEY_BY_NAME), which stay untouched (hud_show_<key> toggles).
local GUIDE_KEY_OVERRIDE = {
    ["Raptor Strike"] = "raptor_strike",
    ["Expose Armor"] = "ea",
    ["Demoralizing Roar"] = "demoralizing_roar",
    ["Ferocious Bite"] = "ferocious_bite",
}

-- D5 (audit 2026-11-05): cooldown swipe keys for the guide frame. nextaction_ui
-- derives the per-frame field names as cooldown_key .. "_remaining" / "_duration" /
-- "_expires" (nextaction_ui.lua:383-387) and only arms set_icon_cooldown for slots
-- that name one (nextaction_ui.lua:727-740), so a slot without cooldown_key never
-- swipes. Keys are keyed by the guide slot key (post-GUIDE_KEY_OVERRIDE) and name
-- the input the class gather feeds on Forever: the CD_SPELL_BY_FIELD entry minus
-- the "_remaining" suffix. Spells with no cooldown input (dots, seals, rage dumps,
-- procs, maintains that ride a due flag, rogue energy spenders - the class side
-- carries no cooldown_key for those either) stay keyless. swipe_duration is the
-- display fallback only (classes/warrior.lua:913-914: a real cooldown always
-- carries the client-reported length); values are the class slots' own stated
-- fallbacks, otherwise the 1.5 s frame-safe generic (marked FALLBACK below - an
-- unwritten remaining read is a proven no-op in set_icon_cooldown, never a wrong
-- swipe). Hunter gathers feed <base>_remaining_cd, which the frame's
-- cooldown_key .. "_remaining" shape cannot address, so hunter keys are structural
-- until the gather names align (filed follow-up); the sniper and multi keys do
-- resolve today through the gather's live-cast <base>_remaining feeds.
local FG_GUIDE_SWIPE = {
    -- Warrior (classes/warrior.lua:3674-3699: 1.5 s display fallback convention;
    -- thunder_clap slot ibid.:964-965; the gather feeds <key>_remaining pairs).
    op = { "op", 1.5 },
    ms = { "ms", 1.5 }, -- FALLBACK (no class-stated value; client length wins)
    bt = { "bt", 1.5 }, -- FALLBACK (no class-stated value; client length wins)
    ww = { "ww", 1.5 }, -- FALLBACK (no class-stated value; client length wins)
    execute = { "execute", 1.5 },
    slam = { "slam", 1.5 },
    thunder_clap = { "tc", 1.5 },
    demo_shout = { "demo", 1.5 }, -- FALLBACK (no class-stated value)
    revenge = { "revenge", 1.5 }, -- FALLBACK (no class-stated value)
    shield_slam = { "shield_slam", 1.5 }, -- FALLBACK (no class-stated value)
    shield_block = { "shield_block", 1.5 }, -- FALLBACK (no class-stated value)
    shield_wall = { "shield_wall", 1.5 }, -- FALLBACK (no class-stated value)
    last_stand = { "last_stand", 1.5 }, -- FALLBACK (no class-stated value)
    -- Paladin (classes/paladin.lua:3842-3867 ret set, 4025-4044 prot set).
    holy_strike = { "holy_strike", 1.5 }, -- FALLBACK (Forever sim: no cooldown; dark)
    judge = { "judge", 8 },
    consecration = { "consecration", 8 },
    exorcism = { "exorcism", 15 },
    how = { "how", 6 },
    holy_shock = { "holy_shock", 1.5 }, -- FALLBACK (no class-stated value; dark on Forever)
    divine_favor = { "divine_favor", 1.5 }, -- FALLBACK (no class-stated value)
    holy_shield = { "holy_shield", 10 },
    -- Hunter (structural until the gather names align - see note above; aimed and
    -- sniper durations are the class slots' own: classes/hunter.lua:2686,2704-2705;
    -- multi rides the live-cast feed at the classic 0.5 s cast - FALLBACK,
    -- unverified for Forever).
    raptor_strike = { "raptor_strike", 1.5 },
    mongoose_bite = { "mongoose_bite", 1.5 },
    strider_kick = { "strider_kick", 1.5 },
    immolation_trap = { "immolation_trap", 1.5 },
    summon_hawk_1 = { "summon_hawk", 1.5 },
    summon_hawk_2 = { "summon_hawk", 1.5 },
    wing_clip = { "wing_clip", 1.5 },
    aspect_hawk = { "hawk", 1.5 },
    arcane = { "arcane", 1.5 },
    multi = { "multi", 0.5 },
    aimed = { "aimed", 2.0 },
    sniper = { "sniper", 4.0 },
    -- Druid (frenzied_regen duration is the class slot's own:
    -- classes/druid.lua:2341-2342; the rest are FALLBACK/display-only).
    enrage = { "enrage", 1.5 },
    primal_bite = { "primal_bite", 1.5 },
    barkskin = { "barkskin", 1.5 },
    frenzied_regen = { "frenzied_regen", 180 },
    -- Shaman (stormstrike 10 s: classes/shaman.lua:118-124, families with no
    -- sourced value keep the shipped 10 s; flameshock 12 s and firenova 15 s are
    -- the class slots' own: classes/shaman.lua:2948-2949,2952. flameshock follows
    -- the class's debuff-window convention (flameshock_remaining), not the map's
    -- shared shock global (shock_remaining).)
    stormstrike = { "stormstrike", 8 },
    flameshock = { "flameshock", 12 },
    firenova = { "firenova", 15 },
}

---@param class string
function FG.get_guide_slots(class)
    class = class or "WARRIOR"
    local list = FG.SPELLS_BY_CLASS[class]
    if not list then return nil end
    local slots = {}
    for i = 1, #list do
        local sp = list[i]
        local key = GUIDE_KEY_OVERRIDE[sp.name] or SPELL_KEY_BY_NAME[sp.name] or string.lower(sp.name:gsub("%s+", "_"))
        local swipe = FG_GUIDE_SWIPE[key]
        slots[#slots + 1] = {
            key = key,
            spell_id = sp.id,
            spell_name = sp.name,
            name_suffix = "Icon" .. key,
            ids = sp.ids,
            cooldown_key = swipe and swipe[1] or nil,
            swipe_duration = swipe and swipe[2] or nil,
        }
    end
    if class == "PALADIN" then
        slots[#slots + 1] = {
            key = "twist",
            spell_id = 20375,
            name_suffix = "TwistLeft",
            level = 8,
            overlay = {
                spell_id = 20293,
                name_suffix = "TwistRight",
                size = { 22.5, 45 },
                offset = { 11.25, 0 },
                keep_aspect = true,
            },
        }
        slots[#slots + 1] = { key = "sob", spell_id = 20293, name_suffix = "IconBlood", level = 5 }
        slots[#slots + 1] = { key = "cs", spell_id = 35395, name_suffix = "IconCS", level = 1 }
    elseif class == "ROGUE" then
        slots[#slots + 1] = { key = "builder", name_suffix = "IconBuilder" }
    end
    return slots
end

local fg_hud_state_reused = {}
-- Target-HP fraction test for the Execute / Hammer-of-Wrath glow cues, secret-safe.
-- A restricted Forever client keeps type() == "number" on UnitHealth / UnitHealthMax
-- readings, but EVERY comparison or division on such a value raises inside addon code.
-- compat's api.UnitHealth / api.UnitHealthMax already degrade a secret read to nil; the
-- raw globals are only the absent-compat fallback, so both are probed with
-- canaccessvalue here (the polyfilled form the checker narrows through, matching
-- is_ready above). An unreadable pair is UNKNOWN: no cue, never a guessed "below 20 %".
---@param api table
---@param threshold number
local function target_hp_fraction_below(api, threshold)
    ---@type function?
    local hp_fn = (api and api.UnitHealth) or rawget(_G, "UnitHealth")
    ---@type function?
    local max_fn = (api and api.UnitHealthMax) or rawget(_G, "UnitHealthMax")
    if type(hp_fn) ~= "function" or type(max_fn) ~= "function" then
        return false
    end
    local max_hp = max_fn("target")
    if type(max_hp) ~= "number" then
        return false
    end
    if canaccessvalue and not canaccessvalue(max_hp) then
        return false
    end
    if max_hp <= 0 then
        return false
    end
    local hp = hp_fn("target")
    if type(hp) ~= "number" then
        return false
    end
    if canaccessvalue and not canaccessvalue(hp) then
        return false
    end
    return (hp / max_hp) < threshold
end

---@param class string|table
---@param self table
---@param slot table|number
---@param now? number
function FG.get_hud_state(class, self, slot, now)
    if type(class) == "table" then
        now = slot
        slot = self
        self = class
    end
    ---@cast slot table
    if not slot or slot.kind == "trinket" then return nil end
    local api = st and st.api ---@type STApi?
    if not api then return nil end
    now = now or (api.get_time and api.get_time() or 0)
    ---@cast now number
    local spell_query = slot.spell_name or slot.spell
    if not spell_query then return nil end

    local rem, dur = 0, 0
    local start, duration
    -- The fifth return is compat's restriction flag: true only when the client handed
    -- back secret timing and no readable fallback answered. It is nil on every
    -- classic-line family, so the classic read below is untouched by it.
    local restricted, _
    if api.GetSpellCooldown then
        start, duration, _, _, restricted = api.GetSpellCooldown(spell_query)
        if canaccessvalue(duration) then
            if (not start or duration == 0) and slot.spell then
                local fb_restricted
                start, duration, _, _, fb_restricted = api.GetSpellCooldown(slot.spell)
                -- This slot's own spell id is the final answer for the slot: a readable
                -- fallback (zeros included) means the timing IS known, so its verdict
                -- replaces the name query's flag instead of only ever setting it.
                if restricted then
                    restricted = fb_restricted == true
                end
            end
        end
        if canaccessallvalues(duration, start) then
            if start and duration and duration > 0 and start > 0 then
                rem = (start + duration) - now
                if rem < 0 then rem = 0 end
                dur = duration
            end
        end
    end
    -- A restricted read with no readable duration is unknown, not ready: rem/dur stay
    -- 0 (no swipe invented from the secret value) and the state carries the flag so a
    -- consumer can render unknown instead of an idle slot. The GCD echo below is
    -- skipped as well - a swipe that expires still reads as "ready". Classic-line
    -- families always pass restricted == nil, so nothing there changes.
    local restricted_state = restricted == true and dur <= 0

    -- Per-guardian Summon Hawk faces (operator order 2026-12-21): slots
    -- summon_hawk_1/2 paint from the deterministic CTH cast recorder's own
    -- 18s entries (each guardian's start/duration/remaining), never from the
    -- shared spell cooldown - slot 2 hard-empties when only one guardian is
    -- up. Falls through to the normal read when the recorder is unavailable.
    if (slot.key == "summon_hawk_1" or slot.key == "summon_hawk_2")
        and st.class_tools_hud and type(st.class_tools_hud.get_hawk_entries) == "function" then
        local hawk_index = slot.key == "summon_hawk_1" and 1 or 2
        local ok_entries, entries = pcall(st.class_tools_hud.get_hawk_entries, now)
        local entry = (ok_entries and type(entries) == "table") and entries[hawk_index] or nil
        local hawk_state = {
            remaining = nil, duration = nil, start = nil, reverse = nil,
            text_remaining = nil, desaturate = nil, usable = nil, in_range = nil,
            glow = nil, count = nil, texture = nil, hidden = nil,
            -- Addon-tracked timing: the HUD must not run the client cooldown-secrecy
            -- probe on these faces (hud.lua HUD.paint). In combat Forever shrouds
            -- cooldowns, and that probe would replace the guardian timers with the
            -- shared ability cooldown even though the numbers came from the recorder.
            recorder = true,
        }
        if type(entry) == "table" and type(entry.remaining) == "number" and entry.remaining > 0 then
            hawk_state.remaining = entry.remaining
            hawk_state.duration = entry.duration
            hawk_state.start = entry.start
            hawk_state.text_remaining = entry.remaining
            return hawk_state
        end
        hawk_state.hidden = true
        return hawk_state
    end

    -- If ability is not on cooldown, show the running GCD swipe. The addon already
    -- tracks the GCD (self.gcd, as every class hud_gcd_remaining does), so read that
    -- instead of re-asking the client once per slot per tick; the probe query is only
    -- the fallback when no tracked GCD exists.
    local gcd_object, gcd_on_gcd
    if rem <= 0 and not restricted_state then
        local g = self and self.gcd
        -- Same probe-before-compare rule as is_ready above: a secret keeps
        -- type() == "number" but raises on the first arithmetic/comparison.
        if type(g) == "table" and type(g.expires) == "number"
            and not (type(st.api) == "table" and st.api.is_secret and st.api.is_secret(g.expires)) then
            local g_rem = g.expires - now
            if g_rem > 0 then
                local g_dur = g.spell_length or g.duration or 1.5
                if type(st.api) == "table" and st.api.is_secret and st.api.is_secret(g_dur) then
                    g_dur = 1.5
                end
                rem = g_rem
                dur = g_dur
            end
        elseif type(g) == "table" and g.gcd_object ~= nil then
            -- Forever object channel (2026-11-09): while cooldown timing is restricted the
            -- numeric expiry is absent, but LibGlobalCooldown carries the opaque GCD handle.
            -- Hand it to paint; it feeds the native sink and never reads a number.
            gcd_object = g.gcd_object
            gcd_on_gcd = g.gcd_on_gcd == true
        elseif api.GetSpellCooldown then
            local g_probe = (st and st.gcd_probe_spell_id) or 61304
            local g_start, g_dur = api.GetSpellCooldown(g_probe)
            if canaccessallvalues(g_dur, g_start) then
                if g_start and g_dur and g_dur > 0 and g_dur <= 1.51 and g_start > 0 then
                    local g_rem = (g_start + g_dur) - now
                    if g_rem > 0 then
                        rem = g_rem
                        dur = g_dur
                    end
                end
            end
        end
    end

    local usable = true
    if api.IsSpellUsable then
        local ok, is_usable, no_mana = pcall(api.IsSpellUsable, spell_query)
        if (not ok or is_usable == nil) and slot.spell then
            ok, is_usable, no_mana = pcall(api.IsSpellUsable, slot.spell)
        end
        if ok and (is_usable == false or no_mana == true) then
            usable = false
        end
    end

    local in_range = true
    if api.IsSpellInRange and UnitExists and UnitExists("target") then
        local ok, r = pcall(api.IsSpellInRange, spell_query, "target")
        if (not ok or r == nil) and slot.spell then
            ok, r = pcall(api.IsSpellInRange, slot.spell, "target")
        end
        if ok and r == 0 then
            in_range = false
        end
    end

    -- Dynamic proc / condition glow
    local glow = false
    local k = slot.key
    if k == "exorcism" then
        if rem <= 0 and UnitExists and UnitExists("target") then
            -- SEC-3/M6 (2026-11-06): the creature type is an identity read and is
            -- restricted on Mainline-code clients. api.UnitCreatureType answers nil when
            -- it cannot be read; nil is UNKNOWN, not "not undead", so no undead/demon
            -- specific cue is emitted from a fact we do not have.
            local creature_type = api.UnitCreatureType and api.UnitCreatureType("target")
            if creature_type == "Undead" or creature_type == "Demon" then
                glow = true
            end
        end
    elseif k == "how" or k == "execute" then
        -- Both cues fire on the same reading: the target is below 20 % health.
        if rem <= 0 and UnitExists and UnitExists("target") then
            if target_hp_fraction_below(api, 0.2) then
                glow = true
            end
        end
    elseif k == "op" or k == "revenge" or k == "riposte" or k == "mongoose_bite" or k == "counterattack" then
        if rem <= 0 and usable then
            glow = true
        end
    end

    fg_hud_state_reused.remaining = rem
    fg_hud_state_reused.duration = dur
    fg_hud_state_reused.text_remaining = (rem > 0 and dur > 2) and rem or nil
    fg_hud_state_reused.desaturate = (rem > 0 and dur > 1.51) and true or false
    fg_hud_state_reused.usable = usable
    fg_hud_state_reused.in_range = in_range
    fg_hud_state_reused.glow = glow
    fg_hud_state_reused.hidden = nil
    fg_hud_state_reused.restricted = nil
    -- Forever GCD object channel (plain handle + plain NeverSecret bool); the HUD uses it
    -- only when it is present, and the object path never reads a number out of it.
    fg_hud_state_reused.cooldown_object = gcd_object
    fg_hud_state_reused.on_gcd = gcd_object ~= nil and gcd_on_gcd or nil
    if restricted_state then
        fg_hud_state_reused.restricted = true
    end

    return fg_hud_state_reused
end

--=========================================================================================
-- Spec Resolvers (detects active spec for each class on WoW Forever)
-- Leveling characters without talents smoothly resolve to "general" baseline
--=========================================================================================
---@param inputs table
function FG.resolve_warrior_spec(inputs)
    inputs = inputs or {}
    if inputs.is_shield_equipped == true or inputs.has_shield == true or is_known(inputs, "Shield Slam", "shield_slam_known") or inputs.prot == true then
        return "prot"
    elseif is_known(inputs, "Mortal Strike", "ms_known") then
        return "arms"
    elseif is_known(inputs, "Bloodthirst", "bt_known") then
        return "fury"
    else
        return "general"
    end
end

---@param inputs table
function FG.resolve_paladin_spec(inputs)
    inputs = inputs or {}
    if inputs.is_shield_equipped == true or inputs.has_shield == true
        or inputs.fcfs_mode == "prot_forever" or inputs.fcfs_mode == "prot"
        or is_known(inputs, "Holy Shield", "holy_shield_known") then
        return "prot"
    elseif is_known(inputs, "Holy Shock", "holy_shock_known") then
        return "shockadin"
    elseif is_known(inputs, "Seal of Command", "soc_known") then
        return "ret"
    else
        return "general"
    end
end

---@param inputs table
function FG.resolve_hunter_spec(inputs)
    if is_known(inputs, "Strider Kick", "strider_kick_known") or inputs.melee_spec == true then
        return "melee"
    else
        return "ranged"
    end
end

---@param inputs table
function FG.resolve_rogue_spec(inputs)
    if is_known(inputs, "Mutilate", "mutilate_known") then
        return "mutilate"
    elseif is_known(inputs, "Hemorrhage", "hemo_known") then
        return "hemo"
    elseif inputs.mh_is_dagger == true then
        return "combat_bs"
    else
        return "combat_ss"
    end
end

---@param inputs table
function FG.resolve_druid_spec(inputs)
    inputs = inputs or {}
    if inputs.form == "bear" or inputs.shapeshift_form == 1 or inputs.form_index == 1 then
        return "bear"
    elseif inputs.form == "cat" or inputs.shapeshift_form == 3 or inputs.form_index == 3 then
        return "cat"
    elseif inputs.form == "balance" or inputs.form == "moonkin"
        or inputs.shapeshift_form == 5 or inputs.form_index == 5
        or is_known(inputs, "Moonkin Form", "moonkin_known") then
        return "balance"
    else
        return "caster"
    end
end

---@param inputs table
function FG.resolve_shaman_spec(inputs)
    if is_known(inputs, "Stormstrike", "stormstrike_known") or is_known(inputs, "Maelstrom Weapon", "mw_known") then
        return "enhancement"
    elseif is_known(inputs, "Elemental Mastery", "elemental_mastery_known") or inputs.elemental == true then
        return "elemental"
    else
        return "general"
    end
end

--=========================================================================================
-- 1. WARRIOR (Protection, Arms, Fury, General Leveling)
-- Based on wowsims/forever warrior APLs: arms.apl.json, fury.apl.json, protection/default.apl.json
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_warrior(spec, inputs, out)
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_warrior_spec(inputs)
    local rage = type(inputs.rage) == "number" and inputs.rage or 0
    local hp_pct = type(inputs.target_health_pct) == "number" and inputs.target_health_pct or 100
    local is_execute = hp_pct < (inputs.execute_pct or 20) or inputs.victory_rush == true

    out.rotation_key = spec

    -- D4 (audit 2026-11-05, filed skeleton): the target_count arms below (prot
    -- Thunder Clap, the three Cleave arms) have no Forever producer - the enemy-
    -- count sensor does not exist (classes/warrior.lua:437-445; the gather never
    -- feeds target_count on any family), so they are unreachable in-game. They
    -- stay pinned for direct callers (tests/forever_guide_state.lua:84-85) until
    -- the sensor lands; removal would widen the fallthrough arms at evaluator
    -- level, so this lane keeps them and documents the gap instead.

    if spec == "prot" then
        -- PROTECTION WARRIOR (Tank) - wowsims/forever warrior protection/default.apl.json
        local player_hp = type(inputs.player_health_pct) == "number" and inputs.player_health_pct or 100
        if is_known(inputs, "Last Stand", "last_stand_known") and player_hp <= 40 and is_ready(inputs.last_stand_remaining) then
            out.action = "last_stand"
            out.spell_name = "Last Stand"
        elseif is_known(inputs, "Shield Wall", "shield_wall_known") and player_hp <= 35 and is_ready(inputs.shield_wall_remaining) then
            out.action = "shield_wall"
            out.spell_name = "Shield Wall"
        elseif is_known(inputs, "Shield Block", "shield_block_known") and (inputs.shield_block_active ~= true) and is_ready(inputs.shield_block_remaining)
            and (rage >= 40 or (type(inputs.shield_slam_remaining) == "number" and inputs.shield_slam_remaining <= 1.5)) then
            out.action = "shield_block"
            out.spell_name = "Shield Block"
        elseif is_known(inputs, "Shield Slam", "shield_slam_known") and is_ready(inputs.shield_slam_remaining) and rage >= 20 then
            out.action = "shield_slam"
            out.spell_name = "Shield Slam"
        elseif is_known(inputs, "Bloodthirst", "bt_known") and is_ready(inputs.bt_remaining) and rage >= 30 then
            out.action = "bt"
            out.spell_name = "Bloodthirst"
        elseif is_known(inputs, "Mortal Strike", "ms_known") and is_ready(inputs.ms_remaining) and rage >= 30 then
            out.action = "ms"
            out.spell_name = "Mortal Strike"
        elseif is_known(inputs, "Revenge", "revenge_known") and inputs.revenge_usable == true and is_ready(inputs.revenge_remaining) and rage >= 5 then
            out.action = "revenge"
            out.spell_name = "Revenge"
        elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5 or (type(inputs.sunder_remaining) == "number" and inputs.sunder_remaining <= 10)) and rage >= 15 then
            out.action = "sunder"
            out.spell_name = "Sunder Armor"
        -- D4 (filed): no Forever target_count producer - unreachable in-game.
        elseif is_known(inputs, "Thunder Clap", "tc_known") and (inputs.tc_active ~= true) and is_ready(inputs.tc_remaining) and (inputs.target_count and inputs.target_count > 1) and rage >= 20 then
            out.action = "thunder_clap"
            out.spell_name = "Thunder Clap"
        elseif is_known(inputs, "Demoralizing Shout", "demo_known") and (inputs.demo_active ~= true) and is_ready(inputs.demo_remaining) and rage >= 10 then
            out.action = "demo_shout"
            out.spell_name = "Demoralizing Shout"
        elseif is_known(inputs, "Rend", "rend_known") and inputs.rend_active ~= true and rage >= 10 then
            out.action = "rend"
            out.spell_name = "Rend"
        elseif inputs.hs_queued == true or inputs.cleave_queued == true then
            out.hold = true
            out.hold_text = "RIDE"
        -- D4 (filed): no Forever target_count producer - the cleave leg is
        -- unreachable in-game; without it this arm is the hs dump.
        elseif rage >= (inputs.hs_rage_floor or 20) or (inputs.shield_slam_known ~= true and inputs.sunder_known ~= true and rage >= (inputs.hs_cost or 15)) then
            out.action = (inputs.target_count and inputs.target_count > 1 and is_known(inputs, "Cleave", "cleave_known")) and "cleave" or "hs"
            out.spell_name = out.action == "cleave" and "Cleave" or "Heroic Strike"
        else
            out.hold = true
            out.hold_text = "HOLD"
        end
        return out
    end

    if spec == "arms" then
        -- ARMS WARRIOR
        local op_proc = (type(inputs.overpower_remaining) == "number" and inputs.overpower_remaining > 0) or inputs.bloodthrill_active == true
        if is_known(inputs, "Overpower", "op_known") and op_proc and is_ready(inputs.op_remaining) and rage >= 5 then
            out.action = "op"
            out.spell_name = "Overpower"
        -- Dec APL: Spearing Strike vs dragonkin/giant (bridge creature-type gate).
        elseif is_known(inputs, "Spearing Strike", "spearing_known") and inputs.spearing_suitable == true and not is_execute and is_ready(inputs.spearing_remaining) and rage >= 15 then
            out.action = "spearing_strike"
            out.spell_name = "Spearing Strike"
        elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true
            and inputs.target_count == 1 and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5
                or (type(inputs.sunder_remaining) == "number" and inputs.sunder_remaining <= 10)) and rage >= 15 then
            -- Dec APL arms rows 6-7: Sunder leads, single-target only (explicit
            -- count required; the nil-targets live path keeps the late fallback).
            out.action = "sunder"
            out.spell_name = "Sunder Armor"
        elseif is_known(inputs, "Mortal Strike", "ms_known") and is_ready(inputs.ms_remaining) and rage >= 30 then
            out.action = "ms"
            out.spell_name = "Mortal Strike"
        elseif is_known(inputs, "Whirlwind", "ww_known") and is_ready(inputs.ww_remaining) and rage >= 25
            and inputs.target_count and inputs.target_count > 1 then
            -- Dec APL arms: Whirlwind is weave-only (targets>=2 var). No Forever
            -- target_count producer exists (D4 skeleton), so live arms never cue
            -- WW here - the fury WW filler below is a different APL row.
            out.action = "ww"
            out.spell_name = "Whirlwind"
        elseif is_known(inputs, "Slam", "slam_known") and is_ready(inputs.slam_remaining) and rage >= 15 then
            out.action = "slam"
            out.spell_name = "Slam"
        elseif is_known(inputs, "Rend", "rend_known") and inputs.rend_active ~= true and not is_execute and rage >= 10
            and (type(inputs.rend_remaining) ~= "number" or inputs.rend_remaining <= 1.5) then
            -- Dec APL arms Rend rows: only at dotRem <= GCD (Battle Stance leg
            -- has no stance producer in FG inputs - documented skeleton).
            out.action = "rend"
            out.spell_name = "Rend"
        elseif is_known(inputs, "Execute", "execute_known") and is_execute and is_ready(inputs.execute_remaining) and rage >= 15 then
            out.action = "execute"
            out.spell_name = "Execute"
        elseif inputs.hs_queued == true or inputs.cleave_queued == true then
            out.hold = true
            out.hold_text = "RIDE"
        -- D4 (filed): no Forever target_count producer - unreachable in-game.
        elseif is_known(inputs, "Cleave", "cleave_known") and inputs.target_count and inputs.target_count > 1 and rage >= 40 then
            out.action = "cleave"
            out.spell_name = "Cleave"
        elseif is_known(inputs, "Heroic Strike", "hs_known") and not is_execute and rage >= (inputs.hs_rage_floor or 90) then
            out.action = "hs"
            out.spell_name = "Heroic Strike"
        elseif is_known(inputs, "Hamstring", "hamstring_known") and rage >= 80 then
            out.action = "hamstring"
            out.spell_name = "Hamstring"
        elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5) and rage >= 15 then
            out.action = "sunder"
            out.spell_name = "Sunder Armor"
        elseif rage < 15 then
            out.hold = true
            out.hold_text = "HOLD"
        end
        return out
    end

    if spec == "fury" then
        -- FURY WARRIOR
        local op_proc = (type(inputs.overpower_remaining) == "number" and inputs.overpower_remaining > 0) or inputs.bloodthrill_active == true
        if is_known(inputs, "Overpower", "op_known") and op_proc and is_ready(inputs.op_remaining) and rage >= 5 then
            out.action = "op"
            out.spell_name = "Overpower"
        elseif is_known(inputs, "Spearing Strike", "spearing_known") and inputs.spearing_suitable == true and not is_execute and is_ready(inputs.spearing_remaining) and rage >= 15 then
            out.action = "spearing_strike"
            out.spell_name = "Spearing Strike"
        elseif is_known(inputs, "Execute", "execute_known") and is_execute and is_ready(inputs.execute_remaining) and rage >= 15 then
            out.action = "execute"
            out.spell_name = "Execute"
        elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true
            and inputs.target_count == 1 and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5
                or (type(inputs.sunder_remaining) == "number" and inputs.sunder_remaining <= 10)) and rage >= 15 then
            out.action = "sunder"
            out.spell_name = "Sunder Armor"
        elseif is_known(inputs, "Bloodthirst", "bt_known") and is_ready(inputs.bt_remaining) and rage >= 30 then
            out.action = "bt"
            out.spell_name = "Bloodthirst"
        elseif is_known(inputs, "Whirlwind", "ww_known") and is_ready(inputs.ww_remaining) and rage >= 25 then
            out.action = "ww"
            out.spell_name = "Whirlwind"
        elseif inputs.hs_queued == true or inputs.cleave_queued == true then
            out.hold = true
            out.hold_text = "RIDE"
        -- D4 (filed): no Forever target_count producer - unreachable in-game.
        elseif is_known(inputs, "Cleave", "cleave_known") and inputs.target_count and inputs.target_count > 1 and rage >= 25 then
            out.action = "cleave"
            out.spell_name = "Cleave"
        elseif is_known(inputs, "Heroic Strike", "hs_known") and ((not is_execute and rage >= (inputs.hs_rage_floor or 40)) or rage >= 60) then
            out.action = "hs"
            out.spell_name = "Heroic Strike"
        -- Dec fury APL: Rend only at rage <= 40 (and single-target when counted).
        elseif is_known(inputs, "Rend", "rend_known") and inputs.rend_active ~= true and not is_execute and rage >= 10 and rage <= 40 and (type(inputs.target_count) ~= "number" or inputs.target_count == 1) and inputs.rend_upkeep_enabled == true then
            out.action = "rend"
            out.spell_name = "Rend"
        elseif is_known(inputs, "Hamstring", "hamstring_known") and rage >= 80 then
            out.action = "hamstring"
            out.spell_name = "Hamstring"
        elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5) and rage >= 15 then
            out.action = "sunder"
            out.spell_name = "Sunder Armor"
        elseif rage < 15 then
            out.hold = true
            out.hold_text = "HOLD"
        end
        return out
    end

    -- GENERAL LEVELING WARRIOR (Levels 1 - 39 without MS / BT)
    local op_proc = (type(inputs.overpower_remaining) == "number" and inputs.overpower_remaining > 0) or inputs.bloodthrill_active == true
    if is_known(inputs, "Overpower", "op_known") and op_proc and is_ready(inputs.op_remaining) and rage >= 5 then
        out.action = "op"
        out.spell_name = "Overpower"
    elseif is_known(inputs, "Execute", "execute_known") and is_execute and is_ready(inputs.execute_remaining) and rage >= 15 then
        out.action = "execute"
        out.spell_name = "Execute"
    elseif is_known(inputs, "Rend", "rend_known") and inputs.rend_active ~= true and not is_execute and rage >= 10 then
        out.action = "rend"
        out.spell_name = "Rend"
    elseif is_known(inputs, "Sunder Armor", "sunder_known") and inputs.expose_armor_active ~= true and (type(inputs.sunder_stacks) ~= "number" or inputs.sunder_stacks < 5) and rage >= 15 then
        out.action = "sunder"
        out.spell_name = "Sunder Armor"
    elseif inputs.hs_queued == true or inputs.cleave_queued == true then
        out.hold = true
        out.hold_text = "RIDE"
    elseif is_known(inputs, "Heroic Strike", "hs_known") and rage >= (inputs.hs_rage_floor or 30) then
        out.action = "hs"
        out.spell_name = "Heroic Strike"
    else
        out.hold = true
        out.hold_text = "HOLD"
    end
    return out
end

--=========================================================================================
-- 2. PALADIN (Protection, Retribution, Holy Shock, General Leveling)
-- Based on wowsims/forever paladin APLs: retribution/default.apl.siml, holy_shock.apl.siml, protection/default.apl.siml
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_paladin(spec, inputs, out)
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_paladin_spec(inputs)
    local mana_pct = type(inputs.mana_pct) == "number" and inputs.mana_pct or 100
    local target_hp = type(inputs.target_health_pct) == "number" and inputs.target_health_pct or 100

    out.rotation_key = spec

    if spec == "prot" then
        -- PROTECTION PALADIN (Tank) - wowsims/forever protection/default.apl.siml
        -- 1. Righteous Fury upkeep
        -- 2. Judgement
        -- 3. Seal of Fury (or SoR fallback) upkeep
        -- 4. Consecration
        -- 5. Holy Shock (if known)
        -- 6. Holy Shield
        -- 7. Holy Strike
        -- 8. Hammer of Wrath (execute)
        -- 9. Exorcism
        if inputs.has_rf ~= true and inputs.has_righteous_fury ~= true and is_known(inputs, "Righteous Fury", "rf_known") then
            out.action = "rf"
            out.spell_name = "Righteous Fury"
        elseif is_known(inputs, "Judgement", "judge_known") and is_ready(inputs.judge_remaining) then
            out.action = "judge"
            out.spell_name = "Judgement"
            out.judge_call = true
        elseif (is_known(inputs, "Seal of Fury", "sof_known") or inputs.seal_fury_known)
            and (inputs.seal_inactive == true or inputs.seal_expiring == true) then
            -- APL prot SoF gate: inactive, or remaining < auto-to-next (the
            -- gather's seal_expiring producer is exactly that comparison).
            out.action = "sof"
            out.spell_name = "Seal of Fury"
        elseif inputs.seal_fury_known ~= true and (inputs.seal_inactive == true or inputs.seal_active ~= true)
            and is_known(inputs, "Seal of Righteousness", "seal_known") then
            out.action = "sor"
            out.spell_name = "Seal of Righteousness"
        elseif is_known(inputs, "Consecration", "cons_known") and is_ready(inputs.cons_remaining) then
            out.action = "consecration"
            out.spell_name = "Consecration"
        elseif is_known(inputs, "Holy Shock", "holy_shock_known") and is_ready(inputs.holy_shock_remaining) then
            -- APL gate (not Consecrated Ground talent OR target consecration
            -- active) has no producer yet - ready-only skeleton, documented.
            out.action = "holy_shock"
            out.spell_name = "Holy Shock"
        elseif is_known(inputs, "Holy Shield", "holy_shield_known") and is_ready(inputs.holy_shield_remaining) then
            out.action = "holy_shield"
            out.spell_name = "Holy Shield"
        elseif is_known(inputs, "Holy Strike", "holy_strike_known") and is_ready(inputs.holy_strike_remaining) then
            out.action = "holy_strike"
            out.spell_name = "Holy Strike"
        elseif is_known(inputs, "Exorcism", "exo_known") and is_ready(inputs.exo_remaining) then
            out.action = "exorcism"
            out.spell_name = "Exorcism"
        else
            out.hold = true
            out.hold_text = "WAIT"
        end
        return out
    end

    if spec == "shockadin" then
        -- HOLY SHOCK (Shockadin DPS) - wowsims/forever retribution/holy_shock.apl.siml
        -- 1. Judgement
        -- 2. Consecration
        -- 3. Seal of Righteousness / Command refresh
        -- 4. Holy Strike
        -- 5. Divine Favor (when Holy Shock ready)
        -- 6. Holy Shock
        -- 7. Hammer of Wrath (execute)
        -- 8. Exorcism
        if is_known(inputs, "Judgement", "judge_known") and is_ready(inputs.judge_remaining) then
            out.action = "judge"
            out.spell_name = "Judgement"
            out.judge_call = true
        elseif is_known(inputs, "Consecration", "cons_known") and is_ready(inputs.cons_remaining) then
            out.action = "consecration"
            out.spell_name = "Consecration"
        elseif (inputs.seal_inactive == true or inputs.seal_active ~= true) and is_known(inputs, "Seal of Righteousness", "seal_known") then
            out.action = is_known(inputs, "Seal of Command", "soc_known") and "soc" or "sor"
            out.spell_name = out.action == "soc" and "Seal of Command" or "Seal of Righteousness"
        elseif is_known(inputs, "Holy Strike", "holy_strike_known") and is_ready(inputs.holy_strike_remaining) then
            out.action = "holy_strike"
            out.spell_name = "Holy Strike"
        elseif is_known(inputs, "Divine Favor", "divine_favor_known") and is_ready(inputs.divine_favor_remaining) and is_ready(inputs.holy_shock_remaining) then
            out.action = "divine_favor"
            out.spell_name = "Divine Favor"
        elseif is_known(inputs, "Holy Shock", "holy_shock_known") and is_ready(inputs.holy_shock_remaining) and mana_pct >= 10 then
            out.action = "holy_shock"
            out.spell_name = "Holy Shock"
        elseif is_known(inputs, "Hammer of Wrath", "how_known")
            and (inputs.how_cast_seconds == 0 or (inputs.auto_age_seconds and inputs.auto_age_seconds < 0.2)
                or (inputs.how_cast_seconds == nil and target_hp < 20))
            and is_ready(inputs.how_remaining) then
            out.action = "how"
            out.spell_name = "Hammer of Wrath"
        elseif is_known(inputs, "Exorcism", "exo_known") and is_ready(inputs.exo_remaining) then
            out.action = "exorcism"
            out.spell_name = "Exorcism"
        else
            out.hold = true
            out.hold_text = "WAIT"
        end
        return out
    end

    if spec == "ret" then
        -- RETRIBUTION PALADIN - wowsims/forever retribution/default.apl.siml
        -- 1. Judgement (cast judgement if $wf_guard)
        -- 2. Hammer of Wrath (instant or execute < 20%)
        -- 3. Holy Strike (weaves when Judgement is on CD)
        -- 4. Seal of Command / Righteousness refresh
        -- 5. Consecration (Dec APL: mana >= 10% only)
        -- 6. Exorcism (Dec APL: mana >= 10% only)
        -- 7. Holy Strike fallback
        local how_instant = inputs.how_cast_seconds == 0 or (inputs.auto_age_seconds and inputs.auto_age_seconds < 0.2)
            or (inputs.how_cast_seconds == nil and target_hp < 20)
        -- APL: cast judgement only if the Seal of Fury aura is inactive (the
        -- gather's seal_inactive is sof-aware when SoF is known).
        local sof_inactive_ok = inputs.seal_fury_known ~= true or inputs.seal_inactive == true
        if sof_inactive_ok and is_known(inputs, "Judgement", "judge_known") and is_ready(inputs.judge_remaining) then
            out.action = "judge"
            out.spell_name = "Judgement"
            out.judge_call = true
        elseif is_known(inputs, "Hammer of Wrath", "how_known") and how_instant and is_ready(inputs.how_remaining) then
            out.action = "how"
            out.spell_name = "Hammer of Wrath"
        elseif is_known(inputs, "Holy Strike", "holy_strike_known") and is_ready(inputs.holy_strike_remaining) and not is_ready(inputs.judge_remaining) then
            out.action = "holy_strike"
            out.spell_name = "Holy Strike"
        -- Dec APL MCP twist (Unsealed Wrath + Manual Crowd Pummeler): the swap
        -- decisions ride explicit inputs - no producer reads item-swap/Echo stacks
        -- yet (D4-style skeleton; pinned by direct-input tests, never guessed).
        elseif inputs.mcp_swap_to_sof == true and is_known(inputs, "Seal of Fury", "sof_known") then
            out.action = "sof"
            out.spell_name = "Seal of Fury"
        elseif inputs.mcp_swap_from_sof == true and is_known(inputs, "Seal of Righteousness", "seal_known") then
            out.action = "sor"
            out.spell_name = "Seal of Righteousness"
        elseif (inputs.seal_inactive == true or inputs.seal_active ~= true) and (is_known(inputs, "Seal of Command", "soc_known") or is_known(inputs, "Seal of Righteousness", "seal_known")) then
            out.action = is_known(inputs, "Seal of Command", "soc_known") and "soc" or "sor"
            out.spell_name = out.action == "soc" and "Seal of Command" or "Seal of Righteousness"
        elseif is_known(inputs, "Consecration", "cons_known") and is_ready(inputs.cons_remaining) and mana_pct >= (inputs.mana_consecration_threshold or 10) then
            out.action = "consecration"
            out.spell_name = "Consecration"
        elseif is_known(inputs, "Exorcism", "exo_known") and is_ready(inputs.exo_remaining) and mana_pct >= (inputs.mana_exorcism_threshold or 10) then
            out.action = "exorcism"
            out.spell_name = "Exorcism"
        elseif is_known(inputs, "Holy Strike", "holy_strike_known") and is_ready(inputs.holy_strike_remaining) then
            out.action = "holy_strike"
            out.spell_name = "Holy Strike"
        elseif is_known(inputs, "Seal of Command", "soc_known") or is_known(inputs, "Seal of Righteousness", "seal_known") then
            out.action = is_known(inputs, "Seal of Command", "soc_known") and "soc" or "sor"
            out.spell_name = out.action == "soc" and "Seal of Command" or "Seal of Righteousness"
        else
            -- D1 (audit 2026-11-05): neither seal learned yet (levels 1-3) - hold,
            -- never prompt an unlearned Seal.
            out.hold = true
            out.hold_text = "WAIT"
        end
        return out
    end

    -- GENERAL LEVELING PALADIN (Baseline progression before Command / Shock)
    -- Levels 1-39: Seal upkeep -> Judgement -> Holy Strike -> HoW -> Consecration -> Exorcism
    if (inputs.seal_inactive == true or inputs.seal_active ~= true) and is_known(inputs, "Seal of Righteousness", "seal_known") then
        out.action = "sor"
        out.spell_name = "Seal of Righteousness"
    elseif is_known(inputs, "Judgement", "judge_known") and is_ready(inputs.judge_remaining) then
        out.action = "judge"
        out.spell_name = "Judgement"
        out.judge_call = true
    elseif is_known(inputs, "Holy Strike", "holy_strike_known") and is_ready(inputs.holy_strike_remaining) then
        out.action = "holy_strike"
        out.spell_name = "Holy Strike"
    elseif is_known(inputs, "Hammer of Wrath", "how_known") and target_hp < 20 and is_ready(inputs.how_remaining) then
        out.action = "how"
        out.spell_name = "Hammer of Wrath"
    elseif is_known(inputs, "Consecration", "cons_known") and is_ready(inputs.cons_remaining) and mana_pct >= 25 then
        out.action = "consecration"
        out.spell_name = "Consecration"
    elseif is_known(inputs, "Exorcism", "exo_known") and is_ready(inputs.exo_remaining) and mana_pct >= 20 then
        out.action = "exorcism"
        out.spell_name = "Exorcism"
    elseif is_known(inputs, "Seal of Righteousness", "seal_known") then
        out.action = "sor"
        out.spell_name = "Seal of Righteousness"
    else
        -- D1 (audit 2026-11-05): Seal of Righteousness not yet learned (levels
        -- 1-3) - hold, never prompt an unlearned Seal.
        out.hold = true
        out.hold_text = "WAIT"
    end
    return out
end

--=========================================================================================
-- 3. HUNTER (Melee Hunter, Ranged Hunter / Weave)
-- Based on wowsims/forever hunter APLs: melee.apl.siml, default.apl.siml, clean_weave.apl.siml
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_hunter(spec, inputs, out)
    -- Rebuilt 2026-12-12 to the Dec APLs (docs/apls_forever_2026-12-10/hunter/
    -- dps/{default,melee,turret}.apl.siml): Rapid Fire at range -> Mark ->
    -- Explosive/Volley -> melee casts (Immolation before Mongoose/Strider in
    -- melee spec) -> Serpent (no mana gate) -> HHA Summon leg -> Arcane ->
    -- Multi -> Aimed/Sniper (turret-var gated, default APL vars are false).
    -- Skeleton rows kept fail-closed: target_count AoE arms (no producer),
    -- multidot Serpent/Multi legs, walk-in/weave movement rows, the HHA
    -- sequence state beyond the count<2 Summon leg, turret Volley>=4.
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_hunter_spec(inputs)

    out.rotation_key = spec

    if spec == "melee" then
        -- MELEE HUNTER SPEC (melee.apl.siml priority order)
        -- Counterattack leads the melee casts (audit228_procs §4 Riposte
        -- precedent, §9 item 6): a dodge-reactive window that must be pressed
        -- inside the window or never, so it pre-empts Explosive/Raptor/
        -- Mongoose alike. Gate is the producer's strict tri-state only
        -- (classes/hunter.lua counterattack_usable: name-probe true or nil);
        -- unknown/nil never emits (Mongoose-bridge shape, fail-closed).
        if inputs.counterattack_usable == true then
            out.action = "counterattack"
            out.spell_name = "Counterattack"
        elseif is_known(inputs, "Explosive Trap", "explosive_trap_known") and type(inputs.target_count) == "number" and inputs.target_count >= 2 and is_ready(inputs.explosive_trap_remaining_cd) then
            out.action = "explosive_trap"
            out.spell_name = "Explosive Trap"
        elseif is_known(inputs, "Raptor Strike", "raptor_strike_known") and is_ready(inputs.raptor_strike_remaining_cd) then
            out.action = "raptor_strike"
            out.spell_name = "Raptor Strike"
        elseif is_known(inputs, "Hunter's Mark", "hunters_mark_known") and inputs.hunters_mark_active ~= true then
            out.action = "hunters_mark"
            out.spell_name = "Hunter's Mark"
        elseif is_known(inputs, "Immolation Trap", "immolation_trap_known") and is_ready(inputs.immolation_trap_remaining_cd) then
            out.action = "immolation_trap"
            out.spell_name = "Immolation Trap"
        elseif is_known(inputs, "Mongoose Bite", "mongoose_bite_known") and inputs.mongoose_bite_usable == true and is_ready(inputs.mongoose_bite_remaining_cd) then
            out.action = "mongoose_bite"
            out.spell_name = "Mongoose Bite"
        elseif is_known(inputs, "Strider Kick", "strider_kick_known") and is_ready(inputs.strider_kick_remaining_cd) then
            out.action = "strider_kick"
            out.spell_name = "Strider Kick"
        elseif is_known(inputs, "Summon Hawk", "summon_hawk_known") and is_ready(inputs.summon_hawk_remaining_cd) and (type(inputs.hawk_active_count) ~= "number" or inputs.hawk_active_count < 2) then
            -- Per-guardian slot: the evaluator cues the NEXT free guardian
            -- (count 0/unknown -> slot 1, count 1 -> slot 2, count 2 -> none).
            local hawk_count = type(inputs.hawk_active_count) == "number" and inputs.hawk_active_count or 0
            out.action = hawk_count >= 1 and "summon_hawk_2" or "summon_hawk_1"
            out.spell_name = "Summon Hawk"
        elseif is_known(inputs, "Wing Clip", "wing_clip_known") and (inputs.strider_kick_known ~= true or (type(inputs.strider_kick_remaining_cd) == "number" and inputs.strider_kick_remaining_cd > 1.5)) and is_ready(inputs.wing_clip_remaining_cd) then
            out.action = "wing_clip"
            out.spell_name = "Wing Clip"
        end
        return out
    end

    -- RANGED / WEAVE HUNTER (default.apl.siml)
    local in_melee = inputs.weave_band == "melee" or (inputs.unit_distance and inputs.unit_distance <= 5)

    -- Counterattack in the weave (audit228_procs §4/§9 item 6, melee branch
    -- above): melee-only dodge-reactive cast, so it cues only in melee and
    -- there pre-empts Mark and the melee-leg casts for the same window-or-
    -- never reason. Strict producer tri-state (== true); nil never emits.
    if in_melee and inputs.counterattack_usable == true then
        out.action = "counterattack"
        out.spell_name = "Counterattack"
        return out
    end

    -- Rapid Fire at range leads (Dec APL row 1; the >=5s fight-time leg has no
    -- producer - ready-and-ranged is the cueable consolidation).
    if not in_melee and is_known(inputs, "Rapid Fire", "rapid_fire_known") and is_ready(inputs.rapid_fire_remaining_cd) then
        out.action = "rapid_fire"
        out.spell_name = "Rapid Fire"
        return out
    end

    -- Hunter's Mark before every melee cast (Dec APL row 3).
    if is_known(inputs, "Hunter's Mark", "hunters_mark_known") and inputs.hunters_mark_active ~= true then
        out.action = "hunters_mark"
        out.spell_name = "Hunter's Mark"
        return out
    end

    if in_melee then
        if is_known(inputs, "Explosive Trap", "explosive_trap_known") and type(inputs.target_count) == "number" and inputs.target_count >= 2 and is_ready(inputs.explosive_trap_remaining_cd) then
            out.action = "explosive_trap"
            out.spell_name = "Explosive Trap"
        elseif is_known(inputs, "Raptor Strike", "raptor_strike_known") and is_ready(inputs.raptor_strike_remaining_cd) then
            out.action = "raptor_strike"
            out.spell_name = "Raptor Strike"
        elseif is_known(inputs, "Strider Kick", "strider_kick_known") and is_ready(inputs.strider_kick_remaining_cd) then
            out.action = "strider_kick"
            out.spell_name = "Strider Kick"
        elseif is_known(inputs, "Mongoose Bite", "mongoose_bite_known") and inputs.mongoose_bite_usable == true and is_ready(inputs.mongoose_bite_remaining_cd) then
            out.action = "mongoose_bite"
            out.spell_name = "Mongoose Bite"
        elseif is_known(inputs, "Immolation Trap", "immolation_trap_known") and is_ready(inputs.immolation_trap_remaining_cd) then
            out.action = "immolation_trap"
            out.spell_name = "Immolation Trap"
        elseif is_known(inputs, "Wing Clip", "wing_clip_known") and inputs.strider_kick_known ~= true and is_ready(inputs.wing_clip_remaining_cd) then
            out.action = "wing_clip"
            out.spell_name = "Wing Clip"
        end
        if out.action then return out end
    end

    -- Ranged Priority (Dec APL order; AoE arms are D4 target_count skeletons)
    if is_known(inputs, "Volley", "volley_known") and type(inputs.target_count) == "number" and inputs.target_count >= 5 and is_ready(inputs.volley_remaining_cd) then
        out.action = "volley"
        out.spell_name = "Volley"
    elseif is_known(inputs, "Multi-Shot", "multi_known") and type(inputs.target_count) == "number" and inputs.target_count >= 2 and is_ready(inputs.multi_remaining_cd) then
        out.action = "multi"
        out.spell_name = "Multi-Shot"
    elseif is_known(inputs, "Serpent Sting", "serpent_known") and inputs.serpent_active ~= true then
        -- Dec APL: no mana gate on the single-target Serpent row (the >50%
        -- mana leg belongs to the multidot row - skeleton, no producer).
        out.action = "serpent"
        out.spell_name = "Serpent Sting"
    elseif is_known(inputs, "Summon Hawk", "summon_hawk_known") and is_ready(inputs.summon_hawk_remaining_cd) and (type(inputs.hawk_active_count) ~= "number" or inputs.hawk_active_count < 2) then
        -- HHA sequence leg (Summon x2 -> Arcane): the count<2 Summon cue leads
        -- Arcane; full sequence state is a documented skeleton. The action
        -- names the next free guardian slot (Main HUD per-guardian faces).
        local hawk_count = type(inputs.hawk_active_count) == "number" and inputs.hawk_active_count or 0
        out.action = hawk_count >= 1 and "summon_hawk_2" or "summon_hawk_1"
        out.spell_name = "Summon Hawk"
    elseif is_known(inputs, "Arcane Shot", "arcane_known") and is_ready(inputs.arcane_remaining_cd) then
        out.action = "arcane"
        out.spell_name = "Arcane Shot"
    elseif is_known(inputs, "Multi-Shot", "multi_known") and is_ready(inputs.multi_remaining_cd) then
        out.action = "multi"
        out.spell_name = "Multi-Shot"
    elseif inputs.use_aimed_shot == true and is_known(inputs, "Aimed Shot", "aimed_known") and is_ready(inputs.aimed_remaining_cd) then
        -- Default APL var Use Aimed Shot = false (turret build = true); no
        -- turret spec producer exists, so the explicit input gates the cue.
        out.action = "aimed"
        out.spell_name = "Aimed Shot"
    elseif inputs.use_sniper_shot == true and is_known(inputs, "Sniper Shot", "sniper_known") and is_ready(inputs.sniper_remaining_cd) then
        out.action = "sniper"
        out.spell_name = "Sniper Shot"
    else
        -- D2 (audit 2026-11-05): nothing known yet (early leveling) - hold
        -- instead of returning an empty out (blank guide).
        out.hold = true
        out.hold_text = "WAIT"
    end
    return out
end

--=========================================================================================
-- 4. ROGUE (Combat SS, Combat BS, Mutilate, Subtlety Hemo)
-- Based on wowsims/forever rogue APL: default.apl.json, presets.ts
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_rogue(spec, inputs, out)
    -- Rebuilt 2026-12-12 to the Dec-2026 APL (docs/apls_forever_2026-12-10/
    -- rogue/dps/default.apl.json rows 1-29 + valueVariables): EA maintain ->
    -- Garrote -> Vanish-for-Garrote -> Shank -> Death Mark -> Rupture -> SnD ->
    -- Eviscerate -> CP<5 builders. Retired vs the Nov order: the Venom finisher
    -- (the Dec APL casts no 1310703 anywhere), SnD pre-empting finishers at
    -- CP>=1 (APL SnD is row 21, rem<=0 only), Garrote buried under finishers
    -- (APL row 3), and builders at CP5 (every APL builder row gates CP<5).
    -- Skeleton rows kept fail-closed (no producer): the 14177 aura gate on
    -- Eviscerate row 23, talent 1329256/1310711/1316709 gates on Rupture, the
    -- Boot Knife talent on Shank row 10, Ghostly/Ambush/Vanish-Ambush rows
    -- (APL-default vars gate them off; no stealth-state input), Kidney/Eureka/
    -- potion/autocast rows (item/racial actions have no guide cue surface).
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_rogue_spec(inputs)
    local cp = type(inputs.combo_points) == "number" and inputs.combo_points or 0
    local energy = type(inputs.energy) == "number" and inputs.energy or 0
    local snd_rem = type(inputs.snd_remaining) == "number" and inputs.snd_remaining or 0
    local ttd = type(inputs.ttd) == "number" and inputs.ttd or nil
    local fight_ending = ttd ~= nil and ttd <= 6

    out.rotation_key = spec

    -- Defensive Riposte proc on parry/defensive state. No APL row (sims do not
    -- model the parry window); the live reactive cue stays - it must be pressed
    -- inside the proc window or never.
    if is_known(inputs, "Riposte", "riposte_known") and inputs.riposte_usable == true and energy >= 10 then
        -- Riposte has a guide slot on Forever: the lit icon is the cue (the
        -- old RIPOSTE text over it was name-over-icon duplication, removed
        -- 2026-12-17 alongside the classic slot).
        out.action = "riposte"
        out.spell_name = "Riposte"
        return out
    end

    -- Expose-prevent (APL var: use_ea AND low duration) suppresses the
    -- Rupture/SnD/Eviscerate finisher rows so the CP5 EA recast (row 1) lands.
    local ea_prevent = inputs.use_ea == true
        and (inputs.ea_remains == nil or inputs.ea_remains <= 16)

    -- 1) Maintain Expose Armor (APL row 1 group): CP==5 and (down or rem <= 16s),
    -- duty-gated by the player's ea_duty toggle (APL var defaults false = off).
    if is_known(inputs, "Expose Armor", "ea_known") and inputs.use_ea == true and cp == 5
        and (inputs.ea_remains == nil or inputs.ea_remains <= 16) then
        out.action = "ea"
        out.spell_name = "Expose Armor"
        return out
    end

    -- 2) Garrote upkeep (APL row 3): CP<5, dot explicitly down (bridge-fed from
    -- garrote_dot_active), ready, and energy covers the live cost.
    if cp < 5 and is_known(inputs, "Garrote", "garrote_known") and inputs.garrote_active == false
        and inputs.garrote_ready == true and energy >= (inputs.garrote_energy_cost or 50) then
        out.action = "garrote"
        out.spell_name = "Garrote"
        return out
    end

    -- 3) Vanish-for-Garrote (APL row 4, Vanish-Garrote var): Vanish ready, Garrote
    -- dot down, CP<5, energy covers the Garrote it buys. (The >=1s fight-time leg
    -- has no producer; the opener seconds are the risk window, documented.)
    if cp < 5 and is_known(inputs, "Vanish", "vanish_known") and inputs.vanish_ready == true
        and inputs.garrote_active == false and energy >= (inputs.garrote_energy_cost or 50) then
        out.action = "vanish"
        out.spell_name = "Vanish"
        return out
    end

    -- 4) Shank (APL row 10): CP<=3 with energy at/under the 80 cap and covering
    -- Shank's cost. (The Boot Knife talent forks APL CP<=3 vs no-CP-cap; no
    -- producer - the CP<=3 leg is kept, documented skeleton.)
    if cp <= 3 and energy <= 80 and energy >= (inputs.shank_cost or 40)
        and is_known(inputs, "Shank", "shank_known") and is_ready(inputs.shank_remaining) then
        out.action = "shank"
        out.spell_name = "Shank"
        return out
    end

    -- 5) Finishers in APL order (rows 19-23).
    if is_known(inputs, "Death Mark", "death_mark_known") and cp >= 4
        and is_ready(inputs.death_mark_remaining) then
        out.action = "death_mark"
        out.spell_name = "Death Mark"
        return out
    end
    -- Rupture (row 20): CP>=4 (talent 1316709 would allow CP>=3 - no producer),
    -- dot down, fight not ending (TTD > 6s; nil TTD passes per house convention),
    -- not EA-prevented. (The APL's talent 1329256/Hemo-known leg has no producer;
    -- by-name-known Rupture stands in - documented skeleton.)
    if not ea_prevent
        and is_known(inputs, "Rupture", "rupture_known") and cp >= 4
        and inputs.rupture_active ~= true and not fight_ending then
        out.action = "rupture"
        out.spell_name = "Rupture"
        return out
    end
    -- Slice and Dice (row 21): rem <= 0 (the APL clipping threshold is 0s),
    -- CP>=1, fight not ending, not EA-prevented.
    if not ea_prevent and snd_rem <= 0 and cp >= 1 and not fight_ending
        and is_known(inputs, "Slice and Dice", "snd_known") then
        out.action = "snd"
        out.spell_name = "Slice and Dice"
        return out
    end
    -- Eviscerate (row 23): CP==5, or CP>=3 with Mutilate known / fight ending.
    -- (The aura-14177 leg has no producer - name unverifiable from the numeric
    -- APL alone; documented skeleton.)
    if not ea_prevent and is_known(inputs, "Eviscerate", "eviscerate_known")
        and (cp >= 5 or (cp >= 3 and (spec == "mutilate" or fight_ending))) then
        out.action = "eviscerate"
        out.spell_name = "Eviscerate"
        return out
    end

    -- 6) Builders (APL rows 24-29 all gate CP<5). At CP5 with no finisher cued
    -- the APL stays silent (pooling group) - blank, never an overcap builder.
    if cp < 5 then
        if spec == "mutilate" and is_known(inputs, "Mutilate", "mutilate_known") then
            if energy >= (inputs.mutilate_cost or 60) then
                out.action = "mutilate"
                out.spell_name = "Mutilate"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        elseif (spec == "combat_bs" or spec == "sub_bs") and is_known(inputs, "Backstab", "backstab_known") then
            if energy >= (inputs.backstab_cost or 60) then
                out.action = "backstab"
                out.spell_name = "Backstab"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        elseif spec == "hemo" and is_known(inputs, "Hemorrhage", "hemo_known") then
            if energy >= (inputs.hemo_cost or 35) then
                out.action = "hemo"
                out.spell_name = "Hemorrhage"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        elseif is_known(inputs, "Sinister Strike", "ss_known") then
            if energy >= (inputs.ss_cost or 45) then
                out.action = "ss"
                out.spell_name = "Sinister Strike"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        end
    end
    return out
end

--=========================================================================================
-- 5. DRUID (Feral Bear, Feral Cat, Caster Baseline)
-- Based on wowsims/forever druid APLs: feralcat/adaptive.apl.siml, feralbear/adaptive.apl.siml (Dec 2026; json retired upstream)
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_druid(spec, inputs, out)
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_druid_spec(inputs)

    out.rotation_key = spec

    if spec == "bear" then
        -- FERAL BEAR TANK - wowsims/forever feralbear/adaptive.apl.json
        local rage = type(inputs.rage) == "number" and inputs.rage or 0
        local hp_pct = type(inputs.player_health_pct) == "number" and inputs.player_health_pct or 100

        -- Dec APL (feralbear/adaptive.apl.siml): Barkskin <=60% (APL var),
        -- Frenzied <=28% with no rage gate, no Enrage rotation row (prepull
        -- only - the priority Enrage cue is retired), Lacerate unconditional
        -- when known (bleed-immune leg has no producer: skeleton), Swipe only
        -- when Lacerate is unavailable (the bleed-immune leg likewise).
        if is_known(inputs, "Barkskin", "barkskin_known") and hp_pct <= 60 and is_ready(inputs.barkskin_remaining) then
            out.action = "barkskin"
            out.spell_name = "Barkskin"
        elseif is_known(inputs, "Frenzied Regeneration", "frenzied_regen_known") and hp_pct <= 28 and is_ready(inputs.frenzied_regen_remaining) then
            out.action = "frenzied_regen"
            out.spell_name = "Frenzied Regeneration"
        elseif is_known(inputs, "Faerie Fire (Feral)", "faerie_fire_known") and inputs.faerie_fire_active ~= true then
            out.action = "faerie_fire"
            out.spell_name = "Faerie Fire (Feral)"
        elseif is_known(inputs, "Demoralizing Roar", "demo_roar_known") and inputs.demo_roar_active ~= true then
            out.action = "demoralizing_roar"
            out.spell_name = "Demoralizing Roar"
        elseif is_known(inputs, "Primal Bite", "primal_bite_known") and is_ready(inputs.primal_bite_remaining) and rage >= 25 then
            out.action = "primal_bite"
            out.spell_name = "Primal Bite"
        elseif is_known(inputs, "Lacerate", "lacerate_known") and rage >= (inputs.lacerate_cost or 15) then
            out.action = "lacerate"
            out.spell_name = "Lacerate"
        elseif is_known(inputs, "Swipe", "swipe_known") and not is_known(inputs, "Lacerate", "lacerate_known") and rage >= 20 then
            out.action = "swipe"
            out.spell_name = "Swipe"
        elseif is_known(inputs, "Maul", "maul_known") and (rage >= (inputs.maul_cost or 15) or rage >= 40) then
            out.action = "maul"
            out.spell_name = "Maul"
        else
            out.hold = true
            out.hold_text = "POOL"
        end
        return out
    end

    if spec == "cat" then
        -- FERAL CAT DPS - wowsims/forever feralcat/adaptive.apl.json
        local energy = type(inputs.energy) == "number" and inputs.energy or 0
        local cp = type(inputs.combo_points) == "number" and inputs.combo_points or 0

        if inputs.prowl_active == true and is_known(inputs, "Ravage", "ravage_known") and energy >= 60 then
            out.action = "ravage"
            out.spell_name = "Ravage"
            return out
        end

        if is_known(inputs, "Faerie Fire (Feral)", "faerie_fire_known") and inputs.faerie_fire_active ~= true then
            out.action = "faerie_fire"
            out.spell_name = "Faerie Fire (Feral)"
            return out
        end

        -- Bite/Rip eligibility before Clearcasting (Dec APL rows: FinalGlobal /
        -- Midfight / FightEnd Bites and Shifting Power all precede the
        -- Clearcasting Shred; the Nov order spent the proc first). The four
        -- APL Bite vars need BF-rank/energy-target producers that do not exist
        -- yet - the CP5 Rip/Bite block below is the cueable consolidation
        -- (Rip due first, else Bite), documented skeleton for the var rows.
        if cp >= 5 then
            if is_known(inputs, "Rip", "rip_known") and inputs.rip_active ~= true and (inputs.ttd == nil or inputs.ttd >= 8) and energy >= 30 then
                out.action = "rip"
                out.spell_name = "Rip"
            elseif is_known(inputs, "Ferocious Bite", "fb_known") and energy >= 35 then
                out.action = "ferocious_bite"
                out.spell_name = "Ferocious Bite"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
            return out
        end

        -- Dec adaptive APL: Shifting Power when energy <= 53 (the Howling
        -- variant's 48 ceiling needs a talent input that does not exist yet).
        if is_known(inputs, "Shifting Power", "shifting_power_known") and is_ready(inputs.shifting_power_remaining) and energy <= 53 then
            out.action = "shifting_power"
            out.spell_name = "Shifting Power"
            return out
        end

        -- Clearcasting proc: spend on Shred only after Bite/SP eligibility.
        -- D8 (audit 2026-11-05, allow-but-note): nil passes ~= false, so Shred is
        -- legal when the facing read is unknown - no facing probe exists on any
        -- client, so the guide allows the cast and notes the gap instead of
        -- guessing. No behavior change.
        if inputs.clearcasting_active == true and is_known(inputs, "Shred", "shred_known") and inputs.behind_target ~= false then
            out.action = "shred"
            out.spell_name = "Shred"
            return out
        end

        -- Bleed Upkeep: Rake
        if is_known(inputs, "Rake", "rake_known") and inputs.rake_active ~= true and (inputs.ttd == nil or inputs.ttd > 3) and energy >= 35 then
            out.action = "rake"
            out.spell_name = "Rake"
            return out
        end

        -- Builders
        -- D8 (audit 2026-11-05, allow-but-note): see the Clearcasting note above -
        -- nil ~= false keeps Shred legal with no facing probe. No behavior change.
        if is_known(inputs, "Shred", "shred_known") and inputs.behind_target ~= false then
            if energy >= (inputs.shred_cost or 60) then
                out.action = "shred"
                out.spell_name = "Shred"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        elseif is_known(inputs, "Claw", "claw_known") then
            if energy >= (inputs.claw_cost or 45) then
                out.action = "claw"
                out.spell_name = "Claw"
            else
                out.hold = true
                out.hold_text = "POOL"
            end
        end
        return out
    end

    if spec == "balance" then
        -- BALANCE DRUID - wowsims/forever druid/balance/defaults.siml
        local mana_pct = type(inputs.mana_fraction) == "number" and (inputs.mana_fraction * 100) or 100
        local ttd = type(inputs.ttd) == "number" and inputs.ttd or nil
        local targets = type(inputs.target_count) == "number" and inputs.target_count or 1

        if is_known(inputs, "Innervate", "innervate_known") and mana_pct < 40 and is_ready(inputs.innervate_remaining) then
            out.action = "innervate"
            out.spell_name = "Innervate"
        elseif is_known(inputs, "Hurricane", "hurricane_known") and is_ready(inputs.hurricane_remaining)
            and (targets >= 5 or (targets == 4 and inputs.moonfire_active == true and inputs.insect_swarm_active == true)) then
            out.action = "hurricane"
            out.spell_name = "Hurricane"
        elseif is_known(inputs, "Moonfire", "moonfire_known")
            and ((inputs.moonfire_active ~= true and (ttd == nil or ttd > 8)) or (ttd ~= nil and ttd <= 2.5)) then
            out.action = "moonfire"
            out.spell_name = "Moonfire"
        elseif is_known(inputs, "Insect Swarm", "insect_swarm_known")
            and inputs.insect_swarm_active ~= true and (ttd == nil or ttd > 8) then
            out.action = "insect_swarm"
            out.spell_name = "Insect Swarm"
        elseif is_known(inputs, "Starfire", "starfire_known") and inputs.eclipse_active == true then
            out.action = "starfire"
            out.spell_name = "Starfire"
        elseif is_known(inputs, "Wrath", "wrath_known") then
            -- Dec APL default cast; the non-eclipse Starfire fallback is retired
            -- (Starfire cues only through the eclipse-handler leg above).
            out.action = "wrath"
            out.spell_name = "Wrath"
        else
            out.hold = true
            out.hold_text = "WAIT"
        end
        return out
    end

    -- CASTER / BASELINE DRUID
    -- D3 (audit 2026-11-05): caster DPS is unmodeled - hold instead of returning
    -- an empty out (blank guide).
    out.hold = true
    out.hold_text = "WAIT"
    return out
end

--=========================================================================================
-- 6. SHAMAN (Enhancement, General Leveling)
-- Based on wowsims/forever shaman APL: enhancement/defaults.siml (Dec 2026; testing.build.json removed upstream)
--=========================================================================================
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate_shaman(spec, inputs, out)
    inputs = inputs or {}
    out = out or {}
    spec = spec or FG.resolve_shaman_spec(inputs)
    local mw_stacks = type(inputs.mw_stacks) == "number" and inputs.mw_stacks or 0

    out.rotation_key = spec

    if spec == "elemental" then
        -- ELEMENTAL SHAMAN - wowsims/forever shaman/elemental/defaults.siml
        local targets = type(inputs.target_count) == "number" and inputs.target_count or 1
        local use_cds = (targets > 1) or (inputs.flameshock_active == true)

        -- Dec APL "Recast Totems" group leads the priority (rem==0 legs; the
        -- magma leg has no verified Forever id/producer - skeleton, skipped).
        if is_known(inputs, "Strength of Earth Totem", "soe_known") and inputs.strength_of_earth_remaining == 0 then
            out.action = "strength_of_earth"
            out.spell_name = "Strength of Earth Totem"
        elseif targets == 1 and is_known(inputs, "Searing Totem", "searing_known") and inputs.searing_active == false then
            out.action = "searing"
            out.spell_name = "Searing Totem"
        elseif is_known(inputs, "Mana Spring Totem", "mana_spring_known") and inputs.mana_spring_remaining == 0 then
            out.action = "mana_spring_totem"
            out.spell_name = "Mana Spring Totem"
        elseif is_known(inputs, "Windfury Totem", "wf_totem_known") and inputs.windfury_totem_remaining == 0 then
            out.action = "windfury_totem"
            out.spell_name = "Windfury Totem"
        elseif is_known(inputs, "Elemental Mastery", "elemental_mastery_known") and use_cds and is_ready(inputs.elemental_mastery_remaining) then
            out.action = "elemental_mastery"
            out.spell_name = "Elemental Mastery"
        elseif is_known(inputs, "Chain Lightning", "chain_lightning_known") and is_ready(inputs.chain_lightning_remaining)
            and (targets > 1 or inputs.elemental_mastery_active ~= true) then
            out.action = "chain_lightning"
            out.spell_name = "Chain Lightning"
        elseif is_known(inputs, "Fire Nova", "firenova_known") and is_ready(inputs.firenova_remaining) and targets > 1 then
            out.action = "firenova"
            out.spell_name = "Fire Nova"
        elseif is_known(inputs, "Flame Shock", "flameshock_known") and inputs.flameshock_active ~= true and is_ready(inputs.shock_remaining) then
            out.action = "flameshock"
            out.spell_name = "Flame Shock"
        elseif is_known(inputs, "Lightning Bolt", "lb_known") then
            out.action = "weave"
            out.spell_name = "Lightning Bolt"
        else
            out.hold = true
            out.hold_text = "WAIT"
        end
        return out
    end

    -- Enhancement (Dec APL enhancement/defaults.siml priority): totem upkeep
    -- first (Water Shield down, then WF/SoE/MS at <=2s remaining), then ST
    -- (FS -> SS -> LB@MW5 -> ES -> FN) or AoE (CL -> FN -> FS -> SS -> ES ->
    -- LB@MW5). Searing/Lightning Shield have no Dec enh row and are retired
    -- from this evaluator (slots/HUD state unchanged). The CL talent/swing
    -- legs and the magma totem row stay fail-closed skeletons (no producer).
    local enh_targets = type(inputs.target_count) == "number" and inputs.target_count or 1
    if is_known(inputs, "Water Shield", "watershield_known") and inputs.watershield_active ~= true then
        out.action = "watershield"
        out.spell_name = "Water Shield"
    elseif is_known(inputs, "Windfury Totem", "wf_totem_known")
        and type(inputs.windfury_totem_remaining) == "number" and inputs.windfury_totem_remaining <= 2 then
        out.action = "windfury_totem"
        out.spell_name = "Windfury Totem"
    elseif is_known(inputs, "Strength of Earth Totem", "soe_known")
        and type(inputs.strength_of_earth_remaining) == "number" and inputs.strength_of_earth_remaining <= 2 then
        out.action = "strength_of_earth"
        out.spell_name = "Strength of Earth Totem"
    elseif is_known(inputs, "Mana Spring Totem", "mana_spring_known")
        and type(inputs.mana_spring_remaining) == "number" and inputs.mana_spring_remaining <= 2 then
        out.action = "mana_spring_totem"
        out.spell_name = "Mana Spring Totem"
    elseif enh_targets > 1 then
        if is_known(inputs, "Chain Lightning", "chain_lightning_known") and is_ready(inputs.chain_lightning_remaining)
            and inputs.stormstrike_debuff_active == true then
            out.action = "chain_lightning"
            out.spell_name = "Chain Lightning"
        elseif is_known(inputs, "Fire Nova", "firenova_known") and is_ready(inputs.firenova_remaining) then
            out.action = "firenova"
            out.spell_name = "Fire Nova"
        elseif is_known(inputs, "Flame Shock", "flameshock_known") and inputs.flameshock_active ~= true and is_ready(inputs.shock_remaining) then
            out.action = "flameshock"
            out.spell_name = "Flame Shock"
        elseif is_known(inputs, "Stormstrike", "stormstrike_known") and is_ready(inputs.stormstrike_remaining) then
            out.action = "stormstrike"
            out.spell_name = "Stormstrike"
        elseif is_known(inputs, "Earth Shock", "earthshock_known") and is_ready(inputs.shock_remaining) then
            out.action = "earthshock"
            out.spell_name = "Earth Shock"
        elseif is_known(inputs, "Lightning Bolt", "mw_known") and mw_stacks >= 5 then
            out.action = "weave"
            out.spell_name = "Lightning Bolt"
        else
            out.hold = true
            out.hold_text = "WAIT"
        end
    elseif is_known(inputs, "Flame Shock", "flameshock_known") and inputs.flameshock_active ~= true and is_ready(inputs.shock_remaining) then
        out.action = "flameshock"
        out.spell_name = "Flame Shock"
    elseif is_known(inputs, "Stormstrike", "stormstrike_known") and is_ready(inputs.stormstrike_remaining) then
        out.action = "stormstrike"
        out.spell_name = "Stormstrike"
    elseif is_known(inputs, "Lightning Bolt", "mw_known") and mw_stacks >= 5 then
        out.action = "weave"
        out.spell_name = "Lightning Bolt"
    elseif is_known(inputs, "Earth Shock", "earthshock_known") and is_ready(inputs.shock_remaining) then
        out.action = "earthshock"
        out.spell_name = "Earth Shock"
    elseif is_known(inputs, "Fire Nova", "firenova_known") and is_ready(inputs.firenova_remaining) then
        out.action = "firenova"
        out.spell_name = "Fire Nova"
    else
        out.hold = true
        out.hold_text = "WAIT"
    end
    return out
end

--=========================================================================================
-- Live-gather bridge
-- The class modules' gather_guide_inputs publish cooldowns as <x>_remaining, aura
-- state as <x>_remaining / tri-states and a few differently named fields. The
-- evaluators above read the keys below; FG.evaluate hands them a read-through view
-- of the raw inputs: a key the caller set always wins (so direct callers and the
-- offline tests are unchanged), otherwise a live alias or a lazy client cooldown
-- read (by spell name, GCD echo filtered) fills it in. Reads are lazy, so only the
-- fields a rule actually reaches cost a client query, and nothing is stored on the
-- caller's table (no stale value can survive between ticks).
--=========================================================================================
local CD_SPELL_BY_FIELD = {
    -- Warrior
    bt_remaining = "Bloodthirst", ms_remaining = "Mortal Strike", ww_remaining = "Whirlwind",
    shield_slam_remaining = "Shield Slam", revenge_remaining = "Revenge",
    shield_wall_remaining = "Shield Wall", last_stand_remaining = "Last Stand",
    shield_block_remaining = "Shield Block", tc_remaining = "Thunder Clap",
    demo_remaining = "Demoralizing Shout", op_remaining = "Overpower",
    slam_remaining = "Slam", execute_remaining = "Execute",
    spearing_remaining = "Spearing Strike", reckless_swings_remaining = "Reckless Swings",
    -- Paladin
    judge_remaining = "Judgement", cons_remaining = "Consecration", exo_remaining = "Exorcism",
    holy_strike_remaining = "Holy Strike", holy_shock_remaining = "Holy Shock",
    holy_shield_remaining = "Holy Shield", how_remaining = "Hammer of Wrath",
    divine_favor_remaining = "Divine Favor",
    -- Hunter
    raptor_strike_remaining_cd = "Raptor Strike", mongoose_bite_remaining_cd = "Mongoose Bite",
    strider_kick_remaining_cd = "Strider Kick", immolation_trap_remaining_cd = "Immolation Trap",
    summon_hawk_remaining_cd = "Summon Hawk", wing_clip_remaining_cd = "Wing Clip",
    hawk_remaining_cd = "Aspect of the Hawk", arcane_remaining_cd = "Arcane Shot",
    multi_remaining_cd = "Multi-Shot", aimed_remaining_cd = "Aimed Shot",
    sniper_remaining_cd = "Sniper Shot",
    explosive_trap_remaining_cd = "Explosive Trap", volley_remaining_cd = "Volley",
    -- Druid
    barkskin_remaining = "Barkskin", frenzied_regen_remaining = "Frenzied Regeneration",
    enrage_remaining = "Enrage", primal_bite_remaining = "Primal Bite",
    shifting_power_remaining = "Shifting Power",
    hurricane_remaining = "Hurricane", innervate_remaining = "Innervate",
    -- Shaman
    stormstrike_remaining = "Stormstrike", firenova_remaining = "Fire Nova",
    chain_lightning_remaining = "Chain Lightning",
    elemental_mastery_remaining = "Elemental Mastery",
    -- Rogue (Dec APL): lazy reads for the new finisher/builder arms.
    death_mark_remaining = "Death Mark", garrote_remaining = "Garrote", shank_remaining = "Shank",
    shock_remaining = "Flame Shock",
}

-- Seconds left on a spell's own cooldown (0 = ready). The GCD echo (<= 1.51 s) is
-- never a cooldown. nil when the client cannot answer, which the rules read as ready.
-- restricted_seen (file scope, top of module) is set here on a restricted read and cleared
-- by FG.evaluate before each tick, so a secret cooldown never becomes a "ready" claim.
---@param spell_name string
local function live_cooldown(spell_name)
    local api = st and st.api ---@type STApi?
    if not (api and api.GetSpellCooldown) then
        return nil
    end
    local sp_def = FG.SPELLS_BY_NAME and FG.SPELLS_BY_NAME[spell_name]
    local known_id = resolve_known_id(sp_def)
    local query_primary = (st and st.family == "FOREVER" and known_id) or spell_name
    local ok, start, duration, _, _, restricted = pcall(api.GetSpellCooldown, query_primary, known_id)
    -- Unknown, never 0 ("ready"): the flag makes this tick's advice unknown instead.
    if restricted == true then
        restricted_seen = true
        return nil
    end
    if not ok or type(start) ~= "number" or type(duration) ~= "number" then
        return nil
    end
    if canaccessallvalues(duration, start) then
        if duration > 1.51 and start > 0 then
            local now = api.get_time and api.get_time() or 0
            local remaining = start + duration - now
            if remaining > 0 then
                return remaining
            end
        end
    end
    return 0
end

---@param v number
local function positive(v)
    if type(v) ~= "number" then
        return nil
    end
    return v > 0
end

-- Any seal up: Righteousness/Fury rides seal_inactive == false, Command/the twist
-- seal ride the engine's seal state string.
---@param raw table
local function live_seal_active(raw)
    if raw.seal_inactive == false then
        return true
    end
    if raw.seal ~= nil then
        return raw.seal ~= "none"
    end
    return nil
end

-- Target-debuff presence, memoised per evaluate call (the walk is per-call):
-- Hunter's Mark and Expose Armor share this exact shape. Preferred path is the
-- compat tri-state api.aura_state (2026-12-12 RGX-pattern consolidation: RGX-first
-- when the optional RGX-Framework addon is present, local walk otherwise) with
-- the identical present/absent/unknown contract; the legacy scan + per-spell
-- secrecy predicate below stays for stub apis without aura_state.
-- H3 (2026-11-06): nil is UNKNOWN, never "absent" - a nil scan is ambiguous
-- (not there vs list restricted), and only the client's own secrecy predicate
-- may turn that nil into "unknown"; without one (classic clients) nil keeps its
-- historical meaning of absent. A missing api/scan reads "unknown".
---@param memo table
---@param memo_key string
---@param spell_def table
---@return boolean|string
local function live_target_debuff(memo, memo_key, spell_def)
    if memo[memo_key] ~= nil then
        return memo[memo_key]
    end
    local result = nil
    local api = st and st.api ---@type STApi?
    if api and type(api.aura_state) == "function" then
        local state = api.aura_state("target", spell_def, "HARMFUL")
        if state == "present" then
            result = true
        elseif state == "absent" then
            result = false
        elseif state == "unknown" then
            result = "unknown"
        end
    elseif api and api.scan_unit_aura then
        local remaining = api.scan_unit_aura("target", function(_, name)
            return name == spell_def.name
        end, "HARMFUL")
        if remaining ~= nil then
            result = true
        else
            local may_be_secret = false
            local may = api.spell_aura_may_be_secret
            if type(may) == "function" and may(spell_def.id) == true then
                may_be_secret = true
            elseif type(api.auras_may_be_secret) == "function"
                and api.auras_may_be_secret() == true then
                may_be_secret = true
            end
            result = may_be_secret and "unknown" or false
        end
    end
    memo[memo_key] = result == nil and "unknown" or result
    return memo[memo_key]
end

---@param memo table
---@return boolean|string
local function live_hunters_mark(memo)
    return live_target_debuff(memo, "hunters_mark", FG.SPELLS.HUNTERS_MARK)
end

-- Expose Armor debuff on the target (memoised per evaluate call; identical
-- unknown contract to live_hunters_mark). Feeds the Dec Sunder suppression:
-- the APLs never Sunder while Expose Armor is up.
---@param memo table
---@return boolean|string
local function live_expose_armor(memo)
    return live_target_debuff(memo, "expose_armor", FG.SPELLS.EXPOSE_ARMOR)
end

local ALIAS = {
    -- Warrior
    ---@param r table
    ---@return boolean?
    shield_block_active = function(r) return r.has_shield_block_buff end,
    ---@param r table
    ---@return boolean?
    tc_active = function(r) return positive(r.thunder_clap_debuff_remaining) end,
    ---@param r table
    ---@return boolean?
    demo_active = function(r) return positive(r.demo_shout_debuff_remaining) end,
    ---@param r table
    rend_active = function(r)
        if r.rend_remaining == nil and r.rend_known == nil then return nil end
        return positive(r.rend_remaining) == true
    end,
    -- Paladin
    seal_active = live_seal_active,
    -- Hunter
    ---@param r table
    ---@return number?
    mana_fraction = function(r) return r.mana_frac end,
    -- Druid
    ---@param r table
    ---@return boolean|number|nil
    faerie_fire_active = function(r)
        local v = r.ff_debuff_remaining
        if type(v) == "number" then return true end
        return v
    end,
    ---@param r table
    ---@return boolean?
    rip_active = function(r) if r.rip_known ~= nil then return positive(r.rip_remaining) == true end end,
    ---@param r table
    ---@return boolean?
    rake_active = function(r) if r.rake_known ~= nil then return positive(r.rake_remaining) == true end end,
    ---@param r table
    ---@return boolean?
    clearcasting_active = function(r) return r.clearcast end,
    ---@param r table
    ---@return number?
    ttd = function(r) return r.time_to_die end,
    -- Rogue
    ---@param r table
    ---@return number?
    energy = function(r) return r.energy_now end,
    ---@param r table
    ---@return number?
    combo_points = function(r) return r.cp end,
    ---@param r table
    ---@return number?
    snd_remaining = function(r) return r.snd_remains end,
    ---@param r table
    rupture_active = function(r)
        if r.rupture_known == nil then return nil end
        return r.rupture_remains ~= nil
    end,
    ---@param r table
    ---@return boolean?
    ea_active = function(r) return r.ea_remains ~= nil end,
    -- Dec Garrote upkeep: the gather's garrote_dot_active is already tri-state
    -- (true up / false down / nil unknown); pass it through untouched.
    ---@param r table
    ---@return boolean?
    garrote_active = function(r) return r.garrote_dot_active end,
    ---@param r table
    ---@return boolean?
    use_ea = function(r) return r.ea_duty end,
    -- The Forever Venom finisher's usability. The class gather NEVER writes
    -- envenom_usable; it supplies venom_ready (known + usable + off cooldown,
    -- classes/rogue.lua:1241) and venom_buff_active (classes/rogue.lua:1245). The APL
    -- row the engine cites (classes/rogue.lua:2754) is "the buff is down AND cp >= 3".
    -- Tri-state, so an unreadable producer can never invent a missing buff:
    --   true  = ready AND the buff is CONFIRMED down AND cp >= 3
    --   false = ready and buff-down but cp < 3 (a real "not yet")
    --   nil   = unknown (not ready / no buff reading / no cp reading) - never fires.
    -- nil is NOT "down": venom_buff_active is nil when the client has no aura scan at
    -- all (classes/rogue.lua:434-437), and this addon's unknown-hides rule keeps the
    -- row quiet rather than claiming a buff state it did not read.
    ---@param r table
    envenom_usable = function(r)
        if r.venom_ready ~= true or r.venom_buff_active ~= false then
            return nil
        end
        if type(r.cp) ~= "number" then
            return nil
        end
        return r.cp >= 3
    end,
    -- Shaman
    ---@param r table
    flameshock_active = function(r)
        if r.flameshock_allowed == nil then return nil end
        return positive(r.flameshock_remaining) == true
    end,
    ---@param r table
    ---@return boolean?
    soe_active = function(r) return positive(r.strength_of_earth_remaining) end,
    ---@param r table
    searing_active = function(r)
        if r.searing_down == nil then return nil end
        return r.searing_down == false
    end,
    ---@param r table
    lightningshield_active = function(r)
        if r.lightningshield_due == nil then return nil end
        return r.lightningshield_due == false
    end,
    -- D7 (audit 2026-11-05): reads the dedicated watershield_due producer
    -- (classes/shaman.lua gather, Forever-only) - never the Lightning Shield leg.
    ---@param r table
    watershield_active = function(r)
        if r.watershield_due == nil then return nil end
        return r.watershield_due == false
    end,
}

local bridge_raw
local bridge_memo = {}
local bridge_view = setmetatable({}, {
    ---@param _ table
    ---@param key string
    __index = function(_, key)
        local raw = bridge_raw
        local v = raw[key]
        if v ~= nil then
            -- The seal state is the one raw field whose live meaning differs
            -- (seal_inactive only tracks Righteousness/Fury): trust the engine's
            -- own seal state whenever it is present.
            if key == "seal_inactive" and raw.seal ~= nil then
                local active = live_seal_active(raw)
                if active ~= nil then return not active end
            end
            return v
        end
        if key == "hunters_mark_active" then
            local mark = live_hunters_mark(bridge_memo)
            if mark == "unknown" then
                -- H3 (2026-11-06): unknown is not "absent". The cue rule tests
                -- `hunters_mark_active ~= true`, so returning nil would re-cue a mark
                -- that may already be up. Report it as active for the rule (no cue) AND
                -- flag the tick unknown via restricted_seen so the display takes its
                -- HOLD/unknown face instead of a confident action.
                restricted_seen = true
                return true
            end
            return mark
        end
        if key == "expose_armor_active" then
            local exposed = live_expose_armor(bridge_memo)
            if exposed == "unknown" then
                -- Unlike the Hunter's Mark cue, an unreadable list must NOT
                -- suppress Sunder: the Dec gate is "aura confirmed active".
                -- Unknown stays nil (gate passes) but flags the tick unknown.
                restricted_seen = true
                return nil
            end
            return exposed
        end
        if key == "spearing_suitable" then
            -- Dec APL mob-type gate (dragonkin/giant). The client's creature-type
            -- strings for those families are UNCONFIRMED in-client, so an answer
            -- outside the known set is unknown (nil), never a guessed match.
            local api = st and st.api ---@type STApi?
            if api and api.UnitCreatureType then
                local ok, ctype = pcall(api.UnitCreatureType, "target")
                if ok and type(ctype) == "string" then
                    if ctype == "Dragonkin" or ctype == "Dragon" or ctype == "Giant" then
                        return true
                    end
                    return false
                end
            end
            return nil
        end
        if key == "mongoose_bite_usable" and raw.now ~= nil then
            local api = st and st.api ---@type STApi?
            if api and api.IsSpellUsable then
                local ok, usable = pcall(api.IsSpellUsable, "Mongoose Bite")
                if ok then return usable == true end
            end
            return nil
        end
        local alias = ALIAS[key]
        if alias then
            return alias(raw)
        end
        local spell_name = CD_SPELL_BY_FIELD[key]
        if spell_name then
            return live_cooldown(spell_name)
        end
        return nil
    end,
})

---@param inputs table
local function bridge_inputs(inputs)
    bridge_raw = inputs
    for k in pairs(bridge_memo) do
        bridge_memo[k] = nil
    end
    return bridge_view
end

--=========================================================================================
-- Master Evaluator
--=========================================================================================
---@param class string
---@param spec string?
---@param inputs table?
---@param out table?
function FG.evaluate(class, spec, inputs, out)
    inputs = inputs or {}
    out = out or {}
    local raw_inputs = inputs
    inputs = bridge_inputs(raw_inputs)
    out.hold = false
    out.hold_text = nil
    out.riding = nil
    out.filler_slot = nil
    out.judge_slot = nil
    out.waiting_judgement = false
    -- Every field a branch can write is cleared first: the output table is reused
    -- across ticks and fights (nextaction_ui and the class providers pass the same
    -- one back in), so a HOLD / POOL / WAIT branch that sets no action must not
    -- re-display the previous tick's action, and judge_call must not latch the
    -- Judgement icon on later ticks.
    out.action = nil
    out.spell_name = nil
    out.judge_call = nil
    out.rotation_key = nil
    out.inputs_unknown = raw_inputs.inputs_unknown == true
    restricted_seen = false

    local res
    if class == "WARRIOR" then
        res = FG.evaluate_warrior(spec, inputs, out)
    elseif class == "PALADIN" then
        res = FG.evaluate_paladin(spec, inputs, out)
    elseif class == "HUNTER" then
        res = FG.evaluate_hunter(spec, inputs, out)
    elseif class == "ROGUE" then
        res = FG.evaluate_rogue(spec, inputs, out)
    elseif class == "DRUID" then
        res = FG.evaluate_druid(spec, inputs, out)
    elseif class == "SHAMAN" then
        res = FG.evaluate_shaman(spec, inputs, out)
    else
        res = out
    end

    if restricted_seen then
        out.inputs_unknown = true
    end
    if out.judge_call or out.action == "judge" then
        out.judge_slot = "judge"
    end
    return res
end
