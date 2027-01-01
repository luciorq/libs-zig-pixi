#!/usr/bin/env bash
# Redland's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), on
# zig-raptor2, zig-rasqal and zig-sqlite from the host env. Only librdf.a,
# its headers and the recipe's redland.pc: not rdfproc,
# redland-db-upgrade, redland-config, redland-src-config, Redland.i, the
# man pages or the gtk-doc pages.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-redland: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-redland: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# REDLAND_STATIC on Windows: librdf.h marks every function dllexport
# while the library builds (LIBRDF_INTERNAL) and dllimport for its users
# unless it is defined; linux and macOS ignore it. redland.pc carries it
# for consumers there (raptor2.pc and rasqal.pc give RAPTOR_STATIC and
# RASQAL_STATIC).
case "${target_platform}" in
  win-*) static=-DREDLAND_STATIC ;;
  *) static= ;;
esac
# raptor2, rasqal and sqlite3 through pkg-config (the build env's
# pkgconf, PKG_CONFIG_LIBDIR the host sub-prefix).
# --disable-modular (REDLAND-D6): the storages are compiled into librdf.a;
# modular storages are shared objects librdf loads with libltdl, which a
# static library cannot provide (Rtools45's lib/redland/*.a modules are
# never loaded). libltdl is then not linked (LTDL_INIT's convenience copy
# is configured but not built or installed).
# --enable-storages: memory, hashes, trees and file are always there;
# sqlite is the one persistent store (zig-sqlite). --with-bdb=no,
# --with-mysql=no, --with-postgresql=no, --with-virtuoso=no and
# --with-threestore=no: none of them, and no search of the build
# machine's /usr for db.h, mysql_config, pg_config, ODBC or 3store-config.
mkdir -p _build && cd _build
CFLAGS="-O2 ${static:+${static} }${CFLAGS}" zig-toolchain configure ../configure \
  --disable-modular --enable-storages="memory file hashes trees sqlite" \
  --with-sqlite=yes --with-bdb=no --with-mysql=no --with-postgresql=no \
  --with-virtuoso=no --with-threestore=no --disable-gtk-doc
grep -E '#define (STORAGE_[A-Z]+|MODULAR_LIBRDF|HAVE_LOCAL_[A-Z0-9]+_DIGEST|HAVE_BDB_HASH|WITH_THREADS|HAVE_MKSTEMP|HAVE_MKTEMP|HAVE_TMPNAM) ' src/rdf_config.h || true
# what this package promises (REDLAND-D6)
for d in STORAGE_MEMORY STORAGE_HASHES STORAGE_TREES STORAGE_FILE STORAGE_SQLITE HAVE_LOCAL_MD5_DIGEST HAVE_LOCAL_SHA1_DIGEST; do
  grep -E "^#define ${d} 1$" src/rdf_config.h >/dev/null \
    || { echo "zig-redland: configure did not enable ${d} (see config.log)" >&2; exit 1; }
done
for d in MODULAR_LIBRDF HAVE_BDB_HASH STORAGE_MYSQL STORAGE_POSTGRESQL STORAGE_VIRTUOSO STORAGE_TSTORE; do
  ! grep -E "^#define ${d} " src/rdf_config.h >/dev/null \
    || { echo "zig-redland: configure enabled ${d}" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}" -C src librdf.la
# automake's per-part install targets: the archive and the headers
# (include/redland.h, librdf.h, rdf_*.h); `make install` would also build
# and install rdfproc, redland-db-upgrade, redland-config, Redland.i,
# redland.pc (below), the man pages and the gtk-doc pages
make -C src install-libLTLIBRARIES install-includeHEADERS DESTDIR="${ZIG_LIBS_DESTDIR}"
up_pc=$(cat redland.pc)
cd ..
echo "zig-redland: upstream redland.pc:"; printf '%s\n' "$up_pc"

# lib<n>.a only: no libtool archive (no shared library is built, the
# .so/.dylib removal is a guard). The recipe test checks that this
# package has neither bin/ nor share/ files.
rm -f "$z"/lib/librdf.la "$z"/lib/librdf.so* "$z"/lib/librdf*.dylib

# redland.pc, written here: upstream's Requires.private names raptor2
# and rasqal with version ranges; its Libs.private is configure's LDFLAGS
# and LIBRDF_LIBS: sqlite3.pc's pkg-config --libs, with the host
# sub-prefix as an absolute -L path, and the system libraries configure
# added. raptor2, rasqal and sqlite3 go into Requires (the range configure
# enforces, rasqal <= 0.9.99, is within zig-rasqal's x.x.x run_exports
# pin here, REDLAND-D10);
# each word of upstream's Libs.private must be a word of their closure or
# a system library, which stays in Libs. Upstream's plugindir and swig
# variables go: no modules, no Redland.i.
req="raptor2 rasqal sqlite3"
closure=" $(pkg-config --libs ${req}) "
sys=""
for w in $(printf '%s\n' "$up_pc" | sed -n -E 's/^Libs\.private: *//p'); do
  case "$closure" in *" $w "*) continue ;; esac
  case "$w" in
    -lm|-lpthread|-ldl) case " $sys " in *" $w "*) ;; *) sys="${sys} $w" ;; esac ;;
    *) echo "zig-redland: upstream redland.pc names '$w', which ${req}'s closure lacks" >&2; exit 1 ;;
  esac
done
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/redland.pc" <<PC
prefix=/zig-libs/$(basename "$z")
exec_prefix=\${prefix}
libdir=\${prefix}/lib
includedir=\${prefix}/include

have_raptor2_api=1

Name: Redland RDF API Library
Description: Redland RDF API and triple store library
URL: https://librdf.org/
Version: ${PKG_VERSION}
Requires: ${req}
Libs: -L\${libdir} -lrdf${sys}
Cflags: -I\${includedir}${static:+ ${static}}
PC
zig-toolchain close-pc "$pc/redland.pc"
echo "zig-redland: redland.pc:"; cat "$pc/redland.pc"
for f in LICENSE.txt COPYING.LIB COPYING LICENSE-2.0.txt NOTICE; do
  install -Dm644 "$f" "$z/licenses/redland/$f"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
