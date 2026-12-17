/* zig-x265 smoke test: encodes four 64x64 frames (ultrafast preset, one
   thread pool), which runs x265's CPU detection and its assembly or
   intrinsic primitives, flushes the encoder and checks that NAL units came
   out; prints OK. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <x265.h>

int main(void) {
    x265_param *p = x265_param_alloc();
    if (!p || x265_param_default_preset(p, "ultrafast", "zerolatency") < 0) {
        puts("FAIL: x265_param_default_preset");
        return 1;
    }
    p->sourceWidth = 64;
    p->sourceHeight = 64;
    p->fpsNum = 25;
    p->fpsDenom = 1;
    p->internalCsp = X265_CSP_I420;
    p->bRepeatHeaders = 1;
    p->logLevel = X265_LOG_ERROR;
    x265_encoder *e = x265_encoder_open(p);
    if (!e) {
        puts("FAIL: x265_encoder_open");
        return 1;
    }
    x265_picture *pic = x265_picture_alloc();
    x265_picture_init(p, pic);
    static uint8_t y[64 * 64], u[32 * 32], v[32 * 32];
    pic->planes[0] = y; pic->planes[1] = u; pic->planes[2] = v;
    pic->stride[0] = 64; pic->stride[1] = 32; pic->stride[2] = 32;
    x265_nal *nal;
    uint32_t nnal, total = 0;
    for (int f = 0; f < 4; f++) {
        for (int i = 0; i < 64 * 64; i++) y[i] = (uint8_t)(i * 7 + f * 13);
        memset(u, 128, sizeof u);
        memset(v, 128 + f, sizeof v);
        pic->pts = f;
        if (x265_encoder_encode(e, &nal, &nnal, pic, NULL) < 0) {
            puts("FAIL: x265_encoder_encode");
            return 1;
        }
        for (uint32_t k = 0; k < nnal; k++) total += nal[k].sizeBytes;
    }
    int r;
    while ((r = x265_encoder_encode(e, &nal, &nnal, NULL, NULL)) > 0)
        for (uint32_t k = 0; k < nnal; k++) total += nal[k].sizeBytes;
    if (r < 0 || total == 0) {
        printf("FAIL: flush %d, %u bytes\n", r, total);
        return 1;
    }
    x265_picture_free(pic);
    x265_encoder_close(e);
    x265_param_free(p);
    x265_cleanup();
    printf("x265 %s (build %d): 4 frames, %u bytes\n", x265_version_str, X265_BUILD, total);
    puts("OK");
    return 0;
}
