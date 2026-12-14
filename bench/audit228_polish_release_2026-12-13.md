# SwedgeTimer 2.2.8 — release-packaging audit (deep polish, read-only) — 2026-12-13

Scope: READ-ONLY audit at HEAD `e8a9706` ("feat(228): diagnostics P2 per-class coverage + trap trigger-clear").
No product edits by this lane. The orchestrator owns validation and the bump/docs lane that follows this census.
This lane did **not** run `bash tests/run.sh`; gate counts below are static counts
(`tests/run.sh` run-lines + final luacheck step; tracked `.lua` inventory), not a fresh harness run.
The only execution performed is a pure-Lua sandbox simulation of `whats_new.lua` gate logic (§2), which writes nothing.

Evidence basis: `git ls-files` tracked-tree greps (bench/desks/`.agent-teams` treated as historical records, §1),
direct line reads, and `git status` at audit time.

---

## 1. VERSION CENSUS (exhaustive, tracked tree)

### 1.1 `ST.addon_version` derivation chain — bump propagation

- `main.lua:5` — `local version = "2.2.7"` is the **single source of truth**. There is **no**
  `GetAddOnMetadata` read anywhere in product code (grep over tracked `.lua`: zero hits).
- `main.lua:10` — `ST.addon_version = version` (comment at `main.lua:8-9`: "keep in sync with the ## Version header").
- Downstream consumers, all dynamic (no other literal needed):
  - `dashboard.lua:988` — diag text version, fallback `"?"` (not a version literal; no bump).
  - `dashboard.lua:3625,3629,3640` — What's New gate / seen-stamp / render selection.
  - `dashboard.lua:3733` — header fallback literal (see FALLBACK below).
  - `diag.lua:539` (config line `version=%s`) and `diag.lua:1916` (whats_new "yes/old" compare).
  - `whats_new.lua:159,202` — `ST.addon_version` feeds gate + login scheduler.
  - `config.lua:60` — comment only.
- **Consequence:** changing only `SwedgeTimer.toc:6` does **not** propagate to the What's New gate,
  the dashboard header, or `/st diag`. `toc:6` + `main.lua:5` must change **together in the same commit**
  (the discipline `AGENTS.md` already states; `CHANGELOG.md:75` records the same pairing for 2.2.7).

### 1.2 BUMP lane — exact sites that must change to `2.2.8` at release

| # | File:line | Current | Change |
|---|-----------|---------|--------|
| B1 | `SwedgeTimer.toc:6` | `## Version: "2.2.7"` | → `"2.2.8"` |
| B2 | `main.lua:5` | `local version = "2.2.7"` | → `"2.2.8"` (propagates per §1.1) |
| B3 | `dashboard.lua:3733` | fallback `"2.2.7"` in header title | → `"2.2.8"` (FALLBACK class; unreachable while `ST.addon_version` is set, keep in sync per 2.2.7 precedent `CHANGELOG.md:75`) |
| B4 | `whats_new.lua:33` | `pending = true` | → `false` (or remove). **Read by the renderer** at `dashboard.lua:3565` (" · in development" hero suffix) and `dashboard.lua:3596` (chip `v2.2.8 *`) — leaving it ships a popup that calls itself in-development. |
| B5 | `whats_new.lua:32` | `date = "In development"` | → `"2026-12"` (format of the shipped entries at `whats_new.lua:59,73`) |
| B6 | `whats_new.lua:35` | summary starts `"In development: the 2.2.8 wave covers…"` | strip the `"In development: "` prefix |
| B7 | `whats_new.lua:10-17,126` | comments describing the entry as pending | reword at flip (optional for function, required for honesty; `whats_new.lua:15-17` currently explains pre-release behaviour) |
| B8 | `CHANGELOG.md:3` | `## [Unreleased]` | → `## [2.2.8]` |
| B9 | `CHANGELOG.md:5` | gate numbers `65 steps / 0 failed`, `luacheck … 116 files`; final sentence "Version stays 2.2.7 until release" | → fresh orchestrator numbers (static census: **67 steps, 120 files**, §3 D1) and delete/rewrite the version sentence |
| B10 | `CHANGELOG.md` Tests bullet (end of `[Unreleased]`, ~line 42) | repeats `65 steps / 116 files` | → same fresh numbers as B9 |
| B11 | `README.md:32` | `## 🚀 What's New in v2.2.8 (in development)` | drop `(in development)` |
| B12 | `README.md:38` | `65 steps / 0 failed`, `116 files` | → fresh numbers (67/120 static) |
| B13 | `tests/dashboard_state.lua:1263` | `eq(WN.releases[1].pending, true, …)` | → `false` (must flip with B4 or the suite fails by design) |

