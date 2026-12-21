# SwedgeTimer v2.3.0 — Rogue / Druid / Hunter visual/UX fine-tuning audit (2026-12-15)

Read-only audit. This bench file is the only write from this audit (no product
code edited, no commit, test suite not run). Baseline to verify/refute:
`bench/plan_v230_2026-12-15.md` §3 (Rogue/Druid/Hunter) + §4. Priors
`bench/audit228_*` + `bench/forever_polish_2026-12-14.md` were treated as
leads only; every load-bearing claim below was re-verified in the current
tree with fresh `file:line` citations.

**Tree state audited:** HEAD `deabad6` (2.2.9) + the uncommitted v2.3.0
working tree (17 modified files at audit start). **One item needs explicit
parent adjudication:** the tree already contains an uncommitted rogue
combo re-anchoring edit (`bars.lua` `relative_to` support +
`classes/rogue.lua` hang-under-power-bar latch) that post-dates plan
wave 1. Per the stop-edits instruction for this lane, that edit is
documented below as **proposed fix P1-1R with evidence and residuals** —
neither endorsed nor reverted here. It is the subject of §1.2. Druid has
no equivalent edit in-tree (§1.1). This report supersedes the earlier
same-path draft, whose line numbers pre-date the 21:43 working-tree
edits to `bars.lua`/`classes/rogue.lua`/`power_bar.lua`.

**WoW MCP connectivity (honest):** the WoW MCP (`tools.wow.*`) is **not
connected in this session** — `tool_search` for wow-api/lint returned
zero matches. Ground truth instead from the same sources the MCP
indexes: `git -C /home/sam/wow-ui-source show origin/forever:...`
(head `e52e9b10a`, 1.60.1) and `origin/classic_anniversary:...`
(head `2e3408291`, 2.5.6) — never `classic_era` as an Anniversary
substitute. Forever-custom spell data is DB2, not UI source:
MCP/UI-source-silent ≠ absent (stated per item where it matters). The
`wow_lua_lint` forever+vanilla pass remains owed from a harness that
has the MCP (plan §10).

**Priority key:** P1 = wrong/invisible/misleading in normal play or a
user-named requirement violated. P2 = visible polish/UX debt.
P3 = housekeeping/probe. "Smallest fix" sizes are code-only estimates
excluding the in-client sea trial.

## 0. Wave-1 landed items — spot-verified in current tree

| Item | Evidence (current tree) |
|---|---|
| Rogue combos saturated red | `classes/rogue.lua:1851` (`color = { 255, 38, 38, 1 }` in `combo_opts`) |
| Rogue energy-tick colour red | fallback `classes/rogue.lua:129`; shipped preset `config_presets.lua:1437`; fixture `tests/rogue_state.lua:483` |
| Druid combos blaze orange, 13px/3px gap | `classes/druid.lua:1773-75` (`{ 255, 96, 20, 1 }`, `size = 13`, `gap = 3`); gap const `classes/druid.lua:994` (`DRUID_PIPS_BOTTOM_GAP = 18`) |
| Power-bar value-text shadow | font at `power_bar.lua:1049`; guarded 1px black shadow `power_bar.lua:1059-64` |
| Combo bar-style text shadow | `bars.lua:2492-2500` (font 12px at `bars.lua:2481`) |
| Alert-group label/value shadows | `alert_group.lua:651-68` |
| Aura buff row +2px | `A.TEXT_CLEARANCE = 18` at `aura_icons.lua:172` (formula use `aura_icons.lua:1764`) |
| Hunter Rapid Fire label + badge shadows | `hunter_ui.lua:709-14` (label `:704-17`), `hunter_ui.lua:813-18` (badge text) |

Factory facts used throughout: default style `"segments"`
(`bars.lua:2357`), fixed count 5 (`bars.lua:2358`), cell size defaults
to `PIPS_SIZE = 10` (`bars.lua:2147`, applied `bars.lua:2369`),
`height = opts.height or size` (`bars.lua:2371`), total width
`count*size + (count-1)*gap` (`bars.lua:2375`). Energy fill
`COLOR_ENERGY {1.00, 0.85, 0.10}` at `power_bar.lua:151`.

---

## 1. P1-1 — Combo row vs power bar: band collision (Druid live; Rogue proposed fix in-tree with residuals)

### 1.1 Geometry (verified, all families — pure anchoring, no family gate)

- Combo frame is anchored `BOTTOMLEFT y=-18` on the mainhand **anchor**
  frame: rogue fallback `classes/rogue.lua:1847-49`, druid
  `classes/druid.lua:1769-71` with `DRUID_PIPS_BOTTOM_GAP=18`
  (`classes/druid.lua:994`). A `BOTTOMLEFT` point places the frame's
  **bottom** edge 18px below the anchor bottom; the frame extends **up**
  `height` px (`bars.lua:2371`, `frame:SetSize(total_w, height)` +
  `SetPoint` at `bars.lua:2422-23`). Bands relative to anchor bottom:
  rogue (height 10, no size/height passed at `classes/rogue.lua:1846-53`)
  **[−18, −8]**; druid (height 13) **[−18, −5]**.
- Power bar: `SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -pb.GAP)`
  (`power_bar.lua:494`), `pb.GAP = 2` (`power_bar.lua:112`), default
  height 15 (`power_bar.lua:104`, preset `config_presets.lua:155`),
  `MIN_HEIGHT = 10` (`power_bar.lua:110`). Band **[−17, −2]**.
- Power bar anchors the bottom-most enabled melee row
  (`pb.anchor_choice`, `power_bar.lua:223-34`: offhand > mainhand >
  ranged). Shipped defaults put both classes on mainhand: druid hands
  are mainhand-only (`main.lua:250`), rogue ships
  `offhand.enabled = false` (`config_presets.lua:1571-72`). Power bar
  ships ON (nil-safe `~= false`, `power_bar.lua:217`; preset
  `config_presets.lua:154`).

