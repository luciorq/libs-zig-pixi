# zig-toolchain: CMake toolchain file for aarch64-apple-darwin (zig -target aarch64-macos.13.0).
# Compilers and binutils are the zig-toolchain wrappers beside this file
# (<prefix>/bin). find_* looks ONLY in the private sub-prefix
# <envdir>/zig-libs/aarch64-macos for libraries, headers and packages, and NEVER
# there for programs, so the build env's perl, sqlite3, ... are found.
set(CMAKE_SYSTEM_NAME Darwin)
set(CMAKE_SYSTEM_PROCESSOR arm64)

# Cross-building for macOS from linux: no SDK and no xcrun. zig brings
# libSystem's headers and stubs and passes the floor through -target, so
# CMake must add no -isysroot, -arch or -mmacosx-version-min of its own.
set(CMAKE_OSX_SYSROOT "" CACHE PATH "")
set(CMAKE_OSX_ARCHITECTURES "" CACHE STRING "")
set(CMAKE_OSX_DEPLOYMENT_TARGET "" CACHE STRING "")

get_filename_component(_ZT_BIN "${CMAKE_CURRENT_LIST_DIR}/../../bin" ABSOLUTE)
set(CMAKE_C_COMPILER   "${_ZT_BIN}/aarch64-apple-darwin-cc")
set(CMAKE_CXX_COMPILER "${_ZT_BIN}/aarch64-apple-darwin-c++")
set(CMAKE_AR           "${_ZT_BIN}/aarch64-apple-darwin-ar" CACHE FILEPATH "")
set(CMAKE_RANLIB       "${_ZT_BIN}/aarch64-apple-darwin-ranlib" CACHE FILEPATH "")
# Never the build machine's binutils (CMakeFindBinUtils would find
# /usr/bin/strip, nm, ...): strip is a no-op, the others fail with a clear
# message (add llvm-tools to the build env and set these per recipe if a
# project needs them). Linking goes through the compiler wrappers, never
# CMAKE_LINKER.
set(CMAKE_STRIP        "${_ZT_BIN}/aarch64-apple-darwin-strip" CACHE FILEPATH "")
set(CMAKE_NM           "${_ZT_BIN}/aarch64-apple-darwin-nm" CACHE FILEPATH "")
set(CMAKE_OBJDUMP      "${_ZT_BIN}/aarch64-apple-darwin-objdump" CACHE FILEPATH "")
set(CMAKE_OBJCOPY      "${_ZT_BIN}/aarch64-apple-darwin-objcopy" CACHE FILEPATH "")
set(CMAKE_READELF      "${_ZT_BIN}/aarch64-apple-darwin-readelf" CACHE FILEPATH "")
set(CMAKE_ADDR2LINE    "${_ZT_BIN}/aarch64-apple-darwin-addr2line" CACHE FILEPATH "")
set(CMAKE_LINKER       "${_ZT_BIN}/aarch64-apple-darwin-ld" CACHE FILEPATH "")
# CMake requires install_name_tool on Apple as soon as a project enables
# C++ (hdf4: "Could not find install_name_tool"), though only shared
# libraries and executables use it at install. Static builds never do:
# the no-op strip wrapper stands in (slice7 S7-F37).
set(CMAKE_INSTALL_NAME_TOOL "${_ZT_BIN}/aarch64-apple-darwin-strip" CACHE FILEPATH "")
# R packages are shared objects: every object of a static archive is PIC
# (the cc/c++ wrappers add -fPIC for linux anyway; slice7 D176).
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
# Imported targets' include dirs as -I, not -isystem (slice7 D188): zig
# searches its own libc headers before -isystem dirs, and those include
# zlib.h 1.2.12 and iconv.h for macOS (any-darwin-any) and glibc's iconv.h
# for linux, which would shadow zig-zlib's and zig-libiconv's
# (ZLIB::ZLIB, Iconv::Iconv). pkg-config consumers get -I already.
set(CMAKE_NO_SYSTEM_FROM_IMPORTED ON)

# The sub-prefix: $ZIG_LIBS_PREFIX (activation script), else conda's host
# prefix layout.
if(DEFINED ENV{ZIG_LIBS_PREFIX} AND NOT "$ENV{ZIG_LIBS_PREFIX}" STREQUAL "")
  set(_ZT_LIBS "$ENV{ZIG_LIBS_PREFIX}")
else()
  set(_ZT_LIBS "$ENV{PREFIX}/zig-libs/aarch64-macos")
endif()
set(CMAKE_FIND_ROOT_PATH "${_ZT_LIBS}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
