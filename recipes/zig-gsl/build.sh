#!/usr/bin/env bash
# GSL's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104). As
# Rtools45 builds it (r-windows/rtools-packages mingw-w64-gsl: plain
# configure, GSL's own CBLAS; slice2 S2-F21).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-gsl: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-gsl: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive, no shared library (--disable-shared
# builds none; removed in case); no programs (gsl-histogram,
# gsl-randist) and no gsl-config (a script with the prefix compiled in;
# gsl.pc carries the same flags); no man, info pages or aclocal macro.
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.la "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share"

# upstream's gsl.pc: -lgsl -lgslcblas and -lm (zig's MinGW libc carries
# the math functions; -lm resolves to it; on linux it is glibc's libm,
# on macOS libSystem). Closed and relocatable (DESIGN 5.5).
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/gsl.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/gsl/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
