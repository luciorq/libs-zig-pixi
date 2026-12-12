#!/usr/bin/env bash
# jq's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-oniguruma from the host env (slice4 D138). Only libjq: libjq.a,
# jq.h, jv.h, libjq.pc and jq.pc (below); not the jq program, its man
# page or docs. jq's bundled decNumber (number literals kept as written)
# stays on, jq's default and as Rtools45 (its libjq.a has decNumber.o).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-jq: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-jq: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# oniguruma: configure checks oniguruma.h and -lonig itself (no pkg-config
# lookup), so the sub-prefix goes in CPPFLAGS/LDFLAGS as plain flags
# (--with-oniguruma=<dir> would put the absolute build path into the
# Makefile's onig_CFLAGS and onig_LDFLAGS). A missing one is replaced by
# the copy in modules/oniguruma with only a notice, so the check below
# fails the build instead (two copies of onig_* would clash with
# zig-oniguruma in one link). --disable-docs: no man page rebuild (no
# pipenv); --disable-maintainer-mode: the shipped lexer.c and parser.c,
# no flex or bison.
# pow10 on linux: configure's AC_CHECK_LIB([m], [pow10]) links against
# zig's glibc 2.17 stubs, which still have the symbol, but zig's glibc
# headers no longer declare it (removed in glibc 2.27), so builtin.c's
# call is an implicit declaration (an error). Answered "no": jq's pow10
# builtin is then absent as on Windows (libm.h leaves it out on WIN32)
# and with any glibc >= 2.27; exp10 does the same.
case "${target_platform}" in
  linux-*) mathcache="ac_cv_lib_m_pow10=no" ;;
  *) mathcache= ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --disable-docs --disable-maintainer-mode --disable-valgrind \
  --with-oniguruma=yes \
  CPPFLAGS="-I${z}/include -DONIG_STATIC" LDFLAGS="-L${z}/lib" ${mathcache}
# (automake's conditional: "#" comments out the bundled build's lines)
grep -F 'S["BUILD_ONIGURUMA_TRUE"]="#"' config.status >/dev/null \
  || { echo "zig-jq: configure builds modules/oniguruma" >&2; exit 1; }
grep -E '^LIBS = .*-lonig' Makefile >/dev/null \
  || { echo "zig-jq: -lonig not in LIBS:" >&2; grep -E '^LIBS =' Makefile >&2; exit 1; }
echo "zig-jq: configure LIBS: $(sed -n 's/^LIBS = //p' Makefile)"
# the generated sources libjq needs (BUILT_SOURCES: only `make all` and
# `make install` make them), then the library alone
make src/builtin.inc src/config_opts.inc src/version.h
make -j"${CPU_COUNT:-2}" libjq.la
# automake's per-part install targets: the archive, jq.h and jv.h, and
# libjq.pc; `make install` would build and install the jq program and its
# man page
make install-libLTLIBRARIES install-includeHEADERS install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-jq: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libjq.pc: upstream's has no private fields (libjq.la's dependencies,
# -lonig -lshlwapi, are left out). libjq.a needs oniguruma (Requires, so
# its -DONIG_STATIC comes along) and shlwapi (PathIsRelativeA in
# linker.c; Windows only), and -lpthread: configure's AX_PTHREAD put it
# in LIBS on every OS (linux and macOS: no -lm, D199) and
# libjq.a calls pthread_key_create, pthread_once, ... (winpthreads, which
# zig's MinGW libc provides; Rtools45's libjq.la lists -lpthread too, its
# jq.pc does not). Rtools45's libjq.pc has an empty Version:; this one
# says 1.7.1.
pcf="$z/lib/pkgconfig/libjq.pc"
grep -E '^Libs: -L\$\{libdir\} -ljq *$' "$pcf" >/dev/null && ! grep -E '^(Requires|Libs\.private)' "$pcf" >/dev/null \
  || { echo "zig-jq: unexpected libjq.pc:" >&2; cat "$pcf" >&2; exit 1; }
grep -E '^LIBS = -lonig -lpthread *$' _build/Makefile >/dev/null \
  || { echo "zig-jq: configure LIBS changed:" >&2; grep -E '^LIBS =' _build/Makefile >&2; exit 1; }
case "${target_platform}" in
  win-*) privlibs="-lshlwapi -lpthread" ;;
  *) privlibs="-lpthread" ;;
esac
printf 'Requires.private: oniguruma\nLibs.private: %s\n' "${privlibs}" >> "$pcf"
zig-toolchain close-pc "$pcf"
# jq.pc: the module name jqr (CRAN) asks pkg-config for on Windows
# (src/Makevars.win: PKG_CONFIG_NAME = jq). jq's build does not install
# it; Rtools45 has one from MXE (Libs: -ljq -lshlwapi, Requires:
# oniguruma). Here it is libjq.pc under that name, through Requires.
cat > "$z/lib/pkgconfig/jq.pc" <<PC
prefix=/zig-libs/$(basename "${ZIG_LIBS_PREFIX}")

Name: jq
Description: jq JSON processor library (libjq)
URL: https://jqlang.github.io/jq/
Version: ${PKG_VERSION}
Requires: libjq
PC
zig-toolchain close-pc "$z/lib/pkgconfig/jq.pc"
install -Dm644 COPYING "$z/licenses/jq/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
