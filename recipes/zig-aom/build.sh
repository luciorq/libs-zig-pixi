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

# nasm writes its input's name as given into an ELF object's file
# symbol, and CMake's ASM_NASM rule passes the absolute source path (a
# build path in the archive, pkgtest2 check 3, D22; zig-x265 has the
# same wrapper, slice9 S9-F3): run nasm in the source's directory on its
# bare name, with -o (and -MD, -MF: CMake 4's nasm rule writes a
# depfile) made absolute first. libaom finds the assembler itself
# (find_program(nasm), PATH first), so the wrapper is `nasm` first on
# PATH; without a .asm argument (version probes) it is plain nasm.
mkdir -p "$SRC_DIR/nasm-relative"
cat > "$SRC_DIR/nasm-relative/nasm" <<WRAP
#!/usr/bin/env bash
set -eu
args=() src= prev=
for a in "\$@"; do
  case "\$prev" in -o|-MD|-MF) case "\$a" in /*) ;; *) a="\$PWD/\$a" ;; esac ;; esac
  case "\$a" in *.asm) src=\$a; prev=\$a; continue ;; esac
  args+=("\$a"); prev=\$a
done
[ -n "\$src" ] || exec "${BUILD_PREFIX}/bin/nasm" "\${args[@]}"
case "\$src" in /*) ;; *) src="\$PWD/\$src" ;; esac
cd "\$(dirname "\$src")" && exec "${BUILD_PREFIX}/bin/nasm" "\${args[@]}" "\$(basename "\$src")"
WRAP
chmod +x "$SRC_DIR/nasm-relative/nasm"
export PATH="$SRC_DIR/nasm-relative:$PATH"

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
  *) grep -qE "^CMAKE_ASM_NASM_COMPILER:[A-Z]+=$SRC_DIR/nasm-relative/nasm$" _build/CMakeCache.txt \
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

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
