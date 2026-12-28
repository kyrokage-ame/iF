#ifndef IF_H
#define IF_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

#define IF_VERSION "0.1.0"

typedef enum {
    IF_OK = 0,
    IF_ERR_OOM = -1,
    IF_ERR_INVALID = -2,
    IF_ERR_PARSE = -3,
    IF_ERR_IO = -4,
    IF_ERR_NETWORK = -5,
    IF_ERR_UNSUPPORTED = -6,
    IF_ERR_UNSUPPORTED_TLS = -7,
    IF_ERR_NOT_FOUND = -8,
    IF_ERR_NAVIGATION_BLOCKED = -9,
    IF_ERR_TLS = -10,
    IF_ERR_CERT = -11,
    IF_ERR_ERROR_PAGE = -20,
    IF_ERR_DOWNLOAD = -21,
    IF_ERR_DOWNLOAD_DANGER = -22
} IllcaError;

/* if_host_render error page: on fetch/data/file failure or an empty-body
   HTTP error it still writes pixels (white error document, no scripts,
   no extensions, no continue link for cert errors) and returns
   IF_ERR_ERROR_PAGE. The shell must display the pixels on that code.
   Kind: 0 none, 1 dns, 2 connect, 3 timeout, 4 tls, 5 cert,
   6 http_status, 7 file, 8 data, 9 unsupported_scheme, 10 network. */
int if_host_last_error_kind(void);
int if_host_last_error_status(void);
int if_host_last_error_name(char *buf, size_t cap);
int if_host_last_error_detail(char *buf, size_t cap);

/* ---------- arena ---------- */
typedef struct IllcaArena IllcaArena;
typedef struct IllcaMem IllcaMem;
IllcaArena *if_arena_new(size_t block_size);
void if_arena_destroy(IllcaArena *a);
void *if_arena_alloc(IllcaArena *a, size_t size, size_t align);
void *if_arena_alloc_zero(IllcaArena *a, size_t size, size_t align);
char *if_arena_strdup(IllcaArena *a, const char *s);
char *if_arena_strndup(IllcaArena *a, const char *s, size_t n);
size_t if_arena_bytes_used(const IllcaArena *a);
size_t if_arena_bytes_reserved(const IllcaArena *a);

/* ---------- string view / buffer ---------- */
typedef struct { const char *data; size_t len; } IllcaStrView;
IllcaStrView if_sv(const char *s);
IllcaStrView if_sv_n(const char *s, size_t n);
bool if_sv_eq(IllcaStrView a, IllcaStrView b);
bool if_sv_eq_cstr(IllcaStrView a, const char *b);
bool if_sv_eq_ci(IllcaStrView a, const char *b);
IllcaStrView if_sv_trim(IllcaStrView a);

typedef struct { char *data; size_t len; size_t cap; } IllcaBuf;
void if_buf_init(IllcaBuf *b);
void if_buf_free(IllcaBuf *b);
int if_buf_append(IllcaBuf *b, const void *data, size_t n);
int if_buf_append_str(IllcaBuf *b, const char *s);
int if_buf_append_sv(IllcaBuf *b, IllcaStrView s);
int if_buf_append_char(IllcaBuf *b, char c);
int if_buf_appendf(IllcaBuf *b, const char *fmt, ...);
const char *if_buf_cstr(IllcaBuf *b);

/* ---------- hash table (string key -> void*) ---------- */
typedef struct IllcaHash IllcaHash;
IllcaHash *if_hash_new(size_t initial_capacity);
void if_hash_destroy(IllcaHash *h);
int if_hash_set(IllcaHash *h, const char *key, void *value);
void *if_hash_get(const IllcaHash *h, const char *key);
bool if_hash_has(const IllcaHash *h, const char *key);
int if_hash_remove(IllcaHash *h, const char *key);
size_t if_hash_size(const IllcaHash *h);
typedef void (*IllcaHashIterFn)(const char *key, void *value, void *ud);
void if_hash_foreach(const IllcaHash *h, IllcaHashIterFn fn, void *ud);
IllcaArena *if_arena_new_ex(size_t, IllcaMem *, int, uint32_t, uint32_t);
int if_arena_attach_mem(IllcaArena *, IllcaMem *, int, uint32_t, uint32_t);
int if_arena_detach_mem(IllcaArena *);
void if_arena_reset(IllcaArena *);
size_t if_arena_accounted_bytes(const IllcaArena *);
bool if_arena_is_accounted(const IllcaArena *);
void *if_arena_mem(const IllcaArena *);
size_t if_arena_block_count(const IllcaArena *);
size_t if_arena_alloc_count(const IllcaArena *);
size_t if_arena_failed_count(const IllcaArena *);
size_t if_arena_injected_count(const IllcaArena *);
void if_arena_set_fail_at(IllcaArena *, size_t);
void if_arena_set_fail_every(IllcaArena *, size_t);
void if_arena_set_fail_permille(IllcaArena *, uint32_t, uint64_t);
int if_buf_append_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, const void *, size_t);
int if_buf_append_str_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, const char *);
int if_buf_append_char_ex(IllcaBuf *, IllcaMem *, int, uint32_t, uint32_t, char);
void if_buf_free_ex(IllcaBuf *, IllcaMem *);
IllcaHash *if_hash_new_ex(size_t, IllcaMem *, int, uint32_t, uint32_t);
bool if_hash_is_accounted(const IllcaHash *);
size_t if_hash_capacity_bytes(const IllcaHash *);

/* ---------- UTF-8 ---------- */
size_t if_utf8_decode(const char *s, size_t len, uint32_t *out_cp);
size_t if_utf8_encode(uint32_t cp, char out[4]);
size_t if_utf8_count(const char *s, size_t len);
bool if_utf8_valid(const char *s, size_t len);

/* ---------- JSON ---------- */
typedef enum { IF_JSON_NULL, IF_JSON_BOOL, IF_JSON_NUM, IF_JSON_STR, IF_JSON_ARRAY, IF_JSON_OBJECT } IllcaJsonType;
typedef struct IllcaJson IllcaJson;
struct IllcaJson {
    IllcaJsonType type;
    bool boolean;
    double number;
    const char *string;
    IllcaJson **items;
    const char **keys;
    size_t len;
};
int if_json_parse(IllcaArena *arena, const char *text, size_t len, IllcaJson **out, char *err, size_t errcap);
const IllcaJson *if_json_get(const IllcaJson *obj, const char *key);
const char *if_json_get_str(const IllcaJson *obj, const char *key, const char *fallback);
double if_json_get_num(const IllcaJson *obj, const char *key, double fallback);
int if_json_stringify(const IllcaJson *v, IllcaBuf *out);

/* ---------- URL ---------- */
typedef struct {
    const char *scheme;
    const char *username;
    const char *password;
    const char *host;
    int port;
    const char *path;
    const char *query;
    const char *fragment;
    bool has_authority;
} IllcaUrl;
int if_url_parse(IllcaArena *arena, const char *input, IllcaUrl *out);
int if_url_serialize(const IllcaUrl *u, IllcaBuf *out);
int if_url_resolve(IllcaArena *arena, const char *base, const char *rel, char **out);
int if_url_origin(IllcaArena *arena, const char *url, char **out_origin);
bool if_url_same_origin(const char *a, const char *b);
int if_url_default_port(const char *scheme);

