#!/usr/bin/env bash
# netCDF-C's own CMake build (D1), the library only, static only (D3), into
# the sub-prefix (D2), on zig-hdf5, zig-hdf4, zig-libcurl, zig-libxml2,
# zig-libaec, zig-zlib and zig-libjpeg from the host env (slice2 D126 B).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
: "${ZIG_TOOLCHAIN_TARGET:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-netcdf: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-netcdf: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"

# MXE's netcdf.mk options (Rtools45), under 4.10's NETCDF_* names (the
# old names are deprecated aliases, cmake/deprecated.cmake): netCDF-4 on
# HDF5, HDF4, DAP2/DAP4 (NETCDF_ENABLE_DAP's default) and NCZarr
# (NETCDF_ENABLE_NCZARR's default; file store only, no zip), no
# utilities, tests, examples or docs. HDF5 through CMake's FindHDF5
# (4.10 links HDF5::HDF5; zig-hdf5 ships no HDF5 CMake config): on linux
# and macOS it runs zig-hdf5's bin/h5cc (the recipe's: the relocated
# flags, libhdf5.a with its libz.a, libsz.a, -lm, -ldl), on Windows (no
# h5cc) it finds libhdf5.a in the sub-prefix through the toolchain file's
# root path. HDF5_USE_STATIC_LIBRARIES=ON: otherwise FindHDF5 gives
# HDF5::HDF5 -DH5_BUILT_AS_DYNAMIC_LIB on Windows, and HDF5's headers
# dllimport every H5* function into libnetcdf.a. Its configure checks
# (H5Dread_chunk, ...) link a program against HDF5::HDF5, which is
# libhdf5.a alone on Windows, so the closure of
# hdf5_hl.pc and hdf5.pc (libsz, libz, the system libraries) goes into
# every check's link (CMAKE_C_STANDARD_LIBRARIES, which try_compile takes
# only through CMAKE_TRY_COMPILE_PLATFORM_VARIABLES; libnetcdf.a is an
# archive, only the checks link). Without it NC_HAS_PAR_FILTERS is 0 on
# Windows and 1 elsewhere (4.9.2 had 0 everywhere).
# Off where MXE leaves the default on: NETCDF_ENABLE_BYTERANGE (HTTP range
# reads of remote files; Rtools45 has it, this package leaves it out). S3
# is off in MXE too (no AWS SDK, no internal S3).
# NETCDF_ENABLE_PLUGINS: off as on every static build (CMakeLists.txt
# forces it without BUILD_SHARED_LIBS), said explicitly; no filter plugin
# DLLs, no plugin install dir (patch 0002: nor the install prefix in the
# default plugin search path).
# Zstd, Blosc, Bz2: not searched. Rtools45's build finds its libzstd,
# libblosc and libbz2, which only switches on nc_def_var_zstandard and
# nc_def_var_blosc, whose filters are HDF5 plugin DLLs netCDF does not
# build on MinGW, and puts the libraries in its link line. Without Bz2
# netCDF sets HAVE_BZ2 for its bundled copy, used by the plugins only.
# Windows only, as MXE's netcdf.mk:
# -Wno-error=incompatible-pointer-types: MXE passes
# -Wno-incompatible-pointer-types (GCC 14 made it an error; so has zig's
# clang), for two calls that stop the build: libhdf4/hdf4file.c passes an
# int * as HDF4's int32 * (long *; both 32 bits on Windows), and
# libdispatch/dpathmgr.c's NCstat passes its struct stat * to
# _wstat64/_stat64 (struct _stat64 *). With CMakeLists.txt's
# -D_FILE_OFFSET_BITS=64 (MinGW) and 64-bit time_t, MinGW-w64's struct
# stat has _stat64's members and layout, so the call is right; the check
# below holds that with the build's flags. Kept a warning, not silenced,
# so a new instance shows in the log. On linux and macOS HDF4's int32 is
# int and NCstat calls stat(), so neither call mismatches.
# -DLIBXML_STATIC: libncxml (DAP4) includes libxml2's headers, which
# dllimport every symbol without it on Windows (xmlexports.h reads it only
# under _WIN32).
# -DCURL_STATICLIB: 4.10's CMakeLists.txt gives it to libdap2 only, and
# libdispatch (curl_global_init in ddispatch.c) and oc2 include curl.h
# too, which dllimports every curl_* function on Windows without it.
# -DOPTEXPORT=extern: include/ncjson.h and include/ncproplist.h define
# OPTEXPORT as __declspec(dllexport) on _WIN32 unless it is already
# defined, so ncjson.c's NCJ* and ncproplist.c's functions would carry
# -export: directives into libnetcdf.a, and a consumer DLL would
# re-export them (pkgtest --no-dllexport); extern is what the headers
# give elsewhere. (4.9's ncjson.h read DLLEXPORT instead.) The installed
# netcdf_json.h and netcdf_proplist.h define it as static for their
# consumers, unaffected.
# strlcat renamed nc_strlcat on linux (slice10 S10-F6): glibc before 2.38
# has no strlcat, so libdispatch/dstring.c defines its own, a global
# strlcat in an object with netcdf's other string functions; PostgreSQL's
# libpgport.a defines strlcat in its own object, so a link with libpq
# first pulls both (zig-gdal's closure has both: pkgtest2
# --unique-c-symbols). -Dstrlcat=nc_strlcat renames it wherever netcdf
# defines and calls it; include/ncconfigure.h declares it only `#ifndef
# strlcat`, so a forced include declares nc_strlcat. macOS has strlcat
# (netcdf defines none); on Windows ncconfigure.h maps it to strcat_s.
case "${target_platform}" in
  linux-*)
    printf '#include <stddef.h>\nsize_t nc_strlcat(char *, const char *, size_t);\n' > "$PWD/_nc_strlcat.h"
    common="-Dstrlcat=nc_strlcat -include $PWD/_nc_strlcat.h" ;;
  *) common= ;;
