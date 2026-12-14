# v2.2.8 audit: diag expansion census + hidden traps (2026-12-13, READ-ONLY)

Lane: diag-expand-audit. Operator order: "expand our diagnostics to cover
everything for each class, and give full feedback+tracing. check out for any
hidden traps as well". No product edits; this report is the only write.
Baseline first: `diag.lua` (1959 lines), guard.lua,
`bench/buildout228_diag_2026-12-13.md` (R1-R5 spec, W1-W10),
`bench/buildout228_diag_residuals_2026-12-13.md` (R1-R5 landed shape),
tail of `desks/journal.md` (wave-3 dispatched). Tree is MID-WAVE-3: current
files (incl. new `alert_group.lua`, `cast_bar.lua`) read directly, never
bench snapshots. Every claim carries file:line. UNVERIFIED = needs in-client
probe, named at the claim.

## PART 1 — CURRENT COVERAGE INVENTORY (collect_lines today)

Builder: `diag.collect_lines(self, verbose)` at diag.lua:1856, per-section
pcall (diag.lua:1859-1932); cap 96 (diag.lua:121), comment worst case 91
(diag.lua:119). `diag.report` prints collect_lines verbatim (diag.lua:1946-1949).
Dashboard pane = header + `ST:build_runtime_diag_lines` + collect_lines(true)
(dashboard.lua:986-1016), parity single-source PINNED (residuals R1 landed).
Chat `/st diag` = collect_lines(true) + main runtime print (main.lua:4317-4326);
login = collect_lines(false) config line only (diag.lua:1857-1861). Runtime
line deliberately NOT in collect_lines (diag.lua:1354-1357,1901-1905).

