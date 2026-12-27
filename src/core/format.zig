const std = @import("std");

pub fn formatBytes(allocator: std.mem.Allocator, bytes: u64) ![:0]u8 {
    const f = @as(f64, @floatFromInt(bytes));
    if (bytes < 1024) {
        return std.fmt.allocPrintSentinel(allocator, "{d} B", .{bytes}, 0);
    } else if (bytes < 1024 * 1024) {
        return std.fmt.allocPrintSentinel(allocator, "{d:.1} KB", .{f / 1024.0}, 0);
    } else if (bytes < 1024 * 1024 * 1024) {
        return std.fmt.allocPrintSentinel(allocator, "{d:.1} MB", .{f / (1024.0 * 1024.0)}, 0);
    } else {
        return std.fmt.allocPrintSentinel(allocator, "{d:.2} GB", .{f / (1024.0 * 1024.0 * 1024.0)}, 0);
    }
}

pub fn formatSpeed(allocator: std.mem.Allocator, bytes_per_sec: u64) ![:0]u8 {
    const b = try formatBytes(allocator, bytes_per_sec);
    defer allocator.free(b);
    return std.fmt.allocPrintSentinel(allocator, "{s}/s", .{b}, 0);
}

pub fn containsInsensitive(haystack: []const u8, needle: []const u8) bool {
    if (needle.len == 0) return true;
    if (needle.len > haystack.len) return false;
    var i: usize = 0;
    while (i + needle.len <= haystack.len) : (i += 1) {
        var matched = true;
        for (needle, 0..) |nc, j| {
            if (std.ascii.toLower(haystack[i + j]) != std.ascii.toLower(nc)) {
                matched = false;
                break;
            }
        }
        if (matched) return true;
    }
    return false;
}
