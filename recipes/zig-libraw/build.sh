#!/usr/bin/env bash
# LibRaw's autotools build (D1; zig-toolchain configure: --host, the
# sub-prefix, static only), into the sub-prefix (D2), on zig-lcms2,
# zig-libjpeg and zig-zlib from the host env. zig-toolchain's activation
# script set ZIG_LIBS_PREFIX, ZIG_LIBS_DESTDIR, CC, CXX, PKG_CONFIG_LIBDIR.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libraw: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libraw: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# libraw_types.h declares the API dllimport on Windows unless
# LIBRAW_NODLL is defined (LIBRAW_BUILDLIB would make it dllexport), and
# the build defines neither: on Windows the library and its consumers
# get LIBRAW_NODLL (the .pc files below).
case "${target_platform}" in
  win-*) nodll="-DLIBRAW_NODLL" ;;
  *) nodll= ;;
esac
# lcms2 (colour profiles, through pkg-config), libjpeg (lossy DNG), zlib
# (deflate DNG); no OpenMP (slice9 D279), no samples (raw-identify, ...).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS:-}" CXXFLAGS="-O2 ${CXXFLAGS:-}" zig-toolchain configure ../configure \
  --disable-openmp --disable-examples --enable-lcms --enable-jpeg --enable-zlib \
  CPPFLAGS="${nodll:+$nodll }-I${ZIG_LIBS_PREFIX}/include" LDFLAGS="-L${ZIG_LIBS_PREFIX}/lib"
# the three features configure may drop quietly (a failed probe)
for d in USE_LCMS2 USE_JPEG USE_ZLIB; do
  grep -q -- "-D$d" Makefile || { echo "zig-libraw: $d not set by configure" >&2; grep -E '^(CPPFLAGS|DEFS|LIBS) =' Makefile >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.la "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# The closure for a plain `pkg-config --libs` (static only; pkgtest2 and
# R's packages read Libs and Requires, not Libs.private): LibRaw's .pc
# names lcms2 and -ljpeg but not zlib (configure adds -lz to its own LIBS
# only) and not Windows' ws2_32 (ntohs/htons), and -lstdc++ where zig's
# C++ is libc++ (slice7 D170). Requires the three modules (zig-lcms2,
# zig-libjpeg, zig-zlib), Libs the library, libc++ and on Windows
# ws2_32; LIBRAW_NODLL on Windows for every consumer. Neutral prefix
# (configure wrote /zig-libs/<dir>), then close-pc makes them
# relocatable.
case "${target_platform}" in
  win-*) syslibs=" -lws2_32" ;;
  *) syslibs= ;;
esac
for m in libraw libraw_r; do
  pc="$z/lib/pkgconfig/$m.pc"
  lib=${m#lib}
  sed -i -e '/^Libs.private:/d' -e 's|^Requires:.*|Requires: lcms2 libjpeg zlib|' \
    -e "s|^Libs: .*|Libs: -L\${libdir} -l${lib} -lc++${syslibs}|" "$pc"
  [ -z "$nodll" ] || sed -i "s|^Cflags: .*|& $nodll|" "$pc"
  if grep -q 'stdc++' "$pc"; then echo "zig-libraw: libstdc++ still in $pc" >&2; cat "$pc" >&2; exit 1; fi
  zig-toolchain close-pc "$pc"
done
for f in LICENSE.LGPL LICENSE.CDDL COPYRIGHT; do install -Dm644 "$f" "$z/licenses/libraw/$f"; done
# DCB demosaicing and FBDD denoising (BSD-3-Clause, Jacek Gozdz; FBDD
# with Luis Sanz Rodriguez; slice13 D437), dcb_demosaic.o in libraw.a and
# libraw_r.a. COPYRIGHT names them without the licence text, which exists
# only in the file's header: lines 2-38, the copyright, the BSD notice
# and the authors; the build fails if the lines are not those.
f=src/demosaic/dcb_demosaic.cpp
sed -n 2p "$f" | grep -qF 'Copyright (C) 2010,  Jacek Gozdz' \
  && sed -n 38p "$f" | grep -qF 'Luis Sanz' \
  || { echo "zig-libraw: $f lines 2-38 are not the expected BSD notice" >&2; exit 1; }
sed -n '2,38p' "$f" > dcb_demosaic-LICENSE
install -Dm644 dcb_demosaic-LICENSE "$z/licenses/libraw/dcb_demosaic-LICENSE"
# Adobe DNG SDK 1.4 pieces (MIT; the bad-column fixes in
# src/decoders/load_mfbacks.cpp, compiled into both archives; slice13
# D444). COPYRIGHT lines 25-26 name them and their copyright, and the
# tarball has no MIT text: the recipe's MIT.txt is the SPDX License List
# v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/MIT.txt,
# sha256 b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5);
# its first three lines (the title and the placeholder copyright line)
# give way to COPYRIGHT's two lines.
sed -n 25p COPYRIGHT | grep -qF 'Adobe DNG SDK' \
  && sed -n 26p COPYRIGHT | grep -qF 'Copyright (c) 2005 Adobe Systems Incorporated' \
  || { echo "zig-libraw: COPYRIGHT lines 25-26 are not the Adobe DNG SDK lines" >&2; exit 1; }
sed -n 3p "${RECIPE_DIR}/MIT.txt" | grep -qF '<copyright holders>' \
  || { echo "zig-libraw: MIT.txt line 3 is not the placeholder line" >&2; exit 1; }
{ sed -n '25,26p' COPYRIGHT; sed -e '1,3d' "${RECIPE_DIR}/MIT.txt"; } > adobe-dng-sdk-LICENSE
install -Dm644 adobe-dng-sdk-LICENSE "$z/licenses/libraw/adobe-dng-sdk-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
