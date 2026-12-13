# Audit 2.2.8 prep — Forever API truth + code smells — 2026-12-13

READ-ONLY lane (shell-capable). No product files written by this lane; this bench file is the only output.
Validation owner: orchestrator.

## 0. Provenance / method

- Prior art extended, not redone: `bench/audit_forever_2026-12-10.md` (Dec-APL rotation drift; §6 addendum v2.2.6 shipped),
  `bench/secret_api_matrix_2026-11-06.md` (secret-consumer matrix, findings §5 re-checked below),
  `bench/lessons.md`, tail of `desks/journal.md`. Rotation content is NOT re-audited here.
- Branch cites (all via `git -C /home/sam/wow-ui-source show/grep`, never guessed):
  - `origin/forever` = `e52e9b10ac9a` 2026-12-05 "1.60.1 (71309)" — cited as `forever:<path>:<line>`.
  - `origin/live` = `440c243e0154` 2026-12-05 "12.1.7 (71319)" — cited as `live:<path>:<line>` (used only for Retail-leak checks).
  - `origin/classic_era` / `origin/classic` checked for C_SwingTimer absence.
- Addon facts: working tree 2026-12-13, `compat.lua` 2935 lines (wc), `swing_source.lua` 568, `hud.lua` 2118, `aura_icons.lua` 1653.
- Baseline (evidence, run once by this lane): `bash tests/run.sh` → **64 steps, 0 failed, exit 0**.
  Direct `luacheck . --no-color` tail: **Total: 0 warnings / 0 errors in 114 files**.
- Version state: `SwedgeTimer.toc:6` = `"2.2.7"`, `main.lua:5` = `"2.2.7"` (in sync; 2.2.8 not yet bumped).

---

## A. FOREVER API TRUTH

### A1. Swing events — CONFIRMED

