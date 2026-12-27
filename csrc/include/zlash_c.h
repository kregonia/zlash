#ifndef ZLASH_C_H
#define ZLASH_C_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ── GLib / File / Process / Timer utilities ───────────────────────────── */

const char *zl_get_home_dir(void);
int zl_mkdir_p(const char *path);
int zl_file_exists(const char *path);
char *zl_file_read(const char *path, size_t *len_out);
int zl_file_write(const char *path, const char *data, size_t len);
int zl_file_remove(const char *path);
int zl_symlink_if_missing(const char *target, const char *link_path);
void zl_free(void *ptr);

typedef int (*ZlTimerCb)(void *user_data);
uint32_t zl_timeout_add(uint32_t interval_ms, ZlTimerCb cb, void *user_data);
uint32_t zl_idle_add(ZlTimerCb cb, void *user_data);
void zl_source_remove(uint32_t source_id);

typedef struct ZlChild ZlChild;
ZlChild *zl_spawn_child(const char *const *argv, const char *cwd);
int zl_child_is_alive(ZlChild *child);
void zl_child_stop(ZlChild *child);
void zl_child_free(ZlChild *child);
int zl_run_sync(const char *const *argv, char **stdout_out, char **stderr_out);

/* ── libfyaml YAML merge engine ────────────────────────────────────────── */

int zl_yaml_merge_to_file(
    const char *base_path,
    const char *override_path,
    const char *runtime_override_yaml,
    const char *out_path,
    char **err_out
);
int zl_yaml_validate_string(const char *yaml, size_t len);

/* ── libsoup-3.0 Async HTTP & WebSocket client ─────────────────────────── */

typedef void (*ZlHttpCb)(
    int status_code,
    const char *body,
    size_t body_len,
    const char *err_msg,
    void *user_data
);

void zl_http_init(void);
void zl_http_cleanup(void);
void zl_http_request(
    const char *method,
    const char *url,
    const char *auth_bearer,
    const char *user_agent,
    const char *body,
    size_t body_len,
    ZlHttpCb cb,
    void *user_data
);

typedef struct ZlWs ZlWs;
typedef void (*ZlWsMsgCb)(const char *text, size_t len, void *user_data);
typedef void (*ZlWsCloseCb)(void *user_data);

ZlWs *zl_ws_connect(
    const char *url,
    const char *auth_bearer,
    ZlWsMsgCb on_msg,
    ZlWsCloseCb on_close,
    void *user_data
);
void zl_ws_close(ZlWs *ws);

/* ── GDBus StatusNotifierItem + DBusMenu Tray ──────────────────────────── */

typedef enum ZlTrayAction {
    ZL_TRAY_TOGGLE_WINDOW = 1,
    ZL_TRAY_MODE_RULE = 10,
    ZL_TRAY_MODE_GLOBAL = 11,
    ZL_TRAY_MODE_DIRECT = 12,
    ZL_TRAY_TOGGLE_SYSPROXY = 20,
    ZL_TRAY_TOGGLE_TUN = 21,
    ZL_TRAY_RESTART_CORE = 30,
    ZL_TRAY_QUIT = 40,
} ZlTrayAction;

typedef void (*ZlTrayCb)(int action_id, void *user_data);

void zl_tray_init(ZlTrayCb cb, void *user_data);
void zl_tray_update(const char *mode, int sys_proxy, int tun, int core_running);
void zl_tray_cleanup(void);

/* ── Headless MainLoop, Env, Path & GDBus Daemon IPC ───────────────────── */

void zl_main_loop_run(void);
void zl_main_loop_quit(void);
void zl_setenv_default(const char *name, const char *value);
char *zl_get_self_dir(void);

typedef int (*ZlDaemonCmdCb)(const char *cmd, const char *arg, void *user_data);
typedef void (*ZlDaemonStatusCb)(
    int *core_running,
    char *mode_buf,
    size_t mode_buf_len,
    int *sys_proxy,
    int *tun,
    void *user_data
);

int zl_daemon_ipc_start(ZlDaemonCmdCb cmd_cb, ZlDaemonStatusCb status_cb, void *user_data);
void zl_daemon_ipc_stop(void);
int zl_daemon_ipc_call(const char *cmd, const char *arg);
int zl_daemon_ipc_get_status(
    int *core_running,
    char *mode_buf,
    size_t mode_buf_len,
    int *sys_proxy,
    int *tun
);

