# libs-zig-pixi

Third-party C and C++ libraries rebuilt with `zig cc` / `zig c++` and published as conda packages; the two Rust libraries (zig-libgifski, zig-librsvg) are built with cargo, with zig as C compiler and linker.

**Status:** 120 recipes, one package each (22 new in slice 13, published on prefix.dev `universe` with the slice 13 release; the others are published there), for win-64, win-arm64, linux-64, linux-aarch64, osx-64 and osx-arm64: libraries, plus the cmake program (zig-cmake) and the build tool (zig-toolchain, linux-64 only); zig-libgnurx, a regex library for Windows, and zig-msmpi, the MS-MPI SDK (mpi.h and an import library for the system's msmpi.dll), only for the two Windows subdirs; zig-unixodbc, the ODBC driver manager, and zig-mpich (MPICH) only for the four linux and macOS subdirs (on Windows ODBC is the system's odbc32 and MPI zig-msmpi); zig-libapparmor, the AppArmor library, only for linux-64 and linux-aarch64; zig-font-ttf-liberation (fonts, data only) as one noarch package. They let R packages build from source with [r-zig](https://github.com/luciorq/r-zig-pixi) without Rtools or system libraries: the first slice served sf, terra, gdalraster and s2 on Windows; later slices added the libraries behind gmp, igraph, units, gsl, RPostgres, the image and text stacks, hdf5r, ncdf4, arrow, magick, curl, OpenBLAS, gRPC, LAPACK, odbc, rjags (JAGS), Rmpi and pbdMPI, Rsymphony and pcaL1, flint, sparselu (SuiteSparse), redland, RQuantLib and impARI, OpenCL, RAppArmor, av (FFmpeg), opencv and more. The list per slice is in `.github/devdocs/CONTRACT.md` (section 1).

## Why

On Windows the zig toolchain cannot use conda-forge's libraries (MSVC C++ ABI) or Rtools' x86_64 tree (GCC libstdc++). These packages are built by zig itself, with libc++, as static archives. The repo is platform-general: Windows was the first slice; linux and macOS followed from slice 7 (glibc 2.17 and macOS 13.0 floors).

## Packages

- Channel: [`universe`](https://prefix.dev/channels/universe) on prefix.dev. List it before conda-forge.
- Names: `zig-<upstream name>` (`zig-zlib`, `zig-gdal`, ...), so they never shadow conda-forge packages. The cross toolchain is `zig-toolchain` (linux-64 only, the build tool, not for consumers).
- Static archives (`lib<n>.a`); no DLL or shared object, with four exceptions: zig-openblas also ships the shared library R's BLAS dispatcher loads (`libopenblas_zig`); zig-onetbb ships oneTBB's shared tbb and tbbmalloc in `lib/shared/` for RcppParallel; zig-jags ships shared objects with no code under the module names rjags loads (its modules are in the static libjags.a); zig-msmpi's libmsmpi.a is an import library for the system's msmpi.dll (no DLL) (CONTRACT.md section 2).
- Versions: Rtools45 build 6768's where Rtools45 ships the library, except where a security release replaced it (about 40 libraries in slice 12) and, for a library new in slice 13, the last bugfix release of the Rtools45 series when later releases fix wrong results, crashes or security bugs without CVE ids (the COIN-OR stack, FFmpeg 7.1.6, LAME 3.101); slice 13's SuiteSparse is 7.14.1, not Rtools45's 5.10.1, for its pkg-config files and header layout; a library Rtools45 does not ship takes the newest stable release (JAGS, MPICH, the OpenCL loader, libapparmor). `variants.yaml` and each recipe name the fixes, `.github/devdocs/CONTRACT.md` what changes for consumers.
- Build strings `zig_<hash>_<build_number>`; a new version starts at build 0.
- `manifest/universe.tsv`: the newest published build of every zig-* library per subdir (file, sha256, pkg-config modules, archives, zig-* requirements), regenerated with `pixi run manifest` after a publish (CONTRACT.md section 1).

## Layout in an environment

Every package installs into a private sub-prefix that no conda-forge package touches:

```
<envdir>/zig-libs/<zig-triple>/
  include/
  lib/lib<n>.a
  lib/pkgconfig/<n>.pc      # closed and relocatable
  lib/shared/               # zig-onetbb only
  lib/JAGS/modules-5/       # zig-jags's module stubs (linux, macOS)
  JAGS/                     # zig-jags on Windows: the JAGS installer layout (JAGS_ROOT, JAGS_HOME)
  lib/cmake/
  bin/                      # a few packages only (below)
  share/<name>/             # proj, gdal, poppler, udunits, grpc, cmake-<maj>.<min>, WebP, opencv4
  licenses/<pkg>/
  provenance/zig-<pkg>.txt  # the zig that built the package
```

`bin/` holds protoc and its plugins (zig-protobuf), xz (zig-xz), cmake (zig-cmake), grpc_cpp_plugin (zig-grpc), glib-mkenums and glib-genmarshal (zig-glib), gsl-config (zig-gsl), jags (zig-jags; on Windows jags-terminal.exe and jags.bat under JAGS/<r_arch>/bin) and, on linux and macOS only, the config scripts nc-config, h5cc, pg_config, mariadb_config, mysql_config, curl-config, odbc_config, quantlib-config and mpicc, and Hydra's mpiexec, mpiexec.hydra, mpirun and hydra_pmi_proxy (zig-mpich) (CONTRACT.md section 2).

`<envdir>` is `$PREFIX/Library` on Windows and `$PREFIX` on linux and macOS; the directory is zig's triple without the floor: `x86_64-windows-gnu`, `aarch64-windows-gnu`, `x86_64-linux-gnu`, `aarch64-linux-gnu`, `x86_64-macos`, `aarch64-macos`. r-zig finds this directory by itself.

## Building a recipe locally

Requires [pixi](https://pixi.sh) on linux-64. Every subdir is cross-built on linux.

```sh
pixi run build-toolchain          # zig-toolchain (linux-64), needed by every recipe
pixi run build <pkg> <subdir>     # for example: pixi run build zig-zlib win-64; other zig-* dependencies come from universe; a recipe that skips the subdir (zig-libgnurx, zig-msmpi, zig-unixodbc, zig-mpich, zig-libapparmor) builds nothing
pixi run build-libs <subdir>      # every library recipe, in dependency order
pixi run build-noarch             # the noarch recipe (zig-font-ttf-liberation)
pixi run plan                     # which recipes CI would build (the ones whose file is not on universe yet); exit 1 on a DIFFERS row
pixi run check-alignment          # one build number per package across subdirs
pixi run prepush                  # before a push, on the build host: plan, then check-alignment of the local builds against universe
pixi run smoke <modules> <sources> [<subdir>]   # win-64 or win-arm64; keep smoke executables, e.g. pixi run smoke sqlite3 sqlite.c
```

CI (`.github/workflows/build.yml`) builds only the recipes whose package is not on universe yet, with the same tasks on linux, and tests each subdir's packages on its own runner (`windows-latest`, `windows-11-arm`, `ubuntu-26.04`, `ubuntu-26.04-arm`, `macos-26-intel`, `macos-26`); the r-consumer job builds R packages from source against them on both Windows arches. A published package whose recipe or test files changed fails the run until its `build.number` is bumped. A manual run (`gh workflow run build.yml -f recipes="zig-libcurl"` or `-f full=true`) or the `full-ci` label on a pull request builds more. The publish job uploads the new files to universe only on main, with the `CONDA_PUBLISH` variable set.

The exact task names and arguments are defined in `pixi.toml`. `zig-toolchain` is built first, into the local output channel (`$LIBS_ZIG_OUT`, default `output/`), and every other recipe uses it. Set `LIBS_ZIG_OUT`, `RATTLER_CACHE_DIR` and `ZIG_GLOBAL_CACHE_DIR` to a disk with room; a GDAL build is large. Every build task runs rattler-build through `.github/scripts/fence.sh`, so a build script finds no build tool that its recipe does not declare, and then `.github/scripts/canonicalize.sh`, which rewrites rattler-build's per-build metadata so that two builds of the same payload give the same bytes.

The published packages are built with upstream zig: the ziglang.org 0.17.1 archive, sha256 pinned. The build tasks download it once into `.zig-upstream/` (`pixi run fetch-zig`), and the default env's `ZIG_BIN` points at it. Each package records the zig that built it in `zig-libs/<dir>/provenance/<package>.txt`. The `conda-forge-zig` pixi env builds with conda-forge's zig instead (`pixi run -e conda-forge-zig build-toolchain`, then `pixi run -e conda-forge-zig build ...`; output in `output-conda-forge/`). Such builds are a check and are never uploaded.

## Documentation

- `.github/devdocs/DESIGN.md`: the design and its decisions (the first slice's record; later changes are in the branch PLAN.md files).
- `.github/devdocs/CONVENTIONS.md`: repo rules.
- `.github/devdocs/CONTRACT.md`: what the packages promise their consumers (r-zig-pixi first).
- `.github/devdocs/ZIG-TOOLCHAIN.md`: the zig toolchain register shared with r-zig-pixi and flang-pixi; the shared rules' code is [zig-toolchain-core](https://github.com/luciorq/zig-toolchain-core), named by url and hash in `toolchain/build.zig.zon`.
- `.github/devdocs/<branch>/PLAN.md`: per-branch plan, decisions and findings; the directory is the milestone or slice (`m0`, `m5`, `slice1`, ...).

## License

The recipes and tooling are MIT (see `LICENSE`). Each built package carries its upstream library's own licence.
