# v2.2.8 build lane: Forever racials coverage (2026-12-13)

Lane: racials-build (sole writer for its files). User request: "also make sure
we have all the latest racials including the new ones in wow forever. i think
we are missing them." Spec: `bench/audit228_racials_2026-12-13.md` (read in
full), `bench/audit228_synthesis_2026-12-13.md` §2,
`bench/buildout228_consumables_2026-12-13.md` (family-bucket + skeleton
precedent), tail of `desks/journal.md`. Every brief cite was re-verified
against the live tree before editing; one brief premise was wrong (item 4,
below). Audit line numbers were treated as claims.

## Roster verdict applied

Standard races + ONE new family — **Skyborne (Windshaper + High Order
variants)** — exactly as audit §6(a). No other race built (Worgen/Goblin/
Pandaren/allied/Dracthyr/Earthen/Harronir = no Forever evidence, audit G11;
Draenei/BloodElf Forever presence UNVERIFIED, G12 — their classic slots stay
race-gated but family-carried). Priest-only Shadowguard deferred (unshipped
class, G10). Stayed 6-class.

## Files changed (5, all in write scope)

| File | + | − (git diff --stat vs HEAD) |
|---|---|---|
| `utility_hud.lua` | — | 299 lines changed (stat) |
| `aura_icons.lua` | — | 89 |
| `classes/paladin.lua` | — | 4 (label region only) |
| `tests/utility_hud_state.lua` | — | 239 |
| `tests/dashboard_state.lua` | 0 | untouched (verified, see §Dashboard) |

Not touched (hard off-limits honoured): `compat.lua`, `bars.lua`,
`classes/{rogue,druid}.lua`, `config_presets.lua`, `config.lua`,
`option_tables.lua`, `dashboard.lua`, `hud.lua`, `class_tools_hud.lua`,
`stance_icon.lua`, `Libs/`, `*.toc`, `tests/run.sh`. The parallel
combo-points lane's files were never opened for edit. No git operations;
full `run.sh` NOT run (orchestrator-owned).

## Per-item evidence + decisions

### Item 1 [S] Wrong-primary swaps — DONE (family resolution)

Verified in-tree before edit: `utility_hud.lua:164` Stoneform `spell=20594
ids{20594,1259813}`; `:166` Eureka `spell=1259823 ids{1259823,1259812}`
(audit G1/G2 cites exact; Stoneform Forever cast 1259813 in warrior
`CD: Racials`, Eureka cast 1259812 in `rogue/dps/default.apl.json:23`,
audit §2 rows).

Design (consumables pattern, `utility_hud.lua` consumable buckets): each
`UH.RACIAL_SLOTS` template now carries `races={...}` +
`ids_by_family={FOREVER={...},CLASSIC={...}}`; `UH.resolve_racial_slot`
(TBC resolves through CLASSIC, as the consumable bucket precedent) copies
ONLY that family's ids, `spell = ids[1]`. Results:

- Stoneform: FOREVER primary **1259813** `ids{1259813}`; CLASSIC primary
  20594 unchanged.
- Eureka!: FOREVER primary **1259812** `ids{1259812}`; CLASSIC = skeleton
  (no classic Eureka — the classic Gnome racial is Escape Artist, its own
  slot). 1259823 demoted to template `candidates` (see item 6).

### Item 2 [S] UH race-token gating — DONE

Verified: `utility_hud.lua` had zero `UnitRace` reads; `get_slots` merged
all 16 racials ungated (audit §3 exact). `compat.lua` has **no UnitRace
wrapper** (grep verified, 0 hits) — so no compat seam exists to reuse;
per brief I did not add compat code. `UH.player_race_tokens()` mirrors the
house seam exactly (`aura_icons.lua:697-713`): `rawget(_G,"UnitRace")`
pcall'd, secret values refused via `api.is_secret` before any use
(`clean()` helper). Proposed compat wrapper shape filed in §Residuals.

