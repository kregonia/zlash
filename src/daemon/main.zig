const std = @import("std");
const c = @import("../ffi/c.zig");
const paths_mod = @import("../core/paths.zig");
const settings_mod = @import("../core/settings.zig");
const profiles_mod = @import("../core/profiles.zig");
const mihomo = @import("../core/mihomo.zig");
const sysproxy = @import("../core/sysproxy.zig");
const ipc = @import("../core/ipc.zig");
const api_config = @import("../api/config.zig");

const VERSION = "0.1.0";

const Daemon = struct {
    allocator: std.mem.Allocator,
    paths: paths_mod.Paths,
    settings: settings_mod.Settings,
    profiles: std.ArrayList(profiles_mod.Profile),
    core: mihomo.CoreManager,
    ui_child: ?*c.ZlChild = null,
    self_dir: [:0]u8,

    fn init(allocator: std.mem.Allocator) !*Daemon {
        const self = try allocator.create(Daemon);
        const paths = try paths_mod.Paths.init(allocator);
        const settings = settings_mod.loadSettings(allocator, paths.settings_file);
        const profiles = profiles_mod.loadProfiles(allocator, paths.profiles_file);

        const raw_dir = c.zl_get_self_dir();
        defer if (raw_dir) |r| c.zl_free(r);
        const self_dir = if (raw_dir) |r|
            try std.fmt.allocPrintSentinel(allocator, "{s}", .{std.mem.span(r)}, 0)
        else
            try std.fmt.allocPrintSentinel(allocator, ".", .{}, 0);

        self.* = .{
            .allocator = allocator,
            .paths = paths,
            .settings = settings,
            .profiles = profiles,
            .core = mihomo.CoreManager.init(allocator),
            .self_dir = self_dir,
        };
        return self;
    }

    fn deinit(self: *Daemon) void {
        self.stopUi();
        self.core.deinit();
        c.zl_daemon_ipc_stop();
        c.zl_tray_cleanup();
        c.zl_http_cleanup();
        self.freeProfiles();
        self.profiles.deinit(self.allocator);
        self.settings.deinit(self.allocator);
        self.paths.deinit(self.allocator);
        self.allocator.free(self.self_dir);
        self.allocator.destroy(self);
    }

    fn freeProfiles(self: *Daemon) void {
        for (self.profiles.items) |p| {
            self.allocator.free(p.id);
            self.allocator.free(p.name);
            self.allocator.free(p.url);
            self.allocator.free(p.file_path);
        }
        self.profiles.clearRetainingCapacity();
    }

    fn reloadDiskState(self: *Daemon) void {
        self.settings.deinit(self.allocator);
        self.settings = settings_mod.loadSettings(self.allocator, self.paths.settings_file);
        self.freeProfiles();
        self.profiles.deinit(self.allocator);
        self.profiles = profiles_mod.loadProfiles(self.allocator, self.paths.profiles_file);
    }

    fn activeProfilePath(self: *const Daemon) ?[]const u8 {
        if (self.settings.active_profile_id.len == 0) {
            if (self.profiles.items.len > 0) return self.profiles.items[0].file_path;
            return null;
        }
        for (self.profiles.items) |p| {
            if (std.mem.eql(u8, p.id, self.settings.active_profile_id)) return p.file_path;
        }
        if (self.profiles.items.len > 0) return self.profiles.items[0].file_path;
        return null;
    }

    fn syncTray(self: *Daemon) void {
        const mode_z = std.fmt.allocPrintSentinel(self.allocator, "{s}", .{self.settings.mode}, 0) catch return;
        defer self.allocator.free(mode_z);
        c.zl_tray_update(
            mode_z.ptr,
            if (self.settings.system_proxy) 1 else 0,
            if (self.settings.tun_enabled) 1 else 0,
            if (self.core.isRunning()) 1 else 0,
        );
    }

    fn startCore(self: *Daemon) void {
        self.core.start(&self.paths, &self.settings, self.activeProfilePath()) catch {};
        self.syncTray();
    }

    fn restartCore(self: *Daemon) void {
        self.reloadDiskState();
        self.startCore();
    }

    fn setMode(self: *Daemon, mode: []const u8) void {
        self.settings.setMode(self.allocator, mode) catch return;
        settings_mod.saveSettings(self.allocator, self.paths.settings_file, self.settings) catch {};
        api_config.patchMode(self.allocator, &self.settings, mode, noopHttpCb, null);
        self.syncTray();
    }

    fn setSystemProxy(self: *Daemon, enable: bool) void {
        self.settings.system_proxy = enable;
        settings_mod.saveSettings(self.allocator, self.paths.settings_file, self.settings) catch {};
        sysproxy.apply(self.allocator, enable, self.settings.mixed_port, self.paths.proxy_env_file);
        self.syncTray();
    }

    fn setTunEnabled(self: *Daemon, enable: bool) bool {
        if (enable and !self.core.hasTunCaps(self.settings.core_path)) {
            if (!self.core.grantTunCaps(self.settings.core_path)) {
                return false;
            }
        }
        self.settings.tun_enabled = enable;
        settings_mod.saveSettings(self.allocator, self.paths.settings_file, self.settings) catch {};
        self.startCore();
        return true;
    }

    fn isUiAlive(self: *Daemon) bool {
        if (self.ui_child) |ch| {
            if (c.zl_child_is_alive(ch) != 0) return true;
            c.zl_child_free(ch);
            self.ui_child = null;
        }
        return false;
    }

    fn spawnUi(self: *Daemon) void {
        const ui_bin = std.fmt.allocPrintSentinel(self.allocator, "{s}/zlash-ui", .{self.self_dir}, 0) catch return;
        defer self.allocator.free(ui_bin);
        const argv = [_:null]?[*:0]const u8{ui_bin.ptr};
        if (self.ui_child == null) {
            self.ui_child = c.zl_spawn_child(&argv, null);
        } else {
            // Single-instance AdwApplication raises existing window and exits immediately
            _ = c.zl_spawn_child(&argv, null);
        }
    }

    fn stopUi(self: *Daemon) void {
        if (self.ui_child) |ch| {
            c.zl_child_free(ch);
            self.ui_child = null;
        }
    }

    fn toggleUi(self: *Daemon) void {
        if (self.isUiAlive()) {
            self.stopUi();
        } else {
            self.spawnUi();
        }
    }

    fn quit(self: *Daemon) void {
        self.stopUi();
        if (self.settings.system_proxy) {
            sysproxy.apply(self.allocator, false, self.settings.mixed_port, self.paths.proxy_env_file);
        }
        self.core.stop();
        c.zl_main_loop_quit();
    }
};

