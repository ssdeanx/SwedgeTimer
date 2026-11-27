# Brief — layout desk (bar stability, power bar always-on, hunter hand visibility, aspect icon)

Dispatched 2026-11-18 by the Lead. Read `AGENTS.md`, `CAIRN.md`, `desks/journal.md`
(the 2026-11-18 wave entry), `bench/lessons.md`, then this brief.

## Mission

Fix four operator-reported behaviours in one coherent layout change. The operator
plays the live client and asked for correctness over speed. Same version (2.2.2):
no version bump, no CHANGELOG/README edits, no `Libs/` edits, no `docs/swedge/` edits.

Baseline: clean tree at `dd29b7a`; `bash tests/run.sh` 59 steps / 0 failed;
`luacheck .` 5 warnings / 0 errors; `wowlua_ls check .` 0 errors / 119 warnings.

## Write scope (one writer per file — do not touch anything else)

- `main.lua`
- `bars.lua` (only if a hook is genuinely needed)
- `power_bar.lua`
- `hunter_ui.lua`
- `classes/hunter.lua`
- `tests/bars_state.lua`
- `tests/power_bar_state.lua`
- `tests/hunter_state.lua`
- `tests/main_init_state.lua`
- your own `desks/layout-2026-11-18/journal.md` + `.signals/`
- report `bench/layout_fix_2026-11-18.md`

Do NOT edit: `SwedgeTimer.toc`, `tests/run.sh`, `tests/toc_check.lua`,
`config_presets.lua`, `option_tables.lua`, `stance_icon.lua` (the stance lane owns
those), `docs/`, `Libs/`, `CHANGELOG.md`, `README.md`.

## Root causes already traced (verify them yourself before editing)

1. **Pop-then-jump on combat start (hunter).** `hunter_ui.apply_melee_stack` is
   called only from `ST.HUNTER.on_bar_update` (`classes/hunter.lua:1483` →
   `hunter_ui.on_bar_update`), which only runs for a *visible* bar. `ui.build` /
   `ui.init` (`hunter_ui.lua:663/762`) never apply the stack, and the always-running
   anchor tick (`ui.poll` / `tick_once`, `hunter_ui.lua:346/334`) does not either.
   The mainhand anchor therefore keeps its stale LibWindow row until the first
   visible tick after `main.lua ST:show_bar` calls `bar_frame:Show()` — the
   operator sees the bar at the old row, then it jumps under the ranged bar.
2. **Power bar** (`power_bar.lua`): `choose_anchor` (`:250`) requires a *visible*
   melee `bar_frame` (`frame_visible`, `:219`) and returns nil when both are
   hidden; `layout` (`:327`) re-points on absolute rect changes. The bar is hidden
   out of combat and re-anchors on the 0.25 s driver instead of following the
   never-hidden anchor frame.
3. **Hunter hand visibility** has no distance rule (`hand_visibility_needs_activity`,
   `main.lua:3200`; `handle_bar_visibility`, `:3372`). `self.in_melee_range` and
   `self.target_distance` are maintained by `update_range_state` (`:2975`) and are
   nil-safe.
4. **Hunter aspect icon** (`hunter_ui.update_aspect_icon`, `:1819`) is evaluated
   from `ui.update` only after the `ranged_ui_allowed` show-rule gate
   (`:1955`), whose `hide_all` hides the icon out of combat. Its aura read already
   uses `api.UnitAuraRaw` (10 values + an 11th `restricted` flag) but ignores the
   flag and does `if name ~= nil` before any secret check.

## Required changes

### L1 — Stabilise the melee stack before the first Show (and while idle)

- Add `ST.HUNTER.prepare_bar_show(self, hand)` in `classes/hunter.lua` next to
  `on_bar_update`: guarded `st.guard.run`-style call into
  `st.hunter_ui.apply_melee_stack(self)`; no-op when the module/stack is off.
- Add a generic dispatcher in `main.lua`, e.g.
  `ST:class_prepare_bar_show(hand)` → `local c = self[self.player_class]; if type(c) == "table" and type(c.prepare_bar_show) == "function" then st.guard.run(self, "class:<CLASS>:prepare_bar_show", c.prepare_bar_show, self, hand) end`.
  Call it in `ST:show_bar(hand)` after the built-frame guard and BEFORE any
  `show_hand_frames(...)` branch, so the layout is final when `Show()` runs.
- Apply the stack at build: at the end of `ui.init` after `ui.build` returns,
  call `ui.apply_melee_stack(self)` (guard `ui.ready`).
- Apply it on the always-on anchor tick: in `tick_once` (or `ui.poll`) call
  `ui.apply_melee_stack(self)` when `ui.ready`, BEFORE `ui.update`. This pins the
  melee rows after an out-of-combat ranged drag while the MH bar itself is hidden.
- Add a reentrancy guard `ui.applying_stack` around `ui.apply_melee_stack` (it
  calls `configure_bar_size_and_positions`, which can recurse if a hook is added
  later). Keep the function idempotent and cheap (existing exact-point compare).

### L2 — Power bar visible in and out of combat, anchored to a stable frame

- `usable_hand_frame` returns the hand's `anchor_frame` (the position carrier;
  `hide_bar` never hides it) instead of `bar_frame`, still gated on
  `ST:bar_is_enabled(hand)` and frame existence.
- `choose_anchor` no longer requires visibility; keep the bottom-most ROW rule
  (offhand row owns the slot when the class can use it, else mainhand).
