#define _POSIX_C_SOURCE 200809L
#include "zlash_c.h"
#include <gio/gio.h>
#include <glib.h>
#include <math.h>
#include <string.h>
#include <unistd.h>

/* ════════════════════════════════════════════════════════════════════════
 * 4. GDBus StatusNotifierItem + DBusMenu Tray (native Wayland)
 * ════════════════════════════════════════════════════════════════════════ */

static const char *SNI_INTROSPECTION_XML =
    "<node>"
    "  <interface name='org.kde.StatusNotifierItem'>"
    "    <method name='Activate'>"
    "      <arg name='x' type='i' direction='in'/>"
    "      <arg name='y' type='i' direction='in'/>"
    "    </method>"
    "    <method name='SecondaryActivate'>"
    "      <arg name='x' type='i' direction='in'/>"
    "      <arg name='y' type='i' direction='in'/>"
    "    </method>"
    "    <method name='ContextMenu'>"
    "      <arg name='x' type='i' direction='in'/>"
    "      <arg name='y' type='i' direction='in'/>"
    "    </method>"
    "    <property name='Category' type='s' access='read'/>"
    "    <property name='Id' type='s' access='read'/>"
    "    <property name='Title' type='s' access='read'/>"
    "    <property name='Status' type='s' access='read'/>"
    "    <property name='IconName' type='s' access='read'/>"
    "    <property name='IconPixmap' type='a(iiay)' access='read'/>"
    "    <property name='ToolTip' type='(sa(iiay)ss)' access='read'/>"
    "    <property name='ItemIsMenu' type='b' access='read'/>"
    "    <property name='Menu' type='o' access='read'/>"
    "    <signal name='NewTitle'/>"
    "    <signal name='NewIcon'/>"
    "    <signal name='NewToolTip'/>"
    "    <signal name='NewStatus'><arg name='status' type='s'/></signal>"
    "  </interface>"
    "</node>";

static const char *DBUSMENU_INTROSPECTION_XML =
    "<node>"
    "  <interface name='com.canonical.dbusmenu'>"
    "    <method name='GetLayout'>"
    "      <arg name='parentId' type='i' direction='in'/>"
    "      <arg name='recursionDepth' type='i' direction='in'/>"
    "      <arg name='propertyNames' type='as' direction='in'/>"
    "      <arg name='revision' type='u' direction='out'/>"
    "      <arg name='layout' type='(ia{sv}av)' direction='out'/>"
    "    </method>"
    "    <method name='GetGroupProperties'>"
    "      <arg name='ids' type='ai' direction='in'/>"
    "      <arg name='propertyNames' type='as' direction='in'/>"
    "      <arg name='properties' type='a(ia{sv})' direction='out'/>"
    "    </method>"
    "    <method name='GetProperty'>"
    "      <arg name='id' type='i' direction='in'/>"
    "      <arg name='name' type='s' direction='in'/>"
    "      <arg name='value' type='v' direction='out'/>"
    "    </method>"
    "    <method name='Event'>"
    "      <arg name='id' type='i' direction='in'/>"
    "      <arg name='eventId' type='s' direction='in'/>"
    "      <arg name='data' type='v' direction='in'/>"
    "      <arg name='timestamp' type='u' direction='in'/>"
    "    </method>"
    "    <method name='AboutToShow'>"
    "      <arg name='id' type='i' direction='in'/>"
    "      <arg name='needUpdate' type='b' direction='out'/>"
    "    </method>"
    "    <property name='Version' type='u' access='read'/>"
    "    <property name='TextDirection' type='s' access='read'/>"
    "    <property name='Status' type='s' access='read'/>"
    "    <signal name='LayoutUpdated'>"
    "      <arg name='revision' type='u'/>"
    "      <arg name='parent' type='i'/>"
    "    </signal>"
    "  </interface>"
    "</node>";

typedef struct {
    ZlTrayCb cb;
    void *user_data;
    GDBusConnection *conn;
    guint bus_name_id;
    guint watcher_id;
    guint sni_reg_id;
    guint menu_reg_id;
    GDBusNodeInfo *sni_info;
    GDBusNodeInfo *menu_info;
    char *bus_name;
    char mode[16];
    int sys_proxy;
    int tun;
    int core_running;
    uint32_t revision;
} TrayState;

static TrayState g_tray = {0};

