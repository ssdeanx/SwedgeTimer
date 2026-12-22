-- tests/forever_guide_state.lua: unit tests for forever_guide.lua
local script_dir = (arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local ROOT = script_dir .. "/../"

local checks, failures = 0, 0
local function check(cond, label)
    checks = checks + 1
    if not cond then failures = failures + 1; print("FAIL  " .. label) end
end
local function eq(got, want, label)
    checks = checks + 1
    if got ~= want then
        failures = failures + 1
        print("FAIL  " .. label .. "  (got " .. tostring(got) .. ", want " .. tostring(want) .. ")")
    end
end

local st = {}
local env = setmetatable({}, {
    __index = function(_, key)
        error("forever_guide.lua touched the global '" .. tostring(key) .. "'", 2)
    end,
})
env.math = math
env.type = type
env.tostring = tostring
env.pairs = pairs
env.pcall = pcall
env.string = string
env.select = select
env.setmetatable = setmetatable
env.tonumber = tonumber
-- WoW client secret-value access probes (the 2.2.0 hardening calls them directly).
env.canaccessvalue = function() return true end
env.canaccessallvalues = function() return true end

local chunk, err = loadfile(ROOT .. "forever_guide.lua")
if not chunk then error("could not load forever_guide.lua: " .. tostring(err)) end
setfenv(chunk, env)
chunk("SwedgeTimer", st)

local FG = st.forever_guide
check(type(FG) == "table", "forever_guide module loaded")
check(type(FG.SPELLS) == "table", "SPELLS table exists")
check(type(FG.SPELLS_BY_CLASS) == "table", "SPELLS_BY_CLASS table exists")

-- 1. WARRIOR
-- Prot
local out = FG.evaluate("WARRIOR", "prot", { ["Shield Slam"] = true, rage = 30 })
eq(out.action, "shield_slam", "warrior prot: shield slam ready by name")
eq(out.spell_name, "Shield Slam", "warrior prot: spell name is Shield Slam")

out = FG.evaluate("WARRIOR", "prot", { ["Shield Wall"] = true, player_health_pct = 30, rage = 10 })
eq(out.action, "shield_wall", "warrior prot: shield wall defensive")

out = FG.evaluate("WARRIOR", "prot", { ["Last Stand"] = true, player_health_pct = 38, rage = 10 })
eq(out.action, "last_stand", "warrior prot: last stand defensive")

out = FG.evaluate("WARRIOR", "prot", { ["Shield Block"] = true, shield_block_active = false, rage = 40 })
eq(out.action, "shield_block", "warrior prot: shield block at the Dec rage>=40 leg")
out = FG.evaluate("WARRIOR", "prot", { ["Shield Block"] = true, shield_block_active = false, rage = 39, shield_slam_remaining = 1.0 })
eq(out.action, "shield_block", "warrior prot: shield block on the Shield Slam soon leg")
out = FG.evaluate("WARRIOR", "prot", { ["Shield Block"] = true, shield_block_active = false, rage = 39, shield_slam_remaining = 2.0 })
check(out.action ~= "shield_block", "warrior prot: shield block withheld at rage39/SS2s (Dec legs)")

out = FG.evaluate("WARRIOR", "prot", { ["Revenge"] = true, revenge_usable = true, rage = 10, shield_slam_remaining = 5 })
eq(out.action, "revenge", "warrior prot: revenge proc ready")
eq(out.spell_name, "Revenge", "warrior prot: spell name is Revenge")

out = FG.evaluate("WARRIOR", "prot", { ["Bloodthirst"] = true, shield_slam_remaining = 5, revenge_usable = false, rage = 35 })
eq(out.action, "bt", "warrior prot: fury-prot bloodthirst fallback")

-- Arms
out = FG.evaluate("WARRIOR", "arms", { ["Mortal Strike"] = true, rage = 35 })
eq(out.action, "ms", "warrior arms: mortal strike ready by name")
eq(out.spell_name, "Mortal Strike", "warrior arms: spell name is Mortal Strike")

out = FG.evaluate("WARRIOR", "arms", { ["Overpower"] = true, bloodthrill_active = true, rage = 10, ms_remaining = 4 })
eq(out.action, "op", "warrior arms: overpower on bloodthrill proc")

out = FG.evaluate("WARRIOR", "arms", { ["Execute"] = true, target_health_pct = 15, ms_remaining = 4, op_remaining = 4, rage = 20 })
eq(out.action, "execute", "warrior arms: execute in execute phase")

-- Fury
out = FG.evaluate("WARRIOR", "fury", { ["Bloodthirst"] = true, rage = 35 })
eq(out.action, "bt", "warrior fury: bloodthirst ready by name")
eq(out.spell_name, "Bloodthirst", "warrior fury: spell name is Bloodthirst")

out = FG.evaluate("WARRIOR", "fury", { ["Whirlwind"] = true, bt_remaining = 4, rage = 30 })
eq(out.action, "ww", "warrior fury: whirlwind when bt on cd")

out = FG.evaluate("WARRIOR", "fury", { ["Cleave"] = true, bt_remaining = 4, ww_remaining = 4, target_count = 2, rage = 30 })
eq(out.action, "cleave", "warrior fury: cleave multi-target")

-- General Leveling Warrior (No MS, No BT)
out = FG.evaluate("WARRIOR", nil, { ["Heroic Strike"] = true, ["Rend"] = true, rend_active = false, rage = 15 })
eq(out.rotation_key, "general", "warrior leveling: spec resolves to general")
eq(out.action, "rend", "warrior leveling: rend upkeep prioritized")
eq(out.spell_name, "Rend", "warrior leveling: spell name is Rend")

out = FG.evaluate("WARRIOR", nil, { ["Heroic Strike"] = true, ["Rend"] = true, rend_active = true, rage = 35 })
eq(out.action, "hs", "warrior leveling: dumps rage with heroic strike")
eq(out.spell_name, "Heroic Strike", "warrior leveling: spell name is Heroic Strike")

-- 2. PALADIN
-- Prot
out = FG.evaluate("PALADIN", "prot", { has_rf = false, ["Righteous Fury"] = true })
eq(out.action, "rf", "paladin prot: missing rf prompts rf by name")
eq(out.spell_name, "Righteous Fury", "paladin prot: spell name is Righteous Fury")

out = FG.evaluate("PALADIN", "prot", { has_rf = true, seal_active = true, ["Judgement"] = true })
eq(out.action, "judge", "paladin prot: judge ready")
eq(out.spell_name, "Judgement", "paladin prot: spell name is Judgement")

out = FG.evaluate("PALADIN", "prot", { has_rf = true, seal_inactive = true, ["Seal of Fury"] = true, judge_remaining = 5 })
eq(out.action, "sof", "paladin prot: seal of fury upkeep")
eq(out.spell_name, "Seal of Fury", "paladin prot: spell name is Seal of Fury")

out = FG.evaluate("PALADIN", "prot", { has_rf = true, seal_active = true, ["Consecration"] = true, judge_remaining = 5, mana_pct = 50 })
eq(out.action, "consecration", "paladin prot: consecration ready")
eq(out.spell_name, "Consecration", "paladin prot: spell name is Consecration")

out = FG.evaluate("PALADIN", "prot", { has_rf = true, seal_active = true, ["Holy Shield"] = true, judge_remaining = 5, cons_remaining = 5, mana_pct = 50 })
eq(out.action, "holy_shield", "paladin prot: holy shield ready")
eq(out.spell_name, "Holy Shield", "paladin prot: spell name is Holy Shield")

out = FG.evaluate("PALADIN", "prot", { has_rf = true, seal_active = true, ["Holy Strike"] = true, judge_remaining = 5, cons_remaining = 5, holy_shield_remaining = 5 })
eq(out.action, "holy_strike", "paladin prot: holy strike ready")
eq(out.spell_name, "Holy Strike", "paladin prot: spell name is Holy Strike")

-- Ret
out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true })
eq(out.action, "judge", "paladin ret: judge prioritized first")
eq(out.spell_name, "Judgement", "paladin ret: spell name is Judgement")

out = FG.evaluate("PALADIN", "ret", { ["Hammer of Wrath"] = true, judge_remaining = 5, target_health_pct = 15 })
eq(out.action, "how", "paladin ret: how in execute by name")
eq(out.spell_name, "Hammer of Wrath", "paladin ret: spell name is Hammer of Wrath")

out = FG.evaluate("PALADIN", "ret", { ["Holy Strike"] = true, judge_remaining = 4 })
eq(out.action, "holy_strike", "paladin ret: holy strike ready by name")
eq(out.spell_name, "Holy Strike", "paladin ret: spell name is Holy Strike")

out = FG.evaluate("PALADIN", "ret", { ["Seal of Command"] = true, judge_remaining = 4, holy_strike_remaining = 4, seal_inactive = true })
eq(out.action, "soc", "paladin ret: seal of command refresh")
eq(out.spell_name, "Seal of Command", "paladin ret: spell name is Seal of Command")

out = FG.evaluate("PALADIN", "ret", { ["Consecration"] = true, judge_remaining = 4, holy_strike_remaining = 4, seal_active = true, mana_pct = 40 })
eq(out.action, "consecration", "paladin ret: consecration weave")
eq(out.spell_name, "Consecration", "paladin ret: spell name is Consecration")

-- General Leveling Paladin (No SoC, No Shock)
out = FG.evaluate("PALADIN", nil, { ["Seal of Righteousness"] = true, seal_inactive = true })
eq(out.rotation_key, "general", "paladin leveling: spec resolves to general")
eq(out.action, "sor", "paladin leveling: seal upkeep")
eq(out.spell_name, "Seal of Righteousness", "paladin leveling: spell name is Seal of Righteousness")

out = FG.evaluate("PALADIN", nil, { ["Holy Strike"] = true, ["Judgement"] = true, judge_remaining = 5, seal_active = true })
eq(out.rotation_key, "general", "paladin leveling: spec resolves to general")
eq(out.action, "holy_strike", "paladin leveling: holy strike on cd")
eq(out.spell_name, "Holy Strike", "paladin leveling: spell name is Holy Strike")

-- Shockadin
out = FG.evaluate("PALADIN", "shockadin", { ["Judgement"] = true })
eq(out.action, "judge", "paladin shockadin: judge first")

out = FG.evaluate("PALADIN", "shockadin", { ["Consecration"] = true, judge_remaining = 4, mana_pct = 50 })
eq(out.action, "consecration", "paladin shockadin: consecration second")

out = FG.evaluate("PALADIN", "shockadin", { ["Holy Strike"] = true, judge_remaining = 4, cons_remaining = 4, seal_active = true })
eq(out.action, "holy_strike", "paladin shockadin: holy strike weave")

out = FG.evaluate("PALADIN", "shockadin", { ["Holy Shock"] = true, judge_remaining = 4, cons_remaining = 4, holy_strike_remaining = 4, seal_active = true })
eq(out.action, "holy_shock", "paladin shockadin: holy shock ready by name")
eq(out.spell_name, "Holy Shock", "paladin shockadin: spell name is Holy Shock")

-- 3. HUNTER
-- Melee Spec (Survival / Strider Kick)
out = FG.evaluate("HUNTER", "melee", { ["Raptor Strike"] = true })
eq(out.action, "raptor_strike", "hunter melee: raptor strike ready by name")
eq(out.spell_name, "Raptor Strike", "hunter melee: spell name is Raptor Strike")

out = FG.evaluate("HUNTER", "melee", { raptor_strike_remaining_cd = 4, ["Strider Kick"] = true })
eq(out.action, "strider_kick", "hunter melee: strider kick ready by name")
eq(out.spell_name, "Strider Kick", "hunter melee: spell name is Strider Kick")

out = FG.evaluate("HUNTER", nil, { ["Strider Kick"] = true, raptor_strike_remaining_cd = 4 })
eq(out.rotation_key, "melee", "hunter spec resolves to melee when strider kick known")

-- Ranged / Weave Leveling Hunter
out = FG.evaluate("HUNTER", nil, { ["Hunter's Mark"] = true, hunters_mark_active = false })
eq(out.rotation_key, "ranged", "hunter leveling: spec resolves to ranged")
eq(out.action, "hunters_mark", "hunter ranged: hunter's mark down by name")
eq(out.spell_name, "Hunter's Mark", "hunter ranged: spell name is Hunter's Mark")

out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, ["Serpent Sting"] = true, serpent_active = false })
eq(out.action, "serpent", "hunter ranged: serpent sting down by name")
eq(out.spell_name, "Serpent Sting", "hunter ranged: spell name is Serpent Sting")

out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Arcane Shot"] = true })
eq(out.action, "arcane", "hunter ranged: arcane shot ready by name")
eq(out.spell_name, "Arcane Shot", "hunter ranged: spell name is Arcane Shot")

out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Multi-Shot"] = true, arcane_remaining_cd = 4 })
eq(out.action, "multi", "hunter ranged: multi-shot ready")
eq(out.spell_name, "Multi-Shot", "hunter ranged: spell name is Multi-Shot")

out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Aimed Shot"] = true, arcane_remaining_cd = 4, multi_remaining_cd = 4, use_aimed_shot = true })
eq(out.action, "aimed", "hunter ranged: aimed shot ready (turret var on)")
eq(out.spell_name, "Aimed Shot", "hunter ranged: spell name is Aimed Shot")

out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Sniper Shot"] = true, arcane_remaining_cd = 4, multi_remaining_cd = 4, aimed_remaining_cd = 4, use_sniper_shot = true })
eq(out.action, "sniper", "hunter ranged: sniper shot ready (turret var on)")
eq(out.spell_name, "Sniper Shot", "hunter ranged: spell name is Sniper Shot")

-- Full-band producer wiring (audit228): the gather's published inputs
-- (exact yards in the sniper band + producer tri-state + zone band) reach
-- the same arm; without the producer the arm stays dark even in band.
out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Sniper Shot"] = true, arcane_remaining_cd = 4, multi_remaining_cd = 4, aimed_remaining_cd = 4, use_sniper_shot = true, unit_distance = 40, weave_band = "sniper_only" })
eq(out.action, "sniper", "hunter sniper band: 40 yd producer inputs cue sniper")
out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true, ["Sniper Shot"] = true, arcane_remaining_cd = 4, multi_remaining_cd = 4, aimed_remaining_cd = 4, unit_distance = 40, weave_band = "sniper_only" })
check(out.action ~= "sniper",
    "hunter sniper band: no producer tri-state keeps the arm dark (never guessed)")

