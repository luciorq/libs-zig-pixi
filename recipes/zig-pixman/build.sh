#!/usr/bin/env bash
# pixman's own meson build (D1; pixman has no other build system since
# 0.43), cross through zig-toolchain's meson cross file (slice2 D119),
# static only (D3), into the sub-prefix (D2): the library only (no tests,
# demos, gtk, libpng or OpenMP; those are for tests and demos).
# SIMD as upstream's meson.build picks it for the host cpu_family:
# x86_64: MMX, SSE2 (always on for x86_64) and SSSE3 (compile test), each
# in its own archive built with -mmmx/-msse2/-mssse3 and chosen at run time
# by pixman-x86.c's cpuid; aarch64: A64 NEON (pixman-arma64-neon-asm*.S),
# used unconditionally (NEON is part of AArch64); the same on linux and
# macOS (pixman-arma64-neon-asm*.S assemble for ELF and Mach-O,
# pixman-arm-asm.h).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-pixman: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-pixman: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

case "${ZIG_TOOLCHAIN_TARGET}" in
  x86_64-*) simd=(-Dmmx=enabled -Dsse2=enabled -Dssse3=enabled) want=(USE_X86_MMX USE_SSE2 USE_SSSE3) ;;
  aarch64-*) simd=(-Da64-neon=enabled) want=(USE_ARM_A64_NEON) ;;
  *) echo "zig-pixman: unknown target ${ZIG_TOOLCHAIN_TARGET}" >&2; exit 1 ;;
esac
# -Dtls=enabled: pixman-compiler.h's TLS macro (__declspec(thread) or
# __thread), not its TlsAlloc/mutex fallback for MinGW (nor the pthread
# key fallback on linux and macOS).
CFLAGS="-O2 ${CFLAGS}" \
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  -Ddefault_library=static \
  "${simd[@]}" \
  -Dtls=enabled \
  -Dtests=disabled -Ddemos=disabled -Dgtk=disabled -Dlibpng=disabled \
  -Dopenmp=disabled -Dtimers=false -Dgnuplot=false
# the configuration that was used, in the build log
grep -E '^#define (USE_|TLS|HAVE_PTHREADS|ASM_)' _build/pixman/pixman-config.h
for m in "${want[@]}"; do
  grep -q "^#define ${m} 1" _build/pixman/pixman-config.h \
    || { echo "zig-pixman: ${m} is not on" >&2; exit 1; }
done
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"

# meson's pixman-1.pc: Cflags -I${includedir}/pixman-1 -pthread, Libs
# -lpixman-1, Libs.private -lm -pthread (meson.build's find_library('m')
# and dependency('threads')); closed and relocatable (DESIGN 5.5). The same
# Libs and Cflags as Rtools45's pixman-1.pc (MXE, meson too). -pthread
# links nothing pixman uses: with TLS (__thread, native .tls) the pthread
# TLS fallback in pixman-compiler.h is not compiled.
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/pixman-1.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/pixman/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
