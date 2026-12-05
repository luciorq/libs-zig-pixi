#!/usr/bin/env bash
# MariaDB Connector/C's own CMake build (D1), static only (D3), into the
# sub-prefix (D2), with TLS on zig-openssl (slice5 D147; Rtools45's MXE
# build uses schannel) and zlib from zig-zlib, from the host env.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-mariadb-connector-c: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-mariadb-connector-c: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# CMAKE_POLICY_VERSION_MINIMUM: the project asks for CMake 2.8.12, which
# CMake 4 refuses. Plugins: every client plugin built into the library
# (STATIC), none as a DLL (upstream's Windows default builds dialog,
# client_ed25519, caching_sha2_password, sha256_password,
# mysql_clear_password, auth_gssapi_client, pvio_npipe and pvio_shmem as
# DLLs, loaded at run time from the plugin dir); mysql_native_password,
# mysql_old_password and pvio_socket are STATIC upstream. The crypto
# plugins (client_ed25519, caching_sha2_password, sha256_password) use
# Windows CNG/CryptoAPI on WIN32 (win_crypt.c), auth_gssapi_client SSPI.
# No remote_io (WITH_CURL off), no unit tests. OpenSSL and zlib are found
# by CMake's FindOpenSSL/FindZLIB in the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH). HAVE_OPENSSL_APPLINK_C off: with OpenSSL's
# applink.c in the include dir, openssl.c would compile it in, which
# exports OPENSSL_Applink (dllexport) from the archive; applink is for an
# OpenSSL DLL with another C runtime, not a static OpenSSL. pkg-config off
# (slice4 S4-F7: CMake would find the host's). The library to lib/, the
# headers to include/mariadb (upstream's layout, as Rtools45's).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DWITH_SSL=OPENSSL \
  -DOPENSSL_USE_STATIC_LIBS=ON \
  -DHAVE_OPENSSL_APPLINK_C=OFF \
  -DWITH_EXTERNAL_ZLIB=ON \
  -DWITH_CURL=OFF \
  -DWITH_UNIT_TESTS=OFF \
  -DWITH_MSI=OFF \
  -DWITH_SIGNCODE=OFF \
  -DWITH_ICONV=OFF \
  -DINSTALL_LIBDIR=lib \
  -DINSTALL_INCLUDEDIR=include/mariadb \
  -DCLIENT_PLUGIN_MYSQL_NATIVE_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_MYSQL_OLD_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_CACHING_SHA2_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_SHA256_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_CLIENT_ED25519=STATIC \
  -DCLIENT_PLUGIN_DIALOG=STATIC \
  -DCLIENT_PLUGIN_MYSQL_CLEAR_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_AUTH_GSSAPI_CLIENT=STATIC \
  -DCLIENT_PLUGIN_PVIO_SOCKET=STATIC \
  -DCLIENT_PLUGIN_PVIO_NPIPE=STATIC \
  -DCLIENT_PLUGIN_PVIO_SHMEM=STATIC \
  -DCLIENT_PLUGIN_REMOTE_IO=OFF
# what configure chose: OpenSSL (not schannel), external zlib, the
# plugins in the library's static plugin table and no plugin DLL target
grep -q -- '-DHAVE_OPENSSL' _build/build.ninja \
  || { echo "zig-mariadb-connector-c: not built with OpenSSL" >&2; exit 1; }
! grep -q -- '-DHAVE_SCHANNEL' _build/build.ninja \
  || { echo "zig-mariadb-connector-c: schannel is on" >&2; exit 1; }
! grep -q 'HAVE_OPENSSL_APPLINK_C 1' _build/include/ma_config.h \
  || { echo "zig-mariadb-connector-c: applink is on" >&2; exit 1; }
pl=_build/libmariadb/ma_client_plugin.c
for p in mysql_native_password mysql_old_password caching_sha2_password sha256_password client_ed25519 dialog mysql_clear_password auth_gssapi_client pvio_socket pvio_npipe pvio_shmem; do
  grep -q "&${p}_client_plugin" "$pl" \
    || { echo "zig-mariadb-connector-c: plugin $p not built in:" >&2; grep -n "_client_plugin" "$pl" >&2; exit 1; }
