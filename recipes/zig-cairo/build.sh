#!/usr/bin/env bash
# cairo's own meson build (D1), cross through zig-toolchain's meson cross
# file, static only (D3), into the sub-prefix (D2), with Rtools45's feature
# set for packages (slice5 D148, D149): font backends FreeType
# (zig-freetype), fontconfig (zig-fontconfig) and, on Windows only, Win32
# (GDI) and DirectWrite (C++, so the Windows libcairo.a needs zig's
# libc++); surfaces image, recording, PNG functions (zig-libpng), PDF, PS,
# script (zig-zlib), SVG, tee (Rtools45 ships cairo-tee.pc) and, on
# Windows, Win32. linux and macOS (slice7): the same portable set; no
# Win32/DirectWrite (Windows APIs), no Quartz on macOS (CoreGraphics and
# CoreText, Apple frameworks the cross build does not have, D172), no
# Xlib/XCB on linux (R's devices draw on image surfaces, r-zig builds R
# without X11). From build 4 (slice10 D319) also cairo-gobject (glib on,
# zig-glib): librsvg needs it; libcairo.a itself does not use glib. Off
# everywhere: xlib, xcb, quartz, lzo, spectre, symbol-lookup (bfd), tests, gtk-doc. The script interpreter library (util/cairo-script,
# built whenever zlib is on) is installed as upstream does, as in Rtools45.
# zig-toolchain's activation script set ZIG_LIBS_PREFIX,
# ZIG_TOOLCHAIN_MESON_CROSS, PKG_CONFIG_LIBDIR, CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-cairo: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-cairo: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# Every feature named, enabled or disabled, so a missing dependency fails
# here instead of quietly turning a backend off (meson's "auto").
# freetype and fontconfig default to off for Windows (meson.build's
# disable_auto_if), so they must be enabled by name.
# --wrap-mode=nofallback: no subproject (pixman, zlib, libpng, freetype2,
# fontconfig, expat wraps) is ever downloaded or built; a missing
# dependency fails here.
case "${target_platform}" in
  win-*) dwrite=enabled ;;
  *) dwrite=disabled ;;
esac
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nofallback \
  -Ddefault_library=static \
  -Dfreetype=enabled -Dfontconfig=enabled -Ddwrite="${dwrite}" \
  -Dpng=enabled -Dzlib=enabled -Dtee=enabled \
  -Dxlib=disabled -Dxcb=disabled -Dxlib-xcb=disabled -Dquartz=disabled \
  -Dglib=enabled -Dlzo=disabled -Dspectre=disabled -Dsymbol-lookup=disabled \
  -Dgtk2-utils=disabled -Dtests=disabled -Dgtk_doc=false
# the features as configured, in the build log, and the ones D149 needs
cat _build/src/cairo-features.h
on="CAIRO_HAS_IMAGE_SURFACE CAIRO_HAS_RECORDING_SURFACE CAIRO_HAS_PNG_FUNCTIONS
    CAIRO_HAS_PDF_SURFACE CAIRO_HAS_PS_SURFACE CAIRO_HAS_SVG_SURFACE
    CAIRO_HAS_SCRIPT_SURFACE CAIRO_HAS_TEE_SURFACE CAIRO_HAS_FT_FONT CAIRO_HAS_FC_FONT
    CAIRO_HAS_GOBJECT_FUNCTIONS"
off="CAIRO_HAS_XLIB_SURFACE CAIRO_HAS_XCB_SURFACE CAIRO_HAS_QUARTZ_SURFACE
     CAIRO_HAS_QUARTZ_FONT"
win="CAIRO_HAS_WIN32_SURFACE CAIRO_HAS_WIN32_FONT CAIRO_HAS_DWRITE_FONT"
case "${target_platform}" in
  win-*) on="$on $win" ;;
  *) off="$off $win" ;;
esac
for d in $on; do
  grep -Eq "^#define $d 1\$" _build/src/cairo-features.h \
    || { echo "zig-cairo: $d is not on" >&2; exit 1; }
done
for d in $off; do
  ! grep -Eq "^#define $d " _build/src/cairo-features.h \
    || { echo "zig-cairo: $d is on" >&2; exit 1; }
done
grep -E '^#define (HAVE_FT_|HAVE_FC|HAVE_IDWRITE|HAVE_ID2D1|HAVE_D2D1|CAIRO_HAS_PTHREAD|CAIRO_HAS_INTERPRETER|HAS_PIXMAN|ATOMIC_OP)' _build/config.h || true
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"

