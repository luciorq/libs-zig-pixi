/* zig-openblas shared library test (tests/openblas-shared.zig runs it):
   loads libopenblas_zig by the full path in argv[1] as R's BLAS
   dispatcher does (dlopen RTLD_NOW|RTLD_LOCAL; LoadLibraryExW on
   Windows), resolves the 77 BLAS names the dispatcher takes (R 4.6.2's
   Rblas.def plus dsdot_), and calls dgemm_, zdotc_ and zdotu_ (complex
   result returned as a struct) and OpenBLAS's controls through it.
   Prints the missing names, the core and OK. */
#include <stdio.h>
#include <stddef.h>
#include <string.h>
#include <stdlib.h>
#ifdef _WIN32
#include <windows.h>
typedef HMODULE lib_t;
static lib_t lib_open(const char *p) {
  wchar_t w[4096];
  if (!MultiByteToWideChar(CP_UTF8, 0, p, -1, w, 4096)) return NULL;
  return LoadLibraryExW(w, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
}
static void *lib_sym(lib_t h, const char *n) { return (void *)GetProcAddress(h, n); }
#else
#include <dlfcn.h>
typedef void *lib_t;
static lib_t lib_open(const char *p) { return dlopen(p, RTLD_NOW | RTLD_LOCAL); }
static void *lib_sym(lib_t h, const char *n) { return dlsym(h, n); }
#endif

static const char *names[] = {
  "dasum_", "daxpy_", "dcabs1_", "dcopy_", "ddot_", "dgbmv_", "dgemm_", "dgemmtr_", "dgemv_",
  "dger_", "dnrm2_", "drot_", "drotg_", "drotm_", "drotmg_", "dsbmv_", "dscal_", "dsdot_",
  "dspmv_", "dspr2_", "dspr_", "dswap_", "dsymm_", "dsymv_", "dsyr2_", "dsyr2k_", "dsyr_",
  "dsyrk_", "dtbmv_", "dtbsv_", "dtpmv_", "dtpsv_", "dtrmm_", "dtrmv_", "dtrsm_", "dtrsv_",
  "dzasum_", "dznrm2_", "idamax_", "izamax_", "lsame_", "zaxpy_", "zcopy_", "zdotc_", "zdotu_",
  "zdrot_", "zdscal_", "zgbmv_", "zgemm_", "zgemmtr_", "zgemv_", "zgerc_", "zgeru_", "zhbmv_",
  "zhemm_", "zhemv_", "zher2_", "zher2k_", "zher_", "zherk_", "zhpmv_", "zhpr2_", "zhpr_",
  "zrotg_", "zscal_", "zswap_", "zsymm_", "zsyr2k_", "zsyrk_", "ztbmv_", "ztbsv_", "ztpmv_",
  "ztpsv_", "ztrmm_", "ztrmv_", "ztrsm_", "ztrsv_",
};

typedef struct { double r, i; } zcomplex;
typedef void (*dgemm_t)(const char *, const char *, const int *, const int *, const int *,
                        const double *, const double *, const int *, const double *, const int *,
                        const double *, double *, const int *, size_t, size_t);
typedef zcomplex (*zdot_t)(const int *, const double *, const int *, const double *, const int *);
typedef char *(*str_t)(void);
typedef void (*setn_t)(int);
typedef int (*getn_t)(void);

int main(int argc, char **argv) {
  if (argc != 2) { fprintf(stderr, "usage: openblas-dl <path to libopenblas_zig>\n"); return 2; }
  lib_t h = lib_open(argv[1]);
  if (!h) {
#ifdef _WIN32
    printf("FAIL load %s (error %lu)\n", argv[1], (unsigned long)GetLastError());
#else
    printf("FAIL load %s: %s\n", argv[1], dlerror());
#endif
    return 1;
  }
  int fails = 0, missing = 0, total = (int)(sizeof names / sizeof names[0]);
  for (int i = 0; i < total; i++)
    if (!lib_sym(h, names[i])) { printf("missing: %s\n", names[i]); missing++; }
  printf("names: %d of %d resolved\n", total - missing, total);
  if (missing) fails++;

  dgemm_t dgemm = (dgemm_t)lib_sym(h, "dgemm_");
  zdot_t zdotc = (zdot_t)lib_sym(h, "zdotc_"), zdotu = (zdot_t)lib_sym(h, "zdotu_");
  str_t corename = (str_t)lib_sym(h, "openblas_get_corename");
  str_t config = (str_t)lib_sym(h, "openblas_get_config");
  setn_t setn = (setn_t)lib_sym(h, "openblas_set_num_threads");
  getn_t getn = (getn_t)lib_sym(h, "openblas_get_num_threads");
  if (!dgemm || !zdotc || !zdotu || !corename || !config || !setn || !getn) {
    printf("FAIL dgemm_, zdotc_, zdotu_ or openblas_* not found\n");
    return 1;
  }
  const double a[6] = {1, 4, 2, 5, 3, 6}, b[6] = {7, 9, 11, 8, 10, 12};
  double c[4] = {0, 0, 0, 0};
  const int m = 2, n = 2, k = 3, one = 1, two = 2;
  const double alpha = 1.0, beta = 0.0;
  dgemm("N", "N", &m, &n, &k, &alpha, a, &m, b, &k, &beta, c, &m, 1, 1);
  if (!(c[0] == 58 && c[1] == 139 && c[2] == 64 && c[3] == 154)) { printf("FAIL dgemm_\n"); fails++; }
  /* a larger product, so the threaded and blocked kernel paths run */
  {
    const int N = 300;
    double *x = malloc(sizeof(double) * N * N), *y = malloc(sizeof(double) * N * N),
           *z = malloc(sizeof(double) * N * N);
    for (int i = 0; i < N * N; i++) { x[i] = (double)(i % 7) - 3; y[i] = (double)(i % 5) - 2; }
    setn(4);
    dgemm("T", "N", &N, &N, &N, &alpha, x, &N, y, &N, &beta, z, &N, 1, 1);
    double ref = 0;
    for (int l = 0; l < N; l++) ref += x[l + 17 * N] * y[l + 23 * N];
    if (z[17 + 23 * N] != ref) { printf("FAIL dgemm_ 300x300: %g, expected %g\n", z[17 + 23 * N], ref); fails++; }
    free(x); free(y); free(z);
  }
  const double zx[4] = {1, 2, 3, -1}, zy[4] = {2, -1, -1, 4};
  zcomplex u = zdotu(&two, zx, &one, zy, &one), v = zdotc(&two, zx, &one, zy, &one);
  if (!(u.r == 5 && u.i == 16)) { printf("FAIL zdotu_: %g%+gi\n", u.r, u.i); fails++; }
  if (!(v.r == -7 && v.i == 6)) { printf("FAIL zdotc_: %g%+gi\n", v.r, v.i); fails++; }
  printf("core: %s, threads %d\n", corename(), getn());
  printf("config: %s\n", config());
  if (fails) return 1;
  printf("OK\n");
  return 0;
}
