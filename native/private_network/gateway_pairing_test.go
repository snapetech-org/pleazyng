package main

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net"
	"net/netip"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestParseClientPairCodeRequiresPrivateIPv4AndStrongKey(t *testing.T) {
	key := "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"
	encode := func(host string, port int, candidateKey string) string {
		payload, err := json.Marshal(clientPairCode{Version: 1, Host: host, Port: port, ID: "a2f8d11e9cb64c4c", Key: candidateKey})
		if err != nil {
			t.Fatal(err)
		}
		return clientPairPrefix + base64.RawURLEncoding.EncodeToString(payload)
	}
	valid, err := parseClientPairCode(encode("192.168.1.20", 44321, key))
	if err != nil || valid.Host != "192.168.1.20" || valid.Port != 44321 || len(valid.KeyBytes) != 32 {
		t.Fatalf("valid pair code parsed as %+v, %v", valid, err)
	}
	for _, raw := range []string{
		encode("8.8.8.8", 44321, key),
		encode("127.0.0.1", 44321, key),
		encode("192.168.1.20", 65536, key),
		encode("192.168.1.20", 44321, "0011"),
	} {
		if _, err := parseClientPairCode(raw); err == nil {
			t.Fatalf("unsafe pair code was accepted: %q", raw)
		}
	}
}

func TestGatewayPreviewShowsOnlyAValidatedShortPairingIdentity(t *testing.T) {
	key := "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"
	payload, err := json.Marshal(clientPairCode{Version: 1, Host: "192.168.1.20", Port: 44321, ID: "a2f8d11e9cb64c4c", Key: key})
	if err != nil {
		t.Fatal(err)
	}
	preview, err := run(request{Op: "gateway-preview", Token: clientPairPrefix + base64.RawURLEncoding.EncodeToString(payload)})
	if err != nil || preview["id"] != "a2f8d11e9cb64c4c" {
		t.Fatalf("validated pair identity not returned: preview=%v err=%v", preview, err)
	}
	if len(preview) != 1 {
		t.Fatalf("pair preview exposed extra fields: %v", preview)
	}
	if _, err := run(request{Op: "gateway-preview", Token: clientPairPrefix + "invalid"}); err == nil {
		t.Fatal("invalid pair code passed preview")
	}
}

