# v2.2.8 bars polish build — spark 4 px, power height 15 px, bar entry fades (2026-12-13)

BUILD lane (sole writer for its files; parallel trap/totem lane owns
`class_tools_hud.lua`, untouched). Operator asks: "can we set the default spark
width to 4px, power bar height should be 15px" + "could we also possibly use
that [entry animation] for our bars too so they seem smoother and dont jump in".
Orchestrator is validation owner (diff + focused re-runs done here; full
harness + checkpoint commit stay with the orchestrator).

Files touched: `config_presets.lua`, `config.lua`, `option_tables.lua`
(set_opts seam lines only), `bars.lua`, `main.lua` (show_bar edge lines only),
`tests/appearance_defaults_state.lua`, `tests/bars_state.lua`,
`tests/power_bar_state.lua`. No `.toc`, no `Libs/`, no `tests/run.sh`, no git
operations. `power_bar.lua` deliberately NOT touched (not in owned scope).

## 1. Shipped defaults census

Every `spark_width` / `power_bar_height` assignment site in the tree (grep,
product files):

| Site | Before | After | Note |
|---|---|---|---|
| `config_presets.lua` `ST.bar_defaults.spark_width` | 2 | **4** | the single shipped spark default; every class inherits it via `['**'] = ST.bar_defaults` (10/10 class blocks, pinned §5e) |
| `config_presets.lua` `ST.class_defaults.power_bar_height` | 14 | **15** | the single shipped power-height default; no per-class block overrides it (pinned §5e) |
| `bars.lua` spark consumer fallback `db.spark_width or 2` | 2 | **4** | corrupt-row guard only (AceDB fills 4); clamp `if spark_w < 2 then spark_w = 2` unchanged — allows 4 |
| `power_bar.lua` `pb.DEFAULT_HEIGHT` | 14 | 14 (unchanged) | **residual**: module not in owned scope. Fires only on nil/corrupt class row (`height_for` nil path, fill-dimension fallbacks); a real profile reads the AceDB-filled 15, and the 10–30 clamp accepts 15 (pinned in power_bar_state) |
| `dashboard.lua` getters `or 14` / `or 2`, preview `math.max(2, …)` | — | — | off-limits file; fallbacks inert on real profiles (AceDB-filled values) |
| `option_tables.lua` power getter `or 14` | — | — | seam-lines-only ownership; inert for the same reason |

Unrelated same-name keys deliberately untouched: shaman `weave_spark_width = 3`
(`config_presets.lua:1644`), warrior `desync_spark_width = 2`
(`classes/warrior.lua`). Theme presets set `spark_color`/`show_spark` only,
never `spark_width`.

Consumer clamps verified: bars spark clamp is a floor of 2 (4 passes);
power-bar clamp is 10–30 (15 passes). No clamp change was needed or made.

## 2. Exact-match migration (`ST.migrate_bars_polish_228`, config.lua)

**Seam decision:** the established seam for every config.lua migration pass is
`ST:set_opts` in `option_tables.lua`, which pcalls each pass before any widget
reads a value (appearance, class-colour, alpha1, hunter-autoshot ×2, sizing).
This lane owned option_tables for the seam lines, so the new pass follows that
pattern directly — a pcall line after the sizing call plus one `---@field`
annotation — instead of chaining inside `migrate_sizing_defaults_226` (the
forever-debuff lane chained only because it could not edit option_tables).
Function body lives in `config.lua` beside the other passes.

**Storage (traced, not assumed):**
- `spark_width`: per-hand, `profile[CLASS][hand].spark_width`
  (bar_defaults leaf expanded by AceDB per hand).
- `power_bar_height`: class-level, `profile[CLASS].power_bar_height`
  (class_defaults leaf; read via `ST:get_class_table().power_bar_height`).

**Semantics:** marker-keyed (`bars_polish_228`, plain-`true` rawget/rawset,
house pattern), idempotent second run = 0. Flips ONLY exact matches to the old
shipped values: `spark_width == 2 → 4` per hand, `power_bar_height == 14 → 15`
per class row, all ten class tokens, `rawget` walks throughout (AceDB `**`
trap). Deliberate picks preserved (pinned: spark 3 and 5 stay, power 16.5
stays, string `"2"` never matches, already-4/15 untouched). Absent keys stay
absent (AceDB fills the new shipped defaults).

