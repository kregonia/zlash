const std = @import("std");
const c = @import("../ffi/c.zig");
const paths_mod = @import("paths.zig");

extern "c" fn time(t: ?*i64) i64;

pub const Profile = struct {
    id: []const u8,
    name: []const u8,
    url: []const u8,
    file_path: []const u8,
    updated_at: i64 = 0,
};

pub fn loadProfiles(allocator: std.mem.Allocator, path: [:0]const u8) std.ArrayList(Profile) {
    var list: std.ArrayList(Profile) = .empty;
    var len: usize = 0;
    const raw = c.zl_file_read(path.ptr, &len) orelse return list;
    defer c.zl_free(raw);

    const parsed = std.json.parseFromSlice([]Profile, allocator, raw[0..len], .{
        .ignore_unknown_fields = true,
    }) catch return list;
    defer parsed.deinit();

    for (parsed.value) |p| {
        list.append(allocator, .{
            .id = allocator.dupe(u8, p.id) catch continue,
            .name = allocator.dupe(u8, p.name) catch continue,
            .url = allocator.dupe(u8, p.url) catch continue,
            .file_path = allocator.dupe(u8, p.file_path) catch continue,
            .updated_at = p.updated_at,
        }) catch {};
    }
    return list;
}

pub fn saveProfiles(allocator: std.mem.Allocator, path: [:0]const u8, profiles: []const Profile) !void {
    const json = try std.json.Stringify.valueAlloc(allocator, profiles, .{ .whitespace = .indent_2 });
    defer allocator.free(json);
    if (c.zl_file_write(path.ptr, json.ptr, json.len) != 0) return error.WriteFailed;
}

/// Import active Clash Verge YAML directly as a local zlash profile
pub fn importFromClashVerge(allocator: std.mem.Allocator, paths: *const paths_mod.Paths) !?Profile {
    const home = std.mem.span(c.zl_get_home_dir());
    const verge_yaml = try std.fmt.allocPrintSentinel(
        allocator,
        "{s}/.local/share/io.github.clash-verge-rev.clash-verge-rev/clash-verge.yaml",
        .{home},
        0,
    );
    defer allocator.free(verge_yaml);

    if (c.zl_file_exists(verge_yaml.ptr) == 0) return null;

    var len: usize = 0;
    const raw = c.zl_file_read(verge_yaml.ptr, &len) orelse return null;
    defer c.zl_free(raw);

    if (c.zl_yaml_validate_string(raw, len) == 0) return null;

    const id = try allocator.dupe(u8, "clash-verge-import");
    const dst = try std.fmt.allocPrintSentinel(allocator, "{s}/{s}.yaml", .{ paths.profiles_dir, id }, 0);
    defer allocator.free(dst);

    if (c.zl_file_write(dst.ptr, raw, len) != 0) {
        allocator.free(id);
        return error.WriteFailed;
    }

    return .{
        .id = id,
        .name = try allocator.dupe(u8, "Clash Verge 导入配置"),
        .url = try allocator.dupe(u8, ""),
        .file_path = try allocator.dupe(u8, dst),
        .updated_at = time(null),
    };
}
