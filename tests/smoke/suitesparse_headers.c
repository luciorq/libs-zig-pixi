/* zig-suitesparse smoke (SUITESPARSE-D5): the header layout. pkgtest2
   compiles with the .pc Cflags only (-I<sub>/include/suitesparse), so
   "../<name>.h" resolves to nothing but the one-line forwarder in
   <sub>/include/ (the file rzig's -idirafter <sub>/include finds for
   <cholmod.h>), and that forwarder's "suitesparse/<name>.h" then reaches the
   real header; <../suitesparse/umfpack.h> is the <suitesparse/umfpack.h>
   spelling (sparselu, conda-forge, Debian) seen from the same directory.
   Each library's version call is compared with its header's version
   macros. Prints OK on success. */
#include <stdio.h>
#include "../SuiteSparse_config.h"
#include "../amd.h"
#include "../camd.h"
#include "../colamd.h"
#include "../ccolamd.h"
#include "../cholmod.h"
#include "../umfpack.h"
#include <../suitesparse/umfpack.h>
#include <../suitesparse/cholmod.h>

static int check(const char *name, const int v[3], int major, int minor, int patch) {
    if (v[0] == major && v[1] == minor && v[2] == patch) return 0;
    printf("%s: library %d.%d.%d, header %d.%d.%d\n", name, v[0], v[1], v[2], major, minor, patch);
    return 1;
}

int main(void) {
    int v[3], bad = 0;
    SuiteSparse_version(v);
    bad |= check("SuiteSparse_config", v, SUITESPARSE_MAIN_VERSION, SUITESPARSE_SUB_VERSION, SUITESPARSE_SUBSUB_VERSION);
    amd_version(v);
    bad |= check("AMD", v, AMD_MAIN_VERSION, AMD_SUB_VERSION, AMD_SUBSUB_VERSION);
    camd_version(v);
    bad |= check("CAMD", v, CAMD_MAIN_VERSION, CAMD_SUB_VERSION, CAMD_SUBSUB_VERSION);
    colamd_version(v);
    bad |= check("COLAMD", v, COLAMD_MAIN_VERSION, COLAMD_SUB_VERSION, COLAMD_SUBSUB_VERSION);
    ccolamd_version(v);
    bad |= check("CCOLAMD", v, CCOLAMD_MAIN_VERSION, CCOLAMD_SUB_VERSION, CCOLAMD_SUBSUB_VERSION);
    cholmod_version(v);
    bad |= check("CHOLMOD", v, CHOLMOD_MAIN_VERSION, CHOLMOD_SUB_VERSION, CHOLMOD_SUBSUB_VERSION);
    umfpack_version(v);
    bad |= check("UMFPACK", v, UMFPACK_MAIN_VERSION, UMFPACK_SUB_VERSION, UMFPACK_SUBSUB_VERSION);
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