/* ── GTK4 / Libadwaita / Cairo helpers ─────────────────────────────────── */

typedef void (*ZlAppActivateCb)(void *user_data);
typedef int (*ZlWindowCloseCb)(void *user_data);
typedef void (*ZlWidgetCb)(void *widget, void *user_data);
typedef void (*ZlDestroyCb)(void *user_data);
typedef void (*ZlDialogSubmitCb)(const char *text1, const char *text2, void *user_data);
typedef void (*ZlEditorSaveCb)(const char *text, void *user_data);
typedef void (*ZlDrawCb)(void *cr, int width, int height, void *user_data);
typedef void (*ZlSignalCb)(void *user_data);

void *zl_app_new(const char *app_id, ZlAppActivateCb on_activate, void *user_data);
int zl_app_run(void *app, int argc, char **argv);
void zl_app_hold(void *app);
void zl_app_release(void *app);
void zl_app_quit(void *app);
void zl_load_css(const char *css);

void *zl_window_new(void *app, const char *title, int width, int height, ZlWindowCloseCb on_close, void *user_data);
void zl_window_set_content(void *win, void *child);
void zl_window_present(void *win);
void zl_window_destroy(void *win);
int zl_window_is_visible(void *win);

void *zl_toast_overlay_new(void);
void zl_toast_overlay_set_child(void *overlay, void *child);
void zl_toast_overlay_show(void *overlay, const char *msg, int timeout_sec);

void *zl_split_view_new(void);
void zl_split_view_set_sidebar(void *split, void *sidebar);
void zl_split_view_set_content(void *split, void *content);
void zl_split_view_set_min_sidebar_width(void *split, double w);
void zl_split_view_set_max_sidebar_width(void *split, double w);

void *zl_toolbar_view_new(void);
void zl_toolbar_view_add_top_bar(void *tv, void *bar);
void zl_toolbar_view_set_content(void *tv, void *content);

void *zl_header_bar_new(void);
void zl_header_bar_set_title_widget(void *hb, void *widget);
void zl_header_bar_pack_start(void *hb, void *widget);
void zl_header_bar_pack_end(void *hb, void *widget);
void *zl_window_title_new(const char *title, const char *subtitle);
void zl_window_title_set_subtitle(void *wt, const char *subtitle);

void *zl_view_stack_new(void);
void zl_view_stack_add_named(void *stack, void *child, const char *name);
void zl_view_stack_set_visible(void *stack, const char *name);

void *zl_box_new(int vertical, int spacing);
void zl_box_append(void *box, void *child);
void zl_box_remove_all(void *box);

void *zl_scrolled_new(void);
void zl_scrolled_set_child(void *sc, void *child);
void zl_scrolled_set_vexpand(void *sc, int expand);
void zl_scrolled_scroll_bottom(void *sc);

void *zl_clamp_new(int max_size);
void zl_clamp_set_child(void *clamp, void *child);

void *zl_listbox_new(void);
void zl_listbox_append(void *lb, void *row);
void zl_listbox_remove_all(void *lb);
void zl_listbox_set_selection_mode(void *lb, int mode);
void zl_listbox_select_index(void *lb, int idx);
void zl_listbox_connect_row_selected(void *lb, void (*cb)(int index, void *user_data), void *user_data);

void *zl_flowbox_new(int min_children, int max_children, int col_spacing, int row_spacing);
void zl_flowbox_insert(void *fb, void *child, int pos);
void zl_flowbox_set_homogeneous(void *fb, int homo);

void *zl_label_new(const char *text);
void zl_label_set_text(void *label, const char *text);
void zl_label_set_xalign(void *label, float xalign);
void zl_label_set_ellipsize(void *label, int ellipsize);
void zl_label_set_wrap(void *label, int wrap);
void zl_label_set_selectable(void *label, int selectable);
void zl_label_set_max_width_chars(void *label, int chars);

void *zl_image_new_icon(const char *icon_name);

