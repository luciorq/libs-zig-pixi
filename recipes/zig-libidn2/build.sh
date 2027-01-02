#!/usr/bin/env bash
# GNU libidn2's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libunistring and zig-libiconv from the host env (slice3 D130). Only
# the library, idn2.h and libidn2.pc: not the idn2 program (src/), the
# examples, translations (po/) or docs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libidn2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libidn2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# libunistring and iconv: configure's gl_LIBUNISTRING and AM_ICONV link
# -lunistring and -liconv themselves (no pkg-config lookup), so the
# sub-prefix goes in CPPFLAGS/LDFLAGS as plain flags (--with-*-prefix=<dir>
# would put the absolute build path into libidn2.pc). A libunistring that
# is not found is replaced by the copy in unistring/ (gnulib modules) with
# no error, so the check below fails the build instead: two copies of the
# same u8_* symbols would clash with zig-libunistring in one link.
# --disable-nls: no libintl in the sub-prefix; --disable-doc: no
# man/info pages.
# Two renames: with an external libunistring, unistring/ still compiles
# the gnulib modules an installed (shared) libunistring does not export,
# into libidn2.a. Two of them define names the static closure already
# has: _UC_CATEGORY_NONE (zig-libunistring's libunistring.a exports every
# public symbol, this one too) and locale_charset (zig-libiconv's
# libiconv.a), so pkgtest --unique-c-symbols (DESIGN 6.5) finds each
# twice. libidn2's copies take their own names; the others (c_isalnum,
# mem_iconveh, ...) are private, prefixed names in libunistring.a.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --disable-nls --disable-doc \
  CPPFLAGS="-I${z}/include -D_UC_CATEGORY_NONE=libidn2__UC_CATEGORY_NONE -Dlocale_charset=libidn2_locale_charset" \
  LDFLAGS="-L${z}/lib"
# On linux and macOS configure's library search adds -L<sub-prefix>/lib
# before each library (on Windows it does not); only that directory may
# appear, and libidn2.pc's Libs.private is replaced below anyway.
nol() { sed -E "s|-L${z}/lib( \|\$)||g"; }
grep -E '^HAVE_LIBUNISTRING = yes$' Makefile >/dev/null \
  && grep -E '^LTLIBUNISTRING = ' Makefile | nol | grep -E '^LTLIBUNISTRING = -lunistring( -liconv)? *$' >/dev/null \
  || { echo "zig-libidn2: libunistring not found, configure would use its own copy:" >&2; grep -E '^(LTLIBUNISTRING|HAVE_LIBUNISTRING)' Makefile >&2; exit 1; }
# gl/ (gnulib) and unistring/ (empty with an external libunistring) are
# lib/'s prerequisites
make -j"${CPU_COUNT:-2}" -C gl
make -j"${CPU_COUNT:-2}" -C unistring
make -j"${CPU_COUNT:-2}" -C lib
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation)
make -C lib install DESTDIR="${ZIG_LIBS_DESTDIR}"
make install-pkgconfigDATA DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# the renames above: no _UC_CATEGORY_NONE or locale_charset in libidn2.a
dup=$(llvm-nm -g --defined-only "$z/lib/libidn2.a" | awk '$NF == "_UC_CATEGORY_NONE" || $NF == "locale_charset" {print $NF}')
[ -z "$dup" ] || { echo "zig-libidn2: not renamed: ${dup}" >&2; exit 1; }

# No gnulib progname.o or version-etc.o in libidn2.a (slice13 D437,
# D440): lib/Makefile.am links all of ../gl/libgnu.la into the
# library (libidn2_la_LIBADD += ../gl/libgnu.la), so progname.o
# (gl/progname.c, GPL-3.0-or-later) and version-etc.o (gl/version-etc.c,
# LGPL-3.0-or-later) are members, though only the idn2 program (src/,
# not built) calls them.
# Every other libgnu_la-*.o (and stat-w32.o on Windows) is
# LGPL-2.1-or-later, as are the libunistring_la-*.o. The two members are
# deleted with the archiver that wrote them (zig-toolchain's $AR), after
# collecting the names they define (set_program_name, program_name,
# version_etc*, emit_bug_reporting_address, and on Windows a
# .refptr.version_etc_copyright); none of those names may be left
# undefined in the archive, and the package test links the smoke against
# it.
a="$z/lib/libidn2.a"
gpl="libgnu_la-progname.o libgnu_la-version-etc.o"
members=$("${AR}" t "$a")
for m in $gpl; do
  grep -qxF "$m" <<<"$members" || { echo "zig-libidn2: no $m in libidn2.a" >&2; exit 1; }
done
defs=$(llvm-nm -A -g --defined-only "$a" | awk '$1 ~ /:libgnu_la-(progname|version-etc)\.o:$/ {print $NF}' | sort -u)
echo "zig-libidn2: names defined by ${gpl}:" ${defs}
grep -qxE '_?set_program_name' <<<"$defs" && grep -qxE '_?version_etc' <<<"$defs" \
  || { echo "zig-libidn2: unexpected names defined by ${gpl}: ${defs}" >&2; exit 1; }
"${AR}" d "$a" $gpl
! "${AR}" t "$a" | grep -xF -e libgnu_la-progname.o -e libgnu_la-version-etc.o \
  || { echo "zig-libidn2: ${gpl} still in libidn2.a" >&2; exit 1; }
left=$(llvm-nm -u "$a" | awk '{print $NF}' | grep -xF "$defs" || true)
[ -z "$left" ] || { echo "zig-libidn2: libidn2.a still refers to:" ${left} >&2; exit 1; }

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libidn2: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libidn2.pc: Libs.private is "@LTLIBICONV@ @LTLIBUNISTRING@" (-liconv
# -lunistring -liconv: configure links libunistring together with libiconv);
# it becomes Requires.private libunistring, whose .pc requires iconv, so
# the closure comes from the .pc files in dependency order. close-pc folds
# the private fields into the public ones.
pcf="$z/lib/pkgconfig/libidn2.pc"
grep -E '^Libs\.private:' "$pcf" | nol | grep -E '^Libs\.private:( +-l(iconv|unistring))+ *$' >/dev/null \
  || { echo "zig-libidn2: unexpected Libs.private in libidn2.pc:" >&2; cat "$pcf" >&2; exit 1; }
sed -i -E 's/^Libs\.private:.*$/Requires.private: libunistring/' "$pcf"
zig-toolchain close-pc "$pcf"
# COPYING (GPL-3.0, slice13 D437): the LGPL-3.0 option is a set of
# additional permissions on the GPL-3.0, so its text goes with
# COPYING.LESSERv3
for f in COPYING COPYING.LESSERv3 COPYINGv2 COPYING.unicode; do
  install -Dm644 "$f" "$z/licenses/libidn2/$f"
done
# Unicode License V3 (slice13 D437, D441): lib/data.c and
# lib/tr46map_data.c, generated by gendata.c and gentr46map.c from the
# Unicode 15.1.0 files lib/Idna2008.txt, lib/IdnaMappingTable.txt and
# lib/DerivedNormalizationProps.txt (whose headers point only to
# https://www.unicode.org/terms_of_use.html), are compiled into
# libidn2.a. COPYING.unicode is the 2016 Terms of Use with the older
# "Unicode Data Files and Software License"; the tarball holds no Unicode
# License V3 text. The recipe's unicode-LICENSE-v3.txt is the "UNICODE
# LICENSE V3" section of ICU 78.3's LICENSE (lines 1-41, verbatim except the copyright sign, written (c) as the repo's
# text is ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/libidn2/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
