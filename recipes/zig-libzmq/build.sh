#!/usr/bin/env bash
# libzmq's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), with CURVE security on zig-libsodium from the host env, as
# Rtools45's libzmq (libzmq.pc: Requires: libsodium; slice5 D146, D147).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# PKG_CONFIG_LIBDIR, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libzmq: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libzmq: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# libzmq's Findsodium.cmake calls find_package(PkgConfig REQUIRED) and
# reads libsodium.pc for the module name it writes into libzmq.pc's
# Requires.private; so pkg-config is the build env's pkgconf, named here
# (never a pkg-config the host has on PATH, slice4 S4-F7), reading only
# the sub-prefix (PKG_CONFIG_LIBDIR from the activation).
# Static archive only (BUILD_SHARED off); no tests, perf tools, docs,
# CPack; no DRAFT API (the release tarball's default, ENABLE_DRAFTS off,
# so no WebSocket transport and no radix tree either). The I/O-thread
# poller is left to libzmq's detection: with a non-MSVC compiler on
# Windows it finds none of kqueue/epoll/devpoll/pollset/poll and takes
# select (checked below), as MinGW autotools builds do.
# CMAKE_POLICY_VERSION_MINIMUM: 4.3.5's cmake_minimum_required(VERSION
# 2.8.12) is below what CMake 4 accepts (3.5); CMake 4's own setting for
# it instead of a patch.
# ZMQ_WIN32_WINNT: libzmq derives _WIN32_WINNT from CMAKE_SYSTEM_VERSION,
# which a cross build does not set; it then passes an empty
# -D_WIN32_WINNT= and src/windows.hpp stops ("You need at least Windows XP
# target"). 0x0a00 (Windows 10): the value zig itself passes
# (-D_WIN32_WINNT=0x0a00), spelled the same so clang does not warn about a
# redefinition, and R's minimum Windows.
# ZMQ_HAVE_IPC off: no ipc:// transport, as libzmq's autotools build on
# MinGW (configure.ac: *mingw* defines no ZMQ_HAVE_IPC). The CMake check
# finds afunix.h in zig's MinGW headers and turns it on, but 4.3.5's
# src/ipc_address.hpp includes afunix.h only for _MSC_VER and
# <sys/socket.h> otherwise, which MinGW does not have.
# Linux and macOS (slice7): upstream's detection; the poller is epoll on
# linux and kqueue on macOS, and ipc:// (unix domain sockets) is on, as
# every unix build of libzmq has it (Windows lacks it only for the MinGW
# header problem above). WITH_LIBBSD off: libzmq would look for libbsd's
# strlcpy through pkg-config (only the sub-prefix is searched, so it is
# not found either way; off says so). No compiled-in path.
case "${target_platform}" in
  win-*)
    os_args=(-DZMQ_WIN32_WINNT=0x0a00 -DZMQ_HAVE_IPC=OFF)
    want="ZMQ_IOTHREAD_POLLER_USE_SELECT ZMQ_POLL_BASED_ON_SELECT ZMQ_HAVE_WINDOWS"
    ;;
  linux-*)
    os_args=(-DWITH_LIBBSD=OFF)
    want="ZMQ_IOTHREAD_POLLER_USE_EPOLL ZMQ_POLL_BASED_ON_POLL ZMQ_HAVE_EVENTFD ZMQ_HAVE_IPC"
    ;;
  osx-*)
    os_args=(-DWITH_LIBBSD=OFF)
    want="ZMQ_IOTHREAD_POLLER_USE_KQUEUE ZMQ_POLL_BASED_ON_POLL ZMQ_HAVE_IPC"
    ;;
esac
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  "${os_args[@]}" \
  -DPKG_CONFIG_EXECUTABLE="${BUILD_PREFIX}/bin/pkgconf" \
  -DBUILD_SHARED=OFF \
  -DBUILD_STATIC=ON \
  -DBUILD_TESTS=OFF \
  -DWITH_PERF_TOOL=OFF \
  -DWITH_DOCS=OFF \
  -DWITH_DOC=OFF \
  -DENABLE_DRAFTS=OFF \
  -DENABLE_CPACK=OFF \
  -DENABLE_CURVE=ON \
  -DWITH_LIBSODIUM=ON \
  -DWITH_LIBSODIUM_STATIC=ON \
  -DWITH_OPENPGM=OFF \
  -DWITH_NORM=OFF \
  -DWITH_VMCI=OFF
