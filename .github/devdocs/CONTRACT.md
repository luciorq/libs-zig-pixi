# The interface between libs-zig-pixi and its consumers

A record that holds across branches, like CONVENTIONS.md. It states what
libs-zig-pixi (the producer) promises to anyone who installs its zig-*
packages, and what r-zig-pixi (the first consumer, luciorq/r-zig-pixi)
does with them. Each repository changes its own side freely as long as
this file stays true; a change to the file is a contract change (see
"Changing the contract"). Lines cited as of libs-zig-pixi 6b249e7 and
r-zig-pixi 8e8bc72 (2026-11-23); the cited files are the authority when
they differ from this summary.

## 1. Channel and names

- Channel: prefix.dev `universe` (`https://prefix.dev/universe`), public,
  no login for downloads (m5/PLAN.md M5-F25). universe has no base
  relation, so a consumer lists it before conda-forge (DESIGN.md 2).
- Names: `zig-<upstream name>` (CONVENTIONS.md). Every library is built
  for all six subdirs except zig-libgnurx (win-64 and win-arm64 only;
  slice10 D304). By slice: first slice zig-zlib, zig-sqlite,
  zig-expat, zig-openssl, zig-abseil, zig-onetbb, zig-geos, zig-proj, zig-gdal; from slice 2
  batch 1 (slice2/PLAN.md) also zig-gmp (with gmpxx), zig-mpfr,
  zig-glpk; from batch 2 zig-nlopt, zig-udunits2; from batch 3 zig-gsl
  (libgsl.a and GSL's own CBLAS, libgslcblas.a); zig-libpq (libpq.a with
  libpgcommon.a and libpgport.a, LDAP and OpenSSL as Rtools45's); the
  text stack (D122): zig-libpng, zig-libjpeg (IJG 9f), zig-libwebp,
  zig-libtiff, zig-freetype, zig-fribidi, zig-harfbuzz, and the
  compression libraries zig-zstd, zig-xz, zig-libdeflate, zig-brotli,
  zig-bzip2; zig-libxml2 (libxml-2.0.pc, with zlib, lzma and iconv)
  and zig-libiconv (iconv.pc: the name Rtools45 ships) (D125); the data
  stack (D126 B, D127 C): zig-hdf5 1.12.1 (hdf5.pc, hdf5_hl.pc, szip),
  zig-netcdf 4.9.2 (netCDF-4, HDF4, DAP2/DAP4, szip, NCZarr file store),
  zig-libcurl 8.18.0 (Schannel, Windows' CA store), zig-hdf4 4.2.15
  (df.pc, mfhdf.pc), zig-libaec 1.0.6 (szip.pc, libaec.pc); from slice 3
  (slice3/PLAN.md) zig-libcurl's dependencies zig-libssh2 1.11.1,
  zig-nghttp2 1.68.0, zig-libidn2 2.3.8, zig-libunistring 1.4.1,
  zig-libpsl 0.21.5 (D130), zig-libgnurx 2.6.1 (regex.pc, D131) and
  zig-protobuf 29.5 (protobuf.pc, protobuf-lite.pc, utf8_range.pc, with
  protoc.exe; D132); from slice 4 (slice4/PLAN.md) zig-arrow 26.0.1
  (arrow.pc, parquet.pc, arrow-compute.pc, arrow-acero.pc,
  arrow-dataset.pc and lib/cmake/Arrow/ArrowOptions.cmake; its headers
  need C++20) on zig-lz4 1.10.0, zig-snappy 1.2.2, zig-re2 2024.07.02,
  zig-utf8proc 2.10.0, zig-thrift 0.24.0, zig-simdjson 4.6.4 and
  zig-uriparser 1.0.2 (D136); zig-libsodium 1.0.21, zig-fftw 3.3.10
  (fftw3, fftw3f, fftw3l), zig-hiredis 1.3.0 (with hiredis_ssl),
  zig-oniguruma 6.9.8, zig-jq 1.7.1 (libjq.pc and jq.pc), zig-libxslt
  1.1.43 (libxslt.pc, libexslt.pc), zig-pcre2 10.47, zig-libssh 0.11.3
  (OpenSSL) and zig-libgit2 1.9.2 (D138); from slice 5 (slice5/PLAN.md)
  zig-libzmq 4.3.5 (libzmq.pc, CURVE through libsodium, no IPC or DRAFT),
  zig-libarchive 3.8.5 (OpenSSL digests, CNG for zip AES),
  zig-mariadb-connector-c 3.2.7 (libmariadbclient.pc and libmariadb.pc,
  OpenSSL TLS, every client plugin built in), zig-mimalloc 3.4.1 (no
  malloc override; zig-arrow 26.0.1 build 1 uses it for its default
  memory pool, D150), zig-pixman 0.46.4, zig-fontconfig 2.17.1 (a
  compiled-in Windows fallback config: Windows and per-user font
  folders, no message when no fonts.conf exists, sans/sans-serif Arial,
  serif Times New Roman, mono/monospace Courier New, D152), zig-cairo
  1.18.6 (FreeType, fontconfig, Win32, DirectWrite, PNG, PDF, PS, SVG,
  script; cairo.pc carries -DCAIRO_WIN32_STATIC_BUILD, D149), zig-lcms2
  2.18, zig-openjpeg 2.5.4 (libopenjp2.pc, -DOPJ_STATIC), zig-poppler
  26.01.0 (poppler.pc and poppler-cpp.pc, Splash, Windows font lookup,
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
  zig-glib 2.88.4, zig-pango 1.58.3, zig-ncurses 6.6, zig-readline 8.3;
  later in slice 7 the recipes of slices 1 to 6 were ported to the six
  subdirs too (D204-D214). From slice 8 (slice8/PLAN.md) zig-libltdl 2.6.2 (libltdl.pc),
  the gpgme stack zig-libgpg-error 1.62, zig-libassuan 3.0.2,
  zig-libgcrypt 1.12.5 and zig-gpgme 2.3.1 (section 2), zig-libuv 1.53.0
  (libuv.pc, libuv-static.pc; D239). From slice 9 (slice9/PLAN.md)
  zig-imagemagick 6.9.13-63 Q16 (MagickCore, MagickWand, Magick++;
  section "zig-imagemagick") with zig-libde265 1.1.3, zig-x265 4.2,
  zig-aom 3.15.3, zig-libheif 1.23.7 and zig-libraw 0.22.3 (libraw.pc,
  libraw_r.pc). From slice 10 (slice10/PLAN.md) zig-cmake 4.4.5 (the
  cmake program, section 2; D287) and zig-openblas 0.3.34 (BLAS and CBLAS,
  DYNAMIC_ARCH, pthreads; openblas.pc, openblas_zig.pc and the one
  shared library, section "zig-openblas" below; D297-D303), all six
  subdirs. From slice 11 (slice11/PLAN.md) zig-c-ares 1.34.9
  (libcares.pc), zig-grpc 1.71.2 (grpc, grpc++, gpr and their _unsecure
  modules, grpc_cpp_plugin; section "zig-grpc" below; D327) and
  zig-lapack 0.3.34 (BLAS and LAPACK 3.12.0 under Rtools' names; section
  "zig-lapack" below; D328), all six subdirs.
  `zig-toolchain`
  (linux-64) is the build tool, not for consumers.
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
  nor an archive (zig-toolchain, noarch data) are not listed.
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
  tbb and tbbmalloc under `lib/shared/` (section "zig-onetbb"); build scripts remove `.exe` (except zig-protobuf's
  protoc and zig-cmake's cmake, below), `bin/` (except the config scripts
  and cmake, below) and GDAL's
  plugin directory, asserted in zig-gdal (all), zig-proj (`.exe`) and
  zig-openssl (`.exe`, `bin/`); `lib/pkgconfig/*.pc`;
  `lib/cmake/` where upstream installs one (abseil, expat, GEOS, oneTBB,
  protobuf; slice 4: lz4, snappy, re2, thrift, simdjson, uriparser, pcre2,
  arrow; not OpenSSL, PROJ, GDAL, libssh, libgit2, nor any slice-5
  library); `share/proj` (`proj.db`, `proj.ini` and
  PROJ's other resource files),
  `share/gdal` and `share/poppler` (zig-poppler-data's encoding files,
  which pdftools copies into itself at install time); `licenses/<pkg>/`;
  `provenance/zig-<pkg>.txt`: the zig that built the package (version,
  the zig binary's sha256, the ziglang.org archive and its sha256, the
  zig-toolchain and zig-toolchain-core versions; slice8 D250).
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
  Rhtslib does) link it (slice2/PLAN.md D128, S2-F35). Since build 2
  it has Rtools45's features (slice3/PLAN.md D130): SFTP/SCP through
  zig-libssh2 (on zig-openssl's libcrypto, not Rtools45's libgcrypt, so
  `-lgcrypt -lgpg-error` do not resolve), HTTP/2 through zig-nghttp2,
  IDN through zig-libidn2 (on zig-libunistring, zig-libiconv) and the
  public suffix list through zig-libpsl; TLS stays Schannel.
  `pkg-config --libs libcurl` gives the whole static closure.
- zig-protobuf ships `bin/protoc.exe` (native per arch; the one
  executable a consumer runs; the package also has protobuf's
  `protoc-gen-upb*.exe` plugins, slice3/PLAN.md D132) next to
  libprotobuf, libprotobuf-lite, libprotoc, libutf8_range,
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
  4.9.2`), `--prefix`, `--includedir`, `--libdir`, `--plugindir` (empty),
  `--has-<feature>` from the build's netcdf_meta.h (`--has-nc4` yes,
  `--has-dap` yes, no Fortran or C++). h5cc: `-showconfig` (`HDF5
  Version:`, `Installation point:`, the flags), `-show` (`-c` for the
  compile line), `-shlib` and `-noshlib` accepted (static either way),
  otherwise it runs `$CC` (`cc` when unset) with the flags. Consumers
  put `<envdir>/zig-libs/<triple>/bin` on PATH, as for protoc. Windows
  packages have no `bin/` (their R packages configure through Makevars).
  The same kind, from slice10 D316 (r-zig-pixi's compat rerun): zig-libpq
  build 6 `bin/pg_config` (RPostgreSQL): no option lists BINDIR,
  INCLUDEDIR, PKGINCLUDEDIR, LIBDIR, PKGLIBDIR, CC, CPPFLAGS, CFLAGS,
  LDFLAGS, LIBS, VERSION (`PostgreSQL 16.10`), each also as `--<name>`;
  `--libs` is what libpq needs besides `-lpq` (the closed libpq.pc's
  words: -lpgcommon -lpgport, OpenSSL, system libraries). RPostgreSQL
  itself links only `-L<libdir> -lpq`: under r-zig's R that is enough
  (its zig-cc completes the static closure; S10-F28), another builder
  adds `pg_config --libs` (R's LIBS). zig-mariadb-connector-c build 4 `bin/mariadb_config`
  and the same script as `bin/mysql_config` (RMariaDB, RMySQL):
  `--cflags` (-I include/mariadb, where mysql.h is), `--include`,
  `--libs`, `--libs_r` (the closure), `--libs_sys`, `--version`
  (mariadb_version.h's server version), `--cc_version` (3.2.7), `--port`,
  `--socket`, `--plugindir`, `--variable=`. zig-libcurl build 6
  `bin/curl-config` (RCurl): `--cflags` (with -DCURL_STATICLIB),
  `--libs` and `--static-libs` (the closure), `--version` (`libcurl
  8.18.0`), `--vernum`, `--checkfor`, `--features`, `--protocols`,
  `--ssl-backends` (upstream's curl-config of the same build),
  `--built-shared` (no), `--prefix`, `--ca` and `--configure` (empty),
  `--cc` (`cc`).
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
  covers every linked package's licence. Static (zig's libc++
  and the zig-* libraries linked in), so it loads system libraries only:
  linux libc, libm, libpthread, libdl and the loader, nothing newer than
  GLIBC_2.17; Windows system DLLs and the UCRT's api-ms-win-* sets;
  macOS /usr/lib/libSystem.B.dylib, minimum 13.0. file(DOWNLOAD) and
  file(UPLOAD) use zig-libcurl: OpenSSL on linux and macOS (CA:
  SSL_CERT_FILE, else zig-openssl's default paths, as above), Schannel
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
  recipe (zig-glpk's `glpk.pc`, zig-udunits2's `udunits2.pc`; upstream
  has neither).
- zig-udunits2 ships its XML database in `share/udunits/`; the library's
  default path is the relative `share\udunits\udunits2.xml` (no prefix);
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
  sans/serif/mono aliases as on Windows (D152).
- zig-pcre2: JIT on for all six subdirs (D191).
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
  and Carbon features off (no SDK; generic backends).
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
  (on R CMD's PATH through r-zig, CONTRACT 6), static, stripped, no run
  path; two builds give the same bytes, Windows included (D233, D236).
- macOS floor (slice 8, D240): no archive imports a libc function newer
  than macOS 13.0 (CI checks every osx archive for weak imports); zig-glib
  from build 1 and zig-libidn2 from build 2 fix the two that did (pipe2,
  strchrnul).
- No `-lm`/`-ldl`/`-pthread` is added where an upstream build system
  leaves it out (D199): consumers that link with zig need none.

### zig-imagemagick (slice9 D277-D280, D282)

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
  bits; AVIF with aom) and libraw (RAW). Not built: SVG (librsvg),
  Ghostscript (PS, PDF, EPS read), X11, OpenEXR, DjVu, JBIG,
  WMF, liquid rescale, raqm. `GetMagickDelegates()` does not list zstd
  (ImageMagick 6 omits it); `MAGICKCORE_ZSTD_DELEGATE` is defined.
- No coder modules (every coder is in libMagickCore), no OpenMP, no
  OpenCL, zero-configuration: the XML configuration (colors, delegates,
  policy, type maps) is compiled in, no configuration path is read, no
  prefix is compiled in. External delegate programs (`gs`, `ffmpeg`, ...)
  are called by bare name through `PATH`, as the compiled-in
  `delegates.xml` has them. Fonts come from fontconfig (system fonts) and
  pango; there is no type map of font files.
- No programs (`convert`, `magick`, `*-config`); consumers use
  pkg-config.

### zig-gdal (slice10 D290, D291)

- GDAL 3.12.4 (from build 0; 3.12.1 before): `lib/libgdal.a`, headers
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
  symbols renamed, patch 0002 adds TIFFInitZSTD), geotiff, gif, json-c,
  lerc, qhull, shapelib, the 12-bit libjpeg. Not built (step 2, on
  evidence): blosc, freexl, spatialite, minizip, cfitsio, kea, libgta,
  armadillo; iconv is off (DESIGN 6.3).
- A consumer links every library above (about 80 MB for a statically
  linked program); no C symbol is defined in two archives of the closure
  (zig-netcdf build 5 and zig-libpq build 5 rename their private
  strlcat and Windows pthread copies, slice10 S10-F6, S10-F9).

### zig-openblas: the one shared library (slice8 D241, D275; slice10 D297-D301)

zig-openblas is the exception to "`lib/lib<n>.a` only" above: shared by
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
are not in it.

- Package `zig-openblas`, one per subdir (all six), OpenBLAS's release
  version (variants.yaml `openblas`).
- Two variants per subdir, by build string (later: the first build has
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
  (the same build, both variants). The shared library's name comes from
  OpenBLAS's `LIBNAMESUFFIX=zig`, so it can never be taken for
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
  `lib/pkgconfig/openblas_zig.pc` the shared library (`-lopenblas_zig`).
  `lib/cmake/OpenBLAS/` as upstream installs it.
- Exports: the BLAS and CBLAS names, LAPACK and LAPACKE (later), and OpenBLAS's
  `openblas_*` controls (`openblas_set_num_threads`,
  `openblas_get_config`, ...); nothing else (a version script on linux,
  an exported-symbols list on macOS, a .def on Windows), checked by the
  recipe test. LP64 (32-bit integers), gfortran's calling convention
  (flang follows it): hidden string lengths as `size_t` after the
  arguments; `zdotc_`/`zdotu_` return the complex value (R's dispatcher
  already handles the convention per provider).
- LAPACK (later; the first build has none, D297) is Fortran Reference LAPACK built with flang-zig, never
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
  agree): `R_ZIG_BLAS=openblas` looks for `libopenblas_zig.*` in
  `$PREFIX/zig-libs/<dir>/lib` (`%PREFIX%\Library\zig-libs\<dir>\lib`
  on Windows) before its current places (beside R's
  libraries, the prefix's `lib`, `$CONDA_PREFIX`, the system's), and
  loads it by full path (Windows: never PATH or the current
  directory). A variant is chosen by which package is installed, never
  by a variable. When that lands is r-zig-pixi's call (not in its wave
  19 plan).
- Threads: `OPENBLAS_NUM_THREADS` / `OMP_NUM_THREADS` as upstream; no
  default is compiled in beyond `NUM_THREADS=64` (the most a pool may
  hold). r-zig-pixi's benchmark (their b18-wheel-blas section 2) decides
  which variant its envs install by default.
- Tests (recipe; first build): tests/openblas-shared.zig checks the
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
  runner, windows-11-arm included: r-zig-pixi's dispatcher refuses
  OpenBLAS on Windows ARM64 today (conda-forge's build cannot tell the
  CPU there). zig-openblas does (slice10 S10-F16): in omicron's
  win11-arm VM it reads MIDR_EL1 from the registry and picks the
  VORTEX kernels, and R's products through it match R's reference BLAS;
  r-zig-pixi decides whether to open it for zig-openblas only.

### zig-onetbb: shared tbb and tbbmalloc (slice10 D312)

From build 5, zig-onetbb ships next to its static archives (lib/libtbb.a,
lib/libtbb12.a on Windows, and from build 5 lib/libtbbmalloc.a) oneTBB's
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
(glibc 2.17, macOS 13.0), no RPATH, no build path; tests/onetbb-shared.zig
checks them and loads both. No tbbmalloc_proxy. tbb.pc still describes
the static archive.

### zig-libgifski: a Rust staticlib (slice10 D314)

zig-libgifski 1.32.0 (the version CRAN's gifski R package wraps) ships
gifski's C library: lib/libgifski.a (the gifski crate as a Rust
staticlib, `--no-default-features --features gifsicle`, gifski's release
profile: panic=abort, LTO), include/gifski.h and lib/pkgconfig/gifski.pc,
licenses/gifski/ (AGPL-3.0-or-later). Rust targets: x86_64- and
aarch64-unknown-linux-gnu, x86_64- and aarch64-apple-darwin, x86_64- and
aarch64-pc-windows-gnullvm (built for UCRT, LLVM's libunwind and
compiler-rt: zig's runtime). gifski.pc's Libs name what the archive needs
besides itself, rustc's native-static-libs in zig's names:
- linux: -lutil -lrt -lpthread -lm -ldl -lunwind;
- macOS: -lm;
- Windows: -lkernel32 -lntdll -luserenv -lws2_32 -ldbghelp
  -lapi-ms-win-core-synch-l1-2-0 -lunwind.
-lunwind is zig's LLVM libunwind (rustc's -lgcc_s; gnullvm's std needs it
without naming it). A consumer links it with zig as any other zig-*
archive; tests/smoke/gifski.c encodes frames through gifski's writer
thread on every subdir.

### zig-librsvg: librsvg's C library (slice10 D319)

zig-librsvg 2.62.4 ships lib/librsvg-2.a (librsvg's Rust crates as one
static archive, through librsvg's own meson build and cargo-c),
include/librsvg-2.0/librsvg/ and lib/pkgconfig/librsvg-2.0.pc (closed,
relocatable), licenses/librsvg/ (LGPL-2.1-or-later). Rust targets and
crates as zig-libgifski (D314; 357 pinned crates). The archive holds the
Rust code alone: librsvg-2.0.pc's Requires (cairo, cairo-gobject,
cairo-png, pangocairo, pangoft2, glib, gio, gmodule, freetype2,
harfbuzz, libxml-2.0) bring the C libraries once (patch 0001 turns off
meson's static mode, under which rustc copied them into the archive),
and its Libs name rustc's native-static-libs in zig's names (linux
-lpthread -ldl -lrt -lm -lutil -lunwind; macOS -lm; Windows -lws2_32
-ldbghelp -lntdll -lkernel32 -lapi-ms-win-core-synch-l1-2-0 -luserenv -lm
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
  libc++ on these too (D170; r-zig makes libc++ its linux default in the
  wave that takes the first linux C++ zig-* libraries, with libstdc++ as
  an opt-in: `R_ZIG_ENV_LIBS`, section 6). Every linux object is
  position-independent (`-fPIC`, D176), so the archives link into R
  packages' shared objects; macOS archives are in the BSD format with
  a `__.SYMDEF` table.
- `-mcpu=baseline`, no `-march=native` (toolchain/src/flags.zig). One
  exception: zig-arrow on win-64 compiles with Arrow's default
  ARROW_SIMD_LEVEL SSE4_2 (`-msse4.2 -mxsave`), as CRAN's libarrow does,
  so it needs an SSE4.2 CPU; its AVX2/AVX-512 kernels are chosen at run
  time (slice4 D144). Code that includes thrift's protocol headers
  (zig-thrift) needs Boost headers of its own; arrow's and parquet's
  installed headers do not include thrift (slice4 S4-F1). No
  dllexport directive, checked by pkgtest `--no-dllexport` for the C++
  packages (abseil, onetbb, geos, proj, gdal).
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
  upper_bound="x.x")`; host dependencies are zig-* packages only.
- Build string `zig_<hash>_<number>`. The hash covers the variant keys
  that recipe uses (zig, zig_toolchain, its version key, the build tools
  it pins) and the target platform, not the recipe text or build.sh. A
  consumer may pin `zig_*` or a build number.
- A package's build number is bumped on any change to its recipe, the
  zig pin or a dependency's version; one number per package across
  subdirs (CONVENTIONS.md; R15). The publish job fails when a published
  file's `info/recipe` files or test files differ from the new build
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
17 from universe (slice10 D289).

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
  nghttp2, idn2, unistring, ssh2, gcrypt, gpg-error, psl
  (`windows.zig:147`), and only when no `-L` directory has the archive
  and zig does not serve it. It never drops any other `-l`, even an
  unresolved one. With zig-libcurl build 2 and its dependencies installed, only
  `-lgcrypt` and `-lgpg-error` are dropped; the others bind zig-libs'
  archives.
- `etc/r-zig.cmake`: zig-libs on `CMAKE_PREFIX_PATH`, before the
  prefixes PATH gives.
- The stress suite (`stress/`): the Windows stress env lists the zig-*
  packages (since build 14 also zig-libgnurx, zig-protobuf and
  zig-libcurl build 2 or later; win-64 no longer has conda-forge's MSVC
  libprotobuf);
  `packages.tsv` rows name them as `zig-<lib>@windows` sysdeps (s2,
  lwgeom, sf, terra, gdalraster; since build 14 protolite and RProtoBuf
  with zig-protobuf); the report's zig-libs column shows each zig-*
  sysdep's installed version and build (conda-meta), then the `-l` names
  that resolved into zig-libs (rzig trace; builds 12 and 13 also listed
  the fallback tree's).

Producer obligations that follow: the `.pc` module names and `-l` names
stay the upstream ones; `share/gdal` and `share/proj` stay; every archive
a `.pc` names is in `lib/`; `protoc.exe` stays in `bin/`. Two more,
since build 14 has no Rtools tree to fall back on:
(a) `libidn2`, `libunistring`, `libssh2`, `libnghttp2` and `libpsl` keep
their names: rzig drops a missing one, and the link then fails on
libcurl's undefined symbols;
(b) `libregex.a` (with `libgnurx.a` and `regex.h`, slice3 D131) keeps
its name: Rhtslib names `-lregex`, rzig never drops it, and a missing
archive is a link error (lld: unable to find library -lregex).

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
  (merged 2026-12-19, r-zig PR #88, not yet released) unix links
  zig-readline and zig-ncurses statically into libR. (Text from r-zig-pixi,
  2026-12-19, checked against r-zig's recipe at builds 16 to 19:
  1de5d01, be37986, b70fdcf, e5753e9.)

## 7. Testing responsibilities

- libs-zig-pixi verifies a build before it is published: recipe tests
  (`tests/pkgtest2.zig`; zig-libgnurx `tests/pkgtest.zig`) on each
  subdir's own runner (Windows x86_64 and arm64, linux x86_64 and
  aarch64, macOS x86_64 and arm64), and
  (from slice 2 on, DESIGN.md 9.1 item 4) R packages built from source
  against the new packages with r-zig from universe: the `r-consumer`
  job (build.yml; slice2/PLAN.md D113), `tests/r/install.R` then
  `tests/r/smoke.R` (sf, terra, gdalraster, s2, gmp, Rmpfr, igraph,
  nloptr, units, gsl, RPostgres, png, jpeg, tiff, webp, systemfonts,
  textshaping, ragg, xml2, hdf5r, ncdf4, RNetCDF, protolite, RProtoBuf,
  on both arches; RPostgres' queries against a throwaway PostgreSQL
  server on win-64), with r-zig-slim and r-zig-toolchain pinned to
  build 18 (slice2 D116, slice3 D133, D134, slice10 D289). The publish job needs it, and it fails the
  run.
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
