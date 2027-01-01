#!/usr/bin/env bash
# HDF5's own CMake build (D1), static only (D3), into the sub-prefix (D2):
# the C library and the high-level library (hdf5_hl), on zig-zlib (the
# deflate filter) and zig-libaec (the szip filter, encoder included; slice2
# D127 C) from the host env. No
# tools, utils, examples, tests, C++, Fortran or Java; thread-safety off,
# as in Rtools45's build (its H5lib_settings.c: "Threadsafety: OFF").
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_TARGET:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-hdf5: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-hdf5: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
zt="${ZIG_TOOLCHAIN_TARGET}"

# H5Tinit.c: HDF5 1.12 builds H5detect and runs it at build time to write
# the native type layout (sizes, float formats, alignments) as C. A cross
# build cannot run a target program, and an H5detect of the build machine
# describes its own types (Windows: 4-byte long; macOS arm64: long double
# is double), so the build uses H5detect's output for the target itself
# (HDF5_USE_PREGEN), pregen/<dir>/H5Tinit.c. H5detect.c of 1.12.3 writes
# the same file as 1.12.1's: the two differ in comments, in two copyright
# lines of the generated file's header comment, and in an `#elif
# H5_SIZEOF_LONG_DOUBLE != 0` that is `#else` now (the same branch on
# every target here), so the files below, made with 1.12.1, stand for
# 1.12.3 (slice12; gen-unix.sh run with 1.12.3 reproduces the unix ones
# but for that header comment):
# - Windows: byte for byte the H5Tinit.c.mingw64 and H5Tinit.c.aarch64 of
#   Rtools45's MXE hdf5-2-platform-detection.patch (R-dev-web trunk
#   WindowsBuilds/winutf8/ucrt3/toolchain_libs/mxe/src, r6263, Tomas
#   Kalibera), H5detect of HDF5 1.12.1 run natively on Windows (x86_64:
#   gcc 13.2.0, 2024-08-07; aarch64: LLVM 17.0.6, 2024-08-08, per the
#   patch's H5lib_settings.c.*). The x86_64 file's data equals MXE's
#   H5Tinit.c.mingw64 for 1.12.0 (mxe-octave, 2020); the two differ only
#   in long double (x86_64: 80-bit x87 in 16 bytes; aarch64: IEEE double).
# - linux and macOS: H5detect of HDF5 1.12.1 built with zig 0.17.1 and
#   run on 2026-12-06 by pregen/gen-unix.sh (its header says how): for
#   linux built for the target and run (x86_64 natively, aarch64 under
#   qemu-user 11.0.3), for macOS run on linux of the same arch with the
#   types whose size differs on macOS (int_fast16/32_t; arm64: long
#   double is double) mapped to the macOS ones. Against the native
#   Windows files the data differs only where the C types do: long (4 on
#   Windows, 8 elsewhere), int_fast16/32_t (8 on glibc), long double
#   (aarch64 linux: IEEE binary128); aarch64-macos's long double block
#   equals the one H5detect wrote natively on Windows arm64.
# The check after configure below holds every value of the file against
# zig's own target layout.
pregen="${RECIPE_DIR}/pregen/${zt}/H5Tinit.c"
[ -f "${pregen}" ] \
  || { echo "zig-hdf5: no ${pregen} (pregen/gen-unix.sh makes one)" >&2; exit 1; }
mkdir -p _pregen
cp "${pregen}" _pregen/H5Tinit.c

