#!/usr/bin/env bash
# uriparser's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). Arrow C++ requires it (arrow::util::Uri; slice4 S4-F2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-uriparser: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-uriparser: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The library only: no uriparse.exe, docs (Doxygen), tests (GTest) or
# fuzzers; char and wchar_t APIs as upstream's default (Arrow uses char).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DURIPARSER_SHARED_LIBS=OFF \
  -DURIPARSER_BUILD_DOCS=OFF \
  -DURIPARSER_BUILD_TESTS=OFF \
  -DURIPARSER_BUILD_FUZZERS=OFF \
  -DURIPARSER_BUILD_TOOLS=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"
# liburiparser.pc: upstream's CMake target carries URI_STATIC_BUILD as a
# PUBLIC define but its .pc does not; uriparser's headers need it only
# under _MSC_VER (UriBase.h), kept for any consumer (CONTRACT 3)
pc="$z/lib/pkgconfig/liburiparser.pc"
grep -q '^Cflags: -I${includedir}$' "$pc" \
  || { echo "zig-uriparser: unexpected Cflags in liburiparser.pc:" >&2; cat "$pc" >&2; exit 1; }
sed -i 's/^Cflags: -I${includedir}$/Cflags: -I${includedir} -DURI_STATIC_BUILD/' "$pc"
zig-toolchain close-pc "$pc"
# the library is BSD-3-Clause (the LGPL test suite and Apache fuzzers are
# not built)
install -Dm644 COPYING.BSD-3-Clause "$z/licenses/uriparser/COPYING.BSD-3-Clause"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
