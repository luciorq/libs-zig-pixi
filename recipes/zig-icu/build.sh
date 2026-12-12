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
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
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
# from the native build. No path is compiled in: ICU defines its default
# data directory (U_ICU_DATA_DEFAULT_DIR) only for `archive`, and plugins
# (DEFAULT_ICU_PLUGINS) are off.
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

# 3. A second data library with the collation data only (slice7 D210: R
# itself links it, packages keep the full data): the same ICU 78.3, its
# data built from the release's data sources (icu4c-<v>-data.zip; the
# sources tarball ships only the prebuilt archive) by ICU's data build tool
# with icu-coll-filter.json (r-zig's icusize study, filter v1: every
# locale's collation tree, the root collation data with the default unihan
# order, the keyTypeData and timezoneTypes resources ICU's locale code
# reads). A source tree with data/ from the zip, configured as the target
# build is; only its data/ is made. Python runs the data build tool here.
# The archive has the same entry point (icudt<NN>_dat) as libicudata.a, so
# a link takes one or the other: icu-coll.pc below names it, icu-uc.pc does
# not.
mkdir -p source-coll
cp -a source/. source-coll/
rm -rf source-coll/data
cp -a data-src source-coll/data
mkdir -p _coll/lib && cd _coll
PYTHON="${BUILD_PREFIX}/bin/python" ac_cv_prog_PYTHON="${BUILD_PREFIX}/bin/python" \
  ICU_DATA_FILTER_FILE="${RECIPE_DIR}/icu-coll-filter.json" \
  CFLAGS="-O2 ${CFLAGS}" CXXFLAGS="-O2 ${CXXFLAGS}" zig-toolchain configure ../source-coll/configure \
  --with-cross-build="${SRC_DIR}/_native" \
  --with-data-packaging=static \
  --disable-tools --disable-extras --disable-layoutex \
  --disable-tests --disable-samples --enable-icuio
make -j"${jobs}" -C data "${names[@]}"
cd ..

z="${ZIG_LIBS_PREFIX}"
# pkgdata names a static library <prefix><name>.a with the make fragment's
# LIBPREFIX, which MinGW's sets empty (its libraries get "lib" from
# LIBSICU instead): icudt.a there, renamed to the libicudt.a its .pc links
if [ -f "$z/lib/icudt.a" ]; then
  mv "$z/lib/icudt.a" "$z/lib/libicudt.a"
fi
# the collation-only data library next to it: libicudata-coll.a
# (Windows: libicudt-coll.a)
case "${target_platform}" in
  win-*) dname=icudt; cdata=_coll/lib/icudt.a ;;
  *) dname=icudata; cdata=_coll/lib/libicudata.a ;;
esac
install -m644 "${cdata}" "$z/lib/lib${dname}-coll.a"
# libraries, headers and .pc only: not icu-config (bin/), ICU's build
# makefiles for pkgdata users (lib/icu/<version>/), its install scripts and
# make fragments (share/icu/), man pages
rm -rf "$z/bin" "$z/sbin" "$z/share" "$z/lib/icu"
rm -f "$z"/lib/*.so* "$z"/lib/*.dylib "$z"/lib/*.dll* "$z"/lib/*.lib
ls "$z"/lib/libsicu*.a >/dev/null 2>&1 \
  && { echo "zig-icu: libsicu*.a installed (STATIC_PREFIX override did not apply)" >&2; exit 1; }

# The .pc files: static-only, ICU writes the data library and its system
# libraries (${baselibs}: -lpthread -lm) into icu-uc's Libs. A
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
# icu-coll.pc (written here; upstream has no such module): the common and
# i18n libraries with the collation-only data, for R's own build. No
# Requires: icu-uc would add the full -licudata.
case "${target_platform}" in
  win-*) i18n=icuin ;;
  *) i18n=icui18n ;;
esac
cat > "${pc}/icu-coll.pc" <<PC
prefix=/zig-libs/$(basename "$z")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: icu-coll
Description: ICU common and i18n libraries with collation-only data (zig-icu, for R's collation)
URL: https://icu.unicode.org/
Version: ${PKG_VERSION}
Libs: -L\${libdir} -l${i18n} -licuuc -l${dname}-coll -lpthread -lm ${uclibs}
Cflags: -I\${includedir} -DU_STATIC_IMPLEMENTATION
PC
zig-toolchain close-pc "${pc}/icu-coll.pc"
install -Dm644 LICENSE "$z/licenses/icu/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
