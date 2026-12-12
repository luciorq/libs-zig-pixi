#!/usr/bin/env bash
# OpenJPEG's own CMake build (D1), static only (D3), into the sub-prefix
# (D2): libopenjp2 alone, as the library part of Rtools45's 2.5.4
# (slice5 D145, D146). zig-toolchain's activation script set CMAKE_ARGS
# (Release, BUILD_SHARED_LIBS=OFF), ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-openjpeg: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-openjpeg: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The library only: BUILD_CODEC off (no opj_compress/opj_decompress/
# opj_dump, which are what pull libpng, libtiff and lcms2 into Rtools45's
# libopenjp2.pc), no JPIP, no viewer, no Java, no tests, no docs, no LUT
# generator. OpenJPEG looks for no pkg-config module in this
# configuration; PKG_CONFIG_EXECUTABLE=false keeps a pkg-config the host
# has on PATH out all the same (slice4 S4-F7).
# Threads: OPJ_USE_THREAD (upstream's default, on). With zig's MinGW
# headers CMake's FindThreads reports both Win32 threads and pthreads, so
# src/lib/openjp2/CMakeLists.txt adds -DMUTEX_win32 and -DMUTEX_pthread;
# thread.c tests MUTEX_win32 first, so the thread pool is Win32's
# (_beginthreadex, critical sections, events), the same set of imports
# as Rtools45's libopenjp2.a, and opj_has_thread_support() is 1. On linux
# and macOS only -DMUTEX_pthread (the pthread pool). Checked below: a
# build without the OS's define would fall to winpthreads or to the stub
# (no threads).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_CODEC=OFF \
  -DBUILD_JPIP=OFF \
  -DBUILD_JPIP_SERVER=OFF \
  -DBUILD_VIEWER=OFF \
  -DBUILD_JAVA=OFF \
  -DBUILD_TESTING=OFF \
  -DBUILD_UNIT_TESTS=OFF \
  -DBUILD_DOC=OFF \
  -DBUILD_LUTS_GENERATOR=OFF \
  -DOPJ_USE_THREAD=ON
echo "zig-openjpeg: thread defines in the build:"
grep -oE -- '-DMUTEX_[a-z0-9]+' _build/build.ninja | sort | uniq -c
case "${target_platform}" in
  win-*) mutex=win32 ;;
  *) mutex=pthread ;;
esac
grep -q -- "-DMUTEX_${mutex}" _build/build.ninja \
  || { echo "zig-openjpeg: no -DMUTEX_${mutex} in the build" >&2; exit 1; }
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# lib/cmake/openjpeg-2.5 holds the CMake config; consumers read
# libopenjp2.pc. Nothing else should be outside lib/ and include/.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake" "$z/lib/openjpeg-2.5"

# libopenjp2.pc, closed. Rtools45's says Requires: lcms2 libpng
# libtiff-4 zlib, for its codec tools; libopenjp2.a itself needs only
# kernel32 and the C runtime (llvm-nm), which every link has, so no
# Requires and no extra Libs. Upstream's Libs.private is empty here on
# Windows and -lm on linux and macOS (kept: upstream's; no thread
# library either way: CMAKE_THREAD_LIBS_INIT is empty, zig links
# pthreads with the C library), and Cflags.private has -DOPJ_STATIC:
# without it openjpeg.h declares every function __declspec(dllimport) on
# _WIN32 (a no-op elsewhere). close-pc moves both into the public fields.
case "${target_platform}" in
  win-*) libs_private='' ;;
  *) libs_private='-lm' ;;
esac
pcf="$z/lib/pkgconfig/libopenjp2.pc"
grep -E '^Libs: -L\$\{libdir\} -lopenjp2 *$' "$pcf" >/dev/null \
  && grep -E "^Libs\\.private: *${libs_private} *\$" "$pcf" >/dev/null \
  && grep -E '^Cflags: -I\$\{includedir\} *$' "$pcf" >/dev/null \
  && grep -E '^Cflags\.private: -DOPJ_STATIC *$' "$pcf" >/dev/null \
  && grep -E '^includedir=\$\{prefix\}/include/openjpeg-2\.5$' "$pcf" >/dev/null \
  && ! grep -E '^Requires' "$pcf" >/dev/null \
  || { echo "zig-openjpeg: unexpected libopenjp2.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
echo "zig-openjpeg: libopenjp2.pc closed:"; cat "$pcf"
install -Dm644 LICENSE "$z/licenses/openjpeg/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
