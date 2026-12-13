# v2.2.8 build lane: left-side Class-Tools group fixes + hunter pet-low reminder (2026-12-13)

Lane: left-group (sole writer for its files). Operator ask: left-side group
check, "a reminder when pet is getting low it needs healed", every class
functions as intended. Spec: `bench/audit228_debuffs_topend_2026-12-13.md`
(§7 left group, §8 pet-low shape, §10 P1/P2 in this scope), cross-checked
against `bench/audit228_hud_2026-12-13.md` (dead guardian painter) and
`bench/buildout228_consumables_2026-12-13.md` (slot mechanics precedent:
nil-safe dashboard keys, fail-closed unknown faces). Every audit cite was
re-verified in-tree before building; audit line numbers were treated as
claims, not facts.

## Files changed (4, all in write scope)

| File | + | − |
|---|---|---|
| `class_tools_hud.lua` | 23 | 36 |
| `hunter_ui.lua` | 167 | 0 |
| `tests/class_tools_hud_state.lua` | 131 | 2 |
| `tests/hunter_state.lua` | 120 | 2 |

Not touched (off-limits honoured): `aura_icons.lua`, `stance_icon.lua`,
`classes/*.lua` (the pet-low producer lives in `hunter_ui.lua` on compat api
reads only), `dashboard.lua`, `compat.lua` (existing
`api.UnitHealth`/`api.UnitHealthMax` seams verified sufficient — see Item 3),
`config_presets.lua` (no new preset keys — nil-safe consumer reads only, see
Item 3 design note), `Libs/`, `*.toc`, `tests/run.sh`. No git operations;
full `run.sh` NOT run (orchestrator-owned).

## Item 1 — Warrior Expose Armor CTH slot (audit §7, §10 P1 #6)

Audit shape (`audit228_debuffs_topend:216,313-314`): a warrior
`kind="debuff"` EA slot can paint a rogue's Expose Armor through the CTH
any-source `HARMFUL` scan where the aura row's `HARMFUL|PLAYER` filter
structurally cannot. Verified in-tree: the CTH debuff painter scans
`unit="target"`, `filter="HARMFUL"` with no source restriction
(`class_tools_hud.lua:1112-1117` post-edit), and the restricted-row fallback
in `scan_slot_aura` (`:878`) already reports identity with no timing.

Structural trap the audit does not name (found in-tree, load-bearing): a
naive declaration would still never paint for a warrior, because
`CTH.layout` hides slots failing the spell-known gate and a warrior **never
learns Expose Armor** (`compute_spell_known` would answer false for every
ladder id). Fix shipped:

- Declaration appended to `CTH.SLOTS.WARRIOR` (`class_tools_hud.lua:111`):
  `key="expose_armor"`, `kind="debuff"`, `spell=8647`, ladder
  `{8647, 8649, 8650, 11197, 11198, 26996}`, `any_source=true`, no `show_cd`.
  Ladder = the rogue CTH slot's ladder (`:120`) plus 26996, the TBC rank the
  aura row carries (`aura_icons.lua:409` Expose Armor list, re-read in-tree).
- `compute_spell_known` gains an `any_source` early-true
  (`class_tools_hud.lua:245-251`), the totem-slot precedent: the slot is
  display-only, the scan decides present/absent, and the per-ability
  dashboard switch (`class_tools_hud_show_expose_armor`, nil = shown,
  `==false` hides, read in `layout`) still applies — pinned.
- Paint faces, all through the existing aura painter (no new painter):
  readable EA → active face with the client's honest countdown; secret EA
  row (sanitized `UnitAura` absent, raw fallback identity hit) → active
  identity face with cooldown and text hidden (no fabricated timing);
  unknown-secret (name and id both restricted) → dim inactive face (never
  fake-active); absent → dim.

## Item 2 — Paladin Retribution Aura identity slot (audit §2B, §10 P2 #8)

DB2 claim verified in the bench before building
(`audit228_debuffs_topend:100`): ladder `7294, 8990, 10298, 10299, 10300,
10301, 13008` all `"Retribution Aura"`, DurIdx21 = −1 ms (permanent).
In-tree corroboration re-read this lane: the vendored classic duration table
carries the classic subset as permanent
(`Libs/LibClassicDurations/classAbilities.lua:771`, `INFINITY` buff:
7294/10298/10299/10300/10301) and `classes/paladin.lua:5756-5780` confirms
10301 is Retribution Aura. 8990/13008 are Forever-DB2-only per the audit
(no classic cite in-tree); included per the audit ladder — harmless if a
classic client has no such aura id, and the name leg matches independently.
Permanent auras can never paint on the buff row (`aura_icons.lua:127-134`
max-duration exclusion, re-read), so the CTH identity slot is the only
surface, as the audit prescribes.

