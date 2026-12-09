# zig-toolchain activation (etc/conda/activate.d): the cross compiler
# variables for rattler-build's target_platform (win-64, win-arm64,
# linux-64, linux-aarch64, osx-64, osx-arm64). It does nothing when
# target_platform is unset or another subdir (a plain env).
#
#   CC CXX AR RANLIB    the <triple>-* wrappers
#   RC WINDRES DLLTOOL  the same, for a Windows target only
#   CFLAGS CXXFLAGS     -g0 -ffunction-sections -fdata-sections, and
#   (ASMFLAGS)          the same, linux and macOS only (CMake's ASM), and
#                       -ffile-prefix-map=$SRC_DIR=. when SRC_DIR is set
#   ZIG_LIBS_PREFIX     <host prefix>/Library/zig-libs/<dir> (Windows) or
#                       <host prefix>/zig-libs/<dir> (linux, macOS; slice7
#                       D168): where zig-* packages install and find each
#                       other (D2). <dir> is the zig triple without the
#                       floor (target.zig)
#   ZIG_LIBS_DESTDIR    <host prefix>/Library or <host prefix>: DESTDIR for
#                       an install into /zig-libs/<dir> (zig-toolchain
#                       configure's neutral --prefix)
#   PKG_CONFIG_LIBDIR   its lib/pkgconfig only (never the build machine's)
#   CMAKE_ARGS          the toolchain file, Ninja, Release, static, the
#                       sub-prefix as install prefix, IPO off. No
#                       CMAKE_PREFIX_PATH: the toolchain file's
#                       CMAKE_FIND_ROOT_PATH already finds libraries,
#                       headers and packages in the sub-prefix, and a
#                       prefix path would let find_program pick up
#                       <sub-prefix>/bin scripts (foo-config) on the host
#   ZIG_TOOLCHAIN_MESON_CROSS   the meson cross file (first used by zig-libpq)
#   ZIG_GLOBAL_CACHE_DIR  $LIBS_ZIG_CACHE when the recipe passes it (CI: one
#                       cache per job, kept between runs; slice2 D115),
#                       else under $SRC_DIR. Zig's cache is content
#                       addressed: it holds the target's C runtime and
#                       libc++, built once per cache instead of per recipe
#   ZIG_LOCAL_CACHE_DIR   under $SRC_DIR when set, so the recipe's own
#                       objects never come from or go to a shared cache
#   SOURCE_DATE_EPOCH   1700000000, or $ZIG_LIBS_SOURCE_DATE_EPOCH (slice8 D232;
#                       replaces rattler-build's own build-time value)
case "${target_platform:-}" in
  win-64) _zt_gnu=x86_64-w64-mingw32; _zt_zig=x86_64-windows-gnu ;;
  win-arm64) _zt_gnu=aarch64-w64-mingw32; _zt_zig=aarch64-windows-gnu ;;
  linux-64) _zt_gnu=x86_64-linux-gnu; _zt_zig=x86_64-linux-gnu ;;
  linux-aarch64) _zt_gnu=aarch64-linux-gnu; _zt_zig=aarch64-linux-gnu ;;
  osx-64) _zt_gnu=x86_64-apple-darwin; _zt_zig=x86_64-macos ;;
  osx-arm64) _zt_gnu=aarch64-apple-darwin; _zt_zig=aarch64-macos ;;
  *) _zt_gnu= ; _zt_zig= ;;
esac
if [ -n "${_zt_gnu}" ]; then
  _zt_root="${BUILD_PREFIX:-${CONDA_PREFIX}}"
  _zt_host="${PREFIX:-${CONDA_PREFIX}}"
  export ZIG_TOOLCHAIN_TARGET="${_zt_zig}"
  # One fixed build time for every recipe and OS (slice8 D232): clang (zig
  # cc) takes __DATE__/__TIME__ from it (zig-netcdf's derror.c), and
  # OpenSSL's util/mkbuildinf.pl:19 its "built on" line; without it both
  # changed on every build. rattler-build 0.80.2 sets SOURCE_DATE_EPOCH
  # in the build env itself, to the build's start time (a probe recipe
  # printed 1796822005 inside the script; the caller's value never
  # arrives), so `${SOURCE_DATE_EPOCH:-...}` would keep that and change
  # nothing: the activation overrides it. ZIG_LIBS_SOURCE_DATE_EPOCH, when
  # set (a recipe's build.script.env), picks another constant. 1700000000
  # (2023-11-14 22:13:20 UTC) is the value the repro audit tested (two
  # build paths, identical payloads); not 315532800 (1980-01-01, the zip
  # epoch), which a local time west of UTC renders as 1979, a date zip
  # and Python's zipfile refuse.
  export SOURCE_DATE_EPOCH="${ZIG_LIBS_SOURCE_DATE_EPOCH:-1700000000}"
  case "${_zt_zig}" in
    *-windows-gnu) export ZIG_LIBS_DESTDIR="${_zt_host}/Library" ;;
    *) export ZIG_LIBS_DESTDIR="${_zt_host}" ;;
  esac
  export ZIG_LIBS_PREFIX="${ZIG_LIBS_DESTDIR}/zig-libs/${_zt_zig}"
  export CC="${_zt_gnu}-cc" CXX="${_zt_gnu}-c++" AR="${_zt_gnu}-ar" RANLIB="${_zt_gnu}-ranlib"
  case "${_zt_zig}" in
    *-windows-gnu) export RC="${_zt_gnu}-windres" WINDRES="${_zt_gnu}-windres" DLLTOOL="${_zt_gnu}-dlltool" ;;
  esac
  _zt_flags="-g0 -ffunction-sections -fdata-sections"
  if [ -n "${SRC_DIR:-}" ]; then
    _zt_flags="${_zt_flags} -ffile-prefix-map=${SRC_DIR}=."
    export ZIG_GLOBAL_CACHE_DIR="${LIBS_ZIG_CACHE:-${SRC_DIR}/.zig-global-cache}"
    export ZIG_LOCAL_CACHE_DIR="${SRC_DIR}/.zig-local-cache"
  fi
  export CFLAGS="${_zt_flags}" CXXFLAGS="${_zt_flags}"
  # CMake's ASM language reads ASMFLAGS, not CFLAGS: without -g0 and the
  # prefix map, zstd's .S objects carried DWARF build paths (slice7
  # S7-F15). Not for Windows: its objects stay as published.
  case "${_zt_zig}" in
    *-windows-gnu) ;;
    *) export ASMFLAGS="${_zt_flags}" ;;
  esac
  export PKG_CONFIG_LIBDIR="${ZIG_LIBS_PREFIX}/lib/pkgconfig"
  export ZIG_TOOLCHAIN_MESON_CROSS="${_zt_root}/share/zig-toolchain/${_zt_gnu}.ini"
  export CMAKE_ARGS="-G Ninja -DCMAKE_TOOLCHAIN_FILE=${_zt_root}/share/zig-toolchain/${_zt_gnu}.cmake -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=${ZIG_LIBS_PREFIX} -DCMAKE_INSTALL_LIBDIR=lib -DBUILD_SHARED_LIBS=OFF -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=OFF"
fi
unset _zt_gnu _zt_zig _zt_root _zt_host _zt_flags
