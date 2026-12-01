include(FetchContent)
FetchContent_Declare(moonlight_tinyxml2
  GIT_REPOSITORY https://github.com/leethomason/tinyxml2.git
  GIT_TAG 9148bdf719e997d1f474be6bcc7943881046dba1)
set(tinyxml2_BUILD_TESTING OFF)
set(BUILD_SHARED_LIBS OFF)
FetchContent_MakeAvailable(moonlight_tinyxml2)
add_library(pleazy_moonlight_control STATIC "${CMAKE_CURRENT_LIST_DIR}/control.cpp" "${CMAKE_CURRENT_LIST_DIR}/http.cpp")
target_compile_features(pleazy_moonlight_control PUBLIC cxx_std_17)
target_include_directories(pleazy_moonlight_control PUBLIC "${CMAKE_CURRENT_LIST_DIR}")
target_link_libraries(pleazy_moonlight_control PUBLIC plezy_steam_runtime PRIVATE tinyxml2 mbedtls mbedx509 mbedcrypto)
