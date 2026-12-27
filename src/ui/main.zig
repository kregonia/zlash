const std = @import("std");
const c = @import("../ffi/c.zig");
const app_mod = @import("../app.zig");
const ui_window = @import("window.zig");

const VERSION = "0.1.0";

pub fn main(init: std.process.Init) !void {
    const allocator = std.heap.c_allocator;
    const args = try init.minimal.args.toSlice(allocator);
    defer allocator.free(args);

    for (args[1..]) |arg| {
        if (std.mem.eql(u8, arg, "--version") or std.mem.eql(u8, arg, "-v")) {
            var buf: [64]u8 = undefined;
            var out = std.Io.File.Writer.init(.stdout(), init.io, &buf);
            try out.interface.print("zlash-ui {s}\n", .{VERSION});
            try out.interface.flush();
            return;
        }
    }

    // Force GTK4 CPU Cairo renderer by default so NVIDIA Vulkan is never loaded (0 MiB VRAM)
    c.zl_setenv_default("GSK_RENDERER", "cairo");

    const app = try app_mod.App.init(allocator);
    defer app.deinit();

    const gtk_app = c.zl_app_new("io.github.kregonia.zlash.Ui", onActivate, app) orelse return error.GtkInitFailed;
    app.gtk_app = gtk_app;

    // No zl_app_hold: closing the window exits zlash-ui completely and frees 100% of UI RAM.
    c.zl_http_init();
    _ = c.zl_app_run(gtk_app, 0, null);
}

fn onActivate(data: ?*anyopaque) callconv(.c) void {
    const app: *app_mod.App = @ptrCast(@alignCast(data.?));
    if (app.first_activate) {
        app.first_activate = false;
        ui_window.loadCss();
    }
    app.showWindow();
}
