#!/usr/bin/env bash
# OpenBLAS's own Makefile build (D1) with LAPACK in its C translation
# (slice11 D328: NOFORTRAN makes OpenBLAS's Makefile.system set C_LAPACK),
# pthreads and DYNAMIC_ARCH as zig-openblas (D300), static only (D3), into
# the sub-prefix (D2) as liblapack.a and libblas.a, the names Rtools
# ships. zig-toolchain's activation script set ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-lapack: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-lapack: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# TARGET and HOSTCC as zig-openblas (its build.sh says why)
case "${target_platform}" in
  *-64) target=PRESCOTT ;;
  *-aarch64|*-arm64) target=ARMV8 ;;
  *) echo "zig-lapack: no target for ${target_platform}" >&2; exit 1 ;;
esac
hostcc="${zig_bin:-zig} cc"
args=(
  CC="${CC}" AR="${AR}" RANLIB="${RANLIB}" HOSTCC="${hostcc}" CROSS=1
  TARGET="${target}" DYNAMIC_ARCH=1 BINARY=64
  USE_THREAD=1 USE_OPENMP=0 NUM_THREADS=64 NO_AFFINITY=1
  NO_LAPACKE=1 NOFORTRAN=1 NO_SHARED=1
  PREFIX="${z}"
)
# win-arm64: no SME kernels (zig-openblas's build.sh says why)
case "${target_platform}" in win-arm64) args+=(NO_SME=1) ;; esac
grep -q '^C_LAPACK = 1$' Makefile.system || { echo "zig-lapack: Makefile.system no longer sets C_LAPACK for NOFORTRAN" >&2; exit 1; }
make -j"${CPU_COUNT:-2}" "${args[@]}" libs
# LAPACK into the same archive, after libs: one make for both runs the two
# targets in parallel and both write libopenblas.a (an archive without the
# BLAS core, omega 2026-12-21)
make -j"${CPU_COUNT:-2}" "${args[@]}" netlib
a=$(ls libopenblas*.a | grep -v '^libopenblas\.a$' | head -1 || true)
[ -n "$a" ] || a=libopenblas.a
[ -f "$a" ] || { echo "zig-lapack: no archive" >&2; ls -la >&2; exit 1; }
echo "zig-lapack: archive $a, $(wc -c < "$a") bytes, $(llvm-ar t "$a" | wc -l) members"
mkdir -p "$z/lib/pkgconfig"
install -m644 "$a" "$z/lib/liblapack.a"
install -m644 "$a" "$z/lib/libblas.a"

# the names the archive must define: the reference LAPACK and BLAS
# routines float and R packages call (Fortran interface), and the CBLAS
# entry points
# (the list once into a file: grep -q on a pipe would end llvm-nm early,
# and pipefail would count that as a miss)
llvm-nm --defined-only --extern-only --format=just-symbols "$z/lib/liblapack.a" 2>/dev/null | sed 's/^_//' | sort -u > _defined
missing=
for n in sgemm_ dgemm_ sgesv_ dgesv_ sgetrf_ sgetri_ spotrf_ spotri_ ssyevd_ ssyevr_ sgesdd_ sgeqrf_ sormqr_ strtrs_ \
         dsyevr_ dgesdd_ zgesv_ cgesv_ dgeqp3_ slamch_ dlamch_ ilaenv_ xerbla_ cblas_sgemm cblas_dgemm; do
  grep -qx "$n" _defined || missing="$missing $n"
done
echo "zig-lapack: $(wc -l < _defined) defined names in liblapack.a"
[ -z "$missing" ] || { echo "zig-lapack: liblapack.a lacks:$missing" >&2; exit 1; }

