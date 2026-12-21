cmake_minimum_required(VERSION 3.18)

# =============================================================================
# third_party: sentry-native (VERSION.txt), MIT licence, with libunwind (Linux, MIT) and libunwindstack (Android, Apache 2.0).
#  - backend "inproc": the crash is written down inside the game itself, no second program is needed.
#  - transport "none": no network code at all. GMSentry's GML sends the reports.
# =============================================================================
enable_language(C)
if(UNIX AND NOT APPLE)
  enable_language(ASM)
endif()

set(SENTRY_BUILD_SHARED_LIBS OFF CACHE BOOL "" FORCE)
set(SENTRY_BACKEND inproc CACHE STRING "" FORCE)
set(SENTRY_TRANSPORT none CACHE STRING "" FORCE)
set(SENTRY_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(SENTRY_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(SENTRY_ENABLE_INSTALL OFF CACHE BOOL "" FORCE)
set(SENTRY_SCREENSHOT none CACHE STRING "" FORCE)
set(SENTRY_PIC ON CACHE BOOL "" FORCE)
set(CMAKE_C_VISIBILITY_PRESET hidden)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
if(NOT MSVC)
  add_compile_options("-ffile-prefix-map=${CMAKE_SOURCE_DIR}=." -w)
endif()

add_subdirectory(sentry-native)
add_library(ext_third_party INTERFACE)
target_include_directories(ext_third_party SYSTEM INTERFACE "${CMAKE_CURRENT_LIST_DIR}/sentry-native/include")
target_compile_definitions(ext_third_party INTERFACE SENTRY_BUILD_STATIC=1)
if(IOS OR EXTGEN_IS_IOS)
  # a static library does not take in another one: put sentry-native's own files into ours
  target_sources(${EXT_MAIN_TARGET} PRIVATE $<TARGET_OBJECTS:sentry>)
else()
  target_link_libraries(ext_third_party INTERFACE sentry)
endif()
