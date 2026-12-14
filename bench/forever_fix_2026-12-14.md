# Forever deep-polish implementation for 2.2.9 — desk forever-fix (2026-12-14)

Single-writer implementation of bench/briefs/brief_forever-fix_2026-12-14.md on the
evidence in bench/forever_census_2026-12-14.md (sections 1.3/2/5) and
bench/forever_polish_2026-12-14.md (F1-F6). CHANGELOG.md / README.md / whats_new.lua
untouched (orchestrator-owned). Every cited site was re-verified against the current
tree before editing; no cited line mismatched. Two deliberate deviations beyond the
brief text are flagged inline (1312639 removal; unknown-verdict re-probe).

## A. Summon Hawk badge (headline)

DB2 verdict stands (census section 1.1): cast ranks apply no self aura, 1293248 is an
18 s creature summon — no aura id can paint a hawk count. The badge is synthetic,
driven by the existing CTH cast recorder.

- aura_icons.lua:409 — B1 Flanking Strike 415320 takes the slot of the removed hawk
  rank line. Removed from A.BUFFS.HUNTER: 1293241, 1293525, 1293526, 1293527 (brief
  list) AND 1293248 (brief list) AND 1312639 (DEVIATION, see below).
  DEVIATION: 1312639 was not in the brief's five-id removal list, but census
  section 1.1 proves it is the dummy Effect-3 triggered carrier between cast and
  summon — it can never paint either. Removed with the same rationale; pinned
  absent in tests alongside the five.
- aura_icons.lua:414 — 1221416 kept; comment fixed to "Enchanted Flare triggered
  (2 s proc, DB2)" (was mislabeled "Summon Hawk triggered").
- Talent guard — aura_icons.lua:1845 hawk_talent_known: probes the newest-first
  ladder A.HAWK_SPELL_IDS {1293527,1293526,1293525,1293241} (aura_icons.lua:187)
  through api.is_spell_known_state (boolean api.is_spell_known fallback shape);
  passes ONLY on known==true; not_known AND unknown both fail closed. Hunter-only
  (class gate in update_hawk_badge before the probe).
  Cache design as built: a DEFINITIVE verdict (known / not_known) is cached in
  A.state.hawk_talent for the session — respec needs /reload, same caveat as the
  once-built aura lists (comment at aura_icons.lua:1832-1838). An "unknown"
  verdict (no probe could answer, e.g. spellbook not ready at login) is NOT
  latched: the badge stays hidden now but re-probes next tick, so a late answer
  can still turn it on. DEVIATION from a literal cache-everything reading of the
  brief, chosen so a transient login-time unknown cannot hide the badge all
  session; pinned by the unknown-re-probe test below.
- Badge painter — aura_icons.lua:1975 A.update_hawk_badge (replaces the always-hide
  stub at old :1816): hidden when guard fails, non-hunter, CTH unavailable,
  aura row not ready/shown, count==0 (CTH.get_active_hawks, pcalled), or no icon.
  Shows count text ("1"/"2") + soonest-expiry seconds ("15s", math.ceil of CTH
  remaining), border green {0.25,0.85,0.35,0.95} at 1 / gold {1.00,0.82,0.18,0.95}
  at 2 (utility_hud.lua COLOR_HAWK_1/2 values verbatim; A.HAWK_ONE_BORDER_COLOR /
  A.HAWK_MAX_BORDER_COLOR aura_icons.lua:190-191). Icon via
  pcall(api.GetSpellInfo, 1293527) accepting string|number non-secret; no icon ->
  hide (fail-closed), resolved icon cached on the frame.
- Badge frame — aura_icons.lua:1884 ensure_hawk_badge: lazy pcall CreateFrame
  ("Frame", A.HAWK_BADGE_NAME, UIParent) following ensure_driver's pattern; icon
  texture + 4 border lines (add_border pattern, kept as references to recolor) +
  count/expiry FontStrings (font_path()). Created only on first actual show, so
  inert/guard-failed sessions create nothing.
