# Aura-row expiring-border glow — feasibility study (2026-12-13)

READ-ONLY feasibility study (no product edits). Operator ask: buff/debuff icons
get a **class-colour border glow when about to expire in the last ~4 s**,
"similar to the hunter hawk aura". Orchestrator is validation owner.
Extends `bench/audit228_libanimate_taco_2026-12-13.md` Study B (native
AnimationGroup hooks incl. the pandemic family, B2 options A/B) — that
study's B verdicts stand; this file answers the *border + threshold*
question it deferred ("pandemic-window pulse … P2", Study B lane i2).

Sources (all read at study time): `aura_icons.lua` (full style path),
`class_tools_hud.lua` + `utility_hud.lua` (hawk mechanism), `compat.lua`
(class colour), `power_bar.lua`, `main.lua` (cast dispatch), desks/journal.md
tail (wave-2 close: "B1/B2/B5 aura anim in-client" still open), and
`origin/forever` (1.60.1, `e52e9b10a`) `Blizzard_AuraContainer/*` +
generated API docs via `git show`/`git grep`. Nothing here is in-client
verified; every runtime claim offline evidence cannot settle is listed
under UNVERIFIED with its closing probe.

## Verdict summary

| Question | Verdict |
|---|---|
| Exact spec: class-colour border, **absolute last 4 s**, every expiring aura | **NOT-FEASIBLE safely as stated.** No native sink maps "remaining ≤ 4 s" onto a border texture, and the inbound surface exposes no spell id / duration / assignment edge to drive one from Lua without reading aura data (Q1–Q3). |
| Native pandemic border (`AddPandemicRegion`) | **FEASIBLE-SAFE, wrong threshold semantics.** Client shows registered regions in the aura's refresh-carry-over window (per-spell, client-computed; typically a fraction of duration, sometimes none). Zero aura reads, zero per-tick Lua, reuse-safe by construction. This is a "refresh now" signal, not a "dies in 4 s" signal. |
| Existing ≤4 s colour curve | **Absolute-4 s semantics exist — but only for the duration *text*, and the shipped options shape does not match the branch API** (likely silently inert; see Q4c — a P1 fix in its own right). Text can be recoloured to class colour at ≤4 s; a border cannot be hung off this curve. |
| Hawk-style own-clock border | **Does not generalise.** Hawk works because we timestamp one cast we own onto one dedicated addon-owned slot. Pool buttons are client-owned, expiration-sorted, and identity-free inbound (Q3). |

**Recommended build shape (ranked, §Build shape):** (1) fix the curve
options shape and recolour the ≤4 s text points to class colour — exact
absolute-4 s semantics, secret-safe; (2) pandemic-region border in class
colour — refresh-window semantics, secret-safe; (3) optional pandemic
pulse behind the same gate. Explicitly not: own-clock tracking, LibAnimate
on pooled buttons, any `auraData` read.

---

## 0. What exists today (verified lines)

### 0.1 `aura_icons.lua` — `style_button` + rows

- Module gate: `client_can_have_aura_rows()` refuses unless
  `st.family == "FOREVER"` plus `C_AuraContainerUtil` /
  `AuraContainerSortMethod` / `AuraContainerSortDirection` globals
  (`aura_icons.lua:80-100`). Off-Forever the module is completely inert
  (:4-6) — anything added inside `style_button` inherits this gate.
- Rows: `A.ROWS` buffs (`HELPFUL`/`player`, bar+cooldown,
  `max_duration=181`) and debuffs (`HARMFUL|PLAYER`/`target`, bar, uncapped)
  (`aura_icons.lua:185-205`); `group_options` passes
  `initializeFrame = function(button) style_button(...) end`, sort by
  expiration (`aura_icons.lua:1127-1151`).
- `style_button(button, with_bar, with_cooldown)` (`aura_icons.lua:945-1072`)
  runs **once per button the client creates** and builds everything we own:
  size (bail-out on failure, :951-957); icon texture `SetAllPoints` +
  `SetIcon` (:960-967); optional `Cooldown` + `SetDurationCooldown`
  (:975-990); static 1 px border via `add_border` (:991, def :833-852,
  colour `A.BORDER_COLOR` :162); duration `FontString` +
  `SetDurationText` (:992-1020); stack-count FontString (:1021-1038);
  3 px duration `StatusBar` + `SetDurationBar` (:1039-1071). Every step
  individually `pcall`'d. Entry fade already shipped here
  (`register_entry_animation`, :905-940, called :972-974) — the precedent
  for probe-gated per-button registration with a weak-key idempotence table
  (`A.state.entry_animations`, :238-240).
