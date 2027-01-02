#!/usr/bin/env bash
# zig-msmpi (slice13 MPI-D7, MPI-D8): the MS-MPI SDK as Rtools45 ships it
# (MXE's msmpi.mk on MSYS2's mingw-w64-msmpi files at d7d54d1): mpi.h and
# an import library for the system's msmpi.dll, made with dlltool from
# msmpi.def as msmpi.mk does (`dlltool -k -d msmpi.def.x86_64 -l
# libmsmpi.a`). DLLTOOL is the toolchain's wrapper (zig dlltool, the
# target's machine). No Fortran header or modules and no compiler wrappers
# (Rtools45's mpif.h, mpifptr.h, *.mod, mpicc.exe, ...): no R package
# uses them (MPI-D8). Nothing is compiled into a library: the package is
# a header and an import library.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-msmpi: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-msmpi: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
mkdir -p "$z/include" "$z/lib/pkgconfig"
install -m644 mpi.h "$z/include/mpi.h"
# the same names on win-arm64: gendef's x86_64 list has no stdcall
# decoration, and an arm64 msmpi.dll would export the same C names; MS-MPI
# 10.1.1 itself ships x64 and x86 only (MPI-D7)
"${DLLTOOL}" -k -d msmpi.def.x86_64 -l "$z/lib/libmsmpi.a" -D msmpi.dll

# Every function mpi.h declares (MPI_* and PMPI_*, one name per line
# before its open parenthesis) has an import in libmsmpi.a: R packages
# compile against mpi.h and link their own import library from their own
# msmpi.def (Rmpi, pbdMPI, npRmpi, Rhpc), other consumers -lmsmpi.
protos=$(tr -d '\r' < mpi.h | sed -n -E 's/^(P?MPIX?_[A-Za-z0-9_]+)\($/\1/p' | sort -u)
nproto=$(printf '%s\n' "$protos" | wc -l)
[ "$nproto" -gt 600 ] || { echo "zig-msmpi: only $nproto prototypes found in mpi.h" >&2; exit 1; }
imps=$(llvm-nm "$z/lib/libmsmpi.a" 2>/dev/null | sed -n -E 's/^[0-9a-f]* *[A-Z] __imp_(.*)$/\1/p' | sort -u)
missing=$(comm -23 <(printf '%s\n' "$protos") <(printf '%s\n' "$imps"))
[ -z "$missing" ] || { echo "zig-msmpi: no import in libmsmpi.a for:" >&2; printf '%s\n' "$missing" >&2; exit 1; }
echo "zig-msmpi: libmsmpi.a imports all $nproto functions mpi.h declares"

# A DLL linked against libmsmpi.a (as an R package's DLL is linked)
# imports the MPI names it calls from msmpi.dll and nothing else of MPI.
mkdir -p _check
cat > _check/dll.c <<'C'
#include <stddef.h>
#include <mpi.h>
__declspec(dllexport) int check(void) {
  int r = 0, n = 0;
  MPI_Init(NULL, NULL);
  MPI_Comm_rank(MPI_COMM_WORLD, &r);
  MPI_Comm_size(MPI_COMM_WORLD, &n);
  MPI_Finalize();
  return r + n;
}
C
"${CC}" -shared -O2 -I"$z/include" _check/dll.c -L"$z/lib" -lmsmpi -o _check/check.dll
imports=$(llvm-readobj --coff-imports _check/check.dll)
for f in MPI_Init MPI_Comm_rank MPI_Comm_size MPI_Finalize; do
  printf '%s\n' "$imports" | awk -v f="$f" '/Name: msmpi.dll/{m=1} /Name: /&&!/msmpi.dll/{m=0} m&&$0~"Symbol: "f" "{ok=1} END{exit !ok}' \
    || { echo "zig-msmpi: check.dll does not import $f from msmpi.dll:" >&2; printf '%s\n' "$imports" >&2; exit 1; }
done
echo "zig-msmpi: a DLL linked with -lmsmpi imports MPI_Init, MPI_Comm_rank, MPI_Comm_size, MPI_Finalize from msmpi.dll"

# msmpi.pc (written here, as MSYS2's package writes one; Rtools45 has none):
# -lmsmpi; no define (pbdMPI's -DMSMPI_NO_DEPRECATE_20 only silences
# deprecation warnings)
cat > "$z/lib/pkgconfig/msmpi.pc" <<PC
prefix=/zig-libs/$(basename "$z")
includedir=\${prefix}/include
libdir=\${prefix}/lib

Name: msmpi
Description: Microsoft MPI SDK: mpi.h and the import library for the system's msmpi.dll
URL: https://github.com/microsoft/Microsoft-MPI
Version: ${PKG_VERSION}
Cflags: -I\${includedir}
Libs: -L\${libdir} -lmsmpi
PC
zig-toolchain close-pc "$z/lib/pkgconfig/msmpi.pc"
echo "zig-msmpi: msmpi.pc:"; cat "$z/lib/pkgconfig/msmpi.pc"
install -Dm644 LICENSE.txt "$z/licenses/msmpi/LICENSE.txt"
install -Dm644 COPYRIGHT-mpich.txt "$z/licenses/msmpi/COPYRIGHT-mpich.txt"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
