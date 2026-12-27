const std = @import("std");
const c = @import("../../../ffi/c.zig");
const api_proxies = @import("../../../api/proxies.zig");
const format = @import("../../../core/format.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildPage(app: *App) *anyopaque {
    const outer = c.zl_box_new(1, 10);
    c.zl_widget_set_margin(outer, 14, 14, 16, 16);

    const bar = c.zl_box_new(0, 10);
    const mode_box = c.zl_box_new(0, 0);
    c.zl_widget_add_css_class(mode_box, "linked");

    const btn_rule = c.zl_toggle_new_label("规则 Rule");
    const btn_global = c.zl_toggle_new_label("全局 Global");
    const btn_direct = c.zl_toggle_new_label("直连 Direct");
    c.zl_toggle_set_group(btn_global, btn_rule);
    c.zl_toggle_set_group(btn_direct, btn_rule);

    app.mode_btn_rule = btn_rule;
    app.mode_btn_global = btn_global;
    app.mode_btn_direct = btn_direct;
    syncModeButtons(app);

    c.zl_toggle_connect_toggled(btn_rule, onModeRule, app);
    c.zl_toggle_connect_toggled(btn_global, onModeGlobal, app);
    c.zl_toggle_connect_toggled(btn_direct, onModeDirect, app);

    c.zl_box_append(mode_box, btn_rule);
    c.zl_box_append(mode_box, btn_global);
    c.zl_box_append(mode_box, btn_direct);
    c.zl_box_append(bar, mode_box);

    const search = c.zl_search_entry_new("搜索节点或分组...");
    c.zl_widget_set_hexpand(search, 1);
    c.zl_search_entry_connect_changed(search, onSearchChanged, app);
    app.proxies_search = search;
    c.zl_box_append(bar, search);

    const refresh_btn = c.zl_button_new_icon("view-refresh-symbolic", "刷新代理列表");
    c.zl_button_connect_clicked(refresh_btn, onRefreshClicked, app);
    c.zl_box_append(bar, refresh_btn);

    c.zl_box_append(outer, bar);

    const sc = c.zl_scrolled_new();
    c.zl_scrolled_set_vexpand(sc, 1);
    const list_box = c.zl_box_new(1, 10);
    app.proxies_list_box = list_box;
    c.zl_scrolled_set_child(sc, list_box);
    c.zl_box_append(outer, sc);

    return outer;
}

pub fn syncModeButtons(app: *App) void {
    app.suppress_mode_signal = true;
    defer app.suppress_mode_signal = false;
    if (app.mode_btn_rule) |b| c.zl_toggle_set_active(b, if (std.mem.eql(u8, app.settings.mode, "rule")) 1 else 0);
    if (app.mode_btn_global) |b| c.zl_toggle_set_active(b, if (std.mem.eql(u8, app.settings.mode, "global")) 1 else 0);
    if (app.mode_btn_direct) |b| c.zl_toggle_set_active(b, if (std.mem.eql(u8, app.settings.mode, "direct")) 1 else 0);
}

pub fn refresh(app: *App) void {
    api_proxies.getAll(app.allocator, &app.settings, onProxiesResponse, app);
}

fn onModeRule(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.suppress_mode_signal or c.zl_toggle_get_active(w.?) == 0) return;
    app.setMode("rule");
}
fn onModeGlobal(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.suppress_mode_signal or c.zl_toggle_get_active(w.?) == 0) return;
    app.setMode("global");
}
fn onModeDirect(w: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.suppress_mode_signal or c.zl_toggle_get_active(w.?) == 0) return;
    app.setMode("direct");
}

fn onSearchChanged(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    render(app);
}

fn onRefreshClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    refresh(app);
}

fn onProxiesResponse(
    status: c_int,
    body: ?[*]const u8,
    body_len: usize,
    err_msg: ?[*:0]const u8,
    user_data: ?*anyopaque,
) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(user_data.?));
    if (err_msg != null or status < 200 or status >= 300 or body == null) return;
    if (app.cached_proxies_json) |old| app.allocator.free(old);
    app.cached_proxies_json = app.allocator.dupe(u8, body.?[0..body_len]) catch null;
    render(app);
}

