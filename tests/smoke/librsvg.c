/* zig-librsvg smoke test (slice10 D319): parses an SVG from memory with
   librsvg's C API (the Rust library built as a static archive), reads its
   intrinsic size, renders it onto a cairo image surface and checks pixels
   (a red rectangle, a blue circle through a transform, a linear gradient),
   renders a text element through Pango (no pixel check: fonts differ per
   host), then writes the surface as PNG to memory through cairo. Prints
   OK. */
#include <stdio.h>
#include <string.h>
#include <librsvg/rsvg.h>
#include <cairo.h>

static const char svg[] =
    "<svg xmlns='http://www.w3.org/2000/svg' width='40' height='20' viewBox='0 0 40 20'>"
    "<defs><linearGradient id='g' x1='0' x2='1'><stop offset='0' stop-color='#000'/>"
    "<stop offset='1' stop-color='#fff'/></linearGradient></defs>"
    "<rect x='0' y='0' width='10' height='10' fill='#ff0000'/>"
    "<g transform='translate(15 5)'><circle cx='0' cy='0' r='4' fill='#0000ff'/></g>"
    "<rect x='20' y='0' width='20' height='10' fill='url(#g)'/>"
    "<text x='0' y='19' font-family='sans-serif' font-size='8'>zig</text>"
    "</svg>";

static unsigned px(cairo_surface_t *s, int x, int y) {
    unsigned char *d = cairo_image_surface_get_data(s);
    int stride = cairo_image_surface_get_stride(s);
    unsigned v;
    memcpy(&v, d + y * stride + x * 4, 4);
    return v; /* premultiplied ARGB32, native endian */
}

static cairo_status_t sink(void *closure, const unsigned char *data, unsigned int length) {
    (void)data;
    *(size_t *)closure += length;
    return CAIRO_STATUS_SUCCESS;
}

int main(void) {
    GError *err = NULL;
    RsvgHandle *h = rsvg_handle_new_from_data((const guint8 *)svg, sizeof svg - 1, &err);
    if (!h) { printf("FAIL: parse: %s\n", err ? err->message : "?"); return 1; }
    gdouble w = 0, hh = 0;
    if (!rsvg_handle_get_intrinsic_size_in_pixels(h, &w, &hh) || w != 40 || hh != 20) {
        printf("FAIL: intrinsic size %g x %g\n", w, hh);
        return 1;
    }
    cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_ARGB32, 40, 20);
    cairo_t *cr = cairo_create(s);
    RsvgRectangle vp = { 0, 0, 40, 20 };
    if (!rsvg_handle_render_document(h, cr, &vp, &err)) { printf("FAIL: render: %s\n", err ? err->message : "?"); return 1; }
    cairo_surface_flush(s);
    unsigned red = px(s, 5, 5), blue = px(s, 15, 5), left = px(s, 21, 5), right = px(s, 38, 5);
    printf("librsvg %s: red %08x blue %08x gradient %08x..%08x\n", LIBRSVG_VERSION, red, blue, left, right);
    if (red != 0xffff0000u) { puts("FAIL: rect not red"); return 1; }
    if (blue != 0xff0000ffu) { puts("FAIL: circle not blue"); return 1; }
    if ((left & 0xff) >= (right & 0xff)) { puts("FAIL: gradient does not rise"); return 1; }
    size_t png = 0;
    if (cairo_surface_write_to_png_stream(s, sink, &png) != CAIRO_STATUS_SUCCESS || png < 50) { puts("FAIL: PNG"); return 1; }
    printf("png: %zu bytes\n", png);
    cairo_destroy(cr);
    cairo_surface_destroy(s);
    g_object_unref(h);
    puts("OK");
    return 0;
}
