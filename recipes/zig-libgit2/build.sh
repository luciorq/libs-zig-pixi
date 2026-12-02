#!/usr/bin/env bash
# libgit2's own CMake build (D1), static only (D3), into the sub-prefix (D2),
# on zig-pcre2, zig-libssh2 (and its zig-openssl) and zig-zlib from the host
# env. zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, DLLTOOL, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11): $ZIG_BIN when the upstream-zig leg sets it; either way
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
CFLAGS="${CFLAGS} -DPCRE2_STATIC"
export CFLAGS
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -lcrypto -lz -lws2_32 -lgdi32 -lcrypt32 -lbcrypt -luser32 -ladvapi32" \
  -DDLLTOOL="$(command -v "${DLLTOOL}")" \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DBUILD_SHARED_LIBS=OFF \
  -DBUILD_TESTS=OFF \
  -DBUILD_CLI=OFF \
  -DBUILD_EXAMPLES=OFF \
  -DBUILD_FUZZERS=OFF \
  -DUSE_HTTPS=WinHTTP \
  -DUSE_SHA1=CollisionDetection \
  -DUSE_SSH=libssh2 \
  -DREGEX_BACKEND=pcre2 \
  -DUSE_BUNDLED_ZLIB=OFF \
  -DUSE_HTTP_PARSER=builtin \
  -DUSE_GSSAPI=OFF \
  -DUSE_THREADS=ON
f=_build/src/util/git2_features.h
for d in GIT_THREADS GIT_SSH GIT_SSH_LIBSSH2 GIT_SSH_LIBSSH2_MEMORY_CREDENTIALS GIT_HTTPS GIT_WINHTTP GIT_REGEX_PCRE2 GIT_COMPRESSION_ZLIB GIT_SHA1_COLLISIONDETECT GIT_SHA256_WIN32; do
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

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib
# lib/cmake/libgit2 goes: libgit2Targets.cmake names the build's absolute
# paths of libpcre2-8.a, libssh2.a and libz.a; consumers read libgit2.pc.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/libgit2"
rmdir "$z/lib/cmake" 2>/dev/null || true

# libgit2.pc: Libs.private has -lssh2 (libgit2 found libssh2 without
# pkg-config) and the Windows libraries, but not -lwinhttp (a MinGW build
# links its own import library); Requires.private has libpcre2-8 and zlib.
# libssh2 goes to Requires (its .pc brings libcrypto and its system
# libraries), -lwinhttp to Libs; libgit2's .pc quotes its paths, which
# close-pc's prefix rewrite does not read, so the quotes go first.
pcf="$z/lib/pkgconfig/libgit2.pc"
sed -i -E 's/^(prefix|libdir|includedir)="(.*)"$/\1=\2/' "$pcf"
grep -E '^Libs\.private:.* -lssh2( |$)' "$pcf" >/dev/null \
  || { echo "zig-libgit2: -lssh2 missing from Libs.private:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E '/^Libs\.private:/s/ -lssh2( |$)/\1/; s/^Requires\.private: (.*)$/Requires.private: \1 libssh2/' "$pcf"
# advapi32 (CryptAcquireContextA, RegOpenKeyExW, ...) and user32
# (wsprintfW): zig links both by default, named for CONTRACT 3
zig-toolchain close-pc --libs "-lwinhttp -ladvapi32 -luser32" "$pcf"
for w in -lgit2 -lwinhttp -lrpcrt4 -lcrypt32 -lole32 -lws2_32 -lsecur32; do
  grep -E "^Libs:.* ${w}( |$)" "$pcf" >/dev/null \
    || { echo "zig-libgit2: '${w}' missing from libgit2.pc:" >&2; cat "$pcf" >&2; exit 1; }
done
req=$(sed -n -E 's/^Requires: *//p' "$pcf" | tr ', ' '\n\n' | sed '/^$/d' | sort | tr '\n' ' ')
[ "$req" = "libpcre2-8 libssh2 zlib " ] \
  || { echo "zig-libgit2: unexpected Requires in libgit2.pc ($req):" >&2; cat "$pcf" >&2; exit 1; }
install -Dm644 COPYING "$z/licenses/libgit2/COPYING"
