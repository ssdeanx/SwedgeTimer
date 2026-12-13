# left-group — Journal

## 2026-12-13 — Desk opened
- **Purpose:** BUILD lane, SwedgeTimer v2.2.8 — left-side Class-Tools group
  fixes + hunter pet-low reminder. Operator: left group check, pet-low heal
  reminder, all classes function as intended. Spec:
  `bench/audit228_debuffs_topend_2026-12-13.md` (§7 left group, §8 pet-low,
  §10 P1/P2 in scope), `bench/audit228_hud_2026-12-13.md`, tail of
  `desks/journal.md` read first; cites re-verified in-tree.
- **Scope (owned):** `class_tools_hud.lua`, `hunter_ui.lua` (pet badge +
  hunter left-group wiring only), `tests/class_tools_hud_state.lua`,
  `tests/hunter_state.lua`. Off-limits honoured (incl. `compat.lua` —
  existing health seams verified sufficient, no stop needed;
  `config_presets.lua` — no new preset keys). No git; focused suites only,
  full `run.sh` orchestrator-owned.
- **Next step:** build Items 1–5, test, mutation-prove.

## 2026-12-13 — Build landed (awaiting orchestrator reconcile)
- **Worked on:** (1) Warrior Expose Armor any-source CTH slot — declaration
  plus the spell-known-gate bypass the audit doesn't name (a warrior never
  learns EA, so a naive slot would hide forever); secret-row identity face
  via the existing raw fallback, no fabricated countdown. (2) Paladin
  Retribution Aura identity slot — DB2 permanent ladder verified in bench
  §2B + LibClassicDurations INFINITY subset; no known-gate bypass (own cast).
  (3) Hunter pet-low Mend badge in hunter_ui (lazy, nil = off per audit §8
  sibling gate — shipped-on rejected with rationale, widget filed R2),
  threshold fraction default 0.5, states low/healthy/unknown/no_pet/dead/off
  fail-closed on compat nil reads. (4) Dead guardian painter + dispatch +
  preview arm + stale header removed (grep-zero pinned); hawk tracker kept.
  (5) Hunter traps-only verdict confirmed sound from audit §7/§6A — no CTH
  hunter change.
- **Current state:** focused suites green in-tree — class_tools_hud 107/0
  (was 76/0), hunter_state 2309 PASS (was 2284), dashboard 483/0 and
  forever_hud_templates 595/0 cross-checks pass; luacheck 0/0 on 4 touched
  files; luac clean. 4/4 mutation proofs killed on /tmp/opencode copies
  (pristine copy re-verified green first; scratch removed after capture).
  Bench: `bench/buildout228_left_group_2026-12-13.md`.
- **Next step:** orchestrator validation (diff inspect + focused re-runs +
  full harness + checkpoint commit). Residuals R1–R5 in bench report:
  Forever pet-health readability probe, pet-low options/dashboard widget,
  dead-pet face confirmation, EA/Retribution Forever sea trial, bars_state
  census via full harness.

## 2026-12-13 — FOLLOW-UP repair: pet-low gate shipped-on
- **Worked on:** orchestrator reconcile flipped the pet-low consumer gate
  from `~= true` (nil = off, mirroring BW/Frenzy) to `== false` (nil/true =
  on, explicit false = off) at the single read site (`hunter_ui.lua:2160`);
  comments at constants/section header/gate state shipped-ON via the
  dashboard lane's preset default true (parallel lane, not touched here)
  and the deliberate difference from the BW/Frenzy opt-in siblings.
  Threshold key unchanged. Pins reworked: nil⇒active (healthy census +
  low paint), true⇒active, false⇒only off, nil-after-false⇒re-activates.
- **Current state:** hunter_state 2313 PASS (was 2309); luacheck 0/0 on
  hunter_ui + hunter_state. Mutation: gate reverted to `~= true` on a
  /tmp/opencode copy (pristine 2313 PASS first) → nil-case pins FAIL,
  exit 1; scratch removed. Bench FOLLOW-UP section appended.
- **Next step:** orchestrator re-reconcile (preset default true lands with
  the dashboard lane; R2 reduced to that landing).
