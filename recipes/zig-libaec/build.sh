#!/usr/bin/env bash
# libaec's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libaec: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libaec: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# BUILD_SHARED_LIBS=OFF: the static libraries only (1.1's
# BUILD_STATIC_LIBS, ON by default). Only the two static targets are built
# (not graec, the test and benchmark program):
# libaec.a (aec_*) and libsz.a (the SZ_* szip API in sz_compat.c plus the
# aec_* objects again, so -lsz alone links, as Rtools45's hdf5.pc uses it).
cmake -S . -B _build ${CMAKE_ARGS} -DBUILD_SHARED_LIBS=OFF -DBUILD_STATIC_LIBS=ON -DBUILD_TESTING=OFF
cmake --build _build --target aec-static sz-static

# By hand instead of `cmake --install`: install(TARGETS) names graec too,
# and the packaging rules write a libaec-config.cmake. Nothing else is
# installed: no bin/ (graec), no man page, no cmake/ config dir.
# libaec.h is generated (include/libaec.h.in: the AEC_VERSION_* macros).
z="${ZIG_LIBS_PREFIX}"
install -Dm644 _build/src/libaec.a "$z/lib/libaec.a"
install -Dm644 _build/src/libsz.a "$z/lib/libsz.a"
install -Dm644 -t "$z/include" _build/include/libaec.h include/szlib.h
grep -q "^#define AEC_VERSION_STR \"${PKG_VERSION}\"" "$z/include/libaec.h" \
  || { echo "zig-libaec: libaec.h's AEC_VERSION_STR is not ${PKG_VERSION}" >&2; exit 1; }
# libsz.a carries the aec_* objects itself (slice2 S2-F33); .obj on
# Windows
members=$("${AR}" t "$z/lib/libsz.a")
for o in sz_compat encode decode vector; do
  echo "$members" | grep -xE "${o}\.c\.o(bj)?" >/dev/null \
    || { echo "zig-libaec: libsz.a without ${o}.c.o: ${members}" >&2; exit 1; }
done

# Upstream ships no .pc file. libaec.pc for the aec_* API; szip.pc for
# szlib.h's SZ_* API (the name HDF5's and netCDF's builds look for): -lsz
# only, since libsz.a carries the aec_* objects itself and -lsz -laec
# would put each aec_* symbol in two archives of one link. Neither needs a
# define: LIBAEC_DLL_EXPORTED is empty without LIBAEC_SHARED (no
# dllimport). Nor a system library: the objects call only the C library
# (no libm, no threads).
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/libaec.pc" <<PC
prefix=/zig-libs/$(basename "$z")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: libaec
Description: Adaptive Entropy Coding library (CCSDS 121.0-B)
URL: https://github.com/Deutsches-Klimarechenzentrum/libaec
Version: ${PKG_VERSION}
Libs: -L\${libdir} -laec
Cflags: -I\${includedir}
PC
cat > "$pc/szip.pc" <<PC
prefix=/zig-libs/$(basename "$z")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: szip
Description: libaec's szip-compatible SZ_* API (szlib.h)
URL: https://github.com/Deutsches-Klimarechenzentrum/libaec
Version: ${PKG_VERSION}
Libs: -L\${libdir} -lsz
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "$pc/libaec.pc" "$pc/szip.pc"
install -Dm644 LICENSE.txt "$z/licenses/libaec/LICENSE.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
