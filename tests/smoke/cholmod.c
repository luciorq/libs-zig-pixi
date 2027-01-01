/* zig-suitesparse smoke (SUITESPARSE-D2): CHOLMOD's Cholesky as rbff and
   Eigen's CholmodSupport use it, on the 2-D Laplacian of a 12x12 grid
   (n = 144, x = 1): simplicial and supernodal (BLAS and LAPACK's dpotrf
   from zig-lapack), with the AMD, METIS (CHOLMOD's bundled copy) and
   NESDIS (CAMD, CCOLAMD) orderings; then AMD, CAMD, COLAMD and CCOLAMD
   called directly. The plain header names resolve here through the .pc's
   include/suitesparse, not through the include/ forwarders, which
   suitesparse_headers.c reaches (SUITESPARSE-D5). Prints OK on success. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <SuiteSparse_config.h>
#include <cholmod.h>
#include <amd.h>
#include <camd.h>
#include <colamd.h>
#include <ccolamd.h>

#define M 12
#define N (M * M)

/* the upper triangle (stype 1) of the 5-point Laplacian, columns sorted */
static cholmod_sparse *laplace(cholmod_common *c) {
    cholmod_sparse *A = cholmod_allocate_sparse(N, N, 3 * N, 1, 1, 1, CHOLMOD_REAL, c);
    if (!A) return NULL;
    int *Ap = A->p, *Ai = A->i, k = 0;
    double *Ax = A->x;
    for (int j = 0; j < N; j++) {
        Ap[j] = k;
        if (j / M > 0) { Ai[k] = j - M; Ax[k++] = -1.0; }
        if (j % M > 0) { Ai[k] = j - 1; Ax[k++] = -1.0; }
        Ai[k] = j; Ax[k++] = 4.0;
    }
    Ap[N] = k;
    return A;
}

/* factorize and solve A x = A*1; returns the largest |x_i - 1|, or -1 */
static double solve(cholmod_sparse *A, int supernodal, int ordering, int *is_super, cholmod_common *c) {
    c->supernodal = supernodal;
    c->nmethods = 1;
    c->method[0].ordering = ordering;
    double one[2] = {1, 0}, zero[2] = {0, 0}, err = -1;
    cholmod_dense *e = cholmod_ones(N, 1, CHOLMOD_REAL, c);
    cholmod_dense *b = cholmod_zeros(N, 1, CHOLMOD_REAL, c);
    cholmod_sdmult(A, 0, one, zero, e, b, c);
    cholmod_factor *L = cholmod_analyze(A, c);
    if (L && cholmod_factorize(A, L, c) && c->status == CHOLMOD_OK) {
        cholmod_dense *x = cholmod_solve(CHOLMOD_A, L, b, c);
        if (x) {
            err = 0;
            for (int i = 0; i < N; i++) err = fmax(err, fabs(((double *)x->x)[i] - 1.0));
            *is_super = L->is_super;
            cholmod_free_dense(&x, c);
        }
    }
    if (c->status != CHOLMOD_OK) err = -1;
    cholmod_free_factor(&L, c);
    cholmod_free_dense(&e, c);
    cholmod_free_dense(&b, c);
    return err;
}

static int is_perm(const int *p, int n) {
    char seen[N] = {0};
    for (int i = 0; i < n; i++) {
        if (p[i] < 0 || p[i] >= n || seen[p[i]]) return 0;
        seen[p[i]] = 1;
    }
    return 1;
}

int main(void) {
    int bad = 0, v[3];
    SuiteSparse_version(v);
    cholmod_common c;
    cholmod_start(&c);
    c.print = 0;
    cholmod_sparse *A = laplace(&c);
    if (!A) { printf("cholmod: allocate failed\nFAIL\n"); return 1; }
    const int modes[2] = {CHOLMOD_SIMPLICIAL, CHOLMOD_SUPERNODAL};
    const int ords[3] = {CHOLMOD_AMD, CHOLMOD_METIS, CHOLMOD_NESDIS};
    const char *names[3] = {"amd", "metis", "nesdis"};
    for (int m = 0; m < 2; m++) {
        for (int o = 0; o < 3; o++) {
            int sup = -1;
            double err = solve(A, modes[m], ords[o], &sup, &c);
            int ok = err >= 0 && err < 1e-10 && sup == (modes[m] == CHOLMOD_SUPERNODAL);
            printf("cholmod: %s %s err %g%s\n", m ? "supernodal" : "simplicial", names[o], err, ok ? "" : " FAIL");
            bad |= !ok;
        }
    }

    /* the orderings on the full pattern (both triangles) of the same matrix */
    cholmod_sparse *F = cholmod_copy(A, 0, 0, &c);
    int nz = ((int *)F->p)[N], P[N];
    const int *Fp = F->p, *Fi = F->i;
    bad |= amd_order(N, Fp, Fi, P, NULL, NULL) < AMD_OK || !is_perm(P, N);
    bad |= camd_order(N, Fp, Fi, P, NULL, NULL, NULL) < CAMD_OK || !is_perm(P, N);
    int alen = (int)colamd_recommended(nz, N, N);
    int *Ac = malloc(alen * sizeof(int)), pc[N + 1], stats[COLAMD_STATS];
    memcpy(Ac, Fi, nz * sizeof(int)); memcpy(pc, Fp, (N + 1) * sizeof(int));
    bad |= !colamd(N, N, alen, Ac, pc, NULL, stats) || !is_perm(pc, N);
    free(Ac);
    int clen = (int)ccolamd_recommended(nz, N, N), cstats[CCOLAMD_STATS];
    int *Acc = malloc(clen * sizeof(int));
    memcpy(Acc, Fi, nz * sizeof(int)); memcpy(pc, Fp, (N + 1) * sizeof(int));
    bad |= !ccolamd(N, N, clen, Acc, pc, NULL, cstats, NULL) || !is_perm(pc, N);
    free(Acc);
    cholmod_free_sparse(&F, &c);
    cholmod_free_sparse(&A, &c);
    cholmod_finish(&c);
    printf("cholmod: SuiteSparse %d.%d.%d, CHOLMOD %d.%d.%d, %s; amd camd colamd ccolamd%s\n%s\n",
           v[0], v[1], v[2], CHOLMOD_MAIN_VERSION, CHOLMOD_SUB_VERSION, CHOLMOD_SUBSUB_VERSION,
           SuiteSparse_BLAS_library(), bad ? " FAIL" : "", bad ? "FAIL" : "OK");
    return bad;
}