-- Weave in melee range
out = FG.evaluate("HUNTER", "ranged", { unit_distance = 4, ["Raptor Strike"] = true })
eq(out.action, "raptor_strike", "hunter weave in melee: raptor strike")

out = FG.evaluate("HUNTER", "ranged", { unit_distance = 4, ["Strider Kick"] = true, raptor_strike_remaining_cd = 4 })
eq(out.action, "strider_kick", "hunter weave in melee: strider kick")

-- 4. ROGUE
out = FG.evaluate("ROGUE", "mutilate", { ["Mutilate"] = true, combo_points = 2, energy = 65, snd_remaining = 10 })
eq(out.action, "mutilate", "rogue mutilate: mutilate builder by name")
eq(out.spell_name, "Mutilate", "rogue mutilate: spell name is Mutilate")

out = FG.evaluate("ROGUE", "combat_bs", { ["Backstab"] = true, combo_points = 2, energy = 65, snd_remaining = 10 })
eq(out.action, "backstab", "rogue combat_bs: backstab builder by name")
eq(out.spell_name, "Backstab", "rogue combat_bs: spell name is Backstab")

out = FG.evaluate("ROGUE", "hemo", { ["Hemorrhage"] = true, combo_points = 2, energy = 40, snd_remaining = 10 })
eq(out.action, "hemo", "rogue hemo: hemorrhage builder by name")
eq(out.spell_name, "Hemorrhage", "rogue hemo: spell name is Hemorrhage")

out = FG.evaluate("ROGUE", nil, { ["Sinister Strike"] = true, combo_points = 1, energy = 50, snd_remaining = 10 })
eq(out.rotation_key, "combat_ss", "rogue leveling: spec resolves to combat_ss")
eq(out.action, "ss", "rogue ss: sinister strike builder by name")
eq(out.spell_name, "Sinister Strike", "rogue ss: spell name is Sinister Strike")

out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 2, ["Slice and Dice"] = true, snd_remaining = 0, energy = 30 })
eq(out.action, "snd", "rogue: slice and dice down at low cp")
eq(out.spell_name, "Slice and Dice", "rogue: spell name is Slice and Dice")

out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, ["Rupture"] = true, energy = 40, snd_remaining = 10 })
eq(out.action, "rupture", "rogue: rupture finisher at 5 cp by name")
eq(out.spell_name, "Rupture", "rogue: spell name is Rupture")

out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, ["Eviscerate"] = true, rupture_active = true, energy = 40, snd_remaining = 10 })
eq(out.action, "eviscerate", "rogue: eviscerate finisher at 5 cp")
eq(out.spell_name, "Eviscerate", "rogue: spell name is Eviscerate")

-- Dec-2026 APL retired the Venom finisher: the APL casts no 1310703 anywhere
-- (Eviscerate row 23 is the finisher). A Venom-ready state must cue NOTHING.
out = FG.evaluate("ROGUE", "mutilate", { combo_points = 4, ["Venom"] = true, envenom_usable = true, energy = 40, snd_remaining = 10 })
check(out.action ~= "envenom", "rogue: the Venom finisher is retired (Dec APL casts no Venom)")
check(out.spell_name ~= "Venom", "rogue: no Venom cue name under the Dec APL")

-- Forever producer mapping (classes/rogue.lua:1241,1245): the class gather sets
-- venom_ready and venom_buff_active. Under the Dec APL neither feeds a finisher
-- arm (Venom retired above); the bridge mapping stays for the slot's own state,
-- and these pins now assert the retired cue stays quiet in every Venom state.
local venom_inputs = {
    cp = 4, energy_now = 40,
    ["Venom"] = true,          -- known, by the client name
    venom_ready = true,        -- known + usable + off cooldown (utility_ready)
    venom_buff_active = false, -- the aura walk completed without the Venom buff
}
out = FG.evaluate("ROGUE", "mutilate", venom_inputs, {})
check(out.action ~= "envenom", "forever venom: ready + buff down cues no finisher (retired)")
check(out.spell_name ~= "Venom", "forever venom: no Venom cue name (retired)")

-- The cp >= 3 boundary: at exactly 3 cp the engine's finisher entry gate is open only
-- through its SnD-expiry arm (cp >= 3 and snd_rem <= 2); with SnD not tracked the
-- SnD-refresh branch cannot outrank Venom, so this pins the alias's own cp >= 3.
local venom_cp3 = {
    cp = 3, energy_now = 40,
    ["Venom"] = true, venom_ready = true, venom_buff_active = false,
    snd_remains = 2,
}
out = FG.evaluate("ROGUE", "mutilate", venom_cp3, {})
check(out.action ~= "envenom", "forever venom: cp3 Venom state cues no finisher (retired)")

-- The buff is up: the APL condition is false, so the row must stay quiet.
local venom_buff_up = {
    cp = 4, energy_now = 40, ["Venom"] = true,
    venom_ready = true, venom_buff_active = true,
}
out = FG.evaluate("ROGUE", "mutilate", venom_buff_up, {})
check(out.action ~= "envenom", "forever venom: an active Venom buff suppresses the finisher")
check(out.spell_name ~= "Venom", "forever venom: no Venom name while the buff is up")

-- Not ready (the class's utility_ready returned nil): no row.
local venom_not_ready = {
    cp = 4, energy_now = 40, ["Venom"] = true,
    venom_ready = nil, venom_buff_active = false,
}
out = FG.evaluate("ROGUE", "mutilate", venom_not_ready, {})
check(out.action ~= "envenom", "forever venom: a not-ready spell suppresses the finisher")

-- Unreadable buff state (the class read nil: no aura scan at all): nil is NOT "down",
-- so the row stays quiet instead of claiming a buff state it never read.
local venom_unreadable = {
    cp = 4, energy_now = 40, ["Venom"] = true,
    venom_ready = true, venom_buff_active = nil,
}
out = FG.evaluate("ROGUE", "mutilate", venom_unreadable, {})
check(out.action ~= "envenom", "forever venom: an unreadable buff stays unknown (nil is not down)")

out = FG.evaluate("ROGUE", "combat_ss", { ["Riposte"] = true, riposte_usable = true, energy = 20 })
eq(out.action, "riposte", "rogue: riposte proc prompts by name")
eq(out.spell_name, "Riposte", "rogue: spell name is Riposte")

-- 5. DRUID
out = FG.evaluate("DRUID", "bear", { ["Barkskin"] = true, player_health_pct = 35 })
eq(out.action, "barkskin", "druid bear: barkskin defensive")
eq(out.spell_name, "Barkskin", "druid bear: spell name is Barkskin")

-- Dec APL: Frenzied Regeneration at <=28% health, no rage gate (was hp<=35 + rage>=10).
out = FG.evaluate("DRUID", "bear", { ["Frenzied Regeneration"] = true, player_health_pct = 28, rage = 0 })
eq(out.action, "frenzied_regen", "druid bear: frenzied regen defensive at 28% with no rage")
eq(out.spell_name, "Frenzied Regeneration", "druid bear: spell name is Frenzied Regeneration")
out = FG.evaluate("DRUID", "bear", { ["Frenzied Regeneration"] = true, player_health_pct = 29 })
check(out.action ~= "frenzied_regen", "druid bear: frenzied regen stays quiet at 29% (Dec threshold)")

-- Dec APL carries Enrage as prepull-only; the rotation cue is retired.
out = FG.evaluate("DRUID", "bear", { ["Enrage"] = true, rage = 5 })
check(out.action ~= "enrage", "druid bear: no Enrage rotation cue (Dec APL prepull-only)")
check(out.spell_name ~= "Enrage", "druid bear: no Enrage cue name in rotation")

out = FG.evaluate("DRUID", "bear", { enrage_remaining = 30, ["Faerie Fire (Feral)"] = true, faerie_fire_active = false })
eq(out.action, "faerie_fire", "druid bear: faerie fire upkeep")

out = FG.evaluate("DRUID", "bear", { enrage_remaining = 30, faerie_fire_active = true, ["Primal Bite"] = true, rage = 30 })
eq(out.action, "primal_bite", "druid bear: primal bite ready")
eq(out.spell_name, "Primal Bite", "druid bear: spell name is Primal Bite")

out = FG.evaluate("DRUID", "bear", { enrage_remaining = 30, faerie_fire_active = true, ["Lacerate"] = true, lacerate_stacks = 2, rage = 20 })
eq(out.action, "lacerate", "druid bear: lacerate build")
eq(out.spell_name, "Lacerate", "druid bear: spell name is Lacerate")

out = FG.evaluate("DRUID", "bear", { enrage_remaining = 30, faerie_fire_active = true, lacerate_stacks = 5, lacerate_remaining = 10, ["Maul"] = true, rage = 20 })
eq(out.action, "maul", "druid bear: maul ready by name")
eq(out.spell_name, "Maul", "druid bear: spell name is Maul")

out = FG.evaluate("DRUID", "cat", { prowl_active = true, ["Ravage"] = true, energy = 65 })
eq(out.action, "ravage", "druid cat: ravage in prowl")
eq(out.spell_name, "Ravage", "druid cat: spell name is Ravage")

out = FG.evaluate("DRUID", "cat", { ["Faerie Fire (Feral)"] = true, faerie_fire_active = false })
eq(out.action, "faerie_fire", "druid cat: faerie fire down by name")
eq(out.spell_name, "Faerie Fire (Feral)", "druid cat: spell name is Faerie Fire (Feral)")

out = FG.evaluate("DRUID", "cat", { faerie_fire_active = true, combo_points = 5, ["Rip"] = true, energy = 40 })
eq(out.action, "rip", "druid cat: rip finisher at 5 cp by name")
eq(out.spell_name, "Rip", "druid cat: spell name is Rip")

out = FG.evaluate("DRUID", "cat", { faerie_fire_active = true, combo_points = 5, rip_active = true, ["Ferocious Bite"] = true, energy = 40 })
eq(out.action, "ferocious_bite", "druid cat: ferocious bite finisher at 5 cp")
eq(out.spell_name, "Ferocious Bite", "druid cat: spell name is Ferocious Bite")

out = FG.evaluate("DRUID", "cat", { faerie_fire_active = true, combo_points = 2, ["Rake"] = true, rake_active = false, energy = 40 })
eq(out.action, "rake", "druid cat: rake upkeep")
eq(out.spell_name, "Rake", "druid cat: spell name is Rake")

-- 6. SHAMAN
out = FG.evaluate("SHAMAN", "enhancement", { ["Flame Shock"] = true, flameshock_active = false })
eq(out.action, "flameshock", "shaman: flame shock down by name")
eq(out.spell_name, "Flame Shock", "shaman: spell name is Flame Shock")

out = FG.evaluate("SHAMAN", "enhancement", { flameshock_active = true, ["Stormstrike"] = true })
eq(out.action, "stormstrike", "shaman: stormstrike ready by name")
eq(out.spell_name, "Stormstrike", "shaman: spell name is Stormstrike")

out = FG.evaluate("SHAMAN", "enhancement", { flameshock_active = true, stormstrike_remaining = 6, mw_stacks = 5, ["Lightning Bolt"] = true })
eq(out.action, "weave", "shaman: instant lightning bolt at 5 mw stacks")
eq(out.spell_name, "Lightning Bolt", "shaman: spell name is Lightning Bolt")

out = FG.evaluate("SHAMAN", "enhancement", { flameshock_active = true, stormstrike_remaining = 6, mw_stacks = 2, ["Earth Shock"] = true })
eq(out.action, "earthshock", "shaman: earth shock ready")
eq(out.spell_name, "Earth Shock", "shaman: spell name is Earth Shock")

out = FG.evaluate("SHAMAN", "enhancement", { flameshock_active = true, stormstrike_remaining = 6, shock_remaining = 4, ["Fire Nova"] = true, mana_fraction = 0.5 })
eq(out.action, "firenova", "shaman: fire nova ready")
eq(out.spell_name, "Fire Nova", "shaman: spell name is Fire Nova")

out = FG.evaluate("SHAMAN", nil, { ["Lightning Shield"] = true, lightningshield_active = false, shock_remaining = 5 })
eq(out.rotation_key, "general", "shaman leveling: spec resolves to general")
-- Dec APL enh shield is Water Shield (prepull + upkeep row); Lightning Shield
-- has no enh row and its cue is retired with the Searing arm.
check(out.action ~= "lightningshield", "shaman leveling: no Lightning Shield cue under the Dec APL")


-- 7. LIVE GATHER BRIDGE: the class gather_guide_inputs key names (what the game
-- actually feeds), not the evaluator's own names.
check(FG.SPELLS.FLAME_SHOCK.id == 8050, "flame shock uses its own rank-1 id (8050)")
check(FG.SPELLS.FLAME_SHOCK.id ~= FG.SPELLS.EARTH_SHOCK.id, "flame shock id is not earth shock's id")

-- Venom: the Forever client names the rogue poison "Venom" (id 1310703). The Lua key
-- stays ENVENOM and the action / slot key stays "envenom" so nothing ripples into the
-- class modules; only the client-facing name changes.
eq(FG.SPELLS.ENVENOM.name, "Venom", "envenom definition carries the client name Venom")
eq(FG.SPELLS.ENVENOM.id, 1310703, "envenom keeps id 1310703")
eq(FG.SPELLS_BY_NAME["Venom"], FG.SPELLS.ENVENOM, "SPELLS_BY_NAME maps Venom to the envenom definition")
check(FG.SPELLS_BY_NAME["Envenom"] == nil, "the stale Envenom name is gone from SPELLS_BY_NAME")

local function has_key(class, key)
    local slots = FG.get_guide_slots(class)
    for i = 1, #slots do
        if slots[i].key == key then return true end
    end
    return false
end
local function has_hud_key(class, key)
    local slots = FG.get_hud_slots(class)
    for i = 1, #slots do
        if slots[i].key == key then return true end
    end
    return false
end
check(has_key("HUNTER", "counterattack"), "guide slot key matches action: counterattack")
check(has_hud_key("HUNTER", "counterattack"), "hud slot key matches action: counterattack")
check(has_key("HUNTER", "raptor_strike"), "guide slot key matches action: raptor_strike")
check(has_key("HUNTER", "aspect_hawk"), "guide slot key matches action: aspect_hawk")
check(has_key("DRUID", "ferocious_bite") and has_key("DRUID", "demoralizing_roar"), "guide slot keys match druid actions")
check(has_key("ROGUE", "ea"), "guide slot key matches rogue action: ea")
check(has_key("ROGUE", "envenom"), "venom keeps the guide slot key envenom")
check(has_hud_key("ROGUE", "envenom"), "venom keeps the hud slot key envenom (no class-module ripple)")

-- Warrior: Bloodthirst on cooldown by the client (no bt_remaining fed, as on Forever).
local cd_state = { Bloodthirst = { 100, 6 } }
st.api = {
    get_time = function() return 102 end,
    GetSpellCooldown = function(name)
        local c = cd_state[name]
        if c then return c[1], c[2] end
        return 0, 0
    end,
}
out = FG.evaluate("WARRIOR", "fury", { ["Bloodthirst"] = true, ["Whirlwind"] = true, rage = 40 })
eq(out.action, "ww", "live: bloodthirst on client cooldown is not prompted (lazy cooldown read)")
cd_state = {}
out = FG.evaluate("WARRIOR", "fury", { ["Bloodthirst"] = true, ["Whirlwind"] = true, rage = 40 })
eq(out.action, "bt", "live: bloodthirst ready by client cooldown is prompted")
st.api = nil

-- Paladin ret: live seal state (seal = "soc", seal_inactive reports only Righteousness).
out = FG.evaluate("PALADIN", "ret", { ["Seal of Command"] = true, ["Consecration"] = true,
    seal = "soc", seal_inactive = true, judge_remaining = 5, holy_strike_remaining = 5,
    cons_remaining = 0, exo_remaining = 5, mana_pct = 50 })
eq(out.action, "consecration", "live: seal up by engine seal state does not re-prompt the seal")

-- Rogue: energy_now / cp / snd_remains / rupture_remains.
out = FG.evaluate("ROGUE", "combat_ss", { ["Eviscerate"] = true, ["Rupture"] = true,
    energy_now = 80, cp = 5, snd_remains = 10, rupture_known = true, rupture_remains = 12 })
eq(out.action, "eviscerate", "live: rogue reads cp/energy_now and an up Rupture")

-- Druid: form_index + rage + the Faerie Fire debuff clock.
out = FG.evaluate("DRUID", nil, { ["Maul"] = true, ["Faerie Fire (Feral)"] = true,
    form_index = 1, rage = 30, ff_debuff_remaining = 10 })
eq(out.rotation_key, "bear", "live: druid bear form from form_index")
eq(out.action, "maul", "live: bear rotation runs with Faerie Fire debuff up")

-- Shaman: Flame Shock dot clock.
out = FG.evaluate("SHAMAN", "enhancement", { ["Flame Shock"] = true, ["Stormstrike"] = true,
    flameshock_allowed = true, flameshock_remaining = 8, stormstrike_remaining = 0, shock_remaining = 0 })
eq(out.action, "stormstrike", "live: flame shock up (tracker remaining) moves on to stormstrike")

-- Hunter: Aspect of the Hawk has no Dec APL rotation row (prepull only); the
-- rotation cue is retired in both specs (the slot/HUD icon remains).
out = FG.evaluate("HUNTER", "ranged", { ["Aspect of the Hawk"] = true, hawk_remaining_cd = 0 })
check(out.action ~= "aspect_hawk", "aspect of the hawk: no rotation cue under the Dec APL (ranged)")

out = FG.evaluate("HUNTER", "melee", { ["Aspect of the Hawk"] = true, hawk_remaining_cd = 0 })
check(out.action ~= "aspect_hawk", "aspect of the hawk: no rotation cue under the Dec APL (melee)")
out = FG.evaluate("ROGUE", "combat_ss", { ["Sinister Strike"] = true, energy_now = 60, cp = 2, snd_remains = 10 })
eq(out.action, "ss", "live: rogue builder fires on energy_now (not pooled at 0)")

-- 8. OUTPUT-TABLE REUSE: every field the model can write is cleared before the
-- branch runs. nextaction_ui and the class providers hand the same table back on
-- every tick, so a HOLD / POOL / WAIT branch must not re-display the last action,
-- and judge_call must not latch the Judgement icon on later ticks.
local reuse = {}
eq(FG.evaluate("PALADIN", "ret", { ["Judgement"] = true }, reuse), reuse,
    "reuse: evaluate returns the caller's reused table")
eq(reuse.action, "judge", "reuse: first tick cues Judgement")
eq(reuse.judge_call, true, "reuse: first tick sets judge_call")
eq(FG.evaluate("PALADIN", "prot", { has_rf = true, seal_active = true }, reuse), reuse,
    "reuse: the second tick writes into the same table")
eq(reuse.hold, true, "reuse: second tick takes a HOLD/WAIT branch")
eq(reuse.hold_text, "WAIT", "reuse: second tick carries the WAIT text")
eq(reuse.action, nil, "reuse: a no-action branch clears the previous action")
eq(reuse.spell_name, nil, "reuse: a no-action branch clears the previous spell name")
eq(reuse.judge_call, nil, "reuse: judge_call does not latch across ticks")
eq(reuse.judge_slot, nil, "reuse: judge_slot does not latch across ticks")
eq(reuse.rotation_key, "prot", "reuse: the current tick's rotation_key still lands")
eq(FG.evaluate("NOPE", nil, {}, reuse), reuse, "reuse: an unknown class still returns the caller's table")
eq(reuse.action, nil, "reuse: an unknown class clears the action")
eq(reuse.rotation_key, nil, "reuse: an unknown class clears the rotation_key")

-- 9. RESTRICTED COOLDOWN READS (secret timing): compat's fifth return is true only
-- when the client handed back secret timing and no readable fallback answered. That
-- is unknown, never "ready": the tick is flagged inputs_unknown so the display
-- suppresses the advice (M6). An absent/nil fifth return is the classic shape and
-- must behave exactly as before.
st.api = {
    get_time = function() return 100 end,
    GetSpellCooldown = function() return 0, 0, 0, 0, true end,
}
out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true })
eq(out.inputs_unknown, true, "restricted: a restricted cooldown read marks the tick unknown")
st.api = {
    get_time = function() return 100 end,
    GetSpellCooldown = function() return 0, 0, 0, 0 end,
}
out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true })
eq(out.inputs_unknown, false, "restricted: an absent fifth return leaves the tick known")
eq(out.action, "judge", "restricted: the nil-flag path still cues Judgement")
out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true, inputs_unknown = true })
eq(out.inputs_unknown, true, "restricted: the caller's unknown bit is preserved")
st.api = nil

