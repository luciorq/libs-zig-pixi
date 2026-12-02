/* zig-lz4 smoke test: LZ4 block (fast and HC) and frame round trips, and
   the header against the library version; prints OK. */
#include <stdio.h>
#include <string.h>
#include <lz4.h>
#include <lz4hc.h>
#include <lz4frame.h>

int main(void) {
    char text[4096];
    char packed[LZ4_COMPRESSBOUND(4096)];
    char frame[8192];
    char unpacked[4096];
    int n = 0;
    while (n + 64 < (int)sizeof text)
        n += sprintf(text + n, "zig-lz4 smoke test line %4d: the quick brown fox.\n", n);

    int packed_len = LZ4_compress_default(text, packed, n, (int)sizeof packed);
    if (packed_len <= 0 || packed_len >= n) {
        printf("FAIL: LZ4_compress_default gave %d for %d bytes\n", packed_len, n);
        return 1;
    }
    int unpacked_len = LZ4_decompress_safe(packed, unpacked, packed_len, (int)sizeof unpacked);
    if (unpacked_len != n || memcmp(unpacked, text, (size_t)n) != 0) {
        puts("FAIL: block round trip differs");
        return 1;
    }
    int hc_len = LZ4_compress_HC(text, packed, n, (int)sizeof packed, LZ4HC_CLEVEL_MAX);
    if (hc_len <= 0 || LZ4_decompress_safe(packed, unpacked, hc_len, (int)sizeof unpacked) != n ||
        memcmp(unpacked, text, (size_t)n) != 0) {
        puts("FAIL: HC round trip differs");
        return 1;
    }

    size_t frame_len = LZ4F_compressFrame(frame, sizeof frame, text, (size_t)n, NULL);
    if (LZ4F_isError(frame_len)) {
        printf("FAIL: LZ4F_compressFrame: %s\n", LZ4F_getErrorName(frame_len));
        return 1;
    }
    LZ4F_dctx *dctx = NULL;
    if (LZ4F_isError(LZ4F_createDecompressionContext(&dctx, LZ4F_VERSION))) {
        puts("FAIL: LZ4F_createDecompressionContext");
        return 1;
    }
    size_t dst_len = sizeof unpacked, src_len = frame_len;
    size_t rc = LZ4F_decompress(dctx, unpacked, &dst_len, frame, &src_len, NULL);
    LZ4F_freeDecompressionContext(dctx);
    if (LZ4F_isError(rc) || dst_len != (size_t)n || memcmp(unpacked, text, (size_t)n) != 0) {
        puts("FAIL: frame round trip differs");
        return 1;
    }

    if (LZ4_versionNumber() != LZ4_VERSION_NUMBER || strcmp(LZ4_versionString(), LZ4_VERSION_STRING) != 0) {
        printf("FAIL: library %s (%d), header %s (%d)\n", LZ4_versionString(), LZ4_versionNumber(),
               LZ4_VERSION_STRING, LZ4_VERSION_NUMBER);
        return 1;
    }
    printf("lz4 %s: %d -> %d (hc %d, frame %lu) bytes\n", LZ4_versionString(), n, packed_len, hc_len,
           (unsigned long)frame_len);
    puts("OK");
    return 0;
}
