const std = @import("std");
const c = @import("ffi/c.zig");
const paths_mod = @import("core/paths.zig");
const settings_mod = @import("core/settings.zig");
const profiles_mod = @import("core/profiles.zig");
const mihomo = @import("core/mihomo.zig");
const ipc = @import("core/ipc.zig");
const format = @import("core/format.zig");
const api_config = @import("api/config.zig");
const api_stream = @import("api/stream.zig");
const ui_window = @import("ui/window.zig");

pub const TRAFFIC_SAMPLES: usize = 60;

pub const App = struct {
    allocator: std.mem.Allocator,
    gtk_app: ?*anyopaque = null,
    win: ?*anyopaque = null,
    toast_overlay: ?*anyopaque = null,
    subtitle_widget: ?*anyopaque = null,
    sidebar_nav: ?*anyopaque = null,
    sidebar_status_label: ?*anyopaque = null,
    sidebar_speed_label: ?*anyopaque = null,
    sidebar_mode_label: ?*anyopaque = null,

    stack: ?*anyopaque = null,
    proxies_list_box: ?*anyopaque = null,
    proxies_search: ?*anyopaque = null,
    mode_btn_rule: ?*anyopaque = null,
    mode_btn_global: ?*anyopaque = null,
    mode_btn_direct: ?*anyopaque = null,
    suppress_mode_signal: bool = false,

    profiles_list_box: ?*anyopaque = null,

    conn_graph: ?*anyopaque = null,
    conn_speed_up_label: ?*anyopaque = null,
    conn_speed_down_label: ?*anyopaque = null,
    conn_total_label: ?*anyopaque = null,
    conn_count_label: ?*anyopaque = null,
    conn_search: ?*anyopaque = null,
    conn_list_box: ?*anyopaque = null,

    lr_stack: ?*anyopaque = null,
    logs_view: ?*anyopaque = null,
    logs_scrolled: ?*anyopaque = null,
    logs_level_dd: ?*anyopaque = null,
    logs_paused: bool = false,
    rules_search: ?*anyopaque = null,
    rules_count_label: ?*anyopaque = null,
    rules_list_box: ?*anyopaque = null,

    settings_core_row: ?*anyopaque = null,
    settings_sysproxy_row: ?*anyopaque = null,
    settings_tun_row: ?*anyopaque = null,
    settings_tun_cap_btn: ?*anyopaque = null,
    settings_mixed_port_row: ?*anyopaque = null,
    settings_ctrl_port_row: ?*anyopaque = null,
    settings_lan_row: ?*anyopaque = null,
    settings_ipv6_row: ?*anyopaque = null,
    settings_core_path_row: ?*anyopaque = null,
    suppress_settings_signal: bool = false,

    paths: paths_mod.Paths,
    settings: settings_mod.Settings,
    profiles: std.ArrayList(profiles_mod.Profile),
    core: mihomo.CoreManager,

    ws_traffic: ?*c.ZlWs = null,
    ws_logs: ?*c.ZlWs = null,
    ws_conns: ?*c.ZlWs = null,
    traffic_up: [TRAFFIC_SAMPLES]u64 = @splat(0),
    traffic_down: [TRAFFIC_SAMPLES]u64 = @splat(0),

    cached_proxies_json: ?[]u8 = null,
    cached_rules_json: ?[]u8 = null,
    cached_conns_json: ?[]u8 = null,
    first_activate: bool = true,
    core_running_cached: bool = false,

    pub fn init(allocator: std.mem.Allocator) !*App {
        const self = try allocator.create(App);
        const paths = try paths_mod.Paths.init(allocator);
        const settings = settings_mod.loadSettings(allocator, paths.settings_file);
        const profiles = profiles_mod.loadProfiles(allocator, paths.profiles_file);

        self.* = .{
            .allocator = allocator,
            .paths = paths,
            .settings = settings,
            .profiles = profiles,
            .core = mihomo.CoreManager.init(allocator),
        };
        if (ipc.getStatus()) |st| {
            self.core_running_cached = st.core_running;
            self.settings.setMode(allocator, st.modeSlice()) catch {};
            self.settings.system_proxy = st.sys_proxy;
            self.settings.tun_enabled = st.tun;
        }
        return self;
    }

    pub fn deinit(self: *App) void {
        self.stopStreams();
        if (self.core.core_bin) |b| self.allocator.free(b);
        c.zl_http_cleanup();
        if (self.cached_proxies_json) |b| self.allocator.free(b);
        if (self.cached_rules_json) |b| self.allocator.free(b);
        if (self.cached_conns_json) |b| self.allocator.free(b);
        for (self.profiles.items) |p| {
            self.allocator.free(p.id);
            self.allocator.free(p.name);
            self.allocator.free(p.url);
            self.allocator.free(p.file_path);
        }
        self.profiles.deinit(self.allocator);
        self.settings.deinit(self.allocator);
        self.paths.deinit(self.allocator);
        self.allocator.destroy(self);
    }

    pub fn isCoreRunning(self: *App) bool {
        if (ipc.getStatus()) |st| {
            self.core_running_cached = st.core_running;
            return st.core_running;
        }
        return false;
    }

    pub fn saveSettings(self: *App) void {
        settings_mod.saveSettings(self.allocator, self.paths.settings_file, self.settings) catch {};
    }

    pub fn saveProfiles(self: *App) void {
        profiles_mod.saveProfiles(self.allocator, self.paths.profiles_file, self.profiles.items) catch {};
    }

    pub fn startCore(self: *App) void {
        if (!ipc.restartCore()) {
            self.toast("未检测到 zlashd 后台服务，请通过 zlashd 启动");
            return;
        }
        _ = c.zl_timeout_add(700, onDelayedRefresh, self);
    }

    fn onDelayedRefresh(data: ?*anyopaque) callconv(.c) c_int {
        const self: *App = @ptrCast(@alignCast(data.?));
        if (self.win != null) {
            self.startStreams();
            ui_window.refreshAll(self);
        }
        return 0;
    }

    pub fn startStreams(self: *App) void {
        self.stopStreams();
        self.ws_traffic = api_stream.connectTraffic(self.allocator, &self.settings, onTrafficMsg, onWsClosedNoop, self);
        self.ws_logs = api_stream.connectLogs(self.allocator, &self.settings, onLogsMsg, onWsClosedNoop, self);
        self.ws_conns = api_stream.connectConnections(self.allocator, &self.settings, onConnsMsg, onWsClosedNoop, self);
    }

    pub fn stopStreams(self: *App) void {
        api_stream.close(self.ws_traffic);
        self.ws_traffic = null;
        api_stream.close(self.ws_logs);
        self.ws_logs = null;
        api_stream.close(self.ws_conns);
        self.ws_conns = null;
    }

    pub fn setMode(self: *App, new_mode: []const u8) void {
        self.settings.setMode(self.allocator, new_mode) catch return;
        self.saveSettings();
        if (!ipc.setMode(self.allocator, new_mode)) {
            api_config.patchMode(self.allocator, &self.settings, new_mode, noopHttpCb, null);
        }
        self.updateStatusViews();
        ui_window.syncModeButtons(self);
    }

    pub fn setSystemProxy(self: *App, enable: bool) void {
        self.settings.system_proxy = enable;
        self.saveSettings();
        if (ipc.setSysProxy(enable)) {
            self.toast(if (enable) "已开启系统代理" else "已关闭系统代理");
        } else {
            self.toast("未连接到 zlashd 后台服务");
        }
    }

    pub fn setTunEnabled(self: *App, enable: bool) void {
        if (!ipc.setTun(enable)) {
            self.toast("未获得 TUN 网络权限或后台未运行");
            self.suppress_settings_signal = true;
            if (self.settings_tun_row) |r| c.zl_switch_row_set_active(r, 0);
            self.suppress_settings_signal = false;
            return;
        }
        self.settings.tun_enabled = enable;
        self.saveSettings();
        _ = c.zl_timeout_add(700, onDelayedRefresh, self);
        self.toast(if (enable) "TUN 模式已开启并重启内核" else "TUN 模式已关闭并重启内核");
    }

    pub fn quitDaemonAndUi(self: *App) void {
        _ = ipc.quit();
        if (self.gtk_app) |ga| c.zl_app_quit(ga);
    }

    pub fn updateStatusViews(self: *App) void {
        const running = self.isCoreRunning();
        ui_window.updateSidebarStatus(self, running);
        if (self.settings_core_row) |row| {
            const bin = self.core.detectCoreBinary(self.settings.core_path) orelse "未找到 mihomo";
            const sub = std.fmt.allocPrintSentinel(
                self.allocator,
                "{s} · {s}",
                .{ if (running) "运行中 (zlashd)" else "未连接 zlashd", bin },
                0,
            ) catch return;
            defer self.allocator.free(sub);
            c.zl_action_row_set_subtitle(row, sub.ptr);
        }
    }

    pub fn toast(self: *App, msg: [:0]const u8) void {
        if (self.toast_overlay) |ov| {
            c.zl_toast_overlay_show(ov, msg.ptr, 3);
        }
    }

    pub fn showWindow(self: *App) void {
        if (self.win) |w| {
            c.zl_window_present(w);
        } else {
            ui_window.buildWindow(self);
            if (self.win) |w| c.zl_window_present(w);
            self.startStreams();
            ui_window.refreshAll(self);
        }
    }
};

