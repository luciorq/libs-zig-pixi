#!/usr/bin/env bash
# Oniguruma's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104).
# Only the library, oniguruma.h, oniggnu.h and oniguruma.pc: not
# onig-config, the samples, tests or docs. No POSIX API (the default, as
# Rtools45: no onigposix.h).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-oniguruma: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-oniguruma: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure
make -j"${CPU_COUNT:-2}" -C src libonig.la
# automake's per-part install targets: the archive and the two headers
# (src/), oniguruma.pc (top level); `make install` would also install
# the onig-config script into bin/
make -C src install-libLTLIBRARIES install-includeHEADERS DESTDIR="${ZIG_LIBS_DESTDIR}"
make install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-oniguruma: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# oniguruma.pc: no Libs.private (libonig.a needs nothing beyond the C
# runtime). -DONIG_STATIC goes into Cflags: oniguruma.h declares every
# function __declspec(dllimport) on _WIN32 unless ONIG_STATIC is defined
# or the compiler is GNU C; zig cc and clang define __GNUC__, but a
# consumer compiled otherwise (clang-cl, MSVC) needs it, and Oniguruma's
# own CMake build exports it for a static library
# (INTERFACE_COMPILE_DEFINITIONS ONIG_STATIC). On linux and macOS the
# header never dllimports and ignores the define; it stays there too (one
# .pc shape on every OS).
pcf="$z/lib/pkgconfig/oniguruma.pc"
grep -E '^Cflags: -I\$\{includedir\} *$' "$pcf" >/dev/null \
  || { echo "zig-oniguruma: unexpected Cflags in oniguruma.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E 's/^Cflags: .*$/Cflags: -I${includedir} -DONIG_STATIC/' "$pcf"
zig-toolchain close-pc "$pcf"
install -Dm644 COPYING "$z/licenses/oniguruma/COPYING"
# The two encodings in libonig.a with other copyright holders than
# COPYING's (slice13 D437), whose notices exist only in the source files'
# header comments: src/cp1251.c (Byte 2006-2020 and K.Kosako,
# BSD-2-Clause; lines 1-29) and src/gb18030.c (KUBO Takehiro 2005-2020 and
# K.Kosako, BSD-2-Clause; lines 1-29)
mkdir -p _lic
for e in 'cp1251:29:5: * Copyright (c) 2006-2020  Byte      <byte AT mail DOT kna DOT ru>' \
         'gb18030:29:5: * Copyright (c) 2005-2020  KUBO Takehiro <kubo AT jiubao DOT org>'; do
  n=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  f="src/${n}.c"
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-oniguruma: $f lines 1-${last} are not the expected notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/oniguruma/${n}-NOTICE"
done
# Unicode License V3 (slice13 D437, D441): the tables generated
# from Unicode Character Database files, src/unicode_fold_data.c,
# unicode_property_data.c, unicode_property_data_posix.c,
# unicode_wb_data.c and unicode_egcb_data.c, are included by src/unicode.c
# (unicode.o in libonig.a). The tarball holds no Unicode licence text; the
# recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3" section of
# ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/oniguruma/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