/* ---------- DOM ---------- */
typedef enum { IF_NODE_DOCUMENT, IF_NODE_ELEMENT, IF_NODE_TEXT, IF_NODE_COMMENT } IllcaNodeType;
typedef struct IllcaNode IllcaNode;
typedef struct { char *name; char *value; } IllcaAttr;
struct IllcaNode {
    IllcaNodeType type;
    char *tag;
    char *text;
    IllcaAttr *attrs;
    size_t attr_len;
    size_t attr_cap;
    IllcaNode *parent;
    IllcaNode *first_child;
    IllcaNode *last_child;
    IllcaNode *next_sibling;
    IllcaNode *prev_sibling;
    void *computed;
    void *js_wrapper;
    void *layout_box;
    uint32_t node_id;
};
typedef struct {
    IllcaArena *arena;
    IllcaNode *root;
    char *url;
    char *title;
    uint32_t next_node_id;
} IllcaDocument;
IllcaDocument *if_document_new(void);
void if_document_destroy(IllcaDocument *doc);
int if_html_parse(IllcaDocument *doc, const char *html, size_t len);
typedef void (*IllcaHtmlScriptCallback)(void *ud, IllcaNode *node, bool in_template);
int if_html_parse_with_scripts(IllcaDocument *doc, const char *html, size_t len, IllcaHtmlScriptCallback script_cb, void *script_ud);
int if_html_parse_bytes(IllcaDocument *doc, const uint8_t *bytes, size_t len, const char *transport_label, int *out_enc, IllcaHtmlScriptCallback script_cb, void *script_ud);
typedef struct IllcaHtmlStream IllcaHtmlStream;
int if_html_parse_ex(IllcaDocument *doc, const char *html, size_t len, IllcaHtmlScriptCallback script_cb, void *script_ud, bool scripting_enabled);
IllcaHtmlStream *if_html_stream_new(IllcaDocument *doc, IllcaHtmlScriptCallback script_cb, void *script_ud);
IllcaHtmlStream *if_html_stream_new_ex(IllcaDocument *doc, IllcaHtmlScriptCallback script_cb, void *script_ud, bool scripting_enabled);
int if_html_stream_feed(IllcaHtmlStream *stream, const char *data, size_t len);
int if_html_stream_feed_bytes(IllcaHtmlStream *stream, const uint8_t *data, size_t len, const char *transport_label, int *out_enc);
int if_html_stream_write(IllcaHtmlStream *stream, const char *data, size_t len);
int if_html_stream_finish(IllcaHtmlStream *stream);
void if_html_stream_free(IllcaHtmlStream *stream);
size_t if_html_stream_pending_bytes(IllcaHtmlStream *stream);
int if_html_stream_encoding(IllcaHtmlStream *stream);
int if_html_document_open(IllcaDocument *doc, IllcaHtmlScriptCallback script_cb, void *script_ud, bool scripting_enabled);
int if_html_document_write(IllcaDocument *doc, const char *data, size_t len);
int if_html_document_writeln(IllcaDocument *doc, const char *data, size_t len);
int if_html_document_close(IllcaDocument *doc);
size_t if_html_document_write_pending(IllcaDocument *doc);
#ifndef IF_EVENT_DESCRIPTOR_DEFINED
#define IF_EVENT_DESCRIPTOR_DEFINED
typedef struct { char type[32]; IllcaNode *target; IllcaNode *related_target; IllcaNode *submitter; bool bubbles; bool cancelable; bool composed; } IllcaEventDescriptor;
typedef struct { IllcaEventDescriptor *items; size_t len; size_t cap; } IllcaEventDescriptorList;
#endif
int if_html_document_drain_lifecycle_events(IllcaDocument *doc, IllcaEventDescriptorList *out_events);
uint32_t if_html_document_generation(const IllcaDocument *doc);
size_t if_html_document_lifecycle_pending(const IllcaDocument *doc);
int if_document_lifecycle_advance(IllcaDocument *doc, int stage, IllcaEventDescriptorList *out_events);
int if_document_ready_state(const IllcaDocument *doc, IllcaBuf *out);
int if_document_ready_state_code(const IllcaDocument *doc);
void if_event_descriptor_list_free(IllcaEventDescriptorList *list);
int if_html_document_throw_counter_adjust(IllcaDocument *doc, int delta);
int if_html_document_ignore_destructive_adjust(IllcaDocument *doc, int delta);
int if_html_document_throw_counter(const IllcaDocument *doc);
int if_html_document_ignore_destructive_counter(const IllcaDocument *doc);
uint32_t if_host_document_generation(void);
bool if_html_script_parser_inserted(const IllcaNode *node);
bool if_html_script_already_started(const IllcaNode *node);
bool if_html_script_force_async(const IllcaNode *node);
size_t if_host_document_lifecycle_pending(void);
int if_html_script_kind(IllcaNode *node);
int if_host_document_encoding(void);
int if_host_script_parse_stats(size_t *out_counts, size_t cap, size_t *out_in_template);
IllcaNode *if_dom_create_element(IllcaDocument *doc, const char *tag);
IllcaNode *if_dom_create_text(IllcaDocument *doc, const char *text);
void if_dom_append_child(IllcaNode *parent, IllcaNode *child);
void if_dom_remove_child(IllcaNode *parent, IllcaNode *child);
const char *if_dom_get_attr(const IllcaNode *node, const char *name);
int if_dom_set_attr(IllcaDocument *doc, IllcaNode *node, const char *name, const char *value);
bool if_dom_has_class(const IllcaNode *node, const char *cls);
int if_dom_text_content(const IllcaNode *node, IllcaBuf *out);
int if_dom_set_text_content(IllcaDocument *doc, IllcaNode *node, const char *text);
IllcaNode *if_dom_get_element_by_id(IllcaDocument *doc, const char *id);
typedef struct { IllcaNode **items; size_t len; size_t cap; } IllcaNodeList;
void if_node_list_free(IllcaNodeList *l);
int if_dom_query_selector_all(IllcaNode *root, const char *selector, IllcaNodeList *out);
IllcaNode *if_dom_query_selector(IllcaNode *root, const char *selector);
int if_dom_dump(const IllcaNode *node, IllcaBuf *out);

/* ---------- CSS ---------- */
typedef enum { IF_DISPLAY_BLOCK, IF_DISPLAY_INLINE, IF_DISPLAY_INLINE_BLOCK, IF_DISPLAY_FLEX, IF_DISPLAY_NONE } IllcaDisplay;
typedef enum { IF_POSITION_STATIC, IF_POSITION_RELATIVE, IF_POSITION_ABSOLUTE, IF_POSITION_FIXED } IllcaPosition;
typedef enum { IF_LEN_AUTO, IF_LEN_PX, IF_LEN_PERCENT, IF_LEN_EM, IF_LEN_REM, IF_LEN_VW, IF_LEN_VH, IF_LEN_FIT, IF_LEN_CALC } IllcaLenUnit;
typedef struct { float value; IllcaLenUnit unit; float percent; } IllcaLength;
typedef enum { IF_FLEX_ROW, IF_FLEX_COLUMN } IllcaFlexDir;
typedef enum { IF_ALIGN_START, IF_ALIGN_CENTER, IF_ALIGN_END, IF_ALIGN_STRETCH, IF_ALIGN_SPACE_BETWEEN } IllcaAlign;
typedef enum { IF_TEXT_LEFT, IF_TEXT_CENTER, IF_TEXT_RIGHT } IllcaTextAlign;
typedef struct {
    IllcaDisplay display;
    IllcaPosition position;
    IllcaLength width, height;
    IllcaLength margin[4];
    IllcaLength padding[4];
    float border_width[4];
    uint32_t color;
    uint32_t background_color;
    bool has_background;
    uint32_t border_color;
    float font_size;
    int font_weight;
    IllcaTextAlign text_align;
    IllcaFlexDir flex_direction;
    IllcaAlign justify_content;
    IllcaAlign align_items;
    float gap;
    IllcaLength top, left, right, bottom;
    float opacity;
    bool visibility_hidden;
    IllcaHash *custom_props;
    IllcaLength min_width, max_width, min_height, max_height;
    int box_sizing;
    float flex_grow, flex_shrink;
    IllcaLength flex_basis;
    int flex_wrap;
    int order;
    int align_self;
    int align_content;
    float line_height;
    int white_space;
    bool overflow_hidden;
    int float_side;
    int clear_side;
    float aspect_ratio;
    char *bg_image;
    int bg_size;
    char *grid_cols;
    char *grid_rows;
    char *grid_areas;
    char *grid_column;
    char *grid_row;
    char *grid_area;
    float gap_row;
    int justify_items;
    int justify_self;
    float border_radius;
    float transform_dx;
    float transform_dy;
    float transform_scale;
    int z_index;
} IllcaComputedStyle;
typedef struct IllcaStylesheet IllcaStylesheet;
int if_css_parse(IllcaArena *arena, const char *css, size_t len, IllcaStylesheet **out);
#ifndef IF_CSS_IMPORT_DEFINED
#define IF_CSS_IMPORT_DEFINED
typedef struct { char url[1024]; char layer[128]; char supports[512]; char media[512]; bool has_layer; bool layer_anonymous; } IllcaCssImport;
#endif
int if_css_parse_imports(const char *css, size_t len, IllcaCssImport *out, size_t cap, size_t *out_len);
int if_css_wrap_imported(const char *css_text, const char *layer, const char *supports, const char *media, char *out, size_t cap, size_t *out_len);
void if_css_stylesheet_destroy(IllcaStylesheet *s);
size_t if_css_rule_count(const IllcaStylesheet *s);
bool if_css_selector_matches(const IllcaNode *node, const char *selector);
void if_css_set_viewport(float viewport_w, float viewport_h);
void if_css_set_scroll_state(const IllcaNode *node, uint32_t bits);
void if_css_clear_scroll_state(void);
void if_css_set_shadow_host(const IllcaNode *node, bool on);
void if_css_set_slotted(const IllcaNode *node, bool on);
void if_css_clear_shadow(void);
void if_layout_invalidate_measure_cache(void);
void if_css_set_current_url(const char *url);
void if_css_set_media_env(bool dark, bool reduced_motion, bool hover_none, bool pointer_coarse);
void if_css_set_media_env_ex(bool dark, bool reduced_motion, bool hover_none, bool pointer_coarse, int any_hover_none, int any_pointer_coarse);
int if_css_compute(IllcaDocument *doc, IllcaStylesheet *sheet, float viewport_w, float viewport_h);
const IllcaComputedStyle *if_css_computed(const IllcaNode *node);
bool if_css_parse_color(const char *s, uint32_t *out_rgba);

