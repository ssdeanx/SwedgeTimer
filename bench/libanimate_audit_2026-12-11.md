# LibAnimate integration & UI/UX brainstorm — 2.2.7 (2026-12-11)

Vendored lib: `Libs/LibAnimate` (Xerrion, MIT, toc Version 3.6.2; registered
major/minor `"LibAnimate", 1`). 70+ built-in keyframe animations
(entrance/exit/attention) via `Animations.lua`. API: `Animate`, `Stop`,
`Queue`/`ClearQueue`, `SlideAnchor`, `RegisterAnimation`, `IsAnimating`, …

## What 2.2.7 wires up

- `SwedgeTimer.toc`: `Libs\LibAnimate\lib.xml` after LibSharedMedia (LibStub
  already loads first).
- `Libs/LibAnimate/lib.xml`: dropped the duplicate bundled-LibStub `<Script>`
  (house pattern — Ace/LibClassicDurations xmls never embed LibStub; the
  bundled copy was byte-identical anyway). Standalone `LibAnimate.toc` use
  would now need the host to load LibStub first, as every other vendored
  lib here already assumes.
- `.wowluarc.json`: `Libs/LibAnimate/` added to `library`, so wowlua_ls
  treats it as a dependency (110 library files skipped) instead of checking
  it as workspace code — that alone took `wowlua_ls check .` from
  86 warnings (all inside LibAnimate) to 0.
- `main.lua`: `ST.libanimate = LibStub("LibAnimate", true)` (silent — a
  newer copy from another addon no-ops ours and must not break load) plus
  `ST:animate_frame(frame, name, opts)` as the only sanctioned door, and a
  `---@class LibAnimate` doc overlay declaring `Animate`/`Stop` (the lib's
  own class declares state fields only).
- First real use: `/st` dashboard `fadeIn` 0.25 s on open (`dashboard.lua`
  `D.show`, guarded so test mocks without the method are unaffected).

## LibAnimate guardrails (learned from source, lines as of vendoring)

1. Alpha keyframes are **absolute**: `ApplyToFrame` always `SetAlpha(kf)`
   and completion snaps to the last keyframe — a 0.6-alpha frame ends at
   1.0. Scale is relative to original scale; alpha is not. Only `Stop`
   restores original alpha, hence `animate_frame` wraps `onFinished` with
   `Stop` before the caller's callback.
2. Translate/scale **re-anchors to a single point**
   (`ClearAllPoints` + one `SetPoint`). Never slide/zoom two-anchor frames
   (e.g. dashboard content pages use `SetAllPoints`). Alpha-only
   animations are safe on any frame.
3. `Animate` **raises** on unknown name / unanchored frame / bad duration —
   always call via `ST:animate_frame` (pcall + anchor pre-check).
4. Driver cost is ~0 idle: one hidden `OnUpdate` frame, shown only while
   `activeAnimations` is non-empty. Cost scales with concurrent animations
   × duration — keep HUD animations ≤0.3 s, modal ≤0.5 s, never
   `repeatCount = 0` (infinite) on HUD elements.
5. Never animate secure/action-button frames (protected-call / taint risk
   in combat) and never Blizzard frames on Forever (secret values).
   Animate our own non-secure containers/icons only.
6. Re-anchoring code (HUD layout, design mode drag) fights in-flight
   translate animations — `Stop` first, or use `SlideAnchor`/`UpdateAnchor`.

## Prioritized ideas (WoW Forever first)

### P1 — alpha-only, edge-triggered, next candidates
- Dashboard exit: `fadeOut` 0.2 s then `Hide()` in `onFinished`
  (`D.hide`/`D.toggle` rework + dashboard_state coverage).
- Practice result popup (`practice_ui.lua` `update_result_fade`): replace
  the hand-rolled final-0.3 s alpha math with one LibAnimate `fadeOut`
  started at show time; delete the per-tick branch.
- HUD combat-enter fade: alpha-only `fadeIn` on the HUD container on
  `PLAYER_REGEN_ENABLED` edge (container only, never the bars inside it).
- A reduced-motion profile toggle (`animate_ui`, default on) in the
  dashboard Overview tab gating `ST:animate_frame` centrally — prerequisite
  for anything beyond the dashboard fade.

### P2 — small pops on discrete events
- Aura proc gain (`aura_icons.lua`): one `pulse` (0.25 s) on the icon whose
  buff/proc *edge* flips on — never per-tick, stop if layout re-anchors it.
- Utility HUD racial-ready (`utility_hud.lua`): `fadeIn`/`zoomIn` small on
  cooldown-ready edge only.
- Hunter Summon Hawk spawn (`class_tools_hud.lua`): `fadeIn` when a hawk
  slot appears.
- Practice grade reveal: `zoomIn` 0.2 s on the S/A/B/C/D/F result icon at
  `show_result` (single-anchor check first).
- Design Mode snap (`designmode.lua`): `SlideAnchor` 0.15 s when a dragged
  HUD frame snaps — the API exists exactly for this; in-client test first.

### P3 — polish / later
- Dashboard tab crossfade (alpha-only on the incoming page).
- `Queue` sequences (e.g. practice countdown: zoomIn → fadeOut).
- Custom house animation via `RegisterAnimation` (small-distance
  `fadeInUp` 12 px, brand easing) once P1 lands.
- `diag.lua` receipt token for LibAnimate present/absent (needs
  diag_state format update).

### Never
- Swing/power bars, cast bars, rotation text: per-tick geometry already;
  animation would fight anchors, layout refresh, and Forever secret-value
  guards for zero information gain.
- Infinite attention loops (`pulse`/`heartBeat` repeat 0) on HUD.
- Slide/zoom on two-anchor or secure frames (guardrails 2 and 5).

## Cleanup candidates (not in 2.2.7)
- `Libs/LibAnimate/assets/` (~1.7 MB of unused PNGs) ships in every zip —
  trim or `.pkgmeta`-ignore at packaging time; decision for the release
  owner since there is no `.pkgmeta` in the repo today.
- Upstream minor (`1`) vs toc version (`3.6.2`) mismatch: harmless, but a
  future "newer LibAnimate from another addon" silently wins — intended by
  the silent-form load, worth one diag line (P3 above).