**Overlap:** rogue 9px of its 10px band, druid 12px of its 13px band,
sit inside the power-bar band — at every allowed height (even
MIN_HEIGHT=10 puts the power bottom at −12, still inside the combo
band). Draw order makes it worse either way: power frame level =
anchor level + 1 (`power_bar.lua:504-14`) over an opaque black bg
(`BG_COLOR {0,0,0,1}`, `power_bar.lua:154`, painted at
`power_bar.lua:967`); combo frame is a child of the anchor
(`bars.lua:2421`). So the combo is either hidden behind the opaque
power bg (leaving a ~1px sliver) or painted over the energy fill —
the camouflage wave 1 just fixed, now red/orange-on-yellow with the
dark-red cost-segment warn (`power_bar.lua:160`) nearby. Which outcome
wins is client frame-level arithmetic that cannot be settled offline
(probe §7.1), but both are wrong. This also refutes the 228 buildout
note that read −18 as the combo's **top** edge.

Secondary collision in the same band: the centred bottom texts hang
from the visuals frame — rogue poison text `TOP vf BOTTOM -2`
(`classes/rogue.lua:2050`), druid countdown `classes/druid.lua:2143`
and TTD (`classes/druid.lua:2166`, offset const `:997-98`). These sit
in the power-bar band, centred, while the power bar's own value text
is also centred (`power_bar.lua:1051`). Combo widths are left-aligned:
rogue 58px (5·10+4·2), druid 77px (5·13+4·3), per `bars.lua:2375`.
On narrow bars the centred texts and the combo row contend for the
same pixel rows even after the band fix; treat as stack-rhythm work
in the same pass (probe §7.1).

### 1.2 Proposed fix already in-tree for Rogue (P1-1R) — evidence + residuals

The working tree contains (vs HEAD `deabad6`):

- `bars.lua:2414-23` — factory accepts `opts.relative_to` /
  `opts.relative_point`, defaulting to parent anchoring;
  design-mode reset restores the captured relative anchor
  (`bars.lua:2751-53`). Default behaviour unchanged for other callers.
- `classes/rogue.lua:1840-64` — when `pb.enabled_for(db, profile_db)`
  is true at creation, the combo opts become
  `point="TOPLEFT", relative_to=pb.frame, relative_point="BOTTOMLEFT",
  y=-2`; otherwise the shipped `BOTTOMLEFT y=-18` fallback is kept.

**Why it works geometrically:** the combo's top edge is pinned to the
power frame's bottom edge. Power height changes go through
`frame:SetHeight` on change (`power_bar.lua:472-75`) and anchor-row
changes re-point the power frame itself (`power_bar.lua:491-95`), so
a relative anchor follows both with no per-tick work. Geometry-only:
secret-safe on every family.

**Residual gaps (parent to adjudicate):**

1. **Creation-time latch only.** `ensure_combo_points` returns the
   cached widget immediately (`classes/rogue.lua:1820-23`; druid same
   shape `classes/druid.lua:1748-51`). Toggling `power_bar_enabled`
   after creation, or creating the combo before `pb.frame` exists
   (`pb.init` at `power_bar.lua:952`, called from `main.lua:1524-25`),
   never re-points — the stale geometry (overlap, or a floating row
   under a hidden power frame) persists until reload. Design-mode
   reset also restores the creation-time choice (`bars.lua:2753`).
2. **No test pin.** `tests/combo_points_state.lua` pins the new
   colours/sizes, but contains no `relative_to`/`combo_opts`/`pb.frame`
   fixture (verified: zero hits) — the re-anchor path is untested.
3. **Druid has no equivalent.** `classes/druid.lua:1768-77` is still
   the static `BOTTOMLEFT -18`. The factory comment at
   `bars.lua:2414-16` ("rogue/druid combos hang under the power bar")
   is therefore half-true.

**Smallest fix (S):** (a) mirror the rogue latch in druid ensure
(copy the `combo_opts` pattern; druid `pb.enabled_for` reads the same
db keys); (b) make the latch live in both `update_combo_points`
drivers (rogue `classes/rogue.lua:1874`, druid
`classes/druid.lua:1786`): track the last applied mode on the widget
and `ClearAllPoints`+re-point only when `pb.enabled_for` flips.
**Tests to add:** `tests/combo_points_state.lua` — stub `pb.frame` +
`enabled_for` true/false and a post-creation toggle, assert the
`SetPoint` args and zero band overlap at power heights 10/15/large;
power-off fallback keeps −18.

This is also the precondition for plan §4's "combo points on the
power bar" candidate: decide stacking (below the bar, current
proposal) vs embedding (inside it) deliberately. Embedding would
duplicate the standalone row unless one face is removed — dedupe
census §2 decides.

Per-family impact: identical geometry on Forever/Era/Anniversary;
the fix is family-agnostic constants/latch.

---

## 2. P1-2 — Duplicate-tracking census (user-named "no duplicates" pass)

Surfaces shipping **on** by default (fresh profile): aura rows
(`config_presets.lua:181`), Utility HUD (`config_presets.lua:228`),
Class Tools (`config_presets.lua:246`), main HUD
(`config_presets.lua:70`), alert group (`config_presets.lua:105`).
The aura module itself is Forever-gated (`aura_icons.lua:84-98`:
`st.family ~= "FOREVER"` returns false at `:85-87`).
Verified-good existing dedupe to extend, not findings: main-HUD
Forever namespace already turns rogue SnD/EA off
(`config_presets.lua:1554-55`), druid TF/FF/barkskin etc. off
(`config_presets.lua:610-16`), hunter serpent/hawk off
(`config_presets.lua:862-66`); Forever debuff-bar dedupe
(`config_presets.lua:34`, Rip/Rake defaults `:509-11`); druid Mangle
vf bar paint-gated off on Forever (`classes/druid.lua:2015-21`).

### 2.1 Same-state duplicates (both faces show remaining duration of the same aura, default-on Forever)

