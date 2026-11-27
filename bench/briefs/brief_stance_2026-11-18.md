# Brief — stance desk (left-side aspect/stance icon, in and out of combat, secret-safe)

Dispatched 2026-11-18 by the Lead. Read `AGENTS.md`, `CAIRN.md`, `desks/journal.md`
(the 2026-11-18 wave entry), `bench/lessons.md`, `bench/aura_row_reference_2026-11-08.md`
§4.8 (the id provenance), then this brief.

## Mission

Add ONE left-side icon showing the player's active aspect / stance / seal / shield /
form / stealth, visible in AND out of combat, on the five classes that have such a
state. The hunter is deliberately excluded: its existing aspect icon
(`hunter_ui.update_aspect_icon`) is the hunter renderer and the layout lane is
fixing its out-of-combat visibility. This module must never create a second icon
on a hunter.

Same version (2.2.2): no version bump, no CHANGELOG/README edits, no `Libs/`,
no `docs/swedge/` edits.

## Write scope (one writer per file — do not touch anything else)

- `stance_icon.lua` (NEW)
- `tests/stance_icon_state.lua` (NEW)
- `config_presets.lua`
- `option_tables.lua`
- `SwedgeTimer.toc`
- `tests/run.sh`
- `tests/toc_check.lua`
- `tests/options_load_state.lua` (only the option-key census, if it pins it)
- `tests/appearance_defaults_state.lua` (only if it pins the class defaults)
- your own `desks/stance-2026-11-18/journal.md` + `.signals/`
- report `bench/stance_icon_2026-11-18.md`

Do NOT edit: `main.lua` (the layout lane owns it and will add your init seam),
`bars.lua`, `power_bar.lua`, `hunter_ui.lua`, `classes/*.lua`,
`tests/{bars_state,power_bar_state,hunter_state}.lua`, `docs/`, `Libs/`,
`CHANGELOG.md`, `README.md`.

## Provenance (do not invent ids)

`bench/aura_row_reference_2026-11-08.md` §4.8 reproduces the reference's
`FOREVER_STANCE_SPELLS` (SuperSwingTimer, a single left-side slot beside the bar,
`AddAuraSlot("forever_stance", "HELPFUL", ...)`). Use exactly these ids:

- WARRIOR (3): 2457 Battle Stance, 71 Defensive Stance, 2458 Berserker Stance
- PALADIN (36): 20920, 20919, 20918, 20915, 20375 (Seal of Command r1-r5);
  1311649, 1311656, 1311647, 20423, 20422, 20421, 20419, 20163 (Seal of Fury);
  20308, 20307, 20306, 20305, 20162, 21082 (Seal of the Crusader r1-r6);
  20293, 20292, 20291, 20290, 20289, 20288, 20287, 21084, 20154 (Seal of
  Righteousness r1-r8); 20357, 20356, 20166 (Seal of Wisdom r1-r3); 20349,
  20348, 20347 (Seal of Light r1-r4); 20165, 20164 (Seal of Justice)
- SHAMAN (8): 10432, 10431, 8134, 945, 905, 325, 324 (Lightning Shield r1-r7);
  52127 (Water Shield)
- DRUID (6): 9634 Dire Bear, 5487 Bear, 768 Cat, 24858 Moonkin, 783 Travel, 1066
  Aquatic
- ROGUE (4): 1787, 1786, 1785, 1784 (Stealth r1-r4)
- HUNTER: NOT ported here (existing renderer).

Multi-rank ids collapse to one stable key (e.g. all Seal of Command ranks →
`seal_of_command`). The key is the module's public state string.

## Module contract (`stance_icon.lua`)

Header comment must state the client and secret contract. Follow the house
patterns: `local addon_name, st = ...`, `st.stance_icon = st.stance_icon or {}`,
all cross-client reads through `st.api`, no raw `GetTimePreciseSec`, LF endings.

### Public API (exact)

- `S.CLASS_STANCES` — class token → `{ [spell_id] = key }`; pure data.
- `S.KEY_LABELS` — key → user-facing label (e.g. `battle_stance` → "Battle Stance").
- `S.SUPPORTED` — WARRIOR / PALADIN / SHAMAN / DRUID / ROGUE (not HUNTER).
- `S.ready`, `S.frame` — module state.
- `S.init(ST)` → boolean (idempotent; refuses under `InCombatLockdown`; no frame
  for an unsupported class or with no `CreateFrame`/`UIParent`).
- `S.update(ST)` → the state value (below); paints/hides the icon.
- `S.evaluate(ST)` → `state, detail` where:
  - `state` is EXACTLY one of `nil` | `false` | `string`:
    - `nil` = the client could not answer (no reader, reader throws on the first
      call, or every row was restricted and no identity was readable);
    - `false` = the scan completed over readable rows and no stance is active;
    - `string` = the matched stance key.
  - `detail` is a reused table (`S.detail`) or nil: `{ key, spell_id, name,
    icon, count }`; may contain nil fields, never a secret value.
  - Document: consumers must handle all three cases; `if state then` conflates
    nil and false, and `string.format("%s", state)` throws on a boolean.
