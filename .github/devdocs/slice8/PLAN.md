# slice8: after slice 7's publishes: R's open library demands, toolchain build 4, reproducibility, the manifest

Started 2026-12-08 on top of slice 7 (slice7/PLAN.md: D166-D217,
S7-F1..F50), while PR #24 was in CI; slice 7 was published in two stages
(S7-F50, S8-F12). Interface: CONTRACT.md. Decisions continue at D218;
findings are S8-F1 onward. The tables and findings below were collected
in the session notes (s8/DECISIONS.md) while the branches were built.
Porter notes with full evidence stay outside the repo (s8/*-NOTES.md;
omega ~/libs/b8-*/logs).

Tags: **V** verified, **I** inferred, **A** assumption.

## Branches and PRs

- PR #25 feat-toolchain-b4 (merged 2026-12-09): zig-toolchain build 4,
  the CI test retry (D238 PR 1).
- PR #26 feat-s8-libs (merged 2026-12-09): zig-libltdl, the gpgme stack,
  zig-libuv, zig-xz 2 (xz tool), zig-protobuf 2, zig-glib 1 and
  zig-libidn2 2 (macOS floor), openssl/netcdf/proj/geos/gdal rebuilds,
  the macOS weak-import check (D238 PR 2). Published by its merge run.
- feat-manifest: this record and the manifest (D220).
- feat-cairo-gdi: zig-cairo-gdi, on hold (D221, S8-F2).
- luciorq/zig-toolchain-core (D247): the shared repo, created
  2026-12-11; v0.1.0 (the setjmp shim, the test-table format, the
  tree-hash tool) tagged at 7ef62d6; v0.2.0 (the shared linker table and
  link rules, M-6) tagged at 00111aa on 2026-12-12 (S8-F47).
- feat-toolchain-core-shim: zig-toolchain 0.3.0 (D248-D250): the
  zig-toolchain-core copy and its setjmp shim (M-3), every -mtune=
  dropped (M-19), the COFF object name from -o (M-7), ZIG_LIBCXX unset
  (M-16), core's link rules (M-6, D249), upstream zig as the release zig
  with provenance (M-17, D250); a full rebuild of every package.

## Next steps (2026-12-09)

1. Done: the slice-8 set is published (S8-F19, after S8-F18).
2. This PR: the manifest regenerated after that publish (pixi run
   manifest), this record.
3. D194/D242: upstream zig via the ziglang.org archive: now the
   release zig on feat-toolchain-core-shim (D250; feat-upstream-zig's
   work moved there). zig-toolchain-core v0.3.0 (M-5 and M-6, D249,
   D256) is checked in (S8-F52); next its PR, then a full rebuild and
   publish. r-zig build 17 (the shim) is published, so r-consumer
   pins it and has no win-64 allowance (D251, S8-F46).
4. Housekeeping with the user's OK: the merged worktrees (wt/slice5,
   wt/fonts, wt/unix, wt/rlibs, wt/xz, wt/tc4, wt/s8libs; wt/cairogdi
   stays) and omega's `~/libs/b7-*` and `~/libs/b8-*` trees.
5. When the recipes change for another reason: drop zig-poppler's
   -D__need_float_float=, zig-protobuf's own -s and zig-abseil's patch
   0003 (all redundant with toolchain build 4; abseil changes two .pc
   files); a CI check of shipped executables (no build path, no .pdb),
   run like macos-weak.py rather than in tests/pkgtest2.zig (which every
   published package carries).
6. A native macOS 13 run of zig-glib 1 and zig-libidn2 2 if a host with
   macOS older than 15.4 is available (CI's macOS runners are newer than
   the floor, so they cannot show the D240 crash).
7. Waiting on r-zig-pixi: zig-cairo-gdi (their Windows cairo choice);
   a shared libc++ package and then JAGS (S8-F9, D231, their wave 17 or
   18); zig-openblas (D241, their wave 18, LAPACK through flang-zig;
   package name, shared layout and variant selection agreed in
   CONTRACT.md first); .conda metadata
   normalisation (D234, with their open menu).

## Decisions

