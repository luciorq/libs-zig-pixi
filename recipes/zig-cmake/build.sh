#!/usr/bin/env bash
# CMake's own CMake build (PoC for r-zig-pixi: a zig-built cmake to replace
# Kitware's binaries), cross-compiled with zig-toolchain, into the
# sub-prefix: bin/cmake and share/cmake-<maj>.<min>/ only. Third-party
# libraries from zig-* packages where libs builds them (curl, libarchive,
# libuv, expat, zlib, zstd, xz, bzip2, nghttp2), CMake's bundled copies for
# the rest (jsoncpp, librhash, cppdap, kwiml).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-cmake: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-cmake: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# the zig-* libraries are static: their pkg-config closure goes into every
# link line, their static defines (CURL_STATICLIB, LIBARCHIVE_STATIC,
# XML_STATIC, LZMA_API_STATIC, ...) into every compile; CMake's find
# modules locate the archives but add neither
mods="libcurl libarchive libuv expat zlib libzstd liblzma bzip2 libnghttp2"
pc_cflags=$(pkg-config --cflags $mods)
pc_libs=$(pkg-config --libs $mods)
# Windows: CMake's Visual Studio setup helper (COM) needs oleaut32
# (SysFreeString, SafeArrayDestroy), which its MinGW link leaves out
case "${target_platform}" in win-*) pc_libs="$pc_libs -lole32 -loleaut32" ;; esac
echo "zig-cmake: cflags: $pc_cflags"; echo "zig-cmake: libs: $pc_libs"

# macOS: without CoreFoundation and CoreServices (zig ships no Apple
# frameworks, slice7 D172): patch 0001's CMake_NO_COREFOUNDATION
case "${target_platform}" in osx-*) nocf=ON ;; *) nocf=OFF ;; esac
start=$(date +%s)
cmake -S . -B _build ${CMAKE_ARGS} -G Ninja \
  -DCMake_NO_COREFOUNDATION=$nocf \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="${CFLAGS:-} $pc_cflags" \
  -DCMAKE_CXX_FLAGS="${CXXFLAGS:-} $pc_cflags" \
  -DCMAKE_C_STANDARD_LIBRARIES="$pc_libs" \
  -DCMAKE_CXX_STANDARD_LIBRARIES="$pc_libs" \
  -DBUILD_TESTING=OFF \
  -DBUILD_CursesDialog=OFF \
  -DBUILD_QtDialog=OFF \
  -DCMake_BUILD_LTO=OFF \
  -DCMAKE_USE_OPENSSL=OFF \
  -DCMAKE_USE_SYSTEM_CURL=ON \
  -DCMAKE_USE_SYSTEM_LIBARCHIVE=ON \
  -DCMAKE_USE_SYSTEM_LIBUV=ON \
  -DCMAKE_USE_SYSTEM_EXPAT=ON \
  -DCMAKE_USE_SYSTEM_ZLIB=ON \
  -DCMAKE_USE_SYSTEM_ZSTD=ON \
  -DCMAKE_USE_SYSTEM_LIBLZMA=ON \
  -DCMAKE_USE_SYSTEM_BZIP2=ON \
  -DCMAKE_USE_SYSTEM_NGHTTP2=ON \
  -DCMAKE_USE_SYSTEM_JSONCPP=OFF \
  -DCMAKE_USE_SYSTEM_LIBRHASH=OFF \
  -DCMAKE_USE_SYSTEM_CPPDAP=OFF \
  -DCMAKE_USE_SYSTEM_FORM=OFF \
  -DCMAKE_DOC_DIR=share/doc/cmake \
  -DCMAKE_DATA_DIR=share/cmake-${PKG_VERSION%.*}
# the cmake program only (not ctest, cpack: cpack's macOS generators need
# CoreServices), installed by hand: bin/cmake and the data CMake reads at
# run time, share/cmake-<maj>.<min>/{Modules,Templates} (CMAKE_ROOT)
cmake --build _build --target cmake
echo "zig-cmake: build seconds: $(( $(date +%s) - start ))"
z="${ZIG_LIBS_PREFIX}"
exe=; case "${target_platform}" in win-*) exe=.exe ;; esac
install -Dm755 "_build/bin/cmake$exe" "$z/bin/cmake$exe"
data="$z/share/cmake-${PKG_VERSION%.*}"
mkdir -p "$data"
cp -R Modules Templates "$data/"
mkdir -p "$z/licenses/cmake"
cp LICENSE.rst "$z/licenses/cmake/"; cp -R Licenses "$z/licenses/cmake/Licenses"
ls -la "$z/bin"; du -sh "$z/bin" "$z/share" "$z/licenses"
zig-toolchain provenance
