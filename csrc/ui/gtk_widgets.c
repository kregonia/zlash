#include "zlash_c.h"
#include <adwaita.h>
#include <glib.h>
#include <gtk/gtk.h>

/* ════════════════════════════════════════════════════════════════════════
 * 5. GTK4 / Libadwaita / Cairo helpers
 * ════════════════════════════════════════════════════════════════════════ */

typedef struct { ZlAppActivateCb cb; void *user_data; } AppActivateCtx;
typedef struct { ZlWindowCloseCb cb; void *user_data; } WindowCloseCtx;
typedef struct { ZlWidgetCb cb; void *user_data; ZlDestroyCb destroy_cb; } WidgetCbCtx;
typedef struct { void (*cb)(int, void *); void *user_data; } IntCbCtx;
typedef struct { ZlDrawCb cb; void *user_data; } DrawCbCtx;

static void free_cb_ctx(gpointer data, GClosure *closure) { g_free(data); }

static void app_activate_trampoline(GtkApplication *app, gpointer data) {
    AppActivateCtx *ctx = (AppActivateCtx *)data;
    if (ctx->cb) ctx->cb(ctx->user_data);
}

void *zl_app_new(const char *app_id, ZlAppActivateCb on_activate, void *user_data) {
    AdwApplication *app = adw_application_new(app_id, G_APPLICATION_DEFAULT_FLAGS);
    AppActivateCtx *ctx = g_new0(AppActivateCtx, 1);
    ctx->cb = on_activate;
    ctx->user_data = user_data;
    g_signal_connect_data(app, "activate", G_CALLBACK(app_activate_trampoline), ctx, free_cb_ctx, 0);
    return app;
}

int zl_app_run(void *app, int argc, char **argv) {
    return g_application_run(G_APPLICATION(app), argc, argv);
}

void zl_app_hold(void *app) { g_application_hold(G_APPLICATION(app)); }
void zl_app_release(void *app) { g_application_release(G_APPLICATION(app)); }
void zl_app_quit(void *app) { g_application_quit(G_APPLICATION(app)); }

void zl_load_css(const char *css) {
    GtkCssProvider *provider = gtk_css_provider_new();
    gtk_css_provider_load_from_string(provider, css);
    gtk_style_context_add_provider_for_display(
        gdk_display_get_default(),
        GTK_STYLE_PROVIDER(provider),
        GTK_STYLE_PROVIDER_PRIORITY_APPLICATION
    );
    g_object_unref(provider);
}

static gboolean window_close_trampoline(GtkWindow *win, gpointer data) {
    WindowCloseCtx *ctx = (WindowCloseCtx *)data;
    if (ctx->cb) return ctx->cb(ctx->user_data) ? TRUE : FALSE;
    return FALSE;
}

void *zl_window_new(void *app, const char *title, int width, int height, ZlWindowCloseCb on_close, void *user_data) {
    GtkWidget *win = adw_application_window_new(GTK_APPLICATION(app));
    gtk_window_set_title(GTK_WINDOW(win), title);
    gtk_window_set_default_size(GTK_WINDOW(win), width, height);
    if (on_close) {
        WindowCloseCtx *ctx = g_new0(WindowCloseCtx, 1);
        ctx->cb = on_close;
        ctx->user_data = user_data;
        g_signal_connect_data(win, "close-request", G_CALLBACK(window_close_trampoline), ctx, free_cb_ctx, 0);
    }
    return win;
}

void zl_window_set_content(void *win, void *child) {
    adw_application_window_set_content(ADW_APPLICATION_WINDOW(win), GTK_WIDGET(child));
}

void zl_window_present(void *win) { gtk_window_present(GTK_WINDOW(win)); }
void zl_window_destroy(void *win) { gtk_window_destroy(GTK_WINDOW(win)); }
int zl_window_is_visible(void *win) { return gtk_widget_get_visible(GTK_WIDGET(win)) ? 1 : 0; }

void *zl_toast_overlay_new(void) { return adw_toast_overlay_new(); }
void zl_toast_overlay_set_child(void *overlay, void *child) {
    adw_toast_overlay_set_child(ADW_TOAST_OVERLAY(overlay), GTK_WIDGET(child));
}
void zl_toast_overlay_show(void *overlay, const char *msg, int timeout_sec) {
    AdwToast *toast = adw_toast_new(msg);
    adw_toast_set_timeout(toast, timeout_sec > 0 ? (guint)timeout_sec : 3);
    adw_toast_overlay_add_toast(ADW_TOAST_OVERLAY(overlay), toast);
}

