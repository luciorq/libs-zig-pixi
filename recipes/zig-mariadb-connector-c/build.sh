#!/usr/bin/env bash
# MariaDB Connector/C's own CMake build (D1), static only (D3), into the
# sub-prefix (D2), with TLS on zig-openssl (slice5 D147; Rtools45's MXE
# build uses schannel) and zlib from zig-zlib, from the host env.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-mariadb-connector-c: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-mariadb-connector-c: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# Plugins: every client plugin that is built goes into the library
# (STATIC), none as a DLL (upstream's default builds dialog,
# client_ed25519, caching_sha2_password, sha256_password,
# mysql_clear_password, and on Windows auth_gssapi_client and pvio_shmem
# as DLLs, loaded at run time from the plugin dir); mysql_native_password,
# mysql_old_password, pvio_socket, pvio_npipe and the zlib compression
# plugin are STATIC upstream. The crypto plugins (client_ed25519,
# caching_sha2_password, sha256_password) use OpenSSL (openssl_crypt.c),
# auth_gssapi_client SSPI on Windows. The PARSEC authentication plugin is
# not built (OFF; slice13 D437, D439, reversing slice12 D420):
# plugins/auth/parsec.c is GPL-2.0-only ("version 2 of the License",
# Copyright 2024 MariaDB plc); built into libmariadbclient.a, which links
# OpenSSL 3 (Apache-2.0), it would make a GPL-2.0-only + Apache-2.0
# combination and change the library's licence from LGPL-2.1-or-later
# for every consumer (RMariaDB, RMySQL). No zstd compression plugin
# (FindZStd searches only the sub-prefix, no zig-zstd in host), no
# replication plugin (OFF upstream), no remote_io (WITH_CURL off), no
# tools, no unit tests.
# DEFAULT_SSL_VERIFY_SERVER_CERT stays upstream's ON (3.4: a TLS
# connection verifies the server certificate unless the application
# turns MYSQL_OPT_SSL_VERIFY_SERVER_CERT off or
# MARIADB_TLS_DISABLE_PEER_VERIFICATION is set). OpenSSL and zlib are
# found by CMake's FindOpenSSL/FindZLIB in the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH). HAVE_OPENSSL_APPLINK_C off: with OpenSSL's
# applink.c in the include dir, openssl.c would compile it in, which
# exports OPENSSL_Applink (dllexport) from the archive; applink is for an
# OpenSSL DLL with another C runtime, not a static OpenSSL. pkg-config off
# (slice4 S4-F7: CMake would find the host's). The library to lib/, the
# headers to include/mariadb (upstream's layout, as Rtools45's).
# Linux and macOS (slice7): the same, without auth_gssapi_client (it
# needs GSSAPI/krb5 there, which the zig-* set does not have), pvio_npipe
# and pvio_shmem (Windows only); the crypto plugins use OpenSSL
# (openssl_crypt.c). The configure-time install prefix is compiled in as
# MARIADB_PLUGINDIR (the directory dlopen looks in for a plugin that is
# not built in), so it is the neutral /zig-libs/<dir> (never this build's
# path, slice7 BRIEF 9) and the install goes there under DESTDIR. The
# unix socket stays upstream's MARIADB_UNIX_ADDR (/tmp/mysql.sock), the
# option files upstream's list (/etc/my.cnf, /etc/mysql/my.cnf,
# $MARIADB_HOME, ~/.my.cnf). On Windows MARIADB_PLUGINDIR is unused (see
# the header edit below), and the build stays as published.
case "${target_platform}" in
  win-*)
    os_args=(
      -DCLIENT_PLUGIN_AUTH_GSSAPI_CLIENT=STATIC
      -DCLIENT_PLUGIN_PVIO_NPIPE=STATIC
      -DCLIENT_PLUGIN_PVIO_SHMEM=STATIC
    )
    plugins="auth_gssapi_client pvio_npipe pvio_shmem"
    destdir=
    ;;
  *)
    os_args=(
      -DCMAKE_INSTALL_PREFIX="/zig-libs/${ZIG_TOOLCHAIN_TARGET}"
      -DCLIENT_PLUGIN_AUTH_GSSAPI_CLIENT=OFF
    )
    plugins=
    destdir="${ZIG_LIBS_DESTDIR}"
    ;;
