const std = @import("std");
const c = @import("../ffi/c.zig");
const client = @import("client.zig");

pub fn connect(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    path: []const u8,
    on_msg: c.WsMsgCb,
    on_close: c.WsCloseCb,
    user_data: ?*anyopaque,
) ?*c.ZlWs {
    const url = client.buildWsUrl(allocator, settings, path) catch return null;
    defer allocator.free(url);
    const sec = client.secretZ(allocator, settings) catch return null;
    defer if (sec) |s| allocator.free(s);
    return c.zl_ws_connect(url.ptr, if (sec) |s| s.ptr else null, on_msg, on_close, user_data);
}

pub fn connectTraffic(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    on_msg: c.WsMsgCb,
    on_close: c.WsCloseCb,
    user_data: ?*anyopaque,
) ?*c.ZlWs {
    return connect(allocator, settings, "/traffic", on_msg, on_close, user_data);
}

pub fn connectLogs(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    on_msg: c.WsMsgCb,
    on_close: c.WsCloseCb,
    user_data: ?*anyopaque,
) ?*c.ZlWs {
    return connect(allocator, settings, "/logs?level=debug", on_msg, on_close, user_data);
}

pub fn connectConnections(
    allocator: std.mem.Allocator,
    settings: *const client.Settings,
    on_msg: c.WsMsgCb,
    on_close: c.WsCloseCb,
    user_data: ?*anyopaque,
) ?*c.ZlWs {
    return connect(allocator, settings, "/connections", on_msg, on_close, user_data);
}

pub fn close(ws: ?*c.ZlWs) void {
    if (ws) |w| c.zl_ws_close(w);
}
