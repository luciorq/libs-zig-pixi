# Slice 12: the next-build backlog and the reproducibility bugs

Branch: feat-slice12. Decisions continue at D334; findings are S12-F1
onward.

## Why

Items left "for each package's next build number" and the
reproducibility bugs found after upload (slice11 S11-F6, S11-F8), done
in one slice (user 2026-12-24, "Implement everything in your backlog"):

- canonicalize.sh: the rendered recipe's LIBS_ZIG_CACHE value and the
  build-id suffix of the build paths (r-zig-pixi just-works measurement,
  2026-12-23).
- zig-libheif: heif_version.h and libheif-config.cmake record the build's
  host prefix (linux-64, osx-arm64, win-64).
- zig-librsvg: librsvg-2.0.pc link-word order (linux-64, win-64), win-64
  librsvg-2.a.
- zig-imagemagick: link-word order of its four .pc files (linux-64,
  win-64).
- zig-aom, zig-x265: win-64 libaom.a and libx265.a.
- zig-libssh: linux-64 kex.c.o, one of two objects across whole builds
  (S8-F59 again).
- zig-freetype: a second source url (slice11 S11-F10).
- zig-openblas: win-64 openblas.pc without `-defaultlib:advapi32`
  (slice11 S11-F4).
- The non-ASCII comments and labels left by slice10 S10-F36.

