#!/usr/bin/env bash
# ImageMagick 6's autotools build (D1; zig-toolchain configure: --host,
# the sub-prefix, static only), into the sub-prefix (D2), on the zig-*
# delegates from the host env (pkg-config). zig-toolchain's activation
# script set ZIG_LIBS_PREFIX, ZIG_LIBS_DESTDIR, CC, CXX, PKG_CONFIG_LIBDIR.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-imagemagick: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-imagemagick: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The delegates (slice9 D278; from build 1 also librsvg, slice10 D321: the
# SVG coder renders through librsvg and cairo, CAIRO_DELEGATE, which
# configure sets with RSVG and which keeps svg.c off gdk-pixbuf), each a
# zig-* pkg-config module; configure
# finds every one with PKG_CHECK_MODULES. The rest is off: nothing that
# needs an external program, X11, Perl, a library libs does not build, or
# a font directory of the build host (configure probes /usr/share/fonts
# and friends unless told; type.xml is checked below).
# Q16 without HDRI (slice9 D277); no OpenMP (slice9 D279); no modules
# (every coder linked in, no dlopen at run time); zero-configuration (the
# XML configuration compiled into MagickCore, no path read at run time,
# CONTRACT section 2).
delegates=(zlib bzip2 liblzma libzstd libpng libjpeg libtiff-4 libwebp libwebpmux libwebpdemux
  libopenjp2 lcms2 freetype2 fontconfig pangocairo pango libxml-2.0 fftw3 libheif libraw_r
  librsvg-2.0)
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS:-}" CXXFLAGS="-O2 ${CXXFLAGS:-}" zig-toolchain configure ../configure \
  --with-quantum-depth=16 --disable-hdri --disable-openmp --disable-opencl \
  --without-modules --enable-zero-configuration --disable-docs --disable-installed \
  --without-x --without-perl --with-magick-plus-plus \
  --with-zlib --with-bzlib --with-lzma --with-zstd --with-png --with-jpeg --with-tiff \
  --with-webp --with-openjp2 --with-lcms --with-freetype --with-fontconfig --with-pango \
  --with-xml --with-fftw --with-heic --with-raw --with-rsvg \
  --without-autotrace --without-djvu --without-dps --without-flif --without-fpx \
  --without-gslib --without-gvc --without-jbig --without-lqr --without-openexr \
  --without-raqm --without-wmf --without-jemalloc --without-tcmalloc \
  --without-umem --without-mtmalloc --without-dmalloc
cd ..

# configure drops a delegate quietly when its probe fails: every one must
# be in the generated configuration header
cfg=_build/config/config.h
for d in ZLIB BZLIB LZMA ZSTD PNG JPEG TIFF WEBP WEBPMUX LIBOPENJP2 LCMS FREETYPE FONTCONFIG \
         PANGO PANGOCAIRO XML FFTW HEIC RAW_R RSVG CAIRO; do
  grep -Eq "^#define ${d}_DELEGATE 1" "$cfg" || { echo "zig-imagemagick: ${d}_DELEGATE not set by configure" >&2; grep -E '_DELEGATE' "$cfg" >&2; exit 1; }
done
for d in X11 OPENMP JEMALLOC LQR DJVU OPENEXR GS WMF; do
  if grep -Eq "^#define ${d}_DELEGATE 1" "$cfg"; then echo "zig-imagemagick: ${d}_DELEGATE set, expected off" >&2; exit 1; fi
done
if grep -Eq '^#define BUILD_MODULES 1' "$cfg"; then echo "zig-imagemagick: modules on" >&2; exit 1; fi
grep -Eq '^#define ZERO_CONFIGURATION_SUPPORT 1' "$cfg" || { echo "zig-imagemagick: zero-configuration off" >&2; exit 1; }
# no font directory of the build host in the compiled-in type.xml
if grep -q '<include' _build/config/type.xml; then echo "zig-imagemagick: type.xml includes a host font map" >&2; cat _build/config/type.xml >&2; exit 1; fi

cd _build
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.la "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share" "$z/etc" "$z"/lib/ImageMagick-*

