# buildout228 wowlua_ls — 26 in-scope warnings to 0 (2026-12-13)

BUILD lane, sole writer for main.lua, bars.lua, dashboard.lua, hunter_ui.lua,
power_bar.lua, stance_icon.lua, diag.lua (+ 2 test pins that had to follow).
No other files edited. Zero diagnostic-disable suppressions anywhere.

## Counts (exact quoted outputs)

BEFORE (live re-run at lane start; orchestrator capture was 53 files / 26 in-scope):

```
Checked 55 files (118,309 lines) in 1.7s (181 library files skipped)
  40 warnings (12258 hints hidden, use --severity hint)
EXIT:1
```

The 40 = the captured 26 in-scope + 14 in cast_bar.lua (12) / alert_group.lua (2),
files that landed after the capture (53 to 55 files) and are outside this lane's
write scope. They were not touched.

AFTER:

```
Checked 55 files (118,334 lines) in 1.5s (181 library files skipped)
  14 warnings (12255 hints hidden, use --severity hint)
```

Zero of the 14 are in owned files (filtered grep for
^(main|bars|dashboard|hunter_ui|power_bar|stance_icon|diag).lua empty).
Residual 14 = cast_bar.lua:210,237,239,359,462x2,484,489,682,868,880,881 +
alert_group.lua:498x2 — other lanes' files, routed to orchestrator.
Hints: 12,255 hidden, not chased (per brief).

luacheck on all touched files: Total: 0 warnings / 0 errors in 9 files, exit 0.
luac5.1 -p clean on all 7 addon files.

## Per-warning disposition

