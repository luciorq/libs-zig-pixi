#!/usr/bin/env bash
# Make the packages one recipe build wrote byte-for-byte reproducible,
# then re-index the local channel (slice8 D276; register M-10, which
# supersedes D234 a): zig-toolchain-core's canonicalize-conda rewrites
# rattler-build's per-build metadata (tar times and owners, index.json's
# timestamp and dependency order, the rendered recipe's build paths,
# hash-map orders and solver records, the zip and zstd framing); the
# payload stays byte for byte.
#
#   canonicalize.sh <recipe> <subdir>
#
# Run after every package build (pixi.toml's build tasks), before the
# next recipe reads this channel: a later package records its zig-*
# dependencies' sha256, so they must be final when it is built.
# $LIBS_ZIG_OUT is mapped to /out and the checkout to /libs-zig-pixi
# (the rendered recipe records ZIG_BIN, under .zig-upstream/), so the
# same build in another directory gives the same bytes; the epoch is the
# toolchain activation's SOURCE_DATE_EPOCH (slice8 D232).
set -euo pipefail
recipe=${1:?usage: canonicalize.sh <recipe> <subdir>}
subdir=${2:?usage: canonicalize.sh <recipe> <subdir>}
out=${LIBS_ZIG_OUT:?LIBS_ZIG_OUT is not set}
out=$(cd "$out" && pwd -P)
epoch=${ZIG_LIBS_SOURCE_DATE_EPOCH:-1700000000}
root=$(cd "$(dirname "$0")/../.." && pwd -P)
zstd_version=1.5.7          # zig-zstd's static, multithreaded libzstd (the tool's framing)
index_version=0.34.12       # rattler-index

# the tool, built once per checkout from zig-toolchain-core, the package
# toolchain/build.zig.zon names by url and hash (slice11 P81): `zig build
# --fetch` puts it under toolchain/zig-pkg/<hash> (zig checks the hash);
# zig's cache and the install go under $prefix, never into the package
# directory (slice10 S10-F21)
prefix=$root/.canonicalize-conda
tool=$prefix/bin/canonicalize-conda
if [ ! -x "$tool" ]; then
  zenv=$(pixi exec -c https://prefix.dev/universe -c conda-forge --spec "zig-zstd==$zstd_version" -- sh -c 'echo "$CONDA_PREFIX"')
  core_hash=$(sed -n 's/^ *\.hash = "\(zig_toolchain_core-[^"]*\)",$/\1/p' "$root/toolchain/build.zig.zon")
  [ -n "$core_hash" ] || { echo "canonicalize: no zig_toolchain_core hash in toolchain/build.zig.zon" >&2; exit 1; }
  (cd "$root/toolchain" && "${ZIG_BIN:-zig}" build --fetch --cache-dir "$prefix/zig-cache")
  (cd "$root/toolchain/zig-pkg/$core_hash" &&
    "${ZIG_BIN:-zig}" build install -Dzig-libs="$zenv/zig-libs/x86_64-linux-gnu" --prefix "$prefix" --cache-dir "$prefix/zig-cache")
fi
"$tool" --version >&2

# this recipe's packages only: <name>-<version>-<build>.conda, the version
# starting with a digit (zig-libssh does not take zig-libssh2's files)
shopt -s nullglob
files=("$out/$subdir/$recipe"-[0-9]*.conda "$out/noarch/$recipe"-[0-9]*.conda)
if [ "${#files[@]}" -eq 0 ]; then
  # no package: fine only when the recipe skips this subdir (its
  # build.skip; zig-libgnurx is Windows only, slice10 D309), which
  # rattler-build renders as an empty list
  rendered=$(rattler-build build --render-only --recipe "$root/recipes/$recipe" --target-platform "$subdir" -m "$root/variants.yaml" -c "file://$out" -c https://prefix.dev/universe -c conda-forge 2>/dev/null || true)
  if [ "$(printf '%s' "$rendered" | tr -d ' \n')" = "[]" ]; then
    echo "canonicalize: $recipe skips $subdir (build.skip), nothing to do" >&2; exit 0
  fi
  echo "canonicalize: no $recipe package under $out/$subdir or $out/noarch" >&2; exit 1
fi
"$tool" --epoch "$epoch" --map "$out=/out" --map "$root=/libs-zig-pixi" "${files[@]}"
for f in "${files[@]}"; do echo "canonicalize: $(sha256sum "$f" | cut -c1-16) $(basename "$f")" >&2; done

# the sha256, md5 and size in repodata.json change with the bytes;
# --force: rattler-index otherwise keeps the entry of a file name it has
# indexed, and the next build resolves the old sha256 (a hash mismatch)
pixi exec -c conda-forge --spec "rattler-index==$index_version" -- rattler-index -q --force fs "$out" >&2
