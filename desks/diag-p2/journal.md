# diag-p2 desk journal

## Worked on

- BUILD lane for SwedgeTimer v2.2.8 diag expansion P2 (per-class completeness)
  + P1 residuals in scope. Spec: bench/audit228_diag_expand_2026-12-13.md Part 4
  P2 (15 items) + bench/buildout228_diag_p1_2026-12-13.md residuals. All
  producer sites re-verified in current code before use (audit lines had shifted).
- Guide reason latches (all 6 classes): first-reason latch at each existing
  guide_reads_unknown=true site (cd/power/hp/aura; paladin +swing, rogue tail
  power/aura/engine), published per-gather into ST.<CLASS>.guide_unknown_diag
  {reason,last_reason,unknown_count,counts} at the gather tails. Druid latch
  rides the ST.DRUID table field (gather at the Lua 5.1 upvalue ceiling - a new
  local fails luac/load). Diag token: guide2 (active class + nextaction_ui.out
  action/hold, read-only).
- Per-class tracker line (active class only): war (slam/op/shout/desync/hs/
  cleave), pal (twist att/succ/persist/pending/impossible/seals), sha (MW +
  unknown tri-state, storm, wf, flurry, shield, imbue tri-state, totem drop
  age), dru (form/anchor age/power type/omen), rog (tick unknown/in, riposte,
  poison tri-state), hun (cast id, pet-low/feed/happiness, ammo, trap, zone/
  tier/yards, hawk). Fields pre-existing on ST/hunter_ui.
- HUD/CTH/UTL faces: hud2 diag-build enumeration appended to hud line (no
  restricted face exists - hud.lua out of scope, residual); util2 from
  UH.face_counts; cth2 line from CTH.face_counts. Stance S.last_state/
  last_count published at S.update exits; castbar from CB.last_state; alerts
  zone faces + sound_ok/sound_fail tallies; ench tri-state via landed compat
  accessor (diag-build reads); profile sanity token (rawget rows + bounded
  pairs census). Spell-known channel STOPPED (needs compat producer; compat
  read-only) - residual with exact site in bench.
- P1 residuals closed: anim_calls/suppressed/fails tallies in
  ST:animate_frame on the libs line; guard last_err store -> qerr token;
  driver stamps (cast/weave/uh/cth/hunter/stance) at existing tick entries;
  trap trigger+expiry clears at producers (CTH.clear_placed_trap +
  effect-aura name/source scan at CTH.update; hunter check_trap_trigger in
  update_trap; hunter_ui badge-tick expiry) - no invented ids/events, secret
  rows fail-safe to expiry; pre-init attempted/install_ok recorded inside
  install_error_handler. Cap 104 -> 112 (worst 104). Dashboard untouched
  (pane already passes verbose=true at dashboard.lua:1006).
- Ports held: compat/aura_icons/options/presets/toc/run.sh untouched; zero new
  settings keys (observe-only over existing state; reason counters are
  internal fields).

## Current state

Done, uncommitted (orchestrator owns validation + checkpoint commit). Focused
green (no run.sh per brief): diag_state 570, secret_guard 596, warrior 2227 +
guide 1971, paladin 1367, shaman 1139 + guide 1564, druid 1833 + guide 95942,
rogue 1168 + guide 925, hunter 2455 + guide 1977, stance 327, castbar 180,
alert 84, utility 874, cth 158, bars 1378; collateral main_init 1320, smoke
251, dashboard PASS, weave_range 143, power_bar 455, guide_contract 1059,
forever_guide 2011, nextaction 659. luacheck 0/0 on 26 touched files;
luac5.1 -p clean on 16 product files; wowlua_ls zero tree-wide. 6 mutations
killed at exit 1 on an isolated /tmp copy (paladin increment, CTH trigger call,
anim suppressed tally, war reader, guard last_err store, shaman cd latch),
each restored green, scratch removed.
Evidence: bench/buildout228_diag_p2_2026-12-13.md (producer table, trap
dispositions, residuals R-SK/hud2-restricted/trigger sea-trial/FG-bypass).

## Next step

Orchestrator: diff inspection, full harness, wowlua re-check, checkpoint
commit. Sea-trial (operator): trap effect-aura names per trap on a live client
(Freezing/Explosive/Immolation/Frost trigger clears), profile rootkeys pairs()
shape on a real AceDB profile (U1 probe).