#!/usr/bin/env bash
# Rasqal's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-raptor2 and zig-gmp (and zig-libgnurx on Windows) from the host env
# (REDLAND-D4, D5). Only librasqal.a, rasqal.h and the recipe's
# rasqal.pc: not roqet, rasqal-config, the man pages or the gtk-doc pages.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-rasqal: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-rasqal: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# RASQAL_STATIC on Windows: rasqal.h marks every function dllexport
# while the library builds (RASQAL_INTERNAL) and dllimport for its users
# unless it is defined; linux and macOS ignore it. rasqal.pc carries it
# for consumers there (raptor2.pc's Cflags give RAPTOR_STATIC).
# regex (REDLAND-D4): configure's POSIX check compiles <regex.h> and links
# regcomp with nothing added; MinGW has neither, zig-libgnurx has both
# (-lregex), so on Windows LIBS names it for the check and the build.
case "${target_platform}" in
  win-*) static=-DRASQAL_STATIC; regexlibs=(LIBS=-lregex); req="raptor2 gmp regex" ;;
  *) static=; regexlibs=(); req="raptor2 gmp" ;;
esac
# CPPFLAGS/LDFLAGS: the sub-prefix as plain flags (as zig-unixodbc does),
# so that configure's header and link checks find zig-gmp's gmp.h and
# -lgmp (Rasqal asks no pkg-config for GMP) and, on Windows,
# zig-libgnurx's regex.h and -lregex. raptor2 comes through pkg-config.
# --with-regex-library=posix --disable-pcre: POSIX regex (REDLAND-D4; no
# PCRE 1 package, and 0.9.33 knows no PCRE2). --with-decimal=gmp:
# xsd:decimal with GMP, as Rtools45's librasqal.a (REDLAND-D5).
# --with-uuid-library=internal, --with-digest-library=internal and
# --with-libgcrypt-config=no: Rasqal's own UUID and MD5/SHA code on every
# target, and no search of PATH for the build machine's uuid-config or
# libgcrypt-config. --disable-xml2: 0.9.33 compiles no libxml2 code.
mkdir -p _build && cd _build
CFLAGS="-O2 ${static:+${static} }${CFLAGS}" zig-toolchain configure ../configure \
  --with-regex-library=posix --disable-pcre \
  --with-decimal=gmp \
  --with-uuid-library=internal --with-digest-library=internal --with-libgcrypt-config=no \
  --disable-xml2 --disable-gtk-doc \
  CPPFLAGS="-I${z}/include" LDFLAGS="-L${z}/lib" "${regexlibs[@]}"
grep -E '#define (RASQAL_REGEX_[A-Z0-9]+|RASQAL_DECIMAL_[A-Z]+|RASQAL_UUID_[A-Z]+|RASQAL_DIGEST_[A-Z]+|RANDOM_ALGO_[A-Z_]+|HAVE_TIMEGM|HAVE_GETTIMEOFDAY|RASQAL_QUERY_[A-Z]+) ' src/rasqal_config.h || true
# what this package promises (REDLAND-D4, D5)
for d in RASQAL_REGEX_POSIX RASQAL_DECIMAL_GMP RASQAL_UUID_INTERNAL RASQAL_DIGEST_INTERNAL RANDOM_ALGO_MTWIST RASQAL_QUERY_SPARQL; do
  grep -E "^#define ${d} 1$" src/rasqal_config.h >/dev/null \
    || { echo "zig-rasqal: configure did not enable ${d} (see config.log)" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}" -C src librasqal.la
# automake's per-part install targets: the archive and rasqal.h
# (include/rasqal/); `make install` would also build and install roqet,
# rasqal-config, rasqal.pc (below), the man pages and the gtk-doc pages
make -C src install-libLTLIBRARIES install-nodist_pkgincludeHEADERS DESTDIR="${ZIG_LIBS_DESTDIR}"
up_pc=$(cat rasqal.pc)
cd ..
echo "zig-rasqal: upstream rasqal.pc:"; printf '%s\n' "$up_pc"

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard). The recipe test checks that this
# package has neither bin/ nor share/ files.
rm -f "$z"/lib/librasqal.la "$z"/lib/librasqal.so* "$z"/lib/librasqal*.dylib

# rasqal.pc, written here: upstream's Libs.private is configure's LIBS,
# PKGCONFIG_LIBS and RASQAL_EXTERNAL_LIBS: -lgmp, -lregex on Windows and
# raptor2.pc's pkg-config --libs with the host sub-prefix as absolute -L
# paths. raptor2, gmp (zig-gmp's gmp.pc) and, on Windows, regex
# (zig-libgnurx's regex.pc) go into Requires instead. Each word of
# upstream's Libs.private must be a word of their closure or a system
# library, which stays in Libs.
closure=" $(pkg-config --libs ${req}) "
sys=""
for w in $(printf '%s\n' "$up_pc" | sed -n -E 's/^Libs\.private: *//p'); do
  case "$closure" in *" $w "*) continue ;; esac
  case "$w" in
    -lm) case " $sys " in *" $w "*) ;; *) sys="${sys} $w" ;; esac ;;
    *) echo "zig-rasqal: upstream rasqal.pc names '$w', which ${req}'s closure lacks" >&2; exit 1 ;;
  esac
done
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/rasqal.pc" <<PC
prefix=/zig-libs/$(basename "$z")
exec_prefix=\${prefix}
libdir=\${prefix}/lib
includedir=\${prefix}/include/rasqal

have_raptor2_api=1

Name: Rasqal RDF Query Library
Description: Rasqal RDF Query parsing and execution library
URL: https://librdf.org/rasqal/
Version: ${PKG_VERSION}
Requires: ${req}
Libs: -L\${libdir} -lrasqal${sys}
Cflags: -I\${includedir}${static:+ ${static}}
PC
zig-toolchain close-pc "$pc/rasqal.pc"
echo "zig-rasqal: rasqal.pc:"; cat "$pc/rasqal.pc"
for f in LICENSE.txt COPYING.LIB COPYING LICENSE-2.0.txt NOTICE; do
  install -Dm644 "$f" "$z/licenses/rasqal/$f"
done
# libmtwist (in librasqal.a) has no licence file: its mt.c header, the
# Unlicense text, up to the end of the comment; written to the source
# root as well, where about.license_file takes it for info/licenses
awk '{ print } /\*\// { exit }' libmtwist/mt.c > libmtwist-mt.c-header.txt
grep -q 'unlicense.org' libmtwist-mt.c-header.txt \
  || { echo "zig-rasqal: libmtwist/mt.c's header is not the Unlicense" >&2; exit 1; }
install -Dm644 libmtwist-mt.c-header.txt "$z/licenses/rasqal/libmtwist-mt.c-header.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
