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
# the notices of third-party code in libpango-1.0.a (slice13 D437):
# Chromium/Blink's emoji presentation scanner (Google LLC, Apache-2.0;
# emoji_presentation_scanner.c, which pango-emoji.c includes, lines 2-15)
# with the Apache-2.0 text, which the pango tarball does not carry:
# zig-glib's copy (LICENSES/Apache-2.0.txt) from the host prefix; the
# Chromium symbols_iterator.cc/utf16_ragel_iterator.h attribution in
# pango-emoji.c (The Chromium Authors, BSD-style; lines 21-45); ICU's
# usc_impl.c script iterator in pango-script.c (IBM, ICU's X11-style
# licence; lines 21-54); Tk's parse_color and find_color in pango-color.c
# (the Regents of the University of California, Sun Microsystems; the Tcl/Tk
# licence, which asks for the notice verbatim in any distribution; lines
# 105-147). A header notice is taken by its line range, and the build
# fails when the range does not start and end with the expected lines or
# lacks the expected holder.
notice() { # <file> <first line> <last line> <expected first line> <expected last line> <expected holder>
  [ "$(sed -n "${2}p" "$1")" = "$4" ] \
    || { echo "zig-pango: $1 line $2 is not '$4'" >&2; exit 1; }
  [ "$(sed -n "${3}p" "$1")" = "$5" ] \
    || { echo "zig-pango: $1 line $3 is not '$5'" >&2; exit 1; }
  sed -n "${2},${3}p" "$1" | grep -F "$6" >/dev/null \
    || { echo "zig-pango: $1 lines $2-$3 do not name '$6'" >&2; exit 1; }
  sed -n "${2},${3}p" "$1"
}
mkdir -p _lic
notice pango/emoji_presentation_scanner.c 2 15 '/* Copyright 2019 Google LLC' '*/' \
  'Licensed under the Apache License, Version 2.0' > _lic/emoji_presentation_scanner-NOTICE
notice pango/pango-emoji.c 21 45 " * Implementation of pango_emoji_iter is based on Chromium's Ragel-based" \
  ' * // found in the LICENSE file.' 'Copyright 2015 The Chromium Authors' > _lic/pango-emoji.c-Chromium-NOTICE
notice pango/pango-script.c 21 54 ' * Implementation of pango_script_iter is derived from ICU:' ' */' \
  'International Business Machines' > _lic/pango-script.c-ICU-NOTICE
notice pango/pango-color.c 105 147 '/* The following 2 routines (parse_color, find_color) come from Tk, via the Win32' ' */' \
  'Regents of the University of' > _lic/pango-color.c-Tk-NOTICE
for f in emoji_presentation_scanner pango-emoji.c-Chromium pango-script.c-ICU pango-color.c-Tk; do
  install -Dm644 "_lic/${f}-NOTICE" "$z/licenses/pango/${f}-NOTICE"
done
grep -q '^ *Apache License$' "$z/licenses/glib/LICENSES/Apache-2.0.txt" \
  || { echo "zig-pango: no Apache-2.0 text at $z/licenses/glib/LICENSES/Apache-2.0.txt (zig-glib)" >&2; exit 1; }
install -Dm644 "$z/licenses/glib/LICENSES/Apache-2.0.txt" "$z/licenses/pango/Apache-2.0.txt"
# the "LICENSE file" pango-emoji.c's Chromium attribution points to
# (slice13 D437): Chromium's BSD-3-Clause text, "Copyright 2015 The
# Chromium Authors", which the pango tarball does not carry. The recipe's
# chromium-LICENSE is lines 4-30 of libpsl-0.23.3/src/LICENSE.chromium
# (verbatim, without libpsl's preface naming its own files; sha256
# 845022e0c1db1abb41a6ba4cd3c4b674ec290f3359d9d3c78ae558d4c0ed9308) from
# https://github.com/rockdaboot/libpsl/releases/download/0.23.3/libpsl-0.23.3.tar.gz
# (sha256 93941f85a1e7bd593fa94f299233cb5dfc91cd144fd9a78a6ceb75001c5b03be,
# zig-libpsl's source)
install -Dm644 "${RECIPE_DIR}/chromium-LICENSE" "$z/licenses/pango/pango-emoji.c-Chromium-LICENSE"
# Unicode License V3 (slice13 D437, D441): libpango-1.0.a
# compiles in tables generated from Unicode Character Database files:
# pango/pango-break-table.h in break.c (gen-break-table.py, Unicode
# 17.0.0: SentenceBreakProperty, IndicSyllabicCategory, EastAsianWidth,
# DerivedCoreProperties), pango-emoji-table.h in pango-emoji.c
# (gen-emoji-table.py, emoji-data.txt 17.0) and itemize.c's upright table
# (gen-vertical-orientation-U-table.py, VerticalOrientation.txt 11.0.0).
# The tarball carries only the UCD files' copyright lines and
# terms-of-use pointers, in those headers, no Unicode licence text; the
# recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3" section of
# ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/pango/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
