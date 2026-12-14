# v2.2.8 build lane: diag expansion P2 (per-class completeness) + P1 residuals (2026-12-13)

Lane: diag-p2 (sole writer for its files). Spec: bench/audit228_diag_expand_2026-12-13.md
Part 4 P2 items (15) + bench/buildout228_diag_p1_2026-12-13.md residuals falling in
P2 scope. Tree baseline: range + diag-P1 committed (33b8d84, cb06cca, HEAD 6402fb2);
every producer site below was re-verified in current code before use (audit line
numbers had shifted; sites are cited at their landed lines).

## Scope decisions (labelled interpretations)

- Active-class-only class tracker line: ONE line headed war/pal/sha/dru/rog/hun for
  the player class (class2 na otherwise), not six always-on lines. Only one class
  module ever ticks in-client; six lines would burn cap for five dead faces. The
  guide2 line likewise reports the active class. Diag sandbox pins seed each class.
- hud2 is a diag-build enumeration (IsShown faces over HUD.icons), because hud.lua
  is outside this lane's write scope and stores no per-icon restricted face. hud2
  therefore carries shown/hidden/unknown/trinket and NO restricted token (residual).
- Spell-known channel token STOPPED per brief rule: the store needs a compat.lua
  producer (api._spell_known_channel does not exist; compat.lua is read-only here).
  Filed as residual R-SK below. The ids lines already render known=true/false/?.
- Trap trigger detection uses NO invented spell ids and NO new event registration:
  at the existing CTH.update / hunter update_trap tick entries, scan target HARMFUL
  auras (api.UnitAura, sanitized) for the placed trap's name (localized via
  GetSpellInfo, else the shipped English name) standing from "player". Secret rows
  never match (sanitized read), other hunters never match (source gate), locale
  misses degrade to the expiry clear. In-client confirmation is a sea-trial item.
- FOREVER_GUIDE or-0 sites: visibility only, no forever_guide.lua edits (read-only
  per brief). guide2 unknown/reason + drv gunk bound the smell on the UI path;
  direct evaluate callers bypassing inputs_unknown remain unobservable (residual).

## Files changed (16 product + 10 test)

Product: diag.lua (P2 sections + appended tokens), guard.lua (last_err store),
main.lua (anim tallies), stance_icon.lua (last_state/last_count/last_tick_at),
cast_bar.lua (stamp), alert_group.lua (sound tallies), weave_range.lua (stamp),
utility_hud.lua (stamp + face_counts), class_tools_hud.lua (stamp + face_counts +
clear seam + trigger scan + entry expiry), hunter_ui.lua (stamp + badge-tick
tracker expiry), classes/{warrior,paladin,shaman,druid,rogue,hunter}.lua (guide
reason latches + hunter trap trigger scan).
Tests: diag_state (532->570), secret_guard_state (+34 latch pins), rogue_state
(+6), hunter_state (+11 incl. trap), stance_icon_state (+8), cast_bar_state (+1),
alert_group_state (+9 incl. guard last_err + sound), utility_hud_state (+2),
class_tools_hud_state (+5), bars_state (+6 anim). One hunter_state stub fidelity
fix: target UnitAura rows now answer source "player" (the real client shape the
trigger gate reads; identity consumers ignore the seventh return).

NOT touched: dashboard.lua (verified pane calls collect_lines(ST, true) at
dashboard.lua:1006, so P2 lines reach the pane automatically), compat.lua,
aura_icons.lua, options/presets/config (zero new keys - all additions are
read-only observability over existing state), Libs/, *.toc, tests/run.sh.
No hud.lua / nextaction_ui.lua edits (guide2 reads their published tables).

## Per-token producer table (producer cite -> diag cite)

