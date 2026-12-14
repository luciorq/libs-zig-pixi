#!/usr/bin/env bash
# libgpg-error's own autotools configure + make (D1), static only (D3),
# into the sub-prefix (D2), through `zig-toolchain configure` (slice2
# D104). Only libgpg-error.a, gpg-error.h, gpgrt.h and gpg-error.pc: not
# the gpg-error program, the gpgrt-config/gpg-error-config scripts, the
# aclocal macro, translations, docs, tests or the Lisp bindings.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libgpg-error: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libgpg-error: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# gpgrt's lock object (gpgrt_lock_t's size in gpg-error.h): on a cross
# build for linux configure compiles a probe and reads it with $NM
# (llvm-nm, zig-toolchain configure); for macOS and Windows it takes the
# shipped src/syscfg/lock-obj-pub.<triple>.h (aarch64-apple-darwin,
# x86_64-apple-darwin, mingw32). Threads: posix on linux and macOS,
# windows on Windows (configure's choice). --disable-nls: no libintl in
# the sub-prefix. The configure prefix is the neutral /zig-libs/<dir>, so
# the one compiled-in config path (SYSCONFDIR, read only by
# gpgrt_fconcat's GPGRT_FCONCAT_SYSCONF on unix; Windows asks the
# registry) is /zig-libs/<dir>/etc, which does not exist.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --disable-nls --disable-doc --disable-tests --disable-languages \
  --disable-rpath
grep -E '^(LOCK_ABI_VERSION|HAVE_GENERATED_LOCK_OBJ_H_TRUE|FORCE_USE_SYSCFG_TRUE) =' src/Makefile || true
# Windows: no version resource. versioninfo.rc describes the DLL
# (FileDescription, the DLL's file name); in a static archive it would add
# a VERSIONINFO resource to every consumer's DLL or program, where a
# second one clashes, and zig's resource compiler rejects its
# `#line __LINE__` ("requires a simple digit sequence"). The Makefile adds
# it only on Windows; the make variable empties it (a no-op elsewhere).
make -j"${CPU_COUNT:-2}" -C src gpg_error_res=
grep -A3 'GPGRT_LOCK_INITIALIZER' src/gpg-error.h | head -5 || true
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation). The
# library, the two headers and the .pc only.
make -C src install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA \
  gpg_error_res= DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libgpg-error: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }
for h in gpg-error.h gpgrt.h; do
  [ -f "$z/include/$h" ] || { echo "zig-libgpg-error: $h not installed" >&2; exit 1; }
done

# gpg-error.pc: Libs -L${libdir} -lgpg-error (plus the thread library
# configure found, none with zig: it links libpthread into every glibc
# program), Libs.private -lws2_32 on Windows; close-pc folds the private
# fields in and makes it relocatable.
# Windows: the system DLLs the archive imports beyond what its .pc
# already names (llvm-nm -u, __imp_ symbols): registry (RegOpenKeyExA), GetUserNameW: advapi32; AllowSetForegroundWindow: user32. zig links them by
# default (as MinGW gcc does), so the smoke links without them; a closed
# .pc names them for any other link line (CONVENTIONS .pc rule 1).
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-ladvapi32 -luser32" "$z/lib/pkgconfig/gpg-error.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/gpg-error.pc" ;;
esac
for f in COPYING.LIB COPYING; do
  install -Dm644 "$f" "$z/licenses/libgpg-error/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
