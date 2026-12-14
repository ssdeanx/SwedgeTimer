# hunter-reminders — Journal

## 2026-12-13 — Desk opened
- **Purpose:** BUILD lane, SwedgeTimer v2.2.8 — hunter pet-happiness FEED
  badge + ammo count display. Spec: `bench/audit228_reminders_2026-12-13.md`
  §5A/§5B/§8/#1/#4/§9, pet-low semantics from
  `bench/buildout228_left_group_2026-12-13.md`. Audit cites re-verified
  in-tree and on `origin/forever` branch docs before building.
- **Scope (owned):** `hunter_ui.lua`, `compat.lua` (additive
  `api.GetPetHappiness` only — `api.GetItemCount`/`api.GetInventoryItemID`
  seams already existed), `tests/hunter_state.lua`,
  `tests/secret_guard_state.lua` pins. Off-limits honoured (no preset keys —
  nil-safe consumer reads; no classes/*.lua; no full run.sh).

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** (1) `api.GetPetHappiness()` in compat.lua (C_PetInfo probe,
  pcall + is_secret nil-out + finite-number guard; returns happiness,
  damage%, loyalty or nil). (2) FEED badge in hunter_ui mirroring pet-low:
  lazy-created, BADGE_SCAN_INTERVAL throttle, paints only at happiness 1
  (Mad), text FEED / FEED <damage%>, Feed Pet icon best-effort, glow while
  Mad; shipped-on gate `hunter_pet_feed_badge_enabled == false` hides.
  (3) Ammo badge: slot-0 item count via existing seams, 18042 fallback only
  on positive count; plain count text, glow at/below
  `hunter_ammo_low_threshold` (default 100); shipped-on gate
  `hunter_ammo_badge_enabled == false` hides. Badge row extends left of
  pet-low (feed left-of-pet-low, ammo left-of-feed); pet-low anchor chain
  untouched. hide_all + guarded ui.update sites wired.
- **Current state:** focused green — hunter_state 2372 PASS, secret_guard
  537 PASS, bars_state cross-check 1372 PASS, luacheck 0/0, luac clean.
  3/3 required mutations killed on /tmp/opencode copies (scratch removed).
  Full run.sh NOT run (orchestrator-owned).
- **Next step:** orchestrator reconcile (diff + full harness + commit).
  Residuals in bench report: surface toggles for presets pass
  (`hunter_pet_feed_badge_enabled`, `hunter_ammo_badge_enabled`,
  `hunter_ammo_low_threshold`), §9.2 happiness scale/damage-sign probe,
  §9.3 ammo consumption probe still owed.
