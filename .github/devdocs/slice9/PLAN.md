# slice9: zig-imagemagick, then GDAL's optional format libraries

Started 2026-12-16 on top of slice 8 (slice8/PLAN.md: D218-D276,
S8-F1..F65). Interface: CONTRACT.md. Decisions continue at D277;
findings are S9-F1 onward. Order (slice8 D273, the user's B6 a and B7 a):
zig-imagemagick first, then GDAL's optional format libraries (S8-F62).

Tags: **V** verified, **I** inferred, **A** assumption.

## 1. zig-imagemagick (D261)

Why: R's magick is r-zig-pixi's main linux package still on the
libstdc++ opt-in; on its linux stress legs it is fail-abi today
(undefined `Magick::Image` symbols against conda-forge's libstdc++
ImageMagick 7.1.2; S9-F1).

What magick expects (V, the CRAN source in gamma demand/win/magick,
2026-12-16):

- linux and macOS: `configure` asks `pkg-config Magick++` (then
  `Magick++-config`); with none found it downloads ImageMagick
  6.9.13-25 (`get-im-linux.sh`), and its comment says CRAN's linux
  libc++ is incompatible with Fedora 42's ImageMagick 7, so magick
  prefers ImageMagick 6. A zig-imagemagick that installs `Magick++.pc`
  (libc++, `Magick++-6.Q16`) is found by pkg-config with no change to
  magick.
- Windows: `src/Makevars.win` never uses Rtools' ImageMagick:
  `tools/winlibs.R` downloads rwinlib's prebuilt static ImageMagick 6
  (gcc, libstdc++) and links `-lMagick++-6.Q16 -lMagickWand-6.Q16
  -lMagickCore-6.Q16` with `-DMAGICKCORE_HDRI_ENABLE=0
  -DMAGICKCORE_QUANTUM_DEPTH=16`, plus its delegates: libraw, libheif
  (libde265, x265, aom), librsvg (gdk-pixbuf), xml2, pango/cairo,
  harfbuzz, freetype, pixman, fftw, lcms2, jpeg, tiff, lzma, bz2, glib,
  pcre2, ffi, png, intl, zlib, iconv, fribidi, openjp2, webp. Under
  r-zig the download is rwinlib's clang build (libc++, `std::__1`), so
  it links with zig: magick is ok on r-zig-pixi's four Windows legs
  today (S9-F1). zig-imagemagick on Windows would be about provenance
  (no download), r-zig-pixi's user's call.
- Upstream (V, GitHub, 2026-12-16): ImageMagick 6 is at 6.9.13-63 and
  ImageMagick 7 at 7.1.2-38, both maintained (last commits 2026-12-13).

Delegates libs already builds (V, recipes/ on main): zlib, xz, bzip2,
brotli, libpng, libjpeg, libtiff, libwebp, openjpeg, freetype,
fontconfig, harfbuzz, fribidi, pango, cairo, pixman, glib, pcre2,
libffi, libxml2, lcms2, fftw, libiconv. Not built: libraw, libheif and
its codecs (libde265, x265, aom), librsvg (Rust) and gdk-pixbuf,
gettext's libintl (libs has no NLS), djvu, OpenEXR, ghostscript.

Decisions (D277-D280 answered 2026-12-16, table below):

| id | question | options |
|---|---|---|
| D277 | ImageMagick line | a * 6.9.13 (Q16, no HDRI): what magick links on every OS today (its flags, its pkg-config name `Magick++-6.Q16`, its fallback download); b 7.1.2; c both |
| D278 | Delegates in the first build | a * the ones libs builds now (above), with pango/cairo text, fontconfig and fftw; HEIC, RAW and SVG left out and named in CONTRACT; b also libheif (+ libde265, x265, aom) and libraw, as new recipes first; c also librsvg (needs a Rust cross toolchain) |
| D279 | OpenMP inside ImageMagick | a * off (`--disable-openmp`): no OpenMP runtime in magick's process unless R brings one; b llvm-openmp `zig_*` (flang-pixi's), as R's OpenMP builds |
| D280 | Subdirs | a * all six at once, as the slice-7 ports; b linux first (the fail-abi case), the rest after |

New recipes before zig-imagemagick (D278 b), in build order (I: their
build systems and assembly, to be checked per recipe):

1. zig-libde265 (HEVC decoder; C++, CMake; SSE intrinsics on x86_64);
2. zig-x265 (HEVC encoder; C++, CMake; x86_64 assembly needs nasm, the
   aarch64 assembly is GNU-as syntax; first build may set
   `ENABLE_ASSEMBLY=OFF` where zig cannot assemble it, named in the
   recipe and CONTRACT);
