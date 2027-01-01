#!/usr/bin/env bash
# FFmpeg's own configure + make (D1), static only (D3), into the
# sub-prefix (D2). FFmpeg's configure is not autoconf, so it is called
# directly with its own cross options, not through `zig-toolchain
# configure`. zig-toolchain's activation script set ZIG_LIBS_PREFIX,
# ZIG_LIBS_DESTDIR, CC, CXX, AR, RANLIB, CFLAGS, PKG_CONFIG_LIBDIR.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-ffmpeg: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-ffmpeg: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# rattler-build exports SUBDIR (the target subdir, linux-64, ...); FFmpeg's
# ffbuild/common.mak defines its compile pattern rules only `ifndef
# SUBDIR` (its own variable for the per-library makefiles), so with it
# set make finds no rule for the objects and `ar` fails on missing .o
# files (FFMPEG-F2)
unset SUBDIR

z="${ZIG_LIBS_PREFIX}"
triple="${z##*/}"               # the sub-prefix directory: zig's triple without the floor
gnu="${CC%-cc}"                  # the wrappers' GNU triple (x86_64-w64-mingw32, ...)
case "${target_platform}" in
  win-64) os=mingw32 arch=x86_64 ;;
  win-arm64) os=mingw32 arch=aarch64 ;;
  linux-64) os=linux arch=x86_64 ;;
  linux-aarch64) os=linux arch=aarch64 ;;
  osx-64) os=darwin arch=x86_64 ;;
  osx-arm64) os=darwin arch=aarch64 ;;
  *) echo "zig-ffmpeg: unknown target_platform ${target_platform}" >&2; exit 1 ;;
esac

# x86_64 assembly: nasm through zig-toolchain's nasm link (slice10 D286:
# runs nasm in the source's directory on its bare name, no build path in
# the object; --reproducible, no COFF time stamp), first on PATH so
# --x86asmexe=nasm finds it (FFMPEG-D8). aarch64 assembly (.S, GNU syntax)
# goes through $CC, zig's clang, as FFmpeg's default AS is the C compiler.
nasm_dir="${BUILD_PREFIX}/lib/zig-toolchain/nasm"
[ -x "$nasm_dir/nasm" ] || { echo "zig-ffmpeg: no $nasm_dir/nasm (zig-toolchain 0.4.0 or later)" >&2; exit 1; }
export PATH="$nasm_dir:$PATH"

# Threads (FFMPEG-D10): Win32 threads on Windows (no winpthreads), pthreads
# elsewhere; --disable-autodetect also turns off the thread libraries'
# detection, so one is enabled by name. PIC on linux (the archives link
# into R packages' shared objects, slice7 D176; FFmpeg's x86 assembly has
# PIC variants); macOS code is always PIC, Windows has none.
case "${os}" in
  mingw32) threads=--enable-w32threads pic= ;;
  linux) threads=--enable-pthreads pic=--enable-pic ;;
  darwin) threads=--enable-pthreads pic= ;;
esac

