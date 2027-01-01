#!/usr/bin/env bash
# CMake's own CMake build (PoC for r-zig-pixi: a zig-built cmake to replace
# Kitware's binaries), cross-compiled with zig-toolchain, into the
# sub-prefix: bin/cmake and share/cmake-<maj>.<min>/ only. Third-party
# libraries from zig-* packages where libs builds them (curl, libarchive,
# libuv, expat, zlib, zstd, xz, bzip2, nghttp2), CMake's bundled copies for
# the rest (jsoncpp, librhash, cppdap, kwiml).
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-cmake: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-cmake: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# the zig-* libraries are static: their pkg-config closure goes into every
# link line, their static defines (CURL_STATICLIB, LIBARCHIVE_STATIC,
# XML_STATIC, LZMA_API_STATIC, ...) into every compile; CMake's find
# modules locate the archives but add neither
mods="libcurl libarchive libuv expat zlib libzstd liblzma bzip2 libnghttp2"
pc_cflags=$(pkg-config --cflags $mods)
pc_libs=$(pkg-config --libs $mods)
# Windows: CMake's Visual Studio setup helper (COM) needs oleaut32
# (SysFreeString, SafeArrayDestroy), which its MinGW link leaves out
case "${target_platform}" in win-*) pc_libs="$pc_libs -lole32 -loleaut32" ;; esac
echo "zig-cmake: cflags: $pc_cflags"; echo "zig-cmake: libs: $pc_libs"

# macOS: without CoreFoundation and CoreServices (zig ships no Apple
# frameworks, slice7 D172): patch 0001's CMake_NO_COREFOUNDATION
case "${target_platform}" in osx-*) nocf=ON ;; *) nocf=OFF ;; esac
start=$(date +%s)
cmake -S . -B _build ${CMAKE_ARGS} -G Ninja \
  -DCMake_NO_COREFOUNDATION=$nocf \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="${CFLAGS:-} $pc_cflags" \
  -DCMAKE_CXX_FLAGS="${CXXFLAGS:-} $pc_cflags" \
  -DCMAKE_C_STANDARD_LIBRARIES="$pc_libs" \
  -DCMAKE_CXX_STANDARD_LIBRARIES="$pc_libs" \
  -DBUILD_TESTING=OFF \
  -DBUILD_CursesDialog=OFF \
  -DBUILD_QtDialog=OFF \
  -DCMake_BUILD_LTO=OFF \
  -DCMAKE_USE_OPENSSL=OFF \
  -DCMAKE_USE_SYSTEM_CURL=ON \
  -DCMAKE_USE_SYSTEM_LIBARCHIVE=ON \
  -DCMAKE_USE_SYSTEM_LIBUV=ON \
  -DCMAKE_USE_SYSTEM_EXPAT=ON \
  -DCMAKE_USE_SYSTEM_ZLIB=ON \
  -DCMAKE_USE_SYSTEM_ZSTD=ON \
  -DCMAKE_USE_SYSTEM_LIBLZMA=ON \
  -DCMAKE_USE_SYSTEM_BZIP2=ON \
  -DCMAKE_USE_SYSTEM_NGHTTP2=ON \
  -DCMAKE_USE_SYSTEM_JSONCPP=OFF \
  -DCMAKE_USE_SYSTEM_LIBRHASH=OFF \
  -DCMAKE_USE_SYSTEM_CPPDAP=OFF \
  -DCMAKE_USE_SYSTEM_FORM=OFF \
  -DCMAKE_DOC_DIR=share/doc/cmake \
  -DCMAKE_DATA_DIR=share/cmake-${PKG_VERSION%.*}