Semantics in `UH.get_slots(class, family?)`:

- **Readable token** (file or localized non-secret): merge only templates
  whose `races` contain the file token OR the localized name (tokens =
  `A.RACIAL` keys, `aura_icons.lua:471-490`, incl. `Scourge`/`Undead`,
  `NightElf`/`"Night Elf"`, Skyborne variants below).
- **Secret/absent/unreadable**: legacy ungated merge (all racials,
  family-resolved) — documented fail-open-to-legacy choice; pins prove
  the fallback returns the full template count, never an empty list.
- **Readable unknown race** (e.g. Worgen token): zero racials merged
  (correct gating; those racials are unbuilt per G11), base + consumables
  unaffected.
- **Cache**: key is now `class|bucket|race-signature`; unreadable→readable
  (or a signature change) rebuilds, stable signature reuses the identical
  table. Icons additionally rebuild on transition (item 2's cache rule
  made visible): the UH driver checks the signature on
  `PLAYER_REGEN_ENABLED` / `SPELLS_CHANGED` / `PLAYER_ENTERING_WORLD` and
  rebuilds the icon set only when transitioning INTO a readable
  signature, OOC only; readable→secret keeps built icons (known gate
  still filters). Pinned at both levels (§9g/9i).

Consumables unaffected (merge stays unconditional on race; pin 9e).

### Item 3 [S–M] Aura racial rebuild on secret-nil — DONE

Verified: lists latched once (`aura_icons.lua:1488` block; audit G13);
`UnitRace` is `SecretWhenUnitIdentityRestricted` on Forever
(`origin/forever` UnitDocumentation.lua:2928, audit §5).

Implementation: build-time snapshot `A.state.race_tokens={file,localized}`
stored beside `A.state.lists`; `A.race_rebuild_pending()` (test seam) is
true only when current tokens differ from the snapshot AND current has a
readable token — never rebuilds into secret/nil, never churns while
stable. `rebuild_lists_for_race` (hooked in `A.maintain`, in `A.init`'s
ready + pre-build paths) rebuilds `lists.buffs` via `build_buff_list`
and, because `includeSpellIDs` is securecopied at `AddAuraGroup` and the
Forever API has **no `RemoveAuraGroup`** (verified on `origin/forever`:
`Blizzard_CustomAuraContainer.lua:286` `AddAuraGroup` asserts the key is
new; no remove function exists in `Blizzard_AuraContainer/`), an already
built buff row is hidden + its container state dropped + recreated —
OOC-guarded, so container creation never happens in lockdown. Rebuild
loops impossible: snapshot updated before recreate; pending re-checks
equal after.

### Item 4 [S–M] Skyborne utility coverage — PREMISE CORRECTION + DONE

