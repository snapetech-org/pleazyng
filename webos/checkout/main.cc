// App-owned WPE checkout window. Its storage and process lifetime end with
// this order. Payment and refund verification remain on the billing service.
#include <wpe/webkit.h>
#include <wpe/wpe-platform.h>

#include <csignal>
#include <cstdio>
#include <string>
#include <sys/prctl.h>
#include <unistd.h>

#include "url_policy.h"

namespace {
struct Checkout {
  std::string order;
  GMainLoop* loop;
  int result = 0;
  bool page_loaded = false;
};

gboolean OnPolicy(WebKitWebView*, WebKitPolicyDecision* decision, WebKitPolicyDecisionType type,
                  gpointer data) {
  auto& checkout = *static_cast<Checkout*>(data);
  if (type == WEBKIT_POLICY_DECISION_TYPE_NAVIGATION_ACTION) {
    auto* navigation = WEBKIT_NAVIGATION_POLICY_DECISION(decision);
    auto* action = webkit_navigation_policy_decision_get_navigation_action(navigation);
    const char* uri = webkit_uri_request_get_uri(webkit_navigation_action_get_request(action));
    if (uri && uri == checkout.order + "/close") {
      webkit_policy_decision_ignore(decision);
      g_main_loop_quit(checkout.loop);
      return TRUE;
    }
    if (uri && lg_checkout::IsProviderNavigation(uri, checkout.order)) return FALSE;
  } else if (type == WEBKIT_POLICY_DECISION_TYPE_RESPONSE) {
    auto* response = WEBKIT_RESPONSE_POLICY_DECISION(decision);
    if (webkit_response_policy_decision_is_mime_type_supported(response)) return FALSE;
  }
  // Requests for a new window and download responses terminate at this policy.
  webkit_policy_decision_ignore(decision);
  return TRUE;
}

gboolean OnPermission(WebKitWebView*, WebKitPermissionRequest* permission, gpointer) {
  webkit_permission_request_deny(permission);
  return TRUE;
}

gboolean OnFailure(WebKitWebView*, WebKitLoadEvent, const char* uri, GError*, gpointer data) {
  auto& checkout = *static_cast<Checkout*>(data);
  if (!uri || uri == checkout.order) {
    checkout.result = 3;
    g_main_loop_quit(checkout.loop);
  }
  return TRUE;
}

gboolean OnTLSFailure(WebKitWebView*, const char*, GTlsCertificate*, GTlsCertificateFlags, gpointer data) {
  auto& checkout = *static_cast<Checkout*>(data);
  checkout.result = 3;
  g_main_loop_quit(checkout.loop);
  return TRUE;
}

void OnViewClosed(WPEView*, gpointer data) {
  g_main_loop_quit(static_cast<Checkout*>(data)->loop);
}

void OnLoadChanged(WebKitWebView*, WebKitLoadEvent event, gpointer data) {
  if (event == WEBKIT_LOAD_FINISHED) static_cast<Checkout*>(data)->page_loaded = true;
}

gboolean OnStartupTimeout(gpointer data) {
  auto& checkout = *static_cast<Checkout*>(data);
  if (!checkout.page_loaded) {
    checkout.result = 3;
    g_main_loop_quit(checkout.loop);
  }
  return G_SOURCE_REMOVE;
}

gboolean OnIdleTimeout(gpointer data) {
  auto& checkout = *static_cast<Checkout*>(data);
  g_main_loop_quit(checkout.loop);
  return G_SOURCE_REMOVE;
}
}  // namespace

int main() {
  if (prctl(PR_SET_PDEATHSIG, SIGTERM) != 0 || getppid() == 1) return 2;
  char input[128]{};
  if (!std::fgets(input, sizeof(input), stdin)) return 2;
  std::string url(input);
  if (url.empty() || url.back() != '\n') return 2;
  url.pop_back();
  if (!lg_checkout::IsOrderUrl(url)) return 2;
  // Disallow a headless display fallback. A missing TV compositor fails closed.
  g_setenv("WPE_PLATFORM", "wayland", TRUE);
  g_set_prgname("pleazyng-lg-checkout");
  g_set_application_name("Pleazyng");
  auto* session = webkit_network_session_new_ephemeral();
  auto* web = WEBKIT_WEB_VIEW(g_object_new(WEBKIT_TYPE_WEB_VIEW, "network-session", session, nullptr));
  g_object_unref(session);
  if (!web) return 2;
  auto* view = webkit_web_view_get_wpe_view(web);
  if (!view) {
    g_object_unref(web);
    return 2;
  }
  Checkout checkout{url, g_main_loop_new(nullptr, FALSE)};
  auto* settings = webkit_web_view_get_settings(web);
  webkit_settings_set_enable_developer_extras(settings, FALSE);
  webkit_settings_set_javascript_can_open_windows_automatically(settings, FALSE);
  g_signal_connect(view, "closed", G_CALLBACK(OnViewClosed), &checkout);
  g_signal_connect(web, "decide-policy", G_CALLBACK(OnPolicy), &checkout);
  g_signal_connect(web, "permission-request", G_CALLBACK(OnPermission), nullptr);
  g_signal_connect(web, "load-changed", G_CALLBACK(OnLoadChanged), &checkout);
  g_signal_connect(web, "load-failed", G_CALLBACK(OnFailure), &checkout);
  g_signal_connect(web, "load-failed-with-tls-errors", G_CALLBACK(OnTLSFailure), &checkout);
  const auto startup_timeout = g_timeout_add_seconds(25, OnStartupTimeout, &checkout);
  const auto timeout = g_timeout_add_seconds(15 * 60, OnIdleTimeout, &checkout);
  webkit_web_view_load_uri(web, url.c_str());
  g_main_loop_run(checkout.loop);
  if (g_main_context_find_source_by_id(nullptr, startup_timeout)) g_source_remove(startup_timeout);
  if (g_main_context_find_source_by_id(nullptr, timeout)) g_source_remove(timeout);
  g_object_unref(web);
  g_main_loop_unref(checkout.loop);
  return checkout.result;
}
