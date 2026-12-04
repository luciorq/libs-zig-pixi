/* fontconfig smoke (zig-fontconfig): runs on Windows only (pkgtest links
 * it everywhere and runs it on Windows of the same arch). With
 * FONTCONFIG_FILE and FONTCONFIG_PATH unset and no fonts.conf next to the
 * executable, FcInit takes the compiled-in fallback config (slice5 S5-F3,
 * D152): fonts in %WINDIR%\Fonts and the per-user font folder, cache in
 * %LOCALAPPDATA%\fontconfig\cache, generic families bound to the Windows
 * core fonts. Checks: the version; FcInit with no "Fontconfig error" on
 * stderr (fd 2 goes to a temp file from FcInit to FcFini; its lines are
 * printed as "stderr: ..." after the marker below); the config's font and
 * cache directories; then FcConfigSubstitute + FcDefaultSubstitute +
 * FcFontMatch for "Arial", "sans-serif" and "sans" (Arial), "serif"
 * (Times New Roman), "monospace" and "mono" (Courier New), each a file in
 * %WINDIR%\Fonts. No network. Prints OK on success. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <fcntl.h>
#include <io.h>
#include <sys/stat.h>
#include <fontconfig/fontconfig.h>
#include <windows.h>

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); fails++; } } while (0)

/* case-insensitive prefix test with / and \ treated as equal */
static int under(const char *path, const char *dir) {
    size_t n = strlen(dir);
    if (n == 0 || strlen(path) <= n) return 0;
    for (size_t i = 0; i < n; i++) {
        char a = path[i] == '/' ? '\\' : (char)tolower((unsigned char)path[i]);
        char b = dir[i] == '/' ? '\\' : (char)tolower((unsigned char)dir[i]);
        if (a != b) return 0;
    }
    return path[n] == '\\' || path[n] == '/';
}

static void print_list(const char *what, FcStrList *l) {
    FcChar8 *s;
    int n = 0;
    if (!l) { printf("%s: (none)\n", what); return; }
    while ((s = FcStrListNext(l)) != NULL) { printf("%s: %s\n", what, (const char *)s); n++; }
    if (n == 0) printf("%s: (none)\n", what);
    FcStrListDone(l);
}

/* match <name>: the best font's family must be <want>, its file in <dir> */
static void match(FcConfig *cfg, const char *name, const char *want, const char *dir) {
    FcPattern *pat = FcNameParse((const FcChar8 *)name);
    FcResult res = FcResultNoMatch;
    FcPattern *m;
    FcChar8 *fam = NULL, *file = NULL;
    CHECK(pat != NULL, "FcNameParse(%s)", name);
    if (!pat) return;
    CHECK(FcConfigSubstitute(cfg, pat, FcMatchPattern), "FcConfigSubstitute(%s)", name);
    FcDefaultSubstitute(pat);
    m = FcFontMatch(cfg, pat, &res);
    CHECK(m != NULL && res == FcResultMatch, "FcFontMatch(%s): result %d", name, (int)res);
    if (m) {
        FcPatternGetString(m, FC_FAMILY, 0, &fam);
        FcPatternGetString(m, FC_FILE, 0, &file);
        printf("match %-10s -> family \"%s\", file %s\n", name,
               fam ? (const char *)fam : "(none)", file ? (const char *)file : "(none)");
        CHECK(fam && strcmp((const char *)fam, want) == 0, "%s: family \"%s\", expected \"%s\"",
              name, fam ? (const char *)fam : "(none)", want);
        CHECK(file && under((const char *)file, dir), "%s: file not in %s", name, dir);
        FcPatternDestroy(m);
    }
    FcPatternDestroy(pat);
}

int main(void) {
    char windir[MAX_PATH] = "", fontdir[MAX_PATH + 8] = "";
    char tmpdir[MAX_PATH] = "", errpath[MAX_PATH + 64] = "";
    int saved = -1, errfd = -1;
    FcConfig *cfg;
    FcFontSet *fs;

    setvbuf(stdout, NULL, _IONBF, 0);
    printf("fontconfig %d (header %d.%d.%d)\n", FcGetVersion(), FC_MAJOR, FC_MINOR, FC_REVISION);
    CHECK(FcGetVersion() == FC_VERSION, "FcGetVersion %d != FC_VERSION %d", FcGetVersion(), FC_VERSION);
    printf("FONTCONFIG_FILE=%s FONTCONFIG_PATH=%s\n",
           getenv("FONTCONFIG_FILE") ? getenv("FONTCONFIG_FILE") : "(unset)",
           getenv("FONTCONFIG_PATH") ? getenv("FONTCONFIG_PATH") : "(unset)");

    GetSystemWindowsDirectoryA(windir, sizeof windir);
    snprintf(fontdir, sizeof fontdir, "%s\\Fonts", windir);
    printf("windows font dir: %s\n", fontdir);

    /* stderr (fd 2) into a temp file while fontconfig runs */
    GetTempPathA(sizeof tmpdir, tmpdir);
    snprintf(errpath, sizeof errpath, "%sfc-smoke-stderr-%lu.txt", tmpdir, (unsigned long)GetCurrentProcessId());
    fflush(stderr);
    errfd = _open(errpath, _O_CREAT | _O_TRUNC | _O_RDWR | _O_BINARY, _S_IREAD | _S_IWRITE);
    if (errfd >= 0) { saved = _dup(2); _dup2(errfd, 2); }
    else printf("note: stderr not captured (%s)\n", errpath);

    CHECK(FcInit(), "FcInit");
    cfg = FcConfigGetCurrent();
    CHECK(cfg != NULL, "FcConfigGetCurrent");
    if (cfg) {
        print_list("config file", FcConfigGetConfigFiles(cfg));
        print_list("font dir", FcConfigGetFontDirs(cfg));
        print_list("cache dir", FcConfigGetCacheDirs(cfg));
        fs = FcConfigGetFonts(cfg, FcSetSystem);
        printf("fonts: %d\n", fs ? fs->nfont : -1);
        CHECK(fs != NULL && fs->nfont > 0, "no fonts in the system set");

        match(cfg, "Arial", "Arial", fontdir);
        match(cfg, "sans-serif", "Arial", fontdir);
        match(cfg, "sans", "Arial", fontdir);
        match(cfg, "serif", "Times New Roman", fontdir);
        match(cfg, "monospace", "Courier New", fontdir);
        match(cfg, "mono", "Courier New", fontdir);
    }
    FcFini();

    /* back to the real stderr; print what fontconfig wrote there */
    fflush(stderr);
    printf("--- fontconfig stderr begin\n");
    if (saved >= 0) {
        char buf[4096];
        long n;
        int any_error = 0;
        _dup2(saved, 2); _close(saved);
        _lseek(errfd, 0, SEEK_SET);
        while ((n = _read(errfd, buf, sizeof buf - 1)) > 0) {
            buf[n] = 0;
            if (strstr(buf, "Fontconfig error")) any_error = 1;
            for (char *line = strtok(buf, "\r\n"); line; line = strtok(NULL, "\r\n"))
                printf("stderr: %s\n", line);
        }
        _close(errfd);
        remove(errpath);
        CHECK(!any_error, "fontconfig printed a \"Fontconfig error\" line on stderr");
    }
    printf("--- fontconfig stderr end\n");

    if (fails) { printf("FAILED (%d)\n", fails); return 1; }
    printf("OK\n");
    return 0;
}
