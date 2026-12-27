const std = @import("std");
const c = @import("../ffi/c.zig");
const client = @import("client.zig");

pub fn patchMode(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    mode: []const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const body = std.fmt.allocPrint(allocator, "{{\"mode\":\"{s}\"}}", .{mode}) catch return;
    defer allocator.free(body);
    client.request(allocator, settings, "PATCH", "/configs", body, cb, user_data);
}