done
# no plugin DLL target: the one DLL left is libmariadb.dll, not built
! grep -oE '^build [^ :]+\.dll' _build/build.ninja | grep -vE '[ /]libmariadb\.dll$' \
  || { echo "zig-mariadb-connector-c: a plugin DLL target is left" >&2; exit 1; }
# Only the static library: libmariadb (the DLL) is always a target
# upstream, so build mariadbclient alone and install the Development
# component (the archive and the headers), not SharedLibraries.
cmake --build _build --target mariadbclient
cmake --install _build --component Development

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib
rm -rf "$z/bin" "$z/share" "$z/lib/mariadb"
[ -f "$z/lib/libmariadbclient.a" ] || { echo "zig-mariadb-connector-c: no lib/libmariadbclient.a" >&2; ls -R "$z/lib" >&2; exit 1; }

# mariadb_version.h's MARIADB_PLUGINDIR is the install prefix's
# lib/mariadb/plugin (a path of this build's host env). The library does
# not use it on Windows (ma_client_plugin.c loads a plugin DLL from
# MYSQL_PLUGIN_DIR or MARIADB_PLUGIN_DIR, else by bare name), and every
# plugin is built in: the header says so instead of naming a directory
# that does not exist.
h="$z/include/mariadb/mariadb_version.h"
grep -qE '^#define MARIADB_PLUGINDIR ".*"$' "$h" \
  || { echo "zig-mariadb-connector-c: no MARIADB_PLUGINDIR in $h" >&2; exit 1; }
sed -i -E 's|^#define MARIADB_PLUGINDIR ".*"$|/* zig-mariadb-connector-c: every client plugin is built in, no plugin dir */\n#define MARIADB_PLUGINDIR ""|' "$h"
! grep -rqF "$z" "$z/include" \
  || { echo "zig-mariadb-connector-c: a header names the install prefix:" >&2; grep -rnF "$z" "$z/include" >&2; exit 1; }

# The .pc files: on WIN32 upstream writes none (mariadb_config/ and its
# libmariadb.pc are not built). libmariadbclient.pc is the name RMariaDB's
# and RMySQL's Makevars.win ask pkg-config for (as Rtools45's MXE file,
# Version 3.2.7, Cflags -I${includedir}/mariadb so <mysql.h> resolves);
# libmariadb.pc is upstream's name (Linux, conda-forge), with the same
# contents. Closed: libssl.pc (zig-openssl: libssl, libcrypto and their
# Windows libraries) and zlib.pc for the TLS and compression code, and
# the Windows libraries upstream's SYSTEM_LIBS and the plugins name:
# ws2_32 shlwapi crypt32 advapi32 (SYSTEM_LIBS), bcrypt and crypt32 (the
# crypto plugins' win_crypt.c), secur32 (auth_gssapi_client's SSPI).
for n in libmariadbclient libmariadb; do
  pcf="$z/lib/pkgconfig/${n}.pc"
  mkdir -p "$(dirname "$pcf")"
  cat > "$pcf" <<EOF
prefix=${z}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: ${n}
Version: ${PKG_VERSION}
Description: MariaDB Connector/C, static, with OpenSSL TLS and every client plugin built in
URL: https://mariadb.com/kb/en/mariadb-connector-c/
Requires.private: libssl zlib
Cflags: -I\${includedir}/mariadb
Libs: -L\${libdir} -lmariadbclient
EOF
done
zig-toolchain close-pc --libs "-lws2_32 -lshlwapi -lcrypt32 -lbcrypt -lsecur32 -ladvapi32" \
  "$z/lib/pkgconfig/libmariadbclient.pc" "$z/lib/pkgconfig/libmariadb.pc"
install -Dm644 COPYING.LIB "$z/licenses/mariadb-connector-c/COPYING.LIB"
