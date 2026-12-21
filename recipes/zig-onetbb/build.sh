#!/usr/bin/env bash
# oneTBB's own CMake build (D1), static (D3) and, from build 5, the shared
# libraries under lib/shared/ (slice10 D312), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-onetbb: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-onetbb: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# tbb and tbbmalloc, static (terra needs -ltbb12) and, from build 5
# (slice10 D312), shared under lib/shared/ for RcppParallel's system-TBB
# mode, which loads libtbb and libtbbmalloc at run time and links
# -ltbb -ltbbmalloc against TBB_LIB: a directory of its own, so -ltbb in
# lib/ still finds only the static archive. No tbbmalloc_proxy (it replaces
# the process allocator).
# TBB_ENABLE_IPO=OFF as the toolchain's CMAKE_INTERPROCEDURAL_OPTIMIZATION
# (oneTBB has its own switch, default ON, though it only acts on shared
# builds). The hwloc search is off already when cross-compiling.
# The linux shared libraries: oneTBB's version scripts name symbols the
# library does not define (ITT_DoOneTimeInitialization and others in
# lin64-tbbmalloc.def), which lld rejects by default; --undefined-version
# is GNU ld's behaviour.
tbbcmake() { # <build dir> <BUILD_SHARED_LIBS> <install prefix> [cmake args]
  cmake -S . -B "$1" ${CMAKE_ARGS} "${@:4}" \
    -DBUILD_SHARED_LIBS="$2" \
    -DCMAKE_INSTALL_PREFIX="$3" \
    -DTBB_TEST=OFF \
    -DTBB_STRICT=OFF \
    -DTBB_EXAMPLES=OFF \
    -DTBBMALLOC_BUILD=ON \
    -DTBBMALLOC_PROXY_BUILD=OFF \
    -DTBB_ENABLE_IPO=OFF \
    -DTBB_DISABLE_HWLOC_AUTOMATIC_SEARCH=ON \
    -DTBB_FILE_TRIM=ON
  cmake --build "$1"
  cmake --install "$1"
}
z="${ZIG_LIBS_PREFIX}"
tbbcmake _build OFF "$z"
# Windows: the shared libraries are tbb.dll and tbbmalloc.dll (no
# DLL prefix, patch 0003's TBB_WINDOWS_OUTPUT_NAME), with libtbb.dll.a and
# libtbbmalloc.dll.a, the names RcppParallel loads and links (D318).
case "${target_platform}" in
  linux-*) tbbcmake _build_shared ON "$SRC_DIR/_shared_install" -DCMAKE_SHARED_LINKER_FLAGS=-Wl,--undefined-version ;;
  win-*)
    # CMake's Windows-GNU platform file sets the DLL prefix "lib" after
    # the command line; a rules override (read last) clears it
    printf 'set(CMAKE_SHARED_LIBRARY_PREFIX "")\n' > "$SRC_DIR/_no_dll_prefix.cmake"
    tbbcmake _build_shared ON "$SRC_DIR/_shared_install" -DTBB_WINDOWS_OUTPUT_NAME=tbb \
      -DCMAKE_USER_MAKE_RULES_OVERRIDE="$SRC_DIR/_no_dll_prefix.cmake" ;;
  *) tbbcmake _build_shared ON "$SRC_DIR/_shared_install" ;;
esac

# lib<n>.a only in lib/. On Windows oneTBB already names the archive tbb12
# (OUTPUT_NAME tbb${TBB_BINARY_VERSION}), on linux and macOS tbb; fail
# loudly if that ever changes.
case "${target_platform}" in
  win-*) test -f "$z/lib/libtbb12.a" ;;
  *) test -f "$z/lib/libtbb.a" ;;
esac
test -f "$z/lib/libtbbmalloc.a"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share/doc"
rmdir "$z/share" 2>/dev/null || true

# the shared libraries with oneTBB's own names and links: linux
# libtbb.so.12* and libtbbmalloc.so.2* with their soname and dev links,
# macOS libtbb.12*.dylib and libtbbmalloc.2*.dylib (install names
# @rpath/...), Windows tbb.dll and tbbmalloc.dll with their import
# libraries libtbb.dll.a and libtbbmalloc.dll.a (D318)
sh="$SRC_DIR/_shared_install"; mkdir -p "$z/lib/shared"
case "${target_platform}" in
  win-*) cp "$sh"/bin/tbb.dll "$sh"/bin/tbbmalloc.dll "$sh"/lib/libtbb.dll.a "$sh"/lib/libtbbmalloc.dll.a "$z/lib/shared/" ;;
  osx-*) cp -P "$sh"/lib/libtbb.*dylib "$sh"/lib/libtbbmalloc.*dylib "$z/lib/shared/" ;;
  *) cp -P "$sh"/lib/libtbb.so* "$sh"/lib/libtbbmalloc.so* "$z/lib/shared/" ;;
esac
echo "zig-onetbb: shared:"; ls -la "$z/lib/shared"

# tbb.pc: Libs -ltbb12 plus the Windows system libraries static libtbb12.a
# needs beyond zig's MinGW defaults (none found: see the recipe's smoke).
# (close-pc keeps tbb.pc's licence header comment as it is.)
echo "zig-onetbb: tbb.pc as installed:"; cat "${ZIG_LIBS_PREFIX}/lib/pkgconfig/tbb.pc"
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/tbb.pc"
echo "zig-onetbb: tbb.pc closed:"; cat "${ZIG_LIBS_PREFIX}/lib/pkgconfig/tbb.pc"
install -Dm644 LICENSE.txt "${ZIG_LIBS_PREFIX}/licenses/onetbb/LICENSE.txt"
install -Dm644 third-party-programs.txt "${ZIG_LIBS_PREFIX}/licenses/onetbb/third-party-programs.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
