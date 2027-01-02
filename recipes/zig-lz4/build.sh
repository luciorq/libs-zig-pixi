#!/usr/bin/env bash
# lz4's own CMake build (D1; build/cmake), static only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-lz4: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-lz4: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# BUILD_SHARED_LIBS=OFF (CMAKE_ARGS) with BUILD_STATIC_LIBS=ON: liblz4.a
# (named lz4_static only for MSVC with a shared build too). The CLI
# (lz4.exe, GPL) is not built. liblz4.pc has no Libs.private: liblz4.a
# needs no system library.
cmake -S build/cmake -B _build ${CMAKE_ARGS} \
  -DBUILD_STATIC_LIBS=ON \
  -DLZ4_BUILD_CLI=OFF \
  -DLZ4_POSITION_INDEPENDENT_LIB=ON
cmake --build _build
cmake --install _build

rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
# share/man/man1/lz4.1: the CLI's man page, installed even without the CLI
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share"

zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/liblz4.pc"
install -Dm644 lib/LICENSE "${ZIG_LIBS_PREFIX}/licenses/lz4/LICENSE"
# lib/lz4file.c in liblz4.a and the installed lz4file.h are Xiaomi Inc.'s
# LZ4 file library (BSD-2-Clause under its own copyright), which
# lib/LICENSE (Yann Collet only) does not name; the notice exists only in
# the source file's header comment (lines 1-33) (slice13 D437)
[ "$(sed -n '3p' lib/lz4file.c)" = ' * Copyright (C) 2022, Xiaomi Inc.' ] && [ "$(sed -n '33p' lib/lz4file.c)" = ' */' ] \
  || { echo "zig-lz4: lib/lz4file.c lines 1-33 are not Xiaomi's notice" >&2; exit 1; }
mkdir -p _lic
sed -n '1,33p' lib/lz4file.c > _lic/lz4file-NOTICE
install -Dm644 _lic/lz4file-NOTICE "${ZIG_LIBS_PREFIX}/licenses/lz4/lz4file-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
