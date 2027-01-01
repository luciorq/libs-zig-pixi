/* zig-clp smoke test: Clp's C interface, as CRAN's pcaL1 (and the archived
   clpAPI) use it from C: load an LP, solve it with the dual simplex, add a
   row and solve again, prints OK. zig cc links the C++ archives with the
   closed .pc's -lc++.
   max 3x + 2y  s.t.  x + y <= 4, x + 3y <= 6, 0 <= x <= 3, y >= 0:
   x = 3, y = 1, z = 11; with x + 2y <= 4 added: x = 3, y = 0.5, z = 10. */
#include <Clp_C_Interface.h>
#include <ClpConfig.h>
#include <math.h>
#include <stdio.h>

static int near(double a, double b) { return fabs(a - b) < 1e-7; }

int main(void) {
    CoinBigIndex start[3] = {0, 2, 4};
    int index[4] = {0, 1, 0, 1};
    double value[4] = {1, 1, 1, 3};
    double collb[2] = {0, 0}, colub[2] = {3, 1e30}, obj[2] = {3, 2};
    double rowlb[2] = {-1e30, -1e30}, rowub[2] = {4, 6};
    Clp_Simplex *m = Clp_newModel();
    Clp_setLogLevel(m, 0);
    Clp_loadProblem(m, 2, 2, start, index, value, collb, colub, obj, rowlb, rowub);
    Clp_setObjSense(m, -1);
    int rc = Clp_dual(m, 0);
    const double *x = Clp_getColSolution(m);
    double z = Clp_getObjValue(m);
    printf("Clp_dual: rc %d, status %d, z = %g, x = (%g, %g)\n", rc, Clp_status(m), z, x[0], x[1]);
    if (Clp_status(m) != 0 || !near(z, 11) || !near(x[0], 3) || !near(x[1], 1)) {
        puts("FAIL: wrong optimum");
        return 1;
    }
    double lo = -1e30, up = 4, el[2] = {1, 2};
    CoinBigIndex rstart[2] = {0, 2};
    int col[2] = {0, 1};
    Clp_addRows(m, 1, &lo, &up, rstart, col, el);
    rc = Clp_dual(m, 0);
    x = Clp_getColSolution(m);
    z = Clp_getObjValue(m);
    printf("Clp_dual with a cut: rc %d, rows %d, z = %g, x = (%g, %g)\n", rc, Clp_numberRows(m), z,
           x[0], x[1]);
    if (Clp_status(m) != 0 || Clp_numberRows(m) != 3 || !near(z, 10) || !near(x[1], 0.5)) {
        puts("FAIL: wrong optimum after adding a row");
        return 1;
    }
    Clp_deleteModel(m);
    printf("Clp %s (header %s)\n", Clp_Version(), CLP_VERSION);
    puts("OK");
    return 0;
}
