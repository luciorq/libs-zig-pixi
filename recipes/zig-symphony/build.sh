#!/usr/bin/env bash
# SYMPHONY's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-coinutils, zig-osi, zig-clp and zig-cgl from the host env. Only the
# libraries, their headers and .pc files; not the symphony program
# (COINOR-D7), no tests, no docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-symphony: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-symphony: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# config.sub and config.guess (COINOR-D8): SYMPHONY 5.6.19's are from
# 2007-04-29 and have no aarch64 CPU entry, so no aarch64 host
# (linux-aarch64, osx-arm64, win-arm64) is recognized (COINOR-F3);
# conda-forge's gnuconfig ships current ones. The project directory's configure finds
# them in its own directory (AC_CONFIG_AUX_DIR's first match).
for f in config.sub config.guess; do
  cp "${BUILD_PREFIX}/share/gnuconfig/$f" "SYMPHONY/$f"
done
# The project directory's configure (SYMPHONY/), as zig-coinutils
# (COINOR-D4). SYMPHONY's C sources are C++ code in .c files (the LP
# interface, sym_lp_solver.h, includes Osi's and CoinUtils' C++ headers),
# and src/Makefile.am compiles them with CC = $(CXX); g++ and clang++ compile a .c input as C++, but zig c++ (the
# <triple>-c++ wrapper) compiles it as C, by its extension (COINOR-F4:
# "invalid argument '-std=c++14' not allowed with 'C'"). make's CC is
# therefore the C++ compiler with -x c++ (COINOR-D10); the links use
# CCLD = $(CXX), without it. CXXFLAGS: -std=c++14, as Rtools45's build
# (coinor-symphony.mk: CXXFLAGS=-std=c++14): the sources use `register`,
# which C++17 (clang's default) rejects; configure sets CFLAGS to
# CXXFLAGS. -O2 -DNDEBUG:
# COIN-OR's release flags are used only when CXXFLAGS is unset
# (zig-coinutils' build.sh). configure finds zig-coinutils, zig-osi,
# zig-clp (osi-clp) and zig-cgl through pkg-config; Clp is the default LP
# solver (--with-lp-solver=clp) and Cgl's cuts are on by default.
# --disable-openmp (COINOR-D9): configure's auto check enables OpenMP
# only for a compiler named g++* or cl*, so it is off anyway; explicit,
# since zig-libs provides no OpenMP runtime (CONTRACT.md 6). PVM
# (--with-pvm), the GMPL reader (GLPK's, absent), readline
# (--enable-gnu-packages) and the application library (--with-application)
# are off by default.
mkdir -p _build && cd _build
CFLAGS="-O2 -DNDEBUG ${CFLAGS}" CXXFLAGS="-std=c++14 -O2 -DNDEBUG ${CXXFLAGS}" \
  zig-toolchain configure ../SYMPHONY/configure --disable-dependency-tracking --disable-openmp
grep -E '#define (COIN_HAS_|SYMPHONY_VERSION )' include/config.h || true
for d in COIN_HAS_COINUTILS COIN_HAS_OSI COIN_HAS_CLP COIN_HAS_CGL; do
  grep -E "^#define ${d} 1$" include/config.h >/dev/null \
    || { echo "zig-symphony: configure did not find ${d#COIN_HAS_} (see config.log)" >&2; exit 1; }
done
grep -E '^SYM_OPENMP_(FLAGS|LIBS) =' Makefile || true
[ "$(grep -cE '^SYM_OPENMP_(FLAGS|LIBS) = *$' Makefile)" = 2 ] \
  || { echo "zig-symphony: OpenMP flags in the Makefile" >&2; exit 1; }
# bin_PROGRAMS= (COINOR-D7): the symphony program is neither built nor
# installed (no R package runs it; on macOS libtool 1.5.22 would link it
# with -Wl,-bind_at_load, which zig's Mach-O linker rejects, COINOR-F6).
# Both command-line variables reach the sub-makes through MAKEFLAGS.
make -j"${CPU_COUNT:-2}" CC="${CXX} -x c++" bin_PROGRAMS=
make install DESTDIR="${ZIG_LIBS_DESTDIR}" CC="${CXX} -x c++" bin_PROGRAMS=
cd ..

# lib<n>.a only: no libtool archives, no shared library (removed in case);
# share/ holds only the docs (share/coin/doc/SYMPHONY, with
# symphony_addlibs.txt)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
# bin/: automake's install-binPROGRAMS creates it even with no program;
# rmdir fails when anything is in it
rmdir "$z/bin"
if grep -rlE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}|rattler-build_" "$z/include/coin"; then
  echo "zig-symphony: a build path in an installed header" >&2; exit 1
fi

# symphony-app.pc (COINOR-D11) names -lSymAppl, the application library
# that only --with-application builds: without it the module points at
# no archive, so it goes.
pcd="$z/lib/pkgconfig"
rm -f "$pcd/symphony-app.pc"
# symphony.pc and osi-sym.pc (COINOR-D5): upstream's Libs names the
# package's own library (-lSym; -lOsiSym) and, for symphony.pc, the
# configure results in SYMPHONYLIB_PCLIBS (none, or -lm) and
# SYM_OPENMP_LIBS (empty, checked above); Requires names the COIN-OR
# modules (symphony.pc: the ones configure found; osi-sym.pc: osi
# symphony). Any other Libs word or Requires module fails the build.
# Cflags gets -I${prefix}/include next to upstream's -I${includedir}
# (include/coin): Rsymphony includes <coin/symphony.h>. close-pc adds
# -lc++.
for m in "symphony:-lSym" "osi-sym:-lOsiSym"; do
  n=${m%%:*}; own=${m#*:}
  pc="$pcd/$n.pc"
  echo "zig-symphony: upstream $n.pc:"; cat "$pc"
  for w in $(sed -n -E 's/^Libs: *//p' "$pc"); do
    case "$w" in
      -L\$\{libdir\}|"$own"|-lm) ;;
      *) echo "zig-symphony: unexpected word '$w' in $n.pc Libs" >&2; exit 1 ;;
    esac
  done
  for r in $(sed -n -E 's/^Requires: *//p' "$pc"); do
    case "$r" in
      coinutils|osi|clp|osi-clp|cgl|symphony) ;;
      *) echo "zig-symphony: unexpected module '$r' in $n.pc Requires" >&2; exit 1 ;;
    esac
  done
  sed -i -E 's|^Cflags: -I\$\{includedir\} *$|Cflags: -I${includedir} -I${prefix}/include|' "$pc"
  grep -E '^Cflags: -I\$\{includedir\} -I\$\{prefix\}/include$' "$pc" >/dev/null \
    || { echo "zig-symphony: unexpected Cflags in $n.pc" >&2; exit 1; }
  zig-toolchain close-pc --libs "-lc++" "$pc"
  echo "zig-symphony: $n.pc:"; cat "$pc"
done
for r in cgl osi-clp clp osi coinutils; do
  grep -E "^Requires:(.* )?${r}( |$)" "$pcd/symphony.pc" >/dev/null \
    || { echo "zig-symphony: symphony.pc does not require ${r}" >&2; exit 1; }
done
install -Dm644 LICENSE "$z/licenses/symphony/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
