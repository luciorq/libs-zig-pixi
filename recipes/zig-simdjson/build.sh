#!/usr/bin/env bash
# simdjson's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-simdjson: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-simdjson: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# As Arrow's bundled copy (build_simdjson): SIMDJSON_EXCEPTIONS=OFF (a
# PUBLIC define, so the exported target and, patched, simdjson.pc carry
# SIMDJSON_EXCEPTIONS=0), no precompiled headers (they make the archive
# depend on the build). SIMDJSON_DEVELOPER_MODE=OFF: no tests, tools,
# benchmarks, examples or fuzzers. Threads on (the default; a PUBLIC
# SIMDJSON_THREADS_ENABLED=1, which changes document_stream's layout).
# Implementations: simdjson's default, every one the compiler supports
# and the CPU may select at run time (runtime dispatch through target
# attributes; the package test's smoke program prints them).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON \
  -DSIMDJSON_EXCEPTIONS=OFF \
  -DSIMDJSON_DEVELOPER_MODE=OFF \
  -DSIMDJSON_ENABLE_THREADS=ON \
  -DSIMDJSON_BUILD_STATIC_LIB=OFF \
  -DSIMDJSON_INSTALL=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# The exported target carries the defines the archive is built with
t="$z/lib/cmake/simdjson/simdjsonTargets.cmake"
# (SIMDJSON_DEVELOPMENT_CHECKS only for a Debug consumer, upstream since 4.6.8)
grep -E 'INTERFACE_COMPILE_DEFINITIONS ".*SIMDJSON_EXCEPTIONS=0' "$t" >/dev/null \
  || { echo "zig-simdjson: simdjson::simdjson lacks SIMDJSON_EXCEPTIONS=0:" >&2; grep -n INTERFACE "$t" >&2; exit 1; }
! grep -E 'INTERFACE_COMPILE_DEFINITIONS "(.*;)?SIMDJSON_DEVELOPMENT_CHECKS' "$t" \
  || { echo "zig-simdjson: simdjson::simdjson gives SIMDJSON_DEVELOPMENT_CHECKS to Release consumers" >&2; exit 1; }
pcf="$z/lib/pkgconfig/simdjson.pc"
grep -E '^Cflags: -I\$\{includedir\} -DSIMDJSON_THREADS_ENABLED=1 -DSIMDJSON_EXCEPTIONS=0 *$' "$pcf" >/dev/null \
  || { echo "zig-simdjson: unexpected Cflags in simdjson.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
install -Dm644 LICENSE "$z/licenses/simdjson/LICENSE"
install -Dm644 LICENSE-MIT "$z/licenses/simdjson/LICENSE-MIT"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
