# Audit 2.2.8 — Retail C_SwingTimer verdict — 2026-12-13

READ-ONLY verdict lane. No product files written; this bench file is the only output.
Question put to test (operator assertion): *"retail doesnt have that api"* — i.e. the
`C_SwingTimer` namespace does not exist on Retail at addon load, so the unconditional
probe at `compat.lua:99-108` cannot leak FOREVER classification onto Retail.
Prior lane: `bench/audit228_forever_smells_2026-12-13.md` §A5 L1 (P1-verify, UNVERIFIED).

All branch cites are `git -C /home/sam/wow-ui-source show/grep/ls-tree <branch>:<path>:<line>`.
Branch heads used:
`origin/live` = `440c243e0154` 2026-12-05 "12.1.7 (71319)";
`origin/forever` = `e52e9b10ac9a` 2026-12-05 "1.60.1 (71309)";
`origin/ptr` = `81c2cff54` 2026-12-01 "12.1.7 (71238)";
`origin/ptr2` = `74ed16a85` 2026-12-03 "12.2.0 (71269)".

---

## VERDICT: CONFIRMED-ABSENT (evidence-weighted, shipped-build registry evidence)

Retail (live 12.1.7 build 71319, and PTR 71238 / 12.2.0-PTR 71269) ships **no
`C_SwingTimer` system**: its generated API registry contains no `C_SwingTimer`
namespace, no `EnableRangeCheck`/`IsTargetWithinSwingRange` functions, and no
`PLAYER_SWING`/`PLAYER_SWING_RANGE_UPDATE` events — only the shared
`Enum.PlayerSwingType` enumeration table. The operator assertion holds for every
Retail build that exists today. The `compat.lua:101` probe cannot fire on Retail
as shipped; the leak L1 feared is not live-fire.

Caveat stated plainly (see §1.3 reasoning): this is registry evidence from the
extracted clients, not a Retail runtime capture. No public runtime probe of
Retail `C_SwingTimer` was found in the web search (§2). The verdict is
CONFIRMED-ABSENT rather than STILL-UNVERIFIED because the live doc file is not
merely *absent* — it exists on Retail in deliberately stripped form (§1.1), the
Blizzard Lua consumer is game-type gated to camelot on the same build (§1.2),
and the wiki's per-flavor classification independently lists all four names as
forever-exclusive (§2). A present-but-undocumented C++ registration on Retail
would contradict all three.

Recommended hardening despite the absent verdict: §4.

---

## 1. BRANCH LEG

### 1.0 Trap avoided: local `live` is stale — use `origin/live`

`git rev-parse live origin/live` → local `live` =
`4e3cbb8c5609` 2026-09-12 "12.1.0 (69814)"; `origin/live` =
`440c243e0154` 2026-12-05 "12.1.7 (71319)". Local `live` is an ancestor of
`origin/live`, 15 commits behind, 0 ahead (`merge-base --is-ancestor live
origin/live` true). On stale local `live`, `git grep -l C_SwingTimer live`
returns **empty** and neither `Blizzard_SwingTimer/` nor
`SwingTimerDocumentation.lua` exists — because the whole swing-timer feature
entered the Retail extract only on 2026-12-01 (build 71138, §1.1). Any answer
built on local `live` alone would be answering for 12.1.0, not current Retail.
All Retail claims below use `origin/live` (12.1.7), cross-checked on
`origin/ptr`/`origin/ptr2`.

### 1.1 The generated doc: present on BOTH, stripped on Retail, full on Forever

`Interface/AddOns/Blizzard_APIDocumentationGenerated/SwingTimerDocumentation.lua`:

