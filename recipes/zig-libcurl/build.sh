#!/usr/bin/env bash
# curl's own CMake build (D1), the library only, static only (D3), into the
# sub-prefix (D2), with Schannel TLS and Windows' CA store on Windows and
# zig-openssl's TLS on linux and macOS (slice7 D181), on zig-zlib,
# zig-zstd and zig-brotli (slice2 D126 B) and, since build 2, zig-libssh2,
# zig-nghttp2, zig-libidn2 and zig-libpsl (slice3 D130) from the host env.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libcurl: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libcurl: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# TLS: Schannel only (CURL_USE_OPENSSL defaults ON otherwise); it verifies
# against Windows' certificate store, so there is no CA bundle or CA path to
# set (CMake offers neither for Schannel). SSPI (secur32) comes with it.
# Rtools45's other features (slice3 D130): SFTP/SCP through libssh2 (on
# zig-openssl's libcrypto; curl's TLS stays Schannel), HTTP/2 through
# nghttp2, IDN through libidn2 (USE_WIN32_IDN off: curl looks for libidn2
# only then) and cookie domain checks through libpsl.
# LDAP: Windows' wldap32 (USE_WIN32_LDAP, the default with LDAP on), one
# more system library, as in Rtools45's build. CURL_ZLIB, CURL_BROTLI and
# CURL_ZSTD ON make a missing library a configure error instead of a quiet
# build without it; libpsl and libssh2 are REQUIRED when on, nghttp2 and
# libidn2 are not, so the curl_config.h check below covers them. Each is
# found with find_path/find_library in the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH; curl leaves pkg-config off when cross compiling,
# and it stays off: no unpinned pkgconf shaping the build, R15). Without
# pkg-config no -D from the .pc files reaches curl's sources:
# NGHTTP2_STATICLIB and PSL_STATIC go in CFLAGS, or nghttp2.h and
# libpsl.h declare every function dllimport (`__imp_nghttp2_*`,
# `__imp_psl_*` undefined at a static link; checked after the build).
# libcurl.pc still names the modules (INTERFACE_LIBCURL_PC_MODULES).
# No curl tool, docs, man pages, tests or examples.
CFLAGS="${CFLAGS} -DNGHTTP2_STATICLIB -DPSL_STATIC"
export CFLAGS
# linux and macOS (slice7 D181, D186, D187): TLS through zig-openssl (curl
# finds libssl.a and libcrypto.a in the sub-prefix), with no CA bundle and
# no CA path compiled in (CURL_CA_BUNDLE/CURL_CA_PATH none: no build or
# system path in libcurl.a) and CURL_CA_FALLBACK, so OpenSSL's default
# verify paths apply: SSL_CERT_FILE/SSL_CERT_DIR, else zig-openssl's
# $CONDA_PREFIX/ssl/cacert.pem, else the OS bundle (D187). SSPI, WinIDN,
# wldap32 and the iphlpapi workaround are Windows only; LDAP is off (no
# OpenLDAP in the zig-* set). On macOS, curl with IPv6 and without
# c-ares calls SCDynamicStoreCopyProxies and requires the
# SystemConfiguration, CoreFoundation and CoreServices frameworks, which
# zig does not ship (D172): patches/0001 adds CURL_MACOS_COPYPROXIES,
# OFF here, so libcurl.a needs no framework. HAVE_PIPE2=0 on macOS: CMake's
# link test finds pipe2 in zig's libSystem stubs, but the headers mark it
# macOS 27.0 (above the 13.0 floor, D171), so socketpair.c fails with
# -Werror=partial-availability and the call would not resolve on older
# macOS; curl then uses pipe() and fcntl().
case "${target_platform}" in
  win-*)
    os_args=(
      -DCURL_USE_SCHANNEL=ON
      -DCURL_USE_OPENSSL=OFF
      -DCURL_WINDOWS_SSPI=ON
      -DUSE_WIN32_IDN=OFF
      -DCURL_DISABLE_LDAP=OFF
      -DUSE_WIN32_LDAP=ON
      -D_CURL_PREFILL=OFF
      -DHAVE_IF_NAMETOINDEX=0
    ) ;;
  *)
    os_args=(
      -DCURL_USE_SCHANNEL=OFF
      -DCURL_USE_OPENSSL=ON
      -DCURL_CA_BUNDLE=none
      -DCURL_CA_PATH=none
      -DCURL_CA_FALLBACK=ON
      -DCURL_DISABLE_LDAP=ON
      -DCURL_DISABLE_LDAPS=ON
    )
    case "${target_platform}" in
      osx-*) os_args+=(-DCURL_MACOS_COPYPROXIES=OFF -DHAVE_PIPE2=0) ;;
    esac ;;
