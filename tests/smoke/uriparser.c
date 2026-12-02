/* zig-uriparser smoke test: parse a URI into its parts, normalize it,
   resolve a relative reference against it; prints OK. */
#include <stdio.h>
#include <string.h>
#include <uriparser/Uri.h>

static int part_is(const UriTextRangeA *r, const char *want) {
    size_t n = (size_t)(r->afterLast - r->first);
    return r->first && n == strlen(want) && memcmp(r->first, want, n) == 0;
}

int main(void) {
    int ok = 1;
    UriUriA uri, rel, abs;
    const char *err = NULL;
    if (uriParseSingleUriA(&uri, "HTTP://user@Example.COM:8080/a/./b/../c?q=1#f", &err) != URI_SUCCESS) {
        printf("FAIL: uriParseSingleUriA\n");
        return 1;
    }
    if (!part_is(&uri.hostText, "Example.COM") || !part_is(&uri.portText, "8080")
        || !part_is(&uri.query, "q=1") || !part_is(&uri.fragment, "f")) {
        printf("FAIL: parsed parts\n");
        ok = 0;
    }
    if (uriNormalizeSyntaxA(&uri) != URI_SUCCESS) { printf("FAIL: uriNormalizeSyntaxA\n"); ok = 0; }
    char text[256];
    if (uriToStringA(text, &uri, (int)sizeof text, NULL) != URI_SUCCESS
        || strcmp(text, "http://user@example.com:8080/a/c?q=1#f") != 0) {
        printf("FAIL: normalized %s\n", text);
        ok = 0;
    }
    if (uriParseSingleUriA(&rel, "../d/e.txt", &err) != URI_SUCCESS
        || uriAddBaseUriA(&abs, &rel, &uri) != URI_SUCCESS
        || uriToStringA(text, &abs, (int)sizeof text, NULL) != URI_SUCCESS
        || strcmp(text, "http://user@example.com:8080/d/e.txt") != 0) {
        printf("FAIL: resolved %s\n", text);
        ok = 0;
    } else {
        uriFreeUriMembersA(&abs);
    }
    uriFreeUriMembersA(&rel);
    uriFreeUriMembersA(&uri);
    if (ok) printf("OK\n");
    return ok ? 0 : 1;
}