3. zig-aom (AV1 codec; C, CMake; nasm for x86_64, NEON intrinsics on
   aarch64; `CONFIG_RUNTIME_CPU_DETECT=1`);
4. zig-libheif (C++, CMake; on libde265, x265, aom; plugins built in,
   no plugin loading at run time);
5. zig-libraw (C++, autotools or CMake; on lcms2, libjpeg; no OpenMP,
   D279).

Then (I): the recipe on ImageMagick's autotools build with the zig
toolchain's configure wrapper, static only, `--without-modules`
(delegates linked in, no coder modules loaded at run time),
`--disable-installed`-style relative config paths (no prefix compiled
in, CONTRACT section 2), `--without-x`, `--without-perl`; its package
test reads and writes PNG, JPEG, TIFF, WebP and JP2 through Magick++,
renders text through pango/fontconfig, and checks the delegate list
(`MagickCore::GetMagickDelegates`). r-zig-pixi's magick stress row
(linux first) is the consumer check.

**S9-F1 I (r-zig-pixi's stress records, 2026-12-16).** Windows: magick
builds and passes on windows-latest and windows-11-arm (this week's
gate, 53/53), linking rwinlib's clang/libc++ ImageMagick 6 bundle, so
no patch is needed there. linux and macOS: magick builds against
conda-forge's ImageMagick 7.1.2 (the stress row's conda dependency);
linux is fail-abi (conda-forge's libstdc++ build), ok with the
libstdc++ opt-in; macOS is ok (conda-forge's macOS build is libc++).
zig-imagemagick 6.9.13 therefore fixes linux by ABI and moves linux and
macOS from ImageMagick 7 to 6, as CRAN's Windows and macOS binaries
(`magick::magick_config()` will show 6.9.13); r-zig-pixi then drops the
conda imagemagick dependency from its row.

## 2. GDAL's optional format libraries (S8-F62)

After zig-imagemagick. sf, terra and rgdal link these through GDAL on
Windows (8-9 CRAN packages each): giflib, geotiff, spatialite, freexl,
kea, gta, lerc, json-c, minizip, blosc, cfitsio, the HDF5 C++ library.
Scope and order: a menu when slice 9's first part is published.

## Decisions

| id | question | options | chosen | why | who |
|---|---|---|---|---|---|
| D277 | ImageMagick line | a * 6.9.13 Q16, no HDRI; b 7.1.2; c both | a, user 2026-12-16 | what magick links on every OS today; pkg-config `Magick++` finds it on linux and macOS with no change to magick | user |
| D278 | Delegates in the first build | a * the ones libs builds now; b also HEIC (libheif with libde265, x265, aom) and RAW (libraw), as new recipes first; c also SVG (librsvg, Rust) | b, user 2026-12-16 | closer to CRAN's Windows magick (rwinlib's links libraw, libheif, libde265, x265, aom); SVG stays out (a Rust cross toolchain) and is named in CONTRACT | user |
| D279 | OpenMP inside ImageMagick | a * off (`--disable-openmp`); b llvm-openmp `zig_*` | a, user 2026-12-16 | no OpenMP runtime added to R's process by magick | user |
| D280 | Subdirs | a * all six at once; b linux first | a, user 2026-12-16 | one release; r-zig-pixi can fix magick on every OS | user |
| D282 | zig-x265 bit depths (S9-F7) | a * multilib 8+10+12 in one libx265.a; b 8-bit, HEIC output needs depth 8 (CONTRACT); c 8-bit now, multilib later | a, user 2026-12-17 | ImageMagick writes HEIC from an image deeper than 8 bits at 10 or 12 bits, and Q16's new images are 16-bit; conda-forge's x265 is multilib too | user |
| D283 | conda-forge zig links of setjmp users on win-64 (S9-F10) | a * pkgtest2 links zig-toolchain-core's setjmp shim into x86_64 Windows smoke links, CONTRACT note; b the shim as a member of every setjmp-using archive (rebuilds, bumps); c CONTRACT note only. Timing: a * next full rebuild; b now, with the zig-imagemagick PR; c own PR first | a, user 2026-12-17; timing b, user 2026-12-17 | both zig legs test what consumers link through zig-toolchain or rzig (both add the shim, D248); every published package carries pkgtest2, so this PR rebuilds every ported package | user |
| D284 | PR 44's plan: the pkgtest2 change (D283) makes 80 published recipes DIFFERS (R15) | a bump build.number in the 80 recipes; b * move the pkgtest2 change to the next zig_toolchain bump; c bump zig_toolchain now | a, user 2026-12-17 | ships the shim test now; every ported package is rebuilt (about 480 rows) and, when published, republished with the same payload: the batched upload's first real run (B5) | user |

## Findings

**S9-F2 V. zig-libde265 1.1.3 builds on all six subdirs (omega
~/libs/b9-de265, 2026-12-16).** CMake, static, library only (no
dec265, encoder, SDL), SIMD on: the SSE4.1/AVX2/AVX-512 kernels carry
their own -m flags and are chosen at run time (x86/sse.cc: cpuid,
`__builtin_cpu_supports`, which links with zig's runtime on every
target), so the rest stays -mcpu=baseline. The recipe moves upstream's
`Cflags.private: -DLIBDE265_STATIC_BUILD` into `Cflags` (de265.h is
dllimport on Windows without it; a plain `pkg-config --cflags`
consumer, libheif, would miss it). pkgtest2 passes on all six; the smoke
program ran natively on linux-64 ("libde265 1.1.3: decoder up and
down") and linked into a shared object there; the other five subdirs
link (CI's test jobs run them natively). Packages zig_b27f74a_0
(linux-64), zig_c77b870_0, zig_c62ddc1_0, zig_61597ab_0, zig_42eaa94_0,
zig_daeae1f_0.

**S9-F3 V. zig-x265 4.2 builds on all six subdirs with its assembly
(omega ~/libs/b9-x265, 2026-12-16).** 8-bit, library only, no libnuma,
`ENABLE_ASSEMBLY=ON` everywhere: nasm 2.16.03 (conda-forge, pinned in
variants.yaml) for x86_64, the aarch64 .S files (Neon, dot product,
i8mm, SVE, SVE2) through the C compiler; x265 picks the CPU's primitives
at run time. Three fixes on the way, each found by pkgtest2: (1) a build
path in every assembly object on linux-64, linux-aarch64 and osx-arm64:
the aarch64 custom commands ran without CMAKE_CXX_FLAGS, so no -g0 and
no -ffile-prefix-map (DWARF with the source path and the build dir;
patch 0001 passes the C++ flags), and CMake's ASM_NASM rule hands nasm
the absolute source path, which nasm writes into the ELF file symbol
(build.sh's nasm-relative.sh runs nasm in the source's directory on the
bare name; a first try that patched x265's nasm custom command did
nothing, that block is MSVC's); (2) linux-aarch64's smoke would not
link into a shared object: the assembly's `movrel` reaches C++ globals
(x265_entropyStateBits) with adrp/add, refused against a preemptible
symbol, so the library is built with hidden visibility
(CMAKE_CXX_VISIBILITY_PRESET; X265_API is empty off Windows, every
symbol still resolves in the consumer's link); (3) upstream's
Libs.private is CMake's implicit link libraries with build-env paths,
replaced by `-lc++` (and `-lm -lpthread` on linux). The smoke encodes
four 64x64 frames; natively on linux-64: "x265 4.2+1-e444744 (build
216): 4 frames, 4520 bytes". A CMake probe prints `zig: error: version
'.2.17' in target triple` once on linux (a compiler check that does not
go through the floor handling); harmless, the configure goes on.

**S9-F4 V. zig-aom 3.15.3 builds on all six subdirs (omega
~/libs/b9-aom, 2026-12-16).** Encoder and decoder, library only (no
docs, examples, tests, tools), nasm for the x86_64 assembly, Neon
intrinsics on aarch64, `CONFIG_RUNTIME_CPU_DETECT=1`, `CONFIG_PIC=1` on
linux and macOS. libaom finds nasm with find_program (PATH first), so
the same nasm wrapper as zig-x265's (S9-F3) is `nasm` first on PATH;
CMake 4's ASM_NASM rule also passes `-MD <depfile>` with a relative
path, which the wrapper now makes absolute too (zig-x265's copy has the
same change). First run: the x86_64 subdirs stopped at the recipe's own
check, which expected the cache type FILEPATH where libaom stores
STRING. The smoke encodes two 64x64 frames (realtime, cpu-used 10) and
decodes the packets back; natively on linux-64: "aom v3.15.3: 2 frames,
539 bytes, decoded back".

**S9-F5 V. zig-libheif 1.23.7 builds on all six subdirs, on zig-libde265,
zig-x265 and zig-aom (omega ~/libs/b9-heif, 2026-12-16).** Codecs built
in (`WITH_<codec>_PLUGIN=OFF`, no plugin loading): HEVC decode
(libde265), HEVC encode (x265), AV1 decode and encode (aom); every other
codec, libsharpyuv, the uncompressed codec, examples, gdk-pixbuf, tests
and docs off. libheif's CMake defines neither LIBHEIF_STATIC_BUILD
(heif_export.h: dllexport/dllimport on Windows without it) nor
LIBDE265_STATIC_BUILD for its libde265 plugin (its FindLIBDE265 reads
only paths from libde265.pc), so a CMAKE_PROJECT_INCLUDE
(static-defines.cmake) adds both to every compile, and the recipe moves
upstream's `Cflags.private: -DLIBHEIF_STATIC_BUILD` into `Cflags`. No
global C symbol is defined twice in the closure (libheif, libde265,
x265, aom) on any subdir. The smoke encodes a 64x64 YCbCr 4:2:0 image as
HEIC and as AVIF and decodes both; natively on linux-64: "HEIC (x265,
libde265): 64x64 -> 546 bytes -> 64x64", "AVIF (aom): 64x64 -> 430 bytes
-> 64x64". Found on the way: zig-aom's AOMTargets.cmake named aomdec
and aomenc, which `ENABLE_APPS` (on by default, apart from
ENABLE_EXAMPLES and ENABLE_TOOLS) built and build.sh then removed with
bin/, so libheif's find_package(AOM) failed; zig-aom now sets
`ENABLE_APPS=OFF` (rebuilt and passing on all six). One local mistake,
not a recipe problem: zig-x265's aarch64 packages had been deleted by a
reused build script that empties its output directory first, so the
first libheif run found no zig-x265 for the aarch64 subdirs; they were
rebuilt from the current recipe and pass.

**S9-F6 V. zig-libraw 0.22.3 builds on all six subdirs (omega
~/libs/b9-raw, 2026-12-16).** LibRaw's autotools build through
zig-toolchain configure, on zig-lcms2, zig-libjpeg and zig-zlib from
universe; lcms, JPEG and zlib on (configure checked), no OpenMP (D279),
no samples. libraw_types.h is dllimport on Windows unless LIBRAW_NODLL,
and the build defines neither it nor LIBRAW_BUILDLIB, so Windows builds
and consumers get `-DLIBRAW_NODLL`. First run: every smoke link failed
on the closure a plain `pkg-config --libs` gives: no zlib (configure
puts -lz only into its own LIBS; undefined `uncompress` on linux and
macOS) and no ws2_32 on Windows (`ntohs`, `htons`); the .pc files now
read `Requires: lcms2 libjpeg zlib` and `Libs: -lraw[_r] -lc++`
(+ `-lws2_32` on Windows), with upstream's -lstdc++ gone. No global C
symbol is defined twice in the closure; natively on linux-64: "libraw
0.22.3-Release: 1258 cameras, a non-RAW buffer refused". configure's
`-single_module` probe fails harmlessly on macOS (libtool), as does the
`'.2.17'` triple probe on linux (S9-F3).

All five delegate recipes of D278 now build and pass pkgtest2 on all six
subdirs: zig-libde265, zig-x265, zig-aom, zig-libheif, zig-libraw.

**S9-F7 V. ImageMagick's HEIC writer needs 10- and 12-bit x265
(zig-imagemagick's first linux-64 smoke, omega ~/libs/b9-im,
2026-12-17).** coders/heic.c encodes an image of depth > 8 as 10- or
12-bit HEVC (`depth=image->depth > 10 ? 12 : 10`), and Q16's generated
images (`gradient:`, a blank canvas) have depth 16, so with the 8-bit
zig-x265 the write failed: "Encoder plugin generated an error:
Unsupported bit depth: Bit depth not supported by x265". AVIF passed at
the same depth (aom has high bit depth built in). zig-x265 is now
upstream's multilib layout (build/linux/multilib.sh; D282): 12-bit and
10-bit builds without the C API (EXPORT_C_API=OFF, their symbols in the
x265_12bit and x265_10bit namespaces), the 8-bit build with
LINKED_10BIT and LINKED_12BIT, the three archives merged into one
libx265.a (an `ar -M` script). tests/smoke/x265.c encodes at 8, 10 and
12 bits through `x265_api_get(depth)`. Still build 0: zig-x265 is not
published yet.

**S9-F8 V. zig-imagemagick 6.9.13-63 builds and passes pkgtest2 on all
six subdirs (omega ~/libs/b9-im, 2026-12-17).** ImageMagick's autotools
build through zig-toolchain configure: Q16, no HDRI, no OpenMP, no
modules, zero-configuration, Magick++ on; every delegate of D278 found
through PKG_CHECK_MODULES (build.sh checks the 19 `*_DELEGATE` defines
in config/config.h and that no host font map reached type.xml). The
.pc files: MagickCore `Requires:` the 20 delegate modules and keeps in
`Libs` only the system libraries of upstream's Libs.private (an -l word
with no archive in the sub-prefix; linux `-lm -lc++ -lpthread -latomic
-ldl`); Magick++ adds `-lc++`; Cflags keep the -D words. pkgtest2:
closure of 43 archives (45 on Windows), libc++ only, no duplicate C
symbol, no build path, no dllexport. The smoke on linux-64 (natively)
and win-64 (delta VM, upstream zig): delegates listed, PNG, JPEG, TIFF,
WebP, JP2, HEIC and AVIF written and read back at depth 16, MIFF with
Zstd, BZip, LZMA and Zip compression, RAW coders readable, a forward
FFT, "Hello zig" through pango (71x19, 250 inked pixels on omega).
ImageMagick 6's GetMagickDelegates omits zstd (version.c has no entry);
the smoke checks MAGICKCORE_ZSTD_DELEGATE and the MIFF round trip. On
Windows the list also names gslib and ps: ImageMagick looks for a
Ghostscript DLL at run time there (CONTRACT). First smoke compile:
QuantumRange expands to `((Quantum) ...)`, a MagickCore type
(`using MagickCore::Quantum`). First HEIC write: S9-F7.

**S9-F9 V. Three Windows fixes for the static MinGW build (omega and
the delta VM, 2026-12-17).** (1) magick/nt-base-private.h defines
BZ_IMPORT for every _WIN32 build (a bzip2 DLL), so bzlib.h declares the
BZ2_* functions as pointer variables, defined in blob.o and miff.o
(lld-link: duplicate symbol BZ2_bzCompressInit); patch 0001 skips it
under _LIB, the static build's define. zig-bzip2 is right as it is: its
bzlib.h exports plain functions unless BZ_IMPORT. (2) MinGW's _mingw.h
defines _DLL in every compile (the CRT DLL), and magick/ and
wand/method-attribute.h take _DLL for a DLL build of ImageMagick:
dllexport on the API (112 objects with -export: directives, pkgtest2
`--no-dllexport`), modules support, and "Modules" in version.c's
feature list; patch 0002 adds `!defined(_LIB)` to the three tests
(studio.h already had it; Magick++'s Include.h too). (3) magick/url.c
calls URLDownloadToFileA and configure never adds urlmon: MagickCore's
.pc gets `-lurlmon` on Windows.

**S9-F10 V. Raw conda-forge zig cannot link upstream-zig archives that
call setjmp on win-64 (delta VM, 2026-12-17; register M-3).** The smoke
of the published zig-libpng and zig-imagemagick's fail to link under
conda-forge zig 0.17.1 (x86_64-windows-gnu) with "duplicate symbol:
__intrinsic_setjmp, defined at libmingw32.lib(setjmp.obj) and at
api-ms-win-crt-private-l1-1-0.lib"; upstream zig links both; jpeg,
tiff, pango and libheif link with both. conda-forge's zig patches
MinGW's setjmp.h (mingw-setjmp-no-crtimp) and ships its MinGW libraries
prebuilt (803 .a/.lib under lib/zig/libc/mingw/lib-common; upstream
ships .def.in): its objects call `_setjmp`, its libmingw32 defines it
and `__intrinsic_setjmp`; libpng16.a (built by upstream zig) calls
`__imp__setjmp`, whose CRT member defines `__intrinsic_setjmp` again. A
lone setjmp program cross-links either way (one kind of object).
r-zig-pixi knew it (ZT-070): zig-toolchain-core's setjmp shim
(`__imp__setjmp` defined as a pointer to `__intrinsic_setjmp`) fixes it,
and rzig and libs' zig-toolchain wrappers (D248) add it to every x86_64
Windows link, so R packages built through rzig never hit it. With the
shim object added, conda-forge zig links and runs zig-imagemagick's
smoke. pkgtest2 now builds the shim with the smoke zig and adds it to
x86_64 Windows smoke links (D283); CONTRACT section 4 says so.
