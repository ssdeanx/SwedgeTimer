--=========================================================================================
-- Main module for SwedgeTimer
--=========================================================================================
local addon_name, st = ...
local version = "2.3.5"
---@class ST : AceAddon-3.0
---@field Print fun(self: ST, ...)
---@field addon_version string
---@field defaults table
---@field class_defaults table
---@field bar_defaults table
---@field PRACTICE_DEFAULTS table
---@field THEME_PRESETS table
---@field DEATHKNIGHT table
---@field DRUID table
---@field HUNTER table
---@field MAGE table
---@field PALADIN table
---@field PRIEST table
---@field ROGUE table
---@field SHAMAN table
---@field WARLOCK table
---@field WARRIOR table
---@field DEMONHUNTER table
---@field EVOKER table
---@field MONK table
---@field APPEARANCE_DEFAULTS_MIGRATION_FLAG string
---@field APPEARANCE_OLD_BACKGROUND_COLOR number[]
---@field CLASS_COLOR_DEFAULTS_MIGRATION_FLAG string
---@field CLASS_COLOR_RANGED_MIGRATION_FLAG string
---@field OLD_GENERIC_BAR_COLOR_90 number[]
---@field OLD_GENERIC_BAR_COLOR_85 number[]
---@field OLD_DRUID_BAR_COLOR number[]
---@field OLD_HUNTER_RANGED_BAR_COLOR number[]
---@field OLD_OFFHAND_BAR_COLOR_80 number[]
---@field OLD_OFFHAND_BAR_COLOR_90 number[]
---@field OLD_RANGED_DARK_RED number[]
---@field OLD_RANGED_VIOLET number[]
---@field HUNTER_AUTOSHOT_MIGRATION_FLAG string
---@field HUNTER_AUTOSHOT_COLORFIX_FLAG string
---@field HUNTER_AUTOSHOT_OLD_FILL number[]
---@field HUNTER_RANGED_HEIGHT_226_FLAG string
---@field FOREVER_DEBUFF_BARS_228_FLAG string
---@field BARS_POLISH_228_FLAG string
---@field DRUID_COMBO_228_FLAG string
---@field BAR_COLOR_ALPHA1_MIGRATION_FLAG string
---@field SIZING_226_MIGRATION_FLAG string
---@field UTILITY_COLS_226_FLAG string
---@field FOREVER_CTH_OWNERSHIP_240_FLAG string
---@field FOREVER_RF_OWNERSHIP_233_FLAG string
---@field RANGED_FONT_SIZE_232_FLAG string
---@field RANGED_STRIP_240_FLAG string
---@field RANGED_PLACEMENT_FLAG string
---@field RANGED_PLACEMENT_HANDS_FLAG string
---@field RANGED_PLACEMENT_GAP number
---@field RANGED_PLACEMENT_VERSION number
---@field SHIPPED_HAND_POINT string
---@field SHIPPED_HAND_SCALE number
---@field SHIPPED_HAND_X number
---@field migrate_appearance_defaults fun(profile: table): number
---@field migrate_class_color_defaults fun(profile: table): number
---@field migrate_bar_color_alpha1_defaults fun(profile: table): number
---@field migrate_sizing_defaults_226 fun(profile: table): number
---@field migrate_hunter_autoshot_defaults fun(profile: table): number
---@field migrate_hunter_autoshot_colorfix fun(profile: table): number
---@field migrate_forever_debuff_bars_228 fun(profile: table): number
---@field migrate_bars_polish_228 fun(profile: table): number
---@field migrate_druid_combo_228 fun(profile: table): number
---@field migrate_bar_text_outline_tokens fun(profile: table): number
---@field migrate_forever_cth_ownership_240 fun(profile: table): number
---@field migrate_forever_rf_ownership_233 fun(profile: table): number
---@field migrate_ranged_font_size_232 fun(profile: table): number
---@field migrate_ranged_placement fun(self: ST, profile: table): string?
---@field migrate_ranged_strip_240 fun(profile: table): number
---@field migrate_weave_range_hunter fun(self: ST): boolean
---@field opts_table table
---@field opts_funcs table
---@field class_opts_funcs table
---@field class_info_panel table
---@field info_panel table
---@field valid_anchor_points table
---@field bar_appearance_preset table
---@field bar_border_modes table
---@field bar_outlines table
---@field borders_preset table
---@field fonts_table_preset table
---@field deadzone_settings_table table
---@field gcd_underlay_preset table
---@field gcd_markers_preset table
---@field gcd_marker_modes table
---@field gcd_marker_offsets table
---@field gcd_anchor_points table
---@field show_bar_opts table
---@field show_bar_conditions table
---@field show_bar_conditions_sorting table
---@field outlines table
---@field class_getsetters table
---@field texts table
---@field draw_level_presets table
---@field latency_presets table
---@field behaviour_group table
---@field delay_on_full_settings table
---@field COMBO_POINT_COUNT number
---@field COMBO_POINT_STYLE_DEFAULT string
---@field COMBO_POINT_STYLES table
---@field class_hands table
---@field zones table
---@field bar_text_lookup table
---@field class_bar_hook_class string?
---@field class_bar_hook_site string?
---@field options_table_name string
---@field player_class string
---@field player_class_pretty string
---@field target_min_range number?
---@field target_max_range number?
---@field db table
---@field latency table
---@field gcd table?
---@field gcd_diag table?
---@field is_cat_or_bear boolean
---@field swing_engine string
---@field libanimate LibAnimate?
---@field interfaces_are_initialised boolean
---@field mainhand table
---@field offhand table
---@field ranged table
---@field ranged_engine_stamp number?
---@field rogue_is_sod boolean?
---@field warrior_is_arms boolean?
---@field engine_clock_bias number?
---@field callback_errors table?
---@field _whats_new_login_scheduled boolean?
---@field _whats_new_pending boolean?
---@field set_adjusted_latencies fun(self: ST)
---@field set_gcd_times_before_swing_seconds fun(self: ST)
---@field iter_hands fun(self: ST): (fun(map: table, current: string|boolean|nil): string?), table, false
---@field get_class_hands fun(self: ST): string[]
---@field generic_iter fun(self: ST, hands: string[]): fun(): string
---@field set_deadzone_width fun(self: ST, hand: string)
---@field set_gcd_marker_positions fun(self: ST, hand: string)
---@field configure_texts fun(self: ST, hand: string)
---@field configure_bar_size_and_positions fun(self: ST, hand: string, width_override?: number, height_override?: number)
---@field configure_bar_appearances fun(self: ST, hand: string)
---@field configure_bar_outline fun(self: ST, hand: string)
---@field configure_gcd_markers fun(self: ST, hand: string)
---@field configure_deadzone fun(self: ST, hand: string)
---@field set_bar_color fun(self: ST, hand: string, color_table?: table)
---@field configure_frame_strata fun(self: ST, hand: string)
---@field lock_frames fun(self: ST)
---@field unlock_frames fun(self: ST)
---@field get_profile_table fun(self: ST): table
---@field get_class_table fun(self: ST): table
---@field get_hand_table fun(self: ST, hand: string): table
---@field convert_color fun(self: ST, color_table: table, new_alpha?: number): number, number, number, number
---@field convert_color_up fun(self: ST, color_table: table): number, number, number, number
---@field determine_form_visibility_flag fun(self: ST)
---@field handle_bar_visibility fun(self: ST, hand: string)
---@field get_anchor_frame fun(self: ST, hand: string): Frame?
---@field build_preset_options_tables fun(self: ST)
---@field apply_blizzard_swing_timer_visibility fun(self: ST)
---@field weave_range_default_enabled fun(class_token: string): boolean
---@field melee_pair_height fun(self: ST): number?
---@field bring_up_hand fun(self: ST, hand: string)
---@field has_hand fun(self: ST, hand: string): boolean
---@field animate_frame fun(self: ST, frame: Frame|Texture, name: string, opts?: table): boolean
---@field bar_entry_fade fun(self: ST, hand: string): boolean
---@field activate_class fun(self: ST): boolean?, string?
---@field show_bar fun(self: ST, hand: string)
---@field hide_bar fun(self: ST, hand: string)
---@field check_weapons fun(self: ST)
---@field get_bar_frame fun(self: ST, hand: string): Frame?
---@field get_visuals_frame fun(self: ST, hand: string): Frame?
---@field on_bar_active fun(self: ST, hand: string)
---@field on_bar_inactive fun(self: ST, hand: string)
---@field get_bar_visuals_width_and_height fun(self: ST, hand: string): number?, number?
---@field get_spell_gcd_duration fun(self: ST): number?
---@field get_gcd_time_before_swing_seconds fun(self: ST, hand: string): number?
---@field guide_cs_duration number?
---@field guide_judge_duration number?
---@field guide_hs_duration number?
---@field get_hiding_anchor_frame fun(self: ST, hand: string): table?
---@field set_bar_visibilities fun(self: ST)
---@field set_bar_texts fun(self: ST, hand: string)
---@field ensure_bar fun(self: ST, hand: string)
---@field bar_is_built fun(self: ST, hand: string): boolean
---@field set_opts fun(self: ST)
---@field aow_exo_prev boolean
---@field aow_exo_pulse_until number
---@field exo_cooldown_time number
---@field exo_on_cooldown boolean
---@field guide_combat_start_at number?
---@field guide_jotc_at number?
---@field guide_jotc_restricted boolean
---@field guide_jotc_value number?
---@field guide_last_auto_at number?
---@field guide_reads_unknown boolean
---@field guide_ui_icon_size number?
---@field guide_ui_locked boolean?
---@field guide_ui_x number?
---@field guide_ui_y number?
---@field guide_unknown_reason string?
---@field guide_waiting_judgement boolean
---@field guide_was_in_combat boolean
---@field has_aow boolean
---@field has_echo_command boolean?
---@field has_echo_twist boolean?
---@field has_holy_shield boolean
---@field has_hp_set boolean?
---@field has_rf boolean
---@field has_sob boolean
---@field has_soc boolean
---@field has_sod_libram boolean?
---@field has_sod_naxx boolean?
---@field has_sod_t2 boolean?
---@field has_sof boolean
---@field has_soj boolean
---@field has_sol boolean
---@field has_sor boolean
---@field has_sotc boolean
---@field has_sov boolean
---@field has_sow boolean
---@field has_sunlight boolean?
---@field has_templar_stack boolean?
---@field has_templar_wrath boolean?
---@field holy_power_stacks number?
---@field holy_shield_expires number?
---@field holy_strike_known boolean?
---@field jotc_expires number?
---@field jotc_full number?
---@field jotc_id number?
---@field jotc_scan_at number?
---@field jotc_tracked boolean
---@field sob_duration number?
---@field sob_expires number?
---@field soc_duration number?
---@field soc_expires number?
---@field sof_expires number?
---@field sor_duration number?
---@field sor_expires number?
---@field sunlight_expires number?
---@field templar_stack_expires number?
---@field templar_wrath_expires number?
---@field twist_active_seals_count number
---@field twist_attempt_pending boolean
---@field twist_attempt_until number?
---@field twist_extra_attacks_pending number
---@field twist_glow_until number
---@field twist_impossible boolean
---@field twist_last_proc_at number?
---@field twist_lust_at number?
---@field twist_lust_remaining number?
---@field twist_lust_unknown boolean
---@field twist_score_attempts number
---@field twist_score_successes number
---@field twist_sound_played boolean
---@field twist_success_until number?
---@field twist_unmatched_notified boolean?
---@field twist_unmatched_payloads number?
---@field fight_start_at number?
---@field in_combat boolean
---@field shaman_lust_at number?
---@field shaman_lust_remaining number?
---@field shaman_lust_seconds number?
---@field shaman_lust_unknown boolean?
---@field shaman_lust_unstamped boolean?
---@field weave_cast_duration number?
---@field weave_cast_end_time number?
---@field weave_cast_start_swing_fraction number?
---@field weave_cast_start_time number?
---@field weave_cast_swing_ends_at number?
---@field weave_cast_swing_speed number?
---@field weave_cast_swing_start number?
---@field weave_catalog table<string, table>
---@field weave_catalog_retry_at table<string, number>
---@field weave_clearcasting boolean?
---@field weave_family string?
---@field weave_fireele_last_drop number?
---@field weave_flurry_proc_at number?
---@field weave_flurry_readout string?
---@field weave_flurry_stacks number?
---@field weave_fs_duration number?
---@field weave_fs_expires number?
---@field weave_fs_glow_on boolean?
---@field weave_fs_label_seconds number?
---@field weave_fs_scan_at number?
---@field weave_haste_mult number?
---@field weave_imbue_mh_missing boolean?
---@field weave_imbue_mh_present boolean?
---@field weave_imbue_oh_missing boolean?
---@field weave_imbue_oh_present boolean?
---@field weave_is_casting boolean?
---@field weave_lava_burst table?
---@field weave_lava_burst_retry_at number?
---@field weave_magma_last_drop number?
---@field weave_marker_icon string?
---@field weave_mw5_edge boolean?
---@field weave_mw_observed boolean?
---@field weave_rb_seconds number?
---@field weave_rockbiter_active boolean?
---@field weave_rockbiter_expires number?
---@field weave_searing_last_drop number?
---@field weave_shield_charges number?
---@field weave_shield_layout_slots number?
---@field weave_shield_scanned boolean?
---@field weave_shield_type string?
---@field weave_spell_id number?
---@field weave_sr_expires number?
---@field weave_sr_seconds number?
---@field weave_ss_badge_mode string?
---@field weave_ss_seconds number?
---@field weave_storm_active boolean?
---@field weave_storm_duration number?
---@field weave_storm_expires number?
---@field weave_storm_glow_on boolean?
---@field weave_storm_label_seconds number?
---@field weave_sync_readout string?
---@field weave_twist_last_drop number?
---@field weave_windfury_active boolean?
---@field weave_windfury_bucket string?
---@field bar_is_enabled fun(self: ST, hand: string): boolean
---@field new_combo_points fun(self: ST, parent: table, opts?: table): table?
---@field get_druid_talent_info fun(self: ST)
---@field has_attackable_target boolean
---@field in_melee_range boolean
---@field in_ranged_range boolean
---@field in_sniper_range boolean
---@field target_distance number?
---@field counterattack_usable boolean?
---@field hunter_auto_repeat_probe_at number?
---@field hunter_clever_rank number?
---@field hunter_live_cast table?
---@field hunter_readiness_at number?
---@field hunter_shot_guard_count number
---@field hunter_shot_log table?
---@field hunter_shots_clipped number
---@field hunter_shots_total number
---@field hunter_tint_swing_start number?
---@field hunter_tint_target string?
---@field hunter_trap table?
---@field hunter_weave_dir string?
---@field hunter_weave_last_t number?
---@field hunter_weave_prev_melee boolean?
---@field hunter_weave_prog number?
---@field raptor_strike_queued boolean
---@field steady_shot_queued boolean
---@field combo_points_driver table?
---@field combo_points_elapsed number?
---@field combo_points_shown boolean
---@field combo_points_widget table?
---@field power_bar table?
---@field player_health_pct number?
---@field player_guid string?
---@field rogue_energy_color_applied table?
---@field rogue_energy_max number?
---@field rogue_energy_now number?
---@field rogue_lust_at number?
---@field rogue_lust_remaining number?
---@field rogue_lust_unknown boolean
---@field rogue_poison_color_applied table?
---@field rogue_poison_mh_missing boolean
---@field rogue_poison_mh_present boolean?
---@field rogue_poison_oh_missing boolean
---@field rogue_poison_oh_present boolean?
---@field rogue_poison_text_applied string?
---@field rogue_riposte_alert_until number?
---@field rogue_riposte_usable_prev boolean?
---@field rogue_secret_at number?
---@field rogue_secret_value boolean?
---@field rogue_tick_anchor number?
---@field rogue_tick_at number?
---@field rogue_tick_in number?
---@field rogue_tick_prev number?
---@field rogue_tick_unknown boolean
---@field rogue_ttd_at number?
---@field rogue_ttd_guid string?
---@field rogue_ttd_hp number?
---@field rogue_ttd_velocity number?
---@field bloodsurge_glow_active boolean
---@field cleave_queued boolean
---@field has_bloodsurge boolean
---@field has_sod_stance_aura boolean?
---@field has_sudden_death boolean?
---@field has_tfb boolean?
---@field hs_queued boolean
---@field insufficient_rage boolean?
---@field warrior_bank_shown boolean
---@field warrior_battle_shout_expires number?
---@field warrior_battle_shout_text_shown string?
---@field warrior_commanding_expires number?
---@field warrior_demo_expires number?
---@field warrior_desync_cycle_ends number?
---@field warrior_desync_cycle_fraction number?
---@field warrior_desync_cycle_speed number?
---@field warrior_desync_cycle_start number?
---@field warrior_desync_cycle_verdict string?
---@field warrior_desync_shown boolean
---@field warrior_desync_verdict string?
---@field warrior_execute_entries_graded number
---@field warrior_execute_entries_total number
---@field warrior_execute_log table?
---@field warrior_execute_phase_active boolean
---@field warrior_has_hamstring boolean
---@field warrior_has_sod_rend_rune boolean
---@field warrior_is_prot boolean?
---@field warrior_is_sod boolean?
---@field warrior_overpower_flash_on boolean
---@field warrior_overpower_proc_until number?
---@field warrior_prepull_clock table?
---@field warrior_rampage_expires number?
---@field warrior_rampage_stacks number?
---@field warrior_rampage_text_shown boolean?
---@field warrior_rampage_tier_applied string?
---@field warrior_scan_at number?
---@field warrior_shield_block_duration number?
---@field warrior_shield_block_expires number?
---@field warrior_slam_cast_duration number?
---@field warrior_slam_cast_start number?
---@field warrior_slam_casting boolean
---@field warrior_slam_pause table?
---@field warrior_stance string?
---@field warrior_tc_expires number?
---@field warrior_unmatched_notified boolean
---@field warrior_unmatched_payloads number
---@field warrior_utility_buffs table?
---@field druid_countdown_shown number?
---@field druid_debuff_scan_at number?
---@field druid_energy_anchor number?
---@field druid_energy_color_applied table?
---@field druid_fight_start_at number?
---@field druid_last_power number?
---@field druid_last_power_type number?
---@field druid_maul_badge_events number?
---@field druid_maul_badge_rage number?
---@field druid_maul_badge_seconds number?
---@field druid_maul_badge_shown number?
---@field druid_maul_badge_since number?
---@field druid_proc_gain number?
---@field druid_tf_was_active boolean?
---@field druid_ttd_at number?
---@field druid_ttd_guid string?
---@field druid_ttd_hp number?
---@field druid_ttd_shown string?
---@field druid_ttd_velocity number?
---@field form_index number?
---@field has_moonkin boolean?
---@field has_tree_of_life boolean?
---@field maul_queued boolean
---@field build_runtime_diag_lines fun(self: ST): string[]
---@field pull_in_seconds fun(self: ST, now?: number): number?
---@field on_gcd_length_change fun(self: ST)
---@field pull_at number?
---@field weave_mw_stacks number?
---@field opts_case_dict table<string, STOptsCaseEntry>

---@class STOptsCaseEntry
---@field pretty_name string?
---@field title string
---@field panel_title string
---@field desc string
---@field hands string[]
---@field order_offset number
---@class SwedgeTimer : ST

local ST = LibStub("AceAddon-3.0"):NewAddon(addon_name, "AceConsole-3.0", "AceEvent-3.0")
-- Exposed for the diagnostic report (diag.lua); keep in sync with the ## Version
-- header in every toc.
ST.addon_version = version
local LSM = LibStub("LibSharedMedia-3.0")
local STL = LibStub("LibClassicSwingTimerAPI", true) --[[@as any]]
-- Single-TOC release (2026-11-07): swing_lib_gate.lua pre-registers a tagged stub so the
-- vendored classic library no-ops on clients where it must not run (Forever, Retail,
-- Cata, Mists); swing_lib_gate_release.lua removes it again right after the library's
-- TOC line. A tagged stub is NOT an engine - treat it as absent so the client selects
-- its own path below.
if STL ~= nil and STL.__st_gate_stub == true then
	---@cast STL any
	STL = nil
end
-- WoW Forever has no classic combat log but exposes PLAYER_SWING, so swing_source.lua
-- provides a compatible engine there; Retail keeps the whole initialisation flow intact
-- with an inert stand-in, and the user is told in init_libs. The same stand-in replaces
-- an engine that loads but never reports itself ready (see the init deadline in
-- OnInitialize).
local function make_swing_stub()
	return {
		RegisterCallback = function(...) end,
		UnregisterCallback = function(...) end,
		-- Unknown (no engine), never a plausible 1 s cycle: the old fake shape made a
		-- dead engine indistinguishable from a live idle swing. init_timers turns the
		-- nil shape into the per-hand engine_dead state the bars render (H1).
		SwingTimerInfo = function(...)
			return nil, nil, nil
		end,
	}
end
-- The vendored library always wins when it is present (the classic client line);
-- st.swing_source only reports itself available on the FOREVER family.
-- ST.swing_engine records which of the three modes is live, for the diagnostic report.
local SWING_ENGINE_AVAILABLE = STL ~= nil
if SWING_ENGINE_AVAILABLE then
	ST.swing_engine = "vendored-lib"
elseif st.swing_source and st.swing_source.available then
	STL = st.swing_source
	SWING_ENGINE_AVAILABLE = true
	ST.swing_engine = "forever-source"
else
	STL = make_swing_stub()
	ST.swing_engine = "inert-standin"
