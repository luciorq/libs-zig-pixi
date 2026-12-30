#!/usr/bin/env bash
# librsvg's own meson build (D1), static (D3), into the sub-prefix (D2):
# meson runs cargo cbuild (cargo-c) for the Rust crates, with
# zig-toolchain's wrappers as cargo's linker and cc-rs compilers for the
# target and the linux-64 build host (slice10 D314, as zig-libgifski).
# Offline: every crate of Cargo.lock is a pinned recipe source, unpacked
# here into a directory source (D314).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_MESON_CROSS:?zig-toolchain activation did not run}"
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-librsvg: ZIG_BIN='${zig_bin}' zig version: $v"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-librsvg: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }
rv=$(rustc --version); echo "zig-librsvg: $rv ($(command -v rustc))"
case "$rv" in "rustc ${RUST_VERSION} "*) ;; *) echo "zig-librsvg: rustc is not ${RUST_VERSION}" >&2; exit 1 ;; esac

z="${ZIG_LIBS_PREFIX}"
rt="${RUST_TARGET}"
host=x86_64-unknown-linux-gnu
sysroot=$(rustc --print sysroot)
# the gnullvm rust-std (D314): Rust's tarball into rustc's sysroot
if [ -d rust-std ]; then
  cp -R rust-std/rust-std-"$rt"/lib/rustlib/"$rt" "$sysroot/lib/rustlib/"
fi

# the crates as one directory source replacing crates.io (as `cargo
# vendor` writes it; Cargo.lock's checksum in each checksum file)
vendor="$SRC_DIR/_vendor"; mkdir -p "$vendor" .cargo
n=0
for c in crates/*.crate; do
  b=$(basename "$c" .crate); mkdir -p "$vendor/$b"
  tar xzf "$c" -C "$vendor/$b" --strip-components=1
  printf '{"files":{},"package":"%s"}' "$(sha256sum "$c" | cut -d' ' -f1)" > "$vendor/$b/.cargo-checksum.json"
  n=$((n + 1))
done
want=$(grep -c '^source = "registry+' Cargo.lock)
[ "$n" = "$want" ] || { echo "zig-librsvg: $n crates unpacked, Cargo.lock has $want" >&2; exit 1; }
printf '[source.crates-io]\nreplace-with = "vendored"\n[source.vendored]\ndirectory = "%s"\n[net]\noffline = true\n' "$vendor" > .cargo/config.toml
# locale_config without its macOS NSLocale lookup (patches/, D319); the
# checksum file lists no files, so cargo accepts the edit
patch -d "$vendor/locale_config-0.3.0" -p1 < "$RECIPE_DIR/patches/locale_config-env-only.patch"
echo "zig-librsvg: $n crates vendored"

up() { printf '%s' "$1" | tr 'a-z-' 'A-Z_'; }
low() { printf '%s' "$1" | tr '-' '_'; }
export "CARGO_TARGET_$(up "$host")_LINKER=x86_64-linux-gnu-cc"
export "CC_$(low "$host")=x86_64-linux-gnu-cc" "CXX_$(low "$host")=x86_64-linux-gnu-c++" "AR_$(low "$host")=x86_64-linux-gnu-ar"
if [ "$rt" != "$host" ]; then
  export "CARGO_TARGET_$(up "$rt")_LINKER=$CC"
  export "CC_$(low "$rt")=$CC" "CXX_$(low "$rt")=$CXX" "AR_$(low "$rt")=$AR"
fi
export MACOSX_DEPLOYMENT_TARGET=13.0
export CARGO_HOME="$SRC_DIR/.cargo-home" CARGO_NET_OFFLINE=true
export CARGO_PROFILE_RELEASE_CODEGEN_UNITS=1 CARGO_INCREMENTAL=0
export RUSTFLAGS="--remap-path-prefix=$SRC_DIR=. --remap-path-prefix=$CARGO_HOME=/cargo -C debuginfo=0"
# cargo-c hands rustc extra args for librsvg-c (rsvg_2) and its target
# deps; on windows-gnu they hold -Wl,--output-def,<work dir>/...def.
# cargo hashes extra args into -C extra-filename (the object names in
# librsvg-2.a) unless they hold a --remap-path-prefix, as it skips
# RUSTFLAGS; the capi rustflags below are such args (S11-F6, slice12)
sed -i "/^name = \"rsvg_2\"\$/a rustflags = \"--remap-path-prefix=$SRC_DIR=.\"" librsvg-c/Cargo.toml
grep -q '^rustflags = "--remap-path-prefix=' librsvg-c/Cargo.toml || { echo "zig-librsvg: librsvg-c/Cargo.toml has no capi rustflags" >&2; exit 1; }
# the cargo config above is in the source root; cargo reads it from the
# directory it runs in and its parents, and meson runs cargo in the build
# directory under the source root
meson setup _build . \
  --cross-file "${ZIG_TOOLCHAIN_MESON_CROSS}" \
  --prefix="/zig-libs/${ZIG_TOOLCHAIN_TARGET}" --libdir=lib \
  --buildtype=release \
  --wrap-mode=nofallback \
  -Ddefault_library=static \
  -Dtriplet="$rt" \
  -Dpixbuf=disabled -Dpixbuf-loader=disabled -Davif=disabled \
  -Drsvg-convert=disabled -Dintrospection=disabled -Dvala=disabled \
  -Ddocs=disabled -Dtests=false
ninja -C _build -j"${CPU_COUNT:-2}"
meson install -C _build --destdir "${ZIG_LIBS_DESTDIR}"

rm -rf "$z/bin" "$z/share" "$z/lib/gdk-pixbuf-2.0" "$z/lib/girepository-1.0"
rm -f "$z"/lib/*.dll.a "$z"/lib/*.so* "$z"/lib/*.dylib
ls -la "$z/lib"
pcf="$z/lib/pkgconfig/librsvg-2.0.pc"
echo "zig-librsvg: librsvg-2.0.pc (meson's):"; cat "$pcf"
# rustc's native-static-libs in zig's names (as zig-libgifski, S10-F27):
# the GCC unwinder words as zig's libunwind (gnullvm's std needs it
# without naming it), -lsynchronization as its API set, -lc and -lSystem
# out; the .pc's Libs.private then goes into Libs (close-pc)
sed -i -E -e '/^Libs\.private:/{s/ -l(gcc_s|gcc_eh|unwind)( |$)/\2/g;s/ -lsynchronization( |$)/ -lapi-ms-win-core-synch-l1-2-0\1/g;s/ -l(c|System)( |$)/\2/g}' "$pcf"
case "$rt" in
  *-windows-gnullvm|*-linux-gnu) sed -i -E '/^Libs\.private:/s/$/ -lunwind/' "$pcf" ;;
esac
zig-toolchain close-pc "$pcf"
echo "zig-librsvg: librsvg-2.0.pc:"; cat "$pcf"
install -Dm644 COPYING.LIB "$z/licenses/librsvg/COPYING.LIB"
zig-toolchain provenance
