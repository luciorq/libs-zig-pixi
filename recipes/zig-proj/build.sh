#!/usr/bin/env bash
# PROJ's own CMake build (D1), static only (D3), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-proj: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-proj: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# SQLite3 (find_package) comes from zig-sqlite in the sub-prefix through
# the toolchain file's root path; EXE_SQLITE3 is the build env's sqlite3,
# named explicitly so the cross find cannot pick anything else.
# EMBED_RESOURCE_FILES: PROJ's static default (ON), kept explicit (D16).
# EMBED_PROJ_DATA_PATH=OFF: no install path compiled into libproj.a (it
# would be the rattler-build host prefix, a build path, D22); the data
# are found through PROJ_DATA (R packages set it to their copied
# share/proj) or the embedded proj.db.
# PROJ_OUTPUT_NAME=proj: proj.pc.in has Libs -l@PROJ_OUTPUT_NAME@ in 9.9.1
# (9.7.1 wrote -lproj), and src/lib_proj.cmake defaults it to proj_9 on
# WIN32, while the static archive is libproj.a on every OS
# (ARCHIVE_OUTPUT_NAME proj); linux and macOS default to proj already.
cmake -S . -B _build ${CMAKE_ARGS} \
  -DPROJ_OUTPUT_NAME=proj \
  -DENABLE_TIFF=OFF \
  -DENABLE_CURL=OFF \
  -DBUILD_APPS=OFF \
  -DBUILD_TESTING=OFF \
  -DEMBED_RESOURCE_FILES=ON \
  -DEMBED_PROJ_DATA_PATH=OFF \
  -DEXE_SQLITE3="${BUILD_PREFIX}/bin/sqlite3"
