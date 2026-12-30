/* zig-oniguruma smoke test: a UTF-8 pattern with a named group finds its
   match in a UTF-8 subject at the right byte offsets, \p{Greek} matches a
   Greek letter, and a case-insensitive pattern matches across case;
   prints OK. */
#include <stdio.h>
#include <string.h>
#include <oniguruma.h>

/* search pattern in subject; returns the match start (bytes) or a
   negative value, and the region's group 1 span */
static int search(const char *pat, const char *subj, OnigOptionType opt,
                  int *g1s, int *g1e) {
    regex_t *re;
    OnigErrorInfo einfo;
    const UChar *p = (const UChar *)pat, *s = (const UChar *)subj;
    int r = onig_new(&re, p, p + strlen(pat), opt, ONIG_ENCODING_UTF8,
                     ONIG_SYNTAX_DEFAULT, &einfo);
    if (r != ONIG_NORMAL) {
        UChar msg[ONIG_MAX_ERROR_MESSAGE_LEN];
        onig_error_code_to_str(msg, r, &einfo);
        printf("FAIL: onig_new(%s): %s\n", pat, msg);
        return -1000;
    }
    OnigRegion *rg = onig_region_new();
    const UChar *end = s + strlen(subj);
    r = onig_search(re, s, end, s, end, rg, ONIG_OPTION_NONE);
    if (r >= 0 && rg->num_regs > 1) { *g1s = rg->beg[1]; *g1e = rg->end[1]; }
    onig_region_free(rg, 1);
    onig_free(re);
    return r;
}

int main(void) {
    int bad = 0, s = -1, e = -1;
    OnigEncoding use[] = { ONIG_ENCODING_UTF8 };
    onig_initialize(use, 1);
    printf("oniguruma %s\n", onig_version());

    /* "Gr\u00fc\u00dfe, Welt": the group captures "Welt" at bytes 9..13 */
    int r = search("(?<w>W\\w+)", "Gr\xc3\xbc\xc3\x9f" "e, Welt", ONIG_OPTION_NONE, &s, &e);
    if (r != 9 || s != 9 || e != 13) { printf("FAIL: named group: %d [%d,%d)\n", r, s, e); bad++; }
    else printf("named group: [%d,%d)\n", s, e);

    /* \p{Greek}+ finds "\u03b1\u03b2\u03b3" after "abc " */
    s = e = -1;
    r = search("(\\p{Greek}+)", "abc \xce\xb1\xce\xb2\xce\xb3", ONIG_OPTION_NONE, &s, &e);
    if (r != 4 || e - s != 6) { printf("FAIL: \\p{Greek}: %d [%d,%d)\n", r, s, e); bad++; }
    else printf("\\p{Greek}: [%d,%d)\n", s, e);

    /* case-insensitive: "STRASSE" matches "stra\u00dfe" (multi-char fold) */
    s = e = -1;
    r = search("(stra\xc3\x9f" "e)", "STRASSE", ONIG_OPTION_IGNORECASE, &s, &e);
    if (r != 0) { printf("FAIL: case fold: %d\n", r); bad++; }
    else printf("case fold: [%d,%d)\n", s, e);

    onig_end();
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
