/* zig-jq smoke test: libjq compiles and runs filters on parsed JSON: a
   select() with test() and a sub() with a named capture (both on
   Oniguruma), arithmetic, and a 24-digit integer literal that decNumber
   keeps as written; prints OK. */
#include <stdio.h>
#include <string.h>
#include <jq.h>
#include <jv.h>

/* the first output of filter on input (JSON text), dumped compact, into
   buf; 0 on success */
static int run(const char *filter, const char *input, char *buf, size_t n) {
    jq_state *jq = jq_init();
    if (!jq) { printf("FAIL: jq_init\n"); return 1; }
    if (!jq_compile(jq, filter)) { printf("FAIL: compile %s\n", filter); jq_teardown(&jq); return 1; }
    jv in = jv_parse(input);
    if (!jv_is_valid(in)) { printf("FAIL: parse %s\n", input); jv_free(in); jq_teardown(&jq); return 1; }
    jq_start(jq, in, 0);
    jv out = jq_next(jq);
    int rc = 1;
    if (jv_is_valid(out)) {
        jv s = jv_dump_string(out, 0);
        snprintf(buf, n, "%s", jv_string_value(s));
        jv_free(s);
        rc = 0;
    } else {
        printf("FAIL: no output from %s\n", filter);
        jv_free(out);
    }
    jq_teardown(&jq);
    return rc;
}

static int check(const char *filter, const char *input, const char *want) {
    char got[256];
    if (run(filter, input, got, sizeof got)) return 1;
    if (strcmp(got, want) != 0) { printf("FAIL: %s: %s, want %s\n", filter, got, want); return 1; }
    printf("%s -> %s\n", filter, got);
    return 0;
}

int main(void) {
    int bad = 0;
    bad += check("[.[] | select(test(\"^b+$\"))]", "[\"a\",\"bbb\",\"c\"]", "[\"bbb\"]");
    bad += check("sub(\"(?<x>b+)\"; \"[\\(.x)]\")", "\"abbc\"", "\"a[bb]c\"");
    bad += check(".a + .b * 2", "{\"a\":1,\"b\":20}", "41");
    bad += check(".", "100000000000000000000001", "100000000000000000000001");
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
