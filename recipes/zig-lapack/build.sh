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
# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
