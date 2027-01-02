/* zig-jags smoke (slice13 JAGS-D1, JAGS-D2): drives libjags as rjags does,
   through the Console with output and error streams of its own. The eight
   modules are linked into libjags.a, so loadModule() finds each by name
   without loading a shared object. A normal model (bugs, basemod), a
   logistic regression with the glm module's samplers (CHOLMOD, LAPACK), a
   multivariate normal and a multivariate t (LAPACK: dpotrf, dsyev, dsymv
   by value, JAGS-F3), the diag module's deviance monitor, and two errors:
   a syntax error and an index out of range, both reported through the
   error stream (the exception is thrown and caught in the one libjags
   copy). Where PREFIX is set it also loads each module stub the package
   installs (rjags dyn.loads <moddir>/<module>.so before loadModule()), and
   on Windows the libjags-5.dll stub. Prints OK on success. */
#include <Console.h>
#include <sarray/SArray.h>
#include <sarray/SimpleRange.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <sstream>
#include <string>
#include <vector>

#ifdef _WIN32
#define NOMINMAX
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <dlfcn.h>
#endif

using jags::Console;
using jags::SArray;
using jags::SimpleRange;

static int bad = 0;

static void check(bool ok, char const *what, std::ostringstream &err)
{
    if (!ok) {
        std::printf("jags: %s failed: %s\n", what, err.str().c_str());
        bad = 1;
    }
    err.str("");
}

/* the model text as a file in the current directory (the Console reads
   a FILE*, as rjags passes it) */
static std::FILE *modelFile(char const *text)
{
    std::FILE *f = std::fopen("jags-smoke-model.bug", "wb");
    if (!f) return 0;
    std::fputs(text, f);
    std::fclose(f);
    return std::fopen("jags-smoke-model.bug", "rb");
}

static SArray vec(std::vector<double> const &v)
{
    SArray a(std::vector<unsigned long>(1, v.size()));
    a.setValue(v);
    return a;
}

static SArray mat(unsigned long n, std::vector<double> const &v)
{
    std::vector<unsigned long> dim(2, n);
    SArray a(dim);
    a.setValue(v);
    return a;
}

static SArray scalar(double x)
{
    return vec(std::vector<double>(1, x));
}

/* compile, initialize, burn in, monitor `node` for n iterations and return
   the mean of its first element's trace; NaN on failure */
static double run(Console &c, std::ostringstream &err, char const *text,
                  std::map<std::string, SArray> data, char const *node,
                  unsigned n)
{
    std::FILE *f = modelFile(text);
    bool ok = f && c.checkModel(f);
    if (f) std::fclose(f);
    check(ok, "checkModel", err);
    if (!ok) return NAN;
    ok = c.compile(data, 1, true);
    check(ok, "compile", err);
    if (!ok) return NAN;
    check(c.initialize(1, 1), "initialize", err);
    check(c.update(500), "burn-in", err);
    check(c.setMonitor(node, SimpleRange(), 1, "value", "trace"), "setMonitor", err);
    check(c.update(n), "update", err);
    std::map<std::string, SArray> out;
    ok = c.dumpMonitors(out, "value", "trace", false);
    check(ok, "dumpMonitors", err);
    if (!ok || out.find(node) == out.end()) return NAN;
    std::vector<double> const &v = out.find(node)->second.value();
    if (v.empty()) return NAN;
    /* trace values of a vector node interleave its elements */
    unsigned long len = out.find(node)->second.length() / n;
    double s = 0;
    for (unsigned i = 0; i < n; ++i) s += v[i * len];
    return s / n;
}

static bool loadStub(std::string const &path)
{
#ifdef _WIN32
    HMODULE h = LoadLibraryA(path.c_str());
    if (h) FreeLibrary(h);
    return h != NULL;
#else
    void *h = dlopen(path.c_str(), RTLD_NOW | RTLD_LOCAL);
    if (h) dlclose(h);
    return h != NULL;
#endif
}

