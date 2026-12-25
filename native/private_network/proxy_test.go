package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strconv"
	"strings"
	"sync/atomic"
	"testing"
)

var errUnexpectedPrivateDestination = errors.New("unexpected private destination")

func TestLoopbackProxyUsesOnlyConfiguredRoute(t *testing.T) {
	var routed atomic.Int64
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/Videos/item/stream" {
			http.NotFound(w, r)
			return
		}
		if r.Header.Get("Range") != "bytes=4-7" {
			http.Error(w, "missing range", http.StatusBadRequest)
			return
		}
		w.Header().Set("Content-Type", "video/mp4")
		w.Header().Set("Content-Range", "bytes 4-7/12")
		w.WriteHeader(http.StatusPartialContent)
		_, _ = w.Write([]byte("data"))
	}))
	defer target.Close()
	remote, err := url.Parse(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	s := &session{
		host: remote.Hostname(), addr: remote.Host, token: "capability-test", scheme: remote.Scheme,
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != remote.Host {
				return nil, errUnexpectedPrivateDestination
			}
			routed.Add(1)
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		},
	}
	port, err := s.startProxy()
	if err != nil {
		t.Fatal(err)
	}
	defer s.proxyServer.Close()
	defer s.proxyListener.Close()
	local := "http://127.0.0.1:" + strconv.Itoa(port)
	client := &http.Client{CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}

	unauthorized, err := client.Get(local + "/wrong/Videos/item/stream")
	if err != nil {
		t.Fatal(err)
	}
	unauthorized.Body.Close()
	if unauthorized.StatusCode != http.StatusNotFound || routed.Load() != 0 {
		t.Fatalf("unauthorized route status=%d dials=%d", unauthorized.StatusCode, routed.Load())
	}

	req, err := http.NewRequest(http.MethodGet, local+"/"+s.token+"/Videos/item/stream", nil)
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Range", "bytes=4-7")
	response, err := client.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	body := new(strings.Builder)
	if _, err := io.Copy(body, response.Body); err != nil {
		t.Fatal(err)
	}
	if response.StatusCode != http.StatusPartialContent || response.Header.Get("Content-Range") != "bytes 4-7/12" || body.String() != "data" {
		t.Fatalf("response status=%d range=%q body=%q", response.StatusCode, response.Header.Get("Content-Range"), body.String())
	}
	if response.Header.Get("Access-Control-Allow-Origin") != "*" || routed.Load() != 1 {
		t.Fatalf("CORS=%q routed dials=%d", response.Header.Get("Access-Control-Allow-Origin"), routed.Load())
	}
}

func TestLoopbackProxyRejectsCrossOriginRedirect(t *testing.T) {
	redirect := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Location", "http://example.invalid/private")
		w.WriteHeader(http.StatusFound)
	}))
	defer redirect.Close()
	remote, err := url.Parse(redirect.URL)
	if err != nil {
		t.Fatal(err)
	}
	s := &session{
		host: remote.Hostname(), addr: remote.Host, token: "redirect-test", scheme: remote.Scheme,
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != remote.Host {
				return nil, errUnexpectedPrivateDestination
			}
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		},
	}
	port, err := s.startProxy()
	if err != nil {
		t.Fatal(err)
	}
	defer s.proxyServer.Close()
	defer s.proxyListener.Close()
	response, err := http.Get("http://127.0.0.1:" + strconv.Itoa(port) + "/" + s.token + "/")
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusBadGateway {
		t.Fatalf("cross-origin redirect returned %d", response.StatusCode)
	}
}

func TestForwardProxyUsesOnlyConfiguredHTTPOrigin(t *testing.T) {
	var routed atomic.Int64
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer target.Close()
	other := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusNoContent)
	}))
	defer other.Close()
	remote, err := url.Parse(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	s := &session{host: remote.Hostname(), addr: remote.Host, token: "forward-test", scheme: remote.Scheme,
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != remote.Host {
				return nil, errUnexpectedPrivateDestination
			}
			routed.Add(1)
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		}}
	port, err := s.startProxy()
	if err != nil {
		t.Fatal(err)
	}
	defer s.proxyServer.Close()
	defer s.proxyListener.Close()
	proxy, err := url.Parse("http://127.0.0.1:" + strconv.Itoa(port))
	if err != nil {
		t.Fatal(err)
	}
	proxy.User = url.User(s.token)
	client := &http.Client{Transport: &http.Transport{Proxy: http.ProxyURL(proxy)}}
	response, err := client.Get(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	if response.StatusCode != http.StatusNoContent || routed.Load() != 1 {
		t.Fatalf("configured response status=%d routed=%d", response.StatusCode, routed.Load())
	}
	response, err = client.Get(other.URL)
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	if response.StatusCode != http.StatusForbidden || routed.Load() != 1 {
		t.Fatalf("off-origin response status=%d routed=%d", response.StatusCode, routed.Load())
	}
}