# The closure for a plain `pkg-config --libs` (static only; pkgtest2 and
# R's magick read Libs and Requires, not Libs.private). ImageMagick's .pc
# files put the delegates in Libs.private as -l words, without their own
# dependencies; libs' zig-* modules carry those. So: MagickCore (and its
# ImageMagick alias) Requires the delegate modules and keeps in Libs only
# its own library and the system libraries of Libs.private (an -l word
# with no lib<name>.a in the sub-prefix, where the host env's zig-*
# delegates are: -lm, -lpthread, Windows' -lgdi32, ...); Magick++
# (and ImageMagick++) adds libc++ (slice7 D170). Cflags keep their -D
# words only (MAGICKCORE_QUANTUM_DEPTH, MAGICKCORE_HDRI_ENABLE; Windows
# -D_LIB -D_MT, the static API), not configure's own -I words. Neutral
# prefix (configure wrote /zig-libs/<dir>), then close-pc makes them
# relocatable.
# Windows: magick/url.c calls URLDownloadToFileA (urlmon), which
# configure leaves out of the link
case "${target_platform}" in
  win-*) winlibs=" -lurlmon" ;;
  *) winlibs= ;;
esac
pcdir="$z/lib/pkgconfig"
for pc in "$pcdir"/*.pc; do
  cflags=$(sed -n 's/^Cflags://p' "$pc")
  defs=$(for w in $cflags; do case "$w" in -D*) printf ' %s' "$w" ;; esac; done)
  case "$cflags" in *-fopenmp*) echo "zig-imagemagick: OpenMP in $pc" >&2; exit 1 ;; esac
  sys=
  for w in $(sed -n 's/^Libs.private://p' "$pc"); do
    case "$w" in
      -lMagick*|'-l${libname}'|-L*) ;;
      -lstdc++|-lgomp|-lomp|-fopenmp) echo "zig-imagemagick: $w in $pc" >&2; exit 1 ;;
      -l*) [ -e "$z/lib/lib${w#-l}.a" ] || case "$sys " in *" $w "*) ;; *) sys="$sys $w" ;; esac ;;
    esac
  done
  sed -i -e '/^Libs.private:/d' -e "s|^Cflags:.*|Cflags: -I\${includearchdir} -I\${includedir}${defs}|" "$pc"
  case "$(basename "$pc")" in
    MagickCore*.pc|ImageMagick.pc|ImageMagick-6*.pc)
      sed -i -e "s|^Libs: .*|Libs: -L\${libdir} -l\${libname}${sys}${winlibs}|" "$pc"
      if grep -q '^Requires:' "$pc"; then sed -i "s|^Requires:.*|& ${delegates[*]}|" "$pc"
      else sed -i "/^Libs: /i Requires: ${delegates[*]}" "$pc"; fi ;;
    Magick++*.pc|ImageMagick++*.pc)
      sed -i -e "s|^Libs: .*|Libs: -L\${libdir} -l\${libname} -lc++|" "$pc" ;;
  esac
  if grep -q 'stdc++' "$pc"; then echo "zig-imagemagick: libstdc++ in $pc" >&2; cat "$pc" >&2; exit 1; fi
  zig-toolchain close-pc "$pc"
done
for f in LICENSE NOTICE; do install -Dm644 "$f" "$z/licenses/imagemagick/$f"; done
# coders/mat.c and coders/cut.c (Jaroslav Fojtik; an MIT-style grant
# naming ImageMagick Studio, which NOTICE does not reproduce; slice13 D437)
# are compiled into libMagickCore-6.Q16.a. Their notice exists only in
# each file's header: lines 14-40, the author and the permission notice;
# the build fails if the lines are not those.
for c in mat cut; do
  f="coders/$c.c"
  sed -n 14p "$f" | grep -qF 'Software Design' \
    && sed -n 15p "$f" | grep -qF 'Jaroslav Fojtik' \
    && sed -n 40p "$f" | grep -qF 'ImageMagick Studio.' \
    || { echo "zig-imagemagick: $f lines 14-40 are not the expected notice" >&2; exit 1; }
  sed -n '14,40p' "$f" > "$c-LICENSE"
  install -Dm644 "$c-LICENSE" "$z/licenses/imagemagick/$c-LICENSE"
done
# Magick++ (--with-magick-plus-plus, libMagick++-6.Q16.a) is Bob
# Friesenhahn's, under its own MIT-style licence in Magick++/LICENSE,
# which asks for its copyright notice in all copies and which neither
# LICENSE nor NOTICE carries (slice13 D437); installed whole, and the
# build fails if its copyright line (2) and last line (23) are not those.
f=Magick++/LICENSE
sed -n 2p "$f" | grep -qF 'Copyright 1999 - 2002 Bob Friesenhahn' \
  && sed -n 23p "$f" | grep -qF 'with Magick++ or the use or other dealings in Magick++.' \
  || { echo "zig-imagemagick: $f is not the expected Magick++ licence" >&2; exit 1; }
install -Dm644 "$f" "$z/licenses/imagemagick/Magick++-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
