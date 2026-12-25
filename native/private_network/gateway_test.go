package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/pem"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"net/url"
	"strconv"
	"strings"
	"testing"
)

func TestGatewayAddressMustBePrivateAndAssigned(t *testing.T) {
	ip, lan, err := net.ParseCIDR("192.168.1.14/24")
	if err != nil {
		t.Fatal(err)
	}
	lan.IP = ip
	assigned := []net.Addr{lan}
	for _, value := range []string{"192.168.1.14", "10.0.0.7", "127.0.0.1", "169.254.1.2", "8.8.8.8", "0.0.0.0"} {
		ip := netip.MustParseAddr(value)
		valid := ip.IsPrivate() && !ip.IsLoopback() && !ip.IsLinkLocalUnicast() && !ip.IsUnspecified() && gatewayAddressAssigned(ip, assigned)
		if valid != (value == "192.168.1.14") {
			t.Fatalf("gateway address %s valid=%t", value, valid)
		}
	}
}

func TestGatewayCertificateIsBoundToItsPrivateAddress(t *testing.T) {
	ip := netip.MustParseAddr("192.168.1.14")
	certificate, caPEM, err := gatewayCertificate(ip)
	if err != nil {
		t.Fatal(err)
	}
	block, rest := pem.Decode(caPEM)
	if block == nil || block.Type != "CERTIFICATE" || len(rest) != 0 {
		t.Fatal("invalid gateway CA encoding")
	}
	parsed, err := x509.ParseCertificate(block.Bytes)
	if err != nil {
		t.Fatal(err)
	}
	if !parsed.IsCA || !parsed.BasicConstraintsValid || len(parsed.IPAddresses) != 1 || !parsed.IPAddresses[0].Equal(ip.AsSlice()) {
		t.Fatalf("gateway certificate is not bound to %s: %+v", ip, parsed)
	}
	if len(certificate.Certificate) != 1 || certificate.PrivateKey == nil {
		t.Fatal("gateway TLS key pair is incomplete")
	}
}

func TestGatewayTLSAuthenticatesAndForwardsOnlyPairedRoute(t *testing.T) {
	var forwardedPath, leakedGatewayToken string
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		forwardedPath = r.URL.RequestURI()
		leakedGatewayToken = r.Header.Get(gatewayHeader)
		if r.URL.Path == "/stream.m3u8" {
			if r.URL.Query().Get("unsafe-content-type") == "1" {
				w.Header().Set("Content-Type", "text/html; charset=utf-8")
			} else {
				w.Header().Set("Content-Type", "application/vnd.apple.mpegurl")
			}
			_, _ = io.WriteString(w, "#EXTM3U\nsegment.ts?auth=server-secret\n")
			return
		}
		w.Header().Set("Accept-Ranges", "bytes")
		w.Header().Set("Content-Range", "bytes 4-7/12")
		w.WriteHeader(http.StatusPartialContent)
		_, _ = io.WriteString(w, "data")
	}))
	defer target.Close()
	remote, err := netip.ParseAddrPort(strings.TrimPrefix(target.URL, "http://"))
	if err != nil {
		t.Fatal(err)
	}
	addresses, err := net.InterfaceAddrs()
	if err != nil {
		t.Fatal(err)
	}
	var host netip.Addr
	for _, address := range addresses {
		prefix, parseErr := netip.ParsePrefix(address.String())
		if parseErr == nil {
			candidate := prefix.Addr().Unmap()
			if candidate.IsPrivate() && !candidate.IsLoopback() && !candidate.IsLinkLocalUnicast() {
				host = candidate
				break
			}
		}
	}
	if !host.IsValid() {
		t.Skip("no private local interface is available")
	}
	s := &session{
		host: remote.Addr().String(), addr: net.JoinHostPort(remote.Addr().String(), strconv.Itoa(int(remote.Port()))),
		token: "internal-route", scheme: "http", ctx: context.Background(),
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != net.JoinHostPort(remote.Addr().String(), strconv.Itoa(int(remote.Port()))) {
				return nil, errUnexpectedPrivateDestination
			}
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		},
	}
	data, err := s.startGateway(host.String())
	if err != nil {
		t.Fatal(err)
	}
	defer s.close()
	root := x509.NewCertPool()
	if !root.AppendCertsFromPEM([]byte(data["gatewayCA"].(string))) {
		t.Fatal("gateway CA could not be loaded")
	}
	client := &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{RootCAs: root}}}
	defer client.CloseIdleConnections()
	base := data["gateway"].(string)
	unauthorized, err := http.NewRequest(http.MethodGet, base+"stream", nil)
	if err != nil {
		t.Fatal(err)
	}
	unauthorized.Header.Set("Range", "bytes=4-7")
	response, err := client.Do(unauthorized)
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	if response.StatusCode != http.StatusUnauthorized {
		t.Fatalf("unpaired request returned %d", response.StatusCode)
	}

	request, err := http.NewRequest(http.MethodGet, base+"stream", nil)
	if err != nil {
		t.Fatal(err)
	}
	request.Header.Set(gatewayHeader, data["gatewayToken"].(string))
	request.Header.Set("Range", "bytes=4-7")
	response, err = client.Do(request)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	body, err := io.ReadAll(response.Body)
	if err != nil {
		t.Fatal(err)
	}
	if response.StatusCode != http.StatusPartialContent || string(body) != "data" ||
		response.Header.Get("Content-Range") != "bytes 4-7/12" || forwardedPath != "/stream" || leakedGatewayToken != "" {
		t.Fatalf("gateway response status=%d body=%q range=%q path=%q leaked=%q", response.StatusCode, body,
			response.Header.Get("Content-Range"), forwardedPath, leakedGatewayToken)
	}
	if response.Header.Get("X-Content-Type-Options") != "nosniff" ||
		response.Header.Get("Content-Security-Policy") != "sandbox; default-src 'none'; base-uri 'none'" {
		t.Fatalf("gateway response lacks active-content protections: nosniff=%q csp=%q",
			response.Header.Get("X-Content-Type-Options"), response.Header.Get("Content-Security-Policy"))
	}

	manifestRequest, err := http.NewRequest(http.MethodGet, base+"stream.m3u8", nil)
	if err != nil {
		t.Fatal(err)
	}
	manifestRequest.Header.Set(gatewayHeader, data["gatewayToken"].(string))
	manifestResponse, err := client.Do(manifestRequest)
	if err != nil {
		t.Fatal(err)
	}
	manifest, err := io.ReadAll(manifestResponse.Body)
	manifestResponse.Body.Close()
	if err != nil {
		t.Fatal(err)
	}
	if manifestResponse.StatusCode != http.StatusOK || !strings.Contains(string(manifest), base+"segment.ts") ||
		!strings.Contains(string(manifest), "auth=server-secret") ||
		manifestResponse.Header.Get("Content-Type") != "application/vnd.apple.mpegurl" ||
		manifestResponse.Header.Get("X-Content-Type-Options") != "nosniff" ||
		manifestResponse.Header.Get("Content-Security-Policy") != "sandbox; default-src 'none'; base-uri 'none'" {
		t.Fatalf("manifest was not confined to gateway: status=%d body=%q", manifestResponse.StatusCode, manifest)
	}
	unsafeTypeRequest, err := http.NewRequest(http.MethodGet, base+"stream.m3u8?unsafe-content-type=1", nil)
	if err != nil {
		t.Fatal(err)
	}
	unsafeTypeRequest.Header.Set(gatewayHeader, data["gatewayToken"].(string))
	unsafeTypeResponse, err := client.Do(unsafeTypeRequest)
	if err != nil {
		t.Fatal(err)
	}
	_, _ = io.Copy(io.Discard, unsafeTypeResponse.Body)
	unsafeTypeResponse.Body.Close()
	if unsafeTypeResponse.StatusCode != http.StatusOK ||
		unsafeTypeResponse.Header.Get("Content-Type") != "application/vnd.apple.mpegurl" ||
		unsafeTypeResponse.Header.Get("X-Content-Type-Options") != "nosniff" ||
		unsafeTypeResponse.Header.Get("Content-Security-Policy") != "sandbox; default-src 'none'; base-uri 'none'" {
		t.Fatalf("upstream active content type escaped manifest route: status=%d type=%q nosniff=%q",
			unsafeTypeResponse.StatusCode, unsafeTypeResponse.Header.Get("Content-Type"),
			unsafeTypeResponse.Header.Get("X-Content-Type-Options"))
	}
	segmentURL := strings.TrimSpace(strings.TrimPrefix(string(manifest), "#EXTM3U\n"))
	segmentRequest, err := http.NewRequest(http.MethodGet, segmentURL, nil)
	if err != nil {
		t.Fatal(err)
	}
	segmentRequest.Header.Set(gatewayHeader, data["gatewayToken"].(string))
	segmentResponse, err := client.Do(segmentRequest)
	if err != nil {
		t.Fatal(err)
	}
	segmentBody, err := io.ReadAll(segmentResponse.Body)
	segmentResponse.Body.Close()
	if err != nil || segmentResponse.StatusCode != http.StatusPartialContent || string(segmentBody) != "data" || forwardedPath != "/segment.ts?auth=server-secret" {
		t.Fatalf("routed segment status=%d body=%q path=%q err=%v", segmentResponse.StatusCode, segmentBody, forwardedPath, err)
	}
}

