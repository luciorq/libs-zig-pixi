/* fontconfig smoke v2 (zig-fontconfig on linux and macOS; Windows runs
 * fontconfig.c): pkgtest2 links it everywhere and runs it where the host
 * has the target's OS and arch. It checks the compiled-in fallback config
 * (slice7 D185, slice5 D152) in a sandbox: a temp dir holds HOME,
 * XDG_CACHE_HOME and CONDA_PREFIX, FONTCONFIG_FILE, FONTCONFIG_PATH,
 * FONTCONFIG_SYSROOT and the other XDG_* are unset, FC_LANG=en (no locale
 * warning). The test font of freetype.h (family "Smoke") is written to the
 * user font dir (~/.fonts on linux, ~/Library/Fonts on macOS) and to
 * $CONDA_PREFIX/fonts. Checks:
 *   1. the version; FcInit loads no config file (the system's /etc/fonts
 *      is never read) and prints nothing on stderr (fd 2 goes to a file
 *      for the whole run; any "Fontconfig" line fails);
 *   2. the scanned font dirs: linux /usr/share/fonts and
 *      /usr/local/share/fonts (where they exist), ~/.fonts,
 *      ~/.local/share/fonts; macOS /System/Library/Fonts and
 *      /Library/Fonts (where they exist), ~/Library/Fonts; both
 *      $CONDA_PREFIX/fonts; no dir under /etc, none under /zig-libs, none
 *      relative;
 *   3. the cache: linux only $XDG_CACHE_HOME/fontconfig, macOS
 *      ~/Library/Caches/fontconfig first; FcInit wrote cache files there;
 *   4. "Smoke" found twice, in the user font dir and in
 *      $CONDA_PREFIX/fonts; fonts from the system dir (linux
 *      /usr/share/fonts, macOS /System/Library/Fonts) when it exists;
 *   5. the generic families: "sans-serif", "sans", "serif", "monospace",
 *      "mono" each match the first family of the fallback's alias list
 *      (Arial, Liberation Sans, Arimo, Helvetica, DejaVu Sans; Times New
 *      Roman, ...; Courier New, ...) that the font set has;
 *   6. FONTCONFIG_FILE: a config naming one dir and one cachedir is
 *      loaded, that dir is the only one, the cache is written there;
 *   7. FONTCONFIG_PATH: its fonts.conf is loaded;
 *   8. CONDA_PREFIX unset: the fallback has no conda dir and finds
 *      "Smoke" once.
 * No network. Prints OK on success. */
#define _XOPEN_SOURCE 700
#define _DARWIN_C_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <dirent.h>
#include <ftw.h>
#include <sys/stat.h>
#include <fontconfig/fontconfig.h>
#include "freetype.h"

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); fails++; } } while (0)

static char T[512]; /* the temp dir */

static void path(char *out, size_t n, const char *rel) { snprintf(out, n, "%s/%s", T, rel); }

static int mkdirs(const char *p) {
    char b[1024];
    snprintf(b, sizeof b, "%s", p);
    for (char *s = b + 1; *s; s++)
        if (*s == '/') { *s = 0; if (mkdir(b, 0700) && errno != EEXIST) return -1; *s = '/'; }
    return mkdir(b, 0700) && errno != EEXIST ? -1 : 0;
}

static void write_font(const char *dir, const char *name) {
    static unsigned char font[8192];
    char f[1024];
    size_t n = test_font(font, sizeof font);
    FILE *fp;
    CHECK(n > 0 && n <= sizeof font, "test font size %zu", n);
    CHECK(mkdirs(dir) == 0, "mkdir %s: %s", dir, strerror(errno));
    snprintf(f, sizeof f, "%s/%s", dir, name);
    fp = fopen(f, "wb");
    CHECK(fp != NULL, "fopen %s", f);
    if (fp) { CHECK(fwrite(font, 1, n, fp) == n, "fwrite %s", f); fclose(fp); }
}

static void write_text(const char *file, const char *text) {
    FILE *fp = fopen(file, "w");
    CHECK(fp != NULL, "fopen %s", file);
    if (fp) { fputs(text, fp); fclose(fp); }
}

