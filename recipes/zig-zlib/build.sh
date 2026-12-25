#!/usr/bin/env bash
# zlib's own CMake build (D1), static only (D3), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-zlib: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-zlib: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# zlib 1.4's CMake build (rewritten in 1.3.2): static only through
# ZLIB_BUILD_SHARED, no test programs; zlib.pc goes to lib/pkgconfig
# (CMAKE_INSTALL_LIBDIR).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DZLIB_BUILD_SHARED=OFF \
  -DZLIB_BUILD_STATIC=ON \
  -DZLIB_BUILD_TESTING=OFF
cmake --build _build
cmake --install _build

# lib<n>.a only: on Windows zlib's CMake names the archive libzs.a (its
# .pc says -lz; on linux and macOS it is libz.a already). The .so/.dylib
# removal is a guard.
if [ -f "${ZIG_LIBS_PREFIX}/lib/libzs.a" ]; then
  mv "${ZIG_LIBS_PREFIX}/lib/libzs.a" "${ZIG_LIBS_PREFIX}/lib/libz.a"
fi
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
# no CMake package config: with the static library alone its
# ZLIBConfig.cmake reports ZLIB not found unless COMPONENTS static is
# asked for, and consumers find zlib through CMake's FindZLIB and zlib.pc,
# as with 1.3.1 (which installed none). No man page, no docs.
rm -rf "${ZIG_LIBS_PREFIX}/lib/cmake/zlib" "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share"
rmdir "${ZIG_LIBS_PREFIX}/lib/cmake" 2>/dev/null || true

zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/zlib.pc"
install -Dm644 LICENSE "${ZIG_LIBS_PREFIX}/licenses/zlib/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
