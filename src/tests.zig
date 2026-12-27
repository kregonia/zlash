const std = @import("std");
const c = @import("ffi/c.zig");
const api_client = @import("api/client.zig");
const settings_mod = @import("core/settings.zig");
const format = @import("core/format.zig");

test "urlEncode handles ASCII, spaces, and CJK" {
    const alloc = std.testing.allocator;
    const e1 = try api_client.urlEncode(alloc, "GLOBAL-Node_1.0~ok");
    defer alloc.free(e1);
    try std.testing.expectEqualStrings("GLOBAL-Node_1.0~ok", e1);

    const e2 = try api_client.urlEncode(alloc, "香港 01");
    defer alloc.free(e2);
    try std.testing.expectEqualStrings("%E9%A6%99%E6%B8%AF%2001", e2);
}

test "formatBytes, formatSpeed, and containsInsensitive" {
    const alloc = std.testing.allocator;
    const b1 = try format.formatBytes(alloc, 512);
    defer alloc.free(b1);
    try std.testing.expectEqualStrings("512 B", b1);

    const b2 = try format.formatBytes(alloc, 1536);
    defer alloc.free(b2);
    try std.testing.expectEqualStrings("1.5 KB", b2);

    const s1 = try format.formatSpeed(alloc, 2 * 1024 * 1024);
    defer alloc.free(s1);
    try std.testing.expectEqualStrings("2.0 MB/s", s1);

    try std.testing.expect(format.containsInsensitive("HongKong-VLESS", "vless"));
    try std.testing.expect(!format.containsInsensitive("Tokyo", "london"));
}

test "Settings JSON round-trip" {
    const alloc = std.testing.allocator;
    const orig = settings_mod.Settings{
        .mixed_port = 7899,
        .controller_port = 9099,
        .secret = "my-secret",
        .mode = "global",
        .allow_lan = true,
        .ipv6 = true,
        .system_proxy = true,
        .tun_enabled = false,
        .lightweight_close = true,
        .log_level = "debug",
        .core_path = "/usr/bin/verge-mihomo",
        .active_profile_id = "sub-1",
    };

    const json = try settings_mod.serializeSettingsJson(alloc, orig);
    defer alloc.free(json);

    const parsed = try settings_mod.parseSettingsJson(alloc, json);
    defer {
        alloc.free(parsed.secret);
        alloc.free(parsed.mode);
        alloc.free(parsed.log_level);
        alloc.free(parsed.core_path);
        alloc.free(parsed.active_profile_id);
    }

    try std.testing.expectEqual(@as(u16, 7899), parsed.mixed_port);
    try std.testing.expectEqual(@as(u16, 9099), parsed.controller_port);
    try std.testing.expectEqualStrings("my-secret", parsed.secret);
    try std.testing.expectEqualStrings("global", parsed.mode);
    try std.testing.expectEqual(true, parsed.allow_lan);
    try std.testing.expectEqualStrings("sub-1", parsed.active_profile_id);
}

test "libfyaml validation and deep merge with prepend-rules" {
    const good_yaml = "mixed-port: 7897\nmode: rule\n";
    try std.testing.expectEqual(@as(c_int, 1), c.zl_yaml_validate_string(good_yaml.ptr, good_yaml.len));

    const bad_yaml = "just a scalar";
    try std.testing.expectEqual(@as(c_int, 0), c.zl_yaml_validate_string(bad_yaml.ptr, bad_yaml.len));

    const base_path = "/tmp/zlash_test_base.yaml";
    const ovr_path = "/tmp/zlash_test_ovr.yaml";
    const out_path = "/tmp/zlash_test_out.yaml";
    defer {
        _ = c.zl_file_remove(base_path);
        _ = c.zl_file_remove(ovr_path);
        _ = c.zl_file_remove(out_path);
    }

    const base =
        \\mixed-port: 7890
        \\mode: rule
        \\tun:
        \\  enable: false
        \\  stack: gvisor
        \\rules:
        \\  - MATCH,DIRECT
        \\
    ;
    const ovr =
        \\prepend-rules:
        \\  - DOMAIN,example.com,DIRECT
        \\
    ;
    const rt =
        \\mixed-port: 7899
        \\tun:
        \\  enable: true
        \\
    ;

    try std.testing.expectEqual(@as(c_int, 0), c.zl_file_write(base_path, base.ptr, base.len));
    try std.testing.expectEqual(@as(c_int, 0), c.zl_file_write(ovr_path, ovr.ptr, ovr.len));

    var err_ptr: ?[*:0]u8 = null;
    const rc = c.zl_yaml_merge_to_file(base_path, ovr_path, rt, out_path, &err_ptr);
    if (err_ptr) |e| c.zl_free(e);
    try std.testing.expectEqual(@as(c_int, 0), rc);

    var out_len: usize = 0;
    const out_raw = c.zl_file_read(out_path, &out_len) orelse return error.ReadFailed;
    defer c.zl_free(out_raw);
    const out_str = out_raw[0..out_len];

    try std.testing.expect(std.mem.indexOf(u8, out_str, "7899") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_str, "DOMAIN,example.com,DIRECT") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_str, "MATCH,DIRECT") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_str, "gvisor") != null);
    try std.testing.expect(std.mem.indexOf(u8, out_str, "enable: true") != null);
}

test "Settings initDefault, setters, and deinit have no invalid frees or leaks" {
    const alloc = std.testing.allocator;
    var s = try settings_mod.Settings.initDefault(alloc);
    defer s.deinit(alloc);

    try std.testing.expectEqualStrings("rule", s.mode);
    try s.setMode(alloc, "global");
    try std.testing.expectEqualStrings("global", s.mode);
    try s.setActiveProfileId(alloc, "clash-verge-import");
    try std.testing.expectEqualStrings("clash-verge-import", s.active_profile_id);
    try s.setCorePath(alloc, "/usr/bin/verge-mihomo");
    try std.testing.expectEqualStrings("/usr/bin/verge-mihomo", s.core_path);
}

test "zl_spawn_child lifecycle tracks alive/stopped without GLib criticals" {
    const argv = [_:null]?[*:0]const u8{ "/bin/sleep", "5" };
    const child = c.zl_spawn_child(&argv, null) orelse return error.SpawnFailed;
    try std.testing.expectEqual(@as(c_int, 1), c.zl_child_is_alive(child));
    c.zl_child_stop(child);
    try std.testing.expectEqual(@as(c_int, 0), c.zl_child_is_alive(child));
    c.zl_child_free(child);
}
