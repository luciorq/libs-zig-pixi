# CMAKE_PROJECT_INCLUDE for zig-libheif (build.sh): the static-library
# defines for every compile. libheif's heif_export.h declares the API
# dllexport/dllimport on Windows unless LIBHEIF_STATIC_BUILD is defined,
# and its libde265 plugin includes de265.h, which needs
# LIBDE265_STATIC_BUILD likewise; libheif's CMake defines neither (its
# FindLIBDE265 reads only paths from libde265.pc).
add_compile_definitions(LIBHEIF_STATIC_BUILD LIBDE265_STATIC_BUILD)
