#!/usr/bin/env bash
# Poppler's own CMake build (D1), libpoppler and libpoppler-cpp, static
# (D3), into the sub-prefix (D2), with poppler-data compiled in (patch
# 0003; ZIG_POPPLER_EMBED_DATA), on zig-freetype, zig-zlib, zig-libjpeg,
# zig-libpng, zig-libtiff, zig-openjpeg, zig-lcms2 and zig-libiconv (and
# zig-fontconfig on linux and macOS) from the host env. zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, PKG_CONFIG_LIBDIR, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-poppler: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-poppler: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
cfg="${SRC_DIR}/_cfg"

# Boost headers (slice4 D139, as zig-thrift and zig-arrow): one include
# tree from boost's CMake tarball, never installed. Poppler asks for
# find_package(Boost 1.74.0 CONFIG): a minimal header-only BoostConfig.cmake
# (Boost::boost, which poppler links privately).
IFS=. read -r b_major b_minor b_patch <<<"${BOOST_VERSION}"
grep -q "^#define BOOST_VERSION $((b_major * 100000 + b_minor * 100 + b_patch))$" boost-src/libs/config/include/boost/version.hpp \
  || { echo "zig-poppler: boost-src is not Boost ${BOOST_VERSION}" >&2; exit 1; }
mkdir -p "$cfg/include"
find boost-src/libs -type d -path '*/include/boost' -prune -exec cp -r {} "$cfg/include/" \;
bc="$cfg/lib/cmake/Boost-${BOOST_VERSION}"
mkdir -p "$bc"
cat > "$bc/BoostConfig.cmake" <<'EOF'
# header-only Boost for zig-poppler's build (not installed)
get_filename_component(_boost_inc "${CMAKE_CURRENT_LIST_DIR}/../../../include" ABSOLUTE)
set(Boost_VERSION "${PACKAGE_VERSION}")
set(Boost_INCLUDE_DIRS "${_boost_inc}")
if(NOT TARGET Boost::headers)
  add_library(Boost::headers INTERFACE IMPORTED)
  set_target_properties(Boost::headers PROPERTIES INTERFACE_INCLUDE_DIRECTORIES "${_boost_inc}")
  add_library(Boost::boost INTERFACE IMPORTED)
  set_target_properties(Boost::boost PROPERTIES INTERFACE_LINK_LIBRARIES Boost::headers)
