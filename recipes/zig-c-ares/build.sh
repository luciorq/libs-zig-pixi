#!/usr/bin/env bash
# c-ares's own CMake build (D1), the static library only (D3), into the
# sub-prefix (D2). zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-c-ares: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-c-ares: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# CARES_STATIC=ON, CARES_SHARED=OFF: only libcares.a (target c-ares::cares,
# whose INTERFACE_COMPILE_DEFINITIONS carry CARES_STATICLIB). No tools
# (adig, ahost), no tests. CARES_STATIC_PIC: the archive also links into
# shared objects (R packages).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCARES_STATIC=ON \
  -DCARES_SHARED=OFF \
  -DCARES_STATIC_PIC=ON \
  -DCARES_BUILD_TOOLS=OFF \
  -DCARES_BUILD_TESTS=OFF \
  -DCARES_BUILD_CONTAINER_TESTS=OFF \
  -DBUILD_TESTING=OFF
cmake --build _build
cmake --install _build

p="${ZIG_LIBS_PREFIX}"
rm -f "$p"/lib/*.dll.a "$p"/lib/*.lib "$p"/lib/*.so* "$p"/lib/*.dylib
rm -rf "$p/bin" "$p/share"
ls -la "$p/lib" "$p/lib/pkgconfig"
pcf="$p/lib/pkgconfig/libcares.pc"
echo "== libcares.pc (CMake's)"; cat "$pcf"
# libcares.pc carries -DCARES_STATICLIB in Cflags.private (ares.h
# dllimports every function on Windows without it); close-pc merges
# Cflags.private into Cflags and Libs.private into Libs (D3: one static
# archive, so every consumer needs both)
zig-toolchain close-pc "$pcf"
echo "== libcares.pc"; cat "$pcf"
grep -Eq -- '^Libs:.* -lcares( |$)' "$pcf" || { echo "zig-c-ares: libcares.pc does not link -lcares" >&2; exit 1; }
grep -Eq -- '^Cflags:.*-DCARES_STATICLIB' "$pcf" || { echo "zig-c-ares: libcares.pc lacks -DCARES_STATICLIB in Cflags" >&2; exit 1; }
install -Dm644 LICENSE.md "$p/licenses/c-ares/LICENSE.md"
# Notices of code in libcares.a that LICENSE.md (MIT) does not name, which
# exist only in the source files' header comments (slice13 D437):
# ares_sortaddrinfo.c (RFC 6724 sorting from Android Bionic's
# getaddrinfo.c; WIDE Project, The Android Open Source Project, Andrew
# Selivanov; BSD-3-Clause; lines 1-37), inet_ntop.c (ISC and Internet
# Software Consortium, ISC licence; lines 1-18) and inet_net_pton.c (Gilles
# Chehade and Internet Software Consortium, ISC licence; lines 1-19)
mkdir -p _lic
for e in 'ares_sortaddrinfo:37:7: * Copyright (C) 1995, 1996, 1997, and 1998 WIDE Project.' \
         'inet_ntop:18:2: * Copyright (c) 2004 by Internet Systems Consortium, Inc. ("ISC")' \
         'inet_net_pton:19:2: * Copyright (c) 2012 by Gilles Chehade <gilles@openbsd.org>'; do
  n=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  f="src/lib/${n}.c"
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-c-ares: $f lines 1-${last} are not the expected notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$p/licenses/c-ares/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