-- 9b. CLASS-GATHER UNKNOWN CONTRACT (H1/H2/H4/M2, 2026-11-06)
-- The class gathers publish `inputs_unknown = true` when a read was restricted (see the
-- per-class suites). This pins what the engine does with that shape, and WHY the bit is
-- mandatory: a nil cooldown alone is NOT unknown - forever_guide.is_ready(nil) is true -
-- so without the bit the same restricted read becomes a confident cue. With the bit the
-- display's own suppression (nextaction_ui.lua:638) withholds every advice target.
do
    -- PALADIN / Judgement: the gather writes the never-ready sentinel (999) for a
    -- restricted Judgement and sets the bit. The engine must not cue it.
    out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true, judge_remaining = 0 })
    eq(out.action, "judge", "gather H2: a raw 0 reads ready and cues Judgement (the defect)")
    eq(out.inputs_unknown, false, "gather H2: the raw-0 cue carries no unknown bit")
    out = FG.evaluate("PALADIN", "ret",
        { ["Judgement"] = true, judge_remaining = 999, inputs_unknown = true })
    eq(out.inputs_unknown, true, "gather H2: the restricted gather output is unknown")
    eq(out.action, nil, "gather H2: the restricted Judgement is never cued")

    -- HUNTER / Arcane Shot: nil alone still reads ready (is_ready(nil) is true); the
    -- gather's unknown bit is what suppresses the cue.
    local hunter_restricted = {
        hunters_mark_active = true, serpent_active = true, ["Arcane Shot"] = true,
        arcane_remaining_cd = nil,
    }
    out = FG.evaluate("HUNTER", "ranged", hunter_restricted)
    eq(out.action, "arcane", "gather H2: a nil Arcane cooldown alone still cues (is_ready(nil))")
    eq(out.inputs_unknown, false, "gather H2: nil alone is not unknown - the bit is mandatory")
    hunter_restricted.inputs_unknown = true
    out = FG.evaluate("HUNTER", "ranged", hunter_restricted)
    eq(out.inputs_unknown, true, "gather H2: the restricted hunter tick is unknown")
    eq(out.action, "arcane", "gather H2: the cue is suppressed by the unknown bit, not withheld")

    -- WARRIOR / Rend: a hidden target-aura row (nil remaining) would re-cue the upkeep;
    -- the gather's unknown bit marks the tick instead of claiming the debuff is absent.
    out = FG.evaluate("WARRIOR", nil, { ["Rend"] = true, rend_remaining = 0, rage = 30 })
    eq(out.action, "rend", "gather H4: a raw 0 Rend window re-cues the upkeep (the defect)")
    eq(out.inputs_unknown, false, "gather H4: the raw-0 re-cue carries no unknown bit")
    out = FG.evaluate("WARRIOR", nil, { ["Rend"] = true, rage = 30, inputs_unknown = true })
    eq(out.inputs_unknown, true, "gather H4: a hidden Rend row makes the warrior tick unknown")

    -- DRUID / Rip + Rake: same shape on the cat finisher/upkeep rows.
    out = FG.evaluate("DRUID", "cat",
        { faerie_fire_active = true, combo_points = 5, ["Rip"] = true, energy = 40,
            rip_remaining = 0 })
    eq(out.action, "rip", "gather H4: a raw 0 Rip window re-cues the finisher (the defect)")
    eq(out.inputs_unknown, false, "gather H4: the raw-0 Rip cue carries no unknown bit")
    out = FG.evaluate("DRUID", "cat",
        { faerie_fire_active = true, combo_points = 5, ["Rip"] = true, energy = 40,
            inputs_unknown = true })
    eq(out.inputs_unknown, true, "gather H4: a hidden Rip row makes the druid tick unknown")
    out = FG.evaluate("DRUID", "cat",
        { faerie_fire_active = true, combo_points = 2, ["Rake"] = true, rake_active = false,
            energy = 40, inputs_unknown = true })
    eq(out.inputs_unknown, true, "gather H4: a hidden Rake row makes the druid tick unknown")

    -- SHAMAN / Flame Shock: the refresh rule reads a nil window as "down".
    out = FG.evaluate("SHAMAN", "enhancement",
        { ["Flame Shock"] = true, flameshock_remaining = 0 })
    eq(out.action, "flameshock", "gather H4: a raw 0 Flame Shock window re-cues (the defect)")
    eq(out.inputs_unknown, false, "gather H4: the raw-0 Flame Shock cue carries no unknown bit")
    out = FG.evaluate("SHAMAN", "enhancement",
        { ["Flame Shock"] = true, inputs_unknown = true })
    eq(out.inputs_unknown, true, "gather H4: a hidden Flame Shock row makes the shaman tick unknown")
end