| Token (line) | Producer (writer, cite) | Diag reader (cite diag.lua) |
|---|---|---|
| `guide2 class= unknown= reason= counts= action= hold=` | ST.<CLASS>.guide_unknown_diag {reason,last_reason,unknown_count,counts} published at each gather tail (warrior.lua:4833, paladin.lua:3955, shaman.lua:4071, druid.lua:3262, rogue.lua:1421, hunter.lua:4186); first-reason latch at each existing guide_reads_unknown=true site (cd/power/hp/aura; paladin +swing at its computation site, rogue tail power/aura/engine); st.nextaction_ui.out read-only | guide2_line:2260; enum_token:2217 validates reasons/actions char-wise |
| `war slam= op_left= shout_b= shout_c= desync= hs= cleave=` | ST fields warrior_slam_casting / warrior_overpower_proc_until / warrior_battle_shout_expires / warrior_commanding_expires / warrior_desync_verdict+shown / hs_queued / cleave_queued (pre-existing writers) | class_section_line WARRIOR branch:2306ff |
| `pal att= succ= persist= pending= impossible= seals=` | twist_score_attempts/successes/persist (profile rawget twist_score_persist), twist_attempt_pending, twist_impossible, twist_active_seals_count (pre-existing) | PALADIN branch |
| `sha mw= mw_unknown= storm= wf= flurry= shield= imbue_mh= imbue_oh= drop_age=` | weave_mw_stacks + weave_mw_observed (nil+observed = unknown, nil+never = ?), weave_storm_active tri-state, weave_windfury_active, weave_flurry_stacks, weave_shield_type/scanned, weave_imbue_*_present, weave_twist_last_drop (pre-existing) | SHAMAN branch |
| `dru form= anchor_age= powertype= omen=` | form_index, druid_energy_anchor, druid_last_power_type (pre-existing); omen_icd_ready read from the live reused nextaction_ui.inputs table (stored gather output, never a gather call) | DRUID branch |
| `rog tick_unknown= tick_in= riposte_left= poison_mh= poison_oh=` | rogue_tick_unknown, rogue_tick_in, rogue_riposte_alert_until, rogue_poison_mh/oh_present tri-state (pre-existing) | ROGUE branch |
| `hun cast= petlow= petpct= petfeed= happy= ammo= ammo_n= trap= hphase= zone= tier= yards= hawk=` | hunter_ui fields cast_key (id parsed from the stored key), pet_low_state/pct, pet_feed_state/happiness, ammo_state/count, zone_state/tier/yards; ST.hunter_trap; hawk_active_count from stored ui.inputs (pre-existing) | HUNTER branch |
| `hud ... shown= hidden= unknown= trinket=` (appended) | HUD.icons frames' live IsShown faces + slot.inv_slot (diag-build enumeration; no producer store exists) | hud_line enumeration |
| `utility ... us2shown= us2hidden=` (appended) | UH.face_counts {shown,hidden} rewritten by UH.update's loop (utility_hud.lua:1566) | utility_line append |
| `cth2 slots= shown= hidden= totem= trap= aura= spell= unknown=` | CTH.face_counts recount in CTH.update's loop (class_tools_hud.lua:1550) | cth2_line:2430 |
| `stance ready= state= count=` | S.last_state/S.last_count written at S.update's existing exits (stance_icon.lua:662 area; off/unanchored/none/unknown/key + secret-guarded count) | stance_line:2451 |
| `castbar mode= why= spell= class=` | CB.last_state as published by CB.update (pre-existing) | castbar_line:2463 |
| `alerts transient= persistent= keys= sound_ok= sound_fail=` | AG.last_transient_key/last_persistent_keys (AG.update, pre-existing); AG.sound_ok/sound_fail tallies at the play_entry_sound pcall (alert_group.lua:178-180; init :111-112) | alerts_line:2488 |
| `ench mh= oh=` | compat api.GetWeaponEnchantDetails diag-build live reads (landed accessor, tri-state; diag secret-checks present before branching) | ench_line:2532 via tri_text:2230 |
| `profile classes=n/6 rootkeys=N unknown=<8>` | AceDB profile root: rawget class rows + bounded pairs() key census (128 cap, diag-build only) | profile_line:2545 |
| `quarantine ... qerr=<site>:<msg>` (appended) | errors.last_err[site] stored in guard.note (guard.lua:133, capped 200); refusals store nothing by design | quarantine_line tail (top site, sanitized) |
| `libs ... anim_calls= anim_suppressed= anim_fails=` (appended) | ST._anim_diag tallies in ST:animate_frame (main.lua:128 calls, :133 suppressed, :157 fails; lazy table) | libs_line append |
| `errors ... attempted= install_ok=` (appended) | diag._install_attempted/_install_ok recorded by install_error_handler itself (diag.lua:2717,2751) - main.lua discards the return, the flag is the evidence | error_lines install_tail |
| `drv cast/weave/uh/cth/hunter ages` (P1 residual stamps) | CB.last_tick_at guarded_update (cast_bar.lua:736), wr.last_tick_at poll (weave_range.lua:1010), UH.last_tick_at update (utility_hud.lua:1535), CTH.last_tick_at update (class_tools_hud.lua:1488), ui.last_tick_at poll (hunter_ui.lua:436), S.last_tick_at request (stance_icon.lua:715) - all pre-existing tick entries | drv_line generic reads (P1, unchanged) |
| `trap cth=/hun=` freshness (P1 residual fix) | CTH.clear_placed_trap seam (class_tools_hud.lua:487) + check_trap_trigger (:507, called :1499) + entry expiry; ST.HUNTER.check_trap_trigger (classes/hunter.lua:2372, called from update_trap); hunter_ui badge tick expiry (hunter_ui.lua update_trap_badge head) | trap_line (P1, unchanged) |