**Brief premise disproven in-tree:** the brief stated "UH has no Skyborne
slots (verified: no matches)". The live tree DID carry all three
(`utility_hud.lua:173-175` at dispatch: Read Leyline 1259705, Skysight
1259686, Walk on Air 1259416 — matching audit §3's own inventory). The
actual gap was therefore not absence but **ungated + ready-capable
unconfirmed primaries**. Applied per audit §2 kinds:

- **Read Leyline** — active CD, name corpus-confirmed (`cast read_leyline`,
  `druid/balance/defaults.siml:89,114`), id 1259705 name↔id UNCONFIRMED
  (G5) → slot kept, race-gated to High Order variants
  (`HighOrderSkyborne` / `"High Order Skyborne"`), FOREVER+CLASSIC
  **skeleton** (1259705 → candidates). Live the day probe P2 names it.
- **Skysight (1259686) / Walk on Air (1259416)** — kind UNCONFIRMED, zero
  corpus hits (G6), not corpus-cited actives → **omitted from Utility**
  (slots removed; 16 → 14 racial templates). Aura-side entries kept as
  candidates (item 6 distinction). Re-add as skeletons/actives when
  P2/P3 answer kind+id.

### Item 5 [M] Berserking ladder unification — DONE (within owned files)

Census (grep, product tree): UH `{20554,26297,26635}` (`utility_hud.lua:161`),
aura `{26297,20554,26635,20555,20557,20558}` (`aura_icons.lua:473`), shaman
weave `{20554,26285,26284}` (`classes/shaman.lua:41`, off-limits this lane),
paladin candidate probe uses 26297 alone (`classes/paladin.lua:2821`,
label-region-only this lane). Single definition site now:
**`UH.BERSERKING_IDS = {20554,26297,26635,20555,20557,20558}`** (union — no
consumer loses an id; 20555/20557/20558 names UNCONFIRMED, probe P2).
`aura_icons.lua` references that exact table at load (TOC order verified:
`utility_hud.lua:69` before `aura_icons.lua:71`); its literal fallback
serves only standalone loads (offline aura suite, which loads aura alone)
and is pinned to the same set there. UH slot resolves from the canonical
table on both families. Equality pinned in both suites (9d + aura pin;
transitive via the shared set literal, shared table in-game).
Shaman-weave/paladin sets deliberately NOT touched — off-limits; proposed
convergence shapes in §Residuals. Blood Fury ladders were already identical
(UH `:160` == aura Orc), now family-resolved copies of the same list.

### Item 6 [S] UNCONFIRMED-id hygiene — DONE

Rule applied: an id with no citable corpus id for that slot+family never
sits in a resolved `spell`/`ids` position on any family; it lives in the
template's `candidates` (probe trail, copied for inspection, read by no
known/paint consumer). Skeleton discipline (consumables pattern): an
empty bucket resolves `skeleton=true, spell=nil, ids={}`; `compute_spell_
known` returns false before any probe (no fail-visible), and
`paint_live_slot` paints the desaturated unknown face if ever forced
visible. Per id:

| ID | Audit | Disposition |
|---|---|---|
| 1259823 (Eureka?) | G1 | template candidate; FOREVER primary 1259812 |
| 1259821 (WOTF?) | G3 | template candidate; primary stays classic 7744 both families |
| 1259719 + 59752 (Will to Survive) | G4 | both candidates; slot **skeleton on both families** until P2 |
| 1259705 (Read Leyline?) | G5 | candidate; High-Order-gated slot skeleton until P2 |
| 1259686 / 1259416 (Skysight / Walk on Air) | G6 | omitted from UH (item 4) |

Aura-row distinction (stated per brief): aura ids are **client-timed
candidates** — the container paints only if an aura with that id actually
applies, with client-supplied duration; an unconfirmed id in the set can
never fabricate a ready/cooldown state. UH primaries are ready-capable
(known gate + cooldown query), hence the stricter skeleton/candidate
discipline there only. Aura entries kept (comment-flagged UNCONFIRMED):
1259821 (Undead/Scourge), 1259719+59752 (Human), 1259823 (Gnome),
1259705/1259686/1259416 (Skyborne). No aura entry removed — audit supports
keeping them as candidates, and removal could only lose a real buff paint.

Classic-line ids carried unchanged for both families where not listed
above (War Stomp 20549, Escape Artist 20589, Shadowmeld 20580/58984,
Perception 20600, Gift 28880, Arcane Torrent 28730, Blood Fury ladder):
their Forever existence is unverified per-row (audit §2, probe P6) but
they are not in the item-6 UNCONFIRMED set, and demoting them was out of
scope; the known/name gate behaviour on Forever is unchanged from today.

### Item 7 [S] Paladin stale probe label — DONE (comment-only)

Verified against code: `classes/paladin.lua:2824` labeled 20600 "Every Man
for Himself"; 20600 is Perception everywhere else in tree
(`utility_hud.lua`, `aura_icons.lua` Human lists) and audit §2 assigns
EMFH to 59752. Fixed label to Perception (with the 59752 note). Same-region
label truth, also fixed: `20572 -- Blood Fury (Orc/Troll)` → `(Orc)`
(Blood Fury is Orc-only; Troll is the adjacent 26297 Berserking row).
Zero behaviour change (`luac5.1 -p` clean; ids untouched).

