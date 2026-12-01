# slice3: libcurl with Rtools45's features, protobuf, libgnurx

Brief written 2026-11-26 on top of main eee907d (slice 2 published
2026-11-25, zig-libcurl build 1 on 2026-11-26, selective CI D129).
Interface: CONTRACT.md. Previous record: slice2/PLAN.md (D102-D129,
S2-F1..F38). Decisions here continue at D130; findings are S3-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal

1. zig-libcurl with Rtools45's features: SFTP/SCP (libssh2), HTTP/2
   (nghttp2), IDN through libidn2 and the public suffix list (libpsl),
   so R packages written against Rtools45's curl get the same behaviour
   and the link names their Makevars.win hard-code resolve.
2. zig-protobuf with its own protoc, so protolite and RProtoBuf build on
   both Windows arches against one protobuf (r-zig-pixi D5: on win-arm64
   protolite failed with the tree's protobuf headers and conda-forge's
   protoc).
3. zig-libgnurx (regex.h, libregex.a), r-zig-pixi's request for its
   build 14 (Rhtslib; r-zig-pixi build14 .github/devdocs/b14-rhtslib/
   PLAN.md F1-F12), so Windows no longer needs the Rtools tree.
4. r-consumer on r-zig build 13 without the D124 LOCAL_SOFT workaround.

One branch (feat-curl-parity), one PR, one publish (user, 2026-11-26).

## What Rtools45 has (build 6768)

