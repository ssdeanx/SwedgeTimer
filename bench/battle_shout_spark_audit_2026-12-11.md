# Battle Shout duration tracking + jumpy spark — audit & fix (2.2.7, 2026-12-11)

Operator report (Warrior, WoW Forever focus): Battle Shout should track the
buff's duration; the spark looked jumpy. Two distinct defects found, both in
`classes/warrior.lua`.

## 1. Battle Shout / Commanding Shout countdown (`on_aura_change`)

**Bug A — shadow re-armed every walk (the jump).** When the client reports no
expiry, the scan synthesized `expires = now + 120` on *every* `UNIT_AURA`
walk and stamped it unconditionally. Rage-progress auras churn `UNIT_AURA`
constantly in combat, so the `BS xxs` badge kept resetting toward full
instead of counting down. Fix: `shout_shadow(previous, fallback)` latch —
arm once at first sight, keep the latched stamp while it is in the future,
re-arm only after it elapses (a recast while unreadable = one jump, not a
reset per walk). Client-reported expiries still always win.

**Bug B — Forever duration was wrong.** The classic fallback is 120 s; the
Forever client lists Battle Shout at **3 min**. On the family where the
client omits/secretizes expiry, the shadow now arms **180 s**
(`WARRIOR_BATTLE_SHOUT_FOREVER_FALLBACK`, gated on `is_forever_guide`).
Commanding Shout keeps 120 s on every family — no Forever duration is cited
in any fetched source (UNCONFIRMED, unchanged).

**Bug C — Forever restricted rows never captured.** `compat.lua`'s sanitized
`api.UnitAura` reports a row carrying *any* secret field as absent. On the
Forever secret regime that made Battle/Commanding Shout invisible to the
scan: no badge, `warrior_utility_buffs.battle_shout` false, guide prompting
recasts. Fix: hunter-aspect pattern — when the sanitized row is nil on
Forever, read `api.UnitAuraRaw` for identity only, secret-safely
(`api.is_secret` **before** any comparison/table key; timing fields never
touched), and arm the latched shadow. Tests pin both the capture and the
secret-identity refusal.

## 2. The spark — generic swing-bar spark, all classes (`bars.lua`)

**Correction (operator, 2026-12-12):** "the spark" is the generic
leading-edge spark in `bars.lua` on every class/hand — not the warrior
desync spark below (which had the same flavour of defect and keeps its
latch). The generic spark was anchored `CENTER` to the fill texture's
RIGHT edge, so it inherited every one-tick progress discontinuity from
re-stamped swing anchors (late/early swing events, clock-bias
recalibration, haste rescales) as a visible teleport.

Fix: the spark is now placed per tick at a **displayed fraction** of the
visuals width (`CENTER`/`LEFT`), smoothed within one pair of swing stamps:
never backwards, and forward movement rate-limited to 4× the physical
swing rate for the frame's elapsed (a genuine teleport glides over a few
frames; normal per-frame tracking is unaffected since physical movement
is 1×). New stamps (a new swing) snap the display to target; hiding
clears the state. Size/colour remain cached configuration (the A2 pins);
only the anchor is per-tick now — the shaman weave spark's long-standing
pattern. Pins: `tests/bars_state.lua` A2/A2b.

### Warrior desync spark (`update_warrior_desync_alert`)

The OH-landing marker derives its fraction from MH/OH `ends_at` stamps that
re-stamp asynchronously (OH `PLAYER_SWING` frames after MH; a
`UNIT_ATTACK_SPEED` rescale moves one hand's expiration before the other's),
so the spark sidestepped mid-swing even though the landing fraction is a
property of the whole MH swing. Fix: per-MH-cycle latch — the first valid
placement is held until the MH stamps (`start`/`ends_at`/`speed`) move; an
unplaceable fresh read still hides immediately and clears the latch.

## 3. Other classes — same pattern?

Searched every class module for `now + fallback` re-arming in aura scans.
**Warrior was the only re-arm-per-scan case.** The others degrade
differently on unreadable expiry (none of them jump):

| Class | Duration read | On missing/secret expiry |
|---|---|---|
| Druid (`classes/druid.lua`) | `get_debuff_remaining` (SR/FF/Mangle/Rip/Rake) | Pinned at full span while found; secret row → not found → guide unknown-hides. Frozen, not jumpy. |
| Shaman (`weave.lua`) | `get_flame_shock_remaining` / Stormstrike | Same pinned-full shape; weave SR/Rockbiter expires nil-safe. Frozen, not jumpy. |
| Paladin (`classes/paladin.lua`) | Seal expires stored raw; guide falls back to `SEAL_FALLBACK_DURATION` | Pinned/unknown; Forever seal identity already latch-guarded (Echo). Not jumpy. |
| Rogue (`classes/rogue.lua`) | `find_unit_aura` remaining nil w/o expiry | Secret-regime probe (M5) degrades slots to unknown. Not jumpy. |
| Hunter | Serpent Sting is a three-state read, no countdown claim; Aspect identity already on `UnitAuraRaw` | Not applicable / already fixed. |

Follow-up candidates (not in 2.2.7): the pinned-full displays (Druid
debuffs, Shaman FS) could latch a real countdown the same way warrior now
does, but that changes long-standing reference behaviour and needs its own
in-client pass — filed here, deliberately untouched.

Round-end consistency pass (same defect, one more copy): the generic Class
Tools HUD buff/debuff slots (`class_tools_hud.lua` `scan_slot_aura`,
including Warrior's Battle Shout slot) read only the sanitized walker, so on
the Forever secret regime every such slot read *down* even with the buff up.
They now share the restricted-row identity fallback (found-with-no-timing:
slot shows active, countdown hidden, nothing fabricated), gated on
compat's may-be-secret probe so classic families are byte-identical.

## Verification

`tests/warrior_state.lua` 30b (Forever 180 s latch + restricted identity +
secret refusal), latch checks in sections 30/W2, desync latch in section 31.
Full offline gate numbers are in the 2.2.7 changelog entry. In-client
confirmation on Forever (badge counts 180→0 without resets; spark steady
mid-swing) is still outstanding.
