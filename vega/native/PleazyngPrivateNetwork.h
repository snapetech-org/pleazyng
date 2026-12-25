#pragma once

#include "generated/PleazyngPrivateNetworkSpec.h"

namespace PleazyngPrivateNetworkTurboModule {
class PleazyngPrivateNetwork final : public PleazyngPrivateNetworkSpec {
 public:
  PleazyngPrivateNetwork() = default;
  ~PleazyngPrivateNetwork() noexcept override = default;
  com::amazon::kepler::turbomodule::Promise request(std::string json) override;
  com::amazon::kepler::turbomodule::Promise seal(std::string value) override;
  com::amazon::kepler::turbomodule::Promise open(std::string value) override;
};
}  // namespace PleazyngPrivateNetworkTurboModule
