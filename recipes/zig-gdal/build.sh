#!/usr/bin/env bash
# GDAL's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# options as DESIGN 6.3 (D6, D14). zig-toolchain's activation script set
# CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-gdal: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-gdal: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# External (slice10 D290, B7 step 1): PROJ (always required: GDAL has no
# GDAL_USE_PROJ option), GEOS, SQLite3, expat, zlib, and the format and
# compression libraries already on universe: libjpeg, libpng,
# libwebp, zstd, liblzma, libdeflate, lz4, OpenJPEG, libaec (GRIB), HDF4,
# HDF5, netCDF, libxml2, PCRE2, libpq, MariaDB, Poppler, and libcurl and
# OpenSSL (/vsicurl/ and the cloud file systems; r-zig-pixi's user,
# 2026-12-17). Each comes from its zig-* host package, found in the
# sub-prefix through the toolchain file's root path (one copy of each in
# the link closure). The rest GDAL can use is its internal copy
# (GDAL_USE_*_INTERNAL: libtiff, geotiff, gif, json-c, lerc, qhull,
# shapelib, the 12-bit libjpeg) or off (GDAL_USE_EXTERNAL_LIBS=OFF), iconv
# included (DESIGN 6.3). libtiff stays internal: GTiff's LERC codec is in
# GDAL's copy (zig-libtiff has none; slice10 S10-F7); GDAL renames its
# symbols (no clash with zig-libtiff in poppler's closure), and it
# compresses with the external zstd, libwebp, liblzma and libdeflate. New
# libraries (blosc, freexl, spatialite, minizip, cfitsio, kea, libgta,
# armadillo) are step 2, on evidence. All built-in
# drivers (D14).
# GDAL looks for SWIG, Python, JNI, Java and CSharp even with the bindings
# off; programs are found on the build host (FIND_ROOT_PATH_MODE_PROGRAM
# NEVER), so a host swig leaked SWIG_DIR=/usr/share/swig/... into the
# cache on the hosted runner (slice1 PLAN S1-F22). Not looked for at all.
# The same for the runner's pkg-config and bison (m5 PLAN M5-F23, D97).
# bison serves only the parser-regeneration targets (generate_swq_parser,
# generate_ods_formula_parser), which are not in ALL; the generated parsers
# are in the source tree. pkg-config cannot be disabled the same way:
# FindEXPAT, FindZSTD and Findmuparser call pkg_check_modules without
# checking PKG_CONFIG_FOUND, and with PkgConfig disabled that command does
# not exist. An empty PKG_CONFIG_EXECUTABLE skips the search and leaves
# pkg_check_modules defined and finding nothing; the libraries are found in
# the sub-prefix through the toolchain file's root path, as before.
# The .pc modules of the external libraries (their closed Requires bring
# the rest: libcurl's ssh2, nghttp2, ...; poppler's freetype, lcms2, ...).
# The libraries are static: their pkg-config closure goes into every link
# line (GDAL's find modules locate one archive each, and their test
# programs, MySQL's and others', link it alone), their static defines
# (CURL_STATICLIB, LIBXML_STATIC, ...) into every compile, as zig-cmake
# does; libgdal.a itself is an archive, so only the checks link.
# libaec through szip.pc (libsz.a, libaec's SZIP interface, which holds the
# aec_* functions GRIB calls too): HDF4's and HDF5's closures already
# bring it, and libaec.pc beside it would put every aec_* symbol in two
# archives (pkgtest2 --unique-c-symbols).
z="${ZIG_LIBS_PREFIX}"
requires="proj geos sqlite3 expat zlib libcurl openssl libjpeg libpng16 libwebp libzstd liblzma libdeflate liblz4 libopenjp2 szip mfhdf hdf5 netcdf libxml-2.0 libpcre2-8 libpq libmariadb poppler"
for m in $requires; do
  [ -f "$z/lib/pkgconfig/$m.pc" ] || { echo "zig-gdal: no $m.pc in the sub-prefix" >&2; exit 1; }
