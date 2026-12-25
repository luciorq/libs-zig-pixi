#!/usr/bin/env bash
# gen-unix.sh: makes pregen/<dir>/H5Tinit.c for a linux or macOS target by
# running HDF5 1.12's own H5detect (1.12.1 and 1.12.3 write the same
# file but for its header comment), built with zig. Not part of the
# recipe build (build.sh only copies the result); run by hand on a
# linux-64 machine, once per target, and the output committed.
#
#   gen-unix.sh <hdf5 source dir> <run pubconf dir> <target pubconf dir> <dir> <out>
#
# <dir> is the target's sub-prefix directory (x86_64-linux-gnu,
# aarch64-linux-gnu, x86_64-macos, aarch64-macos); the pubconf dirs hold
# the H5pubconf.h of a configured build (the recipe's CMake configure,
# _build/src/) for the linux target of the same arch ("run") and for the
# target itself (the same dir for a linux target). QEMU_AARCH64 and
# AARCH64_SYSROOT: qemu-user for aarch64 and an aarch64 glibc sysroot
# (conda-forge qemu-execve-aarch64 and sysroot_linux-aarch64 2.17), for an
# aarch64 target only. ZIG: the zig to build with (default zig).
#
# H5detect runs on linux of the target's arch: natively on x86_64, under
# qemu-user on aarch64. A macOS target has the same C type layout as linux
# of its arch except where its H5pubconf.h says another size (checked
# here: any other difference stops the script): int_fast16_t and
# int_fast32_t (and unsigned) are 2 and 4 bytes on macOS, 8 on glibc, and
# on arm64 macOS long double is double. Those H5_SIZEOF_* values are set
# to the target's, the fast types are mapped to the exact-width types of
# the target's size (macOS's own typedefs), and a long double of double's
# size takes H5detect's own branch for that case (DETECT_F(double,
# LDOUBLE), what H5detect does on the target). H5detect then measures
# these types on the run machine as it would on the target. build.sh
# checks every layout value of the result against zig's target compiler
# (h5tinit-asserts.awk).
#
# No user or host name in the output: H5_HAVE_GETPWUID and
# H5_HAVE_GETHOSTNAME are undefined for H5detect (its header then has the
# date only, as the Windows files).
set -euo pipefail
export LC_ALL=C
[ $# -eq 5 ] || { sed -n '5,9p' "$0" >&2; exit 2; }
src=$1 runconf=$2 tconf=$3 dir=$4 out=$5
zig=${ZIG:-zig}
case "$dir" in
  x86_64-linux-gnu) run=x86_64-linux-gnu.2.17 target=$run ;;
  aarch64-linux-gnu) run=aarch64-linux-gnu.2.17 target=$run ;;
  x86_64-macos) run=x86_64-linux-gnu.2.17 target=x86_64-macos.13.0 ;;
  aarch64-macos) run=aarch64-linux-gnu.2.17 target=aarch64-macos.13.0 ;;
  *) echo "gen-unix: unknown dir $dir" >&2; exit 2 ;;
esac
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# the H5_SIZEOF_* values H5detect reads, as each compiler sees them
# (macOS's H5pubconf.h sets some under #if __LP64__ / __aarch64__)
grep -o 'H5_SIZEOF_[A-Z0-9_]*' "$src/src/H5detect.c" | sort -u > "$tmp/read.names"
sizes() { # <pubconf dir> <zig target>
  printf '#include "H5pubconf.h"\n' | "$zig" cc -target "$2" -E -dM -I "$1" -x c - \
    | sed -n 's/^#define \(H5_SIZEOF_[A-Z0-9_]*\) \([0-9]*\)$/\1 \2/p' | grep -wFf "$tmp/read.names" | sort
}
sizes "$runconf" "$run" > "$tmp/run.sizes"
sizes "$tconf" "$target" > "$tmp/target.sizes"
echo "gen-unix: $(wc -l < "$tmp/read.names") H5_SIZEOF_* names read by H5detect, $(wc -l < "$tmp/target.sizes") set for $target"
[ -s "$tmp/run.sizes" ] && [ -s "$tmp/target.sizes" ] || { echo "gen-unix: no H5_SIZEOF_* lines" >&2; exit 1; }
dbl=$(sed -n 's/^H5_SIZEOF_DOUBLE //p' "$tmp/target.sizes")

{
  echo '/* gen-unix.sh: the run machine'"'"'s H5pubconf.h with the target'"'"'s sizes */'
  echo '#include <stdint.h>'
  echo '#include "H5pubconf.h"'
  echo '#undef H5_HAVE_GETPWUID'
  echo '#undef H5_HAVE_GETHOSTNAME'
} > "$tmp/ovr.h"
join -a1 -a2 -e MISSING -o 0,1.2,2.2 "$tmp/run.sizes" "$tmp/target.sizes" | while read -r name rv tv; do
  [ "$rv" = "$tv" ] && continue
  echo "gen-unix: $name: run $rv, target $tv"
  case "$name" in
    H5_SIZEOF_INT_FAST16_T|H5_SIZEOF_INT_FAST32_T|H5_SIZEOF_UINT_FAST16_T|H5_SIZEOF_UINT_FAST32_T)
      t=$(echo "$name" | sed 's/^H5_SIZEOF_//; s/_T$//' | tr A-Z a-z)_t
      e=$(echo "$t" | sed 's/_fast[0-9]*_t$//')$((8 * tv))_t
      printf '#undef %s\n#define %s %s\n#define %s %s\n' "$name" "$name" "$tv" "$t" "$e" >> "$tmp/ovr.h" ;;
    H5_SIZEOF_LONG_DOUBLE)
      [ "$tv" = "$dbl" ] || { echo "gen-unix: long double of $tv bytes is not double's" >&2; exit 1; }
      printf '#undef %s\n#define %s %s\n' "$name" "$name" "$tv" >> "$tmp/ovr.h" ;;
    *) echo "gen-unix: $name differs; not supported" >&2; exit 1 ;;
  esac
done
echo "gen-unix: overrides:"; cat "$tmp/ovr.h"

# H5detect as HDF5's CMake builds it on linux (HDF_EXTRA_C_FLAGS), without
# optimization (every value goes through memory) and without zig's
# default -O0 UBSan (H5detect's alignment test stores to misaligned
# addresses on purpose; zig-toolchain's wrappers turn it off too)
cp "$runconf/H5pubconf.h" "$tmp/H5pubconf.h"
"$zig" cc -target "$run" -O0 -g0 -fno-sanitize=all -D_POSIX_C_SOURCE=200809L -D_GNU_SOURCE \
  -include "$tmp/ovr.h" -I "$tmp" -I "$src/src" \
  "$src/src/H5detect.c" -o "$tmp/H5detect" -lm
case "$run" in
  x86_64-*) (cd "$tmp" && ./H5detect H5Tinit.c) ;;
  aarch64-*)
    : "${QEMU_AARCH64:?set QEMU_AARCH64 (qemu-user for aarch64)}" "${AARCH64_SYSROOT:?set AARCH64_SYSROOT}"
    (cd "$tmp" && "$QEMU_AARCH64" -L "$AARCH64_SYSROOT" ./H5detect H5Tinit.c) ;;
esac
mkdir -p "$(dirname "$out")"
cp "$tmp/H5Tinit.c" "$out"
echo "gen-unix: wrote $out ($(grep -c 'H5I_register' "$out") native types)"