const SelectCtx = struct {
    app: *App,
    group: []u8,
    node: []u8,
};

fn destroySelectCtx(data: ?*anyopaque) callconv(.c) void {
    const ctx: *SelectCtx = @ptrCast(@alignCast(data orelse return));
    const alloc = ctx.app.allocator;
    alloc.free(ctx.group);
    alloc.free(ctx.node);
    alloc.destroy(ctx);
}

fn onNodeClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *SelectCtx = @ptrCast(@alignCast(data.?));
    api_proxies.select(ctx.app.allocator, &ctx.app.settings, ctx.group, ctx.node, onSelectDone, ctx.app);
}

fn onSelectDone(status: c_int, _: ?[*]const u8, _: usize, _: ?[*:0]const u8, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (status >= 200 and status < 300) {
        refresh(app);
    } else {
        app.toast("切换节点失败");
    }
}

const DelayCtx = struct {
    app: *App,
    group: []u8,
};

fn destroyDelayCtx(data: ?*anyopaque) callconv(.c) void {
    const ctx: *DelayCtx = @ptrCast(@alignCast(data orelse return));
    const alloc = ctx.app.allocator;
    alloc.free(ctx.group);
    alloc.destroy(ctx);
}

fn onGroupDelayClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *DelayCtx = @ptrCast(@alignCast(data.?));
    ctx.app.toast("正在测速...");
    api_proxies.testGroupDelay(ctx.app.allocator, &ctx.app.settings, ctx.group, onDelayDone, ctx.app);
}

fn onDelayDone(_: c_int, _: ?[*]const u8, _: usize, _: ?[*:0]const u8, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    refresh(app);
    app.toast("测速完成");
}

fn isGroupType(t: []const u8) bool {
    return std.mem.eql(u8, t, "Selector") or
        std.mem.eql(u8, t, "URLTest") or
        std.mem.eql(u8, t, "Fallback") or
        std.mem.eql(u8, t, "LoadBalance");
}

fn getLastDelay(proxy_val: std.json.Value) ?i64 {
    if (proxy_val != .object) return null;
    const hist = proxy_val.object.get("history") orelse return null;
    if (hist != .array or hist.array.items.len == 0) return null;
    const last = hist.array.items[hist.array.items.len - 1];
    if (last != .object) return null;
    const d = last.object.get("delay") orelse return null;
    return switch (d) {
        .integer => |i| i,
        else => null,
    };
}

