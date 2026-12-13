# v2.2.8 build lane: Forever debuff-bar dedupe + aura P1 ids (2026-12-13)

Lane: dedupe-auras (sole writer for its files). Operator order: "class debuff bars
should be off and it should be using the auras" — interpreted (caller, subordinate):
on WoW Forever the class-internal debuff bars turn OFF by default and the Forever
aura rows (`aura_icons.lua`) own duration display; classic families unchanged.

Baseline: HEAD `3711230`, gates 64/0 (orchestrator). Every cite below was re-read
in-tree by this lane (post-commit line numbers; audit line numbers in
`bench/audit228_synthesis_2026-12-13.md` §3/§8 and `bench/audit228_auras_2026-12-13.md`
§2-4 were treated as claims and re-verified).

## Files changed (9, all in write scope)

| File | + | − |
|---|---|---|
| `aura_icons.lua` | 14 | 6 |
| `config_presets.lua` | 24 | 11 |
| `config.lua` | 90 | 0 |
| `classes/druid.lua` | 8 | 2 |
| `tests/aura_icons_state.lua` | 37 | 10 |
| `tests/appearance_defaults_state.lua` | 132 | 0 |
| `tests/druid_state.lua` | 50 | 1 |
| `tests/warrior_state.lua` | 5 | 1 |
| `tests/shaman_state.lua` | 5 | 1 |

No off-limits file touched. No new suite (existing suites fit), so `tests/run.sh`
untouched. No git add/commit/stash; full harness not run (orchestrator reconciles).

## A) Aura-row P1 ids (each cite-verified before adding)

1. **Rogue Death Mark 1325758 (+ talent 1316709).** APL casts it:
   `docs/apls_forever_2026-12-10/rogue/dps/default.apl.json:27` castSpell 1325758
   rank 4, `:16` dotIsActive 1325758. Guide table `forever_guide.lua:192`
   `DEATH_MARK ids = {1316709, 1325756, 1325757, 1325758}`. Row had only
   1325756/1325757. **1316709 INCLUDED**: the APL uses it only as `talentIsKnown`
   (never an aura), but the row's own precedent includes talent-record ids as
   harmless members (Maelstrom record 408498, aura_icons.lua buffs, comment
   "harmless if not an aura"; Flurry talent 12319), and this row's unit is `target`
   with filter `HARMFUL|PLAYER`, so a player talent record can never paint there.
   Rejected: excluding it (loses parity with the guide table for zero gain).
2. **Druid Prowl 9913.** Forever APL gates on the aura by name
   (`docs/apls_forever_2026-12-10/druid/feralcat/adaptive.apl.siml:56,106,170`);
   the id cite is the class's own FOREVER-gated def `classes/druid.lua:1182-1188`
   (`ids = get_tab({ 9913 })`, comment citing `auraIsActive(9913)`). Absent from
   both aura rows and from stance forms (grep verified).
3. **Paladin Righteous Fury 25780.** Prot APL prepull `cast righteous_fury`
   (`docs/apls_forever_2026-12-10/paladin/protection/default.apl.siml:5`); class
   scan `classes/paladin.lua:657` (`spell_id == 25780`); guide
   `forever_guide.lua:177`. Added to buffs only. Note: the guide table also lists
   407627 — NOT added (brief list is 25780 only; see residuals).
   **JotC 21183** added to debuffs (class `jotc_ids` `classes/paladin.lua:2427`
   already carries it; row carried only 20188/20300-20303). Duration reconcile is
   comment-truth only: class max-rank full length is 20 s
   (`JOTC_MAX_RANK_FULL`, classes/paladin.lua:2788 region, comment :2763-2765);
   the row comment previously asserted "Forever: 40 s" for the JotC line. The row
   is client-timed, so the line now cites the class 20 s and asserts no Forever
   length. No family duration invented.