# the cmake program only (not ctest, cpack: cpack's macOS generators need
# CoreServices), installed by hand: bin/cmake and the data CMake reads at
# run time, share/cmake-<maj>.<min>/{Modules,Templates} (CMAKE_ROOT)
cmake --build _build --target cmake
echo "zig-cmake: build seconds: $(( $(date +%s) - start ))"
z="${ZIG_LIBS_PREFIX}"
exe=; case "${target_platform}" in win-*) exe=.exe ;; esac
install -Dm755 "_build/bin/cmake$exe" "$z/bin/cmake$exe"
data="$z/share/cmake-${PKG_VERSION%.*}"
mkdir -p "$data"
cp -R Modules Templates "$data/"
mkdir -p "$z/licenses/cmake"
cp LICENSE.rst "$z/licenses/cmake/"; cp -R Licenses "$z/licenses/cmake/Licenses"
# the code bin/cmake compiles from CMake's own tree under another notice
# (slice10 D310): KWSys (cmsys), KWIML, jsoncpp, librhash, cppdap (Apache
# 2.0: LICENSE and NOTICE), the ELF headers (BSD-2-Clause, their header
# comment) and, on Windows, Microsoft's Setup.Configuration.h (MIT, its
# header comment). Every other bundled library is off (CMAKE_USE_SYSTEM_*
# above); the linked zig-* packages' licences follow below (D311).
lic="$z/licenses/cmake"
for f in Source/kwsys/Copyright.txt:cmsys Utilities/KWIML/Copyright.txt:KWIML \
  Utilities/cmjsoncpp/LICENSE:cmjsoncpp Utilities/cmlibrhash/COPYING:cmlibrhash \
  Utilities/cmcppdap/LICENSE:cmcppdap Utilities/cmcppdap/NOTICE:cmcppdap; do
  install -Dm644 "${f%%:*}" "$lic/${f##*:}/$(basename "${f%%:*}")"
done
# a header's leading comment: a /* */ block up to its */, or the leading
# // and blank lines; comment markers removed
notice() {
  case "$(head -c2 "$1")" in
    /\*) sed -n '1,/\*\//p' "$1" | sed -e '1s|^/\*-*||' -e 's|\*/ *$||' -e 's|^ \* \{0,1\}||' -e 's|^ \*$||' ;;
    //) sed -n '/^\/\//b c; /^ *$/b c; q; :c s|^// \{0,1\}||; p' "$1" ;;
    *) echo "zig-cmake: no leading comment in $1" >&2; return 1 ;;
  esac
}
mkdir -p "$lic/cmelf"; notice Utilities/cmelf/elf_common.h > "$lic/cmelf/LICENSE"
case "${target_platform}" in win-*) mkdir -p "$lic/cmvssetup"; notice Utilities/cmvssetup/Setup.Configuration.h > "$lic/cmvssetup/LICENSE" ;; esac
for f in "$lic"/cm*/LICENSE; do grep -qi 'copyright' "$f" || { echo "zig-cmake: no notice in $f" >&2; exit 1; }; done
# slice13 D437: LICENSE.rst's copyright line names CONTRIBUTORS.rst
# ("Kitware, Inc. and Contributors <CONTRIBUTORS.rst>"), the contributor
# list that upstream installs beside it (CMakeLists.txt,
# CMake_INSTALL_DOC_DIR); and KWSys' RegularExpression (compiled in,
# KWSYS_USE_RegularExpression; cmsys/Copyright.txt names neither) carries
# two notices only in RegularExpression.cxx's comments: Texas Instruments'
# (1991, permissive, the notice to be kept intact in all copies and
# supporting documentation) and Henry Spencer's regex code (University of
# Toronto 1986, its origin not to be misrepresented)
install -Dm644 CONTRIBUTORS.rst "$lic/CONTRIBUTORS.rst"
# nt <file> <first> <last> <text in first> <text in last>: lines
# first-last of a source file after a "==> file (lines a-b) <==" line;
# fails unless the two boundary lines hold the given texts
nt() {
  case "$(sed -n "${2}p" "$1")" in *"$4"*) ;; *) echo "zig-cmake: $1:$2 does not hold '$4'" >&2; exit 1 ;; esac
  case "$(sed -n "${3}p" "$1")" in *"$5"*) ;; *) echo "zig-cmake: $1:$3 does not hold '$5'" >&2; exit 1 ;; esac
  printf '==> %s (lines %s-%s) <==\n' "$1" "$2" "$3"; sed -n "${2},${3}p" "$1"
}
rx=Source/kwsys/RegularExpression.cxx
{ nt "$rx" 4 12 '// Copyright (C) 1991 Texas Instruments Incorporated.' '// express or implied warranty.'
  echo
  nt "$rx" 140 155 'Copyright (c) 1986 by University of Toronto.' 'be misrepresented as being the original software.'; } > _regex-NOTICE
