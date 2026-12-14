#!/usr/bin/env bash
# poppler-data's own CMake install (D1; no compiler: project NONE) into the
# sub-prefix (D2): share/poppler/{cMap,cidToUnicode,nameToUnicode,unicodeMap}
# and poppler-data.pc, moved to lib/pkgconfig and made relocatable.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version (nothing is
# compiled here; the check keeps the CI which-zig line for every package)
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-poppler-data: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-poppler-data: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
cmake -S . -B _build ${CMAKE_ARGS}
cmake --install _build

# upstream installs the .pc into share/pkgconfig (datadir); the sub-prefix's
# consumers (pkgtest, r-zig's PKG_CONFIG_PATH) read lib/pkgconfig
pcf="$z/lib/pkgconfig/poppler-data.pc"
mkdir -p "$z/lib/pkgconfig"
mv "$z/share/pkgconfig/poppler-data.pc" "$pcf"
rmdir "$z/share/pkgconfig"

# poppler-data.pc.in has no prefix= line (poppler_datadir=@pkgdatadir@, an
# absolute path, and Cflags -DPOPPLER_DATADIR=@pkgdatadir@): check what
# CMake wrote, then add prefix= so close-pc makes it relocatable as
# Rtools45's (prefix=..., poppler_datadir=${prefix}/share/poppler); no Libs
grep -Fx "poppler_datadir=$z/share/poppler" "$pcf" >/dev/null \
  && grep -Fx "Cflags: -DPOPPLER_DATADIR=$z/share/poppler" "$pcf" >/dev/null \
  && ! grep -E '^(prefix=|Libs|Requires)' "$pcf" >/dev/null \
  || { echo "zig-poppler-data: unexpected poppler-data.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i "1i prefix=$z" "$pcf"
zig-toolchain close-pc "$pcf"

for d in cMap cidToUnicode nameToUnicode unicodeMap; do
  [ -d "$z/share/poppler/$d" ] || { echo "zig-poppler-data: no share/poppler/$d" >&2; exit 1; }
done
# COPYING says which licence covers which files; COPYING.gpl3, which it
# names, is not in the tarball (the GPL part is GPL-2.0 or GPL-3.0)
install -Dm644 -t "$z/licenses/poppler-data" COPYING COPYING.adobe COPYING.gpl2

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
