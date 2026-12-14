# WoW MCP audit — compat / API surface / secret handling (2026-12-14)

Desk: wow-compat (READ-ONLY lane; no addon code edited). Brief:
bench/briefs/brief_wow-audit-compat_2026-12-14.md. Validation owner:
orchestrator (spots-check cited lines).

Method: bench-read first (brief, AGENTS.md WoW MCP subsection — verified
present in full under "Research tooling", desks/journal.md Status,
bench/lessons.md tail; desks/wow-compat/ did not exist, opened by this lane).
Catalog enumerated via search({query:"wow", namespace:"wow"}) — 29 tools.wow.*.
Calls: wow_api_diff / wow_api_search / wow_api_event_search /
wow_api_type_search / wow_ui_grep / wow_ui_read_file / wow_lua_lint, flavors
mainline|mists|vanilla|forever. Index freshness (wow_api_stats): Retail
synced 2026-11-20, Mists 2026-10-26, Era/Anniversary 2026-11-02, Forever
2026-11-20. tests/run.sh NOT run (brief).

Verdict: scope is NOT clean — 2 FIX, 1 OPTIMIZE, 2 IMPROVE, rest clean/LEAVE.
F1+F2 are user-visible on indexed flavors → they justify the minor version
bump + CHANGELOG/README sync the user ordered (orchestrator owns those edits).

---

## F1 — FIX (HIGH): icon resolvers require a string icon; Forever/mainline return numeric FileDataID

Evidence chain:
- wow_api_type_search "SpellInfo" [forever]: `originalIconID: fileID`,
  `iconID: fileID` — numbers, not paths.
- compat.lua:207/:214 (C_Spell branch) returns `info.originalIconID` as the
  3rd value — a NUMBER on Forever/mainline, a string path on classic
  (legacy-global branch compat.lua:199).
- In-tree precedent that numeric icons work: diag.lua:2629 accepts
  `(type(icon) == "string" or type(icon) == "number")`; hunter_ui.lua:862-865
  stores the icon unchecked and SetTextures it (hunter aspect icon works on
  Forever). Most consumers only test `~= nil` (nextaction_ui.lua:156,
  practice_ui.lua:403, classes/paladin.lua:1579).

Broken sites (all read compat's 3rd return and demand string):

1) stance_icon.lua:331
   if type(icon) == "string" and (type(is_secret) ~= "function" or not is_secret(icon)) then
       lookup.textures[spell_id] = icon
       resolved = true
   Effect on Forever/mainline: texture never stored AND `resolved` stays
   false, so the id never leaves the pending rotation (one retry per update
   forever). evaluate() still matches name/id, but detail.icon stays nil.
2) stance_icon.lua:604 (paint)
   if type(texture) ~= "string" then hide(); return false end
   Second barrier: even a stored numeric texture would never paint. Net
   effect: stance icon NEVER shows on Forever/mainline. Classic unaffected.
3) cast_bar.lua:310
   if ok and type(icon) == "string" and not is_secret_value(api, icon) then
   Numeric cast face loses its icon on Forever/mainline (secret face hides
   the icon by design, so blast radius is smaller than stance).
4) alert_group.lua:215 — identical string-only gate in the proc-alert icon
   resolver: alert icons never resolve on Forever/mainline.

Smallest fix (orchestrator): at all four sites accept string OR number with
the existing is_secret guard kept (type() on a secret still reports the
underlying type, so extending the type test is safe). SetTexture accepts
FileDataID numbers (AGENTS.md: prefer numeric FileDataID form).

## F2 — FIX (MEDIUM): api.GetItemCooldown probe is nil on Mists + Vanilla indexed flavors

compat.lua:2369-2385 builds probe chain C_Item.GetItemCooldown → legacy
global GetItemCooldown; compat.lua:2480-2482 nil-probe answer is (0,0,0,true)
(restricted shape) forever.

