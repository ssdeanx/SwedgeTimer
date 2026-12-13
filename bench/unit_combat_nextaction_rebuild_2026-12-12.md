# UNIT_COMBAT verification + dashboard HUD switches + Next Action Dec-APL rebuild — 2026-12-12

Captain-led pass, four read-only scout lanes + captain cross-checks against
`origin/forever` (1.60.1.71309). Companion to
`bench/rgx_lrc3_audit_2026-12-12.md`. No files under `Libs/` edited.

## 1. UNIT_COMBAT / Blizzard SwingTimer truth (origin/forever)

- **Blizzard's own Forever swing bars do NOT use UNIT_COMBAT.** `Blizzard_SwingTimer.lua`
  registers `PLAYER_SWING` dynamically + shared `UNIT_ATTACK_SPEED` /
  `WEAPON_SLOT_CHANGED` / `PLAYER_IN_COMBAT_CHANGED` / `PLAYER_ENTERING_WORLD`
  (gated on the `showSwingTimer` CVar). `swing_source.lua` mirrors this surface and
  is strictly stronger (secret/malformed duration recovers from equipped speed;
  haste rescale on `UNIT_ATTACK_SPEED` that Blizzard lacks — D6 UNVERIFIED in-client).
- **UNIT_COMBAT is victim-side combat feedback only** (census: 3 files —
  `UnitDocumentation.lua:4171` definition, `PlayerFrame.lua:74,121`, `PetFrame.lua:47,111`).
  Payload `(unitTarget, event, flagText, amount[SecretValue=true], schoolMask)`,
  synchronous, unit-filtered by registration. Subevents per the sole consumer
  `CombatFeedback.lua`: `WOUND/HEAL/ENERGIZE/IMMUNE/BLOCK` + `MISS/DODGE/PARRY/...`
  text keys. Amount is secret: pass by identity to a sink, never compare/arithmetic.
- SwedgeTimer had **zero** UNIT_COMBAT references; Forever swing timing was already
  correct via PLAYER_SWING. The real Forever gaps were CLEU-only *state* features.

### Defects fixed this pass

- **D3 (adopted UNIT_COMBAT): incoming-parry haste.** Classic path is
  CLEU `SWING_MISSED/PARRY` only — dead on Forever, MH bar overestimated remaining
  by up to 40% of speed after a parry. Now: dedicated frame,
  `RegisterUnitEvent("UNIT_COMBAT","player")`, FOREVER-family + `IsEventValid==true`
  gated (classic keeps CLEU — a second source would double-apply); handler
  secret-checks unit/action before comparing, ignores `amount` entirely, calls the
  existing `apply_parry_haste()`. (`main.lua` ST:UNIT_COMBAT +
  registration block.)
- **D1 (HIGH): paladin Forever HoW window dead.** `guide_last_auto_at` was stamped
  only in the CLEU `note_swing_landed`; `auto_age_seconds` stayed nil so the
  `<0.2s` HoW leg could never arm. Forever MH swing receipts now stamp it
  (forever engine + mainhand only; classic landing semantics untouched).
- **D4: twist sound latch** cleared on the same Forever receipt (cue was
  once-per-session). Attempt/score stay CLEU-only by design — UNIT_COMBAT cannot
  identify the sealing hit (no spell id; white-hit collisions), faking scoring
  would be worse than the honest "classic-line only" notice.
- **D2: warrior Bloodthrill producer.** `inputs.bloodthrill_active` had no live
  producer (tests only) — FG's direct clause was dead; the gather now publishes
  the armed window stamp. The Bloodthrill aura name itself remains UNCONFIRMED
  in-client (sea-trial item); UNIT_COMBAT DODGE adoption stays optional/guarded
  behind that evidence (raid false-arm risk documented in scout report §4.2 —
  not adopted this pass).
- **D7: shaman Maelstrom stacks vanished under secret rows.** Sanitized walk
  degrades a row with any secret field (count included) to absent → stacks read 0
  → weave marker used unreduced cast time. Added a raw-identity second walk
  (`UnitAuraRaw`, secret-first, regime-gated on `auras_may_be_secret`) mirroring
  the warrior-shout pattern: proven identity with unreadable count →
  `weave_mw_stacks = nil` (unknown, marker/cue hide) + observed latch; secret
  identity ignored entirely. (`classes/shaman.lua` scan_weave_auras.)