-- 10. VERIFIED FOREVER SPELL IDS (Wowhead Forever DB): the full ladder every tracked
-- spell must carry. A bare name lookup is the primary path; these tables are the
-- fallback ladder is_known and the HUD/guide gates walk, so a wrong or missing id
-- silently hides a slot. Pinning the whole ladder makes any drift land here.
local VERIFIED_IDS = {
    -- Hunter
    SERPENT_STING = { id = 1978, ids = { 1978, 13549, 13550, 13551, 13552, 13553, 13554, 13555, 25295, 425728, 425729, 425730, 425732, 425733, 425734, 425735, 425736, 425737 } },
    RAPTOR_STRIKE = { id = 2973, ids = { 2973, 14260, 14261, 14262, 14263, 14264, 14265, 14266 } },
    STRIDER_KICK = { id = 1317257, ids = { 1317257 } },
    MONGOOSE_BITE = { id = 1495, ids = { 1495, 14269, 14270, 14271 } },
    COUNTERATTACK = { id = 19306, ids = { 19306, 20909, 20910 } },
    HUNTERS_MARK = { id = 1130, ids = { 1130, 14323, 14324, 14325 } },
    ARCANE_SHOT = { id = 3044, ids = { 3044, 14281, 14282, 14283, 14284, 14285, 14286, 14287 } },
    MULTI_SHOT = { id = 2643, ids = { 2643 } },
    WING_CLIP = { id = 2974, ids = { 2974, 14267, 14268 } },
    IMMOLATION_TRAP = { id = 13795, ids = { 13795, 14302, 14303, 14304, 14305 } },
    AIMED_SHOT = { id = 19434, ids = { 19434, 20900, 20901, 20902, 20903, 20904 } },
    RAPID_FIRE = { id = 3045, ids = { 3045 } },
    SNIPER_SHOT = { id = 1310687, ids = { 1310687, 1310786 } },
    SUMMON_HAWK_1 = { id = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 } },
    SUMMON_HAWK_2 = { id = 1293241, ids = { 1293241, 1293525, 1293526, 1293527 } },
    ASPECT_HAWK = { id = 13165, ids = { 13165, 14318, 14319, 14320, 14321, 14322, 25296 } },
    EXPLOSIVE_TRAP = { id = 13813, ids = { 13813, 14316, 14317 } },
    VOLLEY = { id = 1510, ids = { 1510, 14294, 14295 } },
    -- Warrior
    HEROIC_STRIKE = { id = 78, ids = { 78, 284, 285, 1608, 11564, 11565, 11566, 11567, 25286 } },
    REND = { id = 772, ids = { 772, 6546, 6547, 6548, 11572, 11573, 11574 } },
    OVERPOWER = { id = 7384, ids = { 7384, 7887, 11584, 11585 } },
    BLOODTHRILL = { id = 1289682, ids = { 1289681, 1289682 } },
    MORTAL_STRIKE = { id = 12294, ids = { 12294, 21551, 21552, 21553 } },
    BLOODTHIRST = { id = 23881, ids = { 23881, 23892, 23893, 23894 } },
    WHIRLWIND = { id = 1680, ids = { 1680 } },
    EXECUTE = { id = 5308, ids = { 5308, 20658, 20660, 20661, 20662 } },
    SLAM = { id = 1240193, ids = { 1240193, 1464, 8820, 11604, 11605 } },
    SUNDER_ARMOR = { id = 7386, ids = { 7386, 7405, 8380, 11596, 11597 } },
    THUNDER_CLAP = { id = 6343, ids = { 6343, 8198, 8204, 8205, 11580, 11581 } },
    DEMO_SHOUT = { id = 1160, ids = { 1160, 6190, 11554, 11555, 11556 } },
    REVENGE = { id = 6572, ids = { 6572, 6574, 7379, 11600, 11601, 25288 } },
    SHIELD_SLAM = { id = 23922, ids = { 23922, 23923, 23924, 23925 } },
    SHIELD_BLOCK = { id = 2565, ids = { 2565 } },
    SHIELD_WALL = { id = 871, ids = { 871 } },
    LAST_STAND = { id = 12975, ids = { 12975 } },
    HAMSTRING = { id = 1715, ids = { 1715, 7372, 7373 } },
    CLEAVE = { id = 845, ids = { 845, 7369, 11608, 11609, 20569 } },
    BATTLE_SHOUT = { id = 6673, ids = { 6673, 5242, 6192, 11549, 11550, 11551, 25289 } },
    RECKLESS_SWINGS = { id = 1329555, ids = { 1329555 } },
    SPEARING_STRIKE = { id = 1310222, ids = { 1310222 } },
    -- Paladin
    HOLY_STRIKE = { id = 679, ids = { 679, 678, 1866, 680, 2495, 5569, 10332, 10333 } },
    JUDGEMENT = { id = 20271, ids = { 20271 } },
    SEAL_RIGHTEOUSNESS = { id = 21084, ids = { 21084, 20154, 20287, 20288, 20289, 20290, 20291, 20292, 20293 } },
    SEAL_COMMAND = { id = 20375, ids = { 20375, 20915, 20918, 20919, 20920 } },
    SEAL_CRUSADER = { id = 21082, ids = { 21082, 20162, 20305, 20306, 20307, 20308 } },
    CONSECRATION = { id = 26573, ids = { 26573, 20116, 20922, 20923, 20924 } },
    EXORCISM = { id = 879, ids = { 879, 5614, 5615, 10312, 10313, 10314, 415068, 415069, 415070, 415071, 415072, 415073 } },
    HAMMER_OF_WRATH = { id = 24275, ids = { 24275, 24274, 24239 } },
    HOLY_SHOCK = { id = 20473, ids = { 20473, 20929, 20930, 25903 } },
    DIVINE_FAVOR = { id = 20216, ids = { 20216 } },
    HOLY_SHIELD = { id = 20925, ids = { 20925 } },
    RIGHTEOUS_FURY = { id = 25780, ids = { 25780, 407627 } },
    SEAL_FURY = { id = 20423, ids = { 1311649, 1311656, 20163, 20419, 20421, 20422, 20423 } },
    -- Rogue
    SINISTER_STRIKE = { id = 1752, ids = { 1752, 1757, 1758, 1759, 1760, 8621, 11293, 11294 } },
    EVISCERATE = { id = 2098, ids = { 2098, 6760, 6761, 6762, 8623, 8624, 11299, 11300, 31016 } },
    SLICE_AND_DICE = { id = 5171, ids = { 5171, 6774 } },
    RUPTURE = { id = 1943, ids = { 1943, 8639, 8640, 11273, 11274, 11275 } },
    MUTILATE = { id = 1241584, ids = { 399960, 399961, 1241582, 1241584, 1241585, 1241586, 1241588, 1241590 } },
    HEMORRHAGE = { id = 16511, ids = { 16511 } },
    BACKSTAB = { id = 53, ids = { 53, 2589, 2590, 2591, 8721, 11279, 11280, 11281, 25300 } },
    RIPOSTE = { id = 14251, ids = { 14251 } },
    ENVENOM = { id = 1310703, ids = { 1310703 } },
    VANISH = { id = 1857, ids = { 1856, 1857 } },
    EXPOSE_ARMOR = { id = 8647, ids = { 8647, 8649, 8650, 11197, 11198 } },
    DEATH_MARK = { id = 1325758, ids = { 1316709, 1325756, 1325757, 1325758 } },
    GARROTE = { id = 11290, ids = { 703, 8631, 8632, 8633, 11289, 11290 } },
    SHANK = { id = 1329549, ids = { 1329283, 1329549 } },
    -- Druid
    MAUL = { id = 6807, ids = { 6807, 6808, 6809, 8972, 9745, 9880, 9881 } },
    SWIPE = { id = 779, ids = { 779, 780, 769, 9754, 9908, 1264494, 1264497, 1264498, 1264501, 1264502 } },
    DEMO_ROAR = { id = 99, ids = { 99, 1735, 9490, 9747, 9898 } },
    ENRAGE = { id = 5229, ids = { 5229 } },
    FAERIE_FIRE_FERAL = { id = 16857, ids = { 16857, 17390, 17391, 17392, 784, 1070, 13424, 13752 } },
    CLAW = { id = 1082, ids = { 1082, 3029, 5201, 9849, 9850 } },
    SHRED = { id = 5221, ids = { 5221, 6800, 8992, 9829, 9830 } },
    RIP = { id = 1079, ids = { 1079, 9492, 9493, 9752, 9894, 9896 } },
    FEROCIOUS_BITE = { id = 22568, ids = { 1328618, 22568, 22827, 22828, 22829, 31018 } },
    LACERATE = { id = 1235827, ids = { 1328617, 1328616, 414644, 1235826, 1235827, 1299332 } },
    PRIMAL_BITE = { id = 1238070, ids = { 407995, 1238069, 1238070, 1238073 } },
    BARKSKIN = { id = 22812, ids = { 22812 } },
    FRENZIED_REGEN = { id = 22842, ids = { 22842 } },
    RAKE = { id = 1822, ids = { 1822, 1823, 1824, 9904 } },
    RAVAGE = { id = 6785, ids = { 6785, 6787, 9866, 9867 } },
    TIGERS_FURY = { id = 5217, ids = { 5217 } },
    SHIFTING_POWER = { id = 1322605, ids = { 1322605 } },
    MOONKIN_FORM = { id = 24858, ids = { 24858 } },
    MOONFIRE = { id = 8921, ids = { 8921, 8924, 8925, 8926, 8927, 8928, 8929, 9833, 9834, 9835 } },
    INSECT_SWARM = { id = 5570, ids = { 5570, 24974, 24975, 24976, 24977 } },
    STARFIRE = { id = 2912, ids = { 2912, 8949, 8950, 8951, 9875, 9876, 25298 } },
    WRATH = { id = 5176, ids = { 5176, 5177, 5178, 5179, 5180, 6780, 8905, 9912 } },
    HURRICANE = { id = 16914, ids = { 16914, 17401, 17402 } },
    INNERVATE = { id = 29166, ids = { 29166 } },
    -- Shaman
    FLAME_SHOCK = { id = 8050, ids = { 8050, 8052, 8053, 10447, 10448, 29228 } },
    WINDFURY_TOTEM = { id = 8512, ids = { 8512, 10613, 10614 } },
    MANA_SPRING_TOTEM = { id = 10497, ids = { 5675, 10495, 10496, 10497 } },
    STORMSTRIKE = { id = 17364, ids = { 17364 } },
    EARTH_SHOCK = { id = 8042, ids = { 8042, 8044, 8045, 8046, 10412, 10413, 10414 } },
    FIRE_NOVA = { id = 408345, ids = { 408341, 408342, 408343, 408344, 408345 } },
    LIGHTNING_BOLT = { id = 403, ids = { 403, 529, 548, 915, 943, 6041, 10391, 10392, 15207, 15208, 408439, 408440, 408441, 408442, 408443, 408472, 408473, 408474, 408475, 408477 } },
    LIGHTNING_SHIELD = { id = 324, ids = { 324, 325, 905, 945, 8134, 10431, 10432 } },
    WATER_SHIELD = { id = 408510, ids = { 408510 } },
    SEARING_TOTEM = { id = 3599, ids = { 3599, 6363, 6364, 6365, 10437, 10438 } },
    STRENGTH_OF_EARTH = { id = 8075, ids = { 8075, 8160, 8161, 10442, 25361 } },
    CHAIN_LIGHTNING = { id = 10605, ids = { 421, 930, 2860, 10605 } },
    ELEMENTAL_MASTERY = { id = 16166, ids = { 16166 } },
}

local function contains_id(sp, id)
    if not (type(sp) == "table" and type(sp.ids) == "table") then return false end
    for i = 1, #sp.ids do
        if sp.ids[i] == id then return true end
    end
    return false
end

local verified_keys = 0
for key, want in pairs(VERIFIED_IDS) do
    local sp = FG.SPELLS[key]
    check(type(sp) == "table", key .. " is declared in FG.SPELLS")
    if type(sp) == "table" then
        verified_keys = verified_keys + 1
        eq(sp.id, want.id, key .. " keeps the verified primary id")
        eq(type(sp.ids) == "table" and #sp.ids or 0, #want.ids,
            key .. " carries the verified number of rank ids")
        for i = 1, #want.ids do
            eq(sp.ids and sp.ids[i], want.ids[i],
                key .. " rank " .. i .. " is the verified id")
        end
    end
end
eq(verified_keys, 104, "the verified table pins every tracked spell")

