# SwedgeTimer v2.2.8 — power-bar spell-cost segment BUILD (2026-12-13)

BUILD lane `castcost-build` (desks/journal.md lane row, session
ses_d8e489d60ffeMcV2OoHx2rrOmd). Spec: `bench/audit228_castcost_2026-12-13.md`
(§5-§7 ranked plan; every cite re-verified in-tree before building).
Operator ask, corrected: "its not a number. it show show the amount in the
power bar progress." — a segment in the fill, no numeric readout anywhere.

**Phases landed: i (casting segment) + ii-a (queued HS/Cleave + Maul
previews). Phase ii-b (next-action guide preview) NOT built — deferred per
brief. No numeric cost text exists in this change.**

## Files (write scope honoured)

- `power_bar.lua` — overlay, selection, latch/backstop/preview resolution,
  tint, toggle. Self-registered cast events on the existing events frame
  (stance-icon pattern); `main.lua` untouched, `compat.lua` untouched (the
  `:838` seam and `:817` wrapper reused as-is), no TOC change (existing file).
- `classes/warrior.lua` — queued-preview latch only (see ii-a).
- `classes/druid.lua` — queued-preview latch only (see ii-a).
- `tests/power_bar_state.lua` — §13 pins + sandbox extensions.
- `tests/warrior_state.lua`, `tests/druid_state.lua` — producer latch pins
  (4 checks each; suites were green before, pins added so removing the
  producer fails loudly — see mutation table).

## Phase i — casting segment

Render path (one shared path for cast + preview, `paint_costseg`
power_bar.lua:495, called at the end of `paint` :625):

1. `pb.resolve` attaches `state.cost_query` (+ `cost_query_source`) via
   `resolve_cost_query` (:636): event latch → `api.UnitCastingSpell` poll
   backstop → shared preview latch. Attached on both the restricted and the
   readable return (:723, :739).
