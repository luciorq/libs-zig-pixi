/* zig-onetbb shared library test (tests/onetbb-shared.zig runs it):
   loads the shared tbbmalloc and tbb by the full paths in argv[1] and
   argv[2] as RcppParallel's system-TBB mode does (dlopen RTLD_NOW |
   RTLD_GLOBAL; LoadLibraryExW on Windows), calls scalable_malloc,
   scalable_realloc and scalable_free through tbbmalloc and
   TBB_runtime_interface_version through tbb, then unloads both (dlclose,
   FreeLibrary) and returns: a library whose C++ static destructors stay
   registered after the unload (no __cxa_finalize from its .fini_array,
   linux) crashes the exit (slice10 S10-F32). Prints the version and OK. */
#include <stdio.h>
#include <stddef.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
typedef HMODULE lib_t;
static lib_t lib_open(const char *p) {
  wchar_t w[4096];
  if (!MultiByteToWideChar(CP_UTF8, 0, p, -1, w, 4096)) return NULL;
  return LoadLibraryExW(w, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
}
static void *lib_sym(lib_t h, const char *n) { return (void *)GetProcAddress(h, n); }
static void lib_err(const char *p) { printf("FAIL load %s (error %lu)\n", p, (unsigned long)GetLastError()); }
static int lib_close(lib_t h) { return FreeLibrary(h) ? 0 : 1; }
#else
#include <dlfcn.h>
typedef void *lib_t;
static lib_t lib_open(const char *p) { return dlopen(p, RTLD_NOW | RTLD_GLOBAL); }
static void *lib_sym(lib_t h, const char *n) { return dlsym(h, n); }
static void lib_err(const char *p) { printf("FAIL load %s: %s\n", p, dlerror()); }
static int lib_close(lib_t h) { return dlclose(h); }
#endif

typedef void *(*malloc_t)(size_t);
typedef void *(*realloc_t)(void *, size_t);
typedef void (*free_t)(void *);
typedef int (*version_t)(void);

int main(int argc, char **argv) {
  if (argc != 3) { fprintf(stderr, "usage: onetbb-dl <tbbmalloc path> <tbb path>\n"); return 2; }
  lib_t m = lib_open(argv[1]);
  if (!m) { lib_err(argv[1]); return 1; }
  lib_t t = lib_open(argv[2]);
  if (!t) { lib_err(argv[2]); return 1; }
  malloc_t sm = (malloc_t)lib_sym(m, "scalable_malloc");
  realloc_t sr = (realloc_t)lib_sym(m, "scalable_realloc");
  free_t sf = (free_t)lib_sym(m, "scalable_free");
  version_t rv = (version_t)lib_sym(t, "TBB_runtime_interface_version");
  if (!sm || !sr || !sf || !rv) {
    printf("FAIL symbols: scalable_malloc %p scalable_realloc %p scalable_free %p TBB_runtime_interface_version %p\n",
           (void *)sm, (void *)sr, (void *)sf, (void *)rv);
    return 1;
  }
  char *p = sm(64);
  if (!p) { printf("FAIL scalable_malloc(64)\n"); return 1; }
  memset(p, 'x', 64);
  p = sr(p, 1 << 20);
  if (!p || p[63] != 'x') { printf("FAIL scalable_realloc\n"); return 1; }
  sf(p);
  int v = rv();
  printf("TBB_runtime_interface_version %d\n", v);
  if (v < 12000) { printf("FAIL version %d (oneTBB 2021+ is 12000 or more)\n", v); return 1; }
  if (lib_close(t) != 0 || lib_close(m) != 0) { printf("FAIL unload\n"); return 1; }
  printf("OK\n");
  fflush(stdout);
  return 0;
}