| Spell | Faces | Evidence |
|---|---|---|
| Slice and Dice (Rogue) | aura buff row + Class Tools | `aura_icons.lua:383`; `class_tools_hud.lua:154`. CT paints cooldown swipe + countdown from the aura read (`class_tools_hud.lua:1375`, `:1394-97`) — same information as the aura icon's duration text/bar (`aura_icons.lua:1236-49`, `:1284-89`). Main HUD already off on Forever (`config_presets.lua:1555`). |
| Expose Armor (Rogue) | aura debuff row + Class Tools | `aura_icons.lua:473` (incl. TBC 26996); rogue CT slot `class_tools_hud.lua:155` stops at 11198. CT filter is any-source `HARMFUL` for debuff slots (`class_tools_hud.lua:1375`) vs aura `HARMFUL\|PLAYER` (`aura_icons.lua:243`) — any-source is deliberate for the warrior suppressor slot (`class_tools_hud.lua:116-20`, which does carry 26996); for rogue it is a true duplicate. |
| Faerie Fire (Druid) | aura debuff row + Class Tools | `aura_icons.lua:462` (plain FF ladder incl. 9907); `class_tools_hud.lua:146` titled "Faerie Fire (Feral)", primary spell 16857 — on Forever there is no Feral FF (`aura_icons.lua:468-69`); ids include 9907 so it matches, but label/icon id are the wrong family (P3-5). |
| Tiger's Fury (Druid) | aura buff row + Class Tools | `aura_icons.lua:367`; `class_tools_hud.lua:148`. Main HUD tf already off on Forever (`config_presets.lua:616`). |
| Rupture (Rogue) | aura debuff row + main HUD | `aura_icons.lua:472`; Forever main-HUD face ON (`config_presets.lua:1545`). |
| Rapid Fire (Hunter) — worst offender | aura buff row + hunter RF bar + Utility + main HUD (**×4**) | `aura_icons.lua:403`; RF bar `hunter_ui.lua:684-720` (height const `:83`); `utility_hud.lua:74`; main HUD Forever ON (`config_presets.lua:861`). |
| Summon Hawk (Hunter) | Utility icon + aura synthetic badge | Utility `utility_hud.lua:73`, painted from `get_active_hawks` (`utility_hud.lua:1334-35`); badge `aura_icons.lua:2000` calls the **same** `get_active_hawks` (`class_tools_hud.lua:434`) — counts cannot disagree beyond one tick; border colours mirrored (`aura_icons.lua:194`). Still two simultaneous same-state faces. |
| Omen of Clarity (Druid) | aura buff row + Class Tools (+ tick-column halo) | `aura_icons.lua:366` (16870); `class_tools_hud.lua:149` (buff_ids {16864, 16870} — 16864 inclusion is dead-but-harmless, cf. `classes/druid.lua:2117-18`); halo `classes/druid.lua:1940-50`, shipped ON (`config_presets.lua:518`) — see P2-8 for the halo hue defect. |

### 2.2 Complementary-but-simultaneous (Utility cooldown face + aura active face)

Utility slots are cooldown swipes; aura rows are active-duration
faces. During the active window both paint with **different numbers**
(e.g. Deterrence utility shows minutes of CD while aura shows 8s of
buff). Default-on overlaps verified at the Utility definition lines:
Hunter — Rapid Fire, Feign Death, Deterrence, Intimidation, Bestial
Wrath, Misdirection (`utility_hud.lua:74-83`); Druid — Barkskin,
Frenzied Regeneration, Enrage, Innervate, Dash, Berserk
(`utility_hud.lua:128-38`); Rogue — Evasion, Sprint, Vanish, Blade
Flurry, Adrenaline Rush, Cold Blood, Cloak of Shadows, Shadowstep
(`utility_hud.lua:142-52`). Aura-row membership for the §2.1 spells
is cited above; the full per-spell aura line list for the remaining
Utility spells was spot-checked, not exhaustively re-derived — the
census test below should pin the complete table.

### 2.3 Not duplicates (verified — do not "fix")

- **Traps:** CT placed-trap slot (own 60s clock,
  `class_tools_hud.lua:106-09` slots, paint at `:1313`/`:1336`) and
  aura trap-effect debuff ids are sequential phases (placed →
  triggered). The **opt-in** hunter trap badge is a genuine third
  face fed by a second tracker (`hunter_ui.lua:2208`, `:2219` →
  `ST.HUNTER.get_trap_remaining` at `classes/hunter.lua:2440`) while
  CT runs its own `placed_trap` clock — gate is `~= true` hides
  (`hunter_ui.lua:2201`), off by default. P2 when enabled: two
  countdowns for one placed trap can slip apart (plan §3 risk
  verified real).
- **Serpent Sting:** aura debuff (`aura_icons.lua:484-85`) + guide
  upkeep input only (`read_serpent_active`,
  `classes/hunter.lua:3499`); main HUD serpent OFF on Forever
  (`config_presets.lua:862`). Guide faces are transient by design.
- **Poison (target stacks vs weapon):** aura Deadly Poison on target
  (`aura_icons.lua:478`) is a different fact from weapon-poison
  presence (§3 P2-4) — but the shared noun will confuse casuals.
- **Pet Mend tiers:** badge at the slider threshold + alert at
  ≤20% is documented two-tier escalation
  (`classes/hunter.lua:4207-12`, alert producer `:4291-4300`), not
  a duplicate to remove.

**Smallest fix (M, operator decision plan §8.4):** follow the two
landed precedents — (a) Forever-family default-off for the Utility
slots in §2.2 (utility has no `hud_forever_show_*`-style namespace;
add one or a FOREVER_DEDUPED-style bucket), classic defaults
byte-identical; (b) for §2.1 demote the Class Tools face on Forever
via per-slot dashboard cards defaulting off for FOREVER only, with
a migration mirroring `ST.migrate_forever_debuff_bars_228`
(`config.lua:656`). Rapid Fire: keep RF bar + aura row decision to
operator; at minimum Utility + main-HUD CD faces should not both
ship. **Tests to add:** new `tests/duplicate_faces_state.lua`
asserting exactly one default-on same-state face per §2.1 spell on
FOREVER and unchanged classic defaults (existing suites:
`tests/aura_icons_state.lua`, `tests/utility_hud_state.lua`).

---

## 3. P2 findings

### P2-1 — Glow-at-5 never fires in segments/bar styles; unknown segments face reads as 0

- `glow_update` requires `mode == "readable"` (`bars.lua:2524-27`);
  `paint_raw` unconditionally `glow_stop()`s (`bars.lua:2664`).
  Drivers call `glow_full(n >= 5)` **only** in the pips branch
  (rogue `classes/rogue.lua:1904-05`, druid
  `classes/druid.lua:1823-24`); segments/bar branch calls only
  `set_raw`. Net: glow works only in pips style, classic families.
  Default style is segments (`bars.lua:2357`) → no glow anywhere by
  default; on Forever (restricted raw) no style glows. The factory
  doc admits "readable only" (`bars.lua:2337`) but the UX consequence
  for the default face on the focus family is unstated in plan §3.
