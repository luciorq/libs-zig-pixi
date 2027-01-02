#!/usr/bin/env bash
# HarfBuzz's own meson build (D1), cross through zig-toolchain's meson cross
# file (slice2 D119), static only (D3), into the sub-prefix (D2), on
# zig-freetype from the host env and nothing else (slice2 D122: no GLib,
# ICU, Graphite2 or Cairo; HarfBuzz's own Unicode data).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-harfbuzz: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-harfbuzz: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# Every optional dependency off by name ('auto' would pick up whatever the
# pkg-config path offers), freetype required. gdi and directwrite (Windows
# shapers, off by default) stay off: they would add Windows system
# libraries and, for DirectWrite, the C++ runtime. wasm (the WebAssembly
# shaper, off by default) stays off too. raster, vector and gpu (15.x,
# on by default: glyph rasterization, vector drawing and GPU libraries)
# and their png and zlib dependencies are off: the package keeps
# harfbuzz and harfbuzz-subset. --buildtype=release: HarfBuzz's
# b_ndebug=if-release default (12.3.2 and later) defines NDEBUG.
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="${ZIG_LIBS_PREFIX}" --libdir=lib \
  --buildtype=release \
  -Ddefault_library=static \
  -Dfreetype=enabled \
  -Dglib=disabled -Dgobject=disabled -Dcairo=disabled -Dchafa=disabled \
  -Dicu=disabled -Dgraphite=disabled -Dgraphite2=disabled \
  -Dgdi=disabled -Ddirectwrite=disabled -Dwasm=disabled \
  -Dsubset=enabled -Draster=disabled -Dvector=disabled -Dgpu=disabled \
  -Dgpu_demo=disabled -Dpng=disabled -Dzlib=disabled \
  -Ddocs=disabled -Dtests=disabled -Dintrospection=disabled \
  -Dutilities=disabled -Dbenchmark=disabled
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build

z="${ZIG_LIBS_PREFIX}"
# lib/cmake/harfbuzz goes: harfbuzz-config.cmake is relocatable, but its
# static harfbuzz::harfbuzz target links no FreeType (a consumer gets
# undefined FT_* symbols) and it declares harfbuzz::icu for a
# libharfbuzz-icu.a this build does not have; consumers read harfbuzz.pc.
# Only harfbuzz's own directory: lib/cmake/ also holds zig-libpng's PNG/
# from the host env.
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/lib/cmake/harfbuzz"

# harfbuzz.pc: Requires.private freetype2, Libs.private -lm; close-pc
# moves them into Requires and Libs and makes both files relocatable. No
# C++ runtime to name: HarfBuzz compiles without exceptions and RTTI and
# meson links it as C (with_libstdcxx=false), so libharfbuzz.a references
# no libc++ symbol (tests/smoke/harfbuzz.c links with `zig cc`).
zig-toolchain close-pc "$z/lib/pkgconfig/harfbuzz.pc" "$z/lib/pkgconfig/harfbuzz-subset.pc"
install -Dm644 COPYING "$z/licenses/harfbuzz/COPYING"
# the notices of third-party code and data compiled in (slice13 D437):
# Microsoft's USE data (src/ms-use, MIT), from which hb-ot-shaper-use-
# table.hh (in hb-ot-shaper-use.cc) is generated, and Zilong Tan's
# fasthash (MIT), inline in hb-algs.hh (hb_hash's byte hashing, in most
# objects of both archives), its comment at lines 421-444. The build
# fails when that range does not start with '/* The MIT License', end
# with '*/' or name Zilong Tan.
install -Dm644 src/ms-use/COPYING "$z/licenses/harfbuzz/ms-use-COPYING"
[ "$(sed -n '421p' src/hb-algs.hh)" = '/* The MIT License' ] && [ "$(sed -n '444p' src/hb-algs.hh)" = '*/' ] \
  && sed -n '421,444p' src/hb-algs.hh | grep -F 'Copyright (C) 2012 Zilong Tan' >/dev/null \
  || { echo "zig-harfbuzz: src/hb-algs.hh lines 421-444 are not the fasthash notice" >&2; exit 1; }
mkdir -p _lic
sed -n '421,444p' src/hb-algs.hh > _lic/hb-algs.hh-fasthash-NOTICE
install -Dm644 _lic/hb-algs.hh-fasthash-NOTICE "$z/licenses/harfbuzz/hb-algs.hh-fasthash-NOTICE"
# Unicode License V3 (slice13 D437, D441): libharfbuzz.a compiles
# in tables generated from Unicode Character Database files:
# src/hb-ucd-table.hh (hb-ucd.cc, the built-in Unicode functions with glib
# and icu disabled), hb-unicode-emoji-table.hh (hb-unicode.cc) and the
# shaper tables hb-ot-shaper-use-table.hh, hb-ot-shaper-indic-table.cc,
# hb-ot-shaper-arabic-table.hh, hb-ot-shaper-arabic-joining-list.hh and
# hb-ot-shaper-vowel-constraints.cc. The tarball holds no Unicode licence
# text; the recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3"
# section of ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/harfbuzz/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
