#!/usr/bin/env bash
# unixODBC's own autotools configure + make (D1), static only (D3), into
# the sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-libltdl and zig-libiconv from the host env (slice12 D427, D428). Only
# the driver manager libodbc.a and libodbcinst.a, their headers, odbc.pc,
# odbcinst.pc and the recipe's bin/odbc_config; not the programs or the
# cursor library (D429).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-unixodbc: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-unixodbc: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# CPPFLAGS/LDFLAGS: the sub-prefix as plain flags (as zig-libunistring
# does), so that
# - LTDL_INIT finds zig-libltdl (lt_dladvise_preload in -lltdl, ltdl.h)
#   and links -lltdl instead of building the copy of libltdl in the
#   tarball into libodbc.a (D427; the check after configure fails the
#   build if it falls back to the copy);
# - AM_ICONV finds zig-libiconv (D428): its iconv.h renames iconv_open to
#   libiconv_open, so the probe without a library fails and the one with
#   -liconv passes, on every OS.
# Compiled-in paths (D431): the neutral prefix of zig-toolchain configure
# gives SYSTEM_FILE_PATH /zig-libs/<dir>/etc (where odbcinst.ini and the
# system odbc.ini are read when ODBCSYSINI is unset) and /zig-libs/<dir>
# for the other *_PREFIX/*_PATH macros; none exists on a host, nothing of
# the build machine is compiled in. No --with-odbc-driver-path: a driver
# is found by the path in its odbcinst.ini entry, else by libltdl's search
# (LTDL_LIBRARY_PATH, LD_LIBRARY_PATH or DYLD_LIBRARY_PATH, then
# zig-libltdl's compiled-in system path).
# --disable-readline: only isql uses it, and no program is shipped. The
# bundled drivers and driver setup libraries are off by default.
# LT_DLSEARCH_PATH in the installed unixodbc_conf.h: on linux libtool's
# probe reads the BUILD machine's /etc/ld.so.conf (CI's runner and omega
# gave different packages, S12-F28), so it gets libtool's generic linux
# value, as zig-libltdl does; macOS reads no build-machine file.
case "${target_platform}" in
  linux-*) dls=(lt_cv_sys_dlsearch_path="/lib /usr/lib") ;;
  *) dls=() ;;
esac
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --disable-readline --disable-editline \
  CPPFLAGS="-I${z}/include" LDFLAGS="-L${z}/lib" "${dls[@]}"
grep -E '#define (HAVE_ICONV|ICONV_CONST|ASCII_ENCODING|UNICODE_ENCODING|SYSTEM_FILE_PATH|DEFLIB_PATH|SHLIBEXT|HAVE_LIBPTHREAD|HAVE_LIBDL|SIZEOF_LONG_INT|HAVE_LONG_LONG)' config.h || true
# zig-libltdl, not the bundled copy: LIBLTDL is -lltdl and no convenience
# libltdlc is part of the build
grep -E '^LIBLTDL = -lltdl *$' Makefile >/dev/null \
  || { echo "zig-unixodbc: configure did not take zig-libltdl:" >&2; grep -E '^(LIBLTDL|LTDLINCL|LTDLDEPS) =' Makefile >&2; exit 1; }
grep -E '^#define HAVE_ICONV 1$' config.h >/dev/null \
  || { echo "zig-unixodbc: iconv not found (see config.log)" >&2; exit 1; }
make -j"${CPU_COUNT:-2}"
# DESTDIR: $PREFIX on linux and macOS (the configure prefix is
# /zig-libs/<dir>; zig-toolchain activation)
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
# what upstream's .pc files say about this build, for the checks below
up_pc=$(cat DriverManager/odbc.pc)
up_inst=$(cat odbcinst/odbcinst.pc)
cd ..
echo "zig-unixodbc: upstream odbc.pc:"; printf '%s\n' "$up_pc"
echo "zig-unixodbc: upstream odbcinst.pc:"; printf '%s\n' "$up_inst"

# D429: libodbc.a (the driver manager, which links in odbcinst's API:
# SQLGetPrivateProfileString, SQLGetInstalledDrivers, ...) and
# libodbcinst.a. libodbcinst.a holds the same odbcinst, ini, log and lst
# objects (DriverManager/Makefile.am libodbc_la_LIBADD), so a consumer
# links one or the other; it ships because CRAN's odbc (R/utils.R
# locate_install_unixodbc) refuses dbConnect() unless it finds
# libodbcinst.so or libodbcinst.a in `odbc_config --lib-prefix` (S12-F23).
# libodbccr.a is the cursor library, which the driver manager loads only
# with lt_dlopen("libodbccr..."), so a static archive is never used. The
# programs (isql, iusql, odbcinst, dltest, slencheck and upstream's
# odbc_config, which prints its compiled-in paths) go; the recipe writes
# its own odbc_config below. The install-data-hook's empty
# etc/odbcinst.ini, etc/odbc.ini and etc/ODBCDataSources go too: the
# library never reads them there (D431). share/ holds the man pages.
rm -f "$z"/lib/libodbccr.a "$z"/lib/libodbc.la "$z"/lib/libodbcinst.la \
  "$z"/lib/libodbccr.la "$z"/lib/pkgconfig/odbccr.pc
