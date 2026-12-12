#!/usr/bin/env bash
# UDUNITS-2's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-expat from the host env. As Rtools45 builds it
# (r-windows/rtools-packages mingw-w64-udunits: plain configure).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_LIBS_DESTDIR:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-udunits2: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-udunits2: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# zig-expat's headers and archive; -DXML_STATIC as its expat.pc says.
# FC and F77 are fenced by the helper: configure.ac's AC_PROG_FC would
# find a host gfortran (slice2 S2-F24); UDUNITS-2 has no Fortran API.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  CPPFLAGS="-I${ZIG_LIBS_PREFIX}/include -DXML_STATIC" LDFLAGS="-L${ZIG_LIBS_PREFIX}/lib"
# configure's LIBS: -lexpat (Requires expat below covers it) and the
# system libraries its probes added (AC_SEARCH_LIBS dirname/log10,
# AC_CHECK_LIB dl dlopen); on unix they go into udunits2.pc, Windows
# keeps its published .pc
syslibs=$(sed -n 's/^LIBS = //p' Makefile | awk '{for (i = 1; i <= NF; i++) if ($i != "-lexpat") printf "%s%s", (n++ ? " " : ""), $i}')
echo "zig-udunits2: configure LIBS without -lexpat: '${syslibs}'"
# The default database path (lib/xml.c default_udunits2_xml_path): on
# Windows, linux and macOS alike, <module>/../share/udunits/udunits2.xml,
# where <module> is the directory of the DLL, shared object or program
# that holds the library (GetModuleFileName; dladdr on linux and macOS).
# configure's DEFAULT_UDUNITS2_XML_PATH is used only when dladdr fails,
# and is the neutral /zig-libs/<dir>/share/udunits/udunits2.xml
# (zig-toolchain configure's prefix), never a build path.
grep -E '^#define DEFAULT_UDUNITS2_XML_PATH "/zig-libs/[^/"]+/share/udunits/udunits2.xml"$' config.h \
  || { echo "zig-udunits2: unexpected default XML path:" >&2; grep DEFAULT_UDUNITS2_XML_PATH config.h >&2; exit 1; }
make -j"${CPU_COUNT:-2}"
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

# lib<n>.a only: no libtool archive, no shared library (--disable-shared
# builds none; removed in case), no udunits2 program, no docs or info
# pages. share/udunits (the XML database) stays: the library's default is
# the module-relative share/udunits/udunits2.xml (above; slice2 S2-F20);
# R's units ships and passes its own copy.
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.la "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share/doc" "${ZIG_LIBS_PREFIX}/share/info"

# Upstream installs no .pc (neither does Rtools45); written here, closed
# and relocatable through close-pc (DESIGN 5.5). expat through Requires;
# on linux and macOS configure's system libraries (above) too.
case "${target_platform}" in
  win-*) libs="-ludunits2" ;;
  *) libs="-ludunits2${syslibs:+ ${syslibs}}" ;;
esac
pc="${ZIG_LIBS_PREFIX}/lib/pkgconfig"
mkdir -p "${pc}"
cat > "${pc}/udunits2.pc" <<PC
prefix=/zig-libs/$(basename "${ZIG_LIBS_PREFIX}")
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: udunits2
Description: UDUNITS-2 units of physical quantities
URL: https://www.unidata.ucar.edu/software/udunits/
Version: ${PKG_VERSION}
Requires: expat
Libs: -L\${libdir} ${libs}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "${pc}/udunits2.pc"
install -Dm644 COPYRIGHT "${ZIG_LIBS_PREFIX}/licenses/udunits2/COPYRIGHT"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