esac
cmake -S . -B _build ${CMAKE_ARGS} \
  "${os_args[@]}" \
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
  -DCLIENT_PLUGIN_PARSEC=OFF \
  -DCLIENT_PLUGIN_DIALOG=STATIC \
  -DCLIENT_PLUGIN_MYSQL_CLEAR_PASSWORD=STATIC \
  -DCLIENT_PLUGIN_PVIO_SOCKET=STATIC \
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
for p in mysql_native_password mysql_old_password caching_sha2_password sha256_password client_ed25519 dialog mysql_clear_password zlib pvio_socket ${plugins}; do
  grep -q "&${p}_client_plugin" "$pl" \
    || { echo "zig-mariadb-connector-c: plugin $p not built in:" >&2; grep -n "_client_plugin" "$pl" >&2; exit 1; }
done
# no parsec (D439 above): not in the static plugin table, and
# parsec.c compiled for no target
! grep -q '&parsec_client_plugin' "$pl" \
  || { echo "zig-mariadb-connector-c: parsec is built in" >&2; exit 1; }
! grep -q 'plugins/auth/parsec\.c' _build/build.ninja \
  || { echo "zig-mariadb-connector-c: parsec.c is compiled" >&2; exit 1; }
# no plugin DLL (or .so, .dylib) target: the one left is libmariadb's
# (libmariadb.3.dylib on macOS), not built
! grep -oE '^build [^ :]+\.(dll|so|dylib)' _build/build.ninja | grep -vE '[ /]libmariadb(\.[0-9]+)?\.(dll|so|dylib)$' \
  || { echo "zig-mariadb-connector-c: a plugin DLL target is left" >&2; exit 1; }
# Only the static library: libmariadb (the DLL) is always a target
# upstream, so build mariadbclient alone and install the Development
# component (the archive and the headers), not SharedLibraries.
# On linux and macOS upstream's Development component also holds the
# shared library's namelink, a lib/libmariadb.a symlink and
# mariadb_config with its libmariadb.pc, none of them built: there the
# headers come from include/'s own install rules and the archive is
# copied.
cmake --build _build --target mariadbclient
case "${target_platform}" in
  win-*) DESTDIR="${destdir}" cmake --install _build --component Development ;;
  *)
    DESTDIR="${destdir}" cmake --install _build/include --component Development
    install -Dm644 _build/libmariadb/libmariadbclient.a "$z/lib/libmariadbclient.a"
    ;;
esac

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share" "$z/lib/mariadb"
[ -f "$z/lib/libmariadbclient.a" ] || { echo "zig-mariadb-connector-c: no lib/libmariadbclient.a" >&2; ls -R "$z/lib" >&2; exit 1; }

# mariadb_version.h's MARIADB_PLUGINDIR is the install prefix's
# lib/mariadb/plugin (a path of this build's host env). The library does
# not use it on Windows (ma_client_plugin.c loads a plugin DLL from
# MYSQL_PLUGIN_DIR or MARIADB_PLUGIN_DIR, else by bare name), and every
# plugin is built in: the header says so instead of naming a directory
# that does not exist.
# On linux and macOS the library uses it (above): the header keeps the
# neutral value the library was compiled with.
h="$z/include/mariadb/mariadb_version.h"
grep -qE '^#define MARIADB_PLUGINDIR ".*"$' "$h" \
  || { echo "zig-mariadb-connector-c: no MARIADB_PLUGINDIR in $h" >&2; exit 1; }
