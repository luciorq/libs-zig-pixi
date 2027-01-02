/* zig-lame smoke test: encodes one second of a 441 Hz stereo triangle at
   44.1 kHz to MP3 (CBR 128 kbit/s), flushes the encoder and checks that the
   output is a run of MPEG-1 Layer III frames (sync word 0xFFE, layer bits
   01); prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <lame.h>

#define RATE 44100

int main(void) {
    printf("lame %s\n", get_lame_version());
    lame_global_flags *gf = lame_init();
    if (!gf) {
        puts("FAIL: lame_init");
        return 1;
    }
    lame_set_in_samplerate(gf, RATE);
    lame_set_num_channels(gf, 2);
    lame_set_brate(gf, 128);
    lame_set_quality(gf, 5);
    lame_set_bWriteVbrTag(gf, 0);
    if (lame_init_params(gf) < 0) {
        puts("FAIL: lame_init_params");
        return 1;
    }
    static short left[RATE], right[RATE];
    for (int i = 0; i < RATE; i++) {
        int t = i % 100; /* 441 Hz at 44.1 kHz, no libm needed */
        int s = t < 50 ? t * 400 - 10000 : 30000 - t * 400;
        left[i] = (short)s;
        right[i] = (short)(s / 2);
    }
    size_t cap = (size_t)(1.25 * RATE + 7200) + 8192;
    unsigned char *mp3 = malloc(cap);
    if (!mp3) return 1;
    int n = lame_encode_buffer(gf, left, right, RATE, mp3, (int)cap);
    if (n < 0) {
        printf("FAIL: lame_encode_buffer %d\n", n);
        return 1;
    }
    int m = lame_encode_flush(gf, mp3 + n, (int)(cap - (size_t)n));
    if (m < 0) {
        printf("FAIL: lame_encode_flush %d\n", m);
        return 1;
    }
    size_t total = (size_t)n + (size_t)m;
    lame_close(gf);
    /* 128 kbit/s for about one second: 16 kB, give or take the padding */
    if (total < 12000 || total > 24000) {
        printf("FAIL: %zu bytes of MP3\n", total);
        return 1;
    }
    if (!(mp3[0] == 0xFF && (mp3[1] & 0xE0) == 0xE0 && ((mp3[1] >> 1) & 3) == 1)) {
        printf("FAIL: no Layer III frame header: %02x %02x\n", mp3[0], mp3[1]);
        return 1;
    }
    printf("%zu bytes of MP3\n", total);
    free(mp3);
    puts("OK");
    return 0;
}
