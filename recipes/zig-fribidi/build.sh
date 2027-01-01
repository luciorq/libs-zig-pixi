#!/usr/bin/env bash
# FriBidi's own meson build (D1), cross through zig-toolchain's meson cross
# file (slice2 D119), static only (D3), into the sub-prefix (D2): the
# library only (no fribidi program, tests or docs).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-fribidi: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-fribidi: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The 1.0.18 tarball carries stale generated tables in lib/ (the
# *.tab.i files and fribidi-unicode-version.h of 2022-04-19, Unicode
# 14.0.0; git tracks none of them but arabic-misc.tab.i). lib/'s sources
# include them with quotes, so lib/'s copies win over gen.tab's build
# output: the library would carry Unicode 14.0.0 tables and version
# string while the installed fribidi-unicode-version.h says 18.0.0
# (gen.tab/unidata). Removed, the library is built from gen.tab's tables
# (tests/smoke/fribidi-v2.c compares the library's Unicode version with
# the header's).
rm -f lib/bidi-type.tab.i lib/joining-type.tab.i lib/arabic-shaping.tab.i \
  lib/mirroring.tab.i lib/brackets.tab.i lib/brackets-type.tab.i \
  lib/fribidi-unicode-version.h

# gen.tab/ builds the Unicode table generators for the build machine
# (native: true) and runs them. A native file names `zig cc` as the build
# machine's C compiler, as `zig-toolchain configure` sets CC_FOR_BUILD:
# never a compiler of the build machine itself (D97). meson also looks
# up a static linker for each machine: `zig ar`, not the host's ar
# (slice11 S11-F6).
cat > _native.ini <<INI
[binaries]
c = ['${zig_bin:-zig}', 'cc']
ar = ['${zig_bin:-zig}', 'ar']
INI
CFLAGS="-O2 ${CFLAGS}" \
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --native-file _native.ini \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  -Ddefault_library=static \
  -Ddocs=false -Dbin=false -Dtests=false
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib

# meson's fribidi.pc: Cflags -I${includedir}/fribidi -DFRIBIDI_LIB_STATIC
# (meson.build's extra_cflags for a static Windows build: without it
# fribidi-common.h declares the API dllimport); closed and relocatable
# (DESIGN 5.5). meson.build adds the define only for a Windows host, and
# fribidi-common.h reads it only under _WIN32, so linux's and macOS's .pc
# have none (upstream's .pc as is).
case "${target_platform}" in
  win-*) grep -q -- '-DFRIBIDI_LIB_STATIC' "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc" ;;
  *) ! grep -q -- '-DFRIBIDI_LIB_STATIC' "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc" ;;
esac
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/fribidi/COPYING"
# the Unicode Character Database notice (slice13 D437): gen.tab turns
# gen.tab/unidata (UCD 18.0.0: ArabicShaping, BidiBrackets, BidiMirroring,
# UnicodeData) into the tables compiled into libfribidi.a (the stale lib/
# copies are removed above); the tree carries only the UCD's copyright
# line and terms-of-use pointer, in its ReadMe.txt.
install -Dm644 gen.tab/unidata/ReadMe.txt "${ZIG_LIBS_PREFIX}/licenses/fribidi/unidata-ReadMe.txt"
# Unicode License V3 (slice13 D437, D441), the licence those
# tables are under: the tarball holds no Unicode licence text; the
# recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3" section of
# ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "${ZIG_LIBS_PREFIX}/licenses/fribidi/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
