#!/usr/bin/env bash
# libgit2's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# on zig-pcre2, zig-libssh2 (and its zig-openssl) and zig-zlib from the host
# env. zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, DLLTOOL (Windows), ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libgit2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libgit2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# HTTPS: WinHTTP (the Windows default, as Rtools45's libgit2.pc
# -lwinhttp); with MinGW libgit2 compiles against its own winhttp.h and
# makes an import library with dlltool (deps/winhttp), which only the
# build's own links use: DLLTOOL is the toolchain's wrapper (zig dlltool,
# the triple's machine). SSH: libssh2 (USE_SSH=libssh2), found by
# find_path/find_library in the sub-prefix. pkg-config is off
# (PKG_CONFIG_EXECUTABLE=false: FindPkgConfig drops an executable whose
# --version fails): the build env has none, but CMake finds the host's
# (the GitHub runner's /usr/bin/pkg-config), and libgit2's
# find_pkglibraries then stops at libssh2.pc's -lbcrypt ("could not
# resolve bcrypt", slice4 S4-F7). Regex: PCRE2 (REGEX_BACKEND=pcre2);
# libgit2 includes pcre2.h without PCRE2_STATIC, so it goes in CFLAGS or
# every pcre2 call is a dllimport (`__imp_pcre2_*` undefined at a static
# link; checked below).
# zlib: zig-zlib (USE_BUNDLED_ZLIB off). The libssh2 probe for
# libssh2_userauth_publickey_frommemory links libssh2.a, which needs
# libcrypto and its system libraries: the flags reach only the probes'
# executables (the build makes none; BUILD_CLI off).
# Linux and macOS (slice7): HTTPS, SHA-256 and NTLM (libgit2's builtin
# ntlmclient, on by default on unix) through zig-openssl's libssl and
# libcrypto (FindOpenSSL in the sub-prefix; no SecureTransport or
# CommonCrypto: no Apple SDK, slice7 D172). The CA certificates are
# OpenSSL's default verify paths (CERT_LOCATION stays empty: no path
# compiled in; zig-openssl's $CONDA_PREFIX/system lookup, slice7 D187).
# iconv off on macOS (libgit2's Apple default is on, for
# core.precomposeunicode; zig's libSystem stubs have no iconv, so it
# would need zig-libiconv): the same feature set as linux and Windows.
# The probes' executables link libcrypto and zlib (and zig links glibc's
# libdl and libpthread itself).
case "${target_platform}" in
  win-*)
    os_args=(
      -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -lcrypto -lz -lws2_32 -lgdi32 -lcrypt32 -lbcrypt -luser32 -ladvapi32"
      -DDLLTOOL="$(command -v "${DLLTOOL}")"
      -DUSE_HTTPS=WinHTTP
    )
    features="GIT_WINHTTP GIT_SHA256_WIN32"
    ;;
  *)
    os_args=(
      -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -lcrypto -lz"
      -DUSE_HTTPS=OpenSSL
      -DUSE_SHA256=HTTPS
      -DUSE_NTLMCLIENT=ON
      -DUSE_ICONV=OFF
    )
    features="GIT_OPENSSL GIT_SHA256_OPENSSL GIT_NTLM"
    ;;
esac
CFLAGS="${CFLAGS} -DPCRE2_STATIC"
# libgit2 passes its include dirs as SYSTEM (-isystem), and zig searches
# its own libc headers before -isystem dirs (slice7 D188): deps/xdiff's
# "regexp.h" (libgit2's src/util) became glibc's obsolete <regexp.h> (an
# #error) on linux, and on macOS <zlib.h> would be zig's darwin copy
# (1.2.12) instead of zig-zlib's. -iquote puts src/util first for quoted
# includes, -I the sub-prefix first for <...> ones; Windows unchanged
# (MinGW has neither header).
case "${target_platform}" in
  win-*) ;;
  *) CFLAGS="${CFLAGS} -iquote ${SRC_DIR}/src/util -I${z}/include" ;;
