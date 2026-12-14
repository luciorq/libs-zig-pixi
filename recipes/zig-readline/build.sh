#!/usr/bin/env bash
# GNU readline's own autotools configure + make (D1), static only (D3),
# into the sub-prefix (D2), through `zig-toolchain configure` (slice2
# D104), on zig-ncurses' ncursesw for the termcap functions. The
# libraries, headers and .pc files only: no examples, docs or info pages.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-readline: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-readline: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"

# --with-curses and bash_cv_termcap_lib=libncursesw: the termcap functions
# come from zig-ncurses' libncursesw.a (TERMCAP_LIB=-lncursesw, so
# readline.pc's Requires.private names ncursesw). configure's own probe
# tries -ltermcap and -ltinfo first and would find nothing else here.
# CPPFLAGS: ncurses' headers (termcap.h, term.h) sit in include/ncursesw;
# -DNCURSES_STATIC as ncursesw.pc has it (Windows: without it termcap.h
# declares tgetent ... __declspec(dllimport), and libreadline.a would
# reference __imp_tgetent; elsewhere the macro does nothing).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" \
CPPFLAGS="-DNCURSES_STATIC -I${z}/include/ncursesw -I${z}/include" \
LDFLAGS="-L${z}/lib" \
  zig-toolchain configure ../configure \
  --disable-shared --enable-static --with-curses \
  --disable-install-examples \
  bash_cv_termcap_lib=libncursesw
make -j"${CPU_COUNT:-2}" static
make install-static DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

rm -f "$z"/lib/*.la
# install-static also installs the docs and info pages (share/)
rm -rf "$z/share" "$z/bin"
[ -z "$(find "$z/lib" -maxdepth 1 \( -name '*.so*' -o -name '*.dylib' -o -name '*.dll*' \))" ] \
  || { echo "zig-readline: unexpected shared library in $z/lib" >&2; exit 1; }

for m in readline history; do
  zig-toolchain close-pc "$z/lib/pkgconfig/$m.pc"
done
install -Dm644 COPYING "$z/licenses/readline/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
