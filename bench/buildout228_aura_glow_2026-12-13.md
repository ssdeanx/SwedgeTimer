# Aura expiry indicators BUILD — 2.2.8 (2026-12-13)

BUILD lane `aura-glow-build` (sole writer: `aura_icons.lua` +
`tests/aura_icons_state.lua`; `compat.lua` read-only). Spec:
`bench/audit228_auraglow_2026-12-13.md` ranked build shape #1/#2, with
animation gates from `bench/audit228_libanimate_taco_2026-12-13.md` Study B.
Orchestrator is validation owner (diff + full harness + checkpoint commit) —
**no full `run.sh` was run by this lane** (focused suites only, per brief).

## Verdict shipped

Two independent expiry signals, both secret-safe (zero aura-data reads):

1. **Duration TEXT at absolute ≤4 s (curve fix + class colour).** The shipped
   curve call passed flat option keys the branch API does not have, so the
   low-time colouring was silently inert (study Q4c, P1). Shape fixed to the
   branch struct, and the ≤4 s curve points now carry the player's class
   colour instead of red. This colours the FontString only (client-side
   curve evaluation of the secret duration, zero Lua reads); the border is
   item 2, a different sink.
2. **Pandemic BORDER region (class colour, refresh-window semantics).** Four
   2 px class-colour edge textures per button registered via
   `AddPandemicRegion` in `style_button`; the client shows them during its
   per-spell refresh carry-over window.

