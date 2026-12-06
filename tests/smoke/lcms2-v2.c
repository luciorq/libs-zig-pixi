/* zig-lcms2 smoke test (v2, for the six-subdir recipe, slice7: lcms2.c
   with its threads through pthreads on linux and macOS; lcms2.c stays as
   the published Windows packages carry it): the library's encoded
   version against the header's LCMS_VERSION; built-in sRGB and Lab v4
   (D50) profiles; an sRGB -> Lab transform on known colours checked
   against their published D50 Lab values (CIE76 delta E below 1.0) and
   the reverse Lab -> sRGB round trip (each 8-bit channel back within 1);
   the sRGB profile saved to memory, reopened and checked (colour space,
   PCS, version, description) and used for the same transform; and four
   threads, each with its own context (cmsCreateContext/cmsDeleteContext
   take lcms2's global context-pool lock, a Win32 critical section on
   Windows, a pthread mutex elsewhere), doing the round trip at once. No
   files, no network; prints OK. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#else
#include <pthread.h>
#endif
#include <lcms2.h>

struct ref { const char *name; cmsUInt8Number rgb[3]; cmsCIELab lab; };

/* sRGB (IEC 61966-2-1) in the ICC D50 PCS (Bradford-adapted, as lcms2's
   built-in sRGB profile), rounded to 0.01 */
static const struct ref refs[] = {
    {"white", {255, 255, 255}, {100.00, 0.00, 0.00}},
    {"black", {0, 0, 0}, {0.00, 0.00, 0.00}},
    {"red", {255, 0, 0}, {54.29, 80.80, 69.89}},
    {"green", {0, 255, 0}, {87.82, -79.29, 80.99}},
    {"blue", {0, 0, 255}, {29.57, 68.30, -112.03}},
    {"gray128", {128, 128, 128}, {53.59, 0.00, 0.00}},
};
#define NREF (sizeof refs / sizeof refs[0])

static int fails = 0;

static void errhandler(cmsContext c, cmsUInt32Number code, const char *text) {
    (void)c;
    printf("lcms2 error %u: %s\n", (unsigned)code, text);
}

/* sRGB -> Lab against refs, then Lab -> sRGB; returns 1 when all match */
static int roundtrip(cmsContext ctx, cmsHPROFILE srgb, cmsHPROFILE lab,
                     const char *tag, int verbose) {
    int ok = 1;
    cmsHTRANSFORM fwd = cmsCreateTransformTHR(ctx, srgb, TYPE_RGB_8, lab,
        TYPE_Lab_DBL, INTENT_RELATIVE_COLORIMETRIC, 0);
    cmsHTRANSFORM back = cmsCreateTransformTHR(ctx, lab, TYPE_Lab_DBL, srgb,
        TYPE_RGB_8, INTENT_RELATIVE_COLORIMETRIC, 0);
    if (!fwd || !back) {
        printf("FAIL %s: cmsCreateTransform\n", tag);
        if (fwd) cmsDeleteTransform(fwd);
        if (back) cmsDeleteTransform(back);
        return 0;
    }
    for (size_t i = 0; i < NREF; i++) {
        cmsCIELab got;
        cmsUInt8Number rgb[3];
        cmsDoTransform(fwd, refs[i].rgb, &got, 1);
        double de = cmsDeltaE(&got, &refs[i].lab);
        cmsDoTransform(back, &got, rgb, 1);
        int drift = 0;
        for (int k = 0; k < 3; k++)
            if (abs((int)rgb[k] - (int)refs[i].rgb[k]) > 1) drift = 1;
        if (verbose)
            printf("%-8s rgb %3u %3u %3u -> Lab %7.2f %7.2f %8.2f (dE %.3f) -> rgb %3u %3u %3u\n",
                   refs[i].name, refs[i].rgb[0], refs[i].rgb[1], refs[i].rgb[2],
                   got.L, got.a, got.b, de, rgb[0], rgb[1], rgb[2]);
        if (!(de < 1.0) || drift) {
            printf("FAIL %s: %s (dE %.3f, back %u %u %u)\n", tag,
                   refs[i].name, de, rgb[0], rgb[1], rgb[2]);
            ok = 0;
        }
    }
    cmsDeleteTransform(fwd);
    cmsDeleteTransform(back);
    return ok;
}