- **origin/live (Retail 71319): file exists, 25 lines, enum-table only.** It
  opens `local SwingTimer = {` (:1) with **no** `Name`/`Type = "System"`/
  `Namespace = "C_SwingTimer"` header, **no Functions, no Events** — only
  `Tables = { { Name = "PlayerSwingType", Type = "Enumeration", NumValues = 3,
  MinValue = 0, MaxValue = 2, Fields = { MainHand=0, OffHand=1, Ranged=2 } } }`
  (:4-19), empty `Predicates` (:21-23), `APIDocumentation:AddDocumentationTable(SwingTimer);` (:26).
  `grep C_SwingTimer` on this file: **NONE**.
- **origin/forever (71309): file exists, 89 lines, full system.** `:3`
  `Name = "SwingTimer"`, `:4` `Type = "System"`, `:5` `Namespace = "C_SwingTimer"`,
  `:6` `Environment = "All"`; Functions `EnableRangeCheck` (:11-21) and
  `IsTargetWithinSwingRange` (:23-37); Events `PLAYER_SWING` (:43-51) and
  `PLAYER_SWING_RANGE_UPDATE` (:54-65); same `PlayerSwingType` table (:68-83).
- Diff live↔forever is exactly the System/Functions/Events block (:3-66 on
  forever); the Tables block is byte-identical.

Cross-build / cross-flavor census (`git grep -l C_SwingTimer <branch> -- Interface/`):

| branch | hits | doc file | Blizzard_SwingTimer addon |
|---|---|---|---|
| `origin/live` 12.1.7 (71319) | 1 file: `Blizzard_SwingTimer.lua` only | stripped enum-only | present, camelot-gated (§1.2) |
| `origin/ptr` 12.1.7 (71238) | — | stripped enum-only (grep Namespace/EnableRangeCheck: none) | present, camelot-gated |
| `origin/ptr2` 12.2.0 (71269) | — | stripped enum-only (grep: no Namespace/functions/events) | folder absent in this extract |
| `origin/forever` 1.60.1 (71309) | 2 files: doc + `Blizzard_SwingTimer.lua` (4 `C_SwingTimer` lines vs 2 on live) | full system | present, camelot-gated |
| local `live` 12.1.0 (69814) | 0 | absent | absent |
| `origin/classic_era` 1.15.9, `origin/classic` 5.5.4, `origin/classic_titan` 3.80.2 | 0 (`git grep -l` empty, incl. `PlayerSwingType` grep empty on classic_era) | absent | absent |

Timeline: doc first added on forever at `f0da0a917` 2026-09-16 "1.60.1 (69876)";
first added on the live lineage at `24eddc041` 2026-12-01 "12.1.7 (71138)" —
already stripped in its first Retail commit, and `Blizzard_SwingTimer.toc`
created in that same commit with the camelot gate (below). The feature entered
the shared mainline codebase in Dec 2026 and was camelot-gated from its first
Retail-side commit; it was never documented as a Retail system in any build.

Uniqueness check (supports that stripping is meaningful, not routine):
scanning every `*Documentation.lua` present on both `origin/live` and
`origin/forever`, exactly **1** file has a `Namespace = "C_…"` on forever but
none on live: `SwingTimerDocumentation.lua`. Reverse direction: 7 Retail doc
files are entirely absent on forever (e.g. `LegacySystemDocumentation.lua`,
`WoWHackAppearanceDocumentation.lua`, `WoWHackCharacterStatsDocumentation.lua`)
and none is Namespace-stripped-but-present the other way in the scanned set.
Per-product generated-registry variance is systematic; SwingTimer is the only
forever-system/Retail-stripped case, and its enum survives on Retail because
`Enum.PlayerSwingType` is referenced by other live-extract code
(`origin/live:Interface/AddOns/Blizzard_Gamepad/UI/Reticle/GamepadReticle.lua:107`
`if type == Enum.PlayerSwingType.OffHand then`, inside a `PLAYER_SWING` handler
:102-104 — that addon is itself camelot-gated on live, §1.2 note).

### 1.2 Blizzard's own Lua consumer: camelot-gated on Retail too

`origin/live:Interface/AddOns/Blizzard_SwingTimer/Blizzard_SwingTimer.toc:2`
(identical on `origin/forever` and `origin/ptr`):

