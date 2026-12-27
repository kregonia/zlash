const std = @import("std");
const c = @import("../ffi/c.zig");
const paths_mod = @import("paths.zig");
const settings_mod = @import("settings.zig");

pub const CoreManager = struct {
    allocator: std.mem.Allocator,
    child: ?*c.ZlChild = null,
    core_bin: ?[:0]u8 = null,

    pub fn init(allocator: std.mem.Allocator) CoreManager {
        return .{ .allocator = allocator };
    }

    pub fn deinit(self: *CoreManager) void {
        self.stop();
        if (self.core_bin) |b| {
            self.allocator.free(b);
            self.core_bin = null;
        }
    }

    pub fn detectCoreBinary(self: *CoreManager, preferred: []const u8) ?[:0]const u8 {
        if (preferred.len > 0) {
            const p = std.fmt.allocPrintSentinel(self.allocator, "{s}", .{preferred}, 0) catch return null;
            if (c.zl_file_exists(p.ptr) != 0) {
                if (self.core_bin) |old| self.allocator.free(old);
                self.core_bin = p;
                return p;
            }
            self.allocator.free(p);
        }

        const candidates = [_][:0]const u8{
            "/usr/bin/mihomo",
            "/usr/bin/verge-mihomo",
            "/usr/local/bin/mihomo",
            "/usr/bin/clash-meta",
        };
        for (candidates) |cand| {
            if (c.zl_file_exists(cand.ptr) != 0) {
                const dup = std.fmt.allocPrintSentinel(self.allocator, "{s}", .{cand}, 0) catch return null;
                if (self.core_bin) |old| self.allocator.free(old);
                self.core_bin = dup;
                return dup;
            }
        }
        return null;
    }

    pub fn ensureGeoLinks(self: *CoreManager, data_dir: [:0]const u8) void {
        const home = std.mem.span(c.zl_get_home_dir());
        const files = [_][]const u8{ "Country.mmdb", "geoip.dat", "geosite.dat", "ASN.mmdb" };
        const dirs = [_][]const u8{
            "/usr/share/mihomo",
            "/usr/share/clash",
            "verge",
        };

        for (files) |fname| {
            const dst = std.fmt.allocPrintSentinel(self.allocator, "{s}/{s}", .{ data_dir, fname }, 0) catch continue;
            defer self.allocator.free(dst);
            for (dirs) |d| {
                const src = if (std.mem.eql(u8, d, "verge"))
                    std.fmt.allocPrintSentinel(
                        self.allocator,
                        "{s}/.local/share/io.github.clash-verge-rev.clash-verge-rev/{s}",
                        .{ home, fname },
                        0,
                    ) catch continue
                else
                    std.fmt.allocPrintSentinel(self.allocator, "{s}/{s}", .{ d, fname }, 0) catch continue;
                defer self.allocator.free(src);
                if (c.zl_symlink_if_missing(src.ptr, dst.ptr) == 0) break;
            }
        }
    }

    pub fn buildRuntimeConfig(
        self: *CoreManager,
        paths: *const paths_mod.Paths,
        settings: *const settings_mod.Settings,
        base_profile_path: ?[]const u8,
    ) !void {
        const base_z: ?[:0]u8 = if (base_profile_path) |bp|
            if (bp.len > 0) try std.fmt.allocPrintSentinel(self.allocator, "{s}", .{bp}, 0) else null
        else
            null;
        defer if (base_z) |b| self.allocator.free(b);

        const rt_yaml = try std.fmt.allocPrintSentinel(
            self.allocator,
            \\mixed-port: {d}
            \\allow-lan: {s}
            \\ipv6: {s}
            \\mode: {s}
            \\log-level: {s}
            \\external-controller: 127.0.0.1:{d}
            \\external-controller-unix: ""
            \\secret: "{s}"
            \\tun:
            \\  enable: {s}
            \\  stack: system
            \\  auto-route: true
            \\  auto-detect-interface: true
            \\
        ,
            .{
                settings.mixed_port,
                if (settings.allow_lan) "true" else "false",
                if (settings.ipv6) "true" else "false",
                settings.mode,
                settings.log_level,
                settings.controller_port,
                settings.secret,
                if (settings.tun_enabled) "true" else "false",
            },
            0,
        );
        defer self.allocator.free(rt_yaml);

        var err_ptr: ?[*:0]u8 = null;
        const rc = c.zl_yaml_merge_to_file(
            if (base_z) |b| b.ptr else null,
            paths.merge_file.ptr,
            rt_yaml.ptr,
            paths.runtime_file.ptr,
            &err_ptr,
        );
        if (err_ptr) |e| c.zl_free(e);
        if (rc != 0) return error.YamlMergeFailed;
    }

    pub fn start(
        self: *CoreManager,
        paths: *const paths_mod.Paths,
        settings: *const settings_mod.Settings,
        base_profile_path: ?[]const u8,
    ) !void {
        self.stop();
        const bin = self.detectCoreBinary(settings.core_path) orelse return error.CoreNotFound;
        self.ensureGeoLinks(paths.data_dir);
        try self.buildRuntimeConfig(paths, settings, base_profile_path);

        const argv = [_:null]?[*:0]const u8{
            bin.ptr,
            "-d",
            paths.data_dir.ptr,
            "-f",
            paths.runtime_file.ptr,
        };
        self.child = c.zl_spawn_child(&argv, paths.data_dir.ptr);
        if (self.child == null) return error.SpawnFailed;
    }

    pub fn stop(self: *CoreManager) void {
        if (self.child) |ch| {
            c.zl_child_free(ch);
            self.child = null;
        }
    }

    pub fn isRunning(self: *const CoreManager) bool {
        if (self.child) |ch| {
            return c.zl_child_is_alive(ch) != 0;
        }
        return false;
    }

    pub fn hasTunCaps(self: *CoreManager, preferred: []const u8) bool {
        const bin = self.detectCoreBinary(preferred) orelse return false;
        const argv = [_:null]?[*:0]const u8{ "getcap", bin.ptr };
        var out: ?[*:0]u8 = null;
        var err: ?[*:0]u8 = null;
        const rc = c.zl_run_sync(&argv, &out, &err);
        defer {
            if (out) |o| c.zl_free(o);
            if (err) |e| c.zl_free(e);
        }
        if (rc != 0) return false;
        if (out) |o| {
            return std.mem.indexOf(u8, std.mem.span(o), "cap_net_admin") != null;
        }
        return false;
    }

    pub fn grantTunCaps(self: *CoreManager, preferred: []const u8) bool {
        const bin = self.detectCoreBinary(preferred) orelse return false;
        const argv = [_:null]?[*:0]const u8{
            "pkexec",
            "setcap",
            "cap_net_admin,cap_net_bind_service,cap_net_raw=+ep",
            bin.ptr,
        };
        return c.zl_run_sync(&argv, null, null) == 0;
    }
};