endif()
set(Boost_FOUND TRUE)
EOF
cat > "$bc/BoostConfigVersion.cmake" <<EOF
set(PACKAGE_VERSION "${BOOST_VERSION}")
if(PACKAGE_FIND_VERSION VERSION_GREATER PACKAGE_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
  if(PACKAGE_FIND_VERSION STREQUAL PACKAGE_VERSION)
    set(PACKAGE_VERSION_EXACT TRUE)
  endif()
endif()
EOF

# OpenJPEG: poppler has no FindOpenJPEG module and asks for OpenJPEG's
# CMake config (OPENJPEG_MAJOR_VERSION, OPENJPEG_INCLUDE_DIRS, target
# openjp2), which zig-openjpeg does not ship (it holds absolute paths;
# consumers read libopenjp2.pc). A minimal one from libopenjp2.pc's
# location, with OPJ_STATIC (libopenjp2.pc's Cflags) so poppler's calls
# are not dllimports (checked after the build).
[ -f "$z/include/openjpeg-2.5/openjpeg.h" ] && [ -f "$z/lib/libopenjp2.a" ] \
  || { echo "zig-poppler: zig-openjpeg's header or archive is missing" >&2; exit 1; }
oc="$cfg/lib/cmake/openjpeg"
mkdir -p "$oc"
cat > "$oc/OpenJPEGConfig.cmake" <<EOF
# zig-openjpeg for zig-poppler's build (not installed)
set(OPENJPEG_MAJOR_VERSION 2)
set(OPENJPEG_INCLUDE_DIRS "$z/include/openjpeg-2.5")
set(OPENJPEG_LIBRARIES openjp2)
if(NOT TARGET openjp2)
  add_library(openjp2 STATIC IMPORTED)
  set_target_properties(openjp2 PROPERTIES
    IMPORTED_LOCATION "$z/lib/libopenjp2.a"
    INTERFACE_INCLUDE_DIRECTORIES "$z/include/openjpeg-2.5"
    INTERFACE_COMPILE_DEFINITIONS OPJ_STATIC)
endif()
set(OpenJPEG_FOUND TRUE)
EOF

# The generated export headers (CMake's GenerateExportHeader) are empty
# for a static library (no dllimport/dllexport; the installed
# poppler_cpp_export.h defines POPPLER_CPP_EXPORT as nothing either way),
# so consumers need no define; pdftools' -Dpoppler_cpp_EXPORTS is harmless.

# Rtools45's (MXE's poppler.mk) feature set, less: glib (and so cairo,
# used only by glib, utils and tests), libcurl (only PDFDocFactory, which
# only the utils call), utils, tests. NSS3/GPGME off as Rtools45. Brotli
# streams and HarfBuzz font subsetting (26.x options, on by default) off,
# 26.01's feature set: no new host dependency or poppler.pc entry
# (libbrotlidec is in the closure only through zig-freetype).
# FONT_CONFIGURATION win32 on Windows (GlobalParamsWin.cc, GDI's font
# folder; the Windows default, as Rtools45: no fontconfig); fontconfig on
# linux and macOS (upstream's default there; zig-fontconfig with its
# compiled-in fallback config, slice7 D185/D197). ENABLE_RELOCATABLE off:
# on it defines DllMain in libpoppler.a to find <dll dir>/../share/poppler
# (Windows only). POPPLER_DATADIR empty (the default is the install
# prefix, a build path; patch 0001: empty means none; patch 0003: then
# the compiled-in poppler-data).
# iconv: zig-libiconv on every OS (as Windows; slice7 D190). On linux
# CMake's FindIconv would take glibc's built-in iconv while zig-libiconv's
# iconv.h (libiconv_* names) comes first on the include path, so the
# library is named explicitly on linux and macOS. The unstable xpdf headers are installed
# (as Rtools45) for GDAL's PDF driver. gperf off: the pregenerated tables.
# pkg-config is the build env's pkgconf on the sub-prefix (activation's
# PKG_CONFIG_LIBDIR): poppler writes its .pc files only when CMake has
# one, and the host's must not answer (slice4 S4-F7).
# macOS, C++20 and newer: zig's darwin <math.h> (Apple's) includes
# <float.h> with __need_infinity_nan set when __has_feature(modules),
# which clang reports for every -std=c++20 and newer TU; libc++'s float.h
# wrapper is then include-guarded and clang's float.h defined only
# NAN/INFINITY, so a later <cfloat> gives no DBL_MAX, DBL_MIN, FLT_MAX ...
# (TextOutputDev.cc: "use of undeclared identifier 'DBL_MAX'"; poppler
# builds with -std=c++23). -D__need_float_float= (empty, as clang's own
# define) makes that first float.h define the limits too. A zig-toolchain
# matter (any macOS C++20 TU with <cmath> before <cfloat>); recipe-local
# until the toolchain handles it.
case "${target_platform}" in
  osx-*) export CXXFLAGS="${CXXFLAGS} -D__need_float_float=" ;;
esac
case "${target_platform}" in
  win-*)
    os_args=(-DFONT_CONFIGURATION=win32)
    fc_win32=1 fc_fontconfig=0
    ;;
  *)
    [ -f "$z/lib/libiconv.a" ] && [ -f "$z/include/iconv.h" ] && [ -f "$z/lib/libfontconfig.a" ] \
      || { echo "zig-poppler: zig-libiconv's or zig-fontconfig's files are missing" >&2; exit 1; }
    os_args=(-DFONT_CONFIGURATION=fontconfig
      -DIconv_IS_BUILT_IN=OFF -DIconv_INCLUDE_DIR="$z/include" -DIconv_LIBRARY="$z/lib/libiconv.a")
    fc_win32=0 fc_fontconfig=1
    ;;
esac
# poppler-data compiled in (patch 0003): embed-data.zig (run with the
# build machine's zig) writes the table of poppler-data's files; CMake
# adds it and ZigPopplerData.cc to libpoppler when ZIG_POPPLER_DATA_SOURCE
# is set
embed_args=()
if [ -n "${ZIG_POPPLER_EMBED_DATA:-}" ]; then
  [ -d poppler-data-src/cMap ] || { echo "zig-poppler: no poppler-data source" >&2; exit 1; }
  mkdir -p _gen
  "${zig_bin:-zig}" run -OReleaseFast --cache-dir "${SRC_DIR}/.zig-local-cache" \
    "${RECIPE_DIR}/embed-data.zig" -- poppler-data-src _gen/zig_poppler_data_files.cc
  embed_args=(-DZIG_POPPLER_DATA_SOURCE="${SRC_DIR}/_gen/zig_poppler_data_files.cc")
