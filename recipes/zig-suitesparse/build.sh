#!/usr/bin/env bash
# SuiteSparse's own root CMake build (D1, SUITESPARSE-D1), static only (D3),
# into the sub-prefix (D2), on zig-lapack from the host env (SUITESPARSE-D4).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-suitesparse: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-suitesparse: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
[ -f "$z/lib/liblapack.a" ] && [ -f "$z/lib/libblas.a" ] || { echo "zig-suitesparse: zig-lapack's liblapack.a and libblas.a are not in $z/lib" >&2; exit 1; }

# The projects (SUITESPARSE-D2): the libraries R packages link (sparselu:
# UMFPACK, AMD, SuiteSparse_config; rbff and Eigen's CholmodSupport:
# CHOLMOD, COLAMD, AMD, SuiteSparse_config) and CHOLMOD's orderings CAMD and CCOLAMD; each
# library's other options at upstream's defaults (CHOLMOD with every module
# and its bundled METIS, UMFPACK with CHOLMOD's orderings).
# No OpenMP (SUITESPARSE-D3: zig ships no OpenMP runtime), no CUDA, no
# Fortran compiler (BLAS and LAPACK are called through the default
# name##_ mangling, which zig-lapack's OpenBLAS names use on every OS), no
# Python interface, no demos. SUITESPARSE_USE_STRICT: a setting left ON
# that cannot be met stops the build instead of being dropped silently.
# BLAS and LAPACK (SUITESPARSE-D4): zig-lapack's archives by path
# (libblas.a and liblapack.a are the same archive under Rtools' two names),
# 32-bit integers (OpenBLAS without INTERFACE64), BLA_VENDOR OpenBLAS so
# SuiteSparse's BLAS checks know the library (it only names it in
# SuiteSparse_BLAS_library(); ParU, not built, would set its threads).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_STATIC_LIBS=ON \
  "-DSUITESPARSE_ENABLE_PROJECTS=suitesparse_config;amd;camd;colamd;ccolamd;cholmod;umfpack" \
  -DSUITESPARSE_USE_STRICT=ON \
  -DSUITESPARSE_USE_OPENMP=OFF \
  -DSUITESPARSE_USE_CUDA=OFF \
  -DSUITESPARSE_USE_FORTRAN=OFF \
  -DSUITESPARSE_USE_PYTHON=OFF \
  -DSUITESPARSE_DEMOS=OFF \
  -DSUITESPARSE_USE_64BIT_BLAS=OFF \
  -DBLA_VENDOR=OpenBLAS \
  "-DBLAS_LIBRARIES=$z/lib/libblas.a" \
  "-DLAPACK_LIBRARIES=$z/lib/liblapack.a"
cmake --build _build
cmake --install _build
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin"

# No lib/cmake (SUITESPARSE-D6): the static targets name zig-lapack's
# archives by the absolute host-env path (INTERFACE_LINK_LIBRARIES of
# CHOLMODTargets_static.cmake and UMFPACKTargets_static.cmake), and R
# packages find SuiteSparse through pkg-config or plain -l names. The
# directory holds only SuiteSparse's (one per library and the shared
# lib/cmake/SuiteSparse/ modules); zig-lapack installs none.
rm -rf "$z/lib/cmake"

# Headers (SUITESPARSE-D5): upstream installs them in include/suitesparse/
# and its .pc files point there; Eigen's CholmodSupport and UmfPackSupport,
# rbff's configure test and Rtools45's layout use the plain names
# (`#include <cholmod.h>`), which rzig finds in include/ (-idirafter on
# Windows, -I on unix; CONTRACT.md 6). A one-line header of the same name
# in include/ forwards to each; the quoted includes inside the real
# headers then resolve in include/suitesparse/. The installed text names
# no decision id, so a renumbering leaves the payload as it is.
hdrs="SuiteSparse_config.h amd.h camd.h colamd.h ccolamd.h cholmod.h umfpack.h"
for h in $hdrs; do
  [ -f "$z/include/suitesparse/$h" ] || { echo "zig-suitesparse: $z/include/suitesparse/$h not installed" >&2; exit 1; }
  printf '/* zig-suitesparse: the plain name of <suitesparse/%s> */\n#include "suitesparse/%s"\n' "$h" "$h" > "$z/include/$h"
done
n=$(ls "$z/include/suitesparse" | wc -l)
[ "$n" = 7 ] || { echo "zig-suitesparse: include/suitesparse has $n headers, expected 7 ($hdrs):" >&2; ls "$z/include/suitesparse" >&2; exit 1; }

