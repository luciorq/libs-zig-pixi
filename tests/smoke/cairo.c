/* cairo smoke (zig-cairo): runs on Windows only (pkgtest links it
 * everywhere and runs it on Windows of the same arch). Checks:
 *   1. cairo_version_string() is the headers' CAIRO_VERSION_STRING;
 *   2. an ARGB32 image surface (200x100): white paint, an opaque red
 *      rectangle, a half-transparent green one over white, a blue stroked
 *      line and a black stroked circle, each checked at known pixels;
 *   3. text through cairo-ft: a fontconfig pattern "sans-serif"
 *      (cairo_ft_font_face_create_for_pattern; cairo substitutes and
 *      matches it with fontconfig's compiled-in config, slice5 S5-F3 and
 *      D152: sans-serif is an alias of Arial first), drawn into a white
 *      area that must then have dark pixels; the matched family is
 *      printed and must be Arial (not a CJK face such as MingLiU, what an
 *      alias-less config picks), the scaled font's type FT;
 *   4. text through the toy font "Arial" (cairo_select_font_face; the
 *      toy backend on Windows is DirectWrite when it is built) and through
 *      the Win32 GDI backend (cairo_win32_font_face_create_for_logfontw),
 *      each changing pixels in its own white area, with their font types
 *      printed and checked (DWRITE, WIN32);
 *   5. the image written as PNG to a memory stream
 *      (cairo_surface_write_to_png_stream), the PNG signature, then read
 *      back (cairo_image_surface_create_from_png_stream) with the same
 *      pixels;
 *   6. PDF, SVG, PostScript and CairoScript surfaces written to memory
 *      streams with a path and a line of text, checked by their headers
 *      (%PDF-, <?xml + <svg, %!PS, %!CairoScript), and a recording surface
 *      replayed onto an image.
 * With no fonts.conf, zig-fontconfig takes its compiled-in config without
 * a message on stderr (D152), and with FcInit called first nothing is
 * printed on stderr at all. No network. Prints OK on
 * success. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <cairo.h>
#include <cairo-ft.h>
#include <cairo-pdf.h>
#include <cairo-ps.h>
#include <cairo-svg.h>
#include <cairo-script.h>
#include <cairo-win32.h>
#include <fontconfig/fontconfig.h>
#ifdef _WIN32
#include <windows.h>
#endif

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { printf("FAIL: " __VA_ARGS__); printf("\n"); fails++; } } while (0)

/* a growing memory buffer for the write streams */
typedef struct { unsigned char *data; size_t len, cap; } buf_t;

static cairo_status_t buf_write(void *closure, const unsigned char *data, unsigned int length) {
    buf_t *b = closure;
    if (b->len + length > b->cap) {
        size_t cap = b->cap ? b->cap : 4096;
        while (cap < b->len + length) cap *= 2;
        unsigned char *p = realloc(b->data, cap);
        if (!p) return CAIRO_STATUS_WRITE_ERROR;
        b->data = p; b->cap = cap;
    }
    memcpy(b->data + b->len, data, length);
    b->len += length;
    return CAIRO_STATUS_SUCCESS;
}

typedef struct { const unsigned char *data; size_t len, pos; } rd_t;

static cairo_status_t buf_read(void *closure, unsigned char *data, unsigned int length) {
    rd_t *r = closure;
    if (r->pos + length > r->len) return CAIRO_STATUS_READ_ERROR;
    memcpy(data, r->data + r->pos, length);
    r->pos += length;
    return CAIRO_STATUS_SUCCESS;
}

static uint32_t pixel(cairo_surface_t *s, int x, int y) {
    unsigned char *d = cairo_image_surface_get_data(s);
    int stride = cairo_image_surface_get_stride(s);
    return *(uint32_t *)(d + (size_t)y * stride + (size_t)x * 4);
}

static int close_to(uint32_t a, uint32_t b) {
    for (int sh = 0; sh < 32; sh += 8) {
        int x = (a >> sh) & 0xff, y = (b >> sh) & 0xff;
        if (abs(x - y) > 2) return 0;
    }
    return 1;
}

