# SwedgeTimer v2.2.8 release-candidate deep-polish audit — functional (2026-12-13)

READ-ONLY audit lane. No product edits. Scope: commits 3711230..e8a9706
(2.2.8 waves), focus files alert_group / cast_bar / whats_new / combo factory
(bars.lua + rogue/druid wiring) / power_bar cost segment / weapon-enchant
accessor+consumers / trap+totem bars (class_tools_hud) / pet+feed+ammo badges
(hunter_ui) / aura glow+entry anims (aura_icons) / range ladder
(hunter_window, hunter_ui, weave_range, main) / diag P1+P2 / dashboard styling.
Baseline: bench/audit228_synthesis_2026-12-13.md + per-lane buildout reports
skimmed (counterattack, alert_group, combo, castbar, castcost, weapon_enchants,
hunter_reminders, trap_totem_bars, aura_anim/glow, dash_styling, diag_p1/p2,
hunter_range), tail of desks/journal.md. Tree state at audit: version still
2.2.7 in both places that must move together (SwedgeTimer.toc:6,
main.lua:5) — the bump is the follow-up lane's, checklist in M1 below.
Full test harness not re-run by this lane (orchestrator-owned validation);
every claim below is code-read with file:line evidence.

## Ranked findings

### MUST-FIX before release

**M1 — What's New 2.2.8 entry still ships as "pending" (bump-lane checklist).**
whats_new.lua:31-35: date = "In development", pending = true, summary
prefixed "In development: ...". WN.resolve_release (whats_new.lua:128-135)
prefers the exact version match, so the moment ST.addon_version becomes
"2.2.8" this entry is what every first-login user sees — subtitle renders
"· in development" forever for this release.
Exact fix shape (in the bump lane, together): SwedgeTimer.toc:6 and
main.lua:5 → "2.2.8" (keep in sync, main.lua:7-10 comment contract);
whats_new.lua entry → date = "2026-12", remove pending = true, drop the
"In development: " summary prefix; CHANGELOG.md [Unreleased] heading →
[2.2.8] and delete the "Version stays 2.2.7 until release" sentence in its
verification-status line. Size: ~6 lines across 4 files. Note the gate is
correct as-is pre-bump: a 2.2.7 build keeps showing 2.2.7 notes.