esac
export CFLAGS
cmake -S . -B _build ${CMAKE_ARGS} \
  "${os_args[@]}" \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_TESTS=OFF \
  -DBUILD_CLI=OFF \
  -DBUILD_EXAMPLES=OFF \
  -DBUILD_FUZZERS=OFF \
  -DUSE_SHA1=CollisionDetection \
  -DUSE_SSH=libssh2 \
  -DREGEX_BACKEND=pcre2 \
  -DUSE_BUNDLED_ZLIB=OFF \
  -DUSE_HTTP_PARSER=builtin \
  -DUSE_GSSAPI=OFF \
  -DUSE_THREADS=ON
# git2_features.h: _build/gen_headers/ since 1.9.4 (generated headers
# apart from the source tree)
f=_build/gen_headers/git2_features.h
for d in GIT_THREADS GIT_SSH GIT_SSH_LIBSSH2 GIT_SSH_LIBSSH2_MEMORY_CREDENTIALS GIT_HTTPS GIT_REGEX_PCRE2 GIT_COMPRESSION_ZLIB GIT_SHA1_COLLISIONDETECT ${features}; do
  grep -qE "^#define $d( 1)?\$" "$f" \
    || { echo "zig-libgit2: $d not set in git2_features.h" >&2; cat "$f" >&2; exit 1; }
done
cmake --build _build
# no dllimport reference to a static zig-* library (PCRE2_STATIC above;
# libssh2.h and zlib.h import only for a DLL build) (the listing first, so
# a failing llvm-nm stops the build under set -e)
undef=$(llvm-nm -u _build/libgit2.a)
[ -n "$undef" ] || { echo "zig-libgit2: llvm-nm listed nothing" >&2; exit 1; }
if grep -E '__imp_(pcre2|libssh2|inflate|deflate|crc32|adler32)' <<< "$undef"; then
  echo "zig-libgit2: dllimport references to static libraries in libgit2.a" >&2; exit 1
fi
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# lib/cmake/libgit2 goes: libgit2Targets.cmake names the build's absolute
# paths of libpcre2-8.a, libssh2.a and libz.a; consumers read libgit2.pc.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/libgit2"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libgit2.pc: Libs.private has -lssh2 (libgit2 found libssh2 without
# pkg-config) and the Windows libraries, but not -lwinhttp (a MinGW build
# links its own import library); Requires.private has libpcre2-8 and zlib
# (and openssl on linux and macOS, libgit2's own entry for its OpenSSL
# backend). libssh2 goes to Requires (its .pc brings libcrypto and its
# system libraries), -lwinhttp to Libs; libgit2's .pc quotes its paths,
# which close-pc's prefix rewrite does not read, so the quotes go first.
pcf="$z/lib/pkgconfig/libgit2.pc"
sed -i -E 's/^(prefix|libdir|includedir)="(.*)"$/\1=\2/' "$pcf"
grep -E '^Libs\.private:.* -lssh2( |$)' "$pcf" >/dev/null \
  || { echo "zig-libgit2: -lssh2 missing from Libs.private:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E '/^Libs\.private:/s/ -lssh2( |$)/\1/; s/^Requires\.private: (.*)$/Requires.private: \1 libssh2/' "$pcf"
case "${target_platform}" in
  win-*)
    # advapi32 (CryptAcquireContextA, RegOpenKeyExW, ...) and user32
    # (wsprintfW): zig links both by default, named for CONTRACT 3
    zig-toolchain close-pc --libs "-lwinhttp -ladvapi32 -luser32" "$pcf"
    want="-lgit2 -lwinhttp -lrpcrt4 -lcrypt32 -lole32 -lws2_32 -lsecur32"
    wantreq="libpcre2-8 libssh2 zlib "
    ;;
  *)
    # the OpenSSL libraries come through openssl.pc (Requires), not as
    # the archives' -l words in Libs.private; on macOS libgit2 writes
    # zlib as -lz (its Apple/FreeBSD rule for the system zlib), here
    # zig-zlib's zlib.pc as on the other OSes
    sed -i -E '/^Libs\.private:/{s/ -l(ssl|crypto)( |$)/\2/g; s/ -l(ssl|crypto)( |$)/\2/g}' "$pcf"
    if grep -qE '^Libs\.private:.* -lz( |$)' "$pcf"; then
      sed -i -E '/^Libs\.private:/s/ -lz( |$)/\1/; s/^Requires\.private: (.*)$/Requires.private: \1 zlib/' "$pcf"
    fi
    zig-toolchain close-pc "$pcf"
    want="-lgit2"
    wantreq="libpcre2-8 libssh2 openssl zlib "
    ;;
