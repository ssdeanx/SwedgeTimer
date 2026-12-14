# Counterattack — Journal

## 2026-12-13 — BUILD follow-up lane landed (FG guide arm + HUD slot)
- **Worked on:** read bench/audit228_procs_2026-12-13.md §0/§4/§9 item 6,
  bench/buildout228_alert_group_2026-12-13.md (producer contract),
  forever_guide hunter evaluator + FG HUD glow branch, hunter HUD_SLOTS,
  desks/journal.md tail. Consumed the alert lane's producer as-is
  (`inputs.counterattack_usable` / `self.counterattack_usable`, name
  probe, spell_id 19306): FG arms in both melee legs (strict `== true`,
  melee-only in ranged spec), FG COUNTERATTACK spell/slot keys +
  HUD_SPEC_ACTIONS both specs + :836 glow key, classic HUD_SLOTS
  descriptor at 19306 (classic glow arm already landed, now reachable),
  hud defaults true/true with Forever core=true (guide emits it;
  minimal derived = counterattack in, multi out), classic templates
  false/true/false, aura_icons comment-only annotation. No dashboard
  edit (slot-derived toggles verified + pinned at the inputs).
- **Current state:** report at bench/buildout228_counterattack_2026-12-13.md
  (new file). Focused suites PASS: forever_guide 2009, hud 1073,
  forever_hud_templates 598/0, hunter 2418, hud_templates 965/0;
  luacheck touched 0/0. Mutations M1-M4 all killed on /tmp/opencode
  copies (arm removed, gating inverted, slot-key typo, glow key removed).
  Mechanical census ripples in tests/hunter_state.lua +
  tests/hud_templates_state.lua disclosed in the bench report.
  Awaiting orchestrator diff inspection + full harness + checkpoint.
- **Next step:** orchestrator validation; residual classic options-panel
  hud_show_counterattack widget (off-limits file) + classic guide arm
  (hunter_guide.lua, out of scope) filed in the bench report; §10.1
  Counterattack window probe carried for in-client confirmation.
