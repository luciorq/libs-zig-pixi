#!/usr/bin/env bash
# libvorbis's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), on zig-libogg. zig-toolchain's activation script set CMAKE_ARGS,
# ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libvorbis: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libvorbis: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# CMake, not configure (FFMPEG-D4). -fsigned-char: upstream's configure
# passes it for every gcc-compatible compiler (its CFLAGS for each host
# triple end in it), its CMake build does not; plain char is unsigned on
# aarch64 linux, so the flag keeps one meaning of char on all six subdirs.
# CMAKE_POLICY_VERSION_MINIMUM: libvorbis 1.3.7 asks for CMake 2.8.12,
# which CMake 4 refuses without it. find_package(Ogg) takes zig-libogg's
# OggConfig.cmake from the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH). The libraries, headers, .pc and CMake package
# files; no tests, no examples (neither is in the install).
CFLAGS="${CFLAGS} -fsigned-char" cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DINSTALL_CMAKE_PACKAGE_MODULE=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libvorbis: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# VorbisConfig.cmake (configure_package_config_file) and
# VorbisTargets.cmake are relative to their own directory; nothing under
# lib/cmake may name the host prefix
if grep -rn -F "${PREFIX}" "$z/lib/cmake/Vorbis"; then echo "zig-libvorbis: absolute prefix in lib/cmake/Vorbis" >&2; exit 1; fi

# vorbis.pc: Requires.private ogg and an empty Libs.private (libvorbis's
# CMake build never sets VORBIS_LIBS; its libm, found on every OS by
# check_library_exists, is only in VorbisTargets.cmake, and zig needs no
# -lm, CONTRACT 2, D199); vorbisenc.pc and vorbisfile.pc: Requires.private
# vorbis. close-pc makes the Requires public (the closure without
# --static). No Windows system library: libvorbis calls none.
zig-toolchain close-pc "$z/lib/pkgconfig/vorbis.pc" "$z/lib/pkgconfig/vorbisenc.pc" "$z/lib/pkgconfig/vorbisfile.pc"
install -Dm644 COPYING "$z/licenses/libvorbis/COPYING"
# the LPC routines (autocorrelator, LPC coefficient estimator) in
# lib/lpc.c, lpc.o in libvorbis.a on every subdir, derive from the GSM
# 06.10 code of Jutta Degener and Carsten Bormann (TU Berlin; a
# permissive notice with no SPDX id, slice13 D437). COPYING holds only
# Xiph's text; the notice exists only in the file's header: lines 17-41,
# Xiph's preservation paragraph and the preserved copyright; the build
# fails if the lines are not those.
f=lib/lpc.c
sed -n 17p "$f" | grep -qF 'Some of these routines (autocorrelator, LPC coefficient estimator)' \
  && sed -n 25p "$f" | grep -qF 'Copyright 1992, 1993, 1994 by Jutta Degener and Carsten Bormann,' \
  && sed -n 41p "$f" | grep -qxF 'Carsten Bormann' \
  || { echo "zig-libvorbis: $f lines 17-41 are not the Degener/Bormann notice" >&2; exit 1; }
mkdir -p _lic
{ printf '%s, lines 17-41:\n' "$f"; sed -n '17,41p' "$f"; } > _lic/lpc-LICENSE
install -Dm644 _lic/lpc-LICENSE "$z/licenses/libvorbis/lpc-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