fn noopHttpCb(_: c_int, _: ?[*]const u8, _: usize, _: ?[*:0]const u8, _: ?*anyopaque) callconv(.c) void {}
fn onWsClosedNoop(_: ?*anyopaque) callconv(.c) void {}

const TrafficPayload = struct { up: u64 = 0, down: u64 = 0 };

fn onTrafficMsg(text: [*]const u8, len: usize, user_data: ?*anyopaque) callconv(.c) void {
    const self: *App = @ptrCast(@alignCast(user_data.?));
    const parsed = std.json.parseFromSlice(TrafficPayload, self.allocator, text[0..len], .{
        .ignore_unknown_fields = true,
    }) catch return;
    defer parsed.deinit();

    const up = parsed.value.up;
    const down = parsed.value.down;

    std.mem.copyForwards(u64, self.traffic_up[0 .. TRAFFIC_SAMPLES - 1], self.traffic_up[1..TRAFFIC_SAMPLES]);
    std.mem.copyForwards(u64, self.traffic_down[0 .. TRAFFIC_SAMPLES - 1], self.traffic_down[1..TRAFFIC_SAMPLES]);
    self.traffic_up[TRAFFIC_SAMPLES - 1] = up;
    self.traffic_down[TRAFFIC_SAMPLES - 1] = down;

    const up_s = format.formatSpeed(self.allocator, up) catch return;
    defer self.allocator.free(up_s);
    const dn_s = format.formatSpeed(self.allocator, down) catch return;
    defer self.allocator.free(dn_s);

    if (self.sidebar_speed_label) |lbl| {
        const line = std.fmt.allocPrintSentinel(self.allocator, "↑ {s}  ↓ {s}", .{ up_s, dn_s }, 0) catch return;
        defer self.allocator.free(line);
        c.zl_label_set_text(lbl, line.ptr);
    }
    if (self.conn_speed_up_label) |lbl| {
        const s = std.fmt.allocPrintSentinel(self.allocator, "↑ {s}", .{up_s}, 0) catch return;
        defer self.allocator.free(s);
        c.zl_label_set_text(lbl, s.ptr);
    }
    if (self.conn_speed_down_label) |lbl| {
        const s = std.fmt.allocPrintSentinel(self.allocator, "↓ {s}", .{dn_s}, 0) catch return;
        defer self.allocator.free(s);
        c.zl_label_set_text(lbl, s.ptr);
    }
    if (self.conn_graph) |g| c.zl_widget_queue_draw(g);
}