-- The operator order (2026-11-05): the Feral Faerie Fire ladder carries ALL candidate
-- ids for now - the classic fallback (16857/17390-17392) plus the unverified Forever
-- candidates (784/1070/13424/13752), in that exact order. A silent drift in either
-- half lands here even if the VERIFIED_IDS mirror is edited to match.
do
    local ff = FG.SPELLS.FAERIE_FIRE_FERAL
    local want = { 16857, 17390, 17391, 17392, 784, 1070, 13424, 13752 }
    eq(ff.id, 16857, "feral faerie fire keeps the classic primary id")
    eq(#ff.ids, #want, "feral faerie fire carries the full operator union")
    for i = 1, #want do
        eq(ff.ids[i], want[i],
            "feral faerie fire id " .. i .. " is the operator union member")
    end
end

-- Every definition (declared or not in the verified table) must carry a ladder and a
-- primary id inside it; a spell added later without a pin fails here.
local declared_count = 0
for key in pairs(FG.SPELLS) do
    declared_count = declared_count + 1
    check(VERIFIED_IDS[key] ~= nil, key .. " is pinned by the verified ladder table")
end
eq(declared_count, 104, "FG.SPELLS still declares one-hundred-four tracked spells")

-- Structural invariants: non-empty ids, primary id inside ids, no repeated rank inside
-- one spell, and no id claimed by two different spell names. The documented alternates
-- (SoR 20154/21084, the 415xxx Exorcism, 425xxx Serpent Sting, 408xxx Lightning Bolt,
-- 1289681/1289682 Bloodthrill) all live under ONE name, so they never trip the rule.
do
    local owner = {}
    local cross_owner = nil
    for key, sp in pairs(FG.SPELLS) do
        check(type(sp.ids) == "table" and #sp.ids > 0, key .. " has a non-empty ids table")
        check(contains_id(sp, sp.id), key .. " keeps its primary id inside ids")
        local local_seen = {}
        for i = 1, #sp.ids do
            local id = sp.ids[i]
            check(local_seen[id] == nil, key .. " never lists id " .. tostring(id) .. " twice")
            local_seen[id] = true
            -- The two per-guardian hawk faces share one ladder by design (same
            -- spell, two Main HUD icons): identical id lists are one claim.
            local shared_hawk_ladder = (key == "SUMMON_HAWK_1" or key == "SUMMON_HAWK_2")
                and (owner[id] == "Summon Hawk 1" or owner[id] == "Summon Hawk 2")
            if owner[id] and owner[id] ~= sp.name and not shared_hawk_ladder then
                cross_owner = tostring(id) .. " (" .. owner[id] .. " / " .. sp.name .. ")"
            end
            owner[id] = sp.name
        end
    end
    check(cross_owner == nil, "no spell id is claimed by two names (" .. tostring(cross_owner) .. ")")
end

-- Proven-wrong ids from the older tables must stay out of the spell they were mis-filed
-- under (each one belongs to a different spell or to no Forever spell at all).
check(not contains_id(FG.SPELLS.SNIPER_SHOT, 14266),
    "Sniper Shot never claims Raptor Strike's 14266")
for i = 1, 3 do
    check(not contains_id(FG.SPELLS.DEMO_SHOUT, ({ 11549, 11550, 11551 })[i]),
        "Demoralizing Shout never claims Battle Shout's 11549/11550/11551")
end
check(not contains_id(FG.SPELLS.SEARING_TOTEM, 10587),
    "Searing Totem never claims the unrelated 10587")
check(not contains_id(FG.SPELLS.CLAW, 9823) and not contains_id(FG.SPELLS.CLAW, 9827),
    "Claw never claims Pounce's 9823/9827")
check(not contains_id(FG.SPELLS.SEAL_CRUSADER, 21183),
    "Seal of the Crusader never claims the Judgement debuff 21183")
check(not contains_id(FG.SPELLS.CONSECRATION, 20142),
    "Consecration never claims the retired 20142 (rank 2 is 20116)")
check(not contains_id(FG.SPELLS.BLOODTHRILL, 1282733),
    "Bloodthrill never claims the retired 1282733")
check(not contains_id(FG.SPELLS.TIGERS_FURY, 417045),
    "Tiger's Fury never claims the unverified 417045 variant")
check(not contains_id(FG.SPELLS.RAPTOR_STRIKE, 409433)
    and not contains_id(FG.SPELLS.RAPTOR_STRIKE, 415068),
    "Raptor Strike stays on the classic ladder (no 409xxx/415xxx family)")

-- The documented alternates stay present under their one spell name.
check(contains_id(FG.SPELLS.SEAL_RIGHTEOUSNESS, 20154)
    and contains_id(FG.SPELLS.SEAL_RIGHTEOUSNESS, 21084),
    "Seal of Righteousness keeps both verified bases (20154/21084)")
check(contains_id(FG.SPELLS.EXORCISM, 415068)
    and contains_id(FG.SPELLS.EXORCISM, 415073),
    "Exorcism keeps the verified 415xxx cast ladder")
check(contains_id(FG.SPELLS.SERPENT_STING, 425728)
    and contains_id(FG.SPELLS.SERPENT_STING, 425737),
    "Serpent Sting keeps the verified 425xxx cast ladder")
check(contains_id(FG.SPELLS.LIGHTNING_BOLT, 408439)
    and contains_id(FG.SPELLS.LIGHTNING_BOLT, 408477),
    "Lightning Bolt keeps the verified 408xxx cast ladder")
check(contains_id(FG.SPELLS.BLOODTHRILL, 1289681)
    and contains_id(FG.SPELLS.BLOODTHRILL, 1289682),
    "Bloodthrill keeps both verified ids (1289681/1289682)")
check(contains_id(FG.SPELLS.LACERATE, 1299332),
    "Lacerate keeps the alternate rank 4 (1299332)")

-- 11. FINAL FUNCTIONAL AUDIT (2026-11-05): proven Forever-only defects D1-D5, D7.
-- Each pin below fails on the pre-fix code (mutation-proofed on /tmp/opencode)
-- and passes after. Era/TBC/Titanforge behaviour is untouched (this module is
-- Forever-only). D6 (hunter cast-safety) is deferred - in-game timing needed.
-- D4 keeps the target_count arms with filed-skeleton comments (removal would
-- break the pinned evaluator contract below); D8 is comment-only.

-- D1: a level 1-3 paladin knows no Seal - hold, never prompt an unlearned one.
out = FG.evaluate("PALADIN", "general", {})
eq(out.action, nil, "D1: L1 general paladin with nothing known prompts no action")
eq(out.hold, true, "D1: L1 general paladin holds")
eq(out.hold_text, "WAIT", "D1: L1 general paladin hold text is WAIT")
out = FG.evaluate("PALADIN", "ret", {})
eq(out.action, nil, "D1: L1 ret paladin with nothing known prompts no action")
eq(out.hold, true, "D1: L1 ret paladin holds")
eq(out.hold_text, "WAIT", "D1: L1 ret paladin hold text is WAIT")
-- Level 4+ with Seal of Righteousness known still gets the seal upkeep.
out = FG.evaluate("PALADIN", "general", { ["Seal of Righteousness"] = true, seal_inactive = true })
eq(out.action, "sor", "D1: SoR known still prompts the seal upkeep")
out = FG.evaluate("PALADIN", "ret", { ["Seal of Righteousness"] = true, seal_active = false, judge_remaining = 4, holy_strike_remaining = 4 })
eq(out.action, "sor", "D1: ret with SoR known (no SoC) still prompts sor")

-- D2: a level 1 hunter knows nothing - hold instead of a blank guide.
out = FG.evaluate("HUNTER", "ranged", {})
eq(out.action, nil, "D2: L1 hunter with nothing known prompts no action")
eq(out.hold, true, "D2: L1 hunter holds")
eq(out.hold_text, "WAIT", "D2: L1 hunter hold text is WAIT")
eq(out.rotation_key, "ranged", "D2: L1 hunter still resolves the ranged rotation")

-- D3: caster druid is unmodeled - hold instead of returning an empty out.
out = FG.evaluate("DRUID", "caster", {})
eq(out.action, nil, "D3: caster druid prompts no action")
eq(out.hold, true, "D3: caster druid holds")
eq(out.hold_text, "WAIT", "D3: caster druid hold text is WAIT")

-- D4 (filed, kept): the target_count arms stay pinned for direct callers until
-- the enemy-count sensor lands; the gather never feeds target_count on Forever.
out = FG.evaluate("WARRIOR", "prot", { ["Thunder Clap"] = true, rage = 25, target_count = 2 })
eq(out.action, "thunder_clap", "D4: filed prot TC arm still fires for direct callers")
out = FG.evaluate("WARRIOR", "arms", { ["Cleave"] = true, rage = 45, target_count = 2 })
eq(out.action, "cleave", "D4: filed arms cleave arm still fires for direct callers")

-- D5: every guide slot whose spell has a cooldown input carries the swipe key;
-- slots without one (dots, seals, rage dumps, rogue energy) stay keyless.
-- Structural only: the frame paints the swipe, never asserted here.
local function d5_slot(class, key)
    local slots = FG.get_guide_slots(class)
    for i = 1, #slots do
        if slots[i].key == key then return slots[i] end
    end
    return nil
end
local d5_ms = d5_slot("WARRIOR", "ms")
check(d5_ms ~= nil, "D5: warrior ms slot exists")
eq(d5_ms.cooldown_key, "ms", "D5: warrior ms slot carries cooldown_key ms")
check(d5_ms.swipe_duration ~= nil, "D5: warrior ms slot carries a swipe fallback")
local d5_tc = d5_slot("WARRIOR", "thunder_clap")
eq(d5_tc.cooldown_key, "tc", "D5: thunder_clap slot names the tc input base")
local d5_judge = d5_slot("PALADIN", "judge")
eq(d5_judge.cooldown_key, "judge", "D5: paladin judge slot carries cooldown_key judge")
eq(d5_judge.swipe_duration, 8, "D5: judge swipe fallback is the class slot's own 8 s")
local d5_ss = d5_slot("SHAMAN", "stormstrike")
eq(d5_ss.cooldown_key, "stormstrike", "D5: shaman stormstrike slot carries its cooldown key")
eq(d5_ss.swipe_duration, 8, "D5: stormstrike swipe fallback is the Forever 8 s")
local d5_fs = d5_slot("SHAMAN", "flameshock")
eq(d5_fs.cooldown_key, "flameshock", "D5: flameshock slot follows the debuff-window input")
local d5_arc = d5_slot("HUNTER", "arcane")
eq(d5_arc.cooldown_key, "arcane", "D5: hunter arcane slot carries its structural key")
local d5_aimed = d5_slot("HUNTER", "aimed")
eq(d5_aimed.swipe_duration, 2.0, "D5: hunter aimed swipe fallback is the Forever 2.0 s cast")
local d5_fr = d5_slot("DRUID", "frenzied_regen")
eq(d5_fr.cooldown_key, "frenzied_regen", "D5: frenzied_regen slot carries its cooldown key")
eq(d5_fr.swipe_duration, 180, "D5: frenzied_regen swipe fallback is the class slot's own 180 s")
local d5_rogue_ss = d5_slot("ROGUE", "ss")
check(d5_rogue_ss ~= nil, "D5: rogue ss slot exists")
eq(d5_rogue_ss.cooldown_key, nil, "D5: rogue ss stays keyless (energy, no cooldown input)")
local d5_sor = d5_slot("PALADIN", "sor")
eq(d5_sor.cooldown_key, nil, "D5: seal slots stay keyless (no cooldown)")
local d5_serpent = d5_slot("HUNTER", "serpent")
eq(d5_serpent.cooldown_key, nil, "D5: serpent stays keyless (dot, no cooldown input)")

-- D7: the watershield alias reads the dedicated producer, not Lightningshield.
out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_due = true, flameshock_active = true, stormstrike_remaining = 5, shock_remaining = 5 })
eq(out.action, "watershield", "D7: watershield_due=true prompts Water Shield")
eq(out.spell_name, "Water Shield", "D7: Water Shield prompt carries the name")
out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_due = false, lightningshield_due = true, flameshock_active = true, stormstrike_remaining = 5, shock_remaining = 5 })
check(out.action ~= "watershield", "D7: watershield_due=false suppresses even when LS is due")
-- The alias bug this replaces: with LS unknown the old alias read nil and the
-- engine prompted Water Shield even while it was already up. The dedicated
-- producer suppresses on its own reading.
out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_due = false, flameshock_active = true, stormstrike_remaining = 5, shock_remaining = 5 })
check(out.action ~= "watershield", "D7: an active Water Shield suppresses its own prompt")

--=========================================================================================
-- SEC/H3 (2026-11-06 secret-core): restricted target identity + Hunter's Mark unknown
--=========================================================================================
do
    -- H3: a restricted (or unreadable) target aura list must not re-cue Hunter's Mark.
    -- scan_unit_aura returns nil for both "absent" and "could not read", so the specific
    -- C_Secrets probe decides: may-be-secret -> unknown (HOLD face, no cue); absent ->
    -- the historical cue.
    st.api = {
        get_time = function() return 100 end,
        scan_unit_aura = function() return nil, nil end,
        spell_aura_may_be_secret = function() return true end,
    }
    local mark_out = FG.evaluate("HUNTER", "ranged",
        { ["Hunter's Mark"] = true, mana_fraction = 1 })
    check(mark_out.action ~= "hunters_mark",
        "H3 restricted: an unreadable aura list never re-cues Hunter's Mark")
    eq(mark_out.inputs_unknown, true, "H3 restricted: the tick is flagged unknown (HOLD face)")

    st.api.spell_aura_may_be_secret = function() return false end
    mark_out = FG.evaluate("HUNTER", "ranged",
        { ["Hunter's Mark"] = true, mana_fraction = 1 })
    eq(mark_out.action, "hunters_mark", "H3 control: an absent aura list still cues Hunter's Mark")
    eq(mark_out.inputs_unknown, false, "H3 control: an absent aura list is a known tick")

    st.api.spell_aura_may_be_secret = nil
    mark_out = FG.evaluate("HUNTER", "ranged",
        { ["Hunter's Mark"] = true, mana_fraction = 1 })
    eq(mark_out.action, "hunters_mark",
        "H3 control: a classic client without the probe keeps the cue")

    -- The mark found -> no cue (unchanged).
    st.api.scan_unit_aura = function() return 5, nil end
    mark_out = FG.evaluate("HUNTER", "ranged",
        { ["Hunter's Mark"] = true, mana_fraction = 1 })
    check(mark_out.action ~= "hunters_mark", "H3 control: a found mark is never re-cued")
    st.api = nil
end

