const std = @import("std");
const c = @import("../../../ffi/c.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildTab(app: *App) *anyopaque {
    const logs_box = c.zl_box_new(1, 8);
    const logs_bar = c.zl_box_new(0, 8);
    const levels = [_][*:0]const u8{ "全部级别", "Debug", "Info", "Warning", "Error" };
    const dd = c.zl_dropdown_new(&levels, @intCast(levels.len));
    app.logs_level_dd = dd;
    const pause_btn = c.zl_toggle_new_label("暂停");
    c.zl_toggle_connect_toggled(pause_btn, onPauseLogs, app);
    const clear_btn = c.zl_button_new_label("清空");
    c.zl_button_connect_clicked(clear_btn, onClearLogs, app);

    c.zl_box_append(logs_bar, dd);
    c.zl_box_append(logs_bar, pause_btn);
    c.zl_box_append(logs_bar, clear_btn);
    c.zl_box_append(logs_box, logs_bar);

    const logs_sc = c.zl_scrolled_new();
    c.zl_scrolled_set_vexpand(logs_sc, 1);
    const logs_tv = c.zl_text_view_new(0, 1);
    c.zl_widget_add_css_class(logs_tv, "log-view");
    c.zl_scrolled_set_child(logs_sc, logs_tv);
    app.logs_view = logs_tv;
    app.logs_scrolled = logs_sc;
    c.zl_box_append(logs_box, logs_sc);

    return logs_box;
}

fn onPauseLogs(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    app.logs_paused = c.zl_toggle_get_active(w.?) != 0;
}

fn onClearLogs(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.logs_view) |tv| c.zl_text_view_set_text(tv, "");
}
