#!/usr/bin/env bash
# PostgreSQL's own meson build (D1), cross through zig-toolchain's meson
# cross file, only the client library's targets (slice2 D119, S2-F26):
# libpq.a and the two archives it needs, libpgcommon.a and libpgport.a, not
# the server. Static only (D3), into the sub-prefix (D2). OpenSSL from
# zig-openssl (pkg-config) on every OS; LDAP from Windows' wldap32 on
# Windows only, as Rtools45's build (no OpenLDAP for linux and macOS); with
# Rtools45's c.h patch (recipe.yaml; it changes only WIN32 code).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libpq: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libpq: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# -Dsystem_tzdata: no time zone files to compile (a native zic otherwise);
# the client never reads them.
# Without the activation's -ffile-prefix-map=<build dir>=...: src/common's
# config_info.c compiles the configure-time CFLAGS in as strings (pg_config's
# report), so the flag would put the build path into libpgcommon.a
# (pkgtest). meson compiles with relative paths (../src/...), so there is
# nothing for the flag to rewrite.
# Compiled-in paths (pg_config_paths.h) come from the neutral prefix
# /zig-libs/<dir> (never this build's): libpq reads only SYSCONFDIR
# (pg_service.conf, when PGSYSCONFDIR and PGSERVICEFILE are unset); its
# unix socket directory is upstream's DEFAULT_PGSOCKET_DIR (/tmp;
# PGHOST or host= override it).
cflags=()
for f in ${CFLAGS}; do case "$f" in -ffile-prefix-map=*) ;; *) cflags+=("$f") ;; esac; done
# Windows: libpq carries its own minimal pthread (src/port/pthread-win32.c,
# compiled into libpq.a), whose global pthread_mutex_init/lock/unlock,
# pthread_self, pthread_getspecific and pthread_setspecific are also in
# zig's MinGW winpthreads (libmingw32's mutex.obj, ...): a program that
# uses winpthreads elsewhere (zig-gdal's closure) failed with duplicate
# symbols (slice10 S10-F9). Renamed pq_* wherever libpq declares, defines
# and calls them (pthread-win32.h; every libpq source includes it on
# WIN32); pgcommon and pgport do not use them.
case "${target_platform}" in
  win-*)
    ldap=enabled
    for f in pthread_mutex_init pthread_mutex_lock pthread_mutex_unlock pthread_self pthread_getspecific pthread_setspecific; do
      cflags+=("-D${f}=pq_${f}")
    done ;;
  *) ldap=disabled ;;
esac
CFLAGS="-O2 ${cflags[*]}" \
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  -Dsystem_tzdata=/dev/null \
  -Dssl=openssl -Dldap="${ldap}" \
  -Dicu=disabled -Dreadline=disabled -Dzlib=disabled -Dnls=disabled \
  -Dgssapi=disabled -Dlz4=disabled -Dzstd=disabled -Dlibxml=disabled \
  -Dlibxslt=disabled -Dplperl=disabled -Dplpython=disabled -Dpltcl=disabled \
  -Dsystemd=disabled -Duuid=none -Dtap_tests=disabled
ninja -C _build -j"${CPU_COUNT:-2}" \
  src/interfaces/libpq/libpq.a src/common/libpgcommon.a src/port/libpgport.a

# The client part of what `meson install` puts in include/ and lib/
# (src/include/meson.build, src/interfaces/libpq/meson.build): a full
# install would build the server first.
p="${ZIG_LIBS_PREFIX}"
install -Dm644 -t "$p/lib" _build/src/interfaces/libpq/libpq.a \
  _build/src/common/libpgcommon.a _build/src/port/libpgport.a
install -Dm644 -t "$p/include" src/interfaces/libpq/libpq-fe.h \
  src/interfaces/libpq/libpq-events.h src/include/postgres_ext.h \
  src/include/pg_config_manual.h _build/src/include/pg_config_ext.h \
  _build/src/include/pg_config.h _build/src/include/pg_config_os.h
install -Dm644 -t "$p/include/libpq" src/include/libpq/libpq-fs.h
install -Dm644 -t "$p/include/postgresql/internal" src/include/c.h \
  src/include/port.h src/include/postgres_fe.h \
  src/interfaces/libpq/libpq-int.h src/interfaces/libpq/fe-auth-sasl.h \
  src/interfaces/libpq/pqexpbuffer.h
install -Dm644 -t "$p/include/postgresql/internal/libpq" src/include/libpq/pqcomm.h

