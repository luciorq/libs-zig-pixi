/* zig-suitesparse smoke (SUITESPARSE-D2): UMFPACK's LU as CRAN's sparselu
   calls it (defaults, symbolic, numeric, get_lunz, get_numeric, solve), on
   UMFPACK's own 5x5 example (x = 1..5), with its default ordering, with
   AMD and with METIS (CHOLMOD's bundled copy). Prints OK on success. */
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include <umfpack.h>

static const int n = 5;
static const int Ap[] = {0, 2, 5, 9, 10, 12};
static const int Ai[] = {0, 1, 0, 2, 4, 1, 2, 3, 4, 2, 1, 4};
static const double Ax[] = {2., 3., 3., -1., 4., 4., -3., 1., 2., 2., 6., 1.};
static const double b[] = {8., 45., -3., 3., 19.};

static int lu(double ordering, int *lnz_out) {
    double Control[UMFPACK_CONTROL], Info[UMFPACK_INFO], x[5];
    void *Symbolic = NULL, *Numeric = NULL;
    int bad = 0;
    umfpack_di_defaults(Control);
    Control[UMFPACK_ORDERING] = ordering;
    int st = umfpack_di_symbolic(n, n, Ap, Ai, Ax, &Symbolic, Control, Info);
    if (st != UMFPACK_OK) { printf("umfpack: symbolic status %d\n", st); return 1; }
    st = umfpack_di_numeric(Ap, Ai, Ax, Symbolic, &Numeric, Control, Info);
    if (st != UMFPACK_OK) { printf("umfpack: numeric status %d\n", st); umfpack_di_free_symbolic(&Symbolic); return 1; }
    int lnz, unz, nr, nc, nz_udiag, do_recip;
    bad |= umfpack_di_get_lunz(&lnz, &unz, &nr, &nc, &nz_udiag, Numeric) != UMFPACK_OK;
    int *Lp = malloc((n + 1) * sizeof(int)), *Lj = malloc(lnz * sizeof(int));
    int *Up = malloc((n + 1) * sizeof(int)), *Ui = malloc(unz * sizeof(int));
    int *P = malloc(n * sizeof(int)), *Q = malloc(n * sizeof(int));
    double *Lx = malloc(lnz * sizeof(double)), *Ux = malloc(unz * sizeof(double));
    double *Rs = malloc(n * sizeof(double));
    bad |= umfpack_di_get_numeric(Lp, Lj, Lx, Up, Ui, Ux, P, Q, NULL, &do_recip, Rs, Numeric) != UMFPACK_OK;
    bad |= Lp[n] != lnz || Up[n] != unz;
    st = umfpack_di_solve(UMFPACK_A, Ap, Ai, Ax, x, b, Numeric, Control, Info);
    bad |= st != UMFPACK_OK;
    for (int i = 0; i < n; i++) bad |= fabs(x[i] - (i + 1)) > 1e-12;
    free(Lp); free(Lj); free(Up); free(Ui); free(P); free(Q); free(Lx); free(Ux); free(Rs);
    umfpack_di_free_symbolic(&Symbolic);
    umfpack_di_free_numeric(&Numeric);
    *lnz_out = lnz;
    return bad;
}

int main(void) {
    int bad = 0, l0 = 0, l1 = 0, l3 = 0;
    bad |= lu(UMFPACK_ORDERING_CHOLMOD, &l0);
    bad |= lu(UMFPACK_ORDERING_AMD, &l1);
    bad |= lu(UMFPACK_ORDERING_METIS, &l3);
    printf("umfpack: UMFPACK %d.%d.%d, lnz %d (cholmod) %d (amd) %d (metis)\n%s\n",
           UMFPACK_MAIN_VERSION, UMFPACK_SUB_VERSION, UMFPACK_SUBSUB_VERSION,
           l0, l1, l3, bad ? "FAIL" : "OK");
    return bad;
}
