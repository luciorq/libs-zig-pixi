#!/usr/bin/env bash
# ncurses' own autotools configure + make (D1), static only (D3), into the
# sub-prefix (D2), through `zig-toolchain configure` (slice2 D104). The
# wide-character libraries (ncursesw, panelw, menuw, formw) and their
# headers and .pc files only.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-ncurses: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-ncurses: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# configure's prefix (zig-toolchain configure: --prefix=/zig-libs/<dir>)
p="/zig-libs/$(basename "$z")"

# The terminfo search list compiled in (after TERMINFO, TERMINFO_DIRS and
# ~/.terminfo): the system databases only, never a build or env path.
# The default directory (TERMINFO in the library) is the system's too.
# The database layout follows the system's: one-letter directories on
# linux (d/dumb), hex directories on macOS (64/dumb, Apple's
# /usr/share/terminfo) and Windows (case-insensitive file systems).
# ncurses reads only the layout it was built for; configure cannot probe
# it when cross-compiling.
os_opts=()
case "${target_platform}" in
  linux-*)
    os_opts+=(--with-terminfo-dirs=/etc/terminfo:/lib/terminfo:/usr/share/terminfo:/usr/lib/terminfo
      --with-default-terminfo-dir=/usr/share/terminfo --enable-mixed-case) ;;
  osx-*)
    os_opts+=(--with-terminfo-dirs=/usr/share/terminfo
      --with-default-terminfo-dir=/usr/share/terminfo --disable-mixed-case) ;;
  win-*)
    # no system database on Windows: the console driver (term-driver)
    # serves the Windows console, TERMINFO/TERMINFO_DIRS a database
    os_opts+=(--enable-term-driver --enable-sp-funcs --disable-mixed-case) ;;
esac

# Compiled-in terminal entries (--with-fallbacks; slice7 D200): the
# library carries these descriptions, so a standalone or wheel install with
# no database at all still knows the common terminals. ncurses 6.6 looks
# at them last: setupterm (lib_setup.c) and the Windows term-driver
# (tinfo_driver.c) call _nc_fallback2 only when the database search
# (TERMINFO, ~/.terminfo, TERMINFO_DIRS, the compiled-in dirs; enum
# DBDIRS in term_entry.h) did not find the name. Names as ncurses'
# misc/terminfo.src spells them (a fallback matches any alias of an
# entry). Not in ncurses' database, so not here: rxvt-unicode,
# rxvt-unicode-256color (urxvt ships its own entry), xterm-kitty (ncurses
# names it kitty; kitty sets TERMINFO to its own copy).
fallbacks="dumb,ansi,vt100,vt102,vt220,linux,xterm,xterm-color,xterm-16color,xterm-256color,xterm-direct"
fallbacks="${fallbacks},screen,screen-256color,tmux,tmux-256color,tmux-direct"
fallbacks="${fallbacks},rxvt,rxvt-256color,putty,putty-256color,konsole,konsole-256color"
fallbacks="${fallbacks},gnome-256color,vte-256color,alacritty,kitty,foot,wezterm,st-256color,contour,ghostty"
fallbacks="${fallbacks},iTerm2.app,nsterm,cygwin,mintty,ms-terminal"

# The fallback sources are generated at build time by ncurses' own tic and
# infocmp (MKfallback.sh: tic compiles misc/terminfo.src into a temporary
# directory, infocmp -E writes each entry as C). They run on the build
# machine, so they are built natively from this same source with zig cc
# (as zig-icu builds its data tools), never taken from the host or
# conda-forge. The target's CC, CFLAGS, ... are the cross ones, so the
# native configure gets its own.
mkdir -p _native && (
  cd _native
  env -u CPPFLAGS -u LDFLAGS -u CXX -u CXXFLAGS -u PKG_CONFIG_LIBDIR \
    CC="${zig_bin:-zig} cc" AR="${zig_bin:-zig} ar" RANLIB="${zig_bin:-zig} ranlib" \
    CFLAGS="-O1 -g0" CONFIG_SITE=/dev/null PKG_CONFIG=false \
    ../configure --without-shared --with-normal --without-debug \
      --without-cxx --without-cxx-binding --without-ada --without-tests \
      --without-manpages --disable-db-install --without-pkg-config \
      --enable-widec --disable-termcap --with-progs
  make -j"${CPU_COUNT:-2}" -C include
  make -j"${CPU_COUNT:-2}" -C ncurses
  make -j"${CPU_COUNT:-2}" -C progs tic infocmp
)
native_tic="${PWD}/_native/progs/tic"
native_infocmp="${PWD}/_native/progs/infocmp"
"${native_tic}" -V

# macOS: lib_baudrate.c includes <sys/ttydev.h> for the old tty speed
# indices (ospeed is a short, NCURSES_OSPEED_COMPAT, as in Apple's own
# ncurses); zig's darwin libc headers do not have that header. A build-time
# copy of its values (xnu bsd/sys/ttydev.h, the 4.4BSD numbering), never
# installed.
shim_cppflags=
case "${target_platform}" in
  osx-*)
    mkdir -p _shim/sys
    cat > _shim/sys/ttydev.h <<'H'