# The other build-time programs: H5make_libsettings is replaced for a cross
# build by a CMake script (the recipe's patch). HDF5_ENABLE_EMBEDDED_LIBINFO
# off: libhdf5.settings names the compiler wrapper and the CFLAGS with
# their build paths, which would end up in libhdf5.a (pkgtest, D22).
#
# TRY_RUN checks: in a cross build CMake cannot run them and needs each
# result as a cache value (<VAR>, and <VAR>__TRYRUN_OUTPUT where the
# output is read). The values are what each test program returns on the
# target, from its source (config/cmake/ConversionTests.c,
# config/cmake/HDFTests.c), the same on all six; MXE's and
# Rtools45's hdf5.mk set the same ConversionTests, LFS and IOEO values
# (for the last two items they differ, below):
#   *_LDOUBLE_TO_LONG_SPECIAL, *_LONG_TO_LDOUBLE_SPECIAL: 1 (no): IBM
#     Power6 only; both tests return 0 only for a 16-byte long double
#     whose bytes are a big-endian double-double (1.0L stored as 3f f0
#     ...), which no target here has (x87 80-bit, IEEE binary128, IEEE
#     double).
#   *_LDOUBLE_TO_LLONG_ACCURATE, *_LLONG_TO_LDOUBLE_CORRECT: 0 (yes): the
#     tests fail only for that same double-double long double.
#   *_DISABLE_SOME_LDOUBLE_CONV: 1 (no): ppc64le only (`uname -m`).
#   *_NO_ALIGNMENT_RESTRICTIONS: none: 1.12.3's ConversionTests.c has no
#     H5_NO_ALIGNMENT_RESTRICTIONS_TEST program any more (CMake still
#     calls the check), so the test never compiles, cross or native, and
#     H5_NO_ALIGNMENT_RESTRICTIONS stays undefined: H5Tvlen.c, its only
#     reader, copies the user's hvl_t with memcpy instead of reading it
#     in place (1.12.1 had it defined; x86_64 and arm64 load and store
#     unaligned, H5detect finds every ALIGN_g 1).
#   TEST_LFS_WORKS_RUN: set, as MXE does, only so that CMake skips the
#     Linux large-file block, which cannot run its test (defined, the
#     block adds no -D_FILE_OFFSET_BITS=64). HDF5's Windows I/O is 64-bit
#     without it (H5win32defs.h: HDoff_t __int64, _lseeki64, _fstati64);
#     on 64-bit linux off_t is 64-bit without the defines, and HDF5 1.12.3
#     calls no *64 function (H5_HAVE_LSEEK64/STAT64 are read nowhere in
#     src/). macOS never enters the block.
#   HAVE_IOEO: 0: InitOnceExecuteOnce (Vista and later); the check runs
#     on Windows only.
#   H5_PRINTF_LL_WIDTH: the first width the HDFTests.c program tries
#     ("I64", "l64", "ll", "l", ...) that prints a 64-bit integer right
#     (it fills PRIdHSIZE etc. in H5public.h). Windows: "I64", which UCRT
#     and MinGW-w64's own printf both take. Rtools45 passes the test's
#     run with no output, which leaves the width empty ("%d" for 64-bit
#     values); MXE fails it ("unknown"). linux and macOS: "ll" (glibc
#     reads "%I64d" as the I flag and width 64, "%l64d" is no
#     conversion; hsize_t is unsigned long long).
# The __float128 and _Quad sizes and the "maximum decimal precision for
# C" C_RUN are Fortran-only checks since 1.12.3 (ConfigureChecks.cmake,
# under HDF5_BUILD_FORTRAN): H5pubconf.h leaves H5_HAVE_FLOAT128 undefined
# and H5_SIZEOF___FLOAT128, H5_SIZEOF__QUAD, H5_PAC_C_MAX_REAL_PRECISION
# empty; no C or high-level source reads them.
# H5_DEFAULT_PLUGINDIR, the filter plugin directory compiled into
# libhdf5.a when HDF5_PLUGIN_PATH is unset: on Windows upstream's
# "%ALLUSERSPROFILE%\hdf5\lib\plugin" (unchanged); on linux and macOS the
# neutral, never existing /zig-libs/<dir>/lib/hdf5/plugin instead of
# upstream's /usr/local/hdf5/lib/plugin, so nothing is loaded from the
# system unless HDF5_PLUGIN_PATH says so (as zig-openssl's OPENSSLDIR,
# slice7 D186).
# H5_HAVE_VASPRINTF (Windows): the link check finds MinGW-w64's vasprintf,
# whose declaration stdio.h gives only under _GNU_SOURCE; 1.12.1's CMake
# defined that for MinGW, 1.12.3's only for linux, and zig cc refuses the
# undeclared call (H5E.c, H5Eint.c). Off: HDF5's own HDvasprintf
# (H5system.c, on vsnprintf).
case "${target_platform}" in
  win-*)
    llwidth='"I64"'
    tcache=(-DH5_HAVE_VASPRINTF=0) ;;
  *)
    llwidth='"ll"'
    tcache=(-DH5_DEFAULT_PLUGINDIR="/zig-libs/${zt}/lib/hdf5/plugin") ;;
