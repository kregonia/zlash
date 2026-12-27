const std = @import("std");
const c = @import("../ffi/c.zig");

pub fn apply(allocator: std.mem.Allocator, enable: bool, port: u16, env_file: [:0]const u8) void {
    if (enable) {
        const port_z = std.fmt.allocPrintSentinel(allocator, "{d}", .{port}, 0) catch return;
        defer allocator.free(port_z);

        runGSettings(&.{ "set", "org.gnome.system.proxy", "mode", "manual" });
        runGSettings(&.{ "set", "org.gnome.system.proxy.http", "host", "127.0.0.1" });
        runGSettings(&.{ "set", "org.gnome.system.proxy.http", "port", port_z });
        runGSettings(&.{ "set", "org.gnome.system.proxy.https", "host", "127.0.0.1" });
        runGSettings(&.{ "set", "org.gnome.system.proxy.https", "port", port_z });
        runGSettings(&.{ "set", "org.gnome.system.proxy.socks", "host", "127.0.0.1" });
        runGSettings(&.{ "set", "org.gnome.system.proxy.socks", "port", port_z });

        const env_content = std.fmt.allocPrint(
            allocator,
            \\export http_proxy="http://127.0.0.1:{d}"
            \\export https_proxy="http://127.0.0.1:{d}"
            \\export all_proxy="socks5://127.0.0.1:{d}"
            \\export HTTP_PROXY="$http_proxy"
            \\export HTTPS_PROXY="$https_proxy"
            \\export ALL_PROXY="$all_proxy"
            \\
        ,
            .{ port, port, port },
        ) catch return;
        defer allocator.free(env_content);
        _ = c.zl_file_write(env_file.ptr, env_content.ptr, env_content.len);
    } else {
        runGSettings(&.{ "set", "org.gnome.system.proxy", "mode", "none" });
        _ = c.zl_file_write(env_file.ptr, "", 0);
    }
}

fn runGSettings(args: []const [:0]const u8) void {
    var argv: [8]?[*:0]const u8 = @splat(null);
    argv[0] = "gsettings";
    for (args, 0..) |a, i| {
        if (i + 1 >= argv.len - 1) break;
        argv[i + 1] = a.ptr;
    }
    _ = c.zl_run_sync(@ptrCast(&argv), null, null);
}
