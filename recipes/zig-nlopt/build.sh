#!/usr/bin/env bash
# NLopt's own CMake build (D1), static only (D3), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-nlopt: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-nlopt: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# NLOPT_CXX=ON: the C++ algorithms (StoGO, AGS), as Rtools45 builds it
# (r-windows/rtools-packages mingw-w64-nlopt); no language bindings, no
# tests.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DNLOPT_CXX=ON \
  -DNLOPT_PYTHON=OFF \
  -DNLOPT_OCTAVE=OFF \
  -DNLOPT_MATLAB=OFF \
  -DNLOPT_GUILE=OFF \
  -DNLOPT_JAVA=OFF \
  -DNLOPT_SWIG=OFF \
  -DNLOPT_TESTS=OFF
cmake --build _build
cmake --install _build
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib

# NLoptConfig.cmake sets NLOPT_INCLUDE_DIRS and NLOPT_LIBRARY_DIRS to the
# absolute install prefix (the host env path, which conda rewrites at
# install, DESIGN R1); the imported target (NLoptLibraryDepends.cmake) is
# already relative. Same as that file: the prefix is three directories up
# from lib/cmake/nlopt. Nothing under lib/cmake may name the prefix after.
cm="${ZIG_LIBS_PREFIX}/lib/cmake/nlopt"
sed -i "s|${ZIG_LIBS_PREFIX}|\${CMAKE_CURRENT_LIST_DIR}/../../..|g" "${cm}/NLoptConfig.cmake"
if grep -rn -F "${PREFIX}" "${cm}"; then echo "zig-nlopt: absolute prefix left in ${cm}" >&2; exit 1; fi

# nlopt.pc: Libs -lnlopt, Libs.private -lm, but libnlopt.a holds C++
# (StoGO, AGS: 70 std::__1 references, slice2 S2-F19), so a C consumer
# links libc++ too: -lc++ (DESIGN 5.5).
zig-toolchain close-pc --libs "-lc++" "${ZIG_LIBS_PREFIX}/lib/pkgconfig/nlopt.pc"
# nlopt installs man pages for its API (share/man); no zig-* package ships
# them (slice12 S12-F4)
rm -rf "${ZIG_LIBS_PREFIX}/share/man"
rmdir "${ZIG_LIBS_PREFIX}/share" 2>/dev/null || true
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/nlopt/COPYING"
install -Dm644 COPYRIGHT "${ZIG_LIBS_PREFIX}/licenses/nlopt/COPYRIGHT"
# the notices of the algorithms NLopt bundles (slice13 D437), each in its
# src/algs/<dir>: the Luksan subroutines PLIS, PLIP, PNET (LGPL-2.1-or-later;
# their terms ask to keep the Copyright, License and Availability note:
# luksan-COPYRIGHT; its PBUN, PNEW, PVAR and PSEN, "Not for
# redistribution", are not compiled), SLSQP (BSD-3-Clause), DIRECT, BOBYQA,
# COBYLA, NEWUOA, StoGO, ESCH and AGS (MIT); and the Mersenne Twister in
# src/util/mt19937ar.c (BSD-3-Clause, its header comment only). The
# LGPL-2.1 text is not in the nlopt tarball: the recipe's COPYING.LGPL-2.1
# goes with it, the file glpk-5.0/src/amd/COPYING (verbatim; sha256
# 9397d01be0ec93d29384447ba18e532ab7b01af8c8b582ece9f10ad45b9568db) of
# https://ftp.gnu.org/gnu/glpk/glpk-5.0.tar.gz (sha256
# 4a1013eebb50f728fc601bdd833b0b2870333c3b3e5a816eeba921d95bec6f15,
# zig-glpk's source).
lic="${ZIG_LIBS_PREFIX}/licenses/nlopt"
for f in luksan/COPYRIGHT slsqp/COPYRIGHT direct/COPYING bobyqa/COPYRIGHT \
  cobyla/COPYRIGHT newuoa/COPYRIGHT stogo/COPYRIGHT esch/COPYRIGHT ags/COPYRIGHT; do
  install -Dm644 "src/algs/${f}" "${lic}/${f%%/*}-${f#*/}"
done
# lines 8-42 of src/util/mt19937ar.c, after checking lines 8 and 42 (a
# moved header stops the build)
mt=src/util/mt19937ar.c
[ "$(sed -n 8p "$mt")" = '   Copyright (C) 1997 - 2002, Makoto Matsumoto and Takuji Nishimura,' ] \
  && [ "$(sed -n 42p "$mt")" = '   OF THE POSSIBILITY OF SUCH DAMAGE.' ] \
  || { echo "zig-nlopt: $mt lines 8-42 are not the Mersenne Twister notice" >&2; exit 1; }
mkdir -p _lic
{ printf '%s, lines 8-42:\n' "$mt"; sed -n '8,42p' "$mt"; } > _lic/mt19937ar-LICENSE
install -Dm644 _lic/mt19937ar-LICENSE "${lic}/mt19937ar-LICENSE"
[ "$(sed -n 1p "${RECIPE_DIR}/COPYING.LGPL-2.1")" = '                  GNU LESSER GENERAL PUBLIC LICENSE' ] \
  || { echo "zig-nlopt: ${RECIPE_DIR}/COPYING.LGPL-2.1 is not the LGPL text" >&2; exit 1; }
install -Dm644 "${RECIPE_DIR}/COPYING.LGPL-2.1" "${lic}/COPYING.LGPL-2.1"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