- Design law of the module: **reads zero aura data** (:18-20); never
  measures a container because container geometry is secret-wrapped
  (:22-27). Any glow design must respect both, or explicitly break them
  with evidence. Q2 shows the evidence does not exist.
- Low-time curve: `A.LOW_DURATION_THRESHOLD = 4.0` (`aura_icons.lua:168`);
  `duration_color_curve()` (:862-890) builds a `C_CurveUtil` colour curve
  over `Enum.DurationTextBindingProperty.RemainingDuration` — red
  `(1.0, 0.25, 0.25, 1.0)` at 0.0–4.0 s, white above 4.01 s (:877-880) —
  and hands it to `SetDurationText` at :1008-1013. **But the options shape
  is wrong vs the branch API** (Q4c): shipped keys are flat
  `{colorCurve=, colorBindingProperty=}` (:1011-1012); `origin/forever`
  expects `{textColor={curve=, property=}}`
  (`Blizzard_CustomAuraButton.lua:206`, docs below). The call is
  pcall'd with a plain-`SetDurationText` fallback (:1014-1016), so the
  expected failure mode is silent: text stays the manually-set white
  (:998) and the red ≤4 s curve never applies. The reference addon used
  the `textColor` shape (`bench/aura_row_reference_2026-11-08.md:103-104`).

### 0.2 The hunter hawk — two different things; only one is alive

The operator's "hunter hawk aura" needs disambiguating, because the aura-row
half is dead and the live half is not a ≤4 s glow:

1. **Utility HUD Summon Hawk slot (live).** `utility_hud.lua` paints the
   `summon_hawk` slot with a **3 px border while hawks are active**:
   green `{0.25, 0.85, 0.35, 0.95}` at 1 hawk, gold at 2
   (`utility_hud.lua:1165-1166`, applied :1316-1317 via
   `layout_icon_borders(icon, 3)` :953-988 + `set_border_color` :1168-1180).
   The border is *count*-driven, not time-left-driven; time-left only
   reddens the countdown text below `WARN_SECONDS = 3`
   (`utility_hud.lua:34`, :1334-1338). It knows time-left because **we
   timestamp the cast ourselves**: `CTH.on_spellcast_succeeded` matches
   player casts of `1293241/1293525/1293526/1293527`
   (`class_tools_hud.lua:41-46`, :440-453, secret-guarded :444-446) →
   `CTH.record_hawk_cast()` stores `{start=now, expires=now+18}` on
   `api.get_time()` (:388-401, `HAWK_DURATION=18` :39) →
   `get_active_hawks()` returns `rem = soonest.expires - now` (:403-421).
   Preconditions: one known duration, one dedicated addon-owned frame,
   plain (non-secret) numbers we created.
2. **Aura-row hawk badge (dead stub).** `A.update_hawk_badge` now only
   hides the badge and returns `false` (`aura_icons.lua:1547-1552`;
   comment :1545 "tracked on Utility HUD (never overlaid on the
   AuraContainer)"). The badge constants remain (:169-172). There is no
   hawk glow on the aura row to copy from.

Neither precondition of (1) — own cast, known fixed duration, identity-known
frame — holds for container auras generally (Q3).

---

## Q1. Client-native path (`origin/forever` Blizzard_AuraContainer)

### What the style callback receives: a button, no aura

`initializeFrame` is invoked by the frame provider at button *creation*:
`securecallfunction(self.initializeFrame, auraFrame:GetObjectTable())`
(`Blizzard_AuraContainerFrameProviders.lua:75-79`), *before* any aura is
assigned and *before* access restrictions are applied (:82-86). Aura
assignment happens later on a different path:
`InitializeAuraGroupFrame` = `SetAuraInstance(unitToken, auraData)` +
`Show()` (`Blizzard_ManagedAuraContainer.lua:180-181`). So at style time
there is **no `auraData` at all** — no duration, expiration, spell id, or
pandemic start is available to the callback; it receives only the inbound
object table of a pooled button.