**M2 — Druid legacy show_druid_pips = false is flipped ON by the AceDB fill;
the resolver's legacy branch is dead in-client.**
classes/druid.lua:1718-1735 (ST.DRUID.combo_points_enabled): new key wins
if present, else legacy show_druid_pips (false = deliberate off), else true.
But config_presets.lua:503 ships combo_points_enabled = true, and AceDB
copyDefaults fills that into every existing profile at login — the tree's own
costseg comment states the mechanism ("nil (pre-key profiles) reads false
until AceDB fills this shipped default", config_presets.lua:163-166). So
rawget(db, "combo_points_enabled") is never nil in-client and the legacy
branch never fires; a druid who deliberately turned pips off on 2.2.7 gets
combo points ON after upgrade. The druid.lua comment itself admits the
residual. The dashboard resolver get (dashboard.lua:2757-2760) has the same
dead shape. Exact fix shape (window is cleanest pre-ship): one-time migration
chained with migrate_bars_polish_228 (config.lua:721): if
rawget(class_db, "show_druid_pips") == false then
class_db.combo_points_enabled = false. Order-safe either side of the fill
(an explicit false is never overwritten by copyDefaults fill of a missing
key, and post-fill it overwrites the filled true). A post-upgrade user who
toggled combo ON via dashboard while legacy false still sits in the profile
flips off once — acceptable, one-time, re-toggleable; note it in the
migration comment. Alternatively delete the legacy branch + resolver comment
claim and document the flip — but preserving the deliberate-off is the
house pattern (exact-match migrations elsewhere). Size: ~10 lines + pin.

### SHOULD

**S1 — Totem painter: plain gate guards only the vertical bar; cooldown
arithmetic/text run on the same values regardless (comment overclaims).**
class_tools_hud.lua:1240-1258: plain is computed with the is_secret
re-guard, but the branch below computes rem = (st_n + dur_n) - now,
icon.cooldown:SetCooldown(st_n, dur_n) and set_countdown_text(icon, rem)
whenever st_n/dur_n are numbers — secret or not. The comment at :1236-1239
claims "secret => NO Lua arithmetic on the values". Reachability today: nil —
compat api.GetTotemInfo nil-degrades the whole read when any field is
secret (compat.lua:2334-2336), so a secret start/duration cannot reach this
seam while compat keeps that contract. Latent + comment-truth defect, not a
live throw. Fix shape: add plain to the branch condition
(if plain and st_n and dur_n ...) so a secret read keeps the icon and hides
cooldown/text/bar exactly as the comment promises; or correct the comment to
say the gate is bar-only because compat owns the guarantee. Size: 1 line.

**S2 — Icon texture paths in the new hunter badges + compat GetItemIcon lack
the is_secret belt the new modules apply.**
compat.lua:2403-2411 (api.GetItemIcon): pcalls the probe and returns the
icon with no secret check — asymmetric with sibling api.GetInventoryItemTexture
which nil-degrades secret (compat.lua:2132-2142). Consumer:
hunter_ui.lua:2649-2654 passes it to badge.tex:SetTexture(icon) on the ammo
badge icon change. Same shape in the badge texture ladders:
hunter_ui.lua:2321-2322 (Mend) and :2479-2480 (Feed) take
api.GetSpellInfo(...) icon (3rd return) on truthiness alone, vs cast_bar.lua
resolve_icon and alert_group.lua resolve_icon which both check
type(icon)=="string" + is_secret before caching/painting. Spell/item
icons are static DB data (no SecretWhen predicate is known on these fields),
so this is defense-in-depth + house-pattern consistency, not a demonstrated
throw. Fix shape: if not ok or is_secret(icon) then return nil end in compat
GetItemIcon (1 line, matches GetInventoryItemTexture); add
and not api.is_secret(icon) to the two ladder conditions (api.is_secret is
the guarded probe fallback-safe form used throughout hunter_ui). Size: ~3 lines.

**S3 — Cast-bar secret face can paint a stale spell name.**
cast_bar.lua paint_secret: if type(raw_name) == "string" then
pcall(sb.text.SetText, sb.text, raw_name) — a secret string is fed to the
font sink; if the client rejects it the pcall contains the throw but the
previous spell's text stays and the bar shows with the wrong name. The same
module's read_secret_cast already secret-checks raw_name before comparing
it for the Auto Shot exclusion; the paint path doesn't. Fix shape: mirror it —
if type(raw_name)=="string" and not is_secret_value(api, raw_name) then
SetText... elseif shown then Hide end (the hide-text else-branch already
exists for the non-string case). Size: ~3 lines. In-client probe still owed
for whether SetText accepts secret strings (display sink) — the fix is safe
either way.

**S4 — Generic cast bar height/colour have no control on any surface.**
cast_bar_height (preset 15 ×3 classes, config_presets.lua:471/1094/1703;
consumer clamp cast_bar.lua:237) and cast_bar_color (preset {1,1,1,1} ×3;
consumer cast_bar.lua:254) are unreachable-by-UI keys: no dashboard slider or
swatch (only the hunter bar's own, dashboard.lua:2834/2902), no AceConfig
widget (only hunter's, option_tables.lua:5759/5772). The enabled toggle
exists on both surfaces for shaman/druid/paladin. Fix shape: dashboard
CLASS_SLIDERS entry (8..28 px, hunter precedent) + colour swatch spec for
SHAMAN/DRUID/PALADIN following the hunter_cast_bar_color spec shape
(dashboard.lua:2902,3111 — note the generic colour is stored 0-1 floats, the
hunter cast-colour contract, so the swatch spec must not reuse the 0-255
getter/setter unchanged); options range+color widgets mirroring
option_tables.lua:5759-5783 keyed on the generic keys. Size: ~40 lines.

**S5 — Options (/st options) widgets missing for wave keys whose siblings
have them (dashboard covers all of these; AceConfig surface is incomplete).**
Reference-exact gaps, sibling precedent in parens:
(a) power_bar_costseg_enabled — siblings power_bar_enabled/height/
text_enabled all have widgets (option_tables.lua:975-1036); dashboard toggle
exists (dashboard.lua:1078). Add toggle beside them.
(b) Hunter pet-low/feed/ammo toggles + hunter_pet_low_threshold /
hunter_ammo_low_threshold — sibling badge toggles exist
(option_tables.lua:5890+ BW/Frenzy); dashboard toggles+sliders exist
(dashboard.lua:2662-2666,2839,2847). Add hunter badge-section widgets
(thresholds: pet-low is a 0..1 fraction — slider percent conversion mirrors
dashboard.lua:2839 to_display/from_display).
(c) aura_icons_pandemic_glow — siblings aura_icons_enabled/
show_debuffs/size have widgets (option_tables.lua:315-376); dashboard exists
(dashboard.lua:1994). Add toggle in the aura block.
(d) proc_alerts_enabled / proc_alert_sound_enabled — no AceConfig widget
anywhere; dashboard per-class cards exist for the four producer classes
(dashboard.lua:2663-2664,2716-2717,2789-2790,2813-2814). Add shared-class
widgets if the options census is meant to be complete; dashboard remains
primary. Size: ~60 lines total, one lane. None of these block release
(dashboard-first product since 2.2.6), but the census claim in the 2.2.8
What's New entry ("Every shipped setting reachable") is only true for /st.

**S6 — Classic hud_show_counterattack missing from the explicit hunter
options list (one line).** The slot ships (classes/hunter.lua:4427 descriptor,
preset config_presets.lua:843), dashboard derives its card from HUD_SLOTS, but
the explicit fallback toggle list at option_tables.lua:6207-6214 (9 entries:
steady/raptor/kill_command/multi/bestial_wrath/rapid_fire/aimed/trinket1/
trinket2) has no counterattack row — buildout residual #3, still open.
Forever side derives automatically and is clean. Fix: add
{ key = "hud_show_counterattack", name = "Counterattack", desc = "Show the Counterattack icon (glows while usable)." }
in descriptor order (after aimed, matching HUD_SLOTS order). Size: 1 line + pin.

**S7 — Combo factory repaints unconditionally every driver tick.**
bars.lua:2651 set_style has no same-style latch (show_only Show/Hide loop
+ full repaint), and both wirings call it every tick before painting:
classes/rogue.lua:1864-1866, classes/druid.lua:1802-1804, on a 0.1 s poll +
UNIT_POWER_FREQUENT events. paint_readable/paint_raw then redo
SetVertexColor/SetMinMaxValues/SetValue/SetText for all 5 segments + bar at
10 Hz even when n/style are unchanged. Sibling contrast: alert_group
paint_row churn-guards label/text/icon; cast_bar latches colour/layout/
text-tenth. (The legacy new_pips pips_set is also unlatched, so this
follows precedent — but set_style's Show/Hide loop is new churn on top.)
Fix shape: in set_style, if state.style == normalized then return end
after the first-call paint (the caller's subsequent set/set_raw in the same
tick repaints the value); keep the repaint path for real switches. Size: ~4 lines.

**S8 — Stale comments shipped by the waves (comment-only fixes).**
(a) power_bar.lua:66-68 and :258-261: "ships nil-safe OFF... until the
in-client geometry probe passes; the preset key + options widget are the
later presets-pass follow-up" — preset shipped ON (config_presets.lua:163)
and dashboard widget exists (dashboard.lua:1078); only the options widget is
still owed (S5a). Rewrite both comments to the shipped state.
(b) aura_icons.lua:770-771 (option_pandemic_glow): "Dashboard/preset wiring
is owed by the options pass" — both landed (config_presets.lua:187,
dashboard.lua:1994). Delete/rewrite the sentence. Size: text only.

### NICE

**N1 — Diag castbar never-ticked line reads a field CB never publishes.**
diag.lua:2471 reads cb.class in the last_state == nil branch, but
cast_bar publishes class only inside last_state (cast_bar.lua:627+). The
never-ticked face therefore always prints class=?. Fix: publish
CB.last_class in class_of consumers, or drop the segment. Size: 2 lines.

**N2 — Dead state field row.fading_key.** Written alert_group.lua:473,483
and initialised :657; read nowhere (grep-verified). The mid-fade re-entry
safety it presumably guarded is actually provided by paint_row's
stop_row_animation (door Stop semantics). Remove field + writes. Size: 3 lines.

**N3 — Alert header "classic family inert pin" is stale.** alert_group.lua:48
"When no producer is published (classic family inert pin: module present,
nothing wired)" — producers are wired on classic too (warrior stamp reader
classes/warrior.lua:2145 is family-independent; hunter counterattack probe
classes/hunter.lua:4164-4172 unconditional; rogue/shaman producers likewise).
Reword to "when the active class publishes no producer". Size: text only.

**N4 — Proc-alert rows bypass the shared font chain.** alert_group.lua:638,641
create label/value FontStrings with the GameFontNormal template and never
call st.utils.apply_font, while cast_bar (cast_bar.lua:521,908), combo bar
text and power_bar (power_bar.lua:988) all route through apply_font — so the
user's font choice (e.g. bundled Lato) applies everywhere except the center
alerts. Template fonts always render (fail-safe), so cosmetic only. Fix:
apply_font after creation, cast_bar shape. Size: ~4 lines.

**N5 — Micro perf, three sites (all optional).**
(a) cast_bar apply_color (cast_bar.lua:537-538) allocates a colour table +
key string per paint via color_for (:254) at the 0.05 s poll even when
unchanged — latch on the raw stored table identity first.
(b) ui.range_bounds() (hunter_ui.lua:1510) runs 2-3 pcall'd GetSpellInfo
reads (spell_range_edge :1491+) and allocates a fresh edges table via
hunter_window.range_edges on every range-helper tick (:1705) — the
fresh-read rationale is documented (:1487-1490, Hawk Eye rank change), but a
1 s throttle (lone_wolf_verdict retry shape, classes/hunter.lua:4239+) or a
reused table would keep the semantics at lower cost.
(c) CTH.check_trap_trigger pcalls api.GetSpellInfo every 0.10 s tick
while a trap is placed (class_tools_hud.lua:518-525) — cache the localized
name on the placed_trap record at record time (:476). Size: ~5 lines each.

**N6 — Paladin/Druid dashboard has no Proc Alerts card (by current design).**
Shared preset fills proc_alerts_enabled = true on every class
(config_presets.lua:105) and AG.init runs for all classes (main.lua:1545),
but only hunter/shaman/rogue/warrior publish get_alert_state and only those
four have dashboard cards. For paladin/druid the group is inert and the
toggle would do nothing — adding cards now would be a dead control. Leave
as-is; add cards when/if producers land. No code change requested.

**N7 — Dashboard cast-bar toggle get ignores the master switches.**
CB.enabled_for (cast_bar.lua:225-231) also requires class/profile enabled,
but the dashboard gets (dashboard.lua:2698,2719,2778) read only
cast_bar_enabled ~= false — the card can show ON while the bar is hidden by
a master. Mirror the masters in the get, or accept (same pattern as other
dashboard toggles — check before changing one card). Size: ~3 lines x3.

**N8 — Profile keys animate_ui / show_whats_new are dashboard-only.**
config.lua:61-62 presets; dashboard overview toggles (dashboard.lua:3991-4012)
+ popup footer checkbox (:3476). No AceConfig rows. Dashboard-only precedent
exists for profile keys; add options rows only if the census standard
requires both surfaces. No functional defect.

**N9 — Combo widget registers its design element only on first enable.**
ensure-on-first-tick (classes/rogue.lua ensure_combo_points) means a disabled
combo widget has no design-mode element to drag. Nothing is visible to drag
while disabled, so this is defensible; note only.

## Surface census (wave keys: preset → dashboard → options → gate → verdict)

| key | preset | dashboard | options | consumer gate | verdict |
|---|---|---|---|---|---|
| animate_ui (profile) | config.lua:61 true | overview :3991 ✓ | ✗ | rawget ~=false (main.lua:104, aura_icons.lua:741) | OK dash-only (N8) |
| show_whats_new (profile) | config.lua:62 true | overview :4004 + footer ✓ | ✗ | rawget ==false hides (whats_new.lua:108) | OK dash-only (N8) |
| whats_new_seen_version | deliberately unshipped (rawset) | — | — | ==version suppresses (:111) | OK by design |
| proc_alerts_enabled (shared) | config_presets.lua:105 true | 4 producer classes ✓ (:2663,2716,2789,2813); paladin/druid ✗ inert | ✗ | ==false hides (alert_group.lua:549) | OK (N6) |
| proc_alert_sound_enabled | :106 false | same 4 ✓ | ✗ | rawget ==true only (:377) | OK |
| proc_alerts_x/y | :107-108 0/200 | design-mode only | ✗ | tonumber+NaN (place) | OK by design |
| power_bar_costseg_enabled (shared) | :163 true | ✓ Bars :1078 get==true = gate | ✗ (siblings :975+) | ==true (power_bar.lua:263) | functional OK; S5a, S8a |
| cast_bar_enabled druid/shaman true, paladin false (hunter/warrior/rogue absent by design) | :470/:1702 true, :1093 false | ✓ :2697/:2718/:2777 custom get ~=false = consumer | ✗ generic (hunter own-bar ✓ :5751) | ~=false + masters (cast_bar.lua:225-231) | OK; S5d, N7 |
| cast_bar_height | 15 ×3 | ✗ | ✗ | tonumber clamp 6..40 (:237) | no control anywhere — S4 |
| cast_bar_color | {1,1,1,1} ×3 | ✗ | ✗ | tonumber channels, fallback white (:254) | no control anywhere — S4 |
| cast_bar_x/y | 0/100 ×3 | design-mode only | ✗ | tonumber NaN-guarded place() | OK by design |
| combo_points_enabled (druid/rogue) | true ×2 (:503,:1472) | ✓ resolver get (:2752,:2792) | ✓ toggle (:6579,:7701) | resolver rawget new→legacy→true (druid.lua:1718, rogue.lua:1791) | M2 legacy branch dead in-client |
| combo_points_style | "segments" ×2 | ✓ cycle :2965/:2973 | ✓ select :6589/:7709 | normalize→segments (bars.lua factory) | OK; S7 churn |
| hunter_pet_low_badge_enabled | :895 true | ✓ :2662 | ✗ (sibling :5890) | ==false hides (hunter_ui.lua:2339) | OK; S5b |
| hunter_pet_low_threshold | deliberately unshipped (:893) | ✓ slider :2839 | ✗ | tonumber (0,1] else 0.5 (:2254) | OK by design; S5b |
| hunter_pet_feed_badge_enabled | :902 true | ✓ :2665 | ✗ | ==false (:2497) | OK; S5b |
| hunter_ammo_badge_enabled | :903 true | ✓ :2666 | ✗ | ==false (:2614) | OK; S5b |
| hunter_ammo_low_threshold | :904 =100 | ✓ slider :2847 | ✗ | tonumber ≥0 floor else 100 (:2569) | OK; S5b |
| aura_icons_pandemic_glow (shared) | :187 true | ✓ :1994 get ~=false = gate | ✗ (siblings :315+) | ~=false at creation, reload to apply (aura_icons.lua:776,1116) | OK; S5c, S8b |
| hud_show_counterattack / hud_forever_show_counterattack | :843/:852 true | ✓ derived from slot lists | classic ✗ list (:6207-6214); Forever derived ✓ | slot show_key derivation | S6 (1 line) |
| hud_forever_show_* per-class sets | explicit per class | ✓ derived (FG slots) | ✓ derived (FG) | ==false hides; shipped explicit = core | clean |
| power_bar_height 14→15, spark_width 2→4 (changed defaults) | :155,:379 | existing controls | existing controls | exact-match migration migrate_bars_polish_228 (config.lua:721) | clean |

Gate-semantics mismatches (==true vs ~=false): none found in-client.
Every nil-safe shipped-true key fills via AceDB so consumer/dashboard/preset
agree; the one ==true-gated key (costseg) has preset true + dashboard get
==true. Sandbox-only divergences (plain-table dbs, no AceDB fill) exist for
proc_alert_sound_enabled generic dashboard get, but no in-client path.

## Checked-clean areas (with evidence)

**Secret safety — new code.**
- cast_bar numeric face: read_live_cast type-checks + is_secret-checks
  name/spell_id/start/end BEFORE any comparison, arithmetic or format;
  Auto Shot exclusion runs only on readable values; secret face hands the
  duration object untouched to a pcall'd SetTimerDuration (the one paint
  exception is S3's label). Icon resolution secret-checks before caching.
- power_bar cost segment: select_cost_entry consults secret_fn before
  every field comparison (type via elseif after secret check,
  requiredAuraID/hasRequiredAura guarded, cost/costPercent compared only
  when non-secret); secret flat cost passes raw to the StatusBar sink only.
  insufficient == true (power_bar.lua:543) is safe because consumer calls
  compat api.IsSpellUsable, which nil-degrades secret answers whole-read
  (compat.lua:824) — paint_costseg's own header (:499) records this.
- Weapon enchants: compat accessor nils the whole slot on any secret field
  (compat.lua:2548-2566 detail, :2568-2595 modern table); rogue
  poison_expiry_suffix and shaman imbue consumer type-check
  timeLeftMs/charges before division/format, and treat nil detail as unknown,
  never absent (classes/rogue.lua:2074-2095, classes/shaman.lua:928-950).
- Pet badges: feed checks type + is_secret before happiness compare and
  before damage % formatting (hunter_ui.lua:2449-2463); ammo checks
  item_id/count secret before count > 0 / count <= threshold (:2586-2594,
  :2634) and compat GetItemCount/GetInventoryItemID nil-degrade secret
  (compat.lua:2132,2466). Pet-low divides only after compat UnitHealth/
  UnitHealthMax nil-degrade (compat.lua:975-995) plus a canaccessvalue belt
  (hunter_ui.lua:2276-2300).
- Totem/trap: compat GetTotemInfo whole-read nil-degrade (compat.lua:2334);
  trap stamps are own-clock Lua numbers; duration-object branch pcalls
  IsZero and secret-checks before == true (class_tools_hud.lua:1268-1276);
  set_vertical_bar secret-checks the fraction before clamping (:887-895).
  The one latent gap is S1.
- Range ladder: compat UnitDistance (compat.lua:1983), IsSpellInRange
  (:1872) and is_target_in_swing_range (:1999) all nil-degrade secret;
  weave_range plain_bool/plain_number re-check secret before compare
  (:445-477); hunter_window valid_edge type/NaN/range-validates learned
  edges (:357-375); hunter_ui spell_range_edge secret-checks min/max and
  latches only readable values (:1491-1532).
- Aura glow/entry: zero aura-data reads — style_button reads no aura fields;
  pandemic regions are client-painted from registration only
  (aura_icons.lua:1116-1165, :1055 comment accurate). Repo-wide grep:
  auraData appears only as the aura_data_secret() predicate name
  (aura_icons.lua:2090) and in tests. No new direct auraData field reads.
- Diag P1/P2: lines built through read()/diag_number/enum_token sanitizers
  (diag.lua:2027-2075 drv, :2464-2512 castbar/alerts; ench tri-state via
  compat accessor with pcall, :2514+). Ages use diag_number-filtered stamps.

**Dead/orphaned code.**
- AddItemEnchantment: comment-only in product (aura_icons.lua:1443-1455
  explains the one-way removal); remaining hits are test stub + pins
  asserting zero registrations (tests/aura_icons_state.lua:2610-2644). Clean.
- Counterattack classic consistency: HUD slot (classes/hunter.lua:4427),
  classic glow arm (:4631) and center alert (:4276) all ride the same
  self.counterattack_usable producer — consistent. The missing classic
  guide arm (hunter_guide.lua) is a documented scope deferral
  (bench/buildout228_counterattack_2026-12-13.md residual 2), not an
  inconsistency; classic gets glow+alert, Forever gets the guide cue (S6 is
  only the options-list row).
- Unused fields: fading_key only (N2). No orphaned registrations found;
  TOC lists all three new modules (SwedgeTimer.toc:65-66,77) in safe order
  (utils.lua:41 before cast_bar/alert_group; whats_new.lua:77 before
  dashboard.lua:78, and whats_new is load-order independent — pure data).

**Perf (beyond S7/N5).**
- Alert idle tick: producer nil → compose builds no entries; paint_row
  latches icon/label/text (alert_group.lua paint_row) so a held entry costs
  one bar SetValue per 0.1 s tick. Entry pulse/sound fire on edges only.
- Cast bar: text latched per tenth, icon cached with 5 s bounded retry,
  layout latched on height change — steady-state poll is one compat cast
  read + one SetValue per 0.05 s.
- Hunter badges: 0.2 s scan throttle shared (hunter_ui.lua:173
  BADGE_SCAN_INTERVAL; each updater latches text/anchor), widgets created
  lazily on first qualifying tick (build census untouched).
- CTH vertical bars: created once per icon, reused (ensure_vertical_bar
  :830); painters only SetValue/Show.
- Diag pane: 0.5 s rebuild throttle gated on tab visibility
  (dashboard.lua:984,4221-4223); single-source collect_lines shared with
  /st diag — no second formatter to drift.

**Consistency.**
- Strata set once at init in both new modules (alert_group init
  SetFrameStrata MEDIUM; cast_bar init same); place() never re-sets strata
  or anchors under lockdown — matches stance_icon place discipline.
- Scale: both place() implementations divide offsets by frame:GetScale()
  (alert_group.lua:518-524, cast_bar.lua:467-473), same intent as the
  hud.lua:1194 db-scale division and the combo design save (sx/scale).
- Design-mode descriptors for alert/cast_bar match the DM.register_element
  seam shape (designmode.lua:706; save/reset/enable_path/card) and the combo
  factory's minimal descriptor matches the bar_descriptor precedent
  (designmode.lua:717+). Drag writes are lockdown-deferred via place().
- Fonts: cast_bar + combo use apply_font (N4 is alert-only). No raw SetFont
  in new modules (aura_icons duration/count SetFont at :1223-1224/:1254-1255
  is pre-existing style_button code, pcall'd, font_path()-resolved).
- Colour plumbing: alert = compat get_class_color_table cached per class;
  cast = profile 0-1 floats (hunter precedent, documented); combo =
  convert_color sibling path. No new colour-source inventions.

**Edge cases / first-login / swaps.**
- What's New: schedule latch sets only after a timer seam exists
  (whats_new.lua:202-214 — missing C_Timer.After leaves latch unset for
  PEW retry); combat defers to PLAYER_REGEN_ENABLED flush (main.lua:2588,
  whats_new.lua:185-191); seen-version stamped before show by design
  (whats_new.lua:170, TacoTip semantics documented :148-154); force path
  (/st whatsnew, main.lua:4451) bypasses deferral — user-invoked, consistent
  with /st opening in combat. nil-profile reads fail closed pre-init.
- Class/spec change: activation is once-per-session (main.lua:1110
  class_activated latch) so mid-session class swap is a non-event; both new
  modules re-read active class per tick (alert_group.lua:568, cast_bar
  class_of :195+) and cast_bar re-checks SUPPORTED every update, hiding on
  unsupported — correct under an explicit class_activation pick + reload.
- Fresh install / nil DB: AG.init/CB.init touch no db at build (place/height
  read nil-safe defaults); combo resolver fail-closes on non-table db
  (druid.lua:1719, rogue.lua:1792); costseg/cast/pandemic nils read through
  preset fills post-AceDB. Sandbox nil-db paths exercised by the suites.
- Combat lockdown transitions: new frames are insecure, rows start hidden,
  place() defers anchors, ticks write only Show/Hide/texture/text/bar value
  (alert_group header contract verified in code; cast_bar same shape).

## Unverified (needs the operator's in-client pass, not this lane)

- Forever secret behaviour of the cast-bar duration sink, combo segments raw
  feed, cost-segment geometry, pandemic regions and entry fades (all
  UNCONFIRMED in-client per CHANGELOG head). Diag castbar/alerts/drv/ench
  receipts are the probe surface.
- Whether SetText accepts a secret raw_name on the secret cast face (S3 fix
  makes this moot).
- Hawk Eye learned-edge movement (N5b note) in a live session.

## Recommended fix-lane order

M1 (with the version bump) → M2 migration → S1+S3 (secret-face hygiene,
~4 lines) → S2 icon belts (~3 lines) → S7 combo latch (~4 lines) → S6
one-liner → S4 cast-bar widgets → S5 options widgets → S8 comment sweep →
N1/N2/N3/N4/N7 smalls. Nothing above requires behaviour changes beyond
M2's deliberate-off preservation; S4/S5 are additive surfaces.