pub fn render(app: *App) void {
    const list_box = app.proxies_list_box orelse return;
    c.zl_box_remove_all(list_box);

    const json_bytes = app.cached_proxies_json orelse {
        const empty = c.zl_label_new("正在等待内核响应... 请确认 mihomo 已启动且端口可用。");
        c.zl_widget_add_css_class(empty, "dim-label");
        c.zl_widget_set_margin(empty, 36, 0, 0, 0);
        c.zl_box_append(list_box, empty);
        return;
    };

    const query: []const u8 = if (app.proxies_search) |se|
        std.mem.span(c.zl_search_entry_get_text(se))
    else
        "";

    const parsed = std.json.parseFromSlice(std.json.Value, app.allocator, json_bytes, .{}) catch return;
    defer parsed.deinit();

    if (parsed.value != .object) return;
    const proxies_v = parsed.value.object.get("proxies") orelse return;
    if (proxies_v != .object) return;
    const proxies_map = proxies_v.object;

    var rendered_groups: usize = 0;
    var it = proxies_map.iterator();
    while (it.next()) |entry| {
        const gname = entry.key_ptr.*;
        const gval = entry.value_ptr.*;
        if (gval != .object) continue;

        const gtype = if (gval.object.get("type")) |tv| switch (tv) {
            .string => |s| s,
            else => "",
        } else "";
        if (!isGroupType(gtype)) continue;

        const all_v = gval.object.get("all") orelse continue;
        if (all_v != .array or all_v.array.items.len == 0) continue;

        const now_name = if (gval.object.get("now")) |nv| switch (nv) {
            .string => |s| s,
            else => "",
        } else "";

        const group_matches = query.len == 0 or format.containsInsensitive(gname, query);
        var has_matching_node = group_matches;
        if (!has_matching_node) {
            for (all_v.array.items) |nv| {
                if (nv == .string and format.containsInsensitive(nv.string, query)) {
                    has_matching_node = true;
                    break;
                }
            }
        }
        if (!has_matching_node) continue;

        const gname_z = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{gname}, 0) catch continue;
        defer app.allocator.free(gname_z);
        const sub_z = std.fmt.allocPrintSentinel(app.allocator, "{s} · 当前: {s}", .{ gtype, now_name }, 0) catch continue;
        defer app.allocator.free(sub_z);

        const group_box = c.zl_prefs_group_new(null, null);
        const exp = c.zl_expander_row_new(gname_z.ptr, sub_z.ptr);
        c.zl_expander_row_set_expanded(exp, if (rendered_groups < 2 or query.len > 0) 1 else 0);

        const delay_btn = c.zl_button_new_label("测速");
        c.zl_widget_set_valign(delay_btn, c.ALIGN_CENTER);
        c.zl_widget_add_css_class(delay_btn, "flat");
        const dctx = app.allocator.create(DelayCtx) catch continue;
        dctx.* = .{ .app = app, .group = app.allocator.dupe(u8, gname) catch continue };
        c.zl_button_connect_clicked_owned(delay_btn, onGroupDelayClicked, dctx, destroyDelayCtx);
        c.zl_expander_row_add_suffix(exp, delay_btn);

        const fb = c.zl_flowbox_new(1, 5, 8, 8);
        c.zl_flowbox_set_homogeneous(fb, 1);
        c.zl_widget_set_margin(fb, 8, 10, 10, 10);

        for (all_v.array.items) |nv| {
            if (nv != .string) continue;
            const nname = nv.string;
            if (!group_matches and !format.containsInsensitive(nname, query)) continue;

            const is_active = std.mem.eql(u8, nname, now_name);
            var ntype: []const u8 = "";
            var delay: ?i64 = null;
            if (proxies_map.get(nname)) |node_obj| {
                if (node_obj == .object) {
                    if (node_obj.object.get("type")) |ntv| {
                        if (ntv == .string) ntype = ntv.string;
                    }
                    delay = getLastDelay(node_obj);
                }
            }

            const btn = c.zl_button_new_label("");
            c.zl_widget_add_css_class(btn, "node-card");
            if (is_active) c.zl_widget_add_css_class(btn, "node-active");

            var delay_buf: [32]u8 = undefined;
            const delay_str = if (delay) |d|
                if (d > 0) std.fmt.bufPrint(&delay_buf, "{d} ms", .{d}) catch "--" else "超时"
            else
                "--";

            const card_label = std.fmt.allocPrintSentinel(
                app.allocator,
                "{s}\n{s}  ·  {s}",
                .{ nname, ntype, delay_str },
                0,
            ) catch continue;
            defer app.allocator.free(card_label);
            c.zl_button_set_label(btn, card_label.ptr);
            c.zl_widget_set_size_request(btn, 180, 52);

            if (delay) |d| {
                if (d > 0 and d < 150) {
                    c.zl_widget_add_css_class(btn, "delay-fast");
                } else if (d >= 150 and d < 400) {
                    c.zl_widget_add_css_class(btn, "delay-mid");
                } else if (d >= 400 or d == 0) {
                    c.zl_widget_add_css_class(btn, "delay-slow");
                }
            }

            const sctx = app.allocator.create(SelectCtx) catch continue;
            sctx.* = .{
                .app = app,
                .group = app.allocator.dupe(u8, gname) catch continue,
                .node = app.allocator.dupe(u8, nname) catch continue,
            };
            c.zl_button_connect_clicked_owned(btn, onNodeClicked, sctx, destroySelectCtx);
            c.zl_flowbox_insert(fb, btn, -1);
        }

        c.zl_expander_row_add_row(exp, fb);
        c.zl_prefs_group_add(group_box, exp);
        c.zl_box_append(list_box, group_box);
        rendered_groups += 1;
    }

    if (rendered_groups == 0) {
        const empty = c.zl_label_new("没有找到匹配的代理分组或节点");
        c.zl_widget_add_css_class(empty, "dim-label");
        c.zl_widget_set_margin(empty, 36, 0, 0, 0);
        c.zl_box_append(list_box, empty);
    }
}
