# Deep audit — 2.3.2 wave record (2026-12-20/21)

## Scope and method

Enterprise-grade read-only audit of the full SwedgeTimer tree, followed by confirmed fixes shipped as **2.3.2**.

- Seven read-only lanes traced: core/compat/swing, bars/display, HUDs/auras, class modules and pure engines, config/options/dashboard/practice/diag, tests/TOC/cross-client, plus continuations for `hunter_ui`/`forever_guide`/`weave` and the `option_tables` 1–4300 + dashboard/practice/diag ranges.
- Every HIGH/MED lane claim was re-verified against the code before fixing. Several lane claims were disproven and dropped (below).
- Client-truth checks used the local `wow-ui-source` branches (`origin/forever`, `classic_era`, `classic_anniversary`, `classic_titan`, `live`) and the WoW MCP icon/API indexes.
- New or changed pins were mutation-proven on isolated copies under `/tmp/opencode` where noted.
- Baseline before fixes: checkpoint commit `aab2299 feat: major update` already contained the in-progress 2.3.1 wave; audit fixes landed on top as uncommitted working-tree changes for operator testing.

## Outcome

Version bumped to **2.3.2** (`SwedgeTimer.toc` + `main.lua`), `whats_new.lua` entry added and oldest trimmed to keep five releases.

Offline verification at close: `bash tests/run.sh` — **67 steps, 0 failed**; gate-internal luacheck **3 warnings / 0 errors / 121 files** (the standing baseline: `bars.lua` shadow, `classes/hunter.lua` unused count, `tests/druid_state.lua` unused loop variable).

All behaviour remains **in-client UNCONFIRMED** — see HU-45 in `hands-up.md`.

## Workstream A — HUD ownership

- **Water Shield:** Forever id `408510` now tracks in the shaman **long-buff** aura row. It was first placed in the short `BUFFS` list in this wave; review caught that its 600 s duration exceeds the short row's strict 181 s cap and can never paint there (the trap documented in `aura_icons.lua` itself), so it was moved to `A.LONG_BUFFS.SHAMAN`. Stance icon still owns identity/count only.
- **Lightning Shield:** Class Tools no longer paints the charge count (`show_stacks` removed); the stance icon owns identity/count, Class Tools owns duration.
- **Summon Hawk (operator order 2026-12-21):** the two guardians are **Main HUD** slots (`summon_hawk_1` / `summon_hawk_2` in `forever_guide.lua`), each with its own countdown driven by the CTH cast recorder (`class_tools_hud.get_hawk_entries`). The previous Utility HUD pair (`utility_hud.lua` hawk slots + the per-entry recorder paint branch + `COLOR_HAWK_1/2`) was removed. The evaluator emits the next free guardian slot (count 0/unknown → slot 1, count 1 → slot 2, count 2 → none). The aggregate `hawk` Main slot was removed; the two guardian spells share one id ladder in `FG.SPELLS` (the no-id-claimed-by-two-names test invariant carries an explicit shared-ladder exemption for exactly these two entries).
- **Rapid Fire + Bestial Wrath:** removed from the classic Main HUD (`classes/hunter.lua HUD_SLOTS`) — both are long class cooldowns owned by the right Utility (cooldown) HUD. Main HUD is rotation-only. Forever already excluded `rapid_fire` via `MAIN_HUD_EXCLUDE`; classic templates/defaults/option widgets for the dead Main toggles were re-cut to match.
- **Aspect of the Hawk** untouched throughout: separate identity surface (`aspect_hawk`), never conflated with Summon Hawk.

## Workstream B — config / options

