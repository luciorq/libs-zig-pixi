#!/usr/bin/env bash
# Upstream zig, libs' release zig (slice8 D242, D250; register M-17): the
# official ziglang.org 0.17.1 release archive, sha256 pinned below
# (ziglang.org/download/index.json, released 2026-11-02; the same pins as
# flang-pixi's recipes), unpacked once under .zig-upstream/ in the project
# root (or $ZIG_UPSTREAM_DIR).
#
#   fetch-zig.sh [<arch>-<os>]
#   fetch-zig.sh --env
#
# <arch>-<os> is zig's archive name: x86_64-linux, aarch64-linux (the
# build machines: omega, CI's ubuntu runners), x86_64-windows,
# aarch64-windows, x86_64-macos, aarch64-macos (the package-test runners,
# which link the smoke programs with the leg's zig, D250). Without it, the
# machine's own. Prints the zig path on standard output (messages on
# stderr; a Windows path with forward slashes under Git bash), so
#   ZIG_BIN=$(bash .github/scripts/fetch-zig.sh)
# --env (the pixi build tasks' depends-on): nothing when $ZIG_BIN is
# empty (the conda-forge-zig env, whose builds run the build env's
# conda-forge zig); otherwise the machine's zig, which must be at
# $ZIG_BIN (the default env names the x86_64-linux path).
set -euo pipefail
want=
if [ "${1:-}" = --env ]; then
  if [ -z "${ZIG_BIN:-}" ]; then
    echo "fetch-zig: ZIG_BIN is empty: the build env's conda-forge zig" >&2
    exit 0
  fi
  want=$ZIG_BIN
  shift
fi
version=0.17.1
src_sha=1e89bf06610b769a8c77676c6c8d54b093a0db60f4891f2f91014829012f0e24  # zig-0.17.1.tar.xz, for the record

platform=${1:-}
if [ -z "$platform" ]; then
  case "$(uname -s)" in
    Linux) os=linux ;;
    Darwin) os=macos ;;
    MINGW* | MSYS* | CYGWIN*) os=windows ;;
    *) echo "fetch-zig: unknown OS $(uname -s); name the platform" >&2; exit 1 ;;
  esac
  case "$(uname -m)" in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) echo "fetch-zig: unknown machine $(uname -m); name the platform" >&2; exit 1 ;;
  esac
  platform=$arch-$os
fi
case "$platform" in
  x86_64-linux) sha=3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a ext=tar.xz ;;
  aarch64-linux) sha=a1546d5646eb184437918d6635ca6b762a0e889eac09cef720ee7a1ed3fe7795 ext=tar.xz ;;
  x86_64-windows) sha=b03f477a1943673e02aca0f570e8030dffd536ce1f45cbc4d3326ec31159562e ext=zip ;;
  aarch64-windows) sha=4789895bdb1e312a2ea73b2a7c0a0cc8d2ab62ba6976e834a7c54cf443377c15 ext=zip ;;
  x86_64-macos) sha=9af07b20319fbd0c92ee46ad23e81d6a782b1aaea2cfb8dcbff35f1d2c7ddbb7 ext=tar.xz ;;
  aarch64-macos) sha=75f1bc7a1e9852f17ec9a0c1895f767c4ec56d46bc8a834920eece1d0359dd8d ext=tar.xz ;;
  *) echo "fetch-zig: no zig $version archive pinned for $platform" >&2; exit 1 ;;
esac
name="zig-$platform-$version"
exe=zig
case "$platform" in *-windows) exe=zig.exe ;; esac
root="${ZIG_UPSTREAM_DIR:-${PIXI_PROJECT_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}/.zig-upstream}"
dir="$root/$name"
zig="$dir/$exe"

# --env: the env must name this machine's zig (checked before any download)
if [ -n "$want" ] && [ "$want" != "$zig" ]; then
  echo "fetch-zig: ZIG_BIN is $want, but this machine's zig is $zig" >&2
  exit 1
fi

sha256() {
  if command -v sha256sum > /dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

# one fetch at a time per directory (two builds started together on a
# fresh machine): mkdir is atomic; wait up to 30 minutes for another's
lock="$root/.$name.lock"
if ! [ -s "$dir/.complete" ] || ! [ -x "$zig" ]; then
  mkdir -p "$root"
  waited=0
  until mkdir "$lock" 2> /dev/null; do
    if [ "$waited" -ge 1800 ]; then
      echo "fetch-zig: $lock is still there after 30 minutes; remove it if no fetch runs" >&2
      exit 1
    fi
    sleep 5
    waited=$((waited + 5))
  done
  trap 'rmdir "$lock" 2> /dev/null || true' EXIT
fi
if ! [ -s "$dir/.complete" ] || ! [ -x "$zig" ]; then
  # a half-unpacked tree from an interrupted run is not removed here
  # (nothing is deleted by a path built from variables): say which
  if [ -e "$dir" ]; then
    echo "fetch-zig: $dir exists but is incomplete; remove it and run again" >&2
    exit 1
  fi
  # private names (this shell's pid) until the last step, so an
  # interrupted fetch leaves no $dir behind
  file="$root/$name.$$.$ext"
  tmp="$root/.unpack.$$"
  url="https://ziglang.org/download/$version/$name.$ext"
  echo "fetch-zig: downloading $url" >&2
  curl -fsSL --retry 3 -o "$file" "$url"
  actual=$(sha256 "$file")
  if [ "$actual" != "$sha" ]; then
    rm -f "$file"
    echo "fetch-zig: $name.$ext has sha256 $actual, not the pinned $sha" >&2
    exit 1
  fi
  mkdir "$tmp"
  # the archive holds one top directory, $name
  case "$ext" in
    tar.xz) tar -xJf "$file" -C "$tmp" ;;
    zip)
      # Git bash on the Windows runners: unzip, else a python (python3 or
      # python), else PowerShell
      if command -v unzip > /dev/null; then
        unzip -q "$file" -d "$tmp"
      elif py=$(command -v python3 || command -v python); then
        "$py" -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' "$file" "$tmp"
      elif command -v powershell > /dev/null && command -v cygpath > /dev/null; then
        powershell -NoProfile -Command "Expand-Archive -LiteralPath '$(cygpath -w "$file")' -DestinationPath '$(cygpath -w "$tmp")'"
      else
        echo "fetch-zig: no unzip, python or PowerShell to unpack $name.zip" >&2
        exit 1
      fi ;;
  esac
  rm -f "$file"
  [ -f "$tmp/$name/$exe" ] || { echo "fetch-zig: $name.$ext has no $name/$exe" >&2; exit 1; }
  chmod +x "$tmp/$name/$exe"
  printf 'url: %s\nsha256: %s\nsource sha256: %s\n' "$url" "$sha" "$src_sha" > "$tmp/$name/.complete"
  # one rename puts the complete tree in place (under the lock, $dir
  # does not exist here)
  mv "$tmp/$name" "$dir"
  rmdir "$tmp"
fi
v=$("$zig" version)
[ "$v" = "$version" ] || { echo "fetch-zig: $zig says $v, not $version" >&2; exit 1; }
echo "fetch-zig: upstream zig $v ($name, sha256 checked)" >&2
if command -v cygpath > /dev/null; then cygpath -m "$zig"; else echo "$zig"; fi
