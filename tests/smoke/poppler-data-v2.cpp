// zig-poppler-data smoke test, v2 (for the six-subdir recipes, slice7;
// poppler-data.cpp stays as the published Windows packages carry it), with
// zig-poppler's poppler-cpp, as R's pdftools uses them (on Windows and
// macOS pdftools copies `pkg-config --variable=poppler_datadir
// poppler-data` into the package and R/onload.R hands it to
// poppler::set_data_dir(); on linux it sets none), offline. A one-page
// PDF written here in memory uses a predefined CJK CMap and no embedded
// font: a Type0 font with /Encoding /UniJIS-UCS2-H over a CIDFontType0 of
// the Adobe-Japan1 collection, showing the UCS-2 codes of a Japanese
// text (U+65E5 U+672C U+8A9E U+30C6 U+30AD U+30B9 U+30C8).
// Poppler needs both data files to extract its text: cMap/Adobe-Japan1/
// UniJIS-UCS2-H (code -> CID) and cidToUnicode/Adobe-Japan1 (CID ->
// Unicode).
//   1. no data directory set and CONDA_PREFIX unset: zig-poppler's
//      compiled-in poppler-data (its patch 0003) gives the text
//      U+65E5 U+672C U+8A9E U+30C6 U+30AD U+30B9 U+30C8, with no
//      "zig-poppler:" error from patch 0003's file opener. On Windows that
//      opener writes each data file to a delete-on-close zpd*.tmp in the
//      temp directory (no fmemopen there), so the text proves that path
//      works, and no zpd*.tmp may be left once the document is closed;
//   2. poppler::set_data_dir(<a directory that does not exist>) (the
//      document of 1. destroyed, so poppler's global parameters are
//      rebuilt): a set directory wins over the compiled-in copy, so the
//      font is rejected ("Missing language pack for 'Adobe-Japan1'
//      mapping") and no text comes out;
//   3. poppler::set_data_dir(<data dir>): the text again, from the files.
// <data dir> is argv[1]; without it, $PREFIX/zig-libs/<dir>/share/poppler
// ($PREFIX/Library/... on Windows): the recipe test's environment, where
// pkgtest runs it with no argument. Prints "OK" on success.
#include <poppler-document.h>
#include <poppler-global.h>
#include <poppler-page.h>
#include <poppler-version.h>

#include <cstdio>
#include <cstdlib>
#include <filesystem>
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

static std::vector<std::string> messages;

static void on_error(const std::string &msg, void *)
{
    std::printf("poppler: %s\n", msg.c_str());
    messages.push_back(msg);
}

// the Japanese text as UCS-2BE, the codes UniJIS-UCS2-H takes
static const char32_t want[] = { 0x65E5, 0x672C, 0x8A9E, 0x30C6, 0x30AD, 0x30B9, 0x30C8 };

