#!/usr/bin/env bash
# OpenCV's own CMake build (D1) with two opencv_contrib modules, static
# only (D3), into the sub-prefix (D2), on zig-zlib, zig-libpng,
# zig-libjpeg, zig-libtiff, zig-libwebp and zig-openjpeg from the host env.
# zig-toolchain's activation script set CMAKE_ARGS, ZIG_LIBS_PREFIX, CC,
# CXX, ...
set -euo pipefail
: "${ZIG_LIBS_PREFIX:?zig-toolchain activation did not run}"
# both zigs (D11, slice8 D250): $ZIG_BIN, upstream zig, when the default
# leg sets it, else the build env's conda-forge zig; either way
# the zig the wrappers run must be the variant's version
zig_bin="${ZIG_BIN:-}"; v=$("${zig_bin:-zig}" version)
echo "zig-opencv: ZIG_BIN='${zig_bin}' zig version: $v ($(command -v "${zig_bin:-zig}"))"
[ "$v" = "${ZIG_VERSION}" ] || { echo "zig-opencv: zig is $v, variants.yaml says ${ZIG_VERSION}" >&2; exit 1; }
z="${ZIG_LIBS_PREFIX}"

# Modules (OPENCV-D2): BUILD_LIST is the set CRAN's opencv links on
# Windows from its own bundle (Makevars.win: ml objdetect photo stitching
# wechat_qrcode dnn video calib3d xfeatures2d features2d highgui flann
# videoio imgcodecs imgproc core), which covers what opencv and
# rip.opencv call; from opencv_contrib only xfeatures2d (opencv's
# keypoints; its Makevars.win takes a pkg-config opencv4 only when the
# libraries name xfeatures2d) and wechat_qrcode (opencv includes
# wechat_qrcode.hpp for every OpenCV >= 4.5.2). No gapi (it downloads
# ADE), no Python, Java, JS, apps, tests, perf tests, examples or docs.
#
# No network (OPENCV-D3): OPENCV_DOWNLOAD_TRIES_LIST empty makes every
# ocv_download() fail without a try (a download with a STATUS variable
# only warns: wechat_qrcode's CNN models, which only its tests read; one
# without fails the configure). xfeatures2d's BoostDesc and VGG
# descriptor tables are not fetched (OPENCV_SKIP_FEATURES2D_DOWNLOADING:
# those two descriptors throw; opencv uses FASTForPointSet and
# HarrisLaplaceFeatureDetector). No IPP/ippicv, TBB, KleidiCV, FastCV,
# Orbbec SDK or FFmpeg binaries, each of which OpenCV would download.
# Checked below against CMakeDownloadLog.txt.
#
# Codecs (OPENCV-D4): zlib, PNG, JPEG (IJG 9f, as Rtools45), TIFF, WebP
# and JPEG 2000 (OpenJPEG) from the zig-* packages, never OpenCV's
# bundled copies (BUILD_*=OFF; OpenCV still falls back to them when a
# library is not found, so the bundled archives are checked below). OpenJPEG
# through openjpeg/OpenJPEGConfig.cmake and OPJ_STATIC through
# static-defines.cmake. No Jasper, OpenEXR, AVIF, JPEG XL, GDAL, GDCM or
# spng. OpenCV's own GIF, HDR, PNM/PAM, PFM, Sun raster and BMP stay.
# QR decoding with OpenCV's bundled quirc (WITH_QUIRC; no zig-* package
# has it): lib/libquirc.a (OPENCV-D17: OPENCV_3P_LIB_INSTALL_PATH=lib, the
# lib/lib<n>.a layout of CONTRACT 2 that manifest.py reads, instead of
# upstream's lib/opencv4/3rdparty), in opencv4.pc.
#
# dnn without protobuf (OPENCV-D5): WITH_PROTOBUF=OFF, so no Caffe,
# ONNX or TensorFlow importer (they throw); Darknet, Torch and TFLite
# (OpenCV's bundled header-only flatbuffers) stay. wechat_qrcode needs
# dnn only for its optional CNN models; WeChatQRCode() without model files
# (what opencv calls) does not use it.
#
# No GUI and no video backends (OPENCV-D6): highgui with no backend (no
# GTK, Qt, OpenGL, Win32 UI, Wayland, framebuffer; macOS Cocoa off through
# WITH_COCOA, patch 0001, which also drops imgcodecs' CoreGraphics/AppKit
# conversions): imshow, namedWindow, waitKey throw "no GUI backend".
# videoio with its built-in image-sequence and MJPEG backends and, on
# linux only, V4L2 (kernel headers, which zig ships; a camera through
# VideoCapture(0)); no FFmpeg, GStreamer, DirectShow, Media Foundation,
# AVFoundation, Orbbec, Aravis, gPhoto2, XIMEA, librealsense.
# No runtime plugins (PARALLEL, VIDEOIO, HIGHGUI, DNN _ENABLE_PLUGINS
# off: no dlopen of opencv_*_plugin libraries).
#
# Threads (OPENCV-D7): OpenCV's parallel_for on pthreads (linux, and
# Windows through zig's MinGW winpthreads, -lpthread) and GCD on macOS
# (libSystem; parallel.cpp picks it for every __APPLE__ build); no TBB,
# OpenMP or HPX. No OpenCL (WITH_OPENCL=OFF: OpenCV would load the
# system's OpenCL at run time, and on macOS link the OpenCL framework),
# no CUDA, no Vulkan, no LAPACK/Eigen (OpenCV's own), no Intel ITT.
#
# CPU (OPENCV-D8): x86_64 baseline SSE2 (the x86-64 baseline, as
# -mcpu=baseline; OpenCV's default is SSE3), with OpenCV's run-time
# dispatch (SSE4.1 to AVX-512 kernels chosen by cpuid); aarch64 OpenCV's
# default NEON baseline and dispatch. No carotene (NVIDIA's NEON HAL,
# OpenCV's default on ARM, a second bundled archive whose BSD-3 notice is
# only in its source headers): OpenCV's own NEON code, the same module
# set and 3rdparty list on every subdir.
#
# iconv off (CMAKE_DISABLE_FIND_PACKAGE_Iconv): wechat_qrcode's zxing
# converts non-UTF-8 QR payload charsets only with iconv; off on every OS
# alike, as OpenCV's MSVC builds (zxing.hpp), instead of glibc's iconv on
# linux only.
#
# C++17 as Rtools45 (MXE opencv.mk). Build info without timestamp; its
# paths are removed from version_string.inc below (OPENCV-D9).
case "${target_platform}" in
  linux-*) v4l=ON ;;
  *) v4l=OFF ;;