- Unknown face in segments: grey segment colour at `SetValue(0)`
  (`bars.lua:2561-63`) over black-0.45 tracks (`bars.lua:2448`) is
  visually **empty** — indistinguishable from a true 0, violating
  the house unknown≠0 rule that pips unknown (grey 0.5 cells,
  `bars.lua:2560`) and bar unknown ("--" text, `bars.lua:2568`)
  both satisfy. Reachable when the power read is nil (drivers route
  nil → `set_unknown`, rogue `classes/rogue.lua:1912-13`).
- Secret-safety check (verified good): bar-style restricted paint
  feeds the raw value straight to `SetText` (`bars.lua:2653-55`);
  segments feed raw to `SetValue` with constant ranges
  (`bars.lua:2642-46`); pips restricted → unknown
  (`bars.lua:2624-28`). No Lua comparison touches a restricted
  value anywhere in the factory.

**Smallest fix (S):** (a) in `paint_raw`, when not restricted and
the value is a plain number, the code already computes `n` for the
bar text (`bars.lua:2656-59`) — arm glow from that same `n` (glow
state only; never compare the raw value when restricted). Forever
restricted glow remains impossible without comparing a secret —
state that honestly in the option tip. (b) Segments unknown: paint
segments at constant grey `SetValue(1)` with a constant range, or
reuse the bar-style "--" centred text in segments too.
**Test:** `tests/combo_points_state.lua` — readable segments at 5
arms glow; restricted raw never arms/never throws; unknown segments
paint ≠ empty face.

### P2-2 — Hunter ammo: the reminder hides at exactly zero ammo; no-pet speaks only via one toggleable surface

`ammo_state` (`hunter_ui.lua:2598-2615`) returns `"no_ammo"` when
slot 0 is unreadable **and** the fallback count is not >0;
`update_ammo_badge` hides the badge for any non-`"ready"` state
(`hunter_ui.lua:2655-61`). A hunter who empties the equipped stack
and the slot gets **no face at all**. Partial mitigation present:
readable slot item with count 0 → `"ready", 0` → badge shows "0"
low with glow (`hunter_ui.lua:2651-53`). The empty-slot case cannot
currently be told from a secret slot read: compat
`api.GetInventoryItemID` collapses secret→nil (`compat.lua:2170-78`),
so a naive "slot empty = alarm" would false-alarm on Forever.

**Smallest fix (S–M):** tri-state slot probe in compat
(value | definite-nil | unknown, preserving the distinction the
current wrapper discards); only definite-nil slot + definite-zero
fallback paints a "NO AMMO" badge state. Unknown hides, never
alarms. **Test:** `tests/hunter_state.lua` tri-state table.

Related definite-absent notes (verified sound today): **no-pet /
dead-pet** speak only through the alert group
(`classes/hunter.lua:4301-17`, reading the published pet state at
`:4289-90`); with `proc_alerts_enabled = false`
(`alert_group.lua:552`, preset ON `config_presets.lua:105`) a
petless hunter has no face — acceptable operator choice, document
in the toggle tip. SUMMON/REVIVE are correctly fail-closed while
the Lone Wolf verdict is unknown (`classes/hunter.lua:4302`
requires `"not_known"`; latch `:4234-38`, 5s retry `:4267-69`) —
latch staleness is P3-7. **FEED** (happiness == 1 only, secret-
guarded at `hunter_ui.lua:2467-83`) and ammo-low are badge-only;
no alert-group rows exist for them — verified no double-sonar
except MEND tiers and poison (P2-4).

### P2-3 — Hunter aura reserve vs cast-bar height option: jump at default, overlap at tall heights

Hunter cast height is user-configurable 8–28 (`dashboard.lua:2839`),
read live (`hunter_ui.lua:1132`). Cast-face geometry
(`hunter_ui.lua:1064-79`): bottom = `CAST_BAR_GAP(2) + strip(8) +
CAST_STACK_GAP(2)` = ranged-top +12 (`hunter_ui.lua:1067`,
`AUTO_STRIP_HEIGHT = 8` at `hunter_ui.lua:61`); top = +12 + h.
Aura anchor (`aura_icons.lua:1730-39`): when a hunter widget is
visible, debuff bottom = widget top + `BAR_GAP + HUNTER_GAP`
(+12); when none is visible, idle reserve `HUNTER_RANGED_GAP = 37`
(`aura_icons.lua:164`; row point applied at `:1451`).

Consequences, computed from those constants:

- **Default h=15:** cast top = +27; cast-visible aura bottom = +39;
  idle reserve = +37 → a 2px jump when a cast appears. (The
  `aura_icons.lua:160-61` comment derives 37 from a **6px** strip;
  the code strip is 8px — comment/code drift worth fixing with the
  formula.)
- **h=28:** cast top = +40. Idle aura bottom +37, and the debuff
  duration bar hangs 5px below the icons (gap 2 + height 3,
  `aura_icons.lua:1287-89`) → bar bottom +32 overlaps the cast
  bar's top 8px until the next 0.15s maintenance pass re-anchors
  (`aura_icons.lua:1632` cadence note), when the row jumps to +52.
- The window/strip face (height 8 at bottom +2, top +10) has its
  own no-jump position (+22) — measure all three regimes in-client
  before locking a constant (§7).

Note wave-1's +2px does **not** cause this: `TEXT_CLEARANCE` moves
the buff row (`aura_icons.lua:1764`), not the debuff bottom.
Plan §3's "re-measure after aura +2px" is therefore confirmed-safe
on that axis; the live risk is the height option + strip drift.

**Smallest fix (S):** compute the idle reserve from the same db
key: `reserve = 24 + hunter_cast_bar_height` (2 gap + 8 strip +
2 stack + h + 12 BAR/HUNTER gap), matching the cast-visible
anchor exactly. Aura module is Forever-gated (`aura_icons.lua:85`)
→ zero classic impact. **Test:** `tests/aura_icons_state.lua`
anchor offsets at heights 8/15/28 (existing pins at
`tests/aura_icons_state.lua:1496-1501` extend naturally).

