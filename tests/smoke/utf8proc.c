/* zig-utf8proc smoke test: NFC and NFKC_Casefold, a category, a grapheme
   break, and the version against the header; prints OK. Built with
   libutf8proc.pc's -DUTF8PROC_STATIC (no dllimport). */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <utf8proc.h>

int main(void) {
    /* "e" + COMBINING ACUTE ACCENT composes to U+00E9 */
    const utf8proc_uint8_t decomposed[] = "Caf\x65\xcc\x81";
    utf8proc_uint8_t *nfc = utf8proc_NFC(decomposed);
    if (nfc == NULL || strcmp((const char *)nfc, "Caf\xc3\xa9") != 0) {
        puts("FAIL: utf8proc_NFC");
        return 1;
    }
    free(nfc);

    /* U+FB01 LATIN SMALL LIGATURE FI and "STRASSE" fold to "fi" and "strasse" */
    const utf8proc_uint8_t mixed[] = "\xef\xac\x81 STRASSE";
    utf8proc_uint8_t *folded = utf8proc_NFKC_Casefold(mixed);
    if (folded == NULL || strcmp((const char *)folded, "fi strasse") != 0) {
        printf("FAIL: utf8proc_NFKC_Casefold gave '%s'\n", folded ? (const char *)folded : "(null)");
        return 1;
    }
    free(folded);

    if (utf8proc_category(0x00E9) != UTF8PROC_CATEGORY_LL || utf8proc_toupper(0x00E9) != 0x00C9) {
        puts("FAIL: category or toupper of U+00E9");
        return 1;
    }
    utf8proc_int32_t state = 0;
    if (utf8proc_grapheme_break_stateful('e', 0x0301, &state)) {
        puts("FAIL: a grapheme break before a combining mark");
        return 1;
    }

    char header[32];
    snprintf(header, sizeof header, "%d.%d.%d", UTF8PROC_VERSION_MAJOR, UTF8PROC_VERSION_MINOR,
             UTF8PROC_VERSION_PATCH);
    if (strcmp(utf8proc_version(), header) != 0) {
        printf("FAIL: library %s, header %s\n", utf8proc_version(), header);
        return 1;
    }
    printf("utf8proc %s (Unicode %s)\n", utf8proc_version(), utf8proc_unicode_version());
    puts("OK");
    return 0;
}