- **D8/D9 (documented, not changed):** combat-exit STOP divergence vs Blizzard
  (Always bars keep timing there; ours clears — visibility gates own the frame
  anyway); no `UNIT_INVENTORY_CHANGED` arm (WEAPON_SLOT_CHANGED + main re-probes
  cover enter-world today). **D10** stale swing_source comment corrected.
  **D11:** `api.is_secret` itself is now pcall-wrapped fail-closed (a refused
  probe reads secret, never accessible).

### Per-class Forever bar status after fixes

All six classes share the bars.lua OnUpdate + class-hook drive (not mainline-gated;
Retail stand-in never swings). Druid/Rogue: no CLEU features, degrade-correct on
secret reads (druid form label can read "Caster" under a secret power-type — noted,
not fixed: no readable alternative). Hunter: ranged bar rides PLAYER_SWING(2) with
SUCCEEDED fallback (either path works; PLAYER_SWING(2)-per-shot UNVERIFIED in-client).
Shaman: weave marker swing-gated, works; MW stacks now raw-legged (above).
Warrior: OP window now has a live producer (D2); HS/Cleave queue probe on Forever
UNVERIFIED. Paladin: twist band geometry works on PLAYER_SWING; attempt/success/score
classic-only (honest notice), HoW window armed (D1).

## 2. RGX aura seam (operator correction taken)

Prior audit rejected embed/RequiredDeps; the scout re-examined **OptionalDeps +
runtime probe** and confirmed it Forever-safe (separate addon folder = failure
isolation; absent on >=50500/120105 clients is fine because the local path always
answers). Shipped both layers in `compat.lua`:

- `api.aura_state(unit, spec, filter) -> "present"|"absent"|"unknown"` — RGX's
  `Auras:AuraState` tri-state semantics over Swedge wrappers (continue-past-restricted
  walk, per-index secrecy, global/per-spell fallbacks). This consolidates the shape
  hand-rolled at ~30 scan sites; first consumer swapped:
  `live_hunters_mark`/`live_expose_armor` in forever_guide route through it
  (legacy scan kept for stub apis).
- RGX-first probe: lazy `_G.RGXFramework` read, `IsReady()` gate (unready = retry,
  no latch), shape validation, pcall per call, id-set combine
  (present > unknown > absent), **latch-off on any throw**. `## OptDeps` gained
  `RGX-Framework` (load-ordering only; nothing breaks when absent). `/st diag`
  flags line carries `rgx=ready|off|?`.
- Explicitly NOT migrated: stance icon / hunter aspect / warrior shouts (RGX's
  never-touch-restricted doctrine would make icons vanish under secret rows — the
  exact bug class UnitAuraRaw fixed), aura icon rows (native containers read zero
  Lua aura data), WatchUnit cache (no by-spell query; invalidation empties under
  secret events). Embed-subset still rejected (namespace/SV/fork cost).

## 3. Dashboard HUD per-ability switches with icons

- New `create_ability_toggle_card` (toggle-card contract, 24px zoom-cropped spell
  icon resolved on every Sync — late rogue id resolution and trinket swaps land
  without rebuild) + `dashboard_slot_icon` resolver (texture override → trinket
  item texture/fallback icons → `api.GetSpellInfo` ret3, pcall+secret-guarded).
- **Bug fixed:** the Main HUD section's Forever branch read `HUD_SLOTS_FOREVER`,
  a field that never existed — Forever toggles wrote `hud_show_*` keys the Forever
  HUD never reads. Source is now `forever_guide.get_hud_slots` +
  `hud_forever_show_` (mirrors `option_tables hud_slot_toggles_for`), classic path
  unchanged. All reads rawget (AceDB `**` trap).
- New sections: Utility HUD (`utility_hud_show_<key>`) and Class Tools HUD
  (`class_tools_hud_show_<key>`) icon cards for every slot of the active class,
  gated in `utility_hud.lua`/`class_tools_hud.lua` layout (`rawget == false`
  hides; absent = shown — existing profiles unchanged, no migration). Design-mode
  preview unaffected. Aura-row per-ability switches deferred (id-array lists need
  a bucketing design — operator decision, phase 2).

## 4. Next Action rebuilt to the Dec-2026 APLs (`forever_guide.lua` only decisions)

