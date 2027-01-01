#!/usr/bin/env bash
# libapparmor's own autotools build (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104). The
# release is a git archive without configure: upstream's autogen.sh
# (aclocal, autoconf, libtoolize, automake; SMALL-D7) makes it first.
# Only the library, its headers and libapparmor.pc; no bindings, man
# pages or test programs.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libapparmor: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libapparmor: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
cd libraries/libapparmor
sh ./autogen.sh
# configure.ac reads the version from ../../common/Version (5.0.2)
grep -q "^PACKAGE_VERSION='${PKG_VERSION}'$" configure \
  || { echo "zig-libapparmor: configure's version is not ${PKG_VERSION}" >&2; grep -m1 "^PACKAGE_VERSION=" configure >&2; exit 1; }
# --disable-man-pages: no pod2man or podchecker; no Python, Perl or Ruby
# bindings (swig). grammar.y and scanner.l go through bison and flex from
# the build env (AC_PROG_YACC, AM_PROG_LEX). reallocarray is glibc 2.26,
# above the 2.17 floor: configure's link test fails for the target and
# private.c compiles its own (SMALL-F6), realloc(ptr, nmemb * size) with
# no overflow check. As a plain global name it would take the place of
# the C library's checked reallocarray for every other object of a
# consumer's link, so it takes the library's internal prefix (_aa_, as
# _aa_asprintf), as zig-libgcrypt renames its stpcpy (SMALL-D14; checked
# with llvm-nm below).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS:-}" zig-toolchain configure ../configure \
  CPPFLAGS="-Dreallocarray=_aa_reallocarray" \
  --disable-man-pages --without-python --without-perl --without-ruby
# no config.h: configure's answers are -D words in the Makefiles' DEFS
defs=$(grep '^DEFS = ' src/Makefile)
case " $defs " in *" -DHAVE_REALLOCARRAY=1 "*)
  echo "zig-libapparmor: configure found reallocarray (glibc 2.26) for a 2.17 target" >&2; exit 1 ;; esac
case " $defs " in *" -DHAVE_SECURE_GETENV=1 "*) ;; *)
  echo "zig-libapparmor: no secure_getenv (glibc 2.17) found: $defs" >&2; exit 1 ;; esac
# the library and the headers only: src/ (libapparmor.la, libapparmor.pc)
# and include/ (sys/apparmor.h, sys/apparmor_private.h,
# aalogparse/aalogparse.h); not doc/, swig/ or testsuite/ (a test program)
# af_protos.h (the protocol names of the log parser) first, with -x c:
# upstream's rule preprocesses stdin (`$(CC) $(CPPFLAGS) -E -dD -`), and
# zig cc hands a stdin input without -x straight to clang, which rejects
# zig's -target x86_64-linux-gnu.2.17 and -mcpu=baseline; the pipe ends
# in sed, so make would go on with an empty file (SMALL-F9). CPPFLAGS is
# this make's only (the rule's own variable).
make -C src af_protos.h CPPFLAGS="-x c"
n=$(grep -c '^AA_GEN_PROTO_ENT(IPPROTO_' src/af_protos.h || true)
[ "$n" -ge 20 ] || { echo "zig-libapparmor: af_protos.h has $n protocols" >&2; cat src/af_protos.h >&2; exit 1; }
make -C src -j"${CPU_COUNT:-2}"
make -C src install DESTDIR="${ZIG_LIBS_DESTDIR}"
make -C include install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ../../..

# no C library name defined in the archive (the rename above)
syms=$(llvm-nm -g --defined-only "$z/lib/libapparmor.a" | awk 'NF >= 3 {print $NF}' | sort -u)
case " $(echo $syms) " in *" reallocarray "*)
  echo "zig-libapparmor: the archive defines reallocarray" >&2; exit 1 ;; esac
case " $(echo $syms) " in *" _aa_reallocarray "*) ;; *)
  echo "zig-libapparmor: no _aa_reallocarray in the archive; drop the rename" >&2; exit 1 ;; esac

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so removal is a guard)
rm -f "$z"/lib/*.la "$z"/lib/*.so*
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libapparmor: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libapparmor.pc: Libs -lapparmor only. kernel.c calls pthread_once,
# which glibc 2.17 has in libpthread (the shared library links -pthread,
# src/Makefile.am): -lpthread for a static consumer.
pc="$z/lib/pkgconfig/libapparmor.pc"
grep -q '^Libs: -L${libdir} -lapparmor$' "$pc" || { echo "zig-libapparmor: unexpected Libs in libapparmor.pc" >&2; cat "$pc" >&2; exit 1; }
zig-toolchain close-pc --libs "-lpthread" "$pc"
# libapparmor is LGPL-2.1 (COPYING.LGPL); kernel_interface.c carries a
# GPL-2.0 header (the tree's LICENSE, SMALL-F7)
install -Dm644 libraries/libapparmor/COPYING.LGPL "$z/licenses/libapparmor/COPYING.LGPL"
install -Dm644 LICENSE "$z/licenses/libapparmor/LICENSE"
# PMurHash.c (libapparmor_la_SOURCES; features.c hashes with it) is
# third-party code, MurmurHash3 by Austin Appleby in Shane Day's
# implementation, dedicated to the public domain in its header only
# (PMurHash.h carries the same lines): the header's lines, after checking
# the first and the last (a moved header stops the build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-libapparmor: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p "$z/licenses/libapparmor"
notice libraries/libapparmor/src/PMurHash.c 2 5 \
  ' * MurmurHash3 was written by Austin Appleby, and is placed in the public' \
  ' * This implementation was written by Shane Day, and is also public domain.' \
  > "$z/licenses/libapparmor/PMurHash-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
