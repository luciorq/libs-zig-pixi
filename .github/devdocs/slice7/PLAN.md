# slice7: zig-* for linux and macOS, base and text stack first

Brief written 2026-12-05 on top of main dc965eb (slice 6 merged as PR
#19 and published; slice 5 published the same day). Interface:
CONTRACT.md. Previous record: slice6/PLAN.md (D161-D165, S6-F1..F4).
Decisions here continue at D166; findings are S7-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal (user, 2026-12-05)

"It is time to start building the libraries for the other platforms."
The whole zig-* set for linux-64, linux-aarch64, osx-64 and osx-arm64,
so R and its packages use the same library versions, built the same way,
on every OS ("making R behave the same across all OS's through r-zig").
This reverses DESIGN.md D5 ("linux/macOS builds: later; conda-forge
covers them today"). r-zig's side (backlog W8, R-D4, O-F3; N15-31
"vendored-dependency redesign") lands with this slice's first C++
libraries (S7-F1).

## Decisions

| ID | Question | Options (★ = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D166 | Which libraries on linux/macOS | a ★ the whole set, base first, in slices by dependency order; b only gaps (libs conda-forge lacks: poppler, Clp, JAGS, ...); c a pilot stack first, then decide | a, user 2026-12-05 | one version and one build everywhere; gaps-only keeps linux/macOS mixing conda-forge and zig-* builds | user |
| D167 | Which platforms, in what order | a ★ all four (linux-64, linux-aarch64, osx-64, osx-arm64) in every slice; b linux first, macOS later; c linux-64 and osx-arm64 first | a, user 2026-12-05 | one build number per package across all six subdirs stays simple (CONVENTIONS); hosted runners exist for all four | user |
| D168 | Where zig-* install on linux/macOS | a ★ `<env>/zig-libs/<zig triple>/` (the same `R_HOME/../../zig-libs` formula as Windows' `<env>/Library/zig-libs/`; conda maps `Library/` on Windows to the prefix root on unix); b `<env>/lib/zig-libs/<triple>/` (a different formula on unix) | a, user 2026-12-05; agreed with r-zig the same day | one formula in rzig, Rcmd_environ and stress for every OS; no file shared with conda-forge packages | user, r-zig |
| D169 | Do R packages on linux/macOS use zig-* by default | a ★ yes, conda-forge/system libraries by an opt-in switch; b fallback only (zig-* on a pkg-config miss, r-zig just-works P17); c decide later | a, user 2026-12-05; r-zig records it as its rule (b16 DECISIONS) | same libraries as Windows on every OS | user |
| D170 | C++ runtime of the linux C++ libraries | a ★ zig's libc++, as on Windows and macOS; b gcc's libstdc++ (r-zig's linux default until now, feat-linux-libstdcxx) | a: r-zig's user decision B16-X1 (2026-12-05): linux R packages move to libc++ together with the first linux zig-* C++ libraries; libstdc++ stays an rzig opt-in for packages that must link conda-forge or distro C++ libraries | libstdc++ was kept only for ABI compatibility with conda-forge's C++ libraries | user (via r-zig) |
| D171 | Floors and triples | zig -target `x86_64-linux-gnu.2.17`, `aarch64-linux-gnu.2.17`, `x86_64-macos.13.0`, `aarch64-macos.13.0` (rzig's floors); sub-prefix directories without the suffix: `x86_64-linux-gnu`, `aarch64-linux-gnu`, `x86_64-macos`, `aarch64-macos` | as listed, r-zig 2026-12-05 | an object built for a newer glibc or macOS than R's would fail to link or load in r-zig's trees; the directory selects only the arch | r-zig |
| D172 | Where linux/macOS libraries are built and tested | a ★ cross-built on linux-64 with zig like Windows (zig ships glibc stubs for 2.17, macOS libSystem stubs and headers, libc++), recipe tests on linux, package tests on native hosted runners (ubuntu-latest, ubuntu-24.04-arm, macos-15-intel, macos-15); b native builds on each runner; c macOS built on macOS runners only | a, my default 2026-12-05 | one build path for six subdirs (DESIGN U5, simplicity); a recipe that needs an Apple framework zig does not ship (CoreFoundation, CoreText) is the case to revisit, per recipe | my default |
| D173 | Wrapper names (GNU triple prefix) for the unix targets | a ★ `x86_64-linux-gnu-`, `aarch64-linux-gnu-`, `x86_64-apple-darwin-`, `aarch64-apple-darwin-` (what autotools' config.sub gives for --host); b conda-forge's `x86_64-conda-linux-gnu-` and `*-apple-darwin13.4.0-`, which clash with conda-forge's compilers in a mixed env | a, my default 2026-12-05 | autotools recipes pass --host=<gnu triple> (zig-toolchain configure); the build env holds no conda-forge compilers, and the wrappers sit in $BUILD_PREFIX/bin before /usr/bin | my default |
| D174 | Build numbers of a recipe ported to unix | a ★ the port bumps the recipe's build number, built for all six subdirs (R15: a changed recipe file needs a new build number; D96 fails the publish otherwise); b separate unix recipes (two copies of every recipe); c keep Windows at the old number, unix at a new one (breaks one build number per package across subdirs) | a, my default 2026-12-05 | the Windows libraries are rebuilt with unchanged content; r-zig's locks keep naming the old Windows builds until they update | my default |
| D175 | The first unix slice | a ★ zig-toolchain's unix targets, then base + compression + text stack: zlib, zstd, xz, bzip2, brotli, libdeflate, libpng, libjpeg, libwebp, libtiff (with libtiffxx), freetype, fribidi, harfbuzz, expat, libiconv, libxml2; b zlib alone as a pilot | a, my default 2026-12-05 (D166 "base first"); zlib is still the first recipe ported and proves the pipeline before the rest | harfbuzz and libtiffxx are the first linux C++ zig-* libraries, the trigger for rzig's libc++ default (S7-F1) | my default |
| D176 | Position-independent code on linux | a ★ the linux cc/c++ wrappers always add -fPIC; the CMake files set CMAKE_POSITION_INDEPENDENT_CODE, the meson files b_staticpic; b per recipe | a, my default 2026-12-05 | R packages are shared objects: a non-PIC object from a static archive cannot be linked into one. macOS code is always PIC; Windows has no such distinction. pkgtest2 links every linux smoke source into a shared object as the check | my default |
| D177 | The package test after the unix port: every published package carries tests/pkgtest.zig, and plan-recipes.py compares it, so changing it makes all 71 published recipes DIFFERS | a ★ tests/pkgtest.zig stays byte-identical (frozen) for the recipes not yet ported; the six-subdir recipes use tests/pkgtest2.zig; pkgtest.zig is removed with the last port; b port all 71 recipes in this slice; c plan-recipes.py ignores tests/ differences for unported recipes (weakens R15) | a, my default 2026-12-05 | a file a published package does not carry is not compared, so a new name is safe; the copy lives only until the port ends | my default |
| D178 | zig-toolchain's version for the unix targets | a ★ stay 0.2.0, build number 1 (recipe files changed, R15); b 0.3.0 (variants.yaml zig_toolchain): every recipe's hash changes, and all 71 would rebuild for Windows | a, my default 2026-12-05 | recipes require `zig-toolchain ==0.2.0`, which resolves to the newest build; the Windows wrappers' arguments are unchanged (unit tests), so unported recipes are not affected | my default |
| D179 | How CI builds, tests, checks and publishes the six-subdir recipes | a ★ one workflow: plan-recipes.py marks a recipe ported when its tests run pkgtest2.zig and renders it for six subdirs; outputs `recipes_unix`, `unix`, `subdirs`; the cross and test matrices take `subdirs` (test runners from a map: ubuntu-latest, ubuntu-24.04-arm, macos-15-intel, macos-15); the toolchain artifact is renamed channel-toolchain-<env> so the linux-64 library leg can own channel-linux-64-<env>; check-alignment takes one --expect per group (the Windows pair, the four unix subdirs) and --build-tool zig-toolchain; publish downloads the unix artifacts when `unix` and its guard counts them; r-consumer stays Windows-only until r-zig's unix side lands; b a separate unix workflow (two publish paths, two alignment checks over half the subdirs each) | a, my default 2026-12-05 | one plan, one alignment over all six subdirs, one publish guard; an unported recipe keeps today's Windows-only path unchanged | my default |
| D180 | The slice's scope after the pilot (user 2026-12-05: "Start working on all recipes R needs to build itself. At least all runtime libraries it links to") | R's runtime closure on linux and macOS first (r-zig-pixi recipe/recipe.yaml host list at 3861e56: zlib, bzip2, xz, zstd, libdeflate, pcre2, libcurl and its stack, icu, libiconv, libpng, cairo, pango, glib, expat, fontconfig, freetype, harfbuzz; plus their dependencies: openssl, nghttp2, libssh2, libpsl, libidn2, libunistring, brotli, pixman, fribidi, libffi); new recipes zig-icu, zig-glib, zig-libffi, zig-pango. Not ours: llvm-openmp (flang-pixi), tzdata (data). D175's libjpeg, libwebp, libtiff, libxml2 come after | user | user |
| D181 | libcurl's TLS on linux and macOS | a ★ zig-openssl with the env's CA bundle (conda's ca-certificates), SSL_CERT_FILE/CURL_CA_BUNDLE overrides; b zig-openssl probing the OS CA paths at run time; c Apple's TLS on macOS | a, user 2026-12-05 | the same TLS code on both OSes, as conda-forge's libcurl; Windows keeps Schannel | user |
| D182 | Subdirs of new recipes R needs only on unix (glib, libffi, pango) | a ★ all six, one build number (one rule for every recipe); b unix only (a third alignment group) | a, user 2026-12-05 | alignment and the planner stay as D179 | user |
| D183 | Tcl/Tk (only r-zig's tcltk add-on) | a ★ a later slice, with the X11 question; b Tcl now; c Tcl and Tk now | a, user 2026-12-05 | r-zig-slim does not link it; Tk needs X11 (linux) or Cocoa (macOS) | user |
| D184 | GNU libiconv on linux and macOS | a ★ split by consumer: R itself compiles against zig-libiconv's iconv.h and links libiconv.a (iconvlist() the same on every OS); packages keep the system <iconv.h> through rzig's -idirafter, as on CRAN's linux R; libiconv.a defines only libiconv_* symbols, never plain iconv(); b the system iconv everywhere; c GNU libiconv's header first for packages too | a, user 2026-12-05 (r-zig's proposal) | R's own include order is build.zig's; the two converters never meet (R passes no iconv_t to packages) | user |
| D185 | zig-fontconfig's default config on linux and macOS when FONTCONFIG_FILE is unset (only packages see it: systemfonts, Cairo, gdtools, unigd; R's devices load r-zig's fonts.conf) | a the system /etc/fonts on linux, else a compiled-in fallback (r-zig's proposal); b ★ always the compiled-in fallback, on every OS, like Windows D152: linux /usr/share/fonts, /usr/local/share/fonts, ~/.local/share/fonts, ~/.fonts, <prefix>/fonts; macOS /System/Library/Fonts, /Library/Fonts, ~/Library/Fonts, <prefix>/fonts; FONTCONFIG_FILE and FONTCONFIG_PATH honoured; no build path compiled in | b, user 2026-12-05 | the same rules on every OS; packages do not take the distro's fontconfig rules | user |
| D186 | OPENSSLDIR, ENGINESDIR, MODULESDIR of zig-openssl on linux and macOS | a ★ neutral non-existent paths /zig-libs/<dir>/ssl and /zig-libs/<dir>/lib/{engines-3,ossl-modules}, as the Windows configure prefix: CA certificates only through SSL_CERT_FILE/SSL_CERT_DIR, the config only through OPENSSL_CONF; b conda-style $PREFIX/ssl relocated by conda (a build path in the archive, frozen into each linked .so); c the system /etc/ssl (loads the distro's openssl.cnf); d a source patch finding the CA file at run time | a, my default 2026-12-05 (tls porter's pick) | relocatable, nothing loaded from the system; the consumer (r-zig) sets SSL_CERT_FILE to <env>/ssl/cacert.pem (D181). libcurl then builds --without-ca-bundle --without-ca-path --with-ca-fallback, so OpenSSL's defaults (SSL_CERT_FILE) apply | my default |
| D187 | Where zig-openssl (and so zig-libcurl) finds CA certificates on linux and macOS when SSL_CERT_FILE and SSL_CERT_DIR are unset. r-zig cannot export SSL_CERT_FILE (its R-D62/R-D63: R exports nothing); R itself sets CURLOPT_CAINFO (its patch 0011), so this is for packages (curl, openssl, httr2, gert) | a system bundle first, then $CONDA_PREFIX/ssl/cacert.pem (r-zig's proposal, like Go and rustls); b ★ a patch in zig-openssl's default verify paths: $CONDA_PREFIX/ssl/cacert.pem (conda's ca-certificates, D181) first, then the first existing system bundle (linux /etc/ssl/certs/ca-certificates.crt, /etc/pki/tls/certs/ca-bundle.crt, /etc/ssl/ca-bundle.pem, /etc/pki/tls/cacert.pem, /etc/ssl/cert.pem, then the directory /etc/ssl/certs; macOS /etc/ssl/cert.pem); c no patch, packages need SSL_CERT_FILE | b, user 2026-12-05 | the same trust on every machine when the env is active; the system's when CONDA_PREFIX is unset (R started by path). Amends D186: the neutral OPENSSLDIR stays for openssl.cnf and modules; Windows unchanged | user |
| D188 | zig's own libc headers come before -isystem dirs: for macOS lib/zig/libc/include/any-darwin-any has zlib.h 1.2.12 and iconv.h, for linux glibc's iconv.h; CMake passes imported targets (ZLIB::ZLIB, Iconv::Iconv) as -isystem, so a recipe compiled against zig's zlib.h (gfx porter: libpng on osx-64, `pngpriv.h:1027 The include path of <zlib.h> is incorrect`) | a ★ CMAKE_NO_SYSTEM_FROM_IMPORTED ON in the four unix CMake toolchain files (imported include dirs as -I); b per recipe (-DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON, what the libpng port did first and keeps: harmless); c a wrapper change | a, my default 2026-12-05; zig-toolchain 0.2.0 build 2 (unpublished build 1 not rebuilt under its name, S7-F7) | one place; pkg-config consumers get -I already. Windows files unchanged (zig ships no zlib.h for mingw). rzig's -idirafter for zig-libs has the same effect for R packages on macOS (told to r-zig) | my default |
| D189 | zig-libffi (new, 3.8.3, glib needs it) | patch 0001 puts libffi's _WIN32 FlushInstructionCache branch before __GNUC__'s __clear_cache (zig has no __clear_cache for aarch64-windows: `lld-link: undefined symbol: __clear_cache`); run_exports `upper_bound="x"` (libffi's ABI has been stable since 3.4; others use x.x); a new smoke tests/smoke/libffi.c (ffi_call with mixed args, struct return, variadic, a closure through its trampoline). zig-pixman gets tests/smoke/pixman-v2.c (its four-thread test through pthreads on unix; pixman.c untouched) | as listed, gfx porter's picks, my default 2026-12-05 | the patch is the MSVC build's call, fit for upstream | my default |
| D190 | Where zig-libiconv's iconv.h goes on linux and macOS, after r-zig's correction (2026-12-05, rzig compiler.zig envFlags at 3861e56): on unix rzig passes the env's include dirs as plain -I after the package's flags (-idirafter is its Windows rule only), so zig-libs' headers win for packages; D184's "packages keep the system <iconv.h>" does not hold by itself | a a subdirectory on unix (include/libiconv/iconv.h, iconv.pc Cflags -I${includedir}/libiconv); b ★ plain include/ on every OS, as published for Windows | b, user 2026-12-05. Amends D184: on unix R packages also compile against GNU libiconv's iconv.h (libiconv_* names), as with conda-forge's libiconv today; a package calling iconv() needs libiconv's symbols at link or load time (r-zig's side). zig-libiconv still defines only libiconv_* names. Also corrects D188's note: rzig's -I for zig-libs on unix puts zig-zlib's zlib.h before zig's darwin copy, so packages are not affected there | user |

## Findings

**S7-F1 V. r-zig's constraints (r-zig-pixi-ed, 2026-12-05, build16 at
12792de).**
- C++ on linux: until now every C++ compile and link uses gcc's
  libstdc++ (zigbuild/tools/rzig/libstdcxx.zig). Replaced by D170: r-zig
  makes libc++ rzig's linux default in the wave that takes our first
  linux C++ libraries, with today's libstdc++ path as an opt-in.
- Floors: rzig and build.zig target `<arch>-linux-gnu.2.17` (the env
  also carries sysroot_linux-* 2.28, but the compile target is 2.17);
  macOS `MACOS_MIN=13.0` on both arches (rzig's verify checks every
  Mach-O at or below it). zig itself needs macOS 15 to run; that is not
  a target floor.
- What r-zig changes on unix (its side, scheduled with this slice):
  R_ZIG_LIBS in Rcmd_environ/etc/Renviron (today Windows only,
  verify-tree.sh:453-468, build.zig:2987ff zigLibsTriple), rzig's
  `-I <zig-libs> -> -idirafter` rule (compiler.zig:900ff, Windows-tested
  only), the conda-forge/system opt-in switch, stress/packages.tsv
  sysreq columns (today zig-*@windows and conda-forge names
  @linux/@macos), stress.R:628ff.
- r-zig's linux tree privatizes curl, openssl, nghttp2, libpsl,
  libssh2, the krb5 set and fontconfig today (13 libraries, its F77-F80);
  static zig-* would remove that renaming (a later slice).

**S7-F2 V. What is Windows-only in this repo today (main dc965eb).**
- toolchain/: target.zig knows only the two mingw triples (`all`,
  `fromSubdir`); share/ has a CMake toolchain file and a meson cross file
  per mingw triple; activate.sh maps only win-64/win-arm64 and sets
  ZIG_LIBS_PREFIX to `<host>/Library/zig-libs/<zig triple>`;
  recipes/zig-toolchain/build.sh links `<triple>-<tool>` only for the
  mingw triples; build.zig installs only their share files.
- Every library recipe picks `zt` from win-64/win-arm64 and installs to
  `Library/zig-libs/${{ zt }}`; some choose Windows-only backends
  (Schannel in zig-libcurl, Win32/DirectWrite in zig-cairo, CNG in
  zig-libarchive, the Windows fallback config in zig-fontconfig).
- CI (build.yml): cross and test matrices list win-64 and win-arm64;
  plan-recipes.py and the publish guard know those subdirs.

**S7-F3 V. zig-toolchain 0.2.0 build 1 on omega (2026-12-05,
~/libs/b-unix/tc.log).** `zig build test`: 35/35. The recipe test (all
passed) adds, for the four unix triples: C and C++ hello programs link as
ELF x86_64/aarch64 and Mach-O x86_64/aarch64 (`zig-toolchain
obj-machine`); the x86_64-linux-gnu.2.17 programs run on omega (the C++
one with zig's libc++) and reference no glibc symbol version above 2.17;
`-E -dM` shows `__PIC__ 2` for both linux triples; an archive of a
Mach-O object made by `aarch64-apple-darwin-ar` has a `__.SYMDEF` symbol
table (llvm-ar chooses the darwin format from the first member), a linux
one does not; no `windres`, `dlltool` or `rc` links exist for the unix
triples; `zig-toolchain configure` gives `--host=aarch64-apple-darwin
--prefix=/zig-libs/aarch64-macos`; the activation maps win-64,
linux-aarch64 and osx-64 to their wrappers, sub-prefix and DESTDIR
(`/h/Library/zig-libs/x86_64-windows-gnu`, `/h/zig-libs/aarch64-linux-gnu`,
`/h/zig-libs/x86_64-macos`).

**S7-F4 V. zig-zlib build 2 for six subdirs on omega (2026-12-05,
~/libs/b-unix/zlib-<subdir>.log).** All six build and pass pkgtest2:
linux-64 smoke links as ELF, links into a shared object and runs (OK);
linux-aarch64 ELF and shared object, not run (x86_64 host); osx-64 and
osx-arm64 Mach-O, not run; win-64 and win-arm64 PE, not run. The first
attempt failed to parse: a minijinja map literal in a plain YAML scalar
(`{"win-64": ...}`) needs the whole value in single quotes. Recipe
context pattern (for every port): `zt` (the -target, with floor) and
`zdir` (the directory) as quoted map literals over target_platform, `sub`
with `Library/` only for win-*. The Windows variant hashes are unchanged
(zig_00866d4, zig_1ed7dd2; only _1 -> _2), so D178 holds.

**S7-F5 V. The Windows zlib build 2 against the published build 1.**
Headers, zlib.pc and LICENSE are byte-identical; libz.a differs in a few
bytes per object, the compiler ident `clang version ... (...
llvmdev-feedstock <commit>)`. Cause: the build env resolved conda-forge's
newer zig 0.17.1 build (zig_linux-64 32b9b41_1, zig_impl 409414a_1; the
published one used fa519dd_0 / 0addc32_0). The build env's zig is pinned
by version only (variants.yaml `zig`), so every rebuild picks
conda-forge's newest build of it; not caused by this slice. (The first
five differing bytes of each object were checked to be in the ident
string, V; that no other byte differs is I.)

**S7-F6 V. zig-openssl 3.6.0 build 2 on six subdirs (tls porter,
omega ~/libs/b7-tls/logs/).** Configure targets linux-x86_64,
linux-aarch64, darwin64-x86_64-cc, darwin64-arm64-cc with the Windows
options (no-shared no-module no-capieng no-tests no-docs zlib, asm on);
pkgtest2 passes on all six (linux-64 smoke ran OK). macOS needs no Apple
framework (CCRandomGenerateBytes is in libSystem). libcrypto.pc on linux
carries `-ldl -pthread`. Offline chain test (in-memory TLS 1.3, P-256
root -> intermediate -> leaf): no env -> verify error 20; SSL_CERT_FILE
= root -> OK; unrelated CA or missing file -> 20; SSL_CERT_DIR hashed ->
OK; OPENSSL_CONF MaxProtocol TLSv1.2 -> TLSv1.2 (the config is read);
strace with no env opens only /zig-libs/x86_64-linux-gnu/ssl/* (ENOENT),
nothing under /etc/ssl. Windows _2 keeps the variant hashes; .pc files
and headers equal universe's _1; archives differ by the compiler ident
(S7-F5).

**S7-F7 V. A stale shared rattler cache again (S5-F18), and the local
universe channel (2026-12-05, omega ~/libs/b-unix/mirror*.log).** zig-zlib
build 2 had been built once under the old test file name, then rebuilt
under the same file name; the shared ~/libs/rattler-cache kept the first
package (rattler warned "hash mismatch ... Invalid package in layer",
then ran the old test: `zig-libs-tests/pkgtest.zig ... FileNotFound`).
Rule for porters: a private RATTLER_CACHE_DIR per tree (s7 BRIEF). With
one, a win-64 build of zig-libpng with `-c http://100.65.33.53:18750/universe`
(r-zig's local copy of universe on delta, its feat-just-works P31) in
place of prefix.dev took zig-zlib zig_00866d4_1 from it and passed
pkgtest. Nothing of ours is pushed to that channel (a user decision
first).

**S7-F8 V. zig-libpng 1.6.54 build 1, zig-pixman 0.46.4 build 1, zig-libffi
3.8.3 build 0 on six subdirs (gfx porter, omega ~/libs/b7-gfx/logs/).**
pkgtest2 passes on all six; linux-64 smoke programs run (libffi's closure
through the static trampoline, pixman's four-thread composites). libpng:
-DPNG_FRAMEWORK=OFF (libpng's CMake builds png.framework on Apple), SSE2
on x86_64 and NEON on aarch64 on every OS; libpng16.pc `-lpng16 -lz -lm`,
Requires zlib. pixman: MMX/SSE2/SSSE3 on x86_64, A64 NEON on aarch64
(assembles for aarch64-macos and -linux); linux pixman-1.pc has
`-pthread` in Cflags and Libs, macOS only in Libs (meson's output).
libffi: unix64.S+win64.S on x86_64 unix, sysv.S on aarch64; trampolines
static on linux, mmap on osx-64, trampoline table on osx-arm64; libffi.pc
is the same on every OS (no -lpthread, as upstream). Windows: libpng .pc
identical to universe, archives differ by the compiler ident; pixman's
whole Library/ tree identical. libtool's shared-library probe prints
`version '.2.17' in target triple ... is invalid` (harmless; it only sets
shared search paths).

**S7-F9 V. zig-openssl final (D187 patch, two revisions; tls porter,
logs/tlstest3.log).** patches/0001-default-ca-paths.patch, inside `#if
!defined(_WIN32)` (Windows x509_def.obj byte-identical): default CA file
$CONDA_PREFIX/ssl/cacert.pem when it exists, else the system list; the
default dir /etc/ssl/certs only in the system case. Tests: CONDA_PREFIX
root-CA env -> OK with zero /etc/ssl/certs lookups; no env -> the system
bundle opened (test CA rejected, correct); SSL_CERT_FILE wins over
CONDA_PREFIX both ways; SSL_CERT_DIR and OPENSSL_CONF honoured. Left as
upstream: with SSL_CERT_FILE set and no CONDA_PREFIX, /etc/ssl/certs is
still the default dir.

**S7-F10 V. zig-nghttp2 1.68.0 build 1 and zig-libssh2 1.11.1 build 1 (net
porter, ~/libs/b7-net/logs/).** pkgtest2 on all six; linux-64 runs (libssh2
shows OpenSSL engine, zlib, ssh-ed25519, curve25519-sha256, aes256-gcm).
nghttp2.pc keeps -DNGHTTP2_STATICLIB on every OS (empty NGHTTP2_EXTERN on
unix). libssh2: Windows system libs in its .pc only on win-* (its CMake),
test `--require -lws2_32` through a `winreq` context only for win-*; no
compiled-in path. Windows .pc/headers identical to universe; archives
differ by the compiler ident and the 4-byte .debug$S aux checksum.
