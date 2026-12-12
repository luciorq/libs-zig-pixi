#!/usr/bin/env bash
# GPGME's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libgpg-error and zig-libassuan from the host env. Only libgpgme.a,
# gpgme.h and gpgme.pc: not gpgme-tool, gpgme-json, gpgme-w32spawn, the
# GLib variant, the language bindings, docs or tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-gpgme: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-gpgme: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# configure finds libgpg-error and libassuan with their AM_PATH_* macros,
# which run libgpg-error's gpgrt-config script (`gpgrt-config
# --libdir=<dir> <module> --cflags`). zig-libgpg-error ships no scripts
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
# No regression tests against installed GnuPG programs (they would look
# for the build machine's gpg), no language bindings, no GLib. Without
# --enable-fixed-path, GPGME finds gpg and gpgconf through PATH at run time
# on linux and macOS (then /usr/local/bin, /usr/local/MacGPG2/bin,
# /opt/homebrew/bin; src/posix-util.c), and on Windows next to the
# program, through the registry and under Program Files (src/w32-util.c):
# no compiled-in path.
# C library functions the target lacks are compiled from the tarball's
# replacements (configure's AC_REPLACE_FUNCS; nm of the first builds:
# stpcpy and memrchr in libassuan.a and stpcpy in libgcrypt.a on Windows,
# memrchr in libassuan.a on macOS). As plain global names they would clash
# with each other in one link (pkgtest2 --unique-c-symbols found stpcpy in
# libgpgme.a and libassuan.a) and with a consumer's own copy, so they take
# the library's internal prefix (_gpgme_), as zig-libidn2 renames its gnulib
# copies. Only where configure replaces them (checked below).
case "${target_platform}" in
  win-*) repl="stpcpy setenv" ;;
  *) repl="" ;;
esac
# setenv.c also defines unsetenv, clearenv and __add_to_environ: renamed
# with it.
cpp=()
for f in $repl; do cpp+=("-D$f=_gpgme_$f"); done
case " $repl " in
  *" setenv "*) cpp+=(-Dunsetenv=_gpgme_unsetenv -Dclearenv=_gpgme_clearenv -D__add_to_environ=_gpgme_add_to_environ) ;;
esac
[ ${#cpp[@]} -eq 0 ] || cpp=(CPPFLAGS="${cpp[*]}")
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure "${cpp[@]}" \
  --disable-gpgconf-test --disable-gpg-test --disable-gpgsm-test \
  --disable-g13-test --disable-glibtest --enable-languages=no
for f in $repl; do
  grep -qx "ac_cv_func_${f}=no" config.log \
    || { echo "zig-gpgme: configure did not replace ${f}; drop its rename" >&2; exit 1; }
done
grep -E '^(GPG_ERROR_CFLAGS|GPG_ERROR_LIBS|LIBASSUAN_CFLAGS|LIBASSUAN_LIBS|ENABLED_LANGUAGES) =' src/Makefile Makefile | sort -u
grep -E '#define (FIXED_SEARCH_PATH|HAVE_W32_SYSTEM|USE_LINUX_GETDENTS|USE_DESCRIPTOR_PASSING|BUILD_TIMESTAMP) ' config.h || true
# Windows: no version resource. versioninfo.rc describes the DLL
# (FileDescription, the DLL's file name); in a static archive it would add
# a VERSIONINFO resource to every consumer's DLL or program, where a
# second one clashes, and zig's resource compiler rejects its
# `#line __LINE__` ("requires a simple digit sequence"). The Makefile adds
# it only on Windows; the make variable empties it (a no-op elsewhere).
make -j"${CPU_COUNT:-2}" -C src libgpgme.la gpgme_res=
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation). The
# library, the header and gpgme.pc only (pkgconfig_DATA also lists
# gpgme-glib.pc, for the GLib variant not built here).
make -C src install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA \
  gpgme_res= DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..
rm -f "$z/lib/pkgconfig/gpgme-glib.pc"

# no C library name defined in the archive (the renames above)
dup=$(llvm-nm -g --defined-only "$z/lib/libgpgme.a" | awk '{n=$NF; sub(/^_/, "", n)} n == "stpcpy" || n == "memrchr" || n == "setenv" || n == "unsetenv" || n == "clearenv" || n ~ /^_?_add_to_environ$/ {print $NF}' | sort -u)
[ -z "$dup" ] || { echo "zig-gpgme: C library names defined: ${dup}" >&2; exit 1; }

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/libexec" ] && [ ! -e "$z/share" ] \
  || { echo "zig-gpgme: unexpected bin/, libexec/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/libexec" "$z/share" >&2 || true; exit 1; }

# gpgme.pc: Libs -L${libdir} -lgpgme, Requires.private gpg-error,
# libassuan; close-pc folds the private fields in and makes it
# relocatable.
# Windows: the system DLLs the archive imports beyond what its .pc
# already names (llvm-nm -u, __imp_ symbols): registry (RegOpenKeyExA): advapi32; SHGetSpecialFolderPathW (finding GnuPG under Program Files): shell32. zig links them by
# default (as MinGW gcc does), so the smoke links without them; a closed
# .pc names them for any other link line (CONVENTIONS .pc rule 1).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-ladvapi32 -lshell32" "$z/lib/pkgconfig/gpgme.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/gpgme.pc" ;;
esac
for f in COPYING.LESSER LICENSES; do
  install -Dm644 "$f" "$z/licenses/gpgme/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
