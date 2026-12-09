// Linux-only qualification helper: select the graph optimizer level before every
// session creation without changing the published Sherpa wrapper or model files.
#include "onnxruntime_c_api.h"
#include <cstdio>
#include <cstdlib>
#include <dlfcn.h>
#include <mutex>

namespace {
const OrtApiBase* original_base;
const OrtApi* original_api;
OrtApi copied_api;
OrtApiBase copied_base;
std::once_flag initialized;
GraphOptimizationLevel level;

OrtStatus* set_level(const OrtSessionOptions* options) {
  return original_api->SetSessionGraphOptimizationLevel(const_cast<OrtSessionOptions*>(options), level);
}
OrtStatus* ORT_API_CALL create_session(const OrtEnv* env, const char* path,
  const OrtSessionOptions* options, OrtSession** out) noexcept {
  if (auto status = set_level(options)) return status;
  return original_api->CreateSession(env, path, options, out);
}
OrtStatus* ORT_API_CALL create_from_array(const OrtEnv* env, const void* bytes, size_t size,
  const OrtSessionOptions* options, OrtSession** out) noexcept {
  if (auto status = set_level(options)) return status;
  return original_api->CreateSessionFromArray(env, bytes, size, options, out);
}
OrtStatus* ORT_API_CALL create_prepacked(const OrtEnv* env, const char* path,
  const OrtSessionOptions* options, OrtPrepackedWeightsContainer* packed, OrtSession** out) noexcept {
  if (auto status = set_level(options)) return status;
  return original_api->CreateSessionWithPrepackedWeightsContainer(env, path, options, packed, out);
}
OrtStatus* ORT_API_CALL create_array_prepacked(const OrtEnv* env, const void* bytes, size_t size,
  const OrtSessionOptions* options, OrtPrepackedWeightsContainer* packed, OrtSession** out) noexcept {
  if (auto status = set_level(options)) return status;
  return original_api->CreateSessionFromArrayWithPrepackedWeightsContainer(env, bytes, size, options, packed, out);
}
const OrtApi* ORT_API_CALL get_api(uint32_t version) noexcept {
  if (version > ORT_API_VERSION) return nullptr;
  return &copied_api;
}
void initialize() {
  // RTLD_NEXT may not see RTLD_LOCAL dependencies loaded by Dart. Open the exact
  // absolute candidate path explicitly, then resolve only from that handle.
  const char* runtime = std::getenv("PLEAZYNG_ORT_LIBRARY");
  const char* optimizer = std::getenv("PLEAZYNG_ORT_OPTIMIZATION");
  if (!runtime || !optimizer) std::abort();
  void* handle = dlopen(runtime, RTLD_NOW | RTLD_LOCAL);
  if (!handle) { std::fprintf(stderr, "%s\n", dlerror()); std::abort(); }
  auto entry = reinterpret_cast<const OrtApiBase*(*)()>(dlsym(handle, "OrtGetApiBase"));
  if (!entry) std::abort();
  original_base = entry();
  original_api = original_base->GetApi(ORT_API_VERSION);
  if (!original_api) std::abort();
  copied_api = *original_api;
  copied_api.CreateSession = create_session;
  copied_api.CreateSessionFromArray = create_from_array;
  copied_api.CreateSessionWithPrepackedWeightsContainer = create_prepacked;
  copied_api.CreateSessionFromArrayWithPrepackedWeightsContainer = create_array_prepacked;
  copied_base = *original_base;
  copied_base.GetApi = get_api;
  int requested = std::atoi(optimizer);
  if (requested != 0 && requested != 1 && requested != 2 && requested != 99) std::abort();
  level = static_cast<GraphOptimizationLevel>(requested);
  Dl_info information{};
  if (!dladdr(reinterpret_cast<void*>(entry), &information)) std::abort();
  std::fprintf(stderr, "PLEAZYNG_ORT_PROBE level=%d version=%s library=%s\n", requested,
    original_base->GetVersionString(), information.dli_fname);
}
}
extern "C" ORT_EXPORT const OrtApiBase* ORT_API_CALL OrtGetApiBase() noexcept {
  std::call_once(initialized, initialize);
  return &copied_base;
}