### P2-4 — Rogue poison: expiry seam exists, cue ships hidden, and when on it double-speaks

Refutes plan §3/§6 "expiry/charges need `timeLeft` seam": the seam
**landed** — compat `GetWeaponEnchantDetails` returns
`present`/`timeLeftMs`/`charges` (`compat.lua:2592-2607`, legacy
path `:2662-70`), secret-guarded. What remains:

- (a) The whole cue defaults **off** (`config_presets.lua:1467`);
  the gate owns both faces (`classes/rogue.lua:2186`, `:2301-06`
  — with the cue off it publishes missing=false/nil, so the alert
  can never alarm either). Shipped-default rogue gets no missing
  **or** expiring warning.
- (b) With the cue on, definite-missing poison speaks **twice
  simultaneously**: vf text under the bar (`classes/rogue.lua:2049-54`
  creation, shown at `:2319-33`) **and** alert-group persistent
  "NO POISON: MH + OH" (`classes/rogue.lua:2356-72`) — same fact,
  two faces, unlike hunter MEND's tiered escalation.
- (c) Present-but-expiring poison never reaches the alert group:
  the producer carries only the definite-missing flags
  (`classes/rogue.lua:2357-58`), though `timeLeftMs` is available.
  Whether the vf text currently renders expiry suffixes should be
  re-verified against `poison_reminder_text`
  (`classes/rogue.lua:2132`) before building on it.

**Smallest fix (S):** operator decision (plan §8.3) — recommended:
ship cue ON for Forever only; alert-group face authoritative for
missing (vf text keeps expiry suffix only); add ≤60s expiry as an
alert persistent from the existing `timeLeftMs`. Definite-present
+ readable remainder only; unknown hides.
**Test:** `tests/rogue_state.lua` — cue-on missing = exactly one
face; expiring ≤60s publishes alert; unknown detail publishes
nothing.

### P2-5 — Druid stance icon vs energy-tick column (probe-gated geometry)

Stance icon: 20×20 (`stance_icon.lua:94`), `S.GAP = 2` (`:95`),
anchored `RIGHT` to anchor `LEFT -2`, vertically centred
(`stance_icon.lua:520`). Energy tick column: 4px wide at
`-(GAP+WIDTH)` left of vf (`classes/druid.lua:962-63`, point at
`:2088-89`), shipped ON (`config_presets.lua:488`), cat-only —
exactly when the cat stance icon paints. If vf's left edge aligns
with the anchor frame's left edge (the usual bar geometry, but
**not re-verified this audit** — vf and anchor frame are distinct
frames, cf. `classes/druid.lua:2174-79`), the icon spans
anchor-left −22..−2 and covers the tick column's −6..−2 centre
band; the tick fill growth is partially hidden behind the form
icon in the default cat layout. Rogue side verified clean: tick
spark is on-bar (`classes/rogue.lua:2218`), stance icon left of
anchor — no collision.

**Smallest fix (S, after §7 screenshot confirms alignment):**
shift the tick column left by the stance width when the stance
icon is enabled (one db read at `classes/druid.lua:2089`), or move
the stance gap. **Test:** `tests/druid_state.lua` tick offset
with stance enabled true/false.

### P2-6 — Hunter lazy-badge text overflows its 20px icon

`create_badge` sizes the frame 20px (`hunter_ui.lua:172`, `:795`)
and defaults text to 12px when no size is passed
(`utils.lua:113-15`, applied at `hunter_ui.lua:810`). The six lazy
badges (OOM/LnL/trap/MEND/FEED/ammo) call it with name+parent only
(`hunter_ui.lua:2029`, `:2106`, `:2185`, `:2332`, `:2490`, `:2622`)
→ 12px centred text. "FEED" ≈ 30px wide; **"FEED -25%"**
(format at `hunter_ui.lua:2551-53`) ≈ 55px — overflowing the icon
into its neighbour in the chain. BW badge (text above icon) and
Frenzy (1-char count) pass explicit sizes at build
(`hunter_ui.lua:892-95`, `:838`) and are fine.

**Smallest fix (S):** pass an explicit ~10px text size at the six
lazy `create_badge` calls (signature already accepts it,
`hunter_ui.lua:790`). **Test:** hunter suite records created
badge font size ≤ 10 for lazy badges.

### P2-7 — Shadow census: plan §4 claim refuted; two real misses remain

Verified compliant (OUTLINE and/or guarded shadow): power-bar
value (`power_bar.lua:1049`, `:1059-64`), combo bar text
(`bars.lua:2481`, `:2495-99`), aura duration+count
(`aura_icons.lua:1238-48`, `:1269-79`), generic cast secret text
(`cast_bar.lua:531-40`), hunter cast secret text
(`hunter_ui.lua:663-67`), alert label/value
(`alert_group.lua:651-68`), hunter RF label + badge text
(`hunter_ui.lua:709-14`, `:813-18`), stance count
(`stance_icon.lua:831-42`), druid tracker texts OUTLINE
(`classes/druid.lua:2133`, `:2145`, `:2156`, `:2168`, `:2214`),
rogue SS/swap/poison texts OUTLINE (`classes/rogue.lua:2028`,
`:2042`, `:2052`), main HUD shadow (`hud.lua:658`, `:673`).

Misses:

1. **Summon Hawk badge texts** — `SetFont(..., COUNT_FONT_SIZE,
   nil)` flags=nil, no shadow, no explicit colour
   (`aura_icons.lua:1922-32`). Every sibling aura text carries
   OUTLINE+shadow+colour. Smallest fix mirrors `style_button`.
2. **Utility/Class Tools icon texts** have no shadow fallback —
   they rely solely on the user outline flag (default "outline",
   `utility_hud.lua:63`; apply at `utility_hud.lua:903-15` with
   no shadow call; CT same shape `class_tools_hud.lua:691-94`).
   With `*_text_outline = "none"` white 13px text sits shadowless
   on icons; main HUD does not have this hole (`hud.lua:658`).
   Refutes plan §4 "only dashboard/practice lack shadow". P3
   (user-selected none); fix = guarded shadow in both
   `apply_icon_font`s, mirroring hud.lua.
3. Swing-bar left/center/right texts likewise user-outline-only
   (outline string sourced at `bars.lua:927`) — same P3 class.