- wow_api_diff "C_Item.GetItemCooldown": Retail/Forever callable+documented;
  Mists NOT AVAILABLE; Era/Anniversary NOT AVAILABLE.
- wow_api_diff "GetItemCooldown" (global): NOT AVAILABLE on all four flavors
  ("Moved into a namespace ... C_Container.GetItemCooldown, C_Item.…").
- wow_api_search "C_Container.GetItemCooldown" [forever]:
  startTime, duration, enable = C_Container.GetItemCooldown(itemID) —
  callable+documented on all four flavors (wow_api_diff), same triple shape.
- Consumers hurt if the legacy global is absent at runtime: rogue Thistle
  Tea / bandage cooldowns (classes/rogue.lua:560, :588) and utility HUD item
  slot (utility_hud.lua:585-586 reads the restricted 4th return → stuck on
  the unknown face permanently).

Caveat UNCONFIRMED: whether Era/Mists runtime still injects the legacy global
behind the deprecation-fallback CVar cannot be settled from the index (see
Unconfirmed). The fix is additive-safe either way.

Smallest fix: extend the probe chain at compat.lua:2380-2385 with
C_Container.GetItemCooldown between C_Item and the global. No caller change
(C_Container returns start,duration,enable — wrapper's expected triple; note
enable is number there vs bool from C_Item — orchestrator to confirm the
enabled normalisation accepts 1/0 as well as boolean).

## F3 — OPTIMIZE (LOW): compat api.UnitAttackSpeed drops Forever's third (ranged) return; swing_source bypasses compat

- wow_api_search "UnitAttackSpeed" [forever]: attackSpeed,
  offhandAttackSpeed, rangedAttackSpeed = UnitAttackSpeed(unit) — three
  returns. [vanilla] legacy-undocumented (classic 2 returns).
- compat.lua:1793: local main_speed, off_speed = UnitAttackSpeed(unit) —
  third return discarded; only first two secret-checked (:1794-1796).
  Wrapper also lacks the pcall its siblings use.
- swing_source.lua reads the raw global correctly with all three values
  (:276-287, :352-356, :413-417) — correct behaviour, but bypasses the compat
  layer the repo mandates ("never call a cross-client API directly").
- No current api.UnitAttackSpeed caller needs the ranged value (main.lua:1309,
  :2881 mh/oh; enemy_swing.lua:299 first; practice_ui.lua:380 first) → latent.

Smallest fix: extend compat wrapper to capture + secret-check + return the
third value (additive), route swing_source reads through it. Optional; bundle
with F1/F2.

## F4 — IMPROVE (LOW): three probe calls lack the pcall sibling wrappers standardise on

- compat.lua:821 local usable, insufficient = spell_usable_probe(spell) —
  no pcall (C_Spell.IsSpellUsable AllowedWhenTainted per wow_api_search
  [forever]; a secret spell argument from a future caller would raise instead
  of degrading to nil unknown).
- compat.lua:1684 local info = C_SpecializationInfo.GetTalentInfo(query) —
  no pcall (AllowedWhenUntainted [forever]).
- compat.lua:854 local first, second = raw_get_spell_base_cooldown(spell) —
  no pcall; wow_api_search "GetSpellBaseCooldown" [forever] = legacy
  undocumented global on every flavor, so even the two-return shape is
  UNCONFIRMED from the index.

Smallest fix: pcall-wrap all three → existing unknown shapes (nil,nil /
nil×4+0 / 0,0). No healthy-client behaviour change.

## F5 — IMPROVE / UNCONFIRMED: SetTimerDuration annotation vs tainted call site (cast_bar secret face)

- wow_api_search "SetTimerDuration" [forever]: SetTimerDuration(duration,
  interpolation, direction), secretArguments: AllowedWhenUntainted.
- wow_api_search "UnitCastingDuration" [forever]: returns LuaDurationObject,
  secretReturns: true.