| # | Section (token head) | Producer (writer) | Proves |
|---|---|---|---|
| 1 | config `family= iface= version= engine= lrc= lcd= ldb= guides=` diag.lua:472-484 | compat `st.family`/`st.interface_number`; `addon_version`/`swing_engine` main.lua:44-54; `lrc_state`+lrc3 diag.lua:322-332; `lcd_state` diag.lua:336-348; `ldb_state` diag.lua:352-364; `guides_text` diag.lua:462-468 via `guide_state` diag.lua:379-396 (rawget diag.lua:388) | family, engine, LRC/LCD/LDB presence, per-class guide on/off/none/? |
| 2 | flags `stl_ready= llm_ready= lrc_ready= lrc_unavailable= deadline= init= wire= rngcache= tgtchg= rgx=` diag.lua:531-545 | main.lua:717-741 flags, deadline rescue main.lua:774-789; wire counters `note_swing_wire` read diag.lua:673-679; RGX `api._rgx_aura_state` compat.lua:1281-1315 via diag.lua:515-528 | swing delivery per hand, init rescue, RGX latch |
| 3 | modules `practice= hud= rotation= design= providers=n/6` diag.lua:555-565 | `st.practice_ui/hud/rotation_text/designmode`; provider contract diag.lua:368-374 | PARTIAL: only 4 of ~20 modules |
| 4 | ticks `on= mainhand= offhand= ranged= cpu=` diag.lua:603-618 | `diag.wrap_onupdate` diag.lua:424-457 gated `diag_tick_counters` diag.lua:428 (default OFF) | hand OnUpdate counts only opt-in |
| 5 | secrets probes diag.lua:978-1013 (`SECRET_PROBES` diag.lua:981) | `C_Secrets` diag.lua:1003 | secret regime map |
| 6 | bar per hand `built= shown= why= gate= active= win= left= src= alpha= tick= start= speed= ends_at= now= progress= full= paused= dead= vf_width= fill= pos= anchor= queue=` diag.lua:929-932,871,962-971 | hand frames/state; hide reasons main.lua:4025-4045, writers :4071-4102,4119-4131 | why each bar shows/hides now |
| 7 | power `ready= anchor= anchor_shown= shown= width= height= type= token= value= fraction= why=` diag.lua:1173-1175 | `pb.last_state` ONLY by `pb.update` power_bar.lua:753-759, resolve :682-748; diag live re-read diag.lua:1172 | power decision; MISSING restricted+costseg |
| 8 | quarantine `total= sites=name=n[q]` diag.lua:1200-1259 | `guard.note/run` guard.lua:112-133,168-179; threshold 25 guard.lua:41,124 | every guarded throwing site |
| 9 | gcd `present= attempts= probe_throw= probe_secret= sink_ok= sink_refused= no_sink= object= latched= underlay= lgc_*` diag.lua:1316-1326 | `self.gcd_diag` bars note_gcd_diag; LGC diag.lua:1303-1311 | GCD object-sink health — EXACT |
| 10 | runtime (NOT in collect_lines) main.lua:4171-4311: `swing_engine= bar_hook_errors= callback_errors= hud_cleu_register_errors= paladin_lcd_register_errors= rf_* proj= exp= bcc= swing_<hand>= swing_last=` + weave text weave_range.lua:870 + swing_source line main.lua:4283-4289 + Forever MISSING/summary :4290-4310 | main counters; `build_runtime_diag_lines` main.lua:4149; print :4317-4326 | pane dashboard.lua:995-1004 + chat parity PINNED (R1) |
| 11 | hud `icons= spec=` diag.lua:1393-1402 | `HUD.icons` hud.lua:206,755; `HUD.created_spec` hud.lua:710 (R2) | creation receipt only |
| 12 | auras `class= buffs= debuffs= cap= buffcap= race= rebuilds=` diag.lua:1442-1448 | `state.lists/race_tokens/race_rebuilds` aura_icons.lua:258,1911 (R4) | list sizes/race gating |
| 13 | combo `class= enabled= style= widget= shown= unknown= mode= restricted=` diag.lua:1511-1518 | resolver + frame fields bars.lua:2531-2532,2557-2558,2600-2601,2670-2671 (R3) | combo tri-state — EXACT |
| 14 | utility `class= slots= cons_resolved= cons_skeleton= racial_resolved= racial_skeleton= race= built= rebuilds=` diag.lua:1590-1598 | `UH.get_slots` utility_hud.lua:730; `race_rebuilds` :511,1633 (R5); `built_race_signature` :510,1632 | consumable/racial build-level — EXACT |
| 15 | migration `debuffbars228=` diag.lua:1603-1612 | rawget config.lua:635,661,676 | 1 of 16+ latches |
| 16 | ids 67 ids `name=/icon=/cast=/known=` or UNRESOLVED diag.lua:136-158,1619-1671 | live GetSpellInfo/is_spell_known per build | wanted-id resolution |
| 17 | errors ring diag.lua:1777-1805, depth `ERROR_MAX=8` diag.lua:125 | `record_error` diag.lua:1683-1710; install main.lua:1148-1150; uninstall :2386-2388 | handler honesty built in diag.lua:1784-1791 |

Pane/chat parity: pane = 2 header lines (dashboard.lua:991-994) + runtime +
collect_lines(true) verbatim; chat = collect_lines + runtime print. Only
header lines diverge (deliberate).

## PART 2 — GAP CENSUS

Secret rule for ALL proposals: scalars pass existing secret renderers;
secret => `?`, never fake 0/off (residuals §19 precedent).

### Core