Shipped: declaration appended to `CTH.SLOTS.PALADIN`
(`class_tools_hud.lua:122`), `kind="buff"`, `spell=7294`, full DB2 ladder,
no `show_cd`. The existing aura painter needs no change: a permanent aura
reports duration 0, so the active face paints with cooldown and countdown
hidden — present/absent identity only, no duration claim. The spell-known
gate is deliberately **not** bypassed here (unlike Item 1): a paladin casts
this aura himself, so an unlearned paladin correctly hides the slot.

## Item 3 — Hunter pet-low Mend reminder badge (audit §8, §10 P1 #5)

### What existed (re-verified)

No `UnitHealth("pet")` caller in product code; BW/Frenzy badges read auras
only (`hunter_ui.lua` pet-badge section); the only Mend ids in tree were
mis-unit row candidates (`aura_icons.lua:353` ladder
136/3111/3661/3662/13542/13543/13544, re-read). Secrecy seam verified at
`compat.lua:980-999`: `api.UnitHealth`/`api.UnitHealthMax` degrade a secret
read to nil (never zero), and `api.health_max_may_be_secret`
(`compat.lua:1489-1506`) is the exact max-health secrecy probe. No
pet-specific seam was needed, so nothing stopped on that clause.

### Shipped design

- **Producer** (`hunter_ui.lua:245` region): `pet_low_state(db)` reads
  `api.UnitHealth("pet")` / `api.UnitHealthMax("pet")` only. Guard mirrors
  the sanctioned health-fraction pattern
  (`forever_guide.lua target_hp_fraction_below:685-709`, re-read): both
  numbers, `canaccessvalue` probed (nil-guarded form), max > 0,
  `health_max_may_be_secret("pet") == true` → unknown, division only on
  readable values.
- **States** (exposed on `ui.pet_low_state` / `ui.pet_low_pct` for tests and
  the diag-minded): `low` | `healthy` | `unknown` | `no_pet` | `dead` |
  `off`. Only `low` paints. `unknown` is the secret/nil face — hidden,
  never a fake-low and never a fake-ok. `no_pet` is the zero-max answer.
  `dead` (zero current, positive max) hides because Mend Pet cannot heal a
  dead pet (Revive Pet is a different action; flagged as a documented
  deviation-in-detail from the audit's bare "pct ≤ threshold" line — the
  audit's own "never a false Mend cue" rule covers it).
- **Threshold**: fraction key `hunter_pet_low_threshold` (0..1), nil or
  invalid → `PET_LOW_DEFAULT_THRESHOLD = 0.5` (the audit's suggested 50%,
  `audit228_debuffs_topend:249`). Boundary is at-or-below (50% exactly is
  low), pinned.
- **Toggle default — justified deviation check**: the audit shape says
  "Gate like siblings (`hunter_pet_low_badge_enabled == true`, options
  widget)" (`:250-251`). The brief allowed a shipped-on nil-safe default
  only if the audit shape says so; it says the opposite, so the badge ships
  **nil = off** (`~= true` hides) with **no new preset key** (absence reads
  off at the consumer, the house pattern for new toggles). The operator's
  "functional" requirement is met by the built, pinned driver; the options/
  dashboard widget is the filed follow-up below (both files are outside
  this lane's write scope, same as the trap badge's consumer-only history).
- **Surface**: `ui.update_pet_low_badge` (`hunter_ui.lua:2152`), a lazily
  created badge (`HunterPetLowBadge`, first low tick only — build-time
  widget census untouched, the OOM/LnL/trap pattern), driven by its own
  guarded site in `ui.update` (`:2406`) and hidden by `hide_all`
  (`:2342`). It extends the badge-row anchor chain one step left of the
  trap badge. Copy follows the neighbouring text badges: centred `MEND`
  text naming the heal action (the `VIPER`/`LnL` pattern), Mend Pet icon
  texture resolved best-effort from the client's spell data over the
  `aura_icons.lua:353` ladder (`:2137-2143`; text-only if a client answers
  no icon), gold glow shown while low (the existing badge glow).
- **Secrecy degradation either way**: on a client where pet health is
  readable the badge fires at ≤ threshold; where Forever restricts it,
  compat nils the reads and the badge stays hidden as `unknown`. Readability
  in Forever combat remains **UNVERIFIED** offline exactly as the audit
  states (`:261-267`: pet is player-controlled so max-health is expected
  readable per the `origin/forever` predicate docs the audit cites;
  `UnitHealth` itself carries no `SecretWhen*` predicate). Closing probe in
  Residuals.

