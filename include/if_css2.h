#ifndef IF_CSS2_H
#define IF_CSS2_H

#include "illca.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    IF_GRID_TRACK_PX = 0,
    IF_GRID_TRACK_PERCENT = 1,
    IF_GRID_TRACK_FR = 2,
    IF_GRID_TRACK_AUTO = 3,
    IF_GRID_TRACK_MINMAX = 4,
    IF_GRID_TRACK_CALC = 5
} IllcaGridTrackKind;

typedef struct {
    int kind;
    float value;
    int min_kind;
    float min_value;
    int max_kind;
    float max_value;
} IllcaGridTrack;

typedef enum {
    IF_GRID_ALIGN_START = 0,
    IF_GRID_ALIGN_CENTER = 1,
    IF_GRID_ALIGN_END = 2,
    IF_GRID_ALIGN_STRETCH = 3,
    IF_GRID_ALIGN_SPACE_BETWEEN = 4,
    IF_GRID_ALIGN_SPACE_AROUND = 5,
    IF_GRID_ALIGN_SPACE_EVENLY = 6,
    IF_GRID_ALIGN_BASELINE = 7
} IllcaGridAlign;

typedef enum {
    IF_GRID_FLOW_ROW = 0,
    IF_GRID_FLOW_COLUMN = 1,
    IF_GRID_FLOW_ROW_DENSE = 2,
    IF_GRID_FLOW_COLUMN_DENSE = 3
} IllcaGridFlow;

typedef struct {
    int col_start;
    int row_start;
    int col_span;
    int row_span;
    int col_end;
    int row_end;
    float content_w;
    float content_h;
    float width;
    float height;
    int justify_self;
    int align_self;
} IllcaGridItem;

typedef struct {
    float container_w;
    float container_h;
    float gap_x;
    float gap_y;
    int justify_content;
    int align_content;
    int justify_items;
    int align_items;
    int auto_flow;
} IllcaGridParams;

typedef struct {
    float x;
    float y;
    float w;
    float h;
    int col;
    int row;
} IllcaGridRect;

