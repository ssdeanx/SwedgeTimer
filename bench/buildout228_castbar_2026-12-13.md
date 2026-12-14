# SwedgeTimer v2.2.8 — generic cast bar BUILDOUT (2026-12-13)

BUILD lane (`castbar-build`). Spec: `bench/audit228_castbar_classes_2026-12-13.md`
(ranked P1 generic `cast_bar.lua` on the power-bar pattern; shaman + druid-balance
NEEDS-IT, paladin NICE opt-in, warrior already covered, rogue no casts, hunter
has its own). Operator order: "check if any of the other classes could use a
cast bar similar to hunters". Orchestrator owns validation (diff + focused
re-runs + full harness + commit); this lane ran focused suites only, no git ops.

## What landed (11 files, sole writer)

| File | Change |
|---|---|
| `cast_bar.lua` (NEW, 917 lines) | Generic widget: own never-hidden driver, UIParent movable frame, numeric + secret faces, Auto-Shot exclusion, hunter/warrior/rogue inert. Header carries the full design/secrecy contract. |
| `SwedgeTimer.toc` | One line: `cast_bar.lua` after `power_bar.lua` (study §4), after `compat.lua`, before `main.lua` init consumption at runtime. |
| `main.lua` | ONLY the guarded `st.cast_bar.init(self)` call beside the alert-group init in post_init. |
| `classes/shaman.lua` / `classes/druid.lua` | ONLY the guarded cast-bar seam in `post_init` (shipped-on). No engine/guide changes. |
| `classes/paladin.lua` | ONLY the opt-in seam in `post_init` (shipped-off preset). No twist/guide changes. |
| `config_presets.lua` | Per-class defaults in the SHAMAN/DRUID/PALADIN blocks: `cast_bar_enabled` true/true/**false**, `cast_bar_height` 15, `cast_bar_color` {1,1,1,1} (0-1), `cast_bar_x/y` 0/100. No row in shared `class_defaults`; warrior/rogue/hunter grow no row. |
| `dashboard.lua` | "Cast Bar" toggle rows in the SHAMAN, DRUID, PALADIN class sections (neighbouring-toggle pattern, custom get `~= false` + set → `refresh_class_ui`); `refresh_bars_ui` gained the guarded `st.cast_bar.update` repaint beside stance icon. |
| `tests/cast_bar_state.lua` (NEW, 653 lines) | 179-check offline suite (below). |
| `tests/run.sh` | One registry line after `power_bar_state`. |
| `tests/toc_check.lua` | `cast_bar.lua` added to `REQUIRED_MODULES` (home-suite pin). |

Untouched per scope: `hunter_ui.lua` (reference only), `classes/{warrior,rogue,hunter}.lua`,
`compat.lua` (read-only; its wrappers proved sufficient — no missing cast wrapper),
`forever_guide.lua` (parallel Counterattack lane), bars/aura/utility/class_tools/diag, `Libs/`.

## Per-class enable matrix (asserted in tests)

| Class | Shipped preset | Consumer (`cast_bar_enabled ~= false`) | Runtime |
|---|---|---|---|
| Shaman | `true` | on | LB/CL/MW-LB paint numeric face; toggles both ways |
| Druid | `true` | on | Wrath/Starfire/Hurricane (channel fold) paint |
| Paladin | `false` (explicit — an absent key would read ON under `~= false`) | off until toggled | zero cast reads while off; HoW paints when on |
| Hunter | no row | n/a | **inert**: init refuses, creates nothing, reads nothing — even with `cast_bar_enabled = true` in the profile row, and if the class token flips mid-session the bar hides and stops reading |
| Warrior | no row | n/a | **inert** (dedicated Slam bar stays the surface) |
| Rogue | no row | n/a | **inert** (no timed casts) |

One consumer rule everywhere (`CB.enabled_for`: class/profile master switches
also gate; nil reads on). The shipped distinction lives entirely in the
presets — paladin's explicit `false` is load-bearing and pinned.

## Placement + driver (brief item 1)

- Bar: `Frame` on **UIParent**, `CENTER` at profile `cast_bar_x/_y`, shipped
  **0/+100** — below the proc-alert group (shipped +200 centre, bottom row
  near +131) and clear of the centre-alert zone, above the character.
  Width 275 (swing-bar default), height `cast_bar_height` (15, clamp 6–40).
  `MEDIUM` strata once at init; point re-made only out of lockdown
  (`place()` alert_group shape). Design-Mode drag via
  `DM.register_element` (`key="cast_bar"`, save/reset write the x/y keys).
- Driver: separate **never-hidden** UIParent frame (stance pattern — OnUpdate
  does not run on hidden frames). Cast-lifecycle events
  (START/SUCCEEDED/STOP/FAILED/INTERRUPTED direct; CHANNEL_START/STOP
  probe-gated via `C_EventUtils.IsEventValid` pcall — a rejecting probe drops
  only the channel pair, init survives; probe-less clients register all, the
  power_bar house pattern) wake an immediate guarded tick; a **0.05 s**
  OnUpdate poll is the backstop for a lost event. All ticks run under
  `st.guard.run` (`cast_bar:update`) with pcall fallback.
- Deviation from study §4, per the build brief (the brief overrides): the
  study sketched mounting on the primary hand's `anchor_frame` above the
  swing stack; the brief mandates the UIParent-anchored movable frame
  (alert_group/power_bar DM pattern). Recorded in the module header. The
  widget is therefore independent of swing-bar visibility entirely.

## Faces

- **Numeric (primary, all families):** `api.UnitCastingSpell("player")`
  (compat fold cast→channel, so Hurricane needs no special case). Fill is a
  real StatusBar (`SetMinMaxValues(0, duration)` latched per cast,
  `SetValue(elapsed, "Immediate")` per tick) — the brief's "progress
  StatusBar" (the hunter texture-width fill is equivalent geometry; the
  StatusBar is the sanctioned sink). Cast clock re-anchored on our
  `api.get_time()` axis exactly like the hunter bar (`hunter_ui.lua:1181-1204`:
  identity key name|spell|end, back-date by agreed elapsed or start now), so
  a client-clock offset cannot freeze the bar at zero. Label
  `"<name> <remaining.tenth>"`, one `SetText` per tenth per spell identity.
  Icon resolved lazily per spell id via `api.GetSpellInfo` (3rd return,
  alert_group pattern) with a 5 s retry throttle; cold cache hides the slot.
- **Secret (Forever fallback only):** numeric nil → `api.UnitCastingDuration`
  opaque object into a **lazily created** StatusBar via
  `pcall(SetTimerDuration)` (hunter `ensure_secret_cast_bar`/`read_secret_cast`
  shape, `hunter_ui.lua:639-662,1118-1159`). No tint/tenths/latency on this
  face. A throwing sink (study P2 taint question) hides the bar
  (`why="secret-sink-threw"`), the tick survives and repaints once the sink
  accepts again — pinned. Gated to `st.family == "FOREVER"` + function
  existence (hunter precedent), so classic clients never touch it.
- **Auto Shot:** excluded by id 75 **or** the client's own Auto Shot name
  (lazily resolved via `api.GetSpellInfo(75)`, English fallback), on both
  faces, only on readable values. This is hunter-semantic exclusion baked in,
  not a spell table; the generic bar has no window face to defend.
- **Hidden:** no cast, unreadable payload, missing reader/clock, toggle off,
  unsupported class. Unknown is never painted as a guess.

## Secrecy decisions per field (brief item 5)

All cast reads go through compat (`api.UnitCastingSpell` /
`api.UnitCastingDuration` only — verified present at `compat.lua:1563-1633`;
no bare `UnitCastingInfo`/`UnitChannelInfo` global reached). `api.is_secret`
runs **before** any comparison/format/arithmetic/table-key on every field:

| Field | Guard | Secret outcome |
|---|---|---|
| numeric `name` | type string + `is_secret` | numeric face discarded |
| numeric `spell_id` | type number (or nil on old classic) + `is_secret` | discarded; never compared to 75 while secret |
| numeric `start/end` | type number + `is_secret` + NaN + `end > start` | discarded before any subtraction |
| secret `dur_obj` | **none possible — opaque** | handed untouched to `pcall(SetTimerDuration)`; no arithmetic/comparison/format anywhere in the module |
| secret `raw_name` | Auto-Shot compare only when readable; `SetText` only when `type == "string"`, pcalled | sentinel name never reaches text or comparison (pinned) |
| secret `raw_spell_id` | 75-compare only when readable number | secret id never compared (pinned) |
| icon / Auto-Shot name from `GetSpellInfo` | `is_secret` before cache/texture use | "no answer yet", retried throttled |

Per-spell always-secret flags (study P1) route that spell to the secret face
or hidden; behaviour unchanged by design. Classic families carry zero secret
annotations (study §3.3): numeric primary, secret path gated off, missing
`UnitCastingDuration` reader = clean hide (all pinned).

**Bug found + fixed by the suite during the build:** the colour latch was
shared between the numeric fill and the lazily created secret bar, so a
secret cast on a session whose fill latch already held the colour would
leave the secret face uncoloured. Split into per-surface latches
(`_color_key` / `_secret_color_key`); pinned by the secret-face colour check.

**Cost-seg coexistence (brief item 4):** none new, no coupling. The power
bar's cost segment keeps its own event latch + 0.25 s poll backstop
(`power_bar.lua:636-664,816-857`); this module is a second independent
reader of the same compat fold at 0.05 s showing name+progress. Neither
reads the other's state (stated in the module header + here).

## Tests + mutation evidence

`tests/cast_bar_state.lua` — **179 checks, 0 failures** (pristine). Fresh
sandbox per scenario (instrumented frames, counting cast-reader stubs,
arithmetic-raising secret sentinels, real `guard.lua`). Covers: pure helpers
+ support matrix; hunter/warrior/rogue/mage inert (refusal, zero frames,
zero reads even toggled on) + mid-session class-flip inertness; init anatomy
(UIParent bar/driver/fill, default point 0/+100, DM registration, event set,
idempotent, zero frame allocation on steady ticks); numeric paint (fill
min/max/value, interpolation, icon, tenth label), clock advance, stop,
player-only event filtering, interrupt hide, channel (Hurricane) paint;
Auto-Shot exclusion by id and by name on both faces; secret face (sink
identity, name-only text, throwing sink → hidden → recovery, secret
name/id never touched); secret-marked numeric id/bounds discarded without
throwing; classic gating (ERA never calls the duration reader; missing
reader hides clean, numeric still paints); paladin shipped-off runtime
(zero reads off, paints on toggle); shipped presets loaded from the real
`config_presets.lua` (shaman/druid true, paladin explicit false pinned,
warrior/rogue/hunter + shared defaults carry no row); height option; DM
save/reset persistence keys; 0.05 s driver throttle; channel probe
rejection survives init; source pins (UIParent construction, no
`*.anchor_frame`, no literal `ST.<CLASS>` reach, no `st.hunter_ui` import,
main + three class seams present, warrior/rogue/hunter class files carry no
`st.cast_bar`, exactly 3 dashboard Cast Bar rows, TOC line).

Mutations run on isolated `/tmp/opencode/cb-*` copies (pristine copy first:
179/0, exit 0). Each mutation exited **1** with the named pins failing:

| Mutation | Killed pins (sample) |
|---|---|
| M1 hunter-skip removed (`HUNTER = true` in SUPPORTED) | matrix, inert-HUNTER init/frames/reads, class-flip inertness (8 FAILs) |
| M2 arithmetic on duration object (`(dur_obj + 0) and pcall(...)`) | secret face shows/sink identity/raw-name (5 FAILs) |
| M3 paladin preset flipped `false → true` | preset pin (1 FAIL — exactly the load-bearing row) |
| M4 elapsed inverted (`(1 - fraction) * duration`) | numeric elapsed pins (2 FAILs) |

Focused suites (this lane only; full harness is the orchestrator's):
`cast_bar_state` 179/0 · `shaman_state` 1139 PASS · `druid_state` 1833 PASS ·
`paladin_state` 1367 PASS · `dashboard_state` PASS · `toc_check` 384/0 ·
`wiring_check` 971/0 (1 pre-existing accepted, 0 stale) · luacheck touched
files **0 warnings / 0 errors in 9 files**.

## Residuals — carried probes, not fixed here

- **P1 (per-spell cast secrecy):** predicate docs prove player casts readable
  modulo per-spell always-secret flags. In-client probe per spell (LB, Wrath,
  HoW) still open; widget degrades per-spell to secret face/hidden either way.
- **P2 (duration-object sink):** `SetTimerDuration` acceptance from tainted
  code under restriction is UNVERIFIED in-client (hunter face ships the same
  pcall'd path). Failure mode here is a clean hide, pinned offline.
- **P3 (channels):** Hurricane/Tranquility numeric bounds on Forever to be
  confirmed in-client; the fold routes them to the numeric face when readable.
- **P4 (sentinel cast times / stray ids):** CastingTimeIndex-18 semantics and
  Faerie Fire (Feral) ids — untouched by this widget (event-keyed, no table).
- **P5 (rank live times):** live bounds tracking rank — confirmation only.
- Hunter secret-face gaps (tint/latency/tenths absent on its secret face,
  ranged-hand gate) are noted by the study and **deliberately not fixed** —
  hunter_ui is off-limits and keeps its own bar.
- Study deviations taken per the build brief (brief over study where they
  differ): UIParent movable placement (not anchor_frame mount); supported
  set narrowed to shaman/druid/paladin (warrior/rogue inert, not
  "creation harmless"); consumer rule `~= false` with paladin's explicit
  preset `false` (not study's interim `== true` gate) — so shaman/druid ship
  ON **now**, ahead of P1/P2 probes, exactly as the brief's matrix requires.
  If P1/P2 fail in-client for a spell, the fix surface is the paladin-style
  preset flip or the secret face, not a redesign.

## FOLLOW-UP (2026-12-14) — wowlua residuals 12→0 + stance TOC pin

wowlua-cleanup lane left 12 warnings in cast_bar.lua (orchestrator-verified
list; reproduced live this lane via `wowlua_ls check .` filtered to
cast_bar). All 12 cleared by narrowing per docs/wowlua-ls/guide-nil-safety.md
(early-exit splits + or-default locals); zero diagnostic suppressions — every
site was a genuine missing narrow, none a false positive:

- :210/:682 nil-index (class token): class_of may answer nil. Both sites now
  early-exit on class == nil before indexing CB.SUPPORTED. Runtime unchanged
  (t[nil] read nil before; now an explicit branch).
- :237/:239 + downstream :484/:489/:868/:880/:881 (height): height_for
  restructured to early returns (nil/NaN to DEFAULT, clamp branches return
  literals, else the narrowed local). The checker now types the return plain
  number, which cascade-fixed the SetSize/SetPoint arithmetic sites in
  layout() and init() with no edits there. Runtime identical (cast_bar height
  pins unchanged green).
- :359 bounds <=: read_live_cast guard split into four early exits — type,
  secret, NaN, then comparison. Secret discipline preserved exactly:
  is_secret still runs before any arithmetic/comparison on start/end; no
  or-0 coercion of any possibly-secret value anywhere.
- :462 x2 (place offsets): tonumber(...) or CB.DEFAULT_X/Y locals (guide:
  a or "default" is never nil) with the NaN reset kept after — identical
  outcomes for nil/garbage/NaN/valid offsets (DM save/reset pins green).

Proof: wowlua_ls check . filtered to cast_bar — 12 warnings to 0 (before:
the 12 lines above; after: grep cast_bar matches nothing). Mutation sanity
on an isolated /tmp/opencode/cb-wowlua-mut copy (repo .wowluarc.json copied
in): restoring the pre-fix height_for shape (single if/elseif assignment
form) brought back 7 warnings verbatim (invalid-op '<'/'>'/'-'/'+',
need-check-nil 'height'/'y'). Suites: cast_bar_state 179/0,
stance_icon_state 319/319, toc_check 384/0, luacheck cast_bar.lua 0/0.

Stance pin: tests/stance_icon_state.lua asserted mere adjacency
(stance_line == power_line + 1), not a dependency — verified:
stance_icon.lua has zero references to power_bar/cast_bar, cast_bar.lua
references power_bar in comments only, and both modules are consumed by
main.lua guarded at runtime (post_init), never at file scope. Preferred
fix taken: cast_bar.lua TOC line moved to after stance_icon.lua
(power_bar, stance_icon, cast_bar, alert_group); toc_check green, stance
suite 319/319 with its pin untouched.
