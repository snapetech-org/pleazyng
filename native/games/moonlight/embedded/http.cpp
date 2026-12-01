// SPDX-License-Identifier: GPL-3.0-or-later
#include "http.h"

#include <mbedtls/net_sockets.h>
#include <mbedtls/ssl.h>
#include <algorithm>
#include <charconv>
#include <cstring>
#include <cctype>
#include <cerrno>
#include <fcntl.h>
#include <netdb.h>
#include <poll.h>
#include <stdexcept>
#include <unistd.h>

namespace plezy::moonlight::direct {
namespace {
using Clock = std::chrono::steady_clock;
constexpr size_t maxResponse = 1024 * 1024;
void check(int code) {
  if (code) throw std::runtime_error("GameStream TLS setup failed");
}
std::string encode(const std::string& value) {
  std::string result;
  constexpr char hex[] = "0123456789ABCDEF";
  for (unsigned char c : value) {
    if ((c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') ||
        c == '-' || c == '_' || c == '.' || c == '~') result += char(c);
    else { result += '%'; result += hex[c >> 4]; result += hex[c & 15]; }
  }
  return result;
}
struct Socket {
  mbedtls_net_context net{-1};
  ~Socket() { mbedtls_net_free(&net); }

  void connect(const Computer& pc, int port, Clock::time_point deadline) {
    addrinfo hints{}, *addresses = nullptr;
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    if (getaddrinfo(pc.address.c_str(), std::to_string(port).c_str(), &hints, &addresses))
      throw std::runtime_error("GameStream host address unavailable");
    std::unique_ptr<addrinfo, decltype(&freeaddrinfo)> release(addresses, freeaddrinfo);
    for (auto* a = addresses; a && Clock::now() < deadline; a = a->ai_next) {
      net.fd = socket(a->ai_family, a->ai_socktype | SOCK_CLOEXEC | SOCK_NONBLOCK, a->ai_protocol);
      if (net.fd < 0) continue;
      int error = ::connect(net.fd, a->ai_addr, a->ai_addrlen);
      if (error < 0 && errno == EINPROGRESS) {
        pollfd p{net.fd, POLLOUT, 0};
        int remaining = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - Clock::now()).count();
        if (poll(&p, 1, std::max(0, remaining)) > 0) {
          socklen_t size = sizeof(error);
          if (getsockopt(net.fd, SOL_SOCKET, SO_ERROR, &error, &size) != 0) error = errno;
        }
      }
      if (!error) return;
      mbedtls_net_free(&net);
    }
    throw std::runtime_error("GameStream host unreachable");
  }
};

struct Tls {
  mbedtls_ssl_context ssl;
  mbedtls_ssl_config config;
  mbedtls_x509_crt client, peer;
  mbedtls_pk_context pkey;
  Tls() {
    mbedtls_ssl_init(&ssl);
    mbedtls_ssl_config_init(&config);
    mbedtls_x509_crt_init(&client);
    mbedtls_x509_crt_init(&peer);
    mbedtls_pk_init(&pkey);
  }
  ~Tls() {
    mbedtls_ssl_free(&ssl);
    mbedtls_ssl_config_free(&config);
    mbedtls_x509_crt_free(&client);
    mbedtls_x509_crt_free(&peer);
    mbedtls_pk_free(&pkey);
  }
  void configure(const Trust& trust, Random& rng, Socket& socket) {
    check(mbedtls_x509_crt_parse(&client, reinterpret_cast<const unsigned char*>(trust.certificate.c_str()),
                                 trust.certificate.size() + 1));
    check(mbedtls_x509_crt_parse(&peer, reinterpret_cast<const unsigned char*>(trust.server.c_str()),
                                 trust.server.size() + 1));
    check(mbedtls_pk_parse_key(&pkey, reinterpret_cast<const unsigned char*>(trust.privateKey.c_str()),
                               trust.privateKey.size() + 1, nullptr, 0, mbedtls_ctr_drbg_random, &rng.ctr));
    check(mbedtls_ssl_config_defaults(&config, MBEDTLS_SSL_IS_CLIENT, MBEDTLS_SSL_TRANSPORT_STREAM,
                                       MBEDTLS_SSL_PRESET_DEFAULT));
    mbedtls_ssl_conf_rng(&config, mbedtls_ctr_drbg_random, &rng.ctr);
    mbedtls_ssl_conf_authmode(&config, MBEDTLS_SSL_VERIFY_REQUIRED);
    mbedtls_ssl_conf_ca_chain(&config, &peer, nullptr);
#if defined(MBEDTLS_SSL_SERVER_NAME_INDICATION)
    // A paired certificate identifies the host even when DHCP changes its address.
    mbedtls_ssl_conf_verify(&config, [](void* context, mbedtls_x509_crt* cert, int depth, uint32_t* flags) {
      auto* pin = static_cast<mbedtls_x509_crt*>(context);
      if (depth == 0) {
        if (cert->raw.len != pin->raw.len || std::memcmp(cert->raw.p, pin->raw.p, cert->raw.len) != 0)
          return MBEDTLS_ERR_X509_CERT_VERIFY_FAILED;
        *flags = 0;
      }
      return 0;
    }, &peer);
#endif
    check(mbedtls_ssl_conf_own_cert(&config, &client, &pkey));
    check(mbedtls_ssl_setup(&ssl, &config));
    // A hostname is required by Mbed TLS 3.6 for verified TLS. Strict DER
    // matching in the callback replaces name/CA verification for GameStream.
    check(mbedtls_ssl_set_hostname(&ssl, "Moonlight"));
    mbedtls_ssl_set_bio(&ssl, &socket.net, [](void* opaque, const unsigned char* data, size_t size) -> int {
      const auto* net = static_cast<mbedtls_net_context*>(opaque);
      const auto rc = send(net->fd, data, size, MSG_NOSIGNAL);
      if (rc >= 0) return static_cast<int>(rc);
      if (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) return MBEDTLS_ERR_SSL_WANT_WRITE;
      return MBEDTLS_ERR_NET_SEND_FAILED;
    }, mbedtls_net_recv, nullptr);
  }
};
}  // namespace

Random::Random() {
  mbedtls_entropy_init(&entropy_);
  mbedtls_ctr_drbg_init(&ctr);
  constexpr unsigned char name[] = "Pleazyng GameStream";
  if (mbedtls_ctr_drbg_seed(&ctr, mbedtls_entropy_func, &entropy_, name, sizeof(name) - 1)) {
    mbedtls_ctr_drbg_free(&ctr);
    mbedtls_entropy_free(&entropy_);
    throw std::runtime_error("Secure random source unavailable");
  }
}
Random::~Random() {
  mbedtls_ctr_drbg_free(&ctr);
  mbedtls_entropy_free(&entropy_);
}
std::string Random::bytes(size_t size) {
  std::string result(size, '\0');
  check(mbedtls_ctr_drbg_random(&ctr, reinterpret_cast<unsigned char*>(result.data()), size));
  return result;
}

std::string request(const Computer& pc, int port, const std::string& path,
                    const std::map<std::string, std::string>& args, Random& random, const Trust* trust,
                    unsigned timeout) {
  if (pc.address.empty() || pc.address.size() > 253 || port < 1 || port > 65535 ||
      pc.address.find_first_not_of("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ.:-") != std::string::npos)
    throw std::runtime_error("Invalid GameStream address");
  Socket socket;
  auto deadline = Clock::now() + std::chrono::seconds(timeout);
  socket.connect(pc, port, std::min(deadline, Clock::now() + std::chrono::seconds(5)));
  Tls tls;
  auto wait = [&](int code) {
    if (code != MBEDTLS_ERR_SSL_WANT_READ && code != MBEDTLS_ERR_SSL_WANT_WRITE)
      throw std::runtime_error("GameStream connection failed");
    const auto remaining = std::chrono::duration_cast<std::chrono::milliseconds>(deadline - Clock::now()).count();
    if (remaining <= 0) throw std::runtime_error("GameStream request timed out");
    pollfd poller{socket.net.fd, short(code == MBEDTLS_ERR_SSL_WANT_READ ? POLLIN : POLLOUT), 0};
    const auto rc = poll(&poller, 1, static_cast<int>(remaining));
    if (rc == 0 || (rc < 0 && errno != EINTR)) throw std::runtime_error("GameStream request timed out");
  };
  if (trust) {
    tls.configure(*trust, random, socket);
    while (const int rc = mbedtls_ssl_handshake(&tls.ssl)) wait(rc);
    const auto* peer = mbedtls_ssl_get_peer_cert(&tls.ssl);
    if (!peer || peer->raw.len != tls.peer.raw.len ||
        std::memcmp(peer->raw.p, tls.peer.raw.p, peer->raw.len) != 0)
      throw std::runtime_error("GameStream certificate changed");
  }
  std::string target = "/" + path;
  char separator = '?';
  for (const auto& [name, value] : args) {
    target += separator;
    target += name + "=" + encode(value);
    separator = '&';
  }
  const auto host = pc.address.find(':') == std::string::npos ? pc.address : "[" + pc.address + "]";
  const auto message = "GET " + target + " HTTP/1.1\r\nHost: " + host + ":" + std::to_string(port) +
                       "\r\nConnection: close\r\nAccept: application/xml\r\n\r\n";
  for (size_t i = 0; i < message.size();) {
    const auto* data = reinterpret_cast<const unsigned char*>(message.data() + i);
    auto count = message.size() - i;
    int sent = trust ? mbedtls_ssl_write(&tls.ssl, data, count) :
                       int(send(socket.net.fd, data, count, MSG_NOSIGNAL));
    if (!trust && sent < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK))
      sent = MBEDTLS_ERR_SSL_WANT_WRITE;
    if (sent <= 0) wait(sent);
    else i += sent;
  }

