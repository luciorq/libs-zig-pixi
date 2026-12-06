/* zig-pixman smoke test, v2 (slice7): pixman.c with the four-thread
 * composites also on linux and macOS (pthreads). Composites through
 * pixman's public API, every
 * pixel compared with a value computed here with pixman's own 8-bit
 * arithmetic (x*a/255 rounded as (t + (t >> 8)) >> 8, t = x*a + 0x80):
 *   SRC fill and SRC conversion a8r8g8b8 -> r5g6b5;
 *   OVER a8r8g8b8 onto a8r8g8b8 and onto r5g6b5;
 *   OVER a solid colour through an a8 mask; ADD a8 + a8 (saturating);
 *   a linear gradient (black to white);
 *   a 2x scaled composite with the NEAREST filter (exact) and a 4x one
 *   with the BILINEAR filter (tolerance);
 *   a region union/intersection;
 *   OVER composites from four threads at once (pixman's thread-local
 *   fast-path cache).
 * Widths are odd (67) so the SIMD loops (SSE2/SSSE3 on x86_64, A64 NEON on
 * aarch64) run their head and tail code too. Blends allow 1 unit per
 * channel (the SIMD paths may round differently from the C ones); the
 * largest difference seen is printed. Prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pixman.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
#include <stdint.h>
#endif

static int failures = 0;
static int maxdiff = 0;

#define W 67
#define H 5

static unsigned mul8(unsigned x, unsigned a) {
    unsigned t = x * a + 0x80;
    return (t + (t >> 8)) >> 8;
}
static unsigned ch(uint32_t p, int i) { return (p >> (8 * i)) & 0xff; }
static uint32_t over8888(uint32_t s, uint32_t d) {
    unsigned ia = 255 - ch(s, 3);
    uint32_t r = 0;
    for (int i = 0; i < 4; i++) r |= (uint32_t)(ch(s, i) + mul8(ch(d, i), ia)) << (8 * i);
    return r;
}
static uint32_t in8888(uint32_t s, unsigned m) {
    uint32_t r = 0;
    for (int i = 0; i < 4; i++) r |= (uint32_t)mul8(ch(s, i), m) << (8 * i);
    return r;
}
static uint16_t to565(uint32_t s) {
    return (uint16_t)(((s >> 3) & 0x001f) | ((s >> 5) & 0x07e0) | ((s >> 8) & 0xf800));
}
static uint32_t from565(uint16_t p) {
    unsigned r = (p >> 11) & 0x1f, g = (p >> 5) & 0x3f, b = p & 0x1f;
    r = (r << 3) | (r >> 2); g = (g << 2) | (g >> 4); b = (b << 3) | (b >> 2);
    return 0xff000000u | (r << 16) | (g << 8) | b;
}

/* a premultiplied pixel: every colour channel <= alpha */
static uint32_t premul(unsigned a, unsigned r, unsigned g, unsigned b) {
    return (uint32_t)a << 24 | mul8(r, a) << 16 | mul8(g, a) << 8 | mul8(b, a);
}

static int record = 1; /* 0 while the worker threads run */
static int cmp8888(uint32_t got, uint32_t want, int tol) {
    int worst = 0;
    for (int i = 0; i < 4; i++) {
        int d = abs((int)ch(got, i) - (int)ch(want, i));
        if (d > worst) worst = d;
    }
    if (record && worst > maxdiff) maxdiff = worst;
    return worst <= tol;
}
static int cmp565(uint16_t got, uint16_t want, int tol) {
    int d[3] = {abs(((got >> 11) & 0x1f) - ((want >> 11) & 0x1f)),
                abs(((got >> 5) & 0x3f) - ((want >> 5) & 0x3f)),
                abs((got & 0x1f) - (want & 0x1f))};
    int worst = d[0] > d[1] ? d[0] : d[1];
    if (d[2] > worst) worst = d[2];
    return worst <= tol;
}

static void fail(const char *what, int x, int y, uint32_t got, uint32_t want) {
    if (failures < 20)
        printf("FAIL: %s at (%d,%d): got %08x want %08x\n", what, x, y, (unsigned)got,
               (unsigned)want);
    failures++;
}

static pixman_image_t *img8888(uint32_t *bits, int w, int h) {
    return pixman_image_create_bits(PIXMAN_a8r8g8b8, w, h, bits, w * 4);
}

static uint32_t srcpix(int x, int y, int salt) {
    return premul((unsigned)(x * 37 + y * 11 + salt) & 0xff, (unsigned)(x * 5 + salt) & 0xff,
                  (unsigned)(y * 50 + x) & 0xff, (unsigned)(255 - x * 3) & 0xff);
}
static uint32_t dstpix(int x, int y, int salt) {
    return 0xff000000u | ((unsigned)(x * 7 + salt) & 0xff) << 16 |
           ((unsigned)(y * 40 + 3) & 0xff) << 8 | ((unsigned)(x * 2 + y + salt) & 0xff);
}

