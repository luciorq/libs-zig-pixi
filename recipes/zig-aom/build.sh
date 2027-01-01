#!/usr/bin/env bash
# libaom's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-aom: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-aom: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# nasm writes its input's name, as given, into the object, and CMake's
# ASM_NASM rule passes the absolute source path (a build path in the
# archive, pkgtest2 check 3, D22): zig-toolchain's nasm link runs nasm in
# the source's directory on its bare name (slice10 D286, which replaced
# this recipe's own wrapper, slice9 S9-F5). libaom finds the assembler
# itself (find_program(nasm), PATH first), so the link's directory goes
# first on PATH.
nasm_dir="${BUILD_PREFIX}/lib/zig-toolchain/nasm"
[ -x "$nasm_dir/nasm" ] || { echo "zig-aom: no $nasm_dir/nasm (zig-toolchain 0.4.0 or later)" >&2; exit 1; }
export PATH="$nasm_dir:$PATH"

# The library only (encoder and decoder, as libheif uses both for AVIF):
# no docs, examples, tests, tools, test data or apps (ENABLE_APPS: with
# it, aomdec and aomenc are built and named in AOMTargets.cmake, which
# then fails a consumer's find_package(AOM) once bin/ is removed; slice9
# S9-F5). nasm, not yasm. Run-time
# CPU detection (the SSE/AVX2 and Neon kernels picked per CPU, the rest
# -mcpu=baseline, CONTRACT 4); position-independent code for linux and
# macOS (the archive links into R packages' shared objects).
pic=1
case "${target_platform}" in win-*) pic=0 ;; esac
cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_SHARED_LIBS=OFF \
  -DENABLE_DOCS=OFF \
  -DENABLE_EXAMPLES=OFF \
  -DENABLE_TESTS=OFF \
  -DENABLE_TESTDATA=OFF \
  -DENABLE_TOOLS=OFF \
  -DENABLE_APPS=OFF \
  -DENABLE_NASM=ON \
  -DCONFIG_RUNTIME_CPU_DETECT=1 \
  -DCONFIG_PIC=$pic
case "${target_platform}" in
  win-arm64|linux-aarch64|osx-arm64) ;;
  *) grep -qE "^CMAKE_ASM_NASM_COMPILER:[A-Z]+=$nasm_dir/nasm$" _build/CMakeCache.txt \
       || { echo "zig-aom: nasm is not the wrapper" >&2; grep ASM_NASM_COMPILER _build/CMakeCache.txt >&2; exit 1; } ;;
esac
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"
zig-toolchain close-pc "$z/lib/pkgconfig/aom.pc"
install -Dm644 LICENSE "$z/licenses/aom/LICENSE"
install -Dm644 PATENTS "$z/licenses/aom/PATENTS"
# the notices of the third-party code compiled into libaom.a (slice13
# D437): fastfeat, the FAST corner detector (BSD-3-Clause, Edward Rosten;
# fast.c, fast_9.c, nonmax.c), vector (MIT, Peter Goldsborough; vector.c)
# on every target, and x86inc.asm, the x264 asm abstraction layer (ISC,
# x264 project), which every x86_64 .asm object includes; installed on
# every target (one file list). x86inc.asm's own header carries newer
# years and authors than third_party/x86inc/LICENSE, so it goes in too.
install -Dm644 third_party/fastfeat/LICENSE "$z/licenses/aom/fastfeat-LICENSE"
install -Dm644 third_party/vector/LICENSE "$z/licenses/aom/vector-LICENSE"
install -Dm644 third_party/x86inc/LICENSE "$z/licenses/aom/x86inc-LICENSE"
# lines 2-35 of x86inc.asm: the copyright, the ISC permission notice and
# the ISC statement; the build fails if the lines are not those
f=third_party/x86inc/x86inc.asm
sed -n 2p "$f" | grep -qF 'x86inc.asm: x264asm abstraction layer' \
  && sed -n 35p "$f" | grep -qF 'x264-devel@videolan.org' \
  || { echo "zig-aom: $f lines 2-35 are not the expected ISC notice" >&2; exit 1; }
sed -n '2,35p' "$f" > x86inc-header
install -Dm644 x86inc-header "$z/licenses/aom/x86inc-header"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
