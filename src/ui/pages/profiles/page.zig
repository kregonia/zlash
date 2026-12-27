const std = @import("std");
const c = @import("../../../ffi/c.zig");
const profiles_mod = @import("../../../core/profiles.zig");
const api_sub = @import("../../../api/subscription.zig");
const app_mod = @import("../../../app.zig");
const App = app_mod.App;

extern "c" fn time(t: ?*i64) i64;

pub fn buildPage(app: *App) *anyopaque {
    const outer = c.zl_box_new(1, 12);
    c.zl_widget_set_margin(outer, 14, 14, 16, 16);

    const bar = c.zl_box_new(0, 8);
    const add_btn = c.zl_button_new_label("添加订阅");
    c.zl_widget_add_css_class(add_btn, "suggested-action");
    c.zl_button_connect_clicked(add_btn, onAddClicked, app);

    const merge_btn = c.zl_button_new_label("编辑覆写 (Merge)");
    c.zl_button_connect_clicked(merge_btn, onMergeClicked, app);

    const import_btn = c.zl_button_new_label("从 Clash Verge 导入");
    c.zl_button_connect_clicked(import_btn, onImportClicked, app);

    c.zl_box_append(bar, add_btn);
    c.zl_box_append(bar, merge_btn);
    c.zl_box_append(bar, import_btn);
    c.zl_box_append(outer, bar);

    const sc = c.zl_scrolled_new();
    c.zl_scrolled_set_vexpand(sc, 1);
    const list_box = c.zl_box_new(1, 8);
    app.profiles_list_box = list_box;
    c.zl_scrolled_set_child(sc, list_box);
    c.zl_box_append(outer, sc);

    render(app);
    return outer;
}

pub fn render(app: *App) void {
    const list_box = app.profiles_list_box orelse return;
    c.zl_box_remove_all(list_box);

    if (app.profiles.items.len == 0) {
        const empty = c.zl_label_new("还没有订阅配置。\n点击「添加订阅」导入链接，或点击「从 Clash Verge 导入」一键迁移现有配置。");
        c.zl_widget_add_css_class(empty, "dim-label");
        c.zl_widget_set_margin(empty, 40, 0, 0, 0);
        c.zl_box_append(list_box, empty);
        return;
    }

    const group = c.zl_prefs_group_new("订阅配置", "点击启用后自动合并 Merge 覆写并重载 mihomo 内核");
    for (app.profiles.items, 0..) |p, idx| {
        const is_active = std.mem.eql(u8, p.id, app.settings.active_profile_id) or
            (app.settings.active_profile_id.len == 0 and idx == 0);

        const title = std.fmt.allocPrintSentinel(
            app.allocator,
            "{s}{s}",
            .{ if (is_active) "✓ " else "", p.name },
            0,
        ) catch continue;
        defer app.allocator.free(title);

        const sub = if (p.url.len > 0)
            std.fmt.allocPrintSentinel(app.allocator, "{s}", .{p.url}, 0) catch continue
        else
            std.fmt.allocPrintSentinel(app.allocator, "本地文件: {s}", .{p.file_path}, 0) catch continue;
        defer app.allocator.free(sub);

        const row = c.zl_action_row_new(title.ptr, sub.ptr);

        if (!is_active) {
            const use_btn = c.zl_button_new_label("启用");
            c.zl_widget_set_valign(use_btn, c.ALIGN_CENTER);
            const c1 = app.allocator.create(ProfileIdxCtx) catch continue;
            c1.* = .{ .app = app, .index = idx };
            c.zl_button_connect_clicked_owned(use_btn, onActivateProfile, c1, destroyProfileIdxCtx);
            c.zl_action_row_add_suffix(row, use_btn);
        }
        if (p.url.len > 0) {
            const upd_btn = c.zl_button_new_icon("view-refresh-symbolic", "更新订阅");
            c.zl_widget_set_valign(upd_btn, c.ALIGN_CENTER);
            c.zl_widget_add_css_class(upd_btn, "flat");
            const c2 = app.allocator.create(ProfileIdxCtx) catch continue;
            c2.* = .{ .app = app, .index = idx };
            c.zl_button_connect_clicked_owned(upd_btn, onUpdateProfile, c2, destroyProfileIdxCtx);
            c.zl_action_row_add_suffix(row, upd_btn);
        }
        const edit_btn = c.zl_button_new_icon("document-edit-symbolic", "编辑 YAML");
        c.zl_widget_set_valign(edit_btn, c.ALIGN_CENTER);
        c.zl_widget_add_css_class(edit_btn, "flat");
        const c3 = app.allocator.create(ProfileIdxCtx) catch continue;
        c3.* = .{ .app = app, .index = idx };
        c.zl_button_connect_clicked_owned(edit_btn, onEditProfile, c3, destroyProfileIdxCtx);
        c.zl_action_row_add_suffix(row, edit_btn);

        const del_btn = c.zl_button_new_icon("user-trash-symbolic", "删除");
        c.zl_widget_set_valign(del_btn, c.ALIGN_CENTER);
        c.zl_widget_add_css_class(del_btn, "flat");
        const c4 = app.allocator.create(ProfileIdxCtx) catch continue;
        c4.* = .{ .app = app, .index = idx };
        c.zl_button_connect_clicked_owned(del_btn, onDeleteProfile, c4, destroyProfileIdxCtx);
        c.zl_action_row_add_suffix(row, del_btn);

        c.zl_prefs_group_add(group, row);
    }
    c.zl_box_append(list_box, group);
}

