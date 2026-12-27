--=========================================================================================
-- Cross-client compatibility layer.
--
-- SwedgeTimer ships one build for every WoW client family (Classic Era, TBC, Wrath,
-- Cata, Mists, Retail, WoW Forever, plus legacy/private clients). This is the single
-- place where client API differences are handled.
--
-- Sets:
--   st.family           : "ERA" | "TBC" | "WRATH" | "CATA" | "MISTS" | "RETAIL"
--                         | "FOREVER" | "UNKNOWN"
--   st.interface_number : the running client's TOC interface version, when knowable
--   st.is_retail        : true on the Retail (mainline) client
--   st.is_mainline      : true on Mainline-code clients (Retail, WoW Forever): their
--                         classic combat log is gone, so the swing engine cannot run
--   st.gcd_probe_spell_id : spell id whose cooldown reading mirrors the global cooldown
--   st.lust_spell_ids   : confirmed Bloodlust (2825) / Heroism (32182) spell ids
--   st.lust_supported   : true where Bloodlust/Heroism can exist (TBC+; Era: false)
--   st.cleu_supported   : true where the classic combat log exists (classic-line;
--                         Retail/Forever: false, so CLEU-driven chains stay inert)
--   st.api.*            : normalized wrappers for APIs that differ across clients
--
-- On clients where the original global function still exists, each wrapper preserves the
-- global's exact return values, so Titanforge 3.80.2 (the regression baseline) behaves
-- exactly as before. A few wrappers add a secret-value guard on top (see below): where
-- the value is not secret that guard is an exact no-op, and where a restricted read
-- hands back an opaque value it degrades to the documented "unknown" shape instead of
-- raising a Lua error.
-- Retail-only replacements (C_Spell, C_UnitAuras, C_SpecializationInfo) are used only
-- where the globals are gone.
--
-- Rule for the rest of the addon: never call a cross-client API directly - go through
-- st.api. Per-family data (spell IDs, form indices, talent checks) lives with the
-- class modules in classes/.
--=========================================================================================

local addon_name, st = ... ---@type string, STNamespace
st.addon_name = st.addon_name or addon_name

---@alias STFamily "ERA"|"TBC"|"WRATH"|"CATA"|"MISTS"|"RETAIL"|"FOREVER"|"UNKNOWN"
---@alias STInspectable secret<number>|secret<string>|secret<boolean>|number|string|boolean|table|nil

---@class STCSpellBookApi
---@field IsSpellKnown? fun(spell_id: number|string): boolean?
---@field IsSpellKnownOrInSpellBook? fun(spell_id: number|string): boolean?

---@class STCSecretsApi
---@field ShouldSpellCooldownBeSecret? fun(spell: number|string): boolean
---@field ShouldUnitAuraIndexBeSecret? fun(unit: string, index: number, filter: string?): boolean
---@field ShouldAurasBeSecret? fun(): boolean
---@field ShouldSpellAuraBeSecret? fun(spell_id: number): boolean
---@field ShouldUnitPowerBeSecret? fun(unit: string, power_type: number): boolean
---@field ShouldUnitHealthMaxBeSecret? fun(unit: string): boolean

---@class STCDurationUtilApi
---@field CreateDurationTextBinding? fun(): DurationTextBinding?

---@class STCStringUtilApi
---@field CreateSecondsFormatter? fun(): SecondsFormatter?
---@field CreateNumericRuleFormatter? fun(): NumericRuleFormatter?

---@class STCCurveUtilApi
---@field CreateColorCurve? fun(): ColorCurve?

---@class STCSpellApi
---@field IsSpellUsable? fun(spell: number|string): boolean?, boolean?
---@field GetSpellPowerCost? fun(spell: number|string): table[]
---@field GetSpellInfo? fun(spell: number|string): table?
---@field EnableSpellRangeCheck? fun(spell_identifier: number|string, enable: boolean): nil

---@class STCItemApi
---@field GetItemInfo? fun(item: number|string): string?, string?, number?, number?, number?, string?, string?
---@field GetItemCount? fun(item: number|string): number?
---@field GetItemCooldown? fun(item: number|string): number?, number?, number?
---@field GetItemIconByID? fun(item_id: number): string?
---@field GetItemInventoryTypeByID? fun(item_id: number): number?
---@field GetWeaponEnchantInfo? fun(slot_index: number): table?

---@class STCContainerApi
---@field GetItemCooldown? fun(item: number|string): number?, number?, number?

---@class STCPetInfoApi
---@field GetPetHappiness? fun(): number?, number?, number?

---@class STCSwingTimerApi
---@field IsTargetWithinSwingRange? fun(swing_type: number): boolean?
---@field EnableRangeCheck? fun(swing_type: number, enable: boolean): nil

---@class ColorCurve
---@field AddPoint fun(self: ColorCurve, x: number, color: table)

---@class DurationTextBinding
---@field SetFontString fun(self: DurationTextBinding, font_string: FontString)
---@field SetFormatter fun(self: DurationTextBinding, formatter: table)
---@field SetUpdateInterval fun(self: DurationTextBinding, interval: number)
---@field SetZeroDurationText fun(self: DurationTextBinding, text: string)
---@field SetExpiredText fun(self: DurationTextBinding, text: string)
---@field SetTextColorCurve fun(self: DurationTextBinding, curve: ColorCurve, property: number?)
---@field SetDuration fun(self: DurationTextBinding, object: LuaDurationObject)
---@field SetEnabled fun(self: DurationTextBinding, enabled: boolean)


---@class STNamespace
---@field addon_name string
---@field family STFamily
---@field interface_number number?
---@field is_retail boolean
---@field is_mainline boolean
---@field gcd_probe_spell_id number
---@field lust_spell_ids number[]
---@field lust_supported boolean
---@field post_lust_debuff_ids number[]
---@field cleu_supported boolean
---@field api STApi
---@field utils table
---@field guard table
---@field practice table
---@field practice_stats table
---@field practice_progress table
---@field practice_ui table
---@field practice_progress_ui table
---@field whats_new table
---@field twist table
---@field weave table
---@field nextaction table
---@field rogue_guide table
---@field druid_guide table
---@field warrior_guide table
---@field shaman_guide table
---@field hunter_guide table
---@field forever_guide table
---@field hunter_window table
---@field design table
---@field designmode table
---@field diag table
---@field dashboard table
---@field hud table
---@field hud_shared table
---@field utility_hud table
---@field class_tools_hud table
---@field aura_icons table
---@field cast_bar table
---@field power_bar table
---@field alert_group table
---@field stance_icon table
---@field weave_range table
---@field hunter_ui table
---@field nextaction_ui table
---@field rotation_text table
---@field enemy_swing table
---@field ldb table
---@field widgets table
---@field swing_source table
---@field class_loaders table<string, fun()>
---@field HUNTER table
---@field ROGUE table
---@field SHAMAN table
---@field druid_energy table
---@field debug boolean
---@field debug_counter number
---@field player_class string?
---@field power_bar_preview boolean?

--------------------------------------------------------------------------------
-- Client family detection
--------------------------------------------------------------------------------

local family = "UNKNOWN"
local interface_number

-- WoW Forever ("Camelot") reports WOW_PROJECT_CAMELOT; fall back to its numeric value
-- so the comparison still works on clients where the global does not exist.
local WOW_PROJECT_FOREVER = WOW_PROJECT_CAMELOT or 18

do
	-- Preferred: the WOW_PROJECT_ID constants, present on every official client.
	local project_id = WOW_PROJECT_ID
	if project_id ~= nil then
		if project_id == WOW_PROJECT_CLASSIC then
			family = "ERA"
		elseif project_id == WOW_PROJECT_BURNING_CRUSADE_CLASSIC then
			family = "TBC"
		elseif project_id == WOW_PROJECT_WRATH_CLASSIC then
			family = "WRATH"
		elseif project_id == WOW_PROJECT_CATACLYSM_CLASSIC then
			family = "CATA"
		elseif project_id == WOW_PROJECT_MISTS_CLASSIC then
			family = "MISTS"
		elseif project_id == WOW_PROJECT_MAINLINE then
			family = "RETAIL"
		elseif project_id == WOW_PROJECT_FOREVER then
			family = "FOREVER"
		end
	end

	-- Fallback: the TOC interface version. Legacy/private clients have no project id.
	local get_build_info = GetBuildInfo
	if get_build_info then
		local _, _, _, toc = get_build_info()
		interface_number = tonumber(toc)
	end

	if family == "UNKNOWN" and interface_number then
		local major = math.floor(interface_number / 10000)
		if major == 1 and interface_number >= 16000 then
			-- WoW Forever shares Classic Era's major version (1.60.x -> 16000+)
			-- but runs Mainline client code: never bucket it as Era.
			family = "FOREVER"
		elseif major == 1 then
			family = "ERA"
		elseif major == 2 then
			family = "TBC"
		elseif major == 3 then
			family = "WRATH"
		elseif major == 4 then
			family = "CATA"
		elseif major == 5 then
			family = "MISTS"
		elseif major >= 10 then
			family = "RETAIL"
		end
	end

	-- WoW Forever / Camelot probe: C_SwingTimer alone is NOT sufficient evidence -
	-- it must be corroborated by the Camelot project id or an interface in the
	-- 1.60.x bucket (16000 <= interface < 20000, the same major==1 bucket as the
	-- fallback above). The upper bound excludes real Retail interfaces
	-- (>= 100000, e.g. 120107), which a bare >= 16000 would wrongly match.
	-- (bench/audit228_retail_swing_2026-12-13.md §4: shipped Retail has no
	-- C_SwingTimer system, but a bare-presence probe would let a future Retail
	-- namespace override an explicit project-id verdict). Genuine Forever
	-- clients already resolve FOREVER via project 18 / interface 16001 above.
	if rawget(_G, "C_SwingTimer") ~= nil and (project_id == (WOW_PROJECT_CAMELOT or 18) or (interface_number ~= nil and interface_number >= 16000 and interface_number < 20000)) then
		family = "FOREVER"
	elseif (family == "RETAIL" or family == "UNKNOWN") then
		local camelot_id = WOW_PROJECT_CAMELOT or 18
		if project_id ~= nil and project_id == camelot_id then
			family = "FOREVER"
		end
	end
end

st.family = family
st.interface_number = interface_number
st.is_retail = (family == "RETAIL")
-- Retail and WoW Forever run Mainline client code; the classic combat log is gone
-- there, so the swing engine (LibClassicSwingTimerAPI) cannot work on them.
st.is_mainline = (family == "RETAIL" or family == "FOREVER")

-- GCD probe spell: a spell that has no cooldown of its own, so its cooldown reading
-- mirrors the global cooldown. 29515 ("TEST Scorch") is a vanilla-era test spell
-- present on every classic client; 61304 ("Global Cooldown") is Blizzard's dummy
-- for the same purpose on Mainline clients.
st.gcd_probe_spell_id = 29515
if st.is_mainline then
	st.gcd_probe_spell_id = 61304
end

--------------------------------------------------------------------------------
-- Bloodlust / Heroism (the lust window)
--------------------------------------------------------------------------------
-- Bloodlust (Horde) 2825 and its Alliance twin Heroism 32182 are a first-class
-- haste-window input for the swing tracking (hunter H2, paladin P3). Both ids
-- are CONFIRMED (bench/verify_bank.md §2: Wowhead TBC pages, 40s duration). The
-- spells only exist from TBC onward, so a lust helper must never arm on Classic
-- Era: consumers gate on st.lust_supported, which is derived from st.family
-- (never a version string) and stays false on Era and on the UNKNOWN fallback
-- family - only the confirmed families TBC/WRATH/CATA/MISTS/RETAIL/FOREVER arm.
st.lust_spell_ids = { 2825, 32182 }

st.lust_supported = (family ~= "ERA" and family ~= "UNKNOWN")

-- Post-lust debuff ids, registered for reference only. UNCONFIRMED:
-- bench/verify_bank.md §2 found no primary source for Exhaustion/Sated
-- 57723/57724 (secondary WeakAura mentions only), and the 57723-vs-57724 name
-- mapping is unconfirmed as well. IN-CLIENT CHECK: read the debuff id off the
-- player right after a Bloodlust lands before any caller depends on it. Nothing
-- may hard-depend on these values: matching them must stay on nil-safe paths
-- that degrade to "no debuff" instead of erroring.
st.post_lust_debuff_ids = { 57723, 57724 }

--------------------------------------------------------------------------------
-- Normalized API surface
--------------------------------------------------------------------------------

---@class STApi
local api = {}
st.api = api

-- Secret values (Mainline-code clients) ---------------------------------------------------
-- Under the Mainline secret-value regime, restricted reads (cooldowns, power, health,
-- auras, combat stats, casts) can return opaque "secret" values: type() still reports the
-- underlying type, so a type() or "== nil" guard cannot see them, while arithmetic,
-- comparison and table indexing with one raises a Lua error. The probe itself is
-- documented on every shipped branch, but only the Mainline-code clients declare any
-- SecretWhen* predicate (the classic branches declare access preconditions only), so no
-- value is ever secret there and every guard below is an exact no-op.

local is_secret = issecretvalue or function()
	return false
end

-- Additive observability (SEC-12, 2026-11-07): callers that receive a third-party state
-- table (the HUD provider contract) can verify a numeric field before doing arithmetic
-- on it. It is never used to branch on a secret VALUE - only to choose the documented
-- unknown face. Exact no-op on the classic clients (issecretvalue is absent there and
-- no value is ever secret).
---@secret-guard value is-secret
---@param value STInspectable
---@return boolean
function api.is_secret(value)
	-- Throw-aware (2026-12-12): issecretvalue itself is SecretArguments=
	-- AllowedWhenUntainted on Forever (FrameScriptDocumentation), so under a
	-- restricted-taint caller the probe can RAISE instead of answering. A refused
	-- probe means "may not know" = treat as secret (fail-closed), never the weak
	-- `ok and answer` form that would read a refusal as accessible.
	local ok, answer = pcall(is_secret, value)
	return (not ok) or answer == true
end

-- CVar setter ------------------------------------------------------------------------------
-- The legacy global SetCVar is absent on every indexed modern flavour; the documented
-- form is C_CVar.SetCVar(name, value?) -> success. Resolve C_CVar first, then the legacy
-- global. pcall-wrapped: a refused/absent setter answers false, never raises. Legacy
-- global returns nothing, so success ~= false is the success test.
local set_cvar_probe
do
	---@type table
	local c_cvar = rawget(_G, "C_CVar")
	if type(c_cvar) == "table" and type(c_cvar.SetCVar) == "function" then
		---@type fun(name: string, value: string|number|boolean?): boolean?
		set_cvar_probe = c_cvar.SetCVar
	end
	---@type fun(name: string, value: string|number|boolean?): boolean?
	set_cvar_probe = set_cvar_probe or rawget(_G, "SetCVar")
end

---@param name string
---@param value string|number|boolean|nil
function api.SetCVar(name, value)
	if type(set_cvar_probe) ~= "function" then
		return false
	end
	local ok, success = pcall(set_cvar_probe, name, value)
	if not ok then
		return false
	end
	return success ~= false
end

-- Spell info -----------------------------------------------------------------------------
-- Classic shape: name, rank, icon, castTime, minRange, maxRange, spellID
-- Retail shape:  C_Spell.GetSpellInfo returns a SpellInfo table.

local raw_get_spell_info
if GetSpellInfo then
	raw_get_spell_info = GetSpellInfo
	api.GetSpellInfo = GetSpellInfo
elseif C_Spell and C_Spell.GetSpellInfo then
	---@param spell number|string
	raw_get_spell_info = function(spell)
		local info = C_Spell.GetSpellInfo(spell)
		if not info then
			return nil
		end
		-- Retail has no "rank"; the remaining units match the classic returns.
		return info.name, nil, info.originalIconID, info.castTime, info.minRange, info.maxRange, info.spellID
	end
	---@param spell number|string|nil
	api.GetSpellInfo = function(spell)
		---@cast spell number|string
		local ok, info = pcall(C_Spell.GetSpellInfo, spell)
		if not ok or type(info) ~= "table" then
			return nil
		end
		return info.name, nil, info.originalIconID, info.castTime, info.minRange, info.maxRange, info.spellID
	end
else
	-- Unknown client: report a 1.5s cast time so GCD estimation stays sane.
	raw_get_spell_info = function()
		return nil, nil, nil, 1500, 0, 0, nil
	end
	api.GetSpellInfo = raw_get_spell_info
end

-- Spell knowledge ------------------------------------------------------------------------
-- Whether the player knows a spell, used to resolve the highest known rank of a tracked
-- spell family. The probes exist on different client families; the first one that ANSWERS
-- wins (a probe that returns nil declines, and the chain moves on to the next probe).
--
-- CONTRACT (binary, never nil): api.is_spell_known answers true or false and nothing else.
--   true  = a probe answered "the player knows this spell".
--   false = a probe answered "the player does not know it" OR no probe could answer at all
--           (no probe on this client, or every probe declined).
-- A false is therefore NOT the claim "the client says the player does not know the spell":
-- on a client that cannot answer it is the fail-closed answer, not a fact about the player.
-- Every caller in the tree treats only true as affirmative knowledge (== true / ~= true),
-- so a false never turns a row on.
--
-- The two cases ARE told apart by api.is_spell_known_state below - the same shape as
-- api.get_family_spell_id_state (the answer first, the state string second): a caller that
-- must not guess (a row that hides when the client cannot answer) reads the state, never
-- the boolean alone.
--
-- Client note (wow-ui-source, per branch): C_SpellBook.IsSpellKnown is documented on every
-- targeted family (classic_era, classic_anniversary, classic_titan, forever, live) and
-- returns a bool; the classic global IsSpellKnown is Blizzard's deprecated shim over
-- C_SpellBook (Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua) and exists only while
-- the loadDeprecationFallbacks CVar is on. So no targeted client is probe-less - the
-- no-probe branch below is the defensive path, not a shape the shipped matrix reaches.

