# slice4: Arrow C++ and the small libraries CRAN packages ask for

Brief written 2026-12-02 on top of main ebd4009 (slice 3 published
2026-11-27, D135 republish 2026-11-30). Interface: CONTRACT.md. Previous
record: slice3/PLAN.md (D130-D135, S3-F1..F12). Decisions here continue
at D136; findings are S4-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal

1. zig-arrow: Apache Arrow C++ 26.0.1, the C++ release of CRAN's arrow
   26.0.1.1, for win-64 and win-arm64 (r-zig-pixi's request,
   2026-12-02, its build 15 b15-stress ST12). CRAN's arrow on Windows
   downloads a libarrow built with Rtools' gcc (libstdc++): on win-64
   the link fails against r-zig's libc++ (`undefined symbol:
   arrow::ChunkResolver::ChunkResolver(std::__1::vector...)`, stress
   row `arrow` windows=fail-abi), and there is no arm64 libarrow
   (windows-aarch64=fail-package). Runs: r-zig-pixi stress 46319790928
   and 46319793297 (2026-11-29).
2. Arrow's missing dependencies as zig-* packages (D136): zig-lz4,
   zig-snappy, zig-re2, zig-utf8proc, zig-thrift.
3. Small libraries that Rtools45 ships and CRAN packages link on
   Windows (D138): zig-libsodium (sodium), zig-oniguruma + zig-jq
   (jqr), zig-fftw (fftwtools, fftw), zig-hiredis (redux), zig-pcre2,
   zig-libxslt (xslt), zig-libgit2 (gert), zig-libssh (ssh).
4. An r-consumer row for each new package's CRAN user, on both Windows
   arches.

One branch (feat-arrow), one PR, one publish, one handover (D137).

## The request (r-zig-pixi, 2026-12-02)

- Arrow C++ 26.0.1 (arrow's tools/check-versions.R accepts the same
  major version, 26), zig 0.17.1, static, libc++ (r-zig-pixi
  CXX-STDLIB.md decision 1), in Library/zig-libs/<triple>, headers in
  include/arrow and include/parquet.
- Closed .pc files (CONTRACT 3, close-pc): arrow, parquet,
  arrow-compute, arrow-acero, arrow-dataset. configure.win calls
  pkg-config without --static, so nothing may stay in a .private field.
  Cflags carry CRAN's static defines: -DARROW_STATIC
  -DARROW_COMPUTE_STATIC -DPARQUET_STATIC -DARROW_DS_STATIC
  -DARROW_ACERO_STATIC.
- lib/cmake/Arrow/ArrowOptions.cmake, which configure.win reads at
  `pkg-config --variable=libdir arrow`/cmake/Arrow/ to enable
  ARROW_PARQUET, ARROW_COMPUTE, ARROW_DATASET, ARROW_ACERO, ARROW_JSON.
- Features: compute, acero, dataset, parquet, csv, json, local
  filesystem. No S3, GCS or Azure in the first build.
- Their side after the publish: zig-arrow in the stress env and a
  Windows row `arrow:ziglibs` without ARROW_USE_PKG_CONFIG=false.
- Check: arrow 26.0.1.1 from CRAN prints "*** Trying Arrow C++ found by
  pkg-config", "**** C++ library version 26.0.1 is supported by R
  version 26.0.1.1", no "ArrowOptions.cmake not found"; smoke
  `nrow(as.data.frame(arrow::arrow_table(x = 1:3))) == 3`.

## Arrow 26.0.1's own pins and CRAN's Windows build

cpp/thirdparty/versions.txt (apache-arrow-26.0.1.tar.gz, sha256
1dd1b6701d9de58a4ed82b107539682f46ef6b9e22747e18e03204125c05a987):
lz4 1.10.0, snappy 1.2.2, re2 2023-03-01, utf8proc 2.10.0, thrift
0.24.0, zstd 1.5.7, brotli 1.2.1, bzip2 1.0.8, zlib 1.3.1, abseil
20250127.0, xsimd 14.2.0, rapidjson 232389d, boost 1.92.0 (thrift's
build only).

ci/scripts/PKGBUILD (CRAN's r-libarrow-windows): ACERO, COMPUTE, CSV,
DATASET, FILESYSTEM, JSON, PARQUET on; GCS and S3 on (out of scope
here); MIMALLOC on, JEMALLOC off; LZ4, RE2, SNAPPY, ZLIB, ZSTD, BROTLI,
BZ2 on; UTF8PROC static (-DUTF8PROC_STATIC); Thrift and Brotli bundled;
CMAKE_UNITY_BUILD off ("some compute functionality segfaults").

Rtools45 (build 6768, x64 tree) versions of this slice's libraries:
lz4 1.10.0, re2 11.0.0 (on abseil), libsodium 1.0.21, fftw 3.3.10
(double, float, long double), hiredis 1.3.0 (+ hiredis_ssl), pcre2
10.47 (8-bit + posix), libxslt 1.1.43 / libexslt 0.8.24, libgit2 1.9.2,
libssh 0.11.3 (libgcrypt), oniguruma 6.9.8, jq 1.7.1. No snappy,
utf8proc or thrift .pc in the tree.

## Decisions

| # | Question | Options | Choice | Reason | Who |
|---|---|---|---|---|---|
| D136 | Arrow's dependencies that we do not package (lz4, snappy, re2, utf8proc, thrift) | A new zig-* packages; B Arrow's bundled builds (ARROW_DEPENDENCY_SOURCE=BUNDLED, downloads during the build); C mix: zig-re2 and zig-thrift, the rest bundled; D record only | A, dated 2026-12-02 | each is pinned, tested and reusable by other packages; arrow's .pc files name them in Requires; no download inside Arrow's CMake | user |
| D137 | Where the work is recorded | A new slice 4 (this file), branch feat-arrow, one PR and one publish; B extend slice 3 | A, dated 2026-12-02 | slice 3 is closed | user |
| D138 | Other libraries in this slice | small C libraries (libsodium, jq + oniguruma, fftw3, hiredis, pcre2, libxslt); libgit2 + libssh; libzmq + libarchive + mimalloc; large stacks (cairo, poppler, ImageMagick, MariaDB) | the first two groups, dated 2026-12-02. The other two go to "Next steps" below | small, self-contained closures on packages we already have; each has a CRAN user on Windows | user |
| D139 | Header-only build inputs (rapidjson and xsimd for Arrow, Boost headers for Thrift) | A pinned sources in the recipe that needs them (url + sha256), not packages; B zig-* header packages; C conda-forge packages in the build env | A, dated 2026-12-02 | they are not linked, nothing outside the build needs them, and A keeps the build offline after the source fetch | my default |
| D140 | Versions | A Rtools45's where it ships the library, else Arrow's pin; B newest upstream | A, dated 2026-12-02. re2: Rtools45's 11.0.0 (2024-07-02) on zig-abseil, not Arrow's 2023-03-01; snappy 1.2.2, utf8proc 2.10.0, thrift 0.24.0 from Arrow's pins | Rtools45 is what CRAN's Windows checks build against; Arrow accepts newer re2 | my default |
| D141 | Crypto backend for libssh (Rtools45: libgcrypt) | A zig-openssl; B libgcrypt + libgpg-error | A, dated 2026-12-02 | as D130 for libssh2: OpenSSL is what Linux, macOS and conda-forge use, and we do not package libgcrypt | my default |
| D142 | Arrow's memory pool | A system allocator only (MIMALLOC off) in the first build; B zig-mimalloc now | A, dated 2026-12-02; mimalloc is a next step | keeps the first build small; R's arrow falls back to the system pool | my default |
| D143 | zig-arrow's recipe test: Arrow 26's headers need C++20 (`std::span`, `std::bit_width`; R's arrow sets CXX_STD = CXX20), pkgtest.zig compiles smoke sources with zig's default standard (S4-F2) | A pkgtest closure checks only, no smoke program; R's arrow in r-consumer is the run-time check; B a `--cxx-std` option in pkgtest.zig; C `-std=c++20` in arrow.pc's Cflags | A, dated 2026-12-02 | B changes the pkgtest.zig every published package carries as a test file, so plan-recipes.py would report all 43 as DIFFERS (R15: bump and republish all); C forces a standard on every consumer. r-consumer installs arrow on both Windows arches and its smoke covers compute, CSV, JSON, Parquet with each codec and a dataset | my default (user may revisit) |
| D144 | Arrow's x86_64 SIMD level | A Arrow's default: ARROW_SIMD_LEVEL SSE4_2 (compile-time) and runtime dispatch up to AVX-512 (ARROW_RUNTIME_SIMD_LEVEL MAX); B NONE (baseline x86-64) | A, dated 2026-12-02 | what CRAN's libarrow uses (its PKGBUILD sets neither); SSE4.2 is in every x86-64 CPU since 2008-2011; win-arm64 uses NEON | my default (user may revisit) |

## Next steps (not in this slice; user 2026-12-02)

- libzmq (clustermq, rzmq), libarchive (archive; on zig-zstd, xz,
  bzip2, lz4, libxml2), mimalloc (Arrow's memory pool, as in CRAN's
  libarrow; D142).
- Large stacks, each its own slice: cairo + pixman + fontconfig (Cairo,
  gdtools), poppler (pdftools), ImageMagick (magick), MariaDB client
  (RMariaDB).
- Arrow's S3, GCS and Azure filesystems.

## Findings

**S4-F1 V. The dependency and small-library recipes (2026-12-02, gamma;
four parallel builders; logs under
/data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s4/<group>/).** Every
recipe builds for win-64 and win-arm64 and passes its recipe test (on
linux: package contents, pkgtest closure and archive checks, the smoke
program linked as a PE image of the arch; nothing has run on Windows
yet). Per package, what is not obvious from the recipe:
- zig-lz4 1.10.0, zig-snappy 1.2.2 (snappy.pc written by the recipe:
  upstream installs none and Arrow then writes an absolute archive path
  into arrow.pc), zig-utf8proc 2.10.0 (patch: upstream's .pc gives
  consumers -DUTF8PROC_EXPORTS, the DLL-building define; now
  -DUTF8PROC_STATIC), zig-re2 2024.07.02 (= tag 2024-07-02, soname
  11.0.0; patch: no prefix= line in re2.pc, and no -pthread),
  zig-thrift 0.24.0 (C++ library only; Boost headers as a build-only
  source, D139; three installed thrift headers include Boost, so a
  consumer of thrift's protocol headers needs Boost headers too: zig-arrow
  brings its own; no installed arrow or parquet header includes thrift).
- zig-simdjson 4.6.4 (Arrow requires it for JSON and Parquet; two
  patches: -DSIMDJSON_EXCEPTIONS=0 in simdjson.pc, as the library is built;
  SIMDJSON_DEVELOPMENT_CHECKS only for Debug, as upstream's own comment
  says, not on every GCC/Clang build). Runtime dispatch: fallback,
  westmere, haswell, icelake on x86_64; arm64 on aarch64.
- zig-uriparser 1.0.2 (Arrow requires it: arrow::util::Uri; -DURI_STATIC_BUILD
  in Cflags as upstream's CMake target has it).
- zig-libsodium 1.0.21 (autotools, --without-pthreads: Windows locks with
  a CRITICAL_SECTION; -ladvapi32 for RtlGenRandom, which upstream asks for
  only by #pragma comment(lib)).
- zig-fftw 3.3.10: double, float, long double, threads combined (as
  Rtools45), SSE2/AVX/AVX2 on x86_64 and NEON on aarch64 for double and
  float (runtime cpuid selection on x86_64; Rtools45 has no SIMD).
- zig-hiredis 1.3.0 with hiredis_ssl on zig-openssl (patch:
  CertOpenSystemStore(0, ...), clang rejects NULL for an HCRYPTPROV).
- zig-oniguruma 6.9.8; zig-jq 1.7.1 (no jq.exe; ships jq.pc requiring
  libjq, as Rtools45, because jqr asks pkg-config for `jq`).
- zig-libxslt 1.1.43 / libexslt 0.8.24 on zig-libxml2.
- zig-pcre2 10.47: 8-, 16-, 32-bit and posix, no JIT (Rtools45's is a
  stub too).
- zig-libssh 0.11.3 on zig-openssl (D141); zig-libgit2 1.9.2: WinHTTP,
  libssh2, PCRE2 (patch: no git2.rc in a static build; zig's rc
  preprocessor fails on it on x86_64, S4-F6).

**S4-F2 V. zig-arrow 26.0.1 (2026-12-02, gamma; s4/arrow/iter*.log,
zig-arrow-win-64.log).** Arrow's CMake with ARROW_DEPENDENCY_SOURCE=SYSTEM
needed, beyond the request's list: zig-simdjson (ARROW_JSON and parquet
force it on) and zig-uriparser (mandatory in core Arrow); both are now
packages. Build-only inputs (D139), each a pinned source in the recipe:
- Boost headers: parquet includes thrift's TProtocol.h; Arrow's policy
  range sets CMP0167 NEW (no FindBoost module), so build.sh writes a
  minimal header-only BoostConfig.cmake and passes Boost_DIR.
- rapidjson: its CMakeLists.txt predates CMake 3.5 (CMake 4 refuses it).
  Arrow's FindRapidJSONAlt fallback runs `cygpath` on any "/" path for a
  WIN32 target (MSYS2), which on linux empties it: the parser.cc compile
  then fails ('rapidjson/error/en.h' file not found). build.sh writes a
  minimal RapidJSONConfig.cmake and passes RapidJSON_DIR.
- xsimd: installed with its CMake into a build-local prefix; xsimd_DIR,
  because find_package's search is re-rooted by the cross toolchain.
- pkgconf in the build env: Arrow asks pkg-config which modules to put in
  arrow.pc's and parquet.pc's Requires; without it, absolute archive paths.

Result (win-64 `zig_3bca3fa_0`; the build string's hash covers variant
keys, not patches, so later builds keep it): libarrow, libarrow_compute, libarrow_acero, libarrow_dataset,
libparquet; no libarrow_bundled_dependencies.a. The .pc files after
close-pc:
- arrow.pc `Requires: snappy libbrotlidec libbrotlienc zlib liblz4 libzstd
  re2 bzip2 liburiparser libutf8proc simdjson`, `Libs: ... -larrow
  -lole32`, `Cflags: -I${includedir} -DARROW_STATIC`. `-lole32`: libarrow.a
  imports CoTaskMemFree, which zig does not link by default and Arrow's
  CMake export does not name (R's configure.win adds it itself; found by
  the S4-F5 review). simdjson is added by build.sh: libarrow.a (36
  undefined simdjson symbols) and libparquet.a (9) need it, but Arrow
  names it only in its CMake export.
- parquet.pc `Requires: arrow thrift`, `-DPARQUET_STATIC`; arrow-compute
  (`-larrow_compute`, `-DARROW_COMPUTE_STATIC`), arrow-acero
  (`-DARROW_ACERO_STATIC`), arrow-dataset (`Requires: arrow-acero
  arrow-compute parquet`, `-DARROW_DS_STATIC`).
- ArrowOptions.cmake: ARROW_PARQUET, COMPUTE, DATASET, ACERO, JSON, CSV
  ON; S3, GCS, MIMALLOC OFF; ARROW_SIMD_LEVEL SSE4_2, runtime MAX (D144).

The recipe test's first smoke program failed to compile: Arrow 26's
installed headers use std::span and std::bit_width (C++20), and pkgtest
compiles with zig's default standard (D143).

**S4-F3 V. CRAN users that cannot take a zig-* library as published
(2026-12-02, CRAN sources read by the builders).**
- gert 2.5.0: no configure.win; Makevars.win always runs tools/winlibs.R,
  which downloads r-windows' libgit2 1.9.1 bundle unless
  `../.deps/libgit2/include/git2.h` exists, and hard-codes `-lgit2 -lssh2
  -lssl -lcrypto -lpcre2-8 -lz -liconv -lwinhttp -lws2_32 -lcrypt32
  -lole32 -lrpcrt4 -lsecur32`. Every name resolves in zig-libs (a gert-like
  DLL links with exactly that list on both arches).
- ssh 0.9.4: winlibs.R checks a wrong path
  (`../.deps/protobuf/include/libssh/libssh.h`) and always downloads
  libssh 0.11.0; its `-DLIBSSH_STATIC -lssh -lcrypto -lz -lpthread
  -lws2_32 -lgdi32 -lcrypt32 -liphlpapi` resolves in zig-libs.
- redux 1.1.5: always downloads hiredis 1.2.0 (tools/winlibs.R) and
  includes `<hiredis.h>`, which needs include/hiredis on the path
  (hiredis.pc gives it; rzig's -idirafter does not).
- fftw 1.0-9: Makevars.win hard-codes `-I$(LIB_FFTW)/include
  -L$(LIB_FFTW)/lib -l fftw3` (`-l` and `fftw3` separate); r-consumer
  shows whether rzig takes that form.
- Taken as published: sodium (pkg-config libsodium), jqr (pkg-config jq),
  xslt (pkg-config libexslt), fftwtools (`-lfftw3 -lm`), arrow
  (pkg-config, D136).
gert, ssh and redux are not in r-consumer's gating list: an install
would succeed on the downloaded bundles and test nothing of ours.
r-zig-pixi's answer (2026-12-02): they stay "downloads its own" in r-zig
build 15; the consumer-side handling (pre-filled .deps, a CRAN patch set,
redux's include dir from hiredis.pc) is their next wave. At their request
r-consumer installs the three once as published, report only
(continue-on-error, step summary), to show whether the download path
works under r-zig today. fftw's separate `-l fftw3`: zig cc takes it and
rzig passes it through unchanged (r-zig-pixi windows.zig tests :547-549;
a win-64 -shared link on their host, rc 0).

**S4-F4 V. xsimd on win-arm64 (2026-12-02).** xsimd 14.2.0's
xsimd_neon_register.hpp includes MSVC's `<arm64_neon.h>` for any `_WIN32`
arm64 target; clang for aarch64-windows-gnu has only `<arm_neon.h>`:
`fatal error: 'arm64_neon.h' file not found` in bpacking_simd_128.cc,
cpu_info.cc, ... Patch 0001 (zig-arrow, on the xsimd source) takes the
MSVC header only under MSVC proper.

**S4-F5 V. Review of the branch (2026-12-02, an independent read of the
diff, the built win-64 packages' undefined symbols against zig's default
MinGW libraries, and the CRAN sources of arrow 26.0.1.1, sodium, jqr,
xslt, fftwtools, fftw).** Fixed:
1. smoke.R asked arrow_info()$capabilities for "csv", which has no flag:
   `all(caps)` NA, an ERROR for any libarrow. Dropped (read_csv_arrow
   checks CSV).
2. write_dataset() calls dplyr (ExecPlan$Build), a Suggests of arrow that
   r-consumer does not install. The dataset is now written file by file
   (hive partitions) and read with open_dataset().
3. arrow.pc lacked -lole32 (S4-F2); the recipe test now requires it.
4. The report-only gert/ssh/redux step ran under bash -e, so a failed
   install skipped its summary line: `set +e`.
5. CONTRACT 4 said every package is -mcpu=baseline; zig-arrow's SSE4_2
   (D144) and thrift's Boost headers are now recorded there.
6. zig-arrow shipped share/arrow/gdb and share/doc/arrow: removed and
   asserted absent.
7. CONTRACT 2's lib/cmake list now names the slice-4 packages.
8. libgit2.pc now names advapi32 and user32, libssh.pc advapi32 and shell32
   (zig links them by default; CONTRACT 3 asks for them).
9. smoke.R's arrow_info() print is guarded, so a broken arrow does not
   end the script before the other packages.
10. zig-uriparser removes bin/ and share/ as the others do.
Checked and fine: the R smoke expressions against each package's API, the
install-log greps, every recipe's conventions, variants keys, build order,
sed/grep edits (each checked), static defines, the other closures, no
build paths, the patches and DESIGN's licence table.

**S4-F6 V. zig-toolchain notes from the builders (2026-12-02).**
- FFTW bakes `$CC $CFLAGS` into a public string (FFTW_CC); the
  activation's `-ffile-prefix-map=<build dir>=.` puts a build path into
  libfftw3.a. zig-fftw's build.sh drops the word from config.h. Any
  library that embeds CFLAGS would hit this.
- zig rc on x86_64 fails on libgit2's git2.rc: `malloc.h:138:10: fatal
  error: 'mm_malloc.h' not found` (the resource preprocessor lacks
  clang's resource headers). zig-libgit2 builds no resource in its static
  archive. r-zig-pixi confirmed it (2026-12-02): zig rc 0.17.1 (both
  zigs) with `/:auto-includes gnu` fails on any .rc that includes
  <stdlib.h> or <malloc.h>, for x64 and arm64; `/i <zig lib dir>/include`
  fixes it. rzig's windres runs exactly that command, so the fix there is
  theirs to schedule.
- zig-openssl's libcrypto.a needs zlib (c_zlib.obj); CMake's FindOpenSSL
  does not add it, so libssh's OpenSSL feature probes failed silently
  (KDF and chacha20 dropped) until build.sh passed `-lz` to the probe
  links.

**S4-F7 V. zig-libgit2 failed in PR #16's CI on the runner's pkg-config (2026-12-02).**
CI run 46830686268: the cross jobs built and tested every slice-4 recipe
on both arches until zig-libgit2, the last one, which stopped at
configure (both arches). The test, r-consumer and build-number alignment
jobs then failed because those packages were missing.
```
-- Found PkgConfig: /usr/bin/pkg-config (found version "2.5.1")
-- Checking for module 'libssh2'
--   Found libssh2, version 1.11.1
CMake Error at cmake/FindPkgLibraries.cmake:17 (message):
  could not resolve bcrypt
