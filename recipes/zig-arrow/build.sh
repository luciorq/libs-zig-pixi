#!/usr/bin/env bash
# Arrow C++'s own CMake build (D1, cpp/), static only (D3), into the
# sub-prefix (D2). Every third-party library comes from a zig-* package in
# the host env (ARROW_DEPENDENCY_SOURCE=SYSTEM, slice4 D136); xsimd and
# rapidjson are header-only build inputs installed into a build-local
# prefix first (D139). The feature set is CRAN's Windows libarrow
# (ci/scripts/PKGBUILD) without S3 and GCS; mimalloc from the zig-mimalloc
# package (slice5 D150, patch 0002), not Arrow's vendored build.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-arrow: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-arrow: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
hdr="$SRC_DIR/_hdr"

# xsimd (Arrow's CPU feature detection and SIMD kernels) and rapidjson
# (ARROW_JSON): headers and CMake config files only, never installed in
# the package. Arrow uses them inside its own sources (neither is a
# runtime dependency of its exported targets).
cmake -S _hdr-src/xsimd -B _hdr-build/xsimd ${CMAKE_ARGS} \
  -DCMAKE_INSTALL_PREFIX="$hdr" -DBUILD_TESTS=OFF
cmake --install _hdr-build/xsimd
# rapidjson: its CMakeLists.txt predates CMake 3.5 (CMake 4 refuses it).
# Its headers and a minimal RapidJSONConfig.cmake, found as RapidJSON_DIR:
# Arrow's FindRapidJSONAlt tries that config first. Its header-path
# fallback does not work here: on a WIN32 target it runs `cygpath` on any
# path starting with "/" (MSYS2), which on linux leaves the path empty.
mkdir -p "$hdr/include"
cp -r _hdr-src/rapidjson/include/rapidjson "$hdr/include/"
rj="$hdr/lib/cmake/RapidJSON"
mkdir -p "$rj"
rjv=$(sed -n 's/^#define RAPIDJSON_\(MAJOR\|MINOR\|PATCH\)_VERSION \([0-9]*\)$/\2/p' "$hdr/include/rapidjson/rapidjson.h" | paste -sd.)
[ "$rjv" = 1.1.0 ] || { echo "zig-arrow: rapidjson.h says version '$rjv'" >&2; exit 1; }
cat > "$rj/RapidJSONConfig.cmake" <<'EOF'
# header-only rapidjson for zig-arrow's build (not installed)
get_filename_component(RapidJSON_INCLUDE_DIRS "${CMAKE_CURRENT_LIST_DIR}/../../../include" ABSOLUTE)
set(RAPIDJSON_INCLUDE_DIRS "${RapidJSON_INCLUDE_DIRS}")
EOF
cat > "$rj/RapidJSONConfigVersion.cmake" <<EOF
set(PACKAGE_VERSION "$rjv")
if(PACKAGE_FIND_VERSION VERSION_GREATER PACKAGE_VERSION)
  set(PACKAGE_VERSION_COMPATIBLE FALSE)
else()
  set(PACKAGE_VERSION_COMPATIBLE TRUE)
endif()
EOF
# Boost's headers (thrift's TProtocol.h, through parquet): boost's CMake
# tarball keeps them per library under libs/; one include tree, as
# zig-thrift's build.sh, never installed. Arrow's CMake policy range sets
# CMP0167 NEW (no FindBoost module), so find_package(Boost) needs a
# BoostConfig.cmake: a minimal one for the headers (Boost::headers).
IFS=. read -r b_major b_minor b_patch <<<"${BOOST_VERSION}"
grep -q "^#define BOOST_VERSION $((b_major * 100000 + b_minor * 100 + b_patch))$" _hdr-src/boost/libs/config/include/boost/version.hpp \
  || { echo "zig-arrow: _hdr-src/boost is not Boost ${BOOST_VERSION}" >&2; exit 1; }
mkdir -p "$hdr/include"
find _hdr-src/boost/libs -type d -path '*/include/boost' -prune -exec cp -r {} "$hdr/include/" \;
bc="$hdr/lib/cmake/Boost-${BOOST_VERSION}"
mkdir -p "$bc"
cat > "$bc/BoostConfig.cmake" <<'EOF'
# header-only Boost for zig-arrow's build (not installed)
get_filename_component(_boost_inc "${CMAKE_CURRENT_LIST_DIR}/../../../include" ABSOLUTE)
set(Boost_VERSION "${PACKAGE_VERSION}")
set(Boost_INCLUDE_DIRS "${_boost_inc}")
set(Boost_INCLUDE_DIR "${_boost_inc}")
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

