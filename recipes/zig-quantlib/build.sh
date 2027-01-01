#!/usr/bin/env bash
# QuantLib's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), against zig-boost's headers in the same sub-prefix (QUANTLIB-D8).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-quantlib: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-quantlib: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
[ -f "$z/include/boost/version.hpp" ] || { echo "zig-quantlib: no zig-boost headers in $z/include" >&2; exit 1; }

# Boost's headers (zig-boost, in the host prefix, outside SRC_DIR) put
# their own path into the archive through __FILE__ and lambda names
# (boost::throw_exception's source location, boost::math's error
# messages): 721 strings in libQuantLib.a. The activation maps only
# SRC_DIR (-ffile-prefix-map=$SRC_DIR=.); on linux and macOS rattler-build
# then marks the archive for binary prefix replacement at install, on
# Windows (backslash paths) pkgtest2 finds rattler-build_ (QUANTLIB-F7).
# The sub-prefix maps to the neutral, non-existent /zig-libs/<dir>, as the
# .pc files' and OpenSSL's neutral paths (QUANTLIB-D15). A recipe-level
# stopgap: the same mapping in zig-toolchain's activation (a zig_toolchain
# bump) would cover every recipe, and this line goes then (QUANTLIB-F17).
export CXXFLAGS="${CXXFLAGS} -ffile-prefix-map=$z=/zig-libs/$(basename "$z")"

# The library alone (QUANTLIB-D9): no examples, test suite (which also
# holds the benchmark), fuzzers or CTest. No OpenMP (QUANTLIB-D10): zig-libs
# never provides it (CONTRACT.md 6). Every other QL_* option at upstream's
# default, as Rtools45's MXE quantlib.mk (ABI-relevant ones in
# ql/config.hpp: boost::shared_ptr behind ext::shared_ptr, no intraday
# dates, no sessions, no thread-safe observers).
# Boost (QUANTLIB-D8): find_package(Boost) under cmake_minimum_required
# 3.15 is CMake's FindBoost module (CMP0167 OLD); zig-boost has no
# BoostConfig.cmake, so the module's header search gets the include dir
# directly and skips the config lookup.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DQL_BUILD_EXAMPLES=OFF \
  -DQL_BUILD_TEST_SUITE=OFF \
  -DQL_BUILD_FUZZ_TEST_SUITE=OFF \
  -DQL_INSTALL_EXAMPLES=OFF \
  -DQL_INSTALL_TEST_SUITE=OFF \
  -DQL_INSTALL_BENCHMARK=OFF \
  -DBUILD_TESTING=OFF \
  -DQL_ENABLE_OPENMP=OFF \
  -DBoost_NO_BOOST_CMAKE=ON \
  -DBoost_INCLUDE_DIR="$z/include"
cmake --build _build
cmake --install _build

# the configured ql/config.hpp: upstream's defaults only (QUANTLIB-D10)
echo "zig-quantlib: ql/config.hpp options:"; grep -E '^#define QL_' "$z/include/ql/config.hpp"

# lib<n>.a only: no shared library (BUILD_SHARED_LIBS=OFF builds none;
# removed in case). Upstream's bin/quantlib-config has the build prefix
# compiled in; the recipe writes its own below (linux and macOS).
# lib/cmake/QuantLib goes (QUANTLIB-D12): QuantLibTargets.cmake carries
# Boost's include directory as the absolute build-time path
# (target_include_directories(... ${Boost_INCLUDE_DIRS})), so it is not
# relocatable; RQuantLib reads quantlib-config or quantlib.pc.
echo "zig-quantlib: absolute paths in QuantLibTargets.cmake:"
grep -n "$z" "$z/lib/cmake/QuantLib/QuantLibTargets.cmake" || echo "(none)"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/lib/cmake"

# quantlib.pc: Cflags -I${includedir} (the empty @BOOST_INCLUDE@,
# @OPENMP_CXXFLAGS@, ... of quantlib.pc.in; zig-boost's headers are in
# the same include/), Libs -L${libdir} -lQuantLib. close-pc adds the C++
# runtime as -lc++ (as zig-nlopt's nlopt.pc, zig-gmp's gmpxx.pc): a C
# link of RQuantLib-style code then still gets libc++. No Windows system
# library: QuantLib calls none.
pc="$z/lib/pkgconfig/quantlib.pc"
echo "zig-quantlib: quantlib.pc as installed:"; cat "$pc"
zig-toolchain close-pc --libs "-lc++" "$pc"
echo "zig-quantlib: quantlib.pc closed:"; cat "$pc"
lic="$z/licenses/quantlib"
install -Dm644 LICENSE.TXT "$lic/LICENSE.TXT"

