# v2.2.8 build lane: hunter pet-happiness FEED badge + ammo count badge (2026-12-13)

Lane: hunter-reminders (sole writer for its files). Operator ask: "are there
any other important reminders we should have similar to pet needing to be
healed". Spec: `bench/audit228_reminders_2026-12-13.md` §5A/§5B, §8 ranked
#1 (happiness FEED, S) + #4 (ammo, M-probe-first), §9.2/§9.3 probes;
pet-low semantics mirrored from `bench/buildout228_left_group_2026-12-13.md`
Item 3 + orchestrator shipped-on follow-up. Every audit cite was re-verified
in-tree / on-branch before building; audit line numbers treated as claims.

## Files changed (in write scope)

| File | Change |
|---|---|
| `hunter_ui.lua` | FEED + ammo badge sections beside pet-low; hide_all + guarded update sites |
| `compat.lua` | additive `api.GetPetHappiness()` only, inserted after `api.GetWeaponEnchantInfo` (before Unit identity) — narrow for the following weapon-enchant lane |
| `tests/hunter_state.lua` | sandbox fixtures (pet happiness / ammo) + FEED/ammo pin blocks |
| `tests/secret_guard_state.lua` | compat-wrapper pins (the suite home of the sibling item/identity wrappers) |

Not touched (off-limits honoured): `config_presets.lua`/`dashboard.lua`/
`option_tables.lua` (no preset keys — nil-safe consumer reads only, keys
filed in Residuals), `classes/*.lua`, aura/utility/class_tools, `Libs/`,
`*.toc`, `tests/run.sh`. No git operations; full `run.sh` NOT run
(orchestrator-owned).

## Return-domain evidence (verified this lane, origin/forever)

- `C_PetInfo.GetPetHappiness()` — `PetInfoDocumentation.lua:35-46` on
  `origin/forever`: `MayReturnNothing = true`, returns
  `{happiness, damagePercentage, loyaltyRate}` (all numbers, Nilable=false),
  **no SecretArguments / no SecretWhen\* predicate** on the registration.
- Domain 1/2/3 verified in Blizzard's own consumer
  (`Blizzard_FrameXML/PetHappiness.lua` on origin/forever): local `Attitude`
  enum `Mad = 1, Neutral = 2, Happy = 3` mapped to `PET_HAPPINESS1/2/3` +
  atlases `UI-PetMad/UI-PetNeutral/UI-PetHappiness`; `ShouldShow` hides on
  nil or an unmapped happiness value; consumer reads
  `C_PetInfo.GetPetHappiness()` for the active pet and formats
  `damagePercentage` into the tooltip verbatim (`PET_DAMAGE_PERCENTAGE`).
  So: nil = no pet / cannot answer; out-of-domain = hidden by Blizzard too.
- Item count seam verified pre-existing: `C_Item.GetItemCount`
  (`ItemDocumentation.lua:451-467` on origin/forever, `SecretArguments =
  AllowedWhenUntainted`, no SecretWhen predicate) already wrapped by
  `api.GetItemCount` (`compat.lua:2461`, pcall + is_secret → nil, the
  house shape). Slot-0 read already wrapped by `api.GetInventoryItemID`
  (`compat.lua:2132`). **No ammo compat wrapper was needed** — only the
  happiness probe is new.

## Item 1 — Pet-happiness FEED badge (audit §5A/§8 #1, P1-S)