end
-- D8 rewire (2026-10-22): the init deadline in OnInitialize may swap STL for
-- the inert stand-in when the engine never reports ready. Keep the reporting
-- engine (and the name ST.swing_engine had for it) so a late
-- SWING_TIMER_INFO_INITIALIZED can re-point STL at it and re-register.
local REAL_STL = STL
local REAL_SWING_ENGINE = ST.swing_engine
local LRC = LibStub("LibRangeCheck-2.0")
-- The vendored callback libraries are plain tables carrying LibStub's callback mixin.
-- Their shipped declarations name the events but not the registration entry point, so each
-- class is declared next to the handle that uses it (a doc overlay in an ordinary file
-- merges additively - it never downgrades the library's own declarations).
---@class LibLatencyMonitor
---@field LATENCY_CHANGED string
---@field RegisterCallback fun(...)
local LLM = LibStub("LibLatencyMonitor")
---@class LibGlobalCooldown
---@field GCD_STARTED string
---@field GCD_OVER string
---@field GCD_DURATIONS_UPDATED string
---@field GCD_OBJECT_STARTED string?
---@field GCD_OBJECT_OVER string?
---@field RegisterCallback fun(...)
local LGC = LibStub("LibGlobalCooldown")
local LWIN = LibStub("LibWindow-1.1")
-- LibAnimate (vendored, Libs/LibAnimate/lib.xml in the toc): keyframe frame
-- animations. Silent form on purpose - absence, or a newer copy registered
-- by another addon (which makes LibStub:NewLibrary no-op our vendored copy),
-- must never break addon load. ST.libanimate is nil in those cases.
-- Doc overlay: the library's own ---@class LibAnimate declares its state
-- fields but not its methods, so Animate/Stop are declared here (additive).
---@class LibAnimate
---@field Animate fun(self: LibAnimate, frame: Frame|Texture, name: string, opts: table?): boolean
---@field Stop fun(self: LibAnimate, frame: Frame|Texture)
local LibAnimate = LibStub("LibAnimate", true)
ST.libanimate = LibAnimate
--- Plays a LibAnimate animation on a frame through a guarded door.
-- LibAnimate:Animate raises (not returns) on an unknown name, a missing
-- anchor, or a bad duration, and its alpha keyframes are absolute (a fade
-- ends at its keyframe value, not the frame's original alpha). Callers go
-- through here instead: a missing library, an unanchored frame, or any
-- library error is a plain false and the frame is left untouched. On
-- natural completion the frame is restored to its pre-animation
-- alpha/scale/anchor via LibAnimate:Stop before the caller's onFinished.
---@return boolean started
function ST:animate_ui_enabled()
	local profile = self.db and self.db.profile
	if type(profile) ~= "table" then
		return true
	end
	-- rawget: a plain read of an absent top-level key on a real AceDB profile
	-- creates junk via the '**' trap (see config.lua).
	return rawget(profile, "animate_ui") ~= false
end

-- Animate-door counters (diag expansion P2): observe-only tallies beside the
-- door, read by /st diag's libs line. calls counts every entry; suppressed
-- counts the reduced-motion gate; failed counts pcall failures of the library
-- call itself. The lib-absent / unanchored silent returns stay uncounted by
-- design (the libs census already names an absent LibAnimate); a counter
-- table is created lazily on first use so a never-animated session reads the
-- truthful zero face.
---@param self table
---@param field string
local function anim_diag_tally(self, field)
	local diag_counts = self._anim_diag
	if type(diag_counts) ~= "table" then
		diag_counts = {}
		self._anim_diag = diag_counts
	end
	diag_counts[field] = (diag_counts[field] or 0) + 1
end

---@param frame Frame|Texture
---@param name string
---@param opts? table
---@return boolean started
function ST:animate_frame(frame, name, opts)
	anim_diag_tally(self, "calls")
	-- Reduced-motion gate (2.2.8): animate_ui == false makes every caller a
	-- no-op instantly (exit fades fall back to instant Hide, entrances just
	-- appear). Absent db/profile animates: no dashboard exists pre-init.
	if not self:animate_ui_enabled() then
		anim_diag_tally(self, "suppressed")
		return false
	end
    if LibAnimate == nil or frame == nil or name == nil then
        return false
    end
    if frame.GetPoint == nil or frame:GetPoint() == nil then
        return false
    end
    local wrapped = {}
    if opts ~= nil then
        for k, v in pairs(opts) do
            wrapped[k] = v
        end
    end
    local user_finished = wrapped.onFinished
    ---@param f table
    wrapped.onFinished = function(f)
        LibAnimate:Stop(f)
        if user_finished ~= nil then
            user_finished(f)
        end
    end
    local ok = pcall(LibAnimate.Animate, LibAnimate, frame, name, wrapped)
    if ok ~= true then
        anim_diag_tally(self, "fails")
    end
    return ok == true
end

--- Stops any running LibAnimate animation on a frame, restoring its
--- pre-animation alpha/scale/anchor. The sanctioned Stop door beside
--- animate_frame (adopted from TacoTip's animateFrameStop pattern): drag and
--- hide takeovers call this instead of touching ST.libanimate directly, so a
--- mid-entrance drag or a re-show during an exit fade can never strand the
--- frame at a translated anchor or alpha.
---@param frame Frame|Texture
---@return boolean stopped
function ST:animate_frame_stop(frame)
	if LibAnimate == nil or frame == nil then
		return false
	end
	local ok = pcall(LibAnimate.Stop, LibAnimate, frame)
	return ok == true
end

-- What's New login-popup deps (2.2.8): the timer/combat/show seams
-- whats_new.lua's gate controller consumes. Built per call so the closures
-- always read the live owner state; every seam is nil-safe (a client or
-- sandbox without C_Timer simply never schedules).
---@param owner table
local function whats_new_popup_deps(owner)
	return {
		---@param delay number
		---@param fn fun()
		after = function(delay, fn)
			if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
				C_Timer.After(delay, fn)
			end
		end,
		in_combat = function()
			return owner.in_combat == true
				or (type(InCombatLockdown) == "function" and InCombatLockdown() == true)
		end,
		---@param s table
		---@param force boolean
		show = function(s, force)
			if st.dashboard and type(st.dashboard.show_whats_new) == "function" then
				return st.dashboard.show_whats_new(s, force)
			end
			return false
		end,
	}
end

-- Chat output policy: st.utils.print_msg (utils.lua) is the addon's single chat path
-- for module messages, and ST:Print (AceConsole) is its second, established one - both
-- are named explicitly below. There is deliberately no local alias for the client's raw
-- global print here: a bare call to it would bypass both, so the identifier is kept
-- out of the file on purpose.
-- Cross-client API wrappers (see compat.lua).
local api = st.api ---@type STApi

-- Event registration probe (tri-state): true / false when the client answered,
-- nil when the probe is absent or threw (the caller keeps its own absent-policy).
-- RegisterEvent on an unknown event throws, and the probe itself can throw on a
-- client that restricts it, so it is pcall-wrapped like the siblings in
-- cast_bar/stance_icon/power_bar.
---@param event_name string
local function probe_event_valid(event_name)
	local event_utils = C_EventUtils
	local probe = type(event_utils) == "table" and event_utils.IsEventValid or nil
	if type(probe) ~= "function" then
		return nil
	end
	local ok, answer = pcall(probe, event_name)
	if not ok or type(answer) ~= "boolean" then
		return nil
	end
	return answer
end

ST.DEATHKNIGHT = {}
ST.DEMONHUNTER = {}
ST.DRUID = {}
ST.EVOKER = {}
ST.HUNTER = {}
ST.MAGE = {}
ST.MONK = {}
ST.PALADIN = {}
ST.PRIEST = {}
ST.ROGUE = {}
ST.SHAMAN = {}
ST.WARLOCK = {}
ST.WARRIOR = {}

--=========================================================================================
-- Funcs/iterables to automate common tasks
--=========================================================================================
local SwingTimerInfo = function(hand)
	if STL == nil then
		return nil, nil, nil
	end
	return STL:SwingTimerInfo(hand)
end

-- Lua 5.1 has no table.pack (pinned by tests/main_init_state.lua and the
-- enemy_swing.lua header note): this shim provides it for 5.1 clients.
if not rawget(table, "pack") then
	rawset(table, "pack", function(...)
		return { n = select("#", ...), ... }
	end)
end

ST.interfaces_are_initialised = false

-- keyword-accessible tables to handle case-switching
ST.mainhand = {}
ST.offhand = {}
ST.ranged = {}

ST.class_hands = {
	DEATHKNIGHT = { "mainhand", "offhand" },
	DRUID = { "mainhand" },
	HUNTER = { "mainhand", "offhand", "ranged" },
	MAGE = { "mainhand", "ranged" },
	PALADIN = { "mainhand" },
	PRIEST = { "mainhand", "ranged" },
	ROGUE = { "mainhand", "offhand", "ranged" },
	SHAMAN = { "mainhand", "offhand" },
	WARLOCK = { "mainhand", "ranged" },
	WARRIOR = { "mainhand", "offhand", "ranged" },
}

-- Hands for the player's class. `class_hands` is keyed by the uppercase class token
-- (UnitClass's second return); a lowercase spelling is tolerated defensively, because a
-- legacy option-table definition used to clobber this table with lowercase keys - which
-- made iter_hands() index nil during OnInitialize and aborted the rest of init at login.
---@return string[]
function ST:get_class_hands()
	local hands = self.class_hands[self.player_class]
	if hands == nil and type(self.player_class) == "string" then
		hands = self.class_hands[string.upper(self.player_class)]
	end
	return hands or {}
end

local hand_next_cache = {}

---@param next_map table
---@param current string|false|nil
---@return string?
local function next_hand_iter(next_map, current)
	if current == nil then
		return nil
	end
	return next_map[current]
end

function ST:iter_hands()
	-- Iterates over melee/ranged/offhand without per-call closure allocation
	local hands = self:get_class_hands()
	local next_map = hand_next_cache[hands]
	if next_map == nil then
		next_map = {}
		---@type string|boolean
		local prev = false
		for i = 1, #hands do
			local h = hands[i]
			next_map[prev] = h
			prev = h
		end
		hand_next_cache[hands] = next_map
	end
	return next_hand_iter, next_map, false
end

-- True when the player's class has a bar for that hand. The class hands list is the
-- same authority iter_hands() uses (init_timers builds exactly one bar per entry),
-- so a class without that hand never reaches a hand-specific frame call. F2: a
-- paladin or a druid has an offhand weapon but no offhand bar, so a hand-specific
-- call for them would touch frames that were never created.
---@param hand string
function ST:has_hand(hand)
	local hands = self:get_class_hands()
	for i = 1, #hands do
		if hands[i] == hand then
			return true
		end
	end
	return false
end

---@param array table
---@return fun(): string?
function ST:generic_iter(array)
	local i = 0
	local n = #array
	return function()
		i = i + 1
		if i <= n then
			return array[i]
		end
	end
end

---@param value table|string|number|boolean|nil
---@param array table
function ST:is_value_in_array(value, array)
	for _, v in pairs(array) do
		if v == value then
			return true
		end
	end
	return false
end

---@param t table RGBA in 0-255
---@param new_alpha number?
---@return number r
---@return number g
---@return number b
---@return number? a
function ST:convert_color(t, new_alpha)
	-- Convert standard 0-255 colors down to WoW 0-1 ranges.
	local r, g, b, a = unpack(t)
	a = new_alpha or a
	r = r / 255
	g = g / 255
	b = b / 255
	return r, g, b, a
end

---@param t table RGBA in 0-1
---@param new_alpha number?
---@return number r
---@return number g
---@return number b
---@return number a
function ST:convert_color_up(t, new_alpha)
	-- Convert WoW 0-1 ranges up to standard 0-255 ranges.
	local r, g, b, a = unpack(t)
	a = new_alpha or a
	r = r * 255
	g = g * 255
	b = b * 255
	return r, g, b, a
end

---@param hand string
---@return Frame?
function ST:get_anchor_frame(hand)
	-- Gets the main anchor frame for the hand.
	local state = self[hand]
	if type(state) ~= "table" then
		return nil
	end
	return state.anchor_frame
end

---@param hand string
---@return Frame?
function ST:get_hiding_anchor_frame(hand)
	-- Get the hiding anchor frame, which also gets calls to show/hide.
	local anchor = self:get_anchor_frame(hand)
	if anchor == nil then
		return nil
	end
	---@cast anchor table
	return anchor.hiding_anchor_frame
end

---@param hand string
---@return Frame?
function ST:get_bar_frame(hand)
	-- Gets the bar frame for the hand.
	-- This is the frame with the backdrop, but *not* the frame
	-- with the bar visuals - that's a child of this one.
	local anchor = self:get_anchor_frame(hand)
	if anchor == nil then
		return nil
	end
	---@cast anchor table
	return anchor.bar_frame
end

---@param hand string
---@return Frame?
function ST:get_visuals_frame(hand)
	local bar_frame = self:get_bar_frame(hand)
	if bar_frame == nil then
		return nil
	end
	---@cast bar_frame table
	return bar_frame.visuals_frame
end

function ST:get_profile_table()
	return self.db.profile
end

---@return table?
function ST:get_class_table()
	-- The profile row for the playing class. nil is a legitimate answer: the
	-- accessor is the shared seam every module type-checks (bars.lua pcall+type,
	-- hud.lua `or {}`, practice_ui.lua), and pre-init / sandbox callers have no
	-- AceDB yet. Returning nil here (instead of index-nil-throwing) preserves the
	-- one behaviour every caller already branches on; the caller decides whether
	-- that is "bar disabled" (main), "no HUD" (hud) or "defaults" (practice).
	local profile = self.db and self.db.profile
	if type(profile) ~= "table" then
		return nil
	end
	-- AceDB '**' trap: a plain read of a missing class token materialises a junk
	-- defaults row instead of nil. rawget keeps the documented nil answer (unknown
	-- class / pre-AceDB caller) without creating a row on the profile.
	return rawget(profile, self.player_class)
end

---@param hand string
---@return table?
function ST:get_hand_table(hand)
	-- Same contract as get_class_table: a class row without this hand (a class
	-- that does not ship the hand) answers nil instead of throwing, and every
	-- per-hand consumer already treats nil as "not configured / not built".
	local class = self:get_class_table()
	if type(class) ~= "table" then
		return nil
	end
	return class[hand]
end

-- PLAYER_SWING_RANGE_UPDATE payload cache freshness (RGX-pattern borrow, 2026-12-12):
-- the client signals the native answer on every range crossing for armed swing
-- types, so a just-signalled answer IS the native answer - re-querying it via the
-- pcall'd IsTargetWithinSwingRange up to three times per hand per visibility pass
-- (~180/s worst case) was pure waste. The window bounds staleness anyway: past it,
-- the native query resumes. Entries are cleared on target change and when the
-- client signals checksRange == false (no check armed for that swing type).
local SWING_RANGE_CACHE_SECONDS = 0.5

---@param hand string
function ST:get_in_range(hand)
	-- Tri-state answer: true (in range) | false (definitively out of range) |
	-- nil (unknown). Callers that need certainty must compare against the exact
	-- token they require (`== false` to dim, `== true` to require range); a nil
	-- must never be read as out of range.
	-- Hunter Sniper band (exact tier): a proven in_sniper_range reading
	-- (exact yards past the Auto edge, inside the Sniper edge) is in range
	-- for the ranged bar even when the native swing answer stops at weapon
	-- range - the dim edge is the learned Sniper edge. The 0.5 s dwell in
	-- handle_oor_hand still governs every alpha change; only this edge
	-- answer changes.
	if hand == "ranged" and self.player_class == "HUNTER" and self.in_sniper_range == true then
		return true
	end
	local cache = self.swing_range_cache
	if type(cache) == "table" then
		local entry = cache[hand]
		if type(entry) == "table" and type(entry.in_range) == "boolean"
			and type(entry.at) == "number"
			and api and type(api.get_time) == "function" then
			local now_ok, now = pcall(api.get_time)
			if now_ok and type(now) == "number" and now >= entry.at
				and (now - entry.at) <= SWING_RANGE_CACHE_SECONDS then
				self.swing_range_cache_hits = (self.swing_range_cache_hits or 0) + 1
				return entry.in_range
			end
		end
	end
	local native_in_range = api and api.is_target_in_swing_range and api.is_target_in_swing_range(hand)
	if native_in_range ~= nil then
		-- The client made the check and answered: false is a definitive
		-- out-of-range. compat.lua maps a nil/secret/throwing native read to
		-- nil here, and Blizzard documents that nil form as "no range check
		-- could be made ... Nil must not be treated as out of range"
		-- (SwingTimerDocumentation.lua IsTargetWithinSwingRange, origin/forever).
		return native_in_range
	end
	-- Fallback poll (clients without the native check). The poll flags alone
	-- cannot distinguish "target is far" from "nothing is known": they sit at
	-- false before the first poll and whenever the exact-yards probe answers
	-- nil (update_range_state), which is the no-target / unreadable state. So
	-- the fallback is definitive only when an exact reading was actually
	-- published for an attackable target; anything else stays unknown (nil).
	local yards = self.target_distance
	if type(yards) ~= "number" or yards ~= yards or yards == math.huge or yards == -math.huge then
		return nil
	end
	if self.has_attackable_target ~= true then
		return nil
	end
	if hand == "ranged" then return self.in_ranged_range else return self.in_melee_range end
end

---@param hand string
function ST:hide_bar(hand)
	-- Twist Practice owns the mainhand bar while its session runs: the simulated swing
	-- must stay visible even though the range-finder loop (set_bar_visibilities every
	-- 0.05 s) re-applies the user's show conditions. Every other hand keeps them.
	if hand == "mainhand" and st.practice_ui and st.practice_ui.is_active() then
		return
	end
	-- HU-22 lazy bars: an unbuilt hand has no frames (bars.lua getters are
	-- nil-safe); hiding it is a no-op, exactly like a disabled bar.
	local bar_frame = self:get_bar_frame(hand)
	if bar_frame == nil then
		return
	end
	bar_frame:Hide()
	local hiding_anchor_frame = self:get_hiding_anchor_frame(hand)
	if hiding_anchor_frame ~= nil then
		hiding_anchor_frame:Hide()
	end
end

---@param db_class table?
---@param hand string
function ST:check_bar_enable_settings(db_class, hand)
	-- Function to check if the settings indicate the bar should be shown or hidden.
	-- Twist Practice owns the mainhand bar while its session runs (archive parity: the
	-- archived build's should_show_bar hook forced it visible): the simulated swing
	-- must show regardless of the user's enable/spec gating.
	if hand == "mainhand" and st.practice_ui and st.practice_ui.is_active() then
		return true
	end
	-- No class row means no bar configuration at all (an unsupported class, or a
	-- caller before AceDB is up): the bar cannot be enabled without settings, so
	-- the answer is the same one a disabled bar gets. Never show an unconfigured
	-- bar on invented defaults.
	if type(db_class) ~= "table" then
		return false
	end
	if not db_class.class_enabled then -- Global enable/disable
		return false
	end
	if not self:bar_is_enabled(hand) then -- Hand enabled
		return false
	end
	if self.current_talent_group == 1 then -- Spec 1 enabled
		if not db_class.enable_spec1 then
			return false
		end
	end
	if self.current_talent_group == 2 then -- Spec 1 enabled
		if not db_class.enable_spec2 then
			return false
		end
	end
	return true -- If we get to the end the bar should be shown.
end

---@param bar_frame table
---@param hiding_anchor_frame? table
local function show_hand_frames(bar_frame, hiding_anchor_frame)
	bar_frame:Show()
	if hiding_anchor_frame ~= nil then
		hiding_anchor_frame:Show()
	end
end

---@param hand string
function ST:show_bar(hand)
	local db_class = self:get_class_table()
	-- HU-22 lazy bars: an unbuilt hand behaves exactly like a disabled bar -
	-- nothing to show (its gate failed, so the check below would hide it).
	local bar_frame = self:get_bar_frame(hand)
	if bar_frame == nil then
		return
	end
	-- Entry-fade edge (2.2.8): remember whether the bar frame was hidden BEFORE
	-- this call's branches run. show_bar is re-entered by the 0.05 s visibility
	-- poll while continuously shown, so only a hidden -> shown transition may
	-- fade in (the fade itself lives in bars.lua: ST:bar_entry_fade, through
	-- the ST:animate_frame door). A frame without IsShown (test doubles) reads
	-- as already shown - no fade, and never a throw on the show path.
	local bar_was_hidden = type(bar_frame.IsShown) == "function" and not bar_frame:IsShown()
	-- 2026-11-18 (operator report: the melee bar "pops in at the old location, then
	-- jumps" on combat start): let the playing class settle the hand's geometry BEFORE
	-- the first Show(). The per-frame stack pass cannot cover the Show() itself, so the
	-- class gets this pre-Show seam. Guarded and nil-safe: a class without the hook (or
	-- a throwing one) changes nothing about this path.
	self:class_prepare_bar_show(hand)
	if self:check_bar_enable_settings(db_class, hand) then
		if self.player_class == "DRUID" then
			if self.should_show_bar_this_form then
				show_hand_frames(bar_frame, self:get_hiding_anchor_frame(hand))
			else
				self:note_hand_hide_reason(hand, "form")
				self:hide_bar(hand)
			end
		elseif self.player_class == "WARRIOR" then
			if db_class and db_class.hide_in_tank_spec and self.has_imp_def_stance then
				self:note_hand_hide_reason(hand, "spec")
				self:hide_bar(hand)
			elseif db_class and db_class.hide_in_arms_spec and self.has_bladestorm then
				self:note_hand_hide_reason(hand, "spec")
				self:hide_bar(hand)
			else
				show_hand_frames(bar_frame, self:get_hiding_anchor_frame(hand))
			end
		else
				show_hand_frames(bar_frame, self:get_hiding_anchor_frame(hand))
		end
	else
		-- check_bar_enable_settings refused after the poll above already cleared the class
		-- and hand enablement: what is left is the per-spec enable toggle.
		local reason = "spec"
		if type(db_class) ~= "table" then
			reason = "class-off"
		elseif not self:bar_is_enabled(hand) then
			reason = self:hand_disabled_reason(hand)
		end
		self:note_hand_hide_reason(hand, reason)
		self:hide_bar(hand)
	end
	-- The branches above either showed the hand (hidden -> shown edge: fade)
	-- or hid it (IsShown false again: no fade). pcall'd so a fade fault can
	-- never break the show that just landed. (bar_entry_fade is defined in
	-- bars.lua on ST; this handle is library-typed, hence the cast.)
	---@cast self any
	if bar_was_hidden and type(bar_frame.IsShown) == "function" and bar_frame:IsShown() == true
		and type(self.bar_entry_fade) == "function" then
		pcall(self.bar_entry_fade, self, hand)
	end
end

function ST:lock_frames()
	for hand in self:iter_hands() do
		-- HU-22: unbuilt hands have no anchor frame to lock.
		local f = self:get_anchor_frame(hand)
		if f ~= nil then
			f:SetMovable(false)
			f:EnableMouse(false)
			f:SetScript("OnMouseWheel", nil)
		end
	end
end

function ST:unlock_frames()
	for hand in self:iter_hands() do
		-- HU-22: unbuilt hands have no anchor frame to unlock.
		local f = self:get_anchor_frame(hand)
		if f ~= nil then
			f:SetMovable(true)
			f:EnableMouse(true)
			f:SetScript("OnMouseWheel", function(_, dir)
				LWIN.OnMouseWheel(f, dir)
				local ACR = LibStub("AceConfigRegistry-3.0")
				ACR:NotifyChange(ST.options_table_name)
			end
			)
		end
	end
end

--=========================================================================================
-- Funcs to initialise the addon
--=========================================================================================
function ST:OnInitialize()
	-- Get player class first
	self.player_class_pretty, self.player_class = UnitClass("player")

	-- Register our media
	LSM:Register(
		"border", "Square Full White", [[Interface\BUTTONS\WHITE8X8]]
	)
	-- Bundled fonts register only when the client can actually see the file:
	-- LSM rejects unknown font paths with a BugGrabber error (observed
	-- 2026-12-13 on a partial copy missing Media/Fonts/Lato-*.ttf), so probe
	-- C_UIFileAsset.IsKnownFile first where the client offers it. A missing
	-- bundled font then degrades to "not in the dropdown" (fetch fallbacks
	-- already cover the default), never an error at login. Clients without
	-- the probe keep the plain registration.
	---@param key string
	---@param path string
	local function register_bundled_font(key, path)
		local known_fn = C_UIFileAsset and C_UIFileAsset.IsKnownFile
		if type(known_fn) == "function" then
			local ok, known = pcall(known_fn, path)
			if ok and known ~= true then
				return
			end
		end
		LSM:Register("font", key, path)
	end
	register_bundled_font("Expressway", [[Interface\Addons\SwedgeTimer\Media\Fonts\Expressway.ttf]])
	-- Lato (Regular + Bold), cherry-picked from RGX-Framework's bundled media
	-- (2026-12-12 audit, bench/rgx_lrc3_audit_2026-12-12.md): registered through
	-- the existing LSM font registry like every other bundled face, so both appear
	-- in the existing font dropdowns with no new widget. SIL OFL 1.1 - the license
	-- text travels with the files (Media/Fonts/LICENSE-Lato.txt).
	register_bundled_font("Lato", [[Interface\Addons\SwedgeTimer\Media\Fonts\Lato-Regular.ttf]])
	register_bundled_font("Lato Bold", [[Interface\Addons\SwedgeTimer\Media\Fonts\Lato-Bold.ttf]])
	LSM:Register(
		"statusbar", "Minimalist", [[Interface\Addons\SwedgeTimer\Media\Textures\Minimalist.tga]]
	)
	-- The operator's texture, shipped as the DEFAULT status-bar texture for the
	-- addon's progress bars (operator order, 2026-10-20 - that order IS the gate
	-- for the default-visible change). It is registered in the "statusbar"
	-- registry, so it appears in the EXISTING texture dropdowns
	-- (option_table_presets.lua, values = LSM:HashTable("statusbar")) with no new
	-- widget. "Minimalist" stays registered as the shipped fallback key bars.lua
	-- degrades to when a texture fetch comes back nil.
	LSM:Register(
		"statusbar", "Wglass", [[Interface\Addons\SwedgeTimer\Media\StatusBar\Wglass.tga]]
	)

	-- Addon database
	local SwedgeTimerDB = LibStub("AceDB-3.0"):New(addon_name .. "DB", self.defaults, true)
	self.db = SwedgeTimerDB

	-- Ranged row placement (operator order 2026-10-28: "the ranged bar for other melee
	-- classes should be moved"; "it should stay with the rest, aka the new way"). AceDB
	-- fills defaults but never rewrites a saved key, so any profile created before the
	-- shipped ranged default moved still holds the power-bar row. The rule (bars.lua,
	-- layout owner) re-places that row ONCE per profile for every class that owns a ranged
	-- hand, and it is FORCED: a dragged or scaled row is moved to the new layout too - the
	-- operator ruled that the ranged bar stays with the rest of the layout, so a legacy
	-- saved position does not win (RANGED_PLACEMENT_VERSION upgrades a first-pass latch
	-- exactly once). The power-bar row under the melee stack is never given up. It runs
	-- before the options tables and before the first frame, so both read the corrected row.
	-- pcall'd: a bad profile must never abort login; a sandbox without bars.lua is a no-op.
	if type(self.migrate_ranged_placement) == "function"
		and type(self.get_profile_table) == "function" then
		local read_ok, profile = pcall(self.get_profile_table, self)
		if read_ok then
			pcall(self.migrate_ranged_placement, self, profile)
		end
	end

	-----------------------------------------------------------
	-- Dynamically construct the options tables
	-----------------------------------------------------------
	local AC = LibStub("AceConfig-3.0")
	local ACD = LibStub("AceConfigDialog-3.0")
	self:set_opts()

	self.options_table_name = addon_name .. "_Options"
	AC:RegisterOptionsTable(self.options_table_name, self.opts_table)
	self.optionsFrame = ACD:AddToBlizOptions(self.options_table_name, addon_name)

	-- Profile options
	local profiles = LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db)
	AC:RegisterOptionsTable(addon_name .. "_Profiles", profiles)
	ACD:AddToBlizOptions(addon_name .. "_Profiles", "Profiles", addon_name)

	-----------------------------------------------------------
	-- Callbackhandlers for letting the addon know that dependent
	-- libraries have their interfaces enabled.
	-----------------------------------------------------------
	-- Init our lib interfaces only once the range and swing timer
	-- libs are both loaded, as they are interdependent
	-- init_libs has a check to ensure this only happens once per reload
	self.lrc_ready = false
	self.lrc_unavailable = false             -- set by the init deadline if LRC never reports ready
	self.stl_ready = not SWING_ENGINE_AVAILABLE -- inert stand-in counts as ready
	self.llm_ready = false
	LRC.RegisterCallback(self, LRC.CHECKERS_CHANGED, function()
		self.lrc_ready = true
		-- A late report means the init deadline was wrong about LibRangeCheck:
		-- clear the fallback flag so /st diag stops reporting lrc=fallback.
		-- Range state does not depend on it (exact yards, api.UnitDistance).
		self.lrc_unavailable = false
		self:init_libs()
	end
	)
	---@cast STL any
	STL.RegisterCallback(self, "SWING_TIMER_INFO_INITIALIZED", function()
		self.stl_ready = true
		-- D8 rewire (2026-10-22): the init deadline below may have substituted
		-- the inert stand-in and finished init on it, leaving the bars
		-- engine_dead for the session. A late report from the real engine
		-- re-points STL, restores the engine line, re-registers
		-- (register_timer_callbacks carries the double-reg guard) and re-seeds
		-- the hands from the live engine -- the same seed init_timers runs,
		-- minus the frame creation (the frames already exist from the first
		-- init, and init_visuals_template must not run twice).
		if self.init_deadline_fired and STL ~= REAL_STL then
			STL = REAL_STL
			SWING_ENGINE_AVAILABLE = true
			ST.swing_engine = REAL_SWING_ENGINE
			self:register_timer_callbacks()
			self:check_weapons()
			for hand in self:iter_hands() do
				local t = { SwingTimerInfo(hand) }
				if type(t[1]) ~= "number" then
					self[hand].speed = nil
					self[hand].ends_at = nil
					self[hand].start = nil
					self[hand].engine_dead = (SWING_ENGINE_AVAILABLE == false)
				else
					if t[1] == 0 then
						t[1] = 0.1
					end
					self[hand].engine_dead = false
					self[hand].speed = t[1]
					-- Seed on OUR axis (2026-12-17): the classic engine stamps
					-- its own clock; convert with the live bias sampled on
					-- START (nil on Forever, whose stamps are already ours).
					local seed_bias = type(self.engine_clock_bias) == "number" and self.engine_clock_bias or 0
					self[hand].ends_at = type(t[2]) == "number" and t[2] + seed_bias or t[2]
					self[hand].start = type(t[3]) == "number" and t[3] + seed_bias or t[3]
				end
			end
		end
		self:init_libs()
	end
	)

	-- A library that never reports ready (an incompatible client, or an error
	-- inside its own initialisation) must not stall init_libs forever: after a
	-- grace period, initialise anyway, with the missing library disabled for
	-- this session. Range state does not depend on LibRangeCheck any more; the flag
	-- only feeds /st diag's lrc= line, and a late report clears it (callback above).
	C_Timer.After(5, function()
		if self.interfaces_are_initialised then
			return
		end
		-- Recorded for the diagnostic report: a library never reported ready in
		-- time, so this deadline had to finish the initialisation.
		self.init_deadline_fired = true
		if not self.lrc_ready then
			self.lrc_unavailable = true
			self.lrc_ready = true
		end
		if not self.stl_ready then
			STL = make_swing_stub()
			SWING_ENGINE_AVAILABLE = false
			ST.swing_engine = "inert-standin"
			self.stl_ready = true
		end
		self:init_libs()
	end
	)

	-----------------------------------------------------------
	-- Callbackhandlers that are less sensitive to load orders.
	-----------------------------------------------------------
	-- LibLatencyMonitor
	LLM.RegisterCallback(self, LLM.LATENCY_CHANGED, self.callback_event_handler)

	-- LibGlobalCooldown
	LGC.RegisterCallback(self, LGC.GCD_STARTED, self.callback_event_handler)
	LGC.RegisterCallback(self, LGC.GCD_OVER, self.callback_event_handler)
	LGC.RegisterCallback(self, LGC.GCD_DURATIONS_UPDATED, self.callback_event_handler)
	-- Forever object channel (additive; the library only fires these when it carries the
	-- opaque GCD handle, i.e. while cooldown timing is restricted). Other clients never
	-- see them, so their numeric GCD path is untouched. Guarded for an older library.
	if LGC.GCD_OBJECT_STARTED then
		LGC.RegisterCallback(self, LGC.GCD_OBJECT_STARTED, self.callback_event_handler)
	end
	if LGC.GCD_OBJECT_OVER then
		LGC.RegisterCallback(self, LGC.GCD_OBJECT_OVER, self.callback_event_handler)
	end

	-----------------------------------------------------------
	-- The set of containers and frames used in the addon.
	-- Even though many are nilled, this collates them so
	-- we have a reference to each container visually
	-- in the code.
	-----------------------------------------------------------
	-- Character info containers
	-- api.UnitGUID degrades a restricted read to nil (never a secret string later
	-- compared against CLEU guids).
	self.player_guid = api.UnitGUID("player")
	-- F2: the pre-probe default only. check_weapons derives the real value from the
	-- offhand-presence probe - the PLAYER_TARGET_SET_ATTACKING guard reads it, so it
	-- must never stay at this initial value.
	self.has_oh = false

	-- Character state containers
	self.in_combat = false
	-- Fight clock for totem-maintain gates (shaman Searing): api.get_time() of
	-- the last combat-enter; nil outside combat or when the clock did not
	-- answer (readers stay nil-safe and never prompt on a guess).
	self.fight_start_at = nil
	-- The live pull clock (BS-8 item 2 / P-17): the absolute timestamp of the
	-- expected pull, in the api.get_time() domain. nil = unknown (never a
	-- guess). See the pull-clock section below.
	self.pull_at = nil
	self.is_melee_attacking = false
	self.has_target = false
	self.has_attackable_target = false
	-- Movement state for the hunter ranged cast-window safety check (phase 1):
	-- PLAYER_STARTED_MOVING / PLAYER_STOPPED_MOVING keep api.get_time()-domain stamps,
	-- and classes/hunter.lua consumes them through
	-- hunter_window.is_stopped_position_safe.
	self.is_moving = false
	self.last_stopped_moving_at = nil

	-- Next-action guide (paladin): landed melee swings this fight; incremented on
	-- swing start in combat, reset by the guide display when guidance stops.
	self.guide_melee_count = 0

	self.current_talent_group = api.GetActiveTalentGroup()

	self.form_index = api.GetShapeshiftForm()
	self.is_cat_or_bear = false
	if self.player_class == "DRUID" then
		if self.form_index == 1 or self.form_index == 3 then
			self.is_cat_or_bear = true
		end
	end
	self.should_show_bar_this_form = true

	-- MH timer containers
	self.mainhand.start = nil
	self.mainhand.speed = nil
	self.mainhand.ends_at = nil
	self.mainhand.has_weapon = true -- always true
	self.mainhand.is_full = true -- deliberately true
	self.mainhand.is_full_timer = nil
	self.mainhand.is_paused = false
	self.mainhand.current_progress = false
	-- Swing receipts (2026-10-28): the offhand/ranged bars are activity-driven, and
	-- activity is a RECEIPT (a real swing or a real shot), never the engine's own
	-- START - the engine also starts cycles on a combat enter, an equipment change
	-- and a spell cast. See "Hand activity" below.
	-- activity_source names the writer of the last receipt ("cleu" | "forever" |
	-- "shot"); it is in-memory only and exists for the verbose /st diag receipt field.
	self.mainhand.has_activity = false
	self.mainhand.last_activity_at = nil

	-- OH containers
	self.offhand.start = nil
	self.offhand.speed = nil
	self.offhand.ends_at = nil
	self.offhand.has_weapon = false
	self.offhand.is_full = false
	self.offhand.is_full_timer = nil
	self.offhand.is_paused = false
	self.offhand.has_activity = false
	self.offhand.last_activity_at = nil

	-- ranged containers
	self.ranged.start = nil
	self.ranged.speed = nil
	self.ranged.ends_at = nil
	self.ranged.has_weapon = false
	self.ranged.is_full = false
	self.ranged.has_activity = false
	self.ranged.last_activity_at = nil
	-- Auto Shot sync state (hunter phase 1; the maths live in hunter_window.lua):
	--   synced_duration     - the auto-shot cycle length last read from
	--                         GetSpellCooldown(75), api.get_time()-domain seconds
	--   hidden_window_start / hidden_window_duration
	--                       - cached hidden cast-window bounds (phase 2 render consumes
	--                         them); nil means "recompute"
	--   auto_repeat_active  - last IsAutoRepeatSpell(75) reading (mounted hunters
	--                         always read false)
	--   last_restart_at     - clock stamp of the last deduped ranged start
	self.ranged.synced_duration = nil
	self.ranged.hidden_window_start = nil
	self.ranged.hidden_window_duration = nil
	self.ranged.auto_repeat_active = false
	self.ranged.last_restart_at = nil

	-- GCD info containers
	self.gcd = {}
	self.gcd.duration = nil
	self.gcd.expires = nil
	-- Forever object channel: the opaque GCD handle and the plain NeverSecret isOnGCD
	-- flag. The handle is not a secret; no number is derived from it. nil = no object GCD.
	self.gcd.gcd_object = nil
	self.gcd.gcd_on_gcd = nil
	self.gcd.phys_length = nil
	self.gcd.spell_length = nil



	-- Latency info containers
	self.latency = {}
	self.latency.update_interval_s = 1
	self.latency.home_ms = 0
	self.latency.calibrated_home_ms = 0
	self.latency.world_ms = 0
	self.latency.calibrated_world_ms = 0

	-----------------------------------------------------------
	-- Register WoW API events
	-----------------------------------------------------------
	self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
	self:RegisterEvent("CHARACTER_POINTS_CHANGED")
	local spells_changed_valid = probe_event_valid("SPELLS_CHANGED")
	if spells_changed_valid ~= false then
		self:RegisterEvent("SPELLS_CHANGED")
	end
	self:RegisterEvent("CURRENT_SPELL_CAST_CHANGED")
	self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
	self:RegisterEvent("PLAYER_ENTERING_WORLD")
	-- F1: the session's end. The chained error handler (installed in init_libs) is
	-- removed again here, so the next session never chains onto this session's.
	self:RegisterEvent("PLAYER_LOGOUT")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	-- Movement state and Auto Shot sync signals for the hunter ranged feature (phase 1).
	-- The movement events and SPELL_UPDATE_COOLDOWN are valid on every supported
	-- family; START_AUTOREPEAT_SPELL / STOP_AUTOREPEAT_SPELL are registered only where
	-- the client's event-validity probe accepts them (the same pattern as
	-- PLAYER_TARGET_SET_ATTACKING just below) - registering an unknown event throws.
	-- Without a probe, the family decides: the classic client line keeps them (the
	-- live clients expose them too; the probe governs wherever it exists).
	self:RegisterEvent("PLAYER_STARTED_MOVING")
	self:RegisterEvent("PLAYER_STOPPED_MOVING")
	self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
	local autorepeat_events_valid = true
	local autorepeat_start_valid = probe_event_valid("START_AUTOREPEAT_SPELL")
	local autorepeat_stop_valid = probe_event_valid("STOP_AUTOREPEAT_SPELL")
	if autorepeat_start_valid == false or autorepeat_stop_valid == false then
		autorepeat_events_valid = false
	elseif autorepeat_start_valid == nil or autorepeat_stop_valid == nil then
		autorepeat_events_valid = not st.is_mainline
	end
	if autorepeat_events_valid then
		self:RegisterEvent("START_AUTOREPEAT_SPELL")
		self:RegisterEvent("STOP_AUTOREPEAT_SPELL")
	end
	-- PLAYER_TARGET_SET_ATTACKING exists on the classic client line only, and
	-- registering an unknown event throws, so gate it by family and probe where
	-- the event-validity API is available.
	local target_attacking_valid = not st.is_mainline
	if target_attacking_valid then
		target_attacking_valid = probe_event_valid("PLAYER_TARGET_SET_ATTACKING") ~= false
	end
	if target_attacking_valid then
		self:RegisterEvent("PLAYER_TARGET_SET_ATTACKING")
	end
	if probe_event_valid("PLAYER_SWING_RANGE_UPDATE") == true then
		self:RegisterEvent("PLAYER_SWING_RANGE_UPDATE")
	end
	-- Spell range edges (C_Spell.EnableSpellRangeCheck, Forever): the event-driven twin
	-- of the swing range check above. Registered only where the client says the event
	-- exists - registering an unknown event throws, and other families never arm a
	-- spell range check, so they never receive it.
	if probe_event_valid("SPELL_RANGE_CHECK_UPDATE") == true then
		self:RegisterEvent("SPELL_RANGE_CHECK_UPDATE")
	end
	-- Immediate range refresh on target swap (same probe gate; the event exists on
	-- every supported client, and registering an unknown event throws). Only a
	-- valid probe registers; an absent or throwing probe keeps the historical
	-- "do not register" answer of this site.
	if probe_event_valid("PLAYER_TARGET_CHANGED") == true then
		self:RegisterEvent("PLAYER_TARGET_CHANGED")
	end
	-- Forever incoming-parry haste (2026-12-12 D3): UNIT_COMBAT is victim-side
	-- feedback (amount secret), unit-filtered to "player" on a dedicated frame -
	-- AceEvent has no RegisterUnitEvent. Forever-gated (classic clients keep the
	-- CLEU path above; registering a second parry source there would double-apply
	-- haste) and probe-gated with an exact `== true` (registering an unknown
	-- event throws).
	if st.family == "FOREVER" and probe_event_valid("UNIT_COMBAT") == true then
		local unit_combat_frame = CreateFrame("Frame")
		if type(unit_combat_frame) == "table"
			and type(unit_combat_frame.RegisterUnitEvent) == "function" then
			unit_combat_frame:RegisterUnitEvent("UNIT_COMBAT", "player")
			unit_combat_frame:SetScript("OnEvent", function(_, combat_event, unit, action, flag_text, amount, school_mask)
				ST:UNIT_COMBAT(combat_event, unit, action, flag_text, amount, school_mask)
			end)
			self.unit_combat_frame = unit_combat_frame
		end
	end
	self:RegisterEvent("PLAYER_REGEN_DISABLED")
	self:RegisterEvent("PLAYER_ENTER_COMBAT")
	self:RegisterEvent("PLAYER_LEAVE_COMBAT")
	self:RegisterEvent("UNIT_AURA")
	-- Resource tracking for the warrior/druid rage-vs-queued-cost colouring. The
	-- handler (ST:UNIT_POWER_FREQUENT) already exists; without this registration the
	-- entire rage feature was unreachable.
	self:RegisterEvent("UNIT_POWER_FREQUENT")
	-- The classic combat log feeds the paladin twist state machine and the warrior
	-- Overpower dodge-proc window (reference State.lua:1315-1321/1340-1349), plus the
	-- neutral pre-pass in ST:COMBAT_LOG_EVENT_UNFILTERED (extra-attack suppression
	-- and incoming-parry haste, reference State.lua:1305-1328/1365-1369). Only the
	-- classic client line has it; Mainline-code clients (Retail, Forever) have no
	-- classic combat log, so no window can ever arm there. Every classic-line class
	-- registers (G2: the neutral handling is class-independent - the pre-pass arms
	-- suppression/parry for all hands on every class, and the class dispatch below
	-- still forwards only to the modules that read the log); Mainline-code clients
	-- never register.
	if not st.is_mainline then
		self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	end
	self:RegisterEvent("UNIT_SPELLCAST_FAILED_QUIET")
	self:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
	-- Player spellcast lifecycle for the class modules (weave assist and friends).
	-- Unlike PLAYER_TARGET_SET_ATTACKING these events exist on every supported
	-- client, so they need no family/validity gate.
	self:RegisterEvent("UNIT_SPELLCAST_START")
	self:RegisterEvent("UNIT_SPELLCAST_DELAYED")
	self:RegisterEvent("UNIT_SPELLCAST_STOP")
	self:RegisterEvent("UNIT_SPELLCAST_INTERRUPTED")
	self:RegisterEvent("UNIT_SPELLCAST_FAILED")
	self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_START")
	self:RegisterEvent("UNIT_SPELLCAST_CHANNEL_STOP")
	self:RegisterEvent("UNIT_TARGET")
	self:RegisterEvent("UPDATE_SHAPESHIFT_FORM")

	-----------------------------------------------------------
	-- Register Slashcommands
	-----------------------------------------------------------
	self:register_slashcommands()
end

--=========================================================================================
-- Class activation (operator order 2026-10-21)
--=========================================================================================
-- The class files register their body as a loader in st.class_loaders at load; the
-- SELECTED class is activated here, during init, because the SavedVariables are not
-- readable while the files execute. Activation runs before post_init, whose class hook
-- is what brings up the practice panel and the HUD (tests/main_init_state.lua pins that
-- order). With the default "Auto" the active class is the one being played, so a rogue
-- session behaves exactly as it did when every class file ran at load.
-- Fail closed: a missing loader or a loader that throws never aborts init. On a throw
-- the class table is reset to a fresh empty table (no half-state) and the user sees one
-- clear line. A class file that still runs its body at load (the pre-loader shape) is
-- already populated and is never reported as missing.
function ST:activate_class()
	if self.class_activated then
		return self.class_activated
	end
	self.class_activated = true
	-- The shared layer's one fact about class features (C7): the class whose
	-- loader ran. nil until a loader succeeds, so a shared module always reads
	-- ST.active_class and never guesses from player_class.
	self.active_class = nil

	-- No class row means no stored class-module choice; nil selection reads as
	-- "Auto" below (the shipped default), i.e. activate the class being played.
	local class_db = self:get_class_table()
	-- rawget: class_activation sits on a '**'-metatabulated class row, so a
	-- plain read of an absent key materialises a junk hand row.
	---@type string?
	local selection = (type(class_db) == "table") and rawget(class_db, "class_activation") or nil
	local explicit = type(selection) == "string" and string.lower(selection) ~= "auto"
	if not explicit then
		selection = self.player_class
	end
	local class = type(selection) == "string" and string.upper(selection) or nil
	local loaders = st.class_loaders
	local loader = class and loaders and loaders[class] or nil
	if type(loader) ~= "function" then
		local already_loaded = class ~= nil and type(self[class]) == "table"
			and next(self[class]) ~= nil
		-- Auto on a class this addon has no module for is today's unsupported-class
		-- path and stays silent; an explicit pick is intent, so it gets the notice.
		if explicit and not already_loaded then
			self:Print("SwedgeTimer: no class module is available for "
				.. tostring(class or selection) .. "; its class features stay disabled.")
		end
		return false, "no-loader"
	end
	local ok, err = pcall(loader)
	if not ok then
		if class then
			self[class] = {}
		end
		self:Print("SwedgeTimer: the " .. tostring(class) .. " class module failed to load ("
			.. tostring(err) .. "); its class features stay disabled for this session.")
		return false, err
	end
	-- R0 (class-isolation 2026-10-21): record the class that actually owns the
	-- populated module table. The shared layer keys every class feature on this
	-- field, so an explicit non-playing pick behaves as the selected class.
	self.active_class = class
	return true
end

function ST:init_libs()
	-- This function inits our interfaces to the libraries we use,
	-- but only once those libraries are fully ready and have
	-- all of the information necessary.
	if self.interfaces_are_initialised then
		return
	end
	if not (self.lrc_ready and self.stl_ready) then
		return
	end
	-- Operator order 2026-10-21: only the SELECTED class's module executes. This is
	-- the first point where the SavedVariables (AceDB) are readable, and it is before
	-- the class post_init hook and the practice/HUD init that hook performs.
	self:activate_class()
	self.interfaces_are_initialised = true
	-- F1 (deep audit 2026-10-19): the chained error handler was never installed, so
	-- the diagnostic report's "errors none" line was a false negative - with no
	-- handler there was nothing that could ever have been observed. Install the
	-- chain now (the interfaces are up, so the rest of the session is covered) and
	-- remove it again on PLAYER_LOGOUT. The handler itself lives in diag.lua; this
	-- is the only caller.
	if st.diag and type(st.diag.install_error_handler) == "function" then
		st.diag.install_error_handler()
	end
	self:init_timers()
	self:init_range_finders()
	self:post_init()

	-- If requested, print a welcome message once everything is
	-- initialised properly.
	local db = self:get_profile_table()
	if db.welcome_message then
		self:Print("Version " .. version .. " loaded!")
	end

	-- No swing engine at all (Retail, or a Forever engine that never reported
	-- ready - see the init deadline): say so once, instead of leaving the user
	-- wondering why the swing bars never move.
	if not SWING_ENGINE_AVAILABLE then
		self:Print("Swing timer bars are unavailable on this client; range and GCD features remain active.")
	end

	-- Range state no longer depends on LibRangeCheck (exact yards, api.UnitDistance):
	-- a library that missed the deadline needs no disable notice here. The lrc_ready /
	-- lrc_unavailable flags stay for /st diag's lrc= line only.

	-- One-line readiness self-report for the owner's test session; /st diag prints
	-- the verbose form. Print-only, pcall-guarded end to end (see diag.lua).
	if st.diag then
		st.diag.report(self)
	end

	self:apply_blizzard_swing_timer_visibility()
end

-- HU-22 lazy-bars build point (init / equip; the options layer reuses this
-- method when a hand is enabled mid-session): bring one hand's frames up
-- through the display lane's gate and install its tick exactly once.
-- ST:ensure_bar (bars.lua) builds idempotently and reports false when gated
-- off; environments without bars.lua keep the legacy unconditional build, so
-- offline suites that stub the visuals keep their exact behaviour.
---@param hand string
function ST:bring_up_hand(hand)
	if type(self.ensure_bar) == "function" then
		if not self:ensure_bar(hand) then
			return false
		end
	else
		self:init_visuals_template(hand)
		self:set_bar_texts(hand)
	end
	local bar_frame = self:get_bar_frame(hand)
	if bar_frame == nil then
		return false
	end
	if bar_frame:GetScript("OnUpdate") ~= nil then
		return true
	end
	-- hook the onupdate (st.diag may install a per-tick counter wrapper; default OFF
	-- installs the original untouched - see diag.lua's wrap_onupdate)
	local onupdate = self[hand].onupdate
	if st.diag and st.diag.wrap_onupdate then
		onupdate = st.diag.wrap_onupdate(self, hand, onupdate)
	end
	---@cast onupdate fun(elapsed: number)
	-- The client invokes frame scripts as (frame, elapsed); the hand handlers take the
	-- elapsed only, so adapt once here at the install boundary (diag's wrapper keeps the
	-- same one-argument contract).
	bar_frame:SetScript("OnUpdate", function(_, elapsed)
		onupdate(elapsed)
	end)
	return true
end

function ST:init_timers()
	self:register_timer_callbacks()
	self:check_weapons()
	for hand in self:iter_hands() do
		local t = { SwingTimerInfo(hand) }
		if type(t[1]) ~= "number" then
			-- Unknown engine shape (the inert stand-in returns nil): never invent a
			-- cycle. The per-hand flag is what bars.lua renders as "engine offline".
			self[hand].speed = nil
			self[hand].ends_at = nil
			self[hand].start = nil
			self[hand].engine_dead = (SWING_ENGINE_AVAILABLE == false)
		else
			-- If the player has a shield, the below check prevents zero
			-- division errors in the offhand timer bar initialisation.
			if t[1] == 0 then
				t[1] = 0.1
			end
			self[hand].engine_dead = false
			self[hand].speed = t[1]
			-- Seed on OUR axis (2026-12-17): after a loading screen the bias
			-- sampled pre-load persists, and an unconverted seed would sit a
			-- whole load-duration off. Nil bias (Forever) converts by 0.
			local seed_bias = type(self.engine_clock_bias) == "number" and self.engine_clock_bias or 0
			self[hand].ends_at = type(t[2]) == "number" and t[2] + seed_bias or t[2]
			self[hand].start = type(t[3]) == "number" and t[3] + seed_bias or t[3]
		end
		-- HU-22 init build point: frames exist only when the hand is enabled
		-- AND in use. State seeds above stay unconditional so /st diag reads
		-- the engine even for hands with no frames.
		self:bring_up_hand(hand)
	end
end

function ST:register_timer_callbacks()
	-- D8 rewire guard (2026-10-22): init_timers runs once per init, but the
	-- late-INFO rewire above re-runs registration on a different engine object.
	-- Re-registering on the same v7 registry would overwrite the same
	-- self-keyed entries (harmless), but never do it twice all the same.
	if self.swing_timer_registered_on == STL then
		return
	end
	self.swing_timer_registered_on = STL
	STL.RegisterCallback(self, "SWING_TIMER_CLIPPED", self.callback_event_handler)
	STL.RegisterCallback(self, "SWING_TIMER_DELTA", self.callback_event_handler)
	STL.RegisterCallback(self, "SWING_TIMER_PAUSED", self.callback_event_handler)
	STL.RegisterCallback(self, "SWING_TIMER_START", self.callback_event_handler)
	STL.RegisterCallback(self, "SWING_TIMER_STOP", self.callback_event_handler)
	STL.RegisterCallback(self, "SWING_TIMER_UPDATE", self.callback_event_handler)
end

function ST:check_weapons()
	-- Detect what weapon types are equipped.
	-- Before we used the LibClassicSwinngTimer function to get the attack speeds.
	-- This lib used the same events that this function is triggered on internally,
	-- which led to inconsistencies depending on callback order. Using the basic
	-- WoW API to make these checks fixes the issue.
	--
	-- A-3/A-4 (2026-11-06): a stat read can be RESTRICTED (secret) on the Forever
	-- client, and compat degrades that to nil. The old `or 0` turned "unknown" into
	-- "no weapon", which disables the hand's bar (bar_is_enabled), refuses the lazy
	-- build and gates the out-of-range alpha until the next equipment event - the
	-- persistent form of "Auto Shot fires but is not displayed". Only a READABLE
	-- number may move the flag; an unreadable answer keeps the previous value. A real
	-- unequip still answers 0 on a readable client and clears it.
	local _, speed_offhand = api.UnitAttackSpeed("player")
	if type(speed_offhand) == "number" then
		self.offhand.has_weapon = speed_offhand > 0
	end
	local speed_ranged = api.UnitRangedDamage("player")
	if type(speed_ranged) == "number" then
		self.ranged.has_weapon = speed_ranged > 0
	end
	-- F2 (deep audit 2026-10-19): has_oh is the offhand-presence guard of
	-- ST:PLAYER_TARGET_SET_ATTACKING. It was initialised false and never set again,
	-- so that handler always returned at its guard and the offhand re-sync never ran
	-- in production. It is derived here from the very same probe that fills
	-- offhand.has_weapon, so the two can never disagree, and it follows every weapon
	-- change (PLAYER_EQUIPMENT_CHANGED calls this function for the weapon slots).
	self.has_oh = self.offhand.has_weapon == true
end

-- v2.2.2 (operator 2026-11-16): the standalone bottom ranged-distance bar is RETIRED for
-- hunters — they use the left-side range helper (hunter_ui.lua) exclusively. This is a
-- wiring-layer gate: weave_range.lua itself stays intact (other classes may still opt in,
-- and the module's offline suites exercise it directly), but no frame or driver is ever
-- created for a hunter, so the bar cannot appear in the shipped addon. The one-time saved
-- key migration below keeps the profile/options honest; the option is hidden for hunters.
local WEAVE_HUNTER_RETIRED_FLAG = "weave_hunter_retired_v222"

-- One-time migration: force a saved hunter weave_range_enabled key OFF once so the stored profile
-- agrees with the init gate and the hidden option. rawget/rawset avoid AceDB's '**' trap (a
-- plain read of a missing flag materialises a junk row — see get_class_table above). A
-- no-op for non-hunters and for an already-migrated profile.
function ST:migrate_weave_range_hunter()
	if self.player_class ~= "HUNTER" then
		return false
	end
	local profile = self.db and self.db.profile
	if type(profile) ~= "table" or rawget(profile, WEAVE_HUNTER_RETIRED_FLAG) == true then
		return false
	end
	---@type table?
	local hunter_db = rawget(profile, "HUNTER")
	if type(hunter_db) == "table" and hunter_db.weave_range_enabled ~= false then
		hunter_db.weave_range_enabled = false
	end
	rawset(profile, WEAVE_HUNTER_RETIRED_FLAG, true)
	return true
end

-- B-1 (2026-11-06): the ranged distance bar's init used to be an unguarded call in
-- post_init's tail. One throw before it (or a throwing init) left the driver frame
-- uncreated for the session with no receipt. This seam isolates the call, says so once,
-- and is safe to call twice: weave.init is idempotent (it returns early when the frame
-- or the inert flag exists).
function ST:init_weave_range()
	-- v2.2.2: hunters never create the bottom distance bar (left helper is the only aid).
	if self.player_class == "HUNTER" then
		return false
	end
	local weave = st.weave_range
	if type(weave) ~= "table" or type(weave.init) ~= "function" then
		return false
	end
	if weave.frame ~= nil then
		return true
	end
	if weave.inert == true then
		-- The module already answered "no UIParent/CreateFrame" - another call cannot
		-- change that, and retrying would be a lie about progress.
		return false
	end
	local ok, err = pcall(weave.init, self)
	if not ok then
		if not self.weave_range_init_notice_shown then
			self.weave_range_init_notice_shown = true
			self:Print("The ranged distance bar could not be created and was isolated: "
				.. tostring(err))
		end
		return false
	end
	return weave.frame ~= nil
end

-- Forever-only aura icon row (aura_icons.lua): creates the native Forever aura
-- containers above the topmost visible swing bar. Mirrors ST:init_weave_range: the
-- module answers false before a frame exists on every non-Forever family, an absent
-- module (harness sandbox) is a no-op, and a throwing module costs only the row - never
-- the rest of init. A later world-entry/retry pass lives inside the module itself.
function ST:init_aura_icons()
	local A = st.aura_icons
	if type(A) ~= "table" or type(A.init) ~= "function" then
		return false
	end
	local ok, created = pcall(A.init, self)
	if not ok then
		if not self.aura_icons_init_notice_shown then
			self.aura_icons_init_notice_shown = true
			self:Print("The aura icon row could not be created and was isolated: " .. tostring(created))
		end
		return false
	end
	return created == true
end

-- The left-side stance/aspect icon (stance_icon.lua, one per class id list): mirrors
-- ST:init_aura_icons exactly. The module lands in the TOC from the stance lane, so an
-- absent module (an older profile / a harness sandbox) is a harmless no-op; a throwing
-- init costs only the icon, never the rest of post_init; and the once-per-session
-- PLAYER_ENTERING_WORLD retry below gives a deferred/absent creation one more attempt.
function ST:init_stance_icon()
	local S = st.stance_icon
	if type(S) ~= "table" or type(S.init) ~= "function" then
		return false
	end
	local ok, created = pcall(S.init, self)
	if not ok then
		if not self.stance_icon_init_notice_shown then
			self.stance_icon_init_notice_shown = true
			self:Print("The stance icon could not be created and was isolated: " .. tostring(created))
		end
		return false
	end
	return created == true
end

function ST:init_utility_hud()
	local U = st.utility_hud
	if type(U) ~= "table" or type(U.init) ~= "function" then
		return false
	end
	local ok, created = pcall(U.init, self)
	if not ok then
		if not self.utility_hud_init_notice_shown then
			self.utility_hud_init_notice_shown = true
			self:Print("The Utility Cooldown HUD could not be created and was isolated: " .. tostring(created))
		end
		return false
	end
	return created == true
end

function ST:init_class_tools_hud()
	local C = st.class_tools_hud
	if type(C) ~= "table" or type(C.init) ~= "function" then
		return false
	end
	local ok, created = pcall(C.init, self)
	if not ok then
		if not self.class_tools_hud_init_notice_shown then
			self.class_tools_hud_init_notice_shown = true
			self:Print("The Class Tools HUD could not be created and was isolated: " .. tostring(created))
		end
		return false
	end
	return created == true
end

function ST:post_init()
	-- Takes care of any miscellaneous widget/state manipulation that needs to run
	-- once the libraries and addon are initialised.
	self:set_gcd_times_before_swing_seconds()
	self:on_latency_update()
	-- self:get_druid_talent_info()
	self:get_talent_information()
	self:determine_form_visibility_flag()
	for hand in self:iter_hands() do
		self:set_gcd_marker_positions(hand)
		-- self:set_bar_full_state(hand)
		self:on_bar_inactive(hand)
		self[hand].is_full = true
	end

	local post_init_class = self[self.player_class]
	if type(post_init_class) == "table" and post_init_class.post_init then
		-- R4 (class post_init isolation, 2026-10-21): a throwing class post_init used to
		-- abort ST:post_init before the shared widgets below (frame lock state, bar
		-- visibility, the TBC aura poll), and the error escaped into init_libs. One
		-- guarded site per class: the first throw is announced, every throw is counted
		-- and the site is quarantined after st.guard.QUARANTINE_THROWS (25), exactly
		-- like the other hook sites.
		st.guard.run(self, "class:" .. tostring(self.player_class) .. ":post_init",
			function(addon)
				local class_module = addon[addon.player_class]
				class_module.post_init(addon)
			end, self)
	end

	-- v2.2.2: retire the hunter bottom distance bar's saved key before the wiring gate so
	-- the profile/options agree with the fact that no hunter frame is created below.
	self:migrate_weave_range_hunter()
	-- Melee-weave proximity bar (weave_range.lua): creates its hidden frame and driver
	-- here for non-hunters only (v2.2.2: hunters use the left-side range helper instead).
	-- The enable rule lives in weave_range.lua: the shared default is opt-in/off, an
	-- explicit per-class toggle always wins. The driver gates and drives itself through
	-- init()/poll(); an absent module (harness sandboxes) stays a no-op here.
	-- B-1: guarded seam + one world-entry retry (see init_weave_range).
	self:init_weave_range()

	-- Set frames to locked or unlocked based on settings. No class row means no
	-- stored lock choice, and the shipped default is locked (class_defaults
	-- timers_locked = true): keep the frames locked rather than invent an
	-- unlocked state the user never chose.
	local db_class = self:get_class_table()
	if type(db_class) ~= "table" or (db_class or {}).timers_locked then
		self:lock_frames()
	else
		self:unlock_frames()
	end
	-- 2026-11-18 (audit LOW L3): the post-init pass routes through the SAME visibility
	-- decision the 0.05 s poll uses. A bare show_bar() here bypassed the show rule, the
	-- activity gate and the class hand veto (the hunter distance rule), so a hunter
	-- logging in at 30 yd would re-show the melee hands for one poll tick.
	for hand in self:iter_hands() do
		self:handle_bar_visibility(hand)
	end

	-- Power bar (power_bar.lua): created after the swing bars are built and shown,
	-- because it anchors to a melee bar's frame. A flavor/sandbox without the module
	-- is a no-op; the module itself is nil-safe and hides on every unknown read.
	if st.power_bar and type(st.power_bar.init) == "function" then
		st.power_bar.init(self)
	end

	-- Aura icon row (aura_icons.lua): WoW Forever only, after the bars exist because the
	-- row anchors above the topmost visible one. On every other family the module's gate
	-- answers false before a frame, an event or an aura read exists, so this call is the
	-- only cross-family delta (one table lookup + one call).
	self:init_aura_icons()

	-- Stance/aspect icon (stance_icon.lua, 2026-11-18): one left-side identity slot,
	-- initialised right after the aura row through the same guarded seam. An absent
	-- module (before the stance lane's file is in the TOC) is a harmless no-op; a world
	-- entry retry below covers a deferred creation exactly once.
	self:init_stance_icon()

	-- Proc-alert group (alert_group.lua, 2026-12-13): the center-screen proc/reminder
	-- group, initialised right after the stance icon through the same guarded seam.
	-- The module reads only the ACTIVE class's published alert state at tick time and
	-- stays inert when nothing publishes, so this call is the only wiring it needs.
	if st.alert_group and type(st.alert_group.init) == "function" then
		st.alert_group.init(self)
	end

	-- Generic cast bar (cast_bar.lua, 2026-12-13): icon/name/progress for the
	-- classes with no cast surface of their own. The module itself refuses
	-- every unsupported class (hunter/warrior/rogue create nothing and read
	-- nothing), so this guarded call is the only wiring it needs beside the
	-- alert group; the shaman/druid/paladin post_init seams re-call the
	-- idempotent init from their own class modules.
	if st.cast_bar and type(st.cast_bar.init) == "function" then
		st.cast_bar.init(self)
	end

	-- Side HUDs (utility_hud.lua + class_tools_hud.lua): isolated so a deferred or missing
	-- module never blocks post_init, with once-per-session PLAYER_ENTERING_WORLD retries.
	self:init_utility_hud()
	self:init_class_tools_hud()

	-- TBC Anniversary: UNIT_AURA does not fire reliably there, so start the 0.05 s
	-- aura re-parse loop (TBC family only; a no-op everywhere else).
	self:start_aura_poll()
end

--=========================================================================================
-- TBC player-aura poll (UNIT_AURA does not fire reliably on TBC)
--=========================================================================================
-- Archive docs/swedge/SwedgeTimer_TBC/player.lua:913-918 re-runs
-- st.player.on_player_aura_change() every 0.05 s from the OnUpdate accumulator, so
-- seal changes are never missed. This is the same path through the rf_update-style
-- C_Timer loop: the tick re-runs the UNIT_AURA handler's exact parse path
-- (ST:class_on_aura_change, with its interfaces_are_initialised guard) on the same
-- 0.05 s cadence, on TBC-family clients only. Every other family returns before
-- arming anything, so those clients are byte-identical.
-- Archive parity: the archive poll is unconditional -- no combat gate and no
-- out-of-combat state-change skip -- so this loop is unconditional too; the only
-- throttle besides the cadence is the shared init guard. Deviation: the archive
-- accumulates frame elapsed time while this loop re-arms a C_Timer (the pattern
-- rf_update already uses), because main.lua has no per-frame OnUpdate.
local AURA_POLL_INTERVAL = 0.05

function ST:start_aura_poll()
	if st.family ~= "TBC" then
		return
	end
	if self.aura_poll_running then
		return
	end
	self.aura_poll_running = true
	self.aura_poll_interval = AURA_POLL_INTERVAL
	if not self.aura_poll_fn then
		self.aura_poll_fn = function() self:aura_poll_tick() end
	end
	C_Timer.After(AURA_POLL_INTERVAL, self.aura_poll_fn)
end

function ST:aura_poll_tick()
	if st.family ~= "TBC" then
		return
	end
	-- The loop is armed once from post_init and must outlive the init window: gate
	-- only the work, exactly like ST:UNIT_AURA does, and always re-arm so a tick
	-- that fires before the libraries report never kills the loop.
	if self.interfaces_are_initialised then
		self:class_on_aura_change()
	end
	if not self.aura_poll_fn then
		self.aura_poll_fn = function() self:aura_poll_tick() end
	end
	C_Timer.After(AURA_POLL_INTERVAL, self.aura_poll_fn)
end

--=========================================================================================
-- CallbackHandlers
--=========================================================================================
---@param event string
function ST:COMBAT_LOG_EVENT_UNFILTERED(event, ...)
	-- AceEvent dispatches handlers as (event, ...): keep the event name in the
	-- forwarded arguments so each class module's signature lines up (the paladin
	-- twist chain and the warrior Overpower proc both read it).
	if not self.interfaces_are_initialised then
		return
	end
	if select("#", ...) == 0 and api.CombatLogGetCurrentEventInfo then
		return self:COMBAT_LOG_EVENT_UNFILTERED(event, api.CombatLogGetCurrentEventInfo())
	end

	-- Noise filter: only process combat log events involving the player or current target/enemy.
	local num_args = select("#", ...)
	if num_args >= 8 then
		local player_guid = self.player_guid or (type(UnitGUID) == "function" and UnitGUID("player")) or nil
		local target_guid = type(UnitGUID) == "function" and UnitGUID("target") or nil
		if player_guid or target_guid then
			local source_guid = select(4, ...)
			local dest_guid = select(8, ...)
			if type(source_guid) == "string" or type(dest_guid) == "string" then
				local is_player = player_guid and ((source_guid and source_guid == player_guid) or (dest_guid and dest_guid == player_guid))
				local is_enemy = target_guid and ((source_guid and source_guid == target_guid) or (dest_guid and dest_guid == target_guid))
				if not is_player and not is_enemy then
					return
				end
			end
		end
	end

	-- Neutral pre-pass (all CLEU-registered classes): extra-attack and parry
	-- handling the class modules do not own. Runs before the class dispatch and
	-- never returns early, so the twist/Overpower paths below are unaffected.
	-- The payload after the event name is the raw CombatLogGetCurrentEventInfo
	-- tuple: (timestamp, subEvent, hideCaster, sourceGUID, ..., destGUID, ...,
	-- arg12, arg13, ..., arg15, ...). Only the two subevents below are read.
	self:note_extra_attack_or_parry(select(4, ...), select(8, ...), select(2, ...),
		select(12, ...), select(15, ...))
	-- Offhand activity receipt (2026-10-28): a player-sourced SWING_DAMAGE/SWING_MISSED
	-- is a real swing, and its isOffHand slot says which hand swung (return 21 on
	-- SWING_DAMAGE, return 13 on SWING_MISSED - the same two slots the vendored library
	-- reads, LibClassicSwingTimerAPI.lua:395-407). The offhand bar is activity-driven,
	-- so this is the only classic-line signal that proves the hand actually swung; the
	-- engine's own START also fires for combat-enter / equipment / cast resets.
	local swing_event = select(2, ...)
	if (swing_event == "SWING_DAMAGE" or swing_event == "SWING_MISSED")
		and select(4, ...) == self.player_guid then
		local is_offhand = (swing_event == "SWING_DAMAGE") and select(21, ...)
			or select(13, ...)
		if is_offhand then
			self:note_hand_activity("offhand", nil, "cleu")
		end
	end
	-- Class dispatch through the same "module present and hook present" shape the
	-- other class hooks use: only the SELECTED class's module runs (operator rule
	-- 2026-10-21), so the playing class's table can be an empty {} when another
	-- class is activated. Calling the hook unconditionally made every combat-log
	-- event throw in that configuration; the neutral pre-pass above still runs.
	local class = self[self.player_class]
	if type(class) == "table" and class.on_combat_log_unfiltered then
		class.on_combat_log_unfiltered(self, event, ...)
	end
end

-- Neutral CLEU pre-pass: SPELL_EXTRA_ATTACKS arms the swing-suppression counter
-- the SWING_TIMER_START handler consumes (reference State.lua:1337-1339 followed
-- by the 1308/1322 consume-or-start on every swing: an extra attack never resets
-- the cycle), and an incoming PARRY (target == player) shortens the live mainhand
-- cycle (reference State.lua:1365-1369 + ApplyParryHaste). Source/target gated on
-- the player's own GUID; every other subevent is ignored here. State-only: the
-- bar writes happen in the swing handlers, never on this path.
---@param source_guid string?
---@param dest_guid string?
---@param sub_event string?
---@param arg12 string|number?
---@param arg15 string|number?
function ST:note_extra_attack_or_parry(source_guid, dest_guid, sub_event, arg12, arg15)
	if sub_event == "SPELL_EXTRA_ATTACKS" and source_guid == self.player_guid then
		local amount = tonumber(arg15) or 1
		if amount < 1 then
			amount = 1
		end
		self.extra_attack_pending = (self.extra_attack_pending or 0) + amount
	elseif sub_event == "SWING_MISSED" and dest_guid == self.player_guid
		and arg12 == "PARRY" then
		self:apply_parry_haste()
	end
end

-- Incoming-parry haste (reference State.lua:1176-1194): the remaining mainhand
-- time drops by 40% of the cycle, floored at 20%, by moving both ends together
-- (the bar divides elapsed by ends_at - start, so one end alone would skew it).
-- A nearly-ready cycle (at or under the floor) is left alone. No-op when no
-- mainhand cycle is live.
function ST:apply_parry_haste()
	local bar = self.mainhand
	if type(bar) ~= "table" then
		return
	end
	local speed = bar.speed
	local ends_at = bar.ends_at
	if type(speed) ~= "number" then
		return
	end
	if speed <= 0 then
		return
	end
	if type(ends_at) ~= "number" then
		return
	end
	local get_time = api and api.get_time
	local now = (type(get_time) == "function") and get_time() or nil
	if type(now) ~= "number" then
		return
	end
	local remaining = ends_at - now
	local floor = 0.2 * speed
	if remaining <= floor then
		return
	end
	local shortened = remaining - 0.4 * speed
	if shortened < floor then
		shortened = floor
	end
	bar.ends_at = now + shortened
	bar.start = bar.ends_at - speed
end

---@param event string
---@param unit string?
---@param action string?
---@param flag_text string?
---@param amount number?
---@param school_mask number?
function ST:UNIT_COMBAT(event, unit, action, flag_text, amount, school_mask)
	-- WoW Forever UNIT_COMBAT (UnitDocumentation.lua, origin/forever): victim-side
	-- combat feedback - (unitTarget, event, flagText, amount, schoolMask) with a
	-- SECRET amount. Registered unit-filtered for "player" only (registration
	-- site below), so unit is the player by construction; the explicit checks stay
	-- as defence in depth. Only incoming-parry haste consumes this event (the
	-- classic CLEU SWING_MISSED/PARRY path above can never fire on Forever):
	-- amount is ignored entirely - never compared, arithmetised or formatted.
	-- Every operand is secret-checked BEFORE any comparison (a secret string
	-- reports type "string" but raises on ==).
	if type(unit) ~= "string" or type(action) ~= "string" then
		return
	end
	if api and api.is_secret and (api.is_secret(unit) or api.is_secret(action)) then
		return
	end
	if unit ~= "player" or action ~= "PARRY" then
		return
	end
	self:apply_parry_haste()
end

-- How far the engine's clock may sit from ours and still be adopted (seconds). Two
-- frozen precise-clock offsets can only differ by loading-screen time; a reading past
-- this is a bad payload, not an axis, so the previous bias stays.
local ENGINE_CLOCK_BIAS_LIMIT = 60

---@param event string
function ST.callback_event_handler(event, ...)
	-- Func to pass all callbacks to their relevant handler. A throwing handler must
	-- not break the library's own dispatch (H3): isolate it, count it per event, and
	-- say so once per event - never silently resume without the counter.
	-- if string.find(event, "GCD") then
	-- 	st.utils.print_msg('<===============')
	-- 	st.utils.print_msg(event)
	-- 	local args = table.pack(...)
	-- 	for i=1, args.n do
	-- 		st.utils.print_msg(tostring(args[i]))
	-- 	end
	-- 	st.utils.print_msg('--------------->')
	-- end
	local handler = ST[event]
	if type(handler) ~= "function" then
		return
	end
	-- Swing-engine wire normalisation (TBC hunter ranged bar, 2026-10-21): the two
	-- engines disagree on the first payload argument. The vendored classic library
	-- re-fires its UNIT_SWING_TIMER_* events as SWING_TIMER_* WITH the unit id
	-- leading (Fire(legacy, unitId, speed, ...)), while swing_source fires
	-- speed-first; the app's handlers take speed-first. Drop a leading unit-id
	-- token here so both engines land on the same handler shape. Only the
	-- SWING_TIMER_* family is touched: GCD/latency callbacks keep their exact
	-- args, and a Forever payload (speed first, a number) passes through intact.
	local ok, err
	if type(event) == "string" and event:sub(1, 12) == "SWING_TIMER_"
		and (select(1, ...) == "player" or select(1, ...) == "target") then
		local n = select("#", ...)
		local args = { ... }
		-- Engine clock alignment (2026-10-28): the vendored library keeps its OWN
		-- precise-clock offset (Libs/LibClassicSwingTimerAPI: EnsurePreciseClockOffset)
		-- and compat keeps its own; both are frozen, and GetTime() does not advance
		-- across a loading screen while the precise clock does, so the two axes drift
		-- apart by the loading time (the operator's readout: speed=3.50 but the bar
		-- span 3.10). A START always spans exactly one speed (the lib stamps
		-- expiration = start + speed), so it carries the ENGINE's "now": the difference
		-- to ours is the live bias each stored stamp is converted by. Measured only on
		-- the engine payload (the leading unit id) - our own fallback START is already
		-- on our axis and passes on_our_axis below.
		if event == "SWING_TIMER_START" then
			local speed_arg, expiration_arg = args[2], args[3]
			local get_time = api and api.get_time
			local stamp = (type(get_time) == "function") and get_time() or nil
			if type(speed_arg) == "number" and speed_arg > 0
				and type(expiration_arg) == "number" and type(stamp) == "number" then
				local bias = stamp - (expiration_arg - speed_arg)
				if bias == bias and math.abs(bias) <= ENGINE_CLOCK_BIAS_LIMIT then
					ST.engine_clock_bias = bias
				end
			end
		end
		-- The engine's own ranged START/UPDATE is the liveness proof the TBC
		-- ranged fallback reads (see maybe_drive_ranged_fallback): stamp it so
		-- the fallback never double-drives a live engine. A pending fallback
		-- stop is cancelled with it - the engine's own timers rule from here.
		if (event == "SWING_TIMER_START" or event == "SWING_TIMER_UPDATE")
			and args[4] == "ranged" then
			local get_time = api and api.get_time
			local stamp = (type(get_time) == "function") and get_time() or nil
			if type(stamp) == "number" then
				ST.ranged_engine_stamp = stamp
			end
			local live = ST.ranged
			if type(live) == "table" and live.fallback_timer ~= nil then
				local superseded = live.fallback_timer
				live.fallback_timer = nil
				if type(superseded.Cancel) == "function" then
					pcall(function() superseded:Cancel() end)
				end
			end
		end
		ok, err = pcall(handler, ST, event, unpack(args, 2, n))
	else
		ok, err = pcall(handler, ST, event, ...)
	end
	if not ok then
		local counts = ST.callback_errors
		if not counts then
			counts = {}
			ST.callback_errors = counts
		end
		local n = (counts[event] or 0) + 1
		counts[event] = n
		if n == 1 then
			ST:Print("Swing timer callback '" .. tostring(event)
				.. "' failed and was isolated: " .. tostring(err))
		end
	end
end

-----------------------------------------------------------
-- GCD lib funcs
-----------------------------------------------------------
---@param _ string?
---@param duration number
---@param expires number
function ST:GCD_STARTED(_, duration, expires)
	self.gcd.duration = duration
	self.gcd.expires = expires
end

-- Forever object channel (additive). The HUD provider reads these two plain fields and
-- hands the opaque handle to the native cooldown sink; no value is read out of it.
---@param _ string?
---@param object table?
---@param on_gcd? boolean
function ST:GCD_OBJECT_STARTED(_, object, on_gcd)
	if type(self.gcd) ~= "table" then
		return
	end
	self.gcd.gcd_object = object
	self.gcd.gcd_on_gcd = on_gcd == true
end

function ST:GCD_OBJECT_OVER()
	if type(self.gcd) ~= "table" then
		return
	end
	self.gcd.gcd_object = nil
	self.gcd.gcd_on_gcd = nil
end

function ST:GCD_OVER()
	-- Registered in OnInitialize, so this can fire inside the ~5s init window; the
	-- visuals frames do not exist yet and indexing them used to crash.
	if not self.interfaces_are_initialised then
		return
	end
	self.gcd.expires = nil
	-- A numeric GCD_OVER is authoritative for the numeric path; clear the object channel
	-- too so a handle cannot outlive the GCD that owned it.
	self.gcd.gcd_object = nil
	self.gcd.gcd_on_gcd = nil
	for hand in self:iter_hands() do
		-- HU-22 lazy bars: an unbuilt hand has no anchor/visuals frames (they
		-- are created once by ensure_bar), so skip it instead of indexing
		-- through nil. gcd_bar is created unconditionally with the visuals
		-- frame (bars.lua init_visuals_template), so a built hand always
		-- carries one. The typeof guard mirrors bring_up_hand's seam guard:
		-- bars.lua owns bar_is_built.
		if type(self.bar_is_built) ~= "function" or self:bar_is_built(hand) then
			local visuals_frame = self:get_visuals_frame(hand)
			if visuals_frame ~= nil and visuals_frame.gcd_bar ~= nil then
				visuals_frame.gcd_bar:Hide()
			end
			-- v2.2.2: retire any Forever object-driven GCD swipe on the same hand. The
			-- per-tick gate also clears gcd_cooldown_obj; this makes the hide immediate.
			if visuals_frame ~= nil and visuals_frame.gcd_cooldown ~= nil then
				visuals_frame.gcd_cooldown:Hide()
				visuals_frame.gcd_cooldown_obj = nil
			end
		end
	end
end

---@param _ string?
---@param phys_length number?
---@param spell_length number?
function ST:GCD_DURATIONS_UPDATED(_, phys_length, spell_length)
	self.gcd.spell_length = spell_length
	self.gcd.phys_length = phys_length
	self:set_gcd_times_before_swing_seconds()
	if self.interfaces_are_initialised then
		self:on_gcd_length_change()
	end
end

function ST:get_spell_gcd_duration()
	-- Base spell-GCD length in seconds (the lib's reported spell length; 1.5 before
	-- it has reported). The next-action guide consumes this as the engine's G input.
	return self.gcd.spell_length or 1.5
end

---@param hand? string
---@return number?
function ST:get_gcd_time_before_swing_seconds(hand)
	-- Precomputed spell-GCD "time before swing" (the spell GCD plus the configured
	-- marker offset) - the next-action guide's reseal deadline basis. Only the first
	-- marker is precomputed and its value is hand-independent today; the hand
	-- argument keeps this accessor symmetric with the other bar accessors.
	if hand ~= nil then
		local key = "gcd1_spell_time_before_swing_" .. tostring(hand)
		if self.gcd[key] ~= nil then
			return self.gcd[key]
		end
	end
	return self.gcd.gcd1_spell_time_before_swing or self:get_spell_gcd_duration()
end

-----------------------------------------------------------
-- Latency tracking
-----------------------------------------------------------
---@param _ string?
---@param home number?
---@param world number?
function ST:LATENCY_CHANGED(_, home, world)
	self.latency.home_ms = home
	self.latency.world_ms = world
	-- The latency monitor has produced a real measurement. `llm_ready` gates nothing;
	-- /st diag reports it so a dead monitor is visible instead of assumed working.
	if type(world) == "number" then
		self.llm_ready = true
	end
	self:set_adjusted_latencies()
	if self.interfaces_are_initialised then
		self:set_gcd_times_before_swing_seconds()
		self:on_latency_update()
	end
end

-----------------------------------------------------------
-- Swing Timer Lib
-----------------------------------------------------------
-- Swing-wire receipt counters (TBC hunter ranged bar, 2026-10-21): the silent
-- failure was callbacks arriving but misaligned, so the fix ships its own
-- reader. /st diag prints the per-hand START/UPDATE/STOP counts plus the last
-- cycle event - a quiet engine (or a misaligned wire) is one command away
-- instead of invisible.
---@param hand string
---@param kind string
function ST:note_swing_wire(hand, kind)
	local counts = self.swing_wire_counts
	if type(counts) ~= "table" then
		counts = {}
		self.swing_wire_counts = counts
	end
	local h = counts[hand]
	if type(h) ~= "table" then
		h = { start = 0, update = 0, stop = 0 }
		counts[hand] = h
	end
	if kind == "START" then
		h.start = h.start + 1
	elseif kind == "UPDATE" then
		h.update = h.update + 1
	elseif kind == "STOP" then
		h.stop = h.stop + 1
	end
	self.swing_wire_last = { hand = hand, kind = kind, t = api.get_time() }
end

---@param _ string?
---@param hand string
function ST:SWING_TIMER_CLIPPED(_, hand)
	if self[hand] then
		self[hand].is_paused = false
	end
end

---@param _ string?
---@param delta number
function ST:SWING_TIMER_DELTA(_, delta)
	-- Write-only state removed (F2): nothing reads last_swing_delta. The
	-- handler stays so the DELTA callback remains a known no-op.
end

---@param _ string?
---@param hand string
function ST:SWING_TIMER_PAUSED(_, hand)
	local bar = self[hand]
	if not bar then
		if not self.swing_unknown_hand_notice_shown then
			self.swing_unknown_hand_notice_shown = true
			self:Print("Swing timer received unknown hand '" .. tostring(hand) .. "'; ignoring.")
		end
		return
	end
	-- st.utils.print_msg(hand)
	bar.is_paused = true
end

---@param _ string?
---@param speed number
---@param expiration_time number
---@param hand string
---@param on_our_axis? boolean
function ST:SWING_TIMER_START(_, speed, expiration_time, hand, on_our_axis)
	self:note_swing_wire(hand, "START")
	-- Engine stamps live on the engine's own clock axis; convert once, at the top, so
	-- every branch below (including the slam-pause rewrite, which is already on our
	-- axis) stores our domain. See ENGINE_CLOCK_BIAS_LIMIT.
	if type(expiration_time) == "number" and not on_our_axis then
		expiration_time = expiration_time + (self.engine_clock_bias or 0)
	end
	-- Slam-pause conversion (G3, our side; reference PAUSE_SWING_SPELLS +
	-- AdjustSwingTimesAfterPause in SuperSwingTimer_State.lua:855-872): on Era/BCC
	-- the lib's pause tables are empty (LibClassicSwingTimerAPI.lua Era:953 /
	-- BCC:1064), so a landed Slam resets the cycle where in-game it extends it
	-- (Wrath pauses natively, lib:1203-1210 - never armed there). The warrior
	-- module arms warrior_slam_pause at Slam START, seconds before any SUCCEEDED,
	-- so this consume is order-proof against the lib/AceEvent SUCCEEDED dispatch
	-- order. The reset START becomes the pause-extended anchor (remaining at the
	-- pause resumes now) and falls through to the shared tail below; a stale arm
	-- (interrupt cleared it, the backstop passed, or a mid-cast re-anchor moved
	-- the bar) falls through untouched.
	if (hand == "mainhand" or hand == "offhand") and self.player_class == "WARRIOR"
		and not st.is_mainline and (st.family == "ERA" or st.family == "TBC") then
		local pause = self.warrior_slam_pause
		if type(pause) == "table" then
			local rem = pause[hand .. "_rem"]
			local bar0 = self[hand]
			local now0 = api.get_time()
			if type(rem) == "number" and rem > 0 and type(bar0) == "table"
				and bar0.ends_at == pause[hand .. "_end"] and type(now0) == "number"
				and now0 <= (pause.valid_until or 0) then
				expiration_time = now0 + rem
				pause[hand .. "_rem"] = nil
				pause[hand .. "_end"] = nil
				if pause.mainhand_rem == nil and pause.offhand_rem == nil then
					self.warrior_slam_pause = nil
				end
			else
				self.warrior_slam_pause = nil
			end
		end
	end
	-- Extra-attack suppression (reference State.lua:1308/1322: the pending count
	-- is consumed INSTEAD of restarting). The lib has no SPELL_EXTRA_ATTACKS
	-- handler, so without this every Sword Spec / Windfury / Thrash extra swing
	-- re-anchors the bar. Suppression needs the armed flag (set by the
	-- interrupted-cycle STOP below): a direct START with a stale pending count
	-- and no STOP is a fresh cycle from a landed swing, not an extra, so it
	-- restarts normally and clears the stale count instead of eating a real
	-- swing. Ranged never suppresses (extras are melee-only). The wire count
	-- above stays truthful.
	if hand == "mainhand" or hand == "offhand" then
		local armed = self.suppress_armed ~= nil and self.suppress_armed[hand] == true
		if armed then
			self.suppress_armed[hand] = nil
			if (self.extra_attack_pending or 0) > 0 then
				self.extra_attack_pending = self.extra_attack_pending - 1
			end
			self.suppress_next_stop = self.suppress_next_stop or {}
			self.suppress_next_stop[hand] = true
			return
		end
		if (self.extra_attack_pending or 0) > 0 then
			self.extra_attack_pending = 0
		end
		if self.suppress_next_stop ~= nil then
			self.suppress_next_stop[hand] = nil
		end
	end
	local bar = self[hand]
	if not bar then
		if not self.swing_unknown_hand_notice_shown then
			self.swing_unknown_hand_notice_shown = true
			self:Print("Swing timer received unknown hand '" .. tostring(hand) .. "'; ignoring.")
		end
		return
	end
	-- if not ST.interfaces_are_initialised then return end
	-- Completion flash on a superseded Forever cycle (bar-polish pass 2): the Forever
	-- engine fires START per landed PLAYER_SWING and supersedes the previous cycle's
	-- scheduled STOP (swing_source.lua counter bump), so during continuous combat the
	-- STOP the flash hangs off never fires and the previous swing's landing was
	-- invisible. A live previous cycle here (in flight, not full, no STOP completion
	-- already processed - its is_full_timer would still be armed - and not paused)
	-- was therefore superseded by the swing this START announces, so it flashes below
	-- once the new cycle is anchored. The Forever engine gate keeps the classic
	-- library out: its STOP already flashes per cycle end, and its reset STARTs
	-- (combat enter / equipment / cast) must never read as a landing. First swing
	-- after idle/stop has is_full set (or a still-armed is_full_timer from the STOP
	-- that already flashed), so it never flashes. Synthetic fallback STARTs arrive
	-- on_our_axis and keep their own STOP flash. trigger_swing_flash itself carries
	-- the enable_flash gate (bars.lua), so a disabled flash stays a no-op here.
	local superseded_live_cycle = self.swing_engine == "forever-source"
		and on_our_axis ~= true
		and type(bar.start) == "number"
		and type(bar.speed) == "number" and bar.speed > 0
		and type(bar.ends_at) == "number"
		and bar.is_full ~= true
		and bar.is_full_timer == nil
		and bar.is_paused ~= true
	if bar.is_full_timer then
		bar.is_full_timer:Cancel()
		-- Nil the spent handle (pass 2): a cancelled timer is no longer pending, and
		-- leaving it in place made every later cycle read as STOP-completed.
		bar.is_full_timer = nil
		bar.is_full = false
		self:on_bar_active(hand)
	elseif bar.is_full then
		bar.is_full = false
		self:on_bar_active(hand)
	end
	bar.is_full = false
	bar.is_paused = false
	bar.engine_dead = false
	local now = api.get_time()
	bar.start = now
	bar.speed = speed
	if type(expiration_time) == "number" and expiration_time > now then
		bar.ends_at = expiration_time
	else
		bar.ends_at = now + speed
	end
	self:set_bar_color(hand)
	if superseded_live_cycle and self.trigger_swing_flash then
		self:trigger_swing_flash(hand)
	end
	-- Forever engine: its SWING_TIMER_START is fired only from a real PLAYER_SWING
	-- (swing_source has no combat-enter/equipment/cast reset path), so it is a genuine
	-- activity receipt for the in-use hands. The classic library is excluded on
	-- purpose: it also starts cycles from resets (see "Hand activity" below).
	if self.swing_engine == "forever-source"
		and (hand == "offhand" or hand == "ranged") then
		if hand == "ranged" and on_our_axis ~= true then
			if type(now) == "number" then
				self.forever_ranged_swing_stamp = now
			end
			local live_ranged = self.ranged
			if type(live_ranged) == "table" and live_ranged.fallback_timer ~= nil then
				local superseded = live_ranged.fallback_timer
				live_ranged.fallback_timer = nil
				if type(superseded.Cancel) == "function" then
					pcall(function() superseded:Cancel() end)
				end
			end
		end
		self:note_hand_activity(hand, now, "forever")
		-- A-4 (2026-11-06): that same receipt is ground truth for the hand's weapon. A
		-- restricted stat read at init/equip can leave has_weapon=false, which refuses
		-- the lazy build and hides the bar for the session while the hand demonstrably
		-- swings; the engine cannot fire this START without a weapon.
		if self[hand].has_weapon ~= true then
			self[hand].has_weapon = true
			if type(self.ensure_bar) == "function" then
				self:ensure_bar(hand)
			end
		end
		-- A shot that lands while the bar is hidden must show at once: the 0.05 s range
		-- poll is not fast enough to be the only opener (R1/A-2, 2026-11-06).
		if self.interfaces_are_initialised then
			self:handle_bar_visibility(hand)
		end
	end
	-- Open the bar on START synchronously (2026-12-17), AFTER every activity
	-- receipt above: the offhand/ranged activity gate must see this swing's
	-- receipt (Forever noted at :2174-equivalent; classic offhand via the CLEU
	-- pre-pass) or it hides the bar the sync call meant to open and the swing
	-- falls back to the 50 ms poll. Classic reset STARTs stay excluded from
	-- receipts on purpose (see the Forever branch comment) - a reset START
	-- whose receipt has not landed simply keeps the pre-change poll opening.
	if self.interfaces_are_initialised then
		self:handle_bar_visibility(hand)
	end
	-- Next-action guide: count melee swings started while in combat (the guide's
	-- filler suggestion waits for more than two swings; paladins only have a
	-- mainhand, so one count per swing).
	if self.player_class == "PALADIN" and self.in_combat then
		self.guide_melee_count = (self.guide_melee_count or 0) + 1
	end
	-- Forever paladin swing stamp (2026-12-12 D1/D4): the classic CLEU
	-- note_swing_landed stamp (classes/paladin.lua) can never fire here - Forever
	-- has no combat log - so guide_last_auto_at (the HoW auto-window input) stayed
	-- nil and the window never armed. The Forever engine's START is a genuine
	-- swing receipt, so stamp it here (mainhand only, Forever engine only; the
	-- classic stamp keeps its landing-time semantics on classic clients). The
	-- twist sound latch clears on the same receipt so the per-swing cue can fire
	-- once per swing instead of once per session (attempt/score stay CLEU-only by
	-- design - UNIT_COMBAT cannot identify the sealing hit).
	if self.player_class == "PALADIN" and hand == "mainhand"
		and self.swing_engine == "forever-source" then
		local paladin = rawget(self, "PALADIN")
		if type(paladin) == "table" then
			if type(now) == "number" then
				paladin.guide_last_auto_at = now
			end
			paladin.twist_sound_played = false
		end
	end
	if self.recent_form_change then
		self:on_gcd_length_change()
		self.recent_form_change = false
	end
end

---@param _ string?
---@param hand string
function ST:SWING_TIMER_STOP(_, hand)
	self:note_swing_wire(hand, "STOP")
	-- Stop-pairing for a suppressed extra-attack cycle (see SWING_TIMER_START).
	-- The lib cancels the live timer when the extra swing lands, so the
	-- interrupted-cycle STOP arrives while the extra is still pending: it is
	-- ignored and arms the suppression the extra's START consumes. The tail arm
	-- covers the extra cycle's own STOP; a cancel-STOP for a FOLLOW-UP extra
	-- re-arms through the tail branch (pending permitting), so multi-extra
	-- chains stay suppressed. A normal START already cleared a stale tail.
	if hand == "mainhand" or hand == "offhand" then
		local tail = self.suppress_next_stop ~= nil
			and self.suppress_next_stop[hand] == true
		if tail then
			self.suppress_next_stop[hand] = nil
		end
		if (self.extra_attack_pending or 0) > 0 then
			self.suppress_armed = self.suppress_armed or {}
			self.suppress_armed[hand] = true
			return
		end
		if tail then
			return
		end
	end
	local bar = self[hand]
	if not bar then
		if not self.swing_unknown_hand_notice_shown then
			self.swing_unknown_hand_notice_shown = true
			self:Print("Swing timer received unknown hand '" .. tostring(hand) .. "'; ignoring.")
		end
		return
	end
	if self.trigger_swing_flash then
		self:trigger_swing_flash(hand)
	end
	local db_shared = self.db and self.db.profile
	-- AceDB '**' trap: rawget so a missing key (or a '**'-metatabulated profile
	-- root) does not materialise a defaults table on the profile root.
	local bar_full_delay = nil
	if type(db_shared) == "table" then
		bar_full_delay = rawget(db_shared, "bar_full_delay")
	end
	if bar_full_delay == nil then
		bar_full_delay = 0.5
	end
	bar.is_full_timer = C_Timer.NewTimer(bar_full_delay, function()
		-- self:set_bar_full_state(hand)
		-- st.utils.print_msg("C_Timer expired")
		local live = self[hand]
		if not live then
			return
		end
		live.is_full_timer = nil
		live.is_full = true
		self:on_bar_inactive(hand)
	end)
	if self.player_class == "DRUID" then
		self:on_attack_speed_change(hand)
	end
end

---@param _ string?
---@param speed number
---@param expiration_time number
---@param hand string
---@param on_our_axis? boolean
function ST:SWING_TIMER_UPDATE(_, speed, expiration_time, hand, on_our_axis)
	self:note_swing_wire(hand, "UPDATE")
	if type(expiration_time) == "number" and not on_our_axis then
		expiration_time = expiration_time + (self.engine_clock_bias or 0)
	end
	local bar = self[hand]
	if not bar then
		if not self.swing_unknown_hand_notice_shown then
			self.swing_unknown_hand_notice_shown = true
			self:Print("Swing timer received unknown hand '" .. tostring(hand) .. "'; ignoring.")
		end
		return
	end
	local t = api.get_time()
	if expiration_time < t then
		expiration_time = t
	end
	bar.is_paused = false
	bar.engine_dead = false
	bar.speed = speed
	bar.start = expiration_time - speed
	bar.ends_at = expiration_time
	-- st.utils.print_msg(string.format("%f : %f", t, expiration_time))
	if t >= expiration_time then
		bar.is_full = true
		self:on_bar_inactive(hand)
		if self.trigger_swing_flash then
			self:trigger_swing_flash(hand)
		end
	else
		bar.is_full = false
	end
	-- st.utils.print_msg('New speed = ' .. tostring(speed))
	self:on_attack_speed_change(hand)
	-- A-2 (2026-11-06): on the Forever engine an UPDATE is also a real cycle event (the
	-- engine only re-times a live PLAYER_SWING cycle), so it refreshes the receipt
	-- window and opens the bar in the same tick. The classic library's UPDATE is not a
	-- receipt (it also re-times reset cycles), so this stays engine-scoped.
	if self.swing_engine == "forever-source"
		and (hand == "offhand" or hand == "ranged") then
		if hand == "ranged" and on_our_axis ~= true then
			local live_ranged = self.ranged
			if type(live_ranged) == "table" and live_ranged.fallback_timer ~= nil then
				local superseded = live_ranged.fallback_timer
				live_ranged.fallback_timer = nil
				if type(superseded.Cancel) == "function" then
					pcall(function() superseded:Cancel() end)
				end
			end
		end
		self:note_hand_activity(hand, t, "forever")
		if self.interfaces_are_initialised then
			self:handle_bar_visibility(hand)
		end
	end
end

------------------------------------------------------------------------------------
-- Wow API event callbacks
--
-- AceEvent dispatches every handler as (event, ...). An argument a handler does not
-- use is named with a leading underscore (_event). F11: the old unused-argument
-- tautologies were runtime asserts doing a linter's job (the luacheck config
-- already ignores unused arguments, code 212) - the parameter name says it instead.
------------------------------------------------------------------------------------
---@param _event string
---@param is_cancelled? boolean
function ST:CURRENT_SPELL_CAST_CHANGED(_event, is_cancelled)
	-- Same init guard as the spellcast handlers: queue detection recolours the bar.
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_current_spell_cast_changed(is_cancelled)
end

---@param _event string
---@param _is_initial_login? boolean
---@param _is_reloading_ui? boolean
function ST:PLAYER_ENTERING_WORLD(_event, _is_initial_login, _is_reloading_ui)
	-- Loading-screen burst forgiveness (2026-12-17): sites quarantined by
	-- transient pre-world throws get a fresh chance at every world entry.
	if st.guard and type(st.guard.reset_quarantine) == "function" then
		st.guard.reset_quarantine(self)
	end
	-- No work of its own on classic: the init arc is driven by the library callbacks
	-- (init_libs), and the modules that need the world-enter signal (hud.lua,
	-- enemy_swing.lua, swing_source.lua) register it on their own frames.
	-- On WoW Forever / Camelot, apply user preference for Blizzard swing timer visibility.
	self:apply_blizzard_swing_timer_visibility()
	-- A-3/A-4 (2026-11-06): re-probe the equipped weapons at world entry. This is the
	-- client point where every unit/stat read is guaranteed readable, so a hand whose
	-- has_weapon was left at its pre-load value (or was never re-probed after a
	-- restricted read) gets a real answer. Unknown still keeps the previous value.
	self:check_weapons()
	-- B-1 (2026-11-06): the ranged distance bar is initialised from post_init, whose
	-- tail used to run unguarded. If that attempt failed (or the module was absent at
	-- that moment), retry exactly once here; weave.init is idempotent. v2.2.2: the call
	-- self-gates for hunters (left helper only), so this retry is a no-op for them.
	if not self.weave_range_world_retry_used then
		self.weave_range_world_retry_used = true
		self:init_weave_range()
	end
	-- 2026-11-18: the stance/aspect icon shares that once-per-session retry shape. If
	-- its creation failed (or the module was absent) at post_init, world entry is the
	-- reliable point to try once more; a second entry never re-runs it.
	if not self.stance_icon_world_retry_used then
		self.stance_icon_world_retry_used = true
		self:init_stance_icon()
	end
	if not self.utility_hud_world_retry_used then
		self.utility_hud_world_retry_used = true
		self:init_utility_hud()
	end
	if not self.class_tools_hud_world_retry_used then
		self.class_tools_hud_world_retry_used = true
		self:init_class_tools_hud()
	end
	-- What's New login popup (2.2.8): schedule once per session when an unseen
	-- release is waiting (whats_new.lua owns the gate + combat deferral; the
	-- dashboard owns the frame). Guarded like every login-path call so a popup
	-- fault can never throw into world entry.
	if st.whats_new and type(st.whats_new.schedule_login) == "function"
		and st.dashboard and type(st.dashboard.show_whats_new) == "function" then
		local deps = whats_new_popup_deps(self)
		if st.guard and type(st.guard.run) == "function" then
			st.guard.run(self, "whats_new:login", st.whats_new.schedule_login, self, deps)
		else
			pcall(st.whats_new.schedule_login, self, deps)
		end
	end
end

---@param _event string
---@param slot? number
---@param _has_current? boolean
function ST:PLAYER_EQUIPMENT_CHANGED(_event, slot, _has_current)
	-- Registered in OnInitialize; on_attack_speed_change reaches the visuals frames
	-- (deadzone width), which do not exist inside the init window.
	if not self.interfaces_are_initialised then
		return
	end
	if slot == 16 or slot == 17 or slot == 18 then
		self:check_weapons()
		self:ensure_swing_range_checks()
		for hand in self:iter_hands() do
			-- HU-22 equip build point: a newly equipped (and enabled) hand
			-- builds its frames and tick now; the attack-speed recolour below
			-- is built-guarded, so still-unbuilt hands stay silent.
			self:bring_up_hand(hand)
			self:on_attack_speed_change(hand)
		end
	end
end

function ST:PLAYER_LOGOUT()
	-- F1 (deep audit 2026-10-19): the chained error handler is a session-wide chain
	-- on the client's error handler. It is installed in init_libs and must be removed
	-- here, or the next session chains onto this session's handler (and this
	-- session's ring keeps collecting into a module that is no longer loaded).
	if st.diag and type(st.diag.uninstall_error_handler) == "function" then
		st.diag.uninstall_error_handler()
	end
	-- H2 (deep audit 2026-10-20): the practice progression session's completion
	-- bonus, its daily streak, its run, its time active and its bounded history
	-- row were written by ONE caller - the practice session's stop. A player who
	-- practised and then logged out (or reloaded) kept the per-attempt XP and lost
	-- everything else, with no error and no notice.
	--
	-- The flush runs here, before the client writes the SavedVariables (the client
	-- serialises them after PLAYER_LOGOUT is dispatched). AceDB's own logout
	-- handler is registered at library load - before this one - so it has already
	-- stripped the defaults when this handler writes the fresh blob into
	-- profile.practice, and the write still lands inside sv.profiles[key].
	--
	-- The flush does NOT tear the frames down: a logout is not a session end, and
	-- the teardown is a separate risk. It only ends the progression session and
	-- persists it.
	local pui = st.practice_ui
	if type(pui) == "table" and type(pui.flush_progress_session) == "function" then
		-- M1 (re-audit 2026-10-20): the flush used to run under a bare pcall and
		-- the error was thrown away - the very data class H2 was filed for (the
		-- completion bonus, the daily streak, the run, the time active and the
		-- history row) went silent again, with no counter and no notice. The house
		-- contract counts the failure, reports the FIRST one once (never a chat
		-- flood) and shows the count in /st diag's bar_hook_errors line.
		--
		-- M1 (progression audit 2026-10-20): the flush reports the WRITE, not the
		-- close. A false result means the session closed but NOTHING was saved -
		-- the saved blob belongs to a NEWER build and is protected. The boundary
		-- sees that here and the player is told, once per session, that this
		-- session's XP is not being saved (the notice is the hook lane's, and it
		-- is already printed when the refusal was first detected).
		local flushed, wrote = st.guard.run(self, "practice:logout", pui.flush_progress_session, self)
		if flushed and wrote == false and type(pui.announce_not_persistable) == "function" then
			pui.announce_not_persistable(self)
		end
	end
end

--=========================================================================================
-- The live pull clock (BS-8 item 2 / P-17)
--=========================================================================================
-- The prepull rule needs a pull countdown (nextaction.lua's PREPULL_SEAL_LEAD_SECONDS
-- and out.prepull_ready read inputs.time_to_pull_seconds). The practice session has
-- its own synthetic clock (the drill's countdown); the LIVE guide needs a real one.
--
-- The shipped clients carry NO pull-timer API: the FrameXML of classic_era (1.15.9),
-- classic_anniversary (2.5.6), classic_titan (3.80.2) and origin/forever (1.60.1)
-- has no pull timer, no GetPullTime and no SetPullTimer (checked 2026-10-19 against
-- the client sources). So the live clock is the addon's own, and it publishes a
-- TIMESTAMP - the same shape the practice clock uses (ctx.pull_at /
-- ctx.pull_in_seconds) and the same shape the guide engine reads.
--
--   ST.pull_at              the absolute pull timestamp (api.get_time() domain);
--                            nil = unknown (never a guess).
--   ST:set_pull_at(at)      arm the clock at an absolute timestamp; nil disarms.
--   ST:set_pull_in(seconds) arm the clock `seconds` from now.
--   ST:pull_in_seconds(now) the countdown in seconds; nil when unknown.
--
-- The read is ONE timestamp (the stored pull moment against the injected clock) -
-- there is no per-frame scan and no client call in the reader.
--
-- The live source: the pull moment the client reports.
--   * the fight's own pull: PLAYER_REGEN_DISABLED stamps the clock (the pull
--     happened) and PLAYER_REGEN_ENABLED clears it (the NEXT pull is unknown).
--   * the pre-pull: while the player is out of combat and their own target
--     starts a cast, the pull is projected to that cast's END - the real "the
--     boss is casting, pull now" cue. The cast's start and end come from the
--     client (api.UnitCastingSpell), so no number is invented here.
--
-- The projection is deliberately narrow, because a wrong prepull prompt is worse
-- than no prepull prompt: it is taken from the player's TARGET (a pull is the
-- boss's opening cast, not the player's own), only while the player is OUT of
-- combat, and only when the player is in a GROUP inside an INSTANCE (a pull is a
-- group event, so an open-world mob casting can never arm the clock).

