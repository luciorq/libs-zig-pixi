#!/usr/bin/env bash
# libssh2's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), on zig-openssl's libcrypto (slice3 D130: OpenSSL, as Linux, macOS
# and conda-forge build it; Rtools45's MXE build uses libgcrypt) and
# zig-zlib (compression) from the host env. zig-toolchain's activation
# script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libssh2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libssh2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# CRYPTO_BACKEND=OpenSSL makes a missing OpenSSL a configure error instead
# of a quiet fall back to WinCNG (or libgcrypt, mbedTLS, wolfSSL found on
# the build host). OpenSSL and zlib are found with
# find_path/find_library in the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH). No examples, tests or man pages.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_EXAMPLES=OFF \
  -DBUILD_TESTING=OFF \
  -DCRYPTO_BACKEND=OpenSSL \
  -DENABLE_ZLIB_COMPRESSION=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# share/ holds the docs (COPYING, NEWS, README, RELEASE-NOTES) and man
# pages; lib/cmake/libssh2 goes: consumers (libcurl's CMake included) read
# libssh2.pc, and libssh2-targets.cmake names the build's absolute paths
# of libcrypto.a and libz.a.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/libssh2"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libssh2.pc: a static-only build already folds the private fields into
# the public ones (Requires: libcrypto,zlib; Libs: -lssh2 -lws2_32
# -lcrypto -lcrypt32 -lbcrypt -lz on Windows, -lssh2 -lcrypto -lz on
# linux and macOS) and keeps the same words in the .private fields too,
# which close-pc would append a second time, so those lines go first; the
# check below makes sure the public fields have what a static link needs.
pcf="$z/lib/pkgconfig/libssh2.pc"
sed -i -E '/^(Requires|Libs|Cflags)\.private:/d' "$pcf"
case "${target_platform}" in
  win-*) want="-lssh2 -lws2_32 -lcrypto -lcrypt32 -lbcrypt -lz" ;;
  *) want="-lssh2 -lcrypto -lz" ;;
esac
for w in $want; do
  grep -E "^Libs:.* ${w}( |$)" "$pcf" >/dev/null \
    || { echo "zig-libssh2: '${w}' missing from libssh2.pc:" >&2; cat "$pcf" >&2; exit 1; }
done
grep -E '^Requires: +libcrypto,zlib *$' "$pcf" >/dev/null \
  || { echo "zig-libssh2: unexpected Requires in libssh2.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
install -Dm644 COPYING "$z/licenses/libssh2/COPYING"
# The files in libssh2.a whose notices COPYING does not carry (slice13
# D437), which exist only in the source files' header comments: the
# OpenBSD src/blowfish.c, #included by src/bcrypt_pbkdf.c (Niels Provos,
# BSD-3-Clause; lines 1-33), src/bcrypt_pbkdf.c (Ted Unangst, ISC-style
# text, SPDX MIT; lines 1-18) and OpenSSH's src/cipher-chachapoly.c
# (Damien Miller 2013, ISC-style text, SPDX BSD-2-Clause; lines 1-19); and
# the BSD-3-Clause copyright holders that COPYING does not list:
# src/agent.c (Daiki Ueno; lines 1-40), src/global.c (Lars Nordin; lines
# 1-39), src/userauth_kbd_packet.c (Xaver Loppenstedt; lines 1-38) and
# src/crypto.c (Viktor Szakats; lines 1-4)
mkdir -p _lic
for e in 'blowfish:33:5: * Copyright (C) Niels Provos <provos@physnet.uni-hamburg.de>' \
         'bcrypt_pbkdf:18:3: * Copyright (C) Ted Unangst <tedu@openbsd.org>' \
         'cipher-chachapoly:19:2: * Copyright (c) 2013 Damien Miller <djm@mindrot.org>' \
         'agent:40:2: * Copyright (C) Daiki Ueno' \
         'global:39:1:/* Copyright (C) Lars Nordin <Lars.Nordin@SDlabs.se>' \
         'userauth_kbd_packet:38:1:/* Copyright (C) Xaver Loppenstedt <xaver@loppenstedt.de>' \
         'crypto:4:1:/* Copyright (C) Viktor Szakats'; do
  n=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  f="src/${n}.c"
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-libssh2: $f lines 1-${last} are not the expected notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libssh2/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