```
## Title: Blizzard_SwingTimer
## AllowLoadGameType: camelot
```

Call sites re-verified on `origin/live:.../Blizzard_SwingTimer.lua` (prior lane
cites confirmed):
`:83-84` `if not self:IsEventRegistered("PLAYER_SWING") then self:RegisterEvent("PLAYER_SWING")`,
`:142-145` `if event == "PLAYER_SWING" then local swingDuration, swingType = ...`,
`:400` `C_SwingTimer.EnableRangeCheck(self.swingType, shouldCheckRange)`,
`:418` `local isInRange = C_SwingTimer.IsTargetWithinSwingRange(self.swingType)`,
`:419` `self:SetOutOfRange(isInRange == false)`.
The Lua file is near-identical live↔forever (diff: forever adds
`"UNIT_INVENTORY_CHANGED"` to the shared-event list and its handler branch).
8 addons on `origin/live` carry `## AllowLoadGameType: camelot` (incl.
`Blizzard_Gamepad.toc:5`, `Blizzard_LegacySystem`, `Blizzard_Statistics`,
`Blizzard_SwingTimer`) — dormant camelot feature code ships inside the Retail
extract but does not load under the Retail game type. This was the prior lane's
mitigant and it is real, but on its own it left the C++ question open (addons
not loading ≠ namespace unregistered) — hence §1.3.

### 1.3 What generates APIDocumentationGenerated, and why stripped ≠ merely undocumented

What is visible in the extract: `Blizzard_APIDocumentationGenerated.toc` is
titled `## Title: Blizzard API Documentation Generated`, `## LoadOnDemand: 1`,
`## Dependencies: Blizzard_APIDocumentation`; each generated file is a data
table handed to `APIDocumentation:AddDocumentationTable(...)`, whose loader
(`origin/live:Interface/AddOns/Blizzard_APIDocumentation/SystemsAPIMixin.lua:11-13,34-66`)
renders `Namespace`, Functions and Events straight from that table. No generator
script ships in the Interface extract (searched `origin/live` tree: the
generation step is a Blizzard build-time step, not present here — stated as a
gap, not papered over).

Reasoning, explicit: (a) the same filename has *different content per client
product* (§1.1), so the file content is a per-build snapshot, not a shared
source file; (b) "Generated" files are by construction emitted from the
client's registered API metadata — the table fields (`Namespace`, per-function
`SecretArguments = "AllowedWhenUntainted"`, event `SynchronousEvent`, typed
payloads) are registration metadata, not hand-written prose; (c) on Retail the
generator emitted the enum table but withheld the entire System block
(Namespace, both functions, both events), while on Forever it emitted all of
it, and on classic flavors it emitted nothing. The parsimonious reading is that
the Retail product's API registry contains the `PlayerSwingType` enumeration
but no `C_SwingTimer` system. The residual theoretical gap — docs filtered by
game type while C++ registration is unconditional — would require Blizzard to
register a camelot-only feature's functions in the Retail binary, exclude them
from Retail's own generated registry, gate its only Lua consumer to camelot,
and (per §2) have the wiki classify all four names forever-exclusive. No
evidence supports that combination; §2's independent classification closes it
evidence-weighted. Absolute runtime proof would be one Retail-process probe
(`/run print(C_SwingTimer)` on a 12.1.7 client); none was found in any public
source searched, and none is needed to act on this verdict — see §4 for the
cheap hardening that also covers the residual.

## 2. WEB LEG

`https://warcraft.wiki.gg/wiki/API_C_SwingTimer` → 404 (no namespace landing
page; pages are per-function/per-event). Fetched pages, Game Types infobox in
each case lists **forever only** (icon `1.60.1 (70938)` linking
`repo:Ketho/wow-ui-source-forever`, no Retail/classic game type):

