#!/usr/bin/env bash
# MPICH's own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104), for
# linux and macOS (slice13 MPI-D1). The library libmpi.a, its headers,
# mpich.pc, the Rmpi/pbdMPI library names (MPI-D3), Hydra's mpiexec with
# its proxy (MPI-D5) and a recipe-written mpicc (MPI-D15); no Fortran, C++
# bindings, ROMIO, hwloc or GPU support (MPI-D2, MPI-D4), not upstream's
# compiler wrappers (MPI-D6).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-mpich: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-mpich: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# MPI-D2: ch3:nemesis (shared memory within a host, TCP between hosts):
# MPICH's device that needs no fabric library (ch4 needs libfabric or
# UCX), with its dataloop datatype engine (ch3's default, no yaksa).
# --with-hwloc=no: no topology library in libmpi.a or Hydra (MPICH's
# default would embed hwloc, whose hwloc_* names are not prefixed; MPI-D4);
# Hydra then has no process binding (-bind-to). No GPU support (cuda, hip,
# ze: none probed). --disable-romio: no MPI-IO (no R package calls
# MPI_File_*; MPI-D2). --disable-fortran --disable-cxx: C API only.
# --with-pm=hydra: mpiexec (MPI-D5). --disable-doc: no man pages.
# PYTHON: rattler-build sets it to the host prefix's python, which does
# not exist (no python in this recipe); MPICH's configure only runs Python
# to generate the Fortran bindings, and with PYTHON unset and no python on
# PATH it warns and goes on (confdb/aclocal_misc.m4 PAC_CHECK_PYTHON)
unset PYTHON
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" zig-toolchain configure ../configure \
  --with-device=ch3:nemesis --with-pm=hydra \
  --disable-fortran --disable-cxx --disable-romio --disable-doc \
  --with-hwloc=no --without-cuda --without-hip --without-ze \
  --disable-dependency-tracking
# `mpiexec -info` prints two strings Hydra's configure compiles in:
# HYDRA_CC, configure's "$CC $CPPFLAGS $CFLAGS $LDFLAGS $LIBS", where the
# activation's CFLAGS has -ffile-prefix-map=<build dir>=. (the flag is
# dropped, as zig-fftw's FFTW_CC), and HYDRA_CONFIGURE_ARGS_CLEAN, the
# arguments MPICH's configure passed to Hydra's (CFLAGS with that flag,
# CPPFLAGS with the build tree's include directories), which becomes
# MPICH's own configure arguments (mpichinfo.h MPICH_CONFIGURE_ARGS_CLEAN,
# what libmpi.a reports). Without the edits mpiexec.hydra holds the build
# path. libmpi.a's compiler string (MPICH_COMPILER_CC) takes the wrapper
# flags, not CFLAGS.
h=src/pm/hydra/hydra_config.h
sed -i -E '/^#define HYDRA_CC /s/ -ffile-prefix-map=[^ "]*//' "$h"
args=$(sed -n -E 's/^#define MPICH_CONFIGURE_ARGS_CLEAN (".*")$/\1/p' src/include/mpichinfo.h)
case "$args" in
  \"--build=*\") ;;
  *) echo "zig-mpich: unexpected MPICH_CONFIGURE_ARGS_CLEAN: $args" >&2; exit 1 ;;
esac
awk -v a="$args" '/^#define HYDRA_CONFIGURE_ARGS_CLEAN /{print "#define HYDRA_CONFIGURE_ARGS_CLEAN " a; next} {print}' "$h" > "$h.new"
mv "$h.new" "$h"
if grep -E "^#define (HYDRA_CC|HYDRA_CONFIGURE_ARGS_CLEAN) .*(file-prefix-map|${SRC_DIR})" "$h"; then
  echo "zig-mpich: a build path in hydra_config.h" >&2; exit 1
fi
grep -E '^#define (HYDRA_CC|HYDRA_CONFIGURE_ARGS_CLEAN) ' "$h"
# LDFLAGS=-s for make only: the programs (Hydra's) are linked without
# debug information, which would carry zig's libc start files' and the
# build directory's paths (as zig-xz's xz, slice8 S8-F6, D233); libmpi.a is
# an archive, and configure's LDFLAGS (none: hwloc is off) stay out of
# mpich.pc
for m in Makefile src/pm/hydra/Makefile; do
  grep -E '^LDFLAGS = *$' "$m" >/dev/null \
    || { echo "zig-mpich: LDFLAGS in $m is not empty:" >&2; grep -E '^LDFLAGS' "$m" >&2; exit 1; }
