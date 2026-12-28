#ifndef IF_IMAGE_H
#define IF_IMAGE_H

#include <stddef.h>
#include <stdint.h>
#include <stdbool.h>
#include "illca.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
    IF_IMAGE_UNKNOWN = 0,
    IF_IMAGE_PNG = 1,
    IF_IMAGE_JPEG = 2,
    IF_IMAGE_GIF = 3,
    IF_IMAGE_BMP = 4,
    IF_IMAGE_PPM = 5,
    IF_IMAGE_PGM = 6,
    IF_IMAGE_WEBP = 7,
    IF_IMAGE_PAM = 8
} IllcaImageFormat;

typedef enum {
    IF_RESIZE_BILINEAR = 0,
    IF_RESIZE_AREA = 1
} IllcaResizeMode;

typedef struct {
    uint8_t *pixels;
    int width;
    int height;
    int rect_x;
    int rect_y;
    int rect_width;
    int rect_height;
    int delay_ms;
    int disposal;
} IllcaImageFrame;

typedef struct {
    IllcaImageFormat format;
    int width;
    int height;
    int frame_count;
    int loop_count;
    IllcaImageFrame *frames;
} IllcaImage;

int if_image_probe(const uint8_t *data, size_t len, IllcaImageFormat *out_format, int *out_width, int *out_height, int *out_frame_count);
int if_image_decode(const uint8_t *data, size_t len, IllcaImage *out);
int if_image_decode_scaled(const uint8_t *data, size_t len, int max_width, int max_height, IllcaImage *out);
void if_image_free(IllcaImage *img);
void if_image_buffer_free(void *ptr);

int if_png_encode(const uint8_t *rgba, int width, int height, uint8_t **out_data, size_t *out_len);
int if_image_resize(const uint8_t *rgba, int width, int height, int new_width, int new_height, IllcaResizeMode mode, uint8_t **out_rgba);

int if_deflate_compress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_deflate_decompress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_zlib_compress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_zlib_decompress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_gzip_compress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);
int if_gzip_decompress(const uint8_t *data, size_t len, uint8_t **out_data, size_t *out_len);

uint32_t if_image_crc32(const uint8_t *data, size_t len);
uint32_t if_image_adler32(const uint8_t *data, size_t len);

#ifdef __cplusplus
}
#endif
#endif
