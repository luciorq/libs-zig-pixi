// zig-coinutils smoke test: a packed matrix product, an LU solve
// (CoinFactorization, no LAPACK), and a small model written as MPS
// through gzip and through bzip2 and read back (zig-zlib, zig-bzip2),
// prints OK. The MPS files go to the working directory and are removed.
#include <CoinUtilsConfig.h>
#include <CoinPackedMatrix.hpp>
#include <CoinFactorization.hpp>
#include <CoinIndexedVector.hpp>
#include <CoinMpsIO.hpp>
#include <CoinFileIO.hpp>
#include <cmath>
#include <cstdio>
#include <cstring>

static bool near(double a, double b) { return std::fabs(a - b) < 1e-9; }

// the first bytes of a file, to see that writeMps compressed it
static bool starts_with(const char *path, const char *magic, size_t n) {
    std::FILE *f = std::fopen(path, "rb");
    if (!f) return false;
    char buf[4] = {0, 0, 0, 0};
    size_t got = std::fread(buf, 1, n, f);
    std::fclose(f);
    return got == n && std::memcmp(buf, magic, n) == 0;
}

static bool roundtrip(const CoinPackedMatrix &m, int compression, const char *written,
                      const char *magic, size_t n) {
    double collb[3] = {0, 0, 0}, colub[3] = {10, 10, 10}, obj[3] = {1, 2, 3};
    CoinMpsIO io;
    io.messageHandler()->setLogLevel(0);
    double inf = io.getInfinity();
    double rowlb[2] = {-inf, 1}, rowub[2] = {4, inf};
    char integrality[3] = {0, 1, 0};
    io.setMpsData(m, inf, collb, colub, obj, integrality, rowlb, rowub,
                  static_cast<char const *const *>(NULL), static_cast<char const *const *>(NULL));
    if (io.writeMps("coinutils-smoke.mps", compression) != 0) {
        std::printf("FAIL: writeMps(compression %d)\n", compression);
        return false;
    }
    if (!starts_with(written, magic, n)) {
        std::printf("FAIL: %s is not compressed (compression %d)\n", written, compression);
        return false;
    }
    CoinMpsIO in;
    in.messageHandler()->setLogLevel(0);
    int err = in.readMps(written, "");
    std::remove(written);
    if (err != 0) {
        std::printf("FAIL: readMps(%s) returned %d\n", written, err);
        return false;
    }
    const CoinPackedMatrix *r = in.getMatrixByCol();
    bool ok = r != NULL && in.getNumRows() == 2 && in.getNumCols() == 3 && r->getNumElements() == 4 &&
              near(in.getObjCoefficients()[2], 3) && near(in.getRowUpper()[0], 4) &&
              near(in.getRowLower()[1], 1) && !in.isInteger(0) && in.isInteger(1);
    std::printf("%s: read back, %d x %d, %d elements\n", written, in.getNumRows(), in.getNumCols(),
                r != NULL ? r->getNumElements() : -1);
    return ok;
}

int main() {
    // [1 2 0; 0 3 4] from triplets, column ordered
    int rows[] = {0, 0, 1, 1}, cols[] = {0, 1, 1, 2};
    double els[] = {1, 2, 3, 4};
    CoinPackedMatrix m(true, rows, cols, els, 4);
    double x[3] = {1, 1, 1}, y[2] = {0, 0};
    m.times(x, y);
    if (m.getNumRows() != 2 || m.getNumCols() != 3 || !near(y[0], 3) || !near(y[1], 7)) {
        std::printf("FAIL: M*x = (%g, %g), want (3, 7)\n", y[0], y[1]);
        return 1;
    }

    // B = [2 1; 1 3], solve B z = (3, 5): z = (0.8, 1.4)
    int brows[] = {0, 1, 0, 1}, bcols[] = {0, 0, 1, 1};
    double bels[] = {2, 1, 1, 3};
    CoinPackedMatrix b(true, brows, bcols, bels, 4);
    CoinFactorization f;
    f.messageLevel(0);
    int rowIsBasic[2] = {-1, -1}, columnIsBasic[2] = {1, 1};
    if (f.factorize(b, rowIsBasic, columnIsBasic) != 0) {
        std::printf("FAIL: factorization\n");
        return 1;
    }
    CoinIndexedVector rhs, work;
    rhs.reserve(2);
    work.reserve(2);
    rhs.insert(0, 3);
    rhs.insert(1, 5);
    f.updateColumn(&work, &rhs);
    // the solution is indexed by pivot row; columnIsBasic now holds each
    // column's pivot row
    double z0 = rhs.denseVector()[columnIsBasic[0]], z1 = rhs.denseVector()[columnIsBasic[1]];
    if (!near(z0, 0.8) || !near(z1, 1.4)) {
        std::printf("FAIL: B\\(3,5) = (%g, %g), want (0.8, 1.4)\n", z0, z1);
        return 1;
    }

    if (!CoinFileInput::haveGzipSupport() || !CoinFileInput::haveBzip2Support()) {
        std::printf("FAIL: gzip %d, bzip2 %d\n", CoinFileInput::haveGzipSupport(),
                    CoinFileInput::haveBzip2Support());
        return 1;
    }
    if (!roundtrip(m, 1, "coinutils-smoke.mps.gz", "\x1f\x8b", 2) ||
        !roundtrip(m, 2, "coinutils-smoke.mps.bz2", "BZh", 3))
        return 1;

    std::printf("CoinUtils %s: M*x = (%g, %g), B\\b = (%g, %g)\nOK\n", COINUTILS_VERSION, y[0],
                y[1], z0, z1);
    return 0;
}
