#!/usr/bin/env bash
# Clp's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-coinutils and zig-osi from the host env. Only the libraries, their
# headers and .pc files; not the clp program (COINOR-D7), no tests, no
# docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-clp: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-clp: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# The project directory's configure (Clp/), as zig-coinutils (COINOR-D4).
# -O2 -DNDEBUG: COIN-OR's release flags are used only when CXXFLAGS is
# unset (zig-coinutils' build.sh). configure finds zig-coinutils and
# zig-osi through pkg-config; with Osi found it builds OsiClp. Off
# (COINOR-D3): AMD and CHOLMOD (user libraries, only with their
# --with-*-lib options), GLPK, MUMPS and ASL (pkg-config coinglpk,
# coinmumps, coinasl: none here), WSMP (--with-wsmp; the only user of
# Fortran and BLAS in Clp's configure), Aboca (--enable-aboca), readline
# (--enable-gnu-packages).
mkdir -p _build && cd _build
CFLAGS="-O2 -DNDEBUG ${CFLAGS}" CXXFLAGS="-O2 -DNDEBUG ${CXXFLAGS}" \
  zig-toolchain configure ../Clp/configure --disable-dependency-tracking
grep -E '#define (COIN_HAS_|CLP_HAS_|CLP_VERSION )' src/config.h || true
for d in COIN_HAS_COINUTILS COIN_HAS_OSI; do
  grep -E "^#define ${d} 1$" src/config.h >/dev/null \
    || { echo "zig-clp: configure did not find ${d#COIN_HAS_} (see config.log)" >&2; exit 1; }
done
for d in COIN_HAS_AMD COIN_HAS_CHOLMOD COIN_HAS_GLPK COIN_HAS_MUMPS COIN_HAS_WSMP COIN_HAS_ASL COIN_HAS_READLINE CLP_HAS_ABC; do
  if grep -E "^#define ${d} " src/config.h; then
    echo "zig-clp: unexpected ${d} in config.h" >&2; exit 1
  fi
done
# bin_PROGRAMS= (COINOR-D7): the clp program is neither built nor
# installed. No R package runs it, and on macOS libtool 1.5.22 links a
# C++ program with -Wl,-bind_at_load, which zig's Mach-O linker rejects
# ("unsupported linker arg: -bind_at_load", COINOR-F6). The command-line
# variable reaches the sub-makes through MAKEFLAGS.
make -j"${CPU_COUNT:-2}" bin_PROGRAMS=
make install DESTDIR="${ZIG_LIBS_DESTDIR}" bin_PROGRAMS=
cd ..

# lib<n>.a only: no libtool archives, no shared library (removed in case);
# share/ holds only the docs (share/coin/doc/Clp, with clp_addlibs.txt)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
# bin/: automake's install-binPROGRAMS creates it even with no program;
# rmdir fails when anything is in it
rmdir "$z/bin"
if grep -rlE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}|rattler-build_" "$z/include/coin"; then
  echo "zig-clp: a build path in an installed header" >&2; exit 1
fi

# clp.pc and osi-clp.pc (COINOR-D5): upstream's Libs names the package's
# own libraries (-lClpSolver -lClp; -lOsiClp) and the configure results
# in CLPLIB_PCLIBS and OSICLPLIB_PCLIBS (none, or -lm); Requires names
# zig-coinutils' and zig-osi's modules and clp. Any other Libs word or
# Requires module fails the build. Cflags gets -I${prefix}/include next
# to upstream's -I${includedir} (include/coin), as zig-coinutils;
# close-pc adds -lc++.
pcd="$z/lib/pkgconfig"
for m in "clp:-lClpSolver -lClp" "osi-clp:-lOsiClp"; do
  n=${m%%:*}; own=${m#*:}
  pc="$pcd/$n.pc"
  echo "zig-clp: upstream $n.pc:"; cat "$pc"
  for w in $(sed -n -E 's/^Libs: *//p' "$pc"); do
    case " -L\${libdir} -lm ${own} " in
      *" $w "*) ;;
      *) echo "zig-clp: unexpected word '$w' in $n.pc Libs" >&2; exit 1 ;;
    esac
  done
  for r in $(sed -n -E 's/^Requires: *//p' "$pc"); do
    case "$r" in
      coinutils|osi|clp) ;;
      *) echo "zig-clp: unexpected module '$r' in $n.pc Requires" >&2; exit 1 ;;
    esac
  done
  sed -i -E 's|^Cflags: -I\$\{includedir\} *$|Cflags: -I${includedir} -I${prefix}/include|' "$pc"
  grep -E '^Cflags: -I\$\{includedir\} -I\$\{prefix\}/include$' "$pc" >/dev/null \
    || { echo "zig-clp: unexpected Cflags in $n.pc" >&2; exit 1; }
  zig-toolchain close-pc --libs "-lc++" "$pc"
  echo "zig-clp: $n.pc:"; cat "$pc"
done
grep -E '^Requires:.*\bcoinutils\b' "$pcd/clp.pc" >/dev/null \
  || { echo "zig-clp: clp.pc does not require coinutils" >&2; exit 1; }
grep -E '^Requires:.*\bclp\b' "$pcd/osi-clp.pc" >/dev/null && grep -E '^Requires:.*\bosi\b' "$pcd/osi-clp.pc" >/dev/null \
  || { echo "zig-clp: osi-clp.pc does not require clp and osi" >&2; exit 1; }
install -Dm644 LICENSE "$z/licenses/clp/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