esac
case "${target_platform}" in
  *-64) cpu=(-DCPU_BASELINE=SSE2) ;;
  *) cpu=() ;;
esac
mkdir -p _dlcache
cmake -S . -B _build ${CMAKE_ARGS} \
  -DCMAKE_PROJECT_INCLUDE="$RECIPE_DIR/static-defines.cmake" \
  -DOpenJPEG_DIR="$RECIPE_DIR/openjpeg" \
  -DCMAKE_CXX_STANDARD=17 \
  -DBUILD_SHARED_LIBS=OFF \
  -DOPENCV_EXTRA_MODULES_PATH="$SRC_DIR/opencv_contrib/modules" \
  -DBUILD_LIST=core,imgproc,imgcodecs,videoio,highgui,objdetect,photo,features2d,flann,calib3d,dnn,video,ml,stitching,xfeatures2d,wechat_qrcode \
  -DOPENCV_DOWNLOAD_PATH="$SRC_DIR/_dlcache" \
  -DOPENCV_DOWNLOAD_TRIES_LIST:STRING= \
  -DOPENCV_SKIP_FEATURES2D_DOWNLOADING=ON \
  -DOPENCV_GENERATE_PKGCONFIG=ON \
  -DOPENCV_3P_LIB_INSTALL_PATH=lib \
  -DOPENCV_GENERATE_SETUPVARS=OFF \
  -DOPENCV_ENABLE_NONFREE=OFF \
  -DBUILD_opencv_apps=OFF -DBUILD_opencv_python2=OFF -DBUILD_opencv_python3=OFF \
  -DBUILD_JAVA=OFF -DBUILD_opencv_js=OFF -DBUILD_opencv_world=OFF -DBUILD_opencv_gapi=OFF -DWITH_ADE=OFF \
  -DBUILD_TESTS=OFF -DBUILD_PERF_TESTS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOCS=OFF \
  -DBUILD_PACKAGE=OFF -DINSTALL_C_EXAMPLES=OFF -DINSTALL_PYTHON_EXAMPLES=OFF -DINSTALL_TESTS=OFF \
  -DOPENCV_PYTHON_SKIP_DETECTION=ON -DBUILD_WITH_DEBUG_INFO=OFF \
  -DENABLE_PRECOMPILED_HEADERS=OFF -DENABLE_CCACHE=OFF \
  -DBUILD_INFO_SKIP_TIMESTAMP=ON -DBUILD_INFO_SKIP_EXTRA_MODULES=ON \
  -DBUILD_ZLIB=OFF -DBUILD_PNG=OFF -DBUILD_JPEG=OFF -DBUILD_TIFF=OFF -DBUILD_WEBP=OFF \
  -DBUILD_OPENJPEG=OFF -DBUILD_JASPER=OFF -DBUILD_OPENEXR=OFF -DBUILD_PROTOBUF=OFF \
  -DBUILD_TBB=OFF -DBUILD_IPP_IW=OFF -DBUILD_ITT=OFF \
  -DWITH_ZLIB_NG=OFF -DWITH_PNG=ON -DWITH_SPNG=OFF -DWITH_JPEG=ON -DWITH_TIFF=ON -DWITH_WEBP=ON \
  -DWITH_OPENJPEG=ON -DWITH_JASPER=OFF -DWITH_OPENEXR=OFF -DWITH_AVIF=OFF -DWITH_JPEGXL=OFF \
  -DWITH_GDAL=OFF -DWITH_GDCM=OFF -DWITH_QUIRC=ON -DWITH_PROTOBUF=OFF \
  -DWITH_IPP=OFF -DWITH_TBB=OFF -DWITH_OPENMP=OFF -DWITH_HPX=OFF -DWITH_PTHREADS_PF=ON \
  -DWITH_OPENCL=OFF -DWITH_CUDA=OFF -DWITH_VULKAN=OFF -DWITH_OPENVX=OFF -DWITH_HALIDE=OFF \
  -DWITH_WEBNN=OFF -DWITH_OPENVINO=OFF -DWITH_ONNX=OFF -DWITH_TIMVX=OFF -DWITH_CANN=OFF \
  -DWITH_LAPACK=OFF -DWITH_EIGEN=OFF -DWITH_ITT=OFF -DWITH_KLEIDICV=OFF -DWITH_FASTCV=OFF \
  -DWITH_CAROTENE=OFF -DWITH_NDSRVP=OFF \
  -DWITH_GTK=OFF -DWITH_QT=OFF -DWITH_OPENGL=OFF -DWITH_WIN32UI=OFF -DWITH_COCOA=OFF \
  -DWITH_WAYLAND=OFF -DWITH_FRAMEBUFFER=OFF -DWITH_VA=OFF -DWITH_VA_INTEL=OFF \
  -DWITH_FFMPEG=OFF -DOPENCV_FFMPEG_SKIP_DOWNLOAD=ON -DWITH_GSTREAMER=OFF \
  -DWITH_DSHOW=OFF -DWITH_MSMF=OFF -DWITH_AVFOUNDATION=OFF -DWITH_V4L="${v4l}" \
  -DWITH_OBSENSOR=OFF -DWITH_1394=OFF -DWITH_ARAVIS=OFF -DWITH_GPHOTO2=OFF -DWITH_XIMEA=OFF \
  -DWITH_LIBREALSENSE=OFF -DWITH_OPENNI=OFF -DWITH_OPENNI2=OFF -DWITH_PVAPI=OFF -DWITH_UEYE=OFF \
  -DPARALLEL_ENABLE_PLUGINS=OFF -DVIDEOIO_ENABLE_PLUGINS=OFF -DHIGHGUI_ENABLE_PLUGINS=OFF \
  -DDNN_ENABLE_PLUGINS=OFF \
  -DCMAKE_DISABLE_FIND_PACKAGE_Iconv=ON \
  "${cpu[@]}"

