#include "zlash_c.h"
#include <cairo.h>

/* ── Cairo Real-time Traffic Graph ─────────────────────────────────────── */

static void draw_series(
    cairo_t *cr,
    int width,
    int height,
    const uint64_t *samples,
    int count,
    double max_val,
    double r,
    double g,
    double b
) {
    if (count < 2) return;
    double pad_top = 12.0;
    double pad_bottom = 10.0;
    double usable_h = (double)height - pad_top - pad_bottom;
    double step_x = (double)width / (double)(count - 1);

    /* Filled area */
    cairo_move_to(cr, 0.0, (double)height - pad_bottom);
    for (int i = 0; i < count; i++) {
        double x = (double)i * step_x;
        double ratio = (double)samples[i] / max_val;
        if (ratio > 1.0) ratio = 1.0;
        double y = pad_top + usable_h * (1.0 - ratio);
        cairo_line_to(cr, x, y);
    }
    cairo_line_to(cr, (double)width, (double)height - pad_bottom);
    cairo_close_path(cr);
    cairo_set_source_rgba(cr, r, g, b, 0.16);
    cairo_fill(cr);

    /* Crisp stroke line */
    for (int i = 0; i < count; i++) {
        double x = (double)i * step_x;
        double ratio = (double)samples[i] / max_val;
        if (ratio > 1.0) ratio = 1.0;
        double y = pad_top + usable_h * (1.0 - ratio);
        if (i == 0) cairo_move_to(cr, x, y);
        else cairo_line_to(cr, x, y);
    }
    cairo_set_source_rgba(cr, r, g, b, 0.92);
    cairo_set_line_width(cr, 2.0);
    cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND);
    cairo_stroke(cr);
}

void zl_cairo_draw_traffic_graph(
    void *cr_ptr,
    int width,
    int height,
    const uint64_t *up_samples,
    const uint64_t *down_samples,
    int count
) {
    cairo_t *cr = (cairo_t *)cr_ptr;
    if (width <= 0 || height <= 0 || count < 2) return;

    /* Subtle horizontal gridlines */
    cairo_set_line_width(cr, 1.0);
    cairo_set_source_rgba(cr, 0.55, 0.58, 0.65, 0.18);
    for (int i = 1; i <= 3; i++) {
        double y = (double)height * ((double)i / 4.0);
        cairo_move_to(cr, 0.0, y);
        cairo_line_to(cr, (double)width, y);
    }
    cairo_stroke(cr);

    uint64_t max_u = 1024;
    for (int i = 0; i < count; i++) {
        if (up_samples[i] > max_u) max_u = up_samples[i];
        if (down_samples[i] > max_u) max_u = down_samples[i];
    }
    double max_val = (double)max_u * 1.15;

    /* Download: sky blue; Upload: emerald green */
    draw_series(cr, width, height, down_samples, count, max_val, 0.21, 0.52, 0.89);
    draw_series(cr, width, height, up_samples, count, max_val, 0.18, 0.76, 0.49);
}
