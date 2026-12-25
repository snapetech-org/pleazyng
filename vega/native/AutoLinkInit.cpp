#include "turbo-modules/PleazyngPrivateNetwork.h"
#include <Kepler/turbomodule/KeplerTurboModuleRegistration.h>

extern "C" {
__attribute__((visibility("default"))) void autoLinkKeplerTurboModulesV1() noexcept {
  KEPLER_REGISTER_TURBO_MODULE(PleazyngPrivateNetworkTurboModule, PleazyngPrivateNetwork);
}
}