static int has_prefix(const char *s, const char *p) {
    size_t n = strlen(p);
    return strncmp(s, p, n) == 0 && (s[n] == 0 || s[n] == '/');
}

/* the strings of a list into an array (at most max), printed */
static int list(const char *what, FcStrList *l, char out[][1024], int max) {
    FcChar8 *s;
    int n = 0;
    if (!l) { printf("%s: (none)\n", what); return 0; }
    while ((s = FcStrListNext(l)) != NULL) {
        printf("%s: %s\n", what, (const char *)s);
        if (n < max) snprintf(out[n], 1024, "%s", (const char *)s);
        n++;
    }
    if (n == 0) printf("%s: (none)\n", what);
    FcStrListDone(l);
    return n < max ? n : max;
}

static int in(char a[][1024], int n, const char *s) {
    for (int i = 0; i < n; i++) if (strcmp(a[i], s) == 0) return 1;
    return 0;
}

/* files in dir whose name has ".cache-" (fontconfig's cache files) */
static int cache_files(const char *dir) {
    DIR *d = opendir(dir);
    struct dirent *e;
    int n = 0;
    if (!d) return 0;
    while ((e = readdir(d)) != NULL) if (strstr(e->d_name, ".cache-")) n++;
    closedir(d);
    return n;
}

/* fonts of <family> in cfg, each file printed; how many under <dir> */
static int family_files(FcConfig *cfg, const char *family, const char *dir, int *total) {
    FcPattern *p = FcPatternCreate();
    FcObjectSet *os = FcObjectSetBuild(FC_FAMILY, FC_FILE, (char *)0);
    FcFontSet *fs;
    int n = 0;
    FcPatternAddString(p, FC_FAMILY, (const FcChar8 *)family);
    fs = FcFontList(cfg, p, os);
    *total = fs ? fs->nfont : 0;
    for (int i = 0; fs && i < fs->nfont; i++) {
        FcChar8 *file = NULL;
        FcPatternGetString(fs->fonts[i], FC_FILE, 0, &file);
        if (dir) printf("  %s: %s\n", family, file ? (const char *)file : "(none)");
        if (dir && file && has_prefix((const char *)file, dir)) n++;
    }
    if (fs) FcFontSetDestroy(fs);
    FcObjectSetDestroy(os);
    FcPatternDestroy(p);
    return n;
}

static int fonts_under(FcConfig *cfg, const char *dir) {
    FcFontSet *fs = FcConfigGetFonts(cfg, FcSetSystem);
    int n = 0;
    for (int i = 0; fs && i < fs->nfont; i++) {
        FcChar8 *file = NULL;
        if (FcPatternGetString(fs->fonts[i], FC_FILE, 0, &file) == FcResultMatch && has_prefix((const char *)file, dir)) n++;
    }
    return n;
}

/* match <name> (set as a family object): the family must be the first
 * of <want> the font set has; with none of them, any match */
static void match(FcConfig *cfg, const char *name, const char *const *want) {
    FcPattern *pat = FcPatternCreate();
    FcResult res = FcResultNoMatch;
    FcPattern *m;
    FcChar8 *fam = NULL, *file = NULL;
    const char *expect = NULL;
    for (int i = 0; want[i] && !expect; i++) {
        int total;
        family_files(cfg, want[i], NULL, &total);
        if (total > 0) expect = want[i];
    }
    FcPatternAddString(pat, FC_FAMILY, (const FcChar8 *)name);
    CHECK(FcConfigSubstitute(cfg, pat, FcMatchPattern), "FcConfigSubstitute(%s)", name);
    FcDefaultSubstitute(pat);
    m = FcFontMatch(cfg, pat, &res);
    CHECK(m != NULL && res == FcResultMatch, "FcFontMatch(%s): result %d", name, (int)res);
    if (m) {
        FcPatternGetString(m, FC_FAMILY, 0, &fam);
        FcPatternGetString(m, FC_FILE, 0, &file);
        printf("match %-10s -> family \"%s\", file %s (alias list: %s)\n", name,
               fam ? (const char *)fam : "(none)", file ? (const char *)file : "(none)",
               expect ? expect : "none installed");
        if (expect)
            CHECK(fam && FcStrCmpIgnoreCase(fam, (const FcChar8 *)expect) == 0,
                  "%s: family \"%s\", expected \"%s\"", name, fam ? (const char *)fam : "(none)", expect);
        FcPatternDestroy(m);
    }
    FcPatternDestroy(pat);
}