esac
cmake -S . -B _build ${CMAKE_ARGS} \
  -DONLY_SHARED_LIBS=OFF \
  -DBUILD_TESTING=OFF \
  -DHDF5_BUILD_TOOLS=OFF \
  -DHDF5_BUILD_UTILS=OFF \
  -DHDF5_BUILD_EXAMPLES=OFF \
  -DHDF5_BUILD_HL_LIB=ON \
  -DHDF5_BUILD_CPP_LIB=OFF \
  -DHDF5_BUILD_FORTRAN=OFF \
  -DHDF5_BUILD_JAVA=OFF \
  -DHDF5_BUILD_DOC=OFF \
  -DHDF5_ENABLE_THREADSAFE=OFF \
  -DHDF5_ENABLE_PARALLEL=OFF \
  -DHDF5_ENABLE_Z_LIB_SUPPORT=ON \
  -DHDF5_ENABLE_SZIP_SUPPORT=ON \
  -DHDF5_ENABLE_SZIP_ENCODING=ON \
  -DSZIP_LIBRARY="${ZIG_LIBS_PREFIX}/lib/libsz.a" \
  -DSZIP_INCLUDE_DIR="${ZIG_LIBS_PREFIX}/include" \
  -DHDF5_ALLOW_EXTERNAL_SUPPORT=NO \
  -DHDF5_ENABLE_EMBEDDED_LIBINFO=OFF \
  -DHDF5_USE_PREGEN=ON \
  -DHDF5_USE_PREGEN_DIR="${SRC_DIR}/_pregen" \
  -DH5_LDOUBLE_TO_LONG_SPECIAL_RUN=1 \
  -DH5_LDOUBLE_TO_LONG_SPECIAL_RUN__TRYRUN_OUTPUT= \
  -DH5_LONG_TO_LDOUBLE_SPECIAL_RUN=1 \
  -DH5_LONG_TO_LDOUBLE_SPECIAL_RUN__TRYRUN_OUTPUT= \
  -DH5_LDOUBLE_TO_LLONG_ACCURATE_RUN=0 \
  -DH5_LDOUBLE_TO_LLONG_ACCURATE_RUN__TRYRUN_OUTPUT= \
  -DH5_LLONG_TO_LDOUBLE_CORRECT_RUN=0 \
  -DH5_LLONG_TO_LDOUBLE_CORRECT_RUN__TRYRUN_OUTPUT= \
  -DH5_DISABLE_SOME_LDOUBLE_CONV_RUN=1 \
  -DH5_DISABLE_SOME_LDOUBLE_CONV_RUN__TRYRUN_OUTPUT= \
  -DTEST_LFS_WORKS_RUN=0 \
  -DHAVE_IOEO_EXITCODE=0 \
  -DH5_PRINTF_LL_WIDTH="${llwidth}" \
  "${tcache[@]}" | tee _configure.log
grep -E '^#define H5_HAVE_FILTER_DEFLATE 1$' _build/src/H5pubconf.h >/dev/null \
  || { echo "zig-hdf5: deflate filter (zlib) not enabled (see _build/src/H5pubconf.h)" >&2; exit 1; }

# H5Tinit.c against zig's layout for the target: every size, precision,
# sign, float field, byte order and struct alignment (offsetof after a
# char, H5detect's COMP_ALIGNMENT) the file sets becomes a _Static_assert,
# compiled with the build's compiler and H5pubconf.h. ALIGN_g (unaligned
# access works) is a run-time fact.
awk -f "${RECIPE_DIR}/h5tinit-asserts.awk" _pregen/H5Tinit.c > _build/h5tinit_check.c
grep -c _Static_assert _build/h5tinit_check.c
"${CC}" ${CFLAGS} -std=c11 -Isrc -I_build/src -c _build/h5tinit_check.c -o _build/h5tinit_check.o

