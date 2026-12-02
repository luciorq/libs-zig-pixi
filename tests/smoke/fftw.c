/* zig-fftw smoke test: in each precision (double: fftw3.pc, float:
   fftw3f.pc, long double: fftw3l.pc) a 16-point complex DFT of a cosine
   against the known answer (n/2 in bins 1 and n-1, zero elsewhere), the
   inverse back to n times the input, and a real-to-complex transform;
   the threads API combined into the archives (init_threads,
   plan_with_nthreads(2)). Prints each double/float plan (it names the SIMD
   codelets picked at run time); the plan string is plain malloc'd and goes
   to free() as the FFTW manual says: fftw_free on it corrupts the heap
   with --with-our-malloc (win-64, slice4 S4-F8). Offline; prints OK. */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <fftw3.h>

#define N 16
static const double PI = 3.14159265358979323846;

#define DFT_TEST(P, R, TOL, NAME, PRINT)                                        \
    static int test_##P(void) {                                                 \
        int ok = 1;                                                             \
        if (!P##_init_threads()) {                                              \
            printf("FAIL: " NAME " init_threads\n");                            \
            return 0;                                                           \
        }                                                                       \
        P##_plan_with_nthreads(2);                                              \
        P##_complex *in = P##_alloc_complex(N), *out = P##_alloc_complex(N);    \
        P##_plan f = P##_plan_dft_1d(N, in, out, FFTW_FORWARD, FFTW_ESTIMATE);  \
        P##_plan b = P##_plan_dft_1d(N, out, in, FFTW_BACKWARD, FFTW_ESTIMATE); \
        for (int i = 0; i < N; i++) {                                           \
            in[i][0] = (R)cos(2 * PI * i / N);                                  \
            in[i][1] = 0;                                                       \
        }                                                                       \
        P##_execute(f);                                                         \
        for (int k = 0; k < N; k++) {                                           \
            double want = (k == 1 || k == N - 1) ? N / 2.0 : 0.0;               \
            if (fabs((double)out[k][0] - want) > TOL                            \
                || fabs((double)out[k][1]) > TOL) {                             \
                printf("FAIL: " NAME " bin %d: %g %g, want %g\n", k,            \
                       (double)out[k][0], (double)out[k][1], want);             \
                ok = 0;                                                         \
            }                                                                   \
        }                                                                       \
        P##_execute(b);                                                         \
        for (int i = 0; i < N; i++)                                             \
            if (fabs((double)in[i][0] / N - cos(2 * PI * i / N)) > TOL) {       \
                printf("FAIL: " NAME " inverse at %d\n", i);                    \
                ok = 0;                                                         \
                break;                                                          \
            }                                                                   \
        if (PRINT) {                                                            \
            char *s = P##_sprint_plan(f);                                       \
            printf(NAME " plan: %s\n", s ? s : "(null)");                       \
            free(s); /* malloc'd (api/print-plan.c), not P##_free */            \
        }                                                                       \
        R *rin = P##_alloc_real(N);                                             \
        P##_plan r = P##_plan_dft_r2c_1d(N, rin, out, FFTW_ESTIMATE);           \
        for (int i = 0; i < N; i++) rin[i] = 1;                                 \
        P##_execute(r);                                                         \
        if (fabs((double)out[0][0] - N) > TOL || fabs((double)out[1][0]) > TOL) { \
            printf("FAIL: " NAME " r2c\n");                                     \
            ok = 0;                                                             \
        }                                                                       \
        P##_destroy_plan(f);                                                    \
        P##_destroy_plan(b);                                                    \
        P##_destroy_plan(r);                                                    \
        P##_free(in);                                                           \
        P##_free(out);                                                          \
        P##_free(rin);                                                          \
        P##_cleanup_threads();                                                  \
        printf(NAME ": %s\n", ok ? "ok" : "FAILED");                            \
        return ok;                                                              \
    }

DFT_TEST(fftw, double, 1e-9, "double", 1)
DFT_TEST(fftwf, float, 1e-4, "float", 1)
DFT_TEST(fftwl, long double, 1e-9, "long double", 0)

int main(void) {
    printf("%s\n", fftw_version);
    int ok = test_fftw();
    ok &= test_fftwf();
    ok &= test_fftwl();
    if (!ok) return 1;
    printf("OK\n");
    return 0;
}
