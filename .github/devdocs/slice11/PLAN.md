# Slice 11: grpc (zig-c-ares, zig-grpc) and LAPACK (zig-lapack)

Branch: feat-slice11. Interface: CONTRACT.md section 2. Decisions
continue at D327 (D325 and D326 are slice10 follow-ups, branch
fix-slice10-followups); findings are S11-F1 onward.

## Why

r-zig-pixi's build 19 Windows tier (just-works, 2026-12-20: 849 of 897
packages ok, 0 unexpected) left two Windows rows that need a library the
zig-* set does not have:

- float 0.3-4 (single precision matrices; pbdMPI and the other pbdR
  packages depend on it): src/Makevars.ucrt links `-llapack -lblas
  $(FLIBS)`. Rtools ships reference liblapack.a and libblas.a with the
  single precision routines R's Rlapack does not have. On linux and macOS
  float's configure builds what it needs.
- bigrquerystorage 1.3.1: configure (unix) and Makevars.win run `protoc`
  and `grpc_cpp_plugin` on its 13 .proto files at install time, link
  `pkg-config --libs grpc++ protobuf`, and on Windows copy
  share/grpc/roots.pem. grpc is also missing on linux and macOS (the
  build 19 linux and macOS tables).

## Decisions

| id | question | options | chosen | why | who |
|---|---|---|---|---|---|
| D327 | grpc for bigrquerystorage (S11-F1, S11-F2) | a * zig-c-ares 1.34.9 and zig-grpc 1.71.2 on the zig-* abseil 20250127, protobuf 29.5, re2, openssl and zlib (grpc 1.71 bundles protobuf 29 and abseil 20240722, conda-forge pairs 1.71 with protobuf 29 and abseil 20250127); static libraries, grpc_cpp_plugin for the target (bigrquerystorage runs it, as zig-protobuf ships protoc), share/grpc/roots.pem; gRPC_BUILD_CODEGEN=OFF (no reflection or channelz: their sources are generated at build time, which a cross build cannot run) with patch 0001 still building grpc_cpp_plugin; a build guard that grpc's bundled upb and utf8_range headers equal zig-protobuf's (S11-F3); b grpc 1.7x newer (protobuf 30/31: a zig-protobuf major bump first); c not now | a, user 2026-12-21 (open item 5: "start working on those") | the protobuf and abseil pins already on universe fit 1.71; codegen off keeps the cross build one pass | user |
| D328 | LAPACK for float on Windows (S11-F4) | a * new zig-lapack: a second OpenBLAS 0.3.34 build with LAPACK 3.12.0 in its C translation (NOFORTRAN sets C_LAPACK), the one archive under both Rtools names liblapack.a and libblas.a (+ lapack.pc, blas.pc), all six subdirs; zig-openblas unchanged (BLAS only, D297); b LAPACK in zig-openblas build 2 (libopenblas.a with LAPACK, liblapack.a and libblas.a as copies, the shared libopenblas_zig kept BLAS-only); c reference LAPACK built with flang (D297's plan); d not now | a, user 2026-12-21 | lld-link takes no linker script, so -llapack and -lblas must be real archives; zig-openblas, which R loads at run time, keeps its published contract; C_LAPACK needs no Fortran compiler in libs' toolchain and ties zig-lapack to no flang-rt version (the flang runtime has no stable ABI across LLVM majors) and needs nothing beyond libc and libm for pkg-config users outside R's $(FLIBS). Not because R packages cannot link a Fortran LAPACK: R's $(FLIBS) carries -lflang_rt.runtime under r-zig, and float's Makevars.ucrt uses it | user |

## Findings

**S11-F1 V. grpc's cross build (omega, 2026-12-21).** With
gRPC_BUILD_CODEGEN=ON the build stops at `ninja: error:
'_gRPC_CPP_PLUGIN-NOTFOUND', needed by .../reflection.pb.cc`: in a cross
build CMake looks for protoc and grpc_cpp_plugin on the build machine
(find_program) to generate the reflection and channelz sources. The
libraries bigrquerystorage links (grpc, grpc++, gpr) need no generated
source. Codegen off and patch 0001 (grpc_cpp_plugin under
gRPC_BUILD_GRPC_CPP_PLUGIN alone, its export installed) give both. The
OpenTelemetry plugin's grpcpp_otel_plugin.pc is installed even with the
plugin off; build.sh removes it.

**S11-F2 V. macOS without an SDK (omega, 2026-12-21).** zig's macOS
headers have no CoreFoundation, SystemConfiguration, notify.h or
arpa/nameser.h (slice7 D172). c-ares uses SystemConfiguration only for
two reachability flags and notify.h for three libnotify calls libSystem
defines (zig-c-ares patch 0001: the constants and declarations when the
header is missing). grpc compiles its CFStream event engine on every
Apple target though only iOS (GRPC_CFSTREAM) uses it (zig-grpc patch
0002), and includes arpa/nameser.h though its nameser.h carries the
enums for systems without it (patch 0003). rattler-build's Mach-O
relinking needs install_name_tool, absent on linux: binary_relocation
false, as zig-protobuf (grpc_cpp_plugin loads only the C library). Both
packages then build and pass their tests on all six subdirs.

**S11-F3 V. Two copies of upb (omega, 2026-12-21).** grpc 1.71 builds
its own upb and utf8_range archives (libupb_*_lib.a, libutf8_range_lib.a)
beside zig-protobuf's libupb.a and libutf8_range.a, under the same C
names; `pkg-config --libs grpc++ protobuf` names both. A static link keeps
one definition of each name, from the first archive. That is sound while
the copies are the same code: grpc 1.71.2's third_party/upb and
third_party/utf8_range equal protobuf 29.5's (no file differs). A version
skew would mix two upb versions in one program without a link error. The
guard in zig-grpc's build.sh compares every upb and utf8_range header
zig-protobuf installs with grpc's copy (117 equal on all six subdirs) and
stops the build otherwise; zig-grpc and zig-protobuf move together.
bigrquerystorage's 13 protos: protoc 29.5 and grpc_cpp_plugin generate 14
.cc files, all compile, the generated code with a main links statically
with `pkgconf --libs grpc++ protobuf` and runs (stub, request round
trip), and links as a shared object (linux-64).

**S11-F4 V. LAPACK without Fortran (omega, 2026-12-21).** OpenBLAS
0.3.34's Makefile.system sets C_LAPACK=1 under NOFORTRAN=1; dropping
NO_LAPACK builds LAPACK 3.12.0 from lapack-netlib's C translation (2,067
.c files for its 2,046 .f). Two traps: the reference part is built by
the `netlib` target, not `libs` (without it, undefined slamc3_, slacpy_,
...), and `make libs netlib` in one call runs both in parallel, both
writing libopenblas.a (an archive without the BLAS core); zig-lapack
runs them one after the other. The archive defines sgesv_, spotrf_,
ssyevd_, ssyevr_, sgesdd_, zgesv_, dgeqp3_ and the rest; a smoke of
single and double solves, Cholesky, symmetric eigenvalues and sgemm runs
on linux-64. lld (ELF) takes a linker-script liblapack.a
(`INPUT(-lopenblas)`), lld-link (COFF) does not ("unknown file type"),
so the names are real archives; the second one costs nothing after zstd
(packages 6 to 11 MB). OpenBLAS's extralib on Windows is
`-defaultlib:advapi32`, an MSVC linker word zig's driver does not act
on; zig-lapack leaves it out. The published zig-openblas's win-64
openblas.pc carries it (harmless; to drop at its next build).

**S11-F5 V. Native runs (2026-12-21).** zig-c-ares 1.34.9 _0, zig-grpc
1.71.2 _0 and zig-lapack 0.3.34 _0, every smoke run on the target:
linux-64 (omega), osx-64 (iota, no Rosetta), osx-arm64 (omicron) and
win-64 (delta's win2025 VM); linux-aarch64 and win-arm64 linked and
checked only. grpc's smoke binds an ephemeral loopback port, connects a
channel to it and sees a closed port refuse. protoc 29.5 with
grpc_cpp_plugin generates bigrquerystorage's 14 .cc files natively on
osx-64, osx-arm64 and win-64 (protoc.exe, grpc_cpp_plugin.exe), and
share/grpc/roots.pem is where bigrquerystorage's Makevars.win copies it
from. CRAN float and bigrquerystorage themselves: r-zig-pixi's build 20.