esac
# if_nametoindex (slice2 D128, S2-F35): libcurl.a needs no -liphlpapi, as
# Rtools45's libcurl; R packages that hard-code Rtools' link list
# (Rhtslib) link it. curl 8.24.0's curl_setup.h defines
# HAVE_IF_NAMETOINDEX for MinGW whatever CMake found, and patches/0002
# makes lib/peer.c load the function from iphlpapi.dll at run time
# (checked after the build). HAVE_IF_NAMETOINDEX stays off in CMake:
# curl's Windows prefill sets HAVE_IF_NAMETOINDEX=1 for MinGW over any
# -D, so _CURL_PREFILL is off too and CMake runs the checks; curl_config.h
# differs from the prefilled one in HAVE_IF_NAMETOINDEX only (checked on
# win-arm64).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_CURL_EXE=OFF \
  -DBUILD_TESTING=OFF \
  -DBUILD_EXAMPLES=OFF \
  -DBUILD_LIBCURL_DOCS=OFF \
  -DBUILD_MISC_DOCS=OFF \
  -DENABLE_CURL_MANUAL=OFF \
  -DCURL_ENABLE_SSL=ON \
  "${os_args[@]}" \
  -DUSE_LIBIDN2=ON \
  -DCURL_USE_LIBPSL=ON \
  -DCURL_USE_LIBSSH2=ON \
  -DCURL_USE_LIBSSH=OFF \
  -DUSE_NGHTTP2=ON \
  -DUSE_NGTCP2=OFF \
  -DUSE_QUICHE=OFF \
  -DUSE_LIBRTMP=OFF \
  -DCURL_USE_GSSAPI=OFF \
  -DCURL_ZLIB=ON \
  -DCURL_BROTLI=ON \
  -DCURL_ZSTD=ON
cfg=_build/lib/curl_config.h
case "${target_platform}" in
  win-*)
    grep -q '^/\* #undef HAVE_IF_NAMETOINDEX \*/$' "$cfg" \
      || { echo "zig-libcurl: HAVE_IF_NAMETOINDEX is set (D128)" >&2; exit 1; } ;;
  *)
    # OpenSSL, the CA fallback, and no CA bundle or path (D186, D187)
    for d in USE_OPENSSL CURL_CA_FALLBACK; do
      grep -q "^#define $d 1\$" "$cfg" \
        || { echo "zig-libcurl: $d not set in curl_config.h (D181)" >&2; exit 1; }
    done
    ! grep -E '^#define CURL_CA_(BUNDLE|PATH) ' "$cfg" \
      || { echo "zig-libcurl: a CA bundle or path is compiled in (D186)" >&2; exit 1; } ;;
esac
# the D130 features, each found (nghttp2 and libidn2 are optional to curl)
for d in USE_LIBSSH2 USE_NGHTTP2 HAVE_LIBIDN2 HAVE_IDN2_H USE_LIBPSL; do
  grep -q "^#define $d 1\$" "$cfg" \
    || { echo "zig-libcurl: $d not set in curl_config.h (D130)" >&2; exit 1; }
done
! grep -q '^#define USE_WIN32_IDN 1$' "$cfg" \
  || { echo "zig-libcurl: USE_WIN32_IDN is set (D130: libidn2)" >&2; exit 1; }
cmake --build _build
# no dllimport reference to a static zig-* library (NGHTTP2_STATICLIB,
# PSL_STATIC above; libssh2.h and idn2.h import only for a DLL build)
# (the listing first, so a failing llvm-nm stops the build under set -e)
undef=$(llvm-nm -u _build/lib/libcurl.a)
[ -n "$undef" ] || { echo "zig-libcurl: llvm-nm listed nothing" >&2; exit 1; }
if grep -E '__imp_(nghttp2|psl|idn2|libssh2|inflate|deflate|ZSTD|Brotli)' <<< "$undef"; then
  echo "zig-libcurl: dllimport references to static libraries in libcurl.a" >&2; exit 1