esac
case "${target_platform}" in
  win-*)
    cat > _stat_check.c <<'C'
#include <stddef.h>
#include <sys/stat.h>
#define SAME(m) _Static_assert(offsetof(struct stat, m) == offsetof(struct _stat64, m) && \
    sizeof(((struct stat *)0)->m) == sizeof(((struct _stat64 *)0)->m), #m)
SAME(st_dev); SAME(st_ino); SAME(st_mode); SAME(st_nlink); SAME(st_uid); SAME(st_gid);
SAME(st_rdev); SAME(st_size); SAME(st_atime); SAME(st_mtime); SAME(st_ctime);
_Static_assert(sizeof(struct stat) == sizeof(struct _stat64), "struct stat is struct _stat64");
C
    "${CC}" ${CFLAGS} -D_LARGEFILE64_SOURCE -D_FILE_OFFSET_BITS=64 -std=c11 -c _stat_check.c -o _stat_check.o
    ncflags="${common} -DLIBXML_STATIC -DCURL_STATICLIB -DOPTEXPORT=extern -Wno-error=incompatible-pointer-types" ;;
  *) ncflags="${common}" ;;
esac
h5libs=$(pkg-config --libs hdf5_hl hdf5)
echo "zig-netcdf: HDF5 closure for the configure checks: ${h5libs}"
# NC_M4: the declared m4 (recipe.yaml), never one CMake finds in /usr/bin
CFLAGS="${CFLAGS} ${ncflags}" cmake -S . -B _build ${CMAKE_ARGS} \
  "-DNC_M4=${BUILD_PREFIX}/bin/m4" \
  -DBUILD_SHARED_LIBS=OFF \
  -DNETCDF_FIND_SHARED_LIBS=OFF \
  -DNETCDF_ENABLE_DLL=OFF \
  -DNETCDF_BUILD_UTILITIES=OFF \
  -DNETCDF_ENABLE_TESTS=OFF \
  -DNETCDF_ENABLE_EXAMPLES=OFF \
  -DNETCDF_ENABLE_DOXYGEN=OFF \
  -DNETCDF_ENABLE_HDF5=ON \
  -DHDF5_NO_FIND_PACKAGE_CONFIG_FILE=ON \
  -DHDF5_USE_STATIC_LIBRARIES=ON \
  "-DCMAKE_C_STANDARD_LIBRARIES=${h5libs}" \
  -DCMAKE_TRY_COMPILE_PLATFORM_VARIABLES=CMAKE_C_STANDARD_LIBRARIES \
  -DNETCDF_ENABLE_HDF4=ON \
  -DNETCDF_ENABLE_HDF4_FILE_TESTS=OFF \
  -DNETCDF_ENABLE_DAP=ON \
  -DNETCDF_ENABLE_LIBXML2=ON \
  -DNETCDF_ENABLE_NCZARR=ON \
  -DNETCDF_ENABLE_NCZARR_ZIP=OFF \
  -DNETCDF_ENABLE_BYTERANGE=OFF \
  -DNETCDF_ENABLE_S3_AWS=OFF \
  -DNETCDF_ENABLE_S3_INTERNAL=OFF \
  -DNETCDF_ENABLE_PLUGINS=OFF \
  -DNETCDF_PLUGIN_INSTALL=OFF \
  -DNETCDF_ENABLE_FILTER_TESTING=OFF \
  -DNETCDF_ENABLE_PARALLEL4=OFF \
  -DNETCDF_ENABLE_PNETCDF=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_Zstd=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_Blosc=ON \
  -DCMAKE_DISABLE_FIND_PACKAGE_Bz2=ON 2>&1 | tee _configure.log
