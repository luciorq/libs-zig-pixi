#!/usr/bin/env bash
# mimalloc's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), with the options Apache Arrow 26.0.1's ExternalProject passes
# (cpp/cmake_modules/ThirdpartyToolchain.cmake, mimalloc_ep).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-mimalloc: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-mimalloc: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# As Arrow's mimalloc_ep: MI_INSTALL_TOPLEVEL (lib/libmimalloc.a and
# include/mimalloc*.h, not lib/mimalloc-3.4/), no malloc override, no
# macOS interposing, no object or shared build, no tests, no
# architecture-specific flags (GH-47229; -mcpu=baseline stays). Arrow's
# MI_LOCAL_DYNAMIC_TLS (a unix option: -ftls-model=local-dynamic, which
# Windows' one TLS model, _tls_index, does not use) is kept for parity. Not taken: Arrow's MinGW -DERROR_COMMITMENT_MINIMUM=635 (for
# Rtools40's old headers, mimalloc issue 910; zig's mingw-w64 winerror.h
# defines it). MI_SECURE stays OFF as in Arrow (and the library name
# stays mimalloc, not mimalloc-secure).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DMI_INSTALL_TOPLEVEL=ON \
  -DMI_OVERRIDE=OFF \
  -DMI_OSX_INTERPOSE=OFF \
  -DMI_OSX_ZONE=OFF \
  -DMI_LOCAL_DYNAMIC_TLS=ON \
  -DMI_BUILD_STATIC=ON \
  -DMI_BUILD_OBJECT=OFF \
  -DMI_BUILD_SHARED=OFF \
  -DMI_BUILD_TESTS=OFF \
  -DMI_NO_OPT_ARCH=ON \
  -DMI_SECURE=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib
# lib/cmake/mimalloc: the CMake config (consumers read mimalloc.pc; Arrow
# 26 has no find path for an external mimalloc, it builds its own).
rm -rf "$z/bin" "$z/share" "$z/lib/cmake"
[ -f "$z/lib/libmimalloc.a" ] || { echo "zig-mimalloc: no lib/libmimalloc.a:" >&2; ls -R "$z/lib" >&2; exit 1; }

# mimalloc.pc, closed: upstream writes `Libs: -L${libdir} -lmimalloc` and
# Libs.private with the WIN32 system libraries of its CMakeLists.txt
# (psapi shell32 user32 advapi32 bcrypt); close-pc moves them into Libs.
pcf="$z/lib/pkgconfig/mimalloc.pc"
grep -E '^Libs: -L\$\{libdir\} -lmimalloc *$' "$pcf" >/dev/null \
  || { echo "zig-mimalloc: unexpected Libs in mimalloc.pc:" >&2; cat "$pcf" >&2; exit 1; }
grep -E '^Libs\.private: *-lpsapi -lshell32 -luser32 -ladvapi32 -lbcrypt *$' "$pcf" >/dev/null \
  || { echo "zig-mimalloc: unexpected Libs.private in mimalloc.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
install -Dm644 LICENSE "$z/licenses/mimalloc/LICENSE"
