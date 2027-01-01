// zig-symphony smoke test: a small integer program through SYMPHONY's C
// API the way CRAN's Rsymphony calls it (R_symphony.cc: C++, `#include
// <coin/symphony.h>`, sym_explicit_load_problem, sym_solve, the solution
// getters), with Clp as the LP solver and Cgl's cuts, prints OK. SYMPHONY
// compiles its C sources as C++ and symphony.h has no extern "C", so a
// consumer includes it from C++ (COINOR-F5).
// min -5x - 8y  s.t.  x + y <= 6, 5x + 9y <= 45, x, y >= 0 integer:
// (0, 5), -40 (the LP relaxation's optimum is -41.25).
#include <coin/symphony.h>
#include <SymConfig.h>
#include <cmath>
#include <cstdio>

int main() {
    sym_environment *env = sym_open_environment();
    if (!env) {
        std::puts("FAIL: sym_open_environment");
        return 1;
    }
    sym_set_int_param(env, "verbosity", -2);
    int start[3] = {0, 2, 4}, index[4] = {0, 1, 0, 1};
    double value[4] = {1, 5, 1, 9};
    double inf = sym_get_infinity();
    double collb[2] = {0, 0}, colub[2] = {inf, inf}, obj[2] = {-5, -8};
    char is_int[2] = {TRUE, TRUE}, rowsen[2] = {'L', 'L'};
    double rowrhs[2] = {6, 45}, rowrng[2] = {0, 0};
    sym_explicit_load_problem(env, 2, 2, start, index, value, collb, colub, is_int, obj, NULL,
                              rowsen, rowrhs, rowrng, TRUE);
    // as Rsymphony: one active node (no OpenMP here anyway, COINOR-D9)
    sym_set_int_param(env, "max_active_nodes", 1);
    int rc = sym_solve(env);
    double x[2] = {-1, -1}, z = 0;
    sym_get_col_solution(env, x);
    sym_get_obj_val(env, &z);
    int status = sym_get_status(env);
    std::printf("sym_solve: rc %d, status %d, z = %g, x = (%g, %g)\n", rc, status, z, x[0], x[1]);
    bool ok = status == TM_OPTIMAL_SOLUTION_FOUND && sym_is_proven_optimal(env) &&
              std::fabs(z + 40) < 1e-6 && std::fabs(x[0]) < 1e-6 && std::fabs(x[1] - 5) < 1e-6;
    sym_close_environment(env);
    if (!ok) {
        std::puts("FAIL: wrong optimum");
        return 1;
    }
    std::printf("SYMPHONY %s\nOK\n", SYMPHONY_VERSION);
    return 0;
}
