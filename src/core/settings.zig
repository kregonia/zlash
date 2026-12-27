const std = @import("std");
const c = @import("../ffi/c.zig");

pub const Settings = struct {
    mixed_port: u16 = 7897,
    controller_port: u16 = 9097,
    secret: []const u8 = "",
    mode: []const u8 = "rule",
    allow_lan: bool = false,
    ipv6: bool = false,
    system_proxy: bool = false,
    tun_enabled: bool = false,
    lightweight_close: bool = true,
    log_level: []const u8 = "info",
    core_path: []const u8 = "",
    active_profile_id: []const u8 = "",

    pub fn initDefault(allocator: std.mem.Allocator) !Settings {
        return .{
            .secret = try allocator.dupe(u8, ""),
            .mode = try allocator.dupe(u8, "rule"),
            .log_level = try allocator.dupe(u8, "info"),
            .core_path = try allocator.dupe(u8, ""),
            .active_profile_id = try allocator.dupe(u8, ""),
        };
    }

    pub fn deinit(self: *Settings, allocator: std.mem.Allocator) void {
        allocator.free(self.secret);
        allocator.free(self.mode);
        allocator.free(self.log_level);
        allocator.free(self.core_path);
        allocator.free(self.active_profile_id);
        self.* = undefined;
    }

    pub fn setMode(self: *Settings, allocator: std.mem.Allocator, value: []const u8) !void {
        const dup = try allocator.dupe(u8, value);
        allocator.free(self.mode);
        self.mode = dup;
    }

    pub fn setActiveProfileId(self: *Settings, allocator: std.mem.Allocator, value: []const u8) !void {
        const dup = try allocator.dupe(u8, value);
        allocator.free(self.active_profile_id);
        self.active_profile_id = dup;
    }

    pub fn setCorePath(self: *Settings, allocator: std.mem.Allocator, value: []const u8) !void {
        const dup = try allocator.dupe(u8, value);
        allocator.free(self.core_path);
        self.core_path = dup;
    }
};

pub fn loadSettings(allocator: std.mem.Allocator, path: [:0]const u8) Settings {
    var len: usize = 0;
    const raw = c.zl_file_read(path.ptr, &len) orelse {
        return Settings.initDefault(allocator) catch @panic("OOM initializing default settings");
    };
    defer c.zl_free(raw);
    return parseSettingsJson(allocator, raw[0..len]) catch {
        return Settings.initDefault(allocator) catch @panic("OOM initializing default settings");
    };
}

pub fn parseSettingsJson(allocator: std.mem.Allocator, json_bytes: []const u8) !Settings {
    const parsed = try std.json.parseFromSlice(Settings, allocator, json_bytes, .{
        .ignore_unknown_fields = true,
    });
    defer parsed.deinit();
    const s = parsed.value;
    return .{
        .mixed_port = s.mixed_port,
        .controller_port = s.controller_port,
        .secret = try allocator.dupe(u8, s.secret),
        .mode = try allocator.dupe(u8, s.mode),
        .allow_lan = s.allow_lan,
        .ipv6 = s.ipv6,
        .system_proxy = s.system_proxy,
        .tun_enabled = s.tun_enabled,
        .lightweight_close = s.lightweight_close,
        .log_level = try allocator.dupe(u8, s.log_level),
        .core_path = try allocator.dupe(u8, s.core_path),
        .active_profile_id = try allocator.dupe(u8, s.active_profile_id),
    };
}

pub fn serializeSettingsJson(allocator: std.mem.Allocator, settings: Settings) ![]u8 {
    return std.json.Stringify.valueAlloc(allocator, settings, .{ .whitespace = .indent_2 });
}

pub fn saveSettings(allocator: std.mem.Allocator, path: [:0]const u8, settings: Settings) !void {
    const json = try serializeSettingsJson(allocator, settings);
    defer allocator.free(json);
    if (c.zl_file_write(path.ptr, json.ptr, json.len) != 0) return error.WriteFailed;
}
