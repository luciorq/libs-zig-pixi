#!/usr/bin/env bash
# ICU4C's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2). A cross build of ICU needs ICU's tools built for the
# build machine first (--with-cross-build): pkgdata, icupkg and genccode
# turn the prebuilt data archive (source/data/in/icudt<NN>l.dat) into
# libicudata.a. Both builds run zig: the native one `zig cc`/`zig c++` for
# the build machine (as zig-toolchain configure's CC_FOR_BUILD), the target
# one the activation's wrappers through `zig-toolchain configure`.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-icu: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-icu: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }
zig="${zig_bin:-zig}"
jobs="${CPU_COUNT:-2}"
# No Python: ICU's configure runs it only to write make rules for building
# the data from its sources (absent from the release tarball, which ships
# the prebuilt archive) and for the test data (not built). rattler-build
# sets PYTHON to a $PREFIX/bin/python that does not exist; unset, configure
# would search PATH and find the build machine's. The cache answer (empty)
# makes configure skip both.
unset PYTHON
export ac_cv_prog_PYTHON=

# 1. The build machine's ICU: libraries and tools only. ICU's top-level
# make would also package the data for the build machine (the whole data
# set compiled once more, unused): DATASUBDIR= leaves data/ out.
# config/icucross.mk, which the cross build reads, comes from the
# top-level all-local.
mkdir -p _native && cd _native
env CC="${zig} cc" CXX="${zig} c++" AR="${zig} ar" RANLIB="${zig} ranlib" \
  CFLAGS="-O1" CXXFLAGS="-O1" CPPFLAGS= LDFLAGS= CONFIG_SITE=/dev/null \
  ../source/configure --disable-shared --enable-static \
    --disable-extras --disable-icuio --disable-layoutex \
    --disable-tests --disable-samples
make -j"${jobs}" DATASUBDIR=
cd ..

# 2. The target. --with-data-packaging=static: libicudata.a holds the whole
# data archive (genccode's assembly, compiled by the target's cc), and
# ICU finds it through its entry point (icudt<NN>_dat) without a file;
# `archive` would leave libicudata a stub and read icudt<NN>l.dat from the
# data directory (ICU_DATA) at run time. --disable-tools: the tools come
# from the native build. ICU's default data directory
# (U_ICU_DATA_DEFAULT_DIR, compiled into libicuuc) is then the neutral
# /zig-libs/<dir>/share/icu/<version> of zig-toolchain configure's --prefix:
# ICU looks there only for data files outside the built-in archive.
#
# STATIC_PREFIX= STATIC_PREFIX_WHEN_USED=: ICU names a static-only build's
# archives libsicu*.a and writes -lsicu* into its .pc files (linux, macOS;
# on MinGW the .pc says -licu* but the files are libsicu*.a). Empty, they
# are lib<n>.a as a shared build names its libraries, and as Rtools45 and
# R's Windows build link them (-licuin -licuuc -licudt).
# MINGW_MOVEDLLSTOBINDIR=NO: ICU's MinGW fragment installs the data
# library into bin/ (where a DLL belongs) and fails, bin/ not existing;
# lib/ is where the other archives go (no effect on linux and macOS).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" CXXFLAGS="-O2 ${CXXFLAGS}" zig-toolchain configure ../source/configure \
  --with-cross-build="${SRC_DIR}/_native" \
  --with-data-packaging=static \
  --disable-tools --disable-extras --disable-layoutex \
  --disable-tests --disable-samples --enable-icuio
names=(STATIC_PREFIX= STATIC_PREFIX_WHEN_USED= MINGW_MOVEDLLSTOBINDIR=NO)
make -j"${jobs}" "${names[@]}"
make install "${names[@]}" DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

z="${ZIG_LIBS_PREFIX}"
# pkgdata names a static library <prefix><name>.a with the make fragment's
# LIBPREFIX, which MinGW's sets empty (its libraries get "lib" from
# LIBSICU instead): icudt.a there, renamed to the libicudt.a its .pc links
if [ -f "$z/lib/icudt.a" ]; then
  mv "$z/lib/icudt.a" "$z/lib/libicudt.a"
fi
# libraries, headers and .pc only: not icu-config (bin/), ICU's build
# makefiles for pkgdata users (lib/icu/<version>/), its install scripts and
# make fragments (share/icu/), man pages
rm -rf "$z/bin" "$z/sbin" "$z/share" "$z/lib/icu"
rm -f "$z"/lib/*.so* "$z"/lib/*.dylib "$z"/lib/*.dll* "$z"/lib/*.lib
ls "$z"/lib/libsicu*.a >/dev/null 2>&1 \
  && { echo "zig-icu: libsicu*.a installed (STATIC_PREFIX override did not apply)" >&2; exit 1; }

# The .pc files: static-only, ICU writes the data library and its system
# libraries (${baselibs}: -lpthread, -ldl, -lm) into icu-uc's Libs. A
# consumer also needs U_STATIC_IMPLEMENTATION (on Windows U_EXPORT/U_IMPORT
# are __declspec(dllimport) without it; on linux and macOS it only drops
# the visibility attribute), which ICU's .pc lacks: added as
# Cflags.private, which close-pc folds into Cflags (as a static define
# from upstream would be). The archives are C++: -lc++ (and the registry
# API of ICU's Windows time zone code, -ladvapi32).
pc="$z/lib/pkgconfig"
# ICU writes some variables as `name = value` (config/icu.pc.in; pkgconf
# accepts it), close-pc reads `name=value`
sed -i 's/^\([A-Za-z_][A-Za-z0-9_]*\) = */\1=/' "${pc}"/icu-*.pc
echo "Cflags.private: -DU_STATIC_IMPLEMENTATION" >> "${pc}/icu-uc.pc"
case "${target_platform}" in
  win-*) uclibs="-lc++ -ladvapi32" ;;
  *) uclibs="-lc++" ;;
esac
zig-toolchain close-pc --libs "${uclibs}" "${pc}/icu-uc.pc"
zig-toolchain close-pc "${pc}/icu-i18n.pc" "${pc}/icu-io.pc"
install -Dm644 LICENSE "$z/licenses/icu/LICENSE"
