#!/usr/bin/env bash
# gRPC's own CMake build (D1), static libraries only (D3) and
# grpc_cpp_plugin for the target, into the sub-prefix (D2), every
# dependency from the zig-* packages. zig-toolchain's activation script
# set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-grpc: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-grpc: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# gRPC builds its own upb and utf8_range archives (libupb_*_lib.a,
# libutf8_range_lib.a) beside zig-protobuf's libupb.a and libutf8_range.a,
# under the same C names: a program linking both (CRAN's bigrquerystorage:
# `pkg-config --libs grpc++ protobuf`) gets one definition of each, from
# whichever archive comes first. That is sound only while both copies are
# the same code, as grpc 1.71.2's third_party/upb and utf8_range are
# protobuf 29.5's (no file differs). The guard: every upb and utf8_range
# header zig-protobuf installed must equal grpc's copy, or the build stops
# (a protobuf or grpc version change must move both, D327).
p0="${ZIG_LIBS_PREFIX}"
n=0
while IFS= read -r h; do
  rel=${h#"$p0/include/"}
  case "$rel" in
    upb/*) src="third_party/upb/$rel" ;;
    utf8_range.h|utf8_validity.h) src="third_party/utf8_range/$rel" ;;
    *) continue ;;
  esac
  [ -f "$src" ] || continue
  cmp -s "$h" "$src" || { echo "zig-grpc: $rel differs between zig-protobuf and grpc's bundled copy" >&2; exit 1; }
  n=$((n+1))
done < <(find "$p0/include/upb" "$p0/include/utf8_range.h" "$p0/include/utf8_validity.h" -type f 2>/dev/null | sort)
[ "$n" -ge 50 ] || { echo "zig-grpc: only $n upb/utf8_range headers compared (zig-protobuf's include/upb missing?)" >&2; exit 1; }
echo "zig-grpc: $n upb and utf8_range headers equal zig-protobuf's"

# gRPC_*_PROVIDER=package: abseil, protobuf, re2, c-ares (CMake configs),
# OpenSSL and zlib (CMake's Find modules) from the sub-prefix.
# gRPC_DOWNLOAD_ARCHIVES=OFF: the envoy, googleapis, xds and opencensus
# protos it would download serve only tests and the xDS code generator;
# the core uses the upb code checked in under src/core/ext/upb-gen.
# gRPC_BUILD_CODEGEN=OFF: no grpc++_reflection, grpcpp_channelz or the
# other libraries whose sources protoc and grpc_cpp_plugin generate at
# build time (a cross build cannot run them); patches/0001 still builds
# grpc_cpp_plugin for the target (bigrquerystorage runs it), and none of
# the csharp, node, objective-c, php, python and ruby plugins.
# No OpenTelemetry plugin, no tests, no benchmarks. The executables are
# linked with -s (as zig-protobuf's protoc, slice8 S8-F6): no build-env
# paths from zig's libc++ in them, no PDB record on Windows.
os_args=(-DCMAKE_EXE_LINKER_FLAGS=-s)
case "${target_platform}" in
  win-*) x=.exe ;;
  *) x= ; os_args+=(-DCMAKE_SKIP_RPATH=ON) ;;
esac
cmake -S . -B _build ${CMAKE_ARGS} "${os_args[@]}" \
  -DCMAKE_CXX_STANDARD=17 \
  -DBUILD_SHARED_LIBS=OFF \
  -DgRPC_INSTALL=ON \
  -DgRPC_BUILD_TESTS=OFF \
  -DgRPC_DOWNLOAD_ARCHIVES=OFF \
  -DgRPC_ABSL_PROVIDER=package \
  -DgRPC_PROTOBUF_PROVIDER=package \
  -DgRPC_PROTOBUF_PACKAGE_TYPE=CONFIG \
  -DgRPC_RE2_PROVIDER=package \
  -DgRPC_CARES_PROVIDER=package \
  -DgRPC_SSL_PROVIDER=package \
  -DgRPC_ZLIB_PROVIDER=package \
  -DgRPC_BENCHMARK_PROVIDER=none \
  -DgRPC_BUILD_CODEGEN=OFF \
  -DgRPC_BUILD_GRPC_CPP_PLUGIN=ON \
  -DgRPC_BUILD_GRPC_CSHARP_PLUGIN=OFF \
  -DgRPC_BUILD_GRPC_NODE_PLUGIN=OFF \
  -DgRPC_BUILD_GRPC_OBJECTIVE_C_PLUGIN=OFF \
  -DgRPC_BUILD_GRPC_PHP_PLUGIN=OFF \
  -DgRPC_BUILD_GRPC_PYTHON_PLUGIN=OFF \
  -DgRPC_BUILD_GRPC_RUBY_PLUGIN=OFF \
  -DgRPC_BUILD_GRPCPP_OTEL_PLUGIN=OFF
cmake --build _build
cmake --install _build

z="${ZIG_LIBS_PREFIX}"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# the plugin under its plain name (CMake on a linux host may give an
# executable a versioned file and a symlink, as zig-protobuf's protoc)
p="$z/bin/grpc_cpp_plugin$x"
if [ -L "$p" ]; then t=$(readlink -f "$p"); rm -f "$p"; mv "$t" "$p"; fi
[ -f "$p" ] || { echo "zig-grpc: no $p" >&2; ls -la "$z/bin" >&2; exit 1; }
# only grpc_cpp_plugin among the programs
for f in "$z"/bin/*; do [ "$f" = "$p" ] || { echo "zig-grpc: dropping $(basename "$f")"; rm -rf "$f"; }; done
ls -la "$z/bin" "$z/lib" "$z/lib/pkgconfig" "$z/share/grpc"

# grpcpp_otel_plugin.pc is installed although the plugin is not built
# (gRPC_BUILD_GRPCPP_OTEL_PLUGIN=OFF): it names a library that is not there
rm -f "$z/lib/pkgconfig/grpcpp_otel_plugin.pc"
# the .pc files (cmake/pkg-config-template.pc.in has prefix= and names
# zig-* modules in Requires); close-pc makes them relocatable and closed
pcs=()
for n in gpr grpc grpc_unsecure grpc++ grpc++_unsecure; do
  f="$z/lib/pkgconfig/$n.pc"
  [ -f "$f" ] || { echo "zig-grpc: no $n.pc" >&2; exit 1; }
  pcs+=("$f")
done
zig-toolchain close-pc "${pcs[@]}"
for f in "${pcs[@]}"; do echo "== $(basename "$f")"; cat "$f"; done

for f in LICENSE NOTICE.txt; do install -Dm644 "$f" "$z/licenses/grpc/$f"; done
# Notices LICENSE does not carry (slice13 D437): the bundled parts built
# into the shipped archives, address_sorting in libaddress_sorting.a
# (after Android's getaddrinfo.c, WIDE Project, BSD-3-Clause), utf8_range
# in libutf8_range_lib.a (MIT) and xxHash inlined into libgrpc.a
# (ring_hash, xds_resolver; BSD-2-Clause); and Protocol Buffers
# (BSD-3-Clause, Google Inc. 2008), linked statically into grpc_cpp_plugin
# and the canonical notice of upb in libupb_*.a, whose text the grpc
# tarball does not carry (third_party/protobuf is empty): zig-protobuf's
# own copy from the host prefix
for d in address_sorting utf8_range xxhash; do
  install -Dm644 "third_party/${d}/LICENSE" "$z/licenses/grpc/${d}-LICENSE"
done
grep -q '^Copyright 2008 Google Inc\.' "$z/licenses/protobuf/LICENSE" \
  || { echo "zig-grpc: no protobuf notice at $z/licenses/protobuf/LICENSE (zig-protobuf)" >&2; exit 1; }
install -Dm644 "$z/licenses/protobuf/LICENSE" "$z/licenses/grpc/protobuf-LICENSE"
# zig's runtime notices (slice13 D442; this block is the same in every
# recipe that ships a program or a shared library): each one statically
# holds zig's compiler_rt (MIT, zig's LICENSE) and, for a Windows target,
# mingw-w64's C runtime start-up code (crt2.o or dllcrt2.o and parts of
# libmingw32 and libmingwex: ZPL-2.1 and the other notices of
# libc/mingw/COPYING). libc++, libc++abi and libunwind, linked into the
# C++ ones, are Apache-2.0 WITH LLVM-exception, whose exception waives
# the notice requirement for compiled object form: not shipped. Both
# texts come from the zig that built the package (lib_dir of `zig env`,
# taken relative to the current directory when not absolute):
# <lib_dir>/libc/mingw/COPYING (in the ziglang.org archive and in
# conda-forge's zig) and <lib_dir>/../LICENSE (in the archive only).
# Where that LICENSE is absent (conda-forge's zig), the recipe's
# zig-LICENSE is installed instead: zig 0.17.1's LICENSE, the file
# zig-x86_64-linux-0.17.1/LICENSE of
# https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
# sha256 5c537d6853e005298a285d508cff9ac7192cea23576c840d485b2b586a7ff177;
# where it is present, the two must be equal. zig_notices <dir>:
# <dir>/zig-LICENSE on every subdir, <dir>/mingw-w64-COPYING on win-64
# and win-arm64 only; zig's lib dir is left in $zig_lib.
zig_notices() {
  zig_lib=$("${ZIG_BIN:-zig}" env | sed -n 's/^ *\.lib_dir = "\(.*\)",$/\1/p')
  case "$zig_lib" in
    "") echo "${PKG_NAME}: no lib_dir in zig env" >&2; exit 1 ;;
    /*) ;;
    *) zig_lib="$PWD/$zig_lib" ;;
  esac
  local zl="${RECIPE_DIR}/zig-LICENSE" mc="$zig_lib/libc/mingw/COPYING"
  if [ -f "$zig_lib/../LICENSE" ]; then
    cmp "$zig_lib/../LICENSE" "$zl" || { echo "${PKG_NAME}: $zig_lib/../LICENSE differs from $zl" >&2; exit 1; }
    zl="$zig_lib/../LICENSE"
  fi
  grep -qx 'The MIT License (Expat)' "$zl" || { echo "${PKG_NAME}: $zl is not zig's licence" >&2; exit 1; }
  install -Dm644 "$zl" "$1/zig-LICENSE"
  case "${target_platform}" in
    win-*)
      grep -qF 'Zope Public License (ZPL) Version 2.1' "$mc" || { echo "${PKG_NAME}: $mc is not mingw-w64's COPYING" >&2; exit 1; }
      install -Dm644 "$mc" "$1/mingw-w64-COPYING"
      ;;
  esac
}
zig_notices "$z/licenses/grpc"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