-- Arm the pull clock at an absolute timestamp (api.get_time() domain). nil
-- disarms it. A non-number is ignored: the clock is never a guess.
---@param at number?
function ST:set_pull_at(at)
	if at == nil then
		self.pull_at = nil
		return nil
	end
	if type(at) ~= "number" or at ~= at then
		return self.pull_at
	end
	self.pull_at = at
	return self.pull_at
end

-- Arm the pull clock `seconds` from now (the clock domain is the api.get_time()
-- domain; a clock that does not answer leaves the clock unknown).
---@param seconds number?
function ST:set_pull_in(seconds)
	if type(seconds) ~= "number" or seconds ~= seconds then
		return self.pull_at
	end
	local get_time = api and api.get_time
	local now = (type(get_time) == "function") and get_time() or nil
	if type(now) ~= "number" then
		return self.pull_at
	end
	return self:set_pull_at(now + seconds)
end

-- The seconds until the pull (negative after it), or nil when the pull is
-- unknown. One timestamp, no client call: the reader is the countdown against
-- the stored pull moment.
---@param now? number
function ST:pull_in_seconds(now)
	if type(self.pull_at) ~= "number" then
		return nil
	end
	local get_time = api and api.get_time
	local clock = now
	if type(clock) ~= "number" then
		clock = (type(get_time) == "function") and get_time() or nil
	end
	if type(clock) ~= "number" or clock ~= clock then
		return nil
	end
	return self.pull_at - clock
