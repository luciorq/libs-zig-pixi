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
| D329 | Undeclared build tools (S11-F6; r-zig-pixi just-works F98: zig-libcurl's build.sh runs `pkg-config` for bin/curl-config, its build requirements have no pkgconf) | a * audit every recipe; declare each tool a build uses (directly or through CMake, meson or configure) in its build requirements, at that recipe's next build number (no rebuild now: a changed recipe needs a bump, D96); a fence so a build cannot fall back on the caller's tools; b zig-libcurl only, at its next build; c in the workspace base (P76) | a, user 2026-12-22 ("1") | the build script's PATH is $BUILD_PREFIX/bin, $PREFIX/bin, then the caller's whole PATH (probe: pixi's default env with 137 programs, the user's own tool dirs, a runner's /usr/local/bin), all outside the recipe and its hash | user |
| D330 | How the fence works and its default mode | a * .github/scripts/fence.sh runs rattler-build with PATH=<stubs>:/usr/bin:/bin; one stub per program of the caller's PATH outside the system dirs and per build tool a base /usr/bin may hold (pkg-config, perl, python3, make, gcc, bison, ...); a stub logs to $LIBS_ZIG_OUT/fence.log, then runs the real program (LIBS_ZIG_FENCE=report, the default) or exits 127 (strict); strict becomes the default once every recipe's fix is built; b strict now (every unfixed recipe fails to build until bumped); c drop the caller's PATH without stubs (no report, the first missing tool stops the build) | a | report mode changes no package byte (it runs the same programs) and gives the whole audit in one pass; a fixed list keeps base utilities (sh, sed, awk, tar) reachable | mine, 2026-12-22 |
| D331 | Strict mode after the first strict run (S11-F8) | a * strict leaves an undeclared tool absent: PATH is one dir of links to /usr/bin and /bin minus the listed build tools and their triplet and versioned names (x86_64-linux-gnu-gcc, gcc-15, python3.12, *-pkg-config, perl5.40); git stays (rattler-build fetches git sources with it) and GIT_CEILING_DIRECTORIES stops a script's git at $LIBS_ZIG_OUT/bld; report stubs write to the log only, not to stderr; b keep the exit-127 stubs (CMake's FindPkgConfig stops on a pkg-config that is found but fails, so 10 recipes fail that build fine without one); c exempt pkg-config from strict | a | strict then answers the real question (does the build need the tool, do its bytes change without it); a stub's stderr line could reach captured output | mine, 2026-12-22 |
| D332 | The fence's default mode once the strict audit passed (S11-F8) | a * strict now: every recipe builds in strict mode with the S11-F8 fixes, CI builds only bumped recipes, an undeclared tool fails the build; b report default, strict opt-in; c strict on CI only | a, user 2026-12-24 ("1") | report relies on someone reading fence.log | user |
| D333 | How libs takes zig-toolchain-core (P81, relayed by r-zig 2026-12-24; S11-F9) | a * by url and zig hash: toolchain/build.zig.zon names the v0.6.1 tag tarball, build.zig takes b.dependency("zig_toolchain_core").path(...) and passes the url and hash to provenance; toolchain/vendor/ removed; the zig-toolchain recipe adds the tarball as a url source (sha256) at zig-pkg/<hash> and builds with --system zig-pkg (offline, a missing package fails); canonicalize.sh builds core's tool from toolchain/zig-pkg/<hash> after `zig build --fetch`; zig-toolchain 0.4.0 _5; b r-zig's git source (tag) for the recipe; c keep the vendored copy | a; user go for P81 2026-12-24 ("P81 now"), the url source over b: its sha256 fails loudly if the tarball changes, the tag can move under a git source | one copy of core, checked by zig's hash in development and by the sha256 in the recipe; same package hash as r-zig build 20; --fork for local core work | user (P81), libs (source kind) |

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

