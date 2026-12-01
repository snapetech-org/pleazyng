// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "control.h"
#include <mbedtls/ctr_drbg.h>
#include <mbedtls/entropy.h>
#include <map>

namespace plezy::moonlight::direct {
class Random {
 public:
  Random();
  ~Random();
  Random(const Random&) = delete;
  std::string bytes(size_t size);
  mbedtls_ctr_drbg_context ctr;
 private:
  mbedtls_entropy_context entropy_;
};
std::string request(const Computer& pc, int port, const std::string& path,
                    const std::map<std::string, std::string>& args, Random& random,
                    const Trust* tls = nullptr, unsigned timeout = 8);
}