local spell_known_probes = {}
-- IsSpellKnown is deprecated on modern clients, so resolve it dynamically; this both
-- dodges the deprecation annotation and tolerates clients that removed the global.
---@type fun(spell_id: number|string): boolean?
local classic_is_spell_known = rawget(_G, "IsSpellKnown")
if classic_is_spell_known then
	spell_known_probes[#spell_known_probes + 1] = classic_is_spell_known
end
-- C_SpellBook.IsSpellKnown (SpellBookDocumentation.lua: "Returns true if a player knows
-- a spell"; sibling IsSpellKnownOrInSpellBook beside it) is the probe on the
-- Mainline-code clients, where the global above is absent. NOTE: C_Spell.IsSpellKnown*
-- exists on NO client (absent on era/anniversary/titan/forever/live alike) - the live
-- namespace is C_SpellBook, so nothing probes C_Spell here. Appended after the global
-- on purpose: a client whose chain already answers (the classic clients, with
-- Blizzard's deprecation fallbacks loaded) keeps the exact same answer source, so
-- nothing changes there.
---@type STCSpellBookApi
local spell_book_api = rawget(_G, "C_SpellBook")
if spell_book_api then
	if spell_book_api.IsSpellKnown then
		spell_known_probes[#spell_known_probes + 1] = spell_book_api.IsSpellKnown
	end
	if spell_book_api.IsSpellKnownOrInSpellBook then
		spell_known_probes[#spell_known_probes + 1] = spell_book_api.IsSpellKnownOrInSpellBook
	end
end

-- A spell NAME is not a probe argument on the modern clients. TBC Anniversary's
-- IsSpellKnown global is Blizzard's deprecated shim
-- (Blizzard_DeprecatedSpellBook/Deprecated_SpellBook.lua), which forwards its argument
-- to C_SpellBook.IsSpellInSpellBook - an id-only API that throws on a string:
-- "bad argument #1 to 'IsSpellInSpellBook' (outside of expected range ...)",
-- operator in-client BugGrabber evidence 2026-10-21 (hunter post_init, "Kill Shot").
-- The caller's token is therefore probed AS GIVEN first: on the clients where a name is
-- the query form (operator-confirmed name-vs-id rule) that keeps the exact answer source.
-- Only a THROWING probe triggers the one-time name -> id resolution through the ONE compat
-- spell-info path above (api.GetSpellInfo; its 7th return is the id) - no second
-- resolution path - after which the same probe is retried with the id. A name that
-- resolves to nothing is "unknown": never a guess, never a throw.
---@param spell_name number|string
---@return number?
local function spell_known_name_id(spell_name)
	if type(spell_name) ~= "string" then
		return nil
	end
	---@type boolean, string?, string?, number?, number?, number?, number?, number?
	local ok, _, _, _, _, _, _, id = pcall(api.GetSpellInfo, spell_name)
	if not ok or api.is_secret(id) or type(id) ~= "number" then
		return nil
	end
	return id
end

-- The state variant of the probe - the tri-state the boolean above folds away:
--   true,  "known"      a probe answered true
--   false, "not_known"  a probe answered false
--   false, "unknown"    no probe answered - the client cannot answer the question,
--                       or the token did not resolve to a spell id at all
-- Same contract as api.get_family_spell_id_state: the answer first, the state second.
-- Every probe call is pcall-wrapped: a probe that throws is "no answer" (the chain
-- moves on), so a client-side throw costs the answer, never the caller's init. The
-- probe order is unchanged (classic global first, C_SpellBook probes after it).
---@param spell_id number|string?
---@param fallback_id? number|string?
---@return (true, "known") | (false, "not_known") | (false, "unknown")
function api.is_spell_known_state(spell_id, fallback_id)
	-- Neither a spell id nor a spell name can be a probe argument: fail closed before any
	-- client call. pcall would contain the throw, but there is nothing to resolve either.
	if type(spell_id) ~= "number" and type(spell_id) ~= "string" then
		if type(fallback_id) == "number" or type(fallback_id) == "string" then
			spell_id = fallback_id
			fallback_id = nil
		else
			return false, "unknown"
		end
	end
	---@cast spell_id number|string
	local fallback_resolved = false
	for i = 1, #spell_known_probes do
		local ok, known = pcall(spell_known_probes[i], spell_id)
		if not ok then
			if not fallback_resolved then
				local resolved_id = spell_known_name_id(spell_id)
				if resolved_id ~= nil then
					fallback_id = resolved_id
				end
				fallback_resolved = true
			end
			if fallback_id ~= nil then
				ok, known = pcall(spell_known_probes[i], fallback_id)
			end
		end
		if ok and not api.is_secret(known) then
			if known == true then
				return true, "known"
			end
			if known ~= nil then
				return false, "not_known"
			end
		end
	end
	return false, "unknown"
end

-- The boolean form: the answer half of the state above, unchanged for every caller
-- (true / false, never nil).
---@param spell_id number|string?
---@param fallback_id? number|string?
---@return boolean
function api.is_spell_known(spell_id, fallback_id)
	local known = api.is_spell_known_state(spell_id, fallback_id)
	return known
end

-- Spell cooldowns ------------------------------------------------------------------------
-- Classic shape: start, duration, enabled, modRate (enabled is 1/0)
-- Retail shape:  C_Spell.GetSpellCooldown returns a SpellCooldownInfo table.
--
-- One wrapper for every family instead of a pass-through of the classic global: that
-- global's annotation declares no return values, and inheriting it would make the
-- wrapper's own returns look redundant to the type checker.

local classic_get_spell_cooldown = GetSpellCooldown
local retail_get_spell_cooldown = C_Spell and C_Spell.GetSpellCooldown
-- Mainline-code clients answer a restricted cooldown through a duration object that is
-- itself never secret; it is the only readable source while cooldown restrictions are on.
local retail_get_spell_cooldown_duration = C_Spell and C_Spell.GetSpellCooldownDuration

-- WoW Forever native pass-through surface (2026-11-08, bench/forever_hud_api_2026-11-08.md
-- §4-§6). C_Spell.GetSpellCooldownDuration carries no SecretWhen* predicate, so its
-- LuaDurationObject is a NON-secret opaque handle whose values may be secret; the native
-- sinks (CooldownFrame:SetCooldownFromDurationObject, DurationTextBinding:SetDuration)
-- consume it without a Lua number ever being exposed. Every reader below is Forever-only
-- AND probe-gated, so on any other client it answers "no" and the existing numeric paths
-- are byte-identical. C_Secrets answers are plain booleans/enums; the duration-text
-- binding is documented to evaluate its own (possibly secret-valued) duration internally.
---@type STCSecretsApi
local secrets_api = rawget(_G, "C_Secrets")
---@type fun(spell: number|string): boolean?
local should_spell_cooldown_be_secret = secrets_api and secrets_api.ShouldSpellCooldownBeSecret
---@type STCDurationUtilApi
local duration_util = rawget(_G, "C_DurationUtil")
---@type fun(): DurationTextBinding?
local create_duration_text_binding = duration_util and duration_util.CreateDurationTextBinding
---@type STCStringUtilApi
local string_util = rawget(_G, "C_StringUtil")
---@type fun(): SecondsFormatter?
local create_seconds_formatter = string_util and string_util.CreateSecondsFormatter
---@type fun(): NumericRuleFormatter?
local create_numeric_rule_formatter = string_util and string_util.CreateNumericRuleFormatter
---@type STCCurveUtilApi
local curve_util = rawget(_G, "C_CurveUtil")
---@type fun(): ColorCurve?
local create_color_curve = curve_util and curve_util.CreateColorCurve

-- Every classic return is checked before any of them is used: a restricted duration would
-- otherwise reach the "duration == 0" test below, and comparing a secret value raises.
-- api.is_secret (the throw-aware probe, defined above) is used here because the raw
-- issecretvalue can itself raise under a restricted-taint caller on Forever.
---@param start_time STInspectable
---@param duration STInspectable
---@param enabled STInspectable
---@param mod_rate STInspectable
---@return boolean
local function spell_cooldown_values_are_secret(start_time, duration, enabled, mod_rate)
	return api.is_secret(start_time) or api.is_secret(duration) or api.is_secret(enabled)
		or api.is_secret(mod_rate)
end

-- A finite number only: NaN and +-inf are not usable cooldown readings either.
---@param value number?
---@return boolean
local function is_finite_number(value)
	return type(value) == "number" and value == value
		and value ~= math.huge and value ~= -math.huge
end

-- C_Spell.GetSpellCooldownDuration (Retail, WoW Forever) returns a LuaDurationObject whose
-- HasSecretValues() is documented as never secret; its individual reads are NOT, so they are
-- only trusted when that probe answers exactly false. Everything is pcall-wrapped: an object
-- with a different method set declines instead of throwing.
---@param object table
---@return number?, number?, number?
local function read_cooldown_duration_object(object)
	---@type fun(self: table): boolean
	local has_secret_values = object.HasSecretValues
	if type(has_secret_values) ~= "function" then
		return nil
	end
	local secret_ok, secret = pcall(has_secret_values, object)
	if not secret_ok or secret ~= false then
		return nil
	end
	local remaining_ok, remaining = pcall(object.GetRemainingDuration, object)
	local total_ok, total = pcall(object.GetTotalDuration, object)
	local start_ok, object_start = pcall(object.GetStartTime, object)
	if not remaining_ok or not total_ok or not start_ok then
		return nil
	end
	return remaining, total, object_start
end

-- Classic shape (start, duration) from the duration object: start = end - duration with
-- end = now + remaining, so the four classic returns stay the one shape every caller knows.
-- nil when the client cannot answer or the object reports a restricted read.
---@param token number|string
---@return number?, number?
local function cooldown_duration_fallback(token)
	if type(retail_get_spell_cooldown_duration) ~= "function" then
		return nil
	end
	local ok, object = pcall(retail_get_spell_cooldown_duration, token)
	if not ok or object == nil then
		return nil
	end
	local read_ok, remaining, total, object_start =
		pcall(read_cooldown_duration_object, object)
	if not read_ok or remaining == nil then
		return nil
	end
	if not is_finite_number(remaining) or not is_finite_number(total)
		or not is_finite_number(object_start) then
		return nil
	end
	if total <= 0 then
		return nil
	end
	local now = api.get_time()
	if not is_finite_number(now) or api.is_secret(now) then
		return nil
	end
	return now - (total - remaining), total
end

-- raw_query's fifth return is `restricted`: true only when a restricted (secret) reading was
-- hit and no readable source produced a duration.
---@param token number|string
---@return number, number, number, number, boolean?
local function raw_query_spell_cooldown(token)
	if token == nil then
		return 0, 0, 0, 0
	end
	local start_time, duration, enabled, mod_rate
	local restricted = false
	-- Whether any source actually answered. A readable zero IS an answer ("not on
	-- cooldown"), so it clears the flag; only "every source was restricted" reports
	-- restricted. Without this, one restricted source would discard another source's
	-- readable values (compat.lua's own contract: the flag means no readable source).
	local readable = false
	if classic_get_spell_cooldown then
		local ok, s, d, e, m = pcall(classic_get_spell_cooldown, token)
		if ok then
			if spell_cooldown_values_are_secret(s, d, e, m) then
				restricted = true
			elseif s then
				start_time = s
				duration = d
				enabled = e
				mod_rate = m
				readable = true
			end
		end
	end
	if retail_get_spell_cooldown and (not duration or duration == 0) then
		local ok, info = pcall(retail_get_spell_cooldown, token)
		if ok and type(info) == "table" then
			---@type boolean?
			local enabled_raw = info.isEnabled
			if spell_cooldown_values_are_secret(info.startTime, info.duration, enabled_raw,
					info.modRate) then
				restricted = true
			else
				---@type number?
				start_time = info.startTime
				---@type number?
				duration = info.duration
				enabled = enabled_raw and 1 or 0
				mod_rate = info.modRate
				readable = true
			end
		end
	end
	if readable then
		restricted = false
	end
	-- Cooldown restrictions (combat, encounter, challenge, PvP) are the only source of a
	-- restricted read. On Mainline-code clients the duration object can still answer; on the
	-- classic-line families no secret values exist, so this branch stays unreachable.
	if restricted and st.is_mainline then
		local fallback_start, fallback_duration = cooldown_duration_fallback(token)
		if fallback_duration then
			---@cast fallback_start number
			return fallback_start, fallback_duration, 1, 1
		end
	end
	if restricted then
		return 0, 0, 0, 0, true
	end
	return start_time or 0, duration or 0, enabled or 0, mod_rate or 0
end

-- Public wrapper: the classic four values, plus a fifth `restricted` value ONLY when the
-- cooldown could not be read at all right now (a restricted read and no readable fallback).
-- Every other read keeps the classic four-value arity exactly, so no classic-line caller
-- (Era/TBC/Wrath) can observe a shape change. A consumer that must not render "unknown" as
-- "ready" checks the fifth (nil == not restricted).
---@param spell number|string?
---@param fallback_id? number|string?
---@return number, number, number, number, boolean?
function api.GetSpellCooldown(spell, fallback_id)
	if type(spell) ~= "number" and type(spell) ~= "string" then
		if type(fallback_id) == "number" or type(fallback_id) == "string" then
			spell = fallback_id
			fallback_id = nil
		else
			return 0, 0, 0, 0
		end
	end
	---@cast spell number|string
	local start_time, duration, enabled, mod_rate, restricted = raw_query_spell_cooldown(spell)
	if canaccessvalue(duration) then
		if duration and duration > 0 then
			return start_time, duration, enabled, mod_rate
		end
	end
	if fallback_id and fallback_id ~= spell then
		local fb_s, fb_d, fb_e, fb_m, fb_restricted = raw_query_spell_cooldown(fallback_id)
		if canaccessvalue(fb_d) then
			if fb_d and fb_d > 0 then
				return fb_s, fb_d, fb_e, fb_m
			end
		end
		if canaccessallvalues(start_time, fb_s) then
			if start_time == 0 and fb_s and fb_s > 0 then
				return fb_s, fb_d, fb_e, fb_m
			end
		end
		if restricted then
			-- Only a restricted primary defers to the fallback's verdict: a readable
			-- fallback (zeros included) is an answer and clears the flag; a readable
			-- primary is never demoted by a restricted alternate rank.
			restricted = fb_restricted == true
		end
	end
	if restricted then
		return 0, 0, 0, 0, true
	end
	return start_time or 0, duration or 0, enabled or 0, mod_rate or 0
end

-- Remaining cooldown, restricted-aware (SEC-6, 2026-11-06): the shared shape the class
-- guides need so a restricted read is UNKNOWN, never "ready".
--   readable   -> remaining_seconds, duration_seconds, false   (idle reads 0, 0, false)
--   restricted -> nil, nil, true                                (fifth return of the
--                  wrapper above; a readable fallback answers instead)
--   no clock   -> nil, nil, false
-- remaining clamps at 0; it never turns a missing read into a zero.
---@param spell number|string?
---@param fallback_id? number|string?
---@return (number, number, false) | (nil, nil, true) | (nil, nil, false)
function api.get_cooldown_remaining(spell, fallback_id)
	local start_time, duration, _, _, restricted = api.GetSpellCooldown(spell, fallback_id)
	if restricted == true then
		return nil, nil, true
	end
	if type(start_time) ~= "number" or type(duration) ~= "number" then
		return nil, nil, false
	end
	local now = api.get_time()
	if type(now) ~= "number" then
		return nil, nil, false
	end
	if not (canaccessvalue and canaccessvalue(start_time)) or not (canaccessvalue and canaccessvalue(duration)) or not (canaccessvalue and canaccessvalue(now)) then
		return nil, nil, true
	end
	local remaining = start_time + duration - now
	if remaining < 0 then
		remaining = 0
	end
	return remaining, duration, false
end

-- Forever duration-object pass-through (2026-11-08, bench/forever_hud_api_2026-11-08.md) -----
-- WoW Forever hides cooldown timing in the restricted states (combat, encounter, challenge
-- mode, PvP): C_Spell.GetSpellCooldown then hands back a SpellCooldownInfo whose timing
-- fields are secret. C_Spell.GetSpellCooldownDuration carries NO SecretWhen* predicate, so
-- the LuaDurationObject it returns is a non-secret opaque handle whose VALUES may be secret.
-- A tainted addon may (a) hold that handle, (b) hand it to a native sink, and (c) read the
-- object's own HasSecretValues probe (documented ReturnsNeverSecret) - and must never read
-- a number out of it. The helpers below are Forever-only AND probe-gated: on every other
-- client they answer "no" so the existing numeric paths stay byte-identical.

-- The opaque duration object for a spell, or nil when this client cannot answer / is not a
-- Forever client / the call or the secrecy probe fails. The second return is the object's
-- own HasSecretValues() answer (a plain bool: true = the object was configured with secret
-- values, so its individual reads must not be used in Lua; nil = the probe is absent).
-- ignore_gcd defaults to false exactly like the client API: false carries the global
-- cooldown in the object, true describes the spell's own cooldown only.
---@param spell number|string?
---@param ignore_gcd? boolean
---@return LuaDurationObject?, boolean?
function api.get_spell_cooldown_duration(spell, ignore_gcd)
	if st.family ~= "FOREVER" or type(retail_get_spell_cooldown_duration) ~= "function" then
		return nil
	end
	if type(spell) ~= "number" and type(spell) ~= "string" then
		return nil
	end
	---@cast spell number|string
	local ok, object = pcall(retail_get_spell_cooldown_duration, spell, ignore_gcd == true)
	if not ok or object == nil then
		return nil
	end
	local probe = object.HasSecretValues
	if type(probe) ~= "function" then
		return object
	end
	local probe_ok, has_secret_values = pcall(probe, object)
	if not probe_ok or api.is_secret(has_secret_values) then
		return nil
	end
	return object, has_secret_values == true
end

-- The two SpellCooldownInfo fields a HUD may branch on while cooldowns are restricted:
-- isOnGCD and isActive are NeverSecret = true (SpellSharedDocumentation.lua:25,26,30), so
-- they are plain booleans even when the table's timing fields are secret. Returns
-- (on_gcd, active); nil, nil = the client cannot answer, the call threw, or a field came
-- back secret (in which case nothing is compared). Only exact booleans are ever reported.
---@param spell number|string?
---@return boolean?, boolean?
function api.get_spell_cooldown_state(spell)
	if st.family ~= "FOREVER" or type(retail_get_spell_cooldown) ~= "function" then
		return nil, nil
	end
	if type(spell) ~= "number" and type(spell) ~= "string" then
		return nil, nil
	end
	---@cast spell number|string
	local ok, info = pcall(retail_get_spell_cooldown, spell)
	if not ok or type(info) ~= "table" then
		return nil, nil
	end
	local fields_ok, on_gcd, active = pcall(function()
		return info.isOnGCD, info.isActive
	end)
	if not fields_ok or api.is_secret(on_gcd) or api.is_secret(active) then
		return nil, nil
	end
	return on_gcd == true, active == true
end

-- "Is this spell's cooldown secret right now", from the client's own documented predicate
-- (C_Secrets.ShouldSpellCooldownBeSecret, SecretPredicateAPIDocumentation.lua:171-186).
-- The answer is plain and safe to branch on. nil = the predicate is absent on this client.
---@param spell number|string?
---@return boolean?
function api.get_spell_cooldown_secrecy(spell)
	if st.family ~= "FOREVER" or type(should_spell_cooldown_be_secret) ~= "function" then
		return nil
	end
	if type(spell) ~= "number" and type(spell) ~= "string" then
		return nil
	end
	---@cast spell number|string
	local ok, secret = pcall(should_spell_cooldown_be_secret, spell)
	if not ok or type(secret) ~= "boolean" then
		return nil
	end
	return secret
end

-- A native duration-text binding (C_DurationUtil.CreateDurationTextBinding), or nil when
-- the client does not expose the surface. The binding formats a duration object itself:
-- call SetFontString/SetFormatter/SetDuration and never read the text back (GetFormattedText
-- is ConditionalSecret, and GetText turns secret once the Text aspect is attached).
---@return DurationTextBinding?
function api.create_duration_text_binding()
	if st.family ~= "FOREVER" or type(create_duration_text_binding) ~= "function" then
		return nil
	end
	local ok, binding = pcall(create_duration_text_binding)
	if not ok then
		return nil
	end
	return binding
end

-- A seconds formatter configured with plain arguments to match the HUD's readable face as
-- closely as the native formatter allows: bare numbers (no unit letters), one decimal below
-- 3 s, whole seconds above, seconds kept as the largest interval band, truncation with a
-- rounded-up last unit (Blizzard's own aura-duration configuration). Every setter is
-- optional and pcall-guarded so an older build keeps a working default formatter.
-- A unitless human countdown formatter for the native text. The SecondsFormatter
-- always appends an interval unit ("4 Seconds" with the default full abbreviation);
-- the AbbreviatedNumberFormatter exposes the raw float ("2.518"). A NumericRuleFormatter
-- with ONE rule (threshold 0, step 1, rounding Down, format "%.0f") renders the truncated
-- whole second ("2"), matching the operator's integer countdown face. It is still fed
-- through the proven DurationTextBinding:SetFormatter path; no new binding surface.
---@return NumericRuleFormatter?
function api.create_duration_number_formatter()
	if st.family ~= "FOREVER" or type(create_numeric_rule_formatter) ~= "function" then
		return nil
	end
	---@type table
	local enum = rawget(_G, "Enum")
	---@type table?
	local rounding = enum and enum.NumericRuleFormatRounding
	---@type number
	local down = rounding and rounding.Down or 2 -- Enum.NumericRuleFormatRounding.Down
	local ok, formatter = pcall(create_numeric_rule_formatter)
	if not ok or formatter == nil then
		return nil
	end
	local added = pcall(function()
		formatter:AddBreakpoint({
			threshold = 0,
			step = 1,
			rounding = down,
			format = "%.0f",
		})
	end)
	if not added then
		return nil
	end
	return formatter
end

---@return SecondsFormatter?
function api.create_seconds_formatter()
	if st.family ~= "FOREVER" or type(create_seconds_formatter) ~= "function" then
		return nil
	end
	local ok, formatter = pcall(create_seconds_formatter)
	if not ok or formatter == nil then
		return nil
	end
	---@type table
	local enum = rawget(_G, "Enum")
	---@type table?
	local abbreviation = enum and enum.SecondsFormatterAbbreviation
	---@type table?
	local interval = enum and enum.SecondsFormatterInterval
	---@type table?
	local rounding = enum and enum.SecondsFormatterRounding
	pcall(function()
		if abbreviation then
			formatter:SetDefaultAbbreviation(abbreviation.None)
		end
		if interval then
			formatter:SetMinInterval(interval.Seconds)
			formatter:SetMaxInterval(interval.Seconds)
		end
		if rounding then
			formatter:SetRounding(rounding.Truncate)
		end
		formatter:SetDesiredUnitCount(1)
		formatter:SetCanRoundUpLastUnit(true)
		formatter:SetMillisecondsThreshold(3)
	end)
	return formatter
end

-- A colour curve for the native countdown text: `warn_color` while the remaining duration
-- is under `warn_seconds`, `normal_color` above. The binding evaluates the curve against
-- the (possibly secret-valued) duration natively, so the addon never reads the number; the
-- points are the same shape Blizzard's aura pipeline and the sibling Forever HUD use.
-- Colours are colorRGBA tables in the 0-1 domain. Returns (curve, property) or nil, nil.
---@param warn_seconds number|string
---@param warn_color table
---@param normal_color table
---@return ColorCurve?, number?
function api.create_duration_text_color_curve(warn_seconds, warn_color, normal_color)
	if st.family ~= "FOREVER" or type(create_color_curve) ~= "function" then
		return nil, nil
	end
	---@type table
	local enum = rawget(_G, "Enum")
	---@type table?
	local property = enum and enum.DurationTextBindingProperty
	if type(property) ~= "table" then
		return nil, nil
	end
	if rawget(property, "RemainingDuration") == nil then
		return nil, nil
	end
	---@param color table?
	local function plain_color(color)
		if type(color) ~= "table" then
			return nil
		end
		---@type number?, number?, number?
		local r, g, b = color.r or color[1], color.g or color[2], color.b or color[3]
		---@type number?
		local a = color.a or color[4] or 1
		if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number"
			or type(a) ~= "number" then
			return nil
		end
		return { r = r, g = g, b = b, a = a }
	end
	local warn = plain_color(warn_color)
	local normal = plain_color(normal_color)
	if warn == nil or normal == nil then
		return nil, nil
	end
	local threshold = tonumber(warn_seconds) or 3
	local ok, curve = pcall(create_color_curve)
	if not ok or curve == nil then
		return nil, nil
	end
	local points_ok = pcall(function()
		curve:AddPoint(0, warn)
		curve:AddPoint(threshold, warn)
		curve:AddPoint(threshold + 0.01, normal)
		curve:AddPoint(3600, normal)
	end)
	if not points_ok then
		return nil, nil
	end
	return curve, property.RemainingDuration
end

-- Spell usability ------------------------------------------------------------------------
-- Whether a spell can be cast right now, and specifically whether it is unusable for lack
-- of resources (mana). Every probe shape returns (usable, insufficientPower): the C_Spell
-- form on Mainline and the newer classic clients, the classic IsSpellUsable global, then
-- the older IsUsableSpell. All three are read through _G: they are not in the annotation
-- set of every client family, where naming them directly would be an undefined-global /
-- undefined-field reference. No probe at all: nil, i.e. unknown - callers must treat
-- unknown as "no tint", never as a usable reading.

local spell_usable_probe
do
	---@type STCSpellApi
	local c_spell = rawget(_G, "C_Spell")
	if type(c_spell) == "table" and type(c_spell.IsSpellUsable) == "function" then
		---@type fun(spell: number|string): boolean?, boolean?
		spell_usable_probe = c_spell.IsSpellUsable
	elseif type(rawget(_G, "IsSpellUsable")) == "function" then
		---@type fun(spell: number|string): boolean?, boolean?
		---@type function?
		spell_usable_probe = rawget(_G, "IsSpellUsable")
	elseif type(rawget(_G, "IsUsableSpell")) == "function" then
		---@type fun(spell: number|string): boolean?, boolean?
		---@type function?
		spell_usable_probe = rawget(_G, "IsUsableSpell")
	end
end

---@param spell number|string?
---@return boolean?, boolean?
function api.IsSpellUsable(spell)
	if not spell_usable_probe then
		return nil
	end
	---@type boolean, boolean?, boolean?
	local ok_call, usable, insufficient = pcall(spell_usable_probe, spell)
	if not ok_call then
		return nil, nil
	end
	-- A restricted reading reports unknown (nil), which every caller renders as "no
	-- tint", never as a usable/insufficient claim.
	if api.is_secret(usable) or api.is_secret(insufficient) then
		return nil, nil
	end
	return usable, insufficient
end

-- Spell power costs ----------------------------------------------------------------------
-- Classic and retail both return an array of cost structs; entries have a .cost field.

-- Read through _G: the global, and the classic-only C_Spell fields below, are not in the
-- annotation set of Mainline-code clients, where naming them directly would be an
-- undefined-global / undefined-field reference.
---@type STCSpellApi
local spell_api = rawget(_G, "C_Spell")

local get_spell_power_cost = _G.GetSpellPowerCost
	or (spell_api and spell_api.GetSpellPowerCost)

-- Unknown client: a zero-cost entry of the expected shape instead of an error.
---@param _spell number|string|nil
api.GetSpellPowerCost = get_spell_power_cost or function(_spell)
	return { { cost = 0, minCost = 0 } }
end

-- Spell base cooldowns -------------------------------------------------------------------
-- Classic: GetSpellBaseCooldown(spell) returns the base cooldown in milliseconds.
-- Retail has no replacement; degrade to 0 rather than error.

if GetSpellBaseCooldown then
	---@type fun(spell: number|string?): number, number
	local raw_get_spell_base_cooldown = GetSpellBaseCooldown
	---@param spell number|string
	---@return number, number
	api.GetSpellBaseCooldown = function(spell)
		local ok_call, first, second = pcall(raw_get_spell_base_cooldown, spell)
		if not ok_call then
			return 0, 0
		end
		-- A restricted reading reports the absent-client shape (0, 0): callers treat a
		-- non-positive base cooldown as "no value" and fall back to their own constant.
		if api.is_secret(first) or api.is_secret(second) then
			return 0, 0
		end
		return first, second
	end
else
	---@param _spell number|string
	api.GetSpellBaseCooldown = function(_spell)
		return 0, 0
	end
end

-- Current spell --------------------------------------------------------------------------
-- Detects on-next-attack abilities queued for the current cast (Maul, Heroic Strike, ...).

-- The classic global is read through _G: it is absent on Mainline-code clients, and
-- naming it directly would be an undefined-global reference there.
local is_current_spell = _G.IsCurrentSpell

---@param _spell number|string
---@return boolean
api.IsCurrentSpell = is_current_spell or (C_Spell and C_Spell.IsCurrentSpell) or function(_spell)
	return false
end

-- Resources (rage, mana, energy) ---------------------------------------------------------
-- UnitPower / UnitPowerMax exist on every supported client (the modern ones prefer
-- UnitPowerType but do not remove the globals). Wrapped for the secret regime: a
-- restricted reading reports nil (unknown), which every caller's type() guard already
-- routes to its "cannot claim" branch. An unknown client keeps reporting 0 so a caller
-- can never error while comparing.

---@type fun(unit: string, power_type?: number): number?
local legacy_unit_power = rawget(_G, "UnitPower")
---@type fun(unit: string, power_type?: number): number?
local legacy_unit_power_max = rawget(_G, "UnitPowerMax")

if legacy_unit_power then
	---@param unit string
	---@param power_type? number
	---@return number?
	api.UnitPower = function(unit, power_type)
		---@type number?
		local value = legacy_unit_power(unit, power_type)
		if api.is_secret(value) then
			return nil
		end
		return value
	end
else
	api.UnitPower = function()
		return 0
	end
end
if legacy_unit_power_max then
	---@param unit string
	---@param power_type? number
	---@return number?
	api.UnitPowerMax = function(unit, power_type)
		---@type number?
		local value = legacy_unit_power_max(unit, power_type)
		if api.is_secret(value) then
			return nil
		end
		return value
	end
else
	api.UnitPowerMax = function()
		return 0
	end
end

-- Secret-SAFE power reader for widgets that can take a restricted value -----------------
-- UnitPower is SecretWhenUnitPowerRestricted and UnitPowerMax is
-- SecretWhenUnitPowerMaxRestricted on origin/forever
-- (Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:2732-2747 and
-- :2801-2824), so the bar cannot read them through api.UnitPower/api.UnitPowerMax above:
-- those nil a restricted value because every other consumer does arithmetic with it
-- (classes/*.lua resource gates). A StatusBar, however, is allowed to RECEIVE a secret:
-- SetMinMaxValues (SimpleStatusBarAPIDocumentation.lua:229-236) and SetValue (:354-361)
-- are SecretArguments = "AllowedWhenTainted" with SecretArgumentsAddAspect =
-- { Enum.SecretAspect.BarValue }, and Blizzard's own mana-bar update feeds the raw
-- UnitPower/UnitPowerMax straight into them with no Lua arithmetic
-- (Blizzard_UnitFrame/Mainline/UnitFrame.lua:948-970 on origin/forever). This reader is the
-- additive path for exactly that widget case: the raw values, never nil'd, plus a flag the
-- caller must use to skip every comparison, fraction and format on them. The flag is false
-- (never nil) on the classic clients, where issecretvalue is absent and no value is secret.
---@param power_type number
---@return (secret<number>|number)?, (secret<number>|number)?, boolean
api.GetPlayerPower = function(power_type)
	if not legacy_unit_power then
		return nil, nil, false
	end
	---@type number?
	local value = legacy_unit_power("player", power_type)
	if not legacy_unit_power_max then
		return value, nil, api.is_secret(value)
	end
	---@type number?
	local max_value = legacy_unit_power_max("player", power_type)
	return value, max_value, api.is_secret(value) or api.is_secret(max_value)
end

-- Unit power type: UnitPowerType(unit) returns the numeric power-type id (0 mana,
-- 1 rage, 3 energy, ...) and its token. The druid form label maps 3 -> Cat and
-- 1 -> Bear (reference GetDruidFormLabel, SuperSwingTimer_ClassMods.lua:4530-4538) and
-- the energy tick bar only shows for the energy power type. Unknown client: mana (0,
-- "MANA"), the safe default - every mapping then falls through to "Caster" and the
-- energy tick stays hidden. Read through _G for the same undefined-global reason.

---@type fun(unit: string): number?, string?
local legacy_unit_power_type = rawget(_G, "UnitPowerType")

if legacy_unit_power_type then
	---@param unit string
	---@return number?, string?
	api.UnitPowerType = function(unit)
		---@type number?, string?
		local power_type, token = legacy_unit_power_type(unit)
		-- A restricted reading reports unknown (nil), which every mapping falls through
		-- as "Caster" / no energy tick - the same shape an absent client gets.
		if api.is_secret(power_type) or api.is_secret(token) then
			return nil
		end
		return power_type, token
	end
else
	api.UnitPowerType = function()
		return 0, "MANA"
	end
end

-- Health ---------------------------------------------------------------------------------
-- UnitHealth / UnitHealthMax exist on every supported client like the power reads above;
-- read through _G for the same undefined-global reason. A client that cannot answer
-- returns nil, which callers read as unknown health - never as zero. A restricted
-- (secret) reading degrades the same way.

---@type fun(unit: string): number?
local legacy_unit_health = rawget(_G, "UnitHealth")
---@type fun(unit: string): number?
local legacy_unit_health_max = rawget(_G, "UnitHealthMax")

if legacy_unit_health then
	---@param unit string
	---@return number?
	api.UnitHealth = function(unit)
		---@type number?
		local value = legacy_unit_health(unit)
		if api.is_secret(value) then
			return nil
		end
		return value
	end
else
	api.UnitHealth = function()
		return nil
	end
end
if legacy_unit_health_max then
	---@param unit string
	---@return number?
	api.UnitHealthMax = function(unit)
		---@type number?
		local value = legacy_unit_health_max(unit)
		if api.is_secret(value) then
			return nil
		end
		return value
	end
else
	api.UnitHealthMax = function()
		return nil
	end
end

-- Auras ----------------------------------------------------------------------------------
-- Classic shape: UnitAura(unit, index, filter) returns
--   name, icon, count, dispelName, duration, expirationTime, sourceUnit, isStealable,
--   nameplateShowPersonal, spellId, ...
-- Retail shape:  C_UnitAuras.GetAuraDataByIndex returns an AuraData table. The field
-- order below matches Blizzard's own AuraUtil.UnpackAuraData back-compat mapping.

-- Aura entries are taken whole or not at all: one secret field makes the entry unusable
-- (consumers run arithmetic on durations/expirations, compare names and index spell-id
-- tables), and the existing "name == nil -> stop scanning" loops are the only degrade
-- they can consume, so a secret entry is returned as absent (nil) instead of per-field
-- nils. All three source paths are wrapped, including the classic-global pass-through.

---@param name (secret<string>|string)?
---@param icon (secret<string>|secret<number>|string|number)?
---@param count (secret<number>|number)?
---@param dispel_name (secret<string>|string)?
---@param duration (secret<number>|number)?
---@param expiration (secret<number>|number)?
---@param source (secret<string>|string)?
---@param is_stealable (secret<boolean>|boolean)?
---@param nameplate_show_personal (secret<boolean>|boolean)?
---@param spell_id (secret<number>|number)?
---@return boolean
local function aura_entry_is_secret(name, icon, count, dispel_name, duration, expiration,
										source, is_stealable, nameplate_show_personal, spell_id)
	return api.is_secret(name) or api.is_secret(icon) or api.is_secret(count) or api.is_secret(dispel_name)
		or api.is_secret(duration) or api.is_secret(expiration) or api.is_secret(source)
		or api.is_secret(is_stealable) or api.is_secret(nameplate_show_personal) or api.is_secret(spell_id)
end

-- The C_UnitAuras read RAISES on a restricted row (RequiresUnitAuraAccess with
-- FailureMode = "Error") instead of reporting it absent, and an error is not a shape any
-- aura loop can consume. Ask C_Secrets about the exact index first; the per-index probe is
-- optional (clients without C_Secrets keep reading), and only an exact true skips the read.
---@param unit string
---@param index number
---@param filter string?
---@return boolean
local function aura_index_is_secret(unit, index, filter)
	---@type STCSecretsApi
	local c_secrets = rawget(_G, "C_Secrets")
	if type(c_secrets) ~= "table" then
		return false
	end
	---@type fun(unit: string, index: number, filter: string?): boolean
	local probe = rawget(c_secrets, "ShouldUnitAuraIndexBeSecret")
	if type(probe) ~= "function" then
		return false
	end
	local ok, secret = pcall(probe, unit, index, filter)
	return ok and secret == true
end

if UnitAura then
	---@param unit string
	---@param index number
	---@param filter? string
	---@return string?, (number|string)?, number?, string?, number?, number?, string?, boolean?, boolean?, number?
	api.UnitAura = function(unit, index, filter)
		-- SEC-4 (2026-11-06): the classic global is a deprecation shim over the raisable
		-- C_UnitAuras read on clients that ship it, so it gets the same per-index
		-- C_Secrets precheck and pcall as the C_UnitAuras branch below. Both are exact
		-- no-ops where C_Secrets/the probe is absent (every classic-line family).
		if aura_index_is_secret(unit, index, filter) then
			return nil
		end
		local ok, name, icon, count, dispel_name, duration, expiration, source,
		is_stealable, nameplate_show_personal, spell_id = pcall(UnitAura, unit, index, filter)
		if not ok then
			return nil
		end
		if aura_entry_is_secret(name, icon, count, dispel_name, duration, expiration,
				source, is_stealable, nameplate_show_personal, spell_id) then
			return nil
		end
		return name, icon, count, dispel_name, duration, expiration, source, is_stealable,
			nameplate_show_personal, spell_id
	end
elseif C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
	---@param unit string
	---@param index number
	---@param filter? string
	---@return string?, (number|string)?, number?, string?, number?, number?, string?, boolean?, boolean?, number?
	api.UnitAura = function(unit, index, filter)
		if aura_index_is_secret(unit, index, filter) then
			return nil
		end
		local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
		if not ok or not aura then
			return nil
		end
		local name, icon, count, dispel_name, duration, expiration, source, is_stealable,
		nameplate_show_personal, spell_id = aura.name, aura.icon, aura.applications,
			aura.dispelName, aura.duration, aura.expirationTime, aura.sourceUnit,
			aura.isStealable, aura.nameplateShowPersonal, aura.spellId
		if aura_entry_is_secret(name, icon, count, dispel_name, duration, expiration,
				source, is_stealable, nameplate_show_personal, spell_id) then
			return nil
		end
		return name, icon, count, dispel_name, duration, expiration, source, is_stealable,
			nameplate_show_personal, spell_id
	end
else
	api.UnitAura = function()
		return nil
	end
end

-- RAW aura row (2026-11-14, operator): the SAME read as api.UnitAura, but a restricted
-- row is PASSED THROUGH in the documented ten-value shape with an eleventh `restricted`
-- flag instead of being reported absent. Identity-only consumers (the hunter's aspect
-- icon) can therefore match a row the client will not let them MEASURE, while every
-- arithmetic consumer keeps using api.UnitAura, which still degrades a restricted row to
-- nil. This is the operator's contract: hand the data over in its exact return shape and
-- let the consumer decide what it may safely do with it - never transform first.
-- The eleventh value is ADDITIVE: every existing ten-value unpack is unchanged.
do
	local raw_classic = UnitAura
	local raw_modern = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex or nil
	if raw_classic then
		---@param unit string
		---@param index number
		---@param filter? string
		---@return (secret<string>|string)?, (secret<string>|string)|number?, (secret<number>|number)?, (secret<string>|string)?, (secret<number>|number)?, (secret<number>|number)?, (secret<string>|string)?, (secret<boolean>|boolean)?, (secret<boolean>|boolean)?, (secret<number>|number)?, boolean
		api.UnitAuraRaw = function(unit, index, filter)
			if aura_index_is_secret(unit, index, filter) then
				return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, true
			end
			local ok, name, icon, count, dispel_name, duration, expiration, source,
			is_stealable, nameplate_show_personal, spell_id =
				pcall(raw_classic, unit, index, filter)
			if not ok then
				return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
			end
			local restricted = aura_entry_is_secret(name, icon, count, dispel_name, duration,
				expiration, source, is_stealable, nameplate_show_personal, spell_id)
			return name, icon, count, dispel_name, duration, expiration, source,
				is_stealable, nameplate_show_personal, spell_id, restricted
		end
	elseif raw_modern then
		---@param unit string
		---@param index number
		---@param filter? string
		---@return (secret<string>|string)?, (secret<string>|string)|number?, (secret<number>|number)?, (secret<string>|string)?, (secret<number>|number)?, (secret<number>|number)?, (secret<string>|string)?, (secret<boolean>|boolean)?, (secret<boolean>|boolean)?, (secret<number>|number)?, boolean
		api.UnitAuraRaw = function(unit, index, filter)
			if aura_index_is_secret(unit, index, filter) then
				return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, true
			end
			local ok, aura = pcall(raw_modern, unit, index, filter)
			if not ok or not aura then
				return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
			end
			local name, icon, count, dispel_name, duration, expiration, source,
			is_stealable, nameplate_show_personal, spell_id = aura.name, aura.icon,
				aura.applications, aura.dispelName, aura.duration, aura.expirationTime,
				aura.sourceUnit, aura.isStealable, aura.nameplateShowPersonal, aura.spellId
			local restricted = aura_entry_is_secret(name, icon, count, dispel_name, duration,
				expiration, source, is_stealable, nameplate_show_personal, spell_id)
			return name, icon, count, dispel_name, duration, expiration, source,
				is_stealable, nameplate_show_personal, spell_id, restricted
		end
	else
		api.UnitAuraRaw = function()
			return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, false
		end
	end
end

-- Player aura scan: one predicate over the player's own buffs, normalised into
--   duration_remaining_seconds, stacks = api.scan_player_aura(predicate)
-- CONTRACT FROZEN (hunter H2 / paladin P3 code against this exact shape):
--   * predicate(spell_id, name, stacks) returns truthy for a match; first match
--     wins. spell_id can be nil on a client without numeric ids - an id
--     comparison already treats that safely - and stacks follows the same
--     count convention as the wrapper above.
--   * returns nil, nil when not found, when no aura API exists on the client,
--     or when the predicate is not a function. Callers must treat nil as "no
--     window", never as zero.
--   * remaining seconds come from expirationTime on the api.get_time() axis
--     (the domain the rest of the addon compares in), clamped at 0 once
--     expired; nil remaining with a set stacks means found-but-no-time.
--   * stacks is the count for anything above 1 and nil for a non-stacking aura
--     (classic count nil, retail applications 1) - identical on every family.
-- Family paths, all through this file's own wrappers: the classic global on
-- Era/TBC/Wrath (a consumer may re-poll at a 0.05s cadence - this scan holds no
-- state of its own) and the C_UnitAuras read on the Mainline-code clients. A
-- secret entry degrades to absent in the wrapper above and the walk continues
-- past it (no early break): a restricted row above the buff no longer
-- truncates the scan, so a restricted list still reports not found (nil, nil)
-- only when nothing matches.
local scan_player_aura_index_max = 40

---@param predicate fun(spell_id: number?, name: string, stacks: number?): boolean
---@return number?, number?
function api.scan_player_aura(predicate)
	if type(predicate) ~= "function" then
		return nil, nil
	end
	local now = api.get_time()
	for index = 1, scan_player_aura_index_max do
		local name, _, count, _, _, expiration, _, _, _, spell_id = api.UnitAura(
			"player", index, "HELPFUL")
		-- No early break (R2): nil is simply no match at this index. The
		-- 40-row cap bounds the walk, so the worst-case cost is the same 40
		-- UnitAura calls as before.
		if name ~= nil then
			if predicate(spell_id, name, count) then
				local remaining
				if type(expiration) == "number" then
					remaining = expiration - now
					if remaining < 0 then
						remaining = 0
					end
				end
				local stacks
				if type(count) == "number" and count > 1 then
					stacks = count
				end
				return remaining, stacks
			end
		end
	end
	return nil, nil
end

-- Unit aura scan: the player scan above, generalised to any unit and to either
--   aura list. duration_remaining_seconds, stacks = api.scan_unit_aura(unit, predicate, filter)
-- CONTRACT (the same three-way contract as the player scan above - a caller
-- reads nil as "unknown", never as "absent"):
--   * predicate(spell_id, name, stacks) returns truthy for a match; the first
--     match wins. The arguments are exactly the ones the player scan hands
--     over, in the same order: spell_id can be nil on a client without numeric
--     ids (an id comparison already treats that safely - compare the name
--     first when a client resolves by name), and the third argument is the raw
--     count on the wrapper's convention.
--   * filter selects the aura list: "HARMFUL" (the default - a debuff scan) or
--     "HELPFUL" (a buff scan). Any other value falls back to the debuff
--     filter, so a typo can never silently scan the wrong list.
--   * returns nil, nil when not found, when the unit carries no readable aura,
--     when no aura API exists on the client, when the unit is not a usable
--     unit string, or when the predicate is not a function. Callers must treat
--     nil as "unknown", never as "absent" - a target debuff that could not be
--     read is not a target without that debuff.
--   * the row cap, the no-early-break rule, the api.get_time() axis and the
--     whole-entry secret degrade are the player scan's, unchanged: a restricted
--     row reads absent and the walk continues past it, so a restricted list
--     still reports the match that sits below it.
-- Family paths, all through this file's own wrappers: the classic global on
-- Era/TBC/Wrath and the C_UnitAuras read on the Mainline-code clients.
---@param unit string
---@param predicate fun(spell_id: number?, name: string, stacks: number?): boolean
---@param filter? string
---@return number?, number?
function api.scan_unit_aura(unit, predicate, filter)
	if type(predicate) ~= "function" then
		return nil, nil
	end
	if type(unit) ~= "string" or unit == "" then
		return nil, nil
	end
	if filter ~= "HELPFUL" then
		filter = "HARMFUL"
	end
	local now = api.get_time()
	for index = 1, scan_player_aura_index_max do
		local name, _, count, _, _, expiration, _, _, _, spell_id = api.UnitAura(
			unit, index, filter)
		-- No early break (R2), same as the player scan above: nil is simply no
		-- match at this index. The 40-row cap bounds the walk, so the worst-case
		-- cost is the same 40 UnitAura calls as the player scan.
		if name ~= nil then
			if predicate(spell_id, name, count) then
				local remaining
				if type(expiration) == "number" then
					remaining = expiration - now
					if remaining < 0 then
						remaining = 0
					end
				end
				local stacks
				if type(count) == "number" and count > 1 then
					stacks = count
				end
				return remaining, stacks
			end
		end
	end
	return nil, nil
end

-- Tri-state aura presence (RGX-pattern borrow, 2026-12-12): "present" | "absent" |
-- "unknown" for a spell (id set and/or name) on a unit/filter. This is the shape
-- forever_guide hand-rolled at ~30 scan call sites (a nil scan is ambiguous: the
-- aura may be absent OR the list may be restricted). Semantics, mirroring RGX's
-- Auras:AuraState (modules/auras/auras.lua:285-314) over Swedge's own wrappers:
--   * a readable match (spell_id in the set, or name equal) proves "present" -
--     returned at once, even if other rows are restricted;
--   * no match + any restricted index (per-index C_Secrets probe), or the aura
--     regime may be secret (auras_may_be_secret), or any probed spell id may be
--     secret (spell_aura_may_be_secret) -> "unknown" (absence unprovable);
--   * a complete readable walk with no match -> "absent".
-- The walk continues past restricted rows (R2 rule of the scans above), so a
-- match below a restricted row is still found. Invalid unit/spec reads
-- "unknown", never a guessed "absent".
--
-- RGX-first seam: RGX-Framework is an OPTIONAL standalone addon (## OptDeps);
-- when installed and ready, its public Auras:AuraState answers first (combined
-- across the id set: present > unknown > absent). The probe is lazy,
-- shape-validated and pcall'd, and latches OFF for the session on any failure -
-- the local implementation is always the fallback, so RGX absence (or a broken
-- RGX) can never change a consumer's answer shape. State rides on api table
-- fields (api._rgx_aura_state: "ready"|"off"|nil-unprobed) for /st diag.
---@return table?
local function rgx_auras_module()
	if api._rgx_aura_state == "off" then
		return nil
	end
	if type(api._rgx_auras) == "table" then
		return api._rgx_auras
	end
	---@type table
	local rgx = rawget(_G, "RGXFramework")
	if type(rgx) ~= "table" then
		api._rgx_aura_state = "off"
		return nil
	end
	---@type fun(self: table): boolean
	local is_ready = rawget(rgx, "IsReady")
	if type(is_ready) == "function" then
		local ok_ready, ready = pcall(is_ready, rgx)
		if not (ok_ready and ready == true) then
			if ok_ready then
				return nil -- not ready yet: retry next call, never latch
			end
			api._rgx_aura_state = "off"
			return nil
		end
	end
	---@type fun(self: table): table?
	local get_auras = rawget(rgx, "GetAuras")
	if type(get_auras) ~= "function" then
		api._rgx_aura_state = "off"
		return nil
	end
	local ok_mod, mod = pcall(get_auras, rgx)
	---@cast mod table
	if not ok_mod or type(mod) ~= "table"
		or type(rawget(mod, "AuraState")) ~= "function" then
		api._rgx_aura_state = "off"
		return nil
	end
	api._rgx_auras = mod
	api._rgx_aura_state = "ready"
	return mod
end

---@param unit string
---@param spec number|{ids?: number[], id?: number, name?: string}
---@param filter? string
---@return "present"|"absent"|"unknown"
function api.aura_state(unit, spec, filter)
	if type(api.UnitAura) ~= "function" or type(unit) ~= "string" or unit == "" then
		return "unknown"
	end
	if filter ~= "HELPFUL" and filter ~= "HARMFUL" then
		filter = "HARMFUL"
	end
	---@cast filter string
	local ids_set = {}
	local name = nil
	local id_count = 0
	if type(spec) == "number" then
		ids_set[spec] = true
		id_count = 1
	elseif type(spec) == "table" then
		if type(spec.ids) == "table" then
			for i = 1, #spec.ids do
				local id = spec.ids[i]
				if type(id) == "number" and ids_set[id] ~= true then
					ids_set[id] = true
					id_count = id_count + 1
				end
			end
		end
		if type(spec.id) == "number" and ids_set[spec.id] ~= true then
			ids_set[spec.id] = true
			id_count = id_count + 1
		end
		if type(spec.name) == "string" and spec.name ~= "" then
			name = spec.name
		end
	end
	if id_count == 0 and name == nil then
		return "unknown"
	end
	-- RGX first (id-set only; RGX has no name matching). Any throw latches it off
	-- for the session and the local walk below answers instead.
	local rgx_auras = rgx_auras_module()
	if rgx_auras ~= nil and id_count > 0 then
		---@type fun(self: table, unit: string, id: number, filter: string): string
		local aura_state_fn = rawget(rgx_auras, "AuraState")
		local combined = "absent"
		local rgx_ok = true
		for id in pairs(ids_set) do
			local ok_state, state = pcall(aura_state_fn, rgx_auras, unit, id, filter)
			if not ok_state or (state ~= "present" and state ~= "absent" and state ~= "unknown") then
				rgx_ok = false
				break
			end
			if state == "present" then
				combined = "present"
				break
			elseif state == "unknown" then
				combined = "unknown"
			end
		end
		if rgx_ok then
			return combined
		end
		api._rgx_auras = nil
		api._rgx_aura_state = "off"
	end
	local saw_unreadable = false
	for index = 1, scan_player_aura_index_max do
		if aura_index_is_secret(unit, index, filter) then
			saw_unreadable = true
		else
			local entry_name, _, _, _, _, _, _, _, _, spell_id = api.UnitAura(unit, index, filter)
			if entry_name ~= nil then
				if (type(spell_id) == "number" and ids_set[spell_id] == true)
					or (name ~= nil and entry_name == name) then
					return "present"
				end
			end
		end
	end
	if saw_unreadable then
		return "unknown"
	end
	if api.auras_may_be_secret() == true then
		return "unknown"
	end
	for id in pairs(ids_set) do
		if api.spell_aura_may_be_secret(id) == true then
			return "unknown"
		end
	end
	return "absent"
end

-- Secret-value regime observability (M5): can restricted (secret) AURA rows be
-- hidden from every aura consumer right now? The whole-entry degrade above stays
-- exactly as it is (E2: one secret field -> the entry reads absent); this probe
-- only makes the regime itself readable so a consumer can tell "no lust" from
-- "the aura list may be restricted". true/false only when C_Secrets answers with a
-- boolean; nil when the API/probe is absent or throws (unknown, never "no" - every
-- classic client is the exact no-op nil here).
---@return boolean?
function api.auras_may_be_secret()
	---@type STCSecretsApi
	local c_secrets = rawget(_G, "C_Secrets")
	if type(c_secrets) ~= "table" then
		return nil
	end
	---@type fun(): boolean
	local probe = rawget(c_secrets, "ShouldAurasBeSecret")
	if type(probe) ~= "function" then
		return nil
	end
	local ok, value = pcall(probe)
	if ok and type(value) == "boolean" then
		return value
	end
	return nil
end

-- Specific-aura secrecy probe (H3, 2026-11-06) ------------------------------------------
-- "Could THIS spell's aura row be hidden by the restricted-aura regime right now?"
-- C_Secrets.ShouldSpellAuraBeSecret(spellIdentifier) answers the exact per-spell
-- predicate (SecretPredicateAPIDocumentation.lua:139-153). The identifier must be a
-- numeric spell id here: a localized name is not guaranteed to be in the predicate's
-- domain on every family, so a non-number reads unknown (nil) instead of guessing.
-- true/false only when the client answers a boolean; nil when the API/probe is absent,
-- the argument is not numeric, or the probe throws (unknown is never "no").
---@param spell_id number
---@return boolean?
function api.spell_aura_may_be_secret(spell_id)
	if type(spell_id) ~= "number" then
		return nil
	end
	---@type STCSecretsApi
	local c_secrets = rawget(_G, "C_Secrets")
	if type(c_secrets) ~= "table" then
		return nil
	end
	---@type fun(spell_id: number): boolean
	local probe = rawget(c_secrets, "ShouldSpellAuraBeSecret")
	if type(probe) ~= "function" then
		return nil
	end
	local ok, value = pcall(probe, spell_id)
	if ok and type(value) == "boolean" then
		return value
	end
	return nil
end

-- Player-power secrecy probe (SEC-9 family, 2026-11-06) ---------------------------------
-- "Could a power read for this power type be secret right now?"
-- C_Secrets.ShouldUnitPowerBeSecret(unit, powerType) is the exact predicate
-- (SecretPredicateAPIDocumentation.lua:321-335); this wrapper always asks about the
-- player, so callers pass only the power type. Same strict answer contract as above.
---@param power_type number
---@return boolean?
function api.power_may_be_secret(power_type)
	if type(power_type) ~= "number" then
		return nil
	end
	---@type STCSecretsApi
	local c_secrets = rawget(_G, "C_Secrets")
	if type(c_secrets) ~= "table" then
		return nil
	end
	---@type fun(unit: string, power_type: number): boolean
	local probe = rawget(c_secrets, "ShouldUnitPowerBeSecret")
	if type(probe) ~= "function" then
		return nil
	end
	local ok, value = pcall(probe, "player", power_type)
	if ok and type(value) == "boolean" then
		return value
	end
	return nil
end

-- Maximum-target-health secrecy probe (M2, 2026-11-06) -----------------------------------
-- "Could a UnitHealthMax read for this unit be secret right now?"
-- C_Secrets.ShouldUnitHealthMaxBeSecret(unit) is the exact predicate
-- (SecretPredicateAPIDocumentation.lua:289-303 on origin/forever: "Returns true if
-- queries for maximum unit health will produce secret values"). Same strict answer
-- contract as the probes above: true/false only when the client answers a boolean;
-- nil when the API/probe is absent, the unit is not a non-empty string, or the probe
-- throws (unknown is never "no" - every classic client is the exact no-op nil here).
---@param unit string
---@return boolean?
function api.health_max_may_be_secret(unit)
	if type(unit) ~= "string" or unit == "" then
		return nil
	end
	---@type STCSecretsApi
	local c_secrets = rawget(_G, "C_Secrets")
	if type(c_secrets) ~= "table" then
		return nil
	end
	---@type fun(unit: string): boolean
	local probe = rawget(c_secrets, "ShouldUnitHealthMaxBeSecret")
	if type(probe) ~= "function" then
		return nil
	end
	local ok, value = pcall(probe, unit)
	if ok and type(value) == "boolean" then
		return value
	end
	return nil
end

-- Casting and channels -------------------------------------------------------------------
-- Wrapped rather than passed through: a restricted (secret) cast payload degrades to
-- "no cast is running" (nil), the shape every consumer already handles - the classes
-- pack start/end times into arithmetic and match names/spell ids, none of which a secret
-- value survives. The payloads are NOT identical: UnitCastingInfo returns castID before
-- notInterruptible and the spell id 9th, while UnitChannelInfo has no castID and returns
-- the spell id 8th; callers must unpack each accordingly.

local legacy_unit_casting_info = UnitCastingInfo
local legacy_unit_channel_info = UnitChannelInfo

-- name is compared, start/end times are arithmetic (ms/1000, cast windows) and spell_id
-- is matched against tables: if any of them is secret the payload is not usable.
---@param name (secret<string>|string)?
---@param start_ms (secret<number>|number)?
---@param end_ms (secret<number>|number)?
---@param spell_id (secret<number>|number)?
---@return boolean
local function cast_payload_is_secret(name, start_ms, end_ms, spell_id)
	return api.is_secret(name) or api.is_secret(start_ms) or api.is_secret(end_ms) or api.is_secret(spell_id)
end

if legacy_unit_casting_info then
	---@param unit string
	---@return string?, string?, (number|string)?, number?, number?, boolean?, string?, boolean?, number?
	api.UnitCastingInfo = function(unit)
		local name, text, texture, start_ms, end_ms, is_trade_skill, cast_id,
		not_interruptible, spell_id = legacy_unit_casting_info(unit)
		if cast_payload_is_secret(name, start_ms, end_ms, spell_id) then
			return nil
		end
		return name, text, texture, start_ms, end_ms, is_trade_skill, cast_id,
			not_interruptible, spell_id
	end
else
	---@return nil
	api.UnitCastingInfo = function() return nil end
end
if legacy_unit_channel_info then
	---@param unit string
	---@return string?, string?, (number|string)?, number?, number?, boolean?, boolean?, number?
	api.UnitChannelInfo = function(unit)
		local name, text, texture, start_ms, end_ms, is_trade_skill, not_interruptible,
		spell_id = legacy_unit_channel_info(unit)
		if cast_payload_is_secret(name, start_ms, end_ms, spell_id) then
			return nil
		end
		return name, text, texture, start_ms, end_ms, is_trade_skill, not_interruptible,
			spell_id
	end
else
	---@return nil
	api.UnitChannelInfo = function() return nil end
end

-- Folding caster lookup: a live cast first, a channel second, normalised into
--   name, spell_id, start_seconds, end_seconds
-- in the seconds domain of api.get_time() (the clients report startTimeMs/endTimeMs on
-- the GetTime()*1000 axis). The payload arities differ and are documented here because
-- the two source functions cannot be unpacked the same way:
--   UnitCastingInfo: name, text, texture, startTimeMs, endTimeMs, isTradeSkill,
--                    castID, notInterruptible, spellID
--   UnitChannelInfo: name, text, texture, startTimeMs, endTimeMs, isTradeSkill,
--                    notInterruptible, spellID           (no castID; spellID 8th)
-- spell_id is nil when the payload carries no numeric id (older classic clients), so
-- callers must fall back to matching on the name.
---@param unit string?
---@return string?, number?, number?, number?
function api.UnitCastingSpell(unit)
	if not unit then
		return nil
	end
	local name, _, _, start_ms, end_ms, _, _, _, spell_id = api.UnitCastingInfo(unit)
	if not name then
		name, _, _, start_ms, end_ms, _, _, spell_id = api.UnitChannelInfo(unit)
	end
	if not name then
		return nil
	end
	if type(spell_id) ~= "number" then
		spell_id = nil
	end
	local start_seconds
	if type(start_ms) == "number" then
		if canaccessvalue(start_ms) then
			start_seconds = start_ms / 1000
		end
	end
	local end_seconds
	if type(end_ms) == "number" then
		if canaccessvalue(end_ms) then
			end_seconds = end_ms / 1000
		end
	end
	return name, spell_id, start_seconds, end_seconds
end

-- Secret-safe Forever cast-bar duration object helper.
-- On Mainline-code clients (WoW Forever), UnitCastingDuration / UnitChannelDuration
-- return an opaque LuaDurationObject when a cast/channel is active, suitable for
-- StatusBar:SetTimerDuration(duration_obj). Also returns is_channel and the raw
-- cast name (for FontString:SetText, which is AllowedWhenTainted) when available.
---@type fun(unit: string): LuaDurationObject?
local unit_casting_duration_fn = rawget(_G, "UnitCastingDuration")
---@type fun(unit: string): LuaDurationObject?
local unit_channel_duration_fn = rawget(_G, "UnitChannelDuration")

---@param unit string?
 ---@return LuaDurationObject?, boolean?, string?, number?
function api.UnitCastingDuration(unit)
	if not unit then
		return nil
	end
	if type(unit_casting_duration_fn) == "function" then
		local ok, dur_obj = pcall(unit_casting_duration_fn, unit)
		if ok and dur_obj ~= nil then
			local raw_name, raw_spell_id
			if legacy_unit_casting_info then
				local ok_info, n, _, _, _, _, _, _, _, sid = pcall(legacy_unit_casting_info, unit)
				if ok_info then
					raw_name = n
					raw_spell_id = sid
				end
			end
			return dur_obj, false, raw_name, raw_spell_id
		end
	end
	if type(unit_channel_duration_fn) == "function" then
		local ok, dur_obj = pcall(unit_channel_duration_fn, unit)
		if ok and dur_obj ~= nil then
			local raw_name, raw_spell_id
			if legacy_unit_channel_info then
				local ok_info, n, _, _, _, _, _, _, sid = pcall(legacy_unit_channel_info, unit)
				if ok_info then
					raw_name = n
					raw_spell_id = sid
				end
			end
			return dur_obj, true, raw_name, raw_spell_id
		end
	end
	return nil
end

-- Spell haste ----------------------------------------------------------------------------
-- UnitSpellHaste is the current global where available; GetSpellHaste is the older one,
-- removed from the modern clients entirely, so it is looked up dynamically (never
-- referenced as a bare global) and both return a percentage, or nil where lacking.

---@type fun(): number?
local legacy_get_spell_haste = rawget(_G, "GetSpellHaste")

if UnitSpellHaste then
	---@param unit string
	---@return number?
	api.UnitSpellHaste = function(unit)
		local haste = UnitSpellHaste(unit)
		if api.is_secret(haste) then
			return nil
		end
		return haste
	end
else
	---@return nil
	api.UnitSpellHaste = function() return nil end
end
if legacy_get_spell_haste then
	---@return number?
	api.GetSpellHaste = function()
		---@type number?
		local haste = legacy_get_spell_haste()
		if api.is_secret(haste) then
			return nil
		end
		return haste
	end
else
	---@return number?
	api.GetSpellHaste = function() return nil end
end

-- Talents --------------------------------------------------------------------------------
-- Classic (Era/TBC/Wrath/Cata): GetTalentInfo(tab, index) returns
--   name, icon, tier, column, rank, maxRank, ...
-- The global only exists on clients that expose Blizzard's deprecation fallbacks, so
-- mirror Blizzard's own C_SpecializationInfo mapping (see Blizzard_DeprecatedSpecialization).
-- Mists and Retail use different talent systems. The final fallback reports rank 0 so
-- that "has talent" checks all evaluate to false instead of erroring.

if GetTalentInfo then
	api.GetTalentInfo = GetTalentInfo
elseif C_SpecializationInfo and C_SpecializationInfo.GetTalentInfo then
	---@param tab number
	---@param index number
	---@param isInspect? boolean
	---@param isPet? boolean
	---@param groupIndex? number
	---@return string?, number?, number?, number?, number?, number?, boolean?, number?, boolean?, boolean?, boolean?, number?
	api.GetTalentInfo = function(tab, index, isInspect, isPet, groupIndex)
		local query = {
			specializationIndex = tab,
			talentIndex = index,
			isInspect = isInspect,
			isPet = isPet,
			groupIndex = groupIndex,
		}
		local ok_call, info = pcall(C_SpecializationInfo.GetTalentInfo, query)
		if not ok_call or not info then
			return nil, nil, nil, nil, 0
		end
		return info.name, info.icon, info.tier, info.column, info.rank,
			info.maxRank, info.meetsPrereq, info.previewRank,
			info.meetsPreviewPrereq, info.isExceptional, info.hasGoldBorder,
			info.talentID
	end
else
	---@return nil, nil, nil, nil, number
	api.GetTalentInfo = function()
		return nil, nil, nil, nil, 0
	end
end

-- Talent groups / specializations --------------------------------------------------------
-- Classic: GetActiveTalentGroup() returns 1 or 2.
-- Retail:  C_SpecializationInfo.GetActiveSpecGroup() returns the active spec index.

local getActiveTalentGroup
if GetActiveTalentGroup then
	getActiveTalentGroup = GetActiveTalentGroup
elseif C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup then
	getActiveTalentGroup = C_SpecializationInfo.GetActiveSpecGroup
else
	getActiveTalentGroup = function()
		return 1
	end
end
api.GetActiveTalentGroup = getActiveTalentGroup

-- Shapeshift form index ------------------------------------------------------------------
-- Classic indices: 1=bear, 3=cat, 4=travel, 5=moonkin/tree/flight, 6=flight.
-- Other families index forms differently; form-dependent visual features will need
-- per-family data with the class modules.

-- Read through _G: the global is not in the annotation set of Mainline-code clients, where
-- naming it directly would be an undefined-global reference. NOTE: there is no
-- C_ShapeshiftForm namespace on any client (absent on era/anniversary/titan/forever/live
-- alike), so no C_ branch is probed here: the bare global answers on the classic-line
-- clients (engine-provided there - RestrictedEnvironment.lua allowlists it on
-- era/anniversary/titan) and on FOREVER (the Camelot client calls the bare
-- GetShapeshiftForm() itself - PaperDollFrameStats.lua:683 - so _G carries it and
-- the branch above picks it up); every other client reports 0 (unknown form).
local get_shapeshift_form = _G.GetShapeshiftForm

local DRUID_FORM_ID_TO_INDEX = {
	[5] = 1,  -- Bear Form
	[8] = 1,  -- Dire Bear Form
	[4] = 2,  -- Aquatic Form
	[1] = 3,  -- Cat Form
	[3] = 4,  -- Travel Form
	[31] = 5, -- Moonkin Form
	[2] = 5,  -- Tree of Life
	[29] = 6, -- Flight Form
	[27] = 6, -- Swift Flight Form
}

local DRUID_FORM_SPELL_TO_INDEX = {
	[5487] = 1,  -- Bear Form
	[9634] = 1,  -- Dire Bear Form
	[1066] = 2,  -- Aquatic Form
	[768] = 3,   -- Cat Form
	[783] = 4,   -- Travel Form
	[24858] = 5, -- Moonkin Form
	[33891] = 5, -- Tree of Life
	[33943] = 6, -- Flight Form
	[40120] = 6, -- Swift Flight Form
}

---@return number
function api.GetShapeshiftForm()
	---@type fun(): number?
	local get_form_id = rawget(_G, "GetShapeshiftFormID")
	if type(get_form_id) == "function" then
		local ok, form_id = pcall(get_form_id)
		if ok and type(form_id) == "number" then
			local mapped = DRUID_FORM_ID_TO_INDEX[form_id]
			if mapped ~= nil then
				return mapped
			end
		end
	end
	local raw = 0
	local get_form = get_shapeshift_form or rawget(_G, "GetShapeshiftForm")
	if type(get_form) == "function" then
		local ok, idx = pcall(get_form)
		if ok and type(idx) == "number" then
			raw = idx
		end
	end
	if raw > 0 then
		---@type fun(index: number): string?, string?, number?, number?, number?
		local get_info = rawget(_G, "GetShapeshiftFormInfo")
		if type(get_info) == "function" then
			local ok, _, _, _, spell_id = pcall(get_info, raw)
			if ok and type(spell_id) == "number" then
				local mapped = DRUID_FORM_SPELL_TO_INDEX[spell_id]
				if mapped ~= nil then
					return mapped
				end
			end
		end
	end
	return raw
end

-- Weapon speeds --------------------------------------------------------------------------
-- Used to detect whether an offhand/ranged weapon exists.

if UnitAttackSpeed then
	---@param unit string
	---@return number?, number?, number?
	api.UnitAttackSpeed = function(unit)
		-- Pack first: Forever returns a third (ranged) speed the 2-return stub
		-- signature does not declare; the table read is exact on every client.
		local speeds = { UnitAttackSpeed(unit) }
		local main_speed, off_speed, ranged_speed = speeds[1], speeds[2], speeds[3]
		-- Any restricted main/offhand speed fails the whole read (nil): an unknown read
		-- must never be mistaken for a weapon reading either way. A restricted ranged
		-- speed (Forever third return) degrades to nil for the third value only.
		if api.is_secret(main_speed) or api.is_secret(off_speed) then
			return nil
		end
		if api.is_secret(ranged_speed) then
			ranged_speed = nil
		end
		return main_speed, off_speed, ranged_speed
	end
else
	---@return number, number, nil
	api.UnitAttackSpeed = function()
		return 0, 0, nil
	end
end

if UnitRangedDamage then
	---@param unit string
	---@return number?
	api.UnitRangedDamage = function(unit)
		local damage = UnitRangedDamage(unit)
		if api.is_secret(damage) then
			return nil
		end
		return damage
	end
else
	---@return number
	api.UnitRangedDamage = function()
		return 0
	end
end

-- Ranged state and spell range ------------------------------------------------------------
-- Probes for the hunter ranged sync: auto-repeat state (mounted hunters never
-- auto-repeat), mounted state, and spell range. Each degrades to a safe value on a
-- client without the probe.

-- Probe selection: the C_Spell form on Mainline-code clients, the classic global
-- elsewhere; both are pcall-wrapped because their argument forms differ across clients.
-- Neither present -> false. The classic global is read through _G: it is absent on
-- Mainline-code clients, where naming it directly would be an undefined-global
-- reference.
local c_spell_is_auto_repeat = C_Spell and C_Spell.IsAutoRepeatSpell
---@type fun(spell: number|string): boolean?
local classic_is_auto_repeat = rawget(_G, "IsAutoRepeatSpell")

---@param spell number|string?
---@return boolean
function api.IsAutoRepeatSpell(spell)
	---@cast spell number|string
	local probe = c_spell_is_auto_repeat or classic_is_auto_repeat
	if not probe then
		return false
	end
	local ok, is_repeating = pcall(probe, spell)
	if ok and is_repeating == true then
		return true
	end
	if type(spell) == "number" and api.GetSpellInfo then
		local name = api.GetSpellInfo(spell)
		if name and name ~= spell then
			local ok2, is_repeating2 = pcall(probe, name)
			if ok2 and is_repeating2 == true then
				return true
			end
		end
	end
	return false
end

-- Mounted state; false on a client without the global. Read through _G for the same
-- undefined-global reason as above.
---@type fun(): boolean
local is_mounted = rawget(_G, "IsMounted")

api.IsMounted = is_mounted or function()
	return false
end

-- Spell range: 1/true in range, 0/false out of range, nil UNKNOWN (the spell id is not
-- on the client, or there is no unit, or the client has no global at all). Callers must
-- treat nil as unknown, never as "out of range". The classic global is preferred (the
-- exact pre-existing behaviour); on the Mainline-code clients, where the global is
-- removed, C_Spell.IsSpellInRange (SpellDocumentation.lua: true/false/nil) is used and
-- normalised to 1/0/nil. A restricted reading reports nil (unknown).
---@type fun(spell: number|string, unit: string): number?
local is_spell_in_range = rawget(_G, "IsSpellInRange")
local c_spell_is_spell_in_range = C_Spell and C_Spell.IsSpellInRange

---@param spell number|string?
---@param unit string
---@return number?
function api.IsSpellInRange(spell, unit)
	---@cast spell number|string
	if is_spell_in_range then
		---@type number?
		local result = is_spell_in_range(spell, unit)
		if api.is_secret(result) then
			return nil
		end
		return result
	end
	if c_spell_is_spell_in_range then
		local in_range = c_spell_is_spell_in_range(spell, unit)
		if api.is_secret(in_range) or in_range == nil then
			return nil
		end
		if in_range == true then
			return 1
		end
		if in_range == false then
			return 0
		end
		-- Out-of-contract return: unknown, never a wrong range.
		return nil
	end
	return nil
end

-- Interaction distance: REMOVED, deliberately.
-- The client's interaction-distance checker is a protected function on TBC Anniversary
-- 2.5.x: every call raises ADDON_ACTION_BLOCKED (operator in-client BugGrabber evidence,
-- 2026-10-21, hunter range helper on every frame - the error took the whole class hook
-- down through guard.run's quarantine). The standing operator policy is ZERO client
-- range calls on every family, so this module exposes no interaction-distance wrapper
-- at all - not even a nil-returning stub, which would hide why the call is gone.
-- api.UnitDistance below is the only distance source: exact yards, pcall-wrapped,
-- probed per family, nil when the client cannot answer.
--
-- Provenance (wow-ui-source branch classic_anniversary): the only Blizzard caller is
-- secure popup code (Interface/AddOns/Blizzard_UnitPopupShared/UnitPopupSharedUtils.lua:194);
-- the generated API doc
-- (Blizzard_APIDocumentationGenerated/PlayerScriptDocumentation.lua:101) lists the function
-- with NO protection marker, so the protection is runtime/client-side and the in-client log
-- above - not the doc - is the authority. The addon-callable source is UnitDistanceSquared,
-- called from ordinary insecure unit-frame Lua
-- (Interface/AddOns/Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:1069) and trusted only
-- when checkedDistance is true; api.UnitDistance below normalises exactly that.
-- Evidence: bench/compat_tbc_defects_2026-10-21.md.

-- Unit distance (exact) ------------------------------------------------------------------
-- UnitDistanceSquared(unit) returns the distance in squared yards plus a boolean saying
-- whether the distance was actually checked; Blizzard's own consumer
-- (Interface/AddOns/Blizzard_UnitFrame/Shared/CompactUnitFrame.lua:1069,
-- classic_anniversary) only trusts the reading when checkedDistance is true - and it calls
-- this from ordinary insecure unit-frame Lua, which is what makes it addon-callable.
-- Present on Era 1.15, TBC Anniversary 2.5, Titanforge 3.80, Mists, Retail and WoW
-- Forever 1.60; clients without the global report nil (unknown).
-- The wrapper normalises to exact yards (sqrt of the squared reading). A client without
-- the global, an unchecked reading, a non-number / negative / non-finite value, a
-- restricted (secret) reading and a throwing call all report nil; callers must treat
-- nil as unknown, never as a distance.
--
-- Forever exact fallback (2026-11-09): UnitDistanceSquared is group-only and #noinstance
-- (Warcraft Wiki; the checkedDistance bit is false for an attackable enemy), so it cannot
-- answer the range bar's real case. The same client also exposes UnitPosition(unit):
-- x, y, z, mapID. Blizzard's own TutorialTutorials.lua uses UnitPosition("target") and
-- CalculateDistanceSq(targetX, targetY, playerX, playerY) against a yard range, which
-- proves the coordinates are plain world yards for a target. The fallback below is
-- Forever-gated (never makes another family call UnitPosition), uses the same 2D yard
-- metric as that Blizzard consumer, rejects a different map, any secret field and any
-- non-finite value, and returns nil rather than guessing. UnitDistanceSquared still wins
-- when the client actually checked it; this only fills the enemy case it refuses.
local unit_distance_squared = UnitDistanceSquared
---@type fun(unit: string): number?, number?, number?, number?
local unit_position = rawget(_G, "UnitPosition")
---@type fun(creature_id: number): number?, number?, number?, number?
local closest_unit_position = rawget(_G, "ClosestUnitPosition")
---@type fun(unit: string): number?
local unit_creature_id = rawget(_G, "UnitCreatureID")

---@param value STInspectable
---@return boolean
local function finite_number(value)
	return type(value) == "number" and not api.is_secret(value) and value == value
		and value ~= math.huge and value ~= -math.huge
end

-- Distance from the player's UnitPosition to `unit`'s, in yards (2D, the metric
-- Blizzard's own tutorial uses for a target). Falls back to ClosestUnitPosition(creatureID)
-- when UnitPosition is nil/restricted on Forever. nil on any unreadable/secret/mismatched read.
---@param unit string
---@return number?
local function position_distance(unit)
	if st.family ~= "FOREVER" then
		return nil
	end
	if type(unit_position) == "function" then
		---@type boolean, number?, number?, number?, number?
		local ok_player, px, py, pz, pmap = pcall(unit_position, "player")
		---@type boolean, number?, number?, number?, number?
		local ok_unit, ux, uy, uz, umap = pcall(unit_position, unit)
		---@cast px number
		---@cast py number
		---@cast ux number
		---@cast uy number
		if ok_player and ok_unit
			and not api.is_secret(px) and not api.is_secret(py) and not api.is_secret(pz) and not api.is_secret(pmap)
			and not api.is_secret(ux) and not api.is_secret(uy) and not api.is_secret(uz) and not api.is_secret(umap)
			and finite_number(px) and finite_number(py)
			and finite_number(ux) and finite_number(uy)
			and pmap == umap then
			---@type number, number
			local dx, dy = px - ux, py - uy
			return math.sqrt(dx * dx + dy * dy)
		end
	end
	if type(closest_unit_position) == "function" and type(unit_creature_id) == "function" then
		local ok_cid, cid = pcall(unit_creature_id, unit)
		---@cast cid number
		if ok_cid and finite_number(cid) and cid > 0 then
			---@type boolean, number?, number?, number?
			local ok_pos, _, _, dist = pcall(closest_unit_position, cid)
			if ok_pos and type(dist) == "number" and finite_number(dist) then
				return dist
			end
		end
	end
	return nil
end

---@param unit string
---@return number?
function api.UnitDistance(unit)
	if unit_distance_squared then
		local ok, squared, checked = pcall(unit_distance_squared, unit)
		if ok and not api.is_secret(squared) and not api.is_secret(checked)
			and checked == true and finite_number(squared) and squared >= 0 then
			return math.sqrt(squared)
		end
	end
	return position_distance(unit)
end

-- Swing range check (native C_SwingTimer on WoW Forever) ---------------------------------
-- C_SwingTimer.IsTargetWithinSwingRange(swingType) queries whether the current target
-- is within auto-attack range for the given swing type (0 = MainHand, 1 = OffHand, 2 = Ranged).
-- Returns true (in range), false (out of range), or nil when no check could be made
-- (no target, target cannot be attacked, no weapon equipped for hand, or on clients without C_SwingTimer).
---@param hand string
---@return boolean?
function api.is_target_in_swing_range(hand)
	---@type STCSwingTimerApi
	local swing_timer_api = rawget(_G, "C_SwingTimer")
	if not swing_timer_api or type(swing_timer_api.IsTargetWithinSwingRange) ~= "function" then
		return nil
	end
	local swing_type = 0
	if hand == "offhand" then
		swing_type = 1
	elseif hand == "ranged" then
		swing_type = 2
	end
	local ok, in_range = pcall(swing_timer_api.IsTargetWithinSwingRange, swing_type)
	if not ok or in_range == nil or api.is_secret(in_range) then
		return nil
	end
	return in_range == true
end

-- Enable range check dispatch (C_SwingTimer.EnableRangeCheck on WoW Forever) --------------
-- Calling EnableRangeCheck arms client-side range tracking for the given swing type.
---@param hand string
---@param enable boolean
---@return nil
function api.enable_swing_range_check(hand, enable)
	---@type STCSwingTimerApi
	local swing_timer_api = rawget(_G, "C_SwingTimer")
	if not swing_timer_api or type(swing_timer_api.EnableRangeCheck) ~= "function" then
		return
	end
	local swing_type = 0
	if hand == "offhand" then
		swing_type = 1
	elseif hand == "ranged" then
		swing_type = 2
	end
	pcall(swing_timer_api.EnableRangeCheck, swing_type, enable == true)
end

-- Spell range check dispatch (C_Spell.EnableSpellRangeCheck on WoW Forever) ----------------
-- The spell twin of C_SwingTimer.EnableRangeCheck: arming a spell makes the client dispatch
-- SPELL_RANGE_CHECK_UPDATE(spellIdentifier, isInRange, checksRange) whenever the current
-- target crosses that spell's range, so a consumer learns the edge from an event instead of
-- polling IsSpellInRange every frame. Returns true when the call was made (the client
-- answered), false when the namespace is absent here - the caller keeps its poll.
-- SpellDocumentation.lua: "Used in conjunction with SpellRangeCheckUpdate to inform the UI
-- when a spell goes in or out of range with the current target."
---@param spell_identifier number|string
---@param enable boolean
---@return boolean
function api.enable_spell_range_check(spell_identifier, enable)
	---@type STCSpellApi
	local c_spell_api = rawget(_G, "C_Spell")
	if not c_spell_api or type(c_spell_api.EnableSpellRangeCheck) ~= "function" then
		return false
	end
	local ok = pcall(c_spell_api.EnableSpellRangeCheck, spell_identifier, enable == true)
	return ok
end

-- Movement speed and motion (hunter melee-weave prog) ------------------------------------
-- GetUnitSpeed(unit) answers the unit's current movement speed in yards per second as its
-- first return (current, run, flight, swim on every family that exposes the global; the
-- classic-era PaperDoll stat frame destructures the same four returns). Read through _G:
-- the global is absent from some clients' annotation sets, where naming it directly would
-- be an undefined-global reference. A client without the global, a throwing call, a
-- non-number / NaN / infinite / negative reading and a restricted (secret) reading all
-- report nil; callers must treat nil as unknown speed, never as standing still.
---@type fun(unit: string): number?, number?, number?, number?
local get_unit_speed = rawget(_G, "GetUnitSpeed")

---@param unit string
---@return number?
function api.GetUnitSpeed(unit)
	if not get_unit_speed then
		return nil
	end
	local ok, current = pcall(get_unit_speed, unit)
	if not ok or api.is_secret(current) then
		return nil
	end
	---@cast current number
	if type(current) ~= "number" or current ~= current or current < 0
		or current == math.huge then
		return nil
	end
	return current
end

-- IsPlayerMoving() answers whether the player is moving (the WA prog's motion leg;
-- present on every supported family). Read through _G for the same undefined-global
-- reason. No probe, a throwing call, a non-boolean or a restricted (secret) reading all
-- report nil; callers must treat nil as unknown motion, never as standing still.
---@type fun(): boolean?
local is_player_moving = rawget(_G, "IsPlayerMoving")

---@return boolean?
function api.IsPlayerMoving()
	if not is_player_moving then
		return nil
	end
	local ok, moving = pcall(is_player_moving)
	if not ok or api.is_secret(moving) then
		return nil
	end
	if type(moving) ~= "boolean" then
		return nil
	end
	return moving
end

-- Combat ratings (SEC-11, 2026-11-06) -----------------------------------------------------
-- Restricted stat reads are secret-capable; a raw pass-through would hand opacity to the
-- caller (LibGlobalCooldown.lua:21-22 guards its own reads today, but the wrapper is the
-- contract every future caller sees). A throwing/restricted/non-number answer is nil
-- (unknown, never zero); the no-API client keeps its historical 0 shape.
---@type fun(rating_index: number): number?
local legacy_get_combat_rating = rawget(_G, "GetCombatRating")
---@type fun(rating_index: number): number?
local legacy_get_combat_rating_bonus = rawget(_G, "GetCombatRatingBonus")

---@param rating_index number
---@return number?
function api.GetCombatRating(rating_index)
	if not legacy_get_combat_rating then
		return 0
	end
	local ok, value = pcall(legacy_get_combat_rating, rating_index)
	if not ok or api.is_secret(value) or type(value) ~= "number" then
		return nil
	end
	return value
end

---@param rating_index number
---@return number?
function api.GetCombatRatingBonus(rating_index)
	if not legacy_get_combat_rating_bonus then
		return 0
	end
	local ok, value = pcall(legacy_get_combat_rating_bonus, rating_index)
	if not ok or api.is_secret(value) or type(value) ~= "number" then
		return nil
	end
	return value
end

-- Network stats --------------------------------------------------------------------------
-- GetNetStats() is global on every family: bandwidthDown, bandwidthUp, latencyHome, latencyWorld.

if GetNetStats then
	api.GetNetStats = GetNetStats
else
	---@return number, number, number, number
	api.GetNetStats = function()
		return 0, 0, 0, 0
	end
end

-- Inventory items (trinket HUD) ----------------------------------------------------------
-- The trinket slots read the equipped item's id, icon and on-use cooldown. The underlying
-- globals are classic-line only and take (unit, slot); the wrappers fix the unit to the
-- player (the only unit the addon ever queries) and take the inventory slot alone. All
-- three are read through _G: they are not in the annotation set of Mainline-code clients,
-- where naming them directly would be an undefined-global reference. Absent global: the
-- id and the texture report nil (unknown item) and the cooldown reports zeros (no
-- cooldown), so a client without them renders an idle trinket slot instead of erroring.

---@type fun(unit: string, slot: number): number?
local get_inventory_item_id = rawget(_G, "GetInventoryItemID")
---@type fun(unit: string, slot: number): string?
local get_inventory_item_texture = rawget(_G, "GetInventoryItemTexture")
---@type fun(unit: string, slot: number): (number|table)?, number?, number?
local get_inventory_item_cooldown = rawget(_G, "GetInventoryItemCooldown")

---@param slot number
---@return number?
function api.GetInventoryItemID(slot)
	if not get_inventory_item_id then
		return nil
	end
	---@type number?
	local item_id = get_inventory_item_id("player", slot)
	if api.is_secret(item_id) then
		return nil
	end
	return item_id
end

---@param slot number
---@return string?
function api.GetInventoryItemTexture(slot)
	if not get_inventory_item_texture then
		return nil
	end
	---@type string?
	local texture = get_inventory_item_texture("player", slot)
	if api.is_secret(texture) then
		return nil
	end
	return texture
end

-- Normalised to start, duration, enabled (the classic multi-return). A client that hands
-- back a SpellCooldownInfo-shaped table instead is unfolded the same way compat's
-- GetSpellCooldown wrapper unfolds it (startTime / duration / isEnabled). A restricted
-- reading reports the idle shape (0, 0, 0) plus an additive fourth return `restricted`
-- of true, so a widget can tell "no cooldown" from "the timing is hidden" instead of
-- painting a confident ready state. A readable read keeps the classic three-value shape
-- and omits the fourth (nil), exactly like api.GetSpellCooldown's fifth.
-- (SEC-10, 2026-11-06: the HUD trinket slot needs the unknown face; the contract is
-- additive, no existing caller changes.)

---@param slot number
---@return number, number, number, boolean?
function api.GetInventoryItemCooldown(slot)
	if not get_inventory_item_cooldown then
		return 0, 0, 0
	end
	---@type (number|table)?, number?, number?
	local start_time, duration, enabled = get_inventory_item_cooldown("player", slot)
	if type(start_time) == "table" then
		---@type table
		local info = start_time
		---@type boolean?
		local enabled_raw = info.isEnabled
		if api.is_secret(enabled_raw) then
			return 0, 0, 0, true
		end
		---@type number?
		start_time = info.startTime
		---@type number?
		duration = info.duration
		enabled = enabled_raw and 1 or 0
	end
	if api.is_secret(start_time) or api.is_secret(duration) or api.is_secret(enabled) then
		return 0, 0, 0, true
	end
	return start_time or 0, duration or 0, enabled or 0
end

-- Equipped-item probe: does the player wear a given item id right now?
--   equipped = api.is_item_equipped(item_id)
-- CONTRACT (tri-state, because "unknown" is not "not equipped"):
--   * true  - an equipped slot holds exactly that item id.
--   * false - the equipment read worked and no equipped slot holds that id.
--   * nil   - the read is unavailable (no GetInventoryItemID on this client) or
--     secret (a restricted reading), or the client does not define the
--     INVSLOT_* slot range, or the id is not a number. Unknown is never
--     reported as false: a caller that read false as "not equipped" would act
--     on a guess about the player's gear.
-- The read goes through api.GetInventoryItemID above, so the unit fix ("player"),
-- the absent-global guard and the secret degrade are the wrapper's, not this
-- function's. An empty slot reads nil in that wrapper (the client's own code
-- reads it the same way - Blizzard_FrameXML/Wrath/EquipmentManager.lua:172,
-- "Slot was empty already"), so a slot that holds nothing is not evidence of
-- anything.
--
-- The slot range is the client's own: INVSLOT_FIRST_EQUIPPED ..
-- INVSLOT_LAST_EQUIPPED is 1..19 (INVSLOT_HEAD .. INVSLOT_TABARD) on every
-- client family - classic_era / classic_anniversary / classic_titan
-- :Interface/AddOns/Blizzard_FrameXMLBase/Classic/Constants.lua:173,192,
-- origin/forever :Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua:136,155,
-- live :Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua:153,172. They are
-- read through _G: they are not in the annotation set of Mainline-code clients,
-- where naming them directly would be an undefined-global reference, and a
-- client that does not define them reports nil (unknown), never false.
---@param item_id number
---@return boolean?
function api.is_item_equipped(item_id)
	if type(item_id) ~= "number" then
		return nil
	end
	---@type number?
	local first_slot = rawget(_G, "INVSLOT_FIRST_EQUIPPED")
	---@type number?
	local last_slot = rawget(_G, "INVSLOT_LAST_EQUIPPED")
	if type(first_slot) ~= "number" or type(last_slot) ~= "number" then
		return nil
	end
	if last_slot < first_slot then
		return nil
	end
	-- One readable slot is what makes the read "readable": a slot that holds
	-- nothing and a restricted reading are both nil, so a client that reports
	-- no equipped id at all answers "unknown" instead of guessing "not equipped".
	local readable = false
	for slot = first_slot, last_slot do
		local equipped_id = api.GetInventoryItemID(slot)
		if equipped_id ~= nil then
			readable = true
			if equipped_id == item_id then
				return true
			end
		end
	end
	if not readable then
		return nil
	end
	return false
end

-- Shield equipped probe: does the player wear a shield in the offhand right now?
-- Uses slot 17 (INVSLOT_OFFHAND) and inspects itemEquipLoc == "INVTYPE_SHIELD".
---@type fun(unit: string, slot: number): string?
local get_inventory_item_link = rawget(_G, "GetInventoryItemLink")

---@return boolean
function api.is_shield_equipped()
	local item_id = api.GetInventoryItemID(17)
	if not item_id or api.is_secret(item_id) then
		return false
	end
	---@type string?
	local link = get_inventory_item_link and get_inventory_item_link("player", 17)
	local target = link or item_id
	if GetItemInfo then
		local ok, _, _, _, _, _, _, _, equipLoc = pcall(GetItemInfo, target)
		if ok and equipLoc == "INVTYPE_SHIELD" then
			return true
		end
	end
	---@type STCItemApi
	local c_item = rawget(_G, "C_Item")
	if c_item and c_item.GetItemInventoryTypeByID then
		local ok, inv_type = pcall(c_item.GetItemInventoryTypeByID, item_id)
		if ok and (inv_type == 14 or inv_type == "INVTYPE_SHIELD") then
			return true
		end
	end
	return false
end

-- Combat log (classic-line clients only) -------------------------------------------------
-- CombatLogGetCurrentEventInfo() reads the current COMBAT_LOG_EVENT_UNFILTERED payload.
-- Mainline-code clients (Retail, WoW Forever) have no classic combat log, so the wrapper
-- returns nil there and callers must treat the payload as absent. Read through _G for the
-- undefined-global reason above.

---@type fun(): ...string|number|boolean|nil
local get_combat_log_event_info = rawget(_G, "CombatLogGetCurrentEventInfo")

---@return ...string|number|boolean|nil
function api.CombatLogGetCurrentEventInfo()
	if not get_combat_log_event_info then
		return nil
	end
	return get_combat_log_event_info()
end

-- Classic combat-log availability (R3): the paladin twist attempt/success chain
-- and the warrior Overpower dodge window arm only where the classic combat log
-- exists. Probed from the same CombatLogGetCurrentEventInfo global the wrapper
-- above reads, AND gated on the family: Blizzard's deprecation shim
-- (Blizzard_DeprecatedCombatLog/Deprecated_CombatLog.lua, loadDeprecationFallbacks-gated,
-- identical on every family) can define that global on Mainline-code clients too, where
-- no classic combat log runs behind it - presence alone would arm the chains on
-- Retail/WoW Forever. Consumers gate on this flag, never on st.is_mainline
-- alone (Forever runs Mainline code but keeps its own swing engine).
st.cleu_supported = get_combat_log_event_info ~= nil and not st.is_mainline

-- Totems -----------------------------------------------------------------------------------
-- GetTotemInfo(slot) reports the totem in a slot:
--   haveTotem, totemName, startTime, duration, icon, modRate, spellID
-- or nothing at all when the slot holds no totem (MayReturnNothing). Slots are
-- 1=Fire, 2=Earth, 3=Water, 4=Air (the client's own slot constants: on the classic-line
-- families Interface/AddOns/Blizzard_FrameXMLBase/Classic/Constants.lua:286-289,
-- origin/forever Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua:226-229,
-- live Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua:241-244 - FIRE_TOTEM_SLOT = 1;
-- EARTH_TOTEM_SLOT = 2; WATER_TOTEM_SLOT = 3; AIR_TOTEM_SLOT = 4; identical values on every
-- branch). Those constants are EVIDENCE only, never a runtime dependency: the addon
-- hard-codes 1/2/3/4 (classes/shaman.lua:226-231), and on WoW Forever they are not even
-- defined as globals - that branch loads its Constants.lua only for the mainline game type
-- (Blizzard_FrameXMLBase.toc:18), and the camelot game type loads Camelot/Constants.lua
-- (toc:16), which defines no totem slots. The startTime is on the GetTime() axis, the
-- same domain api.get_time() reports, so a caller can adopt it as a drop stamp directly.
-- On Mainline-code clients the slot can be secret (SecretWhenTotemSlotSecret - the
-- annotation is on origin/forever and live, not on the classic-line branches): one
-- restricted field degrades the whole read to nil (absent), the shape every caller
-- already handles - the same whole-or-nothing rule as the aura entries above. A client
-- without the global, a throwing call and a bad slot all report nil; callers must treat
-- nil as unknown, never as "no totem". Read through _G and pcall-wrapped: the global is
-- absent on some clients and MayReturnNothing means any slot can come back empty.

---@type fun(slot: number): boolean?, string?, number?, number?, number?, number?, number?
local get_totem_info = rawget(_G, "GetTotemInfo")
---@type fun(slot: number): LuaDurationObject?
local get_totem_duration = rawget(_G, "GetTotemDuration")

---@return boolean?, string?, number?, number?, (number|string)?, number?, number?
---@param slot number
function api.GetTotemInfo(slot)
	if not get_totem_info then
		return nil
	end
	---@type boolean, boolean?, string?, number?, number?, (number|string)?, number?, number?
	local ok, have_totem, totem_name, start_time, duration, icon, mod_rate, spell_id =
		pcall(get_totem_info, slot)
	if not ok then
		return nil
	end
	if have_totem == nil then
		return nil
	end
	if api.is_secret(have_totem) or api.is_secret(totem_name) or api.is_secret(start_time)
		or api.is_secret(duration) or api.is_secret(icon) or api.is_secret(mod_rate)
		or api.is_secret(spell_id) then
		return nil
	end
	return have_totem, totem_name, start_time, duration, icon, mod_rate, spell_id
end

-- Forever native totem duration-object pass-through (TotemDocumentation.lua:
-- GetTotemDuration carries no SecretWhen* predicate and returns a LuaDurationObject).
-- Returns nil on non-Forever families, absent global, or restricted/throwing calls.
---@param slot number
---@return LuaDurationObject?
function api.GetTotemDuration(slot)
	if st.family ~= "FOREVER" or type(get_totem_duration) ~= "function" then
		return nil
	end
	if type(slot) ~= "number" then
		return nil
	end
	local ok, obj = pcall(get_totem_duration, slot)
	if not ok or obj == nil or api.is_secret(obj) then
		return nil
	end
	return obj
end

-- Item probes (items, Thistle Tea) --------------------------------------------------------
-- The classic globals and the C_Item namespace document the same shapes on every supported
-- family (ItemDocumentation.lua: C_Item.GetItemInfo returns the classic multi-return;
-- C_Item.GetItemCount / C_Item.GetItemCooldown the classic count and cooldown triple), so
-- the C_Item form is preferred where it is callable and the global is the fallback - a
-- modern client whose deprecated globals are not loaded still answers. All reads are
-- pcall-wrapped (a cold item database can throw) and a restricted (secret) reading
-- degrades to the documented "unknown" shape; callers must never read unknown as a real
-- item reading.

local item_info_probe, item_count_probe, item_cooldown_probe
do
	---@type STCItemApi
	local c_item = rawget(_G, "C_Item")
	if type(c_item) == "table" then
		if type(c_item.GetItemInfo) == "function" then
			item_info_probe = c_item.GetItemInfo
		end
		if type(c_item.GetItemCount) == "function" then
			item_count_probe = c_item.GetItemCount
		end
		if type(c_item.GetItemCooldown) == "function" then
			item_cooldown_probe = c_item.GetItemCooldown
		end
	end
	---@type function?
	item_info_probe = item_info_probe or rawget(_G, "GetItemInfo")
	---@type function?
	item_count_probe = item_count_probe or rawget(_G, "GetItemCount")
	if not item_cooldown_probe then
		---@type STCContainerApi
		local c_container = rawget(_G, "C_Container")
		if type(c_container) == "table" and type(c_container.GetItemCooldown) == "function" then
			item_cooldown_probe = c_container.GetItemCooldown
		end
	end
	---@type function?
	item_cooldown_probe = item_cooldown_probe or rawget(_G, "GetItemCooldown")
end

-- Item icon (practice proc icons): C_Item.GetItemIconByID is the documented modern
-- reader (ItemDocumentation.lua: Name = "GetItemIconByID" on live:589,
-- origin/forever:611, classic_era:379); the classic global GetItemIcon is its
-- deprecated predecessor and the fallback for clients without the C_Item namespace.
-- A missing probe or a throwing read answers nil, so the caller keeps its own
-- fallback texture instead of an invisible icon.
local item_icon_probe
do
	---@type STCItemApi
	local c_item = rawget(_G, "C_Item")
	if type(c_item) == "table" and type(c_item.GetItemIconByID) == "function" then
		item_icon_probe = c_item.GetItemIconByID
	end
	---@type function?
	item_icon_probe = item_icon_probe or rawget(_G, "GetItemIcon")
end

---@param item_id number
---@return string?
function api.GetItemIcon(item_id)
	if type(item_icon_probe) ~= "function" or type(item_id) ~= "number" then
		return nil
	end
	local ok, icon = pcall(item_icon_probe, item_id)
	if not ok or api.is_secret(icon) then
		return nil
	end
	return icon
end

-- Item info: the classic leading block (name, link, quality, level, minLevel, and the
-- item's type and subtype).
--
-- CONTRACT (one shape, whatever probe answered): api.GetItemInfo returns
--   name, link, quality, level, min_level, item_type, item_sub_type
-- where position 6 is the item's TYPE string and position 7 the item's SUBTYPE string.
-- The two probe shapes put the same two strings in those positions but NAME them
-- differently, so this wrapper normalises the names:
--   * the preferred probe C_Item.GetItemInfo returns them as itemType / itemSubType
--     (ItemDocumentation.lua:621-622 on live, :409-410 on the classic-line branches,
--     :643-644 on origin/forever; the same multi-return is visible in Blizzard's own
--     code at Interface/AddOns/Blizzard_ItemButton/Shared/ItemButtonTemplate.lua:187 on
--     all five branches);
--   * the classic global GetItemInfo (the fallback) calls the same two values class and
--     subclass - the classic C API, which has no Lua definition and no FrameXML call
--     site on any branch, so that naming is the addon's own recorded model.
-- A table-shaped read (defensive; the documented clients return the multi-return) is
-- unfolded to the same positions. No probe, a throwing call, a missing name and any
-- secret field all report nil - callers must treat nil as "cannot tell", never as "not a
-- weapon".
---@param item number|string
---@return string?, string?, number?, number?, number?, string?, string?
function api.GetItemInfo(item)
	if not item_info_probe then
		return nil
	end
	---@type boolean, (string|table)?, string?, number?, number?, number?, string?, string?
	local ok, name, link, quality, level, min_level, item_type, item_sub_type =
		pcall(item_info_probe, item)
	if not ok or name == nil or api.is_secret(name) then
		return nil
	end
	if type(name) == "table" then
		local info = name
		if api.is_secret(info.itemName) or api.is_secret(info.itemType)
			or api.is_secret(info.itemSubType) then
			return nil
		end
		return info.itemName, info.itemLink, info.itemQuality, info.itemLevel,
			info.itemMinLevel, info.itemType, info.itemSubType
	end
	if api.is_secret(link) or api.is_secret(quality) or api.is_secret(level) or api.is_secret(min_level)
		or api.is_secret(item_type) or api.is_secret(item_sub_type) then
		return nil
	end
	return name, link, quality, level, min_level, item_type, item_sub_type
end

-- Item count: the classic count, or nil when the client cannot answer (no probe, a
-- throwing call, a restricted reading). Callers must treat nil as unknown, never zero.
---@param item number|string
---@return number?
function api.GetItemCount(item)
	if not item_count_probe then
		return nil
	end
	local ok, count = pcall(item_count_probe, item)
	if not ok or api.is_secret(count) or type(count) ~= "number" then
		return nil
	end
	return count
end

-- Item cooldown, normalised to the classic (start, duration, enabled) triple. A client
-- without the probe and a restricted reading both report the idle shape (0, 0, 0) - the
-- shape every consumer already treats as "no cooldown". Additive fourth return
-- `restricted` (2026-12-13, consumable HUD slots): exactly like
-- api.GetInventoryItemCooldown above, a restricted/unavailable/throwing read reports
-- (0, 0, 0, true) so a widget can tell "no cooldown" from "the timing is hidden"
-- instead of painting a confident ready state; a readable read omits it (nil).
-- Existing callers read the first three values and are unchanged.
---@param item number|string
---@return number, number, number, boolean?
function api.GetItemCooldown(item)
	if not item_cooldown_probe then
		return 0, 0, 0, true
	end
	---@type boolean, number?, number?, number?
	local ok, start_time, duration, enabled = pcall(item_cooldown_probe, item)
	if not ok or api.is_secret(start_time) or api.is_secret(duration) or api.is_secret(enabled) then
		return 0, 0, 0, true
	end
	return start_time or 0, duration or 0, enabled or 0
end

-- Weapon enchant presence (poison reminder) ----------------------------------------------
-- GetWeaponEnchantInfo() reports four values per weapon slot:
--   hasMainHandEnchant, mainHandExpiration, mainHandCharges, mainHandEnchantID,
--   hasOffHandEnchant, ... (Blizzard's own consumers read hasOffHandEnchant at position 5:
-- SecureGroupHeaders.lua; groups of four: BuffFrame.lua RETURNS_PER_ITEM and the retail
-- Deprecated_12_1_0 shim). The wrapper normalises every family to the two presence
-- booleans a caller needs - has_mainhand, has_offhand. No probe, a throwing call, a
-- non-boolean presence and any restricted (secret) field all report nil, nil - callers
-- must treat nil as unknown, never as "no poison".
---@type fun(): boolean?, number?, number?, number?, boolean?, number?, number?, number?
local get_weapon_enchant_info = rawget(_G, "GetWeaponEnchantInfo")

---@return boolean?, boolean?
function api.GetWeaponEnchantInfo()
	if not get_weapon_enchant_info then
		return nil, nil
	end
	---@type boolean, boolean?, number?, number?, number?, boolean?
	local ok, has_main, _, _, _, has_off = pcall(get_weapon_enchant_info)
	if not ok or api.is_secret(has_main) or api.is_secret(has_off) then
		return nil, nil
	end
	if type(has_main) ~= "boolean" or type(has_off) ~= "boolean" then
		return nil, nil
	end
	return has_main, has_off
end

-- Weapon enchant details per slot (additive, 2026-12-13, bench/audit228_reminders
-- §1/§2): presence plus expiry/charges, which the presence wrapper above discards.
-- Two client shapes normalise into one per-slot table:
--   * Forever: C_Item.GetWeaponEnchantInfo(weaponSlot) -> table of
--     WeaponEnchantInfo {hasEnchant, enchantType, timeLeft, charges, enchantID,
--     enchantIconID} (ItemDocumentation.lua:1141-1155,1968-1980 on origin/forever;
--     SecretArguments = AllowedWhenUntainted and NO SecretWhen* predicate - the
--     registration is predicate-free, verified this lane). weaponSlot is the
--     WeaponSlot enum {MainHand=0, OffHand=1, Ranged=2} (ItemConstantsDocumentation
--     .lua:826-828 there). Blizzard's own BuffFrame consumer iterates the table and
--     divides timeLeft by 1000 (Blizzard_BuffFrame/BuffFrame.lua:766-802), so
--     timeLeft is milliseconds.
--   * Classic line: the legacy global's four-values-per-slot groups
--     (has, expirationMs, charges, enchantID) - the same shape the Forever
--     Deprecated_12_1_0.lua:44-68 shim rebuilds from
--     C_PaperDollInfo.GetTemporaryEnchantmentInfo (remainingTimeMs / chargesRemaining),
--     reachable only behind the loadDeprecationFallbacks CVar there.
-- Returns { present = true|false, timeLeftMs = number|nil, charges = number|nil }
-- for slot "mainhand" | "offhand", or nil when the slot is unknown: no probe, a
-- throwing call, ANY secret field (secret => the whole slot is unknown, never a
-- guessed absent), a non-boolean presence, or an invalid slot argument. A
-- permanent enchant (timeLeft 0) reports present with timeLeftMs nil; charges pass
-- through only as finite numbers >= 0 (NaN/inf are dropped per-field, not guessed).
-- The modern probe wins where it answers with a table; a throwing/non-table modern
-- read falls through to the legacy global. The presence wrapper above is unchanged.
---@type STCItemApi
local weapon_enchant_modern_namespace = rawget(_G, "C_Item")
local get_weapon_enchant_info_modern
if type(weapon_enchant_modern_namespace) == "table"
	and type(weapon_enchant_modern_namespace.GetWeaponEnchantInfo) == "function" then
	get_weapon_enchant_info_modern = weapon_enchant_modern_namespace.GetWeaponEnchantInfo
end

---@param has_enchant (secret<boolean>|boolean)?
---@param time_left_ms (secret<number>|number)?
---@param charges (secret<number>|number)?
---@return {present: boolean, timeLeftMs?: number, charges?: number}?
local function weapon_enchant_detail(has_enchant, time_left_ms, charges)
	if api.is_secret(has_enchant) or api.is_secret(time_left_ms) or api.is_secret(charges) then
		return nil
	end
	if type(has_enchant) ~= "boolean" then
		return nil
	end
	if has_enchant == false then
		return { present = false }
	end
	local detail = { present = true }
	if is_finite_number(time_left_ms) and time_left_ms > 0 then
		detail.timeLeftMs = time_left_ms
	end
	if is_finite_number(charges) and charges >= 0 then
		detail.charges = charges
	end
	return detail
end

---@param enchants table
---@return {present: boolean, timeLeftMs?: number, charges?: number}?
local function weapon_enchant_detail_from_modern_table(enchants)
	-- Secret tables throw on index in a real client; the pcall keeps that inside
	-- the unknown result instead of propagating. A secret entry or a non-boolean
	-- hasEnchant anywhere makes the whole slot unknown - skipping it could
	-- fabricate a definite absent.
	local ok, detail = pcall(function()
		if api.is_secret(enchants) then
			return nil
		end
		for index = 1, #enchants do
			---@type table?
			local entry = enchants[index]
			if type(entry) ~= "table" or api.is_secret(entry) then
				return nil
			end
			if api.is_secret(entry.hasEnchant) then
				return nil
			end
			if entry.hasEnchant == true then
				return weapon_enchant_detail(entry.hasEnchant, entry.timeLeft, entry.charges)
			end
			if entry.hasEnchant ~= false then
				return nil
			end
		end
		return { present = false }
	end)
	if not ok then
		return nil
	end
	return detail
end

---@param slot string
---@return {present: boolean, timeLeftMs?: number, charges?: number}?
function api.GetWeaponEnchantDetails(slot)
	local slot_index
	if slot == "mainhand" then
		slot_index = 0
	elseif slot == "offhand" then
		slot_index = 1
	else
		return nil
	end
	if get_weapon_enchant_info_modern then
		local ok, enchants = pcall(get_weapon_enchant_info_modern, slot_index)
		if ok and type(enchants) == "table" then
			return weapon_enchant_detail_from_modern_table(enchants)
		end
		-- A throwing or non-table modern read is unrecognised: fall through to
		-- the legacy global below rather than reporting unknown outright.
	end
	if get_weapon_enchant_info then
		---@type boolean, boolean?, number?, number?, number?, boolean?, number?, number?
		local ok, mh_has, mh_ms, mh_charges, _, oh_has, oh_ms, oh_charges =
			pcall(get_weapon_enchant_info)
		if not ok then
			return nil
		end
		if slot_index == 0 then
			return weapon_enchant_detail(mh_has, mh_ms, mh_charges)
		end
		return weapon_enchant_detail(oh_has, oh_ms, oh_charges)
	end
	return nil
end

-- Pet happiness (hunter FEED reminder) ----------------------------------------------------
-- C_PetInfo.GetPetHappiness() returns (happiness, damagePercentage, loyaltyRate) with
-- MayReturnNothing and NO SecretArguments/SecretWhen predicate on origin/forever
-- (PetInfoDocumentation.lua:35-46 there; happiness domain 1=Mad/2=Neutral/3=Happy per
-- Blizzard's own PetHappinessIndicatorMixin, Blizzard_FrameXML/PetHappiness.lua:49-66).
-- No probe, a throwing call, a restricted (secret) field and a non-number happiness all
-- report nil - callers must treat nil as unknown (no pet / cannot answer), never as a
-- happiness reading. damagePercentage/loyaltyRate pass through only as readable numbers
-- (nil otherwise) so a partial read still answers the happiness half. Read through _G:
-- the namespace is absent on clients without the mechanic. Additive (2026-12-13,
-- hunter reminders); the classic-line global is the fallback probe.
---@type STCPetInfoApi
local pet_info_api = rawget(_G, "C_PetInfo")
local get_pet_happiness_probe
if type(pet_info_api) == "table" and type(pet_info_api.GetPetHappiness) == "function" then
	get_pet_happiness_probe = pet_info_api.GetPetHappiness
else
	---@type function?
	get_pet_happiness_probe = rawget(_G, "GetPetHappiness")
end

---@return number?, number?, number?
function api.GetPetHappiness()
	if type(get_pet_happiness_probe) ~= "function" then
		return nil
	end
	---@type boolean, number?, number?, number?
	local ok, happiness, damage_percentage, loyalty_rate = pcall(get_pet_happiness_probe)
	if not ok or api.is_secret(happiness) or api.is_secret(damage_percentage)
		or api.is_secret(loyalty_rate) then
		return nil
	end
	if not is_finite_number(happiness) then
		return nil
	end
	if type(damage_percentage) ~= "number" or not is_finite_number(damage_percentage) then
		damage_percentage = nil
	end
	if type(loyalty_rate) ~= "number" or not is_finite_number(loyalty_rate) then
		loyalty_rate = nil
	end
	return happiness, damage_percentage, loyalty_rate
end

-- Unit identity --------------------------------------------------------------------------
-- UnitGUID(unit) exists on every supported client; read through _G for the same
-- undefined-global reason as above. No probe, a throwing call, a restricted (secret)
-- reading and a non-string value all report nil (unknown identity) - callers must treat
-- nil as "no unit", never as a stable identity to baseline against.
---@type fun(unit: string): string?
local legacy_unit_guid = rawget(_G, "UnitGUID")

---@param unit string
---@return string?
function api.UnitGUID(unit)
	if not legacy_unit_guid then
		return nil
	end
	local ok, guid = pcall(legacy_unit_guid, unit)
	if not ok or api.is_secret(guid) or type(guid) ~= "string" then
		return nil
	end
	return guid
end

-- Unit comparison (SEC-2/M1, 2026-11-06) -------------------------------------------------
-- UnitIsUnit's result is secret-capable (SecretWhenUnitComparisonRestricted; a compound
-- token like "targettarget" is always secret on an addon-restricted map). A restricted
-- result is NOT nilled: the only sanctioned consumer of a restricted boolean from
-- tainted Lua is ScriptRegion:SetAlphaFromBoolean(secret_bool, 1, 0) (AllowedWhenTainted,
-- Alpha aspect - Blizzard's own UnitFrameUtil.lua:487), and the opaque value is the
-- argument that sink needs. So:
--   readable  -> (boolean, false)
--   restricted-> (opaque boolean, true)   - never compare/index the opaque value
--   throw     -> (nil, false)
--   absent    -> (nil, false)
---@type fun(unit1: string, unit2: string): (secret<boolean>|boolean)?
local legacy_unit_is_unit = rawget(_G, "UnitIsUnit")

---@param unit1 string
---@param unit2 string
---@return (secret<boolean>, true) | (boolean?, false)
function api.UnitIsUnit(unit1, unit2)
	if not legacy_unit_is_unit then
		return nil, false
	end
	local ok, result = pcall(legacy_unit_is_unit, unit1, unit2)
	if not ok then
		return nil, false
	end
	if api.is_secret(result) then
		return result, true
	end
	-- The pre-2026-11-06 caller accepted the numeric spellings too (`yours == true or
	-- yours == 1`); preserve them as readable booleans, anything else is unknown.
	if type(result) == "boolean" then
		return result, false
	end
	if type(result) == "number" and (result == 1 or result == 0) then
		return result == 1, false
	end
	return nil, false
end

-- Unit creature type (SEC-3/M6, 2026-11-06) ----------------------------------------------
-- UnitCreatureType is an identity read (SecretWhenUnitIdentityRestricted). A restricted
-- or non-string answer is unknown (nil) - callers must never read nil as "not undead".
---@type fun(unit: string): string?
local legacy_unit_creature_type = rawget(_G, "UnitCreatureType")

---@param unit string
---@return string?
function api.UnitCreatureType(unit)
	if not legacy_unit_creature_type then
		return nil
	end
	local ok, creature_type = pcall(legacy_unit_creature_type, unit)
	if not ok or api.is_secret(creature_type) or type(creature_type) ~= "string" then
		return nil
	end
	return creature_type
end

--------------------------------------------------------------------------------
-- Clock
--------------------------------------------------------------------------------
-- Swing-relative timing must live in the GetTime() domain: bars.lua and the swing engine
-- compare against GetTime(). GetTimePreciseSec() (where present) ticks on a different
-- epoch, so its readings are converted ONCE into the GetTime() domain via a cached
-- offset. Raw precise time must never leave this wrapper.

do
	local precise = GetTimePreciseSec
	if type(precise) == "function" then
		local offset
		-- The precise clock DRIVES the tick (sub-frame resolution); GetTime() owns the
		-- DOMAIN every caller compares in (bars.lua and the swing engine both stamp on
		-- it). The gap between the two is NOT constant: GetTime() does not advance while
		-- a loading screen is up and the precise clock does, so an offset learned once
		-- goes stale by the loading time (the operator's 2026-10-28 readout showed a
		-- 0.40 s gap between the engine's expirations and this clock: speed=3.50 but
		-- ends_at-start=3.10). Re-anchor whenever the two have drifted by more than
		-- CLOCK_RENEW, so a read never leaves the GetTime() domain by more than that.
		local CLOCK_RENEW = 0.05
		---@return number
		api.get_time = function()
			local precise_now = precise()
			if type(precise_now) ~= "number" then
				return GetTime()
			end
			local reference = GetTime()
			if type(reference) ~= "number" then
				return precise_now + (offset or 0)
			end
			local now = precise_now + (offset or 0)
			if offset == nil or now < reference - CLOCK_RENEW or now > reference + CLOCK_RENEW then
				offset = reference - precise_now
				now = reference
			end
			return now
		end
	elseif type(GetTime) == "function" then
		api.get_time = GetTime
	else
		-- Unknown client (offline harness): a constant clock keeps compares sane.
		---@return number
		api.get_time = function()
			return 0
		end
	end
end

--------------------------------------------------------------------------------
-- Per-family spell data helpers
--------------------------------------------------------------------------------

-- The client's own name for a spell id.
--
-- Name-vs-id rule (operator 2026-10-19 for TBC, 2026-10-25 for Titanforge; each
-- family gated on its own): the TBC Anniversary (classic_anniversary) and
-- Wrath/Titanforge (classic_titan) clients take state queries by NAME (the id is the
-- approved fallback); Classic Era takes ids. The name for a candidate id therefore
-- has to come out of the client's own spell data first, because the id form is not
-- the query form on those clients. Two sources, in order:
--
--  1. The native global's id form. On the classic-line clients the global returns the
--     spell name as its first value, and Blizzard's own code reads it that way:
--     classic_anniversary:Interface/AddOns/Blizzard_ObjectAPI/Classic/Spell.lua:39
--     ("return (GetSpellInfo(self:GetSpellID()))" - the spell book's canonical name
--     accessor, loaded through Blizzard_ObjectAPI_Classic.toc, which carries
--     "## AllowLoadGameType: classic").
--  2. The C_Spell namespace, which accepts a spell ID on EVERY branch:
--     classic_era / classic_anniversary / classic_titan
--     :Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellDocumentation.lua:190-197,
--     origin/forever :...:416-424, live :...:375-383 - the argument is documented as
--     "Spell ID, name, name(subtext), or link" and the answer is a SpellInfo structure
--     whose `name` field is a non-nilable string (.../SpellDocumentation.lua:782-786 on
--     the three classic branches, :1183-1187 on forever, :1109-1113 on live). This is
--     the source that still answers when the global only answers names.
--
-- Both sources read the client's SPELL DATABASE, not the player's spell book - the
-- client documents that split itself: "Returns true if the spell exists, regardless of
-- whether the player has learned it" (DoesSpellExist,
-- classic_anniversary / classic_era :.../SpellDocumentation.lua:21-23). That is why a
-- rank resolved here cannot be lost to a cold book: the answer never depended on the
-- book in the first place.
--
-- Return shape: the name (string) when the client knows the id, nil when it cannot
-- name it (no such spell on this client, or a client that cannot answer).
---@param id number
---@return string?
local function client_spell_name(id)
	local ok, name = pcall(api.GetSpellInfo, id)
	if not ok or api.is_secret(name) then
		return nil -- the client could not answer, or the answer is restricted
	end
	if type(name) == "string" then
		return name
	end
	if spell_api and spell_api.GetSpellInfo then
		local bridge_ok, info = pcall(spell_api.GetSpellInfo, id)
		if not bridge_ok or api.is_secret(info) then
			return nil
		end
		if type(info) == "table" and type(info.name) == "string" and not api.is_secret(info.name) then
			return info.name
		end
	end
	return nil
end

-- One spell-data answer, reduced to what the walk needs:
--   true  - the client answered with this spell's data
--   false - the client answered "not found"
--   nil   - the call threw, or the answer was restricted (secret): a restricted
--           value is never compared, because comparison with one raises in-client.
---@param ok boolean
---@param value STInspectable
---@return boolean?
local function spell_data_present(ok, value)
	if not ok or api.is_secret(value) then
		return nil
	end
	if value == nil then
		return false
	end
	return true
end

-- Family-correct existence probe for one candidate id.
--   true  - the client confirmed the spell exists on this client
--   false - the client's own spell data refutes it (definitive absence)
--   nil   - the client could not answer either way (cold or unreadable client)
---@param id number
---@return boolean?
local function family_spell_exists(id)
	if st.family == "ERA" then
		local ok, info = pcall(raw_get_spell_info, id)
		return spell_data_present(ok, info)
	end
	-- TBC Anniversary (classic_anniversary) and Wrath/Titanforge (classic_titan): the
	-- name path is the preferred query form (operator rule, one gate per family). The
	-- name comes from the client's own data; a name the client does not index falls
	-- back to the id form (operator-approved - the id fallback was never banned), so
	-- a client whose global answers ids still resolves here too.
	local name = client_spell_name(id)
	local query = api.get_spell_query(name, id) or id
	local ok, info = pcall(raw_get_spell_info, query)
	local present = spell_data_present(ok, info)
	if present == true then
		return true
	end
	if present == nil then
		return nil
	end
	if query ~= id then
		local id_ok, id_info = pcall(raw_get_spell_info, id)
		local id_present = spell_data_present(id_ok, id_info)
		if id_present == true then
			return true
		end
		if id_present == nil then
			return nil
		end
	end
	return false
end

-- Resolves the candidate rank ids of a spell (mixed across expansions) down to the id
-- that exists on the running client, i.e. the current rank for this game family. Ids
-- from other expansions are absent from the client's spell data. Accepts either a
-- lookup table (st.utils.convert_lookup_table) or a plain list of ids; order does not
-- matter. Returns nil when none of the ids exist on this client.
--
-- Name-vs-id rule: on TBC Anniversary and Wrath/Titanforge the walk asks the client
-- by NAME first (the form those clients prefer - operator rule; each family gated on
-- its own) and falls back to the id when the name is not indexed; the id fallback is
-- operator-approved. A rank the client knows therefore resolves there exactly as it
-- does on Era. The state variant below tells "the client says this spell is not here"
-- apart from "the client could not answer", so a caller that latches a negative can
-- tell the two apart and retry instead of caching a false negative.
---@param id_table table
---@return number?, string
function api.get_family_spell_id_state(id_table)
	local best
	local refuted = false
	local unknown = false
	local candidates = 0
	for key, value in pairs(id_table) do
		local id
		if type(value) == "number" then
			id = value -- plain list of ids
		else
			id = key -- lookup table keyed by id
		end
		if type(id) == "number" then
			candidates = candidates + 1
			local exists = family_spell_exists(id)
			if exists == true then
				if not best or id > best then
					best = id
				end
			elseif exists == false then
				refuted = true
			else
				unknown = true
			end
		end
	end
	if best then
		return best, "resolved"
	end
	if unknown then
		return nil, "unresolved"
	end
	if refuted or candidates == 0 then
		return nil, "absent"
	end
	return nil, "unresolved"
end

---@param id_table table
---@return number?
function api.get_family_spell_id(id_table)
	local id = api.get_family_spell_id_state(id_table)
	return id
end

-- Spell query (name-vs-id rule). Each client family answers state queries in its OWN
-- form - there is no combined "classic-line" branch (operator 2026-10-19 for TBC;
-- operator 2026-10-25 for Titanforge: "titanforge aka wotlk doesnt use spell ids
-- either. stop guessing. each has their own client."):
--
--   ERA     classic_era 1.15.9 (SoD runes are the SAME client: extra ids, same family)
--           -> numeric IDS.
--   TBC     classic_anniversary 2.5.6 -> localized NAMES.
--   WRATH   classic_titan 3.80.2 (Titanforge) -> localized NAMES. The API docs say
--           number; the operator's in-client behaviour is the authority.
--   FOREVER / CATA / MISTS / RETAIL / UNKNOWN -> numeric ids, unchanged (no client
--           behaviour has proven otherwise for these).
--
-- Returns the family-correct query for GetSpellCooldown / is_spell_known /
-- IsSpellUsable / IsSpellInRange / IsCurrentSpell / GetSpellPowerCost / aura
-- matching. Callers pass both from their resolved entry; the helper picks. On a
-- name family the localized name is tried FIRST, then the id is the fallback:
-- the id fallback is operator-approved ("i never banned fallback to ids") and is
-- never removed - a cold name degrades to the id form instead of a nil query. No
-- new client probe, family branching only.
---@param name string?
---@param id number|string?
---@return number|string?
function api.get_spell_query(name, id)
	local client_family = st.family
	if client_family == "TBC" then
		-- classic_anniversary 2.5.6: localized NAME first, id fallback.
		return name or id
	elseif client_family == "WRATH" then
		-- classic_titan 3.80.2 (Titanforge): localized NAME first, id fallback.
		return name or id
	elseif client_family == "FOREVER" or client_family ~= "ERA" then
		-- Forever 1.60.1 and all other non-Era clients: localized NAME first, id fallback.
		return name or id
	end
	-- ERA (1.15.9, SoD included): ids.
	return id
end

--------------------------------------------------------------------------------
-- Action bars and keybindings (practice live-key detection)
--------------------------------------------------------------------------------
-- Both reads exist on every supported client, but neither is a documented global on
-- every branch, so they are resolved once through _G here (the same rule the
-- UnitHealth / UnitPower wrappers follow) instead of being called directly from
-- practice_ui.lua:
--   * GetActionInfo(slot) -> actionType, id, subType. Blizzard's own action button
--     update calls this global on origin/forever
--     (Blizzard_ActionBar/Shared/ActionButton.lua:267 and :515) and on live
--     (ActionButton.lua:878 and :914), so a spell action answers ("spell", <spellID>).
--   * GetBindingKey(bindingName) -> key string. ActionButton's UpdateHotkeys builds
--     the name as buttonType..id ("ACTIONBUTTON3", "MULTIACTIONBAR1BUTTON4", ...) on
--     origin/forever ActionButton.lua:480-500 and live ActionButton.lua:500-520, and
--     resolves it through this same global.
-- An absent API (or a throwing protected read) answers nil; every caller degrades to
-- "no detected bind" and the practice panel keeps its manual capture flow.
---@type fun(slot: number): string?, number?, number?
local legacy_get_action_info = rawget(_G, "GetActionInfo")
---@type fun(binding: string): string?
local legacy_get_binding_key = rawget(_G, "GetBindingKey")

---@param slot number
---@return string?, number?, number?
function api.GetActionInfo(slot)
	if type(legacy_get_action_info) ~= "function" or type(slot) ~= "number" then
		return nil
	end
	---@type boolean, string?, number?, number?
	local ok, action_type, id, sub_type = pcall(legacy_get_action_info, slot)
	if not ok then
		return nil
	end
	return action_type, id, sub_type
end

---@param binding string
---@return string?
function api.GetBindingKey(binding)
	if type(legacy_get_binding_key) ~= "function" or type(binding) ~= "string" then
		return nil
	end
	local ok, key = pcall(legacy_get_binding_key, binding)
	if not ok then
		return nil
	end
	return key
end

--------------------------------------------------------------------------------
-- Raid class color resolution (cross-client + Era Shaman guard)
--------------------------------------------------------------------------------
-- Returns (r, g, b) as 0-1 numbers from the client's RAID_CLASS_COLORS /
-- C_ClassColor API, with fallback to canonical class colors.
--
-- ERA SHAMAN RULE: On Classic Era (1.15), Blizzard left RAID_CLASS_COLORS["SHAMAN"]
-- as pink ({ r = 0.96, g = 0.55, b = 0.73 }), identical to Paladin. On Classic
-- Era (or if the returned shaman color is pink), Shaman returns canonical Shaman
-- blue ({ 0.0, 0.44, 0.87 }).
local CANONICAL_CLASS_COLORS = {
	WARRIOR     = { r = 0.78, g = 0.61, b = 0.43 },
	PALADIN     = { r = 0.96, g = 0.55, b = 0.73 },
	HUNTER      = { r = 0.67, g = 0.83, b = 0.45 },
	ROGUE       = { r = 1.00, g = 0.96, b = 0.41 },
	PRIEST      = { r = 1.00, g = 1.00, b = 1.00 },
	DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23 },
	SHAMAN      = { r = 0.00, g = 0.44, b = 0.87 },
	MAGE        = { r = 0.41, g = 0.80, b = 0.94 },
	WARLOCK     = { r = 0.58, g = 0.51, b = 0.79 },
	MONK        = { r = 0.00, g = 1.00, b = 0.59 },
	DRUID       = { r = 1.00, g = 0.49, b = 0.04 },
	DEMONHUNTER = { r = 0.64, g = 0.19, b = 0.79 },
	EVOKER      = { r = 0.20, g = 0.58, b = 0.50 },
}

---@param class_filename string?
---@return number, number, number
function api.get_class_color(class_filename)
	local class = class_filename
	if not class and UnitClass then
		local _, c = UnitClass("player")
		class = c
	end
	if not class or type(class) ~= "string" then
		return 0.36, 0.23, 0.81
	end
	class = string.upper(class)

	-- Classic Era Shaman is pink in Blizzard's table; enforce Shaman blue.
	if class == "SHAMAN" and st.family == "ERA" then
		return 0.0, 0.44, 0.87
	end

	---@type table<string, {r: number, g: number, b: number}>
	local colors = rawget(_G, "RAID_CLASS_COLORS")
	---@type {r: number, g: number, b: number}?
	local c = colors and colors[class]
	if not c and C_ClassColor and C_ClassColor.GetClassColor then
		c = C_ClassColor.GetClassColor(class)
	end

	if c and type(c.r) == "number" and type(c.g) == "number" and type(c.b) == "number" then
		-- Guard against pink Shaman on any client where RAID_CLASS_COLORS carries the unpatched vanilla color
		if class == "SHAMAN" and c.r > 0.9 and c.b > 0.7 then
			return 0.0, 0.44, 0.87
		end
		return c.r, c.g, c.b
	end

	local fallback = CANONICAL_CLASS_COLORS[class]
	if fallback then
		return fallback.r, fallback.g, fallback.b
	end
	return 0.36, 0.23, 0.81
end

---@param class_filename string?
---@param alpha? number
---@return number[]
function api.get_class_color_table(class_filename, alpha)
	local r, g, b = api.get_class_color(class_filename)
	local a = (alpha ~= nil) and alpha or 0.9
	return {
		math.floor(r * 255 + 0.5),
		math.floor(g * 255 + 0.5),
		math.floor(b * 255 + 0.5),
		a,
	}
end
