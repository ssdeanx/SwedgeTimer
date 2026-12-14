# trap-totem-bars — Journal

## 2026-12-13 — Desk opened (BUILD lane, v2.2.8 wave-3)
- **Purpose:** vertical full→empty duration bars for hunter placed traps + shaman live totems in `class_tools_hud.lua`.
- **Scope:** `class_tools_hud.lua` + `tests/class_tools_hud_state.lua` only. No new toggle keys; ships inside existing trap/totem slot display.
- **Next step:** implement shared lazy StatusBar helper; trap bar from placed_trap clock; totem bar behind is_secret plain gate; pins + mutations.

## 2026-12-13 — Build done
- **Worked on:** Verified Forever trap durations via wago DB2 wowf 1.60.1.71091 (all 12 ladder ids DurIdx3 = 60000 ms — no correction); verified totem secrecy on origin/forever (GetTotemInfo SecretWhenTotemSlotSecret; compat nil-degrades whole read, so have==true branch is proven-plain; painter re-guards is_secret, secret ⇒ bar hidden/icon kept; Forever duration-object face hides bar). Implemented one shared lazy vertical StatusBar helper (WHITE8X8, inside-left-edge anchored, height follows icon-size option, width floor(size*0.18)≥3), wired trap painter (before restricted-CD early return, gold) + totem painter (plain gate, TOTEM_COLORS), layout hide/resize, preview hide. Pins 107→153; mutations M1 (trap invert) / M2 (totem guard removed) / M3 (parent wrong) all killed exit 1 on /tmp/opencode copies; luacheck 0/0; templates cross-check 595/0. Full report: `bench/buildout228_trap_totem_bars_2026-12-13.md`.
- **Current state:** landed in-tree, focused-green. Residuals: R1 in-client paint eyeball, R2 trap-trigger does not clear placed_trap (pre-existing), R3 extra Forever trap-name ids not in ladder, R4 Forever restricted totem face bar hidden by design (raw GetTotemTimeLeft pass-through needs compat wrapper lane).
- **Next step:** orchestrator validation (diff + full harness + checkpoint commit); operator in-client sea-trial for R1.
