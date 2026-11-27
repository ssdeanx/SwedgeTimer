# Stance icon — bench report (2026-11-18)

Desk: `desks/stance-2026-11-18`. Brief: `bench/briefs/brief_stance_2026-11-18.md`.
Version: **2.2.2, unbumped** (no CHANGELOG/README/docs/Libs edits). Lane: stance (S).

## 1. What landed

ONE left-side icon (`stance_icon.lua`, new) showing the player's active aspect / stance /
seal / shield / form / stealth for **WARRIOR, PALADIN, SHAMAN, DRUID, ROGUE** — HUNTER is
deliberately excluded (its renderer is `hunter_ui.update_aspect_icon`; this module creates
no hunter list and no hunter frame). Visible **in AND out of combat**: it is anchored to
the never-hidden primary-hand `anchor_frame`, not to a swing bar. The aura read is
secret-safe (eleven-value `api.UnitAuraRaw` unpack, `is_secret` before every value test /
table key / format) and answers an explicit **nil | false | string** state. Wired into
`ST.class_defaults` (`stance_icon_enabled = true`, nil-safe), the options class panel
(toggle at order 1.17, hidden for HUNTER), the single `SwedgeTimer.toc` (after
`power_bar.lua`), `tests/run.sh` and `tests/toc_check.lua`. New suite
`tests/stance_icon_state.lua` (277 checks).

## 2. Design

- **Data**: `S.CLASS_STANCES` = class token → `{ [spell id] = state key }` from the
  reference's stance tier (`bench/aura_row_reference_2026-11-08.md` §4.8, zero invented
  ids). Multi-rank ids collapse onto one stable key; `S.KEY_LABELS` carries the
  user-facing label. `S.SUPPORTED` is exactly the five carrier classes.
- **Scan**: up to 40 player helpful rows via `api.UnitAuraRaw("player", i, "HELPFUL")`,
  matched **id first** (readable numeric id → key), then **localized name** (the client's
  own `GetSpellInfo` name) when the id is absent/unknown — the hunter aspect matcher's
  order.
- **Lazy spell data**: `api.GetSpellInfo(id)` resolves name + texture per class on first
  use (name → id index, id → texture). An id the client cannot answer yet is skipped in
  the name index, retried **once per update** (rotating queue, bounded GetSpellInfo
  calls), and never painted as a placeholder.
