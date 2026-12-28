const abi = @import("abi.zig");
const c = abi.c;

pub const host = @import("main.zig");

comptime {
    _ = host.if_host_render;
    _ = host.if_host_stats;
    _ = host.if_host_link_count;
    _ = host.if_host_link_at;
    _ = host.if_host_link_rect_at;
    _ = host.if_host_form_at;
    _ = host.if_host_form_set_value;
    _ = host.if_host_form_submit;
    _ = host.if_host_video_state;
    _ = host.if_host_video_take_segment;
    _ = host.if_host_video_control;
    _ = host.if_host_clear_cache;
    _ = host.if_host_devtools_dispatch;
    _ = host.if_host_devtools_drain_events;
    _ = host.if_host_take_pending_navigation;
    _ = host.if_host_take_pending_post;
    _ = host.if_host_set_ui_callback;
    _ = host.if_host_ext_context;
    _ = host.if_host_anchor_y;
    _ = host.if_host_find;
    _ = host.if_host_cancel;
    _ = host.if_host_navigate_post;
    _ = host.if_host_text_at;
    _ = host.if_host_take_pending_navigation2;
    _ = host.if_host_drm_set_issuers;
    _ = host.if_host_drm_attach_core;
    _ = host.if_host_drm_attach_eme;
    _ = host.if_host_drm_issuer_count;
    _ = host.if_host_devtools_state_json;
    _ = host.if_host_sandbox_apply;
    _ = host.if_host_mem;
    _ = host.if_host_set_profile_dir;
    _ = host.if_cli_main;
    _ = host.if_host_config_default;
    _ = host.if_host_set_config;
    _ = host.if_host_get_config;
    _ = host.if_host_apply_profile;
    _ = host.if_host_wasm_jit_enabled;
    _ = host.if_host_wasm_jit_budget;
    _ = host.if_host_set_tor_enabled;
    _ = host.if_host_tor_enabled;
    _ = host.if_host_tor_status;
    _ = host.if_host_tor_detail;
    _ = host.if_host_set_tab_context;
    _ = host.if_host_tab_context;
    _ = host.if_host_webfont_stats;
    _ = host.if_host_document_encoding;
    _ = host.if_host_script_parse_stats;
    _ = host.if_host_set_animation_time;
    _ = host.if_host_animation_time;
    _ = host.if_host_scroll_y;
    _ = host.if_host_tick;
    _ = host.if_host_video_player_open;
    _ = host.if_host_video_player_close;
    _ = host.if_host_video_player_tick;
    _ = host.if_host_video_audio_info;
    _ = host.if_host_video_audio_copy;
    _ = host.if_host_video_audio_cursor;
    _ = host.if_host_audio_tick;
    _ = host.if_host_audio_info;
    _ = host.if_host_audio_copy;
    _ = host.if_host_audio_cursor;
    _ = host.if_host_pointer;
    _ = host.if_host_focus_at;
    _ = host.if_host_clear_interaction;
    _ = host.if_host_set_media_env;
    _ = host.if_host_set_target;
    _ = host.if_host_document_generation;
    _ = host.if_host_document_lifecycle_pending;
    _ = host.if_host_webfont_pending;
    _ = host.if_host_webfont_pump;
    _ = host.if_host_scroll_x;
    _ = host.if_host_tick_xy;
    _ = host.if_host_set_state_bits_by_id;
    _ = host.if_host_set_state_bits_at;
    _ = host.if_host_throw_counter_adjust;
    _ = host.if_host_ignore_destructive_adjust;
    _ = host.if_host_webfont_expired;
    _ = host.if_host_font_diag;
    _ = host.if_host_font_diag_clear;
    _ = host.if_host_font_chain_registered;
    _ = host.if_host_font_family_chain_count;
    _ = host.if_host_font_family_chain_stats;
    _ = host.if_host_perf_timing_source_stats;
    _ = host.if_host_scroll_anim_redraw_gate;
    _ = host.if_host_target;
    _ = host.if_host_text_cache_stats;
    _ = host.if_host_set_scroll_anim_redraw_gate;
    _ = host.if_host_scroll_anim_stats;
    _ = host.if_host_perf_stats;
    _ = host.if_host_perf_timing_stats;
    _ = host.if_host_perf_time_origin_ms;
    _ = host.if_host_set_jit_enabled;
    _ = host.if_host_jit_enabled;
    _ = host.if_host_set_jit_tier_threshold;
    _ = host.if_host_jit_tier_threshold;
    _ = host.if_host_set_gc_threshold;
    _ = host.if_host_gc_threshold;
    _ = host.if_host_memory_warning;
    _ = host.if_host_observer_notify_stats;
    _ = host.if_host_set_page_visible;
    _ = host.if_host_page_visible;
    _ = host.if_host_visibility_stats;
    _ = host.if_host_set_window_focused;
    _ = host.if_host_window_focused;
    _ = host.if_host_lifecycle_stats;
    _ = host.if_host_before_unload;
    _ = host.if_host_before_unload_rearm;
    _ = host.if_host_unload_stats;
    _ = host.if_host_set_before_unload_guard;
    _ = host.if_host_before_unload_guard;
    _ = host.if_host_before_unload_allow_next;
    _ = host.if_host_before_unload_guard_stats;
    _ = host.if_host_add_csp_policy;
    _ = host.if_host_clear_csp_policies;
    _ = host.if_host_csp_policy_at;
    _ = host.if_host_csp_stats;
    _ = host.if_host_csp_allows;
    _ = host.if_host_csp_gate_stats;
    _ = host.if_host_csp_frame_policy_at;
    _ = host.if_host_set_navigation_callback;
    _ = host.if_host_navigation_callback_stats;
    _ = host.if_host_request_navigate;
    _ = host.if_host_request_reload;
    _ = host.if_host_peek_pending_navigation;
    _ = host.if_host_interaction_stats;
    _ = host.if_host_js_pump_wait;
    _ = host.if_host_js_pump_wait_stats;
    _ = host.if_host_set_media_env_ex;
    _ = host.if_host_get_media_env;
    _ = host.if_host_js_alive;
    _ = host.if_host_js_pump;
    _ = host.if_host_js_next_timer_delay_ms;
    _ = host.if_host_js_pump_count;
    _ = host.if_host_set_device_info;
    _ = host.if_host_device_info;
    _ = host.if_host_pdf_set_field;
    _ = host.if_host_pdf_add_text_annotation;
    _ = host.if_host_pdf_update_annotation;
    _ = host.if_host_pdf_delete_annotation;
    _ = host.if_host_pdf_dirty;
    _ = host.if_host_pdf_generation;
    _ = host.if_host_pdf_mark_saved;
    _ = host.if_host_pdf_current_len;
    _ = host.if_host_pdf_current_copy;
    _ = host.if_host_pdf_clear_current;
    _ = host.if_host_pdf_set_current;
    _ = host.if_host_tab_resource_stats;
    _ = host.if_host_tab_create;
    _ = host.if_host_tab_create_ex;
    _ = host.if_host_tab_close;
    _ = host.if_host_tab_list;
    _ = host.if_host_tab_list_info;
    _ = host.if_host_tab_set_pinned;
    _ = host.if_host_tab_set_workspace;
    _ = host.if_host_tab_set_group;
    _ = host.if_host_tab_move;
    _ = host.if_host_recently_closed_list_info;
    _ = host.if_host_recently_closed_restore;
    _ = host.if_host_recently_closed_clear;
    _ = host.if_host_session_flush;
    _ = host.if_host_session_last_exit_unclean;
    _ = host.if_host_session_restored;
    _ = host.if_host_session_discard;
    _ = host.if_host_shutdown;
    _ = host.if_host_pdf_current_set_field;
    _ = host.if_host_pdf_current_add_text_annotation;
    _ = host.if_host_pdf_current_update_annotation;
    _ = host.if_host_pdf_current_delete_annotation;
    _ = host.if_host_pdf_add_ink_annotation;
    _ = host.if_host_pdf_current_add_ink_annotation;
    _ = host.if_host_set_element_scroll_at;
    _ = host.if_host_tick_xy_ex;
    _ = host.if_host_queue_report;
    _ = host.if_host_queue_report_tab;
    _ = host.if_host_callback_stats;
    _ = host.if_host_profile_dir;
    _ = host.if_host_report_pending;
    _ = host.if_host_set_report_callback;
    _ = host.if_host_report_from_js_count;
    _ = host.if_host_transition_active_count;
    _ = host.if_host_pdf_set_annotation_font;
    _ = host.if_host_ftp_upload;
    _ = host.if_host_ftp_mkdir;
    _ = host.if_host_ftp_rmdir;
    _ = host.if_host_ftp_delete;
    _ = host.if_host_ftp_rename;
    _ = host.if_host_ftp_size;
    _ = host.if_host_image_set_icc_intent;
    _ = host.if_host_image_get_icc_intent;
    _ = host.if_host_media_stream_set_config;
    _ = host.if_host_media_stream_get_config;
    _ = host.if_host_media_stream_stats;
}

