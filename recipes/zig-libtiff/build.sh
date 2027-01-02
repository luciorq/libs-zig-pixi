#!/usr/bin/env bash
# libtiff's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), on the codec libraries of the host env's zig-* packages (slice2
# D122 B). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libtiff: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libtiff: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# libtiff finds its codecs with its own Find modules (cmake/Find*.cmake)
# and CMake's FindZLIB/FindJPEG: find_path/find_library through the
# toolchain file's CMAKE_FIND_ROOT_PATH, that is the sub-prefix only. Each
# codec is switched ON explicitly; the check below fails the build when one
# was not found (the option alone does not). liblzma's CMake target here is
# Findliblzma's, which does not carry liblzma.pc's -DLZMA_API_STATIC, so it
# goes in CFLAGS: lzma.h dllimports without it for compilers that are not
# GNU-like (zig cc is, so this keeps the objects as the .pc describes them).
# tiff-cxx ON (slice5 D155): libtiffxx.a (tif_stream.cxx, TIFFStreamOpen
# in tiffio.hxx), compiled by zig c++ against zig's libc++. CRAN unigd's
# Makevars.win links a literal -ltiffxx, as Rtools45 ships it.
# jpeg-prefer-standard ON (4.7.2): CMake's FindJPEG only, no
# find_package(libjpeg-turbo CONFIG) first; the JPEG codec is IJG libjpeg
# 9f from zig-libjpeg (variants.yaml).
CFLAGS="${CFLAGS} -DLZMA_API_STATIC" cmake -S . -B _build ${CMAKE_ARGS} \
  -Dtiff-tools=OFF \
  -Dtiff-tests=OFF \
  -Dtiff-contrib=OFF \
  -Dtiff-docs=OFF \
  -Dtiff-cxx=ON \
  -Dtiff-opengl=OFF \
  -Dzlib=ON \
  -Dlibdeflate=ON \
  -Djpeg=ON \
  -Djpeg-prefer-standard=ON \
  -Dold-jpeg=ON \
  -Djpeg12=OFF \
  -Dwebp=ON \
  -Dzstd=ON \
  -Dlzma=ON \
  -Dlerc=OFF \
  -Djbig=OFF \
  -Dsphinx=OFF | tee _configure.log
for codec in ZLIB libdeflate JPEG LZMA2 ZSTD WEBP; do
  grep -E "^-- +${codec} support: +Requested:ON .*Support:TRUE" _configure.log >/dev/null \
    || { echo "zig-libtiff: codec '${codec}' not enabled (see the summary above)" >&2; exit 1; }