# no download was tried (OPENCV-D3): ocv_download() logs "#try <n>" before
# each file(DOWNLOAD)
echo "zig-opencv: ocv_download() calls (CMakeDownloadLog.txt):"; grep '^#do_' _build/CMakeDownloadLog.txt || true
if grep -q '^#try' _build/CMakeDownloadLog.txt; then
  echo "zig-opencv: a download was tried" >&2; grep -B2 '^#try' _build/CMakeDownloadLog.txt >&2; exit 1
fi

# getBuildInformation() (modules/core/version_string.inc, written by the
# configure and compiled into libopencv_core.a) lists the compilers,
# flags, install prefix and the libraries found by absolute path: build
# paths (D22), and the build machine's kernel (Host:). The host prefix,
# build prefix and source directory become <host>, <build>, <src>, the
# Host: line goes; the rest of the report stays.
vs=_build/modules/core/version_string.inc
[ -f "$vs" ] || { echo "zig-opencv: $vs missing" >&2; exit 1; }
sed -i -e "s|${PREFIX}|<host>|g" -e "s|${BUILD_PREFIX}|<build>|g" -e "s|${SRC_DIR}|<src>|g" \
  -e '/^"    Host: /d' "$vs"
if grep -n 'rattler-build_\|/bld/' "$vs"; then echo "zig-opencv: build path left in $vs" >&2; exit 1; fi
echo "zig-opencv: build information:"; cat "$vs"

