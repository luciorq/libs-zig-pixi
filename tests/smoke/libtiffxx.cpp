// zig-libtiff smoke test for libtiffxx, the C++ stream API (slice5 D155;
// CRAN unigd writes TIFFs this way): an 8-bit RGB image written with
// TIFFStreamOpen to a std::ostringstream, uncompressed and with LZW and
// Deflate, read back with TIFFStreamOpen from a std::istringstream over
// the same bytes and compared exactly, scanline by scanline. No file, no
// network. Prints OK.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <sstream>
#include <string>
#include <vector>
#include <tiffio.hxx>

namespace {

constexpr uint32_t W = 64;
constexpr uint32_t H = 48;
int failures = 0;

void check(bool ok, const char *what, const char *codec) {
    if (!ok) {
        std::printf("FAIL: %s: %s\n", codec, what);
        failures++;
    }
}

uint8_t pixel(uint32_t x, uint32_t y, int c) {
    return static_cast<uint8_t>(c == 0 ? x * 4 : c == 1 ? y * 5 : (x ^ y) * 3);
}

void roundtrip(uint16_t comp, const char *name) {
    std::ostringstream out;
    TIFF *tif = TIFFStreamOpen(name, static_cast<std::ostream *>(&out));
    check(tif != nullptr, "TIFFStreamOpen ostream", name);
    if (!tif) return;
    TIFFSetField(tif, TIFFTAG_IMAGEWIDTH, W);
    TIFFSetField(tif, TIFFTAG_IMAGELENGTH, H);
    TIFFSetField(tif, TIFFTAG_SAMPLESPERPIXEL, 3);
    TIFFSetField(tif, TIFFTAG_BITSPERSAMPLE, 8);
    TIFFSetField(tif, TIFFTAG_PHOTOMETRIC, PHOTOMETRIC_RGB);
    TIFFSetField(tif, TIFFTAG_PLANARCONFIG, PLANARCONFIG_CONTIG);
    TIFFSetField(tif, TIFFTAG_ROWSPERSTRIP, 8);
    TIFFSetField(tif, TIFFTAG_COMPRESSION, comp);
    std::vector<uint8_t> row(W * 3);
    for (uint32_t y = 0; y < H; y++) {
        for (uint32_t x = 0; x < W; x++)
            for (int c = 0; c < 3; c++) row[x * 3 + c] = pixel(x, y, c);
        check(TIFFWriteScanline(tif, row.data(), y, 0) == 1, "TIFFWriteScanline", name);
    }
    TIFFClose(tif);
    const std::string bytes = out.str();
    check(bytes.size() > 8 && (bytes.compare(0, 2, "II") == 0 || bytes.compare(0, 2, "MM") == 0),
          "stream holds a TIFF header", name);

    std::istringstream in(bytes);
    tif = TIFFStreamOpen(name, static_cast<std::istream *>(&in));
    check(tif != nullptr, "TIFFStreamOpen istream", name);
    if (!tif) return;
    uint32_t w = 0, h = 0;
    uint16_t c = 0, spp = 0;
    TIFFGetField(tif, TIFFTAG_IMAGEWIDTH, &w);
    TIFFGetField(tif, TIFFTAG_IMAGELENGTH, &h);
    TIFFGetField(tif, TIFFTAG_COMPRESSION, &c);
    TIFFGetField(tif, TIFFTAG_SAMPLESPERPIXEL, &spp);
    check(w == W && h == H && spp == 3, "size and samples read back", name);
    check(c == comp, "compression tag read back", name);
    int bad = 0;
    for (uint32_t y = 0; y < H && w == W; y++) {
        if (TIFFReadScanline(tif, row.data(), y, 0) != 1) {
            bad++;
            continue;
        }
        for (uint32_t x = 0; x < W; x++)
            for (int k = 0; k < 3; k++)
                if (row[x * 3 + k] != pixel(x, y, k)) bad++;
    }
    check(bad == 0, "pixels read back equal", name);
    TIFFClose(tif);
    std::printf("%s: %zu bytes, %s\n", name, bytes.size(), bad == 0 ? "equal" : "DIFFER");
}

} // namespace

int main() {
    std::printf("%s\n", TIFFGetVersion());
    roundtrip(COMPRESSION_NONE, "none");
    roundtrip(COMPRESSION_LZW, "lzw");
    roundtrip(COMPRESSION_ADOBE_DEFLATE, "deflate");
    if (failures) {
        std::printf("%d failure(s)\n", failures);
        return 1;
    }
    std::printf("OK\n");
    return 0;
}
