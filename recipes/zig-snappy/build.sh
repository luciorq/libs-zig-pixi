#!/usr/bin/env bash
# snappy's own CMake build (D1), static only (D3), into the sub-prefix
# (D2). zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX,
# CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-snappy: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-snappy: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# No tests or benchmarks (they need the bundled googletest and benchmark
# submodules, which the tag archive does not have). SNAPPY_REQUIRE_AVX*
# off: -mcpu=baseline (CONTRACT 4); snappy picks SSSE3/BMI2 or NEON code
# only where the baseline target has it. As Arrow's own build_snappy.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DSNAPPY_BUILD_TESTS=OFF \
  -DSNAPPY_BUILD_BENCHMARKS=OFF \
  -DSNAPPY_FUZZING_BUILD=OFF \
  -DSNAPPY_REQUIRE_AVX=OFF \
  -DSNAPPY_REQUIRE_AVX2=OFF \
  -DSNAPPY_INSTALL=ON
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share"

# Upstream installs no .pc. Arrow looks for the module "snappy" and, when
# it is missing, writes libsnappy.a's absolute path into arrow.pc's
# Libs.private (ThirdpartyToolchain.cmake, resolve_dependency(Snappy)).
# libsnappy.a is C++: -lc++ for C consumers of snappy-c.h (zig links its
# libc++ for it). Neutral prefix, then close-pc makes it relocatable.
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/snappy.pc" <<PC
prefix=/zig-libs/$(basename "$z")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: snappy
Description: A fast compressor/decompressor
URL: https://github.com/google/snappy
Version: ${PKG_VERSION}
Libs: -L\${libdir} -lsnappy -lc++
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "$pc/snappy.pc"
install -Dm644 COPYING "$z/licenses/snappy/COPYING"
# snappy-c.cc in libsnappy.a and the installed snappy-c.h are Martin
# Gieseking's C bindings (BSD-3-Clause under his own copyright), which
# COPYING (Google Inc. only) does not name; the notice exists only in the
# source file's header comment (lines 1-27) (slice13 D437)
[ "$(sed -n '1p' snappy-c.cc)" = '// Copyright 2011 Martin Gieseking <martin.gieseking@uos.de>.' ] \
  && [ "$(sed -n '27p' snappy-c.cc)" = '// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' ] \
  || { echo "zig-snappy: snappy-c.cc lines 1-27 are not Martin Gieseking's notice" >&2; exit 1; }
mkdir -p _lic
sed -n '1,27p' snappy-c.cc > _lic/snappy-c-NOTICE
install -Dm644 _lic/snappy-c-NOTICE "$z/licenses/snappy/snappy-c-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
