#!/usr/bin/env bash
# Raptor's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libxml2, zig-libxslt and zig-libcurl from the host env (REDLAND-D1).
# Only libraptor2.a, its two headers and the recipe's raptor2.pc: not
# rapper, the man pages or the gtk-doc pages.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-raptor2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-raptor2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# RAPTOR_STATIC on Windows: raptor2.h marks every function
# dllexport while the library builds (RAPTOR_INTERNAL) and dllimport for
# its users unless it is defined; linux and macOS ignore it. raptor2.pc
# carries it for consumers there (CRAN redland's Makevars.ucrt also
# passes it).
case "${target_platform}" in
  win-*) static=-DRAPTOR_STATIC ;;
  *) static= ;;
esac
# libxml2, libxslt and libcurl through pkg-config (the build env's
# pkgconf, PKG_CONFIG_LIBDIR the host sub-prefix): --with-*-config=no
# keeps configure from searching PATH for xml2-config, xslt-config and
# curl-config (none is in the build env; a build machine's would describe
# the build machine). configure's libcurl check through pkg-config needs
# patch 0005. --with-www=curl: libcurl is the WWW layer (Rtools45's
# build has it, REDLAND-D1). --with-yajl=no: no JSON parser (no YAJL
# package; the JSON serializer needs none), and no search of /usr,
# /usr/local or /opt/local for one. ICU's icu-uc.pc is not in the host
# env, so the RDF/XML parser's NFC check is off (REDLAND-D3). The parsers
# and serializers are configure's defaults: every one whose library is
# there.
mkdir -p _build && cd _build
CFLAGS="-O2 ${static:+${static} }${CFLAGS}" zig-toolchain configure ../configure \
  --with-xml2-config=no --with-xslt-config=no --with-curl-config=no \
  --with-www=curl --with-yajl=no --disable-gtk-doc
grep -E '#define (RAPTOR_WWW_[A-Z]+|RAPTOR_XML_[A-Z]+|RAPTOR_PARSER_[A-Z_0-9]+|RAPTOR_SERIALIZER_[A-Z_0-9]+|RAPTOR_ICU_NFC|HAVE_QSORT_R|HAVE_QSORT_S|HAVE_RAPTOR_PARSE_DATE) ' src/raptor_config.h || true
# what this package promises (REDLAND-D1, D3): libxml2's parser, libcurl
# as the WWW layer, the GRDDL parser (libxslt), no ICU, no JSON parser
for d in RAPTOR_XML_LIBXML RAPTOR_WWW_LIBCURL RAPTOR_PARSER_GRDDL RAPTOR_PARSER_RDFA RAPTOR_PARSER_TURTLE RAPTOR_SERIALIZER_JSON; do
  grep -E "^#define ${d} 1$" src/raptor_config.h >/dev/null \
    || { echo "zig-raptor2: configure did not enable ${d} (see config.log)" >&2; exit 1; }
done
for d in RAPTOR_ICU_NFC RAPTOR_PARSER_JSON; do
  ! grep -E "^#define ${d} " src/raptor_config.h >/dev/null \
    || { echo "zig-raptor2: configure enabled ${d}" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}" -C src libraptor2.la
# automake's per-part install targets: the archive and the two headers
# (include/raptor2/raptor2.h, raptor.h); `make install` would also build
# and install rapper, raptor2.pc (below), the man pages and the gtk-doc
# pages
make -C src install-libLTLIBRARIES install-pkgincludeHEADERS install-nodist_pkgincludeHEADERS DESTDIR="${ZIG_LIBS_DESTDIR}"
up_pc=$(cat raptor2.pc)
cd ..
echo "zig-raptor2: upstream raptor2.pc:"; printf '%s\n' "$up_pc"

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard). The recipe test checks that this
# package has neither bin/ nor share/ files (the host env's zig-libcurl
# has bin/curl-config in the same sub-prefix on linux and macOS).
rm -f "$z"/lib/libraptor2.la "$z"/lib/libraptor2.so* "$z"/lib/libraptor2*.dylib

# raptor2.pc, written here: upstream's Libs.private is configure's
# RAPTOR_LDFLAGS, the pkg-config --libs of libcurl, libxml-2.0 and libxslt
# with the host sub-prefix as absolute -L paths (and its Requires is
# empty: configure tests `libcurl_source`, not `$libcurl_source`), so the
# three modules go into Requires instead. Each word of upstream's
# Libs.private must be a word of their closure.
req="libxml-2.0 libxslt libcurl"
closure=" $(pkg-config --libs ${req}) "
for w in $(printf '%s\n' "$up_pc" | sed -n -E 's/^Libs\.private: *//p'); do
  case "$closure" in
    *" $w "*) ;;
    *) echo "zig-raptor2: upstream raptor2.pc names '$w', which ${req}'s closure lacks" >&2; exit 1 ;;
  esac
done
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/raptor2.pc" <<PC
prefix=/zig-libs/$(basename "$z")
exec_prefix=\${prefix}
libdir=\${prefix}/lib
includedir=\${prefix}/include/raptor2

Name: Raptor RDF Syntax Library
Description: RDF Syntax Library
URL: https://librdf.org/raptor/
Version: ${PKG_VERSION}
Requires: ${req}
Libs: -L\${libdir} -lraptor2
Cflags: -I\${includedir}${static:+ ${static}}
PC
zig-toolchain close-pc "$pc/raptor2.pc"
echo "zig-raptor2: raptor2.pc:"; cat "$pc/raptor2.pc"
for f in LICENSE.txt COPYING.LIB COPYING LICENSE-2.0.txt NOTICE; do
  install -Dm644 "$f" "$z/licenses/raptor2/$f"
done
# the bundled librdfa (Digital Bazaar, Inc.; the RDFa parser, its ten
# objects in libraptor2.a): the same three licences as raptor, whose
# texts are shipped above, but its copyright line and licence statement
# exist only in its file headers (LICENSE.txt and NOTICE name neither).
# context.c lines 2-18 (the widest year range of librdfa's files); the
# build fails if the lines are not those. Written to the source root as
# well, where about.license_file takes it for info/licenses.
f=librdfa/context.c
sed -n 2p "$f" | grep -qF 'Copyright 2008-2012 Digital Bazaar, Inc.' \
  && sed -n 18p "$f" | grep -qF 'information regarding the details of each license.' \
  || { echo "zig-raptor2: $f lines 2-18 are not the expected librdfa notice" >&2; exit 1; }
sed -n '2,18p' "$f" > librdfa-LICENSE
install -Dm644 librdfa-LICENSE "$z/licenses/raptor2/librdfa-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