- **Compat probe** (`compat.lua:2535`, `api.GetPetHappiness`): resolves
  `C_PetInfo.GetPetHappiness` via rawget at load (classic global
  `GetPetHappiness` fallback); pcall-wrapped; any secret field → nil;
  happiness must be a finite number (reuses compat's `is_finite_number`);
  damage/loyalty pass through only as finite numbers, else nil. Nil =
  unknown everywhere ("no pet / cannot answer"), never a reading.
- **Producer** (`pet_feed_state`, `hunter_ui.lua:2285`): re-guards the
  wrapper's returns (`api.is_secret` first, house order) and maps
  1 → `mad`, 2/3 → `ok`, nil/non-number/secret/out-of-domain → `unknown`.
  States exposed on `ui.pet_feed_state` / `ui.pet_feed_happiness` /
  `ui.pet_feed_damage`.
- **Threshold choice (documented): only Mad (happiness 1) paints.** The
  damage penalty is the Mad state (Blizzard tooltip semantics above);
  Neutral carries no penalty, so "needs feeding" urgency = Mad-only,
  matching the audit's recommendation (`audit228_reminders:283-285`).
- **Surface** (`ui.update_pet_feed_badge`, `hunter_ui.lua:2334`): lazy-created
  `HunterPetFeedBadge` on the first Mad tick (build-time census untouched,
  the pet-low pattern), own `pet_feed_scan_at` throttle at
  `BADGE_SCAN_INTERVAL`, Feed Pet icon best-effort from the client's spell
  data over ladder `{1584, 6991}` (`hunter_ui.lua:156`; text-only if no
  icon answers), gold glow while Mad. Text = client-reported damage when
  it answers non-zero (`"FEED -25%"`-style, `%.0f`), else plain `"FEED"` —
  never an invented number. Damage sign convention remains §9.2-probe
  territory (see Residuals); the value is displayed exactly as reported.
- **Gate: shipped-on nil-safe** (`hunter_ui.lua:2337`):
  `hunter_pet_feed_badge_enabled == false` hides, nil/true shows — the
  pet-low rationale verbatim (paints only when the pet is actually
  unhappy). No preset key added (lane scope); the surface pass files the
  toggle (Residuals).

## Item 2 — Ammo count badge (audit §5B/§8 #4, probe-gated M)

- **Producer** (`ammo_state`, `hunter_ui.lua:2417`): slot-0 item via
  `api.GetInventoryItemID(0)` → `api.GetItemCount(thatID)`. Slot 0 empty
  falls back to Thorium Headed Arrow 18042 (the ammo every Forever hunter
  sim specifies; audit §5B) **only on a positive answered count** — a zero
  for 18042 with no slot-0 item may mean other arrows are equipped, so it
  reads `no_ammo` (hidden), never fake-low. A count the API answers (0
  included) for the equipped item is real: `ready` with that count.
  Nil/secret count → `unknown` (hidden, never fake 0). States on
  `ui.ammo_state` / `ui.ammo_count` / `ui.ammo_low`.
- **Surface** (`ui.update_ammo_badge`, `hunter_ui.lua:2448`): lazy-created
  `HunterAmmoBadge`, same throttle/pattern as FEED. Text = the plain count
  (`%.0f` — no "shots remaining" derivation; consumption is unproven and
  the copy claims count only). Icon follows the counted item via
  `api.GetItemIcon` (best-effort). Low state: count <=
  `hunter_ammo_low_threshold` (nil/invalid → `AMMO_LOW_DEFAULT_THRESHOLD
  = 100`, `hunter_ui.lua:168`; negative/invalid keys fall back) adds the
  glow; **the count text paints whenever the count is known** (readout),
  glow marks urgency. Answered 0 therefore renders as `"0"` + glow (low).
- **Gate: shipped-on nil-safe** (`hunter_ui.lua:2451`):
  `hunter_ammo_badge_enabled == false` hides, nil/true shows (pet-low
  mirror; no preset key in this lane).
- **Badge row:** FEED sits left of the pet-low badge; ammo sits left of
  FEED (else left of pet-low). Implemented via one shared
  `reminder_row_anchor` chain (BW → Frenzy → OOM → LnL → trap → pet-low →
  right-neighbour). Pet-low's own anchor chain and code are untouched; no
  existing badge/driver behaviour changed beyond the new guarded sites
  (`hunter_ui:pet_feed_badge`, `hunter_ui:ammo_badge`) and `hide_all`
  entries.

## Tests & mutation evidence

Focused suites (in-tree; full `run.sh` NOT run):

| Command | Before | After |
|---|---|---|
| `lua5.1 tests/hunter_state.lua` | 2313 PASS | **2372 PASS**, exit 0 |
| `lua5.1 tests/secret_guard_state.lua` | 529 (537 − 8 new pins) | **537 PASS**, exit 0 |
| `lua5.1 tests/bars_state.lua` (cross-check, widget census) | — | **1372 PASS**, exit 0 |
| `luacheck compat.lua hunter_ui.lua tests/hunter_state.lua tests/secret_guard_state.lua` | — | 0 warnings / 0 errors |
| `luac5.1 -p` (4 touched files) | — | clean |

New pins — hunter_state: FEED census shape (happy first tick creates no
widget), Mad paints (FEED -25% text, `icon_1584`, glow, state fields),
Neutral hides, Mad-without-damage paints plain FEED, nil → unknown hides,
out-of-domain (0) → unknown hides, secret-marker happiness degrades
through real compat to unknown, explicit false = only off, nil
re-activates, pet-low state independent. Ammo: ready count renders (text,
`itemicon_18042`, no glow at 250), 42 → glow low, exactly-100 boundary
low (at-or-below), answered 0 renders `"0"` low (ready, not unknown), nil
count → unknown hides (never fake 0), secret count → unknown via compat,
custom threshold key 10 de-lows 42, slot-0-empty 18042 fallback (77
paints; 0 → `no_ammo` hidden), explicit false off / nil re-activates.
Sandbox additions (opt-in, existing builds unaffected): `pet_happiness`
C_PetInfo fixture, `ammo` GetInventoryItemID/C_Item fixtures, Feed Pet
spell-data entry. secret_guard: compat triple pass-through, nil, secret
number (900130), throwing probe, non-number, absent-probe nil.

Mutation proofs (copies under `/tmp/opencode/hunter_rem_mut/`; pristine
copy re-verified green first: hunter 2372, secret_guard 537; scratch
removed after capture):

| Mutation | Command | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 happiness threshold inverted (`happiness == 1` → `~= 1`) | `lua5.1 tests/hunter_state.lua` | `FAIL pet-feed: a happy shipped-on tick creates no widget (census holds)`, `FAIL pet-feed: nil toggle runs the logic (happy reads ok) (got mad, want ok)`, `FAIL pet-feed: state reads mad at happiness 1 (got ok, want mad)`, `FAIL pet-feed: happiness 2 (Neutral) reads ok (got mad, want ok)` | 1 |
| M2 ammo nil⇒0 fake path (`return "unknown", nil, item_id` → `return "ready", 0, item_id`) | `lua5.1 tests/hunter_state.lua` | `FAIL ammo: nil count reads unknown (got ready, want unknown)`, `FAIL ammo: nil count hides the badge (never fake 0)`, `FAIL ammo: secret count never paints fake 0` (+2 cascade) `5 of 2372 checks failed` | 1 |
| M3 compat secret-guard removed (`is_secret(...)` clauses deleted from `api.GetPetHappiness`) | `lua5.1 tests/secret_guard_state.lua` | `FAIL pet happiness secret: reports unknown (nil) (got 900130, want nil)`, `1 of 537 checks failed` | 1 |

## Residuals / probes still owed (UNVERIFIED until run)

- **R1 — Surface toggles (presets pass):** consumer keys shipped nil-safe
  here with NO preset/dashboard rows (off-limits this lane):
  `hunter_pet_feed_badge_enabled` (explicit false hides),
  `hunter_ammo_badge_enabled` (explicit false hides),
  `hunter_ammo_low_threshold` (count, nil/invalid → 100). The follow-up
  surface pass should add preset defaults + widgets like the pet-low row.
- **R2 — §9.2 happiness probe:** `/run print(C_PetInfo.GetPetHappiness())`
  with pet summoned — confirm 1/2/3 scale in-client and the
  damagePercentage sign convention behind the `FEED -25%` text (branch
  semantics above say the value is client-reported verbatim; the badge
  fails closed to hidden/unknown until the API answers).
- **R3 — §9.3 ammo consumption probe (still owed, load-bearing for the
  "reminder" claim):** equip bow, empty slot 0, fire Auto Shots;
  `/run print(GetInventoryItemID("player",0))` before/after. The badge
  displays the plain count either way (count semantics only, no
  "shots remaining" claim); if Forever ranged weapons fire without ammo,
  the surface pass should reconsider the shipped-on default.
- **R4 — Pet-happiness / ammo readability in Forever combat:** both reads
  are predicate-free per branch docs and compat nil-degrades, so the
  badges fail closed (hidden, states `unknown`) if a client restricts
  them; in-client confirmation is sea-trial grade.

**Verdict:** landed, focused-green, mutation-proven. FEED paints only at
Mad with client-reported damage; ammo shows the plain answered count
(nil hidden, answered 0 low) with the count-only copy. Awaiting
orchestrator reconcile (diff + full harness + checkpoint commit).
