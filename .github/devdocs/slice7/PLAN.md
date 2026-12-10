# slice7: zig-* for linux and macOS, base and text stack first

Brief written 2026-12-05 on top of main dc965eb (slice 6 merged as PR
#19 and published; slice 5 published the same day). Interface:
CONTRACT.md. Previous record: slice6/PLAN.md (D161-D165, S6-F1..F4).
Decisions here continue at D166; findings are S7-F1 onward.

Tags: **V** verified, **I** inferred, **A** assumption.

## Goal (user, 2026-12-05)

"It is time to start building the libraries for the other platforms."
The whole zig-* set for linux-64, linux-aarch64, osx-64 and osx-arm64,
so R and its packages use the same library versions, built the same way,
on every OS ("making R behave the same across all OS's through r-zig").
This reverses DESIGN.md D5 ("linux/macOS builds: later; conda-forge
covers them today"). r-zig's side (backlog W8, R-D4, O-F3; N15-31
"vendored-dependency redesign") lands with this slice's first C++
libraries (S7-F1).

## Decisions

| ID | Question | Options (★ = recommended) | Decision | Reason | Who |
|---|---|---|---|---|---|
| D166 | Which libraries on linux/macOS | a ★ the whole set, base first, in slices by dependency order; b only gaps (libs conda-forge lacks: poppler, Clp, JAGS, ...); c a pilot stack first, then decide | a, user 2026-12-05 | one version and one build everywhere; gaps-only keeps linux/macOS mixing conda-forge and zig-* builds | user |
| D167 | Which platforms, in what order | a ★ all four (linux-64, linux-aarch64, osx-64, osx-arm64) in every slice; b linux first, macOS later; c linux-64 and osx-arm64 first | a, user 2026-12-05 | one build number per package across all six subdirs stays simple (CONVENTIONS); hosted runners exist for all four | user |
| D168 | Where zig-* install on linux/macOS | a ★ `<env>/zig-libs/<zig triple>/` (the same `R_HOME/../../zig-libs` formula as Windows' `<env>/Library/zig-libs/`; conda maps `Library/` on Windows to the prefix root on unix); b `<env>/lib/zig-libs/<triple>/` (a different formula on unix) | a, user 2026-12-05; agreed with r-zig the same day | one formula in rzig, Rcmd_environ and stress for every OS; no file shared with conda-forge packages | user, r-zig |
| D169 | Do R packages on linux/macOS use zig-* by default | a ★ yes, conda-forge/system libraries by an opt-in switch; b fallback only (zig-* on a pkg-config miss, r-zig just-works P17); c decide later | a, user 2026-12-05; r-zig records it as its rule (b16 DECISIONS) | same libraries as Windows on every OS | user |
| D170 | C++ runtime of the linux C++ libraries | a ★ zig's libc++, as on Windows and macOS; b gcc's libstdc++ (r-zig's linux default until now, feat-linux-libstdcxx) | a: r-zig's user decision B16-X1 (2026-12-05): linux R packages move to libc++ together with the first linux zig-* C++ libraries; libstdc++ stays an rzig opt-in for packages that must link conda-forge or distro C++ libraries | libstdc++ was kept only for ABI compatibility with conda-forge's C++ libraries | user (via r-zig) |
| D171 | Floors and triples | zig -target `x86_64-linux-gnu.2.17`, `aarch64-linux-gnu.2.17`, `x86_64-macos.13.0`, `aarch64-macos.13.0` (rzig's floors); sub-prefix directories without the suffix: `x86_64-linux-gnu`, `aarch64-linux-gnu`, `x86_64-macos`, `aarch64-macos` | as listed, r-zig 2026-12-05 | an object built for a newer glibc or macOS than R's would fail to link or load in r-zig's trees; the directory selects only the arch | r-zig |
| D172 | Where linux/macOS libraries are built and tested | a ★ cross-built on linux-64 with zig like Windows (zig ships glibc stubs for 2.17, macOS libSystem stubs and headers, libc++), recipe tests on linux, package tests on native hosted runners (ubuntu-latest, ubuntu-24.04-arm, macos-15-intel, macos-15); b native builds on each runner; c macOS built on macOS runners only | a, my default 2026-12-05 | one build path for six subdirs (DESIGN U5, simplicity); a recipe that needs an Apple framework zig does not ship (CoreFoundation, CoreText) is the case to revisit, per recipe | my default |
| D173 | Wrapper names (GNU triple prefix) for the unix targets | a ★ `x86_64-linux-gnu-`, `aarch64-linux-gnu-`, `x86_64-apple-darwin-`, `aarch64-apple-darwin-` (what autotools' config.sub gives for --host); b conda-forge's `x86_64-conda-linux-gnu-` and `*-apple-darwin13.4.0-`, which clash with conda-forge's compilers in a mixed env | a, my default 2026-12-05 | autotools recipes pass --host=<gnu triple> (zig-toolchain configure); the build env holds no conda-forge compilers, and the wrappers sit in $BUILD_PREFIX/bin before /usr/bin | my default |
| D174 | Build numbers of a recipe ported to unix | a ★ the port bumps the recipe's build number, built for all six subdirs (R15: a changed recipe file needs a new build number; D96 fails the publish otherwise); b separate unix recipes (two copies of every recipe); c keep Windows at the old number, unix at a new one (breaks one build number per package across subdirs) | a, my default 2026-12-05 | the Windows libraries are rebuilt with unchanged content; r-zig's locks keep naming the old Windows builds until they update | my default |
| D175 | The first unix slice | a ★ zig-toolchain's unix targets, then base + compression + text stack: zlib, zstd, xz, bzip2, brotli, libdeflate, libpng, libjpeg, libwebp, libtiff (with libtiffxx), freetype, fribidi, harfbuzz, expat, libiconv, libxml2; b zlib alone as a pilot | a, my default 2026-12-05 (D166 "base first"); zlib is still the first recipe ported and proves the pipeline before the rest | harfbuzz and libtiffxx are the first linux C++ zig-* libraries, the trigger for rzig's libc++ default (S7-F1) | my default |
| D176 | Position-independent code on linux | a ★ the linux cc/c++ wrappers always add -fPIC; the CMake files set CMAKE_POSITION_INDEPENDENT_CODE, the meson files b_staticpic; b per recipe | a, my default 2026-12-05 | R packages are shared objects: a non-PIC object from a static archive cannot be linked into one. macOS code is always PIC; Windows has no such distinction. pkgtest2 links every linux smoke source into a shared object as the check | my default |
| D177 | The package test after the unix port: every published package carries tests/pkgtest.zig, and plan-recipes.py compares it, so changing it makes all 71 published recipes DIFFERS | a ★ tests/pkgtest.zig stays byte-identical (frozen) for the recipes not yet ported; the six-subdir recipes use tests/pkgtest2.zig; pkgtest.zig is removed with the last port; b port all 71 recipes in this slice; c plan-recipes.py ignores tests/ differences for unported recipes (weakens R15) | a, my default 2026-12-05 | a file a published package does not carry is not compared, so a new name is safe; the copy lives only until the port ends | my default |
| D178 | zig-toolchain's version for the unix targets | a ★ stay 0.2.0, build number 1 (recipe files changed, R15); b 0.3.0 (variants.yaml zig_toolchain): every recipe's hash changes, and all 71 would rebuild for Windows | a, my default 2026-12-05 | recipes require `zig-toolchain ==0.2.0`, which resolves to the newest build; the Windows wrappers' arguments are unchanged (unit tests), so unported recipes are not affected | my default |
| D179 | How CI builds, tests, checks and publishes the six-subdir recipes | a ★ one workflow: plan-recipes.py marks a recipe ported when its tests run pkgtest2.zig and renders it for six subdirs; outputs `recipes_unix`, `unix`, `subdirs`; the cross and test matrices take `subdirs` (test runners from a map: ubuntu-latest, ubuntu-24.04-arm, macos-15-intel, macos-15); the toolchain artifact is renamed channel-toolchain-<env> so the linux-64 library leg can own channel-linux-64-<env>; check-alignment takes one --expect per group (the Windows pair, the four unix subdirs) and --build-tool zig-toolchain; publish downloads the unix artifacts when `unix` and its guard counts them; r-consumer stays Windows-only until r-zig's unix side lands; b a separate unix workflow (two publish paths, two alignment checks over half the subdirs each) | a, my default 2026-12-05 | one plan, one alignment over all six subdirs, one publish guard; an unported recipe keeps today's Windows-only path unchanged | my default |
| D180 | The slice's scope after the pilot (user 2026-12-05: "Start working on all recipes R needs to build itself. At least all runtime libraries it links to") | R's runtime closure on linux and macOS first (r-zig-pixi recipe/recipe.yaml host list at 3861e56: zlib, bzip2, xz, zstd, libdeflate, pcre2, libcurl and its stack, icu, libiconv, libpng, cairo, pango, glib, expat, fontconfig, freetype, harfbuzz; plus their dependencies: openssl, nghttp2, libssh2, libpsl, libidn2, libunistring, brotli, pixman, fribidi, libffi); new recipes zig-icu, zig-glib, zig-libffi, zig-pango. Not ours: llvm-openmp (flang-pixi), tzdata (data). D175's libjpeg, libwebp, libtiff, libxml2 come after | user | user |
| D181 | libcurl's TLS on linux and macOS | a ★ zig-openssl with the env's CA bundle (conda's ca-certificates), SSL_CERT_FILE/CURL_CA_BUNDLE overrides; b zig-openssl probing the OS CA paths at run time; c Apple's TLS on macOS | a, user 2026-12-05 | the same TLS code on both OSes, as conda-forge's libcurl; Windows keeps Schannel | user |
| D182 | Subdirs of new recipes R needs only on unix (glib, libffi, pango) | a ★ all six, one build number (one rule for every recipe); b unix only (a third alignment group) | a, user 2026-12-05 | alignment and the planner stay as D179 | user |
| D183 | Tcl/Tk (only r-zig's tcltk add-on) | a ★ a later slice, with the X11 question; b Tcl now; c Tcl and Tk now | a, user 2026-12-05 | r-zig-slim does not link it; Tk needs X11 (linux) or Cocoa (macOS) | user |
| D184 | GNU libiconv on linux and macOS | a ★ split by consumer: R itself compiles against zig-libiconv's iconv.h and links libiconv.a (iconvlist() the same on every OS); packages keep the system <iconv.h> through rzig's -idirafter, as on CRAN's linux R; libiconv.a defines only libiconv_* symbols, never plain iconv(); b the system iconv everywhere; c GNU libiconv's header first for packages too | a, user 2026-12-05 (r-zig's proposal) | R's own include order is build.zig's; the two converters never meet (R passes no iconv_t to packages) | user |
| D185 | zig-fontconfig's default config on linux and macOS when FONTCONFIG_FILE is unset (only packages see it: systemfonts, Cairo, gdtools, unigd; R's devices load r-zig's fonts.conf) | a the system /etc/fonts on linux, else a compiled-in fallback (r-zig's proposal); b ★ always the compiled-in fallback, on every OS, like Windows D152: linux /usr/share/fonts, /usr/local/share/fonts, ~/.local/share/fonts, ~/.fonts, <prefix>/fonts; macOS /System/Library/Fonts, /Library/Fonts, ~/Library/Fonts, <prefix>/fonts; FONTCONFIG_FILE and FONTCONFIG_PATH honoured; no build path compiled in | b, user 2026-12-05 | the same rules on every OS; packages do not take the distro's fontconfig rules | user |
| D186 | OPENSSLDIR, ENGINESDIR, MODULESDIR of zig-openssl on linux and macOS | a ★ neutral non-existent paths /zig-libs/<dir>/ssl and /zig-libs/<dir>/lib/{engines-3,ossl-modules}, as the Windows configure prefix: CA certificates only through SSL_CERT_FILE/SSL_CERT_DIR, the config only through OPENSSL_CONF; b conda-style $PREFIX/ssl relocated by conda (a build path in the archive, frozen into each linked .so); c the system /etc/ssl (loads the distro's openssl.cnf); d a source patch finding the CA file at run time | a, my default 2026-12-05 (tls porter's pick) | relocatable, nothing loaded from the system; the consumer (r-zig) sets SSL_CERT_FILE to <env>/ssl/cacert.pem (D181). libcurl then builds --without-ca-bundle --without-ca-path --with-ca-fallback, so OpenSSL's defaults (SSL_CERT_FILE) apply | my default |
| D187 | Where zig-openssl (and so zig-libcurl) finds CA certificates on linux and macOS when SSL_CERT_FILE and SSL_CERT_DIR are unset. r-zig cannot export SSL_CERT_FILE (its R-D62/R-D63: R exports nothing); R itself sets CURLOPT_CAINFO (its patch 0011), so this is for packages (curl, openssl, httr2, gert) | a system bundle first, then $CONDA_PREFIX/ssl/cacert.pem (r-zig's proposal, like Go and rustls); b ★ a patch in zig-openssl's default verify paths: $CONDA_PREFIX/ssl/cacert.pem (conda's ca-certificates, D181) first, then the first existing system bundle (linux /etc/ssl/certs/ca-certificates.crt, /etc/pki/tls/certs/ca-bundle.crt, /etc/ssl/ca-bundle.pem, /etc/pki/tls/cacert.pem, /etc/ssl/cert.pem, then the directory /etc/ssl/certs; macOS /etc/ssl/cert.pem); c no patch, packages need SSL_CERT_FILE | b, user 2026-12-05 | the same trust on every machine when the env is active; the system's when CONDA_PREFIX is unset (R started by path). Amends D186: the neutral OPENSSLDIR stays for openssl.cnf and modules; Windows unchanged | user |
| D188 | zig's own libc headers come before -isystem dirs: for macOS lib/zig/libc/include/any-darwin-any has zlib.h 1.2.12 and iconv.h, for linux glibc's iconv.h; CMake passes imported targets (ZLIB::ZLIB, Iconv::Iconv) as -isystem, so a recipe compiled against zig's zlib.h (gfx porter: libpng on osx-64, `pngpriv.h:1027 The include path of <zlib.h> is incorrect`) | a ★ CMAKE_NO_SYSTEM_FROM_IMPORTED ON in the four unix CMake toolchain files (imported include dirs as -I); b per recipe (-DCMAKE_NO_SYSTEM_FROM_IMPORTED=ON, what the libpng port did first and keeps: harmless); c a wrapper change | a, my default 2026-12-05; zig-toolchain 0.2.0 build 2 (unpublished build 1 not rebuilt under its name, S7-F7) | one place; pkg-config consumers get -I already. Windows files unchanged (zig ships no zlib.h for mingw). rzig's -idirafter for zig-libs has the same effect for R packages on macOS (told to r-zig) | my default |
| D189 | zig-libffi (new, 3.8.3, glib needs it) | patch 0001 puts libffi's _WIN32 FlushInstructionCache branch before __GNUC__'s __clear_cache (zig has no __clear_cache for aarch64-windows: `lld-link: undefined symbol: __clear_cache`); run_exports `upper_bound="x"` (libffi's ABI has been stable since 3.4; others use x.x); a new smoke tests/smoke/libffi.c (ffi_call with mixed args, struct return, variadic, a closure through its trampoline). zig-pixman gets tests/smoke/pixman-v2.c (its four-thread test through pthreads on unix; pixman.c untouched) | as listed, gfx porter's picks, my default 2026-12-05 | the patch is the MSVC build's call, fit for upstream | my default |
| D190 | Where zig-libiconv's iconv.h goes on linux and macOS, after r-zig's correction (2026-12-05, rzig compiler.zig envFlags at 3861e56): on unix rzig passes the env's include dirs as plain -I after the package's flags (-idirafter is its Windows rule only), so zig-libs' headers win for packages; D184's "packages keep the system <iconv.h>" does not hold by itself | a a subdirectory on unix (include/libiconv/iconv.h, iconv.pc Cflags -I${includedir}/libiconv); b ★ plain include/ on every OS, as published for Windows | b, user 2026-12-05. Amends D184: on unix R packages also compile against GNU libiconv's iconv.h (libiconv_* names), as with conda-forge's libiconv today; a package calling iconv() needs libiconv's symbols at link or load time (r-zig's side). zig-libiconv still defines only libiconv_* names. Also corrects D188's note: rzig's -I for zig-libs on unix puts zig-zlib's zlib.h before zig's darwin copy, so packages are not affected there | user |
| D191 | PCRE2's JIT (off on Windows so far, Rtools45 parity; R uses it for perl=TRUE when present, as CRAN's linux and macOS R and conda-forge's pcre2 do) | a ★ JIT on for all six; b off for all six; c on for unix only | a, user 2026-12-05; zig-pcre2 build 2 (build 1 was copied by the glib porter, so no same-name rebuild) | the same regex engine and speed as CRAN's unix R on every OS; JIT builds for all four unix targets and runs on x86_64-linux (text porter's side test); aarch64-macos uses Apple's W^X calls | user |
| D192 | zig-icu (new, 78.3; r-zig links conda-forge's icu 78) | data packaging static (libicudata.a holds the full data; no ICU_DATA, no data file); ICU's own library names without its static `s` prefix: unix -licuuc -licui18n -licudata, Windows -licuuc -licuin -licudt (r-zig's Windows ICU_LIBS and Rtools45's); icu-uc.pc Cflags -DU_STATIC_IMPLEMENTATION on every OS and Libs -lc++ (and -ladvapi32 on win-*); no Python (`ac_cv_prog_PYTHON=`); patch 0001 replaces <tzfile.h> on macOS (zig has none) with Apple's TZDIR /var/db/timezone/zoneinfo and TZDEFAULT /etc/localtime; a native ICU build with zig cc/c++ for the data tools | as listed, icu porter's picks, my default 2026-12-05 | the names R's Windows link line already uses; nothing compiled in that points at a build path (strings) | my default |
| D193 | Our unpublished omega builds in r-zig's local universe channel on delta (its feat-just-works P31) | a ★ push final ones now (not ones still being rebuilt under the same name), announce the build strings to r-zig, `sync`/`rm` after the publish; b only CI-green artifacts; c none | a, user 2026-12-05; first push 2026-12-06: zlib _2, zstd, xz, bzip2, brotli, libdeflate, libiconv _1, openssl _2, libpng _1, freetype _2, harfbuzz _2, six subdirs each (66 files) | r-zig's build-16 rzig work (T9) tests against them | user |
| D194 | Which zig builds libs-zig-pixi in development (r-zig's P28: development on upstream zig, conda-forge zig once per wave; unified plan P38) | a ★ adopt for development: omega/local builds run upstream ziglang 0.17.1 (ZIG_BIN, the upstream-zig env), CI's published leg keeps conda-forge zig once per wave, the upstream-zig leg stays the gated check; b adopt fully (publish upstream-zig builds); c keep conda-forge zig here | a, user 2026-12-06 (in this session; the same as P38, which the user approved in r-zig's just-works dialogue the same day: switch after slice 7 is published) | slice 7 finishes and publishes as built now; then the default dev zig becomes upstream, D11's both-zigs rule stays until r-zig's cut 3 | user |
| D195 | libcurl on unix (net porter) | macOS: patch 0001 adds CURL_MACOS_COPYPROXIES (default ON; build.sh sets it OFF on osx-*): curl's CMake otherwise needs SystemConfiguration/CoreFoundation/CoreServices (no SDK, D172) only for Curl_macos_init's SCDynamicStoreCopyProxies (NAT64 priming of IPv4 literals); IPv6 stays on (alternatives: IPv6 off; a zig-c-ares recipe; the SDK). HAVE_PIPE2=0 on macOS (zig's headers mark pipe2/dup3 as macOS 27.0; curl's -Werror=partial-availability caught it). LDAP off on unix (no OpenLDAP in the zig-* set; Windows keeps wldap32). libpsl.pc carries -DPSL_STATIC on every OS (meson writes it only on Windows; one .pc shape) | as listed, my default 2026-12-06 (net porter's picks) | loses only NAT64 priming on macOS; Windows unchanged | my default |
| D196 | zig-glib (new, 2.88.4) | macOS needs zig-libiconv (zig's libSystem.tbd has no iconv_open and zig ships no libiconv.tbd; glib-2.0.pc gets -liconv on macOS only; linux uses glibc's iconv, Windows glib's win_iconv); intl: glibc's on linux, proxy-libintl 0.5 STUB_ONLY on macOS and Windows (a second source; libintl.a + -DG_INTL_STATIC_COMPILATION); compiled-in dirs under the neutral /zig-libs/<dir>/ (GIO_MODULE_DIR overrides); macOS: Carbon/Cocoa off (no SDK): user dirs, content types, app info, notifications, settings backend, network monitor and g_utf8_collate fall back to the generic ones; build-time header shims (arpa/nameser.h, resolv.h, fstab.h, sys/xattr.h; never installed) because zig's darwin libc lacks them while libSystem has the functions; a second meson cross file with subsystem='macos', kernel='xnu', objc; Windows patch 0001 stubs gio's UWP package parser (zig's MinGW headers have no WinRT headers) | as listed, my default 2026-12-06 (glib porter's picks) | the generic GLib backends; nothing loaded from the system | my default |
| D197 | zig-fontconfig on unix (D185 implemented) | patch 0003 renamed (quiet fallback and generic aliases on every OS, Windows objects unchanged); new 0005: `<dir prefix="conda">fonts</dir>` (relative to $CONDA_PREFIX, skipped when unset) and on linux only $XDG_CACHE_HOME/fontconfig as cache; compiled-in config dir the neutral /zig-libs/<dir>/etc/fonts (probed, never exists); aliases the Windows D152 list everywhere (sans -> Arial, Liberation Sans, Arimo, Helvetica, DejaVu Sans ...); macOS dirs D185's three (no MobileAsset dirs); new smokes fontconfig-v2.c and cairo-v2.c for unix (Windows keeps its published ones). zig-cairo on unix: FreeType, fontconfig, image, recording, PNG, PDF, PS, SVG, script; no Quartz (macOS, no SDK) and no Xlib/XCB (r-zig builds R --with-x=no); bin/cairo-trace and lib/cairo/ tracers removed | as listed, my default 2026-12-06 (cairo porter's picks) | one fallback config on every OS; R's quartz() device does not use cairo | my default |
| D198 | zig-pango (new; R's cairo device on unix links pango, pangocairo, pangoft2) | 1.58.3 static (first built as 1.57.1; 1.58.3, released 2026-12-04 with out-of-bounds write fixes #901/#902, built in a separate tree with only the sha256 changed and both patches unchanged, all six pkgtest2 pass, .pc differs only by Version and the higher glib >= 2.88 / harfbuzz >= 11.0 minimums that ours meet, S7-F31; switched, 1.57.1 removed from the local channel); fontconfig/FreeType backend and cairo on every OS, pangowin32 (DirectWrite) also on Windows, no CoreText on macOS; patch 0001 makes Pango's Apple-framework dependency conditional on CoreText (no SDK, D172); patch 0002 drops <initguid.h> from pangowin32's DirectWrite file (384 GUIDs were defined twice, there and in gio); --wrap-mode=nofallback; neutral /zig-libs/<dir> prefix (only two deprecated functions read it; PANGO_SYSCONFDIR/PANGO_LIBDIR override); pangowin32.pc adds -ladvapi32 (registry calls); bin/ removed; introspection, docs, tests, sysprof, libthai, Xft off | as listed, my default 2026-12-06 (pango porter's picks) | the same backend as linux on macOS; R's devices use pangocairo with fontconfig | my default |
| D199 | System libraries in unix .pc files that the build systems leave out (their probes link against zig's libc stubs, and zig adds libm, libpthread and libdl to every glibc link): libtiff no -lm, libwebp no -lm/-pthread, libxml2 no -ldl although libxml2.a calls dlopen (glibc 2.17 has it in libdl) | a ★ keep the build systems' output (as zstd and xz, S7-F15); b add them on linux with close-pc --libs (a new build number) | a, my default 2026-12-06 | they matter only to a non-zig linker against glibc < 2.34; r-zig links with zig everywhere. Revisit if a non-zig consumer appears | my default |
| D200 | zig-ncurses' terminfo database (R's readline console on unix; in a bare container without terminfo R would fall back to dumb mode) | a system dirs plus a few compiled-in fallbacks; b system dirs only (built as ncurses _0); c ship a database found through $CONDA_PREFIX | user 2026-12-06: "Ship a database, but make it independent of conda-forge, should work for standalone and wheel". Implemented as: a broad set of common terminal entries compiled into libncursesw.a (--with-fallbacks), generated by a tic built natively from the same ncurses source with zig cc (no conda-forge at build or run time, no path); lookup TERMINFO, TERMINFO_DIRS, ~/.terminfo, system dirs, then the compiled-in entries; zig-ncurses build 1 | works with no env, no CONDA_PREFIX, no system database (standalone tree, wheel) | user |
| D201 | zig-ncurses and zig-readline (new; r-zig's small base needs readline) | ncurses 6.6 wide-char only (libncursesw, panelw, menuw, formw), no libtinfo split (readline links -lncursesw; option: --with-termlib if anything needs -ltinfo), -DNCURSES_STATIC in ncursesw.pc on every OS (needed for MinGW dllimport; a no-op elsewhere), cf_cv_ar_flags=-crv (no timestamps), build-machine generators with zig cc, a build-time <sys/ttydev.h> shim on macOS, terminfo layout per OS (mixed case on linux, hex dirs on macOS/Windows), Windows term driver; readline 8.3 with the six official patches (as unified diffs) and patch 0007 (file-scope struct winsize for MinGW), readline.pc Requires ncursesw; both on all six subdirs (D182) | as listed, my default 2026-12-06 (term porter's picks) | r-zig's build.zig must link -lncursesw with -lreadline (or use readline.pc) | my default |
| D202 | ICU for R on Windows and macOS: our zig-icu, or the operating system's (Windows icu.dll, macOS libicucore; R itself calls nine collation functions; just-works fork review) | a ★ the same zig-icu on every platform (text sorts the same everywhere); b the system ICU on Windows and macOS, zig-icu on linux only | a, user 2026-12-06 (in r-zig's just-works fork: "Ship the same ICU everywhere"); also from that review: zlib, libdeflate, bzip2, xz, zstd stay static C libraries (Zig's std cannot compress xz/zstd/bzip2; its deflate is 2-3x slower than libdeflate) | packages that link ICU (stringi, Cairo, ...) need more than collation, so zig-icu keeps the full data (libicudata.a 33 MB); a collation-only data set for R alone is a possible later size cut | user |
| D203 | Tcl/Tk for R's tcltk add-on (D183 revisited for wave 17). Facts given: about 11 recipes (Tcl, Tk, ~9 X11 client libraries for linux: xorgproto, libXau, libXdmcp, libxcb, libX11, libXext, libXrender, libXft, libXss), linux-only X11 recipes need a third alignment group; Tcl alone enables almost nothing for R (tcltk links both); conda-forge's Tk on linux brings a second (shared) fontconfig/freetype into R's process (no ABI clash: C only; r-zig keeps zig-libs symbols local) and keeps a conda-forge library under R; macOS Aqua Tk needs Apple's SDK | a zig Tcl+Tk, X11 linux-only, macOS conda-forge Aqua tk; b keep conda-forge Tk for now, revisit after the CRAN-demand libraries; c also macOS Tk via X11 (XQuartz) | b, user 2026-12-06 | the CRAN-demand libraries first | user |
| D204 | zig-fftw 3.3.10 on unix | the Windows configure options on every OS (threads combined, our malloc, SSE2/AVX/AVX2 or NEON for double and float); `-lm` kept in the .pc (upstream Libs.private), no -lpthread; fftw_import_system_wisdom() keeps upstream's /etc/fftw/wisdom* on unix (alternatives: a neutral path or $CONDA_PREFIX by patch) | as listed, my default 2026-12-06 (fftw porter's picks) | what every distro's FFTW does; only read when a program calls that function | my default |
| D205 | The geo stack on unix (zig-sqlite, zig-geos, zig-onetbb, zig-proj, zig-gdal, build 2) | sqlite's test file compile-options.h lists MUTEX_W32 under _WIN32, else MUTEX_PTHREADS; sqlite3.pc gets upstream's -lm -ldl -lpthread on linux; onetbb's archive is libtbb.a on unix (tbb12 only on Windows); tbb.pc keeps upstream's output (no -lpthread/-ldl, D199); proj: on unix CMake wrote zig-cache libc++ archive paths into proj.pc's Libs.private (a build path), build.sh drops `-l/...` words and adds -lc++; gdal: options and driver set exactly Windows' (118 features on, 57 off, the same on all six), so no network drivers and no libcurl on any OS (GDAL_USE_EXTERNAL_LIBS=OFF; enabling curl would change Windows), plugin path as upstream; no geos-config or gdal-config scripts on any OS (the .pc is the interface; r-zig asked how sf/terra configure finds them on unix) | as listed, my default 2026-12-06 (geo porter's picks) | Windows .pc byte-identical to universe; archives differ only by the compiler ident | my default |
| D206 | The data group on unix (zig-libsodium, zig-oniguruma, zig-jq, zig-libxslt, zig-libaec, zig-hdf4, zig-hdf5, zig-netcdf, build 1) | hdf5's H5Tinit.c for unix: real H5detect output generated once per target and committed (pregen/<dir>/H5Tinit.c by pregen/gen-unix.sh; x86_64 linux native, aarch64 linux under qemu, macOS from the same-arch linux run with the macOS type sizes: int_fast16/32 2/4 bytes, arm64 long double = double), 217 static assertions compile per target, the hdf5-v2 smoke checks types against <float.h> (a later native macOS run on omicron confirms); HDF5's plugin dir the neutral /zig-libs/<dir>/lib/hdf5/plugin (HDF5_PLUGIN_PATH only); TRY_RUN answers from the test sources; libsodium with pthreads on unix (upstream default), -DSODIUM_STATIC/-DONIG_STATIC in every .pc; jq: ac_cv_lib_m_pow10=no (zig's glibc stub has pow10, its headers no longer declare it); hdf4 bundled XDR; hdf4 patches 0002 (aarch64 machine section, LE conversion, LP64 nclong, unix headers; comment-line edits only, so Windows objects keep their __LINE__) and 0003 (C-only CMake projects: macOS has no install_name_tool); libaec patch 0001 (Ninja target-name clash on unix) | as listed, my default 2026-12-06 (data porter's picks) | Windows .pc identical to universe; hdf4 x86_64 <-> aarch64 file round trip OK under qemu | my default |
| D207 | The math group on unix (zig-gmp, zig-mpfr, zig-glpk, zig-nlopt, zig-gsl, zig-udunits2, build 1) | gmp generic C (--disable-assembly) on every OS as Windows (asm/fat are 2.5-3x faster but did not link into a linux shared object: R_X86_64_PC32 against __gmp_binvert_limb_table; a later option with --with-pic and a macOS run); gmp.h's __GMP_CFLAGS lost its -ffile-prefix-map=<build path> on every OS (the published Windows gmp.h carries a build path: pkgtest checks archives, not headers); udunits2 finds its database relative to its module (dladdr on unix, GetModuleFileName on Windows) with a neutral fallback; glpk's POSIX code on unix, __WOE__/-luser32 Windows only; .pc files we write carry configure's LIBS (glpk -lm, udunits2 -ldl) | as listed, my default 2026-12-06 (math porter's picks) | Windows .pc files identical except gmp.h's one cleaned line | my default |
| D208 | How zig-poppler finds poppler-data on linux and macOS (pdftools calls set_poppler_data on Windows/macOS but relies on the compiled-in dir on linux) | a $CONDA_PREFIX fallback (patch 0003, as first built); b ★ embed poppler-data in libpoppler (works standalone and in wheels, no path); c no default, r-zig makes pdftools set it on linux too | b, user 2026-12-06; a trial in a separate tree measures size and effort first (all six or unix only) | the same "independent of conda, standalone and wheel" rule as D200 | user |
| D209 | zig-toolchain 0.2.0 build 3: the porters' build-time workarounds that belong in the toolchain | close-pc reads `name = value` variables (ICU) and turns absolute paths to libc++.a/libc++abi.a/libunwind.a in Libs (CMake's implicit C++ libraries, PROJ) into -lc++; the unix activation exports ASMFLAGS like CFLAGS (Windows unchanged); the Apple CMake files name the no-op strip wrapper as CMAKE_INSTALL_NAME_TOOL (C++ CMake projects need one at configure); not yet: the macOS C++20 <cfloat> fix (-D__need_float_float=, needs testing across recipes) and -Werror=unguarded-availability-new (may break recipes) | as listed, my default 2026-12-06; unit tests 36/36 and the recipe test pass on omega | recipes keep their own workarounds for now (harmless); unpublished build 2 not rebuilt under its name | my default |
| D210 | ICU data for R itself (fork measurement: R calls nine collation functions; a collation-only data build is 3.4 MB vs 33 MB, sort keys identical over 1,650 locales x 8 settings) | a ★ a second, collation-only data library inside zig-icu that only R links (ICU_DATA_FILTER_FILE v1.json from r-zig's just-works/icusize; all locales, unihan root order), full data unchanged for packages through icu-uc/icu-i18n; b the full data for R too | a, user 2026-12-06 (in r-zig's just-works fork); zig-icu build 1; names and .pc for R go into CONTRACT.md | R's own size; packages unaffected | user |
| D211 | The net2 group on unix (zig-libpq _2, zig-libssh, zig-libgit2, zig-hiredis, zig-libzmq, zig-mariadb-connector-c, zig-libarchive, _1) | TLS through zig-openssl on unix, no CA path compiled in (D187); libpq: LDAP Windows-only (no OpenLDAP recipe), socket dir upstream /tmp, service file under the neutral /zig-libs/<dir>/etc/postgresql; mariadb: plugin dir neutral /zig-libs/<dir>/lib/mariadb/plugin (MARIADB_PLUGIN_DIR overrides), socket /tmp/mysql.sock, no gssapi/npipe/shmem plugins on unix; libssh and libgit2 keep upstream's system config paths (/etc/ssh, /etc gitconfig); libgit2 on unix: -iquote/-I so neither glibc's obsolete <regexp.h> nor zig's darwin zlib.h shadows (another -isystem case of D188), iconv off on macOS (as linux/Windows); libzmq: epoll/kqueue, ipc:// on for unix; libarchive: OpenSSL on linux, CommonCrypto on macOS (upstream's choice; no RIPEMD-160 there), unix builds wait for zig-lz4 (trial without lz4 passes) | as listed, my default 2026-12-06 (net2 porter's picks) | Windows packages byte-identical to universe (archives included) | my default |
| D212 | Where poppler-data is embedded (D208) | a ★ all six, the Windows temp-file path checked by a real Windows run before shipping (the PR CI's Windows test jobs run the smoke natively; it fails loudly if the path does not work); b linux and macOS only; c all six without waiting | a, user 2026-12-06; design A of the trial: poppler-data's 263 files zlib-compressed in a table generated at build time by embed-data.zig, served through one open helper, set_data_dir wins; +4.8 MB per libpoppler.a; patch 0003 replaces the CONDA_PREFIX patch; zig-poppler build 2 | the same behaviour on every OS, standalone and wheel | user |
| D213 | Names of zig-icu's collation-only data (D210) | a ★ lib/libicudata-coll.a (Windows libicudt-coll.a) and one icu-coll.pc with no Requires (never pulls the full data); b icu-uc-coll.pc + icu-i18n-coll.pc; c a second lib dir with the same library name (fragile -L order) | a, my default 2026-12-06 (icu porter's pick); data sources icu4c-78.3-data.zip (sha512 matches the release's SHASUM512.txt), filter icu-coll-filter.json = r-zig's v1.json; python now a build requirement of zig-icu (ICU's data build tool) | R's build links icu-coll on every OS | my default |
| D214 | The arrow group on unix (zig-abseil _2, zig-lz4, snappy, re2, utf8proc, thrift, simdjson, uriparser, mimalloc, protobuf _1, zig-arrow _2) | abseil patch 0002 (cctz's CoreFoundation zone lookup only when its header exists; TZ then /etc/localtime on macOS) and 0003 (randen per-processor flags without -Xarch_arm64, which zig passes to clang unparsed); mimalloc MI_LOCAL_DYNAMIC_TLS plus MI_TLS_MODEL_LOCAL on macOS (Arrow's own choice); protobuf ships native protoc and plugins in bin/ (no rpath, stripped with -s: unstripped, the linux protoc held 141 build-env paths; binary_relocation false: rattler-build's Mach-O relink needs install_name_tool); Windows-only system libs in win-* branches; zig-arrow: GIT_CEILING_DIRECTORIES=$(dirname $SRC_DIR), so Arrow's CMake no longer embeds the commit of whatever git repository surrounds the build dir (the published Windows builds carry libs-zig-pixi's merge commit 6742f5c as ARROW_GIT_ID; now empty, as in CRAN's tarball build; Windows config.cc.obj and ArrowOptions.cmake change) | as listed, my default 2026-12-06 (arrow porter's picks) | Windows archives otherwise identical to universe (mimalloc's options.c embeds __DATE__/__TIME__) | my default |
| D215 | #24's CI needs ~5.5 h on the Windows cross leg (all 75 recipes are new to universe; 51 built in the 240-min job limit, run 47698827527), and the publish run after its merge would build the same set (S7-F48) | a ★ publish in two stages: merge #22 and #23, publish (that run builds the 33 recipes #23's run built in 92 min), then #24's run builds only its own recipes, merge, publish; sharding stays a follow-up for the next full rebuild; b shard the cross and test legs by dependency layer (shard 2 takes shard 1's channel artifact) before any publish; c raise the job limit to 360 min (GitHub's hosted maximum; the estimate already passes it with the tests) | a (two-stage publish), user 2026-12-07 | a needs no workflow change and uses runs that already fit; b is the lasting fix, needed when a toolchain bump rebuilds everything | user |
| D216 | r-consumer's r-zig pin after r-zig build 15 (universe 2026-12-07, run 47829411011: SEC-1 fix; r-zig deletes build 14 after our confirmation) | ★ a pin r-zig-slim/toolchain *_15 on #23 (the next merge, so main and the first D215 publish test against it); b keep *_14 until #24 | b in effect: the pin is on #24 only (user, 2026-12-07: #23 merged green with *_14 rather than rerun its CI); r-zig keeps build 14 until #24 merges | the job must test what users get, and *_14 is about to disappear (r-consumer would fail to solve) | my default (agreed with r-zig-pixi-ed, S7-F39) |
| D217 | #24's rerun after the first publish builds 43 recipes: about 250-280 min on the win-64 cross leg (limit 240) and about 177 min of win-64 tests (step limit 180) (S7-F48) | a raise the limits (cross 330, test job 330, test step 300 min); b let the rerun try; c shard the legs: plan splits each leg's list by estimated minutes (MINUTES table in plan-recipes.py) into a build-order prefix for a new cross-a job and the rest for cross, which takes cross-a's channel artifact (channel-a-<subdir>-<env>) and uploads the usual channel-<subdir>-<env>; test runs two jobs per leg, each testing every other package | c, user 2026-12-08 (I recommended a) | lasting: a full rebuild (76 recipes, ~386 estimated win-64 minutes) splits into 195 + 191, under 240; downstream jobs unchanged | user |

## Findings

**S7-F1 V. r-zig's constraints (r-zig-pixi-ed, 2026-12-05, build16 at
12792de).**
- C++ on linux: until now every C++ compile and link uses gcc's
  libstdc++ (zigbuild/tools/rzig/libstdcxx.zig). Replaced by D170: r-zig
  makes libc++ rzig's linux default in the wave that takes our first
  linux C++ libraries, with today's libstdc++ path as an opt-in.
- Floors: rzig and build.zig target `<arch>-linux-gnu.2.17` (the env
  also carries sysroot_linux-* 2.28, but the compile target is 2.17);
  macOS `MACOS_MIN=13.0` on both arches (rzig's verify checks every
  Mach-O at or below it). zig itself needs macOS 15 to run; that is not
  a target floor.
- What r-zig changes on unix (its side, scheduled with this slice):
  R_ZIG_LIBS in Rcmd_environ/etc/Renviron (today Windows only,
  verify-tree.sh:453-468, build.zig:2987ff zigLibsTriple), rzig's
  `-I <zig-libs> -> -idirafter` rule (compiler.zig:900ff, Windows-tested
  only), the conda-forge/system opt-in switch, stress/packages.tsv
  sysreq columns (today zig-*@windows and conda-forge names
  @linux/@macos), stress.R:628ff.
- r-zig's linux tree privatizes curl, openssl, nghttp2, libpsl,
  libssh2, the krb5 set and fontconfig today (13 libraries, its F77-F80);
  static zig-* would remove that renaming (a later slice).

**S7-F2 V. What is Windows-only in this repo today (main dc965eb).**
- toolchain/: target.zig knows only the two mingw triples (`all`,
  `fromSubdir`); share/ has a CMake toolchain file and a meson cross file
  per mingw triple; activate.sh maps only win-64/win-arm64 and sets
  ZIG_LIBS_PREFIX to `<host>/Library/zig-libs/<zig triple>`;
  recipes/zig-toolchain/build.sh links `<triple>-<tool>` only for the
  mingw triples; build.zig installs only their share files.
- Every library recipe picks `zt` from win-64/win-arm64 and installs to
  `Library/zig-libs/${{ zt }}`; some choose Windows-only backends
  (Schannel in zig-libcurl, Win32/DirectWrite in zig-cairo, CNG in
  zig-libarchive, the Windows fallback config in zig-fontconfig).
- CI (build.yml): cross and test matrices list win-64 and win-arm64;
  plan-recipes.py and the publish guard know those subdirs.

**S7-F3 V. zig-toolchain 0.2.0 build 1 on omega (2026-12-05,
~/libs/b-unix/tc.log).** `zig build test`: 35/35. The recipe test (all
passed) adds, for the four unix triples: C and C++ hello programs link as
ELF x86_64/aarch64 and Mach-O x86_64/aarch64 (`zig-toolchain
obj-machine`); the x86_64-linux-gnu.2.17 programs run on omega (the C++
one with zig's libc++) and reference no glibc symbol version above 2.17;
`-E -dM` shows `__PIC__ 2` for both linux triples; an archive of a
Mach-O object made by `aarch64-apple-darwin-ar` has a `__.SYMDEF` symbol
table (llvm-ar chooses the darwin format from the first member), a linux
one does not; no `windres`, `dlltool` or `rc` links exist for the unix
triples; `zig-toolchain configure` gives `--host=aarch64-apple-darwin
--prefix=/zig-libs/aarch64-macos`; the activation maps win-64,
linux-aarch64 and osx-64 to their wrappers, sub-prefix and DESTDIR
(`/h/Library/zig-libs/x86_64-windows-gnu`, `/h/zig-libs/aarch64-linux-gnu`,
`/h/zig-libs/x86_64-macos`).

**S7-F4 V. zig-zlib build 2 for six subdirs on omega (2026-12-05,
~/libs/b-unix/zlib-<subdir>.log).** All six build and pass pkgtest2:
linux-64 smoke links as ELF, links into a shared object and runs (OK);
linux-aarch64 ELF and shared object, not run (x86_64 host); osx-64 and
osx-arm64 Mach-O, not run; win-64 and win-arm64 PE, not run. The first
attempt failed to parse: a minijinja map literal in a plain YAML scalar
(`{"win-64": ...}`) needs the whole value in single quotes. Recipe
context pattern (for every port): `zt` (the -target, with floor) and
`zdir` (the directory) as quoted map literals over target_platform, `sub`
with `Library/` only for win-*. The Windows variant hashes are unchanged
(zig_00866d4, zig_1ed7dd2; only _1 -> _2), so D178 holds.

**S7-F5 V. The Windows zlib build 2 against the published build 1.**
Headers, zlib.pc and LICENSE are byte-identical; libz.a differs in a few
bytes per object, the compiler ident `clang version ... (...
llvmdev-feedstock <commit>)`. Cause: the build env resolved conda-forge's
newer zig 0.17.1 build (zig_linux-64 32b9b41_1, zig_impl 409414a_1; the
published one used fa519dd_0 / 0addc32_0). The build env's zig is pinned
by version only (variants.yaml `zig`), so every rebuild picks
conda-forge's newest build of it; not caused by this slice. (The first
five differing bytes of each object were checked to be in the ident
string, V; that no other byte differs is I.)

**S7-F6 V. zig-openssl 3.6.0 build 2 on six subdirs (tls porter,
omega ~/libs/b7-tls/logs/).** Configure targets linux-x86_64,
linux-aarch64, darwin64-x86_64-cc, darwin64-arm64-cc with the Windows
options (no-shared no-module no-capieng no-tests no-docs zlib, asm on);
pkgtest2 passes on all six (linux-64 smoke ran OK). macOS needs no Apple
framework (CCRandomGenerateBytes is in libSystem). libcrypto.pc on linux
carries `-ldl -pthread`. Offline chain test (in-memory TLS 1.3, P-256
root -> intermediate -> leaf): no env -> verify error 20; SSL_CERT_FILE
= root -> OK; unrelated CA or missing file -> 20; SSL_CERT_DIR hashed ->
OK; OPENSSL_CONF MaxProtocol TLSv1.2 -> TLSv1.2 (the config is read);
strace with no env opens only /zig-libs/x86_64-linux-gnu/ssl/* (ENOENT),
nothing under /etc/ssl. Windows _2 keeps the variant hashes; .pc files
and headers equal universe's _1; archives differ by the compiler ident
(S7-F5).

**S7-F7 V. A stale shared rattler cache again (S5-F18), and the local
universe channel (2026-12-05, omega ~/libs/b-unix/mirror*.log).** zig-zlib
build 2 had been built once under the old test file name, then rebuilt
under the same file name; the shared ~/libs/rattler-cache kept the first
package (rattler warned "hash mismatch ... Invalid package in layer",
then ran the old test: `zig-libs-tests/pkgtest.zig ... FileNotFound`).
Rule for porters: a private RATTLER_CACHE_DIR per tree (s7 BRIEF). With
one, a win-64 build of zig-libpng with `-c http://100.65.33.53:18750/universe`
(r-zig's local copy of universe on delta, its feat-just-works P31) in
place of prefix.dev took zig-zlib zig_00866d4_1 from it and passed
pkgtest. Nothing of ours is pushed to that channel (a user decision
first).

**S7-F8 V. zig-libpng 1.6.54 build 1, zig-pixman 0.46.4 build 1, zig-libffi
3.8.3 build 0 on six subdirs (gfx porter, omega ~/libs/b7-gfx/logs/).**
pkgtest2 passes on all six; linux-64 smoke programs run (libffi's closure
through the static trampoline, pixman's four-thread composites). libpng:
-DPNG_FRAMEWORK=OFF (libpng's CMake builds png.framework on Apple), SSE2
on x86_64 and NEON on aarch64 on every OS; libpng16.pc `-lpng16 -lz -lm`,
Requires zlib. pixman: MMX/SSE2/SSSE3 on x86_64, A64 NEON on aarch64
(assembles for aarch64-macos and -linux); linux pixman-1.pc has
`-pthread` in Cflags and Libs, macOS only in Libs (meson's output).
libffi: unix64.S+win64.S on x86_64 unix, sysv.S on aarch64; trampolines
static on linux, mmap on osx-64, trampoline table on osx-arm64; libffi.pc
is the same on every OS (no -lpthread, as upstream). Windows: libpng .pc
identical to universe, archives differ by the compiler ident; pixman's
whole Library/ tree identical. libtool's shared-library probe prints
`version '.2.17' in target triple ... is invalid` (harmless; it only sets
shared search paths).

**S7-F9 V. zig-openssl final (D187 patch, two revisions; tls porter,
logs/tlstest3.log).** patches/0001-default-ca-paths.patch, inside `#if
!defined(_WIN32)` (Windows x509_def.obj byte-identical): default CA file
$CONDA_PREFIX/ssl/cacert.pem when it exists, else the system list; the
default dir /etc/ssl/certs only in the system case. Tests: CONDA_PREFIX
root-CA env -> OK with zero /etc/ssl/certs lookups; no env -> the system
bundle opened (test CA rejected, correct); SSL_CERT_FILE wins over
CONDA_PREFIX both ways; SSL_CERT_DIR and OPENSSL_CONF honoured. Left as
upstream: with SSL_CERT_FILE set and no CONDA_PREFIX, /etc/ssl/certs is
still the default dir.

**S7-F10 V. zig-nghttp2 1.68.0 build 1 and zig-libssh2 1.11.1 build 1 (net
porter, ~/libs/b7-net/logs/).** pkgtest2 on all six; linux-64 runs (libssh2
shows OpenSSL engine, zlib, ssh-ed25519, curve25519-sha256, aes256-gcm).
nghttp2.pc keeps -DNGHTTP2_STATICLIB on every OS (empty NGHTTP2_EXTERN on
unix). libssh2: Windows system libs in its .pc only on win-* (its CMake),
test `--require -lws2_32` through a `winreq` context only for win-*; no
compiled-in path. Windows .pc/headers identical to universe; archives
differ by the compiler ident and the 4-byte .debug$S aux checksum.

**S7-F11 V. zig-icu 78.3 build 0 on six subdirs (icu porter, omega
~/libs/b7-icu/logs/).** libicuuc, libicui18n (Windows libicuin), libicudata
(33 MB, full data; Windows libicudt), libicuio; pkgtest2 --libcxx: 310-497
std::__1, 0 __cxx11 symbols; linux-64 smoke (a "de" collator compare and
a ucnv conversion) links into a shared object and runs ("ICU 78.3", OK).
On macOS pkgtest2's --unique-c-symbols failed only because Mach-O spells
clang's helper `___clang_call_terminate` (extra underscore): fixed in
tests/pkgtest2.zig (both spellings exempt; with it both osx subdirs pass).
ICU writes `name = value` in its .pc; close-pc wants `name=value`, so
build.sh normalises them first (follow-up: close-pc could accept the
spaced form). MinGW: MINGW_MOVEDLLSTOBINDIR=NO, and pkgdata's empty
LIBPREFIX gives icudt.a, renamed to libicudt.a.

**S7-F12 V. zig-libiconv 1.17 _1, zig-expat 2.7.3 _2, zig-pcre2 10.47 _1,
zig-fribidi 1.0.16 _2, zig-libunistring 1.4.1 _1 (text porter,
~/libs/b7-text/logs/).** pkgtest2 on six subdirs each; Windows .pc files,
headers and llvm-nm symbol tables identical to universe. libiconv.a
defines only libiconv_* (no plain iconv/iconv_open/iconv_close) on every
OS, upstream's default. libunistring compiled against zig-libiconv's
iconv.h (-H in live builds) and references only libiconv_*; threads posix
on unix (weak), windows on win-*; libunistring.pc gets -lpthread on linux
only. fribidi: -DFRIBIDI_LIB_STATIC only on Windows (upstream's meson and
header use it only there). Side test with -idirafter (moot after D190):
on aarch64-macos zig's own iconv.h has plain names and zig ships no
libiconv .tbd, so a package using the system <iconv.h> cannot link
-liconv there; on linux mixing -I and -idirafter objects that share an
iconv_t segfaults.

**S7-F13 V. zig-freetype 2.14.1 _2 and zig-harfbuzz 12.3.0 _2 (font porter,
~/libs/b7-font/logs/).** pkgtest2 on six subdirs; linux-64 smokes link
into shared objects and run. freetype needs no Apple framework (no ftmac
code compiled). harfbuzz references no C++ runtime symbol (meson links it
as C): its test keeps `--forbid -lstdc++ --forbid -lc++` on every OS, so
it is not the first libc++ library on linux (zig-icu is). Windows
archives byte-identical to universe's build 1 (only the test file
differs: pkgtest2.zig).

**S7-F14 V. zig-zlib _2 rebuilt cleanly on omega (2026-12-06) with
zig-toolchain _2 and a private cache, all six pkgtest2 pass; the
earlier _2 files (built before the pkgtest2 rename) are in
~/libs/b-unix/old-zlib/.**

**S7-F15 V. zig-zstd 1.5.7, zig-xz 5.8.2, zig-bzip2 1.0.8, zig-brotli 1.2.0,
zig-libdeflate 1.25, all build 1 (compress porter,
~/libs/b7-compress/logs/).** pkgtest2 on six subdirs each; Windows .pc
files identical to universe, archive members differ only in the compiler
ident and its COFF section checksum. zstd: on x86_64 unix CMake assembles
huf_decompress_amd64.S with ASMFLAGS (not CFLAGS), and zig cc emits DWARF
by default, so the archive held rattler-build_ build paths (pkgtest2 check
3); build.sh exports ASMFLAGS="${CFLAGS}" for non-win targets (the Windows
object has no path, kept unchanged). zstd and xz .pc carry no -pthread
(CMake found pthread in zig's libc). Follow-ups for the next toolchain
build: the activation exports ASMFLAGS too (any CMake recipe with .S
files), and close-pc accepts `name = value` lines (ICU's .pc, S7-F11).

**S7-F16 V. PR #20 CI green on real runners (run 47584883787).** zlib's
smoke ran natively on macos-15-intel (`zlib-smoke-x86_64 ran: OK`),
macos-15 (aarch64, OK), ubuntu-24.04-arm (OK) and ubuntu-latest (OK);
r-consumer ALL_PASS on win-64 and win-arm64; alignment over six subdirs
ok.

**S7-F17 V. zig-libidn2 2.3.8 _1, zig-libpsl 0.21.5 _2, zig-libcurl 8.18.0
_3 on six subdirs (net porter, ~/libs/b7-net/logs/).** libcurl on unix:
OpenSSL, no compiled-in CA bundle or path, CA fallback on; HTTP/2, SFTP/
SCP, IDN, PSL, zlib, zstd, brotli as Windows. Offline curl test (local
openssl s_server, root -> intermediate -> leaf): CONDA_PREFIX with the
root CA -> 0/200; nothing set -> 60 (system bundle opened); unrelated or
missing env bundle -> 60; SSL_CERT_FILE wins either way; CAINFO/CAPATH
report (none); strace opens only <env>/ssl/cacert.pem or
/etc/ssl/certs/ca-certificates.crt. Windows .pc and headers identical to
universe; libpsl.a byte-identical; libidn2/libcurl objects differ only by
the compiler ident. Note: a CMake/configure function probe on macOS links
against zig's libSystem stubs and can enable functions newer than 13.0
(pipe2); suggestion for the toolchain: `-Werror=unguarded-availability-new`
in the macOS wrappers.

**S7-F18 V. The shared zig cache on omega deadlocked (2026-12-05 ~19:13).**
About 40 parallel `zig cc` links in the glib build waited in
locks_lock_inode_wait: two processes each held a READ flock on a file in
~/libs/zig-cache/h/ the other wanted to WRITE (net porter's /proc/locks
dump). Killed and rerun; porters now use private zig caches (s7 BRIEF).
Cause looks like zig's cache lock upgrade under many processes (I).

**S7-F19 V. zig-glib 2.88.4 _0 (glib porter, ~/libs/b7-glib/logs/).**
pkgtest2 on six subdirs (linux-64 smoke ran: GHashTable, printf, a GObject
type, UTF-8 checks); static glib, gobject, gmodule, gthread, gio,
girepository; glib-mkenums and glib-genmarshal kept (Python, for pango's
meson). glib-2.0.pc has -latomic on every OS (meson's probe; harmless with
zig), no -ldl on linux. Four subdirs used zig-pcre2 build 1 (static, so
the package is unaffected).

**S7-F20 V. zig-fontconfig 2.17.1 _1 and zig-cairo 1.18.6 _1 (cairo porter,
~/libs/b7-cairo/logs/).** linux-64 fontconfig smoke in a temp HOME: no
config file, no stderr, scans ~/.fonts, ~/.local/share/fonts,
/usr/local/share/fonts, /usr/share/fonts, $CONDA_PREFIX/fonts; cache only
under $XDG_CACHE_HOME; strace shows no /etc/fonts access. cairo smoke:
PNG round trip exact, "sans-serif" -> DejaVu Sans via cairo-ft, PDF/SVG/
PS/script written. Windows fontconfig and cairo packages byte-identical
to universe's (every file).

**S7-F21 V. zig-pango 1.57.1 _0 on six subdirs (pango porter,
~/libs/b7-pango/logs/).** pkgtest2 passes on all six (0 duplicate C
symbols after patch 0002); linux-64 smoke in a temp HOME: default and
fontconfig font maps give "sans 12" -> DejaVu Sans 12, "Hello zig"
renders (366 inked pixels), Hebrew RTL and Latin LTR directions right.
pango.pc etc. require only zig-libs modules; Windows pangocairo.pc adds
pangowin32 and -lgdi32.

**S7-F23 V. Native macOS run of every slice-7 package before the hosted
round (2026-12-06, omicron: arm64, macOS 26.4.1; x86_64 under Rosetta).**
Each package's recipe test command (rendered, context substituted) linked
its smoke program on omega against an osx-arm64 and an osx-64 env made
from r-zig's local channel (micromamba --platform); omicron then ran the
52 Mach-O programs, each in a temp HOME and XDG_CACHE_HOME with
CONDA_PREFIX unset: 52 OK, 0 failed (zlib, zstd, xz, bzip2, brotli,
libdeflate, libiconv, expat, pcre2 with JIT, fribidi, libunistring,
libpng, pixman, libffi, openssl, nghttp2, libssh2, libidn2, libpsl,
libcurl, freetype, harfbuzz, icu, fontconfig, cairo, glib). So pcre2's JIT
works under Apple's W^X on arm64, libffi's trampoline-table closures run,
fontconfig's compiled-in fallback finds fonts on macOS, cairo renders. pango 1.57.1 added later the same day: 2/2 OK (pangocairo renders text through the fontconfig fallback on macOS), so 54/54 for every library R links.
Scripts: omega ~/libs/maccheck*.sh, omicron ~/libs7-check/macrun.sh,
results ~/libs7-check/run.log.

**S7-F24 V (r-zig's report, 2026-12-06).** r-zig's Windows stress shard
core-01 (110 top CRAN/Bioconductor targets, main 3861e56, our 42
published Windows zig-* from the local channel): 107 ok; rjags needs JAGS
(not built), FNN a makefile race, rhdf5filters a makefile calling `gcc`;
no failure came from a zig-* library.

**S7-F25 V. zig-libjpeg 9f _1, zig-libwebp 1.6.0 _1, zig-libtiff 4.7.1 _2
(with libtiffxx, --libcxx: 18 std::__1, 0 __cxx11), zig-libxml2 2.12.10 _2
on six subdirs (img porter, ~/libs/b7-img/logs/).** pkgtest2 passes on
all six; linux-64 smokes run. libjpeg's published smoke includes
<windows.h> unconditionally, so unix uses a new libjpeg-v2.c. libxml2's
-DLIBXML_STATIC is written by configure for MinGW only and read only
under _WIN32: the test requires it on win-* only (`winreq`). libxml2
compiles against zig-libiconv's iconv.h (libiconv_* undefined, D190); its
default catalog is the neutral file:///zig-libs/<dir>/etc/xml/catalog
(XML_CATALOG_FILES overrides), as the published Windows build. Windows
.pc files and headers identical to universe; libtiff and libxml2 archives
byte-identical, libjpeg and libwebp differ only by the compiler ident.
All 24 packages pushed to r-zig's local channel.

**S7-F26 V. zig-ncurses 6.6 _0 and zig-readline 8.3 _0 on six subdirs (term
porter, ~/libs/b7-term/logs/).** pkgtest2 passes on all six; linux-64
smokes run (ncurses with its own TERMINFO entry; readline from a file with
editing keys, history and `!!` expansion). libreadline.a includes the
history objects (upstream), so the test checks `readline` and `history`
as separate closures. ncurses _0 has no compiled-in database (system dirs
only); superseded by build 1 (D200).

**S7-F27 V. zig-ncurses 6.6 build 1 with compiled-in terminfo (D200; term
porter, ~/libs/b7-term/logs/).** tic and infocmp are built natively from
the same source with zig cc and generate fallback.c with 36 entries: dumb,
ansi, vt100, vt102, vt220, linux, xterm, xterm-color, xterm-16color,
xterm-256color, xterm-direct, screen, screen-256color, tmux,
tmux-256color, tmux-direct, rxvt, rxvt-256color, putty, putty-256color,
konsole, konsole-256color, gnome-256color, vte-256color, alacritty,
kitty, foot, wezterm, st-256color, contour, ghostty, iTerm2.app, nsterm,
cygwin, mintty, ms-terminal (aliases such as iterm2, Apple_Terminal
answer too). ncurses 6.6 has `ghostty` but no `xterm-ghostty` (Ghostty's
own TERM; Ghostty ships its own terminfo), no rxvt-unicode, and calls
kitty's entry `kitty`. Lookup order (ncurses source): TERMINFO,
~/.terminfo, TERMINFO_DIRS, system dirs, then the compiled-in entries
(the smoke shows a TERMINFO entry wins). With system dirs hidden (an
LD_PRELOAD shim; omega forbids user namespaces) setupterm("xterm-256color")
succeeds with 256 colors and strace shows no system terminfo opened.
Cost: libncursesw.a +0.5 MB (macOS) to +1.7 MB (linux-aarch64); a linked
program carries about 0.5 MB. zig-readline 8.3 stays build 0 (it holds no
ncurses objects). Pushed to r-zig's local channel.

**S7-F28 I (flang-pixi via r-zig, 2026-12-06), for the D194 switch to
upstream zig.** flang-pixi now builds with the ziglang.org 0.17.1 archive
and keeps conda-forge's zig as a once-per-wave check (zig_source=conda);
its defaults equal zig-toolchain's (glibc 2.17, <arch>-windows-gnu,
baseline CPU, no UBSan; its macOS floor is 11.0, ours 13.0). Upstream
zig's own Mach-O linker exports ___dso_handle and __mh_dylib_header from
every dylib (conda-forge's zig avoids it with a patch); static archives
are not affected, so our packages are not, but any dylib or executable
we link on macOS after the switch needs an `nm -gU` check (flang links
libomp through ld64.lld). We do not read flang's zig-toolchain.txt. Also (flang-pixi, 2026-12-06): upstream zig rejects `--exclude-libs` (conda-forge's zig drops it), so flang's shims drop it; zig-toolchain's flags.zig drops other options zig rejects but not this one: add it before the D194 switch. Correction (slice8 S8-F15, 2026-12-09): both zig 0.17.1 builds, conda-forge's too, reject it on every target; zig-toolchain build 4 drops it.

**S7-F29 V (r-zig's Windows stress, 2026-12-06).** r-zig's stress env had
listed only 42 of our 69 published win-64 packages (hand-kept subset), so
CRAN's Cairo first linked against conda-forge's cairo and failed (GDI
symbols); with every published zig-* in the env, Cairo installs and loads
on win-64 against zig-cairo _1 (link: -lcairo -lgdi32 -lmsimg32 -ldwrite
from Cairo's own Makevars.win). arrow (zig-arrow and its closure, via
pkg-config) and RMySQL (zig-mariadb-connector-c) also install there.

**S7-F30 V (r-zig's Windows stress round, 2026-12-06, main 3861e56, win-64).**
Five shards of 110 top CRAN/Bioconductor targets: 525 of 550 ok; with all
71 published zig-* in the env from core-03 on (install 9 s). No failure
came from a zig-* library; zig-cairo (Cairo), zig-arrow (arrow as a
dependency and as a target via pkg-config: arrow_table smoke ok) and
zig-mariadb-connector-c (RMySQL) confirmed. The failures are makefiles
naming gcc/ar, Rust, a makefile race, and two missing libraries, our
demand list: JAGS (rjags) and libltdl (Rgraphviz's bundled graphviz on
Windows; low priority).

**S7-F31 V. zig-pango 1.58.3 _0 on six subdirs (trial tree ~/libs/b7-pango2,
2026-12-06).** Only the tarball sha256 changes in the recipe; patches 0001
(1-line offset) and 0002 apply; pkgtest2 passes on all six (linux-64 smoke
runs; 0 duplicate symbols). Two build chains unpacking the same new
tarball into one src_cache at once collide (`failed to rename ...
Directory not empty`): start parallel chains only after the source is
cached.

**S7-F32 I (just-works fork, 2026-12-06; user decision recorded there).**
libcurl stays in base R as our static zig-libcurl; no Zig download module
until the Zig 0.18 wave (Zig's std.http cannot do https through a proxy
and has no connect timeout). R's own code uses http, https, ftp and file
URLs, HTTP/2 multiplexing, cookies and netrc, no Kerberos or SSH.
zig-libcurl on unix has no krb5/GSSAPI, c-ares or libev; it keeps
libssh2 (SFTP/SCP) and libidn2/libpsl, which packages (curl, httr2,
gert's users) expect, as Windows has since slice 3.

**S7-F33 V. zig-fftw 3.3.10 _1 on six subdirs (fftw porter,
~/libs/b7-fftw/logs/).** pkgtest2 passes on all six; the linux-64 smoke
runs with AVX2 codelets. fftw3l is x87 80-bit on x86_64, IEEE binary128
in software on linux-aarch64 (715 calls to __addtf3 and friends, much
slower), and equal to double on osx-arm64 and win-arm64. FFTW detects
NEON on linux-aarch64 with a SIGILL probe whose ARMv7 word decodes as a
harmless AArch64 instruction (I; the CI arm runner confirms the plan).
Windows archives byte-identical to universe's build 0, compiler ident
included (the published build already used today's zig build).

**S7-F34 V (r-zig's Windows stress "fixset" run, 2026-12-06).** New
library demand: gpgme for rhdf5 (Bioconductor; blocks h5mread,
HDF5Array, GSVA, glmGamPoi): its Windows makefile hard-codes Rtools'
static libcurl list including -lgcrypt -lgpgme -lgpg-error; rzig stops
at -lgpgme. Open library demands from the Windows rounds: JAGS (rjags),
libltdl (Rgraphviz), gpgme (rhdf5; with libgcrypt and libgpg-error).

**S7-F35 V. A CI leg failed on a download (PR #22, cross linux-aarch64,
2026-12-06).** rattler-build could not fetch
https://ftp.gnu.org/pub/gnu/libiconv/libiconv-1.17.tar.gz after 3
retries; every build before it in the leg passed. zig-libiconv,
zig-libunistring and zig-libidn2 had one URL; they now list
ftpmirror.gnu.org and mirrors.kernel.org too (zig-gmp, mpfr, glpk, gsl,
readline already list a mirror).

**S7-F36 V. The geo stack on six subdirs (geo porter, ~/libs/b7-geo/logs/).**
30/30 builds pass pkgtest2; linux-64 smokes run (sqlite with compile
options, geos C and C++, onetbb, PROJ EPSG:4326 -> 3857, GDAL 166
drivers with GPKG/GTiff/GeoJSON/OSR, GDAL_DATA and PROJ_DATA unset);
--libcxx: 0 __cxx11, 41-45k std::__1 in GDAL's closure. Follow-up for the
toolchain: close-pc could drop `-l/<abs>/libc++*.a` words itself (any
CMake project that writes CMAKE_CXX_IMPLICIT_LINK_LIBRARIES into a .pc).
GDAL prints "Cannot find gdalvrt.xsd / tms_NZTM2000.json" without
GDAL_DATA (not embedded; share/gdal is shipped).

**S7-F37 V. The pdf, data and math groups on six subdirs (porters'
logs in ~/libs/b7-{pdf,data,math}/logs/).** lcms2, openjpeg, poppler
(--libcxx: 2515 std::__1, 0 __cxx11), poppler-data; libsodium,
oniguruma, jq, libxslt, libaec, hdf4, hdf5, netcdf; gmp (+gmpxx), mpfr,
glpk, nlopt, gsl, udunits2: pkgtest2 passes on all six; linux-64 smokes
run (poppler renders "Hello Poppler" with Splash; poppler-data gives CJK
text with the CONDA_PREFIX fallback). Windows archives byte-identical to
universe for lcms2, openjpeg, poppler, libsodium, oniguruma, jq, libxslt;
others differ only by the compiler ident (netcdf's derror.c also embeds
__DATE__/__TIME__, as published). Toolchain bug found: on macOS with
-std=c++20+, `<cmath>` then `<cfloat>` leaves DBL_MAX etc. undefined
(clang reports __has_feature(modules); zig's darwin math.h includes
<float.h> with __need_infinity_nan and libc++'s guard blocks the rest);
-D__need_float_float= works around it (zig-poppler, osx-* only; sent to
r-zig). Toolchain follow-ups collected for zig-toolchain build 3: export
ASMFLAGS (S7-F15); close-pc accepts `name = value` (S7-F11) and drops
`-l/<abs>/libc++*.a` (S7-F36); CMAKE_INSTALL_NAME_TOOL for the Apple
CMake files (hdf4); the macOS C++20 float.h fix; macOS
-Werror=unguarded-availability-new and the glibc stub-probe pitfall
(pipe2, pow10). Porter rule: on cleanup kill the zig processes
themselves, not only the build script (a killed parent left zig holding
cache locks, S7-F18 again with a private cache).

**S7-F38 V (r-zig's decision B16-D69, 2026-12-06).** On unix rzig ships
generic `*-config` shims (gdal-config, geos-config, later others) on R
CMD's PATH, answering --cflags/--libs/--version/--prefix/--datadir from
pkg-config over zig-libs; we ship no *-config scripts (D205). gdal.pc
carries prefix, libdir, includedir, datadir=${prefix}/share/gdal and the
version; geos.pc names the C API libraries (-lgeos_c -lgeos). share/gdal
matters: gdalvrt.xsd and tms_*.json are not embedded (S7-F36).

**S7-F39 V. Audit for r-zig's SEC-1 (an empty element in a search path
when a variable is unset; r-zig's etc/ldpaths made LD_LIBRARY_PATH end
in ":", so the loader searched the current directory).** Our packages
cannot do this: the only activation script, zig-toolchain's (build env
only), sets PKG_CONFIG_LIBDIR to one directory and builds no
LD_LIBRARY_PATH, DYLD_*, PATH or rpath value; the library packages ship
static archives, .pc files and data only (no activation scripts, no
shared objects, no rpath; close-pc rejects an absolute -Wl,-rpath, and
zig-ncurses builds with --disable-rpath). Checked 2026-12-06 with grep
over toolchain/share, toolchain/src and every recipe's build.sh.

**S7-F40 V. zig-icu 78.3 build 1 (icu porter, ~/libs/b7-icu/logs/).**
libicudata-coll.a 3.40 MB vs libicudata.a 33.1 MB on linux-64; a static
program with R's calls shrinks from 36.5 to 6.6 MB; the fork's
sortkeys.c over 1,650 locales x 8 settings on a 100k-line sample: 0
differing rows between the two data archives; the new icu-coll.c smoke
(R's nine calls, de, de phonebook, sv, ja, zh, root) runs on linux-64.

**S7-F41 V. zig-libpq, libssh, libgit2, hiredis, libzmq,
mariadb-connector-c on six subdirs (net2 porter, ~/libs/b7-net2/logs/).**
linux-64 smokes run (hiredis: SSL context from OpenSSL's default verify
paths; libgit2: https openssl, ssh libssh2; mariadb: OpenSSL 3.6.0, 8
built-in plugins); libzmq --libcxx: 0 __cxx11. Windows archives
byte-identical to universe (compiler ident included).

**S7-F42 I (r-zig just-works, 2026-12-06).** Rgraphviz on Windows needs
only libltdl's headers (libltdl/lt_system.h) on the default include path,
not the library (it builds its bundled libltdl with --disable-ltdl);
with that header added it installs and loads. Open demands: JAGS (rjags),
gpgme (rhdf5), libltdl headers (Rgraphviz).

**S7-F43 V. The arrow group on six subdirs (arrow porter,
~/libs/b7-arrow/logs/).** 66/66 builds pass pkgtest2 with zig-toolchain
_3; linux-64 smokes run; --libcxx: 0 __cxx11 everywhere (arrow's closure
61,660 std::__1 symbols on linux-64). protobuf-v2 runs the package's own
protoc (libprotoc 29.5) and regenerates the .pb files byte for byte;
arrow-pool.cpp (C++20, linked by hand: arrow's recipe test has no smoke,
slice4 D143) reports the mimalloc pool and runs on linux-64, links on the
other five. macOS executables load only libSystem, minos 13.0, no rpath.
Toolchain follow-ups: -Xarch_<arch> flags reach clang unparsed; shipped
executables need -s (pkgtest checks archives only, not executables).

**S7-F44 V. zig-poppler and zig-poppler-data build 2 with embedded data
on six subdirs (pdf porter, ~/libs/b7-pdf/logs/).** linux-64 smoke: CJK
text with no data dir and no CONDA_PREFIX, no opener error;
set_data_dir to a missing dir gives no text ("Missing language pack"),
to the real data gives it back. Windows: data files served through
delete-on-close zpd*.tmp files in %TEMP% (no tmpfile()); the smoke fails
on missing text, any zig-poppler error, or a leftover zpd*.tmp; its first
real run is the PR CI's windows-latest and windows-11-arm jobs (the gate
of D212). Windows variant hashes change (poppler-data's version enters
the hash). Pushed to r-zig's local channel.

**S7-F45 V. First native macOS and Windows test rows of the stack (PR #22
run 47651399667, #23 run 47655700633, 2026-12-06).** (1) macOS: the C++
smokes of zig-icu and zig-libtiff (libtiffxx) linked, then aborted with
`dyld: Library not loaded: @rpath/libc++.1.dylib`. Cause: conda-forge's
macOS zig carries the opt-in patch Lld.zig-prefer-shared-libcxx; its
activation sets ZIG_LIBCXX=shared whenever CONDA_BUILD is set, as in
rattler-build's test env, so `-lc++` linked the env's shared libc++
(no rpath). Not a package defect: a consumer's link (no CONDA_BUILD)
gets zig's static libc++, as omega's cross links and the omicron run
(S7-F23) did. Fix: pkgtest2 removes ZIG_LIBCXX from the smoke links'
environment. (2) Windows: zig-ncurses' smoke failed on `tigetnum(cols)
= 120`: with --enable-term-driver the console driver reports the real
console width, so cols cannot tell the TERMINFO entry from the compiled-in
one; the smoke now checks a capability no driver adjusts. (3) #22's
linux-aarch64 leg failed again on the ftp.gnu.org download (its branch
predates the mirrors of S7-F35; the mirror commit goes into #22 too).

**S7-F46 V. Second native macOS run on omicron (2026-12-06), the recipes
ported after S7-F23.** Same method (rendered recipe test commands linked
on omega against osx envs from r-zig's local channel; programs run on
omicron, x86_64 under Rosetta, temp HOME, no CONDA_PREFIX): 106/106 OK
for 49 packages x 2 subdirs, incl. gdal, proj, geos, onetbb, hdf5 (the
pregenerated macOS H5Tinit.c type info, D206), netcdf, icu and icu-coll,
poppler and poppler-data (CJK with set_data_dir; harness needed PREFIX
and the sqlite smoke's ../../recipes include), protoc --version
(libprotoc 29.5), arrow's closure members, mimalloc, libpq, libgit2,
mariadb, libzmq, ncurses, readline, fftw. With S7-F23: every library R
links and every ported recipe ran natively on macOS arm64 and x86_64.

**S7-F47 V. zig-ncurses _1 corrupts the heap on Windows when a
compiled-in entry is released (PR #23 run 47698828743, 2026-12-06).**
With the S7-F45 smoke fix the Windows legs reached step 2 of the ncurses
smoke for the first time and died without output: win-64 exit 116
(0x74, low byte of 0xC0000374 heap corruption), win-arm64 exit 9 (low
byte of 0xC0000409 fast-fail). Repro on delta's win2025 VM with a copy
of the smoke that prints a checkpoint to stderr before each step (built
on omega against the _1 package, -O2 and -O0 -g): both stop inside the
second `del_curterm(cur_term)`, after `setupterm("xterm-256color")`
loaded the compiled-in entry. Cause, upstream ncurses 6.6: the term
driver (`--enable-term-driver`, our Windows build only) takes a fallback
entry by struct assignment (`tinfo/tinfo_driver.c:186`,
`TerminalType(termp) = *fallback;`), so the terminal shares the
library's static tables, and `del_curterm()` frees them with
`_nc_free_termtype2()`. The path without the driver (`lib_setup.c:982`,
Linux and macOS) makes a deep copy with `_nc_copy_termtype2()`. A real
defect for consumers: on Windows the compiled-in entries are the normal
source (no terminfo database), so any program that releases its
terminal (del_curterm, endwin paths) would crash. Fix: patch
0001-term-driver-copy-fallback-entry.patch makes the same deep copy;
zig-ncurses build 2 on all six subdirs (D174: one build number per
package; the unix builds are unchanged in behaviour). To report upstream
(bug-ncurses) after the publish.

**S7-F48 V. #24's CI does not fit the job limits (run 47698827527,
2026-12-06).** The planner selects every recipe not on universe; with
#24 every Windows-only recipe is ported, so all 75 are new (#23's run:
33). Windows cross legs build them one after another at about 4-5 min
each (arrow 17 min, gdal 20 min): cross win-64 was cancelled at the
240-min job limit after 51 recipes, so the win-64 test, r-consumer and
alignment rows failed for lack of its artifact; the win-arm64 test step
hit its 180-min limit. Not a package defect. The publish run after the
merge would select the same set. Decision D215.

**S7-F49 V. The first D215 publish did not upload (main run 47850568667,
2026-12-07).** Every job of #23's merge run passed, and the publish job
was skipped: CONDA_PUBLISH was set at 15:11:46Z, after the run was created
(15:09:32Z), and a run reads `vars` as they were when it was created. The
dispatch queued after the variable was set (47851072447) would have
published; I advised cancelling it, wrongly assuming the push run's publish
job would see the variable. Rule (as the workflow comment says): set
CONDA_PUBLISH, then dispatch; never count on a run created before the
variable. Republish: a new dispatch on main (it rebuilds the same 33
recipes, ~3 h).

**S7-F50 V. First D215 publish done (dispatch run 47908187922 on main
65e8017, 2026-12-08).** Every job passed; the publish job uploaded and
verified 199 of 199 files (34 linux-64, 33 on each other subdir:
#22 and #23's recipes). Checked independently: each file downloads; the
shard index of each subdir names every package at once, and `pixi
search` on universe resolves the new builds (zig-ncurses zig_77b86c6_2
linux-64 and zig_9ab543b_2 win-arm64, zig-zlib zig_5129797_2 osx-64,
zig-glib zig_dc453ba_0 linux-aarch64). The full repodata.json lagged:
regenerated at 00:23:55Z, 24 min after the upload, then served with
max-age=1800; at 00:35Z it listed all 199. A check right after a publish
reads the shards (what pixi and rattler-build use), not repodata.json.
