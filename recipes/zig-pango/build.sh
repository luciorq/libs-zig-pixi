#!/usr/bin/env bash
# Pango's own meson build (D1), cross through zig-toolchain's meson cross
# file (slice2 D119), static only (D3), into the sub-prefix (D2) through
# DESTDIR and the neutral prefix /zig-libs/<dir> (the paths Pango compiles
# in: the note at the meson call). On zig-glib, zig-harfbuzz, zig-fribidi,
# zig-fontconfig, zig-freetype and zig-cairo from the host env; no
# subproject is built or downloaded (--wrap-mode=nofallback: the tarball's
# subprojects/fontconfig and the .wrap files are never used).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-pango: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-pango: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# macOS: a second cross file, merged over zig-toolchain's (as zig-glib's
# build.sh). meson.build reads host_machine.subsystem() on darwin
# (zig-toolchain's darwin .ini files set no subsystem or kernel) and, for
# 'macos', adds Objective-C (pango-view's Cocoa viewer, built only with
# CoreText): the C wrapper is the objc compiler. The CoreText probe fails
# without a macOS SDK (slice7 D172; patch 0001 makes the frameworks
# optional), so Pango builds the fontconfig/FreeType backend only (checked
# below).
cross=(--cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}")
case "${target_platform}" in
  osx-*)
    cat > _darwin.ini <<INI
[binaries]
objc = '${CC}'

[host_machine]
subsystem = 'macos'
kernel = 'xnu'
INI
    cross+=(--cross-file _darwin.ini) ;;
esac

# --prefix: the neutral /zig-libs/<dir> (as `zig-toolchain configure` and
# zig-glib), installed with DESTDIR. Pango compiles in SYSCONFDIR
# (<prefix>/etc) and LIBDIR (<prefix>/lib) only for the deprecated
# pango_get_sysconf_subdirectory() and pango_get_lib_subdirectory()
# (PANGO_SYSCONFDIR and PANGO_LIBDIR override them); nothing is loaded
# from there. Paths that exist on no machine, so no build path is
# compiled in.
# Every optional feature named: fontconfig and freetype enabled on every
# OS (meson.build defaults them off for Windows and macOS: 'auto' is
# disabled there), cairo enabled; introspection, docs, man pages, the test
# suite, examples, sysprof (tracing), libthai (Thai word breaking: not a
# zig-* library) and Xft (X11; r-zig builds R without X11) off. Windows
# always builds pangowin32 (DirectWrite, C++).
CFLAGS="-O2 ${CFLAGS:-}" \
meson setup _build . \
  "${cross[@]}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nofallback \
  -Ddefault_library=static \
  -Dfontconfig=enabled -Dfreetype=enabled -Dcairo=enabled \
  -Dintrospection=disabled -Ddocumentation=false -Dman-pages=false \
  -Dbuild-testsuite=false -Dbuild-examples=false \
  -Dsysprof=disabled -Dlibthai=disabled -Dxft=disabled

# what the probes chose (the build log keeps it) and the backends this
# package promises
cfg=_build/config.h
grep -E 'HAVE_(CAIRO|FREETYPE|CORE_TEXT|XFT|LIBTHAI|SYSPROF)|USE_HB_' "$cfg" || true
on="HAVE_CAIRO HAVE_FREETYPE HAVE_CAIRO_FREETYPE HAVE_CAIRO_PNG HAVE_CAIRO_PDF HAVE_CAIRO_PS"
off="HAVE_CORE_TEXT HAVE_CAIRO_QUARTZ HAVE_XFT HAVE_LIBTHAI HAVE_CAIRO_XLIB HAVE_SYSPROF"
case "${target_platform}" in
  win-*) on="$on HAVE_CAIRO_WIN32" ;;
  *) off="$off HAVE_CAIRO_WIN32" ;;
esac
for d in $on; do
  grep -Eq "^#define $d 1\$" "$cfg" || { echo "zig-pango: $d is not on" >&2; exit 1; }
done
for d in $off; do
  ! grep -Eq "^#define $d( |\$)" "$cfg" || { echo "zig-pango: $d is on" >&2; exit 1; }
done

ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"

z="${ZIG_LIBS_PREFIX}"
# Static only: no shared library. bin/ holds the target's pango-view,
# pango-list and pango-segmentation (programs for the target, not the
# build machine): removed, as the package has only the libraries.
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin"

# The .pc files: Requires.private (glib-2.0, gio-2.0, fribidi, cairo,
# fontconfig, freetype2, ...) and Libs.private (-lm; on Windows -lgdi32
# -ldwrite) move into Requires and Libs (close-pc). Only Pango's own files
# (pango*.pc): lib/pkgconfig also holds the host env's dependencies'.
# Windows, pangowin32.pc also gets -ladvapi32: pangowin32-fontmap.c reads
# the font substitutes from the registry (RegOpenKeyExW, RegGetValueW,
# RegEnumValueW, RegCloseKey) and meson's .pc does not name advapi32.
# No C++ runtime: pangowin32's DirectWrite font map is C++ but its object
# references no libc++ or C++ ABI symbol (no operator new, no exceptions,
# no typeinfo; llvm-nm -u over both Windows archives), so unlike
# zig-cairo's Windows cairo.pc, pangowin32.pc names no -lc++.
pcs=("$z"/lib/pkgconfig/pango*.pc)
for f in "${pcs[@]}"; do echo "== $(basename "$f") (meson's)"; cat "$f"; done
case "${target_platform}" in
  win-*)
    zig-toolchain close-pc --libs "-ladvapi32" "$z/lib/pkgconfig/pangowin32.pc"
    zig-toolchain close-pc $(printf '%s\n' "${pcs[@]}" | grep -v '/pangowin32\.pc$') ;;
  *) zig-toolchain close-pc "${pcs[@]}" ;;
esac
for f in "${pcs[@]}"; do echo "== $(basename "$f")"; cat "$f"; done

install -Dm644 COPYING "$z/licenses/pango/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
