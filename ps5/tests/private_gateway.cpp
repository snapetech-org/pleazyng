#include <cassert>
#include <array>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>
#include <thread>
#include <vector>

#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/pem.h>
#include <openssl/x509v3.h>

#include "evo_data_path.h"
#include "pleazyng/private_gateway.hpp"

static std::string dataRoot;
extern "C" const char* evo_data_path(const char* leaf) {
    static thread_local std::string path;
    path = dataRoot + "/" + leaf;
    return path.c_str();
}

static std::string gatewayCertificate() {
    EVP_PKEY_CTX* keyContext = EVP_PKEY_CTX_new_id(EVP_PKEY_EC, nullptr);
    assert(keyContext && EVP_PKEY_keygen_init(keyContext) == 1);
    assert(EVP_PKEY_CTX_set_ec_paramgen_curve_nid(keyContext, NID_X9_62_prime256v1) == 1);
    EVP_PKEY* key = nullptr;
    assert(EVP_PKEY_keygen(keyContext, &key) == 1);
    EVP_PKEY_CTX_free(keyContext);
    X509* cert = X509_new();
    assert(cert);
    ASN1_INTEGER_set(X509_get_serialNumber(cert), 1);
    X509_gmtime_adj(X509_getm_notBefore(cert), -60);
    X509_gmtime_adj(X509_getm_notAfter(cert), 3600);
    X509_set_version(cert, 2);
    assert(X509_set_pubkey(cert, key) == 1);
    X509_NAME* subject = X509_NAME_new();
    assert(subject);
    X509_NAME_add_entry_by_txt(subject, "CN", MBSTRING_ASC,
        reinterpret_cast<const unsigned char*>("Pleazyng Test Gateway"), -1, -1, 0);
    assert(X509_set_subject_name(cert, subject) == 1 && X509_set_issuer_name(cert, subject) == 1);
    X509_NAME_free(subject);
    X509V3_CTX extensionContext{};
    X509V3_set_ctx(&extensionContext, cert, cert, nullptr, nullptr, 0);
    X509_EXTENSION* ca = X509V3_EXT_conf_nid(nullptr, &extensionContext, NID_basic_constraints,
        const_cast<char*>("critical,CA:TRUE"));
    X509_EXTENSION* san = X509V3_EXT_conf_nid(nullptr, &extensionContext, NID_subject_alt_name,
        const_cast<char*>("IP:192.168.1.2"));
    assert(ca && san && X509_add_ext(cert, ca, -1) == 1 && X509_add_ext(cert, san, -1) == 1);
    X509_EXTENSION_free(ca); X509_EXTENSION_free(san);
    assert(X509_sign(cert, key, EVP_sha256()) > 0);
    BIO* bio = BIO_new(BIO_s_mem());
    assert(PEM_write_bio_X509(bio, cert) == 1);
    BUF_MEM* memory = nullptr; BIO_get_mem_ptr(bio, &memory);
    std::string result(memory->data, memory->length);
    BIO_free(bio); X509_free(cert); EVP_PKEY_free(key);
    return result;
}

