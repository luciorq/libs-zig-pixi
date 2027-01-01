#!/usr/bin/env bash
# OpenJPEG's own CMake build (D1), static only (D3), into the sub-prefix
# (D2): libopenjp2 alone, as the library part of Rtools45's 2.5.4
# (slice5 D145, D146). zig-toolchain's activation script set CMAKE_ARGS
# (Release, BUILD_SHARED_LIBS=OFF), ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-openjpeg: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-openjpeg: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# The library only: BUILD_CODEC off (no opj_compress/opj_decompress/
# opj_dump, which are what pull libpng, libtiff and lcms2 into Rtools45's
# libopenjp2.pc), no JPIP, no viewer, no Java, no tests, no docs, no LUT
# generator. OpenJPEG looks for no pkg-config module in this
# configuration; PKG_CONFIG_EXECUTABLE=false keeps a pkg-config the host
# has on PATH out all the same (slice4 S4-F7).
# Threads: OPJ_USE_THREAD (upstream's default, on). With zig's MinGW
# headers CMake's FindThreads reports both Win32 threads and pthreads, so
# src/lib/openjp2/CMakeLists.txt adds -DMUTEX_win32 and -DMUTEX_pthread;
# thread.c tests MUTEX_win32 first, so the thread pool is Win32's
# (_beginthreadex, critical sections, events), the same set of imports
# as Rtools45's libopenjp2.a, and opj_has_thread_support() is 1. On linux
# and macOS only -DMUTEX_pthread (the pthread pool). Checked below: a
# build without the OS's define would fall to winpthreads or to the stub
# (no threads).
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DBUILD_STATIC_LIBS=ON \
  -DBUILD_CODEC=OFF \
  -DBUILD_JPIP=OFF \
  -DBUILD_JPIP_SERVER=OFF \
  -DBUILD_VIEWER=OFF \
  -DBUILD_JAVA=OFF \
  -DBUILD_TESTING=OFF \
  -DBUILD_UNIT_TESTS=OFF \
  -DBUILD_DOC=OFF \
  -DBUILD_LUTS_GENERATOR=OFF \
  -DOPJ_USE_THREAD=ON
echo "zig-openjpeg: thread defines in the build:"
grep -oE -- '-DMUTEX_[a-z0-9]+' _build/build.ninja | sort | uniq -c
case "${target_platform}" in
  win-*) mutex=win32 ;;
  *) mutex=pthread ;;
esac
grep -q -- "-DMUTEX_${mutex}" _build/build.ninja \
  || { echo "zig-openjpeg: no -DMUTEX_${mutex} in the build" >&2; exit 1; }
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# lib/cmake/openjpeg-2.5 holds the CMake config; consumers read
# libopenjp2.pc. Nothing else should be outside lib/ and include/.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake" "$z/lib/openjpeg-2.5"

# libopenjp2.pc, closed. Rtools45's says Requires: lcms2 libpng
# libtiff-4 zlib, for its codec tools; libopenjp2.a itself needs only
# kernel32 and the C runtime (llvm-nm), which every link has, so no
# Requires and no extra Libs. Upstream's Libs.private is empty here on
# Windows and -lm on linux and macOS (kept: upstream's; no thread
# library either way: CMAKE_THREAD_LIBS_INIT is empty, zig links
# pthreads with the C library), and Cflags.private has -DOPJ_STATIC:
# without it openjpeg.h declares every function __declspec(dllimport) on
# _WIN32 (a no-op elsewhere). close-pc moves both into the public fields.
case "${target_platform}" in
  win-*) libs_private='' ;;
  *) libs_private='-lm' ;;
esac
pcf="$z/lib/pkgconfig/libopenjp2.pc"
grep -E '^Libs: -L\$\{libdir\} -lopenjp2 *$' "$pcf" >/dev/null \
  && grep -E "^Libs\\.private: *${libs_private} *\$" "$pcf" >/dev/null \
  && grep -E '^Cflags: -I\$\{includedir\} *$' "$pcf" >/dev/null \
  && grep -E '^Cflags\.private: -DOPJ_STATIC *$' "$pcf" >/dev/null \
  && grep -E '^includedir=\$\{prefix\}/include/openjpeg-2\.5$' "$pcf" >/dev/null \
  && ! grep -E '^Requires' "$pcf" >/dev/null \
  || { echo "zig-openjpeg: unexpected libopenjp2.pc:" >&2; cat "$pcf" >&2; exit 1; }
