const std = @import("std");
const c = @import("../../../ffi/c.zig");
const format = @import("../../../core/format.zig");
const api_conns = @import("../../../api/connections.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildPage(app: *App) *anyopaque {
    const outer = c.zl_box_new(1, 10);
    c.zl_widget_set_margin(outer, 14, 14, 16, 16);

    const card = c.zl_box_new(1, 8);
    c.zl_widget_add_css_class(card, "card");
    c.zl_widget_set_margin(card, 0, 4, 0, 0);

    const stats_row = c.zl_box_new(0, 18);
    c.zl_widget_set_margin(stats_row, 12, 0, 14, 14);

    const up_lbl = c.zl_label_new("↑ 0 B/s");
    c.zl_widget_add_css_class(up_lbl, "speed-up");
    const dn_lbl = c.zl_label_new("↓ 0 B/s");
    c.zl_widget_add_css_class(dn_lbl, "speed-down");
    const total_lbl = c.zl_label_new("总上传 0 B  ·  总下载 0 B");
    c.zl_widget_add_css_class(total_lbl, "dim-label");
    c.zl_widget_set_hexpand(total_lbl, 1);
    c.zl_label_set_xalign(total_lbl, 1.0);
    const cnt_lbl = c.zl_label_new("0 个连接");
    c.zl_widget_add_css_class(cnt_lbl, "dim-label");

    app.conn_speed_up_label = up_lbl;
    app.conn_speed_down_label = dn_lbl;
    app.conn_total_label = total_lbl;
    app.conn_count_label = cnt_lbl;

    c.zl_box_append(stats_row, up_lbl);
    c.zl_box_append(stats_row, dn_lbl);
    c.zl_box_append(stats_row, cnt_lbl);
    c.zl_box_append(stats_row, total_lbl);
    c.zl_box_append(card, stats_row);

    const graph = c.zl_drawing_area_new(130, onDrawGraph, app);
    c.zl_widget_set_margin(graph, 0, 8, 10, 10);
    app.conn_graph = graph;
    c.zl_box_append(card, graph);
    c.zl_box_append(outer, card);

    const bar = c.zl_box_new(0, 8);
    const search = c.zl_search_entry_new("筛选域名、IP 或策略...");
    c.zl_widget_set_hexpand(search, 1);
    c.zl_search_entry_connect_changed(search, onSearchChanged, app);
    app.conn_search = search;

    const close_all = c.zl_button_new_label("断开全部");
    c.zl_widget_add_css_class(close_all, "destructive-action");
    c.zl_button_connect_clicked(close_all, onCloseAllClicked, app);

    c.zl_box_append(bar, search);
    c.zl_box_append(bar, close_all);
    c.zl_box_append(outer, bar);

    const sc = c.zl_scrolled_new();
    c.zl_scrolled_set_vexpand(sc, 1);
    const list_box = c.zl_box_new(1, 6);
    app.conn_list_box = list_box;
    c.zl_scrolled_set_child(sc, list_box);
    c.zl_box_append(outer, sc);

    return outer;
}

fn onDrawGraph(cr: ?*anyopaque, width: c_int, height: c_int, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (cr) |ctx| {
        c.zl_cairo_draw_traffic_graph(
            ctx,
            width,
            height,
            &app.traffic_up,
            &app.traffic_down,
            app_mod.TRAFFIC_SAMPLES,
        );
    }
}

fn onSearchChanged(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    render(app);
}

fn onCloseAllClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    api_conns.closeAll(app.allocator, &app.settings, onCloseDone, app);
}

const CloseOneCtx = struct { app: *App, id: []u8 };

fn destroyCloseOneCtx(data: ?*anyopaque) callconv(.c) void {
    const ctx: *CloseOneCtx = @ptrCast(@alignCast(data orelse return));
    const alloc = ctx.app.allocator;
    alloc.free(ctx.id);
    alloc.destroy(ctx);
}

fn onCloseOneClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *CloseOneCtx = @ptrCast(@alignCast(data.?));
    api_conns.closeOne(ctx.app.allocator, &ctx.app.settings, ctx.id, onCloseDone, ctx.app);
}

fn onCloseDone(_: c_int, _: ?[*]const u8, _: usize, _: ?[*:0]const u8, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    app.toast("连接已断开");
}

