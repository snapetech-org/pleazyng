package main

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/subtle"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/pem"
	"errors"
	"math/big"
	"net"
	"net/http"
	"net/netip"
	"net/url"
	"sort"
	"strconv"
	"strings"
	"time"
)

const gatewayHeader = "X-Pleazyng-Gateway"

// startGateway shares one already-running private route with a paired local
// client. It binds only to a private address assigned to this device. The
// certificate and bearer are session-scoped and disappear when the route stops.
func (s *session) startGateway(host string) (result, error) {
	s.shareMu.Lock()
	defer s.shareMu.Unlock()
	var ip netip.Addr
	var err error
	if strings.TrimSpace(host) == "" {
		ip, err = preferredGatewayAddress()
	} else {
		ip, err = netip.ParseAddr(host)
	}
	if err != nil || !ip.IsPrivate() || ip.IsLoopback() || ip.IsLinkLocalUnicast() || ip.IsUnspecified() {
		return nil, errors.New("Choose a private address on this device's local network.")
	}
	addrs, err := net.InterfaceAddrs()
	if err != nil || !gatewayAddressAssigned(ip, addrs) {
		return nil, errors.New("That address is not assigned to this device.")
	}
	if s.shareListener != nil {
		if s.shareListener.Addr().(*net.TCPAddr).IP.Equal(ip.AsSlice()) {
			return s.gatewayDetails(), nil
		}
		if s.shareServer != nil {
			_ = s.shareServer.Close()
		}
		_ = s.shareListener.Close()
		s.shareListener, s.shareServer = nil, nil
		s.shareToken, s.sharePath, s.shareCertificate = "", "", ""
	}

	certificate, caPEM, err := gatewayCertificate(ip)
	if err != nil {
		return nil, errors.New("Could not prepare a secure local connection.")
	}
	listener, err := tls.Listen("tcp", net.JoinHostPort(ip.String(), "0"), &tls.Config{
		Certificates: []tls.Certificate{certificate},
		MinVersion:   tls.VersionTLS12,
	})
	if err != nil {
		return nil, errors.New("Could not open the secure local connection.")
	}
	s.shareListener = listener
	s.shareToken = rand.Text()
	s.sharePath = rand.Text()
	s.shareCertificate = string(caPEM)
	s.shareServer = &http.Server{
		Handler:           http.HandlerFunc(s.gatewayRequest),
		ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout:       60 * time.Second,
		MaxHeaderBytes:    32 << 10,
	}
	go func() { _ = s.shareServer.Serve(listener) }()
	return s.gatewayDetails(), nil
}

func preferredGatewayAddress() (netip.Addr, error) {
	interfaces, err := net.Interfaces()
	if err != nil {
		return netip.Addr{}, err
	}
	sort.SliceStable(interfaces, func(i, j int) bool {
		return gatewayInterfacePriority(interfaces[i].Name) < gatewayInterfacePriority(interfaces[j].Name)
	})
	for _, iface := range interfaces {
		priority := gatewayInterfacePriority(iface.Name)
		if priority == 99 || iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagLoopback != 0 {
			continue
		}
		addresses, err := iface.Addrs()
		if err != nil {
			continue
		}
		for _, address := range addresses {
			prefix, err := netip.ParsePrefix(address.String())
			if err != nil {
				continue
			}
			ip := prefix.Addr().Unmap()
			if ip.Is4() && gatewayPrivateIP(ip) {
				return ip, nil
			}
		}
	}
	return netip.Addr{}, errors.New("No private local network address is available.")
}

func gatewayInterfacePriority(name string) int {
	name = strings.ToLower(name)
	for _, rejected := range []string{"lo", "wg", "tun", "utun", "tailscale", "vpn", "docker", "veth", "virbr", "vmnet", "vbox", "zt"} {
		if strings.Contains(name, rejected) {
			return 99
		}
	}
	for _, wireless := range []string{"wlan", "wifi", "wi-fi"} {
		if strings.Contains(name, wireless) {
			return 0
		}
	}
	for _, wired := range []string{"ethernet", "en", "eth", "bridge", "lan"} {
		if strings.Contains(name, wired) {
			return 1
		}
	}
	return 99
}