- Warrior/rogue ranged `font_size = 10` shipped as a dead key (`bars.lua` reads `text_size`). Preset keys were restored exactly as shipped (no behaviour change for fresh profiles beyond the migration); new one-time migration `migrate_ranged_font_size_232` (chained through the sizing pass) carries an exact saved `font_size == 10` to `text_size = 10` only when no `text_size` is saved. Player picks survive.
- `bar_y_offset` (MAGE/PRIEST/WARLOCK) and `has_class_options` (PALADIN) removed — no consumer.
- `show_gcd_markers` remains a shipped preset key restored for parity; it still has no reader (`gcd1a/1b_marker_enabled` carry the setting).
- Unreachable solid/texture border disablers removed. `ST.borders_preset` remains built but unregistered — the dashboard's Bar Border section owns border width/texture/color.
- Dashboard slider ranges aligned with options/engine: `guide_rip_min_cp` 2–5, `guide_execute_pct` 5–35.
- `power_bar_height` getter fallback and description corrected 14 → 15.
- `panel_title` now actually renders the class name (`string.format` had no `%s`).
- GCD marker preset nits: bottom-marker colour description corrected; duplicate `order = 1.6` → `1.61`.

## Workstream C — secret / nil hardening (Forever focus, no-op elsewhere)

- `compat.lua`: every raw `issecretvalue` call site now goes through the throw-aware `api.is_secret` (the raw probe remains only inside that wrapper). Verified 68 call sites converted; syntax checked.
- `swing_source.lua`: uses compat's `api.is_secret` when present, with a local fail-closed pcall fallback for sandboxes.
- `IsEventValid` probes pcall-wrapped: new tri-state `probe_event_valid` in `main.lua` preserving each site's absent-probe policy; `enemy_swing.lua` probe pcall'd with family-gate fallback on throw only.
- `main.lua`: ranged speed read via `api.UnitAttackSpeed`; `player_guid` stored via `api.UnitGUID` (restricted read degrades to nil).
- Hunter cast identity: `read_live_cast` distinguishes a **present-but-restricted** name/id (fail closed to the Auto Shot window) from a **legitimately absent** id/name (older classic payloads — a normal named cast still paints). `read_secret_cast` only hands downstream a name/id when both are present and readable. Width reads go through `readable_width`; the Rapid Fire bar keeps its last known width instead of collapsing to 0.
- Drag-save geometry guarded before arithmetic in `hud.lua` and `rotationtext.lua` (rotationtext resolves `api.is_secret` into a local first — a nil `api` on a load-order edge cannot throw inside `OnDragStop`).
- Both side HUDs prove `start` readable via the shared `hud_shared.start_readable` before testing it; absence of `canaccessallvalues` no longer disables the cooldown fallback.
- Forever GCD echo in `forever_guide.lua` probes `g.expires`/`g_dur` with `api.is_secret` before arithmetic/comparison.
- Tint defaults made consistent: `hud_mana_tint` / `hud_range_tint` in all five class providers and `hud_glow_enabled` read shipped-on (`~= false`, matching `config_presets` defaults of `true`); misleading “opt-in” comments corrected. Warrior W7 pins strengthened: the glow-probe skip is asserted separately from the always-on tint read, and the empty-stamp fallback now asserts exactly tint+fallback reads.

## Workstream D — robustness

