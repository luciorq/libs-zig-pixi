#!/usr/bin/env bash
# fontconfig's own meson build (D1), cross through zig-toolchain's meson
# cross file, static only (D3), into the sub-prefix (D2), on zig-freetype
# and zig-expat from the host env (the XML parser Rtools45 uses; not
# libxml2). Only the library: no tools (fc-cache, fc-list, ...), no tests,
# no docs, no NLS (no libintl in zig-libs), no fc-cache run at install.
# zig-toolchain's activation script set ZIG_LIBS_PREFIX,
# ZIG_TOOLCHAIN_MESON_CROSS, PKG_CONFIG_LIBDIR, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-fontconfig: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-fontconfig: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The run-time configuration (slice5 D148, S5-F3). With no fonts.conf
# found (FONTCONFIG_FILE, else fonts.conf in FONTCONFIG_PATH's dirs, else
# in <exe dir>\fonts: fccfg.c FcConfigGetPath on _WIN32), FcInit loads
# the fallback config compiled into fcinit.c from these options, as
# Rtools45's libfontconfig.a:
#   <dir>WINDOWSFONTDIR</dir> <dir>WINDOWSUSERFONTDIR</dir>
#       %WINDIR%\Fonts and %LOCALAPPDATA%\Microsoft\Windows\Fonts
#       (fcxml.c resolves both names at run time);
#   <cachedir>LOCAL_APPDATA_FONTCONFIG_CACHE</cachedir>
#       %LOCALAPPDATA%\fontconfig\cache (fcxml.c);
#   <include ignore_missing="yes">conf.d</include>
#       relative: resolved like fonts.conf, so FONTCONFIG_PATH's conf.d or
#       <exe dir>\fonts\conf.d. Rtools45 has its MXE build tree's
#       etc/fonts/conf.d here; meson's default would be the install
#       prefix's. Neither may be compiled in (CONTRACT 2).
# Patch 0003 (D152) adds, on _WIN32, generic-family aliases to that
# fallback (sans-serif/sans -> Arial, serif -> Times New Roman,
# monospace/mono -> Courier New, then metric-compatible families) and
# skips the "Cannot load default config file" error when FONTCONFIG_FILE
# is unset and no fonts.conf exists.
# template-dir (conf.avail, parsed after a fonts.conf only) is relative
# for the same reason. additional-fonts-dirs=no: "yes" adds the BUILD
# machine's X11 font directories when they exist (meson.build fs.is_dir).
# baseconfig-dir stays the default: on _WIN32 fccfg.c replaces its
# FONTCONFIG_PATH define with the run-time <exe dir>\fonts, so it only
# reaches fontconfig.pc's confdir variable.
# --wrap-mode=nofallback: no subproject (freetype2, expat, gperf, libintl
# wraps) is ever downloaded or built; a missing dependency fails here.
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nofallback \
  -Ddefault_library=static \
  -Ddoc=disabled -Dnls=disabled -Dtests=disabled -Dtools=disabled \
  -Dcache-build=disabled \
  -Diconv=disabled -Dfontations=disabled \
  -Dxml-backend=expat \
  -Ddefault-fonts-dirs=WINDOWSFONTDIR,WINDOWSUSERFONTDIR \
  -Dadditional-fonts-dirs=no \
  -Dcache-dir=LOCAL_APPDATA_FONTCONFIG_CACHE \
  -Dconfig-dir=conf.d \
  -Dtemplate-dir=conf.avail
# the fallback config as compiled (config.h), for the build log
grep -E '^#define (FC_DEFAULT_FONTS|FC_FONTPATH|FC_CACHEDIR|CONFIGDIR|FC_TEMPLATEDIR|ENABLE_NLS|USE_ICONV) ' _build/meson-config.h || true
ninja -C _build -j"${CPU_COUNT:-2}"

# meson install into a staging dir; the package takes the library, its
# headers and the .pc only (not etc/fonts, conf.d, conf.avail, fonts.dtd
# or the gettext ITS files: the library runs on its fallback config).
stage="${SRC_DIR}/_stage"
DESTDIR="$stage" meson install -C _build --no-rebuild
s="$stage/zig-libs/${ZIG_TOOLCHAIN_TARGET}"
p="${ZIG_LIBS_PREFIX}"
install -Dm644 -t "$p/lib" "$s/lib/libfontconfig.a"
install -Dm644 -t "$p/include/fontconfig" "$s"/include/fontconfig/*.h
install -Dm644 "$s/lib/pkgconfig/fontconfig.pc" "$p/lib/pkgconfig/fontconfig.pc"

# fontconfig.pc: for a static library meson writes the library's
# pkg-config dependencies into Requires ("freetype2 >= 21.0.15, expat")
# and its found libm into Libs (-lm: mingw-w64's libm.a, which zig
# provides); the sysconfdir, localstatedir and confdir variables are under
# the meson prefix, which close-pc turns into ${prefix}. fontconfig's
# Windows code needs no other system library (kernel32 and the CRT are in
# every MinGW link; shfolder.dll is loaded at run time, fcxml.c).
pcf="$p/lib/pkgconfig/fontconfig.pc"
grep -E '^Requires:.*freetype2' "$pcf" >/dev/null && grep -E '^Requires:.*expat' "$pcf" >/dev/null \
  && grep -E '^Libs: -L\$\{libdir\} -lfontconfig -lm *$' "$pcf" >/dev/null \
  || { echo "zig-fontconfig: unexpected Requires or Libs in fontconfig.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
cat "$pcf"
install -Dm644 COPYING "$p/licenses/fontconfig/COPYING"
