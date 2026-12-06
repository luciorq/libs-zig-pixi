/* zig-libarchive smoke test: archive_version_details() (the libraries
   libarchive was built with), then archives written to memory and read
   back, the entries compared with what was written:
     tar with gzip (zig-zlib), bzip2 (zig-bzip2), xz (zig-xz), lz4
     (zig-lz4) and zstd (zig-zstd) filters, a zip (deflate), a zip with
     AES-256 encryption (Windows CNG on Windows, OpenSSL on linux,
     CommonCrypto on macOS), a xar (libxml2, with the sha1 TOC
     checksum through OpenSSL), and an mtree with sha256 and rmd160
     digests (OpenSSL), checked against the known digests of the data,
     (no rmd160 on macOS: libarchive's CMake uses CommonCrypto there, not
     OpenSSL), and a ustar whose file name is in ARMSCII-8, read with
     hdrcharset=ARMSCII-8: no Windows code page maps that charset, so on
     Windows only iconv (zig-libiconv) can convert it (archive_string.c);
     archive_version_details() names libiconv only for autotools builds
     (HAVE_LIBCHARSET, never set by libarchive's CMake), so the smoke checks
     iconv by this behaviour instead.
   Each read checks that libarchive detected the expected filter and
   format. No files, no network; prints OK. tests/smoke/libarchive.c is
   the Windows-only predecessor (published Windows packages carry it,
   slice7 BRIEF). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <locale.h>
#include <archive.h>
#include <archive_entry.h>

#define BUFSZ (4 * 1024 * 1024)

struct item { const char *name; const char *data; size_t len; };

static char big[200000];
static struct item items[3];

static void init_items(void) {
    /* compressible but not trivial: a repeating text with a counter */
    size_t n = 0;
    for (int i = 0; n + 64 < sizeof big; i++)
        n += (size_t)snprintf(big + n, sizeof big - n, "line %d: the quick brown fox jumps over the lazy dog\n", i);
    items[0] = (struct item){ "hello.txt", "hello, libarchive\n", 18 };
    items[1] = (struct item){ "dir/big.txt", big, n };
    items[2] = (struct item){ "dir/empty", "", 0 };
}

static int fail(struct archive *a, const char *what, const char *ctx) {
    printf("FAIL: %s: %s: %s\n", ctx, what, a ? archive_error_string(a) : "(no archive)");
    return 0;
}

/* write the items with the given format/filter (and options) into buf */
static int write_archive(const char *ctx, int format, int filter, const char *opts,
                         const char *pass, char *buf, size_t *used) {
    struct archive *a = archive_write_new();
    if (archive_write_set_format(a, format) != ARCHIVE_OK) return fail(a, "set_format", ctx);
    if (filter != ARCHIVE_FILTER_NONE && archive_write_add_filter(a, filter) != ARCHIVE_OK)
        return fail(a, "add_filter", ctx);
    if (opts && archive_write_set_options(a, opts) != ARCHIVE_OK) return fail(a, "set_options", ctx);
    if (pass && archive_write_set_passphrase(a, pass) != ARCHIVE_OK) return fail(a, "set_passphrase", ctx);
    if (archive_write_open_memory(a, buf, BUFSZ, used) != ARCHIVE_OK) return fail(a, "open_memory", ctx);
    for (int i = 0; i < 3; i++) {
        struct archive_entry *e = archive_entry_new();
        archive_entry_set_pathname(e, items[i].name);
        archive_entry_set_filetype(e, AE_IFREG);
        archive_entry_set_perm(e, 0644);
        archive_entry_set_size(e, (la_int64_t)items[i].len);
        archive_entry_set_mtime(e, 1700000000, 0);
        if (archive_write_header(a, e) != ARCHIVE_OK) { archive_entry_free(e); return fail(a, "write_header", ctx); }
        if (items[i].len && archive_write_data(a, items[i].data, items[i].len) != (la_ssize_t)items[i].len) {
            archive_entry_free(e);
            return fail(a, "write_data", ctx);
        }
        archive_entry_free(e);
    }
    if (archive_write_close(a) != ARCHIVE_OK) return fail(a, "close", ctx);
    archive_write_free(a);
    return 1;
}