### Dashboard derivation (verified, no dashboard.lua change)

`dashboard.lua` enumerates `UH.get_slots` (consumables report §Dashboard,
unchanged code), so own-race-only racial cards follow automatically when
the token is readable, and the full legacy card set when secret. Derivation
code unchanged → `tests/dashboard_state.lua` untouched (69/0 green);
get_slots-level pins (§9e/9f) cover the enumerated keys. Skeleton slots
still enumerate (dashboard-visible, layout-hidden), matching the
consumable skeleton contract.

## Tests & mutation evidence

Focused suites only (full `run.sh` NOT run — orchestrator-owned):

| Command | Result |
|---|---|
| `lua5.1 tests/utility_hud_state.lua` | 616 checks, 0 failed, exit 0 (was 364; §9 = +252) |
| `lua5.1 tests/aura_icons_state.lua` | 1107 checks, 0 failures, exit 0 (was 1090; +17) |
| `lua5.1 tests/secret_guard_state.lua` | PASS (529 checks), exit 0 |
| `lua5.1 tests/dashboard_state.lua` | 69 checks, 0 failed, exit 0 (untouched) |
| `lua5.1 tests/forever_hud_templates_state.lua` | 209 checks, 0 failed, exit 0 (blast-radius check) |
| `lua5.1 tests/wiring_check.lua` | 958 checks, 0 failures, exit 0 at final run (mid-session run showed 2 combo-lane FAILs in `classes/{druid,rogue}.lua` — parallel lane settled green before reconcile) |
| `luacheck utility_hud.lua aura_icons.lua classes/paladin.lua tests/utility_hud_state.lua tests/aura_icons_state.lua` | 0 warnings / 0 errors in 5 files |
| `luac5.1 -p` (same 5 files) | clean |

New pins: per-family primaries (Stoneform/Eureka/Elune, TBC→CLASSIC);
unconfirmed ids never in any resolved spell/ids (14 templates × 2 families
× 7 ids) with candidates retained; Skyborne present/gated/omitted;
Berserking canonical set equality both families + aura fallback;
gating readable→own-race only (Human/Dwarf/localized-Night-Elf/unknown/
Skyborne variants), secret→legacy-full fallback (count == templates,
never empty), absent→fallback; cache rebuild on transition + no churn;
skeleton hidden-by-gate + grey-if-forced; icon rebuild on
absent→readable via `PLAYER_REGEN_ENABLED` + no churn; aura
secret-at-init→readable rebuild (lists + live includeSpellIDs + container
recreated/stale hidden), readable-at-init no-churn (same list table, no
new group), readable→secret keeps list.

Mutation proofs (copies under `/tmp/opencode/racials_mut/`, pristine copy
re-verified green first: UH 616/0, aura 1107/0; scratch removed after
capture):

| Mutation | Command | FAIL output (headlines) | Exit |
|---|---|---|---|
| M1 primary swap reverted (Stoneform FOREVER 1259813→20594) | `lua5.1 tests/utility_hud_state.lua` | `FAIL racials: Stoneform FOREVER primary is 1259813 (got 20594…)`, ids family-only FAIL, `616 checks, 2 failed` | 1 |
| M2 gating removed (`true or slot_matches_race`) | same | `FAIL gating: Human does NOT merge Blood Fury`, Stoneform/Dwarf twins…, `616 checks, 7 failed` | 1 |
| M3 secret-fallback → empty (`readable = true` always) | same | `FAIL gating: secret token falls back to legacy ungated merge (got 0, want 14)`, Blood Fury fallback FAIL, skeleton-enumeration FAIL (+ pre-existing elunes_light known FAIL) | 1 |
| M4 aura rebuild removed (`if true then` in rebuild) | `lua5.1 tests/aura_icons_state.lua` | `FAIL race rebuild: Blood Fury appears after transition, no reload (got nil, want 1)`, live-ids + container FAILs, `1107 checks, 6 failures` | 1 |
| M5 ladder split — UH canonical mutated (26635 dropped) | UH suite | `FAIL berserking: canonical ladder is the union set`, `616 checks, 1 failed` | 1 |
| M6 ladder split — aura fallback mutated (20555 dropped) | aura suite | `FAIL racial: Troll -> Berserking (missing: 20555…)`, localized-fallback twin, `1107 checks, 3 failures` | 1 |
| M7 skeleton guard removed (`compute_spell_known` skeleton check) | UH suite | `FAIL skeleton: known gate hides skeleton despite default_known (got true, want false)`, `616 checks, 1 failed` | 1 |

