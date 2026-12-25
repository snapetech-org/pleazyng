// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <algorithm>
#include <array>
#include <atomic>
#include <cctype>
#include <chrono>
#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <fstream>
#include <iterator>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

#include <arpa/inet.h>
#include <fcntl.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/pem.h>
#include <openssl/rand.h>
#include <openssl/x509v3.h>
#if OPENSSL_VERSION_MAJOR >= 4
#define PLZ_ASN1_STRING_LENGTH(value) ASN1_STRING_get_length(value)
#else
#define PLZ_ASN1_STRING_LENGTH(value) ASN1_STRING_length(value)
#endif
#include <sys/select.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

#include "cJSON.h"
#include "evo_data_path.h"

namespace plz {

struct PrivateGatewayProfile {
    std::string server;
    std::string origin;
    std::string gateway;
    std::string token;
    std::string ca;
};

inline std::string privateJsonString(cJSON* object, const char* key) {
    cJSON* value = object ? cJSON_GetObjectItemCaseSensitive(object, key) : nullptr;
    return cJSON_IsString(value) && value->valuestring ? value->valuestring : "";
}

inline std::string privateLower(std::string value) {
    for (char& c : value) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return value;
}

inline bool privateOrigin(const std::string& value, std::string& origin) {
    origin.clear();
    if (value.size() > 2048 || (value.compare(0, 8, "https://") != 0 && value.compare(0, 7, "http://") != 0) ||
        value.find_first_of("\r\n#") != std::string::npos) return false;
    const size_t start = value.compare(0, 8, "https://") == 0 ? 8 : 7;
    size_t end = value.find_first_of("/?", start);
    if (end == std::string::npos) end = value.size();
    if (end == start) return false;
    std::string authority = privateLower(value.substr(start, end - start));
    if (authority.find_first_of("@[]\\") != std::string::npos) return false;
    for (unsigned char c : authority) {
        if (!(std::isalnum(c) || c == '.' || c == '-' || c == ':')) return false;
    }
    size_t colon = authority.rfind(':');
    if (colon != std::string::npos) {
        if (authority.find(':') != colon || colon == 0 || colon + 1 == authority.size()) return false;
        int port = 0;
        for (size_t i = colon + 1; i < authority.size(); ++i) {
            if (!std::isdigit(static_cast<unsigned char>(authority[i]))) return false;
            port = port * 10 + authority[i] - '0';
            if (port > 65535) return false;
        }
        if (port < 1) return false;
    }
    origin = value.substr(0, start - 3) + "://" + authority;
    return true;
}

inline std::string privateHostKey(const std::string& origin) {
    const size_t start = origin.compare(0, 8, "https://") == 0 ? 8 : 7;
    size_t end = origin.find(':', start);
    if (end == std::string::npos) end = origin.size();
    return privateLower(origin.substr(start, end - start));
}

inline bool privateIPv4(const std::string& value) {
    in_addr address{};
    if (inet_pton(AF_INET, value.c_str(), &address) != 1) return false;
    const uint32_t ip = ntohl(address.s_addr);
    const unsigned a = (ip >> 24) & 255, b = (ip >> 16) & 255;
    return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
}

inline bool privateGatewayParts(const std::string& gateway, std::string& ip, std::string& path) {
    ip.clear(); path.clear();
    if (gateway.size() > 256 || gateway.compare(0, 8, "https://") != 0) return false;
    size_t slash = gateway.find('/', 8);
    if (slash == std::string::npos || gateway.find_first_of("?#@\\", 8) < slash) return false;
    std::string authority = gateway.substr(8, slash - 8);
    size_t colon = authority.rfind(':');
    if (colon == std::string::npos || colon == 0 || colon + 1 == authority.size()) return false;
    std::string port = authority.substr(colon + 1);
    if (port.size() > 5 || !std::all_of(port.begin(), port.end(), [](unsigned char c){return std::isdigit(c);})) return false;
    int number = std::stoi(port);
    if (number < 1 || number > 65535) return false;
    ip = authority.substr(0, colon);
    path = gateway.substr(slash);
    if (!privateIPv4(ip) || path.size() < 18 || path.size() > 82 || path.back() != '/') return false;
    if (path[0] != '/' || !std::all_of(path.begin() + 1, path.end() - 1, [](unsigned char c){return std::isalnum(c) || c == '_' || c == '-';})) return false;
    return true;
}

inline bool privateToken(const std::string& value) {
    return value.size() >= 16 && value.size() <= 128 &&
        std::all_of(value.begin(), value.end(), [](unsigned char c){return std::isalnum(c) || c == '_' || c == '-';});
}

inline std::string privateB64Url(const uint8_t* data, size_t size) {
    std::string result(4 * ((size + 2) / 3), '\0');
    int n = EVP_EncodeBlock(reinterpret_cast<unsigned char*>(result.data()), data, static_cast<int>(size));
    result.resize(n);
    for (char& c : result) { if (c == '+') c = '-'; else if (c == '/') c = '_'; }
    while (!result.empty() && result.back() == '=') result.pop_back();
    return result;
}

inline bool privateUnb64Url(const std::string& text, std::vector<uint8_t>& data) {
    if (text.size() > 24000 || text.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-") != std::string::npos) return false;
    std::string encoded = text;
    for (char& c : encoded) { if (c == '-') c = '+'; else if (c == '_') c = '/'; }
    while (encoded.size() % 4) encoded.push_back('=');
    data.resize((encoded.size() / 4) * 3 + 1);
    int n = EVP_DecodeBlock(data.data(), reinterpret_cast<const unsigned char*>(encoded.data()), static_cast<int>(encoded.size()));
    if (n < 0) return false;
    while (!encoded.empty() && encoded.back() == '=') { --n; encoded.pop_back(); }
    data.resize(static_cast<size_t>(n));
    return true;
}

class PrivateGateway {
public:
    PrivateGateway() = default;
    PrivateGateway(const PrivateGateway&) = delete;
    PrivateGateway& operator=(const PrivateGateway&) = delete;
    ~PrivateGateway() { cancelPairing(); }

    std::string beginPairing() {
        cancelPairing();
        std::string host = localIPv4();
        if (host.empty()) { setStatus("Connect this console and your phone to the same local network."); return {}; }
        int listener = socket(AF_INET, SOCK_STREAM, 0);
        if (listener < 0) { setStatus("Could not open the one-time pairing listener."); return {}; }
        int reuse = 1;
        setsockopt(listener, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
        sockaddr_in address{}; address.sin_family = AF_INET; address.sin_addr.s_addr = inet_addr(host.c_str());
        if (bind(listener, reinterpret_cast<sockaddr*>(&address), sizeof(address)) || listen(listener, 1)) {
            close(listener); setStatus("Could not open the one-time pairing listener."); return {};
        }
        socklen_t addressSize = sizeof(address);
        if (getsockname(listener, reinterpret_cast<sockaddr*>(&address), &addressSize)) {
            close(listener); setStatus("Could not prepare a pairing address."); return {};
        }
        std::array<uint8_t, 32> key{};
        std::array<uint8_t, 16> idBytes{};
        if (RAND_bytes(key.data(), key.size()) != 1 || RAND_bytes(idBytes.data(), idBytes.size()) != 1) {
            close(listener); setStatus("Could not create a secure pairing code."); return {};
        }
        const std::string id = privateHex(idBytes.data(), idBytes.size());
        cJSON* root = cJSON_CreateObject();
        cJSON_AddNumberToObject(root, "v", 1);
        cJSON_AddStringToObject(root, "host", host.c_str());
        cJSON_AddNumberToObject(root, "port", ntohs(address.sin_port));
        cJSON_AddStringToObject(root, "id", id.c_str());
        cJSON_AddStringToObject(root, "key", privateHex(key.data(), key.size()).c_str());
        char* json = cJSON_PrintUnformatted(root);
        std::string code = json ? std::string("pleazyng-client-gateway-v1:") + privateB64Url(reinterpret_cast<uint8_t*>(json), std::strlen(json)) : "";
        std::free(json); cJSON_Delete(root);
        if (code.empty() || code.size() > 2048) { close(listener); setStatus("Could not create a secure pairing code."); return {}; }
        {
            std::lock_guard<std::mutex> lock(mutex_);
            listener_ = listener; pending_ = true; cancelled_ = false; pairingId_ = id; status_ = "Waiting for Pleazyng on your phone. This code expires in three minutes.";
        }
        worker_ = std::thread([this, listener, id, key] { receivePair(listener, id, key); });
        return code;
    }

    void cancelPairing() {
        std::thread worker;
        {
            std::lock_guard<std::mutex> lock(mutex_);
            cancelled_ = true;
            if (listener_ >= 0) shutdown(listener_, SHUT_RDWR);
            if (worker_.joinable()) worker = std::move(worker_);
        }
        if (worker.joinable()) worker.join();
        std::lock_guard<std::mutex> lock(mutex_);
        pending_ = false;
        pairingId_.clear();
        if (listener_ >= 0) { close(listener_); listener_ = -1; }
    }

    bool pending() const { std::lock_guard<std::mutex> lock(mutex_); return pending_; }
    bool hasProfile() { std::lock_guard<std::mutex> lock(mutex_); loadLocked(); return !locked_ && !profile_.origin.empty(); }
    bool hasRecord() const { return access(profilePath().c_str(), F_OK) == 0; }
    std::string status() const { std::lock_guard<std::mutex> lock(mutex_); return status_; }
    std::string pairingId() const { std::lock_guard<std::mutex> lock(mutex_); return pairingId_; }
    std::string savedOrigin() { std::lock_guard<std::mutex> lock(mutex_); loadLocked(); return profile_.origin; }

    bool forget() {
        cancelPairing();
        std::lock_guard<std::mutex> lock(mutex_);
        const bool a = std::remove(profilePath().c_str()) == 0 || errno == ENOENT;
        const bool b = std::remove(keyPath().c_str()) == 0 || errno == ENOENT;
        profile_ = {}; loaded_ = true; locked_ = false;
        status_ = "Saved private connection forgotten.";
        return a && b;
    }

    int route(const char* raw, char* mapped, size_t mappedSize, char* token, size_t tokenSize, char* ca, size_t caSize) {
        if (!raw || !mapped || !mappedSize || !token || !tokenSize || !ca || !caSize) return -1;
        std::lock_guard<std::mutex> lock(mutex_); loadLocked();
        std::string origin;
        if (!privateOrigin(raw, origin)) return 0;
        if (locked_) return profile_.origin.empty() || privateHostKey(origin) == privateHostKey(profile_.origin) ? -1 : 0;
        if (profile_.origin.empty() || privateHostKey(origin) != privateHostKey(profile_.origin)) return 0;
        if (origin != profile_.origin) return -1;
        if (!validProfile(profile_)) return -1;
        size_t end = std::string(raw).find_first_of("/?", 8);
        if (end == std::string::npos) end = std::strlen(raw);
        std::string rest = std::string(raw).substr(end);
        if (rest.empty()) rest = "/"; else if (rest[0] == '?') rest.insert(rest.begin(), '/');
        if (rest[0] != '/' || rest.find_first_of("\r\n#") != std::string::npos) return -1;
        std::string url = profile_.gateway + rest.substr(1);
        if (url.size() >= mappedSize || profile_.token.size() >= tokenSize || profile_.ca.size() >= caSize) return -1;
        std::memcpy(mapped, url.c_str(), url.size() + 1);
        std::memcpy(token, profile_.token.c_str(), profile_.token.size() + 1);
        std::memcpy(ca, profile_.ca.c_str(), profile_.ca.size() + 1);
        return 1;
    }

    // Test entry point for the host-only adapter contract test.
    bool installForTest(const PrivateGatewayProfile& profile) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (!validProfile(profile) || !persistLocked(profile)) return false;
        profile_ = profile; locked_ = false; loaded_ = true;
        return true;
    }

private:
    mutable std::mutex mutex_;
    std::thread worker_;
    int listener_ = -1;
    bool pending_ = false, loaded_ = false, locked_ = false;
    std::atomic_bool cancelled_{false};
    std::string status_ = "No private connection is paired.";
    std::string pairingId_;
    PrivateGatewayProfile profile_;

    static std::string privateHex(const uint8_t* data, size_t size) {
        static const char digits[] = "0123456789abcdef";
        std::string out(size * 2, '0');
        for (size_t i = 0; i < size; ++i) { out[i * 2] = digits[data[i] >> 4]; out[i * 2 + 1] = digits[data[i] & 15]; }
        return out;
    }

    std::string profilePath() const { return std::string(evo_data_path("pleazyng-private-connection.bin")); }
    std::string keyPath() const { return std::string(evo_data_path("pleazyng-private-connection.key")); }

    static std::string localIPv4() {
        ifaddrs* all = nullptr;
        if (getifaddrs(&all)) return {};
        std::string result;
        for (ifaddrs* item = all; item; item = item->ifa_next) {
            if (!item->ifa_addr || item->ifa_addr->sa_family != AF_INET || !(item->ifa_flags & IFF_UP) || (item->ifa_flags & IFF_LOOPBACK)) continue;
            auto* address = reinterpret_cast<sockaddr_in*>(item->ifa_addr);
            char text[INET_ADDRSTRLEN]{};
            if (!inet_ntop(AF_INET, &address->sin_addr, text, sizeof(text)) || !privateIPv4(text)) continue;
            result = text; break;
        }
        freeifaddrs(all); return result;
    }

    void setStatus(const std::string& value) { std::lock_guard<std::mutex> lock(mutex_); status_ = value; pending_ = false; }

    static bool validProfile(const PrivateGatewayProfile& p) {
        std::string origin, ip, path;
        if (p.server.empty() || !privateOrigin(p.server, origin) || origin != p.origin ||
            p.server.find_first_of("?#\\\r\n") != std::string::npos ||
            privateLower(p.server).find("%2e") != std::string::npos ||
            p.server.substr(origin.size()).find("..") != std::string::npos ||
            !privateGatewayParts(p.gateway, ip, path) || !privateToken(p.token) || p.ca.size() > 8192) return false;
        BIO* bio = BIO_new_mem_buf(p.ca.data(), static_cast<int>(p.ca.size()));
        X509* cert = bio ? PEM_read_bio_X509(bio, nullptr, nullptr, nullptr) : nullptr;
        bool ipMatches = false;
        in_addr expected{};
        if (inet_pton(AF_INET, ip.c_str(), &expected) == 1 && cert) {
            GENERAL_NAMES* names = static_cast<GENERAL_NAMES*>(X509_get_ext_d2i(cert, NID_subject_alt_name, nullptr, nullptr));
            for (int i = 0; names && i < sk_GENERAL_NAME_num(names); ++i) {
                const GENERAL_NAME* name = sk_GENERAL_NAME_value(names, i);
                if (name->type != GEN_IPADD) continue;
                const ASN1_OCTET_STRING* bytes = name->d.iPAddress;
                if (PLZ_ASN1_STRING_LENGTH(bytes) == sizeof(expected) &&
                    CRYPTO_memcmp(ASN1_STRING_get0_data(bytes), &expected, sizeof(expected)) == 0) ipMatches = true;
            }
            GENERAL_NAMES_free(names);
        }
        bool okay = cert && X509_check_ca(cert) > 0 && ipMatches;
        X509_free(cert); BIO_free(bio);
        return okay;
    }

    bool writeAtomic(const std::string& path, const uint8_t* bytes, size_t size) {
        const std::string temp = path + ".tmp";
        int fd = open(temp.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW, 0600);
        if (fd < 0) return false;
        bool okay = fchmod(fd, 0600) == 0;
        size_t done = 0;
        while (okay && done < size) {
            ssize_t n = write(fd, bytes + done, size - done);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) { okay = false; break; }
            done += static_cast<size_t>(n);
        }
        if (okay) okay = fsync(fd) == 0;
        if (close(fd)) okay = false;
        if (okay) okay = rename(temp.c_str(), path.c_str()) == 0;
        if (!okay) std::remove(temp.c_str());
        return okay;
    }

    bool readKey(std::array<uint8_t, 32>& key, bool create) {
        const std::string path = keyPath();
        int fd = open(path.c_str(), O_RDONLY | O_NOFOLLOW);
        if (fd >= 0) {
            ssize_t n = read(fd, key.data(), key.size());
            uint8_t extra; ssize_t more = read(fd, &extra, 1); close(fd);
            return n == static_cast<ssize_t>(key.size()) && more == 0;
        }
        if (!create || errno != ENOENT || RAND_bytes(key.data(), key.size()) != 1) return false;
        return writeAtomic(path, key.data(), key.size());
    }

    bool persistLocked(const PrivateGatewayProfile& profile) {
        cJSON* root = cJSON_CreateObject();
        if (!root) return false;
        cJSON_AddNumberToObject(root, "v", 1);
        cJSON_AddStringToObject(root, "server", profile.server.c_str());
        cJSON_AddStringToObject(root, "origin", profile.origin.c_str());
        cJSON_AddStringToObject(root, "gateway", profile.gateway.c_str());
        cJSON_AddStringToObject(root, "token", profile.token.c_str());
        cJSON_AddStringToObject(root, "ca", profile.ca.c_str());
        char* raw = cJSON_PrintUnformatted(root); cJSON_Delete(root);
        if (!raw) return false;
        std::string plain(raw); std::free(raw);
        std::array<uint8_t, 32> key{}; std::array<uint8_t, 12> nonce{}; std::array<uint8_t, 16> tag{};
        bool okay = readKey(key, true) && RAND_bytes(nonce.data(), nonce.size()) == 1;
        std::vector<uint8_t> encrypted(plain.size() + 16);
        EVP_CIPHER_CTX* ctx = okay ? EVP_CIPHER_CTX_new() : nullptr;
        int out = 0, final = 0;
        if (!ctx || EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr) != 1 ||
            EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, nonce.size(), nullptr) != 1 ||
            EVP_EncryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce.data()) != 1 ||
            EVP_EncryptUpdate(ctx, encrypted.data(), &out, reinterpret_cast<const uint8_t*>(plain.data()), plain.size()) != 1 ||
            EVP_EncryptFinal_ex(ctx, encrypted.data() + out, &final) != 1 ||
            EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_GET_TAG, tag.size(), tag.data()) != 1) okay = false;
        if (ctx) EVP_CIPHER_CTX_free(ctx);
        if (!okay) return false;
        encrypted.resize(out + final);
        std::string prefix = "PLZG1\n" + profile.origin + "\n";
        std::vector<uint8_t> file(prefix.begin(), prefix.end());
        file.insert(file.end(), nonce.begin(), nonce.end()); file.insert(file.end(), tag.begin(), tag.end());
        file.insert(file.end(), encrypted.begin(), encrypted.end());
        return writeAtomic(profilePath(), file.data(), file.size());
    }

    void loadLocked() {
        if (loaded_) return;
        loaded_ = true; profile_ = {}; locked_ = false;
        std::ifstream input(profilePath(), std::ios::binary);
        if (!input) return;
        std::vector<uint8_t> file((std::istreambuf_iterator<char>(input)), {});
        if (file.size() < 6 + 1 + 12 + 16 || file.size() > 16384 || std::string(file.begin(), file.begin() + 6) != "PLZG1\n") { locked_ = true; return; }
        auto begin = file.begin() + 6, end = std::find(begin, file.end(), static_cast<uint8_t>('\n'));
        if (end == file.end() || std::distance(begin, end) > 256) { locked_ = true; return; }
        profile_.origin.assign(begin, end);
        std::string check;
        if (!privateOrigin(profile_.origin, check) || check != profile_.origin) { locked_ = true; return; }
        const size_t offset = static_cast<size_t>(std::distance(file.begin(), end)) + 1;
        if (file.size() <= offset + 28) { locked_ = true; return; }
        std::array<uint8_t, 32> key{};
        if (!readKey(key, false)) { locked_ = true; return; }
        const uint8_t* nonce = file.data() + offset; const uint8_t* tag = nonce + 12; const uint8_t* cipher = tag + 16;
        const int cipherSize = static_cast<int>(file.size() - (offset + 28));
        std::vector<uint8_t> plain(static_cast<size_t>(cipherSize) + 1);
        EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new(); int out = 0, final = 0;
        bool okay = ctx && EVP_DecryptInit_ex(ctx, EVP_aes_256_gcm(), nullptr, nullptr, nullptr) == 1 &&
            EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_IVLEN, 12, nullptr) == 1 &&
            EVP_DecryptInit_ex(ctx, nullptr, nullptr, key.data(), nonce) == 1 &&
            EVP_DecryptUpdate(ctx, plain.data(), &out, cipher, cipherSize) == 1 &&
            EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_GCM_SET_TAG, 16, const_cast<uint8_t*>(tag)) == 1 &&
            EVP_DecryptFinal_ex(ctx, plain.data() + out, &final) == 1;
        if (ctx) EVP_CIPHER_CTX_free(ctx);
        if (!okay) { locked_ = true; return; }
        plain.resize(out + final);
        cJSON* root = cJSON_ParseWithLength(reinterpret_cast<const char*>(plain.data()), plain.size());
        PrivateGatewayProfile candidate{privateJsonString(root, "server"), privateJsonString(root, "origin"),
            privateJsonString(root, "gateway"), privateJsonString(root, "token"), privateJsonString(root, "ca")};
        cJSON_Delete(root);
        if (!validProfile(candidate) || candidate.origin != profile_.origin) { locked_ = true; return; }
        profile_ = std::move(candidate);
    }

    bool receiveExact(int fd, uint8_t* data, size_t size) {
        size_t done = 0;
        while (done < size) {
            if (cancelled_) return false;
            ssize_t n = recv(fd, data + done, size - done, 0);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) return false;
            done += static_cast<size_t>(n);
        }
        return true;
    }

    bool receiveEnvelope(int fd, const std::string& expectedId, const std::array<uint8_t, 32>& key, PrivateGatewayProfile& profile) {
        uint8_t frame[4];
        if (!receiveExact(fd, frame, sizeof(frame))) return false;
        uint32_t size = (uint32_t(frame[0]) << 24) | (uint32_t(frame[1]) << 16) | (uint32_t(frame[2]) << 8) | frame[3];
        if (!size || size > 16384) return false;
        std::string envelope(size, '\0');
        if (!receiveExact(fd, reinterpret_cast<uint8_t*>(envelope.data()), size)) return false;
        cJSON* root = cJSON_ParseWithLength(envelope.data(), envelope.size());
        std::string id = privateJsonString(root, "id"), ivText = privateJsonString(root, "iv"), cipherText = privateJsonString(root, "ciphertext"), macText = privateJsonString(root, "mac");
        cJSON* version = root ? cJSON_GetObjectItemCaseSensitive(root, "v") : nullptr;
        std::vector<uint8_t> iv, cipher, mac;
        bool okay = cJSON_IsNumber(version) && version->valueint == 1 && id == expectedId &&
            privateUnb64Url(ivText, iv) && privateUnb64Url(cipherText, cipher) && privateUnb64Url(macText, mac) &&
            iv.size() == 16 && !cipher.empty() && cipher.size() % 16 == 0 && cipher.size() <= 12288 && mac.size() == 32;
        cJSON_Delete(root);
        if (!okay) return false;
        const std::string aad = "Pleazyng gateway pairing v1:" + expectedId;
        std::vector<uint8_t> signedData(aad.begin(), aad.end());
        signedData.insert(signedData.end(), iv.begin(), iv.end()); signedData.insert(signedData.end(), cipher.begin(), cipher.end());
        std::array<uint8_t, 32> expectedMac{}; unsigned macSize = 0;
        if (!HMAC(EVP_sha256(), key.data() + 16, 16, signedData.data(), signedData.size(), expectedMac.data(), &macSize) || macSize != expectedMac.size() || CRYPTO_memcmp(expectedMac.data(), mac.data(), mac.size())) return false;
        std::vector<uint8_t> plain(cipher.size() + 16);
        EVP_CIPHER_CTX* ctx = EVP_CIPHER_CTX_new(); int out = 0, final = 0;
        okay = ctx && EVP_DecryptInit_ex(ctx, EVP_aes_128_cbc(), nullptr, key.data(), iv.data()) == 1 &&
            EVP_DecryptUpdate(ctx, plain.data(), &out, cipher.data(), cipher.size()) == 1 &&
            EVP_DecryptFinal_ex(ctx, plain.data() + out, &final) == 1;
        if (ctx) EVP_CIPHER_CTX_free(ctx);
        if (!okay) return false;
        cJSON* data = cJSON_ParseWithLength(reinterpret_cast<const char*>(plain.data()), out + final);
        cJSON* versionData = data ? cJSON_GetObjectItemCaseSensitive(data, "v") : nullptr;
        profile = {privateJsonString(data, "server"), "", privateJsonString(data, "gateway"), privateJsonString(data, "token"), privateJsonString(data, "ca")};
        if (cJSON_IsNumber(versionData) && versionData->valueint == 1) {
            privateOrigin(profile.server, profile.origin);
            okay = validProfile(profile);
        } else okay = false;
        cJSON_Delete(data);
        return okay;
    }

    void receivePair(int listener, std::string id, std::array<uint8_t, 32> key) {
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::minutes(3);
        bool done = false;
        while (!done && !cancelled_ && std::chrono::steady_clock::now() < deadline) {
            fd_set reads; FD_ZERO(&reads); FD_SET(listener, &reads); timeval timeout{1, 0};
            int ready = select(listener + 1, &reads, nullptr, nullptr, &timeout);
            if (ready < 0 && errno == EINTR) continue;
            if (ready <= 0) continue;
            sockaddr_in peer{}; socklen_t peerSize = sizeof(peer);
            int client = accept(listener, reinterpret_cast<sockaddr*>(&peer), &peerSize);
            if (client < 0) { if (errno == EINTR) continue; break; }
            timeval ioTimeout{8, 0}; setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &ioTimeout, sizeof(ioTimeout));
            setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &ioTimeout, sizeof(ioTimeout));
            PrivateGatewayProfile candidate;
            bool okay = receiveEnvelope(client, id, key, candidate);
            if (okay) {
                std::lock_guard<std::mutex> lock(mutex_);
                okay = persistLocked(candidate);
                if (okay) { profile_ = candidate; loaded_ = true; locked_ = false; status_ = "Private connection paired and encrypted for this console."; }
            }
            const char* answer = okay ? "OK" : "NO";
            (void)send(client, answer, 2, MSG_NOSIGNAL); close(client);
            if (okay) done = true;
            else { setStatus("Pairing was not accepted. Generate a new code and try again."); done = true; }
        }
        if (!done && !cancelled_) setStatus("Pairing expired. Generate a fresh code to try again.");
        {
            std::lock_guard<std::mutex> lock(mutex_);
            if (listener_ == listener) { close(listener_); listener_ = -1; }
            pending_ = false;
            if (cancelled_) status_ = "Pairing cancelled.";
        }
    }
};

} // namespace plz
