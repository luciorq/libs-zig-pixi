#!/usr/bin/env bash
# PCRE2's own CMake build (D1), static only (D3), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-pcre2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-pcre2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The 8-bit library and its POSIX wrapper (Rtools45's, what libgit2 and
# most R packages use), the 16-bit one (also in Rtools45) and the 32-bit
# one (one more option, no other cost). Unicode on (the default). JIT on
# for all six subdirs (slice7 D191): the engine CRAN's linux and macOS R
# link (Rtools45's archives have none; builds 0 and 1 had it off).
# PCRE2's sljit allocates executable memory with VirtualAlloc on Windows
# and with MAP_JIT plus pthread_jit_write_protect_np on Apple arm64 (W^X).
# With BUILD_SHARED_LIBS off the .pc files carry
# -DPCRE2_STATIC (pcre2.h dllimports every function without it) and the
# archives are lib<n>.a (pcre2-8-static only with MSVC).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_STATIC_LIBS=ON \
  -DPCRE2_BUILD_PCRE2_8=ON \
  -DPCRE2_BUILD_PCRE2_16=ON \
  -DPCRE2_BUILD_PCRE2_32=ON \
  -DPCRE2_SUPPORT_UNICODE=ON \
  -DPCRE2_SUPPORT_JIT=ON \
  -DPCRE2_BUILD_PCRE2GREP=OFF \
  -DPCRE2_BUILD_TESTS=OFF \
  -DPCRE2_SHOW_REPORT=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# bin/ holds pcre2-config (a shell script for the build machine, with the
# build's absolute prefix); share/ the docs and man pages.
rm -rf "$z/bin" "$z/share"
# lib/cmake/pcre2 stays: pcre2-targets.cmake locates the archives through
# _IMPORT_PREFIX; no absolute path may be in it
if grep -rl "${PREFIX}\|${BUILD_PREFIX}\|${SRC_DIR}" "$z/lib/cmake"; then
  echo "zig-pcre2: absolute path in lib/cmake/pcre2" >&2; exit 1
fi

for m in 8 16 32 posix; do
  pcf="$z/lib/pkgconfig/libpcre2-$m.pc"
  zig-toolchain close-pc "$pcf"
done
for m in 8 16 32; do
  grep -E '^Cflags:.* -DPCRE2_STATIC( |$)' "$z/lib/pkgconfig/libpcre2-$m.pc" >/dev/null \
    || { echo "zig-pcre2: -DPCRE2_STATIC missing from libpcre2-$m.pc" >&2; cat "$z/lib/pkgconfig/libpcre2-$m.pc" >&2; exit 1; }
done
grep -E '^Requires: *libpcre2-8 *$' "$z/lib/pkgconfig/libpcre2-posix.pc" >/dev/null \
  || { echo "zig-pcre2: libpcre2-posix.pc does not require libpcre2-8" >&2; cat "$z/lib/pkgconfig/libpcre2-posix.pc" >&2; exit 1; }
install -Dm644 LICENCE.md "$z/licenses/pcre2/LICENCE.md"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