end

-- Can the live client offer a pull moment at all? A pull is a group event inside
-- an instance, so the clock only ever arms there. Every probe is nil-safe: a
-- client that does not answer leaves the clock unknown.
function ST:pull_clock_source_available()
	if self.in_combat then
		return false
	end
	if type(IsInGroup) == "function" and not IsInGroup() then
		return false
	end
	if type(IsInInstance) == "function" and not IsInInstance() then
		return false
	end
	return true
end

-- The pre-pull projection: the player's target starts a cast out of combat, so
-- the pull is that cast's end. The cast's own times come from the client.
---@param unit_id string?
function ST:update_pull_clock(unit_id)
	if unit_id ~= "target" then
		return self.pull_at
	end
	if not self:pull_clock_source_available() then
		return self.pull_at
	end
	if type(api) ~= "table" or type(api.UnitCastingSpell) ~= "function" then
		return self.pull_at
	end
	local ok, _, _, _, end_seconds = pcall(api.UnitCastingSpell, "target")
	if not ok or type(end_seconds) ~= "number" or end_seconds ~= end_seconds then
		return self.pull_at
	end
	return self:set_pull_at(end_seconds)
end

function ST:PLAYER_REGEN_ENABLED()
	self.in_combat = false
	self.fight_start_at = nil
	-- The pull is over and the next one is unknown: the clock is disarmed,
	-- so no reader can mistake the last fight's pull for an upcoming one.
	self:set_pull_at(nil)
	-- Reset combat-scoped class state (e.g. the paladin extra-attack counter):
	-- orphaned procs must not suppress the next fight's first twists.
	local class = self[self.player_class]
	if class and class.on_combat_exit then
		class.on_combat_exit(self)
	end
	-- What's New: flush a login popup that was combat-deferred (queued by
	-- whats_new.try_show during the PLAYER_ENTERING_WORLD timer window).
	if self._whats_new_pending and st.whats_new and type(st.whats_new.flush_pending) == "function" then
		local deps = whats_new_popup_deps(self)
		if st.guard and type(st.guard.run) == "function" then
			st.guard.run(self, "whats_new:login", st.whats_new.flush_pending, self, deps)
		else
			pcall(st.whats_new.flush_pending, self, deps)
		end
	end
