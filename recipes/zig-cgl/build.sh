#!/usr/bin/env bash
# Cgl's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-coinutils, zig-osi and zig-clp from the host env. Only the library,
# its headers and cgl.pc; no tests, no docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-cgl: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-cgl: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# The project directory's configure (Cgl/), as zig-coinutils (COINOR-D4).
# -O2 -DNDEBUG: COIN-OR's release flags are used only when CXXFLAGS is
# unset (zig-coinutils' build.sh). configure finds zig-coinutils, zig-osi,
# zig-clp and OsiClp through pkg-config; with Clp found, CglLandP and the
# other generators that call Clp directly are built against it. The
# other solver interfaces (osi-cplex, osi-glpk, osi-mosek, osi-xpress,
# osi-vol, osi-dylp) are only for the unit tests and absent (COINOR-D3).
mkdir -p _build && cd _build
CFLAGS="-O2 -DNDEBUG ${CFLAGS}" CXXFLAGS="-O2 -DNDEBUG ${CXXFLAGS}" \
  zig-toolchain configure ../Cgl/configure --disable-dependency-tracking
grep -E '#define (COIN_HAS_|CGL_VERSION )' src/config.h || true
for d in COIN_HAS_COINUTILS COIN_HAS_OSI COIN_HAS_CLP COIN_HAS_OSICLP; do
  grep -E "^#define ${d} 1$" src/config.h >/dev/null \
    || { echo "zig-cgl: configure did not find ${d#COIN_HAS_} (see config.log)" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive, no shared library (removed in case);
# share/ holds only the docs (share/coin/doc/Cgl, with cgl_addlibs.txt)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
[ ! -e "$z/bin" ] || { echo "zig-cgl: unexpected bin/ in the sub-prefix" >&2; ls -R "$z/bin" >&2; exit 1; }
if grep -rlE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}|rattler-build_" "$z/include/coin"; then
  echo "zig-cgl: a build path in an installed header" >&2; exit 1
fi

# cgl.pc (COINOR-D5): upstream's Libs is -lCgl and the configure results
# in CGLLIB_PCLIBS (none, or -lm); Requires names the COIN-OR modules
# configure found (osi-clp, clp, osi, coinutils). Any other Libs word or
# Requires module fails the build. Cflags gets -I${prefix}/include next
# to upstream's -I${includedir} (include/coin), as zig-coinutils;
# close-pc adds -lc++.
pc="$z/lib/pkgconfig/cgl.pc"
echo "zig-cgl: upstream cgl.pc:"; cat "$pc"
for w in $(sed -n -E 's/^Libs: *//p' "$pc"); do
  case "$w" in
    -L\$\{libdir\}|-lCgl|-lm) ;;
    *) echo "zig-cgl: unexpected word '$w' in cgl.pc Libs" >&2; exit 1 ;;
  esac
done
for r in $(sed -n -E 's/^Requires: *//p' "$pc"); do
  case "$r" in
    coinutils|osi|clp|osi-clp) ;;
    *) echo "zig-cgl: unexpected module '$r' in cgl.pc Requires" >&2; exit 1 ;;
  esac
done
for r in osi-clp clp osi coinutils; do
  grep -E "^Requires:(.* )?${r}( |$)" "$pc" >/dev/null \
    || { echo "zig-cgl: cgl.pc does not require ${r}" >&2; exit 1; }
done
sed -i -E 's|^Cflags: -I\$\{includedir\} *$|Cflags: -I${includedir} -I${prefix}/include|' "$pc"
grep -E '^Cflags: -I\$\{includedir\} -I\$\{prefix\}/include$' "$pc" >/dev/null \
  || { echo "zig-cgl: unexpected Cflags in cgl.pc" >&2; exit 1; }
zig-toolchain close-pc --libs "-lc++" "$pc"
echo "zig-cgl: cgl.pc:"; cat "$pc"
install -Dm644 LICENSE "$z/licenses/cgl/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
