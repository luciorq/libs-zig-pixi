#!/usr/bin/env bash
# FFTW's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104): three
# precisions as Rtools45's MXE build (fftw.mk) has them, one configure and
# build tree each: double (libfftw3.a, fftw3.pc), float (libfftw3f.a,
# fftw3f.pc), long double (libfftw3l.a, fftw3l.pc). Not FFTW's CMake build:
# 3.3.10's CMakeLists.txt has no NEON option and builds threads only
# with pthreads (ENABLE_THREADS "Use pthread"), and Rtools45 builds with
# autotools.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-fftw: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-fftw: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# Threads as Rtools45 (--enable-threads --with-combined-threads): the
# threads API (fftw_init_threads, fftw_plan_with_nthreads) is in the main
# archive, no libfftw3_threads.a. configure's Win32 threads probe calls
# _beginthreadex with only <windows.h> included (it is declared in
# <process.h>), an implicit declaration that clang rejects, so configure
# takes POSIX threads, which "work without any flags": zig's MinGW libc
# links winpthreads itself. That is Rtools45's choice too (its threads.o
# calls pthread_create); THREADLIBS stays empty, so no -lpthread in the
# .pc files (checked below and by the recipe test). On linux and macOS
# the same options (one build path): POSIX threads, glibc's libpthread
# (zig links it into every glibc program) or libSystem, again with no
# flags, so THREADLIBS stays empty there too.
# SIMD (Rtools45 has none): FFTW picks the codelets at run time
# (cpuid on x86_64), so enabling them keeps -mcpu=baseline machines working.
#   x86_64: SSE2, AVX, AVX2 for double and float (conda-forge's set);
#   aarch64: NEON for double and float (Advanced SIMD is part of ARMv8;
#     simd-support/neon.c assumes it present off unix).
#   long double has no SIMD in FFTW.
# --with-our-malloc: SIMD needs aligned memory (kernel/kalloc.c), and
# configure finds no posix_memalign, memalign or _mm_malloc for MinGW
# (_aligned_malloc is taken for _MSC_VER only), so kalloc.c stops with
# "Don't know how to malloc() aligned memory ... try configuring
# --with-our-malloc". FFTW's own aligned malloc (over plain malloc) is
# its documented choice for Windows; without SIMD (long double) it is
# not compiled in, so the option is passed for all three. linux and macOS
# would have posix_memalign; the option stays on every OS (one set of
# options, the same allocator as Windows; fftw_malloc'd memory goes to
# fftw_free either way).
case "${ZIG_TOOLCHAIN_TARGET:-}" in
  x86_64-*)  simd="--enable-sse2 --enable-avx --enable-avx2" ;;
  aarch64-*) simd="--enable-neon" ;;
  *) echo "zig-fftw: unknown ZIG_TOOLCHAIN_TARGET '${ZIG_TOOLCHAIN_TARGET:-}'" >&2; exit 1 ;;
