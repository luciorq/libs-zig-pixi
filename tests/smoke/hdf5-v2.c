/* zig-hdf5 smoke test (linux, macOS, Windows): in a file in the temp
   directory, a chunked, deflate-compressed 2-D int dataset with an
   attribute (zlib through the deflate filter), the same ints through the
   szip filter (libaec) and an H5LT (hdf5_hl) double dataset; the file
   closed, reopened and read back: values, attribute, filter and a stored
   size below the raw size; the native types of the pre-generated
   H5Tinit.c against the compiler's (sizes of every integer type, the
   float formats of float, double and long double from <float.h>: long
   is 4 bytes on Windows, long double is x87 80-bit on x86_64, IEEE
   binary128 on aarch64 linux and IEEE double on arm64 Windows and
   macOS), long double values converted to and from IEEE F64LE and
   written to and read from a dataset (H5T conversion through the
   described format), the doubles also read as long double and the ints
   as long long; the library version against the header's; prints OK.
   The six-subdir copy of hdf5.c (slice7): the temp directory and process
   id through <windows.h> on Windows only. */
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <float.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <unistd.h>
#endif
#include <zlib.h>
#include <hdf5.h>
#include <hdf5_hl.h>

#define NX 64
#define NY 48

static int fails = 0;

static void expect(int ok, const char *what) {
    if (!ok) {
        printf("FAIL: %s\n", what);
        fails++;
    }
}

/* the temp directory with a trailing separator */
static int temp_dir(char *dir, size_t n) {
#ifdef _WIN32
    DWORD dl = GetTempPathA((DWORD)n, dir);
    return dl != 0 && dl < n;
#else
    const char *t = getenv("TMPDIR");
    if (t == NULL || *t == 0) t = "/tmp";
    size_t l = strlen(t);
    return snprintf(dir, n, "%s%s", t, t[l - 1] == '/' ? "" : "/") < (int)n;
#endif
}

static unsigned long process_id(void) {
#ifdef _WIN32
    return (unsigned long)GetCurrentProcessId();
#else
    return (unsigned long)getpid();
#endif
}

/* an integer type's size and sign as H5Tinit.c says */
static void check_int(hid_t t, size_t size, int is_signed, const char *what) {
    expect(H5Tget_size(t) == size && H5Tget_precision(t) == 8 * size && H5Tget_offset(t) == 0 &&
               H5Tget_order(t) == H5T_ORDER_LE &&
               H5Tget_sign(t) == (is_signed ? H5T_SGN_2 : H5T_SGN_NONE),
           what);
}

/* a float type's fields as H5Tinit.c says, against <float.h>: mant_dig
   counts the implied bit, max_exp is 2^(esize-1) */
static void check_float(hid_t t, size_t size, int mant_dig, int max_exp, const char *what) {
    size_t spos, epos, esize, mpos, msize;
    expect(H5Tget_fields(t, &spos, &epos, &esize, &mpos, &msize) >= 0, what);
    H5T_norm_t norm = H5Tget_norm(t);
    size_t implied = norm == H5T_NORM_IMPLIED ? 1 : 0;
    expect(H5Tget_size(t) == size && mpos == 0 && msize == (size_t)mant_dig - implied && epos == msize &&
               ((size_t)1 << (esize - 1)) == (size_t)max_exp && H5Tget_ebias(t) == (size_t)max_exp - 1 &&
               spos == epos + esize && H5Tget_precision(t) == spos + 1 && H5Tget_order(t) == H5T_ORDER_LE,
           what);
}