## Item 4 — Dead guardian painter removed (audit §7; audit228_hud §5, §7 P3 #9)

Orchestrator-verified dead paint path removed from `class_tools_hud.lua`:
`paint_guardian_slot`, its `CTH.update` dispatch arm, its `paint_preview`
branch, the stale header claim that hunter tools included Summon Hawk /
Hunter's Mark (:8-9 pre-edit), and the "Guardian" word in the tracker
section header — grep-zero for `guardian` (case-insensitive) after, pinned
by a source-text pin in the suite. The hawk **tracker**
(`record_hawk_cast` / `get_active_hawks`) is untouched: Utility's
Summon Hawk slot reads it (`audit228_hud:421-423`).

## Item 5 — Hunter left-group verdict (traps-only): sound as-is, no CTH change

Audit §7 hunter row (`audit228_debuffs_topend:221`): traps only, with HM
upkeep on row+guide and the pet-low hole assigned to the hunter_ui badge
(Item 3). §6A confirms traps PRESENT on both CTH and the row (`:189`), HM
PRESENT on row+guide (`:187`). The audit's only hunter-CTH action items are
the pet-low surface (§8 — built in hunter_ui per the audit's own surface
pick, not CTH) and §10 P2 #11 declare-or-delete for the guardian painter —
the delete branch is shipped as Item 4. No other hunter CTH addition is
proposed anywhere in the audit, so the hunter left group is traps-only by
design and unchanged.

Per-class left-group re-check (audit §7 vs tree, only Items 1–2 were wrong):
warrior four upkeep slots present + EA now added; paladin seals/RF present +
Retribution now added; shaman totem clocks present (fallback-face cosmetics
are audit P3, untouched); druid FF/Demo/TF/Omen present (Lacerate/Rip/Rake
CTH adds are audit P3-optional, row owns them); rogue SnD/EA present
(Feint/Distract harmless classic carry-over); hunter traps-only (above).

## Tests & mutation evidence

Focused suites (in-tree; full `run.sh` NOT run):

| Command | Before | After |
|---|---|---|
| `lua5.1 tests/class_tools_hud_state.lua` | 76/0 | **107/0**, exit 0 |
| `lua5.1 tests/hunter_state.lua` | 2284 PASS | **2309 PASS**, exit 0 |
| `lua5.1 tests/dashboard_state.lua` (cross-check, loads stub CTH) | — | 483/0, exit 0 |
| `lua5.1 tests/forever_hud_templates_state.lua` (cross-check, real CTH census) | — | 595/0, exit 0 |
| `luacheck class_tools_hud.lua hunter_ui.lua tests/class_tools_hud_state.lua tests/hunter_state.lua` | — | 0 warnings / 0 errors |
| `luac5.1 -p` (4 touched files) | — | clean |

New pins: CTH — EA declaration (kind/ladder/any_source/no show_cd),
known-gate bypass layout under all-unknown EA ids, EA
present-readable/absent/secret-identity/unknown-secret faces, dashboard
switch still hides, Retribution declaration + permanent identity face
(no swipe/countdown) + absent dim, paladin count 4→5, guardian grep-zero +
`get_active_hawks` survival. Hunter — pet-low lazy creation/census (nil
toggle creates nothing, state `off`), low at 40% (MEND text, `icon_13544`
texture, glow), 50% boundary, healthy hide, custom 0.25 threshold key,
no-pet (`no_pet`) hide, dead hide, nil→`unknown` hide, secret-marker max
degrading through real compat to `unknown`, toggle-off hide. Sandbox
additions (both suites): CTH raw-aura fallback fixtures (`UnitAuraRaw`,
`auras_may_be_secret`, `secret_row`), hunter `pet_health` fixture +
Mend spell-data entry.

Mutation proofs (copies under `/tmp/opencode/left_group_mut/`; pristine copy
re-verified green first: CTH 107/0, hunter 2309 PASS; scratch removed after
capture):

| Mutation | Command | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 pet threshold inverted (`pct <= thr` → `pct > thr`) | `lua5.1 tests/hunter_state.lua` | `FAIL pet-low: the enabled low tick creates the badge lazily`, `FAIL pet-low: state reads low at 40% (got healthy, want low)`, `FAIL pet-low: 80% reads healthy (got low, want healthy)` | 1 |
| M2 EA presence inverted (warrior EA `kind="debuff"` → `"buff"`) | `lua5.1 tests/class_tools_hud_state.lua` | `FAIL WARRIOR EA slot: kind is debuff (got buff, want debuff)`, `FAIL WARRIOR EA present (readable): active face (got 0.55, want 1)`, `107 checks, 4 failed` | 1 |
| M3 paladin aura slot removed (declaration deleted) | same | `FAIL PALADIN: Retribution Aura identity slot declared`, `FAIL PALADIN: 5 slots (got 4, want 5)` ×2, `100 checks, 4 failed` | 1 |
| M4 warrior EA producer removed (`any_source=true` deleted; slot declaration kept) | same | `FAIL WARRIOR EA: slot lays out despite the spell being unknown (got false, want true)`, `FAIL WARRIOR EA slot: any_source bypasses… (got nil, want true)`, `107 checks, 6 failed` | 1 |

