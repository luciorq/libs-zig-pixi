/* zig-libheif smoke test: for HEVC (x265 encodes, libde265 decodes) and AV1
   (aom both ways), the built-in codecs are present, a 64x64 YCbCr 4:2:0
   image encodes into a HEIF in memory, reads back and decodes to 64x64;
   prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <libheif/heif.h>

struct buf { unsigned char *p; size_t n; };

static struct heif_error write_mem(struct heif_context *ctx, const void *data, size_t size, void *ud) {
    (void)ctx;
    struct buf *b = ud;
    struct heif_error ok = {heif_error_Ok, heif_suberror_Unspecified, "ok"};
    unsigned char *q = realloc(b->p, b->n + size);
    if (!q) { ok.code = heif_error_Memory_allocation_error; ok.message = "realloc"; return ok; }
    memcpy(q + b->n, data, size);
    b->p = q;
    b->n += size;
    return ok;
}

static int roundtrip(enum heif_compression_format fmt, const char *name) {
    if (!heif_have_encoder_for_format(fmt) || !heif_have_decoder_for_format(fmt)) {
        printf("FAIL: %s: no built-in encoder or decoder\n", name);
        return 1;
    }
    struct heif_image *img;
    struct heif_error e = heif_image_create(64, 64, heif_colorspace_YCbCr, heif_chroma_420, &img);
    if (e.code) { printf("FAIL: %s: heif_image_create: %s\n", name, e.message); return 1; }
    const enum heif_channel ch[3] = {heif_channel_Y, heif_channel_Cb, heif_channel_Cr};
    for (int c = 0; c < 3; c++) {
        int w = c ? 32 : 64;
        e = heif_image_add_plane(img, ch[c], w, w, 8);
        if (e.code) { printf("FAIL: %s: heif_image_add_plane: %s\n", name, e.message); return 1; }
        size_t stride;
        uint8_t *p = heif_image_get_plane2(img, ch[c], &stride);
        for (int y = 0; y < w; y++)
            for (int x = 0; x < w; x++) p[y * stride + x] = c ? 128 : (uint8_t)(x * 3 + y * 2);
    }
    struct heif_context *ctx = heif_context_alloc();
    struct heif_encoder *enc;
    e = heif_context_get_encoder_for_format(ctx, fmt, &enc);
    if (e.code) { printf("FAIL: %s: get encoder: %s\n", name, e.message); return 1; }
    heif_encoder_set_lossy_quality(enc, 60);
    struct heif_image_handle *h;
    e = heif_context_encode_image(ctx, img, enc, NULL, &h);
    if (e.code) { printf("FAIL: %s: encode: %s\n", name, e.message); return 1; }
    heif_image_handle_release(h);
    heif_encoder_release(enc);
    struct buf b = {NULL, 0};
    struct heif_writer wr = {1, write_mem};
    e = heif_context_write(ctx, &wr, &b);
    if (e.code || b.n == 0) { printf("FAIL: %s: write: %s\n", name, e.message); return 1; }
    heif_context_free(ctx);
    heif_image_release(img);

    ctx = heif_context_alloc();
    e = heif_context_read_from_memory_without_copy(ctx, b.p, b.n, NULL);
    if (e.code) { printf("FAIL: %s: read: %s\n", name, e.message); return 1; }
    e = heif_context_get_primary_image_handle(ctx, &h);
    if (e.code) { printf("FAIL: %s: primary handle: %s\n", name, e.message); return 1; }
    struct heif_image *out;
    e = heif_decode_image(h, &out, heif_colorspace_YCbCr, heif_chroma_420, NULL);
    if (e.code) { printf("FAIL: %s: decode: %s\n", name, e.message); return 1; }
    int w = heif_image_get_width(out, heif_channel_Y), ht = heif_image_get_height(out, heif_channel_Y);
    heif_image_release(out);
    heif_image_handle_release(h);
    heif_context_free(ctx);
    free(b.p);
    if (w != 64 || ht != 64) { printf("FAIL: %s: decoded %dx%d\n", name, w, ht); return 1; }
    printf("%s: 64x64 -> %zu bytes -> 64x64\n", name, b.n);
    return 0;
}

int main(void) {
    struct heif_error e = heif_init(NULL);
    if (e.code) { printf("FAIL: heif_init: %s\n", e.message); return 1; }
    int bad = roundtrip(heif_compression_HEVC, "HEIC (x265, libde265)") |
              roundtrip(heif_compression_AV1, "AVIF (aom)");
    printf("libheif %s\n", heif_get_version());
    heif_deinit();
    if (bad) return 1;
    puts("OK");
    return 0;
}
