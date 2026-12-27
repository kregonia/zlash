const std = @import("std");
const c = @import("../ffi/c.zig");
const settings_mod = @import("../core/settings.zig");

pub const Settings = settings_mod.Settings;

pub fn urlEncode(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(allocator);

    const hex = "0123456789ABCDEF";
    for (input) |ch| {
        const safe = (ch >= 'a' and ch <= 'z') or
            (ch >= 'A' and ch <= 'Z') or
            (ch >= '0' and ch <= '9') or
            ch == '-' or ch == '_' or ch == '.' or ch == '~';
        if (safe) {
            try out.append(allocator, ch);
        } else {
            try out.append(allocator, '%');
            try out.append(allocator, hex[ch >> 4]);
            try out.append(allocator, hex[ch & 0x0F]);
        }
    }
    return out.toOwnedSlice(allocator);
}

pub fn buildBaseUrl(allocator: std.mem.Allocator, settings: *const Settings, path: []const u8) ![:0]u8 {
    return std.fmt.allocPrintSentinel(
        allocator,
        "http://127.0.0.1:{d}{s}",
        .{ settings.controller_port, path },
        0,
    );
}

pub fn buildWsUrl(allocator: std.mem.Allocator, settings: *const Settings, path: []const u8) ![:0]u8 {
    return std.fmt.allocPrintSentinel(
        allocator,
        "ws://127.0.0.1:{d}{s}",
        .{ settings.controller_port, path },
        0,
    );
}

pub fn secretZ(allocator: std.mem.Allocator, settings: *const Settings) !?[:0]u8 {
    if (settings.secret.len == 0) return null;
    return try std.fmt.allocPrintSentinel(allocator, "{s}", .{settings.secret}, 0);
}

pub fn request(
    allocator: std.mem.Allocator,
    settings: *const Settings,
    method: [:0]const u8,
    path: []const u8,
    body: ?[]const u8,
    cb: c.HttpCb,
    user_data: ?*anyopaque,
) void {
    const url = buildBaseUrl(allocator, settings, path) catch return;
    defer allocator.free(url);
    const sec = secretZ(allocator, settings) catch return;
    defer if (sec) |s| allocator.free(s);

    c.zl_http_request(
        method.ptr,
        url.ptr,
        if (sec) |s| s.ptr else null,
        null,
        if (body) |b| b.ptr else null,
        if (body) |b| b.len else 0,
        cb,
        user_data,
    );
}