int if_grid_parse_tracks(const char *s, float font_size, IllcaGridTrack *out, size_t cap, size_t *out_len);
int if_grid_parse_tracks_for(const char *s, float font_size, float container, float gap, IllcaGridTrack *out, size_t cap, size_t *out_len);
int if_grid_parse_placement(const char *s, int *out_start, int *out_span, int *out_end);
int if_grid_parse_area(const char *s, int *row_start, int *col_start, int *row_span, int *col_span);
int if_grid_parse_gap(const char *s, float font_size, float basis_x, float basis_y, float *out_row_gap, float *out_col_gap);
int if_grid_parse_align(const char *s, int *out_align);
int if_grid_layout(const IllcaGridTrack *cols, size_t ncols, const IllcaGridTrack *rows, size_t nrows, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_css(const char *cols_css, const char *rows_css, float font_size, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
bool if_grid_is_masonry(const char *s);
int if_grid_masonry_layout(const IllcaGridTrack *tracks, size_t ntracks, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_masonry_layout_css(const char *tracks_css, float font_size, const IllcaGridItem *items, size_t nitems, const IllcaGridParams *params, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);

typedef enum {
    IF_TF_TRANSLATE = 0,
    IF_TF_ROTATE = 1,
    IF_TF_SCALE = 2,
    IF_TF_SKEW = 3,
    IF_TF_ROTATE_X = 4,
    IF_TF_ROTATE_Y = 5,
    IF_TF_PERSPECTIVE = 6,
    IF_TF_MATRIX = 7
} IllcaTransformFnKind;

typedef struct {
    int kind;
    float v[6];
} IllcaTransformFn;

typedef enum {
    IF_TIMING_LINEAR = 0,
    IF_TIMING_EASE = 1,
    IF_TIMING_EASE_IN = 2,
    IF_TIMING_EASE_OUT = 3,
    IF_TIMING_EASE_IN_OUT = 4,
    IF_TIMING_STEP_START = 5,
    IF_TIMING_STEP_END = 6,
    IF_TIMING_CUBIC_BEZIER = 7,
    IF_TIMING_STEPS = 8
} IllcaTimingKind;

typedef enum {
    IF_STEP_JUMP_END = 0,
    IF_STEP_JUMP_START = 1,
    IF_STEP_JUMP_NONE = 2,
    IF_STEP_JUMP_BOTH = 3
} IllcaStepPosition;

typedef struct {
    int kind;
    float x1;
    float y1;
    float x2;
    float y2;
    int steps;
    int step_pos;
} IllcaTiming;

int if_anim_parse_timing(const char *s, IllcaTiming *out);
float if_anim_eval_timing(const IllcaTiming *timing, float progress);
float if_anim_cubic_bezier(float x1, float y1, float x2, float y2, float x);
int if_anim_parse_time(const char *s, float *out_seconds);

typedef enum {
    IF_ANIM_VALUE_NUMBER = 0,
    IF_ANIM_VALUE_LENGTH = 1,
    IF_ANIM_VALUE_COLOR = 2,
    IF_ANIM_VALUE_TRANSFORM = 3,
    IF_ANIM_VALUE_KEYWORD = 4
} IllcaAnimValueType;

typedef struct {
    int type;
    float number;
    uint32_t color;
    int transform_len;
    IllcaTransformFn transform[8];
    char keyword[32];
} IllcaAnimValue;

int if_anim_parse_value(const char *s, float font_size, float percent_basis, IllcaAnimValue *out);
int if_anim_interpolate(const IllcaAnimValue *a, const IllcaAnimValue *b, float t, IllcaAnimValue *out);
uint32_t if_anim_lerp_color(uint32_t a, uint32_t b, float t);

typedef struct {
    char name[32];
    IllcaAnimValue value;
} IllcaKeyframeProp;

typedef struct {
    float offset;
    int prop_count;
    IllcaTiming timing;
    bool has_timing;
    IllcaKeyframeProp props[6];
} IllcaKeyframe;

typedef struct {
    char name[64];
    int frame_count;
    IllcaKeyframe frames[16];
} IllcaKeyframes;

int if_anim_parse_keyframes(const char *css, const char *name, IllcaKeyframes *out);
int if_anim_keyframes_names(const char *css, char (*names)[64], size_t cap, size_t *out_len);
int if_anim_sample(const IllcaKeyframes *kf, const char *prop, float progress, const IllcaTiming *timing, const IllcaAnimValue *base, IllcaAnimValue *out);

typedef enum {
    IF_ANIM_DIR_NORMAL = 0,
    IF_ANIM_DIR_REVERSE = 1,
    IF_ANIM_DIR_ALTERNATE = 2,
    IF_ANIM_DIR_ALTERNATE_REVERSE = 3
} IllcaAnimDirection;

typedef enum {
    IF_ANIM_FILL_NONE = 0,
    IF_ANIM_FILL_FORWARDS = 1,
    IF_ANIM_FILL_BACKWARDS = 2,
    IF_ANIM_FILL_BOTH = 3
} IllcaAnimFill;

typedef struct {
    char name[64];
    float duration_s;
    float delay_s;
    IllcaTiming timing;
    float iteration_count;
    int direction;
    int fill_mode;
    int play_state;
} IllcaAnimation;

typedef struct {
    char property[64];
    float duration_s;
    float delay_s;
    IllcaTiming timing;
} IllcaTransition;

int if_anim_parse_animation(const char *s, IllcaAnimation *out);
int if_anim_parse_animation_list(const char *s, IllcaAnimation *out, size_t cap, size_t *out_len);
int if_anim_parse_transition(const char *s, IllcaTransition *out);
int if_anim_parse_transition_list(const char *s, IllcaTransition *out, size_t cap, size_t *out_len);
int if_anim_progress(const IllcaAnimation *anim, float time_s, float *out_progress, bool *out_active);
int if_anim_value_at(const IllcaKeyframes *kf, const IllcaAnimation *anim, const char *prop, float time_s, const IllcaAnimValue *base, IllcaAnimValue *out);
int if_transition_value(const IllcaTransition *transition, const IllcaAnimValue *from, const IllcaAnimValue *to, float elapsed_s, IllcaAnimValue *out);

typedef struct {
    float m[16];
} IllcaMatrix;

void if_matrix_identity(IllcaMatrix *out);
void if_matrix_multiply(const IllcaMatrix *a, const IllcaMatrix *b, IllcaMatrix *out);
void if_matrix_translate(float x, float y, float z, IllcaMatrix *out);
void if_matrix_scale(float x, float y, float z, IllcaMatrix *out);
void if_matrix_rotate_z(float deg, IllcaMatrix *out);
void if_matrix_rotate_x(float deg, IllcaMatrix *out);
void if_matrix_rotate_y(float deg, IllcaMatrix *out);
void if_matrix_skew(float x_deg, float y_deg, IllcaMatrix *out);
void if_matrix_perspective(float distance, IllcaMatrix *out);
void if_matrix_from_css2d(float a, float b, float c, float d, float e, float f, IllcaMatrix *out);
int if_matrix_inverse(const IllcaMatrix *in, IllcaMatrix *out);
float if_matrix_determinant(const IllcaMatrix *in);
void if_matrix_apply(const IllcaMatrix *m, float x, float y, float z, float *out_x, float *out_y, float *out_z);
int if_transform_parse(const char *s, float font_size, float basis_x, float basis_y, IllcaMatrix *out_matrix, IllcaTransformFn *out_list, size_t list_cap, size_t *out_list_len);
int if_transform_list_matrix(const IllcaTransformFn *list, size_t len, IllcaMatrix *out);
int if_transform_parse_origin(const char *s, float width, float height, float *out_x, float *out_y, float *out_z);
void if_transform_with_origin(const IllcaMatrix *m, float origin_x, float origin_y, float origin_z, IllcaMatrix *out);
void if_transform_rect_bounds(const IllcaMatrix *m, float x, float y, float w, float h, float *out_x, float *out_y, float *out_w, float *out_h);

typedef enum {
    IF_FILTER_BLUR = 0,
    IF_FILTER_BRIGHTNESS = 1,
    IF_FILTER_CONTRAST = 2,
    IF_FILTER_GRAYSCALE = 3,
    IF_FILTER_SEPIA = 4,
    IF_FILTER_HUE_ROTATE = 5,
    IF_FILTER_INVERT = 6,
    IF_FILTER_OPACITY = 7,
    IF_FILTER_SATURATE = 8,
    IF_FILTER_DROP_SHADOW = 9
} IllcaFilterKind;

typedef struct {
    int kind;
    float amount;
    float dx;
    float dy;
    float blur;
    uint32_t color;
} IllcaFilter;

int if_filter_parse(const char *s, float font_size, IllcaFilter *out, size_t cap, size_t *out_len);
uint32_t if_filter_apply_pixel(const IllcaFilter *filters, size_t len, uint32_t rgba);
int if_filter_apply_image(const IllcaFilter *filters, size_t len, uint32_t *pixels, int width, int height);

typedef struct {
    float tl_x;
    float tl_y;
    float tr_x;
    float tr_y;
    float br_x;
    float br_y;
    float bl_x;
    float bl_y;
} IllcaBorderRadius;

int if_border_radius_parse(const char *s, float font_size, float width, float height, IllcaBorderRadius *out);
bool if_border_radius_contains(const IllcaBorderRadius *radius, float width, float height, float x, float y);
float if_border_radius_coverage(const IllcaBorderRadius *radius, float width, float height, float x, float y);
int if_paint_rounded_rect(uint32_t *pixels, int fb_width, int fb_height, float x, float y, float w, float h, const IllcaBorderRadius *radius, uint32_t color);

typedef struct {
    float dx;
    float dy;
    float blur;
    float spread;
    uint32_t color;
    bool inset;
} IllcaBoxShadow;

int if_box_shadow_parse(const char *s, float font_size, IllcaBoxShadow *out, size_t cap, size_t *out_len);
int if_paint_box_shadow(uint32_t *pixels, int fb_width, int fb_height, float x, float y, float w, float h, const IllcaBorderRadius *radius, const IllcaBoxShadow *shadow);

typedef enum {
    IF_GRADIENT_LINEAR = 0,
    IF_GRADIENT_RADIAL = 1,
    IF_GRADIENT_CONIC = 2
} IllcaGradientKind;

typedef struct {
    uint32_t color;
    float pos;
    int pos_kind;
    bool has_pos;
} IllcaColorStop;

typedef struct {
    int kind;
    bool repeating;
    float angle_deg;
    float cx;
    float cy;
    float rx;
    float ry;
    int shape;
    int size_kind;
    int stop_count;
    IllcaColorStop stops[16];
} IllcaGradient;

int if_gradient_parse(const char *s, float font_size, IllcaGradient *out);
uint32_t if_gradient_sample(const IllcaGradient *gradient, float x, float y, float width, float height);
int if_paint_gradient(uint32_t *pixels, int fb_width, int fb_height, float x, float y, float w, float h, const IllcaGradient *gradient);
float if_gradient_pack_mixed(float pct, float px);
bool if_gradient_mixed_parts(float code, float *out_pct, float *out_px);
bool if_gradient_stop_is_hint(int pos_kind);
bool if_gradient_scale_stop_pos(float pos, int pos_kind, float scale, float *out_pos, int *out_kind);
float if_gradient_stop_pos_fraction(float pos, int pos_kind, float line_len);
int if_gradient_scale_branch(int branch, float scale);
bool if_css2_parse_color(const char *s, uint32_t *out_rgba);
uint32_t if_css2_lerp_color(uint32_t a, uint32_t b, float t);


typedef struct { char name[64]; int row; int col; int row_span; int col_span; } IllcaGridArea;
typedef struct { char name[64]; int line; } IllcaGridNamedLine;
int if_grid_parse_template_areas(const char *s, IllcaGridArea *out, size_t cap, size_t *out_len, size_t *out_rows, size_t *out_cols);
int if_grid_area_lookup(const IllcaGridArea *areas, size_t count, const char *name, IllcaGridArea *out);
int if_grid_parse_named_lines(const char *s, float font_size, float container, float gap, IllcaGridTrack *tracks, size_t track_cap, size_t *out_ntracks, IllcaGridNamedLine *lines, size_t line_cap, size_t *out_nlines, bool *out_is_subgrid);
int if_grid_resolve_line_name(const IllcaGridNamedLine *lines, size_t count, const char *name, int occurrence, int *out_line);
int if_grid_subgrid_tracks(const float *parent_sizes, size_t parent_count, float parent_gap, int start_line, int span, float *out_sizes, float *out_offsets, size_t cap, size_t *out_len, float *out_total);
int if_grid_parse_template(const char *s, float font_size, IllcaGridArea *areas, size_t area_cap, size_t *out_nareas, IllcaGridTrack *row_tracks, size_t row_cap, size_t *out_nrows, IllcaGridTrack *col_tracks, size_t col_cap, size_t *out_ncols);
float if_fit_content_width(float min_content, float max_content, float available);
float if_shrink_to_fit_width(float min_content, float preferred, float available);
typedef struct {
    float basis; float grow; float shrink; float min_main; float max_main;
    float cross_size; float min_cross; float max_cross;
    float margin_main_start; float margin_main_end; float margin_cross_start; float margin_cross_end;
    int order; int align_self; float baseline;
} IllcaFlexItem;
typedef struct {
    float container_main; float container_cross; float gap_main; float gap_cross;
    int wrap; bool main_reverse; int justify_content; int align_content; int align_items;
} IllcaFlexParams;
typedef struct { float main_pos; float cross_pos; float main_size; float cross_size; int line; } IllcaFlexRect;
int if_flex_layout(const IllcaFlexItem *items, size_t count, const IllcaFlexParams *params, IllcaFlexRect *out, size_t *out_lines, float *out_main_used, float *out_cross_used);
int if_flex_measure(const IllcaFlexItem *items, size_t count, const IllcaFlexParams *params, float available_main, float *out_main, float *out_cross);
typedef struct {
    int row; int col; int row_span; int col_span;
    float min_w; float max_w; float specified_w; float percent_w; float content_h; float specified_h;
} IllcaTableCell;
typedef struct { float container_w; float border_spacing_x; float border_spacing_y; bool fixed_layout; int ncols; int nrows; } IllcaTableParams;
typedef struct { float x; float y; float w; float h; } IllcaTableRect;
int if_table_layout(const IllcaTableCell *cells, size_t count, const IllcaTableParams *params, IllcaTableRect *out, float *col_widths, size_t col_cap, float *row_heights, size_t row_cap, size_t *out_ncols, size_t *out_nrows, float *out_total_w, float *out_total_h);
int if_filter_interpolate(const char *from_css, const char *to_css, float font_size, float t, IllcaFilter *out, size_t cap, size_t *out_len);
int if_box_shadow_interpolate(const char *from_css, const char *to_css, float font_size, float t, IllcaBoxShadow *out, size_t cap, size_t *out_len);
int if_border_radius_interpolate(const char *from_css, const char *to_css, float font_size, float width, float height, float t, IllcaBorderRadius *out);
int if_background_position_interpolate(const char *from_css, const char *to_css, float font_size, float width, float height, float t, float *out_x, float *out_y);
int if_anim_transform_matrix(const IllcaAnimValue *value, float *out16);
int if_anim_composite_value(const IllcaKeyframes *keyframes_list, const IllcaAnimation *animations, size_t count, const char *prop, float time_s, const IllcaAnimValue *base, IllcaAnimValue *out);
bool if_anim_is_running(const IllcaAnimation *anim, float time_s);

typedef struct { int order; float baseline; float last_baseline; } IllcaGridItemExt;
typedef struct { int order; float baseline; float last_baseline; float baseline_x; float last_baseline_x; } IllcaGridItemExt2;
typedef struct { int order; float baseline; float last_baseline; float baseline_x; float last_baseline_x; float min_content_w; float max_content_w; float min_content_h; float max_content_h; } IllcaGridItemExt3;
typedef struct { int direction; } IllcaGridParamsEx;
int if_grid_item_ext2_to_ext3(const IllcaGridItemExt2 *ext2, float min_content_w, float max_content_w, float min_content_h, float max_content_h, IllcaGridItemExt3 *out);
int if_grid_items_ext3_from_content(const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, IllcaGridItemExt3 *out);
int if_grid_ext3_supplied_count(const IllcaGridItemExt3 *ext3, size_t nitems);
int if_grid_layout_ex3(const IllcaGridTrack *cols, size_t ncols, const IllcaGridTrack *rows, size_t nrows, const IllcaGridItem *items, const IllcaGridItemExt3 *ext3, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_masonry_layout_ex3(const IllcaGridTrack *tracks, size_t ntracks, const IllcaGridItem *items, const IllcaGridItemExt3 *ext3, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_layout_css_ex3(const char *cols_css, const char *rows_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt3 *ext3, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_layout_css_implicit_ex3(const char *cols_css, const char *rows_css, const char *auto_cols_css, const char *auto_rows_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt3 *ext3, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_masonry_layout_css_ex3(const char *tracks_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt3 *ext3, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
typedef struct { int op; float px[3]; float pct[3]; } IllcaGridCalcLength;
typedef struct {
    int kind;
    IllcaGridCalcLength value;
    IllcaGridCalcLength min_value;
    IllcaGridCalcLength max_value;
} IllcaGridTrackEx;
typedef struct { int display; int outer; int inner; uint32_t flags; } IllcaDisplayInfo;
typedef struct { float pos; float value; } IllcaAnimLinearStop;
typedef struct {
    int start_name; float start_pct; float start_offset;
    int end_name; float end_pct; float end_offset;
} IllcaAnimRange;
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
typedef struct {
    int kind; int axis; int scroller;
    float inset_start_pct; float inset_start_px;
    float inset_end_pct; float inset_end_px;
    char name[64];
} IllcaAnimTimeline;
typedef struct {
    IllcaAnimation anim;
    IllcaAnimTimeline timeline;
    IllcaAnimRangeEx range;
} IllcaAnimationEx2;
void if_anim_set_basis(float font_size, float root_font_size, float viewport_w, float viewport_h);
void if_anim_get_basis(float *out_font, float *out_root_font, float *out_vw, float *out_vh);
int if_anim_parse_animation_list_ex2(const char *s, IllcaAnimationEx2 *out, size_t cap, size_t *out_len);
int if_anim_longhands_ex2(const char *name, const char *duration, const char *delay, const char *timing, const char *iteration, const char *direction, const char *fill, const char *play_state, const char *timeline, const char *range, const char *range_start, const char *range_end, IllcaAnimationEx2 *out, size_t cap, size_t *out_len);
int if_anim_scroll_sample_ex2(const IllcaKeyframes *kf, const IllcaAnimationEx2 *anim_ex, const char *prop, float scroll_offset, float scrollport_size, float content_size, float subject_start, float subject_size, const IllcaAnimValue *base, IllcaAnimValue *out, float *out_progress, int *out_phase);
int if_anim_range_offsets_ex2(const IllcaAnimTimeline *timeline, const IllcaAnimRangeEx *range, float scrollport_size, float content_size, float subject_start, float subject_size, float *out_start_offset, float *out_end_offset);
typedef struct { char name[64]; char value[512]; } IllcaAnimVarEntry;
typedef struct {
    float opacity; uint32_t color; uint32_t background_color; bool has_background;
    float width; float height; float top; float left; float right; float bottom;
    float font_size; float border_radius; int z_index; bool visibility_hidden;
    float transform[16]; bool has_transform; uint32_t changed_mask;
} IllcaAnimRenderProps;
typedef struct {
    char name[64]; IllcaAnimTimeline timeline; int scope_depth; int source_id;
} IllcaAnimNamedTimelineEntry;
typedef struct {
    IllcaAnimation anim; IllcaAnimTimeline timeline; IllcaAnimRange range;
} IllcaAnimAnimationEx;
int if_grid_parse_tracks_ex(const char *s, float font_size, float container, float gap, IllcaGridTrackEx *out, size_t cap, size_t *out_len);
int if_grid_tracks_ex_resolve(const IllcaGridTrackEx *in_tracks, size_t count, float container, IllcaGridTrack *out, size_t cap);
int if_grid_parse_calc_length(const char *s, float font_size, IllcaGridCalcLength *out);
int if_grid_calc_length_resolve(const IllcaGridCalcLength *len, float container, float *out_px);
int if_grid_track_calc_resolve(const IllcaGridTrack *track, float container, float *out_px);
int if_grid_parse_gap_calc(const char *s, float font_size, IllcaGridCalcLength *out_row, IllcaGridCalcLength *out_col);
int if_grid_container_baseline(const IllcaGridRect *rects, const IllcaGridItemExt *ext, size_t count, float *out_first_y, float *out_last_y, float *out_first_x, float *out_last_x);
int if_grid_masonry_container_baseline(const IllcaGridRect *rects, const IllcaGridItemExt *ext, size_t count, int axis, float *out_first, float *out_last);
int if_flex_container_baseline(const IllcaFlexRect *rects, const IllcaFlexItem *items, size_t count, float *out_first, float *out_last);

typedef struct { int kind; int multiplier; char ident[32]; } IllcaAnimRegisteredPropertyAlt;
typedef struct {
    char name[64]; char syntax[128]; char initial_value[512];
    bool inherits; bool has_initial; int alt_count;
    IllcaAnimRegisteredPropertyAlt alts[8];
} IllcaAnimRegisteredProperty;
int if_anim_color_in_gamut_css(const char *s, int dest_space, bool *out_in_gamut);
int if_anim_delta_e_ok_css(const char *a_css, const char *b_css, float *out_delta);
int if_anim_gamut_map_components(int src_space, float c0, float c1, float c2, float alpha, int dest_space, float *out);
int if_anim_gamut_map_css(const char *s, int dest_space, float *out);
int if_anim_keyframe_range_offset(const char *selector, const IllcaAnimViewGeom *geom, const IllcaAnimRange *range, float *out_offset);
int if_anim_longhands_ex(const char *name, const char *duration, const char *delay, const char *timing, const char *iteration, const char *direction, const char *fill, const char *play_state, const char *timeline, const char *range, IllcaAnimAnimationEx *out, size_t cap, size_t *out_len);
int if_anim_named_timeline_entry(const IllcaAnimTimeline *def, int scope_depth, int source_id, IllcaAnimNamedTimelineEntry *out);
int if_anim_parse_animation_ex(const char *s, IllcaAnimAnimationEx *out);
int if_anim_parse_animation_list_ex(const char *s, IllcaAnimAnimationEx *out, size_t cap, size_t *out_len);
int if_anim_parse_animation_range_longhands(const char *start_text, const char *end_text, IllcaAnimRange *out);
int if_anim_parse_animation_range_point(const char *s, int *out_name, float *out_pct, float *out_offset);
int if_anim_parse_property_descriptors(const char *name, const char *descriptors, IllcaAnimRegisteredProperty *out);
int if_anim_parse_property_rule(const char *s, IllcaAnimRegisteredProperty *out);
int if_anim_parse_property_rules(const char *css, IllcaAnimRegisteredProperty *out, size_t cap, size_t *out_len);
int if_anim_parse_scroll_timeline(const char *s, IllcaAnimTimeline *out);
int if_anim_parse_timeline_axis(const char *s, int *out_axis);
int if_anim_parse_timeline_names(const char *s, char (*out)[64], size_t cap, size_t *out_len);
int if_anim_parse_view_timeline(const char *s, IllcaAnimTimeline *out);
int if_anim_parse_view_timeline_inset(const char *s, IllcaAnimTimeline *out);
int if_anim_registered_initial(const IllcaAnimRegisteredProperty *prop, uint8_t *out, size_t cap, size_t *out_len);
int if_anim_registered_value_or_initial(const IllcaAnimRegisteredProperty *prop, const char *value, const char *inherited_value, uint8_t *out, size_t cap, size_t *out_len);
int if_anim_resolve_named_timeline(const IllcaAnimNamedTimelineEntry *entries, size_t count, const char *name, IllcaAnimTimeline *out, int *out_source_id);
int if_anim_resolve_vars_registered(const char *s, const IllcaAnimVarEntry *vars, size_t var_count, const IllcaAnimRegisteredProperty *registered, size_t registered_count, uint8_t *out, size_t cap, size_t *out_len);
int if_anim_scroll_range_bounds(float scrollport_size, float content_size, int name, float *out_start, float *out_end);
int if_anim_timeline_progress_named(const IllcaAnimNamedTimelineEntry *entries, size_t count, const IllcaAnimTimeline *timeline, const IllcaAnimRange *range, float scroll_offset, float scrollport_size, float content_size, float subject_start, float subject_size, float *out_progress, int *out_phase);
bool if_anim_validate_registered_value(const IllcaAnimRegisteredProperty *prop, const char *value, float font_size, float percent_basis);

typedef struct {
    float offset;
    int range_name;
    float range_pct;
    float range_offset;
    bool has_range;
    int prop_count;
    IllcaTiming timing;
    bool has_timing;
    IllcaKeyframeProp props[6];
} IllcaKeyframeEx;
typedef struct {
    char name[64];
    int frame_count;
    IllcaKeyframeEx frames[16];
} IllcaKeyframesEx;
int if_grid_item_ext2_from_css(const char *order_css, float baseline, float last_baseline, float baseline_x, float last_baseline_x, IllcaGridItemExt2 *out);
int if_grid_item_ext_to_ext2(const IllcaGridItemExt *ext, IllcaGridItemExt2 *out);
int if_grid_layout_ex2(const IllcaGridTrack *cols, size_t ncols, const IllcaGridTrack *rows, size_t nrows, const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_masonry_layout_ex2(const IllcaGridTrack *tracks, size_t ntracks, const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_layout_tracks_ex(const IllcaGridTrackEx *cols_ex, size_t ncols, const IllcaGridTrackEx *rows_ex, size_t nrows, const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_masonry_layout_tracks_ex(const IllcaGridTrackEx *tracks_ex, size_t ntracks, const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, int axis, IllcaGridRect *out, float *track_sizes, size_t track_cap, size_t *out_ntracks, float *out_cross_total);
int if_grid_layout_css_tracks_ex(const char *cols_css, const char *rows_css, float font_size, const IllcaGridItem *items, const IllcaGridItemExt2 *ext2, size_t nitems, const IllcaGridParams *params, const IllcaGridParamsEx *params_ex, IllcaGridRect *out, float *col_sizes, size_t col_cap, float *row_sizes, size_t row_cap, size_t *out_ncols, size_t *out_nrows);
int if_grid_gap_calc_resolve(const IllcaGridCalcLength *row, const IllcaGridCalcLength *col, float basis_x, float basis_y, float *out_gap_x, float *out_gap_y);
int if_grid_params_gap_calc(IllcaGridParams *params, const char *gap_css, float font_size);
int if_grid_container_baseline_ex2(const IllcaGridRect *rects, const IllcaGridItemExt2 *ext2, size_t count, float *out_first_y, float *out_last_y, float *out_first_x, float *out_last_x);
int if_grid_masonry_container_baseline_ex2(const IllcaGridRect *rects, const IllcaGridItemExt2 *ext2, size_t count, int axis, float *out_first, float *out_last);
int if_anim_registered_interpolate(const IllcaAnimRegisteredProperty *prop, const char *from_css, const char *to_css, float font_size, float percent_basis, float t, int space, int hue_method, IllcaAnimValue *out, int *out_kind, float *out_px, float *out_pct, uint8_t *out_text, size_t text_cap, size_t *out_text_len);
int if_anim_parse_keyframes_ex(const char *css, const char *name, IllcaKeyframesEx *out);
int if_anim_resolve_keyframes_ex_offsets(IllcaKeyframesEx *kf, const IllcaAnimViewGeom *geom, const IllcaAnimRange *range);
int if_anim_resolve_keyframes_ex_offsets_scroll(IllcaKeyframesEx *kf, float scrollport_size, float content_size, const IllcaAnimRange *range);
int if_anim_keyframes_ex_to_keyframes(const IllcaKeyframesEx *kf, IllcaKeyframes *out);
int if_anim_sample_ex(const IllcaKeyframesEx *kf, const char *prop, float progress, const IllcaTiming *timing, const IllcaAnimValue *base, IllcaAnimValue *out);

#ifdef __cplusplus
}
#endif
#endif
