#!/usr/bin/env bash
# Run rattler-build with a PATH that holds no undeclared build tool
# (slice11 D329, S11-F6). A build script's PATH is $BUILD_PREFIX/bin and
# $PREFIX/bin, then the caller's whole PATH: the pixi env (perl, pkgconf,
# cmake, openssl, sqlite3, conda-forge zig's wrappers, ...), the user's
# own tools and, on a runner, /usr/local/bin. A tool found there is
# outside the recipe's requirements and its hash (R15's class): the
# package depends on what the caller happens to have.
#
#   fence.sh <rattler-build arguments>
#
# LIBS_ZIG_FENCE=report: the build runs with
# PATH=<fence>:/usr/bin:/bin. <fence> holds one stub for every program of
# the caller's PATH outside /usr/bin, /bin, /usr/sbin and /sbin, and for
# the build tools of /usr/bin and /bin (the list below, with their triplet
# and versioned names). A declared
# tool comes first ($BUILD_PREFIX/bin), so a stub runs only for an
# undeclared one. It writes one line to $LIBS_ZIG_OUT/fence.log (tool,
# work dir, arguments) and runs the real program; it writes nothing to
# stdout or stderr, so the build sees the same output.
#
# LIBS_ZIG_FENCE=strict (the default, D332): the build runs with
# PATH=<fence-strict>, one link for every program of /usr/bin and /bin
# except the build tools in the list: an undeclared tool is absent, as
# on a host without it (a stub that fails would differ: CMake's
# FindPkgConfig stops on a pkg-config that is found but fails, and skips
# one that is absent). CMake also searches /usr/bin by itself, outside
# PATH: the fence covers PATH lookups only.
#
# git stays reachable in both modes: rattler-build runs it to fetch a git
# source (zig-libgifski's rust-ffmpeg-sys). GIT_CEILING_DIRECTORIES stops
# a build script's git (describe, log) at the work dirs, so it never
# reads a repository that holds $LIBS_ZIG_OUT.
set -euo pipefail
out=${LIBS_ZIG_OUT:?LIBS_ZIG_OUT is not set}
mode=${LIBS_ZIG_FENCE:-strict}
case "$mode" in report|strict) ;; *) echo "fence.sh: LIBS_ZIG_FENCE must be report or strict, not $mode" >&2; exit 2 ;; esac
rb=$(command -v rattler-build)
mkdir -p "$out/fence"
fence=$(cd "$out/fence" && pwd -P)
log=$(cd "$out" && pwd -P)/fence.log

# build tools a base system's /usr/bin may hold; base utilities (sh, sed,
# awk, grep, tar, install, ...) stay reachable
system_tools="pkg-config pkgconf perl python python3 bison yacc flex lex m4
gperf meson cmake ninja make gmake gcc g++ cc c++ cpp gfortran clang clang++
ld ar ranlib nm strip objcopy objdump as nasm yasm autoconf autoreconf
automake aclocal autopoint libtool libtoolize gettext msgfmt xgettext
patchelf install_name_tool zig cargo rustc swig doxygen xmllint xsltproc
curl wget git"

stub() { # <name> <real path>
  local f=$fence/$1 text
  text=$(cat <<STUB
#!/bin/sh
printf '%s\t%s\t%s\n' '$1' "\$PWD" "\$*" >> '$log'
exec '$2' "\$@"
STUB
)
  # rewritten only when its text changes
  if [ ! -f "$f" ] || [ "$(cat "$f")" != "$text" ]; then
    printf '%s\n' "$text" > "$f.tmp" && chmod +x "$f.tmp" && mv -f "$f.tmp" "$f"
  fi
}

declare -A listed=()
for n in $system_tools; do listed[$n]=1; done
# a listed tool, or a triplet or versioned name of one (CMake and
# configure look for x86_64-linux-gnu-gcc, gcc-15, python3.12,
# x86_64-linux-gnu-pkg-config, perl5.40, ...)
is_tool() {
  [ -n "${listed[$1]:-}" ] && return 0
  case "$1" in
    *-gcc|*-gcc-[0-9]*|gcc-[0-9]*|*-g++|*-g++-[0-9]*|g++-[0-9]*|*-c++|*-cc|*-cpp|cpp-[0-9]*) return 0 ;;
    *-gfortran|*-gfortran-[0-9]*|gfortran-[0-9]*|clang-[0-9]*|clang++-[0-9]*|*-clang|*-clang++) return 0 ;;
    *-ld|*-ld.*|ld.*|*-ar|*-gcc-ar*|*-ranlib|*-nm|*-strip|*-objcopy|*-objdump|*-as) return 0 ;;
    *-pkg-config|python3.[0-9]*|python2*|perl5*|cmake*|ctest|cpack|ninja*|meson*) return 0 ;;
  esac
  return 1
}
mkdir -p "$out/bld"
export GIT_CEILING_DIRECTORIES
GIT_CEILING_DIRECTORIES=$(cd "$out/bld" && pwd -P)

if [ "$mode" = strict ]; then
  sfence=$out/fence-strict
  mkdir -p "$sfence"
  sfence=$(cd "$sfence" && pwd -P)
  # links are made once per name; a name now in the list is removed
  for d in /bin /usr/bin; do
    for p in "$d"/*; do
      n=${p##*/}
      [ -x "$p" ] && [ ! -d "$p" ] || continue
      if [ "$n" != git ] && is_tool "$n"; then rm -f "$sfence/$n"; continue; fi
      [ -e "$sfence/$n" ] || [ -L "$sfence/$n" ] || ln -s "$p" "$sfence/$n"
    done
  done
  if [ ! -e "$sfence/git" ]; then
    g=$(command -v git) || { echo "fence.sh: git not found (rattler-build fetches git sources with it)" >&2; exit 2; }
    ln -sf "$g" "$sfence/git"
  fi
  PATH="$sfence" exec "$rb" "$@"
fi

declare -A seen=()
IFS=: read -r -a dirs <<< "$PATH"
for d in "${dirs[@]}"; do
  case "$d" in ''|/usr/bin|/bin|/usr/sbin|/sbin|"$fence") continue ;; esac
  [ -d "$d" ] || continue
  for p in "$d"/*; do
    n=${p##*/}
    [ -x "$p" ] && [ ! -d "$p" ] || continue
    [ -z "${seen[$n]:-}" ] || continue
    seen[$n]=1
    [ "$n" = rattler-build ] && continue
    # a base utility the system also has (bash, sed, ...) resolves there
    if ! is_tool "$n" && { [ -x "/usr/bin/$n" ] || [ -x "/bin/$n" ]; }; then continue; fi
    stub "$n" "$p"
  done
done
for d in /usr/bin /bin; do
  for p in "$d"/*; do
    n=${p##*/}
    [ -z "${seen[$n]:-}" ] && [ -x "$p" ] && [ ! -d "$p" ] && is_tool "$n" || continue
    seen[$n]=1; stub "$n" "$p"
  done
done

PATH="$fence:/usr/bin:/bin" exec "$rb" "$@"
