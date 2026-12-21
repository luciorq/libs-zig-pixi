/* zig-libgifski smoke test (slice10 D314): encodes three 32x32 RGBA
   frames through gifski's C API into memory (the write callback, which
   gifski calls from its writer thread) and checks the GIF89a header and
   trailer. Prints the size and OK. */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <gifski.h>

typedef struct { unsigned char *data; size_t len, cap; } buf_t;

static int on_write(size_t n, const uint8_t *bytes, void *user) {
    buf_t *b = user;
    if (n == 0) return GIFSKI_OK;
    if (b->len + n > b->cap) {
        size_t cap = (b->len + n) * 2;
        unsigned char *d = realloc(b->data, cap);
        if (!d) return GIFSKI_OTHER;
        b->data = d;
        b->cap = cap;
    }
    memcpy(b->data + b->len, bytes, n);
    b->len += n;
    return GIFSKI_OK;
}

int main(void) {
    enum { W = 32, H = 32, FRAMES = 3 };
    GifskiSettings s = { .width = 0, .height = 0, .quality = 90, .fast = true, .repeat = 0 };
    gifski *g = gifski_new(&s);
    if (!g) { puts("FAIL: gifski_new"); return 1; }
    buf_t out = { 0 };
    if (gifski_set_write_callback(g, on_write, &out) != GIFSKI_OK) { puts("FAIL: gifski_set_write_callback"); return 1; }
    static unsigned char px[W * H * 4];
    for (uint32_t f = 0; f < FRAMES; f++) {
        for (int i = 0; i < W * H; i++) {
            px[4 * i + 0] = (unsigned char)(i * 7 + f * 80);
            px[4 * i + 1] = (unsigned char)(i * 3);
            px[4 * i + 2] = (unsigned char)(255 - f * 60);
            px[4 * i + 3] = 255;
        }
        GifskiError e = gifski_add_frame_rgba(g, f, W, H, px, f * 0.1);
        if (e != GIFSKI_OK) { printf("FAIL: gifski_add_frame_rgba %u: %d\n", f, (int)e); return 1; }
    }
    /* gifski_add_frame_png_file exists (the png feature, D322; CRAN
       gifski calls it): resolved at link time */
    GifskiError (*png_file)(gifski *, uint32_t, const char *, double) = gifski_add_frame_png_file;
    if (!png_file) { puts("FAIL: gifski_add_frame_png_file"); return 1; }
    GifskiError e = gifski_finish(g);
    if (e != GIFSKI_OK) { printf("FAIL: gifski_finish: %d\n", (int)e); return 1; }
    if (out.len < 14 || memcmp(out.data, "GIF89a", 6) != 0 || out.data[out.len - 1] != 0x3b) {
        printf("FAIL: not a GIF (%zu bytes)\n", out.len);
        return 1;
    }
    printf("gifski: %d frames, %zu bytes\n", FRAMES, out.len);
    free(out.data);
    puts("OK");
    return 0;
}
