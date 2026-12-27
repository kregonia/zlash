const std = @import("std");
const c = @import("../ffi/c.zig");
const client = @import("client.zig");

pub fn closeOne(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    id: []const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const path = std.fmt.allocPrint(allocator, "/connections/{s}", .{id}) catch return;
    defer allocator.free(path);
    client.request(allocator, settings, "DELETE", path, null, cb, user_data);
}

pub fn closeAll(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    client.request(allocator, settings, "DELETE", "/connections", null, cb, user_data);
}
