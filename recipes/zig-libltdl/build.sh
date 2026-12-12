#!/usr/bin/env bash
# GNU libltdl's own autotools configure + make (D1): the standalone
# libltdl/configure of the libtool tarball (what `libtoolize --ltdl`
# copies into projects), static only (D3), into the sub-prefix (D2),
# through `zig-toolchain configure` (slice2 D104). Only libltdl.a and its
# headers: not the libtool script, libtoolize or the docs (the top-level
# configure).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libltdl: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libltdl: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# The system search path libltdl compiles in (LT_DLSEARCH_PATH, searched
# by lt_dlopenext after LTDL_LIBRARY_PATH and LD_LIBRARY_PATH or
# DYLD_LIBRARY_PATH): on linux libtool's probe reads the BUILD machine's
# /etc/ld.so.conf (wrong for a cross build, and different on every build
# host), so it gets libtool's generic linux value; macOS and Windows keep
# libtool's own target defaults (no build-machine file is read there).
case "${target_platform}" in
  linux-*) dls=(lt_cv_sys_dlsearch_path="/lib /usr/lib") ;;
  *) dls=() ;;
esac
# --enable-ltdl-install: install the library and headers (the standalone
# configure's default is not to); no --with-included-ltdl questions here,
# this is libltdl itself.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../libltdl/configure \
  --enable-ltdl-install "${dls[@]}"
grep -E '#define (LT_DLSEARCH_PATH|LT_MODULE_PATH_VAR|LT_MODULE_EXT|LT_SHARED_EXT|LT_LIBEXT|LT_OBJDIR|HAVE_LIBDL|HAVE_DLOPEN|HAVE_LOADLIBRARY|HAVE_DYLD|LT_DLLOADERS_PATH)' config.h || true
make -j"${CPU_COUNT:-2}"
# DESTDIR: $PREFIX/Library on Windows, $PREFIX on linux and macOS (the
# configure prefix is /zig-libs/<dir>; zig-toolchain activation)
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
# The loaders compiled in: dlopen on linux and macOS, LoadLibrary on
# Windows (the preopen loader is always there).
loaders=$(sed -nE 's/^LT_DLLOADERS = (.*)$/\1/p' Makefile | xargs)
cd ..
echo "zig-libltdl: LT_DLLOADERS='${loaders}'"
case "${target_platform}" in
  win-*) want="loadlibrary.la" ;;
  *) want="dlopen.la" ;;
esac
[ "${loaders}" = "${want}" ] || { echo "zig-libltdl: expected loaders '${want}', got '${loaders}'" >&2; exit 1; }
# The system library dlopen needs: glibc before 2.34 has it in libdl, so
# libltdl.pc names -ldl on linux. configure finds dlopen without it
# (LIBADD_DLOPEN is empty) because zig links libdl into every glibc
# program, so it is written here, for a non-zig linker against glibc 2.17
# (the floor, slice7 D171). macOS (libSystem) and Windows (kernel32) need
# nothing.
case "${target_platform}" in
  linux-*) dl="-ldl" ;;
  *) dl="" ;;
esac

# lib<n>.a only: no libtool archive (and no shared library, which
# zig-toolchain configure's --disable-shared already leaves out)
rm -f "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib
[ ! -e "$z/bin" ] && [ ! -e "$z/share" ] \
  || { echo "zig-libltdl: unexpected bin/ or share/ in the sub-prefix" >&2; ls -R "$z/bin" "$z/share" >&2 || true; exit 1; }

# libltdl.pc: upstream installs none (nor do conda-forge's or the distros'
# libtool packages); consumers link -lltdl. Neutral prefix, then close-pc
# makes it relocatable (DESIGN 5.5).
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/libltdl.pc" <<PC
prefix=/zig-libs/$(basename "$z")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: libltdl
Description: GNU libtool's system-independent dlopen wrapper
URL: https://www.gnu.org/software/libtool/
Version: ${PKG_VERSION}
Libs: -L\${libdir} -lltdl${dl:+ ${dl}}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "$pc/libltdl.pc"
install -Dm644 libltdl/COPYING.LIB "$z/licenses/libltdl/COPYING.LIB"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
