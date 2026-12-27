#define _POSIX_C_SOURCE 200809L
#include "zlash_c.h"
#include <gio/gio.h>
#include <glib.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* ════════════════════════════════════════════════════════════════════════
 * Headless GLib MainLoop, Environment, Path & GDBus Daemon IPC
 * ════════════════════════════════════════════════════════════════════════ */

static GMainLoop *g_daemon_loop = NULL;

void zl_main_loop_run(void) {
    if (!g_daemon_loop) {
        g_daemon_loop = g_main_loop_new(NULL, FALSE);
    }
    g_main_loop_run(g_daemon_loop);
    g_main_loop_unref(g_daemon_loop);
    g_daemon_loop = NULL;
}

void zl_main_loop_quit(void) {
    if (g_daemon_loop && g_main_loop_is_running(g_daemon_loop)) {
        g_main_loop_quit(g_daemon_loop);
    }
}

void zl_setenv_default(const char *name, const char *value) {
    if (!name || !value) return;
    setenv(name, value, 0);
}

char *zl_get_self_dir(void) {
    char buf[4096];
    ssize_t n = readlink("/proc/self/exe", buf, sizeof(buf) - 1);
    if (n <= 0) return g_strdup(".");
    buf[n] = '\0';
    return g_path_get_dirname(buf);
}

#define DAEMON_BUS_NAME "io.github.kregonia.zlash.Daemon"
#define DAEMON_OBJ_PATH "/io/github/kregonia/zlash/Daemon"

static const char *DAEMON_INTROSPECTION_XML =
    "<node>"
    "  <interface name='io.github.kregonia.zlash.Daemon'>"
    "    <method name='Command'>"
    "      <arg name='cmd' type='s' direction='in'/>"
    "      <arg name='arg' type='s' direction='in'/>"
    "      <arg name='code' type='i' direction='out'/>"
    "    </method>"
    "    <method name='GetStatus'>"
    "      <arg name='core_running' type='b' direction='out'/>"
    "      <arg name='mode' type='s' direction='out'/>"
    "      <arg name='sys_proxy' type='b' direction='out'/>"
    "      <arg name='tun' type='b' direction='out'/>"
    "    </method>"
    "  </interface>"
    "</node>";

typedef struct {
    ZlDaemonCmdCb cmd_cb;
    ZlDaemonStatusCb status_cb;
    void *user_data;
    GDBusConnection *conn;
    guint bus_name_id;
    guint reg_id;
    GDBusNodeInfo *node_info;
} DaemonIpcState;

static DaemonIpcState g_ipc = {0};

static void daemon_method_call(
    GDBusConnection *conn,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *method_name,
    GVariant *parameters,
    GDBusMethodInvocation *invocation,
    gpointer user_data
) {
    if (strcmp(method_name, "Command") == 0) {
        const gchar *cmd = NULL;
        const gchar *arg = NULL;
        g_variant_get(parameters, "(&s&s)", &cmd, &arg);
        int rc = 0;
        if (g_ipc.cmd_cb && cmd) {
            rc = g_ipc.cmd_cb(cmd, arg ? arg : "", g_ipc.user_data);
        }
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(i)", rc));
    } else if (strcmp(method_name, "GetStatus") == 0) {
        int core_running = 0, sys_proxy = 0, tun = 0;
        char mode_buf[32] = "rule";
        if (g_ipc.status_cb) {
            g_ipc.status_cb(&core_running, mode_buf, sizeof(mode_buf), &sys_proxy, &tun, g_ipc.user_data);
        }
        g_dbus_method_invocation_return_value(
            invocation,
            g_variant_new("(bsbb)", core_running ? TRUE : FALSE, mode_buf, sys_proxy ? TRUE : FALSE, tun ? TRUE : FALSE)
        );
    } else {
        g_dbus_method_invocation_return_value(invocation, NULL);
    }
}

static const GDBusInterfaceVTable daemon_vtable = {
    .method_call = daemon_method_call,
    .get_property = NULL,
    .set_property = NULL,
};

