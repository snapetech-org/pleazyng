// SPDX-License-Identifier: GPL-3.0-or-later
// GameStream pairing follows the Moonlight iOS PIN challenge.
#include "control.h"
#include "http.h"

#include <mbedtls/aes.h>
#include <mbedtls/pk.h>
#include <mbedtls/platform_util.h>
#include <mbedtls/x509_crt.h>
#include <tinyxml2.h>

#include <charconv>
#include <algorithm>
#include <cerrno>
#include <cstring>
#include <ctime>
#include <fcntl.h>
#include <stdexcept>
#include <sys/stat.h>
#include <unistd.h>

namespace plezy::moonlight::direct {
namespace {
using Args = std::map<std::string, std::string>;
using Xml = tinyxml2::XMLElement;
using Doc = std::unique_ptr<tinyxml2::XMLDocument>;
const unsigned char* bytes(const std::string& value) {
  return reinterpret_cast<const unsigned char*>(value.data());
}
void check(int rc) {
  if (rc) throw std::runtime_error("GameStream identity unavailable");
}
struct Certificate {
  mbedtls_x509_crt crt;
  explicit Certificate(const std::string& pem) {
    mbedtls_x509_crt_init(&crt);
    if (mbedtls_x509_crt_parse(&crt, bytes(pem), pem.size() + 1)) {
      mbedtls_x509_crt_free(&crt);
      throw std::runtime_error("Invalid GameStream certificate");
    }
  }
  ~Certificate() { mbedtls_x509_crt_free(&crt); }
  std::string signature() const { return {reinterpret_cast<const char*>(crt.MBEDTLS_PRIVATE(sig).p), crt.MBEDTLS_PRIVATE(sig).len}; }
};
struct Key {
  mbedtls_pk_context pk;
  Key() { mbedtls_pk_init(&pk); }
  ~Key() { mbedtls_pk_free(&pk); }
};
struct CertWriter {
  mbedtls_x509write_cert crt;
  CertWriter() { mbedtls_x509write_crt_init(&crt); }
  ~CertWriter() { mbedtls_x509write_crt_free(&crt); }
};
struct Secret : std::string {
  explicit Secret(std::string data) : std::string(std::move(data)) {}
  ~Secret() { mbedtls_platform_zeroize(data(), size()); }
};
std::string hex(const std::string& value) {
  constexpr char digits[] = "0123456789abcdef";
  std::string out;
  out.reserve(value.size() * 2);
  for (unsigned char ch : value) { out += digits[ch >> 4]; out += digits[ch & 15]; }
  return out;
}
std::string unhex(const std::string& value, size_t bound) {
  if (value.empty() || value.size() % 2 || value.size() > bound * 2)
    throw std::runtime_error("Invalid GameStream proof");
  std::string out;
  out.reserve(value.size() / 2);
  for (size_t i = 0; i < value.size(); i += 2) {
    unsigned n;
    const auto* first = value.data() + i;
    auto rc = std::from_chars(first, first + 2, n, 16);
    if (rc.ec != std::errc{} || rc.ptr != first + 2) throw std::runtime_error("Invalid GameStream proof");
    out += static_cast<char>(n);
  }
  return out;
}
std::string digest(mbedtls_md_type_t type, const std::string& message) {
  const auto* hash = mbedtls_md_info_from_type(type);
  std::string out(mbedtls_md_get_size(hash), '\0');
  check(mbedtls_md(hash, bytes(message), message.size(), reinterpret_cast<unsigned char*>(out.data())));
  return out;
}
std::string aes(const Secret& key, const std::string& input, bool encrypt) {
  if (input.size() % 16) throw std::runtime_error("Invalid GameStream proof");
  struct Context {
    mbedtls_aes_context ctx;
    Context() { mbedtls_aes_init(&ctx); }
    ~Context() { mbedtls_aes_free(&ctx); }
  } context;
  check(encrypt ? mbedtls_aes_setkey_enc(&context.ctx, bytes(key), 128) :
                  mbedtls_aes_setkey_dec(&context.ctx, bytes(key), 128));
  std::string out(input.size(), '\0');
  for (size_t i = 0; i < input.size(); i += 16)
    check(mbedtls_aes_crypt_ecb(&context.ctx, encrypt ? MBEDTLS_AES_ENCRYPT : MBEDTLS_AES_DECRYPT,
                               bytes(input) + i, reinterpret_cast<unsigned char*>(out.data()) + i));
  return out;
}
bool equal(const std::string& a, const std::string& b) {
  if (a.size() != b.size()) return false;
  unsigned difference = 0;
  for (size_t i = 0; i < a.size(); ++i) difference |= static_cast<unsigned char>(a[i] ^ b[i]);
  return difference == 0;
}
std::string lower(std::string text) {
  for (auto& c : text) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
  return text;
}
bool hostId(const std::string& value) {
  return value.size() >= 16 && value.size() <= 64 && value.find_first_not_of("0123456789abcdefABCDEF-") == std::string::npos;
}
int number(const std::string& data, int otherwise) {
  if (data.empty()) return otherwise;
  int value;
  auto rc = std::from_chars(data.data(), data.data() + data.size(), value);
  return rc.ec == std::errc{} && rc.ptr == data.data() + data.size() ? value : otherwise;
}
std::string field(const Xml& xml, const char* key) {
  auto* child = xml.FirstChildElement(key);
  auto* value = child ? child->GetText() : nullptr;
  return value ? value : "";
}
std::string tlsPath(const std::string& dir, const std::string& host) {
  if (dir.empty() || dir[0] != '/' || !hostId(host)) throw std::runtime_error("Invalid GameStream storage");
  return dir + "/moonlight-" + lower(host) + ".trust";
}
struct File {
  int fd;
  ~File() { if (fd >= 0) close(fd); }
};
Trust readTrust(const std::string& path, const std::string& host) {
  File f{open(path.c_str(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)};
  struct stat info{};
  if (f.fd < 0 || fstat(f.fd, &info) || !S_ISREG(info.st_mode) || (info.st_mode & 077) ||
      info.st_size <= 0 || info.st_size > 24000) throw std::runtime_error("Pair this GameStream host first");
  Secret data(std::string(info.st_size, '\0'));
  for (size_t i = 0; i < data.size();) {
    ssize_t n = read(f.fd, data.data() + i, data.size() - i);
    if (n < 0 && errno == EINTR) continue;
    if (n <= 0) throw std::runtime_error("GameStream trust read failed");
    i += n;
  }
  size_t offset = 0;
  auto next = [&]() {
    auto end = data.find('\n', offset);
    if (end == std::string::npos || end - offset > 5) throw std::runtime_error("Invalid GameStream trust");
    int size = number(data.substr(offset, end - offset), 0);
    offset = end + 1;
    if (size <= 0 || size_t(size) > data.size() - offset) throw std::runtime_error("Invalid GameStream trust");
    auto text = data.substr(offset, size);
    offset += size;
    return text;
  };
  Trust trust{next(), next(), next(), next(), next()};
  if (trust.host != lower(host) || trust.id.size() != 16 ||
      trust.id.find_first_not_of("0123456789abcdef") != std::string::npos || offset != data.size())
    throw std::runtime_error("Invalid GameStream trust");
  return trust;
}
void saveTrust(const std::string& path, const Trust& trust, Random& random) {
  Secret record("");
  for (const auto* field : {&trust.host, &trust.id, &trust.certificate, &trust.privateKey, &trust.server})
    record += std::to_string(field->size()) + "\n" + *field;
  auto temp = path + "." + hex(random.bytes(8));
  File file{open(temp.c_str(), O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOFOLLOW, 0600)};
  if (file.fd < 0) throw std::runtime_error("GameStream trust storage unavailable");
  try {
    for (size_t i = 0; i < record.size();) {
      ssize_t n = write(file.fd, record.data() + i, record.size() - i);
      if (n < 0 && errno == EINTR) continue;
      if (n <= 0) throw std::runtime_error("GameStream trust write failed");
      i += n;
    }
    if (fsync(file.fd) || rename(temp.c_str(), path.c_str())) throw std::runtime_error("GameStream trust write failed");
  } catch (...) { unlink(temp.c_str()); throw; }
}
Trust identity(Random& random, Key& key, const std::string& host) {
  check(mbedtls_pk_setup(&key.pk, mbedtls_pk_info_from_type(MBEDTLS_PK_RSA)));
  check(mbedtls_rsa_gen_key(mbedtls_pk_rsa(key.pk), mbedtls_ctr_drbg_random, &random.ctr, 2048, 65537));
  CertWriter writer;
  auto serial = random.bytes(16);
  serial[0] = 1;
  check(mbedtls_x509write_crt_set_serial_raw(&writer.crt, reinterpret_cast<unsigned char*>(serial.data()), serial.size()));
  mbedtls_x509write_crt_set_version(&writer.crt, MBEDTLS_X509_CRT_VERSION_3);
  mbedtls_x509write_crt_set_md_alg(&writer.crt, MBEDTLS_MD_SHA256);
  mbedtls_x509write_crt_set_subject_key(&writer.crt, &key.pk);
  mbedtls_x509write_crt_set_issuer_key(&writer.crt, &key.pk);
  check(mbedtls_x509write_crt_set_subject_name(&writer.crt, "CN=Pleazyng GameStream"));
  check(mbedtls_x509write_crt_set_issuer_name(&writer.crt, "CN=Pleazyng GameStream"));
  const auto now = std::time(nullptr);
  auto timeString = [](std::time_t time) {
    std::tm utc;
    char text[16]{};
    if (!gmtime_r(&time, &utc) || !std::strftime(text, sizeof(text), "%Y%m%d%H%M%S", &utc))
      throw std::runtime_error("Invalid device time");
    return std::string(text);
  };
  const auto from = timeString(now - 86400), to = timeString(now + 315360000);
  check(mbedtls_x509write_crt_set_validity(&writer.crt, from.c_str(), to.c_str()));
  std::array<unsigned char, 4096> cert{};
  check(mbedtls_x509write_crt_pem(&writer.crt, cert.data(), cert.size(), mbedtls_ctr_drbg_random, &random.ctr));
  Secret pem(std::string(4096, '\0'));
  check(mbedtls_pk_write_key_pem(&key.pk, reinterpret_cast<unsigned char*>(pem.data()), pem.size()));
  return {lower(host), hex(random.bytes(8)), reinterpret_cast<char*>(cert.data()), pem.c_str(), ""};
}
Doc xml(const std::string& message) {
  auto out = std::make_unique<tinyxml2::XMLDocument>();
  if (message.find("<!DOCTYPE") != std::string::npos || message.find("<!ENTITY") != std::string::npos ||
      out->Parse(message.data(), message.size()) != tinyxml2::XML_SUCCESS || !out->RootElement() ||
      std::strcmp(out->RootElement()->Name(), "root") || out->RootElement()->IntAttribute("status_code") != 200)
    throw std::runtime_error("GameStream host declined the request");
  return out;
}
Doc call(const Computer& pc, const char* path, Random& random, const Trust& identity, Args arguments = {},
         int tls = 0, int timeout = 8) {
  arguments["uniqueid"] = identity.id;
  arguments["uuid"] = hex(random.bytes(16));
  return xml(request(pc, tls ? tls : pc.port, path, arguments, random, tls ? &identity : nullptr, timeout));
}
int port(const Computer& pc, const Xml& info) {
  auto value = number(field(info, "HttpsPort"), pc.port - 5);
  if (value < 1 || value > 65535) throw std::runtime_error("Invalid GameStream TLS port");
  return value;
}
std::string version(const Xml& info) {
  const auto value = field(info, "appversion");
  size_t begin = 0;
  for (int i = 0; i < 4; ++i) {
    auto dot = value.find('.', begin);
    if ((i == 3) != (dot == std::string::npos)) throw std::runtime_error("Invalid GameStream host version");
    const auto part = value.substr(begin, dot - begin);
    const auto n = number(part, INT32_MIN);
    if (part.size() > (i == 3 ? 9 : 6) || n == INT32_MIN || (i < 3 && n < 0))
      throw std::runtime_error("Invalid GameStream host version");
    if (i != 3) begin = dot + 1;
  }
  return value;
}
int sessionPort(const std::string& url) {
  const auto start = url.compare(0, 7, "rtsp://") == 0 ? 7u : url.compare(0, 10, "rtspenc://") == 0 ? 10u : 0u;
  if (!start || url.size() <= start || url.size() > 1024 || url.find_first_of(" \t\r\n\\") != std::string::npos)
    return 0;
  const auto slash = url.find('/', start);
  const auto authority = url.substr(start, slash - start);
  const auto separator = authority.rfind(':');
  if (separator == std::string::npos || !separator ||
      authority.find_first_not_of("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.:-[]") != std::string::npos)
    return 0;
  return number(authority.substr(separator + 1), 0);
}
void verifyHost(const Xml& root, const std::string& id) {
  if (lower(field(root, "uniqueid")) != lower(id)) throw std::runtime_error("GameStream host identity changed");
}
std::pair<Doc, int> authenticate(const Computer& pc, Random& random, const Trust& trust) {
  auto discovery = call(pc, "serverinfo", random, trust);
  const auto tls = port(pc, *discovery->RootElement());
  auto server = call(pc, "serverinfo", random, trust, {}, tls);
  verifyHost(*server->RootElement(), trust.host);
  if (field(*server->RootElement(), "PairStatus") != "1") throw std::runtime_error("Pair this GameStream host first");
  return {std::move(server), tls};
}
}

Trust::~Trust() { mbedtls_platform_zeroize(privateKey.data(), privateKey.size()); }

std::string pin() {
  Random random;
  std::string digits;
  while (digits.size() < 4) {
    for (unsigned char byte : random.bytes(8)) {
      if (byte < 250 && digits.size() < 4) digits += char('0' + byte % 10);
    }
  }
  return digits;
}

Host inspect(const Computer& pc, const std::string& dir) {
  Random random;
  Trust ephemeral{"", hex(random.bytes(8)), "", "", ""};
  auto result = call(pc, "serverinfo", random, ephemeral);
  auto& root = *result->RootElement();
  auto id = field(root, "uniqueid"), title = field(root, "hostname");
  if (!hostId(id)) throw std::runtime_error("Invalid GameStream host");
  if (title.empty() || title.size() > 256) title = pc.address;
  bool paired = false;
  try { readTrust(tlsPath(dir, id), id); paired = true; } catch (...) {}
  return {lower(id), title, paired};
}

void pair(const Computer& pc, const std::string& dir, const std::string& pin, const std::string& host) {
  if (pin.size() != 4 || pin.find_first_not_of("0123456789") != std::string::npos)
    throw std::runtime_error("Invalid GameStream PIN");
  const auto path = tlsPath(dir, host);
  Random random;
  Key privateKey;
  auto trust = identity(random, privateKey, host);
  auto info = call(pc, "serverinfo", random, trust);
  auto& root = *info->RootElement();
  verifyHost(root, host);
  const int tls = port(pc, root);
  const auto ver = version(root);
  const auto hash = number(ver.substr(0, ver.find('.')), 0) >= 7 ? MBEDTLS_MD_SHA256 : MBEDTLS_MD_SHA1;
  auto stage = [&](Args args, int securePort = 0, int timeout = 8) {
    args["devicename"] = "Pleazyng";
    args["updateState"] = "1";
    auto value = call(pc, "pair", random, trust, args, securePort, timeout);
    if (field(*value->RootElement(), "paired") != "1") throw std::runtime_error("GameStream PIN declined");
    return value;
  };
  auto salt = random.bytes(16);
  Secret key(digest(hash, salt + pin).substr(0, 16));
  auto response = stage({{"phrase", "getservercert"}, {"salt", hex(salt)}, {"clientcert", hex(trust.certificate)}}, 0, 70);
  trust.server = unhex(field(*response->RootElement(), "plaincert"), 8192);
  Certificate peer(trust.server), client(trust.certificate);
  const auto bits = mbedtls_pk_get_bitlen(&peer.crt.pk);
  if (!mbedtls_pk_can_do(&peer.crt.pk, MBEDTLS_PK_RSA) || bits < 2048 || bits > 4096)
    throw std::runtime_error("Invalid GameStream certificate key");
  const auto challenge = random.bytes(16);
  auto proofResponse = stage({{"clientchallenge", hex(aes(key, challenge, true))}});
  auto proof = aes(key, unhex(field(*proofResponse->RootElement(), "challengeresponse"), 48), false);
  if (proof.size() != 48) throw std::runtime_error("Invalid GameStream challenge");
  const auto hashSize = mbedtls_md_get_size(mbedtls_md_info_from_type(hash));
  Secret clientSecret(random.bytes(16));
  auto answer = digest(hash, proof.substr(hashSize, 16) + client.signature() + clientSecret);
  answer.resize(32);
  auto secretResponse = stage({{"serverchallengeresp", hex(aes(key, answer, true))}});
  auto evidence = unhex(field(*secretResponse->RootElement(), "pairingsecret"), 528);
  if (evidence.size() != size_t(16 + (bits + 7) / 8)) throw std::runtime_error("Invalid GameStream proof");
  Secret serverSecret(evidence.substr(0, 16));
  const auto signatureHash = digest(MBEDTLS_MD_SHA256, serverSecret);
  if (!equal(proof.substr(0, hashSize), digest(hash, challenge + peer.signature() + serverSecret)) ||
      mbedtls_pk_verify(&peer.crt.pk, MBEDTLS_MD_SHA256, bytes(signatureHash), signatureHash.size(),
                        bytes(evidence) + 16, evidence.size() - 16))
    throw std::runtime_error("GameStream host proof rejected");
  try {
    std::array<unsigned char, 512> signature{};
    size_t length = 0;
    auto clientHash = digest(MBEDTLS_MD_SHA256, clientSecret);
    check(mbedtls_pk_sign(&privateKey.pk, MBEDTLS_MD_SHA256, bytes(clientHash), clientHash.size(), signature.data(),
                          signature.size(), &length, mbedtls_ctr_drbg_random, &random.ctr));
    stage({{"clientpairingsecret", hex(clientSecret + std::string(reinterpret_cast<char*>(signature.data()), length))}});
    stage({{"phrase", "pairchallenge"}}, tls);
    verifyHost(*call(pc, "serverinfo", random, trust, {}, tls)->RootElement(), host);
    saveTrust(path, trust, random);
  } catch (...) {
    try { call(pc, "unpair", random, trust, {}, 0, 3); } catch (...) {}
    throw;
  }
}

void forget(const std::string& dir, const std::string& host) {
  if (unlink(tlsPath(dir, host).c_str()) && errno != ENOENT) throw std::runtime_error("GameStream trust could not be removed");
}

std::vector<Game> games(const Computer& pc, const std::string& dir, const std::string& host) {
  Random random;
  const auto trust = readTrust(tlsPath(dir, host), host);
  const auto [_, tls] = authenticate(pc, random, trust);
  auto data = call(pc, "applist", random, trust, {}, tls);
  std::vector<Game> result;
  for (auto* app = data->RootElement()->FirstChildElement("App"); app && result.size() < 2000;
       app = app->NextSiblingElement("App")) {
    auto id = number(field(*app, "ID"), 0);
    auto name = field(*app, "AppTitle");
    if (id > 0 && !name.empty() && name.size() <= 256) result.push_back({std::to_string(id), name});
  }
  return result;
}

Launch launch(const Computer& pc, const std::string& dir, const std::string& host, const std::string& app,
              int width, int height, int fps, int bitrate) {
  return launch(pc, dir, host, app, steam::StreamOptions{width, height, fps, bitrate}, false);
}

Launch launch(const Computer& pc, const std::string& dir, const std::string& host, const std::string& app,
              steam::StreamOptions options, bool hevc, bool playHostAudio) {
  Launch out;
  out.options = options;
  out.options.microphone = false;
  out.hevc = hevc;
  if (!options.valid() || options.controllerOnly || number(app, 0) <= 0)
    throw std::runtime_error("Invalid GameStream selection");
  Random random;
  const auto trust = readTrust(tlsPath(dir, host), host);
  const auto [info, tls] = authenticate(pc, random, trust);
  auto& root = *info->RootElement();
  out.serverCodecs = number(field(root, "ServerCodecModeSupport"), 1);
  if (out.serverCodecs <= 0) throw std::runtime_error("Invalid GameStream codecs");
  out.options.hevcHdr10 = hevc && options.hevcHdr10 && (out.serverCodecs & 0x200);
  const auto current = field(root, "currentgame");
  const auto state = field(root, "state");
  if (!current.empty() && current != "0" && current != app && state.find("_SERVER_BUSY") != std::string::npos)
    throw std::runtime_error("The computer is running another game");
  Secret key(random.bytes(16));
  std::copy_n(key.data(), 16, out.key.data());
  auto iv = random.bytes(4);
  std::copy_n(iv.data(), 4, out.iv.data());
  uint32_t keyId = 0;
  for (size_t i = 0; i < 4; ++i) keyId = (keyId << 8) | out.iv[i];
  const unsigned mask = options.audioChannels == 8 ? 0x63f : options.audioChannels == 6 ? 0x3f :
      options.audioChannels == 4 ? 0x33 : 3;
  const auto controllers = std::to_string((1u << options.controllerCount) - 1);
  Args arguments{{"appid", app},
       {"mode", std::to_string(options.width) + "x" + std::to_string(options.height) + "x" + std::to_string(options.fps)},
       {"additionalStates", "1"}, {"sops", "0"}, {"rikey", hex(key)}, {"rikeyid", std::to_string(int32_t(keyId))},
       {"localAudioPlayMode", playHostAudio ? "1" : "0"},
       {"surroundAudioInfo", std::to_string((mask << 16) | unsigned(options.audioChannels))},
       {"remoteControllersBitmap", controllers}, {"gcmap", controllers}, {"gcpersist", "1"}, {"corever", "1"}};
  if (out.options.hevcHdr10) {
    arguments["hdrMode"] = "1";
    arguments["clientHdrCapVersion"] = "0";
    arguments["clientHdrCapSupportedFlagsInUint32"] = "0";
    arguments["clientHdrCapMetaDataId"] = "NV_STATIC_METADATA_TYPE_1";
    arguments["clientHdrCapDisplayData"] = "0x0x0x0x0x0x0x0x0x0x0";
  }
  auto session = call(pc, current == app ? "resume" : "launch", random, trust, arguments, tls, 20);
  out.address = pc.address;
  out.version = version(root);
  out.gfeVersion = field(root, "GfeVersion");
  out.rtsp = field(*session->RootElement(), "sessionUrl0");
  const auto rtspPort = sessionPort(out.rtsp);
  if (out.gfeVersion.size() > 64 || out.serverCodecs <= 0 || rtspPort < 1 || rtspPort > 65535)
    throw std::runtime_error("Invalid GameStream session");
  return out;
}
}
