#!/usr/bin/env bash
# Little CMS's own meson build (D1), cross through zig-toolchain's meson
# cross file (as zig-libpq), static only (D3), into the sub-prefix (D2).
# meson over autotools: meson has switches for every part we leave out
# (utils, testbed, jpeg, tiff, the GPL-3 plugins), while Makefile.am
# always descends into utils/transicc, linkicc, psicc and testbed, and its
# AX_PTHREAD puts -lpthread into lcms2.pc although the Windows code never
# calls pthreads.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-lcms2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-lcms2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# -Dversionedlibs=false: no soversion (static only).
CFLAGS="-O2 ${CFLAGS}" \
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release --default-library=static \
  -Dtests=disabled -Dutils=false -Djpeg=disabled -Dtiff=disabled \
  -Dfastfloat=false -Dthreaded=false -Dversionedlibs=false
ninja -C _build -j"${CPU_COUNT:-2}"
DESTDIR="${ZIG_LIBS_DESTDIR}" meson install -C _build --no-rebuild

p="${ZIG_LIBS_PREFIX}"
# lcms2 locks with Win32 critical sections on Windows (lcms2_internal.h:
# CMS_IS_WINDOWS_) and pthread mutexes elsewhere, but only while
# CMS_NO_PTHREADS is unset: -DHasTHREADS=0 (meson's pthread_mutex_lock
# probe failing) defines it (lcms2.h) and drops every lock. The probe
# passes against zig's mingw winpthreads, glibc and libSystem.
grep -q -- '-DHasTHREADS=1' _build/compile_commands.json \
  || { echo "zig-lcms2: meson set HasTHREADS=0, the library would not lock" >&2; exit 1; }

# meson's lcms2.pc (static library: the dependencies go into the public
# fields): Libs -llcms2 -lm -pthread, Cflags -I${includedir} -pthread
# (macOS: no -pthread in Cflags, meson's choice there).
case "${target_platform}" in
  osx-*) cflags_pthread='' ;;
  *) cflags_pthread=' -pthread' ;;
esac
pcf="$p/lib/pkgconfig/lcms2.pc"
grep -E '^Libs: -L\$\{libdir\} -llcms2 -lm -pthread *$' "$pcf" >/dev/null \
  && grep -E "^Cflags: -I\\\$\\{includedir\\}${cflags_pthread} *\$" "$pcf" >/dev/null \
  && ! grep -E '^(Libs|Cflags|Requires)\.private:' "$pcf" >/dev/null \
  || { echo "zig-lcms2: unexpected lcms2.pc:" >&2; cat "$pcf" >&2; exit 1; }
case "${target_platform}" in
  win-*)
    # liblcms2.a needs neither on Windows: llvm-nm -u lists no pthread_*
    # symbol (the locks are kernel32's critical sections and CreateMutexA),
    # and the math functions come from zig's mingw CRT, which every link
    # gets. So -llcms2 and -I${includedir} alone (Rtools45's Libs.private
    # -ljpeg -lm -lpthread and Requires libtiff-4 are for its utilities).
    sed -i -E -e 's/^(Libs: -L\$\{libdir\} -llcms2) -lm -pthread *$/\1/' \
      -e 's/^(Cflags: -I\$\{includedir\}) -pthread *$/\1/' "$pcf"
    ;;
  *)
    # linux and macOS: kept as meson wrote them (pthread_mutex_* and libm
    # calls; glibc 2.17 has pthreads in libpthread)
    ;;
esac
zig-toolchain close-pc "$pcf"
echo "zig-lcms2: lcms2.pc closed:"; cat "$pcf"
# static only (D3): meson builds no shared library here; kept as a guard
rm -f "$p"/lib/*.so* "$p"/lib/*.dylib
install -Dm644 LICENSE "$p/licenses/lcms2/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