! grep -nE "is deprecated( and will be removed|; please use)" _configure.log \
  || { echo "zig-netcdf: a deprecated option name above" >&2; exit 1; }
# static HDF5: no H5_BUILT_AS_DYNAMIC_LIB in any compile
! grep -rl H5_BUILT_AS_DYNAMIC_LIB _build --include=build.ninja \
  || { echo "zig-netcdf: -DH5_BUILT_AS_DYNAMIC_LIB in the build above" >&2; exit 1; }
# the default plugin search path (patch 0002): no build path in it
grep -n NETCDF_PLUGIN_SEARCH_PATH _build/config.h
case "$(grep NETCDF_PLUGIN_SEARCH_PATH _build/config.h)" in
  *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-netcdf: a build path in NETCDF_PLUGIN_SEARCH_PATH" >&2; exit 1 ;;
esac

# A missing optional library turns its feature off quietly: fail instead.
# (4.10's netcdf_meta.h has no NC_HAS_NC4: netCDF-4 is NC_HAS_HDF5.)
# NC_HAS_PAR_FILTERS: H5Dread_chunk found by the linked configure check.
meta=_build/include/netcdf_meta.h
for f in NC2 HDF4 HDF5 SZIP SZIP_WRITE DAP2 DAP4 NCZARR CDF5 DISKLESS PAR_FILTERS; do
  grep -E "^#define NC_HAS_${f} +1( |$)" "$meta" >/dev/null \
    || { echo "zig-netcdf: NC_HAS_${f} is not 1 in netcdf_meta.h:" >&2; grep NC_HAS_ "$meta" >&2; exit 1; }
done
for f in BYTERANGE S3 S3_AWS S3_INTERNAL PARALLEL PARALLEL4 PNETCDF ZSTD BLOSC; do
  grep -E "^#define NC_HAS_${f} +0( |$)" "$meta" >/dev/null \
    || { echo "zig-netcdf: NC_HAS_${f} is not 0 in netcdf_meta.h:" >&2; grep NC_HAS_ "$meta" >&2; exit 1; }
done

