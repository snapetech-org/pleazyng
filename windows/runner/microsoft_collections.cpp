#include "flutter_window.h"

#include <shobjidl_core.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Services.Store.h>

namespace {

using BillingResult = flutter::MethodResult<flutter::EncodableValue>;

winrt::fire_and_forget ReadMicrosoftCollectionsId(
    HWND owner, std::weak_ptr<void> window_lifetime, std::string ticket,
    std::string publisher_user_id, std::unique_ptr<BillingResult> result) {
  const winrt::apartment_context platform_thread;
  std::string key;
  try {
    const auto store = winrt::Windows::Services::Store::StoreContext::GetDefault();
    winrt::check_hresult(store.as<IInitializeWithWindow>()->Initialize(owner));
    const auto id = co_await store.GetCustomerCollectionsIdAsync(
        winrt::to_hstring(ticket), winrt::to_hstring(publisher_user_id));
    key = winrt::to_string(id);
  } catch (...) {
    // Provider error details may contain identity information.
  }
  try {
    co_await platform_thread;
  } catch (...) {
    // The application can shut down before the Store request completes.
    co_return;
  }
  if (window_lifetime.expired()) co_return;
  if (key.empty() || key.size() > 12 * 1024) {
    result->Error("store_unavailable", "Microsoft Store could not return billing proof");
    co_return;
  }
  result->Success(flutter::EncodableValue(key));
}

}  // namespace

void FlutterWindow::RegisterMicrosoftCollectionsChannel() {
  microsoft_collections_lifetime_ = std::make_shared<int>(0);
  microsoft_collections_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "com.plezy/microsoft_collections",
      &flutter::StandardMethodCodec::GetInstance());
  const std::weak_ptr<void> lifetime = microsoft_collections_lifetime_;
  microsoft_collections_channel_->SetMethodCallHandler([owner = GetHandle(), lifetime](const auto& call, auto result) {
    if (call.method_name() != "getCollectionsId") {
      result->NotImplemented();
      return;
    }
    const auto* args = call.arguments() ? std::get_if<flutter::EncodableMap>(call.arguments()) : nullptr;
    const auto get_string = [args](const char* key) -> const std::string* {
      if (!args) return nullptr;
      const auto it = args->find(flutter::EncodableValue(key));
      return it == args->end() ? nullptr : std::get_if<std::string>(&it->second);
    };
    const auto* ticket = get_string("ticket");
    const auto* account = get_string("publisherUserId");
    if (!ticket || ticket->empty() || ticket->size() > 12000 || !account || account->size() != 36) {
      result->Error("invalid_arguments", "Invalid Microsoft Store request");
      return;
    }
    ReadMicrosoftCollectionsId(owner, lifetime, *ticket, *account, std::move(result));
  });
}
