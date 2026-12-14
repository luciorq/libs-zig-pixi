#!/usr/bin/env bash
# GMP's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104): it adds
# --build/--host, the neutral prefix /zig-libs/<zig triple> and
# --disable-shared --enable-static, and fences off the build machine's
# tools (CC_FOR_BUILD is zig cc for GMP's gen-* programs; NM is llvm-nm).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-gmp: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-gmp: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# --disable-assembly: generic C mpn (D104: assembly is a fallback trigger,
# not a workaround). --enable-cxx: libgmpxx, as Rtools45 ships it.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" CXXFLAGS="-O2 ${CXXFLAGS}" \
  zig-toolchain configure ../configure --disable-assembly --enable-cxx
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archives (they name the neutral prefix), no
# shared library (--disable-shared builds none; removed in case), no info
# pages
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.la "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/share/info"
rmdir "${ZIG_LIBS_PREFIX}/share" 2>/dev/null || true

# gmp.h records configure's compiler and flags (__GMP_CC, __GMP_CFLAGS),
# and the activation's -ffile-prefix-map=<build dir>=. put the build
# directory into __GMP_CFLAGS (published Windows build 0 too). Dropped, so
# no header names a build path.
h="${ZIG_LIBS_PREFIX}/include/gmp.h"
sed -i 's| -ffile-prefix-map=[^ "]*||' "$h"
if grep -nE 'rattler-build_|/bld/|zig-[a-z-]*cache|file-prefix-map' "$h"; then
  echo "zig-gmp: build path left in gmp.h" >&2; exit 1
fi

# closed and relocatable (DESIGN 5.5); gmpxx is C++: one -lc++
pc="${ZIG_LIBS_PREFIX}/lib/pkgconfig"
zig-toolchain close-pc "${pc}/gmp.pc"
zig-toolchain close-pc --libs "-lc++" "${pc}/gmpxx.pc"
for f in COPYING.LESSERv3 COPYINGv2 COPYINGv3; do
  install -Dm644 "$f" "${ZIG_LIBS_PREFIX}/licenses/gmp/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
