#!/usr/bin/env bash
# zstd's own CMake build (D1; build/cmake), static only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-zstd: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-zstd: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# ZSTD_MULTITHREAD_SUPPORT is ON by default (not Android): on _WIN32
# lib/common/threading.h uses Windows threads, so libzstd.pc gets no
# -pthread and nothing to link beyond libzstd.a. On linux and macOS it
# uses pthreads; CMake's FindThreads finds pthread_create in zig's libc
# (CMAKE_HAVE_LIBC_PTHREAD), so libzstd.pc again lists nothing beyond
# -lzstd (zig links glibc's libpthread stub with libc).
# x86_64 targets assemble lib/decompress/huf_decompress_amd64.S. CMake's
# ASM language reads ASMFLAGS, not CFLAGS, and zig cc emits DWARF by
# default, so on linux and macOS the object held the build paths without
# the activation's -g0 (pkgtest2 "holds a build path"). The Windows object
# holds none, and Windows keeps its published flags (unchanged archive).
case "${target_platform}" in
  win-*) ;;
  *) export ASMFLAGS="${CFLAGS}" ;;
esac
# ZSTD_LEGACY_SUPPORT stays at 1.6.0's default, off: no decoder for
# pre-v0.8 frames (1.5.x built it by default); no dependent reads them.
cmake -S build/cmake -B _build ${CMAKE_ARGS} \
  -DZSTD_BUILD_STATIC=ON \
  -DZSTD_BUILD_SHARED=OFF \
  -DZSTD_BUILD_PROGRAMS=OFF \
  -DZSTD_BUILD_TESTS=OFF \
  -DZSTD_BUILD_CONTRIB=OFF \
  -DZSTD_MULTITHREAD_SUPPORT=ON
cmake --build _build
cmake --install _build

# lib<n>.a only: with a MinGW compiler zstd's CMake names the static
# archive libzstd.a (zstd_static only for MSVC and clang-cl); no shared
# library is built, the .so/.dylib removal is a guard.
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share"

zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/libzstd.pc"
# dual licence: BSD-3-Clause (LICENSE) or GPL-2.0-only (COPYING)
install -Dm644 LICENSE "${ZIG_LIBS_PREFIX}/licenses/zstd/LICENSE"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/zstd/COPYING"
# libdivsufsort-lite (MIT, Yuta Mori; slice13 D437), divsufsort.c of the
# dictionary builder (cover.c, fastcover.c, zdict.c), is compiled into
# libzstd.a. Its notice exists only in the file's header: lines 2-24, the
# copyright and the MIT permission notice; the build fails if the lines
# are not those.
f=lib/dictBuilder/divsufsort.c
sed -n 2p "$f" | grep -qF 'divsufsort.c for libdivsufsort-lite' \
  && sed -n 3p "$f" | grep -qF 'Yuta Mori' \
  && sed -n 24p "$f" | grep -qF 'OTHER DEALINGS IN THE SOFTWARE.' \
  || { echo "zig-zstd: $f lines 2-24 are not the expected MIT notice" >&2; exit 1; }
sed -n '2,24p' "$f" > divsufsort-LICENSE
install -Dm644 divsufsort-LICENSE "${ZIG_LIBS_PREFIX}/licenses/zstd/divsufsort-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
