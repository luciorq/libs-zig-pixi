# slice5: libraries that remove Windows workarounds for CRAN packages

Brief written 2026-12-04 on top of main cdd2500 (slice 4 published
2026-12-02, release record PR #17). Interface: CONTRACT.md. Previous
record: slice4/PLAN.md (D136-D144, S4-F1..F10). Decisions here continue
at D145; findings are S5-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal (user, 2026-12-04)

"Go ahead with libs that enable more CRAN packages to build." The aim is
parity with Linux and CRAN builds and the fewest surprises for R users:
the libraries whose absence made CRAN packages carry Windows-only
workarounds (prebuilt downloads at install time, bundled copies, an
external installer), built with the zig toolchain the same way on
win-64 and win-arm64.

## Demand evidence (S5-F1, S5-F2)

**S5-F1 V. CRAN on Windows is complete through Rtools45, so the gap is
r-zig users, not CRAN (2026-12-04, gamma).** CRAN's packages.rds:
25,912 packages, 5,716 with NeedsCompilation yes. Only 46 of those have
no R 4.6 Windows binary, 21 of them OS_type unix. r-release-windows
check results for the compiled packages: 5,486 OK, 129 NOTE, 3 WARNING,
44 ERROR, 3 FAILURE. CRAN reaches that through Rtools45 (456 .pc files
in build 6768) and the r-windows/rwinlib downloads. An r-zig user
(libc++, both arches) cannot use either (slice4 goal 1: Rtools' C++
libraries are libstdc++; there is no arm64 download for most bundles).
Files: /data/gamma/luciorq/workspaces/temp/libs-zig-pixi/demand/
(analyze.R, sysreq_counts.csv, compiled_no_win_binary.csv).

**S5-F2 V. What CRAN packages link on Windows that we do not ship
(2026-12-04).** Read from r-zig-pixi's extraction of the Windows build
files of 6,233 compiled CRAN + Bioconductor 3.23 packages
(b15/cran-scan/files, made 2026-11-30; script demand/winlibs.R and
excl.R; Makevars.ucrt over Makevars.win, configure.ucrt over
configure.win, plus tools/winlibs.R; comment lines dropped). Counting
`-l` names and `pkg-config` names, without the 8 packages whose GDAL
fallback link line copies Rtools' whole GDAL closure (sf, terra,
gdalraster, ...; with pkg-config they take our zig-gdal), and without
what zig-* already provides. Packages per library, 2 or more:

