#include "url_policy.h"

#include <cassert>

int main() {
  constexpr std::string_view order =
      "https://billing.pleazyng.app/gift/lg/12345678-abcd-1234-abcd-123456789abc";
  assert(lg_checkout::IsOrderUrl(order));
  assert(!lg_checkout::IsOrderUrl("https://billing.pleazyng.app.evil.org/gift/lg/12345678-abcd-1234-abcd-123456789abc"));
  assert(!lg_checkout::IsOrderUrl("https://billing.pleazyng.app/gift/lg/12345678-abcd-1234-abcd-123456789abc?token=foo"));
  assert(lg_checkout::IsProviderNavigation("https://api.paymentwall.com/checkout", order));
  assert(lg_checkout::IsProviderNavigation(order, order));
  assert(!lg_checkout::IsProviderNavigation("https://api.paymentwall.com.evil.example/", order));
  assert(!lg_checkout::IsProviderNavigation("https://evil.example@paymentwall.com/", order));
  assert(!lg_checkout::IsProviderNavigation("http://api.paymentwall.com/", order));
  assert(!lg_checkout::IsProviderNavigation("file:///etc/passwd", order));
  assert(!lg_checkout::IsProviderNavigation("https://billing.pleazyng.app/gift", order));
}
