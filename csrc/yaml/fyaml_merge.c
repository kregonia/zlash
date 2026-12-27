#include "zlash_c.h"
#include <glib.h>
#include <libfyaml.h>
#include <string.h>

/* ════════════════════════════════════════════════════════════════════════
 * 2. libfyaml YAML merge engine
 * ════════════════════════════════════════════════════════════════════════ */

static void merge_yaml_mapping(struct fy_document *dst_doc, struct fy_node *dst_map, struct fy_node *src_map) {
    if (!dst_doc || !dst_map || !src_map) return;
    if (!fy_node_is_mapping(dst_map) || !fy_node_is_mapping(src_map)) return;

    void *iter = NULL;
    struct fy_node_pair *pair;
    while ((pair = fy_node_mapping_iterate(src_map, &iter)) != NULL) {
        struct fy_node *key = fy_node_pair_key(pair);
        struct fy_node *val = fy_node_pair_value(pair);
        if (!key || !val) continue;

        size_t key_len = 0;
        const char *key_str = fy_node_get_scalar(key, &key_len);

        /* Special Clash Verge style helpers: prepend-rules / append-rules */
        if (key_str && key_len == 13 && memcmp(key_str, "prepend-rules", 13) == 0 && fy_node_is_sequence(val)) {
            struct fy_node_pair *rules_pair = fy_node_mapping_lookup_pair_by_string(dst_map, "rules", FY_NT);
            struct fy_node *rules = rules_pair ? fy_node_pair_value(rules_pair) : NULL;
            if (!rules || !fy_node_is_sequence(rules)) {
                struct fy_node *new_rules = fy_node_copy(dst_doc, val);
                if (rules_pair) {
                    fy_node_pair_set_value(rules_pair, new_rules);
                } else {
                    fy_node_mapping_append(dst_map, fy_node_create_scalar(dst_doc, "rules", FY_NT), new_rules);
                }
            } else {
                struct fy_node *merged_seq = fy_node_create_sequence(dst_doc);
                void *siter = NULL;
                struct fy_node *item;
                while ((item = fy_node_sequence_iterate(val, &siter)) != NULL) {
                    fy_node_sequence_append(merged_seq, fy_node_copy(dst_doc, item));
                }
                siter = NULL;
                while ((item = fy_node_sequence_iterate(rules, &siter)) != NULL) {
                    fy_node_sequence_append(merged_seq, fy_node_copy(dst_doc, item));
                }
                fy_node_pair_set_value(rules_pair, merged_seq);
            }
            continue;
        }
        if (key_str && key_len == 12 && memcmp(key_str, "append-rules", 12) == 0 && fy_node_is_sequence(val)) {
            struct fy_node_pair *rules_pair = fy_node_mapping_lookup_pair_by_string(dst_map, "rules", FY_NT);
            struct fy_node *rules = rules_pair ? fy_node_pair_value(rules_pair) : NULL;
            if (!rules || !fy_node_is_sequence(rules)) {
                struct fy_node *new_rules = fy_node_copy(dst_doc, val);
                if (rules_pair) {
                    fy_node_pair_set_value(rules_pair, new_rules);
                } else {
                    fy_node_mapping_append(dst_map, fy_node_create_scalar(dst_doc, "rules", FY_NT), new_rules);
                }
            } else {
                void *siter = NULL;
                struct fy_node *item;
                while ((item = fy_node_sequence_iterate(val, &siter)) != NULL) {
                    fy_node_sequence_append(rules, fy_node_copy(dst_doc, item));
                }
            }
            continue;
        }

        struct fy_node_pair *existing_pair = key_str ? fy_node_mapping_lookup_pair_by_string(dst_map, key_str, key_len) : NULL;
        struct fy_node *existing = existing_pair ? fy_node_pair_value(existing_pair) : NULL;
        if (existing && fy_node_is_mapping(existing) && fy_node_is_mapping(val)) {
            merge_yaml_mapping(dst_doc, existing, val);
        } else if (existing_pair) {
            fy_node_pair_set_value(existing_pair, fy_node_copy(dst_doc, val));
        } else {
            fy_node_mapping_append(dst_map, fy_node_copy(dst_doc, key), fy_node_copy(dst_doc, val));
        }
    }
}

int zl_yaml_validate_string(const char *yaml, size_t len) {
    if (!yaml || len == 0) return 0;
    struct fy_document *doc = fy_document_build_from_string(NULL, yaml, len);
    if (!doc) return 0;
    struct fy_node *root = fy_document_root(doc);
    int valid = (root && fy_node_is_mapping(root)) ? 1 : 0;
    fy_document_destroy(doc);
    return valid;
}

int zl_yaml_merge_to_file(
    const char *base_path,
    const char *override_path,
    const char *runtime_override_yaml,
    const char *out_path,
    char **err_out
) {
    if (!out_path) {
        if (err_out) *err_out = g_strdup("Missing output path");
        return -1;
    }

    struct fy_document *base_doc = NULL;
    if (base_path && *base_path && zl_file_exists(base_path)) {
        base_doc = fy_document_build_from_file(NULL, base_path);
        if (!base_doc) {
            if (err_out) *err_out = g_strdup_printf("Failed to parse base YAML: %s", base_path);
            return -1;
        }
    } else {
        const char *minimal = "mixed-port: 7897\nmode: rule\nproxies: []\nproxy-groups: []\nrules:\n  - MATCH,DIRECT\n";
        base_doc = fy_document_build_from_string(NULL, minimal, strlen(minimal));
    }

    struct fy_node *base_root = fy_document_root(base_doc);
    if (!base_root || !fy_node_is_mapping(base_root)) {
        fy_document_destroy(base_doc);
        if (err_out) *err_out = g_strdup("Base YAML root is not a mapping");
        return -1;
    }

    struct fy_document *ovr_doc = NULL;
    if (override_path && *override_path && zl_file_exists(override_path)) {
        ovr_doc = fy_document_build_from_file(NULL, override_path);
        if (ovr_doc) {
            struct fy_node *ovr_root = fy_document_root(ovr_doc);
            if (ovr_root && fy_node_is_mapping(ovr_root)) {
                merge_yaml_mapping(base_doc, base_root, ovr_root);
            }
        }
    }

    struct fy_document *rt_doc = NULL;
    if (runtime_override_yaml && *runtime_override_yaml) {
        rt_doc = fy_document_build_from_string(NULL, runtime_override_yaml, strlen(runtime_override_yaml));
        if (!rt_doc) {
            fy_document_destroy(base_doc);
            if (ovr_doc) fy_document_destroy(ovr_doc);
            if (err_out) *err_out = g_strdup("Failed to parse runtime override YAML");
            return -1;
        }
        struct fy_node *rt_root = fy_document_root(rt_doc);
        if (rt_root && fy_node_is_mapping(rt_root)) {
            merge_yaml_mapping(base_doc, base_root, rt_root);
        }
    }

    char *dir = g_path_get_dirname(out_path);
    g_mkdir_with_parents(dir, 0755);
    g_free(dir);

    int rc = fy_emit_document_to_file(base_doc, FYECF_MODE_BLOCK | FYECF_INDENT_2, out_path);
    fy_document_destroy(base_doc);
    if (rt_doc) fy_document_destroy(rt_doc);
    if (ovr_doc) fy_document_destroy(ovr_doc);
    if (rc != 0) {
        if (err_out) *err_out = g_strdup_printf("Failed to emit merged YAML to %s", out_path);
        return -1;
    }
    return 0;
}