do
    -- SEC-3/M6: the Exorcism HUD glow compares UnitCreatureType. A restricted identity
    -- read is unknown: no undead/demon glow, no throw out of the HUD provider.
    env.UnitExists = function() return true end
    local calls = 0
    local secret_type = setmetatable({}, {
        __eq = function() error("restricted creature type compared") end,
    })
    st.api = {
        get_time = function() return 100 end,
        GetSpellCooldown = function() return 0, 0 end,
        UnitCreatureType = function(unit)
            calls = calls + 1
            return secret_type
        end,
    }
    local slot = { key = "exorcism", spell = 879, spell_name = "Exorcism" }
    local ok, state = pcall(FG.get_hud_state, "PALADIN", {}, slot, 100)
    check(ok, "SEC-3: a restricted creature type never throws out of the HUD provider ("
        .. tostring(state) .. ")")
    eq(calls, 1, "SEC-3: the Exorcism branch asks the guarded wrapper once")
    eq(state.glow, false, "SEC-3: a restricted creature type produces no undead/demon glow")

    st.api.UnitCreatureType = function() return nil end
    state = FG.get_hud_state("PALADIN", {}, slot, 100)
    eq(state.glow, false, "SEC-3: an unknown (nil) creature type produces no glow")

    st.api.UnitCreatureType = function() return "Undead" end
    state = FG.get_hud_state("PALADIN", {}, slot, 100)
    eq(state.glow, true, "SEC-3 control: a readable Undead still glows")
    st.api.UnitCreatureType = function() return "Humanoid" end
    state = FG.get_hud_state("PALADIN", {}, slot, 100)
    eq(state.glow, false, "SEC-3 control: a readable non-undead/demon does not glow")
    st.api = nil
    env.UnitExists = nil

    -- Forever GCD object channel: a ready slot with no numeric expiry still hands the
    -- opaque LGC handle to the HUD; the numeric path wins whenever an expiry exists.
    st.api = {
        get_time = function() return 100 end,
        GetSpellCooldown = function() return 0, 0 end,
    }
    local gcd_object = {}
    local gcd_self = { gcd = { gcd_object = gcd_object, gcd_on_gcd = true } }
    local gcd_slot = { key = "cs", spell = 35395, spell_name = "Crusader Strike" }
    local gcd_state = FG.get_hud_state("PALADIN", gcd_self, gcd_slot, 100)
    eq(gcd_state.cooldown_object, gcd_object,
        "Forever GCD: the ready slot carries the opaque LGC handle")
    eq(gcd_state.on_gcd, true, "Forever GCD: the plain on-GCD flag is exposed")
    eq(gcd_state.remaining, 0, "Forever GCD: no numeric duration is invented")
    gcd_self.gcd = { expires = 101, spell_length = 1.5 }
    gcd_state = FG.get_hud_state("PALADIN", gcd_self, gcd_slot, 100)
    eq(gcd_state.cooldown_object, nil,
        "Forever GCD: a readable numeric expiry keeps the numeric path")
    eq(gcd_state.remaining, 1, "Forever GCD: the numeric expiry is exact")
    st.api = nil

    -- Source-shape pin: no raw UnitCreatureType read in the provider.
    local fh = assert(io.open(ROOT .. "forever_guide.lua", "r"))
    local fsrc = fh:read("*a")
    fh:close()
    local fcode = {}
    for line in fsrc:gmatch("[^\r\n]+") do
        if not line:match("^%s*%-%-") then
            fcode[#fcode + 1] = line
        end
    end
    fsrc = table.concat(fcode, "\n")
    check(fsrc:find("api%.UnitCreatureType%(") ~= nil,
        "SEC-3: forever_guide.lua routes creature type through api.UnitCreatureType")
    check(fsrc:find("UnitCreatureType%(") ~= nil
        and fsrc:find("and UnitCreatureType", 1, true) == nil
        and fsrc:find("local ct = UnitCreatureType", 1, true) == nil,
        "SEC-3: forever_guide.lua has no raw UnitCreatureType read")
end

-- 13. Dec 2026 APL pins (wowsims/forever pinned 0bc8bf0, 2026-12-10)
-- Warrior fury Rend: rage <= 40 gate (Dec fury APL Rend strict sequence).
out = FG.evaluate("WARRIOR", "fury", { ["Rend"] = true, rend_upkeep_enabled = true, bt_remaining = 4, ww_remaining = 4, rage = 35 })
eq(out.action, "rend", "dec warrior fury: rend prompts at rage 35")
out = FG.evaluate("WARRIOR", "fury", { ["Rend"] = true, rend_upkeep_enabled = true, bt_remaining = 4, ww_remaining = 4, rage = 50 })
check(out.action ~= "rend", "dec warrior fury: rend withheld above rage 40")
-- Warrior Overpower: Dec APL removed the rage 73 cap - proc at rage 80 still cues.
out = FG.evaluate("WARRIOR", "arms", { ["Overpower"] = true, bloodthrill_active = true, rage = 80 })
eq(out.action, "op", "dec warrior arms: overpower has no rage cap")
-- Warrior Sunder suppressed while Expose Armor is on the target (Dec all specs).
out = FG.evaluate("WARRIOR", "arms", { ["Sunder Armor"] = true, sunder_stacks = 0, expose_armor_active = true, ms_remaining = 4, ww_remaining = 4, slam_remaining = 4, rend_active = true, rage = 20 })
check(out.action ~= "sunder", "dec warrior arms: sunder withheld while expose up")
out = FG.evaluate("WARRIOR", "arms", { ["Sunder Armor"] = true, sunder_stacks = 0, expose_armor_active = false, ms_remaining = 4, ww_remaining = 4, slam_remaining = 4, rend_active = true, rage = 20 })
eq(out.action, "sunder", "dec warrior arms: sunder cues when expose down")
-- Warrior Spearing Strike gated on the creature-type input.
out = FG.evaluate("WARRIOR", "arms", { ["Spearing Strike"] = true, spearing_suitable = true, rage = 20 })
eq(out.action, "spearing_strike", "dec warrior arms: spearing strike on suitable target")
out = FG.evaluate("WARRIOR", "arms", { ["Spearing Strike"] = true, spearing_suitable = false, ["Mortal Strike"] = true, rage = 35 })
eq(out.action, "ms", "dec warrior arms: no spearing on unsuitable target")
-- Paladin ret Exorcism: Dec gate is mana only (no Judge/HS-ready coupling).
out = FG.evaluate("PALADIN", "ret", { ["Exorcism"] = true, exo_remaining = 0, judge_remaining = 4, cons_remaining = 4, seal_active = true, mana_pct = 50 })
eq(out.action, "exorcism", "dec paladin ret: exorcism on mana alone")
-- Paladin MCP skeleton arms fire only on the explicit swap inputs.
out = FG.evaluate("PALADIN", "ret", { ["Seal of Fury"] = true, sof_known = true, mcp_swap_to_sof = true, judge_remaining = 4 })
eq(out.action, "sof", "dec paladin ret: MCP swap to Seal of Fury")
out = FG.evaluate("PALADIN", "ret", { ["Seal of Fury"] = true, sof_known = true, judge_remaining = 4 })
check(out.action ~= "sof", "dec paladin ret: no MCP arm without the swap input")
-- Hunter AoE arms (target_count skeletons, direct inputs).
out = FG.evaluate("HUNTER", "ranged", { ["Volley"] = true, target_count = 5, hunters_mark_active = true })
eq(out.action, "volley", "dec hunter: volley at five targets")
out = FG.evaluate("HUNTER", "ranged", { ["Multi-Shot"] = true, ["Serpent Sting"] = true, serpent_active = true, target_count = 2, hunters_mark_active = true })
eq(out.action, "multi", "dec hunter: multi-shot outranks serpent at two targets")
out = FG.evaluate("HUNTER", "ranged", { ["Explosive Trap"] = true, weave_band = "melee", target_count = 2 })
eq(out.action, "explosive_trap", "dec hunter weave: explosive trap at two melee targets")
-- Rogue Death Mark finisher at CP >= 4; Garrote upkeep; Shank fallback.
out = FG.evaluate("ROGUE", "mutilate", { ["Death Mark"] = true, combo_points = 5, energy_now = 80 })
eq(out.action, "death_mark", "dec rogue: death mark finisher at five CP")
out = FG.evaluate("ROGUE", "mutilate", { ["Garrote"] = true, garrote_dot_active = false, garrote_ready = true, combo_points = 0, energy_now = 60 })
eq(out.action, "garrote", "dec rogue: garrote upkeep when dot down")
out = FG.evaluate("ROGUE", "mutilate", { ["Garrote"] = true, garrote_ready = true, combo_points = 0, energy_now = 60 })
check(out.action ~= "garrote", "dec rogue: no garrote cue on unknown dot state")
out = FG.evaluate("ROGUE", "mutilate", { ["Mutilate"] = true, ["Shank"] = true, combo_points = 0, energy_now = 45 })
eq(out.action, "shank", "dec rogue: shank fallback when mutilate unaffordable")
-- Druid cat Shifting Power at energy <= 53 only.
out = FG.evaluate("DRUID", "cat", { ["Shifting Power"] = true, ff_debuff_remaining = 5, combo_points = 0, energy = 40 })
eq(out.action, "shifting_power", "dec druid cat: shifting power at low energy")
out = FG.evaluate("DRUID", "cat", { ["Shifting Power"] = true, ["Shred"] = true, ff_debuff_remaining = 5, combo_points = 0, energy = 60 })
check(out.action ~= "shifting_power", "dec druid cat: no shifting power above the ceiling")
-- Shaman Chain Lightning AoE arm (explicit debuff input, fail-closed).
out = FG.evaluate("SHAMAN", "enhancement", { ["Flame Shock"] = true, flameshock_active = true, stormstrike_remaining = 4, ["Chain Lightning"] = true, target_count = 3, stormstrike_debuff_active = true, mw_stacks = 0 })
eq(out.action, "chain_lightning", "dec shaman: chain lightning in AoE with SS debuff up")
out = FG.evaluate("SHAMAN", "enhancement", { ["Chain Lightning"] = true, ["Earth Shock"] = true, shock_remaining = 0, target_count = 3, stormstrike_debuff_active = false, mw_stacks = 0 })
check(out.action ~= "chain_lightning", "dec shaman: no chain lightning without the SS debuff")

-- Elemental Shaman (shaman/elemental/defaults.siml)
eq(FG.resolve_shaman_spec({ ["Elemental Mastery"] = true }), "elemental",
    "elemental shaman: Elemental Mastery resolves elemental spec")
out = FG.evaluate("SHAMAN", nil, {
    ["Elemental Mastery"] = true, elemental_mastery_remaining = 0,
    ["Flame Shock"] = true, flameshock_active = true,
    ["Chain Lightning"] = true, ["Lightning Bolt"] = true,
})
eq(out.rotation_key, "elemental", "elemental shaman: rotation_key is elemental")
eq(out.action, "elemental_mastery", "elemental shaman: Elemental Mastery fires when Flame Shock active")
out = FG.evaluate("SHAMAN", "elemental", {
    ["Elemental Mastery"] = true, elemental_mastery_remaining = 120,
    ["Chain Lightning"] = true, chain_lightning_remaining = 0,
    ["Flame Shock"] = true, flameshock_active = false,
    ["Lightning Bolt"] = true,
})
eq(out.action, "chain_lightning", "elemental shaman: Chain Lightning when ready and EM inactive")
out = FG.evaluate("SHAMAN", "elemental", {
    ["Chain Lightning"] = true, chain_lightning_remaining = 4,
    ["Flame Shock"] = true, flameshock_active = false, shock_remaining = 0,
    ["Lightning Bolt"] = true,
})
eq(out.action, "flameshock", "elemental shaman: Flame Shock when missing")
out = FG.evaluate("SHAMAN", "elemental", {
    ["Chain Lightning"] = true, chain_lightning_remaining = 4,
    ["Flame Shock"] = true, flameshock_active = true,
    ["Strength of Earth Totem"] = true, soe_active = true,
    ["Searing Totem"] = true, searing_active = true,
    ["Lightning Bolt"] = true,
})
eq(out.action, "weave", "elemental shaman: Lightning Bolt filler")

-- Balance Druid (druid/balance/defaults.siml)
eq(FG.resolve_druid_spec({ form_index = 5 }), "balance",
    "balance druid: form_index 5 resolves balance spec")
eq(FG.resolve_druid_spec({ ["Moonkin Form"] = true }), "balance",
    "balance druid: Moonkin Form resolves balance spec")
out = FG.evaluate("DRUID", "balance", {
    ["Innervate"] = true, innervate_remaining = 0, mana_fraction = 0.35,
    ["Wrath"] = true,
})
eq(out.action, "innervate", "balance druid: Innervate below 40% mana")
out = FG.evaluate("DRUID", "balance", {
    ["Hurricane"] = true, hurricane_remaining = 0, target_count = 5,
    ["Moonfire"] = true, ["Wrath"] = true,
})
eq(out.action, "hurricane", "balance druid: Hurricane at 5+ targets")
out = FG.evaluate("DRUID", "balance", {
    ["Moonfire"] = true, moonfire_active = false,
    ["Insect Swarm"] = true, insect_swarm_active = false,
    ["Wrath"] = true,
})
eq(out.action, "moonfire", "balance druid: Moonfire when missing")
out = FG.evaluate("DRUID", "balance", {
    ["Moonfire"] = true, moonfire_active = true,
    ["Insect Swarm"] = true, insect_swarm_active = true,
    ["Starfire"] = true, ["Wrath"] = true,
    eclipse_active = true,
})
eq(out.action, "starfire", "balance druid: Starfire during Eclipse")
out = FG.evaluate("DRUID", "balance", {
    ["Moonfire"] = true, moonfire_active = true,
    ["Insect Swarm"] = true, insect_swarm_active = true,
    ["Starfire"] = true, ["Wrath"] = true,
    eclipse_active = false,
})
eq(out.action, "wrath", "balance druid: Wrath filler outside Eclipse")

-- Never Match Spells by Name Alone & dynamic rank resolution
do
    local prev_api = st.api
    local prev_family = st.family
    local cd_queried = nil
    st.family = "FOREVER"
    st.api = {
        is_spell_known = function(tok)
            -- Simulate an unused SoD/NPC spell sharing the name "Sniper Shot"
            return tok == "Sniper Shot"
        end,
        GetSpellCooldown = function(tok)
            cd_queried = tok
            return 0, 0, 1, 1, false
        end,
        get_time = function() return 100 end,
    }
    local name_only = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true })
    check(name_only.action ~= "sniper",
        "id-only: Sniper Shot name-only match is rejected when verified IDs are unknown")

    st.api.is_spell_known = function(tok)
        return tok == 1310786 -- Sniper Shot rank 2
    end
    local cd_out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, use_sniper_shot = true })
    eq(cd_out.action, "sniper", "id-only: known rank 2 Sniper Shot 1310786 cues sniper")
    eq(cd_queried, 1310786, "id-only: GetSpellCooldown resolves learned rank 2 id 1310786")
    st.api = prev_api
    st.family = prev_family
end

--=========================================================================================
-- 14) Dec-2026 APL rebuild pins (rogue first: docs/apls_forever_2026-12-10 rogue
-- rows 1-29). Each pin is a boundary pair for one rebuilt gate/order leg.
--=========================================================================================
do
    -- EA maintain outranks Death Mark at CP5 (APL row 1 group); EA-prevent then
    -- suppresses the SnD finisher below CP5 (row 21 leg).
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, energy = 40, snd_remaining = 10,
        ["Expose Armor"] = true, use_ea = true, ea_remains = 10,
        ["Death Mark"] = true, death_mark_remaining = 0 })
    eq(out.action, "ea", "dec rogue: EA recast at CP5/rem16 order beats Death Mark")
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 4, energy = 40, snd_remaining = 0,
        ["Expose Armor"] = true, use_ea = true, ea_remains = 10, ["Slice and Dice"] = true })
    check(out.action ~= "snd", "dec rogue: EA-prevent suppresses SnD while EA is low")

    -- Garrote (row 3) outranks finishers; Vanish-for-Garrote (row 4) cues when
    -- Garrote itself is not ready but the energy it buys is covered.
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 4, energy = 50, snd_remaining = 10,
        ["Garrote"] = true, garrote_active = false, garrote_ready = true, garrote_energy_cost = 50,
        ["Death Mark"] = true, death_mark_remaining = 0 })
    eq(out.action, "garrote", "dec rogue: Garrote at CP<5 beats the Death Mark finisher")
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 2, energy = 55, snd_remaining = 10,
        ["Garrote"] = true, garrote_active = false, garrote_ready = false, garrote_energy_cost = 50,
        ["Vanish"] = true, vanish_ready = true })
    eq(out.action, "vanish", "dec rogue: Vanish cues when Garrote is down and energy covers it")

    -- Shank row 10: CP<=3 and energy<=80 band, before builders.
    out = FG.evaluate("ROGUE", "mutilate", { combo_points = 2, energy = 50, snd_remaining = 10,
        ["Shank"] = true, shank_remaining = 0, shank_cost = 40, ["Mutilate"] = true, mutilate_cost = 60 })
    eq(out.action, "shank", "dec rogue: Shank fires inside the CP<=3 / energy<=80 band")
    out = FG.evaluate("ROGUE", "mutilate", { combo_points = 2, energy = 90, snd_remaining = 10,
        ["Shank"] = true, shank_remaining = 0, shank_cost = 40, ["Mutilate"] = true, mutilate_cost = 60 })
    eq(out.action, "mutilate", "dec rogue: over the 80 energy cap Shank stays quiet, builder cues")

    -- Rupture TTD boundary (APL var: fight ending at TTD<=6s).
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, energy = 40, snd_remaining = 10, ttd = 6,
        ["Rupture"] = true, ["Eviscerate"] = true })
    eq(out.action, "eviscerate", "dec rogue: at TTD 6 Rupture is skipped for Eviscerate")
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, energy = 40, snd_remaining = 10, ttd = 7,
        ["Rupture"] = true, ["Eviscerate"] = true })
    eq(out.action, "rupture", "dec rogue: at TTD 7 Rupture cues")

    -- SnD row 21: rem<=0 only, fight-not-ending leg.
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 2, energy = 10, snd_remaining = 0, ttd = 6,
        ["Slice and Dice"] = true, ["Sinister Strike"] = true, ss_cost = 45 })
    check(out.action ~= "snd", "dec rogue: SnD stays quiet when the fight is ending (TTD 6)")

    -- Eviscerate CP3 leg needs Mutilate spec or fight end (row 23).
    out = FG.evaluate("ROGUE", "mutilate", { combo_points = 3, energy = 40, snd_remaining = 10, ttd = 30,
        ["Eviscerate"] = true, ["Mutilate"] = true, mutilate_cost = 60 })
    eq(out.action, "eviscerate", "dec rogue: CP3 Mutilate-spec cues Eviscerate")
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 3, energy = 45, snd_remaining = 10, ttd = 30,
        ["Eviscerate"] = true, ["Sinister Strike"] = true, ss_cost = 45 })
    eq(out.action, "ss", "dec rogue: CP3 non-Mutilate cues the builder, not Eviscerate")

    -- Builders gate CP<5 (APL rows 24-29): CP5 with no finisher known stays blank.
    out = FG.evaluate("ROGUE", "combat_ss", { combo_points = 5, energy = 45, snd_remaining = 10,
        ["Sinister Strike"] = true, ss_cost = 45 })
    eq(out.action, nil, "dec rogue: no builder cue at CP5 (APL silence, never overcap)")
