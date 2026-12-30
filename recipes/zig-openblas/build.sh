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
# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