**Interaction with the 2.2.6 sizing pass** (which flipped the then-shipped
spark 4 → 2): a profile that already ran sizing carries spark 2 and takes the
new 4 here; a never-migrated profile carrying the pre-2.2.6 shipped 4 nets
4 → 2 → 4 in one login, because this pass runs after sizing in `set_opts`.

**Residual (accepted, house shape):** a deliberate spark-2 / power-14 pick is
byte-identical to an untouched old default (no per-key touched-tracking
exists), so it takes the new default once and can be re-picked in options.

## 3. Bar entry fades

**Mechanism:** `ST:bar_entry_fade(hand)` in `bars.lua` — alpha-only LibAnimate
`fadeIn`, 0.25 s, on the hand's **visuals frame**, through **`ST:animate_frame`
only** (door: pcall + Stop-restore + `animate_ui` reduced-motion gate). No
translate/scale (visuals frames re-anchor constantly in configure passes and
the hunter stack; alpha-only is the guardrail-safe class,
`bench/libanimate_audit_2026-12-11.md` guardrails 1–4, Study A §A3). Out-of-
range dimming writes the parent bar_frame's alpha (`main.lua
handle_oor_hand`), never the visuals frame's, so fade and dim cannot fight.
Driver cost is the door's idle-zero-cost LibAnimate driver (guardrail 4).

**Trigger (why main.lua lines were needed):** every bar show funnels through
`ST:show_bar` → `show_hand_frames(bar_frame, …)` in `main.lua`; bars.lua has no
clean observation point for that edge (the per-tick OnUpdate does not run
while hidden, and visuals `IsShown` follows the parent without a script hook
we own). Minimal hook added in `ST:show_bar` only: capture
`bar_was_hidden = not bar_frame:IsShown()` before the branches (type-guarded
so test doubles without `IsShown` read as "was shown" and never throw), and
after the branches, if the edge landed shown, `pcall(self.bar_entry_fade, …)`.
Edge-triggered only: the 0.05 s visibility poll re-enters `show_bar` while
continuously shown and cannot re-fire it; branches that hide end with
`IsShown() == false` and never fade. A re-show during an in-flight fade
restarts cleanly via the door/LibAnimate stop-existing semantics (Study A
§A3/C1) — offline-proven as a second edge firing; the visual restart itself is
in-client owed (below).

**Edges inventory:**

| Show path | Covered | Why |
|---|---|---|
| Combat-enter / target / range reveals via `handle_bar_visibility → show_bar` | yes | funnels through `show_hand_frames` |
| Druid form reveal, warrior spec reveals (show_bar branches) | yes | same funnel; hide branches correctly skip |
| Activity-gate (offhand/ranged in-use) reveals | yes | same funnel |
| Hunter melee-stack / range-veto reveals | yes | same funnel (`class_prepare_bar_show` runs before, unchanged) |
| `configure_bar_size_and_positions` shows anchor/hiding frames | no (by design) | bar_frame/visuals visibility is governed by show_bar/hide_bar; configure only re-anchors |
| Power bar (`power_bar.lua`) | **no — residual** | module outside owned scope (brief default: exclude); one-line `ST:bar_entry_fade`-style door call from power_bar's show path is the follow-up if wanted |
| GCD underlay / spark / flash sub-elements | no (by design) | children of the visuals frame; fading the frame fades them with it |

**Suppression:** design mode (guarded `st.designmode.is_active()` probe,
house shape) returns false before any door call; `animate_ui == false` is
suppressed inside the real door. Unbuilt hand / missing door → false, no throw.

## 4. Pins + mutation evidence

New/updated pins (all in owned suites):

- `tests/appearance_defaults_state.lua` §5e: shipped defaults (spark 4,
  power 15, `**` inheritance ×10, no per-class overrides), exact-match matrix
  (old-default flips; deliberate 3 / 5 / 16.5 / `"2"` preserved; idempotent;
  post-flag deliberate 2 stays; nil/corrupt safety).
- `tests/bars_state.lua`: spark pin updated 2 → 4 at the existing shipped-
  default assertion + nil-fallback leg; new A5 block — show edge calls the
  door once with `fadeIn`/0.25 on the visuals frame, steady shows never
  re-fade, second edge fades again, design mode suppresses, unbuilt hand is
  a no-throw false, and the **real door** end-to-end (fixture registers a
  counting LibAnimate surface): `animate_ui` on reaches LibAnimate once,
  `animate_ui=false` never reaches it. (Door gate itself source-pinned in
  `tests/dashboard_state.lua`.)
- `tests/power_bar_state.lua`: `height_for({power_bar_height = 15}) == 15`.
  The existing `height_for(nil) == 14` pin stays — it pins the unchanged
  module fallback in the off-limits `power_bar.lua` (residual above).

Focused runs (in-tree, lua5.1): appearance **416/0**, bars **1372/0**,
power_bar **441/0**; luacheck on all touched files **0/0** (one shadow
warning in the new fixture stub fixed by renaming the parameter, re-proven).

Mutation proofs on an isolated `/tmp/opencode/mut_bars_polish` copy
(whole-tree copy, mutated file restored between runs; copy deleted after):

| # | Mutation | Suite | Result |
|---|---|---|---|
| M1 | `spark_width = 4 → 2` in presets (default reverted) | appearance + bars | FAIL "spark_width ships 4 px (got 2)", FAIL "width from spark_width (shipped default 4)"; exit 1 both |
| M2 | migration match `== 2` widened to `~= nil` (any value flips) | appearance | FAIL ×4 incl. "a deliberate spark 3 stays 3 (got 4)"; exit 1 |
| M3 | fade hook removed (`bar_entry_fade` returns false) | bars | FAIL ×13 (all A5 legs); exit 1 |

Restored copy re-ran green (bars 1372/0, appearance 416/0) before deletion.

## 5. Residuals / owed

1. **In-client (not offline-provable):** the fade actually rendering smoothly
   on combat-enter reveals per family; re-show-during-fade restart look;
   Forever secret-value regime (alpha on our own visuals frame should be
   unaffected — visuals alpha is never secret-fed — but unproven in-client).
2. **Power-bar entry fade excluded** (module outside owned scope): follow-up
   is a one-line door call from power_bar's show edge if the operator wants
   the power bar to fade with the swing bars.
3. **`power_bar.lua` `DEFAULT_HEIGHT = 14`** module fallback (off-limits
   file): inert on real profiles; aligns on a future touch of that file.
4. Dashboard/options `or 14` / `or 2` getter fallbacks (off-limits /
   seam-only files): inert for the same AceDB-fill reason.
5. Deliberate-2 / deliberate-14 picks flip once (byte-identical to old
   defaults; no touched-tracking exists) — documented house residual.

## FOLLOW-UP (same lane, orchestrator steer): power_bar.lua fallback aligned

Residual 3 above is now closed. Census of `power_bar.lua` for stale 14 px
height fallbacks (grep `DEFAULT_HEIGHT|14`): the ONLY literal fallback was
`pb.DEFAULT_HEIGHT = 14` (line 101); every consumer already derives from it
(`height_for` nil path, `fill_dimensions` fallback, creation `SetSize`,
layout fill size — lines 222/239/882/893 pre-edit numbering). The only other
14s were comments (one since updated, one historical operator quote left).

Change (power_bar.lua only):
- `pb.DEFAULT_HEIGHT = 14 → 15`, with a comment naming the shipped preset
  default as its source; the two header/clamp comments that stated "14 px"
  updated to match. Clamp 10–30 unchanged; `height_for` nil reads now return
  the shipped 15 on every path.

Pin (tests/power_bar_state.lua only): the shipped default is DERIVED from the
real `config_presets.lua` loaded in a scratch sandbox (`shipped_power_height`,
no second literal in the suite for the fallback), and asserted equal to
`pb.DEFAULT_HEIGHT`, `height_for(nil)`, the fill-dimensions fallback, the
created bar height and the nil-option layout height (track = shipped − 2).
Four pre-existing pins that hardcoded 14/12 were re-pointed at the derived
value. Fixture mock-frame heights of 14 (anchor/bar stubs) are geometry
fixtures, not fallback expectations, and stay.

Evidence: in-tree `power_bar_state` **PASS 444/0**, `appearance_defaults_state`
416/0, luacheck power_bar.lua + suite 0/0. Mutation on an isolated
`/tmp/opencode/mut_pb` copy (copy deleted after): pristine copy PASS exit 0;
`DEFAULT_HEIGHT 15 → 14` ⇒ 7 FAILs exit 1, led by "power fallback:
DEFAULT_HEIGHT equals the shipped preset default (got 14, want 15)".