**S11-F6 V. Undeclared build tools, report mode (omega, 2026-12-22).**
A build script's PATH is `$BUILD_PREFIX/bin:$PREFIX/bin:` and then the
caller's whole PATH (probe recipe): pixi's default env (137 programs:
perl, pkgconf, cmake, openssl, sqlite3, xmllint, conda-forge zig's cc
wrappers, ...), the user's own tool dirs, /usr/bin. Every build-libs
recipe and the noarch one, built through fence.sh in report mode for
linux-64, win-64 and osx-arm64 (284 packages, all ok; 6454 s, 8203 s
and 5904 s per subdir): the payload of 273 equals universe's (the
provenance file's zig-toolchain-core line aside, slice10), zig-openblas
and the slice11 three included. The 9 others differ the same way when
built without the fence (omega's earlier b10 builds), so they are not
the fence's: link-word order in librsvg-2.0.pc (linux-64, win-64) and in
imagemagick's four .pc files (linux-64, win-64); librsvg-2.a, libaom.a
and libx265.a (win-64); libheif's heif_version.h and
libheif-config.cmake (linux-64, osx-arm64, win-64) record the build's
host prefix path (rewritten at install; the canonicalizer does not map
it). These are reproducibility bugs, treated after upload (user,
relayed 2026-12-22). The fence log, per tool (calls) and recipe:
- pkg-config: libcurl (bin/curl-config, D316), proj, libheif, nghttp2,
  grpc, hiredis, libssh, libssh2, icu (its native part), libtiff,
  mariadb-connector-c, thrift, ncurses; pkgconf: fribidi. Most are
  CMake's FindPkgConfig and `--modversion` probes of optional
  dependencies. Several of these recipes list pkgconf for their tests
  only.
- cc (9645 calls; also ld and c++, from gcc): zig itself. With libc
  linked for the native ABI, zig 0.17.1 asks `$CC` or `cc` for the
  system libc (std/zig/LibCDirs.zig, LibCInstallation.findNative:
  `-print-file-name=crt1.o`, `-print-file-name=crtbeginS.o`,
  `-E -Wp,-v -xc /dev/null`) and falls back to its own libc when there
  is none. It ran for icu (6726), ncurses (2308), openblas and lapack
  (144 each), fribidi, gmp, glib and the gpg libraries. meson's build
  machine compiler check also runs cc: cairo, fontconfig, harfbuzz,
  lcms2, libpq, libpsl, librsvg, pango, pixman.
- gfortran: openblas and lapack (OpenBLAS's f_check, `-v ftest2.f`).
- git: aom and x265 (`describe` of a work/.git that is not there), arrow,
  mariadb-connector-c.
- perl: aom (cmake/rtcd.pl generates the rtcd headers), hdf5 and libcurl
  (`-V:version`).
- python, python3: libssh, nghttp2, arrow, thrift (CMake's FindPython).
- objdump (fftw, gmp configure), strip (libpq, `-V`), ar (fribidi).

**S11-F7 V (r-zig-pixi just-works F99, omega, 2026-12-22). When zig runs
the host's cc.** zig 0.17.1 asks the host's C compiler for the system
libc when a compile links libc for the native ABI: a target query with no
os tag, no abi and no glibc version (lib/std Target/Query.zig:403-408,
zig/LibCDirs.zig:34-68, zig/LibCInstallation.zig:252-300, 574-610,
683-703). It falls back to its own libc only when cc exits non-zero,
crashes, cannot find headers or cannot be spawned. Tests (upstream zig
0.17.1, gcc 15.2.0, glibc 2.43): `zig cc h.c` makes the three calls;
`-target x86_64-linux-gnu.2.17`, `-target x86_64-linux-gnu` and
`-target native-native-gnu.2.17` make none; with no cc, or one that exits
127, the build succeeds from zig's own files with other bytes. gmp's line
with zig words after `cc`: the outer zig runs $CC's words with
ZIG_IS_DETECTING_LIBC_PATHS=1, the inner zig sees the variable and hands
its whole command line to `cc`; gcc rejects -target, so the result is the
fallback. ZIG_LIBC does not select zig's own libc (it names a file of
directories). An explicit `-target <arch>-linux-gnu.<glibc>` on the
native compiles removes the calls. r-zig is not affected on linux and
Windows (explicit target on every compile). Prior art, macOS only:
r-zig-pixi b15-release PLAN.md line 933, root build.zig:578-595.

**S11-F8 V. Undeclared build tools, strict mode (omega, 2026-12-22).**
First strict run (every build-libs recipe, linux-64, win-64, osx-arm64;
stubs that exit 127): 14 recipes failed on linux-64 and osx-arm64, 1 on
win-64. zig-libgifski on all three: rattler-build's own `git init` for
the rust-ffmpeg-sys git source met the git stub (D331: git stays). 10
CMake recipes (proj, libtiff, nghttp2, libssh2, libcurl, thrift,
hiredis, libssh, libheif, grpc): FindPkgConfig ran the stub's
`--version`, read its exit 127 and stderr line as a version and stopped
(D331: absent, not failing). Second run, strict with absent tools, the
failed and changed recipes: each build below that passes has the payload
of the report-mode build (libheif's and win-64 libaom.a's known
differences aside, S11-F6). Fixes, each at the recipe's next build
number (D96):
- zig-aom 1: perl (build/cmake/rtcd.pl writes the rtcd headers; the
  build stops without it).
- zig-mariadb-connector-c 5, zig-libcurl 7: pkgconf (build.sh reads the
  library's own .pc Cflags for bin/mariadb_config, bin/curl-config; the
  build stops without it).
- zig-hiredis 4: pkgconf (on osx-arm64 CMake's FindOpenSSL finds
  zig-openssl only through pkg-config; linux-64 and win-64 build without).
- zig-ncurses 5: pkgconf. misc/gen-pkgconfig reads pkg-config's version
  with awk '/0.[0-9][0-9]/' and writes the four .pc files' URL line as a
  comment below 0.17: pkgconf 3.0.11 reads as 0 (`#URL:`), no pkg-config
  as 30 (`URL:`). Published: `#URL:` on linux-64 and osx-arm64 (the
  caller's pkgconf), `URL:` on win-64 (configure looked for
  x86_64-w64-mingw32-pkg-config). Declared, all three write `#URL:`;
  win-64's .pc files change in that line only (cosmetic).
- zig-fribidi 5: `ar = zig ar` in the meson native file (meson looks up
  a static linker for the build machine; the build stops without one).
No change needed: cc, ld, c++, gcc (zig's native libc query, S11-F7:
without a host cc the shipped bytes are equal, the helpers use zig's own
libc), gfortran (OpenBLAS's f_check), python, python3, objdump, strip,
the optional pkg-config probes of the other CMake recipes, git describe
in aom and x265.
Final whole-set strict run with the fence.sh of D331 (triplet and
versioned names absent; 284 packages, all ok; 6173 s, 8015 s, 5654 s):
271 payloads equal the report build. The 13 others: the known
reproducibility bugs (libheif x3, librsvg linux-64 and win-64,
imagemagick win-64, aom and x265 win-64); zig-cmake's licenses/cmake/LINKED
x3 (it names the zig-libcurl build it links: 7 now); win-64 ncurses (the
URL line above); linux-64 libssh.a (kex.c.o). libssh is slice8's S8-F59
again (zig 0.17.1's clang picks kex.c's xmm registers by memory
address), not the fence's: the same `pixi run build zig-libssh linux-64`
from the same source and channel gave either object (10 builds, both
fence.sh versions, 6 of one, 4 of the other), with equal CMakeCache.txt
(the Python path aside), config.h and compile command. D270's mitigation
was in effect: zig-toolchain 0.4.0 _4, SOURCE_DATE_EPOCH=1700000000 from
the activation, the wrapper's trace "address space: set", personality
00040000. So ASLR off makes the choice repeatable for one compile alone
(S8-F60: 30 of 30), not inside a whole build: kex.c's command alone,
with a fresh zig cache each time and an environment padded by 0 to 256
bytes, gave one object 40 of 40 (the environment's size does not pick
it). What else moves the addresses inside a build (thread timing under
load is the candidate) is not measured. A reproducibility bug, treated
after upload. r-zig-pixi (2026-12-24, b16 DECISIONS.md ZT-174, F78, M-20)
has no confirmed flip of one command with SOURCE_DATE_EPOCH set and ASLR
off, and measured nothing under build load on linux; its five
unexplained differences across two build paths (cli, vctrs, mvtnorm,
nloptr, RcppParallel) are candidates for the same repeated-build test. CMake finds a
program in /usr/bin by its own search, outside PATH (FindPython found
/usr/bin/python3.14 for libssh's FindABIMap, which only writes a linker
version script): the fence covers PATH lookups only. Between the runs
conda-forge's libpsl 0.23.3 replaced 0.23.1 in the build env (cmake's
dependency, unpinned); no payload changed with it.

**S11-F9 V. zig-toolchain-core by url and hash (gamma, 2026-12-24).**
`zig fetch --save` of the v0.6.1 tag tarball gives
zig_toolchain_core-0.6.1-VtKvXSwcBwCczrLInEBDEvLP_n18f-zOej8zTRn5GFXN,
r-zig build 20's hash. zig 0.17.1 fetches it to toolchain/zig-pkg/<hash>.
A copy of toolchain/ with the tarball unpacked at zig-pkg/<hash> and the
proxy variables pointing at a closed port builds zig-toolchain with and
without `--system zig-pkg`, byte-identical; the same copy with an empty
zig-pkg fails `package not found` under --system and `server connection
failed` without it (so zig did not fetch in the first two builds). `zig
build test` passes (4/4). canonicalize.sh's new path builds
canonicalize-conda 0.1.0 (libzstd 1.5.7) from toolchain/zig-pkg/<hash>.
v0.6.0..v0.6.1 changes only build.zig.zon's version and README.md.
`zig build test --fork=<core v0.6.1 checkout>` with the closed proxy
passes and creates no zig-pkg/. On omega (strict fence) `pixi run build
zig-toolchain linux-64` builds 0.4.0 _5 with core from the url source
only; its payload against the published _4 differs in
share/zig-toolchain/provenance.txt (the core line: `v0.6.0 tree 4e81...`
-> `<url> hash zig_toolchain_core-0.6.1-VtKv...`) and in
bin/zig-toolchain, which embeds it (every other bin/ entry is a link to
it). The first omega run failed: the toolchain-test task had fetched
toolchain/zig-pkg/, and the path source of the extracted copy (no .git,
so no ignore rules) carried it into the work dir, where the url source
then found its files already there; the path source now excludes
zig-pkg/**.

**S11-F10 I. libs' red CI runs that were not product defects (r-zig
just-works P85, F106, user 2026-12-24 "Same shape, less noise").** r-zig
listed 16 libs runs of 2026-11-24..2026-12-23
(just-works/measure/ci/noise-libs-zig-pixi.tsv). Each against main
b29b0d5:

| run | cause | state |
|---|---|---|
| 45418398647 | win-64 test step 45 min, cold zig cache | closed: the step limit is 180 min, test env setup retried once (build.yml) |
| 45941523863 | zig-libssh2 smoke order | closed: smoke fixed (slice3) |
| 46876995423 | zig-fftw smoke freed with fftw_free | closed: smoke fixed (slice4) |
| 47452500084 | r-consumer Cairo font matching on Windows (win-arm64 and win-64) | closed: check draws instead (S5-F29) |
| 47651399667 | macOS smokes on shared libc++; ftp.gnu.org lost | closed: zig runs without ZIG_LIBCXX (M-16, recipe test); GNU sources list ftpmirror.gnu.org or the project's site |
| 47655700633 | macOS libc++ as above; ncurses console width | closed: both fixed (slice7) |
| 48384614606 | zig-libuv timer bound | closed: smoke fixed (slice8) |
| 48797205711 | which-zig on an empty RECIPES | closed: the step runs only when RECIPES is not empty |
| 48797329710 | the same, merge run | closed: as above |
| 49031588813 | zig-libxslt guard (10 legs), osx-64 artifact download (2), macos-weak on onetbb | closed: guard and macos-weak fixed (S8-F50); record corrected |
| 49117443868 | 82 missed build-number bumps; win-arm64 test 180 min | closed by a local step: `pixi run prepush` (plan, then check-alignment over the local builds against universe) fails on a hash change without a bump; the 180 min cap stays, a full rebuild is the only case |
| 49871781113 | conda-forge zig download timeout, osx-64 | closed: install retried 3 times, test env setup once |
| 50060126546 | plan gate: tests/pkgtest2.zig changed | closed by a local step: `pixi run plan` (new) shows the DIFFERS rows before a push |
| 50117904117 | alignment: zig-libgnurx missed by the bumps | closed as 49117443868: `pixi run prepush` |
| 50180705629 | publish guard on the old build_prefix | closed: guard follows canonicalize.sh's /out (slice10) |
| 50547890290 | zig-libgifski build.sh had no ZIG_BIN line | closed: plan-recipes.py fails on a build.sh without the line |

One source still has a single GNU host: zig-freetype
(download.savannah.gnu.org); a second url goes in at its next build
number (D96). Checked on omega: `pixi run plan` on this tree exits 0 in
315 s (the six #59 recipes "new" while their publish runs); with
zig-zlib's ZIG_BIN line removed it exits 1 "build.sh without the ZIG_BIN
line (which-zig): zig-zlib".

`pixi run prepush` (user 2026-12-24, "Add it now", after r-zig counted
the two alignment runs as noise until a gate exists): the plan task,
then check-alignment over $LIBS_ZIG_OUT against universe without
--expect, on the host that built. A task, not a git hook: pushes go from
gamma, which takes no heavy work, and the plan renders every recipe.
Omega: on the zig-toolchain _5 output it exits 0 ("1 new"); over a
channel with zig-zlib 1.3.1 _4 under another build string it exits 1
("build number _4 is published as zig-zlib-1.3.1-zig_cd6502b_4.conda,
this build is ...: bump build.number"), and _3 fails "below the
published _4".