- `S.matches(id, name)` helpers are optional; keep the pure parts callable in
  tests without frames.

### Secret-safe read shape (the operator's explicit requirement)

Read only through `api.UnitAuraRaw("player", index, "HELPFUL")` (compat.lua:1084
— the documented ten-value aura shape plus an eleventh `restricted` flag; it
passes a restricted row through instead of reporting it absent). Unpack the FULL
eleven values:

```
local name, icon, count, dispel, duration, expiration, source,
      stealable, nameplate, spell_id, restricted = reader("player", i, "HELPFUL")
```

Rules:
- Call `api.is_secret(value)` BEFORE any `== nil`, type branch used as a table
  key, format, or arithmetic. `type()` is safe on a secret.
- Never index a table with a secret; a readable identity requires
  `not api.is_secret(x)` AND the expected `type()`.
- End of list only when the ten values are nil AND `restricted` is false. A
  restricted row with no readable identity is "continue scanning", never
  "absent" (a restricted row above the stance must not truncate the scan).
- No `string.format`, concatenation or comparison on a secret anywhere.
- The icon texture comes from `api.GetSpellInfo(id)` at build/lazy resolve time
  (plain string); if the client returns nil for an id (cold cache / unknown id),
  skip that id and do not match a texture-less key silently — retry the resolve
  once per update until found, then leave it inert.
- Match id first (numeric, localized-safe), then localized name (the client's
  own `GetSpellInfo` name), exactly like the hunter aspect matcher.

### Frame and placement (left side, in and out of combat)

- One frame parented to `UIParent` (never to a swing bar — the hide paths must
  not hide it), 20x20 px (same visual language as the hunter aspect icon:
  texture + 1 px black border), `EnableMouse(false)`.
- Anchor: `RIGHT` of the class's PRIMARY hand `anchor_frame` at its `LEFT`
  with -2 px, vertically centred. Primary = `ST.mainhand.anchor_frame` when
  built, else `ST.ranged.anchor_frame`. The anchor frame is never hidden by the
  activity gate, so the icon stays visible out of combat; the relative point
  makes it follow a drag automatically.
- Re-point only when the anchor frame identity changes (not per tick).
- Strata/level: follow the profile's `frame_strata` / `draw_level` like the bars
  (read through `ST:get_profile_table()`), applied only out of combat; defaults
  MEDIUM / anchor level + 1.
- Hidden until the first `state` string; hide on `false`; hide on `nil`
  (unknown is not a guess; no placeholder icon).
- Tooltip: NOT required. Do not enable mouse.

### Driver

- Event frame registering `UNIT_AURA` (act only when `unit == "player"`),
  `UPDATE_SHAPESHIFT_FORM`, `PLAYER_ENTERING_WORLD`, and
  `PLAYER_TALENT_UPDATE` / `SPELLS_CHANGED` only when
  `C_EventUtils.IsEventValid` accepts them (house pattern). No registration
  that throws.
- Throttle: at most one scan per 0.15 s; a 1.0 s `OnUpdate` failsafe on the
  frame so a lost event cannot freeze the icon. Guard the whole update through
  `pcall` with the house first-throw-notice + counter + quarantine discipline
  (`st.guard.run` is acceptable).
- Creation is out of combat (main post_init); if created under lockdown is
  deferred, `PLAYER_ENTERING_WORLD` and the failsafe retry `S.init`.
- No protected calls, no secure frames, no parent/strata changes in combat.

### Druid fallback (documented, optional)

The aura path is primary for every class. Only for DRUID, if the aura scan is
complete (`false`) and the client exposes `_G.GetShapeshiftFormInfo`, a guarded
fallback may read `texture, is_active, is_castable, spell_id` for the current
`api.GetShapeshiftForm()`; classify the exact shape (`texture` nil|string,
`is_active` nil|boolean, `spell_id` nil|number), return nil on any secret or a
shape mismatch, and map a readable `spell_id` through the same id table. If you
are not certain about a client's answer, leave the fallback out and document it
as UNVERIFIED — do not guess.

## Config and options

- `config_presets.lua` — add to `ST.class_defaults` (one shared default, around
  the power-bar block, with a comment naming the operator request as the gate):
  `stance_icon_enabled = true,` — nil-safe: only an explicit false hides it.
  Do not add a per-class override.
- `option_tables.lua` — add a toggle after `power_bar_text_enabled` (order
  ~1.17, the class_activation block shifts or keeps its order):
  name "Stance icon",
  desc: "Show your active aspect, stance, seal, shield, form or stealth as a
  single icon to the left of the swing bars. Visible in and out of combat."
  getter `ST:get_class_table().stance_icon_enabled ~= false`,
  setter writes `value and true or false` and calls
  `st.stance_icon.update(ST)` guarded;
  `hidden = function() return ST.player_class == "HUNTER" end`
  (the hunter has its own aspect icon);
  `disabled` when `class_enabled` is false.
- If `tests/options_load_state.lua` pins the option-key census, add the key
  there with the exact expected name.

## TOC and harness

