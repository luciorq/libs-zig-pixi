#!/usr/bin/env bash
# libxslt's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libxml2 from the host env (slice4 D138). Only the two libraries,
# their headers and libxslt.pc / libexslt.pc: not xsltproc, xslt-config,
# xsltConf.sh, the CMake config, the man pages or docs. No Python
# bindings, no EXSLT crypto (libgcrypt, or Windows' CryptoAPI on MinGW;
# off by default), no plugins (they need a shared build).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libxslt: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libxslt: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# libxml2: configure asks pkg-config (the build env's pkgconf,
# PKG_CONFIG_LIBDIR the sub-prefix; --static for a static-only build), so
# libxml-2.0.pc's closure (-DLIBXML_STATIC, zlib, liblzma, iconv) is what
# compiles and links. Without it configure falls back to xml2-config (none
# here) and fails. For a static MinGW build configure itself puts
# -DLIBXSLT_STATIC and -DLIBEXSLT_STATIC into the .pc files' Cflags; on
# linux and macOS it writes neither (xsltexports.h and exsltexports.h read
# them only under _WIN32), as libxml-2.0.pc has no -DLIBXML_STATIC there
# (zig-libxml2), so the pkg-config check looks for -lxml2 instead.
case "${target_platform}" in
  win-*) xmlcheck='^LIBXML_CFLAGS = .*-DLIBXML_STATIC' ;;
  *) xmlcheck='^LIBXML_LIBS = .*-lxml2( |$)' ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --without-python --without-crypto --without-plugins
grep -E "${xmlcheck}" Makefile >/dev/null \
  || { echo "zig-libxslt: libxml-2.0 not found through pkg-config:" >&2; grep -E '^LIBXML_(CFLAGS|LIBS) =' Makefile >&2; exit 1; }
grep -E '^LIBGCRYPT_LIBS = *$' Makefile >/dev/null \
  || { echo "zig-libxslt: crypto enabled:" >&2; grep -E '^LIBGCRYPT_LIBS =' Makefile >&2; exit 1; }
make -j"${CPU_COUNT:-2}" -C libxslt libxslt.la
make -j"${CPU_COUNT:-2}" -C libexslt libexslt.la
# automake's per-part install targets: the archives, the headers
# (include/libxslt, include/libexslt, xsltconfig.h and exsltconfig.h
# among them) and the two .pc files; `make install` would also build and
# install xsltproc, xslt-config, xsltConf.sh, the CMake config and the
# man pages and docs
for d in libxslt libexslt; do
  make -C "$d" install-libLTLIBRARIES "install-${d#lib}incHEADERS" "install-nodist_${d#lib}incHEADERS" DESTDIR="${ZIG_LIBS_DESTDIR}"
done
make install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
# (lib/cmake/ and bin/xz are there: zig-xz's, from the host env, since
# zig-xz build 2 ships the xz tool (slice8 D233); the recipe test checks
# this package has neither bin/ nor share/ files, slice8 D253)
[ ! -e "$z/share" ] \
  || { echo "zig-libxslt: unexpected share/ in the sub-prefix" >&2; ls -R "$z/share" >&2 || true; exit 1; }

# libxslt.pc and libexslt.pc: Requires libxml-2.0 (libexslt.pc also
# libxslt), on Windows -DLIBXSLT_STATIC / -DLIBEXSLT_STATIC in Cflags
# (xsltexports.h and exsltexports.h dllimport every symbol without them;
# configure writes them for MinGW only), Libs.private -lm (Windows and
# linux; empty on macOS, whose libm is libSystem), which close-pc folds
# into Libs.
for m in libxslt libexslt; do
  d=$(echo "${m#lib}" | tr a-z A-Z)
  case "${target_platform}" in
    win-*)
      grep -E "^Cflags: .*-DLIB${d}_STATIC( |$)" "$z/lib/pkgconfig/${m}.pc" >/dev/null \
        || { echo "zig-libxslt: no -DLIB${d}_STATIC in ${m}.pc:" >&2; cat "$z/lib/pkgconfig/${m}.pc" >&2; exit 1; } ;;
  esac
  grep -E '^Requires: libxml-2.0' "$z/lib/pkgconfig/${m}.pc" >/dev/null \
    || { echo "zig-libxslt: ${m}.pc does not require libxml-2.0:" >&2; cat "$z/lib/pkgconfig/${m}.pc" >&2; exit 1; }
done
zig-toolchain close-pc "$z/lib/pkgconfig/libxslt.pc" "$z/lib/pkgconfig/libexslt.pc"
install -Dm644 Copyright "$z/licenses/libxslt/Copyright"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
