const std = @import("std");
const c = @import("../../ffi/c.zig");
const app_mod = @import("../../app.zig");
const App = app_mod.App;

pub fn buildSidebar(app: *App, on_nav_selected: c.IntCb) *anyopaque {
    const sidebar_tv = c.zl_toolbar_view_new();
    const sidebar_hb = c.zl_header_bar_new();
    c.zl_header_bar_set_title_widget(sidebar_hb, c.zl_window_title_new("zlash", "Zig · Mihomo"));
    c.zl_toolbar_view_add_top_bar(sidebar_tv, sidebar_hb);

    const sidebar_box = c.zl_box_new(1, 8);
    c.zl_widget_set_margin(sidebar_box, 6, 12, 8, 8);

    const nav = c.zl_listbox_new();
    c.zl_widget_add_css_class(nav, "navigation-sidebar");
    c.zl_listbox_set_selection_mode(nav, c.SELECTION_SINGLE);
    c.zl_widget_set_vexpand(nav, 1);

    const nav_items = [_]struct { icon: [*:0]const u8, label: [*:0]const u8 }{
        .{ .icon = "network-workgroup-symbolic", .label = "代理节点" },
        .{ .icon = "folder-download-symbolic", .label = "订阅配置" },
        .{ .icon = "network-transmit-receive-symbolic", .label = "连接与流量" },
        .{ .icon = "utilities-terminal-symbolic", .label = "日志与规则" },
        .{ .icon = "preferences-system-symbolic", .label = "设置" },
    };
    for (nav_items) |item| {
        const row = c.zl_box_new(0, 10);
        c.zl_widget_set_margin(row, 8, 8, 8, 8);
        c.zl_box_append(row, c.zl_image_new_icon(item.icon));
        c.zl_box_append(row, c.zl_label_new(item.label));
        c.zl_listbox_append(nav, row);
    }
    c.zl_listbox_connect_row_selected(nav, on_nav_selected, app);
    c.zl_box_append(sidebar_box, nav);
    app.sidebar_nav = nav;

    // Bottom live status card
    const status_card = c.zl_box_new(1, 4);
    c.zl_widget_add_css_class(status_card, "sidebar-status-card");
    const st_lbl = c.zl_label_new("○ 内核已停止");
    c.zl_label_set_xalign(st_lbl, 0.0);
    const mode_lbl = c.zl_label_new("模式: Rule");
    c.zl_label_set_xalign(mode_lbl, 0.0);
    c.zl_widget_add_css_class(mode_lbl, "dim-label");
    c.zl_widget_add_css_class(mode_lbl, "caption");
    const spd_lbl = c.zl_label_new("↑ 0 B/s  ↓ 0 B/s");
    c.zl_label_set_xalign(spd_lbl, 0.0);
    c.zl_widget_add_css_class(spd_lbl, "caption");

    app.sidebar_status_label = st_lbl;
    app.sidebar_mode_label = mode_lbl;
    app.sidebar_speed_label = spd_lbl;

    c.zl_box_append(status_card, st_lbl);
    c.zl_box_append(status_card, mode_lbl);
    c.zl_box_append(status_card, spd_lbl);
    c.zl_box_append(sidebar_box, status_card);

    c.zl_toolbar_view_set_content(sidebar_tv, sidebar_box);
    return sidebar_tv;
}

pub fn updateStatus(app: *App, running: bool) void {
    if (app.sidebar_status_label) |lbl| {
        c.zl_label_set_text(lbl, if (running) "● 内核运行中" else "○ 内核已停止");
        if (running) {
            c.zl_widget_remove_css_class(lbl, "status-off");
            c.zl_widget_add_css_class(lbl, "status-on");
        } else {
            c.zl_widget_remove_css_class(lbl, "status-on");
            c.zl_widget_add_css_class(lbl, "status-off");
        }
    }
    if (app.sidebar_mode_label) |lbl| {
        const txt = if (std.mem.eql(u8, app.settings.mode, "global"))
            "模式: Global"
        else if (std.mem.eql(u8, app.settings.mode, "direct"))
            "模式: Direct"
        else
            "模式: Rule";
        c.zl_label_set_text(lbl, txt);
    }
}