extern fn if_dom_get_attr(node: ?*const abi.Node, name: ?[*:0]const u8) ?[*:0]const u8;

fn finite32(v: f32) bool {
    return v == v and v < 3.4028235e38 and v > -3.4028235e38;
}
fn finite64(v: f64) bool {
    return v == v and v < 1.7976931348623157e308 and v > -1.7976931348623157e308;
}
fn sane32(v: f32, fallback: f32) f32 {
    return if (finite32(v)) v else fallback;
}
fn clamp32(v: f32, lo: f32, hi: f32, fallback: f32) f32 {
    if (!finite32(v)) return fallback;
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn clampInt(v: c_int, lo: c_int, hi: c_int) c_int {
    if (v < lo) return lo;
    if (v > hi) return hi;
    return v;
}
fn sane64(v: f64, fallback: f64) f64 {
    return if (finite64(v)) v else fallback;
}
fn finiteRect64(x1: f64, y1: f64, x2: f64, y2: f64) bool {
    return bounded64(x1, 1.0e7) and bounded64(y1, 1.0e7) and bounded64(x2, 1.0e7) and bounded64(y2, 1.0e7);
}
fn bounded64(v: f64, lim: f64) bool {
    return v == v and v > -lim and v < lim;
}
fn bounded32(v: f32, lim: f32) bool {
    return v == v and v > -lim and v < lim;
}
fn saneDt(v: f64) f64 {
    if (!(v > 0)) return 0;
    if (v > 10) return 10;
    return v;
}
fn inkValid(points: ?[*]const f64, point_count: usize, red: f64, green: f64, blue: f64, line_width: f64) bool {
    if (!(red >= 0 and red <= 1) or !(green >= 0 and green <= 1) or !(blue >= 0 and blue <= 1)) return false;
    if (!(line_width > 0 and line_width <= 1000)) return false;
    if (point_count > 262144) return false;
    const pts = points orelse return point_count == 0;
    for (0..point_count * 2) |i| {
        if (!bounded64(pts[i], 1.0e7)) return false;
    }
    return true;
}

pub fn if_host_devtools_dispatch(message_json: ?[*:0]const u8, buf: ?[*]u8, cap: usize) callconv(.c) c_int { return host.if_host_devtools_dispatch(message_json, buf, cap); }
pub fn if_host_devtools_drain_events(buf: ?[*]u8, cap: usize) callconv(.c) c_int { return host.if_host_devtools_drain_events(buf, cap); }
pub fn if_host_take_pending_navigation(buf: ?[*]u8, cap: usize) callconv(.c) bool { return host.if_host_take_pending_navigation(buf, cap); }
pub fn if_host_set_ui_callback(fn_ptr: ?*const fn (?*anyopaque, [*:0]const u8, [*:0]const u8, *?[*:0]u8) callconv(.c) c_int, ud: ?*anyopaque) callconv(.c) void { host.if_host_set_ui_callback(fn_ptr, ud); }
pub fn if_host_ext_context() callconv(.c) ?*anyopaque { return host.if_host_ext_context(); }
pub fn if_host_link_count() callconv(.c) c_int { return host.if_host_link_count(); }
pub fn if_host_link_at(page_x: f32, page_y: f32, buf: ?[*]u8, cap: usize) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_link_at(page_x, page_y, buf, cap); }
pub fn if_host_link_rect_at(page_x: f32, page_y: f32, href_buf: ?[*]u8, href_cap: usize, rect4: ?[*]f32) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_link_rect_at(page_x, page_y, href_buf, href_cap, rect4); }
pub fn if_host_form_at(page_x: f32, page_y: f32, buf: ?[*]u8, cap: usize) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_form_at(page_x, page_y, buf, cap); }
pub fn if_host_form_set_value(name_in: ?[*:0]const u8, value_in: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_form_set_value(name_in, value_in); }
pub fn if_host_form_submit(page_x: f32, page_y: f32, url_buf: ?[*]u8, url_cap: usize, method_buf: ?[*]u8, method_cap: usize, body_buf: ?[*]u8, body_cap: usize) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_form_submit(page_x, page_y, url_buf, url_cap, method_buf, method_cap, body_buf, body_cap); }
pub fn if_host_video_state(rect4: ?[*]f32, current_time: ?*f64, duration: ?*f64, playing: ?*c_int, mime_buf: ?[*]u8, mime_cap: usize) callconv(.c) c_int { return host.if_host_video_state(rect4, current_time, duration, playing, mime_buf, mime_cap); }
pub fn if_host_video_take_segment(mime_buf: ?[*]u8, mime_cap: usize, buf: ?[*]u8, cap: usize, out_len: ?*usize, is_init: ?*c_int, timestamp_offset: ?*f64) callconv(.c) c_int { return host.if_host_video_take_segment(mime_buf, mime_cap, buf, cap, out_len, is_init, timestamp_offset); }
pub fn if_host_video_control(action: c_int, value: f64) callconv(.c) c_int { if (!bounded64(value, 1.0e9)) return abi.ERR_INVALID; return host.if_host_video_control(action, value); }
pub fn if_host_set_animation_time(seconds: f64) callconv(.c) void { if (bounded64(seconds, 1.0e9)) host.if_host_set_animation_time(seconds); }
pub fn if_host_animation_time() callconv(.c) f64 { return host.if_host_animation_time(); }
pub fn if_host_scroll_y() callconv(.c) f32 { return host.if_host_scroll_y(); }
pub fn if_host_tick(dt_s: f64, scroll_y: f32) callconv(.c) c_int { return host.if_host_tick(saneDt(dt_s), clamp32(scroll_y, -1.0e7, 1.0e7, 0)); }
pub fn if_host_scroll_x() callconv(.c) f32 { return host.if_host_scroll_x(); }
pub fn if_host_tick_xy(dt_s: f64, scroll_x: f32, scroll_y: f32) callconv(.c) c_int { return host.if_host_tick_xy(saneDt(dt_s), clamp32(scroll_x, -1.0e7, 1.0e7, 0), clamp32(scroll_y, -1.0e7, 1.0e7, 0)); }
pub fn if_host_set_state_bits_by_id(id: ?[*:0]const u8, bits: u32) callconv(.c) c_int { return host.if_host_set_state_bits_by_id(id, bits); }
pub fn if_host_set_state_bits_at(page_x: f32, page_y: f32, bits: u32) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_set_state_bits_at(page_x, page_y, bits); }
pub fn if_host_throw_counter_adjust(delta: c_int) callconv(.c) c_int { return host.if_host_throw_counter_adjust(delta); }
pub fn if_host_ignore_destructive_adjust(delta: c_int) callconv(.c) c_int { return host.if_host_ignore_destructive_adjust(delta); }
pub fn if_host_webfont_pending() callconv(.c) usize { return host.if_host_webfont_pending(); }
pub fn if_host_webfont_pump(max_count: usize) callconv(.c) usize { return host.if_host_webfont_pump(max_count); }
pub fn if_host_webfont_expired() callconv(.c) usize { return host.if_host_webfont_expired(); }
pub fn if_host_font_diag(buf: ?[*]u8, cap: usize) callconv(.c) usize { return host.if_host_font_diag(buf, cap); }
pub fn if_host_font_diag_clear() callconv(.c) void { host.if_host_font_diag_clear(); }
pub fn if_host_font_chain_registered() callconv(.c) usize { return host.if_host_font_chain_registered(); }
pub fn if_host_font_family_chain_count() callconv(.c) usize { return host.if_host_font_family_chain_count(); }
pub fn if_host_font_family_chain_stats(out_total: ?*usize, out_ranged: ?*usize, out_capacity: ?*usize) callconv(.c) void { host.if_host_font_family_chain_stats(out_total, out_ranged, out_capacity); }
pub fn if_host_perf_timing_source_stats(out_calls: ?*u64, out_missing: ?*u64, out_error: ?*u64, out_bad_version: ?*u64, out_empty: ?*u64, out_ok: ?*u64) callconv(.c) void { host.if_host_perf_timing_source_stats(out_calls, out_missing, out_error, out_bad_version, out_empty, out_ok); }
pub fn if_host_scroll_anim_redraw_gate() callconv(.c) c_int { return host.if_host_scroll_anim_redraw_gate(); }
pub fn if_host_target(buf: ?[*]u8, cap: usize) callconv(.c) usize { return host.if_host_target(buf, cap); }
pub fn if_host_text_cache_stats(out_measure_hits: ?*u64, out_measure_misses: ?*u64, out_shaped_hits: ?*u64, out_shaped_misses: ?*u64) callconv(.c) void { host.if_host_text_cache_stats(out_measure_hits, out_measure_misses, out_shaped_hits, out_shaped_misses); }
pub fn if_host_set_scroll_anim_redraw_gate(enabled: c_int) callconv(.c) void { host.if_host_set_scroll_anim_redraw_gate(enabled); }
pub fn if_host_scroll_anim_stats(out_intervals: ?*usize, out_unknown: ?*c_int, out_gate_suppressed: ?*u64) callconv(.c) void { host.if_host_scroll_anim_stats(out_intervals, out_unknown, out_gate_suppressed); }
pub fn if_host_perf_time_origin_ms() callconv(.c) f64 { return host.if_host_perf_time_origin_ms(); }
pub fn if_host_perf_stats(out_fetch_ms: ?*f64, out_response_ms: ?*f64, out_dom_interactive_ms: ?*f64, out_dcl_ms: ?*f64, out_load_ms: ?*f64, out_resource_count: ?*usize, out_resource_dropped: ?*usize) callconv(.c) void { host.if_host_perf_stats(out_fetch_ms, out_response_ms, out_dom_interactive_ms, out_dcl_ms, out_load_ms, out_resource_count, out_resource_dropped); }
pub fn if_host_perf_timing_stats(out_redirect_count: ?*c_int, out_dns_ms: ?*f64, out_connect_ms: ?*f64, out_request_start_ms: ?*f64, out_response_start_ms: ?*f64, out_transfer_size: ?*usize, out_encoded_body_size: ?*usize) callconv(.c) void { host.if_host_perf_timing_stats(out_redirect_count, out_dns_ms, out_connect_ms, out_request_start_ms, out_response_start_ms, out_transfer_size, out_encoded_body_size); }
pub fn if_host_set_jit_enabled(enabled: c_int) callconv(.c) c_int { return host.if_host_set_jit_enabled(enabled); }
pub fn if_host_jit_enabled() callconv(.c) c_int { return host.if_host_jit_enabled(); }
pub fn if_host_set_jit_tier_threshold(calls: u64) callconv(.c) c_int { return host.if_host_set_jit_tier_threshold(calls); }
pub fn if_host_jit_tier_threshold() callconv(.c) u64 { return host.if_host_jit_tier_threshold(); }
pub fn if_host_set_gc_threshold(objects: usize) callconv(.c) c_int { return host.if_host_set_gc_threshold(objects); }
pub fn if_host_gc_threshold() callconv(.c) usize { return host.if_host_gc_threshold(); }
pub fn if_host_memory_warning(level: c_int) callconv(.c) c_int { return host.if_host_memory_warning(level); }
pub fn if_host_observer_notify_stats(out_fired: ?*u64, out_calls: ?*u64, out_pending: ?*u32) callconv(.c) void { host.if_host_observer_notify_stats(out_fired, out_calls, out_pending); }
pub fn if_host_set_page_visible(visible: c_int) callconv(.c) c_int { return host.if_host_set_page_visible(visible); }
pub fn if_host_page_visible() callconv(.c) c_int { return host.if_host_page_visible(); }
pub fn if_host_visibility_stats(out_app_visible: ?*c_int, out_active_hidden: ?*c_int, out_events_total: ?*u64) callconv(.c) void { host.if_host_visibility_stats(out_app_visible, out_active_hidden, out_events_total); }
pub fn if_host_set_window_focused(focused: c_int) callconv(.c) c_int { return host.if_host_set_window_focused(focused); }
pub fn if_host_window_focused() callconv(.c) c_int { return host.if_host_window_focused(); }
pub fn if_host_lifecycle_stats(out_window_focused: ?*c_int, out_events_total: ?*u64) callconv(.c) void { host.if_host_lifecycle_stats(out_window_focused, out_events_total); }
pub fn if_host_before_unload() callconv(.c) c_int { return host.if_host_before_unload(); }
pub fn if_host_before_unload_rearm() callconv(.c) c_int { return host.if_host_before_unload_rearm(); }
pub fn if_host_unload_stats(out_before_unload_total: ?*u64, out_unload_total: ?*u64, out_prevented_total: ?*u64) callconv(.c) void { host.if_host_unload_stats(out_before_unload_total, out_unload_total, out_prevented_total); }
pub fn if_host_set_before_unload_guard(enabled: c_int) callconv(.c) c_int { return host.if_host_set_before_unload_guard(enabled); }
pub fn if_host_before_unload_guard() callconv(.c) c_int { return host.if_host_before_unload_guard(); }
pub fn if_host_before_unload_allow_next() callconv(.c) c_int { return host.if_host_before_unload_allow_next(); }
pub fn if_host_before_unload_guard_stats(out_enabled: ?*c_int, out_allow_next: ?*c_int, out_blocked_total: ?*u64) callconv(.c) void { host.if_host_before_unload_guard_stats(out_enabled, out_allow_next, out_blocked_total); }
pub fn if_host_add_csp_policy(policy: ?[*:0]const u8, report_only: c_int) callconv(.c) c_int { return host.if_host_add_csp_policy(policy, report_only); }
pub fn if_host_clear_csp_policies() callconv(.c) c_int { return host.if_host_clear_csp_policies(); }
pub fn if_host_csp_policy_at(index: c_int, buf: ?[*]u8, cap: usize, out_report_only: ?*c_int) callconv(.c) c_int { return host.if_host_csp_policy_at(index, buf, cap, out_report_only); }
pub fn if_host_csp_stats(out_page_count: ?*c_int, out_extra_count: ?*c_int, out_captured_total: ?*u64, out_injected_total: ?*u64, out_frame_blocked_total: ?*u64) callconv(.c) void { host.if_host_csp_stats(out_page_count, out_extra_count, out_captured_total, out_injected_total, out_frame_blocked_total); }
pub fn if_host_csp_allows(directive: ?[*:0]const u8, url: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_csp_allows(directive, url); }
pub fn if_host_csp_gate_stats(out_checked_total: ?*u64, out_blocked_total: ?*u64, out_report_only_total: ?*u64, out_frame_policy_count: ?*c_int) callconv(.c) void { host.if_host_csp_gate_stats(out_checked_total, out_blocked_total, out_report_only_total, out_frame_policy_count); }
pub fn if_host_csp_frame_policy_at(index: c_int, buf: ?[*]u8, cap: usize) callconv(.c) c_int { return host.if_host_csp_frame_policy_at(index, buf, cap); }
pub fn if_host_set_navigation_callback(callback: ?host.HostNavigationCallback, ud: ?*anyopaque) callconv(.c) void { host.if_host_set_navigation_callback(callback, ud); }
pub fn if_host_navigation_callback_stats(out_registered: ?*c_int, out_calls: ?*u64, out_vetoed_total: ?*u64) callconv(.c) void { host.if_host_navigation_callback_stats(out_registered, out_calls, out_vetoed_total); }
pub fn if_host_request_navigate(url: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_request_navigate(url); }
pub fn if_host_request_reload(ignore_cache: c_int) callconv(.c) c_int { return host.if_host_request_reload(ignore_cache); }
pub fn if_host_peek_pending_navigation(buf: ?[*]u8, cap: usize, out_kind: ?*c_int) callconv(.c) c_int { return host.if_host_peek_pending_navigation(buf, cap, out_kind); }
pub fn if_host_interaction_stats(out_hover: ?*c_int, out_active: ?*c_int, out_focus: ?*c_int, out_focus_visible: ?*c_int) callconv(.c) void { host.if_host_interaction_stats(out_hover, out_active, out_focus, out_focus_visible); }
pub fn if_host_js_pump_wait(timeout_ms: c_int) callconv(.c) c_int { return host.if_host_js_pump_wait(timeout_ms); }
pub fn if_host_js_pump_wait_stats(out_waits: ?*u64, out_sleeps: ?*u64, out_slept_ms: ?*u64, out_timeouts: ?*u64) callconv(.c) void { host.if_host_js_pump_wait_stats(out_waits, out_sleeps, out_slept_ms, out_timeouts); }
pub fn if_host_js_alive() callconv(.c) c_int { return host.if_host_js_alive(); }
pub fn if_host_js_pump() callconv(.c) c_int { return host.if_host_js_pump(); }
pub fn if_host_js_next_timer_delay_ms() callconv(.c) c_int { return host.if_host_js_next_timer_delay_ms(); }
pub fn if_host_js_pump_count() callconv(.c) u64 { return host.if_host_js_pump_count(); }
pub fn if_host_set_device_info(hardware_concurrency: c_int, device_memory_gb: f32, max_touch_points: c_int) callconv(.c) c_int { if (!(device_memory_gb > 0 and device_memory_gb <= 65536)) return abi.ERR_INVALID; return host.if_host_set_device_info(clampInt(hardware_concurrency, 0, 4096), device_memory_gb, clampInt(max_touch_points, 0, 256)); }
pub fn if_host_device_info(out_hardware_concurrency: ?*c_int, out_device_memory_gb: ?*f32, out_max_touch_points: ?*c_int) callconv(.c) c_int { return host.if_host_device_info(out_hardware_concurrency, out_device_memory_gb, out_max_touch_points); }
pub fn if_host_pdf_set_field(pdf: ?[*]const u8, len: usize, field_name: ?[*:0]const u8, value: ?[*:0]const u8, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_pdf_set_field(pdf, len, field_name, value, out, out_cap, out_len); }
pub fn if_host_pdf_add_text_annotation(pdf: ?[*]const u8, len: usize, page: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { if (!finiteRect64(x1, y1, x2, y2)) return abi.ERR_INVALID; return host.if_host_pdf_add_text_annotation(pdf, len, page, x1, y1, x2, y2, contents, title, out, out_cap, out_len); }
pub fn if_host_pdf_update_annotation(pdf: ?[*]const u8, len: usize, page: c_int, object_num: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { if (!finiteRect64(x1, y1, x2, y2)) return abi.ERR_INVALID; return host.if_host_pdf_update_annotation(pdf, len, page, object_num, x1, y1, x2, y2, contents, title, out, out_cap, out_len); }
pub fn if_host_pdf_delete_annotation(pdf: ?[*]const u8, len: usize, page: c_int, object_num: c_int, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_pdf_delete_annotation(pdf, len, page, object_num, out, out_cap, out_len); }
pub fn if_host_pdf_dirty() callconv(.c) c_int { return host.if_host_pdf_dirty(); }
pub fn if_host_pdf_generation() callconv(.c) usize { return host.if_host_pdf_generation(); }
pub fn if_host_pdf_mark_saved(generation: usize) callconv(.c) c_int { return host.if_host_pdf_mark_saved(generation); }
pub fn if_host_pdf_current_len() callconv(.c) usize { return host.if_host_pdf_current_len(); }
pub fn if_host_pdf_current_copy(out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_pdf_current_copy(out, out_cap, out_len); }
pub fn if_host_pdf_clear_current() callconv(.c) void { host.if_host_pdf_clear_current(); }
pub fn if_host_pdf_set_current(data: ?[*]const u8, len: usize) callconv(.c) c_int { return host.if_host_pdf_set_current(data, len); }
pub fn if_host_pdf_current_set_field(field_name: ?[*:0]const u8, value: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_pdf_current_set_field(field_name, value); }
pub fn if_host_pdf_current_add_text_annotation(page: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8) callconv(.c) c_int { if (!finiteRect64(x1, y1, x2, y2)) return abi.ERR_INVALID; return host.if_host_pdf_current_add_text_annotation(page, x1, y1, x2, y2, contents, title); }
pub fn if_host_pdf_current_update_annotation(page: c_int, object_num: c_int, x1: f64, y1: f64, x2: f64, y2: f64, contents: ?[*:0]const u8, title: ?[*:0]const u8) callconv(.c) c_int { if (!finiteRect64(x1, y1, x2, y2)) return abi.ERR_INVALID; return host.if_host_pdf_current_update_annotation(page, object_num, x1, y1, x2, y2, contents, title); }
pub fn if_host_pdf_current_delete_annotation(page: c_int, object_num: c_int) callconv(.c) c_int { return host.if_host_pdf_current_delete_annotation(page, object_num); }
pub fn if_host_pdf_add_ink_annotation(pdf: ?[*]const u8, len: usize, page: c_int, points: ?[*]const f64, point_count: usize, contents: ?[*:0]const u8, title: ?[*:0]const u8, red: f64, green: f64, blue: f64, line_width: f64, out: ?[*]u8, out_cap: usize, out_len: ?*usize) callconv(.c) c_int { if (!inkValid(points, point_count, red, green, blue, line_width)) return abi.ERR_INVALID; return host.if_host_pdf_add_ink_annotation(pdf, len, page, points, point_count, contents, title, red, green, blue, line_width, out, out_cap, out_len); }
pub fn if_host_pdf_current_add_ink_annotation(page: c_int, points: ?[*]const f64, point_count: usize, contents: ?[*:0]const u8, title: ?[*:0]const u8, red: f64, green: f64, blue: f64, line_width: f64) callconv(.c) c_int { if (!inkValid(points, point_count, red, green, blue, line_width)) return abi.ERR_INVALID; return host.if_host_pdf_current_add_ink_annotation(page, points, point_count, contents, title, red, green, blue, line_width); }
pub fn if_host_set_element_scroll_at(page_x: f32, page_y: f32, scroll_x: f32, scroll_y: f32) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7) or !bounded32(scroll_x, 1.0e7) or !bounded32(scroll_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_set_element_scroll_at(page_x, page_y, scroll_x, scroll_y); }
pub fn if_host_tick_xy_ex(dt_s: f64, scroll_x: f32, scroll_y: f32, out: ?*host.HostTickResult) callconv(.c) c_int { return host.if_host_tick_xy_ex(saneDt(dt_s), clamp32(scroll_x, -1.0e7, 1.0e7, 0), clamp32(scroll_y, -1.0e7, 1.0e7, 0), out); }
pub fn if_host_queue_report(report_type: ?[*:0]const u8, url: ?[*:0]const u8, body_json: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_queue_report(report_type, url, body_json); }
pub fn if_host_report_pending() callconv(.c) usize { return host.if_host_report_pending(); }
pub fn if_host_queue_report_tab(tab_id: u32, report_type: ?[*:0]const u8, url: ?[*:0]const u8, body_json: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_queue_report_tab(tab_id, report_type, url, body_json); }
pub fn if_host_callback_stats(out_ui_registered: ?*c_int, out_ui_calls: ?*u64, out_report_registered: ?*c_int, out_report_calls: ?*u64) callconv(.c) void { host.if_host_callback_stats(out_ui_registered, out_ui_calls, out_report_registered, out_report_calls); }
pub fn if_host_set_report_callback(callback: ?host.HostReportCallback, ctx: ?*anyopaque) callconv(.c) void { host.if_host_set_report_callback(callback, ctx); }
pub fn if_host_report_from_js_count() callconv(.c) usize { return host.if_host_report_from_js_count(); }
pub fn if_host_transition_active_count() callconv(.c) usize { return host.if_host_transition_active_count(); }
pub fn if_host_pdf_set_annotation_font(data: ?[*]const u8, len: usize, face_index: c_int) callconv(.c) c_int { return host.if_host_pdf_set_annotation_font(data, len, face_index); }
pub fn if_host_ftp_upload(url: ?[*:0]const u8, data: ?[*]const u8, len: usize, append: c_int, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_upload(url, data, len, append, err, errcap); }
pub fn if_host_ftp_mkdir(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_mkdir(url, err, errcap); }
pub fn if_host_ftp_rmdir(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_rmdir(url, err, errcap); }
pub fn if_host_ftp_delete(url: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_delete(url, err, errcap); }
pub fn if_host_ftp_rename(url: ?[*:0]const u8, new_path: ?[*:0]const u8, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_rename(url, new_path, err, errcap); }
pub fn if_host_ftp_size(url: ?[*:0]const u8, out_size: ?*i64, err: ?[*]u8, errcap: usize) callconv(.c) c_int { return host.if_host_ftp_size(url, out_size, err, errcap); }
pub fn if_host_image_set_icc_intent(intent: c_int) callconv(.c) c_int { return host.if_host_image_set_icc_intent(intent); }
pub fn if_host_image_get_icc_intent() callconv(.c) c_int { return host.if_host_image_get_icc_intent(); }
pub fn if_host_media_stream_set_config(max_header_bytes: usize, max_body_bytes: u64, max_chunk_bytes: usize, recv_bytes: usize, pending_limit: usize, head_limit: usize) callconv(.c) c_int { return host.if_host_media_stream_set_config(max_header_bytes, max_body_bytes, max_chunk_bytes, recv_bytes, pending_limit, head_limit); }
pub fn if_host_media_stream_get_config(out_header: ?*usize, out_body: ?*u64, out_chunk: ?*usize, out_recv: ?*usize, out_pending: ?*usize, out_head: ?*usize) callconv(.c) c_int { return host.if_host_media_stream_get_config(out_header, out_body, out_chunk, out_recv, out_pending, out_head); }
pub fn if_host_media_stream_stats(out_bytes: ?*u64, out_chunks: ?*usize, out_pending: ?*usize, out_status: ?*c_int) callconv(.c) c_int { return host.if_host_media_stream_stats(out_bytes, out_chunks, out_pending, out_status); }
pub fn if_host_pointer(page_x: f32, page_y: f32, buttons: c_int) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_pointer(page_x, page_y, buttons); }
pub fn if_host_focus_at(page_x: f32, page_y: f32, focus_visible: c_int) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_focus_at(page_x, page_y, focus_visible); }
pub fn if_host_clear_interaction() callconv(.c) void { host.if_host_clear_interaction(); }
pub fn if_host_set_media_env(dark: c_int, reduced_motion: c_int, hover_none: c_int, pointer_coarse: c_int) callconv(.c) void { host.if_host_set_media_env(dark, reduced_motion, hover_none, pointer_coarse); }
pub fn if_host_set_media_env_ex(dark: c_int, reduced_motion: c_int, hover_none: c_int, pointer_coarse: c_int, any_hover_none: c_int, any_pointer_coarse: c_int) callconv(.c) void { host.if_host_set_media_env_ex(dark, reduced_motion, hover_none, pointer_coarse, any_hover_none, any_pointer_coarse); }
pub fn if_host_get_media_env(out_dark: ?*c_int, out_reduced_motion: ?*c_int, out_hover_none: ?*c_int, out_pointer_coarse: ?*c_int, out_any_hover_none: ?*c_int, out_any_pointer_coarse: ?*c_int) callconv(.c) c_int { return host.if_host_get_media_env(out_dark, out_reduced_motion, out_hover_none, out_pointer_coarse, out_any_hover_none, out_any_pointer_coarse); }
pub fn if_host_set_target(id: ?[*:0]const u8) callconv(.c) void { host.if_host_set_target(id); }
pub fn if_host_video_player_open() callconv(.c) c_int { return host.if_host_video_player_open(); }
pub fn if_host_video_player_close() callconv(.c) void { host.if_host_video_player_close(); }
pub fn if_host_video_player_tick(dt_s: f64, rgba_buf: ?[*]u8, rgba_cap: usize, out: ?*host.HostVideoTick) callconv(.c) c_int { return host.if_host_video_player_tick(saneDt(dt_s), rgba_buf, rgba_cap, out); }
pub fn if_host_video_audio_info(out_rate: ?*c_int, out_channels: ?*c_int, out_frames: ?*usize) callconv(.c) c_int { return host.if_host_video_audio_info(out_rate, out_channels, out_frames); }
pub fn if_host_video_audio_copy(from_frame: usize, out: ?[*]f32, cap_frames: usize) callconv(.c) usize { return host.if_host_video_audio_copy(from_frame, out, cap_frames); }
pub fn if_host_video_audio_cursor(out_offset: ?*usize, out_gain: ?*f64) callconv(.c) c_int { return host.if_host_video_audio_cursor(out_offset, out_gain); }
pub fn if_host_audio_tick(dt_s: f64) callconv(.c) usize { return host.if_host_audio_tick(saneDt(dt_s)); }
pub fn if_host_audio_info(out_rate: ?*c_int, out_channels: ?*c_int, out_frames: ?*usize) callconv(.c) c_int { return host.if_host_audio_info(out_rate, out_channels, out_frames); }
pub fn if_host_audio_copy(from_frame: usize, out: ?[*]f32, cap_frames: usize) callconv(.c) usize { return host.if_host_audio_copy(from_frame, out, cap_frames); }
pub fn if_host_audio_cursor(out_offset: ?*usize, out_gain: ?*f64) callconv(.c) c_int { return host.if_host_audio_cursor(out_offset, out_gain); }
pub export fn if_host_take_pending_post(url_buf: ?[*]u8, url_cap: usize, body_buf: ?[*]u8, body_cap: usize) callconv(.c) bool { return host.if_host_take_pending_post(url_buf, url_cap, body_buf, body_cap); }
pub export fn if_host_drm_set_issuers(issuers: ?*const anyopaque, issuer_count: usize, min_key_epoch: u32) callconv(.c) c_int { return host.if_host_drm_set_issuers(@ptrCast(@alignCast(issuers)), issuer_count, min_key_epoch); }
pub export fn if_host_drm_attach_core(core: ?*anyopaque) callconv(.c) c_int { return host.if_host_drm_attach_core(core); }
pub export fn if_host_drm_attach_eme(eme: ?*anyopaque) callconv(.c) c_int { return host.if_host_drm_attach_eme(eme); }
pub export fn if_host_drm_issuer_count() callconv(.c) usize { return host.if_host_drm_issuer_count(); }
pub export fn if_host_devtools_state_json(buf: ?[*]u8, cap: usize) callconv(.c) c_int { return host.if_host_devtools_state_json(buf, cap); }
pub export fn if_host_sandbox_apply(kind: c_int, profile_dir: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_sandbox_apply(kind, profile_dir); }
pub export fn if_host_cancel() callconv(.c) void { host.if_host_cancel(); }
pub export fn if_host_take_pending_navigation2(buf: ?[*]u8, cap: usize, out_kind: ?*c_int) callconv(.c) c_int { return host.if_host_take_pending_navigation2(buf, cap, out_kind); }
pub export fn if_host_navigate_post(url: ?[*:0]const u8, body: ?[*:0]const u8, content_type: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_navigate_post(url, body, content_type); }
pub export fn if_host_anchor_y(fragment: ?[*:0]const u8, out_y: ?*f32) callconv(.c) c_int { return host.if_host_anchor_y(fragment, out_y); }
pub export fn if_host_find(query: ?[*:0]const u8, direction: c_int, rect4: ?[*]f32, out_index: ?*c_int, out_count: ?*c_int) callconv(.c) c_int { return host.if_host_find(query, direction, rect4, out_index, out_count); }
pub export fn if_host_text_at(page_x: f32, page_y: f32, buf: ?[*]u8, cap: usize, rect4: ?[*]f32) callconv(.c) c_int { if (!bounded32(page_x, 1.0e7) or !bounded32(page_y, 1.0e7)) return abi.ERR_INVALID; return host.if_host_text_at(page_x, page_y, buf, cap, rect4); }
pub export fn if_host_mem() callconv(.c) ?*anyopaque { return host.if_host_mem(); }
pub fn if_host_stats(out_engine_used: ?*usize, out_engine_peak: ?*usize, out_rss_bytes: ?*usize, out_cpu_percent: ?*f32) callconv(.c) c_int { return host.if_host_stats(out_engine_used, out_engine_peak, out_rss_bytes, out_cpu_percent); }
pub fn if_host_clear_cache() callconv(.c) void { host.if_host_clear_cache(); }
pub fn if_host_render(url_in: ?[*:0]const u8, device_width: c_int, device_height: c_int, dpr: f32, mobile_mode: c_int, scroll_y: f32, run_scripts: c_int, flags: c_int, out_rgba: ?[*]u8, out_cap: usize, out_width: ?*c_int, out_height: ?*c_int, out_content_height: ?*f32, out_scale: ?*f32, title_buf: ?[*]u8, title_cap: usize, final_url_buf: ?[*]u8, final_url_cap: usize, err_buf: ?[*]u8, err_cap: usize) callconv(.c) c_int { return host.if_host_render(url_in, device_width, device_height, clamp32(dpr, 0.01, 16, 1), mobile_mode, clamp32(scroll_y, -1.0e7, 1.0e7, 0), run_scripts, flags, out_rgba, out_cap, out_width, out_height, out_content_height, out_scale, title_buf, title_cap, final_url_buf, final_url_cap, err_buf, err_cap); }