Already correct, no change: `whats_new.lua:31` (`version = "2.2.8"`) and
`whats_new.lua:34` headline already carry `2.2.8`.

**Test-fixture coherence decision (orchestrator's call; either way the suite passes):**
`tests/dashboard_state.lua:166` sets the fake `ST.addon_version = "2.2.7"`, which drives the popup E2E
expectations at `:306` (diag text `"SwedgeTimer 2.2.7"`), `:1474-1476` (hero renders the 2.2.7 entry;
seen stamped `"2.2.7"`), and the gate-matrix literals at `:1264` and `:1288-1348`
(`fake_owner` returns `"2.2.7"` at `:1301`). These are **fixture** strings, not shipped-version reads —
the gate is plain string equality, and the 2.2.7 entry remains in `WN.releases` after release, so
leaving them tests the exact-match path against the *previous* release. Recommended bump-lane choice:
flip the fixture owner (`:166` + dependents `:306,1474-1476` and `fake_owner` `:1301`) to `"2.2.8"` so the
E2E simulates the shipped build, and keep at least one literal `2.2.7` case (e.g. `:1264`
exact-match-wins pin) as the previous-release regression pin. Do not half-flip.

### 1.3 HISTORY — keep exactly as-is

- `CHANGELOG.md:45` (`## [2.2.7]`), `:47` (2.2.7 verification status), `:75` (2.2.7 version bullet) and every older section.
- `README.md:40` (`Previous Release — What's New in v2.2.7`) + `:43,46` body — correctly labelled previous; becomes the correct history after release with no edit.
- `whats_new.lua:58-60` (shipped 2.2.7 entry), `:72-74` (2.2.6 entry) — historical popup entries, keep.
- Migration comments naming their release: `config.lua:394` (2.2.7 Auto Shot), `config.lua:474` (2.2.7 colour-fix),
  `option_tables.lua:8938` (2.2.7 comment above the migration chain), `tests/appearance_defaults_state.lua:654`
  (comment only — **not** a bump site, contrary to a literal count).
- `2.2.8` wave comments in product code (e.g. `config_presets.lua:155`, `power_bar.lua:55`, `bars.lua:1092`,
  `aura_icons.lua:189,198`, `diag.lua:141`): these describe the wave accurately after release; no edit.
- `bench/**`, `desks/**`, `.agent-teams/**`: dated historical records (dozens of `2.2.7`/`2.2.8` mentions).
  Never rewritten; this report is filed alongside them.

### 1.4 Version-derived saved keys — DO NOT BUMP (would re-run migrations / lose latches)

- `config.lua:416` — `HUNTER_AUTOSHOT_MIGRATION_FLAG = "hunter_autoshot_227"` (mirrored at `diag.lua:1982`).
- `config.lua:481` — `"hunter_autoshot_colorfix_227"`.
- `config.lua:528-530` — `"sizing_226"`, `"hunter_ranged_height_226"`, `"utility_cols_226"`.
- New 2.2.8 keys are already correctly stamped `*_228`: `config.lua:635` (`forever_debuff_bars_228`),
  `config.lua:719` (`bars_polish_228`), function names `migrate_forever_debuff_bars_228` (`config.lua:654`),
  `migrate_bars_polish_228` (`config.lua:721`). These stay `228` forever, including after future bumps.

### 1.5 FALLBACK classification (complete)

Exactly one fallback literal exists: `dashboard.lua:3733` (B3). The other version reads fall back to
non-version strings — `dashboard.lua:988` (`"?"`), `diag.lua:539,1916` (`show(read(...))` → `"?"` via the
diag reader). `main.lua:6` (`-- local version = "2.0"`) is commented-out estate, not a fallback;
remove or leave at the bump lane's discretion (P3 cosmetic, §5).

---

## 2. WHATS_NEW RELEASE FLIP — checklist + sandbox simulation

Gate logic (`whats_new.lua:104-214`): `should_show` = profile table ∧ version non-nil ∧
`show_whats_new ~= false` ∧ `whats_new_seen_version ~= version` (rawget reads, `:108,111`).
`resolve_release` (`:128-136`): exact version-string match wins, else newest entry.
`try_show` (`:155-180`): non-force runs the gate, combat defers via `_whats_new_pending` (flushed from
`PLAYER_REGEN_ENABLED`, `main.lua:2588-2593`), seen-version stamped **before** `show`.
Login path: `PLAYER_ENTERING_WORLD` → `schedule_login` (`main.lua:2381-2387`), 2 s `C_Timer.After`
(`whats_new.lua:210`), once-per-session latch. Default ships ON: `config.lua:62`
(`show_whats_new = true`, deliberately nil-safe; `whats_new_seen_version` unshipped, `config.lua:59-61`).

**Sandbox simulation executed** (pure module, `lua5.1`, fake `st` table — no WoW API touched):

```
resolve 2.2.7 -> 2.2.7  2026-12
resolve 2.2.8 -> 2.2.8  In development  pending=true
resolve nil   -> 2.2.8
seen=2.2.7 vs ver 2.2.7  show=false
seen=2.2.7 vs ver 2.2.8  show=true
seen=absent vs ver 2.2.8 show=true
toggle-off vs ver 2.2.8  show=false (suppressed)
after mark_seen(2.2.8) vs 2.2.8 show=false
```

These match the offline pins at `tests/dashboard_state.lua:1262-1350` (gate matrix, stamp-before-show,
combat deferral, 2 s schedule, session latch) and the popup E2E at `:1470-1490`.

**Flip checklist for "popup shows 2.2.8 exactly once on first login after bump":**

1. B1 + B2 together (toc + `main.lua` version). Either alone breaks the pairing: toc-only leaves
   `ST.addon_version = "2.2.7"`, so the gate stamps/shows 2.2.7 notes on a "2.2.8" build;
   main-only leaves the client metadata at 2.2.7 while the popup says 2.2.8.
2. B4 + B5 + B6 (`pending`, `date`, summary prefix). None of these gate *whether* the popup shows —
   they only corrupt what it *says* if forgotten (`dashboard.lua:3565` "· in development",
   `:3596` chip `*`, `whats_new.lua:32` date line in the hero).
3. B13 (and the fixture-coherence decision in §1.2) so the offline suite simulates release state.
4. No migration is needed for the seen-key: there is no `whats_new_seen_version` migration by design.
   A profile stamped `"2.2.7"` (simulation row above) shows 2.2.8 once and re-stamps `"2.2.8"`;
   a profile that never saw 2.2.7 (absent/older) likewise shows 2.2.8 notes — correct first-login semantics.
5. No menu/footer label hardcodes the version: footer button (`dashboard.lua:3788-3792`), Overview toggle
   (`dashboard.lua:4000-4012`), and `/st whatsnew` (`main.lua:4451-4452`) are all version-free and read
   `ST.addon_version` dynamically. Nothing else to flip.
6. Re-run `tests/dashboard_state.lua` + full harness (orchestrator) after the flip; the flipped B13 pin
   covers "shipped entry is no longer pending".

---

## 3. DOCS SYNC AUDIT

### 3.1 Discrepancies (severity = release impact)

**D1 — MEDIUM. Gate numbers stale in all three release docs.**
`CHANGELOG.md:5`, the Tests bullet at the end of `[Unreleased]`, and `README.md:38` claim
`65 steps / 0 failed` + `luacheck 0/0 in 116 files`. Static census at `e8a9706`:
`grep -c '^run ' tests/run.sh` = 66, +1 final luacheck step = **67 steps**;
tracked `.lua` linted by `luacheck .` (`.luacheckrc` excludes only `Libs/**`,`docs/**`) =
55 root+classes + 65 tests = **120 files**. The central journal already records the settled-tree
numbers (`desks/journal.md:2725`: "67 steps / 0 failed, luacheck 0/0 in 120 files").
Fix with fresh orchestrator-run numbers at B9/B10/B12; do not copy the static count as a pass claim.

**D2 — HIGH (for the operator's test script). `TESTING.md` is wholesale stale; no 2.2.7/2.2.8 literal exists in it.**
- `TESTING.md:18-25` claims the build "also ships two Cata/Mists flavours — `SwedgeTimer_Cata.toc` …
  and `SwedgeTimer_Mists.toc`" that ship **without** `LibClassicSwingTimerAPI`. That contradicts the
  single-TOC reality (`SwedgeTimer.toc:1`, the swing gate at `toc:19-21`, `AGENTS.md` Layout).
  An operator following this script would look for flavour TOCs that do not exist at HEAD.
- `TESTING.md:16` and `:381` give Retail as `120100, 120105`; the shipped line is
  `120107, 120105` (`SwedgeTimer.toc:1`, correctly stated at `README.md:249`).
- Step 0 diag examples still show `version=2.1.5` and predate the 2.2.8 systems (no combo/cost/alert/
  cast-bar/whats-new checks anywhere in the script).
This file needs a dedicated rewrite lane or an explicit "superseded" banner before the operator test;
it is not a bump-site fix.

**D3 — MEDIUM/LOW. `AGENTS.md` lies in three places.**
- `:51` — Interface line quoted as `…120100, 120105, 16001`; shipped is `120107, 120105` (`SwedgeTimer.toc:1`).
- Layout (`:10`) — `power_bar.lua` described at **height 14 px**; shipped default is **15 px**
  (`config_presets.lua:155`, migration `config.lua:681`).
- Layout omits the three new wave modules entirely: `alert_group.lua`, `cast_bar.lua`, `whats_new.lua`
  (and `diag.lua`/`guard.lua`/`dashboard.lua` — the Layout list is selective, but the three 2.2.8
  modules are the current gap). Add one-line Layout entries at the docs lane.

**D4 — LOW (pre-existing). License badge contradicts the license.**
`README.md:8` badge says `License-GPLv3`; `LICENSE:1` is MIT, `README.md:271` says MIT, and
`SwedgeTimer.toc:3` Notes say "MIT licensed". One-line badge fix whenever README is next touched (B11/B12).

**D5 — LOW. `workshop.md` snapshot is seven weeks old.**
The "current desks" table self-labels as a snapshot "Verified against the tree on 2026-10-22
(234 entries)"; it contains no 2.2.7/2.2.8 or new-module mention. It is honest about being a snapshot
and `desks/journal.md` is authoritative, so refresh-or-banner is cosmetic — but the operator's
pre-test read happens here, so a one-line pointer refresh is worthwhile.

### 3.2 `[Unreleased]` headline spot-checks — claim vs code (15)

| Claim (CHANGELOG `[Unreleased]` / README v2.2.8) | Verdict | Code evidence |
|---|---|---|
| Combo points rogue+druid on by default, 3 styles, segments secret-safe default | BACKED | factory `ST:new_combo_points` (`bars.lua`); `combo_points_enabled = true` (`config_presets.lua:503,1472`); resolvers `classes/rogue.lua:1791`, `classes/druid.lua:1718` |
| Power-bar spell-cost segment incl. queued HS/Cleave/Maul | BACKED | `power_bar.lua:55-65` design note, `:262` `costseg_enabled_for`, `:303` `select_cost_entry` (raw pass-through, no arithmetic on secrets) |
| Consumables in Utility HUD; DB2 ids (healing `118…13446`, DPS `250938…250943`, healthstone `9421`) | BACKED | `utility_hud.lua:301-302` (250938-250943), `:307,314` (9421); `compat` restricted 4th return per CHANGELOG |
| Potion buff auras (Spellblasting/Frenzy `1251919…`, 30 s) in Buff/Proc row | BACKED | `aura_icons.lua:519` ladder starts `1251919, 1251922, …` |
| Forever racials race-gated + Skyborne; Stoneform 20594, Eureka!, Will to Survive 1259718 | BACKED (presence) | `Skyborne` in `utility_hud.lua`, `aura_icons.lua`; race-gating + rebuild-on-transition described in code comments; id-level DB2 provenance rests on the lane bench file, not re-fetched here |
| Pet-low MEND badge, threshold default 50%, dashboard slider | BACKED | `hunter_pet_low_threshold` in `config_presets.lua`, `dashboard.lua`, `hunter_ui.lua` |
| FEED badge + ammo badge (Thorium Headed Arrow 18042) | BACKED | `GetPetHappiness` (`compat.lua`, `hunter_ui.lua`); `18042` in `hunter_ui.lua` |
| Trap/totem vertical duration bars (traps 60 s DB2) | BACKED (presence) | vertical-bar code in `class_tools_hud.lua`; trap-duration DB2 cite is lane-bench provenance |
| Warrior Expose Armor (any-source) + Paladin Retribution Aura slots | BACKED | `class_tools_hud.lua:119` (`expose_armor`, `any_source = true`), `:130` (`retribution_aura` 7294…) |
| Aura entry fade via `AddAuraAssignedAnimation`, `animate_ui`-aware | BACKED | `aura_icons.lua:189` note + API call; gate in `main.lua:129` comment / `ST:animate_frame` |
| Center-screen proc alerts (`alert_group.lua` new): Overpower/Riposte/Counterattack + pet/enchant persistent rows | BACKED | `alert_group.lua:44-45` producer list; `:96` sound path; module registered in toc (§4) |
| Generic cast bar shaman/druid shipped ON, paladin opt-in, hunter/warrior/rogue inert | BACKED | `cast_bar.lua:8-10,103`; presets `cast_bar_enabled` true `config_presets.lua:470,1702`, false `:1093` |
| Flask/long-buff row (cap 7200 s) + shield charge counts on stance icon | BACKED (cap/presence) | `aura_icons.lua:150` `LONG_BUFF_MAX_DURATION = 7200`; shield ids `stance_icon.lua:204` |
| Top-end id fixes: Water Shield 408510, Lacerate 1299332, serpent 425728…, Cutthroat 462707, Expose Prey→buffs, Rake 9904, stormstrike producer | BACKED | `stance_icon.lua:204` (408510); `1299332`/`425728` in `aura_icons.lua`+`forever_guide.lua`; `462707` in `aura_icons.lua`/`classes/rogue.lua`; `classes/druid.lua:1007` (9904, "9907 is Faerie Fire") |
| Forever family probe `[16000,20000)` corroborated by Camelot id | BACKED | `compat.lua:101-108` (bucket comment + `interface_number >= 16000 and < 20000` with `WOW_PROJECT_CAMELOT or 18`) |
| Spark 2→4 px + power 14→15 px exact-match migration | BACKED | `config_presets.lua:155,375`; `ST.migrate_bars_polish_228` (`config.lua:721`) chained in `option_tables.lua:8956` |
| Dashboard completeness "19 broken fixed, ~120 added"; diag auto-refresh 0.5 s | PARTIAL — mechanisms backed, counts UNVERIFIED | `dashboard.lua:984` `DIAG_PANE_INTERVAL = 0.5`, pane at `:4051,4175,4221`; the 19/~120 census counts are lane-self-reported (census bench file exists) and were not recounted by this lane |
| HashTable guards "(12 sites)" | PARTIAL — guarding backed, exact count UNVERIFIED | guarded pattern at `option_table_presets.lua:337-338` (×9 shown) and `option_tables.lua:749-750` et seq., `dashboard.lua:819-820` pcall; this lane did not recount to exactly 12 |
| README `:134` "never miss a 5-second window" (alerts) | RHETORICAL — no 5 s constant in `alert_group.lua` | windows are producer stamps (`alert_group.lua:38-39`); the copy implies a duration the code does not itself guarantee. LOW wording risk; leave or soften at docs lane. |

No `[Unreleased]` headline was found that the code contradicts outright. The two PARTIAL rows are
count claims, not behaviour claims. All 2.2.8 in-client behaviour remains **UNCONFIRMED** per
`CHANGELOG.md:5` / `README.md:38`, and this audit does not change that status.

---

## 4. TOC / DISTRIBUTION INTEGRITY

### 4.1 `SwedgeTimer.toc` completeness (verified mechanically)

- **73 file entries, 0 duplicates, 0 missing on disk** (exact-case path check on this case-sensitive
  filesystem — every entry resolves; `tests/toc_check.lua` pins the same contract in the harness).
- **All 55 product `.lua` on disk are listed exactly once**: 49 at repo root + 6 in `classes/`
  (`druid, hunter, paladin, rogue, shaman, warrior`); the not-in-toc set is empty.
- No `tests/`, `bench/`, `desks/`, or `docs/` path is referenced anywhere in the toc.
- Load order sanity: libs first (`toc:14-25`), swing gate sandwich around
  `LibClassicSwingTimerAPI` (`:19-21`), `compat.lua:26` before `swing_source.lua:27`,
  Ace3 block `:32-39` before `utils.lua:41`, `main.lua:61` before its frame consumers
  (`bars.lua:62`, `power_bar.lua:63`).
- New-module positions are consumer-safe: `cast_bar.lua:65` (after `power_bar.lua:63`,
  `stance_icon.lua:64`; class consumers load later at `:84-89`, and cast-bar enablement is
  runtime-read from class DBs), `alert_group.lua:66` (before `designmode.lua:76`, whose drag
  registration is a runtime hook), `whats_new.lua:77` **immediately before** its sole renderer
  `dashboard.lua:78` (the popup builder reads `st.whats_new.releases` at `dashboard.lua:3383`).
- `## Interface: 11509, 20506, 38002, 40402, 50500, 120107, 120105, 16001` (`toc:1`) — current and
  consistent with `README.md:249`; the stale copies are in `AGENTS.md:51` and `TESTING.md` (D2/D3).
- `## OptDeps: Ace3, LibSharedMedia-3.0, LibStub, RGX-Framework` (`toc:8`):
  - `RGX-Framework` is **not vendored and must not be copied in** (§4.2). The code seam is genuinely
    optional — `compat.lua:1273-1278` ("RGX absence … can never change a consumer's answer shape"),
    RGX-first with local fallback (`compat.lua:1287,1353`). Declaring it OptDep is accurate:
    a user who separately installs RGX gets the seam; nobody else is affected.
  - `LibRangeCheck-2.0` is vendored and loaded (`toc:22`); it is not in OptDeps because it ships
    inside the addon. Correct.
  - `LibRangeCheck-3.0` (untracked, §5) is **not** referenced by toc or code (only `2.0` loads);
    nothing at HEAD loads LRC3. Must not ship.

### 4.2 Copy manifest for the operator's client copy (exact)

Basis: tracked tree at `e8a9706`, minus non-product areas, plus the two layout traps below.
(Working-tree extras the operator already has in the client folder from prior copies are unaffected.)

**INCLUDE**

- `SwedgeTimer.toc`, `LICENSE`, `Logo.tga` (code-referenced: `toc:4` IconTexture, `dashboard.lua:17`).
- All **55 product `.lua`** (49 root + 6 `classes/`) — every one is toc-listed (§4.1).
- `Libs/` **tracked only** — 181 files across 19 libraries: AceAddon-3.0, AceConfig-3.0, AceConsole-3.0,
  AceDB-3.0, AceDBOptions-3.0, AceEvent-3.0, AceGUI-3.0, AceGUI-3.0-SharedMediaWidgets,
  CallbackHandler-1.0, LibAnimate, LibClassicDurations, LibClassicSwingTimerAPI, LibCustomGlow-1.0,
  LibDataBroker-1.1, LibDBIcon-1.0, LibRangeCheck-2.0, LibSharedMedia-3.0, LibStub, LibWindow-1.1.
- `Media/` **tracked only** — exactly 20 files: `Media/Fonts/` ×9 (Expressway, Lato-Regular, Lato-Bold,
  Roboto-Regular/Bold/Medium, RobotoMono-Regular, LICENSE-Lato, LICENSE-Roboto — Lato registration is
  probe-guarded at `main.lua:664-686`, but the journal copy-list lesson `desks/journal.md:2641` stands:
  the `.ttf`s must reach the client), `Media/Textures/` ×7 (Minimalist, NewTab, ScrollToBottom, Search,
  TabDropdown, circle_smooth, resize), `Media/Details/` ×4 (Rondo_detail_bar png+tga, ClassAtlas_64 png+tga).
- **`Sounds/` ×69 → client path `Media/Sounds/` (LAYOUT TRAP — see below).**
- `Images/` ×15 tracked: no product-code path references were found by grep; harmless to include,
  not required by any code path at HEAD.
- Root tracked images (`Logo.png`, `bar_1.jpeg`, `hunter.png`, `hunter-range.png`, `SwedgeTimer_v2*.png/tga`):
  no code references found; optional/harmless. (`Logo.png` is the dashboard theme's namesake art only.)

**EXCLUDE**

- `tests/` (66 tracked files), `bench/`, `desks/`, `docs/`, `ledger/`, `.agent-teams/`, `.dsh-progress/`,
  `.tmp_images/`, `.tmp_img/`, `.tmp_skill/`, `.kilo/`, `.omg/`, `.serena/`, `.ruff_cache/`, `.vscode/`.
- Repo-meta docs (`AGENTS.md`, `CAIRN.md`, `hands-up.md`, `workshop.md`, `TESTING.md`, `README.md`,
  `CHANGELOG.md`) — not loaded by the client; consistent with the standing copy rule
  ("HEAD minus tests/bench/desks/docs", `desks/journal.md:2640,2729`).
- **Untracked strays — must NOT ship:** `Libs/RGX-Framework/`, `Libs/LibRangeCheck-3.0/`,
  `Logo.jpeg`, `Logo-light.jpeg`, `Logo-old.tga`, `TGA32:Logo-128.tga`, `docs/Logo.jpeg`,
  `docs/Logo.png`, `docs/Logo.tga` (§5 git evidence).
- Ignored local Media (`Media/Background/`, `Media/blizz_textures/`, `Media/Platynator/` —
  `.gitignore:13-15`): no product-code references found; exclude. **Except Wglass, next.**

**TWO LAYOUT TRAPS the manifest must state explicitly**

1. **HIGH — default texture file is untracked/ignored.** `Media/StatusBar/Wglass.tga` exists on the dev
   disk but is **git-ignored** (`.gitignore:17`) and untracked, while `main.lua:698` registers it as
   LSM `"Wglass"` and it is the shipped default texture key (`config_presets.lua:292,342,394,406`).
   A tracked-only copy (e.g. `git archive`) therefore ships **no file for the default bar texture** —
   `LSM:Fetch` still returns the registered path (`bars.lua:59-65` fallback only triggers on nil fetch),
   so bars would render texture-less on a fresh install. The operator's existing client folder almost
   certainly already has the file from prior manual copies, which is why this has not bitten yet.
   Release decision required: force-add `Media/StatusBar/Wglass.tga` to the repo (and un-ignore that
   path), or carry it on the copy manifest as an explicit dev-disk file. Do not let it ride silently.
2. **MEDIUM — sounds live at a different repo path than the client path.** The repo tracks the 69 sound
   files under root `Sounds/`, but every code path points at `Media\Sounds\` —
   `classes/paladin.lua:1105-1109` ("the live addon ships them under Media\Sounds\"), twist sound map
   `classes/paladin.lua:1109-1185`, `alert_group.lua:96`. A verbatim tree copy that leaves them at
   `Sounds/` breaks all twist feedback sounds and the (opt-in) alert sound. Manifest instruction must
   read: copy repo `Sounds/*` into client `Media/Sounds/`.

(The other on-disk-but-untracked files under `Media/` — `find Media -type f` = 159 vs 20 tracked —
are the ignored Background/blizz/Platynator trees plus `Media/StatusBar/`; only Wglass among them is
code-referenced, per the grep in §4.2/§5.)

---

## 5. LEFTOVER SWEEP

**Debug prints — PASS in new files.**
- `st.utils.print_msg` itself is **not** gated (`utils.lua:5-18` always writes; `st.debug = false`
  default at `utils.lua:147`); gating is caller-side (`if st.debug then … print_msg('-- Parsed …')`).
- New wave files: `alert_group.lua` and `cast_bar.lua` contain **zero** `print_msg` calls;
  `whats_new.lua:216` parse-line is `st.debug`-gated; `diag.lua:257-266` uses `print_msg` as the
  intended user-invoked report printer (not debug spam).
- `hunter_ui.lua:448-453` (tick-failure-once) and `:1430-1433` (sink-missing-once) are pre-existing
  failure-notice patterns (once-only, pcall'd), not debug leftovers.
- Bare `print(` in product code: **no live occurrences** — the only hits are commented-out lines in
  legacy files (`LibGlobalCooldown.lua:181-325`, `LibLatencyMonitor.lua:36-56`, `utils.lua:7,10`,
  `classes/warrior.lua:1354-1439`, `option_tables.lua:2381,8575`). Pre-existing estate, not wave debris.

**TODO/FIXME — PASS.** Zero `TODO`/`FIXME` in all tracked product `.lua` (grep over root + `classes/`),
including every new wave file.

**Commented-out code estate — PASS (wave files).** No `--[[ ]]` blocks in the wave files except
`--[[@as …]]` type annotations (`diag.lua:1002,1071-1072`, `bars.lua:72,2550,2616`). The one piece of
version estate is `main.lua:6` (`-- local version = "2.0"`); recommend deleting it in the bump commit
(P3, cosmetic). Legacy commented prints above are untouched-by-2.2.8 estate; not release material.

**Git tree state at audit time (post-commit, `e8a9706`):**

```
 M desks/journal.md          (2 insertions — this lane's own dispatch row; orchestrator-owned)
?? Libs/LibRangeCheck-3.0/   (untracked — must NOT ship, §4)
?? Libs/RGX-Framework/       (untracked — must NOT ship, §4)
?? Logo-light.jpeg  ?? Logo-old.tga  ?? Logo.jpeg  ?? TGA32:Logo-128.tga
?? docs/Logo.jpeg  ?? docs/Logo.png  ?? docs/Logo.tga
```

Nothing staged. No other modified or untracked product files. The Logo strays are deliberate
operator-side files (the tracked pair is `Logo.tga` + `Logo.png`); they are excluded by the §4.2
manifest. Ignored trees (`.gitignore`) include the `Media/` traps in §4.2 plus `.dsh-progress/`,
`.agent-teams/archive/`, `docs/apls_*` payloads — none of it ships.

---

## 6. Release-blocking checklist for the bump lane (in order)

1. **B1+B2** toc + `main.lua` version together (§1.1 — neither propagates alone).
2. **WhatsNew flip:** B4 `pending=false`, B5 date `2026-12`, B6 summary prefix, B7 comments (§2).
3. **B3** dashboard fallback literal; **B13** + fixture-coherence decision (§1.2).
4. **B8–B12** CHANGELOG heading/numbers + README heading/numbers, using **fresh orchestrator-run**
   gate numbers (static census says 67 steps / 120 files — D1).
5. **Distribution decisions:** Wglass force-add/file-carry (HIGH trap) and the `Sounds/ → Media/Sounds/`
   manifest mapping (MEDIUM trap) — §4.2. Confirm `Libs/RGX-Framework/` + `LibRangeCheck-3.0/` stay out.
6. **Docs lane (separate from bump):** `TESTING.md` rewrite-or-banner (D2, HIGH for the test script),
   `AGENTS.md` Interface/power-height/Layout fixes (D3), README license badge (D4),
   `workshop.md` snapshot pointer (D5).
7. Orchestrator fresh full harness + `wowlua_ls` on the bumped tree before tagging the numbers in docs;
   in-client Forever validation remains UNCONFIRMED until the operator's session (`CHANGELOG.md:5`).

*End of audit. Filed as the single new bench file for this lane; no other file touched.*