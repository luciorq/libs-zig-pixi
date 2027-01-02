// zig-osi smoke test: a row cut and a column cut in an OsiCuts collection,
// their violation by a point, and a cut's effectiveness ordering, prints OK.
// Osi alone has no solver (zig-clp's OsiClp is one).
#include <OsiConfig.h>
#include <OsiCuts.hpp>
#include <OsiRowCut.hpp>
#include <OsiColCut.hpp>
#include <cmath>
#include <cstdio>

static bool near(double a, double b) { return std::fabs(a - b) < 1e-9; }

int main() {
    // -1 <= x0 - 2 x2 <= 3
    int idx[2] = {0, 2};
    double el[2] = {1.0, -2.0};
    OsiRowCut rc;
    rc.setRow(2, idx, el);
    rc.setLb(-1.0);
    rc.setUb(3.0);
    rc.setEffectiveness(2.5);

    // x1 >= 1
    int cidx[1] = {1};
    double clb[1] = {1.0};
    OsiColCut cc;
    cc.setLbs(1, cidx, clb);

    OsiCuts cs;
    cs.insert(rc);
    cs.insert(cc);

    // at x = (0, 0, 3) the row activity is -6: violated by 5; x1 = 0
    // violates the column cut
    double x[3] = {0, 0, 3};
    double viol = cs.rowCut(0).violated(x);
    bool colviol = cs.colCut(0).violated(x) != 0;
    if (cs.sizeRowCuts() != 1 || cs.sizeColCuts() != 1 || !near(viol, 5) || !colviol ||
        !near(cs.rowCut(0).effectiveness(), 2.5) || cs.rowCut(0).row().getNumElements() != 2) {
        std::printf("FAIL: %d row cuts, %d column cuts, violation %g, column cut violated %d\n",
                    cs.sizeRowCuts(), cs.sizeColCuts(), viol, colviol);
        return 1;
    }
    std::printf("Osi %s: %d row cut (violation %g), %d column cut\nOK\n", OSI_VERSION,
                cs.sizeRowCuts(), viol, cs.sizeColCuts());
    return 0;
}
