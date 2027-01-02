#!/usr/bin/env bash
# JAGS's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-lapack from the host env. Only the library parts of the tree are
# built (src/include, src/lib, src/jrmath, src/modules and etc/jags.pc)
# and the jags terminal program on them with JAGS's bundled libltdl
# (JAGS-D4); not the manuals or the tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-jags: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-jags: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
major=${PKG_VERSION%%.*}
mods="basemod bugs diag dic glm lecuyer mix msm"

# configure (JAGS-D3): no Fortran compiler. Patches 0001 and 0002 remove
# the Fortran sources; configure still runs AC_PROG_F77/AC_PROG_FC (F77 and
# FC are "no", zig-toolchain configure) and AX_BLAS's AC_F77_FUNC, whose
# name-mangling probe needs a Fortran compiler. The cache answers give
# what zig-lapack's Fortran interface is: lower case with one underscore
# (dgemm_), and no Fortran runtime libraries (OpenBLAS's C translation).
# --with-blas/--with-lapack: zig-lapack's liblapack.a holds both (slice11
# D328); configure checks sgemm_ and cheev_ in it.
# --disable-openmp: zig-libs never provides OpenMP (CONTRACT 6); JAGS 5's
# OpenMP is optional (NEWS 5.0.0), and GCD stays off (its default).
# lt_cv_sys_dlsearch_path: the terminal's libltdl (JAGS's bundled copy)
# compiles in a system search path; on linux libtool's probe reads the
# BUILD machine's /etc/ld.so.conf, so it gets libtool's generic linux
# value, as zig-libltdl and zig-unixodbc do (slice12 S12-F28).
case "${target_platform}" in
  linux-*) dls=(lt_cv_sys_dlsearch_path="/lib /usr/lib") ;;
  *) dls=() ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" CXXFLAGS="-O2 ${CXXFLAGS}" LDFLAGS="-L${z}/lib" \
  zig-toolchain configure ../configure \
  --disable-openmp \
  --with-blas=-llapack --with-lapack=-llapack \
  ac_cv_f77_mangling="lower case, underscore, no extra underscore" \
  ac_cv_f77_libs= ac_cv_fc_libs= ${dls[@]+"${dls[@]}"}
grep -q '^#define HAVE_OPENMP' config.h && { echo "zig-jags: OpenMP is on" >&2; exit 1; }
grep -E '^(BLAS|LAPACK)_LIBS = -llapack *$' src/lib/Makefile

# the library parts, in dependency order (src/Makefile's SUBDIRS less the
# terminal program)
for d in src/include src/lib src/jrmath src/modules; do
  make -C "$d" -j"${CPU_COUNT:-2}"
done
for d in src/include src/lib src/jrmath src/modules etc; do
  make -C "$d" install DESTDIR="${ZIG_LIBS_DESTDIR}"
done
cd ..

# libjags.a (JAGS-D1): libjags's objects, the eight modules (installed as
# the static module archives lib/JAGS/modules-5/<module>.a) and libjrmath's
# objects, as one archive (members keep their names). Console.cc's table
# (patch 0003) names each module, so a program that uses the Console links
# all of them, and jrmath is there for the modules that need it: rjags'
# Windows link names -ljags-5 alone. libjrmath.a stays as well, for the
# `-ljrmath` (`-ljrmath-0` on Windows) that rjags appends for packages that
# build their own module (pkg.compile.flags); those symbols are already
# defined by libjags.a's members when it comes first, so no member is
# taken from both.
md="$z/lib/JAGS/modules-${major}"
{
  echo "CREATE $SRC_DIR/libjags-static.a"
  echo "ADDLIB $z/lib/libjags.a"
  for m in $mods; do echo "ADDLIB $md/$m.a"; done
  echo "ADDLIB $z/lib/libjrmath.a"
  echo "SAVE"
  echo "END"
} | "${AR}" -M
install -m644 "$SRC_DIR/libjags-static.a" "$z/lib/libjags.a"
"${RANLIB:-true}" "$z/lib/libjags.a"
llvm-nm "$z/lib/libjags.a" > "$SRC_DIR/libjags.nm" 2>/dev/null
for m in base bugs diag dic glm lecuyer mix msm; do
  grep -Eq " T _?jags_static_module_${m}$" "$SRC_DIR/libjags.nm" \
    || { echo "zig-jags: libjags.a lacks module ${m}" >&2; exit 1; }
