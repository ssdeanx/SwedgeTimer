# v2.2.8 build lane: vertical duration bars for hunter traps + shaman totems (2026-12-13)

Lane: trap-totem-bars (sole writer for `class_tools_hud.lua` + its tests).
Operator ask: "for hunter trap and for shaman totem, i want a vertical
progression bar that tracks the duration the trap is down for or totem is for,
it should start full and decrease as it starts to expire."

Baseline read first: `bench/audit228_debuffs_topend_2026-12-13.md` (totem
clocks PRESENT in CTH; empty-face fallback spells 5394/3599 P3 cosmetic),
`bench/buildout228_left_group_2026-12-13.md` (CTH conventions: lazy native
bindings, nil-safe dashboard reads, sandbox secret fakes),
`bench/audit228_castcost_2026-12-13.md` (sanctioned StatusBar sinks),
tail of `desks/journal.md` (wave-3 dispatch row: this lane).

## Files changed (2, both in write scope)

| File | + | − |
|---|---|---|
| `class_tools_hud.lua` | ~183 | ~6 |
| `tests/class_tools_hud_state.lua` | ~176 | ~2 |

Not touched (off-limits honoured): `hunter_ui.lua`, `classes/*.lua`,
`aura_icons.lua`, dashboard/options/presets (**no new toggle keys** — bars
ship always-on as part of the existing trap/totem slot display), `compat.lua`
(existing `api.GetTotemInfo` seam only, no new wrapper), `Libs/`, `*.toc`.
No git ops; full `run.sh` NOT run (orchestrator-owned).

## Duration evidence (DB2 wowf 1.60.1.71091, fetched this lane)

Shell curl `https://wago.tools/db2/{SpellName,SpellDuration,SpellMisc,SpellEffect}/csv?build=1.60.1.71091`
(32,512 / 135 / 32,490 / 43,549 lines). Join: SpellMisc.SpellID →
DurationIndex → SpellDuration.Duration.

All twelve CTH trap ladder ids resolve to **DurationIndex 3 = 60,000 ms**
(verbatim SpellDuration row `3,60000,0,60000,0`):

- Freezing 1499/14310/14311 → DurIdx 3 (60 s)
- Frost 13809 → DurIdx 3 (60 s)
- Immolation 13795/14302/14303/14304/14305 → DurIdx 3 (60 s)
- Explosive 13813/14316/14317 → DurIdx 3 (60 s)

