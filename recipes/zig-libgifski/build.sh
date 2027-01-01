#!/usr/bin/env bash
# gifski's C library: the gifski crate as a Rust staticlib (slice10 D314),
# cargo with zig-toolchain's wrappers as linker and C compiler, as
# cargo-zigbuild sets them up. Offline: every crate of Cargo.lock is a
# pinned recipe source (D314), unpacked here into a directory source.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libgifski: ZIG_BIN='${zig_bin}' zig version: $v"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libgifski: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }
rv=$(rustc --version); echo "zig-libgifski: $rv ($(command -v rustc))"
case "$rv" in "rustc ${RUST_VERSION} "*) ;; *) echo "zig-libgifski: rustc is not ${RUST_VERSION}" >&2; exit 1 ;; esac

z="${ZIG_LIBS_PREFIX}"
rt="${RUST_TARGET}"
host=x86_64-unknown-linux-gnu
sysroot=$(rustc --print sysroot)

# the gnullvm rust-std (D314): Rust's tarball into rustc's sysroot
if [ -d rust-std ]; then
  cp -R rust-std/rust-std-"$rt"/lib/rustlib/"$rt" "$sysroot/lib/rustlib/"
fi
ls "$sysroot/lib/rustlib/"

up() { printf '%s' "$1" | tr 'a-z-' 'A-Z_'; }
low() { printf '%s' "$1" | tr '-' '_'; }
# the build host (build scripts, proc-macros): zig-toolchain's linux-64
# wrapper; the target: the activation's CC (the same one on linux-64)
export "CARGO_TARGET_$(up "$host")_LINKER=x86_64-linux-gnu-cc"
export "CC_$(low "$host")=x86_64-linux-gnu-cc" "CXX_$(low "$host")=x86_64-linux-gnu-c++" "AR_$(low "$host")=x86_64-linux-gnu-ar"
if [ "$rt" != "$host" ]; then
  export "CARGO_TARGET_$(up "$rt")_LINKER=$CC"
  export "CC_$(low "$rt")=$CC" "CXX_$(low "$rt")=$CXX" "AR_$(low "$rt")=$AR"
fi
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_HOME="$SRC_DIR/.cargo-home" CARGO_TARGET_DIR="$SRC_DIR/_target"
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 CARGO_INCREMENTAL=0
# no build path in the archive: rustc's own paths (src, cargo's registry)
export RUSTFLAGS="--remap-path-prefix=$SRC_DIR=. --remap-path-prefix=$CARGO_HOME=/cargo -C debuginfo=0"