for p in isql iusql odbcinst dltest slencheck odbc_config; do rm -f "$z/bin/$p"; done
rmdir "$z/bin"
rm -rf "$z/etc" "$z/share"
# nothing shared or libtool-made left (zig-toolchain configure's
# --disable-shared already leaves the shared libraries out)
for f in "$z"/lib/*.la "$z"/lib/*.so* "$z"/lib/*.dylib; do
  [ ! -e "$f" ] || { echo "zig-unixodbc: unexpected $f" >&2; exit 1; }
done
# no build path in the installed headers (unixodbc_conf.h has the
# compiled-in paths: /zig-libs/<dir>/...)
hdrs=(sql.h sqlext.h sqltypes.h sqlucode.h sqlspi.h odbcinst.h odbcinstext.h
  autotest.h uodbc_stats.h uodbc_extras.h unixodbc.h unixODBC/unixodbc_conf.h)
if (cd "$z/include" && grep -lE "${SRC_DIR}|${PREFIX}|${BUILD_PREFIX}" "${hdrs[@]}"); then
  echo "zig-unixodbc: a build path in an installed header" >&2; exit 1
fi
grep -E "^#define SYSTEM_FILE_PATH \"/zig-libs/$(basename "$z")/etc\"$" "$z/include/unixODBC/unixodbc_conf.h" >/dev/null \
  || { echo "zig-unixodbc: unexpected SYSTEM_FILE_PATH:" >&2; grep SYSTEM_FILE_PATH "$z/include/unixODBC/unixodbc_conf.h" >&2; exit 1; }

# odbc.pc and odbcinst.pc (D432), written here: upstream's Libs.private
# is the build's LIBLTDL, LIBICONV (odbc.pc only) and LIBS (-lltdl
# -liconv -lpthread), and odbc.pc's sysconfdir, odbcini and odbcinstini
# variables would name ${prefix}/etc after close-pc, a directory the
# library never reads (the compiled-in path is the neutral
# /zig-libs/<dir>/etc). libltdl and iconv go into Requires (their .pc
# files give -lltdl, -ldl on linux, and -liconv); the thread library stays
# in Libs. Each word of upstream's Libs.private must be accounted for.
# ulen: upstream fills it by running the built odbc_config, which a cross
# build cannot (empty on linux-aarch64 and macOS); every target here is
# LP64 without BUILD_LEGACY_64_BIT_MODE, so SQLULEN is unsigned long
# (sqltypes.h), sizeof SIZEOF_LONG_INT.
sli=$(sed -n -E 's/^#define SIZEOF_LONG_INT ([0-9]+)$/\1/p' "$z/include/unixodbc.h")
[ "$sli" = 8 ] || { echo "zig-unixodbc: SIZEOF_LONG_INT '$sli' in unixodbc.h" >&2; exit 1; }
ulen="-DSIZEOF_SQLULEN=${sli}"
up_ulen=$(printf '%s\n' "$up_pc" | sed -n -E 's/^ulen=(.*)$/\1/p')
case "$up_ulen" in
  ""|"$ulen") ;;
  *) echo "zig-unixodbc: upstream's odbc.pc has ulen '$up_ulen', not '$ulen'" >&2; exit 1 ;;
esac
threads=""
for w in $(printf '%s\n' "$up_pc" | sed -n -E 's/^Libs\.private: *//p'); do
  case "$w" in
    -lltdl|-liconv) ;;
    -lpthread) threads="-lpthread" ;;
    *) echo "zig-unixodbc: unexpected word '$w' in upstream's odbc.pc Libs.private" >&2; exit 1 ;;
  esac
done
for w in $(printf '%s\n' "$up_inst" | sed -n -E 's/^Libs\.private: *//p'); do
  case "$w" in
    -lltdl) ;;
    -lpthread) [ "$threads" = -lpthread ] || { echo "zig-unixodbc: -lpthread in odbcinst.pc only" >&2; exit 1; } ;;
    *) echo "zig-unixodbc: unexpected word '$w' in upstream's odbcinst.pc Libs.private" >&2; exit 1 ;;
  esac
done
pc="$z/lib/pkgconfig"
cat > "$pc/odbc.pc" <<PC
prefix=/zig-libs/$(basename "$z")
exec_prefix=\${prefix}
includedir=\${prefix}/include
libdir=\${prefix}/lib

odbcversion=3
longodbcversion=3.52
ulen=${ulen}