Source: `docs/apls_forever_2026-12-10/` (wowsims/forever@0bc8bf0). The Nov rebuild
was partial; this pass re-orders/re-gates every evaluator to APL priority order.
Classic guides untouched (scope boundary held; their suites stay green unchanged).

- **Rogue** (largest divergence): EA top (CP5, rem≤16) → Garrote (CP<5) →
  Vanish-for-Garrote (new arm + VANISH spell/slot) → Shank (CP≤3, E≤80) →
  Death Mark → Rupture (TTD>6) → SnD (rem≤0) → Eviscerate (row-23 legs) →
  CP<5 builders. Venom finisher retired (Dec APL casts no 1310703).
- **Paladin**: Ret Judge gated on Seal-of-Fury-inactive (live wrong cue fixed);
  HoW instant legs (hp leg only as unknown-cast fallback); Prot to APL order
  (SoF inactive/expiring gate via existing producers, mana gates removed, HoW
  arm removed, Holy Shock ladder +25903); Shockadin cons/exo unconditional,
  HoW instant legs. RF upkeep kept first in prot (live necessity vs APL
  prepull-only — documented deviation).
- **Druid**: Bear Barkskin ≤60 / Frenzied ≤28 no-rage-gate, Enrage rotation cue
  retired (prepull-only), Lacerate unconditional-if-known, Swipe only without
  Lacerate. Cat: Bite/Rip + Shifting Power before Clearcasting (was proc-first),
  Rake TTD>3. Balance: non-eclipse Starfire fallback retired (Wrath default).
- **Shaman**: Enh totem upkeep leads (Water Shield, WF/SoE/MS ≤2s clocks — new
  Forever gather producers for air/water slots + WINDFURY/MANA_SPRING spell
  entries), ST FS→SS→LB5→ES→FN, AoE CL→FN→FS→SS→ES→LB5, Searing/Lightning
  retired from enh; Ele: Recast-Totems group (rem==0) before cooldowns,
  Searing single-target only.
- **Warrior**: Prot Last Stand before Shield Wall, Shield Block rage≥40∨SS≤1.5s,
  HS floor 20; Arms WW weave-only (explicit targets>1, D4 skeleton), Rend
  dotRem≤GCD gate, early Sunder on explicit single-target; Fury early Sunder.
  Battle Shout/Bloodrage/etc. stay with the warrior utility spine (already
  APL-ordered there — FG arms would double-cue; deliberate non-change).
- **Hunter**: Rapid Fire arm added (3045 verified), Mark before melee casts,
  Explosive before Raptor in the melee leg, melee-spec order Immolation →
  Mongoose → Strider, Serpent mana gate retired, Summon-Hawk HHA leg before
  Arcane, Aimed/Sniper gated on turret vars (default APL vars false; no turret
  spec producer), Aspect rotation cue retired (prepull-only).
- **Ceiling (unchanged, sensor-bound):** target_count AoE arms, MCP/item-swap,
  movement rows, autocast alignment, prepulls, talent-rank gates without
  producers (rogue 14177 aura, druid BF/SA, paladin Echo stacks, shaman
  Elemental Alacrity) stay fail-closed skeletons with explicit-input arms.
  Mage/Priest/Warlock have no engine at all (separate build if wanted).

## 5. Sea trial additions (operator, Forever — hunter + warrior first)

- Parry haste: get parried mid-swing; MH bar visibly shortens (40% of speed,
  20% floor). `/st diag` has no counter for it — visual only.
- Paladin: HoW cues in the <0.2s-after-auto window; twist sound cue fires per
  swing window (not once/session).
- Warrior: Overpower cues from Bloodthrill aura (name UNCONFIRMED — if it never
  fires, the aura name/id is wrong, not the plumbing; `overpower_remaining`
  path still works via dodge window on... Forever has neither CLEU dodge nor
  confirmed Bloodthrill, so OP is the one cue that may stay dark until this is
  probed).
- Shaman: MW5 Lightning Bolt cue/marker under restricted aura rows.
- RGX installed: `/st diag rgx=ready`, Mark/Expose recues behave; RGX absent:
  `rgx=off`, identical guide behaviour.
- Next Action per class vs Dec APL priorities above; dashboard HUD tab:
  every Main/Utility/Tools slot has an icon switch that hides/shows its icon.

## 6. Gates

Baseline (start of pass): 64 steps / 0 failed. Final numbers in CHANGELOG [2.2.7].
