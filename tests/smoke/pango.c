/* pango smoke (zig-pango, all six subdirs): pkgtest2 links it everywhere
 * and runs it where the host has the target's OS and arch. Checks:
 *   1. pango_version_string() is the headers' PANGO_VERSION_STRING;
 *   2. fribidi through Pango: a layout's resolved direction
 *      (pango_layout_get_direction) is RTL for Hebrew text, LTR for Latin;
 *   3. for two font maps, the default one (pango_cairo_font_map_get_default:
 *      Win32/DirectWrite on Windows, fontconfig/FreeType elsewhere) and
 *      the fontconfig/FreeType one on every OS
 *      (pango_cairo_font_map_new_for_font_type(CAIRO_FONT_TYPE_FT)):
 *      "Hello zig" laid out with pangocairo in "sans 12" on a white ARGB32
 *      image surface, one line, no unknown glyph, a non-empty ink
 *      rectangle, rendered in black with pango_cairo_show_layout; the
 *      surface must then have inked (non-white) pixels. The matched font
 *      is printed.
 * linux and macOS: fontconfig reads zig-fontconfig's compiled-in fallback
 * config (slice7 D185, D197; FONTCONFIG_FILE and FONTCONFIG_PATH unset)
 * with HOME and XDG_CACHE_HOME in a fresh temp dir, so no user config or
 * cache is read or written; the fonts come from the system dirs (omega's
 * /usr/share/fonts has DejaVu, the hosted runners have fonts).
 * Prints OK on success. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <pango/pangocairo.h>
#include <pango/pangofc-fontmap.h>
#ifndef _WIN32
#include <unistd.h>
#endif

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); fails++; } } while (0)

static void env_set(const char *k, const char *v) {
#ifdef _WIN32
    _putenv_s(k, v ? v : "");
#else
    if (v) setenv(k, v, 1); else unsetenv(k);
#endif
}

/* "Hello zig" in "sans 12" through font map fm; returns the inked pixels */
static int render(PangoFontMap *fm, const char *what) {
    const int W = 240, H = 60;
    cairo_surface_t *img = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, W, H);
    CHECK(cairo_surface_status(img) == CAIRO_STATUS_SUCCESS, "%s: image surface", what);
    cairo_t *cr = cairo_create(img);
    cairo_set_source_rgb(cr, 1, 1, 1);
    cairo_paint(cr);

    PangoContext *ctx = pango_font_map_create_context(fm);
    pango_cairo_update_context(cr, ctx);
    PangoFontDescription *desc = pango_font_description_from_string("sans 12");
    PangoFont *font = pango_font_map_load_font(fm, ctx, desc);
    CHECK(font != NULL, "%s: no font for \"sans 12\"", what);
    if (font) {
        PangoFontDescription *got = pango_font_describe(font);
        char *s = pango_font_description_to_string(got);
        printf("%s: %s -> %s\n", what, G_OBJECT_TYPE_NAME(fm), s);
        g_free(s);
        pango_font_description_free(got);
        g_object_unref(font);
    }

    PangoLayout *layout = pango_layout_new(ctx);
    pango_layout_set_font_description(layout, desc);
    pango_layout_set_text(layout, "Hello zig", -1);
    PangoRectangle ink, logical;
    pango_layout_get_pixel_extents(layout, &ink, &logical);
    printf("%s: ink %dx%d at (%d,%d), logical %dx%d\n", what, ink.width, ink.height, ink.x, ink.y, logical.width, logical.height);
    CHECK(pango_layout_get_line_count(layout) == 1, "%s: %d lines", what, pango_layout_get_line_count(layout));
    CHECK(pango_layout_get_unknown_glyphs_count(layout) == 0, "%s: %d unknown glyphs", what, pango_layout_get_unknown_glyphs_count(layout));
    CHECK(ink.width > 0 && ink.height > 0, "%s: empty ink rectangle", what);
    CHECK(logical.width > 0 && logical.width < W && logical.height > 0 && logical.height < H, "%s: logical %dx%d", what, logical.width, logical.height);

    cairo_set_source_rgb(cr, 0, 0, 0);
    cairo_move_to(cr, 10, 10);
    pango_cairo_show_layout(cr, layout);
    CHECK(cairo_status(cr) == CAIRO_STATUS_SUCCESS, "%s: cairo %s", what, cairo_status_to_string(cairo_status(cr)));
    cairo_surface_flush(img);

    int inked = 0;
    unsigned char *data = cairo_image_surface_get_data(img);
    int stride = cairo_image_surface_get_stride(img);
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++)
            if (*(uint32_t *)(data + y * stride + 4 * x) != 0xffffffffu) inked++;
    printf("%s: %d inked pixels\n", what, inked);
    CHECK(inked > 0, "%s: no inked pixels", what);

    g_object_unref(layout);
    pango_font_description_free(desc);
    g_object_unref(ctx);
    cairo_destroy(cr);
    cairo_surface_destroy(img);
    return inked;
}

