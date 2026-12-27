const std = @import("std");
const c = @import("../ffi/c.zig");
const client = @import("client.zig");

pub fn getAll(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    client.request(allocator, settings, "GET", "/proxies", null, cb, user_data);
}

pub fn select(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    group_name: []const u8,
    proxy_name: []const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const enc_group = client.urlEncode(allocator, group_name) catch return;
    defer allocator.free(enc_group);
    const path = std.fmt.allocPrint(allocator, "/proxies/{s}", .{enc_group}) catch return;
    defer allocator.free(path);

    const payload = struct { name: []const u8 }{ .name = proxy_name };
    const body = std.json.Stringify.valueAlloc(allocator, payload, .{}) catch return;
    defer allocator.free(body);

    client.request(allocator, settings, "PUT", path, body, cb, user_data);
}

pub fn testGroupDelay(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    group_name: []const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const enc = client.urlEncode(allocator, group_name) catch return;
    defer allocator.free(enc);
    const path = std.fmt.allocPrint(
        allocator,
        "/group/{s}/delay?timeout=5000&url=http://www.gstatic.com/generate_204",
        .{enc},
    ) catch return;
    defer allocator.free(path);
    client.request(allocator, settings, "GET", path, null, cb, user_data);
}
