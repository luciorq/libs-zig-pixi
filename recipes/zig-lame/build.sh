#!/usr/bin/env bash
# LAME's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), as
# Rtools45's MXE build (lame.mk: --disable-frontend --disable-gtktest).
# Only the library, lame/lame.h and lame.pc.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-lame: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-lame: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# --disable-frontend: no lame program. --disable-decoder: 3.101 decodes
#   through an external libmpg123 (PKG_CHECK_MODULES), which only the
#   frontend and lame_decode* use; without libmpg123 configure stops
#   unless the decoder is off (FFMPEG-D3).
# --disable-gtktest and GTK_CONFIG=no: configure.ac runs AM_PATH_GTK
#   (the mp3x frame analyzer, off by default) unconditionally; with them it
#   never looks for the build machine's gtk-config.
# CFLAGS: LAME adds its own optimization flags (-O3 -ffast-math ...) only
#   when the caller gives no CFLAGS (configure.ac "if someone supplies own
#   CFLAGS, we don't add our own"); the activation's CFLAGS are given, so
#   -O2 here, as zig-libsodium, and no -ffast-math. The SSE quantizer
#   (libmp3lame/vector, xmmintrin.h) is configure's own choice on x86_64;
#   the i386 nasm routines are for 32-bit x86 only (--enable-nasm).
# -Wno-error=incompatible-pointer-types: 3.101's new UTF-8 ID3 functions
#   (id3tag_set_textinfo_utf8, declared so in lame.h, and
#   id3tag_set_genre_utf8) take `unsigned short const *` and pass it to
#   `char const *` helpers; zig's clang makes that an error by default
#   (FFMPEG-F1). The flag keeps it the warning older compilers give, the
#   code as upstream compiles it; FFmpeg writes ID3 tags itself and calls
#   no id3tag_* function.
mkdir -p _build && cd _build
CFLAGS="-O2 -Wno-error=incompatible-pointer-types ${CFLAGS}" GTK_CONFIG=no zig-toolchain configure ../configure \
  --disable-frontend --disable-decoder --disable-gtktest
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard); make install also puts LAME's HTML docs
# and the lame(1) man page under share/, which no zig-* package ships
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/share"
[ ! -e "$z/bin" ] || { echo "zig-lame: unexpected bin/ in the sub-prefix" >&2; ls -R "$z/bin" >&2; exit 1; }

# lame.pc (3.101's libmp3lame/lame.pc.in): Libs -lmp3lame, Cflags
# -I${includedir}/lame, kept as upstream writes it (code includes
# <lame.h> with it; FFmpeg includes <lame/lame.h> and checks for the
# library without pkg-config, zig-ffmpeg's build passes the include
# directory itself). No Libs.private: libm only (no -lm added, CONTRACT
# 2), no Windows system library (LAME calls none).
zig-toolchain close-pc "$z/lib/pkgconfig/lame.pc"
install -Dm644 COPYING "$z/licenses/lame/COPYING"
install -Dm644 LICENSE "$z/licenses/lame/LICENSE"
# the notices of the two libmp3lame.a members without LAME's
# LGPL-2.0-or-later header (slice13 D437):
# - the ReplayGain analysis (libmp3lame/gain_analysis.c, gain_analysis.o)
#   is LGPL-2.1-or-later, and the tarball has only the Library GPL 2.0
#   text (COPYING): the recipe's LGPL-2.1-or-later.txt is the SPDX License
#   List v3.29.0 text
#   (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/LGPL-2.1-or-later.txt,
#   sha256 5749785c8bdefafcb5d798270ed0a967036fe2ca63dcedade1627565dfef81d2).
# - the FFT/FHT routines of Ron Mayer with Takehiro Tominaga's changes
#   (libmp3lame/fft.c, fft.o) carry a credit notice with no licence grant
#   of its own, only in the file's header: lines 2-32; the build fails if
#   the lines are not those.
[ "$(sed -n 1p "${RECIPE_DIR}/LGPL-2.1-or-later.txt")" = 'GNU LESSER GENERAL PUBLIC LICENSE' ] \
  && sed -n 3p "${RECIPE_DIR}/LGPL-2.1-or-later.txt" | grep -qF 'Version 2.1, February 1999' \
  || { echo "zig-lame: ${RECIPE_DIR}/LGPL-2.1-or-later.txt is not the LGPL 2.1 text" >&2; exit 1; }
install -Dm644 "${RECIPE_DIR}/LGPL-2.1-or-later.txt" "$z/licenses/lame/LGPL-2.1"
f=libmp3lame/fft.c
sed -n 3p "$f" | grep -qF 'Copyright 1988, 1993; Ron Mayer' \
  && sed -n 32p "$f" | grep -qF 'Takehiro  - some dirty hack for speed up' \
  || { echo "zig-lame: $f lines 2-32 are not the Ron Mayer notice" >&2; exit 1; }
mkdir -p _lic
{ printf '%s, lines 2-32:\n' "$f"; sed -n '2,32p' "$f"; } > _lic/fft-NOTICE
install -Dm644 _lic/fft-NOTICE "$z/licenses/lame/fft-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
