# forever-ids — Journal

## 2026-12-13 — Desk opened
- **Purpose:** BUILD lane, v2.2.8 — ship DB2-verified Forever ids (consumables
  + racials), FOREVER buckets only; classic/TBC byte-unchanged. Evidence:
  `bench/audit228_ids_web_2026-12-13.md` BUILD-READY table.
- **Scope (owned):** `utility_hud.lua`, `aura_icons.lua` (racial lists +
  shared buffs), `tests/utility_hud_state.lua`, `tests/aura_icons_state.lua`.
  Off-limits honoured; no git; focused suites only (full harness orchestrator-owned).

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** healing FOREVER ladder resolved (13446 top);
  rogue/hunter Frenzy ladder resolved (250943 top); Stoneform FOREVER
  primary 20594 (1259813 was Eureka!-Warrior); WOTF candidate 1259821 removed;
  Eureka! per-class primaries via new `ids_by_class_family`
  (WARRIOR 1259813 / ROGUE 1259812, others skeleton, CLASSIC unchanged);
  Escape Artist 20589 own slot verified present + pinned; WTS primary 1259718
  (disproven 1259719/59752 carried nowhere); Read Leyline 1259705 resolved;
  NEW Skysight (1259686, Windshaper-gated) + Walk on Air (1259416, both
  variants) slots; aura Skyborne passives 1259707/1259710 + Skysight buff
  1259688 (Elemental Blessing, bench-verified name).
- **Steer addition:** potion-buff AURA ids verified in wago wowf DB2
  1.60.1.71346 (item → ItemEffect.SpellID is directly the APPLY_AURA spell;
  Effect-24 wrappers have no producer). 12 ids shipped to `A.SHARED`
  (Spellblasting 1251919/22/23/24/31/32, Frenzy 1251933/35/36/37/38/40, all
  30 s); Mighty Rage 17528 already there; Rage/Great Rage instant energize
  (no aura), healing ladder + healthstone instant HEAL (no aura) — proven,
  stated in bench report chain table.
- **Current state:** utility 847/0, aura 1163/0, secret_guard 529 PASS,
  dashboard 483/0, forever_templates 595/0, luacheck 0/0; 5/5 mutations
  killed on /tmp/opencode copies, pristine re-verified.
- **Next step:** orchestrator diff inspect + focused re-runs + full harness +
  checkpoint commit. Residuals: Skyborne UnitRace tokens UNCONFIRMED
  (fail-open-to-legacy kept, no invented tokens); item-cooldown secrecy P6.
- **Report:** `bench/buildout228_forever_ids_2026-12-13.md`.
