#!/usr/bin/env bash
# The Khronos OpenCL headers and ICD loader through their own CMake builds
# (D1), static only (D3), into the sub-prefix (D2): OpenCL-Headers first
# (include/CL/, OpenCL-Headers.pc), then OpenCL-ICD-Loader against them
# (find_package(OpenCLHeaders) in the sub-prefix). One package for both
# (SMALL-D1). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-opencl-icd-loader: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-opencl-icd-loader: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# CMAKE_INSTALL_DATADIR=lib: both projects install their CMake package
# files under ${datadir}/cmake and OpenCL-Headers its .pc under
# ${datadir}/pkgconfig; with datadir lib they land in lib/pkgconfig and
# lib/cmake (no share/ in the package, CONTRACT.md 2).
# The headers: an INTERFACE target, nothing is compiled (the C compiler
# only serves GNUInstallDirs' probe). On a macOS target upstream also
# installs include/OpenCL as a symbolic link to CL (the framework's
# include spelling, <OpenCL/opencl.h>); it is removed below (SMALL-D13).
cmake -S opencl-headers -B _build-headers ${CMAKE_ARGS} \
  -DCMAKE_INSTALL_DATADIR=lib -DBUILD_TESTING=OFF -DOPENCL_HEADERS_BUILD_TESTING=OFF
cmake --build _build-headers
cmake --install _build-headers

# The loader, static (OPENCL_ICD_LOADER_BUILD_SHARED_LIBS=OFF; upstream
# then leaves out loader-managed dispatch, which needs the shared build).
# Layers stay on (upstream's default: OPENCL_LAYERS and OPENCL_LAYER_PATH
# are read at run time); no cllayerinfo program, no tests.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_INSTALL_DATADIR=lib \
  -DOPENCL_ICD_LOADER_BUILD_SHARED_LIBS=OFF \
  -DENABLE_OPENCL_LAYERINFO=OFF \
  -DOPENCL_ICD_LOADER_BUILD_TESTING=OFF -DBUILD_TESTING=OFF
cmake --build _build
cmake --install _build

# MinGW: upstream sets the target's PREFIX to "" (for the DLL name
# OpenCL.dll), which also names the static archive OpenCL.a; -lOpenCL
# and the package rule want lib<n>.a (CONVENTIONS.md "Packages")
if [ -f "$z/lib/OpenCL.a" ]; then mv "$z/lib/OpenCL.a" "$z/lib/libOpenCL.a"; fi
[ -f "$z/lib/libOpenCL.a" ] || { echo "zig-opencl-icd-loader: no lib/libOpenCL.a" >&2; ls "$z/lib" >&2; exit 1; }
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin"

# No CMake package files (SMALL-D4): the static loader's
# OpenCLICDLoaderTargets.cmake links OpenCL::Headers and Threads::Threads
# without finding either (its config file only includes the targets
# file), so it does not work on its own; CMake consumers use CMake's
# FindOpenCL, which finds include/CL/cl.h and libOpenCL.a in the
# sub-prefix. The R packages this is for use -lOpenCL or pkg-config.
rm -rf "$z/lib/cmake/OpenCLICDLoader" "$z/lib/cmake/OpenCLHeaders"
rmdir "$z/lib/cmake" 2>/dev/null || true
# No include/OpenCL on macOS (SMALL-D13): consumers that include
# <OpenCL/...> link Apple's framework (-framework OpenCL) and take its
# headers from the SDK, which have Apple's declarations (cl_gl_ext.h's
# CGL sharing, the deprecation attributes); zig-libs is searched before
# the SDK, so upstream's link to CL would put the Khronos headers first.
# The loader's own consumers include <CL/...>.
case "${target_platform}" in
  osx-*)
    [ -L "$z/include/OpenCL" ] || { echo "zig-opencl-icd-loader: no include/OpenCL link on macOS" >&2; ls -l "$z/include" >&2; exit 1; }
    rm "$z/include/OpenCL" ;;
