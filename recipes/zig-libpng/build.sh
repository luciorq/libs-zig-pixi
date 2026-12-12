#!/usr/bin/env bash
# libpng's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# on zig-zlib from the host env. zig-toolchain's activation script set
# CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libpng: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libpng: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# -DPNG_FRAMEWORK=OFF: on macOS libpng's CMake also builds png.framework
# (a dylib bundle) by default; elsewhere the option is OFF already.
# -DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON: zig-zlib's include directory as -I,
# not -isystem (the ZLIB::ZLIB imported target's default). For a macOS
# target zig searches its own copy of the SDK headers
# (lib/libc/include/any-darwin-any, which has zlib.h 1.2.12) before any
# -isystem directory, so png.c compiled against the SDK's zlib.h while
# pnglibconf.h was generated with zig-zlib's (1.3.1): pngpriv.h stops at
# "The include path of <zlib.h> is incorrect" (slice7, gfx porter). -I
# comes before zig's directories; on Windows and linux zig has no zlib.h,
# so the same header is found there either way.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPNG_SHARED=OFF \
  -DPNG_STATIC=ON \
  -DPNG_FRAMEWORK=OFF \
  -DPNG_TESTS=OFF \
  -DPNG_TOOLS=OFF \
  -DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON
cmake --build _build
cmake --install _build

# On a linux build host libpng's CMake installs lib/libpng.a and
# lib/pkgconfig/libpng.pc as symlinks to libpng16.a and libpng16.pc. A
# Windows install cannot rely on symlinks: one real file per name (-lpng
# and libpng.pc are what configure scripts and Makevars.win name), the
# same on linux and macOS.
z="${ZIG_LIBS_PREFIX}"
for f in lib/libpng.a lib/pkgconfig/libpng.pc; do
  if [ -L "$z/$f" ]; then cp --remove-destination "$(readlink -f "$z/$f")" "$z/$f"; fi
done
# No libpng-config scripts (bin/, absolute build prefix in them; the .pc
# files say the same), no man pages. lib/cmake/PNG stays: PNGTargets.cmake
# finds the prefix from its own location (_IMPORT_PREFIX) and names zlib as
# the ZLIB::ZLIB target. lib/libpng/libpng16.cmake goes: a second export
# of the same target without the PNG:: namespace, for include() by path
# (find_package(PNG CONFIG) reads lib/cmake/PNG).
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share/man" "$z/lib/libpng"
rmdir "$z/share" 2>/dev/null || true

# libpng16.pc: Requires.private zlib, Libs.private -lz -lm; close-pc moves
# them into Requires and Libs (a static -lpng16 needs zlib).
zig-toolchain close-pc "$z/lib/pkgconfig/libpng16.pc" "$z/lib/pkgconfig/libpng.pc"
install -Dm644 LICENSE "$z/licenses/libpng/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