What happens to `auraData` afterwards is trusted-side only:
`AuraButtonPrivateMixin:UpdateAuraDuration` secret-wraps
`(expirationTime, duration, timeMod)` into a stable duration object
(`Blizzard_AuraButton.lua:155-167`), and `ApplyAuraInstance` feeds the
registered bindings (text/bar/cooldown/icon/pandemic)
(`Blizzard_CustomAuraButton.lua:707-720`).

### Inbound vs private surface (the split that decides Q3)

The custom button template mixes `CustomAuraButtonInboundMixin`
(`targetPartition="public" inboundPartition="forbidden"`) with the private
mixin (`Blizzard_CustomAuraButton.xml:7-9`). The inbound/Shared surface is
exactly the setter/registration list: `SetIcon`, `SetDurationText`,
`SetDurationBar`, `SetDurationCooldown`, `SetApplicationCount/Bar`,
dispel texture/text, caster/spell name, `AddAuraAssignedAnimation`,
`AddAuraShownAnimation`, and the **pandemic family**
`AddPandemicRegion` / `AddPandemicEnterAnimation` /
`AddPandemicActiveAnimation` / `AddPandemicLeaveAnimation`
(`Blizzard_CustomAuraButton.lua:64-379`; pandemic registrations :256-312).
`GetAuraInstance` exists only on the private mixin
(`Blizzard_AuraButton.lua:125-127`). There is **no inbound spell-id getter,
no auraData getter, no assignment callback**. Registration validates that
elements are descendants of the button and adds secret aspects so trusted
code can drive them (`Blizzard_AuraContainerUtil.lua:343-401`:
`ValidateInboundScriptObject`, `InitializeInboundAnimationGroup`).

### Pandemic mechanisms: semantics are carry-over seconds, not 4 s, not configurable

- Window: `AuraContainerUtil.GetPandemicWindow` =
  `pandemicEndTime - carriedOverDuration … pandemicEndTime`, where
  `carriedOverDuration = C_UnitAuras.GetRefreshCarryOverDuration(unitToken,
  auraData.auraInstanceID)` and `pandemicEndTime = auraData.expirationTime`
  (`Blizzard_AuraContainerUtil.lua:13-28` — returns nil when carry-over is
  nil/≤0, the aura is private, or not an AuraContainer aura).