/* ---------- layout / rendering ---------- */
typedef enum { IF_DRAW_RECT, IF_DRAW_TEXT } IllcaDrawKind;
typedef struct {
    IllcaDrawKind kind;
    float x, y, w, h;
    uint32_t color;
    char *text;
    float font_size;
    int font_weight;
    char *image_url;
    float radius;
} IllcaDrawItem;
typedef struct {
    IllcaArena *arena;
    IllcaDrawItem *items;
    size_t len;
    size_t cap;
    float content_height;
} IllcaDisplayList;
int if_layout(IllcaDocument *doc, float viewport_w, float viewport_h, IllcaDisplayList *out);
bool if_layout_content_extent(const IllcaDisplayList *dl, float *out_w, float *out_h);
void if_layout_set_document_stylesheet(IllcaDocument *doc, IllcaStylesheet *sheet);
bool if_layout_node_rect(const IllcaNode *node, float *out_x, float *out_y, float *out_w, float *out_h);
bool if_layout_node_offset(const IllcaNode *node, float *out_left, float *out_top, float *out_w, float *out_h, IllcaNode **out_parent);
bool if_layout_node_client(const IllcaNode *node, float *out_left, float *out_top, float *out_w, float *out_h);
bool if_layout_node_scroll_size(const IllcaNode *node, float *out_w, float *out_h);
typedef struct { double x; double y; double width; double height; } IllcaDomRect;
typedef struct {
    IllcaDomRect border_box;
    IllcaDomRect padding_box;
    IllcaDomRect margin_box;
    IllcaNode *offset_parent;
    double offset_left;
    double offset_top;
    double offset_width;
    double offset_height;
    double client_left;
    double client_top;
    double client_width;
    double client_height;
    double scroll_left;
    double scroll_top;
    double scroll_width;
    double scroll_height;
    bool has_box;
    bool is_rendered;
} IllcaDomLayoutMetrics;
typedef struct IllcaDomRange IllcaDomRange;
typedef bool (*IllcaDomLayoutNodeFn)(void *ud, IllcaNode *node, IllcaDomLayoutMetrics *out);
typedef bool (*IllcaDomLayoutRangeFn)(void *ud, IllcaDomRange *range, IllcaDomRect *out_rects, size_t cap, size_t *out_len);
int if_document_kind(const IllcaDocument *doc);
bool if_document_is_html(const IllcaDocument *doc);
bool if_document_is_xml(const IllcaDocument *doc);
int if_document_content_type(const IllcaDocument *doc, IllcaBuf *out);
int if_document_set_content_type(IllcaDocument *doc, const char *content_type);
int if_document_set_kind(IllcaDocument *doc, int kind);
IllcaDocument *if_document_new_xml(void);
IllcaDocument *if_dom_create_html_document(const char *title, int *out_err);
void if_display_list_destroy(IllcaDisplayList *dl);
typedef struct { int width; int height; uint32_t *pixels; } IllcaFramebuffer;
int if_framebuffer_new(IllcaFramebuffer *fb, int width, int height, uint32_t clear_rgba);
void if_framebuffer_free(IllcaFramebuffer *fb);
void if_rasterize(const IllcaDisplayList *dl, IllcaFramebuffer *fb, float scroll_y);
void if_rasterize_scaled(const IllcaDisplayList *dl, IllcaFramebuffer *fb, float scroll_y, float scale);
float if_render_set_scale(float scale);
float if_render_scale(void);
#ifndef IF_FACE_DESCRIPTOR_DEFINED
#define IF_FACE_DESCRIPTOR_DEFINED
typedef struct {
    char family[128];
    int weight_min;
    int weight_max;
    int style;
    float stretch_min;
    float stretch_max;
    uint32_t unicode_ranges[8][2];
    int unicode_count;
    int font_display;
    float size_adjust;
    float ascent_override;
    float descent_override;
    float line_gap_override;
} IllcaFaceDescriptor;
#endif
int if_render_register_webfont(const uint8_t *data, size_t len, int face_index);
int if_render_register_webfont_ex(const uint8_t *data, size_t len, int face_index, const IllcaFaceDescriptor *desc);
int if_render_register_webfont_local(const char *local_name, const IllcaFaceDescriptor *desc);
size_t if_render_webfont_count(void);
void if_render_clear_webfonts(void);
void if_canvas_clear_font_chains(void);
void if_image_clear_font_chains(void);
int if_canvas_set_font_chain_for(const uint8_t *family, size_t family_len, int weight, int style, const void *chain);
int if_canvas_set_font_chain_for_ranges(const uint8_t *family, size_t family_len, int weight, int style, const void *chain, const uint32_t (*ranges)[2], size_t range_count);
int if_canvas_font_chain_count(void);
int if_image_set_font_chain_for(const uint8_t *family, size_t family_len, int weight, int style, const void *chain);
int if_image_set_font_chain_for_ranges(const uint8_t *family, size_t family_len, int weight, int style, const void *chain, const uint32_t (*ranges)[2], size_t range_count);
int if_image_font_chain_count(void);
int if_render_webfont_display_state(int font_display, int elapsed_ms, bool loaded);
void if_render_memory_warning(void);
size_t if_render_set_font_cache_budget(size_t bytes);
int if_render_set_font_file(int role, const char *path);
int if_render_set_font_data(int role, const uint8_t *data, size_t len, int face_index);
typedef struct IllcaFont IllcaFont;
typedef struct IllcaFontData IllcaFontData;
int if_font_data_create(const uint8_t *data, size_t len, IllcaFontData **out);
void if_font_data_destroy(IllcaFontData *blob);
int if_font_load_shared(IllcaFontData *blob, int face_index, IllcaFont **out);
size_t if_font_data_ref_count(const IllcaFont *font);
int if_render_font_role_family(int role, uint8_t *buf, size_t cap);
int if_render_font_role_has_glyph(int role, uint32_t codepoint);
void if_render_font_cache_clear(void);
void if_render_font_cache_stats(size_t *out_bytes, size_t *out_entries, size_t *out_budget);