func TestGatewayManifestRejectsCrossOriginChildren(t *testing.T) {
	source, err := url.Parse("https://media.example:8920/video/master.m3u8")
	if err != nil {
		t.Fatal(err)
	}
	gateway := gatewayProxyContext{publicScheme: "https", publicHost: "192.168.1.2:44221", pathToken: "opaque"}
	if _, err := rewriteGatewayManifest([]byte("#EXTM3U\nhttps://cdn.example/segment.ts\n"), source, "application/vnd.apple.mpegurl", gateway); err == nil {
		t.Fatal("cross-origin media URI escaped the private gateway")
	}
	if _, err := rewriteGatewayManifest([]byte("<html><script>alert(1)</script></html>"), source, "text/html", gateway); err == nil {
		t.Fatal("HTML was accepted as an HLS manifest")
	}
}

func TestGatewayManifestRewritesDASHChildren(t *testing.T) {
	source, err := url.Parse("https://media.example:8920/video/manifest.mpd")
	if err != nil {
		t.Fatal(err)
	}
	gateway := gatewayProxyContext{publicScheme: "https", publicHost: "192.168.1.2:44221", pathToken: "opaque"}
	body := []byte(`<MPD><BaseURL>dash/</BaseURL><Period><SegmentTemplate media="$Number$.m4s" initialization="init.mp4"/></Period></MPD>`)
	got, err := rewriteGatewayManifest(body, source, "application/dash+xml", gateway)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := rewriteGatewayManifest([]byte(`<html><script>alert(1)</script></html>`), source, "text/html", gateway); err == nil {
		t.Fatal("HTML was accepted as a DASH manifest")
	}
	text := string(got)
	for _, want := range []string{"https://192.168.1.2:44221/opaque/video/dash/", "https://192.168.1.2:44221/opaque/video/dash/$Number$.m4s", "https://192.168.1.2:44221/opaque/video/dash/init.mp4"} {
		if !strings.Contains(text, want) {
			t.Fatalf("DASH manifest missing rewritten URI %q: %s", want, text)
		}
	}
}
