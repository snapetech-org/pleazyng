cmake_minimum_required(VERSION 3.16)
project(pleazyng_network C)
find_program(GO_TOOL go REQUIRED)
if(CMAKE_SYSTEM_PROCESSOR STREQUAL "arm")
  set(GO_ARCH arm)
elseif(CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
  set(GO_ARCH amd64)
else()
  message(FATAL_ERROR "Unknown Samsung target architecture")
endif()
string(REPLACE "\"" "" NETWORK_FLAGS "${CMAKE_C_FLAGS}")
add_custom_target(private_network ALL
  COMMAND ${CMAKE_COMMAND} -E env "CC=${CMAKE_C_COMPILER}"
    "CGO_CFLAGS=${NETWORK_FLAGS}" "CGO_LDFLAGS=${NETWORK_FLAGS}"
    GOOS=linux GOARCH=${GO_ARCH} GOARM=7 CGO_ENABLED=1
    ${GO_TOOL} build -trimpath -mod=readonly -tags=ts_omit_logtail -buildmode=c-shared
    -o "${CMAKE_BINARY_DIR}/libpleazyng_network.so" .
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}" VERBATIM)
