/* zig-libraw smoke test (libraw_r): the library version against 0.22.3,
   a filled camera list, and a buffer that is not a RAW file refused with
   LIBRAW_FILE_UNSUPPORTED (the parsers run); prints OK. */
#include <stdio.h>
#include <string.h>
#include <libraw/libraw.h>

int main(void) {
    const char *v = libraw_version();
    if (strncmp(v, "0.22.3", 6) != 0) {
        printf("FAIL: libraw_version = %s (want 0.22.3)\n", v);
        return 1;
    }
    int n = libraw_cameraCount();
    if (n < 100) {
        printf("FAIL: libraw_cameraCount = %d\n", n);
        return 1;
    }
    libraw_data_t *lr = libraw_init(0);
    if (!lr) {
        puts("FAIL: libraw_init");
        return 1;
    }
    unsigned char junk[4096];
    for (unsigned i = 0; i < sizeof junk; i++) junk[i] = (unsigned char)(i * 31 + 7);
    int r = libraw_open_buffer(lr, junk, sizeof junk);
    libraw_close(lr);
    if (r != LIBRAW_FILE_UNSUPPORTED) {
        printf("FAIL: libraw_open_buffer = %d (%s), want LIBRAW_FILE_UNSUPPORTED\n", r, libraw_strerror(r));
        return 1;
    }
    printf("libraw %s: %d cameras, a non-RAW buffer refused\n", v, n);
    puts("OK");
    return 0;
}
