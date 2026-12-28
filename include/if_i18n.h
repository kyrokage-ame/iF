#ifndef IF_I18N_H
#define IF_I18N_H

#include "illca.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    IF_ENC_UNKNOWN = 0,
    IF_ENC_UTF8 = 1,
    IF_ENC_UTF16LE = 2,
    IF_ENC_UTF16BE = 3,
    IF_ENC_UTF32LE = 4,
    IF_ENC_UTF32BE = 5,
    IF_ENC_SHIFT_JIS = 6,
    IF_ENC_EUC_JP = 7,
    IF_ENC_ISO2022JP = 8,
    IF_ENC_WINDOWS1252 = 9,
    IF_ENC_ISO8859_1 = 10,
    IF_ENC_ISO8859_2 = 11,
    IF_ENC_ISO8859_15 = 12,
    IF_ENC_WINDOWS1250 = 13,
    IF_ENC_WINDOWS1251 = 14,
    IF_ENC_ASCII = 15,
    IF_ENC_GBK = 16,
    IF_ENC_GB18030 = 17,
    IF_ENC_BIG5 = 18,
    IF_ENC_EUC_KR = 19,
    IF_ENC_WINDOWS874 = 20,
    IF_ENC_WINDOWS1253 = 21,
    IF_ENC_WINDOWS1254 = 22,
    IF_ENC_WINDOWS1255 = 23,
    IF_ENC_WINDOWS1256 = 24,
    IF_ENC_WINDOWS1257 = 25,
    IF_ENC_WINDOWS1258 = 26,
    IF_ENC_ISO8859_3 = 27,
    IF_ENC_ISO8859_4 = 28,
    IF_ENC_ISO8859_5 = 29,
    IF_ENC_ISO8859_6 = 30,
    IF_ENC_ISO8859_7 = 31,
    IF_ENC_ISO8859_8 = 32,
    IF_ENC_ISO8859_10 = 33,
    IF_ENC_ISO8859_13 = 34,
    IF_ENC_ISO8859_14 = 35,
    IF_ENC_ISO8859_16 = 36,
    IF_ENC_KOI8_R = 37,
    IF_ENC_KOI8_U = 38,
    IF_ENC_MACINTOSH = 39,
    IF_ENC_X_MAC_CYRILLIC = 40,
    IF_ENC_IBM866 = 41,
    IF_ENC_ISO8859_8_I = 42,
    IF_ENC_X_USER_DEFINED = 100,
    IF_ENC_REPLACEMENT = 101
} IllcaEncoding;

int if_enc_from_label(const char *label, IllcaEncoding *out);
const char *if_enc_name(IllcaEncoding enc);
bool if_enc_detect_bom(const unsigned char *data, size_t len, IllcaEncoding *out, size_t *bom_len);
int if_enc_sniff(const unsigned char *data, size_t len, IllcaEncoding *out, size_t *bom_len);
int if_enc_decode_append_utf8(IllcaEncoding enc, const unsigned char *data, size_t len, IllcaBuf *out, size_t *errors);
int if_enc_encode_append_utf8(IllcaEncoding enc, const char *utf8, size_t len, IllcaBuf *out, size_t *errors);
int if_enc_convert(IllcaEncoding from, IllcaEncoding to, const unsigned char *data, size_t len, IllcaBuf *out, size_t *errors);
size_t if_enc_utf8_next(const char *s, size_t len, uint32_t *out_cp);
size_t if_enc_utf8_encode_cp(uint32_t cp, char out[4]);
size_t if_enc_utf8_count_cp(const char *s, size_t len);
bool if_enc_utf8_is_valid(const char *s, size_t len);
uint32_t if_enc_lower_cp(uint32_t cp);
uint32_t if_enc_upper_cp(uint32_t cp);
bool if_enc_is_space_cp(uint32_t cp);

int if_punycode_encode(const char *utf8, size_t len, IllcaBuf *out);
int if_punycode_decode(const char *ascii, size_t len, IllcaBuf *out);
int if_idna_label_to_ascii(const char *utf8, size_t len, IllcaBuf *out);
int if_idna_label_to_unicode(const char *ascii, size_t len, IllcaBuf *out);
int if_idna_to_ascii(const char *host, IllcaBuf *out);
int if_idna_to_unicode(const char *host, IllcaBuf *out);
int if_idna_url_host_to_ascii(const char *url, IllcaBuf *out);
bool if_idna_is_ascii_label(const char *s, size_t len);

