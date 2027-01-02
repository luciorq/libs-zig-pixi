#!/usr/bin/env bash
# FLINT's own autotools configure + make (D1; FLINT-D2), static only (D3),
# into the sub-prefix (D2), through `zig-toolchain configure` (slice2
# D104), on zig-gmp and zig-mpfr from the host env.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-flint: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-flint: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# --with-gmp, --with-mpfr: zig-gmp's and zig-mpfr's headers and archives
# (-I/-L only; flint.pc names them through Requires).
# CFLAGS set: configure then adds no -march/-mtune of its own and assumes
#   no AVX2 or AVX-512 (configure.ac: "We cannot be sure that AVX2 and
#   AVX512 are enabled"), so the objects stay -mcpu=baseline (CONTRACT.md
#   4). -O3 is the level configure picks when CFLAGS is unset (FLINT-D4).
# --disable-debug: configure's default adds -g in front of CFLAGS.
# Threads (FLINT-D5): configure's defaults, --enable-pthread (the thread
#   pool, flint_set_num_threads) and --enable-thread-safe (TLS), on every
#   OS; on Windows zig's MinGW libc links winpthreads itself (as for
#   zig-fftw), so no -lpthread is needed anywhere.
# Assembly (FLINT-D3): configure's default --enable-assembly. It means
#   GCC-style inline assembly in longlong.h (clang's builtins first) on
#   every target, and on aarch64 (linux, macOS, Windows) the m4-processed
#   arm64 .asm files (src/mpn_extras/arm64, m4 from the build env),
#   assembled by zig cc. On x86_64 the .asm files are only for the ADX CPU
#   names (broadwell, zen, ...); the generic x86_64-* host triple takes
#   none. fft_small (FLINT's small-prime FFT) needs NEON (aarch64: yes)
#   or AVX2 (x86_64: no at -mcpu=baseline).
mkdir -p _build && cd _build
CFLAGS="-O3 ${CFLAGS}" zig-toolchain configure ../configure \
  --with-gmp="${z}" --with-mpfr="${z}" --disable-debug
grep -E '^#define FLINT_USES_PTHREAD 1' src/flint-config.h >/dev/null \
  && grep -E '^#define FLINT_USES_TLS 1' src/flint-config.h >/dev/null \
  || { echo "zig-flint: pthread or TLS off in flint-config.h:" >&2; cat src/flint-config.h >&2; exit 1; }
grep -E '^#define FLINT_(HAVE|USES|LONG|BITS|KNOW|WANT)' src/flint-config.h
# The static library's rule merged each module's objects with `$(LD) -r`
# first (to keep the ar command line short on MinGW hosts); zig has no
# relocatable link for COFF or Mach-O, and zig-toolchain configure's LD is
# a stub that fails (FLINT-D6). patches/0001 makes the rule archive the
# objects directly (one member per source file, so a consumer links only
# the members it needs). Not a make command-line override such as
# MERGED_OBJS='$(OBJS)': make exports it to every command with its
# value, a single environment string over linux's 128 KiB limit
# ("Argument list too long", FLINT-F2). The build host is linux, whose ar
# command line holds the whole list.
make -j"${CPU_COUNT:-2}"
# 730 of FLINT's 5200 source files share a base name with another one
# (fmpz/add.c, fmpq/add.c, ...): every object must be a member, not
# replaced by a namesake
nobj=$(find build -name '*.o' | wc -l)
nmem=$(llvm-ar t libflint.a | wc -l)
echo "zig-flint: ${nobj} objects, ${nmem} archive members"
[ "${nobj}" -gt 4000 ] && [ "${nobj}" = "${nmem}" ] \
  || { echo "zig-flint: libflint.a has ${nmem} members for ${nobj} objects" >&2; exit 1; }
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no shared library (--disable-shared builds none; removed
# in case); install makes an empty bin/ for a MinGW host (FLINT's DLL goes
# there in a shared build)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib "$z"/lib/*.dll.a
rmdir "$z/bin" 2>/dev/null || true
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-flint: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }
# the headers (include/flint/, with the configured config.h,
# flint-config.h, flint-mparam.h and gmpcompat.h) name no build path
if grep -rnE 'rattler-build_|/bld/|zig-[a-z-]*cache|file-prefix-map' "$z/include/flint"; then
  echo "zig-flint: build path left in a header" >&2; exit 1
fi

# flint.pc: Requires: gmp >= 6.2.1 mpfr >= 4.1.0 (zig-gmp's and zig-mpfr's
# modules), Libs -lflint, no Libs.private: configure's -lm and -pthread
# stay out, as upstream leaves them (slice7 D199). Closed and relocatable
# (DESIGN 5.5).
pc="$z/lib/pkgconfig/flint.pc"
grep -E '^Requires: gmp >= [0-9.]+ mpfr >= [0-9.]+ *$' "$pc" >/dev/null \
  && grep -E '^Libs: -L\$\{libdir\} -lflint *$' "$pc" >/dev/null \
  || { echo "zig-flint: unexpected flint.pc:" >&2; cat "$pc" >&2; exit 1; }
