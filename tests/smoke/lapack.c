/* zig-lapack smoke (slice11 D328): single and double precision solves,
   a Cholesky factor, symmetric eigenvalues and a single precision matrix
   product through the Fortran interface, as CRAN's float calls them.
   Prints OK on success. */
#include <stdio.h>
#include <math.h>
extern void sgesv_(const int *n, const int *nrhs, float *a, const int *lda, int *ipiv, float *b, const int *ldb, int *info);
extern void dgesv_(const int *n, const int *nrhs, double *a, const int *lda, int *ipiv, double *b, const int *ldb, int *info);
extern void spotrf_(const char *uplo, const int *n, float *a, const int *lda, int *info, size_t);
extern void ssyevd_(const char *jobz, const char *uplo, const int *n, float *a, const int *lda, float *w, float *work, const int *lwork, int *iwork, const int *liwork, int *info, size_t, size_t);
extern void sgemm_(const char *ta, const char *tb, const int *m, const int *n, const int *k, const float *al, const float *a, const int *lda, const float *b, const int *ldb, const float *be, float *c, const int *ldc, size_t, size_t);
int main(void) {
  int n = 3, one = 1, ipiv[3], info, bad = 0;
  float a[9] = {4, 1, 0, 1, 3, 1, 0, 1, 2}, b[3] = {5, 5, 3};          /* x = 1,1,1 */
  sgesv_(&n, &one, a, &n, ipiv, b, &n, &info);
  for (int i = 0; i < 3; i++) bad |= fabsf(b[i] - 1.0f) > 1e-5f; bad |= info != 0;
  double da[9] = {4, 1, 0, 1, 3, 1, 0, 1, 2}, db[3] = {5, 5, 3};
  dgesv_(&n, &one, da, &n, ipiv, db, &n, &info);
  for (int i = 0; i < 3; i++) bad |= fabs(db[i] - 1.0) > 1e-12; bad |= info != 0;
  float c[9] = {4, 1, 0, 1, 3, 1, 0, 1, 2};
  spotrf_("L", &n, c, &n, &info, 1); bad |= info != 0 || fabsf(c[0] - 2.0f) > 1e-6f;
  float e[9] = {2, 0, 0, 0, 3, 0, 0, 0, 1}, w[3], work[64]; int iwork[32], lw = 64, liw = 32;
  ssyevd_("N", "L", &n, e, &n, w, work, &lw, iwork, &liw, &info, 1, 1);
  bad |= info != 0 || fabsf(w[0] - 1) > 1e-6f || fabsf(w[2] - 3) > 1e-6f;
  float x[4] = {1, 2, 3, 4}, y[4] = {1, 0, 0, 1}, z[4]; float al = 1, be = 0; int m = 2;
  sgemm_("N", "N", &m, &m, &m, &al, x, &m, y, &m, &be, z, &m, 1, 1); bad |= z[3] != 4;
  printf("lapack: sgesv %g %g %g, dgesv, spotrf %g, ssyevd %g..%g, sgemm %g\n%s\n", b[0], b[1], b[2], c[0], w[0], w[2], z[3], bad ? "FAIL" : "OK");
  return bad;
}
