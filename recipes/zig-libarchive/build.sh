#!/usr/bin/env bash
# libarchive's own CMake build (D1), static only (D3), into the sub-prefix
# (D2), on zig-zlib, zig-bzip2, zig-xz, zig-lz4, zig-zstd, zig-libxml2,
# zig-libiconv and zig-openssl from the host env (slice5 D145-D147).
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-libarchive: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-libarchive: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }

z="${ZIG_LIBS_PREFIX}"
# Libraries: every one is found by find_path/find_library (or CMake's
# Find modules) in the sub-prefix (the toolchain file's
# CMAKE_FIND_ROOT_PATH). pkg-config is off (PKG_CONFIG_EXECUTABLE=false:
# FindPkgConfig drops an executable whose --version fails), so FindLibXml2
# cannot pick up the host's pkg-config (slice4 S4-F7).
# Crypto (D147): ENABLE_OPENSSL gives the message digests (MD5, RIPEMD160,
# SHA1, SHA2 for mtree, xar, 7-Zip, warc) through libcrypto; ENABLE_CNG
# (on, libarchive's Windows default) gives the zip/7-Zip AES and the HMAC/
# PBKDF2 through bcrypt, which libarchive prefers over OpenSSL on Windows
# (archive_cryptor_private.h). Since libarchive 3.8.8 (slice12) CNG also
# gives MD5, SHA1 and SHA2 on Windows (CMakeLists sets them before the
# OpenSSL probes, which then run for RIPEMD160 alone). nettle, mbed TLS:
# off.
# The probes' link: libarchive's ARCHIVE_CRYPTO_*_OPENSSL probes link
# ${OPENSSL_LIBRARIES}, which is only libcrypto.a even with
# OPENSSL_USE_STATIC_LIBS (FindOpenSSL puts the Windows libraries on its
# imported target only), and its LIBXML_STATIC probes link libxml2.a
# without liblzma.a; then every probe fails (undefined WSAStartup, ...)
# and libarchive quietly builds without RIPEMD-160. So the probes'
# executables get what those two probes lack: libcrypto.pc's zlib and
# Windows libraries (ws2_32, gdi32, crypt32, user32, advapi32),
# libxml-2.0.pc's lzma, and bcrypt (each digest probe compiles
# archive_digest.c with the CNG digests on: undefined BCryptCreateHash ...
# without it); lld resolves archives in any order. Not -liconv:
# libarchive's own iconv probes must find it through find_library, or
# HAVE_LIBICONV stays unset. The build itself makes no
# executable. Checked in config.h below.
# XML: libxml2 (XAR); expat, bsdxml and XmlLite are fallbacks for a
# missing libxml2, off so a missing libxml2 fails the check below instead.
# ENABLE_MD (FreeBSD libmd, probed only without OpenSSL, so on macOS):
# off, CommonCrypto gives the digests there.
# Off: lzo2, libb2 (the bundled BLAKE2 is used), ACL, xattr (POSIX only),
# POSIX regex (only bsdtar/bsdcpio use it: POSIX_REGEX_LIB=NONE, pcre and
# pcre2 off), the programs (bsdtar, bsdcpio, bsdcat; bsdunzip is off on
# WIN32), tests, -Werror.
# Static defines for the dependencies' headers: lzma.h and libxml's
# xmlexports.h dllimport without them (libarchive's own probes for them
# link with lld, which binds __imp_ references to static archives, so the
# probes cannot tell; checked with llvm-nm below).
# Linux and macOS (slice7): the same libraries and options without CNG
# (Windows only). On linux the message digests and the zip/7-Zip AES,
# HMAC and PBKDF2 come from OpenSSL's libcrypto, as on Windows' digests.
# On macOS libarchive's CMake never uses OpenSSL (Darwin is excluded
# upstream): digests (MD5, SHA-1, SHA-2) and AES/HMAC/PBKDF2 come from
# CommonCrypto in libSystem (no framework, no SDK: zig ships its headers
# and libSystem's stubs), so macOS has no RIPEMD-160 (mtree's rmd160),
# as every upstream macOS build. Also off on both: bsdunzip (a unix-only
# program), libgcc's unwinder lookup. ACL and xattr stay off as on
# Windows (archives keep no extended attributes or ACLs on disk
# extraction). The probes' links need only liblzma and zlib for libxml2
# and libcrypto (zig links glibc's libdl and libpthread itself). No
# compiled-in path.
openssl_have="HAVE_LIBCRYPTO HAVE_OPENSSL_EVP_H ARCHIVE_CRYPTO_MD5_OPENSSL ARCHIVE_CRYPTO_RMD160_OPENSSL ARCHIVE_CRYPTO_SHA1_OPENSSL ARCHIVE_CRYPTO_SHA256_OPENSSL ARCHIVE_CRYPTO_SHA384_OPENSSL ARCHIVE_CRYPTO_SHA512_OPENSSL"
case "${target_platform}" in
  win-*)
    os_args=(
      -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -llzma -lz -lws2_32 -lgdi32 -lcrypt32 -luser32 -ladvapi32 -lbcrypt"
      -DENABLE_OPENSSL=ON
      -DENABLE_CNG=ON
    )
    os_have="HAVE_BCRYPT_H HAVE_LIBCRYPTO HAVE_OPENSSL_EVP_H ARCHIVE_CRYPTO_MD5_WIN ARCHIVE_CRYPTO_RMD160_OPENSSL ARCHIVE_CRYPTO_SHA1_WIN ARCHIVE_CRYPTO_SHA256_WIN ARCHIVE_CRYPTO_SHA384_WIN ARCHIVE_CRYPTO_SHA512_WIN"
    ;;
  linux-*)
    os_args=(
      -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -llzma -lz"
      -DENABLE_OPENSSL=ON
      -DENABLE_CNG=OFF
      -DENABLE_UNZIP=OFF
      -DENABLE_LIBGCC=OFF
    )
    os_have="${openssl_have}"
    ;;
  osx-*)
    os_args=(
      -DCMAKE_EXE_LINKER_FLAGS="-L${z}/lib -llzma -lz"
      -DENABLE_OPENSSL=OFF
      -DENABLE_CNG=OFF
      -DENABLE_UNZIP=OFF
      -DENABLE_LIBGCC=OFF
    )
    os_have="ARCHIVE_CRYPTO_MD5_LIBSYSTEM ARCHIVE_CRYPTO_SHA1_LIBSYSTEM ARCHIVE_CRYPTO_SHA256_LIBSYSTEM ARCHIVE_CRYPTO_SHA384_LIBSYSTEM ARCHIVE_CRYPTO_SHA512_LIBSYSTEM"
    ;;
