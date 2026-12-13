# v2.2.8 gate pins — forever_hud_gate re-cut (2026-12-13)

LANE: bounded mechanical fix, sole test file `tests/forever_hud_gate_state.lua`
(+ this note). No product-code edits, no other test files, no git ops.
Authority: `bench/buildout228_hud_defaults_2026-12-13.md` Residuals.1 —
checked against the tree before editing; shapes agree exactly (10 failures
reproduced pre-edit).

## The 10 pins changed (180 checks before and after — count preserved)

### Creation-count pins ×5 (one pin site, looped over 6 classes)

Old: `#HUD.icons == #slots` where `slots = FG.get_hud_slots(cls)` (nil-spec union).
New: `#HUD.icons == #resolved_slots` where
`resolved_slots = st.forever_guide.get_hud_slots(cls, st.forever_guide.resolve_hud_spec(cls))`
— the same call `HUD.create` makes at `hud.lua:704-707`, run over the sandbox's
empty spell book. Union fallback preserved: druid resolves `caster` (empty
`HUD_SPEC_ACTIONS` list, `forever_guide.lua:475`), so `get_hud_slots(cls, "caster")`
returns the union and druid's count is unchanged.

| Class | Old (union) | New (spec-resolved) |
|---|---|---|
| PALADIN | 15 | 8 |
| WARRIOR | 24 | 7 |
| HUNTER | 18 | 17 |
| ROGUE | 16 | 12 |
| SHAMAN | 15 | 12 |
| DRUID | 25 (already passing) | 25 (caster → union, unchanged) |

### Collision-default pins ×5 (`hud_forever_show_<key>` absence → core-value presence)

Old: `presets_src:find("hud_forever_show_" .. key) == nil` ("no default ships").
New: assert `hud_forever_show_<key> = <core value>` ships in `config_presets.lua`
(values read in-tree, not copied from the report):

| Key | New pin | config_presets.lua |
|---|---|---|
| holy_shield | `= true` | :1198 |
| holy_strike | `= true` | :1192 |
| lightningshield | `= false` | :1726 |
| searing | `= false` | :1727 |
| claw | `= true` | :558 |

The legacy half of each pin is untouched: `hud_show_<key> = false` still ships
(claw :537, holy_shield :1181, holy_strike :1182, lightningshield :1708,
searing :1709) — the namespace separation the pin exists for is preserved.
All other 170 checks byte-identical in intent.

## Evidence

Pre-edit: `lua5.1 tests/forever_hud_gate_state.lua` → `180 checks, 10 failed`,
exit 1 (PALADIN 15≠8, WARRIOR 24≠7, HUNTER 18≠17, ROGUE 16≠12, SHAMAN 15≠12,
+ 5 `no hud_forever_show_* default ships`).

Post-edit:
- `lua5.1 tests/forever_hud_gate_state.lua` → `180 checks, 0 failed`, PASS, exit 0
- `luacheck tests/forever_hud_gate_state.lua` → OK, 0 warnings / 0 errors, exit 0
- `luac5.1 -p tests/forever_hud_gate_state.lua` → exit 0

Mutation spot-proof (isolated copy, rsynced excl. .git/Media/docs to
`/tmp/opencode/mut228gate_pins`, removed after):
- Pristine copy: `lua5.1 /tmp/opencode/mut228gate_pins/tests/forever_hud_gate_state.lua`
  → 180 checks, 0 failed, exit 0
- One-pin mutation (python replace, 1 occurrence asserted):
  `#HUD.icons == #resolved_slots` → `#HUD.icons == #resolved_slots + 1`
  → 180 checks, 6 failed (all 6 loop iterations of the creation pin), exit 1
- Copy removed; pristine tree re-run → 180 checks, 0 failed, exit 0

Orchestrator reconciles (focused re-run + full harness + commit).
