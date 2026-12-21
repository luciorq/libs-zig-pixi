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