- `https://warcraft.wiki.gg/wiki/API:C_SwingTimer.EnableRangeCheck` — infobox:
  "Game Types … [forever] … 1.60.1 (70938)"; body signature
  `C_SwingTimer.EnableRangeCheck(swingType, enable)`.
- `https://warcraft.wiki.gg/wiki/API:C_SwingTimer.IsTargetWithinSwingRange` —
  same forever-only infobox; returns documented `boolean?` with the nil rule.
- `https://warcraft.wiki.gg/wiki/Event:PLAYER_SWING` — "Game Types … forever";
  "System: SwingTimer"; payload `swingDuration, swingType`; categories include
  "Exclusive API/forever".
- `https://warcraft.wiki.gg/wiki/Event:PLAYER_SWING_RANGE_UPDATE` — "Game Types
  forever"; payload `swingType, isInRange, checksRange`.
- `https://warcraft.wiki.gg/wiki/Category:Exclusive_API/forever` — "The following
  7 pages are in this category, out of 7 total"; search-indexed members include
  `API:C SwingTimer.EnableRangeCheck`, `API:C SwingTimer.IsTargetWithinSwingRange`,
  `Event:PLAYER SWING`, `Event:PLAYER SWING RANGE UPDATE` (plus e.g.
  `C PvP.GetPVPSeasonRewardAchievementID`, `SETTINGS_HEADER_TEXT_UPDATE`).

Disclosure on independence: the wiki Game Types infoboxes link to per-flavor
wow-ui-source repos (Ketho) — the classification is *derived from the same
client extracts* as §1, curated by the wiki bot/community. It is therefore
corroboration of the extract reading (§1.1 stripped-on-Retail), not a fully
independent witness, and this file does not double-count it as one. Its value:
the forever-exclusive categorization is the community's settled reading of
those extracts, and no Retail/PTR/classic source page exists for any of the
four names. Searches for a Retail runtime capture (`"C_SwingTimer" retail`,
`print(C_SwingTimer)`, wago.tools) found only Forever addons using the API
(e.g. FourEverSwingTimer/Super Swing Timer changelogs describing Forever
probes) and the wiki/github results above; wago.tools returned no
`C_SwingTimer` API page (builds-API noise only). No contradicting evidence.

## 3. REPO STATE — what the addon assumes today, and the exact risk

Current detection, `compat.lua:64-67,80-83,99-108`:

```lua
elseif project_id == WOW_PROJECT_MAINLINE then
    family = "RETAIL"
...
if major == 1 and interface_number >= 16000 then
    family = "FOREVER"          -- :80-83, UNKNOWN bucket only (:78)
...
-- WoW Forever / Camelot probe: if C_SwingTimer is exposed or Camelot project matches,
-- this client is FOREVER, never Retail, Era, or Unknown.
if rawget(_G, "C_SwingTimer") ~= nil then
    family = "FOREVER"
elseif (family == "RETAIL" or family == "UNKNOWN") then
    local camelot_id = WOW_PROJECT_CAMELOT or 18
    if project_id ~= nil and project_id == camelot_id then
        family = "FOREVER"
    end
end
```

Assumption today: namespace presence alone is sufficient Forever evidence, and
it overrides even an explicit `WOW_PROJECT_MAINLINE` → RETAIL result (:64-65 is
unconditionally overwritten at :101-102). Note the probe's incremental value is
near-zero for genuine Forever clients: they already resolve FOREVER via project
id (:66-67) or the 16001 interface bucket (:80-83) before :101 runs. The probe
only ever *changes* a non-FOREVER verdict — i.e. its only live effect would be
the dangerous direction.