cmake --build _build
# attr.c generated from attr.m4 (its NC_MAX_NAME bound), not the stale
# shipped copy
grep -q 'copy_len' _build/libsrc/attr.c \
  || { echo "zig-netcdf: _build/libsrc/attr.c is not generated from attr.m4" >&2; exit 1; }
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# bin/nc-config: upstream's is a shell script for the build machine with
# the build's absolute paths (the recipe writes its own on linux and
# macOS, below); consumers read netcdf.pc. lib/cmake/netCDF goes:
# netCDFTargets.cmake links the build env's absolute archive paths (MXE
# seds them out) and finds no HDF5 CMake config in zig-hdf5.
rm -rf "$z/bin" "$z/share" "$z/lib/cmake/netCDF"
rmdir "$z/lib/cmake" 2>/dev/null || true
# libnetcdf.settings: the configure summary, with the build's absolute
# paths.
rm -f "$z/lib/libnetcdf.settings"

# netcdf.pc: upstream's has the build's absolute prefix and the
# dependencies as bare -l words in Libs.private (-lmfhdf -ldf -lhdf5_hl
# -lhdf5 -lz -lcurl -lxml2: no libjpeg, szip, libcurl's or libxml2's own
# dependencies, no defines); MXE patches in Requires.private for df, mfhdf,
# hdf5, hdf5_hl, libcurl and appends Requires: libxml-2.0. Written here
# instead, then closed: every library libnetcdf.a calls goes through
# Requires, whose .pc files bring their own dependencies (df: libjpeg)
# and their static defines (libcurl.pc -DCURL_STATICLIB, libxml-2.0.pc
# -DLIBXML_STATIC). netcdf.h itself needs no define: it dllimports only
# under DLL_NETCDF, which a static build never sets. No Windows library in
# Libs: libnetcdf.a's other imports are the CRT's and kernel32's
# (FindFirstFileA, MultiByteToWideChar, GetSystemInfo, ...), which every
# link has. linux and macOS: the system libraries of upstream's own
# netcdf.pc (Libs.private), kept as upstream writes them.
pc="$z/lib/pkgconfig"
case "${target_platform}" in
  win-*) syslibs= ;;
  *)
    echo "zig-netcdf: upstream's netcdf.pc:"; cat "${pc}/netcdf.pc"
    syslibs=$(sed -n 's/^Libs.private: *//p' "${pc}/netcdf.pc" | tr ' ' '\n' | { grep -xE -- '-l(m|dl|pthread|rt)|-pthread' || true; } | tr '\n' ' ' | sed 's/ $//')
    [ -z "$syslibs" ] || syslibs=" $syslibs" ;;
