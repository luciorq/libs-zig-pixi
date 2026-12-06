/* zig-libffi smoke test: C functions called through ffi_call (mixed
 * integer and floating-point arguments, a struct returned by value, a
 * variadic function through ffi_prep_cif_var) and a closure (a function
 * pointer made by ffi_closure_alloc and ffi_prep_closure_loc, called from
 * C: the trampoline code), each result compared with the direct call;
 * prints OK. */
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <ffi.h>

static int failures = 0;

static double mix(int a, double b, int64_t c, float d, unsigned char e) {
    return a + 2.0 * b + 3.0 * (double)c + 4.0 * d + 5.0 * e;
}

struct triple {
    int32_t x;
    double y;
    char z;
};

static struct triple make_triple(int32_t x, double y, char z) {
    struct triple t;
    t.x = x * 2;
    t.y = y / 2.0;
    t.z = (char)(z + 1);
    return t;
}

static long sum_va(int n, ...) {
    va_list ap;
    long s = 0;
    va_start(ap, n);
    for (int i = 0; i < n; i++) s += va_arg(ap, int) * (i + 1);
    va_end(ap);
    return s;
}

static void test_call(void) {
    ffi_cif cif;
    ffi_type *args[5] = {&ffi_type_sint, &ffi_type_double, &ffi_type_sint64, &ffi_type_float,
                         &ffi_type_uchar};
    int a = -7;
    double b = 1.25;
    int64_t c = 5000000000LL;
    float d = 0.5f;
    unsigned char e = 200;
    void *values[5] = {&a, &b, &c, &d, &e};
    double r = 0;
    if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 5, &ffi_type_double, args) != FFI_OK) {
        puts("FAIL: ffi_prep_cif (mix)");
        failures++;
        return;
    }
    ffi_call(&cif, FFI_FN(mix), &r, values);
    if (r != mix(a, b, c, d, e)) {
        printf("FAIL: mix through ffi_call = %g, direct %g\n", r, mix(a, b, c, d, e));
        failures++;
    }
}

static void test_struct(void) {
    ffi_type *elements[4] = {&ffi_type_sint32, &ffi_type_double, &ffi_type_schar, NULL};
    ffi_type st;
    memset(&st, 0, sizeof st);
    st.type = FFI_TYPE_STRUCT;
    st.elements = elements;
    ffi_cif cif;
    ffi_type *args[3] = {&ffi_type_sint32, &ffi_type_double, &ffi_type_schar};
    int32_t x = 21;
    double y = 9.0;
    char z = 'a';
    void *values[3] = {&x, &y, &z};
    struct triple r;
    memset(&r, 0, sizeof r);
    if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 3, &st, args) != FFI_OK) {
        puts("FAIL: ffi_prep_cif (struct)");
        failures++;
        return;
    }
    if (st.size != sizeof(struct triple)) {
        printf("FAIL: struct size %u, C says %u\n", (unsigned)st.size,
               (unsigned)sizeof(struct triple));
        failures++;
    }
    ffi_call(&cif, FFI_FN(make_triple), &r, values);
    struct triple want = make_triple(x, y, z);
    if (r.x != want.x || r.y != want.y || r.z != want.z) {
        printf("FAIL: struct return {%d, %g, %d}, direct {%d, %g, %d}\n", r.x, r.y, r.z, want.x,
               want.y, want.z);
        failures++;
    }
}

static void test_variadic(void) {
    ffi_cif cif;
    ffi_type *args[4] = {&ffi_type_sint, &ffi_type_sint, &ffi_type_sint, &ffi_type_sint};
    int n = 3, v1 = 10, v2 = 20, v3 = 30;
    void *values[4] = {&n, &v1, &v2, &v3};
    ffi_arg r = 0;
    if (ffi_prep_cif_var(&cif, FFI_DEFAULT_ABI, 1, 4, &ffi_type_slong, args) != FFI_OK) {
        puts("FAIL: ffi_prep_cif_var");
        failures++;
        return;
    }
    ffi_call(&cif, FFI_FN(sum_va), &r, values);
    if ((long)r != sum_va(3, 10, 20, 30)) {
        printf("FAIL: variadic sum %ld, direct %ld\n", (long)r, sum_va(3, 10, 20, 30));
        failures++;
    }
}

/* closure: int f(int, double) computing a * 3 + (int)b + *(int *)user */
static void handler(ffi_cif *cif, void *ret, void **args, void *user) {
    (void)cif;
    int a = *(int *)args[0];
    double b = *(double *)args[1];
    *(ffi_arg *)ret = (ffi_arg)(a * 3 + (int)b + *(int *)user);
}

static void test_closure(void) {
    void *code = NULL;
    ffi_closure *cl = ffi_closure_alloc(sizeof(ffi_closure), &code);
    if (!cl || !code) {
        puts("FAIL: ffi_closure_alloc");
        failures++;
        return;
    }
    ffi_cif cif;
    ffi_type *args[2] = {&ffi_type_sint, &ffi_type_double};
    static int bias = 1000;
    if (ffi_prep_cif(&cif, FFI_DEFAULT_ABI, 2, &ffi_type_sint, args) != FFI_OK ||
        ffi_prep_closure_loc(cl, &cif, handler, &bias, code) != FFI_OK) {
        puts("FAIL: ffi_prep_closure_loc");
        failures++;
        ffi_closure_free(cl);
        return;
    }
    int (*fn)(int, double) = (int (*)(int, double))code;
    int r = fn(14, 2.75);
    if (r != 14 * 3 + 2 + 1000) {
        printf("FAIL: closure returned %d, want %d\n", r, 14 * 3 + 2 + 1000);
        failures++;
    }
    ffi_closure_free(cl);
}

int main(void) {
    test_call();
    test_struct();
    test_variadic();
    test_closure();
    printf("libffi %s: ffi_call (mixed arguments, struct return, variadic), closure\n",
           ffi_get_version());
    if (failures) return 1;
    puts("OK");
    return 0;
}
