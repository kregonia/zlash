const std = @import("std");
const c = @import("../ffi/c.zig");

pub fn download(
    allocator: std.mem.Allocator,
    url: []const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const url_z = std.fmt.allocPrintSentinel(allocator, "{s}", .{url}, 0) catch return;
    defer allocator.free(url_z);
    c.zl_http_request("GET", url_z.ptr, null, "clash-verge/v2.6.0", null, 0, cb, user_data);
}