done
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib "$md"/*.a "$md"/*.la
# no build path in the archives (pkgtest2's markers, slice1 D22): pkgtest2
# checks lib/*.a, where the Windows archives are not (they move to
# JAGS/<r_arch>/bin below, JAGS-D6), so the check is here for every subdir
# (tests/jags-program.zig checks the installed Windows archives too)
for f in "$z/lib/libjags.a" "$z/lib/libjrmath.a"; do
  ! grep -a -o -E 'rattler-build_[A-Za-z0-9_-]*|/bld/|zig-[a-z]*-cache' "$f" | sort -u | grep . \
    || { echo "zig-jags: a build path in $f" >&2; exit 1; }
done
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] && [ ! -e "$z/libexec" ] \
  || { echo "zig-jags: unexpected bin/, share/ or libexec/ in the sub-prefix" >&2; exit 1; }

# The jags terminal program (JAGS-D4): runjags' run.jags() stops unless it
# finds a jags program, even for method "rjags" (JAGS-F6). Linked with the
# merged libjags.a, whose modules are registered at start-up (patch 0004
# loads them without a shared object), zig-lapack (on Windows through the
# -defaultlib directive too, JAGS-D5) and JAGS's bundled libltdl (for any
# other module), instead of src/terminal's libjags.la and libtool -dlopen
# module list; stripped (-s). Not upstream's bin/jags shell script, which
# only sets LD_LIBRARY_PATH and LTDL_LIBRARY_PATH to the compiled-in install
# directories and runs it: the program is installed as bin/jags itself.
make -C _build/libltdl -j"${CPU_COUNT:-2}"
make -C _build/src/terminal -j"${CPU_COUNT:-2}" \
  jags_terminal_LDADD="\$(LIBLTDL) $SRC_DIR/libjags-static.a \$(LAPACK_LIBS)" \
  jags_terminal_DEPENDENCIES= AM_LDFLAGS="-Xcompiler -s"
term=_build/src/terminal/jags-terminal
[ -f "$term" ] || term="$term.exe"
! grep -q -e "$SRC_DIR" -e "${PREFIX}" "$term" \
  || { echo "zig-jags: a build path in $term" >&2; exit 1; }
! grep -a -o -E 'rattler-build_[A-Za-z0-9_-]*|/bld/|zig-[a-z]*-cache' "$term" | sort -u | grep . \
  || { echo "zig-jags: a build path in $term" >&2; exit 1; }

# The module stubs (JAGS-D2): rjags' load.module("<name>") stops unless
# <moddir>/<name>.so (<name>.dll on Windows) exists, then dyn.loads it and
# asks the Console for the module, which libjags.a registered already. So
# each module is a shared object with no code (module-stub.c). No run path,
# no soname; a macOS install name of @rpath/<file>, no build path.
stub() {
  local out=$1 name; name=$(basename "$out")
  local extra=()
  case "${target_platform}" in
    osx-*) extra=(-Wl,-install_name,@rpath/"${name}") ;;
  esac
  mkdir -p "$SRC_DIR/_stub" && rm -f "$SRC_DIR"/_stub/*
  (cd "$SRC_DIR/_stub" && "${CC}" -shared -O2 -g0 -s ${extra[@]+"${extra[@]}"} \
    -o "${name}" "${RECIPE_DIR}/module-stub.c")
  install -Dm755 "$SRC_DIR/_stub/${name}" "$out"
}

pc="$z/lib/pkgconfig/jags.pc"
case "${target_platform}" in
  win-*)
    # Windows (JAGS-D6): the JAGS installer's layout under <sub>/JAGS, the
    # directory rjags' configure.win takes as JAGS_ROOT and its .onLoad as
    # JAGS_HOME: include/ (the headers, flat), <r_arch>/bin/libjags-5.a
    # and libjrmath-0.a (its Makevars.win links -L<root>/${R_ARCH}/bin
    # -ljags-5, and appends -ljrmath-0 for module packages),
    # <r_arch>/bin/libjags-5.dll (a stub: .onLoad checks that the file
    # exists) and <r_arch>/modules/<module>.dll (stubs). <r_arch> is R's
    # .Platform$r_arch: x64 on x86_64 Windows, empty on aarch64 (r-zig's
    # build, as CRAN's R).
    case "${target_platform}" in
      win-64) rarch=x64/ ;;
      *) rarch= ;;
    esac
    root="$z/JAGS"; ad="$root/${rarch}"
    mkdir -p "$root/include" "$ad/bin" "$ad/modules"
    cp -R "$z/include/JAGS/." "$root/include/"
    rm -rf "$z/include"
    mv "$z/lib/libjags.a" "$ad/bin/libjags-${major}.a"
    mv "$z/lib/libjrmath.a" "$ad/bin/libjrmath-0.a"
    rmdir "$md" "$z/lib/JAGS"
    stub "$ad/bin/libjags-${major}.dll"
    for m in $mods; do stub "$ad/modules/$m.dll"; done
    # the installer's program names: jags-terminal.exe and jags.bat, which
    # `where jags` finds once rjags' .onLoad has put <r_arch>/bin on PATH
    # (runjags' findjags(), which then runs jags-terminal.exe)
    install -m755 "$term" "$ad/bin/jags-terminal.exe"
    printf '@echo off\r\nrem zig-jags (JAGS-D4): jags-terminal.exe next to this file\r\n"%%~dp0jags-terminal.exe" %%*\r\n' > "$ad/bin/jags.bat"
    # jags.pc names the same files: the neutral prefix is replaced by
    # close-pc below
    np=$(sed -n 's/^prefix=//p' "$pc")
    sed -i \
      -e "s|^libdir=.*|libdir=${np}/JAGS/${rarch}bin|" \
      -e "s|^jagsincludedir=.*|jagsincludedir=${np}/JAGS/include|" \
      -e "s|^moduledir=.*|moduledir=${np}/JAGS/${rarch}modules|" \
      -e "s|^Libs: -L\${libdir} -ljags\$|Libs: -L\${libdir} -ljags-${major}|" \
      "$pc"
    grep -q "^Libs: -L\${libdir} -ljags-${major}\$" "$pc" \
      || { echo "zig-jags: unexpected Libs in jags.pc:" >&2; cat "$pc" >&2; exit 1; }
    ;;
  *)
    # linux and macOS: JAGS's own install layout (rjags' configure reads
    # jags.pc and takes <libdir>/JAGS/modules-5 as its module directory)
    for m in $mods; do stub "$md/$m.so"; done
    # runjags' findjags() tries <JAGS_ROOT>/bin/jags first (JAGS_ROOT is
    # jags.pc's prefix, the sub-prefix), then jags on PATH
    install -Dm755 "$term" "$z/bin/jags"
    ;;
esac

# jags.pc: upstream's (Libs -L${libdir} -ljags, Cflags -I${jagsincludedir},
# the moduledir variable), plus zig-lapack's lapack module through
# Requires and zig's C++ runtime, so a C consumer links too; closed and
# relocatable (DESIGN 5.5).
grep -q '^Requires' "$pc" && { echo "zig-jags: jags.pc already has Requires" >&2; exit 1; }
sed -i -e '/^Libs:/a Requires: lapack' -e '/^Libs:/a Libs.private: -lc++' "$pc"
zig-toolchain close-pc "$pc"

install -Dm644 COPYING "$z/licenses/jags/COPYING"
for m in Check Cholesky Core MatrixOps Modify Supernodal; do
  install -Dm644 "src/lib/SSparse/CHOLMOD/$m/License.txt" "$z/licenses/jags/CHOLMOD-$m-License.txt"
done
install -Dm644 src/lib/SSparse/CHOLMOD/Core/lesser.txt "$z/licenses/jags/CHOLMOD-lesser.txt"
install -Dm644 src/lib/SSparse/CHOLMOD/Supernodal/gpl.txt "$z/licenses/jags/CHOLMOD-gpl.txt"
install -Dm644 src/lib/SSparse/COLAMD/Include/colamd.h "$z/licenses/jags/COLAMD-colamd.h"
# The notices of the other third-party code compiled into libjags.a,
# libjrmath.a and the jags program (slice13 D437), each from the pinned
# source with its first and last lines checked (a moved header stops the
# build), or vendored in the recipe dir where the source lacks it.
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-jags: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
# AUTHORS: the copyright holders of the parts JAGS took from elsewhere
# (JRmath from R's nmath, R's RNGs, the Mersenne Twister, RngStream,
# CHOLMOD, LGMix from GMRFLib, the elliptical slice sampler)
[ "$(sed -n 1p AUTHORS)" = 'This code is copyright (C) 2002-26 Martyn Plummer, with the following' ] \
  && [ "$(sed -n 34p AUTHORS)" = 'in the bugs module was contributed by Marcel Jonker' ] \
  && [ "$(wc -l < AUTHORS)" = 34 ] \
  || { echo "zig-jags: AUTHORS is not the expected 34-line file" >&2; exit 1; }
install -Dm644 AUTHORS "$z/licenses/jags/AUTHORS"
# SuiteSparse AMD 2.4.4, CAMD 2.4.4 and CCOLAMD 2.9.4 (amd_la-*.o,
# camd_la-*.o, ccolamd_la-ccolamd.o in libjags.a): their sources say "See
# ../README.txt for License." (CCOLAMD: "See License.txt", which no
# release has; its notice is in README.txt), and those README.txt files
# are not in the JAGS tarball (SSparse/*/Makefile.am misspell EXTRA_DIST
# as DIST_EXTRA). JAGS's copy is SuiteSparse 4.5.1's; the recipe's
# AMD-README.txt, CAMD-README.txt and CCOLAMD-README.txt are those files
# of SuiteSparse 4.5.1
# (https://people.engr.tamu.edu/davis/SuiteSparse/SuiteSparse-4.5.1.tar.gz,
# sha256 ac4524b9f69c4f8c2652d720b146c92a414c1943f86d46df49b4ff8377ae8752),
# byte-identical to the tag v4.5.0 files
# https://raw.githubusercontent.com/DrTimothyAldenDavis/SuiteSparse/v4.5.0/AMD/README.txt
# (sha256 fcbbc89a3b4101b4cae27dbf2e7b3792fa62e036714cba42c536c5c711210d96),
# .../v4.5.0/CAMD/README.txt
# (sha256 cffdfa040479391307456051ea1afc69815f3a3aab796dfef3e75a8ad60ac9c0)
# and .../v4.5.0/CCOLAMD/README.txt
# (sha256 97c40a3d36026fd542a82f28ffa2344b661cce43c6e494fcaf3fb5894a6b700f).
# The LGPL 2.1 text they name is CHOLMOD-lesser.txt above.
grep -qx 'AMD License:' "${RECIPE_DIR}/AMD-README.txt" \
  && grep -qx 'CAMD License:' "${RECIPE_DIR}/CAMD-README.txt" \
  && grep -qF 'Licensed under the GNU LESSER GENERAL PUBLIC LICENSE.' "${RECIPE_DIR}/CCOLAMD-README.txt" \
  || { echo "zig-jags: a vendored SuiteSparse README.txt lacks its licence" >&2; exit 1; }
