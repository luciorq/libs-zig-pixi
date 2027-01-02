#!/usr/bin/env bash
# GLib's own meson build (D1), cross through zig-toolchain's meson cross
# file (slice2 D119), static only (D3), into the sub-prefix (D2) through
# DESTDIR and the neutral prefix /zig-libs/<dir> (the paths GLib compiles
# in: build.sh's note at the meson call). On zig-zlib, zig-libffi and
# zig-pcre2 from the host env; no download during the build (the
# subprojects come as recipe sources).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-glib: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-glib: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# macOS: a second cross file, merged over zig-toolchain's. meson.build
# requires host_machine.subsystem() for darwin ('macos'; zig-toolchain's
# darwin .ini files set no subsystem or kernel) and an Objective-C
# compiler (add_languages 'objc') for its Carbon and Cocoa probes; the
# cross file names none, so the C wrapper is the objc compiler (zig cc
# compiles .m). Both probes fail without a macOS SDK (no Carbon/Cocoa
# headers in zig; slice7 D172), so GLib builds its portable code paths
# (checked after the build).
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
    cross+=(--cross-file _darwin.ini)
    # iconv: GNU libiconv from zig-libiconv (recipe.yaml says why).
    # meson's iconv dependency (builtin, then system: iconv.h and
    # find_library('iconv')) finds it through these flags; its iconv.h
    # (libiconv_* names) comes before zig's darwin iconv.h. glib-2.0.pc
    # then names -liconv.
    # arpa/nameser.h, resolv.h, fstab.h and sys/xattr.h: zig's darwin
    # headers have none (libSystem has the functions they declare);
    # darwin-include/ has build-time shims (their headers say what), after
    # every other include dir. Not installed: gio/gnetworking.h (a public
    # header that includes the first two) needs an SDK on macOS.
    CFLAGS="-I${ZIG_LIBS_PREFIX}/include -idirafter ${RECIPE_DIR}/darwin-include ${CFLAGS}"
    LDFLAGS="-L${ZIG_LIBS_PREFIX}/lib ${LDFLAGS:-}"
    export LDFLAGS ;;
esac

# --prefix: the neutral /zig-libs/<dir> (as `zig-toolchain configure`),
# installed with DESTDIR. GLib compiles in GLIB_LOCALE_DIR
# (<prefix>/share/locale), GIO_MODULE_DIR (<prefix>/lib/gio/modules),
# the charset.alias dir (<prefix>/lib), GIO_LAUNCH_DESKTOP
# (<prefix>/libexec) and GLIB_LOCALSTATEDIR (<prefix>/var): paths that
# exist on no machine, so no build path is compiled in and no system GIO
# module (built against a shared GLib) is ever loaded; GIO_MODULE_DIR
# still overrides. GLIB_RUNSTATEDIR stays GLib's /run (the D-Bus system
# bus socket).
# --wrap-mode=nodownload: subprojects/gvdb is in the tarball and
# subprojects/proxy-libintl-0.5 a recipe source; a missing dependency
# fails instead of downloading.
# Features: no tests, docs, man pages, introspection data, translations
# (nls: no .mo files), tracing (dtrace, systemtap, sysprof), SELinux,
# libmount (linux; GIO's mount monitor reads /proc/self/mountinfo
# instead) or libelf (gresource's ELF reading); glib_debug off (no
# G_ENABLE_DEBUG; assertions and checks stay, GLib's distro advice,
# docs/macros.md).
CFLAGS="-O2 ${CFLAGS}" \
meson setup _build . \
  "${cross[@]}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nodownload \
  -Ddefault_library=static \
  -Dtests=false -Dinstalled_tests=false \
  -Ddocumentation=false -Dman-pages=disabled -Dintrospection=disabled \
  -Dnls=disabled \
  -Ddtrace=disabled -Dsystemtap=disabled -Dsysprof=disabled \
  -Dselinux=disabled -Dlibmount=disabled -Dlibelf=disabled \
  -Dglib_debug=disabled
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"

z="${ZIG_LIBS_PREFIX}"
cfg=_build/config.h
# what the probes chose (the build log keeps it)
grep -E 'HAVE_(COCOA|CARBON|LIBMOUNT|SELINUX|XATTR|BIND_TEXTDOMAIN)|USE_LIBICONV|ENABLE_NLS' "$cfg" || true
case "${target_platform}" in
  osx-*)
    if grep -qE '^#define HAVE_(COCOA|CARBON)' "$cfg"; then
      echo "zig-glib: Cocoa or Carbon found on macOS (no SDK expected, D172)" >&2; exit 1
    fi ;;
esac
case "${target_platform}" in
  linux-*|osx-*)
    grep -q '^#define HAVE_XATTR 1' "$cfg" \
      || { echo "zig-glib: no xattr support on ${target_platform}" >&2; exit 1; } ;;
esac

# Static only: no shared library. bin/ holds the target's GIO tools
# (gio, gdbus, gresource, gsettings, glib-compile-*: programs for the
# target, not the build machine) and the Python scripts; only
# glib-mkenums and glib-genmarshal stay (pure Python, run on the build
# machine by a consumer's meson: pango's gnome.mkenums), with
# share/glib-2.0's codegen, gdb, gettext, schemas and valgrind data, the
# m4 macros and bash completions gone; libexec/ (gio-launch-desktop) and
# the empty lib/gio/modules go.
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
find "$z/bin" -mindepth 1 -maxdepth 1 ! -name glib-mkenums ! -name glib-genmarshal -exec rm -rf {} +
rm -rf "$z/libexec" "$z/share" "$z/lib/gio"
for s in glib-mkenums glib-genmarshal; do
  head -1 "$z/bin/$s" | grep -qx '#!/usr/bin/env python3' \
    || { echo "zig-glib: bin/$s is not a python3 script" >&2; exit 1; }