# .pc files: upstream's, one per library. CHOLMOD.pc and UMFPACK.pc list
# the BLAS and LAPACK archives in Libs.private, as -lblas -llapack or, on
# linux, by absolute path: upstream's conversion takes a word matching
# "-[lL].*" anywhere as a flag, and the sub-prefix x86_64-linux-gnu holds
# "-linux" (SUITESPARSE-F1). Either form becomes `Requires: lapack`
# (SUITESPARSE-D4): zig-lapack's lapack.pc gives its archive (BLAS, CBLAS
# and LAPACK) and the system libraries OpenBLAS needs (-ladvapi32 on
# win-arm64), so the closure is complete and the archive is named once.
pc="$z/lib/pkgconfig"
for p in CHOLMOD UMFPACK; do
  grep -Eq '^Libs.private:.*( -lblas\b|/libblas\.a\b)' "$pc/$p.pc" || { echo "zig-suitesparse: $p.pc names no BLAS in Libs.private:" >&2; cat "$pc/$p.pc" >&2; exit 1; }
  grep -q '^Requires.private:' "$pc/$p.pc" || { echo "zig-suitesparse: $p.pc has no Requires.private" >&2; exit 1; }
  sed -i -E -e '/^Libs.private:/{s# -l(lapack|blas)\b##g;s# [^ ]*/lib(lapack|blas)\.a\b##g}' -e 's/^(Requires.private:.*[^ ]) *$/\1 lapack/' "$pc/$p.pc"
done
# (the list by name: the host env's lib/pkgconfig also holds zig-lapack's
# lapack.pc and blas.pc)
pcs=
for p in SuiteSparse_config AMD CAMD COLAMD CCOLAMD CHOLMOD UMFPACK; do
  [ -f "$pc/$p.pc" ] || { echo "zig-suitesparse: $p.pc not installed" >&2; exit 1; }
  pcs="$pcs $pc/$p.pc"
done
if grep -nE -e '-l(blas|lapack)\b' -e 'lib(blas|lapack)\.a' $pcs; then echo "zig-suitesparse: a .pc still names BLAS or LAPACK" >&2; exit 1; fi
zig-toolchain close-pc $pcs
cat $pcs

# licences (DESIGN 5.8): upstream's list of every package's licence, each
# built library's own notice and the METIS copy inside CHOLMOD (METIS and
# GKlib Apache-2.0, with GKlib's glibc qsort and MT19937-64 pieces below)
lic="$z/licenses/suitesparse"
install -Dm644 LICENSE.txt "$lic/LICENSE.txt"
for d in AMD CAMD COLAMD CCOLAMD CHOLMOD UMFPACK; do
  install -Dm644 "$d/Doc/License.txt" "$lic/$d-License.txt"
done
install -Dm644 CHOLMOD/SuiteSparse_metis/LICENSE.txt "$lic/METIS-LICENSE.txt"
# The licence texts the notices above only name (slice13 D437), each from
# the pinned source; the build fails if a file is not the expected text.
# LGPL-2.1: CHOLMOD's Check, Cholesky, Utility and Partition modules (in
# libcholmod.a) and GKlib's qsort; CHOLMOD/Check/lesser.txt, identical to
# the other three modules' lesser.txt.
f=CHOLMOD/Check/lesser.txt
sed -n 1p "$f" | grep -qF 'GNU LESSER GENERAL PUBLIC LICENSE' \
  && sed -n 2p "$f" | grep -qF 'Version 2.1, February 1999' \
  && sed -n 502p "$f" | grep -qF "That's all there is to it!" \
  || { echo "zig-suitesparse: $f is not the LGPL-2.1 text" >&2; exit 1; }
install -Dm644 "$f" "$lic/CHOLMOD-lesser.txt"
# GPL-2.0: UMFPACK (libumfpack.a) and CHOLMOD's MatrixOps, Modify and
# Supernodal modules (libcholmod.a); UMFPACK/Doc/gpl.txt, identical to
# those modules' gpl.txt.
f=UMFPACK/Doc/gpl.txt
sed -n 1p "$f" | grep -qF 'GNU GENERAL PUBLIC LICENSE' \
  && sed -n 2p "$f" | grep -qF 'Version 2, June 1991' \
  && sed -n 340p "$f" | grep -qF 'Public License instead of this License.' \
  || { echo "zig-suitesparse: $f is not the GPL-2.0 text" >&2; exit 1; }
install -Dm644 "$f" "$lic/UMFPACK-gpl.txt"
# Apache-2.0: METIS and GKlib (cholmod_metis_wrapper.c.o in libcholmod.a
# includes their .c files) and the CHOLMOD/Include headers (cholmod.h is
# installed). The pinned source has the verbatim text only in GraphBLAS'
# bundled cpu_features LICENSE, lines 2-202 (the rest is cpu_features' own
# ndk_compat notice); also written to the work directory for
# about.license_file.
f=GraphBLAS/cpu_features/LICENSE
sed -n 2p "$f" | grep -qF 'Apache License' \
  && sed -n 202p "$f" | grep -qF 'limitations under the License.' \
  || { echo "zig-suitesparse: $f lines 2-202 are not the Apache-2.0 text" >&2; exit 1; }