esac
CFLAGS="${CFLAGS} -DLZMA_API_STATIC -DLIBXML_STATIC"
export CFLAGS
cmake -S . -B _build ${CMAKE_ARGS} \
  "${os_args[@]}" \
  -DPKG_CONFIG_EXECUTABLE=false \
  -DENABLE_ZLIB=ON \
  -DENABLE_BZip2=ON \
  -DENABLE_LZMA=ON \
  -DENABLE_LZ4=ON \
  -DENABLE_ZSTD=ON \
  -DENABLE_LZO=OFF \
  -DENABLE_LIBB2=OFF \
  -DENABLE_LIBXML2=ON \
  -DENABLE_EXPAT=OFF \
  -DENABLE_BSDXML=OFF \
  -DENABLE_MD=OFF \
  -DENABLE_WIN32_XMLLITE=OFF \
  -DENABLE_ICONV=ON \
  -DENABLE_NETTLE=OFF \
  -DENABLE_MBEDTLS=OFF \
  -DENABLE_PCREPOSIX=OFF \
  -DENABLE_PCRE2POSIX=OFF \
  -DPOSIX_REGEX_LIB=NONE \
  -DENABLE_ACL=OFF \
  -DENABLE_XATTR=OFF \
  -DENABLE_TAR=OFF \
  -DENABLE_CPIO=OFF \
  -DENABLE_CAT=OFF \
  -DENABLE_TEST=OFF \
  -DENABLE_WERROR=OFF
# what a failed probe would quietly drop
f=_build/config.h
for d in HAVE_LIBZ HAVE_ZLIB_H HAVE_LIBBZ2 HAVE_BZLIB_H HAVE_LIBLZMA HAVE_LZMA_H \
         HAVE_LIBLZ4 HAVE_LZ4_H HAVE_LZ4HC_H HAVE_LIBZSTD HAVE_ZSTD_H HAVE_ZSTD_compressStream \
         HAVE_LIBXML2 HAVE_LIBXML_XMLREADER_H HAVE_LIBXML_XMLWRITER_H \
         HAVE_ICONV HAVE_ICONV_H ${os_have}; do
  grep -qE "^#define $d( 1)?\$" "$f" \
    || { echo "zig-libarchive: $d not set in config.h" >&2; grep -E "^#define (HAVE_(LIB|ICONV|BCRYPT|OPENSSL|LZ|ZSTD|BZ)|ARCHIVE_CRYPTO)" "$f" >&2; exit 1; }