cmake --build _build
cmake --install _build

rm -f "$z"/lib/*.dll.a "$z"/lib/*.lib "$z"/lib/*.so* "$z"/lib/*.dylib
rm -rf "$z/bin"
# Windows: OpenCV installs LICENSE into the install prefix's root
# (CMakeLists.txt, `if(ANDROID OR NOT UNIX)`); the copy in licenses/opencv/
# below is the package's
rm -f "$z/LICENSE"
# lib/cmake/opencv4 goes: OpenCVModules.cmake links the codec archives by
# the host env's absolute paths (as MXE's opencv.mk rewrites); R
# packages configure through opencv4.pc
rm -rf "$z/lib/cmake/opencv4"
# share/opencv4 keeps haarcascades/ and lbpcascades/ (CRAN's opencv finds
# its face cascades at <prefix>/share/opencv4, and its Makevars.win copies
# that directory into the package; on linux its configure's stringized
# -D_DATA_PREFIX loses the path under -std=gnu++17, where `linux` in
# <arch>-linux-gnu is a macro: OPENCV-F17, a consumer-side matter);
# OpenCV's valgrind suppressions go.
# share/licenses/opencv4 (the bundled code's licences) moves to
# licenses/opencv/.
rm -f "$z"/share/opencv4/*.supp
mkdir -p "$z/licenses/opencv"
if [ -d "$z/share/licenses/opencv4" ]; then
  cp -R "$z/share/licenses/opencv4/." "$z/licenses/opencv/"
  rm -rf "$z/share/licenses"
fi
install -m644 LICENSE "$z/licenses/opencv/LICENSE"
install -m644 opencv_contrib/LICENSE "$z/licenses/opencv/opencv_contrib-LICENSE"

# Notices of the third-party and contributed code compiled into the
# archives or installed as headers that the files above do not carry
# (slice13 D437, CONVENTIONS.md): whole notice files with install, header
# notices extracted by line range from the pinned sources, each range
# guarded on its first and last lines (the build fails if the lines are
# not those), and texts the sources name but do not carry vendored in the
# recipe directory (URL and sha256 beside each).
lic="$z/licenses/opencv"
# notice_lines <file> <first> <last> <text in first> <text in last>:
# print lines first-last of <file> after checking both guard lines
notice_lines() {
  sed -n "$2p" "$1" | grep -qF -- "$4" && sed -n "$3p" "$1" | grep -qF -- "$5" \
    || { echo "zig-opencv: $1 lines $2-$3 are not the expected notice" >&2; exit 1; }
  sed -n "$2,$3p" "$1"
}
mkdir -p _lic
# the pre-4.5 OpenCV 3-clause BSD licence ("License Agreement For Open
# Source Computer Vision Library") still heads 482 compiled files and
# installed headers (core.hpp, core/cuda/*.hpp, ...), the "Intel License
# Agreement" variant about 70 of them; COPYRIGHT is the current holder list
install -Dm644 doc/LICENSE_CHANGE_NOTICE.txt "$lic/LICENSE_CHANGE_NOTICE.txt"
install -Dm644 COPYRIGHT "$lic/COPYRIGHT"
notice_lines modules/core/src/array.cpp 3 38 'IMPORTANT: READ BEFORE DOWNLOADING' 'the use of this software, even if advised' > _lic/intel-LICENSE
sed -n 10p modules/core/src/array.cpp | grep -qF 'Intel License Agreement' \
  || { echo "zig-opencv: modules/core/src/array.cpp line 10 is not the Intel License Agreement title" >&2; exit 1; }
# holders some files add inside that BSD header
{
  echo "Additional copyright holders named inside the OpenCV BSD licence header"
  echo "(LICENSE_CHANGE_NOTICE.txt) of these files:"
  for e in \
    'modules/calib3d/src/homography_decomp.cpp:19:Samson Yilma' \
    'modules/videoio/src/cap_images.cpp:13:Nils Hasler' \
    'modules/imgproc/src/min_enclosing_triangle.cpp:38:Ovidiu Parvu' \
    'modules/imgproc/src/blend.cpp:13:Multicoreware' \
    'modules/core/src/copy.cpp:15:SpaceMIT' \
    'modules/core/include/opencv2/core/quaternion.hpp:9:Huawei' \
    'modules/core/include/opencv2/core/quaternion.inl.hpp:9:Huawei' \
    'modules/core/include/opencv2/core/dualquaternion.hpp:9:Huawei' \
    'modules/core/include/opencv2/core/dualquaternion.inl.hpp:9:Huawei'; do
    f=${e%%:*}; r=${e#*:}; n=${r%%:*}; h=${r#*:}
    l=$(sed -n "${n}p" "$f")
    case "$l" in
      *Copyright*"$h"*) printf '%s: %s\n' "$f" "${l#// }" ;;
      *) echo "zig-opencv: $f line $n is not the $h copyright line" >&2; exit 1 ;;
    esac
  done
} > _lic/LICENSE_CHANGE_NOTICE-additional-holders.txt
# WeChat QRCode (Tencent) and the ZXing code it bundles
# (libopencv_wechat_qrcode.a): the module's own notice file
install -Dm644 opencv_contrib/modules/wechat_qrcode/LICENSE "$lic/wechat_qrcode-LICENSE"
# Torch7 THFile/THDiskFile (dnn's Torch importer, built without protobuf)
install -Dm644 modules/dnn/src/torch/COPYRIGHT.txt "$lic/torch-COPYRIGHT.txt"
# FLANN (libopencv_flann.a, include/opencv4/opencv2/flann/*.h): the BSD
# notice of flann.cpp with the holder lines of config.h
{
  notice_lines modules/flann/include/opencv2/flann/config.h 4 5 'Marius Muja' 'David G. Lowe'
  notice_lines modules/flann/src/flann.cpp 2 26 'Software License Agreement (BSD License)' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
} > _lic/flann-LICENSE
# flann/any.h (cdiggins::any, installed, used by miniflann.cpp): its
# copyright lines and the Boost Software License it names without the
# text; the recipe's BSL-1.0.txt is the SPDX License List v3.29.0 text
# (https://raw.githubusercontent.com/spdx/license-list-data/v3.29.0/text/BSL-1.0.txt,
# sha256 84c6ef3ea9e3254a54d0acf5d3e0c61ae011b8fef7dd6940591cf060e6380a8f)
{
  notice_lines modules/flann/include/opencv2/flann/any.h 4 6 'Christopher Diggins' 'Kevlin Henney'
  echo
  cat "${RECIPE_DIR}/BSL-1.0.txt"
} > _lic/flann-any-LICENSE
# fdlibm (Sun Microsystems) in core's softfloat.cpp: both Sun notices
notice_lines modules/core/src/softfloat.cpp 46 63 '====' '====' > _lic/fdlibm-LICENSE
sed -n 47p modules/core/src/softfloat.cpp | grep -qF 'Copyright (C) 1993 by Sun Microsystems' \
  && sed -n 62p modules/core/src/softfloat.cpp | grep -qF 'is preserved.' \
  || { echo "zig-opencv: modules/core/src/softfloat.cpp lines 47, 62 are not the Sun notice" >&2; exit 1; }
# Mersenne Twister MT19937 (core rand.cpp, cv::RNG_MT19937)
notice_lines modules/core/src/rand.cpp 820 848 'Makoto Matsumoto and Takuji Nishimura' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/mt19937-LICENSE
# BSD qsort (University of California) in core datastructs.cpp cvSeqSort
# (the C API is not excluded)
notice_lines modules/core/src/datastructs.cpp 1841 1870 'Copyright (c) 1992, 1993' 'SUCH DAMAGE.' > _lic/bsd-qsort-LICENSE
# Ken Turkowski's cubic solver (core mathfuncs.cpp, cv::solveCubic)
notice_lines modules/core/src/mathfuncs.cpp 1531 1544 'Copyright (C) 1978-1999 Ken Turkowski' 'this copyright notice and the above warranty information.' > _lic/turkowski-LICENSE
# Julien Pommier's sse_mathfun with RJVB's extensions (installed
# core/hal/intrin_math.hpp, v_exp/v_log/v_sin in core and dnn)
notice_lines modules/core/include/opencv2/core/hal/intrin_math.hpp 12 31 'RJVB - extensions' '(this is the zlib license)' > _lic/intrin_math-LICENSE
# APNG Optimizer / apngasm (Max Stepin) in imgcodecs grfmt_png.cpp (WITH_PNG)
notice_lines modules/imgcodecs/src/grfmt_png.cpp 72 98 'APNG Optimizer 1.4' 'This notice may not be removed or altered from any source distribution.' > _lic/apng-LICENSE
# Philipp Wagner (imgproc colormap.cpp; core lda.cpp has the same lines)
notice_lines modules/imgproc/src/colormap.cpp 2 16 'Copyright (c) 2011. Philipp Wagner' 'opensource.org/licenses/bsd-license' > _lic/colormap-LICENSE
cmp -s _lic/colormap-LICENSE <(sed -n '2,16p' modules/core/src/lda.cpp) \
  || { echo "zig-opencv: modules/core/src/lda.cpp lines 2-16 differ from colormap.cpp's" >&2; exit 1; }
# NVIDIA SIMD video-instruction functions (installed core/cuda/simd_functions.hpp)
notice_lines modules/core/include/opencv2/core/cuda/simd_functions.hpp 44 70 'Copyright (c) 2013 NVIDIA Corporation' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/cuda-simd_functions-LICENSE
# Khronos cl_ext.h extract (installed core/opencl/runtime/opencl_svm_hsa_extension.hpp)
notice_lines modules/core/include/opencv2/core/opencl/runtime/opencl_svm_hsa_extension.hpp 15 34 'Copyright (c) 2008-2013 The Khronos Group Inc.' 'MATERIALS OR THE USE OR OTHER DEALINGS IN THE MATERIALS.' > _lic/opencl_svm_hsa_extension-LICENSE
# Darknet parser (Joseph Redmon; dnn darknet_io.cpp)
notice_lines modules/dnn/src/darknet/darknet_io.cpp 45 65 '//MIT License' '//SOFTWARE.' > _lic/darknet-LICENSE
# StackBlur (Mario Klingemann; imgproc stackblur.cpp)
notice_lines modules/imgproc/src/stackblur.cpp 15 36 'Copyright (c) 2010 Mario Klingemann' 'OTHER DEALINGS IN THE SOFTWARE.' > _lic/stackblur-LICENSE
# LOGOS matcher (Stephanie Lowry; xfeatures2d src/logos/*)
notice_lines opencv_contrib/modules/xfeatures2d/src/logos/Logos.cpp 5 25 'MIT License' 'SOFTWARE.' > _lic/logos-LICENSE
# LSD's NFA computation (imgproc lsd.cpp; imgproc.hpp says it was
# published under MIT): upstream's licence, absent from the source,
# vendored as binomial_nfa-LICENSE from
# https://raw.githubusercontent.com/rafael-grompone-von-gioi/binomial_nfa/50807c32233ecbd584fb17afaa475d81c7d67ee7/LICENSE
# (sha256 6a4560440a7fb213869d24a00e6248da8c9464eb7e4f365dcb28cff4d01ed4a3)
install -Dm644 "${RECIPE_DIR}/binomial_nfa-LICENSE" "$lic/binomial_nfa-LICENSE"
# ONNX Runtime einsum logic (dnn einsum_layer.cpp, "borrowed from
# onnxruntime" at eaea34f8): upstream's licence, absent from the source,
# vendored as onnxruntime-LICENSE from
# https://raw.githubusercontent.com/microsoft/onnxruntime/eaea34f8e29df9fb21fab675a3a895084407f306/LICENSE
# (sha256 2f07c72751aed99790b8a4869cf2311df85a860b22ded05fa22803587a48922c)
install -Dm644 "${RECIPE_DIR}/onnxruntime-LICENSE" "$lic/onnxruntime-LICENSE"
# features2d: SIFT (Rob Hess), FAST (Edward Rosten; fast_score.cpp the
# same), AGAST (Elmar Mair; agast_score.cpp the same), BRISK, ORB, ASIFT
# AffineFeature, MSER (Liu Liu)
notice_lines modules/features2d/src/sift.dispatch.cpp 14 69 'Copyright (c) 2006-2010, Rob Hess' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/sift-LICENSE
notice_lines modules/features2d/src/fast.cpp 5 33 'Copyright (c) 2006, 2008 Edward Rosten' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/fast-LICENSE
notice_lines modules/features2d/src/agast.cpp 6 34 'Copyright (C) 2010  Elmar Mair' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/agast-LICENSE
notice_lines modules/features2d/src/brisk.cpp 2 34 'Software License Agreement (BSD License)' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/brisk-LICENSE
notice_lines modules/features2d/src/orb.cpp 2 32 'Software License Agreement (BSD License)' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/orb-LICENSE
notice_lines modules/features2d/src/affine_feature.cpp 7 39 'Software License Agreement (BSD License)' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/affine_feature-LICENSE
notice_lines modules/features2d/src/mser.cpp 1 28 'Redistribution and use in source and binary forms, with or' 'Copyright (C) 2009, Liu Liu All rights reserved.' > _lic/mser-LICENSE
# KAZE and AKAZE (features2d src/kaze/): the headers say "See LICENSE",
# which the source does not carry; upstream's, vendored:
# akaze-LICENSE from
# https://raw.githubusercontent.com/pablofdezalc/akaze/c9c7a3dc875d77923302a08afc0c5a3570e588ee/LICENSE
# (sha256 6cc8c0423679fc8c8e6d7e6b180c32ed3fa31bc5b5c1ae48fb842bec7e2a075f);
# kaze-LICENSE from
# https://raw.githubusercontent.com/pablofdezalc/kaze/d3267c09099d03ddcc72a528f070b8f54a6e2aa3/LICENSE
# (sha256 548ae52accad0b521e587be26aa35f1143db7617b5fdc448d952a5889cb25255),
# verbatim except the accented a of Fernandez on line 1, written a as the
# repo's text is ASCII (this file's sha256
# 0731aebbd5b48fd65d05c0b5150c18a9d5ac4dbf3463a5a4fc5bc959ad4ed3da)
install -Dm644 "${RECIPE_DIR}/kaze-LICENSE" "$lic/kaze-LICENSE"
install -Dm644 "${RECIPE_DIR}/akaze-LICENSE" "$lic/akaze-LICENSE"
# calib3d: five-point solver (Bo Li), IPPE (Toby Collins), LMSolve port
# (Miroslav Balda), RHO, SQPnP (with the FOAM part's Lourakis
# copyright), USAC bundle adjustment (Viktor Larsson) and DLS solver
# (with its author lines)
notice_lines modules/calib3d/src/five-point.cpp 6 29 'Copyright (c) 2013, Bo Li' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/five-point-LICENSE
notice_lines modules/calib3d/src/ippe.cpp 9 33 'Copyright 2017 Toby Collins' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/ippe-LICENSE
notice_lines modules/calib3d/src/levmarq.cpp 51 74 'Copyright (c) 2007, Miroslav Balda' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/levmarq-LICENSE
notice_lines modules/calib3d/src/rho.cpp 9 35 'BSD 3-Clause License' 'even if advised of the possibility of such damage.' > _lic/rho-LICENSE
{
  notice_lines modules/calib3d/src/sqpnp.cpp 15 43 'BSD 3-Clause License' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
  echo
  notice_lines modules/calib3d/src/sqpnp.cpp 737 739 'Copyright (C) 2019 Manolis Lourakis' 'Heraklion, Crete, Greece.'
} > _lic/sqpnp-LICENSE
notice_lines modules/calib3d/src/usac/bundle.cpp 1 27 'Copyright (c) 2020, Viktor Larsson' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/usac-bundle-LICENSE
notice_lines modules/calib3d/src/usac/dls_solver.cpp 5 38 'Copyright (C) 2019 Czech Technical University.' 'Modification: Maksym Ivashechkin' > _lic/usac-dls_solver-LICENSE
# imgproc: Bayer demosaicing (MD-Mathematische Dienste), phase correlation
# (William Lucas), convex polygon intersection (Joseph O'Rourke)
notice_lines modules/imgproc/src/demosaicing.cpp 48 84 'IMPORTANT: READ BEFORE DOWNLOADING, COPYING, INSTALLING OR USING.' 'THE POSSIBILITY OF SUCH DAMAGE.' > _lic/demosaicing-LICENSE
notice_lines modules/imgproc/src/phasecorr.cpp 6 36 'Software License Agreement (BSD License)' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/phasecorr-LICENSE
notice_lines modules/imgproc/src/geometry.cpp 261 267 "Written by Joseph O'Rourke." 'not removed.' > _lic/geometry-NOTICE
# LIBSVM 2.6 (ml svm.cpp)
notice_lines modules/ml/src/svm.cpp 59 88 'Copyright (c) 2000-2003 Chih-Chung Chang and Chih-Jen Lin' 'EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.' > _lic/libsvm-LICENSE
# xfeatures2d: DAISY (Engin Tola), FREAK (EPFL LTS2)
notice_lines opencv_contrib/modules/xfeatures2d/src/daisy.cpp 2 34 'Software License Agreement (BSD License)' 'POSSIBILITY OF SUCH DAMAGE.' > _lic/daisy-LICENSE
notice_lines opencv_contrib/modules/xfeatures2d/src/freak.cpp 3 31 'Signal processing laboratory 2, EPFL' 'even if advised of the possibility of such damage.' > _lic/freak-LICENSE
for f in _lic/*; do install -Dm644 "$f" "$lic/${f#_lic/}"; done
echo "zig-opencv: installed files outside include/:"; (cd "$z" && find . -path ./include -prune -o -type f -print | sort)
[ -f "$z/share/opencv4/haarcascades/haarcascade_frontalface_alt.xml" ] \
  || { echo "zig-opencv: share/opencv4/haarcascades missing" >&2; exit 1; }

# bundled third-party archives (OpenCV builds them into
# _build/3rdparty/lib): quirc only; anything else would be a bundled copy
# of a library a zig-* package provides (or carotene). quirc is installed
# as lib/libquirc.a (OPENCV-D17), nothing under lib/opencv4.
[ -f _build/3rdparty/lib/libquirc.a ] && [ -f "$z/lib/libquirc.a" ] \
  || { echo "zig-opencv: libquirc.a missing" >&2; exit 1; }
for f in _build/3rdparty/lib/*; do
  case "$(basename "$f")" in
    libquirc.a) ;;
    *) echo "zig-opencv: unexpected bundled library $f" >&2; exit 1 ;;
  esac
done
[ ! -e "$z/lib/opencv4" ] || { echo "zig-opencv: $z/lib/opencv4 exists" >&2; exit 1; }

# opencv4.pc: upstream's Libs.private names each codec archive by the
# host env's lib directory (-L<sub-prefix>/lib -lpng -ljpeg -ltiff -lwebp
# ... -lz, fix_prefix in cmake/OpenCVGenPkgconfig.cmake), which is not the
# codecs' closure (libtiff's zstd, xz, libdeflate are missing). Those
# words go, and Requires.private names the zig-* modules, whose closed
# .pc files give the closure. -lquirc and the system libraries stay; the
# 3rdparty -L${exec_prefix}/lib (OPENCV-D17) goes, Libs has it. Closed
# and relocatable (close-pc), with -lc++ (OpenCV is C++; zig c++ links
# libc++ for a C++ consumer, a C one needs the word).
pc="$z/lib/pkgconfig/opencv4.pc"
echo "zig-opencv: opencv4.pc as installed:"; cat "$pc"
awk -v zl="-L$z/lib" -v el='-L${exec_prefix}/lib' '
  BEGIN { split("-lpng -lpng16 -ljpeg -ltiff -lwebp -lwebpmux -lwebpdemux -lsharpyuv -lopenjp2 -lz", d, " "); for (i in d) drop[d[i]] = 1 }
  /^Libs.private:/ {
    out = "Libs.private:"
    for (i = 2; i <= NF; i++) { if ($i == zl || $i == el || ($i in drop)) continue; out = out " " $i }
    print out; next
  }
  { print }' "$pc" > "$pc.new"
mv "$pc.new" "$pc"
printf 'Requires.private: libpng libjpeg libtiff-4 libwebp libwebpmux libwebpdemux libopenjp2 zlib\n' >> "$pc"
zig-toolchain close-pc --libs "-lc++" "$pc"
echo "zig-opencv: opencv4.pc closed:"; cat "$pc"

# which zig built this package (slice8 D250): <sub-prefix>/provenance/<pkg>.txt
zig-toolchain provenance
