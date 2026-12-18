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

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
