#!/usr/bin/env bash
# libheif's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), on zig-libde265, zig-x265 and zig-aom from the host env.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC,
# CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libheif: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libheif: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The library with its codecs built in (WITH_<codec>_PLUGIN off, no
# plugin loading): HEVC decode (libde265), HEVC encode (x265), AV1 decode
# and encode (aom). Every other codec off (x264, OpenH264, dav1d, rav1e,
# SVT, kvazaar, uvg266, vvdec/vvenc, JPEG, OpenJPEG, OpenJPH, FFmpeg),
# no libsharpyuv, no uncompressed codec, no examples, gdk-pixbuf loader,
# tests, docs or fuzzers. The static defines: static-defines.cmake.
# PLUGIN_DIRECTORY empty: its default, ${CMAKE_INSTALL_FULL_LIBDIR}/libheif,
# goes into heif_version.h (LIBHEIF_PLUGIN_DIRECTORY) as the build's
# absolute host prefix, unused without plugin loading (slice11 S11-F6).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_PROJECT_INCLUDE="$RECIPE_DIR/static-defines.cmake" \
  -DBUILD_SHARED_LIBS=OFF \
  -DENABLE_PLUGIN_LOADING=OFF -DPLUGIN_DIRECTORY= \
  -DWITH_LIBDE265=ON -DWITH_LIBDE265_PLUGIN=OFF \
  -DWITH_X265=ON -DWITH_X265_PLUGIN=OFF \
  -DWITH_AOM_DECODER=ON -DWITH_AOM_DECODER_PLUGIN=OFF \
  -DWITH_AOM_ENCODER=ON -DWITH_AOM_ENCODER_PLUGIN=OFF \
  -DWITH_X264=OFF -DWITH_OpenH264_DECODER=OFF -DWITH_OpenH264_ENCODER=OFF \
  -DWITH_DAV1D=OFF -DWITH_RAV1E=OFF -DWITH_SvtEnc=OFF -DWITH_KVAZAAR=OFF \
  -DWITH_UVG266=OFF -DWITH_VVDEC=OFF -DWITH_VVENC=OFF \
  -DWITH_JPEG_DECODER=OFF -DWITH_JPEG_ENCODER=OFF \
  -DWITH_OpenJPEG_DECODER=OFF -DWITH_OpenJPEG_ENCODER=OFF \
  -DWITH_OPENJPH_DECODER=OFF -DWITH_OPENJPH_ENCODER=OFF \
  -DWITH_FFMPEG_DECODER=OFF \
  -DWITH_LIBSHARPYUV=OFF -DWITH_UNCOMPRESSED_CODEC=OFF \
  -DWITH_EXAMPLES=OFF -DWITH_EXAMPLE_HEIF_THUMB=OFF -DWITH_EXAMPLE_HEIF_VIEW=OFF \
  -DWITH_GDK_PIXBUF=OFF -DBUILD_TESTING=OFF -DBUILD_DOCUMENTATION=OFF \
  -DBUILD_DEVELOPMENT_TOOLS=OFF -DWITH_FUZZERS=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share" "$z/lib/libheif"

# lib/cmake/libheif/libheif-config.cmake (the export set) links
# libx265.a and libde265.a by the absolute paths FindX265 and
# FindLIBDE265 found in the host env (slice11 S11-F6); zig-x265 and
# zig-libde265 install into the same sub-prefix, so ${_IMPORT_PREFIX}/lib
# names them in any env. AOM::aom stays (zig-aom's lib/cmake/AOM).
sed -i "s|${z}/lib/|\${_IMPORT_PREFIX}/lib/|g" "$z/lib/cmake/libheif/libheif-config.cmake"
grep -q 'INTERFACE_LINK_LIBRARIES "${_IMPORT_PREFIX}/lib/libx265.a;${_IMPORT_PREFIX}/lib/libde265.a;' "$z/lib/cmake/libheif/libheif-config.cmake" \
  || { echo "zig-libheif: libheif-config.cmake does not link the codecs from \${_IMPORT_PREFIX}" >&2; grep INTERFACE_LINK_LIBRARIES "$z/lib/cmake/libheif/libheif-config.cmake" >&2; exit 1; }
# no absolute build path in libheif's headers or CMake files
[ -d "$z/include/libheif" ] && [ -d "$z/lib/cmake/libheif" ] || { echo "zig-libheif: include/libheif or lib/cmake/libheif missing" >&2; exit 1; }
if grep -rl "${PREFIX}\|${BUILD_PREFIX}\|${SRC_DIR}" "$z/include/libheif" "$z/lib/cmake/libheif"; then
  echo "zig-libheif: absolute build path in include/libheif or lib/cmake/libheif" >&2; exit 1
fi
grep -q '^#define LIBHEIF_PLUGIN_DIRECTORY ""$' "$z/include/libheif/heif_version.h" \
  || { echo "zig-libheif: LIBHEIF_PLUGIN_DIRECTORY is not empty" >&2; grep PLUGIN "$z/include/libheif/heif_version.h" >&2; exit 1; }

# heif_export.h needs LIBHEIF_STATIC_BUILD on Windows; upstream's .pc has
# it in Cflags.private, which pkg-config reads only with --static. A
# static-only package: into Cflags (as zig-libde265's, slice9 S9-F2).
# Requires.private names libde265, x265 and aom; closed, relocatable.
pc="$z/lib/pkgconfig/libheif.pc"
sed -i -e '/^Cflags.private:/d' -e 's|^Cflags: .*|& -DLIBHEIF_STATIC_BUILD|' "$pc"
grep -q '^Cflags: .*-DLIBHEIF_STATIC_BUILD' "$pc" || { echo "zig-libheif: no LIBHEIF_STATIC_BUILD in $pc" >&2; cat "$pc" >&2; exit 1; }
for m in libde265 x265 aom; do
  grep -q "^Requires.private:.*\b$m\b" "$pc" || { echo "zig-libheif: $m not in Requires.private" >&2; cat "$pc" >&2; exit 1; }
done
zig-toolchain close-pc "$pc"
install -Dm644 COPYING "$z/licenses/libheif/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