typedef struct {
    uint32_t struct_size;
    uint32_t version;
    int profile;
    int js_profile;
    size_t memory_budget;
    size_t http_cache_bytes;
    size_t font_cache_bytes;
    size_t jit_code_budget;
    int wasm_jit_enabled;
    size_t wasm_jit_budget;
    int tor_enabled;
    size_t reserved[4]; /* reserved[0]: JS max_props, 0 = profile default */
} IllcaHostConfig;
int if_host_config_default(IllcaHostConfig *out, int profile);
int if_host_set_config(const IllcaHostConfig *config);
int if_host_get_config(IllcaHostConfig *out);
int if_host_apply_profile(int profile);
int if_host_set_jit_enabled(int enabled);
int if_host_jit_enabled(void);
int if_host_jit_effective(void);
int if_host_set_jit_tier_threshold(uint64_t calls);
uint64_t if_host_jit_tier_threshold(void);
int if_host_set_gc_threshold(size_t objects);
size_t if_host_gc_threshold(void);
int if_host_memory_warning(int level);
void if_host_set_animation_time(double seconds);
double if_host_animation_time(void);
float if_host_scroll_y(void);
float if_host_scroll_x(void);
int if_host_set_zoom(float scale);
float if_host_zoom(void);
int if_host_tick(double dt_s, float scroll_y);
int if_host_tick_xy(double dt_s, float scroll_x, float scroll_y);
int if_host_set_state_bits_by_id(const char *id, uint32_t bits);
int if_host_set_state_bits_at(float page_x, float page_y, uint32_t bits);
int if_host_throw_counter_adjust(int delta);
int if_host_ignore_destructive_adjust(int delta);
int if_host_pointer(float page_x, float page_y, int buttons);
int if_host_focus_at(float page_x, float page_y, int focus_visible);
int if_host_click_at(float page_x, float page_y);
int if_host_key(int key_code, uint32_t codepoint, int modifiers);
int if_host_ime(int action, const char *text);
int if_host_ime_composing(void);
size_t if_host_ime_composition_text(char *buf, size_t cap);
int if_host_ime_composition_rect(float *out_xywh);
int if_host_form_at(float page_x, float page_y, char *buf, size_t cap);
int if_host_form_set_value(const char *name, const char *value);
int if_host_form_set_value_at(float page_x, float page_y, const char *value);
int if_host_form_input_at(float page_x, float page_y, const char *value);
int if_host_select_options_at(float page_x, float page_y, char *buf, size_t cap);
int if_host_set_editing_overlay(int enabled);
int if_host_form_submit(float page_x, float page_y, char *url_buf, size_t url_cap, char *method_buf, size_t method_cap, char *body_buf, size_t body_cap);
bool if_host_link_at(float page_x, float page_y, char *buf, size_t cap);
int if_host_selection_begin_at(float page_x, float page_y);
int if_host_selection_extend_at(float page_x, float page_y);
void if_host_selection_clear(void);
size_t if_host_selection_text(char *buf, size_t cap);
size_t if_host_selection_rects(float *out_xywh, size_t cap_rects);
void if_host_selection_set_style(int enabled, uint32_t color_rgba, float corner_radius, float opacity, int shape);
void if_host_selection_style(int *out_enabled, uint32_t *out_color, float *out_radius, float *out_opacity, int *out_shape);
int if_host_caret_rect(float *out_xywh, int *out_visible);
int if_host_copy(void);
int if_host_paste(const char *text);
int if_host_clipboard_set_text(const char *text);
size_t if_host_clipboard_text(char *buf, size_t cap);
uint64_t if_host_clipboard_version(void);
int if_host_print_pending(void);
int if_host_print_ppm(unsigned char *buf, size_t cap, size_t *out_len, int *out_width, int *out_height);
void if_host_clear_interaction(void);
void if_host_set_media_env(int dark, int reduced_motion, int hover_none, int pointer_coarse);
void if_host_set_media_env_ex(int dark, int reduced_motion, int hover_none, int pointer_coarse, int any_hover_none, int any_pointer_coarse);
int if_host_get_media_env(int *out_dark, int *out_reduced_motion, int *out_hover_none, int *out_pointer_coarse, int *out_any_hover_none, int *out_any_pointer_coarse);
void if_host_observer_notify_stats(uint64_t *out_fired, uint64_t *out_calls, uint32_t *out_pending);
int if_host_set_page_visible(int visible);
int if_host_page_visible(void);
void if_host_visibility_stats(int *out_app_visible, int *out_active_hidden, uint64_t *out_events_total);
int if_host_set_window_focused(int focused);
int if_host_window_focused(void);
void if_host_lifecycle_stats(int *out_window_focused, uint64_t *out_events_total);
int if_host_before_unload(void);
int if_host_before_unload_rearm(void);
void if_host_unload_stats(uint64_t *out_before_unload_total, uint64_t *out_unload_total, uint64_t *out_prevented_total);
int if_host_set_before_unload_guard(int enabled);
int if_host_before_unload_guard(void);
int if_host_before_unload_allow_next(void);
void if_host_before_unload_guard_stats(int *out_enabled, int *out_allow_next, uint64_t *out_blocked_total);
int if_host_add_csp_policy(const char *policy, int report_only);
int if_host_clear_csp_policies(void);
int if_host_csp_policy_at(int index, char *buf, size_t cap, int *out_report_only);
void if_host_csp_stats(int *out_page_count, int *out_extra_count, uint64_t *out_captured_total, uint64_t *out_injected_total, uint64_t *out_frame_blocked_total);
int if_host_csp_allows(const char *directive, const char *url);
void if_host_csp_gate_stats(uint64_t *out_checked_total, uint64_t *out_blocked_total, uint64_t *out_report_only_total, int *out_frame_policy_count);
int if_host_csp_frame_policy_at(int index, char *buf, size_t cap);
typedef int (*IllcaHostNavigationCallback)(void *ud, int kind, const char *url, int ignore_cache);
void if_host_set_navigation_callback(IllcaHostNavigationCallback callback, void *ud);
void if_host_navigation_callback_stats(int *out_registered, uint64_t *out_calls, uint64_t *out_vetoed_total);
int if_host_request_navigate(const char *url);
int if_host_request_reload(int ignore_cache);
int if_host_peek_pending_navigation(char *buf, size_t cap, int *out_kind);
/* pending kind: 0=GET, 1=POST, 2=download. navigation callback kind: 0=navigate, 1=reload, 2=POST, 3=download.
   if_host_render returns IF_ERR_DOWNLOAD (-21) when the response is a
   download (pending kind 2) instead of a document. -10 is TLS failure. */
int if_host_pending_download_name(char *buf, size_t cap);
/* Download manager. Save dir resolution: explicit set_download_dir >
   IF_DOWNLOAD_DIR > <profile>/downloads > ~/Downloads > ".".
   With ask=1, start_pending requires a non-null dest_dir and keeps the
   pending download until the shell supplies one. start_pending only
   registers (attachment bodies already fetched are saved immediately);
   network transfer runs synchronously in if_download_run, so call it on
   a worker thread. Poll if_download_version() for progress/history
   changes, then read if_download_info/list JSON. Tor-context and .onion
   downloads are registered as failed with torBlocked=true and never
   connect directly. Dangerous names need if_download_accept_danger()
   before run; danger is "dangerous"/"accepted"/"unknown", never "safe".
   If IF_DOWNLOAD_HISTORY_FILE is set, terminal states append one JSON
   line per download to that file. */