- **Utility HUD (D4):** `SPELLS_CHANGED` re-lays out only when the known-set actually flips (snapshot before invalidation, compare after); race-token transitions still rebuild.
- **Utility HUD (D5):** race rebuilds retire icons into `UH.icon_pool` (hidden, unparented, latches cleared) and `create_icon` reuses pooled frames — no orphaned frame sets; pool bounded by the live icon count.
- **Hunter UI (D3):** `ui.build` is atomic — widgets and spell tokens are built into locals and published to `ui.*` only once everything exists, with layering sync before widget creation (child frame levels preserved); a mid-build throw publishes nothing and the per-tick retry cannot orphan frames. The tick quarantine is recoverable: it clears the installed latch so the next claim reinstalls the hook (failure counter preserved for diag/tests). `ui.reset_ready()` provides the profile/hand rebuild seam.
- **Practice (D6):** `begin_progress_session` keeps a live session on re-entry instead of overwriting it (mode handoffs no longer discard graded attempts / completion bonus).
- **Practice (D7):** `energy_update` advances `last_update_at` only when regen actually accrues or on first baseline; repeated/backward timestamps grant nothing and cannot re-grant a span.
- **Practice (D8):** harness `begin_session` builds windows and runs `spec.begin` (pcall'd) before committing `active`; `tick_session`, `scenario_event`, and `end_session` pcall their spec hooks — a throwing hook never escapes and never half-commits.
- **F1 dedupe (`hud_shared.lua`, new TOC line before `hud.lua`):** one implementation of `prepare_text_binding`, `update_text_color_curve`, `release_text_binding`, `apply_text_shadow`, `suppress_external_cd_text`, `set_border_color`, `apply_native_duration_object`, `layout_icon_borders`, `hud_save_position`, and `start_readable`, consumed by Main (via thin adapters preserving its tick/colour conversion), Utility, and Class Tools. Sandbox module lists in `hud_state`, `forever_hud_gate_state`, `rogue_state`, `utility_hud_state`, `class_tools_hud_state`, and `forever_hud_templates_state` load it first. Mutation proof: breaking the shared binding build fails all three HUD suites.
- **F2 dead state:** removed write-only `main.lua` fields with no reader anywhere (`has_ranged`, `mh/oh/ranged_timer`, per-hand `inactive_timer`, `gcd.started`, `gcd2_*` writes, root-level `gcd1_*` fields, `last_swing_delta` store). `gcd1_*` under `self.gcd` (read by `bars.lua`) unchanged.
- **Shaman weave (C10):** cast-start swing speed and end stamp are held for the whole cast (`weave_cast_swing_speed` / `weave_cast_swing_ends_at`, initialised in `post_init`, cleared on end) so the marker fraction and clip amount are measured on the cast-start swing after a rollover.

## Workstream E — tests

- New pins: hunter secret-identity guard (Z4b) + absent-id cast (Z4c); shaman cast-start axis hold (8b, marker offset asserted); refused-probe containment for the swing engine; throwing `IsEventValid` containment for init; `api.is_secret` throw case; ranged font migration (incl. chain + idempotence); Utility D4/D5 (gated layout counts, pooled-frame reuse); practice D7/D8 (backward clock, throwing spec hooks); dashboard icon white-square pin.
- Mutation proofs run on isolated copies: ownership pins, font migration, C1 (both directions), C3, C4, C5, C10, shared-binding (all three HUD suites), dashboard icon tint.
- Disproven lane claims (no change made): `UnitExists`/`UnitCanAttack` secret throws (Forever docs declare no `SecretReturns` for either); the `design_grid` “stored 0 coerced to 24” claim (`0` is truthy in Lua — kept a contract pin instead); the aura-defaults “double source” claim (a cross-pin already exists in `aura_icons_state`); the proc-alert toggle-read inconsistency (consumers already match the widgets).
- `lrc_guard_state` (E8): scratch files now live in a per-run unique dir under `$TMPDIR` and are removed on exit; a read-only temp root reports a named check failure instead of aborting the suite.

## Dashboard spell icons

- Root cause of the white squares: `card:Sync()` called `SetColorTexture(1,1,1,1)` on the icon texture after `SetTexture(tex)`. On modern clients `SetColorTexture` **replaces** the region texture with a flat colour, so every resolved icon painted white. Sync now clears the tint with `SetVertexColor`; `set_tex_color` likewise prefers the vertex tint. The test stub now models replacement semantics, and a pin asserts resolved icons are never colour-replaced. Mutation-proofed.
- Verified with the WoW MCP icon index: all 26 dashboard `fallback_texture` paths exist; Rapid Fire's `-fire` icon is FileDataID 2065620 (`inv_rapidfire`) and Aspect of the Hawk is 612362 (`spell_hunter_aspectofthehawk`) — both resolve. Forever `C_Spell.GetSpellInfo` returns a `SpellInfo` table with `iconID`/`originalIconID` (wow-ui-source `origin/forever` SpellDocumentation), which compat already maps correctly; no resolver change was needed.

## Spell-ID documentation corrections (F3)

- **20375 is Seal of Command on Era too.** The older “Crusader on Era” reading (rotation-gap corpus) was refuted by `bench/paladin_apl_utility_build_2026-10-20.md` §3 C3 (1.15 spell tables put 20375 in the Retribution skill line; Classic sim SoC table starts at 20375; Era Crusader ranks are 21082/20162/20305/20306/20307/20308). Paladin comments corrected; `soc_ids` behaviour unchanged.
- `sob` guide slot: `name_suffix = "IconBlood"` is the frozen archive frame name; the id there is Righteousness (21084) on Era/Forever and Divine Storm on Wrath. Commented at the slot.
- Hammer of Wrath ladders intentionally differ: `classes/paladin.lua how_ids` includes the TBC rank 27180; `forever_guide.lua` deliberately omits it (Forever's own spell data). Commented at the Forever table.
- Hunter steady-shot comment corrected (56641 is not a TBC fallback; it remains the retail-line/Cata/Mists id by design in the per-family table below it).

## Docs updated with this wave

- `CHANGELOG.md` — `[2.3.2]` section (ownership, dead settings, nil-safe defaults, AceDB, robustness, secret hardening, docs/tests).
- `README.md` — v2.3.2 block at top; v2.3.1 demoted to “Previous Release”.
- `whats_new.lua` — 2.3.2 entry (five-release cap respected).
- `AGENTS.md` — HUD ownership paragraph: Summon Hawk guardians are Main slots, Water Shield duration is in the long-buff aura row, Rapid Fire/Bestial Wrath are Utility-owned.
- `hands-up.md` — HU-45 (in-client proof) corrected to match shipped behaviour.
- Stale comments fixed in code: `diag.lua` spec header, `hunter_ui.lua` strip/reserve comments, `aura_icons.lua` reserve derivation.

## Still open / residuals

- **In-client verification (HU-45):** everything above is offline-verified only. Copy-test targets: Main `summon_hawk_1/2` counting independently, Water Shield in the long-buff row, dashboard icons painting real art, Rapid Fire/Bestial Wrath only on Utility (classic), weave marker across a rollover, no errors under Forever restriction (`/st diag`).
- **Cata/Mists deprecated** (operator, 2026-12-21): no engine-matrix rows or new work for them. The `## Interface` entries (40402, 50500) and compat branches stay untouched until removal is ordered.
- `show_gcd_markers` remains a shipped preset key with no reader (restored for parity; `gcd1a/1b_marker_enabled` carry the setting).
- `ST.borders_preset` remains built but unregistered by design (dashboard owns border settings); only its unreachable disablers were removed.
- Guide-settings / `inputs_unknown` tail duplication across class modules (F1 remainder) and the pet-badge anchor chains in `hunter_ui.lua` were not consolidated in this wave.
- Stray unreferenced `rogue.png` at the repo root was deleted during the wave; nothing shipped references it.

## Verification commands

- `bash tests/run.sh` → 67 steps, 0 failed (includes `toc_check`, `wiring_check`, and the gate-internal luacheck step: 3 warnings / 0 errors / 121 files).
- Targeted suites per workstream as listed in the CHANGELOG Tests bullet.
- Client-truth spot checks: `wow_icon_search` (all dashboard fallback textures + `inv_rapidfire` 2065620 + `spell_hunter_aspectofthehawk` 612362), `wow_api_search` (Forever `C_Spell.GetSpellInfo`, `UnitCastingInfo`, `C_UnitAuras.GetAuraDataByIndex`, `issecretvalue`), and wow-ui-source branch reads for `SpellInfo` / `UnitExists` / `UnitCanAttack` secrecy.