/* OVER a8r8g8b8 onto a8r8g8b8; returns the number of wrong pixels */
static int over_8888(int salt, int report) {
    uint32_t s[W * H], d[W * H], want[W * H];
    int bad = 0;
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            s[y * W + x] = srcpix(x, y, salt);
            d[y * W + x] = dstpix(x, y, salt);
            want[y * W + x] = over8888(s[y * W + x], d[y * W + x]);
        }
    pixman_image_t *si = img8888(s, W, H), *di = img8888(d, W, H);
    pixman_image_composite32(PIXMAN_OP_OVER, si, NULL, di, 0, 0, 0, 0, 0, 0, W, H);
    pixman_image_unref(si);
    pixman_image_unref(di);
    for (int i = 0; i < W * H; i++)
        if (!cmp8888(d[i], want[i], 1)) {
            if (report) fail("OVER 8888/8888", i % W, i / W, d[i], want[i]);
            bad++;
        }
    return bad;
}

static void test_fill(void) {
    uint32_t d[W * H];
    memset(d, 0, sizeof d);
    pixman_image_t *di = img8888(d, W, H);
    pixman_color_t c = {0x3333, 0x6666, 0x9999, 0xffff};
    pixman_rectangle16_t r = {2, 1, 60, 3};
    if (!pixman_image_fill_rectangles(PIXMAN_OP_SRC, di, &c, 1, &r)) fail("fill", 0, 0, 0, 1);
    pixman_image_unref(di);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            uint32_t want = (x >= 2 && x < 62 && y >= 1 && y < 4) ? 0xff336699u : 0;
            if (d[y * W + x] != want) fail("SRC fill", x, y, d[y * W + x], want);
        }
}

static void test_565(void) {
    uint32_t s[W * H];
    uint16_t d[W * H + 2], want[W * H];
    int stride = ((W * 2 + 3) / 4) * 4; /* bytes, a multiple of 4 */
    uint16_t *dd = calloc((size_t)stride * H / 2, 2);
    /* SRC: a8r8g8b8 opaque -> r5g6b5 (truncation) */
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) s[y * W + x] = dstpix(x, y, 9);
    pixman_image_t *si = img8888(s, W, H);
    pixman_image_t *di =
        pixman_image_create_bits(PIXMAN_r5g6b5, W, H, (uint32_t *)dd, stride);
    pixman_image_composite32(PIXMAN_OP_SRC, si, NULL, di, 0, 0, 0, 0, 0, 0, W, H);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            uint16_t got = dd[y * stride / 2 + x], w = to565(s[y * W + x]);
            if (got != w) fail("SRC 8888->0565", x, y, got, w);
            d[y * W + x] = got;
        }
    pixman_image_unref(si);
    /* OVER translucent a8r8g8b8 onto r5g6b5: expand, blend, truncate */
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            s[y * W + x] = srcpix(x, y, 3);
            want[y * W + x] = to565(over8888(s[y * W + x], from565(d[y * W + x])));
        }
    si = img8888(s, W, H);
    pixman_image_composite32(PIXMAN_OP_OVER, si, NULL, di, 0, 0, 0, 0, 0, 0, W, H);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            uint16_t got = dd[y * stride / 2 + x];
            if (!cmp565(got, want[y * W + x], 1)) fail("OVER 8888->0565", x, y, got, want[y * W + x]);
        }
    pixman_image_unref(si);
    pixman_image_unref(di);
    free(dd);
}

static void test_mask_a8(void) {
    int stride = ((W + 3) / 4) * 4;
    uint8_t *m = calloc((size_t)stride, H);
    uint32_t d[W * H], want[W * H];
    uint32_t c8 = premul(0xc0, 0x20, 0xe0, 0x80);
    pixman_color_t c = {(uint16_t)(ch(c8, 2) * 0x101), (uint16_t)(ch(c8, 1) * 0x101),
                        (uint16_t)(ch(c8, 0) * 0x101), (uint16_t)(ch(c8, 3) * 0x101)};
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            m[y * stride + x] = (uint8_t)(x * 4 + y * 9);
            d[y * W + x] = dstpix(x, y, 5);
            want[y * W + x] = over8888(in8888(c8, m[y * stride + x]), d[y * W + x]);
        }
    pixman_image_t *si = pixman_image_create_solid_fill(&c);
    pixman_image_t *mi = pixman_image_create_bits(PIXMAN_a8, W, H, (uint32_t *)m, stride);
    pixman_image_t *di = img8888(d, W, H);
    pixman_image_composite32(PIXMAN_OP_OVER, si, mi, di, 0, 0, 0, 0, 0, 0, W, H);
    for (int i = 0; i < W * H; i++)
        if (!cmp8888(d[i], want[i], 1)) fail("OVER solid IN a8 mask", i % W, i / W, d[i], want[i]);
    pixman_image_unref(si);
    pixman_image_unref(mi);
    pixman_image_unref(di);
    free(m);
}