int if_host_set_download_dir(const char *dir);
size_t if_host_download_dir(char *buf, size_t cap);
int if_host_set_download_ask(int enabled);
int if_host_download_ask(void);
int if_host_download_start_pending(const char *dest_dir, int *out_id);
int if_download_add(const char *url, const char *dest_dir, const char *suggested_name, int *out_id);
int if_download_add_ex(const char *url, const char *dest_dir, const char *suggested_name, int tor_context, int *out_id);
int if_download_run(int id, char *err, size_t errcap);
int if_download_pause(int id);
int if_download_resume(int id);
int if_download_cancel(int id);
int if_download_erase(int id, bool delete_file);
#ifndef IF_SPECIAL_H
int if_download_info(int id, IllcaBuf *out_json);
int if_download_list(IllcaBuf *out_json);
#endif
size_t if_download_count(void);
void if_download_clear_finished(void);
uint64_t if_download_version(void);
int if_download_is_dangerous(int id);
int if_download_accept_danger(int id);
int if_host_history_back(void);
int if_host_history_forward(void);
void if_host_history_stats(int *out_length, int *out_index, int *out_can_back, int *out_can_forward);
int if_host_take_pending_history(char *buf, size_t cap, char *state_buf, size_t state_cap, int *out_kind);
void if_host_interaction_stats(int *out_hover, int *out_active, int *out_focus, int *out_focus_visible);
int if_host_js_alive(void);
int if_host_js_pump(void);
int if_host_js_next_timer_delay_ms(void);
uint64_t if_host_js_pump_count(void);
int if_host_js_pump_wait(int timeout_ms);
void if_host_js_pump_wait_stats(uint64_t *out_waits, uint64_t *out_sleeps, uint64_t *out_slept_ms, uint64_t *out_timeouts);
void if_host_set_target(const char *id);
size_t if_host_target(uint8_t *buf, size_t cap);
int if_host_wasm_jit_enabled(void);
size_t if_host_wasm_jit_budget(void);
int if_host_set_tor_enabled(int enabled);
int if_host_tor_enabled(void);
int if_host_tor_status(void);
typedef struct {
    uint32_t struct_size;
    uint32_t version;
    int enabled;
    int status;
    int tls_bind_status;
    int certs_fail_stage;
    int reserved[4];
} IllcaHostTorDetail;
int if_host_tor_detail(IllcaHostTorDetail *out);
int if_host_set_tab_context(uint32_t tab_id, uint32_t container_id, const char *proxy_url, int tor_enabled);
int if_host_tab_context(uint32_t *out_tab_id, uint32_t *out_container_id, uint8_t *proxy_buf, size_t proxy_cap, int *out_tor_enabled);
int if_host_switch_tab(uint32_t tab_id);
int if_host_set_tab_cache_limit(size_t limit);
size_t if_host_tab_cache_limit(void);
int if_host_tab_evict(uint32_t tab_id);
int if_host_tab_info(uint32_t tab_id, int *out_state, uint8_t *url_buf, size_t url_cap, uint8_t *title_buf, size_t title_cap, float *out_scroll_x, float *out_scroll_y);
void if_host_tab_stats(uint32_t *out_active_id, size_t *out_parked, size_t *out_evicted, size_t *out_limit);
int if_host_tab_state_stats(uint32_t tab_id, size_t *out_perf_resources, int *out_pending_kind, size_t *out_reports, int *out_find_index);
int if_host_tab_resource_stats(uint32_t tab_id, size_t *out_images, size_t *out_image_bytes, size_t *out_webfont_pending, size_t *out_pdf_len, size_t *out_video_seg_bytes);
typedef struct {
    uint32_t struct_size;
    uint32_t id;
    uint32_t order;
    uint32_t workspace_id;
    uint32_t group_id;
    uint32_t flags;
    int state;
    uint32_t container_id;
    int tor_enabled;
    float scroll_x;
    float scroll_y;
    float zoom;
    int64_t created_ms;
    int64_t last_accessed_ms;
    char url[1024];
    char title[512];
} IllcaHostTabInfo;
typedef struct {
    uint32_t struct_size;
    uint32_t index;
    uint32_t original_id;
    uint32_t workspace_id;
    uint32_t group_id;
    uint32_t flags;
    uint32_t container_id;
    int tor_enabled;
    float scroll_x;
    float scroll_y;
    float zoom;
    int64_t closed_ms;
    char url[1024];
    char title[512];
} IllcaHostClosedTabInfo;
int if_host_tab_create(uint32_t *out_id);
int if_host_tab_create_ex(uint32_t flags, uint32_t workspace_id, uint32_t group_id, uint32_t *out_id);
int if_host_tab_close(uint32_t tab_id);
int if_host_tab_list(uint32_t *ids, size_t cap, size_t *out_len);
int if_host_tab_list_info(IllcaHostTabInfo *out, size_t cap, size_t *out_len);
int if_host_tab_set_pinned(uint32_t tab_id, int pinned);
int if_host_tab_set_workspace(uint32_t tab_id, uint32_t workspace_id);
int if_host_tab_set_group(uint32_t tab_id, uint32_t group_id);
int if_host_tab_move(uint32_t tab_id, size_t to_index);
int if_host_recently_closed_list_info(IllcaHostClosedTabInfo *out, size_t cap, size_t *out_len);
int if_host_recently_closed_restore(size_t index, uint32_t *out_id);
int if_host_recently_closed_clear(void);
int if_host_session_flush(void);
int if_host_session_last_exit_unclean(void);
int if_host_session_restored(void);
int if_host_session_discard(void);
int if_host_shutdown(void);
int if_host_webfont_stats(size_t *out_loaded, size_t *out_failed, size_t *out_skipped, size_t *out_registered);
size_t if_host_webfont_pending(void);
size_t if_host_webfont_pump(size_t max_count);
size_t if_host_webfont_expired(void);
size_t if_host_font_diag(uint8_t *buf, size_t cap);
void if_host_font_diag_clear(void);
size_t if_host_font_chain_registered(void);
size_t if_host_font_family_chain_count(void);
void if_host_font_family_chain_stats(size_t *out_total, size_t *out_ranged, size_t *out_capacity);
void if_host_text_cache_stats(uint64_t *out_measure_hits, uint64_t *out_measure_misses, uint64_t *out_shaped_hits, uint64_t *out_shaped_misses);
void if_host_set_scroll_anim_redraw_gate(int enabled);
int if_host_scroll_anim_redraw_gate(void);
void if_host_scroll_anim_stats(size_t *out_intervals, int *out_unknown, uint64_t *out_gate_suppressed);
double if_host_perf_time_origin_ms(void);
void if_host_perf_stats(double *out_fetch_ms, double *out_response_ms, double *out_dom_interactive_ms, double *out_dcl_ms, double *out_load_ms, size_t *out_resource_count, size_t *out_resource_dropped);
void if_host_perf_timing_stats(int *out_redirect_count, double *out_dns_ms, double *out_connect_ms, double *out_request_start_ms, double *out_response_start_ms, size_t *out_transfer_size, size_t *out_encoded_body_size);
typedef struct {
    uint32_t struct_size;
    uint32_t version;
    int redirect_count;
    int reserved0;
    double dns_start_ms;
    double dns_end_ms;
    double connect_start_ms;
    double connect_end_ms;
    double secure_connection_start_ms;
    double request_start_ms;
    double response_start_ms;
    double response_end_ms;
    size_t transfer_size;
    size_t encoded_body_size;
} IllcaHttpTiming;
int if_http_last_timing(IllcaHttpTiming *out);
void if_host_perf_timing_source_stats(uint64_t *out_calls, uint64_t *out_missing, uint64_t *out_error, uint64_t *out_bad_version, uint64_t *out_empty, uint64_t *out_ok);
int if_host_set_device_info(int hardware_concurrency, float device_memory_gb, int max_touch_points);
int if_host_device_info(int *out_hardware_concurrency, float *out_device_memory_gb, int *out_max_touch_points);
size_t if_font_diag_snapshot(uint8_t *buf, size_t cap);
void if_font_diag_clear(void);
int if_host_pdf_set_field(const uint8_t *pdf, size_t len, const char *field_name, const char *value, uint8_t *out, size_t out_cap, size_t *out_len);
int if_host_pdf_add_text_annotation(const uint8_t *pdf, size_t len, int page, double x1, double y1, double x2, double y2, const char *contents, const char *title, uint8_t *out, size_t out_cap, size_t *out_len);
int if_host_pdf_update_annotation(const uint8_t *pdf, size_t len, int page, int object_num, double x1, double y1, double x2, double y2, const char *contents, const char *title, uint8_t *out, size_t out_cap, size_t *out_len);
int if_host_pdf_delete_annotation(const uint8_t *pdf, size_t len, int page, int object_num, uint8_t *out, size_t out_cap, size_t *out_len);
int if_host_pdf_dirty(void);
size_t if_host_pdf_generation(void);
int if_host_pdf_mark_saved(size_t generation);
size_t if_host_pdf_current_len(void);
int if_host_pdf_current_copy(uint8_t *out, size_t out_cap, size_t *out_len);
void if_host_pdf_clear_current(void);
int if_host_pdf_set_current(const uint8_t *data, size_t len);
int if_host_pdf_current_set_field(const char *field_name, const char *value);
int if_host_pdf_current_add_text_annotation(int page, double x1, double y1, double x2, double y2, const char *contents, const char *title);
int if_host_pdf_current_update_annotation(int page, int object_num, double x1, double y1, double x2, double y2, const char *contents, const char *title);
int if_host_pdf_current_delete_annotation(int page, int object_num);
int if_host_pdf_add_ink_annotation(const uint8_t *pdf, size_t len, int page, const double *points, size_t point_count, const char *contents, const char *title, double red, double green, double blue, double line_width, uint8_t *out, size_t out_cap, size_t *out_len);
int if_host_pdf_current_add_ink_annotation(int page, const double *points, size_t point_count, const char *contents, const char *title, double red, double green, double blue, double line_width);
int if_host_pdf_set_annotation_font(const uint8_t *data, size_t len, int face_index);
int if_host_ftp_upload(const char *url, const uint8_t *data, size_t len, int append, char *err, size_t errcap);
int if_host_ftp_mkdir(const char *url, char *err, size_t errcap);
int if_host_ftp_rmdir(const char *url, char *err, size_t errcap);
int if_host_ftp_delete(const char *url, char *err, size_t errcap);
int if_host_ftp_rename(const char *url, const char *new_path, char *err, size_t errcap);
int if_host_ftp_size(const char *url, int64_t *out_size, char *err, size_t errcap);
int if_host_image_set_icc_intent(int intent);
int if_host_image_get_icc_intent(void);
int if_host_media_stream_set_config(size_t max_header_bytes, uint64_t max_body_bytes, size_t max_chunk_bytes, size_t recv_bytes, size_t pending_limit, size_t head_limit);
int if_host_media_stream_get_config(size_t *out_header, uint64_t *out_body, size_t *out_chunk, size_t *out_recv, size_t *out_pending, size_t *out_head);
int if_host_media_stream_stats(uint64_t *out_bytes, size_t *out_chunks, size_t *out_pending, int *out_status);
int if_host_set_element_scroll_at(float page_x, float page_y, float scroll_x, float scroll_y);
typedef struct {
    uint32_t struct_size;
    uint32_t version;
    int changed;
    float scroll_x;
    float scroll_y;
    double animation_time_s;
    size_t webfont_pending;
    size_t webfont_expired;
    float content_width;
    float content_height;
    size_t reserved[4];
} IllcaHostTickResult;
int if_host_tick_xy_ex(double dt_s, float scroll_x, float scroll_y, IllcaHostTickResult *out);
int if_host_queue_report(const char *type, const char *url, const char *body_json);
size_t if_host_report_pending(void);
typedef void (*IllcaHostReportCallback)(void *ctx, const char *type, const char *url, const char *body_json);
void if_host_set_report_callback(IllcaHostReportCallback callback, void *ctx);
size_t if_host_report_from_js_count(void);
int if_host_queue_report_tab(uint32_t tab_id, const char *type, const char *url, const char *body_json);
void if_host_callback_stats(int *out_ui_registered, uint64_t *out_ui_calls, int *out_report_registered, uint64_t *out_report_calls);
int if_host_set_profile_dir(const char *dir);
size_t if_host_profile_dir(uint8_t *buf, size_t cap);
bool if_css_animation_order(const IllcaNode *node, char *buf, size_t buf_len);
bool if_css_transition_order(const IllcaNode *node, char *buf, size_t buf_len);
size_t if_host_transition_active_count(void);
#ifndef IF_ANIM_VIEW_GEOM_DEFINED
#define IF_ANIM_VIEW_GEOM_DEFINED
typedef struct {
    float scroll_offset; float scrollport_size;
    float subject_start; float subject_size;
    float inset_start; float inset_end;
} IllcaAnimViewGeom;
#endif
#ifndef IF_ANIM_RANGE_EX_DEFINED
#define IF_ANIM_RANGE_EX_DEFINED
typedef struct {
    int start_name; int start_kind; float start_pct[3]; float start_px[3];
    int end_name; int end_kind; float end_pct[3]; float end_px[3];
} IllcaAnimRangeEx;
#endif
void if_anim_set_viewport(float viewport_w, float viewport_h);
void if_anim_set_font_sizes(float font_size, float root_font_size);
int if_anim_parse_animation_range_ex2(const char *start_text, const char *end_text, IllcaAnimRangeEx *out);
int if_anim_view_progress_ex2(const IllcaAnimViewGeom *geom, const IllcaAnimRangeEx *range, float *out_progress, int *out_phase);
int if_anim_scroll_progress_ex2(float scroll_offset, float scrollport_size, float content_size, const IllcaAnimRangeEx *range, float *out_progress, int *out_phase);
bool if_css_anim_basis(const IllcaNode *node, float *out_font, float *out_root_font, float *out_vw, float *out_vh);
void if_anim_set_basis(float font_size, float root_font_size, float viewport_w, float viewport_h);
void if_anim_get_basis(float *out_font, float *out_root_font, float *out_vw, float *out_vh);

