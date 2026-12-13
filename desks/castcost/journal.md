# castcost — Journal

## 2026-12-13 — Desk opened (castcost-build lane)
- **Purpose:** power-bar spell-cost segment phases i (casting) + ii-a (queued HS/Cleave/Maul) per `bench/audit228_castcost_2026-12-13.md`; phase ii-b deferred.
- **Scope:** `power_bar.lua`, `classes/warrior.lua` + `classes/druid.lua` (latch only), `tests/power_bar_state.lua` (+producer pins in warrior/druid suites). `compat.lua`/`main.lua`/TOC untouched.
- **Next step:** build per study §5-§6; toggle ships nil-safe OFF (`== true` shows) until P-geo passes in-client.

## 2026-12-13 — [signal:done] Phases i + ii-a landed
- **power_bar.lua:** reverse-fill `frame.costseg` anchored TOPRIGHT/BOTTOMRIGHT to the fill texture's right edge (PRD geometry), track width via `fill_dimensions`, `SetClipsChildren` clip, draw sublevel +1. Raw feeds only: flat `SetMinMaxValues(0, maxRaw)`/`SetValue(costRaw, "Immediate")`, percent `(0,100)`/`costPercent` on provably-plain-zero cost. Type-matched selection (`pb.select_cost_entry`, full `cost`), aura gate, all possibly-secret fields `is_secret`-guarded fail-closed. Tint from `api.IsSpellUsable` insufficientPower bool only (warning dark red / ghost lightened tint); current power never read. Cast latch on the bar's own events frame (7 `UNIT_SPELLCAST_*`, IsEventValid-gated, player-only, secret id = no latch) + `UnitCastingSpell` poll backstop; cast wins over preview. Toggle: `power_bar_costseg_enabled == true` shows, nil off; segment hides with the bar, base bar unaffected when segment off.
- **classes/warrior.lua / druid.lua:** `on_rage_update` publishes/clears `st.power_bar_preview = {query, class}` set-or-cleared every tick (HS/Cleave rank-correct via `spell_query`; Maul via `spell_query(id, "Maul")`). Read-only exposure, no engine change.
- **Tests:** power_bar_state §13 (geometry, selection, raw/secret feeds, tint, lifecycle, backstop, previews, toggle) 256→440 PASS; warrior_state 2219 PASS (+4 latch pins); druid_state 1832 PASS (+4); secret_guard_state 529 PASS; luacheck 0/0 on touched files (warnings wired, not silenced). Mutations M1-M5 killed on `/tmp/opencode` copies (arithmetic-on-cost, type-match removal, bar-frame anchor, warrior/druid latch removal).
- **Report:** `bench/buildout228_castcost_2026-12-13.md` (PRD fidelity, per-value secrecy decisions, P-geo/P-cast designed-for, residuals: ii-b deferred, presets-key follow-up, Raptor deferred, channel/mixed v1 limits).
- **Current state:** code+tests landed in tree, uncommitted (orchestrator validates + checkpoint-commits). Segment ships dark until presets pass adds the key/widget and P-geo passes in-client.
- **Next step:** orchestrator diff inspection + full harness + commit; operator in-client probes P-geo/P-cast; presets pass files `power_bar_costseg_enabled` default+widget.