/* read buf back: every item, same name, size and bytes, in order */
static int read_back(const char *ctx, int want_format, int want_filter, const char *pass,
                     const char *buf, size_t used) {
    static char data[sizeof big + 16];
    struct archive *a = archive_read_new();
    archive_read_support_filter_all(a);
    archive_read_support_format_all(a);
    if (pass) archive_read_add_passphrase(a, pass);
    if (archive_read_open_memory(a, buf, used) != ARCHIVE_OK) return fail(a, "read_open_memory", ctx);
    struct archive_entry *e;
    int i = 0, r;
    while ((r = archive_read_next_header(a, &e)) == ARCHIVE_OK) {
        if (i >= 3) { printf("FAIL: %s: extra entry %s\n", ctx, archive_entry_pathname(e)); return 0; }
        if (strcmp(archive_entry_pathname(e), items[i].name) != 0) {
            printf("FAIL: %s: entry %d is %s, wrote %s\n", ctx, i, archive_entry_pathname(e), items[i].name);
            return 0;
        }
        size_t got = 0;
        la_ssize_t n;
        while ((n = archive_read_data(a, data + got, sizeof data - got)) > 0) got += (size_t)n;
        if (n < 0) return fail(a, "read_data", ctx);
        if (got != items[i].len || memcmp(data, items[i].data, got) != 0) {
            printf("FAIL: %s: %s: %zu bytes read back, %zu written, or different bytes\n", ctx, items[i].name, got, items[i].len);
            return 0;
        }
        i++;
    }
    if (r != ARCHIVE_EOF) return fail(a, "read_next_header", ctx);
    if (i != 3) { printf("FAIL: %s: %d entries read, 3 written\n", ctx, i); return 0; }
    int fmt = archive_format(a) & ARCHIVE_FORMAT_BASE_MASK, flt = archive_filter_code(a, 0);
    if (fmt != (want_format & ARCHIVE_FORMAT_BASE_MASK) || flt != want_filter) {
        printf("FAIL: %s: read as format %s (0x%x) filter %s (%d), wanted 0x%x / %d\n", ctx,
               archive_format_name(a), fmt, archive_filter_name(a, 0), flt, want_format, want_filter);
        return 0;
    }
    printf("%s: %zu bytes, read back as %s + %s, 3 entries match\n", ctx, used,
           archive_format_name(a), archive_filter_name(a, 0));
    archive_read_free(a);
    return 1;
}

static int roundtrip(const char *ctx, int format, int filter, const char *opts, const char *pass, char *buf) {
    size_t used = 0;
    return write_archive(ctx, format, filter, opts, pass, buf, &used)
        && read_back(ctx, format, filter, pass, buf, used);
}

/* an encrypted zip read without the passphrase must fail to give data */
static int aes_needs_pass(char *buf) {
    size_t used = 0;
    if (!write_archive("zip aes256 (no pass)", ARCHIVE_FORMAT_ZIP, ARCHIVE_FILTER_NONE,
                       "zip:encryption=aes256", "s3cret", buf, &used)) return 0;
    int plain = 0;
    for (size_t i = 0; i + 17 <= used; i++)
        if (memcmp(buf + i, "hello, libarchive", 17) == 0) { plain = 1; break; }
    if (plain) {
        printf("FAIL: zip aes256: plain text in the encrypted archive\n");
        return 0;
    }
    struct archive *a = archive_read_new();
    archive_read_support_format_all(a);
    archive_read_add_passphrase(a, "wrong");
    char tmp[64];
    struct archive_entry *e;
    int ok = archive_read_open_memory(a, buf, used) == ARCHIVE_OK
          && archive_read_next_header(a, &e) == ARCHIVE_OK
          && archive_read_data(a, tmp, sizeof tmp) < 0;
    archive_read_free(a);
    printf("zip aes256: %zu bytes, no plain text, wrong passphrase refused: %s\n", used, ok ? "yes" : "no");
    return ok;
}

/* mtree with md5, sha1, sha256, rmd160 and sha512 digests (libarchive's
   digests, through OpenSSL; Windows CryptoAPI has no RIPEMD-160), compared
   with the digests of "hello, libarchive\n" (md5sum, sha*sum, openssl dgst
   -rmd160) */
