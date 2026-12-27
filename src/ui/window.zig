const std = @import("std");
const c = @import("../ffi/c.zig");
const app_mod = @import("../app.zig");
const theme = @import("theme.zig");
const sidebar = @import("sidebar/panel.zig");
const proxies_page = @import("pages/proxies/page.zig");
const profiles_page = @import("pages/profiles/page.zig");
const connections_page = @import("pages/connections/page.zig");
const logs_rules_page = @import("pages/logs_rules/page.zig");
const settings_page = @import("pages/settings/page.zig");

const App = app_mod.App;

pub fn loadCss() void {
    theme.loadCss();
}

pub fn buildWindow(app: *App) void {
    const win = c.zl_window_new(app.gtk_app.?, "zlash", 1040, 700, onCloseRequest, app);
    app.win = win;

    const toast_overlay = c.zl_toast_overlay_new();
    app.toast_overlay = toast_overlay;

    const split = c.zl_split_view_new();
    c.zl_split_view_set_min_sidebar_width(split, 200);
    c.zl_split_view_set_max_sidebar_width(split, 240);

    c.zl_split_view_set_sidebar(split, sidebar.buildSidebar(app, onNavSelected));

    const content_tv = c.zl_toolbar_view_new();
    const content_hb = c.zl_header_bar_new();
    const title_w = c.zl_window_title_new("代理节点", "原生 GTK4 / Libadwaita");
    app.subtitle_widget = title_w;
    c.zl_header_bar_set_title_widget(content_hb, title_w);
    c.zl_toolbar_view_add_top_bar(content_tv, content_hb);

    const stack = c.zl_view_stack_new();
    c.zl_view_stack_add_named(stack, proxies_page.buildPage(app), "proxies");
    c.zl_view_stack_add_named(stack, profiles_page.buildPage(app), "profiles");
    c.zl_view_stack_add_named(stack, connections_page.buildPage(app), "connections");
    c.zl_view_stack_add_named(stack, logs_rules_page.buildPage(app), "logs_rules");
    c.zl_view_stack_add_named(stack, settings_page.buildPage(app), "settings");
    app.stack = stack;

    c.zl_toolbar_view_set_content(content_tv, stack);
    c.zl_split_view_set_content(split, content_tv);

    c.zl_toast_overlay_set_child(toast_overlay, split);
    c.zl_window_set_content(win, toast_overlay);

    if (app.sidebar_nav) |nav| c.zl_listbox_select_index(nav, 0);
    app.updateStatusViews();
}

fn onNavSelected(idx: c_int, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    const stack = app.stack orelse return;
    switch (idx) {
        0 => {
            c.zl_view_stack_set_visible(stack, "proxies");
            if (app.subtitle_widget) |wt| c.zl_window_title_set_subtitle(wt, "代理节点与测速");
            proxies_page.refresh(app);
        },
        1 => {
            c.zl_view_stack_set_visible(stack, "profiles");
            if (app.subtitle_widget) |wt| c.zl_window_title_set_subtitle(wt, "订阅管理与 Merge 覆写");
            profiles_page.render(app);
        },
        2 => {
            c.zl_view_stack_set_visible(stack, "connections");
            if (app.subtitle_widget) |wt| c.zl_window_title_set_subtitle(wt, "实时流量与连接列表");
            connections_page.render(app);
        },
        3 => {
            c.zl_view_stack_set_visible(stack, "logs_rules");
            if (app.subtitle_widget) |wt| c.zl_window_title_set_subtitle(wt, "实时日志与分流规则");
        },
        4 => {
            c.zl_view_stack_set_visible(stack, "settings");
            if (app.subtitle_widget) |wt| c.zl_window_title_set_subtitle(wt, "系统代理、TUN 与内核设置");
            app.updateStatusViews();
        },
        else => {},
    }
}

fn onCloseRequest(data: ?*anyopaque) callconv(.c) c_int {
    const app: *App = @ptrCast(@alignCast(data.?));
    app.stopStreams();
    app.win = null;
    return 0; // zlash-ui exits cleanly; zlashd stays resident in tray
}

pub fn refreshAll(app: *App) void {
    proxies_page.refresh(app);
    profiles_page.render(app);
    connections_page.render(app);
    app.updateStatusViews();
}

pub fn updateSidebarStatus(app: *App, running: bool) void {
    sidebar.updateStatus(app, running);
}

pub fn syncModeButtons(app: *App) void {
    proxies_page.syncModeButtons(app);
}

pub fn renderConnections(app: *App) void {
    connections_page.render(app);
}
