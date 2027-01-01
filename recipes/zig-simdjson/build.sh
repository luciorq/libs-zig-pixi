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
# The three parts README.md names under other licences (slice13 D437), whose
# notices exist only in source header comments: src/internal/isadetection.h
# (runtime CPU dispatch, from PyTorch, BSD-3-Clause; lines 1-44) and
# src/to_chars.cpp (Florian Loitsch's Grisu2 as modified by JSON for Modern
# C++, MIT; lines 13-28, with README.md's statement and the MIT terms from
# LICENSE-MIT), both compiled into libsimdjson.a; and string-view-lite
# (Martin Moene, BSL-1.0), copied into the installed include/simdjson.h,
# whose licence text the tarball does not carry: the recipe's
# LICENSE_1_0.txt, vendored from https://www.boost.org/LICENSE_1_0.txt
# (the URL string_view.hpp names; the same file as boost-1.92.0/
# LICENSE_1_0.txt in zig-arrow's Boost source), sha256
# c9bff75738922193e67fa726fa225535870d2aa1059f91452c411736284ad566
[ "$(sed -n '2p' src/internal/isadetection.h)" = 'https://github.com/endorno/pytorch/blob/master/torch/lib/TH/generic/simd/simd.h' ] && [ "$(sed -n '44p' src/internal/isadetection.h)" = '*/' ] \
  || { echo "zig-simdjson: src/internal/isadetection.h lines 1-44 are not the PyTorch notice" >&2; exit 1; }
[ "$(sed -n '14p' src/to_chars.cpp)" = 'implements the Grisu2 algorithm for binary to decimal floating-point' ] && [ "$(sed -n '28p' src/to_chars.cpp)" = '*/' ] \
  || { echo "zig-simdjson: src/to_chars.cpp lines 13-28 are not the Grisu2 notice" >&2; exit 1; }
grep -q '^For efficient number serialization, we bundle Florian Loitsch' <(sed -n '276p' README.md) \
  && grep -q '^Permission is hereby granted' <(sed -n '3p' LICENSE-MIT) \
  || { echo "zig-simdjson: README.md line 276 or LICENSE-MIT line 3 moved" >&2; exit 1; }
grep -q '^// string-view lite, a C++17-like string_view' <(sed -n '3p' include/simdjson/nonstd/string_view.hpp) \
  && grep -q '^// Distributed under the Boost Software License, Version 1.0.' <(sed -n '6p' include/simdjson/nonstd/string_view.hpp) \
  || { echo "zig-simdjson: include/simdjson/nonstd/string_view.hpp is not string-view-lite under BSL-1.0" >&2; exit 1; }
mkdir -p _lic
sed -n '1,44p' src/internal/isadetection.h > _lic/isadetection-NOTICE
{ sed -n '13,28p' src/to_chars.cpp; echo; sed -n '276p' README.md; echo; sed -n '3,18p' LICENSE-MIT; } > _lic/to_chars-NOTICE
install -Dm644 _lic/isadetection-NOTICE "$z/licenses/simdjson/isadetection-NOTICE"
install -Dm644 _lic/to_chars-NOTICE "$z/licenses/simdjson/to_chars-NOTICE"
install -Dm644 "${RECIPE_DIR}/LICENSE_1_0.txt" "$z/licenses/simdjson/string-view-lite-LICENSE_1_0.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