pub fn render(app: *App) void {
    const list_box = app.conn_list_box orelse return;
    const json_bytes = app.cached_conns_json orelse return;

    const parsed = std.json.parseFromSlice(std.json.Value, app.allocator, json_bytes, .{}) catch return;
    defer parsed.deinit();
    if (parsed.value != .object) return;

    const up_total: u64 = if (parsed.value.object.get("uploadTotal")) |v| switch (v) {
        .integer => |i| if (i > 0) @intCast(i) else 0,
        else => 0,
    } else 0;
    const dn_total: u64 = if (parsed.value.object.get("downloadTotal")) |v| switch (v) {
        .integer => |i| if (i > 0) @intCast(i) else 0,
        else => 0,
    } else 0;

    if (app.conn_total_label) |lbl| {
        const u_s = format.formatBytes(app.allocator, up_total) catch return;
        defer app.allocator.free(u_s);
        const d_s = format.formatBytes(app.allocator, dn_total) catch return;
        defer app.allocator.free(d_s);
        const line = std.fmt.allocPrintSentinel(app.allocator, "总上传 {s}  ·  总下载 {s}", .{ u_s, d_s }, 0) catch return;
        defer app.allocator.free(line);
        c.zl_label_set_text(lbl, line.ptr);
    }

    const conns_v = parsed.value.object.get("connections") orelse return;
    if (conns_v != .array) return;

    if (app.conn_count_label) |lbl| {
        const line = std.fmt.allocPrintSentinel(app.allocator, "{d} 个连接", .{conns_v.array.items.len}, 0) catch return;
        defer app.allocator.free(line);
        c.zl_label_set_text(lbl, line.ptr);
    }

    const query = if (app.conn_search) |se| std.mem.span(c.zl_search_entry_get_text(se)) else "";

    c.zl_box_remove_all(list_box);
    const group = c.zl_prefs_group_new(null, null);
    var shown: usize = 0;

    for (conns_v.array.items) |cv| {
        if (shown >= 120) break;
        if (cv != .object) continue;

        const id = if (cv.object.get("id")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const meta = cv.object.get("metadata") orelse continue;
        if (meta != .object) continue;

        const host = if (meta.object.get("host")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const dest_ip = if (meta.object.get("destinationIP")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const port = if (meta.object.get("destinationPort")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";
        const target = if (host.len > 0) host else dest_ip;
        const rule = if (cv.object.get("rule")) |v| switch (v) {
            .string => |s| s,
            else => "",
        } else "";

        if (query.len > 0 and !format.containsInsensitive(target, query) and !format.containsInsensitive(rule, query)) {
            continue;
        }

        const up_b: u64 = if (cv.object.get("upload")) |v| switch (v) {
            .integer => |i| if (i > 0) @intCast(i) else 0,
            else => 0,
        } else 0;
        const dn_b: u64 = if (cv.object.get("download")) |v| switch (v) {
            .integer => |i| if (i > 0) @intCast(i) else 0,
            else => 0,
        } else 0;

        const u_s = format.formatBytes(app.allocator, up_b) catch continue;
        defer app.allocator.free(u_s);
        const d_s = format.formatBytes(app.allocator, dn_b) catch continue;
        defer app.allocator.free(d_s);

        const title = std.fmt.allocPrintSentinel(app.allocator, "{s}:{s}", .{ target, port }, 0) catch continue;
        defer app.allocator.free(title);
        const sub = std.fmt.allocPrintSentinel(app.allocator, "规则: {s}  ·  ↑ {s}  ↓ {s}", .{ rule, u_s, d_s }, 0) catch continue;
        defer app.allocator.free(sub);

        const row = c.zl_action_row_new(title.ptr, sub.ptr);
        const close_btn = c.zl_button_new_icon("window-close-symbolic", "断开此连接");
        c.zl_widget_set_valign(close_btn, c.ALIGN_CENTER);
        c.zl_widget_add_css_class(close_btn, "flat");
        const cctx = app.allocator.create(CloseOneCtx) catch continue;
        cctx.* = .{ .app = app, .id = app.allocator.dupe(u8, id) catch continue };
        c.zl_button_connect_clicked_owned(close_btn, onCloseOneClicked, cctx, destroyCloseOneCtx);
        c.zl_action_row_add_suffix(row, close_btn);

        c.zl_prefs_group_add(group, row);
        shown += 1;
    }

    c.zl_box_append(list_box, group);
}