pub export fn if_host_set_profile_dir(dir: ?[*:0]const u8) callconv(.c) c_int { return host.if_host_set_profile_dir(dir); }
pub export fn if_host_profile_dir(buf: ?[*]u8, cap: usize) callconv(.c) usize { return host.if_host_profile_dir(buf, cap); }
pub fn if_host_config_default(out: ?*host.HostConfig, profile: c_int) callconv(.c) c_int { return host.if_host_config_default(out, profile); }
pub fn if_host_set_config(config: ?*const host.HostConfig) callconv(.c) c_int { return host.if_host_set_config(config); }
pub fn if_host_get_config(out: ?*host.HostConfig) callconv(.c) c_int { return host.if_host_get_config(out); }
pub fn if_host_apply_profile(profile: c_int) callconv(.c) c_int { return host.if_host_apply_profile(profile); }
pub fn if_host_wasm_jit_enabled() callconv(.c) c_int { return host.if_host_wasm_jit_enabled(); }
pub fn if_host_wasm_jit_budget() callconv(.c) usize { return host.if_host_wasm_jit_budget(); }
pub fn if_host_set_tor_enabled(enabled: c_int) callconv(.c) c_int { return host.if_host_set_tor_enabled(enabled); }
pub fn if_host_tor_enabled() callconv(.c) c_int { return host.if_host_tor_enabled(); }
pub fn if_host_tor_status() callconv(.c) c_int { return host.if_host_tor_status(); }
pub fn if_host_tor_detail(out: ?*host.IllcaHostTorDetail) callconv(.c) c_int { return host.if_host_tor_detail(out); }
pub fn if_host_document_generation() callconv(.c) u32 { return host.if_host_document_generation(); }
pub fn if_host_document_lifecycle_pending() callconv(.c) usize { return host.if_host_document_lifecycle_pending(); }
pub fn if_host_set_tab_context(tab_id: u32, container_id: u32, proxy_url: ?[*:0]const u8, tor_enabled: c_int) callconv(.c) c_int { return host.if_host_set_tab_context(tab_id, container_id, proxy_url, tor_enabled); }
pub fn if_host_tab_context(out_tab_id: ?*u32, out_container_id: ?*u32, proxy_buf: ?[*]u8, proxy_cap: usize, out_tor_enabled: ?*c_int) callconv(.c) c_int { return host.if_host_tab_context(out_tab_id, out_container_id, proxy_buf, proxy_cap, out_tor_enabled); }
pub fn if_host_switch_tab(tab_id: u32) callconv(.c) c_int { return host.if_host_switch_tab(tab_id); }
pub fn if_host_set_tab_cache_limit(limit: usize) callconv(.c) c_int { return host.if_host_set_tab_cache_limit(limit); }
pub fn if_host_tab_cache_limit() callconv(.c) usize { return host.if_host_tab_cache_limit(); }
pub fn if_host_tab_evict(tab_id: u32) callconv(.c) c_int { return host.if_host_tab_evict(tab_id); }
pub fn if_host_tab_info(tab_id: u32, out_state: ?*c_int, url_buf: ?[*]u8, url_cap: usize, title_buf: ?[*]u8, title_cap: usize, out_scroll_x: ?*f32, out_scroll_y: ?*f32) callconv(.c) c_int { return host.if_host_tab_info(tab_id, out_state, url_buf, url_cap, title_buf, title_cap, out_scroll_x, out_scroll_y); }
pub fn if_host_tab_stats(out_active_id: ?*u32, out_parked: ?*usize, out_evicted: ?*usize, out_limit: ?*usize) callconv(.c) void { host.if_host_tab_stats(out_active_id, out_parked, out_evicted, out_limit); }
pub fn if_host_tab_state_stats(tab_id: u32, out_perf_resources: ?*usize, out_pending_kind: ?*c_int, out_reports: ?*usize, out_find_index: ?*c_int) callconv(.c) c_int { return host.if_host_tab_state_stats(tab_id, out_perf_resources, out_pending_kind, out_reports, out_find_index); }
pub fn if_host_tab_resource_stats(tab_id: u32, out_images: ?*usize, out_image_bytes: ?*usize, out_webfont_pending: ?*usize, out_pdf_len: ?*usize, out_video_seg_bytes: ?*usize) callconv(.c) c_int { return host.if_host_tab_resource_stats(tab_id, out_images, out_image_bytes, out_webfont_pending, out_pdf_len, out_video_seg_bytes); }
pub const IllcaHostTabInfo = host.IllcaHostTabInfo;
pub const IllcaHostClosedTabInfo = host.IllcaHostClosedTabInfo;
pub fn if_host_tab_create(out_id: ?*u32) callconv(.c) c_int { return host.if_host_tab_create(out_id); }
pub fn if_host_tab_create_ex(flags: u32, workspace_id: u32, group_id: u32, out_id: ?*u32) callconv(.c) c_int { return host.if_host_tab_create_ex(flags, workspace_id, group_id, out_id); }
pub fn if_host_tab_close(tab_id: u32) callconv(.c) c_int { return host.if_host_tab_close(tab_id); }
pub fn if_host_tab_list(ids: ?[*]u32, cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_tab_list(ids, cap, out_len); }
pub fn if_host_tab_list_info(out: ?[*]IllcaHostTabInfo, cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_tab_list_info(out, cap, out_len); }
pub fn if_host_tab_set_pinned(tab_id: u32, pinned: c_int) callconv(.c) c_int { return host.if_host_tab_set_pinned(tab_id, pinned); }
pub fn if_host_tab_set_workspace(tab_id: u32, workspace_id: u32) callconv(.c) c_int { return host.if_host_tab_set_workspace(tab_id, workspace_id); }
pub fn if_host_tab_set_group(tab_id: u32, group_id: u32) callconv(.c) c_int { return host.if_host_tab_set_group(tab_id, group_id); }
pub fn if_host_tab_move(tab_id: u32, to_index: usize) callconv(.c) c_int { return host.if_host_tab_move(tab_id, to_index); }
pub fn if_host_recently_closed_list_info(out: ?[*]IllcaHostClosedTabInfo, cap: usize, out_len: ?*usize) callconv(.c) c_int { return host.if_host_recently_closed_list_info(out, cap, out_len); }
pub fn if_host_recently_closed_restore(index: usize, out_id: ?*u32) callconv(.c) c_int { return host.if_host_recently_closed_restore(index, out_id); }
pub fn if_host_recently_closed_clear() callconv(.c) c_int { return host.if_host_recently_closed_clear(); }
pub fn if_host_session_flush() callconv(.c) c_int { return host.if_host_session_flush(); }
pub fn if_host_session_last_exit_unclean() callconv(.c) c_int { return host.if_host_session_last_exit_unclean(); }
pub fn if_host_session_restored() callconv(.c) c_int { return host.if_host_session_restored(); }
pub fn if_host_session_discard() callconv(.c) c_int { return host.if_host_session_discard(); }
pub fn if_host_shutdown() callconv(.c) c_int { return host.if_host_shutdown(); }
pub fn if_host_webfont_stats(out_loaded: ?*usize, out_failed: ?*usize, out_skipped: ?*usize, out_registered: ?*usize) callconv(.c) c_int { return host.if_host_webfont_stats(out_loaded, out_failed, out_skipped, out_registered); }
pub fn if_host_document_encoding() callconv(.c) c_int { return host.if_host_document_encoding(); }
pub fn if_host_script_parse_stats(out_counts: ?[*]usize, cap: usize, out_in_template: ?*usize) callconv(.c) c_int { return host.if_host_script_parse_stats(out_counts, cap, out_in_template); }