fi
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPKG_CONFIG_EXECUTABLE="${BUILD_PREFIX}/bin/pkgconf" \
  -DBoost_DIR="$bc" \
  -DOpenJPEG_DIR="$oc" \
  -DCMAKE_DISABLE_FIND_PACKAGE_Cairo=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_ECM=ON \
  -DBUILD_SHARED_LIBS=OFF \
  -DENABLE_RELOCATABLE=OFF \
  -DPOPPLER_DATADIR= \
  -DENABLE_UNSTABLE_API_ABI_HEADERS=ON \
  -DENABLE_BOOST=ON \
  -DENABLE_CPP=ON \
  -DENABLE_UTILS=OFF \
  -DENABLE_GLIB=OFF \
  -DENABLE_GOBJECT_INTROSPECTION=OFF \
  -DENABLE_GTK_DOC=OFF \
  -DENABLE_QT5=OFF \
  -DENABLE_QT6=OFF \
  -DENABLE_NSS3=OFF \
  -DENABLE_GPGME=OFF \
  -DENABLE_LIBCURL=OFF \
  -DENABLE_LIBTIFF=ON \
  -DENABLE_LCMS=ON \
  -DENABLE_LIBOPENJPEG=ON \
  -DENABLE_LIBJPEG=ON \
  -DENABLE_BROTLI=OFF \
  -DENABLE_HARFBUZZ=OFF \
  -DENABLE_ZLIB_UNCOMPRESS=OFF \
  -DBUILD_GTK_TESTS=OFF \
  -DBUILD_QT5_TESTS=OFF \
  -DBUILD_QT6_TESTS=OFF \
  -DBUILD_CPP_TESTS=OFF \
  -DBUILD_MANUAL_TESTS=OFF \
  -DRUN_GPERF_IF_PRESENT=OFF \
  -DEXTRA_WARN=OFF \
  "${os_args[@]}" "${embed_args[@]}"

# the configuration as intended
f=_build/config.h; pf=_build/poppler/poppler-config.h
for d in "ENABLE_LIBOPENJPEG 1" "ENABLE_BROTLI 0" "ENABLE_HARFBUZZ 0" "ENABLE_RELOCATABLE 0" "ENABLE_LIBCURL 0" "ENABLE_NSS3 0" "ENABLE_GPGME 0" "WITH_FONTCONFIGURATION_WIN32 ${fc_win32}" "WITH_FONTCONFIGURATION_FONTCONFIG ${fc_fontconfig}" 'POPPLER_DATADIR ""'; do
  grep -qE "^#define $d\$" "$f" \
    || { echo "zig-poppler: '#define $d' not in config.h:" >&2; grep -n '^#define' "$f" >&2; exit 1; }
done
for d in "ENABLE_LIBJPEG 1" "ENABLE_LIBTIFF 1" "ENABLE_LIBPNG 1" "USE_CMS 1" "USE_BOOST_HEADERS 1" "POPPLER_HAS_CURL_SUPPORT 0"; do
  grep -qE "^#define $d\$" "$pf" \
    || { echo "zig-poppler: '#define $d' not in poppler-config.h:" >&2; grep -n '^#define' "$pf" >&2; exit 1; }
done
cmake --build _build

# no dllimport reference to a static zig-* library (OPJ_STATIC through the
# config above; the other headers import only for a DLL build) (the listing first, so a failing
# llvm-nm stops the build under set -e)
undef=$(llvm-nm -u _build/libpoppler.a _build/cpp/libpoppler-cpp.a)
[ -n "$undef" ] || { echo "zig-poppler: llvm-nm listed nothing" >&2; exit 1; }
if grep -E '__imp_.*(opj_|cms[A-Z_]|FT_|png_|TIFF|jpeg_|inflate|deflate|crc32|iconv|libiconv|Poppler|poppler|GlobalParams|PDFDoc)' <<< "$undef"; then
  echo "zig-poppler: dllimport references to static libraries" >&2; exit 1
