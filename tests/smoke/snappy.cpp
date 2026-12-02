// zig-snappy smoke test: snappy::Compress/Uncompress and the C interface
// (snappy_compress/snappy_uncompress) round trips, IsValidCompressedBuffer;
// prints OK.
#include <cstdio>
#include <cstring>
#include <string>
#include <snappy.h>
#include <snappy-c.h>

int main() {
    std::string text;
    for (int i = 0; text.size() < 4000; ++i) {
        char line[80];
        std::snprintf(line, sizeof line, "zig-snappy smoke test line %4d: the quick brown fox.\n", i);
        text += line;
    }

    std::string packed;
    size_t packed_len = snappy::Compress(text.data(), text.size(), &packed);
    if (packed_len == 0 || packed_len >= text.size() || packed.size() != packed_len) {
        std::printf("FAIL: snappy::Compress gave %zu for %zu bytes\n", packed_len, text.size());
        return 1;
    }
    if (!snappy::IsValidCompressedBuffer(packed.data(), packed.size())) {
        std::puts("FAIL: IsValidCompressedBuffer");
        return 1;
    }
    std::string unpacked;
    if (!snappy::Uncompress(packed.data(), packed.size(), &unpacked) || unpacked != text) {
        std::puts("FAIL: C++ round trip differs");
        return 1;
    }

    size_t c_len = snappy_max_compressed_length(text.size());
    std::string c_packed(c_len, '\0');
    if (snappy_compress(text.data(), text.size(), &c_packed[0], &c_len) != SNAPPY_OK) {
        std::puts("FAIL: snappy_compress");
        return 1;
    }
    size_t c_out = 0;
    if (snappy_uncompressed_length(c_packed.data(), c_len, &c_out) != SNAPPY_OK || c_out != text.size()) {
        std::puts("FAIL: snappy_uncompressed_length");
        return 1;
    }
    std::string c_unpacked(c_out, '\0');
    if (snappy_uncompress(c_packed.data(), c_len, &c_unpacked[0], &c_out) != SNAPPY_OK || c_unpacked != text) {
        std::puts("FAIL: C round trip differs");
        return 1;
    }
    std::printf("snappy: %zu -> %zu -> %zu bytes\n", text.size(), packed_len, unpacked.size());
    std::puts("OK");
    return 0;
}
