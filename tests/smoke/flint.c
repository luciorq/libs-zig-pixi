/* zig-flint smoke test: integers (30!, the factors of 2^64 + 1), a
   polynomial power large enough for FLINT's fast multiplication, ball
   arithmetic (pi, Gamma(1/2)^2 = pi) and its MPFR interface, the thread
   pool (flint_parallel_do: pthreads, winpthreads on Windows), the
   thread-safe build options, and the header against the library version;
   prints OK. */
#include <stdio.h>
#include <string.h>
#include <mpfr.h>
#include <flint/flint.h>
#include <flint/fmpz.h>
#include <flint/fmpz_factor.h>
#include <flint/fmpz_poly.h>
#include <flint/arb.h>
#include <flint/arf.h>
#include <flint/thread_support.h>

static int fails = 0;

static void check(int ok, const char *what) {
    if (!ok) {
        printf("FAIL: %s\n", what);
        fails++;
    }
}

static void square(slong i, void *args) {
    slong *v = (slong *) args;
    v[i] = i * i;
}

int main(void) {
    char *s;
    int ok;
    slong i, v[64];
    fmpz_t n, m;
    fmpz_factor_t fac;
    fmpz_poly_t p, q;
    arb_t pi, x, g;
    mpfr_t a, b;

    check(strcmp(flint_version, FLINT_VERSION) == 0, "library version differs from the header's FLINT_VERSION");

    /* thread-safe (TLS) with the pthread thread pool: the recipe's
       configure options, recorded in flint-config.h */
#if !FLINT_USES_TLS
    check(0, "FLINT_USES_TLS is not set");
#endif
#if !FLINT_USES_PTHREAD
    check(0, "FLINT_USES_PTHREAD is not set");
#endif

    fmpz_init(n);
    fmpz_init(m);

    /* 30! */
    fmpz_fac_ui(n, 30);
    s = fmpz_get_str(NULL, 10, n);
    check(strcmp(s, "265252859812191058636308480000000") == 0, "30!");
    flint_free(s);

    /* 2^64 + 1 = 274177 * 67280421310721 */
    fmpz_one(n);
    fmpz_mul_2exp(n, n, 64);
    fmpz_add_ui(n, n, 1);
    fmpz_factor_init(fac);
    fmpz_factor(fac, n);
    ok = fac->num == 2 && fac->exp[0] == 1 && fac->exp[1] == 1;
    if (ok) {
        char *f0 = fmpz_get_str(NULL, 10, fac->p + 0);
        char *f1 = fmpz_get_str(NULL, 10, fac->p + 1);
        ok = strcmp(f0, "274177") == 0 && strcmp(f1, "67280421310721") == 0;
        flint_free(f0);
        flint_free(f1);
    }
    check(ok, "the factors of 2^64 + 1");
    fmpz_factor_clear(fac);

    /* (x + 1)^3000 at x = 1 is 2^3000 */
    fmpz_poly_init(p);
    fmpz_poly_init(q);
    fmpz_poly_set_coeff_ui(p, 0, 1);
    fmpz_poly_set_coeff_ui(p, 1, 1);
    fmpz_poly_pow(q, p, 3000);
    fmpz_one(m);
    fmpz_poly_evaluate_fmpz(n, q, m);
    fmpz_mul_2exp(m, m, 3000);
    check(fmpz_equal(n, m), "(x + 1)^3000 at 1");
    fmpz_poly_clear(p);
    fmpz_poly_clear(q);

    /* pi to 256 bits, against MPFR's */
    arb_init(pi);
    arb_init(x);
    arb_init(g);
    arb_const_pi(pi, 256);
    s = arb_get_str(pi, 50, ARB_STR_NO_RADIUS);
    check(strncmp(s, "3.14159265358979323846264338327950288419716939937", 49) == 0, "pi as a string");
    printf("pi = %s\n", s);
    flint_free(s);
    mpfr_init2(a, 256);
    mpfr_init2(b, 256);
    arf_get_mpfr(a, arb_midref(pi), MPFR_RNDN);
    mpfr_const_pi(b, MPFR_RNDN);
    mpfr_sub(a, a, b, MPFR_RNDN);
    check(mpfr_zero_p(a) || mpfr_get_exp(a) < -240, "pi against mpfr_const_pi");
    mpfr_clear(a);
    mpfr_clear(b);

    /* Gamma(1/2)^2 = pi */
    arb_set_d(x, 0.5);
    arb_gamma(g, x, 256);
    arb_sqr(g, g, 256);
    check(arb_overlaps(g, pi), "Gamma(1/2)^2 overlaps pi");
    arb_clear(pi);
    arb_clear(x);
    arb_clear(g);

    /* the thread pool */
    flint_set_num_threads(4);
    check(flint_get_num_threads() == 4, "flint_get_num_threads() after flint_set_num_threads(4)");
    for (i = 0; i < 64; i++) v[i] = -1;
    flint_parallel_do(square, v, 64, 4, FLINT_PARALLEL_UNIFORM);
    ok = 1;
    for (i = 0; i < 64; i++) ok = ok && v[i] == i * i;
    check(ok, "flint_parallel_do over 64 items on 4 threads");

    fmpz_clear(n);
    fmpz_clear(m);
    printf("flint %s (mpfr %s, gmp %s), %d bits, fft_small %s\n", flint_version,
           mpfr_get_version(), gmp_version, FLINT_BITS,
#if FLINT_HAVE_FFT_SMALL
           "yes"
#else
           "no"
#endif
    );
    flint_cleanup_master();
    if (fails) return 1;
    puts("OK");
    return 0;
}