static GVariant *build_icon_pixmap_variant(int core_running, int tun) {
    const int size = 24;
    const size_t nbytes = (size_t)(size * size * 4);
    guint8 *buf = g_malloc0(nbytes);

    /* Colors in ARGB32 big-endian */
    guint8 r = 100, g = 116, b = 139; /* gray when stopped */
    if (core_running) {
        if (tun) {
            r = 245; g = 158; b = 11; /* amber accent when TUN active */
        } else {
            r = 53; g = 132; b = 228; /* Adwaita blue when running */
        }
    }

    float cx = (float)(size - 1) / 2.0f;
    float cy = (float)(size - 1) / 2.0f;
    for (int y = 0; y < size; y++) {
        for (int x = 0; x < size; x++) {
            float dx = (float)x - cx;
            float dy = (float)y - cy;
            float dist = sqrtf(dx * dx + dy * dy);
            size_t idx = (size_t)((y * size + x) * 4);
            if (dist <= 10.2f) {
                float alpha = dist > 9.2f ? (10.2f - dist) : 1.0f;
                /* Crisp minimalist "Z" bolt cutout in white */
                int in_z = 0;
                if (y >= 7 && y <= 9 && x >= 7 && x <= 16) in_z = 1;
                if (y >= 14 && y <= 16 && x >= 7 && x <= 16) in_z = 1;
                if (y >= 9 && y <= 14) {
                    float target_x = 15.5f - (float)(y - 9) * 1.4f;
                    if (fabsf((float)x - target_x) <= 1.35f) in_z = 1;
                }
                if (in_z) {
                    buf[idx + 0] = (guint8)(255.0f * alpha);
                    buf[idx + 1] = 255;
                    buf[idx + 2] = 255;
                    buf[idx + 3] = 255;
                } else {
                    buf[idx + 0] = (guint8)(255.0f * alpha);
                    buf[idx + 1] = r;
                    buf[idx + 2] = g;
                    buf[idx + 3] = b;
                }
            }
        }
    }

    GVariant *bytes_v = g_variant_new_fixed_array(G_VARIANT_TYPE_BYTE, buf, nbytes, 1);
    g_free(buf);
    GVariantBuilder builder;
    g_variant_builder_init(&builder, G_VARIANT_TYPE("a(iiay)"));
    g_variant_builder_add(&builder, "(ii@ay)", size, size, bytes_v);
    return g_variant_builder_end(&builder);
}

static GVariant *build_menu_item_props(const char *label, const char *toggle_type, int toggle_state, int is_sep) {
    GVariantBuilder b;
    g_variant_builder_init(&b, G_VARIANT_TYPE("a{sv}"));
    if (is_sep) {
        g_variant_builder_add(&b, "{sv}", "type", g_variant_new_string("separator"));
    } else {
        g_variant_builder_add(&b, "{sv}", "label", g_variant_new_string(label));
        g_variant_builder_add(&b, "{sv}", "enabled", g_variant_new_boolean(TRUE));
        g_variant_builder_add(&b, "{sv}", "visible", g_variant_new_boolean(TRUE));
        if (toggle_type) {
            g_variant_builder_add(&b, "{sv}", "toggle-type", g_variant_new_string(toggle_type));
            g_variant_builder_add(&b, "{sv}", "toggle-state", g_variant_new_int32(toggle_state));
        }
    }
    return g_variant_builder_end(&b);
}

static GVariant *build_menu_node(int id, GVariant *props) {
    GVariantBuilder children;
    g_variant_builder_init(&children, G_VARIANT_TYPE("av"));
    return g_variant_new("(i@a{sv}av)", id, props, &children);
}