  std::string response;
  std::array<unsigned char, 8192> buffer;
  while (response.size() <= maxResponse + 32768) {
    int got = trust ? mbedtls_ssl_read(&tls.ssl, buffer.data(), buffer.size()) :
                      int(recv(socket.net.fd, buffer.data(), buffer.size(), 0));
    if (!trust && got < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK))
      got = MBEDTLS_ERR_SSL_WANT_READ;
    if (got == 0 || got == MBEDTLS_ERR_SSL_PEER_CLOSE_NOTIFY) break;
    if (got < 0) wait(got);
    else response.append(reinterpret_cast<char*>(buffer.data()), got);
  }
  const auto headerEnd = response.find("\r\n\r\n");
  if (headerEnd == std::string::npos || headerEnd > 32768 ||
      !(response.compare(0, 13, "HTTP/1.1 200 ") == 0 || response.compare(0, 13, "HTTP/1.0 200 ") == 0))
    throw std::runtime_error("GameStream host declined the request");
  auto header = response.substr(0, headerEnd);
  std::transform(header.begin(), header.end(), header.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  auto body = response.substr(headerEnd + 4);
  if (body.size() > maxResponse) throw std::runtime_error("GameStream response too large");
  if (header.find("\r\ntransfer-encoding: chunked") == std::string::npos) return body;

  std::string unchunked;
  for (size_t at = 0; at < body.size();) {
    const auto end = body.find("\r\n", at);
    if (end == std::string::npos || end - at > 64) break;
    const auto extension = std::min(end, body.find(';', at));
    unsigned len = 0;
    const auto number = std::from_chars(body.data() + at, body.data() + extension, len, 16);
    if (number.ec != std::errc{} || number.ptr != body.data() + extension) break;
    if (!len) return unchunked;
    at = end + 2;
    if (len > body.size() - at || unchunked.size() + len > maxResponse || body.compare(at + len, 2, "\r\n") != 0) break;
    unchunked.append(body, at, len);
    at += len + 2;
  }
  throw std::runtime_error("Invalid GameStream response");
}
}