int main(void) {
    char dir[512], path[512 + 64];
    if (!temp_dir(dir, sizeof dir)) {
        puts("FAIL: temp directory");
        return 1;
    }
    snprintf(path, sizeof path, "%shdf5-smoke-%lu.h5", dir, process_id());

    /* H5Tinit.c's native types are the compiler's */
    check_int(H5T_NATIVE_SCHAR, sizeof(signed char), 1, "H5T_NATIVE_SCHAR");
    check_int(H5T_NATIVE_SHORT, sizeof(short), 1, "H5T_NATIVE_SHORT");
    check_int(H5T_NATIVE_INT, sizeof(int), 1, "H5T_NATIVE_INT");
    check_int(H5T_NATIVE_UINT, sizeof(unsigned), 0, "H5T_NATIVE_UINT");
    check_int(H5T_NATIVE_LONG, sizeof(long), 1, "H5T_NATIVE_LONG");
    check_int(H5T_NATIVE_ULONG, sizeof(unsigned long), 0, "H5T_NATIVE_ULONG");
    check_int(H5T_NATIVE_LLONG, sizeof(long long), 1, "H5T_NATIVE_LLONG");
    check_int(H5T_NATIVE_INT_LEAST16, sizeof(int_least16_t), 1, "H5T_NATIVE_INT_LEAST16");
    check_int(H5T_NATIVE_INT_FAST16, sizeof(int_fast16_t), 1, "H5T_NATIVE_INT_FAST16");
    check_int(H5T_NATIVE_UINT_FAST32, sizeof(uint_fast32_t), 0, "H5T_NATIVE_UINT_FAST32");
    check_int(H5T_NATIVE_INT_FAST64, sizeof(int_fast64_t), 1, "H5T_NATIVE_INT_FAST64");
    check_float(H5T_NATIVE_FLOAT, sizeof(float), FLT_MANT_DIG, FLT_MAX_EXP, "H5T_NATIVE_FLOAT fields");
    check_float(H5T_NATIVE_DOUBLE, sizeof(double), DBL_MANT_DIG, DBL_MAX_EXP, "H5T_NATIVE_DOUBLE fields");
    check_float(H5T_NATIVE_LDOUBLE, sizeof(long double), LDBL_MANT_DIG, LDBL_MAX_EXP,
                "H5T_NATIVE_LDOUBLE fields");
    expect(H5Tget_size(H5T_NATIVE_HSIZE) == sizeof(hsize_t), "H5T_NATIVE_HSIZE size");

    /* long double through H5T's soft conversion, which reads the format
       H5Tinit.c describes: to IEEE F64LE and back */
    {
        long double lv[4] = {1.0L, -2.5L, 1.0e10L, 3.0L / 1024.0L};
        unsigned char buf[4 * 16];
        memcpy(buf, lv, sizeof lv);
        expect(H5Tconvert(H5T_NATIVE_LDOUBLE, H5T_IEEE_F64LE, 4, buf, NULL, H5P_DEFAULT) >= 0,
               "H5Tconvert long double -> F64LE");
        double dv[4];
        memcpy(dv, buf, sizeof dv);
        expect(dv[0] == 1.0 && dv[1] == -2.5 && dv[2] == 1.0e10 && dv[3] == 3.0 / 1024.0,
               "long double -> F64LE values");
        expect(H5Tconvert(H5T_IEEE_F64LE, H5T_NATIVE_LDOUBLE, 4, buf, NULL, H5P_DEFAULT) >= 0,
               "H5Tconvert F64LE -> long double");
        long double lb[4];
        memcpy(lb, buf, sizeof lb);
        expect(lb[0] == lv[0] && lb[1] == lv[1] && lb[2] == lv[2] && lb[3] == lv[3],
               "F64LE -> long double values");
    }
    expect(H5Zfilter_avail(H5Z_FILTER_DEFLATE) > 0, "deflate filter available");
    unsigned szinfo = 0;
    expect(H5Zfilter_avail(H5Z_FILTER_SZIP) > 0 && H5Zget_filter_info(H5Z_FILTER_SZIP, &szinfo) >= 0 &&
               (szinfo & H5Z_FILTER_CONFIG_ENCODE_ENABLED),
           "szip filter available, with encoding");

    static int data[NX][NY], back[NX][NY];
    static double dd[NX], dback[NX];
    static long double ldback[NX], ld[NX], ld2[NX];
    static long long llback[NX][NY];
    for (int i = 0; i < NX; i++) {
        for (int j = 0; j < NY; j++) data[i][j] = (i * NY + j) % 97 - 40;
        dd[i] = i * 0.25 - 3.0;
        ld[i] = (long double)i / 3.0L - 7.0L; /* full long double precision */
    }

    /* write: chunked + deflate int dataset with an attribute, H5LT dataset */
    hid_t f = H5Fcreate(path, H5F_ACC_TRUNC, H5P_DEFAULT, H5P_DEFAULT);
    if (f < 0) {
        printf("FAIL: H5Fcreate %s\n", path);
        return 1;
    }
    hsize_t dims[2] = {NX, NY}, chunk[2] = {16, 16};
    hid_t space = H5Screate_simple(2, dims, NULL);
    hid_t dcpl = H5Pcreate(H5P_DATASET_CREATE);
    expect(H5Pset_chunk(dcpl, 2, chunk) >= 0, "H5Pset_chunk");
    expect(H5Pset_deflate(dcpl, 6) >= 0, "H5Pset_deflate");
    hid_t ds = H5Dcreate2(f, "ints", H5T_STD_I32LE, space, H5P_DEFAULT, dcpl, H5P_DEFAULT);
    expect(ds >= 0, "H5Dcreate2");
    expect(H5Dwrite(ds, H5T_NATIVE_INT, H5S_ALL, H5S_ALL, H5P_DEFAULT, data) >= 0, "H5Dwrite");
    hid_t aspace = H5Screate(H5S_SCALAR);
    hid_t attr = H5Acreate2(ds, "scale", H5T_IEEE_F64LE, aspace, H5P_DEFAULT, H5P_DEFAULT);
    double scale = 2.5;
    expect(attr >= 0 && H5Awrite(attr, H5T_NATIVE_DOUBLE, &scale) >= 0, "attribute write");
    H5Aclose(attr);
    H5Sclose(aspace);
    H5Dclose(ds);
    H5Pclose(dcpl);
    /* the same ints through the szip filter (libaec) */
    dcpl = H5Pcreate(H5P_DATASET_CREATE);
    expect(H5Pset_chunk(dcpl, 2, chunk) >= 0 && H5Pset_szip(dcpl, H5_SZIP_NN_OPTION_MASK, 16) >= 0, "H5Pset_szip");
    ds = H5Dcreate2(f, "ints_szip", H5T_STD_I32LE, space, H5P_DEFAULT, dcpl, H5P_DEFAULT);
    expect(ds >= 0 && H5Dwrite(ds, H5T_NATIVE_INT, H5S_ALL, H5S_ALL, H5P_DEFAULT, data) >= 0, "szip dataset write");
    H5Dclose(ds);
    H5Pclose(dcpl);
    H5Sclose(space);
    hsize_t ddims[1] = {NX};
    expect(H5LTmake_dataset_double(f, "/doubles", 1, ddims, dd) >= 0, "H5LTmake_dataset_double");
    /* long double stored as the native type (its own format in the file) */
    space = H5Screate_simple(1, ddims, NULL);
    ds = H5Dcreate2(f, "ldoubles", H5T_NATIVE_LDOUBLE, space, H5P_DEFAULT, H5P_DEFAULT, H5P_DEFAULT);
    expect(ds >= 0 && H5Dwrite(ds, H5T_NATIVE_LDOUBLE, H5S_ALL, H5S_ALL, H5P_DEFAULT, ld) >= 0,
           "long double dataset write");
    H5Dclose(ds);
    H5Sclose(space);
    expect(H5Fclose(f) >= 0, "H5Fclose");

    /* reopen and read back */
    f = H5Fopen(path, H5F_ACC_RDONLY, H5P_DEFAULT);
    expect(f >= 0, "H5Fopen");
    ds = H5Dopen2(f, "ints", H5P_DEFAULT);
    expect(ds >= 0, "H5Dopen2");
    expect(H5Dread(ds, H5T_NATIVE_INT, H5S_ALL, H5S_ALL, H5P_DEFAULT, back) >= 0, "H5Dread");
    expect(memcmp(data, back, sizeof data) == 0, "ints read back differ");
    expect(H5Dread(ds, H5T_NATIVE_LLONG, H5S_ALL, H5S_ALL, H5P_DEFAULT, llback) >= 0, "H5Dread as long long");
    int ll_ok = 1;
    for (int i = 0; i < NX; i++)
        for (int j = 0; j < NY; j++) ll_ok &= llback[i][j] == data[i][j];
    expect(ll_ok, "ints read as long long differ");
    hsize_t stored = H5Dget_storage_size(ds);
    expect(stored > 0 && stored < sizeof data, "deflate: stored size below the raw size");
    dcpl = H5Dget_create_plist(ds);
    unsigned flags, cd[4];
    size_t ncd = 4;
    char fname[64];
    expect(H5Pget_nfilters(dcpl) == 1 &&
               H5Pget_filter2(dcpl, 0, &flags, &ncd, cd, sizeof fname, fname, NULL) == H5Z_FILTER_DEFLATE,
           "deflate filter on the dataset");
    H5Pclose(dcpl);
    attr = H5Aopen(ds, "scale", H5P_DEFAULT);
    double scale_back = 0;
    expect(attr >= 0 && H5Aread(attr, H5T_NATIVE_DOUBLE, &scale_back) >= 0 && scale_back == scale,
           "attribute read back");
    H5Aclose(attr);
    H5Dclose(ds);
    memset(back, 0, sizeof back);
    ds = H5Dopen2(f, "ints_szip", H5P_DEFAULT);
    expect(ds >= 0 && H5Dread(ds, H5T_NATIVE_INT, H5S_ALL, H5S_ALL, H5P_DEFAULT, back) >= 0 &&
               memcmp(data, back, sizeof data) == 0,
           "szip ints read back");
    H5Dclose(ds);
    expect(H5LTread_dataset_double(f, "/doubles", dback) >= 0, "H5LTread_dataset_double");
    expect(memcmp(dd, dback, sizeof dd) == 0, "doubles read back differ");
    ds = H5Dopen2(f, "/doubles", H5P_DEFAULT);
    expect(ds >= 0 && H5Dread(ds, H5T_NATIVE_LDOUBLE, H5S_ALL, H5S_ALL, H5P_DEFAULT, ldback) >= 0,
           "H5Dread as long double");
    int ld_ok = 1;
    for (int i = 0; i < NX; i++) ld_ok &= ldback[i] == (long double)dd[i];
    expect(ld_ok, "doubles read as long double differ");
    H5Dclose(ds);
    ds = H5Dopen2(f, "ldoubles", H5P_DEFAULT);
    expect(ds >= 0 && H5Dread(ds, H5T_NATIVE_LDOUBLE, H5S_ALL, H5S_ALL, H5P_DEFAULT, ld2) >= 0,
           "long double dataset read back");
    {
        int same = 1;
        for (int i = 0; i < NX; i++) same &= ld2[i] == ld[i];
        expect(same, "long double values read back");
    }
    H5Dclose(ds);
    H5Fclose(f);
    remove(path);

    unsigned maj, min, rel;
    expect(H5get_libversion(&maj, &min, &rel) >= 0, "H5get_libversion");
    expect(maj == H5_VERS_MAJOR && min == H5_VERS_MINOR && rel == H5_VERS_RELEASE, "library version differs from the header's");
    printf("HDF5 %u.%u.%u (header %s, zlib %s): %dx%d ints chunked+deflate -> %llu bytes stored, "
           "H5LT doubles, long double %u bytes\n",
           maj, min, rel, H5_VERS_INFO, zlibVersion(), NX, NY, (unsigned long long)stored,
           (unsigned)sizeof(long double));
    if (fails) return 1;
    puts("OK");
    return 0;
}