# the crates (recipe sources: crates/*.crate, crates-git/<name>-<version>)
# as one directory source replacing crates.io and each git source of the
# lock, as `cargo vendor` writes it. A registry package's checksum file
# carries Cargo.lock's checksum (cargo compares it with the lock); a git
# package's none.
vendor="$SRC_DIR/_vendor"; mkdir -p "$vendor" .cargo
n=0
for c in crates/*.crate; do
  b=$(basename "$c" .crate); mkdir -p "$vendor/$b"
  tar xzf "$c" -C "$vendor/$b" --strip-components=1
  sum=$(sha256sum "$c" | cut -d' ' -f1)
  printf '{"files":{},"package":"%s"}' "$sum" > "$vendor/$b/.cargo-checksum.json"
  n=$((n + 1))
done
for g in crates-git/*; do
  [ -d "$g" ] || continue
  b=$(basename "$g"); cp -R "$g" "$vendor/$b"; rm -rf "$vendor/$b/.git"
  printf '{"files":{},"package":null}' > "$vendor/$b/.cargo-checksum.json"
  n=$((n + 1))
done
want=$(grep -c '^source = "\(registry\|git\)+' Cargo.lock)
[ "$n" = "$want" ] || { echo "zig-libgifski: $n crates unpacked, Cargo.lock has $want" >&2; exit 1; }
{
  printf '[source.crates-io]\nreplace-with = "vendored"\n[source.vendored]\ndirectory = "%s"\n' "$vendor"
  sed -n 's/^source = "\(git+\([^?#]*\)?rev=\([^#]*\)\)#.*"$/\1 \2 \3/p' Cargo.lock | sort -u | while read -r src url rev; do
    printf '[source."%s"]\ngit = "%s"\nrev = "%s"\nreplace-with = "vendored"\n' "$src" "$url" "$rev"
  done
} > .cargo/config.toml
echo "zig-libgifski: $n crates vendored; .cargo/config.toml:"; cat .cargo/config.toml

# features (D322): gifsicle (lossy LZW) and png, which gives the C API's
# gifski_add_frame_png_file (CRAN gifski calls it); not binary (the CLI)
cargo rustc --offline --release --locked --target "$rt" --lib --crate-type staticlib \
  --no-default-features --features gifsicle,png -v -- --print native-static-libs 2>&1 | tee _cargo.log
a="$CARGO_TARGET_DIR/$rt/release/libgifski.a"
test -f "$a"
# what a C link of the staticlib needs besides it: rustc's
# native-static-libs, in zig's names: the GCC unwinder words as zig's
# libunwind, which gnullvm's std expects without naming it; Windows'
# synchronization as its API set (both zigs have that import library,
# zig-toolchain-core M-5); libc and libSystem, which zig links anyway, left
# out
nsl=$(sed -n 's/.*note: native-static-libs: //p' _cargo.log | tail -1)
[ -n "$nsl" ] || { echo "zig-libgifski: no native-static-libs note" >&2; exit 1; }
echo "zig-libgifski: native-static-libs: $nsl"
libs=; unwind=
case "$rt" in *-windows-gnullvm) unwind=-lunwind ;; esac
for w in $nsl; do
  case "$w" in
    -lgcc_s|-lgcc_eh|-lunwind) unwind=-lunwind ;;
    -lc|-lSystem) ;;
    # the libc crate names iconv on apple targets (#[link]) whether or not
    # anything calls it; zig's macOS SDK stubs have no libiconv. Dropped
    # when the archive names no iconv symbol (S10-F34), kept otherwise,
    # so a real use fails the smoke link
    -liconv) case "$rt" in *-apple-darwin) grep -aq '_iconv' "$a" && libs="$libs $w" ;; *) libs="$libs $w" ;; esac ;;
    -lsynchronization) libs="$libs -lapi-ms-win-core-synch-l1-2-0" ;;
    *) libs="$libs $w" ;;
  esac
done
libs="${libs# }${unwind:+ $unwind}"
echo "zig-libgifski: gifski.pc Libs words: $libs"

install -Dm644 "$a" "$z/lib/libgifski.a"
install -Dm644 gifski.h "$z/include/gifski.h"
install -Dm644 LICENSE "$z/licenses/gifski/LICENSE"
# The notices of the code in libgifski.a besides gifski's own (slice13
# D437). The crates: gifski's normal dependency graph for the target and
# the features above (cargo tree; no dev, build or proc-macro crates, not
# the video feature's ffmpeg-sys-next or the CLI's crates), 33 on every
# target, fat-LTO'd into one object: imagequant (libimagequant,
# GPL-3.0-or-later, its COPYRIGHT also holds pngquant's original
# Poskanzer/Roelofs licence), lodepng (Zlib), crossbeam-channel (MIT OR
# Apache-2.0, with its LICENSE-THIRD-PARTY), zerocopy (BSD-2-Clause OR
# Apache-2.0 OR MIT) and the others under MIT, Apache-2.0, Zlib, 0BSD and
# CC0-1.0 OR groups (licenses/gifski/crates.txt lists each with its
# Cargo.toml licence). Each crate's top-level LICENSE*, COPYING*,
# COPYRIGHT*, NOTICE* and UNLICENSE* files go to
# licenses/gifski/crates/<crate>-<version>/; a crate without one fails
# the build unless listed here: gif-dispose 5.0.0 (MIT OR Apache-2.0,
# Kornel Lesinski, ships no text) gets loop9 0.1.5's MIT text (the same
# author). Also in zerocopy's directory: the licence files of
# src/third_party/rust/ (layout.rs from the Rust project, MIT OR
# Apache-2.0, compiled in through src/util.rs's #[path]). Rust's standard
# library (std, core, alloc, compiler_builtins and their crates: MIT OR
# Apache-2.0, compiler_builtins' compiler-rt Apache-2.0 WITH
# LLVM-exception): rust's COPYRIGHT-library.html and licence texts from
# the build env as rust-std-*, and on the gnullvm targets the rust-std
# tarball's COPYRIGHT, LICENSE-APACHE and LICENSE-MIT.
lic="$z/licenses/gifski"
cargo tree --offline --locked -e normal,no-proc-macro --no-default-features --features gifsicle,png \
  --target "$rt" --prefix none --format '{p}|{l}' > _crates.raw
sed 's/ (\*)$//' _crates.raw | LC_ALL=C sort -u > _crates.txt
printf '# crate\tversion\tlicence (Cargo.toml)\tnote\n' > _crates.list
nc=0
while IFS='|' read -r p l; do
  case "$p" in
    # gifski itself (LICENSE), printed with its path
    "gifski v${PKG_VERSION} ("*) continue ;;
    *" ("*) echo "zig-libgifski: cargo tree: $p is not a vendored crate" >&2; exit 1 ;;
  esac
  c=${p%% *}; ver=${p#"$c" v}; d="$vendor/$c-$ver"; out="$lic/crates/$c-$ver"
  [ -d "$d" ] || { echo "zig-libgifski: cargo tree names $c $ver, not in $vendor" >&2; exit 1; }
  n=0; note=
  while IFS= read -r f; do
    install -Dm644 "$f" "$out/${f##*/}"; n=$((n + 1))
  done < <(find "$d" -maxdepth 1 -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' \
    -o -iname 'copyright*' -o -iname 'notice*' -o -iname 'unlicense*' \) | LC_ALL=C sort)
  if [ "$n" = 0 ]; then
    case "$c-$ver" in
      gif-dispose-5.0.0) donor=loop9-0.1.5/LICENSE; want='license = "MIT OR Apache-2.0"'; first='Kornel Lesi' ;;
      *) echo "zig-libgifski: $c $ver has no licence file" >&2; exit 1 ;;
    esac
    grep -qxF "$want" "$d/Cargo.toml" || { echo "zig-libgifski: $c $ver: Cargo.toml has no '$want'" >&2; exit 1; }
    grep -q "^authors = \[\"${first}" "$d/Cargo.toml" || { echo "zig-libgifski: $c $ver: authors are not '$first...'" >&2; exit 1; }
    grep -qF "$first" "$vendor/$donor" || { echo "zig-libgifski: $donor has no '$first'" >&2; exit 1; }
    install -Dm644 "$vendor/$donor" "$out/${donor##*/}"; note="text from $donor (the crate ships none)"
  fi
  printf '%s\t%s\t%s\t%s\n' "$c" "$ver" "$l" "$note" >> _crates.list
  nc=$((nc + 1))