cmake --build _build
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# bin/: upstream's tools and h5cc (the build machine's compiler and
# absolute paths); the recipe writes its own h5cc on linux and macOS, below
rm -rf "$z/bin" "$z/share"
# lib/cmake goes: hdf5-targets.cmake gives hdf5-static the zlib archive's
# absolute build-env path (MXE seds it out); the .pc files below remain.
rm -rf "$z/cmake" "$z/lib/cmake"
# a missing szip turns the filter off quietly: fail instead (libsz.a is
# libaec's szip interface, zig-libaec's szip.pc)
grep -E '^#define H5_HAVE_FILTER_SZIP 1' "$z/include/H5pubconf.h" >/dev/null \
  || { echo "zig-hdf5: the szip filter is not enabled (H5pubconf.h)" >&2; exit 1; }
# libhdf5.settings is the configure summary with the build paths, not
# library data (the archive gets an empty one, above)
rm -f "$z/lib/libhdf5.settings"
# Upstream installs hdf5.pc and hdf5_hl.pc (MXE: hdf5-1.12.1.pc and
# hdf5_hl-1.12.1.pc) with -l<absolute path of libz.a> in Libs.private
# (MXE seds both); Rtools45 renames them hdf5.pc and hdf5_hl.pc. Written
# here instead, then closed: zlib and szip through Requires (zig-zlib's
# zlib.pc, zig-libaec's szip.pc: -lsz, as Rtools45's hdf5.pc). Windows
# libraries: libhdf5.a imports
# from kernel32 and, for GetUserNameA (H5system.c), advapi32; zig and
# MinGW gcc link both by default, -ladvapi32 says it anyway. Nothing from
# ws2_32/wsock32 (CMake's list in libhdf5.settings is for H5detect and
# the tests) nor shlwapi. linux and macOS: the system libraries of
# upstream's own hdf5.pc (Libs.private, CMake's LINK_LIBS), kept
# as upstream writes them. No define in Cflags: H5api_adpt.h dllimports
# only under H5_BUILT_AS_DYNAMIC_LIB, which a static build never defines.
case "${target_platform}" in
  win-*) syslibs=" -ladvapi32" ;;
  *)
    up="$z/lib/pkgconfig/hdf5.pc"
    echo "zig-hdf5: upstream's ${up##*/}:"; cat "$up"
    syslibs=$(sed -n 's/^Libs.private: *//p' "$up" | tr ' ' '\n' | { grep -E '^-(l[a-z]+|pthread)$' || true; } | { grep -vxE -- '-l(z|sz|aec)' || true; } | tr '\n' ' ' | sed 's/ $//')
    [ -z "$syslibs" ] || syslibs=" $syslibs" ;;
esac
echo "zig-hdf5: system libraries in hdf5.pc:${syslibs}"
rm -f "$z"/lib/pkgconfig/hdf5*.pc
pc="$z/lib/pkgconfig"
cat > "${pc}/hdf5.pc" <<PC
prefix=/zig-libs/${zt}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: hdf5
Description: HDF5 (Hierarchical Data Format 5) Software Library
URL: https://www.hdfgroup.org/
Version: ${PKG_VERSION}
Requires: zlib szip
Libs: -L\${libdir} -lhdf5${syslibs}
Cflags: -I\${includedir}
PC
cat > "${pc}/hdf5_hl.pc" <<PC
prefix=/zig-libs/${zt}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: hdf5_hl
Description: HDF5 (Hierarchical Data Format 5) Software Library, high-level APIs
URL: https://www.hdfgroup.org/
Version: ${PKG_VERSION}
Requires: hdf5
Libs: -L\${libdir} -lhdf5_hl
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "${pc}/hdf5.pc" "${pc}/hdf5_hl.pc"
install -Dm644 COPYING "$z/licenses/hdf5/COPYING"
# the LBNL portions of HDF5 (slice13 D437): COPYING names them and points to
# COPYING_LBNL_HDF5 (BSD-3-Clause-LBNL, HDF Group and The Regents of the
# University of California through LBNL), whose terms ask for the notice in
# binary distributions (libhdf5.a marks no file as LBNL's: always installed)
install -Dm644 COPYING_LBNL_HDF5 "$z/licenses/hdf5/COPYING_LBNL_HDF5"