Cap: DEFAULT_MAX_LINES 104 -> 112 (worst case 96 + 8 new lines = 104; comment
re-cut in diag.lua). Login (non-verbose) output byte-identical. Chat = pane
single-source holds (dashboard untouched, verified verbose=true).

## Trap dispositions (audit Part 3, P2 scope)

| Trap | Disposition |
|---|---|
| T2 guard evidence-light | FIXED-VISIBLE: qerr last-error token (guard last_err store). Residual sub-items stay P3: post-quarantine uncounted calls, refusal/throw split |
| T6 forever_guide or-0 | VISIBILITY ONLY per brief: guide2 unknown/reason/counts + drv gunk bound it on the UI path. five or-0 sites untouched (forever_guide read-only here); direct evaluate callers bypassing inputs_unknown remain a residual |
| T7 bar-coupled freeze (guide leg) | FIXED-VISIBLE for guides: guide2 reason latch + drv guide age (P1). Guide tick still bar-coupled by design (no behaviour change in this lane) |
| T8 secret collapses (guide 1-bit) | FIXED-VISIBLE: per-gather first-reason latch + per-reason counts for all 6 classes (cd/power/hp/aura/swing/engine/unknown). Presence-wrapper collapse: mitigated by ench token reading the details accessor |
| T9 error-ring pre-init blindness | PARTIALLY FIXED-VISIBLE: attempted/install_ok distinguish never-tried from tried-failed. Pre-install load errors remain inherently unobservable (no seam exists) |
| T12 trap no trigger-clear (#8) | FIXED at producers: CTH + hunter tracker clear on expiry-at-tick-entry AND on the effect-aura trigger scan; diag trap line (P1) shows the result. Sea-trial confirmation pending (name+source heuristic; secret-aura clients fall back to expiry) |
| T12 stance stale detail | FIXED-VISIBLE: S.last_state/last_count published at S.update transitions; stance token never reads S.detail |
| P1 residual 1 (anim) | FIXED-VISIBLE: anim_calls/suppressed/fails on libs line |
| P1 residual 3 (stamps) | FIXED: cast/weave/uh/cth/hunter + stance stamps at existing tick entries; drv ages now live |
| P1 residual 5 (pre-init flag) | FIXED-VISIBLE: attempted/install_ok (handler-internal recording) |

## Tests & mutation evidence (focused only; no run.sh)

| Suite | Before | After |
|---|---|---|
| diag_state | 532 | 570 |
| secret_guard_state | 562 | 596 |
| warrior_state / warrior_guide | - | 2227 / 1971 (unchanged counts, green) |
| paladin_state | - | 1367 |
| shaman_state / shaman_guide | - | 1139 / 1564 |
| druid_state / druid_guide | - | 1833 / 95942 |
| rogue_state / rogue_guide | 1162 | 1168 / 925 |
| hunter_state / hunter_guide | 2444 | 2455 / 1977 |
| stance_icon_state | 319 | 327 |
| cast_bar_state | 179 | 180 |
| alert_group_state | 75 | 84 |
| utility_hud_state | 872 | 874 |
| class_tools_hud_state | 153 | 158 |
| bars_state | 1372 | 1378 |
| collateral green unchanged | - | main_init 1320, smoke 251, dashboard PASS, weave_range 143, power_bar 455, guide_contract 1059, forever_guide 2011, nextaction 659 |

luacheck on all 26 touched files: 0 warnings / 0 errors. luac5.1 -p clean on all
16 touched product files (druid gather upvalue ceiling caught during build: the
reason latch ride the ST.DRUID table field, not a new captured local - pinned by
the luac pass). wowlua_ls check . : no errors or warnings tree-wide.

Latch pin coverage notes (evidence-driven, verified by running): warrior cd-only
and shaman cd-only fixtures latch cd deterministically; rogue unreadable-energy
latches power; hunter restricted-cooldown fixture latches cd; druid secret-nil
WITHOUT the regime probe correctly files nothing (no fake reasons - the brief's
secret-null case), and WITH ShouldUnitPowerBeSecret installed files power;
paladin multi-secret fixture files one increment under its first reason (cd),
its control stays aura-unknown while C_Secrets auras remain installed (jotc
rescan latch), and a probe-free gather clears the reason.

Mutation proofs (copy under /tmp/opencode/diagp2mut, Libs symlinked - mutations
never touch Libs; pristine copy re-verified green per suite first and again
after each restore; scratch removed after):

| Mutation | FAIL headline | Exit |
|---|---|---|
| M1 paladin reason increment removed (tail publish) | `FAIL P2 latch: the paladin reason owns the increment (got cd)` - secret_guard 1 of 596 failed | 1 |
| M2 CTH trigger call removed (check_trap_trigger call site) | `FAIL P2 trap trigger: the effect aura clears placed_trap at the tick entry (got table: ..., want nil)` | 1 |
| M3 anim suppressed tally removed (main.lua) | `FAIL P2 anim tallies: the reduced-motion gate counts suppressed (got nil, want 1)` - bars 1 of 1378 failed | 1 |
| M4 war slam reader removed (diag.lua) | `FAIL P2 war: slam/... render ... (got ... slam=? ..., want ... slam=yes ...)` | 1 |
| M5 guard last_err store removed (guard.lua) | `FAIL P2 guard: note stores last_err per site (got nil, want boom one)` + overwrite pin | 1 |
| M6 shaman cd latch line removed (classes/shaman.lua) | `FAIL P2 latch: a restricted-cooldown-only tick latches reason cd (got unknown, want cd)` + counter pin | 1 |

## Residuals (exact sites / decisions for follow-up lanes)

1. R-SK spell-known channel: needs an api._spell_known_channel store in compat.lua
   (is_spell_known_state probe chain, compat.lua:315-345 area) - compat was
   read-only here, token STOPPED per brief. Diag ids known= already shows the
   per-id answer face.
2. hud2 restricted face: hud.lua stores no per-icon restricted flag; a producer
   in HUD.paint (hud.lua:1558) would be needed. hud.lua was outside write scope.
3. Trap trigger heuristic is name+source based (CTH slot spell_name / hunter
   GetSpellInfo name or English fallback). Effects whose aura name differs from
   the placement spell name, renamed localizations GetSpellInfo cannot answer,
   and Forever secret-aura rows degrade to the expiry clear. In-client sea-trial
   should confirm the effect aura names per trap. A CLEU SPELL_AURA_APPLIED
   source would need verified effect ids (none exist in-repo today).
4. FOREVER_GUIDE or-0 direct-evaluate bypass: callers invoking evaluate without
   the gather's inputs_unknown bit still read or-0 defaults. Fix level is the
   model default or a caller-side gate - both forever_guide-owned, out of scope.
5. T2 remainders (P3 per audit): post-quarantine calls uncounted (guard.lua run
   path), refusal/throw volume split in the shared counter table.
6. T5 remainders (other lanes): dashboard bare pcalls, aura container pcalls,
   guard-absent fallbacks - unchanged here.
7. Profile token rootkeys uses bounded pairs() over the AceDB profile root
   (audit U1: pairs yields stored keys only - the token itself is the probe;
   in-client confirmation pending). Non-string/secret keys count but never print.
8. Badge-tick trap expiry pin is end-behavioural: hunter on_bar_update also
   expires the tracker, so removing the hunter_ui badge-tick call alone would
   not fail it. The isolating pins are CTH.update entry-clear (hidden slot) and
   hunter update_trap trigger (M2-class mutations cover the CTH seam).

**Verdict:** P2 landed. All 15 audit P2 items are built except spell-known
channel (stopped per brief compat rule, residual R-SK with exact site) and the
hud2 restricted face (no producer field exists; hud.lua out of scope). P1
residuals in scope closed: anim tallies, guard last_err/qerr, cast/weave/uh/cth/
hunter/stance stamps, trap expiry+trigger clears at producers, pre-init install
outcome. Focused-green across 27 suites, luacheck 0/0 (26 files), wowlua_ls zero
tree-wide, 6 mutations killed at exit 1 with restored greens. Chat and pane stay
single-source (dashboard untouched). Orchestrator owns: diff inspection, full
harness, wowlua re-check, checkpoint commit.