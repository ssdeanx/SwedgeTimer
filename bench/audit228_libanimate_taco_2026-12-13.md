# LibAnimate × TacoTip × aura-row animation study — 2.2.8 (2026-12-13)

READ-ONLY feasibility/pattern study (no product edits). Operator asks: (1) LibAnimate
entry/fade animations for the buff/debuff groups "if possible"; (2) adopt TacoTip
dashboard styling — section headers/descriptions, progress-bar sliders, animation set;
(3) first-login What's New popup per release. Orchestrator is validation owner.

Extends and **loudly supersedes one item of** `bench/libanimate_audit_2026-12-11.md`
(prior audit): its P2 idea *"Aura proc gain (`aura_icons.lua`): one `pulse` on the icon
whose buff/proc edge flips on"* assumed an addon-observable edge that **does not exist**
— our code reads zero aura data by design and the client exposes no per-button
show/hide script hook to inbound code. The mechanism that actually exists is the
client-native `AddAuraAssignedAnimation` (Study B), which the prior audit did not know
about. All other prior-audit guardrails are re-verified from source below and stand
(one wording correction in A3). Sources: vendored `Libs/LibAnimate/` (1340+941 lines),
`aura_icons.lua`, `dashboard.lua`, `main.lua`, `/home/sam/TacoTip-Gearscore-TBC/dashboard.lua`
(6443 lines), and `origin/forever` (1.60.1, `e52e9b10a`) `Blizzard_AuraContainer/*`
via `git show` (extracts in `/tmp/opencode/forever_ac/` during the study).
Nothing here is in-client verified; every runtime claim that offline evidence cannot
settle is listed under UNVERIFIED with its closing probe.

## Verdict summary

| Ask | Verdict |
|---|---|
| Aura-row entry animation | **FEASIBLE-SAFE via client-native AnimationGroups**, not via LibAnimate on the pooled button. Register an alpha fade-in on the icon child in `style_button`; the client plays it on aura assignment (Study B, option A). In-client probe still required for the inbound `CreateAnimationGroup` call. |
| Aura-row exit fade | **NOT-FEASIBLE (proven).** The client clears + hides the pooled button in the same tick (`ReleaseFrame`); no delay/fade hook exists for inbound code. The honest set is entrance fade + the already-shipped low-time red text curve + optional pandemic-window pulse. |
| Dashboard headers/descriptions | **Mostly already present in SwedgeTimer** (`begin_section`/`ability_section`, per-card title+desc). The adoptable delta is cosmetic: a presence band + rule behind the header text, and a tab-level title+description line. S. |
| Progress-bar sliders | **Already present** (crimson fill texture driven by value fraction). Adoptable deltas: inline numeric EditBox, wheel stepping, right-click reset-to-default, modified dot. M if all four, S for numeric edit alone. |
| Dashboard/tab/modal animations via LibAnimate | **FEASIBLE-SAFE**, alpha-only or small-distance entrances through the existing `ST:animate_frame` door (0.25 s open exists today). Add exit fade, tab crossfade, and a reduced-motion gate `animate_ui`. |
| What's New popup | **FEASIBLE-SAFE, M.** Embedded data table (WoW Lua cannot read `CHANGELOG.md` at runtime — embedded is the only option), AceDB profile version key, `C_Timer` login trigger with combat deferral, `UISpecialFrames` Esc handling, `fadeInUp` entrance / `fadeOutDown` exit via our door (our Stop-wrap is strictly safer than TacoTip's callback pattern — see C1). |

---

## STUDY A — LibAnimate capability + current usage

### A1. Census: what is animated today

Product-tree grep (`LibAnimate|libanimate|animate_frame`, excluding `Libs/LibAnimate/`,
`docs/`, `tests/`) returns exactly one call site:

- `main.lua:86-87` — `local LibAnimate = LibStub("LibAnimate", true)` (silent), `ST.libanimate = LibAnimate`.
- `main.lua:100-122` — `ST:animate_frame(frame, name, opts)`, the guarded door (see A3).
- `dashboard.lua:3718-3720` — `D.show`: `ST:animate_frame(dash_frame, "fadeIn", { duration = 0.25 })` after `Show()`. **This is the only animation in the product today.**
- `SwedgeTimer.toc:18` — `Libs\LibAnimate\lib.xml` load line.

No `Queue`, `SlideAnchor`, `RegisterAnimation`, `pulse`, tab/modal/hover animation is
used anywhere in product code. No test references `animate_frame` (one unrelated
"never animates" comment in `tests/bars_state.lua:4534`). The prior audit's *"First
real use: `/st` dashboard `fadeIn` 0.25 s"* (`bench/libanimate_audit_2026-12-11.md:26-27`)
is still exact — **superseded in nothing**.

### A2. Animation catalogue (from `Libs/LibAnimate/Animations.lua`, parsed)

77 registered animations: **36 entrance / 31 exit / 10 attention**
(`GetEntranceAnimations`/`GetExitAnimations`/`GetAttentionAnimations`,
`LibAnimate.lua:1223-1258`). By property footprint:

- **Alpha-only (no translate, no scale) — only 3:** `fadeIn` (entrance, 0.3 s,
  `Animations.lua:317-325`), `fadeOut` (exit, 0.3 s), `flash` (attention, 1.0 s,
  alpha 1→0→1→0→1). These never touch anchors, so they are safe on two-anchor frames
  (`SetAllPoints` pages included) — the only unconditional-safe class.
- **Scale-only (no translate):** `zoomIn`/`zoomOut`, `bounceIn`/`bounceOut`,
  `jackInTheBox`, `pulse`, `rubberBand`, `tada`, `heartBeat` (default durations
  0.5–1.3 s, but `duration` is overridable per call).
- **Translate-bearing:** everything else (`slide*`, `fadeIn*` directional, `back*`,
  `bounceIn*` directional, `move*`, `shake*`, `wobble`, …). **Every translate-bearing
  call re-anchors the frame every tick** (A3) — single-anchor frames only.
- **≤0.3 s HUD-safe subset** (prior audit's budget: HUD ≤0.3 s, modal ≤0.5 s,
  `bench/libanimate_audit_2026-12-11.md:44-45`): by default duration only `fadeIn`/
  `fadeOut` (0.3) and `moveUp/moveDown/moveLeft/moveRight` (0.2, distance 50,
  translate-bearing) qualify; anything else must pass an explicit short `duration`.
  Practical HUD shortlist: `fadeIn`, `fadeOut`, `pulse` @0.25, `zoomIn` @0.2 (single-
  anchor frames only), `flash` @0.3.

