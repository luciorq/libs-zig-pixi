// zig-cgl smoke test: Gomory and mixed-integer rounding cuts from the LP
// relaxation of a small integer program (OsiClp as the solver, cgl.pc with
// osi-clp.pc), prints OK. max 5x + 8y  s.t.  x + y <= 6, 5x + 9y <= 45,
// x, y >= 0 integer: the relaxation's optimum (2.25, 3.75), z = 41.25, is
// cut off, and the resolve with the cuts has a lower bound, not below the
// integer optimum 40 at (0, 5).
#include <CglConfig.h>
#include <CglGomory.hpp>
#include <CglMixedIntegerRounding2.hpp>
#include <OsiClpSolverInterface.hpp>
#include <OsiCuts.hpp>
#include <CoinPackedMatrix.hpp>
#include <cmath>
#include <cstdio>

int main() {
    int rows[] = {0, 1, 0, 1}, cols[] = {0, 0, 1, 1};
    double els[] = {1, 5, 1, 9};
    CoinPackedMatrix m(true, rows, cols, els, 4);
    double inf = 1e30;
    double collb[2] = {0, 0}, colub[2] = {inf, inf}, obj[2] = {5, 8};
    double rowlb[2] = {-inf, -inf}, rowub[2] = {6, 45};

    OsiClpSolverInterface si;
    si.messageHandler()->setLogLevel(0);
    si.loadProblem(m, collb, colub, obj, rowlb, rowub);
    si.setObjSense(-1);
    si.setInteger(0);
    si.setInteger(1);
    si.initialSolve();
    double z0 = si.getObjValue();
    const double *x = si.getColSolution();
    double x0 = x[0], x1 = x[1];
    if (!si.isProvenOptimal() || std::fabs(z0 - 41.25) > 1e-7) {
        std::printf("FAIL: relaxation z = %g, want 41.25\n", z0);
        return 1;
    }

    OsiCuts cs;
    CglGomory gomory;
    gomory.generateCuts(si, cs);
    int ngomory = cs.sizeRowCuts();
    CglMixedIntegerRounding2 mir;
    mir.generateCuts(si, cs);
    int ncuts = cs.sizeRowCuts();
    double point[2] = {x0, x1}, worst = 0;
    for (int i = 0; i < ncuts; i++) worst = std::fmax(worst, cs.rowCut(i).violated(point));
    std::printf("relaxation (%g, %g), z = %g: %d Gomory cut(s), %d cut(s) in all, largest violation %g\n",
                x0, x1, z0, ngomory, ncuts, worst);
    if (ngomory < 1 || worst < 1e-6) {
        std::puts("FAIL: no cut separates the relaxation's optimum");
        return 1;
    }
    si.applyCuts(cs);
    si.resolve();
    double z1 = si.getObjValue();
    std::printf("with the cuts: optimal %d, z = %g\n", si.isProvenOptimal(), z1);
    if (!si.isProvenOptimal() || !(z1 < z0 - 1e-6) || z1 < 40 - 1e-7) {
        std::puts("FAIL: the cuts did not tighten the bound (the integer optimum is 40, at (0, 5))");
        return 1;
    }
    std::printf("Cgl %s\nOK\n", CGL_VERSION);
    return 0;
}