zig-toolchain close-pc "$pc"
# COPYING.LESSER (LGPL-3.0-or-later) and COPYING (the GPL-3.0 it builds
# on). bernmm-LICENSE (FLINT-D9): src/bernoulli/mod_p_harvey.c is adapted
# from David Harvey's BSD-2-Clause bernmm, whose clause 2 asks binary
# copies to reproduce the notice; its block from that file's header,
# checked, so a changed text stops the build. It is the only source file
# with a binary-redistribution clause (the public-domain US Government
# notices ask for nothing; src/fft/README says its BSD note no longer
# applies), which the grep also checks.
[ "$(grep -rl 'Redistributions in binary form' src)" = src/bernoulli/mod_p_harvey.c ] \
  || { echo "zig-flint: other sources with a binary-redistribution clause:" >&2; grep -rl 'Redistributions in binary form' src >&2; exit 1; }
sed -n '/^bernmm: an implementation/,/^OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE\.$/p' \
  src/bernoulli/mod_p_harvey.c > bernmm-LICENSE
[ "$(wc -l < bernmm-LICENSE)" = 29 ] \
  && grep -qxF 'Copyright (C) 2008, 2009, David Harvey' bernmm-LICENSE \
  && grep -qF '2. Redistributions in binary form must reproduce the above copyright notice,' bernmm-LICENSE \
  || { echo "zig-flint: unexpected bernmm notice:" >&2; cat bernmm-LICENSE >&2; exit 1; }
# gettimeofday-NOTICE (slice13 D437): src/gettimeofday.h, Wu Yongwei's
# Win32 gettimeofday/timeval shim, is installed as
# include/flint/gettimeofday.h (its compiled companion
# src/generic_files/gettimeofday.c is empty under MinGW and on linux and
# macOS). The header states no licence terms and no FLINT header, only
# the attribution block of lines 1-8, which is shipped as its notice;
# the build fails if those lines are not that block.
f=src/gettimeofday.h
sed -n 1p "$f" | grep -qxF '/*' \
  && sed -n 6p "$f" | grep -qxF ' * By Wu Yongwei' \
  && sed -n 8p "$f" | grep -qxF ' */' \
  && [ "$(grep -rlF --include='*.c' --include='*.h' 'By Wu Yongwei' src)" = "$f" ] \
  || { echo "zig-flint: $f lines 1-8 are not the expected Wu Yongwei attribution block" >&2; exit 1; }
sed -n '1,8p' "$f" > gettimeofday-NOTICE
# dirichlet-GPL-NOTICE (slice13 D437): src/dirichlet/char_index.c and
# src/dirichlet/index_char.c (Pascal Molin, 2016; char_index.o and
# index_char.o in libflint.a on every target, the public
# dirichlet_char_index and dirichlet_index_char) still carry Arb's old
# GPL-2.0-or-later header, although Arb 2.9.0 moved to the LGPL
# (doc/source/history.rst, "Changed license from GPL to LGPL"). Taken
# literally, the header applies, so about.license names GPL-2.0-or-later
# and the header block (lines 1-24, identical in both files) is shipped;
# COPYING's GPL-3.0 text meets its "or (at your option) any later
# version". They must stay the only C sources with a GPL header that is
# not the Lesser GPL, or the build fails.
f=src/dirichlet/char_index.c
sed -n 1p "$f" | grep -qx '/\*=*' \
  && sed -n 7p "$f" | grep -qF 'either version 2 of the License, or' \
  && sed -n 22p "$f" | grep -qxF '    Copyright (C) 2016 Pascal Molin' \
  && sed -n 24p "$f" | grep -qx '\*\**/' \
  && cmp -s <(sed -n '1,24p' "$f") <(sed -n '1,24p' src/dirichlet/index_char.c) \
  || { echo "zig-flint: $f lines 1-24 are not the expected GPL-2.0-or-later header, or index_char.c's differ" >&2; exit 1; }
gpl=$(grep -rlF --include='*.c' --include='*.h' 'General Public License' src | xargs grep -LF 'Lesser' | LC_ALL=C sort | tr '\n' ' ')
[ "$gpl" = "src/dirichlet/char_index.c src/dirichlet/index_char.c " ] \
  || { echo "zig-flint: C sources under a GPL header: $gpl" >&2; exit 1; }
sed -n '1,24p' "$f" > dirichlet-GPL-NOTICE
for f in COPYING COPYING.LESSER bernmm-LICENSE gettimeofday-NOTICE dirichlet-GPL-NOTICE; do
  install -Dm644 "$f" "$z/licenses/flint/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
