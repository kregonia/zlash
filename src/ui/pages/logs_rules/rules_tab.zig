const std = @import("std");
const c = @import("../../../ffi/c.zig");
const api_rules = @import("../../../api/rules.zig");
const format = @import("../../../core/format.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildTab(app: *App) *anyopaque {
    const rules_box = c.zl_box_new(1, 8);
    const rules_bar = c.zl_box_new(0, 8);
    const rsearch = c.zl_search_entry_new("搜索规则 payload 或策略...");
    c.zl_widget_set_hexpand(rsearch, 1);
    c.zl_search_entry_connect_changed(rsearch, onRuleSearchChanged, app);
    app.rules_search = rsearch;

    const rcnt = c.zl_label_new("0 条");
    c.zl_widget_add_css_class(rcnt, "dim-label");
    app.rules_count_label = rcnt;

    const rref = c.zl_button_new_icon("view-refresh-symbolic", "刷新规则");
    c.zl_button_connect_clicked(rref, onRefreshRules, app);

    c.zl_box_append(rules_bar, rsearch);
    c.zl_box_append(rules_bar, rcnt);
    c.zl_box_append(rules_bar, rref);
    c.zl_box_append(rules_box, rules_bar);

    const rules_sc = c.zl_scrolled_new();
    c.zl_scrolled_set_vexpand(rules_sc, 1);
    const rules_list = c.zl_box_new(1, 4);
    app.rules_list_box = rules_list;
    c.zl_scrolled_set_child(rules_sc, rules_list);
    c.zl_box_append(rules_box, rules_sc);

    return rules_box;
}

pub fn refresh(app: *App) void {
    api_rules.getAll(app.allocator, &app.settings, onRulesResponse, app);
}

fn onRuleSearchChanged(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    render(app);
}

fn onRefreshRules(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    refresh(app);
}

fn onRulesResponse(
    status: c_int,
    body: ?[*]const u8,
    body_len: usize,
    err_msg: ?[*:0]const u8,
    user_data: ?*anyopaque,
) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(user_data.?));
    if (err_msg != null or status < 200 or status >= 300 or body == null) return;
    if (app.cached_rules_json) |old| app.allocator.free(old);
    app.cached_rules_json = app.allocator.dupe(u8, body.?[0..body_len]) catch null;
    render(app);
}

pub fn render(app: *App) void {
    const list_box = app.rules_list_box orelse return;
    const json_bytes = app.cached_rules_json orelse return;

    const parsed = std.json.parseFromSlice(std.json.Value, app.allocator, json_bytes, .{}) catch return;
    defer parsed.deinit();
    if (parsed.value != .object) return;
    const rules_v = parsed.value.object.get("rules") orelse return;
    if (rules_v != .array) return;

    if (app.rules_count_label) |lbl| {
        const txt = std.fmt.allocPrintSentinel(app.allocator, "{d} 条（最多显示 250 条）", .{rules_v.array.items.len}, 0) catch return;
        defer app.allocator.free(txt);
        c.zl_label_set_text(lbl, txt.ptr);
    }

    const query = if (app.rules_search) |se| std.mem.span(c.zl_search_entry_get_text(se)) else "";

    c.zl_box_remove_all(list_box);
    const group = c.zl_prefs_group_new(null, null);
    var shown: usize = 0;

    for (rules_v.array.items) |rv| {
        if (shown >= 250) break;
        if (rv != .object) continue;

        const rtype = if (rv.object.get("type")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const payload = if (rv.object.get("payload")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const proxy = if (rv.object.get("proxy")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";

        if (query.len > 0 and
            !format.containsInsensitive(rtype, query) and
            !format.containsInsensitive(payload, query) and
            !format.containsInsensitive(proxy, query))
        {
            continue;
        }

        const title = std.fmt.allocPrintSentinel(app.allocator, "{s}  →  {s}", .{ payload, proxy }, 0) catch continue;
        defer app.allocator.free(title);
        const sub = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{rtype}, 0) catch continue;
        defer app.allocator.free(sub);

        const row = c.zl_action_row_new(title.ptr, sub.ptr);
        c.zl_prefs_group_add(group, row);
        shown += 1;
    }
    c.zl_box_append(list_box, group);
}