# meson's libpq.pc: Libs -lpq; Libs.private the Windows libraries
# (-lsecur32 -lwldap32 -lws2_32) on Windows, the system libraries meson
# found on linux and macOS, -lpgport -lpgcommon; Requires.private openssl.
# close-pc moves them into Libs and Requires (RPostgres reads
# `pkg-config --libs libpq` and looks for ldap32 on Windows) and makes it
# relocatable.
install -Dm644 _build/meson-private/libpq.pc "$p/lib/pkgconfig/libpq.pc"
zig-toolchain close-pc "$p/lib/pkgconfig/libpq.pc"
install -Dm644 COPYRIGHT "$p/licenses/libpq/COPYRIGHT"
# Notices of code in libpgport.a that COPYRIGHT does not cover, which exist
# only in the source files' header comments (slice13 D437): snprintf.c
# (Eric P. Allman and The Regents of the University of California),
# bsearch_arg.c, lib/sort_template.h (NetBSD qsort, in qsort and
# qsort_arg), pgmkdirp.c (FreeBSD mkdir), and on Windows getopt.c,
# getopt_long.c and inet_aton.c (all The Regents of the University of
# California, BSD-3-Clause); inet_net_ntop.c (Internet Systems Consortium
# and Internet Software Consortium), strlcpy.c and strlcat.c (Todd C.
# Miller; compiled on linux too, glibc 2.17 has neither) and
# timingsafe_bcmp.c (Damien Miller), all ISC. getopt.c's notice ends at
# "POSSIBILITY OF" in the source itself. Every notice is installed on
# every subdir.
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-libpq: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
isc_end=' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.'
mkdir -p _lic
notice src/port/snprintf.c 2 29 ' * Copyright (c) 1983, 1995, 1996 Eric P. Allman' ' * SUCH DAMAGE.' > _lic/port-snprintf-NOTICE
notice src/port/bsearch_arg.c 5 31 ' * Copyright (c) 1990 Regents of the University of California.' ' * SUCH DAMAGE.' > _lic/port-bsearch_arg-NOTICE
notice src/include/lib/sort_template.h 74 99 ' * Copyright (c) 1992, 1993' ' * SUCH DAMAGE.' > _lic/sort_template-NOTICE
notice src/port/pgmkdirp.c 5 30 ' * Copyright (c) 1983, 1992, 1993' ' * SUCH DAMAGE.' > _lic/port-pgmkdirp-NOTICE
notice src/port/inet_net_ntop.c 2 15 ' * Copyright (c) 2004 by Internet Systems Consortium, Inc. ("ISC")' ' * OF OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.' > _lic/port-inet_net_ntop-NOTICE
{
  notice src/port/strlcpy.c 20 32 ' * Copyright (c) 1998 Todd C. Miller <Todd.Miller@courtesan.com>' "$isc_end"
  echo
  notice src/port/strlcat.c 7 19 ' * Copyright (c) 1998 Todd C. Miller <Todd.Miller@courtesan.com>' "$isc_end"
} > _lic/port-strlcpy-NOTICE
notice src/port/timingsafe_bcmp.c 8 20 ' * Copyright (c) 2010 Damien Miller.  All rights reserved.' "$isc_end" > _lic/port-timingsafe_bcmp-NOTICE
{
  notice src/port/getopt.c 4 28 ' * Copyright (c) 1987, 1993, 1994' ' * OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF'
  echo
  notice src/port/getopt_long.c 4 32 ' * Portions Copyright (c) 1987, 1993, 1994' ' * SUCH DAMAGE.'
} > _lic/port-getopt-NOTICE
notice src/port/inet_aton.c 14 39 ' * Copyright (c) 1983, 1990, 1993' ' * SUCH DAMAGE.  */' > _lic/port-inet_aton-NOTICE
# Ryu (Ulf Adams) in libpgcommon.a: src/common/d2s.c and f2s.c, taken
# "under the terms of the Boost license (not the Apache license)"; their
# header notice (d2s.c lines 10-30; f2s.c has the same) names the
# licence files LICENSE-Boost and LICENSE-Apache, which the tarball does
# not have (slice13 D437). The recipe's BSL-1.0.txt is the SPDX License
# List v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/BSL-1.0.txt,
# sha256 84c6ef3ea9e3254a54d0acf5d3e0c61ae011b8fef7dd6940591cf060e6380a8f).
cmp -s <(sed -n 10,30p src/common/d2s.c) <(sed -n 10,30p src/common/f2s.c) \
  || { echo "zig-libpq: src/common/f2s.c lines 10-30 differ from d2s.c's" >&2; exit 1; }
{
  notice src/common/d2s.c 10 30 ' * This is a modification of code taken from github.com/ulfjack/ryu under the' ' * KIND, either express or implied.'
  echo
  cat "${RECIPE_DIR}/BSL-1.0.txt"
} > _lic/common-ryu-NOTICE
for n in port-snprintf port-bsearch_arg sort_template port-pgmkdirp port-inet_net_ntop port-strlcpy port-timingsafe_bcmp port-getopt port-inet_aton common-ryu; do
  install -Dm644 "_lic/${n}-NOTICE" "$p/licenses/libpq/${n}-NOTICE"
