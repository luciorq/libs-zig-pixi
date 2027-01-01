#!/usr/bin/env bash
# hiredis's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), with hiredis_ssl on zig-openssl's libssl from the host env, as
# Rtools45's MXE build (hiredis.mk: ENABLE_SSL=ON, no examples).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-hiredis: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-hiredis: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# OpenSSL is found by CMake's FindOpenSSL in the sub-prefix (the toolchain
# file's CMAKE_FIND_ROOT_PATH). No tests (hiredis-test.exe), no examples,
# no NuGet file (build/native/hiredis.targets).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DENABLE_SSL=ON \
  -DDISABLE_TESTS=ON \
  -DENABLE_EXAMPLES=OFF \
  -DENABLE_NUGET=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# share/hiredis and share/hiredis_ssl hold the CMake config (on WIN32
# hiredis installs it there; elsewhere lib/cmake); its targets file names
# the build's absolute path of libssl.a and libcrypto.a. Consumers read
# hiredis.pc.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake"

# The .pc files, closed as Rtools45's (MXE adds the system libraries);
# on linux and macOS no system library (upstream's CMake links none;
# hiredis_ssl's CA lookup is OpenSSL's default verify paths, slice7 D187):
#  hiredis.pc      Libs -lhiredis -lws2_32 -lcrypt32 (upstream's CMake
#                  links both PUBLIC on WIN32; the .pc.in has neither);
#  hiredis_ssl.pc  Libs -lhiredis_ssl -lws2_32 -lcrypt32 (ssl.c reads the
#                  Windows root store, CertOpenSystemStore), and libssl.pc
#                  (zig-openssl: libssl, libcrypto and their system
#                  libraries) for upstream's Libs.private "-lssl -lcrypto".
for m in hiredis hiredis_ssl; do
  pcf="$z/lib/pkgconfig/${m}.pc"
  grep -E "^Libs: -L\\\$\\{libdir\\} -l${m} *\$" "$pcf" >/dev/null \
    || { echo "zig-hiredis: unexpected Libs in ${m}.pc:" >&2; cat "$pcf" >&2; exit 1; }
done
pcf="$z/lib/pkgconfig/hiredis_ssl.pc"
grep -E '^Libs\.private: -lssl -lcrypto *$' "$pcf" >/dev/null \
  || { echo "zig-hiredis: unexpected Libs.private in hiredis_ssl.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E 's/^Libs\.private:.*$/Requires.private: libssl/' "$pcf"
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lws2_32 -lcrypt32" "$z/lib/pkgconfig/hiredis.pc" "$pcf" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/hiredis.pc" "$pcf" ;;
esac
install -Dm644 COPYING "$z/licenses/hiredis/COPYING"
# Copyright holders of code in libhiredis.a and libhiredis_ssl.a that
# COPYING (Salvatore Sanfilippo, Pieter Noordhuis) does not name, whose
# notices exist only in the source files' header comments, all
# BSD-3-Clause (slice13 D437): alloc.c (Michael Grunder), sockcompat.c
# (Marcus Geelnard), sds.c (Oran Agra, Redis Labs), hiredis.c and net.c
# (Matt Stancliff, Jan-Erik Rediger), ssl.c (Redis Labs).
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-hiredis: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
end=' * POSSIBILITY OF SUCH DAMAGE.'
mkdir -p _lic
notice alloc.c 2 28 ' * Copyright (c) 2020, Michael Grunder <michael dot grunder at gmail dot com>' "$end" > _lic/alloc-NOTICE
notice sockcompat.c 2 28 ' * Copyright (c) 2019, Marcus Geelnard <m at bitsnbites dot eu>' "$end" > _lic/sockcompat-NOTICE
notice sds.c 1 30 '/* SDSLib 2.0 -- A C dynamic strings library' "$end" > _lic/sds-NOTICE
{
  notice hiredis.c 2 31 ' * Copyright (c) 2009-2011, Salvatore Sanfilippo <antirez at gmail dot com>' "$end"
  echo
  notice net.c 1 32 '/* Extracted from anet.c to work properly with Hiredis error reporting.' "$end"
} > _lic/hiredis-net-NOTICE
notice ssl.c 2 30 ' * Copyright (c) 2009-2011, Salvatore Sanfilippo <antirez at gmail dot com>' "$end" > _lic/ssl-NOTICE
for n in alloc sockcompat sds hiredis-net ssl; do
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/hiredis/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