done

# The .pc files: GLib's glibconfig.h defines GLIB_STATIC_COMPILATION (and
# GOBJECT_, GIO_, GMODULE_, GI_) for a static build, so GLib's headers
# need no -D in Cflags on Windows. G_INTL_STATIC_COMPILATION (without it
# proxy-libintl's libintl.h declares the API dllimport on Windows) left
# glibconfig.h in 2.90 (GLib !5182); meson writes it into Cflags where
# proxy-libintl is used (macOS and Windows; the package test requires
# it there). Libs.private (Windows system
# libraries, -pthread, -lintl of proxy-libintl on macOS and Windows) and
# Requires.private (zlib, libffi, libpcre2-8) move into Libs and Requires
# (close-pc); the variables glib_mkenums etc. stay ${bindir}-relative.
# Only GLib's own files (g*.pc): lib/pkgconfig also holds the host env's
# zlib.pc, libffi.pc and libpcre2-*.pc.
grep -q '^#define GLIB_STATIC_COMPILATION 1' "$z/lib/glib-2.0/include/glibconfig.h" \
  || { echo "zig-glib: glibconfig.h lacks GLIB_STATIC_COMPILATION" >&2; exit 1; }
zig-toolchain close-pc "$z"/lib/pkgconfig/g*.pc
ls "$z"/lib "$z"/lib/pkgconfig
for f in "$z"/lib/pkgconfig/g*.pc; do echo "== $f"; cat "$f"; done

# COPYING is a symlink to LICENSES/LGPL-2.1-or-later.txt (install copies
# the file); LICENSES/ holds the other licences of single source files
# (xdgmime AFL-2.0, libcharset, gnulib, ...)
install -Dm644 COPYING "$z/licenses/glib/COPYING"
cp -R LICENSES "$z/licenses/glib/LICENSES"
case "${target_platform}" in
  osx-*|win-*)
    install -Dm644 subprojects/proxy-libintl-0.5/COPYING "$z/licenses/glib/proxy-libintl/COPYING" ;;
esac
# (slice13 D437) .reuse/dep5: the only record of the copyright and licence
# of the files that carry no header, the CMPH copylib in
# libgirepository-2.0.a ("CMPH contributors", LGPL-2.1-only or MPL-1.1)
# and the gnulib and libcharset attributions in libglib-2.0.a (the texts
# are in LICENSES/); on linux and macOS, the xdg-user-dir-lookup code
# (Red Hat 2007, MIT) that gutils.c includes from gutilsprivate.c in its
# non-Windows branch, its header comment (lines 1-24; LICENSES/MIT.txt
# has only the placeholder holder line). The build fails when that range
# does not start with the expected line, end with ' */' or name Red Hat.
install -Dm644 .reuse/dep5 "$z/licenses/glib/reuse-dep5"
case "${target_platform}" in
  win-*) ;;
  *)
    [ "$(sed -n '1p' glib/gutilsprivate.c)" = '/* adapted from xdg-user-dir-lookup.c' ] \
      && [ "$(sed -n '24p' glib/gutilsprivate.c)" = ' */' ] \
      && sed -n '1,24p' glib/gutilsprivate.c | grep -F 'Copyright (C) 2007 Red Hat Inc.' >/dev/null \
      || { echo "zig-glib: glib/gutilsprivate.c lines 1-24 are not the expected notice" >&2; exit 1; }
    mkdir -p _lic
    sed -n '1,24p' glib/gutilsprivate.c > _lic/gutilsprivate.c-NOTICE
    install -Dm644 _lic/gutilsprivate.c-NOTICE "$z/licenses/glib/gutilsprivate.c-NOTICE" ;;
esac
# (slice13 D437) Valgrind's client-request header glib/valgrind.h
# (Julian Seward 2000-2017, a BSD-style licence for that one file, the
# terms of bzip2-1.0.6): gvalgrind.h includes it where _MSC_VER is not
# defined, so on every target here in ghash.c, gerror.c, grcbox.c and
# gutf8.c (libglib-2.0.a) and gclosure.c, gtype.c and gatomicarray.c
# (libgobject-2.0.a). Neither LICENSES/ nor .reuse/dep5 holds it; its
# header comment (lines 1-56) ships. The GPL the comment mentions is the
# rest of Valgrind, which is not here. The build fails when that range
# does not start with the expected line, end with '*/' or name Julian
# Seward.
[ "$(sed -n '1p' glib/valgrind.h)" = '/* -*- c -*-' ] \
  && [ "$(sed -n '56p' glib/valgrind.h)" = '*/' ] \
  && sed -n '1,56p' glib/valgrind.h | grep -F 'Copyright (C) 2000-2017 Julian Seward.' >/dev/null \
  || { echo "zig-glib: glib/valgrind.h lines 1-56 are not the expected notice" >&2; exit 1; }
mkdir -p _lic
sed -n '1,56p' glib/valgrind.h > _lic/valgrind.h-NOTICE
install -Dm644 _lic/valgrind.h-NOTICE "$z/licenses/glib/valgrind.h-NOTICE"
# Unicode License V3 (slice13 D437, D441): libglib-2.0.a compiles
# in the tables gen-unicode-tables.pl generates from Unicode Character
# Database files (Unicode 17.0.0): glib/gunichartables.h and
# gscripttable.h in guniprop.c, gunidecomp.h and gunicomp.h in
# gunidecomp.c. Neither the tarball nor LICENSES/ holds a Unicode licence
# text; the recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3"
# section of ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/glib/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