static std::string make_pdf()
{
    std::string hex;
    for (char32_t c : want) {
        char b[8];
        std::snprintf(b, sizeof b, "%04X", static_cast<unsigned>(c));
        hex += b;
    }
    const std::string content = "BT /F1 16 Tf 10 40 Td <" + hex + "> Tj ET\n";
    const std::vector<std::string> objs = {
        "<< /Type /Catalog /Pages 2 0 R >>",
        "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
        "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 200 100] "
        "/Resources << /Font << /F1 4 0 R >> >> /Contents 7 0 R >>",
        // the Type0 font: predefined CMap, no ToUnicode
        "<< /Type /Font /Subtype /Type0 /BaseFont /KozMinPr6N-Regular "
        "/Encoding /UniJIS-UCS2-H /DescendantFonts [5 0 R] >>",
        // its CIDFont: Adobe-Japan1, not embedded (no FontFile*)
        "<< /Type /Font /Subtype /CIDFontType0 /BaseFont /KozMinPr6N-Regular "
        "/CIDSystemInfo << /Registry (Adobe) /Ordering (Japan1) /Supplement 6 >> "
        "/FontDescriptor 6 0 R /DW 1000 >>",
        "<< /Type /FontDescriptor /FontName /KozMinPr6N-Regular /Flags 4 "
        "/FontBBox [-437 -340 1147 1317] /ItalicAngle 0 /Ascent 1317 /Descent -349 "
        "/CapHeight 742 /StemV 80 >>",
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

// the page's text as code points, trailing white space dropped; false when
// the document does not load
static bool page_text(const std::string &pdf, std::u32string &out)
{
    out.clear();
    std::unique_ptr<poppler::document> doc(poppler::document::load_from_raw_data(pdf.data(), static_cast<int>(pdf.size())));
    if (!doc || doc->pages() != 1)
        return false;
    std::unique_ptr<poppler::page> pg(doc->create_page(0));
    if (!pg)
        return false;
    // poppler::ustring is UTF-16 (BMP only here)
    const poppler::ustring t = pg->text();
    for (auto c : t)
        out.push_back(static_cast<char32_t>(c));
    while (!out.empty() && (out.back() == U'\n' || out.back() == U'\r' || out.back() == U' ' || out.back() == U'\f'))
        out.pop_back();
    return true;
}

static void print_text(const char *label, const std::u32string &t)
{
    std::printf("%s: %zu code point(s):", label, t.size());
    for (char32_t c : t)
        std::printf(" U+%04X", static_cast<unsigned>(c));
    std::printf("\n");
}

static bool has_message(const char *needle)
{
    for (const auto &m : messages)
        if (m.find(needle) != std::string::npos)
            return true;
    return false;
}

#if defined(_WIN32)
// zpd*.tmp files in dir (patch 0003's Windows temporary files)
static size_t count_zpd(const std::filesystem::path &dir)
{
    size_t n = 0;
    std::error_code ec;
    for (const auto &e : std::filesystem::directory_iterator(dir, ec)) {
        const std::string name = e.path().filename().string();
        if (name.size() >= 7 && name.compare(0, 3, "zpd") == 0 && name.compare(name.size() - 4, 4, ".tmp") == 0)
            ++n;
    }
    return n;
}
#endif

int main(int argc, char **argv)
{
    poppler::set_debug_error_function(on_error, nullptr);
    std::printf("poppler version: %s\n", poppler::version_string().c_str());

#if defined(_WIN32)
    const char *envdir = "Library";
#    if defined(__aarch64__)
    const char *zigdir = "aarch64-windows-gnu";
#    else
    const char *zigdir = "x86_64-windows-gnu";
#    endif
#else
    const char *envdir = "";
#    if defined(__APPLE__) && defined(__aarch64__)
    const char *zigdir = "aarch64-macos";
#    elif defined(__APPLE__)
    const char *zigdir = "x86_64-macos";
#    elif defined(__aarch64__)
    const char *zigdir = "aarch64-linux-gnu";
#    else
    const char *zigdir = "x86_64-linux-gnu";
#    endif
    // nothing from the environment: the compiled-in copy is the only source
    unsetenv("CONDA_PREFIX");
#endif
    std::string dir;
    if (argc > 1) {
        dir = argv[1];
    } else if (const char *prefix = std::getenv("PREFIX")) {
        dir = (std::filesystem::path(prefix) / envdir / "zig-libs" / zigdir / "share" / "poppler").string();
    } else {
        std::printf("usage: %s <poppler-data dir> (or PREFIX set)\nFAIL\n", argv[0]);
        return 2;
    }
    std::printf("data dir: %s\n", dir.c_str());
    std::error_code ec;
    check(std::filesystem::is_regular_file(std::filesystem::path(dir) / "cMap" / "Adobe-Japan1" / "UniJIS-UCS2-H", ec), "<dir>/cMap/Adobe-Japan1/UniJIS-UCS2-H exists");
    check(std::filesystem::is_regular_file(std::filesystem::path(dir) / "cidToUnicode" / "Adobe-Japan1", ec), "<dir>/cidToUnicode/Adobe-Japan1 exists");

    const std::string pdf = make_pdf();
    const std::u32string expected(std::begin(want), std::end(want));

    // 1. no data directory: the compiled-in poppler-data
#if defined(_WIN32)
    const std::filesystem::path tmpdir = std::filesystem::temp_directory_path(ec);
    std::printf("temp directory: %s\n", tmpdir.string().c_str());
    const size_t tmp_before = count_zpd(tmpdir);
#endif
    std::u32string t;
    check(page_text(pdf, t), "load the PDF (no data directory)");
    print_text("text without set_data_dir", t);
    check(t == expected, "without set_data_dir (compiled-in data) the text is U+65E5 U+672C U+8A9E U+30C6 U+30AD U+30B9 U+30C8");
    check(!has_message("Adobe-Japan1"), "no missing-data message for Adobe-Japan1");
    check(!has_message("zig-poppler:"), "no error from the compiled-in data's file opener");
#if defined(_WIN32)
    const size_t tmp_after = count_zpd(tmpdir);
    std::printf("zpd*.tmp in the temp directory: %zu before, %zu after\n", tmp_before, tmp_after);
    check(tmp_after <= tmp_before, "no zpd*.tmp temporary file left after the document is closed");
#endif

    // 2. a set (missing) data directory wins over the compiled-in copy
    const std::string missing = (std::filesystem::path(dir) / "no-such-dir").string();
    check(!std::filesystem::exists(missing, ec), "<dir>/no-such-dir does not exist");
    check(poppler::set_data_dir(missing), "poppler::set_data_dir(<dir>/no-such-dir) accepted");
    check(page_text(pdf, t), "load the PDF (missing data directory)");
    print_text("text with a missing data directory", t);
    check(t != expected, "with set_data_dir(<missing>) the CJK text is not extracted");
    check(has_message("Adobe-Japan1"), "poppler reported the missing Adobe-Japan1 data");

    // 3. the real data directory (no document is alive, so it takes effect)
    check(poppler::set_data_dir(dir), "poppler::set_data_dir(<dir>) accepted");
    check(page_text(pdf, t), "load the PDF (with the data directory)");
    print_text("text with set_data_dir", t);
    check(t == expected, "with set_data_dir the text is U+65E5 U+672C U+8A9E U+30C6 U+30AD U+30B9 U+30C8");

    std::printf("%s\n", fails == 0 ? "OK" : "FAIL");
    return fails == 0 ? 0 : 1;
}