zig-toolchain close-pc "$pcf"
echo "zig-openjpeg: libopenjp2.pc closed:"; cat "$pcf"
install -Dm644 LICENSE "$z/licenses/openjpeg/LICENSE"
# the copyright notices LICENSE's holder list lacks (slice13 D437), which
# BSD-2-Clause's clause 2 asks binary distributions to reproduce: the
# HTJ2K decoder's own notice (ht_dec.c: Aous Naman, Kakadu Software, The
# University of New South Wales; lines 1-31), and the copyright lines of
# every other libopenjp2 source (OPENJPEG_SRCS without the JPIP files,
# plus the headers they include) and of the installed openjpeg.h: Even
# Rouault, Callum Lerwick, Jonathan Ballard, Carl Hetherington, IntoPix,
# Jerome Fimes/C-S, Kaori Hagihara, Parvatha Elangovan, Mathieu Malaterre,
# Matthieu Darbois, ..., all under LICENSE's text. The build fails when
# ht_dec.c's range is not the expected notice or a holder is missing.
o=src/lib/openjp2
ht_rule='//***************************************************************************/'
[ "$(sed -n '1p' "$o/ht_dec.c")" = "$ht_rule" ] && [ "$(sed -n '31p' "$o/ht_dec.c")" = "$ht_rule" ] \
  && sed -n '1,31p' "$o/ht_dec.c" | grep -F 'Copyright (c) 2021, Aous Naman' >/dev/null \
  || { echo "zig-openjpeg: $o/ht_dec.c lines 1-31 are not the expected notice" >&2; exit 1; }
mkdir -p _lic
sed -n '1,31p' "$o/ht_dec.c" > _lic/ht_dec.c-NOTICE
srcs=(thread.c thread.h bio.c bio.h cio.c cio.h dwt.c dwt.h event.c event.h
  image.c image.h invert.c invert.h j2k.c j2k.h jp2.c jp2.h mct.c mct.h
  mqc.c mqc.h mqc_inl.h openjpeg.c openjpeg.h opj_clock.c opj_clock.h pi.c
  pi.h t1.c t1.h t2.c t2.h tcd.c tcd.h tgt.c tgt.h function_list.c
  function_list.h opj_codec.h opj_includes.h opj_intmath.h opj_malloc.c
  opj_malloc.h sparse_array.c sparse_array.h opj_common.h t1_luts.h
  t1_ht_luts.h tls_keys.h)
{
  echo "Copyright lines of the libopenjp2 sources and of the installed"
  echo "openjpeg.h (src/lib/openjp2), all under the BSD-2-Clause text in"
  echo "LICENSE. ht_dec.c's own notice is in ht_dec.c-NOTICE."
  echo
  (cd "$o" && grep -h -E '^ ?\* Copyright \(c\)' "${srcs[@]}") \
    | sed -E 's/^ ?\* //; s/[[:space:]]+$//' | LC_ALL=C sort -u
} > _lic/CONTRIBUTORS-NOTICE
for h in 'Even Rouault' 'Callum Lerwick' 'Jonathan Ballard' 'Carl Hetherington' 'IntoPix SA' \
    'Jerome Fimes' 'Kaori Hagihara' 'Parvatha Elangovan' 'Mathieu Malaterre' 'Matthieu Darbois'; do
  grep -F "$h" _lic/CONTRIBUTORS-NOTICE >/dev/null \
    || { echo "zig-openjpeg: no '$h' copyright line in $o" >&2; exit 1; }
done
install -Dm644 _lic/ht_dec.c-NOTICE "$z/licenses/openjpeg/ht_dec.c-NOTICE"
install -Dm644 _lic/CONTRIBUTORS-NOTICE "$z/licenses/openjpeg/CONTRIBUTORS-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