int if_framebuffer_write_ppm(const IllcaFramebuffer *fb, const char *path);
float if_text_width(const char *text, float font_size);
float if_text_width_css(const char *families_css, int weight, int style, float stretch_percent, const char *text, float font_size, float letter_spacing, float word_spacing, int flags);
float if_gradient_pack_mixed(float pct, float px);
bool if_gradient_mixed_parts(float code, float *out_pct, float *out_px);
bool if_gradient_stop_is_hint(int pos_kind);
bool if_gradient_scale_stop_pos(float pos, int pos_kind, float scale, float *out_pos, int *out_kind);
float if_gradient_stop_pos_fraction(float pos, int pos_kind, float line_len);
int if_gradient_scale_branch(int branch, float scale);
float if_gradient_scale_size_branch(float stored, float scale);
int if_gradient_scale_center_code(int code, bool coarse, float scale);
int if_text_mask_css(const char *families_css, int weight, int style, float stretch_percent, const char *text, float font_size, uint8_t **out_mask, int *out_width, int *out_height, int *out_left, int *out_top);
int if_text_mask_css_ex(const char *families_css, int weight, int style, float stretch_percent, const char *text, float font_size, float letter_spacing, float word_spacing, int flags, uint8_t **out_mask, int *out_width, int *out_height, int *out_left, int *out_top);
void if_render_text_cache_stats(uint64_t *out_measure_hits, uint64_t *out_measure_misses, uint64_t *out_shaped_hits, uint64_t *out_shaped_misses);

