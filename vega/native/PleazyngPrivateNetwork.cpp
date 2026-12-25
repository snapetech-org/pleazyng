#include "PleazyngPrivateNetwork.h"

#include <algorithm>
#include <cstdlib>
#include <memory>
#include <thread>
#include <utility>
#include <cstdint>
#include <stdexcept>
#include <vector>
#include <apmf/process.h>
#include <apmf/iface/com/amazon/kepler/security/IKeplerSecurityModule.h>
#include <apmf/iface/com/amazon/kepler/keystore/IKeystoreModule.h>
#include <apmf/iface/com/amazon/kepler/keystore/IKeystore.h>
#include <apmf/iface/com/amazon/kepler/keystore/IKeystoreSymmetricKeyBuilder.h>
#include <apmf/iface/com/amazon/kepler/keystore/IKeystoreKey.h>
#include <apmf/iface/com/amazon/kepler/crypto/ICrypto.h>
#include <apmf/iface/com/amazon/kepler/crypto/ISymmetricKey.h>
#include <apmf/iface/com/amazon/kepler/crypto/IGcmContextBuilder.h>
#include <apmf/iface/com/amazon/kepler/crypto/IEncryptionContext.h>
#include <apmf/iface/com/amazon/kepler/crypto/IDecryptionContext.h>

extern "C" char* PleazyngNetwork(char* input);
extern "C" void PleazyngFree(char* value);

