#!/usr/bin/env bash
# OpenBLAS's own Makefile build (D1), BLAS and CBLAS only (slice10 D297:
# NO_LAPACK, no Fortran), pthreads (D300), DYNAMIC_ARCH, into the
# sub-prefix (D2). The Makefile builds the static libopenblas.a; this
# script then links the one shared library R's BLAS dispatcher loads
# (CONTRACT "zig-openblas", slice8 D275), libopenblas_zig.{so.0,0.dylib,dll},
# from that archive with an export list per OS: OpenBLAS's own
# gensymbol list, cut to the names the archive defines. OpenBLAS's
# linux link would export every global (kernels included).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-openblas: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-openblas: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# TARGET: the kernels of the common code and the fallback core. x86_64
# PRESCOTT (SSE3, the lowest core of OpenBLAS's x86_64 DYNAMIC_ARCH list,
# as conda-forge's and numpy's builds), aarch64 ARMV8. DYNAMIC_ARCH adds
# every core's kernels, chosen by the CPU when the library loads.
case "${target_platform}" in
  *-64) target=PRESCOTT ;;
  *-aarch64|*-arm64) target=ARMV8 ;;
  *) echo "zig-openblas: no target for ${target_platform}" >&2; exit 1 ;;
esac
# HOSTCC builds getarch, which runs on the build machine: zig's native cc
# (never the system's compiler)
hostcc="${zig_bin:-zig} cc"
args=(
  CC="${CC}" AR="${AR}" RANLIB="${RANLIB}" HOSTCC="${hostcc}" CROSS=1
  TARGET="${target}" DYNAMIC_ARCH=1 BINARY=64
  USE_THREAD=1 USE_OPENMP=0 NUM_THREADS=64 NO_AFFINITY=1
  NO_LAPACK=1 NO_LAPACKE=1 NOFORTRAN=1 NO_SHARED=1
  PREFIX="${z}"
)
# win-arm64: no SME kernels. kernel/Makefile builds them on Windows with
# clang's --aarch64-stack-hazard-size=0, which zig cc refuses, and they
# would never run there: support_sme1() has no Windows branch (returns 0),
# so get_coretype() never picks ARMV9SME or VORTEXM4 on Windows
case "${target_platform}" in win-arm64) args+=(NO_SME=1) ;; esac
make -j"${CPU_COUNT:-2}" "${args[@]}" libs
make "${args[@]}" install
# the archive's name is the upstream one (link-time users: -lopenblas)
a="$z/lib/libopenblas.a"
[ -f "$a" ] || { echo "zig-openblas: no $a" >&2; ls -la "$z/lib" >&2; exit 1; }
# upstream installs libopenblasp-r<version>.a with libopenblas.a -> it;
# one real file under the plain name
if [ -L "$a" ]; then t=$(readlink -f "$a"); rm -f "$a"; mv "$t" "$a"; fi
rm -f "$z"/lib/libopenblas_*.a "$z"/lib/*.so* "$z"/lib/*.dylib "$z"/bin/*.dll 2>/dev/null || true

# the export list: gensymbol's names for this configuration (the same
# make variables), on macOS's form (one _name per line)
make -C exports "${args[@]}" osx.def
sed 's/^_//' exports/osx.def | sort -u > _names.all
llvm-nm --defined-only --extern-only --format=just-symbols "$a" 2>/dev/null \
  | sed 's/^_//' | sort -u > _names.defined
comm -12 _names.all _names.defined > _names
echo "zig-openblas: $(wc -l < _names) of $(wc -l < _names.all) gensymbol names defined in libopenblas.a"
comm -23 _names.all _names.defined > _names.missing
if [ -s _names.missing ]; then echo "zig-openblas: gensymbol names not in the archive:"; tr '\n' ' ' < _names.missing; echo; fi

case "${target_platform}" in
  linux-*)
    so=libopenblas_zig.so.0
    { echo '{ global:'; sed 's/$/;/' _names; echo 'local: *; };'; } > _openblas_zig.map
    "${CC}" -shared -o "$z/lib/$so" \
      -Wl,--whole-archive "$a" -Wl,--no-whole-archive \
      -Wl,-soname,"$so" -Wl,--version-script,_openblas_zig.map -lpthread -lm
    ln -sf "$so" "$z/lib/libopenblas_zig.so" ;;
  osx-*)
    so=libopenblas_zig.0.dylib
    # zig's Mach-O linker takes neither -all_load nor an exported-symbols
    # list (it links with -force_load but exports every global). So: the
    # archive's objects into one relocatable object (-r; the calls between
    # them resolved there), every global but the export list made local in
    # it (llvm-objcopy), and the dylib linked from that object. Members
    # are extracted by name, so no two may share one.
    rm -rf _objs; mkdir _objs
    llvm-ar t "$a" > _members
    [ -z "$(sort _members | uniq -d)" ] || { echo "zig-openblas: duplicate member names in $a:" >&2; sort _members | uniq -d >&2; exit 1; }
    (cd _objs && llvm-ar x "$a")
    sed 's|^|_objs/|' _members > _objs.rsp
    "${CC}" -r -o _openblas_all.o @_objs.rsp
    sed 's/^/_/' _names > _openblas_zig.exp
    llvm-objcopy --keep-global-symbols=_openblas_zig.exp _openblas_all.o
    "${CC}" -dynamiclib -o "$z/lib/$so" _openblas_all.o -install_name "@rpath/$so"
    ln -sf "$so" "$z/lib/libopenblas_zig.dylib" ;;
  win-*)
    so=libopenblas_zig.dll
    # the .def from the same names (gensymbol's win2k form also adds the
    # no-underscore and upper-case aliases; R takes the Fortran names)
    { echo "LIBRARY $so"; echo EXPORTS; sed 's/^/\t/' _names; } > _openblas_zig.def
    # DllMain: gotoblas_init on attach, gotoblas_quit on detach (upstream's
    # DLL links it too). Its thread-detach branch needs SMP and USE_TLS;
    # USE_TLS is off (OpenBLAS's default), so OpenBLAS's own CFLAGS would
    # compile the same code as these
    "${CC}" -O2 -I. -c -o _dllinit.o exports/dllinit.c
    syslibs=
    case "${target_platform}" in win-arm64) syslibs=-ladvapi32 ;; esac
    "${CC}" -shared -o "$z/lib/$so" _openblas_zig.def _dllinit.o \
      -Wl,--whole-archive "$a" -Wl,--no-whole-archive \
      -Wl,--out-implib,"$z/lib/libopenblas_zig.dll.a" ${syslibs}
    rm -f "$z"/lib/*.pdb ;;
esac

# openblas.pc (the static archive) and openblas_zig.pc (the shared
# library), written here: OpenBLAS's own has no prefix= line, which
# close-pc needs to make it relocatable, and repeats its extralib words
# ("-lm -lpthread -lm -lpthread"). The system libraries are OpenBLAS's
# extralib, each once, without -defaultlib:<lib> (an MSVC linker word
# OpenBLAS's Makefile adds on Windows, which zig's GNU-style driver does
# not act on, as zig-lapack; slice11 S11-F4). win-64's archive imports
# kernel32 names only (zig's default); win-arm64's -ladvapi32 (the
# registry reads of patch 0002) comes from close-pc --libs below.
pcf="$z/lib/pkgconfig/openblas.pc"
[ -f "$pcf" ] || { echo "zig-openblas: no openblas.pc" >&2; exit 1; }
cat "$pcf"
extralib=$(sed -n 's/^extralib=//p' "$pcf" | tr ' ' '\n' | sed '/^-defaultlib:/d' | awk 'NF && !s[$0]++' | tr '\n' ' ' | sed 's/ $//')
echo "zig-openblas: extralib '${extralib}'"
writepc() { # <file> <name> <library> <description>
  cat > "$1" <<EOF
prefix=$z
libdir=\${prefix}/lib
includedir=\${prefix}/include
openblas_config=USE_64BITINT= DYNAMIC_ARCH=1 NO_CBLAS= NO_LAPACK=1 NO_LAPACKE=1 NO_AFFINITY=1 USE_OPENMP=0 ${target} MAX_THREADS=64
version=${PKG_VERSION}

Name: $2
Description: $4
Version: \${version}
URL: https://github.com/OpenMathLib/OpenBLAS
Libs: -L\${libdir} -l$3
Libs.private: ${extralib}
Cflags: -I\${includedir}
EOF
}
writepc "$pcf" openblas openblas "OpenBLAS, optimized BLAS and CBLAS (static library)"
writepc "$z/lib/pkgconfig/openblas_zig.pc" openblas_zig openblas_zig "OpenBLAS shared library for R's BLAS dispatcher (libopenblas_zig)"
case "${target_platform}" in
  win-arm64) zig-toolchain close-pc --libs "-ladvapi32" "$pcf" "$z/lib/pkgconfig/openblas_zig.pc" ;;
  *) zig-toolchain close-pc "$pcf" "$z/lib/pkgconfig/openblas_zig.pc" ;;
esac
cat "$pcf" "$z/lib/pkgconfig/openblas_zig.pc"

install -Dm644 LICENSE "$z/licenses/openblas/LICENSE"
# the notices of the code in libopenblas.a and libopenblas_zig that
# LICENSE (the OpenBLAS Project's BSD-3-Clause) does not cover
# (slice13 D437): GotoBLAS2, whose driver/, interface/ and kernel/ sources
# carry "Copyright 2009, 2010 The University of Texas at Austin"
# (BSD-2-Clause, GotoBLAS_00License.txt); Martin Koehler's
# driver/others/openblas_get_parallel.c (BSD-3-Clause); Arm Ltd's dot
# kernels kernel/arm64/dot.c, dot_kernel_asimd.c (the same notice as dot.c)
# and dot_kernel_sve.c (BSD-3-Clause; aarch64 only); and Qualcomm's SME
# direct kernels (kernel/arm64/*_sme1.c, sgemm_direct_sme1_*.S; ARMV9SME,
# aarch64 only, not win-arm64: NO_SME=1), whose headers carry only their
# copyright line and "SPDX-License-Identifier: BSD-3-Clause-Clear":
# Qualcomm's notice is those two lines of each file (slice13 D443: no
# file of the OpenBLAS tarball, nor of OpenBLAS's develop branch on
# 2026-12-31, has a BSD-3-Clause-Clear text with Qualcomm's name; the
# SPDX template text, with its [Owner Organization] placeholders, is not
# shipped as is), followed by the licence's text: the recipe's
# BSD-3-Clause-Clear.txt is text/BSD-3-Clause-Clear.txt of SPDX's
# license-list-data v3.29.0
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/BSD-3-Clause-Clear.txt,
# sha256 4495ed59005765e600a16457dc52a2d39757dbfeae081e68b59fe7c177c78589);
# its template owner lines (3-4) are left out and [Owner Organization]
# reads as the copyright holders above (D443). The Arm and Qualcomm
# notices are installed on every subdir (one file list), though their
# code is compiled only on the aarch64 subdirs (D443).
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-openblas: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
notice driver/others/openblas_get_parallel.c 2 29 'Copyright (c) 2013 Martin Koehler, grisuthedragon@users.github.com' 'USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/openblas_get_parallel-LICENSE
cmp -s <(sed -n '1,27p' kernel/arm64/dot.c) <(sed -n '1,27p' kernel/arm64/dot_kernel_asimd.c) \
  || { echo "zig-openblas: kernel/arm64/dot_kernel_asimd.c no longer has dot.c's notice" >&2; exit 1; }
{
  echo "(kernel/arm64/dot_kernel_asimd.c has the notice of kernel/arm64/dot.c)"
  notice kernel/arm64/dot.c 2 26 'Copyright (c) 2017, The OpenBLAS Project' 'USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
  echo
  notice kernel/arm64/dot_kernel_sve.c 2 26 'Copyright (c) 2023, The OpenBLAS Project' 'THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
} > _lic/arm64-dot-LICENSE
[ "$(grep -c '^Copyright (c) 2022, Arm Ltd$' _lic/arm64-dot-LICENSE)" = 2 ] \
  || { echo "zig-openblas: arm64-dot-LICENSE lacks the Arm Ltd copyright lines" >&2; exit 1; }
sme="kernel/arm64/sgemm_direct_arm64_sme1.c kernel/arm64/sgemm_direct_alpha_beta_arm64_sme1.c
kernel/arm64/sgemm_direct_sme1_2VLx2VL.S kernel/arm64/sgemm_direct_sme1_preprocess.S
kernel/arm64/ssymm_direct_alpha_beta_arm64_sme1.c kernel/arm64/ssyrk_direct_alpha_beta_arm64_sme1.c
kernel/arm64/ssyr2k_direct_alpha_beta_arm64_sme1.c kernel/arm64/strmm_direct_arm64_sme1.c"
{
  for f in $sme; do
    case "$(sed -n 2p "$f")" in
      ' Copyright (c) '*'Qualcomm '*) ;;
      *) echo "zig-openblas: $f line 2 is not a Qualcomm copyright line" >&2; exit 1 ;;
    esac
    [ "$(sed -n 3p "$f")" = ' SPDX-License-Identifier: BSD-3-Clause-Clear' ] \
      || { echo "zig-openblas: $f line 3 is not the BSD-3-Clause-Clear SPDX line" >&2; exit 1; }
    printf '%s, lines 2-3:\n' "$f"
    sed -n '2,3p' "$f"
  done
  echo
  echo "The headers above name their licence by its SPDX identifier,"
  echo "BSD-3-Clause-Clear; OpenBLAS ${PKG_VERSION} has no copy of its text. Its text"
  echo "(SPDX License List v3.29.0), with [Owner Organization] read as the"
  echo "copyright holders named above:"
  echo
  clear="${RECIPE_DIR}/BSD-3-Clause-Clear.txt"
  [ "$(sed -n 3p "$clear")" = 'Copyright (c) [xxxx]-[xxxx] [Owner Organization]' ] \
    || { echo "BSD-3-Clause-Clear.txt line 3 is not the template owner line" >&2; exit 1; }
  sed -e '3,4d' -e 's/\[Owner Organization\]/the copyright holders named above/' "$clear"
} > _lic/qualcomm-sme-LICENSE
install -Dm644 GotoBLAS_00License.txt "$z/licenses/openblas/GotoBLAS_00License.txt"
for n in openblas_get_parallel-LICENSE arm64-dot-LICENSE qualcomm-sme-LICENSE; do
  install -Dm644 "_lic/${n}" "$z/licenses/openblas/${n}"
done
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
zig_notices "$z/licenses/openblas"
# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