func (s *session) gatewayDetails() result {
	if s.shareListener == nil || s.shareToken == "" || s.sharePath == "" || s.shareCertificate == "" {
		return result{}
	}
	proxy := gatewayProxyURL(s.shareListener.Addr(), s.sharePath)
	if proxy == "" {
		return result{}
	}
	return result{
		"gateway":      proxy,
		"gatewayToken": s.shareToken,
		"gatewayCA":    s.shareCertificate,
	}
}

func (s *session) gatewayRequest(w http.ResponseWriter, r *http.Request) {
	got := r.Header.Get(gatewayHeader)
	s.shareMu.RLock()
	token, pathToken := s.shareToken, s.sharePath
	publicHost := ""
	if s.shareListener != nil {
		publicHost = s.shareListener.Addr().String()
	}
	s.shareMu.RUnlock()
	if token == "" || len(got) != len(token) ||
		subtle.ConstantTimeCompare([]byte(got), []byte(token)) != 1 {
		http.Error(w, "Private connection pairing required.", http.StatusUnauthorized)
		return
	}
	if pathToken == "" || publicHost == "" || !strings.HasPrefix(r.URL.Path, "/"+pathToken+"/") {
		http.NotFound(w, r)
		return
	}
	forward := r.Clone(r.Context())
	forward.URL = new(url.URL)
	*forward.URL = *r.URL
	forward.URL.Path = "/" + s.token + strings.TrimPrefix(r.URL.Path, "/"+pathToken)
	forward = forward.WithContext(context.WithValue(forward.Context(), gatewayProxyContextKey{}, gatewayProxyContext{
		publicScheme: "https",
		publicHost:   publicHost,
		pathToken:    pathToken,
	}))
	s.proxyRequest(w, forward)
}

func gatewayAddressAssigned(ip netip.Addr, addresses []net.Addr) bool {
	for _, address := range addresses {
		prefix, err := netip.ParsePrefix(address.String())
		if err == nil && prefix.Addr().Unmap() == ip.Unmap() {
			return true
		}
	}
	return false
}

func gatewayCertificate(ip netip.Addr) (tls.Certificate, []byte, error) {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	serial, err := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 128))
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	now := time.Now()
	template := &x509.Certificate{
		SerialNumber:          serial,
		Subject:               pkix.Name{CommonName: "Pleazyng Private Gateway"},
		NotBefore:             now.Add(-5 * time.Minute),
		NotAfter:              now.Add(24 * time.Hour),
		KeyUsage:              x509.KeyUsageDigitalSignature | x509.KeyUsageCertSign,
		ExtKeyUsage:           []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth},
		BasicConstraintsValid: true,
		IsCA:                  true,
		IPAddresses:           []net.IP{net.IP(ip.AsSlice())},
	}
	der, err := x509.CreateCertificate(rand.Reader, template, template, &key.PublicKey, key)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	keyDER, err := x509.MarshalPKCS8PrivateKey(key)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	certPEM := pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der})
	keyPEM := pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: keyDER})
	certificate, err := tls.X509KeyPair(certPEM, keyPEM)
	if err != nil {
		return tls.Certificate{}, nil, err
	}
	return certificate, certPEM, nil
}

func gatewayPort(address net.Addr) (int, bool) {
	tcp, ok := address.(*net.TCPAddr)
	if !ok || tcp.Port < 1 || tcp.Port > 65535 {
		return 0, false
	}
	return tcp.Port, true
}

func gatewayProxyURL(address net.Addr, routeToken string) string {
	port, ok := gatewayPort(address)
	if !ok {
		return ""
	}
	tcp := address.(*net.TCPAddr)
	return "https://" + net.JoinHostPort(tcp.IP.String(), strconv.Itoa(port)) + "/" + routeToken + "/"
}
