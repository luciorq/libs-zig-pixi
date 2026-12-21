/* zig-imagemagick smoke (all six subdirs): pkgtest2 links it everywhere
 * and runs it where the host has the target's OS and arch. Checks,
 * through Magick++ (MagickCore for the build facts):
 *   1. the build: QuantumDepth 16, no HDRI (slice9 D277), no OpenMP
 *      (D279), no coder modules, zero-configuration; the version string;
 *   2. the delegate list (GetMagickDelegates) names every delegate of
 *      slice9 D278 and no X11, and from zig-imagemagick build 1 rsvg and
 *      cairo (slice10 D321; an SVG read from memory, two pixels checked);
 *      (zstd, which it does not list: MAGICKCORE_ZSTD_DELEGATE);
 *   3. a 64x64 gradient written to memory and read back as PNG, JPEG,
 *      TIFF, WebP, JPEG 2000, HEIC (x265 encodes, libde265 decodes) and
 *      AVIF (aom), at Q16's depth 16 (10- and 12-bit HEVC, zig-x265's
 *      multilib, slice9 D282); the read image is 64x64 and of that format;
 *      and as MIFF with Zstd, BZip, LZMA and Zip compression;
 *   4. the RAW coders (libraw) are registered and readable (DNG, CR2);
 *   5. a forward Fourier transform of the gradient (fftw) gives two
 *      images (magnitude and phase);
 *   6. "Hello zig" rendered through the pango coder (pango, cairo,
 *      fontconfig, freetype) on white has inked pixels. linux and macOS:
 *      HOME and XDG_CACHE_HOME point to a fresh temp dir, so fontconfig
 *      reads no user config and writes no user cache (as tests/smoke/
 *      pango.c); the fonts come from the system dirs.
 * Prints OK on success. */
#include <Magick++.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <list>
#ifndef _WIN32
#include <unistd.h>
#endif

using MagickCore::Quantum; /* QuantumRange expands to ((Quantum) ...) */

static int fails = 0;
#define CHECK(c, ...) do { if (!(c)) { std::printf("FAIL: " __VA_ARGS__); std::printf("\n"); fails++; } } while (0)

static bool has_word(const std::string &list, const char *w) {
    std::string s = " " + list + " ", k = std::string(" ") + w + " ";
    return s.find(k) != std::string::npos;
}

static void roundtrip(const Magick::Image &src, const char *fmt) {
    try {
        Magick::Image out = src;
        out.magick(fmt);
        Magick::Blob blob;
        out.write(&blob);
        CHECK(blob.length() > 0, "%s: empty blob", fmt);
        Magick::Image in;
        in.read(blob);
        CHECK(in.columns() == 64 && in.rows() == 64, "%s: read back %zux%zu", fmt, (size_t)in.columns(), (size_t)in.rows());
        CHECK(in.magick() == fmt, "%s: read back as %s", fmt, in.magick().c_str());
        std::printf("%s: %zu bytes\n", fmt, (size_t)blob.length());
    } catch (const Magick::Exception &e) {
        CHECK(false, "%s: %s", fmt, e.what());
    }
}

