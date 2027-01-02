# The interface between libs-zig-pixi and its consumers

A record that holds across branches, like CONVENTIONS.md. It states what
libs-zig-pixi (the producer) promises to anyone who installs its zig-*
packages, and what r-zig-pixi (the first consumer, luciorq/r-zig-pixi)
does with them. Each repository changes its own side freely as long as
this file stays true; a change to the file is a contract change (see
"Changing the contract"). Lines cited as of libs-zig-pixi 6b249e7 and
r-zig-pixi 8e8bc72 (2026-11-23); entries added later name the slice and
decision that made them. The cited files are the authority when they
differ from this summary.

## 1. Channel and names

- Channel: prefix.dev `universe` (`https://prefix.dev/universe`), public,
  no login for downloads (m5/PLAN.md M5-F25). universe has no base
  relation, so a consumer lists it before conda-forge (DESIGN.md 2).
- Names: `zig-<upstream name>` (CONVENTIONS.md). Every library is built
  for all six subdirs except zig-libgnurx and zig-msmpi (win-64 and
  win-arm64 only; slice10 D304, slice13 MPI-D7, MPI-D9), zig-unixodbc and
  zig-mpich (linux-64, linux-aarch64, osx-64 and osx-arm64 only; slice12
  D426, slice13 MPI-D1) and zig-libapparmor (linux-64 and linux-aarch64
  only; slice13 SMALL-D6, SMALL-D8). By slice: first slice zig-zlib, zig-sqlite,
  zig-expat, zig-openssl, zig-abseil, zig-onetbb, zig-geos, zig-proj, zig-gdal; from slice 2
  batch 1 (slice2/PLAN.md) also zig-gmp (with gmpxx), zig-mpfr,
  zig-glpk; from batch 2 zig-nlopt, zig-udunits2; from batch 3 zig-gsl
  (libgsl.a and GSL's own CBLAS, libgslcblas.a); zig-libpq (libpq.a with
  libpgcommon.a and libpgport.a, LDAP and OpenSSL as Rtools45's); the
  text stack (D122): zig-libpng, zig-libjpeg (IJG 9f), zig-libwebp,
  zig-libtiff, zig-freetype, zig-fribidi, zig-harfbuzz, and the
  compression libraries zig-zstd, zig-xz, zig-libdeflate, zig-brotli,
  zig-bzip2; zig-libxml2 (libxml-2.0.pc, with zlib and iconv; lzma
  too up to 2.12.10, slice12 D398) and zig-libiconv (iconv.pc: the
  name Rtools45 ships) (D125); the data
  stack (D126 B, D127 C): zig-hdf5 1.12.3 (hdf5.pc, hdf5_hl.pc, szip),
  zig-netcdf 4.10.1 (netCDF-4, HDF4, DAP2/DAP4, szip, NCZarr file store),
  zig-libcurl 8.24.0 (Schannel, Windows' CA store), zig-hdf4 4.2.15
  (df.pc, mfhdf.pc), zig-libaec 1.1.8 (szip.pc, libaec.pc); from slice 3
  (slice3/PLAN.md) zig-libcurl's dependencies zig-libssh2 1.11.1,
  zig-nghttp2 1.68.1, zig-libidn2 2.3.8, zig-libunistring 1.4.1,
  zig-libpsl 0.23.3 (D130), zig-libgnurx 2.6.1 (regex.pc, D131) and
  zig-protobuf 29.5 (protobuf.pc, protobuf-lite.pc, utf8_range.pc, with
  protoc.exe; D132); from slice 4 (slice4/PLAN.md) zig-arrow 26.0.1
  (arrow.pc, parquet.pc, arrow-compute.pc, arrow-acero.pc,
  arrow-dataset.pc and lib/cmake/Arrow/ArrowOptions.cmake; its headers
  need C++20) on zig-lz4 1.10.0, zig-snappy 1.2.2, zig-re2 2024.07.02,
  zig-utf8proc 2.10.0, zig-thrift 0.24.0, zig-simdjson 4.6.11 and
  zig-uriparser 1.0.3 (D136; Arrow 26.0.1 pins 4.6.4 and 1.0.2, the
  fix releases of the same series replace them, slice12 D393, D394);
  zig-libsodium 1.0.21, zig-fftw 3.3.10
  (fftw3, fftw3f, fftw3l), zig-hiredis 1.3.1 (with hiredis_ssl;
  hiredis.pc and hiredis.h still say 1.3.0, upstream did not bump
  HIREDIS_PATCH, slice12 D371),
  zig-oniguruma 6.9.8, zig-jq 1.8.2 (libjq.pc and jq.pc), zig-libxslt
  1.1.45 (libxslt.pc, libexslt.pc), zig-pcre2 10.50, zig-libssh 0.11.5
  (OpenSSL) and zig-libgit2 1.9.8 (D138); from slice 5 (slice5/PLAN.md)
  zig-libzmq 4.3.5 (libzmq.pc, CURVE through libsodium, no IPC or DRAFT),
  zig-libarchive 3.8.12 (OpenSSL digests, on Windows from 3.8.12 CNG for
  MD5 and SHA and OpenSSL for RIPEMD-160, slice12 D375; CNG for zip AES),
  zig-mariadb-connector-c 3.4.12 (libmariadbclient.pc and libmariadb.pc,
  OpenSSL TLS, every client plugin built in; section "Slice 12 version
  changes"), zig-mimalloc 3.4.1 (no
  malloc override; zig-arrow 26.0.1 build 1 uses it for its default
  memory pool, D150), zig-pixman 0.46.4, zig-fontconfig 2.18.4 (a
  compiled-in Windows fallback config: Windows and per-user font
  folders, no message when no fonts.conf exists, sans/sans-serif Arial,
  serif Times New Roman, mono/monospace Courier New, D152), zig-cairo
  1.18.6 (FreeType, fontconfig, Win32, DirectWrite, PNG, PDF, PS, SVG,
  script; cairo.pc carries -DCAIRO_WIN32_STATIC_BUILD, D149), zig-lcms2
  2.20, zig-openjpeg 2.5.4 (libopenjp2.pc, -DOPJ_STATIC), zig-poppler
  26.12.0 (poppler.pc and poppler-cpp.pc, Splash, Windows font lookup,
  no signatures) and zig-poppler-data 0.4.12 (poppler-data.pc's
  poppler_datadir); zig-libtiff 4.7.1 build 1 adds libtiffxx.a and
  libtiffxx.pc (D155); from slice 6 (slice6/PLAN.md)
  zig-font-ttf-liberation 2.1.5, the one noarch package (section 2).
  From slice 7 (slice7/PLAN.md) a library may also be built for
  linux-64, linux-aarch64, osx-64 and osx-arm64; such a recipe is built
  for all six subdirs with one build number (D167, D174). Slice 7 ports
  R's runtime closure (D180) and adds new recipes, all six subdirs:
  zig-zlib, zig-zstd, zig-xz, zig-bzip2, zig-brotli, zig-libdeflate,
  zig-libiconv, zig-expat, zig-pcre2 (JIT), zig-fribidi,
  zig-libunistring, zig-libpng, zig-pixman, zig-openssl, zig-nghttp2,
  zig-libssh2, zig-libidn2, zig-libpsl, zig-libcurl, zig-freetype,
  zig-harfbuzz, zig-fontconfig, zig-cairo, zig-libjpeg, zig-libwebp,
  zig-libtiff, zig-libxml2; new: zig-libffi 3.8.3, zig-icu 78.3,
  zig-glib 2.90.3, zig-pango 1.58.3, zig-ncurses 6.6, zig-readline 8.3;
  later in slice 7 the recipes of slices 1 to 6 were ported to the six
  subdirs too (D204-D214). From slice 8 (slice8/PLAN.md) zig-libltdl 2.6.2 (libltdl.pc),
  the gpgme stack zig-libgpg-error 1.62, zig-libassuan 3.0.2,
  zig-libgcrypt 1.12.5 and zig-gpgme 2.3.1 (section 2), zig-libuv 1.53.0
  (libuv.pc, libuv-static.pc; D239). From slice 9 (slice9/PLAN.md)
  zig-imagemagick 6.9.13-63 Q16 (MagickCore, MagickWand, Magick++;
  section "zig-imagemagick") with zig-libde265 1.1.3, zig-x265 4.2,
  zig-aom 3.15.3, zig-libheif 1.23.7 and zig-libraw 0.22.3 (libraw.pc,
  libraw_r.pc). From slice 10 (slice10/PLAN.md) zig-cmake 4.4.5 (the
  cmake program, section 2; D287), zig-openblas 0.3.34 (BLAS and CBLAS,
  DYNAMIC_ARCH, pthreads; openblas.pc, openblas_zig.pc and the one
  shared library, section "zig-openblas" below; D297-D303),
  zig-libgifski 1.32.0 (gifski's C library, a Rust staticlib; section
  "zig-libgifski" below; D314) and zig-librsvg 2.62.4 (librsvg-2.0.pc;
  section "zig-librsvg" below; D319), all six subdirs. From slice 11
  (slice11/PLAN.md) zig-c-ares 1.34.9 (libcares.pc), zig-grpc 1.71.2
  (grpc, grpc++, gpr and their _unsecure modules, grpc_cpp_plugin;
  section "zig-grpc" below; D327) and
  zig-lapack 0.3.34 (BLAS and LAPACK 3.12.0 under Rtools' names; section
  "zig-lapack" below; D328), all six subdirs. From slice 12
  (slice12/PLAN.md) zig-unixodbc 2.3.14 (unixODBC's driver manager,
  odbc.pc, bin/odbc_config; section "zig-unixodbc" below; D425-D432),
  linux and macOS only. From slice 13 (slice13/PLAN.md) the COIN-OR
  stack zig-coinutils 2.11.14, zig-osi 0.108.13, zig-clp 1.17.12,
  zig-cgl 0.60.11 and zig-symphony 5.6.19 (coinutils.pc, osi.pc,
  osi-unittests.pc, clp.pc, osi-clp.pc, cgl.pc, symphony.pc, osi-sym.pc;
  section "zig-coinutils, zig-osi, zig-clp, zig-cgl, zig-symphony" below;
  COINOR-D1..D15), all six subdirs; zig-jags 5.0.3 (JAGS with its eight
  modules and libjrmath in one static libjags.a, jags.pc, the jags
  program and stub shared objects for rjags; on Windows the JAGS
  installer's layout under JAGS/; section "zig-jags" below;
  JAGS-D1..D14), all six subdirs; zig-msmpi 10.1.1 (the MS-MPI SDK as
  Rtools45 ships it: mpi.h and lib/libmsmpi.a, an import library for the
  system's msmpi.dll, msmpi.pc; section "zig-msmpi and zig-mpich" below;
  MPI-D7, MPI-D8), win-64 and win-arm64 only, and zig-mpich 5.0.3 (MPICH
  ch3:nemesis: static libmpi.a with libmpich.a, libmpl.a and libopa.a
  links, mpich.pc, Hydra's mpiexec and a recipe-written mpicc; MPI-D1..D6,
  D10, D15), linux and macOS only; zig-flint 3.3.1 (FLINT with Arb,
  flint.pc; section "zig-flint" below; FLINT-D1..D11), all six subdirs;
  zig-suitesparse 7.14.1 (SuiteSparse_config, AMD, CAMD, COLAMD, CCOLAMD,
  CHOLMOD and UMFPACK; SuiteSparse_config.pc, AMD.pc, CAMD.pc, COLAMD.pc,
  CCOLAMD.pc, CHOLMOD.pc, UMFPACK.pc; on zig-lapack; section
  "zig-suitesparse" below; SUITESPARSE-D1..D10), all six subdirs; the
  Redland RDF libraries zig-raptor2 2.0.16, zig-rasqal 0.9.33 and
  zig-redland 1.0.17 (raptor2.pc, rasqal.pc, redland.pc; section
  "zig-raptor2, zig-rasqal, zig-redland" below; REDLAND-D1..D11), all six
  subdirs; zig-boost 1.88.0 (Boost's headers only, boost.pc) and
  zig-quantlib 1.41 (libQuantLib.a, quantlib.pc, bin/quantlib-config on
  linux and macOS; section "zig-boost and zig-quantlib" below;
  QUANTLIB-D1..D22), all six subdirs; zig-opencl-icd-loader 2026.12.21
  (the Khronos OpenCL ICD loader with the Khronos OpenCL headers;
  OpenCL.pc, OpenCL-Headers.pc; section "zig-opencl-icd-loader" below;
  SMALL-D1), all six subdirs, and zig-libapparmor 5.0.2 (libapparmor.pc;
  section "zig-libapparmor" below; SMALL-D6), linux-64 and linux-aarch64
  only; zig-ffmpeg 7.1.6 (FFmpeg's libraries, the LGPL build:
  libavfilter.pc, libavformat.pc, libavcodec.pc, libswscale.pc,
  libswresample.pc, libavutil.pc; section "zig-ffmpeg, zig-lame,
  zig-libogg, zig-libvorbis" below; FFMPEG-D1..D17) with zig-lame 3.101
  (lame.pc), zig-libogg 1.3.6 (ogg.pc, lib/cmake/Ogg) and zig-libvorbis
  1.3.7 (vorbis.pc, vorbisenc.pc, vorbisfile.pc, lib/cmake/Vorbis), all
  six subdirs; zig-opencv 4.12.0, Rtools45's version (OpenCV with
  opencv_contrib's xfeatures2d and wechat_qrcode; opencv4.pc,
  share/opencv4; section "zig-opencv" below; OPENCV-D1..D21), all six
  subdirs.
  `zig-toolchain`
  (linux-64) is the build tool, not for consumers. The versions above
  are the current ones (a version with a build number, such as
  zig-libtiff 4.7.1 build 1, names the build a feature came with):
  slice 12 (slice12/PLAN.md D355-D424) moved about
  40 libraries off Rtools45 build 6768's versions to security releases,
  each from build 0 (section "Slice 12 version changes" below); slice
  13's COIN-OR stack takes the last bugfix release of each series
  Rtools45 ships (COINOR-D1); zig-suitesparse takes SuiteSparse 7.14.1
  instead of Rtools45's 5.10.1, for its pkg-config files and
  include/suitesparse/ layout, not for a security fix (SUITESPARSE-D1);
  FFmpeg takes the latest point release of the 7.1 branch Rtools45 ships
  (7.1.6 for Rtools45's 7.1.2; FFMPEG-D1) and LAME 3.101 replaces
  Rtools45's 3.100 (FFMPEG-D3); libogg, libvorbis, FLINT, the Redland
  libraries, Boost, QuantLib, OpenCV and MS-MPI are Rtools45's versions;
  zig-jags, zig-mpich, zig-opencl-icd-loader and zig-libapparmor, whose
  libraries Rtools45 does not ship, take the newest stable release
  (JAGS-D7, MPI-D12, SMALL-D3, SMALL-D6).
- Only published builds are part of the contract. A consumer never
  depends on a libs-zig-pixi CI artifact (r-zig-pixi PR #52 removed
  `--libs-channel`).
- After an upload, pixi's sharded index lists a file at once; the plain
  `<subdir>/repodata.json` can lag by some minutes (M5-F29; about 13 in
  r-zig-pixi feat-zig-libs-universe F3; 24 after slice 7's first publish,
  then served from a 30-minute cache, slice7 S7-F50).
- The library manifest `manifest/universe.tsv` (r-zig's P17/P40 format;
  slice8 D220) lists, per subdir, the newest published build of every
  zig-* library package: subdir, package, version, build, filename,
  sha256 (universe's, checked against the downloaded file), modules (its
  pkg-config modules), libs (its `lib<name>.a` archives, as `<name>`),
  requires (its zig-* run dependencies). Packages with neither a `.pc`
  nor an archive (zig-toolchain, zig-cmake, noarch data) are not listed.
  `pixi run manifest` regenerates it from universe; it is committed in a
  PR after each publish, so a consumer pins it by commit. It describes
  universe, not a branch: rows change only when a publish does.

## 2. What a package installs

- zig-font-ttf-liberation is the exception to everything below (slice6
  D162, D163): noarch: generic, one package for all six subdirs, data
  only, no dependencies, in conda-forge's font-ttf-* layout with the same
  relative paths on every OS (on Windows under `%PREFIX%`, not
  `Library`):
  - `fonts/liberation/Liberation{Sans,Serif,Mono}-{Regular,Bold,Italic,BoldItalic}.ttf`
    (Liberation 2.1.5, metric-compatible with Arial, Times New Roman and
    Courier New);
  - `etc/fonts/conf.avail/30-zig-liberation-aliases.conf`: alias rules
    only, no `<dir>`: sans and sans-serif to Liberation Sans, serif to
    Liberation Serif, mono and monospace to Liberation Mono. It is not in
    `conf.d`, so nothing enables it by itself. A config that wants it
    adds `<prefix>/fonts/liberation` (or `<prefix>/fonts`) as a `<dir>`
    and includes the file BEFORE the stock `conf.d` (the first `<prefer>`
    processed wins: slice6 S6-F2);
  - `share/licenses/zig-font-ttf-liberation/LICENSE` (OFL-1.1).
  zig-fontconfig does not scan it on Windows (D165): R packages that use
  fontconfig keep the Windows fonts; r-zig loads the fonts into R's own
  devices (section 6).
- Everything under `<envdir>/zig-libs/<dir>/`; `<envdir>` is
  `$PREFIX/Library` on Windows and `$PREFIX` on linux and macOS (slice7
  D168), so `R_HOME/../../zig-libs` finds it on every OS. Directories:
  `x86_64-windows-gnu` (win-64), `aarch64-windows-gnu` (win-arm64),
  `x86_64-linux-gnu` (linux-64), `aarch64-linux-gnu` (linux-aarch64),
  `x86_64-macos` (osx-64), `aarch64-macos` (osx-arm64): zig's triple
  without the floor (D171; CONVENTIONS.md; recipes' `zdir` and `sub`;
  toolchain/src/target.zig).
- `include/`; `lib/lib<n>.a` only: every recipe test asserts no `.dll`,
  `.dll.a` or `.lib` (on linux and macOS also no `.so*` or `.dylib`),
  except zig-openblas's one shared library and its import library
  (section "zig-openblas") and, from zig-onetbb build 5, oneTBB's shared
  tbb and tbbmalloc under `lib/shared/` (section "zig-onetbb");
  zig-jags's stub shared objects with no code
  (lib/JAGS/modules-5/<module>.so; on Windows
  JAGS/<r_arch>/bin/libjags-5.dll and JAGS/<r_arch>/modules/<module>.dll;
  section "zig-jags", slice13 JAGS-D2); on Windows zig-jags keeps its
  archives in the JAGS installer layout, JAGS/<r_arch>/bin/libjags-5.a
  and libjrmath-0.a, not in lib/ (JAGS-D6); zig-msmpi's lib/libmsmpi.a,
  an import library for the system's msmpi.dll, with no DLL (section
  "zig-msmpi and zig-mpich", slice13 MPI-D8); build
  scripts remove `.exe`, `bin/` and GDAL's plugin directory, except
  zig-protobuf's protoc and its plugins, zig-xz's xz (section "Run-time
  behaviour on linux and macOS"), zig-cmake's cmake and the config
  scripts (below), zig-grpc's grpc_cpp_plugin (section "zig-grpc"),
  zig-glib's glib-mkenums and glib-genmarshal (Python scripts),
  zig-jags's jags program (bin/jags; JAGS/<r_arch>/bin/jags-terminal.exe
  and jags.bat on Windows; section "zig-jags", JAGS-D4) and zig-mpich's
  mpiexec.hydra, its mpiexec and mpirun links and hydra_pmi_proxy
  (section "zig-msmpi and zig-mpich", MPI-D5); most
  recipe tests assert it (`**/*.exe`, `bin/**`); `lib/pkgconfig/*.pc`;
  `lib/cmake/` where upstream's config is relocatable and links with zig
  (DESIGN.md 5.4): abseil, aom, arrow, c-ares, expat, GEOS, grpc,
  libde265, libdeflate, libheif, libogg, libpng, libuv, libvorbis, lz4,
  nlopt, oneTBB, OpenBLAS, pcre2, protobuf, re2, simdjson, snappy,
  thrift, uriparser, xz, zstd (libwebp's is `share/WebP/cmake/`; zstd's export is split
  from 1.6.0, expat's directory is `lib/cmake/expat-<version>/`, section
  "Slice 12 version changes"); the other recipes install
  none or remove upstream's, and then the build script says why (OpenSSL,
  PROJ, GDAL, libcurl, libssh, libgit2, zlib from 1.4, every slice-5
  library, SuiteSparse, QuantLib, OpenCV, the OpenCL loader, ...);
  `share/proj` (`proj.db`, `proj.ini` and
  PROJ's other resource files), `share/gdal`, `share/poppler`
  (zig-poppler-data's encoding files, which pdftools copies into itself
  at install time), `share/udunits` (below), `share/grpc/roots.pem`
  (section "zig-grpc"), `share/opencv4` (zig-opencv's haarcascades/ and
  lbpcascades/, section "zig-opencv") and zig-cmake's `share/cmake-<maj>.<min>`
  (below); `licenses/<pkg>/`; `provenance/zig-<pkg>.txt`: the zig that
  built the package (version, the zig binary's sha256, the ziglang.org
  archive and its sha256), the zig-toolchain version and the
  zig-toolchain-core it embeds (slice8 D250; its tag and tree hash, from
  zig-toolchain 0.4.0 build 5 its url and zig package hash, slice11
  D333).
- No file is shared with a conda-forge package, and no header name
  collides with one zig ships (CONVENTIONS.md, DESIGN.md 5.4).
- PROJ and GDAL embed their resource files, so they work without
  `PROJ_DATA` or `GDAL_DATA`; `share/` is for consumers that copy it
  (r-zig-pixi's `R_TOOLS_SOFT`, section 6).
- zig-proj has no network access (`ENABLE_CURL=OFF`): with
  `PROJ_NETWORK=ON` (conda-forge proj's activation sets it when
  proj-data is missing) PROJ picks operations whose grids are on the
  CDN and fails instead of falling back. Keep it off, or ship the grids
  (slice2/PLAN.md S2-F36).
- zig-libcurl needs only the system libraries Rtools45's libcurl needs
  (no `-liphlpapi`), so packages that hard-code Rtools' link list (as
  Rhtslib does) link it (slice2/PLAN.md D128, S2-F35); from 8.24.0
  patch 0002 keeps it so, loading `if_nametoindex` from iphlpapi.dll at
  run time, and the Windows libcurl.pc no longer names `-ladvapi32`
  (slice12 D366, D367). Since build 2
  it has Rtools45's features (slice3/PLAN.md D130): SFTP/SCP through
  zig-libssh2 (on zig-openssl's libcrypto, not Rtools45's libgcrypt, so
  `-lgcrypt -lgpg-error` do not resolve), HTTP/2 through zig-nghttp2,
  IDN through zig-libidn2 (on zig-libunistring, zig-libiconv) and the
  public suffix list through zig-libpsl; TLS stays Schannel on Windows
  (OpenSSL on linux and macOS, below).
  `pkg-config --libs libcurl` gives the whole static closure.
- zig-protobuf ships `bin/protoc` (`protoc.exe` on Windows; a program
  for the target, which R packages run at install time; the package
  also has protobuf's `protoc-gen-upb*` plugins, slice3/PLAN.md D132)
  next to libprotobuf, libprotobuf-lite, libprotoc, libutf8_range,
  libutf8_validity and upb; `protoc --version` prints `libprotoc 29.5`.
  Consumers put `<envdir>/zig-libs/<triple>/bin` on PATH for it (r-zig
  build 14 and later do so for R CMD, section 6). Its CMake config also imports the
  `protoc-gen-upb*` plugins in the same `bin/`.
- Config scripts on linux and macOS (slice10 D285): zig-gsl ships
  `bin/gsl-config`, zig-netcdf `bin/nc-config`, zig-hdf5 `bin/h5cc`, the
  only programs in those packages, for the CRAN packages that configure
  only through them (gsl, ncdf4, hdf5r). Each is a POSIX sh script
  written by the recipe (not upstream's, which compile in the build
  machine's paths and compiler): it computes the sub-prefix from its own
  location (`<dir>/..`) and answers with the flags of the package's
  closed `.pc` files, so the paths are the installed ones and nothing is
  compiled in. gsl-config: `--prefix`, `--exec-prefix`, `--version`,
  `--cflags`, `--libs`, `--libs-without-cblas`. nc-config: `--all`,
  `--cc` (`cc`), `--cflags`, `--libs`, `--static`, `--version` (`netCDF
  4.10.1`), `--prefix`, `--includedir`, `--libdir`, `--plugindir` (empty),
  `--has-<feature>` from the build's netcdf_meta.h (`--has-nc4` yes,
  from 4.10.1 derived from NC_HAS_HDF5 as upstream's nc-config does,
  slice12 D395; `--has-dap` yes, no Fortran or C++). h5cc: `-showconfig` (`HDF5
  Version:`, `Installation point:`, the flags), `-show` (`-c` for the
  compile line), `-shlib` and `-noshlib` accepted (static either way),
  otherwise it runs `$CC` (`cc` when unset) with the flags. Consumers
  put `<envdir>/zig-libs/<triple>/bin` on PATH, as for protoc. Their
  Windows packages have no `bin/` (their R packages configure through
  Makevars), except zig-gsl from build 4: the same `bin/gsl-config` on
  win-64 and win-arm64, run by R's sh, for CRAN RDieHarder's
  configure.win (slice10 D320). The same kind, linux and macOS only,
  from slice10 D316 (r-zig-pixi's compat rerun): zig-libpq from 16.10
  build 6 (every 16.16 build) `bin/pg_config`
  (RPostgreSQL): no option lists BINDIR,
  INCLUDEDIR, PKGINCLUDEDIR, LIBDIR, PKGLIBDIR, CC, CPPFLAGS, CFLAGS,
  LDFLAGS, LIBS, VERSION (`PostgreSQL 16.16`), each also as `--<name>`;
  `--libs` is what libpq needs besides `-lpq` (the closed libpq.pc's
  words: -lpgcommon -lpgport, OpenSSL, system libraries). RPostgreSQL
  itself links only `-L<libdir> -lpq`: under r-zig's R that is enough
  (its zig-cc completes the static closure; S10-F28), another builder
  adds `pg_config --libs` (R's LIBS). zig-mariadb-connector-c from
  3.2.7 build 4 (every 3.4.12 build) `bin/mariadb_config`
  and the same script as `bin/mysql_config` (RMariaDB, RMySQL):
  `--cflags` (-I include/mariadb, where mysql.h is), `--include`,
  `--libs`, `--libs_r` (the closure), `--libs_sys`, `--version`
  (mariadb_version.h's server version, 10.8.8 for 3.4.12), `--cc_version`
  (3.4.12), `--port`,
  `--socket`, `--plugindir`, `--variable=`. zig-libcurl from 8.18.0
  build 6 (every 8.24.0 build)
  `bin/curl-config` (RCurl): `--cflags` (with -DCURL_STATICLIB),
  `--libs` and `--static-libs` (the closure), `--version` (`libcurl
  8.24.0`), `--vernum`, `--checkfor`, `--features`, `--protocols`,
  `--ssl-backends` (upstream's curl-config of the same build),
  `--built-shared` (no), `--prefix`, `--ca` and `--configure` (empty),
  `--cc` (`cc`). zig-unixodbc from build 0 `bin/odbc_config` (CRAN's
  odbc; slice12 D430): `--cflags` (upstream's defines -DHAVE_UNISTD_H
  -DHAVE_PWD_H -DHAVE_SYS_TYPES_H -DHAVE_LONG_LONG -DSIZEOF_LONG_INT=8 and
  -I include), `--libs` and `--static-libs` (the closure: -lodbc
  -lltdl -liconv, and -lpthread and -ldl on linux), `--version` (2.3.14),
  `--prefix`, `--exec-prefix`, `--include-prefix`, `--lib-prefix`,
  `--bin-prefix`, `--odbcversion` (3), `--longodbcversion` (3.52),
  `--odbcini` and `--odbcinstini` (the compiled-in neutral paths,
  section "zig-unixodbc"), `--ulen` (-DSIZEOF_SQLULEN=8), `--header`; no
  `--libtool-libs`. zig-mpich from build 0 `bin/mpicc` (CRAN's Rhpc;
  slice13 MPI-D15): a POSIX sh script, not upstream's wrapper; `-show`
  and `-link_info` print `$cc` with the closed mpich.pc's flags (-I
  include, -L lib -lmpi -lpthread), `-compile_info` the compile flags
  only; a plain call runs `$MPICH_CC`, else `$CC`, else `cc` with them
  (no libraries with -c, -E, -S, -M, -MM); no mpicxx or Fortran wrapper.
  zig-quantlib from build 0 `bin/quantlib-config` (CRAN's RQuantLib;
  slice13 QUANTLIB-D11): `--prefix` and `--exec-prefix` (the sub-prefix,
  from the script's own location), `--version` (1.41), `--cflags` (-I
  include), `--libs` (-L lib -lQuantLib -lc++), `--help`; any other
  option prints the usage and exits 1; upstream's `--prefix=DIR` and
  `--exec-prefix=DIR` overrides are not offered. No Windows script
  (RQuantLib's Makevars.win asks pkg-config).
- zig-cmake ships the cmake program (slice10 D287): `bin/cmake`
  (`.exe` on Windows) and `share/cmake-<maj>.<min>/{Modules,Templates}`
  (CMake finds them as its CMAKE_ROOT next to bin/), licenses/cmake/
  (from build 1, slice10 D310, also the texts of the code CMake compiles
  from its own tree: cmsys, KWIML, cmjsoncpp, cmlibrhash, cmcppdap, cmelf
  and on Windows cmvssetup, one subdirectory each); not ctest, cpack,
  ccmake, cmake-gui or the Help pages. No run dependencies from build 1
  (D310): the zig-* libraries are linked in, so an env with zig-cmake
  alone holds no other zig-* package. From build 2 (D311) the
  linked packages are recorded instead: `licenses/cmake/LINKED`, one
  line per zig-* package whose archive is on bin/cmake's link line
  (the whole pkg-config closure), `name<TAB>version<TAB>build`, sorted
  by name, and `licenses/cmake/linked-licenses/<name>/` (D317) holds a copy of that
  package's `licenses/` files (relative paths kept); about.license
  covers every linked package's licence. Build 3 (slice12, 4.4.5 kept)
  relinks bin/cmake with the slice-12 security releases of the libraries
  it links (curl, nghttp2, openssl, zlib, zstd, xz, brotli, expat,
  libarchive, libxml2); a consumer pin on `zig_*_2` keeps the old ones.
  Static (zig's libc++
  and the zig-* libraries linked in), so it loads system libraries only:
  linux libc, libm, libpthread, libdl and the loader, nothing newer than
  GLIBC_2.17; Windows system DLLs and the UCRT's api-ms-win-* sets;
  macOS /usr/lib/libSystem.B.dylib, minimum 13.0. file(DOWNLOAD) and
  file(UPLOAD) use zig-libcurl: OpenSSL on linux and macOS (CA:
  SSL_CERT_FILE, else zig-openssl's default paths, section "Run-time
  behaviour on linux and macOS" below), Schannel
  and the Windows store on Windows. On macOS it is built without
  CoreFoundation (patch 0001): find_program reads an app bundle's
  executable from its XML Info.plist (else Contents/MacOS/<name>),
  `cmake --open` reports that it cannot open the project, Xcode
  projects get random object ids. Consumers put
  `<envdir>/zig-libs/<triple>/bin` on PATH or call it by path.
- zig-libgnurx ships MXE's GNU regex as Rtools45 does: `include/regex.h`,
  `lib/libregex.a` and the same archive as `lib/libgnurx.a`, `regex.pc`
  (slice3/PLAN.md D131).
- No install prefix is compiled into the archives.
- `libglpk.a` defines `DllMain` (GLPK's Windows code, as CRAN's Rtools45
  archive; slice2/PLAN.md S2-F12, D110): a DLL that links zig-glpk gets
  GLPK's `DllMain` as its entry point, and one that defines its own gets
  a duplicate-symbol error. No other zig-* archive defines `DllMain`.
- `.pc` files the upstream build does not install are written by the
  recipe (for example zig-glpk's `glpk.pc`, zig-udunits2's
  `udunits2.pc`, zig-bzip2's `bzip2.pc`, zig-snappy's `snappy.pc`,
  zig-libiconv's `iconv.pc`, zig-libunistring's `libunistring.pc`,
  zig-libltdl's `libltdl.pc`, zig-hdf4's `df.pc` and `mfhdf.pc`; each
  recipe's header says so).
- zig-udunits2 ships its XML database in `share/udunits/`; the library's
  default path is `<module>/../share/udunits/udunits2.xml`, where
  `<module>` is the directory of the program, DLL or shared object that
  holds the library (no install prefix compiled in; the neutral,
  non-existent `/zig-libs/<dir>/share/udunits/udunits2.xml` only when
  that lookup fails);
  consumers pass a path or set `UDUNITS2_XML_PATH` (R's units ships its
  own copy).

### Run-time behaviour on linux and macOS (slice7/PLAN.md)

What a consumer can rely on beyond the files; the decision ids are
slice 7's.
- CA certificates (zig-openssl, and so zig-libcurl; D186, D187): when
  `SSL_CERT_FILE` and `SSL_CERT_DIR` are unset, the default CA file is
  `$CONDA_PREFIX/ssl/cacert.pem` when it exists (then no system CA dir
  is added), else the first existing system bundle (linux
  `/etc/ssl/certs/ca-certificates.crt`, `/etc/pki/tls/certs/ca-bundle.crt`,
  `/etc/ssl/ca-bundle.pem`, `/etc/pki/tls/cacert.pem`, `/etc/ssl/cert.pem`,
  with `/etc/ssl/certs` as dir; macOS `/etc/ssl/cert.pem`). OPENSSLDIR,
  engines and modules dirs are the neutral, non-existent
  `/zig-libs/<dir>/...`: `openssl.cnf` only through `OPENSSL_CONF`.
  zig-libcurl has no compiled-in CA bundle or path (CA fallback on).
  Windows keeps Schannel and the Windows store.
- zig-libcurl on unix (D195): OpenSSL, HTTP/2, SFTP/SCP, IDN, PSL, zlib,
  zstd, brotli; no LDAP, no Kerberos; on macOS no proxy-config priming
  (no SystemConfiguration framework).
- iconv (D184, D190; slice8 D243): zig-libiconv 1.18 has libiconv's
  extra encodings and UTF-8-MAC on every OS, so iconvlist() names the
  same 672 encodings everywhere (conda-forge: 670 on linux and Windows,
  672 on macOS). It defines only `libiconv_*`; its
  `iconv.h` is in plain `include/` on every OS, so code compiled against
  it must link `-liconv`. On linux glibc's iconv stays for code that
  uses `<iconv.h>` from the system.
- zig-fontconfig (D185, D197): with no `FONTCONFIG_FILE`, a compiled-in
  fallback config on every OS (never the system `/etc/fonts`): linux
  `/usr/share/fonts`, `/usr/local/share/fonts`, `~/.local/share/fonts`,
  `~/.fonts`; macOS `/System/Library/Fonts`, `/Library/Fonts`,
  `~/Library/Fonts`; plus `$CONDA_PREFIX/fonts` when set; cache under
  `$XDG_CACHE_HOME/fontconfig` (linux) or `~/Library/Caches/fontconfig`;
  sans/serif/mono aliases as on Windows (D152). From 2.18.4 the cache
  files are format 12 (slice12 D416; 2.17.1 wrote 9): caches of an older
  build are rewritten on first use.
- zig-pcre2: JIT on for all six subdirs (D191); from 10.50 the public
  symbols are hidden (section "Slice 12 version changes").
- zig-icu (D192): full data built into `libicudata.a`, no `ICU_DATA`
  needed; `icu-uc` Cflags `-DU_STATIC_IMPLEMENTATION`, Libs `-lc++`;
  library names `-licuuc -licui18n -licudata` (Windows `-licuin -licudt`).
  From build 1 also a collation-only data archive for R itself (D210,
  D213): `lib/libicudata-coll.a` (Windows `lib/libicudt-coll.a`, 3.4 MB
  against 33 MB) with `icu-coll.pc` (`-licui18n -licuuc -licudata-coll`,
  Windows `-licuin -licuuc -licudt-coll`, plus `-lc++`, and `-ladvapi32`
  on Windows; no Requires). Packages never see it through icu-uc or
  icu-i18n. Both data archives define the same entry point, so a link
  takes one or the other.
- zig-glib (D196): intl is glibc's on linux and a stub (proxy-libintl,
  no translations) on macOS and Windows; macOS links `-liconv`; Cocoa
  and Carbon features off (no SDK; generic backends). From 2.90.3
  glibconfig.h no longer defines `G_INTL_STATIC_COMPILATION`
  (proxy-libintl's static define; GLib !5182, slice12 D385); glib's
  `.pc` Cflags carry it on macOS and Windows as before, so code that
  includes libintl.h without glib's pkg-config flags gets dllimport
  declarations on Windows.
- zig-ncurses (D200, D201): wide-char only; 36 common terminal
  descriptions compiled in, used after `TERMINFO`, `~/.terminfo`,
  `TERMINFO_DIRS` and the system dirs; no libtinfo split.
  zig-readline links `-lncursesw` through `readline.pc`. On Windows
  (term driver) build 2 fixes a heap corruption when a terminal loaded
  from a compiled-in entry is released (del_curterm, endwin paths;
  slice7 S7-F47: an upstream ncurses 6.6 bug, patched).
- zig-libltdl (slice 8): libtool's libltdl, static, with `libltdl.pc`
  (written by the recipe; `-lltdl`, plus `-ldl` on linux). Rgraphviz on
  Windows needs only its headers (`ltdl.h`, `libltdl/lt_system.h`) on the
  include path (r-zig S7-F42). In a static program `lt_dlopen(NULL)`
  sees no symbols (the system loader runs first); preloaded modules work
  by name. Compiled-in search path: libtool's defaults (`/lib:/usr/lib`,
  macOS also `/usr/local/lib`), never the build machine's.
- The gpgme stack (slice 8): zig-libgpg-error, zig-libassuan,
  zig-libgcrypt, zig-gpgme (C library only), for rhdf5's Windows link
  list (`-lgpgme -lassuan -lgcrypt -lgpg-error`). The `.pc` files close
  through Requires; on Windows they also name the system libraries the
  code uses (advapi32, user32, shell32, ws2_32). gpgme runs the `gpg`
  executable for real operations; no GnuPG is shipped and nothing is
  compiled in: it is looked up on PATH (unix also `/usr/local/bin`,
  `/opt/homebrew/bin`, `/usr/local/MacGPG2/bin`; Windows next to the
  program, the registry, Program Files). libgpg-error's config dir is
  the neutral, non-existent `/zig-libs/<dir>/etc`; libgcrypt reads its
  optional `/etc/gcrypt/*` files only where they exist. libgcrypt uses
  its assembly where configure enables it (all six; osx-64 MPI only).
- zig-libuv (slice 8, D239): libuv 1.53.0, static; `libuv.pc` (the module
  CRAN's fs asks for) and `libuv-static.pc`, both `-luv` plus libuv's
  system libraries (linux `-lpthread -ldl -lrt -lm`, macOS `-lpthread -lm`,
  Windows ws2_32, iphlpapi, userenv, psapi, dbghelp, ole32, shell32,
  user32, advapi32, synchronization; upstream's `-l:libuv.a` is GNU ld
  only). Windows 10 or later.
- Executables (slice 8): zig-xz from build 2 ships `bin/xz` (xz.exe) and
  zig-protobuf `bin/protoc` and its plugins, in the sub-prefix's `bin/`
  (on R CMD's PATH through r-zig, section 6), static, stripped, no run
  path; two builds give the same bytes, Windows included (D233, D236).
- macOS floor (slice 8, D240): no archive imports a libc function newer
  than macOS 13.0 (CI checks every osx archive for weak imports); zig-glib
  from build 1 and zig-libidn2 from build 2 fix the two that did (pipe2,
  strchrnul).
- No `-lm`/`-ldl`/`-pthread` is added where an upstream build system
  leaves it out (D199): consumers that link with zig need none.

### zig-unixodbc (slice12 D425-D432)

- unixODBC 2.3.14's driver manager, linux-64, linux-aarch64, osx-64 and
  osx-arm64 only (D426): on Windows CRAN's odbc links the system's
  odbc32, whose headers and import library zig ships (mingw-w64).
- Files: `lib/libodbc.a` (the driver manager with odbcinst's API:
  SQLGetPrivateProfileString, SQLGetInstalledDrivers, ...),
  `lib/libodbcinst.a` (odbcinst alone: the same odbcinst, ini, log and
  lst objects as in libodbc.a, so a program links one of the two; CRAN's
  odbc looks for it in `odbc_config --lib-prefix` before dbConnect(),
  D429, S12-F23), headers
  `include/{sql,sqlext,sqltypes,sqlucode,sqlspi,odbcinst,odbcinstext,
  autotest,uodbc_stats,uodbc_extras,unixodbc}.h` and
  `include/unixODBC/unixodbc_conf.h`, `lib/pkgconfig/odbc.pc` and
  `odbcinst.pc`, `bin/odbc_config` (section 2). Not shipped (D429): the
  cursor library libodbccr (the driver manager only dlopens it), the
  programs (isql, iusql, odbcinst, dltest, slencheck) and upstream's
  compiled odbc_config.
- `odbc.pc`: `Requires: libltdl iconv`, `Libs: -L${libdir} -lodbc`
  (and -lpthread on linux: configure's thread library), `Cflags:
  -I${includedir}`; variables odbcversion,
  longodbcversion, ulen (upstream's sysconfdir, odbcini and odbcinstini
  variables are left out: they would name a directory the library does
  not read, D432). `odbcinst.pc`: `Requires: libltdl`, `Libs:
  -L${libdir} -lodbcinst` (-lpthread on linux).
- Drivers are loaded at run time with zig-libltdl's lt_dlopen (D427):
  the path in the driver's odbcinst.ini entry, else LTDL_LIBRARY_PATH,
  LD_LIBRARY_PATH or DYLD_LIBRARY_PATH, then libltdl's system path. A
  driver is a shared library of the host (msodbcsql, psqlODBC, a
  conda-forge driver, ...); none is shipped. A process that links
  zig-unixodbc statically and loads a driver that needs libodbcinst.so.2
  gets that library from the driver's own environment (S12-F23).
- Configuration (D431): the compiled-in system directory is the
  neutral, non-existent `/zig-libs/<dir>/etc`, so the system odbcinst.ini
  and odbc.ini are read only from `ODBCSYSINI` (a directory; the file
  name `ODBCINSTINI`, default odbcinst.ini); drivers also from
  `~/.odbcinst.ini`, user DSNs from `ODBCINI`, else `~/.odbc.ini`. The
  driver manager reads ODBCSYSINI, ODBCINSTINI and HOME once per process
  (it caches them), so a consumer sets them before the first ODBC call.
  No system `/etc/odbcinst.ini` is read unless a consumer sets
  `ODBCSYSINI=/etc`.
- iconv (D428): zig-libiconv (`libiconv_*`), the encodings found at run
  time (unixODBC's auto-search).
- CRAN's odbc (1.7.2) also runs `odbc_config --lib-prefix`, else
  `pkg-config --variable=libdir odbc`, when an R session calls
  dbConnect(), and stops with "Unable to locate the unixODBC driver
  manager" unless that directory (or a system one such as /usr/lib)
  holds libodbcinst; a consumer keeps `<envdir>/zig-libs/<triple>/bin` on
  the R session's PATH, not only on R CMD INSTALL's (S12-F23).

### zig-imagemagick (slice9 D277-D280, D282; slice10 D321)

- ImageMagick 6 (6.9.13, Q16, no HDRI): `lib/libMagickCore-6.Q16.a`,
  `lib/libMagickWand-6.Q16.a`, `lib/libMagick++-6.Q16.a`, headers in
  `include/ImageMagick-6/`. pkg-config: `Magick++`, `MagickWand`,
  `MagickCore` (CRAN magick's names), the `-6.Q16` names, and
  `ImageMagick`, `ImageMagick++`, `Wand`. `pkg-config --cflags --libs
  Magick++` alone gives the full static link: MagickCore `Requires:`
  every delegate's zig-* module, `Libs` carry `-lc++` and the system
  libraries (linux `-lm -lpthread -latomic -ldl`; Windows `-lgdi32`,
  `-lurlmon`, `-lws2_32`, ...).
  `Cflags` carry `-DMAGICKCORE_QUANTUM_DEPTH=16
  -DMAGICKCORE_HDRI_ENABLE=0`, and on Windows `-D_LIB -D_MT` (the static
  API: no dllimport, no module loading).
- Delegates linked in: zlib, bzip2, xz, zstd, libpng, libjpeg, libtiff,
  libwebp, openjpeg, lcms2, freetype, fontconfig, pango/cairo (text),
  libxml2, fftw, libheif (HEIC with libde265 and x265 at 8, 10 and 12
  bits; AVIF with aom), libraw (RAW) and, from build 1, librsvg (SVG
  through librsvg's cairo rendering; librsvg-2.0 in MagickCore's
  `Requires:`). Not built: Ghostscript (PS, PDF, EPS read), X11,
  OpenEXR, DjVu, JBIG, WMF, liquid rescale, raqm. `GetMagickDelegates()`
  does not list zstd (ImageMagick 6 omits it); `MAGICKCORE_ZSTD_DELEGATE`
  is defined.
- No coder modules (every coder is in libMagickCore), no OpenMP, no
  OpenCL, zero-configuration: the XML configuration (colors, delegates,
  policy, type maps) is compiled in, no configuration path is read, no
  prefix is compiled in. External delegate programs (`gs`, `ffmpeg`, ...)
  are called by bare name through `PATH`, as the compiled-in
  `delegates.xml` has them. Fonts come from fontconfig (system fonts) and
  pango; there is no type map of font files.
- No programs (`convert`, `magick`, `*-config`); consumers use
  pkg-config.

### zig-gdal (slice10 D290, D291; slice12 D391)

- GDAL 3.13.4 from build 0 (slice12 D391: CVE-2026-49014 and
  CVE-2026-155199 in the netCDF and HDF-EOS drivers are fixed in 3.13.4
  only; patch 0003 backports the 3.14 fix for CVE-2026-159329); GDAL
  3.12.4 build 0 before (slice10 D291), 3.12.1 before that. A minor
  version: run_exports `3.13.*`, and the C++ ABI may change (DESIGN.md
  5.9). It needs zig-poppler 26.12 (GDAL 3.12.4's PDF driver does not
  compile against it; poppler's run_exports `26.12.*` keeps a zig-gdal
  built against 26.01 out of an env with 26.12), and links zig-proj
  9.9, zig-geos 3.15 and zig-netcdf 4.10 (slice12 S12-F20, S12-F21).
  `lib/libgdal.a`, headers
  in `include/`, `share/gdal/`; the resource files are embedded, so no
  `GDAL_DATA` is needed. `pkg-config --cflags --libs gdal` alone gives
  the full static link: `Requires:` names the zig-* modules (proj, geos,
  sqlite3, expat, zlib, libcurl, openssl, libjpeg, libpng16, libwebp,
  libzstd, liblzma, libdeflate, liblz4, libopenjp2, szip, mfhdf, hdf5,
  netcdf, libxml-2.0, libpcre2-8, libpq, libmariadb, poppler), whose
  closed `.pc` files bring the rest (ssh2, nghttp2, freetype, lcms2,
  ...); `Libs` carry `-lgdal -lc++` and the system libraries.
- External libraries (B7 step 1): the formats netCDF, HDF5, HDF4, PDF
  (Poppler), PostgreSQL, MySQL (MariaDB), JP2OpenJPEG, WEBP, GRIB
  (libaec), PNG, JPEG; GTiff compresses with ZSTD, LZMA, WEBP, LERC,
  DEFLATE (libdeflate) and JPEG; libcurl and OpenSSL give `/vsicurl/` and
  the cloud file systems. Internal: libtiff (for GTiff's LERC codec; its
  symbols renamed, TIFFInitZSTD too by patch 0002), geotiff, gif, json-c,
  lerc, qhull, shapelib, the 12-bit libjpeg. Not built (step 2, on
  evidence): blosc, freexl, spatialite, minizip, cfitsio, kea, libgta,
  armadillo; iconv is off (DESIGN 6.3).
- A consumer links every library above (about 80 MB for a statically
  linked program); no C symbol is defined in two archives of the closure
  (zig-netcdf build 5 and zig-libpq build 5 rename their private
  strlcat and Windows pthread copies, slice10 S10-F6, S10-F9).

### zig-openblas: the shared library R's BLAS dispatcher loads (slice8 D241, D275; slice10 D297-D301)

zig-openblas is one of the exceptions to "`lib/lib<n>.a` only" above
(the others: zig-onetbb's `lib/shared/`, below, zig-jags's module stubs
and zig-msmpi's import library, slice13): shared by
design (next to a static archive), because R's BLAS dispatcher (r-zig-pixi's libRblas,
`R_ZIG_BLAS`) loads a BLAS when R runs. Everything else in this section
holds for it (zig-libs layout, provenance, no prefix compiled in, no
file shared with conda-forge).

First build (slice10, r-zig-pixi's request of 2026-12-18 for its build 19
add-on r-zig-openblas): BLAS and CBLAS only, no LAPACK and no Fortran
(D297); OpenBLAS 0.3.34 with upstream's Zen 4/5 fix, #6014 and #6027, as
a patch (D298, D301); pthreads only (D300); win-64, win-arm64 (with a
core-detection patch, D299), linux-64, linux-aarch64, osx-64, osx-arm64.
The parts below marked "later" (LAPACK through flang, the OpenMP variant)
are not in it. Build 1 (slice10 D324) relinks the linux shared library
with zig-toolchain's dso_fini object (a .fini_array entry); the other
subdirs' payloads are unchanged. Build 2 (slice12 S12-F11, D352) drops
`-defaultlib:advapi32` from the Windows `.pc` files (below). LAPACK
for link-time users is the
separate zig-lapack (slice11 D328, section "zig-lapack": OpenBLAS's C
translation, no Fortran), chosen over the flang LAPACK below (D328's
option c); zig-openblas stays BLAS only.

- Package `zig-openblas`, one per subdir (all six), OpenBLAS's release
  version (variants.yaml `openblas_version`).
- Two variants per subdir, by build string (later: builds 0 to 2 have
  pthreads only, build string `zig_<hash>_<number>`):
  `zig_<hash>_pthreads_<number>` (OpenBLAS's own threads, the default)
  and `zig_<hash>_openmp_<number>` (OpenMP from flang-pixi's
  `llvm-openmp` `zig_*`, a run dependency; the one OpenMP runtime a
  process may hold). The openmp variant carries a `track_features`
  entry, so a solver picks pthreads unless asked:
  `zig-openblas=*=*openmp*`. One build number for both variants.
- Files, in `zig-libs/<dir>/lib/` on every OS (D275): `$PREFIX/zig-libs/<dir>/lib` on linux and macOS, `%PREFIX%\Library\zig-libs\<dir>\lib` on Windows:

  | OS | shared library (R's dispatcher) | its name for the loader |
  |---|---|---|
  | linux | `lib/libopenblas_zig.so.0` (and `lib/libopenblas_zig.so` -> it) | soname `libopenblas_zig.so.0`, no RPATH or RUNPATH (it needs system libraries only) |
  | macOS | `lib/libopenblas_zig.0.dylib` (and `lib/libopenblas_zig.dylib` -> it) | install name `@rpath/libopenblas_zig.0.dylib` |
  | Windows | `Library\zig-libs\<dir>\lib\libopenblas_zig.dll`, import library `libopenblas_zig.dll.a` beside it | `libopenblas_zig.dll` |

  and, for link-time users, the static archive `lib/libopenblas.a`
  (the same build, both variants). The shared library's name is the
  recipe's own (build.sh links it from the archive with the export
  list below; OpenBLAS's own shared build is off), so it can never be taken for
  conda-forge's `libopenblas.so.0` / `libopenblas.dll` or another
  OpenBLAS: the linux loader reuses a loaded library with the same
  soname, and the Windows loader resolves an import by module name to a
  loaded DLL, which in a process with conda-forge numpy or scipy
  (reticulate) would mix two OpenBLAS builds. Python wheels name theirs
  `libscipy_openblas*` and do not collide either way. The static
  `libopenblas.a` keeps the plain name because 10 CRAN Windows packages
  link `-lopenblas` themselves against Rtools' static OpenBLAS (gamma
  demand/ win_link_rows.csv: bigPLSR directly, fastPLS through
  pkg-config, and sf, terra, lwgeom, vapour, gdalcubes, gdalraster, rlas,
  ICESat2VegR through Rtools' GDAL link lines; S8-F62): with an archive
  they link as on CRAN and need no DLL at run time. Headers:
  `include/cblas.h`, `include/f77blas.h`, `include/openblas_config.h`
  (later, with LAPACK: `include/lapack.h`, `include/lapacke*.h`). `lib/pkgconfig/openblas.pc` gives the static
  archive (`-lopenblas` and its private libraries);
  `lib/pkgconfig/openblas_zig.pc` the shared library (`-lopenblas_zig`);
  on win-arm64 both also carry `-ladvapi32` (patch 0002's registry
  reads); win-64's archive imports no advapi32 name and gets no word.
  Builds 0 and 1 also had `-defaultlib:advapi32` on Windows, an MSVC
  linker word zig's driver does not act on (slice11 S11-F4); build 2
  drops it, and the recipe test forbids it (slice12 D352, D353).
  `lib/cmake/openblas/` (OpenBLASConfig.cmake,
  OpenBLASConfigVersion.cmake) as upstream installs it.
- Exports: the BLAS and CBLAS names, LAPACK and LAPACKE (later), and OpenBLAS's
  `openblas_*` controls (`openblas_set_num_threads`,
  `openblas_get_config`, ...); nothing else (a version script on linux,
  an exported-symbols list on macOS, a .def on Windows), checked by the
  recipe test. LP64 (32-bit integers), gfortran's calling convention
  (flang follows it): hidden string lengths as `size_t` after the
  arguments; `zdotc_`/`zdotu_` return the complex value (R's dispatcher
  already handles the convention per provider).
- LAPACK (later; builds 0 to 2 have none, D297) is Fortran Reference LAPACK built with flang-zig, never
  OpenBLAS's C translation (`C_LAPACK`; D241, the user's 2026-12-04
  decision). flang-rt's runtime is linked into the shared library
  statically, its symbols hidden, so the shared library needs no other
  file and r-zig-pixi can ship it in any layout (how it reaches the
  standalone tree and the wheel is r-zig-pixi's packaging decision, not
  part of this contract); the static archive leaves flang-rt to its user's link
  (`openblas.pc`'s private libraries). A process may then hold two
  flang-rt copies (this one and an R package's own, R's `FLIBS`): safe
  while no runtime object (I/O unit, allocatable, STOP) crosses between
  them, and the BLAS/LAPACK interface passes none; OpenBLAS's xerbla is
  C. The two may be different builds (R's `FLIBS` is flang-pixi's
  flang-rt-zig); with the copy inside hidden, a version difference does
  not matter. Measured, not assumed: the recipe test and an r-zig-pixi stress
  case (a package with its own Fortran code calling LAPACK through
  zig-openblas next to R's flang-rt). R itself uses its own Rlapack;
  LAPACK is for other users.
- Kernels: `DYNAMIC_ARCH=1` (the CPU's kernels chosen at load time),
  with a baseline target per arch (x86_64 PRESCOTT, the lowest core of
  OpenBLAS's x86_64 list; aarch64 ARMV8). Upstream fixes after 0.3.34,
  as patches: the Zen 4/5 GEMM block only for the AVX-512 core types
  (#6014, #6027; slice10 D298, D301; r-zig-pixi b14-openblas) and the
  AVX-512 DGEMM stack buffer clang uses on Windows (#6234, D303: wrong
  results then a crash for K > 341, slice10 S10-F15). macOS x86_64:
  no .subsections_via_symbols in the assembly kernels (patch 0004,
  D305: zig's linker dropped kernel code after the first .L label in
  executables linked against the archive, S10-F17). Windows on Arm:
  the core is read from the registry (patch 0002, D299), and win-arm64
  builds without the SME kernels, which Windows never selects. The
  recipe test runs the smokes on each subdir's runner; the Zen 4/5 case
  itself is not checked on such a CPU (none at hand).
- Link-time users of `libopenblas.a`: r-zig-pixi's sf, terra,
  gdalraster and lwgeom build through `pkg-config gdal geos proj`
  (zig-gdal's closure names no OpenBLAS), so Rtools' hard-coded
  `-lopenblas` is never reached; the likely first users are bigPLSR
  (`-lopenblas`) and fastPLS (`pkg-config openblas`), an inference, not
  in r-zig-pixi's stress set (r-zig-pixi, 2026-12-16).
- Where the dispatcher finds it (r-zig-pixi's side, named here so both
  agree; r-zig-pixi runtime-capabilities RC-D12, RC-D13): from r-zig
  build 19 the r-zig-openblas add-on is this one file, copied from
  `zig-libs/<dir>/lib` beside R's `libRblas` (`Rblas.dll`); with the
  add-on installed and `R_ZIG_BLAS` unset the dispatcher loads it by
  full path, and `R_ZIG_BLAS=openblas` tries it before its other places
  (beside R's libraries, the prefix's `lib`, `$CONDA_PREFIX`, the
  system's). A variant is chosen by which package is installed, never
  by a variable.
- Threads: `OPENBLAS_NUM_THREADS` / `OMP_NUM_THREADS` as upstream; no
  default is compiled in beyond `NUM_THREADS=64` (the most a pool may
  hold). r-zig-pixi's benchmark (their b18-wheel-blas section 2) decides
  which variant its envs install by default.
- Tests (recipe; builds 0 to 2): tests/openblas-shared.zig checks the
  shared library (R's 77 names exported, no internal name, system
  libraries only, glibc 2.17 / macOS 13.0, soname or install name) and
  runs tests/smoke/openblas-dl.c, which loads it by full path as R's
  dispatcher does and calls dgemm_, zdotc_ and zdotu_ through it;
  pkgtest2 links tests/smoke/openblas.c statically against
  `libopenblas.a` (dgemm_, cblas_dgemm, zdotc_/zdotu_ by struct,
  openblas_get_config). Later, with LAPACK: a dgesv through the Fortran
  names and LAPACKE, and a Fortran caller with its own flang-rt calling
  dgesv through the shared library (two runtimes, above); no undefined
  flang-rt or libc++ symbol in the shared library;
  no file outside `zig-libs/<dir>/`; on the openmp variant,
  `llvm-openmp`'s libomp is the only OpenMP library it needs, and on
  Windows `libomp.dll` binds to the already loaded module, not a second
  copy (load a libomp first, as R.dll does with OpenMP on, then the DLL,
  and check the module list). The smoke runs natively on every subdir's
  runner, windows-11-arm included: on Windows ARM64 r-zig-pixi's
  dispatcher takes the add-on's zig-openblas only, no other OpenBLAS
  (conda-forge's build cannot tell the CPU there). zig-openblas can
  (slice10 S10-F16): in omicron's
  win11-arm VM it reads MIDR_EL1 from the registry and picks the
  VORTEX kernels, and R's products through it match R's reference BLAS.

### zig-onetbb: shared tbb and tbbmalloc (slice10 D312)

From build 6 (build 5, the first with them, was not published),
zig-onetbb ships next to its static archives (lib/libtbb.a, lib/libtbb12.a
on Windows, and, new with them, lib/libtbbmalloc.a) oneTBB's
shared tbb and tbbmalloc in `lib/shared/`, for RcppParallel's system-TBB
mode (r-zig-pixi's request of 2026-12-19): RcppParallel loads libtbb and
libtbbmalloc when it is loaded and links `-L$TBB_LIB -Wl,-rpath,$TBB_LIB
-ltbb -ltbbmalloc` into itself and the packages built on it, so TBB is
one copy in the process. A directory of its own, so `-ltbb` in `lib/`
finds the static archive alone. oneTBB's names and links:
- linux: libtbb.so.12 (soname) and libtbbmalloc.so.2, the versioned files
  and the libtbb.so and libtbbmalloc.so links;
- macOS: libtbb.12.dylib and libtbbmalloc.2.dylib (install names
  `@rpath/<file>`), the versioned files and the libtbb.dylib and
  libtbbmalloc.dylib links;
- Windows: tbb.dll and tbbmalloc.dll and the import libraries libtbb.dll.a
  and libtbbmalloc.dll.a, which name those DLLs (D318, patch 0003): the
  names RcppParallel's loader (tbbLibraryPath) and link (-ltbb
  -ltbbmalloc) use by default, so RcppParallel and every package linking
  it share one TBB runtime; the static archive keeps upstream's
  libtbb12.a (terra).
zig's libc++ is linked into each (no shared libc++), system libraries only
(glibc 2.17, macOS 13.0), no RPATH, no build path; on linux each has
zig-toolchain's dso_fini .fini_array entry, so its C++ destructors run at
dlclose (slice10 S10-F32, D323); tests/onetbb-shared.zig
checks them and loads and unloads both. No tbbmalloc_proxy. tbb.pc still
describes the static archive; there is no tbbmalloc.pc.

### zig-libgifski: a Rust staticlib (slice10 D314, D322)

zig-libgifski 1.32.0 (the version CRAN's gifski R package wraps) ships
gifski's C library: lib/libgifski.a (the gifski crate as a Rust
staticlib, `--no-default-features --features gifsicle,png`: png from
build 1, for gifski_add_frame_png_file, which CRAN gifski calls; gifski's release
profile: panic=abort, LTO), include/gifski.h and lib/pkgconfig/gifski.pc,
licenses/gifski/ (AGPL-3.0-or-later). Rust targets: x86_64- and
aarch64-unknown-linux-gnu, x86_64- and aarch64-apple-darwin, x86_64- and
aarch64-pc-windows-gnullvm (built for UCRT, LLVM's libunwind and
compiler-rt: zig's runtime). gifski.pc's Libs name what the archive needs
besides itself, rustc's native-static-libs in zig's names:
- linux: -lutil -lrt -lpthread -lm -ldl -lunwind;
- macOS: -lm (rustc's -liconv is dropped when the archive names no
  iconv symbol, slice10 S10-F34);
- Windows: -lkernel32 -lntdll -luserenv -lws2_32 -ldbghelp
  -lapi-ms-win-core-synch-l1-2-0 -lunwind.
-lunwind is zig's LLVM libunwind (rustc's -lgcc_s; gnullvm's std needs it
without naming it). A consumer links it with zig as any other zig-*
archive; tests/smoke/gifski.c encodes frames through gifski's writer
thread on every subdir.

### zig-librsvg: librsvg's C library (slice10 D319)

zig-librsvg 2.63.5 (2.62.4 until slice 12) ships lib/librsvg-2.a
(librsvg's Rust crates as one static archive, through librsvg's own
meson build and cargo-c),
include/librsvg-2.0/librsvg/ and lib/pkgconfig/librsvg-2.0.pc (closed,
relocatable), licenses/librsvg/ (LGPL-2.1-or-later). Rust targets and
crate pinning as zig-libgifski (D314); the 350 crates of librsvg's
Cargo.lock are pinned (zig-libgifski: 96, one of them a git package). The archive holds the Rust
code alone: librsvg-2.0.pc's Requires (cairo, cairo-gobject,
cairo-png, pangocairo, pangoft2, glib, gio, gmodule, freetype2,
harfbuzz, libxml-2.0) bring the C libraries once (patch 0001 turns off
meson's static mode, under which rustc copied them into the archive),
and its Libs name rustc's native-static-libs in zig's names, from
2.63.5 on in rustc's order (upstream meson/query-rustc.py; 2.62.4
build 0's order changed with each build, slice12 S12-F7, D343) (linux
-lutil -lrt -lpthread -lm -ldl -lunwind; macOS -lm; Windows -lkernel32
-lntdll -luserenv -lws2_32 -ldbghelp -lapi-ms-win-core-synch-l1-2-0 -lm
-lunwind). No gdk-pixbuf API or loader, no rsvg-convert, no
introspection. macOS: no Foundation framework; locale_config's NSLocale
lookup is patched out, so the locale comes from LANG and LC_* as on linux.
zig-cairo build 4 adds cairo-gobject (libcairo-gobject.a,
cairo-gobject.pc; zig-glib a dependency of zig-cairo from then on).

### zig-grpc: gRPC with its code generator (slice11 D327)

zig-grpc 1.71.2 ships the static grpc, grpc++, gpr, grpc_unsecure,
grpc++_unsecure, address_sorting and gRPC's own upb_*_lib and
utf8_range_lib archives, include/grpc/ and include/grpcpp/,
lib/pkgconfig/{grpc,grpc++,gpr,grpc_unsecure,grpc++_unsecure}.pc
(closed, relocatable; Requires name the zig-* abseil, c-ares, openssl,
re2 and zlib modules), lib/cmake/grpc/, bin/grpc_cpp_plugin (.exe on
Windows; a program for the target, run at R package install time with
zig-protobuf's protoc), share/grpc/roots.pem, licenses/grpc/. No
grpc++_reflection, grpcpp_channelz or other library whose sources gRPC
generates at build time (gRPC_BUILD_CODEGEN=OFF), no other plugin, no
OpenTelemetry plugin. On macOS gRPC runs its POSIX event engine (the
CFStream engine is iOS-only). gRPC's upb and utf8_range archives carry
the same C names as zig-protobuf's libupb.a and libutf8_range.a; a
program linking both (`pkg-config --libs grpc++ protobuf`) keeps one
definition of each, which is sound because both are the same code: the
build stops unless grpc's bundled headers equal zig-protobuf's, so
zig-grpc and zig-protobuf versions move together (grpc 1.71 with
protobuf 29). zig-c-ares 1.34.9 ships lib/libcares.a, include/ares*.h,
lib/pkgconfig/libcares.pc (-DCARES_STATICLIB in Cflags) and
lib/cmake/c-ares/.

### zig-lapack: BLAS and LAPACK under Rtools' names (slice11 D328)

zig-lapack 0.3.34 ships lib/liblapack.a and lib/libblas.a, the same
archive under both names: OpenBLAS 0.3.34's optimized BLAS and CBLAS
with reference LAPACK 3.12.0 in its C translation (OpenBLAS's C_LAPACK:
no Fortran compiler, no Fortran runtime; libc, libm and pthreads only),
DYNAMIC_ARCH and OpenBLAS's threads as zig-openblas.
lib/pkgconfig/lapack.pc (-llapack) and blas.pc (-lblas), closed and
relocatable, licenses/lapack/ (LAPACK's modified BSD and OpenBLAS's
BSD-3-Clause). `-llapack -lblas` (CRAN float's Makevars.ucrt) and
`-lblas` alone both link; a member is never pulled from both archives,
since the first named defines every symbol. No headers and no shared
library, so zig-lapack and zig-openblas share no file. A program should
not link zig-lapack's archives and zig-openblas's libopenblas.a
together (the same OpenBLAS objects twice). zig-openblas stays BLAS
only (D297).

### zig-coinutils, zig-osi, zig-clp, zig-cgl, zig-symphony: the COIN-OR stack (slice13 COINOR-D1..D15)

zig-coinutils 2.11.14, zig-osi 0.108.13, zig-clp 1.17.12, zig-cgl
0.60.11 and zig-symphony 5.6.19, all six subdirs, are the last releases
of the series Rtools45 ships (CoinUtils 2.11.0, Osi 0.108.2, Clp 1.17.0,
Cgl 0.60.0, SYMPHONY 5.6.17; COINOR-D1), for CRAN's Rsymphony (SYMPHONY),
pcaL1 (Clp's C interface) and coinclp (installed and loaded with r-zig 21
on osx-arm64, COINOR-F12). Each builds on the ones before it;
zig-coinutils builds on zig-zlib and zig-bzip2 (compressed MPS and LP
files, as Rtools45's). Headers are in include/coin/ (COIN-OR's layout);
every .pc has Cflags -I${prefix}/include/coin -I${prefix}/include, so
`#include <symphony.h>` and Rsymphony's `#include <coin/symphony.h>` both
resolve (COINOR-D5). Archives and modules keep upstream's names:
libCoinUtils.a (coinutils.pc, Requires zlib bzip2); libOsi.a and
libOsiCommonTests.a (osi.pc, osi-unittests.pc); libClp.a,
libClpSolver.a and libOsiClp.a (clp.pc with -lClpSolver -lClp,
osi-clp.pc); libCgl.a (cgl.pc); libSym.a and libOsiSym.a (symphony.pc,
osi-sym.pc). The .pc files are closed: `pkg-config --libs symphony`
gives -lSym -lCgl -lOsiClp -lClpSolver -lClp -lOsi -lCoinUtils -lm
-lc++ -lz -lbz2. Rtools45-style fixed lists link too: Rsymphony's
Makevars.ucrt (-lSym -lCgl -lOsiClp -lClp -lOsi -lCoinUtils -lz -lbz2)
and pcaL1's (-lClp -lCoinUtils -lz -lbz2), each with the C++ runtime;
no Windows system library is needed. Rsymphony's Makevars.ucrt also
passes -fopenmp $(BLAS_LIBS) $(LAPACK_LIBS), and pcaL1's
-I${R_TOOLS_SOFT}/include/coin and $(LAPACK_LIBS) $(BLAS_LIBS) $(FLIBS);
these come from r-zig, not from these packages (COINOR-F15, not run on
Windows). On linux and macOS pcaL1's configure takes, in order,
PKG_CPPFLAGS/PKG_LIBS from the environment, pkg-config clp,
--with-clp-include/--with-clp-lib, then the clp program (configure.ac
lines 38-41, 71-93, 104-127, 130-213), so with zig-clp installed and
pkg-config on PATH clp.pc wins; Rsymphony's asks pkg-config for
SYMPHONY, then symphony, else uses its fixed list. No BLAS, LAPACK, GLPK, AMD/CHOLMOD,
MUMPS, ASL, readline, OpenMP or PVM (COINOR-D3, D9). SYMPHONY is
sequential and, as upstream builds it, compiled as C++ (C++14,
COINOR-D10): symphony.h declares its API without extern "C", so a
consumer includes it from C++ (Rsymphony's R_symphony.cc is C++). Clp's
C interface (Clp_C_Interface.h, used from C by pcaL1) has C linkage. No
programs (clp, symphony; COINOR-D7) and no symphony-app.pc (its
libSymAppl is not built; COINOR-D11). run_exports x.x (COINOR-D14).
Licence EPL-2.0: each tarball's top-level LICENSE as
licenses/<name>/LICENSE; the slice13 D437 audit found no other notice to
ship (COINOR-F19). SYMPHONY's sym_version() still prints 'Distributed
under the Eclipse Public License 1.0' (master.c line 72); 5.6.19 is
EPL-2.0 (CHANGELOG.md, README.md, top-level LICENSE).

### zig-jags (slice13 JAGS-D1..D14)

zig-jags 5.0.3, all six subdirs, ships JAGS for CRAN's rjags 5-6 and the
packages built on it (JAGS-D7). It is built without a Fortran compiler
(its BLAS and LAPACK wrappers are C++, JAGS-D3), on zig-lapack, without
OpenMP (JAGS-D10).
- One static archive holds libjags, the eight modules (basemod, bugs,
  diag, dic, glm, lecuyer, mix, msm) and libjrmath (JAGS-D1, D8). A
  program that uses jags::Console links every module; the modules
  register at start-up and Console::loadModule() finds them without a
  shared object. rjags links it into rjags.so: one JAGS and one libc++
  per process.
- linux and macOS: include/JAGS/, lib/libjags.a, lib/libjrmath.a,
  lib/pkgconfig/jags.pc (`Libs: -L${libdir} -ljags -lc++`,
  `Requires: lapack`, Cflags `-I${jagsincludedir}`, moduledir
  `${libdir}/JAGS/modules-5`; JAGS-D11), lib/JAGS/modules-5/<module>.so
  (stubs), bin/jags.
- Windows (JAGS-D6): JAGS/include/ (flat), JAGS/<r_arch>/bin/{libjags-5.a,
  libjrmath-0.a, libjags-5.dll (stub), jags-terminal.exe, jags.bat} and
  JAGS/<r_arch>/modules/<module>.dll (stubs); <r_arch> is x64 on win-64
  and empty on win-arm64; no include/ and no archive in lib/ at the
  sub-prefix root; lib/pkgconfig/jags.pc names those files (`-ljags-5
  -lc++`, Requires lapack). The objects that call LAPACK carry a
  `-defaultlib:liblapack.a` linker directive, because rjags'
  Makevars.win links `-ljags-5` alone (JAGS-D5). A consumer sets
  JAGS_ROOT (R CMD INSTALL) and JAGS_HOME (R sessions) to
  `<envdir>/zig-libs/<triple>/JAGS`; r-zig build 22 sets both
  (JAGS-F18).
- The stubs hold no code (JAGS-D2). They exist because rjags dyn.loads
  `<moddir>/<module>` before it asks the Console, and on Windows checks
  for `<r_arch>/bin/libjags-5.dll`. No run path, no soname; macOS
  install name `@rpath/<file>`.
- bin/jags (jags-terminal.exe, run through jags.bat, on Windows) is for
  runjags, whose run.jags() needs a jags program (JAGS-D4, JAGS-F6). It
  links the modules (registered, no dlopen), zig-lapack and JAGS's
  bundled libltdl (for any other module; on linux its compiled-in system
  path is libtool's generic "/lib /usr/lib"), stripped, system libraries
  only (glibc 2.17, macOS 13.0). runjags finds `<JAGS_ROOT>/bin/jags` or
  jags on PATH; on linux a consumer keeps `<envdir>/zig-libs/<triple>/bin`
  on the R session's PATH, not only on R CMD's. tests/jags-program.zig
  runs the program (jags.bat on Windows) on each subdir's test runner
  (JAGS-D13).
- run_exports x (JAGS-D9). Licence GPL-2.0-only AND GPL-2.0-or-later AND
  LGPL-2.1-or-later; licenses/jags/ holds the notices of the compiled-in
  parts, zig-lapack's and libltdl's included (JAGS-D12, D437, D442).
- Not supported: JAGS modules built by other R packages (runjags' own
  module, RoBMA, neojags, BayesTools: each links its own libjags,
  JAGS-F5). On linux rjags' pkg.compile.flags() rewrites `linux` in the
  path to 1, which stops module packages (runjags) from compiling
  (JAGS-F7; an rjags defect, a per-package workaround in r-zig,
  section 6).

### zig-msmpi and zig-mpich: MPI (slice13 MPI-D1..D16)

MPI for CRAN's Rmpi, pbdMPI, npRmpi and Rhpc (doMPI on Rmpi): the MS-MPI
SDK on Windows, MPICH on linux and macOS (MPI-D1). No zig-* dependency.
- zig-msmpi 10.1.1, win-64 and win-arm64 only (build.skip `not win`,
  MPI-D7, D9), Rtools45's files (MPI-D8): include/mpi.h, byte for byte
  Rtools45's (MSYS2 d7d54d1: Microsoft's v10.1.1 header plus the
  MPI_Aint_add and MPI_Aint_diff declarations); lib/libmsmpi.a, an import
  library for msmpi.dll (zig dlltool from Rtools45's gendef list; every
  function mpi.h declares); lib/pkgconfig/msmpi.pc (`-lmsmpi`, written by
  the recipe); licenses/msmpi/ (Microsoft's MIT licence and MPICH's
  notice). No DLL: the runtime is the system's MS-MPI, whose
  msmpisetup.exe puts msmpi.dll in System32 and also installs mpiexec and
  smpd. No Fortran files, no mpicc.exe. MS-MPI has no ARM64 runtime
  (MPI-F5), so on win-arm64 packages compile and link but cannot load.
  The R packages compile against mpi.h, which rzig's `-idirafter
  <zig-libs>/include` serves with no variable set (Rhpc's MSMPI_INC may
  stay unset), and link an import library they make themselves with
  $(DLLTOOL) from their own .def (MPI-F1, F7); other consumers link
  -lmsmpi. Rmpi calls MPI_Init in .onLoad, so R CMD INSTALL's load test
  needs msmpi.dll installed. tests/msmpi-imports.zig checks that a DLL
  linked with -lmsmpi imports its MPI names from msmpi.dll (MPI-D13).
  run_exports x.
- zig-mpich 5.0.3, linux-64, linux-aarch64, osx-64 and osx-arm64 only
  (build.skip `win`), ch3:nemesis with Hydra; no Fortran, C++ bindings,
  ROMIO (no mpio.h, no MPI_File_*), hwloc (no `-bind-to`) or GPU support
  (MPI-D2, D4): lib/libmpi.a, the whole library (on macOS upstream's
  libmpi.a and libpmpi.a merged, MPI-D10; json-c 0.13.99, MPL and PMI
  globals inside, unprefixed, MPI-F15); lib/libmpich.a, libmpl.a and
  libopa.a as symlinks to it (MPI-D3); include/mpi.h and
  include/mpi_proto.h; lib/pkgconfig/mpich.pc (`-lmpi -lpthread`, closed,
  relocatable); bin/mpiexec.hydra with mpiexec and mpirun as links and
  bin/hydra_pmi_proxy (MPI-D5; -s, no run path, libc or libSystem only);
  bin/mpicc (section 2 config scripts); licenses/mpich/ (COPYRIGHT,
  json-c-COPYING, json-c-NOTICE, uthash-NOTICE, zig-LICENSE). No other
  MPICH program and no upstream compiler wrapper (MPI-D6). MPI 5.0 with
  MPI_THREAD_MULTIPLE. Compiled-in configure strings name the neutral
  /zig-libs/<dir>/..., no build path. run_exports x (MPI-D12).
- Finding zig-mpich from the R packages (S=<envdir>/zig-libs/<triple>;
  no package finds it by itself): Rmpi and npRmpi with MPI_ROOT=$S and
  RMPI_TYPE=MPICH2 (as r-zig sets them; RMPI_TYPE alone writes an empty
  -I, MPI-F24), or RMPI_INCLUDE=$S/include RMPI_LIB_PATH=$S/lib
  RMPI_TYPE=MPICH2; pbdMPI with MPI_INCLUDE, MPI_LIB_PATH and
  MPI_TYPE=MPICH2; Rhpc through `mpicc -show` (MPI-D15) or MPI_ROOT=$S;
  other consumers through pkg-config `mpich`. The type must be MPICH2:
  OPENMPI dlopens libmpi.so, MPICH drops -DMPI2 and with it spawn
  (MPI-F6, F7).
- Run time: a singleton MPI_Init needs nothing (it finds its address
  from the interfaces, MPI-F20). A singleton MPI_Comm_spawn runs
  `mpiexec` from PATH (MPI-F9), so a consumer keeps $S/bin on the R
  session's PATH, not only on R CMD's. Hydra names the node by
  gethostname() and resolves it; where the host name does not resolve, a
  consumer points HYDRA_HOST_FILE at a file that names localhost
  (MPI-D14, MPI-F19). Each R package DLL carries its own MPICH: one MPI
  package per process (MPI-F16, inferred).
- Licences: zig-msmpi MIT AND mpich2; zig-mpich mpich2 AND MIT AND
  BSD-1-Clause (MPI-D16, D437, D442).

### zig-flint (slice13 FLINT-D1..D11)

- FLINT 3.3.1 with Arb, Rtools45 build 6768's version (D9; FLINT-D1),
  all six subdirs, for CRAN's flint (0.1.5 needs FLINT >= 3). Built with
  FLINT's own autotools configure (FLINT-D2) on zig-gmp and zig-mpfr;
  runs with zig-gmp 6.3.* and zig-mpfr 4.2.* (their run_exports).
- Files: `lib/libflint.a` (one member per source file: 5006 on x86_64,
  5021 on aarch64; patches/0001, FLINT-D6), `include/flint/*.h`
  (upstream's headers with the target's configured flint-config.h,
  config.h, flint-mparam.h and gmpcompat.h, the C++ NTL-interface.h and
  gettimeofday.h; code includes `<flint/flint.h>`),
  `lib/pkgconfig/flint.pc`, `licenses/flint/` (COPYING, COPYING.LESSER,
  bernmm-LICENSE, dirichlet-GPL-NOTICE, gettimeofday-NOTICE). No bin/,
  share/ or shared library.
- `flint.pc`: `Requires: gmp >= 6.2.1 mpfr >= 4.1.0`,
  `Libs: -L${libdir} -lflint`, `Cflags: -I${includedir}`,
  prefix=${pcfiledir}/../..; the closure is -lflint -lmpfr -lgmp, with no
  -lpthread or -lm (slice7 D199).
- Threads (FLINT-D5): thread-safe (FLINT_USES_TLS) with the pthread
  thread pool (FLINT_USES_PTHREAD; flint_set_num_threads) on every OS; on
  Windows winpthreads from zig's MinGW libc, which zig links itself.
- Code (FLINT-D3, D4): -O3 at -mcpu=baseline (no -march, no AVX2 or
  AVX-512 assumed), inline assembly in longlong.h on every target, the
  arm64 assembly kernels on aarch64 (linux, macOS, Windows). fft_small is
  on aarch64 only; x86_64 uses FLINT's older fft module (FLINT-F3).
- FLINT_DLL is empty (the autotools flint.h), so a static link on
  Windows needs no define.
- CRAN flint finds the library through pkg-config (flint, mpfr, gmp; it
  rejects a flint.pc older than 3.1.0). Without pkg-config its configure
  falls back to -lflint -lmpfr -lgmp, and r-zig adds zig-libs' include
  and lib directories itself (section 6), so no R_FLINT_CPPFLAGS,
  R_FLINT_CFLAGS, R_FLINT_LDFLAGS or R_FLINT_LIBS is needed (verified on
  osx-arm64, linux-aarch64 and win-arm64 with r-zig 21; FLINT-F6).
- run_exports x.x: FLINT gives every minor release a new soname major
  (3.3.0 and 3.3.1: 21).
- Licence: LGPL-3.0-or-later AND BSD-2-Clause AND GPL-2.0-or-later
  (FLINT-D9, D10; slice13 D437): bernmm's BSD-2-Clause notice
  (src/bernoulli/mod_p_harvey.c) and, read literally, Arb's old
  GPL-2.0-or-later header on src/dirichlet/char_index.c and index_char.c
  (dirichlet_char_index, dirichlet_index_char), both compiled in on every
  target. A binary that links libflint.a statically carries the LGPL
  relink obligation (as zig-geos, DESIGN.md 5.8) and these notices.

### zig-suitesparse (slice13 SUITESPARSE-D1..D10)

zig-suitesparse 7.14.1, all six subdirs, ships SuiteSparse_config 7.14.1,
AMD 3.3.4, CAMD 3.3.5, COLAMD 3.3.5, CCOLAMD 3.3.5, CHOLMOD 5.3.5 and
UMFPACK 6.3.8 as static archives (lib/libsuitesparseconfig.a, libamd.a,
libcamd.a, libcolamd.a, libccolamd.a, libcholmod.a, libumfpack.a), built
with SuiteSparse's root CMake build, for CRAN's sparselu (UMFPACK) and for
CHOLMOD users (rbff, Eigen's CholmodSupport). It is not Rtools45's 5.10.1
(SUITESPARSE-D1): Rtools-style fixed link lines that name -lcholmod
-lcolamd -lamd -lsuitesparseconfig only (TMB's Windows line) miss CAMD,
CCOLAMD and LAPACK; use pkg-config CHOLMOD.
- CHOLMOD has every module, the GPL MatrixOps, Modify and Supernodal
  included, and its bundled METIS under SuiteSparse_metis_* names;
  UMFPACK uses CHOLMOD's orderings (SUITESPARSE-D2). No KLU, BTF, LDL,
  CXSparse, SPQR, ParU, SPEX, Mongoose, RBio, GraphBLAS or LAGraph; no
  OpenMP, CUDA or Fortran (D3).
- BLAS and LAPACK are zig-lapack's (32-bit integers, name_ symbols), a
  run dependency (D4); a program that links zig-suitesparse gets
  zig-lapack's OpenBLAS and does not also link zig-openblas's
  libopenblas.a (section "zig-lapack").
- Headers: include/suitesparse/{SuiteSparse_config,amd,camd,colamd,
  ccolamd,cholmod,umfpack}.h as upstream installs them, and in include/ a
  one-line header of each name that includes the real one, so
  <suitesparse/cholmod.h> and <cholmod.h> both work, with the .pc Cflags
  and with r-zig's -I or -idirafter <sub>/include (D5).
- pkg-config modules (upstream's names, case-sensitive):
  SuiteSparse_config, AMD, CAMD, COLAMD, CCOLAMD, CHOLMOD, UMFPACK,
  closed and relocatable, Cflags -I<sub>/include/suitesparse; CHOLMOD.pc
  and UMFPACK.pc require zig-lapack's lapack, so on linux-64
  `pkg-config --libs UMFPACK` gives -lumfpack -lcholmod -lamd -lcolamd
  -lcamd -lccolamd -lsuitesparseconfig -llapack -lm -lpthread (win-arm64:
  ... -llapack -ladvapi32). No environment variable is needed. No
  lib/cmake (D6) and no programs.
- Every defined name has a SuiteSparse prefix (SuiteSparse_metis_,
  cholmod_, umf, amd, camd, colamd, ccolamd, symamd, csymamd,
  SuiteSparse_), and zig-glpk's bundled AMD and COLAMD are
  _glp_-prefixed, so both link into one program (SUITESPARSE-F2, F3);
  Matrix's own SuiteSparse copy and sparselu work in one R session on
  linux-64 (F4). TMB's supernodal mode also needs LAPACKE_*
  (-DEIGEN_USE_LAPACKE), which zig-lapack does not build, so it still
  does not link (F9).
- Licence: each library its own (BSD-3-Clause; CHOLMOD LGPL-2.1-or-later
  and GPL-2.0-or-later modules, Apache-2.0 headers and METIS; UMFPACK
  GPL-2.0-or-later); -lcholmod always brings in the GPL modules, so an R
  package DLL that links CHOLMOD or UMFPACK is GPL (D10);
  licenses/suitesparse/ holds 15 files (D437, D9). run_exports x.x (a 7.y
  release can raise a library's ABI major: 7.3.0 took CHOLMOD from 4 to
  5; D7).

### zig-raptor2, zig-rasqal, zig-redland: the Redland RDF libraries (slice13 REDLAND-D1..D11)

zig-raptor2 2.0.16, zig-rasqal 0.9.33 and zig-redland 1.0.17, all six
subdirs, Rtools45 build 6768's versions and the latest releases
(REDLAND-D2), for CRAN's redland. Each builds on the ones before it:
zig-raptor2 on zig-libxml2, zig-libxslt and zig-libcurl; zig-rasqal on
zig-raptor2, zig-gmp and, on Windows, zig-libgnurx; zig-redland on
zig-raptor2, zig-rasqal and zig-sqlite.
- zig-raptor2 carries the upstream fixes of CVE-2024-57822 and
  CVE-2024-57823, libxml2 2.11 and 2.12 compatibility, libcurl found
  through pkg-config, long curl_easy_setopt values, a Turtle parser that
  parses a second document without the first one's prefixes
  (REDLAND-D11) and, for Windows, qsort_s for sort_r and no dllexport in
  librdfa.
- Files: lib/libraptor2.a, include/raptor2/{raptor2,raptor}.h,
  raptor2.pc (Requires libxml-2.0 libxslt libcurl); lib/librasqal.a,
  include/rasqal/rasqal.h, rasqal.pc (Requires raptor2 gmp, and regex on
  Windows); lib/librdf.a, include/{redland,librdf,rdf_*}.h, redland.pc
  (Requires raptor2 rasqal sqlite3); licenses/raptor2/ (with
  librdfa-LICENSE), licenses/rasqal/ (with libmtwist-mt.c-header.txt),
  licenses/redland/. No programs (rapper, roqet, rdfproc,
  redland-config, rasqal-config) and no lib/redland storage modules.
- The .pc files are written by the recipes in place of upstream's
  (REDLAND-D7), closed and relocatable; rasqal.pc and redland.pc keep
  upstream's have_raptor2_api=1 variable; on Windows their Cflags carry
  -DRAPTOR_STATIC, -DRASQAL_STATIC and -DREDLAND_STATIC, which the
  headers need to drop dllimport (CRAN redland's Makevars.ucrt passes
  them too). `pkg-config --libs redland` gives -lrdf -lrasqal -lraptor2
  with the closure (-lxslt -lxml2 -lcurl and its libraries, -lgmp,
  -lsqlite3, and -lregex on Windows); the pkg-config names are the ones
  Rtools45 ships; no environment variable.
- raptor2: parsers rdfxml, ntriples, turtle, trig, nquads, rdfa,
  rss-tag-soup, grddl (libxslt), guess, no JSON parser (no YAJL);
  serializers among them rdfxml, rdfxml-abbrev, turtle, ntriples,
  nquads, json, dot, html, atom, rss-1.0; the WWW layer is zig-libcurl;
  no ICU NFC check of RDF/XML literals, which Rtools45's raptor has
  (REDLAND-D3).
- rasqal: SPARQL; REGEX and REPLACE use POSIX regex (libc's,
  zig-libgnurx's on Windows; POSIX ERE, TRE on macOS), not PCRE as
  Rtools45's (REDLAND-D4); xsd:decimal through GMP (D5); its own UUID,
  digest and random (libmtwist) code. A rasqal API user adds data graphs
  after rasqal_query_prepare of a SELECT query (REDLAND-F6);
  'VALUES ?x {1 2 3}' gives one row in 0.9.33 (REDLAND-F7).
- redland: storages built in, memory, hashes (in memory only, no
  Berkeley DB), trees, file, sqlite; no libltdl, no mysql, postgresql,
  virtuoso or 3store (REDLAND-D6); local MD5 and SHA-1 digests; the only
  compiled-in path is the neutral, non-existent
  /zig-libs/<dir>/share/redland.
- run_exports: zig-raptor2 x, zig-rasqal x.x.x (REDLAND-D10: a new rasqal
  release rebuilds zig-redland), zig-redland x. Licences:
  LGPL-2.1-or-later OR GPL-2.0-or-later OR Apache-2.0, for zig-rasqal AND
  Unlicense (libmtwist).

### zig-boost and zig-quantlib (slice13 QUANTLIB-D1..D22)

zig-boost 1.88.0 (Rtools45's, D9; QUANTLIB-D18), all six subdirs, ships
Boost's headers only: include/boost/ (boost/ of the b2-nodocs release
tarball, the tree `b2 headers` assembles, 16011 files; it also holds the
headers of the Boost libraries that are compiled, whose archives are not
shipped; QUANTLIB-D1, D2), lib/pkgconfig/boost.pc (written by the recipe,
Boost installs none: Cflags -I${includedir}, no Libs; QUANTLIB-D3) and
licenses/boost/ (BSL-1.0 and the notices of the third-party code in the
headers, D437, QUANTLIB-D20). No archive, no program, no CMake package
config (QUANTLIB-D4): a CMake consumer uses FindBoost (CMP0167 OLD) with
Boost_INCLUDE_DIR. An R package that includes boost/ without LinkingTo BH
(impARI's boost/math/distributions/beta.hpp) needs no flag: rzig's
zig-libs include path serves it after the package's own flags
(-idirafter on Windows, -I on unix), so LinkingTo BH headers come first.
boost_version (1.92.0) stays the build-only Boost source of zig-thrift,
zig-arrow and zig-poppler; their packages do not depend on zig-boost
(QUANTLIB-D5). run_exports x.x (QUANTLIB-D6).

zig-quantlib 1.41 (Rtools45's, D9; QUANTLIB-D18), all six subdirs, ships
lib/libQuantLib.a (QuantLib's CMake build, the library only,
QUANTLIB-D9; upstream's defaults, QUANTLIB-D10: boost::shared_ptr behind
ext::shared_ptr, std::any and std::optional, no intraday dates, no
sessions, no thread-safe observers; no OpenMP), include/ql/,
lib/pkgconfig/quantlib.pc (upstream's, closed and relocatable: Cflags
-I${includedir}, Libs -L${exec_prefix}/lib -lQuantLib -lc++; no Requires,
no Windows system library), bin/quantlib-config on linux and macOS
(section 2 config scripts; QUANTLIB-D11) and licenses/quantlib/
(BSD-3-Clause LICENSE.TXT and the notices of the code compiled into the
archive: Jaeckel, MINPACK, fdlibm's erf, MT19937, Joe and Kuo's direction
numbers, Boost.MultiIndex's SGI/HP tree, Boost's BSL-1.0; D437,
QUANTLIB-D21). No lib/cmake/QuantLib (its targets file names the
build-time Boost include directory; QUANTLIB-D12), no test suite,
benchmark or example programs. QuantLib's headers include Boost, so
zig-quantlib runs on zig-boost 1.88.* (host dependency plus zig-boost's
x.x run_exports), whose headers sit in the same include/. Boost header
paths compiled into libQuantLib.a read /zig-libs/<dir>/include/..., a
neutral, non-existent path (QUANTLIB-D15). CRAN's RQuantLib configures
through quantlib-config on linux and macOS and through
`pkg-config --cflags/--libs quantlib` on Windows; when pkg-config gives
nothing its Makevars.win silently downloads rwinlib's QuantLib, so
r-consumer checks that RQuantLib.out holds `-lQuantLib -lc++` and no
`winlibs.R` (QUANTLIB-D19). run_exports x.x (QUANTLIB-D14).

### zig-opencl-icd-loader (slice13 SMALL-D1..D5, D13, D15, D16)

zig-opencl-icd-loader 2026.12.21, all six subdirs: the Khronos
OpenCL-ICD-Loader and OpenCL-Headers of one tag in one package
(SMALL-D1). Files: lib/libOpenCL.a (the static loader; MinGW's OpenCL.a
renamed), include/CL/*.h (OpenCL 3.0 headers; no include/OpenCL on any
subdir, SMALL-D13), lib/pkgconfig/OpenCL.pc and OpenCL-Headers.pc
(closed, relocatable), licenses/opencl-icd-loader/ (LICENSE,
adapter-NOTICE, D437) and licenses/opencl-headers/. Not shipped:
cllayerinfo, the CMake package files (SMALL-D4: CMake consumers use
FindOpenCL). OpenCL.pc: Requires OpenCL-Headers; Libs -lOpenCL, plus
-lcfgmgr32 -ladvapi32 -lole32 on Windows (upstream's -lruntimeobject
dropped, SMALL-F3) and -ldl -lpthread on linux (SMALL-F4), nothing more
on macOS. A Windows link must name -lcfgmgr32 -lole32 (zig adds advapi32
itself); a `#pragma comment(lib, ...)` directive in the archive does
not do it, because clang emits no .drectve for it on windows-gnu
(SMALL-D15, F15; an `__asm__` .drectve, which zig's lld-link honours as
for zig-jags, JAGS-D5, was not tried), so CRAN's OpenCL and GeneralizedUmatrixGPU, whose
configure.win scripts pass only OCLLIB, cannot link it on Windows as
they stand (SMALL-F14). On macOS, consumers that include <OpenCL/...>
(CRAN's packages) use the SDK framework's headers and -framework OpenCL,
nothing from this package; the loader serves <CL/...> consumers and
ICD-registered implementations. ICDs are found at run time
(OCL_ICD_VENDORS, /etc/OpenCL/vendors, OCL_ICD_FILENAMES on linux and
macOS; the registry and the display adapters' driver keys on Windows);
layers through OPENCL_LAYERS and OPENCL_LAYER_PATH. None is shipped:
without one, clGetPlatformIDs returns CL_PLATFORM_NOT_FOUND_KHR. The
loader is linked into each consumer statically (no loader-managed
dispatch, which needs upstream's shared build). run_exports x (the
release year, SMALL-D5).

### zig-libapparmor (slice13 SMALL-D6..D8, D10, D11, D14)

zig-libapparmor 5.0.2, linux-64 and linux-aarch64 only
(`build.skip: not linux`; SMALL-D6, D8): AppArmor's userspace library
(change_profile, change_hat, getcon, the audit log parser), built with
upstream's autogen.sh and configure (SMALL-D7). Files: lib/libapparmor.a,
include/sys/apparmor.h, include/sys/apparmor_private.h,
include/aalogparse/aalogparse.h, lib/pkgconfig/libapparmor.pc (closed:
Libs -lapparmor -lpthread), licenses/libapparmor/ (COPYING.LGPL, LICENSE,
PMurHash-NOTICE). No programs, bindings or man pages. The archive has no
symbol versions: change_hat and aa_query_label are plain aliases, the
@IMMUNIX_1.0 and @APPARMOR_1.x compatibility names do not exist (patch
0002, SMALL-D11), so the archive links into a shared object. It defines
no C library name: reallocarray is renamed _aa_reallocarray
(SMALL-D14); the other globals are the _aa_* helpers and query_label.
Licence LGPL-2.1-only AND GPL-2.0-only: kernel_interface.o
(GPL-2.0-only) is in the archive, and RAppArmor's and unix's calls do
not pull it (SMALL-F7, F18). CRAN's RAppArmor and unix configure through
`pkg-config libapparmor` and build with AppArmor only when
/sys/module/apparmor exists on the build machine (NO_APPARMOR turns it
off); RAppArmor requires unix built with it
(`unix::aa_config()$compiled`). run_exports x (libapparmor.so.1 since
AppArmor 2.x).

### zig-libheif (slice13 SMALL-D9)

zig-libheif 1.23.7 build 1 (slice12 D340, D341) is the first build
without a build path in heif_version.h and libheif-config.cmake; slice
13 keeps it, and a consumer pins zig_*_1 or later.

### zig-ffmpeg, zig-lame, zig-libogg, zig-libvorbis (slice13 FFMPEG-D1..D17)

zig-ffmpeg 7.1.6, all six subdirs, is FFmpeg's libraries in the LGPL
build (avutil_license() "LGPL version 2.1 or later"; no --enable-gpl,
--enable-version3 or --enable-nonfree, and the three GPL-2.0-or-later
parts 7.1 compiles without --enable-gpl are left out: the codecview and
perlin filters are disabled and the aarch64 AC-3 DSP code is built only
under CONFIG_GPL, FFMPEG-D14), for CRAN's av.
- It installs lib/lib{avfilter,avformat,avcodec,swscale,swresample,
  avutil}.a, include/lib<name>/ and lib/pkgconfig/lib<name>.pc
  (libavfilter 10.5.100, libavformat 61.7.103, libavcodec 61.19.101,
  libswscale 8.3.100, libswresample 5.3.100, libavutil 59.39.100); no
  ffmpeg or ffprobe, no libavdevice, no libpostproc, no docs, examples or
  presets (no share/).
- External libraries, all zig-* packages named in the .pc files:
  zig-zlib, zig-bzip2, zig-xz, zig-lame (libmp3lame), zig-libvorbis on
  zig-libogg, zig-aom (libaom-av1 encoder and decoder) and zig-libwebp
  (libwebp and libwebp_anim encoders). Each FFmpeg .pc Requires the
  FFmpeg modules below it and lists the external and system libraries in
  Libs, so `pkg-config --libs libavfilter` is the whole closure and
  contains -lmp3lame, which av's Makevars.win looks for before it uses a
  pkg-config FFmpeg. System libraries: linux and macOS -pthread -lm
  -latomic; Windows -lm -latomic -luser32 -lbcrypt -lole32 -lws2_32
  (every FFmpeg .pc has -latomic, FFMPEG-F13).
- Nothing is auto-detected (FFMPEG-D6): no hardware acceleration (DXVA2,
  D3D11VA, D3D12VA, MediaFoundation, AMF, VAAPI, VDPAU, CUDA, Vulkan,
  VideoToolbox), no Apple frameworks, no SDL2, no iconv, no TLS (no
  https; the plain network protocols stay). Win32 threads on Windows,
  pthreads elsewhere (FFMPEG-D10); nasm assembly on x86_64 with run-time
  CPU dispatch, NEON on aarch64 (FFMPEG-D8).
- On linux the archives are compiled with -fvisibility=hidden
  (FFMPEG-D12): FFmpeg's symbols stay local to the consumer's shared
  object, which cannot re-export FFmpeg's API. avcodec_configuration()
  shows the neutral prefix /zig-libs/<dir>; no build path or install
  prefix is compiled in (FFMPEG-D7). av's own testthat needs libx264 and
  libxvid and fails against this build (FFMPEG-F10). run_exports "x".
  Licence LGPL-2.1-or-later with the permissive notices of compiled-in
  code in licenses/ffmpeg/ (FFMPEG-D15).
- Support libraries, usable alone, all six subdirs: zig-lame 3.101
  (lib/libmp3lame.a, include/lame/lame.h, lame.pc with -lmp3lame and
  Cflags -I${includedir}/lame as upstream writes it; the library only, no
  lame program and no decoder, FFMPEG-D3); zig-libogg 1.3.6
  (lib/libogg.a, include/ogg/, ogg.pc, lib/cmake/Ogg/); zig-libvorbis
  1.3.7 (lib/libvorbis.a, libvorbisenc.a, libvorbisfile.a,
  include/vorbis/, vorbis.pc, vorbisenc.pc, vorbisfile.pc with Requires
  ogg and vorbis, lib/cmake/Vorbis/; the vorbisenc objects only in
  libvorbisenc.a, FFMPEG-D5; compiled with -fsigned-char, FFMPEG-D4).
  None needs a Windows system library. run_exports "x" for each.
  Licences: zig-lame LGPL-2.0-or-later AND LGPL-2.1-or-later
  (FFMPEG-D16), zig-libogg and zig-libvorbis BSD-3-Clause.

### zig-opencv (slice13 OPENCV-D1..D21)

zig-opencv 4.12.0 (Rtools45's version), all six subdirs, static, for
CRAN's opencv and rip.opencv.
- Modules (OPENCV-D2): core, imgproc, imgcodecs, videoio, highgui,
  objdetect, photo, features2d, flann, calib3d, dnn, video, ml, stitching
  and, from opencv_contrib 4.12.0, xfeatures2d and wechat_qrcode. It
  installs lib/libopencv_<module>.a (on Windows
  lib/libopencv_<module>4120.a, upstream's MinGW names as Rtools45's,
  OPENCV-D13), lib/libquirc.a (OpenCV's bundled quirc, the only bundled
  archive, OPENCV-D17), include/opencv4/opencv2/,
  share/opencv4/haarcascades/ and lbpcascades/ (OPENCV-D14) and
  licenses/opencv/.
- lib/pkgconfig/opencv4.pc is closed and relocatable: Libs names the
  modules, -lquirc, the system libraries (linux -ldl -lm -lpthread -lrt;
  Windows -lcomctl32 -lgdi32 -lole32 -lsetupapi -lws2_32 -lpthread;
  macOS none) and -lc++; Requires libpng libjpeg libtiff-4 libwebp
  libwebpmux libwebpdemux libopenjp2 zlib, so the codecs are the zig-*
  packages, never OpenCV's copies (OPENCV-D4); Cflags
  -I${includedir}/opencv4. No CMake config (OPENCV-D11).
- opencv finds the cascades at `pkg-config --variable=prefix
  opencv4`/share/opencv4 on macOS; on Windows its Makevars.win copies
  that directory into the package. On linux opencv's configure passes
  the prefix as -D_DATA_PREFIX and the package stringizes it; under
  r-zig's -std=gnu++17 `linux` in x86_64-linux-gnu and aarch64-linux-gnu
  is a predefined macro, so the path becomes x86_64-1-gnu and ocv_face()
  and ocv_facemask() fail unless the consumer compiles opencv with
  -Ulinux or copies share/opencv4 into the package (OPENCV-F17, D18; the
  sub-prefix name cannot change; section 6).
- Left out: no GUI backend, imshow, namedWindow and waitKey throw
  (OPENCV-D6); videoio has its image-sequence and MJPEG backends and
  V4L2 on linux only, no FFmpeg, GStreamer, DirectShow, Media Foundation
  or AVFoundation; dnn without protobuf, no Caffe, ONNX or TensorFlow
  importer (OPENCV-D5); WeChatQRCode without model files only; no
  BoostDesc or VGG descriptors (OPENCV-D3); no OpenCL, CUDA, IPP, TBB or
  OpenMP, parallel_for on pthreads (linux, Windows) or GCD (macOS)
  (OPENCV-D7); no iconv, so wechat_qrcode does not convert non-UTF-8
  payloads (OPENCV-D12); no runtime plugins; the macOS CGImage/NSImage
  conversions are declared in opencv2/imgcodecs/macosx.h but not defined
  (patch 0001).
- x86_64 needs only SSE2; SSE4.1 to AVX-512 kernels are chosen at run
  time (OPENCV-D8). No install prefix or build path is compiled in:
  utils::findDataFile has no install prefix, getBuildInformation() shows
  <host>, <build>, <src> (OPENCV-D9). Consumers compiling for win-arm64
  with clang include the patched cv_cpu_dispatch.h and flann/dist.h
  (OPENCV-D10). run_exports x.x (OPENCV-D16). Licence Apache-2.0 with the
  notices of the bundled and contributed code in licenses/opencv/; its
  about.license names every licence (OPENCV-D20).

### Slice 12 version changes (slice12 D355-D424)

About 40 libraries left Rtools45 build 6768's versions (DESIGN.md D9)
for security releases (user 2026-12-24); variants.yaml and each
recipe's header name the CVE and advisory ids. A new version starts at
build 0, so a consumer pin on a build number (`build-number = ">=6"`)
keeps the old version; pin the version instead (r-zig-pixi's
zig-libcurl, zig-libpq, zig-netcdf, zig-hdf5 and
zig-mariadb-connector-c pins; slice12 D407). Dependents whose
run_exports pin excluded a new version are rebuilt with their version
kept (zig-arrow 5, zig-cairo 5, zig-cmake 3, zig-grpc 1, zig-hdf4 4,
zig-imagemagick 2, zig-libraw 1, zig-libssh2 4, zig-pango 3,
zig-protobuf 5, zig-re2 4, zig-udunits2 4; zig-librsvg moves to
2.63.5 instead, S12-F7); until those
builds are published, an env that holds an old one keeps the old
library (zig-zlib 1.3.1 next to a build that pins `<1.4`). r-zig-base
4.6.2 build 19 pins zig-freetype `<2.15`, zig-harfbuzz `<13` and
zig-fontconfig `<2.18`, so its envs keep those three until an r-zig
rebuild. Other builds of this slice keep their version and change no
interface: zig-aom 2 and zig-x265 1 (win-64 nasm objects without a time
stamp, through zig-toolchain 0.4.0 build 6; S12-F10), zig-libheif 1
(S12-F6, below), zig-nlopt 4 (no `share/man`, S12-F4), zig-openblas 2
(above), and zig-icu 4,
zig-libiconv 3, zig-libidn2 5, zig-libunistring 4, zig-oniguruma 4,
zig-poppler-data 5 (ASCII test sources, S12-F11). What a consumer sees:

- zig-zlib 1.4 (D355, D356): `-lz` and zlib.pc as before (Version 1.4,
  `libdir=${exec_prefix}/lib`, a License line); `z_off_t` stays `long`
  on Windows as in 1.3.1 (1.3.2 made it `long long`, why 1.4 and not
  1.3.2). zconf.h defines `HAVE_UNISTD_H` and `HAVE_STDARG_H` to 1 (a
  consumer's own other value gives a redefinition warning); on Windows
  `-D_FILE_OFFSET_BITS=64` maps the gz* calls to the gz*64 ones, which
  libz.a has. No CMake package: 1.4's `lib/cmake/zlib/ZLIBConfig.cmake`
  is removed (with the static library alone it reports ZLIB not found
  unless COMPONENTS static is asked for); CMake consumers use CMake's
  FindZLIB or zlib.pc, as with 1.3.1, which installed none. Upstream
  1.4: deflateReset() also resets the gzip header; a raw deflate stream
  that ends exactly at the buffer end returns Z_STREAM_END.
- zig-zstd 1.6.0 (D357-D359): no decoder for legacy (pre-v0.8) frames
  (ZSTD_LEGACY_SUPPORT off, 1.6.0's default; 1.5.7 had it); the
  experimental ZSTD_copyCCtx/ZSTD_copyDCtx (static-linking-only API)
  are gone. `lib/cmake/zstd/` exports `zstd::libzstd_static` from
  zstdTargets_static.cmake and zstdTargets_static-release.cmake (1.5.7:
  zstdTargets-release.cmake); libzstd.pc as before but Version and a
  License line. The source moved to github.com/meta/zstd (D358).
- zig-xz 5.8.5, zig-brotli 1.2.1, zig-nghttp2 1.68.1, zig-libpng 1.6.59,
  zig-libtiff 4.7.2, zig-lcms2 2.20, zig-libdeflate 1.27 (the same
  compressed output), zig-libssh 0.11.5 (with the kex.c patch, S12-F8),
  zig-libgit2 1.9.8, zig-abseil 20250127.2
  (the same LTS and inline namespace `lts_20250127`; its run_exports pin
  the patch level, hence the zig-protobuf, zig-re2 and zig-grpc
  rebuilds, D392), zig-simdjson 4.6.11 and zig-uriparser 1.0.3 (zig-arrow
  5 carries simdjson's header-inline fixes): fixes only, the same
  interface.
- zig-openssl 3.6.5 (D363): the last 3.6 release; 3.6 is out of upstream
  support, and 11 Low CVEs fixed only in 3.5.10, 4.0.4 and 4.1.1 stay
  open (a 3.5 LTS or 4.x move is a later decision).
- zig-libcurl 8.24.0 (D365-D367): no NTLM, no SMB/SMBS and no TLS-SRP
  (removed upstream); with OpenSSL (linux, macOS) a server certificate
  without subjectAltName fails (no common-name fallback). Windows
  libcurl.pc: no `-ladvapi32`, still no `-liphlpapi` (section 2 above;
  patch 0002's run-time path is linked and import-checked, not yet run
  on Windows). Built against zig-libpsl 0.23.3 (D417: domains with a
  leading dot handled, the libpsl side of curl's CVE-2026-8924; no API
  change).
- zig-libpq 16.16 (D370): `PQlibVersion()` 160016, pg_config VERSION
  `PostgreSQL 16.16`. zig-hiredis 1.3.1 (D371): hiredis.pc and
  hiredis.h still say 1.3.0.
- zig-expat 2.11.0 (D372): the CMake config is in
  `lib/cmake/expat-2.11.0/`; a path naming expat-2.7.3 changes.
- zig-pcre2 10.50 (D373): the archives give the public symbols hidden
  visibility (ChangeLog 10.50 item 18; readelf on linux-64:
  pcre2_compile_8 and pcre2_match_8 GLOBAL HIDDEN, 10.47 GLOBAL
  DEFAULT). Static links resolve them as before; a shared object that
  links the archives no longer exports `pcre2_*`.
- zig-jq 1.8.2 (D374): some filters give other results (binding
  precedence, `indices/1` on code points, `tonumber/0`, `ltrimstr/1`,
  `limit/2`), `pow10` is gone; licence MIT AND ICU AND BSD-2-Clause.
- zig-libarchive 3.8.12 (D375): on Windows MD5 and SHA through CNG,
  RIPEMD-160 through OpenSSL (same results).
- zig-sqlite 3.54.1 (D376): the Rtools option set is kept; `PRAGMA
  compile_options` adds 3.54's default `MAX_SCHEMA=10000000`. Upstream
  3.54: Windows Vista or later (SRW locks), the authorizer is called for
  DEFAULT-clause functions, ALTER TABLE refuses ROWID/OID column names.
  SQLite fixes only its newest release, so the next security fix needs
  3.55 or later.
- zig-freetype 2.15.0 (D379, D388): three source urls with one sha256
  (savannah's redirector, download-mirror.savannah.gnu.org,
  SourceForge; S12-F11); HVF off. Upstream 2.15: the anti-aliased
  rasterizer takes heap memory for large glyphs, TrueType v40 ClearType
  changes.
- zig-fribidi 1.0.18 (D381, D382): Unicode 18.0.0 tables (1.0.16:
  16.0); output differs for unusual bidi input (UAX #9 X5a-X5c, BD16).
- zig-harfbuzz 15.2.0 (D383): only harfbuzz and harfbuzz-subset, as
  before; 15.x's raster, vector and gpu libraries (on by default
  upstream) and the WebAssembly shaper are not built. Two more headers;
  harfbuzz-subset.pc adds `-pthread` on linux and macOS; release builds
  define NDEBUG (no assert()); the ABI stays backward compatible.
- zig-glib 2.90.3 (D384, D385): the 2.x ABI; G_INTL_STATIC_COMPILATION
  left glibconfig.h (section "Run-time behaviour on linux and macOS").
- zig-netcdf 4.10.1 (D389, D395): netcdf_meta.h no longer defines
  `NC_HAS_NC4` (`#if NC_HAS_NC4` gives 0; `NC_HAS_HDF5` is the test);
  `NC_HAS_PAR_FILTERS` is 1 on every OS (4.9.2: 0); new headers
  netcdf_proplist.h and netcdf_vutils.h; an HDF5 attribute name longer
  than NC_MAX_NAME gives NC_EMAXNAME and an over-long object name fails
  nc_open (patch 0001, CVE-2026-86095, not in a release yet); no install
  prefix in the default plugin search path (patch 0002). run_exports
  `4.10.*`.
- zig-libaec 1.1.8 (D390): the same archives (libaec.a, libsz.a) and
  `.pc` files; the `aec_*` and `SZ_*` symbols are hidden (upstream's
  CMAKE_C_VISIBILITY_PRESET hidden; 1.0.6: default visibility), so a
  shared object that links libsz.a no longer exports them.
- zig-hdf5 1.12.3 (D402-D407): the same files, `.pc` files and link
  flags; h5cc reports 1.12.3. `H5_NO_ALIGNMENT_RESTRICTIONS` is
  undefined (conversions through aligned copies); in H5pubconf.h
  `H5_HAVE_FLOAT128` is undefined and `H5_SIZEOF___FLOAT128`,
  `H5_SIZEOF__QUAD`, `H5_PAC_C_MAX_REAL_PRECISION` are empty (an `#if`
  on them does not compile); on Windows error messages go through HDF5's
  own HDvasprintf. 1.12.3 is the last 1.12 release (the 1_12 API hdf5r
  wants); HDF5 CVEs fixed only in 1.14 or 2.x stay open.
- zig-libxml2 2.15.4 (D396-D400): no lzma (`.xz` XML is not read); no
  HTTP client (xmlReadFile and the like fail on `http://` URLs); gzip
  input only with XML_PARSE_UNZIP (a plain xmlReadFile no longer
  decompresses); Schematron off; the xmlunicode.h functions are gone,
  many struct members and functions deprecated. libxml-2.0.pc Requires
  zlib iconv; on Windows the closure is `-lxml2 -liconv -lbcrypt`
  (2.12.10: `-lws2_32`). run_exports `x.x` (`>=2.15.4,<2.16`; 2.14
  changed the soname and removed symbols), so every dependent is
  rebuilt; an env must not mix a 2.12-built dependent with 2.15.
- zig-libxslt 1.1.45 (D401): needs zig-libxml2 2.15.1 or later; new
  header libxslt/transformInternals.h.
- zig-poppler 26.12.0 (D408-D411): the poppler-cpp API as 26.01 but
  for typedef-to-using changes (libpoppler-cpp 3.1.0); goo/GooLikely.h
  removed, Ref.h added; brotli streams and HarfBuzz font subsetting
  (new in 26.x) off, so poppler.pc's Requires are unchanged.
  run_exports `26.12.*`: zig-gdal 3.13.4 is built against it (above).
- zig-proj 9.9.1 (D412, D413): proj.db holds EPSG v13.108, so CRS
  lookups and the axis order of derived projected CRS may change; new
  header projapps_lib.h; proj.pc says `-lproj` on Windows too
  (PROJ_OUTPUT_NAME=proj; 9.9.1's default there is proj_9).
- zig-geos 3.15.1 (D414; 3.14.2 adds a virtual method inside the
  3.14.* range): buffer of Inf or NaN coordinates gives POLYGON EMPTY;
  the distance to an empty geometry is Inf; overlay returns a merged
  LineString instead of a contiguous MultiLineString and no longer
  rotates rings; 23 new headers; `GEOS::geos` in geos-targets.cmake
  carries `-fopenmp-simd` and `-DHAVE_OPEN_SIMD`.
- zig-fontconfig 2.18.4 (D416): cache format 12 (section "Run-time
  behaviour on linux and macOS"); the fallback config as before.
- zig-mariadb-connector-c 3.4.12 (D418-D423): a TLS connection verifies
  the server certificate by default (DEFAULT_SSL_VERIFY_SERVER_CERT, as
  upstream 3.4 and conda-forge; 3.2.7 did not):
  `MARIADB_TLS_DISABLE_PEER_VERIFICATION` in the environment or
  `MYSQL_OPT_SSL_VERIFY_SERVER_CERT` set to 0 turns it off. The zlib
  compression plugin is built in; from build 1 (slice13 D439) the parsec
  authentication plugin is not (its source is GPL-2.0-only), so a parsec
  account cannot log in;
  mysql/plugin_auth_common.h is no longer installed (upstream);
  mysql/client_plugin.h compiles outside the source tree (patch 0002).
- zig-libheif 1 (S12-F6): libheif-config.cmake names the codec archives
  through `${_IMPORT_PREFIX}` (build 0: the build's host prefix), and
  `LIBHEIF_PLUGIN_DIRECTORY` is empty (plugin loading is off).

## 3. pkg-config files

Written by `zig-toolchain close-pc` (toolchain/src/closepc.zig):

- Relocatable: `prefix=${pcfiledir}/../..`, no absolute path.
- Closed: `Libs.private`, `Cflags.private` and `Requires.private` are
  merged into the public fields, so a consumer never passes `--static`.
  The Windows system libraries an archive needs are in `Libs` (from
  upstream's `.pc`, from the recipe, or appended by `close-pc --libs`).
- One C++ runtime name: `-lc++` (never `-lstdc++`).
- `Requires:` names only zig-libs modules; static defines such as
  `-DXML_STATIC` are in `Cflags`. abseil has one `absl_<component>.pc`
  per module.

## 4. ABI and toolchain

- MinGW-w64 targets (`*-windows-gnu`), zig's clang and libc++
  (`std::__1`); never MSVC, never libstdc++. A consumer that links them
  compiles its own C++ with libc++ (r-zig-pixi does on Windows,
  CXX-STDLIB.md there).
- linux and macOS (slice7): zig's `<arch>-linux-gnu.2.17` and
  `<arch>-macos.13.0` (r-zig's floors, D171): no glibc symbol newer
  than 2.17, no Mach-O load command above macOS 13.0. C++ is zig's
  libc++ on these too (D170; libc++ is r-zig's linux C++ runtime from
  build 16, with libstdc++ as the opt-in `R_ZIG_ENV_LIBS=1`, section 6).
  Every linux object is position-independent (`-fPIC`, D176), so the
  archives link into R packages' shared objects; macOS archives are in
  the BSD format with a `__.SYMDEF` table.
- `-mcpu=baseline`, no `-march=native` (toolchain/src/flags.zig). One
  exception: zig-arrow on x86_64 (win-64, linux-64, osx-64) compiles
  with Arrow's default ARROW_SIMD_LEVEL SSE4_2 (`-msse4.2`; MinGW also
  `-mxsave`), as CRAN's libarrow does, so it needs an SSE4.2 CPU; its
  AVX2/AVX-512 kernels are chosen at run time (slice4 D144). Code that
  includes thrift's protocol headers (zig-thrift) needs Boost headers of
  its own (zig-boost from slice 13, QUANTLIB-D1); arrow's and parquet's installed headers do not include thrift
  (slice4 S4-F1). No dllexport directive, checked by pkgtest
  `--no-dllexport` in every library recipe's test but zig-zlib's (m0),
  zig-sqlite's, zig-expat's and zig-openssl's (slice 1),
  zig-libgifski's and zig-librsvg's (Rust) and zig-poppler-data's (data
  only).
- setjmp on win-64 (register M-3, slice9 D283): an archive object that
  calls `setjmp` (zig-libpng, zig-imagemagick, ...) calls through
  `__imp__setjmp` when upstream zig compiled it. A link of such archives
  by raw conda-forge zig on x86_64-windows-gnu fails with a duplicate
  `__intrinsic_setjmp`: conda-forge's zig patches MinGW's setjmp.h and
  links its own libmingw32 definition, and the import pulls the CRT's
  too. The fix is zig-toolchain-core's setjmp shim object
  (`src/shim/setjmp.zig`, two declarations, safe with either zig): the
  zig-toolchain wrappers and rzig add it to every x86_64 Windows link,
  and pkgtest2's smoke links do too. A consumer that links with raw
  conda-forge zig adds the object itself (`zig build-obj -target
  x86_64-windows-gnu setjmp.zig`). aarch64 Windows needs nothing.
- Built and published with upstream zig 0.17.1, the ziglang.org archive,
  sha256 pinned (slice8 D242, D250; each package's
  `provenance/zig-<pkg>.txt` names it); every recipe also builds with
  conda-forge's zig (exact pin in variants.yaml) in the gated
  `conda-forge-zig` leg, which never publishes.

## 5. Versions, run_exports, build numbers

- Upstream versions live only in variants.yaml.
- Every library has `run_exports: weak: pin_subpackage(<name>,
  upper_bound=...)`: "x.x" by default (71 recipes; zig-libxml2 from
  2.15.4, slice12 D397; from slice 13 zig-boost, zig-quantlib,
  zig-flint, zig-suitesparse, zig-opencv and the five COIN-OR recipes),
  "x" where upstream keeps its ABI within a major version (42, among
  them zig-libcurl, zig-glib, zig-libffi, slice7 D189; from slice 13
  zig-jags, zig-msmpi, zig-mpich, zig-raptor2, zig-redland,
  zig-opencl-icd-loader, zig-libapparmor, zig-lame, zig-libogg,
  zig-libvorbis and zig-ffmpeg), "x.x.x" for zig-bzip2, zig-re2 and
  zig-rasqal (slice13 REDLAND-D10) (count of `upper_bound` in
  recipes/*/recipe.yaml, 2027-01-01: 71, 42 and 3 of 120 recipes).
  zig-cmake, zig-poppler-data,
  zig-font-ttf-liberation and zig-toolchain have no run_exports. Host
  dependencies are zig-* packages only.
- Build string `zig_<hash>_<number>`. The hash covers the variant keys
  that recipe uses (zig, zig_toolchain, its version key, the build tools
  it pins) and the target platform, not the recipe text or build.sh. A
  consumer may pin `zig_*` or a build number.
- A new upstream version starts at build number 0 (slice12 D407).
  A package's build number is bumped on any change to its recipe, its
  test files or the zig pin; a dependency's new version does not
  rebuild its dependents (slice2 D129), unless it leaves the range a
  dependent's run_exports pin allows: the dependent is then rebuilt at a
  new build number, so that an env can hold it with the new version
  (slice12: zig-zlib 1.4's dependents, D355; zig-abseil 20250127.2's,
  D392; section "Slice 12 version changes"); one number per package across
  subdirs (CONVENTIONS.md; R15; `zig-toolchain check-alignment` in
  build.yml's alignment job and in `pixi run prepush`, against
  universe). The publish job fails when a published file's
  `info/recipe` files or test files differ from the new build
  without a bump (m5/PLAN.md D96); a `toolchain/` change is caught by the
  `zig_toolchain` bump instead (D100), unless rebuilt packages show the
  same payload as the published ones, when only zig-toolchain's build
  number is bumped (slice8 D266, slice10 D307: zig-toolchain-core v0.5.1
  as 0.4.0 _1).

## 6. What r-zig-pixi does with them (consumer side)

Owned by r-zig-pixi; listed so the producer knows what a change can
break. Through build 15 Windows only; unix from build 16 (below, last
part of this section).

The first r-zig build that carries this section is 12, published on
universe 2026-11-24 (4.6.2; win-64 r-zig-slim `hb04b5bb_12`, win-arm64
`he73fba8_12`; r-zig-pixi release run 45381914199). Build 11 predates it
and never looks in zig-libs (slice2/PLAN.md S2-F13). Consumers pin
`r-zig-slim = { version = "==4.6.2", build = "*_12" }` or later, with
universe listed before conda-forge. That is the floor for zig-libs at
all; protolite's protoc through Rcmd_environ, and Rhtslib and Rsamtools
without the Rtools45 tree, need `*_14`. Build 13 (2026-11-26) adds
`LOCAL_SOFT`. Build 14 (2026-11-30, r-zig-pixi PR #60; win-64 r-zig-slim
`hb04b5bb_14`, r-zig-toolchain `h16768e2_14`; win-arm64 `he73fba8_14`,
`hb041489_14`) adds zig-libs' `bin/` to R CMD's PATH, retires the Rtools45 tree,
and drops Rtools' curl link list where zig-libs does not have it (below).
Build 15 (2026-12-07, r-zig-pixi run 47829411011; win-64 r-zig-slim
`hb04b5bb_15`, r-zig-toolchain `h36bc318_15`; win-arm64 `he73fba8_15`,
`h53de3ed_15`) carries r-zig's SEC-1 fix; build 14 leaves universe.
Build 17 (2026-12-12, r-zig-pixi run 48990738855; win-64 r-zig-slim
`hb04b5bb_17`, r-zig-toolchain `h1dde4a1_17`; win-arm64 `he73fba8_17`,
`h148761a_17`) adds zig-toolchain-core's setjmp shim to rzig's x86_64
Windows links (register M-3), which zig-* archives built with upstream
zig need (slice8 D250). This repo's r-consumer pinned `*_17` (slice8
D251) and pins `*_18` since 2026-12-17, when r-zig deleted builds 15 to
17 from universe (slice10 D289). Builds 18 and 19 are the only r-zig
builds on universe (build 19 since 2026-12-21, on all six subdirs).
r-consumer is report-only from slice12 on (slice12 D434): r-zig's run
dependencies carry this repo's x.x run_exports (zig-zlib <1.4, zig-zstd
<1.6, zig-harfbuzz <13) and its own zig-pcre2 10.47.* pin, so builds 18
to 20 do not solve with slice12's libraries. Build 21, built against
slice12's libraries, is on universe since 2027-01-01 on all six subdirs
(r-zig-pixi run 53206280684; win-64 r-zig-slim `h9e39041_21`, win-arm64
`ha736683_21`): r-consumer pins `*_21` and is required again (slice13
D452).

- rzig (`zigbuild/tools/rzig/environment.zig`), environment order: R's
  own env's `zig-libs/<triple>` (when it exists), R's env, the
  toolchain's `openmp/` (when R's env has libomp), then `R_ZIG_EXTRA_ENV`'s
  zig-libs and that env. Builds 12 and 13 searched the Rtools45 fallback
  tree (`R_ZIG_FALLBACK_SOFT`, win-arm64 only) last; build 14 retired
  it, so on both Windows arches every non-system library comes from
  zig-libs or a conda env. Headers as
  `-idirafter <dir>/include`, libraries as `-L<dir>/lib`, after the
  package's own arguments. Per `-L` directory in command-line order (the
  package's own first, then the environments'), rzig names
  `lib<n>.dll.a` or `lib<n>.lib` itself and leaves `<n>.dll`, `<n>.lib`
  and `lib<n>.a` to zig's search (windows.zig). So `-lz`, `-lssl`,
  `-lexpat`, `-lsqlite3` bind zig-libs' archives for every package of
  that env that does not bring its own copy. zig-libs never provides
  OpenMP.
- R's `etc/Rcmd_environ` (r-zig-pixi build.zig `rcmdEnviron`):
  `R_ZIG_LIBS=${R_HOME}/../../zig-libs/<triple>`; its `lib/pkgconfig`
  first on `PKG_CONFIG_PATH`, and in the default `PKG_CONFIG_LIBDIR`;
  `R_TOOLS_SOFT` defaults to it (sf, terra, gdalraster copy
  `$(R_TOOLS_SOFT)/share/gdal` and `share/proj`). `LOCAL_SOFT` defaults to it
  (build 13). `${R_ZIG_LIBS}/bin` is on PATH after the build tools
  (build 14), for zig-protobuf's `protoc`, which protolite runs by name.
  Rcmd_environ sets it, so it is on R CMD's PATH only (INSTALL, build),
  not in an R session's own processes.
- Rtools' curl link list (rzig `windows.zig`, `rtools_curl`; build 14):
  packages that copy Rtools45's libcurl link list (Rhtslib's
  Makevars.win and its `pkgconfig()`, used by Rsamtools) name
  `-lidn2 -lunistring -lssh2 -lgcrypt -lgpg-error`, and `-lnghttp2
  -lpsl` when their archives exist. rzig may drop exactly seven names:
  nghttp2, idn2, unistring, ssh2, gcrypt, gpg-error, psl, and only
  when no `-L` directory has the archive and zig does not serve it. It
  never drops any other `-l`, even an unresolved one. With zig-libcurl
  build 2 and its dependencies installed, only `-lgcrypt` and
  `-lgpg-error` are dropped; the others bind zig-libs' archives. With
  zig-libgcrypt and zig-libgpg-error (slice 8, section 2) installed
  too, those two bind their archives as well.
- `etc/r-zig.cmake`: zig-libs on `CMAKE_PREFIX_PATH`, before the
  prefixes PATH gives.
- The stress suite (`stress/`): the stress env lists the zig-* packages
  on every OS since r-zig-pixi's wave 19 (`stress/zig-libs.sh` writes
  them from what universe publishes; on Windows the env has no
  conda-forge library, on linux and macOS none since build 19);
  `packages.tsv` rows name them as `zig-<lib>` sysdeps (sf, terra,
  gdalraster, lwgeom, protolite, RProtoBuf, ...), or `zig-<lib>@windows`
  where only Windows takes the library from zig-libs (s2's zig-abseil);
  the report's zig-libs column shows each zig-* sysdep's installed
  version and build (conda-meta), then the `-l` names that resolved
  into zig-libs (rzig trace; builds 12 and 13 also listed the fallback
  tree's).

Producer obligations that follow: the `.pc` module names and `-l` names
stay the upstream ones; `share/gdal` and `share/proj` stay; every archive
a `.pc` names is in `lib/`, except zig-jags's Windows libjags-5.a and
libjrmath-0.a under JAGS/<r_arch>/bin (slice13 JAGS-D6): jags.pc names
them with its own -L, rjags' Makevars.win links them through
`-L${JAGS_ROOT}/${R_ARCH}/bin`, and rzig searches a package's -L
directories in order and never drops `-ljags-5`; `protoc.exe` stays in
`bin/`. Two more,
since build 14 has no Rtools tree to fall back on:
(a) `libidn2`, `libunistring`, `libssh2`, `libnghttp2` and `libpsl` keep
their names: rzig drops a missing one, and the link then fails on
libcurl's undefined symbols;
(b) `libregex.a` (with `libgnurx.a` and `regex.h`, slice3 D131) keeps
its name: Rhtslib names `-lregex`, rzig never drops it, and a missing
archive is a link error (lld: unable to find library -lregex).

What slice 13's packages need from the consumer side (slice13 S13-F8;
r-zig build 21 against the unreleased builds in libs-next):
- rjags, runjags, R2jags on Windows: JAGS_ROOT (R CMD INSTALL) and
  JAGS_HOME (R sessions) set to `<envdir>/zig-libs/<triple>/JAGS`; r-zig
  build 22 sets both (section "zig-jags", JAGS-F18).
- Rmpi and npRmpi: MPI_ROOT=`<envdir>/zig-libs/<triple>` and
  RMPI_TYPE=MPICH2 (RMPI_TYPE alone writes an empty -I; MPI-F24);
  pbdMPI: MPI_INCLUDE, MPI_LIB_PATH, MPI_TYPE=MPICH2 (section "zig-msmpi
  and zig-mpich"). Rhpc configures through zig-mpich's `mpicc -show` and
  then stops at zig cc copying a static library into an object when -l
  is on a compile line, an r-zig core item (MPI-F24).
- The `linux` macro: under GNU modes (r-zig's -std=gnu++17, gnu C) clang
  predefines `linux` as 1, so a package that stringizes a path holding
  `<arch>-linux-gnu` through cpp gets `<arch>-1-gnu`: rjags' flags.c
  (pkg.compile.flags(), so runjags and other module packages do not
  compile on linux; JAGS-F7) and CRAN opencv's -D_DATA_PREFIX (ocv_face()
  and ocv_facemask() do not find share/opencv4; OPENCV-F17). The
  sub-prefix name is fixed (section 2); the fix is per package in r-zig
  (-Ulinux for those packages, or opencv's share/opencv4 copied into
  the package; OPENCV-D18).
- Programs an R session runs: runjags' jags (JAGS-D4) and MPICH's
  mpiexec for a singleton MPI_Comm_spawn (MPI-F9) are found on PATH, so
  `<envdir>/zig-libs/<triple>/bin` must be on the R session's PATH on
  linux and macOS, not only on R CMD's.
- OpenCL on Windows: a link with -lOpenCL needs -lcfgmgr32 -lole32
  (OpenCL.pc has them); CRAN OpenCL's and GeneralizedUmatrixGPU's
  configure.win cannot pass them (SMALL-D15, SMALL-F14), an rzig rule or
  a package change.

- zig-font-ttf-liberation (from r-zig build 16, 2026-12-07; slice6
  S6-F3; r-zig B16-D39 to D44, D47): on every OS, R's own graphics
  devices use the bundled Liberation fonts for sans, serif and mono
  unless `R_ZIG_SYSTEM_FONTS=true`. On Windows R loads
  `<prefix>\fonts\liberation\*.ttf` privately
  (`AddFontResourceExW(..., FR_PRIVATE)`, from `R_HOME\..\..\..`) and
  sets the `windowsFonts()` defaults; on unix its fonts.conf scans the
  fonts and includes the alias file. R packages that use fontconfig
  (Cairo, unigd, systemfonts) keep their own fonts (r-zig B16-D42).

### Unix (linux, macOS), from r-zig build 16 (T9)

Text from r-zig-pixi-ed (2026-12-06). Its user confirmed the switch,
its name and -lc++ on C links, and removed R_ZIG_SYSTEM_LIBS
(r-zig-pixi ENV-1, 2026-12-14).
- Location: `<env>/zig-libs/<triple>` (x86_64-linux-gnu,
  aarch64-linux-gnu, x86_64-macos, aarch64-macos). rzig searches it right
  before that env's own include and lib directories, as plain `-I`/`-L`
  (never `-idirafter` on unix), never as an rpath.
- R CMD: `etc/Rcmd_environ` sets `R_ZIG_LIBS=${R_HOME}/../../zig-libs/<triple>`,
  puts its `lib/pkgconfig` first on `PKG_CONFIG_PATH` and its `bin`
  after PATH, each only when the directory exists; plain R sessions are
  untouched. `etc/r-zig.cmake` adds zig-libs to `CMAKE_PREFIX_PATH`.
- Links: on linux the symbols of zig-libs archives stay local to each
  package (a version script). On linux and macOS rzig adds zig-libs'
  `lib/libiconv.a` by path, last, when the link mentions iconv (D190).
- C++ on linux: zig's libc++, statically, so zig-* C++ libraries must be
  libc++ builds. A C shared link holding C++ objects gets `-lc++`; a link
  using the C++ API of a libstdc++-built library outside zig-libs gets a
  warning; libc++ packages carry a marker symbol (`R_zig_cxx_stdlib`) and
  R warns when both runtimes are loaded in one session.
- Switch `R_ZIG_ENV_LIBS=1` (unix). On linux it builds as through
  build 15 (no zig-libs, no iconv archive, C++ with libstdc++): the
  opt-in for packages that need a libstdc++-built library zig-* does
  not provide (magick, V8; sf with conda-forge's GDAL). On macOS it
  only puts the env's libraries before zig-libs. Otherwise libc++ is
  rzig's only linux C++ runtime (no build option). From r-zig build
  18 `R_ZIG_SYSTEM_LIBS` is gone (rzig warns when it is set).
- R itself: from r-zig build 17 on unix (wave 17, "one R") and build
  18 on Windows (wave 18), build.zig links libs' static zig-* archives
  by path into libR, internet, grDevices, utils and the cairo module
  (unix cairo.so, Windows winCairo.dll; on Windows also Riconv.dll from
  zig-libiconv). Their licences go to the packages'
  info/licenses/zig-libs. Build 19's host set is zig-zlib, zig-bzip2,
  zig-xz, zig-zstd, zig-pcre2 10.47, zig-libiconv, zig-libcurl, zig-icu
  78.3, zig-libdeflate, zig-libpng, zig-libjpeg, zig-libtiff, zig-cairo,
  zig-pango, zig-harfbuzz, zig-fontconfig, zig-freetype, zig-glib, plus
  zig-libxml2 and zig-libuv for packages. readline: builds 17 and 18
  had no readline (the published R is the slim variant); from build 19
  (merged 2026-12-19, r-zig PR #88; on universe since 2026-12-21) unix links
  zig-readline and zig-ncurses statically into libR. (Text from r-zig-pixi,
  2026-12-19, checked against r-zig's recipe at builds 16 to 19:
  1de5d01, be37986, b70fdcf, e5753e9.)

## 7. Testing responsibilities

- libs-zig-pixi verifies a build before it is published: recipe tests
  (`tests/pkgtest2.zig`; zig-libgnurx `tests/pkgtest.zig`; zig-onetbb
  and zig-openblas also `tests/<name>-shared.zig` for their shared
  library) on each subdir's own runner (Windows x86_64 and arm64, linux
  x86_64 and aarch64, macOS x86_64 and arm64), and
  (from slice 2 on, DESIGN.md 9.1 item 4) R packages built from source
  against the new packages with r-zig from universe: the `r-consumer`
  job (build.yml; slice2/PLAN.md D113), `tests/r/install.R` then
  `tests/r/smoke.R` (sf, terra, gdalraster, s2, gmp, Rmpfr, igraph,
  nloptr, units, gsl, RPostgres, png, jpeg, tiff, webp, systemfonts,
  textshaping, ragg, xml2, hdf5r, ncdf4, RNetCDF, protolite, RProtoBuf,
  arrow, sodium, jqr, xslt, fftwtools, fftw, clustermq, rzmq, archive,
  RMariaDB, RMySQL, Cairo, unigd, pdftools, RQuantLib and impARI (slice13
  QUANTLIB-D19), on win-64 and win-arm64;
  RPostgres' queries against a throwaway PostgreSQL server on win-64),
  with r-zig-slim and r-zig-toolchain pinned to build 18 (slice2 D116,
  slice3 D133, D134, slice10 D289). The publish job needs it and the
  `alignment` job (`zig-toolchain check-alignment` against universe);
  a failure of either fails the run.
- r-zig-pixi verifies the published builds in its stress suite after it
  updates its lock, and reports anything that breaks this contract to
  libs-zig-pixi.

## 8. Changing the contract

1. The producer records the change and its reason in its branch
   PLAN.md, updates this file in the same PR, and bumps build numbers as
   section 5 requires.
2. After the publish, the branch PLAN.md's last section is a handover:
   package names, subdirs, build strings, contract changes, and what the
   consumer has to do (pixi.toml, lock, `packages.tsv`, rzig).
3. The consumer updates its side, runs its stress suite, and records the
   result in its own PLAN.md.