## Residuals + operator probes (carried over, none invented)

From audit §6 probes (exact `/run` commands there), still open and gating
the skeleton/candidate dispositions above:

- **P1 roster** — closes G11/G12 (Worgen/Goblin/Pandaren/allied/Dracthyr/
  Earthen/Harronir/Draenei/BloodElf on Forever). Until it answers, those
  races get zero racial slots when readable (Drae/BloodElf classic slots
  remain for classic clients).
- **P2 id names** — closes G1–G6 + G9 names: 1259823, 1259812, 1259813,
  1259821, 1259719, 59752, 1259705, 1259686, 1259416 (+ Berserking ladder
  tail 26297/26296/26285/26284/26635/20555/20557/20558, Blood Fury tail
  33702/23234). Each named id promotes from `candidates` into its family
  bucket (one-row template edit; skeleton slots go live).
- **P3 Skyborne tokens** — confirms `WindshaperSkyborne` /
  `HighOrderSkyborne` file tokens + localized variants per character.
  Until then gating also accepts the `A.RACIAL`-mirrored spellings only;
  a mismatched real token safely falls back to the legacy ungated merge.
- **P4 race-token secrecy** — in/out of combat `UnitRace("player")`
  answers; decides how often the item-3 rebuild path fires in practice
  (implemented + pinned either way).
- **P5 Shadowguard / P6 classic-id Forever existence** — as audit §6.

Filed follow-ups (not this lane's files):

- **compat UnitRace wrapper (proposed shape, not added):** `api.UnitRace(
  unit)` returning `(file_token, localized)` with secret-refusal inside
  compat, mirroring `A.player_race_tokens`/`UH.player_race_tokens` —
  would let both call sites drop their rawget reads. Needs a compat-lane
  slot; behaviour identical.
- **Shaman weave Berserking convergence:** point
  `classes/shaman.lua:41` `WEAVE_BERSERKING_IDS` at the canonical ladder
  (or document why weave needs 26284/26285 only) once P2 names those ids;
  class-local file, separate lane.
- **Paladin CD probe Forever ids:** `CD_RACIAL_CANDIDATES` is classic-only
  by design today (audit G8; only its label was in this lane's scope) —
  extending it with Forever ids (1259813/1259799/1259812/1259821...) is a
  paladin-lane decision, probe-gated like the UH buckets.
- **WTS live-slot loss (accepted, fail-closed):** Human players lose the
  live Will to Survive slot on all families until P2 names 1259719/59752
  (slot enumerates as skeleton; dashboard toggle still follows the key).
  Same accepted shape as consumable skeleton buckets.

**Verdict:** landed, focused-green, mutation-proven (7/7 killed, pristine
re-verified). Forever primaries corrected (Stoneform 1259813, Eureka
1259812), race gating with secret fail-open-to-legacy + transition
rebuilds (UH cache/icons and aura lists/container), Skyborne gated with
the unconfirmed trio skeleton/omitted per kind evidence, one canonical
Berserking ladder shared by UH + aura, zero unconfirmed ids in any
ready-capable position, paladin label corrected. Parallel combo lane
untouched; wiring green at final run.