### P2-8 — Energy tick / pool tint / omen halo readability

- **Druid tick fill: leave the colour.** Fill `{255,209,46}`
  (`classes/druid.lua:964`, preset `config_presets.lua:489`)
  paints on a black-0.5 column (`classes/druid.lua:965`,
  `:2083-99`) — bright yellow-green on black is high-contrast.
  Plan §3/§4's open question is answered: no change.
- **Omen halo (default-on defect):** halo colour
  `{1.0, 0.85, 0.25, 0.9}` (`classes/druid.lua:990`, creation
  `:2115-26`) ≈ tick fill `(1.0, 0.82, 0.18)` — the proc halo
  reads as the column widening by 1px, with
  `show_druid_omen_glow = true` shipped (`config_presets.lua:518`).
  Fix (S): halo → white or cyan (one constant).
- **Druid GCD marker (opt-in only, P3):** 1px white line across
  the column (`classes/druid.lua:2105-09`) — white on bright
  yellow fill is near-invisible when fill height ≥ marker
  height. Gate is `show_druid_gcd_tick == true`
  (`classes/druid.lua:2298`, no shipped preset key found) so this
  only bites opt-in users. Fix (S): marker → dark colour.
- **Rogue tick spark: verified clean.** Red `{255,38,38,0.90}`
  (`classes/rogue.lua:129`) 2px wide (`:2004`) on-bar
  (`:2218`); ships off (`config_presets.lua:1435`), so colour
  only matters opt-in. Watch item: SS band fallback
  `{255,64,48}` (`classes/rogue.lua:131`) is the same hue family
  — if tick + SS band ever paint together they merge. Both are
  opt-in (`classes/rogue.lua:2182-84`).
- **Rogue pool tint (opt-in): two issues.** (a) Threshold
  mismatch: paint prefers db `rogue_pool_band_pre/post`
  (`classes/rogue.lua:2230-37`), and the shipped preset sets
  65/85 (`config_presets.lua:1440-41`) — so on Forever the wash
  uses 85, never the guide's FOREVER danger line 75
  (`rogue_guide.lua:406-11`). Either ship nil bands on Forever
  profiles or document the preset as the operator override.
  (b) Visibility probe owed: wash is `OVERLAY -3` full-bar
  (`classes/rogue.lua:2010-15`) under the −1 spark/bands, alpha
  0.85 × pre-scale 0.55 (`classes/rogue.lua:136`) in the pre-band;
  orange `{255,128,0}` (`classes/rogue.lua:130`,
  `config_presets.lua:1439`) over the rogue swing fill needs an
  in-client legibility check (§7).

**Tests:** `tests/druid_state.lua` pin halo/marker colours ≠ tick
fill luminance; `tests/rogue_state.lua` pin pool band resolution
per family (preset-vs-guide precedence made explicit).

---

## 4. P3 findings

1. **Rogue combo bar-style text vs bar height:** text is 12px
   (`bars.lua:2481`) over a 10px-high rogue bar (height = size,
   `bars.lua:2371`; rogue passes no size/height,
   `classes/rogue.lua:1846-53`) — glyphs overhang ~1px top/bottom;
   the landed shadow keeps it readable. Druid's 13px pairing is
   correct. Fix (S): rogue `height = 12` in combo opts (width is
   size-driven, `bars.lua:2375`, so width is unchanged).
2. **Power-bar text at minimum height:** text fixed 12px
   (`power_bar.lua:1049`) vs `MIN_HEIGHT = 10`
   (`power_bar.lua:110`) — 2px overhang at the option floor, all
   classes. Fix (S): clamp text size to `height - 2` in layout or
   raise MIN to 12.
3. **Pips style has no track:** pip cells are bare textures
   (`bars.lua:2430-39`) with empty alpha 0.15
   (`bars.lua:2150`, applied `:2404`) vs segments/bar black-0.45
   tracks (`bars.lua:2448`, `:2466`) — empties vanish over bright
   world. Filled count stays readable; add track rects for parity
   (S) or accept as Blizzard-true.
4. **CT rogue Expose ladder drift:** missing 26996 (§2.1) — one-id
   sync (S) plus a shared-ladder pin (second drift instance after
   Rake; plan §4 single-source item stands).
5. **CT Faerie Fire label on Forever:** title "(Feral)"/spell
   16857 vs Forever plain FF (`class_tools_hud.lua:146`) —
   family-split title/id (S).
6. **Stance table completeness (unverified ids):** druid keys stop
   at Moonkin/Travel/Aquatic/Bear/DireBear/Cat
   (`stance_icon.lua:181-88`). Tree of Life / Flight ids are not
   verifiable offline (DB2 data, not UI source). Probe owed (§7):
   dump shapeshift aura ids per form on Forever + Anniversary;
   also confirm Forever cat-form id is still 768 — if not, the
   druid stance icon never paints on Forever (combo gate uses
   `form_index == 3`, `classes/druid.lua:1794`, independent, so
   combos are safe either way).
7. **Lone Wolf latch staleness:** verdict latches for the session
   (`classes/hunter.lua:4234-38`); a no-relog respec flips the
   truth either way (false SUMMON or missed SUMMON). Fix (S):
   invalidate the latch on a talent-update event. (Correction to
   the earlier draft of this audit: `stance_icon.lua:725`'s event
   list contains no talent event — there is no in-tree precedent
   to copy; the hunter module must register its own.)
8. **Hunter aspect icon vertical flip:** centred on the range
   helper (`hunter_ui.lua:2722-23`) vs top-aligned on the ranged
   bar (`:2725`) — a 20px icon (`hunter_ui.lua:86`, `:725`) jumps
   ~2–3px when the helper toggles. Unify on centred (S).
9. **RF label screen-edge:** label hangs LEFT of bar RIGHT+2
   (`hunter_ui.lua:715`) — overflows the right screen edge on
   right-parked bars. Bar height is 4px (`hunter_ui.lua:83`).
   P3 probe; consider inside-right placement when it would exit
   the viewport.
10. **Aura 16-cap eviction (verified):** `MAX_FRAMES = 16`
    (`aura_icons.lua:130`), applied at `:1388` — longest debuffs
    evict first; Hunter's Mark (120s, `aura_icons.lua:505`) is
    the hunter victim in a >16-debuff moment and has no second
    face. Plan §4 priority-sort candidate stands; P3 for this
    audit (Systems lane).