# libzmq's CMake only prints a message (not an error) when libsodium is
# missing and then builds without CURVE: check what platform.hpp says.
for d in ZMQ_USE_LIBSODIUM ZMQ_HAVE_CURVE ${want}; do
  grep -Eq "^#define $d( 1)?\$" _build/platform.hpp \
    || { echo "zig-libzmq: $d not set in platform.hpp" >&2; grep -E '^#define' _build/platform.hpp >&2; exit 1; }
done
case "${target_platform}" in
  win-*)
    ! grep -Eq '^#define ZMQ_HAVE_IPC' _build/platform.hpp \
      || { echo "zig-libzmq: ZMQ_HAVE_IPC is set" >&2; exit 1; }
    ;;
esac
echo "zig-libzmq: platform.hpp:"; grep -E '^#define (ZMQ_|HAVE_)' _build/platform.hpp
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# On WIN32 libzmq installs its CMake config in <prefix>/CMake (elsewhere
# lib/cmake/ZeroMQ; the targets file names the build's absolute path of
# libsodium.a) and AUTHORS/LICENSE/NEWS as share/zmq/*.txt. Consumers
# read libzmq.pc.
rm -rf "$z/bin" "$z/share" "$z/CMake" "$z/lib/cmake"

# libzmq.pc, closed as Rtools45's (Libs: -lzmq -lws2_32 -lrpcrt4
# -liphlpapi, Requires: libsodium, -DZMQ_STATIC):
#  -lstdc++     upstream's Libs.private; close-pc spells it -lc++;
#  Requires.private: libsodium  written by Findsodium (checked);
#  -DZMQ_STATIC zmq.h dllimports every function on _WIN32 without it (a
#               no-op elsewhere; one .pc shape on every OS);
#  ws2_32, rpcrt4 (UuidCreate), iphlpapi (GetAdaptersAddresses): the
#               libraries upstream's CMake links PUBLIC on WIN32; its .pc
#               has none of them. Linux and macOS: none (upstream's .pc
#               adds -lrt only for a librt in the sub-prefix; zig links
#               glibc's libpthread and librt itself; slice7 D199).
pcf="$z/lib/pkgconfig/libzmq.pc"
grep -E '^Libs: -L\$\{libdir\} -lzmq *$' "$pcf" >/dev/null \
  && grep -E '^Libs\.private: -lstdc\+\+ *$' "$pcf" >/dev/null \
  && grep -E '^Requires\.private: *libsodium *$' "$pcf" >/dev/null \
  && grep -E '^Cflags: -I\$\{includedir\} *$' "$pcf" >/dev/null \
  || { echo "zig-libzmq: unexpected libzmq.pc:" >&2; cat "$pcf" >&2; exit 1; }
printf 'Cflags.private: -DZMQ_STATIC\n' >> "$pcf"
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lws2_32 -lrpcrt4 -liphlpapi" "$pcf" ;;
  *) zig-toolchain close-pc "$pcf" ;;
esac
install -Dm644 LICENSE "$z/licenses/libzmq/LICENSE"
# Notice of code in libzmq.a that LICENSE (MPL-2.0) does not cover, which
# exists only in the source file's header comment (slice13 D437):
# external/sha1/sha1.c (KAME, WIDE Project, BSD-3-Clause; lines 2-27)
[ "$(sed -n '2p' external/sha1/sha1.c)" = ' * Copyright (C) 1995, 1996, 1997, and 1998 WIDE Project.' ] && [ "$(sed -n '27p' external/sha1/sha1.c)" = ' * SUCH DAMAGE.' ] \
  || { echo "zig-libzmq: external/sha1/sha1.c lines 2-27 are not the WIDE Project notice" >&2; exit 1; }
mkdir -p _lic
sed -n '2,27p' external/sha1/sha1.c > _lic/sha1-NOTICE
install -Dm644 _lic/sha1-NOTICE "$z/licenses/libzmq/sha1-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
