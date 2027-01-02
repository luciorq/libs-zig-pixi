#!/usr/bin/env bash
# libsodium's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), as
# Rtools45's MXE build (libsodium.mk). Not upstream's build.zig: it
# hard-codes its config.h answers (HAVE_* and DEV_MODE) instead of probing
# the target, writes no libsodium.pc and follows zig's build API, which
# changes between zig versions (slice4 PLAN.md). Only the library, sodium.h,
# sodium/*.h and libsodium.pc; no tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libsodium: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libsodium: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# --without-pthreads on Windows only: there sodium/core.c locks with a
# CRITICAL_SECTION (#ifdef _WIN32) and no other file uses pthreads, so the
# probe only adds "-lpthread -pthread" to Libs.private (Rtools45's
# libsodium.pc has them) for no symbol. On linux and macOS core.c locks
# with a pthread mutex (HAVE_PTHREAD), upstream's default, so pthreads
# stay on there and libsodium.pc keeps configure's Libs.private.
# configure leaves out -fstack-protector (no -lssp) and PIE on mingw by
# itself. The x86_64 assembly is off on Windows by configure's own check
# (Windows calling convention); the SIMD code paths are C with target
# attributes and runtime CPU detection.
case "${target_platform}" in
  win-*) threads=--without-pthreads ;;
  *) threads= ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure ${threads}
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libsodium: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libsodium.pc: on Windows Libs.private is empty without pthreads
# (checked); on linux and macOS it is configure's pthread flags, which
# close-pc folds into Libs.
# -DSODIUM_STATIC in Cflags on every OS (one .pc shape): sodium/export.h
#   with it SODIUM_EXPORT is empty. A MinGW consumer (clang, gcc) gets no
#   dllimport either way (the dllimport branch is _MSC_VER only), so the
#   define only matters to an MSVC-style consumer; elsewhere it only drops
#   visibility("default") from the declarations. It states that the
#   library is static.
# -ladvapi32 on Windows only: randombytes (sysrandom and internal) calls
#   RtlGenRandom (SystemFunction036 in advapi32) and asks for the library
#   only through `#pragma comment(lib, "advapi32.lib")`.
pcf="$z/lib/pkgconfig/libsodium.pc"
case "${target_platform}" in
  win-*)
    grep -E '^Libs\.private: *$' "$pcf" >/dev/null \
      || { echo "zig-libsodium: unexpected Libs.private in libsodium.pc:" >&2; cat "$pcf" >&2; exit 1; }
    syslibs="-ladvapi32" ;;
  *)
    grep -E '^Libs\.private: .*pthread' "$pcf" >/dev/null \
      || { echo "zig-libsodium: no pthread in libsodium.pc's Libs.private:" >&2; cat "$pcf" >&2; exit 1; }
    syslibs= ;;
esac
sed -i -E 's/^(Cflags:.*[^ ]) *$/\1 -DSODIUM_STATIC/' "$pcf"
grep -E '^Cflags:.* -DSODIUM_STATIC$' "$pcf" >/dev/null \
  || { echo "zig-libsodium: no Cflags line in libsodium.pc:" >&2; cat "$pcf" >&2; exit 1; }
if [ -n "${syslibs}" ]; then
  zig-toolchain close-pc --libs "${syslibs}" "$pcf"
else
  zig-toolchain close-pc "$pcf"
fi
install -Dm644 LICENSE "$z/licenses/libsodium/LICENSE"
# Notices of code in libsodium.a that LICENSE (ISC, Frank Denis) does not
# cover, which exist only in the source files' header comments (slice13
# D437): SHA-256, SHA-512 and PBKDF2-SHA256 from Tarsnap
# (hash_sha256_cp.c, hash_sha512_cp.c, pbkdf2-sha256.c; Colin Percival,
# BSD-2-Clause) and scrypt (pwhash_scryptsalsa208sha256_nosse.c and
# pwhash_scryptsalsa208sha256_sse.c; Colin Percival, Alexander Peslyak,
# BSD-2-Clause).
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-libsodium: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
s=src/libsodium
percival=' * Copyright 2005,2007,2009 Colin Percival'
mkdir -p _lic
{
  notice "$s/crypto_hash/sha256/cp/hash_sha256_cp.c" 3 25 "$percival" ' * SUCH DAMAGE.'
  echo
  notice "$s/crypto_hash/sha512/cp/hash_sha512_cp.c" 3 25 "$percival" ' * SUCH DAMAGE.'
  echo
  notice "$s/crypto_pwhash/scryptsalsa208sha256/pbkdf2-sha256.c" 2 24 "$percival" ' * SUCH DAMAGE.'
} > _lic/sha2-pbkdf2-NOTICE
{
  for v in nosse sse; do
    notice "$s/crypto_pwhash/scryptsalsa208sha256/${v}/pwhash_scryptsalsa208sha256_${v}.c" 2 28 ' * Copyright 2009 Colin Percival' ' * online backup system.'
    echo
  done
} > _lic/scrypt-NOTICE
for n in sha2-pbkdf2 scrypt; do
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libsodium/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
