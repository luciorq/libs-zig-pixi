#!/usr/bin/env bash
# Boost's header tree (boost/ of the b2 release tarball, the directory
# `b2 headers` assembles; QUANTLIB-D1, QUANTLIB-D2) into the sub-prefix
# (D2): include/boost/, a boost.pc written here (QUANTLIB-D3), the licence.
# Nothing is compiled.
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version (nothing is
# compiled here; the check keeps the CI which-zig line for every package)
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-boost: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-boost: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

# the tarball is the release it names (BOOST_VERSION is
# major * 100000 + minor * 100 + patch)
IFS=. read -r b_major b_minor b_patch <<< "${PKG_VERSION}"
grep -q "^#define BOOST_VERSION $((b_major * 100000 + b_minor * 100 + b_patch))$" boost/version.hpp \
  || { echo "zig-boost: boost/version.hpp is not Boost ${PKG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
mkdir -p "$z/include"
cp -R boost "$z/include/"

# Boost installs no .pc (neither b2 nor its CMake build). boost.pc makes
# the headers a pkg-config module like every zig-* package (the library
# manifest lists packages by their .pc or archive, CONTRACT.md 1;
# pkgtest2), Cflags only: headers only, no Libs (QUANTLIB-D3). Neutral
# prefix, then close-pc makes it relocatable (DESIGN 5.5).
pc="$z/lib/pkgconfig"
mkdir -p "$pc"
cat > "$pc/boost.pc" <<PC
prefix=/zig-libs/$(basename "$z")
includedir=\${prefix}/include

Name: Boost
Description: Boost C++ libraries (headers only)
URL: https://www.boost.org/
Version: ${PKG_VERSION}
Cflags: -I\${includedir}
PC
zig-toolchain close-pc "$pc/boost.pc"
echo "zig-boost: boost.pc:"; cat "$pc/boost.pc"
lic="$z/licenses/boost"
install -Dm644 LICENSE_1_0.txt "$lic/LICENSE_1_0.txt"

# The notices of the third-party code in the installed headers (slice13
# D437, the quantlib family audit): include/boost/ is the tarball's whole
# boost/ tree, and these files carry a licence other than BSL-1.0 that
# exists only in their own header comment. block FILE FIRST LAST TEXT1
# TEXT2 prints lines FIRST-LAST of FILE under a "==> FILE lines <==" head
# after checking that line FIRST holds TEXT1 and line LAST holds TEXT2;
# the build fails if the pinned source has moved them.
block() {
  sed -n "$2p" "$1" | grep -qF -- "$4" && sed -n "$3p" "$1" | grep -qF -- "$5" \
    || { echo "zig-boost: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '==> %s lines %s-%s <==\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
  echo
}
# HP (1994) and SGI (1996-1998) STL code (rb-tree, copy_n, iota and
# binary_search, the SGI sstream): the HPND-style STL notice, also in
# detail/binary_search.hpp (the holders and years of detail/algorithm.hpp),
# multi_index/detail/ord_index_{impl,ops}.hpp and
# interprocess/streams/vectorstream.hpp
{
  block boost/detail/algorithm.hpp 7 28 ' * Copyright (c) 1994' 'without express or implied warranty.'
  block boost/multi_array/algorithm.hpp 6 27 '// Copyright (c) 1994' 'without express or implied warranty.'
  block boost/multi_index/detail/ord_index_node.hpp 11 32 ' * Copyright (c) 1996,1997' 'without express or implied warranty.'
  block boost/interprocess/streams/bufferstream.hpp 17 26 ' * Copyright (c) 1998' 'without express or implied warranty.'
} > HP-SGI-STL-NOTICE
# William E. Kempf's Boost.Threads pthread code in Boost.Interprocess
# (the same text in sync/interprocess_recursive_mutex.hpp,
# sync/posix/recursive_mutex.hpp and sync/spin/recursive_mutex.hpp)
block boost/interprocess/sync/posix/mutex.hpp 15 24 '// Copyright (C) 2001-2003' 'It is provided "as is" without express or implied warranty.' > interprocess-Kempf-NOTICE
# Alexandre Courpron's interface detection (also
# intrusive/detail/function_detector.hpp)
block boost/container/detail/function_detector.hpp 16 19 '// Copyright 2007 Alexandre Courpron' 'appears on all copies of the software.' > function_detector-Courpron-NOTICE
# pre-BSL files that keep their old permissive notice (rational.hpp,
# shared_container_iterator.hpp and utf8_codecvt_facet.hpp carry no BSL
# at all)
{
  block boost/rational.hpp 3 6 '(C) Copyright Paul Moore 1999.' 'implied warranty, and with no claim as to its suitability for any purpose.'
  block boost/iterator/shared_container_iterator.hpp 1 4 '(C) Copyright Ronald Garcia 2002.' 'warranty, and with no claim as to its suitability for any purpose.'
  block boost/program_options/detail/utf8_codecvt_facet.hpp 1 6 '// Copyright (c) 2001 Ronald Garcia, Indiana University' '// for any purpose.'
  block boost/intrusive/splaytree_algorithms.hpp 21 26 '//  Copyright (c) 2004 Ralf Mattethat' 'warranty, and with no claim as to its suitability for any purpose.'
} > legacy-permissive-NOTICE
# zlib (Gailly and Adler) ported into Boost.Beast's beast/zlib/ (14
# headers; zlib.hpp has the newest years, the others 1995-2013 or
# 1995-2018)
block boost/beast/zlib/zlib.hpp 11 30 'Copyright (C) 1995-2022 Jean-loup Gailly and Mark Adler' 'jloup@gzip.org          madler@alumni.caltech.edu' > beast-zlib-NOTICE
# other Zlib-licensed code: Orson Peters' chacha (Beast), Daniel C.
# Nuffer's Spirit 1.3 simplexml (Boost.Serialization) and Orson Peters'
# pdqsort (Boost.Move; relicensed to BSL with the author's permission,
# its original notice kept for completeness)
{
  block boost/beast/core/detail/chacha.hpp 15 30 'Copyright (c) 2015 Orson Peters' '3. This notice may not be removed'
  block boost/archive/impl/basic_xml_grammar.hpp 22 46 'simplexml.cpp' 'distribution.'
  block boost/move/algo/detail/pdqsort.hpp 23 34 'pdqsort.h - Pattern-defeating quicksort.' '3. This notice may not be removed'
} > zlib-derived-NOTICE
# Random123's Threefry (D. E. Shaw Research, BSD-3-Clause), the OpenCL
# kernel source of Boost.Compute's threefry_engine; the notice without
# its C++ comment indentation
block boost/compute/random/threefry_engine.hpp 147 175 '// Copyright 2010-2012, D. E. Shaw Research.' 'OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' \
  | sed -e 's|^        // ||' -e 's|^        //$||' > compute-threefry-Random123-LICENSE
# PROJ.4 code converted into Boost.Geometry's SRS projections (MIT): the
# aea.hpp notice, then every distinct holder line of the "Original
# copyright notice" blocks of boost/geometry/srs (the files with no MIT
# block, impl/pj_strerrno.hpp and impl/geocent.hpp, say "None" and
# "None apply")
{
  block boost/geometry/srs/projections/proj/aea.hpp 23 45 '// Original copyright notice:' '// DEALINGS IN THE SOFTWARE.'
  echo 'The holders named in the original copyright notices of boost/geometry/srs:'
  grep -rl 'Original copyright notice' boost/geometry/srs | LC_ALL=C sort \
    | xargs awk 'FNR == 1 { f = 0 } /Original copyright notice/ { f = 1 } /Permission is hereby granted/ { f = 0 } f && /Copyright/' \
    | LC_ALL=C sort -u
} > geometry-srs-PROJ-NOTICE
[ "$(grep -c 'Copyright' geometry-srs-PROJ-NOTICE)" -ge 10 ] \
  || { echo "zig-boost: fewer PROJ holder lines than expected" >&2; exit 1; }
# GeographicLib (Charles Karney, MIT/X11) converted into Boost.Geometry
# (also formulas/karney_inverse.hpp, util/series_expansion.hpp). The
# tarball has no MIT text: the recipe's MIT.txt is the SPDX License List
# v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/MIT.txt,
# sha256 b05785f9f18e6716bab63424b11454513b9943a222595b70411009202fc592b5),
# without its first three lines (the title and the placeholder copyright
# line)
sed -n 3p "${RECIPE_DIR}/MIT.txt" | grep -qF '<copyright holders>' \
  || { echo "zig-boost: MIT.txt line 3 is not the placeholder line" >&2; exit 1; }
{
  block boost/geometry/formulas/karney_direct.hpp 25 29 '// Original copyright notice:' '// https://geographiclib.sourceforge.io'
  sed -e '1,3d' "${RECIPE_DIR}/MIT.txt"
} > geometry-GeographicLib-NOTICE
# libc++ (LLVM) code adapted into Boost.Chrono and Boost.Thread
# (chrono/io/time_point_io.hpp, thread/detail/invoke.hpp, invoker.hpp,
# make_tuple_indices.hpp): "dual licensed under the MIT and the
# University of Illinois Open Source Licenses. See LICENSE.TXT", which the
# tarball lacks. The recipe's libcxx-LICENSE.TXT is libc++'s LICENSE.TXT
# of LLVM 8.0.0, the last release before the Apache-2.0 relicensing
# (https://raw.githubusercontent.com/llvm/llvm-project/llvmorg-8.0.0/libcxx/LICENSE.TXT,
# sha256 c3b21ee90de785b9e45590253fd08fb22b269abccaadb175c4d96d7f420340cd)
block boost/chrono/detail/scan_keyword.hpp 2 9 '//===---' '//===---' > libcxx-NOTICE
sed -n 4p boost/chrono/detail/scan_keyword.hpp | grep -qF 'The LLVM Compiler Infrastructure' \
  && sed -n 7p boost/chrono/detail/scan_keyword.hpp | grep -qF 'See LICENSE.TXT for details.' \
  || { echo "zig-boost: boost/chrono/detail/scan_keyword.hpp lines 4 and 7 are not the libc++ notice" >&2; exit 1; }
# Boost.Python's modified Python 2.2 Python.h (PSF copyright only, no
# BSL). The tarball has no licence text: the recipe's Python-2.0.txt is the
# SPDX License List v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/Python-2.0.txt,
# sha256 893c2bafbb8133f7aa97e1f79a3ee3241ebca7025f56278e9e1f72bb98592f9d)
{
  block boost/python/detail/python22_fixed.h 1 5 '// This file is a modified version of Python 2.2' 'Reserved'
  sed -n 4p boost/python/detail/python22_fixed.h | grep -qF 'Copyright (c) 2001, 2002 Python Software Foundation' \
    || { echo "zig-boost: boost/python/detail/python22_fixed.h line 4 is not the PSF copyright" >&2; exit 1; }
  cat "${RECIPE_DIR}/Python-2.0.txt"
} > python22_fixed-PSF-LICENSE
for f in HP-SGI-STL-NOTICE interprocess-Kempf-NOTICE function_detector-Courpron-NOTICE \
         legacy-permissive-NOTICE beast-zlib-NOTICE zlib-derived-NOTICE \
         compute-threefry-Random123-LICENSE geometry-srs-PROJ-NOTICE \
         geometry-GeographicLib-NOTICE libcxx-NOTICE python22_fixed-PSF-LICENSE; do
  install -Dm644 "$f" "$lic/$f"
done
install -Dm644 "${RECIPE_DIR}/libcxx-LICENSE.TXT" "$lic/libcxx-LICENSE.TXT"
# Unicode License V3: tables generated from Unicode Character Database
# data (spirit/home/support/char_encoding/unicode/*_table.hpp,
# parser/detail/case_fold_data_generated.hpp,
# parser/detail/unicode_char_sets.hpp). The tarball holds no Unicode
# licence text; the recipe's unicode-LICENSE-v3.txt is zig-pcre2's: the
# "UNICODE LICENSE V3" section of ICU 78.3's LICENSE (lines 1-41, verbatim
# except the copyright sign, written (c) as the repo's text is ASCII; ICU's
# sha256 68af68845f9302fdc7f4d903cbdb6f1d376cd97e9c753bff087c35917e7d8831;
# this file's sha256 044e163f533588434d9f9eb0500beff4718f284a86ece0b982e961990f33690f) from
# https://github.com/unicode-org/icu/releases/download/release-78.3/icu4c-78.3-sources.tgz
# (sha256 3a2e7a47604ba702f345878308e6fefeca612ee895cf4a5f222e7955fabfe0c0,
# zig-icu's source)
install -Dm644 "${RECIPE_DIR}/unicode-LICENSE-v3.txt" "$lic/unicode-LICENSE"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