int main(void) {
    setvbuf(stdout, NULL, _IONBF, 0);
    env_set("FONTCONFIG_FILE", NULL);
    env_set("FONTCONFIG_PATH", NULL);
    env_set("FC_LANG", "en");
    env_set("PANGOCAIRO_BACKEND", NULL);
#ifndef _WIN32
    {
        static char T[1024], home[1100], cache[1100];
        const char *tbase = getenv("TMPDIR");
        snprintf(T, sizeof T, "%s/pango-smoke-XXXXXX", tbase && *tbase ? tbase : "/tmp");
        if (!mkdtemp(T)) { printf("FAIL: mkdtemp %s\n", T); return 1; }
        snprintf(home, sizeof home, "%s/home", T);
        snprintf(cache, sizeof cache, "%s/xdg-cache", T);
        g_mkdir_with_parents(home, 0700);
        g_mkdir_with_parents(cache, 0700);
        env_set("HOME", home);
        env_set("XDG_CACHE_HOME", cache);
        env_set("XDG_CONFIG_HOME", NULL);
        env_set("XDG_DATA_HOME", NULL);
        printf("sandbox: %s\n", T);
    }
#endif

    printf("pango %s (headers %s), cairo %s\n", pango_version_string(), PANGO_VERSION_STRING, cairo_version_string());
    CHECK(strcmp(pango_version_string(), PANGO_VERSION_STRING) == 0, "version %s != %s", pango_version_string(), PANGO_VERSION_STRING);
    CHECK(pango_version() == PANGO_VERSION, "pango_version %d", pango_version());

    /* 3. the default font map and the fontconfig/FreeType one */
    PangoFontMap *def = pango_cairo_font_map_get_default();
    CHECK(def != NULL, "no default font map");

    /* 2. bidi (fribidi): the resolved direction of a layout's text */
    if (def) {
        PangoContext *ctx = pango_font_map_create_context(def);
        PangoLayout *l = pango_layout_new(ctx);
        pango_layout_set_text(l, "\xd7\xa9\xd7\x9c\xd7\x95\xd7\x9d", -1);
        CHECK(pango_layout_get_direction(l, 0) == PANGO_DIRECTION_RTL, "Hebrew is not RTL");
        pango_layout_set_text(l, "Hello", -1);
        CHECK(pango_layout_get_direction(l, 0) == PANGO_DIRECTION_LTR, "Latin is not LTR");
        g_object_unref(l);
        g_object_unref(ctx);
    }
    if (def) render(def, "default");
    PangoFontMap *fc = pango_cairo_font_map_new_for_font_type(CAIRO_FONT_TYPE_FT);
    CHECK(fc != NULL && PANGO_IS_FC_FONT_MAP(fc), "no fontconfig/FreeType font map");
    if (fc) {
        render(fc, "fontconfig");
        g_object_unref(fc);
    }

    if (fails) { printf("%d check(s) failed\n", fails); return 1; }
    printf("OK\n");
    return 0;
}