int main() {
    char root[] = "/tmp/pleazyng-private-gateway-XXXXXX";
    assert(mkdtemp(root));
    dataRoot = root;
    const std::string ca = gatewayCertificate();
    plz::PrivateGatewayProfile profile{
        "https://media.example.test/emby", "https://media.example.test",
        "https://192.168.1.2:44321/abcdefghijklmnop/", "Gateway_token_1234567890", ca};
    plz::PrivateGateway writer;
    assert(writer.installForTest(profile));
    char mapped[2048]{}, token[129]{}, returnedCa[8193]{};
    assert(writer.route("https://media.example.test/emby/Items?Limit=5", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == 1);
    assert(std::string(mapped) == "https://192.168.1.2:44321/abcdefghijklmnop/emby/Items?Limit=5");
    assert(std::string(token) == profile.token && std::string(returnedCa) == ca);
    assert(writer.route("http://media.example.test/emby/Items", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == -1);
    assert(writer.route("https://media.example.test:8443/emby/Items", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == -1);
    assert(writer.route("https://other.example.test/emby/Items", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == 0);

    struct stat keyStat{};
    assert(stat((dataRoot + "/pleazyng-private-connection.key").c_str(), &keyStat) == 0);
    assert((keyStat.st_mode & 077) == 0);
    std::ifstream storedFile(dataRoot + "/pleazyng-private-connection.bin", std::ios::binary);
    const std::string stored((std::istreambuf_iterator<char>(storedFile)), {});
    assert(!stored.empty() && stored.find(profile.token) == std::string::npos && stored.find(ca) == std::string::npos);

    plz::PrivateGateway restored;
    assert(restored.hasProfile());
    assert(restored.route("https://media.example.test/emby/Videos/1", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == 1);
    assert(std::string(mapped) == "https://192.168.1.2:44321/abcdefghijklmnop/emby/Videos/1");

    {
        FILE* file = std::fopen((dataRoot + "/pleazyng-private-connection.bin").c_str(), "r+b");
        assert(file && std::fseek(file, -1, SEEK_END) == 0);
        int byte = std::fgetc(file); assert(byte != EOF);
        assert(std::fseek(file, -1, SEEK_END) == 0);
        std::fputc(byte ^ 0x40, file); std::fclose(file);
    }
    plz::PrivateGateway damaged;
    assert(!damaged.hasProfile() && damaged.hasRecord());
    assert(damaged.route("https://media.example.test/emby/Videos/1", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == -1);
    assert(damaged.route("https://public.example.test/", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == 0);
    assert(damaged.forget());

    plz::PrivateGatewayProfile httpProfile = profile;
    httpProfile.server = "http://media.example.test/emby";
    httpProfile.origin = "http://media.example.test";
    plz::PrivateGateway httpWriter;
    assert(httpWriter.installForTest(httpProfile));
    assert(httpWriter.route("http://media.example.test/emby/Items", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == 1);
    assert(httpWriter.route("https://media.example.test/emby/Items", mapped, sizeof mapped,
        token, sizeof token, returnedCa, sizeof returnedCa) == -1);
    assert(httpWriter.forget());

    plz::PrivateGateway pairing;
    const std::string pairCode = pairing.beginPairing();
    assert(pairCode.rfind("pleazyng-client-gateway-v1:", 0) == 0);
    std::vector<uint8_t> pairBytes;
    assert(plz::privateUnb64Url(pairCode.substr(std::strlen("pleazyng-client-gateway-v1:")), pairBytes));
    cJSON* pair = cJSON_ParseWithLength(reinterpret_cast<const char*>(pairBytes.data()), pairBytes.size());
    assert(pair);
    const std::string host = plz::privateJsonString(pair, "host");
    const std::string id = plz::privateJsonString(pair, "id");
    const std::string keyHex = plz::privateJsonString(pair, "key");
    const int port = cJSON_GetObjectItemCaseSensitive(pair, "port")->valueint;
    cJSON_Delete(pair);
    std::array<uint8_t, 32> pairingKey{};
    auto hexValue=[](char c){return c>='0'&&c<='9'?c-'0':c>='a'&&c<='f'?c-'a'+10:c-'A'+10;};
    assert(keyHex.size() == pairingKey.size() * 2);
    for (size_t i=0;i<pairingKey.size();++i) pairingKey[i]=uint8_t((hexValue(keyHex[i*2])<<4)|hexValue(keyHex[i*2+1]));
    cJSON* incoming=cJSON_CreateObject();
    cJSON_AddNumberToObject(incoming,"v",1);cJSON_AddStringToObject(incoming,"server",profile.server.c_str());
    cJSON_AddStringToObject(incoming,"gateway",profile.gateway.c_str());
    cJSON_AddStringToObject(incoming,"token",profile.token.c_str());cJSON_AddStringToObject(incoming,"ca",profile.ca.c_str());
    char* incomingText=cJSON_PrintUnformatted(incoming);cJSON_Delete(incoming);
    assert(incomingText);
    std::array<uint8_t,16> iv{};assert(RAND_bytes(iv.data(),iv.size())==1);
    std::vector<uint8_t> cipher(std::strlen(incomingText)+EVP_MAX_BLOCK_LENGTH);
    EVP_CIPHER_CTX* cipherContext=EVP_CIPHER_CTX_new();int cipherFirst=0,cipherFinal=0;
    assert(cipherContext && EVP_EncryptInit_ex(cipherContext,EVP_aes_128_cbc(),nullptr,pairingKey.data(),iv.data())==1);
    assert(EVP_EncryptUpdate(cipherContext,cipher.data(),&cipherFirst,
        reinterpret_cast<const uint8_t*>(incomingText),std::strlen(incomingText))==1);
    assert(EVP_EncryptFinal_ex(cipherContext,cipher.data()+cipherFirst,&cipherFinal)==1);
    EVP_CIPHER_CTX_free(cipherContext);std::free(incomingText);cipher.resize(cipherFirst+cipherFinal);
    std::string aad="Pleazyng gateway pairing v1:"+id;
    std::vector<uint8_t> signedData(aad.begin(),aad.end());signedData.insert(signedData.end(),iv.begin(),iv.end());signedData.insert(signedData.end(),cipher.begin(),cipher.end());
    std::array<uint8_t,32> mac{};unsigned macLength=0;
    assert(HMAC(EVP_sha256(),pairingKey.data()+16,16,signedData.data(),signedData.size(),mac.data(),&macLength) && macLength==mac.size());
    cJSON* envelope=cJSON_CreateObject();cJSON_AddNumberToObject(envelope,"v",1);cJSON_AddStringToObject(envelope,"id",id.c_str());
    const std::string ivText=plz::privateB64Url(iv.data(),iv.size());
    const std::string cipherText=plz::privateB64Url(cipher.data(),cipher.size());
    const std::string macText=plz::privateB64Url(mac.data(),mac.size());
    cJSON_AddStringToObject(envelope,"iv",ivText.c_str());cJSON_AddStringToObject(envelope,"ciphertext",cipherText.c_str());
    cJSON_AddStringToObject(envelope,"mac",macText.c_str());char* envelopeText=cJSON_PrintUnformatted(envelope);cJSON_Delete(envelope);
    assert(envelopeText);
    int peer=socket(AF_INET,SOCK_STREAM,0);assert(peer>=0);sockaddr_in destination{};destination.sin_family=AF_INET;
    destination.sin_port=htons(static_cast<uint16_t>(port));assert(inet_pton(AF_INET,host.c_str(),&destination.sin_addr)==1);
    assert(connect(peer,reinterpret_cast<sockaddr*>(&destination),sizeof(destination))==0);
    const uint32_t size=static_cast<uint32_t>(std::strlen(envelopeText));const uint8_t frame[]={uint8_t(size>>24),uint8_t(size>>16),uint8_t(size>>8),uint8_t(size)};
    assert(send(peer,frame,sizeof(frame),0)==sizeof(frame));assert(send(peer,envelopeText,size,0)==static_cast<ssize_t>(size));
    std::free(envelopeText);char response[2]{};assert(recv(peer,response,sizeof(response),MSG_WAITALL)==sizeof(response));close(peer);
    assert(std::string(response,2)=="OK");
    for(int i=0;i<200 && pairing.pending();++i)std::this_thread::sleep_for(std::chrono::milliseconds(10));
    assert(!pairing.pending() && pairing.hasProfile());
    assert(pairing.route("https://media.example.test/emby/Items",mapped,sizeof mapped,token,sizeof token,returnedCa,sizeof returnedCa)==1);
    pairing.cancelPairing();
    std::filesystem::remove_all(dataRoot);
    std::cout << "PS5 phone pairing, encrypted persistence, exact-origin routing, protected file mode and corrupt-profile fail-closed checks passed\n";
}