/* build-time shim for zig-ncurses: the old tty speed indices of xnu's
 * <sys/ttydev.h> (4.4BSD), which zig's darwin headers lack */
#ifndef _SYS_TTYDEV_H_
#define _SYS_TTYDEV_H_
#ifdef USE_OLD_TTY
#define B0 0
#define B50 1
#define B75 2
#define B110 3
#define B134 4
#define B150 5
#define B200 6
#define B300 7
#define B600 8
#define B1200 9
#define B1800 10
#define B2400 11
#define B4800 12
#define B9600 13
#define EXTA 14
#define EXTB 15
#define B57600 16
#define B115200 17
#endif
#endif
H
    shim_cppflags="-I${PWD}/_shim" ;;
esac

# --without-shared --with-normal: static archives only (D3).
# --without-progs --without-tests --disable-db-install --without-manpages:
#   the libraries only; no tic, no compiled terminfo database.
# --without-cxx-binding --without-ada: no C++ or Ada bindings.
# --without-termlib: the terminfo/termcap functions stay in libncursesw.a
#   (one archive, -lncursesw), what readline links.
# --disable-overwrite: headers under include/ncursesw/ (none in include/).
# --enable-pc-files: ncursesw.pc and friends, closed below.
# cf_cv_ar_flags=-crv: configure's first choice, -curvU, makes llvm-ar
#   write the build's time stamps and owner ids into the archives (U).
# --with-build-cc: ncurses builds generators (make_hash, make_keys) for
#   the build machine: zig cc, never the host's gcc.
mkdir -p _build && cd _build
CFLAGS="-O2 ${CFLAGS}" CPPFLAGS="${shim_cppflags}" zig-toolchain configure ../configure \
  --without-shared --with-normal --without-debug --without-profile \
  --without-progs --without-tests --without-manpages --disable-db-install \
  --without-cxx-binding --without-ada \
  --without-termlib --disable-termcap \
  --enable-widec --disable-overwrite \
  --enable-pc-files --with-pkg-config-libdir="${p}/lib/pkgconfig" \
  --disable-rpath \
  --with-build-cc="${zig_bin:-zig} cc" cf_cv_ar_flags=-crv \
  --with-fallbacks="${fallbacks}" \
  --with-tic-path="${native_tic}" --with-infocmp-path="${native_infocmp}" \
  "${os_opts[@]}"
make -j"${CPU_COUNT:-2}"
# every listed name became a compiled-in entry (MKfallback.sh writes one
# "/* <name> */" comment per entry; a name tic did not know fails infocmp)
n_want=$(echo "${fallbacks}" | tr ',' '\n' | wc -l)
n_got=$(grep -c '^static const TERMTYPE2 fallbacks\[' ncurses/fallback.c || true)
grep -q "^static const TERMTYPE2 fallbacks\[${n_want}\]" ncurses/fallback.c \
  || { echo "zig-ncurses: fallback.c does not hold ${n_want} entries (${n_got})" >&2; head -c 2000 ncurses/fallback.c >&2; exit 1; }
make install DESTDIR="${ZIG_LIBS_DESTDIR}"
cd ..

rm -f "$z"/lib/*.la
# the ncursesw6-config script (bin/) is a configure helper with absolute
# paths; pkg-config is the interface here
rm -rf "$z/bin" "$z/share"
[ -z "$(find "$z/lib" -maxdepth 1 \( -name '*.so*' -o -name '*.dylib' -o -name '*.dll*' -o -name 'libtinfo*' \))" ] \
  || { echo "zig-ncurses: unexpected library in $z/lib" >&2; ls -la "$z/lib" >&2; exit 1; }

# ncurses.h is installed as a symlink to curses.h; a copy instead (conda
# packages for Windows cannot carry symlinks; one shape on every OS)
h="$z/include/ncursesw"
if [ -L "$h/ncurses.h" ]; then
  rm "$h/ncurses.h"
  cp "$h/curses.h" "$h/ncurses.h"
fi
[ -z "$(find "$z" -type l)" ] \
  || { echo "zig-ncurses: symlinks left in $z" >&2; find "$z" -type l >&2; exit 1; }

# -DNCURSES_STATIC in ncursesw.pc (panelw, menuw and formw require it):
# without it ncurses_dll.h declares every function __declspec(dllimport)
# on Windows, and a static link fails (lld-link: undefined symbol
# __declspec(dllimport) setupterm). The macro does nothing elsewhere; one
# .pc shape on every OS.
sed -i 's/^Cflags: /Cflags: -DNCURSES_STATIC /' "$z/lib/pkgconfig/ncursesw.pc"
grep -q '^Cflags: -DNCURSES_STATIC ' "$z/lib/pkgconfig/ncursesw.pc" \
  || { echo "zig-ncurses: no Cflags line in ncursesw.pc" >&2; exit 1; }
for m in ncursesw panelw menuw formw; do
  zig-toolchain close-pc "$z/lib/pkgconfig/$m.pc"
done
install -Dm644 COPYING "$z/licenses/ncurses/COPYING"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