end

function ST:PLAYER_REGEN_DISABLED()
	self.in_combat = true
	-- Fight clock: stamp combat-enter in the api.get_time() domain (nil-safe:
	-- a clock that does not answer leaves the stamp unknown). Re-stamps on
	-- every enter, like the hunter shot-log reset below.
	local get_time = api and api.get_time
	local now = (type(get_time) == "function") and get_time() or nil
	if type(now) == "number" then
		self.fight_start_at = now
		-- The live pull clock: the fight's own pull happened, so the clock
		-- reads zero (the prepull window is behind us, never ahead of the
		-- pull). A clock that did not answer leaves the pull unknown.
		self:set_pull_at(now)
	end
	-- Design mode is cosmetic only (no protected calls anywhere in its teardown): drop
	-- its chrome when a fight starts. Routed through this already-registered handler so
	-- no new event is needed.
	if st.designmode and st.designmode.on_combat_start then
		st.designmode.on_combat_start()
	end
	-- Fight-scoped hunter shot log (H2, competitor_gaps): a fight starts with an empty
	-- log so the post-fight report covers this fight only; between fights the log keeps
	-- rolling the last-N shots. Hunter-only: no other class fills the log (the sampler
	-- runs on the hunter ranged tick), so no other class resets it. Guarded like the
	-- on_combat_exit dispatch below (a missing module never errors).
	if self.player_class == "HUNTER" and self.HUNTER
		and self.HUNTER.reset_shot_log then
		self.HUNTER.reset_shot_log(self)
	end
end

function ST:PLAYER_ENTER_COMBAT()
	self.is_melee_attacking = true
end

function ST:PLAYER_LEAVE_COMBAT()
	self.is_melee_attacking = false
end

function ST:PLAYER_STARTED_MOVING()
	-- Hunter ranged cast-window safety input: whether the player is moving right now
	-- (one component of hunter_window.is_stopped_position_safe).
	self.is_moving = true