2. `paint_costseg` reads `api.GetSpellPowerCost(query)` (compat :838 seam,
   pcall'd), selects the entry with `pb.select_cost_entry` (:296), tints via
   `api.IsSpellUsable` (:817 wrapper), then feeds the overlay RAW:
   flat `SetMinMaxValues(0, state.max_value)` + `SetValue(cost, "Immediate")`;
   percent `SetMinMaxValues(0, 100)` + `SetValue(costPercent, "Immediate")`.
   Repeated every paint (no latch-compare — values may be opaque), exactly
   the restricted-fill discipline at :366-380 (pre-change numbering).

Geometry (PRD fidelity, study §5.2 verified against the brief's cites):
`frame.costseg` (power_bar.lua:912) is a reverse-fill StatusBar sibling of
`frame.fill`, `SetReverseFill(true)` (:920, guarded), anchored
`TOPRIGHT`/`BOTTOMRIGHT` to the **fill texture's** `TOPRIGHT`/`BOTTOMRIGHT`
at zero offsets (via `frame.fill:GetStatusBarTexture()`), width = track
width from `pb.fill_dimensions`, resized in the same layout pass as the fill.
The widget therefore paints the rightmost `cost/max` share ending at the end
of the current fill — the interval `[current − cost, current]` — with zero
Lua arithmetic on any value. Container `SetClipsChildren(true)` (:958)
clips an unaffordable preview at the track edge. The segment texture is
raised one draw sublevel above the fill texture (StatusBarOverlaySegment
pattern, guarded). Differences from Blizzard's PRD, deliberate and per
study §5.2: PRD subtracts/sizes in Lua (`:692`, `:706`) — protected code we
must not copy under secrecy; we pin a fixed track width and let the widget
choose the fraction via MinMax/Value. Fallback geometry R2 (track-right
anchor, NO fill texture) is wired only for the no-texture branch at init;
the primary texture anchor is what ships, subject to probe P-geo below.

Trigger (study §6.1, no main.lua edit): the power bar's own events frame
registers the seven `UNIT_SPELLCAST_*` events through the existing
`C_EventUtils.IsEventValid` gate (`CAST_EVENTS` :815). Payload is
`(event, unit, castGUID, spellID)` (main.lua:3011 signature, verified).
Player START/CHANNEL_START latches `pb.cast_query = spell_id` only when it
is a number and `not is_secret_value(spell_id)` (:847); STOP / SUCCEEDED /
FAILED / INTERRUPTED / CHANNEL_STOP clear it (:857). The
`api.UnitCastingSpell("player")` backstop (compat :1563, folds
cast-then-channel, secret payload → nil) self-heals a missed event within
one 0.25 s tick; the event latch wins when present.

Selection (study §5.3, `pb.select_cost_entry` :296): first entry whose
`type == state.power_type` (primary type from `UnitPowerType`, plain per
study §2) and whose aura precondition holds; full `cost`, not `minCost`
(mixed combo entry excluded by the type match — Rip case pinned). Percent
mode only on provably-plain `cost == 0` with plain `costPercent > 0`; a
secret cost forces flat mode (no percent comparison attempted). Mixed
flat+percent paints flat only; channel-only (`costPerSec`) paints flat 0
(nothing) in v1 — both per study §5.3/§7 residuals.

Tint (study §5.4): ONLY the `api.IsSpellUsable` `insufficientPower` bool —
`true` → `pb.COSTSEG_WARN_COLOR` (dark red); otherwise (incl. the
wrapper's `(nil, nil)` unknown degrade) → ghost tint (power colour
lightened halfway to white, cached per type, `pb.costseg_color_for` :263).
Current power is never read in the segment path, so no `current >= cost`
comparison exists anywhere. While casting the tint is normally inert
(cost already committed); it does its work on previews.

## Phase ii-a — queued previews

Producers (read-only state exposure; zero engine behaviour change — the
existing `update_rage_state` calls and colour logic are untouched):

- Warrior (`classes/warrior.lua:1220,1226,1230`): `ST.WARRIOR.on_rage_update`
  publishes `st.power_bar_preview = { query = spell_query(<resolved rank>),
  class = "WARRIOR" }` for queued HS/Cleave, and clears it (`= nil`) on
  every tick where nothing is queued — set-or-cleared unconditionally, so
  the latch cannot go stale from this producer.
- Druid (`classes/druid.lua:606,610`): same shape for queued Maul, query via
  the existing `spell_query(maul_current_id, MAUL_NAME)` (name on TBC,
  id on Era). Only set when the rank resolves (fail-closed, matching the
  existing cost gather at :2877).

Consumption (`resolve_cost_query` :652): cast latch → backstop → preview; a
preview stamped for a different class than `ST.player_class` is ignored (a
stale latch from an inactive class can never paint); the query must be a
number|string and not secret. Same render path as phase i. Raptor Strike
(hunter) deliberately NOT wired — deferred with ii-b, no gather exists
(study §6.2/§7) — noted here as the brief requires.

## Toggle semantics (decision, stated)

`power_bar_costseg_enabled` on the class DB, read by
`pb.costseg_enabled_for` (:255): **only `== true` shows; nil ships OFF.**
Rationale, following the study over the generic nil-safe-on pattern:
study §7 phase i recommends opt-in for v1 and §8 makes probe P-geo the gate
for default-on ("gates phase i default-on"); the house rule
(AGENTS.md workshop mechanics: "`== false` hides, nil = off") agrees.
Shipping default-on with geometry unproven under restriction — and no
preset key/options widget in this lane to turn it off from the UI — would
put a possibly-wrong-edge paint in front of every user. The segment hangs
off the existing master enable (`pb.enabled_for`): when the bar is off or
hidden the segment is hidden with it; when the segment toggle is off the
BASE BAR IS UNAFFECTED (pinned).

**Filed follow-up (presets pass, `config_presets.lua` was off-limits this
lane):** add the `power_bar_costseg_enabled` preset key (class defaults,
documented default) + options widget, and flip the shipped default only
after P-geo passes in-client (see probes). Until then the key is settable
only via saved variables and the segment stays dark — by design.

## Secrecy decisions, per value (study §2, as built)

| Value | Guard in code | Outcome |
|---|---|---|
| `info.type` | `is_secret_value` before `== power_type` (:296ff) | secret → entry skipped, never compared |
| `requiredAuraID` / `hasRequiredAura` | both `is_secret_value`-checked before the `~= nil` / `== false` tests | secret either → entry skipped |
| `info.cost` | returned RAW (identity); only touched by `is_secret_value`, `type()`, and — after those guards — the plain-zero percent test | secret → flat pass-through to `SetValue`; never compared/divided/formatted |
| `info.costPercent` | percent test only after `not secret` + `type == "number"` | secret → flat mode |
| `state.max_value` | handed raw to `SetMinMaxValues(0, max)`; never read in Lua | secret max safe (widget computes) |
| current power | never read in the segment path at all | position from widget anchoring; affordability from the `IsSpellUsable` bool |
| cast `spell_id` (event + backstop) | `type == "number" and not is_secret_value` before latching / using | secret → phase i inert, previews still carry the feature (P-cast) |
| preview query | number/string + `not is_secret_value`, class-stamp checked | secret/stale → no segment |

All guards fail closed to "segment hidden", never to a guess and never to a
throw: `pb.poll`'s existing isolation is the backstop, and the
secret-sentinel pins below prove the throw-freedom offline. Arithmetic in
`pb.costseg_color_for` touches only the module's own plain colour constants.

## Probes designed-for (NOT run — in-client, operator)

- **P-geo** (gates default-on): reverse-fill texture-anchored segment paints
  `[current−cost, current]` under Forever restriction. If it paints at the
  wrong edge / nothing / taints → swap to fallback R2 (anchor to the fill
  FRAME's right edge — the init code already has that branch for the
  no-texture case; one-line anchor-target change). Also eyeball the
  unaffordable-preview clip at the container edge.
- **P-cast**: player cast spellID readability on Forever
  (`C_Secrets.ShouldUnitSpellCastBeSecret("player")` + cast a spell). If
  secret → phase i inert on Forever by construction (latch stays nil,
  backstop degrades to nil via compat), classic unaffected, ii-a previews
  carry Forever today.
- **P-costfields / P-disc / P-pct** (study §8): unchanged, still open; the
  design degrades per-spell (hidden entry) on any bad answer.

## Tests (focused only, per brief — no full run.sh)

New pins in `tests/power_bar_state.lua` §13 (sandbox extended: append-style
`SetPoint`, `SetReverseFill`/`SetClipsChildren`/`GetStatusBarTexture`/
`GetDrawLayer`/`SetDrawLayer` recording, `SetValue` interpolation capture):
geometry (texture-edge anchors at both points, reverse fill, clips, draw
sublevel, resize-follows-track), event registration (all seven), pure
selection (Rip-shaped two-entry table both orders, full-vs-min cost, aura
gate incl. secret fields, percent/flat/mixed/channel modes, garbage
shapes), paint (toggle nil/false/true with base-bar isolation, raw flat +
percent feeds, RAW secret cost identity, RAW restricted max identity,
tint via wrapper bool only incl. `(nil,nil)` degrade, hidden-bar hides
segment), cast lifecycle (START/STOP/FAILED/INTERRUPTED/SUCCEEDED/
CHANNEL_START/CHANNEL_STOP, other-unit ignored, secret id fail-closed),
backstop (poll resolves, secret poll hides, latch wins), previews (HS,
Maul-by-name, class-stamp mismatch, secret query, cast-wins, clear-hides).
Producer pins: warrior_state/druid_state `on_rage_update` latch set/clear.

Results (final tree): `power_bar_state` **440 checks PASS** (was 256),
`warrior_state` **2219 PASS**, `druid_state` **1832 PASS**,
`secret_guard_state` **529 PASS** (compat seam identity untouched),
luacheck on all six touched files **0 warnings / 0 errors** (the four
initial unused-variable warnings were wired — receipt fields
`costseg_usable`/`cast_name`, layer-string pins — never `_`-silenced).

Mutation proofs (on `/tmp/opencode/castcost_tree` copies of the tree's Lua
files; baseline green on the copy first; each mutation → suite FAIL +
non-zero exit):

| Mut | Change | Killed by |
|---|---|---|
| M1 | flat `SetValue(selected.cost / max * max)` (Lua arithmetic on cost) | 3 FAILs: secret sentinel `__div` raises → "a secret cost never throws" + identity pin |
| M2 | type-match removed from `select_cost_entry` | 3 FAILs: reversed Rip pin picks combo 5≠30, no-match pin, paint mismatch pin |
| M3 | TOPRIGHT anchored to bar frame instead of fill texture | 1 FAIL: geometry pin (relative ≠ fill texture) |
| M4 | warrior HS latch assignment removed | 3 FAILs in warrior_state (publish/query/class) |
| M5 | druid Maul latch assignment removed | 3 FAILs in druid_state (publish/query/class) |

## Residuals / filed follow-ups

1. **Phase ii-b deferred** (next-action guide preview via
   `nextaction_ui.lua` slots): not built, per brief. The shared render path
   and `st.power_bar_preview` latch are ready for it; its precondition pins
   (every Forever evaluator action resolves to a slot with `spell_id`,
   study §7) belong to that lane.
2. **Presets key + options widget** for `power_bar_costseg_enabled`:
   presets pass (off-limits here). Ship default flips only after P-geo.
3. **P-geo / P-cast / P-costfields / P-disc / P-pct**: in-client probes
   above; P-geo gates default-on, P-cast decides whether phase i lives on
   Forever or previews carry it.
4. **Raptor Strike queued preview** (hunter): deferred with ii-b (no live
   gather today, study §6.2).
5. **Channel drain + mixed flat+percent**: v1 paints flat-only / flat-0
   (study §7 phase iii, operator say-so only).
6. `run.sh` line for any new suite: none needed — pins extend the existing
   `power_bar_state` step (orchestrator owns run.sh; unchanged).
7. Diag surface: segment state rides `pb.last_state`
   (`cost_query`, `cost_query_source`, `costseg_mode`, `costseg_usable`,
   `costseg_insufficient`, `cast_name`); no diag.lua change in this lane.