typedef enum {
    IF_ROLE_NONE = 0,
    IF_ROLE_GENERIC,
    IF_ROLE_DOCUMENT,
    IF_ROLE_HEADING,
    IF_ROLE_LINK,
    IF_ROLE_BUTTON,
    IF_ROLE_TEXTBOX,
    IF_ROLE_CHECKBOX,
    IF_ROLE_RADIO,
    IF_ROLE_COMBOBOX,
    IF_ROLE_LISTBOX,
    IF_ROLE_OPTION,
    IF_ROLE_LIST,
    IF_ROLE_LISTITEM,
    IF_ROLE_TABLE,
    IF_ROLE_ROW,
    IF_ROLE_CELL,
    IF_ROLE_COLUMNHEADER,
    IF_ROLE_ROWHEADER,
    IF_ROLE_IMG,
    IF_ROLE_NAVIGATION,
    IF_ROLE_MAIN,
    IF_ROLE_BANNER,
    IF_ROLE_CONTENTINFO,
    IF_ROLE_COMPLEMENTARY,
    IF_ROLE_REGION,
    IF_ROLE_FORM,
    IF_ROLE_SEARCH,
    IF_ROLE_ARTICLE,
    IF_ROLE_PARAGRAPH,
    IF_ROLE_SWITCH,
    IF_ROLE_SLIDER,
    IF_ROLE_SPINBUTTON,
    IF_ROLE_PROGRESSBAR,
    IF_ROLE_TAB,
    IF_ROLE_TABLIST,
    IF_ROLE_TABPANEL,
    IF_ROLE_MENU,
    IF_ROLE_MENUITEM,
    IF_ROLE_DIALOG,
    IF_ROLE_ALERT,
    IF_ROLE_STATUS,
    IF_ROLE_TOOLTIP,
    IF_ROLE_TREE,
    IF_ROLE_TREEITEM,
    IF_ROLE_GROUP,
    IF_ROLE_SEPARATOR,
    IF_ROLE_FIGURE,
    IF_ROLE_BLOCKQUOTE,
    IF_ROLE_CODE,
    IF_ROLE_EMPHASIS,
    IF_ROLE_STRONG,
    IF_ROLE_TIME,
    IF_ROLE_TEXT
} IllcaA11yRole;

typedef struct {
    bool hidden;
    bool disabled;
    int checked;
    int selected;
    int expanded;
    int pressed;
    bool readonly;
    bool required;
    bool invalid;
    bool busy;
    int level;
    int pos_in_set;
    int set_size;
    bool has_value;
    double value_now;
    double value_min;
    double value_max;
    int tabindex;
    bool focusable;
} IllcaA11yState;

typedef struct {
    IllcaNode *node;
    IllcaA11yRole role;
    char *name;
    char *description;
    int depth;
    int parent_index;
    IllcaA11yState state;
} IllcaA11yItem;

typedef struct IllcaA11yTree IllcaA11yTree;
typedef struct {
    IllcaNode **items;
    size_t len;
    size_t cap;
} IllcaA11yNodeList;

IllcaNode *if_a11y_node_new(const char *tag, const char *text);
int if_a11y_node_set_attr(IllcaNode *node, const char *name, const char *value);
void if_a11y_node_append(IllcaNode *parent, IllcaNode *child);
void if_a11y_node_free_recursive(IllcaNode *node);
IllcaA11yRole if_a11y_role(const IllcaNode *node);
const char *if_a11y_role_name(IllcaA11yRole role);
int if_a11y_role_from_name(const char *name, IllcaA11yRole *out);
int if_a11y_compute_name(const IllcaNode *node, IllcaBuf *out);
int if_a11y_compute_description(const IllcaNode *node, IllcaBuf *out);
void if_a11y_compute_state(const IllcaNode *node, IllcaA11yState *out);
bool if_a11y_is_hidden(const IllcaNode *node);
bool if_a11y_is_focusable(const IllcaNode *node);
int if_a11y_focus_order(IllcaNode *root, IllcaA11yNodeList *out);
void if_a11y_node_list_free(IllcaA11yNodeList *list);
int if_a11y_build_tree(IllcaNode *root, bool include_generic, IllcaA11yTree **out);
size_t if_a11y_tree_count(const IllcaA11yTree *tree);
const IllcaA11yItem *if_a11y_tree_item(const IllcaA11yTree *tree, size_t index);
void if_a11y_tree_free(IllcaA11yTree *tree);