- Seat / anchor — aura_icons.lua:1946 seat_hawk_badge: relative points ONLY
  against the buff container (never measures it — secretwrap-safe): grow=right
  (default) SetPoint("BOTTOMRIGHT", buffs, "BOTTOMLEFT", -spacing, 0), i.e. the
  leftmost slot beside the row; grow=left mirrored. Size/spacing/grow from the
  same option readers sync_layout uses; re-seats only on a seat-key change
  (grow|container|size+spacing latch, the sync_layout pattern). The badge follows
  the container's existing bar anchor, so no new band math was invented.
  Geometry-pin impact on existing rows: none — no existing container point,
  offset, count or set changed (aura suite 2308 checks still green, incl. all
  point_of band pins); the badge is one additional frame outside the container.
- classes/hunter.lua:548 — summon_hawk_ids = {1293527,1293526,1293525,1293241};
  provenance rewritten truthfully (DB2 wowf 1.60.1.71091 verified ranks, no self
  aura, 18 s guardian; MCP-silent Forever-custom; in-client probe P1 pending).
  Sniper Shot block untouched.

## B. Aura id adds (aura_icons.lua, house comment style)

- A1 aura_icons.lua:329 PALADIN BUFFS += 407788 (Avenging Wrath Forever, 20 s)
- A2 aura_icons.lua:366 DRUID BUFFS += 408024 (Survival Instincts Forever, 20 s)
- A3 aura_icons.lua:313 WARRIOR BUFFS += 402913 (Enraged Regeneration, 10 s)
- A4 aura_icons.lua:499 HUNTER DEBUFFS += 1242634 (Counterattack landed, 5 s)
- A6 aura_icons.lua:462 DRUID DEBUFFS += 414684, 414687, 414689 (Sunfire, 12 s)
- B1 aura_icons.lua:409 HUNTER BUFFS += 415320 (Flanking Strike, 10 s)
- B3 aura_icons.lua:330 PALADIN BUFFS += 425600 (Horn of Lordaeron, 120 s)
- B4 aura_icons.lua:590 WARRIOR LONG_BUFFS += 403215 (Commanding Shout, 300 s)
- A5 skipped (DemRoar 99 already present, aura_icons.lua:459 "99, 1735, ...").

## C. Polish F1-F6

- F1 power_bar.lua: pb.poll (:812) quarantine is now RECOVERABLE weave_range-style:
  new fields pb.quarantine_until / pb.quarantine_streak (:120-132 area),
  pb.RECOVERY_SECONDS=10 / pb.RECOVERY_MAX_SECONDS=60 backoff 10s doubling to 60s;
  driver stays armed (SetScript nil removed), last paint kept (hide() at quarantine
  removed), body skipped while now < quarantine_until. Diag fields
  last_tick_at/failures/quarantined/last_error keep semantics (diag.lua untouched).
  Event handler now routes through pb.poll(ST) (power_bar.lua:925) instead of raw
  pb.update — event throws are counted and success resets the streak. pb.init's
  initial pb.update and pb.refresh's raw call left as-is (outside F1 scope).
- F2 bars.lua combo factory: paint_readable latches on "<style>:<n>" key
  (:2570) and paint_unknown latches on style (:2529 area); style is IN the latch
  key, and set_style changes state.style before its repaint, so a switch always
  repaints (the required clear-on-switch behavior). Glow verified before
  latching: the latched readable path still calls glow_update() (a glow toggle
  since the last paint takes effect; glow_full also calls it directly), and the
  latched unknown path calls glow_stop(). paint_raw stays UNLATCHED (clears both
  latches, :2618) — a restricted value must repaint raw every tick.
- F3 swing_source.lua: type-first short-circuit at both sites —
  read_equipped_speed :295 (type ~= number, then is_restricted, then can_access,
  then >0) and on_weapon_slot_changed :438 (type == number, not is_secret,
  can_access, >0), mirroring the safe :370-order site. Each site's full condition
  meaning preserved for numeric values.
