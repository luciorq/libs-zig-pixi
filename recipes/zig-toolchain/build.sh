#!/usr/bin/env bash
# zig-toolchain: the Zig multi-call binary, its data files, and the
# triple-named links to it. A baseline-CPU static linux binary (no libc).
set -euo pipefail
export ZIG_GLOBAL_CACHE_DIR="${SRC_DIR}/.zig-global-cache" ZIG_LOCAL_CACHE_DIR="${SRC_DIR}/.zig-local-cache"
case "${target_platform}" in
  linux-64) zt=x86_64-linux ;;
  linux-aarch64) zt=aarch64-linux ;;
  *) echo "zig-toolchain: no build for ${target_platform} yet" >&2; exit 1 ;;
esac
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way the zig
# must be the variant's version
zig="${ZIG_BIN:-zig}"
v=$("$zig" version)
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-toolchain: $zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }
# the same line as every library build.sh: CI lists which zig ran (build.yml)
echo "zig-toolchain: ZIG_BIN='${ZIG_BIN:-}' zig version: $v ($(command -v "$zig"))"
# the checked-in zig-toolchain-core release is the tagged one (D248):
# its tree hash equals the one vendor/zig-toolchain-core.txt records
want=$(sed -n 's/^tree //p' vendor/zig-toolchain-core.txt)
got=$("$zig" run vendor/zig-toolchain-core/tools/tree-hash.zig -- vendor/zig-toolchain-core)
[ -n "$want" ] && [ "$got" = "$want" ] || { echo "zig-toolchain: vendor/zig-toolchain-core tree hash $got, vendor/zig-toolchain-core.txt says $want" >&2; exit 1; }
echo "zig-toolchain: vendor/zig-toolchain-core $(sed -n 's/^tag //p' vendor/zig-toolchain-core.txt) tree $got"
"$zig" build test
"$zig" build -Doptimize=safe -Dtarget="${zt}" -Dcpu=baseline --prefix "${PREFIX}"
# which zig built it (slice8 D250): the same record as every library's
"${PREFIX}/bin/zig-toolchain" provenance --out "${PREFIX}/share/zig-toolchain/provenance.txt"
# every triple (x86_64-w64-mingw32 ... aarch64-apple-darwin, target.zig);
# a linux or macOS triple gets no dlltool, windres or rc (slice7 D173)
for t in $("${PREFIX}/bin/zig-toolchain" triples); do
  for tool in $("${PREFIX}/bin/zig-toolchain" tools "$t"); do
    ln -sf zig-toolchain "${PREFIX}/bin/${t}-${tool}"
  done
done
# nasm with no build path in its objects (slice10 D286): a link named
# nasm in its own directory, which a recipe (zig-x265, zig-aom) puts first
# on PATH; it runs the next nasm on PATH (the build env's)
mkdir -p "${PREFIX}/lib/zig-toolchain/nasm"
ln -sf ../../../bin/zig-toolchain "${PREFIX}/lib/zig-toolchain/nasm/nasm"
