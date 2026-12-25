package main

import (
	"bytes"
	"crypto/aes"
	"crypto/cipher"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"io"
	"net"
	"net/netip"
	"net/url"
	"regexp"
	"strconv"
	"strings"
	"time"
)

const clientPairPrefix = "pleazyng-client-gateway-v1:"
const gatewayPairAad = "Pleazyng gateway pairing v1"

var (
	clientPairIDPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{16,64}$`)
	gatewayTokenPattern = regexp.MustCompile(`^[A-Za-z0-9_-]{16,128}$`)
	gatewayPathPattern  = regexp.MustCompile(`^/[A-Za-z0-9_-]{16,80}/$`)
)

type clientPairCode struct {
	Version int    `json:"v"`
	Host    string `json:"host"`
	Port    int    `json:"port"`
	ID      string `json:"id"`
	Key     string `json:"key"`
}

type gatewayEnvelope struct {
	Version    int    `json:"v"`
	ID         string `json:"id"`
	IV         string `json:"iv"`
	Ciphertext string `json:"ciphertext"`
	MAC        string `json:"mac"`
}

type gatewayProfile struct {
	Version int    `json:"v"`
	ID      string `json:"id"`
	Server  string `json:"server"`
	Gateway string `json:"gateway"`
	Token   string `json:"token"`
	CA      string `json:"ca"`
}

type parsedClientPairCode struct {
	ID       string
	Host     string
	Port     int
	KeyBytes []byte
}

func pairGateway(r request, active *session) (result, error) {
	code, err := parseClientPairCode(r.Token)
	if err != nil {
		return nil, err
	}
	if active == nil || r.RouteToken == "" || r.RouteToken != active.token || !activeServerMatches(r.Server, active) {
		return nil, errors.New("Choose the active private connection for this media server.")
	}
	if !gatewayTokenPattern.MatchString(r.GatewayToken) || len(r.GatewayCA) > 8192 {
		return nil, errors.New("Private gateway details are invalid.")
	}
	server, err := url.Parse(r.Server)
	if err != nil || (server.Scheme != "http" && server.Scheme != "https") || server.Host == "" ||
		server.User != nil || server.RawQuery != "" || server.Fragment != "" {
		return nil, errors.New("Private server address is invalid.")
	}
	if len(server.String()) > 2048 || strings.Contains(server.EscapedPath(), "..") ||
		strings.Contains(strings.ToLower(server.EscapedPath()), "%2e") || strings.Contains(server.Path, "\\") {
		return nil, errors.New("Private server address is invalid.")
	}
	active.shareMu.RLock()
	activeGatewayURL := ""
	if active.shareListener != nil && active.shareServer != nil && active.shareToken != "" && active.sharePath != "" {
		activeGatewayURL = gatewayProxyURL(active.shareListener.Addr(), active.sharePath)
	}
	activeGatewayToken, activeGatewayCA := active.shareToken, active.shareCertificate
	active.shareMu.RUnlock()
	if activeGatewayURL == "" || r.GatewayURL != activeGatewayURL || len(r.GatewayToken) != len(activeGatewayToken) ||
		subtle.ConstantTimeCompare([]byte(r.GatewayToken), []byte(activeGatewayToken)) != 1 || r.GatewayCA != activeGatewayCA {
		return nil, errors.New("Private gateway is no longer active. Pair again from the selected connection.")
	}
	gatewayURL, err := url.Parse(r.GatewayURL)
	if err != nil || gatewayURL.Scheme != "https" || gatewayURL.User != nil || gatewayURL.RawQuery != "" ||
		gatewayURL.Fragment != "" || gatewayURL.Port() == "" || !gatewayPathPattern.MatchString(gatewayURL.Path) {
		return nil, errors.New("Private gateway address is invalid.")
	}
	gatewayIP, err := netip.ParseAddr(gatewayURL.Hostname())
	if err != nil || !gatewayPrivateIP(gatewayIP) || !rokuCertificateMatches(r.GatewayCA, gatewayIP) {
		return nil, errors.New("Private gateway certificate could not be verified.")
	}
	profile := gatewayProfile{
		Version: 1,
		ID:      code.ID,
		Server:  server.String(),
		Gateway: r.GatewayURL,
		Token:   r.GatewayToken,
		CA:      r.GatewayCA,
	}
	plain, err := json.Marshal(profile)
	if err != nil || len(plain) > 12000 {
		return nil, errors.New("Private gateway pairing data is too large.")
	}
	block, err := aes.NewCipher(code.KeyBytes[:16])
	if err != nil {
		return nil, errors.New("Private gateway pairing could not be prepared.")
	}
	iv := make([]byte, aes.BlockSize)
	if _, err = rand.Read(iv); err != nil {
		return nil, errors.New("Private gateway pairing could not be prepared.")
	}
	pad := aes.BlockSize - len(plain)%aes.BlockSize
	plain = append(plain, bytes.Repeat([]byte{byte(pad)}, pad)...)
	ciphertext := make([]byte, len(plain))
	cipher.NewCBCEncrypter(block, iv).CryptBlocks(ciphertext, plain)
	mac := hmac.New(sha256.New, code.KeyBytes[16:])
	_, _ = mac.Write([]byte(gatewayPairAad + ":" + code.ID))
	_, _ = mac.Write(iv)
	_, _ = mac.Write(ciphertext)
	envelope, err := json.Marshal(gatewayEnvelope{
		Version: 1, ID: code.ID,
		IV:         base64.RawURLEncoding.EncodeToString(iv),
		Ciphertext: base64.RawURLEncoding.EncodeToString(ciphertext),
		MAC:        base64.RawURLEncoding.EncodeToString(mac.Sum(nil)),
	})
	if err != nil || len(envelope) > 16384 {
		return nil, errors.New("Private gateway pairing data is too large.")
	}
	conn, err := net.DialTimeout("tcp", net.JoinHostPort(code.Host, strconv.Itoa(code.Port)), 8*time.Second)
	if err != nil {
		return nil, errors.New("Device could not be reached. Check that it is on the same local network.")
	}
	defer conn.Close()
	_ = conn.SetDeadline(time.Now().Add(8 * time.Second))
	var header [4]byte
	binary.BigEndian.PutUint32(header[:], uint32(len(envelope)))
	if _, err = conn.Write(header[:]); err != nil {
		return nil, errors.New("Could not send private gateway details to the device.")
	}
	if _, err = conn.Write(envelope); err != nil {
		return nil, errors.New("Could not send private gateway details to the device.")
	}
	response := make([]byte, 2)
	if _, err = io.ReadFull(conn, response); err != nil || subtle.ConstantTimeCompare(response, []byte("OK")) != 1 {
		return nil, errors.New("The device did not accept the private connection.")
	}
	return result{}, nil
}

func activeServerMatches(raw string, active *session) bool {
	server, err := url.Parse(raw)
	if err != nil || server.User != nil || active == nil || !strings.EqualFold(server.Scheme, active.scheme) {
		return false
	}
	configuredHost, configuredPort, err := net.SplitHostPort(active.addr)
	if err != nil {
		return false
	}
	port := server.Port()
	if port == "" {
		if server.Scheme == "https" {
			port = "443"
		} else if server.Scheme == "http" {
			port = "80"
		} else {
			return false
		}
	}
	if port != configuredPort {
		return false
	}
	requestedHost, err := netip.ParseAddr(server.Hostname())
	if err == nil {
		configuredIP, parseErr := netip.ParseAddr(configuredHost)
		return parseErr == nil && requestedHost == configuredIP
	}
	return strings.EqualFold(server.Hostname(), configuredHost)
}

func parseClientPairCode(raw string) (parsedClientPairCode, error) {
	code, ok := strings.CutPrefix(raw, clientPairPrefix)
	if !ok || len(code) > 2048 {
		return parsedClientPairCode{}, errors.New("Scan a current Pleazyng Client pairing code.")
	}
	data, err := base64.RawURLEncoding.DecodeString(code)
	if err != nil || len(data) > 1024 {
		return parsedClientPairCode{}, errors.New("Client pairing code is not valid.")
	}
	var payload clientPairCode
	decoder := json.NewDecoder(strings.NewReader(string(data)))
	decoder.DisallowUnknownFields()
	if decoder.Decode(&payload) != nil || payload.Version != 1 || !clientPairIDPattern.MatchString(payload.ID) ||
		payload.Port < 1024 || payload.Port > 65535 {
		return parsedClientPairCode{}, errors.New("Client pairing code is not valid.")
	}
	ip, err := netip.ParseAddr(payload.Host)
	if err != nil || !gatewayPrivateIP(ip) || ip.Is4In6() {
		return parsedClientPairCode{}, errors.New("Client pairing must use a private local network address.")
	}
	key, err := hex.DecodeString(payload.Key)
	if err != nil || len(key) != 32 {
		return parsedClientPairCode{}, errors.New("Client pairing code is not valid.")
	}
	return parsedClientPairCode{ID: payload.ID, Host: ip.String(), Port: payload.Port, KeyBytes: key}, nil
}

func gatewayPrivateIP(ip netip.Addr) bool {
	return ip.IsValid() && ip.IsPrivate() && !ip.IsLoopback() && !ip.IsLinkLocalUnicast() && !ip.IsUnspecified()
}

func rokuCertificateMatches(pemData string, gatewayIP netip.Addr) bool {
	block, rest := pem.Decode([]byte(pemData))
	if block == nil || block.Type != "CERTIFICATE" || len(bytes.TrimSpace(rest)) != 0 {
		return false
	}
	certificate, err := x509.ParseCertificate(block.Bytes)
	if err != nil || !certificate.IsCA || !certificate.BasicConstraintsValid ||
		time.Now().Before(certificate.NotBefore) || time.Now().After(certificate.NotAfter) {
		return false
	}
	for _, ip := range certificate.IPAddresses {
		if ip.Equal(gatewayIP.AsSlice()) {
			return true
		}
	}
	return false
}
