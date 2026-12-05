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
