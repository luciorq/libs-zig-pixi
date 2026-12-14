#!/usr/bin/env bash
# XZ Utils' own CMake build (D1), liblzma only, static only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-xz: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-xz: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# XZ_THREADS=yes picks Windows (Vista) threads on a 64-bit Windows target,
# so liblzma.pc gets no -pthread. On linux and macOS it picks POSIX
# threads; CMake's FindThreads finds pthread_create in zig's libc
# (CMAKE_HAVE_LIBC_PTHREAD), so liblzma.pc gets no -pthread there either
# (zig links glibc's libpthread stub with libc). XZ_NLS off: no libintl
# in the sub-prefix, and only the tools have translations.
# XZ_TOOL_SCRIPTS is a UNIX-only option.
# The xz tool (slice8 D236; r-zig-pixi asked for it: with zig-* replacing
# conda-forge's libraries in R's env, macOS has no xz for tar -J, e.g. the
# curl package's configure): bin/xz only, as zig-protobuf ships protoc in
# the sub-prefix's bin/ (on R CMD's PATH through r-zig). No unxz/xzcat or
# lzma symlinks, no scripts, no man pages. Linked with -s: no debug
# information with build-env paths (zig's libc start files) and, on
# Windows, no PDB hash in the image (slice8 S8-F6, D233). No run path
# (static; CMAKE_SKIP_RPATH).
os_args=()
case "${target_platform}" in
  win-*) x=.exe ;;
  *) x= ; os_args=(-DCMAKE_SKIP_RPATH=ON -DXZ_TOOL_SYMLINKS=OFF -DXZ_TOOL_SYMLINKS_LZMA=OFF -DXZ_TOOL_SCRIPTS=OFF) ;;
esac
cmake -S . -B _build ${CMAKE_ARGS} "${os_args[@]}" \
  -DCMAKE_EXE_LINKER_FLAGS=-s \
  -DXZ_TOOL_XZ=ON \
  -DXZ_TOOL_XZDEC=OFF \
  -DXZ_TOOL_LZMADEC=OFF \
  -DXZ_TOOL_LZMAINFO=OFF \
  -DXZ_DOC=OFF \
  -DXZ_NLS=OFF \
  -DXZ_THREADS=yes \
  -DBUILD_TESTING=OFF
# the tool's licence stays 0BSD only with the platform's getopt_long
# (COPYING: GNU getopt_long, LGPLv2.1+, is compiled in otherwise); glibc,
# macOS and MinGW have one
grep -Eq '^HAVE_GETOPT_LONG:INTERNAL=1$' _build/CMakeCache.txt \
  || { echo "zig-xz: no getopt_long on this target: xz would carry LGPL code" >&2; exit 1; }
cmake --build _build
cmake --install _build

# lib<n>.a only: with a MinGW compiler XZ Utils' CMake names the static
# archive liblzma.a (its .pc says -llzma).
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/share"
# bin/ holds exactly xz (xz.exe), with no build path in it
[ "$(cd "${ZIG_LIBS_PREFIX}/bin" && ls -A)" = "xz$x" ] \
  || { echo "zig-xz: unexpected files in bin/:" >&2; ls -la "${ZIG_LIBS_PREFIX}/bin" >&2; exit 1; }
! grep -a -o -E 'rattler-build_[A-Za-z0-9_-]*|/bld/|zig-[a-z]*-cache' "${ZIG_LIBS_PREFIX}/bin/xz$x" | sort -u | grep . \
  || { echo "zig-xz: a build path in bin/xz$x" >&2; exit 1; }

# liblzma.pc carries -DLZMA_API_STATIC in Cflags.private; close-pc merges
# it into Cflags, which static consumers need (lzma.h dllimports
# otherwise, for compilers that are not GNU-like).
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/liblzma.pc"
# liblzma is 0BSD; COPYING says which licence covers which part
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/xz/COPYING"
install -Dm644 COPYING.0BSD "${ZIG_LIBS_PREFIX}/licenses/xz/COPYING.0BSD"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