# FFMPEG_CONFIGURATION (the configure arguments, quoted) is compiled into
# every library (avcodec_configuration(), ...): no argument may hold a
# build path (pkgtest2 check 3, D22). So (FFMPEG-D7): the neutral prefix
# /zig-libs/<triple> (as zig-toolchain configure and zig-openssl), the
# install through DESTDIR=$ZIG_LIBS_DESTDIR; the tools by bare name (the
# wrappers and llvm-nm, pkg-config and the nasm link are on PATH); the
# sub-prefix's include and lib directories through CFLAGS and LDFLAGS,
# which configure keeps from the environment and never records there.
# -DLZMA_API_STATIC (liblzma.pc's Cflags): FFmpeg looks for liblzma and
# bzip2 without pkg-config (check_lib), and Windows' lzma.h declares
# dllimport without it. --host-cc: configure never runs the build
# machine's gcc (it is only called for host tools, which this build does
# not need); the linux-64 wrapper, as the build machine is linux-64.
# -fvisibility=hidden on linux (FFMPEG-D12): FFmpeg's x86 inline assembly
# addresses its constant tables (ff_M24A, ff_pw_*, ...) RIP-relative, and
# lld refuses an R_X86_64_PC32 relocation against a preemptible (default
# visibility) symbol in a shared object, so the archives did not link into
# one (an R package); FFmpeg's own shared libraries avoid it with
# -Bsymbolic. Hidden symbols link the same from a static archive and stay
# local to the shared object that links them (r-zig's version script
# does the same for every zig-* archive, CONTRACT 6; zig-pcre2 10.50
# hides its symbols too). macOS (Mach-O has no symbol preemption inside
# an image) and Windows (COFF) are built as upstream.
vis=
case "${os}" in linux) vis=-fvisibility=hidden ;; esac
# ASFLAGS, for the aarch64 .S files ($(AS) is the C compiler wrapper): the
# activation's CFLAGS (-g0, -ffunction-sections, the SRC_DIR prefix map)
# on every OS. FFmpeg reads ASFLAGS; the activation sets only CMake's
# ASMFLAGS (linux and macOS). zig cc writes DWARF for an assembler source
# unless -g0 is given, whatever the -O level, and its DW_AT_comp_dir is the
# work directory: without this every linux-aarch64 NEON object held a
# build path (pkgtest2 check 3; FFMPEG-F5).
export ASFLAGS="${CFLAGS}"
export CFLAGS="${CFLAGS} ${vis} -I$z/include $(pkg-config --cflags liblzma)"
export LDFLAGS="-L$z/lib"
# The sub-prefix's lib directory as pkgconf's system library directory
# (FFMPEG-D13): pkgconf leaves its -L out of every `pkg-config --libs`
# (aom, libwebp, vorbis, ... give `-laom -lm`, not
# `-L<sub-prefix>/lib -laom -lm`, probe on pkgconf 3.0.11), so the
# absolute host path never reaches configure's extralibs and the .pc files
# FFmpeg writes from them; LDFLAGS above already has the directory for
# configure's link tests and the build.
export PKG_CONFIG_SYSTEM_LIBRARY_PATH="$z/lib"

# The libraries CRAN's av links, LGPL (FFMPEG-D2, FFMPEG-D6):
# --disable-autodetect: nothing from the build machine or the SDK is
#   picked up by itself (no iconv, SDL2, xlib, VAAPI, VDPAU, CUDA, AMF,
#   Vulkan, D3D11VA/D3D12VA/DXVA2, Media Foundation, Schannel,
#   SecureTransport, Apple frameworks); every external library is named
#   below and checked in config.h after configure.
# zlib, bzlib, lzma: zig-zlib, zig-bzip2, zig-xz (PNG, TIFF, Matroska
#   compressed tracks, ...). libmp3lame (zig-lame), libvorbis
#   (zig-libvorbis on zig-libogg), libaom (zig-aom: AV1 encoding and
#   decoding), libwebp (zig-libwebp: WebP and animated WebP encoding).
# No GPL or nonfree library (no --enable-gpl, --enable-nonfree or
#   --enable-version3): the build is LGPL-2.1-or-later. FFmpeg 7.1 also
#   builds three GPL-2.0-or-later parts without --enable-gpl (their file
#   headers; FFMPEG-D14): libavfilter/qp_table.c for the codecview
#   filter and libavfilter/perlin.c for the perlin source, both filters
#   off here, and the aarch64 AC-3 DSP code (patch 0005). The archives
#   are checked for their objects after the build.
# No programs (ffmpeg, ffprobe), no docs, no libavdevice (av does not link
#   it; its capture devices need platform APIs: dshow, gdigrab, v4l2,
#   AVFoundation), no libpostproc (GPL only). The network protocols
#   (tcp, udp, http, rtp, ...) stay; no TLS library.
# --disable-debug: no -g (objects without DWARF build paths);
#   --disable-stripping: nothing to strip in static archives.
./configure \
  --prefix="/zig-libs/${triple}" \
  --enable-cross-compile \
  --target-os="${os}" \
  --arch="${arch}" \
  --cc="${gnu}-cc" \
  --cxx="${gnu}-c++" \
  --ar="${gnu}-ar" \
  --ranlib="${gnu}-ranlib" \
  --strip="${gnu}-strip" \
  --nm="llvm-nm -g" \
  --pkg-config=pkg-config \
  --x86asmexe=nasm \
  --host-cc=x86_64-linux-gnu-cc \
  --enable-static \
  --disable-shared \
  ${pic} \
  ${threads} \
  --disable-autodetect \
  --disable-programs \
  --disable-doc \
  --disable-avdevice \
  --disable-postproc \
  --disable-debug \
  --disable-stripping \
  --enable-zlib \
  --enable-bzlib \
  --enable-lzma \
  --enable-libmp3lame \
  --enable-libvorbis \
  --enable-libaom \
  --enable-libwebp \
  --disable-filter=codecview \
  --disable-filter=perlin \
  || { echo "zig-ffmpeg: configure failed; ffbuild/config.log:" >&2; tail -n 80 ffbuild/config.log >&2; exit 1; }