4. **Warrior Battle Shout ladder.** The brief pointed at `classes/warrior.lua:6266`,
   whose table is `{6673, 11549, 25289}` — a WRATH-gated practice subset that
   omits 11551, the very id the Forever APL casts/refreshes
   (`docs/apls_forever_2026-12-10/warrior/dps/arms.apl.json:7,45,63`, also
   fury/fury_2h/protection). Following it literally would have failed the Forever
   purpose. Added the union: class aura-scan ladder
   `WARRIOR_BATTLE_SHOUT_IDS` (`classes/warrior.lua:96-97`:
   6673, 5242, 6192, 11551, 25289, 2048, 47436) + sim ladder cite at
   `classes/warrior.lua:633-634` (adds 11549, 11550) = 9 ids. 11551 is Forever;
   classic-only ranks are harmless set members (the row's established pattern).
   **Cap:** `BUFF_MAX_DURATION` 180 → **181**. Semantics VERIFIED offline on
   `origin/forever` (e52e9b10a, 1.60.1): `Blizzard_AuraContainerUtil.lua:157-163`
   `DoesAuraPassCandidateFilters` excludes when
   `auraData.duration > candidateFilters.maxDuration or auraData.duration == 0`.
   Two consequences, both load-bearing: (i) the comparison is strict — a 180.0 s
   aura at cap 180 PASSES (the audit's "would hide" is wrong at exact equality);
   (ii) permanent (0 s) exclusion holds for ANY non-nil cap, which is what keeps
   talent-record ids invisible. Rejected: removing the cap (permanents paint);
   raising to 1800/3600 (admits every long buff in the lists — speculative, and
   would let RF-class durations in without evidence). 181 is the minimal raise:
   Battle Shout (Forever lists 180 s, `classes/warrior.lua:107-115`
   `WARRIOR_BATTLE_SHOUT_FOREVER_FALLBACK`) paints with margin, permanent
   exclusion unchanged.
5. **Coverage check for deduped bars (A5).** Class-side id sets re-read and
   compared against the rows:
   - Warrior DW class `{12721}` ⊂ row; Sunder class (`classes/warrior.lua:1932`)
     identical to row; TC identical; Demo identical.
   - Warrior Rend class (`classes/warrior.lua:1940`) carries **25208, 47465**
     missing from the row → added (genuinely missing per A5).
   - Druid Rip class set identical to row; Rake identical after the 9904 fix (C).
   - Shaman FS class `WEAVE_FLAME_SHOCK_IDS` (`classes/shaman.lua:441-444`)
     carries **25457** missing from the row → added.
   - Paladin JotC 21183 missing → added under (3).

## B) Class debuff bars OFF on FOREVER

Trace (each read site verified): warrior bars read via `db[def.option]`
(`classes/warrior.lua:3254`, `== false` hides); druid (`classes/druid.lua:1802,1829`,
`~= false`/`== false`); shaman (`classes/shaman.lua:2057`, `~= false`). All respect
an explicit `false`, so default+migration both land.

- **Fresh defaults** (`config_presets.lua`): new load-time local
  `FOREVER_DEDUPED_BARS_OFF = st ~= nil and st.family == "FOREVER"` (compat loads
  at TOC line 26, config_presets at 76; syntax in `SwedgeTimer.toc`). The eight
  deduped keys (warrior ×5 `:1783-1791`, druid Rip/Rake, shaman FS) now read
  `= not FOREVER_DEDUPED_BARS_OFF` — false on Forever, true everywhere else
  (nil family in sandboxes = classic, preserving offline behaviour).
- **Migration** (`config.lua`, new `ST.migrate_forever_debuff_bars_228`, flag
  `forever_debuff_bars_228`): FOREVER family only; flips ONLY an exact saved
  `true` on the eight keys to `false`; deliberate `false` untouched; absent rows
  never created (`rawget(profile, token)` with literal tokens — the
  `migrate_appearance_defaults` pattern; no `ST.<CLASS>` references, wiring_check
  §10 green); flag latches via `rawset`; second run = 0. Classic runs return 0
  and never latch.
- **Wiring deviation (forced by scope):** the established seam is `ST:set_opts`
  in `option_tables.lua:8600-8602`, which is OFF-LIMITS this lane. The pass is
  instead chained at the top of `ST.migrate_sizing_defaults_226` (`config.lua`),
  which set_opts already calls last on every login — before any widget/bar reads
  a value, and flag+family gated so classic sizing counts are unchanged. The
  function is standalone; lifting the call into set_opts at reconcile is a
  three-line shape (see residuals). Rejected chain targets:
  `migrate_hunter_autoshot_colorfix` / `migrate_appearance_defaults` both
  early-return on their flags, which would skip already-migrated profiles.
- **Paladin JotC mini-bar:** `jotc_bar_enabled` has NO shipped default in
  `config_presets.lua` (grep: zero hits) and its gate is `== true`
  (`classes/paladin.lua:3009`, verified) — nil already means OFF on every family.
  A saved `true` is therefore provably a player pick, not an old default, so the
  migration deliberately does NOT flip it (exact-match discipline). No paladin.lua
  edit needed or made; see FILED item in residuals.

## C) Druid fixes (`classes/druid.lua` only)

- **Rake id:** `druid_rake_ids` 9907 → **9904** (`classes/druid.lua:991`).
  9904 = Rake r4: `aura_icons.lua` DRUID debu
...[truncated 11005 chars]