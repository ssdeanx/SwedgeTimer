# v2.2.8 build lane: consumable slots in the Utility HUD group — HU-12 (2026-12-13)

Lane: consumables (sole writer for its files). Operator decision (item 4):
"Consumable slots in the utility group (HU-12), yes/no?" → "yes, and stay
6-class". Caller interpretation (labelled, subordinate): healing potion +
DPS potion + healthstone for all six shipped classes, Forever-first, classic
unbroken, fail-closed unknown faces.

Baseline: previous lane (dedupe-auras) reconciled 64/0; this lane built on
that tree as-is. Every brief cite was re-read in-tree or re-checked against
`/home/sam/wow-ui-source` (`origin/forever` e52e9b10a, `classic_era` 8165d4cd6)
before use; audit line numbers were treated as claims.

## Files changed (5, all in write scope)

| File | + | − |
|---|---|---|
| `utility_hud.lua` | 341 | 3 |
| `compat.lua` | 8 | 3 |
| `tests/utility_hud_state.lua` | 215 | 2 |
| `tests/dashboard_state.lua` | 16 | 2 |
| `tests/secret_guard_state.lua` | 12 | 5 |

Not touched (verified in scope decision): `config_presets.lua` (no new
default keys needed — see §Design), `dashboard.lua` (derivation already
enumerates item-kind slots — see §Dashboard), `config.lua`, `classes/*.lua`,
`hud.lua`, `class_tools_hud.lua`, `aura_icons.lua`, `bars.lua`,
`option_tables.lua`, `Libs/`, `*.toc`. No git operations; full `run.sh` not
run (orchestrator-owned).

## Research evidence

### Client API truth (branch-cited)

| API / claim | forever (`origin/forever`) | classic_era |
|---|---|---|
| `C_Item.GetItemCooldown(itemInfo) -> start, duration, enable` | `Blizzard_APIDocumentationGenerated/ItemDocumentation.lua:434-448`; `SecretArguments = "AllowedWhenUntainted"` (:436); **no `SecretWhen*` predicate on the function** | Absent from classic_era `ItemDocumentation.lua` (its `GetItem*` list has no Cooldown entry); runtime alias only via the deprecation shim `Blizzard_DeprecatedItemScript/Deprecated_ItemScript.lua:52` (`GetItemCooldown = C_Item.GetItemCooldown`, `loadDeprecationFallbacks`-gated) |
| `C_Container.GetItemCooldown(itemID) -> start, duration, enable` | `ContainerDocumentation.lua:337` (same triple, no SecretWhen) | `ContainerDocumentation.lua:292` (triple, `MayReturnNothing`, no SecretWhen) |
| `C_Spell.GetItemCooldown(itemID) -> SpellCooldownInfo` | `SpellDocumentation.lua:122-138`, no `SecretWhenCooldownsRestricted` | n/a (no `C_Spell.GetItemCooldown` in classic_era SpellDocumentation) |
| Contrast: `GetSpellCooldown` secrecy | `SpellDocumentation.lua:309-313` carries `SecretWhenCooldownsRestricted = true` (:312) — item cooldowns deliberately do **not** carry it | `SpellDocumentation.lua:107-111` (classic_era): no SecretWhen at all |

Reading: **no documented secrecy predicate exists for item cooldowns on
either branch.** That is *not* proof the returned numbers are readable in
Forever combat — hence the fail-closed design below (compat reports
`restricted` whenever a value is secret, and the slot paints grey).
UNVERIFIED in-client (probe in §Residuals): whether Forever hands back
secret numbers from `C_Item.GetItemCooldown` while spell cooldowns are
restricted, and which probe compat binds on Era (`C_Item` vs classic global).

Existing seams traced first (brief order):
- `compat.lua` already wraps `GetItemCount` (nil = unknown, `compat.lua:2454-2463`),
  `GetItemIcon` (:2396-2405, via `C_Item.GetItemIconByID` first) and
  `GetItemCooldown` (:2468ff, `C_Item`-first, global fallback). **Gap:**
  the old `GetItemCooldown` collapsed secret/throwing/absent reads to the
  idle triple `(0,0,0)` — indistinguishable from "ready", which a HUD slot
  must never show for an unknown read. The inventory twin
  `api.GetInventoryItemCooldown` (:2157-2176) already solved this with an
  additive 4th `restricted` return; no existing seam could tell the HUD
  "unknown", so the narrow compat change in §Compat was required.
