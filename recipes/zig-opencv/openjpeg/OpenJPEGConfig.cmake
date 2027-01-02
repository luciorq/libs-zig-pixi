# OpenJPEG_DIR for zig-opencv (build.sh, OPENCV-D4): OpenCV finds OpenJPEG
# only through find_package(OpenJPEG) in config mode
# (cmake/OpenCVFindLibsGrfmt.cmake) and otherwise builds its bundled copy.
# zig-openjpeg installs no CMake config (its build.sh removes
# lib/cmake/openjpeg-2.5), so this file gives OpenCV the variables it reads
# (OPENJPEG_{MAJOR,MINOR,BUILD}_VERSION, OPENJPEG_INCLUDE_DIRS,
# OPENJPEG_LIBRARIES) for zig-openjpeg in the sub-prefix (the toolchain
# file's CMAKE_FIND_ROOT_PATH). OPJ_STATIC: static-defines.cmake.
find_path(OPENJPEG_INCLUDE_DIRS openjpeg.h opj_config.h PATH_SUFFIXES openjpeg-2.5 NO_CACHE)
find_library(OPENJPEG_LIBRARIES NAMES openjp2 NO_CACHE)
if(NOT OPENJPEG_INCLUDE_DIRS OR NOT OPENJPEG_LIBRARIES)
  set(OpenJPEG_FOUND FALSE)
  return()
endif()
file(STRINGS "${OPENJPEG_INCLUDE_DIRS}/opj_config.h" _zo_v REGEX "^#define OPJ_VERSION_(MAJOR|MINOR|BUILD) ")
foreach(_zo_l IN LISTS _zo_v)
  if(_zo_l MATCHES "^#define OPJ_VERSION_(MAJOR|MINOR|BUILD) +([0-9]+)")
    set(OPENJPEG_${CMAKE_MATCH_1}_VERSION "${CMAKE_MATCH_2}")
  endif()
endforeach()
unset(_zo_v)
unset(_zo_l)
set(OpenJPEG_VERSION "${OPENJPEG_MAJOR_VERSION}.${OPENJPEG_MINOR_VERSION}.${OPENJPEG_BUILD_VERSION}")
set(OpenJPEG_FOUND TRUE)