end

--=========================================================================================
-- 15) Dec-2026 APL rebuild pins (paladin: retribution/default, holy_shock,
-- protection/default siml priority blocks)
--=========================================================================================
do
    -- Ret Judgement is gated on Seal of Fury inactive (APL $wf_guard leg): with
    -- SoF known and up, the cue falls through to Consecration, never Judgement.
    out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true, judge_remaining = 0,
        seal_fury_known = true, seal_inactive = false,
        ["Consecration"] = true, cons_remaining = 0 })
    eq(out.action, "consecration", "dec paladin: Judgement suppressed while Seal of Fury is up")
    out = FG.evaluate("PALADIN", "ret", { ["Judgement"] = true, judge_remaining = 0 })
    eq(out.action, "judge", "dec paladin: Judgement cues when SoF state is unknown")

    -- Ret HoW legs are instant-only: a known nonzero cast time kills the cue
    -- even at execute health; an unknown cast time keeps the hp<20 fallback.
    out = FG.evaluate("PALADIN", "ret", { ["Hammer of Wrath"] = true, how_remaining = 0,
        how_cast_seconds = 1.5, target_health_pct = 10, ["Consecration"] = true, cons_remaining = 0 })
    eq(out.action, "consecration", "dec paladin: HoW at a known cast time never cues on hp alone")
    out = FG.evaluate("PALADIN", "ret", { ["Hammer of Wrath"] = true, how_remaining = 0,
        target_health_pct = 10 })
    eq(out.action, "how", "dec paladin: HoW cues at execute health when cast time is unknown")

    -- Prot: no HoW row exists in the APL; Exorcism is unconditional (no mana gate).
    out = FG.evaluate("PALADIN", "prot", { has_rf = true, ["Judgement"] = true, judge_remaining = 5,
        ["Hammer of Wrath"] = true, how_remaining = 0, target_health_pct = 10,
        ["Exorcism"] = true, exo_remaining = 0, mana_pct = 0 })
    eq(out.action, "exorcism", "dec paladin: prot Exorcism cues unconditionally, HoW never does")

    -- Prot SoF gate: expiring (rem < auto-to-next) cues even while active.
    out = FG.evaluate("PALADIN", "prot", { has_rf = true, ["Judgement"] = true, judge_remaining = 5,
        seal_fury_known = true, seal_inactive = false, seal_expiring = true, ["Seal of Fury"] = true })
    eq(out.action, "sof", "dec paladin: prot Seal of Fury cues on the expiring leg")

    -- Shockadin HoW: instant leg cues at full health ( APL cast_time==0 row).
    out = FG.evaluate("PALADIN", "shockadin", { ["Hammer of Wrath"] = true, how_remaining = 0,
        how_cast_seconds = 0, target_health_pct = 50 })
    eq(out.action, "how", "dec paladin: shockadin HoW cues on the instant leg at full health")
end

--=========================================================================================
-- 16) Dec-2026 APL rebuild pins (druid: feralbear/feralcat adaptive + balance)
--=========================================================================================
do
    out = FG.evaluate("DRUID", "bear", { ["Barkskin"] = true, player_health_pct = 60 })
    eq(out.action, "barkskin", "dec druid: Barkskin cues at the 60% APL threshold")
    out = FG.evaluate("DRUID", "bear", { ["Barkskin"] = true, player_health_pct = 61 })
    check(out.action ~= "barkskin", "dec druid: Barkskin stays quiet at 61%")

    -- Cat: Bite/Rip eligibility outranks the Clearcasting Shred (Dec APL order).
    out = FG.evaluate("DRUID", "cat", { combo_points = 5, energy = 40, clearcasting_active = true,
        ["Rip"] = true, rip_active = false, ["Shred"] = true, ["Ferocious Bite"] = true })
    eq(out.action, "rip", "dec druid: Rip eligibility beats the Clearcasting Shred at CP5")
    out = FG.evaluate("DRUID", "cat", { combo_points = 5, energy = 40, clearcasting_active = true,
        ["Rip"] = true, rip_active = true, ["Shred"] = true, ["Ferocious Bite"] = true })
    eq(out.action, "ferocious_bite", "dec druid: Bite beats the Clearcasting Shred at CP5")
    out = FG.evaluate("DRUID", "cat", { combo_points = 4, energy = 40, clearcasting_active = true,
        ["Shred"] = true })
    eq(out.action, "shred", "dec druid: Clearcasting Shred cues below CP5")

    -- Rake TTD leg is >3s (Dec APL), not >=6s.
    out = FG.evaluate("DRUID", "cat", { combo_points = 1, energy = 40, ttd = 3,
        ["Rake"] = true, rake_active = false })
    check(out.action ~= "rake", "dec druid: Rake stays quiet at TTD 3")
    out = FG.evaluate("DRUID", "cat", { combo_points = 1, energy = 40, ttd = 4,
        ["Rake"] = true, rake_active = false })
    eq(out.action, "rake", "dec druid: Rake cues at TTD 4")

    -- Balance: Starfire cues only through the eclipse leg; Wrath is the default.
    out = FG.evaluate("DRUID", "balance", { ["Starfire"] = true, ["Wrath"] = true })
    eq(out.action, "wrath", "dec druid: non-eclipse Starfire fallback retired, Wrath cues")
end

--=========================================================================================
-- 17) Dec-2026 APL rebuild pins (shaman enhancement/elemental defaults.siml)
--=========================================================================================
do
    -- Totem upkeep leads the enh priority (APL rows: Water Shield, WF/SoE/MS <=2s).
    out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_active = false,
        ["Flame Shock"] = true, flameshock_active = false, shock_remaining = 0 })
    eq(out.action, "watershield", "dec shaman: Water Shield upkeep beats Flame Shock")
    out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_active = true,
        ["Windfury Totem"] = true, windfury_totem_remaining = 2,
        ["Flame Shock"] = true, flameshock_active = false, shock_remaining = 0 })
    eq(out.action, "windfury_totem", "dec shaman: Windfury Totem cues at the <=2s leg")
    out = FG.evaluate("SHAMAN", "enhancement", { ["Water Shield"] = true, watershield_active = true,
        ["Windfury Totem"] = true, windfury_totem_remaining = 3,
        ["Flame Shock"] = true, flameshock_active = false, shock_remaining = 0 })
    eq(out.action, "flameshock", "dec shaman: Windfury Totem stays quiet at 3s remaining")

    -- AoE order CL -> FN -> FS (APL AOE Rotation); CL needs the SS debuff input.
    out = FG.evaluate("SHAMAN", "enhancement", { target_count = 3, ["Chain Lightning"] = true,
        chain_lightning_remaining = 0, stormstrike_debuff_active = true,
        ["Fire Nova"] = true, firenova_remaining = 0 })
    eq(out.action, "chain_lightning", "dec shaman: Chain Lightning leads the AoE rotation")
    out = FG.evaluate("SHAMAN", "enhancement", { target_count = 3, ["Chain Lightning"] = true,
        chain_lightning_remaining = 0, ["Fire Nova"] = true, firenova_remaining = 0 })
    eq(out.action, "firenova", "dec shaman: Fire Nova cues when the CL debuff leg is unproven")
    -- v2.2.8 producer pin: an explicit false (readable scan, debuff down) also
    -- skips the CL leg - only == true fires it (the shaman gather producer is
    -- pinned in shaman_state.lua, "SS producer" block).
    out = FG.evaluate("SHAMAN", "enhancement", { target_count = 3, ["Chain Lightning"] = true,
        chain_lightning_remaining = 0, stormstrike_debuff_active = false,
        ["Fire Nova"] = true, firenova_remaining = 0 })
    eq(out.action, "firenova", "dec shaman: explicit stormstrike_debuff_active=false skips the CL leg")

    -- ST Fire Nova is unconditional (no mana/clearcast gate in the Dec APL).
    out = FG.evaluate("SHAMAN", "enhancement", { ["Flame Shock"] = true, flameshock_active = true,
        ["Stormstrike"] = true, stormstrike_remaining = 5, shock_remaining = 5,
        ["Fire Nova"] = true, firenova_remaining = 0, mana_fraction = 0.05 })
    eq(out.action, "firenova", "dec shaman: ST Fire Nova cues at 5% mana (gate retired)")

    -- Elemental: Recast Totems group leads; Searing is single-target only.
    out = FG.evaluate("SHAMAN", "elemental", { ["Strength of Earth Totem"] = true,
        strength_of_earth_remaining = 0, ["Elemental Mastery"] = true, elemental_mastery_remaining = 0,
        flameshock_active = true })
    eq(out.action, "strength_of_earth", "dec shaman: elemental totem recast beats Elemental Mastery")
    out = FG.evaluate("SHAMAN", "elemental", { target_count = 3, ["Searing Totem"] = true,
        searing_active = false, ["Lightning Bolt"] = true })
    check(out.action ~= "searing", "dec shaman: no Searing cue multi-target (magma leg skeleton)")
end