- F4 IsEventValid pcall parity, throw -> not-valid, mirroring cast_bar.lua:794:
  swing_source.lua:72 (is_event_valid helper), power_bar.lua:886 (register_one),
  hud.lua:833 (utils local is rawget C_EventUtils — verified in code at :828).
  Geometry reads LEFT as-is (one-line rationale): weave_range GetTop/GetBottom sit
  inside the pcall'd poll and power_bar anchor reads are plain own-frame geometry
  already guarded by their callers — a throw there is contained upstream, unlike
  the bare registration probes.
- F5 icon secret belts: hud.lua:253 spell_icon returns the icon only when
  string|number and the api.is_secret probe (guarded api/probe shapes, hud
  sibling pattern) does not flag it; missing api/GetSpellInfo -> nil.
  alert_group.lua:195 resolve_icon entry.icon branch secret-checks before return
  (string|number acceptance from the tree's 2.2.9 widening kept; a secret
  producer icon falls through to spell-id resolution instead of reaching
  SetTexture). Note: vs git HEAD the alert diff also shows that pre-existing
  uncommitted widening — not mine; my hunk is only the secret belt.
- F6 swing_source.lua text-only: header TOC claim rewritten to the swing-lib-gate
  truth (:5-8, SwedgeTimer.toc:19-21 gate+lib+release, :27 this file). Blizzard
  cites re-verified MYSELF this lane via MCP wow_ui_read_file flavor=forever
  Blizzard_SwingTimer.lua (449 lines): OnEvent 142-169 (PLAYER_SWING 143-147,
  WEAPON_SLOT_CHANGED 152-154), GetEquippedSwingDuration 192-201,
  ResetSwingTimerForEquippedWeapon 327-338 (function runs to :338 — the lane
  report's 327-334 was the head; I cite the verified full function),
  EnableRangeCheck :403 and isInRange==false :421-422 confirmed correct as-is.
  Header (:16-20), :272, :406 (152-154 + 327-338), :540 (142-169) corrected.
  Zero runtime impact.

## Per-family impact (hard constraint audit)

- A (badge + hunter lists): Forever-only module behind A.available
  (st.family=="FOREVER" + native surface); on every classic + Retail client
  update_hawk_badge returns false before any probe/frame (success-path-identical:
  the old stub also hid). On Forever non-hunter: class gate hides, no probe.
  BUFFS list removals only affect the Forever buff container's includeSpellIDs.
- B (id adds): same Forever gate — classic clients never build these lists
  (aura_icons_state section 1 pins zero frames off Forever). Additive ids only;
  no id removed from any list except the A-section dead hawk ids.
- F1: all families, success-path-identical (poll already pcalled pb.update; paint
  unchanged when nothing throws). Only throw-path accounting/quarantine changes:
  recoverable instead of permanent — strictly more live than before everywhere.
- F2: all families, pixel-identical (same constants/text persist under the
  latch; glow transitions preserved). paint_raw unlatched by design.
- F3: Forever-only module (arms only when st.family=="FOREVER"); success-identical
  for numbers everywhere it runs.
- F4: success-path-identical on all families; only a throwing probe changes
  (now not-valid instead of escaping registration).
- F5: success-identical — classic api.is_secret is the no-op (returns false);
  Forever secret icons degrade to nil/fall-through instead of reaching a sink.
- F6: comment-only, all families.

## Tests (targeted suites only; tests/run.sh NOT run — orchestrator owns final gate)

Commands (repo root): lua5.1 tests/<suite>.lua — all exit 0:

- tests/smoke.lua — 251 checks, 0 failures, EXIT 0
- tests/aura_icons_state.lua — 2308 checks, 0 failures, EXIT 0
- tests/class_tools_hud_state.lua — 161 checks, 0 failed, EXIT 0
- tests/hunter_state.lua — PASS (2464 checks), EXIT 0
- tests/power_bar_state.lua — PASS (461 checks), EXIT 0
- tests/alert_group_state.lua — PASS (89 checks), EXIT 0
- tests/combo_points_state.lua — 223 checks, 0 failures, EXIT 0
- tests/dashboard_state.lua — 669 checks, 0 failed, EXIT 0
- tests/swing_source_state.lua — PASS (204 checks), EXIT 0
- tests/stance_icon_state.lua — PASS (327 checks), EXIT 0 (untouched-surface sanity)

luac5.1 -p clean on every touched .lua (7 code + 5 test files). Line endings
preserved (0 CR in all touched files).

New/updated pins:
- tests/aura_icons_state.lua: EXPECTED_BUFFS/DEBUFFS/LONG_CLASS/COUNTS updated to
  the new exact sets; section 10 dead-hawk absence (1293241/1293525/1293526/
  1293527/1293248/1312639) + 1221416 present; section 12 A1-A4/A6/B1/B3/B4 presence
  in correct lists (+ wrong-tier absence for 403215/1242634); badge block —
  ladder-walk known (only oldest rank known) shows badge, count/expiry text,
  green->gold border, GetSpellInfo icon, seat point left of buff container;
  count 0 hides; not_known fails closed (no frame); unknown fails closed then
  re-probes to known -> shows; no-icon fails closed; non-hunter never shows.
  (Replaces the old always-hide stub pins.)
- tests/hunter_state.lua: summon_hawk_ids ordered ladder pin
  "1293527,1293526,1293525,1293241"; sniper empty pin kept; DB2/MCP-silent
  provenance strings pinned (plain find).
- tests/power_bar_state.lua: F1 recovery pins — quarantine_until == clock+10 on
  first latch, body skipped inside window (failures frozen), window-close +
  success clears failures/latch/until/streak. Diag stamp semantics kept.
- tests/combo_points_state.lua: F2 latch pins via value_sets counting —
  same readable repaints nothing, changed count repaints, unknown latches,
  style switch repaints (style in key), readable switch repaints from last
  state, latched tick does not restart glow.
- tests/alert_group_state.lua: F5 pin — secret producer icon -> nil, falls
  through to spell-id icon; plain icon still wins.

### Mutation proofs (on /tmp/opencode/sw_mut copies only; real tree untouched)

Copy baseline: lua5.1 tests/aura_icons_state.lua on the copy -> 2308 checks,
0 failures, EXIT 0.

1. Badge guard inverted (hawk_talent_known returns "not verdict"):
   FAIL hawk badge known-shows (got false, want true); FAIL not_known hides
   (got true, want false); FAIL not_known creates no frame; FAIL unknown hides;
   FAIL unknown re-probe shows — 2298 checks, 7 failures, MUT1EXIT:1.
2. Id deleted (407788 renumbered to 407789 in aura_icons.lua):
   FAIL PALADIN buff ids exact set (missing 407788); FAIL buff includeSpellIDs;
   FAIL 2.2.9 A1 presence pin — 2308 checks, 3 failures, MUT2EXIT:1.
3. F1 permanent quarantine restored (window-close branch dead in pb.poll):
   FAIL success clears failure streak (got 25, want nil); FAIL success clears
   quarantine latch (got true, want false); FAIL F1 success resets streak —
   power_bar_state 3 failures, MUT3EXIT:1.
Restored copies re-pass: power_bar 461 EXIT 0, aura 2308 EXIT 0.

## Out of scope honored

B2/B5/B6/B7/B8, all UNCONFIRMED candidates, probes P1-P4, hud unit_guid classic
item, cast_bar apply_color, F4 geometry pcall sites — untouched. In-client
verification still owed (P1 hawk probe on a Forever BM hunter; badge seat/label
readability in the real client) — offline suites cannot prove those.