# What configure found, checked: the external libraries, the assembly
# (x86asm on x86_64, NEON on aarch64; FFMPEG-D8), the thread library, and
# no build path in FFMPEG_CONFIGURATION.
want="CONFIG_ZLIB CONFIG_BZLIB CONFIG_LZMA CONFIG_LIBMP3LAME CONFIG_LIBVORBIS CONFIG_LIBAOM CONFIG_LIBWEBP CONFIG_LIBWEBP_ANIM_ENCODER CONFIG_STATIC"
case "${arch}" in
  x86_64) want="${want} HAVE_X86ASM HAVE_SSE2_EXTERNAL HAVE_AVX2_EXTERNAL" ;;
  aarch64) want="${want} HAVE_NEON HAVE_NEON_EXTERNAL" ;;
esac
case "${os}" in
  mingw32) want="${want} HAVE_W32THREADS" ;;
  *) want="${want} HAVE_PTHREADS" ;;
esac
for w in ${want}; do
  grep -q "^#define ${w} 1$" config.h config_components.h \
    || { echo "zig-ffmpeg: ${w} is not 1 after configure" >&2; grep -h "define ${w} " config.h config_components.h >&2 || true; exit 1; }
done
for w in CONFIG_GPL CONFIG_NONFREE CONFIG_VERSION3 CONFIG_SHARED CONFIG_AVDEVICE CONFIG_POSTPROC; do
  grep -q "^#define ${w} 0$" config.h config_components.h \
    || { echo "zig-ffmpeg: ${w} is not 0 after configure" >&2; exit 1; }
done
if grep -n 'FFMPEG_CONFIGURATION' config.h | grep -E "${PREFIX}|${SRC_DIR}|${BUILD_PREFIX}"; then
  echo "zig-ffmpeg: a build path in FFMPEG_CONFIGURATION" >&2; exit 1
fi
grep 'FFMPEG_CONFIGURATION' config.h

make -j"${CPU_COUNT:-2}"
# the libraries, their headers and .pc files only: `make install` also
# puts the examples and data files (doc/examples, ffprobe.xsd, presets)
# under share/ffmpeg, which no zig-* package ships
make install-libs install-headers DESTDIR="${ZIG_LIBS_DESTDIR}"
# no GPL object in an archive (FFMPEG-D14): the three parts above
for a in libavfilter libavcodec; do
  "${gnu}-ar" t "$z/lib/$a.a" > "$SRC_DIR/$a.members" \
    || { echo "zig-ffmpeg: cannot list $a.a" >&2; exit 1; }
  [ -s "$SRC_DIR/$a.members" ] || { echo "zig-ffmpeg: $a.a lists no member" >&2; exit 1; }
  ! grep -E '^(qp_table|perlin|vf_codecview|vsrc_perlin|ac3dsp_init_aarch64|ac3dsp_neon)\.o$' "$SRC_DIR/$a.members" \
    || { echo "zig-ffmpeg: GPL objects in $a.a (above)" >&2; exit 1; }
done

# (the host prefix also holds the dependencies' files, zig-xz's bin/xz and
# zig-libwebp's share/WebP among them: rattler-build packages only the new
# files, so the check names FFmpeg's own)
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
for f in "$z"/bin/ffmpeg* "$z"/bin/ffprobe* "$z"/share/ffmpeg "$z"/lib/libavdevice* "$z"/lib/libpostproc*; do
  [ ! -e "$f" ] || { echo "zig-ffmpeg: unexpected $f" >&2; exit 1; }
done

# The .pc files (ffbuild/pkgconfig_generate.sh; static build): Requires
# names the other FFmpeg modules, Libs the library and, after it, the
# system and external libraries configure found (extralibs), including
# each pkg-config library's own `pkg-config --libs`, without -L
# (PKG_CONFIG_SYSTEM_LIBRARY_PATH above). No Libs.private in a static
# build; close-pc checks that no absolute path is in them. Windows system
# libraries come from configure's own checks (ws2_32 for the network code,
# bcrypt for av_random_bytes, ...), shown by the cat below.
for pc in "$z"/lib/pkgconfig/lib{avutil,swresample,swscale,avcodec,avformat,avfilter}.pc; do
  echo "zig-ffmpeg: ${pc##*/}:"; cat "$pc"