static void test_add_a8(void) {
    int stride = ((W + 3) / 4) * 4;
    uint8_t *s = calloc((size_t)stride, H), *d = calloc((size_t)stride, H);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            s[y * stride + x] = (uint8_t)(x * 3 + y * 17);
            d[y * stride + x] = (uint8_t)(255 - x * 2);
        }
    uint8_t *want = malloc((size_t)stride * H);
    for (int i = 0; i < stride * H; i++) {
        unsigned v = (unsigned)s[i] + d[i];
        want[i] = (uint8_t)(v > 255 ? 255 : v);
    }
    pixman_image_t *si = pixman_image_create_bits(PIXMAN_a8, W, H, (uint32_t *)s, stride);
    pixman_image_t *di = pixman_image_create_bits(PIXMAN_a8, W, H, (uint32_t *)d, stride);
    pixman_image_composite32(PIXMAN_OP_ADD, si, NULL, di, 0, 0, 0, 0, 0, 0, W, H);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
            if (d[y * stride + x] != want[y * stride + x])
                fail("ADD a8", x, y, d[y * stride + x], want[y * stride + x]);
    pixman_image_unref(si);
    pixman_image_unref(di);
    free(s);
    free(d);
    free(want);
}

static void test_gradient(void) {
    enum { GW = 256, GH = 2 };
    static uint32_t d[GW * GH];
    pixman_point_fixed_t p1 = {pixman_int_to_fixed(0), 0}, p2 = {pixman_int_to_fixed(GW), 0};
    pixman_gradient_stop_t stops[2] = {{pixman_int_to_fixed(0), {0, 0, 0, 0xffff}},
                                       {pixman_int_to_fixed(1), {0xffff, 0xffff, 0xffff, 0xffff}}};
    pixman_image_t *g = pixman_image_create_linear_gradient(&p1, &p2, stops, 2);
    pixman_image_t *di = img8888(d, GW, GH);
    pixman_image_composite32(PIXMAN_OP_SRC, g, NULL, di, 0, 0, 0, 0, 0, 0, GW, GH);
    for (int y = 0; y < GH; y++)
        for (int x = 0; x < GW; x++) {
            /* sampled at the pixel centre: t = (x + 0.5) / 256 */
            unsigned v = (unsigned)((x + 0.5) / GW * 255.0 + 0.5);
            uint32_t want = 0xff000000u | v << 16 | v << 8 | v;
            if (!cmp8888(d[y * GW + x], want, 2)) fail("linear gradient", x, y, d[y * GW + x], want);
        }
    pixman_image_unref(g);
    pixman_image_unref(di);
}

static void test_scaled(void) {
    uint32_t s[4 * 4], d[8 * 8];
    for (int i = 0; i < 16; i++) s[i] = 0xff000000u | (uint32_t)(i * 0x110d07);
    pixman_image_t *si = img8888(s, 4, 4), *di = img8888(d, 8, 8);
    pixman_transform_t t;
    /* the transform maps destination to source: 2x larger */
    pixman_transform_init_scale(&t, pixman_double_to_fixed(0.5), pixman_double_to_fixed(0.5));
    pixman_image_set_transform(si, &t);
    pixman_image_set_filter(si, PIXMAN_FILTER_NEAREST, NULL, 0);
    pixman_image_composite32(PIXMAN_OP_SRC, si, NULL, di, 0, 0, 0, 0, 0, 0, 8, 8);
    for (int y = 0; y < 8; y++)
        for (int x = 0; x < 8; x++)
            if (d[y * 8 + x] != s[(y / 2) * 4 + x / 2])
                fail("scaled NEAREST", x, y, d[y * 8 + x], s[(y / 2) * 4 + x / 2]);
    pixman_image_unref(si);
    pixman_image_unref(di);

    /* BILINEAR, 2x1 black/white source 4x wider, PAD repeat: sample
     * position u = (x + 0.5) / 4 - 0.5 between pixel 0 and 1 */
    uint32_t s2[2] = {0xff000000u, 0xffffffffu}, d2[8];
    si = img8888(s2, 2, 1);
    di = img8888(d2, 8, 1);
    pixman_transform_init_scale(&t, pixman_double_to_fixed(0.25), pixman_int_to_fixed(1));
    pixman_image_set_transform(si, &t);
    pixman_image_set_filter(si, PIXMAN_FILTER_BILINEAR, NULL, 0);
    pixman_image_set_repeat(si, PIXMAN_REPEAT_PAD);
    pixman_image_composite32(PIXMAN_OP_SRC, si, NULL, di, 0, 0, 0, 0, 0, 0, 8, 1);
    for (int x = 0; x < 8; x++) {
        double u = (x + 0.5) / 4 - 0.5;
        if (u < 0) u = 0;
        if (u > 1) u = 1;
        unsigned v = (unsigned)(u * 255 + 0.5);
        uint32_t want = 0xff000000u | v << 16 | v << 8 | v;
        if (!cmp8888(d2[x], want, 2)) fail("scaled BILINEAR", x, 0, d2[x], want);
    }
    pixman_image_unref(si);
    pixman_image_unref(di);
}