| ID | Question | Options (* = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D218 | Work order while #24 runs | missing R libraries (libltdl, gpgme stack, JAGS research); toolchain build 4 follow-ups; D194 upstream zig for dev builds; ncurses upstream report | all but the upstream report ("No upstream reporting, but document well the findings and solutions"), user 2026-12-08 | | user |
| D219 | r-zig-pixi's requests (2026-12-08 brief): which to start | reproducibility audit *; GDI-only cairo for Windows; publish the P17 manifest; CONTRACT.md updates | all four, user 2026-12-08 | r-zig's item 1 (R's libraries on linux/macOS) was already on universe (S7-F50) | user |
| D220 | Where the P17 manifest lives | a * repo file manifest/universe.tsv, regenerated from universe by a pixi task after each publish, committed in a PR; b publish job attaches it to a GitHub release; c noarch conda package on universe | a, user 2026-12-08 | simple, reviewed, consumers pin a commit | user |
| D221 | Form of the GDI-only cairo for R's Windows device | a * separate Windows-only package zig-cairo-gdi (libcairo-gdi.a, cairo-gdi.pc; win32 + image surfaces + png, no FreeType/fontconfig), side by side with zig-cairo; b a build-string variant of zig-cairo with the same names (mutually exclusive); c split zig-cairo's FT/fc backends out of cairo.pc (patching upstream) | a, user 2026-12-08 | R and packages needing full cairo share one env | user |
| D222 | libltdl's compiled-in search path on linux | a * libtool's generic `/lib:/usr/lib` (macOS adds /usr/local/lib); b the build machine's ld.so.conf; c multiarch dirs per target; d empty | a | never a build-host property | my default (porter's pick) |
| D223 | libltdl.pc (upstream ships none) | a * recipe-written: -lltdl, plus -ldl on linux (glibc 2.17 keeps dlopen in libdl); b none | a | pkg-config is the interface (CONTRACT 3) | my default |
| D224 | libgpg-error's SYSCONFDIR | a * neutral non-existent /zig-libs/&lt;dir&gt;/etc (as OpenSSL, D186); b /etc | a | no host config read by accident; relocatable | my default |
| D225 | libgcrypt's fixed /etc/gcrypt/{random.conf,hwf.deny} and fips_enabled | a * keep upstream (read only if present); b patch to a neutral path | a | system policy files, harmless when absent | my default |
| D226 | gpgme's gpg lookup; GnuPG itself | a * PATH (upstream default), nothing compiled in, no GnuPG shipped, documented; b --enable-fixed-path; c $CONDA_PREFIX/bin first by patch; later maybe zig-gnupg | a | rhdf5 only links it; no build/env path compiled in (r-zig's repro item 2) | my default |
| D227 | how dependent configures find libgpg-error (they run gpgrt-config) | a * a build-time gpgrt-config stand-in calling pkg-config (never installed), a zig-toolchain subcommand later; b ship gpgrt-config in bin/ | a | no script with paths in the package | my default |
| D228 | -lpthread/-ldl missing from gpg-error.pc and libgcrypt.pc | a * keep the build system's output (D199 a); b add on linux | a | D199: zig links glibc's libpthread/libdl implicitly | my default |
| D229 | libgcrypt assembly | a * configure's choice on all six; b --disable-asm on win-arm64 until a native run | a | x18 untouched (grep); CI's native win-arm64 test is the check; revisit on failure | my default |
| D230 | JAGS for rjags/runjags (rjags dyn.loads &lt;moddir&gt;/&lt;name&gt;.so modules and calls libjags' C++ API; runjags builds its own module against -ljags; JAGS needs BLAS/LAPACK; conda-forge jags is linux/macOS only, libstdc++) | a * defer: rjags/runjags stay known failures; settle BLAS/LAPACK first, then prototype a shared zig-jags on linux-64; ask r-zig about patching rjags; b shared zig-jags as a documented exception; c static zig-jags plus an rjags patch (loses runjags' module); d leave to conda-forge | a, user 2026-12-08 | no option fits the static rule without BLAS/LAPACK and an r-zig decision | user |
| D231 | Exception to CONTRACT section 2 (static only) for a shared zig-jags (libjags, libjrmath, modules; R's Rblas/Rlapack), r-zig's user's preference (2026-12-08: no rjags patch) | a * accept, scoped to zig-jags; b decline; c accept after a linux-64 prototype | c, user 2026-12-08 | prove exceptions across DSOs and the Rblas/Rlapack link first | user |
| D231 (final) | zig-jags after the prototype (S8-F8) | a * no-go now: linux/macOS use conda-forge's jags (works with r-zig `_15`; `_16` needs R_ZIG_ENV_LIBS=1), Windows rjags/runjags stay known failures; ask r-zig about a shared-libc++ link mode or a zig-built shared libc++, then revisit all three OSes; b go with conda's shared libc++ and the exception list; c drop JAGS entirely | a, user 2026-12-08 | the only working form needs ~10 exceptions and still leaves Windows out | user |
| D232 | Where a fixed SOURCE_DATE_EPOCH is set (S8-F6: openssl's build date, netcdf's `__DATE__`/`__TIME__`) | a * zig-toolchain activate.sh exports `${SOURCE_DATE_EPOCH:-<one fixed constant>}` (toolchain build 4); b per recipe (openssl, netcdf) | a, user 2026-12-08 | covers every recipe that embeds a date | user |
| D232 (amended) | How build 4 sets SOURCE_DATE_EPOCH, given rattler-build sets its own (the build time) | a * always override: activate.sh exports ${ZIG_LIBS_SOURCE_DATE_EPOCH:-1700000000}; b per recipe | a, user 2026-12-09 | the :- form kept rattler-build's value (S8-F15) | user |
| D233 | Windows executables' PDB hash (20 bytes per link, S8-F6; flang-pixi saw the same) | a * the wrapper adds -s to Windows link steps (executables and DLLs; build 4, with the "strip shipped executables" follow-up); b LDFLAGS=-s in zig-protobuf; c accept | a, user 2026-12-08 | identical bytes, and no unshipped PDB | user |
| D233 (detail) | Windows -s when the caller asks for debug info (-g after -g0) | a * keep the exception (our builds pass -g0); b strip every link | a, user 2026-12-09 | | user |
| D234 | rattler-build's .conda metadata (times, paths, random depends order) | a * accept for now: judge reproducibility by the payload (paths.json sha256s, archives); revisit with r-zig's open post-processing menu; b normalise each .conda after the build (flang's canonicalize-conda.py plus sorted depends) | a, user 2026-12-08 | do the same as r-zig once they decide | user |
| D235 | the clang ident in objects changes with conda-forge zig rebuilds | a pin the conda-forge zig build in variants.yaml; b * accept and record the resolved zig build per publish (upstream zig after D194 is pinned per platform anyway) | b, user 2026-12-08 | only ident strings change (S7-F5) | user |
| D236 | r-zig's request (2026-12-08): an `xz` executable (with zig-* replacing conda-forge in R's env, macOS has no xz for tar -J; the curl package's configure broke) | a * zig-xz build 2 ships xz (static, -s) in the sub-prefix bin/, like protoc (on R CMD's PATH via r-zig); all six subdirs; b the env's $PREFIX/bin (clashes with conda-forge's xz); c a separate zig-xz-tools package | a, user 2026-12-08 | consistent with protoc; no clash | user |
| D237 | Extra rebuilds on toolchain build 4 (a toolchain bump rebuilds nothing by itself: recipes pin zig-toolchain by version) | a * openssl + netcdf (build-number bumps; SOURCE_DATE_EPOCH removes their dates, S8-F6); b *? second source URLs (GitHub releases) for proj, geos, gdal after S8-F10's 502 (a source change needs a bump); c nothing else | a and b, user 2026-12-08 | | user |
| D238 | Order of the next stack | a * toolchain build 4 first (PR 1, with the CI test retry S8-F4), the slice-8 packages on top (PR 2: libltdl, gpgme stack, zig-xz `_2`, zig-protobuf `_2`, D237 bumps), the manifest after the publish (PR 3); b packages first | a, user 2026-12-08 | packages publish built with build 4 from the start | user |
| D239 | r-zig's request (2026-12-09): a static zig-libuv (CRAN fs: `pkg-config libuv`, else its bundled copy or, on macOS, a download) | a * add to PR 2 (feat-s8-libs), all six; b build now, separate later PR; c not now | a, user 2026-12-09 | plain C, CMake | user |
| D240 | macOS calls newer than the 13.0 floor in published zig-glib (pipe2) and zig-libidn2 (strchrnul) | a * fix the recipes in PR 2 (libidn2 ac_cv_func_strchrnul=no; glib without pipe2 on macOS; build-number bumps) plus a check that macOS archives have no weak imports; b also -Werror=unguarded-availability-new in the wrappers; c leave | a, user 2026-12-09; the check runs as a CI step over the built archives (in tests/pkgtest2.zig it would change every published package's test files, so all 76 would be DIFFERS) | catches link-only probes, which the flag does not | user |
| D241 | zig-openblas for R's BLAS dispatcher (S8-F17) | a * accept for wave 18: a scoped "shared by design" exception to CONTRACT section 2 for zig-openblas only, six subdirs, pthreads and OpenMP (libomp) build-string variants, LAPACK from OpenBLAS's C translation (C_LAPACK=1, no Fortran); b pthreads only first; c start a linux-64 prototype now; d decline | a, user 2026-12-09, with LAPACK corrected to flang-zig's Fortran LAPACK, never C_LAPACK: the user's earlier OpenBLAS decision (2026-12-04) holds (C_LAPACK is an f2c copy of LAPACK 3.9.0 whose .c files missed 2026 Reference-LAPACK fixes, e.g. dbdsqr, dlasd2, dgejsv in v0.3.34; r-zig's Windows R already links flang FLIBS) | after one R ships, as r-zig asked; the exception is named in CONTRACT when built | user |
| D242 | Where upstream zig comes from for D194 (development builds on upstream zig) | a * the ziglang.org 0.17.1 release archive, sha256 pinned (index.json: x86_64-linux 3581863e..., aarch64-linux a1546d56...; source 1e89bf06..., the same source r-zig pins), fetched by .github/scripts/fetch-zig.sh into .zig-upstream/ (pixi task fetch-zig), ZIG_BIN in the upstream-zig env; b PyPI ziglang as before | a, user 2026-12-10; validation: an omega sample (zlib, libpng, openssl, glib, icu, protobuf, gdal, poppler x 6 subdirs) compared with the published builds, then one gated upstream-zig CI run (dispatch full + upstream_zig, no publish) | one source across r-zig (PyPI wheel, byte-identical to the archive per their 2026-10-04 check) and flang-pixi (the archive) | user |
| D243 | zig-libiconv extra encodings (r-zig, S8-F23) | a * update to 1.18 (conda-forge's) with --enable-extra-encodings, six subdirs, iconvlist count checked in the smoke; b 1.17 + extra encodings | a, user 2026-12-10 | parity with conda-forge's 672 in one step | user |
| D244 | Building with one zig and linking with the other fails on Windows where setjmp is used (S8-F21: conda-forge zig's mingw-setjmp-no-crtimp patch) | a * never mix (build and test with the same zig; publish stays conda-forge zig; pkgtest2 uses ZIG_BIN at the next full rebuild); b keep dev on conda-forge zig; c a narrow zig-toolchain workaround so upstream-compiled Windows objects link with conda-forge zig too | c, user 2026-12-10 | fits r-zig's rule (isolated, removable workaround for a conda-forge quirk) | user |
| D245 | r-zig-pixi's proposal (2026-12-11): standardise zig wrapper/toolchain behaviour across libs, r-zig, flang (1 inventory, 2 merge, 3 common decisions per divergence by the three users, 4 one canonical register) | a * yes, the register is .github/devdocs/ZIG-TOOLCHAIN.md in libs beside CONTRACT.md, changed by PR, pinned by commit and cited by row id in r-zig and flang; b each repo keeps a copy; c the register in r-zig; d inventory only for now | a, user 2026-12-11 | libs is the hub all three consume; zig-toolchain is ours | user |
| D246 | The shared zig register's 20 menus (r-zig-pixi's merged-register v3, b17/sync/merged-register.md), libs' answers | a * match r-zig's user's answers where given, the * recommendation elsewhere; b go through each; c only the libs-heavy ones | a, user 2026-12-11; r-zig's user then answered all 20, so libs' answers equal r-zig's: M-1 b (one shared Zig wrapper module NOW), M-2 a (one shared linker-arg table), M-3 a (a conda-forge-only setjmp link shim built in rzig and shared with libs, then libs publishes with upstream zig: supersedes D244 c), M-4 (verified, no workaround), M-5 a (wrapper maps -lsynchronization to the API-set import lib), M-6 a (wrapper -g0 + strip on links without -g: --strip-debug ELF/Mach-O, -s COFF, plus NOICF), M-7 a (COFF object name = the -o basename: replaces our fixed zig-libs.obj, m0 D22), M-8 a (wrapper prefix maps for env, build prefix, zig lib dir, zig cache, source dir), M-9 a (SOURCE_DATE_EPOCH fixed per release: replaces D232's constant), M-10 modified (canonicalized .conda, --exclude-newer at release time, scripted build-cache delete, as one shared Zig tool linking zig-zstd: supersedes D234 a), M-11 a (shared bindcheck after every macOS link), M-12 a (rzig's macho-exports as a shared tool), M-13 a (no rattler relink on macOS, relative rpaths, tripwire, shared ad-hoc signer later), M-14 a (one shared floor check: weak imports, minos, glibc ceiling), M-15 a (record the macOS SDK difference), M-16 c (unset ZIG_LIBCXX in every wrapper, no mirrors, allowlist tripwire), M-17 a (upstream zig for all three releases, sha256-pinned, provenance file per package, after the setjmp shim: supersedes D194 a's conda-forge publish leg), M-18 a (ignore_run_exports wherever conda-forge zig is a build dependency), M-19 a (drop every -mtune= and =native), M-20 a (private caches per recipe build, keyed shared cache for end users, pre-warm before CMake) | one shared toolchain behaviour across the three repos | user |
| D247 | The shared zig pieces (register M-1 b, M-2, M-3, M-10..M-14): home, how consumed, who writes, order (menu S-1..S-4, same text to r-zig-pixi and flang-pixi) | S-1 a * new small repo, created by a user, own tags; b directory in libs; c directory in r-zig-pixi. S-2 a * checked-in copy of a tagged release, CI checks it equals the tag's sha; b zig fetch + .zon hash; c git subtree. S-3 a * split by seed (libs: scaffold, shared test table, setjmp shim, Zig floor check, Zig port of the canonicalizer; r-zig: wrapper core + linker table from rzig, bindcheck, macho-exports; flang: canonicalizer spec + 15 test hashes, -j1 CRT prebuild, linker seds as rows); b libs writes all; c own seeds only. S-4 a * setjmp shim first, then core + table, then tools; b core first | a, a, a, a (user 2026-12-11); repo luciorq/zig-toolchain-core, MIT (user 2026-12-11). r-zig's user and flang's user answer the same menu; each repo adopts at its own next release (flang: the release after the current one) | r-zig leaned new repo + zig fetch; flang needs an offline, checked-in copy (rattler-build embeds recipe files); the shim unblocks libs' upstream-zig switch (M-3, M-17) | user |
| D248 | libs adopts zig-toolchain-core v0.1.0 (menus D248-a..c) | a: a * toolchain/vendor/zig-toolchain-core/; b repo-root vendor/; c third_party/. b: a * wrappers add the shim to every x86_64-windows-gnu executable and DLL link, either zig; b only under conda-forge zig; c not yet. c: a * batch into zig-toolchain 0.3.0 (shim, then M-19, M-7, M-6, M-16, M-17 on one branch, one full rebuild); b ship the shim alone now; c two PRs | a, a, a (user 2026-12-11) | the copy sits next to its only consumer; one build path; one full rebuild instead of three (variants.yaml: any wrapper-flag change bumps zig_toolchain and rebuilds all 488 rows) | user |
| D249 | How libs gets M-6 (wrapper -g0, strip on links with no -g and no debug input, /OPT:NOICF) | a * from zig-toolchain-core once r-zig's wrapper-core PR is tagged (vendor that release), M-16 meanwhile, M-17 last; b port rzig's strip.zig now, swap later; c only extend -s and add NOICF now, no input check | a (user 2026-12-12) | one implementation across the three repos; 0.3.0 waits on r-zig's core PR | user |
| D250 | M-17: upstream zig as libs' release zig (menus D250-a..d) | a: a * `default` env = ziglang.org archive zig (D242) and publishes, new gated `conda-forge-zig` env/leg; b keep names, publish from the upstream-zig leg. b: a * each leg's package test links with that leg's zig (upstream zig pinned per runner OS, ZIG_BIN into pkgtest2), the mixed consumer path stays in r-consumer; b conda-forge zig + shim in pkgtest2. c: a * payload file per package written by `zig-toolchain provenance` at the end of each build.sh; b recipe extra: -> about.json; c both. d: a * publish only after r-zig ships an rzig with the shim; b publish when ready, r-zig build-14 users on win-64 linking setjmp users (libpng, poppler) fail until r-zig's next release, r-consumer allowed to fail | a, a, a, b (user 2026-12-12) | register M-17 a; never mix zigs inside one leg | user |
| D251 | r-consumer's r-zig pin after r-zig build 17 (the setjmp shim, S8-F46) | a * exact `*_17`, as every earlier pin (D216), and drop the two win-64 continue-on-error lines (D250 d); b `>=` build 17, so later r-zig builds enter unpinned | a | the pin names the r-zig a run was tested with; later builds come in by an explicit bump | default (Claude, 2026-12-12) |
| D252 | The M-10 canonicalizer's Zig port (D247 S-3: libs writes it), on flang's spec, fixture and 15 vectors (zig-toolchain-core feat/canonicalizer-spec a96c2c2) | a: a * start now, on a zig-toolchain-core branch while PR #33's CI runs; b after PR #33's publish. b (libzstd): a link zig-zstd 1.5.7 (universe, static, ZSTD_MULTITHREAD_SUPPORT=ON) through the zig-libs sub-prefix; b vendor libzstd 1.5.7 source in core; c conda-forge zstd. c (zstd mode): a * multi-threaded, nb_workers 4, as the reference; b single-threaded, new vectors | a, a (the user, asking whether zig-zstd already serves; the menu's first offer was vendoring), a (user 2026-12-12) | zig-zstd is libs' own package of the reference's libzstd version, on all six subdirs; flang's vectors stay valid | user |
| D253 | zig-libxslt's build.sh guard fails on bin/xz, which zig-xz build 2 (D233) installs in the host env's sub-prefix (S8-F50) | a * drop bin/ from the build.sh guard (keep share/); the recipe test's not_exists `${{ sub }}/bin/**` already checks the package itself; no build-number change, the package content is the same | a | the guard looked at the host env's files too; the recipe test sees only the package's files | default (Claude, 2026-12-12) |
| D254 | 12 weak imports in zig-onetbb's x86_64-macos libtbb.a (itt_notify.cpp.o: dl* and pthread_mutex*/pthread_self, S8-F50) | a * macos-weak.py allows exactly these 12 (archive, member, symbol) entries and prints them as allowed; b patch zig-onetbb to build without ITT on x86 (no VTune hooks, package changes); c allow the 12 names in any archive | a, user 2026-12-12 | ittnotify declares them `#pragma weak` and checks them for NULL before use; all are in libSystem far below the 13.0 floor; any other weak import still fails | user |
| D255 | zig-libuv's Windows package test fails with upstream zig (D250's test zig): libuv.pc names -lsynchronization, whose .def only conda-forge's zig ships (S8-F51) | a * build.sh writes -lapi-ms-win-core-synch-l1-2-0 in libuv.pc (rzig's D6 rename; only zig-libuv changes); b register M-5 in libs: zig-toolchain's cc wrapper (flags.zig mingw_names: `-lsynchronization` and `-l synchronization` on Windows targets) and pkgtest2's smoke link (linkWord) rename it; pkgtest2's change reaches every package's test files; c keep it, test Windows with conda-forge zig | b, user 2026-12-13 | one rule for both zigs in every libs link, as rzig; the .pc keeps the name MinGW gcc and conda-forge zig use | user |
| D256 | zig-toolchain-core v0.3.0 is tagged (de1ab7b: the canonicalizer port, core PR 3; M-5's lib_words, core PR 7; the --exclude-libs drop). Where libs adopts it | a * in PR #33, before zig-toolchain 0.3.0 is published: vendor v0.3.0, drop flags.zig's mingw_names (core's lib_words renames -lsynchronization first), unignore core's canonicalizer fixture in.conda (.gitignore's *.conda hid it; without it the tree hash differs); b a separate PR after #33, as zig-toolchain 0.3.1; c wait until run 49103437114 is read | a, user 2026-12-13 | one release on the tagged core, no 0.3.1 right after; the libraries' links do not change (core's -l join and --exclude-libs drop give what the wrapper gave) | user |
| D257 | pkgtest2's smoke link calls zig directly, so core's M-5 rule does not reach it | a * keep linkWord as a copy of core v0.3.0's lib_words rule (pkgtest2.zig unchanged: every recipe ships it as a test file); b pkgtest2 imports core's lib_words (core's source in every recipe's test files, zig run module flags); c the smoke link goes through the zig-toolchain cc wrapper (its defaults and a test dependency; no longer a plain-zig consumer's link) | a, user 2026-12-13 | the test stays what a plain-zig consumer links; no package's test files change | user |
| D258 | The full rebuild on zig-toolchain 0.3.0 (S8-F53): 82 rebuilt packages reuse a published build number with another hash, so build-number alignment fails (zig-toolchain 0.3.0 is new; zig-font-ttf-liberation, noarch, is not rebuilt) | a * build.number + 1 in all 82 recipes; b publish zig-toolchain only, the libraries later with their own changes; c bump only the packages whose payload differs (a payload diff of all 82 first) | a, user 2026-12-13 | D250's full rebuild: every package republished on upstream zig with provenance; each new number is above every published build of its version (universe repodata, all six subdirs) | user |
| D259 | test win-arm64 (conda-forge-zig) 1/2 timed out (180 min step) after 25 of 41 packages: each package's test env downloads zig and llvm-tools again (S8-F53) | a * raise the test timeouts (step 300, job 320); b three parts per leg; c leave it. User: keep a cache instead, no repeated downloads. Done: before the loop, `pixi exec` puts zig (variants.yaml's version), pkgconf and llvm-tools into the global package cache, which rattler-build test reads as its fallback layer; a failure there is a warning | the user's answer (cache), 2026-12-13 | rattler-build 0.80.2's test writes to a new temp package cache per package and only reads the global cache (run_test.rs: PackageCache::new_layered([temp, global])); gamma, strace: without the pre-cache zig_impl is extracted under /tmp/.tmpXXXX each run, with it only the package under test | user |
| D260 | CONTRACT section 4/6 text after r-zig's env-var review (ENV-1): R_ZIG_SYSTEM_LIBS removed in r-zig build 18, R_ZIG_ENV_LIBS kept (linux libstdc++ opt-in for magick, V8, sf with conda-forge GDAL; macOS ordering only), rzig-linux-libcxx build option dropped | a * take r-zig's diff, with the switch bullet split per OS (its "no zig-libs" clause applies to linux only); b take it verbatim; c object | a, default 2026-12-14 | no libs recipe reads either variable; the verbatim bullet contradicted itself on macOS | Claude |
| D261 | zig-imagemagick (r-zig request: magick is the main linux package still on the libstdc++ opt-in) | a * queue for a later slice, after #33 is published and the zig-openblas CONTRACT entry; first version on the delegates libs has (jpeg, png, tiff, webp, lcms2, openjpeg, freetype, fontconfig, xml2, zlib, bzip2, xz, zstd, fftw), not heif/raw/rsvg/jxl/lqr; b start now; c out of scope | a, user 2026-12-14 | keeps #33 focused | user |
| D262 | CP65001 in zig-libiconv (Windows R's default UTF-8 locale asks iconv for it; libiconv 1.18 leaves CP65001, CP1200/1201, CP12000/12001 commented out in lib/encodings.def; r-zig WIN-1 maps "", CP65001 and utf8 to UTF-8 in an R patch) | a * keep r-zig's R patch, zig-libiconv stays upstream + UTF-8-MAC (672 names on every OS, conda-forge parity); b alias on Windows only; c alias on all six | a, user 2026-12-14 | upstream leaves the Windows names out on purpose; one count everywhere | user |
| D263 | PR #33 after run 49271664854 (all green, S8-F54) | a * release now: docs commit, CONDA_PUBLISH=true, merge, the main run publishes; the conda-forge-zig Windows test speed on its own branch afterwards; b fix the speed first (one more ~7 h run); c hold | a, user 2026-12-14 | the slow legs pass within the timeout; the speed is a CI cost, not a package defect | user |
| D264 | the main release run 49387827418 stuck pending with no jobs for 4 h, while a leftover PR run (docs commit 6b47f84; a PR's paths-ignore sees the whole PR diff) held runners and failed cross win-arm64 (conda-forge-zig) with a truncated log | a * cancel both, re-run main (attempt 2, the same push event and CONDA_PUBLISH gate); b cancel the PR run and wait; c user handles it | a, user 2026-12-15 | a run without jobs after 4 h does not start by itself | user |
| D265 | the release publish (run 49387827418 attempt 2) failed after 16 min of uploading 489 files with HTTP 401; 366 reached universe, 123 osx did not; storage ruled out (8.70 GB of the 100 GiB public quota, prefix.dev GraphQL billingAccount.usage) | a * re-run only the failed publish job (fresh token; the 366 count as published with the same recipe); b batch the upload first; c user | a, user 2026-12-15 | the largest earlier publish (259 files) uploaded in 11 min; a token lifetime near 15 min fits | user |
| D266 | after the release: what next | a * one branch (feat-core031-batch-upload): the publish upload in batches of 100 files, one rattler-build call and so one OIDC token each (the D265 401), and zig-toolchain on zig-toolchain-core v0.3.1 as 0.3.0 build 1 (a build number, not a version: zig_toolchain is in every package's hash, so no library rebuilds); b core v0.3.1 only; c the conda-forge-zig Windows test speed first; d the zig-openblas CONTRACT entry | a, user 2026-12-15 | the 401 recurs on any release over about 250 files; v0.3.1 is ready | user |
| D267 | flang-pixi and r-zig-pixi move CI to the newest GitHub runners and pixi 0.87.0 (already on every build host); libs' rule was pixi.lock only with pixi 0.84.2 | a * move on branch ci-runners-2026-12: ubuntu-latest and ubuntu-24.04-arm to ubuntu-26.04 and ubuntu-26.04-arm, macos-15-intel and macos-15 to macos-26-intel and macos-26, setup-pixi's pixi-version v0.84.2 to v0.87.0 (windows-latest and windows-11-arm are already the newest); `pixi lock --check` under 0.87.0 passes with pixi.lock unchanged; gate: a `full-ci` run on the new runners whose packages have payloads byte-identical to the published ones (paths.json sha256s, D234) before anything publishes; b wait for flang-pixi's byte check and merge; c stay on 0.84.2 | a, user 2026-12-15 | one runner and pixi set across the three repos; the gate shows the runner image does not reach the payload | user |
| D268 | zig-toolchain-core's CI (ci.yml on 5e37a94) still on ubuntu-latest, macos-latest, windows-latest and pixi 0.84.2 | a * a CI-only core PR (branch ci/runners-2026-12): ubuntu-26.04, macos-26 (arm64, as the aarch64-macos zig it fetches), windows-2025, pixi-version v0.87.0; no tag, so libs and r-zig keep v0.3.1 and their vendored trees (GitHub runs no workflow from vendor/); gate: core CI green, with its expected.sha256 byte check; r-zig-pixi told first, no clash; b leave it to r-zig-pixi; c tag v0.3.2 and revendor | a, user 2026-12-15 | the same runners and pixi in all repos without a toolchain rebuild | user |
| D269 | PR #36 (D267) merged by mistake as 97d4f29 at 16:35Z, before its byte gate (the full-ci run 49567417782 still running; CONDA_PUBLISH unset, so nothing published; main's run 49591259571 builds nothing new) | a * keep it; finish the gate on the running full-ci run's packages; on any payload difference revert #36 by PR; no CONDA_PUBLISH until the gate passes; b revert now and redo with the gate first | a, user 2026-12-15 | the gate needs only the PR run's artifacts, and nothing can publish meanwhile | user |
| D270 | S8-F59: zig 0.17.1's clang picks registers by memory address for some inputs (kex.c) | a * opt-in ASLR off: zig-toolchain-core's address_space.apply (personality ADDR_NO_RANDOMIZE, linux hosts, a refusal ignored) right before the wrapper execs zig, only when SOURCE_DATE_EPOCH is set and not empty (libs' activation sets it, D232; everyday r-zig use does not), plus a reduced reproducer for a zig/LLVM report; b record and report only; c ASLR off on every linux compile; d wait for r-zig's numbers | a, user 2026-12-16 | one host gives one result; never touches end users' everyday builds; limits: linux only, Docker's seccomp refuses it, another host's layout can still pick the other variant | user |
| D271 | zig-toolchain-core's v0.3.2 tag was pushed on be6d68c (the PR #10 merge), before PR #11 (address_space) merged; its tree has no address_space.zig although its message names it | a * keep v0.3.2 (CI-only over v0.3.1) and tag v0.3.3 on #11's merge; libs and r-zig vendor v0.3.3; b delete and re-tag v0.3.2 (clones that fetched it keep the old tag) | a, user 2026-12-16 | a published tag is never moved | user |
| D272 | Housekeeping after the v0.3.3 release: merged worktrees and branches, omega's and gamma's old trees | a * remove merged worktrees and branches (drafts saved to gamma's attic/ first), omega's old b8-/b7-/b- trees (keep b8-upzig, b8-cairogdi, the caches), gamma's old slice dirs after a check for unlanded work (none: every zig recipe there is on main); keep demand/ (the CRAN demand survey, S8-F62), s5/, s8/, attic/; record the demand gaps (S8-F62) | a, user 2026-12-16 | 560 GB free on omega afterwards; evidence paths in slice2's and slice4's PLAN and S8-F8's omega logs no longer resolve, their findings are written in the PLANs | user |
| D273 | The open items after the v0.3.3 release (user's answers to the list, 2026-12-16) | B3 a: zig-toolchain-core's canonicalize-conda in the build, proven on a pull request first (its own branch); B4 b: zig-libssh build 3 with the fixed address space (D270); B5 a: the next release of more than 100 files tests the batched upload; B6 a: zig-imagemagick is the next slice; B7 a: GDAL's optional format libraries first among S8-F62; B8: zig-cairo-gdi dropped (r-zig-pixi: no value, their W18-U1 a; the draft is in gamma's attic/); C9: no upstream report; C10 a: the conda-forge-zig test time (D274); C11: the zig-openblas CONTRACT entry is wanted (r-zig-pixi waits on it); C12 a: libs' copy of core's dropped-linker-option filter removed, and -Xarch_ pairs resolve before core's rules (a dropped -Wl word left its -Xarch_ to take the next word; a new test failed before the fix); C13 a: no zig-fontconfig package ships a fontconfig cache file (S8-F64); C14 a: zig fmt and zig ast-check clean on every libs Zig file; zig-toolchain 0.3.0 build 3 | as listed, user 2026-12-16 | | user |
| D274 | The conda-forge-zig leg's package tests take 69-154 min on Windows (S8-F63: zig's global cache misses for a zig at a new path; every rattler-build test env is new) | a * the smoke links use one conda-forge zig per job at a fixed path (pixi exec of variants.yaml's zig; ZIG_BIN, as the default leg's upstream zig), test-only; b a pre-warmed shared cache (still misses: the key holds the path); c accept the time | a, libs default after C10 a, 2026-12-16 | the same zig package, installed once; no package bytes change | user |
| D275 | zig-openblas's CONTRACT entry (D241; r-zig-pixi waits on it, 2026-12-16) | files: a * a uniquely named shared library libopenblas_zig.{so.0,0.dylib,dll} (OpenBLAS's LIBNAMESUFFIX) for R's dispatcher plus the static lib/libopenblas.a for link-time users, all in lib/ on every OS; b the unique shared library only; c plain names, shared only (the first draft). flang-rt: a * linked into the shared library statically, hidden, with a recipe test and an r-zig stress case for two flang-rt copies in one process; b depend on flang-rt-zig. Variants: a * one name, pthreads by default (track_features on openmp) | files a, flang-rt a, variants a; user 2026-12-16 | linux reuses a loaded library with the same soname and Windows resolves an import by module name, so plain names could mix conda-forge's OpenBLAS in (reticulate with conda-forge numpy); 10 CRAN Windows packages link -lopenblas statically through Rtools (demand/ win_link_rows.csv: bigPLSR, fastPLS, sf, terra, lwgeom, vapour, gdalcubes, gdalraster, rlas, ICESat2VegR) | user |
| D276 | B3 (D273): where canonicalize-conda runs (register M-10, superseding D234 a) | a * after every package build, in pixi.toml's build tasks (.github/scripts/canonicalize.sh): that recipe's new files, then the local channel re-indexed (rattler-index 0.34.12 --force), so a later package records final sha256s of its in-run zig-* dependencies; maps $LIBS_ZIG_OUT=/out and the checkout=/libs-zig-pixi; epoch 1700000000 (D232); the tool built once per checkout from the vendored core against zig-zstd 1.5.7; b only in the publish step (later packages would record pre-canonical dependency sha256s, which vary per run); c not at all (D234 a) | a, libs default after the user's B3 a, 2026-12-16 | proven on omega before a pull request (S8-F65) | user |

## Findings and notes

Work started 2026-12-08 while PR #24 (slice 7, second publish) is in CI.
Branches off feat-unix-r4 (04ab659): feat-rlibs (wt/rlibs), feat-toolchain-b4
(wt/tc4), and the ones below. This file is that record from the manifest PR on.

**S8-F1 V. Manifest from universe (2026-12-08, wt/manifest).** `pixi run
manifest` (.github/scripts/manifest.py) wrote 284 rows: 33 packages on
each unix subdir (exactly the 199 files of the first publish, less
zig-toolchain), 76 on each Windows subdir (the 33 plus the Windows-only
builds of the 43 recipes in #24). 2 min, 317 MB cache. While checking it:
universe has zig-toolchain 0.2.0 build 2 and zig-icu 78.3 build 0; build 3
(D209) and icu build 1 with libicudata-coll.a (D210/D213) are in #24. I
had told r-zig-pixi-ed build 3 and icu `_1` were published: corrected to
them the same day.

**S8-F2 V. zig-cairo-gdi 1.18.6 `_0` (D221; wt/cairogdi, omega
~/libs/b8-cairogdi/logs).** Both Windows subdirs build and pass pkgtest2
(cairo-gdi.pc: -lcairo-gdi, pixman-1, png16, z, -lc++, gdi32, msimg32,
dwrite, d2d1, windowscodecs, ole32, user32; no fontconfig, freetype or
-lcairo; Cflags -DCAIRO_WIN32_STATIC_BUILD). The first build failed on my
own not_exists glob cairo-*.pc (it matches cairo-gdi.pc): now explicit
names. The smoke tests/smoke/cairo-gdi.c (cairo.c without cairo-ft) ran on
delta's win2025 VM (win-64): toy Arial DWRITE 609 inked px, Win32 GDI
Arial WIN32 623 px, PNG round trip 0 px differ, PDF/SVG/PS/script
streams, OK. The planner learned Windows-only pkgtest2 recipes
(`skip: - not win`). ON HOLD (r-zig-pixi, 2026-12-08): r-zig's user is
weighing R's Windows cairo device on pango + fontconfig like linux/macOS
(then no GDI-only package) or general zig-cairo with GDI text; not
published, no further work until r-zig reports.

### The R-library recipes (rlibs porter, 2026-12-08; notes s8/rlibs-NOTES.md, omega ~/libs/b8-rlibs/logs)

**S8-F3 V. Five new recipes on six subdirs.** zig-libltdl (libtool 2.6.2),
zig-libgpg-error 1.62, zig-libassuan 3.0.2, zig-libgcrypt 1.12.5,
zig-gpgme 2.3.1: 30/30 builds pass pkgtest2; linux-64 smokes ran OK
(libgcrypt SHA-256/HMAC/AES known answers; gpgme_new without gpg; a
preloaded ltdl module by name). Patches: libassuan and gpgme's
src/stpcpy.c `#undef stpcpy` cancelled the -Dstpcpy rename (the
duplicate-symbol check caught stpcpy in both archives on Windows):
0001-stpcpy-keep-command-line-rename.patch. Windows versioninfo.rc
dropped from the static archives (zig's rc rejects `#line __LINE__`).
Windows .pc files gained the system libraries the objects import
(llvm-nm -u). Upstream bug noted, not reported (user: no upstream
reports): libassuan 3.0.2 assuan_get_flag() always returns 0
(src/debug.h:199-203 TRACE_SUC1 ends in `, 0`).

**S8-F4 V. prefix.dev rate-limits the split test jobs (PR #24 run
48046446718 attempt 2, 2026-12-08).** With D217's two test jobs per leg,
a rerun started all 12 test jobs at once; 5 package tests on the 4
Windows jobs failed in "failed to setup test environment: HTTP status
client error (429 Too Many Requests) for url
(`https://prefix.dev/universe/<subdir|noarch>/repodata_shards.msgpack.zst`)"
(win-64 udunits2, thrift; win-arm64 snappy, openjpeg, protobuf). All
passed in attempt 1. Not a package defect. Now: rerun the failed jobs
(4 jobs, lower request rate). Follow-up (slice 8, not #24): the test
loop retries a package once after a wait when rattler-build failed to
set up its test environment (and the attempt is logged), and/or a
max-parallel on the test matrix.

**S8-F5 V (r-zig-pixi, 2026-12-08, delta win2025, win-64, local-channel
builds; evidence /data/gamma/luciorq/workspaces/temp/r-zig-pixi/b17/s8/).**
rhdf5 2.56.1 installs, loads and passes an h5 write/read round trip with
zig-gpgme/libgcrypt/libgpg-error (its list has no -lassuan; the static
gpgme links without it); rhdf5.dll imports only system DLLs and R.dll.
Rgraphviz: zig-libltdl's headers fix the lt_system.h error (its bundled
graphviz uses --disable-ltdl, so only headers); installs, loads, lays out
a graph with r-zig's autoconf site file (r-zig's gap otherwise).

**S8-F6 V. Reproducibility audit (repro porter; omega ~/libs/b8-repro,
notes s8/repro-NOTES.md).** 12 recipes x 6 subdirs x 3 runs (two at one
path, one at another): every payload identical except (1) openssl's
"built on" (util/mkbuildinf.pl:19: SOURCE_DATE_EPOCH or time()), (2)
netcdf's `__DATE__`/`__TIME__` in derror.c.o (the toolchain's -Wno-date-time
only hides the warning), (3) Windows .exe: 20 bytes (COFF time,
CodeView GUID, REPRO entry): zig writes a .pdb next to every Windows
executable even with -g0 and hashes it in; -s removes it (0 bytes
differ). Archive members: uid/gid/mtime 0, stable order. Mach-O/ELF
executables (protoc) identical across paths incl. LC_UUID. No compiled-in
build or env prefix in any sample payload; only neutral /zig-libs/&lt;dir&gt;
and system paths (table in the notes). Against 54 universe packages of
the same build: payloads identical except openssl's date. rattler-build
0.80.2 metadata differs: build times (index.json, tar mtimes, zip dates,
rendered_recipe.yaml), paths (about.json channels, rendered recipe
dirs), and `depends` order random per build (27 of 72; every recipe with
two or more run_exports); it ignores SOURCE_DATE_EPOCH and does not pass
it to the build script. Tested: SOURCE_DATE_EPOCH in build.script.env
makes openssl and netcdf payloads identical across two paths (linux-64,
osx-arm64, win-64).

**S8-F7 I (r-zig-pixi, 2026-12-08), consumer-side facts for CONTRACT section 6.**
r-zig's user decided: libR hides all zig-* libraries' symbols (as CRAN's
Windows R.dll); rzig adds an archive's .pc closure when a package links a
library by bare name (e.g. libz.a for packages that use zlib without
linking it, httpuv). r-zig ships generic *-config shims over our .pc
files (their B16-D69), so libs ships no libpng-config etc. Our audit
(S8-F6) means R's tree on zig-* should be path-independent; r-zig's
prototype shows no binary differing at one path. Our PDB finding likely
explains their N15-4 Windows DLL timestamp gap.

**S8-F8 V. Shared zig-jags prototype, linux-64 (jags porter; notes
s8/jags-NOTES.md, omega ~/libs/b8-jags/logs).** JAGS 5.0.2 built shared
with zig against r-zig-slim `_15`'s libRblas.so/libRlapack.so (Fortran
blas/lapack wrappers replaced by C; libtool and probe fixes). With zig's
default static libc++ in every DSO, the first jags.model() segfaults:
rjags creates the output streams libjags writes to, and two libc++
copies cannot share a stream (gdb: Console::compile into rjags.so's
libc++ data); a std exception thrown in another DSO also lands in
catch(...) with its message lost. With one shared libc++ (conda-forge
libcxx 23.1.7) for libjags, modules, rjags and runjags: unpatched rjags
5-6 and runjags 2.3.1-1 run (normal model mu 5.2221, glm and dic
modules, runjags with its own module, psrf 1.00005), and every typed
exception keeps its message. That needs ~10 rule exceptions (shared
objects, executables, non-zig run deps, glibc 2.28 floor, shared libc++,
pkgtest2 shared mode, a dso_fini in shared links, patches) and an rzig
shared-libc++ link mode. conda-forge's jags (gcc, libstdc++) works with
r-zig build 15 unpatched. Upstream bugs noted (not reported, D218):
JAGS lapack.h declares jags_dsymv by value while lapack.f90 takes
references; rjags' flags.c macro breaks --enable-rpath and turns `linux`
in x86_64-linux-gnu into 1. Also: R's libRblas/libRlapack leave xerbla_
undefined (it lives in libR).

**S8-F9 I (r-zig-pixi, 2026-12-08: their user's answer to D231's
question).** r-zig plans a shared-libc++ mode as a design to prototype in
wave 17 or 18, not now: one small zig-built package (name open, e.g.
zig-libcxx) with libc++, libc++abi and libunwind as one shared library
per OS, pinned to the zig version; libs would own it (a library, under
B16-D77) with a "shared by design" exception to CONTRACT section 2. Opt-in:
static libc++ stays the default; rzig links the shared runtime only when
a package links a library built against it (e.g. a shared zig-jags).
r-zig's compilers group would depend on it (~1 MB). A shared zig-jags
would then use it and R's Rblas/Rlapack (S8-F8 minus most exceptions).
First measurement: an R session that also loads libstdc++ next to it
(r-zig's wave-17 decision C: libR links zig's libc++ only). Nothing to
do now; package name and layout get agreed in CONTRACT.md first.

**S8-F10 V. The second publish run failed on a download (main run
48183737402, #24's merge, 2026-12-08 23:3xZ).** cross-a win-64 and
osx-64 stopped at zig-proj: "HTTP status server error (502 Bad Gateway)
for url (`https://download.osgeo.org/proj/proj-9.7.1.tar.gz`)"; their
cross, test, r-consumer win-64 and alignment jobs failed for lack of the
artifact; publish skipped. Every other leg passed. The server answered
200 again shortly after. Rerun of the failed jobs (CONDA_PUBLISH still
set). Follow-up (slice 8): second source URLs for the osgeo-hosted
tarballs (proj: `https://github.com/OSGeo/PROJ/releases/download/<v>/proj-<v>.tar.gz`
answers 200; check the sha256 is the same; likewise geos and gdal), as
S7-F35 did for the GNU ones; and the S8-F4 retry for test-env setup.

zig-xz build 2 (wt/xz, branch feat-xz-tool off main 20d9f7f): -DXZ_TOOL_XZ=ON
only (no xzdec/lzmadec/lzmainfo, symlinks, scripts, man pages), -s, no
run path; build.sh fails if getopt_long is missing (the tool would then
carry GNU's LGPL getopt; COPYING), if bin/ holds anything but xz, or if
xz carries a build path. New smoke tests/smoke/xz-v2.c (xz.c unchanged):
plus the package's xz --version, -dc and -c both ways where PREFIX is set.

**S8-F11 V. zig-protobuf build 2 (wt/xz, feat-xz-tool): -s on Windows
too.** The published protoc.exe and plugins (build 0, and build 1 from
PR #24) were linked without -s on Windows (D214 added it for linux/macOS
only, for build paths), so they carry zig's PDB record (S8-F6). Build 2
links all executables with -s on every OS. Six subdirs pass pkgtest2 on
omega (~/libs/b8-xz/logs); two independent win-64 builds (separate
outputs and zig caches, same path) give 410 of 410 payload files
identical (the audit had 4 differing .exe). zig-xz build 2 (S8-F10's
branch) on six subdirs pass too; xz ran on linux-64 (5.8.2, -dc/-c round
trips). Both on the local channel (user: "Rebuild the ones that need
it", 2026-12-08). No other recipe ships an executable.

**S8-F12 V. Second D215 publish done (main run 48183737402 attempt 2,
the merge of #24 at 20d9f7f, 2026-12-09).** After the rerun of the failed jobs
(S8-F10), every job passed; the publish job uploaded and verified 259 of
259 files: 43 packages on each subdir plus zig-toolchain 0.2.0 build 3
(linux-64), incl. zig-icu 78.3 build 1 (icu-coll) on all six. pixi search
on universe resolves zig-icu `_1` (linux-64, osx-arm64, win-arm64),
zig-gdal `_2` (osx-64), zig-protobuf `_1` (win-64), zig-toolchain `_3`.
CONDA_PUBLISH was set before the merge, so the push run published (no
dispatch: the S7-F49 lesson applied). r-zig-pixi told; build 14 of r-zig
deletable since the merge (main pins *`_15`).

**S8-F13 V. zig-libuv 1.53.0 `_0` (wt/s8libs; omega ~/libs/b8-uv/logs).**
Source: dist.libuv.org tarball, sha256 cb0d6dd2...; GitHub's tag archive
is another file (279f3f67...), so no second URL; the .sign key is not on
keys.openpgp.org (not verified). CMake LIBUV_BUILD_SHARED=OFF installs
only libuv-static.pc, which names `-l:libuv.a` (GNU ld only): build.sh
rewrites it to -luv and writes libuv.pc (fs's module) from it. Libs:
linux -luv -lpthread -ldl -lrt -lm; macOS -luv -lpthread -lm; Windows
-luv psapi user32 advapi32 iphlpapi userenv ws2_32 dbghelp ole32 shell32
synchronization. Six subdirs pass pkgtest2; linux-64 smoke ran (timer,
idle, async from a thread, thread-pool work, uv_fs round trip, 9.8 ms).
Licence MIT AND BSD-2-Clause AND ISC (LICENSE-extra: tree.h, ISC
inet code). On the local channel.

**S8-F14 V (just-works lane, 2026-12-09).** The local channel served
universe's bytes under stale sha256 entries for 456 same-name files
(rattler-index keeps an indexed name's entry without rereading); r-zig
hit "hash mismatch". Fixed in rz-chan.py (stale entries dropped before
reindexing, error if any still differs); after a sync, 820 of 820 files
match their entries (verify-chan.py on delta).

**S8-F15 V. zig-toolchain build 4 (tc4 porter; notes s8/tc4-NOTES.md,
omega ~/libs/b8-tc4/logs).** flags.zig: --exclude-libs dropped in every
spelling (both zigs reject it, conda-forge's too: S7-F28's "drops it" was
wrong); macOS C++ gets -D__need_float_float= (libc++ 22.1.8's float.h
guard with C++20 modules on; llvm-project 501645cbebf7 removes it later);
-Xarch_&lt;arch&gt; resolved per clang's semantics (kept bare when &lt;arch&gt;
matches, dropped otherwise); executable links (and Windows DLL links) get
-s unless the caller asks for -g after the last -g0. activate.sh: a fixed
SOURCE_DATE_EPOCH. 40/40 unit tests with both zigs. Rebuilt zlib, libpng,
poppler (osx without its workaround), abseil (upstream -Xarch path),
protobuf (without the recipe's -s) on six subdirs: pkgtest2 passes,
payloads identical to build 3 except protobuf win .exe (stripped; two
win-64 builds identical, 410 files) and abseil osx's two randen .pc files
on the -Xarch path. rattler-build 0.80.2 sets SOURCE_DATE_EPOCH itself
(the build time): the `${SOURCE_DATE_EPOCH:-C}` form kept it; always
overriding makes two openssl builds identical (linux-64, win-64, 150
files). Found: published zig-glib 2.88.4 `_0` (osx) weak-imports pipe2
(macOS 27) and zig-libidn2 2.3.8 `_1` (osx) strchrnul (macOS 15.4): link
probes pass against zig's libSystem.tbd stubs; -Werror=unguarded-
availability-new changes no probe (they are link-only). Process lesson:
a package rebuilt under the same name needs its rattler-cache entry
removed (the final run used the first build 4).

**S8-F16 V. D240 fixes verified on omega (~/libs/b8-s8/logs).** zig-glib
`_1` (patch 0002: no pipe2 test on darwin) and zig-libidn2 `_2` for osx-64
and osx-arm64 pass pkgtest2; .github/scripts/macos-weak.py: 4 packages,
0 weak imports (the published glib `_0` and libidn2 `_1`: `_pipe2` in
libgio-2.0.a and libglib-2.0.a, `_strchrnul` in libidn2.a). libidn2's first
fix, configure's ac_cv_func_strchrnul=no, did not work: gnulib compiled
its own (private external) strchrnul, but lookup.o kept the header's weak
reference and a linked aarch64-macos program still imported `_strchrnul`
weakly from libSystem (llvm-nm -m). Patch 0001 (lookup.c: strchr +
strlen, the only call) leaves no reference; a linked program has no
`_strchrnul` at all. CI runs macos-weak.py after both build stages of the
osx legs (llvm-nm via pixi exec llvm-tools>=20).

**S8-F17 I (r-zig-pixi, their user's answer, 2026-12-09).** R's libRblas
is a run-time dispatcher (R_ZIG_BLAS): default R's reference BLAS;
`openblas` opt-in from conda-forge's libopenblas or the system's;
`accelerate` from macOS; LAPACK always R's Rlapack. conda-forge's
OpenBLAS: win-64 pinned to 0.3.33 (0.3.34's Zen 4/5 crash), none for
win-arm64. r-zig wants a zig-openblas after one R ships (wave 18): six
subdirs, shared (loaded by the dispatcher), BLAS names only (R's
Rblas.def, 76), threading to be measured: pthreads and OpenMP (flang-
pixi's libomp, llvm-openmp zig_*) variants.

**S8-F18 V. PR #26's merge run did not publish (main run 48384614606,
2026-12-09).** Every job passed except test linux-64 2/2: the zig-libuv
smoke printed "FAIL: uv_hrtime advanced 8971057 ns" (its check wanted
at least 9 ms around a 10 ms timer). libuv runs timers from its cached
loop time (uv_now), updated before the smoke's own t0, so the timer can
fire a little under 10 ms after t0: a flaw in the smoke, not in libuv.
Publish skipped; nothing uploaded. Fix (branch fix-libuv-smoke): the
smoke checks only that uv_hrtime advanced (`timer_fired == 1` is the timer
check). zig-libuv stays build 0 (never published). CONDA_PUBLISH still
set, so the fix PR's merge run publishes the whole slice-8 set.

**S8-F19 V. Slice-8 publish done (main run 48411907635, the merge of
PR #27 fix-libuv-smoke, 2026-12-09).** Every job passed; the publish job
uploaded and verified 91 of 91 files: 15 recipes on each subdir
(zig-libltdl, zig-libgpg-error, zig-libassuan, zig-libgcrypt, zig-gpgme,
zig-libuv build 0; zig-xz 2, zig-protobuf 2, zig-glib 1, zig-libidn2 2,
zig-openssl 3, zig-netcdf 2, zig-proj 3, zig-geos 3, zig-gdal 3) plus
zig-toolchain 0.2.0 build 4 (linux-64). pixi search on universe resolves
the new builds (sample: libuv osx-arm64, gpgme win-arm64, xz osx-64, glib
osx-arm64, libidn2 osx-64, openssl linux-aarch64, toolchain 4).

D242 notes (branch feat-upstream-zig, wt/upzig): pixi.toml upstream-zig
feature drops python + pypi ziglang (lock regenerated with pixi 0.84.2,
CI's: -155 lines; gamma's pixi 0.86.0 left python in the env and the
0.84.2 check then failed); CI runs `pixi run -e upstream-zig fetch-zig`
in the toolchain, cross-a and cross jobs of that leg; which-zig expects
ZIG_BIN='.../.zig-upstream/zig-&lt;arch&gt;-linux-&lt;v&gt;/zig'. omega: fetch and
zig-toolchain build OK with the archive's zig.

**S8-F21 V. Upstream zig vs conda-forge zig, both 0.17.1 (D242 validation,
omega ~/libs/b8-upzig/logs, 2026-12-10).** 48 builds (zlib, libpng,
openssl, glib, icu, protobuf, gdal, poppler x 6 subdirs) with the
ziglang.org archive's zig; 46 build and pass pkgtest2. Payloads vs the
published conda-forge-zig builds of the same names: macOS 7 of 8
identical per subdir (gdal: its own COMPILER= string in gdal_misc.cpp,
plus 4 bytes in libtiff's tif_pixarlog.c.o, unexplained); linux and
Windows: every differing archive member differs only in the clang ident
("clang version 22.1.8" vs "... (conda-forge's
clangdev-feedstock URL and commit 66fb15be...)", ELF .comment / COFF .debug$S; repro
audit's cmp.py). The two failures (libpng and poppler, win-64): the
MinGW-w64 content of the two zigs differs; conda-forge's setjmp.h has no
`_CRTIMP` on `_setjmp`/`_setjmp3` (7883 bytes, Nov 12; upstream 7907, Nov 2)
and it ships extra mingw files (crt/fpreset_arm64.c, lib32 defs, crt2.o).
Upstream-compiled objects reference `__imp__`setjmp; linked by conda-forge
zig (the rattler test env's zig) they fail: "duplicate symbol:
__intrinsic_setjmp" (libmingw32.lib(setjmp.obj) vs
api-ms-win-crt-private-l1-1-0.lib) or "__intrinsic_setjmp was replaced".
The other three combinations link (conda-forge-built archives with
upstream zig: what r-zig's wave 17 does with our published packages).
A plain setjmp test links in all four. Shared with r-zig-pixi and
flang-pixi (2026-12-10) with questions on their handling; D194's
default switch waits for their answers.

**S8-F22 I (flang-pixi, 2026-12-10; their docs/16, 17, 19 section 6a.5, docs/10
on feat/flang-repro-path).** Rule: never mix zigs; the whole flang chain
builds with one sha256-pinned upstream 0.17.1 binary (a recipe source,
unpacked to work/zig-upstream); the once-per-wave conda-forge check builds
with conda-forge zig end to end. conda-forge's zig 0.17 carries patches:
`mingw-setjmp-no-crtimp` (our S8-F21) and `mingw-include-setjmp-s` (x86);
`Lld.zig-prefer-shared-libcxx` (shared libc++ whenever
&lt;zig-lib-dir&gt;/../../lib/libc++ exists: always on macOS; our S7-F45
ZIG_LIBCXX); linux linker patches (sysroot ld scripts, --no-as-needed,
libunwind, glibc version stripped); glibc stub baseline flipped across
feedstock rebuilds; not relocatable. The ident is not normalised (one
pinned binary everywhere: identical across hosts). Their determinism
items beyond ours: -ffile-prefix-map for SRC_DIR/PREFIX/BUILD_PREFIX;
linux -Wl,--strip-debug (zig's glibc start files' DWARF comp_dir);
macOS -Wl,-S (UUID hashes the N_OSO map), -Xclang
-target-sdk-version=$MACOSX_DEPLOYMENT_TARGET, a deterministic libtool,
ar D/ranlib -D on Darwin; Windows -s and -object-file-name (we have
zig-libs.obj, m0 D22); libSystem.tbd from zig, not the host SDK;
--exclude-newer = release epoch on every solve; SOURCE_DATE_EPOCH fixed;
.gitattributes eol (Windows autocrlf; info/recipe embeds recipe files);
delete &lt;out&gt;/build_cache after editing a build script (rattler-build's
staging cache key ignores scripts). -j1 matters only when shipping zig's
CRT archives (compiler_rt.lib, zigc.lib), which we do not.

**S8-F23 I (r-zig-pixi, 2026-12-10).** Request (their D11, critical path
for one R): zig-libiconv with the extra encodings: R's iconvlist() is 347
with zig-libiconv 1.17, 672 with conda-forge's libiconv 1.18 (CP437,
CP852, ATARI, BIG5-2003, EBCDIC ...). Their upstream-zig learnings: rule
"upstream zig is the reference; a conda-forge quirk gets a small isolated
removable workaround, never a design change"; they had not hit the
setjmp duplicate; conda-forge's win-64 zig also modifies crt/gccmain.c (a
"[W7R] gccmain refuse" guard in every exe it links), crt/crtexe.c, two
.def.in, std files; ident accepted; libc++ kept static with conda-forge
zig via a mirrored ZIG_LIB_DIR; never share a zig cache between zigs;
upstream-built DLLs auto-exported atexit (watch auto-exported CRT names);
record each build's own sha256; locks only with pixi 0.84.2. Their CI
since build 16: push tier on upstream zig only, conda-forge zig a gate in
the full tier (full-ci label). Warning: if our published packages ever
come from upstream-zig builds, conda users' rzig (conda-forge zig) hits
the setjmp failure on Windows.

**S8-F24 V. zig-libiconv 1.18 build 0 with the extra encodings and
UTF-8-MAC (D243; wt/iconv, branch feat-libiconv-118; omega
~/libs/b8-iconv/logs).** Six subdirs pass pkgtest2; the linux-64 smoke
(tests/smoke/libiconv-v2.c) reports iconvlist 672 names, converts CP437,
IBM037, CP852, and UTF-8-MAC recomposes. 670 is --enable-extra-encodings
alone (conda-forge's linux/Windows count); conda-forge's macOS build adds
utf_8_mac.patch (+UTF-8-MAC, UTF8-MAC) = 672. User 2026-12-11: the patch
on all six. Making it build off macOS took patch 0002: utf8mac.h's
&lt;libkern/OSByteOrder.h&gt; (Apple SDK only) replaced by a portable
OSSwapInt16, MinGW typedefs for u_int8/16/32_t and bzero, and
ei_utf8mac_oflags in the tarball's pre-generated lib/flags.h; build.sh
regenerates lib/aliases.h and canonical*.h (genaliases built for the
build machine, gperf -m 10), which conda-forge's macOS build gets by
regenerating its build files. Dependents need no rebuild (they require
zig-libiconv >=1.17,<2). On the local channel 2026-12-11.

**S8-F25 V (r-zig-pixi, 2026-12-11; b17/sync/contradictions-settled.md,
checks/ on omega with upstream archive 3581863e and conda-forge zig
0.17.1 ee705bc_1, spot-checked 89c0722_0 and 0.17.0 `_6`).** C-1 both zigs
reject --exclude-libs; C-2 the shared-libc++ patch exists only in
conda-forge's macOS-host zig, for macOS targets, with ZIG_LIBCXX exactly
"shared" (our LZ-25 right); C-3 dylibs export ___dso_handle and
__mh_dylib_header with both zigs; C-4 zig adds -Werror=date-time at -O1+;
C-5 UBSan only in Debug, a .pdb is written at -g0 and only -s stops it;
C-6 the PyPI wheel equals the archive (all binaries; 19,518 files; the
wheel lacks langref.html and one FreeBSD header); C-7 PIC by default for
glibc targets, not for musl/none. Also: zig cc emits debug info at -O2
unless -g0 (our activation passes -g0); conda-forge's $ZIG_CXX without
-target links GNU libstdc++ (our wrappers always pass -target). C-8
(libtiff tif_pixarlog.c.o, 4 bytes) not yet run.

**S8-F26 V. zig-libiconv 1.18's UTF-8-MAC encoder was broken by my patch
(r-zig-pixi from R and a plain C program, 2026-12-11, b17/oner/logs11):**
UTF-8 -> UTF-8-MAC gave 00 for U+00E9 and c2 b0 per character; decoding
worked. Cause: patch 0002's OSSwapInt16 was a macro naming its argument
twice, and utf8mac.h's encoder calls OSSwapInt16(*ucsp++), so the pointer
advanced twice (not the `__LITTLE_ENDIAN__` test: zig defines it on all
six targets). Fix: a static inline function, as Apple's is; the smoke
(libiconv-v2.c) now checks the encoding direction too ("caf" + U+00E9 ->
"cafe" + U+0301). Rebuilt six subdirs (same file names), all pass; on the
local channel again with RZ_CHAN_REPLACE=1. r-zig's user (their D12):
fixed before publishing; they repeat the check on a dev lock.

**S8-F27 V. A one-recipe slice fails every `cross` leg (merge run
48797329710 of PR #29, 2026-12-11):** the planner's split put
zig-libiconv, the only recipe, in cross-a, so each `cross` leg got an
empty RECIPES, wrote an empty build.log, and the which-zig step failed
("no ZIG_BIN line in build.log"). The legs then uploaded no
`channel-<subdir>` artifact, so all 12 test legs and both r-consumer legs
failed on the download, and publish was skipped: nothing reached
universe. Also, PR #29 was merged while its own CI was still running.
Fix: which-zig runs only when RECIPES is not empty (cross-a and cross);
the test legs already pass an empty half. Publish of zig-libiconv 1.18
again: merge of the fix with CONDA_PUBLISH still true; the planner
selects zig-libiconv again because it is not on universe.

**S8-F28 V. No zig compiler_rt in our Windows static archives (register
M-20, flang-pixi's question, 2026-12-11):** flang-pixi found that zig
builds the MinGW compiler_rt on several threads, so its `__anon_N` names
follow the host CPU count, and zig's cache key ignores -j. llvm-nm over 24
win-64 .a files from the local channel (glib, icu, libcurl, libiconv 1.18,
openssl, protobuf, xz, zlib): none defines a compiler_rt symbol
(`__udivti3`, `__divti3`, `___chkstk_ms`) or any `__anon_N` symbol; they
hold only undefined references (up to 16, libcrypto.a). compiler_rt enters
only at final links: the shipped .exe (protobuf 4, xz 1) and DLLs, which
are stripped (-s). Not measured: Windows executables across hosts (repro
F12 skipped protobuf and icu on Windows), so a code or layout difference
from the multi-threaded build is still possible there; the fix, if needed,
is M-20 a (a -j1 CRT in a private cache). Our answers to M-3, M-6, M-7,
M-17 and M-20 stay as D246 (* a), with this evidence sent to flang-pixi.

**S8-F29 I. r-zig-pixi's anon-drift probe (2026-12-11; r-zig
b17/sync/checks/anon-drift.md):** the `__anon_N` names in zig's cached
libcompiler_rt.a follow the CPU count on linux-64 and osx-arm64 too.
-j1 into an empty cache gives stable names, and a cache filled by a
multi-threaded build passes its names on to a later -j1 build. Their table
also shows the linked library does not depend on the names: on omega, with
a fixed path, the bl-j1 and bl-none libraries are byte-identical
(1a54f110...) although their compiler_rt archives differ. The library pulls
in no `__anon_` symbol, so this is shown only for images whose compiler_rt
functions reference no anon constant (r-zig's caveat; register ZT-173 and
ZT-174). Together with repro F12 (linux and macOS
executables identical between GitHub runners and omega), libs' shipped
files show no effect. Windows executables across hosts are still not
measured (S8-F28).

**S8-F30 V. Windows executables: no thread drift; our COFF timestamp is a
content hash (flang-pixi's probe and ours, 2026-12-11):** flang-pixi
linked a test exe (__int128 division, pow) with upstream zig 0.17.1 on
1, 4 and 12 CPUs, for x86_64 and aarch64 windows-gnu, each with an empty
cache. compiler_rt.lib differs per CPU count, but every PE section of the
stripped exe is byte-identical; only the COFF TimeDateStamp differs. In
their probe that stamp was wall-clock time. Ours is not: the shipped
win-64 exes (protobuf's 4, xz) carry hash-like stamps (e.g. protoc.exe
0xbc1b063c), and a hello world linked by conda-forge zig 0.17.1 on gamma
(SOURCE_DATE_EPOCH unset) gives 0x37741b9d in two directories, byte-identical
with `zig cc -s` and with `zig build-exe -fstrip`; without -s the stamp is
another hash (0xf22e4f9f). The wrapper sets no timestamp option. Resolved
by flang-pixi the same day (upstream zig 0.17.1, omega): optimized links
(-O2 -s, build-exe -OReleaseFast -fstrip) get a content-hash stamp and
ignore SOURCE_DATE_EPOCH. Debug links (-O0 or no -O) get SOURCE_DATE_EPOCH
when it is set, otherwise the wall clock; flang's probe linked without -O.
Upstream and conda-forge zig behave alike. libs needs no change: its
recipes link optimized, and the toolchain's activate.sh sets
SOURCE_DATE_EPOCH (D232), which also fixes the stamp of any -O0 link. With
S8-F28/F29: thread drift does not reach libs' shipped files on any OS.

**S8-F31 V. zig-libiconv 1.18 published (PR #30's merge run
48811887094, 2026-12-11):** all 30 jobs green, including the six `cross` legs with
no recipes (S8-F27's fix works). Publish uploaded 6 files, build 0 on six
subdirs: linux-64 zig_7c52de3_0, linux-aarch64 zig_42ce823_0, osx-64
zig_e22eb5e_0, osx-arm64 zig_d694dd6_0, win-64 zig_b126f09_0, win-arm64
zig_86c4919_0. The six files downloaded from prefix.dev/universe have
payloads byte-identical to the omega builds r-zig-pixi tested from the
local channel (9 of 9 files per subdir; only the .conda archive metadata
differs, D234). manifest/universe.tsv regenerated: 488 rows, the six
zig-libiconv rows 1.17 -> 1.18. r-zig-pixi told; their round 12 relocked
one R against universe (only zig-libiconv 1.18 `_0` moved in the lock):
iconvlist() gives 672 and UTF-8-MAC works on linux-64 and osx-arm64.

**S8-F32 V. The M-3 setjmp shim (omega ~/libs/b8-sjprobe, delta win2025
VM, 2026-12-11).** Reproduced S8-F21 with two small C files (setjmp and
longjmp across them): only x86_64-windows-gnu, only when conda-forge zig
links a mix of upstream- and conda-forge-compiled objects ("__intrinsic_setjmp
was replaced"). Upstream objects call `__imp__setjmp` (the CRT import:
api-ms-win-crt-private `__intrinsic_setjmp`); conda-forge objects call
`_setjmp` (its patched setjmp.h), which conda-forge's libmingw32
setjmp.obj provides with `__intrinsic_setjmp`. aarch64: both zigs' objects
use `__imp__setjmpex`, no conflict. Shim: a Zig object
`export const __imp__setjmp = &__intrinsic_setjmp` (extern fn). Built by
either zig it is byte-identical. With it all 8 combinations (objects from
U or C, linker U or C) link, and each resolves setjmp as that zig's own
programs do (U linker: imports `__intrinsic_setjmp` + `longjmp`; C linker:
libmingw32's, imports only `longjmp`). All 8, and the 6 earlier links
without the shim, run correctly on Windows Server 2025 (output and rc 0).
Pointing it at `_setjmp` instead links with C but loops with U: there
`_setjmp` is the import thunk that jumps through `__imp__setjmp`. No
detection of the linking zig is needed. As an archive (-l) it is pulled
only when `__imp__setjmp` is undefined. First piece of
luciorq/zig-toolchain-core (D247).


**S8-F33 F. v0.1.0's release notes give only the tree hash of src/
(2728ab72...), while its README says to hash the whole vendored tree.**
The whole release tree (12 files, from the release's source archive)
hashes to 2624258ce0aa1514f640b6a82a00566cf79b100b6894aae93c62cd493a701d9b;
libs records that one in toolchain/vendor/zig-toolchain-core.txt. Fix: add
the whole-tree hash to the release notes (user, gh release edit) and have
core's CI print it. Also: core's build.zig installs the shim only into
its own prefix, so libs' build.zig builds the object itself with the same
settings; a named lazy path in core (v0.2.0) would remove that copy.

**S8-F34 V (flang-pixi, 2026-12-12; for the M-10 canonicalizer port).**
conda-forge repodata patches change already-published records (added
`license_family`: libnghttp2 1.71.0 _1, vc 14.5 _46, vs2022_win-64,
vs_win-64), and rattler-build copies resolved records into
info/recipe/rendered_recipe.yaml, so package bytes drift with equal
payloads (flang CI 48815756463). Spec row agreed by flang, r-zig and libs:
each `resolved:` record keeps only name, version, build, build_number,
subdir, fn, channel, sha256, md5, size (url dropped: always channel +
subdir + "/" + fn; --map normalizes channel); lists sorted by fn. libs
holds the port's test vectors until the regenerated fixture lands in
zig-toolchain-core. libs has not yet measured the drift itself (D234
compares payloads only); to check: one package built twice days apart.

**S8-F35 V. M-19 done on feat-toolchain-core-shim (omega ~/libs/b8-tc,
2026-12-12).** The wrappers drop every -mtune= (flags.zig droppedCpuFlag;
-Xclang's value stays; -Xarch_<arch>'s after resolution). Control with raw
zig cc -target x86_64-windows-gnu -mcpu=baseline, both zigs 0.17.1:
-mtune=generic fails, -mtune=haswell turns on __AVX2__. Through the
wrapper: unit tests 42/42 both zigs; zig-toolchain 0.3.0 recipe (shim +
M-19) builds and passes its tests with both zigs (-mtune=haswell no AVX2,
-mtune=generic and aarch64 -mtune=cortex-a76 compile).

**S8-F36 V. M-7 done on feat-toolchain-core-shim (omega, 2026-12-12).**
A Windows compile of one known object gets
-Xclang -object-file-name=<basename of its -o, or of the -o objOutput
adds> (flags.zig objectFileName); links, preprocess, several sources
without -o and `-o -` keep zig-libs.obj. Unit tests 43/43 both zigs;
recipe (shim + M-19 + M-7) passes with both zigs: S_OBJNAME is
hello-m7.c.obj, no CMakeFiles/build path, and two directories give the
same object bytes.


**S8-F37 V. M-16 (c) done on feat-toolchain-core-shim, verified on a macOS
host (omicron ~/libs/b8-libcxx, 2026-12-12).** The wrapper runs zig with
ZIG_LIBCXX removed (main.zig child_env; the rest of the environment kept);
pkgtest2 fails a Mach-O smoke executable that loads anything outside
/usr/lib/ and /System/Library/ (MachoDylibs, systemDylib). conda-forge
osx-arm64 zig 0.17.1 with libcxx in its env, -target aarch64-macos.13.0:
ZIG_LIBCXX=shared links @rpath/libc++.1.dylib and the program aborts
("Library not loaded ... no LC_RPATH's found"), pkgtest2's reader flags it;
unset, libSystem only and it runs; through zig-toolchain 0.3.0 built
natively with ZIG_LIBCXX=shared set, libSystem only and it runs. This is
the first macOS-host run of register C-2 (was from patch source only).
omega: toolchain unit 43/43 and pkgtest2 unit 8/8 with both zigs; the
reader on C and C++ hello for both macOS arches, both zigs: libSystem only.

**S8-F38 V (r-zig, omega, 2026-12-12; r-zig b18/omega-t2.txt).** For
Windows image links, -Wl,-Brepro sets the COFF TimeDateStamp to a content
hash and wins over SOURCE_DATE_EPOCH: both zigs 0.17.1, x86_64 and
aarch64-windows-gnu, -s DLL, two dirs: SDE + -Brepro equals -Brepro alone
(4/4); SDE alone gives SDE; neither gives the wall clock.
-Wl,--no-insert-timestamp and -Wl,--Brepro are rejected. rzig adds
-Wl,-Brepro on every Windows image link; libs takes it with M-6 from
zig-toolchain-core's wrapper core (D249).

**S8-F39 V. Self-review of the 0.3.0 branch (2026-12-12).** One fix: the
setjmp shim is not added to links with -nostdlib, -nodefaultlibs or
-nolibc (the shim always references __intrinsic_setjmp; libtool's C++ DLL
links name their own libraries); no libs recipe passes them. Final run on
src 06f201a9 (omega ~/libs/b8-tc): toolchain unit 43/43 and pkgtest2 unit
8/8 with both zigs; Mach-O reader on C/C++ hello for both macOS arches,
both zigs; zig-toolchain 0.3.0 recipe (M-3, M-19, M-7, M-16) builds and
passes its tests with conda-forge and upstream zig.


**M-17 implementation notes (feat-toolchain-core-shim, 2026-12-12;
defaults within D250, not user menus, each reversible):**
- Provenance file at <sub-prefix>/provenance/<pkg>.txt (CONTRACT.md
  layout updated): 64 recipes forbid <sub>/share/**, licenses/ is for
  licence texts. Content is path- and time-free (reproducible across
  hosts): package, zig version, zig binary sha256, fetch-zig archive url
  and sha256 (from the .complete file beside the zig; "none" for
  conda-forge zig), zig-toolchain version, zig-toolchain-core tag + tree.
  zig-toolchain's own: share/zig-toolchain/provenance.txt.
- pixi: default env ZIG_BIN = .zig-upstream/zig-x86_64-linux-0.17.1/zig;
  conda-forge-zig env (ZIG_BIN empty, output-conda-forge/) replaces
  upstream-zig; both envs in one solve group (without it the new env
  solved to rattler-build 0.81.0 and another conda-forge zig build); the
  default env's packages are unchanged from main. pixi.lock written with
  pixi 0.84.2 on omega. Build tasks depend on zig-for-env (fetch-zig.sh
  --env: nothing when ZIG_BIN is empty).
- fetch-zig.sh: pins for all six platforms (index.json 0.17.1, equal to
  flang-pixi's recipe pins), never deletes a directory (an incomplete one
  stops it with a message).
- rattler-build test (0.80.2) passes no caller variable to a test
  script; `secrets: [ZIG_BIN]` does (masked in logs; unset = warning only;
  omega probe). Every pkgtest script lists it; the test job fetches the
  runner OS's archive and sets ZIG_BIN for the default leg.
- Publish guard: a non-noarch package must have
  ZIG_BIN=*/.zig-upstream/zig-x86_64-linux-*/zig in its rendered recipe.
- r-consumer win-64: the install and smoke steps continue-on-error
  (D250 d) until r-zig ships the shim (removed with the build-17 pin,
  D251).

**S8-F40 V. M-17 end to end (omega ~/libs/b8-tc/m17.log, 2026-12-12).**
Both pixi envs build zig-toolchain 0.3.0, zig-zlib and zig-libpng (win-64)
through the pixi tasks, and every package test passes (the default leg's
smoke links with ZIG_BIN through the test secret). Provenance in each
package: default leg zig binary sha256 58959f01... with the archive
https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
sha256 3581863e...; conda-forge-zig leg zig binary 764edb95..., "zig
archive: none". Control: the default (upstream-built) zig-libpng tested
without ZIG_BIN (conda-forge zig links the smoke) fails "lld-link: error:
duplicate symbol: __intrinsic_setjmp" (S8-F21), so D250 b (each leg's
test links with its own zig) is required, not cosmetic. Two fixes found
on the way: YAML plain scalars with ": " in the zig-toolchain recipe
tests (now a block), and six recipes with two commands in one test
script (both now under content:). ziglang.org downloads were slow from
omega (87 MB in 15 min): CI caches the unpacked archive per platform
(key: fetch-zig.sh's hash).

**S8-F41 V. fetch-zig.sh for the test runners' archives (omega,
2026-12-12).** x86_64-windows (zip, unzip), aarch64-windows (zip, the
python3 zipfile fallback with unzip hidden) and aarch64-macos (tar.xz)
download, match their pins, unpack to zig-<platform>-0.17.1/ with a
.complete record; only `zig version` fails there (not runnable on linux),
which the runner of that OS runs. --env: empty ZIG_BIN exits 0 without
fetching; a ZIG_BIN that is not this machine's zig exits 1 before any
download (moved ahead of the download after this test); a matching one
passes. An incomplete directory stops it with "remove it and run again".
Unit tests on the final code: toolchain 45/45, pkgtest2 8/8 with both
zigs (upstream from the archive), Mach-O reader both arches both zigs.
Not yet run anywhere: the Windows/macOS runner side (fetch on Git bash /
macOS, ZIG_BIN as a Windows path into pkgtest2): first proof is the CI run
of the 0.3.0 PR.

**S8-F42 V (r-zig, delta win2025 VM, 2026-12-12).** rzig with
zig-toolchain-core's setjmp shim (in its cfguard.o) works at run time on
Windows Server 2025: lib and main compiled by conda-forge or upstream
zig, linked by either, 8/8 print "lib_run=7 ok"; an upstream-compiled
stripped -Brepro DLL linked by conda-forge zig with a conda-forge program
also runs. Control: the conda-forge link without the shim fails
"__intrinsic_setjmp was replaced". So r-zig's build 17 (shim) consumes
libs' upstream-built win-64 archives; libs' r-consumer pin moves to it
when published (D250 d).

**S8-F43 V. rattler-build 0.80.2 can test a stale package (omega,
2026-12-12).** After building zig-toolchain-0.3.0-zig_8f473e0_0, its test
step said "Collecting tests from <RATTLER_CACHE_DIR>/pkgs/zig-toolchain-
0.3.0-zig_8f473e0_0": an extracted copy left by an earlier run of the same
build string (the hash covers the variant, not the recipe's test text),
so it ran the old recipe's tests; the run env itself warned "hash
mismatch ... trying next layer" and took the new package. CI is not
exposed (no rattler package cache is kept between runs; each job builds
a package once). Local reruns: move <cache>/pkgs/<name>-* aside first.

**S8-F44 V. M-6 through zig-toolchain-core main 00111aa (untagged; omega,
2026-12-12).** libs' wrapper calls core's rewrite (src/shared.zig) before
its own rules: Facts.debug_inputs from core's debug_info.anyInput (null
when the words name an @file), _LINK_ in and out through zig's
environment (the M-16 child env). Copy: git archive 00111aa, tree
03add42d... (record "tag main-00111aa", to become the release tag).
Unit tests 49/49 both zigs (4 new: Brepro + NOICF with the caller's
_LINK_ after, strip only with debug_inputs false and no -g, the shared
linker table); recipe test with the real wrapper: a Windows link's trace
has -Wl,-Brepro and "env _LINK_=/OPT:NOICF /VERBOSE", a linux link of a
-g object keeps its debug info, of a -g0 object gets -Wl,--strip-debug,
both run. Both pixi envs: zig-toolchain, zig-zlib, zig-libpng (win-64)
build and pass, provenance in each; the libpng control fails again with
the duplicate __intrinsic_setjmp.

**S8-F45 V. Independent review of the 0.3.0 branch (2026-12-12).** One
bug: the setjmp shim object, appended after the caller's words, was read
as C source when the caller set a language with -x (a configure probe's
`printf ... | cc -x c - -o conftest.exe`); fixed with `-x none` before
it when any -x word is present (flags.zig shimWords, a unit test and a
recipe test of that link). Hardened: fetch-zig.sh takes a mkdir lock per
archive (30-minute wait) and unpacks under a private name before one
rename, so two first-time fetches at once (two builds on a fresh
machine) no longer leave a half-unpacked tree. Checked and kept:
pkgtest2 already drops ZIG_LIBCXX for its smoke links (S7-F45), so the
macOS dylib check cannot trip on the conda-forge-zig leg; an empty
ZIG_BIN secret in the conda-forge-zig env only affects log masking.

**S8-F46 V. r-zig build 17 ships the setjmp shim (2026-12-12).** r-zig
published every r-zig-* package as 4.6.2 build `_17` in all six subdirs
(r-zig-pixi publish run 48990738855 on main be37986). Universe's
repodata, read for each subdir, lists r-zig-slim and r-zig-toolchain
`_17` beside `_15` and `_16` (win-64 `hb04b5bb_17` and `h1dde4a1_17`).
Build 17's rzig is the first with zig-toolchain-core's setjmp shim
(S8-F42), so r-consumer pins `*_17` and its win-64 allowances (D250 d)
are gone (D251).

**S8-F47 V. zig-toolchain-core v0.2.0 checked in (2026-12-12).** The tag
is annotated and signed (object f6ae85b) on commit 00111aa, git tree
df61fc5; it has no GitHub release object. `git archive v0.2.0` is
identical (diff -r) to the copy checked in from main 00111aa (S8-F44),
and tools/tree-hash.zig gives the same 03add42d..., so only the record's
tag line changed (`tag v0.2.0`; the not-a-release note is gone).

**S8-F48 V. The canonicalizer's Zig port passes both of flang's tests
(D252; zig-toolchain-core, on main 00111aa plus feat/canonicalizer-spec
a96c2c2, 2026-12-12).** tools/canonicalize-conda/{main,text,pyjson,tar,
zip,zstd}.zig, linked with zig-zstd 1.5.7 (universe, static,
multithreaded; build.zig -Dzig-libs=<env>/zig-libs/<triple>). Test 1:
fixture/in.conda gives expected.sha256, byte-identical to the reference
run with Python 3.14.11 and libzstd 1.6.0, so 1.5.7 and 1.6.0 agree here
too. Test 2 (omega ~/libs/b8-canon): all 15 flang vectors (linux-64,
osx-arm64, win-64; up to 751 MB, llvm-zig in 345-378 s) keep their
sha256, run twice (before and after the review fixes). Differential
runs against the reference: about 50000 generated about.json, rendered
recipe and index.json texts, and 1700 generated packages (pax x and g,
GNU L and K, ustar, links, dirs, fifo, devices, two-frame zstd), no
difference. One check settled the stream mode: with ZSTD_e_continue the
bytes do not depend on input chunking, but a first call that ends the
frame writes the content size (other bytes), so the port feeds continue
and ends with an empty ZSTD_e_end. An independent review found no
difference on rattler-build output; on crafted input it found a wrong
data length after a global pax size, the input left open at the Windows
rename, crashes on out-of-range sizes, and tarfile's silent end of
archive at bad headers. All are fixed and retested; the remaining
refusals of unusual zips and command lines are listed in its README.
Cross-builds for x86_64-windows-gnu and aarch64-macos link; core CI runs
the fixture on linux (both zigs), macOS and Windows.

**S8-F49 V. conda-forge's win-64 zig cannot be started by `pixi exec`
(zig-toolchain-core PR 3 CI run 49041236375, 2026-12-12).** The win-64
zig 0.17.1 package puts Library/bin/zig.bat and zig.cmd (launchers) and
the x86_64-w64-mingw32-zig-*.exe tools there, but no zig.exe; `pixi exec
--spec zig==0.17.1 -- zig ...` fails with "program not found". The
canonicalizer's macOS and Windows CI jobs use the pinned ziglang.org
archive instead (linux keeps both zigs). The real binary is
Library/bin/x86_64-w64-mingw32-zig.exe (aarch64-w64-mingw32-zig.exe on
win-arm64); r-zig's find_zig.zig and scripts/env.sh already fall back to
those names (r-zig-pixi, 2026-12-12). libs is not affected: it runs zig
on linux hosts only. With upstream zig (ddce1f8, run 49059475032 at
d7ae9e1, which also merges the reference's map guard fd52793) every job
passes: Windows and macOS 35/35 tests, the fixture among them
(`canonicalize-conda 0.1.0 (libzstd 1.5.7)`).

**S8-F50 V. Two failures in PR #33's first full rebuild (CI run
49031588813, 2026-12-12).** All 12 cross legs (every subdir, both envs)
failed; 10 in zig-libxslt's build.sh guard, the two osx-64 ones in their
artifact download, after the osx-64 cross-a legs failed (corrected in
slice11 S11-F10 from the job data; this said all 12 in the guard). The guard: `$z/bin` holds xz (xz.exe),
zig-xz build 2's tool (D233), installed in the host env through
zig-libxml2; libxslt was last built before that build, so no earlier run
met it. The recipe test's not_exists `${{ sub }}/bin/**` already checks
the package itself (D253). Both osx-64 cross-a legs failed macos-weak.py
(D240) on zig-onetbb: libtbb.a(itt_notify.cpp.o) weak-imports _dlopen,
_dlsym, _dlerror, _dlclose, _pthread_mutex_{init,destroy,lock,unlock},
_pthread_mutexattr_{init,destroy,settype} and _pthread_self. oneTBB's
ittnotify (built on x86 only, so osx-arm64 passed) declares them
`#pragma weak` and calls them only after PTHREAD_SYMBOLS / DL_SYMBOLS
null checks (ittnotify_static.c, v2022.2.0). The published osx-64 `_2`
(zig_566e38f) has the same 12: the check never ran on onetbb before.
exception.cpp.o's weak entries are definitions, not imports. With the
D254 allowlist the published `_2` gives 0 weak imports and 12 allowed,
and the published zig-glib `_0` still fails on _pipe2 (3 members). Every
test, r-consumer and build-number job of the run failed only on the
missing cross artifacts (build-number: '-' in the failed legs'
columns); r-consumer against r-zig build 17 did not run.

**S8-F51 V. PR #33's second run (49059462717 at cbb97ca, 2026-12-13).**
D253 and D254 hold: every linux and macOS cross-a, cross and test job
passes (16 test jobs), both osx-64 cross-a legs pass macos-weak.py.
Windows: both conda-forge-zig cross-a legs failed on
download.savannah.gnu.org (freetype-2.14.1.tar.xz, HTTP 502 then 504; a
server outage). Both default cross legs failed zig-libuv's package test:
libuv.pc's -lsynchronization, linked with upstream zig, "unable to find
dynamic system library 'synchronization'". conda-forge's zig ships
lib-common/synchronization.def and prebuilt libsynchronization.a;
upstream zig 0.17.1 has neither, but both ship
api-ms-win-core-synch-l1-2-0.def (rzig renames the word, r-zig-pixi
fix-rzig-follow-ups D6). Before D250 the test linked with conda-forge zig,
so the published `_0` passed. With D255 (omega ~/libs/b8-sync, upstream
zig, the published win-64 and win-arm64 `_0`): HEAD's pkgtest2 fails the
libuv smoke link on both, the new one passes all checks for both modules,
and both smoke images import WaitOnAddress from
api-ms-win-core-synch-l1-2-0.dll. zig-toolchain unit tests 51/51,
pkgtest2 9/9. The Windows test, r-consumer and build-number jobs failed on
missing artifacts only. One difference from rzig (r-zig-pixi, 2026-12-13): rzig renames
only the one-word `-lsynchronization` (its test pins `-l synchronization`
as unchanged; it never reads the two-word `-l` form); libs' wrapper
renames both. To settle when M-5 moves into zig-toolchain-core; r-zig
will recommend renaming both forms there.
Settled (r-zig-pixi, 2026-12-13): r-zig's user moved M-5 into
zig-toolchain-core v0.3.0 (branch feat/lib-words-m5, 6932fa9, rows
M5-001..014, both zigs 0.17.1 on omega). A new core step after
linker_args (src/lib_words.zig) joins the two-word `-l x` into `-lx`
on every target, skipping values of separate-argument options. On
Windows targets it then renames -lsynchronization; -Wl and -Xlinker
spellings are renamed too, as linker_args makes them driver -l words.
When libs adopts v0.3.0, flags.zig's mingw_names entry goes. pkgtest2
calls zig directly, not core, so linkWord goes only if pkgtest2 builds
its smoke link words through core (lib_words.rewrite or core's rewrite
for .cc); else it stays as a documented copy (D257: it stays).

**S8-F52 V. zig-toolchain-core v0.3.0 in libs (2026-12-13, D256).** Tag
v0.3.0 (annotated, signed) on de1ab7b, core main's run 49113143986
green (4/4 jobs). The vendored copy is `git archive v0.3.0`, tree
d5f6c636... (record tag line v0.3.0). v0.2.0 to v0.3.0 changes
linker_args (--exclude-libs, -exclude-libs and their `=` forms
dropped), adds lib_words after it in rewrite (M-5) and adds tools
(canonicalize-conda, check-macho-relocatable) and table rows. The
first copy hashed 1c8baff8...: .gitignore's `*.conda` had left out
tools/canonicalize-conda/fixture/in.conda; a negation line for that
path brings it back (git check-ignore: not ignored) and the hash to
d5f6c636.... flags.zig's mingw_names, its compilerArgs block and test
go; shared.zig gets the M-5 test through core's rewrite and
compilerArgs (`-lsynchronization`, `-l synchronization`,
`-Wl,-lsynchronization` all become -lapi-ms-win-core-synch-l1-2-0 on
both Windows targets; -lsynchronizationx and every linux word stay).
libs' own --exclude-libs drop stays (core drops the same words first;
removing it is cleanup for later). Omega ~/libs/b8-core030, both zigs
0.17.1: libs unit tests 51/51; core's own build test 11/11 steps 32/32
tests, rows exclude-libs 11, lib-words 14, link 50, linker 75, all ok.

**S8-F53 V. PR #33's run 49117443868 (4081261, 2026-12-13).** 55 job
rows, each read: toolchain 2/2, cross-a 12/12, cross 12/12 (cross win-64
conda-forge-zig 3 h 12 min), test 23/24, r-consumer 2/2, build-number
failed, publish skipped. The zig-toolchain build found core v0.3.0 at
tree d5f6c636... on both legs (in.conda kept, D256). zig-libuv's package
test passes on all four Windows test legs (smoke ran OK; S8-F51, D255).
r-consumer against r-zig build 17 (r-zig-build-tools 4.6.2 *_17):
win-64 85 rows PASS, win-arm64 83 PASS, 0 FAIL, ALL_PASS TRUE. test
win-arm64 (conda-forge-zig) 1/2: step timeout at 180 min after 25 of 41
packages, no test failed; every package's test env downloaded
zig_impl_win-arm64 (110 MiB) again, each time with one "error decoding
response body" retry from conda.anaconda.org (2-6 min per package);
its win-64 sibling needed 2 h 33 min without retries, the default legs
under 1 h. Cause: rattler-build 0.80.2 test installs into a new temp
package cache per package, the global cache is a read-only fallback
(D259). build-number alignment: the 84-package, 7-subdir table aligns
(OK), but 82 packages reuse a published build number with another hash
("bump build.number"; D258); zig-toolchain 0.3.0 new, the noarch font
skipped.

**S8-F54 V. PR #33's run 49271664854 (c8fef67, 2026-12-14).** 55 job
rows, each read: plan, toolchain 2/2, cross-a 12/12, cross 12/12 (cross
win-64 conda-forge-zig 3 h 2 min), build-number alignment OK (D258),
test 24/24, r-consumer 2/2, publish skipped (PR). D259 works: the
pre-cache step printed pkgconf 3.0.11 on every test leg, and each
package's test environment installs from the global cache in 5-15 s
(2-6 min before, no conda.anaconda.org retries). Test job times, before
-> after: win-64 default 55/48 -> 27/31 min, win-arm64 default 38/49 ->
22/26 min, win-64 conda-forge-zig 153/105 -> 93/126 min, win-arm64
conda-forge-zig 182 (timeout)/125 -> 89/154 min. The conda-forge-zig
Windows legs stay slow for another reason: each smoke link takes 3-4
min there (zig-libsodium: 3 min 39 s) against under 1 min on the
default leg, so a package test is 4-6 min instead of about 1. Likely
cause, not yet checked: conda-forge zig's global cache lives in each
package's new test env and is cold every time, while upstream zig's
(ZIG_BIN) is shared across packages. win-arm64 conda-forge-zig 2/2 at
154 min is 26 min under the 180 min step timeout.

r-zig-pixi wave 18/19 notes (2026-12-14), recorded in DECISIONS.md:
one R on Windows links 48 zig-* archives (only libomp.dll a DLL); WIN-1
replaces win_iconv by zig-libiconv 1.18 (the libiconv-v2 smoke gives
iconvlist 672 names on win-64 and win-arm64; CP65001, CP1200/1201 and
CP12000/12001 are commented out upstream, D262); M1: sf, terra, lwgeom,
gdalraster, protolite and RProtoBuf build on linux with zig-gdal, geos,
proj, protobuf and onetbb only; census findings on zig-openssl's
openssl.cnf path and zig-onetbb's dlopen are by design (non-existent
neutral OPENSSLDIR, slice7 D181/D187; static oneTBB has
__TBB_DYNAMIC_LOAD_ENABLED=0, only RTLD_NOLOAD lookups); core v0.3.1
tagged (5e37a94, tree c9b7f1db...95940 checked), adopted after #33.

**S8-F55 V. Slice-8 core release published (PR #33 merged as f4f29c4,
2026-12-14/15).** The main run 49387827418 stayed "pending" with no jobs
for 4 h; a PR run on the docs commit had started next to it (a PR's
paths-ignore sees the whole PR diff) and failed cross win-arm64
(conda-forge-zig) with a log cut 27 min before the step ended (D264).
Attempt 2: plan, toolchain, cross-a 6/6, cross 6/6, test 12/12,
r-consumer 2/2, build-number alignment OK; publish uploaded for 16 min
and failed with "authentication failed (HTTP 401)": 366 of 489 files on
universe (linux and Windows complete, osx-64 39/81, osx-arm64 0/81).
Storage ruled out: 8,702,602,326 of 107,374,182,400 public bytes (plan
Free (Legacy), prefix.dev GraphQL billingAccount.usage). The largest
earlier publish (259 files) uploaded in about 11 min, so the OIDC upload
token likely lives about 15 min (inferred). Attempt 3 re-ran only
publish (D265): to upload 123 of 490, 4.5 min, verified 123 of 123. All
489 new files (488 library builds: 82 on each Windows subdir, 81 on each
linux and macOS subdir; plus zig-toolchain 0.3.0 on linux-64) answer HTTP 200 and were in repodata at 11:53Z;
zig-font-ttf-liberation was already published with the same recipe.
manifest/universe.tsv regenerated (12:35Z): 488 rows, every row the new
build. r-zig-pixi told.

**S8-F56 V. zig-toolchain-core v0.3.1 in libs (D266; omega
~/libs/b8-core031, 2026-12-15).** The tag (annotated, signed) is on
5e37a94: v0.3.0 plus D-23 (-E wins over -c, mode_words.zig, table
mode-words.zon 8 rows), pyjson.zig formatted, canonicalize-conda's
sorted dependency lists (M-10; libs vendors the tool and does not run
it). `git archive v0.3.1` tree hash c9b7f1db...95940, as r-zig-pixi
reported. libs' flags.zig needs no change: its object-name rule already
stands aside for -E, and after core drops -c it sees no compile. Both
zigs 0.17.1: libs unit tests 52/52 (new: "D-23: -E with -c preprocesses
on every target; a plain -c still compiles"); core's build test 11/11
steps, 36/36 tests, rows exclude-libs 11, lib-words 14, link 50, linker
75, mode-words 8, all ok.


**S8-F57 V. zig-toolchain 0.3.0 build 1 published (PR #35 merged as
db6e3d4, main run 49559039928, 2026-12-15).** All jobs green: plan,
toolchain linux-64; cross, test, r-consumer and alignment skipped (no
library recipe changed, D129). The D96 check: zig-toolchain-0.3.0-
zig_8f473e0_1.conda (linux-64) new, zig-font-ttf-liberation (noarch)
published with the same recipe, 1 of 2 to upload. Upload: "batch 1 of 1:
1 file(s)"; verify: 1 of 1 on universe, the file URL answers 200. The
batch loop ran with one file; a release of more than 100 files is still
its first full test. PR #34's merge run 49558730088 published nothing.
In PR #35's toolchain job, the "failed command: .../test" line under
"run test stderr" is zig's report of a passing test run that wrote
stderr (the expected-error tests); #33's green run (job 151593040139)
shows it too, and the step continues under set -e.

**S8-F58 V. The D267 byte gate (PR #36's full-ci run 49567417782,
2026-12-15; omega ~/libs/b8-runners, payload_cmp: paths.json path,
sha256 and size per file against the same file name on universe).** The
default leg (the published one) has 490 unique files. zig-toolchain 0.3.0
_1 and zig-font-ttf-liberation: same. This toolchain build on
ubuntu-26.04 with pixi 0.87.0 equals the one built at 14:08Z on
ubuntu-24.04 with pixi 0.84.2. 486 libraries differ only in their
provenance file, whose one changed line is "zig-toolchain-core: v0.3.0"
-> "v0.3.1" (they were built with toolchain _1; universe's were built
with _0). zig-libssh on linux-64 and win-64 also differs in libssh.a: one
member, kex.c.o / kex.c.obj, same size, 11 / 15 bytes, the same SSE
sequence with xmm registers swapped (plus a 4-byte COFF checksum). This
predates the runner move. #33's PR run 49271664854 (ubuntu-24.04, pixi
0.84.2) gave a win-64 libssh.a byte-identical to #36's (sha256
a79cb5531cf1...), and universe's (#33's main run, the same runners)
differs from both (c4f99d3552c5...). For linux-64, #33's PR run equals
universe and #36 has the other variant. So kex.c compiles to one of two
register allocations on x86_64 from run to run, whatever the runner
image. Verdict: the runner image and pixi version do not reach the
payload. The conda-forge-zig leg (never published, D29) has the same
file names as universe and different libraries throughout, as expected
for a different zig (M-17).
The run itself: 55 jobs, all success (publish skipped on a pull request):
plan, both toolchains, 12 cross-a and 12 cross legs, alignment, 24 test
jobs on ubuntu-26.04, ubuntu-26.04-arm, macos-26-intel, macos-26,
windows-latest and windows-11-arm, both r-consumer jobs. The conda-forge
zig Windows test jobs took 69-104 min (89-154 min in #33's run).

**S8-F59 V. The kex.c variants come from address-dependent codegen in
zig 0.17.1's clang (omega ~/libs/b8-kex, 2026-12-15).** zig-libssh
linux-64 built from main with --keep-build, then kex.c's command from
compile_commands.json (the x86_64-linux-gnu-cc wrapper, upstream zig
0.17.1, -O3 -fPIC -fstack-protector-strong -fstack-clash-protection) run
with a fresh zig global and local cache each time. With ASLR: 20
sequential compiles gave 18 x one object and 2 x the other, 20 parallel
gave 15 and 5. The two objects differ in the same 11 bytes at the same
offsets (0x21eb-0x221b) as CI's two variants: the same SSE sequence with
xmm registers swapped. With ASLR off (setarch -R): 30 of 30 identical. So
the register choice depends on memory addresses inside the compiler, in
about 1 compile of 6 for this input; the runner, the cache and
parallelism do not matter. Of the 490 default-leg packages, only libssh
on linux-64 and win-64 showed it in S8-F58.

**S8-F60 V. D270's opt-in works (omega ~/libs/b8-aslr, 2026-12-16).**
zig-toolchain-core branch feat/fixed-address-space adds
src/address_space.zig: `apply(SOURCE_DATE_EPOCH's value)` sets
personality ADDR_NO_RANDOMIZE on a linux host when the value is set and
not empty, and reports not_wanted, unsupported, set or refused. Core's
tests with both zigs: 11/11 steps, 39/39 tests, every table row ok; the
module compiles for aarch64-linux, x86_64 and aarch64 macOS and Windows;
a program that applies it and execs cat prints persona 00040000 (00000000
without). libs' wrapper (main.zig) calls it right before it execs zig,
and ZIG_TOOLCHAIN_TRACE prints the outcome. libs unit tests 52/52 with
both zigs. The kex.c command through the new wrapper, ASLR on, 30
parallel compiles: with SOURCE_DATE_EPOCH set 30 x one object, unset 22
and 8. zig-toolchain 0.3.0 _2's recipe tests pass, including the new
persona check (a stand-in ZIG_BIN that prints /proc/self/personality:
00040000 with SOURCE_DATE_EPOCH, unchanged without). The release is
v0.3.3 (D271), tag on e6c5c75 (PR #11's merge), signature good; `git
archive v0.3.3` has tree hash 3536cd04...0388, and libs' vendored copy
gives the same. (An earlier estimate, 4774bfaa...9e25, came from v0.3.1
plus the three files and missed v0.3.2's ci.yml; the tested tree
differs from v0.3.3 only in that inert vendored ci.yml.) Pre-existing, not changed here:
`zig fmt --check` flags toolchain/src/flags.zig on main (a test table's
column alignment).

**S8-F61 V. zig-toolchain 0.3.0 build 2 published (PR #38 merged as
f3cfec9 without CONDA_PUBLISH; dispatch run 49805595010 with it,
2026-12-16).** PR #38's run 49780635290: plan and toolchain linux-64
green, the vendored core checked as v0.3.3 tree 3536cd04...0388, the
persona test 00040000 on the runner. The dispatch: zig-toolchain-0.3.0-
zig_8f473e0_2.conda (linux-64) new, liberation published with the same
recipe; "batch 1 of 1: 1 file(s)"; verified 1 of 1; universe's linux-64
repodata lists builds _0, _1 and _2. CONDA_PUBLISH deleted afterwards.
Core main's run for e6c5c75 (49779358922) waited about 3 h for a macos-26
runner on two attempts, then passed all 4 jobs; the v0.3.3 tag run had
passed them already. A GitHub release page v0.3.3 exists (only v0.1.0 had
one before).

**S8-F62 V. Libraries CRAN packages ask for that libs does not build
(gamma demand/, the slice-5 survey: CRAN SystemRequirements counts,
Rtools library and .pc lists, Windows link lines; compared with the 84
recipes on main, 2026-12-16).** Decided already: JAGS (14 packages,
D231 no-go now), OpenBLAS/BLAS/LAPACK (10, D241, r-zig wave 18),
ImageMagick (3, D261 queued). GDAL's optional format libraries, linked
through GDAL by sf, terra and rgdal on Windows (8-9 packages each):
giflib, geotiff, spatialite, freexl, kea, gta, lerc, json-c, minizip,
blosc, cfitsio, the HDF5 C++ library. Optimisation: COIN-OR
Clp/CoinUtils (3), lp_solve (2). Media and graphics: ffmpeg (5),
librsvg/gdk-pixbuf (2), sox (2), libsndfile, tesseract/leptonica (1
each). Other: unixODBC (3), libSBML (8 on Windows), librtmp (12, through
Rtools' curl), PortableXDR (9; zig-hdf4 has its own XDR), MPI, OpenCL,
tcl/tk, htslib (2). Out of scope: language toolchains and runtimes
(rust, java, python, pandoc), GPU stacks (CUDA, torch, tensorflow),
header-only C++ (armadillo, boost, eigen). None is planned yet. The
old trees were checked for unlanded work before D272's cleanup: every
zig recipe in them is on main; the rest are conda-forge packages in
download caches and split-package experiments.

**S8-F63 V. Why the conda-forge-zig Windows tests are slow (delta win2025
VM, 2026-12-16).** In run 49567417782's test win-64 (conda-forge-zig)
1/2, every package test spends about 78 s in its smoke link (`zig cc
-target x86_64-windows-gnu`, a small C file), one package after
another, while `zig run pkgtest2.zig` takes 3 s. On the VM: conda-forge
zig 0.17.1 installed in two pixi envs (two paths), one
ZIG_GLOBAL_CACHE_DIR, hello.c for x86_64-windows-gnu at -O2: env 1
23.1 s, again 0.2 s; env 2 26.5 s, again 0.2 s. zig's cache hits only
for a zig at the same path, and rattler-build installs a fresh test env
(a new path) for every package, so each smoke link rebuilt the MinGW C
runtime. The default leg's upstream zig sits at one path per job
(ZIG_BIN), so its links hit. conda-forge's win-64 zig has no activation
script (zig.bat calls x86_64-w64-mingw32-zig.exe from zig_impl_win-64).
flang-pixi's caution applies to the fix: a shared cache only for
test-only links, never for anything that produces package bytes (their
compiler_rt case). r-zig-pixi's stress runs use one zig at one path and
never saw it.

**S8-F64 V. No fontconfig cache file ships (2026-12-16).** zig-fontconfig
2.17.1 _2 on linux-64, win-64 and osx-arm64 holds 11 paths, none a
cache file (`.cache-9.NEW` or other); the recipe builds no tools and runs
no fc-cache.

**S8-F65 V. canonicalize.sh makes builds byte-identical across checkouts
(omega ~/libs/b8-canon, 2026-12-16).** zig-zlib then zig-libpng
(which depends on it, from the local channel) built for linux-64 by
`pixi run build` in two checkouts at different paths, each with its own
LIBS_ZIG_OUT: both .conda files byte-identical between the two (zig-zlib
87ea69a3..., zig-libpng c2353b71...). Two fixes on the way: the
rendered recipe records ZIG_BIN under the checkout's .zig-upstream/, so
the checkout is mapped too (first run: only that line differed); and
rattler-index keeps the entry of a file name it has indexed, so the
next build resolved zig-zlib's pre-canonical sha256 and failed with a
hash mismatch until --force. The published packages stay as they are;
each one becomes canonical at its next build.
