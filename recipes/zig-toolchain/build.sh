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
# zig-toolchain-core (slice11 P81): build.zig.zon names it by url and
# zig hash; the recipe's url source (sha256-checked) unpacks it to
# zig-pkg/<hash>, which zig takes as the package without a fetch, so the
# build is offline. --system zig-pkg: a missing package is an error, never
# a fetch (zig 0.17.1).
hash=$(sed -n 's/^ *\.hash = "\(zig_toolchain_core-[^"]*\)",$/\1/p' build.zig.zon)
[ -n "$hash" ] && [ -f "zig-pkg/$hash/build.zig.zon" ] || { echo "zig-toolchain: zig-pkg/$hash (the recipe's zig-toolchain-core source) is missing" >&2; exit 1; }
echo "zig-toolchain: zig-toolchain-core $hash"
"$zig" build test --system zig-pkg
"$zig" build --system zig-pkg -Doptimize=safe -Dtarget="${zt}" -Dcpu=baseline --prefix "${PREFIX}"
# bin/zig-toolchain, a static linux executable (no libc), holds Zig's
# standard library (fs, process, json, crypto, fmt) besides compiler_rt,
# both under zig's LICENSE (slice13 D437)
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
zig_notices "${PREFIX}/share/licenses/zig-toolchain"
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