/* ---------- JavaScript ---------- */
typedef struct IllcaJsRuntime IllcaJsRuntime;
typedef enum { IF_JS_UNDEFINED, IF_JS_NULL, IF_JS_BOOL, IF_JS_NUMBER, IF_JS_STRING, IF_JS_OBJECT, IF_JS_FUNCTION } IllcaJsType;
typedef struct IllcaJsValue IllcaJsValue;
struct IllcaJsValue {
    IllcaJsType type;
    bool boolean;
    double number;
    const char *string;
    void *object;
};
typedef void (*IllcaJsConsoleFn)(const char *line, void *ud);
IllcaJsRuntime *if_js_new(void);
void if_js_destroy(IllcaJsRuntime *rt);
void if_js_set_document(IllcaJsRuntime *rt, IllcaDocument *doc);
void if_js_set_console(IllcaJsRuntime *rt, IllcaJsConsoleFn fn, void *ud);
const char *if_js_console_output(IllcaJsRuntime *rt);
int if_js_eval(IllcaJsRuntime *rt, const char *source, IllcaJsValue *out, char *err, size_t errcap);
int if_js_value_to_string(IllcaJsRuntime *rt, const IllcaJsValue *v, IllcaBuf *out);
int if_js_value_bytes(IllcaJsRuntime *rt, const IllcaJsValue *v, const uint8_t **out_ptr, size_t *out_len);
bool if_js_dispatch_click(IllcaJsRuntime *rt, IllcaNode *node);
bool if_js_dispatch_event(IllcaJsRuntime *rt, IllcaNode *node, const char *event_type);
size_t if_js_arena_bytes(IllcaJsRuntime *rt);
int if_js_next_timer_delay_ms(IllcaJsRuntime *rt);
void if_js_pump_timers(IllcaJsRuntime *rt);
typedef struct {
    uint32_t struct_size;
    uint32_t version;
    int profile;
    int vm_mode;
    int jit_enabled;
    uint64_t tier_threshold;
    size_t jit_code_budget;
    size_t jit_stack_budget;
    int max_depth;
    size_t gc_threshold;
    size_t gc_growth_cap;
    size_t reserved[4]; /* [0]: max_props, 0 = keep current. [1]: max_steps. [2]: wasm JIT code budget bytes, separate from jit_code_budget. [3]: wasm JIT gate, 0 = unspecified, 1 = disabled, 2 = enabled; an additional gate that never forces wasm JIT on while jit_enabled is 0. */
} IllcaJsConfig;
int if_js_config_default(IllcaJsConfig *out, int profile);
int if_js_set_config(IllcaJsRuntime *rt, const IllcaJsConfig *config);
int if_js_get_config(IllcaJsRuntime *rt, IllcaJsConfig *out);
int if_js_apply_profile(IllcaJsRuntime *rt, int profile);
typedef struct {
    size_t arena_bytes;
    size_t gc_live_objects;
    uint64_t gc_collections;
    uint64_t gc_reclaimed;
    size_t gc_threshold;
    size_t interned_strings;
    size_t jit_code_bytes;
    size_t jit_code_budget;
    uint64_t jit_compiled;
    uint64_t jit_calls;
    uint64_t jit_deopts;
    uint64_t jit_failed;
    uint64_t vm_compiled;
    uint64_t vm_calls;
    size_t obj_size;
    size_t val_size;
    size_t prop_size;
    size_t entry_size;
    size_t env_size;
    size_t max_props;
    uint64_t prop_limit_hits;
    int32_t prop_diag_kind;
    size_t prop_diag_nprops;
} IllcaJsMemoryStats;
int if_js_memory_stats(IllcaJsRuntime *rt, IllcaJsMemoryStats *out);
typedef struct IllcaJsHostObject IllcaJsHostObject;
typedef int (*IllcaJsNativeFn)(IllcaJsRuntime *rt, IllcaJsValue *this_val, IllcaJsValue *args, size_t argc, IllcaJsValue *out, void *ud);
IllcaJsValue if_js_make_undefined(void);
IllcaJsValue if_js_make_null(void);
IllcaJsValue if_js_make_bool(bool b);
IllcaJsValue if_js_make_number(double n);
IllcaJsValue if_js_make_string(IllcaJsRuntime *rt, const char *s);
IllcaJsValue if_js_make_object(IllcaJsRuntime *rt);
IllcaJsValue if_js_make_native(IllcaJsRuntime *rt, const char *name, IllcaJsNativeFn fn, void *ud);
int if_js_object_set(IllcaJsRuntime *rt, IllcaJsValue *obj, const char *key, IllcaJsValue value);
int if_js_object_get(IllcaJsRuntime *rt, const IllcaJsValue *obj, const char *key, IllcaJsValue *out);
int if_js_define_global(IllcaJsRuntime *rt, const char *name, IllcaJsValue value);
int if_js_call(IllcaJsRuntime *rt, IllcaJsValue *fn, IllcaJsValue *this_val, IllcaJsValue *args, size_t argc, IllcaJsValue *out, char *err, size_t errcap);

/* ---------- numeric bytecode + JIT ---------- */
typedef enum {
    IF_BC_CONST, IF_BC_LOAD_ARG, IF_BC_LOAD_LOCAL, IF_BC_STORE_LOCAL,
    IF_BC_ADD, IF_BC_SUB, IF_BC_MUL, IF_BC_DIV, IF_BC_MOD, IF_BC_NEG,
    IF_BC_LT, IF_BC_LE, IF_BC_GT, IF_BC_GE, IF_BC_EQ, IF_BC_NE,
    IF_BC_JMP, IF_BC_JZ, IF_BC_CALL_SELF, IF_BC_RET, IF_BC_POP, IF_BC_DUP
} IllcaBcOp;
typedef struct { IllcaBcOp op; int arg; double imm; } IllcaBcInstr;
typedef struct {
    const IllcaBcInstr *instrs;
    size_t len;
    int nargs;
    int nlocals;
    int max_stack;
} IllcaBcProgram;
int if_bc_interp(const IllcaBcProgram *prog, const double *args, size_t nargs, double *out);
int if_jit_emit_x86_64(const IllcaBcProgram *prog, IllcaBuf *out_code);
int if_jit_emit_arm64(const IllcaBcProgram *prog, IllcaBuf *out_code);
typedef struct IllcaJitCode IllcaJitCode;
typedef double (*IllcaJitFn)(const double *args);
int if_jit_compile(const IllcaBcProgram *prog, IllcaJitCode **out, char *err, size_t errcap);
IllcaJitFn if_jit_fn(const IllcaJitCode *code);
void if_jit_destroy(IllcaJitCode *code);
int if_jit_compile_with_depth_limit(const IllcaBcProgram *prog, IllcaJitCode **out, char *err, size_t errcap, uint32_t depth_limit);
size_t if_jit_code_bytes(const IllcaJitCode *code);
int if_jit_set_code_cache_budget(size_t bytes);
size_t if_jit_get_code_cache_budget(void);
int if_jit_set_code_cache_pool_size(size_t bytes);
typedef struct {
    size_t budget;
    size_t pool_size;
    size_t pool_bytes;
    size_t dedicated_bytes;
    size_t allocated_bytes;
    size_t live_code_bytes;
    uint64_t live_blocks;
    uint64_t pools;
    uint64_t compiles;
    uint64_t budget_denials;
} IllcaJitCacheStats;
int if_jit_code_cache_stats(IllcaJitCacheStats *out);
size_t if_jit_code_cache_trim(void);
void if_jit_exec_enter(void);
void if_jit_exec_leave(void);
uint64_t if_jit_overflow_count(void);
typedef struct {
    bool exec_memory_ok;
    bool wrote_and_executed;
    int result;
    const char *arch;
    const char *method;
    char detail[256];
} IllcaJitProbe;
int if_jit_probe(IllcaJitProbe *out);
const char *if_host_arch(void);
const char *if_host_os(void);

/* ---------- HTTP ---------- */
typedef struct { char *name; char *value; } IllcaHttpHeader;
typedef struct {
    int status;
    IllcaHttpHeader *headers;
    size_t header_len;
    IllcaBuf body;
    char *final_url;
    IllcaArena *arena;
} IllcaHttpResponse;
void if_http_response_free(IllcaHttpResponse *r);
const char *if_http_header(const IllcaHttpResponse *r, const char *name);
int if_http_parse_response(IllcaHttpResponse *r, const char *data, size_t len, char *err, size_t errcap);
int if_http_get(const char *url, int max_redirects, IllcaHttpResponse *out, char *err, size_t errcap);
int if_http_set_ca_file(const char *path);
const char *if_http_ca_file(void);