done
for d in HAVE_LIBNETTLE HAVE_LIBMBEDCRYPTO HAVE_LIBLZO2 HAVE_LIBB2 HAVE_LIBEXPAT HAVE_LIBBSDXML HAVE_LIBACL HAVE_LIBATTR \
         HAVE_LIBPCREPOSIX HAVE_LIBPCRE2POSIX; do
  ! grep -qE "^#define $d( 1)?\$" "$f" \
    || { echo "zig-libarchive: $d is set in config.h" >&2; exit 1; }
done
cmake --build _build
# no dllimport reference to a static zig-* library (the listing first, so
# a failing llvm-nm stops the build under set -e)
undef=$(llvm-nm -u _build/libarchive/libarchive.a)
[ -n "$undef" ] || { echo "zig-libarchive: llvm-nm listed nothing" >&2; exit 1; }
if grep -E '__imp_(BZ2_|lzma_|LZ4_|ZSTD_|xml|inflate|deflate|crc32|zlib|libiconv|iconv|locale_charset|EVP_|OPENSSL_|OpenSSL_)' <<< "$undef"; then
  echo "zig-libarchive: dllimport references to static libraries in libarchive.a" >&2; exit 1
fi
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
# share/man: the man pages; bin/: nothing (no programs), removed in case;
# lib/cmake: a CMake config naming the build's library paths (if any)
rm -rf "$z/bin" "$z/share" "$z/lib/cmake"

# libarchive.pc: CMake writes Libs.private from the libraries' file names
# (-lz -lbz2 -llzma -llz4 -lzstd -lxml2 -liconv -lcharset -lssl -lcrypto
# -lbcrypt) and leaves Requires.private empty (only the autotools build
# fills it). The zig-* libraries go to Requires.private by their .pc names,
# whose Libs bring their own system libraries (libcrypto: ws2_32, gdi32,
# crypt32, ...; libxml-2.0: ws2_32). -lssl goes: libarchive.a calls no
# SSL_* function (FindOpenSSL's OPENSSL_LIBRARIES has both). -lcharset
# goes: libarchive calls locale_charset, which zig-libiconv's libiconv.a
# defines too (iconv.pc's -liconv), and naming libcharset.a as well puts
# the symbol twice in the closure. Libs.private keeps the Windows
# libraries libarchive.a calls itself: bcrypt (CNG) and advapi32
# (CryptAcquireContext, CryptGenRandom, the CryptoAPI hashes; zig links it
# by default, named for CONTRACT 3).
# Cflags.private -DLIBARCHIVE_STATIC (archive.h dllimports every function
# without it) becomes Cflags in close-pc.
pcf="$z/lib/pkgconfig/libarchive.pc"
grep -qE '^Cflags\.private: -DLIBARCHIVE_STATIC *$' "$pcf" \
  || { echo "zig-libarchive: unexpected Cflags.private in libarchive.pc:" >&2; cat "$pcf" >&2; exit 1; }
# Linux and macOS: the same without -lbcrypt (no CNG); the glibc system
# libraries CMake adds there (-ldl for libcrypto's dlopen on linux) stay
# as the build wrote them (slice7 D199).
lp=$(sed -n -E 's/^Libs\.private: *//p' "$pcf" | tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' ')
case "${target_platform}" in
  win-*)
    wantlp="-lbcrypt -lbz2 -lcharset -lcrypto -liconv -llz4 -llzma -lssl -lxml2 -lz -lzstd "
    newlp="-lbcrypt -ladvapi32"
    ;;
  *)
    case "${target_platform}" in
      osx-*) wantlp="-lbz2 -lcharset -liconv -llz4 -llzma -lxml2 -lz -lzstd " ;;
      *) wantlp="-lbz2 -lcharset -lcrypto -liconv -llz4 -llzma -lssl -lxml2 -lz -lzstd " ;;
    esac
    newlp=$(tr ' ' '\n' <<< "$lp" | grep -xE -- '-l(dl|pthread|m|rt)' | tr '\n' ' ' || true)
    newlp="${newlp% }"
    lp=$(tr ' ' '\n' <<< "$lp" | grep -vxE -- '-l(dl|pthread|m|rt)' | sed '/^$/d' | tr '\n' ' ')
    ;;
esac
[ "$lp" = "$wantlp" ] || [ "$lp" = "${wantlp/-lcharset /}" ] \
  || { echo "zig-libarchive: unexpected Libs.private in libarchive.pc ($lp):" >&2; cat "$pcf" >&2; exit 1; }