esac
# no programs (fftw-wisdom, fftw-wisdom-to-conf), as MXE
noprog="bin_PROGRAMS= bin_SCRIPTS= sbin_PROGRAMS= noinst_PROGRAMS="
for prec in double float long-double; do
  case "$prec" in
    double)      opts="$simd" ;;
    float)       opts="--enable-float $simd" ;;
    long-double) opts="--enable-long-double" ;;
  esac
  mkdir -p "_build_${prec}"
  (
    cd "_build_${prec}"
    # $opts unquoted: several words
    # shellcheck disable=SC2086
    # ac_cv_f77_dummy_main=unknown: no Fortran compiler. zig-toolchain
    # configure sets F77=no, which FFTW's AC_PROG_F77 keeps as a compiler
    # name, so AC_F77_WRAPPERS then fails ("cannot compile a simple Fortran
    # program"). With the cache answer FFTW's own fallback runs
    # (enable_fortran=no: "using default Fortran wrappers"), and the
    # archives get the Fortran-callable wrappers in the g77 and gfortran
    # manglings (dfftw_plan_dft_1d_ and dfftw_plan_dft_1d__), as Rtools45's.
    CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
      --enable-threads --with-combined-threads --with-our-malloc --disable-doc ${opts} \
      ac_cv_f77_dummy_main=unknown
    # threads without a library (no -lpthread anywhere)
    grep -E '^THREADLIBS = *$' Makefile >/dev/null \
      || { echo "zig-fftw: ${prec}: THREADLIBS not empty:" >&2; grep -E '^THREADLIBS' Makefile >&2; exit 1; }
    # FFTW_CC (api/version.c: the public string fftw_cc) is configure's
    # "$CC $CFLAGS", and the activation's CFLAGS has
    # -ffile-prefix-map=<build dir>=. : without the edit every archive
    # holds the build path (pkgtest check 3, D22).
    sed -i -E '/^#define FFTW_CC /s/ -ffile-prefix-map=[^ "]*//' config.h
    ! grep -E '^#define FFTW_CC .*/' config.h >/dev/null \
      || { echo "zig-fftw: ${prec}: a path in FFTW_CC:" >&2; grep -E '^#define FFTW_CC ' config.h >&2; exit 1; }
    # shellcheck disable=SC2086
    make -j"${CPU_COUNT:-2}" $noprog
    # shellcheck disable=SC2086
    make install $noprog DESTDIR="${ZIG_LIBS_DESTDIR}"
  )
done

# lib<n>.a only: no libtool archives (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out). lib/cmake/fftw3: autotools writes
# FFTW3*Config.cmake with the configure prefix and an include of
# FFTW3LibraryDepends.cmake that only the CMake build installs, so the
# files are broken as installed; consumers use the .pc files. share/ holds
# the info and man pages; bin/ is empty with the programs left out.
rm -f "$z"/lib/*.la "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/lib/cmake/fftw3" "$z/share"
rmdir "$z/lib/cmake" "$z/bin" 2>/dev/null || true
[ ! -e "$z/bin" ] || { echo "zig-fftw: unexpected files in bin/:" >&2; ls -R "$z/bin" >&2; exit 1; }

# fftw3{,f,l}.pc: Libs.private is -lm (close-pc folds it into Libs);
# LIBQUADMATH is empty (no quad precision).
for s in "" f l; do
  pcf="$z/lib/pkgconfig/fftw3${s}.pc"
  grep -E "^Libs: -L\\\$\\{libdir\\} -lfftw3${s} *\$" "$pcf" >/dev/null \
    && grep -E '^Libs\.private: -lm *$' "$pcf" >/dev/null \
    || { echo "zig-fftw: unexpected Libs in fftw3${s}.pc:" >&2; cat "$pcf" >&2; exit 1; }
  zig-toolchain close-pc "$pcf"
done
for f in COPYING COPYRIGHT; do
  install -Dm644 "$f" "$z/licenses/fftw/$f"
done
# kernel/cycle.h (the cycle counter kernel/timer.c includes, in timer.o
# of every libfftw3*.a) carries its own MIT notice (Matteo Frigo and MIT),
# which asks to be kept with copies (slice13 D437): lines 2-22 of its header
# comment, after checking lines 2 and 22 (a moved header stops the build)
c=kernel/cycle.h
[ "$(sed -n 2p "$c")" = ' * Copyright (c) 2003, 2007-14 Matteo Frigo' ] \
  && [ "$(sed -n 22p "$c")" = ' * WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.' ] \
  || { echo "zig-fftw: $c lines 2-22 are not its MIT notice" >&2; exit 1; }
mkdir -p _lic
{ printf '%s, lines 2-22:\n' "$c"; sed -n '2,22p' "$c"; } > _lic/cycle.h-LICENSE
install -Dm644 _lic/cycle.h-LICENSE "$z/licenses/fftw/cycle.h-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