# The notices of the third-party code compiled into libQuantLib.a (slice13
# D437, the quantlib family audit). LICENSE.TXT names Jaeckel's book,
# Argonne's MINPACK and Joe and Kuo's direction numbers in one line each,
# without their notices; those exist only in the source files' headers.
# block FILE FIRST LAST TEXT1 TEXT2 prints lines FIRST-LAST of FILE under a
# "==> FILE lines <==" head (a host path as include/...) after checking
# that line FIRST holds TEXT1 and line LAST holds TEXT2; the build fails
# if the pinned source has moved them.
block() {
  sed -n "$2p" "$1" | grep -qF -- "$4" && sed -n "$3p" "$1" | grep -qF -- "$5" \
    || { echo "zig-quantlib: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '==> %s lines %s-%s <==\n' "${1#"$z/"}" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
# Peter Jaeckel's "Monte Carlo Methods in Finance" code: primenumbers.o,
# primitivepolynomials.o, haltonrsg.o, brownianbridge.o (the same notice
# in each; line 23 holds the a-umlaut in UTF-8, so the guard is its ASCII
# start)
block ql/math/primenumbers.cpp 23 27 '// Copyright (C) 2002 Peter J' '// granted, provided that this notice is preserved.' > jaeckel-NOTICE
# MINPACK's lmdif (University of Chicago as Operator of Argonne National
# Laboratory), C translation by Steve Moshier: lmdif.o. Its clause 2 asks
# for the conditions and disclaimers in binary distributions.
block ql/math/optimization/lmdif.cpp 4 61 'The original Fortran version is Copyright (C) 1999 University of Chicago.' 'or guarantee.' > minpack-LICENSE
# erf and erfc from Sun's fdlibm: errorfunction.o
block ql/math/errorfunction.cpp 17 24 '// ====' '// ====' > errorfunction-SunPro-NOTICE
sed -n 18p ql/math/errorfunction.cpp | grep -qF 'Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.' \
  && sed -n 23p ql/math/errorfunction.cpp | grep -qF '// is preserved.' \
  || { echo "zig-quantlib: ql/math/errorfunction.cpp lines 18 and 23 are not the SunPro notice" >&2; exit 1; }
# MT19937 (Matsumoto and Nishimura, BSD-3-Clause): mt19937uniformrng.o
block ql/math/randomnumbers/mt19937uniformrng.cpp 26 60 'A C-program for MT19937' 'SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > mt19937-LICENSE
sed -n 32p ql/math/randomnumbers/mt19937uniformrng.cpp | grep -qF 'Copyright (C) 1997 - 2002, Makoto Matsumoto and Takuji Nishimura,' \
  || { echo "zig-quantlib: ql/math/randomnumbers/mt19937uniformrng.cpp line 32 is not the MT19937 copyright" >&2; exit 1; }
# Joe and Kuo's Sobol direction numbers (the Kuo, JoeKuoD5, D6 and D7
# tables of sobolrsg.o; BSD-3-Clause). The tarball has no text of their
# licence: the recipe's joe-kuo-LICENSE is lines 18-47 of
# https://web.maths.unsw.edu.au/~fkuo/sobol/sobol.cc ("Licence pertaining
# to sobol.cc and the accompanying sets of direction numbers",
# "Last updated: 21 October 2008"; an unversioned URL, whole file sha256
# 5691246405d2ba06ce9240542b24fc9cf40f13f7595ff1dd4d713dc17b8a9952), this
# file's sha256 775bf3e477565f3c9dac249bf8a4f2fd73c11699241ce0b0077b3791497c9a08
install -Dm644 "${RECIPE_DIR}/joe-kuo-LICENSE" "$lic/joe-kuo-LICENSE"
# Boost.MultiIndex's red-black tree, after SGI STL's stl_tree.h (SGI
# 1996-1997, HP 1994; the HPND-style STL notice): ecb.cpp includes
# boost/bimap, and ordered_index_node_impl's rebalance is compiled into
# ecb.o. From the host zig-boost header, the pinned Boost's file.
block "$z/include/boost/multi_index/detail/ord_index_node.hpp" 11 32 ' * Copyright (c) 1996,1997' 'without express or implied warranty.' > boost-multi_index-SGI-HP-NOTICE
# Boost's own templates (BSL-1.0), instantiated throughout the archive:
# the host zig-boost's LICENSE_1_0.txt
head -1 "$z/licenses/boost/LICENSE_1_0.txt" | grep -qF 'Boost Software License - Version 1.0 - August 17th, 2003' \
  || { echo "zig-quantlib: $z/licenses/boost/LICENSE_1_0.txt is not the Boost Software License" >&2; exit 1; }
for f in jaeckel-NOTICE minpack-LICENSE errorfunction-SunPro-NOTICE mt19937-LICENSE boost-multi_index-SGI-HP-NOTICE; do
  install -Dm644 "$f" "$lic/$f"
done
install -Dm644 "$z/licenses/boost/LICENSE_1_0.txt" "$lic/boost-LICENSE_1_0.txt"

# bin/quantlib-config (QUANTLIB-D11, as zig-gsl's gsl-config, slice10
# D285): CRAN's RQuantLib configures on linux and macOS only through it
# (`--cflags`, `--libs`, `--version`). Upstream's query options, answered
# from the closed quantlib.pc with every path relative to the script's own
# directory (zig-libs/<dir>/bin), so no prefix is compiled in; upstream's
# --prefix=DIR and --exec-prefix=DIR overrides are not offered. Windows:
# none (RQuantLib's Makevars.win asks pkg-config).
case "${target_platform}" in
  win-*) ;;
  *)
    # pkgconf spells out the relocated .pc's ${pcfiledir}/../..; both
    # spellings of the sub-prefix become ${prefix}
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags quantlib | rel)
    libs=$(pkg-config --libs quantlib | rel)
    case "$cflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-quantlib: a build path in quantlib-config's flags: $cflags $libs" >&2; exit 1 ;;
    esac
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# quantlib-config for zig-quantlib (QUANTLIB-D11): the flags of the'
      echo '# static libQuantLib.a, relative to this script (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "${PKG_VERSION}"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      cat <<'SCRIPT'
usage() {
  echo "Usage: quantlib-config [--prefix] [--exec-prefix] [--version] [--libs] [--cflags]"
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
for a in "$@"; do
  case "$a" in
    --prefix|--exec-prefix) echo "$prefix" ;;
    --version) echo "$version" ;;
    --cflags) echo "$cflags" ;;
    --libs) echo "$libs" ;;
    --help) usage ;;
    *) usage >&2; exit 1 ;;
  esac
done
SCRIPT
    } > "$z/bin/quantlib-config"
    chmod 755 "$z/bin/quantlib-config"
    echo "zig-quantlib: bin/quantlib-config:"; cat "$z/bin/quantlib-config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
