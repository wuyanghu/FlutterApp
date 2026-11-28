# The Flutter tooling requires that developers have CMake 3.10 or later
# installed. You should not increase this version, as doing so will cause
# the plugin to fail to compile for some customers of the plugin.
cmake_minimum_required(VERSION 3.10)

project(log_core_ffi_library VERSION 0.0.1 LANGUAGES C)

add_library(log_core_ffi SHARED
  "log_core_ffi.c"
)

set_target_properties(log_core_ffi PROPERTIES
  PUBLIC_HEADER log_core_ffi.h
  OUTPUT_NAME "log_core_ffi"
)

target_compile_definitions(log_core_ffi PUBLIC DART_SHARED_LIB)

if (ANDROID)
  # Support Android 15 16k page size
  target_link_options(log_core_ffi PRIVATE "-Wl,-z,max-page-size=16384")
endif()
