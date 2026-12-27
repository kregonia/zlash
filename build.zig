const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // 1. Headless resident daemon + Wayland SNI tray (NO GTK4 / Adwaita / Cairo / Vulkan)
    const daemon_module = b.createModule(.{
        .root_source_file = b.path("src/daemon_entry.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = optimize != .debug,
    });
    configureDaemonBridge(b, daemon_module);

    const daemon_exe = b.addExecutable(.{
        .name = "zlashd",
        .root_module = daemon_module,
    });
    b.installArtifact(daemon_exe);

    // 2. On-demand GTK4 / Libadwaita UI (defaults to GSK_RENDERER=cairo, 0 MiB VRAM)
    const ui_module = b.createModule(.{
        .root_source_file = b.path("src/ui_entry.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .strip = optimize != .debug,
    });
    configureUiBridge(b, ui_module);

    const ui_exe = b.addExecutable(.{
        .name = "zlash-ui",
        .root_module = ui_module,
    });
    b.installArtifact(ui_exe);

    const run_step = b.step("run", "Run zlashd");
    const run_cmd = b.addRunArtifact(daemon_exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_step.dependOn(&run_cmd.step);

    // 3. Unit tests (headless daemon bridge)
    const test_module = b.createModule(.{
        .root_source_file = b.path("src/tests.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });
    configureDaemonBridge(b, test_module);

    const tests = b.addTest(.{ .root_module = test_module });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_tests.step);
}

const common_c_flags = [_][]const u8{
    "-std=c11",
    "-Wall",
    "-Wextra",
    "-Wno-unused-parameter",
    "-Wno-deprecated-declarations",
};

fn configureDaemonBridge(b: *std.Build, module: *std.Build.Module) void {
    module.addIncludePath(b.path("csrc/include"));
    module.addCSourceFiles(.{
        .files = &.{
            "csrc/platform/glib_sys.c",
            "csrc/platform/tray_sni.c",
            "csrc/platform/daemon_ipc.c",
            "csrc/net/soup_client.c",
            "csrc/yaml/fyaml_merge.c",
        },
        .flags = &common_c_flags,
    });
    module.linkSystemLibrary("glib-2.0", .{});
    module.linkSystemLibrary("gio-2.0", .{});
    module.linkSystemLibrary("gobject-2.0", .{});
    module.linkSystemLibrary("libsoup-3.0", .{});
    module.linkSystemLibrary("libfyaml", .{});
    module.linkSystemLibrary("m", .{});
}

fn configureUiBridge(b: *std.Build, module: *std.Build.Module) void {
    module.addIncludePath(b.path("csrc/include"));
    module.addCSourceFiles(.{
        .files = &.{
            "csrc/platform/glib_sys.c",
            "csrc/platform/daemon_ipc.c",
            "csrc/net/soup_client.c",
            "csrc/yaml/fyaml_merge.c",
            "csrc/ui/gtk_widgets.c",
            "csrc/ui/cairo_graph.c",
        },
        .flags = &common_c_flags,
    });
    module.linkSystemLibrary("gtk4", .{});
    module.linkSystemLibrary("libadwaita-1", .{});
    module.linkSystemLibrary("libsoup-3.0", .{});
    module.linkSystemLibrary("libfyaml", .{});
    module.linkSystemLibrary("gio-2.0", .{});
    module.linkSystemLibrary("glib-2.0", .{});
    module.linkSystemLibrary("gobject-2.0", .{});
    module.linkSystemLibrary("cairo", .{});
}
