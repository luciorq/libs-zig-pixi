/* zig-aom smoke test: encodes two 64x64 frames with the AV1 encoder
   (realtime usage, fastest speed) and decodes the packets back, which runs
   libaom's CPU detection and its SIMD kernels; prints OK. */
#include <stdio.h>
#include <string.h>
#include <aom/aom_decoder.h>
#include <aom/aom_encoder.h>
#include <aom/aomcx.h>
#include <aom/aomdx.h>

int main(void) {
    aom_codec_iface_t *cx = aom_codec_av1_cx(), *dx = aom_codec_av1_dx();
    aom_codec_enc_cfg_t cfg;
    if (aom_codec_enc_config_default(cx, &cfg, AOM_USAGE_REALTIME) != AOM_CODEC_OK) {
        puts("FAIL: aom_codec_enc_config_default");
        return 1;
    }
    cfg.g_w = 64;
    cfg.g_h = 64;
    cfg.g_timebase.num = 1;
    cfg.g_timebase.den = 25;
    cfg.g_threads = 1;
    cfg.g_lag_in_frames = 0;
    aom_codec_ctx_t enc, dec;
    if (aom_codec_enc_init(&enc, cx, &cfg, 0) != AOM_CODEC_OK) {
        puts("FAIL: aom_codec_enc_init");
        return 1;
    }
    aom_codec_control(&enc, AOME_SET_CPUUSED, 10);
    if (aom_codec_dec_init(&dec, dx, NULL, 0) != AOM_CODEC_OK) {
        puts("FAIL: aom_codec_dec_init");
        return 1;
    }
    aom_image_t img;
    if (!aom_img_alloc(&img, AOM_IMG_FMT_I420, 64, 64, 16)) {
        puts("FAIL: aom_img_alloc");
        return 1;
    }
    unsigned bytes = 0, frames = 0;
    for (int f = 0; f <= 2; f++) {
        if (f < 2) {
            for (int y = 0; y < 64; y++)
                for (int x = 0; x < 64; x++) img.planes[0][y * img.stride[0] + x] = (unsigned char)(x * 3 + y + f * 17);
            for (int p = 1; p < 3; p++)
                for (int y = 0; y < 32; y++) memset(img.planes[p] + y * img.stride[p], 128, 32);
        }
        if (aom_codec_encode(&enc, f < 2 ? &img : NULL, f, 1, 0) != AOM_CODEC_OK) {
            printf("FAIL: aom_codec_encode: %s\n", aom_codec_error(&enc));
            return 1;
        }
        aom_codec_iter_t it = NULL;
        const aom_codec_cx_pkt_t *pkt;
        while ((pkt = aom_codec_get_cx_data(&enc, &it)) != NULL) {
            if (pkt->kind != AOM_CODEC_CX_FRAME_PKT) continue;
            bytes += (unsigned)pkt->data.frame.sz;
            if (aom_codec_decode(&dec, pkt->data.frame.buf, pkt->data.frame.sz, NULL) != AOM_CODEC_OK) {
                printf("FAIL: aom_codec_decode: %s\n", aom_codec_error(&dec));
                return 1;
            }
            aom_codec_iter_t dit = NULL;
            aom_image_t *out;
            while ((out = aom_codec_get_frame(&dec, &dit)) != NULL)
                if (out->d_w == 64 && out->d_h == 64) frames++;
        }
    }
    aom_img_free(&img);
    aom_codec_destroy(&enc);
    aom_codec_destroy(&dec);
    if (frames != 2 || bytes == 0) {
        printf("FAIL: %u frames decoded, %u bytes\n", frames, bytes);
        return 1;
    }
    printf("aom %s: 2 frames, %u bytes, decoded back\n", aom_codec_version_str(), bytes);
    puts("OK");
    return 0;
}
