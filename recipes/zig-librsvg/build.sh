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

# The notices of the code in librsvg-2.a besides librsvg's own (slice13
# D437). The crates: librsvg-c's normal dependency graph for the target
# (cargo tree; no dev, build or proc-macro crates), on linux-64 and win-64
# the same set as librsvg-2.a's member crates (129 and 132), under MIT,
# Apache-2.0, MPL-2.0, Unicode-3.0, BSD-3-Clause, Zlib, 0BSD, Unlicense
# and their OR groups (licenses/librsvg/crates.txt lists each with its
# Cargo.toml licence). Each crate's top-level LICENSE*, COPYING*,
# COPYRIGHT*, NOTICE* and UNLICENSE* files go to
# licenses/librsvg/crates/<crate>-<version>/; a crate without one fails
# the build unless listed here: selectors 0.40.0 (MPL-2.0, ships no text)
# gets cssparser 0.37.0's MPL-2.0 text (the same Servo project), and the
# macOS-only objc helpers block, malloc_buf, objc-foundation and objc_id
# (MIT, Steven Sheldon, ship no text) get objc 0.2.7's LICENSE.txt (same
# author). Also in a crate's directory: regex-syntax's Unicode data
# licence (src/unicode_tables/LICENSE-UNICODE) and three notices found
# only in source comments: NeuQuant (Anthony Dekker 1994, permissive,
# the notice to be kept intact) in color_quant, RapidJSON's Grisu (THL
# A29 Limited/Tencent and Milo Yip, MIT) ported in dtoa, and Dmitry
# Vyukov's MPSC queue (BSD-2-Clause) in futures-channel. Rust's standard
# library (std, core, alloc, compiler_builtins and their crates: MIT OR
# Apache-2.0, compiler_builtins' compiler-rt Apache-2.0 WITH
# LLVM-exception): rust's COPYRIGHT-library.html and licence texts from
# the build env as rust-std-*, and on the gnullvm targets the rust-std
# tarball's COPYRIGHT, LICENSE-APACHE and LICENSE-MIT.
lic="$z/licenses/librsvg"
cargo tree --offline --locked -p librsvg-c --features capi -e normal,no-proc-macro \
  --target "$rt" --prefix none --format '{p}|{l}' > _crates.raw
sed 's/ (\*)$//' _crates.raw | LC_ALL=C sort -u > _crates.txt
printf '# crate\tversion\tlicence (Cargo.toml)\tnote\n' > _crates.list
nc=0
while IFS='|' read -r p l; do
  case "$p" in
    # librsvg's own packages (COPYING.LIB), printed with their path
    "librsvg v${PKG_VERSION} ("*|"librsvg-c v${PKG_VERSION} ("*) continue ;;
    *" ("*) echo "zig-librsvg: cargo tree: $p is not a vendored crate" >&2; exit 1 ;;
  esac
  c=${p%% *}; ver=${p#"$c" v}; d="$vendor/$c-$ver"; out="$lic/crates/$c-$ver"
  [ -d "$d" ] || { echo "zig-librsvg: cargo tree names $c $ver, not in $vendor" >&2; exit 1; }
  n=0; note=
  while IFS= read -r f; do
    install -Dm644 "$f" "$out/${f##*/}"; n=$((n + 1))
  done < <(find "$d" -maxdepth 1 -type f \( -iname 'licen[cs]e*' -o -iname 'copying*' \
    -o -iname 'copyright*' -o -iname 'notice*' -o -iname 'unlicense*' \) | LC_ALL=C sort)
  if [ "$n" = 0 ]; then
    case "$c-$ver" in
      selectors-0.40.0) donor=cssparser-0.37.0/LICENSE; want='license = "MPL-2.0"'; first='Mozilla Public License Version 2.0' ;;
      block-0.1.6|malloc_buf-0.0.6|objc-foundation-0.1.1|objc_id-0.1.1)
        donor=objc-0.2.7/LICENSE.txt; want='license = "MIT"'; first='Copyright (c) Steven Sheldon'
        grep -qxF 'authors = ["Steven Sheldon"]' "$d/Cargo.toml" || { echo "zig-librsvg: $c $ver: authors are not Steven Sheldon" >&2; exit 1; } ;;
      *) echo "zig-librsvg: $c $ver has no licence file" >&2; exit 1 ;;
    esac
    grep -qxF "$want" "$d/Cargo.toml" || { echo "zig-librsvg: $c $ver: Cargo.toml has no '$want'" >&2; exit 1; }
    grep -qF "$first" "$vendor/$donor" || { echo "zig-librsvg: $donor has no '$first'" >&2; exit 1; }
    install -Dm644 "$vendor/$donor" "$out/${donor##*/}"; note="text from $donor (the crate ships none)"
  fi
  printf '%s\t%s\t%s\t%s\n' "$c" "$ver" "$l" "$note" >> _crates.list
  nc=$((nc + 1))
