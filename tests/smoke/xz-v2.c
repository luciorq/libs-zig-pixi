/* zig-xz smoke test, v2 (slice8 D236: zig-xz ships the xz tool):
   1. as tests/smoke/xz.c (kept unchanged; published packages carry it):
      lzma_easy_buffer_encode/lzma_stream_buffer_decode round trip of an
      .xz stream (CRC64 check), the header against the library version;
   2. the package's own xz (<PREFIX>/zig-libs/<dir>/bin/xz, on Windows
      <PREFIX>\Library\zig-libs\<dir>\bin\xz.exe) when PREFIX is set
      (rattler-build's test env; pkgtest2 runs this program only where
      the host has the target's OS and arch): `xz --version` names the
      library's version, `xz -dc` unpacks the stream from step 1 to the
      same text, and `xz -c` of that text unpacks with liblzma to the same
      text again (what tar -J does both ways). Prints OK. */
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <lzma.h>

/* the sub-prefix directory (the zig triple without the floor) */
#if defined(__aarch64__)
#define ZARCH "aarch64"
#else
#define ZARCH "x86_64"
#endif
#if defined(_WIN32)
#define ZXZ "\\Library\\zig-libs\\" ZARCH "-windows-gnu\\bin\\xz.exe"
#define POPEN _popen
#define PCLOSE _pclose
#define RB "rb"
#else
#if defined(__APPLE__)
#define ZXZ "/zig-libs/" ZARCH "-macos/bin/xz"
#else
#define ZXZ "/zig-libs/" ZARCH "-linux-gnu/bin/xz"
#endif
#define POPEN popen
#define PCLOSE pclose
#define RB "r"
#endif

/* runs cmd, reads up to cap bytes of its stdout; -1 on failure.
   cmd.exe /c strips the outer quotes of the whole line, so on Windows a
   quoted program path needs one more pair around everything (as
   protobuf-v2.cpp); /bin/sh takes the line as it is. */
static long run(const char *cmd, char *out, size_t cap) {
#if defined(_WIN32)
    static char line[8200];
    snprintf(line, sizeof line, "\"%s\"", cmd);
    cmd = line;
#endif
    FILE *p = POPEN(cmd, RB);
    if (!p) return -1;
    size_t n = fread(out, 1, cap, p);
    int st = PCLOSE(p);
    return st == 0 ? (long)n : -1;
}

static int write_file(const char *path, const void *data, size_t n) {
    FILE *f = fopen(path, "wb");
    if (!f) return 0;
    int ok = fwrite(data, 1, n, f) == n;
    return fclose(f) == 0 && ok;
}

/* step 2: the package's xz; 0 when all pass or PREFIX is unset */
static int xz_tool(const char *text, size_t n, const uint8_t *packed, size_t packed_len) {
    const char *prefix = getenv("PREFIX");
    if (!prefix) {
        puts("xz tool: PREFIX not set, not checked");
        return 0;
    }
    static char xz[4096], cmd[8192], out[8192];
    uint8_t back[4096];
    snprintf(xz, sizeof xz, "%s%s", prefix, ZXZ);
    snprintf(cmd, sizeof cmd, "\"%s\" --version", xz);
    long m = run(cmd, out, sizeof out - 1);
    if (m < 0) { printf("FAIL: %s\n", cmd); return 1; }
    out[m] = 0;
    printf("xz --version: %s", out);
    if (!strstr(out, "xz (XZ Utils) " LZMA_VERSION_STRING)) {
        printf("FAIL: xz --version does not name %s\n", LZMA_VERSION_STRING);
        return 1;
    }
    if (!write_file("xz-smoke.xz", packed, packed_len) || !write_file("xz-smoke.txt", text, n)) {
        puts("FAIL: cannot write the test files");
        return 1;
    }
    snprintf(cmd, sizeof cmd, "\"%s\" -dc xz-smoke.xz", xz);
    m = run(cmd, out, sizeof out);
    if (m != (long)n || memcmp(out, text, n) != 0) {
        printf("FAIL: xz -dc gave %ld bytes, want %lu equal ones\n", m, (unsigned long)n);
        return 1;
    }
    snprintf(cmd, sizeof cmd, "\"%s\" -c xz-smoke.txt", xz);
    m = run(cmd, out, sizeof out);
    uint64_t memlimit = UINT64_MAX;
    size_t in_pos = 0, back_len = 0;
    if (m <= 0 || lzma_stream_buffer_decode(&memlimit, 0, NULL, (const uint8_t *)out, &in_pos, (size_t)m,
                                            back, &back_len, sizeof back) != LZMA_OK
        || back_len != n || memcmp(back, text, n) != 0) {
        printf("FAIL: xz -c output (%ld bytes) does not unpack to the text\n", m);
        return 1;
    }
    printf("xz tool: -dc %lu bytes, -c %ld bytes, both ways equal\n", (unsigned long)n, m);
    return 0;
}

int main(void) {
    char text[4096];
    uint8_t packed[4096];
    uint8_t unpacked[4096];
    size_t n = 0;
    while (n + 64 < sizeof text)
        n += (size_t)sprintf(text + n, "zig-xz smoke test line %4u: the quick brown fox.\n", (unsigned)n);

    size_t packed_len = 0;
    lzma_ret r = lzma_easy_buffer_encode(6 | LZMA_PRESET_EXTREME, LZMA_CHECK_CRC64, NULL,
                                         (const uint8_t *)text, n, packed, &packed_len, sizeof packed);
    if (r != LZMA_OK) {
        printf("FAIL: lzma_easy_buffer_encode returned %d\n", (int)r);
        return 1;
    }
    uint64_t memlimit = UINT64_MAX;
    size_t in_pos = 0, unpacked_len = 0;
    r = lzma_stream_buffer_decode(&memlimit, 0, NULL, packed, &in_pos, packed_len, unpacked,
                                  &unpacked_len, sizeof unpacked);
    if (r != LZMA_OK || in_pos != packed_len) {
        printf("FAIL: lzma_stream_buffer_decode returned %d (read %lu of %lu)\n", (int)r,
               (unsigned long)in_pos, (unsigned long)packed_len);
        return 1;
    }
    if (unpacked_len != n || memcmp(unpacked, text, n) != 0) {
        puts("FAIL: round trip differs");
        return 1;
    }
    if (lzma_version_number() != LZMA_VERSION || strcmp(lzma_version_string(), LZMA_VERSION_STRING) != 0) {
        printf("FAIL: library %s (%lu), header %s (%lu)\n", lzma_version_string(),
               (unsigned long)lzma_version_number(), LZMA_VERSION_STRING, (unsigned long)LZMA_VERSION);
        return 1;
    }
    printf("liblzma %s: %lu -> %lu -> %lu bytes\n", lzma_version_string(), (unsigned long)n,
           (unsigned long)packed_len, (unsigned long)unpacked_len);
    if (xz_tool(text, n, packed, packed_len)) return 1;
    puts("OK");
    return 0;
}
