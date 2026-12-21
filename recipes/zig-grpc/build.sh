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

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