```
Cause: rattler-build keeps the system directories on the build PATH.
FindPkgConfig finds the GitHub runner's /usr/bin/pkg-config, which the
recipe does not declare. gamma has no system pkg-config, so the local
builds took libgit2's FindLibSSH2 path. libgit2's find_pkglibraries
resolves every -l of libssh2.pc with find_library and stops at a Windows
system library (-lbcrypt) that has no file in the prefix.
Fix: build.sh passes `-DPKG_CONFIG_EXECUTABLE=false`. A preset
variable skips the search, and FindPkgConfig drops an executable whose
--version fails, so the build behaves the same on every host:
`Could NOT find PkgConfig`, then `Found LibSSH2: .../libssh2.a`. Rebuilt
on gamma for win-64 and win-arm64: tests pass, and the build strings are
unchanged (zig_ae30236_0, zig_5301188_0). The repro did not work with a
pkg-config shim earlier on PATH, because rattler-build drops non-system
PATH entries. So the evidence for the fix is the mechanism and the
configure line above, not a local failing run.
The same CI log shows no other slice-4 recipe using the runner's
pkg-config. zig-arrow uses the pkgconf its recipe declares (pinned exactly in
the build env).

**S4-F8 V. zig-fftw's smoke freed fftw_sprint_plan's string with fftw_free (2026-12-02).**
CI run 46876995423 (head e6ccc8b): every job passed except test win-64,
where 17 packages were tested and 1 failed:
`pkgtest: FAIL fftw-smoke-x86_64.exe: exited with code 116`, with no
output. 116 is 0x74, the low byte of 0xC0000374 (STATUS_HEAP_CORRUPTION).
fftw_sprint_plan returns a plain malloc'd string (api/print-plan.c:33),
and the FFTW manual says to free it with free(). The smoke passed it to
fftw_free. With --with-our-malloc (zig-fftw, as Rtools45),
fftw_free is our_free, which frees the word stored before the pointer.
The library is correct; the test was wrong. win-arm64 passed by chance.
Checked on kappa (win-64) with the CI package's archives: the old smoke
exits -1073740940 (0xC0000374), and the fixed one (free(s)) prints the
plans (sse2-avx-avx2-avx2_128 codelets) and OK. zig-fftw is unchanged,
and R's fftw and fftwtools do not call sprint_plan.

**S4-F9 V. PR #16 CI run 46876995423 (head e6ccc8b), read row by row (2026-12-02).**
- plan: 34 new (the 17 slice-4 packages on both arches, with the build
  strings of the gamma builds), 84 same recipe, none DIFFERS.
- cross win-64 and win-arm64, build-number alignment: success.
- test win-arm64: 17 packages tested, 0 failed; the 16 smoke programs ran
  OK on Windows arm64 (zig-arrow has none, D143). test win-64: 17 tested,
  1 failed, zig-fftw's smoke (S4-F8); the other 15 smoke programs ran OK.
- r-consumer win-64 and win-arm64: all 30 INSTALL rows ok, including
  arrow 26.0.1.1, sodium 1.4.0, jqr 1.4.0, xslt 1.5.1, fftwtools 0.9.11
  and fftw 1.0.9 (fftw's `-l fftw3` form works on both arches). arrow's
  log: `*** Trying Arrow C++ found by pkg-config` and
  `C++ library version 26.0.1 is supported by R version 26.0.1.1`. Every
  SMOKE row is PASS: 76 on win-64 and 74 on win-arm64 (the two RPostgres
  server rows run on win-64 only). The new rows on both arches: arrow
  (codecs, parquet round trip with each codec, compute/csv/json/dataset),
  sodium, jqr, xslt, fftwtools and fftw.
- Download-path packages (report only, download path, not zig-*):
  win-64 gert 2.5.0 ok, ssh 0.9.4 ok, redux 1.1.5 ok; win-arm64 ssh ok,
  redux ok, and gert FAILED. gert itself was not the cause: its
  dependency zip failed when it downloaded rwinlib's zip.exe from GitHub
  (`HTTP status was '503 Service Unavailable'`, a network error).

**S4-F10 V. The slice-4 publish (2026-12-02).** PR #16 merged (main
45a9989). Its last PR run, 46915812430 on 7edd8d8, passed every job.

There were two runs on main:
- Push run 46935564406 (the merge, 18:05:21Z) passed every job and
  skipped publish, as S3-F9 expects: it was created before
  `CONDA_PUBLISH` was set.
- Dispatch run 46972177040 (21:14:30Z) published. Per-row results:
  - test: 17 packages tested and 0 failed on each subdir; the 16 smoke
    programs ran OK on each (zig-arrow has none, D143);
  - r-consumer: the 30 zig-* installs ok on both subdirs, with the
    packages from the run's channel and r-zig build 14;
  - smoke: 76/76 PASS on win-64 and 74/74 on win-arm64;
  - download path (report only): gert, ssh and redux ok on win-64. On
    win-arm64, ssh and redux are ok and gert FAILED, the third time, each
    for the same reason (below);
  - publish: zig-toolchain was "published, same recipe", the 34 slice-4
    files were "new", and the upload check reported "verified on
    universe: 34 of 34".

All 17 packages are in universe's win-64 and win-arm64 repodata (17 per
subdir, checked with `curl -L`: universe answers 303 to the storage
host, so a check without -L sees no file). The build strings are the
ones in S4-F9's plan row and the zig-arrow recipe tests:

| package | version | win-64 | win-arm64 |
|---|---|---|---|
| zig-arrow | 26.0.1 | zig_3bca3fa_0 | zig_6fd7b4f_0 |
| zig-lz4 | 1.10.0 | zig_57e2c18_0 | zig_ab293f7_0 |
| zig-snappy | 1.2.2 | zig_d430834_0 | zig_a112d13_0 |
| zig-utf8proc | 2.10.0 | zig_7a4aeb4_0 | zig_0bc3244_0 |
| zig-re2 | 2024.07.02 | zig_2874abb_0 | zig_645c66d_0 |
| zig-thrift | 0.24.0 | zig_5d1b15c_0 | zig_4a887b9_0 |
| zig-simdjson | 4.6.4 | zig_2ef8ef2_0 | zig_07b6e72_0 |
| zig-uriparser | 1.0.2 | zig_abe3a05_0 | zig_436a616_0 |
| zig-libsodium | 1.0.21 | zig_53f5356_0 | zig_08ea668_0 |
| zig-fftw | 3.3.10 | zig_33d6499_0 | zig_9d95bf9_0 |
| zig-hiredis | 1.3.0 | zig_7eb89f0_0 | zig_9637308_0 |
| zig-oniguruma | 6.9.8 | zig_4f2cd2a_0 | zig_3f55b3f_0 |
| zig-jq | 1.7.1 | zig_22c8083_0 | zig_f02c4a6_0 |
| zig-libxslt | 1.1.43 | zig_c0d279a_0 | zig_c28ce7c_0 |
| zig-pcre2 | 10.47 | zig_3f024c7_0 | zig_2608fdf_0 |
| zig-libssh | 0.11.3 | zig_cc83c40_0 | zig_cbe7a2f_0 |
| zig-libgit2 | 1.9.2 | zig_ae30236_0 | zig_5301188_0 |

`CONDA_PUBLISH` was deleted after the run. The strings went to
r-zig-pixi-ed the same day. They checked all 17 in both subdirs'
repodata, and zig-arrow's 11 zig-* dependencies. Their next step is
zig-arrow in their Windows stress env (the `arrow:ziglibs` row, their
ST12), after their build 15 (r-zig-pixi PR #61).

gert on win-arm64 (download path, not zig-*): CRAN's zip package
downloads https://github.com/rwinlib/zip/blob/master/zip.exe?raw=true
(tools/getzipexe.R) and got `HTTP status was '503 Service Unavailable'`.
That happened in all three runs on win-arm64, while win-64 passed. The
failure is not specific to arm64. r-zig-pixi-ed saw the same 503 on an
x64 runner (their stress job 143309599437, 2026-12-02 10:43Z). From a
host that is not a runner, the URL answers 302, then 200 (3 of 3). So it
is github.com refusing some hosted-runner requests on that redirect.
Their decision, recorded in their build-15 DECISIONS.md: no code change;
rerun only a job that fails on it. A cached zip.exe is a possible next
wave item. Nothing to do here: the download-path step is report only.