for m in AMD CAMD CCOLAMD; do
  install -Dm644 "${RECIPE_DIR}/$m-README.txt" "$z/licenses/jags/$m-README.txt"
done
# COLAMD 2.9.4's colamd.c (colamd_la-colamd.o): LGPL-2.1-or-later, not the
# older notice of colamd.h above
notice src/lib/SSparse/COLAMD/Source/colamd.c 47 81 '    Copyright and License:' "$(printf '\tAppears as ACM Algorithm 836.')" \
  > _lic/COLAMD-colamd.c-LICENSE
# the Mersenne Twister (libbaserngs_la-MersenneTwisterRNG.o)
f=src/modules/base/rngs/MersenneTwisterRNG.cc
sed -n 18p "$f" | grep -qF 'Copyright (C) 1997, 1999 Makoto Matsumoto and Takuji Nishimura.' \
  || { echo "zig-jags: $f line 18 is not the MT19937 copyright line" >&2; exit 1; }
notice "$f" 7 27 '/* A C-program for MT19937: Real number version([0,1)-interval)' '   Vol. 8, No. 1, January 1998, pp 3--30.' \
  > _lic/MersenneTwister-LICENSE
# RngStream MRG32k3a, Pierre L'Ecuyer's (lecuyer_la-RngStream.o; the same
# notice heads RngStreamFactory.cc)
notice src/modules/lecuyer/RngStream.cc 2 15 ' * Combined Multiple Recursive Generator MRG32k3a' ' * released under the GPL license.' \
  > _lic/RngStream-LICENSE