func TestForwardProxyAndConnectRequireSessionCapability(t *testing.T) {
	var routed atomic.Int64
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		routed.Add(1)
		w.WriteHeader(http.StatusNoContent)
	}))
	defer target.Close()
	remote, err := url.Parse(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	s := &session{host: remote.Hostname(), addr: remote.Host, token: "required-capability", scheme: remote.Scheme,
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != remote.Host {
				return nil, errUnexpectedPrivateDestination
			}
			routed.Add(1)
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		}}
	port, err := s.startProxy()
	if err != nil {
		t.Fatal(err)
	}
	defer s.proxyServer.Close()
	defer s.proxyListener.Close()
	proxyAddress := net.JoinHostPort("127.0.0.1", strconv.Itoa(port))
	proxyURL, err := url.Parse("http://" + proxyAddress)
	if err != nil {
		t.Fatal(err)
	}

	client := &http.Client{Transport: &http.Transport{Proxy: http.ProxyURL(proxyURL)}}
	response, err := client.Get(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	if response.StatusCode != http.StatusProxyAuthRequired || routed.Load() != 0 {
		t.Fatalf("unauthorized absolute-form status=%d routed=%d", response.StatusCode, routed.Load())
	}
	wrongCapability := *proxyURL
	wrongCapability.User = url.User("another-session")
	client.Transport = &http.Transport{Proxy: http.ProxyURL(&wrongCapability)}
	response, err = client.Get(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	if response.StatusCode != http.StatusProxyAuthRequired || routed.Load() != 0 {
		t.Fatalf("wrong absolute-form capability status=%d routed=%d", response.StatusCode, routed.Load())
	}

	conn, err := net.Dial("tcp", proxyAddress)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := fmt.Fprintf(conn, "CONNECT %s HTTP/1.1\r\nHost: %s\r\n\r\n", remote.Host, remote.Host); err != nil {
		conn.Close()
		t.Fatal(err)
	}
	connectResponse, err := http.ReadResponse(bufio.NewReader(conn), &http.Request{Method: http.MethodConnect})
	if err != nil {
		conn.Close()
		t.Fatal(err)
	}
	connectResponse.Body.Close()
	conn.Close()
	if connectResponse.StatusCode != http.StatusProxyAuthRequired || routed.Load() != 0 {
		t.Fatalf("unauthorized CONNECT status=%d routed=%d", connectResponse.StatusCode, routed.Load())
	}
}

func TestForwardProxyConnectKeepsTLSInsideConfiguredTunnel(t *testing.T) {
	var routed atomic.Int64
	target := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/private" {
			http.NotFound(w, r)
			return
		}
		_, _ = io.WriteString(w, "private response")
	}))
	defer target.Close()
	remote, err := url.Parse(target.URL)
	if err != nil {
		t.Fatal(err)
	}
	s := &session{host: remote.Hostname(), addr: remote.Host, token: "connect-test", scheme: remote.Scheme,
		ctx: context.Background(),
		dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != remote.Host {
				return nil, errUnexpectedPrivateDestination
			}
			routed.Add(1)
			return (&net.Dialer{}).DialContext(ctx, network, addr)
		}}
	port, err := s.startProxy()
	if err != nil {
		t.Fatal(err)
	}
	defer s.proxyServer.Close()
	defer s.proxyListener.Close()
	proxy, err := url.Parse("http://127.0.0.1:" + strconv.Itoa(port))
	if err != nil {
		t.Fatal(err)
	}
	client := target.Client()
	transport := client.Transport.(*http.Transport).Clone()
	proxy.User = url.User(s.token)
	transport.Proxy = http.ProxyURL(proxy)
	client.Transport = transport
	response, err := client.Get(target.URL + "/private")
	if err != nil {
		t.Fatal(err)
	}
	defer response.Body.Close()
	body, err := io.ReadAll(response.Body)
	if err != nil {
		t.Fatal(err)
	}
	if response.StatusCode != http.StatusOK || string(body) != "private response" || routed.Load() != 1 {
		t.Fatalf("configured response status=%d body=%q routed=%d", response.StatusCode, body, routed.Load())
	}
}