# the system libraries: OpenBLAS's extralib for this configuration (the
# openblas.pc the Makefile would install; one of each)
make "${args[@]}" PREFIX="$PWD/_inst" install > /dev/null
# (without -defaultlib:<lib>: an MSVC linker word OpenBLAS's Makefile adds
# on Windows, which zig's GNU-style driver does not act on; win-arm64's
# -ladvapi32, the library it names, comes from close-pc --libs below)
extralib=$(sed -n 's/^extralib=//p' _inst/lib/pkgconfig/openblas.pc | tr ' ' '\n' | sed '/^-defaultlib:/d' | awk 'NF && !s[$0]++' | tr '\n' ' ' | sed 's/ $//')
echo "zig-lapack: extralib '${extralib}'"
writepc() { # <name> <library> <description>
  cat > "$z/lib/pkgconfig/$1.pc" <<EOF
prefix=$z
libdir=\${prefix}/lib

Name: $1
Description: $3
Version: ${PKG_VERSION}
URL: https://github.com/OpenMathLib/OpenBLAS
Libs: -L\${libdir} -l$2
Libs.private: ${extralib}
EOF
}
writepc lapack lapack "LAPACK 3.12.0 (C translation) with OpenBLAS's BLAS and CBLAS, static (liblapack.a)"
writepc blas blas "OpenBLAS's BLAS and CBLAS with LAPACK 3.12.0 (C translation), static (libblas.a)"
case "${target_platform}" in
  win-arm64) zig-toolchain close-pc --libs "-ladvapi32" "$z/lib/pkgconfig/lapack.pc" "$z/lib/pkgconfig/blas.pc" ;;
  *) zig-toolchain close-pc "$z/lib/pkgconfig/lapack.pc" "$z/lib/pkgconfig/blas.pc" ;;
esac
cat "$z/lib/pkgconfig/lapack.pc" "$z/lib/pkgconfig/blas.pc"

install -Dm644 lapack-netlib/LICENSE "$z/licenses/lapack/LICENSE"
install -Dm644 LICENSE "$z/licenses/lapack/LICENSE-OpenBLAS"
# the notices of the OpenBLAS code in liblapack.a and libblas.a that
# LICENSE-OpenBLAS (the OpenBLAS Project's BSD-3-Clause) does not cover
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
    || { echo "zig-lapack: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
notice driver/others/openblas_get_parallel.c 2 29 'Copyright (c) 2013 Martin Koehler, grisuthedragon@users.github.com' 'USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/openblas_get_parallel-LICENSE
cmp -s <(sed -n '1,27p' kernel/arm64/dot.c) <(sed -n '1,27p' kernel/arm64/dot_kernel_asimd.c) \
  || { echo "zig-lapack: kernel/arm64/dot_kernel_asimd.c no longer has dot.c's notice" >&2; exit 1; }
{
  echo "(kernel/arm64/dot_kernel_asimd.c has the notice of kernel/arm64/dot.c)"
  notice kernel/arm64/dot.c 2 26 'Copyright (c) 2017, The OpenBLAS Project' 'USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
  echo
  notice kernel/arm64/dot_kernel_sve.c 2 26 'Copyright (c) 2023, The OpenBLAS Project' 'THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
} > _lic/arm64-dot-LICENSE
[ "$(grep -c '^Copyright (c) 2022, Arm Ltd$' _lic/arm64-dot-LICENSE)" = 2 ] \
  || { echo "zig-lapack: arm64-dot-LICENSE lacks the Arm Ltd copyright lines" >&2; exit 1; }
sme="kernel/arm64/sgemm_direct_arm64_sme1.c kernel/arm64/sgemm_direct_alpha_beta_arm64_sme1.c
kernel/arm64/sgemm_direct_sme1_2VLx2VL.S kernel/arm64/sgemm_direct_sme1_preprocess.S
kernel/arm64/ssymm_direct_alpha_beta_arm64_sme1.c kernel/arm64/ssyrk_direct_alpha_beta_arm64_sme1.c
kernel/arm64/ssyr2k_direct_alpha_beta_arm64_sme1.c kernel/arm64/strmm_direct_arm64_sme1.c"
{
  for f in $sme; do
    case "$(sed -n 2p "$f")" in
      ' Copyright (c) '*'Qualcomm '*) ;;
      *) echo "zig-lapack: $f line 2 is not a Qualcomm copyright line" >&2; exit 1 ;;
    esac
    [ "$(sed -n 3p "$f")" = ' SPDX-License-Identifier: BSD-3-Clause-Clear' ] \
      || { echo "zig-lapack: $f line 3 is not the BSD-3-Clause-Clear SPDX line" >&2; exit 1; }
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
install -Dm644 GotoBLAS_00License.txt "$z/licenses/lapack/GotoBLAS_00License.txt"
for n in openblas_get_parallel-LICENSE arm64-dot-LICENSE qualcomm-sme-LICENSE; do
  install -Dm644 "_lic/${n}" "$z/licenses/lapack/${n}"
done
# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