# MatrixExp, based on Chris Jackson's pijt.c of the msm R package
# (msmmatrix_la-matexp.o)
f=src/modules/msm/matrix/matexp.cc
sed -n 4p "$f" | grep -qF 'Based on pijt.c by Chris Jackson Copyright (C) 2001' \
  && sed -n 11p "$f" | grep -q '^\*/ *$' \
  || { echo "zig-jags: $f lines 1-11 are not the expected notice" >&2; exit 1; }
{ printf '%s, lines 1-11:\n' "$f"; sed -n '1,11p' "$f"; } > _lic/matexp-NOTICE
# JRmath's Royal Statistical Society algorithms (AS 91, 226, 241, 243,
# 275; libjrmath_la-*.o), which AUTHORS does not name: the header of each
# file, whose RSS line is checked
# rss <file> <b> <line b>: lines 1-b of src/jrmath/<file> (notice above)
rss() {
  local f="src/jrmath/$1"
  sed -n "1,$2p" "$f" | grep -qF 'Royal Statistical Society' \
    || { echo "zig-jags: $f lines 1-$2 lack the Royal Statistical Society line" >&2; exit 1; }
  notice "$f" 1 "$2" '/*' "$3"
  echo
}
{
  rss pnbeta.c 17 ' */'
  rss pnchisq.c 16 ' */'
  rss qbeta.c 20 ' *'
  rss pnt.c 19 ' */'
  rss qnorm.c 20 ' *'
  rss qgamma.c 21 ' *'
} > _lic/jrmath-RSS-NOTICES
[ "$(grep -c 'Royal Statistical Society' _lic/jrmath-RSS-NOTICES)" = 6 ] \
  || { echo "zig-jags: jrmath-RSS-NOTICES lacks an RSS line" >&2; exit 1; }