**No correction needed**: the slot table's `trap_duration = 60` agrees with
Forever DB2 on every ladder id, so the bar reuses the existing stamps
verbatim. (Other Forever trap-name ids exist in DB2 — e.g. 1285994-series
"Freezing Trap" variants and Trap-Launcher precision ids — but ladder
expansion is out of this lane's scope; filed as a residual only.)

Totem durations need no table: the bar reads live `duration` from
`api.GetTotemInfo` per tick, so rank/spec durations (55 s Searing, 120 s
Windfury, …) are correct by construction.

## Secrecy analysis (per surface, origin/forever branch evidence)

Branch truth via `git -C /home/sam/wow-ui-source show origin/forever:...`
(1.60.1, `e52e9b10a` lineage as cited by prior lanes):

- `GetTotemInfo` (`TotemDocumentation.lua`, verified this lane): carries
  `SecretWhenTotemSlotSecret = true` + `MayReturnNothing = true`. The
  predicate doc (`SecretPredicatesDocumentation.lua`) reads: *"Guarded APIs
  and events produce secret values when combat, encounter, challenge mode,
  or PvP match addon restrictions are in effect."* So start/duration **can**
  be secret in restricted combat at the raw-API level.
- **Compat seam verdict (load-bearing)**: `api.GetTotemInfo`
  (`compat.lua:2322-2340`, re-read) returns **nil for the whole read if ANY
  field is secret** (`is_secret` over all seven returns). Therefore in
  `paint_totem_slot`'s `have_totem == true` branch the numbers are
  proven-plain in-client, and Lua fraction math is safe **behind** the
  painter's own `is_secret` re-guard (added, fail-closed). When restricted,
  compat nils the read and the painter falls to the existing Forever
  `GetTotemDuration` → `SetCooldownFromDurationObject` face, which has no
  numeric source — the bar hides there, icon and swipe unchanged.
- **Raw pass-through considered and rejected with reason**: feeding
  `SetMinMaxValues(0, durationRaw)` + `SetValue(remainingRaw)` (the
  sanctioned sinks, `SimpleStatusBarAPIDocumentation.lua:229-239,355-365`,
  both `SecretArgumentsAddAspect = BarValue` + `AllowedWhenTainted`) still
  needs a `remainingRaw` value. `GetTotemInfo` yields start+duration, so
  remaining = start+duration−now is Lua arithmetic on the values anyway;
  the only arithmetic-free source is `GetTotemTimeLeft(slot)` (also
  `SecretWhenTotemSlotSecret`), which has **no compat wrapper** — building
  the bar on it would need a compat change (off-limits this lane). Since
  the seam already guarantees plain-or-nil, the guarded Lua fraction is the
  correct secrecy posture: **secret ⇒ bar hidden, icon kept, zero arithmetic
  on secret values** (type check first, then `is_secret`, then arithmetic).
- Trap surface: `placed_trap` stamps are our own `api.get_time()` numbers
  (`class_tools_hud.lua` `on_spellcast_succeeded`), never secret; the
  fraction is plain own-clock math, still re-guarded inside
  `set_vertical_bar` (secret/malformed fraction ⇒ hide).
- `SetOrientation("VERTICAL")` is `AllowedWhenUntainted`
  (`SimpleStatusBarAPIDocumentation.lua:242-250`) — a constant string taken
  once at creation, no secret involvement.

**Chosen degradation (stated per brief): secret or non-numeric ⇒ bar
hidden, slot icon keeps its existing face. No unknown-full face.**

## Element & lifecycle design

One shared helper set in `class_tools_hud.lua`, reused by both painters
(no copy-paste):

- `ensure_vertical_bar(icon)` (`:765`): lazily creates ONE `StatusBar`
  (`VERTICAL`, `WHITE8X8` — the `power_bar.lua:117` texture precedent,
  `SetMinMaxValues(0,1)`, mouse disabled, level icon+1 below the text
  overlay) + ONE dark track texture (`{0,0,0,0.45}`, the `bars.lua`
  segment-track precedent), both parented to the slot icon frame. Created
  only on first active paint (trap down / totem plain-live), so other
  classes and idle slots allocate nothing; reused every tick after.
- `layout_vertical_bar(icon, size)` (`:745`): anchors bar+track
  `TOPLEFT`/`BOTTOMLEFT` inside the icon's left edge — height follows the
  icon-size option through the points (no hardcoded pixels), width =
  `floor(size * 0.18)` clamped ≥ 3 (`vertical_bar_width`, `:733`; 28→5 px,
  40→7 px). Called from `CTH.layout` on resize (`:930`) and once at
  creation from the icon's current width. Inside-left placement is the
  layout-safe choice: outside-left would paint over the previous icon
  (default spacing 3 px < bar width) and fight the row flow.
- `set_vertical_bar(icon, fraction, color)` (`:822`): plain-number +
  `is_secret` fail-closed gate, clamp [0,1], colour latch mirroring
  `set_border_color`, `SetValue` + show bar/track.
- `hide_vertical_bar(icon)` (`:810`): hide bar+track; never creates.

Painter wiring:

- **Trap** (`paint_trap_slot`, bar paint `:1255`): fraction =
  `trap_rem / placed.duration` from the existing `placed_trap` clock,
  painted **before** the Forever restricted-CD early return so the bar
  survives the duration-object face (own-clock, secret-safe). Gold fill
  (`COLOR_GOLD_BORDER`, the active-trap border). Clears with `placed_trap`:
  expiry nils it in the existing painter and the bar hides the same tick;
  replacement casting moves the bar to the new slot. Known pre-existing
  limit (not changed, out of scope): trap *trigger* does not clear
  `placed_trap` today, so the bar follows the clock until expiry like the
  existing countdown text does.
- **Totem** (`paint_totem_slot`, `:1190`): fraction = `rem / dur_n` only in
  the `have_totem == true` plain branch behind the new `plain` gate
  (type-number + `is_secret` on the raw returns). Fill = the slot's
  `TOTEM_COLORS` border colour. Forever duration-object face and empty
  face hide the bar (the latter two `hide_vertical_bar` sites `:1217,:1229`).
- **Layout/preview**: hidden slots hide the bar explicitly in `CTH.layout`
  (`:888`, sandbox-visible; real frames hide children with the parent
  anyway); `paint_preview` hides it (`:1390`) so design mode is untouched
  (slots already registered; no new registered element).

## Tests & mutation evidence

Focused only (full `run.sh` not run, per brief):

| Command | Before | After |
|---|---|---|
| `lua5.1 tests/class_tools_hud_state.lua` | 107/0 | **153/0**, exit 0 |
| `luacheck class_tools_hud.lua tests/class_tools_hud_state.lua` | — | 0 warnings / 0 errors |
| `luac5.1 -p` (both files) | — | clean |
| `lua5.1 tests/forever_hud_templates_state.lua` (cross-check: loads real CTH census) | — | 595/0, exit 0 |

New pins (+46): trap — no allocation before placement, bar allocated on
cast, FULL 1.0 at placement, parent==icon, `StatusBar` kind, `VERTICAL`,
MinMax 0/1, gold colour, width 5 @ size 28, 0.75 @ +15 s, 0.5 @ +30 s,
replacement moves bar + clears old, never-placed slot allocates none,
expiry clears `placed_trap` + hides bar/track, width 7 @ icon_size 40 via
layout, dashboard-hidden slot hides bar. Totem — FULL 1.0 at drop,
40/55 + 12/55 drain vectors, parent/orientation/MinMax/Fire-colour pins,
empty slot no bar, Forever duration-object face icon-active + no bar,
secret-number pair ⇒ bar hidden + icon active (registry cleaned after),
secret-table start ⇒ no throw + bar hidden + icon active, design-preview
allocates no bar. Sandbox additions: recording `SetWidth/SetHeight` +
point-recording textures, StatusBar stubs (`SetOrientation`,
`SetStatusBarTexture/Color`, `SetMinMaxValues`, `SetValue/GetValue`)
on the frame stub.

Mutation proofs (copies under `/tmp/opencode/vbar_mut/`; pristine copy
re-verified 153/0 first and again after restore; scratch removed):

| Mutation | Result | Exit |
|---|---|---|
| M1 trap fraction inverted (`1 - trap_rem/duration`) | `FAIL trap bar: FULL at placement (got 0, want 1)`, `FAIL …45/60… (got 0.25, want 0.75)`, `FAIL …55/60…` — 153 checks, 3 failed | 1 |
| M2 totem plain gate neutered (`if plain …` → `if false and plain …`, Lua arithmetic now paints on secret numbers) | `FAIL totem bar secret numbers: bar hidden (is_secret fail-closed, no arithmetic)` — 153 checks, 1 failed | 1 |
| M3 bar parented wrong (`CreateFrame(…, icon)` → `…, CTH.frame`) | 3 parent-pin FAILs (trap, replacement trap, totem) — 153 checks, 3 failed | 1 |

## Residuals

- **R1 — In-client paint (sea-trial)**: vertical fill direction
  (value drains top-down), strip legibility at icon sizes 12–40, and
  Forever restricted-combat totem face (bar hidden, swipe via duration
  object) need one operator eyeball per family. Offline pins prove the
  widget calls and values, not pixels.
- **R2 — Trap trigger**: springing a trap does not clear `placed_trap`
  (pre-existing: no CLEU trigger detection in CTH), so bar + countdown both
  keep draining to the 60 s expiry. Fixing needs an event-source decision
  (trap-trigger detection per family), out of this lane's scope.
- **R3 — Forever trap ladder expansion**: DB2 carries additional
  "Freezing Trap"-name ids (1285994-series, Trap-Launcher precision
  1234994+) not in the CTH ladder; if the client casts those ids, the
  placed stamp (and bar) misses them. Ladder work belongs with the
  trap-id lanes; durations for the shipped ladder are DB2-confirmed 60 s.
- **R4 — Totem bar on the Forever restricted face**: hidden by design
  (duration-object sink has no vertical StatusBar analogue used here).
  If the operator wants that face covered too, the buildable shape is a
  compat `api.GetTotemTimeLeft` raw wrapper + `SetMinMaxValues(0,
  durationRaw)`/`SetValue(timeLeftRaw)` pass-through — needs a compat-lane
  wrapper first (stopped here per brief, shape recorded above).

**Verdict:** landed, focused-green, mutation-proven. Hunter traps and
shaman totems now carry a vertical full→empty duration bar inside the
existing CTH slot display, secret-fail-closed on every path.