const LogPayload = struct { type: []const u8 = "info", payload: []const u8 = "" };

fn onLogsMsg(text: [*]const u8, len: usize, user_data: ?*anyopaque) callconv(.c) void {
    const self: *App = @ptrCast(@alignCast(user_data.?));
    if (self.logs_paused) return;
    const tv = self.logs_view orelse return;

    const parsed = std.json.parseFromSlice(LogPayload, self.allocator, text[0..len], .{
        .ignore_unknown_fields = true,
    }) catch return;
    defer parsed.deinit();

    const filter_idx = if (self.logs_level_dd) |dd| c.zl_dropdown_get_selected(dd) else 0;
    const lvl = parsed.value.type;
    if (filter_idx == 1 and !std.mem.eql(u8, lvl, "debug")) return;
    if (filter_idx == 2 and !std.mem.eql(u8, lvl, "info")) return;
    if (filter_idx == 3 and !std.mem.eql(u8, lvl, "warning")) return;
    if (filter_idx == 4 and !std.mem.eql(u8, lvl, "error")) return;

    const line = std.fmt.allocPrintSentinel(self.allocator, "[{s}] {s}", .{ lvl, parsed.value.payload }, 0) catch return;
    defer self.allocator.free(line);
    c.zl_text_view_append_line(tv, line.ptr, 500);
    if (self.logs_scrolled) |sc| c.zl_scrolled_scroll_bottom(sc);
}

fn onConnsMsg(text: [*]const u8, len: usize, user_data: ?*anyopaque) callconv(.c) void {
    const self: *App = @ptrCast(@alignCast(user_data.?));
    if (self.cached_conns_json) |old| self.allocator.free(old);
    self.cached_conns_json = self.allocator.dupe(u8, text[0..len]) catch null;
    ui_window.renderConnections(self);
}