int main()
{
    std::ostringstream out, err;
    Console::setRNGSeed(314159);
    Console c(out, err);

    char const *mods[] = {"basemod", "bugs", "diag", "dic", "glm",
                          "lecuyer", "mix", "msm"};
    for (char const *m : mods) {
        check(Console::loadModule(m), m, err);
    }
    unsigned nloaded = Console::listModules().size();
    if (nloaded != 8) bad = 1;

    /* normal mean: y has mean 5.1, the posterior mean of mu is near it */
    std::map<std::string, SArray> d1;
    d1.insert({"y", vec({4.2, 5.9, 5.3, 4.8, 6.1, 4.4, 5.0, 5.6, 4.9, 4.8})});
    d1.insert({"N", scalar(10)});
    double mu = run(c, err,
                    "model { for (i in 1:N) { y[i] ~ dnorm(mu, tau) }\n"
                    "  mu ~ dnorm(0, 1.0E-4)\n  tau ~ dgamma(0.01, 0.01) }\n",
                    d1, "mu", 4000);
    bool okmu = std::fabs(mu - 5.1) < 0.2;
    if (!okmu) bad = 1;

    /* the diag module's deviance monitor on the same model (stat "value") */
    bool okdev = c.setMonitor("deviance", SimpleRange(), 1, "value", "trace");
    check(okdev, "deviance monitor", err);
    okdev = okdev && c.update(100);
    c.clearModel();

    /* logistic regression: glm module (block samplers with CHOLMOD) */
    std::map<std::string, SArray> d2;
    d2.insert({"x", vec({-2, -1.5, -1, -0.5, 0, 0.5, 1, 1.5, 2, 2.5,
                         -2, -1.5, -1, -0.5, 0, 0.5, 1, 1.5, 2, 2.5})});
    d2.insert({"y", vec({0, 0, 0, 0, 1, 0, 1, 1, 1, 1,
                         0, 0, 1, 0, 0, 1, 1, 1, 1, 1})});
    d2.insert({"N", scalar(20)});
    double b1 = run(c, err,
                    "model { for (i in 1:N) { y[i] ~ dbern(p[i])\n"
                    "  logit(p[i]) <- b0 + b1 * x[i] }\n"
                    "  b0 ~ dnorm(0, 0.01)\n  b1 ~ dnorm(0, 0.01) }\n",
                    d2, "b1", 2000);
    bool okglm = b1 > 0.5 && b1 < 10;
    if (!okglm) bad = 1;
    std::vector<std::vector<std::string> > samplers;
    bool glmsampler = false;
    if (c.dumpSamplers(samplers)) {
        for (auto const &s : samplers)
            if (!s.empty() && s[0].find("glm::") == 0) glmsampler = true;
    }
    if (!glmsampler) bad = 1;
    c.clearModel();

    /* multivariate normal and t with a precision matrix (LAPACK) */
    std::map<std::string, SArray> d3;
    d3.insert({"m", vec({1, -1})});
    d3.insert({"T", mat(2, {2, 0.5, 0.5, 1})});
    double z1 = run(c, err,
                    "model { z[1:2] ~ dmnorm(m[], T[,])\n"
                    "  w[1:2] ~ dmt(m[], T[,], 5) }\n",
                    d3, "z", 4000);
    bool okmv = std::fabs(z1 - 1) < 0.15;
    if (!okmv) bad = 1;
    double w1 = NAN;
    {
        std::map<std::string, SArray> o;
        if (c.setMonitor("w", SimpleRange(), 1, "value", "trace") && c.update(2000)
            && c.dumpMonitors(o, "value", "trace", false) && o.count("w")) {
            std::vector<double> const &v = o.find("w")->second.value();
            double s = 0;
            unsigned k = v.size() / 2;
            for (unsigned i = 0; i < k; ++i) s += v[2 * i];
            w1 = s / k;
        }
    }
    bool okmt = std::fabs(w1 - 1) < 0.3;
    if (!okmt) bad = 1;
    c.clearModel();

    /* errors: a syntax error, and an index out of range (y has two
       values, the model three): the compiler throws, the Console catches
       and reports */
    std::FILE *f = modelFile("model { y ~ dnorm(0, }\n");
    bool syntax = f && !c.checkModel(f) && !err.str().empty();
    if (f) std::fclose(f);
    err.str("");
    std::map<std::string, SArray> d4;
    d4.insert({"y", vec({1, 2})});
    f = modelFile("model { for (i in 1:3) { y[i] ~ dnorm(0, 1) } }\n");
    bool outofrange = f && c.checkModel(f);
    if (f) std::fclose(f);
    if (outofrange) {
        /* the check runs when the model is compiled or initialized */
        bool ok = c.compile(d4, 1, true) && c.initialize(1, 1);
        outofrange = !ok && !err.str().empty();
        if (ok) std::printf("jags: the out-of-range model compiled\n");
    } else {
        std::printf("jags: checkModel failed: %s\n", err.str().c_str());
    }
    std::string rangemsg = err.str().substr(0, 60);
    for (char &ch : rangemsg) if (ch == '\n' || ch == '\r') ch = ' ';
    err.str("");
    if (!syntax || !outofrange) bad = 1;

    /* the module stubs rjags dyn.loads */
    int stubs = -1;
    char const *prefix = std::getenv("PREFIX");
    if (prefix) {
#if defined(__x86_64__)
        std::string arch = "x86_64";
#else
        std::string arch = "aarch64";
#endif
#ifdef _WIN32
        std::string root = std::string(prefix) + "\\Library\\zig-libs\\" + arch
                           + "-windows-gnu\\JAGS\\" + (arch == "x86_64" ? "x64\\" : "");
        std::vector<std::string> paths(1, root + "bin\\libjags-5.dll");
        for (char const *m : mods) paths.push_back(root + "modules\\" + m + ".dll");
#else
#ifdef __APPLE__
        std::string dir = arch + "-macos";
#else
        std::string dir = arch + "-linux-gnu";
#endif
        std::string root = std::string(prefix) + "/zig-libs/" + dir + "/lib/JAGS/modules-5/";
        std::vector<std::string> paths;
        for (char const *m : mods) paths.push_back(root + m + ".so");
#endif
        stubs = 0;
        for (auto const &p : paths) {
            if (loadStub(p)) ++stubs;
            else { std::printf("jags: cannot load %s\n", p.c_str()); bad = 1; }
        }
    }

    std::printf("jags: %u modules, mu %.3f, deviance %d, glm b1 %.3f (glm sampler %d), "
                "dmnorm z1 %.3f, dmt w1 %.3f, syntax error %d, index out of range %d (%s), "
                "stubs loaded %d\n%s\n",
                nloaded, mu, okdev, b1, glmsampler, z1, w1, syntax, outofrange,
                rangemsg.c_str(), stubs, bad ? "FAIL" : "OK");
    return bad;
}
