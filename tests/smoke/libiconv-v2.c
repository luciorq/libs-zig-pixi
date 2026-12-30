/* zig-libiconv smoke test, v2 (slice8 D243: libiconv 1.18 with
   --enable-extra-encodings; tests/smoke/libiconv.c stays unchanged, the
   published 1.17 packages carry it):
   1. as libiconv.c: ISO-8859-1, SHIFT_JIS and EUC-JP to UTF-8 through
      iconv_open/iconv, checked byte for byte; an invalid SHIFT_JIS
      sequence is reported as EILSEQ; the header against the library;
   2. the extra encodings: CP437 0x81 is U+00FC, IBM037 (EBCDIC) 0xC1 is
      'A', CP852 0x82 is U+00E9; UTF-8-MAC turns NFC e-acute (U+00E9)
      into e + U+0301 (NFD) and back;
   3. iconvlist() (what R's iconvlist() reads) names ICONVLIST_NAMES
      encodings, the count of the build with the extra encodings.
   Prints OK. */
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <iconv.h>

static int convert_to(const char *to, const char *from, const char *in, size_t in_len, const char *want, size_t want_len) {
    iconv_t cd = iconv_open(to, from);
    if (cd == (iconv_t)-1) {
        printf("FAIL: iconv_open(%s, %s): errno %d\n", to, from, errno);
        return 1;
    }
    char out[64];
    char *ip = (char *)in, *op = out;
    size_t il = in_len, ol = sizeof out;
    size_t r = iconv(cd, &ip, &il, &op, &ol);
    iconv_close(cd);
    size_t n = sizeof out - ol;
    if (r == (size_t)-1 || il != 0 || n != want_len || memcmp(out, want, want_len) != 0) {
        printf("FAIL: %s -> %s: %lu bytes out, %lu left\n", from, to, (unsigned long)n, (unsigned long)il);
        return 1;
    }
    printf("%s -> %s: %lu -> %lu bytes\n", from, to, (unsigned long)in_len, (unsigned long)n);
    return 0;
}

static int convert(const char *from, const char *in, size_t in_len, const char *want, size_t want_len) {
    return convert_to("UTF-8", from, in, in_len, want, want_len);
}

/* the count of libiconv 1.18 with --enable-extra-encodings (670, as
   conda-forge's on linux and Windows) and UTF-8-MAC (+2: UTF-8-MAC,
   UTF8-MAC), as conda-forge's macOS build and R's iconvlist() there */
#define ICONVLIST_NAMES 672

static int count_names(unsigned int namescount, const char *const *names, void *data) {
    (void)names;
    *(unsigned long *)data += namescount;
    return 0;
}

int main(void) {
    /* "caf\u00e9 \u00fcber" */
    static const char latin1[] = "caf\xe9 \xfc" "ber";
    static const char latin1_utf8[] = "caf\xc3\xa9 \xc3\xbc" "ber";
    /* Japanese "nihongo" (U+65E5 U+672C U+8A9E) */
    static const char sjis[] = "\x93\xfa\x96\x7b\x8c\xea";
    static const char eucjp[] = "\xc6\xfc\xcb\xdc\xb8\xec";
    static const char ja_utf8[] = "\xe6\x97\xa5\xe6\x9c\xac\xe8\xaa\x9e";

    int fails = 0;
    fails += convert("ISO-8859-1", latin1, sizeof latin1 - 1, latin1_utf8, sizeof latin1_utf8 - 1);
    fails += convert("SHIFT_JIS", sjis, sizeof sjis - 1, ja_utf8, sizeof ja_utf8 - 1);
    fails += convert("EUC-JP", eucjp, sizeof eucjp - 1, ja_utf8, sizeof ja_utf8 - 1);
    /* the extra encodings (--enable-extra-encodings) */
    fails += convert("CP437", "\x81", 1, "\xc3\xbc", 2);
    fails += convert("IBM037", "\xc1", 1, "A", 1);
    fails += convert("CP852", "\x82", 1, "\xc3\xa9", 2);
    /* UTF-8-MAC to UTF-8 composes again: e + U+0301 is U+00E9 */
    fails += convert("UTF-8-MAC", "e\xcc\x81", 3, "\xc3\xa9", 2);
    /* and the other way: UTF-8 "caf\u00e9" to UTF-8-MAC decomposes (the first
       1.18 build encoded garbage here, slice8 S8-F26) */
    fails += convert_to("UTF-8-MAC", "UTF-8", "caf\xc3\xa9", 5, "cafe\xcc\x81", 6);
    if (fails) return 1;

    /* 0x81 0x20: a lead byte without a valid trail byte */
    iconv_t cd = iconv_open("UTF-8", "SHIFT_JIS");
    char bad[] = "\x81\x20", out[16];
    char *ip = bad, *op = out;
    size_t il = 2, ol = sizeof out;
    errno = 0;
    size_t r = iconv(cd, &ip, &il, &op, &ol);
    iconv_close(cd);
    if (r != (size_t)-1 || errno != EILSEQ) {
        printf("FAIL: invalid SHIFT_JIS not reported as EILSEQ (errno %d)\n", errno);
        return 1;
    }
    printf("libiconv %d.%d\n", _libiconv_version >> 8, _libiconv_version & 0xff);
    if (_libiconv_version != _LIBICONV_VERSION) {
        printf("FAIL: library %#x, header %#x\n", _libiconv_version, _LIBICONV_VERSION);
        return 1;
    }
    /* every name iconvlist() reports, aliases included (R's iconvlist()
       collects the same callback's names) */
    unsigned long names = 0;
    iconvlist(count_names, &names);
    printf("iconvlist: %lu names\n", names);
    if (names != ICONVLIST_NAMES) {
        printf("FAIL: iconvlist names %lu, want %d\n", names, ICONVLIST_NAMES);
        return 1;
    }
    puts("OK");
    return 0;
}