# libcrypto on Windows and linux only (macOS: CommonCrypto, in libSystem)
case "${target_platform}" in
  osx-*) crypto= ;;
  *) crypto=" libcrypto" ;;
esac
sed -i -E \
  -e "s/^Libs\.private:.*\$/Libs.private: ${newlp}/" \
  -e "s/^Requires\.private:.*\$/Requires.private: zlib bzip2 liblzma liblz4 libzstd libxml-2.0 iconv${crypto}/" \
  "$pcf"
zig-toolchain close-pc "$pcf"
req=$(sed -n -E 's/^Requires: *//p' "$pcf" | tr ', ' '\n\n' | sed '/^$/d' | sort | tr '\n' ' ')
wantreq="bzip2 iconv libcrypto liblz4 liblzma libxml-2.0 libzstd zlib "
[ -n "$crypto" ] || wantreq="${wantreq/libcrypto /}"
[ "$req" = "$wantreq" ] \
  || { echo "zig-libarchive: unexpected Requires in libarchive.pc ($req):" >&2; cat "$pcf" >&2; exit 1; }
install -Dm644 COPYING "$z/licenses/libarchive/COPYING"
# Notices of code in libarchive.a that COPYING names without its text or
# does not name, which exist only in the source files' header comments
# (slice13 D437): the compress(1) LZW code in
# archive_read_support_filter_compress.c and
# archive_write_add_filter_compress.c, the BSD file-flags code in
# archive_entry.c and archive_umask.c (The Regents of the University of
# California, BSD-3-Clause); OpenBSD arc4random in archive_random.c
# (David Mazieres, Damien Miller, ISC; compiled where the C library has no
# arc4random_buf, as glibc 2.17); xxhash.c (Yann Collet, BSD-2-Clause;
# compiled with lz4); archive_rb.c and archive_pack_dev.c (The NetBSD
# Foundation, BSD-2-Clause); the PostgreSQL-derived error mapping in
# archive_windows.c (PostgreSQL Global Development Group and The Regents
# of the University of California, PostgreSQL licence; Windows only).
# Every notice is installed on every subdir.
# notice <file> <a> <b> <line a> <line b>: lines a-b of <file>, headed by
# the file name, after checking lines a and b (a moved header stops the
# build)
notice() {
  [ "$(sed -n "$2p" "$1")" = "$4" ] && [ "$(sed -n "$3p" "$1")" = "$5" ] \
    || { echo "zig-libarchive: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  printf '%s, lines %s-%s:\n' "$1" "$2" "$3"
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
{
  notice libarchive/archive_read_support_filter_compress.c 33 62 ' * Copyright (c) 1985, 1986, 1992, 1993' ' * SUCH DAMAGE.'
  echo
  notice libarchive/archive_write_add_filter_compress.c 27 56 ' * Copyright (c) 1985, 1986, 1992, 1993' ' * SUCH DAMAGE.'
} > _lic/compress-NOTICE
notice libarchive/archive_entry.c 1843 1868 ' * Copyright (c) 1993' ' * SUCH DAMAGE.' > _lic/archive_entry-fflags-NOTICE
notice libarchive/archive_umask.c 4 32 ' * Copyright (c) 1989, 1993, 1994' ' * SUCH DAMAGE.' > _lic/archive_umask-NOTICE
notice libarchive/archive_random.c 111 124 ' * Copyright (c) 1996, David Mazieres <dm@uun.org>' ' * OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.' > _lic/arc4random-NOTICE
notice libarchive/xxhash.c 2 27 'xxHash - Fast Hash algorithm' 'OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/xxhash-NOTICE
{
  notice libarchive/archive_rb.c 2 27 ' * Copyright (c) 2001 The NetBSD Foundation, Inc.' ' * POSSIBILITY OF SUCH DAMAGE.'
  echo
  notice libarchive/archive_pack_dev.c 4 29 ' * Copyright (c) 1998, 2001 The NetBSD Foundation, Inc.' ' * POSSIBILITY OF SUCH DAMAGE.'
} > _lic/netbsd-NOTICE
notice libarchive/archive_windows.c 916 954 ' * The following function was modified from PostgreSQL sources and is' 'PROVIDE MAINTENANCE, SUPPORT, UPDATES, ENHANCEMENTS, OR MODIFICATIONS.' > _lic/archive_windows-postgresql-NOTICE
for n in compress archive_entry-fflags archive_umask arc4random xxhash netbsd archive_windows-postgresql; do
  install -Dm644 "_lic/${n}-NOTICE" "$z/licenses/libarchive/${n}-NOTICE"
done

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