func TestGatewayPairingSendsOnlyAuthenticatedEncryptedProfile(t *testing.T) {
	host := gatewayTestPrivateAddress(t)
	pairListener, err := net.Listen("tcp4", net.JoinHostPort(host.String(), "0"))
	if err != nil {
		t.Skipf("private interface cannot accept local test traffic: %v", err)
	}
	defer pairListener.Close()
	port := pairListener.Addr().(*net.TCPAddr).Port
	key := make([]byte, 32)
	if _, err := rand.Read(key); err != nil {
		t.Fatal(err)
	}
	codeJSON, err := json.Marshal(clientPairCode{Version: 1, Host: host.String(), Port: port, ID: "f0c242ac81bb4106", Key: hex.EncodeToString(key)})
	if err != nil {
		t.Fatal(err)
	}
	code := clientPairPrefix + base64.RawURLEncoding.EncodeToString(codeJSON)

	s := &session{token: "internal-route", host: "media.example", addr: "media.example:8096", scheme: "http"}
	gateway, err := s.startGateway(host.String())
	if err != nil {
		t.Skipf("private interface cannot bind secure test gateway: %v", err)
	}
	defer s.close()

	accepted := make(chan error, 1)
	go func() {
		conn, err := pairListener.Accept()
		if err != nil {
			accepted <- err
			return
		}
		defer conn.Close()
		_ = conn.SetDeadline(time.Now().Add(3 * time.Second))
		var header [4]byte
		if _, err := io.ReadFull(conn, header[:]); err != nil {
			accepted <- err
			return
		}
		size := binary.BigEndian.Uint32(header[:])
		if size == 0 || size > 16384 {
			accepted <- fmt.Errorf("envelope size rejected: %d", size)
			return
		}
		data := make([]byte, size)
		if _, err := io.ReadFull(conn, data); err != nil {
			accepted <- err
			return
		}
		var envelope gatewayEnvelope
		if err := json.Unmarshal(data, &envelope); err != nil || envelope.Version != 1 || envelope.ID != "f0c242ac81bb4106" {
			accepted <- fmt.Errorf("envelope mismatch: json=%v version=%d id-match=%t", err, envelope.Version, envelope.ID == "f0c242ac81bb4106")
			return
		}
		iv, err := base64.RawURLEncoding.DecodeString(envelope.IV)
		if err != nil {
			accepted <- fmt.Errorf("iv decode: %w", err)
			return
		}
		ciphertext, err := base64.RawURLEncoding.DecodeString(envelope.Ciphertext)
		if err != nil {
			accepted <- fmt.Errorf("ciphertext decode: %w", err)
			return
		}
		block, err := aes.NewCipher(key[:16])
		if err != nil {
			accepted <- err
			return
		}
		macBytes, err := base64.RawURLEncoding.DecodeString(envelope.MAC)
		if err != nil {
			accepted <- fmt.Errorf("mac decode: %w", err)
			return
		}
		mac := hmac.New(sha256.New, key[16:])
		_, _ = mac.Write([]byte(gatewayPairAad + ":" + envelope.ID))
		_, _ = mac.Write(iv)
		_, _ = mac.Write(ciphertext)
		if len(iv) != aes.BlockSize || len(ciphertext) == 0 || len(ciphertext)%aes.BlockSize != 0 || !hmac.Equal(mac.Sum(nil), macBytes) {
			accepted <- fmt.Errorf("envelope integrity failure: iv=%d ciphertext=%d mac=%t", len(iv), len(ciphertext), hmac.Equal(mac.Sum(nil), macBytes))
			return
		}
		plain := make([]byte, len(ciphertext))
		cipher.NewCBCDecrypter(block, iv).CryptBlocks(plain, ciphertext)
		padding := int(plain[len(plain)-1])
		if padding < 1 || padding > aes.BlockSize || padding > len(plain) || !bytes.Equal(plain[len(plain)-padding:], bytes.Repeat([]byte{byte(padding)}, padding)) {
			accepted <- fmt.Errorf("cipher padding rejected: %d/%d", padding, len(plain))
			return
		}
		plain = plain[:len(plain)-padding]
		var profile gatewayProfile
		if err := json.Unmarshal(plain, &profile); err != nil {
			accepted <- fmt.Errorf("profile JSON: %w", err)
			return
		}
		if profile.ID != envelope.ID || profile.Server != "http://media.example:8096/emby" ||
			profile.Gateway != gateway["gateway"] || profile.Token != gateway["gatewayToken"] || profile.CA != gateway["gatewayCA"] {
			accepted <- fmt.Errorf("profile mismatch: id=%t server=%q gateway=%t token=%t ca=%t",
				profile.ID == envelope.ID, profile.Server, profile.Gateway == gateway["gateway"],
				profile.Token == gateway["gatewayToken"], profile.CA == gateway["gatewayCA"])
			return
		}
		_, err = io.WriteString(conn, "OK")
		accepted <- err
	}()

	validRequest := request{
		Token: code, RouteToken: "internal-route", Server: "http://media.example:8096/emby", GatewayURL: gateway["gateway"].(string),
		GatewayToken: gateway["gatewayToken"].(string), GatewayCA: gateway["gatewayCA"].(string),
	}
	for _, invalid := range []request{
		{Token: code, RouteToken: "different-route", Server: validRequest.Server, GatewayURL: validRequest.GatewayURL, GatewayToken: validRequest.GatewayToken, GatewayCA: validRequest.GatewayCA},
		{Token: code, RouteToken: validRequest.RouteToken, Server: "http://other.example:8096/emby", GatewayURL: validRequest.GatewayURL, GatewayToken: validRequest.GatewayToken, GatewayCA: validRequest.GatewayCA},
		{Token: code, RouteToken: validRequest.RouteToken, Server: validRequest.Server, GatewayURL: validRequest.GatewayURL, GatewayToken: "Gateway_token_123456789X", GatewayCA: validRequest.GatewayCA},
		{Token: code, RouteToken: validRequest.RouteToken, Server: validRequest.Server, GatewayURL: validRequest.GatewayURL, GatewayToken: validRequest.GatewayToken, GatewayCA: "different certificate"},
	} {
		if _, err := pairGateway(invalid, s); err == nil {
			t.Fatalf("mismatched route pair request was accepted: %+v", invalid)
		}
	}
	_, err = pairGateway(validRequest, s)
	if err != nil {
		select {
		case receiverErr := <-accepted:
			t.Fatalf("%v (receiver: %v)", err, receiverErr)
		case <-time.After(50 * time.Millisecond):
			t.Fatal(err)
		}
	}
	if err := <-accepted; err != nil {
		t.Fatal(err)
	}
	if strings.Contains(gateway["gatewayCA"].(string), "PRIVATE KEY") {
		t.Fatal("gateway pairing exposed its server private key")
	}
}

func gatewayTestPrivateAddress(t *testing.T) netip.Addr {
	t.Helper()
	addresses, err := net.InterfaceAddrs()
	if err != nil {
		t.Fatal(err)
	}
	for _, address := range addresses {
		prefix, err := netip.ParsePrefix(address.String())
		if err != nil {
			continue
		}
		ip := prefix.Addr().Unmap()
		if ip.Is4() && gatewayPrivateIP(ip) {
			return ip
		}
	}
	t.Skip("no private IPv4 interface is available")
	return netip.Addr{}
}

func TestClientPairRequestUsesOnlyTheEncodedPrivateHostAndPort(t *testing.T) {
	code, err := parseClientPairCode(clientPairPrefix + base64.RawURLEncoding.EncodeToString([]byte(`{"v":1,"host":"192.168.1.30","port":5000,"id":"f0c242ac81bb4106","key":"00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff"}`)))
	if err != nil {
		t.Fatal(err)
	}
	if net.JoinHostPort(code.Host, strconv.Itoa(code.Port)) != "192.168.1.30:5000" {
		t.Fatalf("unexpected client pair destination: %+v", code)
	}
}
