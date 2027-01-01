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
# zig's runtime notices (slice13 D442; this block is the same in every
# recipe that ships a program or a shared library): each one statically
# holds zig's compiler_rt (MIT, zig's LICENSE) and, for a Windows target,
# mingw-w64's C runtime start-up code (crt2.o or dllcrt2.o and parts of
# libmingw32 and libmingwex: ZPL-2.1 and the other notices of
# libc/mingw/COPYING). libc++, libc++abi and libunwind, linked into the
# C++ ones, are Apache-2.0 WITH LLVM-exception, whose exception waives
# the notice requirement for compiled object form: not shipped. Both
# texts come from the zig that built the package (lib_dir of `zig env`,
# taken relative to the current directory when not absolute):
# <lib_dir>/libc/mingw/COPYING (in the ziglang.org archive and in
# conda-forge's zig) and <lib_dir>/../LICENSE (in the archive only).
# Where that LICENSE is absent (conda-forge's zig), the recipe's
# zig-LICENSE is installed instead: zig 0.17.1's LICENSE, the file
# zig-x86_64-linux-0.17.1/LICENSE of
# https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
# sha256 5c537d6853e005298a285d508cff9ac7192cea23576c840d485b2b586a7ff177;
# where it is present, the two must be equal. zig_notices <dir>:
# <dir>/zig-LICENSE on every subdir, <dir>/mingw-w64-COPYING on win-64
# and win-arm64 only; zig's lib dir is left in $zig_lib.
zig_notices() {
  zig_lib=$("${ZIG_BIN:-zig}" env | sed -n 's/^ *\.lib_dir = "\(.*\)",$/\1/p')
  case "$zig_lib" in
    "") echo "${PKG_NAME}: no lib_dir in zig env" >&2; exit 1 ;;
    /*) ;;
    *) zig_lib="$PWD/$zig_lib" ;;
  esac
  local zl="${RECIPE_DIR}/zig-LICENSE" mc="$zig_lib/libc/mingw/COPYING"
  if [ -f "$zig_lib/../LICENSE" ]; then
    cmp "$zig_lib/../LICENSE" "$zl" || { echo "${PKG_NAME}: $zig_lib/../LICENSE differs from $zl" >&2; exit 1; }
    zl="$zig_lib/../LICENSE"
  fi
  grep -qx 'The MIT License (Expat)' "$zl" || { echo "${PKG_NAME}: $zl is not zig's licence" >&2; exit 1; }
  install -Dm644 "$zl" "$1/zig-LICENSE"
  case "${target_platform}" in
    win-*)
      grep -qF 'Zope Public License (ZPL) Version 2.1' "$mc" || { echo "${PKG_NAME}: $mc is not mingw-w64's COPYING" >&2; exit 1; }
      install -Dm644 "$mc" "$1/mingw-w64-COPYING"
      ;;
  esac
}
zig_notices "${ZIG_LIBS_PREFIX}/licenses/xz"
# Windows (slice13 D437): xz.exe also links libmingwex's getopt_long
# (misc/getopt.c, the OpenBSD/NetBSD getopt_long.c: ISC, Todd C. Miller,
# and BSD-2-Clause, The NetBSD Foundation), whose notice COPYING does not
# carry: lines 5-49 of that file in zig's lib dir; the build fails if the
# lines are not those
case "${target_platform}" in
  win-*)
    f="$zig_lib/libc/mingw/misc/getopt.c"
    sed -n 5p "$f" | grep -qF 'Copyright (c) 2002 Todd C. Miller' \
      && sed -n 24p "$f" | grep -qF 'Copyright (c) 2000 The NetBSD Foundation' \
      && sed -n 49p "$f" | grep -qF 'POSSIBILITY OF SUCH DAMAGE.' \
      || { echo "zig-xz: $f lines 5-49 are not the expected getopt_long notice" >&2; exit 1; }
    sed -n '5,49p' "$f" > mingw-w64-getopt-LICENSE
    install -Dm644 mingw-w64-getopt-LICENSE "${ZIG_LIBS_PREFIX}/licenses/xz/mingw-w64-getopt-LICENSE"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