- cast_bar.lua paint_secret: pcall(sb.SetTimerDuration, sb, dur_obj),
  fail-closed hide on throw — SAFE shape either way. What the index cannot
  settle: whether AllowedWhenUntainted permits a TAINTED caller passing a
  non-secret opaque handle (the reading compat's aura/casting paths rely on —
  settled regime, not re-derived), or the sink throws for tainted callers
  when the object's values are secret (→ Forever secret cast face never
  paints; last_state reads "secret-sink-threw").

No code change from index evidence alone. Close with ONE in-client Forever
observation: cast during a restricted regime (in combat), read cast_bar
last_state / /st diag. If it throws, sink strategy is orchestrator's call.

---

## Clean scopes (explicitly checked, no finding)

compat GetSpellInfo shim — VERIFIED fields-not-positionals: wow_lua_lint
[forever+vanilla] compat.lua:202 flags signature-changed, but compat.lua:207/
:214 read info.name/.originalIconID/.castTime/.minRange/.maxRange/.spellID;
wow_api_type_search SpellInfo [forever] confirms all six fields.
originalIconID (not iconID) is the right classic-parity choice. LEAVE.

Cooldowns — SpellCooldownInfo fields startTime/duration/isEnabled/modRate +
isActive/isOnGCD confirmed (wow_api_type_search [forever]); compat.lua:478-487
reads them behind spell_cooldown_values_are_secret; get_spell_cooldown_state
(:627-645) reads only the boolean pair behind is_secret.
C_Spell.GetSpellCooldownDuration(spellIdentifier, ignoreGCD=false) matches
compat.lua:607. LEAVE.

Auras / stance reader shape — wow_ui_read_file AuraUtil.lua [forever]:40-61:
Blizzard UnpackAuraData returns name, icon, applications, dispelName,
duration, expirationTime, sourceUnit, isStealable, nameplateShowPersonal,
spellId (+extras compat ignores). compat.lua:1073-1076 and :1127-1129 match
field-for-field. C_UnitAuras.GetAuraDataByIndex exists all four flavors;
secretArguments AllowedWhenUntainted on mainline/forever, none on vanilla —
compat C_Secrets precheck (ShouldUnitAuraIndexBeSecret(unit,index,filter),
signature confirmed wow_api_search [forever]) + pcall + whole-entry degrade
covers both. aura_icons.lua shares NO reader: Forever-only native
AuraContainer path reading zero aura data — clean by construction.
LEAVE (except F1 icon gates in consumers, not the reader).

Events — registrations vs wow_api_diff / wow_api_event_search:
- All UNGUARDED main.lua registrations (:982-993, :1001-1003, :1051-1058,
  :1072-1085) verified valid on all four flavors (batch diff).
- PLAYER_TARGET_SET_ATTACKING (main.lua:1018-1023): NOT AVAILABLE
  Retail/Forever, valid Mists/Vanilla; gate = family + IsEventValid. ✓
- PLAYER_SWING_RANGE_UPDATE (main.lua:1025): Forever-only per diff; probe-
  gated. Handler (:3706) order matches Forever payload (swingType, isInRange,
  checksRange), secret-checks before indexing; checks_range==false voids
  cache ≡ Blizzard SetOutOfRange(checksRange and not isInRange)
  (Blizzard_SwingTimer.lua:167). ✓ Cache freshness settled, not re-derived.
- START/STOP_AUTOREPEAT_SPELL (main.lua:1004-1013): probe-gated with family
  fallback; events exist on Forever too — probe governs. ✓
- UNIT_COMBAT (main.lua:1039-1044): Forever + probe + RegisterUnitEvent
  "player"; payload matches handler (:1741); amount untouched; unit/action
  secret-checked before ==. ✓
- COMBAT_LOG_EVENT_UNFILTERED (main.lua:1069-1071): only when not is_mainline.
  Index: name valid Forever/mainline but payload "(none documented)" —
  classic payload absent; handler falls back to CombatLogGetCurrentEventInfo
  (:1627), compat wrapper returns nil probe-less. Settled. LEAVE.