| Library (Rtools45 version) | Packages | Today on Windows |
|---|---|---|
| cairo 1.18.4 + pixman 0.46.4 + fontconfig 2.17.1 | Cairo, magick, rsvg, unigd (gdtools via bundle) | Rtools / bundles |
| glib/gobject/gio/pango/gdk-pixbuf/ffi/intl | magick, rsvg, RcppCWB | Rtools / bundles |
| openjpeg 2.5.4, lcms2 2.18 | magick, opencv, pdftools, tesseract | Rtools / bundles |
| poppler 26.01.0 | pdftools (+ GDAL's PDF driver) | bundle |
| ImageMagick 7.1.2 | magick | bundle; on win-arm64 r-zig installs magick from its bundle (r-zig b15 index (c)) |
| JAGS (jrmath, jags) | neojags, pexm, RoBMA, RoBSA (+ rjags, runjags) | external JAGS installer |
| COIN-OR Clp 1.17 / CoinUtils 2.11 / SYMPHONY 5.6.17 | coinclp, pcaL1, Rsymphony | Rtools |
| ZeroMQ (Rtools git 900a548) | clustermq, pbdZMQ, rzmq | bundle |
| libarchive 3.8.5 | archive, rswipl | Rtools / bundle |
| MariaDB client 3.2.7 | RMariaDB, RMySQL | bundle |
| ffmpeg 61 | av, AV1R | bundle |
| ICU 77.1 | stringi, charr | bundled ICU in stringi |
| libuv 1.51.0 | fs, httpuv | bundled copy |
| tesseract + leptonica | tesseract | bundle (Rtools has none) |
| QuantLib 1.32 | RQuantLib | bundle |
| not planned: OpenCL, Vulkan, MPI (msmpi), JVM, V8, CUDA, OpenBLAS (2026-12-04, option 1) | | |

r-windows/bundles downloads (the "workaround" signal; 37 packages name
it): av, bigrquerystorage, cld3, clustermq, curl, fluidsynth, gdtools,
gert, gifski, ijtiff, IP, jqr, magick, marcxmlr, mongolite, opencv,
openssl, pdftools, protolite, ragg, redux, RMariaDB, RMySQL, RPostgres,
RQuantLib, rsvg, rzmq, sodium, ssh, systemfonts, tesseract, textshaping,
tfevents, V8, webp, xml2. Already covered by zig-*: curl, gert, ijtiff,
jqr, marcxmlr, openssl, protolite, cld3, tfevents, ragg, systemfonts,
textshaping, redux, RPostgres, sodium, ssh, webp, xml2. Left: zeromq,
MariaDB, cairo, poppler, ImageMagick, tesseract, opencv, ffmpeg,
QuantLib, grpc, fluidsynth, librsvg, V8, gifski (Rust).

r-zig-pixi's own data (b15/libs-windows-demand-index.md, 2026-12-04):
no CRAN-wide Windows run; its Windows stress (51 targets) has no row
failing for a missing library; magick (win-arm64) and arrow are the
open rows.

## Scope (D145)

| ID | Decision | Options | Chosen | Reason | Who |
|---|---|---|---|---|---|
| D145 | Libraries in slice 5 | A * group 1: libzmq, libarchive, mariadb-connector-c, mimalloc; group 2: pixman, fontconfig, cairo, lcms2, openjpeg, poppler. B group 1 only. C group 2 only. D ImageMagick now (needs group 2 first) | A, dated 2026-12-04 | group 1: small closures on zig-* we already have, each removes a bundle download (clustermq/rzmq, archive, RMariaDB) or finishes Arrow (D142). Group 2: the graphics foundation every later item needs (ImageMagick, librsvg, tesseract, GDAL PDF), plus pdftools and Cairo/unigd/gdtools now | my default, under the user's go-ahead 2026-12-04 (user may revisit) |
| D146 | Versions | A * Rtools45 6768's where it ships the library (pixman 0.46.4, fontconfig 2.17.1, cairo 1.18.4, lcms2 2.18, openjpeg 2.5.4, poppler 26.01.0, libarchive 3.8.5, mariadb-connector-c 3.2.7 -> newest 3.x if 3.2.7 does not build with OpenSSL 3.6), libzmq 4.3.5 (Rtools: a git snapshot), mimalloc as Arrow 26's pin; B newest upstream | A, dated 2026-12-04 | D9/D140: CRAN's Windows checks build against Rtools45 | my default |
| D147 | Crypto/TLS backends | A * zig-openssl everywhere (libarchive's hashes, mariadb TLS, zmq's CURVE through zig-libsodium as Rtools); B Rtools' nettle for libarchive, schannel for mariadb | A, dated 2026-12-04 | D130/D141: what Linux, macOS and conda-forge use; one crypto library in the closure | my default |
| D148 | cairo's font backends | A * as Rtools: FreeType + fontconfig + win32 (DirectWrite) surfaces, with the fontconfig config-file question settled first (S5 open item 1); B win32 fonts only, no fontconfig | A, dated 2026-12-04, with Rtools' built-in fallback config (S5-F3) | parity with Linux and Rtools (font matching by name through fontconfig); B would change which font R users get | my default (user may revisit) |
| D149 | zig-cairo version and features against r-zig's own cairo (S5-F4) | A * cairo 1.18.6 (R's own winCairo.dll version, newer than Rtools' 1.18.4) with the features Rtools' has for packages: FreeType + fontconfig + win32/DirectWrite + png + zlib, image/PDF/PS/SVG/script surfaces; B Rtools' 1.18.4 | A, dated 2026-12-04 | one cairo version across R's devices and packages; packages (Cairo, unigd, magick; not gdtools on Windows, S5-F14) call cairo's FreeType API, which R's own build leaves out because R picks fonts through GDI | my default (user may revisit) |
| D150 | mimalloc in zig-arrow (D142 follow-up; S5-F5) | A * patch Arrow's ThirdpartyToolchain.cmake to take zig-mimalloc through pkg-config as mimalloc::mimalloc, then ARROW_MIMALLOC=ON; B ARROW_MIMALLOC_URL at the same v3.4.1 tarball plus the TLS-callback patch inside Arrow's ExternalProject; C keep MIMALLOC off | A, dated 2026-12-04 | A: one mimalloc build with one patch, tested on its own; B builds and patches it a second time inside Arrow; C keeps R's arrow on the system allocator, unlike CRAN's libarrow | user |
| D151 | Stale host prefix after a failed build (S5-F6) | A * drop `--no-build-id` from pixi.toml's build and build-toolchain tasks, so each build gets a fresh timestamped work dir (failed dirs stay under $LIBS_ZIG_OUT/bld until cleaned by hand); B a not_exists guard on the other triple's sub-prefix in every recipe's package_contents test; C keep as is, clean bld/ by hand after a failure | A, dated 2026-12-04 (r-zig-pixi had not seen the effect; done in pixi.toml) | A removes the cause in one place; no record says why --no-build-id was chosen (it is in the first commit, 59f7431); a cleanup step that runs rm -rf on a variable-built path is against the session rules, so it is not an option; B touches every recipe (a recipe change rebuilds and republishes the package) | user |
| D152 | fontconfig's compiled-in fallback on Windows: the `Cannot load default config file` line and no generic aliases ("sans-serif" matched a CJK font, MingLiU_HKSCS-ExtB; S5-F8, S5-F10) | A keep upstream's behaviour (as Rtools45); B * patch the fallback config: no message when FONTCONFIG_FILE is unset and no fonts.conf exists, plus generic aliases as R's own Windows devices use them (sans-serif Arial, serif Times New Roman, monospace Courier New; windowsFonts() defaults); C ship a fonts.conf with the aliases and have r-zig set FONTCONFIG_PATH (contract change) | B, dated 2026-12-04; cross-OS font set as D154 | B: the fewest surprises and parity with CRAN's Windows binaries (S5-F11: no stderr line; gdtools maps sans/serif/mono to Arial, Times New Roman, Courier New); fonts dirs and cache as A; C couples a run-time file to r-zig | user |
| D153 | `zig cc -E ... -c` compiles instead of preprocessing (meson cc.preprocess; S5-F8) | A * recipe patch in zig-fontconfig now; fix in zig-toolchain's wrapper (drop -c when -E is present) at the next zig_toolchain bump; B fix the wrapper now (bumps zig_toolchain, rebuilds and republishes every package) | A, dated 2026-12-04 | one recipe hits it today; the wrapper fix belongs in the next full rebuild; finding sent to r-zig-pixi | my default |
| D154 | One set of fonts that behaves the same on every OS (user 2026-12-04: "how can we make sure that there is a group of fonts that are the same across OS's"; R should behave the same everywhere through r-zig) | a metric-compatible aliases only (Arial / Liberation Sans / Arimo / Helvetica: same text widths, different glyphs); b * one bundled OFL font set (e.g. Liberation Sans/Serif/Mono or the Croscore Arimo/Tinos/Cousine) as a conda package on all six subdirs, which every fontconfig (ours on Windows, conda-forge's on linux/macOS) and R's cairo devices prefer for the generic names: identical glyphs and metrics; c leave the OS fonts | b, plus system fonts stay selectable (user 2026-12-04: "one font set everywhere, with the option of selecting system fonts"): the generic names (sans, serif, mono and their CSS forms) resolve to the bundled set on every OS; an explicit family name (Arial, Helvetica, ...) still reaches the OS font; an opt-out switch is r-zig's. Built in a later slice (D158, D159), not in slice 5 | b is the only option that gives the same plot on every OS; the D152 fallback lists Liberation/Arimo/... after the Windows core fonts so b can take over without another fontconfig change | user |
| D155 | unigd links -ltiffxx (libtiff's C++ stream API), zig-libtiff ships none (S5-F14) | A * build libtiffxx in zig-libtiff (-Dtiff-cxx=ON, libc++; same version, recipe changed: build number bump and republish of zig-libtiff); B ask r-zig to drop -ltiffxx for unigd (a consumer-side patch); C leave unigd unsupported | A, dated 2026-12-04 | A: unigd links as on CRAN with no package-side change, Rtools45 ships libtiffxx; the cost is one republish | user |
| D156 | Arrow's CMake export lacks mimalloc (S5-F19) | A * leave it; arrow.pc is the supported interface (CONTRACT: consumers use pkg-config); B extend patch 0002 so ArrowConfig.cmake finds mimalloc for consumers; C write -lmimalloc into the export (no -L for consumers, fragile) | A, dated 2026-12-04 | every consumer we serve (R's arrow) reads arrow.pc; B grows the Arrow patch for no current user | my default |
| D157 | fontconfig 2.17's implicit-init warning (S5-F21) | A * no patch: as linux and conda-forge, only for consumers that call cairo-ft before any fontconfig call; B patch zig-fontconfig to drop that fprintf; C patch zig-cairo to create the fontconfig config on first cairo-ft use | A, dated 2026-12-04; revisit with B if the r-consumer runs of Cairo/unigd show the line | parity with linux (the same line appears there); no consumer seen with it yet | my default |
| D158 | Which font set D154 bundles | a * Liberation 2.1.x (Sans/Serif/Mono; OFL-1.1): metric-compatible with Arial / Times New Roman / Courier New, so text widths match CRAN's Windows binaries and D152; not on conda-forge (S5-F25), we package it; b Croscore Arimo/Tinos/Cousine (Apache-2.0 / OFL; same metrics, newer hinting, also not on conda-forge); c DejaVu (already on conda-forge as part of fonts-conda-ecosystem; its metrics match none of the Windows/macOS defaults) | a, user 2026-12-04 (r-zig-pixi agrees, S5-F26) | a keeps Windows layouts unchanged and is what most linux distros ship for Arial/Times/Courier | user |
| D159 | Where and when D154 is built | a * a later slice: libs-zig-pixi packages the fonts (one noarch package) and zig-fontconfig's fallback lists them first and finds their dir; r-zig wires fonts.conf on linux/macOS, private font loading (AddFontResourceEx FR_PRIVATE) for the GDI devices on Windows, and the system-fonts switch (its build 16+); slice 5 ships as is (D152's fallback already falls through to the Windows core fonts) ; b add it to slice 5 now (holds the slice-5 PR for a new package, a fontconfig rebuild and another VM round) | a, 2026-12-04, my default | the fontconfig change for the font dir and the reorder are one rebuild in the fonts slice; slice 5 is tested as it stands | my default |
| D160 | `SHGetFolderPathA failed` from zig-fontconfig's Windows fallback when the process has no USERPROFILE (S5-F28) | a * patch fcxml.c (0004): skip WINDOWSUSERFONTDIR and the LOCAL_APPDATA cache dir quietly when the lookup fails, as a missing <dir> is silent elsewhere; the fallback's xdg <cachedir> takes over; b let the recipe test tolerate the line (R users in a minimal environment, e.g. a service or a sandboxed CI step, would still see it); c fall back to %LOCALAPPDATA% / %USERPROFILE% (both unset in the same environments) | a, 2026-12-04 | same aim as D152 (no stderr line where CRAN's binaries print none); fonts still come from C:\Windows\Fonts | my default |

Later slices (not this one; ranked by packages enabled and the pain
they remove): ImageMagick 7.1.2 with a delegate set chosen against
Linux/CRAN (needs glib/pango/librsvg decisions); tesseract + leptonica;
COIN-OR (CoinUtils, Osi, Clp, Cgl, Cbc, SYMPHONY); ICU 77.1 (stringi's
bundled build, Linux uses system ICU); JAGS (research: JAGS loads its
modules at run time, which a static library must replace); ffmpeg;
QuantLib; libuv. Linux/macOS zig-* stays the user's decision (r-zig
backlog N15-18 / W8).

## Open items

1. Closed by S5-F3 (fontconfig's run-time config).
2. Build hosts (user H1 a, 2026-12-03, via r-zig-pixi): builds on
   omega under ~/libs/, Windows checks on the delta win2025 VM and the
   omicron win11-arm VM with their locks; no builds on gamma. Needs an
   ssh agent socket of this session's own.

## Findings

**S5-F3 V. Rtools45's static fontconfig needs no fonts.conf at run time
(2026-12-04, gamma).** `strings` on Rtools45 6768's
x86_64 libfontconfig.a shows its compiled-in fallback config:
`<dir>WINDOWSFONTDIR</dir> <dir>WINDOWSUSERFONTDIR</dir> <dir
prefix="xdg">fonts</dir> <cachedir>LOCAL_APPDATA_FONTCONFIG_CACHE</cachedir>
<cachedir prefix="xdg">fontconfig</cachedir>`, plus an include of the
MXE build tree's etc/fonts/conf.d (ignore_missing, so absent on user
machines). R packages that link it (unigd's Makevars.ucrt: -lcairo
-lpixman-1 -lfontconfig, -DCAIRO_WIN32_STATIC_BUILD) therefore find
the Windows and per-user font folders and cache under
%LOCALAPPDATA%\fontconfig\cache, without alias rules. magick sets
FONTCONFIG_PATH only for its macOS autobrew build (cran/magick
R/init.R). zig-fontconfig copies this: default fonts WINDOWSFONTDIR and
WINDOWSUSERFONTDIR, cachedir LOCAL_APPDATA_FONTCONFIG_CACHE, and no
build-tree include path (no host paths in the package, CONTRACT).

**S5-F4 V. r-zig's R already builds cairo with zig on Windows, for
grDevices only (2026-12-04; r-zig-pixi-ed, read in
../r-zig-pixi/zigbuild/cairo.zig).** cairo 1.18.6 from the release
tarball, built by zig without meson into winCairo.dll on both arches:
image, PNG, PDF, PS and SVG surfaces, the Win32 (GDI) font backend and
DirectWrite (1.18.6 does not build for Windows without it); no FreeType
or fontconfig (cairoFns.c's FreeType branch is !_WIN32); pixman, libpng
and zlib from conda-forge. zig-cairo is for packages, which do use
cairo's FreeType API, so it keeps Rtools' FreeType + fontconfig set and
takes R's 1.18.6 (D149). The two never meet in one link: winCairo.dll
is R's, a package's cairo is in its own DLL. pixman: R's winCairo.dll
imports conda-forge's pixman 0.46.4 DLL (win-64 h5112557_3, win-arm64
hf7d560f_3), the same version as zig-pixman 0.46.4; packages get the
static zig-pixman (no MSVC import libraries, r-zig b13-slice2 F1).
r-zig-pixi-ed agreed 2026-12-04: nothing to change on either side.

**S5-F5 V. Group 1 builds and its Windows smokes (2026-12-04, omega;
pixi.lock sha256 8849a4ea...; four parallel builders, logs under
omega:~/libs/b-<name>/logs/).** Each recipe builds for win-64 and
win-arm64 and passes its recipe test on linux. Smoke executables were run
on the delta win2025 VM (x64, Windows Server 2025 26100) and the omicron
win11-arm VM (arm64, Windows 11 26300), copies and SHA256SUMS in
/data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s5/smoke-g1/:
- zig-mariadb-connector-c 3.2.7: OK on both. TLS OpenSSL 3.6.0; 11
  built-in client plugins (mysql_native_password, mysql_old_password,
  caching_sha2_password, sha256_password, client_ed25519, dialog,
  mysql_clear_password, auth_gssapi_client, pvio_socket, pvio_npipe,
  pvio_shmem) found with the plugin dir pointing at a missing directory;
  connect to a closed port fails with 2002 in 2 s. Patches: ref10's
  crypto_sign_keypair/crypto_sign_open/crypto_verify prefixed ma_
  (they clash with zig-libsodium's), and ed25519_common.h's include path
  (3.2.7 does not build ed25519 built-in without it; 3.4 has the fix).
  mariadb_version.h's MARIADB_PLUGINDIR (host prefix) rewritten to "".
  libmariadbclient.pc (RMariaDB/RMySQL's name) and libmariadb.pc.
- zig-libzmq 4.3.5: OK on both, including clustermq's own Makevars.win
  link line. CURVE through zig-libsodium; select poller, IPC off and
  DRAFT off (as Rtools45). Patch: upstream's rdtsc branch for mingw
  aarch64 (clock.cpp; reads PMCCNTR_EL0, which runs in user mode on the
  arm64 VM). pbdZMQ builds its own bundled libzmq.dll on Windows and does
  not use pkg-config, so zig-libzmq serves clustermq and rzmq.
- zig-mimalloc 3.4.1 (Arrow 26.0.1's pin, Arrow's mimalloc_ep options,
  MI_OVERRIDE off): OK on both; mimalloc's thread count returns to 1
  after 4 worker threads exit. Patch: the TLS callbacks and CRT init hook
  use `__attribute__((section(".CRT$XL?"), used))` under mingw; upstream's
  MSVC-only `#pragma const_seg`/`/INCLUDE` are ignored by clang for
  *-windows-gnu, so a static build never saw thread or process detach.
  Arrow 26 cannot take an external mimalloc (ThirdpartyToolchain.cmake:
  vendored only; the one hook is ARROW_MIMALLOC_URL), see D150.
- zig-libarchive 3.8.5: OK on both, after a smoke fix. All round trips
  pass on Windows: tar with gzip, bzip2, xz, lz4 and zstd, zip, zip
  AES-256 (CNG; a wrong passphrase is refused), xar (libxml2), 7-Zip, and
  mtree md5/sha1/sha256/rmd160/sha512 (OpenSSL 3.6.0 digests); the
  build without -DLIBARCHIVE_STATIC (as CRAN archive compiles) passes
  too. The first run's FAIL was the smoke's: archive_version_details()
  prints libiconv/ only under HAVE_LIBCHARSET, which only autotools sets,
  never libarchive's CMake build (archive_version_details.c:500-511,
  build/cmake/config.h.in:727); libarchive.a does call libiconv_open.
  The smoke now reads a ustar whose name is ARMSCII-8 with
  hdrcharset=ARMSCII-8 (no Windows code page, so only iconv converts it)
  and gets UTF-8 d4 b1 d5 a1 .txt. The builder's other findings: the
  OpenSSL digest probes link only libcrypto.a and silently fell back to
  CryptoAPI without RIPEMD-160 until CMAKE_EXE_LINKER_FLAGS gave them the
  system libraries; -lcharset dropped (libiconv.a already defines
  locale_charset); rswipl hard-codes -lnettle and will not link against
  zig-libs (consumer-side, D147 keeps OpenSSL).

**S5-F6 V. A failed build can leak into the next subdir's package
(2026-12-04, omega, zig-lcms2 builder; ~/libs/b-lcms2/logs/try2/).**
With `--no-build-id` (pixi.toml's build task) rattler-build reuses one
host-prefix path for both subdirs. After a failed win-arm64 build, the
next win-64 build packaged the leftover aarch64 headers, liblcms2.a and
lcms2.pc next to its own files, and its recipe test passed. A clean
prefix fixed it. CI is not affected as far as seen: each cross leg is
one subdir on a fresh runner and a failed recipe ends the leg (I).
Options: D151.

**S5-F7 V. openjpeg 2.5.4 and lcms2 2.18 (2026-12-04, omega).** Both build
and pass the recipe test for both subdirs; smokes linked, not yet run on
Windows. openjpeg: GitHub tag archive (no source asset), library only
(no codec tools, so no png/tiff/lcms2), Win32 thread pool (MUTEX_win32;
same thread imports as Rtools45's libopenjp2.a), headers in
include/openjpeg-2.5, Cflags -DOPJ_STATIC (openjpeg.h dllimports
otherwise). lcms2: meson, library only (no utils, fast-float or threaded
plugins), lcms2.pc reduced to -llcms2 (meson wrote -lm -pthread; llvm-nm
shows only kernel32 locking: critical sections, CreateMutexA); build.sh
fails if HasTHREADS ever turns 0 (CMS_NO_PTHREADS would also drop the
Windows locks). Upstream leaves IsIdentity, Type_MHC2_Dup and
Type_VideoSignal_Dup global in cmstypes.c (as Rtools'); kept.

**S5-F8 V. zig-fontconfig 2.17.1 (2026-12-04, omega).** Builds and passes
the recipe test for both subdirs (meson; gperf and python at build time;
NLS, tools, tests, docs, cache-build, iconv and fontations off; expat XML
backend). Compiled-in fallback config as Rtools45's (S5-F3), with a
relative conf.d include instead of Rtools' MXE build-tree path; strings
finds no build or install path. Patches: (1) src/meson.build gives the
internal pattern library `-DFcPublic=__declspec(dllexport)` on every
Windows build: a control build without the patch fails pkgtest
--no-dllexport; (2) meson's cc.preprocess runs `<cc> -E -P -xc ... -c`,
and `zig cc` takes the last mode flag, so it compiles instead of
preprocessing (`zig cc -E -P -xc -c` compiles; without -c it
preprocesses): the patch uses a custom_target without -c (D153).
Run-time behaviour on Windows with no fonts.conf (source reading, not yet
run): FcInit looks for <exe dir>\fonts\fonts.conf (R: <R>\bin\x64\fonts),
prints `Fontconfig error: Cannot load default config file: No such file:
(null)` once per process on stderr, then loads the fallback
(C:\Windows\Fonts and the per-user font folder, cache in
%LOCALAPPDATA%\fontconfig\cache). Rtools45's libfontconfig.a has the same
code path, so CRAN's Windows binaries print the same line (I). NLS off
only leaves rule-set descriptions untranslated. D152.

**S5-F9 V. zig-pixman 0.46.4 (2026-12-04, omega).** Builds and passes the
recipe test for both subdirs, no patch (meson; tests, demos, gtk, libpng,
openmp off; -Dtls=enabled so a missing TLS fails instead of falling back).
SIMD: x86_64 MMX, SSE2, SSSE3 with run-time cpuid (pixman-x86.c's
__get_cpuid under __GNUC__); aarch64 A64 NEON, always on (no detection
needed). Native `__thread` TLS (.tls section, _tls_index), no emutls or
pthread symbols. pixman-1.pc equals Rtools45's apart from the prefix
(`-lm -pthread`). Smokes linked; NEON results and the 4-thread TLS check
wait for the VM runs.

**S5-F10 V. Group-2 smokes on Windows, first four (2026-12-04; delta
win2025 VM x64 and omicron win11-arm VM arm64; executables and
SHA256SUMS in /data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s5/smoke-g2a/).**
- pixman: OK on both (NEON on arm64, SSE2/SSSE3 on x64, 4 threads; largest
  channel difference 1).
- lcms2: OK on both (sRGB<->Lab within dE 0.015, profile save/reopen,
  4 threads x 20 contexts).
- fontconfig: OK on both, with two R-user-visible effects of the
  compiled-in fallback (no fonts.conf): stderr `Fontconfig error: Cannot
  load default config file: No such file: (null)`; and no alias rules, so
  "sans-serif" matched MingLiU_HKSCS-ExtB (C:/WINDOWS/fonts/mingliub.ttc,
  a CJK font) on both systems, while "Arial" matched arial.ttf. 851 / 843
  fonts scanned; cache in %LOCALAPPDATA%\fontconfig\cache. Two XDG dirs
  resolve to <current drive>:/usr/local/share/fonts and /usr/share/fonts
  (harmless, missing). D152 is widened to the aliases.
- openjpeg: crashes on both with 0xC0000005 before any output; sent back to
  its builder.

**S5-F11 V. What CRAN's Windows binaries do with fonts today (2026-12-04,
delta win2025 VM; CRAN R 4.6.2 ucrt and CRAN binaries; r-zig-pixi-ed's
suggestion; log /data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s5/fc-cran/out2.log).**
Cairo 1.7.0: CairoFontMatch() returns NULL for every family with "the R
Cairo package was not installed with font matching capability ...
freetype and fontconfig": CRAN's Windows Cairo has no fontconfig.
gdtools 0.6.0 (through systemfonts): sans -> Arial, serif -> Times New
Roman, mono -> Courier New. No `Fontconfig error` line. So a plain
zig-fontconfig would add both the stderr line and the CJK "sans-serif"
(S5-F10) for R users; D152 B matches what CRAN users see.

**S5-F12 V. zig-poppler 26.01.0 (2026-12-04, omega).** Builds and passes
the recipe test for both subdirs (libpoppler + libpoppler-cpp, Splash
with header-only Boost as zig-thrift/zig-arrow, FONT_CONFIGURATION=win32
as MXE/Rtools45 (no fontconfig), libjpeg, libpng, libtiff, lcms2,
openjpeg; libcurl off (only utils reach it), NSS3/GPGME off (no
signature verification; poppler-cpp has no signature API), glib, Qt,
cairo, utils and tests off; the unstable xpdf headers installed for GDAL
later). Patches: (1) an empty POPPLER_DATADIR no longer scans /cMap etc.
at the drive root (ENABLE_RELOCATABLE would put a DllMain into
libpoppler.a, as Rtools45's has; CONTRACT forbids it); (2) goo/gfile.cc
includes <cstdlib> for _MAX_PATH (aarch64 build error; x86_64 gets it by
accident). No DllMain, no build path, libc++ only. poppler.pc as Rtools45
without libcurl; poppler-cpp.pc Requires poppler iconv. pdftools'
Makevars.win asks pkg-config for `poppler-cpp poppler-data` and copies
poppler_datadir into the package: without a poppler-data module it falls
back to downloading the r-windows bundle, so zig-poppler-data (0.4.12, as
Rtools45) is added to this slice. Smokes linked; not yet run on Windows.

**S5-F13 V. r-zig-pixi's answers on --no-build-id and fonts (2026-12-04,
r-zig-pixi-ed, from its repo at 7701375).** (1) r-zig uses
--no-build-id only in its `conda-package` task (pixi.toml:686-719), added
for a Windows MAX_PATH problem on the retired self-hosted runner; it is
guarded by accident (the task starts with `rm -rf dist/conda ...`, which
also clears bld/, and builds one subdir per run). It had not seen the
leftover-prefix effect and records a backlog row. D151 A is done here:
both pixi.toml build tasks dropped --no-build-id (our builds run on linux,
so MAX_PATH does not apply). (2) Fonts in r-zig today: on linux and macOS
(no quartz; HAVE_AQUA undefined) R's png/jpeg/tiff/svg/cairo_pdf go through
cairo + pango + fontconfig + freetype from conda-forge. Conda envs get
conda-forge's fontconfig and fonts-conda-ecosystem (DejaVu Sans Mono,
Inconsolata, Source Code Pro, Ubuntu) plus the OS fonts; standalone trees
ship the env's etc/fonts without the env font dirs (build.zig
installFontconfig, 4284-4345; FONTCONFIG_PATH in etc/Renviron), so they
use only the OS fonts. On Windows R's devices pick fonts through GDI
(windowsFonts(); winCairo.dll has no FreeType or fontconfig). pdf() and
postscript() use the base-14 AFM metrics everywhere. What sans/serif/mono
resolve to per OS was not measured; r-zig-pixi offers fc-match runs on
omega and omicron. Its view on D154: b is worth doing as an r-zig
decision (build 16 or later): the fonts package (Liberation or DejaVu,
six subdirs, noarch) fits libs-zig-pixi, the config and device wiring is
r-zig's; the Windows half needs private font loading (AddFontResourceEx)
or a cairo-with-FreeType device, because windows(), png(type="windows")
and winCairo do not use fontconfig. a (metric-compatible aliases) is the
cheap step, consistent with D152's fallback. Not agreed; a user decision.

**S5-F14 V. zig-cairo 1.18.6 (2026-12-04, omega).** Builds and passes the
recipe test for both subdirs (meson). Surfaces: image, recording,
observer, mime, tee, win32, script, PS, PDF, SVG; fonts: user, FreeType,
fontconfig, Win32, DirectWrite; PNG functions; cairo-script-interpreter
(as Rtools45). Locks are Win32 critical sections. Patch 0001
(src/meson.build): -DCAIRO_WIN32_STATIC_BUILD also for the C++ source
(cairo-dwrite-font.cpp came out with -export: directives; a control
build fails pkgtest --no-dllexport) and in cairo.pc's Cflags (cairo.h
dllimports the API without it; Rtools45 has it only in Cflags.private).
cairo.pc Libs add -lole32 (CoCreateInstance; link failure without it),
-luser32 and -lc++ (the DirectWrite object uses only the C++ ABI runtime,
no std::__1 symbol, so pkgtest's --libcxx is replaced by --require -lc++
--forbid -lstdc++). Consumers: Cairo 1.7-0's pkg-config branch resolves;
unigd 0.2.0's Makevars.win adds a literal -ltiffxx, and zig-libtiff ships
no libtiffxx (its recipe: "the R packages use the C API only"; unigd is
the only package in the scan that links -ltiffxx), D155. gdtools 0.6.0
does not link cairo on Windows (freetype2 only), so D149's reason names
it wrongly. magick and rsvg need glib, pango and librsvg first (later
slice). The smoke must be re-linked against the D152 fontconfig. Smokes
not yet run on Windows.

**S5-F15 V. D152 in zig-fontconfig (2026-12-04, omega).** Patch 0003
(src/fcinit.c, Windows only): with FONTCONFIG_FILE unset and no fonts.conf
found, the default-config parse runs with error reporting off (it still
sets up the SHGetFolderPathA lookups the fallback's per-user font and
cache dirs need), then the fallback loads without a message; an existing
fonts.conf (even malformed) and a set-but-missing FONTCONFIG_FILE still
report errors. The fallback config gains <alias binding="same"> rules:
sans -> sans-serif, mono -> monospace; sans-serif: Arial, Liberation Sans,
Arimo, Helvetica, DejaVu Sans; serif: Times New Roman, Liberation Serif,
Tinos, Times, DejaVu Serif; monospace: Courier New, Liberation Mono,
Cousine, Courier, DejaVu Sans Mono. Both subdirs rebuilt (build number 0,
not yet published), recipe test passes, strings shows no build path. The
smoke now captures stderr and fails on any `Fontconfig error` line.
Windows run pending.

**S5-F16 V. What the generic font families resolve to today, per OS
(2026-12-04, r-zig-pixi-ed's fc-match survey;
/data/gamma/luciorq/workspaces/temp/r-zig-pixi/b15/fonts-survey/results.md).**
| OS | sans / sans-serif | serif | mono / monospace |
|---|---|---|---|
| macOS (omicron, osx-arm64 and osx-64; conda env, standalone tree and inside R alike) | Verdana | Times New Roman | Andale Mono |
| linux-64 (omega, only DejaVu installed) | DejaVu Sans | DejaVu Serif | DejaVu Sans Mono |
| Windows, CRAN binaries (gdtools via systemfonts, S5-F11) | Arial | Times New Roman | Courier New |
| Windows, zig-fontconfig with D152 | Arial | Times New Roman | Courier New |
On macOS conda's fonts.conf has no $PREFIX/fonts, so conda's fonts are
never used there; Helvetica/Arial/Times/Courier resolve to the real
fonts. On linux Helvetica and Arial resolve to DejaVu Sans. Found on the
way (r-zig's, being fixed there): in r-zig's linux standalone tree the
vendored libfontconfig.so.1 has the CI runner's absolute fonts.conf path
compiled in, so etc/Renviron's FONTCONFIG_PATH is ignored, R prints the
`Cannot load default config file` line and every family falls back to
DejaVu Sans. zig-fontconfig has no compiled-in absolute path (S5-F8,
S5-F15). So the three OS families differ today in glyphs and metrics;
only a shared font set (D154 b) makes them equal.

**S5-F17 V. zig-poppler-data 0.4.12 (2026-12-04, omega).** Data only, per
subdir like every zig-* package (CONTRACT 2: everything under
zig-libs/<triple>/; the two packages' data trees are byte-identical),
installed with upstream's CMakeLists (project NONE) into
share/poppler (263 files) with poppler-data.pc moved to lib/pkgconfig and
closed (poppler_datadir=${prefix}/share/poppler, Cflags
-DPOPPLER_DATADIR=... as Rtools45). Licence BSD-3-Clause AND
(GPL-2.0-only OR GPL-3.0-only); COPYING names a COPYING.gpl3 the tarball
lacks. Its recipe test runs pkgtest over pdftools' own query
(`poppler-cpp,poppler-data`), so it needs zig-poppler at test time (a
test `run:` requirement, a first in this repo): build-libs orders it
after zig-poppler. The smoke (a Type0 /UniJIS-UCS2-H text, not embedded)
returns no text without set_data_dir and the Japanese text U+65E5 U+672C U+8A9E U+30C6 U+30AD U+30B9 U+30C8 with it, verified
natively on linux against conda-forge poppler; Windows run pending.
build-libs order: zig-mimalloc moved before zig-arrow (zig-arrow now
depends on it, D150).

**S5-F18 V. A rebuilt package with an unchanged file name is silently
stale in shared caches (2026-12-04, omega, zig-cairo builder).**
zig-fontconfig was rebuilt in place for D152 (same build string, build
number 0, new contents). The cairo rebuild then used the old package: its
local channel's repodata.json kept the old sha256 and the shared
~/libs/rattler-cache/pkgs entries held the old libfontconfig.a (no "Times
New Roman"); a private cache then failed with "hash mismatch". Fixed by a
private cache and a fresh index for that build; the stale shared entries
for zig-fontconfig were removed (literal paths). Before publishing, the
release build on CI starts from clean runners, so it is not affected (I).
Rule for the rest of this slice: a package rebuilt in place on omega must
be re-copied by every builder that uses it, with its index refreshed.
zig-cairo was rebuilt against the new fontconfig (both subdirs pass);
its smoke now fails unless cairo-ft's "sans-serif" is Arial.

**S5-F19 V. zig-arrow 26.0.1 build 1 with zig-mimalloc (D150; 2026-12-04,
omega, logs ~/libs/b-arrow/logs/).** Patch 0002 replaces the vendored
mimalloc block of ThirdpartyToolchain.cmake (ExternalProject mimalloc_ep)
with pkg_check_modules(MIMALLOC REQUIRED IMPORTED_TARGET GLOBAL mimalloc),
an alias mimalloc::mimalloc and mimalloc added to arrow.pc's Requires;
-DARROW_MIMALLOC=ON; build.sh stops unless MIMALLOC_FOUND is set and no
mimalloc_ep target exists. Both subdirs build and pass the recipe test;
libarrow.a calls mi_collect/mi_free/mi_malloc_aligned/mi_realloc_aligned/
mi_stats_print_out from libmimalloc.a and holds no copy of mimalloc.
Build strings zig_3bca3fa_1 / zig_6fd7b4f_1 (hash unchanged, build number
1); plan-recipes.py: DIFFERS with build number 0, new with 1. New run
dependency zig-mimalloc >=3.4.1,<3.5.0a0, so zig-mimalloc must reach
universe with or before it (build-libs already orders it first). arrow.pc
Requires gains mimalloc; no .private field. Arrow's CMake export
(ArrowTargets.cmake) does not list mimalloc, so a CMake consumer of static
Arrow would miss mi_* symbols; R's arrow uses pkg-config (D156). Pool
smoke tests/smoke/arrow-pool.cpp (C++20, own link line, not in the recipe
test): copies in /data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s5/smoke-arrow/;
Windows run pending.

**S5-F20 V. Final Windows smoke round (2026-12-04; delta win2025 VM x64
and omicron win11-arm VM arm64, identical results; executables, run.bat
and logs x64.log/arm.log in
/data/gamma/luciorq/workspaces/temp/libs-zig-pixi/s5/smoke-g2b/).**
- openjpeg: OK (J2K and JP2 lossless round trips exact; Win32 thread
  pool, opj_has_thread_support 1, set_threads 1 for encoder and decoder).
- fontconfig with D152: OK; no stderr line; Arial, sans-serif, sans ->
  Arial (arial.ttf); serif -> Times New Roman (times.ttf); monospace,
  mono -> Courier New (cour.ttf).
- poppler-cpp: OK (load, text 'Hello Poppler', Splash render, pixels,
  PNG/JPEG/TIFF writers). poppler prints "No display font for ..." for
  base-14 substitutes the VMs lack (Symbol, ArialNarrow, HelveticaNarrow,
  BookAntiqua, ArialUnicode) through GlobalParamsWin's base-14 table: the
  same code as Rtools45's poppler (FONT_CONFIGURATION=win32) (I). They go
  through poppler's error callback, which pdftools can redirect (not yet
  checked).
- poppler-data: OK (7 CJK code points with set_data_dir, none without);
  the negative control (empty dir) fails as it should.
- libtiffxx: OK (none, LZW and Deflate through TIFFStreamOpen); unigd's
  link shape against zig-cairo/libtiff/libpng/zlib: OK as an exe.
- arrow 26.0.1 build 1: default_memory_pool()->backend_name() is
  mimalloc; SupportedMemoryBackendNames "mimalloc system"; 1M Int64 and
  4-thread allocations OK.
- cairo: one FAIL, the same on both: an antialiased circle-edge pixel
  ff070707 where the smoke wants ff000000; PNG round trip, cairo-ft
  (sans-serif -> Arial, FT), DirectWrite toy font, GDI font, PDF, SVG, PS
  and script surfaces all fine. stderr shows `Fontconfig warning: using
  without calling FcInit()`, an R-user-visible line. Both sent back to the
  cairo builder.

**S5-F21 V. cairo's two smoke failures were the smoke's (2026-12-04).**
(1) The circle-edge pixel (50,70) is partly outside the stroke (corner at
distance 21.02 > 21); conda-forge cairo 1.18.4 on linux gives the same
ff070707; the smoke now samples (49,70). (2) fontconfig 2.17's
`Fontconfig warning: using without calling FcInit()` (fcobjs.c:91) fires
once when a non-builtin object name (cairo-ft's FC_FT_FACE in
_cairo_ft_unscaled_font_create_for_pattern) is looked up before any
config exists; cairo never calls FcInit. conda-forge fontconfig 2.17.1 +
cairo print the same on linux; with FcInit() first nothing is printed.
The smoke now calls FcInit() and builds the pattern with
FcPatternAddString (FcNameParse("sans-serif") parsed as family "sans",
size "serif"). zig-cairo rebuilt for both subdirs (recipe test passes);
the fixed smoke passes on both Windows VMs (s5/smoke-cairo2/). D157.

**S5-F22 V. Independent review of the slice-5 change set (2026-12-04, a
fresh reviewer given the code, not the conclusions).** Fixed: three
tests/r/smoke.R checks that would always fail (clustermq::Q has no qsys_id
argument and its Windows default scheduler LOCAL bypasses ZeroMQ: now a
`workers(1, qsys_id = "multiprocess")` pool; archive_write_files stores
the path as given, so the entry was not "a.txt": now written relative to
its dir; Cairo::CairoFontMatch prints and returns NULL: now
capture.output); on.exit inside chk() blocks ran in the global env: the
new blocks use local(); poppler.pc now names -lc++ (libpoppler.a is C++;
CONTRACT 3's full closure for a C driver), checked by build.sh and the
recipe test (--require -lc++ --forbid -lstdc++); zig-libtiff's C test
forbids -lc++ in libtiff-4.pc; stale --no-build-id comments in zig-lcms2
and zig-libtiff. Not a bug: the reviewer's fontconfig 0003 leak
(FcInitFallbackConfigWithFilter destroys the config itself, fcinit.c:86
in 2.17.1). Kept as is: no install-log grep for the new R packages; the
smokes tell zig-libs from the r-windows bundles by version (rzmq 4.3.5 vs
4.3.4, RMariaDB 3.2.7 vs 3.2.5, pdftools' poppler 26.01.0 vs 26.08,
Cairo's font matching that CRAN's has none of). Open risk: the install
step's 110 minutes now cover nine more source installs, on win-arm64 too.

**S5-F23 V. Final rebuild from the branch state (2026-12-04, omega
~/libs/final/, pixi.lock 8849a4ea).** All 13 slice-5 recipes plus
zig-libtiff build 1 and zig-arrow build 1 built and passed their recipe
tests for win-64 and win-arm64 (26/26 OK, logs/). After the S5-F22
fixes, zig-libtiff, zig-lcms2 and zig-poppler were rebuilt OK (logs2/).
zig-poppler-data then failed with a hash mismatch for zig-poppler: the
in-place rebuild left the old entry in the local repodata.json and the
shared rattler cache (S5-F18 again). After both were removed, it passed
on both subdirs (logs3/). For a published build this cannot happen:
every published rebuild bumps the build number (R15), so the file name
changes.

**S5-F24 I. r-zig's F76 does not touch D152 (r-zig-pixi-ed, 2026-12-04).**
F76 only adds `FONTCONFIG_FILE=${FONTCONFIG_FILE-fonts.conf}` to the
linux/macOS standalone trees' etc/Renviron, so their vendored libfontconfig
loads the tree's fonts.conf instead of the build env's compiled-in path. No
config content or aliases change. The Windows tree ships no fontconfig
config. Generic families on unix remain the OS's (DejaVu on linux;
Verdana/Times New Roman/Andale Mono on macOS, S5-F16), so the cross-OS
font set is still open (D154).

**S5-F25 V. Font packages on conda-forge (2026-12-04, pixi search).** No
Liberation package exists (font-ttf-liberation, fonts-liberation,
liberation-fonts: none). font-ttf-dejavu-sans-mono 2.37 and font-ttf-noto
exist (noarch). So D158 a or b means a recipe of our own.

**S5-F26 I. r-zig agrees with D154/D159 and with Liberation (r-zig-pixi-ed,
2026-12-04; recorded in its b15/DECISIONS.md; r-zig part on its build 16+
backlog).** Requests for the fonts slice: (1) install the files as
conda-forge's font-ttf-* packages do, under $PREFIX/fonts/ (for example
$PREFIX/fonts/liberation); conda-forge's linux fonts.conf already scans
<env>/fonts. This is a noarch package outside CONTRACT 2's
Library/zig-libs/<triple>/ layout, so the fonts slice must add it to the
CONTRACT. (2) If the package ships a fontconfig snippet, make it alias-only,
with no <dir>, so r-zig chooses the dirs each tree scans and its opt-out
can drop the aliases. (3) Tell r-zig the exact lookup zig-fontconfig's
Windows fallback uses to find the font dir, so R's Windows device wiring
uses the same place.

**S5-F27 V. PR #18 CI, r-consumer (run 47437275350, 2026-12-04).**
win-64: 84 of 85 R checks PASS; win-arm64: 82 of 83 (its PostgreSQL
test cluster step is skipped, so the two RPostgres server checks are left
out). Both pass every new slice-5 check (clustermq,
rzmq, archive, RMariaDB, RMySQL, unigd, pdftools, and arrow's mimalloc
pool). The one ERROR on both is the Cairo check's own fault: `plot()` on a
200x100 CairoPNG fails with "figure margins too large" (at 72 dpi R's
default margins need more than 100 px). Reproduced with R's png() on
linux at 200x100; 480x360 works. Fix in tests/r/smoke.R: 480x360, and
the device is now closed even when plot() fails. The Windows VM smoke
(S5-F21) tested the C library, not this R check. pdftools prints
poppler's "No display font" lines for fonts not installed on the runner
(as Rtools45; S5-F20).

**S5-F28 I. zig-fontconfig's recipe test fails on the GitHub Windows
runners (PR #18 run 47437275350, test win-64 and test win-arm64,
2026-12-04).** 13 packages tested on each, 1 failed: zig-fontconfig. Its
smoke saw `Fontconfig error: "memory", line 2: SHGetFolderPathA failed`
and the same for line 3 (zig-cairo's smoke printed both too, but does not
check stderr). Lines 2 and 3 of the compiled-in fallback are
FC_DEFAULT_FONTS (`<dir>WINDOWSUSERFONTDIR</dir>`) and FC_CACHEDIR
(LOCAL_APPDATA_FONTCONFIG_CACHE); fcxml.c prints that error when
SHGetFolderPathA(CSIDL_LOCAL_APPDATA) fails. Matching was still right
(sans/sans-serif Arial, serif Times New Roman, mono Courier New; 865
fonts). Not seen on the delta and omicron VMs (S5-F20) nor in R on the
same runners (r-consumer logs have no Fontconfig line). Cause (I): the
rattler-build test runs the smoke in a reduced environment (HOME is
%SRC_DIR%: font dir %SRC_DIR%/.local/share/fonts), and
SHGetFolderPath expands the registry's %USERPROFILE%\AppData\Local with
the process environment. Fix: patch 0004 (D160); the next CI run is the
check, in the same environment.

**S5-F29 V. On Windows the Cairo R package does no fontconfig matching
(PR #18 run 47452500084, r-consumer win-arm64 and win-64, 2026-12-04;
win-64 failed with the same Cairo line, added in slice11 S11-F10).** With the
S5-F27 fix the plot draws. The check then FAILs with no output:
CairoFontMatch("sans") printed nothing. Cairo 1.7-0's src/cairogd.h
sets USE_CAIRO_FT only when `CAIRO_HAS_FT_FONT && !defined(_WIN32)`, so
a Windows build without -DUSE_CAIRO_FT=1 uses cairo's Win32 font backend.
cairo_font_match() then only warns "not installed with font matching
capability". That is the same as CRAN's binary (S5-F11), so this is
parity, not a defect. This corrects S5-F22's note that "Cairo's font
matching" tells zig-libs from the r-windows bundle: it does not. The check
now draws with CairoPNG (480x360; its title and labels must ink over 100
pixels, read back with png::readPNG), CairoPDF and CairoSVG. The logic
was checked on linux with base png(type = "cairo"), cairo_pdf() and
svg() (1697 dark pixels). Font matching through zig-fontconfig stays
covered by zig-fontconfig's and zig-cairo's recipe tests (cairo-ft:
sans-serif -> Arial). Turning USE_CAIRO_FT on for Windows would differ
from CRAN, so it is left as is.

**S5-F30 I. r-zig round 5 changes how its linux tree finds fontconfig
(r-zig-pixi-ed, 2026-12-04).** The linux standalone tree's TLS stack and
fontconfig get private sonames (.so. -> .rz.). R's cairo module now loads
the tree's fonts.conf itself, so etc/Renviron no longer sets FONTCONFIG_*
(or CURL_CA_BUNDLE). This supersedes the F76 setup in S5-F24. For the
D154 fonts slice: the bundled fonts reach R on linux through the tree's
fonts.conf, which r-zig controls (S5-F26). r-zig build 15 is not yet on
universe.