Queue/SlideAnchor semantics (`LibAnimate.lua`): `Queue` validates all names upfront
and **raises** on any bad entry (:902-914), stops the current animation first (:917),
supports per-entry `onFinished` and a `loop` flag that suppresses the sequence
callback (:774-793). `SlideAnchor` (:1013-1048) tweens the *base anchor* mid-flight
but **errors when no animation is active** (:1015-1017) — it is a companion to a
running entrance, not a standalone mover. `PauseQueue`/`ResumeQueue` (:953-984)
freeze/resume by elapsed-time bookkeeping. None of this is used by TacoTip either
(grep: zero `Queue`/`SlideAnchor` in its dashboard) — **do not adopt Queue for 2.2.8**;
single-shot calls through the door cover every operator ask.

Reduced motion: **the library has no reduced-motion concept at all** (no setting, no
hook in `Animate`). The gate must live in our door (lane ii). TacoTip has the same
gap — its pill-knob native `Translation` animation (`dashboard.lua:2328-2365`) plays
unconditionally.

### A3. Guardrails re-verified from source (prior audit stands, one correction)

1. **Alpha is absolute and always applied.** `ApplyToFrame` ends with unconditional
   `frame:SetAlpha(al)` (`LibAnimate.lua:403`); missing alpha keyframes interpolate
   from the default `1.0` (`PROPERTY_DEFAULTS`, :303-308, :458-461). Consequence the
   prior audit understated: even a pure `slideIn*` (no alpha keyframes) forces alpha
   to 1.0 every tick — a 0.6-alpha frame ends at 1.0. Completion snaps to the last
   keyframe (:519-525). Only `Stop` restores `originalAlpha` (:727). Our door wraps
   `onFinished` with `Stop` before the caller's callback (`main.lua:114-119`) — correct
   and remains mandatory. **Confirmed.**
2. **CORRECTION to prior audit guardrail 2** (`bench/libanimate_audit_2026-12-11.md:36-39`):
   translate *and scale* do not both re-anchor. Only `hasTranslate` triggers
   `ClearAllPoints` + single `SetPoint` (`LibAnimate.lua:388-395`); scale alone calls
   `SetScale` only (:397-401, relative to `originalScale`, clamped ≥0.001). So
   scale-only entrances (`zoomIn`, `pulse`) are safe on two-anchor frames; anything
   with `translateX/Y` keyframes (`hasTranslate`, :648-652) destroys secondary
   anchors. Alpha-only is safe everywhere, as before.
3. **`Animate` raises** on unknown name (:611-614), bad duration (:616-619), unanchored
   frame (:622-625, captures only the *first* point via `frame:GetPoint()`), bad
   delay/repeatCount (:654-662). Our door pre-checks lib/frame/name and first-point
   presence, copies opts, pcalls, returns plain `false` (`main.lua:100-122`).
   **Confirmed** — and note the door currently discards `Animate`'s return value
   (`local ok = pcall(...)`, `main.lua:120`); harmless because `Animate` returns
   `true` on success (:701) or raises.
4. **Idle cost ~0.** One driver frame, created hidden (:110-114), shown only while
   `activeAnimations` is non-empty (:687), hidden again when empty (:554-557,
   :731-733). Cost scales with concurrent animations (driver iterates the map per
   tick, :419). **Confirmed.**
5. **Secure/Blizzard-frame ban is house policy, not library-enforced** — the lib has
   no `IsProtected` check anywhere. The ban stands as policy (prior audit :46-48):
   never animate secure/action-button frames or Blizzard frames on Forever; animate
   our own non-secure containers only. Study B shows why this matters doubly for
   pooled aura buttons.
6. **Re-anchoring fights translate animations** — confirmed structurally: our aura
   maintenance pass re-points containers every 0.15 s when anchors move
   (`aura_icons.lua:1092-1100`, :1402-1419) and the client's flow layout re-points
   buttons on every layout (`Blizzard_CustomAuraContainer.lua:794-797`). `Stop`
   first, or stay alpha-only. **Confirmed.**

---

## STUDY B — Aura-row animation feasibility (the operator's core ask)

### B1. How the rows are built, and what the client does with the buttons

**Our side** (`aura_icons.lua`): two native `AuraContainer` frames created from
`CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate`
(:158-159, :973-982), one `AddAuraGroup` each — buffs `HELPFUL`/`player` with duration
bar + cooldown swipe, cap `max_duration=181`, debuffs `HARMFUL|PLAYER`/`target` with
bar, uncapped (:176-196); group options carry `maxFrameCount = min(#list, 16)`,
flow layout `{elementWidth, elementHeight, elementSpacing}`, sort by expiration, and
the crucial `initializeFrame = function(button) style_button(...) end` (:1019-1043).
`style_button` (:848-964) runs **once per button the client creates** and builds
everything we own frame-wise: size, icon texture `SetAllPoints(button)` + `SetIcon`
(:861-866), optional `Cooldown` + `SetDurationCooldown` (:867-882), border textures
(:883, :786-805), duration `FontString` + `SetDurationText` (with the low-time red
`CreateColorCurve`, threshold 4.0 s, :815-843, :884-912), stack-count `FontString`
+ `SetApplicationCount` (:913-930), and the 3 px duration `StatusBar` +
`SetDurationBar` (:931-963). Every step is individually `pcall`'d. The module reads
**zero aura data** (:18-20) and is completely inert off Forever (:80-100) — any
animation added here inherits that gate for free, which is also why synthesis §5's
cross-client verdict (audit228_synthesis §3/§5) is untouched by this lane.

**Client side** (`origin/forever`, `Interface/AddOns/Blizzard_AuraContainer/`):

- **Creation/pooling.** `AuraContainerCustomFrameProviderMixin:CreateFrame` creates
  an `AuraButton` with template `"CustomAuraButtonTemplate"` + addon's
  `templateNames`, then calls the addon's `initializeFrame` via
  `securecallfunction(self.initializeFrame, auraFrame:GetObjectTable())`
  (`Blizzard_AuraContainerFrameProviders.lua:75-80`). Buttons are created in batches
  of 10 (`FrameCreationBatchSize = 10`, `Blizzard_AuraContainerShared.lua:105`;
  batch allocated up-front at `AddAuraGroup`, `Blizzard_CustomAuraContainer.lua:293-304`
  — *"to make it harder to observe the transition between zero/non-zero auras"*).
  `AcquireFrame` pops from `availableFrames` (LIFO, `table.remove`);
  `ReleaseFrame` (`FrameProviders:115-128`) calls `ClearAuraInstance()` then `Hide()`
  **immediately**, and deliberately does *not* clear anchors (:122-123, information-leak
  avoidance). Access restrictions
  (`DenyTaintedAccessWhenAurasAreSecret`, `Shared:108`) are applied *after*
  `initializeFrame` (:82-86) and deferred to `PLAYER_ENTERING_WORLD` if not yet
  logged in (`Blizzard_AuraContainerUtil.lua:403-419`).
