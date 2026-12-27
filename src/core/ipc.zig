const std = @import("std");
const c = @import("../ffi/c.zig");

pub const Status = struct {
    core_running: bool,
    mode: [32]u8,
    mode_len: usize,
    sys_proxy: bool,
    tun: bool,

    pub fn modeSlice(self: *const Status) []const u8 {
        return self.mode[0..self.mode_len];
    }
};

pub fn call(cmd: [:0]const u8, arg: [:0]const u8) bool {
    return c.zl_daemon_ipc_call(cmd.ptr, arg.ptr) >= 0;
}

pub fn showUi() bool {
    return call("show_ui", "");
}

pub fn toggleUi() bool {
    return call("toggle_ui", "");
}

pub fn restartCore() bool {
    return call("restart_core", "");
}

pub fn setMode(allocator: std.mem.Allocator, mode: []const u8) bool {
    const z = std.fmt.allocPrintSentinel(allocator, "{s}", .{mode}, 0) catch return false;
    defer allocator.free(z);
    return call("set_mode", z);
}

pub fn setSysProxy(enable: bool) bool {
    return call("set_sysproxy", if (enable) "1" else "0");
}

pub fn setTun(enable: bool) bool {
    return call("set_tun", if (enable) "1" else "0");
}

pub fn quit() bool {
    return call("quit", "");
}

pub fn getStatus() ?Status {
    var cr: c_int = 0;
    var sp: c_int = 0;
    var tn: c_int = 0;
    var mode_buf: [32]u8 = @splat(0);
    if (c.zl_daemon_ipc_get_status(&cr, &mode_buf, mode_buf.len, &sp, &tn) != 0) {
        return null;
    }
    const mode_len = std.mem.indexOfScalar(u8, &mode_buf, 0) orelse mode_buf.len;
    return .{
        .core_running = cr != 0,
        .mode = mode_buf,
        .mode_len = mode_len,
        .sys_proxy = sp != 0,
        .tun = tn != 0,
    };
}
