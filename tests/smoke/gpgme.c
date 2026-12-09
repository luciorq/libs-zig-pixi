/* zig-gpgme smoke test: gpgme_check_version (initializes the library),
   gpgme_new/gpgme_release of a context with its protocol, armor and
   keylist settings, gpgme_data from memory read back, and the engine
   list: the engines gpgme knows are reported whether or not the gpg
   executable is installed (this package does not ship GnuPG; operations
   that need gpg, such as a key listing or a signature check, are not run
   here). Prints OK. */
#include <stdio.h>
#include <string.h>
#include <gpgme.h>

int main(void) {
    int bad = 0;
    const char *v = gpgme_check_version(GPGME_VERSION);
    if (!v) { printf("FAIL: gpgme_check_version(%s)\n", GPGME_VERSION); return 1; }
    printf("gpgme %s (header %s)\n", v, GPGME_VERSION);

    gpgme_ctx_t ctx = NULL;
    gpgme_error_t e = gpgme_new(&ctx);
    if (e || !ctx) { printf("FAIL: gpgme_new: %s\n", gpgme_strerror(e)); return 1; }
    if (gpgme_get_protocol(ctx) != GPGME_PROTOCOL_OpenPGP) { printf("FAIL: default protocol\n"); bad++; }
    gpgme_set_armor(ctx, 1);
    if (!gpgme_get_armor(ctx)) { printf("FAIL: armor\n"); bad++; }
    if (gpgme_set_keylist_mode(ctx, GPGME_KEYLIST_MODE_LOCAL | GPGME_KEYLIST_MODE_SIGS)) { printf("FAIL: keylist mode\n"); bad++; }
    if (!(gpgme_get_keylist_mode(ctx) & GPGME_KEYLIST_MODE_SIGS)) { printf("FAIL: keylist mode read\n"); bad++; }
    gpgme_release(ctx);
    printf("context: new/release ok\n");

    gpgme_data_t d;
    const char text[] = "zig-gpgme smoke";
    if ((e = gpgme_data_new_from_mem(&d, text, sizeof text - 1, 1))) { printf("FAIL: data: %s\n", gpgme_strerror(e)); return 1; }
    char buf[64] = {0};
    gpgme_data_seek(d, 0, SEEK_SET);
    gpgme_ssize_t n = gpgme_data_read(d, buf, sizeof buf - 1);
    if (n != (gpgme_ssize_t)(sizeof text - 1) || strcmp(buf, text) != 0) { printf("FAIL: data read\n"); bad++; }
    gpgme_data_release(d);

    printf("protocol: %s\n", gpgme_get_protocol_name(GPGME_PROTOCOL_OpenPGP));
    e = gpgme_err_make(GPG_ERR_SOURCE_GPGME, GPG_ERR_INV_ENGINE);
    if (strcmp(gpgme_strsource(e), "GPGME") != 0) { printf("FAIL: strsource %s\n", gpgme_strsource(e)); bad++; }
    printf("error: %s: %s\n", gpgme_strsource(e), gpgme_strerror(e));
    /* whether gpg is found on PATH is the machine's business: report it */
    gpgme_engine_info_t info = NULL;
    if (gpgme_get_engine_info(&info) == 0)
        for (; info; info = info->next)
            printf("engine %s: %s\n", gpgme_get_protocol_name(info->protocol), info->file_name ? info->file_name : "(none)");
    printf("gpg engine: %s\n", gpgme_engine_check_version(GPGME_PROTOCOL_OpenPGP) ? "not available" : "available");

    if (bad) return 1;
    printf("OK\n");
    return 0;
}