fi
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share" "$z/lib/cmake"

# no build path in the installed headers (the generated ones included)
! grep -rn -E 'rattler-build_|/bld/|_cfg|boost-src|zig-[a-z]*-cache' "$z/include/poppler" \
  || { echo "zig-poppler: a build path in the installed headers" >&2; exit 1; }
# no data directory compiled in: no ".../share/poppler" string
for a in "$z/lib/libpoppler.a" "$z/lib/libpoppler-cpp.a"; do
  ! grep -a -o -E '[[:print:]]*share[/\\]poppler[[:print:]]*' "$a" \
    || { echo "zig-poppler: a data directory string in $a" >&2; exit 1; }
done
# poppler-data compiled in: the table and its UniJIS-UCS2-H entry
if [ -n "${ZIG_POPPLER_EMBED_DATA:-}" ]; then
  llvm-nm "$z/lib/libpoppler.a" > _build/poppler-defined.txt
  grep -q -E ' [A-TV-Za-tv-z] _?zig_poppler_data_count$' _build/poppler-defined.txt \
    && grep -a -q -F 'cMap/Adobe-Japan1/UniJIS-UCS2-H' "$z/lib/libpoppler.a" \
    || { echo "zig-poppler: no compiled-in poppler-data in libpoppler.a" >&2; exit 1; }
fi
case "${target_platform}" in
  win-*) ;;
  *)
    # zig-libiconv's names in libpoppler-cpp.a (not glibc's or libSystem's)
    llvm-nm -u "$z/lib/libpoppler-cpp.a" > _build/poppler-cpp-undef.txt
    grep -q -E '(^| )_?libiconv_open$' _build/poppler-cpp-undef.txt \
      && ! grep -q -E '(^| )_?iconv_open$' _build/poppler-cpp-undef.txt \
      || { echo "zig-poppler: libpoppler-cpp.a does not call zig-libiconv's libiconv_open" >&2; exit 1; }
    ;;
esac

# poppler.pc: Requires.private freetype2 zlib libjpeg libopenjp2 lcms2
# libpng libtiff-4 (version bounds kept; fontconfig after zlib on linux
# and macOS), Libs.private -lgdi32 on Windows, empty elsewhere (libc++'s
# threads need no library with zig, slice7 D199);
# poppler-cpp.pc: Requires.private poppler, Libs.private the absolute path
# empty (CMake's FindIconv no longer sets ICONV_LIBRARIES; libpoppler-cpp.a
# calls libiconv): iconv.pc in Requires.private. close-pc merges the
# private fields.
pc="$z/lib/pkgconfig"
case "${target_platform}" in
  win-*) fc_req='' libs_private='-lgdi32' ;;
  *) fc_req=' fontconfig >= [0-9.]+' libs_private='' ;;
esac
grep -E "^Requires\\.private: freetype2 >= [0-9.]+ zlib${fc_req} libjpeg libopenjp2 lcms2 >= [0-9.]+ libpng libtiff-4 >= [0-9.]+ *\$" "$pc/poppler.pc" >/dev/null \
  && grep -E "^Libs\\.private: *${libs_private} *\$" "$pc/poppler.pc" >/dev/null \
  && grep -E '^Cflags: -I\$\{includedir\}/poppler *$' "$pc/poppler.pc" >/dev/null \
  || { echo "zig-poppler: unexpected poppler.pc:" >&2; cat "$pc/poppler.pc" >&2; exit 1; }
grep -E '^Requires\.private: poppler = ' "$pc/poppler-cpp.pc" >/dev/null \
  && grep -E '^Libs\.private: *$' "$pc/poppler-cpp.pc" >/dev/null \
  && grep -E '^Cflags: -I\$\{includedir\}/poppler/cpp *$' "$pc/poppler-cpp.pc" >/dev/null \
  || { echo "zig-poppler: unexpected poppler-cpp.pc:" >&2; cat "$pc/poppler-cpp.pc" >&2; exit 1; }
