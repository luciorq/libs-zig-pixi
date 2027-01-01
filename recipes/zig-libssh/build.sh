#!/usr/bin/env bash
# libssh's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# on zig-openssl's libcrypto (slice4 D141: OpenSSL, as Linux, macOS and
# conda-forge build it; Rtools45's MXE build uses libgcrypt) and zig-zlib
# from the host env. zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libssh: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libssh: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# BUILD_SHARED_LIBS off builds the one `ssh` target as libssh.a with
# LIBSSH_STATIC (BUILD_STATIC_LIB would add a second copy). Client only:
# no server, GSSAPI, examples, tests or benchmarks. WITH_NACL off: libssh
# then uses OpenSSL's curve25519 instead of looking for a libnacl.
# OpenSSL and zlib are found by CMake's FindOpenSSL/FindZLIB in the
# sub-prefix (the toolchain file's CMAKE_FIND_ROOT_PATH);
# OPENSSL_USE_STATIC_LIBS makes FindOpenSSL add ws2_32 and crypt32 (on
# linux: dl and threads) to OpenSSL::Crypto, which libssh's configure
# checks (EVP_chacha20,
# EVP_KDF_CTX_new, ...) link with; zig-openssl's libcrypto.a also needs
# zlib (its c_zlib.obj), which FindOpenSSL does not add, so without -lz
# every probe fails and libssh quietly drops the features (checked below).
# The flag reaches only the probes' executables: the build makes no
# executable. The global client config stays upstream's
# /etc/ssh/ssh_config (OpenSSH's file, read only through
# ssh_options_parse_config(session, NULL); the Windows build has the same).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_EXE_LINKER_FLAGS="-L${ZIG_LIBS_PREFIX}/lib -lz" \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_STATIC_LIB=OFF \
  -DWITH_GCRYPT=OFF \
  -DWITH_MBEDTLS=OFF \
  -DOPENSSL_USE_STATIC_LIBS=ON \
  -DWITH_ZLIB=ON \
  -DWITH_SFTP=ON \
  -DWITH_SERVER=OFF \
  -DWITH_GSSAPI=OFF \
  -DWITH_NACL=OFF \
  -DWITH_EXAMPLES=OFF \
  -DUNIT_TESTING=OFF \
  -DCLIENT_TESTING=OFF \
  -DSERVER_TESTING=OFF \
  -DWITH_BENCHMARKS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_Doxygen=ON
# the OpenSSL features libssh probes by linking libcrypto: a failed probe
# (a missing system library in the check's link) would quietly drop them
for d in HAVE_LIBCRYPTO HAVE_OPENSSL_ECC HAVE_OPENSSL_EVP_KDF_CTX HAVE_OPENSSL_EVP_CHACHA20 HAVE_ECC WITH_ZLIB WITH_SFTP; do
  grep -q "^#define $d 1\$" _build/config.h \
    || { echo "zig-libssh: $d not set in config.h" >&2; grep -E "HAVE_|WITH_" _build/config.h >&2; exit 1; }
done
! grep -q '^#define WITH_SERVER 1$' _build/config.h \
  || { echo "zig-libssh: WITH_SERVER is set" >&2; exit 1; }
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# lib/cmake/libssh goes: libssh-config.cmake (the export set) names the
# build's absolute paths of libcrypto.a and libz.a in
# INTERFACE_LINK_LIBRARIES; consumers read libssh.pc.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/libssh"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libssh.pc says only -lssh: libssh's template has no private fields. The
# static closure as Rtools45's MXE libssh.pc writes it (Requires: libgcrypt
# zlib, -liphlpapi -lws2_32, -DLIBSSH_STATIC), with libcrypto for
# libgcrypt (D141); libcrypto.pc brings OpenSSL's system libraries.
# libssh.h dllimports every function without -DLIBSSH_STATIC on Windows
# (a no-op elsewhere; one .pc shape on every OS). On linux and macOS no
# system library is added: libssh's CMake links none of its own (its
# pthread code needs what libcrypto.pc's -pthread brings; slice7 D199).
pcf="$z/lib/pkgconfig/libssh.pc"
grep -E '^Libs: .*-lssh *$' "$pcf" >/dev/null && ! grep -qE '^(Requires|Libs\.private|Cflags\.private)' "$pcf" \
  || { echo "zig-libssh: libssh.pc is not the plain template:" >&2; cat "$pcf" >&2; exit 1; }
printf 'Requires.private: libcrypto zlib\nCflags.private: -DLIBSSH_STATIC\n' >> "$pcf"
# advapi32 (GetUserNameA) and shell32 (SHGetSpecialFolderPathA): zig
# links both by default, named for CONTRACT 3
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-liphlpapi -lws2_32 -ladvapi32 -lshell32" "$pcf" ;;
  *) zig-toolchain close-pc "$pcf" ;;
esac
install -Dm644 COPYING "$z/licenses/libssh/COPYING"
install -Dm644 BSD "$z/licenses/libssh/BSD"
# The two OpenBSD files in libssh.a under their own licences (slice13
# D437), whose notices exist only in the source files' header comments:
# src/external/blowfish.c (Niels Provos 1997, BSD-3-Clause; lines 1-30)
# and src/external/bcrypt_pbkdf.c (Ted Unangst 2013, ISC; lines 1-16)
mkdir -p _lic
for e in 'blowfish:30:4: * Copyright 1997 Niels Provos <provos@physnet.uni-hamburg.de>' \
         'bcrypt_pbkdf:16:3: * Copyright (c) 2013 Ted Unangst <tedu@openbsd.org>'; do
  n=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  f="src/external/${n}.c"
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-libssh: $f lines 1-${last} are not the expected notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libssh/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