int main(int argc, char **argv) {
    (void)argc;
#ifndef _WIN32
    char tmpl[] = "/tmp/zig-im-smoke-XXXXXX";
    const char *home = mkdtemp(tmpl);
    if (home) { setenv("HOME", home, 1); setenv("XDG_CACHE_HOME", home, 1); }
#endif
    Magick::InitializeMagick(argv[0]);

    /* 1. the build */
    size_t depth = 0;
    MagickCore::GetMagickQuantumDepth(&depth);
    CHECK(depth == 16, "quantum depth %zu", depth);
    CHECK(MAGICKCORE_QUANTUM_DEPTH == 16, "MAGICKCORE_QUANTUM_DEPTH");
    CHECK(MAGICKCORE_HDRI_ENABLE == 0, "MAGICKCORE_HDRI_ENABLE");
    std::string features = MagickCore::GetMagickFeatures();
    CHECK(features.find("OpenMP") == std::string::npos, "features name OpenMP: %s", features.c_str());
    CHECK(!has_word(features, "Modules"), "features name Modules: %s", features.c_str());
    CHECK(has_word(features, "Zero-configuration"), "features lack Zero-configuration: %s", features.c_str());
    size_t vn = 0;
    std::printf("version: %s\nfeatures: %s\n", MagickCore::GetMagickVersion(&vn), features.c_str());

    /* 2. the delegates */
    std::string delegates = MagickCore::GetMagickDelegates();
    std::printf("delegates: %s\n", delegates.c_str());
    const char *want[] = {"bzlib", "fftw", "fontconfig", "freetype", "heic", "jng", "jp2", "jpeg", "lcms",
                          "lzma", "pangocairo", "png", "raw", "tiff", "webp", "xml", "zlib", "rsvg", "cairo"};
    for (const char *w : want) CHECK(has_word(delegates, w), "delegate %s missing", w);
    /* zstd is a delegate (MIFF's Zstd compression) that ImageMagick 6's
       GetMagickDelegates does not list */
#if !defined(MAGICKCORE_ZSTD_DELEGATE)
    CHECK(false, "MAGICKCORE_ZSTD_DELEGATE not defined");
#endif
    CHECK(!has_word(delegates, "x"), "delegate x (X11) present");

    /* 3. formats in memory */
    Magick::Image grad;
    try {
        grad.size("64x64");
        grad.read("gradient:red-blue");
    } catch (const Magick::Exception &e) {
        CHECK(false, "gradient: %s", e.what());
    }
    const char *fmts[] = {"PNG", "JPEG", "TIFF", "WEBP", "JP2", "HEIC", "AVIF"};
    for (const char *f : fmts) roundtrip(grad, f);
    for (Magick::CompressionType c : {MagickCore::ZstdCompression, MagickCore::BZipCompression, MagickCore::LZMACompression, MagickCore::ZipCompression}) {
        try {
            Magick::Image out = grad;
            out.magick("MIFF");
            out.compressType(c);
            Magick::Blob blob;
            out.write(&blob);
            Magick::Image in;
            in.read(blob);
            CHECK(in.columns() == 64 && in.compressType() == c, "MIFF compression %d: read back %zux%zu, compression %d",
                  (int)c, (size_t)in.columns(), (size_t)in.rows(), (int)in.compressType());
            std::printf("MIFF compression %d: %zu bytes\n", (int)c, (size_t)blob.length());
        } catch (const Magick::Exception &e) {
            CHECK(false, "MIFF compression %d: %s", (int)c, e.what());
        }
    }

    /* SVG through the rsvg delegate (librsvg on cairo, slice10 D321): a
       red square on a blue background, read from memory */
    try {
        const char svg[] = "<svg xmlns='http://www.w3.org/2000/svg' width='20' height='20'>"
                           "<rect width='20' height='20' fill='#0000ff'/><rect x='5' y='5' width='10' height='10' fill='#ff0000'/></svg>";
        Magick::Blob sb(svg, sizeof svg - 1);
        Magick::Image si;
        si.magick("SVG");
        si.read(sb);
        Magick::ColorRGB c = si.pixelColor(10, 10), b = si.pixelColor(1, 1);
        CHECK(si.columns() == 20 && si.rows() == 20, "SVG: %zux%zu", (size_t)si.columns(), (size_t)si.rows());
        CHECK(c.red() > 0.9 && c.blue() < 0.1 && b.blue() > 0.9 && b.red() < 0.1, "SVG pixels: centre %.2f,%.2f,%.2f corner %.2f,%.2f,%.2f",
              c.red(), c.green(), c.blue(), b.red(), b.green(), b.blue());
        std::printf("SVG (rsvg): %zux%zu, centre red, corner blue\n", (size_t)si.columns(), (size_t)si.rows());
    } catch (const Magick::Exception &e) {
        CHECK(false, "SVG: %s", e.what());
    }

    /* 4. RAW */
    for (const char *f : {"DNG", "CR2"}) {
        try {
            Magick::CoderInfo ci(f);
            CHECK(ci.isReadable(), "%s not readable", f);
        } catch (const Magick::Exception &e) {
            CHECK(false, "%s: %s", f, e.what());
        }
    }

    /* 5. fftw */
    try {
        std::list<Magick::Image> parts;
        Magick::forwardFourierTransformImage(&parts, grad);
        CHECK(parts.size() == 2, "forward FFT gave %zu images", parts.size());
    } catch (const Magick::Exception &e) {
        CHECK(false, "fft: %s", e.what());
    }

    /* 6. text through pango */
    try {
        Magick::Image text;
        text.backgroundColor(Magick::Color("white"));
        text.read("pango:Hello zig");
        size_t w = text.columns(), h = text.rows(), inked = 0;
        const Magick::PixelPacket *p = text.getConstPixels(0, 0, w, h);
        for (size_t i = 0; p && i < w * h; i++)
            if (p[i].red < QuantumRange / 2) inked++;
        std::printf("pango: %zux%zu, %zu inked pixels\n", w, h, inked);
        CHECK(w > 0 && h > 0 && inked > 0, "pango text: nothing inked");
    } catch (const Magick::Exception &e) {
        CHECK(false, "pango: %s", e.what());
    }

    Magick::TerminateMagick();
    if (fails) return 1;
    std::printf("OK\n");
    return 0;
}
