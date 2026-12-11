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

## Next steps (2026-12-09)

1. Done: the slice-8 set is published (S8-F19, after S8-F18).
2. This PR: the manifest regenerated after that publish (pixi run
   manifest), this record.
3. D194/D242: upstream zig via the ziglang.org archive (branch
   feat-upstream-zig); the switch waits for the shared setjmp shim
   (D246 M-3), then releases move to upstream zig too (D246 M-17).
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

| ID | Question | Options (★ = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D218 | Work order while #24 runs | missing R libraries (libltdl, gpgme stack, JAGS research); toolchain build 4 follow-ups; D194 upstream zig for dev builds; ncurses upstream report | all but the upstream report ("No upstream reporting, but document well the findings and solutions"), user 2026-12-08 | | user |
| D219 | r-zig-pixi's requests (2026-12-08 brief): which to start | reproducibility audit ★; GDI-only cairo for Windows; publish the P17 manifest; CONTRACT.md updates | all four, user 2026-12-08 | r-zig's item 1 (R's libraries on linux/macOS) was already on universe (S7-F50) | user |
| D220 | Where the P17 manifest lives | a ★ repo file manifest/universe.tsv, regenerated from universe by a pixi task after each publish, committed in a PR; b publish job attaches it to a GitHub release; c noarch conda package on universe | a, user 2026-12-08 | simple, reviewed, consumers pin a commit | user |
| D221 | Form of the GDI-only cairo for R's Windows device | a ★ separate Windows-only package zig-cairo-gdi (libcairo-gdi.a, cairo-gdi.pc; win32 + image surfaces + png, no FreeType/fontconfig), side by side with zig-cairo; b a build-string variant of zig-cairo with the same names (mutually exclusive); c split zig-cairo's FT/fc backends out of cairo.pc (patching upstream) | a, user 2026-12-08 | R and packages needing full cairo share one env | user |
| D222 | libltdl's compiled-in search path on linux | a ★ libtool's generic `/lib:/usr/lib` (macOS adds /usr/local/lib); b the build machine's ld.so.conf; c multiarch dirs per target; d empty | a | never a build-host property | my default (porter's pick) |
| D223 | libltdl.pc (upstream ships none) | a ★ recipe-written: -lltdl, plus -ldl on linux (glibc 2.17 keeps dlopen in libdl); b none | a | pkg-config is the interface (CONTRACT 3) | my default |
| D224 | libgpg-error's SYSCONFDIR | a ★ neutral non-existent /zig-libs/&lt;dir&gt;/etc (as OpenSSL, D186); b /etc | a | no host config read by accident; relocatable | my default |
| D225 | libgcrypt's fixed /etc/gcrypt/{random.conf,hwf.deny} and fips_enabled | a ★ keep upstream (read only if present); b patch to a neutral path | a | system policy files, harmless when absent | my default |
| D226 | gpgme's gpg lookup; GnuPG itself | a ★ PATH (upstream default), nothing compiled in, no GnuPG shipped, documented; b --enable-fixed-path; c $CONDA_PREFIX/bin first by patch; later maybe zig-gnupg | a | rhdf5 only links it; no build/env path compiled in (r-zig's repro item 2) | my default |
| D227 | how dependent configures find libgpg-error (they run gpgrt-config) | a ★ a build-time gpgrt-config stand-in calling pkg-config (never installed), a zig-toolchain subcommand later; b ship gpgrt-config in bin/ | a | no script with paths in the package | my default |
| D228 | -lpthread/-ldl missing from gpg-error.pc and libgcrypt.pc | a ★ keep the build system's output (D199 a); b add on linux | a | D199: zig links glibc's libpthread/libdl implicitly | my default |
| D229 | libgcrypt assembly | a ★ configure's choice on all six; b --disable-asm on win-arm64 until a native run | a | x18 untouched (grep); CI's native win-arm64 test is the check; revisit on failure | my default |
| D230 | JAGS for rjags/runjags (rjags dyn.loads &lt;moddir&gt;/&lt;name&gt;.so modules and calls libjags' C++ API; runjags builds its own module against -ljags; JAGS needs BLAS/LAPACK; conda-forge jags is linux/macOS only, libstdc++) | a ★ defer: rjags/runjags stay known failures; settle BLAS/LAPACK first, then prototype a shared zig-jags on linux-64; ask r-zig about patching rjags; b shared zig-jags as a documented exception; c static zig-jags plus an rjags patch (loses runjags' module); d leave to conda-forge | a, user 2026-12-08 | no option fits the static rule without BLAS/LAPACK and an r-zig decision | user |
| D231 | Exception to CONTRACT §2 (static only) for a shared zig-jags (libjags, libjrmath, modules; R's Rblas/Rlapack), r-zig's user's preference (2026-12-08: no rjags patch) | a ★ accept, scoped to zig-jags; b decline; c accept after a linux-64 prototype | c, user 2026-12-08 | prove exceptions across DSOs and the Rblas/Rlapack link first | user |
| D231 (final) | zig-jags after the prototype (S8-F8) | a ★ no-go now: linux/macOS use conda-forge's jags (works with r-zig `_15`; `_16` needs R_ZIG_ENV_LIBS=1), Windows rjags/runjags stay known failures; ask r-zig about a shared-libc++ link mode or a zig-built shared libc++, then revisit all three OSes; b go with conda's shared libc++ and the exception list; c drop JAGS entirely | a, user 2026-12-08 | the only working form needs ~10 exceptions and still leaves Windows out | user |
| D232 | Where a fixed SOURCE_DATE_EPOCH is set (S8-F6: openssl's build date, netcdf's `__DATE__`/`__TIME__`) | a ★ zig-toolchain activate.sh exports `${SOURCE_DATE_EPOCH:-<one fixed constant>}` (toolchain build 4); b per recipe (openssl, netcdf) | a, user 2026-12-08 | covers every recipe that embeds a date | user |
| D232 (amended) | How build 4 sets SOURCE_DATE_EPOCH, given rattler-build sets its own (the build time) | a ★ always override: activate.sh exports ${ZIG_LIBS_SOURCE_DATE_EPOCH:-1700000000}; b per recipe | a, user 2026-12-09 | the :- form kept rattler-build's value (S8-F15) | user |
| D233 | Windows executables' PDB hash (20 bytes per link, S8-F6; flang-pixi saw the same) | a ★ the wrapper adds -s to Windows link steps (executables and DLLs; build 4, with the "strip shipped executables" follow-up); b LDFLAGS=-s in zig-protobuf; c accept | a, user 2026-12-08 | identical bytes, and no unshipped PDB | user |
| D233 (detail) | Windows -s when the caller asks for debug info (-g after -g0) | a ★ keep the exception (our builds pass -g0); b strip every link | a, user 2026-12-09 | | user |
| D234 | rattler-build's .conda metadata (times, paths, random depends order) | a ★ accept for now: judge reproducibility by the payload (paths.json sha256s, archives); revisit with r-zig's open post-processing menu; b normalise each .conda after the build (flang's canonicalize-conda.py plus sorted depends) | a, user 2026-12-08 | do the same as r-zig once they decide | user |
| D235 | the clang ident in objects changes with conda-forge zig rebuilds | a pin the conda-forge zig build in variants.yaml; b ★ accept and record the resolved zig build per publish (upstream zig after D194 is pinned per platform anyway) | b, user 2026-12-08 | only ident strings change (S7-F5) | user |
| D236 | r-zig's request (2026-12-08): an `xz` executable (with zig-* replacing conda-forge in R's env, macOS has no xz for tar -J; the curl package's configure broke) | a ★ zig-xz build 2 ships xz (static, -s) in the sub-prefix bin/, like protoc (on R CMD's PATH via r-zig); all six subdirs; b the env's $PREFIX/bin (clashes with conda-forge's xz); c a separate zig-xz-tools package | a, user 2026-12-08 | consistent with protoc; no clash | user |
| D237 | Extra rebuilds on toolchain build 4 (a toolchain bump rebuilds nothing by itself: recipes pin zig-toolchain by version) | a ★ openssl + netcdf (build-number bumps; SOURCE_DATE_EPOCH removes their dates, S8-F6); b ★? second source URLs (GitHub releases) for proj, geos, gdal after S8-F10's 502 (a source change needs a bump); c nothing else | a and b, user 2026-12-08 | | user |
| D238 | Order of the next stack | a ★ toolchain build 4 first (PR 1, with the CI test retry S8-F4), the slice-8 packages on top (PR 2: libltdl, gpgme stack, zig-xz `_2`, zig-protobuf `_2`, D237 bumps), the manifest after the publish (PR 3); b packages first | a, user 2026-12-08 | packages publish built with build 4 from the start | user |
| D239 | r-zig's request (2026-12-09): a static zig-libuv (CRAN fs: `pkg-config libuv`, else its bundled copy or, on macOS, a download) | a ★ add to PR 2 (feat-s8-libs), all six; b build now, separate later PR; c not now | a, user 2026-12-09 | plain C, CMake | user |
| D240 | macOS calls newer than the 13.0 floor in published zig-glib (pipe2) and zig-libidn2 (strchrnul) | a ★ fix the recipes in PR 2 (libidn2 ac_cv_func_strchrnul=no; glib without pipe2 on macOS; build-number bumps) plus a check that macOS archives have no weak imports; b also -Werror=unguarded-availability-new in the wrappers; c leave | a, user 2026-12-09; the check runs as a CI step over the built archives (in tests/pkgtest2.zig it would change every published package's test files, so all 76 would be DIFFERS) | catches link-only probes, which the flag does not | user |
| D241 | zig-openblas for R's BLAS dispatcher (S8-F17) | a ★ accept for wave 18: a scoped "shared by design" exception to CONTRACT §2 for zig-openblas only, six subdirs, pthreads and OpenMP (libomp) build-string variants, LAPACK from OpenBLAS's C translation (C_LAPACK=1, no Fortran); b pthreads only first; c start a linux-64 prototype now; d decline | a, user 2026-12-09, with LAPACK corrected to flang-zig's Fortran LAPACK, never C_LAPACK: the user's earlier OpenBLAS decision (2026-12-04) holds (C_LAPACK is an f2c copy of LAPACK 3.9.0 whose .c files missed 2026 Reference-LAPACK fixes, e.g. dbdsqr, dlasd2, dgejsv in v0.3.34; r-zig's Windows R already links flang FLIBS) | after one R ships, as r-zig asked; the exception is named in CONTRACT when built | user |
| D242 | Where upstream zig comes from for D194 (development builds on upstream zig) | a ★ the ziglang.org 0.17.1 release archive, sha256 pinned (index.json: x86_64-linux 3581863e..., aarch64-linux a1546d56...; source 1e89bf06..., the same source r-zig pins), fetched by .github/scripts/fetch-zig.sh into .zig-upstream/ (pixi task fetch-zig), ZIG_BIN in the upstream-zig env; b PyPI ziglang as before | a, user 2026-12-10; validation: an omega sample (zlib, libpng, openssl, glib, icu, protobuf, gdal, poppler x 6 subdirs) compared with the published builds, then one gated upstream-zig CI run (dispatch full + upstream_zig, no publish) | one source across r-zig (PyPI wheel, byte-identical to the archive per their 2026-10-04 check) and flang-pixi (the archive) | user |
| D243 | zig-libiconv extra encodings (r-zig, S8-F23) | a ★ update to 1.18 (conda-forge's) with --enable-extra-encodings, six subdirs, iconvlist count checked in the smoke; b 1.17 + extra encodings | a, user 2026-12-10 | parity with conda-forge's 672 in one step | user |
| D244 | Building with one zig and linking with the other fails on Windows where setjmp is used (S8-F21: conda-forge zig's mingw-setjmp-no-crtimp patch) | a ★ never mix (build and test with the same zig; publish stays conda-forge zig; pkgtest2 uses ZIG_BIN at the next full rebuild); b keep dev on conda-forge zig; c a narrow zig-toolchain workaround so upstream-compiled Windows objects link with conda-forge zig too | c, user 2026-12-10 | fits r-zig's rule (isolated, removable workaround for a conda-forge quirk) | user |
| D245 | r-zig-pixi's proposal (2026-12-11): standardise zig wrapper/toolchain behaviour across libs, r-zig, flang (1 inventory, 2 merge, 3 common decisions per divergence by the three users, 4 one canonical register) | a ★ yes, the register is .github/devdocs/ZIG-TOOLCHAIN.md in libs beside CONTRACT.md, changed by PR, pinned by commit and cited by row id in r-zig and flang; b each repo keeps a copy; c the register in r-zig; d inventory only for now | a, user 2026-12-11 | libs is the hub all three consume; zig-toolchain is ours | user |
| D246 | The shared zig register's 20 menus (r-zig-pixi's merged-register v3, b17/sync/merged-register.md), libs' answers | a ★ match r-zig's user's answers where given, the ★ recommendation elsewhere; b go through each; c only the libs-heavy ones | a, user 2026-12-11; r-zig's user then answered all 20, so libs' answers equal r-zig's: M-1 b (one shared Zig wrapper module NOW), M-2 a (one shared linker-arg table), M-3 a (a conda-forge-only setjmp link shim built in rzig and shared with libs, then libs publishes with upstream zig: supersedes D244 c), M-4 (verified, no workaround), M-5 a (wrapper maps -lsynchronization to the API-set import lib), M-6 a (wrapper -g0 + strip on links without -g: --strip-debug ELF/Mach-O, -s COFF, plus NOICF), M-7 a (COFF object name = the -o basename: replaces our fixed zig-libs.obj, m0 D22), M-8 a (wrapper prefix maps for env, build prefix, zig lib dir, zig cache, source dir), M-9 a (SOURCE_DATE_EPOCH fixed per release: replaces D232's constant), M-10 modified (canonicalized .conda, --exclude-newer at release time, scripted build-cache delete, as one shared Zig tool linking zig-zstd: supersedes D234 a), M-11 a (shared bindcheck after every macOS link), M-12 a (rzig's macho-exports as a shared tool), M-13 a (no rattler relink on macOS, relative rpaths, tripwire, shared ad-hoc signer later), M-14 a (one shared floor check: weak imports, minos, glibc ceiling), M-15 a (record the macOS SDK difference), M-16 c (unset ZIG_LIBCXX in every wrapper, no mirrors, allowlist tripwire), M-17 a (upstream zig for all three releases, sha256-pinned, provenance file per package, after the setjmp shim: supersedes D194 a's conda-forge publish leg), M-18 a (ignore_run_exports wherever conda-forge zig is a build dependency), M-19 a (drop every -mtune= and =native), M-20 a (private caches per recipe build, keyed shared cache for end users, pre-warm before CMake) | one shared toolchain behaviour across the three repos | user |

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

**S8-F7 I (r-zig-pixi, 2026-12-08), consumer-side facts for CONTRACT §6.**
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
B16-D77) with a "shared by design" exception to CONTRACT §2. Opt-in:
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

**S8-F22 I (flang-pixi, 2026-12-10; their docs/16, 17, 19 §6a.5, docs/10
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
(libiconv-v2.c) now checks the encoding direction too ("café" ->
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
M-17 and M-20 stay as D246 (★ a), with this evidence sent to flang-pixi.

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