- Spell-based tracking was rejected (tradeoff): the corpus rows are item
  casts (`castSpell itemId`, `other.*_potion`, `offensivePotId`); the
  practice common-ability spell ladders (e.g. healing potion use-effect
  spells 439/440/441/2024/4042/17534, `classes/druid.lua:5344-5351` and
  siblings) are not spellbook-known spells, so UH's spell-known gate would
  hide a spell-kind consumable slot forever, and Forever use-effect spell
  ids have no corpus cite at all. Item-based reads the documented item
  APIs above and gates on bag count instead.
- `hud.lua` trinket restricted pattern and UH's own restricted grey face
  (`utility_hud.lua` numeric path, "Restricted without duration object ->
  unknown grey face") were reused as the paint precedent.

### Item-id evidence table (id → cite, or skeleton + probe)

Corpus = `docs/apls_forever_2026-12-10/` (wowsims/forever @0bc8bf06) and
`docs/apls_tbc_2026-12-10/` (classic TBC). Sim display names
(`major_frenzy_potion`, `MajorFrenzyPotion.id`) are **not** ids; only rows
with a numeric id plus a name/role link were shipped.

| Slot | Bucket | IDs shipped | Cite | Status |
|---|---|---|---|---|
| Healthstone | FOREVER | 9421 | Name-encoded `MajorHealthstone9421` (`druid/feralbear/presets.ts:38`, `warrior/protection/presets.ts:110`); cast at ≤30% health `warrior/protection/default.apl.json:23`; named row `druid/feralbear/adaptive.apl.siml:55-59` | CONFIRMED |
| Healthstone | TBC | 22105, 22788 | `22105, // Healthstone` (`druid/feralbear/presets.ts:115`, TBC corpus) + cast `druid/feralbear/default.apl.json:16`; 22788 as `conjuredId` (`warrior/shared/presets.ts:45`, `shaman/enhancement/presets.ts:150`, `warlock/dps/presets.ts:229`) | CONFIRMED (22105 named; 22788 conjured-role) |
| Healthstone | CLASSIC (Era/Wrath/Cata/Mists/Retail/Unknown) | — | No Era-family numeric cite exists in this repo (2026-11-03 corpus is the Forever snapshot per `docs/apls_forever_2026-12-10/_README.md`, not Era) | **SKELETON** + probe P3 |
| Healing potion | FOREVER | — | No Forever APL casts a healing (health) potion by name; sim `potions` lists carry unnamed numerics (`warlock/dps/builds/destro.build.json` consumables.potions) | **SKELETON** + probe P1 |
| Healing potion | TBC | 22797 | Cast at ≤30% health immediately after the cited 22105 healthstone in `warrior/protection/default.apl.json:20-21` and `druid/feralbear/default.apl.json:16-17` — corpus-role inference only, **no name cite** | **INFERRED** + probe P2 (strip this row if the name probe fails) |
| Healing potion | CLASSIC | — | No numeric name→item cite in repo | **SKELETON** + probe P1/P3 |
| DPS potion — WARRIOR | FOREVER | 5631, 5633, 13442 | `selectedPotion` ladder under both potion slots (`warrior/dps/arms.apl.json:69-70`, same in fury/fury_2h) | CONFIRMED |
| DPS potion — DRUID | FOREVER | 5631, 5633, 13442, 250937 | Rage ladder as above + `offensivePotId: Consumables.MightyRagePotion.id` (`druid/feralbear/presets.ts:48`, `:41` feralcat); 250937 for balance spellblasting (next row) | CONFIRMED / chain below |
| DPS potion — PALADIN, SHAMAN (DRUID balance) | FOREVER | 250937 | Corpus-internal chain: `warlock/dps/builds/*.build.json` `offensivePotId=250937` numeric + `warlock/dps/presets.ts:82` `offensivePotId: Consumables.MajorSpellblastingPotion.id`; paladin ret `offensive_pot major_spellblasting_potion` (`paladin/retribution/builds/*.siml:15`), druid balance `defaults.siml:40` | CONFIRMED-BY-CHAIN + probe P4 |
| DPS potion — ROGUE, HUNTER | FOREVER | — | Major Frenzy by name only (`rogue/dps/presets.ts:175`, `hunter/dps/defaults.siml:27`); no numeric id anywhere in the Forever corpus | **SKELETON** + probe P5 |
| DPS potion — all six | TBC | WARRIOR/PALADIN/DRUID {22838,22849}, ROGUE/HUNTER {22838}, SHAMAN {22838,22839} | `potId` numerics with name comments: 22838 `// Haste Potion` (`hunter/dps/presets.ts:270`, `shaman/enhancement/presets.ts:146`); 22839 `// Destruction Potion` (`shaman/elemental/presets.ts:126`); 22849 `// Ironshield Potion` (`druid/feralbear/presets.ts:114`, `paladin/protection/presets.ts:127`); per-class potId rows (`warrior/shared/presets.ts:42`, `rogue/dps/presets.ts:65`, `paladin/retribution/presets.ts:134`) | CONFIRMED |
| DPS potion — all six | CLASSIC | — | No Era-family numeric cite in repo | **SKELETON** + probe P3/P5 |

Out of scope deliberately: Thistle Tea (rogue, item 7676 in
`rogue/dps/default.apl.json:25`) is a separate audit gap (§5.5 of the HUD
audit), not one of the three HU-12 slots; Greater Stoneshield defensive
potion (tank `defensive_pot`, name only) likewise. Forever resource
(mana/rage) potions (e.g. Major Mana 13444, `priest/healer/builds/*.json`
`resourcePotId=13444`) are not the brief's "healing potion" slot.

## Design decisions

- **Common slots, racials-shaped merge.** `UH.CONSUMABLE_SLOTS` templates
  merged in `UH.get_slots` after `UH.RACIAL_SLOTS` (verified current shape:
  base `:71-157`, racials `:159-176`, merge formerly `:312-327`), resolved
  per (class, family bucket) by `UH.resolve_consumable_slot`. Buckets:
  `FOREVER` | `TBC` | `CLASSIC` (everything else). Resolved copies carry
  `{key, title, kind="item", items={...}}` — deliberately `items`, not
  `ids`, so spell-id consumers (e.g. `tests/forever_hud_templates_state.lua`
  side-spell census) are unaffected.
- **Known gate = bag state.** `compute_item_known`: no items → hidden
  (skeleton, see below); any readable count > 0 → shown; any unknown count
  or restricted read → shown (fail-visible, the spell-unknown rule);
  otherwise a live item cooldown keeps it visible (post-use). Item slots
  bypass `known_cache` (bag counts change without `SPELLS_CHANGED`).
- **Skeleton presentation (deviation, flagged):** layout hides skeleton
  slots (unknown counts as not-known, exactly like an unlearned racial),
  but the slot enumerates in `get_slots`/dashboard and `paint_item_slot`
  paints the desaturated unknown face if ever displayed (design preview /
  forced show) — never ready, never numbered. Rationale: a permanently
  visible blank grey box (no texture exists without an id) on every
  Era/Forever-rogue user was rejected against the brief's parenthetical;
  fail-closed is preserved (pin 8e). Orchestrator may flip visibility in
  `compute_item_known` (one return) if the visible-grey reading is wanted.
- **Paint.** First carried item (count > 0) owns icon/count/cooldown;
  else first item with a live readable cooldown (post-use display); stack
  count on the existing `count_text`. Restricted/unknown/skeleton → grey
  unknown face (desaturate, hide swipe+text+count) — there is **no item
  duration-object API** on either branch (ItemDocumentation/
  ContainerDocumentation carry no duration-object return), so grey is the
  terminal restricted face for items. Text binding released on grey.
- **Bag freshness.** Driver registers `BAG_UPDATE_DELAYED` (stance_icon
  optional-event pattern: present `C_EventUtils.IsEventValid` must accept
  it, probe-less classic registers directly) and re-runs `UH.layout` so
  pickups appear / spends-to-zero disappear without reload.
- **Secret hardening on the existing spell path.** Both bare calls in
  `utility_hud.lua` are now guarded to the `forever_guide.lua` pattern:
  `canaccessvalue and canaccessvalue(duration)` (was :826) and
  `canaccessallvalues and canaccessallvalues(start, duration)` (was :894,
  same audit §5 smell, same one-line shape). Pinned by 8h (globals absent:
  init+update must not throw).
- **Defaults.** No `config_presets.lua` change: consumable toggles are the
  house nil-safe dashboard keys `utility_hud_show_consumable_<slot>`
  (absent = shown when carried, `== false` hides), identical contract to
  every other UH per-ability switch; shipping explicit `false` defaults
  would contradict the operator's "yes" and the nil=on house rule.
  `UH.DEFAULTS` unchanged, so the defaults-parity pin (test §1) is intact.
- **Class isolation.** No `ST.<CLASS>` reference added to shared code
  (grep of the diff: none; `tests/wiring_check.lua` §10 green, 930 checks).
  DPS-potion class variance lives in data (`items_by_class`), resolved
  from the `class` argument `get_slots` already receives.

## Compat change (justified, narrow)

`api.GetItemCooldown` gains the additive 4th return `restricted`
(true on no-probe / throwing / secret reads, omitted-nil on readable),
exactly mirroring `api.GetInventoryItemCooldown`'s established contract.
First three returns unchanged; existing callers (`classes/rogue.lua:537`
tea, `:565` bandage) ignore the 4th. Justification: no existing seam could
distinguish "ready" from "hidden timing" (secret collapsed to `(0,0,0)`),
and the brief forbids painting unknown as ready. Pins added in
`tests/secret_guard_state.lua` (the suite that owns this wrapper's
contract): readable → flag nil; secret → idle triple + `true`; throwing →
`true`; absent probes → `true`; blank non-secret read → nil.

## Dashboard derivation (verified, no dashboard.lua change)

`dashboard.lua` ability sections (`:1798-1820`) enumerate
`uh_mod.get_slots(active_cls)`; `ability_section` (`:1725-1774`) requires
only a non-empty string `key` (title falls back to key) — item-kind slots
enumerate automatically, verified end-to-end by a new pin in
`tests/dashboard_state.lua`: the stub utility list gains an item-kind
consumable slot, the card count goes 7 → 8, the card renders ON with an
absent key and writes `utility_hud_show_consumable_healthstone = false`.
Residual cosmetic: `dashboard_slot_icon` (`dashboard.lua:312-349`) has no
item branch, so an item-kind card shows the placeholder swatch (the switch
itself works). Adding an `api.GetItemIcon` branch there is a 4-line
follow-up for the dashboard lane; out of this lane's scope clause
("only if switches fail to derive" — they do not fail).

## Tests & mutation evidence

Focused suites (exact commands, run in-tree; full `run.sh` NOT run):

| Command | Result |
|---|---|
| `lua5.1 tests/utility_hud_state.lua` | 364 checks, 0 failed, exit 0 |
| `lua5.1 tests/dashboard_state.lua` | 69 checks, 0 failed, exit 0 |
| `lua5.1 tests/secret_guard_state.lua` | PASS (529 checks), exit 0 |
| `lua5.1 tests/forever_hud_templates_state.lua` | 209 checks, 0 failed, exit 0 |
| `lua5.1 tests/wiring_check.lua` | 930 checks, 0 failures, exit 0 |
| `luac5.1 -p` (5 touched files) | clean |
| `luacheck utility_hud.lua compat.lua tests/utility_hud_state.lua tests/dashboard_state.lua tests/secret_guard_state.lua` | 0 warnings / 0 errors in 5 files |

New pins (utility §8): presence + `kind=item` + dashboard-title for all
3 slots × 6 classes; exact id ladders per bucket (FOREVER/TBC/CLASSIC×6
families, per class for DPS); carried-potion paint (icon texture, swipe
start/dur, countdown text, count text); unknown-count grey; restricted-CD
grey; skeleton hidden-by-layout + grey-if-shown; readable-0 hides,
post-use CD stays; toggle nil/false/nil; canaccess-absent no-throw;
BAG_UPDATE_DELAYED pickup shows.

Mutation proofs (copies under `/tmp/opencode/consumables_mut/`, pristine
copy re-verified green first: utility 364/0, dashboard 69/0,
secret_guard 529 PASS; scratch removed after capture):

| Mutation | Command | FAIL output (verbatim headlines) | Exit |
|---|---|---|---|
| M1 family swap (`FOREVER`↔`TBC` buckets in `consumable_bucket`) | `lua5.1 tests/utility_hud_state.lua` | `FAIL HUNTER FOREVER healthstone ids (got {22105,22788})`, `FAIL WARRIOR TBC DPS potion ids (got {5631,5633,13442})`, … `364 checks, 47 failed` | 1 |
| M2 unknown→ready (`paint_unknown` desaturate true→false) | same | `FAIL consumable: unknown count paints grey (unknown is not ready) (got false, want true)`, restricted + skeleton FAILs, `364 checks, 3 failed` | 1 |
| M3 slot-merge removal (consumable loop deleted from `get_slots`) | same | `FAIL HUNTER FOREVER: slot consumable_healing_potion present in get_slots`, … `FAIL consumable: warrior DPS potion icon exists` | 1 |
| M4 compat restricted drop (secret branch returns no 4th value) | `lua5.1 tests/secret_guard_state.lua` | `FAIL item cooldown secret: restricted flag set (unknown is not ready) (got nil, want true)`, throwing twin, `2 of 529 checks failed` | 1 |
| M5 dashboard derivation guard (bonus: skip `kind=="item"` in `ability_section`) | `lua5.1 tests/dashboard_state.lua` | `FAIL dashboard abilities: 3 Main + 3 Utility (incl. item-kind consumable) + 2 Class Tools icon cards (got 7, want 8)`, `FAIL dashboard abilities: the item-kind Healthstone card exists`, `67 checks, 2 failed` | 1 |

## Residuals / in-client probes (UNVERIFIED until run)

All probes are `/run`-pasteable on the named client; until they answer,
the affected bucket stays skeleton/inferred as marked above.

- **P1 — Forever + Era healing-potion item ids.** On each client:
  `/run for _,id in ipairs({118,858,3928,13446,18839,18841}) do print(id, GetItemInfo(id)) end`
  (candidates are the unnamed numerics in the Forever sim potions list,
  `warlock/dps/builds/destro.build.json` consumables.potions). Pin the id
  whose name is the top-tier healing potion for that client into the
  FOREVER / CLASSIC healing buckets.
- **P2 — TBC 22797 name confirmation.**
  `/run print(GetItemInfo(22797))` on TBC — must read "Major Healing
  Potion" (or the shipped tier name); if it names anything else, delete
  `22797` from the TBC healing bucket (slot becomes a skeleton, one row).
- **P3 — Era/Wrath healthstone + DPS/healing ids.**
  `/run for _,id in ipairs({5512,9421}) do print(id, GetItemInfo(id)) end`
  on Era (5512/9421 are the Forever conjured-ladder numerics,
  `warlock/dps/builds/destro.build.json` conjuredItems) to test whether
  Era retains them; same shape for DPS ladders per class.
- **P4 — Forever 250937 name.** `/run print(GetItemInfo(250937))` on
  Forever — must read "Major Spellblasting Potion"; otherwise remove it
  from paladin/shaman/druid FOREVER DPS buckets (they become skeletons).
- **P5 — Forever Major Frenzy numeric id.** Scan bags in-client:
  `/run for b=0,4 do for s=1,36 do local l=GetContainerItemLink(b,s) if l and l:find("Frenzy") then print(b,s,l) end end end`
  then `/run print(GetItemInfo(<id>))` to confirm, and pin into
  rogue/hunter FOREVER DPS buckets.
- **P6 — Forever item-cooldown secrecy.** In combat with a tracked potion
  on cooldown: `/run print(GetItemCooldown(9421))` (expect readable
  numbers, or secret values → slots paint grey, which is correct but
  worthless; upgrade path would be `C_Spell.GetItemCooldown`'s
  SpellCooldownInfo table, `SpellDocumentation.lua:122`, if that proves
  readable) and `/run print(GetItemCount(9421))`.
- **P7 — Era item probe binding.** `/run print(canaccessvalue, C_Item and C_Item.GetItemCooldown, GetItemCooldown)` on classic_era to record
  which compat probe answers (affects only the restricted-vs-readable
  face; both paths are fail-safe).
- Dashboard item-icon placeholder (dashboard_slot_icon item branch) —
  cosmetic follow-up for the dashboard lane, switch itself verified.
- Thistle Tea / Stoneshield / resource-potion slots remain unshipped
  (separate gaps, not HU-12's three).

**Verdict:** landed, focused-green, mutation-proven; Forever healthstone +
rage/spellblasting DPS pots and all TBC buckets live on corpus-cited ids;
Forever rogue/hunter DPS, all healing-potion (except inferred TBC), and
non-TBC classic buckets are fail-closed skeletons pending P1–P5.
