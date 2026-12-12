#!/usr/bin/env bash
# libffi's own autotools configure + make (D1; libffi has no other build
# system), static only (D3), into the sub-prefix (D2), through
# `zig-toolchain configure` (slice2 D104). Only the library, ffi.h,
# ffitarget.h and libffi.pc; no docs, no tests.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libffi: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libffi: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# --disable-docs: no info pages (share/info). --disable-multi-os-directory:
# never ask the compiler for a multilib directory (the explicit --libdir
# of zig-toolchain configure already skips it). Everything else as
# upstream's defaults: the raw API, structs, and on linux the static
# trampolines (FFI_EXEC_STATIC_TRAMP: closures run code mapped from
# libffi's own text, no writable and executable page).
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --disable-docs --disable-multi-os-directory
# the configuration that was used, in the build log
grep -E '^(TARGET|TARGETDIR) =' Makefile
grep -E '^#define (FFI_EXEC_STATIC_TRAMP|FFI_EXEC_TRAMPOLINE_TABLE|FFI_MMAP_EXEC_WRIT|HAVE_AS_|HAVE_HIDDEN|SYMBOL_UNDERSCORE|HAVE_ARM64E)' fficonfig.h || true
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive, no shared library; no man pages
rm -f "$z"/lib/*.la "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin" "$z/share/man" "$z/share/info"
rmdir "$z/share" 2>/dev/null || true
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libffi: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libffi.pc: Libs -L${toolexeclibdir} -lffi, no Libs.private, Cflags
# -I${includedir}; close-pc makes it relocatable. FFI_API is dllimport
# only for an MSVC consumer without FFI_STATIC_BUILD (ffi.h: `defined
# _MSC_VER`), so a MinGW consumer needs no define.
zig-toolchain close-pc "$z/lib/pkgconfig/libffi.pc"
install -Dm644 LICENSE "$z/licenses/libffi/LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
