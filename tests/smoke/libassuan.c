/* zig-libassuan smoke test: the version check, assuan_new/assuan_release
   of a context (no pipe, no server, no other process), the context's user
   pointer, and an error code with its gpg-error source; prints OK. */
#include <stdio.h>
#include <string.h>
#include <assuan.h>

int main(void) {
    int bad = 0;
    const char *v = assuan_check_version(ASSUAN_VERSION);
    if (!v) { printf("FAIL: assuan_check_version(%s)\n", ASSUAN_VERSION); return 1; }
    printf("libassuan %s (header %s)\n", v, ASSUAN_VERSION);
    if (!gpgrt_check_version(NULL)) { printf("FAIL: gpgrt\n"); bad++; }

    assuan_context_t ctx = NULL;
    gpg_error_t e = assuan_new(&ctx);
    if (e || !ctx) { printf("FAIL: assuan_new: %s\n", gpg_strerror(e)); return 1; }
    /* assuan_get_flag is not checked: libassuan 3.0.2 returns 0 for every
       flag (its TRACE_SUC1 macro ends in ", 0", src/debug.h) */
    assuan_set_flag(ctx, ASSUAN_NO_LOGGING, 1);
    static int cookie = 42;
    assuan_set_pointer(ctx, &cookie);
    if (assuan_get_pointer(ctx) != &cookie) { printf("FAIL: user pointer\n"); bad++; }
    /* no connection: the peer's pid is unknown */
    if (assuan_get_pid(ctx) != ASSUAN_INVALID_PID) { printf("FAIL: pid of an unconnected context\n"); bad++; }
    assuan_release(ctx);
    printf("context: new/release ok\n");

    e = gpg_err_make(GPG_ERR_SOURCE_DEFAULT, GPG_ERR_ASS_GENERAL);
    printf("%s: %s\n", gpg_strsource(e), gpg_strerror(e));
    if (gpg_err_code(e) != GPG_ERR_ASS_GENERAL) { printf("FAIL: code\n"); bad++; }

    if (bad) return 1;
    printf("OK\n");
    return 0;
}