11. **TEXT_CLEARANCE band nominal 1px:** buff duration-bar bottom
    sits 13px above the debuff icon top (offset math
    `aura_icons.lua:1764`; bar hangs 5px below buff icons,
    `:1287-89`); debuff duration text box (12px font at
    `aura_icons.lua:1238`, anchored +2 at `:1249`) reaches 14px.
    Glyphs (cap height < line height) likely clear; boxes overlap
    1px. In-client probe (§7) before considering 19 — do not
    churn the constant blind.
12. **Generic cast-bar secret face covers its icon:** secret
    StatusBar `SetAllPoints(frame)` (`cast_bar.lua:520-21`) vs
    numeric face fill inset by icon width (`cast_bar.lua:509`) —
    on Forever secret casts (druid balance/heal) the spell icon
    square is painted over. Fix (S): inset the secret bar like
    the numeric fill. (Hunter's secret bar has the same
    `SetAllPoints` shape at `hunter_ui.lua:653`, but the hunter
    frame has no icon square to cover — druid-visible only.)
13. **Druid form label vs centre text:** form label CENTER on vf
    (`classes/druid.lua:2131`); swing centre text also centred
    (`bars.lua:955-63`) — enabling centre text (default off,
    `config_presets.lua:326`) double-prints mid-bar. Document or
    offset (P3). Note the label code comment claims it "can never
    clobber" configured texts (`classes/druid.lua:1604-06`) —
   true for left/right slots, not for centre.
14. **Hunter text sizes frozen at build:** cast font size captured
    once (`hunter_ui.lua:631`), badge/RF text sizes from build
    params (`hunter_ui.lua:838`) — changing swing text size does
    not restyle them until rebuild/reload (cast height *is* live,
    `:1132`). P3 consistency note.
15. **Badge row unbounded leftward:** aspect→BW→Frenzy→OOM→LnL→
    trap→FEED→ammo→MEND chain anchors each badge `-2` left of the
    previous (e.g. ammo at `hunter_ui.lua:2684`, feed anchor logic
    `:2677-80`) with no wrap/budget found in the spot-checked
    chain — all-on rows can run far left of a right-parked bar.
    P3 (all-on is opt-in except MEND/FEED/ammo).
16. **Rogue SS/swap captions vs aura row (opt-in):** SS/swap texts
    sit BOTTOM vf TOP +2 at 9–10px (`classes/rogue.lua:2026-28`,
    `:2040-42`) → top ≈ barTop+11; aura debuff row bottom =
    barTop+6 (`A.BAR_GAP`, `aura_icons.lua:153`, applied `:1451`) —
    overlap when caption + row coincide (all opt-in/gated,
    `classes/rogue.lua:2184-85`). P3.

---

## 5. Per-family impact matrix

| Finding | Forever | Classic Era | Anniversary (2.5.6) | Notes |
|---|---|---|---|---|
| P1-1 combo/power band | broken geometry (druid); rogue fix proposed in-tree | broken geometry (same widgets, no aura rows) | broken geometry | Pure geometry; fix is family-agnostic. |
| P1-2 duplicates §2.1/2.2 | dedupe (Forever defaults) | **no change** (family-gated) | no change | Aura faces don't exist off-Forever (`aura_icons.lua:85`); classic keeps CT/Utility faces as today. |
| P2-1 glow/unknown | glow impossible restricted (document); unknown-face fix applies | glow fix applies (readable) | glow fix applies | Paint logic family-shared. |
| P2-2 ammo NO AMMO | needs tri-state probe | same probe works (plain slot reads) | same | Badge-only; no alert-row pressure. |
| P2-3 cast-height reserve | fix | n/a (aura module inert) | n/a | `aura_icons.lua:85` gate. |
| P2-4 poison cue/expiry | recommended Forever-on | unchanged unless operator says all-family | unchanged | Default flip must be Forever-scoped. |
| P2-5 stance/tick | fix (after probe) | fix (same widgets) | fix | Constant offset swap. |
| P2-6 badge text size | fix | fix (hunter_ui all-family) | fix | Font-size constant. |
| P2-7.1 hawk badge shadow | fix | n/a (module gated) | n/a | `aura_icons.lua` Forever-only. |
| P2-7.2/3 outline-none shadow | optional polish | optional | optional | Guarded shadow is additive/cosmetic. |
| P2-8 halo/pool colours | fix | fix (tick exists on classic) | fix | One-line constants; pool band precedence is a defaults question. |
| Aura container itself | present (verified: `Blizzard_CustomAuraContainer.xml` on `origin/forever`) | absent (gated) | **absent** (no CustomAura files on `origin/classic_anniversary` — verified by ls-tree this audit) | Existing `A.available` gate (`aura_icons.lua:84-98`) is correct; keep it. |

Ground-truth spot-checks performed this audit
(`git -C /home/sam/wow-ui-source show/ls-tree/grep`):

- Forever `Blizzard_UnitFrame/Camelot/ComboFrame.lua:2` —
  `MAX_COMBO_POINTS = 5`; `:65-67` caps `self.maxComboPoints =
  math.min(..., MAX_COMBO_POINTS)`: our fixed-5 factory
  (`bars.lua:2358`) matches the Forever client contract; the 228
  buildout worry (>5 Forever CP) is refuted for display purposes.
  (Blizzard fills right-to-left on the circular layout
  `:101-09`; ours left-to-right classic convention — deliberate.)
- Anniversary `Blizzard_UnitFrame/Classic/ComboFrame.lua:54-55` —
  `ComboFrame_UpdateMax` reads `UnitPowerMax` dynamically (no
  cap in the function); shipped point count lives in the XML
  (not re-counted this audit) — fixed-5 is safe unless a future
  Anniversary build ships >5 points.
- Forever `Camelot/DruidComboPointBar.xml:7,13` — powerType
  ComboPoints with `shouldShowBarFunc` (cat-gated), consistent
  with our `form_index == 3` gate (`classes/druid.lua:1794`);
  `Camelot/RogueComboPointBar.xml:7` same powerType.