done
# Unicode License V3 (slice13 D437, D441): libpgcommon.a compiles
# in tables generated from Unicode Character Database files:
# src/include/common/unicode_norm_table.h in unicode_norm.c (the NFKC step
# of saslprep.c, SCRAM password preparation) and unicode_nonspacing_table.h
# and unicode_east_asian_fw_table.h in wchar.c. The tarball holds no
# Unicode licence text; the recipe's unicode-LICENSE-v3.txt is the
# "UNICODE LICENSE V3" section of ICU 78.3's LICENSE (lines 1-41,
# verbatim except the copyright sign, written (c) as the repo's text is
# ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$p/licenses/libpq/unicode-LICENSE"

# bin/pg_config on linux and macOS (slice10 D316, as gsl-config, D285):
# CRAN's RPostgreSQL lists it (no option) and takes --includedir and
# --libdir. Upstream's options for the client part this package has,
# every path relative to the script's directory (zig-libs/<dir>/bin; no
# --includedir-server: no server headers here): --libs is what libpq
# needs besides -lpq (the closed libpq.pc's words after -L and -lpq:
# -lpgcommon -lpgport, OpenSSL, the system libraries),
# as upstream's LIBS. RPostgreSQL itself links only -L<libdir> -lpq, so it
# still needs those words from its builder (D316). Windows packages
# configure through Makevars.win and get none.
case "${target_platform}" in
  win-*) ;;
  *)
    z="$p"
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags libpq | rel)
    pclibs=$(pkg-config --libs libpq | rel)
    libs=$(for w in $pclibs; do case "$w" in -L*|-lpq) ;; *) printf '%s ' "$w" ;; esac; done)
    libs="${libs% }"
    case "$cflags $pclibs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-libpq: a build path in pg_config's flags: $cflags $pclibs" >&2; exit 1 ;;
    esac
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# pg_config for zig-libpq (slice10 D316): the client library (static'
      echo '# libpq.a, libpgcommon.a, libpgport.a), relative to this script'
      echo '# (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="PostgreSQL %s"\n' "${PKG_VERSION}"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      cat <<'SCRIPT'
value() {
  case "$1" in
    --bindir) echo "$prefix/bin" ;;
    --includedir|--pkgincludedir) echo "$prefix/include" ;;
    --libdir|--pkglibdir) echo "$prefix/lib" ;;
    --cppflags) echo "$cflags" ;;
    --cflags) echo "$cflags" ;;
    --ldflags) echo "-L$prefix/lib" ;;
    --libs) echo "$libs" ;;
    --cc) echo cc ;;
    --version) echo "$version" ;;
    *) return 1 ;;
  esac
}
if [ $# -eq 0 ]; then
  for o in bindir includedir pkgincludedir libdir pkglibdir cc cppflags cflags ldflags libs version; do
    printf '%s = %s\n' "$(echo "$o" | tr 'a-z-' 'A-Z_')" "$(value --$o)"
  done
  exit 0
fi
for a in "$@"; do
  case "$a" in
    --help|-\?) echo "Usage: pg_config [--bindir] [--includedir] [--pkgincludedir] [--libdir] [--pkglibdir] [--cc] [--cppflags] [--cflags] [--ldflags] [--libs] [--version]"; exit 0 ;;
  esac
  value "$a" || { echo "pg_config: invalid argument: $a" >&2; exit 1; }
done
SCRIPT
    } > "$z/bin/pg_config"
    chmod 755 "$z/bin/pg_config"
    echo "zig-libpq: bin/pg_config:"; cat "$z/bin/pg_config"; "$z/bin/pg_config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
