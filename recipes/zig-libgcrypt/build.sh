#!/usr/bin/env bash
# libgcrypt's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libgpg-error from the host env. Only libgcrypt.a, gcrypt.h and
# libgcrypt.pc: not the libgcrypt-config script, the dumpsexp, hmac256 and
# mpicalc programs, the aclocal macro, docs or tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libgcrypt: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libgcrypt: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# configure finds libgpg-error with its AM_PATH_GPG_ERROR macro, which
# runs libgpg-error's gpgrt-config script (`gpgrt-config
# --libdir=<dir> gpg-error --cflags`). zig-libgpg-error ships no scripts
# (no bin/), so a build-time stand-in (never installed) answers from
# pkg-config, which reads the sub-prefix's .pc files only
# (PKG_CONFIG_LIBDIR, zig-toolchain activation); it drops --libdir.
mkdir -p _tools
cat > _tools/gpgrt-config <<'SH'
#!/bin/sh
for a do shift; case $a in --libdir=*) ;; *) set -- "$@" "$a" ;; esac; done
exec "${PKG_CONFIG:-pkg-config}" "$@"
SH
chmod +x _tools/gpgrt-config
export PATH="$PWD/_tools:$PATH"

# Assembly: configure's own probes decide per target and every choice is
# printed after configure (no --disable-asm): MPI assembly for x86_64 and
# aarch64 on every OS; cipher assembly on linux and Windows for both
# arches and on aarch64 macOS (on x86_64 macOS configure finds no
# compatible amd64 assembler syntax, so the cipher .S files compile empty
# and the C code with its inline assembly is used); CPU features are detected
# at run time. ASMFLAGS is not used: the .S files go through CC with
# CFLAGS.
# --disable-doc: no info pages. The configure prefix is the neutral
# /zig-libs/<dir>; libgcrypt's config files are fixed absolute paths in
# its sources (/etc/gcrypt/random.conf, hwf.deny, fips_enabled on unix;
# the registry on Windows), read when they exist, as upstream.
# C library functions the target lacks are compiled from the tarball's
# replacements (configure's AC_REPLACE_FUNCS; nm of the first builds:
# stpcpy and memrchr in libassuan.a and stpcpy in libgcrypt.a on Windows,
# memrchr in libassuan.a on macOS). As plain global names they would clash
# with each other in one link (pkgtest2 --unique-c-symbols found stpcpy in
# libgpgme.a and libassuan.a) and with a consumer's own copy, so they take
# the library's internal prefix (_gcry_), as zig-libidn2 renames its gnulib
# copies. Only where configure replaces them (checked below).
case "${target_platform}" in
  win-*) repl="stpcpy" ;;
  *) repl="" ;;
esac
cpp=()
for f in $repl; do cpp+=("-D$f=_gcry_$f"); done
[ ${#cpp[@]} -eq 0 ] || cpp=(CPPFLAGS="${cpp[*]}")
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure "${cpp[@]}" \
  --disable-doc
for f in $repl; do
  grep -qx "ac_cv_func_${f}=no" config.log \
    || { echo "zig-libgcrypt: configure did not replace ${f}; drop its rename" >&2; exit 1; }
done
sed -n '/Libgcrypt v/,/^$/p;/Enabled cipher algorithms/,/Try using/p' config.log | head -40 || true
grep -E '^(MPI_SFLAGS|GPG_ERROR_CFLAGS|GPG_ERROR_LIBS|DL_LIBS|LIBS) =' src/Makefile mpi/Makefile | sort -u
grep -E '#define (HAVE_COMPATIBLE_GCC_[A-Z0-9_]*PLATFORM_AS|ENABLE_[A-Z0-9]*_SUPPORT|USE_JENT|USE_RNDGETENTROPY|USE_RNDLINUX|USE_RNDW32|USE_RNDUNIX) ' config.h || true
ls mpi/*.S mpi/*-*.c 2>/dev/null | head -20 || true
make -j"${CPU_COUNT:-2}" -C compat
make -j"${CPU_COUNT:-2}" -C mpi
make -j"${CPU_COUNT:-2}" -C cipher
make -j"${CPU_COUNT:-2}" -C random
# Windows: no version resource. versioninfo.rc describes the DLL
# (FileDescription, the DLL's file name); in a static archive it would add
# a VERSIONINFO resource to every consumer's DLL or program, where a
# second one clashes, and zig's resource compiler rejects its
# `#line __LINE__` ("requires a simple digit sequence"). The Makefile adds
# it only on Windows; the make variable empties it (a no-op elsewhere).
make -j"${CPU_COUNT:-2}" -C src libgcrypt.la gcrypt_res=
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation). The
# library, the header and the .pc only.
make -C src install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA \
  gcrypt_res= DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# no C library name defined in the archive (the renames above)
dup=$(llvm-nm -g --defined-only "$z/lib/libgcrypt.a" | awk '{n=$NF; sub(/^_/, "", n)} n == "stpcpy" || n == "memrchr" || n == "setenv" {print $NF}' | sort -u)
[ -z "$dup" ] || { echo "zig-libgcrypt: C library names defined: ${dup}" >&2; exit 1; }

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libgcrypt: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libgcrypt.pc: Libs -L${libdir} -lgcrypt, Requires.private gpg-error,
# Libs.private DL_LIBS; close-pc folds the private fields in and makes it
# relocatable.
# Windows: the system DLLs the archive imports beyond what its .pc
# already names (llvm-nm -u, __imp_ symbols): the Windows entropy gatherer (rndw32: GetActiveWindow, GetClipboardOwner, ...): user32; registry (RegOpenKeyExA): advapi32. zig links them by
# default (as MinGW gcc does), so the smoke links without them; a closed
# .pc names them for any other link line (CONVENTIONS .pc rule 1).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-ladvapi32 -luser32" "$z/lib/pkgconfig/libgcrypt.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/libgcrypt.pc" ;;
esac
for f in COPYING.LIB LICENSES; do
  install -Dm644 "$f" "$z/licenses/libgcrypt/$f"
done
# Notice of code in libgcrypt.a that LICENSES does not list, which exists
# only in the source file's header comment (slice13 D437): cipher/idea.c
# (Werner Koch and g10 Code GmbH, X11-style MIT licence; lines 2-24)
[ "$(sed -n '2p' cipher/idea.c)" = ' * Copyright 1997, 1998, 1999, 2001 Werner Koch (dd9jn)' ] && [ "$(sed -n '24p' cipher/idea.c)" = ' * in this Software without prior written authorization from Werner Koch.' ] \
  || { echo "zig-libgcrypt: cipher/idea.c lines 2-24 are not Werner Koch's notice" >&2; exit 1; }
mkdir -p _lic
sed -n '2,24p' cipher/idea.c > _lic/idea-NOTICE
install -Dm644 _lic/idea-NOTICE "$z/licenses/libgcrypt/idea-NOTICE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