# the elliptical slice sampler (libbugssampler_la-EllipticalSlice*.o),
# whose copyright line AUTHORS does not carry
f=src/modules/bugs/samplers
for g in EllipticalSlice.cc EllipticalSliceFactory.cc; do
  [ "$(sed -n 1p "$f/$g")" = '/* Copyright (C) 2026 Marcel Jonker */' ] \
    || { echo "zig-jags: $f/$g line 1 is not the expected copyright line" >&2; exit 1; }
done
{ printf '%s and EllipticalSliceFactory.cc, line 1:\n' "$f/EllipticalSlice.cc"; sed -n 1p "$f/EllipticalSlice.cc"; } \
  > _lic/EllipticalSlice-NOTICE
for n in COLAMD-colamd.c-LICENSE MersenneTwister-LICENSE RngStream-LICENSE matexp-NOTICE jrmath-RSS-NOTICES EllipticalSlice-NOTICE; do
  install -Dm644 "_lic/$n" "$z/licenses/jags/$n"
done
# the jags program links JAGS's bundled GNU libltdl (libtool 2.5.4;
# $(LIBLTDL) above): LGPL-2.1-or-later with libtool's exception, the
# header of ltdl.c, and its LGPL 2.1 text libltdl/COPYING.LIB (not
# byte-identical to CHOLMOD-lesser.txt). Under licenses/jags/, where
# zig-libltdl's own licenses/libltdl/ files do not clash.
grep -qF 'GNU LESSER GENERAL PUBLIC LICENSE' libltdl/COPYING.LIB \
  && grep -qF 'Version 2.1, February 1999' libltdl/COPYING.LIB \
  || { echo "zig-jags: libltdl/COPYING.LIB is not the LGPL 2.1 text" >&2; exit 1; }
install -Dm644 libltdl/COPYING.LIB "$z/licenses/jags/libltdl-COPYING.LIB"
notice libltdl/ltdl.c 1 26 '/* ltdl.c -- system independent dlopen wrapper' 'License along with GNU Libltdl.  If not, see <https://www.gnu.org/licenses/>.' \
  > _lic/libltdl-LICENSE
