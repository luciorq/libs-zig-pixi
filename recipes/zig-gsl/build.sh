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
# gsl-randist) and not upstream's gsl-config (a script with the prefix
# compiled in; on linux and macOS the recipe writes its own below); no
# man, info pages or aclocal macro.
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.la "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share"

# upstream's gsl.pc: -lgsl -lgslcblas and -lm (zig's MinGW libc carries
# the math functions; -lm resolves to it; on linux it is glibc's libm,
# on macOS libSystem). Closed and relocatable (DESIGN 5.5).
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/gsl.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/gsl/COPYING"
# eigen/gen.c, genv.c, nonsymmv.c and schur.c (libgsl.a gen.o, genv.o,
# nonsymmv.o, schur.o) contain "routines based on original code from LAPACK
# which is distributed under the modified BSD license", whose binary clause
# asks for LAPACK's notice (slice13 D437). The gsl tarball has no LAPACK
# licence text: the recipe's lapack-LICENSE is the file
# OpenBLAS-0.3.34/lapack-netlib/LICENSE (verbatim; sha256
# 978539245c405775bf347b1256c36df4daf8b69a64b099e94b1d53742201621e) of
# https://github.com/OpenMathLib/OpenBLAS/releases/download/v0.3.34/OpenBLAS-0.3.34.tar.gz
# (sha256 cd7e129868320cc2d033afa920e31202dfe0b8066a5b66661900ccc0f197dfed,
# zig-openblas's and zig-lapack's source).
grep -q 'The University of Tennessee' "${RECIPE_DIR}/lapack-LICENSE" \
  || { echo "zig-gsl: ${RECIPE_DIR}/lapack-LICENSE is not LAPACK's licence" >&2; exit 1; }
install -Dm644 "${RECIPE_DIR}/lapack-LICENSE" "${ZIG_LIBS_PREFIX}/licenses/gsl/lapack-LICENSE"

# bin/gsl-config (slice10 D285): CRAN's gsl configures only through it
# (`--cflags`, `--libs`). Upstream's options, answered from the closed
# gsl.pc with every path relative to the script's own directory
# (zig-libs/<dir>/bin), so no prefix is compiled in. From build 4 on
# Windows too (D320): CRAN's RDieHarder's configure.win runs its configure,
# which needs gsl-config (Rtools45 has one); a POSIX sh script, run there
# by R's sh (busybox), as on linux and macOS.
case "${target_platform}" in
  *)
    z="${ZIG_LIBS_PREFIX}"
    # pkgconf spells out the relocated .pc's ${pcfiledir}/../..; both
    # spellings of the sub-prefix become ${prefix}
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags gsl | rel)
    libs=$(pkg-config --libs gsl | rel)
    case "$cflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-gsl: a build path in gsl-config's flags: $cflags $libs" >&2; exit 1 ;;
    esac
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# gsl-config for zig-gsl (slice10 D285): the flags of the static'
      echo '# libgsl.a and libgslcblas.a, relative to this script (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "${PKG_VERSION}"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      cat <<'SCRIPT'
usage() {
  echo "Usage: gsl-config [--prefix] [--exec-prefix] [--version] [--cflags] [--libs] [--libs-without-cblas]"
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
for a in "$@"; do
  case "$a" in
    --prefix|--exec-prefix) echo "$prefix" ;;
    --version) echo "$version" ;;
    --cflags) echo "$cflags" ;;
    --libs) echo "$libs" ;;
    --libs-without-cblas) echo " $libs " | sed -e 's/ -lgslcblas / /' -e 's/^ //' -e 's/ $//' ;;
    --help) usage ;;
    *) usage >&2; exit 1 ;;
  esac
done
SCRIPT
    } > "$z/bin/gsl-config"
    chmod 755 "$z/bin/gsl-config"
    echo "zig-gsl: bin/gsl-config:"; cat "$z/bin/gsl-config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