void *zl_button_new_label(const char *label);
void *zl_button_new_icon(const char *icon_name, const char *tooltip);
void zl_button_connect_clicked(void *btn, ZlWidgetCb cb, void *user_data);
void zl_button_connect_clicked_owned(void *btn, ZlWidgetCb cb, void *user_data, ZlDestroyCb destroy_cb);
void zl_button_set_label(void *btn, const char *label);

void *zl_toggle_new_label(const char *label);
void zl_toggle_set_active(void *btn, int active);
int zl_toggle_get_active(void *btn);
void zl_toggle_set_group(void *btn, void *group_leader);
void zl_toggle_connect_toggled(void *btn, ZlWidgetCb cb, void *user_data);

void *zl_search_entry_new(const char *placeholder);
const char *zl_search_entry_get_text(void *entry);
void zl_search_entry_connect_changed(void *entry, ZlWidgetCb cb, void *user_data);

void *zl_dropdown_new(const char *const *items, int count);
int zl_dropdown_get_selected(void *dd);
void zl_dropdown_set_selected(void *dd, int idx);
void zl_dropdown_connect_changed(void *dd, void (*cb)(int idx, void *user_data), void *user_data);

void *zl_text_view_new(int editable, int monospace);
void zl_text_view_set_text(void *tv, const char *text);
char *zl_text_view_get_text(void *tv);
void zl_text_view_append_line(void *tv, const char *line, int max_lines);

void *zl_drawing_area_new(int height, ZlDrawCb draw_cb, void *user_data);
void zl_widget_queue_draw(void *widget);

void *zl_prefs_page_new(void);
void zl_prefs_page_add(void *page, void *group);
void *zl_prefs_group_new(const char *title, const char *description);
void zl_prefs_group_add(void *group, void *row);
void zl_prefs_group_set_header_suffix(void *group, void *widget);

void *zl_action_row_new(const char *title, const char *subtitle);
void zl_action_row_add_prefix(void *row, void *widget);
void zl_action_row_add_suffix(void *row, void *widget);
void zl_action_row_set_subtitle(void *row, const char *subtitle);
void zl_action_row_set_activatable_widget(void *row, void *widget);

void *zl_expander_row_new(const char *title, const char *subtitle);
void zl_expander_row_add_row(void *row, void *child);
void zl_expander_row_add_suffix(void *row, void *widget);
void zl_expander_row_set_expanded(void *row, int expanded);

void *zl_switch_row_new(const char *title, const char *subtitle);
void zl_switch_row_set_active(void *row, int active);
int zl_switch_row_get_active(void *row);
void zl_switch_row_connect_notify(void *row, void (*cb)(int active, void *user_data), void *user_data);

void *zl_entry_row_new(const char *title);
void zl_entry_row_set_text(void *row, const char *text);
const char *zl_entry_row_get_text(void *row);

void *zl_spin_row_new(const char *title, double min_val, double max_val, double step);
void zl_spin_row_set_value(void *row, double val);
double zl_spin_row_get_value(void *row);

void zl_widget_add_css_class(void *widget, const char *cls);
void zl_widget_remove_css_class(void *widget, const char *cls);
void zl_widget_set_hexpand(void *widget, int expand);
void zl_widget_set_vexpand(void *widget, int expand);
void zl_widget_set_halign(void *widget, int align);
void zl_widget_set_valign(void *widget, int align);
void zl_widget_set_margin(void *widget, int top, int bottom, int start, int end);
void zl_widget_set_size_request(void *widget, int width, int height);
void zl_widget_set_sensitive(void *widget, int sensitive);
void zl_widget_set_visible(void *widget, int visible);
void zl_widget_set_tooltip(void *widget, const char *tooltip);

void zl_show_add_profile_dialog(void *parent_win, ZlDialogSubmitCb on_submit, void *user_data);
void zl_show_editor_dialog(
    void *parent_win,
    const char *title,
    const char *initial_text,
    ZlEditorSaveCb on_save,
    void *user_data
);

void zl_cairo_draw_traffic_graph(
    void *cr,
    int width,
    int height,
    const uint64_t *up_samples,
    const uint64_t *down_samples,
    int count
);

#ifdef __cplusplus
}
#endif

#endif /* ZLASH_C_H */