static int mtree_digests(char *buf) {
    size_t used = 0;
#ifdef __APPLE__
    const char *opts = "md5,sha1,sha256,sha512";
#else
    const char *opts = "md5,sha1,sha256,rmd160,sha512";
#endif
    static const char *want[] = {
        "md5digest=d7d82a246ee3b15a2c60c1b120e136c6",
        "sha1digest=eaa6284f4a8e1cb07f822d28a590d0e5890a0a3a",
        "sha256digest=278e15218b9be475464b2d004865b44d6ee26829ce3ff40db748f218e4ebc1f3",
#ifndef __APPLE__
        "rmd160digest=2abe1274b5ffb570193f8c4116f36d54c34be06b",
#endif
        "sha512digest=0df6c12f2c1855b992a70c1844351b2b5ebdd1e14e7678761bfe4e830f5a887f"
        "0af19769d108e021a22c253ca74005947a2cf4cd899bd4cd1272f6303dfbe0d5",
    };
    if (!write_archive("mtree", ARCHIVE_FORMAT_MTREE, ARCHIVE_FILTER_NONE,
                       opts, NULL, buf, &used)) return 0;
    buf[used] = '\0';
    const char *line = strstr(buf, "hello.txt");
    const char *eol = line ? strchr(line, '\n') : NULL;
    if (!line || !eol) { printf("FAIL: mtree: no hello.txt line:\n%s\n", buf); return 0; }
    for (size_t k = 0; k < sizeof want / sizeof want[0]; k++) {
        const char *p = strstr(line, want[k]);
        if (!p || p > eol) { printf("FAIL: mtree: %s not on the hello.txt line:\n%.*s\n", want[k], (int)(eol - line), line); return 0; }
    }
    printf("mtree: %s of hello.txt match\n", opts);
    return 1;
}

/* iconv (zig-libiconv): a hand-made ustar whose file name is the ARMSCII-8
   bytes B2 B3 ("\u0531\u0561", Armenian capital and small ayb) plus
   ".txt", read with hdrcharset=ARMSCII-8. libarchive's charset table has
   no Windows code page for ARMSCII-8 (make_codepage_from_charset gives -1,
   IsValidCodePage fails), so on Windows the conversion goes through
   iconv_open("UTF-8", "ARMSCII-8") (archive_string.c, cd_w); without
   iconv set_options fails. Mapping checked with GNU iconv:
   printf '\xb2\xb3' | iconv -f ARMSCII-8 -t UTF-8 -> d4 b1 d5 a1. */
static int iconv_armscii8(void) {
    static unsigned char t[2048];
    memset(t, 0, sizeof t);
    memcpy(t, "\xb2\xb3.txt", 6);
    memcpy(t + 100, "0000644", 7);
    memcpy(t + 108, "0000000", 7);
    memcpy(t + 116, "0000000", 7);
    memcpy(t + 124, "00000000001", 11);
    memcpy(t + 136, "14524652000", 11);
    t[156] = '0';
    memcpy(t + 257, "ustar", 6);
    memcpy(t + 263, "00", 2);
    memset(t + 148, ' ', 8);
    unsigned sum = 0;
    for (int i = 0; i < 512; i++) sum += t[i];
    snprintf((char *)t + 148, 8, "%06o", sum);
    t[512] = 'x';
    struct archive *a = archive_read_new();
    archive_read_support_format_tar(a);
    if (archive_read_set_options(a, "tar:hdrcharset=ARMSCII-8") != ARCHIVE_OK)
        return fail(a, "set_options hdrcharset=ARMSCII-8", "iconv");
    if (archive_read_open_memory(a, t, sizeof t) != ARCHIVE_OK) return fail(a, "read_open_memory", "iconv");
    struct archive_entry *e;
    int r = archive_read_next_header(a, &e);
    if (r != ARCHIVE_OK) return fail(a, "read_next_header", "iconv");
    const char *u = archive_entry_pathname_utf8(e);
    const char *want = "\xd4\xb1\xd5\xa1.txt";
    if (!u || strcmp(u, want) != 0) {
        printf("FAIL: iconv: ARMSCII-8 name read back as");
        for (const char *p = u ? u : ""; *p; p++) printf(" %02x", (unsigned char)*p);
        printf(", wanted d4 b1 d5 a1 2e 74 78 74\n");
        return 0;
    }
    char c = 0;
    if (archive_read_data(a, &c, 1) != 1 || c != 'x') return fail(a, "read_data", "iconv");
    printf("iconv: ARMSCII-8 file name read back as UTF-8 d4 b1 d5 a1 .txt\n");
    archive_read_free(a);
    return 1;
}