done < _crates.txt
[ "$nc" -gt 0 ] || { echo "zig-libgifski: cargo tree listed no crate" >&2; exit 1; }
install -Dm644 _crates.list "$lic/crates.txt"
echo "zig-libgifski: $nc crates' licence files in $lic/crates"
for f in LICENSE-APACHE LICENSE-MIT README.fuchsia; do
  install -Dm644 "$vendor/zerocopy-0.7.32/src/third_party/rust/$f" "$lic/crates/zerocopy-0.7.32/src-third_party-rust-$f"
done
# Rust's standard library
rdoc="$sysroot/share/doc/rust"
install -Dm644 "$rdoc/COPYRIGHT-library.html" "$lic/rust-std-COPYRIGHT-library.html"
for f in "$rdoc"/licenses/*.txt; do install -Dm644 "$f" "$lic/rust-std-licenses/${f##*/}"; done
for f in Apache-2.0 MIT LLVM-exception; do
  [ -f "$lic/rust-std-licenses/$f.txt" ] || { echo "zig-libgifski: no $f.txt in $rdoc/licenses" >&2; exit 1; }
done
if [ -d rust-std ]; then
  for f in COPYRIGHT LICENSE-APACHE LICENSE-MIT; do install -Dm644 "rust-std/$f" "$lic/rust-std-$f"; done
fi
mkdir -p "$z/lib/pkgconfig"
cat > "$z/lib/pkgconfig/gifski.pc" <<EOF
prefix=\${pcfiledir}/../..
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: gifski
Description: gifski's C library (Rust staticlib)
Version: ${PKG_VERSION}
Libs: -L\${libdir} -lgifski ${libs}
Cflags: -I\${includedir}
EOF
ls -la "$z/lib"
zig-toolchain provenance
