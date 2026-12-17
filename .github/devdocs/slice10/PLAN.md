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