namespace PleazyngPrivateNetworkTurboModule {
using com::amazon::kepler::turbomodule::Promise;

namespace {
constexpr char kHex[] = "0123456789abcdef";

std::string hex(const apmf::detail::Array<std::uint8_t>& bytes) {
  std::string out;
  out.reserve(bytes.size() * 2);
  for (auto byte : bytes) {
    out.push_back(kHex[byte >> 4]);
    out.push_back(kHex[byte & 15]);
  }
  return out;
}

std::vector<std::uint8_t> unhex(const std::string& value) {
  if (value.size() < 56 || value.size() > 131128 || value.size() % 2 != 0)
    throw std::runtime_error("Invalid secure record.");
  auto nibble = [](char c) -> int {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
  };
  std::vector<std::uint8_t> out(value.size() / 2);
  for (std::size_t i = 0; i < out.size(); ++i) {
    const int high = nibble(value[i * 2]);
    const int low = nibble(value[i * 2 + 1]);
    if (high < 0 || low < 0) throw std::runtime_error("Invalid secure record.");
    out[i] = static_cast<std::uint8_t>((high << 4) | low);
  }
  return out;
}

auto secureKey() {
  auto process = apmf::GetProcessObject();
  auto securityComponent = process->getComponent("/com.amazon.kepler.security");
  auto security = securityComponent.TryQueryInterface<
      apmf::iface::com::amazon::kepler::security::IKeplerSecurityModule>();
  auto credential = security->getCurrentContextCredential();
  auto keystoreComponent = process->getComponent("/com.amazon.kepler.keystore");
  auto keystoreModule = keystoreComponent.TryQueryInterface<
      apmf::iface::com::amazon::kepler::keystore::IKeystoreModule>();
  auto keystore = keystoreModule->getMostSecurePrivateKeystore(credential);
  auto keys = keystore->getAllKeys();
  apmf::detail::Ptr<apmf::iface::com::amazon::kepler::crypto::ISymmetricKey> key;
  for (auto& candidate : keys) {
    if (candidate->getName() == "pleazyng.private.connections.v1")
      key = candidate.TryQueryInterface<
          apmf::iface::com::amazon::kepler::crypto::ISymmetricKey>();
  }
  if (!key) {
    auto builder = keystore->makeSymmetricKeyBuilder();
    builder->name("pleazyng.private.connections.v1");
    builder->bits(256);
    builder->purposes({"ENCRYPT", "DECRYPT"});
    builder->exportable(false);
    key = builder->buildGenerated();
  }
  return key;
}

auto secureCrypto() {
  auto process = apmf::GetProcessObject();
  auto component = process->getComponent("/com.amazon.kepler.crypto");
  return component.TryQueryInterface<
      apmf::iface::com::amazon::kepler::crypto::ICrypto>();
}

std::string sealProfile(const std::string& value) {
  if (value.empty() || value.size() > 65536)
    throw std::runtime_error("Secure profile is empty or too large.");
  auto crypto = secureCrypto();
  auto iv = crypto->getRandom(12);
  auto builder = crypto->makeGcmCipherContextBuilder(
      crypto->getSymmetricAlgorithmByName("AES"));
  builder->key(secureKey());
  builder->iv(iv);
  constexpr char kProfileAad[] = "Pleazyng private profile v1";
  builder->additionalData(apmf::detail::ArrayView<std::uint8_t const>(
      reinterpret_cast<const std::uint8_t*>(kProfileAad), sizeof(kProfileAad) - 1));
  const auto encrypted = builder->buildEncryptionContext()->encrypt(
      apmf::detail::ArrayView<std::uint8_t const>(
          reinterpret_cast<const std::uint8_t*>(value.data()), value.size()));
  return "p1." + hex(iv) + hex(encrypted);
}

std::string openProfile(const std::string& envelope) {
  if (envelope.rfind("p1.", 0) != 0)
    throw std::runtime_error("Unsupported secure profile.");
  auto record = unhex(envelope.substr(3));
  if (record.size() < 28) throw std::runtime_error("Invalid secure profile.");
  std::vector<std::uint8_t> iv(record.begin(), record.begin() + 12);
  std::vector<std::uint8_t> ciphertext(record.begin() + 12, record.end());
  auto crypto = secureCrypto();
  auto builder = crypto->makeGcmCipherContextBuilder(
      crypto->getSymmetricAlgorithmByName("AES"));
  builder->key(secureKey());
  builder->iv(apmf::detail::ArrayView<std::uint8_t const>(iv));
  constexpr char kProfileAad[] = "Pleazyng private profile v1";
  builder->additionalData(apmf::detail::ArrayView<std::uint8_t const>(
      reinterpret_cast<const std::uint8_t*>(kProfileAad), sizeof(kProfileAad) - 1));
  const auto plain = builder->buildDecryptionContext()->decrypt(
      apmf::detail::ArrayView<std::uint8_t const>(ciphertext));
  return std::string(reinterpret_cast<const char*>(plain.data()), plain.size());
}
}  // namespace

Promise PleazyngPrivateNetwork::seal(std::string value) {
  return Promise([value = std::move(value)](std::shared_ptr<Promise> promise) {
    std::thread([value, promise] {
      try {
        promise->resolve(sealProfile(value));
      } catch (...) {
        promise->reject("Protected private connection storage is unavailable.");
      }
    }).detach();
  });
}

Promise PleazyngPrivateNetwork::open(std::string value) {
  return Promise([value = std::move(value)](std::shared_ptr<Promise> promise) {
    std::thread([value, promise] {
      try {
        promise->resolve(openProfile(value));
      } catch (...) {
        promise->reject("Saved private connection could not be opened on this device.");
      }
    }).detach();
  });
}

Promise PleazyngPrivateNetwork::request(std::string json) {
  const bool qr = json.rfind("{\"op\":\"qr\",", 0) == 0;
  const std::size_t limit = qr ? 17 * 1024 * 1024 : 256 * 1024;
  if (json.size() > limit) {
    return Promise([](std::shared_ptr<Promise> promise) {
      promise->reject("Private connection request is too large.");
    });
  }
  return Promise([json = std::move(json)](std::shared_ptr<Promise> promise) {
    std::thread([json, promise] {
      char* input = static_cast<char*>(std::malloc(json.size() + 1));
      if (!input) {
        promise->reject("Private connection memory unavailable.");
        return;
      }
      std::copy(json.begin(), json.end(), input);
      input[json.size()] = '\0';
      char* result = PleazyngNetwork(input);
      std::free(input);
      if (!result) {
        promise->reject("Private connection failed.");
        return;
      }
      std::string value(result);
      PleazyngFree(result);
      promise->resolve(std::move(value));
    }).detach();
  });
}
}  // namespace PleazyngPrivateNetworkTurboModule