extern fn if_input_clipboard_set_text(text: ?[*]const u8, len: usize) c_int;
extern fn if_input_clipboard_get_text(out: ?*abi.Buf) c_int;
extern fn if_input_clipboard_len() usize;
extern fn if_input_clipboard_clear() void;
extern fn if_input_selection_set(tab_id: c_int, anchor: i64, focus: i64) c_int;
extern fn if_input_selection_get(tab_id: c_int, out_anchor: ?*i64, out_focus: ?*i64) c_int;
extern fn if_input_selection_clear_tab(tab_id: c_int) void;
extern fn if_input_fullscreen_request(tab_id: c_int, element_id: i64) c_int;
extern fn if_input_fullscreen_exit_request(tab_id: c_int) c_int;
extern fn if_input_fullscreen_take_pending(tab_id: c_int, out_element_id: ?*i64) c_int;
extern fn if_input_fullscreen_element(tab_id: c_int) i64;
extern fn if_input_fullscreen_clear_tab(tab_id: c_int) void;
extern fn if_input_release_pointer_captures_for_tab(tab_id: c_int) usize;
extern fn if_input_clipboard_version() u64;
extern fn if_input_selection_range(tab_id: c_int, out_start: ?*i64, out_end: ?*i64) c_int;
extern fn if_input_fullscreen_peek(tab_id: c_int, out_element_id: ?*i64) c_int;
extern fn if_layer_gpu_complex(layer: ?*anyopaque) bool;
extern fn if_image_registry_trim(max_bytes: usize) usize;
extern fn if_image_registry_set_budget(bytes: usize) usize;
extern fn if_mobile_settings_save(buf: ?[*]u8, cap: usize) usize;
extern fn if_mobile_settings_load(text: ?[*:0]const u8) c_int;
extern fn if_input_pointer_capture_count() usize;
extern fn if_input_fullscreen_count() usize;
extern fn if_ime_committed_truncated(ime: ?*anyopaque) bool;
extern fn if_ime_composition_truncated(ime: ?*anyopaque) bool;
extern fn if_render_set_budget_bytes(bytes: usize) usize;
extern fn if_render_set_memory_profile(profile: c_int) c_int;
extern fn if_render_budget_bytes() usize;
extern fn if_render_set_budget_for_framebuffer(width: c_int, height: c_int) usize;
extern fn if_ime_candidates_truncated(candidates: ?*anyopaque) bool;
extern fn if_compositor_set_group_budget(comp: ?*anyopaque, bytes: usize) usize;
extern fn if_compositor_group_budget(comp: ?*const anyopaque) usize;
pub fn if_host_clipboard_set_text(text: ?[*]const u8, len: usize) callconv(.c) c_int { return if_input_clipboard_set_text(text, len); }
pub fn if_host_clipboard_get_text(out: ?*abi.Buf) callconv(.c) c_int { return if_input_clipboard_get_text(out); }
pub fn if_host_clipboard_len() callconv(.c) usize { return if_input_clipboard_len(); }
pub fn if_host_clipboard_clear() callconv(.c) void { if_input_clipboard_clear(); }
pub fn if_host_selection_set(tab_id: c_int, anchor: i64, focus: i64) callconv(.c) c_int { return if_input_selection_set(tab_id, anchor, focus); }
pub fn if_host_selection_get(tab_id: c_int, out_anchor: ?*i64, out_focus: ?*i64) callconv(.c) c_int { return if_input_selection_get(tab_id, out_anchor, out_focus); }
pub fn if_host_selection_clear_tab(tab_id: c_int) callconv(.c) void { if_input_selection_clear_tab(tab_id); }
pub fn if_host_clipboard_version() callconv(.c) u64 { return if_input_clipboard_version(); }
pub fn if_host_selection_range(tab_id: c_int, out_start: ?*i64, out_end: ?*i64) callconv(.c) c_int { return if_input_selection_range(tab_id, out_start, out_end); }
pub fn if_host_fullscreen_peek(tab_id: c_int, out_element_id: ?*i64) callconv(.c) c_int { return if_input_fullscreen_peek(tab_id, out_element_id); }
pub fn if_host_layer_gpu_complex(layer: ?*anyopaque) callconv(.c) c_int { return if (if_layer_gpu_complex(layer)) 1 else 0; }
pub fn if_host_image_registry_trim(max_bytes: usize) callconv(.c) usize { return if_image_registry_trim(max_bytes); }
pub fn if_host_image_registry_set_budget(bytes: usize) callconv(.c) usize { return if_image_registry_set_budget(bytes); }
pub fn if_host_fullscreen_request(tab_id: c_int, element_id: i64) callconv(.c) c_int { return if_input_fullscreen_request(tab_id, element_id); }
pub fn if_host_fullscreen_exit_request(tab_id: c_int) callconv(.c) c_int { return if_input_fullscreen_exit_request(tab_id); }
pub fn if_host_fullscreen_take_pending(tab_id: c_int, out_element_id: ?*i64) callconv(.c) c_int { return if_input_fullscreen_take_pending(tab_id, out_element_id); }
pub fn if_host_fullscreen_element(tab_id: c_int) callconv(.c) i64 { return if_input_fullscreen_element(tab_id); }
pub fn if_host_fullscreen_clear_tab(tab_id: c_int) callconv(.c) void { if_input_fullscreen_clear_tab(tab_id); }
pub fn if_host_release_pointer_captures_for_tab(tab_id: c_int) callconv(.c) usize { return if_input_release_pointer_captures_for_tab(tab_id); }
pub fn if_host_mobile_settings_save(buf: ?[*]u8, cap: usize) callconv(.c) usize { return if_mobile_settings_save(buf, cap); }
pub fn if_host_mobile_settings_load(text: ?[*:0]const u8) callconv(.c) c_int { return if_mobile_settings_load(text); }
pub fn if_host_pointer_capture_count() callconv(.c) usize { return if_input_pointer_capture_count(); }
pub fn if_host_fullscreen_count() callconv(.c) usize { return if_input_fullscreen_count(); }
pub fn if_host_ime_committed_truncated(ime: ?*anyopaque) callconv(.c) c_int { return if (if_ime_committed_truncated(ime)) 1 else 0; }
pub fn if_host_ime_composition_truncated(ime: ?*anyopaque) callconv(.c) c_int { return if (if_ime_composition_truncated(ime)) 1 else 0; }
pub fn if_host_render_set_budget_bytes(bytes: usize) callconv(.c) usize { return if_render_set_budget_bytes(bytes); }
pub fn if_host_render_set_memory_profile(profile: c_int) callconv(.c) c_int { return if_render_set_memory_profile(profile); }
pub fn if_host_render_budget_bytes() callconv(.c) usize { return if_render_budget_bytes(); }
pub fn if_host_compositor_set_group_budget(comp: ?*anyopaque, bytes: usize) callconv(.c) usize { return if_compositor_set_group_budget(comp, bytes); }
pub fn if_host_compositor_group_budget(comp: ?*const anyopaque) callconv(.c) usize { return if_compositor_group_budget(comp); }
pub fn if_host_render_set_budget_for_framebuffer(width: c_int, height: c_int) callconv(.c) usize { return if_render_set_budget_for_framebuffer(width, height); }
pub fn if_host_ime_candidates_truncated(candidates: ?*anyopaque) callconv(.c) c_int { return if (if_ime_candidates_truncated(candidates)) 1 else 0; }
