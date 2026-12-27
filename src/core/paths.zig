const std = @import("std");
const c = @import("../ffi/c.zig");

pub const Paths = struct {
    config_dir: [:0]u8,
    profiles_dir: [:0]u8,
    data_dir: [:0]u8,
    settings_file: [:0]u8,
    profiles_file: [:0]u8,
    merge_file: [:0]u8,
    runtime_file: [:0]u8,
    proxy_env_file: [:0]u8,

    pub fn init(allocator: std.mem.Allocator) !Paths {
        const home = std.mem.span(c.zl_get_home_dir());
        const config_dir = try std.fmt.allocPrintSentinel(allocator, "{s}/.config/zlash", .{home}, 0);
        const profiles_dir = try std.fmt.allocPrintSentinel(allocator, "{s}/.config/zlash/profiles", .{home}, 0);
        const data_dir = try std.fmt.allocPrintSentinel(allocator, "{s}/.local/share/zlash", .{home}, 0);
        const settings_file = try std.fmt.allocPrintSentinel(allocator, "{s}/settings.json", .{config_dir}, 0);
        const profiles_file = try std.fmt.allocPrintSentinel(allocator, "{s}/profiles.json", .{config_dir}, 0);
        const merge_file = try std.fmt.allocPrintSentinel(allocator, "{s}/merge.yaml", .{config_dir}, 0);
        const runtime_file = try std.fmt.allocPrintSentinel(allocator, "{s}/runtime.yaml", .{data_dir}, 0);
        const proxy_env_file = try std.fmt.allocPrintSentinel(allocator, "{s}/proxy.env", .{config_dir}, 0);

        _ = c.zl_mkdir_p(config_dir.ptr);
        _ = c.zl_mkdir_p(profiles_dir.ptr);
        _ = c.zl_mkdir_p(data_dir.ptr);

        if (c.zl_file_exists(merge_file.ptr) == 0) {
            const default_merge =
                \\# zlash 全局覆写规则 (类似 Clash Verge Merge)
                \\# 支持 prepend-rules / append-rules 以及任意字段深度合并
                \\prepend-rules: []
                \\append-rules: []
                \\
            ;
            _ = c.zl_file_write(merge_file.ptr, default_merge.ptr, default_merge.len);
        }

        return .{
            .config_dir = config_dir,
            .profiles_dir = profiles_dir,
            .data_dir = data_dir,
            .settings_file = settings_file,
            .profiles_file = profiles_file,
            .merge_file = merge_file,
            .runtime_file = runtime_file,
            .proxy_env_file = proxy_env_file,
        };
    }

    pub fn deinit(self: *Paths, allocator: std.mem.Allocator) void {
        allocator.free(self.config_dir);
        allocator.free(self.profiles_dir);
        allocator.free(self.data_dir);
        allocator.free(self.settings_file);
        allocator.free(self.profiles_file);
        allocator.free(self.merge_file);
        allocator.free(self.runtime_file);
        allocator.free(self.proxy_env_file);
    }
};