const ProfileIdxCtx = struct { app: *App, index: usize };
fn destroyProfileIdxCtx(data: ?*anyopaque) callconv(.c) void {
    const ctx: *ProfileIdxCtx = @ptrCast(@alignCast(data orelse return));
    ctx.app.allocator.destroy(ctx);
}
const DownloadCtx = struct { app: *App, name: []u8, url: []u8, update_index: ?usize };

fn onAddClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    c.zl_show_add_profile_dialog(app.win, onAddSubmitted, app);
}

fn onAddSubmitted(name_ptr: ?[*:0]const u8, url_ptr: ?[*:0]const u8, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    const raw_name = if (name_ptr) |p| std.mem.span(p) else "";
    const raw_url = if (url_ptr) |p| std.mem.span(p) else "";
    if (raw_url.len == 0) {
        app.toast("订阅链接不能为空");
        return;
    }

    const dctx = app.allocator.create(DownloadCtx) catch return;
    dctx.* = .{
        .app = app,
        .name = app.allocator.dupe(u8, if (raw_name.len > 0) raw_name else "新订阅") catch return,
        .url = app.allocator.dupe(u8, raw_url) catch return,
        .update_index = null,
    };
    app.toast("正在下载订阅...");
    api_sub.download(app.allocator, dctx.url, onSubscriptionDownloaded, dctx);
}

fn onSubscriptionDownloaded(
    status: c_int,
    body: ?[*]const u8,
    body_len: usize,
    err_msg: ?[*:0]const u8,
    user_data: ?*anyopaque,
) callconv(.c) void {
    const dctx: *DownloadCtx = @ptrCast(@alignCast(user_data.?));
    const app = dctx.app;
    defer {
        app.allocator.free(dctx.name);
        app.allocator.free(dctx.url);
        app.allocator.destroy(dctx);
    }

    if (err_msg != null or status < 200 or status >= 300 or body == null or body_len == 0) {
        app.toast("订阅下载失败，请检查网络或链接");
        return;
    }
    if (c.zl_yaml_validate_string(body.?, body_len) == 0) {
        app.toast("订阅内容不是有效的 Clash YAML 配置");
        return;
    }

    const now_ts: i64 = time(null);
    if (dctx.update_index) |idx| {
        if (idx < app.profiles.items.len) {
            const fp = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{app.profiles.items[idx].file_path}, 0) catch return;
            defer app.allocator.free(fp);
            _ = c.zl_file_write(fp.ptr, body.?, body_len);
            app.profiles.items[idx].updated_at = now_ts;
            app.saveProfiles();
            if (std.mem.eql(u8, app.profiles.items[idx].id, app.settings.active_profile_id)) app.startCore();
            render(app);
            app.toast("订阅更新成功");
        }
        return;
    }

    const id = std.fmt.allocPrint(app.allocator, "sub-{d}", .{now_ts}) catch return;
    const fp = std.fmt.allocPrintSentinel(app.allocator, "{s}/{s}.yaml", .{ app.paths.profiles_dir, id }, 0) catch return;
    defer app.allocator.free(fp);
    if (c.zl_file_write(fp.ptr, body.?, body_len) != 0) {
        app.toast("写入订阅文件失败");
        return;
    }

    app.profiles.append(app.allocator, .{
        .id = id,
        .name = app.allocator.dupe(u8, dctx.name) catch return,
        .url = app.allocator.dupe(u8, dctx.url) catch return,
        .file_path = app.allocator.dupe(u8, fp) catch return,
        .updated_at = now_ts,
    }) catch return;

    app.settings.setActiveProfileId(app.allocator, id) catch {};
    app.saveProfiles();
    app.saveSettings();
    app.startCore();
    render(app);
    app.toast("订阅已导入并启用");
}

fn onActivateProfile(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *ProfileIdxCtx = @ptrCast(@alignCast(data.?));
    if (ctx.index >= ctx.app.profiles.items.len) return;
    const id = ctx.app.profiles.items[ctx.index].id;
    ctx.app.settings.setActiveProfileId(ctx.app.allocator, id) catch return;
    ctx.app.saveSettings();
    ctx.app.startCore();
    render(ctx.app);
    ctx.app.toast("已切换配置并重启内核");
}