| Site (captured line) | Warning | Fix kind | Evidence / semantics |
|---|---|---|---|
| bars.lua:1110,1117 | undefined-field animate_frame on ST | @field animate_frame fun(self: ST, frame: Frame, name: string, opts: table?): boolean added to the ST class doc in bars.lua | Signature = landed ST:animate_frame(frame, name, opts) in main.lua (returns boolean). Annotation only. |
| main.lua:584,585 | undefined-field bar_entry_fade on SwedgeTimer | @field bar_entry_fade fun(self: ST, hand: string): boolean on ST in bars.lua + local @cast self any at the show_bar call site in main.lua (with rationale comment) | See "Overlay reverted" below: a @class SwedgeTimer overlay in main.lua closed the library class and surfaced pull_at/active_class warnings in classes/*.lua + practice_ui.lua (their lanes). Reverted; @cast is function-local, zero global side effects, comment-only runtime. |
| main.lua:96-98 | undefined-doc-param frame/name/opts | Moved the 3 @param lines (plus @return) from above ST:animate_ui_enabled() (no params — the doc block predated it) to above ST:animate_frame(frame, name, opts) | Pure annotation move; types Frame/string/table? as originally declared. |
| bars.lua:2548 | invalid-op + number? + number (paint_readable n) | Cast: floor((n --[[@as number]]) + 0.5) | Callers are type-guarded (paint_raw pips branch, paint_readable_or_unknown, set_style gated on mode=="readable" so state.n is set). Runtime byte-identical (cast is a comment). |
| bars.lua:2614 | type-mismatch text got number (text:SetText(value) restricted branch) | Cast: text:SetText(value --[[@as string]]) | Deliberately NOT tostring(): the raw (possibly secret) value must reach the sanctioned SetText sink exactly as before (power-bar contract; guide-secrets allows tostring on secrets but it would change the passed type/value the pins observe). Runtime byte-identical. |
| bars.lua:2447,2465 | need-check-nil asset string? (SetStatusBarTexture) | Cast at the producer: return texture --[[@as string]] in fetch_statusbar_texture | Producer already guarantees non-nil: nil/fetch-fail falls back to FALLBACK_STATUSBAR_KEY then CLIENT_WHITE_PIXEL. Runtime byte-identical. |
| dashboard.lua:572 x2, 4194, 4195 | undefined-field IsFocused on EditBox | Replaced with real API HasFocus at all 4 sites (type guard + colon call + pcall target) | Branch evidence below. The one intentional behaviour correction: the old guard never fired on any client, so focused boxes WERE clobbered/rebuilt — the exact bug the comments say the guard prevents. |
| dashboard.lua:2820,2828 (live 2840 x2 ops, 2848) | invalid-op comparisons on number? (pet/ammo to_display converters) | Split or-chain into early-exit type guard, then NaN/range check | LS does not narrow through type(v)~="number" or v~=v or v<=0 for the later comparisons; after the type early-exit it does. Condition order/results identical for every input (type check still first, NaN still second). |
| hunter_ui.lua:2099 | invalid-op <= / > on number? (pet_low_threshold) | Same narrowing split at the validator: type early-exit, then NaN/range early-exit, return t now number | Per brief: narrowed at the validator return (nil/invalid gives PET_LOW_DEFAULT_THRESHOLD 0.5, unchanged); no or-0 sprinkled at consumers. Consumer at :2144 (pct <= pet_low_threshold(db)) needed no change. |
| hunter_ui.lua:2411 | invalid-op < on number? (ammo_low_threshold) | Same narrowing split (nil/invalid gives AMMO_LOW_DEFAULT_THRESHOLD, else math.floor) | Return now number; consumer unaffected. |
| hunter_ui.lua:2471 | invalid-op <= on number? (count <= ammo_low_threshold(db)) | low = type(count) == "number" and count <= ammo_low_threshold(db) | count is number? from ammo_state's tuple (ready implies numeric count by construction). Guard makes low=false instead of erroring on the unreachable nil case; reachable behaviour identical. |
| power_bar.lua:543,546 | type-mismatch interpolation string vs Enum.StatusBarInterpolation? | Pass the enum via compat-style rawget: local enum = rawget(_G,"Enum"); local sb = enum and enum.StatusBarInterpolation; local immediate = type(sb)=="table" and sb.Immediate or nil; then SetValue(selected.cost, immediate) | Branch evidence below. Absent table gives nil = API default Immediate (SimpleStatusBar docs Default="Immediate"). |
| stance_icon.lua:793 | need-check-nil field access on nil (frame:CreateFontString inside pcall closure) | Cast: (frame --[[@as Frame]]):CreateFontString(...) | A nil-guard inside the closure was tried first and did NOT clear it (LS types the upvalue nil inside the closure). Runtime byte-identical; frame is non-nil there by construction (created above or pre-existing S.frame). |
| diag.lua:1461 | nil-index possibly-nil key any? (COMBO_CLASSES[class]) | Split or-chain: type early-exit, then table test | Identical results/output ("combo na") for every input; non-string class still short-circuits before the index. |

## Branch evidence

IsFocused: git grep IsFocused origin/forever -- Interface/* gives ZERO hits (also zero
on classic_era). The real EditBox focus query is HasFocus:
origin/forever SimpleEditBoxAPIDocumentation.lua:408 Name = "HasFocus" (bool return),
used throughout branch code (e.g. Blizzard_SharedXML/Shared/Scroll/ScrollTemplates.lua:131
ScrollingEditBoxMixin:HasFocus; EventEditBox.lua:49 self:HasFocus()).
classic_era: SimpleEditBoxAPIDocumentation.lua:401 same. Replaced, per brief.

StatusBarInterpolation: present on classic_era too —
classic_era SimpleStatusBarConstantsDocumentation.lua:20-28 (StatusBarInterpolation,
Immediate EnumValue 0) and used as Enum.StatusBarInterpolation.Immediate in
classic_era Blizzard_EncounterTimeline:746; same on origin/forever (:27, and
Blizzard_AuraContainer:58). Rawget fallback to nil retained anyway (when-available rule).

## Overlay reverted (why main.lua has @cast, not a SwedgeTimer field block)

First attempt added a @class SwedgeTimer overlay with both fields in main.lua.
Result: warnings migrated to classes/hunter.lua:5611, classes/paladin.lua:6980,
classes/rogue.lua:3829 (pull_at) and practice_ui.lua x7 (active_class/pull_at) — the
overlay closed the library-typed class those files legitimately index dynamically.
Reverted the overlay entirely; those collateral warnings vanished (verified by re-run),
and the function-local @cast self any clears the 2 main.lua sites with no global
effect. The bars.lua ST fields (animate_frame, bar_entry_fade) remain — they match how
every other cross-file ST method is declared in that class doc.

## Tests (2 pins followed, mutation-proven)

- tests/dashboard_state.lua: mock w:IsFocused() becomes w:HasFocus() (real API the
  production guard now calls). Mutation: reverting dashboard.lua HasFocus to IsFocused
  (sed, backup/restore) gives 3 FAILs (diag-pane rebuild-under-caret, blur-resume,
  slider Sync overwrite "got 450 px, want 123"); restored gives 659 checks, 0 failed.
- tests/power_bar_state.lua: harness now sets _G.Enum = { StatusBarInterpolation =
  { Immediate = 0 } } (production rawget(_G,...) skips the setfenv metatable, so
  env.Enum was invisible — first run FAIL "got nil, want 0"); pin now expects 0.
  Mutation: reverting production to "Immediate" string gives FAIL "got Immediate,
  want 0", 1 of 444 failed; restored gives PASS 444 checks.

## Focused suites (final)

- smoke: 251 checks, 0 failures
- bars_state: PASS bars_state.lua (1372 checks)
- power_bar_state: PASS power_bar_state.lua (444 checks)
- dashboard_state: 659 checks, 0 failed
- hunter_state: PASS hunter_state.lua (2418 checks)
- stance_icon_state: FAIL stance_icon_state.lua: 1 of 319 checks failed — PRE-EXISTING,
  not this lane: pin "toc: stance_icon.lua loads directly after power_bar.lua" breaks
  because another lane inserted cast_bar.lua between them in SwedgeTimer.toc (toc diff
  shows +cast_bar.lua/+alert_group.lua; this lane never touched the toc). Route to
  cast_bar lane / orchestrator.
- diag_state: PASS diag_state.lua (502 checks)

## wowlua_ls mutation sanity

Single-file check is rejected (Not a directory: .../bars.lua), so: copied tree to
/tmp/opencode/wowlua_mut (tar, .git/bench/desks excluded), deleted the one added
@field animate_frame fun(self: ST, ...) line from the copy's bars.lua, re-ran:

```
bars.lua:1111:18: warning[undefined-field] undefined field 'animate_frame' on class 'ST'
bars.lua:1118:17: warning[undefined-field] undefined field 'animate_frame' on class 'ST'
```

At least 1 warning returns without the field, so the annotation is load-bearing.
Copy removed after capture.

## Files touched by this lane

main.lua (doc move, @cast + rationale comment), bars.lua (2 ST fields, 3 casts),
dashboard.lua (HasFocus x4 sites, 2 converter narrowing splits),
hunter_ui.lua (2 validator splits, 1 consumer guard), power_bar.lua (enum rawget + 2 call
sites), stance_icon.lua (1 cast), diag.lua (1 guard split),
tests/dashboard_state.lua (1 mock line), tests/power_bar_state.lua (Enum harness + 1 pin).
Suppressions used: none. No git ops.