#!/usr/bin/env bash
# Oniguruma's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104).
# Only the library, oniguruma.h, oniggnu.h and oniguruma.pc: not
# onig-config, the samples, tests or docs. No POSIX API (the default, as
# Rtools45: no onigposix.h).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-oniguruma: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-oniguruma: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure
make -j"${CPU_COUNT:-2}" -C src libonig.la
# automake's per-part install targets: the archive and the two headers
# (src/), oniguruma.pc (top level); `make install` would also install
# the onig-config script into bin/
make -C src install-libLTLIBRARIES install-includeHEADERS DESTDIR="${ZIG_LIBS_DESTDIR}"
make install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-oniguruma: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# oniguruma.pc: no Libs.private (libonig.a needs nothing beyond the C
# runtime). -DONIG_STATIC goes into Cflags: oniguruma.h declares every
# function __declspec(dllimport) on _WIN32 unless ONIG_STATIC is defined
# or the compiler is GNU C; zig cc and clang define __GNUC__, but a
# consumer compiled otherwise (clang-cl, MSVC) needs it, and Oniguruma's
# own CMake build exports it for a static library
# (INTERFACE_COMPILE_DEFINITIONS ONIG_STATIC). On linux and macOS the
# header never dllimports and ignores the define; it stays there too (one
# .pc shape on every OS).
pcf="$z/lib/pkgconfig/oniguruma.pc"
grep -E '^Cflags: -I\$\{includedir\} *$' "$pcf" >/dev/null \
  || { echo "zig-oniguruma: unexpected Cflags in oniguruma.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E 's/^Cflags: .*$/Cflags: -I${includedir} -DONIG_STATIC/' "$pcf"
zig-toolchain close-pc "$pcf"
install -Dm644 COPYING "$z/licenses/oniguruma/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
