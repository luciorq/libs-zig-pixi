#!/usr/bin/env bash
# utf8proc's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-utf8proc: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-utf8proc: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# BUILD_SHARED_LIBS=OFF (CMAKE_ARGS): libutf8proc.a, compiled with
# UTF8PROC_STATIC (no dllexport). No tests (they download Unicode data).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DUTF8PROC_INSTALL=ON \
  -DUTF8PROC_ENABLE_TESTING=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# libutf8proc.pc (patched: Cflags -DUTF8PROC_STATIC); libutf8proc.a needs
# no system library
grep -E '^Cflags: -I\$\{includedir\} -DUTF8PROC_STATIC *$' "$z/lib/pkgconfig/libutf8proc.pc" >/dev/null \
  || { echo "zig-utf8proc: unexpected Cflags in libutf8proc.pc:" >&2; cat "$z/lib/pkgconfig/libutf8proc.pc" >&2; exit 1; }
zig-toolchain close-pc "$z/lib/pkgconfig/libutf8proc.pc"
install -Dm644 LICENSE.md "$z/licenses/utf8proc/LICENSE.md"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
