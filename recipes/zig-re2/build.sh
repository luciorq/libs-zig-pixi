#!/usr/bin/env bash
# re2's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# on zig-abseil from the host env (find_package(absl), abseil's
# lib/cmake/absl in the sub-prefix). zig-toolchain's activation script set
# CMAKE_ARGS, ZIG_LIBS_PREFIX, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-re2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-re2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# C++17: zig-abseil is built as C++17 (its absl::string_view, optional,
# ... are the std ones), and re2's headers include abseil's. No ICU (as
# Rtools45 and Arrow's bundled re2), no tests, benchmarks or Python.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_CXX_STANDARD=17 \
  -DRE2_BUILD_TESTING=OFF \
  -DRE2_USE_ICU=OFF \
  -DRE2_BUILD_FRAMEWORK=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# re2.pc (patched: a prefix= line, no -pthread) requires the absl_*.pc
# modules re2 links (CMakeLists.txt ABSL_DEPS), so pkg-config's own
# closure gives every archive in link order, and abseil's Windows system
# libraries with abseil's .pc files.
pcf="$z/lib/pkgconfig/re2.pc"
grep -E '^Requires: absl_absl_check .*absl_synchronization *$' "$pcf" >/dev/null \
  || { echo "zig-re2: re2.pc does not require abseil:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
install -Dm644 LICENSE "$z/licenses/re2/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