- `layout`: set the point only when `pb.last_anchor ~= anchor`; the point is
  relative (`TOPLEFT` to the anchor's `BOTTOMLEFT`), so drags/resizes follow
  automatically. Keep width/height/fill/strata/level logic.
- `pb.resolve`: `why = "no-anchor"` only when no enabled hand anchor exists.
- Update the module header + option description (in `option_tables.lua` is the
  stance lane's file — file the exact text change for it, do not edit).
- Keep the restricted raw passthrough exactly as is (sanctioned sinks only).

### L3 — Hunter: melee hands hide at ranged, ranged hides in melee

- Add a generic override dispatcher in `main.lua` after the activity gate in
  `handle_bar_visibility`: `ST:class_bar_visibility_override(hand)` →
  `c.bar_visibility_override(self, hand)`; only an explicit `false` hides (write
  `hide_reason = "range"`); `true` continues to the normal show path; nil means no
  opinion. Never force-show.
- `ST.HUNTER.bar_visibility_override` (`classes/hunter.lua`):
  - return nil when practice owns the mainhand (`st.practice_ui.is_active()`);
  - return nil unless `self.has_attackable_target == true` and
    `type(self.target_distance) == "number"`;
  - mainhand/offhand: `false` when `self.in_melee_range ~= true`;
  - ranged: `false` when `self.in_melee_range == true` (so an armed Auto Shot
    cannot keep the ranged bar up in the dead zone);
  - everything else nil.
- Extend the `note_hand_hide_reason` token list (`main.lua:3335-3346`) with
  `range` and update `/st diag` docs only if the token is documented elsewhere.

### L4 — Hunter aspect icon: in and out of combat + secret-safe read shape

- Restructure `ui.update` so `ui.update_aspect_icon` is evaluated even when
  `ranged_ui_allowed` is false (out of combat, no target, show rule off): in the
  gate-false branch hide the ranged widgets and then run the aspect update; do not
  let `hide_all` be the last word when the aspect is wanted. Keep the aspect icon
  hidden when the hand/class is disabled, the option is off, or there is no match.
- Harden `update_aspect_icon`'s reader: unpack the full 11 returns
  (`name, icon, count, dispel, duration, expiration, source, stealable,
  nameplate, spell_id, restricted`); compute readable name/id with
  `api.is_secret(...)` BEFORE any nil comparison or table key; treat a row as
  end-of-list only when the ten values are nil AND `restricted` is false; a
  restricted row that cannot be identified is "keep scanning", never "absent".
  Never format, compare or table-key a secret. Keep the existing id-first,
  localized-name fallback matcher.
- The public shape is documented in the comment: the icon shows only for a
  readable identity; unknown/restricted hides without throwing.

## Tests (red-first, then green; mutation proofs required)

Add named pins, each of which fails on the untouched tree / a mutant:

1. `hunter_state` (or `bars_state`): after `ST.HUNTER.post_init(ST)` with the
   stack on and no `on_bar_update` tick, the mainhand anchor is already
   `TOPLEFT` relative to the ranged bar frame at `BOTTOMLEFT 0,-2` and the width
   is the ranged width. (Mutant: remove the `ui.init` apply.)
2. `hunter_state`: a stale mainhand anchor is repaired BEFORE the first
   `bar_frame:Show()` in `ST:show_bar("mainhand")` (spy/capture the point at
   Show time). (Mutant: remove the `prepare_bar_show` call.)
3. `power_bar_state`: with `bar_frame` hidden on both hands but anchor frames
   present and enabled, `pb.resolve` has no `why` and `pb.update` shows the
   frame anchored `TOPLEFT` to the anchor's `BOTTOMLEFT`; out of combat.
   (Mutant: revert to `bar_frame` + visibility.)
4. `hunter_state`: attackable target at 30 yd (`in_melee_range=false`) hides
   mainhand and offhand; at 3 yd (`in_melee_range=true`) hides ranged even with
   `auto_repeat_active=true`; `target_distance=nil` changes nothing; practice
   active leaves mainhand alone.
5. `hunter_state`: aspect icon shows with no target and the ranged show rule
   false; hides with `hunter_aspect_icon_enabled=false`; a restricted row above
   the aspect row does not truncate the scan; a secret name/spell id never
   throws and never matches.

Run each suite under `lua5.1`, then `bash tests/run.sh`, `luacheck .`,
`luac5.1 -p` on every changed file, and `wowlua_ls check .` (expect 0 errors).
Note: the stance lane is concurrently adding `stance_icon.lua` and a 60th step;
a transient suite count is acceptable in your report if you name it, but your
files must pass and your end-of-lane full gate must be recorded exactly.

Mutation proofs: copy the tree to `/tmp/...` (exclude `Media/`, `.git`, `docs`,
`bench`, `desks`), apply ONE mutant at a time, show the named FAIL + non-zero
exit, restore the copy. Never mutate the real tree.

## Report

`bench/layout_fix_2026-11-18.md` (new file; do not overwrite an existing bench
file): root cause with `file:line`, the diff summary, red-first evidence, green
counts, the mutation table (mutant → failing pin → exit), residual risks /
UNVERIFIED in-client items, and the exact option-description text the stance lane
must use for the power bar. Write `desks/layout-2026-11-18/journal.md` (worked on
/ current state / next step) and a `done` signal JSON in
`desks/layout-2026-11-18/.signals/`. Message the Lead with the report path and
gate counts when done. If blocked, write a `blocked` signal and say why; do not
paper over an unverified area.

## Standing rules

Never guess — verify against the code and tests. Preserve LF line endings. Keep
each module's file-scope locals under 190. All cross-client calls go through
`st.api`; the clock is `st.api.get_time()`. No `GetTimePreciseSec` outside
compat. No new warning may be introduced. One writer per file. Do not git.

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