typedef enum {
    IF_INPUT_NONE = 0,
    IF_INPUT_KEY_DOWN,
    IF_INPUT_KEY_UP,
    IF_INPUT_CHAR,
    IF_INPUT_MOUSE_DOWN,
    IF_INPUT_MOUSE_UP,
    IF_INPUT_MOUSE_MOVE,
    IF_INPUT_WHEEL,
    IF_INPUT_TOUCH_START,
    IF_INPUT_TOUCH_MOVE,
    IF_INPUT_TOUCH_END,
    IF_INPUT_TOUCH_CANCEL,
    IF_INPUT_POINTER_DOWN,
    IF_INPUT_POINTER_UP,
    IF_INPUT_POINTER_MOVE,
    IF_INPUT_POINTER_CANCEL
} IllcaInputType;

typedef enum {
    IF_MOD_SHIFT = 1,
    IF_MOD_CTRL = 2,
    IF_MOD_ALT = 4,
    IF_MOD_META = 8
} IllcaModifier;

typedef enum {
    IF_KEY_UNKNOWN = 0,
    IF_KEY_BACKSPACE = 8,
    IF_KEY_TAB = 9,
    IF_KEY_ENTER = 13,
    IF_KEY_SHIFT = 16,
    IF_KEY_CTRL = 17,
    IF_KEY_ALT = 18,
    IF_KEY_ESCAPE = 27,
    IF_KEY_SPACE = 32,
    IF_KEY_PAGE_UP = 33,
    IF_KEY_PAGE_DOWN = 34,
    IF_KEY_END = 35,
    IF_KEY_HOME = 36,
    IF_KEY_LEFT = 37,
    IF_KEY_UP = 38,
    IF_KEY_RIGHT = 39,
    IF_KEY_DOWN = 40,
    IF_KEY_INSERT = 45,
    IF_KEY_DELETE = 46,
    IF_KEY_META = 91,
    IF_KEY_F1 = 112,
    IF_KEY_F2,
    IF_KEY_F3,
    IF_KEY_F4,
    IF_KEY_F5,
    IF_KEY_F6,
    IF_KEY_F7,
    IF_KEY_F8,
    IF_KEY_F9,
    IF_KEY_F10,
    IF_KEY_F11,
    IF_KEY_F12
} IllcaKey;

typedef struct {
    IllcaInputType type;
    int64_t timestamp_ms;
    float x;
    float y;
    int button;
    int buttons;
    int key_code;
    uint32_t codepoint;
    int modifiers;
    float delta_x;
    float delta_y;
    int delta_mode;
    int pointer_id;
    float pressure;
    bool repeat;
} IllcaInputEvent;

const char *if_input_key_name(int key_code, uint32_t codepoint);
bool if_input_is_printable(uint32_t codepoint);
bool if_input_is_shortcut(const IllcaInputEvent *event, int modifiers, uint32_t codepoint);
void if_input_wheel_pixels(const IllcaInputEvent *event, float line_height, float page_height, float *out_x, float *out_y);
const char *if_input_button_name(int button);

typedef enum {
    IF_IME_IDLE = 0,
    IF_IME_COMPOSING = 1
} IllcaImeState;

typedef enum {
    IF_IME_ACTION_START = 0,
    IF_IME_ACTION_UPDATE = 1,
    IF_IME_ACTION_COMMIT = 2,
    IF_IME_ACTION_CANCEL = 3
} IllcaImeAction;

typedef struct {
    IllcaImeState state;
    size_t len;
    size_t cursor;
    int update_count;
    char text[256];
    char committed[256];
    size_t committed_len;
} IllcaIme;

