/* zig-libgpg-error smoke test: gpg_strerror and gpg_strsource of a few
   codes, errno mapping, gpgrt's version check, a gpgrt lock (the
   lock-obj layout the build picked for the target), gpgrt_asprintf and an
   estream memory stream; prints OK. Offline, no files. */
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <gpg-error.h>

GPGRT_LOCK_DEFINE (smoke_lock);

int main(void) {
    int bad = 0;
    const char *v = gpg_error_check_version(GPG_ERROR_VERSION);
    if (!v) { printf("FAIL: gpg_error_check_version(%s)\n", GPG_ERROR_VERSION); return 1; }
    printf("libgpg-error %s (header %s)\n", v, GPG_ERROR_VERSION);
    if (gpgrt_check_version("99.0")) { printf("FAIL: version 99.0 accepted\n"); bad++; }

    gpg_error_t e = gpg_error_from_errno(ENOENT);
    if (gpg_err_code(e) != GPG_ERR_ENOENT) { printf("FAIL: errno mapping\n"); bad++; }
    printf("ENOENT: %s\n", gpg_strerror(e));

    e = gpg_err_make(GPG_ERR_SOURCE_GPGME, GPG_ERR_BAD_PASSPHRASE);
    if (strcmp(gpg_strerror(e), "Bad passphrase") != 0) { printf("FAIL: strerror: %s\n", gpg_strerror(e)); bad++; }
    if (strcmp(gpg_strsource(e), "GPGME") != 0) { printf("FAIL: strsource: %s\n", gpg_strsource(e)); bad++; }
    printf("%s: %s\n", gpg_strsource(e), gpg_strerror(e));
    char buf[64];
    if (gpg_strerror_r(GPG_ERR_NO_DATA, buf, sizeof buf) != 0 || strcmp(buf, "No data") != 0) {
        printf("FAIL: strerror_r: %s\n", buf); bad++;
    }

    if (gpgrt_lock_lock(&smoke_lock) || gpgrt_lock_unlock(&smoke_lock)) { printf("FAIL: lock\n"); bad++; }

    char *s = gpgrt_bsprintf("%s-%d", "gpgrt", 42);
    if (!s || strcmp(s, "gpgrt-42") != 0) { printf("FAIL: bsprintf\n"); bad++; }
    gpgrt_free(s);

    gpgrt_stream_t f = gpgrt_fopenmem(0, "w+b");
    if (!f) { printf("FAIL: fopenmem\n"); return 1; }
    gpgrt_fprintf(f, "line %d\n", 1);
    gpgrt_rewind(f);
    char line[32] = {0};
    if (!gpgrt_fgets(line, sizeof line, f) || strcmp(line, "line 1\n") != 0) { printf("FAIL: estream\n"); bad++; }
    gpgrt_fclose(f);

    if (bad) return 1;
    printf("OK\n");
    return 0;
}