static int rm_entry(const char *p, const struct stat *sb, int flag, struct FTW *ftw) {
    (void)sb; (void)flag; (void)ftw;
    return remove(p);
}

int main(void) {
    static const char *const sans[] = {"Arial", "Liberation Sans", "Arimo", "Helvetica", "DejaVu Sans", NULL};
    static const char *const serif[] = {"Times New Roman", "Liberation Serif", "Tinos", "Times", "DejaVu Serif", NULL};
    static const char *const mono[] = {"Courier New", "Liberation Mono", "Cousine", "Courier", "DejaVu Sans Mono", NULL};
#ifdef __APPLE__
    const char *sysdirs[] = {"/System/Library/Fonts", "/Library/Fonts", NULL};
    const char *userfonts = "home/Library/Fonts";
    const char *cachedir = "home/Library/Caches/fontconfig";
#else
    const char *sysdirs[] = {"/usr/share/fonts", "/usr/local/share/fonts", NULL};
    const char *userfonts = "home/.fonts";
    const char *cachedir = "xdg-cache/fontconfig";
#endif
    char home[1024], xdgcache[1024], env[1024], envfonts[1024], ufonts[1024], cache[1024];
    char only[1024], c2[1024], conf[1024], confdir[1024], errpath[1024], tmp[2048], buf[4096];
    char dirs[64][1024], caches[16][1024], files[16][1024];
    int nd, nc, nf, saved, errfd, total;
    const char *tbase = getenv("TMPDIR");
    FcConfig *cfg;
    struct stat st;

    setvbuf(stdout, NULL, _IONBF, 0);
    printf("fontconfig %d (header %d.%d.%d)\n", FcGetVersion(), FC_MAJOR, FC_MINOR, FC_REVISION);
    CHECK(FcGetVersion() == FC_VERSION, "FcGetVersion %d != FC_VERSION %d", FcGetVersion(), FC_VERSION);

    snprintf(T, sizeof T, "%s/fc-smoke-XXXXXX", tbase && *tbase ? tbase : "/tmp");
    if (!mkdtemp(T)) { printf("FAIL: mkdtemp %s: %s\n", T, strerror(errno)); return 1; }
    /* without symlinks (macOS: /var is /private/var), as fontconfig's
     * paths are compared as strings below */
    if (realpath(T, tmp)) snprintf(T, sizeof T, "%s", tmp);
    printf("sandbox: %s\n", T);
    path(home, sizeof home, "home");
    path(xdgcache, sizeof xdgcache, "xdg-cache");
    path(env, sizeof env, "env");
    path(envfonts, sizeof envfonts, "env/fonts");
    path(ufonts, sizeof ufonts, userfonts);
    path(cache, sizeof cache, cachedir);
    path(only, sizeof only, "only");
    path(c2, sizeof c2, "c2");
    path(confdir, sizeof confdir, "confpath");
    path(errpath, sizeof errpath, "stderr.txt");
    mkdirs(home);
#ifndef __APPLE__
    {   /* $XDG_DATA_HOME/fonts (~/.local/share/fonts), an empty dir */
        char d[1100];
        snprintf(d, sizeof d, "%s/.local/share/fonts", home);
        mkdirs(d);
    }
#endif
    write_font(ufonts, "smoke-user.ttf");
    write_font(envfonts, "smoke-conda.ttf");
    write_font(only, "smoke-only.ttf");

    setenv("HOME", home, 1);
    setenv("XDG_CACHE_HOME", xdgcache, 1);
    setenv("CONDA_PREFIX", env, 1);
    setenv("FC_LANG", "en", 1);
    unsetenv("XDG_DATA_HOME"); unsetenv("XDG_CONFIG_HOME"); unsetenv("XDG_DATA_DIRS");
    unsetenv("FONTCONFIG_FILE"); unsetenv("FONTCONFIG_PATH"); unsetenv("FONTCONFIG_SYSROOT");
    unsetenv("FC_DEBUG");

    /* stderr (fd 2) into a file while fontconfig runs */
    fflush(stderr);
    errfd = open(errpath, O_CREAT | O_TRUNC | O_RDWR, 0600);
    saved = errfd >= 0 ? dup(2) : -1;
    if (saved >= 0) dup2(errfd, 2);
    else printf("note: stderr not captured (%s)\n", errpath);

    /* 1-5: the fallback config */
    CHECK(FcInit(), "FcInit");
    cfg = FcConfigGetCurrent();
    CHECK(cfg != NULL, "FcConfigGetCurrent");
    if (cfg) {
        nf = list("config file", FcConfigGetConfigFiles(cfg), files, 16);
        CHECK(nf == 0, "the fallback loaded %d config file(s)", nf);
        /* the scanned font dirs (with their subdirs; a <dir> that does not
         * exist is not listed) */
        nd = list("font dir", FcConfigGetFontDirs(cfg), dirs, 64);
        for (int i = 0; sysdirs[i]; i++) {
            if (stat(sysdirs[i], &st) == 0) CHECK(in(dirs, nd, sysdirs[i]), "%s not scanned", sysdirs[i]);
            else printf("note: %s does not exist on this host\n", sysdirs[i]);
        }
        CHECK(in(dirs, nd, ufonts), "%s not scanned", ufonts);
#ifndef __APPLE__
        /* $XDG_DATA_HOME/fonts (~/.local/share/fonts) */
        snprintf(tmp, sizeof tmp, "%s/.local/share/fonts", home);
        CHECK(in(dirs, nd, tmp), "%s not scanned", tmp);
#endif
        CHECK(in(dirs, nd, envfonts), "%s ($CONDA_PREFIX/fonts) not scanned", envfonts);
        for (int i = 0; i < nd; i++) {
            CHECK(dirs[i][0] == '/', "relative <dir> %s", dirs[i]);
            CHECK(!has_prefix(dirs[i], "/etc"), "<dir> %s under /etc", dirs[i]);
            CHECK(!has_prefix(dirs[i], "/zig-libs"), "<dir> %s under /zig-libs", dirs[i]);
        }
        nc = list("cache dir", FcConfigGetCacheDirs(cfg), caches, 16);
        CHECK(nc >= 1 && strcmp(caches[0], cache) == 0, "first cache dir %s, want %s", nc ? caches[0] : "(none)", cache);
#ifndef __APPLE__
        CHECK(nc == 1, "%d cache dirs, want only %s", nc, cache);
#endif
        printf("cache files in %s: %d\n", cache, cache_files(cache));
        CHECK(cache_files(cache) > 0, "no cache file written to %s", cache);

        FcFontSet *fs = FcConfigGetFonts(cfg, FcSetSystem);
        printf("fonts: %d\n", fs ? fs->nfont : -1);
        CHECK(family_files(cfg, "Smoke", ufonts, &total) == 1, "Smoke not in %s", ufonts);
        CHECK(family_files(cfg, "Smoke", envfonts, &total) == 1, "Smoke not in %s", envfonts);
        CHECK(total == 2, "Smoke found %d times, want 2", total);
        if (stat(sysdirs[0], &st) == 0) {
            int n = fonts_under(cfg, sysdirs[0]);
            printf("fonts under %s: %d\n", sysdirs[0], n);
            CHECK(n > 0, "no font from %s", sysdirs[0]);
        } else {
            printf("note: %s does not exist on this host\n", sysdirs[0]);
        }

        match(cfg, "sans-serif", sans);
        match(cfg, "sans", sans);
        match(cfg, "serif", serif);
        match(cfg, "monospace", mono);
        match(cfg, "mono", mono);
    }
    FcFini();

    /* 6: FONTCONFIG_FILE */
    path(conf, sizeof conf, "my.conf");
    snprintf(buf, sizeof buf, "<?xml version=\"1.0\"?>\n<fontconfig><dir>%s</dir><cachedir>%s</cachedir></fontconfig>\n", only, c2);
    write_text(conf, buf);
    setenv("FONTCONFIG_FILE", conf, 1);
    cfg = FcInitLoadConfigAndFonts();
    CHECK(cfg != NULL, "FONTCONFIG_FILE: FcInitLoadConfigAndFonts");
    if (cfg) {
        nf = list("FONTCONFIG_FILE config file", FcConfigGetConfigFiles(cfg), files, 16);
        CHECK(in(files, nf, conf), "FONTCONFIG_FILE %s not loaded", conf);
        nd = list("FONTCONFIG_FILE font dir", FcConfigGetFontDirs(cfg), dirs, 64);
        CHECK(nd == 1 && strcmp(dirs[0], only) == 0, "FONTCONFIG_FILE: dirs are not just %s", only);
        CHECK(family_files(cfg, "Smoke", only, &total) == 1 && total == 1, "FONTCONFIG_FILE: Smoke %d", total);
        CHECK(cache_files(c2) > 0, "FONTCONFIG_FILE: no cache file in %s", c2);
        FcConfigDestroy(cfg);
    }
    unsetenv("FONTCONFIG_FILE");

    /* 7: FONTCONFIG_PATH */
    mkdirs(confdir);
    snprintf(tmp, sizeof tmp, "%s/fonts.conf", confdir);
    write_text(tmp, buf);
    setenv("FONTCONFIG_PATH", confdir, 1);
    cfg = FcInitLoadConfigAndFonts();
    CHECK(cfg != NULL, "FONTCONFIG_PATH: FcInitLoadConfigAndFonts");
    if (cfg) {
        nf = list("FONTCONFIG_PATH config file", FcConfigGetConfigFiles(cfg), files, 16);
        CHECK(in(files, nf, tmp), "FONTCONFIG_PATH: %s not loaded", tmp);
        FcConfigDestroy(cfg);
    }
    unsetenv("FONTCONFIG_PATH");

    /* 8: no CONDA_PREFIX */
    unsetenv("CONDA_PREFIX");
    cfg = FcInitLoadConfigAndFonts();
    CHECK(cfg != NULL, "no CONDA_PREFIX: FcInitLoadConfigAndFonts");
    if (cfg) {
        nd = list("no CONDA_PREFIX font dir", FcConfigGetFontDirs(cfg), dirs, 64);
        CHECK(!in(dirs, nd, envfonts), "no CONDA_PREFIX: %s still a <dir>", envfonts);
        for (int i = 0; i < nd; i++) CHECK(dirs[i][0] == '/', "no CONDA_PREFIX: relative <dir> %s", dirs[i]);
        family_files(cfg, "Smoke", NULL, &total);
        CHECK(total == 1, "no CONDA_PREFIX: Smoke found %d times, want 1", total);
        FcConfigDestroy(cfg);
    }

    /* back to the real stderr; print what fontconfig wrote there */
    fflush(stderr);
    printf("--- fontconfig stderr begin\n");
    if (saved >= 0) {
        long n;
        int any = 0;
        dup2(saved, 2); close(saved);
        lseek(errfd, 0, SEEK_SET);
        while ((n = read(errfd, buf, sizeof buf - 1)) > 0) {
            buf[n] = 0;
            if (strstr(buf, "Fontconfig")) any = 1;
            for (char *line = strtok(buf, "\r\n"); line; line = strtok(NULL, "\r\n"))
                printf("stderr: %s\n", line);
        }
        close(errfd);
        CHECK(!any, "fontconfig printed a \"Fontconfig\" line on stderr");
    }
    printf("--- fontconfig stderr end\n");

    nftw(T, rm_entry, 16, FTW_DEPTH | FTW_PHYS);
    if (fails) { printf("FAILED (%d)\n", fails); return 1; }
    printf("OK\n");
    return 0;
}