esac
[ ! -e "$z/include/OpenCL" ] || { echo "zig-opencl-icd-loader: unexpected include/OpenCL" >&2; exit 1; }
[ ! -e "$z/share" ] || { echo "zig-opencl-icd-loader: unexpected share/ in the sub-prefix" >&2; ls -R "$z/share" >&2; exit 1; }

# OpenCL.pc: Requires OpenCL-Headers; Libs.private is upstream's system
# libraries: CMake's thread library and -ldl (dlopen) on linux,
# -lcfgmgr32 -lruntimeobject on Windows. On linux the thread library is
# empty (FindThreads links pthread_create without a flag through zig,
# which adds glibc's libpthread by itself, SMALL-F4), but icd_linux.c
# calls pthread_once, in glibc 2.17's libpthread: -lpthread is added for
# a static consumer. -lruntimeobject goes (SMALL-F3):
# no loader object calls into it (the AppX package lookup loads
# kernel32's GetPackagesByPackageFamily at run time) and zig's MinGW has
# no import library of that name, so a link with it fails. -ladvapi32 and
# -lole32 are added on Windows: the registry reads (RegOpenKeyExA,
# RegEnumValueA, RegQueryValueExA, RegCloseKey in icd_windows.c and
# icd_windows_hkr.c) are advapi32's and StringFromGUID2
# (icd_windows_hkr.c) is ole32's, which upstream leaves to the
# compiler's default libraries (the smoke link failed on StringFromGUID2,
# SMALL-F3; zig links advapi32 by default as MinGW gcc does, not ole32
# or cfgmgr32, SMALL-F15). A consumer's link line must name -lcfgmgr32
# and -lole32: a -defaultlib directive in the archive (#pragma
# comment(lib, ...)) is not honoured by zig's link (SMALL-D15).
pc="$z/lib/pkgconfig/OpenCL.pc"
hpc="$z/lib/pkgconfig/OpenCL-Headers.pc"
[ -f "$pc" ] && [ -f "$hpc" ] || { echo "zig-opencl-icd-loader: OpenCL.pc or OpenCL-Headers.pc missing" >&2; ls "$z/lib/pkgconfig" >&2; exit 1; }
grep -q '^Requires: OpenCL-Headers$' "$pc" || { echo "zig-opencl-icd-loader: OpenCL.pc does not require OpenCL-Headers" >&2; cat "$pc" >&2; exit 1; }
case "${target_platform}" in
  win-*)
    grep -q '^Libs.private: *-lcfgmgr32 -lruntimeobject *$' "$pc" \
      || { echo "zig-opencl-icd-loader: unexpected Libs.private in OpenCL.pc" >&2; cat "$pc" >&2; exit 1; }
    sed -i 's/^Libs.private: .*/Libs.private: -lcfgmgr32/' "$pc"
    zig-toolchain close-pc --libs "-ladvapi32 -lole32" "$pc" ;;
  linux-*)
    grep -q '^Libs.private: *-ldl *$' "$pc" \
      || { echo "zig-opencl-icd-loader: unexpected Libs.private in OpenCL.pc" >&2; cat "$pc" >&2; exit 1; }
    zig-toolchain close-pc --libs "-lpthread" "$pc" ;;
  *)
    zig-toolchain close-pc "$pc" ;;
esac
zig-toolchain close-pc "$hpc"
install -Dm644 LICENSE "$z/licenses/opencl-icd-loader/LICENSE"
install -Dm644 opencl-headers/LICENSE "$z/licenses/opencl-headers/LICENSE"
# loader/windows/adapter.h (included by icd_windows_dxgk.c, in the
# Windows archives) comes from the Vulkan loader: its Valve and LunarG
# copyright lines exist only in its header comment. Installed on every
# subdir (one package_contents entry), after checking the first and the
# last line (a moved header stops the build).
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-opencl-icd-loader: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
notice loader/windows/adapter.h 2 18 \
  '* Copyright (c) 2019-2026 The Khronos Group Inc.' \
  '* Author: Lenny Komow <lenny@lunarg.com>' \
  > "$z/licenses/opencl-icd-loader/adapter-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
