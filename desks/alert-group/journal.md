# Alert Group — Journal

## 2026-12-13 — BUILD lane landed (v2.2.8 proc alerts)
- **Worked on:** read bench/audit228_procs_2026-12-13.md §0B/§0C/§9 + desks/journal.md
  first; re-verified every hook cite in current code (enchant lane had already
  published shaman `weave_imbue_*_missing` + rogue `rogue_poison_*` fields — re-read
  fresh before editing those files). Built `alert_group.lua` (two-zone center group,
  DM `proc_alerts` registration, ST:animate_frame pulse/fade exits, paladin-guard-shaped
  edge sound default-off), TOC line after stance_icon, one guarded init call in main
  post_init. Wired producers: warrior OP stamp (read-only), rogue Riposte edge latch
  (5302 5s) + poison composition, hunter Counterattack usable probe + three-state pet
  entry (MEND ≤20% urgent / SUMMON no-pet / REVIVE dead, Lone Wolf tri-state via
  is_spell_known_state on DB2 ids 1310684/415370/409979/415372, badge gate respected),
  shaman MW 4->5 latch -> weave-face pulse + imbue composition, druid omen preset flip,
  shared proc presets, dashboard toggles for the four producer classes.
- **Current state:** report at bench/buildout228_alert_group_2026-12-13.md (new file).
  Focused suites all PASS (alert 71, warrior 2227, rogue 1162/0, hunter 2394, shaman
  1139, druid 1833, dashboard 659/0, appearance 416/0, toc_check 380/0, wiring_check
  970/0); luacheck touched files 0/0. Mutations M1-M5 all killed on /tmp/opencode
  copies (latest-wins queue, sound latch, mend inverted, lone-wolf suppression,
  enchant fake-missing). Awaiting orchestrator diff inspection + full harness.
- **Next step:** orchestrator validation + checkpoint commit; operator in-client
  sea-trial (offset/pulse feel) and §10 probes (Counterattack window seconds,
  Lone Wolf 1310684 known-probe coverage on Forever). Deferred by scope: FG guide
  arm + HUD slot for Counterattack (forever_guide/HUD owners), aura_icons comment
  (enchant lane), Revenge/Mongoose center wiring (probe-gated).