- Add `stance_icon.lua` to `SwedgeTimer.toc` after `power_bar.lua` (both load
  after `bars.lua`; the module only defines functions at load). Do not touch the
  Interface line or the version.
- `tests/run.sh` — add `lua5.1 tests/stance_icon_state.lua` in the same form as
  the neighbouring module suites.
- `tests/toc_check.lua` — update the module-coverage expectation (the file
  enumerates the shipped modules) so the single-TOC contract still passes.

## main.lua wiring (you do NOT edit main.lua)

The layout lane owns `main.lua`. File this exact seam in your report and message
the Lead with it so it can be relayed/verified:

```lua
function ST:init_stance_icon()
    local S = st.stance_icon
    if type(S) ~= "table" or type(S.init) ~= "function" then
        return false
    end
    local ok, created = pcall(S.init, self)
    if not ok then
        if not self.stance_icon_init_notice_shown then
            self.stance_icon_init_notice_shown = true
            self:Print("The stance icon could not be created and was isolated: "
                .. tostring(created))
        end
        return false
    end
    return created == true
end
```
Called from `ST:post_init` right after `self:init_aura_icons()`, plus one
`PLAYER_ENTERING_WORLD` retry (same shape as `init_weave_range`'s
`weave_range_world_retry_used`). Your suite should stub the seam and prove
`S.init` is safe when called twice / before a class row exists; the actual
call-site pin belongs to the layout lane.

## Tests (`tests/stance_icon_state.lua`, new)

Build a sandbox like `tests/power_bar_state.lua` (fake `CreateFrame`, fake api,
fake ST). Minimum pins:

1. `evaluate` returns `nil` with no `api.UnitAuraRaw`; `false` after a complete
   scan with no match; the exact string key on a match (by id, and by localized
   name when the id is absent/unknown).
2. The full eleven-value unpack: a reader returning exactly ten values + nil
   restricted does not shift the spell id; a reader returning eleven works; a
   reader returning a secret name/id never throws and never matches by that
   field, while a readable id on the same row still matches.
3. A restricted row above the stance row does not truncate the scan (the answer
   is the stance, not `false`/nil).
4. All-restricted unidentifiable rows → `nil` (cannot answer), not `false`
   (not "no stance").
5. Multi-rank ids collapse to one key; every reference id maps to a key and a
   label; no HUNTER list exists (pin `S.CLASS_STANCES.HUNTER == nil`).
6. Frame/placement: `S.init` creates one UIParent frame, anchors `RIGHT` to the
   primary hand anchor's `LEFT`, shows on a match and hides on false/nil; stays
   shown with both swing `bar_frame`s hidden (out of combat).
7. `stance_icon_enabled == false` hides and skips the scan; `nil` reads on;
   HUNTER creates no frame.
8. In-combat creation is refused and retried out of combat.
9. TOC/harness: the module is in the single TOC, the suite runs in run.sh, and
   `toc_check.lua` still passes.

Then run the full gate: `bash tests/run.sh` (the layout lane is editing other
files concurrently; report the exact step count you saw), `luacheck .`,
`luac5.1 -p` on your files, `wowlua_ls check .` (0 errors). Add `---@` type
annotations where the checker asks, but never weaken secret handling for a
diagnostic.

Mutation proofs on an isolated copy (`/tmp`, exclude `Media/`, `.git`, `docs`,
`bench`, `desks`): for each of these one-at-a-time mutants, show a named FAIL
and non-zero exit, then restore:
- M1: `evaluate` returns `false` where it should return `nil` (unknown) — the
  shape pin must fail.
- M2: end-of-list on any nil name regardless of `restricted` — the
  restricted-row-above pin must fail.
- M3: index the id map before the `api.is_secret` guard — the secret pin must
  fail (a mock secret used as a table key raises).
- M4: drop the out-of-combat path (require combat) — the out-of-combat pin
  fails.
Never mutate the real tree.

## Report

`bench/stance_icon_2026-11-18.md`: design, the exact state contract, the id
provenance table (class → ids → key), what changed in each file, red-first and
green counts, the mutation table, the main.lua seam text, and residual risks /
UNVERIFIED in-client items (note the client proof is the operator's). Write
`desks/stance-2026-11-18/journal.md` and a `done` signal. Message the Lead with
the report path, the exact `tests/run.sh` step count you observed, and the
wiring seam.

## Standing rules

Never guess. Preserve LF. Keep file-scope locals under 190. No new warnings.
All cross-client reads through `st.api`. No git. One writer per file.

## Tooling update (Lead, 2026-11-18): use the LSP tools first

The repo's `wowlua_ls` language server is wired into the session's LSP tools and is
working. From now on, for every edit and every navigation question:

- use `lsp_diagnostics` on a file immediately after editing it (instead of running
  the whole `wowlua_ls check .` repeatedly);
- use `lsp_symbols` / `lsp_definition`-style lookups to find functions and their
  consumers before falling back to `grep`;
- keep `wowlua_ls check .` for the final gate milestone only; do not re-run the
  full checker after each edit;
- `luacheck` and `bash tests/run.sh` remain the behavioural gates.

This is a time-saving rule, not a replacement for tests: LSP diagnostics do not
prove behavior.