esac
echo "zig-netcdf: system libraries in netcdf.pc:${syslibs}"
cat > "${pc}/netcdf.pc" <<PC
prefix=/zig-libs/${ZIG_TOOLCHAIN_TARGET}
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: netCDF
Description: NetCDF Client Library for C
URL: https://www.unidata.ucar.edu/netcdf
Version: ${PKG_VERSION}
Requires: hdf5_hl hdf5 mfhdf libcurl libxml-2.0 zlib szip
Libs: -L\${libdir} -lnetcdf${syslibs}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "${pc}/netcdf.pc"
install -Dm644 COPYRIGHT "$z/licenses/netcdf/COPYRIGHT"
# the notices of the third-party code compiled into libnetcdf.a (slice13
# D437), each from the header comment of its source: PnetCDF's ncx
# (libsrc/ncx.c, generated from ncx.m4; Northwestern University and
# Argonne National Laboratory: the header's two lines only, the PnetCDF
# COPYRIGHT file they point to is not in the netcdf tarball); utf8proc in
# libdispatch (MIT, and its note on the Unicode data); Sun's XDR in the
# OPeNDAP client, oc2/xxdr.c (BSD-3-Clause, 2009); Todd C. Miller's
# strlcat in libdispatch/dmissing.c (ISC; compiled on unix without a
# system strlcat, glibc 2.17); zlib's crc32 and Mark Adler's crc64
# (libdispatch/dcrc32.c, dcrc64.c; Zlib). doffsets.c, daux.c, nc4mem.c,
# nc4memcb.c and the installed netcdf_filter_build.h are HDF Group code
# whose headers point to HDF5's COPYING, not in the netcdf tarball:
# zig-hdf5's copy (host env, the same sub-prefix) goes as hdf5-COPYING.
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-netcdf: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
notice libsrc/ncx.m4 9 10 ' *  Copyright (C) 2014, Northwestern University and Argonne National Laboratory' ' *  See COPYRIGHT notice in top-level directory.' > _lic/ncx-PnetCDF-NOTICE
notice libdispatch/utf8proc.c 3 32 ' *  Copyright (c) 2014-2021 Steven G. Johnson, Jiahao Chen, Peter Colberg, Tony Kelman, Scott P. Jones, and other contributors.' ' *  Please notice the copyright statement in the file "utf8proc_data.c".' > _lic/utf8proc-LICENSE
notice oc2/xxdr.c 5 29 ' * Copyright (c) 2009, Sun Microsystems, Inc.' ' * POSSIBILITY OF SUCH DAMAGE.' > _lic/xxdr-LICENSE
notice libdispatch/dmissing.c 65 77 ' * Copyright (c) 1998, 2015 Todd C. Miller <Todd.Miller@courtesan.com>' ' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.' > _lic/strlcat-LICENSE
notice libdispatch/dcrc32.c 1 23 "/* zlib.h -- interface of the 'zlib' general purpose compression library" '  jloup@gzip.org          madler@alumni.caltech.edu' > _lic/crc32-LICENSE
notice libdispatch/dcrc64.c 1 24 '/* crc64.c -- compute CRC-64' '  madler@alumni.caltech.edu' > _lic/crc64-LICENSE
for n in ncx-PnetCDF-NOTICE utf8proc-LICENSE xxdr-LICENSE strlcat-LICENSE crc32-LICENSE crc64-LICENSE; do
  install -Dm644 "_lic/${n}" "$z/licenses/netcdf/${n}"
done
case "$(sed -n 1p "$z/licenses/hdf5/COPYING" 2>/dev/null)" in
  "Copyright Notice and License Terms for"*) ;;
  *) echo "zig-netcdf: no HDF5 COPYING from zig-hdf5 at $z/licenses/hdf5/COPYING" >&2; exit 1 ;;
esac
install -Dm644 "$z/licenses/hdf5/COPYING" "$z/licenses/netcdf/hdf5-COPYING"
# Unicode License V3 (slice13 D437, D441): libdispatch/utf8proc.c
# includes utf8proc_data.c (utf8proc.c.o in libnetcdf.a), the tables
# utf8proc generates from Unicode Character Database files; netcdf's copy
# lacks the copyright statement utf8proc.c points to, and the tarball
# holds no Unicode licence text. The recipe's unicode-LICENSE-v3.txt is
# the "UNICODE LICENSE V3" section of ICU 78.3's LICENSE (lines 1-41,
# verbatim except the copyright sign, written (c) as the repo's text is
# ASCII; ICU's sha256
# 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$z/licenses/netcdf/unicode-LICENSE"

