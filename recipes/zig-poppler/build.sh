#!/usr/bin/env bash
# Poppler's own CMake build (D1), libpoppler and libpoppler-cpp, static
# (D3), into the sub-prefix (D2), on zig-freetype, zig-zlib, zig-libjpeg,
# zig-libpng, zig-libtiff, zig-openjpeg, zig-lcms2 and zig-libiconv from
# the host env. zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, PKG_CONFIG_LIBDIR, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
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
# only the utils call), utils, tests. NSS3/GPGME off as Rtools45.
# FONT_CONFIGURATION win32 (GlobalParamsWin.cc, GDI's font folder; the
# Windows default, as Rtools45: no fontconfig). ENABLE_RELOCATABLE off: on
# it defines DllMain in libpoppler.a to find <dll dir>/../share/poppler.
# POPPLER_DATADIR empty (the default is the install prefix, a build path;
# patch 0001: empty means none). The unstable xpdf headers are installed
# (as Rtools45) for GDAL's PDF driver. gperf off: the pregenerated tables.
# pkg-config is the build env's pkgconf on the sub-prefix (activation's
# PKG_CONFIG_LIBDIR): poppler writes its .pc files only when CMake has
# one, and the host's must not answer (slice4 S4-F7).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPKG_CONFIG_EXECUTABLE="${BUILD_PREFIX}/bin/pkgconf" \
  -DBoost_DIR="$bc" \
  -DOpenJPEG_DIR="$oc" \
  -DCMAKE_DISABLE_FIND_PACKAGE_Cairo=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_ECM=ON \
  -DBUILD_SHARED_LIBS=OFF \
  -DENABLE_RELOCATABLE=OFF \
  -DPOPPLER_DATADIR= \
  -DFONT_CONFIGURATION=win32 \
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
  -DENABLE_LIBOPENJPEG=openjpeg2 \
  -DENABLE_DCTDECODER=libjpeg \
  -DENABLE_ZLIB_UNCOMPRESS=OFF \
  -DBUILD_GTK_TESTS=OFF \
  -DBUILD_QT5_TESTS=OFF \
  -DBUILD_QT6_TESTS=OFF \
  -DBUILD_CPP_TESTS=OFF \
  -DBUILD_MANUAL_TESTS=OFF \
  -DRUN_GPERF_IF_PRESENT=OFF \
  -DEXTRA_WARN=OFF

# the configuration as intended
f=_build/config.h; pf=_build/poppler/poppler-config.h
for d in "ENABLE_LIBOPENJPEG 1" "HAVE_JPX_DECODER 1" "HAVE_DCT_DECODER 1" "ENABLE_RELOCATABLE 0" "ENABLE_LIBCURL 0" "ENABLE_NSS3 0" "ENABLE_GPGME 0" "WITH_FONTCONFIGURATION_WIN32 1" "WITH_FONTCONFIGURATION_FONTCONFIG 0" 'POPPLER_DATADIR ""'; do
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

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib
rm -rf "$z/bin" "$z/share" "$z/lib/cmake"

# no build path in the installed headers (the generated ones included)
! grep -rn -E 'rattler-build_|/bld/|_cfg|boost-src|zig-[a-z]*-cache' "$z/include/poppler" \
  || { echo "zig-poppler: a build path in the installed headers" >&2; exit 1; }
# no data directory compiled in: no ".../share/poppler" string
for a in "$z/lib/libpoppler.a" "$z/lib/libpoppler-cpp.a"; do
  ! grep -a -o -E '[[:print:]]*share[/\\]poppler[[:print:]]*' "$a" \
    || { echo "zig-poppler: a data directory string in $a" >&2; exit 1; }
done

# poppler.pc: Requires.private freetype2 zlib libjpeg libopenjp2 lcms2
# libpng libtiff-4 (version bounds kept), Libs.private -lgdi32;
# poppler-cpp.pc: Requires.private poppler, Libs.private the absolute path
# empty (CMake's FindIconv no longer sets ICONV_LIBRARIES; libpoppler-cpp.a
# calls libiconv): iconv.pc in Requires.private. close-pc merges the
# private fields.
pc="$z/lib/pkgconfig"
grep -E '^Requires\.private: freetype2 >= [0-9.]+ zlib libjpeg libopenjp2 lcms2 >= [0-9.]+ libpng libtiff-4 >= [0-9.]+ *$' "$pc/poppler.pc" >/dev/null \
  && grep -E '^Libs\.private: -lgdi32 *$' "$pc/poppler.pc" >/dev/null \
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
grep -E '^Libs:.* -lgdi32( |$)' "$pc/poppler.pc" >/dev/null \
  && grep -E '^Libs:.* -lc\+\+( |$)' "$pc/poppler.pc" >/dev/null \
  || { echo "zig-poppler: -lgdi32 or -lc++ missing from poppler.pc" >&2; exit 1; }

install -Dm644 COPYING "$z/licenses/poppler/COPYING"
install -Dm644 COPYING3 "$z/licenses/poppler/COPYING3"
