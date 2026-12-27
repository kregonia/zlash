const std = @import("std");
const c = @import("../../../ffi/c.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

pub fn buildPage(app: *App) *anyopaque {
    const page = c.zl_prefs_page_new();

    const core_group = c.zl_prefs_group_new("运行状态", null);
    const core_row = c.zl_action_row_new("Mihomo 内核", "检测中...");
    app.settings_core_row = core_row;
    const restart_btn = c.zl_button_new_label("重启内核");
    c.zl_widget_set_valign(restart_btn, c.ALIGN_CENTER);
    c.zl_button_connect_clicked(restart_btn, onRestartCore, app);
    c.zl_action_row_add_suffix(core_row, restart_btn);
    c.zl_prefs_group_add(core_group, core_row);
    c.zl_prefs_page_add(page, core_group);

    const proxy_group = c.zl_prefs_group_new("代理模式与系统集成", null);
    const sys_row = c.zl_switch_row_new("系统代理", "同步配置 GNOME/GTK 系统代理与 ~/.config/zlash/proxy.env");
    app.settings_sysproxy_row = sys_row;
    const tun_row = c.zl_switch_row_new("TUN 虚拟网卡模式", "接管全局 TCP/UDP 流量（需要内核 cap_net_admin 权限）");
    app.settings_tun_row = tun_row;

    const cap_btn = c.zl_button_new_label("授权 TUN 权限");
    c.zl_widget_set_valign(cap_btn, c.ALIGN_CENTER);
    c.zl_widget_add_css_class(cap_btn, "flat");
    c.zl_button_connect_clicked(cap_btn, onGrantTunCap, app);
    c.zl_action_row_add_suffix(tun_row, cap_btn);
    app.settings_tun_cap_btn = cap_btn;

    app.suppress_settings_signal = true;
    c.zl_switch_row_set_active(sys_row, if (app.settings.system_proxy) 1 else 0);
    c.zl_switch_row_set_active(tun_row, if (app.settings.tun_enabled) 1 else 0);
    app.suppress_settings_signal = false;

    c.zl_switch_row_connect_notify(sys_row, onSysProxyToggled, app);
    c.zl_switch_row_connect_notify(tun_row, onTunToggled, app);

    c.zl_prefs_group_add(proxy_group, sys_row);
    c.zl_prefs_group_add(proxy_group, tun_row);
    c.zl_prefs_page_add(page, proxy_group);

    const net_group = c.zl_prefs_group_new("网络与端口", "修改后点击下方「保存并重启内核」生效");
    const mixed_row = c.zl_spin_row_new("混合代理端口 (mixed-port)", 1024, 65535, 1);
    c.zl_spin_row_set_value(mixed_row, @floatFromInt(app.settings.mixed_port));
    app.settings_mixed_port_row = mixed_row;

    const ctrl_row = c.zl_spin_row_new("控制 API 端口 (external-controller)", 1024, 65535, 1);
    c.zl_spin_row_set_value(ctrl_row, @floatFromInt(app.settings.controller_port));
    app.settings_ctrl_port_row = ctrl_row;

    const lan_row = c.zl_switch_row_new("允许局域网连接 (allow-lan)", null);
    c.zl_switch_row_set_active(lan_row, if (app.settings.allow_lan) 1 else 0);
    app.settings_lan_row = lan_row;

    const ipv6_row = c.zl_switch_row_new("启用 IPv6", null);
    c.zl_switch_row_set_active(ipv6_row, if (app.settings.ipv6) 1 else 0);
    app.settings_ipv6_row = ipv6_row;

    c.zl_prefs_group_add(net_group, mixed_row);
    c.zl_prefs_group_add(net_group, ctrl_row);
    c.zl_prefs_group_add(net_group, lan_row);
    c.zl_prefs_group_add(net_group, ipv6_row);
    c.zl_prefs_page_add(page, net_group);

    const gen_group = c.zl_prefs_group_new("常规与内核路径", null);
    const lw_row = c.zl_action_row_new("双进程轻量常驻", "关闭窗口后 zlash-ui 自动退出释放全部内存，仅保留 zlashd 托盘守护");
    const quit_btn = c.zl_button_new_label("退出后台服务");
    c.zl_widget_add_css_class(quit_btn, "destructive-action");
    c.zl_widget_set_valign(quit_btn, c.ALIGN_CENTER);
    c.zl_button_connect_clicked(quit_btn, onQuitDaemon, app);
    c.zl_action_row_add_suffix(lw_row, quit_btn);

    const path_row = c.zl_entry_row_new("自定义 Mihomo 路径（留空自动检测）");
    const cp_z = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{app.settings.core_path}, 0) catch null;
    if (cp_z) |z| {
        c.zl_entry_row_set_text(path_row, z.ptr);
        app.allocator.free(z);
    }
    app.settings_core_path_row = path_row;

    const apply_row = c.zl_action_row_new("应用网络与内核配置", "写入 settings.json 并重启 mihomo");
    const apply_btn = c.zl_button_new_label("保存并重启内核");
    c.zl_widget_add_css_class(apply_btn, "suggested-action");
    c.zl_widget_set_valign(apply_btn, c.ALIGN_CENTER);
    c.zl_button_connect_clicked(apply_btn, onApplyClicked, app);
    c.zl_action_row_add_suffix(apply_row, apply_btn);

    c.zl_prefs_group_add(gen_group, lw_row);
    c.zl_prefs_group_add(gen_group, path_row);
    c.zl_prefs_group_add(gen_group, apply_row);
    c.zl_prefs_page_add(page, gen_group);

    app.updateStatusViews();
    return page;
}

fn onRestartCore(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    app.startCore();
    app.toast("内核已重启");
}

fn onSysProxyToggled(active: c_int, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.suppress_settings_signal) return;
    app.setSystemProxy(active != 0);
}

fn onTunToggled(active: c_int, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.suppress_settings_signal) return;
    app.setTunEnabled(active != 0);
}

fn onGrantTunCap(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.core.grantTunCaps(app.settings.core_path)) {
        app.toast("TUN 权限授权成功");
    } else {
        app.toast("TUN 权限授权失败或已取消");
    }
}

fn onQuitDaemon(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    app.quitDaemonAndUi();
}

fn onApplyClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    if (app.settings_mixed_port_row) |r| {
        app.settings.mixed_port = @intFromFloat(c.zl_spin_row_get_value(r));
    }
    if (app.settings_ctrl_port_row) |r| {
        app.settings.controller_port = @intFromFloat(c.zl_spin_row_get_value(r));
    }
    if (app.settings_lan_row) |r| {
        app.settings.allow_lan = c.zl_switch_row_get_active(r) != 0;
    }
    if (app.settings_ipv6_row) |r| {
        app.settings.ipv6 = c.zl_switch_row_get_active(r) != 0;
    }
    if (app.settings_core_path_row) |r| {
        const s = std.mem.span(c.zl_entry_row_get_text(r));
        app.settings.setCorePath(app.allocator, s) catch {};
    }
    app.saveSettings();
    app.startCore();
    app.toast("设置已保存并重启内核");
}
