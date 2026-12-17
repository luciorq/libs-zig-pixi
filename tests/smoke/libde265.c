/* zig-libde265 smoke test: the library version against 1.1.3, a decoder
   with one worker thread (the SIMD dispatch runs in de265_new_decoder's
   acceleration setup), an empty flush that decodes nothing without an
   error; prints OK. */
#include <stdio.h>
#include <string.h>
#include <libde265/de265.h>

int main(void) {
    const char *v = de265_get_version();
    if (strcmp(v, "1.1.3") != 0) {
        printf("FAIL: de265_get_version = %s (want 1.1.3)\n", v);
        return 1;
    }
    de265_decoder_context *ctx = de265_new_decoder();
    if (!ctx) {
        puts("FAIL: de265_new_decoder");
        return 1;
    }
    de265_error err = de265_start_worker_threads(ctx, 1);
    if (err != DE265_OK) {
        printf("FAIL: de265_start_worker_threads: %s\n", de265_get_error_text(err));
        de265_free_decoder(ctx);
        return 1;
    }
    err = de265_flush_data(ctx);
    if (err != DE265_OK) {
        printf("FAIL: de265_flush_data: %s\n", de265_get_error_text(err));
        de265_free_decoder(ctx);
        return 1;
    }
    /* nothing pushed and flushed: decoding ends at once (more == 0) or
       reports that it waits for data; anything else is an error */
    int more = 0;
    err = de265_decode(ctx, &more);
    if (err != DE265_OK && err != DE265_ERROR_WAITING_FOR_INPUT_DATA) {
        printf("FAIL: de265_decode: %s\n", de265_get_error_text(err));
        de265_free_decoder(ctx);
        return 1;
    }
    if (de265_get_next_picture(ctx) != NULL) {
        puts("FAIL: a picture from no input");
        de265_free_decoder(ctx);
        return 1;
    }
    err = de265_free_decoder(ctx);
    if (err != DE265_OK) {
        printf("FAIL: de265_free_decoder: %s\n", de265_get_error_text(err));
        return 1;
    }
    printf("libde265 %s: decoder up and down\n", v);
    puts("OK");
    return 0;
}
