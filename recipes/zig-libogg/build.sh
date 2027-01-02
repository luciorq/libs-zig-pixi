#!/usr/bin/env bash
# libogg's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libogg: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libogg: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# CMake, not configure (FFMPEG-D4): the same build for all six subdirs
# (libvorbis's configure, the companion library, picks -ffast-math and -g
# per host triple). The library, its headers, ogg.pc and the CMake package
# files; no HTML docs (INSTALL_DOCS), no tests.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DINSTALL_DOCS=OFF \
  -DINSTALL_PKG_CONFIG_MODULE=ON \
  -DINSTALL_CMAKE_PACKAGE_MODULE=ON \
  -DBUILD_TESTING=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libogg: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# OggConfig.cmake (configure_package_config_file, PACKAGE_PREFIX_DIR) and
# OggTargets.cmake are relative to their own directory; nothing under
# lib/cmake may name the host prefix
if grep -rn -F "${PREFIX}" "$z/lib/cmake/Ogg"; then echo "zig-libogg: absolute prefix in lib/cmake/Ogg" >&2; exit 1; fi

# ogg.pc: Libs -logg, no private fields; libogg calls no system library
zig-toolchain close-pc "$z/lib/pkgconfig/ogg.pc"
install -Dm644 COPYING "$z/licenses/libogg/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