Name: odbc (unixODBC)
Description: unixODBC Driver Manager library
URL: https://www.unixodbc.org
Version: ${PKG_VERSION}
Requires: libltdl iconv
Cflags: -I\${includedir}
Libs: -L\${libdir} -lodbc${threads:+ ${threads}}
PC
cat > "$pc/odbcinst.pc" <<PC
prefix=/zig-libs/$(basename "$z")
exec_prefix=\${prefix}
includedir=\${prefix}/include
libdir=\${prefix}/lib

Name: odbcinst (unixODBC)
Description: unixODBC Configuration Library
URL: https://www.unixodbc.org
Version: ${PKG_VERSION}
Requires: libltdl
Cflags: -I\${includedir}
Libs: -L\${libdir} -lodbcinst${threads:+ ${threads}}
PC
zig-toolchain close-pc "$pc/odbc.pc" "$pc/odbcinst.pc"
echo "zig-unixodbc: odbc.pc:"; cat "$pc/odbc.pc"
echo "zig-unixodbc: odbcinst.pc:"; cat "$pc/odbcinst.pc"
install -Dm644 COPYING "$z/licenses/unixodbc/COPYING"

# bin/odbc_config (D430, as zig-libcurl's curl-config, slice10 D316):
# CRAN's odbc configures through odbc_config first, then pkg-config odbc.
# Upstream's options; --cflags gives upstream's defines (the ones the
# installed unixodbc.h defines, as upstream's program prints them) and
# the closed odbc.pc's Cflags; --libs and --static-libs the closure (a
# static link needs -lltdl and -liconv, which upstream's `-L<libdir>
# -lodbc` leaves out); paths relative to the script's directory
# (zig-libs/<dir>/bin); --odbcini and --odbcinstini the compiled-in
# neutral paths (D431); no --libtool-libs (no .la).
defs=""
for d in HAVE_UNISTD_H HAVE_PWD_H HAVE_SYS_TYPES_H HAVE_LONG_LONG; do
  grep -E "^#define ${d}( 1)?$" "$z/include/unixodbc.h" >/dev/null && defs="${defs} -D${d}"
done
defs="${defs# } -DSIZEOF_LONG_INT=${sli}"
rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
cflags="${defs} $(pkg-config --cflags odbc | rel)"
libs=$(pkg-config --libs odbc | rel)
case "$cflags $libs" in
  *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-unixodbc: a build path in odbc_config's flags: $cflags $libs" >&2; exit 1 ;;
esac
header=""
for d in ${defs}; do
  d=${d#-D}; n=${d%%=*}
  case "$d" in
    *=*) header="${header}#ifndef ${n}\n #define ${n} ${d#*=}\n#endif\n" ;;
    *) header="${header}#ifndef ${n}\n #define ${n}\n#endif\n" ;;
  esac
done
mkdir -p "$z/bin"
{
  echo '#!/bin/sh'
  echo '# odbc_config for zig-unixodbc (slice12 D430): the flags of the static'
  echo '# libodbc.a and its closure, relative to this script (zig-libs/<dir>/bin).'
  echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
  printf 'version="%s"\n' "${PKG_VERSION}"
  printf 'cflags="%s"\n' "$cflags"
  printf 'libs="%s"\n' "$libs"
  printf 'header="%s"\n' "$header"
  printf 'sysconf="%s"\n' "/zig-libs/$(basename "$z")/etc"
  printf 'ulen="%s"\n' "$ulen"
  cat <<'SCRIPT'
usage() {
  printf 'Usage: odbc_config\n\t\t[--prefix]\n\t\t[--exec-prefix]\n\t\t[--include-prefix]\n\t\t[--lib-prefix]\n\t\t[--bin-prefix]\n\t\t[--version]\n\t\t[--libs]\n\t\t[--static-libs]\n\t\t[--cflags]\n\t\t[--odbcversion]\n\t\t[--longodbcversion]\n\t\t[--odbcini]\n\t\t[--odbcinstini]\n\t\t[--header]\n\t\t[--ulen]\n'
}
[ $# -gt 0 ] || { usage >&2; exit 1; }
while [ $# -gt 0 ]; do
  case "$1" in
    --prefix|--exec-prefix) echo "$prefix" ;;
    --include-prefix) echo "$prefix/include" ;;
    --lib-prefix) echo "$prefix/lib" ;;
    --bin-prefix) echo "$prefix/bin" ;;
    --version) echo "$version" ;;
    --libs|--static-libs) echo "$libs" ;;
    --cflags) echo "$cflags" ;;
    --header) printf "$header" ;;
    --odbcversion) echo 3 ;;
    --longodbcversion) echo 3.52 ;;
    --odbcini) echo "$sysconf/odbc.ini" ;;
    --odbcinstini) echo "$sysconf/odbcinst.ini" ;;
    --ulen) echo "$ulen" ;;
    *) usage >&2; exit 1 ;;
  esac
  shift
done
SCRIPT
} > "$z/bin/odbc_config"
chmod 755 "$z/bin/odbc_config"
echo "zig-unixodbc: bin/odbc_config:"; cat "$z/bin/odbc_config"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
