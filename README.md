# libs-zig-pixi

Third-party C and C++ libraries rebuilt with `zig cc` / `zig c++` and published as conda packages.

**Status:** about 90 libraries published on prefix.dev `universe` for win-64, win-arm64, linux-64, linux-aarch64, osx-64 and osx-arm64 (zig-libgnurx, a regex library for Windows, only for the two Windows subdirs). They let R packages build from source with [r-zig](https://github.com/luciorq/r-zig-pixi) without Rtools or system libraries: the first slice served sf, terra, gdalraster and s2 on Windows; later slices added the libraries behind gmp, igraph, units, gsl, RPostgres, the image and text stacks, hdf5r, ncdf4, arrow, magick, curl, OpenBLAS and more. The list per slice is in `.github/devdocs/CONTRACT.md` (section 1).

## Why

On Windows the zig toolchain cannot use conda-forge's libraries (MSVC C++ ABI) or Rtools' x86_64 tree (GCC libstdc++). These packages are built by zig itself, with libc++, as static archives. The repo is platform-general: Windows was the first slice; linux and macOS followed from slice 7 (glibc 2.17 and macOS 13.0 floors).

## Packages

- Channel: [`universe`](https://prefix.dev/channels/universe) on prefix.dev. List it before conda-forge.
- Names: `zig-<upstream name>` (`zig-zlib`, `zig-gdal`, ...), so they never shadow conda-forge packages. The cross toolchain is `zig-toolchain`.
- Static archives (`lib<n>.a`); no DLL or shared object, with one exception: zig-openblas also ships the shared library R's BLAS dispatcher loads (`libopenblas_zig`, CONTRACT.md).
- Build strings `zig_<hash>_<build_number>`.

## Layout in an environment

Every package installs into a private sub-prefix that no conda-forge package touches:

```
<envdir>/zig-libs/<zig-triple>/
  include/
  lib/lib<n>.a
  lib/pkgconfig/<n>.pc      # closed and relocatable
  bin/                      # only zig-protobuf (protoc), zig-cmake (cmake) and, on linux and macOS, the config scripts gsl-config, nc-config, h5cc
  lib/cmake/
  share/{gdal,proj}/
  licenses/<pkg>/
```

`<envdir>` is `$PREFIX/Library` on Windows and `$PREFIX` on linux and macOS; the directory is zig's triple without the floor: `x86_64-windows-gnu`, `aarch64-windows-gnu`, `x86_64-linux-gnu`, `aarch64-linux-gnu`, `x86_64-macos`, `aarch64-macos`. r-zig finds this directory by itself.

## Building a recipe locally

Requires [pixi](https://pixi.sh) on linux-64. Every subdir is cross-built on linux.

```sh
pixi run build-toolchain          # zig-toolchain (linux-64), needed by every recipe
pixi run build <pkg> <subdir>     # for example: pixi run build zig-zlib win-64; other zig-* dependencies come from universe
pixi run build-libs <subdir>      # every library recipe, in dependency order
python3 .github/scripts/plan-recipes.py   # which recipes CI would build: the ones whose file is not on universe yet
pixi run check-alignment          # one build number per package across subdirs
pixi run smoke <modules> <sources> [<subdir>]   # keep smoke executables, e.g. pixi run smoke sqlite3 sqlite.c
```

CI (`.github/workflows/build.yml`) builds only the recipes whose package is not on universe yet, with the same tasks on linux, and tests each subdir's packages on its own runner (`windows-latest`, `windows-11-arm`, `ubuntu-26.04`, `ubuntu-26.04-arm`, `macos-26-intel`, `macos-26`); the r-consumer job builds R packages from source against them on both Windows arches. A published package whose recipe or test files changed fails the run until its `build.number` is bumped. A manual run (`gh workflow run build.yml -f recipes="zig-libcurl"` or `-f full=true`) builds more.

The exact task names and arguments are defined in `pixi.toml`. `zig-toolchain` is built first, into the local output channel, and every other recipe uses it. Set `RATTLER_CACHE_DIR` and `ZIG_GLOBAL_CACHE_DIR` to a disk with room; a GDAL build is large.

The published packages are built with upstream zig: the ziglang.org 0.17.1 archive, sha256 pinned. The build tasks download it once into `.zig-upstream/` (`pixi run fetch-zig`), and the default env's `ZIG_BIN` points at it. Each package records the zig that built it in `zig-libs/<dir>/provenance/<package>.txt`. The `conda-forge-zig` pixi env builds with conda-forge's zig instead (`pixi run -e conda-forge-zig build ...`, output in `output-conda-forge/`). Such builds are a check and are never uploaded.

## Documentation

- `.github/devdocs/DESIGN.md`: the design and its decisions (the first slice's record; later changes are in the branch PLAN.md files).
- `.github/devdocs/CONVENTIONS.md`: repo rules.
- `.github/devdocs/CONTRACT.md`: what the packages promise their consumers (r-zig-pixi first).
- `.github/devdocs/ZIG-TOOLCHAIN.md`: the zig toolchain register shared with r-zig-pixi and flang-pixi; the shared rules' code is [zig-toolchain-core](https://github.com/luciorq/zig-toolchain-core), named by url and hash in `toolchain/build.zig.zon`.
- `.github/devdocs/<branch>/PLAN.md`: per-branch plan, decisions and findings.

## License

The recipes and tooling are MIT (see `LICENSE`). Each built package carries its upstream library's own licence.