- **Frame**: one 20x20 icon frame parented to `UIParent` (texture + the hunter aspect
  icon's 1 px translucent-black border, 7% texcoord trim, `EnableMouse(false)`), anchored
  `RIGHT`→anchor `LEFT`, -2 px, centred. Re-pointed only when the anchor frame IDENTITY
  changes (a drag follows through the relative point). Strata/level follow the profile
  (`frame_strata`, `draw_level + 1`; defaults MEDIUM / anchor level + 1) and are applied
  out of combat only.
- **Driver**: a **separate, always-shown** driver frame (parent `UIParent`) owns the
  events and the 1.0 s failsafe. This is required: the client does not run `OnUpdate` on a
  hidden frame, so baking the driver into the icon would stop the failsafe exactly when
  the icon hides (TBC's `UNIT_AURA` is unreliable — that is why `main.lua` polls there).
  Events: `UNIT_AURA` (player only), `UPDATE_SHAPESHIFT_FORM`, `PLAYER_ENTERING_WORLD`
  always; `PLAYER_TALENT_UPDATE` / `SPELLS_CHANGED` only when `C_EventUtils.IsEventValid`
  accepts them (a throwing probe drops only those two). Throttle ≤ 1 scan / 0.15 s.
  Every update runs under `st.guard.run` (first-throw notice once, counter, quarantine at
  25).
- **No-anchor rule** (Lead review fix 2): with no built primary anchor frame there is no
  defensible left-side position, so the icon stays **hidden** and no point is set — it
  never guesses a screen corner. The always-shown driver re-places it as soon as the
  anchor exists.
- **Creation**: `S.init` refuses under `InCombatLockdown`, for an unsupported class
  (HUNTER), and without `CreateFrame`/`UIParent`; idempotent. Recovery from a deferred
  creation is `main.lua`'s once-per-session `PLAYER_ENTERING_WORLD` retry (a module with
  no frame receives no events of its own).
- **Druid fallback**: NOT implemented — see §8 UNVERIFIED. Druid forms are matched by
  aura id like every other class; the optional `_G.GetShapeshiftFormInfo` fallback was
  left out because its exact return arity per client could not be proven offline, and a
  guessed shape is worse than the documented `nil`.

## 3. The state contract (two lines)

`S.evaluate(ST)` → `state, detail`: **`nil`** = the client could not answer (no
`UnitAuraRaw`/`is_secret` reader, a reader call threw, or every row was restricted and no
identity was readable → icon hides, no placeholder); **`false`** = the scan completed over
readable rows and no stance is active (icon hides); **`string`** = the matched state key
(icon shows). `detail` is the reused `S.detail = { key, spell_id, name, icon, count }`,
nil-able fields, **never a secret value**.

Consumers must branch on all three: `if state then` conflates nil with false, and
`string.format("%s", state)` throws on the boolean. `S.update(ST)` returns the state when
it renders and `nil` when it cannot render (no frame, toggle off, or no primary anchor
frame); `S.evaluate` stays the state source.

## 4. Id provenance (from bench/aura_row_reference_2026-11-08.md §4.8 — no invented ids)

| class | ids | state key | label |
|---|---|---|---|
| WARRIOR (3) | 2457 | battle_stance | Battle Stance |
| | 71 | defensive_stance | Defensive Stance |
| | 2458 | berserker_stance | Berserker Stance |
| PALADIN (36) | 20920, 20919, 20918, 20915, 20375 | seal_of_command | Seal of Command |
| | 1311649, 1311656, 1311647, 20423, 20422, 20421, 20419, 20163 | seal_of_fury | Seal of Fury |
| | 20308, 20307, 20306, 20305, 20162, 21082 | seal_of_the_crusader | Seal of the Crusader |
| | 20293, 20292, 20291, 20290, 20289, 20288, 20287, 21084, 20154 | seal_of_righteousness | Seal of Righteousness |
| | 20357, 20356, 20166 | seal_of_wisdom | Seal of Wisdom |
| | 20349, 20348, 20347 | seal_of_light | Seal of Light |
| | 20165, 20164 | seal_of_justice | Seal of Justice |
| SHAMAN (8) | 10432, 10431, 8134, 945, 905, 325, 324 | lightning_shield | Lightning Shield |
| | 52127 | water_shield | Water Shield |
| DRUID (6) | 9634 | dire_bear_form | Dire Bear Form |
| | 5487 | bear_form | Bear Form |
| | 768 | cat_form | Cat Form |
| | 24858 | moonkin_form | Moonkin Form |
| | 783 | travel_form | Travel Form |
| | 1066 | aquatic_form | Aquatic Form |
| ROGUE (4) | 1787, 1786, 1785, 1784 | stealth | Stealth |
| HUNTER | — (not ported) | — | — |

The suite pins the exact sorted id set per class, the per-class key counts (3/7/2/6/1),
one label per used key, 19 labels total, no cross-class id duplication, and that **no
hunter aspect id** (the 19 reference ids) leaks into a stance table.

## 5. What changed in each file

| file | change |
|---|---|
| `stance_icon.lua` | **NEW** (723 lines). Data, secret-safe `evaluate`, lazy spell data, icon + separate driver, placement, throttled events + failsafe, guarded update, `init`. Header states the client/secret contract, the nil\|false\|string contract, the druid-fallback UNVERIFIED decision. |
| `tests/stance_icon_state.lua` | **NEW** (1071 lines, 277 checks): provenance, state contract, eleven-value unpack, secret ordering + protected-map table-key proof, restricted-row rules, cold-cache retry, init/frame, placement (incl. no-anchor hide), paint/hide/toggle, driver throttle + failsafe + the hidden-icon pin (models "OnUpdate does not run on a hidden frame"), guard counter/quarantine, in-combat refusal, TOC/harness/config/options pins. |
| `config_presets.lua` | `stance_icon_enabled = true,` in `ST.class_defaults` after the power-bar block, with the operator-request comment as the default-visible gate; no per-class override. |
| `option_tables.lua` | new `stance_icon_enabled` toggle at order 1.17 (name/desc exact, getter `~= false`, setter strict boolean + guarded `S.update`; hidden for HUNTER; disabled with `class_enabled`). `class_activation` order 1.17 → 1.18 so the class panel keeps unique orders (options_load_state pins that). The existing `power_bar_enabled` description was replaced with the Lead's exact final wording (key/getter/setter untouched). |
| `SwedgeTimer.toc` | one line `stance_icon.lua` directly after `power_bar.lua`. Interface line and `## Version: "2.2.2"` untouched. |
| `tests/run.sh` | one registry line `run "lua5.1 tests/stance_icon_state.lua" lua5.1 tests/stance_icon_state.lua` after the power-bar suite. |
| `tests/toc_check.lua` | `REQUIRED_MODULES` gained `"stance_icon.lua"` (explicit newest-module pin; the disk-completeness sweep already covers it). |

**Not touched** (one writer per file): `main.lua`, `bars.lua`, `power_bar.lua`,
`hunter_ui.lua`, `classes/*.lua`, `tests/{bars,power_bar,hunter,main_init}_state.lua`,
`tests/options_load_state.lua`, `tests/appearance_defaults_state.lua`, `CHANGELOG.md`,
`README.md`, `Libs/`, `docs/`. `options_load_state.lua` / `appearance_defaults_state.lua`
do not pin a census of these keys, so they needed no edit; both pass unchanged (3889 / 183
checks) and the options walk validates the new widget's shape.

## 6. main.lua wiring seam (owned by the layout lane)

Filed text (and the exact form now integrated at `main.lua:1159-1173`):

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

Integration points verified in the tree (read-only by this lane): definition
`main.lua:1159-1173`; call from `ST:post_init` right after `self:init_aura_icons()`
(`main.lua:1247`); once-per-session `PLAYER_ENTERING_WORLD` retry guarded by
`self.stance_icon_world_retry_used` (`main.lua:1957-1959`). `main_init_state.lua`
(layout-owned) passes 1182 checks. My suite tests `S.init` directly, as the Lead
instructed; the call-site pin belongs to the layout lane.

## 7. Verification

### Red-first pins (isolated /tmp copy, `--exclude=Media/.git/docs/bench/desks`)

| red | result |
|---|---|
| module file absent | exit 1 — `FAIL the sandbox builds (stance_icon.lua + guard.lua load): … cannot open …/stance_icon.lua` |
| `stance_icon.lua` line removed from the TOC | exit 1 — 2 named FAILs (`toc: stance_icon.lua is listed…`, `… loads directly after power_bar.lua`) |
| `tests/run.sh` registry line removed | exit 1 — `FAIL harness: tests/run.sh registers the stance_icon_state suite` |
| first real-tree run before the TOC/run.sh/toc_check wiring | 247 checks, 5 failed (all five wiring pins) |

### Green counts (final tree)

- `lua5.1 tests/stance_icon_state.lua` → **PASS 277 checks**.
- Targeted suites, all PASS: `toc_check` 364/0 · `options_load_state` 3889/0 ·
  `appearance_defaults_state` 183/0 · `wiring_check` 916/0 + 1 accepted known defect ·
  `secret_guard_state` 524 · `main_init_state` 1182 · `power_bar_state` 230 ·
  `bars_state` 1272 · `hunter_state` 2197.
- **Final gate: `bash tests/run.sh` → 60 steps, 0 failed** (includes `luac5.1 -p` on every
  addon module and `luacheck .`).
- `luacheck .` in that run → **5 warnings / 0 errors in 107 files** (the wave-start
  baseline; my two files are 0/0).
- `wowlua_ls check .` → **0 errors**, 119 project warnings, **none in
  `stance_icon.lua` / `tests/stance_icon_state.lua`** (the tool exits 1 on warnings; the
  0-errors criterion holds). `lsp_diagnostics` per file during the work: module = 90
  hints (unannotated params/locals, the same families as `power_bar.lua`'s 71), suite =
  none; no `secret-*` diagnostics on either.

### Mutation proofs (isolation: `/tmp/opencode` copy excluding `Media/.git/docs/bench/desks`; restored and green after every mutant)

| # | mutant | observed |
|---|---|---|
| M1 | `evaluate` answers `false` where it must answer `nil` (unknown) | exit 1, 5 FAILs — e.g. `restricted: all-restricted unidentifiable rows answer nil (cannot answer)  (got false, want nil)` |
| M2 | end-of-list on any nil name, ignoring `restricted` | exit 1, 6 FAILs — e.g. `restricted: a restricted row above the stance does not truncate the scan  (got false, want battle_stance)` |
| M3 | index the id map before the `api.is_secret` guard | exit 1, 3 FAILs — `secret: no secret is ever used as a stance-map key` and `… (got secret value used as a table key, want battle_stance)` (the protected map raises) |
| M4 | require combat (drop the out-of-combat paint path) | exit 1, 9 FAILs — e.g. `placement: the icon is visible  (got false, want true)` |
| M5 | remove the `stance_icon_enabled = true` class default | exit 1 — `config: stance_icon_enabled ships ON in the shared class defaults` |
| M6 | alter one word of the power-bar description | exit 1 — exact-wording pin prints got/want |
| M7 | hide the driver together with the icon (re-introduces the hidden-frame defect) | exit 1, 7 FAILs — `init: the driver is shown (got false, want true)` and the hidden-icon failsafe pins |
| M8 | drop the no-anchor hide gate (render with no defensible position) | exit 1, 2 FAILs — `placement: with no anchor frame the update cannot render (nil) (got battle_stance, want nil)` |

Baseline in the isolated copy was green (277 checks) before and after every mutant.
M1–M4 are the brief's required mutants; M5–M8 prove the wiring pins and the Lead's two
review fixes.

### Lead review fixes (2026-11-18)

1. **Hidden frame ran no OnUpdate failsafe.** Fixed with the separate always-shown driver
   frame (never hidden); the icon frame alone shows/hides. New pin: with the icon hidden
   (no stance), the driver still ticks the failsafe and a later match shows the icon with
   **no event** (`tests/stance_icon_state.lua` §8; the sandbox's tick helper models the
   client's hidden-frame rule). Proof: M7.
2. **No-anchor fallback was the wrong side (UIParent middle-right).** Fixed: no anchor →
   icon hidden, no point set; the anchor appearing re-places it `RIGHT` of the anchor's
   `LEFT`, -2 px, and shows. Pins + M8.

The brief's test-list line "S.init creates one UIParent frame" is now two frames (icon +
separate driver) by the Lead's explicit design instruction; the suite pins both and pins
the driver shown.

## 8. Residual risks / UNVERIFIED (in-client items — the client proof is the operator's)

- **In-client behaviour is UNVERIFIED.** The icon's pixels/anchor position, strata/level
  feel, the restricted-aura path on WoW Forever, and the real TBC "stance gained without
  a UNIT_AURA event" recovery are offline-proven only in the modelled sandbox. No client
  was run by this lane.
- **DRUID forms are aura-id based, and that is UNVERIFIED in client.** The six form ids
  are matched through the same helpful-aura walk as every class; whether each client
  (notably Forever / SoD variants) reports the form as a `UnitAura` row is not proven
  here. The optional `_G.GetShapeshiftFormInfo` fallback was **not implemented** because
  its exact return arity per client branch could not be proven offline — it is documented
  in the module header as the reason, and the module answers `nil` rather than guessing.
  Do not claim druid forms are client-proven.
- **Mixed restricted scans.** Per the brief's literal contract, a scan that read at least
  one row and found no match answers `false` even if another row was restricted and
  unidentifiable. If that restricted row were in fact the active stance, `false` would be
  wrong. Only the all-restricted case answers `nil` (pinned). Accepted per the brief;
  flagged here as the known limit of the answer rule.
- **40-row scan cap.** A stance beyond 40 simultaneous helpful auras is not found
  (`false`). Same cap as `compat.scan_player_aura`; bounded-cost decision, documented.
- **Inert toggle on non-carrier classes.** The toggle is hidden for HUNTER (per the
  brief); on the other shipped class panels (MAGE/PRIEST/WARLOCK/DEATHKNIGHT/MONK/DH/
  EVOKER) it is visible but does nothing because the module creates no frame there.
  Filed as a follow-up: hide it for unsupported classes if the operator wants.
- **Driver cost.** The always-shown driver runs the failsafe scan once per second for the
  session once initialised (the brief's "a lost event cannot freeze the icon" requirement).
  Cost is bounded by the 40-row cap and the 0.15 s event throttle; no per-frame cost.
- **Deferred creation.** A login/reload that is still in combat at the first
  `PLAYER_ENTERING_WORLD` defers creation to the next world entry (the module cannot
  self-retry without a frame). `S.init` is otherwise safe to call twice.
- **`S.detail` is a reused table.** A consumer that needs to retain it must copy it; the
  contract says so in the module header.
- **wowlua_ls hints.** The module adds 90 hints (unannotated params/locals) in the same
  families the existing tree already has; 0 errors and 0 new warnings project-wide. No
  `---@` annotations were added because the surrounding house style does not annotate
  these modules and a wrong annotation would weaken, not strengthen, the secret checks.
- **Audit P2 (`compat.GetSpellInfo` unhardened) does not reach this module.** The lazy
  resolve pcalls the shim and treats a secret/non-string name or icon as "no answer yet"
  (`api.is_secret` then `type()`), so a restricted spell-info read can delay a texture but
  can never be used as a name key or painted. (The hunter's own `GetSpellInfo` consumer is
  the layout lane's H3, outside this lane.)

## 9. Owed / follow-ups (not in this lane)

- Hide the stance toggle on classes the module does not support (optional, operator's
  call).
- A `/st diag` stance line (not requested; module has no diag receipt).
- In-client check: the icon beside the MH bar in and out of combat, drag-follow, and the
  Forever restricted-aura case; a druid form check on every client to settle the
  `GetShapeshiftFormInfo` question before any fallback is written.
