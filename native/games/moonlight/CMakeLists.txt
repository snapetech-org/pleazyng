get_filename_component(PLEZY_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../.." ABSOLUTE)
set(PLEZY_MOONLIGHT_SOURCE "${PLEZY_ROOT}/.dart_tool/games/moonlight-common"
    CACHE PATH "Pinned Moonlight Common C source")
if(NOT EXISTS "${PLEZY_MOONLIGHT_SOURCE}/.plezy-recipe")
  message(FATAL_ERROR "Run scripts/games/prepare_moonlight_common.py before configuring")
endif()
# Share the already-pinned crypto and Opus libraries with the Steam receiver.
set(USE_MBEDTLS ON)
set(CMAKE_DISABLE_FIND_PACKAGE_MbedTLS ON)
set(BUILD_SHARED_LIBS OFF)
option(PLEZY_MOONLIGHT_TIZEN_GCC9_COMPAT "Provide the missing AVX2 load intrinsic to Tizen GCC 9" OFF)
add_subdirectory("${PLEZY_MOONLIGHT_SOURCE}" "${CMAKE_CURRENT_BINARY_DIR}/common" EXCLUDE_FROM_ALL)
# In release builds, NDEBUG removes Moonlight's LC_ASSERT reads of its
# lifecycle counters while leaving their writes in place. Clang 23 added
# -Wunused-but-set-global for these file-scope counters. Keep upstream -Werror
# for every other diagnostic and scope this suppression to Linux Clang 23+
# non-debug builds.
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND
   CMAKE_C_COMPILER_ID STREQUAL "Clang" AND
   CMAKE_C_COMPILER_VERSION VERSION_GREATER_EQUAL "23")
  target_compile_options(moonlight-common-c PRIVATE
    "$<$<NOT:$<CONFIG:Debug>>:-Wno-unused-but-set-global>")
endif()
if(PLEZY_MOONLIGHT_TIZEN_GCC9_COMPAT)
  target_compile_options(moonlight-common-c PRIVATE
    -include "${CMAKE_CURRENT_SOURCE_DIR}/embedded/tizen_gcc9_compat.h")
endif()
add_library(plezy_moonlight STATIC transport.cpp)
target_compile_features(plezy_moonlight PUBLIC cxx_std_17)
target_include_directories(plezy_moonlight PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}" PRIVATE "../steam")
target_link_libraries(plezy_moonlight PRIVATE plezy_ihs opus moonlight-common-c)