install -Dm644 _lic/libltdl-LICENSE "$z/licenses/jags/libltdl-LICENSE"
# the jags program links zig-lapack's liblapack.a (LAPACK 3.12.0 and
# OpenBLAS, static): zig-lapack's own notices from the host prefix (as
# zig-protobuf does for zig-abseil), all of $z/licenses/lapack/ (LICENSE
# and LICENSE-OpenBLAS, and from zig-lapack build 1 on also
# GotoBLAS_00License.txt, openblas_get_parallel-LICENSE, arm64-dot-LICENSE
# and qualcomm-sme-LICENSE), each as licenses/jags/lapack-<name>
grep -q '^Copyright (c) [0-9-]* The University of Tennessee' "$z/licenses/lapack/LICENSE" \
  || { echo "zig-jags: no LAPACK licence at $z/licenses/lapack/LICENSE (zig-lapack)" >&2; exit 1; }
grep -qF 'The OpenBLAS Project' "$z/licenses/lapack/LICENSE-OpenBLAS" \
  || { echo "zig-jags: no OpenBLAS licence at $z/licenses/lapack/LICENSE-OpenBLAS (zig-lapack)" >&2; exit 1; }
for f in "$z"/licenses/lapack/*; do
  [ -f "$f" ] && install -Dm644 "$f" "$z/licenses/jags/lapack-$(basename "$f")"
done
# zig's runtime notices (slice13 D442; this block is the same in every
# recipe that ships a program or a shared library): each one statically
# holds zig's compiler_rt (MIT, zig's LICENSE) and, for a Windows target,
# mingw-w64's C runtime start-up code (crt2.o or dllcrt2.o and parts of
# libmingw32 and libmingwex: ZPL-2.1 and the other notices of
# libc/mingw/COPYING). libc++, libc++abi and libunwind, linked into the
# C++ ones, are Apache-2.0 WITH LLVM-exception, whose exception waives
# the notice requirement for compiled object form: not shipped. Both
# texts come from the zig that built the package (lib_dir of `zig env`,
# taken relative to the current directory when not absolute):
# <lib_dir>/libc/mingw/COPYING (in the ziglang.org archive and in
# conda-forge's zig) and <lib_dir>/../LICENSE (in the archive only).
# Where that LICENSE is absent (conda-forge's zig), the recipe's
# zig-LICENSE is installed instead: zig 0.17.1's LICENSE, the file
# zig-x86_64-linux-0.17.1/LICENSE of
# https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
# sha256 5c537d6853e005298a285d508cff9ac7192cea23576c840d485b2b586a7ff177;
# where it is present, the two must be equal. zig_notices <dir>:
# <dir>/zig-LICENSE on every subdir, <dir>/mingw-w64-COPYING on win-64
# and win-arm64 only; zig's lib dir is left in $zig_lib.
zig_notices() {
  zig_lib=$("${ZIG_BIN:-zig}" env | sed -n 's/^ *\.lib_dir = "\(.*\)",$/\1/p')
  case "$zig_lib" in
    "") echo "${PKG_NAME}: no lib_dir in zig env" >&2; exit 1 ;;
    /*) ;;
    *) zig_lib="$PWD/$zig_lib" ;;
  esac
  local zl="${RECIPE_DIR}/zig-LICENSE" mc="$zig_lib/libc/mingw/COPYING"
  if [ -f "$zig_lib/../LICENSE" ]; then
    cmp "$zig_lib/../LICENSE" "$zl" || { echo "${PKG_NAME}: $zig_lib/../LICENSE differs from $zl" >&2; exit 1; }
    zl="$zig_lib/../LICENSE"
  fi
  grep -qx 'The MIT License (Expat)' "$zl" || { echo "${PKG_NAME}: $zl is not zig's licence" >&2; exit 1; }
  install -Dm644 "$zl" "$1/zig-LICENSE"
  case "${target_platform}" in
    win-*)
      grep -qF 'Zope Public License (ZPL) Version 2.1' "$mc" || { echo "${PKG_NAME}: $mc is not mingw-w64's COPYING" >&2; exit 1; }
      install -Dm644 "$mc" "$1/mingw-w64-COPYING"
      ;;
  esac
}
zig_notices "$z/licenses/jags"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