static int work(int *res) {
    *res = 0;
    for (int it = 0; it < 20; it++) {
        cmsContext ctx = cmsCreateContext(NULL, NULL);
        if (!ctx) return 1;
        cmsHPROFILE s = cmsCreate_sRGBProfileTHR(ctx);
        cmsHPROFILE l = cmsCreateLab4ProfileTHR(ctx, NULL);
        int ok = s && l && roundtrip(ctx, s, l, "thread", 0);
        if (s) cmsCloseProfile(s);
        if (l) cmsCloseProfile(l);
        cmsDeleteContext(ctx);
        if (!ok) return 1;
    }
    *res = 1;
    return 0;
}

#ifdef _WIN32
static DWORD WINAPI worker(LPVOID arg) { return (DWORD)work(arg); }
#else
static void *worker(void *arg) { work(arg); return NULL; }
#endif

int main(void) {
    cmsSetLogErrorHandler(errhandler);

    int v = cmsGetEncodedCMMversion();
    printf("lcms2 %d (header %d)\n", v, LCMS_VERSION);
    if (v != LCMS_VERSION) { printf("FAIL: version\n"); fails++; }

    cmsHPROFILE srgb = cmsCreate_sRGBProfile();
    cmsHPROFILE lab = cmsCreateLab4Profile(NULL); /* NULL: D50 */
    if (!srgb || !lab) { printf("FAIL: built-in profiles\n"); return 1; }
    if (cmsGetColorSpace(srgb) != cmsSigRgbData
        || cmsGetPCS(srgb) != cmsSigXYZData
        || cmsGetColorSpace(lab) != cmsSigLabData
        || cmsGetDeviceClass(lab) != cmsSigAbstractClass) {
        printf("FAIL: profile signatures\n"); fails++;
    }
    if (!roundtrip(NULL, srgb, lab, "built-in", 1)) fails++;

    /* save to memory (size query, then the bytes), reopen */
    cmsUInt32Number n = 0;
    if (!cmsSaveProfileToMem(srgb, NULL, &n) || n < 128) {
        printf("FAIL: cmsSaveProfileToMem size (%u)\n", (unsigned)n);
        return 1;
    }
    unsigned char *mem = malloc(n);
    if (!mem || !cmsSaveProfileToMem(srgb, mem, &n)) {
        printf("FAIL: cmsSaveProfileToMem\n"); return 1;
    }
    /* ICC header: bytes 36..39 are the 'acsp' file signature */
    if (memcmp(mem + 36, "acsp", 4) != 0) { printf("FAIL: no acsp\n"); fails++; }
    cmsHPROFILE re = cmsOpenProfileFromMem(mem, n);
    if (!re) { printf("FAIL: cmsOpenProfileFromMem\n"); return 1; }
    char desc[256] = "";
    cmsGetProfileInfoASCII(re, cmsInfoDescription, "en", "US", desc, sizeof desc);
    printf("reopened %u bytes: v%.1f '%s'\n", (unsigned)n, cmsGetProfileVersion(re), desc);
    if (cmsGetColorSpace(re) != cmsSigRgbData || cmsGetPCS(re) != cmsSigXYZData
        || cmsGetProfileVersion(re) < 4.0 || strstr(desc, "sRGB") == NULL
        || !cmsIsMatrixShaper(re)) {
        printf("FAIL: reopened profile\n"); fails++;
    }
    if (!roundtrip(NULL, re, lab, "reopened", 0)) fails++;
    cmsCloseProfile(re);
    free(mem);
    cmsCloseProfile(lab);
    cmsCloseProfile(srgb);

    /* four threads, one context each */
    int res[4];
#ifdef _WIN32
    HANDLE th[4];
    for (int i = 0; i < 4; i++) {
        th[i] = CreateThread(NULL, 0, worker, &res[i], 0, NULL);
        if (!th[i]) { printf("FAIL: CreateThread\n"); return 1; }
    }
    WaitForMultipleObjects(4, th, TRUE, INFINITE);
    for (int i = 0; i < 4; i++) CloseHandle(th[i]);
#else
    pthread_t th[4];
    for (int i = 0; i < 4; i++) {
        if (pthread_create(&th[i], NULL, worker, &res[i]) != 0) {
            printf("FAIL: pthread_create\n"); return 1;
        }
    }
    for (int i = 0; i < 4; i++) pthread_join(th[i], NULL);
#endif
    for (int i = 0; i < 4; i++) {
        if (!res[i]) { printf("FAIL: thread %d\n", i); fails++; }
    }
    printf("threads: 4 x 20 contexts\n");

    if (fails) { printf("FAILED %d\n", fails); return 1; }
    printf("OK\n");
    return 0;
}