--=========================================================================================
-- 18) Dec-2026 APL rebuild pins (warrior arms/fury/prot + hunter default/melee)
--=========================================================================================
do
    -- Prot defensives: Last Stand (<=40) outranks Shield Wall (<=35) (APL rows 5/8).
    out = FG.evaluate("WARRIOR", "prot", { ["Last Stand"] = true, ["Shield Wall"] = true,
        player_health_pct = 35, rage = 10 })
    eq(out.action, "last_stand", "dec warrior: Last Stand outranks Shield Wall at 35%")
    -- Prot Heroic Strike floor is rage 20 (Dec APL row 34).
    out = FG.evaluate("WARRIOR", "prot", { ["Heroic Strike"] = true, rage = 25 })
    eq(out.action, "hs", "dec warrior: prot Heroic Strike cues at the rage-20 floor")

    -- Arms Whirlwind is weave-only (explicit targets>1; D4 skeleton pattern).
    out = FG.evaluate("WARRIOR", "arms", { ["Whirlwind"] = true, ["Slam"] = true, rage = 30 })
    eq(out.action, "slam", "dec warrior: arms Whirlwind withheld without a targets reading")
    out = FG.evaluate("WARRIOR", "arms", { ["Whirlwind"] = true, ["Slam"] = true, rage = 30, target_count = 2 })
    eq(out.action, "ww", "dec warrior: arms Whirlwind cues at explicit 2 targets")

    -- Arms Rend only at dotRem <= GCD (1.5s leg; unknown remaining passes).
    out = FG.evaluate("WARRIOR", "arms", { ["Rend"] = true, rend_active = false, rend_remaining = 10, rage = 20,
        ["Sunder Armor"] = true, sunder_stacks = 5 })
    check(out.action ~= "rend", "dec warrior: arms Rend withheld while 10s remain on the dot")
    out = FG.evaluate("WARRIOR", "arms", { ["Rend"] = true, rend_active = false, rend_remaining = 1.0, rage = 20 })
    eq(out.action, "rend", "dec warrior: arms Rend cues inside the GCD window")

    -- Early Sunder leads only on an explicit single-target reading (APL rows 6-7).
    out = FG.evaluate("WARRIOR", "arms", { ["Sunder Armor"] = true, sunder_stacks = 0,
        ["Mortal Strike"] = true, rage = 35, target_count = 1 })
    eq(out.action, "sunder", "dec warrior: explicit single-target Sunder outranks Mortal Strike")
    out = FG.evaluate("WARRIOR", "arms", { ["Sunder Armor"] = true, sunder_stacks = 0,
        ["Mortal Strike"] = true, rage = 35 })
    eq(out.action, "ms", "dec warrior: without a targets reading Mortal Strike leads")

    -- Hunter: Rapid Fire leads at range; Mark precedes melee casts; Explosive
    -- Trap precedes Raptor in the melee leg (Dec APL rows 1-4).
    out = FG.evaluate("HUNTER", "ranged", { ["Rapid Fire"] = true, ["Hunter's Mark"] = true,
        hunters_mark_active = false, unit_distance = 20 })
    eq(out.action, "rapid_fire", "dec hunter: Rapid Fire leads at range")
    out = FG.evaluate("HUNTER", "ranged", { ["Hunter's Mark"] = true, hunters_mark_active = false,
        ["Raptor Strike"] = true, unit_distance = 4 })
    eq(out.action, "hunters_mark", "dec hunter: Mark precedes melee casts in the weave leg")
    out = FG.evaluate("HUNTER", "ranged", { unit_distance = 4, target_count = 2,
        ["Explosive Trap"] = true, ["Raptor Strike"] = true })
    eq(out.action, "explosive_trap", "dec hunter: Explosive Trap leads the melee leg at 2 targets")

    -- Melee spec order is Immolation -> Mongoose -> Strider (melee APL rows).
    out = FG.evaluate("HUNTER", "melee", { ["Immolation Trap"] = true, ["Mongoose Bite"] = true,
        mongoose_bite_usable = true, ["Strider Kick"] = true })
    eq(out.action, "immolation_trap", "dec hunter: melee Immolation outranks Mongoose/Strider")

    -- Counterattack (2026-12-13, audit228_procs §4/§9.6): the producer's
    -- strict usable tri-state leads both melee legs (window-or-never, the
    -- Riposte precedent); unknown/nil/false never emits, and the ranged
    -- spec cues it only inside melee range.
    out = FG.evaluate("HUNTER", "melee", { counterattack_usable = true,
        ["Explosive Trap"] = true, target_count = 2, ["Raptor Strike"] = true,
        ["Immolation Trap"] = true, ["Mongoose Bite"] = true, mongoose_bite_usable = true,
        ["Strider Kick"] = true })
    eq(out.action, "counterattack", "counterattack hunter: usable pre-empts every melee cast (melee spec)")
    eq(out.spell_name, "Counterattack", "counterattack hunter: spell name is Counterattack (melee spec)")
    out = FG.evaluate("HUNTER", "ranged", { unit_distance = 4, counterattack_usable = true,
        ["Hunter's Mark"] = true, hunters_mark_active = false, ["Raptor Strike"] = true })
    eq(out.action, "counterattack", "counterattack hunter: usable in the weave pre-empts Mark + Raptor")
    out = FG.evaluate("HUNTER", "ranged", { weave_band = "melee", counterattack_usable = true,
        hunters_mark_active = true, ["Raptor Strike"] = true })
    eq(out.action, "counterattack", "counterattack hunter: weave_band melee also cues (no distance read)")
    out = FG.evaluate("HUNTER", "ranged", { unit_distance = 20, counterattack_usable = true,
        hunters_mark_active = true, ["Serpent Sting"] = true, serpent_active = false })
    eq(out.action, "serpent", "counterattack hunter: withheld out of melee in the ranged spec")
    out = FG.evaluate("HUNTER", "melee", { ["Raptor Strike"] = true })
    eq(out.action, "raptor_strike", "counterattack hunter: unknown (absent) never emits, rotation falls through")
    out = FG.evaluate("HUNTER", "melee", { counterattack_usable = false, ["Raptor Strike"] = true })
    eq(out.action, "raptor_strike", "counterattack hunter: usable=false never emits")

    -- Forever HUD glow key (audit §9.6, the :836 branch): ready + usable.
    do
        local ca_slot = { key = "counterattack", spell = 19306, spell_name = "Counterattack" }
        local ca_usable = true
        local ca_cd = { 0, 0 }
        st.api = {
            get_time = function() return 100 end,
            GetSpellCooldown = function() return ca_cd[1], ca_cd[2] end,
            IsSpellUsable = function() return ca_usable end,
        }
        local ca_state = FG.get_hud_state("HUNTER", {}, ca_slot, 100)
        eq(ca_state.glow, true, "counterattack glow: ready + usable glows")
        ca_usable = false
        ca_state = FG.get_hud_state("HUNTER", {}, ca_slot, 100)
        eq(ca_state.glow, false, "counterattack glow: not usable stays dark")
        ca_usable = true
        ca_cd = { 98, 6 }
        ca_state = FG.get_hud_state("HUNTER", {}, ca_slot, 100)
        eq(ca_state.glow, false, "counterattack glow: on cooldown stays dark")
        st.api = nil
    end

    -- Per-guardian Summon Hawk faces (2.3.3): the recorder's entries paint and the
    -- state is marked `recorder` so the HUD never runs the client secrecy probe on
    -- it (hud.lua), which in combat repainted the shared ability cooldown instead.
    do
        local hawk_entries = {}
        st.api = { get_time = function() return 100 end }
        st.class_tools_hud = {
            get_hawk_entries = function() return hawk_entries end,
        }
        local hawk1 = { key = "summon_hawk_1", spell = 1293241, spell_name = "Summon Hawk 1" }
        local hawk2 = { key = "summon_hawk_2", spell = 1293241, spell_name = "Summon Hawk 2" }
        hawk_entries = {}
        local empty1 = FG.get_hud_state("HUNTER", {}, hawk1, 100)
        eq(empty1.hidden, true, "hawk face: no active guardian hides slot 1")
        eq(empty1.restricted, nil, "hawk face: an empty recorder is never a restricted cooldown read")
        hawk_entries = {
            { start = 90, duration = 18, expires = 108, remaining = 8 },
        }
        local one1 = FG.get_hud_state("HUNTER", {}, hawk1, 100)
        eq(one1.remaining, 8, "hawk face: slot 1 reads the first guardian's remaining time")
        eq(one1.duration, 18, "hawk face: slot 1 carries the 18 s guardian duration")
        eq(one1.recorder, true, "hawk face: slot 1 is marked recorder (no client secrecy probe)")
        eq(one1.restricted, nil, "hawk face: slot 1 never reports restricted from the recorder")
        local one2 = FG.get_hud_state("HUNTER", {}, hawk2, 100)
        eq(one2.hidden, true, "hawk face: slot 2 hard-empties while only one guardian is up")
        hawk_entries = {
            { start = 90, duration = 18, expires = 108, remaining = 8 },
            { start = 95, duration = 18, expires = 113, remaining = 13 },
        }
        local two2 = FG.get_hud_state("HUNTER", {}, hawk2, 100)
        eq(two2.remaining, 13, "hawk face: slot 2 reads the second guardian's own timer")
        eq(two2.recorder, true, "hawk face: slot 2 is marked recorder too")
        st.class_tools_hud = nil
        st.api = nil
    end

    -- Serpent has no mana gate (Dec single-target row); Aimed is var-gated off.
    out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, ["Serpent Sting"] = true,
        serpent_active = false, mana_fraction = 0.05 })
    eq(out.action, "serpent", "dec hunter: Serpent cues at 5% mana (gate retired)")
    out = FG.evaluate("HUNTER", "ranged", { hunters_mark_active = true, serpent_active = true,
        ["Aimed Shot"] = true, arcane_remaining_cd = 4, multi_remaining_cd = 4 })
    check(out.action ~= "aimed", "dec hunter: Aimed stays quiet without the turret var")
end

--=========================================================================================
-- 17) Spec-resolved Forever HUD slots (v2.2.8): get_hud_slots(class, spec)
-- filters spell slots to the spec arm's emitted actions (FG.HUD_SPEC_ACTIONS);
-- nil/unknown/caster specs fall back to the full union (never empty), trinkets
-- always ride along. resolve_hud_spec runs the evaluators' own resolvers.
--=========================================================================================
do
    local function hud_key_set(class, spec)
        local set, n = {}, 0
        for _, slot in ipairs(FG.get_hud_slots(class, spec) or {}) do
            set[slot.key] = true
            n = n + 1
        end
        return set, n
    end
    local function inter(a, b)
        local both = {}
        for k in pairs(a) do if b[k] and k ~= "trinket1" and k ~= "trinket2" then both[#both + 1] = k end end
        table.sort(both)
        return both
    end
    -- Druid: cat/bear/balance are near-disjoint per the evaluator arms.
    local cat, ncat = hud_key_set("DRUID", "cat")
    local bear, nbear = hud_key_set("DRUID", "bear")
    local bal, nbal = hud_key_set("DRUID", "balance")
    eq(ncat, 10, "spec druid cat: 8 spells + 2 trinkets")
    eq(nbear, 8, "spec druid bear: 6 rotation spells + 2 trinkets (barkskin/frenzied_regen excluded)")
    eq(nbal, 7, "spec druid balance: 5 rotation spells + 2 trinkets (innervate excluded)")
    eq(table.concat(inter(cat, bal), ","), "", "spec druid: cat and balance spell sets are disjoint")
    eq(table.concat(inter(bear, bal), ","), "", "spec druid: bear and balance spell sets are disjoint")
    eq(table.concat(inter(bear, cat), ","), "faerie_fire", "spec druid: bear/cat share only Faerie Fire")
    check(cat.claw and cat.shred and cat.rip and not cat.lacerate and not cat.moonfire,
        "spec druid cat: builder/bleed keys in, bear/balance keys out")
    check(bear.lacerate and bear.primal_bite and not bear.shred and not bear.wrath,
        "spec druid bear: tank keys in, cat/balance keys out")
    check(bal.moonfire and bal.wrath and not bal.claw and not bal.maul,
        "spec druid balance: caster keys in, feral keys out")
    check(cat.trinket1 and cat.trinket2 and bear.trinket1 and bal.trinket2,
        "spec druid: trinkets ride along in every spec")
    -- Fallbacks: caster (hold-only arm), unknown spec, nil spec -> full union.
    local union, nunion = hud_key_set("DRUID")
    eq(nunion, 20, "spec druid: nil spec is the 18-spell rotation union + trinkets")
    check(union.maul and union.moonfire and union.claw, "spec druid: nil-spec union spans bear, balance and cat keys")
    local caster, ncaster = hud_key_set("DRUID", "caster")
    eq(ncaster, nunion, "spec druid: caster spec falls back to the union (never empty)")
    check(caster.maul and caster.moonfire, "spec druid: union fallback keeps bear and balance keys")
    local bogus, nbogus = hud_key_set("DRUID", "bogus_spec")
    eq(nbogus, nunion, "spec druid: unknown spec falls back to the union")
    check(bogus.maul and bogus.moonfire, "spec druid: unknown-spec fallback keeps bear and balance keys")

    -- Warrior arms are spec-distinct where the evaluators are.
    local prot = hud_key_set("WARRIOR", "prot")
    local arms = hud_key_set("WARRIOR", "arms")
    local fury = hud_key_set("WARRIOR", "fury")
    check(prot.shield_slam and prot.revenge and prot.shield_block and not prot.spearing_strike and not prot.slam,
        "spec warrior prot: tank keys in, arms keys out")
    check(arms.spearing_strike and arms.slam and arms.ms and not arms.shield_slam and not arms.bt,
        "spec warrior arms: arms keys in, prot/fury keys out")
    check(fury.bt and fury.ww and not fury.slam and not fury.ms,
        "spec warrior fury: fury keys in, arms-only slam/ms out")

    -- Paladin / hunter / shaman spot membership.
    local pret = hud_key_set("PALADIN", "ret")
    local pprot = hud_key_set("PALADIN", "prot")
    local pshock = hud_key_set("PALADIN", "shockadin")
    check(pret.how and not pret.holy_shield and not pret.rf, "spec paladin ret: how in, prot keys out")
    check(pprot.holy_shield and not pprot.rf and not pprot.how,
        "spec paladin prot: holy shield in; rf is rotation-excluded (Utility/aura surface)")
    check(not pshock.divine_favor and pshock.holy_shock,
        "spec paladin shockadin: divine_favor rotation-excluded, holy shock in")
    local hmelee = hud_key_set("HUNTER", "melee")
    local hranged = hud_key_set("HUNTER", "ranged")
    check(hmelee.wing_clip and hmelee.counterattack and not hmelee.arcane and not hmelee.volley, "spec hunter melee: counterattack in, no ranged-only keys")
    check(hranged.arcane and not hranged.rapid_fire and hranged.volley and hranged.counterattack,
        "spec hunter ranged: shot keys + counterattack in; rapid_fire is Utility-only (rotation-only Main HUD)")
    local selem = hud_key_set("SHAMAN", "elemental")
    local senh = hud_key_set("SHAMAN", "enhancement")
    local sgen = hud_key_set("SHAMAN", "general")
    check(sgen.stormstrike and not sgen.watershield and not sgen.elemental_mastery,
        "spec shaman general: enhancement fallthrough membership (shields/totems excluded from Main HUD)")
    check(selem.chain_lightning and selem.flameshock and not selem.stormstrike and not selem.searing,
        "spec shaman elemental: rotation keys in; Elemental Mastery/totems excluded")
    check(senh.stormstrike and not senh.elemental_mastery and not senh.searing,
        "spec shaman enhancement: Stormstrike in; cooldowns/totems excluded")
    local _, nsenh = hud_key_set("SHAMAN", "enhancement")
    local _, nsgen = hud_key_set("SHAMAN", "general")
    eq(nsgen, nsenh, "spec shaman: general is the enhancement fallthrough arm")

    -- Rogue: shared rows + per-spec builder; envenom is in NO spec (the slot
    -- stays in the union for `full`, but no arm emits it).
    for _, spec in ipairs({ "combat_ss", "combat_bs", "sub_bs", "mutilate", "hemo" }) do
        local rs = hud_key_set("ROGUE", spec)
        check(rs.garrote and rs.death_mark and rs.eviscerate, "spec rogue " .. spec .. ": shared rows in")
        check(not rs.envenom, "spec rogue " .. spec .. ": envenom never emitted")
    end
    check(hud_key_set("ROGUE", "combat_ss").ss, "spec rogue combat_ss: Sinister Strike builder")
    check(hud_key_set("ROGUE", "combat_bs").backstab, "spec rogue combat_bs: Backstab builder")
    check(hud_key_set("ROGUE", "mutilate").mutilate, "spec rogue mutilate: Mutilate builder")
    check(hud_key_set("ROGUE", "hemo").hemo, "spec rogue hemo: Hemorrhage builder")
    check(hud_key_set("ROGUE").envenom, "spec rogue: envenom slot still exists in the union (full template)")

    -- resolve_hud_spec: the evaluators' own resolvers over creation inputs.
    eq(FG.resolve_hud_spec("DRUID", { form_index = 3 }), "cat", "resolve_hud_spec druid cat form")
    eq(FG.resolve_hud_spec("DRUID", { form_index = 1 }), "bear", "resolve_hud_spec druid bear form")
    eq(FG.resolve_hud_spec("DRUID", { ["Moonkin Form"] = true }), "balance", "resolve_hud_spec druid moonkin known")
    eq(FG.resolve_hud_spec("DRUID", {}), "caster", "resolve_hud_spec druid unresolvable is caster (union fallback)")
    eq(FG.resolve_hud_spec("ROGUE", { ["Mutilate"] = true }), "mutilate", "resolve_hud_spec rogue mutilate known")
    eq(FG.resolve_hud_spec("WARRIOR", { is_shield_equipped = true }), "prot", "resolve_hud_spec warrior shield")
    eq(FG.resolve_hud_spec("PALADIN", { ["Holy Shield"] = true }), "prot", "resolve_hud_spec paladin holy shield known")
    eq(FG.resolve_hud_spec("HUNTER", { ["Strider Kick"] = true }), "melee", "resolve_hud_spec hunter strider known")
    eq(FG.resolve_hud_spec("SHAMAN", { ["Stormstrike"] = true }), "enhancement", "resolve_hud_spec shaman stormstrike known")
    eq(FG.resolve_hud_spec("MAGE", {}), nil, "resolve_hud_spec: class with no resolver is nil")
    -- End to end: resolved spec -> slots, for a cat druid.
    local _, ncat2 = hud_key_set("DRUID", FG.resolve_hud_spec("DRUID", { form_index = 3 }))
    eq(ncat2, 10, "spec end-to-end: a cat-form druid resolves to the 10-slot cat row")
end

if failures == 0 then
    print(string.format("PASS  forever_guide_state.lua (%d checks)", checks))
else
    print(string.format("FAIL  forever_guide_state.lua (%d failures / %d checks)", failures, checks))
    os.exit(1)
end
