# Brief: Forever buff/proc census + Hunter Hawk placement (2026-12-14)

<user_request>
i want you to do a deeper audit, and deep polish for 2.2.9 for other parts of the addon, and focus on wow forever, Also for hunter the hawk should be in buff/procs icon group, and should work that way so its easier to keep track off.  Look for other classes that are missing important procs or buff durations that could be added.
</user_request>

Caller context (orchestrator interpretation, user's words win): READ-ONLY census lane. No addon code edits. Hunter Hawk in the buff/proc row is the headline deliverable; other classes' missing procs/buff durations are ranked candidates for the orchestrator to pick from (additive, Forever-first, break nothing on classic clients).

Desk: forever-census. Report: bench/forever_census_2026-12-14.md (must not exist yet; supersede with pointer if it does).
First read: AGENTS.md (incl. WoW MCP subsection), desks/journal.md WoW wave close, bench/lessons.md tail, bench/audit228_synthesis_2026-12-13.md section 3, bench/audit228_auras_2026-12-13.md, bench/audit228_polish_functional_2026-12-13.md. Do not re-report items those audits already settled without new evidence.

Verified starting facts (orchestrator, 2026-12-14): A.BUFFS.HUNTER at aura_icons.lua:388-410 does NOT contain Aspect of the Hawk ids; hunter_ui.lua:119-128 ASPECT_SPELL_IDS = Hawk 13165,14318,14319,14320,14321,14322,25296,27044 (+Cheetah 5118, Monkey 13163/13159, Pack 20043/20190, Wild 34074, Beast 13161/13171, Viper 13161? verify in code). aura_icons.lua:185 A.HAWK_BADGE_NAME exists — find what the hawk badge does today before recommending. A.LONG_BUFFS (aura_icons.lua:569+) holds >180s buffs (max_duration=180 cap on the timed row).

## Scope
1. Hunter Hawk deep-dive: current tracking surfaces (aspect icon hunter_ui.update_aspect_icon, hawk badge, HUD hawk/aspect_hawk slots config_presets.lua:865-866,1027-1050, guide aspect lines classes/hunter.lua:689-707). Determine Forever Hawk duration/identity semantics from origin/forever evidence (wow-ui-source branch origin/forever via git show in your shell, MCP flavor=forever api_search, wago/warcraftdb Forever pages — cite URL + what page showed). Recommend exact placement: A.BUFFS.HUNTER (timed row) vs A.LONG_BUFFS vs badge, ids/ranks needed, default on/off mirroring sibling entries, and whether the standalone aspect icon stays as-is (recommendation only — orchestrator decides; additive-first unless evidence says the icon duplicates harmfully).
2. Per-class census (WARRIOR, PALADIN, SHAMAN, DRUID, ROGUE, HUNTER) of Forever-relevant buffs/procs/debuffs: compare A.BUFFS/A.DEBUFFS/A.LONG_BUFFS (aura_icons.lua:298-580) against forever_guide.lua SPELLS_BY_CLASS + class guide providers + Forever APL-cast abilities. Rank missing candidates (important = rotation/upkeep/proc-window tracking): for each — spell id(s) incl. Forever ranks, duration or identity/permanent, source cite (branch file:line or URL+content), proposed list + default, test pin shape. Only ID-verified candidates count as ADD; the rest UNCONFIRMED with the probe that closes them. Distinguish player buffs (BUFFS), target debuffs (DEBUFFS), weapon imbues/poisons, long buffs, and things already covered by other surfaces (HUD slots, class-tools, guide cues) — do not double-track without saying so.
3. Classic-safety: confirm aura rows are Forever-gated; state what adding each id does on classic clients (inert vs paints).

WoW MCP (Code Mode execute): search({query:"wow", namespace:"wow"}) once, then tools.wow.wow_api_search({query, flavor:"forever"}), wow_api_diff({name}), wow_ui_grep({pattern, flavor:"forever"}). wow-ui-source: git -C /home/sam/wow-ui-source show origin/forever:<path> / grep origin/forever via your shell tool; cite branch:path:line.

Deliverable: bench report + desks/forever-census/journal.md + done signal. Ranked findings (ADD / IMPROVE / LEAVE) with file:line + evidence. Validation owner: orchestrator.

## Correction (operator, 2026-12-14, supersedes the Hawk framing above)

"the hawk" = **Summon Hawk** (WoW Forever BM upkeep: cast when fewer than two
hawks are active), NOT Aspect of the Hawk. Headline Hunter deliverable is
Summon Hawk visibility in the buff/proc row (ids/count/duration semantics,
classes/hunter.lua guide block ~:537, existing BUFFS entries aura_icons.lua
:398/:405). Aspect of the Hawk demoted to a short comparison paragraph.
All other census scope unchanged. Lane redirected in-session 2026-12-14.
Addendum (operator, 2026-12-14): Summon Hawk is a talent — its row treatment
MUST be guarded (only hunters with the talent/spell). Name the exact guard
mechanism from in-tree patterns (compat spell-known/talent probes, has_rf-style
scans, spec-resolved lists) incl. unknown-face behavior. Use WoW MCP
(flavor=forever api_search/ui_grep) for Summon Hawk aura/spell ids and
cross-check the existing BUFFS.HUNTER ids.
Addendum 2 (operator, 2026-12-14): MCP ID work must be an exhaustive,
auditable sweep (api_search + ui_grep Forever source incl. talent/spellbook
constants + in-tree lists + one DB2-backed external source per candidate),
with a per-candidate ID sweep table in the report — completeness is the
point, so newly surfaced candidates get integrated and ranked.