void *zl_split_view_new(void) { return adw_navigation_split_view_new(); }
void zl_split_view_set_sidebar(void *split, void *sidebar) {
    AdwNavigationPage *page = adw_navigation_page_new(GTK_WIDGET(sidebar), "zlash");
    adw_navigation_split_view_set_sidebar(ADW_NAVIGATION_SPLIT_VIEW(split), page);
}
void zl_split_view_set_content(void *split, void *content) {
    AdwNavigationPage *page = adw_navigation_page_new(GTK_WIDGET(content), "zlash");
    adw_navigation_split_view_set_content(ADW_NAVIGATION_SPLIT_VIEW(split), page);
}
void zl_split_view_set_min_sidebar_width(void *split, double w) {
    adw_navigation_split_view_set_min_sidebar_width(ADW_NAVIGATION_SPLIT_VIEW(split), w);
}
void zl_split_view_set_max_sidebar_width(void *split, double w) {
    adw_navigation_split_view_set_max_sidebar_width(ADW_NAVIGATION_SPLIT_VIEW(split), w);
}

void *zl_toolbar_view_new(void) { return adw_toolbar_view_new(); }
void zl_toolbar_view_add_top_bar(void *tv, void *bar) {
    adw_toolbar_view_add_top_bar(ADW_TOOLBAR_VIEW(tv), GTK_WIDGET(bar));
}
void zl_toolbar_view_set_content(void *tv, void *content) {
    adw_toolbar_view_set_content(ADW_TOOLBAR_VIEW(tv), GTK_WIDGET(content));
}

void *zl_header_bar_new(void) { return adw_header_bar_new(); }
void zl_header_bar_set_title_widget(void *hb, void *widget) {
    adw_header_bar_set_title_widget(ADW_HEADER_BAR(hb), GTK_WIDGET(widget));
}
void zl_header_bar_pack_start(void *hb, void *widget) {
    adw_header_bar_pack_start(ADW_HEADER_BAR(hb), GTK_WIDGET(widget));
}
void zl_header_bar_pack_end(void *hb, void *widget) {
    adw_header_bar_pack_end(ADW_HEADER_BAR(hb), GTK_WIDGET(widget));
}
void *zl_window_title_new(const char *title, const char *subtitle) {
    return adw_window_title_new(title, subtitle ? subtitle : "");
}
void zl_window_title_set_subtitle(void *wt, const char *subtitle) {
    adw_window_title_set_subtitle(ADW_WINDOW_TITLE(wt), subtitle ? subtitle : "");
}

void *zl_view_stack_new(void) { return adw_view_stack_new(); }
void zl_view_stack_add_named(void *stack, void *child, const char *name) {
    adw_view_stack_add_named(ADW_VIEW_STACK(stack), GTK_WIDGET(child), name);
}
void zl_view_stack_set_visible(void *stack, const char *name) {
    adw_view_stack_set_visible_child_name(ADW_VIEW_STACK(stack), name);
}

void *zl_box_new(int vertical, int spacing) {
    return gtk_box_new(vertical ? GTK_ORIENTATION_VERTICAL : GTK_ORIENTATION_HORIZONTAL, spacing);
}
void zl_box_append(void *box, void *child) {
    gtk_box_append(GTK_BOX(box), GTK_WIDGET(child));
}
void zl_box_remove_all(void *box) {
    GtkWidget *child;
    while ((child = gtk_widget_get_first_child(GTK_WIDGET(box))) != NULL) {
        gtk_box_remove(GTK_BOX(box), child);
    }
}

void *zl_scrolled_new(void) {
    GtkWidget *sc = gtk_scrolled_window_new();
    gtk_scrolled_window_set_policy(GTK_SCROLLED_WINDOW(sc), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC);
    return sc;
}
void zl_scrolled_set_child(void *sc, void *child) {
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(sc), GTK_WIDGET(child));
}
void zl_scrolled_set_vexpand(void *sc, int expand) {
    gtk_widget_set_vexpand(GTK_WIDGET(sc), expand ? TRUE : FALSE);
}
void zl_scrolled_scroll_bottom(void *sc) {
    GtkAdjustment *adj = gtk_scrolled_window_get_vadjustment(GTK_SCROLLED_WINDOW(sc));
    if (adj) {
        gtk_adjustment_set_value(adj, gtk_adjustment_get_upper(adj) - gtk_adjustment_get_page_size(adj));
    }
}

