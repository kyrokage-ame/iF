#ifndef IF_GRAPHICS_H
#define IF_GRAPHICS_H
#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef enum {
    AM_GFX_OK = 0,
    AM_GFX_ERR_OOM = -1,
    AM_GFX_ERR_INVALID = -2,
    AM_GFX_ERR_PARSE = -3,
    AM_GFX_ERR_UNSUPPORTED = -6
} AmGfxError;
typedef struct AmCanvas AmCanvas;
typedef struct AmGradient AmGradient;
typedef struct AmPattern AmPattern;
typedef enum {
    AM_COMP_SOURCE_OVER = 0,
    AM_COMP_SOURCE_IN,
    AM_COMP_SOURCE_OUT,
    AM_COMP_SOURCE_ATOP,
    AM_COMP_DESTINATION_OVER,
    AM_COMP_DESTINATION_IN,
    AM_COMP_DESTINATION_OUT,
    AM_COMP_DESTINATION_ATOP,
    AM_COMP_LIGHTER,
    AM_COMP_COPY,
    AM_COMP_XOR,
    AM_COMP_MULTIPLY,
    AM_COMP_SCREEN,
    AM_COMP_OVERLAY,
    AM_COMP_DARKEN,
    AM_COMP_LIGHTEN
} AmCompositeOp;
typedef enum { AM_FILL_NONZERO = 0, AM_FILL_EVENODD = 1 } AmFillRule;
typedef enum { AM_JOIN_MITER = 0, AM_JOIN_ROUND = 1, AM_JOIN_BEVEL = 2 } AmLineJoin;
typedef enum { AM_CAP_BUTT = 0, AM_CAP_ROUND = 1, AM_CAP_SQUARE = 2 } AmLineCap;
typedef enum {
    AM_PATTERN_REPEAT = 0,
    AM_PATTERN_NO_REPEAT = 1,
    AM_PATTERN_REPEAT_X = 2,
    AM_PATTERN_REPEAT_Y = 3
} AmPatternRepeat;
typedef enum { AM_TEXT_LEFT = 0, AM_TEXT_CENTER = 1, AM_TEXT_RIGHT = 2 } AmTextAlign;
AmCanvas *if_canvas_new(int width, int height);
void if_canvas_destroy(AmCanvas *cv);
int if_canvas_width(const AmCanvas *cv);
int if_canvas_height(const AmCanvas *cv);
uint32_t *if_canvas_pixels(AmCanvas *cv);
uint32_t if_canvas_pixel(const AmCanvas *cv, int x, int y);
int if_canvas_resize(AmCanvas *cv, int width, int height);
void if_canvas_save(AmCanvas *cv);
void if_canvas_restore(AmCanvas *cv);
void if_canvas_set_global_alpha(AmCanvas *cv, float alpha);
float if_canvas_global_alpha(const AmCanvas *cv);
void if_canvas_set_composite(AmCanvas *cv, AmCompositeOp op);
void if_canvas_set_fill_color(AmCanvas *cv, uint32_t rgba);
void if_canvas_set_stroke_color(AmCanvas *cv, uint32_t rgba);
int if_canvas_set_fill_gradient(AmCanvas *cv, const AmGradient *g);
int if_canvas_set_stroke_gradient(AmCanvas *cv, const AmGradient *g);
int if_canvas_set_fill_pattern(AmCanvas *cv, const AmPattern *p);
int if_canvas_set_stroke_pattern(AmCanvas *cv, const AmPattern *p);
void if_canvas_set_line_width(AmCanvas *cv, float width);
void if_canvas_set_line_join(AmCanvas *cv, AmLineJoin join);
void if_canvas_set_line_cap(AmCanvas *cv, AmLineCap cap);
void if_canvas_set_miter_limit(AmCanvas *cv, float limit);
int if_canvas_set_line_dash(AmCanvas *cv, const float *segments, size_t count, float offset);
void if_canvas_set_font_size(AmCanvas *cv, float size);
void if_canvas_set_text_align(AmCanvas *cv, AmTextAlign align);
void if_canvas_translate(AmCanvas *cv, float x, float y);
void if_canvas_rotate(AmCanvas *cv, float radians);
void if_canvas_scale(AmCanvas *cv, float x, float y);
void if_canvas_transform(AmCanvas *cv, float a, float b, float c, float d, float e, float f);
void if_canvas_set_transform(AmCanvas *cv, float a, float b, float c, float d, float e, float f);
void if_canvas_reset_transform(AmCanvas *cv);
void if_canvas_get_transform(const AmCanvas *cv, float out[6]);
void if_canvas_begin_path(AmCanvas *cv);
void if_canvas_move_to(AmCanvas *cv, float x, float y);
void if_canvas_line_to(AmCanvas *cv, float x, float y);
void if_canvas_quadratic_curve_to(AmCanvas *cv, float cpx, float cpy, float x, float y);
void if_canvas_bezier_curve_to(AmCanvas *cv, float cp1x, float cp1y, float cp2x, float cp2y, float x, float y);
void if_canvas_arc(AmCanvas *cv, float x, float y, float radius, float start, float end, bool anticlockwise);
void if_canvas_arc_to(AmCanvas *cv, float x1, float y1, float x2, float y2, float radius);
void if_canvas_ellipse(AmCanvas *cv, float x, float y, float rx, float ry, float rotation, float start, float end, bool anticlockwise);
void if_canvas_rect(AmCanvas *cv, float x, float y, float w, float h);
void if_canvas_round_rect(AmCanvas *cv, float x, float y, float w, float h, float radius);
void if_canvas_close_path(AmCanvas *cv);
int if_canvas_fill(AmCanvas *cv, AmFillRule rule);
int if_canvas_stroke(AmCanvas *cv);
int if_canvas_clip(AmCanvas *cv, AmFillRule rule);
bool if_canvas_is_point_in_path(AmCanvas *cv, float x, float y, AmFillRule rule);
bool if_canvas_is_point_in_stroke(AmCanvas *cv, float x, float y);
int if_canvas_fill_rect(AmCanvas *cv, float x, float y, float w, float h);
int if_canvas_stroke_rect(AmCanvas *cv, float x, float y, float w, float h);
void if_canvas_clear_rect(AmCanvas *cv, float x, float y, float w, float h);
int if_canvas_fill_text(AmCanvas *cv, const char *text, float x, float y);
int if_canvas_stroke_text(AmCanvas *cv, const char *text, float x, float y);
float if_canvas_measure_text(const AmCanvas *cv, const char *text);
int if_canvas_draw_image(AmCanvas *cv, const uint32_t *pixels, int sw, int sh, float sx, float sy, float sww, float shh, float dx, float dy, float dw, float dh);
int if_canvas_get_image_data(AmCanvas *cv, int x, int y, int w, int h, uint8_t **out);
int if_canvas_put_image_data(AmCanvas *cv, const uint8_t *data, int w, int h, int dx, int dy);
int if_canvas_put_image_data_dirty(AmCanvas *cv, const uint8_t *data, int w, int h, int dx, int dy, int dirty_x, int dirty_y, int dirty_w, int dirty_h);
void if_canvas_free_buffer(void *p);
AmGradient *if_gradient_linear(float x0, float y0, float x1, float y1);
AmGradient *if_gradient_radial(float x0, float y0, float r0, float x1, float y1, float r1);
int if_gradient_add_stop(AmGradient *g, float offset, uint32_t rgba);
void if_gradient_destroy(AmGradient *g);
AmPattern *if_pattern_new(const uint32_t *pixels, int w, int h, AmPatternRepeat repeat);
void if_pattern_destroy(AmPattern *p);
typedef struct AmGl AmGl;
typedef enum {
    AM_GL_POINTS = 0,
    AM_GL_LINES = 1,
    AM_GL_LINE_LOOP = 2,
    AM_GL_LINE_STRIP = 3,
    AM_GL_TRIANGLES = 4,
    AM_GL_TRIANGLE_STRIP = 5,
    AM_GL_TRIANGLE_FAN = 6
} AmGlMode;
typedef enum {
    AM_GL_ARRAY_BUFFER = 0x8892,
    AM_GL_ELEMENT_ARRAY_BUFFER = 0x8893
} AmGlBufferTarget;
typedef enum {
    AM_GL_BYTE = 0x1400,
    AM_GL_UNSIGNED_BYTE = 0x1401,
    AM_GL_SHORT = 0x1402,
    AM_GL_UNSIGNED_SHORT = 0x1403,
    AM_GL_INT = 0x1404,
    AM_GL_UNSIGNED_INT = 0x1405,
    AM_GL_FLOAT = 0x1406
} AmGlType;
typedef enum {
    AM_GL_VERTEX_SHADER = 0x8B31,
    AM_GL_FRAGMENT_SHADER = 0x8B30
} AmGlShaderType;
typedef enum {
    AM_GL_DEPTH_TEST = 0x0B71,
    AM_GL_BLEND = 0x0BE2,
    AM_GL_CULL_FACE = 0x0B44,
    AM_GL_SCISSOR_TEST = 0x0C11
} AmGlCap;
typedef enum {
    AM_GL_NEVER = 0x0200,
    AM_GL_LESS = 0x0201,
    AM_GL_EQUAL = 0x0202,
    AM_GL_LEQUAL = 0x0203,
    AM_GL_GREATER = 0x0204,
    AM_GL_NOTEQUAL = 0x0205,
    AM_GL_GEQUAL = 0x0206,
    AM_GL_ALWAYS = 0x0207
} AmGlFunc;
typedef enum {
    AM_GL_ZERO = 0,
    AM_GL_ONE = 1,
    AM_GL_SRC_COLOR = 0x0300,
    AM_GL_ONE_MINUS_SRC_COLOR = 0x0301,
    AM_GL_SRC_ALPHA = 0x0302,
    AM_GL_ONE_MINUS_SRC_ALPHA = 0x0303,
    AM_GL_DST_ALPHA = 0x0304,
    AM_GL_ONE_MINUS_DST_ALPHA = 0x0305,
    AM_GL_DST_COLOR = 0x0306,
    AM_GL_ONE_MINUS_DST_COLOR = 0x0307,
    AM_GL_SRC_ALPHA_SATURATE = 0x0308
} AmGlBlendFactor;
typedef enum {
    AM_GL_COLOR_BUFFER_BIT = 0x4000,
    AM_GL_DEPTH_BUFFER_BIT = 0x0100
} AmGlClearBit;
typedef enum {
    AM_GL_TEXTURE_2D = 0x0DE1,
    AM_GL_TEXTURE_WRAP_S = 0x2802,
    AM_GL_TEXTURE_WRAP_T = 0x2803,
    AM_GL_TEXTURE_MAG_FILTER = 0x2800,
    AM_GL_TEXTURE_MIN_FILTER = 0x2801,
    AM_GL_NEAREST = 0x2600,
    AM_GL_LINEAR = 0x2601,
    AM_GL_NEAREST_MIPMAP_NEAREST = 0x2700,
    AM_GL_LINEAR_MIPMAP_NEAREST = 0x2701,
    AM_GL_NEAREST_MIPMAP_LINEAR = 0x2702,
    AM_GL_LINEAR_MIPMAP_LINEAR = 0x2703,
    AM_GL_REPEAT = 0x2901,
    AM_GL_CLAMP_TO_EDGE = 0x812F,
    AM_GL_MIRRORED_REPEAT = 0x8370,
    AM_GL_RGBA = 0x1908,
    AM_GL_RGB = 0x1907,
    AM_GL_ALPHA = 0x1906,
    AM_GL_LUMINANCE = 0x1909,
    AM_GL_LUMINANCE_ALPHA = 0x190A
} AmGlTextureConst;
typedef enum {
    AM_GL_FRONT = 0x0404,
    AM_GL_BACK = 0x0405,
    AM_GL_FRONT_AND_BACK = 0x0408,
    AM_GL_CW = 0x0900,
    AM_GL_CCW = 0x0901
} AmGlFace;
typedef enum {
    AM_GL_NO_ERROR = 0,
    AM_GL_INVALID_ENUM = 0x0500,
    AM_GL_INVALID_VALUE = 0x0501,
    AM_GL_INVALID_OPERATION = 0x0502,
    AM_GL_OUT_OF_MEMORY = 0x0505
} AmGlError;
AmGl *if_gl_new(int width, int height);
void if_gl_destroy(AmGl *gl);
int if_gl_width(const AmGl *gl);
int if_gl_height(const AmGl *gl);
const uint32_t *if_gl_pixels(const AmGl *gl);
uint32_t if_gl_read_pixel(const AmGl *gl, int x, int y);
int if_gl_resize(AmGl *gl, int width, int height);
int if_gl_get_error(AmGl *gl);
void if_gl_viewport(AmGl *gl, int x, int y, int w, int h);
void if_gl_scissor(AmGl *gl, int x, int y, int w, int h);
void if_gl_clear_color(AmGl *gl, float r, float g, float b, float a);
void if_gl_clear_depth(AmGl *gl, float depth);
void if_gl_clear(AmGl *gl, unsigned mask);
void if_gl_enable(AmGl *gl, int cap);
void if_gl_disable(AmGl *gl, int cap);
bool if_gl_is_enabled(const AmGl *gl, int cap);
void if_gl_depth_func(AmGl *gl, int func);
void if_gl_depth_mask(AmGl *gl, bool write);
void if_gl_blend_func(AmGl *gl, int src, int dst);
void if_gl_blend_func_separate(AmGl *gl, int src_rgb, int dst_rgb, int src_a, int dst_a);
void if_gl_color_mask(AmGl *gl, bool r, bool g, bool b, bool a);
void if_gl_cull_face(AmGl *gl, int face);
void if_gl_front_face(AmGl *gl, int mode);
void if_gl_line_width(AmGl *gl, float width);
unsigned if_gl_gen_buffer(AmGl *gl);
void if_gl_bind_buffer(AmGl *gl, int target, unsigned buffer);
int if_gl_buffer_data(AmGl *gl, int target, const void *data, size_t size);
int if_gl_buffer_sub_data(AmGl *gl, int target, size_t offset, const void *data, size_t size);
void if_gl_delete_buffer(AmGl *gl, unsigned buffer);
void if_gl_vertex_attrib_pointer(AmGl *gl, unsigned index, int size, int type, bool normalized, int stride, size_t offset);
void if_gl_enable_vertex_attrib_array(AmGl *gl, unsigned index);
void if_gl_disable_vertex_attrib_array(AmGl *gl, unsigned index);
void if_gl_vertex_attrib_4f(AmGl *gl, unsigned index, float x, float y, float z, float w);
unsigned if_gl_create_shader(AmGl *gl, int type);
int if_gl_shader_source(AmGl *gl, unsigned shader, const char *source);
int if_gl_compile_shader(AmGl *gl, unsigned shader);
bool if_gl_get_shader_compile_status(const AmGl *gl, unsigned shader);
const char *if_gl_get_shader_info_log(const AmGl *gl, unsigned shader);
void if_gl_delete_shader(AmGl *gl, unsigned shader);
unsigned if_gl_create_program(AmGl *gl);
void if_gl_attach_shader(AmGl *gl, unsigned program, unsigned shader);
int if_gl_link_program(AmGl *gl, unsigned program);
bool if_gl_get_program_link_status(const AmGl *gl, unsigned program);
const char *if_gl_get_program_info_log(const AmGl *gl, unsigned program);
void if_gl_use_program(AmGl *gl, unsigned program);
void if_gl_delete_program(AmGl *gl, unsigned program);
int if_gl_get_attrib_location(const AmGl *gl, unsigned program, const char *name);
int if_gl_get_uniform_location(const AmGl *gl, unsigned program, const char *name);
void if_gl_uniform_1f(AmGl *gl, int location, float v);
void if_gl_uniform_2f(AmGl *gl, int location, float x, float y);
void if_gl_uniform_3f(AmGl *gl, int location, float x, float y, float z);
void if_gl_uniform_4f(AmGl *gl, int location, float x, float y, float z, float w);
void if_gl_uniform_1i(AmGl *gl, int location, int v);
void if_gl_uniform_2i(AmGl *gl, int location, int x, int y);
void if_gl_uniform_3i(AmGl *gl, int location, int x, int y, int z);
void if_gl_uniform_4i(AmGl *gl, int location, int x, int y, int z, int w);
void if_gl_uniform_1fv(AmGl *gl, int location, const float *v, size_t count);
void if_gl_uniform_4fv(AmGl *gl, int location, const float *v, size_t count);
void if_gl_uniform_matrix_2fv(AmGl *gl, int location, bool transpose, const float *v);
void if_gl_uniform_matrix_3fv(AmGl *gl, int location, bool transpose, const float *v);
void if_gl_uniform_matrix_4fv(AmGl *gl, int location, bool transpose, const float *v);
void if_gl_active_texture(AmGl *gl, unsigned unit);
unsigned if_gl_gen_texture(AmGl *gl);
void if_gl_bind_texture(AmGl *gl, int target, unsigned texture);
int if_gl_tex_image_2d(AmGl *gl, int target, int level, int format, int width, int height, const uint8_t *data);
void if_gl_tex_parameteri(AmGl *gl, int target, int pname, int param);
int if_gl_generate_mipmap(AmGl *gl, int target);
void if_gl_delete_texture(AmGl *gl, unsigned texture);
unsigned if_gl_gen_framebuffer(AmGl *gl);
void if_gl_bind_framebuffer(AmGl *gl, unsigned framebuffer);
int if_gl_framebuffer_texture_2d(AmGl *gl, unsigned texture);
void if_gl_delete_framebuffer(AmGl *gl, unsigned framebuffer);
int if_gl_draw_arrays(AmGl *gl, int mode, int first, int count);
int if_gl_draw_elements(AmGl *gl, int mode, int count, int type, size_t offset);
typedef struct AmCompositor AmCompositor;
typedef struct AmLayer AmLayer;
typedef struct {
    float x;
    float y;
    float w;
    float h;
} AmRect;
typedef struct {
    unsigned layer_id;
    const uint32_t *pixels;
    int width;
    int height;
    float transform[6];
    float opacity;
    AmRect clip;
} AmCompDrawCmd;
typedef int (*AmCompGpuFn)(void *ud, const AmCompDrawCmd *cmds, size_t count, uint32_t *out, int width, int height, AmRect damage);
typedef int (*AmLayerRasterFn)(void *ud, AmLayer *layer, AmRect tile, uint32_t *pixels, int stride);
AmCompositor *if_compositor_new(int width, int height, int tile_size);
void if_compositor_destroy(AmCompositor *comp);
AmLayer *if_compositor_root(AmCompositor *comp);
void if_compositor_set_background(AmCompositor *comp, uint32_t rgba);
void if_compositor_set_gpu_callback(AmCompositor *comp, AmCompGpuFn fn, void *ud, bool enabled);
bool if_compositor_gpu_enabled(const AmCompositor *comp);
size_t if_compositor_damage_count(const AmCompositor *comp);
bool if_compositor_damage_rect(const AmCompositor *comp, size_t index, AmRect *out);
void if_compositor_clear_damage(AmCompositor *comp);
void if_compositor_invalidate_rect(AmCompositor *comp, AmRect rect);
int if_compositor_composite(AmCompositor *comp, uint32_t *out, int width, int height);
int if_compositor_composite_damage(AmCompositor *comp, uint32_t *out, int width, int height);
AmLayer *if_layer_new(AmCompositor *comp, int width, int height);
void if_layer_destroy(AmLayer *layer);
unsigned if_layer_id(const AmLayer *layer);
int if_layer_add_child(AmLayer *parent, AmLayer *child);
int if_layer_remove_from_parent(AmLayer *layer);
size_t if_layer_child_count(const AmLayer *layer);
AmLayer *if_layer_child(AmLayer *layer, size_t index);
void if_layer_set_position(AmLayer *layer, float x, float y);
void if_layer_set_opacity(AmLayer *layer, float opacity);
float if_layer_opacity(const AmLayer *layer);
void if_layer_set_visible(AmLayer *layer, bool visible);
bool if_layer_visible(const AmLayer *layer);
void if_layer_set_transform(AmLayer *layer, float a, float b, float c, float d, float e, float f);
void if_layer_get_transform(const AmLayer *layer, float out[6]);
void if_layer_set_clip_rect(AmLayer *layer, bool enabled, AmRect rect);
int if_layer_resize(AmLayer *layer, int width, int height);
int if_layer_width(const AmLayer *layer);
int if_layer_height(const AmLayer *layer);
uint32_t *if_layer_pixels(AmLayer *layer);
uint32_t if_layer_pixel(const AmLayer *layer, int x, int y);
void if_layer_fill(AmLayer *layer, uint32_t rgba);
void if_layer_fill_rect(AmLayer *layer, int x, int y, int w, int h, uint32_t rgba);
int if_layer_set_pixels(AmLayer *layer, const uint32_t *pixels, int width, int height);
void if_layer_set_raster_callback(AmLayer *layer, AmLayerRasterFn fn, void *ud);
int if_layer_tile_cols(const AmLayer *layer);
int if_layer_tile_rows(const AmLayer *layer);
bool if_layer_tile_dirty(const AmLayer *layer, int col, int row);
bool if_layer_tile_rect(const AmLayer *layer, int col, int row, AmRect *out);
void if_layer_invalidate_rect(AmLayer *layer, AmRect rect);
void if_layer_invalidate_all(AmLayer *layer);
int if_layer_rasterize_tiles(AmLayer *layer);
AmLayer *if_compositor_hit_test(AmCompositor *comp, float x, float y);
typedef struct AmCanvasSurface AmCanvasSurface;
typedef enum {
    AM_CANVAS_SURFACE_NONE = 0,
    AM_CANVAS_SURFACE_2D = 1,
    AM_CANVAS_SURFACE_WEBGL = 2,
    AM_CANVAS_SURFACE_WEBGL2 = 3,
    AM_CANVAS_SURFACE_WEBGPU = 4
} AmCanvasSurfaceMode;
typedef enum {
    AM_CANVAS_SURFACE_ATTR_ALPHA = 1,
    AM_CANVAS_SURFACE_ATTR_DEPTH = 2,
    AM_CANVAS_SURFACE_ATTR_STENCIL = 4,
    AM_CANVAS_SURFACE_ATTR_ANTIALIAS = 8,
    AM_CANVAS_SURFACE_ATTR_PREMULTIPLIED_ALPHA = 16,
    AM_CANVAS_SURFACE_ATTR_PRESERVE_DRAWING_BUFFER = 32,
    AM_CANVAS_SURFACE_ATTR_WILL_READ_FREQUENTLY = 64,
    AM_CANVAS_SURFACE_ATTR_DESYNCHRONIZED = 128,
    AM_CANVAS_SURFACE_ATTR_FAIL_IF_MAJOR_PERFORMANCE_CAVEAT = 256
} AmCanvasSurfaceAttr;
#define AM_CANVAS_SURFACE_ERR_MODE_MISMATCH (-10)
int if_canvas_surface_mode_from_string(const char *name);
bool if_canvas_surface_supported(int mode);
int if_canvas_surface_acquire(uint64_t element_id, int mode, int width, int height, unsigned attrs, AmCanvasSurface **out_surface, void **out_context, bool *out_created);
AmCanvasSurface *if_canvas_surface_find(uint64_t element_id);
void *if_canvas_surface_context(AmCanvasSurface *surface);
int if_canvas_surface_mode(const AmCanvasSurface *surface);
int if_canvas_surface_width(const AmCanvasSurface *surface);
int if_canvas_surface_height(const AmCanvasSurface *surface);
unsigned if_canvas_surface_attrs(const AmCanvasSurface *surface);
uint64_t if_canvas_surface_generation(const AmCanvasSurface *surface);
uint64_t if_canvas_surface_version(AmCanvasSurface *surface);
bool if_canvas_surface_is_lost(const AmCanvasSurface *surface);
int if_canvas_surface_resize(AmCanvasSurface *surface, int width, int height);
void if_canvas_surface_mark_dirty(AmCanvasSurface *surface, int x, int y, int width, int height);
bool if_canvas_surface_damage(AmCanvasSurface *surface, AmRect *out);
int if_canvas_surface_pixels(AmCanvasSurface *surface, const uint32_t **out_pixels, int *out_width, int *out_height, int *out_stride);
int if_canvas_surface_copy_pixels(AmCanvasSurface *surface, uint32_t *out, int width, int height, int stride);
int if_canvas_surface_present_to_layer(AmCanvasSurface *surface, AmLayer *layer);
uint64_t if_canvas_surface_presented_version(const AmCanvasSurface *surface);
int if_canvas_surface_encode(AmCanvasSurface *surface, int format, float quality, uint8_t **out, size_t *out_len);
int if_canvas_surface_to_data_url(AmCanvasSurface *surface, int format, float quality, char **out);
int if_canvas_surface_lose_context(AmCanvasSurface *surface);
int if_canvas_surface_restore_context(AmCanvasSurface *surface);
int if_canvas_surface_release(uint64_t element_id);
void if_canvas_surface_destroy(AmCanvasSurface *surface);
size_t if_canvas_surface_count(void);
int if_canvas_encode_jpeg(const AmCanvas *cv, float quality, uint8_t **out, size_t *out_len);
int if_canvas_to_data_url_jpeg(const AmCanvas *cv, float quality, char **out);
#ifdef __cplusplus
}
#endif
#endif
