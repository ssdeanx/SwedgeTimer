# Aura-row entry animation BUILD — 2.2.8 (2026-12-13)

BUILD lane `aura-anim-build` (sole writer: `aura_icons.lua` +
`tests/aura_icons_state.lua`). Spec: `bench/audit228_libanimate_taco_2026-12-13.md`
Study B lane (i1), under guardrails of `bench/libanimate_audit_2026-12-11.md`.
Orchestrator is validation owner (diff + full harness + checkpoint commit) —
**no full `run.sh` was run by this lane** (focused suites only, per brief).

## Verdict shipped

Client-native entry fade only: `button:AddAuraAssignedAnimation(group)` with one
`Alpha` animation (0→1, **0.25 s**, smoothing **OUT**) targeting **our icon
texture child only**, registered in `style_button` after `SetIcon`. The client
plays it on assignment (origin/forever `Blizzard_CustomAuraButton.lua`
`ApplyAuraAssignmentAnimations`: stopped on every Assignment pass, played only
when `auraData ~= nil`). **No exit fade** (proven impossible, Study B: release
stops + hides in the same tick). **No LibAnimate call touches a client button**
(`ST:animate_frame` remains the only LibAnimate door, unchanged). Zero aura-data
reads introduced; the section-3 source pins (`UnitAura`/`C_UnitAuras`/`AuraData`
absent) still pass.

## Study-shape fidelity (lane i1, item i1 of the ranked plan)

| Study i1 element | Shipped shape | Evidence |
|---|---|---|
| In `style_button` after `SetIcon` (:861-866 then) | Icon capture (`icon_texture`/`icon_bound`) threaded out of the existing pcall block; registration runs only when `SetIcon` succeeded | `aura_icons.lua:959-974` |
| `button:CreateAnimationGroup()` + `Alpha` on the icon texture, `SetFromAlpha(0)`, `SetToAlpha(1)`, 0.25 s, smoothing OUT | Exactly that, plus `SetTarget(icon)` (SimpleAnim API in origin/forever `SimpleAnimAPIDocumentation.lua:407`; target rejected ⇒ abort) before the alpha/duration/smoothing setters | `aura_icons.lua:905-941` (`register_entry_animation`); constants `:178-181` |
| `button:AddAuraAssignedAnimation(group)` | Same call, last step inside the one pcall (half-configured groups never register) | `aura_icons.lua:934` |
| Inside existing per-step `pcall` pattern | One pcall around create+configure+register; clear-first in its own best-effort pcall; failure ⇒ silent no-animation, styling continues | `:921-922`, `:925-937` |
| Probe-gated (`CreateAnimationGroup`/`AddAuraAssignedAnimation` exposure UNVERIFIED #B1) | `type(...) == "function"` probe on **both** surfaces *before* any creation; absent probe ⇒ zero creations, styling completes | `:915-917` |
| Idempotence (study: registration once at creation, same lifetime as `SetIcon`) | Per-button weak-key flag `A.state.entry_animations[button]` (`:240`) **plus** clear-first via `ClearAuraAssignedAnimations` when offered (`:921-923`); re-style of a pooled button registers nothing more | `:909-911`, tests below |
| Reduced-motion gate | **Deviation mandated by orchestrator brief, noted:** study i1 named a module key `aura_icons_animation`; the brief supersedes it with the shared profile key **`animate_ui`** (the same key the dashboard lane shipped in `ST:animate_ui_enabled`, `main.lua:100-107`, default `true` in `config.lua:59`). Read nil-safe (absent db/profile animates; `rawget` avoids the AceDB `**` junk-key trap) at registration time only. Buttons created while off stay unanimated, and groups registered while on keep playing, until reload — the study's documented creation-time caveat | `A.ui_animation_enabled` `aura_icons.lua:637-646` |
| Inherits Forever-only module gate (classic inert) | Registration is reachable only from `style_button`, itself only via the native containers the module gate (`aura_icons.lua:80-100`) makes unreachable off Forever | module gate unchanged |
| Do NOT also register `AddAuraShownAnimation` (study risk 3) | Not registered anywhere (grep: only `AddAuraAssignedAnimation` in the module) | — |

Latency/secret notes: no container geometry is measured, no secret value is
touched, registration happens inside the client's own `securecallfunction` at
button creation; playback is trusted client code. Mock-recorded args pin the
curve (see tests) — real-client behaviour remains UNVERIFIED (below).

## Pandemic disposition — DEFERRED (explicit, per brief item 3)

Study B option B (`AddPandemicEnterAnimation` looping pulse) is ranked **P2,
behind Option A proving the channel**, and its exact API surface is study
UNVERIFIED #B4 (looping `Scale`/`Alpha` setter names + `SetToFinalAlpha`
semantics on a client-played group). The study specifies no exact safe shape
for lane i2 beyond "looping alpha pulse", so per brief item 3 nothing was
invented: **no pandemic registration shipped**. `AddPandemicLeaveAnimation` is
in any case not an exit fade (fires at window end while the aura still shows,
Study B). Revisit only after B1/B2 pass in-client.