end

function ST:PLAYER_STOPPED_MOVING()
	self.is_moving = false
	self.last_stopped_moving_at = api.get_time()
end

function ST:PLAYER_TARGET_SET_ATTACKING()
	-- Required to set the offhand timer delay when startattack or when
	-- target is changed (both fire this event).
	--
	-- F2 (deep audit 2026-10-19): this handler used to be a silent no-op in
	-- production - has_oh was never set true, so the body always returned at the
	-- guard and the registered event did nothing. The guards below now describe the
	-- real state: the player has an offhand weapon (derived in check_weapons), the
	-- class has an offhand bar at all (a paladin or a druid has an offhand weapon
	-- but no offhand bar, and the recolour below would touch frames that do not
	-- exist), and there is a live offhand cycle to re-sync (before the first swing -
	-- and on the inert stand-in - the cycle fields are nil).
	if not self.interfaces_are_initialised then return end
	if not self.has_oh then return end
	if not self:has_hand("offhand") then return end
	local speed = self.offhand.speed
	local old_start = self.offhand.start
	if type(speed) ~= "number" or type(old_start) ~= "number" then return end
	if speed <= 0 then return end
	-- The aligned clock (compat's api.get_time): the same domain the swing engine's
	-- GetTime() stamps live in, so the comparison below is apples to apples.
	local get_time = api and api.get_time
	local t = (type(get_time) == "function") and get_time() or nil
	if type(t) ~= "number" then return end
	if old_start + speed < t then
		-- The offhand cycle is overdue: re-sync it to a fresh, full swing. Both ends
		-- move together - the bar divides the elapsed time by (ends_at - start), so
		-- moving one end alone could leave a negative span and a negative bar width.
		self:set_bar_color('offhand')
		self.offhand.start = t - speed
		self.offhand.ends_at = t
	end
end

---@param _event string
---@param unit_id string?
---@param _is_full_update? boolean
---@param _updated_auras? table
function ST:UNIT_AURA(_event, unit_id, _is_full_update, _updated_auras)
	if unit_id ~= "player" or (not self.interfaces_are_initialised) then
		return
	end
	self:class_on_aura_change()
end

---@param _event string
---@param unit_id string?
---@param powerType string?
function ST:UNIT_POWER_FREQUENT(_event, unit_id, powerType)
	-- Used to track if a warrior or druid has enough rage to cast
	-- any currently queued on-next-cast ability
	if unit_id ~= "player" or (not self.interfaces_are_initialised) then
		return
	end
	if powerType == "RAGE" then
		-- Same guarded dispatch as the other class hooks: an inactive class
		-- module (only the selected class is activated) simply has no hook.
		local class = self[self.player_class]
		if type(class) == "table" and class.on_rage_update then
			class.on_rage_update(self)
		end
	end
end

-- Utility-cast swing resets, our side (G4; reference RESET_SWING_SPELLS in
-- SuperSwingTimer_Constants.lua:693-722, consumed in State.lua:1455-1466: a landed
-- utility cast restarts mh + oh + ranged). The lib's explicit reset_swing_spells
-- cover Repentance but none of the Hammer of Justice (853/5588/5589/10308) or Holy
-- Wrath (2812/10318/27139) ranks on any classic table, and its generic
-- (casting and not preventSwingReset) arm never fires for them either: instants fire
-- no UNIT_SPELLCAST_START before their SUCCEEDED (the shaman twist commit notes the
-- same shape), so unit.casting is false when they land. Where the lib already resets
-- (Repentance, Ghost Wolf, Feign Death...), this re-anchor lands on the same tick in
-- the same clock domain and converges to the identical anchor. Classic line only
-- (HU-31): Retail/Forever stay on their own APIs.
--
-- This table is the MELEE-reset list and only holds utility casts. Shoot (3018), Throw
-- (2764) and Shoot Wand (5019) used to sit here too; they are RANGED SHOTS, and a shot
-- restarting the melee hands is exactly the ranged->melee coupling the operator reports
-- (2026-10-28). The library already starts the ranged cycle from those ids on every
-- classic branch (ranged_swing), so they are handled by the shot path (activity receipt
-- + melee-reset guard) and never by this list.
local SWING_RESET_SPELL_IDS = {
	[16589] = true,                                             -- Noggenfogger Elixir
	[2645] = true,                                              -- Ghost Wolf
	[51533] = true,                                             -- Feral Spirit
	[5384] = true,                                              -- Feign Death
	[20066] = true,                                             -- Repentance
	[853] = true,
	[5588] = true,
	[5589] = true,
	[10308] = true,                                             -- Hammer of Justice
	[2812] = true,
	[10318] = true,
	[27139] = true,                                             -- Holy Wrath
}
-- Literal English fallbacks for name-carrying payloads (Anniversary R1) and for a
-- cold spell cache: the localized cache below wins whenever the client answers.
local SWING_RESET_SPELL_NAMES = {
	["Hammer of Justice"] = true,
	["Holy Wrath"] = true,
}
local swing_reset_names

---@param token table|string|number|boolean|nil
---@return boolean
local function is_swing_reset_token(token)
	if token == nil then
		return false
	end
	local id = tonumber(token)
	if id ~= nil and SWING_RESET_SPELL_IDS[id] == true then
		return true
	end
	if type(token) ~= "string" then
		return false
	end
	if SWING_RESET_SPELL_NAMES[token] == true then
		return true
	end
	if swing_reset_names == nil then
		swing_reset_names = {}
		for spell_id in pairs(SWING_RESET_SPELL_IDS) do
			local ok, name = pcall(api.GetSpellInfo, spell_id)
			if ok and type(name) == "string" then
				swing_reset_names[name] = true
			end
		end
	end
	return swing_reset_names[token] == true
end

-- Ranged-shot casts: the client's own shot spells, the same ids the vendored library's
-- ranged_swing tables key on every classic branch (Era 1030-1033, BCC 1143-1146,
-- Wrath 1419-1422, Cata 1525-1528). A shot is a RANGED action: it may start/refresh the
-- ranged cycle, and it must never restart a melee hand (operator report 2026-10-28:
-- "mh is activating when ranged goes off"). This one table feeds the activity receipt
-- (a shot marks the ranged hand in use) and the engine's melee-reset guard below.
local RANGED_SHOT_SPELL_IDS = {
	[75] = true,                                                 -- Auto Shot
	[3018] = true,                                               -- Shoot
	[2764] = true,                                               -- Throw
	[5019] = true,                                               -- Shoot Wand
}
local ranged_shot_names

---@param token table|string|number|boolean|nil
---@return boolean
local function is_ranged_shot_token(token)
	if token == nil then
		return false
	end
	local id = tonumber(token)
	if id ~= nil and RANGED_SHOT_SPELL_IDS[id] == true then
		return true
	end
	if type(token) ~= "string" then
		return false
	end
	if ranged_shot_names == nil then
		ranged_shot_names = {}
		for spell_id in pairs(RANGED_SHOT_SPELL_IDS) do
			local ok, name = pcall(api.GetSpellInfo, spell_id)
			if ok and type(name) == "string" then
				ranged_shot_names[name] = true
			end
		end
	end
	return ranged_shot_names[token] == true
end

-- The engine's player unit table, cached after the first successful lookup. The
-- vendored library exposes the two fields the melee-reset guard needs (`casting` and
-- `preventSwingReset`) on it; getUnit is the library's own accessor, so this is a
-- documented read of the engine we own, not a patch of the vendored file. Nil-safe
-- before ADDON_LOADED: a nil answer retries on the next call.
function ST:swing_player_unit()
	local cached = self.swing_unit_cache
	if type(cached) == "table" then
		return cached
	end
	if STL == nil or type(STL) ~= "table" or type(STL.getUnit) ~= "function" then
		return nil
	end
	local ok, unit = pcall(STL.getUnit, STL, "player")
	if not ok or type(unit) ~= "table" then
		return nil
	end
	self.swing_unit_cache = unit
	return unit
end

-- Arm the engine's own reset-suppression field for one ranged-shot cast:
-- `preventSwingReset` is exactly what the library's cast-completion branch tests
-- (LibClassicSwingTimerAPI.lua:596), and the library recomputes it at every cast start
-- (:683), so an arm covers only the cast it was made on. Wrath/Cata residual: those
-- branches also list the shot ids in reset_swing_spells (:1159-1163/:1438-1441), and
-- that OR's first clause wins, so the arm is inert there - documented, lib untouched.
---@param spell_id number|string|nil
---@param cast_name string?
function ST:arm_ranged_shot_reset_guard(spell_id, cast_name)
	if self.swing_engine ~= "vendored-lib" then
		return false
	end
	if not is_ranged_shot_token(spell_id) and not is_ranged_shot_token(cast_name) then
		return false
	end
	local unit = self:swing_player_unit()
	if type(unit) ~= "table" then
		return false
	end
	unit.preventSwingReset = true
	self.ranged_shot_guard_count = (self.ranged_shot_guard_count or 0) + 1
	return true
end

-- Tick arm (the 0.05 s poll): the library's own UNIT_SPELLCAST_START handler runs on
-- its own frame and recomputes preventSwingReset there, so an event arm alone can be
-- overwritten depending on frame dispatch order. Re-arming while the engine reports a
-- live cast of ours covers the whole cast window; idle cost is one element read of the
-- engine's table per poll.
function ST:arm_ranged_shot_reset_guard_tick()
	if self.swing_engine ~= "vendored-lib" then
		return false
	end
	local unit = self:swing_player_unit()
	if unit == nil then
		return false
	end
	if type(unit) ~= "table" or unit.casting ~= true then
		return false
	end
	return self:arm_ranged_shot_reset_guard(unit.lastCastSpellId, unit.lastCastName)
end

-- Restarts one hand's cycle now (the in-game reset semantic): same anchor writes
-- as the SWING_TIMER_START tail (full-timer cancel, active mark, colour), without
-- the engine wire count or the swing-start-only extras (guide count, form gate).
---@param self table
---@param hand string
---@param now number
local function restart_swing_for_reset(self, hand, now)
	local bar = self[hand]
	if type(bar) ~= "table" then
		return
	end
	local speed
	if hand == "ranged" then
		speed = api.UnitRangedDamage("player")
	else
		local mh_speed, oh_speed = api.UnitAttackSpeed("player")
		if hand == "offhand" then
			speed = oh_speed
		else
			speed = mh_speed
		end
	end
	if type(speed) ~= "number" or (api and api.is_secret and api.is_secret(speed)) then
		return
	end
	if speed <= 0 then
		return
	end
	if bar.is_full_timer ~= nil then
		if type(bar.is_full_timer.Cancel) == "function" then
			pcall(function() bar.is_full_timer:Cancel() end)
		end
		bar.is_full_timer = nil
		self:on_bar_active(hand)
	elseif bar.is_full then
		self:on_bar_active(hand)
	end
	bar.is_full = false
	bar.is_paused = false
	bar.engine_dead = false
	bar.start = now
	bar.speed = speed
	bar.ends_at = now + speed
	self:set_bar_color(hand)
end

---@param self table
---@param spell_id number|string|nil
---@param cast_guid string?
local function maybe_reset_swing_on_utility_cast(self, spell_id, cast_guid)
	if self.swing_engine ~= "vendored-lib" then
		return
	end
	if st.is_mainline then
		return
	end
	if not is_swing_reset_token(spell_id) and not is_swing_reset_token(cast_guid) then
		return
	end
	local get_time = api and api.get_time
	local now = (type(get_time) == "function") and get_time() or nil
	if type(now) ~= "number" then
		return
	end
	restart_swing_for_reset(self, "mainhand", now)
	restart_swing_for_reset(self, "offhand", now)
	if self:has_hand("ranged") then
		restart_swing_for_reset(self, "ranged", now)
	end
end

---@param _event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_FAILED_QUIET(_event, unit_id, cast_guid, spell_id)
	if unit_id ~= "player" or (not self.interfaces_are_initialised) then
		return
	end
	-- Trigger any class-specific behaviour (module-presence guarded like the
	-- other class hooks: only the selected class module is populated).
	local class = self[self.player_class]
	if type(class) == "table" and class.on_spellcast_failed_quiet then
		class.on_spellcast_failed_quiet(self, unit_id, cast_guid, spell_id)
	end
end

---@param _event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_SUCCEEDED(_event, unit_id, cast_guid, spell_id)
	-- Class hooks recolour the bar, which needs the visuals frame. Casting within the
	-- init window (up to the 5s deadline) used to index a nil anchor_frame here.
	if unit_id ~= "player" or (not self.interfaces_are_initialised) then
		return
	end
	-- Trigger any class-specific behaviour (module-presence guarded like the
	-- other class hooks: only the selected class module is populated).
	local class = self[self.player_class]
	if type(class) == "table" and class.on_spellcast_succeeded then
		class.on_spellcast_succeeded(self, unit_id, cast_guid, spell_id)
	end
	-- A completed shot is the ranged hand's activity receipt: the hand is in use from
	-- the shot onward (its bar must not appear from combat state, and must not vanish
	-- between two shots). The same token set arms the melee-reset guard at cast start.
	-- A-2 (2026-11-06): open the bar in this same event - a shot that lands while the
	-- bar is hidden must not wait for the next 0.05 s poll (and must still show if that
	-- poll's range leg is disabled).
	if is_ranged_shot_token(spell_id) or is_ranged_shot_token(cast_guid) then
		self:note_hand_activity("ranged", nil, "shot")
		self:handle_bar_visibility("ranged")
	end
	-- Utility-cast swing resets (G4, our side): HoJ/Holy Wrath-style instants the
	-- lib never resets (no explicit entry, no casting flag). Converges with the
	-- lib where it already resets (same tick, same clock domain).
	maybe_reset_swing_on_utility_cast(self, spell_id, cast_guid)
	-- TBC ranged fallback: our own SUCCEEDED(75) driver when the vendored
	-- lib's isBCC gate misses (see maybe_drive_ranged_fallback below).
	self:maybe_drive_ranged_fallback(spell_id)
end

-- Auto Shot's spell id on the classic line - the same id the vendored lib's
-- ranged_swing tables key (Era lib:955, BCC lib:1066). Event payloads carry
-- numeric ids on every family, so the TBC name-vs-id rule (which governs
-- GetSpellInfo query forms, compat.lua) does not apply here.
local AUTO_SHOT_SPELL_ID = 75
local FOREVER_SWING_DEDUPE_SECONDS = 0.25
local FOREVER_STOP_GRACE_SECONDS = 0.1

---@secret-guard v accessible
---@param v table|string|number|boolean|nil
---@return boolean
local function is_readable_positive_number(v)
	if type(v) ~= "number" then
		return false
	end
	if api and type(api.is_secret) == "function" and api.is_secret(v) then
		return false
	end
	---@type function?
	local can_access = rawget(_G, "canaccessvalue")
	if type(can_access) == "function" and not can_access(v) then
		return false
	end
	return v == v and v ~= math.huge and v > 0
end

---@param spell_id number|string|nil
function ST:maybe_drive_ranged_fallback(spell_id)
	-- TBC ranged fallback driver (2026-10-22): when the vendored lib's isBCC
	-- gate misses at runtime (project 5 without the binary-provided
	-- expansion-level half), every BCC spell table stays empty and the lib's
	-- own SUCCEEDED(75) arm never fires, while melee (CLEU-driven) survives.
	-- There is no other TBC ranged driver to fall back on: the lib's
	-- CAST_START (lib:456) and FAILED_QUIET (lib:772) ranged arms are both
	-- isClassic-only, so on TBC ranged lives on SUCCEEDED(75)+autorepeat
	-- alone - which is exactly the shape this fallback implements.
	-- Our own SUCCEEDED(75)+START_AUTOREPEAT path then carries the ranged
	-- cycle instead. It never double-drives a live engine: a shot is skipped
	-- whenever the engine's own ranged side reported within the last full
	-- cycle (the dispatcher stamps every engine ranged START/UPDATE).
	local is_auto_shot = (spell_id == AUTO_SHOT_SPELL_ID)
		or (spell_id == "Auto Shot")
		or (api.GetSpellInfo and spell_id == api.GetSpellInfo(AUTO_SHOT_SPELL_ID))
	if not is_auto_shot then
		return
	end
	if self.swing_engine == "forever-source" and st.family == "FOREVER" then
		-- Forever Auto Shot fallback: if PLAYER_SWING did not fire for a real
		-- Auto Shot (e.g. while concurrently casting Aimed Shot / Sniper Shot),
		-- drive the ranged bar from UNIT_SPELLCAST_SUCCEEDED(75) using the same
		-- on_our_axis=true dispatch, deduped against real PLAYER_SWING receipts.
		local ranged = self.ranged
		if type(ranged) ~= "table" or not self:has_hand("ranged") then
			return
		end
		if api.IsMounted() then
			return
		end
		local get_time = api and api.get_time
		local now = (type(get_time) == "function") and get_time() or nil
		if type(now) ~= "number" then
			return
		end
		local stamp = self.forever_ranged_swing_stamp
		if type(stamp) == "number" and now >= stamp
			and (now - stamp) < FOREVER_SWING_DEDUPE_SECONDS then
			return
		end
		local speed
		-- api.UnitAttackSpeed owns the secret contract (it degrades a restricted
		-- return to nil); the wrapper already pcalls the client read.
		if type(api.UnitAttackSpeed) == "function" then
			local _, _, ranged_speed = api.UnitAttackSpeed("player")
			if is_readable_positive_number(ranged_speed) then
				speed = ranged_speed
			end
		end
		if not speed and api.UnitRangedDamage then
			local ok, dmg_speed = pcall(api.UnitRangedDamage, "player")
			if ok and is_readable_positive_number(dmg_speed) then
				speed = dmg_speed
			end
		end
		if not speed and is_readable_positive_number(ranged.speed) then
			speed = ranged.speed
		end
		if not speed and is_readable_positive_number(ranged.synced_duration) then
			speed = ranged.synced_duration
		end
		if not speed then
			return
		end
		if ranged.has_weapon ~= true then
			ranged.has_weapon = true
			if type(self.ensure_bar) == "function" then
				self:ensure_bar("ranged")
			end
		end
		if ranged.fallback_timer ~= nil then
			local pending = ranged.fallback_timer
			ranged.fallback_timer = nil
			if type(pending.Cancel) == "function" then
				pcall(function() pending:Cancel() end)
			end
		end
		self.callback_event_handler("SWING_TIMER_START", speed, now + speed, "ranged", true)
		if self.interfaces_are_initialised then
			self:handle_bar_visibility("ranged")
		end
		ranged.fallback_timer = C_Timer.NewTimer(speed + FOREVER_STOP_GRACE_SECONDS, function()
			ranged.fallback_timer = nil
			self.callback_event_handler("SWING_TIMER_STOP", "ranged")
		end)
		return
	end
	if self.swing_engine ~= "vendored-lib" then
		return
	end
	if st.is_mainline then
		return
	end
	local ranged = self.ranged
	if type(ranged) ~= "table" or not self:has_hand("ranged") then
		return
	end
	-- Auto-repeat must be on: the cached hunter reading, else the live client
	-- probe (mounted hunters never auto-repeat; the probe path checks that).
	local repeating = ranged.auto_repeat_active == true
	if not repeating then
		if api.IsMounted() then
			return
		end
		repeating = api.IsAutoRepeatSpell(AUTO_SHOT_SPELL_ID)
		if not repeating then
			return
		end
	end
	-- Engine liveness: skip when the engine's ranged side spoke recently. A
	-- nil stamp (no engine ranged event yet this session) drives once; the
	-- engine's own START lands on the same shot and converges (same speed
	-- source, same tick), after which its stamps suppress every later shot.
	local get_time = api and api.get_time
	local now = (type(get_time) == "function") and get_time() or nil
	if type(now) ~= "number" then
		return
	end
	local speed = api.UnitRangedDamage("player")
	-- The wrapper is the ONE secret boundary for this read (like every other
	-- api.UnitRangedDamage call site in this file): a restricted speed comes back
	-- from compat as nil, so no extra guard is needed here.
	if type(speed) ~= "number" or (speed or 0) <= 0 then
		speed = ranged.synced_duration
	end
	if type(speed) ~= "number" or (speed or 0) <= 0 then
		return
	end
	local stamp = self.ranged_engine_stamp
	if type(stamp) == "number" and now - stamp < speed * 2 then
		return
	end
	-- Drive through the real dispatcher, speed-first (no unit-id lead, so no
	-- strip and no liveness stamp - this payload must never read as the
	-- engine's own): the same START state the engine path writes, already in
	-- the client clock domain. A pending fallback stop is superseded first.
	if ranged.fallback_timer ~= nil then
		local pending = ranged.fallback_timer
		ranged.fallback_timer = nil
		if type(pending.Cancel) == "function" then
			pcall(function() pending:Cancel() end)
		end
	end
	-- `true` = already on our clock axis: the handler must not add the engine bias.
	self.callback_event_handler("SWING_TIMER_START", speed, now + speed, "ranged", true)
	-- The engine would STOP the cycle at its end; without it the bar would
	-- sit full instead of marking full through the shared STOP path. The
	-- engine's next START/UPDATE cancels this (see the dispatcher), as does
	-- the next fallback shot above.
	ranged.fallback_timer = C_Timer.NewTimer(speed, function()
		ranged.fallback_timer = nil
		self.callback_event_handler("SWING_TIMER_STOP", "ranged")
	end)
end

-- Player spellcast lifecycle events: one thin handler per event, each forwarded to
-- the class module's on_spellcast_event hook when it has one. cast_guid/spell_id
-- can be nil on some clients (e.g. UNIT_SPELLCAST_STOP may omit the spell id) and
-- are passed through as received. The early return matches the two sibling handlers
-- above (H6): ST:class_on_spellcast_event (below) has no callee-side init guard,
-- and a cast inside the ~5 s init window can reach visuals that do not exist yet.
---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_START(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	-- The live pull clock: a target that starts casting out of combat is
	-- the pre-pull (the pull is the cast's end). Cheap: one cast read per
	-- cast start, and it arms the clock only when the source allows it.
	self:update_pull_clock(unit_id)
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
	-- Ranged-shot cast: arm the engine's melee-reset guard for the completion (the
	-- library restarts mainhand + offhand on any completed cast while its own
	-- `casting` flag is up, and a shot is such a cast). Operator report 2026-10-28:
	-- "mh is activating when ranged goes off". The 0.05 s poll re-arms it as well, so
	-- frame dispatch order cannot decide the outcome.
	if unit_id == "player" then
		self:arm_ranged_shot_reset_guard(spell_id, cast_guid)
	end
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_DELAYED(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_STOP(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_INTERRUPTED(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_FAILED(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_CHANNEL_START(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:UNIT_SPELLCAST_CHANNEL_STOP(event, unit_id, cast_guid, spell_id)
	if not self.interfaces_are_initialised then
		return
	end
	self:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
end

---@param event string
---@param unit_id string?
function ST:UNIT_TARGET(event, unit_id)
	if event ~= "UNIT_TARGET" then
		return
	end
	if unit_id ~= "player" then
		return
	end
	if UnitExists("target") then self.has_target = true else self.has_target = false end
	if UnitCanAttack("player", "target") == true then
		self.has_attackable_target = true
	else
		self.has_attackable_target = false
	end
	if st.aura_icons and type(st.aura_icons.on_target_changed) == "function" then
		pcall(st.aura_icons.on_target_changed)
	end
end

function ST:UPDATE_SHAPESHIFT_FORM()
	-- At present, only druids care about shapeshifting, so the code
	-- to handle their forms goes here.
	if self.player_class ~= "DRUID" then
		return
	end
	local i = api.GetShapeshiftForm()

	-- If form hasn't changed, do nothing.
	if i == self.form_index then
		return
	end
	self.form_index = i
	self:determine_form_visibility_flag()
	if i == 1 or i == 3 then
		self.is_cat_or_bear = true
	else
		self.is_cat_or_bear = false
	end

	-- Set a flag to ensure a recalculation of bar elements at the next swing
	-- in case of any snapshotting
	self.recent_form_change = true
	if self.interfaces_are_initialised then
		-- A form change resets the melee cycle (reference State.lua:1356-1362:
		-- SPELL_AURA_APPLIED on a druid form id resets the mh timer). The engine
		-- reports the next swing on its own; until then the bar shows the full
		-- face instead of the dead cycle. on_bar_inactive is built-guarded, so an
		-- unbuilt hand stays silent.
		local mh = self.mainhand
		if type(mh) == "table" then
			mh.is_full = true
			self:on_bar_inactive("mainhand")
		end
		self:on_attack_speed_change("mainhand")
		self:set_bar_color("mainhand")
	end
	if self.interfaces_are_initialised then
		self:handle_bar_visibility("mainhand")
	end
end

function ST:SPELL_UPDATE_COOLDOWN()
	-- Auto Shot cooldown refresh for the hunter ranged sync. State-only in phase 1:
	-- the hook updates self.ranged and never touches a frame.
	local class = self[self.player_class]
	if class and class.on_cooldown_update then
		class.on_cooldown_update(self)
	end
end

function ST:START_AUTOREPEAT_SPELL()
	-- Auto Shot auto-repeat started (hunter): refresh the cached auto-repeat state
	-- and seed a deduped ranged cycle anchor. State-only in phase 1.
	local class = self[self.player_class]
	if class and class.on_autorrepeat_event then
		class.on_autorrepeat_event(self, true)
	end
	-- A-2/A-4 (2026-11-06): arming Auto Shot is ranged activity right now - make the
	-- bar reflect the refreshed cache in this event instead of waiting for the poll.
	if self.player_class == "HUNTER" and self.interfaces_are_initialised then
		self:handle_bar_visibility("ranged")
	end
end

function ST:STOP_AUTOREPEAT_SPELL()
	-- Auto Shot auto-repeat stopped (hunter): refresh the cached auto-repeat state.
	local class = self[self.player_class]
	if class and class.on_autorrepeat_event then
		class.on_autorrepeat_event(self, false)
	end
	if self.player_class == "HUNTER" and self.interfaces_are_initialised then
		self:handle_bar_visibility("ranged")
	end
end

function ST:determine_form_visibility_flag()
	-- function called on form or settings change to
	-- set the form visibility flag
	local i = api.GetShapeshiftForm()
	local db = self:get_class_table()
	self.should_show_bar_this_form = false
	-- No class row means no per-form preferences: leave the flag false (the bar
	-- stays hidden, exactly like every form whose toggle is off). Reached on a
	-- form-change event and from post_init; absence is legitimate (unsupported
	-- class / pre-AceDB caller), never a guess at a default form.
	if type(db) ~= "table" then
		return
	end
	if i == 0 and db.form_vis_normal then
		self.should_show_bar_this_form = true
	elseif i == 1 and db.form_vis_bear then
		self.should_show_bar_this_form = true
	elseif i == 4 and db.form_vis_travel then
		self.should_show_bar_this_form = true
	elseif i == 3 and db.form_vis_cat then
		self.should_show_bar_this_form = true
	elseif i == 5 and db.form_vis_moonkin and self.has_moonkin then
		self.should_show_bar_this_form = true
	elseif i == 5 and db.form_vis_tree and self.has_tree_of_life then
		self.should_show_bar_this_form = true
	elseif i == 5 and (not self.has_moonkin and not self.has_tree_of_life) and db.form_vis_flight then
		self.should_show_bar_this_form = true
	elseif i == 6 and db.form_vis_flight then
		self.should_show_bar_this_form = true
	end
end

------------------------------------------------------------------------------------
-- Talent information.
------------------------------------------------------------------------------------
---@param event string
---@param group number?
function ST:ACTIVE_TALENT_GROUP_CHANGED(event, group)
	self.last_talent_event = event
	self.current_talent_group = group
	if self.player_class == "DRUID" then
		self:get_druid_talent_info()
		self:determine_form_visibility_flag()
	elseif self.player_class == "WARRIOR" then
		self:get_warrior_talent_info()
	end
	local class = self[self.player_class]
	-- Class modules may cache client-specific data that a respec invalidates (the
	-- shaman weave catalogue caches rank cast times resolved at post_init).
	if class and class.on_talents_changed then
		class.on_talents_changed(self)
	end
end

---@param event string
function ST:CHARACTER_POINTS_CHANGED(event)
	self.last_talent_event = event
	if self.player_class == "DRUID" then
		self:get_druid_talent_info()
		self:determine_form_visibility_flag()
	elseif self.player_class == "WARRIOR" then
		self:get_warrior_talent_info()
	end
	local class = self[self.player_class]
	-- Class modules may cache client-specific data that a respec invalidates (the
	-- shaman weave catalogue caches rank cast times resolved at post_init).
	if class and class.on_talents_changed then
		class.on_talents_changed(self)
	end
end

---@param event string
function ST:SPELLS_CHANGED(event)
	if not self.interfaces_are_initialised then
		return
	end
	self.last_talent_event = event
	local class = self[self.player_class]
	if type(class) == "table" and class.on_talents_changed then
		class.on_talents_changed(self)
	end
end

function ST:get_talent_information()
	self:get_druid_talent_info()
	self:get_warrior_talent_info()
end

-- Talent-tree positions are only verified on the Wrath of the Lich King client.
-- Every other family lays its talent trees out differently (or replaced the tree
-- system entirely), so these checks stay off there until per-family positions are
-- verified; the flags then simply stay false.
local talent_positions = {
	WRATH = {
		moonkin = { 1, 11 },
		tree_of_life = { 3, 19 },
		devastate = { 3, 20 },
		imp_def_stance = { 3, 16 },
		bladestorm = { 1, 27 },
	},
}

---@param ids table
local function any_spell_known(ids)
	if not (api and type(api.is_spell_known) == "function") then
		return false
	end
	for i = 1, #ids do
		if api.is_spell_known(ids[i]) == true then
			return true
		end
	end
	return false
end

function ST:get_druid_talent_info()
	-- function to get the druid talent info and determine
	-- if the player has moonkin or tree
	local positions = talent_positions[st.family]
	if not positions then
		self.has_moonkin = any_spell_known({ 24858 })
		self.has_tree_of_life = any_spell_known({ 33891 })
		return
	end
	self.has_moonkin = select(5, api.GetTalentInfo(positions.moonkin[1], positions.moonkin[2])) == 1
	self.has_tree_of_life = select(5, api.GetTalentInfo(positions.tree_of_life[1], positions.tree_of_life[2])) == 1
end

function ST:get_warrior_talent_info()
	-- Functions to get talents for specs that the user may want to hide
	-- the swing timer in.
	local positions = talent_positions[st.family]
	if not positions then
		self.has_devastate = any_spell_known({ 20243 })
		self.has_imp_def_stance = any_spell_known({ 23922, 23923, 23924, 23925 })
		self.has_bladestorm = any_spell_known({ 12294, 21551, 21552, 21553 })
		return
	end
	self.has_devastate = select(5, api.GetTalentInfo(positions.devastate[1], positions.devastate[2])) == 1
	self.has_imp_def_stance = select(5, api.GetTalentInfo(positions.imp_def_stance[1], positions.imp_def_stance[2])) ~= 0
	self.has_bladestorm = select(5, api.GetTalentInfo(positions.bladestorm[1], positions.bladestorm[2])) == 1
end

------------------------------------------------------------------------------------
-- Latency and GCD markers
------------------------------------------------------------------------------------
function ST:set_adjusted_latencies()
	-- Set the calibrated latencies
	local db = self:get_profile_table()
	-- rawget: these keys live on a '**'-metatabulated profile root, so a plain
	-- read of an absent key materialises a junk class row. Fall back to the
	-- shipped defaults when nothing usable is stored.
	---@type number?
	local scale = (type(db) == "table") and rawget(db, "latency_scale_factor") or nil
	if type(scale) ~= "number" then scale = 1.0 end
	---@cast scale number
	---@type number?
	local linear = (type(db) == "table") and rawget(db, "latency_linear_offset") or nil
	if type(linear) ~= "number" then linear = 0.0 end
	---@cast linear number
	local home = (self.latency.home_ms * scale) + linear
	self.latency.calibrated_home_ms = home
	local world = (self.latency.world_ms * scale) + linear
	self.latency.calibrated_world_ms = world
end

function ST:get_gcd_marker_time_offset_seconds()
	-- Gets the time offset in seconds according to the settings.
	local db = self:get_profile_table()
	local offset = 0
	-- rawget: gcd_marker_offset_mode / latency_linear_offset sit on a
	-- '**'-metatabulated profile root.
	---@type string?
	local mode = (type(db) == "table") and rawget(db, "gcd_marker_offset_mode") or nil
	---@type number?
	local linear = (type(db) == "table") and rawget(db, "latency_linear_offset") or nil
	if type(linear) ~= "number" then linear = 0.0 end
	---@cast linear number
	if mode == "Dynamic" then
		offset = self.latency.world_ms
	elseif mode == "Calibrated" then
		offset = self.latency.calibrated_world_ms
	elseif mode == "Fixed" then
		offset = linear
	end
	---@cast offset number
	offset = offset / 1000
	return offset
end

function ST:set_gcd_times_before_swing_seconds()
	-- Set all of the calculated times before our next swing. The bases fall back to
	-- the documented 1.5 s pre-report default (the same one get_spell_gcd_duration
	-- applies): init_libs can complete without LibGlobalCooldown ever reporting (a
	-- broken library, or the init deadline), and nil arithmetic here used to crash
	-- post_init after interfaces_are_initialised was already set.
	local base_phys = self.gcd.phys_length or 1.5
	local base_spell = self.gcd.spell_length or 1.5
	local offset = self:get_gcd_marker_time_offset_seconds()
	self.gcd.gcd1_phys_time_before_swing = base_phys + offset
	self.gcd.gcd1_spell_time_before_swing = base_spell + offset
end

------------------------------------------------------------------------------------
-- Range finding
------------------------------------------------------------------------------------
-- Exact-yard range state (R1, 2026-10-21). Source: compat's api.UnitDistance, one
-- call per poll. On WoW Forever the wrapper falls back to UnitPosition coordinates when
-- UnitDistanceSquared reports checkedDistance=false (the group-only enemy case), so the
-- target now answers exact yards instead of unknown. nil means the client cannot answer
-- (unknown), and unknown is never turned into a guess or a 0. LibRangeCheck is NOT
-- consulted for range state: its interaction ladder called CheckInteractDistance, a
-- PROTECTED function on TBC Anniversary (see the vendored header block), and its modern
-- spell ladder is deliberately disabled. UnitDistanceSquared is addon-callable:
-- Blizzard's own CompactUnitFrame.lua:1069 (classic_anniversary) calls it from insecure
-- unit-frame Lua and trusts the reading only when checkedDistance is true; compat
-- normalises exactly that. Blizzard calls CheckInteractDistance only from secure popup
-- code (UnitPopupSharedUtils.lua:194, classic_anniversary); the addon block is the
-- 2026-10-21 in-client ADDON_ACTION_BLOCKED log, not a documented API restriction.
--
-- RF_MELEE_RANGE = 5: the vendored library's retired interaction ladder treated 5 yd
-- as the melee band (HarmItems[5], item 8149 "Voodoo Charm"). The library's own
-- `local MeleeRange = 2` is its SPELL-range floor - a different quantity - so it is
-- not this constant's source.
-- RF_RANGED_RANGE = 30 / hunter 35: carried over unchanged from the pre-change
-- implementation (classic 30 yd spell range; the hunter dead zone starts at 5 yd and
-- their shots reach 35 yd).
local RF_MELEE_RANGE = 5
local RF_RANGED_RANGE = 30
local RF_HUNTER_RANGED_RANGE = 35
-- DB2 default for the Forever Sniper Shot edge (SpellRange 582, 8-45); the
-- learned edge from hunter_ui.range_bounds overrides it when readable.
local RF_HUNTER_SNIPER_RANGE = 45

-- The learned hunter band edges (hunter_ui.range_bounds, the one zone
-- source), or nil when that reader is absent/throwing: callers then read
-- the DB2 defaults above. pcall'd: a bounds throw is a fallback, never a
-- broken range poll.
local function hunter_learned_edges()
	local ui = st.hunter_ui
	if type(ui) == "table" and type(ui.range_bounds) == "function" then
		local ok, edges = pcall(ui.range_bounds)
		if ok and type(edges) == "table" then
			return edges
		end
	end
	return nil
end

---@return number
function ST:ranged_range_yards()
	if self.player_class == "HUNTER" then
		local edges = hunter_learned_edges()
		if edges ~= nil and type(edges.auto_max) == "number" then
			return edges.auto_max
		end
		return RF_HUNTER_RANGED_RANGE
	end
	return RF_RANGED_RANGE
end

-- The Sniper Shot far edge for a hunter, or nil where Sniper Shot does not
-- exist (every family but Forever, DB2 RangeIndex 582): classic hunters
-- keep the exact old Auto-edge behaviour, no sniper band is invented.
---@return number?
function ST:sniper_range_yards()
	if self.player_class ~= "HUNTER" or st.family ~= "FOREVER" then
		return nil
	end
	local edges = hunter_learned_edges()
	if edges ~= nil and type(edges.sniper_max) == "number" then
		return edges.sniper_max
	end
	return RF_HUNTER_SNIPER_RANGE
end

function ST:disable_range_checking()
	-- Runtime dead-man for the poll loop only (three consecutive poll failures). It
	-- deliberately does NOT set lrc_unavailable: that field means "LibRangeCheck missed
	-- the init deadline" and is what /st diag reports as lrc=fallback - range state does
	-- not depend on the library, so a poll failure must not rewrite that line.
	self.rf_disabled = true
	if not self.range_disabled_notice_shown then
		self.range_disabled_notice_shown = true
		self:Print("Range checking is unavailable on this client; the range display is disabled.")
	end
end

function ST:update_range_state()
	-- One exact-yards probe per poll when a target may exist (no-target polls skip
	-- the probe entirely - see the existence gate at the probe). nil is "unknown": both flags false (never nil,
	-- never true; other consumers read them as plain booleans) and both text fields
	-- cleared, so the bars render a blank range. The unknown itself is carried by
	-- target_distance == nil, NOT by the false flags: get_in_range is the sole
	-- out-of-range authority and is tri-state — a native nil means no check could
	-- be made, and this fallback poll is definitive only when a finite exact
	-- distance was published for an attackable target. Do not reintroduce a
	-- flags-imply-dim inference here; unknown/no-target must never dim.
	-- No-target skip: with no target the distance probe can only answer nil, yet
	-- on WoW Forever each call cascades into up to five client reads at 20 Hz.
	-- Existence comes from has_target (maintained by UNIT_TARGET) or, when that
	-- event state says none, one cheap pcall'd UnitExists - secret-checked BEFORE
	-- any comparison, since comparing a secret boolean raises. A miss heals here:
	-- an actually-present target still probes. The nil-state writes below are
	-- unchanged, so no-target polls publish exactly what they published before.
	local yards = nil
	local target_may_exist = self.has_target == true
	if not target_may_exist then
		local exists_ok, exists = pcall(UnitExists, "target")
		if exists_ok and type(exists) == "boolean"
			and not (api and api.is_secret(exists)) and exists == true then
			target_may_exist = true
		end
	end
	if target_may_exist then
		yards = api.UnitDistance("target")
	end
	self.target_distance = yards
	if yards == nil then
		self.in_melee_range = false
		self.in_ranged_range = false
		self.in_sniper_range = false
		self.target_min_range = nil
		self.target_max_range = nil
		return
	end
	local in_melee = yards <= RF_MELEE_RANGE
	self.in_melee_range = in_melee
	local ranged_edge = self:ranged_range_yards()
	self.in_ranged_range = (yards <= ranged_edge) and not in_melee
	-- The Sniper band flag (Forever hunters): past the Auto edge but inside
	-- the learned Sniper edge. Drives the ranged dim edge below; false
	-- everywhere else, so unknown/classic behaviour is unchanged.
	local sniper_edge = self:sniper_range_yards()
	self.in_sniper_range = sniper_edge ~= nil and yards > ranged_edge
		and yards <= sniper_edge
	-- Text fields stay integers around the exact reading: floor/ceil never claim a
	-- tighter band than the probe supports.
	self.target_min_range = math.floor(yards)
	self.target_max_range = math.ceil(yards)
end

function ST:ensure_swing_range_checks()
	if api and type(api.enable_swing_range_check) == "function" then
		api.enable_swing_range_check("mainhand", true)
		if self:has_hand("offhand") then
			api.enable_swing_range_check("offhand", true)
		end
		if self:has_hand("ranged") then
			api.enable_swing_range_check("ranged", true)
		end
	end
end

-- Swing-type enum -> hand key, the same mapping compat.lua uses for
-- IsTargetWithinSwingRange / EnableRangeCheck (Forever SwingTimerDocumentation
-- enum 0/1/2 = mainhand/offhand/ranged).
local SWING_TYPE_HANDS = { [0] = "mainhand", [1] = "offhand", [2] = "ranged" }

---@param swing_type number?
---@param in_range? boolean
---@param checks_range? boolean
function ST:note_swing_range_payload(swing_type, in_range, checks_range)
	-- Consume the client's own answer instead of discarding it and re-querying.
	-- Every operand is secret-checked BEFORE any comparison or table indexing
	-- (secret comparisons and secret table keys raise on WoW Forever): a secret
	-- payload stores nothing, and get_in_range falls back to the native query.
	if type(swing_type) ~= "number" or (api and api.is_secret(swing_type)) then
		return
	end
	local hand = SWING_TYPE_HANDS[swing_type]
	if hand == nil then
		return
	end
	if type(self.swing_range_cache) ~= "table" then
		self.swing_range_cache = {}
	end
	if type(checks_range) == "boolean" and not (api and api.is_secret(checks_range))
		and checks_range == false then
		-- The client stopped checking this swing type: any cached answer is void.
		self.swing_range_cache[hand] = nil
		return
	end
	if type(in_range) ~= "boolean" or (api and api.is_secret(in_range)) then
		return
	end
	if not (api and type(api.get_time) == "function") then
		return
	end
	local now_ok, now = pcall(api.get_time)
	if now_ok and type(now) == "number" then
		self.swing_range_cache[hand] = { in_range = in_range, at = now }
	end
end

function ST:refresh_range_dependent_ui()
	-- Guarded like the poll's visibility pass: a frame-side throw here is counted
	-- on the heartbeat counters and must not escape into event dispatch (or skip
	-- the hunter helper below).
	local ok_vis, err_vis = pcall(self.set_bar_visibilities, self)
	if not ok_vis then
		self.rf_heartbeat_errors = (self.rf_heartbeat_errors or 0) + 1
		self.rf_heartbeat_last_error = tostring(err_vis)
	end
	if self.player_class == "HUNTER" and st.hunter_ui
		and type(st.hunter_ui.update_range_helper) == "function" then
		local db = self:get_class_table()
		if type(db) == "table" then
			st.guard.run(self, "hunter_ui:range_helper", st.hunter_ui.update_range_helper, self, db)
		end
	end
	-- Arm the client's spell range edges for the hunter's probed spells (Forever only;
	-- compat returns false elsewhere). Idempotent, so re-arming on every range-affecting
	-- event is cheap and keeps the armed set live after a target swap.
	if self.player_class == "HUNTER" and st.hunter_ui
		and type(st.hunter_ui.arm_spell_range_checks) == "function" then
		st.guard.run(self, "hunter_ui:spell_range_arm", st.hunter_ui.arm_spell_range_checks)
	end
end

---@param event string
---@param swing_type number?
---@param in_range? boolean
---@param checks_range? boolean
function ST:PLAYER_SWING_RANGE_UPDATE(event, swing_type, in_range, checks_range)
	if not self.interfaces_are_initialised then
		return
	end
	self:note_swing_range_payload(swing_type, in_range, checks_range)
	self:refresh_range_dependent_ui()
end

-- Spell range edges (C_Spell.EnableSpellRangeCheck). Payload per
-- SpellDocumentation.lua: spellIdentifier, isInRange, checksRange. Same discipline as
-- note_swing_range_payload: every operand is secret-checked BEFORE any comparison or
-- table key (secret comparisons and secret keys raise on Forever), a secret payload
-- stores nothing and the consumer falls back to its own poll. The spell id is the cache
-- key, so it must be a clean plain number/string; the answer is stored only as a plain
-- boolean with a timestamp, and checksRange == false voids the entry.
---@param spell_identifier number|string?
---@param in_range? boolean
---@param checks_range? boolean
function ST:note_spell_range_payload(spell_identifier, in_range, checks_range)
	local is_secret = api and api.is_secret
	if type(spell_identifier) ~= "number" and type(spell_identifier) ~= "string" then
		return
	end
	---@cast spell_identifier number|string
	if is_secret and is_secret(spell_identifier) then
		return
	end
	if type(self.spell_range_cache) ~= "table" then
		self.spell_range_cache = {}
	end
	if type(checks_range) == "boolean" and not (is_secret and is_secret(checks_range))
		and checks_range == false then
		self.spell_range_cache[spell_identifier] = nil
		return
	end
	if type(in_range) ~= "boolean" or (is_secret and is_secret(in_range)) then
		return
	end
	if not (api and type(api.get_time) == "function") then
		return
	end
	local now_ok, now = pcall(api.get_time)
	if now_ok and type(now) == "number" then
		self.spell_range_cache[spell_identifier] = { in_range = in_range, at = now }
	end
end

---@param event string
---@param spell_identifier number|string?
---@param in_range? boolean
---@param checks_range? boolean
function ST:SPELL_RANGE_CHECK_UPDATE(event, spell_identifier, in_range, checks_range)
	if not self.interfaces_are_initialised then
		return
	end
	self:note_spell_range_payload(spell_identifier, in_range, checks_range)
	self:refresh_range_dependent_ui()
end

function ST:PLAYER_TARGET_CHANGED()
	if not self.interfaces_are_initialised then
		return
	end
	-- A new target voids every cached native answer about the old one, and its
	-- exact yards must not wait for the next 50 ms poll: refresh range state now,
	-- in the same guarded shape as the poll (a throw counts on the heartbeat
	-- counters and never escapes the handler).
	self.swing_range_cache = {}
	local ok, err = pcall(self.update_range_state, self)
	if not ok then
		self.rf_heartbeat_errors = (self.rf_heartbeat_errors or 0) + 1
		self.rf_heartbeat_last_error = tostring(err)
		return
	end
	self.target_change_refreshes = (self.target_change_refreshes or 0) + 1
	self:refresh_range_dependent_ui()
end

function ST:init_range_finders()
	self.rangefinder_interval = 0.05
	self.target_distance = nil
	self.in_melee_range = false
	self.in_ranged_range = false
	self.in_sniper_range = false
	self.target_min_range = nil
	self.target_max_range = nil
	self.swing_range_cache = {}
	-- SPELL_RANGE_CHECK_UPDATE answers, keyed by spell id (see note_spell_range_payload).
	self.spell_range_cache = {}
	self:ensure_swing_range_checks()
	self:rf_update()
end

-- Range-poll resilience (M1). A transient throw retries a bounded number of times with
-- exponential backoff before the session-disable. A nil reading is NOT a failure: it is
-- the honest "unknown" answer and the loop keeps polling. Only the failure terminal
-- sets rf_disabled; its counters stay in /st diag's runtime line.
--
-- R1/A-2 (2026-11-06): the poll is the addon's HEARTBEAT - its C_Timer.After re-arm is
-- the only thing that runs the visibility/alpha pass, i.e. the only thing that shows or
-- hides any bar. Two invariants, both pinned in tests/main_init_state.lua §10:
--   1. the re-arm runs on EVERY path (success, backoff retry, session-disable, and a
--      throw anywhere in the range or visibility work);
--   2. the visibility/alpha pass runs even while range checking is disabled - a client
--      whose distance probe cannot answer must still show/hide bars from combat/target
--      state, otherwise a shot that lands during the disable is never painted again.
-- The pass runs in its own guarded units so one frame-side throw cannot stop the
-- heartbeat; its counters ride the /st diag runtime line (rf_heartbeat_errors).
local RF_MAX_POLL_FAILURES = 3
local RF_MAX_RETRY_DELAY = 0.4

function ST:run_bar_visibility_pass()
	local ok_vis, err_vis = pcall(self.set_bar_visibilities, self)
	local ok_oor, err_oor = pcall(self.handle_oor, self)
	if not ok_vis or not ok_oor then
		self.rf_heartbeat_errors = (self.rf_heartbeat_errors or 0) + 1
		self.rf_heartbeat_last_error = tostring(not ok_vis and err_vis or err_oor)
		return false
	end
	return true
end

function ST:rf_update()
	if not self.rf_tick_fn then
		self.rf_tick_fn = function() self:rf_update() end
	end
	local delay = self.rangefinder_interval
	-- The ranged-shot guard is engine state, not range state: keep it armed on every
	-- heartbeat (a dead range probe must not silently retire the shot->melee guard) and
	-- isolate it from the re-arm below.
	local ok_arm, err_arm = pcall(self.arm_ranged_shot_reset_guard_tick, self)
	if not ok_arm then
		self.rf_heartbeat_errors = (self.rf_heartbeat_errors or 0) + 1
		self.rf_heartbeat_last_error = tostring(err_arm)
	end
	-- A transient range-probe failure keeps the previous paint for its short backoff
	-- window (no frame touches); every other path runs the visibility pass below.
	local transient_retry = false
	if not self.rf_disabled then
		-- api.UnitDistance already pcalls the client call; this outer pcall also covers
		-- the state writes, so a future edit here cannot kill the polling loop silently.
		local ok, err = pcall(self.update_range_state, self)
		if ok then
			self.rf_failure_count = 0
			self.rf_retry_delay = nil
		else
			self.rf_failure_count = (self.rf_failure_count or 0) + 1
			self.rf_last_error = tostring(err)
			if self.rf_failure_count >= RF_MAX_POLL_FAILURES then
				self.rf_disabled_after_failures = true
				self:disable_range_checking()
			else
				local backoff = self.rangefinder_interval * (2 ^ (self.rf_failure_count - 1))
				if backoff > RF_MAX_RETRY_DELAY then
					backoff = RF_MAX_RETRY_DELAY
				end
				self.rf_retry_delay = backoff
				delay = backoff
				transient_retry = true
			end
		end
	end
	if not transient_retry then
		self:run_bar_visibility_pass()
	end
	-- UNCONDITIONAL re-arm: the last statement of every path, so no throw or disable
	-- above can ever end the heartbeat.
	C_Timer.After(delay, self.rf_tick_fn)
end

------------------------------------------------------------------------------------
-- Bar out-of-range behaviour
------------------------------------------------------------------------------------
-- Alpha stability (operator ruling 2026-12-12: the dimming "looks like a bug"):
-- the frame alpha changes only on a DEFINITIVE out-of-range answer that has
-- HELD for OOR_DIM_DWELL_SECONDS. The visibility pass polls every 0.05 s
-- (init_range_finders), so 0.5 s is ten consecutive definitive passes: a
-- boundary flutter that alternates in/out resets the dwell on every
-- not-definitive pass and never reaches the alpha, while a genuine exit dims
-- once after the dwell and coming back in range (or losing the definitive
-- answer) restores full alpha on the very next pass. Unknown/no-target
-- answers (get_in_range == nil) never dim and never hold a partial dwell.
local OOR_DIM_DWELL_SECONDS = 0.5

function ST:handle_oor()
	for hand in self:iter_hands() do
		if self:bar_is_enabled(hand) then
			self:handle_oor_hand(hand)
		end
	end
end

---@param hand string
function ST:handle_oor_hand(hand)
	local db = self:get_hand_table(hand)
	if type(db) ~= "table" then
		return
	end
	local frame = self:get_bar_frame(hand)
	if frame == nil then
		return
	end
	local state = self[hand]
	local target_alpha = 1.0
	-- Strict `== false`: only a definitive out-of-range answer may dim. true
	-- (in range) and nil (unknown / no target) both keep the dwell cleared.
	if db.dim_oor and self:get_in_range(hand) == false then
		if type(state) == "table" then
			local now = api and api.get_time and api.get_time()
			if type(now) == "number" and now == now then
				-- A backwards clock restarts the dwell rather than
				-- completing it instantly; an unreadable clock can prove
				-- nothing, so it never starts one.
				if type(state._oor_since) ~= "number" or now < state._oor_since then
					state._oor_since = now
				end
				if now - state._oor_since >= OOR_DIM_DWELL_SECONDS then
					local dim_alpha = db.dim_alpha
					if type(dim_alpha) ~= "number" or dim_alpha ~= dim_alpha then
						dim_alpha = 0.6
					end
					if dim_alpha < 0 then dim_alpha = 0 end
					if dim_alpha > 1 then dim_alpha = 1 end
					target_alpha = dim_alpha
				end
			end
		end
	else
		if type(state) == "table" then
			state._oor_since = nil
		end
	end
	if type(state) ~= "table" or state._last_alpha ~= target_alpha then
		if type(state) == "table" then
			state._last_alpha = target_alpha
		end
		frame:SetAlpha(target_alpha)
	end
end

function ST:apply_blizzard_swing_timer_visibility()
	-- Family-only gate (bench/audit228_retail_swing_2026-12-13.md §4): a bare
	-- C_SwingTimer presence must not arm Forever behaviour on a non-FOREVER
	-- family; st.family is compat-derived and genuine Forever is already there.
	if st.family ~= "FOREVER" then
		return
	end
	local db = self.db and self.db.profile
	if type(db) ~= "table" then
		return
	end
	if db.hide_blizzard_swing_timer then
		if api and type(api.SetCVar) == "function" then
			api.SetCVar("showSwingTimer", "0")
		end
		local frames = self.blizzard_swing_frames
		if not frames then
			frames = { "SwingTimerMainHandFrame", "SwingTimerOffHandFrame", "SwingTimerRangedFrame", "SwingTimerManagerFrame" }
			self.blizzard_swing_frames = frames
		end
		for i = 1, #frames do
			local f = rawget(_G, frames[i])
			if f and type(f.Hide) == "function" then
				pcall(f.Hide, f)
			end
		end
		self.blizzard_swing_timer_hidden = true
	elseif self.blizzard_swing_timer_hidden then
		if api and type(api.SetCVar) == "function" then
			api.SetCVar("showSwingTimer", "1")
		end
		local mgr = rawget(_G, "SwingTimerManagerFrame")
		if mgr and type(mgr.Show) == "function" then
			pcall(mgr.Show, mgr)
		end
		self.blizzard_swing_timer_hidden = false
	end
	-- Blizzard_SwingTimer's showSwingTimer CVar callback disables C_SwingTimer.EnableRangeCheck
	-- when showSwingTimer is "0"; re-assert range checks for SwedgeTimer's active hands.
	self:ensure_swing_range_checks()
end

------------------------------------------------------------------------------------
-- Bar visibility
------------------------------------------------------------------------------------
-- Hand activity (operator order 2026-10-28: "offhand should only show when offhand is
-- being used"; "ranged is showing for warrior, during mh swing"; "ranged and melee are
-- not the same thing why are they affecting each other?"). The offhand and ranged hands
-- are IN-USE hands: their bar exists only while that hand is actually swinging/shooting.
-- Combat state is not use - being in a fight must never surface a hand that has not
-- acted - so those two hands get this gate on top of their configured condition.
--
-- What counts as use is a RECEIPT, not the engine's START: the vendored library also
-- starts cycles from PLAYER_ENTER_COMBAT, PLAYER_EQUIPMENT_CHANGED, spell casts and (on
-- Wrath/Cata) from every melee swing, all with isReset=true and no swing behind them.
--   * offhand: a player-sourced SWING_DAMAGE/SWING_MISSED with isOffHand set (CLEU, the
--     classic line), or - on the Forever engine, which has no classic combat log - its
--     PLAYER_SWING START (that engine only fires on a real swing).
--   * ranged: a completed ranged shot (Auto Shot / Shoot / Throw / Shoot Wand - the ids
--     the library's own ranged_swing tables key), plus the client's Auto Shot auto-repeat
--     reading, which says ranged is armed between two cycle events.
-- A receipt stays valid for a small number of cycles (never less than a cycle), so
-- consecutive swings/shots cannot flicker the bar; after that the hand is idle and hides.
local HAND_ACTIVITY_CYCLES = 2
local HAND_ACTIVITY_MIN_SECONDS = 1.5
local HAND_ACTIVITY_MAX_SECONDS = 8
-- Ranged hands only (2026-11-06): one full cycle plus this margin is the FLOOR for the
-- ranged window. The old clamp could hand the ranged hand a 1.5 s window while its real
-- Auto Shot cycle was longer (no engine speed stamp yet), so two consecutive missed
-- receipts could expire the window and hide a live cycle.
local HAND_ACTIVITY_RANGED_MARGIN = 0.5

---@param hand string
function ST:hand_visibility_needs_activity(hand)
	-- The mainhand is the always-there melee bar and keeps its configured visibility.
	return hand == "offhand" or hand == "ranged"
end

---@param hand string
---@param now? number
---@param source? string
function ST:note_hand_activity(hand, now, source)
	-- One receipt for one hand: the bar is in use from this moment for its window.
	-- `source` is the caller's stable token for WHAT proved the activity ("cleu" - a
	-- player-sourced offhand combat-log swing; "forever" - the Forever engine's
	-- PLAYER_SWING START; "shot" - a completed ranged shot). It is kept on the hand
	-- state for the verbose /st diag receipt field; nil leaves the previous token.
	local state = self[hand]
	if type(state) ~= "table" then
		return false
	end
	if type(now) ~= "number" then
		now = api.get_time()
	end
	if type(now) ~= "number" then
		return false
	end
	state.has_activity = true
	state.last_activity_at = now
	if type(source) == "string" and source ~= "" then
		state.activity_source = source
	end
	return true
end

---@param hand string
function ST:hand_activity_window(hand)
	-- How long one receipt keeps a hand "in use": a small number of that hand's own
	-- cycles, clamped so a fast dagger cannot flicker and a slow weapon cannot linger.
	local state = self[hand]
	local speed = type(state) == "table" and state.speed or nil
	if hand == "ranged" then
		-- The engine's own cycle stamp is authoritative; before the first ranged START
		-- the hunter sync's cached duration is the only known cycle length (Auto Shot can
		-- be re-armed before any SWING_TIMER_START arrives). Never fall back to a guess.
		local synced = type(state) == "table" and state.synced_duration or nil
		if (type(speed) ~= "number" or speed <= 0)
			and type(synced) == "number" and synced > 0 then
			speed = synced
		end
	end
	local seconds = type(speed) == "number" and speed > 0
		and speed * HAND_ACTIVITY_CYCLES or nil
	if seconds == nil then
		seconds = HAND_ACTIVITY_MIN_SECONDS
	end
	if hand == "ranged" and type(speed) == "number" and speed > 0 then
		local full_cycle_floor = speed + HAND_ACTIVITY_RANGED_MARGIN
		if seconds < full_cycle_floor then
			seconds = full_cycle_floor
		end
	end
	if seconds < HAND_ACTIVITY_MIN_SECONDS then
		seconds = HAND_ACTIVITY_MIN_SECONDS
	elseif seconds > HAND_ACTIVITY_MAX_SECONDS then
		seconds = HAND_ACTIVITY_MAX_SECONDS
	end
	return seconds
end

---@param hand string
function ST:hand_is_in_use(hand)
	local state = self[hand]
	if type(state) ~= "table" then
		return false
	end
	-- Auto Shot armed: ranged is being used between two cycle events (hunter only -
	-- the cached reading is written by the class hook).
	if hand == "ranged" and state.auto_repeat_active == true then
		return true
	end
	if state.has_activity ~= true then
		return false
	end
	local now = api.get_time()
	local last = state.last_activity_at
	if type(now) ~= "number" or type(last) ~= "number" then
		return false
	end
	return (now - last) <= self:hand_activity_window(hand)
end

---@param hand string
function ST:bar_is_enabled(hand)
	local db = self:get_hand_table(hand)
	-- No hand row means the hand is not configured: it cannot be enabled, so it
	-- reads exactly like a disabled bar (the HU-22 rule every frame consumer uses).
	if type(db) ~= "table" then
		return false
	end
	if hand == "mainhand" then -- always has weapon
		if db.enabled then
			return true
		else
			return false
		end
	end
	if db.enabled and self[hand].has_weapon then
		return true
	else
		return false
	end
end

---@param hand string
---@param db table?
function ST:hand_show_condition_met(hand, db)
	-- The configured show rule, exactly as the branches below painted it before the
	-- activity gate existed: "always" wins, otherwise in_combat / has_target / both /
	-- either with the optional in-range requirement. The "either" leg keeps its own
	-- historical shape (in combat shows without consulting range).
	if type(db) ~= "table" then
		return false
	end
	if db.show_behaviour == "always" then
		return true
	end
	local in_range = true
	if db.require_in_range then
		in_range = self:get_in_range(hand) == true
	end
	local condition = db.show_condition
	if condition == "in_combat" then
		return self.in_combat == true
	elseif condition == "has_target" then
		return self.has_attackable_target == true and in_range
	elseif condition == "both" then
		return self.in_combat == true and self.has_attackable_target == true and in_range
	end
	-- "either" (the shipped default) and any unknown spelling.
	if self.in_combat == true then
		return true
	end
	return self.has_attackable_target == true and in_range
end

-- Why a hand's bar is not on screen (the verbose /st diag `why=` field). The reason is
-- written at the SAME point the visibility decision hides the bar, so the report cannot
-- drift from what the poll actually did. In-memory only (never SavedVariables). Tokens:
--   class-off  - the class master switch is off (or there is no class row at all)
--   off        - the hand is not configured / its own Enabled toggle is off
--   no-weapon  - the hand is enabled but no weapon of that hand type is equipped
--   spec       - a class/spec rule hides it (the warrior tank/arms hides, or the
--                per-spec enable toggles behind check_bar_enable_settings)
--   form       - the druid form rule hides it (should_show_bar_this_form is false)
--   show-rule  - the configured show condition (combat / target / range) is not met
--   idle       - the activity gate has no live receipt (offhand/ranged only)
--   range      - the class distance rule hides it (hunter: melee hands at ranged and
--                the ranged hand in melee; see class_bar_visibility_override)
-- nil means "nothing recorded": /st diag renders that as "?" rather than a guess.
---@param hand string
---@param reason? string
function ST:note_hand_hide_reason(hand, reason)
	local state = self[hand]
	if type(state) ~= "table" then
		return
	end
	state.hide_reason = reason
end

-- The disabled branch of the visibility poll: why bar_is_enabled() just refused. Mirrors
-- that function's own branches (missing row / hand toggle / missing weapon).
---@param hand string
function ST:hand_disabled_reason(hand)
	local db = self:get_hand_table(hand)
	if type(db) ~= "table" then
		return "off"
	end
	if not db.enabled then
		return "off"
	end
	local state = self[hand]
	if hand ~= "mainhand" and (type(state) ~= "table" or not state.has_weapon) then
		return "no-weapon"
	end
	return "off"
end

---@param hand string
function ST:handle_bar_visibility(hand)
	-- Determines if the bar should be shown or not.
	local db = self:get_hand_table(hand)
	-- No hand row means no visibility rule to apply. Hiding is the only safe
	-- state: a bar may only be visible because its configuration says so, and
	-- there is no configuration here. (hide_bar is a no-op for an unbuilt hand.)
	if type(db) ~= "table" then
		self:note_hand_hide_reason(hand, "off")
		self:hide_bar(hand)
		return
	end
	if not self:hand_show_condition_met(hand, db) then
		self:note_hand_hide_reason(hand, "show-rule")
		self:hide_bar(hand)
		return
	end
	-- Activity gate for the in-use hands (offhand, ranged): the configured condition
	-- above is the outer requirement ("always" still means "no combat/target rule"),
	-- and this is the inner one - the hand must actually be in use. Combat state alone
	-- can no longer surface either hand.
	if self:hand_visibility_needs_activity(hand) and not self:hand_is_in_use(hand) then
		self:note_hand_hide_reason(hand, "idle")
		self:hide_bar(hand)
		return
	end
	-- Class hand veto (2026-11-18 operator rule: the hunter hides the melee hands at
	-- ranged and the ranged hand in melee). The shared gates above stay authoritative:
	-- this runs only after they pass, only an explicit false hides, true continues to
	-- the normal show path, nil is no opinion, and it can never force-show.
	if self:class_bar_visibility_override(hand) == false then
		self:note_hand_hide_reason(hand, "range")
		self:hide_bar(hand)
		return
	end
	-- Both gates are open: clear the recorded reason. show_bar records its own token in
	-- the class/spec/form branches that can still hide the bar.
	self:note_hand_hide_reason(hand, nil)
	self:show_bar(hand)
end

function ST:set_bar_visibilities()
	-- Function hooked onto the rangefinder C_Timer to determine bar states
	local db_class = self:get_class_table()
	-- Runs every 0.05 s from the range poll. With no class row there is no
	-- configuration that could enable a bar, so every hand lands on the disabled
	-- branch (hide). That is the same state the class_enabled=false branch paints,
	-- not a guess and not a silent skip.
	local class_enabled = false
	if type(db_class) == "table" then
		if db_class.class_enabled then
			class_enabled = true
		end
	end
	if not class_enabled then
		for hand in self:iter_hands() do
			self:note_hand_hide_reason(hand, "class-off")
			self:hide_bar(hand)
		end
		return
	end

	for hand in self:iter_hands() do
		-- st.utils.print_msg(string.format("%s in range: %s", hand, tostring(in_range)))
		if not self:bar_is_enabled(hand) then
			self:note_hand_hide_reason(hand, self:hand_disabled_reason(hand))
			self:hide_bar(hand)
		else
			self:handle_bar_visibility(hand)
		end
	end
end

------------------------------------------------------------------------------------
-- Slashcommands
------------------------------------------------------------------------------------
-- Runtime half of /st diag verbose: the counters the guarded call sites write. One
-- line on every client, plus the Forever engine's payload/speed-read counters when
-- that engine is the live one (H5). print-only, like diag.lua.
-- build_runtime_diag_lines is the single producer (R1, 2026-12-13): it returns the
-- finished LINES (the "diag runtime ..." line first, then the swing-source line and
-- the Forever spell-resolution lines when they apply) so the dashboard pane and
-- print_runtime_diag print the exact same bytes - dashboard.lua consumes this name
-- and renders each element as one line. Secret values degrade per-field to "?"
-- (rt_value/rt_bool) instead of raising on the client; every non-secret value
-- renders byte-identically to the pre-split printer.
function ST:build_runtime_diag_lines()
	---@param value table|string|number|boolean|nil
	---@return boolean
	local function rt_secret(value)
		if api and type(api.is_secret) == "function" then
			local ok_secret, secret = pcall(api.is_secret, value)
			if ok_secret and secret then
				return true
			end
		end
		return false
	end
	---@param value table|string|number|boolean|nil
	---@return string
	local function rt_value(value)
		if rt_secret(value) then
			return "?"
		end
		return tostring(value)
	end
	---@param value table|string|number|boolean|nil
	---@return string
	local function rt_bool(value)
		if rt_secret(value) then
			return "?"
		end
		return tostring(value == true)
	end
	local parts = {}
	-- The active swing engine and why it won (engine-selection ladder in this file's
	-- header: a shipped vendored library always wins; otherwise the Forever source when
	-- it reports itself available; otherwise the inert stand-in). diag.lua's config line
	-- carries the same field, but this line prints even when the diag module is absent.
	local engine_names = {
		["vendored-lib"] = "vendored-lib(lib)",
		["forever-source"] = "swing_source(PLAYER_SWING)",
		["inert-standin"] = "inert(no-feed)",
	}
	local engine = rt_value(self.swing_engine)
	parts[#parts + 1] = "swing_engine=" .. (engine_names[engine] or engine)
	local bar = self.bar_hook_errors
	if type(bar) == "table" then
		parts[#parts + 1] = "bar_hook_errors=" .. rt_value(bar.count or 0)
	else
		parts[#parts + 1] = "bar_hook_errors=0"
	end
	local callback_total = 0
	if type(self.callback_errors) == "table" then
		for _, count in pairs(self.callback_errors) do
			if type(count) == "number" and not rt_secret(count) then
				callback_total = callback_total + count
			end
		end
	end
	parts[#parts + 1] = "callback_errors=" .. rt_value(callback_total)
	-- F5 (deep audit 2026-10-19): the HUD's combat-log registration counter was
	-- write-only - hud.lua's comment named a /st diag reader that did not exist.
	-- This runtime line IS that reader: hud.lua counts every failed
	-- COMBAT_LOG_EVENT_UNFILTERED registration, and the volume is visible here.
	local hud = st.hud
	local cleu_errors = 0
	if type(hud) == "table" and type(hud.cleu_register_errors) == "number" then
		cleu_errors = hud.cleu_register_errors
	end
	parts[#parts + 1] = "hud_cleu_register_errors=" .. rt_value(cleu_errors)
	-- JE-1 (deep audit 2026-10-19): the paladin's LibClassicDurations
	-- registration failure was invisible - the class counts every failed
	-- LCD.Register (ST.PALADIN.lcd_register_errors) and nothing read it, so a
	-- degraded guide frame showed no diagnostic at all. This runtime line
	-- IS that reader, in the same shape as the HUD counter above. The class
	-- table lives on the addon object, so the read is self.PALADIN.
	local paladin = self.PALADIN
	local lcd_errors = 0
	if type(paladin) == "table" and type(paladin.lcd_register_errors) == "number" then
		lcd_errors = paladin.lcd_register_errors
	end
	parts[#parts + 1] = "paladin_lcd_register_errors=" .. rt_value(lcd_errors)
	parts[#parts + 1] = "rf_failures=" .. rt_value(self.rf_failure_count or 0)
	parts[#parts + 1] = "rf_disabled=" .. rt_bool(self.rf_disabled)
	parts[#parts + 1] = "rf_disabled_after_failures=" .. rt_bool(self.rf_disabled_after_failures)
	-- A-2/R1 (2026-11-06): the visibility/alpha pass and the shot-guard tick arm are
	-- isolated from the heartbeat. A non-zero count means the heartbeat survived a throw
	-- (the pass is skipped for that tick only); the range probe itself is unaffected.
	parts[#parts + 1] = "rf_heartbeat_errors=" .. rt_value(self.rf_heartbeat_errors or 0)
	-- Client identity the swing lib's version branches read (Era vs Anniversary,
	-- 2026-10-21): the vendored engine picks its isClassic/isBCC tables off
	-- WOW_PROJECT_ID and LE_EXPANSION_LEVEL_CURRENT, compared against the
	-- WOW_PROJECT_* constants. A nil constant or an unexpected expansion level
	-- leaves every table empty with no error (melee survives, ranged does not).
	-- Read-only, nil-tolerant: unknown prints as nil.
	parts[#parts + 1] = "proj=" .. rt_value(WOW_PROJECT_ID)
	parts[#parts + 1] = "exp=" .. rt_value(LE_EXPANSION_LEVEL_CURRENT)
	parts[#parts + 1] = "bcc=" .. rt_value(WOW_PROJECT_BURNING_CRUSADE_CLASSIC)
	-- Swing-wire receipt (TBC hunter ranged bar, 2026-10-21): per-hand
	-- START/UPDATE/STOP counts plus the last cycle event, in the same shape as
	-- the counters above. Zeros print as zeros, never as blanks.
	local wire = self.swing_wire_counts
	if type(wire) ~= "table" then
		wire = {}
	end
	for _, hand in ipairs({ "mainhand", "offhand", "ranged" }) do
		local h = wire[hand]
		if type(h) ~= "table" then
			h = { start = 0, update = 0, stop = 0 }
		end
		parts[#parts + 1] = "swing_" .. hand .. "="
			.. rt_value(h.start or 0) .. "/"
			.. rt_value(h.update or 0) .. "/"
			.. rt_value(h.stop or 0)
	end
	local last = self.swing_wire_last
	if type(last) == "table" then
		local age = "?"
		local now = api.get_time()
		if type(now) == "number" and type(last.t) == "number"
			and not rt_secret(now) and not rt_secret(last.t) then
			age = string.format("%.1f", now - last.t)
		end
		parts[#parts + 1] = "swing_last=" .. rt_value(last.kind) .. ":" .. rt_value(last.hand) .. ":" .. age .. "s"
	else
		parts[#parts + 1] = "swing_last=none"
	end
	-- B-7 (2026-11-06): the ranged distance bar (weave_range.lua) had no /st diag receipt
	-- at all, so "worked then stopped" was unattributable in-client. The module owns the
	-- state; this token carries enabled/shown/why/distance/state/failures/quarantine.
	local weave = st.weave_range
	if type(weave) == "table" and type(weave.diagnostic_text) == "function" then
		local ok_weave, weave_text = pcall(weave.diagnostic_text, self)
		if ok_weave and type(weave_text) == "string" and weave_text ~= ""
			and not rt_secret(weave_text) then
			parts[#parts + 1] = weave_text
		end
	end
	-- v2.2.2: hunters have no bottom bar frame at all; the module's token above still
	-- describes its pure default, so add an explicit retirement receipt so the report
	-- cannot read as "the bar is live". The left-side helper is the only hunter range aid.
	if self.player_class == "HUNTER" then
		parts[#parts + 1] = "weave_hunter=retired(left-helper-only,v2.2.2)"
	end
	local lines = { "diag runtime " .. table.concat(parts, " ") }
	if st.swing_source and st.swing_source.available
		and type(st.swing_source.diagnostic_text) == "function" then
		local ok, text = pcall(st.swing_source.diagnostic_text)
		if ok and type(text) == "string" and not rt_secret(text) then
			lines[#lines + 1] = text
		end
	end
	if st.family == "FOREVER" and st.forever_guide
		and type(st.forever_guide.SPELLS_BY_CLASS) == "table" then
		local class_spells = st.forever_guide.SPELLS_BY_CLASS[self.player_class]
		if type(class_spells) == "table" then
			local missing_count = 0
			for i = 1, #class_spells do
				local entry = class_spells[i]
				local ok_info, name = pcall(api.GetSpellInfo, entry.name or entry.id)
				if not ok_info or type(name) ~= "string" then
					local ok_id, name_by_id = pcall(api.GetSpellInfo, entry.id)
					if not ok_id or type(name_by_id) ~= "string" then
						missing_count = missing_count + 1
						lines[#lines + 1] = "diag MISSING spell: '" .. rt_value(entry.name) .. "' (id=" .. rt_value(entry.id) .. ") -> UNRESOLVED"
					end
				end
			end
			if missing_count == 0 then
				lines[#lines + 1] = "diag spells: all " .. tostring(#class_spells) .. " tracked abilities for " .. rt_value(self.player_class) .. " resolved cleanly"
			end
		end
	end
	return lines
end

-- print_runtime_diag prints build_runtime_diag_lines verbatim, one Print per line:
-- the chat output is byte-identical to the pre-split printer, and the dashboard
-- pane (which cannot call this printer) shows the same lines via the builder.
function ST:print_runtime_diag()
	local ok, lines = pcall(ST.build_runtime_diag_lines, self)
	if not ok or type(lines) ~= "table" then
		self:Print("diag runtime unavailable")
		return
	end
	for i = 1, #lines do
		self:Print(lines[i])
	end
end

function ST:register_slashcommands()
	local register_func_string = "open_menu"
	self:RegisterChatCommand("st", register_func_string)
	self:RegisterChatCommand("swedgetimer", register_func_string)
	self:RegisterChatCommand("test1", "test1")
end

function ST:test1()
end

---@param input? string
function ST:open_menu(input)
	-- AceConsole passes the raw input: no argument (or "dashboard"/"ui") toggles
	-- the standalone Dashboard, "options"/"config" opens AceConfig, "practice"
	-- toggles Practice Gym, "design" toggles Design Mode, "diag" prints diagnostics.
	local arg = input and input:match("^%s*(.-)%s*$") or ""
	arg = arg:lower()
	if arg == "" or arg == "dashboard" or arg == "ui" then
		if st.dashboard and type(st.dashboard.toggle) == "function" then
			st.dashboard.toggle(self)
		else
			local ACD = LibStub("AceConfigDialog-3.0")
			ACD:Open(addon_name .. "_Options")
		end
	elseif arg == "options" or arg == "config" then
		local ACD = LibStub("AceConfigDialog-3.0")
		ACD:Open(addon_name .. "_Options")
	elseif arg == "practice" then
		if st.practice_ui then
			st.practice_ui.toggle(self)
		else
			self:Print("Practice mode is not available on this client.")
		end
	elseif arg == "design" then
		if st.designmode then
			-- Never in combat: design mode refuses under lockdown itself (no protected
			-- calls anywhere in its path).
			st.designmode.toggle()
		else
			self:Print("Design mode is not available on this client.")
		end
	elseif arg == "diag" then
		if st.diag then
			st.diag.report(self, true)
			self:print_runtime_diag()
		else
			self:Print("Diagnostics are not available on this client.")
		end
	elseif arg == "whatsnew" or arg == "changelog" then
		if st.dashboard and type(st.dashboard.show_whats_new) == "function" then
			if not st.dashboard.show_whats_new(self, true) then
				self:Print("What's New is not available right now.")
			end
		else
			self:Print("What's New is not available on this client.")
		end
	else
		self:Print("Unknown argument '" ..
		arg ..
		"'. Usage: /st (dashboard), /st options (full settings), /st design, /st practice, /st diag, /st whatsnew.")
	end
end

--=========================================================================================
-- Funcs to apply per-class settings
--=========================================================================================
-- The class-dispatch helpers (aura / queue-colour / spellcast). Each runs on the
-- matching game event, which is why each one goes through the module-presence guard:
-- only the SELECTED class is activated, so the playing class's table may be an empty
-- {} (explicit class_activation pick) or absent (no class token). In those states the
-- hook simply does not exist - the event has nothing to dispatch to, never a throw.
function ST:class_on_aura_change()
	local c = self[self.player_class]
	if type(c) == "table" and c.on_aura_change then
		c.on_aura_change(self)
	end
end

---@param is_cancelled? boolean
function ST:class_on_current_spell_cast_changed(is_cancelled)
	local c = self[self.player_class]
	if type(c) == "table" and c.on_current_spell_cast_changed then
		c.on_current_spell_cast_changed(self, is_cancelled)
	end
end

---@param event string?
---@param unit_id string?
---@param cast_guid string?
---@param spell_id number?
function ST:class_on_spellcast_event(event, unit_id, cast_guid, spell_id)
	-- Player spellcast lifecycle dispatch for the class modules (weave assist and
	-- friends). Nilable cast_guid/spell_id are passed through untouched.
	if unit_id ~= "player" then
		return
	end
	local c = self[self.player_class]
	if type(c) == "table" and c.on_spellcast_event then
		c.on_spellcast_event(self, event, unit_id, cast_guid, spell_id)
	end
end

-- Class hooks with a hand argument (2026-11-18): the pre-Show geometry seam and the
-- hand-visibility veto. Both follow the class_on_* dispatch contract - only the SELECTED
-- class has hooks, so an empty/absent class table is a no-op - and both run under the
-- house guard, so a broken class hook costs only its own feature. The two local
-- dispatchers are the same generic "class module hook" spelling the class post_init uses
-- (tests/wiring_check.lua reads the `class_module.<hook>(` shape as the dispatch proof).
---@param addon table
---@param hand string
local function dispatch_class_prepare_bar_show(addon, hand)
	local class_module = addon[addon.player_class]
	class_module.prepare_bar_show(addon, hand)
end

---@param addon table
---@param hand string
---@return boolean?
local function dispatch_class_bar_visibility_override(addon, hand)
	local class_module = addon[addon.player_class]
	return class_module.bar_visibility_override(addon, hand)
end

---@param hand string
function ST:class_prepare_bar_show(hand)
	local c = self[self.player_class]
	if type(c) ~= "table" or type(c.prepare_bar_show) ~= "function" then
		return false
	end
	local ok = st.guard.run(self,
		"class:" .. tostring(self.player_class) .. ":prepare_bar_show",
		dispatch_class_prepare_bar_show, self, hand)
	return ok == true
end

-- Tri-state hand veto: false hides the hand (the caller writes the "range" token), true
-- continues to the normal show path, nil (no hook / no opinion / an isolated throw) is
-- neutral. Never a force-show.
---@param hand string
function ST:class_bar_visibility_override(hand)
	local c = self[self.player_class]
	if type(c) ~= "table" or type(c.bar_visibility_override) ~= "function" then
		return nil
	end
	local ok, override = st.guard.run(self,
		"class:" .. tostring(self.player_class) .. ":bar_visibility_override",
		dispatch_class_bar_visibility_override, self, hand)
	if not ok then
		return nil
	end
	if override == false then
		return false
	end
	if override == true then
		return true
	end
	return nil
end

--=========================================================================================
-- For debug and lua syntax errors
--=========================================================================================
if st.debug then st.utils.print_msg('-- Parsed main1.lua module correctly') end
