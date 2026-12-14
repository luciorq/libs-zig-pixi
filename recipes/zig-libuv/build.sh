#!/usr/bin/env bash
# libuv's own CMake build (D1), the static library only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libuv: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libuv: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# LIBUV_BUILD_SHARED=OFF: only uv_a (libuv.a, OUTPUT_NAME uv), installed
# with libuv-static.pc. Its link list is libuv's uv_libraries: Windows
# psapi user32 advapi32 iphlpapi userenv ws2_32 dbghelp ole32 shell32;
# linux pthread dl rt (glibc 2.17 keeps clock_gettime in librt); macOS
# pthread. No tests or benchmarks.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DLIBUV_BUILD_SHARED=OFF \
  -DLIBUV_BUILD_TESTS=OFF \
  -DLIBUV_BUILD_BENCH=OFF \
  -DBUILD_TESTING=OFF
cmake --build _build
cmake --install _build

p="${ZIG_LIBS_PREFIX}"
rm -f "$p"/lib/*.dll.a "$p"/lib/*.lib "$p"/lib/*.so* "$p"/lib/*.dylib
rm -rf "$p/bin" "$p/share"
ls -la "$p/lib" "$p/lib/pkgconfig"
echo "== libuv-static.pc (CMake's)"; cat "$p/lib/pkgconfig/libuv-static.pc"
# The .pc files (slice8 D239): libuv-static.pc names the archive as
# `-l:libuv.a`, GNU ld's exact-file syntax, which zig's Mach-O and COFF
# linkers do not take; both .pc files here say -luv. libuv.pc (what
# packages ask pkg-config for, e.g. CRAN's fs: PKG_CONFIG_NAME="libuv")
# is installed by CMake only for a shared build: written from the static
# one, so both name the same archive and system libraries.
sed -i -e 's/-l:libuv\.a/-luv/' "$p/lib/pkgconfig/libuv-static.pc"
sed -e 's/^Name: libuv-static$/Name: libuv/' "$p/lib/pkgconfig/libuv-static.pc" > "$p/lib/pkgconfig/libuv.pc"
zig-toolchain close-pc "$p/lib/pkgconfig/libuv.pc" "$p/lib/pkgconfig/libuv-static.pc"
for f in libuv.pc libuv-static.pc; do
  echo "== $f"; cat "$p/lib/pkgconfig/$f"
  grep -Eq -- '^Libs:.* -luv( |$)' "$p/lib/pkgconfig/$f" && ! grep -q -- '-l:' "$p/lib/pkgconfig/$f" \
    || { echo "zig-libuv: $f does not link -luv" >&2; exit 1; }
done
# LICENSE (MIT) and LICENSE-extra (the terms of the parts that come from
# joyent/libuv); LICENSE-docs (CC BY 4.0) covers the docs, not shipped
for f in LICENSE LICENSE-extra; do
  install -Dm644 "$f" "$p/licenses/libuv/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
