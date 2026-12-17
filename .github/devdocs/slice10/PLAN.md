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
