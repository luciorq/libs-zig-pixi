/* zig-brotli smoke test, v2 (brotli 1.2.1, slice12):
   1. as tests/smoke/brotli.c (kept unchanged; published packages carry
      it): BrotliEncoderCompress/BrotliDecoderDecompress round trip
      (libbrotlienc, libbrotlidec, libbrotlicommon);
   2. the decoder's and the encoder's version are the same and at least
      1.2.1 within 1.2 (the release with the CVE-2026-111497 fix), and the
      header is 1.2.1's (BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH, error
      code -17, is new in 1.2.1). Prints OK. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <brotli/decode.h>
#include <brotli/encode.h>

int main(void) {
    const char *text = "zig-brotli smoke test: the quick brown fox jumps over the lazy dog, "
                       "the quick brown fox jumps over the lazy dog.";
    size_t n = strlen(text) + 1;
    uint8_t packed[512];
    uint8_t unpacked[512];
    size_t packed_len = sizeof packed;
    size_t unpacked_len = sizeof unpacked;

    /* BrotliDecoderVersion: major << 24 | minor << 12 | patch */
    uint32_t v = BrotliDecoderVersion();
    uint32_t ve = BrotliEncoderVersion();
    if (v != ve) {
        printf("FAIL: BrotliDecoderVersion 0x%08x, BrotliEncoderVersion 0x%08x\n", (unsigned)v,
               (unsigned)ve);
        return 1;
    }
    if ((v >> 12) != ((1u << 12) | 2u) || (v & 0xfff) < 1u) {
        printf("FAIL: BrotliDecoderVersion = 0x%08x (want 1.2.x, x >= 1)\n", (unsigned)v);
        return 1;
    }
    if ((int)BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH != -17) {
        puts("FAIL: BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH is not -17");
        return 1;
    }
    if (!BrotliEncoderCompress(BROTLI_MAX_QUALITY, BROTLI_DEFAULT_WINDOW, BROTLI_MODE_TEXT, n,
                               (const uint8_t *)text, &packed_len, packed)) {
        puts("FAIL: BrotliEncoderCompress");
        return 1;
    }
    if (BrotliDecoderDecompress(packed_len, packed, &unpacked_len, unpacked) !=
        BROTLI_DECODER_RESULT_SUCCESS) {
        puts("FAIL: BrotliDecoderDecompress");
        return 1;
    }
    if (unpacked_len != n || memcmp(unpacked, text, n) != 0) {
        puts("FAIL: round trip differs");
        return 1;
    }
    printf("brotli %u.%u.%u: %lu -> %lu -> %lu bytes\n", (unsigned)(v >> 24),
           (unsigned)((v >> 12) & 0xfff), (unsigned)(v & 0xfff), (unsigned long)n,
           (unsigned long)packed_len, (unsigned long)unpacked_len);
    puts("OK");
    return 0;
}
