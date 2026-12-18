/* zig-openblas smoke (static archive, through openblas.pc; pkgtest2):
   the Fortran names R's BLAS dispatcher takes (LP64, hidden CHARACTER
   lengths as size_t at the end), zdotc_/zdotu_ returning the complex
   value as a struct, CBLAS, and OpenBLAS's own controls. Prints OK. */
#include <stdio.h>
#include <string.h>
#include <stddef.h>
#include <math.h>
#include <cblas.h>

typedef struct { double r, i; } zcomplex;

void dgemm_(const char *ta, const char *tb, const int *m, const int *n, const int *k,
            const double *alpha, const double *a, const int *lda, const double *b, const int *ldb,
            const double *beta, double *c, const int *ldc, size_t lta, size_t ltb);
double ddot_(const int *n, const double *x, const int *incx, const double *y, const int *incy);
zcomplex zdotc_(const int *n, const double *x, const int *incx, const double *y, const int *incy);
zcomplex zdotu_(const int *n, const double *x, const int *incx, const double *y, const int *incy);
int idamax_(const int *n, const double *x, const int *incx);
int lsame_(const char *a, const char *b, size_t la, size_t lb);

static int fails = 0;
static void check(int ok, const char *what) {
  if (!ok) { printf("FAIL %s\n", what); fails++; }
}

int main(void) {
  /* column-major 2x3 * 3x2 */
  const double a[6] = {1, 4, 2, 5, 3, 6}, b[6] = {7, 9, 11, 8, 10, 12};
  double c[4] = {0, 0, 0, 0}, c2[4] = {0, 0, 0, 0};
  const int m = 2, n = 2, k = 3, one = 1, three = 3;
  const double alpha = 1.0, beta = 0.0;
  dgemm_("N", "N", &m, &n, &k, &alpha, a, &m, b, &k, &beta, c, &m, 1, 1);
  check(c[0] == 58 && c[1] == 139 && c[2] == 64 && c[3] == 154, "dgemm_");
  cblas_dgemm(CblasColMajor, CblasNoTrans, CblasNoTrans, 2, 2, 3, 1.0, a, 2, b, 3, 0.0, c2, 2);
  check(memcmp(c, c2, sizeof c) == 0, "cblas_dgemm");

  const double x[3] = {1, 2, 3}, y[3] = {4, -5, 6};
  check(ddot_(&three, x, &one, y, &one) == 12.0, "ddot_");
  check(idamax_(&three, y, &one) == 3, "idamax_");
  check(lsame_("n", "N", 1, 1) != 0, "lsame_");

  /* (1+2i, 3-1i) and (2-1i, -1+4i) */
  const double zx[4] = {1, 2, 3, -1}, zy[4] = {2, -1, -1, 4};
  const int two = 2;
  zcomplex u = zdotu_(&two, zx, &one, zy, &one);
  zcomplex v = zdotc_(&two, zx, &one, zy, &one);
  /* u = (1+2i)(2-i) + (3-i)(-1+4i) = (4+3i) + (1+13i) = 5+16i
     v = (1-2i)(2-i) + (3+i)(-1+4i) = (0-5i) + (-7+11i) = -7+6i */
  check(u.r == 5 && u.i == 16, "zdotu_ (struct return)");
  check(v.r == -7 && v.i == 6, "zdotc_ (struct return)");

  openblas_set_num_threads(2);
  printf("config: %s\n", openblas_get_config());
  printf("core: %s, threads %d\n", openblas_get_corename(), openblas_get_num_threads());
  check(strstr(openblas_get_config(), "DYNAMIC_ARCH") != NULL, "DYNAMIC_ARCH in openblas_get_config");
  if (fails) return 1;
  printf("OK\n");
  return 0;
}