- **Assignment lifecycle.** New aura on a button: group manager acquires →
  `InitializeAuraGroupFrame` = `SetAuraInstance(...)` + `Show()`
  (`Blizzard_ManagedAuraContainer.lua:180-183`) → `OnAuraInstanceAssigned` →
  `ApplyAuraInstance(..., Assignment)` (`Blizzard_AuraButton.lua:133-138`,
  `Blizzard_CustomAuraButton.lua:402-404`). Refresh of the same aura:
  `UpdateAuraInstance` → `Update` mode (:406-408). Removal: `ReleaseFrame` →
  `ClearAuraInstance` (`Blizzard_AuraButton.lua:146-153`) → `OnAuraInstanceCleared`
  → `ApplyAuraInstance(nil, nil, Assignment)` (`CustomAuraButton:410-413`), then
  `Hide()`. **No state is reset on release beyond aura data/duration object** —
  alpha, scale, anchors, and our child widgets persist across reuse by design.
- **The native animation hooks (the study's central find).** The custom button
  mixin exposes, for inbound (addon) registration:
  `AddAuraAssignedAnimation(group)` / `Remove…` / `Clear…`
  (`Blizzard_CustomAuraButton.lua:314-325`),
  `AddAuraShownAnimation(group)` (:327-338), and pandemic-window variants
  `AddPandemicEnterAnimation` / `AddPandemicActiveAnimation` /
  `AddPandemicLeaveAnimation` + `AddPandemicRegion` (:256-312).
  Playback is **inside trusted client code** in `ApplyAuraInstance`:
  assigned animations are stopped on every assignment-mode pass and played only
  when an aura is present (:684-692); shown animations play on the
  hidden→shown transition and stop on hide (:694-705); pandemic enter/leave play
  on window edges (:744-752, :779-785). Registration validates that the group and
  each animation are owned by/descendant of the button, that targets are the owner
  or a descendant `Region`, then adds `SecretAspect.Alpha/VertexColor/TexCoords`
  to targets (`Blizzard_AuraContainerUtil.lua:367-401`) — i.e. the sanctioned
  secret-safe channel. No Blizzard addon in the Forever tree uses these APIs yet
  (tree-wide grep: definitions only), and Blizzard's own proven
  `CreateAnimationGroup` + `Alpha`/`Translation` pattern is at
  `Blizzard_HelpPlate.lua:52-64` (origin/forever).
- **Flow layout.** The container re-points every visible button on each layout
  pass: `element:ClearAllPoints(); element:SetPoint(secretwrap(...))`
  (`Blizzard_CustomAuraContainer.lua:794-797`); container size itself is
  secret-wrapped (:799-801) — consistent with our never-measure rule
  (`aura_icons.lua:22-27`).

### B2. Entry/exit options, ranked

**Option A — native assigned-animation on our icon child. FEASIBLE-SAFE (probe-gated).**
In `style_button`, after `SetIcon`, create one `AnimationGroup` on the button with a
single `Alpha` animation targeting the **icon texture** (our child, a descendant
Region — validation passes per `Util:378-380`), `SetFromAlpha(0)`, `SetToAlpha(1)`,
duration 0.25, smoothing OUT; register via `button:AddAuraAssignedAnimation(group)`,
all inside the existing per-step `pcall` pattern. The client stops it on clear and
replays it on the next assignment to that pooled button (`CustomAuraButton:684-692`)
— exactly "fade in when a buff/debuff appears", with **zero addon aura reads, zero
LibAnimate state on the button, and C++-driven playback** (no per-tick Lua like the
LibAnimate driver loop at `LibAnimate.lua:415-419`). Targeting the icon child rather
than the button avoids the flow-layout re-point entirely (layout moves the button;
an alpha on its texture cannot fight anchors) and avoids animating the
duration bar/text children selectively — icon-only fade is also the least noisy
read. Reuse safety is by construction: registration happens once at creation
(same lifetime as `SetIcon`), playback state is the client's, and clear stops it.
*Residual risks:* (1) whether the inbound object table exposes
`CreateAnimationGroup` under the forbidden-partition template
(`Blizzard_CustomAuraButton.xml:7-9`) — UNVERIFIED #B1; (2) alpha secret-aspect on
the icon texture (`Util:393-398`) interacting with the client's own icon binding —
in-client look check UNVERIFIED #B2; (3) `AddAuraShownAnimation` must **not** also
be registered (both would play on the same assignment tick, `CustomAuraButton:719-720`
order) — pick Assigned only. Reduced-motion: gate registration on the pref at
creation time (buttons already created keep their groups until reload — document).

**Option B — pandemic-window pulse (native). FEASIBLE-SAFE, P2.**
`AddPandemicEnterAnimation` + a looping `Alpha`/`Scale` animation on the icon plays
when the aura enters its refresh-carryover window (`GetPandemicWindow` =
last `carryOverDuration` seconds, `Util:13-28`; edges at `CustomAuraButton:779-785`).
This is the client-computed "about to fall off / refresh now" signal with no addon
reads — a strict upgrade path over our static 4 s red text curve
(`aura_icons.lua:815-843`) for long buffs (e.g. 30 s windows), while the red curve
keeps covering short auras. Cost: one more registered group per button. Keep as P2
behind Option A proving the channel.

**Option C — LibAnimate on the pooled button via an `OnShow` hook in `style_button`.**
**FEASIBLE-RISKY — do not build.** Four stacked problems: (1) script hooks on the
button are not an inbound-API surface (no `OnShow` setter in the shared mixin;
whether `HookScript` even survives the forbidden object table +
`DenyTaintedAccessWhenAurasAreSecret` post-PEW restriction, `Shared:108`, is
UNVERIFIED #B3 and likely denied precisely in the secret regime that matters);
(2) pooled-state hazard — release does not reset alpha/scale/anchors
(`FrameProviders:122-125`), so a LibAnimate tween interrupted by release leaves
stale `activeAnimations` state (`LibAnimate.lua:686`) and a captured
`originalAlpha` from a previous aura's assignment; (3) translate-bearing names fight
the flow layout's per-pass `ClearAllPoints/SetPoint` (`CustomContainer:794-797`)
and our own 0.15 s container re-anchor (`aura_icons.lua:1092-1100`); (4) alpha-only
names still `SetAlpha` from untrusted code on a frame whose aspects the client
restricts (`SetShown(secretwrap(...))`, `CustomAuraButton:698`). Every one of these
is avoided by Option A. The prior audit's blanket *"never animate Blizzard frames"*
(:47) is the policy form of this verdict.

**Option D — whole-row (container) LibAnimate fade on content change. NOT-FEASIBLE
cleanly.** There is no addon-observable content edge: active count is deliberately
unavailable (`GetAuraGroupFrameCount` returns *owned pool* size,
`CustomAuraContainer.lua:348-357`; our own resize loop already secret-skips it,
`aura_icons.lua:1048-1055`), container geometry is secret-wrapped
(`CustomContainer:799-801`), and the only edges we own are our own
`set_shown` calls (`aura_icons.lua:1069-1090`) — i.e. toggle/anchor events, not aura
arrivals. A `UNIT_AURA` registration would fire for *all* player/target auras
(tracked or not) and still couldn't identify which row changed. Fading the container
on our own show edge is possible (alpha-only, single `BOTTOM` anchor at
`aura_icons.lua:1098`) but animates the wrong event; listed P3 at best, default no.

**Exit fade — NOT-FEASIBLE (proven, answering the brief's expectation directly).**
Expiry path: client releases the button → `ClearAuraInstance()` →
`ApplyAuraInstance(nil, Assignment)` stops assigned/shown animations
(`CustomAuraButton:686,702-703`) → `ReleaseFrame` calls `Hide()` in the same call
stack (`FrameProviders:124-125`). There is no "about to clear" callback, no
delay queue, and `OnAuraInstanceCleared` is a private-mixin method inbound code
cannot override. `PandemicLeave` is *not* an exit fade — it fires at window end
while the aura is still displayed (:749-752). Nothing can delay or fade the removal
without fighting the container, and attempting it via LibAnimate on the button is
Option C's risk stack with no trigger. **The honest set is: entrance fade (A) +
existing low-time red colour curve (shipped) + optional pandemic pulse (B).**

**Pet-peeve risks, dispositioned:** flow-layout fighting — avoided by icon-child
alpha target (A/B); design-mode — aura rows are not draggable in Design Mode (zero
`aura` references in `designmode.lua`; rows follow bars via the 0.15 s maintenance
pass), and native child animations don't move anchors, so no drag conflict;
combat protected-call — registration happens inside the client's own
`securecallfunction` at button creation with our per-step `pcall`s
(`aura_icons.lua:848-963` pattern), playback is trusted client code, no protected
calls from addon Lua at aura-change time; cost at 16×2 — native groups are C++
timers, and pool creation is batched at 10/row (`Shared:105`), so worst case is a
one-time registration cost per pooled button, zero per-tick Lua.

### B3 verdict table

| Option | Verdict | Exact hook/cite |
|---|---|---|
| A. Native assigned alpha fade-in on icon | **FEASIBLE-SAFE** (probe B1/B2) | `button:AddAuraAssignedAnimation` (`CustomAuraButton.lua:314-317`), played :684-692; register in `style_button` (`aura_icons.lua:848`) |
| B. Native pandemic enter pulse | FEASIBLE-SAFE (P2) | `AddPandemicEnterAnimation` (:275-278), played :744-746; window `Util:13-28` |
| C. LibAnimate + OnShow hook on pooled button | FEASIBLE-RISKY → **reject** | no inbound hook surface; pool state `FrameProviders:115-128`; restrictions `Shared:108` |
| D. Whole-container LibAnimate on content edge | **NOT-FEASIBLE** (no observable edge) | owned-count only `CustomAuraContainer.lua:348-357`; secret size :799-801 |
| Exit fade (any mechanism) | **NOT-FEASIBLE** | same-tick stop+hide `CustomAuraButton:686,702-703` + `FrameProviders:124-125` |

---

## STUDY C — TacoTip dashboard patterns vs ours

Reference: `/home/sam/TacoTip-Gearscore-TBC/dashboard.lua` (all cites `dashboard.lua:<line>`
in this section are TacoTip's unless prefixed `ST:`/`ours`).

### C1. LibAnimate guard helpers vs ours

TacoTip has three file-local helpers (`dashboard.lua:23-61`): `animateFrame` (rawget
`Animate`, type-checks fn + `target.GetPoint` *function*, pcalls, returns
`ok and res`), `animateFrameStop` (rawget `Stop`, pcall — used on drag start,
dashboard `:1555-1558`, WhatsNew drag `:6171-6174`, and `OnHide` `:6023-6026`), and
`animateHideFrame` (IsShown guard, `fadeOutDown` 0.16 s/distance 12, callback does
`frm:Hide(); frm:SetAlpha(1)`, instant-hide fallback). Animation moments in its
dashboard: dashboard open `fadeInUp` 0.20/12 only when not already shown (:6431-6433),
tab switch alpha-only `fadeIn` 0.15 (:3011-3017, with an explicit comment that
alpha-only never re-anchors the `SetAllPoints` page), WhatsNew open `fadeInUp`
0.24/18 (:6419), WhatsNew close `fadeOutDown` 0.16/14 (:6360-6372), header-X/toggle
close via `animateHideFrame` (:1610, :6436-6442) — and **no mute/reduced-motion
switch anywhere**.

**Adoptable deltas — one real, one rejected:**
- **Adopt: a sanctioned Stop door.** Ours has no `ST:animate_frame_stop`; any future
  drag/hide takeover would force callers to touch `ST.libanimate` directly, against
  the door rule (`bench/libanimate_audit_2026-12-11.md:41`). Add
  `ST:animate_frame_stop(frame)` in `main.lua` beside the door (pcall'd `Stop`,
  nil-safe), and call it from dashboard `OnDragStart` (ours: `dashboard.lua:3160-3165`
  currently starts moving with no stop — a mid-entrance drag strands the frame at a
  translated anchor, subject to A3.2) and from hide paths. Also adopt their
  *hidden-frame guard* (tab fade skipped while hidden, `:3015`; ours is naturally
  safe in `D.show` but `select_tab` at `dashboard.lua:3261-3285` has no animation
  today — add the guard when adding the fade).
- **Reject: their exit-callback pattern.** `Hide(); SetAlpha(1)` in `onFinished`
  without `Stop` leaves the final keyframe's translate stranded (`fadeOutDown` ends
  at `translateY=-1`, `Animations.lua:807-815`); the next `Animate` captures that
  offset as the base anchor (`LibAnimate.lua:622,675-678`) — a slow drift bug
  (UNVERIFIED in-client, but structural). Our door already wraps `Stop` before the
  caller callback (`main.lua:114-115`), so our exit shape is
  `animate_frame(f, "fadeOutDown", {duration=0.16, distance=12, onFinished=function(frm) frm:Hide() end})`
  and the frame is restored before `Hide()` runs. **Ours is strictly better here; do
  not copy TacoTip's cb.**
- Neutral: their `rawget` fn-fetch and return-value propagation are equivalent to
  our pre-checks; no change needed. Their `animateFrame` does not pre-call
  `GetPoint()` (relies on pcall catching the raise) — ours is cleaner.

### C2. Section headers + descriptions

TacoTip's helper is `addSectionHeader(scrollChild, headerText, curY, tabId)`
(`dashboard.lua:3150-3186`): a 22 px full-card-width row with a translucent lime
presence band (`setSolidColor(bg, 0.10,0.15,0.10,0.55)`, :3158-3160), a 4×16 accent
pill at left (:3162-3165), header text `GameFontHighlight` lime-wrapped (:3167-3169),
and a 1 px rule from text to row right edge (:3171-3175); it registers itself in the
layout/search entry list and returns `curY-26`. Tab pages get a title + wrapped
description via `createScrollCategory` (`:3067-3087`: `GameFontNormalLarge` title,
`createWrappedText` description, then the scroll holder). **Groups do not collapse**
— there is no fold/expand control; the only "folding" is search: headers with no
matching cards are hidden and the page reflows (`:5894-5962`). Exemplary sections:
General ▸ "Combat Hiding" (:3301, pill toggle + choice row pair), "Core Behavior"
(:3331, grid pills + sliders under one header), Appearance ▸ "Typography &
Dimensions" (:4024) — construction is uniform: header, then `registerRow` cards
(42 px full-width or 54 px two-column grid pills, 8 px gaps, `:3089-3134`).

**Ours today:** per-card title+desc is already the house style
(`create_toggle_card` desc at `dashboard.lua:267-272`, slider title-only at :436ff);
section headers exist but are bare text — `begin_section` (`dashboard.lua:2221-2239`,
`GameFontNormal` FontString, −14 px gap, 2-column placer) and `ability_section`
(:2117-2166, same bare style) — 4 call sites each by grep. No tab title/description
line (tabs are sidebar-only, `D.TABS` at :40-49; page bodies start directly with
cards, e.g. Overview at :3307-3313). **Delta to adopt (S):** restyle the two existing
header helpers to TacoTip's band+pill+rule geometry in our crimson palette
(presence band = `cardActiveBg`-family tint, pill = `borderCrimson` 4×16, rule =
`borderSubtle`), keeping our placer math untouched; optionally add a one-line tab
description under the sidebar-selected page top for the 5 scroll tabs. This is a
paint change inside two helpers, not a layout rework — scroll heights are computed
from card rows (`extra_rows`, :2233), so verify the taller header (22 px + gaps vs
current text height) doesn't overlap the first card row: `begin_section` places
cards at −8 from the header bottom (:2231), so the band must be *the* header frame
anchored the same way, height absorbed in the −14 gap. In-client spacing check
UNVERIFIED #C1.

### C3. Sliders with progress-bar fill, pill toggles, and the control census

TacoTip's slider is `createDashboardSlider` (`dashboard.lua:2443-2695`): a 48 px
card (`title` + `desc` left), a 166×14 track frame at right containing a **`StatusBar`
fill** (`fillBar:SetMinMaxValues(min,max)`, `SetValue` drives width natively,
:2487-2492, :2531) with a 2 px gloss strip (:2494-2499) and a 3×16 cap cursor
positioned by fraction (:2501-2504, :2532-2538), plus a 62×22 numeric `EditBox`
value box (:2468-2478). Mouse handling: drag via `OnUpdate` cursor tracking
(:2591-2614), wheel step (Shift = 5×, :2615-2619), right-click reset to
`defaultVal` (:2593-2596), typed entry with sanitising parse (:2634-2646), a
modified-from-default dot (:2451-2456, :2542-2548), hover border/cap highlight
(:2574-2590), disabled state with reason tooltip (:2671-2689). Its pill toggle
(`createPillToggle`, :2290-2434; grid variant :2439-2441) is a 42×20 pill + 14×14
knob texture animated by a **native** `AnimationGroup` `Translation` (0.12 s,
smoothing OUT, :2328-2365) — explicitly *not* LibAnimate — with badge/disabled/
search-text support.

**Ours today** (`dashboard.lua:436-520`, `create_slider_card`): a native `Slider`
frame with a **manual fill texture** whose width we compute as
`track_w * frac` with `track_w = w-26` from the constructor width (:478-484) —
functionally a progress-bar slider already, crimson fill, white thumb, value as a
read-only FontString formatted by `unit_fmt`, snapping in `OnValueChanged`
(:488-497), tooltip only. No desc line, no numeric entry, no wheel, no reset, no
modified dot; the manual width is a latent bug if a card is ever resized after
construction (it isn't today — cards are fixed-width at build). Toggles are
`create_toggle_card` (:251-304: 11×11 indicator square + ON/OFF text, whole-card
click) and `create_ability_toggle_card` (:366-434, icon variant); choices are
`create_cycle_card` (:605-660, click-to-cycle).

Static census (grep call-lines, definitions excluded): **Ours** — slider cards 33,
toggle cards 8 + ability 1 (loop-built, so runtime counts are far higher),
cycle cards 12, colour swatches 5. **TacoTip** — grid pills 43 + full pills 3,
sliders 11, segmented choice rows 3, picker rows 5, flat action cards 55. The
operator ask ("adopt progress-bar sliders") is therefore **mostly already shipped**;
the honest delta list, ranked: (1) **StatusBar fill** replacing manual width math
(removes the `w-26` assumption; S, inside `create_slider_card` only — keep the
`Slider` frame + thumb for drag); (2) **inline numeric EditBox** replacing the
read-only value FontString (M: focus/parse/commit + `Sync()` interplay with our
`_syncing` guard at :486-497); (3) wheel stepping + right-click reset (S each,
need a `defaultVal` parameter threaded through the 33 call sites or read from
getters' fallback — the `style_slider`/`tune_slider` wrappers at :1328ff/:2270ff
already carry `fallback`, so reset = setter(fallback) is nearly free there);
(4) modified dot (S, needs same default plumbing). Pill toggles: **recommend
against** replacing our toggle cards wholesale — ours carry desc+tooltip+ON/OFF
text and ability-icon variants that pills lack; if adopted, adopt only the knob
slide as a native AnimationGroup on a new `create_pill_toggle_card` for the
*Overview-style* simple booleans later (P3). TacoTip's segmented choice row
(`createFlatChoiceRow`, :2697ff) is a nicer replacement for `create_cycle_card`
for 2–4-option settings (combo-point style pickers are the obvious first users) —
P2 candidate, not required by the operator ask.

### C4. What's New popup — full anatomy and SwedgeTimer mapping

TacoTip's popup (`dashboard.lua:6033-6443`, outside `createDashboard`):

- **Data:** file-scope `WHATS_NEW_RELEASES` table (:6034-6155), newest first;
  per release `{version, date, headline, summary, items[ {tag, title, desc} ]}`
  (5 releases shipped, 1.1.6–1.2.0). Tags colour-map `NEW/UI-UX/FIX/PERF` (:6257-6262).
- **Construction:** lazy singleton `createWhatsNewPopup()` (:6157-6394) — 660×540
  named frame `TacoTipWhatsNewFrame`, `FULLSCREEN_DIALOG` strata, movable/
  clamped, drag-start stops animation (:6171-6174), **`UISpecialFrames` insert**
  (:6188-6190, Esc closes), 64 px header with glow strip/logo/title/subtitle/X
  (:6192-6222), version-chip strip (:6224-6231, :6321-6331), hero summary card
  (:6233-6248), scrollable item cards reusing pooled card frames per index
  (:6256-6319 on the shared `createDashboardScrollPage`, :125-261ff), footer with
  auto-show checkbox (:6340-6356), Got It (:6374-6377), Open Dashboard (:6379-6385).
- **Gate:** `TT:ShowWhatsNewPopup(force)` (:6400-6421) — non-force returns false
  when `show_whats_new == false` or `last_seen_changelog == addOnVersion`;
  otherwise stamps `last_seen_changelog = addOnVersion` **before** showing
  (:6412-6414), renders release 1, `SetAlpha(1)`, `Show()`, `fadeInUp` 0.24/18.
- **Trigger:** login path in TacoTip `main.lua:7736-7748` — if
  `last_seen_changelog ~= addOnVersion` and `show_whats_new ~= false`,
  `C_Timer.After(2.0, …)` and **drop silently if `InCombatLockdown()`** (next
  login retries since the stamp only happens on show); slash `/tt changelog`
  forces (`options.lua:562-564`, pcall'd).
- **Setting:** `show_whats_new` pill in General ▸ Core Behavior
  (`dashboard.lua:3360-3366`, default on via `~= false`), mirrored by the popup's
  own footer checkbox writing the same key (:6351-6356).
- **Footer entry:** "What's New" button in the dashboard footer beside Reset
  (`dashboard.lua:2164-2169`) calling `ShowWhatsNewPopup(true)`.

**SwedgeTimer mapping:**

| TacoTip element | SwedgeTimer equivalent / home |
|---|---|
| `WHATS_NEW_RELEASES` (:6034) | **New pure-data module `whats_new.lua`** (`st.whats_new = { releases = {...} }`), modelled on `twist.lua`/`weave.lua` (WoW-free, offline-testable). **Runtime parse of `CHANGELOG.md` is impossible** — WoW addons have no file IO; the .md (1794 lines, per-version sections) stays the human mirror and the release checklist syncs both. Add `whats_new.lua` to `SwedgeTimer.toc` before `dashboard.lua` (toc_check pins coverage). |
| `createWhatsNewPopup` (:6157) | New section in `dashboard.lua` (builder + pooled item cards), reusing our flat paint helpers (`paint_flat_box` :131-176, `create_action_btn` :228-249, `create_scroll_page` :678-703) and crimson theme (`DASH_THEME` :20-37). Named frame `SwedgeTimerWhatsNewFrame`, `FULLSCREEN_DIALOG`, `UISpecialFrames` insert exactly like our dashboard (`dashboard.lua:3169-3172`). |
| `last_seen_changelog` key | AceDB profile top-level (add to `ST.defaults.profile`, `config.lua:41-48` area): `last_seen_changelog = nil` (absent = unseen) + `show_whats_new` absent=nil=on (house nil-safe `~= false` read; **never plain-index through the `**` metatable trap** — top-level profile keys are safe, but read via `rawget` per house discipline, cf. `main.lua:339-341`). Scope note: profile-scoped ⇒ once per profile/character; account-wide would need `db.global` — operator decision, recommend profile (matches every other SwedgeTimer pref). |
| Version source `addOnVersion` | `ST.addon_version` (`main.lua:10`, `:5` = "2.2.7"); popup selects the release whose `version` matches, falls back to entry 1. Bump discipline already exists (toc + `main.lua` version together, AGENTS.md). |
| Login trigger (`main.lua:7736ff` TacoTip) | `ST:PLAYER_ENTERING_WORLD` (`main.lua:2222ff`) — schedule `C_Timer.After(2, …)` once per session (latch like `*_world_retry_used` at :2240-2265), skip/defer under `InCombatLockdown()`, **improve on TacoTip**: retry once on `PLAYER_REGEN_ENABLED` instead of dropping to next login. Then pcall a `D.show_whats_new(ST, force)` mirroring `TT:ShowWhatsNewPopup`. |
| Footer button (:2164) | Our footer (`dashboard.lua:3202-3242`: Design/Practice/Lock left, All Settings right) — add "What's New" left of All Settings; also `/st whatsnew` slash (our slash handling lives in `main.lua`). |
| Setting toggle (:3360) | Overview tab card via existing `create_toggle_card` (no pill needed) writing `show_whats_new`, + popup footer checkbox mirroring it, exactly TacoTip's dual surface. |
| Entrance/exit (:6419, :6360) | Through **our** door: `fadeInUp` {0.24, distance=18} on show; `fadeOutDown` {0.16, distance=14, onFinished=Hide} on close — with Stop-restore semantics (C1 rejection above). Drag-start calls the new `ST:animate_frame_stop`. |
| Version chips / hero / item cards (:6224-6319) | Port 1:1 in structure; tag colours remapped to our palette (`NEW` ember, `FIX` emerald, `UI/UX` crimson). Keep ≤5 releases in the table (trim oldest at each release — TacoTip carries 5). |

### C5. Other TacoTip animation moments worth adopting

Complete inventory of its dashboard animations (grep-verified): (1) pill-knob native
`Translation` slide 0.12 s (:2328-2365) — the *only* native AnimationGroup use;
(2) LibAnimate: dashboard open `fadeInUp` (:6432), dashboard close `fadeOutDown`
(:46-61), tab `fadeIn` (:3016), WhatsNew open/close (:6419, :6361); (3) everything
else is **instant colour swaps on hover** (`SetFlatColors` on `OnEnter/OnLeave`,
e.g. :2369-2388) — no hover tweens, no modal scale-ins, no queued sequences.
Adoption ranking for ours: tab crossfade (alpha-only, ours `select_tab`
`dashboard.lua:3261-3285`, hidden-guard needed) and dashboard exit fade are the
prior audit's P1 items already (`bench/libanimate_audit_2026-12-11.md:54-64`) —
TacoTip independently validates exactly those two shapes/durations. The pill-knob
slide is P3 polish only (C3). **Nothing else in TacoTip's animation set is worth
importing** — in particular not its exit-callback pattern (C1) and not instant
hover in place of our existing tooltip+colour hover (`attach_tooltip`,
`dashboard.lua:203-218`, which is richer).

---

## Ranked build plan (three lanes, orchestrator-validated)

Constraints honoured throughout: `ST:animate_frame` is the only LibAnimate door
(+ new Stop door); aura lane inherits the Forever-only gate and reads zero aura
data; new toggles ship nil-safe (`== false` hides/off, nil = house default);
every new offline check gets a mutation proof on `/tmp` copies (AGENTS.md).

### Lane (i) — aura-row animations

| # | Pri | Size | Item | Files / hooks | Risks |
|---|---|---|---|---|---|
| i1 | **P1** | S | Native assigned fade-in: in `style_button` after `SetIcon` (:861-866), pcall-block creating `button:CreateAnimationGroup()` + `Alpha` on the icon texture (0→1, 0.25 s, smoothing OUT), `button:AddAuraAssignedAnimation(group)`; gate on new key `aura_icons_animation` (nil = on; read via existing `class_db` option helpers beside `A.DEFAULTS` :113-120, dashboard toggle beside aura toggles `dashboard.lua:1812-1820`). Offline pin in `tests/aura_icons_state.lua` with mock button recording the registration; mutation-proof (remove registration → pin fails). | `aura_icons.lua` only (+ dashboard toggle + test) | Probes B1/B2 must pass in-client first; if `CreateAnimationGroup` is absent on the inbound table, lane stops (no fallback to Option C). |
| i2 | P2 | S | Pandemic enter pulse: second group, looping alpha pulse on icon via `AddPandemicEnterAnimation`, same registration site/gate. | `aura_icons.lua`, test | Scale/looping animation API details UNVERIFIED #B4; visual noise — default the pulse subtle or ship behind i1's gate only. |
| i3 | P3 | S | Container fade on our own `set_shown` edge (alpha-only `fadeIn` 0.2 on the row container when toggled on) — only if operator wants row-level cosmetics; content edges remain impossible (B2-D). | `aura_icons.lua:1069-1090` | Animates toggles, not auras; may read as lag on anchor moves (0.15 s pass). Default: skip unless asked. |

Explicitly **not built**: LibAnimate on pooled buttons (C), exit fade (proven
impossible), per-button `pulse` on proc edges (prior-audit P2, superseded — no
observable edge; i1/i2 are its replacement).

### Lane (ii) — dashboard styling + animation upgrade

| # | Pri | Size | Item | Files / hooks | Risks |
|---|---|---|---|---|---|
| ii1 | **P1** | S | Reduced-motion gate: new profile key `animate_ui` (nil = on) read inside `ST:animate_frame` (`main.lua:100-106`, lazy pcall'd profile read, absent db = animate); dashboard toggle on Overview via `create_toggle_card`. This is the prior audit's P1 prerequisite (`bench/libanimate_audit_2026-12-11.md:62-64`), still absent (grep: no `animate_ui` anywhere). | `main.lua`, `config.lua` (default comment), `dashboard.lua` | Early-init calls before db exists must animate-or-not safely — default animate only pre-db (no dashboard exists then anyway). Mutation-proof the gate in `tests/dashboard_state.lua`-adjacent suite. |
| ii2 | **P1** | S | `ST:animate_frame_stop(frame)` door + call from dashboard `OnDragStart` (`dashboard.lua:3160-3162`) and popup drag (lane iii). Adopted from TacoTip `animateFrameStop` (:36-41) into our door discipline. | `main.lua`, `dashboard.lua` | None structural; pin nil-lib/no-op behaviour. |
| ii3 | **P1** | S | Dashboard exit fade: rework `D.hide`/`D.toggle` (`dashboard.lua:3724-3737`) + header X (`:3197-3200`) to `fadeOutDown` 0.16/12 with `onFinished=Hide` through our door (Stop-restore makes TacoTip's `SetAlpha(1)` unnecessary); fall back to instant `Hide()` when the door returns false; hidden-frame guard. Prior-audit P1, TacoTip-validated shape (C1/C5). | `dashboard.lua` | Double-toggle race (close during entrance) — Stop door (ii2) + door's stop-existing semantics (`LibAnimate.lua:604-606`) cover it; test with mock lib. |
| ii4 | **P1** | S | Tab crossfade: in `select_tab` (`dashboard.lua:3261-3285`) after `page:Show()`, alpha-only `fadeIn` 0.15 on the incoming page, skipped when dashboard hidden (TacoTip :3011-3017 pattern). Pages are `SetAllPoints` (`:680`, :3301) — alpha-only is the safe class (A2/A3.2). | `dashboard.lua` | Scroll pages reset scroll at :3266-3268 before fade — order matters, fade last. |
| ii5 | P2 | S | Header restyle: band+pill+rule geometry inside `begin_section` (:2221-2239) and `ability_section` (:2117-2119) only; crimson palette; placer offsets unchanged. Optional tab description line (TacoTip `createScrollCategory` :3067-3087 shape) on scroll tabs. | `dashboard.lua` | Header height change vs −14/−8 gaps — spacing probe C1; overview/non-scroll pages unaffected. |
| ii6 | P2 | S–M | Slider upgrades in `create_slider_card` (:436-520): (a) StatusBar fill replacing manual `w-26` width (S); (b) wheel step (S); (c) right-click reset via wrapper `fallback` (S); (d) inline numeric EditBox (M — do last, needs `_syncing`-guard care at :486-497). | `dashboard.lua`, `tests/dashboard_state.lua` | (d) is the only invasive one: EditBox focus vs slider drag fights; TacoTip's HasFocus guard (:2539-2541) is the pattern. |
| ii7 | P3 | M | Segmented choice row replacing `create_cycle_card` for 2–4-option settings (TacoTip `createFlatChoiceRow` :2697ff), starting with combo-point style. Pill-toggle cards only if a knob-slide is explicitly wanted. | `dashboard.lua` | Widget proliferation; cycle cards work today — cosmetic gain only. |

### Lane (iii) — What's New popup

| # | Pri | Size | Item | Files / hooks | Risks |
|---|---|---|---|---|---|
| iii1 | **P1** | M | Data module `whats_new.lua`: `st.whats_new.releases` (newest first, `{version,date,headline,summary,items[{tag,title,desc}]}`), seeded with a 2.2.8 entry at release time; toc line before `dashboard.lua`; offline pin (first entry version shape, tags within palette set) in a new `tests/whatsnew_state.lua` + toc_check coverage. Runtime `.md` parse explicitly rejected (no file IO in WoW). | `whats_new.lua` (new), `SwedgeTimer.toc`, test | Release-discipline risk: table↔CHANGELOG.md↔version drift — pin by asserting releases[1].version == `ST.addon_version` in the *release* gate only (test fixture carries its own version), documented in the module header. |
| iii2 | **P1** | M | Popup builder + `D.show_whats_new(ST, force)` in `dashboard.lua`: named frame, `FULLSCREEN_DIALOG`, `UISpecialFrames`, header/version-chips/hero/pooled scroll cards/footer (auto-show checkbox, Got It, Open Dashboard), entrance `fadeInUp` 0.24/18 and exit `fadeOutDown` 0.16/14+Hide through our door, drag-stop via ii2. Structure ported from TacoTip :6157-6394 with our paint helpers/theme. | `dashboard.lua` | `FULLSCREEN_DIALOG` strata vs dashboard `DIALOG` (:3151) ordering; Esc closes topmost special frame first — verify popup-over-dashboard order in-client (#C2). |
| iii3 | **P1** | S | Gate + trigger: profile keys `last_seen_changelog` (nil) + `show_whats_new` (nil=on) in `config.lua` defaults; stamp-before-show (TacoTip :6412-6414 semantics); trigger from `ST:PLAYER_ENTERING_WORLD` (`main.lua:2222ff`) via `C_Timer.After(2)` + once-per-session latch + combat deferral to `PLAYER_REGEN_ENABLED` (improvement over TacoTip's drop); `/st whatsnew` force path; footer "What's New" button (`dashboard.lua:3242` area) + Overview toggle card. | `config.lua`, `main.lua`, `dashboard.lua` | Profile-vs-global scope decision (C4); `**`-trap-safe reads (`rawget`); never show twice in one session (latch). |
| iii4 | P2 | S | Practice-result / HUD combat-enter fades from the prior audit P1 list (`bench/libanimate_audit_2026-12-11.md:57-61`) — unchanged, still valid, independent of this study; only build if lane time remains, after ii1 gate exists. | `practice_ui.lua`, HUD container | Prior-audit risks stand (container-only, never bars). |

**Sequencing:** ii1+ii2 (gate + stop door) precede ii3/ii4/iii2 animations.
Lane i1 is independent of lane ii except sharing the `animate_ui` pref read
(i1 gates at registration; ii1 gates at call time — document the reload caveat
for i1). Lane iii3 trigger depends on iii1 data + iii2 builder existing.

---

## UNVERIFIED — closing probes (in-client; offline study cannot settle)

### Aura lane
- **B1.** Inbound object table exposes `CreateAnimationGroup` and
  `AddAuraAssignedAnimation` on the button handed to `initializeFrame`:
  `/run` a scratch registration in `style_button` (pcall'd, diag-counted) on
  Forever; success = no error counted + icon fades on next buff gain.
- **B2.** Alpha animation on the icon texture coexists with the client's icon
  binding (no texture-aspect fight, no invisible-icon edge): gain/expire a
  tracked buff in and out of combat; check expire mid-fade (0.25 s window)
  hides cleanly, and pooled reuse for a *different* spell replays correctly.
- **B3.** `HookScript("OnShow")` behaviour on inbound button (only relevant if
  Option C were ever revisited — currently rejected regardless).
- **B4.** Looping `Scale`/`Alpha` pandemic animation API (`SetFromVector`-family
  names) + `SetToFinalAlpha` semantics on a client-played group: build-card
  probe per `Blizzard_APIDocumentationGenerated` Animations docs on
  origin/forever, then in-client pulse look.
- **B5.** Registration cost when the pool grows past batch 10 mid-combat
  (creation inside `securecallfunction` during combat aura updates): watch
  for taint/errors in a `/st diag` session with >10 simultaneous tracked
  auras.

### Dashboard / What's New lane
- **C1.** Restyled section header (22 px band) spacing against the
  `begin_section` placer (−14 header gap, −8 first-card gap,
  `dashboard.lua:2221-2239`): visual check on HUD & Auras + Bars tabs.
- **C2.** Popup strata/Esc order over the dashboard (`FULLSCREEN_DIALOG` vs
  `DIALOG`, `dashboard.lua:3151`): Esc closes popup first, dashboard second;
  popup over dashboard readable at 981+ frame levels.
- **C3.** TacoTip drift hypothesis (C1): open/close its dashboard repeatedly
  and watch for positional drift — evidence only; our door is immune by
  construction either way.
- **C4.** `C_Timer.After(2)` login trigger on Forever vs classic clients
  (both support it; verify popup doesn't fire during loading-screen edge or
  before AceDB profile is readable — gate on `self.db.profile` presence).
- **C5.** LibAnimate newer-copy-wins behaviour with our Stop-wrap door
  (prior audit :97-99): if another addon registers a newer `LibAnimate`,
  our door must still restore correctly — in-client check with TacoTip
  loaded alongside (both silent-load the same lib).

*Method: every line cite above was read in the cited file at study time;
catalogue counts parsed with a script from `Animations.lua` (77 = 36/31/10);
control census by grep call-lines excluding definitions. No product file was
modified; the only write is this bench file.*
