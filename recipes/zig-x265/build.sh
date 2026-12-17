#!/usr/bin/env bash
# x265's own CMake build (D1; CMakeLists.txt in source/), static only
# (D3), into the sub-prefix (D2). zig-toolchain's activation script set
# CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-x265: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-x265: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# 8-, 10- and 12-bit in one libx265.a (slice9 D282: ImageMagick writes
# HEIC from an image deeper than 8 bits at 10 or 12 bits, and Q16's new
# images are 16-bit), x265's multilib layout as upstream's
# build/linux/multilib.sh: the 12-bit and 10-bit builds without the C API
# (EXPORT_C_API=OFF: their symbols in the x265_12bit and x265_10bit
# namespaces), then the 8-bit build that links them (LINKED_12BIT,
# LINKED_10BIT: x265_api_get(10), x265_api_get(12) and param->internalBitDepth
# reach them), the three archives merged into one. The library only: no
# CLI, no shared library, no libnuma (linux), no HDR10+ (its own C++
# library), no VMAF. The assembly is on: nasm for x86_64 (the object format
# follows the target: win64, macho64 with PREFIX, elf64), the aarch64 .S
# files through the C compiler; the CPU's primitives are chosen at run time
# (x265 detects the x86 features itself; AARCH64_RUNTIME_CPU_DETECT for
# Neon, dot product, i8mm, SVE), so no -march=native (NATIVE_BUILD off).
# Hidden visibility: the aarch64 assembly reaches C++ globals
# (x265_entropyStateBits) with adrp/add, which a shared object that links
# libx265.a may not use against a preemptible symbol (lld: "recompile with
# -fPIC"); every symbol still resolves within the consumer's own link
# (X265_API is empty off Windows DLL imports).
# nasm writes its input's name as given into an ELF object's file
# symbol, and CMake's ASM_NASM rule passes the absolute source path (a
# build path in libx265.a, pkgtest2 check 3, D22): this wrapper runs
# nasm in the source's directory on its bare name, with -o (and -MD,
# -MF: CMake 4's nasm rule writes a depfile) made absolute first (the -I
# paths x265 passes are absolute). Without a .asm argument (FindNasm's
# -version) it is plain nasm.
cat > "$SRC_DIR/nasm-relative.sh" <<WRAP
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
chmod +x "$SRC_DIR/nasm-relative.sh"

x265_cmake() {
  local dir=$1; shift
  cmake -S source -B "$dir" ${CMAKE_ARGS} \
    -DENABLE_SHARED=OFF \
    -DENABLE_CLI=OFF \
    -DENABLE_LIBNUMA=OFF \
    -DENABLE_HDR10_PLUS=OFF \
    -DENABLE_LIBVMAF=OFF \
    -DNATIVE_BUILD=OFF \
    -DSTATIC_LINK_CRT=OFF \
    -DENABLE_ASSEMBLY=ON \
    -DNASM_EXECUTABLE="$SRC_DIR/nasm-relative.sh" \
    -DCMAKE_CXX_VISIBILITY_PRESET=hidden "$@"
  grep -q 'ENABLE_ASSEMBLY:BOOL=ON' "$dir/CMakeCache.txt" || { echo "zig-x265: assembly is off in $dir" >&2; exit 1; }
  cmake --build "$dir"
}
x265_cmake _build12 -DHIGH_BIT_DEPTH=ON -DMAIN12=ON -DEXPORT_C_API=OFF
x265_cmake _build10 -DHIGH_BIT_DEPTH=ON -DEXPORT_C_API=OFF
x265_cmake _build -DLINKED_10BIT=ON -DLINKED_12BIT=ON \
  -DEXTRA_LIB="$SRC_DIR/_build10/libx265.a;$SRC_DIR/_build12/libx265.a"
cmake --install _build
# the three archives as one (members keep their names; the 10- and 12-bit
# objects define only namespaced or depth-suffixed symbols)
lib="${ZIG_LIBS_PREFIX}/lib/libx265.a"
"${AR}" -M <<MRI
CREATE $SRC_DIR/libx265-multilib.a
ADDLIB $SRC_DIR/_build/libx265.a
ADDLIB $SRC_DIR/_build10/libx265.a
ADDLIB $SRC_DIR/_build12/libx265.a
SAVE
END
MRI
install -m644 "$SRC_DIR/libx265-multilib.a" "$lib"
"${RANLIB:-true}" "$lib"

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# Upstream's Libs.private is CMake's implicit C++ link libraries, which
# name the build env's paths; the library needs libc++ and, on linux,
# libm and pthreads (glibc 2.17, slice7 D171). Neutral prefix, then
# close-pc makes it relocatable.
pc="$z/lib/pkgconfig/x265.pc"
case "${target_platform}" in
  linux-*) priv="-lc++ -lm -lpthread" ;;
  *) priv="-lc++" ;;
esac
sed -i "s|^Libs.private:.*|Libs.private: ${priv}|" "$pc"
zig-toolchain close-pc "$pc"
install -Dm644 COPYING "$z/licenses/x265/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