- Forever `Blizzard_CustomAuraButton.lua` exists (the template
  family `aura_icons.lua` binds duration text to) — verified
  present via ls-tree; absent on Anniversary (above).

---

## 6. Plan §3/§4 verification addendum (Rogue/Druid/Hunter items)

1. **Refuted:** plan §3 Rogue "Expiry/charges need `timeLeft`
   seam" — seam exists (P2-4). Remaining work is defaults/faces.
2. **Refuted:** plan §4 "only dashboard/practice lack shadow" —
   hawk badge miss + utility/CT outline-none hole (P2-7).
3. **Confirmed & sharpened:** plan §3 Druid "combo row at −18
   under anchor; stance icon left edge −2 — stack rhythm pass" —
   the rhythm problem is P1-1 (band collision, druid live) +
   P2-5 (stance/tick). Rogue shares P1-1; its fix exists in-tree
   as an uncommitted proposal with residuals (§1.2).
4. **Confirmed:** plan §3 Hunter "Summon Hawk triple face… verify
   countdowns agree" — Utility + aura badge read the **same**
   `get_active_hawks` (cannot disagree beyond one tick). Trap
   badge is the actual two-clock risk (§2.3).
5. **Corrected:** plan §3 Hunter "37px stack re-measure after
   aura +2px" — +2px does not touch the debuff-bottom band
   (`aura_icons.lua:1764` only lifts buff rows). The live risks
   are the cast-height option and the 6px-vs-8px strip drift in
   the 37px derivation (P2-3).
6. **Confirmed:** plan §6 "missing imbues/poisons (alert group,
   definite-absent)" shipped — rogue producer is tri-state-correct
   (`classes/rogue.lua:2294-2334`); gaps are defaults/faces/expiry
   alert (P2-4), not the absent-detection.
7. **New vs plan:** P2-1 (glow dead in default style), P2-2
   (ammo zero-face), P2-6 (badge text overflow), P2-8 (omen halo
   hue; pool-band preset-vs-guide precedence), P2-3 strip-drift
   correction.
8. **Plan §4 combo-on-power-bar candidate:** stacking below the
   power bar (P1-1R pattern) is the conservative read; embedding
   inside the power bar should only ship if the standalone row is
   removed for that class (dedupe decides).

---

## 7. In-client probes owed (definite-absent / geometry; offline-undecidable)

1. **P1-1 draw order + fix check:** druid cat + rogue (OH bar
   off), power+combo on — screenshot the stack (combo occluded vs
   overpainting?); re-shoot after any re-anchor at power heights
   10/15/30, and with narrow bars for the centred bottom-text
   collision (§1.1).
2. **P2-5 alignment premise:** screenshot cat form — does vf left
   edge coincide with the anchor left edge (stance icon over tick
   column)?
3. **TEXT_CLEARANCE=18:** debuff duration text + buff duration
   bar both painting (P3-11); caster/melee bar widths at extremes.
4. **Hunter aura jump:** idle → window strip → cast at heights
   15/28 — measure debuff-row bottom in each regime (P2-3).
5. **Glow:** classic pips at 5 (known-good), classic segments at
   5 (expect no glow today), Forever segments at 5 (expect no
   glow — document).
6. **Ammo tri-state + FEED semantics:** equipped-stack-to-zero vs
   empty-slot vs secret-slot reads on Forever (validates P2-2
   probe design); FEED at happiness 1/2/3 on Forever
   (`compat.lua:2675-83` comment evidence is branch-based).
7. **Stance ids:** `/run` dump of shapeshift aura ids per form on
   Forever + Anniversary; confirm cat=768-class ids and any
   Tree/Flight ids before extending `stance_icon.lua:181-88`.
8. **SUMMON fail-closed window:** login with no pet — time from
   PLAYER_ENTERING_WORLD to SUMMON PET alert (Lone Wolf probe
   latency, `classes/hunter.lua:4234-71` 5s retry).
9. **Hawk badge + pool wash:** Summon Hawk ×2 badge legibility
   over busy backgrounds (P2-7.1); pool wash visibility at
   OVERLAY −3 with pre-band alpha (P2-8).

---

## 8. Test additions summary (mapped to suites)

| Finding | Suite | Pin |
|---|---|---|
| P1-1 | `tests/combo_points_state.lua` | combo re-points below pb.frame on enable-toggle after creation; no band overlap at pb heights 10/15/large; power-off fallback −18. (Rogue in-tree fix currently has **no** such pin.) |
| P1-2 | new `tests/duplicate_faces_state.lua` (+ aura/utility suites) | per-spell default-on face census on FOREVER; classic buckets unchanged. |
| P2-1 | `tests/combo_points_state.lua` | readable segments 5→glow; restricted raw→never glow/never throw; unknown segments ≠ empty paint. |
| P2-2 | `tests/hunter_state.lua` | ammo tri-state incl. definite-empty face + secret hidden. |
| P2-3 | `tests/aura_icons_state.lua` | HUNTER_RANGED_GAP formula at cast heights 8/15/28. |
| P2-4 | `tests/rogue_state.lua` | cue-on missing = one face; ≤60s expiry alert; unknown silent; pool-band precedence per family. |
| P2-5 | `tests/druid_state.lua` | tick column offset shifts with stance enabled. |
| P2-6 | hunter suite | lazy badge font size ≤10 recorded. |
| P2-7 | `tests/aura_icons_state.lua`, utility/CT suites | hawk badge texts OUTLINE/shadow+colour; apply_icon_font sets guarded shadow. |
| P2-8 | `tests/druid_state.lua` | halo/marker colours differ from tick fill luminance. |

All pins are stub-observable (SetPoint/SetFont/SetValue/colour
calls) following the existing suites' recording-stub style; none
needs a client except the §7 probes.

---

*Method: targeted reads/greps of the current working tree with
file:line citations throughout; Forever/Anniversary ground truth
via `git -C /home/sam/wow-ui-source show/ls-tree/grep`
(`origin/forever` e52e9b10a 1.60.1, `origin/classic_anniversary`
2e3408291 2.5.6). WoW MCP not connected in this session (see
header) — `wow_lua_lint` re-run still owed. The uncommitted rogue
re-anchor edit found in-tree is documented as proposed fix P1-1R
(§1.2) for parent adjudication; this audit made no product-code
changes.*