- The API's own documentation defines that return as *"the
  client-predicted amount of time that a new spellcast of the same spell
  would carry over to the new application of that aura"*
  (`UnitAuraDocumentation.lua`, `GetRefreshCarryOverDuration` entry) —
  i.e. a **per-spell client value** (in modern pandemic mechanics, a
  fraction of the new cast's duration) — not an addon-set absolute, not a
  fraction the addon chooses, and absent (nil ⇒ no window) for spells
  without carry-over.
- Playback is trusted-side and edge-driven: `UpdatePandemicWindow` arms
  timed signals at start/end (`Blizzard_CustomAuraButton.lua:788-809`);
  `ApplyPandemicDisplay` sets each registered region
  `region:SetShown(isPandemicDisplayActive)` (:760-763), plays
  Enter+Active on entry and stops Active/plays Leave on exit (:744-752),
  with an Assignment branch that stops stale active animations and
  re-enters if the new aura is already in-window (:768-775).
  `AddPandemicRegion` stamps `SecretAspect.Shown` on the region (:256-265)
  — the client owns its visibility entirely.
- **No group-level pandemic config exists.** `ValidateAddAuraGroupOptions`
  validates only template names, `initializeFrame`, candidate filters,
  sort, layout, and `maxFrameCount`
  (`Blizzard_CustomAuraContainer.lua`, validators at file head; no
  pandemic field). Tree-wide `git grep pandemic` over
  `Blizzard_AuraContainer/` hits only `Util` + `CustomAuraButton`;
  there is no `pandemicBorderColor`, no `SetPandemic…` threshold setter,
  and no Blizzard addon in the tree uses these APIs yet (definitions
  only — same status the prior study found for assigned animations).
- Threshold semantics, answered directly: **last `carryOverDuration`
  seconds** (derived per spell by the client from the *next* cast's
  duration), i.e. neither absolute seconds nor an addon-chosen fraction.

## Q2. Secrecy — can addon Lua read duration/expiration in combat? No.

- Every `C_UnitAuras.GetAuraData*` registration carries
  `SecretWhenUnitAuraRestricted = true`
  (`UnitAuraDocumentation.lua`, the `GetAuraDataBy*` block), and
  `GetRefreshCarryOverDuration` carries both
  `SecretWhenUnitAuraRestricted = true` and the precondition
  `RequiresUnitAuraAccess = true` (:414-439 in the extracted file).
- Predicate definitions: `SecretWhenUnitAuraRestricted` = *"produce secret
  values when combat, encounter, challenge mode, or PvP match addon
  restrictions are in effect"*; `RequiresUnitAuraAccess` failure mode is
  **`Error`** (`SecretPredicatesDocumentation.lua:37-42`, :80-83), and
  `SecretWhenAurasRestricted` (same triggers) is what guards the
  `UNIT_AURA` event payload (`UnitAuraDocumentation.lua:648`).
- Per-spell never/always-secret flags exist ("Individual spells may be
  flagged… which takes priority", predicate doc) — but that is a per-spell
  client classification the addon does not have for its tracked lists, and
  the glow must work in combat for ordinary spells. It does not rescue a
  Lua-read design.
- **Verdict: respect the zero-read design.** It is not a preference; it is
  the load-bearing wall (`aura_icons.lua:18-20`). Any design that reads
  `auraData.duration`/`expirationTime` (or proxies: `UNIT_AURA` payloads,
  `IsShown` on secret-aspect regions, container geometry) either raises,
  compares secrets, or silently paints wrong state in exactly the combat
  regime the glow exists for. The sanctioned channels are the ones the
  client evaluates itself: duration bindings/curves and pandemic
  regions/animations.

## Q3. Hawk comparison — own-clock tracking for container auras?

Hawk works because identity is known (one slot), the cast is ours
(`UNIT_SPELLCAST_SUCCEEDED` player + spell-id set), and the duration is a
constant. For the aura rows, each leg fails:

1. **No addon-observable assignment edge with identity.** Assignment
   playback is private: `ApplyAuraAssignmentAnimations` is
   `CustomAuraButtonPrivateMixin` (`Blizzard_CustomAuraButton.lua:684-692`),
   replayed by trusted code on Assignment mode only. The inbound surface
   (Q1) has no `OnAuraInstanceAssigned` hook and no spell-id/auraData
   getter. Prior Study B already rejected the `HookScript("OnShow")`
   route on pooled buttons (no inbound hook surface; forbidden aspects +
   `DenyTaintedAccessWhenAurasAreSecret` applied post-creation,
   `Blizzard_AuraContainerShared.lua:108`; pool state not reset on
   release, `Blizzard_AuraContainerFrameProviders.lua:115-128`) — its
   probe B3 remains UNVERIFIED and the rejection stands.
2. **Even an edge would carry no identity or duration.** Buttons are
   pooled and sorted by expiration (`AuraContainerSortMethod.Expiration`,
   `aura_icons.lua:1148-1149`): position is not spell identity, and the
   same pooled button serves different spells across its life. Refresh
   (`UpdateAuraInstance` → Update mode) does not replay assigned
   animations, so an assignment-edge clock misses every refresh — the
   exact moment a ≤4 s warning must re-arm. Durations are also not
   constants in our lists (e.g. Slice and Dice "9–21 s by CP",
   `aura_icons.lua` ROGUE buffs; rank ladders throughout).
3. **Cast-event own-clock (generalised hawk) covers a minority and still
   can't target the button.** We do observe player casts
   (`ST:UNIT_SPELLCAST_SUCCEEDED` dispatches player-only,
   `main.lua:2879-2890`; player cast spell ids are readable — the cast
   predicate secrets only non-player units,
   `SecretPredicatesDocumentation.lua` `SecretWhenUnitSpellCastRestricted`)
   — but tracked auras include procs/triggers with no cast (Flurry,
   Clearcasting, Expose Weakness…), pet auras, other players' raid buffs
   (`A.SHARED`), and target debuffs whose display is client-matched.
   Worse: knowing "player cast X at t" still doesn't say *which pooled
   button* shows X, so there is nowhere correct to paint the border.
4. **Polling is secrecy-blocked.** Button shown-state is
   `SetShown(secretwrap(...))` (trusted side, `ApplyVisibility`), pandemic
   regions carry the Shown aspect, and container size is secret-wrapped —
   reading any of it back from Lua is the hazard the module header
   documents (`aura_icons.lua:22-27`).

Conclusion: own-clock gives at best a **per-button-position** glow with
unknown duration — wrong icon, wrong time, stale across reuse. Not
acceptable, and not needed: the client already computes the two signals
that matter (remaining-duration curve, pandemic window) on the trusted
side.

## Q4. Design options, ranked

### (a) Native pandemic border — FEASIBLE-SAFE, threshold ≠ 4 s

Register border textures as pandemic regions in `style_button`:
create 4 edge textures (thicker than the static 1 px border, e.g. 2 px),
colour them once with the class colour (plain floats, Q5), and
`pcall(button.AddPandemicRegion, button, tex)` per texture (probe-gated
on `type(button.AddPandemicRegion) == "function"`, mirroring
`register_entry_animation`'s isolation, `aura_icons.lua:905-940`).
Trusted code then shows/hides them in-window
(`Blizzard_CustomAuraButton.lua:760-763`) with timed-signal edges
(:788-809) and correct Assignment/Update behaviour (:754-787) — including
**no stale glow across pooled reuse**, because release clears the aura
instance and the next assignment re-evaluates (:768-775; pool release
`Blizzard_AuraContainerFrameProviders.lua:115-128`).

- Secret safety: perfect — zero reads; the Shown aspect is the client's.
- Cost: +4 textures per pooled button (batch 10/row up front,
  `Blizzard_AuraContainerShared.lua:105`; rows capped at 16 frames,
  `aura_icons.lua:126`). Registration is one-time at creation; playback
  is client timers, zero per-tick Lua. Keep the existing static border
  as a separate set (the glow replaces nothing visually outside window).
- Semantics warning (must be told to the operator plainly): the border
  appears for the **last carry-over seconds** — for a 30 s refreshable
  that may be ~9 s early; for a 6 s aura ~2 s late vs the 4 s ask; for
  procs/non-carryover auras (many buff-row entries) **never**. It is a
  "refresh now, keep the carry-over" cue — arguably the more useful
  gameplay signal, but it is not "expires in ≤4 s".
- Gates: register-time read of a new nil-safe key (house rule:
  `== false` off, nil = on; model on `A.ui_animation_enabled`'s rawget
  pattern, `aura_icons.lua:637-645`) — buttons created while off stay
  off until reload; document. No `animate_ui` interplay for a static
  region (nothing animates); an optional looping
  `AddPandemicActiveAnimation` pulse would take the same registration
  gate as the entry fade (:912) and inherits Study B probe B4.
- Classic impact: none — `style_button` is unreachable off-Forever
  (gate :80-100).
- Design-mode: aura rows are not Design-Mode draggables (zero `aura`
  references in `designmode.lua`); region textures are button children —
  no anchor/drag interaction.

### (b) Own-clock border overlay + AnimationGroup pulse — REJECT

Covered in Q3: no identity, no duration, no refresh edge, pooled-state
hazards (prior Study B option C stack). The AnimationGroup *playback*
channel itself is fine (Study B option A shipped as the entry fade), but
there is no safe Lua-side trigger or clock to feed it for general auras.
Do not build.

### (c) Extend the low-time curve — text yes (after a shape fix), border no sink

What the curve actually drives: only the duration FontString's colour,
via the client's duration text binding
(`binding:SetTextColorCurve(options.textColor.curve,
options.textColor.property)`, `Blizzard_CustomAuraButton.lua:205-206`;
`SetDurationText` :178-213). The property enum offers
`RemainingDuration` (absolute seconds — exactly the operator's threshold
semantics), `RemainingPercent`, elapsed/total/start/end
(`DurationTextBindingSharedDocumentation.lua`). There is **no texture
vertex-colour curve sink**: the only texture colour curve in the API is
the dispel-type texture's `customDispelColorCurve` ("curve used to
determine vertex colors **from the aura's dispel type**",
`AuraContainerUtilDocumentation.lua` `CustomAuraButtonDispelTypeTextureOptions`),
sampled by dispel type via `C_UnitAuras.GetAuraDispelTypeColor` — not by
time, and tied to the dispel-texture slot we don't use. Duration-bar and
cooldown options carry no colour curve either (bar: interpolation/
direction only). So the curve cannot be "bordered" — full stop.

What it *can* do, once fixed: absolute ≤4 s, secret-safe (client
evaluates the secret duration internally — the reference's stated reason
for this channel, `bench/aura_row_reference_2026-11-08.md:104`), zero
per-tick cost.

**Shipped-shape bug (P1, independent of the glow ask):** our call passes
`{colorCurve=, colorBindingProperty=}` (`aura_icons.lua:1010-1013`) but
the branch struct `CustomAuraButtonDurationTextOptions` has exactly four
fields — `binding`, `textFormatter`, `textFormat`, `textColor`
(`AuraContainerUtilDocumentation.lua`), with
`DurationTextBindingColorOptions = {curve, property}`
(`DurationTextBindingSharedDocumentation.lua`). Identical shape on
`origin/live` and `origin/forever_ptr`. The reference used
`{textColor = GetLowTimeTextColor()}`. Expected runtime behaviour today:
C++ option processing ignores/rejects the unknown keys → pcall fails or
no-ops → plain fallback → permanently white text. UNVERIFIED in-client
(probe G3) whether the C++ processor maps legacy keys; branch Lua/docs
evidence says there are no such keys. Fix: pass
`{ textColor = { curve = curve_info.curve, property = curve_info.property } }`
and recolour the ≤4 s points to the class colour if the operator wants
class-coloured text (or keep red — operator call; the ask was about the
border).

### (d) Not feasible safely — true for the exact spec, false for the pair

Exact spec (absolute-4 s border on every aura) has no safe mechanism:
the only absolute-seconds sink is text-colour; the only border sink is
the pandemic window. The honest deliverable is the pair (c-fixed)+(a):
text warns at absolute 4 s, border warns at the refresh window. If the
operator insists the border itself must be absolute-4 s, the answer is
(d) with this evidence — building it would require reading aura data or
own-clock identity the client deliberately does not expose inbound.

## Q5. Class colour source

Use the existing compat door, in its **float** form:

- `api.get_class_color(class_filename)` → `r, g, b` floats 0–1
  (`compat.lua:2901-2936`): `RAID_CLASS_COLORS` first, then
  `C_ClassColor.GetClassColor`, then the canonical fallback table
  (`compat.lua:2889-2899`), with Shaman pink guards; violet default
  `(0.36, 0.23, 0.81)` when nothing resolves.
- Do **not** use `api.get_class_color_table` (`compat.lua:2938-2947`) for
  textures: it returns 0–255 ints for `bar_color_default` storage. Swing
  bars ship that table at alpha 1 (migrations `compat.lua:262-263`,
  :367), so `get_class_color(ST.player_class)` matches the bar fill's
  hue exactly (same source, unquantised). `power_bar.lua` is *not* a
  class-colour consumer (per-power-type colours, `pb.color_for` :164,
  fill :564-567) — the swing-bar plumbing is the right precedent.
- `ST.player_class` is our own plain token (`UnitClass("player")`,
  `main.lua:609`) — reading it at style time raises no secrecy issue,
  and the colour is computed once per button (cacheable per class).
  Recommended alpha 0.95 (hawk-gold precedent,
  `utility_hud.lua:1166`), colour = raw class rgb. Note the hawk borders
  themselves are green/gold, *not* class colour — only the mechanism
  (own 4-edge textures recoloured by state, `set_border_color`
  `utility_hud.lua:1168-1180`) carries over.

---

## Build shape (ranked; orchestrator-validated, no code here)

| # | Pri | Item | Exact hooks / elements | Gate |
|---|---|---|---|---|
| 1 | P1 | Fix curve options shape; class-colour (or keep red) ≤4 s text points | `SetDurationText(text, {textColor={curve, property}})` at `aura_icons.lua:1008-1019`; curve points :877-880 recoloured via `api.get_class_color(ST.player_class)` (`compat.lua:2901`) | None needed (repair). Probe G3 first. |
| 2 | P1/P2 | Pandemic border regions, class colour, 2 px | In `style_button` after `add_border` (:991): 4 new OVERLAY edge textures (create after static border so layering wins), `SetColorTexture(class…0.95)`, initially `Hide()`, `button:AddPandemicRegion(tex)` each (branch `Blizzard_CustomAuraButton.lua:256`); weak-key idempotence flag mirroring `entry_animations` (:238-240, :909-910); all pcall-isolated like :905-940 | New nil-safe key beside aura options (`==false` off), registration-time read via `rawget` profile pattern (:637-645); dashboard toggle on HUD & Auras tab. Reload caveat documented. |
| 3 | P2 | Pandemic pulse (optional) | Looping Alpha `AddPandemicActiveAnimation` on the glow textures (branch :288-290; edges :744-752) | Same key + `animate_ui` registration gate (:912). Study B probe B4 applies. |
| — | ✗ | Own-clock / LibAnimate on pooled buttons / auraData reads | — | Rejected (Q2/Q3, Study B option C). |

Thresholds/gates summary: text = absolute `RemainingDuration ≤ 4.0 s`
(`A.LOW_DURATION_THRESHOLD`, :168); border = client carry-over window
(not configurable — operator must accept or drop item 2). Forever-only by
module gate; classic families untouched; Design Mode unaffected (rows
follow bars, no draggable surface); no `animate_ui` interplay unless
item 3 is built.

## Sandbox-testable pins outline (for the build lane)

Extend `tests/aura_icons_state.lua` with a mock inbound button recording
`CreateTexture`/`AddPandemicRegion`/`SetColorTexture`/`SetDurationText`
options (the mock deliberately has **no** `GetAuraInstance`/spell-id
surface — styling must not call one):

1. Glow registration: exactly 4 region textures registered per styled
   button, colour == stubbed `api.get_class_color` floats (0–1, not the
   0–255 table form), alpha per spec.
2. Idempotence: re-style of the same pooled button registers zero
   additional regions (weak-key flag).
3. Gate off (`== false` key): zero registrations, static border still
   built; gate absent (nil): registrations occur.
4. Curve shape: captured `SetDurationText` options carry
   `options.textColor.curve/property` (mutation: revert to flat
   `colorCurve` keys → pin red, exit ≠ 0); ≤4 s points carry the class
   colour (mutation: swap to red/white-only → red).
5. Zero-read pin: mock button's `__index` raises on any aura-data getter;
   `style_button` completes clean.

Every pin gets the house mutation proof on `/tmp` copies before the
untouched tree is confirmed green (AGENTS.md revert-proof rule).

## UNVERIFIED — closing probes (in-client)

- **G1 (semantics):** pandemic border on representative auras — a long
  refreshable DoT (expect glow for last carry-over seconds, in and out of
  combat), a short buff, and a proc/non-carryover aura (expect never).
  Confirms the carry-over window is what the branch code says and
  measures it per spell family.
- **G2 (inbound acceptance):** `AddPandemicRegion` on our descendant
  textures from `initializeFrame` — pcall success + diag count (same
  shape as Study B probe B1); watch for validation errors.
- **G3 (curve shape):** with the fixed `{textColor=…}` shape, does the
  duration text recolour at ≤4 s remaining, including in combat
  (secret duration evaluated trusted-side)? Also settles whether the
  shipped flat shape was inert (compare before/after).
- **G4 (look):** 2 px glow vs static 1 px border, cooldown swipe (buff
  row), duration bar below debuffs, and the 16 px text clearance —
  overlap/legibility at icon sizes 25×20 default.
- **G5 (edges/reuse):** recast inside the window (border persists,
  Assignment vs Update paths, branch :768-785), expiry mid-window
  (clean hide via release), pooled reuse for a different spell (no
  stale border), target switching for the debuff row.

*Method: every line cite was read in the cited file/branch at study
time; branch extracts via `git show origin/forever:<path>` (1.60.1
`e52e9b10a`); pandemic/API greps over the full `origin/forever` tree
for `Blizzard_AuraContainer/` + generated docs. No product file was
modified; the only write is this bench file.*