int main(void) {
#ifndef _WIN32
    /* non-Windows: libarchive converts names to the locale's charset;
       Windows converts to UTF-16/UTF-8 directly (archive_string.c) */
    /* a UTF-8 locale: C.UTF-8 (glibc 2.35+, musl, macOS), else the
       common named ones */
    const char *locs[] = { "C.UTF-8", "en_US.UTF-8", "UTF-8" };
    const char *loc = NULL;
    for (size_t i = 0; i < sizeof locs / sizeof locs[0] && !loc; i++)
        loc = setlocale(LC_CTYPE, locs[i]);
    printf("LC_CTYPE: %s\n", loc ? loc : "(no UTF-8 locale)");
#endif
    printf("%s\n", archive_version_details());
    printf("archive_version_number %d, header %d\n", archive_version_number(), ARCHIVE_VERSION_NUMBER);
    if (archive_version_number() != ARCHIVE_VERSION_NUMBER) { printf("FAIL: library is not the header's version\n"); return 1; }
    const char *d = archive_version_details();
#ifdef _WIN32
    const char *need[] = { " zlib/", " liblzma/", " bz2lib/", " liblz4/", " libzstd/", " libxml2/", " cng/" };
#elif defined(__APPLE__)
    const char *need[] = { " zlib/", " liblzma/", " bz2lib/", " liblz4/", " libzstd/", " libxml2/", " CommonCrypto/" };
#else
    const char *need[] = { " zlib/", " liblzma/", " bz2lib/", " liblz4/", " libzstd/", " libxml2/", " openssl/" };
#endif
    for (size_t i = 0; i < sizeof need / sizeof need[0]; i++)
        if (!strstr(d, need[i])) { printf("FAIL: %s missing from archive_version_details\n", need[i]); return 1; }
    printf("openssl (digests; AES on linux): %s\n", archive_openssl_version() ? archive_openssl_version() : "(none)");
#ifndef __APPLE__
    if (!archive_openssl_version()) { printf("FAIL: not built with OpenSSL\n"); return 1; }
#endif

    init_items();
    char *buf = malloc(BUFSZ + 1);
    if (!buf) { printf("FAIL: malloc\n"); return 1; }
    int ok = roundtrip("tar.gz", ARCHIVE_FORMAT_TAR_PAX_RESTRICTED, ARCHIVE_FILTER_GZIP, NULL, NULL, buf)
        && roundtrip("tar.bz2", ARCHIVE_FORMAT_TAR_PAX_RESTRICTED, ARCHIVE_FILTER_BZIP2, NULL, NULL, buf)
        && roundtrip("tar.xz", ARCHIVE_FORMAT_TAR_PAX_RESTRICTED, ARCHIVE_FILTER_XZ, NULL, NULL, buf)
        && roundtrip("tar.lz4", ARCHIVE_FORMAT_TAR_PAX_RESTRICTED, ARCHIVE_FILTER_LZ4, NULL, NULL, buf)
        && roundtrip("tar.zst", ARCHIVE_FORMAT_TAR_PAX_RESTRICTED, ARCHIVE_FILTER_ZSTD, NULL, NULL, buf)
        && roundtrip("zip", ARCHIVE_FORMAT_ZIP, ARCHIVE_FILTER_NONE, "zip:compression=deflate", NULL, buf)
        && roundtrip("zip aes256", ARCHIVE_FORMAT_ZIP, ARCHIVE_FILTER_NONE, "zip:encryption=aes256", "s3cret", buf)
        && aes_needs_pass(buf)
        && roundtrip("xar", ARCHIVE_FORMAT_XAR, ARCHIVE_FILTER_NONE, NULL, NULL, buf)
        && roundtrip("7zip", ARCHIVE_FORMAT_7ZIP, ARCHIVE_FILTER_NONE, "7zip:compression=lzma2", NULL, buf)
        && mtree_digests(buf)
        && iconv_armscii8();
    free(buf);
    if (!ok) return 1;
    printf("OK\n");
    return 0;
}
