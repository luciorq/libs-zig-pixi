#!/usr/bin/env bash
# CoinUtils' own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-zlib and zig-bzip2 from the host env (COINOR-D2). Only the library,
# its headers and coinutils.pc; no tests, no docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-coinutils: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-coinutils: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# The project directory's configure (CoinUtils/), not the top-level one,
# which only recurses into it (and into ThirdParty/, absent here)
# (COINOR-D4).
# CXXFLAGS/CFLAGS: COIN-OR's configure uses its own optimization flags
# (-O3 ... -DNDEBUG) only when CXXFLAGS is unset; the activation sets it,
# so -O2 (as the other recipes) and -DNDEBUG (upstream's release define:
# without it CoinUtils' asserts stay in) are passed here.
# F77=unavailable: COIN-OR's AC_COIN_PROG_F77 skips every Fortran check
# (name mangling for BLAS/LAPACK) only for that value; zig-toolchain
# configure's F77=no would be taken as a compiler name and fail the
# Fortran wrapper checks (COINOR-F2).
# --without-blas --without-lapack: no dense factorization through LAPACK
# (COINOR-D3), so no Fortran name mangling and no zig-lapack dependency;
# CoinUtils' own factorizations serve Clp. GLPK and the COIN-OR data
# packages are found only through pkg-config (none here); readline only
# with --enable-gnu-packages (off by default).
# CPPFLAGS/LDFLAGS: the sub-prefix as plain flags, so that
# AC_COIN_CHECK_GNU_ZLIB and _BZLIB find zig-zlib's zlib.h/-lz and
# zig-bzip2's bzlib.h/-lbz2 (their checks are header and library probes,
# not pkg-config); the checks after configure fail the build without them.
mkdir -p _build && cd _build
CFLAGS="-O2 -DNDEBUG ${CFLAGS}" CXXFLAGS="-O2 -DNDEBUG ${CXXFLAGS}" F77=unavailable \
  zig-toolchain configure ../CoinUtils/configure \
  --without-blas --without-lapack --disable-dependency-tracking \
  CPPFLAGS="-I${z}/include" LDFLAGS="-L${z}/lib"
grep -E '#define (COIN_HAS_|COINUTILS_VERSION |COIN_C_|COIN_INT64_T|COIN_INTPTR_T|F77_)' src/config.h || true
for d in COIN_HAS_ZLIB COIN_HAS_BZLIB; do
  grep -E "^#define ${d} 1$" src/config.h >/dev/null \
    || { echo "zig-coinutils: configure did not find ${d#COIN_HAS_} (see config.log)" >&2; exit 1; }
done
for d in COIN_HAS_BLAS COIN_HAS_LAPACK COIN_HAS_GLPK COIN_HAS_READLINE F77_FUNC; do
  if grep -E "^#define ${d} " src/config.h; then
    echo "zig-coinutils: unexpected ${d} in config.h" >&2; exit 1
  fi
done
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (it names the neutral prefix), no
# shared library (--disable-shared builds none; removed in case); share/
# holds only the docs (share/coin/doc/CoinUtils: README, AUTHORS,
# LICENSE, coinutils_addlibs.txt with the build's absolute flags)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
[ ! -e "$z/bin" ] || { echo "zig-coinutils: unexpected bin/ in the sub-prefix" >&2; ls -R "$z/bin" >&2; exit 1; }
# no build path in the installed headers (CoinUtilsConfig.h is
# configure's config_coinutils.h)
if grep -rlE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}|rattler-build_" "$z/include/coin"; then
  echo "zig-coinutils: a build path in an installed header" >&2; exit 1
fi

# coinutils.pc (COINOR-D5): upstream's Libs is -lCoinUtils and the
# configure results in COINUTILSLIB_PCLIBS (-lbz2 -lz, and -lm where
# AC_COIN_CHECK_LIBM found it); -lz and -lbz2 become Requires on
# zig-zlib's zlib and zig-bzip2's bzip2 modules (closed .pc files of their
# own, as zig-mpfr does for gmp), -lm stays. Every other word is an error.
# Cflags: upstream's -I${includedir} with includedir=${prefix}/include/coin
# (for `#include <CoinPackedMatrix.hpp>`, as pcaL1 and clpAPI include
# Clp's headers) and -I${prefix}/include (for `#include
# <coin/CoinPackedMatrix.hpp>`, the spelling of Rsymphony and of
# COIN-OR's own installed examples); close-pc then adds -lc++ (C++
# runtime for C consumers: pcaL1 and clpAPI are C).
pc="$z/lib/pkgconfig/coinutils.pc"
echo "zig-coinutils: upstream coinutils.pc:"; cat "$pc"
libs=$(sed -n -E 's/^Libs: *//p' "$pc")
keep=""
for w in $libs; do
  case "$w" in
    -L\$\{libdir\}|-lCoinUtils) keep="${keep} $w" ;;
    -lz|-lbz2) ;;
    -lm) keep="${keep} $w" ;;
    *) echo "zig-coinutils: unexpected word '$w' in coinutils.pc Libs" >&2; exit 1 ;;
  esac
done
grep -E '^Requires: *$' "$pc" >/dev/null \
  || { echo "zig-coinutils: unexpected Requires in coinutils.pc:" >&2; cat "$pc" >&2; exit 1; }
sed -i -E -e "s|^Libs:.*$|Libs:${keep}|" -e 's|^Requires:.*$|Requires: zlib bzip2|' \
  -e 's|^Cflags: -I\$\{includedir\} *$|Cflags: -I${includedir} -I${prefix}/include|' "$pc"
grep -E '^Cflags: -I\$\{includedir\} -I\$\{prefix\}/include$' "$pc" >/dev/null \
  || { echo "zig-coinutils: unexpected Cflags in coinutils.pc:" >&2; cat "$pc" >&2; exit 1; }
zig-toolchain close-pc --libs "-lc++" "$pc"
echo "zig-coinutils: coinutils.pc:"; cat "$pc"
install -Dm644 LICENSE "$z/licenses/coinutils/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
