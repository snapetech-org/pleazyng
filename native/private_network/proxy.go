package main

import (
	"context"
	"crypto/subtle"
	"encoding/base64"
	"errors"
	"io"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"
)

const maxProxyRequestBody = 8 << 20

// startProxy exposes one fixed media origin to an embedded WebView. The
// capability is scoped to this session and the route never falls back to the
// device network.
func (s *session) startProxy() (int, error) {
	listener, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return 0, err
	}
	s.proxyListener = listener
	s.proxyServer = &http.Server{
		Handler:           http.HandlerFunc(s.proxyRequest),
		ReadHeaderTimeout: 5 * time.Second,
		IdleTimeout:       30 * time.Second,
		MaxHeaderBytes:    32 << 10,
	}
	go func() { _ = s.proxyServer.Serve(listener) }()
	return listener.Addr().(*net.TCPAddr).Port, nil
}

func (s *session) proxyRequest(w http.ResponseWriter, r *http.Request) {
	if r.Method == http.MethodConnect {
		s.proxyConnect(w, r)
		return
	}
	if r.URL.IsAbs() {
		s.proxyForward(w, r)
		return
	}
	s.proxyReverse(w, r)
}

// proxyConnect supports platform HTTP clients that can use an app-local HTTP
// proxy but cannot attach a custom dialer to HTTPS requests. CONNECT is only
// allowed to this session's configured origin; the TLS stream remains
// end-to-end between the app client and that origin.
func (s *session) proxyConnect(w http.ResponseWriter, r *http.Request) {
	if !s.requireProxyCapability(w, r) {
		return
	}
	if !strings.EqualFold(r.Host, s.addr) {
		http.Error(w, "Private proxy destination is not allowed.", http.StatusForbidden)
		return
	}
	remote, err := s.dial(r.Context(), "tcp", s.addr)
	if err != nil {
		http.Error(w, "The private media server could not be reached.", http.StatusBadGateway)
		return
	}
	hijacker, ok := w.(http.Hijacker)
	if !ok {
		remote.Close()
		http.Error(w, "Private proxy is unavailable.", http.StatusInternalServerError)
		return
	}
	client, buffer, err := hijacker.Hijack()
	if err != nil {
		remote.Close()
		return
	}
	if _, err = buffer.WriteString("HTTP/1.1 200 Connection Established\r\nProxy-Agent: Pleazyng\r\n\r\n"); err != nil {
		client.Close()
		remote.Close()
		return
	}
	if err = buffer.Flush(); err != nil {
		client.Close()
		remote.Close()
		return
	}
	var once sync.Once
	closeBoth := func() { once.Do(func() { _ = client.Close(); _ = remote.Close() }) }
	stopSessionClose := context.AfterFunc(s.ctx, closeBoth)
	stopRequestClose := context.AfterFunc(r.Context(), closeBoth)
	if buffered := buffer.Reader.Buffered(); buffered > 0 {
		if _, err = io.CopyN(remote, buffer.Reader, int64(buffered)); err != nil {
			closeBoth()
			stopSessionClose()
			stopRequestClose()
			return
		}
	}
	finished := make(chan struct{}, 2)
	go func() {
		_, _ = io.Copy(remote, client)
		if half, ok := remote.(interface{ CloseWrite() error }); ok {
			_ = half.CloseWrite()
		}
		finished <- struct{}{}
	}()
	go func() {
		_, _ = io.Copy(client, remote)
		if half, ok := client.(interface{ CloseWrite() error }); ok {
			_ = half.CloseWrite()
		}
		finished <- struct{}{}
	}()
	<-finished
	closeBoth()
	<-finished
	stopSessionClose()
	stopRequestClose()
}

// proxyForward handles cleartext requests sent in absolute-form by an HTTP
// proxy client. The URL must match the configured scheme and exact origin.
func (s *session) proxyForward(w http.ResponseWriter, r *http.Request) {
	if !s.requireProxyCapability(w, r) {
		return
	}
	if r.URL.Scheme != s.scheme || !strings.EqualFold(r.URL.Host, s.addr) {
		http.Error(w, "Private proxy destination is not allowed.", http.StatusForbidden)
		return
	}
	s.proxyOrigin(w, r, r.URL)
}

func (s *session) requireProxyCapability(w http.ResponseWriter, r *http.Request) bool {
	scheme, credentials, ok := strings.Cut(r.Header.Get("Proxy-Authorization"), " ")
	expected := base64.StdEncoding.EncodeToString([]byte(s.token + ":"))
	if ok && strings.EqualFold(scheme, "Basic") &&
		subtle.ConstantTimeCompare([]byte(credentials), []byte(expected)) == 1 {
		return true
	}
	w.Header().Set("Proxy-Authenticate", `Basic realm="Pleazyng private media"`)
	http.Error(w, "Private proxy capability is required.", http.StatusProxyAuthRequired)
	return false
}

