#!/usr/bin/env bash
# thrift's own CMake build (D1), the C++ library only, static (D3), into
# the sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-thrift: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-thrift: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# Boost headers (slice4 D139): boost's CMake tarball keeps each library's
# headers in libs/<lib>/include/boost (libs/numeric/<lib>/... too). One
# include tree for FindBoost (thrift's BoostMacros.cmake: FindBoost
# module, no BoostConfig), built here and never installed.
IFS=. read -r b_major b_minor b_patch <<<"${BOOST_VERSION}"
grep -q "^#define BOOST_VERSION $((b_major * 100000 + b_minor * 100 + b_patch))$" boost-src/libs/config/include/boost/version.hpp \
  || { echo "zig-thrift: boost-src is not Boost ${BOOST_VERSION}" >&2; exit 1; }
mkdir -p _boost
find boost-src/libs -type d -path '*/include/boost' -prune -exec cp -r {} _boost/ \;

# Arrow's bundled thrift (build_thrift): C++ only, no compiler, tutorials,
# libevent (libthriftnb), zlib (libthriftz), OpenSSL, Qt or other
# languages. C++17, as Arrow and zig-abseil. Boost_INCLUDE_DIR is the
# tree above (the toolchain file confines find_path to the sub-prefix).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_CXX_STANDARD=17 \
  -DBoost_INCLUDE_DIR="${SRC_DIR}/_boost" \
  -DBUILD_COMPILER=OFF \
  -DBUILD_LIBRARIES=ON \
  -DBUILD_TESTING=OFF \
  -DBUILD_TUTORIALS=OFF \
  -DWITH_CPP=ON \
  -DWITH_C_GLIB=OFF \
  -DWITH_JAVA=OFF \
  -DWITH_JAVASCRIPT=OFF \
  -DWITH_NODEJS=OFF \
  -DWITH_PYTHON=OFF \
  -DWITH_LIBEVENT=OFF \
  -DWITH_ZLIB=OFF \
  -DWITH_QT5=OFF \
  -DWITH_OPENSSL=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"
# the generated thrift/config.h is installed: no build path in it
! grep -n -E 'rattler-build_|/bld/|_boost' "$z/include/thrift/config.h" \
  || { echo "zig-thrift: a build path in thrift/config.h" >&2; exit 1; }

# thrift.pc has only -lthrift. libthrift.a's Windows imports: ws2_32
# (sockets; thrift's CMake links it), advapi32 (TPipeServer's security
# descriptors), shlwapi (StrStrIA in TPipeServer); thrift/windows/config.h
# names them with #pragma comment(lib) for MSVC only. On linux and macOS
# thrift's CMake links pthread, which its .pc does not name: kept as built
# (slice7 D199; zig links libpthread into every glibc program).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lws2_32 -ladvapi32 -lshlwapi" "$z/lib/pkgconfig/thrift.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/thrift.pc" ;;
esac
install -Dm644 LICENSE "$z/licenses/thrift/LICENSE"
install -Dm644 NOTICE "$z/licenses/thrift/NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