sed -n '2,202p' "$f" > Apache-2.0.txt
install -Dm644 Apache-2.0.txt "$lic/Apache-2.0.txt"
# CHOLMOD/Include is Apache-2.0 while the modules are LGPL or GPL; only
# cholmod.h's header says so: lines 5-39 (line 5's years move with each
# release, so the guard stops before them).
f=CHOLMOD/Include/cholmod.h
sed -n 5p "$f" | grep -qF 'CHOLMOD/Include/cholmod.h.  Copyright' \
  && sed -n 39p "$f" | grep -qF 'CHOLMOD/Include/cholmod_types.h      SPDX-License-Identifier: Apache-2.0' \
  || { echo "zig-suitesparse: $f lines 5-39 are not the expected licence notice" >&2; exit 1; }
sed -n '5,39p' "$f" > CHOLMOD-Include-NOTICE
install -Dm644 CHOLMOD-Include-NOTICE "$lic/CHOLMOD-Include-NOTICE"
# GKlib's MT19937-64 (BSD-3-Clause, Matsumoto and Nishimura;
# cholmod_metis_wrapper.h defines USE_GKRAND, so GKlib/random.c compiles
# it into cholmod_metis_wrapper.c.o). The GKlib copy keeps the copyright
# and the disclaimer only, in random.c lines 32-54.
f=CHOLMOD/SuiteSparse_metis/GKlib/random.c
sed -n 32p "$f" | grep -qF 'A C-program for MT19937-64 (2004/9/29 version).' \
  && sed -n 54p "$f" | grep -qF 'SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' \
  || { echo "zig-suitesparse: $f lines 32-54 are not the MT19937-64 notice" >&2; exit 1; }
sed -n '32,54p' "$f" > GKlib-mt19937-64-LICENSE
install -Dm644 GKlib-mt19937-64-LICENSE "$lic/GKlib-mt19937-64-LICENSE"
# GKlib's in-line qsort (gk_mksort.h, adopted from glibc's stdlib/qsort.c;
# LGPL-2.1-or-later, the text is CHOLMOD-lesser.txt above), expanded in
# GKlib/sort.c and libmetis, both in cholmod_metis_wrapper.c.o: lines 14-35.
f=CHOLMOD/SuiteSparse_metis/GKlib/gk_mksort.h
sed -n 18p "$f" | grep -qF 'Copyright (C) 1991, 1992, 1996, 1997, 1999 Free Software Foundation, Inc.' \
  && sed -n 35p "$f" | grep -qF '02111-1307 USA.' \
  || { echo "zig-suitesparse: $f lines 14-35 are not the glibc qsort notice" >&2; exit 1; }
sed -n '14,35p' "$f" > GKlib-qsort-LICENSE
install -Dm644 GKlib-qsort-LICENSE "$lic/GKlib-qsort-LICENSE"
# SuiteSparse_config (libsuitesparseconfig.a; BSD-3-Clause): the tarball
# has no BSD-3-Clause text and upstream's LICENSE.txt no SuiteSparse_config
# entry. The recipe's BSD-3-Clause.txt is the SPDX License List v3.29.0
# text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/BSD-3-Clause.txt,
# sha256 5a93d5831e1297ab10fe643e1a631e83be392896da14ee2951285a79012df69d);
# its placeholder copyright line gives way to SuiteSparse_config/README.txt
# lines 1-3 (the copyright and the SPDX identifier).
f=SuiteSparse_config/README.txt
sed -n 1p "$f" | grep -qF 'SuiteSparse_config, Copyright (c) 2012-' \
  && sed -n 3p "$f" | grep -qF 'SPDX-License-Identifier: BSD-3-clause' \
  || { echo "zig-suitesparse: $f lines 1-3 are not the SuiteSparse_config copyright" >&2; exit 1; }
sed -n 1p "${RECIPE_DIR}/BSD-3-Clause.txt" | grep -qF 'Copyright (c) <year> <owner>.' \
  || { echo "zig-suitesparse: BSD-3-Clause.txt line 1 is not the placeholder line" >&2; exit 1; }
{ sed -n '1,3p' "$f"; sed -e '1d' "${RECIPE_DIR}/BSD-3-Clause.txt"; } > SuiteSparse_config-LICENSE
install -Dm644 SuiteSparse_config-LICENSE "$lic/SuiteSparse_config-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
