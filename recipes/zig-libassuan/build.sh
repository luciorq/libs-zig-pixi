#!/usr/bin/env bash
# libassuan's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libgpg-error from the host env. Only libassuan.a, assuan.h and
# libassuan.pc: not the libassuan-config script, the aclocal macro, docs
# or tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libassuan: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libassuan: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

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
# C library functions the target lacks are compiled from the tarball's
# replacements (configure's AC_REPLACE_FUNCS; nm of the first builds:
# stpcpy and memrchr in libassuan.a and stpcpy in libgcrypt.a on Windows,
# memrchr in libassuan.a on macOS). As plain global names they would clash
# with each other in one link (pkgtest2 --unique-c-symbols found stpcpy in
# libgpgme.a and libassuan.a) and with a consumer's own copy, so they take
# the library's internal prefix (_assuan_), as zig-libidn2 renames its gnulib
# copies. Only where configure replaces them (checked below).
case "${target_platform}" in
  win-*) repl="stpcpy memrchr" ;;
  osx-*) repl="memrchr" ;;
  *) repl="" ;;
esac
cpp=()
for f in $repl; do cpp+=("-D$f=_assuan_$f"); done
[ ${#cpp[@]} -eq 0 ] || cpp=(CPPFLAGS="${cpp[*]}")
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure "${cpp[@]}" \
  --disable-doc
for f in $repl; do
  grep -qx "ac_cv_func_${f}=no" config.log \
    || { echo "zig-libassuan: configure did not replace ${f}; drop its rename" >&2; exit 1; }
done
grep -E '^(GPG_ERROR_CFLAGS|GPG_ERROR_LIBS|NETLIBS) =' src/Makefile
# Windows: no version resource. versioninfo.rc describes the DLL
# (FileDescription, the DLL's file name); in a static archive it would add
# a VERSIONINFO resource to every consumer's DLL or program, where a
# second one clashes, and zig's resource compiler rejects its
# `#line __LINE__` ("requires a simple digit sequence"). The Makefile adds
# it only on Windows; the make variable empties it (a no-op elsewhere).
make -j"${CPU_COUNT:-2}" -C src libassuan_res=
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation). The
# library, the header and the .pc only.
make -C src install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA \
  libassuan_res= DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# no C library name defined in the archive (the renames above)
dup=$(llvm-nm -g --defined-only "$z/lib/libassuan.a" | awk '{n=$NF; sub(/^_/, "", n)} n == "stpcpy" || n == "memrchr" || n == "setenv" {print $NF}' | sort -u)
[ -z "$dup" ] || { echo "zig-libassuan: C library names defined: ${dup}" >&2; exit 1; }

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libassuan: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libassuan.pc: Libs -L${libdir} -lassuan, Requires.private gpg-error,
# Libs.private NETLIBS (-lws2_32 on Windows, empty elsewhere); close-pc
# folds the private fields in and makes it relocatable.
# Windows: the system DLLs the archive imports beyond what its .pc
# already names (llvm-nm -u, __imp_ symbols): CryptAcquireContextA/CryptGenRandom (nonces): advapi32. zig links them by
# default (as MinGW gcc does), so the smoke links without them; a closed
# .pc names them for any other link line (CONVENTIONS .pc rule 1).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-ladvapi32" "$z/lib/pkgconfig/libassuan.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/libassuan.pc" ;;
esac
install -Dm644 COPYING.LIB "$z/licenses/libassuan/COPYING.LIB"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