void if_ime_init(IllcaIme *ime);
int if_ime_start(IllcaIme *ime);
int if_ime_update(IllcaIme *ime, const char *text, size_t cursor);
int if_ime_commit(IllcaIme *ime, const char *final_text, IllcaBuf *out);
int if_ime_cancel(IllcaIme *ime);
int if_ime_handle(IllcaIme *ime, IllcaImeAction action, const char *text, IllcaBuf *committed_out);
bool if_ime_is_composing(const IllcaIme *ime);

typedef struct {
    float x;
    float y;
    float w;
    float h;
    int id;
    int z;
    bool visible;
    bool pointer_events_none;
} IllcaHitBox;

bool if_input_point_in_rect(float x, float y, float rx, float ry, float rw, float rh);
int if_input_hit_test(const IllcaHitBox *boxes, size_t len, float x, float y, int *out_id);

typedef enum {
    IF_GESTURE_NONE = 0,
    IF_GESTURE_TAP,
    IF_GESTURE_DOUBLE_TAP,
    IF_GESTURE_LONG_PRESS,
    IF_GESTURE_PAN,
    IF_GESTURE_SWIPE_LEFT,
    IF_GESTURE_SWIPE_RIGHT,
    IF_GESTURE_SWIPE_UP,
    IF_GESTURE_SWIPE_DOWN,
    IF_GESTURE_PINCH_IN,
    IF_GESTURE_PINCH_OUT
} IllcaGestureType;

typedef enum {
    IF_POINTER_DOWN = 0,
    IF_POINTER_MOVE = 1,
    IF_POINTER_UP = 2,
    IF_POINTER_CANCEL = 3
} IllcaPointerAction;

typedef struct {
    IllcaGestureType type;
    float x;
    float y;
    float dx;
    float dy;
    float velocity;
    float scale;
    int64_t duration_ms;
} IllcaGestureEvent;

typedef struct {
    int active_count;
    int primary_id;
    int second_id;
    float start_x;
    float start_y;
    float last_x;
    float last_y;
    float second_x;
    float second_y;
    int64_t start_time;
    int64_t last_tap_time;
    float last_tap_x;
    float last_tap_y;
    bool long_press_fired;
    bool panning;
    bool pinch_active;
    float pinch_start_dist;
    float pinch_last_scale;
} IllcaGesture;

void if_gesture_init(IllcaGesture *g);
bool if_gesture_feed(IllcaGesture *g, IllcaPointerAction action, int pointer_id, float x, float y, int64_t timestamp_ms, IllcaGestureEvent *out);
bool if_gesture_poll(IllcaGesture *g, int64_t now_ms, IllcaGestureEvent *out);
const char *if_gesture_name(IllcaGestureType type);

/* i18n_extra.zig */
int if_enc_whatwg_from_label(const char *label, int *out_enc, const char **out_name);
const char *if_enc_canonical_name(int enc);
bool if_enc_extra_is_supported(int enc);
int if_enc_extra_decode_append_utf8(int enc, const unsigned char *data, size_t len, IllcaBuf *out, size_t *errors);
int if_enc_extra_encode_append_utf8(int enc, const unsigned char *utf8, size_t len, IllcaBuf *out, size_t *errors);
void *if_enc_stream_new(int enc);
void if_enc_stream_free(void *state);
void if_enc_stream_reset(void *state);
size_t if_enc_stream_total_errors(void *state);
int if_enc_stream_feed(void *state, const unsigned char *data, size_t len, bool final, IllcaBuf *out, size_t *errors);
int if_idna_to_ascii_ex(const char *host, uint32_t flags, IllcaBuf *out, uint32_t *err_mask);
int if_idna_to_unicode_ex(const char *host, uint32_t flags, IllcaBuf *out, uint32_t *err_mask);
bool if_idna_hosts_equal(const char *a, const char *b);
bool if_idna_is_canonical_ascii(const char *host);
uint64_t if_idna_label_script_mask(const unsigned char *utf8, size_t len);
bool if_idna_label_mixed_script(const unsigned char *utf8, size_t len);
int if_idna_confusable_skeleton(const unsigned char *utf8, size_t len, IllcaBuf *out);
bool if_idna_looks_like_ascii(const unsigned char *utf8, size_t len);

#ifdef __cplusplus
}
#endif
#endif