| System | Today | Existing state (cite) | Proposed token |
|---|---|---|---|
| LibAnimate | NONE | `ST.libanimate` main.lua:86-87; silent false :118-119,137-138 | `libs animate=` diag-build probe (precedent diag.lua:340) + anim ok/fail counters at main.lua:137 |
| Silent LibStub (13 sites) | PARTIAL (LCD/LRC3/LDB covered) | paladin.lua:45 LCD; dashboard.lua:66 AceAddon,:818 LibSharedMedia,:1019 AceConfigDialog; designmode.lua:288 AceConfigDialog,:1048 AceConfigRegistry; enemy_swing.lua:271; ldb.lua:94,:187; main.lua:12 STL,:86 LibAnimate; widgets.lua:32 GetAddon silent. Non-silent LibStub = 58 | verbose `libs aceaddon= lsm= acd= acr= animate=` diag-build probes, zero runtime cost |
| guard quarantine | EXACT counts | NO last-err text, NO timestamp; post-quarantine uncounted guard.lua:173-179 | store last_err in `guard.note` guard.lua:112; `qerr site=<msg>` |
| error ring | PARTIAL | eviction silent diag.lua:1705-1708; install bool discarded main.lua:1149 | `diag.error_total`++ diag.lua:1705; `errors total= dropped=` |
| drivers health | NONE per driver | stance S.ready stance_icon.lua:245, failsafe :733-738; power pb.poll power_bar.lua:786-805; alert AG.ready alert_group.lua:99-102 keys :571-575; cast CB.ready/last_state cast_bar.lua:144-148; CTH driver class_tools_hud.lua:1584-1591; UH driver utility_hud.lua:1743-1750; hunter tick_host hunter_ui.lua:397 | `drv name=ready|inert age=`; NEW last_tick_at store at existing entries stance_icon.lua:660, alert_group.lua:589, cast_bar.lua:734, power_bar.lua:788, class_tools_hud.lua:1590-site, utility_hud.lua:1749-site. Age at diag build only |
| modules list | PARTIAL (#3) | ready/inert flags e.g. alert_group.lua:99-100, cast_bar.lua:144-145, class_tools_hud.lua:1594, utility_hud.lua:1753 | expand modules line (diag-build reads): aura utility cth power stance alert castbar weave swing_source enemy ldb whatsnew |
| migrations 16+ | 1/16 | appearance config.lua:153,211,235; class_color :242,254,272; class_color_ranged :243,274,290; alpha1 :306,353,389; autoshot :416,439,470; autoshot_colorfix :481,487,512; sizing :528,570,598; hunter_ranged_h :529,557,568; utility_cols :530,547,555; debuff228 :635,661,676; bars_polish :719,725,745; outline option_tables.lua:8841; ranged_placement bars.lua:397,457,620-630; weave_retired main.lua:1303-1321 (LOCAL const); whats_new_seen whats_new.lua:101,111,121 | verbose `mig app= cc= ccr= alpha= hs= hsc= siz= hrh= uc= deb= bp= outline= rp= weaveret= wn=` diag-build rawgets |
| AceDB sanity | NONE | profile rawget precedent diag.lua:388; '**' trap config.lua:194-206 | `profile classes=n/6 rootkeys=N unknown=<8>`; rootkey pairs UNVERIFIED U1 below |
| practice | PARTIAL | score practice.lua:1617-1627 (caller-owned session); scopes practice_progress.lua:475-512 | P3: producer UNVERIFIED, defer |

### Per-class guides (all 6)

Guide enable EXACT (#1). `inputs_unknown` NONE in diag — booleans exist:
druid druid.lua:2363,2406,2471,2757,2837->:3245 (pool fn :2754-2757 sets
bare bool, NO reason counter anywhere); hunter hunter.lua:2959,2976,3790,
3893,3941->:3993; paladin paladin.lua:2540,3645,3661,3917->:3938 (+swing
:3471); rogue rogue.lua:403,1027,1403-1411; shaman shaman.lua:3162,3531,
3605->:4056-4059 (nil-write :4059 asymmetry); warrior warrior.lua:3804,
3822,4163,4257,4293->:4814-4817 (nil :4817).
Proposed: first-reason latch store at each `*=true` site above, cleared at
gather-start resets druid.lua:2726, hunter.lua:3512, paladin.lua:3456,
rogue.lua:1027, shaman.lua:3389, warrior.lua:4217. Token
`guide class= unknown=yes reason=<tag>`. O(1) at existing sites.
Last-emitted: NONE. Exists: `ui.out` nextaction_ui.lua:923-926, contract
out.action/hold/hold_text/stopattack/prepull_ready/mana_low/riding
nextaction_ui.lua:16-51, consumed :645-713, carry write :935, ticks
:873-887. Proposed stores at nextaction_ui.lua:935:
`guide2 action= hold= unknown=`. Never call evaluate from diag (read-only rule).

### Per-class trackers + HUD groups

| System | Today | Existing state | Proposed |
|---|---|---|---|
| HUD faces | PARTIAL (#11) | HUD.icons hud.lua:755 loop flips :2043-2060 trinket :1997-1998 | counters in existing loop hud.lua:1989: `hud2 shown= hidden= restricted= trinket=` |
| CTH faces | NONE | kinds class_tools_hud.lua:1435-1442 slots :317 loop :1430 | `cth2 slots= totem= trap= aura= spell=` at :1430 loop |
| Utility faces | PARTIAL (#14) | loop utility_hud.lua:1535-1544 | `util2 shown= hidden=` |
| Warrior | NONE | slam warrior.lua:1746-1748 set :2661-2674; OP :1359-1361,1664,1750; shouts :1584,1600,1649-1650; desync :1766-1772; hs_queued :1214,1409 | `war slam= op_left= shout_b= shout_c= desync= hs= cleave=` |
| Paladin | PARTIAL (LCD runtime) | twist paladin.lua:373-378 score persist-gated :393-400 (0=fake trap); seals :522,536-537; LCD :45-61,467 | `pal att= succ= persist= pending= impossible= seals=` |
| Shaman | NONE | weave_aura_scan shaman.lua:782,947-980; weave_mw_stacks nil/0 asymmetry :1014,1035,1522,1607; storm weave_storm_active :2184,2200,3562; totems GetTotemInfo :1226,1375 | `sha mw=?|N mw_unknown= storm=present|absent|unknown wf= flurry= shield=` |
| Druid | NONE (combo exact) | form_index druid.lua:909-941; anchor :743,1553-1569; omen slot :1097,1161 via get_hud_state :3598 | `dru form= anchor_age= last_powertype=` |
| Rogue | NONE (combo exact) | tick rogue.lua:711-794,830; poison details :2046-2090; riposte :499-508,1258 | `rog tick_unknown= tick_in= riposte_left=` |
| Hunter | NONE | cast ui.cast_key hunter_ui.lua:1043,1194-1199; petlow :2183-2198; petfeed :2341-2358; ammo :2458-2490; trap hunter.lua:2358-2360,2389-2408; hawk nil hunter.lua:3808-3814; range weave_range.lua:731,870 | `hun petlow= petfeed= ammo= trap= hawk=?|N` states already stored |
| Power restricted/costseg | PARTIAL (#7) | state.restricted power_bar.lua:727,733; costseg_mode :533 paint :495 | append `restricted= costseg=` reading pb.last_state (zero new stores) |
| Stance icon | NONE | S.ready/detail stance_icon.lua:245-248 detail.key/count :455-461; contract :617-644 | NEW S.last_state at :620,628,636,641,644; `stance state= count=` (never read detail alone: stale T12) |
| Cast bar | NONE | CB.last_state cast_bar.lua:627-629,638,664,681,695-724 | `castbar mode= why= spell=` from last_state as-is |
| Alert group | NONE | keys alert_group.lua:571-575 rows :694 clear :531-538; sound bare pcall :163 | `alerts transient= persistent= sound_ok/fail=` +counter at :163 |
| Enchants | NONE | accessor tri-state compat.lua:2533-2538,2600-2629; presence collapse :2504-2511 | `ench mh=present|absent|unknown oh=` diag-build 2 calls |
| Combo/consumables/racials | EXACT (#13/#14) | — | closed |
## PART 3 — HIDDEN TRAPS

Census: `pcall(` product total 677; bare discarded 157; silent LibStub 13;
non-silent LibStub 58 (load-throw surface).

T1 Power-bar private quarantine invisible: pb.poll power_bar.lua:786-805
own counter reset-on-success :790, print once :796-798, removes driver
OnUpdate at QUARANTINE_ROWS=25 power_bar.lua:112,799-804 — outside
guard.run so quarantine line never names it. pb.last_error :795 stored,
never read by diag; pb.last_state frozen (update :759 no longer runs).
Intermittent failures invisible. WORST TRAP.

T2 Guard quarantine visible but evidence-light: announce once + diag
count/[q] guard.lua:112-133, diag.lua:1200-1259. Gaps: no last-err text
(first error only in scrolled chat); post-quarantine calls uncounted
guard.lua:173-179 (count freezes); refusal() guard.lua:135 shares table
(refusal volume indistinguishable from throws).

T3 Migration pcalls swallow: option_tables.lua:8882-8923 discards ok/err
per migration; flag never latches (config.lua:211,235 shape), retries
every login silently. migrate_sizing chains debuff228 inside itself
config.lua:544-545 (earlier throw skips it). 15/16 latches faceless.

T4 Silent probes presenting as off: LibAnimate main.lua:86 (false
:118-119); AceConfigDialog dashboard.lua:1019/designmode.lua:288 (discarded
pcall dashboard.lua:1021); LibSharedMedia dashboard.lua:818; LCD absence
classes/paladin.lua:45 (Register counter main.lua:4214-4219 counts
failures, not absence); AceConfigRegistry designmode.lua:1048/ldb.lua:187.

T5 Swallowed pcalls in drivers (worst list):
- guard-absent fallbacks stance_icon.lua:662, alert_group.lua:591,
  cast_bar.lua:736 collapse failure to nil (guarded twins counted :660/:589/:734).
- Alert producer inner pcall alert_group.lua:563-568: get_alert_state throw
  => state nil => rows hide; guard never sees it. Permanently-throwing
  producer = "no alerts" forever.
- Dashboard bare pcalls dashboard.lua:866-905,2596,4277 (apply_settings,
  update calls) — options silently not applying.
- Aura container aura_icons.lua:1521-1524 wiring, :1559,1575 Hide,
  :1588-1605 policy/UpdateAllAuras — dead container, stale rows, no trace.
- Combo guard-absent fallback druid.lua:1844, rogue.lua:1875 bare pcall
  (guarded twins druid.lua:1839-1840, rogue.lua:1870-1871 counted).
- Benign majority: compat probes (nil=unknown contract), cosmetic
  font/texture pcalls hud.lua:588, aura_icons.lua:1224-1283, sounds
  alert_group.lua:163, paladin.lua:1219.

T6 forever_guide or-0 smell STILL LIVE: :953 rage, :1528-1530 cp/energy/snd,
:1679 rage, :1720-1721 energy/cp, :1856 mw_stacks; clock or-0 :66,726.
Bounded by upstream inputs_unknown (rogue.lua:1403-1411; FG threads
forever_guide.lua:2312,2333) on UI path; direct evaluate callers bypass.
Fix level = diag guide unknown= token (Part 2), NOT model default changes.

T7 Bar-coupled freeze: escaped = stance/power/alert/cast/CTH/UH/hunter
tick_host. Still coupled: nextaction_ui.on_bar_update nextaction_ui.lua:946-955
via class hooks (druid.lua:2255, hunter.lua:1618, paladin.lua:1986,
rogue.lua:2405, shaman.lua:2950, warrior.lua:3684) dispatched bars.lua:1557-1569;
HUD.on_bar_update hud.lua:896 -> on_update hud.lua:2091; hunter trap expiry
hunter.lua:1571 (display self-heals by time :2404-2406, state stale).
Bars class-off/unbuilt => guide+HUD freeze on last frame, no token.

T8 Secret collapses: BAD — guide unknown 1-bit; presence wrapper nil,nil
compat.lua:2504-2511 (use details accessor); shaman nil-write shaman.lua:4059.
GOOD (distinct) — combo #13; cast whys cast_bar.lua:638,664; power whys
power_bar.lua:695-724; RGX ready/off/? diag.lua:515-528 but latch REASON
collapsed compat.lua:1289,1299,1305,1311,1377. Spell-known channel:
call-local fallback compat.lua:318-327 never stored => propose
api._spell_known_channel store at :322-327.

T9 Error-ring escapes: installed post-init only main.lua:1148-1150
(pre-install load errors unobservable); eviction silent diag.lua:1705-1708;
pcall'd failures never reach handler (T5). C_Timer callbacks (26 lines;
heartbeat main.lua:3677-3746, aura poll :1568-1584, swing_source.lua:203):
handler reach UNVERIFIED U2. Uncatchable: ADDON_ACTION_BLOCKED protected
calls compat.lua:1899-1901, main.lua:3487 (pcall cannot catch). Combat-
lockdown taint surfaces beyond that: no bench-cited instances => UNVERIFIED.

T10 Latch visibility: RGX visible/reason-collapsed; spell-known invisible;
family visible (family=, proj=/exp=/bcc= main.lua:4233-4235); power
quarantine invisible (T1); migrations 1/16 (T3); tick gate visible (T10 good).

T11 rawget collapse: absent class row vs unreadable profile both `?`
diag.lua:389-391 (correct vs phantom-row trap config.lua:194-206; document).

T12 Stale stamps: hunter trap phase placed-only hunter.lua:2349,2358 cleared
only by time :2382-2384/malformed :2378-2380 — NO trigger clear (trap-lane
residual confirmed live); pb.last_state frozen post-quarantine (T1);
S.detail reused stance_icon.lua:450-462 stale on nil evaluate.
Cleared correctly: alert rows alert_group.lua:531-538; cast key
cast_bar.lua:651-656; warrior slam/op warrior.lua:1361,2671-2674.

## PART 4 — RANKED BUILD SPEC

Budget: worst 91 vs cap 96 diag.lua:119,121. New verbose lines ~14 => cap
96->112 with re-cut comment (R-lane W7 precedent). Default output UNCHANGED
(config only). No headers in collect_lines (parity). Each new section
pcall-degrades `<name>=error` (precedent diag.lua:1906-1920). All stores at
EXISTING transitions — anything needing new per-frame scan = REJECT.

P1 (traps + core health):
- drv line: last_tick_at stores stance_icon.lua:660, alert_group.lua:589,
  cast_bar.lua:734, power_bar.lua:788, CTH/UH driver sites Part 2. M.
- power += restricted/costseg from pb.last_state power_bar.lua:727,533. S.
- pbq line from pb.failures/last_error power_bar.lua:793-795 (+quarantined
  bool store :799). S.
- mig line all latches (diag-build rawget). S.
- libs line silent probes (diag-build). S.
- errors total/dropped + install_ok diag.lua:1705,1746. S.
- qerr last guard error store guard.lua:112. S.
- anim ok/fail counters main.lua:137. S.
P1 total ≈ M.

P2 (per-class): guide unknown+reason latch (sites Part 2) M; guide2 at
nextaction_ui.lua:935 S; hud2/cth2/util2 loop counters M; war/pal/sha/dru/
rog S each (existing fields); hun M; stance last_state S; castbar S;
alerts S; ench S; spellknown channel compat.lua:322-327 S; profile sanity
M (probe-gated). P2 total ≈ M-L.

P3: prac (producer UNVERIFIED) M-defer; RGX reason (5 compat sites) S;
guard refusal/throw split M; bar-coupled driver ages M. REJECT: any new
per-frame scan.

UNVERIFIED probes: U1 pairs() over real AceDB profile root = saved keys
only? U2 C_Timer throws reach seterrorhandler? U3 pane EditBox (R-lane,
unchanged). U4 exact insertion line inside guard.note at build time.

## Coverage summary

30 systems: EXACT 12 (Part 1 rows grouped), PARTIAL 9, NONE 9.
≈40% exact / 30% partial / 30% none — BUT code-state exists for ~85% of
gaps; only practice-session-owner + RGX-reason need producer discovery.

Top-10 traps: 1 T1 power quarantine. 2 T3 migration swallow. 3 T5 alert
inner pcall. 4 T7 bar-coupled freeze. 5 T5 dashboard bare pcalls.
6 T4 LibAnimate/ACD silence. 7 guide unknown 1-bit. 8 T12 trap no
trigger-clear. 9 T9 ring eviction/pre-init blindness. 10 T6 FG or-0.

Build list: P1 8 items ≈M; P2 15 items ≈M-L; P3 4 items. No invented
fields: every producer above cites an existing field or transition.