case "${target_platform}" in
  win-*)
    sed -i -E 's|^#define MARIADB_PLUGINDIR ".*"$|/* zig-mariadb-connector-c: every client plugin is built in, no plugin dir */\n#define MARIADB_PLUGINDIR ""|' "$h"
    ;;
  *)
    grep -qE "^#define MARIADB_PLUGINDIR \"/zig-libs/${ZIG_TOOLCHAIN_TARGET}/lib/mariadb/plugin\"\$" "$h" \
      || { echo "zig-mariadb-connector-c: MARIADB_PLUGINDIR is not neutral:" >&2; grep -n PLUGINDIR "$h" >&2; exit 1; }
    ;;
esac
! grep -rqF "$z" "$z/include" \
  || { echo "zig-mariadb-connector-c: a header names the install prefix:" >&2; grep -rnF "$z" "$z/include" >&2; exit 1; }

# The .pc files: on WIN32 upstream writes none (mariadb_config/ and its
# libmariadb.pc are not built); on linux and macOS its libmariadb.pc
# (for the shared library) gives the system libraries in Libs.private,
# kept below as the build found them (slice7 D199); its OpenSSL and zlib
# entries (-l/<abs path>/libssl.a ...: SYSTEM_LIBS holds full paths) are
# replaced by Requires as on Windows. libmariadbclient.pc is the name RMariaDB's
# and RMySQL's Makevars.win ask pkg-config for (as Rtools45's MXE file,
# Version 3.2.7, Cflags -I${includedir}/mariadb so <mysql.h> resolves);
# libmariadb.pc is upstream's name (Linux, conda-forge), with the same
# contents. Closed: libssl.pc (zig-openssl: libssl, libcrypto and their
# Windows libraries) and zlib.pc for the TLS and compression code, and
# the Windows libraries upstream's SYSTEM_LIBS and the plugins name:
# ws2_32 shlwapi crypt32 bcrypt advapi32 (SYSTEM_LIBS; 3.4's crypto
# plugins use OpenSSL, not win_crypt.c), secur32 (auth_gssapi_client's
# SSPI).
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
case "${target_platform}" in
  win-*) syslibs="-lws2_32 -lshlwapi -lcrypt32 -lbcrypt -lsecur32 -ladvapi32" ;;
  *)
    up=_build/mariadb_config/libmariadb.pc
    echo "zig-mariadb-connector-c: upstream's libmariadb.pc:"; cat "$up"
    syslibs=$(sed -n -E 's/^Libs\.private: *//p' "$up" | tr ' ' '\n' \
      | grep -E '^-l[^/]+$' | grep -vxE -- '-l(ssl|crypto|z)' | tr '\n' ' ' || true)
    ;;
esac
echo "zig-mariadb-connector-c: system libraries: '${syslibs}'"
if [ -n "${syslibs// /}" ]; then
  zig-toolchain close-pc --libs "${syslibs% }" \
    "$z/lib/pkgconfig/libmariadbclient.pc" "$z/lib/pkgconfig/libmariadb.pc"
else
  zig-toolchain close-pc "$z/lib/pkgconfig/libmariadbclient.pc" "$z/lib/pkgconfig/libmariadb.pc"
