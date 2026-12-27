pub const ZlChild = opaque {};
pub const ZlWs = opaque {};

pub const TimerCb = *const fn (user_data: ?*anyopaque) callconv(.c) c_int;
pub const HttpCb = *const fn (
    status_code: c_int,
    body: ?[*]const u8,
    body_len: usize,
    err_msg: ?[*:0]const u8,
    user_data: ?*anyopaque,
) callconv(.c) void;
pub const WsMsgCb = *const fn (text: [*]const u8, len: usize, user_data: ?*anyopaque) callconv(.c) void;
pub const WsCloseCb = *const fn (user_data: ?*anyopaque) callconv(.c) void;
pub const TrayCb = *const fn (action_id: c_int, user_data: ?*anyopaque) callconv(.c) void;

pub const AppActivateCb = *const fn (user_data: ?*anyopaque) callconv(.c) void;
pub const WindowCloseCb = *const fn (user_data: ?*anyopaque) callconv(.c) c_int;
pub const WidgetCb = *const fn (widget: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;
pub const DestroyCb = *const fn (user_data: ?*anyopaque) callconv(.c) void;
pub const IntCb = *const fn (value: c_int, user_data: ?*anyopaque) callconv(.c) void;
pub const DialogSubmitCb = *const fn (
    text1: ?[*:0]const u8,
    text2: ?[*:0]const u8,
    user_data: ?*anyopaque,
) callconv(.c) void;
pub const EditorSaveCb = *const fn (text: ?[*:0]const u8, user_data: ?*anyopaque) callconv(.c) void;
pub const DrawCb = *const fn (cr: ?*anyopaque, width: c_int, height: c_int, user_data: ?*anyopaque) callconv(.c) void;

pub const TRAY_TOGGLE_WINDOW: c_int = 1;
pub const TRAY_MODE_RULE: c_int = 10;
pub const TRAY_MODE_GLOBAL: c_int = 11;
pub const TRAY_MODE_DIRECT: c_int = 12;
pub const TRAY_TOGGLE_SYSPROXY: c_int = 20;
pub const TRAY_TOGGLE_TUN: c_int = 21;
pub const TRAY_RESTART_CORE: c_int = 30;
pub const TRAY_QUIT: c_int = 40;

pub const ALIGN_FILL: c_int = 0;
pub const ALIGN_START: c_int = 1;
pub const ALIGN_END: c_int = 2;
pub const ALIGN_CENTER: c_int = 3;

pub const ELLIPSIZE_NONE: c_int = 0;
pub const ELLIPSIZE_END: c_int = 3;

pub const SELECTION_NONE: c_int = 0;
pub const SELECTION_SINGLE: c_int = 1;

// GLib / File / Process / Timer
pub extern fn zl_get_home_dir() [*:0]const u8;
pub extern fn zl_mkdir_p(path: [*:0]const u8) c_int;
pub extern fn zl_file_exists(path: [*:0]const u8) c_int;
pub extern fn zl_file_read(path: [*:0]const u8, len_out: ?*usize) ?[*]u8;
pub extern fn zl_file_write(path: [*:0]const u8, data: [*]const u8, len: usize) c_int;
pub extern fn zl_file_remove(path: [*:0]const u8) c_int;
pub extern fn zl_symlink_if_missing(target: [*:0]const u8, link_path: [*:0]const u8) c_int;
pub extern fn zl_free(ptr: ?*anyopaque) void;

pub extern fn zl_timeout_add(interval_ms: u32, cb: TimerCb, user_data: ?*anyopaque) u32;
pub extern fn zl_idle_add(cb: TimerCb, user_data: ?*anyopaque) u32;
pub extern fn zl_source_remove(source_id: u32) void;

pub extern fn zl_spawn_child(argv: [*:null]const ?[*:0]const u8, cwd: ?[*:0]const u8) ?*ZlChild;
pub extern fn zl_child_is_alive(child: ?*ZlChild) c_int;
pub extern fn zl_child_stop(child: ?*ZlChild) void;
pub extern fn zl_child_free(child: ?*ZlChild) void;
pub extern fn zl_run_sync(
    argv: [*:null]const ?[*:0]const u8,
    stdout_out: ?*?[*:0]u8,
    stderr_out: ?*?[*:0]u8,
) c_int;

// libfyaml YAML merge
pub extern fn zl_yaml_merge_to_file(
    base_path: ?[*:0]const u8,
    override_path: ?[*:0]const u8,
    runtime_override_yaml: ?[*:0]const u8,
    out_path: [*:0]const u8,
    err_out: ?*?[*:0]u8,
) c_int;
pub extern fn zl_yaml_validate_string(yaml: [*]const u8, len: usize) c_int;

// libsoup-3.0 HTTP & WebSocket
pub extern fn zl_http_init() void;
pub extern fn zl_http_cleanup() void;
pub extern fn zl_http_request(
    method: [*:0]const u8,
    url: [*:0]const u8,
    auth_bearer: ?[*:0]const u8,
    user_agent: ?[*:0]const u8,
    body: ?[*]const u8,
    body_len: usize,
    cb: HttpCb,
    user_data: ?*anyopaque,
) void;
pub extern fn zl_ws_connect(
    url: [*:0]const u8,
    auth_bearer: ?[*:0]const u8,
    on_msg: WsMsgCb,
    on_close: WsCloseCb,
    user_data: ?*anyopaque,
) ?*ZlWs;
pub extern fn zl_ws_close(ws: ?*ZlWs) void;

// GDBus Tray
pub extern fn zl_tray_init(cb: TrayCb, user_data: ?*anyopaque) void;
pub extern fn zl_tray_update(mode: [*:0]const u8, sys_proxy: c_int, tun: c_int, core_running: c_int) void;
pub extern fn zl_tray_cleanup() void;

// Headless MainLoop, Env, Path & Daemon IPC
pub const DaemonCmdCb = *const fn (cmd: [*:0]const u8, arg: [*:0]const u8, user_data: ?*anyopaque) callconv(.c) c_int;
pub const DaemonStatusCb = *const fn (
    core_running: *c_int,
    mode_buf: [*]u8,
    mode_buf_len: usize,
    sys_proxy: *c_int,
    tun: *c_int,
    user_data: ?*anyopaque,
) callconv(.c) void;

pub extern fn zl_main_loop_run() void;
pub extern fn zl_main_loop_quit() void;
pub extern fn zl_setenv_default(name: [*:0]const u8, value: [*:0]const u8) void;
pub extern fn zl_get_self_dir() ?[*:0]u8;

pub extern fn zl_daemon_ipc_start(cmd_cb: DaemonCmdCb, status_cb: DaemonStatusCb, user_data: ?*anyopaque) c_int;
pub extern fn zl_daemon_ipc_stop() void;
pub extern fn zl_daemon_ipc_call(cmd: [*:0]const u8, arg: [*:0]const u8) c_int;
pub extern fn zl_daemon_ipc_get_status(
    core_running: *c_int,
    mode_buf: [*]u8,
    mode_buf_len: usize,
    sys_proxy: *c_int,
    tun: *c_int,
) c_int;

// GTK4 / Libadwaita / Cairo
pub extern fn zl_app_new(app_id: [*:0]const u8, on_activate: AppActivateCb, user_data: ?*anyopaque) ?*anyopaque;
pub extern fn zl_app_run(app: *anyopaque, argc: c_int, argv: ?[*][*:0]u8) c_int;
pub extern fn zl_app_hold(app: *anyopaque) void;
pub extern fn zl_app_release(app: *anyopaque) void;
pub extern fn zl_app_quit(app: *anyopaque) void;
pub extern fn zl_load_css(css: [*:0]const u8) void;

pub extern fn zl_window_new(
    app: *anyopaque,
    title: [*:0]const u8,
    width: c_int,
    height: c_int,
    on_close: ?WindowCloseCb,
    user_data: ?*anyopaque,
) *anyopaque;
pub extern fn zl_window_set_content(win: *anyopaque, child: *anyopaque) void;
pub extern fn zl_window_present(win: *anyopaque) void;
pub extern fn zl_window_destroy(win: *anyopaque) void;
pub extern fn zl_window_is_visible(win: *anyopaque) c_int;

pub extern fn zl_toast_overlay_new() *anyopaque;
pub extern fn zl_toast_overlay_set_child(overlay: *anyopaque, child: *anyopaque) void;
pub extern fn zl_toast_overlay_show(overlay: *anyopaque, msg: [*:0]const u8, timeout_sec: c_int) void;

pub extern fn zl_split_view_new() *anyopaque;
pub extern fn zl_split_view_set_sidebar(split: *anyopaque, sidebar: *anyopaque) void;
pub extern fn zl_split_view_set_content(split: *anyopaque, content: *anyopaque) void;
pub extern fn zl_split_view_set_min_sidebar_width(split: *anyopaque, w: f64) void;
pub extern fn zl_split_view_set_max_sidebar_width(split: *anyopaque, w: f64) void;

pub extern fn zl_toolbar_view_new() *anyopaque;
pub extern fn zl_toolbar_view_add_top_bar(tv: *anyopaque, bar: *anyopaque) void;
pub extern fn zl_toolbar_view_set_content(tv: *anyopaque, content: *anyopaque) void;

pub extern fn zl_header_bar_new() *anyopaque;
pub extern fn zl_header_bar_set_title_widget(hb: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_header_bar_pack_start(hb: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_header_bar_pack_end(hb: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_window_title_new(title: [*:0]const u8, subtitle: ?[*:0]const u8) *anyopaque;
pub extern fn zl_window_title_set_subtitle(wt: *anyopaque, subtitle: ?[*:0]const u8) void;

pub extern fn zl_view_stack_new() *anyopaque;
pub extern fn zl_view_stack_add_named(stack: *anyopaque, child: *anyopaque, name: [*:0]const u8) void;
pub extern fn zl_view_stack_set_visible(stack: *anyopaque, name: [*:0]const u8) void;

pub extern fn zl_box_new(vertical: c_int, spacing: c_int) *anyopaque;
pub extern fn zl_box_append(box: *anyopaque, child: *anyopaque) void;
pub extern fn zl_box_remove_all(box: *anyopaque) void;

pub extern fn zl_scrolled_new() *anyopaque;
pub extern fn zl_scrolled_set_child(sc: *anyopaque, child: *anyopaque) void;
pub extern fn zl_scrolled_set_vexpand(sc: *anyopaque, expand: c_int) void;
pub extern fn zl_scrolled_scroll_bottom(sc: *anyopaque) void;

pub extern fn zl_clamp_new(max_size: c_int) *anyopaque;
pub extern fn zl_clamp_set_child(clamp: *anyopaque, child: *anyopaque) void;

pub extern fn zl_listbox_new() *anyopaque;
pub extern fn zl_listbox_append(lb: *anyopaque, row: *anyopaque) void;
pub extern fn zl_listbox_remove_all(lb: *anyopaque) void;
pub extern fn zl_listbox_set_selection_mode(lb: *anyopaque, mode: c_int) void;
pub extern fn zl_listbox_select_index(lb: *anyopaque, idx: c_int) void;
pub extern fn zl_listbox_connect_row_selected(lb: *anyopaque, cb: IntCb, user_data: ?*anyopaque) void;

pub extern fn zl_flowbox_new(min_children: c_int, max_children: c_int, col_spacing: c_int, row_spacing: c_int) *anyopaque;
pub extern fn zl_flowbox_insert(fb: *anyopaque, child: *anyopaque, pos: c_int) void;
pub extern fn zl_flowbox_set_homogeneous(fb: *anyopaque, homo: c_int) void;

pub extern fn zl_label_new(text: [*:0]const u8) *anyopaque;
pub extern fn zl_label_set_text(label: *anyopaque, text: [*:0]const u8) void;
pub extern fn zl_label_set_xalign(label: *anyopaque, xalign: f32) void;
pub extern fn zl_label_set_ellipsize(label: *anyopaque, ellipsize: c_int) void;
pub extern fn zl_label_set_wrap(label: *anyopaque, wrap: c_int) void;
pub extern fn zl_label_set_selectable(label: *anyopaque, selectable: c_int) void;
pub extern fn zl_label_set_max_width_chars(label: *anyopaque, chars: c_int) void;

pub extern fn zl_image_new_icon(icon_name: [*:0]const u8) *anyopaque;

pub extern fn zl_button_new_label(label: [*:0]const u8) *anyopaque;
pub extern fn zl_button_new_icon(icon_name: [*:0]const u8, tooltip: ?[*:0]const u8) *anyopaque;
pub extern fn zl_button_connect_clicked(btn: *anyopaque, cb: WidgetCb, user_data: ?*anyopaque) void;
pub extern fn zl_button_connect_clicked_owned(btn: *anyopaque, cb: WidgetCb, user_data: ?*anyopaque, destroy_cb: ?DestroyCb) void;
pub extern fn zl_button_set_label(btn: *anyopaque, label: [*:0]const u8) void;

pub extern fn zl_toggle_new_label(label: [*:0]const u8) *anyopaque;
pub extern fn zl_toggle_set_active(btn: *anyopaque, active: c_int) void;
pub extern fn zl_toggle_get_active(btn: *anyopaque) c_int;
pub extern fn zl_toggle_set_group(btn: *anyopaque, group_leader: *anyopaque) void;
pub extern fn zl_toggle_connect_toggled(btn: *anyopaque, cb: WidgetCb, user_data: ?*anyopaque) void;

pub extern fn zl_search_entry_new(placeholder: ?[*:0]const u8) *anyopaque;
pub extern fn zl_search_entry_get_text(entry: *anyopaque) [*:0]const u8;
pub extern fn zl_search_entry_connect_changed(entry: *anyopaque, cb: WidgetCb, user_data: ?*anyopaque) void;

pub extern fn zl_dropdown_new(items: [*]const [*:0]const u8, count: c_int) *anyopaque;
pub extern fn zl_dropdown_get_selected(dd: *anyopaque) c_int;
pub extern fn zl_dropdown_set_selected(dd: *anyopaque, idx: c_int) void;
pub extern fn zl_dropdown_connect_changed(dd: *anyopaque, cb: IntCb, user_data: ?*anyopaque) void;

pub extern fn zl_text_view_new(editable: c_int, monospace: c_int) *anyopaque;
pub extern fn zl_text_view_set_text(tv: *anyopaque, text: [*:0]const u8) void;
pub extern fn zl_text_view_get_text(tv: *anyopaque) ?[*:0]u8;
pub extern fn zl_text_view_append_line(tv: *anyopaque, line: [*:0]const u8, max_lines: c_int) void;

pub extern fn zl_drawing_area_new(height: c_int, draw_cb: DrawCb, user_data: ?*anyopaque) *anyopaque;
pub extern fn zl_widget_queue_draw(widget: *anyopaque) void;

pub extern fn zl_prefs_page_new() *anyopaque;
pub extern fn zl_prefs_page_add(page: *anyopaque, group: *anyopaque) void;
pub extern fn zl_prefs_group_new(title: ?[*:0]const u8, description: ?[*:0]const u8) *anyopaque;
pub extern fn zl_prefs_group_add(group: *anyopaque, row: *anyopaque) void;
pub extern fn zl_prefs_group_set_header_suffix(group: *anyopaque, widget: *anyopaque) void;

pub extern fn zl_action_row_new(title: ?[*:0]const u8, subtitle: ?[*:0]const u8) *anyopaque;
pub extern fn zl_action_row_add_prefix(row: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_action_row_add_suffix(row: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_action_row_set_subtitle(row: *anyopaque, subtitle: ?[*:0]const u8) void;
pub extern fn zl_action_row_set_activatable_widget(row: *anyopaque, widget: *anyopaque) void;

pub extern fn zl_expander_row_new(title: ?[*:0]const u8, subtitle: ?[*:0]const u8) *anyopaque;
pub extern fn zl_expander_row_add_row(row: *anyopaque, child: *anyopaque) void;
pub extern fn zl_expander_row_add_suffix(row: *anyopaque, widget: *anyopaque) void;
pub extern fn zl_expander_row_set_expanded(row: *anyopaque, expanded: c_int) void;

pub extern fn zl_switch_row_new(title: ?[*:0]const u8, subtitle: ?[*:0]const u8) *anyopaque;
pub extern fn zl_switch_row_set_active(row: *anyopaque, active: c_int) void;
pub extern fn zl_switch_row_get_active(row: *anyopaque) c_int;
pub extern fn zl_switch_row_connect_notify(row: *anyopaque, cb: IntCb, user_data: ?*anyopaque) void;

pub extern fn zl_entry_row_new(title: ?[*:0]const u8) *anyopaque;
pub extern fn zl_entry_row_set_text(row: *anyopaque, text: [*:0]const u8) void;
pub extern fn zl_entry_row_get_text(row: *anyopaque) [*:0]const u8;

pub extern fn zl_spin_row_new(title: ?[*:0]const u8, min_val: f64, max_val: f64, step: f64) *anyopaque;
pub extern fn zl_spin_row_set_value(row: *anyopaque, val: f64) void;
pub extern fn zl_spin_row_get_value(row: *anyopaque) f64;

pub extern fn zl_widget_add_css_class(widget: *anyopaque, cls: [*:0]const u8) void;
pub extern fn zl_widget_remove_css_class(widget: *anyopaque, cls: [*:0]const u8) void;
pub extern fn zl_widget_set_hexpand(widget: *anyopaque, expand: c_int) void;
pub extern fn zl_widget_set_vexpand(widget: *anyopaque, expand: c_int) void;
pub extern fn zl_widget_set_halign(widget: *anyopaque, align_mode: c_int) void;
pub extern fn zl_widget_set_valign(widget: *anyopaque, align_mode: c_int) void;
pub extern fn zl_widget_set_margin(widget: *anyopaque, top: c_int, bottom: c_int, start: c_int, end: c_int) void;
pub extern fn zl_widget_set_size_request(widget: *anyopaque, width: c_int, height: c_int) void;
pub extern fn zl_widget_set_sensitive(widget: *anyopaque, sensitive: c_int) void;
pub extern fn zl_widget_set_visible(widget: *anyopaque, visible: c_int) void;
pub extern fn zl_widget_set_tooltip(widget: *anyopaque, tooltip: ?[*:0]const u8) void;

pub extern fn zl_show_add_profile_dialog(parent_win: ?*anyopaque, on_submit: DialogSubmitCb, user_data: ?*anyopaque) void;
pub extern fn zl_show_editor_dialog(
    parent_win: ?*anyopaque,
    title: [*:0]const u8,
    initial_text: ?[*:0]const u8,
    on_save: EditorSaveCb,
    user_data: ?*anyopaque,
) void;

pub extern fn zl_cairo_draw_traffic_graph(
    cr: *anyopaque,
    width: c_int,
    height: c_int,
    up_samples: [*]const u64,
    down_samples: [*]const u64,
    count: c_int,
) void;