## Residuals / in-client probes (UNVERIFIED until run)

- **R1 — Pet health readability in Forever combat** (closes the §8 secrecy
  question; badge is fail-closed either way): with pet summoned, in combat:
  `/run print(UnitHealth("pet"), UnitHealthMax("pet"), C_Secrets.ShouldUnitHealthMaxBeSecret("pet"), UnitExists("pet"))`
- **R2 — Pet-low toggle widget**: `hunter_pet_low_badge_enabled` is
  consumer-only in this lane (nil = off). Options pass (option_tables) +
  dashboard card should add the switch like the sibling badges; until then
  the badge is enableable only by direct db write. Threshold key
  `hunter_pet_low_threshold` (fraction 0..1) likewise awaits its widget.
- **R3 — Dead-pet face**: `dead` state assumes a dead pet reads cur=0/max>0;
  confirm in-client (state field `ui.pet_low_state` distinguishes it).
- **R4 — EA/Retribution paint on Forever**: sea-trial grade — rogue EA on
  target lights the warrior slot (identity face under restriction);
  Retribution Aura up lights the paladin slot with no countdown on every
  family.
- **R5 — bars_state widget census**: not run here (focused-lane scope);
  build() is untouched and the badge is lazy, but the orchestrator's full
  harness is the census proof.

**Verdict:** landed, focused-green, mutation-proven. Warrior EA suppressor
and paladin Retribution identity now paint on the left group; the dead
guardian painter is gone; the pet-low Mend badge is built fail-closed
(opt-in, widget follow-up filed as R2).

## FOLLOW-UP (orchestrator repair, 2026-12-13) — pet-low gate flipped shipped-on

Orchestrator reconcile overruled the Item 3 nil = off reading: the BW/Frenzy
siblings carry preset + widget + dashboard surfaces, this badge (at ship
time) had none, and operator intent is that the reminder function. The
dashboard lane adds the preset default `true` + toggle in parallel
(`config_presets.lua`/`dashboard.lua` are not this lane's files).

- **Change** (`hunter_ui.lua` only): the single gate read
  (`update_pet_low_badge`, now `:2160`) flipped from
  `db.hunter_pet_low_badge_enabled ~= true` to
  `db.hunter_pet_low_badge_enabled == false` — nil/true/absent = on,
  explicit false = off. Grep confirms this is the only read of the key in
  the module (comments aside); the lazy creation path has no separate gate.
  Comments updated at the constants block (`:137-146`), the section header
  (`:2063-2072`) and inline at the gate: ships ON via the dashboard-lane
  preset default, threshold key unchanged. BW/Frenzy `== true` gates
  untouched; the deliberate difference is commented in both places (those
  paint whenever their aura is up; pet-low paints only at/below the health
  threshold, so shipped-on is harmless when healthy). Residual R2 is
  accordingly reduced to the dashboard lane's preset/widget landing.
- **Pins** (`tests/hunter_state.lua`, pet-low block reworked): healthy
  shipped-on first tick creates no widget (census shape held) with state
  `healthy`; nil key + 40% pet paints (badge created lazily, MEND/icon/glow,
  state `low`); explicit `true` phase paints; explicit `false` is the only
  `off`; clearing false back to nil re-activates. All threshold/no-pet/
  dead/unknown/secret pins unchanged apart from throttle-clock shifts.
  `lua5.1 tests/hunter_state.lua` **2313 PASS** (was 2309), exit 0;
  `luacheck hunter_ui.lua tests/hunter_state.lua` 0/0; `luac5.1 -p` clean.
- **Mutation** (`/tmp/opencode/left_group_repair_mut/`, pristine copy
  re-verified 2313 PASS first, scratch removed after capture): revert the
  gate to `~= true` → `FAIL pet-low: the nil toggle is shipped-on (low tick
  creates the badge lazily)`, `FAIL pet-low: nil toggle state is low
  (active, not off) (got off, want low)`, `FAIL pet-low: nil toggle runs
  the logic (healthy at 90%) (got off, want healthy)` + boundary/healthy
  cascade, exit 1. Pristine green.