# bin/nc-config on linux and macOS (slice10 D285): CRAN's ncdf4
# configures only through it (`--all`, `--cc`, `--cflags`, `--libs`,
# `--version`, `--has-nc4`). Not upstream's (the build machine's absolute
# paths and compiler): the recipe's, with the flags of the closed
# netcdf.pc relative to the script's own directory (zig-libs/<dir>/bin)
# and the --has-* answers from this build's netcdf_meta.h. Windows
# packages configure through Makevars and get none.
case "${target_platform}" in
  win-*) ;;
  *)
    # pkgconf spells out the relocated .pc's ${pcfiledir}/../..; both
    # spellings of the sub-prefix become ${prefix}
    rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
    cflags=$(pkg-config --cflags netcdf | rel)
    libs=$(pkg-config --libs netcdf | rel)
    case "$cflags $libs" in
      *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-netcdf: a build path in nc-config's flags: $cflags $libs" >&2; exit 1 ;;
    esac
    # NC_HAS_<X> 1|0 -> has_<x>=yes|no, one line each
    has=$(sed -n 's/^#define NC_HAS_\([A-Z0-9_]*\) *\([01]\).*/\1 \2/p' "$z/include/netcdf_meta.h" |
      while read -r k v; do
        k=$(echo "$k" | tr 'A-Z' 'a-z'); [ "$v" = 1 ] && v=yes || v=no; echo "has_$k=$v"
      done)
    # netCDF-4 is HDF5 in 4.10 (no NC_HAS_NC4; upstream's nc-config says
    # --has-hdf5 is always --has-nc4)
    echo "$has" | grep -qx 'has_hdf5=yes' || { echo "zig-netcdf: netcdf_meta.h without NC_HAS_HDF5 1" >&2; exit 1; }
    has="${has}
has_nc4=yes"
    mkdir -p "$z/bin"
    {
      echo '#!/bin/sh'
      echo '# nc-config for zig-netcdf (slice10 D285): the flags of the static'
      echo '# libnetcdf.a and its zig-* dependencies, relative to this script'
      echo '# (zig-libs/<dir>/bin); the features of this build (netcdf_meta.h).'
      echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
      printf 'version="%s"\n' "${PKG_VERSION}"
      printf 'cflags="%s"\n' "$cflags"
      printf 'libs="%s"\n' "$libs"
      echo "$has"
      cat <<'SCRIPT'
# no Fortran or C++ interface in zig-netcdf; plugins are off
has_fortran=no has_f77=no has_f90=no has_cxx=no has_cxx4=no
usage() {
  echo "Usage: nc-config [--all] [--cc] [--cflags] [--libs] [--static] [--version] [--prefix] [--includedir] [--libdir] [--plugindir] [--has-<feature>]"
}
yesno() { eval "v=\${has_$1:-no}"; echo "$v"; }
all() {
  echo "This netCDF $version has been built with the following features:"
  echo
  echo "  --cc            -> cc"
  echo "  --cflags        -> $cflags"
  echo "  --libs          -> $libs"
  echo "  --static        -> $libs"
  echo
  for f in nc2 nc4 hdf4 hdf5 szip szip_write dap2 dap4 nczarr cdf5 diskless parallel parallel4 pnetcdf byterange s3 zstd blosc logging quantize benchmarks fortran cxx4; do
    printf '  --has-%-12s -> %s\n' "$f" "$(yesno "$f")"
  done
  echo
  echo "  --prefix        -> $prefix"
  echo "  --includedir    -> $prefix/include"
  echo "  --libdir        -> $prefix/lib"
  echo "  --plugindir     -> "
  echo "  --version       -> netCDF $version"
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
for a in "$@"; do
  case "$a" in
    --all) all ;;
    --cc) echo "cc" ;;
    --cflags) echo "$cflags" ;;
    --libs|--static) echo "$libs" ;;
    --version) echo "netCDF $version" ;;
    --prefix) echo "$prefix" ;;
    --includedir) echo "$prefix/include" ;;
    --libdir) echo "$prefix/lib" ;;
    --plugindir) echo "" ;;
    --has-dap) yesno dap2 ;;
    --has-szlib) yesno szip ;;
    --has-c++) yesno cxx ;;
    --has-c++4) yesno cxx4 ;;
    --has-*) f=$(echo "${a#--has-}" | tr 'A-Z-' 'a-z_' | tr -cd 'a-z0-9_'); yesno "$f" ;;
    --help) usage ;;
    *) usage >&2; exit 1 ;;
  esac
done
SCRIPT
    } > "$z/bin/nc-config"
    chmod 755 "$z/bin/nc-config"
    echo "zig-netcdf: bin/nc-config:"; cat "$z/bin/nc-config"
    ;;
esac

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
