#define _POSIX_C_SOURCE 200809L
#include "zlash_c.h"
#include <errno.h>
#include <gio/gio.h>
#include <glib.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

/* ════════════════════════════════════════════════════════════════════════
 * 1. GLib / File / Process / Timer utilities
 * ════════════════════════════════════════════════════════════════════════ */

const char *zl_get_home_dir(void) {
    return g_get_home_dir();
}

int zl_mkdir_p(const char *path) {
    if (!path) return -1;
    return g_mkdir_with_parents(path, 0755);
}

int zl_file_exists(const char *path) {
    if (!path || !*path) return 0;
    return g_file_test(path, G_FILE_TEST_EXISTS | G_FILE_TEST_IS_REGULAR) ? 1 : 0;
}

char *zl_file_read(const char *path, size_t *len_out) {
    if (!path) return NULL;
    char *contents = NULL;
    gsize length = 0;
    if (!g_file_get_contents(path, &contents, &length, NULL)) {
        return NULL;
    }
    if (len_out) *len_out = (size_t)length;
    return contents;
}

int zl_file_write(const char *path, const char *data, size_t len) {
    if (!path) return -1;
    char *dir = g_path_get_dirname(path);
    g_mkdir_with_parents(dir, 0755);
    g_free(dir);
    return g_file_set_contents(path, data ? data : "", (gssize)len, NULL) ? 0 : -1;
}

int zl_file_remove(const char *path) {
    if (!path) return -1;
    return unlink(path);
}

int zl_symlink_if_missing(const char *target, const char *link_path) {
    if (!target || !link_path) return -1;
    struct stat st;
    if (lstat(link_path, &st) == 0) return 0;
    if (access(target, R_OK) != 0) return -1;
    return symlink(target, link_path);
}

void zl_free(void *ptr) {
    g_free(ptr);
}

typedef struct {
    ZlTimerCb cb;
    void *user_data;
} TimerCtx;

static gboolean timer_trampoline(gpointer data) {
    TimerCtx *ctx = (TimerCtx *)data;
    return ctx->cb(ctx->user_data) ? G_SOURCE_CONTINUE : G_SOURCE_REMOVE;
}

static void timer_free(gpointer data) {
    g_free(data);
}

uint32_t zl_timeout_add(uint32_t interval_ms, ZlTimerCb cb, void *user_data) {
    TimerCtx *ctx = g_new0(TimerCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    return (uint32_t)g_timeout_add_full(G_PRIORITY_DEFAULT, interval_ms, timer_trampoline, ctx, timer_free);
}

uint32_t zl_idle_add(ZlTimerCb cb, void *user_data) {
    TimerCtx *ctx = g_new0(TimerCtx, 1);
    ctx->cb = cb;
    ctx->user_data = user_data;
    return (uint32_t)g_idle_add_full(G_PRIORITY_DEFAULT_IDLE, timer_trampoline, ctx, timer_free);
}

void zl_source_remove(uint32_t source_id) {
    if (source_id > 0) g_source_remove(source_id);
}

struct ZlChild {
    GSubprocess *proc;
    GPid pid;
    gint refcount;
    volatile gint exited;
};

static ZlChild *child_ref(ZlChild *child) {
    g_atomic_int_inc(&child->refcount);
    return child;
}

static void child_unref(ZlChild *child) {
    if (g_atomic_int_dec_and_test(&child->refcount)) {
        if (child->proc) g_object_unref(child->proc);
        g_free(child);
    }
}

static void child_setup_pdeathsig(gpointer user_data) {
    prctl(PR_SET_PDEATHSIG, SIGTERM);
}

static void on_child_exited(GObject *source, GAsyncResult *res, gpointer user_data) {
    ZlChild *child = (ZlChild *)user_data;
    g_subprocess_wait_finish(G_SUBPROCESS(source), res, NULL);
    g_atomic_int_set(&child->exited, 1);
    child_unref(child);
}

ZlChild *zl_spawn_child(const char *const *argv, const char *cwd) {
    if (!argv || !argv[0]) return NULL;
    GSubprocessLauncher *launcher = g_subprocess_launcher_new(G_SUBPROCESS_FLAGS_NONE);
    if (cwd && *cwd) {
        g_subprocess_launcher_set_cwd(launcher, cwd);
    }
    g_subprocess_launcher_set_child_setup(launcher, child_setup_pdeathsig, NULL, NULL);

    GError *err = NULL;
    GSubprocess *proc = g_subprocess_launcher_spawnv(launcher, argv, &err);
    g_object_unref(launcher);
    if (!proc) {
        if (err) {
            g_warning("zl_spawn_child failed: %s", err->message);
            g_error_free(err);
        }
        return NULL;
    }

    ZlChild *child = g_new0(ZlChild, 1);
    child->proc = proc;
    child->refcount = 1;
    child->exited = 0;
    const char *id = g_subprocess_get_identifier(proc);
    if (id) child->pid = (GPid)strtol(id, NULL, 10);

    /* Wait asynchronously so we never call g_subprocess_get_if_exited on a live process */
    g_subprocess_wait_async(proc, NULL, on_child_exited, child_ref(child));
    return child;
}

int zl_child_is_alive(ZlChild *child) {
    if (!child) return 0;
    if (g_atomic_int_get(&child->exited)) return 0;
    if (child->pid > 0) {
        if (kill(child->pid, 0) != 0 && errno == ESRCH) {
            return 0;
        }
        return 1;
    }
    return 1;
}

void zl_child_stop(ZlChild *child) {
    if (!child || !child->proc) return;
    if (g_atomic_int_get(&child->exited)) return;

    if (child->pid > 0) {
        if (kill(child->pid, SIGTERM) == 0) {
            for (int i = 0; i < 15; i++) {
                if (g_atomic_int_get(&child->exited)) return;
                if (kill(child->pid, 0) != 0 && errno == ESRCH) {
                    g_atomic_int_set(&child->exited, 1);
                    return;
                }
                g_usleep(50000);
            }
            kill(child->pid, SIGKILL);
        }
    }
    g_subprocess_force_exit(child->proc);
    g_atomic_int_set(&child->exited, 1);
}

void zl_child_free(ZlChild *child) {
    if (!child) return;
    zl_child_stop(child);
    child_unref(child);
}

int zl_run_sync(const char *const *argv, char **stdout_out, char **stderr_out) {
    if (!argv || !argv[0]) return -1;
    gint status = -1;
    GError *err = NULL;
    gboolean ok = g_spawn_sync(
        NULL,
        (gchar **)argv,
        NULL,
        G_SPAWN_SEARCH_PATH,
        NULL,
        NULL,
        stdout_out,
        stderr_out,
        &status,
        &err
    );
    if (!ok) {
        if (err) {
            if (stderr_out && !*stderr_out) *stderr_out = g_strdup(err->message);
            g_error_free(err);
        }
        return -1;
    }
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    return -1;
}
