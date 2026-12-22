# Slice 10: config scripts for gsl, ncdf4 and hdf5r

Branch: feat-imagemagick (PR 44; folded in there because PR 44 rebuilds
every ported package anyway, slice9 D284, the user 2026-12-17: "fold all
unmerged work, since we are going to rebuild everything"). Interface:
CONTRACT.md section 2. Decisions continue at D285; findings are S10-F1
onward.

## Why

r-zig-pixi (2026-12-17): CRAN's gsl, hdf5r and ncdf4 configure only
through `gsl-config`, `h5cc` and `nc-config`, never pkg-config. With
only zig-gsl, zig-hdf5 and zig-netcdf installed all three fail on linux
and macOS (measured on omega and omicron), so r-zig-pixi's unix stress
env keeps conda-forge's gsl, hdf5 and libnetcdf for them. With the
scripts it drops those, and the stress env is zig-* only on every OS.

What each CRAN package calls (their configure scripts, CRAN sources of
2026-12-17: gsl 2.1-9, ncdf4 1.24, hdf5r 1.3.16):
- gsl: `gsl-config --cflags`, `--libs` (AC_PATH_PROG: on PATH).
- ncdf4: `nc-config --all`, `--cc` (compared with R's CC: a warning
  only), `--libs`, `--cflags`, `--version`, `--has-nc4` (must be yes);
  an `-L/...` word becomes an rpath.
- hdf5r (AX_LIB_HDF5): `h5cc -show` (its first word becomes CC for the
  header and library probes), `-showconfig` (`HDF5 Version:` third word,
  `Installation point:` last word, the `FLAGS` and `Extra libraries:`
  lines), then `h5cc -show -shlib` (the -L, -l and archive words) and
  `h5cc -show -c x.c` (the -I words).

## Decisions

| id | question | options | chosen | why | who |
|---|---|---|---|---|---|
| D281 | Schedule and platforms of the config scripts | schedule: a scripts first; b * after zig-imagemagick; c in parallel; d not now. Platforms: a * linux and macOS; b all six | b; a (user 2026-12-17) | keeps zig-imagemagick next (B6 a); Windows R packages configure through Makevars | user |
| D285 | How the scripts are made | a * the recipe writes each script: POSIX sh, the sub-prefix from the script's own location, the flags of the closed .pc files with the sub-prefix as `${prefix}`; b patch upstream's scripts' prefix; c a zig-toolchain subcommand | a, default 2026-12-17 | upstream's scripts compile in the build machine's compiler and paths (nc-config, h5cc) or duplicate gsl.pc; one source of flags (the .pc files, already tested by pkgtest2); c would change zig_toolchain | default |
| D286 | Fold zig-x265's and zig-aom's nasm wrapper into zig-toolchain (PR 44 rebuilds everything) | a * yes: zig-toolchain 0.4.0 answers to the name `nasm` (the link lib/zig-toolchain/nasm/nasm, first on PATH in the two recipes), runs the next nasm on PATH in the source's directory on its bare name, -o/-MD/-MF/-I/-i/-P/-p made absolute (toolchain/src/nasm.zig, unit tests); b not now | a, user 2026-12-17 | one copy instead of two bash copies that drifted once (aom got -MD/-MF first); workarounds belong in the toolchain binary (simplicity first); zig_toolchain changes every hash, which PR 44 rebuilds anyway | user |
| D287 | zig-cmake for r-zig-pixi's toolchain (after the PoC, S10-F2, S10-F3, S10-F4) | macOS: a * patch CMake to build without CoreFoundation; b macOS keeps Kitware's; c report first. Release: a * fold into PR 44; b own PR stacked after PR 44; c not now | a; b (user 2026-12-17) | all six subdirs from one build path; r-zig-pixi drops its cmake glibc exception and Kitware's archives in its next stress round if zig-cmake is on universe by then | user |
| D288 | wasm32-emscripten libraries for r-zig-pixi's wasm builds (r-zig w19-wasm proposal: Emscripten rules in zig-toolchain-core, libs as its first second user) | a * no: emscripten-forge 6x's static libraries serve; a library only when a tested package needs one that emscripten-forge lacks (libsodium, poppler, tesseract); b build our own set into zig-libs/wasm32-emscripten (~30); c decide later | a, user 2026-12-17 | r-zig S11-F26: emscripten-forge's objects have the target_features of rzig's zig-cc objects, the same exception and longjmp settings, no setjmp or exception code; R.wasm's runs pass with both zigs; the directory and .pc gaps are lookup changes in rzig; libs is not step 1 of the proposal | user |
| D289 | build.yml's r-consumer pin on r-zig-slim and r-zig-toolchain after r-zig-pixi published build 18 (run 50145071517) and announced the deletion of builds 15 to 17 | a * *_18 on the next branch, and r-zig asked to hold the deletion until release run 50180705629 has passed r-consumer (it pins *_17); b *_18 on main now | a, default 2026-12-17 | a deletion before the run's r-consumer jobs would block its publish; the pin is one line beside the other build history notes | default |
| D290 | zig-gdal B7 step 1: which libraries GDAL uses beyond PROJ, GEOS, SQLite, expat and zlib (S8-F62, slice8 B7 a) | a first the libraries already on universe, the new ones (blosc, freexl, spatialite, minizip, cfitsio, kea, libgta, armadillo) later on evidence; b both steps together; c * ask r-zig-pixi first. Network: a * with libcurl and OpenSSL (/vsicurl/); b without; c wait for r-zig's driver smoke | c, then a with network (user 2026-12-17; r-zig-pixi's user the same: Q2 a, Q3 a) | r-zig's runs do not exercise drivers (smokes test PROJ and errors only), so no evidence either way; r-zig's build 19 adds stars, vapour, gdalcubes rows and a GDAL driver smoke. External tiff, jpeg and png replace GDAL's internal copies (poppler and zig-libtiff are in the same closure); geotiff, gif, json-c, lerc, qhull, shapelib stay internal. The zig-* libraries' pkg-config closure and static defines go into every compile and link, as in zig-cmake (GDAL's find modules link one archive alone in their checks; MySQL's failed); MariaDB through MYSQL_INCLUDE_DIR and MYSQL_LIBRARY (GDAL looks for mysqlclient) | user |
| D291 | GDAL 3.12.1 (MXE's, D9) does not compile its PDF driver against zig-poppler 26.01 (linux-64, omega: pdfio.h `override` and Stream::reset errors) | a * GDAL 3.12.4 (Poppler 26.01 in 3.12.2, #13668; 26.02, 26.04 later); b patch 3.12.1 with #13668; c 3.12.1 without Poppler | a, user 2026-12-17 | same 3.12 series (run_exports x.x), so consumers' pins hold; patch 0001 applies (offset 4); md5 and sha256 of osgeo.org and GitHub agree (813094498c17...9bd09198) | user |
| D292 | Releasing after S10-F11 (run 50180705629 built and tested all, published nothing) | a * merge feat-gdal-formats (guard fix, r-zig *_18 pin, zig-gdal 3.12.4, zig-netcdf and zig-libpq build 5) to main without waiting for its pull request's CI, one dispatch; b the guard fix alone on main, dispatch, GDAL later; c upload that run's artifacts locally with the user's token | a, user 2026-12-18 | one full rebuild publishes the release and B7 step 1 together; r-zig can delete build 17 once the pin is on main; re-running the failed job would keep the old workflow file | user |
| D293 | Releasing after S10-F12 (run 50274174839: zig-gdal's test took zig-libpq and zig-netcdf build 3) | a * cancel the run, merge fix-gdal-order (zig-gdal after zig-poppler-data) to main without waiting for its pull request's CI, one dispatch; b let the run finish first (it cannot publish); c also an order check in plan-recipes.py | a, user 2026-12-18 | the run cannot publish; the order check found zig-gdal alone out of place | user |
| D294 | Release run 50284499061: cross win-64 failed fetching zig-pixman's source (cairographics.org, 3 retries; 200 again minutes later) | a * re-run the failed jobs when the run ends; b a new full dispatch | a, user 2026-12-18 | the other 11 build jobs passed, zig-gdal's test included (S10-F12 fixed); a re-run keeps their artifacts | user |
| D295 | Releasing after S10-F13 (r-consumer win-arm64: no bin/x64 in r-zig build 18; a re-run of failed jobs keeps the old workflow file) | a * cancel 50284499061, merge fix-r-consumer-win-arm64 to main without waiting for its pull request's CI, one dispatch (replaces D294 a); b re-run the failed jobs anyway for evidence, then merge and dispatch | a, user 2026-12-18 | only a new run takes the fixed workflow file; the re-run could not publish | user |
| D296 | Release run 50328071109: cross osx-64 failed fetching zig-pixman's source (cairographics.org, the second time in two runs) | a * re-run the failed jobs when the run ends (its workflow file has the S10-F13 fix); a pixman mirror URL later in its own change; b the same plus the mirror now | a, user 2026-12-18 | the other 11 build jobs passed | user |
| D297 | zig-openblas scope (r-zig-pixi's request 2026-12-18 for build 19's r-zig-openblas add-on: BLAS only, no Fortran) | a * BLAS only now (NO_LAPACK, NOFORTRAN): the shared libopenblas_zig and the static libopenblas.a, BLAS, CBLAS and openblas_*; flang-built Fortran LAPACK a second step, CONTRACT amended; b the whole D241/D275 entry now | a, user 2026-12-18 | R's dispatcher needs the 77 BLAS names only, R keeps its Rlapack; no Fortran makes "one file, no other library" direct | user |
| D298 | zig-openblas's OpenBLAS version (0.3.34 has the Zen 4/5 AVX-512 crash, OpenBLAS #6013, fixed by #6014 after the release) | a 0.3.33 (r-zig's win-64 pin); b 0.3.34 plus #6014 as a patch | b, user 2026-12-18 | the newest release with the upstream fix; checked with r-zig-pixi's openblas-zen-check reader | user |
| D299 | zig-openblas on win-arm64 (OpenBLAS's dynamic_arm64.c detects no core outside linux, android and macOS, so Windows ARM64 runs the generic ARMV8 kernels, with which R's make check fails) | a * a patch that reads MIDR_EL1 from the registry (CentralProcessor\0, CP 4000) and reuses the linux decode, tested on windows-11-arm and omicron's VM; left out if it cannot be shown to pick the right kernels; b leave win-arm64 out | a, user 2026-12-18 | r-zig-pixi accepts win-arm64 only with working detection | user |
| D300 | zig-openblas thread variants in the first build | a * pthreads only (OpenMP with llvm-openmp 23.1.5 zig_*_6 later); b both | a, user 2026-12-18 | r-zig asks for pthreads first; which variant is R's default is not decided | user |
| D301 | D298's upstream fix in a build that keeps the AVX-512 kernels | a * #6014 and #6027 (merged 2026-09-13, kernel/setparam-ref.c: the Zen 4/5 block only for the AVX-512 core types); b #6014 alone | a, default 2026-12-18 | #6014 only skips the block under NO_AVX512; with AVX-512 kernels built, a Zen 4/5 CPU on the Haswell/Zen table still takes it; #6027 is upstream's follow-up (r-zig-pixi-ed's zen-check notes) | default |
| D302 | The shared zig register (slice8 D245: .github/devdocs/ZIG-TOOLCHAIN.md in libs) was never written; r-zig's merged-register v3 is the working copy, and r-zig-pixi adds M-21 (query words without the glibc floor) | a * a docs branch after zig-openblas: ZIG-TOOLCHAIN.md from v3 plus M-21; b now; c revise D245, the register stays in r-zig | a, user 2026-12-18 | no build effect; zig-openblas first | user |
| D303 | win-64: zig-openblas's AVX-512 DGEMM kernel for clang on Windows (dgemm_kernel_16x2_skylakex.S) gives wrong results, then crashes, for K > 341 (OpenBLAS #6232; S10-F15) | a * upstream's #6234 (merged 2026-11-07) as a patch; b NO_AVX512 on win-64; c both | a, user 2026-12-18 | the D298 pattern (0.3.34 plus merged upstream fixes); keeps the AVX-512 kernels | user |
| D304 | zig-cmake published for win-64 and win-arm64 only (run 50328071109), although D287 targets all six: plan-recipes.py counted a recipe as ported only when its tests ran pkgtest2.zig; r-zig-pixi needs linux-aarch64 zig-cmake (glibc 2.17) to drop its only floor exception (W19-CM) | a * Windows only exactly when the test runs the frozen pkgtest.zig (today zig-libgnurx), on feat-openblas, one PR and dispatch with zig-openblas (zig-cmake's four other subdirs publish as build 0); b its own PR now; c a subdirs marker in every recipe | a, user 2026-12-18 | the rule now changes zig-cmake only (checked over the build-libs list) | user |
| D305 | osx-64: the release run 50406393136 failed in test osx-64 2/2; zig-openblas's static smoke traps (SIGTRAP) in its first kernel call under Rosetta (S10-F17): zig's Mach-O linker drops the x86_64 kernels' code after their first .L label | a * patch 0004: an empty Darwin EPILOGUE in common_x86_64.h (no .subsections_via_symbols, as the arm64 Darwin EPILOGUE), one PR, then a new dispatch; b leave osx-64 out of zig-openblas for now; c strip the .L symbols from the archive in build.sh | a, default 2026-12-18 | one line at the source, no post-processing of the objects; the dylib was not affected (its objects are merged with -r first) and is unchanged in behaviour; build 0, nothing was published | default |
| D306 | zig-toolchain-core for libs after v0.5.0 (M-21 query words, tagged 2026-12-18; libs vendored v0.3.3) and the strip bug found while adopting it (S10-F18) | a * fix the strip rule in core (branch fix/query-no-strip), a core PR and tag v0.5.1, then libs vendors v0.5.1 (byte copy; tagged 2026-12-19 on 5e96d49, the merge of core PR #14, tree hash 9f02140d...f231), uses `query_words.target` for the -target, handles `Result.run` (refused: no Emscripten target in libs); b vendor v0.5.0 now, v0.5.1 later | a, user 2026-12-19 | the users' rule (2026-12-19): a problem in a shared rule is fixed in core, not in a wrapper; a first libs-side guard was removed | user |
| D307 | How zig-toolchain's change (queries only) reaches the packages: variants.yaml asks a zig_toolchain version bump for any wrapper change (every package rebuilt and republished); D266 used a build number when no library changed | a * check first: every linux/macOS recipe built on omega with the new toolchain, each package's sha256 against the published file of the same name; all equal: build number (0.4.0 _1), else version (0.5.0); b version now; c build number now | a, user 2026-12-19; the user then narrowed it to a few important recipes (17 recipes, 60 packages) | Windows cannot change (no glibc floor; the strip rule is linux/macOS only); a package's whole sha256 always differs (provenance names the core release), so the payload is compared; result S10-F19: build number 0.4.0 _1 | user |
| D308 | The shared register (D245, D302): .github/devdocs/ZIG-TOOLCHAIN.md | a * r-zig-pixi's merged register v3 copied unchanged (ASCII spelling), the core release table from core's git log, rows ZT-175 (M-21), ZT-176 (S10-F18), ZT-177 (S10-F17) after v3 (r-zig-pixi: free ids, nothing in its tree after ZT-174) | a, default 2026-12-19 | D302's plan; every v3 row checked unchanged (126 of 126) | default |
| D309 | zig-libgnurx (Windows only) in `pixi run build-libs <linux or macOS subdir>`: its recipe had no skip, so the task built a Windows archive under that subdir (S10-F20) | a * `build: skip: [not win]` in the recipe (build number 3; the Windows payload is unchanged) and canonicalize.sh accepts "no package" only when rattler-build renders the recipe as skipped for that subdir; b leave it recorded; c a Windows-only list in pixi.toml | a, user 2026-12-19 ("Update zig-libgnurx if needed") | the recipe states its own platforms; any other missing package still fails canonicalize.sh | user |
| D310 | r-zig-pixi's zig-cmake requests (One R session, 2026-12-19): 1 the licence texts of the code CMake compiles from its own tree, 2 the recipe repository and commit in about.json, 3 the static archives the linker took, 4 no run dependencies (bin/cmake is static) | a * build 1 with 1 and 4: licenses/cmake/<lib>/ for cmsys (KWSys), KWIML, cmjsoncpp, cmlibrhash, cmcppdap (LICENSE and NOTICE), cmelf (the BSD-2-Clause header comment; cmELF.cxx is compiled on every OS) and on Windows cmvssetup (Microsoft's MIT header comment), and `ignore_run_exports` for the nine zig-* host libraries; existing paths unchanged; b also 3, a link-map list in provenance; c also 2 for every recipe (no zig-* recipe records it today); d not now | a, user 2026-12-19 | every other bundled library is off (CMAKE_USE_SYSTEM_*=ON) and the zig-* archives carry their own licences; CMake's install rules put the same texts under doc/cmake (cmsys/Copyright.txt, cmcppdap/NOTICE, cmlibrhash/COPYING); 2 is a repo-wide change and 3 adds a link-map step for one consumer's record | user |
| D311 | r-zig-pixi (its user, 2026-12-19, after build 1 was published): build 1 has no run dependencies, so r-zig's toolchain build, which reads the libraries in bin/cmake from conda-meta dependencies, finds none; r-zig also lost the linked packages' licence texts (with build 0 it copied them from the env) | a * build 2 ships licenses/cmake/LINKED (one line per zig-* package whose archive is on the link line, the whole pkg-config closure: `name<TAB>version<TAB>build`, sorted) built from the link line (each -l<x> naming lib<x>.a in the sub-prefix mapped to its owner through the host env's conda-meta, failing on no owner or two), licenses/cmake/linked/<name>/ with a copy of each such package's licenses/ files (failing on none), and about.license extended by every top-level AND term of their licences, checked by build.sh against recipe.yaml; b the same without the about.license change; c LINKED only (r-zig would download the packages for their licences); d restore the run dependencies (build 0); e decline (r-zig keeps the list by hand) | a, user 2026-12-19 (LINKED, then texts and SPDX field) | the list comes from the link line, so it follows a rebuild with no hand-kept copy; bin/cmake contains code under each of those licences, so the metadata describes the whole binary; depends stays [] (D310) | user |
| D312 | r-zig-pixi (2026-12-19): RcppParallel's system-TBB stress row fails against zig-onetbb _4 (`-ltbbmalloc`: no tbbmalloc, slice1 D55); asks for tbbmalloc and whether shared libtbb/libtbbmalloc is possible. RcppParallel 6.2.2 (tools/config/configure.R, R/zzz.R, R/tbb.R) dyn.loads libtbb and libtbbmalloc at load and links -ltbb -ltbbmalloc with -rpath to TBB_LIB, so a static libtbbmalloc.a alone does not pass the row | a no change: static-only (D55), the row uses RcppParallel's bundled TBB; b * build 5: tbbmalloc, and shared tbb and tbbmalloc (oneTBB's names) in lib/shared/ next to the static archives, a second shared-library exception after zig-openblas; c static libtbbmalloc.a only | b, user 2026-12-19 | the row is a boundary row: one TBB shared by RcppParallel and the packages linking it needs a shared TBB; lib/shared/ keeps -ltbb in lib/ on the static archive; tests/onetbb-shared.zig after tests/openblas-shared.zig (pkgtest2 unchanged, slice9 D284) | user |
| D313 | zig-onetbb build 5's shared libtbb on linux and macOS fails tests/onetbb-shared.zig: DWARF of zig's libunwind and libc++ names the build directory; toolchain/src/flags.zig gave -s to executable links (and Windows DLLs, D233) only, assuming no shipped linux or macOS shared library | a * fix the toolchain: -s also on -shared, -dynamiclib and -bundle links with no debug flag after the last -g0 (unit tests), zig-toolchain build number per D307 if only the shared libraries change; b strip in zig-onetbb's recipe only | a, user 2026-12-19 | the standing rule: core problems are fixed in core; every future shared library gets it | user |
| D314 | A Rust build environment for libs (r-zig-pixi's gifski request; the user's review, 2026-12-19), as compatible with zig as cargo-zigbuild: cargo's linker and cc-rs's CC/CXX/AR are zig-toolchain's wrappers | 1 rustc's link-word rules: a * a rust_words module in zig-toolchain-core (pure functions over os, arch and words, from rzig's rust.zig; r-zig's user agreed to move the rules that apply to every project), b a copy in libs; 2 Windows target: a * x86_64- and aarch64-pc-windows-gnullvm, b windows-gnu on win-64; 3 Rust source: a * conda-forge rust and cargo with the gnullvm rust-std from static.rust-lang.org tarballs (sha256 pinned, the same version as conda-forge's rustc), b all upstream tarballs; 4 crates: a * every Cargo.lock crate as a sha256-pinned source (the windows_*_gnullvm crates included) and cargo --offline --locked, b one vendored tarball | 1a 2a 3a 4a, user 2026-12-19 | gnullvm is built for UCRT, libunwind and compiler-rt (zig's runtime) and is the only MinGW Rust target on aarch64; r-zig's evidence (b15-langs F16-F26): both gnu and gnullvm link with zig after the rules; core keeps one copy of the rules for libs, r-zig and flang-pixi; each wrapper keeps its own target policy (libs: its target and the build host) | user |
| D315 | PR #53's cross-a osx-64 job: macos-weak.py fails zig-onetbb build 5 on the 12 weak imports of itt_notify.cpp.o in the new libtbbmalloc.a, the same object and symbols slice8 D254 allows in libtbb.a | a * allow the same 12 (archive, member, symbol) entries for libtbbmalloc.a; b build tbbmalloc without ITT | a, default 2026-12-19 | D254's reasons hold unchanged (oneTBB compiles the same itt_notify.cpp into tbbmalloc; `#pragma weak`, NULL-checked, in libSystem far below 13.0); any other weak import still fails | default |
| D316 | r-zig-pixi (its user approved asking, 2026-12-19): three more config scripts as D285, from r-zig's compat rerun (main 28bc5e2): pg_config (RPostgreSQL links with empty paths without it, then fails at load), mariadb_config/mysql_config (RMariaDB, RMySQL: mysql.h not found), curl-config (RCurl takes conda-forge's). CRAN configure scripts read: RPostgreSQL `pg_config` (listing), --includedir, --libdir and links `-L<libdir> -lpq` only; RMariaDB and RMySQL --cflags, --libs; RCurl --cflags, --libs, --version; every configure.win empty | 1: a * all three on linux and macOS, b mariadb and curl only; 2 (RPostgreSQL links -lpq alone, libpq.a needs libpgcommon, libpgport and OpenSSL): a * pg_config with --libs and r-zig told to add it, b merge libpgcommon/libpgport into libpq.a (OpenSSL still missing), c no pg_config | 1a, 2a, user 2026-12-19 | the D285 contract (relocatable, closed .pc flags, unix only); RPostgreSQL's own link line cannot carry a static closure, so the closure is pg_config --libs for its builder | user |
| D317 | PR #53's test jobs on osx-64, osx-arm64, win-64 and win-arm64: rattler-build cannot unpack zig-cmake build 2 ("failed to cache package"): licenses/cmake/LINKED (a file) and licenses/cmake/linked/ (a directory) are one name on case-insensitive file systems; linux passed | a * the directory becomes licenses/cmake/linked-licenses/<name>/ (LINKED keeps its path and format, r-zig told) and build.sh fails on any two paths that differ only in case; b rename LINKED instead | a, default 2026-12-19 | LINKED is the path r-zig reads; the case check catches the class of bug at build time on linux | default |
| D318 | r-zig-pixi's user (4a, relayed 2026-12-19, the libs user away under a keep-moving mandate): RcppParallel's Windows loader looks for tbb.dll and tbbmalloc.dll; zig-onetbb build 5 had libtbb12.dll and libtbbmalloc.dll | a copies tbb.dll/tbbmalloc.dll beside the MinGW-named DLLs (r-zig's first ask); b * the Windows shared libraries are tbb.dll and tbbmalloc.dll with libtbb.dll.a and libtbbmalloc.dll.a (patch 0003: TBB_WINDOWS_OUTPUT_NAME, empty DLL prefix in the shared build only), static libtbb12.a unchanged | b, default on evidence 2026-12-19, r-zig agreed | with copies, RcppParallel.dll would import the DLL its import library names (libtbb12.dll) while the loader had loaded tbb.dll: two TBB runtimes, or a DLL not found (lib/shared is not on the DLL path); with b RcppParallel's defaults work (no TBB_NAME) and there is one runtime; tests/onetbb-shared.zig checks the import libraries name the DLLs | default (mandate) |
| D319 | r-zig-pixi's user (7a, relayed 2026-12-19; the libs user had called librsvg a good second test of the Rust environment): zig-librsvg once the Rust environment works | a * librsvg 2.62.4 (the newest stable series) through its own meson build and cargo-c (conda-forge cargo-c 0.10.28, variants.yaml), static, no gdk-pixbuf, no rsvg-convert, no introspection; zig-cairo build 4 with cairo-gobject (needs zig-glib); on macOS locale_config's NSLocale lookup patched out and meson's Foundation dependency dropped (zig ships no frameworks, slice7 D172); meson's static mode off so the archive holds the Rust code alone; b skip meson and run cargo cbuild directly; c wait for core v0.6.0 | a, default under the mandate 2026-12-19 | upstream's own build path; cargo tree shows only locale_config (through objc, objc-foundation) needs Foundation on macOS, and it reads LANG/LC_* first anyway | default (mandate) |
| D320 | r-zig-pixi (2026-12-20, delta win2025 evidence): CRAN RDieHarder's configure.win runs its configure, which needs gsl-config (Rtools45 ships one); under r-zig it stops at "gsl-config not found" | a * zig-gsl build 4 ships bin/gsl-config on win-64 and win-arm64 too (the same POSIX sh script, run by R's busybox sh); b keep D285's unix-only rule | a, default on evidence (mandate) | D285 said Windows only where a configure.win needs it, and this one does | default (mandate) |
| D321 | r-zig-pixi's user (7a): an rsvg delegate in zig-imagemagick after zig-librsvg | a * zig-imagemagick build 1 with --with-rsvg on zig-librsvg, RSVG and CAIRO delegates required (configure sets CAIRO_DELEGATE with rsvg, which keeps coders/svg.c on rsvg's cairo rendering, off gdk-pixbuf), librsvg-2.0 among MagickCore.pc's Requires; the smoke reads an SVG from memory and checks two pixels; b keep ImageMagick's internal MSVG renderer only | a, default under the mandate 2026-12-20 | r-zig's magick Windows smoke can then check rsvg again; magick's SVG through librsvg is CRAN magick's behaviour elsewhere | default (mandate) |
| D322 | r-zig-pixi (2026-12-20, delta win2025 evidence, S10-F33): CRAN gifski on win-64 stops at `lld-link: error: undefined symbol: gifski_add_frame_png_file`; the C API has it only with the crate's png feature, and zig-libgifski build 0 used --no-default-features --features gifsicle | a * zig-libgifski build 1 adds the png feature (lodepng, already in Cargo.lock; gifski.h unchanged), the smoke resolves the symbol at link time, and build.sh drops rustc's -liconv on macOS when the archive names no _iconv symbol (S10-F34); b keep build 0 and patch CRAN gifski | a, default on evidence (mandate) | CRAN gifski calls the png entry point on every platform; one feature, no new crate | default (mandate) |
| D323 | S10-F32's fix: r-zig-pixi moved rzig's dso_fini object into zig-toolchain-core (src/shim/dso_fini.zig) in the v0.6.0-pre tree (commit 5023836, with M-22 rust_words), untagged while the users are away | a * vendor that exact tree (tree 4e8141e8...93e3, byte-identical to r-zig-pixi's build-19 copy), recorded as tag v0.6.0-pre and re-recorded when v0.6.0 exists; zig-toolchain builds dso_fini.o per linux arch and puts it first on every linux-gnu -shared link (not -nostartfiles/-nostdlib, executables, archives, @file links, macOS, Windows); zig-toolchain 0.4.0 _3; zig-onetbb build 6; builds go to delta's local channel only until the tag; b wait for the tag | a, default under the mandate 2026-12-20 | the crash is real (RcppParallel after unloadNamespace); the bytes are the ones core will tag; the recipe test checks a C++ shared library's destructor runs at dlclose | default (mandate) |
| D324 | zig-toolchain _3 changes one published payload: zig-openblas's linux .so (linux-64 and linux-aarch64) gains the dso_fini .fini_array entry (FINI_ARRAYSZ 8 to 16, weak __cxa_finalize; the same 491 exports, NEEDED and .text size); osx payloads and the zlib, protobuf, libxml2 controls (linux-64, win-64) are equal | a * zig-openblas build 1 on its four subdirs (one build number across subdirs), so the published _0 names keep their bytes; b leave build 0 (a rebuild would publish different bytes under a published name) | a, default under the mandate 2026-12-20 | a file name is final for its bytes (CONVENTIONS) | default (mandate) |
| D325 | zig-toolchain-core v0.6.0 is tagged (the tag names commit 5023836, the tree vendored as v0.6.0-pre, D323); zig-toolchain embeds vendor/zig-toolchain-core.txt (provenance.txt and every package's provenance line name the core tag) | a * re-record the tag as v0.6.0, zig-toolchain 0.4.0 build 4 (its payload differs from _3 only in bin/zig-toolchain, the 78 wrappers and nasm that link to it, and provenance.txt: omega 2026-12-21); b keep v0.6.0-pre recorded until the next toolchain change | a, user 2026-12-21 (open item 3) | the provenance names a released tag; one build number, no other change | user |
| D326 | S10-F35: the publish job's D96 step hung 35 min on one curl to repo.prefix.dev and the 30-min job timeout cancelled it before the upload | a * every curl in that step gets --connect-timeout 30, --speed-limit 1024 --speed-time 60 and --max-time 600 (a stalled or endless transfer ends as a curl error, which the step reports per file and fails on); b raise the job timeout only | a, user 2026-12-21 (open item 2) | a hang becomes a clear per-file error and a rerun, not a silent 30 minutes | user |

## Plan

1. zig-gsl: `bin/gsl-config` on linux and macOS; recipe test: the
   options, existing paths, tests/smoke/gsl.c linked with the script's
   flags and run.
2. zig-netcdf: `bin/nc-config`, `--has-*` from netcdf_meta.h; test: as
   above with tests/smoke/netcdf-v2.c, the features ncdf4 needs.
3. zig-hdf5: `bin/h5cc`, a wrapper around `$CC`; test: `-showconfig`
   parsed as hdf5r does, `-show -shlib`, `-show -c`, then h5cc itself
   (CC set to zig cc for the target) builds tests/smoke/hdf5-v2.c.
4. Consumer check on omega: CRAN's gsl, ncdf4 and hdf5r configured and
   installed with only the zig-* packages (the scripts on PATH).
5. zig-toolchain 0.4.0 with the nasm link (D286); zig-x265 and zig-aom
   use it; the toolchain test assembles through it.
6. pkgtest2 stays as it is (any change makes every package DIFFERS,
   slice9 D284).

## Findings

**S10-F1 V. The three scripts on linux-64, and CRAN's packages configured
through them (omega ~/libs/b10-nasm, ~/libs/b10-cran, 2026-12-17).**
zig-gsl, zig-netcdf and zig-hdf5 build and pass both their pkgtest2 test
and the new config-script test (linux-64, osx-64, osx-arm64 built on
omega; the programs run where the host is the subdir's OS and arch,
elsewhere linked only, as pkgtest2's smokes). gsl-config answers
`-I<sub-prefix>/include` and `-L<sub-prefix>/lib -lgsl -lgslcblas -lm`;
h5cc `-show -shlib` gives `-L... -lhdf5_hl -lhdf5 -lm -ldl -lz -lsz`.
Consumer check: in a pixi env with conda-forge's r-base 4.5 and gcc and
only the zig-* packages for the libraries (the scripts' directory first
on PATH), CRAN's gsl 2.1-9, ncdf4 1.24 and hdf5r 1.3.16 configure (gsl
found gsl-config; ncdf4: "netCDF 4.9.2", version 4 interface present;
hdf5r: "Found hdf5 with version: 1.12.1", HDF5_LIBS and HDF5_CPPFLAGS
from h5cc), install and load; bessel_J0(1) = 0.7651977, a netCDF-4
variable and an HDF5 dataset written and read back. The first test runs
on omega failed on the macOS packages: rattler-build runs a recipe's
tests on the build host after a cross build, and the Mach-O smoke cannot
run there (status 126); the test now runs the program only on its own
OS and arch.

**S10-F2 V. zig-cmake proof of concept for r-zig-pixi (omega
~/libs/b10-cmake, 2026-12-17; branch poc-zig-cmake, recipes/zig-cmake).**
r-zig-pixi's question: can a zig-built cmake replace Kitware's binaries
in its standalone toolchain (Kitware's linux-aarch64 cmake needs
GLIBC_2.28)? CMake 4.4.5 (r-zig's version), CMake's own build through
zig-toolchain 0.4.0, Ninja, Release; curl, libarchive, libuv, expat,
zlib, zstd, xz, bzip2, nghttp2 from the zig-* packages (static; their
pkg-config closure in CMAKE_<LANG>_STANDARD_LIBRARIES and their static
defines in CMAKE_<LANG>_FLAGS, which CMake's find modules add neither
of), jsoncpp, librhash, cppdap and kwiml bundled. Results:
- linux-64, linux-aarch64, win-64, win-arm64 build (Windows after adding
  -lole32 -loleaut32: CMake's MinGW link leaves out the oleaut32 of its
  Visual Studio setup helper, SysFreeString and SafeArrayDestroy).
  osx-64 and osx-arm64 did not at first (patched, S10-F3): cmFindProgramCommand.cxx (find_program's
  app-bundle executable, CFBundle) and cmGlobalXCodeGenerator.cxx (CFUUID,
  LaunchServices for `cmake --open`) include CoreFoundation, and Source/
  CMakeLists.txt links CoreFoundation and CoreServices; zig ships no
  Apple frameworks (slice7 D172).
- linux: NEEDED libc, libm, libpthread, libdl and the loader only, the
  newest symbol version GLIBC_2.17, no libstdc++ or libgcc_s (zig's
  libc++ is static). Windows: system DLLs and the UCRT's api-ms-win-*
  sets only (ADVAPI32, bcrypt, CRYPT32, KERNEL32, ole32, OLEAUT32,
  POWRPROF, Secur32, SHELL32, USER32, WLDAP32, WS2_32).
- curl's TLS: OpenSSL 3.6.0 on linux (CA: zig-openssl's default paths
  fallback, slice7 D186), Schannel on Windows.
- Build (the whole of CMake, ctest and cpack included, on omega's 104
  threads): 52 s linux-64, 75 s linux-aarch64, 157 s win-64, 116 s
  win-arm64. Package 8.5-8.7 MB; bin/cmake 18-20 MB, share/cmake-4.4 23 MB.
- Package: bin/cmake, share/cmake-4.4/ (Modules, Templates, Help, ...),
  licenses/cmake/ (LICENSE.rst and Licenses/); no ctest, cpack, docs.
- linux-64, natively: `cmake --version` is 4.4.5; a C project
  configures, builds and runs with zig cc; file(DOWNLOAD https://...)
  with TLS_VERIFY ON succeeds. Not yet run natively on linux-aarch64 or
  Windows.

**S10-F3 V. zig-cmake on all six subdirs, natively checked (omega, the
delta win2025 VM, omicron's linux-arm VM and host macOS, 2026-12-17).**
macOS builds with patch 0001 (CMake_NO_COREFOUNDATION on osx-*, the
user's choice 2026-12-17): find_program's app-bundle executable from an
XML Contents/Info.plist (else Contents/MacOS/<name>), Xcode object ids
from 24 random hex digits instead of CFUUID, `cmake --open` unsupported,
no -framework links; bin/cmake loads only /usr/lib/libSystem.B.dylib,
minos 13.0. Only the cmake target is built and installed by hand
(bin/cmake, share/cmake-4.4/{Modules,Templates}): cpack's macOS
generators need CoreServices too. Packages 7.7-8.7 MB, share 12 MB.
build.dynamic_linking.binary_relocation is off: the first linux-aarch64
package segfaulted at start on the Ubuntu 26.04 arm VM (glibc's
libc_nonshared pthread_atfork stub reads lld's __dso_handle at the image
base 0x1000000), because rattler-build's patchelf relink of an
executable without RUNPATH moves the program headers into a new LOAD
below the image (0xff0000-0xff4510 with aarch64's 64K alignment) and
leaves 0x1000000 unmapped; x86_64's 4K-aligned new segment still covers
the old base. r-zig-pixi had found and fixed the same (its b13 make, F1,
D1: binary_relocation false); a -fuse-ld=lld rebuild looked like a fix
only because it already had relocation off. Native runs: linux-64,
linux-aarch64 and win-64: `--version` 4.4.5, a C project configured with
Ninja and zig cc, built and run, file(DOWNLOAD https://cmake.org/)
with TLS_VERIFY ON succeeds (OpenSSL 3.6.0 on linux, Schannel on
Windows). osx-arm64 (omicron's host): `--version`, the C project built
and run; the download failed at first because omicron's LuLu firewall
blocks a new binary's network access ("Could not resolve hostname");
from a tree under ~/.pixi/ (the user's LuLu allow rule) the same
file(DOWNLOAD https://cmake.org/) with TLS_VERIFY ON succeeds. osx-64 under Rosetta: `--version`; the C
project's configure failed only because cmake passed -arch x86_64 to
the arm64 zig of the test (the test's setup, not cmake).

**S10-F4 V. The last open checks (omicron's host macOS under ~/.pixi,
omicron's win11-arm VM, 2026-12-17).** omicron's LuLu firewall allows
binaries under /Users/luciorq/.pixi/* only (r-zig-pixi's release-11
finding 11; the "DNS" failures of S10-F1's macOS test runs and S10-F3's
download were LuLu). From ~/.pixi/: the config-script packages' macOS
tests pass (osx-arm64 natively: both smokes print OK; osx-64 under
Rosetta: linked, not run, uname -m being arm64); zig-cmake osx-64 with
an x86_64 zig under Rosetta configures, builds and runs the C project
and downloads over HTTPS with TLS_VERIFY ON. win-arm64 natively (the
win11-arm VM): cmake.exe (ARM64 PE) `--version` 4.4.5, the C project
built and run (ARM64), the HTTPS download with TLS_VERIFY ON
(Schannel). zig-cmake is now checked natively on all six subdirs.


**S10-F5 V. zig-libgnurx missed by the D284 build-number bumps (release
dispatch 50117904117 on main 72e15ce, 2026-12-17).** The
build-number alignment job failed with 4 problems: zig-libgnurx 2.6.1
on win-64 and win-arm64 rebuilt as zig_<new hash>_1 while
zig_<old hash>_1 is published (DESIGN R15: one build string per
number). Cause: zig-toolchain 0.4.0 changes every variant hash, but
D284's 80 bumps came from the planner's DIFFERS list, which compares
the published test files; zig-libgnurx has no pkgtest2 test (the
Windows-only regex library is tested through its consumers), so it
was never listed. Fix: build.number 1 -> 2. Every other recipe of
the run is new (build number above the published one). Publish
needs the alignment job, so the dispatch published nothing.

**S10-F6 V. netcdf's strlcat and PostgreSQL's in one closure (zig-gdal
B7 step 1, linux-64, omega, 2026-12-17).** pkgtest2 --unique-c-symbols:
`strlcat defined in libnetcdf.a and libpgport.a`. glibc 2.17 has no
strlcat, so netcdf's libdispatch/dstring.c defines one (dstring.c.o, with
netcdf's other string functions, called from dutil, dpathmgr, ncjson and
oc2), and PostgreSQL's libpgport.a has its own (strlcat.c.o alone). With
libpq before netcdf on a link line both objects are pulled: a duplicate
definition. zig-netcdf build 5 renames its copy on linux:
-Dstrlcat=nc_strlcat, and a forced include declaring nc_strlcat, since
include/ncconfigure.h declares strlcat only `#ifndef strlcat` (the
first try, the define alone, failed with implicit declarations). macOS
has strlcat (netcdf defines none); on Windows ncconfigure.h maps it to
strcat_s. zig-netcdf build 5 linux-64: pkgtest2 "all checks passed", 0
duplicate symbols, smoke OK.

**S10-F7 V. GTiff's LERC codec needs GDAL's internal libtiff (same
build).** With zig-libtiff in place of GDAL's copy, the extended smoke
failed `GTiff COMPRESS=LERC offered`: the LERC codec (tif_lerc.c) is in
GDAL's libtiff, and zig-libtiff is built without it. libtiff stays
internal, as in builds before step 1; GDAL renames its symbols
(gdal_libtiff_symbol_rename.h) and it compresses with the external zstd,
libwebp, liblzma and libdeflate. libjpeg and libpng are external.

**S10-F8 V. TIFFInitZSTD is not in GDAL's rename list (same build).**
With the internal libtiff and zig-poppler's zig-libtiff in one closure:
`TIFFInitZSTD defined in libgdal.a and libtiff.a`. GDAL 3.12.4's
gdal_libtiff_symbol_rename.h renames every codec entry but this one;
patch 0002 adds it under ZSTD_SUPPORT. Then on linux-64: 0 duplicate
C-linkage symbols over 46 archives, the shared-object link, and the
smoke: 196 drivers; netCDF, HDF5, HDF4, PDF, PostgreSQL, MySQL,
JP2OpenJPEG, WEBP, GRIB, PNG, JPEG registered; GTiff offers ZSTD, LZMA,
WEBP, LERC and JPEG; ZSTD and WEBP (lossless) round trips; /vsicurl/
among the file systems; GPKG, GTiff, GeoJSON and OSR as before;
"all checks passed" (zig-gdal-3.12.4-zig_eccd4a1_0, 14.5 MB; a
statically linked smoke executable is 83 MB).

**S10-F9 V. libpq's Windows pthread emulation and winpthreads (zig-gdal
B7 step 1, win-64 and win-arm64, omega, 2026-12-17).** zig-gdal's smoke
link failed with `duplicate symbol: pthread_mutex_lock` (and
pthread_mutex_init, pthread_mutex_unlock, pthread_self,
pthread_getspecific, pthread_setspecific): `libpq.a(pthread-win32.c.obj)`
and zig's MinGW winpthreads `libmingw32.lib(mutex.obj)`. libpq compiles
PostgreSQL's minimal pthread (src/port/pthread-win32.c) into libpq.a on
Windows; a program that also uses winpthreads (here through other
closure members) pulls both. zig-libpq's own test never used winpthreads.
zig-libpq build 5 renames the six functions pq_* on Windows (compile-time
defines; pthread-win32.h declares them for every libpq source), and
tests/smoke/libpq.c now uses a winpthreads mutex on Windows. Not checked:
that the new smoke fails against zig-libpq build 4.

**S10-F10 V. zig-gdal B7 step 1 on all six subdirs (omega cross builds;
native runs, 2026-12-17).** zig-gdal-3.12.4 build 0, zig-netcdf build 5,
zig-libpq build 5 (Windows): rattler-build's package tests pass on all six
from omega (0 duplicate C-linkage symbols in each closure; smokes run on
linux-64, linked elsewhere). Native: linux-64 (omega), osx-arm64
(omicron host, under ~/.pixi), win-64 (delta win2025 VM, git bash): each
smoke ran OK (GDAL: 196 drivers, the 11 external ones, 5 GTiff
compressions, ZSTD and WEBP round trips, /vsicurl/ present; libpq with a
winpthreads mutex; netcdf). osx-64 under Rosetta: linked, not run (the
test runs smokes only on the target's arch). linux-aarch64 and win-arm64:
linked, not run; CI's native test jobs run them.

**S10-F11 V. The publish guard rejected every package after D276
(release dispatch 50180705629 on main de1ae41, 2026-12-18).** All build,
test, r-consumer and build-number alignment jobs passed; the publish job's
guard (D29) failed with `build_prefix=/out/bld/rattler-build_<pkg>_<hash>/build_env`
for every package (toolchain, noarch and 87 per subdir), so nothing was
uploaded. canonicalize.sh (slice8 D276) maps $LIBS_ZIG_OUT to /out in
the rendered recipe, and the guard still expected
$LIBS_ZIG_OUT/bld/...; this was the first publish since D276 (pull
request runs do not publish). The guard now accepts /out/bld/...; the
legs stay told apart by ZIG_BIN (only the default leg's artifacts are
downloaded anyway). The later publish steps (R15 comparison, upload,
verify) read no build path.

**S10-F12 V. zig-gdal was listed before its new dependencies (release
dispatch 50274174839 on main 8fe3c9d, 2026-12-18).** cross-a failed on
linux-64, linux-aarch64 and win-arm64 in zig-gdal's pkgtest2 test: the
test environment took zig-libpq and zig-netcdf build 3 from universe,
since build-libs (pixi.toml) listed zig-gdal ninth and both build 5
packages had not been built yet in the job. linux: `strlcat defined in
libnetcdf.a and libpgport.a` (S10-F6); win-arm64: duplicate
`pthread_*` (S10-F9). The smoke itself linked and ran. A check of
every recipe's zig-* host requirements against the order found
zig-gdal alone out of place (18 of them later, the last zig-poppler at
75). zig-gdal now follows zig-poppler-data. The omega builds (S10-F10)
did not show it: the local channel held the build 5 packages before
zig-gdal was built.

**S10-F13 V. r-consumer win-arm64 could not start Rscript with r-zig
build 18 (release dispatch 50284499061 on main 9a70083, 2026-12-18).**
The job set RSCRIPT to `Library/lib/R/bin/x64/Rscript.exe`; r-zig build
18's win-arm64 r-zig-slim (h5667933_18) has `Library/lib/R/bin/Rscript.exe`
and no bin/x64 (r-zig wave 19, its W18-N23-3: no sub-architecture on
win-arm64, as CRAN's R; win-64 keeps bin/x64). Run 50180705629 passed
with build 17. The job now takes bin on win-arm64 and bin/x64 on
win-64. In the same run, cross win-64 failed fetching zig-pixman's
source from cairographics.org (3 retries; the URL answered 200 minutes
later), so test win-64, r-consumer win-64 and build-number alignment
(39 problems, all "missing from expected subdir win-64") failed after
it. Every other build and test job passed, zig-gdal's test included
(S10-F12 fixed).

**S10-F14 V. zig cc's query words exit 1 with the glibc floor in the
triple (zig 0.17.1, 2026-12-18).** `zig cc -target
x86_64-linux-gnu.2.17 -dumpversion` prints "version '.2.17' in target
triple 'x86_64-unknown-linux-gnu.2.17' is invalid" on stderr and exits 1,
but still prints 22.1.8 on stdout; without the floor it exits 0. OpenBLAS's
Makefile.system reads `$(CC) -dumpversion | cut -f1 -d.` from stdout, so
its version checks stay right (zig-openblas logs only the noise).
r-zig-pixi widened it (-dumpmachine, -v, -### and every -print-* fail the
same way, cc and c++, both zigs) and made it zig-toolchain-core rule
M-21 (`query_words.target`: the triple without the floor for a query);
libs takes it at the next core re-vendor (D302 for the register).

**S10-F15 V. win-64: OpenBLAS 0.3.34's AVX-512 DGEMM kernel for clang
on Windows is wrong for K > 341 (delta VM, 2026-12-18).** Through R
(r-zig-slim build 18, R_ZIG_BLAS=<libopenblas_zig.dll>) a 2000 x 2000
crossprod on the SkylakeX core gave x[1,2] = 69.6011 instead of
68.94804305, then the process died (exit 1, no message); 200 x 200 was
right, and OPENBLAS_CORETYPE=Haswell, Zen or Prescott gave the exact
result. kernel/x86_64/KERNEL.SKYLAKEX takes dgemm_kernel_16x2_skylakex.S
for clang on Windows only; its stack buffer is too small for K > 341
(OpenBLAS #6232, #6265), fixed upstream by #6234 after the release. With
it as patch 0003 (D303): R products (crossprod, %*%, tcrossprod, K = 100,
341, 342, 700, 2000, 4000, and a complex crossprod) match R's own sums to
1e-10 on SkylakeX and Haswell, 1 and 4 threads. linux and macOS use
other kernel files.

**S10-F16 V. zig-openblas on the six subdirs (omega builds, native tests,
2026-12-18).** Every subdir builds (2-8 min on omega) and passes pkgtest2
(the static archive: openblas.pc, no build path, no duplicate C symbol,
the smoke linked and run) and openblas-shared (the shared library).
Exports: 77 of the 77 names R's dispatcher takes on every subdir, no
internal name (491 on x86_64 linux, 435 aarch64, 420 win-64, 493/437
macOS with the two linker symbols). Needs: linux libc, libm, libpthread,
the loader, highest GLIBC_2.7 (x86_64) / 2.17 (aarch64); macOS
libSystem only, minos 13.0; Windows system DLLs only (11 win-64, 13
win-arm64 with advapi32). Native runs (rattler-build test, the loader
program, R with R_ZIG_BLAS, the R product checks of S10-F15):

| subdir | host | core picked | R crossprod 2000 (ref -> openblas) |
|---|---|---|---|
| linux-64 | omega (Xeon, AVX-512) | SkylakeX | 4.20 s -> 0.03 s |
| linux-aarch64 | omicron linux-arm VM (M2 Pro) | neoversen1 | 3.29 s -> 0.04 s |
| osx-arm64 | omicron (M2 Pro, no SME) | neoversen1 (VORTEX) | 3.26 s -> 0.06 s |
| osx-64 | omicron, Rosetta | Nehalem (Haswell forced: ok) | checks only (the static smoke not run: S10-F17) |
| win-64 | delta win2025 VM | SkylakeX | 4.00 s -> 0.06 s (4 threads) |
| win-arm64 | omicron win11-arm VM | neoversen1 (VORTEX) | 3.65 s -> 0.08 s |

All results equal R's reference BLAS (x[1,2] = 68.94804305). win-arm64:
the registry patch (D299) reads MIDR_EL1 0x610f0000 (Apple, the VM's
host) and picks VORTEX instead of the generic ARMV8 kernels; a Neoverse
or Oryon Windows machine goes through other branches (CI's windows-11-arm
runner is Neoverse N2). OPENBLAS_CORETYPE=ARMV8 also gives exact
results in the R checks. macOS needed its own shared link: zig's Mach-O
linker takes neither -all_load nor -exported_symbols_list, so build.sh
merges the archive's objects (-r), makes every other global local
(llvm-objcopy --keep-global-symbols) and links the dylib from that.
win-arm64 builds with NO_SME (the SME kernels need a clang flag zig cc
refuses and are never chosen on Windows). rattler-build's binary
relocation is off (it added RPATH $ORIGIN/../../../lib). r-zig-pixi's
openblas-zen-check reads 14 vendor compares in the win-64 DLL (exit 1,
"keep"): #6027 keeps the compare and adds the core-name test after it;
the disassembly of setparam_HASWELL/ZEN/SKYLAKEX shows the
gotoblas_corename and strcmp calls against cooperlake, skylakex and
sapphirerapids after the compare, so the Haswell and Zen tables no
longer take the enlarged blocks.

**S10-F17 V. osx-64: zig's Mach-O linker drops OpenBLAS's x86_64 kernel
code after the first .L label (run 50406393136, 2026-12-18).** The
release run's test osx-64 2/2 (macos-26 runner, osx-64 under Rosetta)
failed: openblas-smoke-x86_64, the static smoke pkgtest2 links against
libopenblas.a, ends with SIGTRAP before its first line. omicron
reproduces it (Rosetta, with ROSETTA_ADVERTISE_AVX=0 and 1, every
forced core); S10-F16's osx-64 row ran only the dylib route, and
rattler-build on an arm64 host does not run the x86_64 smoke. The crash
report: dgemm_ -> dgemm_nn -> gotoblas->dgemm_beta (dgemm_beta_NEHALEM).
In the executable that function stops after its first branch, followed
by int3 filler; the dylib has the whole function. Cause:
common_x86_64.h ends each x86_64 kernel on Darwin with
.subsections_via_symbols (header flag SUBSECTIONS_VIA_SYMBOLS), and the
kernels' labels are named .L<n>, which Mach-O keeps as local symbols
(only L<n> is assembler-local): llvm-nm of dgemm_beta_NEHALEM.o lists
.L101 to .L999. zig's linker splits the code at each symbol and removes
the blocks no relocation reaches; the kernels reach them by falling
through. The arm64 Darwin EPILOGUE is empty, so osx-arm64 was not
affected (its CI smoke passed). The shared library merges the objects
with -r and does not remove blocks. Fix (D305): patch 0004, an empty
EPILOGUE on Darwin x86_64. Patched build (omega) on omicron under
Rosetta: the static smoke passes with the detected core (Nehalem, AVX
advertised or not) and with Haswell, Zen, Sandybridge, Nehalem,
Prescott, Core2 and Barcelona forced; the Bulldozer family ends with
SIGILL (FMA4/XOP, which Rosetta does not translate; never detected
there). The dylib loader test passes. Other zig-* archives with x86_64
Mach-O assembly in this form were not checked.

**S10-F18 V. zig-toolchain-core's strip rule (M-6) breaks `cc -v` and
`cc -###` (2026-12-19).** Adopting v0.5.0 (M-21): with the libs wrapper,
`-dumpversion`, `-dumpmachine` and `-print-file-name=` exit 0 without
the floor, but `x86_64-linux-gnu-cc -v` and `aarch64-linux-gnu-c++ -v`
still exit 1: zig runs a link (the system ld, Scrt1.o, "undefined
reference to main"). Cause: the wrapper computes Facts.debug_inputs
with debug_info.anyInput, which finds no debug info in a query (no
inputs), so core's strip rule adds -Wl,--strip-debug, and clang counts a
-Wl, word as an input. Bare zig 0.17.1 (x86_64-linux-gnu,
aarch64-macos.13.0): `zig cc -v` exits 0, `zig cc -v -Wl,--strip-debug`
exits 1; `-###` exits 0 either way but prints a link command with the
word; -dumpversion, -dumpmachine, -print-search-dirs, -print-file-name=,
--print-prog-name= and --version are not affected. r-zig-pixi measured
the same in rzig (core v0.5.0). Fix in core (D306): stripWanted is false
for a query (query_words.isQuery); unit test and table rows
M6-044..M6-047; without the change M6-044..046 fail. Register ZT-176.

**S10-F19 V. zig-toolchain with core v0.5.1 changes no package payload
(omega, 2026-12-19; D307).** Every package records the core release in
provenance/<pkg>.txt (D250), so a rebuild's .conda can never equal the
published file after a core change; the check compares the payload
(pkg-*), with only the provenance file's zig-toolchain-core line
removed. info/ differs as metadata only: paths.json (the provenance
file's sha256), rendered_recipe.yaml (the zig-toolchain package's
sha256; LIBS_ZIG_CACHE, set in CI). Built on omega with the v0.5.1
bytes (equal to the tag): zig-zlib, zig-sqlite, zig-expat, zig-openssl,
zig-abseil, zig-onetbb, zig-geos, zig-proj, zig-gmp, zig-mpfr, zig-glpk,
zig-nlopt and zig-udunits2 on linux-64, linux-aarch64, osx-64 and
osx-arm64 (52 packages), then, the user's narrowed list of builds that
run compiler queries, zig-openblas (`$(CC) -dumpversion`), zig-gsl
(autotools), zig-libpq (meson) and zig-hdf5 (CMake) on linux-64 and
osx-arm64 (8): 60 of 60 payloads equal. zig-openblas's linux-64 log had
69 "version '.2.17' in target triple ... is invalid" lines with v0.3.3
and none now. Windows cannot change (no glibc floor; the strip rule is
linux/macOS only). The wrapper (v0.5.1): 72 of 72 queries exit 0 (six
targets, cc and c++, -v, -###, -dumpversion, -dumpmachine,
-print-file-name=, --version), -### prints no link, `-v -o m m.c` links.
So zig-toolchain 0.4.0 _1 (a build number, as D266), not a version.

**S10-F20 V. Docs out of date with the repo (review, 2026-12-19, the
user's request).** README: published for Windows only, "no DLLs", the
Windows triples only, CI tests on the Windows runners only, no pointer to
CONTRACT.md or ZIG-TOOLCHAIN.md. CONVENTIONS.md: published packages
"built with conda-forge zig" (upstream zig since slice8 D242, D250), the
gated leg described as upstream zig (it is conda-forge zig), no
shared-library exception (zig-openblas), the slice-7 "ported recipe"
rule (every recipe but zig-libgnurx since slice 7, D304), no rule for
zig-toolchain-core, the r-zig-pixi scratch path. CONTRACT.md: section 1
"Built today for win-64 and win-arm64" and "still Windows-only until
ported" (slice 7 ported them, D204-D214), slices 8-10's zig-libltdl,
gpgme stack, zig-libuv, ImageMagick stack and zig-cmake not listed;
section 4 "published with conda-forge zig"; section 5 without the
D266/D307 build-number case; section 6/7 r-consumer pins `*_17` and
build 14 (it pins `*_18`, D289); section 7 tests on linux and Windows
only (every subdir's runner). DESIGN.md: licence table without 39
recipes of slices 3-10 (rows added from each recipe's about.license; the
older rows match their recipes). pixi.toml: build/build-libs
descriptions name the Windows pair only. All fixed on this branch.
Not changed: DESIGN.md's first-slice text (a dated record; a note now
points to the current rules). CONTRACT section 6's r-zig-owned text
(zig-font-ttf-liberation "planned for build 16", the unix heading's
"build 17 if", "Not in build 16: R itself") replaced with r-zig-pixi's
text of 2026-12-19 (checked against r-zig's recipe at builds 16-19).
Found while checking: `pixi run build-libs <linux or macOS subdir>`
reaches zig-libgnurx, whose recipe has no skip for those subdirs (its
`zt` falls back to x86_64-windows-gnu); CI is not affected (the planner
gives zig-libgnurx Windows legs only).

**S10-F21 V. canonicalize.sh built its tool inside the vendored
zig-toolchain-core (2026-12-19).** `zig build install --prefix ...` ran
with the vendored directory as build root, so zig left `.zig-cache/`
there: after a package build on omega the directory held `.zig-cache`
and tree-hash.zig gave 1428ddce... instead of v0.5.1's 9f02140d....
No build failed (recipes/zig-toolchain/build.sh hashes rattler-build's
copy of the sources), but the copy is no longer the tag's bytes, which
the core rule forbids (r-zig-pixi met the same with `zig build test`).
Fix: `--cache-dir "$prefix/zig-cache"`; a build that way leaves the
directory as it was (tree hash 9f02140d... after the tool is built,
gamma and omega).

**S10-F22 V. No other published macOS archive loses code as zig-openblas
did (S10-F17) (2026-12-19).** Scan of the newest zig-* package of every
name on universe for osx-64 and osx-arm64 (89 each): archive members
whose Mach-O header has MH_SUBSECTIONS_VIA_SYMBOLS (clang sets it on
every object, C included) and which define a local text symbol without
a leading underscore (an assembly label; C names start with `_`). The
check finds the unpatched osx-64 libopenblas.a (2382 members, among
them dgemm_beta_NEHALEM.o). One hit elsewhere: osx-64 zig-libgcrypt
1.12.5 _1, rijndael-aesni.o (47 inline-assembly labels: .Lenclast*,
.Ldeclast*, .Ladd16bit*, .Lcarry_skip*, .Ldone_ctr*); osx-arm64 none.
In an executable linked with zig (x86_64-macos.13.0) every one of those
labels follows its preceding instruction with no int3 filler, and on
omicron under Rosetta (libgcrypt's hwflist names intel-aesni) AES-128
ECB (FIPS-197 C.1), CBC both ways (SP800-38A F.2.1, F.2.2) and CTR
(F.5.1) give the published vectors. Those labels are all jump targets,
which keeps their blocks; zig-openblas lost blocks reached only by
falling through (its .L101). Scripts: scratchpad machoscan.sh,
arflags.py.

**S10-F23 V. The config scripts r-zig-pixi asked for again (2026-12-19)
were already on universe (D285, S10-F1).** r-zig-pixi asked for gsl-config, h5cc and
nc-config and cited zig-gsl _2, zig-hdf5 _2 and zig-netcdf _3 with no bin/: it had sorted
universe by timestamp, and the reproducible builds all carry 1700000000000. The published
zig-gsl 2.7.1 _3, zig-hdf5 1.12.1 _3 and zig-netcdf 4.9.2 _5 (linux-64, linux-aarch64,
osx-64, osx-arm64) ship the three scripts. The CRAN configure scripts were read again
(gsl 2.1-9, ncdf4 1.24, hdf5r 1.3.16; the same calls as listed under Why). S10-F1 used
conda-forge's R and gcc; this check used r-zig's R. On omega linux-64, in `pixi exec`
with r-zig-slim and r-zig-toolchain 4.6.2 *_18 and only zig-gsl, zig-hdf5 and zig-netcdf
for the libraries, R CMD's PATH found zig-libs/x86_64-linux-gnu/bin/gsl-config, and the
three packages installed from source and loaded: bessel_J0(1) = 0.7651976866, a deflated
netCDF-4 variable and an HDF5 matrix written and read back. Each package's .so needs only
libc, libm, libdl and libpthread. Windows has no scripts: the three
packages build there through Makevars.win (hdf5r's configure.win is empty), so the
user's "all six subdirs" needs no change. The same check on omicron osx-arm64
(~/.pixi/libs-cfgcheck) gives the same results; each .so needs only libR.dylib and
libSystem.

**S10-F24 V. What bin/cmake links (zig-cmake build 2, 2026-12-19)**
The link line is the pkg-config closure of the nine direct libraries, not
the nine alone: the same 18 zig-* packages on all six subdirs (brotli, bzip2, expat, libarchive, libcurl,
libiconv, libidn2, libpsl, libssh2, libunistring, libuv, libxml2, lz4,
nghttp2, openssl, xz, zlib, zstd). Their conda-meta licences add
ISC, MPL-2.0, Zlib, bzip2-1.0.6, curl, Unicode-TOU, LGPL-2.1-or-later
(libiconv, from libxml2 through libarchive) and three OR groups (libidn2,
libunistring, zstd) to CMake's own expression. libiconv's LGPL-2.1 and the
LGPL-3.0 alternatives of libidn2 and libunistring are now linked statically
into a program; zig-cmake ships their texts and the exact package
versions, whose recipes give the sources (LINKED). The first build with
the old expression failed on all six subdirs with the missing terms, as
intended. On Windows libcurl uses Schannel, but -lcrypto (zig-openssl) is
still on the link line (libarchive and libssh2). Build 2 on omega, all six
subdirs: bin/cmake byte-identical to build 1, the only new files LINKED
(18 lines) and 25 licence files under linked/, depends [], the new
about.license.

**S10-F25 V. manifest/universe.tsv is stale (r-zig-pixi, 2026-12-19,
checked on main 5bcabb2).** 81 rows per subdir; universe has 89 zig-*
names per subdir. zig-aom, zig-cmake, zig-imagemagick, zig-libde265,
zig-libheif, zig-libraw, zig-openblas and zig-x265 are missing: the file
was last regenerated after slice 8 (`pixi run manifest`, d9a841b).
manifest.py's selection is correct (version, then build number, then
timestamp). To regenerate after this branch's packages are published. Regenerated on fix-slice10-followups after the
slice10 release (2026-12-21): 90 rows per subdir (91 on Windows with
zig-libgnurx), every new build named; zig-cmake is left out by design (no
.pc, no archive).

**S10-F26 V. zig-toolchain 0.4.0 _2 (D313) changes no published payload
(omega, 2026-12-19).** First form (-s on shared links) fixed linux's
libtbb.so.12 (2.8 MB with DWARF naming the build directory, 0.66 MB
without) but not macOS's libtbb.12.dylib: CMake's link passes
`-install_name @rpath/libtbb.12.dylib`, and libs' own value-taking list
lacked -install_name, so the `@rpath/...` word read as an `@file` and the
link got no -s (traced with ZIG_TOOLCHAIN_TRACE). flags.zig now uses
zig-toolchain-core's lib_words.takes_value (it has the macOS link
options). With that: toolchain unit tests pass; zig-onetbb build 5's
tests/onetbb-shared.zig passes on all six subdirs (the loader ran on
linux-64: TBB_runtime_interface_version 12160, scalable_* calls); and
the payload (pkg-*, provenance lines naming zig-toolchain removed) of
zig-zlib, zig-sqlite, zig-expat, zig-openssl, zig-abseil, zig-geos,
zig-proj, zig-gmp, zig-mpfr, zig-glpk, zig-nlopt, zig-udunits2,
zig-protobuf (protoc), zig-gsl, zig-libpq and zig-hdf5 on linux-64,
osx-arm64 and win-64, and zig-openblas on the four linux and macOS
subdirs, equals the published file: 52 of 52. zig-openblas's shared
library does not change because its own link line has no -g0, so core's
-Wl,--strip-debug (M-6) already applied. So zig-toolchain 0.4.0 _2, a
build number (as D307), and no other package is bumped.

**S10-F29 V. zig-cmake build 2 did not unpack on macOS or Windows (PR #53
CI, 2026-12-19).** The four non-linux test jobs failed at rattler-build's
package cache ("failed to cache package: failed to interact with the
package cache layer") on zig-cmake-4.4.5-zig_*_2: the package held both
licenses/cmake/LINKED and licenses/cmake/linked/, which a
case-insensitive file system (APFS default, NTFS) cannot hold; omega's
linux builds and tests could not see it. D317's fix renames the directory
and makes build.sh refuse paths that differ only in case.

**S10-F32 V. Linux shared libraries run their C++ destructors after
dlclose (r-zig-pixi, omega linux-64, 2026-12-20).** RcppParallel on
zig-onetbb 5's lib/shared installs, loads and runs; after
unloadNamespace("RcppParallel") R segfaults at exit ("memory not
mapped"; without the unload it exits 0). libtbb.so.12 references
__cxa_atexit but has no FINI_ARRAY: zig links linux-gnu shared libraries
without crtbeginS.o, whose .fini_array entry calls
__cxa_finalize(__dso_handle) at dlclose, so glibc runs the destructors at
exit after the library is unmapped. Every linux .so the wrapper links has
it (zig-openblas's libopenblas_zig is C; checked when relinked). The fix
is r-zig's dso_fini object (rzig Z9), moved into zig-toolchain-core
(src/shim/dso_fini.zig) and linked first on linux -shared links by
zig-toolchain; zig-onetbb relinked. tests/onetbb-shared.zig now requires
a FINI_ARRAY and a __cxa_finalize reference on linux, and its loader
unloads both libraries before it returns.

**S10-F27 V. zig-libgifski 1.32.0, the first Rust recipe (D314; omega,
delta's win2025 VM, omicron's win11-arm VM and host macOS, 2026-12-19).**
conda-forge rust 1.100.1 with its noarch rust-std for the linux and
apple targets, and Rust's rust-std-1.100.1 tarballs for x86_64- and
aarch64-pc-windows-gnullvm (copied into rustc's sysroot). cargo with
zig-toolchain's wrappers as linker (target and linux-64 build host) and
cc-rs compilers builds the staticlib on all six subdirs with the current
wrapper (no rust_words rules needed for a staticlib: only build scripts
link). Crates: all 96 packages of gifski's Cargo.lock as pinned sources
(95 .crate files with Cargo.lock's checksum, one git package at its
locked commit), written by .github/scripts/crate-sources.zig; cargo
--offline --locked needs every package of the lock (an offline resolve
without ffmpeg-sys-next, a git package of the unused `video` feature,
failed). The first smoke links failed on _Unwind_* (linux, Windows),
_GCC_specific_handler and WaitOnAddress (Windows): rustc's
native-static-libs (linux `-lgcc_s -lutil -lrt -lpthread -lm -ldl -lc`,
macOS `-lSystem -lc -lm`, gnullvm `-lkernel32 -lntdll -luserenv
-lws2_32 -ldbghelp -lsynchronization`, no unwinder named) now go into
gifski.pc in zig's names (-lunwind, the synch API set; -lc and -lSystem
dropped); r-zig-pixi added the same rule to zig-toolchain-core
(rust_words nativeStaticLibs, v0.6.0). Package tests (tests/smoke/
gifski.c: three frames through the writer thread, a GIF89a out) pass and
run natively on linux-64, osx-arm64, osx-64 (Rosetta), win-64 and
win-arm64; linux-aarch64 built and linked only. Two clean builds of all
six subdirs give identical payloads.

**S10-F28 V. The D316 config scripts with CRAN's packages (omega
linux-64 and omicron osx-arm64, 2026-12-19).** zig-libpq build 6,
zig-mariadb-connector-c build 4 and zig-libcurl build 6 build and pass
their tests on all six subdirs; the config-script tests (each option,
paths under the installed sub-prefix, the package's smoke linked with
exactly the printed flags) run natively on linux-64 and osx-arm64. The
first osx-arm64 run failed: macOS's /bin/sh (bash 3.2) cannot parse a
case pattern's lone `)` inside `$(...)` (mariadb_config's --include and
--libs_sys); the patterns now carry the leading `(` (POSIX), and dash on
linux had parsed both. With r-zig-slim and r-zig-toolchain 4.6.2 *_18 and
only these three packages (no conda-forge postgres, mariadb or curl in
the build), CRAN's RMariaDB 1.4.0 (through mysql_config, which it prefers
when both exist), RMySQL 0.11.3, RCurl 1.98-1.20 (libcurl 8.18.0,
OpenSSL/3.6.0) and RPostgreSQL 0.7-8 (pg_config listing, PostgreSQL
16.10, its pqconftest "runs fine") install from source and load; each
.so needs only libc, libm, libpthread, libdl and libR. RPostgreSQL's link
line names only `-lpq` and still loads and reaches libpq (a refused
connection to 127.0.0.1:1): r-zig's zig-cc completes the static closure,
so under r-zig no LIBS is needed. R CMD puts zig-libs/<triple>/bin first
on PATH: the env's bin/curl-config (conda-forge's, from r-zig-slim's
dependencies) was not used.

**S10-F30 V. The D285 config-script recipes ran the host's pkg-config
(omega, 2026-12-20).** zig-gsl build 4's first Windows build stopped at
"pkg-config: command not found" while writing gsl-config: no recipe of
zig-gsl, zig-netcdf or zig-hdf5 lists pkgconf, so their build.sh took
whatever pkg-config the build machine's PATH had (/usr/bin on omega and
on the hosted runners; PKG_CONFIG_LIBDIR still pointed it at the
sub-prefix's .pc files, so the published scripts' flags are right). All
three now require pkgconf ==${{ pkgconf }} (zig-gsl build 4, zig-netcdf
build 6, zig-hdf5 build 4).

**S10-F33 V. zig-libgifski 0 lacked gifski_add_frame_png_file
(r-zig-pixi, delta win2025, 2026-12-20).** CRAN gifski on win-64 links
libgifski.a and stops at `lld-link: error: undefined symbol:
gifski_add_frame_png_file`: the C API has it only with the crate's png
feature, and build 0 used --no-default-features --features gifsicle.
D322 (default on evidence under the mandate): build 1 adds png (lodepng,
already in the lock; gifski.h unchanged), and the smoke resolves the
symbol at link time.

**S10-F34 V. The png feature adds -liconv on macOS (omega, 2026-12-20).**
zig-libgifski build 1's osx-64 and osx-arm64 smoke links stopped at
"unable to find dynamic system library iconv": rustc's native-static-libs
became `-liconv -lSystem -lc -lm` (the libc crate's #[link(name =
"iconv")] on apple targets), yet llvm-nm -u lists no iconv symbol in
either archive. build.sh drops -liconv for apple targets when the archive
names no _iconv symbol and keeps it otherwise (a real use then fails the
smoke link).

## Next: zig-v8, the Linux phase (r-zig-pixi's 6a, planned 2026-12-19)

Demand (r-zig-pixi's just-works lane, CRAN 2026-12-04): V8 8.3.0 is
rank 96 of 5,715 compiled packages (297,204 downloads a month), 43
direct and 311 hard dependents in all (gt through juicyjuice, gtsummary,
jsonvalidate, DiagrammeRsvg, dagitty, katex, ggdag, rmapshaper,
geojsonio); far above librsvg (35) and gifski (6). r-zig's stress table:
V8 works on macOS and Windows with the downloaded libc++ bundles and fails
on linux (jeroen's archive is libstdc++), so linux comes first.

1. Source: node's deps/v8 (V8 14.6 as CRAN's bundles) with a pinned
   Chromium build/ and tools/clang (git revs, not gitiles tarballs, which
   are not byte-stable); no depot_tools or gclient. gn, ninja and python
   from conda-forge (variants.yaml pins).
2. Toolchain: is_clang=true, clang_base_path at a directory of
   zig-toolchain wrapper links (clang, clang++, llvm-ar), use_sysroot=false,
   use_custom_libcxx=false (zig's libc++, as r-zig's C++), treat_warnings_
   as_errors=false, is_component_build=false, v8_monolithic=true,
   v8_use_external_startup_data=false, v8_enable_i18n_support=false,
   v8_enable_sandbox=false (as jeroen's debian-12-libcxx build). Linux
   floor glibc 2.17 (checked with llvm-nm on the archive).
3. Host tools: mksnapshot and torque built for linux-64 and run during
   the build; for linux-64 that is the target itself, so the first package
   is linux-64; linux-aarch64 needs v8_snapshot_toolchain set to the host
   (an arm64 simulator snapshot), the largest unknown (guess).
4. Package: lib/libv8_monolith.a (60-120 MB), include/ (v8*.h, libplatform,
   cppgc), a v8.pc closing over zig's libc++; test: a smoke that creates an
   isolate and runs a script (as CRAN V8's configure check).
5. Then macOS (mach/libkern headers, guess) and Windows (MSYS2's 17
   patches ported), each only once linux is published and r-zig's V8 row
   passes. Estimate 5-8 weeks overall (guess); the linux phase first.

**S10-F31 V. zig-librsvg's first build bundled the C libraries (omega,
2026-12-20).** Build 0 built and passed its tests on all six subdirs
(linux-64 ran the smoke: red, blue and gradient pixels, a PNG), but its
librsvg-2.a was 160 MB with 4,283 members, among them libffi's unix64.o
and win64.o and glib's vasnprintf.c.o: meson's default_library=static sets
PKG_CONFIG_ALL_STATIC and SYSTEM_DEPS_LINK=static, so every -sys crate
asked rustc for static=<lib> and rustc copied those archives into the
staticlib. A consumer linking librsvg-2.0.pc (whose Requires name the
same libraries) would get two copies, two GObject type systems among
them. The test had no --unique-c-symbols, so it passed. Patch 0001 drops
both settings and the test now checks for duplicates.

**S10-F35 V. Releasing slice10 (2026-12-21).** Two things delayed the
publish. 1) GitHub fixes the vars context when a run is created: main's
push run for #56 (created 11:59Z) skipped its publish job although
CONDA_PUBLISH was set at about 13:23Z, before that job started; the
dispatch created after the set published. So CONDA_PUBLISH must be set
before the merge or dispatch whose run is to publish. 2) The dispatch's
publish job timed out (30 min) inside "New or published with the same
recipe": one curl to repo.prefix.dev hung (--retry 3, no time limit) and
the upload step never ran; prefix.dev answered every probe in under a
second minutes later, and `gh run rerun --failed` published all 80 files
(D326 bounds those curls). The published names, build strings, depends
and constrains equal the local channel's (0 differences, 77 files), so
`rz-push.sh sync` replaced the local builds and r-zig relocked hashes
only.

**S10-F36 V. Non-ASCII text in the repo (2026-12-21).** The rule is
ASCII repo text; 27 files broke it. Changed: DESIGN.md and the m0, m5,
slice1, slice2, slice5, slice6, slice7 and slice8 PLAN.md files (the
recommended-option star becomes `*` as in the later menus, the section
sign `section `, arrows `->`, the ellipsis `...`, the multiplication
sign `x`, dashes `-` and `--`, `>=`, `!=`; quoted text samples as code
points), and tests/r/smoke.R (its UTF-8 test strings as R `\u` escapes:
the same strings, checked with R). Left for each package's next build
number, because these files are recorded in published packages
(info/recipe and the test files) and R15 forbids a change under a
published name: the comments of recipes/zig-poppler-data/recipe.yaml
and recipes/zig-libpsl/recipe.yaml, and the comments and labels of
tests/smoke/{libiconv,libiconv-v2,libpsl,libunistring,pcre2,pcre2-v2,
glib,poppler-data,poppler-data-v2,icu,icu-coll,libidn2,libxml2,
oniguruma}.{c,cpp}. Not changed: recipes/zig-readline/patches/0006
(readline's own patch, applied byte for byte) and the vendored
zig-toolchain-core tree (its tree hash; one README there).