install -Dm644 _regex-NOTICE "$lic/cmsys/RegularExpression-NOTICE"
# zig's runtime notices (slice13 D442; this block is the same in every
# recipe that ships a program or a shared library): each one statically
# holds zig's compiler_rt (MIT, zig's LICENSE) and, for a Windows target,
# mingw-w64's C runtime start-up code (crt2.o or dllcrt2.o and parts of
# libmingw32 and libmingwex: ZPL-2.1 and the other notices of
# libc/mingw/COPYING). libc++, libc++abi and libunwind, linked into the
# C++ ones, are Apache-2.0 WITH LLVM-exception, whose exception waives
# the notice requirement for compiled object form: not shipped. Both
# texts come from the zig that built the package (lib_dir of `zig env`,
# taken relative to the current directory when not absolute):
# <lib_dir>/libc/mingw/COPYING (in the ziglang.org archive and in
# conda-forge's zig) and <lib_dir>/../LICENSE (in the archive only).
# Where that LICENSE is absent (conda-forge's zig), the recipe's
# zig-LICENSE is installed instead: zig 0.17.1's LICENSE, the file
# zig-x86_64-linux-0.17.1/LICENSE of
# https://ziglang.org/download/0.17.1/zig-x86_64-linux-0.17.1.tar.xz,
# sha256 5c537d6853e005298a285d508cff9ac7192cea23576c840d485b2b586a7ff177;
# where it is present, the two must be equal. zig_notices <dir>:
# <dir>/zig-LICENSE on every subdir, <dir>/mingw-w64-COPYING on win-64
# and win-arm64 only; zig's lib dir is left in $zig_lib.
zig_notices() {
  zig_lib=$("${ZIG_BIN:-zig}" env | sed -n 's/^ *\.lib_dir = "\(.*\)",$/\1/p')
  case "$zig_lib" in
    "") echo "${PKG_NAME}: no lib_dir in zig env" >&2; exit 1 ;;
    /*) ;;
    *) zig_lib="$PWD/$zig_lib" ;;
  esac
  local zl="${RECIPE_DIR}/zig-LICENSE" mc="$zig_lib/libc/mingw/COPYING"
  if [ -f "$zig_lib/../LICENSE" ]; then
    cmp "$zig_lib/../LICENSE" "$zl" || { echo "${PKG_NAME}: $zig_lib/../LICENSE differs from $zl" >&2; exit 1; }
    zl="$zig_lib/../LICENSE"
  fi
  grep -qx 'The MIT License (Expat)' "$zl" || { echo "${PKG_NAME}: $zl is not zig's licence" >&2; exit 1; }
  install -Dm644 "$zl" "$1/zig-LICENSE"
  case "${target_platform}" in
    win-*)
      grep -qF 'Zope Public License (ZPL) Version 2.1' "$mc" || { echo "${PKG_NAME}: $mc is not mingw-w64's COPYING" >&2; exit 1; }
      install -Dm644 "$mc" "$1/mingw-w64-COPYING"
      ;;
  esac
}
zig_notices "$lic"
# the zig-* packages whose archives bin/cmake links (slice10 D311): every
# -l<x> of the link line above that names $z/lib/lib<x>.a, mapped to the
# host package that installed it (conda-meta/<name>-<version>-<build>.json
# lists it under "files"). They are not run dependencies (D310), so
# licenses/cmake/LINKED records them ("name<TAB>version<TAB>build", sorted)
# and licenses/cmake/linked-licenses/<name>/ holds a copy of their licences/
# files (not linked/: macOS and Windows file systems ignore case, and
# LINKED is a file there; slice10 D317).
# Other -l names are system libraries (zig's libc and SDK import libraries).
rel="${z#"$PREFIX"/}"
# the top-level AND terms of an SPDX expression, one per line; a term with
# a top-level OR gets parentheses
terms() {
  awk -v e="$1" 'function out(t) { gsub(/^ +| +$/, "", t); if (t != "") { if (top_or) t = "(" t ")"; print t } }
    BEGIN { d = 0; cur = ""; top_or = 0; n = length(e)
      for (i = 1; i <= n; i++) {
        c = substr(e, i, 1)
        if (c == "(") d++; else if (c == ")") d--
        if (d == 0 && substr(e, i, 5) == " AND ") { out(cur); cur = ""; top_or = 0; i += 4; continue }
        if (d == 0 && substr(e, i, 4) == " OR ") top_or = 1
        cur = cur c
      }
      out(cur) }'
}
terms "$(sed -n 's/^  license: //p' "$RECIPE_DIR/recipe.yaml")" > about.terms
: > linked.tmp
for t in $pc_libs; do
  case "$t" in -l*) a="$z/lib/lib${t#-l}.a" ;; *) continue ;; esac
  [ -f "$a" ] || continue
  owner=$(grep -lxF "    \"$rel/lib/${a##*/}\"," "$PREFIX"/conda-meta/*.json; grep -lxF "    \"$rel/lib/${a##*/}\"" "$PREFIX"/conda-meta/*.json) || true
  [ "$(printf '%s\n' "$owner" | grep -c .)" = 1 ] || { echo "zig-cmake: ${a##*/}: owner '${owner}' (want one package)" >&2; exit 1; }
  echo "$owner" >> linked.tmp