fn noopHttpCb(_: c_int, _: ?[*]const u8, _: usize, _: ?[*:0]const u8, _: ?*anyopaque) callconv(.c) void {}

fn onTrayAction(action_id: c_int, data: ?*anyopaque) callconv(.c) void {
    const d: *Daemon = @ptrCast(@alignCast(data.?));
    switch (action_id) {
        c.TRAY_TOGGLE_WINDOW => d.toggleUi(),
        c.TRAY_MODE_RULE => d.setMode("rule"),
        c.TRAY_MODE_GLOBAL => d.setMode("global"),
        c.TRAY_MODE_DIRECT => d.setMode("direct"),
        c.TRAY_TOGGLE_SYSPROXY => d.setSystemProxy(!d.settings.system_proxy),
        c.TRAY_TOGGLE_TUN => _ = d.setTunEnabled(!d.settings.tun_enabled),
        c.TRAY_RESTART_CORE => d.restartCore(),
        c.TRAY_QUIT => d.quit(),
        else => {},
    }
}

fn onIpcCmd(cmd_ptr: [*:0]const u8, arg_ptr: [*:0]const u8, data: ?*anyopaque) callconv(.c) c_int {
    const d: *Daemon = @ptrCast(@alignCast(data.?));
    const cmd = std.mem.span(cmd_ptr);
    const arg = std.mem.span(arg_ptr);

    if (std.mem.eql(u8, cmd, "show_ui")) {
        d.spawnUi();
        return 0;
    } else if (std.mem.eql(u8, cmd, "toggle_ui")) {
        d.toggleUi();
        return 0;
    } else if (std.mem.eql(u8, cmd, "restart_core")) {
        d.restartCore();
        return 0;
    } else if (std.mem.eql(u8, cmd, "set_mode")) {
        d.setMode(arg);
        return 0;
    } else if (std.mem.eql(u8, cmd, "set_sysproxy")) {
        d.setSystemProxy(std.mem.eql(u8, arg, "1"));
        return 0;
    } else if (std.mem.eql(u8, cmd, "set_tun")) {
        return if (d.setTunEnabled(std.mem.eql(u8, arg, "1"))) 0 else -1;
    } else if (std.mem.eql(u8, cmd, "quit")) {
        d.quit();
        return 0;
    }
    return -1;
}

fn onIpcStatus(
    core_running: *c_int,
    mode_buf: [*]u8,
    mode_buf_len: usize,
    sys_proxy: *c_int,
    tun: *c_int,
    data: ?*anyopaque,
) callconv(.c) void {
    const d: *Daemon = @ptrCast(@alignCast(data.?));
    core_running.* = if (d.core.isRunning()) 1 else 0;
    sys_proxy.* = if (d.settings.system_proxy) 1 else 0;
    tun.* = if (d.settings.tun_enabled) 1 else 0;
    if (mode_buf_len > 0) {
        const n = @min(d.settings.mode.len, mode_buf_len - 1);
        @memcpy(mode_buf[0..n], d.settings.mode[0..n]);
        mode_buf[n] = 0;
    }
}

pub fn main(init: std.process.Init) !void {
    const allocator = std.heap.c_allocator;
    const args = try init.minimal.args.toSlice(allocator);
    defer allocator.free(args);

    var start_hidden = false;
    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v")) {
            var buf: [64]u8 = undefined;
            var out = std.Io.File.Writer.init(.stdout(), init.io, &buf);
            try out.interface.print("zlashd {s}\n", .{VERSION});
            try out.interface.flush();
            return;
        } else if (std.mem.eql(u8, arg, "--hidden")) {
            start_hidden = true;
        }
    }

    // Single-instance check: if zlashd is already running, forward show_ui and exit
    if (ipc.getStatus() != null) {
        if (!start_hidden) _ = ipc.showUi();
        return;
    }

    const daemon = try Daemon.init(allocator);
    defer daemon.deinit();

    c.zl_http_init();
    _ = c.zl_daemon_ipc_start(onIpcCmd, onIpcStatus, daemon);
    c.zl_tray_init(onTrayAction, daemon);
    daemon.startCore();

    if (!start_hidden) {
        daemon.spawnUi();
    }

    c.zl_main_loop_run();
}
