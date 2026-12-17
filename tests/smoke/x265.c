/* zig-x265 smoke test: for each bit depth of the multilib libx265.a (8,
   10, 12; slice9 D282), x265_api_get(depth) gives that build's API, which
   encodes four 64x64 frames (ultrafast preset, one thread pool; this runs
   x265's CPU detection and its assembly or intrinsic primitives), flushes
   the encoder and checks that NAL units came out; prints OK. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include <x265.h>

static int encode(int depth) {
    const x265_api *api = x265_api_get(depth);
    if (!api) {
        printf("FAIL: x265_api_get(%d) is NULL\n", depth);
        return 1;
    }
    if (api->bit_depth != depth) {
        printf("FAIL: x265_api_get(%d)->bit_depth is %d\n", depth, api->bit_depth);
        return 1;
    }
    x265_param *p = api->param_alloc();
    if (!p || api->param_default_preset(p, "ultrafast", "zerolatency") < 0) {
        printf("FAIL: %d-bit param_default_preset\n", depth);
        return 1;
    }
    p->sourceWidth = 64;
    p->sourceHeight = 64;
    p->fpsNum = 25;
    p->fpsDenom = 1;
    p->internalCsp = X265_CSP_I420;
    p->internalBitDepth = depth;
    p->sourceBitDepth = depth;
    p->bRepeatHeaders = 1;
    p->logLevel = X265_LOG_ERROR;
    x265_encoder *e = api->encoder_open(p);
    if (!e) {
        printf("FAIL: %d-bit encoder_open\n", depth);
        return 1;
    }
    x265_picture *pic = api->picture_alloc();
    api->picture_init(p, pic);
    /* 8-bit samples are bytes, deeper ones 16-bit words */
    static uint16_t y[64 * 64], u[32 * 32], v[32 * 32];
    int bytes = depth > 8 ? 2 : 1;
    pic->planes[0] = y; pic->planes[1] = u; pic->planes[2] = v;
    pic->stride[0] = 64 * bytes; pic->stride[1] = 32 * bytes; pic->stride[2] = 32 * bytes;
    pic->bitDepth = depth;
    int mid = 1 << (depth - 1), max = (1 << depth) - 1;
    x265_nal *nal;
    uint32_t nnal, total = 0;
    for (int f = 0; f < 4; f++) {
        for (int i = 0; i < 64 * 64; i++) {
            int s = (i * 7 + f * 13) & max;
            if (bytes == 1) ((uint8_t *)y)[i] = (uint8_t)s; else y[i] = (uint16_t)s;
        }
        for (int i = 0; i < 32 * 32; i++) {
            if (bytes == 1) { ((uint8_t *)u)[i] = (uint8_t)mid; ((uint8_t *)v)[i] = (uint8_t)(mid + f); }
            else { u[i] = (uint16_t)mid; v[i] = (uint16_t)(mid + f); }
        }
        pic->pts = f;
        if (api->encoder_encode(e, &nal, &nnal, pic, NULL) < 0) {
            printf("FAIL: %d-bit encoder_encode\n", depth);
            return 1;
        }
        for (uint32_t k = 0; k < nnal; k++) total += nal[k].sizeBytes;
    }
    int r;
    while ((r = api->encoder_encode(e, &nal, &nnal, NULL, NULL)) > 0)
        for (uint32_t k = 0; k < nnal; k++) total += nal[k].sizeBytes;
    if (r < 0 || total == 0) {
        printf("FAIL: %d-bit flush %d, %u bytes\n", depth, r, total);
        return 1;
    }
    api->picture_free(pic);
    api->encoder_close(e);
    api->param_free(p);
    printf("x265 %s (build %d), %d-bit: 4 frames, %u bytes\n", api->version_str, X265_BUILD, depth, total);
    return 0;
}

int main(void) {
    int fails = 0;
    for (int d = 8; d <= 12; d += 2) fails += encode(d);
    x265_cleanup();
    if (fails) return 1;
    puts("OK");
    return 0;
}