If the namespace existed on Retail (hypothetical; §1-2 say it does not in any
shipped build): family=FOREVER → `swing_source.available`
(`swing_source.lua:72` `(st.family == "FOREVER" or rawget(_G,"C_SwingTimer") ~= nil)
and is_event_valid("PLAYER_SWING")`, probe `swing_source.lua:65-70`) →
`main.lua:45-48` selects `forever-source` because the vendored lib is
gate-nilled on Retail (`main.lua:18-21` tagged-stub check; `swing_lib_gate.lua`
classic-line gate) → Retail silently gets the Forever swing engine, FOREVER
HUD surfaces (`hud.lua:229,655`) and FOREVER-gated duration-object paths
(`compat.lua:594`), and loses the Retail inert-standin + one-time notice path
(`main.lua:18-21` comment, `make_swing_stub`). `st.is_mainline` is unaffected
either way (`compat.lua:116` RETAIL-or-FOREVER), so GCD probe spell and
`cleu_supported` would not change. Companion OR-sites that would also arm on a
hypothetical Retail namespace: `main.lua:3705`
(`apply_blizzard_swing_timer_visibility` gate), `option_tables.lua:1188`
(visibility predicate). No test pins Retail+`C_SwingTimer` (tests grep:
4 comment hits in `weave_bar_state.lua:377,409`, `bars_state.lua:1542`,
`hunter_state.lua:7575`; zero in smoke/family suites).

If the namespace is absent on Retail (verdict): probe never fires there,
RETAIL stands, `swing_source.available` false, inert standin + notice as
designed. Current risk on shipped Retail builds: **none from this probe**.
Residual risk is future-facing only: the swing-timer code already sits dormant
in the Retail extract (§1.2) — a future Retail build flipping its game-type
gate would make the namespace appear under `WOW_PROJECT_MAINLINE`, and :101
would then misclassify silently. That is a one-line hardening, §4.

## 4. RECOMMENDATION (operator decides): add corroboration as cheap hardening

Despite CONFIRMED-ABSENT, recommend corroborating the probe — cost is one
line, benefit is immunity to the future-flip scenario and removal of the only
single-global override of an explicit project-id verdict. Exact shape
(in-scope locals at :101: `project_id` :52, `interface_number` :44;
`major` :79 is if-scoped and unavailable, `camelot_id` :104 is branch-scoped):

```lua
if rawget(_G, "C_SwingTimer") ~= nil and (project_id == (WOW_PROJECT_CAMELOT or 18) or (interface_number ~= nil and interface_number >= 16000)) then
```

i.e. replace the condition at `compat.lua:101` only. Genuine Forever clients
satisfy it via project 18 or interface 16001 (already FOREVER at :66-67/:80-83,
so no behavior change there); a future Retail namespace under MAINLINE no
longer overrides. Companion OR-sites (`swing_source.lua:72`, `main.lua:3705`,
`option_tables.lua:1188`) should get the same family-only treatment in the
same pass or be consciously left — with family correct, `swing_source.lua:72`
would still arm forever-source on a hypothetical future Retail namespace if
`PLAYER_SWING` also appeared, so leaving it re-opens the engine half of L1.
Suggested smoke pin (prior lane fix #1, still valid): Retail project +
`C_SwingTimer` present → RETAIL.

Leaving as-is rationale (for the operator's record if declined): verdict says
no shipped Retail build can trigger :101, and the probe covers the edge where
a Forever-shaped client reports neither project 18 nor a ≥16000 interface.
Both true; the hardening trades that edge for future-flip immunity.

## 5. Limitations

- No game client run in this lane; runtime-regime proof (Retail-process
  `print(C_SwingTimer)`) remains the only *absolute* closer and was not found
  in any public source searched (§2). Verdict rests on registry/toc/wiki
  convergence (§1.3 reasoning stated, not assumed).
- Generator implementation is not in the Interface extract (§1.3); the
  generated-from-registration claim is inferred from per-product variance +
  "Generated" toc + loader consuming registration-shaped tables, labeled as
  inference in §1.3.
- `origin/ptr2` extract lacks the `Blizzard_SwingTimer/` folder entirely while
  its doc file remains stripped — observed, not explained, not load-bearing.
- Wiki category page count read as 7 via fetch; search-index snippet listed 6
  names (cache variance) — member names used above are from the snippet/fetch.