fi
install -Dm644 COPYING.LIB "$z/licenses/mariadb-connector-c/COPYING.LIB"
# Notices of code in libmariadbclient.a that COPYING.LIB (LGPL-2.1) does
# not cover, which exist only in the source files' header comments
# (slice13 D437): libmariadb/ma_dtoa.c (Oracle and MariaDB Corporation
# under the GNU Library General Public License version 2, text below,
# with David M. Gay's dtoa notice, Lucent Technologies, which must be
# included entire in all copies); libmariadb/mariadb_dyncol.c (Monty
# Program Ab, Oleksandr Byelkin, MariaDB Corporation, BSD-2-Clause); on
# Windows plugins/auth/auth_gssapi_client.c and sspi_client.c (Shuang
# Qiu, Robbie Harwood, Vladislav Vaintroub, MariaDB Corporation,
# BSD-2-Clause; sspi_errmsg.c has sspi_client.c's notice). Every notice
# is installed on every subdir.
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-mariadb-connector-c: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
notice libmariadb/ma_dtoa.c 1 36 '/* Copyright (c) 2007, 2012, Oracle and/or its affiliates. All rights reserved.' '  OF THIS SOFTWARE OR ITS FITNESS FOR ANY PARTICULAR PURPOSE.' > _lic/ma_dtoa-NOTICE
notice libmariadb/mariadb_dyncol.c 1 27 '/* Copyright (c) 2011,2013  Monty Program Ab;' '   SUCH DAMAGE.' > _lic/mariadb_dyncol-NOTICE
{
  notice plugins/auth/auth_gssapi_client.c 1 26 '/* Copyright (c) 2015-2016, Shuang Qiu, Robbie Harwood,' 'POSSIBILITY OF SUCH DAMAGE.'
  echo
  notice plugins/auth/sspi_client.c 1 26 '/* Copyright (c) 2015, Shuang Qiu, Robbie Harwood,' 'POSSIBILITY OF SUCH DAMAGE.'
} > _lic/auth_gssapi-NOTICE
# PHP's mysqlnd code (slice13 D437): libmariadb/ma_charset.c,
# ma_loaddata.c, ma_stmt_codec.c and mariadb_stmt.c carry the PHP Group's
# header ("version 3.01 of the PHP license ... bundled with this package
# in the file LICENSE"), ma_password.c's my_crypt names the PHP License
# 3.0 (clause 5 of 3.01: any later version); all five are compiled into
# the archive.
# The PHP License requires the copyright notice, its conditions and
# disclaimer with binary redistribution (clause 2) and the acknowledgment
# of clause 6 with every redistribution: php-NOTICE holds that
# acknowledgment and the five headers, PHP-3.01 the licence text, which
# the tarball does not carry: the recipe's PHP-3.01 is the SPDX License
# List v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/PHP-3.01.txt,
# sha256 c288e228ae7ccd27a39a7d4011057c85769a85e5fa38e91e31cec1f5549b1e7e).
php_first='  | PHP Version 5                                                        |'
php_last='  |          Ulf Wendel <uwendel@mysql.com>                              |'
{
  echo 'This product includes PHP software, freely available from <http://www.php.net/software/>.'
  echo
  notice libmariadb/ma_charset.c 28 42 "$php_first" "$php_last"
  echo
  notice libmariadb/ma_loaddata.c 25 39 "$php_first" "$php_last"
  echo
  notice libmariadb/ma_stmt_codec.c 28 42 "$php_first" "$php_last"
  echo
  notice libmariadb/mariadb_stmt.c 29 43 " $php_first" " $php_last"
  echo
  notice libmariadb/ma_password.c 88 92 '/* scramble for 4.1 servers' ' */'
} > _lic/php-NOTICE
grep -c 'Copyright (c) 2006-2011 The PHP Group' _lic/php-NOTICE | grep -qx 4 \
  && grep -q 'License: PHP License 3.0' _lic/php-NOTICE \
  || { echo "zig-mariadb-connector-c: php-NOTICE lacks the PHP Group copyright or ma_password.c's licence line" >&2; exit 1; }
sed -n 1p "${RECIPE_DIR}/PHP-3.01" | grep -qxF 'The PHP License, version 3.01' \
  || { echo "zig-mariadb-connector-c: the recipe's PHP-3.01 is not the PHP License 3.01 text" >&2; exit 1; }
install -Dm644 "${RECIPE_DIR}/PHP-3.01" "$z/licenses/mariadb-connector-c/PHP-3.01"
for n in ma_dtoa mariadb_dyncol auth_gssapi php; do
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/mariadb-connector-c/${n}-NOTICE"
done
# LGPL-2.0 (slice13 D437, D439): libmariadb/ma_dtoa.c is under
# the GNU Library General Public License version 2, with no "or later",
# and the tarball has no LGPL-2.0 text (COPYING.LIB is the LGPL-2.1): the
# recipe's LGPL-2.0, fetched from
# https://www.gnu.org/licenses/old-licenses/lgpl-2.0.txt (sha256
# cc535c21133c895b56b374c8a1dc1eb948d99003ed2b47372069456b62f42b24).
install -Dm644 "${RECIPE_DIR}/LGPL-2.0" "$z/licenses/mariadb-connector-c/LGPL-2.0"