static void on_daemon_bus_acquired(GDBusConnection *conn, const gchar *name, gpointer user_data) {
    g_ipc.conn = g_object_ref(conn);
    g_ipc.node_info = g_dbus_node_info_new_for_xml(DAEMON_INTROSPECTION_XML, NULL);
    g_ipc.reg_id = g_dbus_connection_register_object(
        conn,
        DAEMON_OBJ_PATH,
        g_ipc.node_info->interfaces[0],
        &daemon_vtable,
        NULL,
        NULL,
        NULL
    );
}

int zl_daemon_ipc_start(ZlDaemonCmdCb cmd_cb, ZlDaemonStatusCb status_cb, void *user_data) {
    if (g_ipc.bus_name_id) return 0;
    g_ipc.cmd_cb = cmd_cb;
    g_ipc.status_cb = status_cb;
    g_ipc.user_data = user_data;
    g_ipc.bus_name_id = g_bus_own_name(
        G_BUS_TYPE_SESSION,
        DAEMON_BUS_NAME,
        G_BUS_NAME_OWNER_FLAGS_NONE,
        on_daemon_bus_acquired,
        NULL,
        NULL,
        NULL,
        NULL
    );
    return g_ipc.bus_name_id ? 0 : -1;
}

void zl_daemon_ipc_stop(void) {
    if (g_ipc.conn) {
        if (g_ipc.reg_id) g_dbus_connection_unregister_object(g_ipc.conn, g_ipc.reg_id);
        g_object_unref(g_ipc.conn);
        g_ipc.conn = NULL;
    }
    if (g_ipc.bus_name_id) {
        g_bus_unown_name(g_ipc.bus_name_id);
        g_ipc.bus_name_id = 0;
    }
    if (g_ipc.node_info) {
        g_dbus_node_info_unref(g_ipc.node_info);
        g_ipc.node_info = NULL;
    }
}

int zl_daemon_ipc_call(const char *cmd, const char *arg) {
    GError *err = NULL;
    GDBusConnection *conn = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &err);
    if (!conn) {
        if (err) g_error_free(err);
        return -1;
    }
    GVariant *res = g_dbus_connection_call_sync(
        conn,
        DAEMON_BUS_NAME,
        DAEMON_OBJ_PATH,
        DAEMON_BUS_NAME,
        "Command",
        g_variant_new("(ss)", cmd ? cmd : "", arg ? arg : ""),
        G_VARIANT_TYPE("(i)"),
        G_DBUS_CALL_FLAGS_NO_AUTO_START,
        2000,
        NULL,
        &err
    );
    g_object_unref(conn);
    if (!res) {
        if (err) g_error_free(err);
        return -1;
    }
    gint32 code = 0;
    g_variant_get(res, "(i)", &code);
    g_variant_unref(res);
    return (int)code;
}

int zl_daemon_ipc_get_status(
    int *core_running,
    char *mode_buf,
    size_t mode_buf_len,
    int *sys_proxy,
    int *tun
) {
    GError *err = NULL;
    GDBusConnection *conn = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, &err);
    if (!conn) {
        if (err) g_error_free(err);
        return -1;
    }
    GVariant *res = g_dbus_connection_call_sync(
        conn,
        DAEMON_BUS_NAME,
        DAEMON_OBJ_PATH,
        DAEMON_BUS_NAME,
        "GetStatus",
        NULL,
        G_VARIANT_TYPE("(bsbb)"),
        G_DBUS_CALL_FLAGS_NO_AUTO_START,
        2000,
        NULL,
        &err
    );
    g_object_unref(conn);
    if (!res) {
        if (err) g_error_free(err);
        return -1;
    }
    gboolean cr = FALSE, sp = FALSE, tn = FALSE;
    const gchar *mode = NULL;
    g_variant_get(res, "(b&sbb)", &cr, &mode, &sp, &tn);
    if (core_running) *core_running = cr ? 1 : 0;
    if (sys_proxy) *sys_proxy = sp ? 1 : 0;
    if (tun) *tun = tn ? 1 : 0;
    if (mode_buf && mode_buf_len > 0 && mode) {
        g_strlcpy(mode_buf, mode, mode_buf_len);
    }
    g_variant_unref(res);
    return 0;
}