done
make -j"${CPU_COUNT:-2}" LDFLAGS=-s
make install DESTDIR="${ZIG_LIBS_DESTDIR}" LDFLAGS=-s
cd ..
echo "zig-mpich: installed:"; (cd "$z" && find . -type f -o -type l | sort)
echo "zig-mpich: upstream mpich.pc:"; cat "$z/lib/pkgconfig/mpich.pc"

# Programs (MPI-D5, MPI-D6): Hydra's mpiexec.hydra, its mpiexec and mpirun
# links and hydra_pmi_proxy stay: a singleton's MPI_Comm_spawn runs
# `mpiexec` from PATH, and mpiexec starts hydra_pmi_proxy from its own
# directory. Not shipped: the compiler wrappers mpicc, mpicxx, mpic++ (they
# compile in the build's compiler and paths; the R packages configure
# through paths or env vars, MPI-D6), mpichversion, mpivars, parkill (a
# perl script), hydra_nameserver and hydra_persist (MPI_Publish_name
# across jobs and persistent proxies; no R package needs them), and
# etc/mpixxx_opts.conf (the C++ wrapper's options).
for p in mpicc mpicxx mpic++ mpichversion mpivars parkill hydra_nameserver hydra_persist; do
  rm -f "$z/bin/$p"
done
rm -f "$z/etc/mpixxx_opts.conf" "$z"/lib/*.la
rmdir "$z/etc"
for p in mpiexec mpirun; do
  [ "$(readlink "$z/bin/$p")" = mpiexec.hydra ] \
    || { echo "zig-mpich: bin/$p is not a link to mpiexec.hydra" >&2; ls -l "$z/bin" >&2; exit 1; }
done
[ "$(cd "$z/bin" && ls | sort | tr '\n' ' ')" = "hydra_pmi_proxy mpiexec mpiexec.hydra mpirun " ] \
  || { echo "zig-mpich: unexpected programs:" >&2; ls -l "$z/bin" >&2; exit 1; }
# MPI-D10: on macOS MPICH's configure finds no weak symbols (Mach-O has no
# aliases, so `#pragma weak MPI_Send = PMPI_Send` does not build) and
# builds the MPI_ functions a second time into libmpi.a next to
# libpmpi.a, which holds the PMPI_ functions and everything else
# (Makefile.am BUILD_PROFILING_LIB); mpich.pc then says -lmpi -lpmpi. The
# two archives are merged into one libmpi.a, as linux's: no member name
# and no defined symbol is in both (checked on the osx-arm64 build), so
# every link line that names libmpi.a or its aliases (MPI-D3) gets the
# whole library, and mpich.pc names -lmpi alone on every OS.
case "${target_platform}" in
  osx-*)
    [ -f "$z/lib/libpmpi.a" ] || { echo "zig-mpich: no libpmpi.a on macOS" >&2; ls -l "$z/lib" >&2; exit 1; }
    mkdir -p _merge
    mapfile -t members < <("${AR}" t "$z/lib/libmpi.a"; "${AR}" t "$z/lib/libpmpi.a")
    dup=$(printf '%s\n' "${members[@]}" | sort | uniq -d)
    [ -z "$dup" ] || { echo "zig-mpich: members in both libmpi.a and libpmpi.a:" >&2; printf '%s\n' "$dup" >&2; exit 1; }
    (cd _merge && "${AR}" x "$z/lib/libmpi.a" && "${AR}" x "$z/lib/libpmpi.a")
    [ "$(ls _merge | wc -l)" -eq "${#members[@]}" ] || { echo "zig-mpich: merge lost members" >&2; exit 1; }
    rm "$z/lib/libmpi.a" "$z/lib/libpmpi.a"
    (cd _merge && "${AR}" rcs "$z/lib/libmpi.a" "${members[@]}")
    # the BSD format with its symbol table, as every macOS archive here
    head -c 200 "$z/lib/libmpi.a" | grep -a -q '__\.SYMDEF' \
      || { echo "zig-mpich: merged libmpi.a has no __.SYMDEF" >&2; exit 1; }
    # strong definitions only (weak and common ones may repeat)
    dupsym=$(llvm-nm -g --defined-only "$z/lib/libmpi.a" 2>/dev/null | awk 'NF==3 && $2 ~ /^[TDBRS]$/ {print $3}' | sort | uniq -d)
    [ -z "$dupsym" ] || { echo "zig-mpich: symbols defined twice in the merged libmpi.a:" >&2; printf '%s\n' "$dupsym" | head >&2; exit 1; }
    sed -i -E '/^Libs:/s/ -lpmpi( |$)/\1/' "$z/lib/pkgconfig/mpich.pc"
    ;;
esac
if grep -E '^Libs: .*-lpmpi' "$z/lib/pkgconfig/mpich.pc"; then echo "zig-mpich: -lpmpi in mpich.pc" >&2; exit 1; fi
# static only: no shared library, no libpmpi.a (ELF builds get the PMPI_
# names as weak symbols in libmpi.a; macOS's is merged above), headers
# mpi.h and mpi_proto.h only (no mpio.h without ROMIO, no mpicxx.h, no
# mpif.h)
[ "$(cd "$z/lib" && ls | sort | tr '\n' ' ')" = "libmpi.a pkgconfig " ] \
  || { echo "zig-mpich: unexpected files in lib/:" >&2; ls -l "$z/lib" >&2; exit 1; }
[ "$(cd "$z/include" && ls | sort | tr '\n' ' ')" = "mpi.h mpi_proto.h " ] \
  || { echo "zig-mpich: unexpected headers:" >&2; ls -l "$z/include" >&2; exit 1; }
# no build path in the archive or the programs (mpichinfo.h's configure
# arguments and compiler line are compiled into libmpi.a)
for f in "$z/lib/libmpi.a" "$z/bin/mpiexec.hydra" "$z/bin/hydra_pmi_proxy"; do
  if grep -a -o -E "rattler-build_[A-Za-z0-9_-]*|/bld/|zig-[a-z]*-cache|${SRC_DIR}|${BUILD_PREFIX}" "$f" | sort -u | grep .; then
    echo "zig-mpich: a build path in $f" >&2; exit 1
  fi
done

# MPI-D3: the library names of the MPICH2 link line Rmpi, npRmpi and
# pbdMPI write (-lmpich -lmpl -lopa, the last one unless pbdMPI's
# --disable-opa): upstream's shared install links libmpich, libmpl and
# libopa to libmpi (Makefile.am install-exec-hook, shared only); here the
# same links for the static archive. A link takes every member it needs
# from the first name (-lmpich); the others add nothing.
for n in mpich mpl opa; do ln -s libmpi.a "$z/lib/lib$n.a"; done

# mpich.pc: upstream's, closed (its Libs: -L${libdir} -lmpi and the thread
# library) and relocatable
zig-toolchain close-pc "$z/lib/pkgconfig/mpich.pc"
echo "zig-mpich: mpich.pc:"; cat "$z/lib/pkgconfig/mpich.pc"

# bin/mpicc (MPI-D6, revised: slice13 MPI-D15): not upstream's wrapper
# (it compiles in the build's compiler and paths) but a POSIX sh script in
# the style of zig-gsl's gsl-config (slice10 D285): the closed mpich.pc's
# flags with every path relative to the script's directory
# (zig-libs/<dir>/bin). CRAN's Rhpc and packages like it ask
# `mpicc -show` (or -compile_info, -link_info) for the flags; a plain call
# runs $MPICH_CC, else $CC, else cc, with them, as upstream's does. No
# mpicxx or Fortran wrapper (the MPI C++ bindings and Fortran are not
# built, MPI-D2).
rel() { sed -e "s|$z/lib/pkgconfig/\.\./\.\.|\${prefix}|g" -e "s|$z|\${prefix}|g"; }
cflags=$(pkg-config --cflags mpich | rel)
libs=$(pkg-config --libs mpich | rel)
case "$cflags $libs" in
  *"${PREFIX}"*|*"${BUILD_PREFIX}"*|*"${SRC_DIR}"*) echo "zig-mpich: a build path in mpicc's flags: $cflags $libs" >&2; exit 1 ;;
esac
case " $libs " in *" -lmpi "*) ;; *) echo "zig-mpich: no -lmpi in mpicc's libs: $libs" >&2; exit 1 ;; esac
{
  echo '#!/bin/sh'
  echo '# mpicc for zig-mpich (slice13 MPI-D15): the flags of the static libmpi.a,'
  echo '# relative to this script (zig-libs/<dir>/bin).'
  echo 'prefix=$(cd "$(dirname "$0")/.." && pwd -P)'
  printf 'cflags="%s"\n' "$cflags"
  printf 'libs="%s"\n' "$libs"
  cat <<'SCRIPT'
cc=${MPICH_CC:-${CC:-cc}}
show= link=yes args=
for a in "$@"; do
  case "$a" in
    -show) show=all ;;
    -compile_info|-compile-info) show=compile ;;
    -link_info|-link-info) show=all ;;
    -c|-E|-S|-M|-MM) link= ; args="$args $a" ;;
    *) args="$args $a" ;;
  esac
done
[ "$show" = compile ] && link=
flags="$cflags"; [ -n "$link" ] && flags="$cflags$args $libs" || flags="$cflags$args"
if [ -n "$show" ]; then echo "$cc $flags"; exit 0; fi
if [ -n "$link" ]; then exec $cc $cflags "$@" $libs; else exec $cc $cflags "$@"; fi
SCRIPT
} > "$z/bin/mpicc"
chmod 755 "$z/bin/mpicc"
sh -n "$z/bin/mpicc"
echo "zig-mpich: mpicc -show: $("$z/bin/mpicc" -show)"
"$z/bin/mpicc" -show | grep -q -- ' -lmpi' \
  || { echo "zig-mpich: mpicc -show lacks -lmpi" >&2; exit 1; }
! "$z/bin/mpicc" -compile_info -c x.c | grep -q -- ' -lmpi' \
  || { echo "zig-mpich: mpicc -compile_info has -lmpi" >&2; exit 1; }
install -Dm644 COPYRIGHT "$z/licenses/mpich/COPYRIGHT"
# json-c, which MPICH builds into libmpi.a (modules/json-c, MIT)
install -Dm644 modules/json-c/COPYING "$z/licenses/mpich/json-c-COPYING"
# Notices that exist only in source-file headers (slice13 D437): uthash,
# utlist and utarray (Troy D. Hanson, BSD-1-Clause), header-only macros
# MPL carries (src/mpl/include; the copies under src/pmi/mpl and
# src/pm/hydra/modules/mpl are the same files), compiled into libmpi.a
# (comm, errhan, mpir_pmi, init_async, ulfm, treealgo, gentran, pmi_v1)
# and into Hydra's programs (hydra.h, options.c, pg.c, pmip_barrier.c);
# and the json-c copyright holders named only in file headers (Yahoo!,
# Hewlett-Packard, Alexandru Ardelean; MIT, "See COPYING"), whose files
# are in libmpi.a (json_tokener.o, printbuf.o, linkhash.o, json_object.o,
# json_object_iterator.o, json_pointer.o).
# nt <file> <first> <last> <text in first> <text in last>: lines
# first-last of a source file after a "==> file (lines a-b) <==" line;
# fails unless the two boundary lines hold the given texts
nt() {
  case "$(sed -n "${2}p" "$1")" in *"$4"*) ;; *) echo "zig-mpich: $1:$2 does not hold '$4'" >&2; exit 1 ;; esac
  case "$(sed -n "${3}p" "$1")" in *"$5"*) ;; *) echo "zig-mpich: $1:$3 does not hold '$5'" >&2; exit 1 ;; esac
  printf '==> %s (lines %s-%s) <==\n' "$1" "$2" "$3"; sed -n "${2},${3}p" "$1"; echo
}
u=src/mpl/include
end_ut='SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
mkdir -p _lic
{ nt "$u/uthash.h" 7 26 'Copyright (c) 2003-2017, Troy D. Hanson' "$end_ut"
  nt "$u/utlist.h" 7 26 'Copyright (c) 2007-2011, Troy D. Hanson' "$end_ut"
  nt "$u/utarray.h" 7 26 'Copyright (c) 2008-2011, Troy D. Hanson' "$end_ut"; } > _lic/uthash-NOTICE
j=modules/json-c
{ nt "$j/json_tokener.c" 11 13 ' * Copyright (c) 2008-2009 Yahoo! Inc.' 'mit-license.php)'
  nt "$j/printbuf.c" 11 13 ' * Copyright (c) 2008-2009 Yahoo! Inc.' 'mit-license.php)'
  nt "$j/linkhash.c" 6 6 ' * Copyright (c) 2009 Hewlett-Packard' 'Hewlett-Packard'
  nt "$j/json_object.c" 6 6 ' * Copyright (c) 2009 Hewlett-Packard' 'Hewlett-Packard'
  nt "$j/json_object_iterator.c" 5 5 '* Copyright (c) 2009-2012 Hewlett-Packard' 'Hewlett-Packard'
  nt "$j/json_pointer.c" 2 5 ' * Copyright (c) 2016 Alexandru Ardelean.' 'the MIT license. See COPYING for details.'; } > _lic/json-c-NOTICE
install -Dm644 _lic/uthash-NOTICE "$z/licenses/mpich/uthash-NOTICE"
install -Dm644 _lic/json-c-NOTICE "$z/licenses/mpich/json-c-NOTICE"

# zig's runtime notices (slice13 D442; this block is the same in every
# recipe that ships a program or a shared library): each one statically
# holds zig's compiler_rt (MIT, zig's LICENSE) and, for a Windows target,
# mingw-w64's C runtime start-up code (crt2.o or dllcrt2.o and parts of
# libmingw32 and libmingwex: ZPL-2.1 and the other notices of
# libc/mingw/COPYING). libc++, libc++abi and libunwind, linked into the
# C++ ones, are Apache-2.0 WITH LLVM-exception, whose exception waives
# the notice requirement for compiled object form: not shipped. Both
# texts come from the zig that built the package (lib_dir of `zig env`,
# taken relative to the current directory when not absolute):
# <lib_dir>/libc/mingw/COPYING (in the ziglang.org archive and in
# conda-forge's zig) and <lib_dir>/../LICENSE (in the archive only).
# Where that LICENSE is absent (conda-forge's zig), the recipe's
# zig-LICENSE is installed instead: zig 0.17.1's LICENSE, the file
# zig-x86_64-linux-0.17.1/LICENSE of
# https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
# sha256 5c537d6853e005298a285d508cff9ac7192cea23576c840d485b2b586a7ff177;
# where it is present, the two must be equal. zig_notices <dir>:
# <dir>/zig-LICENSE on every subdir, <dir>/mingw-w64-COPYING on win-64
# and win-arm64 only; zig's lib dir is left in $zig_lib.
zig_notices() {
  zig_lib=$("${ZIG_BIN:-zig}" env | sed -n 's/^ *\.lib_dir = "\(.*\)",$/\1/p')
  case "$zig_lib" in
    "") echo "${PKG_NAME}: no lib_dir in zig env" >&2; exit 1 ;;
    /*) ;;
    *) zig_lib="$PWD/$zig_lib" ;;
  esac
  local zl="${RECIPE_DIR}/zig-LICENSE" mc="$zig_lib/libc/mingw/COPYING"
  if [ -f "$zig_lib/../LICENSE" ]; then
    cmp "$zig_lib/../LICENSE" "$zl" || { echo "${PKG_NAME}: $zig_lib/../LICENSE differs from $zl" >&2; exit 1; }
    zl="$zig_lib/../LICENSE"
  fi
  grep -qx 'The MIT License (Expat)' "$zl" || { echo "${PKG_NAME}: $zl is not zig's licence" >&2; exit 1; }
  install -Dm644 "$zl" "$1/zig-LICENSE"
  case "${target_platform}" in
    win-*)
      grep -qF 'Zope Public License (ZPL) Version 2.1' "$mc" || { echo "${PKG_NAME}: $mc is not mingw-w64's COPYING" >&2; exit 1; }
      install -Dm644 "$mc" "$1/mingw-w64-COPYING"
      ;;
  esac
}
zig_notices "${ZIG_LIBS_PREFIX}/licenses/mpich"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