void *zl_clamp_new(int max_size) {
    GtkWidget *clamp = adw_clamp_new();
    adw_clamp_set_maximum_size(ADW_CLAMP(clamp), max_size);
    return clamp;
}
void zl_clamp_set_child(void *clamp, void *child) {
    adw_clamp_set_child(ADW_CLAMP(clamp), GTK_WIDGET(child));
}

void *zl_listbox_new(void) { return gtk_list_box_new(); }
void zl_listbox_append(void *lb, void *row) { gtk_list_box_append(GTK_LIST_BOX(lb), GTK_WIDGET(row)); }
void zl_listbox_remove_all(void *lb) { gtk_list_box_remove_all(GTK_LIST_BOX(lb)); }
void zl_listbox_set_selection_mode(void *lb, int mode) {
    gtk_list_box_set_selection_mode(GTK_LIST_BOX(lb), (GtkSelectionMode)mode);
}
void zl_listbox_select_index(void *lb, int idx) {
    GtkListBoxRow *row = gtk_list_box_get_row_at_index(GTK_LIST_BOX(lb), idx);
    if (row) gtk_list_box_select_row(GTK_LIST_BOX(lb), row);
}
static void listbox_row_selected_trampoline(GtkListBox *lb, GtkListBoxRow *row, gpointer data) {
    IntCbCtx *ctx = (IntCbCtx *)data;
    if (row && ctx->cb) ctx->cb(gtk_list_box_row_get_index(row), ctx->user_data);
}
void zl_listbox_connect_row_selected(void *lb, void (*cb)(int index, void *user_data), void *user_data) {
    IntCbCtx *ctx = g_new0(IntCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(lb, "row-selected", G_CALLBACK(listbox_row_selected_trampoline), ctx, free_cb_ctx, 0);
}

void *zl_flowbox_new(int min_children, int max_children, int col_spacing, int row_spacing) {
    GtkWidget *fb = gtk_flow_box_new();
    gtk_flow_box_set_min_children_per_line(GTK_FLOW_BOX(fb), (guint)min_children);
    gtk_flow_box_set_max_children_per_line(GTK_FLOW_BOX(fb), (guint)max_children);
    gtk_flow_box_set_column_spacing(GTK_FLOW_BOX(fb), (guint)col_spacing);
    gtk_flow_box_set_row_spacing(GTK_FLOW_BOX(fb), (guint)row_spacing);
    gtk_flow_box_set_selection_mode(GTK_FLOW_BOX(fb), GTK_SELECTION_NONE);
    return fb;
}
void zl_flowbox_insert(void *fb, void *child, int pos) {
    gtk_flow_box_insert(GTK_FLOW_BOX(fb), GTK_WIDGET(child), pos);
}
void zl_flowbox_set_homogeneous(void *fb, int homo) {
    gtk_flow_box_set_homogeneous(GTK_FLOW_BOX(fb), homo ? TRUE : FALSE);
}

void *zl_label_new(const char *text) { return gtk_label_new(text ? text : ""); }
void zl_label_set_text(void *label, const char *text) { gtk_label_set_text(GTK_LABEL(label), text ? text : ""); }
void zl_label_set_xalign(void *label, float xalign) { gtk_label_set_xalign(GTK_LABEL(label), xalign); }
void zl_label_set_ellipsize(void *label, int ellipsize) { gtk_label_set_ellipsize(GTK_LABEL(label), (PangoEllipsizeMode)ellipsize); }
void zl_label_set_wrap(void *label, int wrap) { gtk_label_set_wrap(GTK_LABEL(label), wrap ? TRUE : FALSE); }
void zl_label_set_selectable(void *label, int selectable) { gtk_label_set_selectable(GTK_LABEL(label), selectable ? TRUE : FALSE); }
void zl_label_set_max_width_chars(void *label, int chars) { gtk_label_set_max_width_chars(GTK_LABEL(label), chars); }

void *zl_image_new_icon(const char *icon_name) { return gtk_image_new_from_icon_name(icon_name); }

static void widget_cb_trampoline(GtkWidget *w, gpointer data) {
    WidgetCbCtx *ctx = (WidgetCbCtx *)data;
    if (ctx->cb) ctx->cb(w, ctx->user_data);
}

void *zl_button_new_label(const char *label) { return gtk_button_new_with_label(label); }
void *zl_button_new_icon(const char *icon_name, const char *tooltip) {
    GtkWidget *btn = gtk_button_new_from_icon_name(icon_name);
    if (tooltip) gtk_widget_set_tooltip_text(btn, tooltip);
    return btn;
}
void zl_button_connect_clicked(void *btn, ZlWidgetCb cb, void *user_data) {
    WidgetCbCtx *ctx = g_new0(WidgetCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(btn, "clicked", G_CALLBACK(widget_cb_trampoline), ctx, free_cb_ctx, 0);
}
static void free_widget_cb_ctx(gpointer data, GClosure *closure) {
    WidgetCbCtx *ctx = (WidgetCbCtx *)data;
    if (ctx->destroy_cb && ctx->user_data) ctx->destroy_cb(ctx->user_data);
    g_free(ctx);
}

void zl_button_connect_clicked_owned(void *btn, ZlWidgetCb cb, void *user_data, ZlDestroyCb destroy_cb) {
    WidgetCbCtx *ctx = g_new0(WidgetCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    ctx->destroy_cb = destroy_cb;
    g_signal_connect_data(btn, "clicked", G_CALLBACK(widget_cb_trampoline), ctx, free_widget_cb_ctx, 0);
}
void zl_button_set_label(void *btn, const char *label) { gtk_button_set_label(GTK_BUTTON(btn), label); }

void *zl_toggle_new_label(const char *label) { return gtk_toggle_button_new_with_label(label); }
void zl_toggle_set_active(void *btn, int active) { gtk_toggle_button_set_active(GTK_TOGGLE_BUTTON(btn), active ? TRUE : FALSE); }
int zl_toggle_get_active(void *btn) { return gtk_toggle_button_get_active(GTK_TOGGLE_BUTTON(btn)) ? 1 : 0; }
void zl_toggle_set_group(void *btn, void *group_leader) {
    gtk_toggle_button_set_group(GTK_TOGGLE_BUTTON(btn), GTK_TOGGLE_BUTTON(group_leader));
}
void zl_toggle_connect_toggled(void *btn, ZlWidgetCb cb, void *user_data) {
    WidgetCbCtx *ctx = g_new0(WidgetCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(btn, "toggled", G_CALLBACK(widget_cb_trampoline), ctx, free_cb_ctx, 0);
}

void *zl_search_entry_new(const char *placeholder) {
    GtkWidget *e = gtk_search_entry_new();
    if (placeholder) gtk_search_entry_set_placeholder_text(GTK_SEARCH_ENTRY(e), placeholder);
    return e;
}
const char *zl_search_entry_get_text(void *entry) {
    return gtk_editable_get_text(GTK_EDITABLE(entry));
}
void zl_search_entry_connect_changed(void *entry, ZlWidgetCb cb, void *user_data) {
    WidgetCbCtx *ctx = g_new0(WidgetCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(entry, "search-changed", G_CALLBACK(widget_cb_trampoline), ctx, free_cb_ctx, 0);
}

void *zl_dropdown_new(const char *const *items, int count) {
    GtkStringList *list = gtk_string_list_new(NULL);
    for (int i = 0; i < count; i++) {
        gtk_string_list_append(list, items[i]);
    }
    return gtk_drop_down_new(G_LIST_MODEL(list), NULL);
}
int zl_dropdown_get_selected(void *dd) { return (int)gtk_drop_down_get_selected(GTK_DROP_DOWN(dd)); }
void zl_dropdown_set_selected(void *dd, int idx) { gtk_drop_down_set_selected(GTK_DROP_DOWN(dd), (guint)idx); }
static void dropdown_notify_trampoline(GObject *obj, GParamSpec *pspec, gpointer data) {
    IntCbCtx *ctx = (IntCbCtx *)data;
    if (ctx->cb) ctx->cb((int)gtk_drop_down_get_selected(GTK_DROP_DOWN(obj)), ctx->user_data);
}
void zl_dropdown_connect_changed(void *dd, void (*cb)(int idx, void *user_data), void *user_data) {
    IntCbCtx *ctx = g_new0(IntCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(dd, "notify::selected", G_CALLBACK(dropdown_notify_trampoline), ctx, free_cb_ctx, 0);
}

void *zl_text_view_new(int editable, int monospace) {
    GtkWidget *tv = gtk_text_view_new();
    gtk_text_view_set_editable(GTK_TEXT_VIEW(tv), editable ? TRUE : FALSE);
    gtk_text_view_set_monospace(GTK_TEXT_VIEW(tv), monospace ? TRUE : FALSE);
    gtk_text_view_set_wrap_mode(GTK_TEXT_VIEW(tv), editable ? GTK_WRAP_NONE : GTK_WRAP_WORD_CHAR);
    gtk_text_view_set_left_margin(GTK_TEXT_VIEW(tv), 10);
    gtk_text_view_set_right_margin(GTK_TEXT_VIEW(tv), 10);
    gtk_text_view_set_top_margin(GTK_TEXT_VIEW(tv), 8);
    gtk_text_view_set_bottom_margin(GTK_TEXT_VIEW(tv), 8);
    return tv;
}
void zl_text_view_set_text(void *tv, const char *text) {
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    gtk_text_buffer_set_text(buf, text ? text : "", -1);
}
char *zl_text_view_get_text(void *tv) {
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    GtkTextIter start, end;
    gtk_text_buffer_get_start_iter(buf, &start);
    gtk_text_buffer_get_end_iter(buf, &end);
    return gtk_text_buffer_get_text(buf, &start, &end, FALSE);
}
void zl_text_view_append_line(void *tv, const char *line, int max_lines) {
    GtkTextBuffer *buf = gtk_text_view_get_buffer(GTK_TEXT_VIEW(tv));
    GtkTextIter end;
    gtk_text_buffer_get_end_iter(buf, &end);
    gtk_text_buffer_insert(buf, &end, line, -1);
    gtk_text_buffer_insert(buf, &end, "\n", 1);

    if (max_lines > 0) {
        int count = gtk_text_buffer_get_line_count(buf);
        if (count > max_lines) {
            GtkTextIter start, cut;
            gtk_text_buffer_get_start_iter(buf, &start);
            gtk_text_buffer_get_iter_at_line(buf, &cut, count - max_lines);
            gtk_text_buffer_delete(buf, &start, &cut);
        }
    }
}

static void draw_trampoline(GtkDrawingArea *area, cairo_t *cr, int width, int height, gpointer data) {
    DrawCbCtx *ctx = (DrawCbCtx *)data;
    if (ctx->cb) ctx->cb(cr, width, height, ctx->user_data);
}
static void draw_free(gpointer data) { g_free(data); }

void *zl_drawing_area_new(int height, ZlDrawCb draw_cb, void *user_data) {
    GtkWidget *da = gtk_drawing_area_new();
    gtk_drawing_area_set_content_height(GTK_DRAWING_AREA(da), height);
    DrawCbCtx *ctx = g_new0(DrawCbCtx, 1);
    ctx->cb = draw_cb;
    ctx->user_data = user_data;
    gtk_drawing_area_set_draw_func(GTK_DRAWING_AREA(da), draw_trampoline, ctx, draw_free);
    return da;
}
void zl_widget_queue_draw(void *widget) { gtk_widget_queue_draw(GTK_WIDGET(widget)); }

void *zl_prefs_page_new(void) { return adw_preferences_page_new(); }
void zl_prefs_page_add(void *page, void *group) {
    adw_preferences_page_add(ADW_PREFERENCES_PAGE(page), ADW_PREFERENCES_GROUP(group));
}
void *zl_prefs_group_new(const char *title, const char *description) {
    GtkWidget *g = adw_preferences_group_new();
    if (title) adw_preferences_group_set_title(ADW_PREFERENCES_GROUP(g), title);
    if (description) adw_preferences_group_set_description(ADW_PREFERENCES_GROUP(g), description);
    return g;
}
void zl_prefs_group_add(void *group, void *row) {
    adw_preferences_group_add(ADW_PREFERENCES_GROUP(group), GTK_WIDGET(row));
}
void zl_prefs_group_set_header_suffix(void *group, void *widget) {
    adw_preferences_group_set_header_suffix(ADW_PREFERENCES_GROUP(group), GTK_WIDGET(widget));
}

void *zl_action_row_new(const char *title, const char *subtitle) {
    GtkWidget *r = adw_action_row_new();
    adw_preferences_row_set_use_markup(ADW_PREFERENCES_ROW(r), FALSE);
    if (title) adw_preferences_row_set_title(ADW_PREFERENCES_ROW(r), title);
    if (subtitle) adw_action_row_set_subtitle(ADW_ACTION_ROW(r), subtitle);
    return r;
}
void zl_action_row_add_prefix(void *row, void *widget) {
    adw_action_row_add_prefix(ADW_ACTION_ROW(row), GTK_WIDGET(widget));
}
void zl_action_row_add_suffix(void *row, void *widget) {
    adw_action_row_add_suffix(ADW_ACTION_ROW(row), GTK_WIDGET(widget));
}
void zl_action_row_set_subtitle(void *row, const char *subtitle) {
    adw_action_row_set_subtitle(ADW_ACTION_ROW(row), subtitle ? subtitle : "");
}
void zl_action_row_set_activatable_widget(void *row, void *widget) {
    adw_action_row_set_activatable_widget(ADW_ACTION_ROW(row), GTK_WIDGET(widget));
}

void *zl_expander_row_new(const char *title, const char *subtitle) {
    GtkWidget *r = adw_expander_row_new();
    adw_preferences_row_set_use_markup(ADW_PREFERENCES_ROW(r), FALSE);
    if (title) adw_preferences_row_set_title(ADW_PREFERENCES_ROW(r), title);
    if (subtitle) adw_expander_row_set_subtitle(ADW_EXPANDER_ROW(r), subtitle);
    return r;
}
void zl_expander_row_add_row(void *row, void *child) {
    adw_expander_row_add_row(ADW_EXPANDER_ROW(row), GTK_WIDGET(child));
}
void zl_expander_row_add_suffix(void *row, void *widget) {
    adw_expander_row_add_suffix(ADW_EXPANDER_ROW(row), GTK_WIDGET(widget));
}
void zl_expander_row_set_expanded(void *row, int expanded) {
    adw_expander_row_set_expanded(ADW_EXPANDER_ROW(row), expanded ? TRUE : FALSE);
}

void *zl_switch_row_new(const char *title, const char *subtitle) {
    GtkWidget *r = adw_switch_row_new();
    adw_preferences_row_set_use_markup(ADW_PREFERENCES_ROW(r), FALSE);
    if (title) adw_preferences_row_set_title(ADW_PREFERENCES_ROW(r), title);
    if (subtitle) adw_action_row_set_subtitle(ADW_ACTION_ROW(r), subtitle);
    return r;
}
void zl_switch_row_set_active(void *row, int active) {
    adw_switch_row_set_active(ADW_SWITCH_ROW(row), active ? TRUE : FALSE);
}
int zl_switch_row_get_active(void *row) {
    return adw_switch_row_get_active(ADW_SWITCH_ROW(row)) ? 1 : 0;
}
static void switch_notify_trampoline(GObject *obj, GParamSpec *pspec, gpointer data) {
    IntCbCtx *ctx = (IntCbCtx *)data;
    if (ctx->cb) ctx->cb(adw_switch_row_get_active(ADW_SWITCH_ROW(obj)) ? 1 : 0, ctx->user_data);
}
void zl_switch_row_connect_notify(void *row, void (*cb)(int active, void *user_data), void *user_data) {
    IntCbCtx *ctx = g_new0(IntCbCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    g_signal_connect_data(row, "notify::active", G_CALLBACK(switch_notify_trampoline), ctx, free_cb_ctx, 0);
}

void *zl_entry_row_new(const char *title) {
    GtkWidget *r = adw_entry_row_new();
    adw_preferences_row_set_use_markup(ADW_PREFERENCES_ROW(r), FALSE);
    if (title) adw_preferences_row_set_title(ADW_PREFERENCES_ROW(r), title);
    return r;
}
void zl_entry_row_set_text(void *row, const char *text) {
    gtk_editable_set_text(GTK_EDITABLE(row), text ? text : "");
}
const char *zl_entry_row_get_text(void *row) {
    return gtk_editable_get_text(GTK_EDITABLE(row));
}

void *zl_spin_row_new(const char *title, double min_val, double max_val, double step) {
    GtkWidget *r = adw_spin_row_new_with_range(min_val, max_val, step);
    adw_preferences_row_set_use_markup(ADW_PREFERENCES_ROW(r), FALSE);
    if (title) adw_preferences_row_set_title(ADW_PREFERENCES_ROW(r), title);
    return r;
}
void zl_spin_row_set_value(void *row, double val) {
    adw_spin_row_set_value(ADW_SPIN_ROW(row), val);
}
double zl_spin_row_get_value(void *row) {
    return adw_spin_row_get_value(ADW_SPIN_ROW(row));
}

void zl_widget_add_css_class(void *widget, const char *cls) { gtk_widget_add_css_class(GTK_WIDGET(widget), cls); }
void zl_widget_remove_css_class(void *widget, const char *cls) { gtk_widget_remove_css_class(GTK_WIDGET(widget), cls); }
void zl_widget_set_hexpand(void *widget, int expand) { gtk_widget_set_hexpand(GTK_WIDGET(widget), expand ? TRUE : FALSE); }
void zl_widget_set_vexpand(void *widget, int expand) { gtk_widget_set_vexpand(GTK_WIDGET(widget), expand ? TRUE : FALSE); }
void zl_widget_set_halign(void *widget, int align) { gtk_widget_set_halign(GTK_WIDGET(widget), (GtkAlign)align); }
void zl_widget_set_valign(void *widget, int align) { gtk_widget_set_valign(GTK_WIDGET(widget), (GtkAlign)align); }
void zl_widget_set_margin(void *widget, int top, int bottom, int start, int end) {
    gtk_widget_set_margin_top(GTK_WIDGET(widget), top);
    gtk_widget_set_margin_bottom(GTK_WIDGET(widget), bottom);
    gtk_widget_set_margin_start(GTK_WIDGET(widget), start);
    gtk_widget_set_margin_end(GTK_WIDGET(widget), end);
}
void zl_widget_set_size_request(void *widget, int width, int height) {
    gtk_widget_set_size_request(GTK_WIDGET(widget), width, height);
}
void zl_widget_set_sensitive(void *widget, int sensitive) {
    gtk_widget_set_sensitive(GTK_WIDGET(widget), sensitive ? TRUE : FALSE);
}
void zl_widget_set_visible(void *widget, int visible) {
    gtk_widget_set_visible(GTK_WIDGET(widget), visible ? TRUE : FALSE);
}
void zl_widget_set_tooltip(void *widget, const char *tooltip) {
    gtk_widget_set_tooltip_text(GTK_WIDGET(widget), tooltip);
}

/* ── Modal Dialogs ─────────────────────────────────────────────────────── */

typedef struct {
    GtkWidget *win;
    GtkWidget *entry1;
    GtkWidget *entry2;
    ZlDialogSubmitCb on_submit;
    void *user_data;
} AddProfileDlgCtx;

static void on_add_profile_ok(GtkWidget *btn, gpointer data) {
    AddProfileDlgCtx *ctx = (AddProfileDlgCtx *)data;
    const char *name = gtk_editable_get_text(GTK_EDITABLE(ctx->entry1));
    const char *url = gtk_editable_get_text(GTK_EDITABLE(ctx->entry2));
    if (ctx->on_submit) ctx->on_submit(name, url, ctx->user_data);
    gtk_window_destroy(GTK_WINDOW(ctx->win));
}
static void on_add_profile_cancel(GtkWidget *btn, gpointer data) {
    AddProfileDlgCtx *ctx = (AddProfileDlgCtx *)data;
    gtk_window_destroy(GTK_WINDOW(ctx->win));
}
static void on_dlg_destroy(GtkWidget *win, gpointer data) { g_free(data); }

void zl_show_add_profile_dialog(void *parent_win, ZlDialogSubmitCb on_submit, void *user_data) {
    GtkWidget *win = adw_window_new();
    gtk_window_set_title(GTK_WINDOW(win), "添加订阅");
    gtk_window_set_default_size(GTK_WINDOW(win), 460, 260);
    gtk_window_set_modal(GTK_WINDOW(win), TRUE);
    if (parent_win) gtk_window_set_transient_for(GTK_WINDOW(win), GTK_WINDOW(parent_win));

    GtkWidget *tv = adw_toolbar_view_new();
    GtkWidget *hb = adw_header_bar_new();
    GtkWidget *cancel_btn = gtk_button_new_with_label("取消");
    GtkWidget *ok_btn = gtk_button_new_with_label("下载并导入");
    gtk_widget_add_css_class(ok_btn, "suggested-action");
    adw_header_bar_pack_start(ADW_HEADER_BAR(hb), cancel_btn);
    adw_header_bar_pack_end(ADW_HEADER_BAR(hb), ok_btn);
    adw_toolbar_view_add_top_bar(ADW_TOOLBAR_VIEW(tv), hb);

    GtkWidget *box = gtk_box_new(GTK_ORIENTATION_VERTICAL, 12);
    zl_widget_set_margin(box, 18, 18, 18, 18);

    GtkWidget *group = adw_preferences_group_new();
    GtkWidget *name_row = adw_entry_row_new();
    adw_preferences_row_set_title(ADW_PREFERENCES_ROW(name_row), "订阅名称");
    GtkWidget *url_row = adw_entry_row_new();
    adw_preferences_row_set_title(ADW_PREFERENCES_ROW(url_row), "订阅链接 (URL)");
    adw_preferences_group_add(ADW_PREFERENCES_GROUP(group), name_row);
    adw_preferences_group_add(ADW_PREFERENCES_GROUP(group), url_row);
    gtk_box_append(GTK_BOX(box), group);

    GtkWidget *hint = gtk_label_new("支持 Clash / Mihomo YAML 订阅链接，保存前会自动校验 YAML 格式。");
    gtk_label_set_xalign(GTK_LABEL(hint), 0.0f);
    gtk_widget_add_css_class(hint, "dim-label");
    gtk_widget_add_css_class(hint, "caption");
    gtk_box_append(GTK_BOX(box), hint);

    adw_toolbar_view_set_content(ADW_TOOLBAR_VIEW(tv), box);
    adw_window_set_content(ADW_WINDOW(win), tv);

    AddProfileDlgCtx *ctx = g_new0(AddProfileDlgCtx, 1);
    ctx->win = win;
    ctx->entry1 = name_row;
    ctx->entry2 = url_row;
    ctx->on_submit = on_submit;
    ctx->user_data = user_data;

    g_signal_connect(ok_btn, "clicked", G_CALLBACK(on_add_profile_ok), ctx);
    g_signal_connect(cancel_btn, "clicked", G_CALLBACK(on_add_profile_cancel), ctx);
    g_signal_connect(win, "destroy", G_CALLBACK(on_dlg_destroy), ctx);

    gtk_window_present(GTK_WINDOW(win));
}

typedef struct {
    GtkWidget *win;
    GtkWidget *text_view;
    ZlEditorSaveCb on_save;
    void *user_data;
} EditorDlgCtx;

static void on_editor_save(GtkWidget *btn, gpointer data) {
    EditorDlgCtx *ctx = (EditorDlgCtx *)data;
    char *text = zl_text_view_get_text(ctx->text_view);
    if (ctx->on_save) ctx->on_save(text, ctx->user_data);
    g_free(text);
    gtk_window_destroy(GTK_WINDOW(ctx->win));
}
static void on_editor_cancel(GtkWidget *btn, gpointer data) {
    EditorDlgCtx *ctx = (EditorDlgCtx *)data;
    gtk_window_destroy(GTK_WINDOW(ctx->win));
}

void zl_show_editor_dialog(
    void *parent_win,
    const char *title,
    const char *initial_text,
    ZlEditorSaveCb on_save,
    void *user_data
) {
    GtkWidget *win = adw_window_new();
    gtk_window_set_title(GTK_WINDOW(win), title ? title : "YAML 编辑器");
    gtk_window_set_default_size(GTK_WINDOW(win), 760, 560);
    gtk_window_set_modal(GTK_WINDOW(win), TRUE);
    if (parent_win) gtk_window_set_transient_for(GTK_WINDOW(win), GTK_WINDOW(parent_win));

    GtkWidget *tv_bar = adw_toolbar_view_new();
    GtkWidget *hb = adw_header_bar_new();
    GtkWidget *cancel_btn = gtk_button_new_with_label("取消");
    GtkWidget *save_btn = gtk_button_new_with_label("保存并重载");
    gtk_widget_add_css_class(save_btn, "suggested-action");
    adw_header_bar_pack_start(ADW_HEADER_BAR(hb), cancel_btn);
    adw_header_bar_pack_end(ADW_HEADER_BAR(hb), save_btn);
    adw_toolbar_view_add_top_bar(ADW_TOOLBAR_VIEW(tv_bar), hb);

    GtkWidget *sc = gtk_scrolled_window_new();
    GtkWidget *text_view = zl_text_view_new(1, 1);
    zl_text_view_set_text(text_view, initial_text ? initial_text : "");
    gtk_scrolled_window_set_child(GTK_SCROLLED_WINDOW(sc), text_view);
    adw_toolbar_view_set_content(ADW_TOOLBAR_VIEW(tv_bar), sc);
    adw_window_set_content(ADW_WINDOW(win), tv_bar);

    EditorDlgCtx *ctx = g_new0(EditorDlgCtx, 1);
    ctx->win = win;
    ctx->text_view = text_view;
    ctx->on_save = on_save;
    ctx->user_data = user_data;

    g_signal_connect(save_btn, "clicked", G_CALLBACK(on_editor_save), ctx);
    g_signal_connect(cancel_btn, "clicked", G_CALLBACK(on_editor_cancel), ctx);
    g_signal_connect(win, "destroy", G_CALLBACK(on_dlg_destroy), ctx);

    gtk_window_present(GTK_WINDOW(win));
}

