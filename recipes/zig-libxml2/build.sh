#!/usr/bin/env bash
# libxml2's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-zlib and zig-libiconv from the host env (slice2 D125 B; libxml2 2.15
# has no lzma support, so no zig-xz).
# Only the library, its headers and libxml-2.0.pc: not xmllint,
# xmlcatalog, xml2-config, the CMake config, libxml.m4 or the docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libxml2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libxml2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# zlib: configure asks pkg-config (the build env's pkgconf,
# PKG_CONFIG_LIBDIR the sub-prefix) and so writes `Requires: zlib`
# into libxml-2.0.pc. iconv: configure has no pkg-config lookup and links
# -liconv itself, so the sub-prefix goes in CPPFLAGS/LDFLAGS (as plain
# flags; --with-iconv=<dir> would write the absolute build path into the
# .pc). On linux and macOS too (slice7 D184/D190): zig-libiconv's iconv.h
# comes first, so configure's iconv_open probe without -liconv fails (the
# header renames it libiconv_open) and the one with -liconv succeeds;
# libxml2.a then calls libiconv_*, never glibc's or libSystem's iconv.
# A missing zlib or iconv fails configure; the check below makes sure
# both are on. --without-python: configure would find the
# build machine's python and build the bindings; --without-icu and
# --without-http (the removed HTTP client's ABI stubs) are the defaults,
# said explicitly (slice2 D125).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --with-zlib --with-iconv --without-icu --without-http --without-python \
  CPPFLAGS="-I${z}/include" LDFLAGS="-L${z}/lib"
for opt in ZLIB ICONV; do
  grep -E "^WITH_${opt} = 1$" Makefile >/dev/null \
    || { echo "zig-libxml2: ${opt} support not enabled (see config.log)" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}" libxml2.la
# automake's per-part install targets: the archive, the headers (include/,
# xmlversion.h among them) and libxml-2.0.pc; `make install` would build
# xmllint and xmlcatalog and install xml2-config, the CMake config,
# libxml.m4, the docs and the example sources.
make install-libLTLIBRARIES install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
make -C include install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib

# libxml-2.0.pc: a static-only configure already folds the private fields
# into Requires (zlib) and Libs (-liconv; on Windows -lbcrypt for the
# random seed; on linux and macOS -lm: configure finds dlopen and
# pthread_create in zig's libc, so no -ldl or -lpthread), and on Windows puts
# -DLIBXML_STATIC in Cflags (xmlexports.h dllimports every symbol without
# it; on linux and macOS it does not read the macro and configure does not
# write it). iconv goes into Requires too:
# libxml/encoding.h includes <iconv.h>, which sits in include/, not in
# include/libxml2/ (Cflags' only -I); iconv.pc's Cflags brings it.
pcf="$z/lib/pkgconfig/libxml-2.0.pc"
grep -E '^Requires: +zlib *$' "$pcf" >/dev/null \
  || { echo "zig-libxml2: unexpected Requires in libxml-2.0.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E 's/^Requires: +zlib *$/Requires: zlib iconv/' "$pcf"
zig-toolchain close-pc "$pcf"
install -Dm644 Copyright "$z/licenses/libxml2/Copyright"
# The notices Copyright names but does not reproduce, and timsort.h
# (slice13 D437), all in libxml2.a and existing only in the source files'
# header comments: timsort.h, from swenson/sort and #included by xpath.c
# (WITH_TIM_SORT; Christopher Swenson, Vojtech Fried, Google Inc., MIT;
# lines 1-32), list.c (Gary Pennington and Daniel Veillard 2000, ISC-style
# permission notice; lines 1-16) and dict.c (Daniel Veillard 2003-2012,
# ISC-style permission notice; lines 1-17)
mkdir -p _lic
for e in 'timsort.h:32:11: * Copyright (c) 2010-2017 Christopher Swenson.' \
         'list.c:16:4: * Copyright (C) 2000 Gary Pennington and Daniel Veillard.' \
         'dict.c:17:5: * Copyright (C) 2003-2012 Daniel Veillard.'; do
  f=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  n=${f%.*}
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-libxml2: $f lines 1-${last} are not the expected notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libxml2/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
