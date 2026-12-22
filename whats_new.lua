--=========================================================================================
-- whats_new.lua: embedded "What's New" release data + the pure login-popup gate.
-- WoW addons have no file IO, so CHANGELOG.md cannot be read at runtime: this
-- table is the in-game mirror of its headlines (keep the two in sync per
-- release; newest first, at most five entries -- trim the oldest when a sixth
-- lands). Pure data + pure gate logic (WoW-free, like twist.lua/weave.lua) so
-- tests/whatsnew gate pins run offline; the frame lives in dashboard.lua and
-- the trigger in main.lua (PLAYER_ENTERING_WORLD / PLAYER_REGEN_ENABLED).
--
-- Data sources (2026-12-13): 2.2.7/2.2.6 headlines from CHANGELOG.md's
-- [2.2.7]/[2.2.6] Added/Fixed sections; the 2.2.8 entry from the wave
-- lanes recorded in desks/journal.md (Forever debuff dedupe, combo controls,
-- consumables/racials id verification, HUD core defaults, dashboard census +
-- diag pane, family-probe hardening) plus this lane (dashboard styling +
-- What's New popup). The 2.2.8 entry ships current (pending = false):
-- resolve_release prefers the exact version match, so a 2.2.7 build keeps
-- showing the shipped 2.2.7 notes. The 2.3.0 entry ships current
-- (pending = false) from the WoW MCP audit wave (bench/wow_fix_2026-12-14.md):
-- numeric icon gates, api.SetCVar, C_Container item-cooldown probe, hardening.
--=========================================================================================
local addon_name, st = ...
st = st or {}
st.addon_name = st.addon_name or addon_name

---@class STWhatsNewModule
local WN = {}
st.whats_new = WN

-- Release entries, newest first. Tags colour-map in dashboard.lua
-- (NEW/UI-UX/FIX/PERF); keep every tag inside that set.
WN.releases = {
    {
        version = "2.3.3",
        date = "2026-12",
        pending = false,
        headline = "2.3.3 — hawk timers survive combat, flask/elixir aura row removed",
        summary = "Two operator fixes plus a cleanup ruling. The Summon Hawk guardian timers on the Main HUD no longer get repainted by the shared ability cooldown when WoW Forever hides cooldowns in combat: the hawk faces are addon-tracked, so the client secrecy probe is skipped for them and both guardians keep their own countdowns while active. The separate flask/elixir long-buff aura row is removed: auras are for important short buffs/debuffs/procs, and long maintains belong on the class HUDs - Water Shield's duration moved to the shaman Class Tools row, while Righteous Fury now ships ON in Class Tools on every family and Feign Death stays on the Utility HUD.",
        items = {
            { tag = "FIX", title = "Hawk timers in combat", desc = "The two Summon Hawk icons keep their guardian countdowns in combat instead of flipping to the shared ability cooldown; each icon shows its own hawk while active." },
            { tag = "FIX", title = "Flask/elixir aura row removed", desc = "The third aura row (flasks and elixirs) is gone - it stacked high above the bars and overlapped the character. Auras now carry only important short buffs, debuffs and procs." },
            { tag = "UI-UX", title = "Water Shield duration on Class Tools", desc = "Water Shield's countdown moved from the removed aura row to the shaman Class Tools HUD, beside Lightning Shield; the stance icon keeps identity and charges." },
            { tag = "FIX", title = "Righteous Fury duration back on Class Tools", desc = "Removing the flask/elixir row also hid Righteous Fury's 1800 s countdown on Forever. Class Tools now shows it on every family, and existing Forever profiles are migrated once." },
        },
    },
    {
        version = "2.3.2",
        date = "2026-12",
        pending = false,
        headline = "2.3.2 — deep-audit fixes: one owner per signal, dead settings settled, secret-safe hardening",
        summary = "The deep-audit wave. Ownership: Water Shield's duration now tracks in the shaman aura row (it was shown nowhere), Lightning Shield's count is owned only by the stance icon, and Summon Hawk lives on the Main HUD as two per-guardian icons. Settings: four dead preset keys were wired or removed per wire-not-strip, the never-registered border group and its unreachable disablers are gone, and two dashboard sliders share the options ranges. Hardening (Forever focus, no-op elsewhere): the hunter cast label fails closed on a secret identity, the shaman weave marker rides the cast-start swing across a rollover, swing_source and compat use the throw-aware secret probe everywhere, IsEventValid probes are pcall-wrapped, and drag-save geometry is guarded before arithmetic.",
        items = {
            { tag = "FIX", title = "Water Shield duration tracked", desc = "The shaman aura buff row now carries Water Shield's 600 s countdown; the stance icon keeps identity/count only." },
            { tag = "FIX", title = "One owner per signal", desc = "Lightning Shield charges paint only on the stance icon; the two Summon Hawk guardians each own a Main HUD icon now." },
            { tag = "FIX", title = "Dead settings settled", desc = "Ranged font size now actually applies (font_size carries to text_size once); bar_y_offset and has_class_options were removed." },
            { tag = "FIX", title = "Tints default on", desc = "Mana/range tints and the HUD proc glow read their shipped-on default for profiles saved before the keys existed." },
            { tag = "FIX", title = "Secret-safe hardening", desc = "Throw-aware secret probes in swing_source and compat, pcall-wrapped event probes, guarded drag-save geometry, and a fail-closed hunter cast label." },
            { tag = "FIX", title = "Weave axis consistency", desc = "The shaman weave marker and clip amount stay on the swing the cast started in, even after a rollover." },
            { tag = "FIX", title = "Dashboard spell icons", desc = "Ability icons paint their real art again (no more white squares); Rapid Fire and Bestial Wrath moved to the Utility HUD." },
        },
    },
    {
        version = "2.3.1",
        date = "2026-12",
        pending = false,
        headline = "2.3.1 — two-hawk tracking, aura bars inside the icon, one owner per signal",
        summary = "The operator-feedback wave. Summon Hawk shows two independent Utility icons (green then gold, own countdowns). Aura duration bars moved inside the icon's bottom edge (up to 6 px reclaimed) and the rows no longer hop on the Auto Shot window. Long maintains have one owner: Battle Shout and Lightning Shield durations in Class Tools, weapon poisons/imbues as MH/OH faces, Sunder deduped to the aura row. The Forever Orc racial Shatter Curse (1299026) joins the Utility HUD. Warriors and rogues get a 5 px ranged auto-attack strip by default. Guides went icon-first: duplicate text removed (rogue NOW overlay, Next-action caption, FILLER captions, druid form label, rotation-label spell names) and every text-only prompt became a lit guide icon; POOL/HOLD/RIDE/WAIT advice stays as text. Swing pipeline: clock-bias seeding after loading screens, Forever readiness re-reported every world entry, classic bars open on the swing itself.",
        items = {
            { tag = "NEW", title = "Two Summon Hawk icons (BM Hunter)", desc = "One Utility icon per active guardian with its own countdown and border (green, gold at two) — see exactly when the first hawk drops." },
            { tag = "NEW", title = "Shatter Curse (Forever Orc)", desc = "The new Orc defensive racial (spell 1299026, 3 min) tracked in the Utility HUD and the buff row." },
            { tag = "NEW", title = "Poison & imbue faces (Rogue/Shaman)", desc = "MH/OH weapon-enchant icons in Class Tools with expiry/charges; a red warn face when a weapon has none." },
            { tag = "NEW", title = "Ranged strip for Warrior/Rogue", desc = "A thin 5 px ranged auto-attack bar by default (existing profiles on the old defaults flip once; custom sizes are kept)." },
            { tag = "UI-UX", title = "Aura bar inside the icon", desc = "The red duration bar overlays the icon's bottom edge instead of hanging below it — shorter stacks, same readability." },
            { tag = "FIX", title = "Aura rows no longer hop", desc = "The Auto Shot window strip no longer re-anchors the rows; they hold position through every shot window." },
            { tag = "UI-UX", title = "Icon-first guides", desc = "Text-only prompts (Tiger's Fury, Berserk, Savage Roar, HfB, Vanish-for-Garrote and more) are lit icons now; duplicate captions and spell-name labels removed. POOL/HOLD/RIDE advice stays." },
            { tag = "FIX", title = "Swing pipeline hardening", desc = "Post-loading-screen clock seeding, Forever engine readiness re-reported every world entry, bars open on the swing itself, quarantined hooks forgiven after loading screens." },
        },
    },
    {
        version = "2.3.0",
        date = "2026-12",
        pending = false,
        headline = "2.3.0 — WoW MCP audit fixes, rotation-only Main HUD, dashboard icons",
        summary = "A focused audit-fix release. Stance, cast-bar and proc-alert icons now paint on WoW Forever/Retail (numeric icon ids accepted); Hide Blizzard Swing Timer really sets the showSwingTimer CVar via C_CVar; item cooldowns read on Mists/Classic via C_Container; plus compat hardening (ranged attack-speed return, pcall-wrapped probes) and the recognised ## OptionalDeps toc directive. The Forever deep-audit wave adds a talent-guarded Summon Hawk count badge for BM hunters, newly verified Forever buff/debuff tracking (Avenging Wrath, Survival Instincts, Enraged Regeneration, Horn of Lordaeron, Commanding Shout, Flanking Strike, landed Counterattack, Sunfire), and Forever execution polish (recoverable power-bar driver, latched combo repaints, probe hardening). The final polish makes the Main HUD rotation-only (class cooldowns on the right Utility HUD), dedupes Forever Class Tools duration faces onto the aura rows, and adds verified class + ability icons across the dashboard.",
        items = {
            { tag = "FIX", title = "Icons paint on Forever/Retail", desc = "The stance icon, cast-bar icons and proc-alert icons accepted only string texture paths, but modern clients return numeric icon ids — they stayed blank. All three resolvers now accept both." },
            { tag = "FIX", title = "Hide Blizzard Swing Timer works", desc = "The toggle called a SetCVar global that no longer exists; it now goes through the compat wrapper (C_CVar.SetCVar), so Blizzard unregisters its swing timer too." },
            { tag = "FIX", title = "Item cooldowns on Mists/Classic", desc = "Rogue Tea/bandage and Utility HUD item slots read cooldowns again via the documented C_Container probe." },
            { tag = "FIX", title = "Compat hardening", desc = "UnitAttackSpeed exposes the ranged speed on Forever, three probes are pcall-wrapped like their siblings, and practice icons go through st.api only." },
            { tag = "NEW", title = "Rotation-only Main HUD", desc = "Long class cooldowns (Rapid Fire, Vanish, Shield Wall, Last Stand, Reckless Swings, Divine Favor, Elemental Mastery) now live on the right Utility HUD; totems/shields on Class Tools/stance, durations on the aura rows. Death Mark stays Main-owned as a rotation finisher." },
            { tag = "UI-UX", title = "Dashboard class + ability icons", desc = "Verified class icons on the header, Overview and Class page, and every ability toggle in Class & Guide now shows its own spell icon (rank/name/fallback resolution)." },
            { tag = "NEW", title = "Summon Hawk badge (BM Hunter)", desc = "Talent-guarded count badge in the buff row: hawks active (0/1/2) plus soonest expiry, riding the cast recorder since no client aura exists for the guardian hawks." },
            { tag = "NEW", title = "More Forever buffs tracked", desc = "Avenging Wrath, Survival Instincts, Enraged Regeneration, Horn of Lordaeron, Commanding Shout, Flanking Strike, landed Counterattack and Sunfire ranks join the aura rows." },
            { tag = "NEW", title = "Long buffs in Class Tools", desc = "Blessings (+greater), Mark/Gift of the Wild, Thorns, Lightning Shield charges and Oath of Light track in the Class Tools row, where long countdowns stay readable." },
            { tag = "FIX", title = "Forever polish", desc = "The power-bar driver recovers from error bursts instead of dying for the session, combo repaints are latched, and Forever probes/icon paths gained the same hardening as their siblings." },
        },
    },
    {
        version = "2.2.8",
        date = "2026-12",
        pending = false,
        headline = "2.2.8 — combo points, cost segment, verified ids and a fresher dashboard",
        summary = "The 2.2.8 wave covers combo points for Rogue/Druid, a power-bar spell-cost segment, center-screen proc alerts, cast bars for Shaman/Druid, DB2-verified consumable/racial/flask ids with potion-buff tracking, top-end aura/completeness fixes, pet reminders (Mend/Feed/ammo), trap/totem duration bars, aura + bar entry animations with class-colour expiry glow, spec-resolved Forever HUD defaults, the dashboard completeness pass with live Diagnostics, dead-setting cleanup, family-probe hardening — plus this styling update and the popup you are reading.",
        items = {
            { tag = "NEW", title = "Combo points (Rogue & Druid)", desc = "On by default with three styles (pips, segments, bar) in Class & Guide. The segments default stays accurate in combat on WoW Forever even when the client hides the raw count." },
            { tag = "NEW", title = "Power-bar spell cost segment", desc = "While you cast, the power bar shows how much resource the cast will consume as a segment of the fill (queued Heroic Strike/Cleave/Maul preview too). Toggle in Bars & Power." },
            { tag = "NEW", title = "Consumables tracked + potion buffs", desc = "Healing/DPS potions and healthstone in the Utility HUD, and the potion buff itself (Spellblasting/Frenzy) tracked with duration in the Buff/Proc row." },
            { tag = "NEW", title = "Forever racials complete (incl. Skyborne)", desc = "Racial cooldowns are race-gated (only your race's show), primaries corrected from client data (Stoneform, Eureka!, Will to Survive), and the new Skyborne racials are covered." },
            { tag = "FIX", title = "Forever debuff bars deduped", desc = "On WoW Forever the duplicate class debuff bars now ship off; the native aura rows own duration display (one-time migration for saved profiles)." },
            { tag = "FIX", title = "Top-end aura corrections", desc = "Water Shield (correct Forever id), missing Forever Lacerate rank, Hunter serpent Forever ranks, Cutthroat added, Expose Prey to the right row — and a dead Shaman AoE guide leg is wired up again." },
            { tag = "NEW", title = "Hunter pet-low reminder", desc = "A MEND badge appears when your pet's health drops to the threshold (50% default, slider in the dashboard). Healthy, unknown or no pet: nothing shown." },
            { tag = "NEW", title = "Trap & totem duration bars", desc = "Placed traps and dropped totems get a vertical bar that starts full and drains as they expire (Class Tools group)." },
            { tag = "UI-UX", title = "Smoother entries everywhere", desc = "Buff/debuff icons and swing bars fade in instead of popping; spark is now 4px and the power bar 15px by default (saved profiles on the old defaults migrate once)." },
            { tag = "NEW", title = "Forever HUD matches your spec", desc = "Core presets now contain exactly what the rotation guide can emit (Venom removed from Rogue core), fresh profiles default to Core, and rows resolve per spec." },
            { tag = "UI-UX", title = "Dashboard complete + live Diagnostics", desc = "Every shipped setting reachable and functional in /st (19 broken controls fixed, ~120 added). Diagnostics is a live, copyable pane (select all, Ctrl+C) with receipts for the new systems." },
            { tag = "UI-UX", title = "Dashboard styling & animation", desc = "Section headers with descriptions, progress-bar sliders with numeric entry, wheel stepping and right-click reset, exit fade, tab crossfade, and a reduced-motion toggle (Animate UI, Overview)." },
            { tag = "NEW", title = "What's New popup", desc = "This popup: release notes on the first login after an update. Toggle it in Overview (Show What's New) or reopen any time with /st whatsnew." },
            { tag = "NEW", title = "Center-screen proc alerts", desc = "Overpower, Riposte and Counterattack now alert big above your character (latest proc wins), with persistent warnings below for Mend Pet and missing weapon enchants — only when action is needed." },
            { tag = "NEW", title = "Cast bars for Shaman & Druid", desc = "A proper cast bar (icon, name, progress, channels too) for Lightning Bolt/Chain Lightning and Wrath/Starfire — Paladin opt-in, Hunter keeps its own." },
            { tag = "NEW", title = "Flasks & long buffs tracked", desc = "Flask/elixir buffs (2 hours!) track on their own row, and shield charge counts show on the stance icon." },
            { tag = "FIX", title = "Expiry glow in class colour", desc = "Fixed a silently inert low-time colouring: duration text now takes your class colour in the final 4 seconds, with a class-tinted border in each aura's refresh window." },
            { tag = "FIX", title = "Family probe hardening", desc = "WoW Forever detection tightened to the 1.60.x interface bucket so newer Retail builds can never be misread as Forever." },
        },
    },
}

-- Handy commands shown under the release items (factual slash surface from
-- main.lua ST:open_menu: dashboard/options/design/practice/diag/whatsnew).
WN.useful_lines = {
    "/st — open the dashboard",
    "/st options — full AceConfig settings",
    "/st whatsnew — reopen this popup",
    "/st diag — diagnostics (Diagnostics tab: Copy selects all, Ctrl+C copies)",
    "/st design — Design Mode: drag HUD elements into place",
    "/st practice — offline Practice Gym",
}

--=========================================================================================
-- Version gate (pure). Profile keys live at the profile root:
--   show_whats_new          nil = on (house nil-safe); explicit false = never
--                           auto-show. Read with rawget: a plain read of an
--                           absent top-level key on a real AceDB profile
--                           creates junk via the '**' trap (config.lua).
--   whats_new_seen_version  absent = unseen; stamped with ST.addon_version
--                           when the popup shows.
--=========================================================================================
function WN.should_show(profile, version)
    if type(profile) ~= "table" or version == nil then
        return false
    end
    if rawget(profile, "show_whats_new") == false then
        return false
    end
    if rawget(profile, "whats_new_seen_version") == version then
        return false
    end
    return true
end

function WN.mark_seen(profile, version)
    if type(profile) ~= "table" or version == nil then
        return false
    end
    rawset(profile, "whats_new_seen_version", version)
    return true
end

-- The release entry to render for a version string: exact match wins (so a
-- 2.2.7 build shows the shipped 2.2.7 notes);
-- anything else falls back to the newest entry.
function WN.resolve_release(version)
    local releases = WN.releases
    for i = 1, #releases do
        if releases[i].version == version then
            return releases[i]
        end
    end
    return releases[1]
end

local function profile_of(ST)
    if type(ST) ~= "table" or type(ST.db) ~= "table" or type(ST.db.profile) ~= "table" then
        return nil
    end
    return ST.db.profile
end

-- One login-popup attempt. deps = { force?, in_combat?, show? } where show(ST,
-- force) -> boolean actually presents the frame (dashboard.lua bridges it).
-- Returns "shown" | "deferred" | "skipped":
--   * non-force runs the version gate (should_show) first;
--   * in combat (non-force) queues on ST._whats_new_pending for the
--     PLAYER_REGEN_ENABLED flush instead of dropping to the next login;
--   * the seen-version is stamped BEFORE show() runs (TacoTip semantics: a
--     show that throws still counts as seen for this release).
-- Force (manual reopen) bypasses the gate and the combat deferral, matching
-- TacoTip's ShowWhatsNewPopup(force); it still stamps the seen version.
function WN.try_show(ST, deps)
    deps = deps or {}
    local force = deps.force == true
    local profile = profile_of(ST)
    local version = type(ST) == "table" and ST.addon_version or nil
    if not force and not WN.should_show(profile, version) then
        return "skipped"
    end
    local in_combat = type(deps.in_combat) == "function" and deps.in_combat() == true
    if in_combat and not force then
        if type(ST) == "table" then
            ST._whats_new_pending = true
        end
        return "deferred"
    end
    WN.mark_seen(profile, version)
    local shown = false
    if type(deps.show) == "function" then
        local ok, result = pcall(deps.show, ST, force)
        shown = ok and result == true
    end
    if type(ST) == "table" then
        ST._whats_new_pending = false
    end
    return shown and "shown" or "skipped"
end

-- Combat-end flush: only a queued (deferred) popup fires; try_show re-queues
-- itself if combat somehow still holds.
function WN.flush_pending(ST, deps)
    if type(ST) ~= "table" or not ST._whats_new_pending then
        return "skipped"
    end
    deps = deps or {}
    deps.force = false
    return WN.try_show(ST, deps)
end

-- Login scheduling (called from ST:PLAYER_ENTERING_WORLD): once per session,
-- only when the gate says an unseen release is waiting. deps.after(delay, fn)
-- is the timer seam (C_Timer.After in production). Returns "scheduled" or
-- "skipped"; a missing timer leaves the latch unset so the next world-enter
-- retries instead of losing the popup for the session.
function WN.schedule_login(ST, deps)
    if type(ST) ~= "table" or ST._whats_new_login_scheduled then
        return "skipped"
    end
    if not WN.should_show(profile_of(ST), ST.addon_version) then
        return "skipped"
    end
    deps = deps or {}
    if type(deps.after) ~= "function" then
        return "skipped"
    end
    ST._whats_new_login_scheduled = true
    deps.after(2, function()
        WN.try_show(ST, deps)
    end)
    return "scheduled"
end

if st.debug then st.utils.print_msg('-- Parsed whats_new.lua module correctly') end
