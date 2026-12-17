#!/usr/bin/env bash
# libde265's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libde265: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libde265: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The library only: no dec265 tool (ENABLE_DECODER, it needs SDL for
# display), no encoder, no sherlock265, no SDL, no fuzzers. SIMD on: the
# SSE4.1, AVX2 and AVX-512 kernels are compiled with their own -m flags and
# chosen at run time (x86/sse.cc: cpuid, __builtin_cpu_supports), so the
# rest stays -mcpu=baseline (CONTRACT 4); NEON on aarch64.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_SHARED_LIBS=OFF \
  -DENABLE_SDL=OFF \
  -DENABLE_DECODER=OFF \
  -DENABLE_ENCODER=OFF \
  -DENABLE_SHERLOCK265=OFF \
  -DENABLE_INTERNAL_DEVELOPMENT_TOOLS=OFF \
  -DWITH_FUZZERS=OFF \
  -DENABLE_SIMD=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# de265.h declares the API dllimport on Windows unless
# LIBDE265_STATIC_BUILD is defined; upstream's .pc has it in
# Cflags.private, which pkg-config reads only with --static. A static-only
# package: into Cflags, so a plain `pkg-config --cflags` consumer (libheif)
# gets it. Neutral prefix, then close-pc makes it relocatable.
pc="$z/lib/pkgconfig/libde265.pc"
sed -i -e '/^Cflags.private:/d' -e 's|^Cflags: .*|& -DLIBDE265_STATIC_BUILD|' "$pc"
grep -q '^Cflags: .*-DLIBDE265_STATIC_BUILD' "$pc" || { echo "zig-libde265: no LIBDE265_STATIC_BUILD in $pc" >&2; cat "$pc" >&2; exit 1; }
zig-toolchain close-pc "$pc"
install -Dm644 COPYING "$z/licenses/libde265/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