done
: > "$lic/LINKED"
missing=
for m in $(sort -u linked.tmp); do
  nvb=$(basename "$m" .json); b=${nvb##*-}; nv=${nvb%-*}; ver=${nv##*-}; name=${nv%-*}
  printf '%s\t%s\t%s\n' "$name" "$ver" "$b" >> "$lic/LINKED"
  n=0
  while IFS= read -r p; do
    install -Dm644 "$PREFIX/$p" "$lic/linked-licenses/$name/${p#"$rel"/licenses/}"; n=$((n + 1))
  done < <(sed -n "s|^    \"\\($rel/licenses/[^\"]*\\)\",\\{0,1\\}\$|\\1|p" "$m")
  [ "$n" -gt 0 ] || { echo "zig-cmake: $name installs no file under licenses/" >&2; exit 1; }
  # each top-level AND term of the package's licence (an ID or an OR
  # group, as conda-meta spells it) must be a term of about.license
  pl=$(sed -n 's/^  "license": "\(.*\)",\{0,1\}$/\1/p' "$m")
  while IFS= read -r t; do
    grep -qxF -- "$t" about.terms || missing="$missing $name:'$t'"
  done < <(terms "$pl")
done
rm -f linked.tmp about.terms
sort -o "$lic/LINKED" "$lic/LINKED"
echo "zig-cmake: linked packages:"; cat "$lic/LINKED"
[ -z "$missing" ] || { echo "zig-cmake: about.license lacks:$missing" >&2; exit 1; }
# no two paths that differ only in case: the package must unpack on
# macOS's and Windows' case-insensitive file systems (D317)
dup=$(cd "$z" && find . | sort -f | uniq -di)
[ -z "$dup" ] || { echo "zig-cmake: paths that differ only in case: $dup" >&2; exit 1; }
ls -la "$z/bin"; du -sh "$z/bin" "$z/share" "$z/licenses"
zig-toolchain provenance
