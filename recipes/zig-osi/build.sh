#!/usr/bin/env bash
# Osi's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-coinutils from the host env. Only the libraries, their headers and
# .pc files; no tests, no docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-osi: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-osi: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# The project directory's configure (Osi/), as zig-coinutils (COINOR-D4).
# -O2 -DNDEBUG: COIN-OR's release flags are used only when CXXFLAGS is
# unset (zig-coinutils' build.sh). configure finds zig-coinutils through
# pkg-config (coinutils.pc in the activation's PKG_CONFIG_LIBDIR), and
# then osi.pc gets Requires: coinutils. The solver interfaces for CPLEX,
# Gurobi, Mosek and Xpress are built only with their --with-*-lib
# options, GLPK's and SoPlex's only when pkg-config finds coinglpk or
# coinsoplex (none here) (COINOR-D3).
mkdir -p _build && cd _build
CFLAGS="-O2 -DNDEBUG ${CFLAGS}" CXXFLAGS="-O2 -DNDEBUG ${CXXFLAGS}" \
  zig-toolchain configure ../Osi/configure --disable-dependency-tracking
grep -E '#define (COIN_HAS_|OSI_VERSION )' src/Osi/config.h || true
grep -E '^#define COIN_HAS_COINUTILS 1$' src/Osi/config.h >/dev/null \
  || { echo "zig-osi: configure did not find zig-coinutils (see config.log)" >&2; exit 1; }
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archives, no shared library (removed in case);
# share/ holds only the docs (share/coin/doc/Osi, with osi_addlibs.txt)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
[ ! -e "$z/bin" ] || { echo "zig-osi: unexpected bin/ in the sub-prefix" >&2; ls -R "$z/bin" >&2; exit 1; }
if grep -rlE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}|rattler-build_" "$z/include/coin"; then
  echo "zig-osi: a build path in an installed header" >&2; exit 1
fi

# osi.pc and osi-unittests.pc (COINOR-D5): upstream's Libs names the
# package's own library (-lOsi, -lOsiCommonTests) and, for osi.pc, the
# configure results in OSILIB_PCLIBS (none, or -lm); Requires names
# coinutils (osi.pc) and osi (osi-unittests.pc). Any other Libs word
# fails the build. Cflags gets -I${prefix}/include next to upstream's
# -I${includedir} (include/coin), as zig-coinutils; close-pc adds -lc++.
pcd="$z/lib/pkgconfig"
for m in osi:-lOsi:coinutils osi-unittests:-lOsiCommonTests:osi; do
  n=${m%%:*}; rest=${m#*:}; own=${rest%%:*}; req=${rest#*:}
  pc="$pcd/$n.pc"
  echo "zig-osi: upstream $n.pc:"; cat "$pc"
  for w in $(sed -n -E 's/^Libs: *//p' "$pc"); do
    case "$w" in
      -L\$\{libdir\}|"$own"|-lm) ;;
      *) echo "zig-osi: unexpected word '$w' in $n.pc Libs" >&2; exit 1 ;;
    esac
  done
  grep -E "^Requires: *${req} *$" "$pc" >/dev/null \
    || { echo "zig-osi: $n.pc does not require exactly ${req}" >&2; exit 1; }
  sed -i -E 's|^Cflags: -I\$\{includedir\} *$|Cflags: -I${includedir} -I${prefix}/include|' "$pc"
  grep -E '^Cflags: -I\$\{includedir\} -I\$\{prefix\}/include$' "$pc" >/dev/null \
    || { echo "zig-osi: unexpected Cflags in $n.pc" >&2; exit 1; }
  zig-toolchain close-pc --libs "-lc++" "$pc"
  echo "zig-osi: $n.pc:"; cat "$pc"
done
install -Dm644 LICENSE "$z/licenses/osi/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
