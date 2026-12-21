#!/usr/bin/env bash
# c-ares's own CMake build (D1), the static library only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-c-ares: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-c-ares: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# CARES_STATIC=ON, CARES_SHARED=OFF: only libcares.a (target c-ares::cares,
# whose INTERFACE_COMPILE_DEFINITIONS carry CARES_STATICLIB). No tools
# (adig, ahost), no tests. CARES_STATIC_PIC: the archive also links into
# shared objects (R packages).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCARES_STATIC=ON \
  -DCARES_SHARED=OFF \
  -DCARES_STATIC_PIC=ON \
  -DCARES_BUILD_TOOLS=OFF \
  -DCARES_BUILD_TESTS=OFF \
  -DCARES_BUILD_CONTAINER_TESTS=OFF \
  -DBUILD_TESTING=OFF
cmake --build _build
cmake --install _build

p="${ZIG_LIBS_PREFIX}"
rm -f "$p"/lib/*.dll.a "$p"/lib/*.lib "$p"/lib/*.so* "$p"/lib/*.dylib
rm -rf "$p/bin" "$p/share"
ls -la "$p/lib" "$p/lib/pkgconfig"
pcf="$p/lib/pkgconfig/libcares.pc"
echo "== libcares.pc (CMake's)"; cat "$pcf"
# libcares.pc carries -DCARES_STATICLIB in Cflags.private (ares.h
# dllimports every function on Windows without it); close-pc merges
# Cflags.private into Cflags and Libs.private into Libs (D3: one static
# archive, so every consumer needs both)
zig-toolchain close-pc "$pcf"
echo "== libcares.pc"; cat "$pcf"
grep -Eq -- '^Libs:.* -lcares( |$)' "$pcf" || { echo "zig-c-ares: libcares.pc does not link -lcares" >&2; exit 1; }
grep -Eq -- '^Cflags:.*-DCARES_STATICLIB' "$pcf" || { echo "zig-c-ares: libcares.pc lacks -DCARES_STATICLIB in Cflags" >&2; exit 1; }
install -Dm644 LICENSE.md "$p/licenses/c-ares/LICENSE.md"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
