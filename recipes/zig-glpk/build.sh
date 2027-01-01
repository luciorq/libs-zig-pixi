#!/usr/bin/env bash
# GLPK's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-gmp from the host env.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-glpk: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-glpk: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# -D__WOE__ (Windows only): GLPK's own switch for its MS Windows code
# (env/stdc.c strerror_s/strtok_s/gmtime_s, env/time.c GetSystemTime,
# env/dlsup.c LoadLibrary, env/tls.c DllMain). Without it the autotools build takes
# the POSIX code: gmtime_r and strerror_r, which MinGW-w64 does not
# declare, and glp_time passes timeval's 32-bit tv_sec as a time_t*
# (slice2 S2-F12). CRAN's Rtools45 libglpk.a is the same Windows code
# (DllMain, GetSystemTime, MessageBoxA, strerror_s). linux and macOS take
# the POSIX code, upstream's default there (gettimeofday, gmtime_r,
# strerror_r, strtok_r; TLS through _Thread_local, a compile-only probe).
# Shared-library support (--enable-dl) stays at upstream's default, off,
# on unix: only the MathProg ODBC/MySQL table drivers use it, and they are
# off on every OS (on Windows GLPK's LoadLibrary code is compiled in but
# has no caller either).
# --with-gmp: GLPK's exact arithmetic on GMP, as MXE/Rtools build it.
case "${target_platform}" in
  win-*) woe="-D__WOE__ " ;;
  *) woe= ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure --with-gmp \
  CPPFLAGS="${woe}-I${ZIG_LIBS_PREFIX}/include" LDFLAGS="-L${ZIG_LIBS_PREFIX}/lib"
# configure's LIBS: -lgmp (Requires gmp below covers it) and the system
# libraries its probes added (-lm on linux and macOS: AC_CHECK_LIB m exp);
# on unix they go into glpk.pc, Windows keeps its published .pc
syslibs=$(sed -n 's/^LIBS = //p' Makefile | awk '{for (i = 1; i <= NF; i++) if ($i != "-lgmp") printf "%s%s", (n++ ? " " : ""), $i}')
echo "zig-glpk: configure LIBS without -lgmp: '${syslibs}'"
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive, no shared library (--disable-shared
# builds none; removed in case), no glpsol program
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.la "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin"

# Upstream installs no .pc (conda-forge's win-64 glpk has none either,
# r-zig-pixi stress igraph fail-sysdep). Neutral prefix, then close-pc
# makes it relocatable (DESIGN 5.5). Windows: user32 for MessageBoxA
# (env/tls.c). linux and macOS: configure's system libraries (above).
case "${target_platform}" in
  win-*) libs="-lglpk -luser32" ;;
  *) libs="-lglpk${syslibs:+ ${syslibs}}" ;;
esac
pc="${ZIG_LIBS_PREFIX}/lib/pkgconfig"
mkdir -p "${pc}"
cat > "${pc}/glpk.pc" <<PC
prefix=/zig-libs/$(basename "${ZIG_LIBS_PREFIX}")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: glpk
Description: GNU Linear Programming Kit
URL: https://www.gnu.org/software/glpk/
Version: ${PKG_VERSION}
Requires: gmp
Libs: -L\${libdir} ${libs}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "${pc}/glpk.pc"
# GLPK (GPL-3.0-or-later) and the notices of the code it bundles (DESIGN
# 5.8): AMD and COLAMD (LGPL-2.1-or-later), MiniSat (MIT), zlib
lic="${ZIG_LIBS_PREFIX}/licenses/glpk"
install -Dm644 COPYING "${lic}/COPYING"
for d in amd colamd minisat zlib; do
  install -Dm644 "src/${d}/README" "${lic}/${d}-README"
done
install -Dm644 src/minisat/LICENSE "${lic}/minisat-LICENSE"
# AMD and COLAMD (libglpk_la-amd_*.o, libglpk_la-colamd.o): their READMEs
# state LGPL-2.1-or-later without the licence text; src/<part>/COPYING is
# that text (slice13 D437)
for d in amd colamd; do
  install -Dm644 "src/${d}/COPYING" "${lic}/${d}-COPYING"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
