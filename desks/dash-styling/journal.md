# Dash-styling — Journal

## 2026-12-13 — Desk opened + lane complete
- **Purpose:** BUILD lane v2.2.8 — TacoTip dashboard styling deltas (section headers/descriptions, slider progress deltas, exit fade + tab crossfade + reduced-motion gate) and the What's New login popup (new `whats_new.lua`). Sole writer for `dashboard.lua`, `whats_new.lua`, `config_presets.lua`, `config.lua`, `main.lua` (gate/trigger lines only), `SwedgeTimer.toc`, `tests/dashboard_state.lua`. Diagnostics tab, `option_tables.lua`, `diag.lua`, consumers, `Libs/` untouched; no git ops; focused suites only.
- **Worked on:** (1) `create_section_header` band+pill+rule+desc helper; all 7 bare headers converted with -12px desc-inset compensation in placers. (2) Slider: StatusBar fill, numeric EditBox (sanitised parse, focus guard), wheel/Shift×5, right-click reset + modified dot where a default is wired (tune/glob/style wrappers + Bars direct + pet-low). (3) `animate_ui` gate inside `ST:animate_frame` (rawget), `ST:animate_frame_stop` door, exit fade with stale-finish immunity, alpha-only tab crossfade, Overview toggles. (4) `whats_new.lua` data (pending 2.2.8 + shipped 2.2.7/2.2.6) + pure gate/controller; popup builder with chips/hero/pool/useful/footer; PEW 2s schedule + combat defer to REGEN flush; `/st whatsnew`. (5) Steers: pet-low preset true + toggle + threshold slider (5-90% ⊂ consumer (0,1]); costseg preset true in shared class_defaults (traced per-class table via `ST:get_class_table()`) + Bars toggle mirroring `== true`.
- **Current state:** dashboard_state 620/0, smoke 251/0, toc_check 377/0, luacheck 0/0 on touched files. Mutations killed on `/tmp/opencode/dashmut/` copy: M1 version gate inverted, M2 motion gate removed, M3 exit finish removed, M4/M5 steer presets flipped — all exit 1 with named FAILs; pristine restored green, scratch removed. One real bug caught+fixed (gsub count into tonumber).
- **Next step:** orchestrator diff inspection + full harness + checkpoint commits (incl. TOC). In-client probes C1/C2/C4/C5 + slider thumb layering remain (bench report §Residuals). Deviation flagged: profile defaults in `config.lua` (study iii3), not `config_presets.lua`.

## 2026-12-13 — [signal:done] dash-styling lane complete, handed to orchestrator
- Evidence: bench/buildout228_dash_styling_2026-12-13.md (per-item deltas vs TacoTip cites, What's New sources, steer traces, test/mutation table, residuals).

## 2026-12-13 — Follow-up steer: pandemic glow surface
- Traced `A.option_pandemic_glow` → per-class table via `ST:get_class_table()`; `A.DEFAULTS` never consulted for this key (nil-db hardcodes true), and aura_icons_state sync pins are per-key (no set equality) — preset-only in shared `ST.class_defaults` aura block is correct; optional A.DEFAULTS symmetry filed for orchestrator/aura lane.
- Landed: preset `aura_icons_pandemic_glow = true`, "Pandemic Border Glow" dashboard toggle (HUD tab, `~= false` getter, reload caveat in tip), §12 pins. dashboard_state 627/0, appearance 416/0, aura_icons 1753/0, luacheck 0/0; M6 preset-flip mutation killed (exit 1), pristine green. FOLLOW-UP section appended to bench report.

## 2026-12-13 — Follow-up steer #2: hunter reminders surface (feed/ammo)
- Verified consumers first: gates `== false` hides (`hunter_ui.lua:2337,2451`); ammo threshold accepts any number >=0 floored, nil/invalid → 100 (`:2409-2415,168`).
- Landed: HUNTER presets feed=true, ammo=true, threshold=100; dashboard Pet Feed Warning + Ammo Badge toggles beside Pet Low Warning; Ammo Low Threshold slider 0-1000 step 10 with consumer-mirroring display validation + reset-to-100. §12 pins incl. exactly-once hunter-only occurrence checks.
- Evidence: dashboard_state 655/0, appearance 416/0, luacheck 0/0; M7 (feed preset flip) + M8 (threshold 100→60) killed on /tmp copy (exit 1, named FAILs), pristine restored green. FOLLOW-UP #2 appended to bench report.

## 2026-12-14 — REPAIR: slider OnMouseButtonUp in-client crash
- Root cause (evidence): "OnMouseButtonUp" is zero-hit in Interface trees of origin/forever + origin/live + classic_era; real handler is OnMouseUp(self, buttonName, isDown). Creation order put the fault at :650 after legal OnValueChanged/OnMouseWheel.
- Fix: sl:SetScript("OnMouseUp", ...) at dashboard.lua:655 (bare slider has no template Scripts block to clobber — UISliderTemplate forever:330). Full SetScript audit of dashboard/alert_group/cast_bar: all other sites legal; alert/castbar reported only.
- Mock hardening: per-kind allowed-script sets; SetScript/HookScript raise bad-argument like the client. dashboard_state 669/0, smoke 251/0, luacheck 0/0, wowlua_ls clean. M9 revert-fix reproduces operator traceback offline (exit 1); M10b permissive-mock world builds silent except fidelity pins. REPAIR section in bench report.
