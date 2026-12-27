const std = @import("std");
const c = @import("../ffi/c.zig");
const client = @import("client.zig");

pub fn getAll(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    client.request(allocator, settings, "GET", "/rules", null, cb, user_data);
}