done
zig-toolchain close-pc "$z"/lib/pkgconfig/lib{avutil,swresample,swscale,avcodec,avformat,avfilter}.pc
install -Dm644 LICENSE.md "$z/licenses/ffmpeg/LICENSE.md"
install -Dm644 COPYING.LGPLv2.1 "$z/licenses/ffmpeg/COPYING.LGPLv2.1"

# The notices of third-party code compiled into the archives that exist
# only in source-file headers (slice13 D437; the archive members of
# linux-64, win-64 and linux-aarch64 matched against the file headers).
# Each block is copied from the pinned source after checking a line near
# its start and its last line (a moved header stops the build), under a
# line naming the file and the lines. Every subdir installs every file,
# also the two for one architecture's assembly (x86inc: the x86_64
# objects; fdctdsp_neon: the aarch64 ones), so there is one build path.
# notice_block <file> <first> <last> <guard line> <guard text> <last-line text>
notice_block() {
  local f=$1 a=$2 b=$3 g=$4 gt=$5 bt=$6
  sed -n "${g}p" "$f" | grep -qF -- "$gt" \
    && sed -n "${b}p" "$f" | grep -qF -- "$bt" \
    || { echo "zig-ffmpeg: $f lines ${a}-${b} are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$f" "$a" "$b"
  sed -n "${a},${b}p" "$f"
  printf '\n'
}
lic="$z/licenses/ffmpeg"
mkdir -p _lic
isc_end='OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.'
bsd_end='SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
# x264's x86 abstraction layer (ISC), which every x86 .asm file includes
notice_block libavutil/x86/x86inc.asm 2 21 4 'Copyright (C) 2005-2024 x264 project' "$isc_end" > _lic/x86inc-LICENSE
# libjpeg-turbo's Armv8 NEON forward DCT (Zlib)
notice_block libavcodec/aarch64/fdctdsp_neon.S 2 27 2 'Armv8 Neon optimizations for libjpeg-turbo' \
  '3. This notice may not be removed or altered from any source distribution.' > _lic/fdctdsp_neon-LICENSE
# the IJG DCT code (jfdctfst.c, jfdctint_template.c through jfdctint.c,
# jrevdct.c): its condition (2) asks executable-only distributions to say
# the first line; LICENSE.md also asks for changes to be indicated
{
  printf '%s\n\n' 'This software is based in part on the work of the Independent JPEG Group.'
  printf '%s\n%s\n\n' 'FFmpeg changed these files; the changes are recorded in FFmpeg'"'"'s version' \
    'history (https://git.ffmpeg.org/ffmpeg.git) for each file named below.'
  for f in libavcodec/jfdctfst.c libavcodec/jfdctint_template.c libavcodec/jrevdct.c; do
    notice_block "$f" 2 37 2 'This file is part of the Independent JPEG Group' 'assumed by the product vendor.'
  done
} > _lic/ijg-LICENSE
# zlib's Adler-32 (Zlib)
notice_block libavutil/adler32.c 2 21 5 'Copyright (C) 1995 Mark Adler' \
  '3. This notice may not be removed or altered' > _lic/adler32-LICENSE
# musl's scanf core (MIT)
notice_block libavutil/avsscanf.c 2 21 2 'Copyright (c) 2005-2014 Rich Felker, et al.' \
  'SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.' > _lic/avsscanf-LICENSE
# MIPS Technologies' fixed-point code (BSD-3-Clause, dual with LGPL)
{
  notice_block libavutil/fixed_dsp.c 2 27 3 'MIPS Technologies, Inc., California.' 'SUCH DAMAGE.'
  notice_block libavcodec/aacsbr_fixed.c 2 27 3 'MIPS Technologies, Inc., California.' 'SUCH DAMAGE.'
} > _lic/mips-LICENSE
# libuuid-derived UUID parsing (BSD-3-Clause)
notice_block libavutil/uuid.c 23 49 23 "Copyright (C) 1996, 1997 Theodore Ts'o." 'DAMAGE.' > _lic/uuid-LICENSE
# Boost-derived av_bessel_i0 and the erf fallback (BSL-1.0)
{
  notice_block libavutil/mathematics.c 228 254 233 'Boost Software License - Version 1.0 - August 17th, 2003' 'DEALINGS IN THE SOFTWARE.'
  notice_block libavutil/libm.h 92 119 98 'Boost Software License - Version 1.0 - August 17th, 2003' 'DEALINGS IN THE SOFTWARE.'
} > _lic/boost-LICENSE
# OpenJPEG-derived JPEG 2000 encoder parts (BSD-2-Clause)
notice_block libavcodec/j2kenc.c 25 57 28 'Copyright (c) 2002-2007, Communications and Remote Sensing Laboratory' \
  'POSSIBILITY OF SUCH DAMAGE.' > _lic/j2kenc-LICENSE
# OpenHTJ2K-derived HTJ2K block decoder (BSD-3-Clause)
notice_block libavcodec/jpeg2000htdec.c 22 47 22 'Copyright 2019 - 2021, Osamu Watanabe' "$bsd_end" > _lic/jpeg2000htdec-LICENSE
# dav1d-derived AOM film grain synthesis (BSD-2-Clause)
notice_block libavcodec/aom_film_grain_template.c 23 47 23 '2018, Niklas Haas' "$bsd_end" > _lic/aom_film_grain-LICENSE
# VVC reference software (VTM) 1-D transforms (BSD-3-Clause)
notice_block libavcodec/vvc/itx_1d.c 23 53 28 'Copyright (c) 2010-2021, ITU/ISO/IEC' \
  'THE POSSIBILITY OF SUCH DAMAGE.' > _lic/vvc-itx_1d-LICENSE
# WebRTC iLBC decoder (BSD-3-Clause; ilbcdata.h has the same lines)
notice_block libavcodec/ilbcdec.c 2 30 2 'Copyright (c) 2013, The WebRTC project authors.' \
  'OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/ilbc-LICENSE
# Speex decoder code (BSD-3-Clause, dual with LGPL; speexdata.h the same)
notice_block libavcodec/speexdec.c 2 35 2 'Copyright 2002-2008  Xiph.org Foundation' "$bsd_end" > _lic/speex-LICENSE
# Cinepak encoder (MIT)
notice_block libavcodec/cinepakenc.c 2 24 2 'Cinepak encoder (c) 2011 Tom' 'OTHER DEALINGS IN THE SOFTWARE.' > _lic/cinepakenc-LICENSE
# floating-point AAN DCT (ISC)
notice_block libavcodec/faandct.c 2 18 5 'Copyright (c) 2003 Michael Niedermayer' "$isc_end" > _lic/faandct-LICENSE
# Interplay ACM decoder (ISC)
notice_block libavcodec/interplayacm.c 2 18 4 'Copyright (c) 2004-2008 Marko Kreen' "$isc_end" > _lic/interplayacm-LICENSE
# ZeroCodec decoder (ISC)
notice_block libavcodec/zerocodec.c 2 16 4 'Copyright (c) 2012, Derek Buitenhuis' "$isc_end" > _lic/zerocodec-LICENSE
# Nellymoser codec (MIT; nellymoser.h and nellymoserdec.c the same text)
notice_block libavcodec/nellymoser.c 2 25 6 'Copyright (c) 2007 Loic Minier' 'DEALINGS IN THE SOFTWARE.' > _lic/nellymoser-LICENSE
# texture block (de)compression (MIT)
{
  notice_block libavcodec/texturedsp.c 3 22 3 'Copyright (C) 2009 Benjamin Dobell, Glass Echidna' 'IN THE SOFTWARE.'
  notice_block libavcodec/texturedspenc.c 3 23 3 'Copyright (C) 2015 Vittorio Giovara' 'IN THE SOFTWARE.'
} > _lic/texturedsp-LICENSE
# VC-1 MMX DSP, x86 (MIT; vc1dsp_mmx.c the same lines)
notice_block libavcodec/x86/vc1dsp_init.c 2 24 3 'Copyright (c) 2007 Christophe GISQUET' \
  'OTHER DEALINGS IN THE SOFTWARE.' > _lic/vc1dsp_x86-LICENSE
# Ogg demuxer (MIT)
{
  notice_block libavformat/oggdec.c 8 28 8 'Copyright (C) 2005  Michael Ahlberg, M' 'DEALINGS IN THE SOFTWARE.'
  notice_block libavformat/oggparsespeex.c 2 22 2 'Copyright (C) 2008  Reimar D' 'DEALINGS IN THE SOFTWARE.'
  notice_block libavformat/oggparsetheora.c 2 22 2 'Copyright (C) 2005  Matthieu CASTET, Alex Beregszaszi' 'DEALINGS IN THE SOFTWARE.'
} > _lic/oggdec-LICENSE
# Audible AA header parsing from jteeuwen/audible (BSD-1-Clause)
notice_block libavformat/aadec.c 5 23 6 'Copyright (c) 2001-2014, Jim Teeuwen' "$bsd_end" > _lic/aadec-LICENSE
# RNNoise-derived arnndn filter (BSD-2-Clause)
notice_block libavfilter/af_arnndn.c 2 31 2 'Copyright (c) 2018 Gregor Richards' "$bsd_end" > _lic/arnndn-LICENSE
# deesser filter (MIT)
notice_block libavfilter/af_deesser.c 2 20 2 'Copyright (c) 2018 Chris Johnson' 'SOFTWARE.' > _lic/deesser-LICENSE
# HDCD decoder filter (BSD-3-Clause)
notice_block libavfilter/af_hdcd.c 2 29 2 'Copyright (C) 2010, Chris Moeller,' "$bsd_end" > _lic/hdcd-LICENSE
# libebur128-based loudness code (MIT): the copyright line and the
# quoted libebur128 licence
{
  notice_block libavfilter/ebur128.c 2 2 2 'Copyright (c) 2011 Jan Kokem' 'Copyright (c) 2011 Jan Kokem'
  notice_block libavfilter/ebur128.c 20 41 23 'Libebur128 has the following copyright:' 'THE SOFTWARE.'
} > _lic/ebur128-LICENSE
# Gaussian blur (BSD-2-Clause; gblur.h and vf_gblur_init.h the same lines)
notice_block libavfilter/vf_gblur.c 2 25 2 'Copyright (c) 2011 Pascal Getreuer' "$bsd_end" > _lic/gblur-LICENSE
# avgblur, bilateral, bm3d, deband and morpho filters (MIT)
notice_block libavfilter/vf_avgblur.c 2 20 2 'Copyright (c) 2016 Paul B Mahol' 'SOFTWARE.' > _lic/avgblur-LICENSE
notice_block libavfilter/vf_bilateral.c 2 21 2 'Copyright (c) 2017 Ming Yang' 'SOFTWARE.' > _lic/bilateral-LICENSE
notice_block libavfilter/vf_bm3d.c 2 23 2 'Copyright (c) 2015-2016 mawen1250' 'SOFTWARE.' > _lic/bm3d-LICENSE
notice_block libavfilter/vf_deband.c 2 21 2 'Copyright (c) 2015 Niklas Haas' 'SOFTWARE.' > _lic/deband-LICENSE
notice_block libavfilter/vf_morpho.c 2 23 2 'Copyright (c) 2016 ReneBrals' 'SOFTWARE.' > _lic/morpho-LICENSE
# hqx filter (ISC)
notice_block libavfilter/vf_hqx.c 2 16 6 'Permission to use, copy, modify, and/or distribute this software for any' \
  "$isc_end" > _lic/hqx-LICENSE
# SoX-derived chorus and earwax filters (SoX's permissive notice, no SPDX id)
{
  notice_block libavfilter/af_chorus.c 2 6 2 'Copyright (c) 1998 Juergen Mueller And Sundry Contributors' \
    'the consequences of using this software.'
  notice_block libavfilter/af_earwax.c 3 7 3 'Copyright (c) 2000 Edward Beingessner And Sundry Contributors.' 'software.'
} > _lic/sox-NOTICE
for n in x86inc-LICENSE fdctdsp_neon-LICENSE ijg-LICENSE adler32-LICENSE avsscanf-LICENSE \
  mips-LICENSE uuid-LICENSE boost-LICENSE j2kenc-LICENSE jpeg2000htdec-LICENSE \
  aom_film_grain-LICENSE vvc-itx_1d-LICENSE ilbc-LICENSE speex-LICENSE cinepakenc-LICENSE \
  faandct-LICENSE interplayacm-LICENSE zerocodec-LICENSE nellymoser-LICENSE texturedsp-LICENSE \
  vc1dsp_x86-LICENSE oggdec-LICENSE aadec-LICENSE arnndn-LICENSE deesser-LICENSE hdcd-LICENSE \
  ebur128-LICENSE gblur-LICENSE avgblur-LICENSE bilateral-LICENSE bm3d-LICENSE deband-LICENSE \
  morpho-LICENSE hqx-LICENSE sox-NOTICE; do
  install -Dm644 "_lic/$n" "$lic/$n"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
