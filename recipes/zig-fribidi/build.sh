#!/usr/bin/env bash
# FriBidi's own meson build (D1), cross through zig-toolchain's meson cross
# file (slice2 D119), static only (D3), into the sub-prefix (D2): the
# library only (no fribidi program, tests or docs).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-fribidi: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-fribidi: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# gen.tab/ builds the Unicode table generators for the build machine
# (native: true) and runs them. A native file names `zig cc` as the build
# machine's C compiler, as `zig-toolchain configure` sets CC_FOR_BUILD:
# never a compiler of the build machine itself (D97). meson also looks
# up a static linker for each machine: `zig ar`, not the host's ar
# (slice11 S11-F6).
cat > _native.ini <<INI
[binaries]
c = ['${zig_bin:-zig}', 'cc']
ar = ['${zig_bin:-zig}', 'ar']
INI
CFLAGS="-O2 ${CFLAGS}" \
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --native-file _native.ini \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  -Ddefault_library=static \
  -Ddocs=false -Dbin=false -Dtests=false
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib

# meson's fribidi.pc: Cflags -I${includedir}/fribidi -DFRIBIDI_LIB_STATIC
# (meson.build's extra_cflags for a static Windows build: without it
# fribidi-common.h declares the API dllimport); closed and relocatable
# (DESIGN 5.5). meson.build adds the define only for a Windows host, and
# fribidi-common.h reads it only under _WIN32, so linux's and macOS's .pc
# have none (upstream's .pc as is).
case "${target_platform}" in
  win-*) grep -q -- '-DFRIBIDI_LIB_STATIC' "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc" ;;
  *) ! grep -q -- '-DFRIBIDI_LIB_STATIC' "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc" ;;
esac
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/fribidi.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/fribidi/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
