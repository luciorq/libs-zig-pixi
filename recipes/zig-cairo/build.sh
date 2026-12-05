#!/usr/bin/env bash
# cairo's own meson build (D1), cross through zig-toolchain's meson cross
# file, static only (D3), into the sub-prefix (D2), with Rtools45's feature
# set for packages (slice5 D148, D149): font backends FreeType
# (zig-freetype), fontconfig (zig-fontconfig), Win32 (GDI) and DirectWrite
# (C++, so libcairo.a needs zig's libc++); surfaces image, recording, PNG
# functions (zig-libpng), PDF, PS, script (zig-zlib), SVG, Win32 and tee
# (Rtools45 ships cairo-tee.pc). Off: xlib, xcb, quartz, glib
# (cairo-gobject: no glib in zig-libs), lzo, spectre, symbol-lookup (bfd),
# tests, gtk-doc. The script interpreter library (util/cairo-script,
# built whenever zlib is on) is installed as upstream does, as in Rtools45.
# zig-toolchain's activation script set ZIG_LIBS_PREFIX,
# ZIG_TOOLCHAIN_MESON_CROSS, PKG_CONFIG_LIBDIR, CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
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
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nofallback \
  -Ddefault_library=static \
  -Dfreetype=enabled -Dfontconfig=enabled -Ddwrite=enabled \
  -Dpng=enabled -Dzlib=enabled -Dtee=enabled \
  -Dxlib=disabled -Dxcb=disabled -Dxlib-xcb=disabled -Dquartz=disabled \
  -Dglib=disabled -Dlzo=disabled -Dspectre=disabled -Dsymbol-lookup=disabled \
  -Dgtk2-utils=disabled -Dtests=disabled -Dgtk_doc=false
# the features as configured, in the build log, and the ones D149 needs
cat _build/src/cairo-features.h
for d in CAIRO_HAS_IMAGE_SURFACE CAIRO_HAS_RECORDING_SURFACE CAIRO_HAS_PNG_FUNCTIONS \
         CAIRO_HAS_PDF_SURFACE CAIRO_HAS_PS_SURFACE CAIRO_HAS_SVG_SURFACE \
         CAIRO_HAS_SCRIPT_SURFACE CAIRO_HAS_TEE_SURFACE CAIRO_HAS_WIN32_SURFACE \
         CAIRO_HAS_WIN32_FONT CAIRO_HAS_DWRITE_FONT CAIRO_HAS_FT_FONT CAIRO_HAS_FC_FONT; do
  grep -Eq "^#define $d 1\$" _build/src/cairo-features.h \
    || { echo "zig-cairo: $d is not on" >&2; exit 1; }
done
for d in CAIRO_HAS_XLIB_SURFACE CAIRO_HAS_XCB_SURFACE CAIRO_HAS_QUARTZ_SURFACE CAIRO_HAS_GOBJECT_FUNCTIONS; do
  ! grep -Eq "^#define $d " _build/src/cairo-features.h \
    || { echo "zig-cairo: $d is on" >&2; exit 1; }
done
grep -E '^#define (HAVE_FT_|HAVE_FC|HAVE_IDWRITE|HAVE_ID2D1|HAVE_D2D1|CAIRO_HAS_PTHREAD|CAIRO_HAS_INTERPRETER|HAS_PIXMAN|ATOMIC_OP)' _build/config.h || true
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${PREFIX}/Library"

p="${ZIG_LIBS_PREFIX}"
ls -la "$p/lib"
# only cairo's own .pc files (the host prefix also holds the dependencies')
pcs=("$p"/lib/pkgconfig/cairo*.pc)
for f in "${pcs[@]}"; do echo "== $(basename "$f") (meson's)"; cat "$f"; done
# cairo.pc: meson's Libs has -lm and the Windows libraries meson.build
# names (gdi32 msimg32 dwrite d2d1 windowscodecs). Added here:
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
zig-toolchain close-pc --libs "-lole32 -luser32 -lc++" "$p/lib/pkgconfig/cairo.pc"
zig-toolchain close-pc "$p"/lib/pkgconfig/cairo-*.pc
for f in "${pcs[@]}"; do echo "== $(basename "$f")"; cat "$f"; done
for f in COPYING COPYING-LGPL-2.1 COPYING-MPL-1.1; do
  install -Dm644 "$f" "$p/licenses/cairo/$f"
done