# bin/h5cc on linux and macOS (slice10 D285): CRAN's hdf5r configures
# only through it (`-showconfig` for the version and installation point,
# `-show -shlib` for the link flags, `-show -c` for -I). Not upstream's
# (the build machine's compiler and absolute paths): the recipe's, a
# compiler wrapper around $CC (cc when unset) with the flags of the
# closed hdf5_hl.pc and hdf5.pc relative to the script's own directory
# (zig-libs/<dir>/bin). Static only: -shlib and -noshlib are accepted and
# change nothing. Windows packages configure through Makevars and get
# none.
case "${target_platform}" in
  win-*) ;;
  *)
    # pkgconf spells out the relocated .pc's ${pcfiledir}/../..; both
    # spellings of the sub-prefix become ${prefix}
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cppflags=$(pkg-config --cflags hdf5_hl hdf5 | rel)
    ldflags=$(pkg-config --libs-only-L hdf5_hl hdf5 | rel)
    libs=$(pkg-config --libs-only-l --libs-only-other hdf5_hl hdf5 | rel)
    case "$cppflags $ldflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-hdf5: a build path in h5cc's flags: $cppflags $ldflags $libs" >&2; exit 1 ;;
    esac
    grep -q '^#define H5_HAVE_THREADSAFE 1' "$z/include/H5pubconf.h" && ts=yes || ts=no
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# h5cc for zig-hdf5 (slice10 D285): $CC (cc when unset) with the flags of'
      echo '# the static libhdf5_hl.a, libhdf5.a and their zig-* dependencies,'
      echo '# relative to this script (zig-libs/<dir>/bin).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "${PKG_VERSION}"
      printf 'cppflags="%s"\n' "$cppflags"
      printf 'ldflags="%s"\n' "$ldflags"
      printf 'libs="%s"\n' "$libs"
      printf 'threadsafe="%s"\n' "$ts"
      cat <<'SCRIPT'
cc=${CC:-cc}
showconfig() {
  cat <<CONFIG
	    SUMMARY OF THE HDF5 CONFIGURATION
	    =================================

General Information:
-------------------
                   HDF5 Version: $version
                  Configured on: zig-hdf5 (conda package)
             Installation point: $prefix

Compiling Options:
------------------
                     Build Mode: production
                     C Compiler: $cc
                         CFLAGS:
                       CPPFLAGS: $cppflags
                        LDFLAGS: $ldflags
                Extra libraries: $libs
               Shared C Library: no
               Static C Library: yes

Languages:
----------
                              C: yes
                        Fortran: no
                            C++: no
                           Java: no

Features:
---------
                  Parallel HDF5: no
             High-level library: yes
                   Threadsafety: $threadsafe
CONFIG
}
show=no compile=no
# the compile line's own arguments, in order and intact; h5cc's options out
for a do
  shift
  case "$a" in
    -showconfig) showconfig; exit 0 ;;
    -show) show=yes; continue ;;
    -shlib|-noshlib|-echo|-prefix=*) continue ;;
    -help) echo "Usage: h5cc [-help] [-echo] [-prefix=DIR] [-show] [-showconfig] [-shlib] [-noshlib] <compile line>"; exit 0 ;;
    -c|-E|-S|-M|-MM) compile=yes ;;
  esac
  set -- "$@" "$a"
done
# $cc and the flags split into words on purpose (no spaces in their paths)
if [ "$compile" = yes ]; then set -- $cc $cppflags "$@"
else set -- $cc $cppflags "$@" $ldflags $libs; fi
if [ "$show" = yes ]; then echo "$*"; exit 0; fi
exec "$@"
SCRIPT
    } > "$z/bin/h5cc"
    chmod 755 "$z/bin/h5cc"
    echo "zig-hdf5: bin/h5cc:"; cat "$z/bin/h5cc"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
