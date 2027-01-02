// zig-clp smoke test: the C++ API through OsiClpSolverInterface (osi-clp.pc,
// as Cgl and SYMPHONY use Clp), primal and dual simplex on one LP, prints
// OK. max 3x + 2y  s.t.  x + y <= 4, x + 3y <= 6, 0 <= x <= 3, y >= 0:
// x = 3, y = 1, z = 11.
#include <ClpConfig.h>
#include <ClpSimplex.hpp>
#include <OsiClpSolverInterface.hpp>
#include <CoinPackedMatrix.hpp>
#include <cmath>
#include <cstdio>

static bool near(double a, double b) { return std::fabs(a - b) < 1e-7; }

int main() {
    int rows[] = {0, 1, 0, 1}, cols[] = {0, 0, 1, 1};
    double els[] = {1, 1, 1, 3};
    CoinPackedMatrix m(true, rows, cols, els, 4);
    double inf = 1e30;
    double collb[2] = {0, 0}, colub[2] = {3, inf}, obj[2] = {3, 2};
    double rowlb[2] = {-inf, -inf}, rowub[2] = {4, 6};

    OsiClpSolverInterface si;
    si.messageHandler()->setLogLevel(0);
    si.loadProblem(m, collb, colub, obj, rowlb, rowub);
    si.setObjSense(-1);
    si.initialSolve();
    const double *x = si.getColSolution();
    std::printf("OsiClp initialSolve: optimal %d, z = %g, x = (%g, %g)\n", si.isProvenOptimal(),
                si.getObjValue(), x[0], x[1]);
    if (!si.isProvenOptimal() || !near(si.getObjValue(), 11) || !near(x[0], 3) || !near(x[1], 1)) {
        std::puts("FAIL: wrong optimum (OsiClp)");
        return 1;
    }

    ClpSimplex model;
    model.setLogLevel(0);
    model.loadProblem(m, collb, colub, obj, rowlb, rowub);
    model.setOptimizationDirection(-1);
    model.primal();
    double zp = model.objectiveValue();
    model.allSlackBasis();
    model.dual();
    double zd = model.objectiveValue();
    std::printf("ClpSimplex: primal z = %g, dual z = %g\n", zp, zd);
    if (model.status() != 0 || !near(zp, 11) || !near(zd, 11)) {
        std::puts("FAIL: wrong optimum (ClpSimplex)");
        return 1;
    }
    std::printf("Clp %s\nOK\n", CLP_VERSION);
    return 0;
}