# bin/mariadb_config and bin/mysql_config on linux and macOS (slice10
# D316, as gsl-config, D285): CRAN's RMariaDB and RMySQL configure through
# them (--cflags, --libs), mariadb_config first. Upstream's options, the
# flags from the closed libmariadbclient.pc (the static closure) with every
# path relative to the script's directory (zig-libs/<dir>/bin), the
# version, port, socket and plugin directory from mariadb_version.h.
# mysql_config is the same script. Windows packages configure through
# Makevars.win (pkg-config) and get none.
case "${target_platform}" in
  win-*) ;;
  *)
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags libmariadbclient | rel)
    libs=$(pkg-config --libs libmariadbclient | rel)
    case "$cflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-mariadb-connector-c: a build path in mariadb_config's flags: $cflags $libs" >&2; exit 1 ;;
    esac
    hv() { sed -n -E "s/^#define[[:space:]]+$1[[:space:]]+\"?([^\"]*)\"?[[:space:]]*\$/\1/p" "$h"; }
    sv=$(hv MARIADB_CLIENT_VERSION_STR); port=$(hv MARIADB_PORT); sock=$(hv MARIADB_UNIX_ADDR)
    [ -n "$sv" ] && [ -n "$port" ] && [ -n "$sock" ] \
      || { echo "zig-mariadb-connector-c: version, port or socket missing in $h" >&2; exit 1; }
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# mariadb_config (and mysql_config) for zig-mariadb-connector-c (slice10'
      echo '# D316): the flags of the static libmariadbclient.a and its closure,'
      echo '# relative to this script (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "$sv"
      printf 'cc_version="%s"\n' "${PKG_VERSION}"
      printf 'port="%s"\n' "$port"
      printf 'socket="%s"\n' "$sock"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      cat <<'SCRIPT'
plugindir="$prefix/lib/mariadb/plugin"
# (the patterns' leading parenthesis: macOS's /bin/sh, bash 3.2, cannot
# parse a case pattern's lone ) inside $(...))
include=$(for w in $cflags; do case "$w" in (-I*) printf '%s ' "$w" ;; esac; done)
libs_sys=$(for w in $libs; do case "$w" in (-L*|-lmariadbclient) ;; (*) printf '%s ' "$w" ;; esac; done)
usage() {
  echo "Usage: $(basename "$0") [--cflags] [--include] [--libs] [--libs_r] [--libs_sys] [--plugindir] [--socket] [--port] [--version] [--cc_version] [--variable=pkgincludedir|pkglibdir|plugindir]"
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
for a in "$@"; do
  case "$a" in
    --cflags) echo "$cflags" ;;
    --include) echo "${include% }" ;;
    --libs|--libs_r) echo "$libs" ;;
    --libs_sys) echo "${libs_sys% }" ;;
    --plugindir|--variable=plugindir) echo "$plugindir" ;;
    --socket) echo "$socket" ;;
    --port) echo "$port" ;;
    --version) echo "$version" ;;
    --cc_version) echo "$cc_version" ;;
    --variable=pkgincludedir) echo "$prefix/include/mariadb" ;;
    --variable=pkglibdir) echo "$prefix/lib" ;;
    --help) usage ;;
    *) usage >&2; exit 1 ;;
  esac
done
SCRIPT
    } > "$z/bin/mariadb_config"
    chmod 755 "$z/bin/mariadb_config"
    cp "$z/bin/mariadb_config" "$z/bin/mysql_config"
    echo "zig-mariadb-connector-c: bin/mariadb_config:"; cat "$z/bin/mariadb_config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