# Options as CRAN's r-libarrow-windows (ci/scripts/PKGBUILD) where they
# apply: compute, acero, dataset, filesystem, csv, json, parquet; every
# codec (lz4, snappy, zlib, zstd, brotli, bz2) and re2/utf8proc on, all as
# static SYSTEM packages; CMAKE_UNITY_BUILD off ("some compute
# functionality segfaults"); mimalloc (as CRAN's libarrow) through
# patch 0002, no jemalloc; no S3/GCS/Azure;
# no parquet encryption (it needs OpenSSL; R's arrow does not expose it).
# ARROW_PACKAGE_KIND makes the build say what it is in arrow::GetBuildInfo.
# ARROW_GIT_ID and ARROW_GIT_DESCRIPTION: left empty, Arrow's CMake asks
# `git log` / `git describe` in cpp/, and git walks up to any repository
# around the build directory: the published builds 1 carry libs-zig-pixi's
# own commit (ArrowOptions.cmake and arrow::GetBuildInfo().git_id; CI
# builds inside the repository checkout), omega builds none. Git's search
# stops at the work directory, so both stay empty as in a release-tarball
# build (CRAN's libarrow).
export GIT_CEILING_DIRECTORIES="$(dirname "${SRC_DIR}")"
cmake -S cpp -B _build ${CMAKE_ARGS} -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DBoost_DIR="$bc" \
  -DRapidJSON_DIR="$rj" \
  -Dxsimd_DIR="$hdr/share/cmake/xsimd" \
  -DARROW_BOOST_REQUIRE_LIBRARY=OFF \
  -DCMAKE_UNITY_BUILD=OFF \
  -DCMAKE_DISABLE_PRECOMPILE_HEADERS=ON \
  -DARROW_BUILD_SHARED=OFF \
  -DARROW_BUILD_STATIC=ON \
  -DARROW_BUILD_TESTS=OFF \
  -DARROW_BUILD_BENCHMARKS=OFF \
  -DARROW_BUILD_EXAMPLES=OFF \
  -DARROW_BUILD_UTILITIES=OFF \
  -DARROW_BUILD_INTEGRATION=OFF \
  -DARROW_DEPENDENCY_SOURCE=SYSTEM \
  -DARROW_DEPENDENCY_USE_SHARED=OFF \
  -DARROW_PACKAGE_KIND=zig-libs \
  -DARROW_ACERO=ON \
  -DARROW_COMPUTE=ON \
  -DARROW_CSV=ON \
  -DARROW_DATASET=ON \
  -DARROW_FILESYSTEM=ON \
  -DARROW_JSON=ON \
  -DARROW_PARQUET=ON \
  -DPARQUET_REQUIRE_ENCRYPTION=OFF \
  -DARROW_S3=OFF \
  -DARROW_GCS=OFF \
  -DARROW_AZURE=OFF \
  -DARROW_HDFS=OFF \
  -DARROW_FLIGHT=OFF \
  -DARROW_GANDIVA=OFF \
  -DARROW_SUBSTRAIT=OFF \
  -DARROW_ORC=OFF \
  -DARROW_IPC=ON \
  -DARROW_JEMALLOC=OFF \
  -DARROW_MIMALLOC=ON \
  -DARROW_USE_GLOG=OFF \
  -DARROW_WITH_BACKTRACE=OFF \
  -DARROW_WITH_OPENTELEMETRY=OFF \
  -DARROW_WITH_BROTLI=ON \
  -DARROW_WITH_BZ2=ON \
  -DARROW_WITH_LZ4=ON \
  -DARROW_WITH_SNAPPY=ON \
  -DARROW_WITH_ZLIB=ON \
  -DARROW_WITH_ZSTD=ON \
  -DARROW_WITH_RE2=ON \
  -DARROW_WITH_UTF8PROC=ON \
  -DARROW_LZ4_USE_SHARED=OFF \
  -DARROW_SNAPPY_USE_SHARED=OFF \
  -DARROW_UTF8PROC_USE_SHARED=OFF \
  -DARROW_ZSTD_USE_SHARED=OFF \
  -DARROW_BROTLI_USE_SHARED=OFF \
  -DARROW_BZ2_USE_SHARED=OFF \
  -DARROW_THRIFT_USE_SHARED=OFF \
  -DARROW_RE2_LINKAGE=static
# patch 0002: mimalloc comes from mimalloc.pc; the vendored path would
# add an ExternalProject (a download) named mimalloc_ep
grep -q '^MIMALLOC_FOUND:INTERNAL=1$' _build/CMakeCache.txt \
  || { echo "zig-arrow: mimalloc.pc was not found" >&2; exit 1; }
! grep -q 'mimalloc_ep' _build/build.ninja \
  || { echo "zig-arrow: Arrow configured its vendored mimalloc (mimalloc_ep)" >&2; exit 1; }
cmake --build _build
cmake --install _build

grep -q '^set(ARROW_GIT_ID "")$' "$z/lib/cmake/Arrow/ArrowOptions.cmake" \
  && grep -q '^set(ARROW_GIT_DESCRIPTION "")$' "$z/lib/cmake/Arrow/ArrowOptions.cmake" \
  || { echo "zig-arrow: a git id or description in ArrowOptions.cmake:" >&2; grep ARROW_GIT "$z/lib/cmake/Arrow/ArrowOptions.cmake" >&2; exit 1; }
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# share/arrow/gdb (a gdb pretty-printer) and share/doc/arrow (copies of the
# licence files, kept under licenses/arrow/ below): not for consumers
rm -rf "$z/share"
[ ! -e "$z/lib/libarrow_bundled_dependencies.a" ] \
  || { echo "zig-arrow: Arrow bundled a dependency (libarrow_bundled_dependencies.a)" >&2; exit 1; }