static void test_region(void) {
    pixman_region32_t a, b, u, in;
    pixman_region32_init_rect(&a, 0, 0, 10, 10);
    pixman_region32_init_rect(&b, 5, 5, 10, 10);
    pixman_region32_init(&u);
    pixman_region32_init(&in);
    pixman_region32_union(&u, &a, &b);
    pixman_region32_intersect(&in, &a, &b);
    int n;
    pixman_region32_rectangles(&u, &n);
    pixman_box32_t *e = pixman_region32_extents(&u), *ie = pixman_region32_extents(&in);
    if (n != 3 || e->x1 != 0 || e->y1 != 0 || e->x2 != 15 || e->y2 != 15 ||
        ie->x1 != 5 || ie->y1 != 5 || ie->x2 != 10 || ie->y2 != 10 ||
        !pixman_region32_contains_point(&u, 12, 12, NULL) ||
        pixman_region32_contains_point(&u, 12, 2, NULL)) {
        printf("FAIL: region union/intersect (%d rectangles)\n", n);
        failures++;
    }
    pixman_region32_fini(&a);
    pixman_region32_fini(&b);
    pixman_region32_fini(&u);
    pixman_region32_fini(&in);
}

#ifdef _WIN32
static DWORD WINAPI worker(LPVOID arg) {
    int salt = (int)(intptr_t)arg, bad = 0;
    for (int i = 0; i < 200; i++) bad += over_8888(salt + i, 0);
    return (DWORD)bad;
}
static void test_threads(void) {
    HANDLE th[4];
    record = 0;
    for (int i = 0; i < 4; i++) th[i] = CreateThread(NULL, 0, worker, (LPVOID)(intptr_t)(i * 31), 0, NULL);
    WaitForMultipleObjects(4, th, TRUE, INFINITE);
    for (int i = 0; i < 4; i++) {
        DWORD rc = 1;
        GetExitCodeThread(th[i], &rc);
        CloseHandle(th[i]);
        if (rc != 0) {
            printf("FAIL: thread %d: %lu wrong pixels\n", i, (unsigned long)rc);
            failures++;
        }
    }
}
#else
static void *worker(void *arg) {
    int salt = (int)(intptr_t)arg, bad = 0;
    for (int i = 0; i < 200; i++) bad += over_8888(salt + i, 0);
    return (void *)(intptr_t)bad;
}
static void test_threads(void) {
    pthread_t th[4];
    int started[4] = {0, 0, 0, 0};
    record = 0;
    for (int i = 0; i < 4; i++) {
        if (pthread_create(&th[i], NULL, worker, (void *)(intptr_t)(i * 31)) != 0) {
            printf("FAIL: pthread_create %d\n", i);
            failures++;
        } else {
            started[i] = 1;
        }
    }
    for (int i = 0; i < 4; i++) {
        void *rc = (void *)(intptr_t)1;
        if (!started[i]) continue;
        pthread_join(th[i], &rc);
        if ((intptr_t)rc != 0) {
            printf("FAIL: thread %d: %ld wrong pixels\n", i, (long)(intptr_t)rc);
            failures++;
        }
    }
}
#endif

int main(void) {
    if (strcmp(pixman_version_string(), "0.46.4") != 0 || pixman_version() != PIXMAN_VERSION) {
        printf("FAIL: pixman_version_string() %s, built against %s\n", pixman_version_string(),
               PIXMAN_VERSION_STRING);
        failures++;
    }
    test_fill();
    over_8888(0, 1);
    test_565();
    test_mask_a8();
    test_add_a8();
    test_gradient();
    test_scaled();
    test_region();
    test_threads();
    const char *threads = ", 4 threads";
    printf("pixman %s: SRC/OVER/ADD in a8r8g8b8, r5g6b5, a8 (mask), gradient, scaled "
           "nearest/bilinear, region%s; largest channel difference %d\n",
           pixman_version_string(), threads, maxdiff);
    if (failures) return 1;
    puts("OK");
    return 0;
}
