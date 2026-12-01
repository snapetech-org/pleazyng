#pragma once

#include <string_view>

namespace lg_checkout {

inline constexpr std::string_view kPrefix = "https://billing.pleazyng.app/gift/lg/";

inline bool IsOrderUrl(std::string_view url) {
  if (url.substr(0, kPrefix.size()) != kPrefix || url.size() != kPrefix.size() + 36) return false;
  url.remove_prefix(kPrefix.size());
  for (size_t i = 0; i < url.size(); ++i) {
    const char c = url[i];
    if (i == 8 || i == 13 || i == 18 || i == 23) {
      if (c != '-') return false;
    } else if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))) {
      return false;
    }
  }
  return true;
}

inline bool IsProviderNavigation(std::string_view url, std::string_view order) {
  if (url == order || url == "about:blank") return true;
  constexpr std::string_view scheme = "https://";
  if (url.substr(0, scheme.size()) != scheme) return false;
  url.remove_prefix(scheme.size());
  const auto host = url.substr(0, url.find_first_of("/?#"));
  constexpr std::string_view suffix = ".paymentwall.com";
  if (host == "paymentwall.com") return true;
  if (host.size() <= suffix.size() || host.substr(host.size() - suffix.size()) != suffix) return false;
  for (char c : host) {
    if (!(c == '.' || c == '-' || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9'))) return false;
  }
  return host.front() != '.';
}

}  // namespace lg_checkout
