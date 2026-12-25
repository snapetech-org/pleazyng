// SPDX-License-Identifier: GPL-3.0-or-later
#include <napi/native_api.h>

#include <algorithm>
#include <cstdlib>
#include <iterator>
#include <memory>
#include <stdexcept>
#include <string>

extern "C" char* PleazyngNetwork(char* input);
extern "C" void PleazyngFree(char* value);

namespace {
constexpr size_t kMaximumRequest = 17 * 1024 * 1024;

struct NetworkWork {
  napi_async_work work = nullptr;
  napi_deferred deferred = nullptr;
  std::string request;
  std::string response;
};

void check(napi_status status) {
  if (status != napi_ok) throw std::runtime_error("Private connection operation failed.");
}

void execute(napi_env, void* opaque) {
  auto* data = static_cast<NetworkWork*>(opaque);
  char* input = static_cast<char*>(std::malloc(data->request.size() + 1));
  if (!input) {
    data->response = R"({"error":"Private connection memory unavailable."})";
    return;
  }
  std::copy(data->request.begin(), data->request.end(), input);
  input[data->request.size()] = '\0';
  char* result = PleazyngNetwork(input);
  std::free(input);
  if (!result) {
    data->response = R"({"error":"Private connection failed."})";
    return;
  }
  data->response = result;
  PleazyngFree(result);
}

void complete(napi_env env, napi_status status, void* opaque) {
  std::unique_ptr<NetworkWork> data(static_cast<NetworkWork*>(opaque));
  napi_delete_async_work(env, data->work);
  if (status != napi_ok) {
    napi_value message, error;
    if (napi_create_string_utf8(env, "Private connection operation failed.", NAPI_AUTO_LENGTH, &message) == napi_ok &&
        napi_create_error(env, nullptr, message, &error) == napi_ok)
      napi_reject_deferred(env, data->deferred, error);
    return;
  }
  napi_value response;
  if (napi_create_string_utf8(env, data->response.data(), data->response.size(), &response) == napi_ok)
    napi_resolve_deferred(env, data->deferred, response);
}

napi_value privateNetwork(napi_env env, napi_callback_info info) {
  try {
    size_t argc = 1;
    napi_value argv[1];
    check(napi_get_cb_info(env, info, &argc, argv, nullptr, nullptr));
    if (argc != 1) throw std::runtime_error("Invalid private connection request.");
    size_t length = 0;
    check(napi_get_value_string_utf8(env, argv[0], nullptr, 0, &length));
    if (length == 0 || length > kMaximumRequest)
      throw std::runtime_error("Private connection request is too large.");
    auto data = std::make_unique<NetworkWork>();
    data->request.resize(length + 1);
    check(napi_get_value_string_utf8(env, argv[0], data->request.data(), data->request.size(), &length));
    data->request.resize(length);
    napi_value promise, label;
    check(napi_create_promise(env, &data->deferred, &promise));
    check(napi_create_string_utf8(env, "Pleazyng private connection", NAPI_AUTO_LENGTH, &label));
    check(napi_create_async_work(env, nullptr, label, execute, complete, data.get(), &data->work));
    if (napi_queue_async_work(env, data->work) != napi_ok) {
      napi_delete_async_work(env, data->work);
      throw std::runtime_error("Private connection operation could not be scheduled.");
    }
    data.release();
    return promise;
  } catch (const std::exception& error) {
    napi_throw_error(env, nullptr, error.what());
    return nullptr;
  }
}

napi_value registerModule(napi_env env, napi_value exports) {
  const napi_property_descriptor methods[] = {
      {"request", nullptr, privateNetwork, nullptr, nullptr, nullptr, napi_default, nullptr},
  };
  napi_define_properties(env, exports, std::size(methods), methods);
  return exports;
}

napi_module module = {1, 0, nullptr, registerModule, "pleazyng_private_network", nullptr, {0}};
__attribute__((constructor)) void registerPrivateNetwork() { napi_module_register(&module); }
}  // namespace