**Honesty note vs the operator ask:** item 2 is **not** "expires in ≤4 s". No
native sink maps absolute remaining seconds onto a border (study Q1/Q4d —
the exact spec is NOT-FEASIBLE safely; there is no spell id/duration at
`initializeFrame`, and durations are secret in combat). The border appears
for the last *carry-over* seconds of spells that have carry-over data
(typically a fraction of the next cast's duration) and **never** for
procs/non-carry-over auras. The absolute-4 s warning lives on the text
(item 1), exactly where the branch API offers that sink.

## Shape-fix evidence (branch cites, re-verified this lane)

Re-read on `origin/forever` (1.60.1, `e52e9b10a`) via
`git -C /home/sam/wow-ui-source show`:

- `Blizzard_CustomAuraButton.lua` `SetDurationText(fontString, options)`:
  `if options.textColor then binding:SetTextColorCurve(options.textColor.curve,
  options.textColor.property) end` — no other required fields; absent
  `textColor` simply skips the colour call.
- Generated docs `AuraContainerUtilDocumentation.lua`
  `CustomAuraButtonDurationTextOptions` = exactly
  `{binding, textFormatter, textFormat, textColor}` (all nilable), and
  `DurationTextBindingSharedDocumentation.lua` `DurationTextBindingColorOptions`
  = `{curve, property}` (both required inside the subtable).
- Shipped code passed flat keys at the old call site; those names exist
  nowhere in the branch structs, so the pcall'd call no-oped into the plain
  fallback and the text stayed manually-set white forever.

Fix (`aura_icons.lua:1145`): options are now
`{ textColor = { curve = curve_info.curve, property = curve_info.property } }`.
Fallback path unchanged (curve nil or pcall fail → plain
`SetDurationText(text)`), pinned probeless in section 16.

## Colour source (item 1 endpoint + item 2 tint, same door)

`class_color_floats()` (`aura_icons.lua:892-915`): `st.api.get_class_color`
in its **float** form (`compat.lua:2901-2936` — RAID_CLASS_COLORS, then
`C_ClassColor.GetClassColor`, then canonical table, violet
`(0.36, 0.23, 0.81)` default; the 0–255 `get_class_color_table` at
`compat.lua:2938` is deliberately not used for textures). Called with our
own plain class token (`A.state.addon.player_class`, else
`st.player_class` — never a secret). Every component must be a plain
in-range number (secret/NaN/out-of-range rejected); a missing/raising/
invalid door returns nil → callers fall back to the kept red endpoint
`A.LOW_TIME_FALLBACK_COLOR = {1.0, 0.25, 0.25, 1.0}` (`aura_icons.lua:189`).
On a real client the compat door always resolves (violet worst case), so the
red fallback only fires when the surface is absent/broken.

Curve construction otherwise unchanged: points at 0.0 s and
`LOW_DURATION_THRESHOLD` (4.0 s, `aura_icons.lua:168`) carry the class
colour at alpha 1.0; 4.01 s and 3600 s stay white `0.95`. The curve object
is cached on first build (pre-existing `A.state.color_curve`), so the
colour resolves once per session — the class cannot change mid-session.

## Pandemic border (item 2) — shape fidelity to study ranked #2

| Study element | Shipped shape | Evidence |
|---|---|---|
| In `style_button` after static `add_border` (:991 then) | `register_pandemic_glow(button)` immediately after `pcall(add_border, button)`; glow edges created after the static border so OVERLAY layering wins | `aura_icons.lua:1120-1122` |
| 4 edge textures, 2 px, mirroring `add_border` geometry | Same point pairs as `add_border` (`:833-852`), OVERLAY, `SetHeight/SetWidth(A.PANDEMIC_GLOW_WIDTH = 2)` | `:1038-1056` |
| Class colour, alpha 0.95 | `SetColorTexture(class…, A.PANDEMIC_GLOW_ALPHA = 0.95)`; red fallback tint when colour unresolved | `:1034-1048` |
| Initially hidden | `Hide()` (type-guarded) before registration, so a part-failed registration can never paint | `:1057-1063` |
| `button:AddPandemicRegion(tex)` each, probe-gated | `type(button.AddPandemicRegion) == "function"` checked **before** any texture creation; single pcall around create+configure+register | `:1018-1072` (probe :1024-1026) |
| Weak-key idempotence flag + clear-first | `A.state.pandemic_regions` weak table (`:251-253`) plus best-effort `ClearPandemicRegions` (branch `Blizzard_CustomAuraButton.lua:269-271` exists) before registering — same pattern as `register_entry_animation` | `:1019-1033` |
| Nil-safe opt-out key, registration-time read | `A.option_pandemic_glow(class_db)` reads `aura_icons_pandemic_glow` (`== false` off, nil = on), beside the other aura option helpers. **Dashboard toggle + config_presets default are owed by the options pass** (off-limits files this lane); the key ships nil-safe and documented here | `:688-694` |
| Coexists with static border | Static 1 px border untouched; glow is a separate OVERLAY set | section 16 pins both |

Client behaviour relied on (branch, not re-verified in-client): trusted code
`SetShown(isPandemicDisplayActive)` on each region with timed-signal edges
and Assignment re-evaluation (`Blizzard_CustomAuraButton.lua:754-787`), so
pooled reuse/expiry cannot leave a stale glow.

## Animation disposition — DEFERRED (explicit)

Study ranked #3 (P2) is a looping `AddPandemicActiveAnimation` pulse. The
study specifies no exact safe form: `SetLooping(loopType)` exists in the
branch docs (`SimpleAnimGroupAPIDocumentation.lua:316`) but the `LoopType`
string values are not enumerated anywhere in the Forever tree (grepped this
lane), and Study B #B4 (looping setter names + `SetToFinalAlpha` semantics
on a client-played group) is still open. Per brief item 3 ("implement ONLY
if the study's ranked shape specifies an exact safe form"), **no pandemic
animation was registered**. The static region shipped instead, and it is
deliberately **not** gated on `animate_ui` (reduced motion gates animations,
not a static tint — pinned in section 16: `animate_ui == false` ⇒ entry
fade absent, pandemic regions still 4/button). If #3 is built later it
takes the `A.ui_animation_enabled` gate like the entry fade.

Deviation note: the orchestrator brief summarised item 3 as "ONE border
texture region"; the study's ranked #2 specifies four edge textures
(mirroring `add_border`), which is what shipped — a single texture cannot
draw a border with the row's existing conventions.

## Tests (mutation-proof, `/tmp/opencode/aura_glow_mut2/*` copies)

Harness extensions in `tests/aura_icons_state.lua`: opt-in pandemic surface
on the mock button (`AddPandemicRegion`/`ClearPandemicRegions`, raising-capable;
the mock deliberately has no aura-instance/spell-id getter), texture
Hide/Show, opt-in recording curve surface (`C_CurveUtil` points,
`Enum.DurationTextBindingProperty.RemainingDuration = 0`, `CreateColor`),
stubbed `api.get_class_color` (rgb modes: stub/absent/nilret/raises, token
recorded), `opts.pandemic_glow` class-db seeding. New section **16**
(`tests/aura_icons_state.lua:2290+`):

- capable boot: options carry `textColor.curve/property == 0`, flat keys
  absent, cached curve shared across buttons; 4 points (0 s + 4.0 s =
  class floats, alpha 1.0; 4.01 s + 3600 s white 0.95); every colour-door
  token is the sandbox class; 4 regions/button, clear-first once, tint =
  class floats at 0.95, hidden, 2-point anchored, 2 px edges; exact texture
  count 9 (icon + static 4 + glow 4); static border colour still present ×4;
- re-style twice: Add stays 4, Clear stays 1 (idempotence);
- `animate_ui == false`: entry fade 0, pandemic regions still 4;
- opt-out: helper truth table (nil/{}/true ⇒ on, false ⇒ off); `== false`
  boot: 0 registrations, 0 clears, 5 textures, styling intact;
- colour absent ⇒ red curve endpoint + red tint; colour door raising ⇒
  red endpoint (resolver pcall);
- probeless: 5 textures (probe precedes creation), plain duration-text
  fallback (`duration_options == nil`), styling completes;
- raising `AddPandemicRegion`: swallowed, 0 regions held, later steps run.

| Run | Result |
|---|---|
| `lua5.1 tests/aura_icons_state.lua` (pristine repo) | **1753 checks, 0 failures**, exit 0 |
| `lua5.1 tests/stance_icon_state.lua` (neighbour guard) | **PASS (283 checks)**, exit 0 |
| `luacheck aura_icons.lua tests/aura_icons_state.lua` | **0 warnings / 0 errors** |
| `luac5.1 -p` both files | clean |
| Pristine `/tmp/opencode/aura_glow_mut2/pristine` suite | 1753 / 0, exit 0 |

Mutations (each on its own copy; every one FAILs with exit 1):

| Mutation | Change | Result |
|---|---|---|
| M1 shape reverted | options back to flat keys | 1621 checks, **18 failures**, exit 1 (`textColor` missing, flat keys present) |
| M2 endpoint reverted | low points forced to red constants | 1753 checks, **24 failures**, exit 1 (`got 1, want 0.78` …) |
| M3 registration removed | `AddPandemicRegion` line deleted | 1593 checks, **19 failures**, exit 1 (`got 0, want 4`) |
| M4 gate inverted (bonus) | `~= false` → `== false` | 1589 checks, **43 failures**, exit 1 |
| M5 probe removed (bonus) | probe block deleted | 1753 checks, **4 failures**, exit 1 (probeless buttons create a glow texture: `got 6, want 5`) |

## UNVERIFIED carried forward (study §G probes — all need in-client Forever)

- **G1 (semantics):** glow on a long refreshable DoT (expect last
  carry-over seconds, in/out of combat), a short buff, and a
  proc/non-carry-over aura (expect never). Confirms the window is what the
  branch code says, and measures it per spell family.
- **G2 (inbound acceptance):** `AddPandemicRegion` on our descendant
  textures from `initializeFrame` — pcall success, no validation errors.
- **G3 (curve shape):** with the fixed `{textColor=…}` shape, does the
  duration text recolour at ≤4 s remaining, in combat included? Also
  settles whether the shipped flat shape was inert (before/after).
- **G4 (look):** 2 px glow vs static 1 px border, cooldown swipe, duration
  bar, at 25×20 default icon size.
- **G5 (edges/reuse):** recast inside the window, expiry mid-window, pooled
  reuse for a different spell (no stale border), target switching.
- **B4** (from Study B): looping pandemic pulse API/look — blocks deferred
  ranked #3 only.
- Owed wiring (options pass, off-limits this lane): dashboard toggle +
  `config_presets` default for `aura_icons_pandemic_glow` (nil = on today).

## Scope compliance

Edited only `aura_icons.lua` (constants `:182-191`, state flag `:251-253`,
`A.option_pandemic_glow` `:684-694`, `class_color_floats` `:886-915`, curve
points `:932-940`, `register_pandemic_glow` `:1003-1072` incl. its semantics
comment, style call site `:1120-1122`, curve options `:1140-1146`) and
`tests/aura_icons_state.lua` (header item 13, mock surface, harness opts,
section 16 `:2290+`). `compat.lua`/`main.lua`/dashboard/`Libs/`/`*.toc`/
`tests/run.sh` untouched (read-only verification only). No git operations.
Pre-existing parallel-lane working-tree changes preserved. Classic impact:
none — `style_button` is unreachable off Forever (module gate unchanged).
Full harness + checkpoint commit remain with the orchestrator.