done
pc_cflags=$(pkg-config --cflags $requires)
pc_libs=$(pkg-config --libs $requires)
echo "zig-gdal: cflags: $pc_cflags"; echo "zig-gdal: libs: $pc_libs"
ext="CURL OPENSSL JPEG PNG WEBP ZSTD LIBLZMA DEFLATE LZ4 OPENJPEG LIBAEC HDF4 HDF5 NETCDF LIBXML2 PCRE2 POSTGRESQL MYSQL POPPLER"
use=()
for k in $ext; do use+=("-DGDAL_USE_${k}=ON"); done
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPKG_CONFIG_EXECUTABLE= \
  -DCMAKE_DISABLE_FIND_PACKAGE_BISON=ON \
  -DBUILD_APPS=OFF \
  -DBUILD_TESTING=OFF \
  -DBUILD_PYTHON_BINDINGS=OFF \
  -DBUILD_JAVA_BINDINGS=OFF \
  -DBUILD_CSHARP_BINDINGS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_SWIG=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_Python=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_JNI=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_Java=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_CSharp=ON \
  -DGDAL_USE_EXTERNAL_LIBS=OFF \
  -DGDAL_USE_INTERNAL_LIBS=ON \
  -DGDAL_USE_GEOS=ON \
  -DGDAL_USE_SQLITE3=ON \
  -DGDAL_USE_EXPAT=ON \
  -DGDAL_USE_ZLIB=ON \
  -DGDAL_USE_ZLIB_INTERNAL=OFF \
  -DGDAL_USE_ICONV=OFF \
  "${use[@]}" \
  -DGDAL_USE_TIFF_INTERNAL=ON \
  -DGDAL_USE_JPEG_INTERNAL=OFF \
  -DGDAL_USE_PNG_INTERNAL=OFF \
  -DGDAL_USE_GEOTIFF_INTERNAL=ON \
  -DGDAL_USE_GIF_INTERNAL=ON \
  -DGDAL_USE_JSONC_INTERNAL=ON \
  -DGDAL_USE_LERC_INTERNAL=ON \
  -DGDAL_USE_QHULL_INTERNAL=ON \
  -DGDAL_USE_SHAPELIB_INTERNAL=ON \
  -DEMBED_RESOURCE_FILES=ON \
  "-DCMAKE_C_FLAGS=${CFLAGS:-} ${pc_cflags}" \
  "-DCMAKE_CXX_FLAGS=${CXXFLAGS:-} ${pc_cflags}" \
  "-DCMAKE_C_STANDARD_LIBRARIES=${pc_libs}" \
  "-DCMAKE_CXX_STANDARD_LIBRARIES=${pc_libs}" \
  -DMYSQL_INCLUDE_DIR="$z/include/mariadb" \
  -DMYSQL_LIBRARY="$z/lib/libmariadbclient.a"
c=_build/CMakeCache.txt
grep -E '^(GDAL_USE_[A-Z0-9_]*|EMBED_RESOURCE_FILES|IS_SHARP_EMBED_AVAILABLE_RES|[A-Za-z0-9_]*_(DIR|INCLUDE_DIRS?|LIBRARY[A-Z_]*)):' "$c" || true
for k in GDAL_USE_GEOS GDAL_USE_SQLITE3 GDAL_USE_EXPAT GDAL_USE_ZLIB EMBED_RESOURCE_FILES $(printf 'GDAL_USE_%s ' $ext); do
  grep -q "^${k}:BOOL=ON$" "$c" || { echo "zig-gdal: ${k} is not ON" >&2; exit 1; }