| Fact | Branch cite | Addon consumption |
|---|---|---|
| `PLAYER_SWING(swingDuration:number, swingType:PlayerSwingType)`, SynchronousEvent | `forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SwingTimerDocumentation.lua:43-51` | `swing_source.lua:296-332` `on_player_swing` (secret-probed `:299`, duration-validated `:247-258`, equipped-speed recovery `:311-322`); registered `:538`, dispatched `:556-557` |
| `PLAYER_SWING_RANGE_UPDATE(swingType, isInRange, checksRange)`; only for swing types with an active range check | `forever:.../SwingTimerDocumentation.lua:54-64` | `main.lua:923-924` probe-gated registration; handler `main.lua:3519-3525`; payload cache secret-guarded `main.lua:3468-3499`. Deliberately NOT in swing engine: `swing_source.lua:528-536`, matching Blizzard's display-only arm `forever:Interface/AddOns/Blizzard_SwingTimer/Blizzard_SwingTimer.lua:164-168` |
| `C_SwingTimer.IsTargetWithinSwingRange(swingType) -> bool?`; nil = no check possible, "Nil must not be treated as out of range" | `forever:.../SwingTimerDocumentation.lua:23-36` (nil rule `:35`) | `compat.lua:1992-2008` — pcall + secret-probe, nil preserved `:2004-2006`, exact `== true` `:2007`. Blizzard itself: `forever:.../Blizzard_SwingTimer.lua:421-422` (`isInRange == false` is the only out-of-range trigger — same polarity) |
| `C_SwingTimer.EnableRangeCheck(swingType, enable)` | `forever:.../SwingTimerDocumentation.lua:11-20` | `compat.lua:2012-2024` (pcall'd, probe-gated); armed from `main.lua:3455-3459` |
| `Enum.PlayerSwingType`: MainHand=0, OffHand=1, Ranged=2 | `forever:.../SwingTimerDocumentation.lua:71-82` | `swing_source.lua:210-231` (Enum first, numeric table fallback); `main.lua:3466` numeric table |
| Blizzard's own engine reads `PLAYER_SWING` identically (duration,type unpack) | `forever:.../Blizzard_SwingTimer.lua:143-147` | shape matches `swing_source.lua:9-17` header claim — verified, not just cited |

No drift found: payload order in addon == branch payload order in all three swing surfaces.

### A2. UNIT_COMBAT — CONFIRMED (victim-side, secret amount)

- Payload `(unitTarget, event, flagText, amount, schoolMask)` with **`amount` marked `SecretValue = true`**:
  `forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua:4169-4180` (amount `:4178`).
- Scope is the **victim** unit: Blizzard registers it unit-filtered on the frame's own unit
  (`forever:Interface/AddOns/Blizzard_UnitFrame/Mainline/PlayerFrame.lua:74` `"player"`, handler `:121-124` feeds
  `CombatFeedback_OnCombatEvent` for `arg1 == self.unit`). It cannot identify outgoing hits.
- Addon: `main.lua:937-947` FOREVER + `IsEventValid == true` gated, `RegisterUnitEvent("UNIT_COMBAT","player")` on a
  dedicated frame (AceEvent has no unit registration); handler `main.lua:1621-1641` secret-probes `unit`/`action`
  BEFORE comparing (`:1634-1637`), amount never read. Only incoming-parry haste consumes it — correct scope.
- Twist scoring correctly stays CLEU-only (UNIT_COMBAT carries no spell id); journal 2026-12-12 D3 entry matches branch truth.

### A3. UnitAura secret regime — CONFIRMED predicates; addon guards verified at call sites

Branch predicates (`forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitAuraDocumentation.lua`):

| API | Predicate | Lines |
|---|---|---|
| `C_UnitAuras.GetAuraDataByIndex` / `BySpellName` / `GetBuffDataByIndex` / `GetDebuffDataByIndex` / `GetPlayerAuraBySpellID` / `GetUnitAuraBySpellID` | `SecretWhenUnitAuraRestricted = true` | `:193, :247, :327, :361, :399, :458` |
| `C_UnitAuras.GetAuraDuration(unit, auraInstanceID) -> LuaDurationObject` | **no SecretWhen**; `RequiresUnitAuraAccess` | `:286-301` |
| `C_UnitAuras.GetAuraSlots` | **no SecretWhen**; `RequiresUnitAuraAccess` | `:304-321` |
| `C_UnitAuras.GetUnitAuraInstanceIDs` | **no SecretWhen** | `:475-491` |
| `C_UnitAuras.GetUnitAuras` | `ConditionalSecretContents = true` | `:511` |
| `UNIT_AURA` event | `SecretWhenAurasRestricted = true` | `:645-654` |

Legacy global path: `forever:Interface/AddOns/Blizzard_Deprecated/Classic/Deprecated_1_15_8.lua:5-17` defines
`UnitAura(unitToken,index,filter)` as a shim over `C_UnitAuras.GetAuraDataByIndex` (`:11`), gated by CVar
`loadDeprecationFallbacks` (`:5`) and toc `[AllowLoadGameType classic]`
(`forever:Interface/AddOns/Blizzard_Deprecated/Blizzard_Deprecated.toc:6`). Which branch compat takes on the live
Forever client (global shim vs `C_UnitAuras` elseif) is UNVERIFIED offline — see §D. Both compat branches are guarded
identically, so the answer does not change behaviour.

Addon call-site census (prod = `*.lua` + `classes/*.lua`, excluding `Libs/`, `docs/`):

- `compat.lua:1036-1081` — `api.UnitAura`: per-index `C_Secrets.ShouldUnitAuraIndexBeSecret` precheck
  (`:1023-1034`, exact-`true` only), pcall, then **whole-entry secret degrade**: any of the 10 fields secret → nil
  (`aura_entry_is_secret` `:1012-1017`, applied `:1050-1053` and `:1070-1072`). Modern branch reads
  `aura.duration` / `aura.expirationTime` / `aura.applications` numbers (`:1066-1069`) — only after the secret probe.
- `compat.lua:1091-1133` — `api.UnitAuraRaw`: same read, restricted rows passed through with 11th `restricted` flag.
  Consumers: `stance_icon.lua:376-389`, `hunter_ui.lua:2096`, `class_tools_hud.lua:902`, `classes/warrior.lua:1607`,
  `classes/shaman.lua:881-888`. Correct split: identity consumers get raw, arithmetic consumers keep nil-degrade.
- `api.UnitAura(` call sites: **21 total** (incl. 3 compat-internal scan calls at `compat.lua:1165,1226,1377`):
  warrior 5, druid 3, paladin 3, hunter_ui 2, shaman 2, hud 1, class_tools_hud 1, rogue 1.
  Bare-global `UnitAura(` outside compat: **0** (only `pcall(UnitAura,…)` inside compat `:1046`).
- `hud.lua:346` — one site, trinket proc scan; re-probes `spell_id`/`expires`/`duration` with `api.is_secret`
  before compare/cache-write (`:348-358`). No early break (40-row cap walk `:345`).
- `aura_icons.lua` — **zero aura reads by design** (`aura_icons.lua:18-20`): native `AuraContainer` rows, FOREVER gate
  `aura_icons.lua:80-94` (family + 3 globals). Its only secret probes are geometry guards (`:521-534`).
  Pinned by `tests/aura_icons_state.lua:365-369,776-777` (stubbed `C_UnitAuras` readers error if ever called).
- `api.scan_player_aura` / `api.scan_unit_aura` / `api.aura_state` call lines: **40** across
  `forever_guide.lua`, `hunter_guide.lua`, `classes/hunter.lua`, `classes/rogue.lua` (grep census). All route through
  the guarded `api.UnitAura`; `aura_state` (`compat.lua:1312-1398`) adds the tri-state (present/absent/unknown) with
  `auras_may_be_secret` (`:1407-1421`) + per-spell probe (`:1431-1448`) fallbacks.
- `C_UnitAuras.` direct use outside compat: **0** (warrior `:1516,2517` are comments only).

Which returns are secret *in ordinary Forever combat* (as opposed to documented predicates) remains UNVERIFIED —
no client run in this lane. Closing evidence in §D.

### A4. Candidates the addon does NOT use (branch-cited)

| Candidate | Branch cite | Current addon usage | Risk / value |
|---|---|---|---|
| **Combo points via `Enum.PowerType.ComboPoints`** | `forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/PowerTypeConstantsDocumentation.lua:29` (=4); `UnitPower` is `SecretWhenUnitPowerRestricted` `forever:.../UnitDocumentation.lua:2732-2746` | Literal `api.UnitPower("player", 4)`: `classes/rogue.lua:1018`, `classes/druid.lua:1699,2624`. Enum probe exists only for Energy (`classes/rogue.lua:495-498`). `api.power_may_be_secret` wrapper exists (`compat.lua:1455-1472`, probe at branch `SecretPredicateAPIDocumentation.lua:321`) | Literal 4 is branch-stable; real risk is secrecy, not the constant: compat nils a secret read (`compat.lua:885-891`) so CP fails closed to nil. Whether CP is actually secret in Forever combat is UNVERIFIED (§D). LOW value to change; parity probe is S effort |
| **`C_UnitAuras.GetUnitAuraBySpellID` / `GetPlayerAuraBySpellID` fast path** | `forever:.../UnitAuraDocumentation.lua:456-471, :397-410`, both `SecretWhenUnitAuraRestricted` | Zero direct uses. 40 scan call lines walk index 1..40 (`compat.lua:1157` cap) | Would replace walks with O(1) lookups on Forever only, but the read RAISES on restricted rows (same RequiresUnitAuraAccess failure mode compat documents at `compat.lua:1019-1022`); needs `ShouldSpellAuraBeSecret` precheck (wrapper exists `compat.lua:1431-1448`) + pcall. Name-vs-id forms differ per family (TBC names) — classic must keep ByIndex. M effort, MED value only if profiling shows scan cost |
| **`C_UnitAuras.GetAuraSlots` / `GetUnitAuraInstanceIDs` enumeration** | `forever:.../UnitAuraDocumentation.lua:304-321, :475-491` — **no SecretWhen predicate in docs** | Zero uses | Tempting (cheap enumeration) but `GetAuraSlots` still carries `RequiresUnitAuraAccess` (`:306`) and instance IDs may themselves be secret values — docs do not say. UNVERIFIED behaviour under restriction; research item before any use |
| **`C_UnitAuras.GetAuraDuration` → duration-object sink** | `forever:.../UnitAuraDocumentation.lua:286-301` (no SecretWhen, returns `LuaDurationObject`); sink `forever:.../SimpleStatusBarAPIDocumentation.lua:334` `SetTimerDuration` | Zero uses. Aura rows already native (`aura_icons.lua:18-20`); trinket proc timing reads numbers (`hud.lua:346-359`) | Superseded for rows. For the trinket countdown a number is still required for text — object sink does not help. SKIP unless a numeric-free aura bar is designed |
| **GCD via `C_Spell.GetSpellCooldownDuration(spell, ignoreGCD)`** | `forever:Interface/AddOns/Blizzard_APIDocumentationGenerated/SpellDocumentation.lua:327-342` (no SecretWhen; `ignoreGCD` arg `:336`; GCD carried when false) | **Already shipped**: numeric fallback `compat.lua:394-440` (only when `HasSecretValues() == false` `:399-402`, gated `st.is_mainline` `:491`); opaque passthrough `compat.lua:593-613` (FOREVER-only `:594`); consumers `LibGlobalCooldown.lua:230-246`, `hud.lua:1433,1445,1617-1621`, `bars.lua:1730,1755-1770`, `class_tools_hud.lua:453,538-541,1070,1132,1194`, `utility_hud.lua:379,851-853`; GCD probe spell 61304 on mainline (`compat.lua:122-125`) | Residual gap is NOT the API: the five per-class `hud_ability_cooldown` providers never set `restricted`, so the hud object path (`hud.lua:1610`) is unreachable from those slots — §B2 / fix P2-1 |
| **`C_Secrets.GetSpellCooldownSecrecy` / `GetPowerTypeSecrecy` / `HasSecretRestrictions`** | `forever:.../SecretPredicateAPIDocumentation.lua:77-91, :29-43, :93-101` | Addon uses only `Should*` probes (`compat.lua:368,1407-1499`) | Base-secrecy levels could pre-select the object path without a failed read. Marginal gain over current probe+fallback chain. P3 |
| **`C_Spell.GetSpellCooldown` direct** | `forever:.../SpellDocumentation.lua:309-324` (`SecretWhenCooldownsRestricted` `:312`, returns `SpellCooldownInfo` table `:323`) | Via compat only (`compat.lua:469-484`); bare-global uses: `LibGlobalCooldown.lua` (2), `hunter_window.lua` (1), `main.lua` (1) — all inside compat-routed libs/locals, spot-checked | No change needed; compat already secret-probes every field (`compat.lua:379-382,473-475`) |

### A5. Other-client breakage risk — family gates

**L1 (P1-verify) — `C_SwingTimer` presence forces FOREVER, unconditionally.**
`compat.lua:99-108`: `if rawget(_G,"C_SwingTimer") ~= nil then family = "FOREVER"` runs **before** the
RETAIL/UNKNOWN-corroborated camelot check below it, and overrides even an explicit `WOW_PROJECT_MAINLINE` family.
Branch evidence that this is live-fire on Retail-shape clients:

- `live:Interface/AddOns/Blizzard_SwingTimer/Blizzard_SwingTimer.lua:83-87` registers `PLAYER_SWING`, `:142` handles it,
  `:400` calls `C_SwingTimer.EnableRangeCheck`, `:418` calls `IsTargetWithinSwingRange` — the namespace and event exist
  in the live client code (12.1.7).
- Mitigant: `live:.../Blizzard_SwingTimer.toc:2` is `## AllowLoadGameType: camelot` (same on `forever:` toc), so Blizzard's
  addon does not load on Retail. But C++-registered namespaces (`C_Spell` pattern) typically exist from client boot
  independent of Blizzard addon load — whether `C_SwingTimer` global is non-nil at SwedgeTimer load time on Retail is
  **UNVERIFIED offline** (§D closing probe is one `/run`).
- If it is non-nil on Retail: family=FOREVER → `swing_source.available` (`swing_source.lua:72`: family FOREVER +
  `IsEventValid("PLAYER_SWING")`, true on live per above) → `main.lua:42-52` selects `forever-source` because the
  vendored lib is gate-nilled on Retail (`main.lua:18-21`, `swing_lib_gate.lua` classic-line check) → Retail silently
  gets the Forever swing engine, Forever HUD slots (`hud.lua:229,655`), and FOREVER-gated duration-object paths
  (`compat.lua:594`). No test pins Retail+C_SwingTimer (grep tests: 0 hits for `C_SwingTimer` in smoke/swing suites).
  `origin/classic_era` and `origin/classic` have no `Blizzard_SwingTimer` at all (ls-tree/grep empty) — classic safe today.

**L2 (P3, policy inconsistency)** — numeric duration-object fallback gated `st.is_mainline`
(`compat.lua:491`, Retail+Forever) while the opaque passthrough is FOREVER-only (`compat.lua:594`). The numeric path
only trusts `HasSecretValues() == false` (`:399-402`) so it cannot leak a secret number, but Retail behaviour of this
path has never been exercised. Either document Retail intent or align gates.

**Verified-safe gates (no leak found):**

- `swing_lib_gate.lua` — classic-line = WOW_PROJECT_CLASSIC/BC/WRATH only; interface fallback explicitly excludes
  `>=16000` (Forever) from Era. `swing_lib_gate_release.lua` removes the stub; `main.lua:18-21` treats a tagged stub
  as absent. TOC order pinned `SwedgeTimer.toc:19-21,26-27`.
- `aura_icons.lua:80-94` — FOREVER + 3 container globals; inert elsewhere (also `options_visible()` `:105-107`).
- UNIT_COMBAT registration `main.lua:937-947` — FOREVER + probe + `RegisterUnitEvent` existence, triple-gated.
- `PLAYER_SWING_RANGE_UPDATE` `main.lua:923-924` — probe-gated only (no family gate); safe iff the event is invalid
  on classic clients. `C_EventUtils.IsEventValid` presence on classic_era is UNVERIFIED here; if absent the condition
  short-circuits false (`main.lua:923` requires the table) — safe either way.
- `hud.lua:803-806` — CLEU registration requires `not st.is_mainline` AND probe; Forever/Retail cannot arm it.
- `compat.lua:2284-2286` — `cleu_supported` excludes mainline-code families.

**Secret-matrix DC items re-checked (2026-11-09 matrix §4):**

- DC1 `hud.lua:142,433` — rawget `UnitGUID` still called bare; result compared at `:434` without an `is_secret`
  probe (dest_guid IS probed `:428-432`). Self-GUID secret is theoretical; still open. → fix list P2-2.
- DC2 `forever_guide.lua:574-575` — `or rawget(_G,"UnitHealth")` fallbacks remain but arithmetic is now guarded by
  `canaccessvalue` (`:583-596`). Fixed in substance; residual only where `canaccessvalue` itself is absent.
- DC3 `classes/paladin.lua:1008` — now `api.UnitGUID("player")`. FIXED.
- DC4 `classes/paladin.lua:2590-2599` — bare `UnitCreatureType` with local `is_secret` guard; correct behaviour,
  still a duplicate of compat's wrapper. → P3 dedupe.
- Prior P2 (`compat.GetSpellInfo` raw passthrough): still raw on the classic-global branch
  (`compat.lua:189-192`, `api.GetSpellInfo = GetSpellInfo` unpcall'd). No `GetSpellInfo` global found in Forever's
  deprecated-mainline files (grep empty), so Forever takes the pcall'd `C_Spell` branch (`:202-208`). Residual risk
  is a future shim-bearing mainline client. → P3 hardening.

---

## B. CODE SMELLS SWEEP (non-Libs, non-docs/swedge)

### B1. Largest files (wc -l, root + classes = 109,649 lines)

| Lines | File |
|---|---|
| 8,636 | `option_tables.lua` |
| 8,206 | `practice_ui.lua` |
| 7,248 | `classes/warrior.lua` |
| 7,232 | `classes/paladin.lua` |
| 6,507 | `classes/hunter.lua` |
| 5,858 | `classes/shaman.lua` |
| 5,605 | `classes/druid.lua` |
| 4,307 | `main.lua` |
| 4,074 | `practice.lua` |
| 4,061 | `classes/rogue.lua` |
| 2,935 | `compat.lua` |
| 2,680 | `dashboard.lua` |
| 2,620 | `rogue_guide.lua` |
| 2,290 | `bars.lua` |
| 2,273 | `hunter_ui.lua` |

### B2. Largest functions + duplication hotspots

Method: next-top-level-function boundary scan (nested helpers inflate spans; treat as outlier signal, not exact
control-flow size). Top spans: `config_presets.lua:26` `get_default_class_color` ~2,071 (the defaults data tables live
in this span — data, not logic); `option_tables.lua:3105` PALADIN opts ~1,545; `option_tables.lua:753`
`generate_top_level_options_table` ~1,196; per-class `gather_guide_inputs` — paladin `:3434` ~815, shaman `:3217` ~802,
druid `:2567` ~632, hunter `:3504` ~608, rogue `:1001` ~426; per-class opts builders 586–768; evaluators
`nextaction.lua:462` ~551, `druid_guide.lua:1100` ~501.

Duplication (brief hypothesis `run_guarded` copies: **refuted** — 0 definitions; central `st.guard.run` exists,
used e.g. `main.lua:1383,2315,3514,4275`, `stance_icon.lua:579`):

- **`hud_ability_cooldown` ×5 local copies**: `classes/druid.lua:3395`, `classes/hunter.lua:4166`,
  `classes/paladin.lua:4297`, `classes/shaman.lua:4112`, `classes/warrior.lua:5298`. None set a restricted flag
  (grep of each body: `restricted` absent in all five). Druid reads classic 2 values and returns `0, fallback`
  (`:3397-3412`) → restricted reads render READY. Paladin routes cs/judgement/consecration/exorcism through the
  restricted-aware helper but folds its nil to ready (`:4306-4330`: `or 999`→0, `or 0`). This is secret-matrix
  finding #1 (2026-11-09 §5) — **still open**, now with the hud object sink (`hud.lua:1610-1626`) unreachable from
  these providers because no `restricted`/object state is ever produced.
- **Guide cooldown helpers ×5**: `classes/druid.lua:2310` `guide_cooldown_remaining`, `classes/hunter.lua:2961`
  `get_guide_cooldown`, `classes/paladin.lua:2517` `get_guide_cooldown_remaining`, `classes/shaman.lua:2987,3013`,
  `classes/warrior.lua:3781` (nested). Same shape, divergent restricted handling per class.
- HUD provider shape is otherwise consolidated (`hud.lua` paint + `forever_guide.get_hud_state`).

### B3. Dead code (spot-check method, NOT exhaustive)

Census: 369 `ST.*` methods defined; 33 with zero prod references (name-count method). 30 are event/callback handlers
dispatched by name (`ST.callback_event_handler` `main.lua:1648`, AceEvent) — not dead. Confirmed-dead candidates:

- `bars.lua:1024` `ST:configure_gcd_underlay` — sole occurrence repo-wide (prod+tests grep = definition only).
- `main.lua:246` `ST:is_value_in_array` — no prod caller; only a same-named stub inside `tests/smoke.lua:1137`.
- `main.lua:4170-4174` — empty `ST:test1()` registered as slash command `"test1"`. Live debug surface in prod.
- Checked alive despite zero direct refs: `ST:SWING_TIMER_DELTA` (`main.lua:1880`) — vendored lib fires it
  (`Libs/LibClassicSwingTimerAPI/LibClassicSwingTimerAPI.lua:117,871`), main registers it (`main.lua:1186`).

### B4. TODO/FIXME/XXX

**0** occurrences in root + `classes/` `*.lua` (grep census). Repo discipline is comment-driven instead; no marker debt.

### B5. Options keys defined but never read (sample method)

Method: 526 preset keys regex-extracted from `config_presets.lua`; literal-name search in prod excluding
presets/options/dashboard → 111 keys with no literal consumer. **Inflated** by dynamic consumption:
`hud_forever_show_*` keys are built by prefix concat (`hud.lua:758`), `hud_show_*` via slot tables
(`option_tables.lua:5373` etc.). Hard sample hits (zero hits anywhere outside presets, options included):

- `bar_x_offset` — `config_presets.lua:954,1261,1750`; no other reference in tree.
- `force_show_in_combat` — `config_presets.lua:831`; no other reference in tree.

`arms_sod` (`option_tables.lua:5413`), `bear_guard` (`option_tables.lua:6758`) appear only as option labels —
likely template ids consumed via rotation-template tables; UNVERIFIED, listed for the options pass to confirm.
Full 111-key literal list is method-noise; do not action it wholesale.

### B6. Tests registration, luacheck, line endings

- `tests/*.lua` on disk: **62**. Registered unique in `tests/run.sh`: **62**. Unregistered: **0**. Missing on disk: 0.
  Steps = 63 `run` lines (62 suites + syntax) + 1 luacheck step = **64** — matches baseline output exactly.
- luacheck: **0 warnings / 0 errors in 114 files** (run.sh step and direct run agree).
- Line endings: python byte census over all root + `classes/` `*.lua` — **CRLF count 0 in every file** (LF only);
  `file` agrees (no CRLF markers on top modules). No mix to fix.

### B7. Working tree state (context only — nothing committed/stashed/reverted by this lane)

- `git status --short | wc -l` = **65**; `grep -c '^ M'` = 44 modified; `grep -c '^??'` = 23 untracked
  (44+23=67 ≠ 65 — discrepancy UNVERIFIED; possible concurrent orchestrator edits during audit. HEAD `6890ccb`
  2026-12-11, so all 2026-12-12/13 journal work is uncommitted.)
- Modified product files (names only): `.wowluarc.json`, `CHANGELOG.md`, `LibGlobalCooldown.lua`,
  `Libs/LibAnimate/lib.xml`, `Logo.png`, `Logo.tga`, `README.md`, `SwedgeTimer.toc`, `bars.lua`,
  `class_tools_hud.lua`, `classes/shaman.lua`, `classes/warrior.lua`, `compat.lua`, `config.lua`,
  `config_presets.lua`, `dashboard.lua`, `desks/journal.md`, `diag.lua`, `forever_guide.lua`, `hunter_ui.lua`,
  `main.lua`, `option_tables.lua`, `swing_source.lua`, `utility_hud.lua` (+ 18 `tests/*_state.lua` files,
  `.agent-teams/retired-members.json`).
- Untracked includes operator-placed `Libs/LibRangeCheck-3.0/`, `Libs/RGX-Framework/`, Lato fonts (journal
  2026-12-13 font-guard note applies — fonts on disk in repo, may be absent in client copy).

---

## C. Ranked v2.2.8 fix list

| # | Pri | Size | Fix | Evidence |
|---|---|---|---|---|
| 1 | P1 | S | **Family probe**: `C_SwingTimer` presence alone must not force FOREVER. Require corroboration (project/interface, like the existing second branch `compat.lua:103-108`) or scope the override to RETAIL/UNKNOWN. Add smoke pin: Retail + `C_SwingTimer` present → RETAIL | `compat.lua:99-108`; `live:.../Blizzard_SwingTimer.lua:83-87,400,418`; `swing_source.lua:72`; `main.lua:42-52` |
| 2 | P1 | S (operator) | **In-client Forever proof** before claiming 2.2.8 Forever-ready: run the open matrix (HU-39/41/42, U1/U2 from prior audit). One session closes §D items 1–4 | `bench/audit_forever_2026-12-10.md:35-36,122-125`; journal sea-trial open entries |
| 3 | P2 | M | **Restricted flag through `hud_ability_cooldown` ×5**: route via `api.get_cooldown_remaining`, propagate `restricted` into provider state so `hud.lua:1610` object path paints instead of ready-swipes; paladin nil→999 fold removed | `classes/druid.lua:3395-3413`, `classes/paladin.lua:4306-4330`, hunter/shaman/warrior copies; secret-matrix §5 #1 still open |
| 4 | P2 | S | `hud.lua:433` bare `unit_guid("player")` → `api.UnitGUID` (nil already lands on the `:434` early return) | `hud.lua:142,433-434`; matrix DC1 |
| 5 | P2 | S | Combo-point probe parity: resolve CP type via Enum like Energy (`classes/rogue.lua:498` pattern) at `classes/rogue.lua:1018`, `classes/druid.lua:1699,2624`; confirm gather flags `power_may_be_secret(4)` unknown in Forever | `forever:.../PowerTypeConstantsDocumentation.lua:29`; `compat.lua:885-891,1455-1472` |
| 6 | P3 | S | Remove/rewire dead surface: `bars.lua:1024` `configure_gcd_underlay`, `main.lua:246` `is_value_in_array`, `main.lua:4170-4174` empty `/test1` | §B3 spot-checks |
| 7 | P3 | S | Paladin `read_creature_type` (`classes/paladin.lua:2590-2599`) → `api.UnitCreatureType` (behaviour identical, one implementation) | matrix DC4 still open |
| 8 | P3 | S | Wrap classic-branch `GetSpellInfo` passthrough in pcall+secret guard for parity with the `C_Spell` branch | `compat.lua:189-208` |
| 9 | P3 | S | Decide `bar_x_offset` / `force_show_in_combat`: wire or delete defaults (nil-safe toggle rule applies if wired) | `config_presets.lua:831,954` |
| 10 | P3 | M | Evaluate `GetUnitAuraBySpellID` Forever fast-path (40 scan lines) — only with in-client restricted proof it cannot raise past the precheck | `forever:.../UnitAuraDocumentation.lua:456-471`; `compat.lua:1019-1034,1431-1448` |
| 11 | P3 | L | `option_tables.lua` (8,636) / `practice_ui.lua` (8,206) splits — NOT 2.2.8 scope; noted for planning only | §B1 |

Items 6–9 are housekeeping; none block a Forever session. Items 1–2 gate the "other clients unbroken" claim.

---

## D. UNVERIFIED (closing evidence required)

| # | Question | Why open | Closing evidence |
|---|---|---|---|
| 1 | Is `C_SwingTimer` non-nil at addon load on Retail (live 12.1.7)? | Branch lua uses it; toc gates Blizzard addon to camelot; C++ namespace timing unknowable offline | Retail in-client: `/run print(C_SwingTimer)` + `print(WOW_PROJECT_ID)`; then smoke pin per fix #1 |
| 2 | Which compat aura branch runs on Forever (deprecated global shim vs `C_UnitAuras`)? | Depends on `loadDeprecationFallbacks` CVar + game-type load of `Deprecated_1_15_8.lua` | Forever in-client: `/run print(UnitAura ~= nil, GetCVarBool("loadDeprecationFallbacks"))` |
| 3 | Which aura/power/cooldown returns are actually secret in ordinary Forever combat? | Docs give predicates, not the live regime | `/run print(C_Secrets.ShouldAurasBeSecret(), C_Secrets.ShouldUnitPowerBeSecret("player",4), C_Secrets.ShouldSpellCooldownBeSecret(20271))` in/out of combat |
| 4 | Does `SetCooldownFromDurationObject` (`hud.lua:1620-1621`) accept the opaque object taint-free in restricted combat? (prior U1) | pcall proves no-throw, not taint acceptance | In-client: enable a Forever HUD slot in restricted combat; BugSack must stay silent; `/st diag` receipt |
| 5 | `GetAuraSlots`/`GetUnitAuraInstanceIDs` behaviour under restriction (raise? secret IDs?) | Docs show no SecretWhen but carry `RequiresUnitAuraAccess` | In-client probe on a restricted target aura before any adoption |
| 6 | AuraData field-level secrecy (is `duration` secret while `spellId` readable?) | Struct definition not in generated docs excerpt; compat assumes whole-entry | In-client: read one restricted `GetAuraDataByIndex` row field-by-field under pcall |
| 7 | `arms_sod` / `bear_guard` template-id consumption | Literal census cannot see template-table dispatch | Options-pass owner confirms or drops |
| 8 | git status count mismatch (65 vs 44+23) | Tree may have been edited concurrently during audit | Orchestrator re-run `git status --short | wc -l` at reconcile |

## E. Limitations

- No game client run; every runtime-regime claim above is tagged UNVERIFIED with its probe.
- Function-length ranking is a boundary-scan approximation (§B2 method note), not a call-graph measure.
- Dead-code and options-key results are spot-check/sample censuses per brief — explicitly not exhaustive.
- Rotation/APL content, in-client matrices V-1…V-10, and RGX/LRC verdicts are owned by prior bench files and the
  orchestrator; this audit extends them and does not-govern them.
