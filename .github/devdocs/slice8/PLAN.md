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

- feat-manifest: this record, the manifest (D220).
- feat-toolchain-b4: zig-toolchain build 4, CI test retry (D238 PR 1).
- feat-s8-libs: libltdl, the gpgme stack, zig-xz _2, zig-protobuf _2,
  openssl/netcdf/proj/geos/gdal rebuilds (D238 PR 2).
- feat-cairo-gdi: zig-cairo-gdi, on hold (D221, S8-F2).

## Decisions

| ID | Question | Options (★ = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D218 | Work order while #24 runs | missing R libraries (libltdl, gpgme stack, JAGS research); toolchain build 4 follow-ups; D194 upstream zig for dev builds; ncurses upstream report | all but the upstream report ("No upstream reporting, but document well the findings and solutions"), user 2026-12-08 | | user |
| D219 | r-zig-pixi's requests (2026-12-08 brief): which to start | reproducibility audit ★; GDI-only cairo for Windows; publish the P17 manifest; CONTRACT.md updates | all four, user 2026-12-08 | r-zig's item 1 (R's libraries on linux/macOS) was already on universe (S7-F50) | user |
| D220 | Where the P17 manifest lives | a ★ repo file manifest/universe.tsv, regenerated from universe by a pixi task after each publish, committed in a PR; b publish job attaches it to a GitHub release; c noarch conda package on universe | a, user 2026-12-08 | simple, reviewed, consumers pin a commit | user |
| D221 | Form of the GDI-only cairo for R's Windows device | a ★ separate Windows-only package zig-cairo-gdi (libcairo-gdi.a, cairo-gdi.pc; win32 + image surfaces + png, no FreeType/fontconfig), side by side with zig-cairo; b a build-string variant of zig-cairo with the same names (mutually exclusive); c split zig-cairo's FT/fc backends out of cairo.pc (patching upstream) | a, user 2026-12-08 | R and packages needing full cairo share one env | user |
| D222 | libltdl's compiled-in search path on linux | a ★ libtool's generic `/lib:/usr/lib` (macOS adds /usr/local/lib); b the build machine's ld.so.conf; c multiarch dirs per target; d empty | a | never a build-host property | my default (porter's pick) |
| D223 | libltdl.pc (upstream ships none) | a ★ recipe-written: -lltdl, plus -ldl on linux (glibc 2.17 keeps dlopen in libdl); b none | a | pkg-config is the interface (CONTRACT 3) | my default |
| D224 | libgpg-error's SYSCONFDIR | a ★ neutral non-existent /zig-libs/<dir>/etc (as OpenSSL, D186); b /etc | a | no host config read by accident; relocatable | my default |
| D225 | libgcrypt's fixed /etc/gcrypt/{random.conf,hwf.deny} and fips_enabled | a ★ keep upstream (read only if present); b patch to a neutral path | a | system policy files, harmless when absent | my default |
| D226 | gpgme's gpg lookup; GnuPG itself | a ★ PATH (upstream default), nothing compiled in, no GnuPG shipped, documented; b --enable-fixed-path; c $CONDA_PREFIX/bin first by patch; later maybe zig-gnupg | a | rhdf5 only links it; no build/env path compiled in (r-zig's repro item 2) | my default |
| D227 | how dependent configures find libgpg-error (they run gpgrt-config) | a ★ a build-time gpgrt-config stand-in calling pkg-config (never installed), a zig-toolchain subcommand later; b ship gpgrt-config in bin/ | a | no script with paths in the package | my default |
| D228 | -lpthread/-ldl missing from gpg-error.pc and libgcrypt.pc | a ★ keep the build system's output (D199 a); b add on linux | a | D199: zig links glibc's libpthread/libdl implicitly | my default |
| D229 | libgcrypt assembly | a ★ configure's choice on all six; b --disable-asm on win-arm64 until a native run | a | x18 untouched (grep); CI's native win-arm64 test is the check; revisit on failure | my default |
| D230 | JAGS for rjags/runjags (rjags dyn.loads <moddir>/<name>.so modules and calls libjags' C++ API; runjags builds its own module against -ljags; JAGS needs BLAS/LAPACK; conda-forge jags is linux/macOS only, libstdc++) | a ★ defer: rjags/runjags stay known failures; settle BLAS/LAPACK first, then prototype a shared zig-jags on linux-64; ask r-zig about patching rjags; b shared zig-jags as a documented exception; c static zig-jags plus an rjags patch (loses runjags' module); d leave to conda-forge | a, user 2026-12-08 | no option fits the static rule without BLAS/LAPACK and an r-zig decision | user |
| D231 | Exception to CONTRACT §2 (static only) for a shared zig-jags (libjags, libjrmath, modules; R's Rblas/Rlapack), r-zig's user's preference (2026-12-08: no rjags patch) | a ★ accept, scoped to zig-jags; b decline; c accept after a linux-64 prototype | c, user 2026-12-08 | prove exceptions across DSOs and the Rblas/Rlapack link first | user |
| D231 (final) | zig-jags after the prototype (S8-F8) | a ★ no-go now: linux/macOS use conda-forge's jags (works with r-zig _15; _16 needs R_ZIG_ENV_LIBS=1), Windows rjags/runjags stay known failures; ask r-zig about a shared-libc++ link mode or a zig-built shared libc++, then revisit all three OSes; b go with conda's shared libc++ and the exception list; c drop JAGS entirely | a, user 2026-12-08 | the only working form needs ~10 exceptions and still leaves Windows out | user |
| D232 | Where a fixed SOURCE_DATE_EPOCH is set (S8-F6: openssl's build date, netcdf's __DATE__/__TIME__) | a ★ zig-toolchain activate.sh exports `${SOURCE_DATE_EPOCH:-<one fixed constant>}` (toolchain build 4); b per recipe (openssl, netcdf) | a, user 2026-12-08 | covers every recipe that embeds a date | user |
| D233 | Windows executables' PDB hash (20 bytes per link, S8-F6; flang-pixi saw the same) | a ★ the wrapper adds -s to Windows link steps (executables and DLLs; build 4, with the "strip shipped executables" follow-up); b LDFLAGS=-s in zig-protobuf; c accept | a, user 2026-12-08 | identical bytes, and no unshipped PDB | user |
| D234 | rattler-build's .conda metadata (times, paths, random depends order) | a ★ accept for now: judge reproducibility by the payload (paths.json sha256s, archives); revisit with r-zig's open post-processing menu; b normalise each .conda after the build (flang's canonicalize-conda.py plus sorted depends) | a, user 2026-12-08 | do the same as r-zig once they decide | user |
| D235 | the clang ident in objects changes with conda-forge zig rebuilds | a pin the conda-forge zig build in variants.yaml; b ★ accept and record the resolved zig build per publish (upstream zig after D194 is pinned per platform anyway) | b, user 2026-12-08 | only ident strings change (S7-F5) | user |
| D236 | r-zig's request (2026-12-08): an `xz` executable (with zig-* replacing conda-forge in R's env, macOS has no xz for tar -J; the curl package's configure broke) | a ★ zig-xz build 2 ships xz (static, -s) in the sub-prefix bin/, like protoc (on R CMD's PATH via r-zig); all six subdirs; b the env's $PREFIX/bin (clashes with conda-forge's xz); c a separate zig-xz-tools package | a, user 2026-12-08 | consistent with protoc; no clash | user |
| D237 | Extra rebuilds on toolchain build 4 (a toolchain bump rebuilds nothing by itself: recipes pin zig-toolchain by version) | a ★ openssl + netcdf (build-number bumps; SOURCE_DATE_EPOCH removes their dates, S8-F6); b second source URLs (GitHub releases) for proj, geos, gdal after S8-F10's 502 (a source change needs a bump); c nothing else | a and b, user 2026-12-08 | | user |
| D238 | Order of the next stack | a ★ toolchain build 4 first (PR 1, with the CI test retry S8-F4), the slice-8 packages on top (PR 2: libltdl, gpgme stack, zig-xz _2, zig-protobuf _2, D237 bumps), the manifest after the publish (PR 3); b packages first | a, user 2026-12-08 | packages publish built with build 4 from the start | user |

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
had told r-zig-pixi-ed build 3 and icu _1 were published: corrected to
them the same day.

**S8-F2 V. zig-cairo-gdi 1.18.6 _0 (D221; wt/cairogdi, omega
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
(https://prefix.dev/universe/<subdir|noarch>/repodata_shards.msgpack.zst)"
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
netcdf's __DATE__/__TIME__ in derror.c.o (the toolchain's -Wno-date-time
only hides the warning), (3) Windows .exe: 20 bytes (COFF time,
CodeView GUID, REPRO entry): zig writes a .pdb next to every Windows
executable even with -g0 and hashes it in; -s removes it (0 bytes
differ). Archive members: uid/gid/mtime 0, stable order. Mach-O/ELF
executables (protoc) identical across paths incl. LC_UUID. No compiled-in
build or env prefix in any sample payload; only neutral /zig-libs/<dir>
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
with zig against r-zig-slim _15's libRblas.so/libRlapack.so (Fortran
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
deletable since the merge (main pins *_15).