// proxyReverse serves an authenticated fixed-origin URL to players that only
// accept a direct media URL and cannot use the platform HTTP proxy settings.
func (s *session) proxyReverse(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Access-Control-Allow-Origin", "*")
	w.Header().Set("Access-Control-Allow-Methods", "GET, HEAD, POST, PUT, PATCH, DELETE, OPTIONS")
	w.Header().Set("Access-Control-Allow-Headers", "Accept, Content-Type, Authorization, Range, X-Emby-Authorization, X-Emby-Token, X-Plex-Token, X-Plex-Client-Identifier, X-Plex-Product")
	w.Header().Set("Access-Control-Expose-Headers", "Accept-Ranges, Content-Length, Content-Range, ETag, Last-Modified")
	w.Header().Set("Cache-Control", "no-store")
	if r.Method == http.MethodOptions {
		w.WriteHeader(http.StatusNoContent)
		return
	}
	if !strings.HasPrefix(r.URL.Path, "/"+s.token+"/") {
		http.NotFound(w, r)
		return
	}
	if r.Method != http.MethodGet && r.Method != http.MethodHead && r.Method != http.MethodPost && r.Method != http.MethodPut && r.Method != http.MethodPatch && r.Method != http.MethodDelete {
		http.Error(w, "Unsupported request method.", http.StatusMethodNotAllowed)
		return
	}
	path := strings.TrimPrefix(r.URL.Path, "/"+s.token)
	if path == "" {
		path = "/"
	}
	if strings.ContainsAny(path, "\r\n\x00") || r.ContentLength > maxProxyRequestBody {
		http.Error(w, "Invalid request.", http.StatusBadRequest)
		return
	}
	u := &url.URL{Scheme: s.scheme, Host: s.addr, Path: path, RawQuery: r.URL.RawQuery}
	if gateway, ok := r.Context().Value(gatewayProxyContextKey{}).(gatewayProxyContext); ok {
		s.proxyOriginWithGateway(w, r, u, gateway)
		return
	}
	s.proxyOrigin(w, r, u)
}

func (s *session) proxyOrigin(w http.ResponseWriter, r *http.Request, u *url.URL) {
	s.proxyOriginWithGateway(w, r, u, gatewayProxyContext{})
}

func (s *session) proxyOriginWithGateway(w http.ResponseWriter, r *http.Request, u *url.URL, gateway gatewayProxyContext) {
	// Proxy responses may originate from a configurable private server. Keep
	// active content inert if a browser ever navigates to a proxied URL.
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Content-Security-Policy", "sandbox; default-src 'none'; base-uri 'none'")
	if r.Method != http.MethodGet && r.Method != http.MethodHead && r.Method != http.MethodPost && r.Method != http.MethodPut && r.Method != http.MethodPatch && r.Method != http.MethodDelete {
		http.Error(w, "Unsupported request method.", http.StatusMethodNotAllowed)
		return
	}
	if r.ContentLength > maxProxyRequestBody {
		http.Error(w, "Invalid request.", http.StatusBadRequest)
		return
	}
	var body io.Reader
	if r.Body != nil {
		body = http.MaxBytesReader(w, r.Body, maxProxyRequestBody)
	}
	req, err := http.NewRequestWithContext(r.Context(), r.Method, u.String(), body)
	if err != nil {
		http.Error(w, "Invalid request.", http.StatusBadRequest)
		return
	}
	for name, values := range r.Header {
		if blockedProxyHeader(name) {
			continue
		}
		for _, value := range values {
			req.Header.Add(name, value)
		}
	}
	if gateway.pathToken != "" {
		req.Header.Set("Accept-Encoding", "identity")
	}
	req.Host = s.addr
	transport := &http.Transport{
		DialContext:           s.dial,
		DisableKeepAlives:     true,
		ResponseHeaderTimeout: 15 * time.Second,
		TLSHandshakeTimeout:   10 * time.Second,
	}
	client := &http.Client{
		Transport: transport,
		Timeout:   0,
		CheckRedirect: func(next *http.Request, previous []*http.Request) error {
			if len(previous) >= 5 || next.URL.Scheme != s.scheme || !strings.EqualFold(next.URL.Host, s.addr) {
				return errors.New("Private server redirected outside its configured origin.")
			}
			return nil
		},
	}
	response, err := client.Do(req)
	if err != nil {
		transport.CloseIdleConnections()
		http.Error(w, "The private media server could not be reached.", http.StatusBadGateway)
		return
	}
	defer response.Body.Close()
	defer transport.CloseIdleConnections()
	for _, name := range []string{"Accept-Ranges", "Content-Length", "Content-Range", "Content-Type", "ETag", "Last-Modified", "Cache-Control", "Content-Encoding"} {
		if value := response.Header.Get(name); value != "" {
			w.Header().Set(name, value)
		}
	}
	if gateway.pathToken != "" && r.Method == http.MethodGet && response.StatusCode >= 200 && response.StatusCode < 300 &&
		isGatewayManifest(u.Path, response.Header.Get("Content-Type")) {
		body, readErr := io.ReadAll(io.LimitReader(response.Body, maxGatewayManifestBytes+1))
		if readErr != nil || len(body) > maxGatewayManifestBytes {
			http.Error(w, "Private media manifest is too large.", http.StatusBadGateway)
			return
		}
		source := response.Request.URL
		if source == nil {
			source = u
		}
		rewritten, rewriteErr := rewriteGatewayManifest(body, source, response.Header.Get("Content-Type"), gateway)
		if rewriteErr != nil {
			http.Error(w, "Private media manifest references an unavailable server.", http.StatusBadGateway)
			return
		}
		w.Header().Del("Content-Encoding")
		w.Header().Set("Content-Type", gatewayManifestContentType(u.Path, response.Header.Get("Content-Type")))
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Content-Length", strconv.Itoa(len(rewritten)))
		w.WriteHeader(response.StatusCode)
		// codeql[go/reflected-xss]: DASH is XML-decoded and re-encoded, HLS
		// references are constrained to the configured origin, and the response
		// is served with a fixed media type, nosniff, and a sandbox CSP above.
		_, _ = w.Write(rewritten)
		return
	}
	w.WriteHeader(response.StatusCode)
	if r.Method != http.MethodHead {
		_, _ = io.Copy(w, response.Body)
	}
}

func blockedProxyHeader(name string) bool {
	switch strings.ToLower(name) {
	case "host", "connection", "proxy-connection", "proxy-authorization", "proxy-authenticate", "keep-alive", "te", "trailer", "transfer-encoding", "upgrade", "origin", "cookie", "x-pleazyng-gateway":
		return true
	default:
		return false
	}
}
