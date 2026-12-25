find_program(PLEAZYNG_GO_TOOL go REQUIRED)
set(PLEAZYNG_PRIVATE_NETWORK_ROOT "@PLEAZYNG_PRIVATE_NETWORK_ROOT@")
file(GLOB_RECURSE PLEAZYNG_PRIVATE_NETWORK_SOURCE_FILES CONFIGURE_DEPENDS
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/native/private_network/*.go"
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/native/private_network/go.mod"
  "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/native/private_network/go.sum")
if(CMAKE_SYSTEM_PROCESSOR STREQUAL "aarch64")
  set(PLEAZYNG_GO_ARCH arm64)
  set(PLEAZYNG_GOARM "")
elseif(CMAKE_SYSTEM_PROCESSOR STREQUAL "armv7")
  set(PLEAZYNG_GO_ARCH arm)
  set(PLEAZYNG_GOARM 7)
elseif(CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
  set(PLEAZYNG_GO_ARCH amd64)
  set(PLEAZYNG_GOARM "")
else()
  message(FATAL_ERROR "Unsupported Vega private-network architecture: ${CMAKE_SYSTEM_PROCESSOR}")
endif()
string(REPLACE "\"" "" PLEAZYNG_CGO_CFLAGS "${CMAKE_C_FLAGS}")
set(PLEAZYNG_NETWORK_LIBRARY "${CMAKE_CURRENT_BINARY_DIR}/libpleazyng_network.so")
add_custom_command(OUTPUT "${PLEAZYNG_NETWORK_LIBRARY}"
  COMMAND ${CMAKE_COMMAND} -E env
    "CC=${CMAKE_C_COMPILER}"
    "CGO_CFLAGS=${PLEAZYNG_CGO_CFLAGS}"
    "CGO_LDFLAGS=${PLEAZYNG_CGO_CFLAGS}"
    "GOOS=linux" "GOARCH=${PLEAZYNG_GO_ARCH}" "GOARM=${PLEAZYNG_GOARM}" "CGO_ENABLED=1"
    "${PLEAZYNG_GO_TOOL}" build -trimpath -mod=readonly -tags=ts_omit_logtail -buildmode=c-shared
    -o "${PLEAZYNG_NETWORK_LIBRARY}" .
  DEPENDS ${PLEAZYNG_PRIVATE_NETWORK_SOURCE_FILES}
  WORKING_DIRECTORY "${PLEAZYNG_PRIVATE_NETWORK_ROOT}/native/private_network"
  VERBATIM)
add_custom_target(pleazyng_private_network DEPENDS "${PLEAZYNG_NETWORK_LIBRARY}")
add_dependencies(PleazyngPrivateNetwork pleazyng_private_network)
target_link_libraries(PleazyngPrivateNetwork PRIVATE "${PLEAZYNG_NETWORK_LIBRARY}")
install(FILES "${PLEAZYNG_NETWORK_LIBRARY}" DESTINATION lib)
