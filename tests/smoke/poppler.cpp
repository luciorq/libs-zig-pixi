// zig-poppler smoke test (poppler-cpp, the API R's pdftools uses), offline:
// a one-page PDF written here in memory (Helvetica text and a filled
// rectangle, xref offsets computed) is loaded with load_from_raw_data; the
// page count, page size and extracted text are checked; the page is
// rendered by Splash (page_renderer) at 72 dpi and pixels are checked
// (rectangle and text dark, background white); the rendering is saved as
// PNG through libpng in the temp directory and read back (signature). No
// poppler-data: the text uses a base-14 font with built-in metrics and
// WinAnsi codes. Prints "OK" on success.
#include <poppler-document.h>
#include <poppler-global.h>
#include <poppler-image.h>
#include <poppler-page-renderer.h>
#include <poppler-page.h>
#include <poppler-version.h>

#include <cstdint>
#include <cstdio>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <memory>
#include <string>
#include <vector>

static int fails = 0;

static void check(bool ok, const char *what)
{
    std::printf("%s: %s\n", ok ? "pass" : "FAIL", what);
    if (!ok)
        ++fails;
}

static void on_error(const std::string &msg, void *)
{
    std::printf("poppler: %s\n", msg.c_str());
}

// 200 x 100 pt page; text baseline at (10, 60), 16 pt; rectangle
// x 150..190, y 10..40 (PDF coordinates, origin bottom left)
static std::string make_pdf()
{
    const std::string content = "0 0 0 rg 150 10 40 30 re f\n"
                                "BT /F1 16 Tf 10 60 Td (Hello Poppler) Tj ET\n";
    const std::vector<std::string> objs = {
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] "
        "/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>",
        "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
        "<< /Length " + std::to_string(content.size()) + " >>\nstream\n" + content + "endstream",
    };
    std::string pdf = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n";
    std::vector<size_t> offsets;
    for (size_t i = 0; i < objs.size(); ++i) {
        offsets.push_back(pdf.size());
        pdf += std::to_string(i + 1) + " 0 obj\n" + objs[i] + "\nendobj\n";
    }
    const size_t xref = pdf.size();
    pdf += "xref\n0 " + std::to_string(objs.size() + 1) + "\n0000000000 65535 f \n";
    for (size_t off : offsets) {
        char line[24];
        std::snprintf(line, sizeof line, "%010zu 00000 n \n", off);
        pdf += line;
    }
    pdf += "trailer\n<< /Size " + std::to_string(objs.size() + 1) + " /Root 1 0 R >>\nstartxref\n" + std::to_string(xref) + "\n%%EOF\n";
    return pdf;
}

int main()
{
    poppler::set_debug_error_function(on_error, nullptr);
    std::printf("poppler version: %s (%u.%u.%u)\n", poppler::version_string().c_str(), poppler::version_major(), poppler::version_minor(),
                poppler::version_micro());
    check(poppler::version_string() == POPPLER_VERSION, "version_string() is the headers' POPPLER_VERSION");

    const std::string pdf = make_pdf();
    std::unique_ptr<poppler::document> doc(poppler::document::load_from_raw_data(pdf.data(), static_cast<int>(pdf.size())));
    check(doc != nullptr, "load_from_raw_data");
    if (!doc) {
        std::printf("FAIL\n");
        return 1;
    }
    check(!doc->is_locked(), "document not locked");
    check(doc->pages() == 1, "one page");
    std::unique_ptr<poppler::page> pg(doc->create_page(0));
    check(pg != nullptr, "create_page(0)");
    if (!pg) {
        std::printf("FAIL\n");
        return 1;
    }
    const poppler::rectf r = pg->page_rect(poppler::media_box);
    std::printf("page size: %g x %g pt\n", r.width(), r.height());
    check(r.width() == 200 && r.height() == 100, "page size 200 x 100 pt");

    const poppler::byte_array u8 = pg->text().to_utf8();
    std::string text(u8.begin(), u8.end());
    while (!text.empty() && (text.back() == '\n' || text.back() == '\r' || text.back() == ' ' || text.back() == '\f'))
        text.pop_back();
    std::printf("text: '%s'\n", text.c_str());
    check(text == "Hello Poppler", "extracted text is 'Hello Poppler'");

    check(poppler::page_renderer::can_render(), "page_renderer::can_render() (Splash)");
    poppler::page_renderer pr;
    pr.set_render_hint(poppler::page_renderer::antialiasing, true);
    pr.set_render_hint(poppler::page_renderer::text_antialiasing, true);
    const poppler::image img = pr.render_page(pg.get(), 72.0, 72.0);
    check(img.is_valid(), "render_page at 72 dpi");
    if (!img.is_valid()) {
        std::printf("FAIL\n");
        return 1;
    }
    std::printf("image: %d x %d, format %d, %d bytes per row\n", img.width(), img.height(), static_cast<int>(img.format()), img.bytes_per_row());
    check(img.width() == 200 && img.height() == 100, "image 200 x 100 px");
    check(img.format() == poppler::image::format_argb32, "image format argb32");
    // argb32: one native-endian 32-bit word per pixel, 0xAARRGGBB
    auto px = [&](int x, int y) -> uint32_t {
        uint32_t v;
        std::memcpy(&v, img.const_data() + static_cast<size_t>(y) * img.bytes_per_row() + 4 * static_cast<size_t>(x), 4);
        return v;
    };
    auto luma = [&](int x, int y) {
        const uint32_t v = px(x, y);
        return ((v >> 16 & 0xff) + (v >> 8 & 0xff) + (v & 0xff)) / 3;
    };
    std::printf("pixels: background (5,5) %08x, (195,95) %08x; rectangle (170,75) %08x\n", px(5, 5), px(195, 95), px(170, 75));
    check(luma(5, 5) > 240 && luma(195, 95) > 240 && luma(100, 90) > 240, "background white");
    // the rectangle: image rows 60..90, columns 150..190
    check(luma(170, 75) < 16 && luma(152, 62) < 16 && luma(188, 88) < 16, "rectangle black");
    check(luma(145, 75) > 240 && luma(170, 55) > 240, "white around the rectangle");
    // the text: baseline at image row 40, 16 pt, from column 10
    int dark = 0;
    for (int y = 24; y < 46; ++y)
        for (int x = 8; x < 130; ++x)
            if (luma(x, y) < 128)
                ++dark;
    std::printf("dark pixels in the text box: %d\n", dark);
    check(dark > 100, "text rendered (Helvetica through the Windows font lookup)");

    const std::vector<std::string> fmts = poppler::image::supported_image_formats();
    std::string list;
    for (const auto &f : fmts)
        list += f + " ";
    std::printf("image formats: %s\n", list.c_str());
    auto has = [&](const char *f) {
        for (const auto &g : fmts)
            if (g == f)
                return true;
        return false;
    };
    check(has("png") && has("jpeg") && has("tiff"), "png, jpeg and tiff writers");

    std::error_code ec;
    const std::filesystem::path out = std::filesystem::temp_directory_path(ec) / "zig-poppler-smoke.png";
    check(!ec && img.save(out.string(), "png"), "save the rendering as PNG (libpng)");
    std::ifstream in(out, std::ios::binary);
    char sig[8] = { 0 };
    in.read(sig, 8);
    in.close();
    check(std::string(sig, 8) == "\x89PNG\r\n\x1a\n", "PNG signature");
    std::filesystem::remove(out, ec);

    std::printf("%s\n", fails == 0 ? "OK" : "FAIL");
    return fails == 0 ? 0 : 1;
}