fi
# Windows: no iphlpapi import (D128, patches/0002); linux and macOS take
# if_nametoindex from libc
case "${target_platform}" in
  win-*)
    if grep -E ' U (__imp_)?if_nametoindex$' <<< "$undef"; then
      echo "zig-libcurl: libcurl.a imports if_nametoindex (D128)" >&2; exit 1
    fi ;;
esac
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# bin/ holds curl-config and wcurl (shell scripts for the build machine,
# curl-config with the build's absolute paths); consumers read libcurl.pc.
# lib/cmake/CURL goes: CURLConfig.cmake sets CURL_LIBRARIES_PRIVATE to the
# build's absolute paths of libz.a, libbrotlidec.a, libbrotlicommon.a and
# libzstd.a (LIBCURL_PC_LIBS_PRIVATE_LIST), so it is not relocatable.
# CMake's own FindCURL module reads libcurl.pc.
# what upstream's curl-config reports about this build (its own lists,
# not its paths), for the recipe's bin/curl-config below (slice10 D316)
case "${target_platform}" in
  win-*) ;;
  *)
    cc_features=$(sh "$z/bin/curl-config" --features)
    cc_protocols=$(sh "$z/bin/curl-config" --protocols)
    cc_ssl=$(sh "$z/bin/curl-config" --ssl-backends)
    cc_vernum=$(sh "$z/bin/curl-config" --vernum)
    ;;
esac
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/CURL"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libcurl.pc: a static-only build already folds the private fields into the
# public ones: Requires names zlib, libbrotlidec, libbrotlicommon, libzstd,
# libssh2, libnghttp2, libidn2 and libpsl (whose .pc files bring libcrypto,
# libunistring, iconv and their Cflags -DNGHTTP2_STATICLIB, -DPSL_STATIC),
# Libs the same libraries and the Windows system libraries, Cflags
# -DCURL_STATICLIB (curl.h dllimports every function without it). It
# keeps the same words in the .private fields too, which close-pc would
# append a second time, so those lines go first; the check below makes
# sure the public fields have what a static link needs.
pcf="$z/lib/pkgconfig/libcurl.pc"
sed -i -E '/^(Requires|Libs|Cflags)\.private:/d' "$pcf"
# -liphlpapi goes too: curl's CMake lists it on every Windows build, but
# nothing in libcurl.a imports from it any more (D128); pkgtest's smoke
# links through this .pc, so it proves the link without iphlpapi.
sed -i -E '/^Libs:/s/ -liphlpapi( |$)/\1/' "$pcf"
! grep -q -- '-liphlpapi' "$pcf" \
  || { echo "zig-libcurl: -liphlpapi left in libcurl.pc:" >&2; cat "$pcf" >&2; exit 1; }
# Windows: the Windows system libraries (no advapi32 since 8.24.0:
# Schannel no longer uses it, curl's RELEASE-NOTES); linux and macOS:
# OpenSSL's libssl and libcrypto (Libs) and zig-openssl's openssl.pc
# (Requires, as curl's CMake writes it; it requires libssl and libcrypto)
case "${target_platform}" in
  win-*)
    words="-lbcrypt -lcrypt32 -lsecur32 -lwldap32 -lws2_32"
    want_req="libbrotlicommon libbrotlidec libidn2 libnghttp2 libpsl libssh2 libzstd zlib " ;;
  *)
    words="-lssl -lcrypto"
    want_req="libbrotlicommon libbrotlidec libidn2 libnghttp2 libpsl libssh2 libzstd openssl zlib " ;;
esac
for w in -DCURL_STATICLIB -lz -lzstd -lbrotlidec -lbrotlicommon -lssh2 -lnghttp2 -lidn2 -lpsl $words; do
  grep -E "^(Cflags|Libs):.* ${w}( |$)" "$pcf" >/dev/null \
    || { echo "zig-libcurl: '${w}' missing from libcurl.pc:" >&2; cat "$pcf" >&2; exit 1; }