## Tests (mutation-proof, `/tmp/opencode/aura_anim_mut/*` copies)

Harness: `new_button` gains an opt-in animation surface (two independent flags
`anim_create_group` / `anim_register`, so each probe half is pinnable; legacy
probeless buttons remain the default for all pre-existing sections), a
counting/recording mock AnimationGroup (`CreateAnimation("Alpha")` records
kind/target/from/to/duration/smoothing), and `opts.animate_ui` seeding
of the mock profile. New section **15** (`tests/aura_icons_state.lua:2071+`):

- capable boot (animate_ui absent): 4 pooled buttons × (1 create, 1 clear-first,
  1 register, registered group == created group, 1 Alpha, target == icon child
  and ~= button root, 0→1, recorded duration exactly 0.25 and ≤0.3, OUT);
- re-style of a pooled button twice: still 1 create / 1 register / 1 clear;
- `animate_ui == false`: 0 creates / 0 registers, icon + duration text still bound;
- `animate_ui == true`: registers (nil == true contract);
- no-register probe (create offered): **0 creates** (probe precedes creation);
- no-create probe (register offered): 0 registers, styling completes;
- fully probeless legacy buttons: styled, nothing assigned;
- raising `CreateAnimationGroup`: swallowed, 0 registers, later steps (duration
  bar) still run;
- raising `SetIcon`: no group created, failure never escapes the callback.

| Run | Result |
|---|---|
| `lua5.1 tests/aura_icons_state.lua` (pristine repo) | **1323 checks, 0 failures**, exit 0 |
| `lua5.1 tests/stance_icon_state.lua` (module-neighbour guard) | **PASS (283 checks)**, exit 0 |
| `luacheck aura_icons.lua tests/aura_icons_state.lua` | **0 warnings / 0 errors** (brief required aura_icons.lua; test file checked too) |
| `luac5.1 -p aura_icons.lua` | clean |
| Pristine `/tmp/opencode/aura_anim_mut/pristine` copy suite | 1323 / 0, exit 0 |

Mutations (each on its own copy under `/tmp/opencode/aura_anim_mut/<name>`,
suite re-run there; every one FAILs with exit 1):

| Mutation | Change | Result |
|---|---|---|
| M1 registration removed | `button:AddAuraAssignedAnimation(group)` line deleted | 1323 checks, **18 failures**, exit 1 |
| M2 probe-gate removed | both-surface type-check block deleted | 1323 checks, **4 failures**, exit 1 — no-register buttons now create a group (`got 1, want 0` ×4) before the pcall-swallowed nil register call; this is the pin that keeps the probe load-bearing |
| M3 reduced-motion inverted | `rawget(profile,"animate_ui") ~= false` → `== false` | 1291 checks, **51 failures**, exit 1 (nil/true stop animating, false starts) |
| M4 duration drift (bonus) | `ENTRY_ANIMATION_DURATION 0.25 → 0.5` | 1323 checks, **10 failures**, exit 1 |

## UNVERIFIED carried forward (from study §B — in-client probes, unchanged)

- **B1.** Inbound object table exposes `CreateAnimationGroup` +
  `AddAuraAssignedAnimation` on the button handed to `initializeFrame`
  (Forever `/run` scratch registration; success = no error + icon fades on next
  buff gain). If absent, this lane stops by design — no Option C fallback.
- **B2.** Alpha animation on the icon texture coexists with the client's icon
  binding (no texture-aspect fight / invisible-icon edge); expire mid-fade
  (0.25 s window) hides cleanly; pooled reuse for a different spell replays.
- **B5.** Registration cost when the pool grows past batch 10 mid-combat
  (creation inside `securecallfunction` during combat aura updates; `/st diag`
  session with >10 simultaneous tracked auras).
- **B4.** Pandemic pulse API details — blocks the deferred P2 only.
- **B3.** `HookScript("OnShow")` behaviour — only relevant to rejected Option C.

## Scope compliance

Edited only `aura_icons.lua` (my hunks: constants `:173-181`, state flag `:238-240`,
`profile_table`/`A.ui_animation_enabled` `:614-646`, `register_entry_animation`
`:892-941`, `style_button` icon thread `:959-974`) and
`tests/aura_icons_state.lua` (mock surface, harness opts, header item 12,
section 15). `main.lua`/`config*`/`Libs/`/`*.toc`/`tests/run.sh` untouched by
this lane (the `animate_ui` default + `ST:animate_ui_enabled` cited above are
the dashboard lane's parallel work, read-only here). No git operations.
Pre-existing parallel-lane working-tree changes in both owned files were
preserved. Full harness + checkpoint commit remain with the orchestrator.