/* ---------- extensions ---------- */
typedef enum { IF_EXT_UNKNOWN, IF_EXT_CHROME, IF_EXT_FIREFOX, IF_EXT_OPERA, IF_EXT_SAFARI } IllcaExtFormat;
typedef struct {
    char **matches;
    size_t match_len;
    char **js;
    size_t js_len;
    char **css;
    size_t css_len;
    char *run_at;
    bool all_frames;
} IllcaExtContentScript;
typedef struct {
    IllcaArena *arena;
    IllcaExtFormat format;
    char *name;
    char *version;
    int manifest_version;
    char *description;
    char **permissions;
    size_t permission_len;
    char **host_permissions;
    size_t host_permission_len;
    char *background_kind;
    char *background_service_worker;
    char *background_page;
    char **background_scripts;
    size_t background_script_len;
    IllcaExtContentScript *content_scripts;
    size_t content_script_len;
    char *action_popup;
    char *action_title;
    char *options_page;
    char *sidebar_panel;
    char *devtools_page;
    char *default_locale;
    bool has_declarative_net_request;
    char *raw_json;
} IllcaExtManifest;
int if_ext_parse_manifest(const char *json_text, size_t len, IllcaExtFormat hint, IllcaExtManifest **out, char *err, size_t errcap);
void if_ext_manifest_destroy(IllcaExtManifest *m);
const char *if_ext_format_name(IllcaExtFormat f);
bool if_ext_match_pattern(const char *pattern, const char *url);
bool if_ext_has_permission(const IllcaExtManifest *m, const char *permission);
int if_ext_manifest_dump(const IllcaExtManifest *m, IllcaBuf *out);

typedef struct IllcaExtStorage IllcaExtStorage;
IllcaExtStorage *if_ext_storage_open(const char *path);
void if_ext_storage_close(IllcaExtStorage *s);
int if_ext_storage_set(IllcaExtStorage *s, const char *key, const char *json_value);
int if_ext_storage_get(IllcaExtStorage *s, const char *key, char **out_json);
int if_ext_storage_remove(IllcaExtStorage *s, const char *key);

typedef struct {
    const char *url;
    const char *title;
    int id;
    bool active;
} IllcaExtTab;
typedef int (*IllcaExtTabsFn)(void *ud, IllcaExtTab *tabs, size_t cap, size_t *out_len);
typedef int (*IllcaExtMessageFn)(void *ud, const char *message_json, char **out_response_json);
typedef struct {
    IllcaDocument *document;
    IllcaExtStorage *storage;
    IllcaExtTabsFn tabs_fn;
    void *tabs_ud;
    IllcaExtMessageFn message_fn;
    void *message_ud;
    IllcaBuf console;
} IllcaExtHost;
int if_ext_run_content_script(IllcaExtHost *host, const IllcaExtManifest *manifest, const char *source, char *err, size_t errcap);
int if_ext_run_background(IllcaExtHost *host, const IllcaExtManifest *manifest, const char *source, char *err, size_t errcap);

typedef enum { IF_DNR_ALLOW, IF_DNR_BLOCK, IF_DNR_REDIRECT } IllcaDnrAction;
typedef struct {
    IllcaDnrAction action;
    int rule_id;
    char redirect_url[1024];
} IllcaDnrDecision;
int if_ext_dnr_evaluate(const char *rules_json, size_t len, const char *url, const char *resource_type, IllcaDnrDecision *out);
typedef struct IllcaWebRequestRegistry IllcaWebRequestRegistry;
typedef int (*IllcaWebRequestFn)(void *ud, const char *url, char *redirect_out, size_t redirect_cap);
IllcaWebRequestRegistry *if_webrequest_new(void);
void if_webrequest_destroy(IllcaWebRequestRegistry *r);
int if_webrequest_add_listener(IllcaWebRequestRegistry *r, const char *url_pattern, IllcaWebRequestFn fn, void *ud);
int if_webrequest_dispatch(IllcaWebRequestRegistry *r, const char *url, IllcaDnrDecision *out);

/* ---------- security / CSP ---------- */
typedef struct IllcaCsp IllcaCsp;
int if_csp_parse(IllcaArena *arena, const char *header, IllcaCsp **out);
bool if_csp_allows(const IllcaCsp *csp, const char *directive, const char *url, const char *page_url);
int if_csp_dump(const IllcaCsp *csp, IllcaBuf *out);


#define IF_NODE_TYPE_ELEMENT 1
#define IF_NODE_TYPE_TEXT 3
#define IF_NODE_TYPE_COMMENT 8
#define IF_NODE_TYPE_DOCUMENT 9
#define IF_NODE_TYPE_DOCTYPE 10
#define IF_NODE_TYPE_FRAGMENT 11
#define IF_NS_HTML 1
#define IF_NS_SVG 2
#define IF_NS_MATHML 3
int if_dom_namespace(const IllcaNode *node);
int if_document_quirks_mode(const IllcaDocument *doc);
IllcaNode *if_dom_create_element_ns(IllcaDocument *doc, int ns, const char *tag);
IllcaNode *if_dom_create_document_fragment(IllcaDocument *doc);
IllcaNode *if_dom_create_comment(IllcaDocument *doc, const char *text);
void if_dom_insert_before(IllcaNode *parent, IllcaNode *child, IllcaNode *ref);
void if_dom_replace_child(IllcaNode *parent, IllcaNode *new_child, IllcaNode *old_child);
void if_dom_remove(IllcaNode *node);
void if_dom_prepend(IllcaNode *parent, IllcaNode *child);
int if_dom_remove_attr(IllcaDocument *doc, IllcaNode *node, const char *name);
bool if_dom_has_attr(const IllcaNode *node, const char *name);
IllcaNode *if_dom_template_content(IllcaNode *node);
IllcaNode *if_dom_attach_shadow(IllcaDocument *doc, IllcaNode *host, int mode);
IllcaNode *if_dom_shadow_root(const IllcaNode *host);
IllcaNode *if_dom_shadow_host(const IllcaNode *root);
bool if_dom_is_shadow_root(const IllcaNode *node);
IllcaNode *if_dom_assigned_slot(IllcaNode *node);
int if_dom_assigned_nodes(IllcaNode *slot, bool flatten, IllcaNodeList *out);
IllcaNode *if_dom_composed_parent(const IllcaNode *node);
IllcaDocument *if_dom_iframe_content_document(const IllcaNode *node);
int if_dom_iframe_set_document(IllcaDocument *doc, IllcaNode *node, IllcaDocument *content, bool take_ownership);
bool if_dom_iframe_sandbox_allows(const IllcaNode *node, const char *token);
IllcaNode *if_dom_clone_node(IllcaDocument *doc, IllcaNode *node, bool deep);
IllcaNode *if_dom_import_node(IllcaDocument *doc, IllcaNode *node, bool deep);
bool if_dom_matches(IllcaNode *node, const char *selector);
bool if_dom_matches_ext(IllcaNode *node, const char *selector, char *pseudo_out, size_t pseudo_cap);
int if_selector_specificity(const char *selector, int *out_a, int *out_b, int *out_c);
int if_dom_control_set_value(IllcaDocument *doc, IllcaNode *node, const char *value);
const char *if_dom_control_value(IllcaNode *node);
int if_dom_control_set_checked(IllcaDocument *doc, IllcaNode *node, bool checked);
bool if_dom_control_checked(IllcaNode *node);
int if_dom_control_set_selected(IllcaDocument *doc, IllcaNode *node, bool selected);
IllcaNode *if_dom_form_owner(IllcaNode *node);
bool if_dom_validity(IllcaNode *node, uint32_t *out_flags);
bool if_form_validate(IllcaNode *form, IllcaNode **out_first_invalid);
int if_form_encode(IllcaNode *form, IllcaNode *submitter, const char *enctype, const char *boundary, IllcaBuf *out, char *out_content_type, size_t content_type_cap);
int if_form_submit_target(IllcaNode *form, IllcaNode *submitter, const char *base_url, IllcaBuf *out_url, char *out_method, size_t method_cap, IllcaBuf *out_body, char *out_content_type, size_t content_type_cap);
int if_form_reset(IllcaDocument *doc, IllcaNode *form);
int if_dom_outer_html(IllcaNode *node, IllcaBuf *out);
int if_dom_inner_html(IllcaNode *node, IllcaBuf *out);
int if_dom_set_inner_html(IllcaDocument *doc, IllcaNode *node, const char *html, size_t len);
int if_dom_set_outer_html(IllcaDocument *doc, IllcaNode *node, const char *html, size_t len);
int if_dom_insert_adjacent_html(IllcaDocument *doc, IllcaNode *node, const char *position, const char *html, size_t len);

#ifdef __cplusplus
}
#endif
#endif