# The .pc files. CRAN's arrow configure.win asks pkg-config (without
# --static) for arrow, parquet, arrow-compute, arrow-acero and
# arrow-dataset, and compiles with CRAN's five static defines. Arrow's
# static .pc files carry ARROW_STATIC (and the others) only in
# Cflags.private and the zig-* modules only in Requires.private; close-pc
# folds both into the public fields (CONTRACT 3). Every module the closure
# names must be a zig-libs module: pkgconf resolves them in the test.
pcd="$z/lib/pkgconfig"
# libarrow.a and libparquet.a call simdjson (util/simdjson_internal.cc,
# the JSON reader, parquet's variant/geospatial JSON), but Arrow names it
# only in its CMake export (ARROW_STATIC_INSTALL_INTERFACE_LIBS), never in
# arrow.pc: add zig-simdjson's module to arrow.pc's Requires (parquet.pc
# requires arrow)
grep -q '^Requires:.*liburiparser' "$pcd/arrow.pc" && ! grep -q '^Requires:.*simdjson' "$pcd/arrow.pc" \
  || { echo "zig-arrow: arrow.pc's Requires changed:" >&2; cat "$pcd/arrow.pc" >&2; exit 1; }
sed -i 's/^\(Requires:.*\)$/\1 simdjson/' "$pcd/arrow.pc"
# patch 0002 names zig-mimalloc's module in arrow.pc's Requires
grep -q '^Requires:.* mimalloc\( \|$\)' "$pcd/arrow.pc" \
  || { echo "zig-arrow: arrow.pc does not require mimalloc:" >&2; cat "$pcd/arrow.pc" >&2; exit 1; }
# libarrow.a imports CoTaskMemFree (ole32) on Windows, which zig does not
# link by default and Arrow's CMake export does not name (R's arrow adds
# -lole32 itself in configure.win; other consumers would not): in
# arrow.pc's Libs. On linux and macOS arrow.pc's Libs.private (the thread
# library and -ldl as Arrow's CMake found them) is folded in as it is.
echo "zig-arrow: arrow.pc as installed:"; cat "$pcd/arrow.pc"
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lole32" "$pcd/arrow.pc" ;;
  *) zig-toolchain close-pc "$pcd/arrow.pc" ;;
esac
echo "zig-arrow: arrow.pc closed:"; cat "$pcd/arrow.pc"
pcs=()
for f in "$pcd"/arrow-*.pc "$pcd"/parquet.pc; do pcs+=("$f"); done
zig-toolchain close-pc "${pcs[@]}"
for md in arrow:-DARROW_STATIC parquet:-DPARQUET_STATIC arrow-compute:-DARROW_COMPUTE_STATIC \
          arrow-acero:-DARROW_ACERO_STATIC arrow-dataset:-DARROW_DS_STATIC; do
  m=${md%%:*} d=${md#*:}
  grep -q -- "^Cflags:.*$d" "$pcd/$m.pc" \
    || { echo "zig-arrow: $m.pc lacks $d:" >&2; cat "$pcd/$m.pc" >&2; exit 1; }
done

install -Dm644 LICENSE.txt "$z/licenses/arrow/LICENSE.txt"
install -Dm644 NOTICE.txt "$z/licenses/arrow/NOTICE.txt"
# Notices of code in the archives that LICENSE.txt and NOTICE.txt do not
# carry (slice13 D437): xsimd (BSD-3-Clause), a build-only header library
# instantiated into libarrow, libarrow_compute, libarrow_acero and
# libparquet (bpacking_simd_*, byte_stream_split_internal_avx2,
# bloom_filter_avx2); and util/crc32.cc in libarrow.a, after Stephan
# Brumme's crc32 (zlib-style) as adapted in Cyrus IMAP (Carnegie Mellon
# University, BSD-style with an acknowledgment clause), a notice that
# exists only in the source file's header comment (lines 18-87)
install -Dm644 _hdr-src/xsimd/LICENSE "$z/licenses/arrow/xsimd-LICENSE"
crc=cpp/src/arrow/util/crc32.cc
[ "$(sed -n '19p' "$crc")" = ' * crc32.c' ] && [ "$(sed -n '86p' "$crc")" = ' * https://github.com/cyrusimap/cyrus-imapd/blob/master/lib/crc32.c' ] \
  || { echo "zig-arrow: $crc lines 18-87 are not the Brumme, CMU and cyrus-imapd notices" >&2; exit 1; }
mkdir -p _lic
sed -n '18,87p' "$crc" > _lic/crc32-NOTICE
install -Dm644 _lic/crc32-NOTICE "$z/licenses/arrow/crc32-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