From the extracted trees in the r-zig-pixi scratch
(next/probe-rtools-x64/tree, next/probe-rtools/e2e; headers and
closedpc/*.pc), the same on x64 and aarch64:

| Library | Version | Rtools45's build |
|---|---|---|
| libcurl | 8.18.0 | OpenSSL and Schannel, libssh2, nghttp2, libidn2, libpsl, zstd, zlib, brotli |
| libssh2 | 1.11.1 | libgcrypt + libgpg-error, zlib |
| nghttp2 | 1.68.0 | library only, -DNGHTTP2_STATICLIB |
| libidn2 | 2.3.8 | libunistring, libiconv |
| libunistring | 1.4.1 | no .pc |
| libpsl | 0.21.5 | libidn2, libunistring, -DPSL_STATIC |
| protobuf | 29.5 | abseil 20250127, utf8_range, upb, libprotoc, protoc.exe |
| libgnurx | 2.6.1 | MXE; include/regex.h (22162 bytes), libregex.a, libgnurx.a (hard link), no .pc |

Hard-coded link lists in CRAN/Bioconductor sources (read 2026-11-26):
Rhtslib's Makevars.win `-lcurl -lsecur32 [-lnghttp2] [-lpsl] -lbcrypt
-lidn2 -lunistring -liconv -lssl -lcrypto -lz -lcrypt32 -lwsock32
-lwldap32 -lssh2 -lgcrypt -lgpg-error -lws2_32 -lzstd -lregex`; the
rwinlib fallbacks of curl, gert and sf link `-lssh2 -lssl -lcrypto`.
protolite 2.4.0 uses `pkg-config --libs protobuf` and a bare `protoc`
(else it downloads r-windows' protobuf 21.12); RProtoBuf 0.4.28's
Makevars.ucrt uses `pkg-config --libs protobuf` or `-lprotobuf`.

## Decisions

| # | Question | Options | Choice | Reason | Who |
|---|---|---|---|---|---|
| D130 | libcurl parity: libssh2's crypto backend and IDN | libssh2: A zig-openssl; B WinCNG; C libgcrypt + libgpg-error (Rtools45). IDN/PSL: A libpsl, IDN stays WinIDN; B libidn2 + libunistring + libpsl (Rtools45) | libssh2 A, IDN B; new zig-nghttp2, zig-libssh2, zig-libunistring, zig-libidn2, zig-libpsl; zig-libcurl build 2 on them, still Schannel TLS (D126 B); no zig-libgcrypt or zig-libgpg-error. Dated 2026-11-26 | libssh2 on OpenSSL is what Linux, macOS, conda-forge and the rwinlib lists use; libgcrypt is MXE's choice only. libidn2 gives the same IDNA2008 behaviour as Linux and Rtools45 and resolves Rhtslib's -lidn2 -lunistring. Rhtslib's -lgcrypt -lgpg-error are dropped by rzig when they do not resolve (r-zig-pixi H2 a); curl on OpenSSL never calls them | user, after r-zig-pixi's answer (2026-11-26: "go with your plan") |
| D131 | zig-libgnurx (r-zig-pixi build 14 request, H1 a) | A Rtools45's layout: regex.h, libregex.a and the same archive as libgnurx.a, regex.pc; B a POSIX regex from another library (TRE, PCRE2-posix) | A, dated 2026-11-26 | the request; htslib includes <regex.h> and Rtools45 ships MXE's libgnurx | r-zig-pixi request, my default |
| D132 | zig-protobuf | A 29.5 (Rtools45) with protoc.exe; B 29.5 libraries only; C the newest (36.x) | A, dated 2026-11-26. protoc.exe in the sub-prefix's bin/ (native per arch, not Library/bin); protobuf.pc brings the absl_* and utf8_range closure; GNU Cflags only; no PROTOBUF_USE_DLLS | 29.x is the last series before v30 changed C++ descriptor APIs to return absl::string_view; Rtools45's version is what CRAN's Windows checks use; zig-abseil 20250127 is its abseil. r-zig-pixi puts zig-libs/bin on R CMD's PATH in its build 14 | user (asked to follow r-zig-pixi), r-zig-pixi |
| D133 | r-consumer after r-zig build 13 (2026-11-26, LOCAL_SOFT defaults to zig-libs) | A pin *_13, drop the D124 LOCAL_SOFT export; B keep *_12 | A, dated 2026-11-26. Until r-zig build 14, r-consumer puts zig-libs/bin on PATH for protolite's protoc | the workaround's own exit condition (slice2 D124) | my default (D124 said so) |
| D134 | r-consumer after r-zig build 14 (on universe 2026-11-30: `R_ZIG_LIBS/bin` on R CMD's PATH, `build.zig` rcmdEnviron; R_ZIG_FALLBACK_SOFT retired) | A pin *_14, drop the job's zig-libs/bin PATH line, update CONTRACT 6 (and DESIGN's retirement note); B keep *_13 and the PATH line | A, dated 2026-11-30 | D133's own exit condition; the job then tests what users get (protoc found through Rcmd_environ alone; the protolite log grep fails otherwise) | my default (D133 said so) |
| D135 | python and pkgconf unpinned in the build env of zig-libpsl, zig-harfbuzz, zig-libpq, zig-fribidi (python), zig-freetype, zig-libxml2 (pkgconf) (S3-F7 (4); against variants.yaml's R15 rule) | A pin both in variants.yaml at the versions the published builds resolved, `==${{ key }}` in the six recipes, build number 1, republish the six; B keys in variants.yaml only, recipes on their next rebuild; C leave the gap recorded | A, dated 2026-11-30 | one rule for every tool that shapes a package's files; a new conda-forge python or pkgconf can no longer change a package under an unchanged build string; six small rebuilds, dependents not rebuilt (D129 a) | user |

## Findings

**S3-F1 V. zig-libcurl build 1 fixes Rhtslib on win-arm64 (slice2
D128, S2-F35; 2026-11-26, r-zig-pixi stress).** Run 45858117550
(r-zig-pixi 55ce1db, build 13's code, lock cf4b3220532c, Rtools45 tree
still on), windows-11-arm: tree leg 168 ok, conda leg 168 ok; Rhtslib
and Rsamtools ok on both legs (before: `undefined symbol:
if_nametoindex`). Not ok and expected: protolite (a duplicate
`std::__1::bad_function_call` between the r-windows protobuf bundle and
zig's libc++, which zig-protobuf with protoc on PATH replaces, D132),
arrow, rstan's smoke. libs smoke 21/21. Without the tree (r-zig build
14) Rhtslib also needs regex.h: zig-libgnurx (D131).

**S3-F2 V. nghttp2 and libssh2 (2026-11-26, gamma; evidence and logs in
the scratch s3/notes-a.md, a-*.log).** nghttp2 1.68.0 (CMake,
ENABLE_LIB_ONLY, static): its libnghttp2.pc has no -DNGHTTP2_STATICLIB
(the CMake target sets it only as a usage requirement), and nghttp2.h
dllimports every function without it; build.sh appends it to Cflags (as
Rtools45's .pc has it). libssh2 1.11.1 (CMake, CRYPTO_BACKEND=OpenSSL,
ENABLE_ZLIB_COMPRESSION=ON): needs libcrypto only (Requires libcrypto,
zlib); its static .pc kept the .private lines next to the folded public
ones, so close-pc doubled every word: build.sh drops the .private lines
first, as zig-libcurl's does. libssh2.h dllimports only for a DLL build.
The smoke checks the OpenSSL engine, zlib compression, ssh-ed25519,
curve25519-sha256 and aes256-gcm (WinCNG has neither ed25519 nor
curve25519).

**S3-F3 V. libunistring, libidn2, libpsl (2026-11-26, gamma;
s3/notes-b.md).** libunistring 1.4.1 and libidn2 2.3.8 through
`zig-toolchain configure`, libpsl 0.21.5 through meson (only meson
compiles with -DPSL_STATIC and writes it into libpsl.pc; autotools would
dllimport). Duplicate symbols the closure check found and their fixes,
in the new packages only (zig-libiconv, published, unchanged):
`locale_charset` in libunistring.a and libiconv.a (renamed in
libunistring with -Dlocale_charset=libunistring_locale_charset);
libidn2.a's bundled gnulib copies of `_UC_CATEGORY_NONE` and
`locale_charset` (renamed the same way); build.sh checks each with
llvm-nm. libunistring's DLL VERSIONINFO resource breaks zig rc as
libiconv's did (`WOE32_LIBADD=`). libpsl's built-in list embeds the
list's path: `-Dpsl_file=../list/public_suffix_list.dat` keeps the build
path out. Meson's `-Dc_args` replaces the environment's CFLAGS (the
activation's -ffile-prefix-map was lost): build.sh passes ${CFLAGS}
first; any meson recipe that sets c_args needs the same. The DAFSA
generator runs on an unpinned python, as zig-harfbuzz's generators do
(its output depends on the list file only). GPG signatures of all three
tarballs verified.

**S3-F4 V. libgnurx (2026-11-26, gamma; s3/notes-c.md).** regex.c
compiled directly (`$CC -std=gnu99`, one object, as MXE's build gives);
libgnurx.a is a copy of libregex.a (links do not survive extraction
everywhere). regex.h byte-identical to Rtools45's on both arches; the
15 global symbols are exactly Rtools45's libregex.a's; undefined
symbols are C runtime only, so regex.pc has no Requires. htslib 1.18's
hts_expr.c compiles against it for both arches (without it: `'regex.h'
file not found`).

**S3-F5 V. protobuf 29.5 (2026-11-26, gamma; s3/notes-d.md).**
- Patch 0001: port_def.inc enables weak descriptor messages for any
  non-MSVC clang, MinGW included; protoc.exe then failed with `lld-link:
  error: undefined symbol: __start_pb_defaults`. Backport of upstream's
  v31.0 fix (5769732ec0, #20025: `&& !defined(_WIN32)`); 29.6 and 30.0
  lack it. The header is installed, so consumers' generated code sees
  the same guard.
- Patch 0002: utf8_range.c is compiled into both libutf8_range.a and
  libutf8_validity.a (`utf8_range_IsValid` defined twice); utf8_validity
  now links utf8_range. utf8_range.pc gives `-lutf8_validity
  -lutf8_range`, as Rtools45's protobuf.pc; a hard-coded
  `-lutf8_validity` alone would no longer link (none seen).
- CMake on linux installs each .exe as a versioned file plus a symlink
  (protoc.exe -> protoc.exe-29.5.0); build.sh moves the file to the
  plain name and rewrites the exported CMake targets.
- `protoc --version`: "libprotoc 29.5" (PROTOBUF_OSS_VERSION 5029005,
  empty suffix; checked in build.sh).
- protobuf.pc and protobuf-lite.pc: Requires 38 absl_* modules and
  utf8_range, Cflags -I only (no PROTOBUF_USE_DLLS, no MSVC flags;
  pkgtest forbids them); the closure is 84 archives with -ladvapi32
  -ldbghelp -lbcrypt.
- Rtools45 parity: no zlib (its protobuf.pc has none), libprotoc and
  upb built; the three protoc-gen-upb* plugins stay because protobuf's
  CMake config imports them.
- The smoke's .pb.h/.pb.cc are committed, generated by upstream's
  protoc-29.5-linux-x86_64.zip (conda-forge has no 5.29.5); the
  generated `PROTOBUF_VERSION != 5029005` check pins them to the
  package's headers. On Windows the smoke also runs the package's
  protoc.exe: its version line and a byte-identical `--cpp_out`.


**S3-F6 V. zig-libcurl build 2 (2026-11-26, gamma; s3/e-curl-*.log).**
curl's CMake finds the four libraries with find_path/find_library in the
sub-prefix (pkg-config stays off when cross compiling, so no unpinned
pkgconf shapes the build): `Found NGHTTP2 ... 1.68.0`, `Libidn2 2.3.8`,
`Libpsl 0.21.5`, `Libssh2 1.11.1`; protocols gain scp and sftp, SSL
backends Schannel only. No .pc -D reaches curl's sources that way, so
build.sh adds -DNGHTTP2_STATICLIB -DPSL_STATIC to CFLAGS and fails on any
`__imp_` reference to a zig-* library in libcurl.a (llvm-nm), and on a
missing USE_LIBSSH2, USE_NGHTTP2, HAVE_LIBIDN2, USE_LIBPSL or a set
USE_WIN32_IDN in curl_config.h (nghttp2 and libidn2 are optional to
curl). libcurl.pc: `Requires: libssh2,libidn2,zlib,libbrotlidec,
libbrotlicommon,libzstd,libnghttp2,libpsl`, `Libs: -L${libdir} -lcurl
-lssh2 -lidn2 -lz -lbrotlidec -lbrotlicommon -lzstd -lnghttp2 -lwldap32
-lpsl -lbcrypt -ladvapi32 -lcrypt32 -lsecur32 -lws2_32` (-lnormaliz went
with WinIDN); features alt-svc AsynchDNS brotli HSTS HTTP2 HTTPS-proxy
IDN IPv6 Kerberos Largefile libz NTLM PSL SPNEGO SSL SSPI threadsafe
UnixSockets zstd. pkgtest over the closure (libcrypto, libunistring,
iconv through Requires; NGHTTP2_STATICLIB, PSL_STATIC in Cflags) passes
with no duplicate C symbol; the smoke links on both arches (win-64
`zig_f8676a9_2`, win-arm64 `zig_078318b_2`).

**S3-F7 V. Review of the branch (2026-11-26, an independent read of
the diff; fixed on the branch).** (1) curl calls `idn2_lookup_ul`
(ENABLE_UNICODE off, curl's default), which reads the host name in the
locale's charset; in the "C" locale on Windows that is the ANSI code page
(CP1252 on the runners), so a UTF-8 host would be misread: the libcurl
smoke sets `setlocale(LC_CTYPE, ".UTF-8")`, as R (UTF-8 since 4.2) runs.
A non-UTF-8 C consumer must pass punycode or set a UTF-8 locale, as with
Rtools45's curl. (2) zig-protobuf's licence is BSD-3-Clause AND MIT
(utf8_range). (3) zig-libgnurx's test forbids .exe, .la and share/ like
the others. (4) libpsl's python (the DAFSA generator) and meson's
pkgconf are unpinned, as in zig-harfbuzz, zig-libpq, zig-fribidi and
zig-freetype: a known gap of variants.yaml's rule, left for a separate
decision. (5) libcurl's llvm-nm check captures the listing first, so a
failing llvm-nm stops the build. (6) the libpsl smoke's header no longer
claims to run libidn2 (the built-in context needs no IDNA). (7)
r-consumer checks protolite's install log for `using protobuf and
libprotoc 29.5`, so a fallback to r-windows' bundle cannot pass. (8) doc
fixes (libssh2 test comment; CONTRACT: protoc-gen-upb plugins).


**S3-F8 V. First Windows run: PR #11 CI run 45941523863 (2026-11-27).**
Every check except one passed on both arches:
- Alignment: 9/9 ok.
- r-consumer: 24/24 INSTALL ok, and the protolite log grep matched.
- SMOKE: 68/68 PASS on win-64 and 66/66 on win-arm64 (+2 each:
  protolite round trip, and RProtoBuf libprotobuf 29.5 with a message
  round trip).
- test: 8 packages per arch, 7 passed. zig-libcurl's IDN check
  (punycode both ways) passed. zig-protobuf's checks passed: `protoc
  --version`, the byte-identical regeneration and the link test.

The one failure was the zig-libssh2 smoke on both arches: "method 6:
1 algorithms, zlib MISSING". The cause is in the test, not the package.
libssh2 lists zlib among the COMP methods only once the session has
LIBSSH2_FLAG_COMPRESS set (src/comp.c `_libssh2_comp_methods`), and the
smoke set the flag after it checked the list. The smoke now sets the
flag first. The local tests did not catch this because no .exe runs on
linux-64.

protolite's "from Rtools" in its install log is fixed text
(Makevars.win:9). It means only that `pkg-config --libs protobuf` and
`protoc` both answered, here with zig-protobuf's. Rtools45 also has
protobuf 29.5, so the grep alone cannot tell the two apart. What does
tell them apart: Rtools' gcc-built libprotobuf.a cannot link with zig's
libc++, and the RProtoBuf smoke checks libprotobuf 29.5.

**S3-F9 V. The slice 3 publish (2026-11-27).** PR #11 merged (main
76969af). Its last PR run, 46006528597 on cc98438, passed every job:
- test: 8 packages per subdir, 0 failed;
- r-consumer: 24/24 installs;
- smoke: 68/68 on win-64 and 66/66 on win-arm64.

There were two runs on main:
- Push run 46079471342 (the merge) skipped publish, but its other jobs
  passed with the same counts. GitHub takes the `vars` context when it
  creates a run, at 22:55:03Z here. `CONDA_PUBLISH` was set 34 s
  later, so the publish job's `vars.CONDA_PUBLISH == 'true'` was false.
- Dispatch run 46079530353 was created at 22:55:38Z and waited behind
  the push run (same concurrency group, no cancel on push or dispatch).
  Its plan selected the same 8 recipes, and its tests, r-consumer
  (24/24, 68/66) and alignment passed. Publish found zig-toolchain
  "published, same recipe" and uploaded and verified the 16 new files.
  Each one answers HTTP 200 on repo.prefix.dev/universe.
  `CONDA_PUBLISH` was deleted after the run.

The rule for later releases: set the variable, then dispatch (the
documented order). A push that is already running does not publish.

Build strings (win-64 / win-arm64):

| Package | win-64 | win-arm64 |
|---|---|---|
| zig-nghttp2 1.68.0 | `zig_bab5e17_0` | `zig_4fbe121_0` |
| zig-libssh2 1.11.1 | `zig_4a1dd11_0` | `zig_b80fed4_0` |
| zig-libunistring 1.4.1 | `zig_3ef6edc_0` | `zig_cb1864f_0` |
| zig-libidn2 2.3.8 | `zig_45c0992_0` | `zig_6cc82e2_0` |
| zig-libpsl 0.21.5 | `zig_0438a01_0` | `zig_bee7775_0` |
| zig-libcurl 8.18.0 | `zig_f8676a9_2` | `zig_078318b_2` |
| zig-libgnurx 2.6.1 | `zig_599dde6_0` | `zig_b471b37_0` |
| zig-protobuf 29.5 | `zig_463c35a_0` | `zig_5c7856f_0` |

The handover went to the r-zig-pixi session the same day. Its build 14
(lock 0b512c3435b4) uses slice 3:
- The Windows stress env lists zig-libgnurx, zig-protobuf and
  zig-libcurl build 2 or later.
- win-64 drops conda-forge's MSVC libprotobuf. protoc comes from
  zig-libs/<triple>/bin, which build 14's Rcmd_environ puts on R CMD's
  PATH.
- rzig's drop list for Rtools' hard-coded curl link list now has only
  `-lgcrypt -lgpg-error`.

Its stress run (Rhtslib, Rsamtools, protolite, RProtoBuf) and the
CONTRACT 6 note (R_ZIG_FALLBACK_SOFT removed) follow from that session.

**S3-F10 V. r-consumer on r-zig build 14 (D134; 2026-11-30).** Dispatch
run 46441165127 on chore-r-zig-14 (6464a2d) forced zig-libgnurx so that
r-consumer would run. It installed r-zig-slim/toolchain `hb04b5bb_14` /
`h16768e2_14` (win-64) and `he73fba8_14` / `hb041489_14` (win-arm64).
Results on both subdirs:
- INSTALL 24/24;
- SMOKE 68/68 (win-64) and 66/66 (win-arm64);
- protolite's log grep passed with zig-libs/bin no longer on the job's
  PATH, so protoc came through build 14's Rcmd_environ alone.

pixi 0.84.2 warns about the bare `version = "4.6.2"` ("ambiguous version
specifier", to become an error). `==4.6.2` gives the same lock and no
warning, and both build.yml and CONTRACT 6 use it now.

The r-zig-pixi session reviewed CONTRACT 6 and 7 against its main
a1609ac. These corrections are applied:
- rzig's curl-list drop covers exactly seven names (`windows.zig:147`:
  nghttp2, idn2, unistring, ssh2, gcrypt, gpg-error, psl) and never any
  other `-l`.
- libregex is a separate obligation. rzig never drops `-lregex`, so a
  missing archive is an immediate lld error.
- `${R_ZIG_LIBS}/bin` is on R CMD's PATH only.
- `*_12` is the floor for zig-libs. protolite's protoc and Rhtslib or
  Rsamtools without the Rtools tree need `*_14`.
- Section 7 now names `*_14`, protolite and RProtoBuf.

The r-zig-pixi session acknowledged CONTRACT 6 and 7 as matching build
14. Its release record (chore-release-14) cites run 46441165127 and this
finding. Universe's build 14 is complete: 7 outputs per unix subdir, 8
on win-64 and 7 on win-arm64 (no r-zig-tcltk), with fresh-env checks
passing on linux-64, linux-aarch64, osx-arm64 and osx-64.


**S3-F11 V. Pinning python and pkgconf (D135; 2026-11-30, gamma).**
Every published build resolved the same versions (their
info/recipe/rendered_recipe.yaml, win-64):
- python 3.15.2: fribidi, harfbuzz and libpq `h6e52b48_102`, libpsl
  `hbb36913_103`;
- pkgconf 3.0.11: freetype, harfbuzz, libpq, libpsl, libxml2.

variants.yaml pins those versions (keys `python`, `pkgconf`).

With only the keys added (recipes unchanged), plan-recipes.py gave new
hashes for exactly the six recipes on both subdirs; the other 72 rows
stayed "same recipe". rattler-build applies a variant key to a bare
build requirement of the same name. A bare `pkgconf` in tests'
requirements does not put the key in a recipe's hash.

The recipes now say `==${{ python }}` and `==${{ pkgconf }}`, which
gives the same hashes. Test-only pkgconf stays bare, as variants.yaml's
rule says. Build number 1, so the solver prefers the pinned builds over
build 0.

Local builds, win-64, both recipe tests pass:
- zig-fribidi `zig_7933724_1` (python 3.15.2 `hbb36913_103`);
- zig-freetype `zig_a121d20_1` (pkgconf 3.0.11).

The pin is on the version: the python build string can differ (102 or
103), which only changes the interpreter's packaging.

New build strings (win-64 / win-arm64):

| Package | win-64 | win-arm64 |
|---|---|---|
| zig-libpq | `zig_a253b55_1` | `zig_d4177c4_1` |
| zig-freetype | `zig_a121d20_1` | `zig_bdef747_1` |
| zig-fribidi | `zig_7933724_1` | `zig_0ebe912_1` |
| zig-harfbuzz | `zig_97182a7_1` | `zig_cdb9dde_1` |
| zig-libxml2 | `zig_53c2118_1` | `zig_883788e_1` |
| zig-libpsl | `zig_f52a12e_1` | `zig_c061bbb_1` |

**S3-F12 V. The D135 publish (2026-11-30).** PR #14 merged (main
9e190c0). Its PR run, 46469286265 on b42c26a, passed every job.

There were two runs on main:
- Push run 46481508870 (the merge, 18:11:12Z) passed every job and
  skipped publish, as S3-F9 expects: it was created before
  `CONDA_PUBLISH` was set.
- Dispatch run 46481638415 (18:11:56Z) published. Per-row results:
  - test: 6/6 smoke programs ran OK on each subdir;
  - r-consumer: 24/24 installs on both subdirs, all with the build-1
    packages from the run's channel and r-zig build 14;
  - smoke: 68/68 PASS on win-64 and 66/66 on win-arm64;
  - publish: zig-toolchain was "published, same recipe", the 12 build-1
    files were "new", and the upload check reported "verified on
    universe: 12 of 12".

All 12 files are in universe's win-64 and win-arm64 repodata. The build
strings are the ones in S3-F11. `CONDA_PUBLISH` was deleted after the
run. The strings went to r-zig-pixi-ed the same day; nothing changes on
their side. Dependents (libcurl, gdal, ...) were not rebuilt (D129).
They keep what they linked from build 0, which had the same sources and
flags and resolved the same python and pkgconf versions (S3-F11).
