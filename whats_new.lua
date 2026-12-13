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
-- [2.2.7]/[2.2.6] Added/Fixed sections; the pending 2.2.8 entry from the wave
-- lanes recorded in desks/journal.md (Forever debuff dedupe, combo controls,
-- consumables/racials id verification, HUD core defaults, dashboard census +
-- diag pane, family-probe hardening) plus this lane (dashboard styling +
-- What's New popup). The 2.2.8 entry is marked pending: it becomes the shown
-- release when ST.addon_version reaches 2.2.8 (resolve_release prefers the
-- exact version match, so pre-release builds keep showing 2.2.7).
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
        version = "2.2.8",
        date = "In development",
        pending = true,
        headline = "2.2.8 — completeness pass, verified ids and a fresher dashboard",
        summary = "In development: the 2.2.8 wave lands the Forever debuff dedupe, combo-point dashboard controls, DB2-verified consumable/racial ids, complete Forever HUD core defaults, the dashboard completeness pass with a live Diagnostics pane, dead-setting cleanup, and family-probe hardening — plus this styling update and the popup you are reading.",
        items = {
            { tag = "FIX", title = "Forever debuff bars deduped", desc = "On WoW Forever the duplicate class debuff bars now ship off; the native aura rows own duration display (one-time migration for saved profiles)." },
            { tag = "NEW", title = "Combo-points dashboard controls", desc = "Rogue and Druid gain Combo Points toggle + style cycle on Class & Guide." },
            { tag = "NEW", title = "Consumables & racials verified", desc = "Utility-HUD consumable icons and per-race racial cooldowns verified against Forever data (healing/major-frenzy potions, Stoneform, Eureka!, Will to Survive and more)." },
            { tag = "NEW", title = "Forever HUD core defaults complete", desc = "Every Forever HUD slot now ships its default toggle, so Core/Minimal presets curate exactly what the guide can emit." },
            { tag = "UI-UX", title = "Dashboard completeness + live Diagnostics", desc = "Every shipped setting is reachable and functional in /st; the Diagnostics tab is now a live, copyable pane (select all, Ctrl+C)." },
            { tag = "UI-UX", title = "Dashboard styling & animation", desc = "Section headers with descriptions, progress-bar sliders with numeric entry, wheel stepping and right-click reset, dashboard exit fade, tab crossfade, and a reduced-motion toggle (Animate UI, Overview)." },
            { tag = "NEW", title = "What's New popup", desc = "This popup: release notes on the first login after an update. Toggle it in Overview (Show What's New) or reopen any time with /st whatsnew." },
            { tag = "FIX", title = "Family probe hardening", desc = "WoW Forever detection tightened to the 1.60.x interface bucket so newer Retail builds can never be misread as Forever." },
        },
    },
    {
        version = "2.2.7",
        date = "2026-12",
        headline = "2.2.7 — LibAnimate, HUD icon switches and Forever polish",
        summary = "LibAnimate lands with the dashboard fade-in, per-ability HUD icon switches, Lato fonts, and a batch of Forever fixes (white Auto Shot bar corrected, strike-land flash, fresh range answers).",
        items = {
            { tag = "NEW", title = "LibAnimate integrated", desc = "Vendored keyframe animation library behind one guarded door (ST:animate_frame); first live use is the /st dashboard fade-in." },
            { tag = "NEW", title = "HUD per-ability icon switches", desc = "The HUD & Auras tab lists every Main/Utility/Class Tools slot of your class as an icon toggle; the Forever namespace bug that wrote dead keys is fixed." },
            { tag = "NEW", title = "Lato fonts bundled", desc = "Lato and Lato Bold ship in Media/Fonts and register through LibSharedMedia, appearing in every font dropdown." },
            { tag = "FIX", title = "Hunter white fill on the cast bar", desc = "The white fill moved to the Auto Shot (cast) bar where it belongs; the ranged swing bar keeps the hunter class colour. One-time exact-match migration." },
            { tag = "FIX", title = "Range answers fresh at the event instant", desc = "Target-change and swing-range payloads refresh range state immediately (no 50 ms stale-target pairing) and unknown is never dimmed as out-of-range." },
            { tag = "NEW", title = "RGX optional aura seam + diag tokens", desc = "RGX-Framework declared as an optional dependency; aura identity reads try a ready RGX first and fall back locally. /st diag shows rgx=, lrc3=, rngcache= and gcd counters." },
        },
    },
    {
        version = "2.2.6",
        date = "2026-12",
        headline = "2.2.6 — the standalone /st dashboard arrives",
        summary = "A brand-themed control center replaces hunting through AceConfig for everyday settings, alongside racial cooldowns in the Utility HUD and buff/proc progress bars.",
        items = {
            { tag = "NEW", title = "Standalone /st dashboard", desc = "Seven-tab Neon Magenta & Obsidian control center: swing/power toggles, live preview, RGBA swatches, HUD presets, Design Mode and Practice Gym shortcuts." },
            { tag = "NEW", title = "Racial cooldowns in Utility HUD", desc = "Active racials tracked across all six classes (auto-hiding unlearned), plus the Forever 1.60.1 racial set in the aura rows." },
            { tag = "NEW", title = "Buff/proc progress bars", desc = "Buff and proc icons render the same 3 px remaining-duration bar as debuffs." },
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
-- 2.2.7 build shows the shipped 2.2.7 notes even while 2.2.8 is pending);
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