esac
for w in $want; do
  grep -E "^Libs:.* ${w}( |$)" "$pcf" >/dev/null \
    || { echo "zig-libgit2: '${w}' missing from libgit2.pc:" >&2; cat "$pcf" >&2; exit 1; }
done
req=$(sed -n -E 's/^Requires: *//p' "$pcf" | tr ', ' '\n\n' | sed '/^$/d' | sort | tr '\n' ' ')
[ "$req" = "$wantreq" ] \
  || { echo "zig-libgit2: unexpected Requires in libgit2.pc ($req):" >&2; cat "$pcf" >&2; exit 1; }
install -Dm644 COPYING "$z/licenses/libgit2/COPYING"
# Notices of code in libgit2.a that COPYING does not name, which exist
# only in the source files' header comments (slice13 D437): deps/xdiff
# (LibXDiff, Davide Libenzi and Johannes E. Schindelin, LGPL-2.1-or-later;
# the LGPL-2.1 text is the one in COPYING) from xdiffi.c, xmerge.c and
# xpatience.c; xhistogram.c (JGit, Google Inc., Eclipse Distribution
# License 1.0, BSD-3-Clause); git__bsearch in src/util/util.c (BSD libc,
# The Regents of the University of California, BSD-3-Clause);
# git_utf8_iterate in src/util/utf8.c (utf8proc, Public Software Group
# e. V., MIT); src/util/tsort.c (timsort, Christopher Swenson and Vicent
# Marti, "under the MIT license" only: the MIT permission text follows,
# taken from src/util/hashmap.h); src/util/hashmap.h (khash, Attractive
# Chaos, MIT; header-only, compiled into index_map, diff_driver, submodule
# and others).
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-libgit2: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
{
  for f in xdiffi xmerge xpatience; do
    notice "deps/xdiff/${f}.c" 2 19 ' *  LibXDiff by Davide Libenzi ( File Differential Library )' ' *  Davide Libenzi <davidel@xmailserver.org>'
    echo
  done
} > _lic/xdiff-NOTICE
notice deps/xdiff/xhistogram.c 2 41 ' * Copyright (C) 2010, Google Inc.' ' * ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/xdiff-xhistogram-NOTICE
notice src/util/util.c 541 568 ' * A modified `bsearch` from the BSD glibc.' ' * SUCH DAMAGE.' > _lic/util-bsearch-NOTICE
notice src/util/utf8.c 13 34 ' * git_utf8_iterate is taken from the utf8proc project,' ' * DEALINGS IN THE SOFTWARE.' > _lic/utf8proc-NOTICE
{
  notice src/util/tsort.c 11 15 " * An array-of-pointers implementation of Python's Timsort" ' * Copyright (c) 2011 Vicent Marti'
  echo
  echo 'The MIT License:'
  notice src/util/hashmap.h 17 35 ' * Permission is hereby granted, free of charge, to any person obtaining' ' * SOFTWARE.'
} > _lic/tsort-NOTICE
notice src/util/hashmap.h 11 35 ' * This is a variation on khash.h from khlib 2013-05-02 (0.2.8)' ' * SOFTWARE.' > _lic/khash-NOTICE
for n in xdiff xdiff-xhistogram util-bsearch utf8proc tsort khash; do
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libgit2/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