fn onUpdateProfile(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *ProfileIdxCtx = @ptrCast(@alignCast(data.?));
    if (ctx.index >= ctx.app.profiles.items.len) return;
    const p = ctx.app.profiles.items[ctx.index];
    const dctx = ctx.app.allocator.create(DownloadCtx) catch return;
    dctx.* = .{
        .app = ctx.app,
        .name = ctx.app.allocator.dupe(u8, p.name) catch return,
        .url = ctx.app.allocator.dupe(u8, p.url) catch return,
        .update_index = ctx.index,
    };
    ctx.app.toast("正在更新订阅...");
    api_sub.download(ctx.app.allocator, dctx.url, onSubscriptionDownloaded, dctx);
}

fn onDeleteProfile(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *ProfileIdxCtx = @ptrCast(@alignCast(data.?));
    const app = ctx.app;
    if (ctx.index >= app.profiles.items.len) return;
    const removed = app.profiles.orderedRemove(ctx.index);
    const fp = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{removed.file_path}, 0) catch null;
    if (fp) |f| {
        _ = c.zl_file_remove(f.ptr);
        app.allocator.free(f);
    }
    app.allocator.free(removed.id);
    app.allocator.free(removed.name);
    app.allocator.free(removed.url);
    app.allocator.free(removed.file_path);
    app.saveProfiles();
    render(app);
    app.toast("订阅已删除");
}

var g_edit_target_path: ?[:0]u8 = null;

fn onMergeClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    openEditorForPath(app, "编辑全局覆写 (merge.yaml)", app.paths.merge_file);
}

fn onEditProfile(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const ctx: *ProfileIdxCtx = @ptrCast(@alignCast(data.?));
    if (ctx.index >= ctx.app.profiles.items.len) return;
    const p = ctx.app.profiles.items[ctx.index];
    const fp = std.fmt.allocPrintSentinel(ctx.app.allocator, "{s}", .{p.file_path}, 0) catch return;
    defer ctx.app.allocator.free(fp);
    openEditorForPath(ctx.app, "编辑订阅 YAML", fp);
}

fn openEditorForPath(app: *App, title: [:0]const u8, path: [:0]const u8) void {
    if (g_edit_target_path) |old| app.allocator.free(old);
    g_edit_target_path = std.fmt.allocPrintSentinel(app.allocator, "{s}", .{path}, 0) catch return;
    var len: usize = 0;
    const raw = c.zl_file_read(path.ptr, &len);
    defer if (raw) |r| c.zl_free(r);
    const init_z = if (raw) |r|
        std.fmt.allocPrintSentinel(app.allocator, "{s}", .{r[0..len]}, 0) catch return
    else
        std.fmt.allocPrintSentinel(app.allocator, "", .{}, 0) catch return;
    defer app.allocator.free(init_z);
    c.zl_show_editor_dialog(app.win, title.ptr, init_z.ptr, onEditorSaved, app);
}

fn onEditorSaved(text_ptr: ?[*:0]const u8, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    const target = g_edit_target_path orelse return;
    const text = if (text_ptr) |p| std.mem.span(p) else "";
    if (text.len > 0 and c.zl_yaml_validate_string(text.ptr, text.len) == 0) {
        app.toast("YAML 语法校验未通过，未保存");
        return;
    }
    if (c.zl_file_write(target.ptr, text.ptr, text.len) == 0) {
        app.startCore();
        app.toast("已保存并重载内核");
    } else {
        app.toast("保存失败");
    }
}

fn onImportClicked(_: ?*anyopaque, data: ?*anyopaque) callconv(.c) void {
    const app: *App = @ptrCast(@alignCast(data.?));
    const imported = profiles_mod.importFromClashVerge(app.allocator, &app.paths) catch {
        app.toast("导入失败");
        return;
    } orelse {
        app.toast("未找到 Clash Verge 配置文件");
        return;
    };

    for (app.profiles.items, 0..) |p, idx| {
        if (std.mem.eql(u8, p.id, imported.id)) {
            app.allocator.free(p.id);
            app.allocator.free(p.name);
            app.allocator.free(p.url);
            app.allocator.free(p.file_path);
            app.profiles.items[idx] = imported;
            app.settings.setActiveProfileId(app.allocator, imported.id) catch {};
            app.saveProfiles();
            app.saveSettings();
            app.startCore();
            render(app);
            app.toast("已从 Clash Verge 更新导入并启用");
            return;
        }
    }

    app.profiles.append(app.allocator, imported) catch return;
    app.settings.setActiveProfileId(app.allocator, imported.id) catch {};
    app.saveProfiles();
    app.saveSettings();
    app.startCore();
    render(app);
    app.toast("已从 Clash Verge 导入并启用");
}