done < _crates.txt
[ "$nc" -gt 0 ] || { echo "zig-librsvg: cargo tree listed no crate" >&2; exit 1; }
install -Dm644 _crates.list "$lic/crates.txt"
echo "zig-librsvg: $nc crates' licence files in $lic/crates"
# nt <file> <first> <last> <text in first> <text in last>: lines
# first-last of a vendored file after a "==> file (lines a-b) <==" line;
# fails unless the two boundary lines hold the given texts
nt() {
  case "$(sed -n "${2}p" "$1")" in *"$4"*) ;; *) echo "zig-librsvg: $1:$2 does not hold '$4'" >&2; exit 1 ;; esac
  case "$(sed -n "${3}p" "$1")" in *"$5"*) ;; *) echo "zig-librsvg: $1:$3 does not hold '$5'" >&2; exit 1 ;; esac
  printf '==> %s (lines %s-%s) <==\n' "${1#"$vendor"/}" "$2" "$3"; sed -n "${2},${3}p" "$1"
}
mkdir -p _lic
nt "$vendor/color_quant-1.1.0/src/lib.rs" 31 49 'NeuQuant Neural-Net Quantization Algorithm' 'that this copyright notice remain intact.' > _lic/NeuQuant-NOTICE
nt "$vendor/dtoa-1.0.11/src/diyfp.rs" 9 27 'The C++ implementation preserved here in comments is licensed as follows:' '// the License.' > _lic/RapidJSON-NOTICE
nt "$vendor/futures-channel-0.3.34/src/mpsc/queue.rs" 1 26 'Copyright (c) 2010-2011 Dmitry Vyukov' ' */' > _lic/mpsc-queue-NOTICE
install -Dm644 _lic/NeuQuant-NOTICE "$lic/crates/color_quant-1.1.0/NeuQuant-NOTICE"
install -Dm644 _lic/RapidJSON-NOTICE "$lic/crates/dtoa-1.0.11/RapidJSON-NOTICE"
install -Dm644 _lic/mpsc-queue-NOTICE "$lic/crates/futures-channel-0.3.34/mpsc-queue-NOTICE"
install -Dm644 "$vendor/regex-syntax-0.8.12/src/unicode_tables/LICENSE-UNICODE" \
  "$lic/crates/regex-syntax-0.8.12/src-unicode_tables-LICENSE-UNICODE"
# Rust's standard library
rdoc="$sysroot/share/doc/rust"
install -Dm644 "$rdoc/COPYRIGHT-library.html" "$lic/rust-std-COPYRIGHT-library.html"
for f in "$rdoc"/licenses/*.txt; do install -Dm644 "$f" "$lic/rust-std-licenses/${f##*/}"; done
for f in Apache-2.0 MIT LLVM-exception; do
  [ -f "$lic/rust-std-licenses/$f.txt" ] || { echo "zig-librsvg: no $f.txt in $rdoc/licenses" >&2; exit 1; }
done
if [ -d rust-std ]; then
  for f in COPYRIGHT LICENSE-APACHE LICENSE-MIT; do install -Dm644 "rust-std/$f" "$lic/rust-std-$f"; done
fi
zig-toolchain provenance
