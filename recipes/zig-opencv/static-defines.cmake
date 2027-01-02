# CMAKE_PROJECT_INCLUDE for zig-opencv (build.sh): the static-library
# defines for every compile. OpenJPEG's openjpeg.h declares its API
# dllimport on Windows unless OPJ_STATIC is defined (zig-openjpeg's
# libopenjp2.pc has it in Cflags); OpenCV reads only the include directory
# and the archive (openjpeg/OpenJPEGConfig.cmake, OPENCV-D4).
add_compile_definitions(OPJ_STATIC)