- swing_source engine events (:541-557) each IsEventValid-gated; payloads
  verified vs Forever event_search. LEAVE.

swing_source vs Blizzard Forever (wow_ui_read_file Blizzard_SwingTimer.lua
[forever]): :143-147 PLAYER_SWING (swingDuration, swingType) ✓ order;
PlayerSwingType 0/1/2 (wow_api_type_search) = swing_type_hands ✓;
:152-154+:327-338 WEAPON_SLOT_CHANGED restart-at-equipped ≡
on_weapon_slot_changed ✓; UNIT_ATTACK_SPEED player-filter (:160-163) ≡
RegisterUnitEvent("player") ✓; :403 EnableRangeCheck(swingType, enable) ≡
compat.lua:2030 ✓; C_SwingTimer.* Forever-only (wow_api_diff), every caller
presence-checks ✓; RANGE_UPDATE absent from engine verified correct
(display-only arm). ✓

power_bar — UnitPower(Max)/UnitPowerType/UnitHealth(Max) documented all
flavors (wow_api_diff); UnitPower AllowedWhenUntainted [forever] called with
literals. Sinks: SimpleStatusBarAPI SetValue/SetMinMaxValues
AllowedWhenTainted; SimpleFontStringAPI SetText AllowedWhenTainted
(wow_api_search [forever]). Raw values reach ONLY those sinks; comparisons go
through nil-degrading api.UnitPower. CLEAN.

cast_bar secret discipline — is_secret before compare/format at every read;
duration object untouched under pcall. ✓ except F1/F5.

Remaining compat surface (wow_api_diff batches): C_Spell.* namespaces exist
where probed; GetSpellPowerCost chain (_G → C_Spell) matches availability;
C_Item.GetItemInfo/GetItemCount/GetItemIconByID documented all flavors;
GetWeaponEnchantInfo modern C_Item table shape (wow_api_search [forever])
matches compat.lua:2542-2548 + Details normalisation, rogue prefers Details
(classes/rogue.lua:2073-2077); C_PetInfo.GetPetHappiness chain matches
availability; GetTimePreciseSec documented all flavors, conversion confined
to compat get_time ✓; C_Secrets predicate wrappers boolean-strict + pcall'd ✓;
TalentInfoQuery/TalentInfoResult fields (wow_api_type_search [forever]) match
compat.lua:1676-1692 exactly ✓ (only F4 pcall nit).

Lint (wow_lua_lint targeted files × [forever, vanilla]): compat/stance/
swing_source/power_bar/cast_bar/weave_range = 0 errors, info notes only
(onupdate-string-alloc, global-frame-name — sibling lane scope, not ranked).
main.lua: event/unknown on :1023/:1026 = documented gated-registration false
positives; CLEU warnings = documented fallback false positives; :1145
loadstring ERROR = false positive on substring "failed to load (" in a Print
— no loadstring in main.lua (grep-verified). No new lint findings here.

## UNCONFIRMED (index cannot close these)

1. Runtime presence of legacy globals marked NOT AVAILABLE (UnitAura,
   GetItemCooldown, GetTalentInfo, CombatLogGetCurrentEventInfo, IsSpellKnown)
   on Era/Titan deprecation-shim clients. Compat presence-probes every one →
   safe either way; F2 fix safe under both readings. Close via in-client dump
   or orchestrator wow-ui-source shim check.
2. F5 SetTimerDuration tainted-caller semantics — in-client Forever cast probe.
3. GetSpellBaseCooldown return shape — legacy undocumented all flavors; close
   via warcraft.wiki.gg / in-client probe if F4 taken.

## Recommended bundle for the minor bump (orchestrator owns edits)

F1 (4 sites, mechanical widening) + F2 (one probe-chain line) = user-visible
pair. F3/F4 cheap same-touch hardening. F5 probe-first, no code. Version bump
in SwedgeTimer.toc + main.lua, CHANGELOG + README sync per user order — all
orchestrator-side; this lane edited nothing outside bench/ + desks/wow-compat/.