done
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"
# lib/cmake/tiff goes: tiff-targets.cmake gives the static TIFF::tiff
# $<LINK_ONLY:ZLIB::ZLIB>, Deflate::Deflate, JPEG::JPEG, liblzma::liblzma,
# ZSTD::ZSTD and WebP::webp, and tiff-config.cmake never defines those
# targets (upstream's "TODO: import dependencies"), so a consumer's
# find_package(tiff CONFIG) fails at generate time. CMake's own FindTIFF
# module and libtiff-4.pc remain.
rm -rf "$z/lib/cmake/tiff"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libtiff-4.pc: Requires.private names every codec module (zlib libdeflate
# libjpeg liblzma libzstd libwebp); close-pc moves them into Requires,
# which a static -ltiff needs.
#
# libtiffxx.pc (slice5 D155; libtiff and Rtools45 ship none): C consumers
# keep libtiff-4.pc without the C++ runtime; libtiffxx.pc is -ltiffxx and
# one -lc++ on top of it (Requires: libtiff-4), for a consumer that asks
# pkg-config for the C++ API and for the package test's closure. unigd
# passes -ltiffxx itself next to libtiff-4's flags and links through
# zig c++, which brings libc++. Its variable lines are libtiff-4.pc's
# (install prefix), so close-pc makes both relocatable the same way.
pc="$z/lib/pkgconfig"
v=$(sed -n 's/^Version: *//p' "$pc/libtiff-4.pc")
[ -n "$v" ] || { echo "zig-libtiff: no Version in libtiff-4.pc" >&2; exit 1; }
{
  grep -E '^(prefix|exec_prefix|libdir|includedir)=' "$pc/libtiff-4.pc"
  echo
  echo "Name: libtiffxx"
  echo "Description: Tag Image File Format (TIFF) library, C++ stream API (TIFFStreamOpen)"
  echo "Version: ${v}"
  echo "Requires: libtiff-4 = ${v}"
  echo 'Libs: -L${libdir} -ltiffxx'
  echo 'Cflags: -I${includedir}'
} > "$pc/libtiffxx.pc"
zig-toolchain close-pc "$pc/libtiff-4.pc"
zig-toolchain close-pc --libs "-lc++" "$pc/libtiffxx.pc"
install -Dm644 LICENSE.md "$z/licenses/libtiff/LICENSE.md"
# LICENSE.md names only Sam Leffler and Silicon Graphics (and the Berkeley
# notice for tif_lzw.c); the files below, compiled into libtiff.a, carry
# their own copyright holders under the same Leffler-style notice ("the
# above copyright notices and this permission notice appear in all
# copies"), or MIT for tif_hash_set.c (slice13 D437): tif_hash_set.c (MIT,
# Even Rouault, from GDAL), tif_luv.c (Greg Ward Larson, SGI),
# tif_pixarlog.c (Pixar), tif_lzma.c (Andrey Kiselev), tif_webp.c
# (Mapbox), tif_zstd.c (Planet Labs), tif_ojpeg.c (Joris Van Damme, AWare
# Systems; "the same as the rest of the LibTiff library") and tif_lzw.c's
# 2022 rewrite (Even Rouault). Each notice exists only in the file's
# header: <file> <first line> <last line> <text on the first line>, with
# "OF THIS SOFTWARE." (or "DEALINGS IN THE SOFTWARE.") on the last; the
# build fails if the lines are not those.
while IFS='|' read -r n a b first last out; do
  f="libtiff/$n"
  sed -n "${a}p" "$f" | grep -qF -- "$first" \
    && sed -n "${b}p" "$f" | grep -qF -- "$last" \
    || { echo "zig-libtiff: $f lines $a-$b are not the expected notice" >&2; exit 1; }
  sed -n "${a},${b}p" "$f" > "$out"
  install -Dm644 "$out" "$z/licenses/libtiff/$out"
done <<'EOF'
tif_hash_set.c|3|26|Name:     tif_hash_set.c|DEALINGS IN THE SOFTWARE.|tif_hash_set-LICENSE
tif_luv.c|2|22|Copyright (c) 1997 Greg Ward Larson|OF THIS SOFTWARE.|tif_luv-COPYRIGHT
tif_pixarlog.c|2|22|Copyright (c) 1996-1997 Sam Leffler|OF THIS SOFTWARE.|tif_pixarlog-COPYRIGHT
tif_lzma.c|2|21|Copyright (c) 2010, Andrey Kiselev|OF THIS SOFTWARE.|tif_lzma-COPYRIGHT
tif_webp.c|2|22|Copyright (c) 2018, Mapbox|OF THIS SOFTWARE.|tif_webp-COPYRIGHT
tif_zstd.c|2|22|Copyright (c) 2017, Planet Labs|OF THIS SOFTWARE.|tif_zstd-COPYRIGHT
tif_ojpeg.c|26|37|Copyright (c) Joris Van Damme|OF THIS SOFTWARE.|tif_ojpeg-COPYRIGHT
tif_lzw.c|2|23|Copyright (c) 1988-1997 Sam Leffler|OF THIS SOFTWARE.|tif_lzw-COPYRIGHT
EOF
grep -qF 'Copyright (c) 1996 Pixar' tif_pixarlog-COPYRIGHT \
  && grep -qF 'Copyright (c) 2022 Even Rouault' tif_lzw-COPYRIGHT \
  || { echo "zig-libtiff: the Pixar or the 2022 Even Rouault line is missing" >&2; exit 1; }

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