grep -E '^(SQLite3_(INCLUDE_DIR|LIBRARY)|EMBED_[A-Z_]*|IS_SHARP_EMBED_AVAILABLE[A-Z_]*):' _build/CMakeCache.txt || true
grep -q '^EMBED_RESOURCE_FILES:BOOL=ON$' _build/CMakeCache.txt
for k in SQLite3_INCLUDE_DIR SQLite3_LIBRARY; do
  p=$(sed -n "s/^${k}:[A-Z]*=//p" _build/CMakeCache.txt)
  case "$p" in
    "${ZIG_LIBS_PREFIX}"/*) ;;
    *) echo "zig-proj: ${k}=${p} is not in ${ZIG_LIBS_PREFIX}" >&2; exit 1 ;;
  esac
done
cmake --build _build
cmake --install _build

# lib<n>.a only. scripts/CMakeLists.txt installs the projinfo/cs2cs bash
# completions even with BUILD_APPS=OFF. No CMake package config
# (lib/cmake/proj, lib/cmake/proj4): its link interface names the system
# libraries as shell32.lib/ole32.lib, which no MinGW link resolves, and
# proj.pc is the interface (DESIGN 5.5); zig-gdal finds PROJ through its
# own FindPROJ module.
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin" "${ZIG_LIBS_PREFIX}/share/man" "${ZIG_LIBS_PREFIX}/share/doc" \
  "${ZIG_LIBS_PREFIX}/share/bash-completion" "${ZIG_LIBS_PREFIX}/lib/cmake/proj" \
  "${ZIG_LIBS_PREFIX}/lib/cmake/proj4"
rmdir "${ZIG_LIBS_PREFIX}/lib/cmake" 2>/dev/null || true

# proj.pc as installed: Requires.private sqlite3 and an empty Libs.private
# (PROJ's MinGW branch of configure_proj_pc lists the C++ implicit link
# libraries, none for zig c++, and leaves out ole32/shell32). close-pc
# moves sqlite3 into Requires and appends what libproj.a needs: libc++
# (zig links its own libc++ for -lc++, so a C program links through
# `pkgconf --libs proj` alone) and the two system libraries
# src/lib_proj.cmake links on WIN32.
pc="${ZIG_LIBS_PREFIX}/lib/pkgconfig/proj.pc"
echo "zig-proj: proj.pc as installed:"; cat "$pc"
grep -qE '^Libs: -L\$\{libdir\} -lproj *$' "$pc" \
  || { echo "zig-proj: proj.pc Libs is not -lproj" >&2; exit 1; }
# On linux and macOS PROJ's non-MinGW branch lists CMake's implicit C++
# link libraries instead, which with zig c++ are absolute paths of the
# libc++abi.a and libc++.a zig built in its cache (`-l/<cache>/libc++.a`, a
# build path): they are dropped, -lc++ stands for them; the thread
# library, -lm and -ldl it lists stay.
case "${target_platform}" in
  win-*) zig-toolchain close-pc --libs "-lc++ -lole32 -lshell32" "$pc" ;;
  *)
    sed -i -E '/^Libs\.private:/ s# -l/[^ ]*##g' "$pc"
    if grep -n -e '-l/' "$pc"; then echo "zig-proj: absolute -l path left in proj.pc" >&2; exit 1; fi
    zig-toolchain close-pc --libs "-lc++" "$pc"
    ;;
esac
echo "zig-proj: proj.pc closed:"; cat "$pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/proj/COPYING"
# Notices of the parts under other terms than COPYING's MIT text (slice13
# D437), which exist only in source header comments: A5 (A5 contributors,
# Apache-2.0) in polyhedral.cpp.o through polyhedral.cpp, sphere.h and
# polyhedral/snyder.h; DGGAL (Ecere Corporation, BSD-3-Clause) in
# snyder.h; gl-matrix (Brandon Jones, Colin MacKenzie IV, MIT) in vec3.h,
# included into polyhedral.cpp.o; nn.hpp (Dropbox, Apache-2.0), the
# installed include/proj/nn.hpp used by every iso19111 member; Patterson
# (Bojan Savric, Apache-2.0) in patterson.cpp.o; S2 (Marcus Elia, MIT,
# functions adapted from Google s2geometry, Apache-2.0) in s2.cpp.o;
# nlohmann/json 3.9.1 (Niels Lohmann, with Florian Loitsch's Grisu2 and
# Bjoern Hoehrmann's UTF-8 decoder, MIT), vendored and compiled into
# io.cpp.o, deformation.cpp.o, tinshift*.cpp.o and
# networkfilemanager.cpp.o; LRUCache11 (Saurav Mohapatra, ISC-style),
# internal/lru_cache.hpp in networkfilemanager.cpp.o, grids.cpp.o and
# factory.cpp.o. The Apache-2.0 text, which the tarball does not carry,
# is the recipe's LICENSE-2.0.txt, vendored from
# https://www.apache.org/licenses/LICENSE-2.0.txt (sha256
# cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30).
lic="${ZIG_LIBS_PREFIX}/licenses/proj"
# nt <file> <first> <last> <text in first> <text in last>: lines
# first-last of a source file after a "==> file (lines a-b) <==" line;
# fails unless the two boundary lines hold the given texts
nt() {
  case "$(sed -n "${2}p" "$1")" in *"$4"*) ;; *) echo "zig-proj: $1:$2 does not hold '$4'" >&2; exit 1 ;; esac
  case "$(sed -n "${3}p" "$1")" in *"$5"*) ;; *) echo "zig-proj: $1:$3 does not hold '$5'" >&2; exit 1 ;; esac
  printf '==> %s (lines %s-%s) <==\n' "$1" "$2" "$3"; sed -n "${2},${3}p" "$1"; echo
}
end_apache=' * limitations under the License.'
sny=src/projections/polyhedral/snyder.h
json=include/proj/internal/vendor/nlohmann/json.hpp
mkdir -p _lic
{ nt src/projections/polyhedral.cpp 7 22 ' * Derived from A5 (Apache-2.0).' "$end_apache"
  nt src/sphere.h 10 27 ' * Derived from A5 (Apache-2.0).' "$end_apache"
  nt "$sny" 8 24 ' * Derived from A5 (Apache-2.0).' "$end_apache"; } > _lic/a5-NOTICE
nt "$sny" 26 55 ' * Derived from DGGAL (BSD 3-Clause License)' ' * POSSIBILITY OF SUCH DAMAGE.' > _lic/dggal-NOTICE
nt src/vec3.h 8 29 ' * Derived from gl-matrix (MIT License).' ' * DEALINGS IN THE SOFTWARE.' > _lic/gl-matrix-NOTICE
nt include/proj/nn.hpp 4 16 ' * Copyright (c) 2015 Dropbox, Inc.' "$end_apache" > _lic/nn-NOTICE
nt src/projections/patterson.cpp 2 14 ' * Copyright (c) 2014 Bojan Savric' "$end_apache" > _lic/patterson-NOTICE
{ nt src/projections/s2.cpp 7 25 ' * Copyright (c) 2021, Marcus Elia' ' * DEALINGS IN THE SOFTWARE.'
  nt src/projections/s2.cpp 42 47 ' * You must also choose which conversion' 'google/s2geometry/blob/'; } > _lic/s2-NOTICE
{ nt "$json" 4 27 'version 3.9.1' 'SOFTWARE.'
  nt "$json" 14365 14365 'Copyright (c) 2009 Florian Loitsch.' 'Florian Loitsch'
  nt "$json" 16295 16295 'Copyright (c) 2008-2009 Bjoern Hoehrmann' 'Hoehrmann'; } > _lic/nlohmann-json-LICENSE.MIT
nt include/proj/internal/lru_cache.hpp 2 29 ' * LRUCache11 - a templated C++11' 'USE OR PERFORMANCE OF THIS SOFTWARE.' > _lic/lrucache11-NOTICE
for f in a5-NOTICE dggal-NOTICE gl-matrix-NOTICE nn-NOTICE patterson-NOTICE s2-NOTICE nlohmann-json-LICENSE.MIT lrucache11-NOTICE; do
  install -Dm644 "_lic/${f}" "${lic}/${f}"
done
install -Dm644 "${RECIPE_DIR}/LICENSE-2.0.txt" "${lic}/Apache-2.0"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