/* pixels in the box that are not white */
static int inked(cairo_surface_t *s, int x0, int y0, int x1, int y1) {
    int n = 0;
    for (int y = y0; y < y1; y++)
        for (int x = x0; x < x1; x++)
            if (pixel(s, x, y) != 0xffffffffu) n++;
    return n;
}

static const char *font_type_name(cairo_font_type_t t) {
    switch (t) {
    case CAIRO_FONT_TYPE_TOY: return "TOY";
    case CAIRO_FONT_TYPE_FT: return "FT";
    case CAIRO_FONT_TYPE_WIN32: return "WIN32";
    case CAIRO_FONT_TYPE_QUARTZ: return "QUARTZ";
    case CAIRO_FONT_TYPE_USER: return "USER";
    case CAIRO_FONT_TYPE_DWRITE: return "DWRITE";
    default: return "?";
    }
}

/* a vector surface written to a stream: a path and a line of text in the
 * toy font */
static void vector_doc(cairo_surface_t *s, const char *what) {
    cairo_t *cr = cairo_create(s);
    cairo_set_source_rgb(cr, 0.2, 0.4, 0.8);
    cairo_rectangle(cr, 10, 10, 80, 40);
    cairo_fill(cr);
    cairo_set_source_rgb(cr, 0, 0, 0);
    cairo_set_line_width(cr, 2);
    cairo_move_to(cr, 10, 60);
    cairo_curve_to(cr, 40, 90, 80, 30, 110, 60);
    cairo_stroke(cr);
    cairo_select_font_face(cr, "Arial", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
    cairo_set_font_size(cr, 14);
    cairo_move_to(cr, 10, 85);
    cairo_show_text(cr, "Hello cairo");
    cairo_show_page(cr);
    CHECK(cairo_status(cr) == CAIRO_STATUS_SUCCESS, "%s: cairo status %s", what, cairo_status_to_string(cairo_status(cr)));
    cairo_destroy(cr);
    cairo_surface_finish(s);
    CHECK(cairo_surface_status(s) == CAIRO_STATUS_SUCCESS, "%s: surface status %s", what, cairo_status_to_string(cairo_surface_status(s)));
    cairo_surface_destroy(s);
}

static int starts(const buf_t *b, const char *p) {
    size_t n = strlen(p);
    return b->len >= n && memcmp(b->data, p, n) == 0;
}

static int contains(const buf_t *b, const char *p) {
    size_t n = strlen(p);
    for (size_t i = 0; i + n <= b->len; i++)
        if (memcmp(b->data + i, p, n) == 0) return 1;
    return 0;
}

int main(void) {
    printf("cairo %s (headers %s)\n", cairo_version_string(), CAIRO_VERSION_STRING);
    CHECK(strcmp(cairo_version_string(), CAIRO_VERSION_STRING) == 0, "version %s != %s", cairo_version_string(), CAIRO_VERSION_STRING);
    CHECK(cairo_version() == CAIRO_VERSION, "cairo_version %d", cairo_version());

    /* 2. shapes on an image surface */
    cairo_surface_t *img = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 200, 100);
    CHECK(cairo_surface_status(img) == CAIRO_STATUS_SUCCESS, "image surface");
    cairo_t *cr = cairo_create(img);
    cairo_set_source_rgb(cr, 1, 1, 1);
    cairo_paint(cr);
    cairo_set_source_rgb(cr, 1, 0, 0);
    cairo_rectangle(cr, 10, 10, 40, 20);
    cairo_fill(cr);
    cairo_set_source_rgba(cr, 0, 1, 0, 0.5);
    cairo_rectangle(cr, 60, 10, 20, 20);
    cairo_fill(cr);
    cairo_set_source_rgb(cr, 0, 0, 1);
    cairo_set_line_width(cr, 4);
    cairo_move_to(cr, 100, 20);
    cairo_line_to(cr, 180, 20);
    cairo_stroke(cr);
    cairo_set_source_rgb(cr, 0, 0, 0);
    cairo_set_line_width(cr, 2);
    cairo_arc(cr, 30, 70, 20, 0, 2 * 3.14159265358979);
    cairo_stroke(cr);
    CHECK(cairo_status(cr) == CAIRO_STATUS_SUCCESS, "shapes: %s", cairo_status_to_string(cairo_status(cr)));
    cairo_destroy(cr);
    cairo_surface_flush(img);
    struct { int x, y; uint32_t want; const char *what; } px[] = {
        {20, 20, 0xffff0000u, "red rectangle"},
        {5, 5, 0xffffffffu, "white background"},
        {70, 20, 0xff80ff80u, "half green over white"},
        {140, 19, 0xff0000ffu, "blue line"},
        {140, 25, 0xffffffffu, "below the blue line"},
        {30, 70, 0xffffffffu, "circle centre"},
        /* the stroke covers radius 19..21: pixel 49 (x 49..50) lies inside
         * it, pixel 50 (x 50..51) has a corner outside and is antialiased
         * (ff070707, as conda-forge's cairo on linux draws it) */
        {49, 70, 0xff000000u, "circle stroke (x = 49)"},
    };
    for (size_t i = 0; i < sizeof px / sizeof px[0]; i++) {
        uint32_t got = pixel(img, px[i].x, px[i].y);
        CHECK(close_to(got, px[i].want), "%s at (%d,%d): %08x, want %08x", px[i].what, px[i].x, px[i].y, (unsigned)got, (unsigned)px[i].want);
    }

    /* 5. PNG to memory and back (shapes only) */
    buf_t png = {0};
    CHECK(cairo_surface_write_to_png_stream(img, buf_write, &png) == CAIRO_STATUS_SUCCESS, "write_to_png_stream");
    CHECK(png.len > 8 && memcmp(png.data, "\x89PNG\r\n\x1a\n", 8) == 0, "PNG signature (%zu bytes)", png.len);
    rd_t rd = {png.data, png.len, 0};
    cairo_surface_t *back = cairo_image_surface_create_from_png_stream(buf_read, &rd);
    CHECK(cairo_surface_status(back) == CAIRO_STATUS_SUCCESS, "create_from_png_stream: %s", cairo_status_to_string(cairo_surface_status(back)));
    if (cairo_surface_status(back) == CAIRO_STATUS_SUCCESS) {
        CHECK(cairo_image_surface_get_width(back) == 200 && cairo_image_surface_get_height(back) == 100, "PNG size");
        int diff = 0;
        for (int y = 0; y < 100; y++)
            for (int x = 0; x < 200; x++)
                if (pixel(back, x, y) != pixel(img, x, y)) diff++;
        CHECK(diff == 0, "PNG round trip: %d pixels differ", diff);
        printf("png: %zu bytes, read back 200x100, %d pixels differ\n", png.len, diff);
    }
    cairo_surface_destroy(back);
    free(png.data);

    /* 3. cairo-ft with a fontconfig pattern */
    int ink = 0;
    /* FcInit first, as a fontconfig user should: cairo's
     * cairo_ft_font_face_create_for_pattern looks up FC_FT_FACE
     * ("ftface", not one of fontconfig's built-in objects), and before any
     * config exists fontconfig then prints "Fontconfig warning: using
     * without calling FcInit()" (fcobjs.c), on linux too. The family is
     * set as an object, not through FcNameParse (which reads
     * "sans-serif" as family "sans" with a size "serif"). */
    CHECK(FcInit(), "FcInit");
    FcPattern *pat = FcPatternCreate();
    CHECK(pat != NULL && FcPatternAddString(pat, FC_FAMILY, (const FcChar8 *)"sans-serif"), "sans-serif pattern");
    cairo_font_face_t *ft = cairo_ft_font_face_create_for_pattern(pat);
    CHECK(cairo_font_face_status(ft) == CAIRO_STATUS_SUCCESS, "ft font face: %s", cairo_status_to_string(cairo_font_face_status(ft)));
    CHECK(cairo_font_face_get_type(ft) == CAIRO_FONT_TYPE_FT, "ft font face type %s", font_type_name(cairo_font_face_get_type(ft)));
    {
        cairo_t *c = cairo_create(img);
        cairo_set_source_rgb(c, 1, 1, 1);
        cairo_rectangle(c, 0, 40, 200, 60);
        cairo_fill(c);
        cairo_destroy(c);
    }
    {
        /* the ft face drawn at x 60..200 */
        cairo_t *c = cairo_create(img);
        cairo_set_font_face(c, ft);
        cairo_set_font_size(c, 18);
        cairo_set_source_rgb(c, 0, 0, 0);
        cairo_move_to(c, 62, 75);
        cairo_show_text(c, "Hello cairo");
        cairo_surface_flush(img);
        cairo_scaled_font_t *sf = cairo_get_scaled_font(c);
        CHECK(cairo_scaled_font_status(sf) == CAIRO_STATUS_SUCCESS, "ft scaled font: %s", cairo_status_to_string(cairo_scaled_font_status(sf)));
        CHECK(cairo_status(c) == CAIRO_STATUS_SUCCESS, "ft text: %s", cairo_status_to_string(cairo_status(c)));
        FT_Face face = cairo_ft_scaled_font_lock_face(sf);
        if (face) {
            const char *fam = face->family_name ? face->family_name : "?";
            printf("cairo-ft: sans-serif -> %s %s, font type %s\n", fam,
                   face->style_name ? face->style_name : "?", font_type_name(cairo_scaled_font_get_type(sf)));
            CHECK(strcmp(fam, "Arial") == 0, "cairo-ft: sans-serif matched %s, want Arial (D152 alias)", fam);
            cairo_ft_scaled_font_unlock_face(sf);
        } else {
            CHECK(0, "cairo_ft_scaled_font_lock_face: no face");
        }
        CHECK(cairo_scaled_font_get_type(sf) == CAIRO_FONT_TYPE_FT, "ft scaled font type %s", font_type_name(cairo_scaled_font_get_type(sf)));
        ink = inked(img, 60, 40, 200, 95);
        printf("cairo-ft: inked pixels %d\n", ink);
        CHECK(ink > 50, "cairo-ft text left %d inked pixels", ink);
        cairo_destroy(c);
    }
    cairo_font_face_destroy(ft);
    FcPatternDestroy(pat);

    /* 4. the toy font (DirectWrite) and the Win32 GDI backend, each on a
     * fresh white surface */
    {
        cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 200, 100);
        cairo_t *c = cairo_create(s);
        cairo_select_font_face(c, "Arial", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
        cairo_font_face_t *toy = cairo_get_font_face(c);
        CHECK(cairo_font_face_get_type(toy) == CAIRO_FONT_TYPE_TOY, "toy face type %s", font_type_name(cairo_font_face_get_type(toy)));
        cairo_set_source_rgb(c, 1, 1, 1);
        cairo_paint(c);
        cairo_select_font_face(c, "Arial", CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL);
        cairo_set_font_size(c, 18);
        cairo_set_source_rgb(c, 0, 0, 0);
        cairo_move_to(c, 2, 75);
        cairo_show_text(c, "Hello cairo");
        cairo_surface_flush(s);
        cairo_font_type_t t = cairo_scaled_font_get_type(cairo_get_scaled_font(c));
        CHECK(cairo_status(c) == CAIRO_STATUS_SUCCESS, "toy text: %s", cairo_status_to_string(cairo_status(c)));
        ink = inked(s, 0, 40, 200, 95);
        printf("toy \"Arial\": font type %s, inked pixels %d\n", font_type_name(t), ink);
        CHECK(t == CAIRO_FONT_TYPE_DWRITE, "toy font backend %s, want DWRITE", font_type_name(t));
        CHECK(ink > 50, "toy text left %d inked pixels", ink);
        cairo_destroy(c);

        /* Win32 GDI: a LOGFONTW for Arial */
        LOGFONTW lf;
        memset(&lf, 0, sizeof lf);
        lf.lfHeight = -18;
        lf.lfWeight = FW_NORMAL;
        lf.lfCharSet = DEFAULT_CHARSET;
        wcscpy(lf.lfFaceName, L"Arial");
        cairo_font_face_t *gdi = cairo_win32_font_face_create_for_logfontw(&lf);
        CHECK(cairo_font_face_status(gdi) == CAIRO_STATUS_SUCCESS, "win32 font face: %s", cairo_status_to_string(cairo_font_face_status(gdi)));
        c = cairo_create(s);
        cairo_set_source_rgb(c, 1, 1, 1);
        cairo_paint(c);
        cairo_set_font_face(c, gdi);
        cairo_set_font_size(c, 18);
        cairo_set_source_rgb(c, 0, 0, 0);
        cairo_move_to(c, 2, 75);
        cairo_show_text(c, "Hello cairo");
        cairo_surface_flush(s);
        t = cairo_scaled_font_get_type(cairo_get_scaled_font(c));
        CHECK(cairo_status(c) == CAIRO_STATUS_SUCCESS, "win32 text: %s", cairo_status_to_string(cairo_status(c)));
        ink = inked(s, 0, 40, 200, 95);
        printf("win32 GDI \"Arial\": font type %s, inked pixels %d\n", font_type_name(t), ink);
        CHECK(t == CAIRO_FONT_TYPE_WIN32, "win32 font backend %s, want WIN32", font_type_name(t));
        CHECK(ink > 50, "win32 text left %d inked pixels", ink);
        cairo_destroy(c);
        cairo_font_face_destroy(gdi);
        cairo_surface_destroy(s);
    }

    /* 6. vector surfaces to memory streams */
    buf_t pdf = {0}, svg = {0}, ps = {0}, csi = {0};
    vector_doc(cairo_pdf_surface_create_for_stream(buf_write, &pdf, 200, 100), "pdf");
    vector_doc(cairo_svg_surface_create_for_stream(buf_write, &svg, 200, 100), "svg");
    vector_doc(cairo_ps_surface_create_for_stream(buf_write, &ps, 200, 100), "ps");
    {
        cairo_device_t *dev = cairo_script_create_for_stream(buf_write, &csi);
        CHECK(cairo_device_status(dev) == CAIRO_STATUS_SUCCESS, "script device");
        vector_doc(cairo_script_surface_create(dev, CAIRO_CONTENT_COLOR_ALPHA, 200, 100), "script");
        cairo_device_finish(dev);
        cairo_device_destroy(dev);
    }
    printf("pdf %zu bytes, svg %zu bytes, ps %zu bytes, script %zu bytes\n", pdf.len, svg.len, ps.len, csi.len);
    CHECK(starts(&pdf, "%PDF-"), "pdf header");
    CHECK(contains(&pdf, "%%EOF"), "pdf trailer");
    CHECK(contains(&pdf, "/FontFile") || contains(&pdf, "/Type /Font"), "pdf has no font");
    CHECK(starts(&svg, "<?xml") && contains(&svg, "<svg"), "svg header");
    CHECK(starts(&ps, "%!PS"), "ps header");
    CHECK(starts(&csi, "%!CairoScript"), "script header");
    free(pdf.data); free(svg.data); free(ps.data); free(csi.data);

    /* a recording surface replayed onto an image */
    {
        cairo_surface_t *rec = cairo_recording_surface_create(CAIRO_CONTENT_COLOR_ALPHA, NULL);
        cairo_t *c = cairo_create(rec);
        cairo_set_source_rgb(c, 0, 0, 1);
        cairo_rectangle(c, 5, 5, 10, 10);
        cairo_fill(c);
        cairo_destroy(c);
        cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 20, 20);
        c = cairo_create(s);
        cairo_set_source_surface(c, rec, 0, 0);
        cairo_paint(c);
        cairo_destroy(c);
        cairo_surface_flush(s);
        CHECK(pixel(s, 10, 10) == 0xff0000ffu && pixel(s, 1, 1) == 0, "recording replay: %08x %08x", (unsigned)pixel(s, 10, 10), (unsigned)pixel(s, 1, 1));
        cairo_surface_destroy(s);
        cairo_surface_destroy(rec);
    }

    cairo_surface_destroy(img);
    if (fails) { printf("FAILED: %d\n", fails); return 1; }
    printf("OK\n");
    return 0;
}
