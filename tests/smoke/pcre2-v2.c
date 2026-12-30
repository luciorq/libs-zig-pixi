/* zig-pcre2 smoke test (build 2 and later, JIT on; slice7 D191): the
   library version against the header, JIT and Unicode reported on, the 8-,
   16- and 32-bit libraries each compile a Unicode pattern and match it
   (one capture group), the same 8-bit pattern JIT-compiled and matched
   through pcre2_jit_match (executable memory: MAP_JIT on Apple arm64,
   VirtualAlloc on Windows), and the POSIX wrapper (pcre2_regcomp/regexec).
   PCRE2_CODE_UNIT_WIDTH 0 exposes the _8, _16 and _32 names at once.
   tests/smoke/pcre2.c is its predecessor (JIT off, build 1). Prints OK. */
#define PCRE2_CODE_UNIT_WIDTH 0
#include <stdio.h>
#include <string.h>
#include <pcre2.h>
#include <pcre2posix.h>

#define WANT_VERSION_PREFIX(maj, min) #maj "." #min
#define VERSION_PREFIX(maj, min) WANT_VERSION_PREFIX(maj, min)

int main(void) {
    char ver[64];
    pcre2_config_8(PCRE2_CONFIG_VERSION, ver);
    const char *want = VERSION_PREFIX(PCRE2_MAJOR, PCRE2_MINOR);
    printf("pcre2 %s (header %s)\n", ver, want);
    if (strncmp(ver, want, strlen(want)) != 0) {
        printf("FAIL: library %s, header %s\n", ver, want);
        return 1;
    }
    uint32_t jit = 0, uni = 0;
    char jit_target[64] = "";
    pcre2_config_8(PCRE2_CONFIG_JIT, &jit);
    pcre2_config_8(PCRE2_CONFIG_UNICODE, &uni);
    pcre2_config_8(PCRE2_CONFIG_JITTARGET, jit_target);
    printf("jit %u (%s) unicode %u\n", jit, jit_target, uni);
    if (jit != 1 || uni != 1) { printf("FAIL: want jit 1, unicode 1\n"); return 1; }

    int err; PCRE2_SIZE off;
    /* 8-bit: "caf\u00e9 (\d+)" in UTF-8 */
    pcre2_code_8 *c8 = pcre2_compile_8((PCRE2_SPTR8)"caf\xc3\xa9 (\\d+)", PCRE2_ZERO_TERMINATED, PCRE2_UTF | PCRE2_UCP, &err, &off, NULL);
    if (!c8) { printf("FAIL: pcre2_compile_8 error %d\n", err); return 1; }
    pcre2_match_data_8 *m8 = pcre2_match_data_create_from_pattern_8(c8, NULL);
    const char *s8 = "un caf\xc3\xa9 42 ici";
    int rc = pcre2_match_8(c8, (PCRE2_SPTR8)s8, strlen(s8), 0, 0, m8, NULL);
    PCRE2_SIZE *ov = pcre2_get_ovector_pointer_8(m8);
    if (rc != 2 || ov[2] != 9 || ov[3] != 11) { printf("FAIL: pcre2_match_8 rc %d\n", rc); return 1; }
    printf("8-bit: match ok\n");
    /* the same pattern through the JIT: compiled to machine code, run by
       pcre2_jit_match (no interpreter fallback) */
    rc = pcre2_jit_compile_8(c8, PCRE2_JIT_COMPLETE);
    if (rc != 0) { printf("FAIL: pcre2_jit_compile_8 rc %d\n", rc); return 1; }
    size_t jit_size = 0;
    pcre2_pattern_info_8(c8, PCRE2_INFO_JITSIZE, &jit_size);
    rc = pcre2_jit_match_8(c8, (PCRE2_SPTR8)s8, strlen(s8), 0, 0, m8, NULL);
    ov = pcre2_get_ovector_pointer_8(m8);
    if (jit_size == 0 || rc != 2 || ov[2] != 9 || ov[3] != 11) { printf("FAIL: pcre2_jit_match_8 rc %d, jit size %lu\n", rc, (unsigned long)jit_size); return 1; }
    pcre2_match_data_free_8(m8); pcre2_code_free_8(c8);
    printf("8-bit JIT: %lu bytes of machine code, match ok\n", (unsigned long)jit_size);

    /* 16-bit and 32-bit: "\x{e9}+" against "a\u00e9\u00e9b" */
    PCRE2_UCHAR16 p16[] = {'\\','x','{','e','9','}','+',0};
    PCRE2_UCHAR16 s16[] = {'a',0xe9,0xe9,'b',0};
    pcre2_code_16 *c16 = pcre2_compile_16(p16, PCRE2_ZERO_TERMINATED, PCRE2_UTF, &err, &off, NULL);
    if (!c16) { printf("FAIL: pcre2_compile_16 error %d\n", err); return 1; }
    pcre2_match_data_16 *m16 = pcre2_match_data_create_from_pattern_16(c16, NULL);
    rc = pcre2_match_16(c16, s16, 4, 0, 0, m16, NULL);
    PCRE2_SIZE *ov16 = pcre2_get_ovector_pointer_16(m16);
    if (rc != 1 || ov16[0] != 1 || ov16[1] != 3) { printf("FAIL: pcre2_match_16 rc %d\n", rc); return 1; }
    pcre2_match_data_free_16(m16); pcre2_code_free_16(c16);
    printf("16-bit: match ok\n");

    PCRE2_UCHAR32 p32[] = {'\\','x','{','1','f','6','0','0','}',0};
    PCRE2_UCHAR32 s32[] = {'h','i',0x1f600,0};
    pcre2_code_32 *c32 = pcre2_compile_32(p32, PCRE2_ZERO_TERMINATED, PCRE2_UTF, &err, &off, NULL);
    if (!c32) { printf("FAIL: pcre2_compile_32 error %d\n", err); return 1; }
    pcre2_match_data_32 *m32 = pcre2_match_data_create_from_pattern_32(c32, NULL);
    rc = pcre2_match_32(c32, s32, 3, 0, 0, m32, NULL);
    PCRE2_SIZE *ov32 = pcre2_get_ovector_pointer_32(m32);
    if (rc != 1 || ov32[0] != 2) { printf("FAIL: pcre2_match_32 rc %d\n", rc); return 1; }
    pcre2_match_data_free_32(m32); pcre2_code_free_32(c32);
    printf("32-bit: match ok\n");

    /* POSIX wrapper */
    regex_t re; regmatch_t pm[2];
    if (regcomp(&re, "([a-z]+)@example\\.org", REG_EXTENDED) != 0) { printf("FAIL: regcomp\n"); return 1; }
    rc = regexec(&re, "mail bob@example.org now", 2, pm, 0);
    if (rc != 0 || pm[1].rm_so != 5 || pm[1].rm_eo != 8) { printf("FAIL: regexec rc %d\n", rc); return 1; }
    regfree(&re);
    printf("posix: match ok\n");
    printf("OK\n");
    return 0;
}