p="${ZIG_LIBS_PREFIX}"
# linux and macOS: meson also builds and installs cairo-trace (an
# LD_PRELOAD/DYLD_INSERT_LIBRARIES tracer: bin/cairo-trace, a shell
# script, and lib/cairo/libcairo-trace.a, libcairo-fdr.a, archives of
# would-be preload modules, useless statically and not built for
# Windows); the package has only the libraries, as on Windows.
rm -rf "$p/bin" "$p/lib/cairo"
ls -la "$p/lib"
# only cairo's own .pc files (the host prefix also holds the dependencies')
pcs=("$p"/lib/pkgconfig/cairo*.pc)
for f in "${pcs[@]}"; do echo "== $(basename "$f") (meson's)"; cat "$f"; done
# cairo.pc on Windows: meson's Libs has -lm and the Windows libraries
# meson.build names (gdi32 msimg32 dwrite d2d1 windowscodecs). Added here:
#   -lc++    the DirectWrite backend (cairo-dwrite-font.cpp) is C++: it
#            references the C++ ABI runtime (operator new[]/delete[],
#            __cxa_begin_catch, __gxx_personality_seh0, _Unwind_Resume,
#            std::terminate, __cxxabiv1 typeinfo vtables), which zig links
#            with its libc++ (no std::__1 symbol is used);
#   -lole32  CoInitializeEx, CoCreateInstance (DirectWrite and WIC
#            factories); meson links it into executables by default but
#            does not write it into the .pc;
#   -luser32 GetDC, ReleaseDC, FillRect, SystemParametersInfoA, ...
#            (win32 surface and font code), also a meson default library.
# linux and macOS: meson's .pc as it is (no C++, no system library
# beyond what meson.build names).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lole32 -luser32 -lc++" "$p/lib/pkgconfig/cairo.pc" ;;
  *) zig-toolchain close-pc "$p/lib/pkgconfig/cairo.pc" ;;
esac
zig-toolchain close-pc "$p"/lib/pkgconfig/cairo-*.pc
for f in "${pcs[@]}"; do echo "== $(basename "$f")"; cat "$f"; done
for f in COPYING COPYING-LGPL-2.1 COPYING-MPL-1.1; do
  install -Dm644 "$f" "$p/licenses/cairo/$f"
done
# the notices of the libcairo.a sources that carry only an MIT or HPND
# header, not cairo's LGPL-2.1/MPL-1.1 choice (slice13 D437); both ask for
# the notice in all copies or in the documentation: MIT, the glitter-paths
# scan converters (M Joonas Pihlaja, David Turner; cairo-tor-, cairo-tor22-
# and cairo-clip-tor-scan-converter.c, one text, lines 2-27), cairo-spans.c
# (M Joonas Pihlaja) and cairo-mono-scan-converter.c (Intel); HPND
# (sell variant), cairo-freelist.c (Joonas Pihlaja), cairo-pattern.c
# (David Reveman, Red Hat) and cairo-time.c (Netlabs, Mozilla, Red Hat,
# Andrea Canciani). A header notice is taken by its line range, and the
# build fails when the range does not start with the expected line, end
# with ' */' or name the expected holder.
notice() { # <file> <first line> <last line> <expected first line> <expected holder>
  [ "$(sed -n "${2}p" "$1")" = "$4" ] \
    || { echo "zig-cairo: $1 line $2 is not '$4'" >&2; exit 1; }
  [ "$(sed -n "${3}p" "$1")" = ' */' ] \
    || { echo "zig-cairo: $1 line $3 is not ' */'" >&2; exit 1; }
  sed -n "${2},${3}p" "$1" | grep -F "$5" >/dev/null \
    || { echo "zig-cairo: $1 lines $2-$3 do not name '$5'" >&2; exit 1; }
  sed -n "${2},${3}p" "$1"
}
mkdir -p _lic
notice src/cairo-tor-scan-converter.c 2 27 '/* glitter-paths - polygon scan converter' 'David Turner' > _lic/cairo-tor-scan-converter.c-NOTICE
for f in src/cairo-tor22-scan-converter.c src/cairo-clip-tor-scan-converter.c; do
  sed -n '2,27p' "$f" | cmp -s - _lic/cairo-tor-scan-converter.c-NOTICE \
    || { echo "zig-cairo: $f lines 2-27 differ from cairo-tor-scan-converter.c's notice" >&2; exit 1; }
done
notice src/cairo-spans.c 2 26 '/* cairo - a vector graphics library with display and print output' 'M Joonas Pihlaja' > _lic/cairo-spans.c-NOTICE
notice src/cairo-mono-scan-converter.c 2 25 '/*' 'Intel Corporation' > _lic/cairo-mono-scan-converter.c-NOTICE
notice src/cairo-freelist.c 1 21 '/*' 'Joonas Pihlaja' > _lic/cairo-freelist.c-NOTICE
notice src/cairo-pattern.c 2 29 '/* cairo - a vector graphics library with display and print output' 'David Reveman' > _lic/cairo-pattern.c-NOTICE
notice src/cairo-time.c 1 31 '/* cairo - a vector graphics library with display and print output' 'Netlabs' > _lic/cairo-time.c-NOTICE
for f in cairo-tor-scan-converter.c cairo-spans.c cairo-mono-scan-converter.c \
    cairo-freelist.c cairo-pattern.c cairo-time.c; do
  install -Dm644 "_lic/${f}-NOTICE" "$p/licenses/cairo/${f}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