sed -i -E 's/^(Requires\.private: .*)$/\1 iconv/' "$pc/poppler-cpp.pc"
# libpoppler.a and libpoppler-cpp.a are C++ (libc++): poppler.pc names
# -lc++ (upstream's has no C++ runtime), so a consumer that links through a
# C driver gets the full static closure too (CONTRACT 3, as zig-geos,
# zig-libzmq, zig-cairo)
zig-toolchain close-pc --libs "-lc++" "$pc/poppler.pc"
zig-toolchain close-pc "$pc/poppler-cpp.pc"
echo "zig-poppler: closed .pc files:"; cat "$pc/poppler.pc" "$pc/poppler-cpp.pc"
grep -E '^Libs:.* -lc\+\+( |$)' "$pc/poppler.pc" >/dev/null \
  || { echo "zig-poppler: -lc++ missing from poppler.pc" >&2; exit 1; }
case "${target_platform}" in
  win-*)
    grep -E '^Libs:.* -lgdi32( |$)' "$pc/poppler.pc" >/dev/null \
      || { echo "zig-poppler: -lgdi32 missing from poppler.pc" >&2; exit 1; }
    ;;
esac

install -Dm644 COPYING "$z/licenses/poppler/COPYING"
install -Dm644 COPYING3 "$z/licenses/poppler/COPYING3"
# the notices of the code and data libpoppler.a carries under other terms
# (slice13 D437): Bjoern Hoehrmann's UTF-8 DFA decoder in UTF.cc (MIT, its
# header comment, lines 136-160) and, when poppler-data is compiled in
# (ZIG_POPPLER_EMBED_DATA), poppler-data's licence map (COPYING: the
# cidToUnicode, nameToUnicode and unicodeMap files are Glyph & Cog's under
# GPL-2 or GPL-3, the cMap files under COPYING.adobe) and Adobe's
# BSD-3-Clause for the CMaps (COPYING.adobe). A header notice is taken by
# its line range, and the build fails when the range does not start with
# the expected line.
notice() { # <file> <first line number> <last line number> <expected first line>
  [ "$(sed -n "${2}p" "$1")" = "$4" ] \
    || { echo "zig-poppler: $1 line $2 is not '$4'" >&2; exit 1; }
  sed -n "${2},${3}p" "$1"
}
mkdir -p _lic
notice poppler/UTF.cc 136 160 '// decodeUtf8() and decodeUtf8Table are:' > _lic/UTF.cc-Hoehrmann-NOTICE
install -Dm644 _lic/UTF.cc-Hoehrmann-NOTICE "$z/licenses/poppler/UTF.cc-Hoehrmann-NOTICE"
# Boost (ENABLE_BOOST): splash/SplashXPathScanner.h's
# boost::container::small_vector (Ion Gaztanaga, BSL-1.0) is instantiated
# into libpoppler.a's Splash objects; its licence text, the build-only
# boost-src's LICENSE_1_0.txt, ships too (slice13 D437; BSL-1.0 itself
# does not ask for it with object code only). The build fails if the
# file's first and last lines are not those of the BSL 1.0.
[ "$(sed -n 1p boost-src/LICENSE_1_0.txt)" = 'Boost Software License - Version 1.0 - August 17th, 2003' ] \
  && [ "$(sed -n '$p' boost-src/LICENSE_1_0.txt)" = 'DEALINGS IN THE SOFTWARE.' ] \
  || { echo "zig-poppler: boost-src/LICENSE_1_0.txt is not the Boost Software License 1.0" >&2; exit 1; }
install -Dm644 boost-src/LICENSE_1_0.txt "$z/licenses/poppler/boost-LICENSE_1_0.txt"
if [ -n "${ZIG_POPPLER_EMBED_DATA:-}" ]; then
  install -Dm644 poppler-data-src/COPYING "$z/licenses/poppler/poppler-data-COPYING"
  install -Dm644 poppler-data-src/COPYING.adobe "$z/licenses/poppler/poppler-data-COPYING.adobe"
fi
# Unicode License V3 (slice13 D437, D441): libpoppler.a compiles
# in poppler/UnicodeTypeTable.cc, which includes tables generated from
# Unicode Character Database data: UnicodeCClassTables.h and
# UnicodeCompTables.h (copied from GLib's gunidecomp.h, the output of
# gen-unicode-tables.pl) and UnicodeDecompTables.h (gen-unicode-tables.py,
# from Python's unicodedata). The tarball holds no Unicode licence text;
# the recipe's unicode-LICENSE-v3.txt is the "UNICODE LICENSE V3" section
# of ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/poppler/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
