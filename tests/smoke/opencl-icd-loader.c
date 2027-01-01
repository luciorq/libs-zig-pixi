/* zig-opencl-icd-loader smoke test: the Khronos headers at OpenCL 3.0
   with the deprecated 1.2 API declared (CRAN's OpenCL defines
   CL_USE_DEPRECATED_OPENCL_1_2_APIS), the header-only cl_half conversions, and
   the static ICD loader: clGetPlatformIDs either finds platforms (an ICD
   installed on the host: their names and versions are printed) or
   reports CL_PLATFORM_NOT_FOUND_KHR with none; on linux and macOS the
   vendor directory is pointed at an empty one first (OCL_ICD_VENDORS), so
   the answer is "none" there. clGetPlatformInfo on a NULL platform
   without platforms is CL_INVALID_PLATFORM, and
   clGetExtensionFunctionAddress of an unknown name is NULL. Prints OK. */
#define CL_TARGET_OPENCL_VERSION 300
#define CL_USE_DEPRECATED_OPENCL_1_1_APIS 1
#define CL_USE_DEPRECATED_OPENCL_1_2_APIS 1
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <CL/opencl.h>
#include <CL/cl_half.h>
#include <CL/cl_icd.h>
#ifndef _WIN32
#include <unistd.h>
#endif

#ifndef CL_VERSION_3_0
#error "CL/cl.h does not declare OpenCL 3.0"
#endif
#ifndef CL_PLATFORM_NOT_FOUND_KHR
#error "CL/cl_ext.h does not declare cl_khr_icd"
#endif

int main(void) {
    int bad = 0;
    if (cl_half_from_float(1.0f, CL_HALF_RTE) != 0x3C00 || cl_half_to_float(0xC000) != -2.0f) {
        printf("FAIL: cl_half conversions\n");
        bad++;
    } else printf("cl_half: 1.0 -> 0x3c00, 0xc000 -> -2.0\n");

#ifndef _WIN32
    char dir[] = "/tmp/zig-opencl-XXXXXX";
    if (!mkdtemp(dir)) { printf("FAIL: mkdtemp\n"); return 1; }
    setenv("OCL_ICD_VENDORS", dir, 1);
    unsetenv("OCL_ICD_FILENAMES");
#endif

    cl_uint n = 0;
    cl_int err = clGetPlatformIDs(0, NULL, &n);
    if (err == CL_SUCCESS && n > 0) {
        cl_platform_id ids[16];
        if (n > 16) n = 16;
        err = clGetPlatformIDs(n, ids, NULL);
        for (cl_uint i = 0; err == CL_SUCCESS && i < n; i++) {
            char name[256] = "", ver[256] = "";
            clGetPlatformInfo(ids[i], CL_PLATFORM_NAME, sizeof name, name, NULL);
            clGetPlatformInfo(ids[i], CL_PLATFORM_VERSION, sizeof ver, ver, NULL);
            printf("platform %u: %s (%s)\n", i, name, ver);
        }
#ifndef _WIN32
        printf("FAIL: platforms found with an empty OCL_ICD_VENDORS\n");
        bad++;
#endif
    } else if (err == CL_PLATFORM_NOT_FOUND_KHR && n == 0) {
        printf("clGetPlatformIDs: no platform (CL_PLATFORM_NOT_FOUND_KHR)\n");
        size_t sz = 0;
        cl_int e2 = clGetPlatformInfo(NULL, CL_PLATFORM_NAME, 0, NULL, &sz);
        if (e2 != CL_INVALID_PLATFORM) { printf("FAIL: clGetPlatformInfo(NULL): %d\n", (int)e2); bad++; }
        else printf("clGetPlatformInfo(NULL): CL_INVALID_PLATFORM\n");
    } else {
        printf("FAIL: clGetPlatformIDs: %d (%u platforms)\n", (int)err, n);
        bad++;
    }
    if (clGetExtensionFunctionAddress("clZigNoSuchFunctionKHR") != NULL) {
        printf("FAIL: an unknown extension function has an address\n");
        bad++;
    }
#ifndef _WIN32
    rmdir(dir);
#endif
    if (bad) return 1;
    printf("OK\n");
    return 0;
}