done
req=$(sed -n -E 's/^Requires: *//p' "$pcf" | tr ', ' '\n\n' | sed '/^$/d' | sort | tr '\n' ' ')
[ "$req" = "$want_req" ] \
  || { echo "zig-libcurl: unexpected Requires in libcurl.pc ($req):" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
install -Dm644 COPYING "$z/licenses/libcurl/COPYING"
# The two BIND files in libcurl.a that are ISC only, not curl, and that
# COPYING does not name (slice13 D437); their notices exist only in the
# source files' header comments: lib/curlx/inet_ntop.c (Internet Software
# Consortium 1996-2022, ISC; lines 1-18) and lib/curlx/inet_pton.c (BIND
# 4.9.4, Internet Software Consortium, ISC; lines 1-19)
mkdir -p _lic
for e in 'inet_ntop:18:2: * Copyright (C) 1996-2022  Internet Software Consortium.' \
         'inet_pton:19:1:/* This is from the BIND 4.9.4 release, modified to compile by itself */'; do
  n=${e%%:*} r=${e#*:}; last=${r%%:*} r=${r#*:}; at=${r%%:*} want=${r#*:}
  f="lib/curlx/${n}.c"
  [ "$(sed -n "${at}p" "$f")" = "$want" ] && [ "$(sed -n "${last}p" "$f")" = ' */' ] \
    || { echo "zig-libcurl: $f lines 1-${last} are not the expected ISC notice" >&2; exit 1; }
  sed -n "1,${last}p" "$f" > "_lic/${n}-NOTICE"
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libcurl/${n}-NOTICE"
done

# bin/curl-config on linux and macOS (slice10 D316, as gsl-config, D285):
# CRAN's RCurl configures only through it (--cflags, --libs, --version).
# Upstream's options, the flags from the closed libcurl.pc (the static
# closure, -DCURL_STATICLIB) with every path relative to the script's
# directory (zig-libs/<dir>/bin), the feature, protocol and TLS lists
# from upstream's own curl-config of this build. Windows packages
# configure through Makevars and get none.
case "${target_platform}" in
  win-*) ;;
  *)
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags libcurl | rel)
    libs=$(pkg-config --libs libcurl | rel)
    case "$cflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-libcurl: a build path in curl-config's flags: $cflags $libs" >&2; exit 1 ;;
    esac
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# curl-config for zig-libcurl (slice10 D316): the flags of the static'
      echo '# libcurl.a and its closure, relative to this script (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "${PKG_VERSION}"
      printf 'vernum="%s"\n' "$cc_vernum"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      printf 'features="%s"\n' "$cc_features"
      printf 'protocols="%s"\n' "$cc_protocols"
      printf 'ssl="%s"\n' "$cc_ssl"
      cat <<'SCRIPT'
usage() {
  echo "Usage: curl-config [--built-shared] [--ca] [--cc] [--cflags] [--checkfor version] [--configure] [--features] [--help] [--libs] [--prefix] [--protocols] [--ssl-backends] [--static-libs] [--version] [--vernum]"
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --built-shared) echo no ;;
    --ca) echo "" ;;
    --cc) echo cc ;;
    --cflags) echo "$cflags" ;;
    --checkfor)
      shift; [ -n "${1:-}" ] || { usage >&2; exit 1; }
      want=$(echo "$1" | awk -F. '{ printf "%02x%02x%02x", $1, $2, $3 }')
      [ "$((0x$vernum))" -ge "$((0x$want))" ] || { echo "requested version $1 is newer than existing $version"; exit 1; } ;;
    --configure) echo "" ;;
    --features) echo "$features" ;;
    --help) usage ;;
    --libs|--static-libs) echo "$libs" ;;
    --prefix) echo "$prefix" ;;
    --protocols) echo "$protocols" ;;
    --ssl-backends) echo "$ssl" ;;
    --version) echo "libcurl $version" ;;
    --vernum) echo "$vernum" ;;
    *) usage >&2; exit 1 ;;
  esac
  shift
done
SCRIPT
    } > "$z/bin/curl-config"
    chmod 755 "$z/bin/curl-config"
    echo "zig-libcurl: bin/curl-config:"; cat "$z/bin/curl-config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