static GVariant *build_full_menu_layout(void) {
    GVariantBuilder children;
    g_variant_builder_init(&children, G_VARIANT_TYPE("av"));

    int is_rule = strcmp(g_tray.mode, "rule") == 0;
    int is_global = strcmp(g_tray.mode, "global") == 0;
    int is_direct = strcmp(g_tray.mode, "direct") == 0;

    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_TOGGLE_WINDOW, build_menu_item_props("显示 / 隐藏窗口", NULL, 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(2, build_menu_item_props(NULL, NULL, 0, 1)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_MODE_RULE, build_menu_item_props("规则模式 (Rule)", "radio", is_rule ? 1 : 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_MODE_GLOBAL, build_menu_item_props("全局模式 (Global)", "radio", is_global ? 1 : 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_MODE_DIRECT, build_menu_item_props("直连模式 (Direct)", "radio", is_direct ? 1 : 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(15, build_menu_item_props(NULL, NULL, 0, 1)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_TOGGLE_SYSPROXY, build_menu_item_props("系统代理", "checkmark", g_tray.sys_proxy ? 1 : 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_TOGGLE_TUN, build_menu_item_props("TUN 模式", "checkmark", g_tray.tun ? 1 : 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(25, build_menu_item_props(NULL, NULL, 0, 1)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_RESTART_CORE, build_menu_item_props("重启内核", NULL, 0, 0)));
    g_variant_builder_add(&children, "v", build_menu_node(ZL_TRAY_QUIT, build_menu_item_props("退出 zlash", NULL, 0, 0)));

    GVariantBuilder root_props;
    g_variant_builder_init(&root_props, G_VARIANT_TYPE("a{sv}"));
    g_variant_builder_add(&root_props, "{sv}", "children-display", g_variant_new_string("submenu"));

    return g_variant_new("(ia{sv}av)", 0, &root_props, &children);
}

static void sni_method_call(
    GDBusConnection *conn,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *method_name,
    GVariant *parameters,
    GDBusMethodInvocation *invocation,
    gpointer user_data
) {
    if (strcmp(method_name, "Activate") == 0 || strcmp(method_name, "SecondaryActivate") == 0) {
        if (g_tray.cb) g_tray.cb(ZL_TRAY_TOGGLE_WINDOW, g_tray.user_data);
    }
    g_dbus_method_invocation_return_value(invocation, NULL);
}

static GVariant *sni_get_property(
    GDBusConnection *conn,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *property_name,
    GError **error,
    gpointer user_data
) {
    if (strcmp(property_name, "Category") == 0) return g_variant_new_string("ApplicationStatus");
    if (strcmp(property_name, "Id") == 0) return g_variant_new_string("zlash");
    if (strcmp(property_name, "Title") == 0) return g_variant_new_string("zlash");
    if (strcmp(property_name, "Status") == 0) return g_variant_new_string("Active");
    if (strcmp(property_name, "IconName") == 0) return g_variant_new_string("");
    if (strcmp(property_name, "IconPixmap") == 0) return build_icon_pixmap_variant(g_tray.core_running, g_tray.tun);
    if (strcmp(property_name, "ItemIsMenu") == 0) return g_variant_new_boolean(FALSE);
    if (strcmp(property_name, "Menu") == 0) return g_variant_new_object_path("/MenuBar");
    if (strcmp(property_name, "ToolTip") == 0) {
        char *sub = g_strdup_printf("模式: %s | 系统代理: %s | TUN: %s",
            g_tray.mode,
            g_tray.sys_proxy ? "开" : "关",
            g_tray.tun ? "开" : "关"
        );
        GVariantBuilder empty_pix;
        g_variant_builder_init(&empty_pix, G_VARIANT_TYPE("a(iiay)"));
        GVariant *tip = g_variant_new("(sa(iiay)ss)", "", &empty_pix, "zlash", sub);
        g_free(sub);
        return tip;
    }
    return NULL;
}

static void menu_method_call(
    GDBusConnection *conn,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *method_name,
    GVariant *parameters,
    GDBusMethodInvocation *invocation,
    gpointer user_data
) {
    if (strcmp(method_name, "GetLayout") == 0) {
        g_dbus_method_invocation_return_value(
            invocation,
            g_variant_new("(u@(ia{sv}av))", g_tray.revision, build_full_menu_layout())
        );
    } else if (strcmp(method_name, "GetGroupProperties") == 0) {
        GVariantBuilder arr;
        g_variant_builder_init(&arr, G_VARIANT_TYPE("a(ia{sv})"));
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(a(ia{sv}))", &arr));
    } else if (strcmp(method_name, "GetProperty") == 0) {
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(v)", g_variant_new_string("")));
    } else if (strcmp(method_name, "AboutToShow") == 0) {
        g_dbus_method_invocation_return_value(invocation, g_variant_new("(b)", TRUE));
    } else if (strcmp(method_name, "Event") == 0) {
        gint32 id = 0;
        const gchar *event_id = NULL;
        g_variant_get(parameters, "(i&svu)", &id, &event_id, NULL, NULL);
        if (event_id && strcmp(event_id, "clicked") == 0 && g_tray.cb) {
            g_tray.cb(id, g_tray.user_data);
        }
        g_dbus_method_invocation_return_value(invocation, NULL);
    } else {
        g_dbus_method_invocation_return_value(invocation, NULL);
    }
}

static GVariant *menu_get_property(
    GDBusConnection *conn,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *property_name,
    GError **error,
    gpointer user_data
) {
    if (strcmp(property_name, "Version") == 0) return g_variant_new_uint32(3);
    if (strcmp(property_name, "TextDirection") == 0) return g_variant_new_string("ltr");
    if (strcmp(property_name, "Status") == 0) return g_variant_new_string("normal");
    return NULL;
}

static const GDBusInterfaceVTable sni_vtable = {
    .method_call = sni_method_call,
    .get_property = sni_get_property,
    .set_property = NULL,
};

static const GDBusInterfaceVTable menu_vtable = {
    .method_call = menu_method_call,
    .get_property = menu_get_property,
    .set_property = NULL,
};

static void register_with_watcher(void) {
    if (!g_tray.conn || !g_tray.bus_name) return;
    g_dbus_connection_call(
        g_tray.conn,
        "org.kde.StatusNotifierWatcher",
        "/StatusNotifierWatcher",
        "org.kde.StatusNotifierWatcher",
        "RegisterStatusNotifierItem",
        g_variant_new("(s)", g_tray.bus_name),
        NULL,
        G_DBUS_CALL_FLAGS_NONE,
        -1,
        NULL,
        NULL,
        NULL
    );
}

static void on_watcher_appeared(GDBusConnection *conn, const gchar *name, const gchar *name_owner, gpointer user_data) {
    register_with_watcher();
}

static void on_bus_acquired(GDBusConnection *conn, const gchar *name, gpointer user_data) {
    g_tray.conn = g_object_ref(conn);
    g_tray.sni_info = g_dbus_node_info_new_for_xml(SNI_INTROSPECTION_XML, NULL);
    g_tray.menu_info = g_dbus_node_info_new_for_xml(DBUSMENU_INTROSPECTION_XML, NULL);

    g_tray.sni_reg_id = g_dbus_connection_register_object(
        conn, "/StatusNotifierItem", g_tray.sni_info->interfaces[0], &sni_vtable, NULL, NULL, NULL
    );
    g_tray.menu_reg_id = g_dbus_connection_register_object(
        conn, "/MenuBar", g_tray.menu_info->interfaces[0], &menu_vtable, NULL, NULL, NULL
    );
    g_tray.watcher_id = g_bus_watch_name_on_connection(
        conn, "org.kde.StatusNotifierWatcher", G_BUS_NAME_WATCHER_FLAGS_NONE,
        on_watcher_appeared, NULL, NULL, NULL
    );
}

void zl_tray_init(ZlTrayCb cb, void *user_data) {
    if (g_tray.bus_name_id) return;
    g_tray.cb = cb;
    g_tray.user_data = user_data;
    g_strlcpy(g_tray.mode, "rule", sizeof(g_tray.mode));
    g_tray.revision = 1;
    g_tray.bus_name = g_strdup_printf("org.kde.StatusNotifierItem-%d-1", (int)getpid());
    g_tray.bus_name_id = g_bus_own_name(
        G_BUS_TYPE_SESSION,
        g_tray.bus_name,
        G_BUS_NAME_OWNER_FLAGS_NONE,
        on_bus_acquired,
        NULL,
        NULL,
        NULL,
        NULL
    );
}

void zl_tray_update(const char *mode, int sys_proxy, int tun, int core_running) {
    if (mode && *mode) {
        g_strlcpy(g_tray.mode, mode, sizeof(g_tray.mode));
    }
    g_tray.sys_proxy = sys_proxy;
    g_tray.tun = tun;
    g_tray.core_running = core_running;
    g_tray.revision++;

    if (!g_tray.conn) return;
    g_dbus_connection_emit_signal(g_tray.conn, NULL, "/StatusNotifierItem", "org.kde.StatusNotifierItem", "NewIcon", NULL, NULL);
    g_dbus_connection_emit_signal(g_tray.conn, NULL, "/StatusNotifierItem", "org.kde.StatusNotifierItem", "NewToolTip", NULL, NULL);
    g_dbus_connection_emit_signal(
        g_tray.conn, NULL, "/MenuBar", "com.canonical.dbusmenu", "LayoutUpdated",
        g_variant_new("(ui)", g_tray.revision, 0), NULL
    );
}

void zl_tray_cleanup(void) {
    if (g_tray.watcher_id) { g_bus_unwatch_name(g_tray.watcher_id); g_tray.watcher_id = 0; }
    if (g_tray.conn) {
        if (g_tray.sni_reg_id) g_dbus_connection_unregister_object(g_tray.conn, g_tray.sni_reg_id);
        if (g_tray.menu_reg_id) g_dbus_connection_unregister_object(g_tray.conn, g_tray.menu_reg_id);
        g_object_unref(g_tray.conn);
        g_tray.conn = NULL;
    }
    if (g_tray.bus_name_id) { g_bus_unown_name(g_tray.bus_name_id); g_tray.bus_name_id = 0; }
    if (g_tray.sni_info) { g_dbus_node_info_unref(g_tray.sni_info); g_tray.sni_info = NULL; }
    if (g_tray.menu_info) { g_dbus_node_info_unref(g_tray.menu_info); g_tray.menu_info = NULL; }
    g_free(g_tray.bus_name);
    g_tray.bus_name = NULL;
}