done
grep -q '^GDAL_USE_ZLIB_INTERNAL:BOOL=OFF$' "$c"
grep -Eq '^GDAL_USE_ICONV:[A-Z]+=OFF$' "$c"
# every library and include dir CMake found is in the sub-prefix (the
# toolchain file looks only there; this guards against a host copy)
while IFS= read -r l; do
  p=${l#*=}
  case "$p" in
    "${ZIG_LIBS_PREFIX}"/*) ;;
    *) echo "zig-gdal: ${l} is not in ${ZIG_LIBS_PREFIX}" >&2; exit 1 ;;
  esac
done < <(grep -E "^[A-Za-z0-9_]*_(LIBRARY|LIBRARY_RELEASE|INCLUDE_DIR|DIR):(FILE)?PATH=/" "$c" || true)

cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
# lib<n>.a only; no gdal-config (bin/), plugins dir, man pages or bash
# completions (installed even with BUILD_APPS=OFF)
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/lib/gdalplugins" "$z/share/man" "$z/share/doc" "$z/share/bash-completion"
ls -l "$z/lib/libgdal.a"

# gdal.pc as GDAL writes it is not usable here: prefix comes through
# CONFIG_INST_PREFIX and Libs (static build) lists the dependencies as
# absolute archive paths of the host prefix. It is written anew from the
# link interface CMake computed (the words of CONFIG_INST_LIBS): the
# zig-libs dependencies become Requires (their own closed .pc files), the
# remaining -l words (and -pthread) are the system libraries libgdal.a
# needs (Windows: GDAL writes ole32 and shell32 as -lole32.lib
# -lshell32.lib, MSVC names, as MXE also fixes, normalised to -lole32
# -lshell32); C++ runtime words CMake may list on linux and macOS are left
# out: -lc++ lets a C program link through `pkgconf --libs gdal` alone
# (zig links its own libc++ for it).
pc="$z/lib/pkgconfig/gdal.pc"
echo "zig-gdal: gdal.pc as installed:"; cat "$pc"
inst_libs=$(sed -n 's/^CONFIG_INST_LIBS=//p' "$pc")
syslibs=""
for w in $inst_libs; do
  case "$w" in
    -L*|-lgdal|"") ;;
    # a zig-* archive of the sub-prefix, by path or as -l<name>: its own
    # closed .pc in Requires covers it (and its dependencies)
    "$z"/lib/lib*.a) ;;
    -l*) [ -f "$z/lib/lib${w#-l}.a" ] && continue
         case "$w" in -l*.lib) [ -f "$z/lib/lib$(basename "${w#-l}" .lib).a" ] && continue ;; esac
         ;;&
    -lc++|-lc++abi|-lunwind|-lc|-lgcc|-lgcc_s|-lgcc_eh) ;;
    -l/*/libc++.a|-l/*/libc++abi.a|-l/*/libunwind.a|/*/libc++.a|/*/libc++abi.a|/*/libunwind.a) ;;
    -lstdc++) echo "zig-gdal: libstdc++ in CONFIG_INST_LIBS" >&2; exit 1 ;;
    -pthread) case " $syslibs " in *" $w "*) ;; *) syslibs="$syslibs $w" ;; esac ;;
    -l*.lib) w=${w%.lib} ;&
    -l*) case " $syslibs " in *" $w "*) ;; *) syslibs="$syslibs $w" ;; esac ;;
    *) echo "zig-gdal: unexpected word in CONFIG_INST_LIBS: $w" >&2; exit 1 ;;
  esac
done
echo "zig-gdal: system libraries from the link interface:${syslibs}"
cat > "$pc" <<PC
prefix=${z}
exec_prefix=\${prefix}
libdir=\${exec_prefix}/lib
includedir=\${prefix}/include
datadir=\${prefix}/share/gdal

Name: libgdal
Description: Geospatial Data Abstraction Library
Version: ${PKG_VERSION}
Requires: ${requires}
Libs: -L\${libdir} -lgdal -lc++${syslibs}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "$pc"
echo "zig-gdal: gdal.pc closed:"; cat "$pc"

# No CMake package config (lib/cmake/gdal): gdal.pc is the interface
# (DESIGN 5.5), and the config would find_dependency(PROJ) through a CMake
# config or FindPROJ module that zig-proj does not ship.
rm -rf "$z/lib/cmake/gdal"
rmdir "$z/lib/cmake" 2>/dev/null || true
# no build path in the generated header (cpl_config.h: GDAL_PREFIX is gone
# with the patch)
if grep -l -e "${PREFIX}" -e "${BUILD_PREFIX}" -e "${SRC_DIR}" "$z/include/cpl_config.h"; then
  echo "zig-gdal: installed headers name build paths" >&2; exit 1
fi
install -Dm644 LICENSE.TXT "$z/licenses/gdal/LICENSE.TXT"
# Notices of code in libgdal.a that LICENSE.TXT does not carry (slice13
# D437). Licence files shipped beside the internal copies: json-c (MIT,
# Metaparadigm, Eric Haszlakiewicz), giflib (MIT), LERC (third_party/LercLib,
# also the MRF LERC v1 codec: Apache-2.0 with Esri's patent NOTICE; its
# LICENSE is also the Apache-2.0 text for MRF's Esri files and
# ogr_recordbatch.h), flatbuffers (Google, Apache-2.0, header-only in the
# FlatGeobuf driver), PMTiles (Protomaps, BSD-3-Clause), fast_float (MIT,
# GDAL's choice per PROVENANCE.TXT), Qhull (its licence asks for this
# file; LICENSE.TXT has an older variant of the text) and the README of
# IJG libjpeg 6b, built as the internal 12-bit libjpeg (LEGAL ISSUES).
# Notices that exist only in source header comments, cut by line range:
# libtiff 4.7.2 (HPND-style: Sam Leffler and Silicon Graphics, Pixar, Greg
# Ward Larson, Joris Van Damme and AWare Systems, Mapbox, Planet Labs,
# Andrey Kiselev, Even Rouault; the fax3 decoder after Frank D. Cringle;
# the AIG driver's copy of it in aigccitt.c), the Berkeley notice of
# libtiff's LZW codec (old BSD, with its acknowledgement clause),
# libgeotiff (Niles D. Ritter; the Warmerdam parts MIT), giflib's and
# json-c's copyright holders (SPDX and header lines), argparse (Pranav
# Srinivas Kumar, MIT), PostgreSQL code in the PG driver (PostgreSQL
# licence), the L.A.S. Inc RPF TOC code and the 3i SWQ evaluator (HPND),
# the Zarr driver's UCS-4 helpers after fontconfig (Keith Packard, HPND),
# cpl_recode and its FLTK utf.c code (Bill Spitzak and others, ISC),
# LRUCache11 (Saurav Mohapatra, ISC-style), ulib's SHA-256 (Zilong Tan,
# MIT), GRASS's CRS.C (Michigan State University, MIT), and sse2neon
# (MIT), compiled through gdalsse_priv.h on the arm64 targets only
# (installed on every subdir, one file list).
lic="$z/licenses/gdal"
# nt <file> <first> <last> <text in first> <text in last>: lines
# first-last of a source file after a "==> file (lines a-b) <==" line;
# fails unless the two boundary lines hold the given texts
nt() {
  case "$(sed -n "${2}p" "$1")" in *"$4"*) ;; *) echo "zig-gdal: $1:$2 does not hold '$4'" >&2; exit 1 ;; esac
  case "$(sed -n "${3}p" "$1")" in *"$5"*) ;; *) echo "zig-gdal: $1:$3 does not hold '$5'" >&2; exit 1 ;; esac
  printf '==> %s (lines %s-%s) <==\n' "$1" "$2" "$3"; sed -n "${2},${3}p" "$1"; echo
}
t=frmts/gtiff/libtiff
end_tiff=' * OF THIS SOFTWARE.'
mkdir -p _lic
{ nt "$t/tif_aux.c" 2 22 ' * Copyright (c) 1991-1997 Sam Leffler' "$end_tiff"
  nt "$t/tif_lzw.c" 2 23 ' * Copyright (c) 1988-1997 Sam Leffler' "$end_tiff"
  nt "$t/tif_pixarlog.c" 2 22 ' * Copyright (c) 1996-1997 Sam Leffler' "$end_tiff"
  nt "$t/tif_luv.c" 2 22 ' * Copyright (c) 1997 Greg Ward Larson' "$end_tiff"
  nt "$t/tif_ojpeg.c" 26 37 '   Copyright (c) Joris Van Damme' '   OF THIS SOFTWARE.'
  nt "$t/tif_webp.c" 2 22 ' * Copyright (c) 2018, Mapbox' "$end_tiff"
  nt "$t/tif_zstd.c" 2 22 ' * Copyright (c) 2017, Planet Labs' "$end_tiff"
  nt "$t/tif_lzma.c" 2 21 ' * Copyright (c) 2010, Andrey Kiselev' "$end_tiff"
  nt "$t/tif_lerc.c" 2 22 ' * Copyright (c) 2018, Even Rouault' "$end_tiff"
  nt "$t/tif_fax3.c" 35 37 ' * Decoder support is derived, with permission,' 'Frank D. Cringle.'
  nt frmts/aigrid/aigccitt.c 3 32 ' * Project:  Arc/Info Binary Grid Translator' "$end_tiff"; } > _lic/libtiff-COPYRIGHT
{ nt "$t/tif_lzw.c" 29 36 ' * TIFF Library.' ' * The original Berkeley copyright notice appears below'
  nt "$t/tif_lzw.c" 1463 1480 ' * Copyright (c) 1985, 1986 The Regents of the University of California.' ' * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE.'; } > _lic/libtiff-lzw-Berkeley-NOTICE
{ nt frmts/gtiff/libgeotiff/geo_new.c 5 10 ' *    Written By: Niles D. Ritter.' ' *  notice accompanies any products derived therefrom.'
  nt frmts/gtiff/libgeotiff/geo_normalize.c 3 11 ' * Project:  libgeotiff' ' * SPDX-License-Identifier: MIT'; } > _lic/libgeotiff-NOTICE
j=ogr/ogrsf_frmts/geojson/libjson
{ nt "$j/json_tokener.c" 11 13 ' * Copyright (c) 2008-2009 Yahoo! Inc.' 'mit-license.php)'
  nt "$j/linkhash.c" 6 6 ' * Copyright (c) 2009 Hewlett-Packard' 'Hewlett-Packard'
  nt "$j/json_object_iterator.c" 5 5 '* Copyright (c) 2009-2012 Hewlett-Packard' 'Hewlett-Packard'; } > _lic/json-c-NOTICE
g=frmts/gif/giflib
grep -H 'SPDX-File' "$g/dgif_lib.c" "$g/egif_lib.c" "$g/gifalloc.c" "$g/gif_err.c" "$g/gif_hash.c" "$g/openbsd-reallocarray.c" > _lic/giflib-NOTICE
for k in 'Gershon Elber' 'Eric S. Raymond' 'Otto Moerbeek'; do
  grep -q "$k" _lic/giflib-NOTICE || { echo "zig-gdal: no '$k' in the SPDX lines of $g" >&2; exit 1; }
done
nt apps/argparse/argparse.hpp 8 29 'Licensed under the MIT License' 'SOFTWARE.' > _lic/argparse-NOTICE
nt ogr/ogrsf_frmts/pg/ogrpglayer.cpp 16 42 '/* Some functions have been extracted from PostgreSQL code base' '*/' > _lic/pg-PostgreSQL-NOTICE
nt frmts/nitf/rpftocfile.cpp 14 28 '/* Portions of code are placed under the following copyright' ' */' > _lic/nitf-rpftocfile-NOTICE
nt ogr/swq.cpp 8 19 ' * Copyright (C) 2001 Information Interoperability Institute (3i)' ' * It is provided "as is" without express or implied warranty.' > _lic/swq-3i-NOTICE
{ nt frmts/zarr/ucs4_utf8.hpp 2 20 '2000 Keith Packard' ' * PERFORMANCE OF THIS SOFTWARE.'
  nt frmts/zarr/ucs4_utf8.hpp 23 24 '// Adapted from FcUcs4ToUtf8' 'fontconfig/blob/master/src/fcstr.c'; } > _lic/zarr-ucs4_utf8-NOTICE
{ nt port/cpl_recode_stub.cpp 10 29 ' * The bulk of this code is derived from the utf.c module from FLTK.' ' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.'
  nt port/cpl_recode.cpp 9 23 ' * Copyright (c) 2011, Andrey Kiselev' ' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.'; } > _lic/port-cpl_recode-NOTICE
nt port/cpl_mem_cache.h 2 29 ' * LRUCache11 - a templated C++11' ' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.' > _lic/lrucache11-NOTICE
nt port/cpl_sha256.cpp 1 33 '/* CPL_SHA256* functions derived from' ' *  Allan Saddi' > _lic/port-cpl_sha256-NOTICE
nt alg/gdal_crs.cpp 12 51 '    CRS.C - Center for Remote Sensing rectification routines' '    DEALINGS IN THE SOFTWARE.' > _lic/alg-gdal_crs-NOTICE
nt gcore/sse2neon.h 5 25 ' * sse2neon is freely redistributable under the MIT License.' ' * SOFTWARE.' > _lic/sse2neon-NOTICE
for f in libtiff-COPYRIGHT libtiff-lzw-Berkeley-NOTICE libgeotiff-NOTICE json-c-NOTICE giflib-NOTICE \
  argparse-NOTICE pg-PostgreSQL-NOTICE nitf-rpftocfile-NOTICE swq-3i-NOTICE zarr-ucs4_utf8-NOTICE \
  port-cpl_recode-NOTICE lrucache11-NOTICE port-cpl_sha256-NOTICE alg-gdal_crs-NOTICE sse2neon-NOTICE; do
  install -Dm644 "_lic/${f}" "${lic}/${f}"
done
install -Dm644 frmts/jpeg/libjpeg/README "${lic}/libjpeg12-README"
install -Dm644 "$j/COPYING" "${lic}/json-c-COPYING"
install -Dm644 "$g/COPYING" "${lic}/giflib-COPYING"
install -Dm644 third_party/LercLib/LICENSE "${lic}/LercLib-LICENSE"
install -Dm644 third_party/LercLib/NOTICE "${lic}/LercLib-NOTICE"
install -Dm644 ogr/ogrsf_frmts/flatgeobuf/flatbuffers/LICENSE "${lic}/flatbuffers-LICENSE"
install -Dm644 ogr/ogrsf_frmts/pmtiles/pmtiles/LICENSE "${lic}/pmtiles-LICENSE"
install -Dm644 third_party/fast_float/LICENSE-MIT "${lic}/fast_float-LICENSE-MIT"
install -Dm644 alg/internal_libqhull/COPYING.txt "${lic}/qhull-COPYING.txt"
# libdivide (header-only, third_party/libdivide/libdivide.h, in the VRT
# pixel functions and the NITF CADRG writer; Zlib OR BSL-1.0) (slice13
# D437)
install -Dm644 third_party/libdivide/LICENSE.txt "${lic}/libdivide-LICENSE.txt"
# The IRIS driver's GeodesicCalculation, ported from Chris Veness's
# Javascript under CC-BY 3.0, whose terms keep the copyright notice and
# the link (the file head and the comment above the function) (slice13
# D437). The tarball has no CC-BY 3.0 text: the recipe's CC-BY-3.0.txt is
# the SPDX License List v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/CC-BY-3.0.txt,
# sha256 e6bc9e9c474700b708f568bac9e5a8a9bcb2b1dad53442f5ba449fcb848b8e76).
{ nt frmts/iris/irisdataset.cpp 6 7 ' *           Portions are adapted from code copyright (C) 2005-2012' ' *           Chris Veness under a CC-BY 3.0 licence'
  nt frmts/iris/irisdataset.cpp 600 617 '/* The geotransform in Mercator projection must be calculated transforming' '/*       http://www.ngs.noaa.gov/PUBS_LIB/inverse.pdf */'; } > _lic/iris-Veness-NOTICE
echo "e6bc9e9c474700b708f568bac9e5a8a9bcb2b1dad53442f5ba449fcb848b8e76  ${RECIPE_DIR}/CC-BY-3.0.txt" | sha256sum -c - \
  || { echo "zig-gdal: the recipe's CC-BY-3.0.txt is not the SPDX v3.29.0 text" >&2; exit 1; }
install -Dm644 _lic/iris-Veness-NOTICE "${lic}/iris-Veness-NOTICE"
install -Dm644 "${RECIPE_DIR}/CC-BY-3.0.txt" "${lic}/CC-BY-3.0.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
