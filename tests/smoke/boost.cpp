// zig-boost smoke test (headers only, links libc++ and zig-zlib's libz.a):
// Boost.Math's beta distribution (CRAN impARI's
// boost/math/distributions/beta.hpp), Boost.CRC against zlib's crc32(),
// boost::shared_ptr (QuantLib's default pointer); prints OK.
#include <cmath>
#include <cstdio>
#include <cstring>

#include <boost/crc.hpp>
#include <boost/math/distributions/beta.hpp>
#include <boost/math/special_functions/gamma.hpp>
#include <boost/shared_ptr.hpp>
#include <boost/make_shared.hpp>
#include <boost/version.hpp>
#include <zlib.h>

struct Shape {
    long area(int, double) const { return 0; }
};

int main() {
    int bad = 0;

    // Beta(2, 3): CDF(x) = 6x^2 - 8x^3 + 3x^4, 0.6875 at x = 0.5
    boost::math::beta_distribution<double> b(2.0, 3.0);
    double p = boost::math::cdf(b, 0.5);
    double q = boost::math::quantile(b, 0.6875);
    double m = boost::math::mean(b);
    std::printf("beta(2,3): cdf(0.5) = %.12f, quantile(0.6875) = %.12f, mean = %.6f\n", p, q, m);
    if (std::fabs(p - 0.6875) > 1e-12 || std::fabs(q - 0.5) > 1e-10 || std::fabs(m - 0.4) > 1e-12) {
        std::printf("FAIL: Boost.Math beta distribution\n");
        bad = 1;
    }
    // an out-of-domain argument throws (Boost.Math's default error policy)
    bool threw = false;
    try {
        (void)boost::math::cdf(b, 1.5);
    } catch (const std::domain_error &) {
        threw = true;
    }
    if (!threw) {
        std::printf("FAIL: cdf(beta, 1.5) did not throw std::domain_error\n");
        bad = 1;
    }
    double g = boost::math::tgamma(5.0);
    if (std::fabs(g - 24.0) > 1e-12) {
        std::printf("FAIL: tgamma(5) = %.15g\n", g);
        bad = 1;
    }

    // the CRC-32 check value of "123456789", Boost.CRC and zlib alike
    const char *text = "123456789";
    boost::crc_32_type crc;
    crc.process_bytes(text, std::strlen(text));
    unsigned long zc = crc32(0L, reinterpret_cast<const Bytef *>(text), (uInt)std::strlen(text));
    std::printf("crc32: boost %08lx, zlib %08lx\n", (unsigned long)crc.checksum(), zc);
    if (crc.checksum() != 0xCBF43926u || zc != 0xCBF43926ul) {
        std::printf("FAIL: CRC-32 check value\n");
        bad = 1;
    }

    boost::shared_ptr<Shape> s = boost::make_shared<Shape>();
    boost::shared_ptr<Shape> t = s;
    if (s.use_count() != 2) {
        std::printf("FAIL: shared_ptr use_count %ld\n", s.use_count());
        bad = 1;
    }

    std::printf("Boost %d.%d.%d (BOOST_LIB_VERSION %s)\n", BOOST_VERSION / 100000, BOOST_VERSION / 100 % 1000,
                BOOST_VERSION % 100, BOOST_LIB_VERSION);
    if (bad) return 1;
    std::printf("OK\n");
    return 0;
}
