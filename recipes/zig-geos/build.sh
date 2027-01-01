#!/usr/bin/env bash
# GEOS's own CMake build (D1), static only (D3), into the sub-prefix (D2).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-geos: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-geos: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

cmake -S . -B _build ${CMAKE_ARGS} \
  -DBUILD_GEOSOP=OFF \
  -DBUILD_TESTING=OFF \
  -DBUILD_BENCHMARKS=OFF \
  -DBUILD_DOCUMENTATION=OFF
cmake --build _build
cmake --install _build

# lib<n>.a only, no shell scripts: GEOS installs geos-config into bin/
# (R packages read geos.pc on Windows).
rm -f "${ZIG_LIBS_PREFIX}"/lib/*.dll.a "${ZIG_LIBS_PREFIX}"/lib/*.lib \
  "${ZIG_LIBS_PREFIX}"/lib/*.so* "${ZIG_LIBS_PREFIX}"/lib/*.dylib
rm -rf "${ZIG_LIBS_PREFIX}/bin"

# geos.pc: Libs -lgeos_c, Libs.private -lgeos -lstdc++ -lm; close-pc moves
# them into Libs and spells the C++ runtime -lc++, as proj.pc and gdal.pc
# (zig links its libc++ for either spelling).
echo "zig-geos: geos.pc as installed:"; cat "${ZIG_LIBS_PREFIX}/lib/pkgconfig/geos.pc"
zig-toolchain close-pc "${ZIG_LIBS_PREFIX}/lib/pkgconfig/geos.pc"
echo "zig-geos: geos.pc closed:"; cat "${ZIG_LIBS_PREFIX}/lib/pkgconfig/geos.pc"
install -Dm644 COPYING "${ZIG_LIBS_PREFIX}/licenses/geos/COPYING"
# The two vendored parts outside COPYING (slice13 D437): nlohmann/json
# 3.11.3 (MIT; Niels Lohmann, with parts by The Abseil Authors, Bjoern
# Hoehrmann and Florian Loitsch, and Hedley by Evan Nemerson, CC0),
# compiled into the GeoJSON members of libgeos.a and installed as
# include/geos/vend/json.hpp, whose header has only SPDX lines and whose
# MIT text the tarball does not carry: the recipe's
# nlohmann-json-LICENSE.MIT, vendored from
# https://raw.githubusercontent.com/nlohmann/json/v3.11.3/LICENSE.MIT
# (sha256
# 86b998c792894ccb911a1cb7994f7a9652894e7a094c0b5e45be2f553f45cf14),
# plus the header's SPDX-FileCopyrightText lines; and Ryu
# (Ulf Adams, Apache-2.0 OR BSL-1.0), d2s.c.o in libgeos.a, with its
# three licence files
lic="${ZIG_LIBS_PREFIX}/licenses/geos"
json=include/geos/vend/json.hpp
grep -q 'version 3\.11\.3$' <(sed -n '3p' "$json") \
  || { echo "zig-geos: $json is not nlohmann/json 3.11.3 (the recipe's LICENSE.MIT is)" >&2; exit 1; }
mkdir -p _lic
grep 'SPDX-FileCopyrightText:' "$json" | sed 's|^// *||' | LC_ALL=C sort -u > _lic/nlohmann-json-SPDX
for k in 'Niels Lohmann' 'The Abseil Authors' 'Hoehrmann' 'Florian Loitsch'; do
  grep -q "$k" _lic/nlohmann-json-SPDX || { echo "zig-geos: no '$k' in the SPDX lines of $json" >&2; exit 1; }
done
install -Dm644 "${RECIPE_DIR}/nlohmann-json-LICENSE.MIT" "${lic}/nlohmann-json-LICENSE.MIT"
install -Dm644 _lic/nlohmann-json-SPDX "${lic}/nlohmann-json-SPDX"
for f in LICENSE LICENSE-Boost LICENSE-Apache2; do
  install -Dm644 "src/deps/ryu/${f}" "${lic}/ryu-${f}"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
