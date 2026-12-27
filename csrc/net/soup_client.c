#include "zlash_c.h"
#include <gio/gio.h>
#include <glib.h>
#include <libsoup/soup.h>

/* ════════════════════════════════════════════════════════════════════════
 * 3. libsoup-3.0 Async HTTP & WebSocket client
 * ════════════════════════════════════════════════════════════════════════ */

static SoupSession *g_soup_session = NULL;

void zl_http_init(void) {
    if (!g_soup_session) {
        g_soup_session = soup_session_new();
        soup_session_set_timeout(g_soup_session, 20);
    }
}

void zl_http_cleanup(void) {
    if (g_soup_session) {
        g_object_unref(g_soup_session);
        g_soup_session = NULL;
    }
}

typedef struct {
    ZlHttpCb cb;
    void *user_data;
    SoupMessage *msg;
} HttpReqCtx;

static void on_http_done(GObject *source, GAsyncResult *res, gpointer user_data) {
    HttpReqCtx *ctx = (HttpReqCtx *)user_data;
    GError *err = NULL;
    GBytes *bytes = soup_session_send_and_read_finish(SOUP_SESSION(source), res, &err);
    int status = (int)soup_message_get_status(ctx->msg);

    if (err) {
        if (ctx->cb) ctx->cb(status, NULL, 0, err->message, ctx->user_data);
        g_error_free(err);
    } else if (bytes) {
        gsize sz = 0;
        const char *data = (const char *)g_bytes_get_data(bytes, &sz);
        if (ctx->cb) ctx->cb(status, data ? data : "", (size_t)sz, NULL, ctx->user_data);
        g_bytes_unref(bytes);
    } else {
        if (ctx->cb) ctx->cb(status, "", 0, NULL, ctx->user_data);
    }

    g_object_unref(ctx->msg);
    g_free(ctx);
}

void zl_http_request(
    const char *method,
    const char *url,
    const char *auth_bearer,
    const char *user_agent,
    const char *body,
    size_t body_len,
    ZlHttpCb cb,
    void *user_data
) {
    zl_http_init();
    SoupMessage *msg = soup_message_new(method, url);
    if (!msg) {
        if (cb) cb(0, NULL, 0, "Invalid URL", user_data);
        return;
    }

    SoupMessageHeaders *hdrs = soup_message_get_request_headers(msg);
    if (auth_bearer && *auth_bearer) {
        char *val = g_strdup_printf("Bearer %s", auth_bearer);
        soup_message_headers_append(hdrs, "Authorization", val);
        g_free(val);
    }
    if (user_agent && *user_agent) {
        soup_message_headers_append(hdrs, "User-Agent", user_agent);
    }
    if (body && body_len > 0) {
        GBytes *b = g_bytes_new(body, body_len);
        soup_message_set_request_body_from_bytes(msg, "application/json", b);
        g_bytes_unref(b);
    }

    HttpReqCtx *ctx = g_new0(HttpReqCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    ctx->msg = msg;

    soup_session_send_and_read_async(g_soup_session, msg, G_PRIORITY_DEFAULT, NULL, on_http_done, ctx);
}

struct ZlWs {
    SoupWebsocketConnection *conn;
    GCancellable *cancellable;
    ZlWsMsgCb on_msg;
    ZlWsCloseCb on_close;
    void *user_data;
    gboolean closed_by_user;
    gboolean destroyed;
};

static void on_ws_message(SoupWebsocketConnection *conn, gint type, GBytes *message, gpointer user_data) {
    ZlWs *ws = (ZlWs *)user_data;
    if (ws->closed_by_user || !ws->on_msg) return;
    gsize sz = 0;
    const char *data = (const char *)g_bytes_get_data(message, &sz);
    if (data && sz > 0) {
        ws->on_msg(data, (size_t)sz, ws->user_data);
    }
}

static void on_ws_closed(SoupWebsocketConnection *conn, gpointer user_data) {
    ZlWs *ws = (ZlWs *)user_data;
    if (!ws->closed_by_user && ws->on_close) {
        ws->on_close(ws->user_data);
    }
}

static void on_ws_connected(GObject *source, GAsyncResult *res, gpointer user_data) {
    ZlWs *ws = (ZlWs *)user_data;
    GError *err = NULL;
    SoupWebsocketConnection *conn = soup_session_websocket_connect_finish(SOUP_SESSION(source), res, &err);
    if (!conn) {
        if (err) g_error_free(err);
        if (!ws->closed_by_user && ws->on_close) {
            ws->on_close(ws->user_data);
        }
        if (ws->closed_by_user && !ws->destroyed) {
            ws->destroyed = TRUE;
            if (ws->cancellable) g_object_unref(ws->cancellable);
            g_free(ws);
        }
        return;
    }

    if (ws->closed_by_user) {
        soup_websocket_connection_close(conn, SOUP_WEBSOCKET_CLOSE_NORMAL, NULL);
        g_object_unref(conn);
        if (!ws->destroyed) {
            ws->destroyed = TRUE;
            if (ws->cancellable) g_object_unref(ws->cancellable);
            g_free(ws);
        }
        return;
    }

    ws->conn = conn;
    g_signal_connect(conn, "message", G_CALLBACK(on_ws_message), ws);
    g_signal_connect(conn, "closed", G_CALLBACK(on_ws_closed), ws);
}

ZlWs *zl_ws_connect(
    const char *url,
    const char *auth_bearer,
    ZlWsMsgCb on_msg,
    ZlWsCloseCb on_close,
    void *user_data
) {
    zl_http_init();
    SoupMessage *msg = soup_message_new("GET", url);
    if (!msg) return NULL;

    if (auth_bearer && *auth_bearer) {
        SoupMessageHeaders *hdrs = soup_message_get_request_headers(msg);
        char *val = g_strdup_printf("Bearer %s", auth_bearer);
        soup_message_headers_append(hdrs, "Authorization", val);
        g_free(val);
    }

    ZlWs *ws = g_new0(ZlWs, 1);
    ws->cancellable = g_cancellable_new();
    ws->on_msg = on_msg;
    ws->on_close = on_close;
    ws->user_data = user_data;

    soup_session_websocket_connect_async(
        g_soup_session,
        msg,
        NULL,
        NULL,
        G_PRIORITY_DEFAULT,
        ws->cancellable,
        on_ws_connected,
        ws
    );
    g_object_unref(msg);
    return ws;
}

void zl_ws_close(ZlWs *ws) {
    if (!ws) return;
    ws->closed_by_user = TRUE;
    ws->on_msg = NULL;
    ws->on_close = NULL;
    if (ws->conn) {
        if (soup_websocket_connection_get_state(ws->conn) == SOUP_WEBSOCKET_STATE_OPEN) {
            soup_websocket_connection_close(ws->conn, SOUP_WEBSOCKET_CLOSE_NORMAL, NULL);
        }
        g_object_unref(ws->conn);
        ws->conn = NULL;
        if (ws->cancellable) g_object_unref(ws->cancellable);
        ws->destroyed = TRUE;
        g_free(ws);
    } else if (ws->cancellable) {
        g_cancellable_cancel(ws->cancellable);
    }
}

