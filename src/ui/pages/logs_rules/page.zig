const c = @import("../../../ffi/c.zig");
const logs_tab = @import("logs_tab.zig");
const rules_tab = @import("rules_tab.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildPage(app: *App) *anyopaque {
    const outer = c.zl_box_new(1, 10);
    c.zl_widget_set_margin(outer, 14, 14, 16, 16);

    const switch_box = c.zl_box_new(0, 0);
    c.zl_widget_add_css_class(switch_box, "linked");
    c.zl_widget_set_halign(switch_box, c.ALIGN_START);

    const btn_logs = c.zl_toggle_new_label("实时日志");
    const btn_rules = c.zl_toggle_new_label("分流规则");
    c.zl_toggle_set_group(btn_rules, btn_logs);
    c.zl_toggle_set_active(btn_logs, 1);
    c.zl_toggle_connect_toggled(btn_logs, onShowLogs, app);
    c.zl_toggle_connect_toggled(btn_rules, onShowRules, app);
    c.zl_box_append(switch_box, btn_logs);
    c.zl_box_append(switch_box, btn_rules);
    c.zl_box_append(outer, switch_box);

    const lr_stack = c.zl_view_stack_new();
    c.zl_widget_set_vexpand(lr_stack, 1);
    app.lr_stack = lr_stack;

    c.zl_view_stack_add_named(lr_stack, logs_tab.buildTab(app), "logs");
    c.zl_view_stack_add_named(lr_stack, rules_tab.buildTab(app), "rules");
    c.zl_view_stack_set_visible(lr_stack, "logs");

    c.zl_box_append(outer, lr_stack);
    return outer;
}

fn onShowLogs(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (c.zl_toggle_get_active(w.?) == 0) return;
    if (app.lr_stack) |st| c.zl_view_stack_set_visible(st, "logs");
}

fn onShowRules(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (c.zl_toggle_get_active(w.?) == 0) return;
    if (app.lr_stack) |st| c.zl_view_stack_set_visible(st, "rules");
    if (app.cached_rules_json == null) rules_tab.refresh(app);
}
