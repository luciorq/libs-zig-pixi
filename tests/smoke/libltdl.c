/* zig-libltdl smoke test: lt_dlinit after LTDL_SET_PRELOADED_SYMBOLS;
   lt_dlopen(NULL) (the program itself: the system loader, dlopen or
   LoadLibrary, answers first and the handle is resident); a preloaded
   module opened by name through the preopen loader and its symbol; an
   unknown symbol; the error for a module that does not exist; lt_dlexit;
   prints OK. A static program exports no symbols to dlsym, so the symbol
   lookup goes through the preopen loader, which every platform has (what
   a static JAGS would use for its modules). The symbol list has
   the layout libtool's -dlpreopen generates: the originator, then
   "@PROGRAM@" and the program's symbols, then each module's name and its
   symbols. Also includes <libltdl/lt_system.h> by name, the header
   Rgraphviz looks for (slice7 S7-F42). */
#include <stdio.h>
#include <string.h>
#include <ltdl.h>
#include <libltdl/lt_system.h>

static int twice(int x) { return 2 * x; }

LT_DLSYM_CONST lt_dlsymlist lt__PROGRAM__LTX_preloaded_symbols[] = {
    {"@PROGRAM@", NULL},
    {"@PROGRAM@", NULL},
    {"smoke.a", NULL},
    {"twice", (void *)twice},
    {NULL, NULL}};

int main(void) {
    int bad = 0;
    if (LTDL_SET_PRELOADED_SYMBOLS() != 0) { printf("FAIL: preload default\n"); return 1; }
    if (lt_dlinit() != 0) { printf("FAIL: lt_dlinit: %s\n", lt_dlerror()); return 1; }

    /* the program itself: the system loader (dlopen, LoadLibrary) comes
       first and answers; the handle is resident */
    lt_dlhandle self = lt_dlopen(NULL);
    if (!self) { printf("FAIL: lt_dlopen(NULL): %s\n", lt_dlerror()); bad++; }
    else {
        const lt_dlinfo *info = lt_dlgetinfo(self);
        if (!info || !info->is_resident) { printf("FAIL: self not resident\n"); bad++; }
        else printf("self: resident handle\n");
    }

    lt_dlhandle m = lt_dlopen("smoke.a");
    if (!m) { printf("FAIL: lt_dlopen(smoke.a): %s\n", lt_dlerror()); bad++; }
    else {
        int (*g)(int) = (int (*)(int))lt_dlsym(m, "twice");
        if (!g || g(21) != 42) { printf("FAIL: twice: %s\n", g ? "wrong value" : lt_dlerror()); bad++; }
        else printf("module smoke.a: twice(21) = %d\n", g(21));
        if (lt_dlsym(m, "no_such_symbol") != NULL) { printf("FAIL: unknown symbol found\n"); bad++; }
        lt_dlclose(m);
    }

    lt_dlhandle none = lt_dlopenext("zig_libltdl_no_such_module");
    if (none) { printf("FAIL: a missing module opened\n"); bad++; lt_dlclose(none); }
    else printf("missing module: %s\n", lt_dlerror());

    if (lt_dlexit() != 0) { printf("FAIL: lt_dlexit: %s\n", lt_dlerror()); bad++; }
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