Added during the slice (user 2026-12-24, "Update everything and review
all docs ... DO everything that sounds hard now"):

- An upstream audit of all 97 recipes (S12-F13 to S12-F22): 40 libraries
  move to a security release, most leaving Rtools45 parity (D355-D424,
  D433); every dependent whose run_exports pin excludes a new version is
  rebuilt at its next build number.
- zig-unixodbc 2.3.14, new, for CRAN's odbc on linux and macOS
  (D425-D432, S12-F23).
- A fact-checked pass over README, CONTRACT, CONVENTIONS, DESIGN and
  ZIG-TOOLCHAIN.md, then their update for the new versions.

## Decisions

| id | question | options | chosen | why | who |
|---|---|---|---|---|---|
| D334 | canonicalize.sh and the rendered recipe's LIBS_ZIG_CACHE value and build-id suffix (r-zig-pixi just-works, 2026-12-23: shared-cache and fixed-work-dir builds differ from a plain build only in info/recipe/rendered_recipe.yaml) | a * map both to fixed text, from each package's next build (no rebuild for it alone); b keep, record as a metadata-only difference | a, user 2026-12-24 ("Implement everything in your backlog": the recommended option) | local, CI and warm builds give the same .conda bytes; D96 ignores the file, so publishing is unaffected either way | user |
| D335 | r-zig build 19 packages in gamma's per-user rattler cache (r-zig-pixi asked, 2026-12-22) | a * leave them to the r-zig sessions; b remove them here | a, user 2026-12-24 (the recommended option) | gamma's cache is shared with other sessions; libs builds do not use r-zig packages (r-consumer pins its own build) | user |
| D336 | Canonical form for the build-dir name: the default build's rattler-build_<name>_h<hash> or the --no-build-id rattler-build_<name> (S12-F5) | a * keep the default's (map the no-build-id dir to it); b drop _h<hash> from both (map $out/bld/rattler-build_<name>_h<hash> to /out/bld/rattler-build_<name>) | a, default (user mandate 2026-12-24) | a plain local build and the pixi build task (no --no-build-id) keep the bytes they give today; b would change the canonical bytes of every default build | default |
| D337 | How to make a LIBS_ZIG_CACHE build equal a plain build (S12-F5) | a * remove the rendered LIBS_ZIG_CACHE line with a --map whose OLD is the line with its surrounding newlines; b --map the value to /zig-cache (the line stays, plain builds have none); c always set LIBS_ZIG_CACHE so every build has the line; d stop passing it through build.script.env (95 recipes, bumps) | a, default (user mandate 2026-12-24) | the decision (user 2026-12-24) asks for a plain build's bytes; b leaves the line, c changes the plain canonical form and cache behaviour, d needs every recipe bumped; a needs no core change | default |
| D338 | LIBS_ZIG_CACHE value form in OLD (S12-F5) | a * literal env value, refused unless [A-Za-z0-9_./+-]+; b resolved with pwd -P | a, default (user mandate 2026-12-24) | rattler-build records the value as the build got it (a resolved path would not match a relative or symlinked one); other characters may be YAML-quoted, and '=' would end OLD | default |
| D339 | Build-dir hash source (S12-F5) | a * the package file name's build string zig_<hash>_<n> (every recipe's build.string), 'h' prefix; b read the rendered recipe's hash: block (needs unpacking in the script) | a, default (user mandate 2026-12-24) | no extraction in shell; a package with another build string gets a stderr note and no --no-build-id map | default |
| D340 | How to remove the build path from LIBHEIF_PLUGIN_DIRECTORY in heif_version.h (S12-F6) | a * -DPLUGIN_DIRECTORY= (empty; upstream handles an empty value, plugins_unix.cc/plugins_windows.cc); b a relative value such as lib/libheif; c sed the header after install | a, default (user mandate 2026-12-24) | Plugin loading is off, so the macro is never used. Empty is a value upstream supports, and a CMake option needs no post-processing (simplicity first). | default |
| D341 | How to fix the absolute codec archive paths in libheif-config.cmake (S12-F6) | a * sed $ZIG_LIBS_PREFIX/lib/ to ${_IMPORT_PREFIX}/lib/ after install, guarded by greps; b drop lib/cmake/libheif like zig-libssh, zig-netcdf, zig-libtiff and zig-gdal (libheif.pc is what ImageMagick uses), which changes the package contents and the recipe test; c generator expressions in -DX265_LIBRARY/-DLIBDE265_LIBRARY (fragile, find modules check the value) | a, default (user mandate 2026-12-24) | Keeps the published file set and the recipe's package_contents test. The config stays usable: verified with a CMake consumer that links and runs on linux-64. One sed with a check, like the existing .pc sed in the same build.sh. | default |
| D342 | Also change $<LINK_ONLY:AOM::aom> and LIBHEIF_EXPORTS;HAVE_VISIBILITY in the exported config (S12-F6) | a * leave as upstream (out of this track; not a reproducibility issue); b replace AOM::aom with ${_IMPORT_PREFIX}/lib/libaom.a and add LIBHEIF_STATIC_BUILD | a, default (user mandate 2026-12-24) | The published config already needs find_package(AOM CONFIG) first, which zig-aom provides. The track is reproducibility, and a smaller diff makes the change against _0 easy to check. | default |
| D343 | How to make the librsvg-2.0.pc native-static-libs order deterministic (S12-F7) | a * patch meson/query-rustc.py to keep rustc's order (dict.fromkeys); b export PYTHONHASHSEED=0 in build.sh (fixed but arbitrary set order, tied to the Python version); c rewrite Libs.private in a fixed order in build.sh | a, default (user mandate 2026-12-24) | This fixes the cause and keeps rustc's own order, which is the order that matters for linking. b only fixes the seed, and the order is still arbitrary and could change with a new Python version. c hard-codes word lists for each target that go stale when Rust changes. | default |
| D344 | How to keep cargo from hashing cargo-c's absolute --output-def path into -C extra-filename on windows-gnu (S12-F7) | a * capi rustflags --remap-path-prefix=$SRC_DIR=. added to librsvg-c/Cargo.toml by build.sh, for every subdir; b the same, only under a cfg(windows) target table; c build in a fixed path (only stable on one host); d rename archive members after the build | a, default (user mandate 2026-12-24) | This uses cargo's own exemption: extra args that contain a remap are not hashed, which is the same reason RUSTFLAGS are already skipped. The remap is the same one already in RUSTFLAGS, so it changes no code. Using one path for every subdir keeps it simple, and linux/osx only change member names. c is not reproducible across hosts, and d works around the problem after the fact. | default |
| D345 | Where to fix the varying link-word order in zig-imagemagick's .pc files (S12-F9) | a * no zig-imagemagick change; fix the order in zig-librsvg's librsvg-2.0.pc (its track); bump zig-imagemagick once a librsvg build with a different order is published. b build.sh keeps in Libs only ImageMagick's own system words (-lm, -lpthread, Windows -lgdi32, -lurlmon); the delegates' words reach the link through Requires, so a dependency's word order no longer matters (changes the .pc content). c sort build.sh's system words (link order changes; GNU ld users could be affected) | a, default (user mandate 2026-12-24) | With a constant librsvg input, 3+3 clean builds are byte-identical and equal to universe. The variation comes only from the input, and fixing it at the source also fixes librsvg's own package. b stays available as hardening against any delegate's order, at the next zig-imagemagick build. | default |
| D346 | Where to make nasm's win64 objects reproducible (S12-F10) | a * zig-toolchain's nasm link (toolchain/src/nasm.zig) adds --reproducible when it assembles a source, needing zig-toolchain 0.4.0 _6 plus the zig-aom and zig-x265 bumps; b per recipe: export NASMENV=--reproducible in zig-aom's and zig-x265's build.sh (no toolchain bump, two copies, and each future nasm recipe needs it); c post-process the archives (zero the COFF bytes 4..8) | a, default (user mandate 2026-12-24) | nasm.zig already exists to make nasm's output reproducible (D286, which moved the recipes' bash copies into the toolchain: simplicity first, workarounds in the toolchain binary). There is one place to change, future nasm recipes get it automatically, and nasm's own option is used instead of byte patching. The cost is a zig-toolchain build-number bump. Option b is a smaller diff; it is the fallback if a toolchain bump is unwanted now. | default |
| D347 | Pass --reproducible always, or only when SOURCE_DATE_EPOCH is set (like D270's ASLR opt-in) (S12-F10) | a * always when a source is assembled; b only with SOURCE_DATE_EPOCH set | a, default (user mandate 2026-12-24) | The link is used only by libs recipe builds, and the path rewrite is already unconditional. --reproducible changes nothing in ELF or Mach-O objects without debug info and only removes nondeterminism from COFF. Probes without a source (-v, -hf) stay plain nasm. | default |
| D348 | zig-toolchain version or build number (S12-F10) | a * build number 0.4.0 _6; b version 0.4.1 (rebuild every package) | a, default (user mandate 2026-12-24) | The precedent is D266, D306 and D313: a build number when no other library's bytes change. Only zig-aom and zig-x265 run nasm. linux-64 output is byte-identical with the fix, and macho64 objects are identical in the probe. | default |
| D349 | Where to remove the address-dependent codegen for kex.c (S12-F8) | a * per-file -fno-slp-vectorize on kex.c through a source patch to src/CMakeLists.txt (set_source_files_properties COMPILE_OPTIONS); b -fno-slp-vectorize for all of libssh (CMAKE_C_FLAGS, every object changes); c a zig-toolchain wrapper change (no generic way to make heap addresses independent of path lengths); d build kex.c with -j1 (measured: parallelism and load do not matter, so it would not help) | a, default (user mandate 2026-12-24) | Only kex.c.o changes with path length (61 objects, 12 lengths). The flag makes the object the same at every length tested (linux-64 16/16, win-64 12/12, 10 whole builds). Patches are the recipe convention (zig-hiredis), and the package changes in only that member. | default |
| D350 | Apply the flag on every target or only x86_64 (S12-F8) | a * every target (the SLP pass is target-independent IR; one recipe shape); b x86_64 only (linux-64, win-64, where the variants were seen) | a, default (user mandate 2026-12-24) | The build number bump rebuilds every subdir anyway. The address dependence is in a target-independent pass, so aarch64 and macOS objects could flip at other path lengths. One unconditional patch is simpler. | default |
| D351 | Which second url for zig-freetype (S12-F11) | a download-mirror.savannah.gnu.org + SourceForge (both verified); b SourceForge only; c download-mirror only; d mirrors.kernel.org/nongnu | a, default (user mandate 2026-12-24) | download-mirror is savannah's own server (survives a bad redirect target); SourceForge is the project's second official release host on separate infrastructure; both hash to the recipe sha256; kernel.org has no copy (404) | default |
| D352 | What Windows consumers of openblas.pc get instead of -defaultlib:advapi32 (S12-F11) | a nothing on win-64, keep -ladvapi32 on win-arm64; b -ladvapi32 on both; c keep the word | a, default (user mandate 2026-12-24) | win-64 libopenblas.a imports no advapi32 symbol (grep __imp_; smoke links statically without it); win-arm64 needs Reg* (patch 0002) and already has -ladvapi32 | default |
| D353 | Guard against the word coming back (S12-F11) | a pkgtest2 --forbid -defaultlib:advapi32 on win-64 and win-arm64; b no test change | a, default (user mandate 2026-12-24) | the existing pkgtest2 option checks the pkgconf output; it printed 'has no -defaultlib:advapi32' on win-64 | default |
| D354 | How to write non-ASCII samples in comments and labels (S12-F11) | a \u escapes in quoted samples, U+XXXX for single characters, labels as \x escapes (same bytes); b transliterate (cafe, Grusse) | a, default (user mandate 2026-12-24) | keeps the sample exact (S10-F36 'quoted text samples as code points', tests/r/smoke.R style); labels keep their compiled bytes | default |

Update decisions (security and series updates; one row per decision, the
question, options with `*` on the chosen one, why, as each group recorded
it):

| id | decision | who |
|---|---|---|
| D355 | zig-zlib version (Rtools45 parity 1.3.1, D9) ; a * 1.4 (security release; carries the 1.3.2 audit fixes and keeps z_off_t long on Windows); b 1.3.2 (has the fixes but makes z_off_t long long on Windows, an ABI change vs 1.3.1); c stay at 1.3.1 ; a ; fixes affecting the 1.3.1 library as built: inflateGetDictionary() write up to 8 MB past the caller's buffer (THM-ZLIB-001), inflateSync() window overrun (TOB-ZLIB-004), inflatePrime() read before input (TOB-ZLIB-014), repeated deflatePrime() write past pending buffer (TOB-ZLIB-013), inflateBack() uninitialized copy, deflateResetKeep() out-of-window read, gzseek() uninitialized output; no CVE ids for these (CVE-2026-85091 and CVE-2026-4738 do not affect 1.3.1 as built). Upper bound x.x: chain rebuild of the 23 recipes with zig-zlib in host ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D356 | zig-zlib 1.4 CMake package config (lib/cmake/zlib/ZLIBConfig.cmake, new in the rewritten CMake) ; a * remove it, as man3 and share/doc (file list stays 1.3.1's; consumers keep CMake's FindZLIB and zlib.pc); b ship it ; a ; with the static library alone ZLIBConfig.cmake sets ZLIB_FOUND false unless COMPONENTS static is asked for, so a config-mode consumer would fail; 1.3.1 shipped none ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D357 | zig-zstd version (1.5.7, slice2 D122 text stack; no pin reason beyond upstream latest at the time) ; a * 1.6.0 (security release, minor series step); b stay at 1.5.7 (no 1.5.x release carries the fixes) ; a ; CVE-2026-124851 plus memory-safety fixes without ids: streaming decompression uninitialized memory (#5023), DDict hash OOB (#4731), DCtx prefix use-after-free (#4848), MT use-after-free (#4871), stableInBuffer OOB read (#4943), compressSequences corruption (#4918, #4989, #5004), targetCBlockSize OOB write (#4981), legacy decoder and zdict OOB reads. Upper bound x.x: zig-arrow, zig-cmake (embedded), zig-gdal, zig-imagemagick, zig-libarchive, zig-libcurl, zig-libtiff rebuild ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D358 | zig-zstd source url (repository moved from github.com/facebook/zstd to github.com/meta/zstd) ; a * url list: meta/zstd first, facebook/zstd (redirects) second, same sha256; b keep facebook/zstd only ; a ; both answered 200 with sha256 2ba599ae...e9b8 on 2026-12-24 ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D359 | zig-zstd ZSTD_LEGACY_SUPPORT (1.6.0 changes the default to off in all build systems) ; a * take the new default, off (no pre-v0.8 frame decoding); b -DZSTD_LEGACY_SUPPORT=ON as 1.5.7 built ; a ; the legacy decoders are where several 1.6.0 OOB-read fixes are; no dependent reads pre-v0.8 frames; legacy symbols are not public API (zstd.h unchanged) ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D360 | zig-xz version (Rtools45 parity 5.8.2, slice2 D122 B) ; a * 5.8.5 (same series security releases); b stay at 5.8.2 ; a ; CVE-2026-34743 / GHSA-x872-m794-cxhv (lzma_index_append overflow, 5.8.3), GHSA-5qpq-xqfv-j9pg (invalid write on decoder reinit after allocation failure, 5.8.4, CVE pending), GHSA-vhhh-g38j-pr8q (LZMA2 encoder read before array start, 5.8.5), GHSA-jvh7-x64f-69mg (threaded encoder reinit overflow, 5.8.5), GHSA-6237-3fq8-r2hg (x86 BCJ >4 GiB, 5.8.5), lzma_index_cat and lzma_stream_decoder_mt fixes. Upper bound x: no pin-driven rebuilds; zig-cmake rebuild to carry the fix in bin/cmake ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D361 | zig-brotli version (Rtools45 parity 1.2.0, D103/D122) ; a * 1.2.1 (same series security release); b stay at 1.2.0 ; a ; CVE-2026-111497 (decoder out-of-bounds write, remote code execution); same x.x so no pin-driven rebuild; zig-cmake (via libcurl) carries it in bin/cmake ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D362 | zig-brotli smoke checks the exact version 1.2.0 (tests/smoke/brotli.c is in the published 1.2.0 packages' test files, D96) ; a * new tests/smoke/brotli-v2.c (version 1.2.x with patch >= 1, decoder == encoder version, 1.2.1 header error code -17), brotli.c kept unchanged; b edit brotli.c in place ; a ; as tests/smoke/xz-v2.c: published packages carry the old file, a changed file under that name would break the D96 test-file comparison for the published build ; default (user mandate 2026-12-24) (S12-F13) | default (user mandate 2026-12-24) |
| D363 | zig-openssl 3.6.0 (Rtools45 parity, D9) has 61 CVEs fixed in 3.6.1-3.6.5 ; a * 3.6.5, the last 3.6 release (same series, run_exports 3.6.* kept, no dependent rebuild); b 3.5.10 LTS (lower conda version than the published 3.6 builds); c 4.1.1 (major, API removals, dependents to check) ; a ; security release: 3.6.1 CVE-2025-11187, CVE-2025-15467..15469, CVE-2025-66199, CVE-2025-68160, CVE-2025-69418..69421, CVE-2026-22795, CVE-2026-22796; 3.6.2 CVE-2026-2673, CVE-2026-28386..28390, CVE-2026-31789, CVE-2026-31790; 3.6.3 CVE-2026-34180..34183, CVE-2026-35188, CVE-2026-42764..42770, CVE-2026-45445..45447, CVE-2026-7383, CVE-2026-9076; 3.6.4 CVE-2026-14456, CVE-2026-14457, CVE-2026-18798, CVE-2026-54874, CVE-2026-54876, CVE-2026-63072..63076, CVE-2026-75803; 3.6.5 CVE-2026-35189, CVE-2026-35191, CVE-2026-42772, CVE-2026-54872, CVE-2026-54873, CVE-2026-54875, CVE-2026-72897, CVE-2026-75804..75806, CVE-2026-77696, CVE-2026-84782, CVE-2026-84784; patch 0001 refreshed without fuzz; 3.6 is EOL, the 11 Low CVEs of 2026-12-01 stay open (follow-up decision) ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D364 | zig-nghttp2 1.68.0 (Rtools45 parity, slice3 D130) is affected by CVE-2026-27135 ; a * 1.68.1 (same series patch release); b 1.72.0 (newest, ABI compatible, no further advisories) ; a ; security release: CVE-2026-27135 / GHSA-6933-cjhr-5qg6 (assertion failure DoS after nghttp2_session_terminate_session); smallest change carrying the fix ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D365 | zig-libcurl 8.18.0 (Rtools45 parity, slice2 D126 B) is affected by 74 curl advisories ; a * 8.24.0 (the only release with none; soname 4, run_exports x kept; build number 0, unpublished build 7 folded in); b 8.23.0 (19 advisories left, keeps NTLM); c keep 8.18.0 ; a ; security update: 1 High CVE-2026-92392 (HTTP/2 upload UAF), Medium CVE-2026-1965, CVE-2026-3783, CVE-2026-3805, CVE-2026-5545, CVE-2026-6253, CVE-2026-6429, CVE-2026-7009, CVE-2026-7168, CVE-2026-8925, CVE-2026-8927, CVE-2026-9079, CVE-2026-11856, CVE-2026-19931, CVE-2026-111484, CVE-2026-111952, CVE-2026-111954, CVE-2026-115528, and 56 Low (e.g. CVE-2026-124335 schannel, CVE-2026-111482 libssh2); consequence: upstream dropped NTLM (and SMB/SMBS) and TLS-SRP in 8.24.0, and removed OpenSSL's common-name fallback ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D366 | zig-libcurl 8.24.0 on Windows: curl_setup.h forces HAVE_IF_NAMETOINDEX for MinGW and the run-time iphlpapi path is gone, so libcurl.a needs -liphlpapi, against slice2 D128 (Rhtslib's hard-coded Rtools link list) ; a * patches/0002: lib/peer.c loads if_nametoindex from iphlpapi.dll at run time (LoadLibraryExA System32 + GetProcAddress), build check: no if_nametoindex import on Windows; b keep -liphlpapi in libcurl.pc (upstream behaviour, D128 reversed, Rhtslib-style links fail); c patch curl_setup.h to drop the forced define (no IPv6 zone names by interface name on Windows) ; a ; keeps D128's contract (no -liphlpapi) and zone-name resolution as with 8.18; Windows-only code, linux/macOS objects unchanged; the run-time path is linked but not executed (no Windows host used) ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D367 | zig-libcurl 8.24.0 libcurl.pc no longer names -ladvapi32 on Windows ; a * drop -ladvapi32 from build.sh's required Windows words (upstream: Schannel no longer uses advapi32; nm shows no advapi32 import); b append -ladvapi32 with close-pc ; a ; follows upstream; zig links advapi32 by default anyway ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D368 | zig-libssh 0.11.3 (Rtools45 parity, slice4 D140) is affected by 15 libssh advisories ; a * 0.11.5 (newest 0.11, LIBRARY_VERSION 4.10.x, run_exports 0.11.* kept); b 0.12.2 (new series) ; a ; security update: 0.11.4 CVE-2025-14821, CVE-2026-0964, CVE-2026-0965, CVE-2026-0966, CVE-2026-0967, CVE-2026-0968, libssh-2026-sftp-extensions; 0.11.5 CVE-2026-15370, CVE-2026-59843..59850; recipe diff made on top of the slice12 kex patch (S12-F8) in the reference working tree ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D369 | zig-libgit2 1.9.2 (Rtools45 parity, slice4 D138) is affected by libgit2 1.9.5/1.9.7/1.9.8 advisories ; a * 1.9.8 (same 1.9 ABI, run_exports 1.9.* kept); b 2.0.0 (ABI/API break, gert to check) ; a ; security update: 1.9.5 CVE-2026-53583, CVE-2026-53584, CVE-2026-53585, CVE-2026-53586, CVE-2026-53587; 1.9.7 CVE-2026-5917; 1.9.8 about 30 GHSA (e.g. GHSA-9346-3g96-rxw8, GHSA-crh9-r6x9-3h4c, GHSA-7h23-68g7-c2v6, GHSA-938v-4265-7754, GHSA-cwpg-43gc-2778); build.sh reads git2_features.h from _build/gen_headers/ (moved in 1.9.4) ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D370 | zig-libpq 16.10 (Rtools45 parity, slice2 S2-F1) is affected by libpq CVEs ; a * 16.16 (newest 16.x, libpq ABI kept, run_exports x); b 19.0 / 18.7 / 17.12 (new major) ; a ; security update: CVE-2025-12818 (16.11), CVE-2026-6477 and CVE-2026-6479 (16.14), CVE-2026-2006 (16.12); patch 0001 refreshed without fuzz; new tests/smoke/libpq-v2.c (version against PG_VERSION_NUM) because libpq.c (fixed 160010) is recorded in published packages; tests/r/smoke.R expects 160016 ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D371 | zig-hiredis 1.3.0 (Rtools45 parity, slice4 D138) lacks the 1.3 series' reader fixes ; a * 1.3.1 (same series, no API/ABI change; build number 0, unpublished build 4 folded in); b 1.5.1 (breaking changes) ; a ; security fix release without CVE id: unbounded nested replies (stack overflow, hiredis #1339) and map element count overflow (#1342); upstream's tag keeps HIREDIS_PATCH 0, so hiredis.pc says Version 1.3.0 (recipe comment, header not patched) ; default (user mandate 2026-12-24) (S12-F14) | default (user mandate 2026-12-24) |
| D372 | zig-expat version ; question: the expat version, given 35 CVEs fixed since Rtools45's 2.7.3 (D9 parity) ; options: a * 2.11.0 (latest; expat ships fixes only in new 2.x releases, same libexpat 2.x ABI with additions only); b 2.7.3 (Rtools45 parity, the CVEs stay open) ; chosen: a ; why: security release. CVE-2026-24515, CVE-2026-25210 (2.7.4); CVE-2026-32776, -32777, -32778 (2.7.5); CVE-2026-41080 (2.8.0); CVE-2026-45186 (2.8.1); CVE-2026-50219, -56131, -56132, -56403 to -56412 (2.8.2); CVE-2026-72522 (2.8.3); CVE-2026-66046, -76641, -76956, -76957 (2.8.4); CVE-2026-93990 (2.8.5); CVE-2026-102633, -77214 (2.9.0); CVE-2026-113351, -115506, -117610, -118370 (2.10.0); CVE-2026-124317, -128241, -134703 (2.11.0). Build number 0. zig-fontconfig, zig-udunits2, zig-gdal (pin <2.8) and zig-cmake (embeds it) need rebuilds ; who: default (user mandate 2026-12-24) (S12-F15) | default (user mandate 2026-12-24) |
| D373 | zig-pcre2 version ; question: the PCRE2 version, given that upstream SUPPORT-LIFECYCLE says of Rtools45's 10.47 'Do not use (update to 10.49)' ; options: a * 10.50 (fixes everything below plus 12 advisories fixed only in 10.50); b 10.49 (misses the 10.50 advisories, including high GHSA-xp6h-2mfg-88g9 affecting 10.47-10.49); c 10.47 with backports (upstream's 13 backports do not cover 10.50's advisories) ; chosen: a ; why: security release. CVE-2026-103111, CVE-2026-86145, CVE-2026-89158, CVE-2026-89156, CVE-2026-89160, GHSA-q8g2-wprr-34m9, GHSA-q7rw-r7qq-2hx6 (10.48/10.49); GHSA-xp6h-2mfg-88g9, -vr8p-cpfq-gccg, -pf7j-2p4h-chjw, -9j6p-q2hq-x8g6, -mpcf-fc95-ww6h, -33wj-pvmj-x8j8, -q9x7-hgmq-fm6m, -v3wh-xwxv-7vgr, -q7wc-m69v-h7mm, -x6g7-56qr-5xwv, -46fg-xrp3-pq67, -x6q9-rrjj-fq64 (10.50). Behaviour change: the static archives give public symbols hidden visibility (ChangeLog item 18, verified with readelf). r-zig already localises zig-libs symbols in libR (hideZigLibs), so nothing re-exported is lost there. Build number 0. run_exports x: no dependent rebuild needed ; who: default (user mandate 2026-12-24) (S12-F15) | default (user mandate 2026-12-24) |
| D374 | zig-jq version ; question: the jq version, given that Rtools45's 1.7.1 is affected by about 20 CVEs in libjq and no 1.7.x fix release exists ; options: a * 1.8.2 (newer series; the fixes exist only there); b 1.7.1 (parity, CVEs open) ; chosen: a ; why: security release. CVE-2024-23337, CVE-2024-53427, CVE-2025-48060 (1.8.0); CVE-2025-49014 (1.8.1); CVE-2026-32316, -33947, -33948, -39956, -39979, -40164, -40612, -41256, -41257, -43894, -43895, -43896, -44777, -47770, -49839, -54679 and GHSA-gvwx-xj9r-3frq, -ggc9-rpv2-xgpm, -hj52-j2c9-r8r4, -gf4g-95wj-4q4r (1.8.2). jq 1.8.0 changes some filter results (binding precedence, code point indices/1, tonumber/0, ltrimstr/1, limit/2, pow10 removed): jqr's tests should run on it. License field gains BSD-2-Clause (Heimdal, NetBSD notices in COPYING). Build number 0. No dependents ; who: default (user mandate 2026-12-24) (S12-F15) | default (user mandate 2026-12-24) |
| D375 | zig-libarchive version ; question: the libarchive version, given that Rtools45's 3.8.5 lacks the 3.8.6-3.8.12 security fixes ; options: a * 3.8.12 (latest patch of the same 3.8 series); b 3.8.8 (first with the CVE fix, misses the later security releases) ; chosen: a ; why: security release. CVE-2026-45308 / GHSA-xgqq-r5j8-3mch (zip writer heap overflow, fixed 3.8.8). The 3.8.6-3.8.12 security releases have no other CVE ids: #2934, #3083, #2927, #3006, #2983, #3017, #3030. Windows digests (MD5/SHA) now come from CNG (upstream's 3.8.12 CMake order), RIPEMD-160 from libcrypto; the probes needed -lbcrypt. Build number 0. zig-cmake (embeds it) needs a rebuild ; who: default (user mandate 2026-12-24) (S12-F15) | default (user mandate 2026-12-24) |
| D376 | zig-sqlite version ; question: the SQLite version, given CVEs fixed after Rtools45's 3.51.2 that this option set can reach, and no 3.51.x release carrying them ; options: a * 3.54.1 (all applicable CVE fixes; fewer behaviour changes; same as the build env's sqlite tool, variants.yaml sqlite 3.54.1); b 3.55.0 (latest; sqlite.org/cves.html lists no CVE fixed after 3.54.0; behaviour changes: DDL refused while a statement writes the table or during prepare, more precise R-Tree constraint evaluation, SQLITE_LIMIT_EXPR_DEPTH counts nested subqueries, MAX_MMAP_SIZE default 64 GiB changes PRAGMA compile_options, JSON big-int handling, FP_DIGITS a no-op); c 3.51.2 (parity, CVEs open) ; chosen: a ; why: security release. CVE-2026-119378 (R-Tree use-after-free), CVE-2026-119371, CVE-2026-119376, CVE-2026-119591 (stack exhaustion past EXPR_DEPTH), CVE-2026-119375 (uninitialized page-cache read via WAL), CVE-2026-119377 (authorizer bypass), all fixed in 3.54.0, plus the 3.51.3 WAL-reset corruption fix. The FTS/session/zipfile CVEs do not apply to this option set. Policy: the oldest release carrying the fixes. The Rtools 8-option set is kept; compile-options.h gains the 3.54 default MAX_SCHEMA=10000000. Build number 0. zig-proj and zig-gdal (pin <3.52) need rebuilds. Caveat: SQLite patches only its latest release, so the next SQLite security fix will need 3.55 or later ; who: default (user mandate 2026-12-24) (S12-F15) | default (user mandate 2026-12-24) |
| D377 | zig-libpng version (slice12 security update) ; options: a * 1.6.59 (same 1.6 series, build 0); b keep 1.6.54 (Rtools45 build 6768 parity) ; chosen: a ; why: CVE-2026-25646 (1.6.55), CVE-2026-33416 and CVE-2026-33636 (1.6.56), CVE-2026-34757 (1.6.57), CVE-2026-46675 (1.6.59); libpng16 API/ABI unchanged; run_exports x.x keeps 1.6, so no dependent bump; file list identical on six subdirs ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D378 | zig-libtiff version ; options: a * 4.7.2 (same series, build 0); b keep 4.7.1 (Rtools45 parity) ; chosen: a ; why: library memory-safety fixes without CVE ids (TIFFReadRGBAImage #787, PixarLog #824, OJPEG/YCbCr #753 #796, TIFFGrowStrips use-after-free, JPEG uninitialised heap #826 #892); release notes say no API/ABI break; run_exports x ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D379 | zig-freetype version ; options: a 2.14.3 (keeps the 2.14.* run_exports pin, no dependent bump); b * 2.15.0 (six dependents need a new build number) ; chosen: b ; why: CVE-2026-95512 (CID loader, fix f3ca71c9) and CVE-2026-50811 (TT_Get_Var_Design OOB read, fix 5a280ecd) are fixed only in tag VER-2-15-0 (GitLab refs API; NVD: 2.14.3 affected); there is no 2.14.4 ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D380 | zig-freetype second source url ; options: a * savannah plus downloads.sourceforge.net/project/freetype/freetype2/<v>/ (same sha256 93cd47eb..., both hashed); b savannah only ; chosen: a ; why: slice11 S11-F10, savannah was the only host ; who: default (user mandate 2026-12-24) (superseded: the working tree keeps three urls, S12-F11: savannah redirector, download-mirror.savannah.gnu.org, SourceForge; each checked for 2.15.0) (S12-F16) | default (user mandate 2026-12-24) |
| D381 | zig-fribidi version ; options: a * 1.0.18 (build 0); b keep 1.0.16 (Rtools45 parity) ; chosen: a ; why: no CVE ids; 1.0.17 stack buffer overflow in charset table parsing and OOB read; 1.0.18 OOB write in fribidi_remove_bidi_marks, unchecked allocations, CapRTL OOB read on unsigned-char targets (aarch64), quadratic time on nested isolates; same 1.0.x ABI, run_exports x ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D382 | zig-fribidi stale lib/ tables in the 1.0.18 tarball (finding: Unicode 14.0.0 tables of 2022-04-19 shadow gen.tab's Unicode 18.0.0 output; first build gave library 14.0.0, header 18.0.0) ; options: a * build.sh removes lib/{bidi-type,joining-type,arabic-shaping,mirroring,brackets,brackets-type}.tab.i and lib/fribidi-unicode-version.h, and fribidi-v2.c checks that library and header Unicode versions agree; b build from the GitHub tag archive; c accept Unicode 14 (a regression from 1.0.16's Unicode 16) ; chosen: a ; why: keeps the release tarball and its sha256, and is checked by the smoke (now 18.0.0 on linux-64) ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D383 | zig-harfbuzz version ; options: a 12.3.2 (same series, build 0, as assigned); b * 15.2.0 (alt-harfbuzz-15.2.0.patch, tested on linux-64/win-64/osx-arm64; adds 2 headers and -pthread in harfbuzz-subset.pc) ; chosen: b (orchestrator, after the verify: GHSA-q4gc-p4hh-3765 and GHSA-r62p-jr5f-3mjm are fixed in 15.x only; ABI backward compatible, soname 0; pango and librsvg rebuild anyway) ; why: 12.3.1/12.3.2 NULL deref on malloc failure and fuzzer fixes (no CVE ids); CVE-2026-113679/113680 are in the WebAssembly shaper, which is not built (-Dwasm=disabled now explicit). Open: GHSA-q4gc-p4hh-3765 (fixed in 14.0.0) and GHSA-r62p-jr5f-3mjm (affects up to 14.6.0) are fixed only in 14+/15.x; b costs no extra rebuilds because zig-pango and zig-librsvg are rebuilt for freetype 2.15 anyway ; who: default (user mandate 2026-12-24); b offered for review (S12-F16) | default (user mandate 2026-12-24) |
| D384 | zig-glib version ; options: a * 2.90.3 (next stable series, build 0); b keep 2.88.4 (the last 2.88 release) ; chosen: a ; why: CVE-2026-102038 (GWin32AppInfo argument injection, Windows), GRegex stack overflow #4071, g_unix_socket_address_to_native overflow #4110, GDBus auth memory exhaustion #4100 (2.90.2), CVE-2026-86469 (g_file_replace TOCTOU) and CVE-2026-140063 (GDBusWorker allocation) (2.90.3), all fixed in 2.90 only; 2.x ABI, run_exports x, so cairo/pango/librsvg pins (<3) still hold; both patches apply (0002 refreshed) ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D385 | zig-glib G_INTL_STATIC_COMPILATION (2.90 drops it from glibconfig.h, GLib !5182) ; options: a * rely on meson's Cflags word (already present in the published 2.88.4 .pc files) and have the package test require it on macOS/Windows and forbid it on linux; b add it via close-pc ; chosen: a ; why: the .pc files are unchanged from the published ones; the test guards against regression ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D386 | Smokes with exact version strings (libtiff.c '4.7.1', fribidi.c '1.0.16') ; options: a * new libtiff-v2.c and fribidi-v2.c that compare the library with the header macros (TIFFLIB_VERSION_STR_MAJ_MIN_MIC, FRIBIDI_VERSION, FRIBIDI_UNICODE_VERSION), old files unchanged; b edit the old files in place ; chosen: a ; why: the published 4.7.1/1.0.16 packages record the old files (xz-v2/libiconv-v2 precedent); header-based checks need no v3 at the next version ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D387 | zig-libtiff JPEG lookup in 4.7.2 (new find_package(libjpeg-turbo CONFIG) first) ; options: a * -Djpeg-prefer-standard=ON; b leave the default ; chosen: a ; why: the codec is IJG libjpeg 9f (variants.yaml); configure no longer depends on a turbo config being absent ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D388 | zig-freetype HVF probe in 2.15.0 ; options: a * -DFT_DISABLE_HVF=ON; b leave the APPLE-only probe ; chosen: a ; why: zig has no hvf/Scaler.h or libhvf; configure is the same on every target ; who: default (user mandate 2026-12-24) (S12-F16) | default (user mandate 2026-12-24) |
| D389 | zig-netcdf version (4.9.2 = Rtools45 parity, slice2 D126 B/D9; 4.9.2 and 4.9.3 lack the fixes for CVE-2025-14932, CVE-2025-14933, CVE-2025-14934, CVE-2025-14935, CVE-2025-14936) ; a * 4.10.1 with upstream's unreleased CVE-2026-86095 fix as patch 0001 (Unidata/netcdf-c #3491, libhdf5/ part) and patch 0002 (no install prefix in the default plugin search path); b 4.10.1 without the unreleased fix; c keep 4.9.2 ; a ; 4.10.1 is the only release with the fixes for CVE-2025-14932..14936 (crafted-file overflows rated RCE). CVE-2026-86095 (OOB write in NC4_HDF5_inq_attname) is fixed only on main; the new smoke netcdf-v3.c shows NC_EMAXNAME. Breaks Rtools45 parity (D126 B, D9). New version so build number 0. run_exports x.x moves to 4.10, so zig-gdal is rebuilt in the same chain. r-zig-pixi's pin 'zig-netcdf build-number >=6' must be relaxed ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D390 | zig-libaec version (1.0.6 = Rtools45 MXE aec.mk, slice2 D127 C) ; a * 1.1.8 from GitHub's tag archive (the release asset has AppleDouble files beside the top directory); b 1.1.8 from the release asset with a source target_directory workaround; c keep 1.0.6 ; a ; The 1.1.6-1.1.8 decoder memory-safety fixes (buffer overflow in the decoder; libFuzzer findings; heap overflow in SZ_BufftoBuffCompress with negative parameters; heap overflow on resume after AEC_DATA_ERROR; uninitialised memory for truncated input; OOB read for 2^31+ zero-bit runs) have no CVE ids and are reachable from szip-compressed HDF4/HDF5/netCDF input. Patch 0001 is obsolete (graec). run_exports x stays satisfied for zig-hdf4 and zig-hdf5. New version so build number 0 ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D391 | zig-gdal version (3.12.4, slice10 D291; 3.12 series ended at 3.12.4) ; a * 3.13.4 with patches 0001 and 0002 refreshed and new patch 0003 for CVE-2026-159329 (OSGeo/gdal cedf7f1c); b 3.13.4 without 0003; c keep 3.12.4 ; a ; CVE-2026-49014 (netCDF scanForGeometryContainers stack overflow, code execution) and CVE-2026-155199 (HDF-EOS EHgetmetavalue OOB write) are fixed only in 3.13.4. CVE-2026-159329 (netCDF CloneVariableContent stack overflow) is fixed only for 3.14, hence the patch. Minor series change, so run_exports x.x becomes 3.13.*; no zig-* recipe depends on zig-gdal, and r-zig-pixi takes zig-gdal '*'. Build number 0 ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D392 | zig-abseil version (20250127.0 = Rtools45 build 6768, D9; LTS 20250127 is paired with protobuf 29.5 (slice3 D132) and grpc 1.71.2 (slice11 D327)) ; a * 20250127.2, same LTS and inline namespace lts_20250127; b 20260817.0, newest LTS (breaks the protobuf/grpc pairing); c keep 20250127.0 ; a ; No CVE ids. 20250127.1 fixes a buffer overflow in the internal demangler on rollback after a parse failure; 20250127.2 fixes sign extension in absl::HexStringToBytes. The pairing holds. run_exports x.x pins the patch level, so zig-protobuf, zig-re2 and zig-grpc must be rebuilt (build +1) or solvers keep abseil .0. variants.yaml abseil_version 20250127.2. Build number 0 ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D393 | zig-simdjson version (4.6.4 = Arrow 26.0.1 versions.txt pin, slice4 D140) ; a * 4.6.11, same series, SOVERSION 33, patch 0002 dropped (upstream since 4.6.8); b 5.5.0, newest (goes with Arrow 27, which pins 5.2.0); c keep 4.6.4 ; a ; No CVE ids. Memory-safety fixes after 4.6.4: 4.6.9 unsafe_is_equal over-read for keys > 64 bytes and unbounded recursion in for_each_at_path_with_wildcard; 4.6.11 audit fixes heap OOB write with max_depth 0, iterator::source() underflow, missing 32-bit set_capacity guards, null data pointer from padded_string on allocation failure, parse_many truncation. run_exports x.x (<4.7) stays satisfied for zig-arrow 26.0.1, but zig-arrow should be rebuilt to carry the header-inline fixes. Build number 0 ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D394 | zig-uriparser version (1.0.2 = Arrow 26.0.1 versions.txt pin, slice4 S4-F2; Arrow 27.0.0 also pins 1.0.2) ; a * 1.0.3, same series; c keep 1.0.2 ; a ; CVE-2026-48841 (integer overflow in ComposeQueryEngine), plus integer overflows in ToStringEngine and AppendQueryItem and UB in FilenameToUriString. run_exports x (<2) is satisfied for zig-arrow, and the library code is not inlined into Arrow, so zig-arrow needs no rebuild for it. Build number 0 ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D395 | zig-netcdf tests/smoke (netcdf-v2.c uses NC_HAS_NC4, which 4.10.1's netcdf_meta.h no longer defines; netcdf-v2.c is recorded in published packages) ; a * new tests/smoke/netcdf-v3.c (NC_HAS_HDF5 instead of NC_HAS_NC4, plus an HDF5 attribute name over NC_MAX_NAME that must give NC_EMAXNAME); b edit netcdf-v2.c in place ; a ; Keeps the published packages' recorded test files unchanged (D96). The CVE-2026-86095 patch gets a regression check. nc-config keeps --has-nc4 yes, derived from NC_HAS_HDF5 as upstream's nc-config does ; default (user mandate 2026-12-24) (S12-F17) | default (user mandate 2026-12-24) |
| D396 | zig-libxml2 version ; question: zig-libxml2 2.12.10 (Rtools45 build 6768 parity, slice2 D125 B, D9) has no security fixes since 2.12.10; stay or move? ; options: a keep 2.12.10 (parity; known CVEs open); b 2.13.9 (last 2.13; keeps lzma and the 2.12 soname line; has CVE-2025-6021, CVE-2025-49794, CVE-2025-49795, CVE-2025-49796, but lacks CVE-2025-7425, CVE-2025-10911, CVE-2026-0989, CVE-2026-0990, CVE-2026-0992); c * 2.15.4 (newest, as conda-forge; all fixes; soname 2.14 bump, removed symbols, no lzma or HTTP) ; chosen: c, 2.15.4 build 0 ; why: security release; CVE-2025-32415, CVE-2025-6021, CVE-2025-49794, CVE-2025-49796, CVE-2025-7425, CVE-2025-10911, CVE-2026-0989, CVE-2026-0990, CVE-2026-0992, plus unnumbered fixes in 2.15.3/2.15.4 (type confusion, double free in c14n/entities, regexp OOB read); CVE-2025-32414, CVE-2025-6170 and CVE-2026-1757 do not apply (python bindings, xmllint shell not built). Departs from Rtools45 parity (D125/D9) ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D397 | zig-libxml2 run_exports ; question: upper_bound of zig-libxml2's run_exports pin after the 2.15 move ; options: a keep x (dependents pinned <3 would mix 2.12-header archives with 2.15); b * x.x (>=2.15.4,<2.16) ; chosen: b ; why: 2.14 bumped the soname (libxml2.so.2 -> .so.16) and removed symbols; 2.15 removed LZMA and the HTTP client; headers change ABI-relevant struct use between minors ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D398 | zig-libxml2 lzma ; question: libxml2 2.15 removed LZMA support; slice2 D125 B said zlib, lzma and libiconv as Rtools45 ; options: a * drop lzma (no zig-xz in host, libxml-2.0.pc Requires zlib iconv, test --forbid -llzma); b stay on 2.13.x to keep lzma (rejected by the version row) ; chosen: a ; why: not available in 2.15; .xz-compressed XML input is no longer read (gzip still, with XML_PARSE_UNZIP) ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D399 | zig-libxml2 schematron ; question: Schematron is off by default in 2.15 (on in the 2.12.10 build); re-enable with --with-schematron? ; options: a * keep the 2.15 default (off); b --with-schematron for 2.12 feature parity ; chosen: a ; why: upstream default since 2.15, planned removal in 2.16; CVE-2025-49794 and CVE-2025-49796 were in schematron; no recipe in recipes/ needs it (zig-libxslt, zig-libarchive, zig-netcdf, zig-imagemagick, zig-librsvg, zig-gdal all built and linked without it) ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D400 | zig-libxml2 smoke ; question: the 2.12 smoke reads an xz file and calls xmlReadFile on gzip without options, which 2.15 cannot do; edit tests/smoke/libxml2.c or add a new file? ; options: a edit libxml2.c; b * new tests/smoke/libxml2-v2.c (xz part removed, gzip read with XML_PARSE_UNZIP), libxml2.c unchanged ; chosen: b ; why: published zig-libxml2 2.12.10 packages record tests/smoke/libxml2.c (the plan's test-file check); the convention is a -v2 file (xz-v2.c, netcdf-v2.c) ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D401 | zig-libxslt version ; question: zig-libxslt 1.1.43 (Rtools45 parity, slice4 D138/D140) or the 1.1.45 security release? ; options: a keep 1.1.43; b * 1.1.45 (same 1.1 series, needs libxml2 >= 2.15.1) ; chosen: b, 1.1.45 build 0, host zig-libxml2 >=2.15.1 ; why: security release; CVE-2025-7424 (type confusion in xmlNode.psvi), CVE-2025-11731 (function node ancestor search); pairs with the libxml2-side CVE-2025-7425 and CVE-2025-10911 fixes in 2.15.x ; who: default (user mandate 2026-12-24) (S12-F18) | default (user mandate 2026-12-24) |
| D402 | zig-hdf5 version ; Q: zig-hdf5 1.12.1 (Rtools45 parity, slice2 D126 B) lacks the library CVE fixes of 1.12.2/1.12.3; which version? ; options: a keep 1.12.1; b * 1.12.3, the last 1.12 release (keeps the 1_12 API hdf5r wants); c 1.14.x/2.x (newest, changes the API, H5detect gone) ; chosen: b ; why: library security fixes CVE-2016-4332, CVE-2018-11202, CVE-2019-8396, CVE-2020-10812, CVE-2021-37501 (1.12.3 RELEASE.txt) and CVE-2020-10810 (1.12.2). Gif-tool CVEs CVE-2018-17433/17436 and CVE-2020-10809 stay open but the tool is not built. The 1.12 series is EOL, so later HDF5 CVEs stay unfixed in any 1.12.x ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D403 | zig-hdf5 pregen H5Tinit.c ; Q: the six pregen/<dir>/H5Tinit.c files were made with H5detect 1.12.1; regenerate for 1.12.3? ; options: a regenerate all six with 1.12.3 H5detect (Windows needs native Windows runs, VMs not allowed); b * keep the committed files, confirmed: 1.12.3 H5detect.c writes the same code (diff is comments and two copyright header lines), gen-unix.sh with 1.12.3 reproduces the four unix files except the header comment, Windows by the H5detect.c diff and the 217 static asserts; c replace the unix files with the 1.12.3 runs (header-only churn, Windows mixed) ; chosen: b ; why: identical data and code below the header comment; Windows stays byte for byte Rtools45's files ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D404 | zig-hdf5 szip lookup ; Q: 1.12.3 dropped config/cmake_ext_mod/FindSZIP.cmake, and zig-libaec ships no CMake config, so the szip filter turns off with a warning; how to find libsz? ; options: a * recipe patch 0002 adds a 12-line config/cmake/FindSZIP.cmake that reads SZIP_LIBRARY/SZIP_INCLUDE_DIR (as 1.12.1's module did); b build.sh writes a libaec-config.cmake and passes libaec_DIR; c depend on zig-libaec 1.1.x keeping its own libaec-config.cmake (couples groups, zig-libaec deletes cmake/) ; chosen: a ; why: one small upstream-style file, the same -D values as before, H5_HAVE_FILTER_SZIP checked by build.sh ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D405 | zig-hdf5 vasprintf on Windows ; Q: 1.12.3 defines _GNU_SOURCE only on linux; MinGW-w64 stdio.h declares vasprintf only under _GNU_SOURCE while the link check finds it, and zig cc errors on the undeclared call (H5E.c, H5Eint.c) ; options: a * -DH5_HAVE_VASPRINTF=0 on win-*: HDF5's own HDvasprintf (H5system.c, on vsnprintf); b add -D_GNU_SOURCE (and _POSIX_C_SOURCE) to Windows CFLAGS as 1.12.1's CMake did; c patch H5private.h ; chosen: a ; why: one cache value, scoped to the failing check, upstream fallback code; b changes more of MinGW's headers (ANSI stdio) ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D406 | zig-hdf5 H5_NO_ALIGNMENT_RESTRICTIONS ; Q: 1.12.3's ConversionTests.c has no H5_NO_ALIGNMENT_RESTRICTIONS_TEST program, so the check never compiles and the macro stays undefined (1.12.1 packages had it defined) ; options: a * follow upstream 1.12.3: drop the unused cache value, conversions through aligned copies; b force -DH5_NO_ALIGNMENT_RESTRICTIONS=1 to keep the 1.12.1 value ; chosen: a ; why: upstream's 1.12.3 result for every build, cross or native; avoids misaligned typed access; smokes pass ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D407 | zig-hdf5 build number vs r-zig-pixi pin ; Q: new version 1.12.3 starts at build 0 (CONVENTIONS), but r-zig-pixi pins zig-hdf5 {version '*', build-number '>=4'} (h5cc from 1.12.1 _4), which would keep selecting 1.12.1 _4 ; options: a * build 0; r-zig-pixi changes the pin to { version = '>=1.12.3' } (every 1.12.3 build ships h5cc and pkgconf flags); b start 1.12.3 at build 5 to keep the old pin working (breaks the version/build-number rule) ; chosen: a ; why: CONVENTIONS rule, new version at build 0; a version-based pin states the real need ; who: default (user mandate 2026-12-24) (S12-F19) | default (user mandate 2026-12-24) |
| D408 | Q: zig-poppler version for slice12 (security)? Options: (a) keep 26.01.0, Rtools45 build 6768 parity (slice5 D146); (b* chosen) 26.12.0, latest stable, from build 0; (c) a 26.0x point release (poppler has no patch series). Chosen: b. Why: library-side CVEs fixed after 26.01: CVE-2026-10118, CVE-2026-93653, CVE-2026-102621, CVE-2026-131846 (Splash; 131846 fixed only after 26.11), CVE-2026-93311 (SampledFunction), CVE-2026-93312, CVE-2026-93313 (JBIG2Stream), CVE-2026-93314, CVE-2026-102620 (FoFiTrueType), CVE-2026-107705 (Decrypt revision6Hash, up to 26.10). All are reachable from pdftools rendering untrusted PDFs. Cost: run_exports x.x moves to 26.12.*, so zig-gdal must be rebuilt and needs GDAL 3.13.4. Who: default (user mandate 2026-12-24). (S12-F20) | default (user mandate 2026-12-24) |
| D409 | Q: zig-poppler patch 0002 (gfile.cc <cstdlib> for _MAX_PATH)? Options: (a) keep it, refreshed; (b* chosen) drop it. Chosen: b. Why: 26.12 openFile() uses windows.h MAX_PATH and gfile.cc has no _MAX_PATH; win-arm64 built and passed its tests without the patch. Who: default (user mandate 2026-12-24). (S12-F20) | default (user mandate 2026-12-24) |
| D410 | Q: zig-poppler patch 0003 path join on 26.12 (goo appendToPath(GooString*) replaced by GlobalParams::appendToPath(std::string, std::string))? Options: (a) port zigPopplerDataAppendToPath to the std::string signature; (b* chosen) use upstream's join, which returns the generic '/'-separated path so the embedded root prefix survives on Windows too, and route only the open through zigPopplerDataOpen. Chosen: b. Why: smaller patch, and the join keeps upstream's path-traversal check. linux-64 poppler-data-v2 smoke passed with the compiled-in data. Windows was linked only (no Windows run host allowed). Who: default (user mandate 2026-12-24). (S12-F20) | default (user mandate 2026-12-24) |
| D411 | Q: Poppler 26.x new options ENABLE_BROTLI and ENABLE_HARFBUZZ (both on by default upstream)? Options: (a* chosen) both OFF, 26.01's feature set; (b) BROTLI ON (zig-brotli as a new host dependency, libbrotlidec in poppler.pc; libbrotlidec is already in the closure through zig-freetype); (c) both ON (zig-harfbuzz for font subsetting, a PDF-writing feature). Chosen: a. Why: a security update with no feature, closure or .pc change; brotli-compressed PDF streams are a new extension; HarfBuzz subsetting is used only when writing. Who: default (user mandate 2026-12-24). (S12-F20) | default (user mandate 2026-12-24) |
| D412 | zig-proj version (slice12 update batch) ; a * 9.9.1 (latest 9.9 patch: NTv2Grid::valueAt int overflow #4869, NTv1 oversized grid dimension overflow #4907; EPSG v13.108 proj.db); b stay on 9.7.1 (Rtools45 6768 parity, D9; no 9.7.x or 9.8.x release has the fixes); c 9.8.1 (no grid fixes) ; a ; the two grid overflow fixes exist only in 9.9.1; no CVE ids assigned (the #4861 network range and #4882 GTiff GDAL_METADATA fixes do not apply: ENABLE_CURL=OFF, ENABLE_TIFF=OFF); run_exports x.x makes zig-gdal pin 9.7.*, so zig-gdal needs a rebuild; dual source urls kept ; default (user mandate 2026-12-24) (S12-F21) | default (user mandate 2026-12-24) |
| D413 | zig-proj proj.pc library name under 9.9.1 ; a * -DPROJ_OUTPUT_NAME=proj in build.sh, plus a guard that the installed proj.pc says Libs -lproj; b sed proj_9 -> proj in proj.pc after install; c ship -lproj_9 (does not resolve: the archive is libproj.a) ; a ; 9.9.1 proj.pc.in writes -l@PROJ_OUTPUT_NAME@ and lib_proj.cmake defaults it to proj_9 on WIN32 while ARCHIVE_OUTPUT_NAME stays proj; the first win-64 build failed pkgtest ('unable to find ... proj_9'); a is one cmake switch at the source, a no-op on linux and macOS; evidence: win-64 rebuild and win-arm64 Libs -lproj, pkgtest passed ; default (user mandate 2026-12-24) (S12-F21) | default (user mandate 2026-12-24) |
| D414 | zig-geos version (slice12 update batch) ; a 3.14.2 (3.14 patch, 2026-12-22); b * 3.15.1 (2026-11-23, conda-forge latest); c stay on 3.14.1 (Rtools45 parity, D9) ; b ; 3.14.2 adds 'virtual bool hasCurvedTypes() const' to geos::geom::Geometry inside the 3.14.* range that run_exports x.x allows: C++ code built against 3.14.1 headers and linked to a 3.14.2 libgeos.a would call the wrong vtable slots. 3.15.1 makes the series change explicit (x.x forces dependents to rebuild) and carries the same hardening, checked in its source: WKT/WKB MAX_PARSE_DEPTH guards (GH-1437), the WKB element-count overflow check, and crash fixes GH-1358, GH-1406 (3.15.0 range), GH-1590, GH-1607. No CVE ids. Accepted 3.15.0 behaviour changes: Inf/NaN buffer gives POLYGON EMPTY, distance to empty is Inf, overlay LineString merging, no ring rotation. zig-gdal needs a rebuild ; default (user mandate 2026-12-24) (S12-F21) | default (user mandate 2026-12-24) |
| D415 | zig-lcms2 version (slice12 update batch) ; a * 2.20 (2.19 .cube integer overflow guard and PostScript function checks; 2.20 crash with malformed profiles and crash in PostScript CSA generation); b stay on 2.18 (Rtools45 6768, slice5 D145/D146); c 2.19.1 ; a ; robustness fixes only in 2.19+ and 2.20 has the most; no CVE ids or advisories; ABI kept across 2.x; meson build still shipped (diff vs 2.18: version and one dependencies: line); run_exports x.x makes zig-poppler, zig-libraw, zig-imagemagick pin 2.18.*, so they need rebuilds ; default (user mandate 2026-12-24) (S12-F21) | default (user mandate 2026-12-24) |
| D416 | zig-fontconfig version ; question: keep Rtools45's 2.17.1 or move to 2.18.4? ; options: a * 2.18.4 build 0 (patches 0002-0005 refreshed, 0001 upstream and dropped, D185/D152 fallback re-checked by the smokes); b keep 2.17.1 (Rtools45 parity, slice5 D146; no 2.17.x patch release carries the fixes) ; chosen: a ; why: 2.18.x hardening fixes with no CVE ids: an arbitrary free in cache validation and cache value-type validation, an out-of-bounds access in FcCharSetMerge (page 0xffff), a NULL glob dereference, a FcConfig init race, allocation-failure handling (2.18.4); a null pointer dereference (2.18.3); a Win32 invalid memory access and FcFontSetSort NULL FcConfig (2.18.0); no 2.17.x release ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D417 | zig-libpsl version ; question: keep Rtools45's 0.21.5 or move to 0.23.3? ; options: a * 0.23.3 build 0 (native file for meson's build-machine compiler, default -Dpsl_file); b keep 0.21.5 (Rtools45 parity, slice3 D130) ; chosen: a ; why: 0.23.0 handles a leading dot in a domain, the libpsl side of curl's CVE-2026-8924 (a trailing-dot super cookie that gets past the PSL check); pairs with zig-libcurl 8.24.0; no libpsl CVE ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D418 | zig-mariadb-connector-c version ; question: keep Rtools45's 3.2.7 or move to 3.3.22 or 3.4.12? ; options: a * 3.4.12 build 0; b 3.3.22 (no fix for CVE-2026-107819 needed there, but an older series with the same client_plugin.h header bug); c keep 3.2.7 (Rtools45 parity, slice5 D146; 3.2 has had no release since 2022) ; chosen: a ; why: 3.2 is unmaintained upstream; CVE-2026-107819 (zero-config SSL auth-switch trust check) affects 3.4.1-3.4.10 and is fixed from 3.4.11; 3.4.12 is the newest release and conda-forge's version; OpenSSL 3.6 TLS works ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D419 | zig-libdeflate version ; question: keep 1.25 or move to 1.27? ; options: a * 1.27 build 0; b keep 1.25 ; chosen: a ; why: no CVE; 1.27 hardening: rejects buffers above 8 EiB (64-bit) or 2 GiB (32-bit), clamps *_compress_bound to SIZE_MAX; C11 atomics for the CPU-feature cache; same compressed output; no pin recorded for 1.25 ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D420 | zig-mariadb-connector-c parsec plugin (new in 3.4) ; question: how to build the parsec auth plugin? ; options: a * STATIC (in libmariadbclient.a, like every other client plugin); b OFF; c upstream default DYNAMIC (a plugin .so/.dll, against D3) ; chosen: a ; why: the recipe builds every client plugin in; parsec needs only OpenSSL's EVP_PKEY (HAVE_evp_pkey); smoke and build.sh check it ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D421 | zig-mariadb-connector-c installed mysql/client_plugin.h includes the uninstalled ma_compress.h (3.3+) ; question: how to make <mysql/client_plugin.h> compile for consumers? ; options: a * patch 0002: outside the source tree (no ma_global.h, as ma_pvio.h's CONC-492 test) ma_compress_ctx is an opaque struct; b install ma_compress.h and ma_sys.h (internal headers); c leave upstream (any consumer including mysql/client_plugin.h fails) ; chosen: a ; why: on omega, with the upstream header the smoke fails ('ma_compress.h' file not found) on linux, windows and macos targets, and with the patch it compiles; pointers only, so the plugin struct layout is unchanged ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D422 | zig-mariadb-connector-c DEFAULT_SSL_VERIFY_SERVER_CERT ; question: keep 3.4's default server-certificate verification for TLS? ; options: a * upstream ON (MARIADB_TLS_DISABLE_PEER_VERIFICATION or MYSQL_OPT_SSL_VERIFY_SERVER_CERT=0 turns it off); b OFF (3.2.7 behaviour) ; chosen: a ; why: secure upstream default, and conda-forge's 3.4 does the same; recorded as a consumer behaviour change ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D423 | tests/smoke/mariadb-v2.c ; question: new smoke file or edit for parsec and zlib? ; options: a * edit, entries under '#if MARIADB_PACKAGE_VERSION_ID >= 30400'; b new mariadb-v3.c ; chosen: a ; why: the new version records a new file set anyway, the guard keeps the file valid for 3.2.7, and no other recipe uses it ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D424 | zig-libpsl build-machine compiler (0.23.2 build_cc.run) ; question: which native compiler for meson? ; options: a * native file with zig cc and zig ar (as zig-fribidi, D97, S11-F6); b the build host's cc ; chosen: a ; why: never a compiler of the build machine itself; the log shows zig cc as the build machine's C compiler ; who: default (user mandate 2026-12-24) (S12-F22) | default (user mandate 2026-12-24) |
| D425 | Package unixODBC for CRAN's odbc (just-works 2026-12-25: odbc is one of 3 of CRAN's top 369 that do not build on the zig-* set): version and sources (S12-F23) | a * 2.3.14 (newest, 2025-10-07), GitHub release plus unixodbc.org, one sha256; b 2.3.12 | a, default (user mandate 2026-12-24) | both urls give 4e2814de...; run_exports x (libodbc.so.2 since 2.0) | default |
| D426 | zig-unixodbc on Windows (S12-F23) | a * skip (`build: skip: [win]`); plan-recipes.py plans the linux/macOS subdirs for such a recipe, new `win` output, the Windows-only CI steps (r-consumer, Windows artifacts, the publish guard, alignment's Windows group) gated on it; b a Windows package with odbc.pc pointing at odbc32; c unixODBC for mingw | a, default (user mandate 2026-12-24) | zig ships sql.h, sqlext.h and odbcinst.h for Windows targets only; odbc links odbc32 there | default |
| D427 | unixODBC driver loading (S12-F23) | a * zig-libltdl (configure finds -lltdl; the build fails on the bundled copy); b the bundled libltdl inside libodbc.a; c patch the driver manager to dlopen directly | a, default (user mandate 2026-12-24) | no duplicate lt_* symbols when a program also links zig-libltdl (0 in the test); the library Rgraphviz uses | default |
| D428 | unixODBC iconv (S12-F23) | a * zig-libiconv on all four subdirs; b glibc iconv on linux, libiconv on macOS; c --disable-iconv | a, default (user mandate 2026-12-24) | one design everywhere; macOS needs libiconv anyway; zig-libiconv's iconv.h in the shared include dir renames calls | default |
| D429 | What zig-unixodbc ships (S12-F23) | a * libodbc.a and libodbcinst.a with their .pc files, no cursor library, no programs; b libodbc.a only; c also libodbccr.a | a, default (b tried first, replaced on evidence) | odbc's dbConnect looks for libodbcinst.{so,a} in `odbc_config --lib-prefix`; the driver manager only dlopens libodbccr | default |
| D430 | odbc_config (S12-F23) | a * a sh script written by the recipe (upstream's options, its -D flags, the full static link line, paths relative to the script); b none, pkg-config only; c upstream's compiled program | a, default (user mandate 2026-12-24) | odbc's configure tries odbc_config before pkg-config and its run-time check calls --lib-prefix; upstream's program prints compiled-in paths | default |
| D431 | unixODBC compiled-in config directory (S12-F23) | a * neutral /zig-libs/<dir>/etc (consumers set ODBCSYSINI/ODBCINI; ~/.odbcinst.ini and ~/.odbc.ini still read); b /etc; c relocatable | a, default (user may pick b) | the D185/D196 pattern; nothing from the build machine | default |
| D432 | unixODBC .pc files (S12-F23) | a * written by the recipe: Requires libltdl (and iconv for odbc), thread library from upstream checked word by word, ulen from SIZEOF_LONG_INT; b patch upstream's | a, default (user mandate 2026-12-24) | upstream's odbcinstini variables name ${prefix}/etc, a directory the library never reads; ulen is empty in cross builds | default |
| D433 | How to fix RUSTSEC-2026-0592 (url 2.5.8, GHSA-hrj5-67jp-wqp9) in zig-librsvg (S12-F26) | a * librsvg 2.63.5 (latest stable, url 2.5.9 upstream), build 0, crate list regenerated with pixi run crate-sources, patch 0002 dropped (upstream query-rustc.py now uses dict.fromkeys), capi --remap-path-prefix kept; b stay on 2.62.4 and override url to 2.5.9 in Cargo.lock (a local lock edit upstream never tested); c wait for a 2.62.5 | a, default (user mandate 2026-12-24) | upstream's own fix; 2.63.5 also carries S12-F7's .pc order fix, so one patch goes away; MSRV 1.92.0 is below rust 1.100.1; cost: a rendering change (EXIF orientation, 2.63.4) and a new x.x pin for dependents; the planned 2.62.4 build 1 is not built | default |
| D434 | r-consumer when no published r-zig solves with this slice's libraries (S12-F28: r-zig-slim _18 and r-zig-base _19, and build 20, carry zig-zlib <1.4, zig-zstd <1.6, zig-harfbuzz <13, zig-pcre2 10.47.* and other x.x caps; r-zig can only relock against slice12 once it is on universe) | a report-only, and r-zig-pixi builds against PR 61's packages and runs its stress before the merge; b * report-only, no pre-check (job-level continue-on-error, the publish condition accepts 'failure'); c keep the old minor versions of the capped libraries; d keep it required, r-zig publishes first | b, user 2026-12-30 | a, c and d each either drop security releases or make the two repos wait on each other; r-zig-pixi preferred report-only (its message 2026-12-30). Exit: the first r-zig build relocked against slice12 is on universe, then r-consumer pins it and is required again (the D114/D116 pattern) | user |
| D435 | zig-netcdf libsrc/*.c from the .m4 sources (S12-F28) | a * m4 ==1.4.21 (variants.yaml, as zig-gmp) in build, -DNC_M4=$BUILD_PREFIX/bin/m4, build.sh fails unless _build/libsrc/attr.c is generated; b patch the shipped attr.c with attr.m4's bound and keep CMake from finding m4 | a, default 2026-12-30 | upstream's CMake regenerates when it finds m4, and the shipped attr.c lacks attr.m4's NC_MAX_NAME bound; CI's packages already come from attr.m4 (/usr/bin/m4 on the runner) | default |
| D436 | zig-unixodbc LT_DLSEARCH_PATH (S12-F28) | a * lt_cv_sys_dlsearch_path="/lib /usr/lib" on linux targets, as zig-libltdl's build.sh (the library D427 links); b leave libtool's probe of the build machine's /etc/ld.so.conf | a, default 2026-12-30 | the probe makes the installed unixodbc_conf.h depend on the build host, and gives linux-aarch64 the x86_64 host's directories | default |

## Findings

**S12-F1 V (pixi-build-zig session, 2026-12-24). Mach-O N_OSO stabs.**
zig 0.17.1 writes the object file's mtime as an N_OSO stab's value;
SOURCE_DATE_EPOCH does not set it, only a stripped link (-Wl,-S) removes
it (slice8 S8-F22, flang-pixi: -Wl,-S, the UUID hashes the N_OSO map). The
published osx-arm64 linked images (zig-grpc _0 grpc_cpp_plugin,
zig-openblas _1 libopenblas_zig.0.dylib, zig-onetbb _6 libtbb.12.16.dylib
and libtbbmalloc.2.16.dylib) hold no object-file or zig-cache strings: no
N_OSO stabs. Static archives carry none. No change.

**S12-F2 V (r-zig-pixi, 2026-12-24). A test's stdout under `zig build
test`.** The build runner talks to a test over the test's stdout; a child
process that inherits stdout and prints to it (ping.exe in r-zig's build
20) breaks the protocol and the run hangs without output until the job
times out. libs: only toolchain/build.zig runs `zig build test`; no test
spawns a child or reaches a stdout write (check-alignment's usage tests
print to stderr through std.debug.print and return 2 first). Rule: a test
that spawns a child gives it a piped or ignored stdout.

**S12-F3 V (gamma, 2026-12-24). M-4: `__C_specific_handler` and `wcstold`
on aarch64-windows (ZIG-TOOLCHAIN.md "v3 items settled later").**
Upstream zig 0.17.1 has no lib/libc/mingw/libarm64/;
lib-common/kernel32.def.in lists `__C_specific_handler` only as `F_X64`
and `F_ARM32`, which def-include/func.def.in leaves empty for
`__aarch64__`; lib-common/ucrtbase-common.def.in has `F_LD64(wcstold)`,
kept where long double is double. conda-forge's zig 0.17.1
(zig_impl_linux-64 0addc32_0 and 409414a_1, zig_impl_win-64 3b81aa9_1,
files read from the package cache) adds libarm64/kernel32.def with no
`__C_specific_handler` (0 lines) and libarm64/ucrtbase.def with
`wcstold` (4 lines). M-4 a holds: no workaround.

**S12-F4 V (gamma, 2026-12-24). zig-nlopt linux-64 ships share/man.**
The published linux-64 package carries share/man (nlopt's CMake
installs its man pages); no other zig-* package ships man pages
(CONVENTIONS: programs and their files only where a consumer needs
them). build.sh removes share/man; zig-nlopt build 4.

**S12-F5 V. CI and --no-build-id builds now give a plain build's .conda
bytes (omega, 2026-12-24).** canonicalize-conda (core v0.6.1, text.zig)
applies --map as plain substring replacements (longest OLD first,
trailing / and \ trimmed from OLD) and one build-dir rule that drops
only `_<9+ digits>`. Two per-build inputs stayed in
info/recipe/rendered_recipe.yaml: the recipes' `LIBS_ZIG_CACHE: ${{
env.get("LIBS_ZIG_CACHE", default="") }}` renders as a line `
LIBS_ZIG_CACHE: <value>` (recipe.build.script.env) only when set (CI;
published zig-zlib _4 has `/libs-zig-pixi/zig-cache`), and rattler-build
0.80.2 names the build dir rattler-build_<name>_h<hash>_<time>
(canonical rattler-build_<name>_h<hash>, <hash> the build string's
zig_<hash>_<n>) but rattler-build_<name> with --no-build-id.
canonicalize.sh now runs the tool per package with two more map kinds:
OLD = the LIBS_ZIG_CACHE line with the newline before and after, NEW =
one newline (the value taken literally; a value outside [A-Za-z0-9_./+-]
is refused, rattler-build would quote it or '=' would cut OLD); and
$LIBS_ZIG_OUT/bld/rattler-build_<name> before /work, /build_env,
/host_env_placehold and at the line end ->
/out/bld/rattler-build_<name>_h<hash> (no OLD occurs in a default
build). The default canonical form is unchanged. zig-zlib linux-64, 8
clean builds (fresh LIBS_ZIG_OUT, parallel load); the 6 fence.sh builds
canonicalized by the old and the new script, the 2 pixi build-task
builds by the new one only: old plain-a = plain-b 3f1980d0402cd310,
LIBS_ZIG_CACHE under the checkout 7e74cee1977e7f72, outside
e2104f84c886c7ca, --no-build-id 502ac8c52b8e778d, both 54258b081e089064
(rendered recipe only); new: all 8 (the same 6 modes plus the pixi build
task, with and without LIBS_ZIG_CACHE) 3f1980d0402cd310, payload
identical in all 14 canonical packages. A LIBS_ZIG_CACHE value outside
[A-Za-z0-9_./+-] now stops canonicalize.sh after the build (before:
canonicalized with the line left in). No bump: from each package's next
build, CI-published packages lose the LIBS_ZIG_CACHE line (packages
already on universe keep it).

**S12-F6 V. zig-libheif build path in heif_version.h and
libheif-config.cmake (S11-F6; omega, 2026-12-24).** Two CMake-generated
files carry the build's host prefix,
<out>/bld/rattler-build_zig-libheif_h<hash>_<time>/host_env_placehold_...;
rattler-build records both as prefix_placeholder files (paths.json,
rewritten at install), and the canonicalizer does not map bld/<id>, so
the payload changes per build. (1) include/libheif/heif_version.h:
`#define LIBHEIF_PLUGIN_DIRECTORY
"<prefix>/zig-libs/<dir>/lib/libheif"`, from heif_version.h.in's
@PLUGIN_DIRECTORY@, whose cache default is
${CMAKE_INSTALL_FULL_LIBDIR}/libheif (CMakeLists.txt:93). It is unused
with ENABLE_PLUGIN_LOADING=OFF (init.cc reads it only under
ENABLE_PLUGIN_LOADING). (2) lib/cmake/libheif/libheif-config.cmake:
INTERFACE_LINK_LIBRARIES
"<prefix>/zig-libs/<dir>/lib/libx265.a;<prefix>/.../libde265.a;$<LINK_ONLY:AOM::aom>",
the absolute find_library results of FindX265 and FindLIBDE265, exported
as they are. Fix (build.sh, zig-libheif 1): -DPLUGIN_DIRECTORY= (empty:
`#define LIBHEIF_PLUGIN_DIRECTORY ""`); after install, sed
`$ZIG_LIBS_PREFIX/lib/` to `${_IMPORT_PREFIX}/lib/` in
libheif-config.cmake (zig-x265 and zig-libde265 share the sub-prefix);
the build stops if include/libheif or lib/cmake/libheif is missing, if
the codecs are not linked through ${_IMPORT_PREFIX}, if include/libheif
or lib/cmake/libheif holds $PREFIX, $BUILD_PREFIX or $SRC_DIR, or if the
plugin directory is not empty. AOM::aom stays as upstream (the consumer
calls find_package(AOM), zig-aom's lib/cmake/AOM). Builds: linux-64,
osx-arm64, win-64, 2 each (separate checkouts and LIBS_ZIG_OUT, run at
the same time, load ~100): payloads identical (37 files), .conda
identical too (cfdc0d65..., eb426128..., 9bc7f7c3...), 0
prefix_placeholder entries (unpatched linux-64 build: 2, the two files),
no build path in the payload. vs published _0: those two lines and the
provenance zig-toolchain-core line only. Package test passed in all 6
builds (linux-64: smoke ran OK). CMake consumer (find_package(AOM),
find_package(libheif), link tests/smoke/libheif.c, run, linux-64): OK
with the new package and with the published one.

**S12-F7 V. zig-librsvg reproducibility (S11-F6; omega, 2026-12-24).**
Two causes. (1) librsvg-2.0.pc word order (linux-64, win-64):
meson/query-rustc.py prints rustc's native-static-libs as "
".join(set(libs)); a set of str iterates in the order of Python's
per-process string hash seed (PYTHONHASHSEED unset), so every meson
setup wrote Libs.private in a different order (5 existing builds per
subdir: 5 orders). macOS is not affected (meson runs the query on linux
and Windows only). Fix: patches/0002-native-static-libs-order.patch,
dict.fromkeys(libs): rustc's order, repeats dropped. (2) win-64
librsvg-2.a: member data identical, only the long-name table '//'
differs, i.e. rsvg_2-<extra-filename>.* (rustc -C metadata
389529ed99b7011d equal in both builds, -C extra-filename
d01995906ceba1e2 vs 21dcc1508df1d2b3, CARGO_TERM_VERBOSE). cargo-c
0.10.28 gives the root unit extra rustc args; on windows-gnu (gnullvm
included) they hold -C link-arg=-Wl,--output-def,<work
dir>/_build/target/.../rsvg_2.def. cargo 0.101 (compute_metadata) hashes
a unit's extra args into -C extra-filename unless they hold a
--remap-path-prefix, as it skips RUSTFLAGS for that reason; linux-64
(-Wl,-soname) and osx-arm64 were stable. Fix: build.sh adds rustflags =
"--remap-path-prefix=$SRC_DIR=." to librsvg-c/Cargo.toml
[package.metadata.capi.library] (cargo-c appends it to the root's and
the target deps' extra args). Proof: unchanged recipe 2x linux-64 and 2x
win-64 reproduce both; fixed recipe, clean parallel builds under load:
linux-64 x3, win-64 x3 identical payloads, osx-arm64 x1 ok, smoke ran OK
on linux-64. Against universe _0 the archives change in member names
only (win-64 and linux-64 '//', osx-arm64 133 BSD names; member data
identical). Re-checked by a second reviewer: 2 more clean builds each of
linux-64 and win-64 gave the same payloads (linux-64 44d7655216bdb81f,
win-64 ffd19e961aeb45c2). zig-librsvg 1.

**S12-F8 V. zig-libssh's kex.c.o follows the compile input (omega
~/libs/b12-libssh, 2026-12-24).** The kex.c variants of S8-F59 and
S11-F8 (A afce973ccfdd, B 021295af727a) are not random and not timing.
With ASLR off (D270) the lane order is a deterministic function of the
whole compile input, path strings in argv included: a build dir one
character longer can flip it, and the length-to-variant table differs
between contexts (copies of one build dir, whole builds, extra -mllvm
flags). Unpatched whole builds of `pixi run --locked build zig-libssh
linux-64`, each with a fresh LIBS_ZIG_OUT: 8 under names of equal length
gave A 8/8 (the published _3 is A). 6 under V/u..V/uuuuuu (path lengths
33-38) gave A, A, B, B, B, B. Copies of one kept build dir under 16 name
lengths gave one variant per length (2/2 each; 5 lengths A, 11 lengths
B). Of libssh's 61 objects, only kex.c.o changes with the length (12
lengths, all compiles at -P16). What does not change it, all with
ninja's real command (`ninja -t commands`, which has -MD -MT -MF): 48
busy loops on the build's cpus (20/20), ninja versus a direct compile
(20/20), the zig cache path (40/40), the work dir's timestamp digits (11
dirs, 33/33), an environment variable of 0-8192 bytes (129/129), PATH
padded by 0-2048 bytes (129/129). compile_commands.json has no -MD -MT
-MF, and zig 0.17.1 builds a structurally different object from it
(29ccb5c56597, 42864 bytes, separate .shstrtab). S11-F8's alone-probe
(40 of 40) used that command, so it did not test the build's compile.
zig cc with -MD starts threads, then a worker thread execve's zig as
clang (strace: persona 0x40000, RLIMIT_STACK 47104 KiB, no clone after
the exec); clang runs single-threaded. Mechanism: in
ssh_generate_session_keys, LLVM 22.1.8's SLP vectorizer packs four of
the six `== NULL` tests (IV, enckey, intkey, both directions) into one
<4 x ptr> compare. The IR before the pass is identical across lengths.
After it, the insertelement lane order comes in one of two orders,
following the object variant (8 lengths), and register allocation turns
that into the 11-byte xmm swap. win-64 has the same split (kept build,
12 lengths: 6 and 6). Fix:
recipes/zig-libssh/patches/0001-kex-c-no-slp-vectorize.patch sets
COMPILE_OPTIONS -fno-slp-vectorize on kex.c only. The tests stay scalar
(0 xmm instructions in the function, 14 before). Compile-level checks:
linux-64 16/16 lengths one object (3673d59a916a), win-64 12/12
(3dd0e75a45ee). 10 patched whole builds at path lengths 33-42: one
kex.c.o (3673d59a916a), one payload (d858720a8b39), one canonical .conda
(5227869274041a31...). Against the unpatched A build, only libssh.a's
kex.c.o member differs. With ASLR on (SOURCE_DATE_EPOCH unset, wrapper
trace "address space: not_wanted"), ninja's kex.c command in one fixed
dir gives 17 x 021295af727a and 13 x afce973ccfdd in 30 compiles
unpatched, 30/30 3673d59a916a patched (ASLR off: 30/30 afce973ccfdd
unpatched, 30/30 3673d59a916a patched): the fix does not depend on D270
or on the path, and covers S11-F8's same-dir out2 flip. Reviewer
re-check: 3 patched linux-64 builds at path lengths 42, 47, 60 (payload
d858720a8b39), 2 patched win-64 whole builds (payload ad149b378f84).
zig-libssh 4, every subdir. S11-F8 correction: its 40-of-40 alone-probe
used compile_commands.json's command, which zig turns into another
object, so it did not test the build's compile; thread timing under load
is ruled out (above). Not measured: linux-aarch64 and macOS objects.

**S12-F9 V. zig-imagemagick's .pc link-word order follows zig-librsvg's
(omega ~/libs/b12-im, 2026-12-24).** configure.ac:3948 joins the
delegates' `pkg-config --libs` in a fixed order (... PANGO, RAW_R, RSVG,
XML ...) into MAGICK_DEP_LIBS, which becomes Libs.private
(@MAGICK_LIBS@). pkgconf puts librsvg-2.0.pc's own Libs words first, and
build.sh copies the -l words that have no lib<name>.a into Libs in
first-occurrence order. So the words that only librsvg brings (win-64
-lkernel32 -luserenv -ldbghelp -lapi-ms-win-core-synch-l1-2-0 -lntdll,
linux-64 -lrt -lutil) land in MagickCore, ImageMagick and their -6.Q16
.pc files in librsvg-2.0.pc's order. In all 10 earlier pairs (b10-lc,
b11-fence, b11-fence-strict, b11-fence-final, universe; linux-64,
win-64), IM's order equals the order of the librsvg that build resolved
(each run built its own, and its order differed each time, S11-F6).
Builds against universe's zig-librsvg 2.62.4 _0, fresh LIBS_ZIG_OUT
each, fence strict, 6 run in parallel under load: linux-64 x3 and win-64
x3 give identical payloads (156 files; .pc set 9d2cd8c7.../c1007dc6...)
and identical RSVG_LIBS in config.status apart from the per-build -L
host_env path; the resolved universe librsvg is in rendered_recipe.yaml
(win-64 e3702fa4dc55..., linux-64 c206b5d9cf3e...), and equal universe's
zig-imagemagick 1 except the provenance zig-toolchain-core line.
ImageMagick and close-pc are deterministic, no recipe change. The fix is
zig-librsvg's own .pc order. zig-imagemagick is rebuilt in this slice
anyway (its dependencies move: S12 security updates), at build 2,
against zig-librsvg 1's fixed order.

**S12-F10 V. win-64 libaom.a and libx265.a: nasm's COFF time stamp (omega ~/libs/b12-aomx265, 2026-12-24).** S11-F6's win-64 differences come from nasm 2.16.03's COFF writer, which puts the wall-clock time in every win64 object's TimeDateStamp (header bytes 4..8). It ignores SOURCE_DATE_EPOCH (gamma probe: 1798158159 with SOURCE_DATE_EPOCH=1700000000). Three parallel clean builds of each recipe from main (fence strict, fresh LIBS_ZIG_OUT) gave three different packages. Only the 21 *.asm.obj members of libaom.a (331 members) and the 54 of libx265.a (228) differ. zig's members already have TimeDateStamp 0, ar mtimes are 0, and member order is fixed. With bytes 4..8 zeroed, the three builds and universe's zig-aom _1 and zig-x265 _0 are byte for byte one archive (949c704b..., e8c9452a...). ELF and Mach-O objects hold no time, so linux-64 equals universe's payload (the provenance core line aside, S11-F10). Fix: zig-toolchain's nasm link passes nasm's --reproducible (2.15.04 or later) whenever it assembles a source (toolchain/src/nasm.zig, unit test). In COFF that writes TimeDateStamp 0 and an empty .file record; elf64 and macho64 objects without debug info are unchanged byte for byte (probe; with -g only the DWARF producer loses "2.16.03", and aom and x265 pass no -g). The recipe test adds a win64 object check. Results with the fix:
- three clean win-64 builds: one zig-aom package (6e8f3cee...) and one zig-x265 package (1e5f4f1d...), no nonzero COFF time stamp;
- linux-64 libaom.a and libx265.a: byte-identical to universe's (two builds each).
zig-toolchain 0.4.0 _6 is a build number: only zig-aom and zig-x265 run nasm, and they rebuild at zig-aom 2 and zig-x265 1. Side finding: a local zig-toolchain build that keeps universe's file name (same build string) runs the cached published package's tests (~/.cache/rattler/cache/pkgs/<name>), not the new ones; the build env still gets the new payload (hash mismatch warning). New package tests were checked with a test-only build 6. Rule: a local zig-toolchain test build uses a build number other than the channel's. omega's cached universe _5 was checked afterwards: bin/zig-toolchain sha256 0f417be2... equals universe's (not replaced).

**S12-F11 V. Small next-build items (omega, 2026-12-24).** (a)
zig-freetype: a single source host (download.savannah.gnu.org, a
redirector to a random savannah mirror). Now three urls, one sha256: the
redirector, download-mirror.savannah.gnu.org (savannah's own server, no
redirect) and downloads.sourceforge.net/project/freetype/freetype2/<v>/
(the project's SourceForge release files); 2.14.1's tarball from each
hashes to 32427e8c...; mirrors.kernel.org/nongnu has no copy (404).
Built linux-64 twice from scratch copies with only the second and only
the third url: both pass, payload as published but for provenance. (b)
zig-openblas: OpenBLAS's extralib on Windows is `-defaultlib:advapi32
-defaultlib:advapi32` in this build's log (S11-F4 records one), copied
into Libs of openblas.pc and openblas_zig.pc on win-64 and win-arm64
(published _1). build.sh now drops -defaultlib:<lib> as zig-lapack does;
the package test forbids the word on Windows (pkgtest2 --forbid).
win-64's libopenblas.a imports kernel32 names only (no Reg*; the smoke
links statically with neither word), so win-64 gets no replacement;
win-arm64 imports RegOpenKeyExA, RegQueryValueExA, RegCloseKey (patch
0002) and keeps -ladvapi32 from close-pc --libs. win-64 rebuilt: the two
.pc files lose the word, every other payload byte as published
(provenance aside). (c) S10-F36 leftovers: comments of
recipes/zig-poppler-data and recipes/zig-libpsl recipe.yaml, comments of
tests/smoke/{glib,icu,icu-coll,libiconv,libiconv-v2,libidn2,libpsl,libunistring,libxml2,oniguruma,pcre2,pcre2-v2}.c
and {poppler-data,poppler-data-v2}.cpp now ASCII (quoted samples as \u
escapes, single characters as U+XXXX, Ruehsen); icu.c's two check()
labels as "\xC3\x84pfel" (the same bytes). `zig cc -E -P` of each file,
includes blanked, is unchanged but for those two labels. pcre2.c,
poppler-data.cpp and libiconv.c are recorded by no current recipe
(published packages only). Linux-64 builds of glib, icu, libiconv,
libidn2, libpsl, libunistring, libxml2, oniguruma, pcre2, poppler-data
and win-64 poppler-data (its _WIN32 paths): smokes pass, payload differs
from the published build only in the changed test file and provenance
(zig-toolchain-core v0.6.1, D333). One build per recipe/subdir (14
builds, one run). Next build numbers: zig-freetype 5, zig-openblas 2,
zig-libpsl 5, zig-poppler-data 5, zig-glib 4, zig-icu 4, zig-libiconv 3,
zig-libidn2 5, zig-libunistring 4, zig-libxml2 5, zig-oniguruma 4,
zig-pcre2 5. Not changed: recipes/zig-readline/patches/0006.

**S12-F12 V (r-zig-pixi 2026-12-25; gamma check). zig's cached libc++
carries the first link's working directory.** r-zig-pixi: zig's cached
libc++, libc++abi and libunwind carry DW_AT_comp_dir = the working
directory of the link that first built them, and zig's cache key ignores
that directory, so a later C++ link with debug info in another directory
ships the first one's path. libs: the published linux-64 linked C++
images (zig-onetbb _6 libtbb.so.12.16 and libtbbmalloc.so.2.16,
zig-cmake _2 bin/cmake, zig-protobuf _4 protoc and the three
protoc-gen-upb*, zig-grpc _0 grpc_cpp_plugin) have no .debug_* section
and no /home, /tmp, rattler-build_ or zig-cache string (the toolchain's
link rules strip, M-6). Static archives hold no libc++. No change.

**S12-F13 V (omega, 2026-12-24/25). Updates: compression (zlib, zstd,
xz, brotli).** Group compress (slice12 security updates). Patch
/data/gamma/luciorq/workspaces/temp/libs-zig-pixi/b12-upd/compress/fix.patch
(applies with git apply --check on wt/slice12; sha256 ad04c041...f1f3)
changes variants.yaml (zlib 1.4, zstd 1.6.0, xz 5.8.5, brotli 1.2.1,
each with its reason and ids),
recipes/zig-{zlib,zstd,xz,brotli}/recipe.yaml (sha256, build number 0),
recipes/zig-zlib/build.sh (1.4 CMake options, libzs.a -> libz.a, drop
lib/cmake/zlib and share/), recipes/zig-zstd/build.sh (legacy-support
comment), adds tests/smoke/brotli-v2.c. Built on omega
(~/libs/b12u-compress, LIBS_ZIG_OUT=~/libs/b12u-compress/out, pixi run
--locked build) for all six subdirs in the order zlib, zstd, xz, brotli:
24/24 ok, recipe tests passed in every build (smokes run only on
linux-64; the other five subdirs link only). File lists compared with
the published universe packages for all 24: zlib and xz identical, zstd
only the CMake export split (zstdTargets-release.cmake ->
zstdTargets_static{,-release}.cmake), brotli only the test file
smoke/brotli.c -> smoke/brotli-v2.c; .pc files differ by Version and a
new License line (zlib.pc also libdir=${exec_prefix}/lib). Next: record
the decision rows in slice12 PLAN.md, then a chain rebuild with
build-number bumps of the 23 zig-zlib dependents (covers the 7 zig-zstd
dependents and the brotli/xz carriers), zig-cmake last (after
zig-libcurl and zig-libarchive), then move r-zig-pixi's zig-cmake pin.

**S12-F14 V (omega, 2026-12-24/25). Updates: network and crypto
(openssl, nghttp2, libcurl, libssh, libgit2, libpq, hiredis).** Net
group security updates (slice12, user mandate 2026-12-24): zig-openssl
3.6.0 -> 3.6.5, zig-nghttp2 1.68.0 -> 1.68.1, zig-libcurl 8.18.0 ->
8.24.0, zig-libssh 0.11.3 -> 0.11.5, zig-libgit2 1.9.2 -> 1.9.8,
zig-libpq 16.10 -> 16.16, zig-hiredis 1.3.0 -> 1.3.1. Each is at build
number 0 (new version) and the reason sits in the variants.yaml and
recipe comments. Source sha256s were downloaded and checked. Recipe
fixes: - openssl patch 0001 and libpq patch 0001 refreshed so they apply
with no fuzz. - libgit2 build.sh: git2_features.h moved to
_build/gen_headers/ in 1.9.4. - libcurl build.sh: -ladvapi32 no longer
required in the Windows .pc. - libcurl: new patch 0002 (Windows
if_nametoindex loaded at run time, keeps D128), plus a Windows-only
import check. - libpq: new smoke tests/smoke/libpq-v2.c
(PG_VERSION_NUM), and tests/r/smoke.R now expects 160016. - hiredis:
recipe comment on upstream's unbumped HIREDIS_PATCH.  Built on omega
(~/libs/b12u-net, LIBS_ZIG_OUT ~/libs/b12u-net/out): all 7 recipes x 6
subdirs = 42 packages, recipe tests passing (linux-64 smokes run, others
link). Every package carries the final recipe and test files, checked by
comparing info/recipe and etc/conda/test-files against the recipe tree.
File lists match the published builds except the intended libpq.c ->
libpq-v2.c test-file rename. 'pixi run --locked prepush' on omega gave
rc=0: plan rows 'new', 'published comparison OK: 42 new, 0 already
published'.  Follow-ups: - rebuild zig-cmake (build 3) after these. -
build zig-libcurl after zig-libpsl 0.23.3 (run_exports x.x). -
r-zig-pixi build-number pins. - docs (CONTRACT.md lists 8.18.0, 1.68.0,
1.3.0, 0.11.3, 1.9.2, PostgreSQL 16.10, curl-config 'libcurl 8.18.0';
DESIGN D7/D9 table openssl 3.6.0) are left to the doc owner.

**S12-F15 V (omega, 2026-12-24/25). Updates: text and data formats
(expat, pcre2, jq, libarchive, sqlite).** Group text, slice12 security
updates (user mandate 2026-12-24). Audit rows: b12-docs/audit-docs.json.
- variants.yaml: sqlite_version 3.54.1, expat_version 2.11.0, jq_version
1.8.2, pcre2_version 10.50, libarchive_version 3.8.12. Each has a
comment naming the security release and replacing Rtools45 parity. The
build-tool sqlite 3.54.1 and canonicalize.sh's zig-zstd pin are
untouched. - zig-expat 2.11.0 _0, zig-pcre2 10.50 _0, zig-sqlite 3.54.1
_0, zig-jq 1.8.2 _0, zig-libarchive 3.8.12 _0. The new sha256s match the
audit and were re-hashed on gamma. The recipe comments carry the CVE
ids. - Recipe changes beyond version, sha256 and build number:   -
zig-jq build.sh drops the pow10 cache variable (removed upstream);
license gains BSD-2-Clause.   - zig-libarchive build.sh: -lbcrypt for
the Windows probes; Windows config.h expectations are MD5/SHA*_WIN plus
RMD160_OPENSSL; ENABLE_BSDXML=OFF, ENABLE_MD=OFF.   - zig-sqlite
compile-options.h gains DEFAULT MAX_SCHEMA=10000000. - No smoke or
tests/ file changed. No patches existed or were added. - Findings (all
V, omega 2026-12-24):   - F1: all 30 packages (5 recipes x 6 subdirs)
built with their recipe tests passing. File lists equal the published
ones except expat's lib/cmake/expat-<v>/.   - F2: libarchive 3.8.12
win-64 failed first: the RIPEMD160 OpenSSL probe was undefined on
BCrypt*, because 3.8.12 sets the CNG digests before the OpenSSL probes
(CMakeConfigureLog). Fixed with -lbcrypt.   - F3: pcre2 10.50 static
symbols are STV_HIDDEN (readelf, linux-64).   - F4: sqlite 3.54.1 adds
MAX_SCHEMA=10000000 to compile_options; 3.55.0 also changes
MAX_MMAP_SIZE (diff of sqlite3azCompileOpt).   - F5: unchanged
zig-udunits2, zig-fontconfig, zig-proj, zig-libgit2 and zig-cmake build
and pass their tests on linux-64 against the new packages (local only).
- Dependents to bump: zig-fontconfig 4, zig-udunits2 4, zig-gdal 1,
zig-proj 6, zig-cmake 3.

**S12-F16 V (omega, 2026-12-24/25). Updates: image and font stack
(libpng, libtiff, freetype, fribidi, harfbuzz, glib).** slice12 image
group security updates (default, user mandate 2026-12-24): zig-libpng
1.6.54 _3 -> 1.6.59 _0, zig-libtiff 4.7.1 _4 -> 4.7.2 _0, zig-freetype
2.14.1 _4 -> 2.15.0 _0 (second url:
downloads.sourceforge.net/project/freetype/freetype2/<v>/, same sha256),
zig-fribidi 1.0.16 _5 -> 1.0.18 _0, zig-harfbuzz 12.3.0 _4 -> 12.3.2 _0,
zig-glib 2.88.4 _3 -> 2.90.3 _0. Each departs from Rtools45 build 6768
parity for security fixes; each recipe comment names them. variants.yaml
carries the versions with a comment. Build-config changes: libtiff
-Djpeg-prefer-standard=ON; freetype -DFT_DISABLE_HVF=ON; harfbuzz
-Dwasm=disabled made explicit (12.3.2's b_ndebug=if-release makes
release builds NDEBUG); glib 0002 refreshed to zero offset; glib package
test requires -DG_INTL_STATIC_COMPILATION where proxy-libintl is used
(it left glibconfig.h in 2.90, GLib !5182, and meson keeps it in
Cflags); fribidi build.sh removes the tarball's stale lib/ tables. New
smokes tests/smoke/libtiff-v2.c and fribidi-v2.c compare library and
header versions (the old files stay for the published packages).
Findings (with evidence): (1) The fribidi 1.0.18 release tarball ships
lib/*.tab.i and lib/fribidi-unicode-version.h of 2022-04-19 (Unicode
14.0.0). Git v1.0.18 tracks only arabic-misc.tab.i (GitHub contents
API). Quoted includes take lib/ first, so the first omega build linked
Unicode 14.0.0 tables while installing an 18.0.0 header (linux-64 smoke
printed 'Unicode 14.0.0'). After the fix it prints 'Unicode 18.0.0'. (2)
FreeType CVE-2026-95512 and CVE-2026-50811 fixes (f3ca71c9, 5a280ecd)
are only in VER-2-15-0 (GitLab refs API), which is why 2.15.0 was chosen
over 2.14.3. (3) HarfBuzz GHSA-q4gc-p4hh-3765 (<14.0.0) and
GHSA-r62p-jr5f-3mjm (5.3.0-14.6.0) stay open in 12.3.2. A 15.2.0
alternative (alt-harfbuzz-15.2.0.patch, on top of fix.patch) builds and
passes tests on linux-64, win-64 and osx-arm64. (4) GLib 2.90 .pc files
are byte-equal to 2.88.4's except Version. Validation on omega (zig
0.17.1, pixi run --locked build, per-subdir local channels
~/libs/b12u-image/out-<subdir>): six recipes x six subdirs, 51 build
logs, all 'all tests passed'. Smokes ran on linux-64 and linked on the
other five subdirs. File lists against universe differ only in the -v2
test-file names. macos-weak.py found 0 weak imports in 12 osx packages.
Unbumped zig-fontconfig, zig-cairo and zig-pango built and passed their
smokes on linux-64 against the new packages. Dependents to bump for the
zig-freetype 2.15 pin: zig-cairo, zig-fontconfig, zig-pango,
zig-librsvg, zig-imagemagick, zig-poppler.

**S12-F17 V (omega, 2026-12-24/25). Updates: data and Arrow deps
(netcdf, libaec, gdal, abseil, simdjson, uriparser).** Group data
(slice12, user mandate 2026-12-24: security updates). Six recipes move
to new versions, all at build number 0: - zig-libaec 1.0.6 -> 1.1.8 -
zig-uriparser 1.0.2 -> 1.0.3 (CVE-2026-48841) - zig-simdjson 4.6.4 ->
4.6.11 - zig-abseil 20250127.0 -> 20250127.2 - zig-netcdf 4.9.2 ->
4.10.1 (CVE-2025-14932..14936), plus patch 0001 for CVE-2026-86095 -
zig-gdal 3.12.4 -> 3.13.4 (CVE-2026-49014, CVE-2026-155199), plus patch
0003 for CVE-2026-159329  variants.yaml: gdal_version, abseil_version,
netcdf_version, libaec_version, simdjson_version and uriparser_version
updated, with comments.  Findings: - (1) The libaec release asset
carries macOS AppleDouble entries (._libaec-1.1.8) next to the top
directory, so rattler-build keeps that directory. Switched to GitHub's
tag archive (sha256 7f99d00f...); the files the CMake build reads are
identical. - (2) netCDF 4.10.1 compiles
${CMAKE_INSTALL_PREFIX}/hdf5/lib/plugin into the default plugin search
path even with plugins off. That is a build path in libnetcdf.a; patch
0002 fixes it, and build.sh checks config.h. - (3) netCDF 4.10.1 finds
HDF5 through CMake's FindHDF5:   - linux and macOS: it runs zig-hdf5's
bin/h5cc.   - Windows: it sees no static marker and adds
-DH5_BUILT_AS_DYNAMIC_LIB unless HDF5_USE_STATIC_LIBRARIES=ON.   - Its
link checks need the HDF5 closure through
CMAKE_TRY_COMPILE_PLATFORM_VARIABLES; without it, NC_HAS_PAR_FILTERS
differs by OS (4.9.2 had 0 everywhere, 4.10.1 now has 1 everywhere). -
(4) netCDF 4.10.1 on Windows has two more problems:   - ncjson.h and
ncproplist.h use OPTEXPORT (__declspec(dllexport)), so -DDLLEXPORT= no
longer applies; fixed with -DOPTEXPORT=extern.   - Only libdap2 gets
CURL_STATICLIB, so ddispatch.c dllimports curl_global_init; fixed with
-DCURL_STATICLIB. - (5) netcdf_meta.h 4.10 has no NC_HAS_NC4. Added
smoke netcdf-v3.c, and nc-config derives has_nc4 from NC_HAS_HDF5. - (6)
zig-abseil run_exports x.x pins the patch level (<20250127.1). The
published zig-protobuf, zig-re2 and zig-grpc pin abseil .0 until they
are rebuilt.  Builds: all 36 packages (6 recipes x 6 subdirs) on omega
in ~/libs/b12u-data/out, tests passing, file lists compared with
universe (only versioned paths, new upstream headers and the smoke
swap). pixi run plan shows no DIFFERS rows. CONTRACT.md:392 and
DESIGN.md (gdal 3.12.4, abseil 20250127.0 rows) still need doc updates;
the reference checkout has uncommitted doc edits, so this patch does not
touch docs.

**S12-F18 V (omega, 2026-12-24/25). Updates: libxml2 2.15 and libxslt
1.1.45.** slice12 group xml: zig-libxml2 2.12.10 _4 -> 2.15.4 _0 and
zig-libxslt 1.1.43 _3 -> 1.1.45 _0 (security releases past Rtools45
parity, D125/D9 and D138/D140). zig-libxml2: zig-xz leaves host (2.15
removed LZMA and the HTTP client); configure --with-zlib --with-iconv
--without-icu --without-http --without-python; libxml-2.0.pc Requires
zlib iconv (Windows Libs -lbcrypt instead of -lws2_32); run_exports
upper_bound x -> x.x (2.14 soname .so.16 and symbol removals);
Schematron off (2.15 default); new smoke tests/smoke/libxml2-v2.c (gzip
read with XML_PARSE_UNZIP, no xz part; libxml2.c kept for the published
2.12.10 packages); test --forbid -llzma. zig-libxslt: host zig-libxml2
>=2.15.1 (configure's LIBXML_REQUIRED_VERSION); test without -llzma; new
header libxslt/transformInternals.h. Built on omega
(~/libs/b12v-xml/out): both recipes for all six subdirs with recipe
tests passing (smokes ran on linux-64; Windows and macOS link checks
only); dependents with unchanged recipes against the local 2.15.4:
zig-libarchive, zig-netcdf, zig-imagemagick, zig-librsvg, zig-gdal, each
linux-64 and win-64, all tests passing, no API break (zig-imagemagick:
deprecation warnings in coders/msl.c and svg.c). Published dependents
pin zig-libxml2 <3.0a0, so zig-libarchive, zig-netcdf, zig-librsvg,
zig-gdal, zig-imagemagick (and zig-cmake, which links libarchive's
closure) take build-number bumps and are published in the same run as
zig-libxml2 2.15.4.

**S12-F19 V (omega, 2026-12-24/25). Updates: hdf5 1.12.3.** slice12
zig-hdf5 1.12.1 -> 1.12.3 (build 0). Reason: library security fixes
CVE-2016-4332, CVE-2018-11202, CVE-2019-8396, CVE-2020-10812,
CVE-2021-37501 (1.12.3) and CVE-2020-10810 (1.12.2). It keeps the 1_12
API that hdf5r wants. Source sha256
31cdc13b1097b34f8d5bee67a8ea2ab082b7c128d817e69e04d8f59ae8aea295.
Changes: - Patch 0001 refreshed: no fuzz on 1.12.3. - New patch 0002
FindSZIP.cmake: 1.12.3 dropped the module, and the szip filter would
turn off quietly. - build.sh: H5_HAVE_VASPRINTF=0 on Windows (no
_GNU_SOURCE on MinGW in 1.12.3; zig cc refuses the undeclared
vasprintf). - build.sh: dropped the obsolete
pac_Cconftest/RUN_RESULT_VAR setup and the unused
NO_ALIGNMENT_RESTRICTIONS cache value. - Pregen H5Tinit.c kept for all
six targets. 1.12.3 H5detect.c emits the same code. gen-unix.sh with
1.12.3 on omega reproduced the four unix files except the date and two
copyright lines. Windows is confirmed by the H5detect.c diff and the 217
static asserts.  H5pubconf.h, upstream 1.12.3 effects:
H5_NO_ALIGNMENT_RESTRICTIONS is undefined. The Fortran-only
H5_HAVE_FLOAT128, H5_SIZEOF___FLOAT128, H5_SIZEOF__QUAD and
H5_PAC_C_MAX_REAL_PRECISION are undefined or empty.  Built and tested on
omega for all six subdirs; file lists are unchanged against published
1.12.1 _4. linux-aarch64 smoke OK under qemu. zig-netcdf 4.9.2 builds
and passes its smoke against 1.12.3 (linux-64).  Records to add: a D-row
for each item in decision_rows, a finding for the 1.12.3 configure
changes (FindSZIP removal, MinGW _GNU_SOURCE, alignment test removal,
Fortran-only float128 checks), and the CONTRACT.md:30 version text
(zig-hdf5 1.12.1 -> 1.12.3).

**S12-F20 V (omega, 2026-12-24/25). Updates: poppler 26.12.**
zig-poppler 26.01.0 _4 -> 26.12.0 _0 (security: Splash, SampledFunction,
JBIG2Stream, FoFiTrueType and Decrypt CVEs; ids in the recipe header).
Patches: 0001 refreshed; 0002 dropped (upstream now uses MAX_PATH); 0003
rebased onto upstream's std::string GlobalParams::appendToPath (the
patch's own path join removed). Build: ENABLE_LIBJPEG/ENABLE_LIBOPENJPEG
are bool options now; ENABLE_BROTLI=OFF and ENABLE_HARFBUZZ=OFF keep
26.01's feature set; config.h checks updated. variants.yaml
poppler_version 26.12.0; tests/r/smoke.R pdftools check expects 26.12.0.
Built and tested on omega for all six subdirs. File lists differ from
26.01.0 _4 only by upstream's header set (goo/GooLikely.h removed, Ref.h
added). zig-poppler-data 0.4.12 tests (compiled-in data, set_data_dir)
pass against it. pdftools 3.9.1 sources compile and link against
poppler-cpp 26.12.0. Has to be published together with zig-gdal 3.13.4
_0 (data group): GDAL 3.12.4's PDF driver does not compile against
Poppler 26.12, and 3.13.4 builds and passes its tests against it
(linux-64, win-64, osx-arm64).

**S12-F21 V (omega, 2026-12-24/25). Updates: proj 9.9.1, geos 3.15.1,
lcms2 2.20.** slice12 geo group (2026-12-24): zig-proj 9.7.1 _5 -> 9.9.1
_0, zig-geos 3.14.1 _5 -> 3.15.1 _0, zig-lcms2 2.18 _3 -> 2.20 _0.
Versions are in variants.yaml (proj_version, geos_version,
lcms2_version), each with a comment giving its reason for leaving
Rtools45 parity (D9, slice5 D145/D146). New sha256s are in the recipes,
with dual urls for proj and geos. Build numbers reset to 0. zig-proj
build.sh: -DPROJ_OUTPUT_NAME=proj and a guard that the installed proj.pc
says Libs -lproj. Reason: 9.9.1's proj.pc.in writes
-l@PROJ_OUTPUT_NAME@, which defaults to proj_9 on WIN32; the archive is
libproj.a, and the first win-64 build failed pkgtest on it. All 18
packages (3 recipes x 6 subdirs) built on omega (~/libs/b12v-geo/out),
and their in-build tests passed: smokes ran on linux-64, the other
subdirs were link-checked by pkgtest. File lists compared with
universe's newest builds. Only intended changes: proj adds
include/projapps_lib.h, geos adds 23 new upstream headers, lcms2 is
identical. .pc files are unchanged apart from Version. The GEOS CMake
config now exports -fopenmp-simd and HAVE_OPEN_SIMD (upstream 3.15).
Compatibility build of the unchanged zig-gdal 3.12.4 against proj 9.9.1
and geos 3.15.1 for linux-64 passed its pkgtest. Dependents to bump
(run_exports x.x pins on the old series): zig-gdal 0->1 (after
zig-poppler), zig-poppler 4->5, zig-libraw 0->1, zig-imagemagick 1->2
(after zig-libraw).

**S12-F22 V (omega, 2026-12-24/25). Updates: fontconfig 2.18.4, libpsl
0.23.3, mariadb-connector-c 3.4.12, libdeflate 1.27.** Copied slice12
HEAD into
/data/gamma/luciorq/workspaces/temp/libs-zig-pixi/b12-upd2/misc/src.
Then for each recipe: downloaded the old and new source tarballs into
misc/dl, checked the sha256 values (fontconfig against its .sha256sum,
mariadb against archive.mariadb.org sha256sums.txt, libpsl against the
GPG .sig with key 1CB27DBC98614B2D5841646D08302DB6A2670428), and diffed
the build files of the old and new versions under misc/x.  Changes: -
variants.yaml: fontconfig 2.18.4, libpsl 0.23.3, mariadb_connector_c
3.4.12, libdeflate 1.27, each with a short comment giving the reason. -
All four recipes: new sha256, build number 0, header comments updated
(the Rtools45 parity note replaced by the reason for the new version). -
fontconfig: patch 0001 dropped (upstream), patches 0002-0005 refreshed
so they apply with no offset. - mariadb: patch 0002 (ref10 include)
dropped (upstream). New patch 0002 for client_plugin.h. parsec STATIC,
parsec and zlib added to the plugin check list,
CMAKE_POLICY_VERSION_MINIMUM dropped. mariadb-v2.c smoke gets parsec and
zlib under a version guard. - libpsl: native file (zig cc, zig ar),
-Dpsl_file dropped.  Build and test on omega (~/libs/b12v-misc, pixi run
--locked build, under taskset 0-47 nice, background nohup with status
files): - linux-64, win-64 and osx-arm64 for all four recipes went into
out/. - linux-aarch64, osx-64 and win-arm64 went into out2/, as a second
stream. The four recipes do not depend on each other. - All 24 builds
passed, with each recipe's tests run inside the build. Smokes ran on
linux-64 and were linked on the other subdirs. - Every new package was
compared with the published one: payload file list and .pc diffs
(cmp.sh, pcdiff.sh). - An extra header check confirmed that upstream's
client_plugin.h breaks consumers and that the patched one does not.
fix.patch is computed against the slice12 working tree. Its zig-libpsl
recipe line already has the ASCII 'Ruehsen' fix there. 'git apply
--check' passes. The patched files are byte-identical to the tree that
was built on omega.

**S12-F23 V (omega, 2026-12-24/25). zig-unixodbc 2.3.14 and CRAN odbc
1.7.2 (linux-64).** zig-unixodbc builds and passes its test for
linux-64, linux-aarch64, osx-64 and osx-arm64 (the smoke, which needs no
driver, runs on linux-64: SQLDrivers, SQLDriversW, SQLDataSources,
SQLGetInstalledDrivers over a temporary odbcinst.ini/odbc.ini, "Can't
open lib" for a missing driver library, IM002 for an unknown DSN); two
builds in different out dirs give byte-identical packages. conda-forge
r-base 4.6.2 with gcc plus zig-unixodbc from the local channel (no
conda-forge unixodbc): `R CMD INSTALL odbc_1.7.2.tar.gz` took
`odbc_config --cflags/--libs` and linked `-lodbc -lpthread -lltdl -ldl
-liconv`; odbc.so needs no libodbc. An R session needs `odbc_config` on
PATH: odbc's locate_install_unixodbc() (R/utils.R) must find
libodbcinst.{so,a} in `--lib-prefix`, else dbConnect stops with "Unable
to locate the unixODBC driver manager", so libodbcinst.a ships (D429).
With conda-forge's psqlODBC 17.00.0008 from a separate env against a
throwaway PostgreSQL 19 server: dbConnect, dbWriteTable(head(mtcars))
and a query (n=6, sum(cyl)=36) worked. Review: the plan-recipes.py
change defined a module function `subdirs()` that main() shadowed with
a local `subdirs` list, which would raise UnboundLocalError on every
plan run; renamed recipe_subdirs() before any run.

**S12-F24 V (omega, 2026-12-24). A local rebuild under an unchanged file
name is tested against the rattler cache's first copy** (as S12-F10's
side finding): rattler-build warns "hash mismatch ... fetching package"
and still runs the old test lines. CI starts with an empty cache; local
scripts delete the cache entry before a rebuild under the same name.

**S12-F25 V (omega and gamma, 2026-12-25). zig-gdal 3.13.4 against
zig-libtiff 4.7.2: duplicate libtiff symbols.** Whole-set round A
(linux-64, osx-arm64): zig-gdal 3.13.4 _0 built, then its package test
failed on the duplicate C-linkage symbol check (pkgtest2): libgdal.a and
libtiff.a both define _TIFFAdd64, _TIFFAddSSize,
_TIFFCastUInt64ToUInt32, _TIFFComputeBitOffset, _TIFFComputeRowOffset,
_TIFFComputeRowSize64, TIFFGetMaxCompressionRatio,
_TIFFResetTifDirAndInitStrileCounters and _TIFFStrileSize64. GDAL keeps
its internal libtiff (LERC codec, S10-F7) and renames its symbols with
frmts/gtiff/libtiff/gdal_libtiff_symbol_rename.h, which in 3.13.4 misses
these (tif_aux.c, tif_compress.c, tif_dir.c, tif_strip.c) and three of
tif_hash_set.c (TIFFHashSetClear, TIFFHashSetForeach,
TIFFHashSetRemoveDeferRehash; found by listing the non-static
definitions of the 58 internal libtiff sources against the header: 374
definitions, 14 unrenamed, TIFFInitZSTD already patched by 0002,
TIFFReadDirEntryCheckedRationalDirect under #if 0). The three
tif_hash_set.c functions are under `#ifdef notused` and are not
compiled, so only the nine reach libgdal.a. zig-libtiff 4.7.1
did not define the nine, so the update agent's build against the
published libtiff passed. Fix: recipes/zig-gdal/0004-rename-internal-libtiff-new-symbols.patch renames the nine and the
three unused ones with GDAL's gdal_ prefix. Check on gamma (light, one
job, 2026-12-25): the 41 core internal libtiff sources (tif_jpeg_12.c
left out, no optional codec defines) compiled with zig 0.17.1 cc
-DRENAME_INTERNAL_LIBTIFF_SYMBOLS for x86_64-linux-musl; nm -g
--defined-only: 304 external definitions each; with 0002 only, 9
without the gdal_ prefix (exactly the nine above); with 0002 and 0004,
0 (script b12-arm/gdalsym.sh in the slice12 scratch dir). The codec
sources whose *_SUPPORT macro was not set (lzma, webp, lerc, jpeg,
zstd, deflate) are not covered by this check. Re-verification of
zig-gdal on all subdirs waits for omega (offline from about 05:55Z).

**S12-F26 V (omega ~/libs/b12-rsvg263, 2026-12-25). zig-librsvg
2.63.5.** librsvg 2.62.4 vendors url 2.5.8 (RUSTSEC-2026-0592,
GHSA-hrj5-67jp-wqp9, stack overflow in Url::origin); 2.63.5 locks url
2.5.9, and its meson/query-rustc.py prints native-static-libs with
dict.fromkeys (upstream's form of S12-F7's fix), so patch 0002 is
dropped and the .pc order stays rustc's. MSRV 1.92.0 (rust 1.100.1
here), cargo-c 0.10.10 or later (0.10.28). Patch 0001 and
locale_config-env-only.patch apply unchanged (locale_config 0.3.0 is
still the only objc/Foundation user). pixi run crate-sources: 357 -> 350
crates (129 unchanged, 228 removed, 221 added). Builds (fence strict,
separate source copies, fresh LIBS_ZIG_OUT each, dir names of different
lengths, in parallel under load ~100-135): linux-64 x2 and win-64 x2
gave byte-identical .conda files (linux-64 payload 136850f1fd58cf33,
win-64 ff228a5350c39725); the linux-64 smoke ran OK; 0 C symbols defined
in two archives on both; osx-arm64, osx-64, linux-aarch64 and win-arm64
built ok (logs not checked: omega went offline). librsvg-2.a against
universe 2.62.4 _0: linux-64 50.9 MB / 465 members (51.7 MB / 468),
win-64 47.4 MB / 670 (47.9 MB / 673). New Libs order: linux -lutil -lrt
-lpthread -lm -ldl -lunwind; win-64 -lkernel32 -lntdll -luserenv
-lws2_32 -ldbghelp -lapi-ms-win-core-synch-l1-2-0 -lm -lunwind.
zig-imagemagick (linux-64) builds against it in the same channel and its
smoke renders the SVG through rsvg. These builds resolved universe's
published host dependencies; the slice build against the slice12
freetype, fontconfig, harfbuzz and libxml2 waits for omega.
Consumer-visible: 2.63.4 applies EXIF orientation to embedded images
(`image-orientation: none` restores the old result), 2.63.0 renders
embedded SVG at device resolution, 2.63.3 caps embedded raster images at
512 MB unless RSVG_HANDLE_FLAG_UNLIMITED.

**S12-F27 V (omega, 2026-12-29). pcre2 10.50 visibility on three
subdirs.** Round A packages (zig-pcre2 10.50 _0: linux-64 c370bb9,
osx-arm64 c372dca, win-64 e330ff9), libpcre2-8.a, llvm-nm and
llvm-readelf/objdump 22: linux-64 88 public pcre2_* FUNC and 65 internal
_pcre2_* (34 FUNC, 31 OBJECT), all GLOBAL HIDDEN; osx-arm64 the 88
public and the 65 internal are private external (one non-external
static data symbol, _pcre2_jit_compile_8.executable_allocator_is_working).
A shared object linking libpcre2-8.a with one function f calling
pcre2_compile and pcre2_code_free (zig 0.17.1 cc -shared -DPCRE2_STATIC,
script b12-tools/b12-pcre2vis.sh in the slice12 scratch dir): linux-64
.so dynamic symbols f only; osx-arm64 .dylib exports _f (and the linker's
___dso_handle, __mh_dylib_header); win-64 .dll without dllexport exports
f and three MinGW CRT helpers (_CRT_INIT, __mingw_module_is_dll,
atexit: lld's MinGW auto-export leaves archive members out), with f
dllexport'ed only f. No pcre2 symbol leaves a consumer's shared object
on any of the three. COFF has no visibility; the other three subdirs
use the same build.sh and toolchain flags.

**S12-F28 V (PR 61 CI run 52624426555 and omega, 2026-12-30). CI,
round B, reproducibility.** CI at 5674e0d: plan, toolchain, the six
cross-a and six cross jobs, the twelve test jobs and alignment passed;
the package tests that passed are the plan's lists: 64 recipes on
linux-aarch64, osx-64 and osx-arm64, 65 on linux-64 (with zig-toolchain),
63 on win-64 and win-arm64 (no zig-unixodbc, the D426 plan output). The
native smokes in those test jobs cover the fontconfig fallback config
(Windows) and font matching (linux, macOS), mariadb-connector-c's TLS
library (OpenSSL 3) and every static client plugin, hdf5's native types
including long double, poppler-data's Windows temp-file path (patch
0003, no files left) and poppler rendering. r-consumer win-64 and
win-arm64 failed at "Consumer env": r-zig-slim 4.6.2 _18 requires
zig-zstd >=1.5.7,<1.6.0a0, and universe's 1.5.7 is excluded by strict
channel priority (the run's channel holds zig-zstd 1.6.0). Universe's
r-zig-slim _18 and r-zig-base _19 (win-arm64 repodata, 2026-12-30) also
cap zig-zlib <1.4, zig-harfbuzz <13, zig-freetype <2.15, zig-fontconfig
<2.18, zig-cairo <1.19, zig-pango <1.59, zig-libdeflate <1.26 (this
repo's x.x run_exports carried into r-zig's run dependencies) and
zig-pcre2 10.47.* (r-zig's own pin); r-zig build 20 locks the same
versions (r-zig-pixi, 2026-12-30). Decision D434.
Round B (omega, tree 5674e0d, all six subdirs in parallel on CPUs 0-39,
2026-12-30): every recipe ok on every subdir, no failure; zig-gdal with
patch 0004 built (445 s on linux-64).
Payloads compared by info/paths.json sha256 per path (script
b12-tools/b12-cmp.py in the slice12 scratch dir). Round A against round
B: 244 identical (linux-64 87, osx-arm64 87, win-64 70); osx-arm64
zig-imagemagick 2 differs only in svg.o's librsvg version constants
(2.62.4 in round A's tree, 2.63.5 in round B's); round A's osx-arm64
zig-libgifski file was truncated when omega went down. Round B against
CI: all other packages identical on every subdir (63 per subdir), two
differ:
- zig-netcdf, all six subdirs: libnetcdf.a member attr.c.o
  (NC3_inq_attname). 4.10.1's tarball ships libsrc/attr.c generated
  from an older attr.m4: attr.m4 bounds the name copy by NC_MAX_NAME,
  the shipped attr.c does not. libsrc/CMakeLists.txt (GEN_m4) generates
  attr.c, ncx.c and putget.c when find_program finds m4 and uses the
  shipped copies otherwise. CI's runner: "Found m4: /usr/bin/m4"; omega:
  "m4 not found". CMake searches /usr/bin by itself, the gap fence.sh's
  header names (the fence covers PATH lookups only). Decision D435.
- zig-unixodbc, linux-64 and linux-aarch64: the installed
  unixodbc_conf.h's LT_DLSEARCH_PATH, libtool's probe of the build
  machine's /etc/ld.so.conf (omega: /usr/local/lib/x86_64-linux-gnu and
  /usr/lib/x86_64-linux-gnu; CI's runner adds
  /usr/lib/x86_64-linux-gnu/libfakeroot and /usr/lib32). Decision D436.
A scan of every round B linux-64 and linux-aarch64 payload for those
directories, libfakeroot and /home/luciorq found only zig-unixodbc, and
/usr/lib32 in zig-cmake (CMake's own built-in search list).
Tree C (5674e0d with D435 and D436), omega: zig-netcdf on six subdirs
and zig-unixodbc on four built and passed their tests; the netcdf log
says "Found m4: $BUILD_PREFIX/bin/m4". zig-netcdf's payloads are
identical to CI's on all six subdirs (new build strings: m4 is in the
hash). zig-unixodbc's LT_DLSEARCH_PATH is "/lib:/usr/lib" on both linux
subdirs, the rest of its payload identical to CI's (same build strings:
build.sh is not in the hash; nothing is published yet).
`pixi run prepush` over tree C and the six output dirs (round B plus the
tree C rebuilds): plan rc=0 (232 s), 382 new rows, no DIFFERS;
check-alignment with CI's --expect=win-64,win-arm64 rc=0, 383 new (the
plan's 382 and zig-toolchain 0.4.0 _6), 194 already published (every
rebuild's whole-file sha256 differs, so --skip-existing keeps universe's).

**S12-F29 V (PR 61 CI run 52746409623 at 02ae103, both legs,
2026-12-30).** The run (12:06Z to 18:35Z) concluded success: plan, both
toolchain jobs, 12 cross-a and 12 cross jobs, alignment and the 24 test
jobs passed; publish skipped (pull request). Each test job's summary
line reads "0 failed", and the tested counts are the plan's on both
legs: linux-64 65, linux-aarch64, osx-64 and osx-arm64 64, win-64 and
win-arm64 63. No warning annotation. r-consumer win-64 and win-arm64
failed with the S12-F28 solve error (r-zig-slim _18, zig-zstd
<1.6.0a0) and, report-only since D434, did not fail the run; main has no
branch protection or ruleset, so no check is required.
Payloads by info/paths.json sha256 (b12-cmp.py, b12-cmp2.py):
- default leg against run 52624426555 (5674e0d): every package identical
  except zig-unixodbc on linux-64 and linux-aarch64 (unixodbc_conf.h
  only, D436) and zig-netcdf on six subdirs (new build strings, D435).
- default leg against tree C (omega): zig-netcdf on six subdirs and
  zig-unixodbc on four identical, same file names. D435 and D436 are
  verified on CI.
- conda-forge-zig leg against default leg: every package differs (65,
  64, 64, 64, 63, 63; zig-poppler-data in its provenance file only).
  Expected: the provenance file names the zig binary, and conda-forge's
  clang ident is in every object (S8-F21; slice8 notes the same for
  #33's run). The leg is never published (D250).

**S12-F30 V (release, main run 52821018414, 2026-12-30/31).** PR 61
merged 19:13Z (merge commit ccbae35, tree equal to the PR head 173455b);
CONDA_PUBLISH was set when the push run was created. The leftover PR run
of the docs commit (52820990075) was cancelled (D264). Attempt 1: cross
osx-arm64 failed when cairographics.org did not answer for
cairo-1.18.6.tar.xz ("Failed to download from URL: Request failed after
3 retries", 21:01Z to 21:03Z; the URL answered in 1.5 s minutes later); test
osx-arm64 1/2 and 2/2 ("Artifact not found: channel-osx-arm64-default")
and alignment (28 FAIL rows, each "missing from expected subdir
osx-arm64", the cross-stage recipes; the published comparison OK)
failed from that only; r-consumer failed with the S12-F28 solve error.
Every other job passed. `gh run rerun --failed` (CONDA_PUBLISH set
again first, since re-run attempts are not documented to keep the
original run's vars): attempt 2 concluded success, publish 03:32Z to
03:54Z, 383 files in 4 batches (100, 100, 100, 83), none skipped, and its
GraphQL check "verified on universe: 383 of 383". Checks after it:
- universe's sharded repodata (repodata_shards.msgpack.zst, 03:42Z)
  against the main run's artifacts: 383 of 383 equal in sha256, depends
  and constrains (b12-tools/b12-verify-shards.py); the names are the
  build list sent to r-zig-pixi before the merge. noarch
  zig-font-ttf-liberation was published before; --skip-existing kept
  universe's file.
- payloads (info/paths.json sha256) of the main run against PR run
  52746409623: identical for every package on every subdir (384 with
  noarch).
- universe's plain repodata.json (and .json.zst) still carried
  Last-Modified 2026-12-30 13:41Z at 03:57Z, without the new files,
  while the shards and the files themselves were served. The local
  channel's sync (rz-chan.py) reads repodata.json. All six subdirs'
  repodata.json were regenerated by 04:25Z (about 30 min after the
  upload; Cache-Control max-age=1800), and then listed the 383 files
  with the artifacts' sha256, depends and constrains
  (b12-tools/b12-verify-pub.py).
- `rz-push.sh sync` at about 04:28Z: 483 new (the 383 and other projects'
  uploads), no local build replaced; the local channel's published.tsv
  holds the 383 with the artifacts' sha256. The sync also reported 12
  flang-rt-zig and llvm-openmp 23.1.5 build 6 files as no longer in the
  public index (flang-pixi's, removed from universe on purpose, not this
  slice's).
The publish job's D426 condition and D434's 'failure' alternative ran
on main: r-consumer failed (report-only) and publish ran.

## Not verified

State 2026-12-31, after S12-F30.

- r-consumer (D434): no R package is built against slice12's libraries
  until r-zig relocks against them on universe; r-consumer then pins that
  build and is required again.
- Native runs beyond the CI smokes (S12-F28): a mariadb-connector-c TLS
  connection to a server, and the libpsl, libdeflate and libarchive
  Windows code paths their smokes do not reach.
- CVE and advisory ids in the decision rows come from the update agents'
  reading of upstream release notes; a second reviewer re-checked the
  sha256s and the patches, not every advisory id.
