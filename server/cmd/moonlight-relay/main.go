package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"html/template"
	"log"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"path"
	"regexp"
	"strings"
	"time"
)

const playerCookie = "mw_player"

var (
	playerPath   = regexp.MustCompile(`^/p/[A-Za-z0-9_-]{43}$`)
	playerToken  = regexp.MustCompile(`^[A-Za-z0-9_-]{43}$`)
	playerSocket = regexp.MustCompile(`^/ws[2-5](/stream)?$`)
	clientAsset  = regexp.MustCompile(`^/(assets|css|js)/[A-Za-z0-9_./-]+$`)
	entry        = template.Must(template.New("entry").Parse(`<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Pleazyng Game Streaming</title>
<h1>Pleazyng Game Streaming</h1>
<form action="/join" method="post">
<label>MoonlightWeb player invitation code <input name="code" required minlength="43" maxlength="43" pattern="[A-Za-z0-9_-]{43}" spellcheck="false" autocomplete="off"></label>
<button>Play</button></form></html>`))
)

func origin(value string, loopbackHTTP bool) (*url.URL, error) {
	u, err := url.Parse(value)
	if err != nil || u.Hostname() == "" || u.User != nil || u.RawQuery != "" || u.ForceQuery ||
		u.Fragment != "" || (u.Path != "" && u.Path != "/") {
		return nil, fmt.Errorf("enter an origin with no credentials, path, query or fragment")
	}
	ip := net.ParseIP(u.Hostname())
	if u.Scheme != "https" && !(loopbackHTTP && u.Scheme == "http" && ip != nil && ip.IsLoopback()) {
		return nil, fmt.Errorf("HTTPS or a loopback HTTP upstream is required")
	}
	u.Path = ""
	return u, nil
}

func permitted(method, p string) bool {
	if p != path.Clean(p) || strings.Contains(p, "\\") {
		return false
	}
	switch method {
	case http.MethodGet:
		switch p {
		case "/p", "/manifest.webmanifest", "/api/health",
			"/api/share/player/info", "/api/share/player/presence", "/api/share/player/stream-state":
			return true
		}
		return playerPath.MatchString(p) || playerSocket.MatchString(p) || clientAsset.MatchString(p)
	case http.MethodPost:
		switch p {
		case "/api/share/player/pin", "/api/share/player/join", "/api/share/player/leave":
			return true
		}
	}
	return false
}

func relay(public, upstream *url.URL, transport http.RoundTripper) http.Handler {
	proxy := &httputil.ReverseProxy{
		Transport:     transport,
		FlushInterval: -1,
		Rewrite: func(request *httputil.ProxyRequest) {
			request.SetURL(upstream)
			// The verified browser host is also the backend's HTTP authority.
			// MoonlightWeb uses it to build CSP and the guest websocket URLs.
			request.Out.Host = public.Host
			request.Out.Header.Set("X-Forwarded-Host", public.Host)
			request.Out.Header.Set("X-Forwarded-Proto", "https")
			request.Out.Header.Del("Authorization")
			request.Out.Header.Del("Referer")
			request.Out.Header.Del("X-Real-IP")
			request.Out.Header.Del("X-Forwarded-Server")
			request.Out.Header.Del("X-Forwarded-Ssl")
			request.Out.Header.Del("Cookie")
			if cookie, err := request.In.Cookie(playerCookie); err == nil {
				request.Out.AddCookie(cookie)
			}
		},
		ModifyResponse: func(response *http.Response) error {
			cookies := response.Cookies()
			response.Header.Del("Set-Cookie")
			for _, cookie := range cookies {
				if cookie.Name == playerCookie {
					cookie.Domain = ""
					cookie.Path = "/"
					cookie.Secure = true
					cookie.HttpOnly = true
					cookie.SameSite = http.SameSiteStrictMode
					response.Header.Add("Set-Cookie", cookie.String())
				}
			}
			response.Header.Del("Alt-Svc")
			response.Header.Set("Cache-Control", "no-store")
			if location := response.Header.Get("Location"); location != "" {
				next, err := url.Parse(location)
				if err != nil || next.User != nil || !permitted(http.MethodGet, next.Path) ||
					(next.Host != "" && next.Host != upstream.Host && next.Host != public.Host) ||
					(next.Scheme != "" && next.Scheme != upstream.Scheme && next.Scheme != public.Scheme) {
					return fmt.Errorf("upstream sent an unexpected redirect")
				}
				next.Scheme, next.Host = "", ""
				response.Header.Set("Location", next.String())
			}
			return nil
		},
		ErrorHandler: func(w http.ResponseWriter, _ *http.Request, _ error) {
			http.Error(w, "MoonlightWeb host unavailable", http.StatusBadGateway)
		},
	}
	sockets := make(chan struct{}, 12)
	requests := make(chan struct{}, 32)
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Permissions-Policy", "camera=(), microphone=(), geolocation=()")
		w.Header().Set("Cache-Control", "no-store")
		if !strings.EqualFold(r.Host, public.Host) {
			http.Error(w, "Unrecognized relay hostname", http.StatusMisdirectedRequest)
			return
		}
		source := r.Header.Get("Origin")
		if (source != "" && source != public.String()) ||
			(r.Method == http.MethodPost && source != public.String()) ||
			r.Header.Get("Sec-Fetch-Site") == "cross-site" && r.Method != http.MethodGet {
			http.Error(w, "Origin rejected", http.StatusForbidden)
			return
		}
		if r.URL.RawPath != "" || strings.Contains(r.URL.EscapedPath(), "%") {
			http.NotFound(w, r)
			return
		}
		switch {
		case r.Method == http.MethodGet && r.URL.Path == "/":
			w.Header().Set("Content-Type", "text/html; charset=utf-8")
			w.Header().Set("Content-Security-Policy", "default-src 'none'; form-action 'self'; frame-ancestors 'none'")
			_ = entry.Execute(w, nil)
			return
		case r.Method == http.MethodPost && r.URL.Path == "/join":
			r.Body = http.MaxBytesReader(w, r.Body, 2048)
			if err := r.ParseForm(); err != nil || !playerToken.MatchString(r.PostForm.Get("code")) {
				http.Error(w, "Invalid player invitation code", http.StatusBadRequest)
				return
			}
			http.Redirect(w, r, "/p/"+r.PostForm.Get("code"), http.StatusSeeOther)
			return
		}
		if !permitted(r.Method, r.URL.Path) {
			http.NotFound(w, r)
			return
		}
		upgrade := strings.EqualFold(r.Header.Get("Upgrade"), "websocket")
		if playerSocket.MatchString(r.URL.Path) != upgrade {
			http.Error(w, "Invalid upgrade request", http.StatusBadRequest)
			return
		}
		limit := requests
		if upgrade {
			if _, err := r.Cookie(playerCookie); source != public.String() || err != nil {
				http.Error(w, "Player session required", http.StatusForbidden)
				return
			}
			limit = sockets
		}
		select {
		case limit <- struct{}{}:
			defer func() { <-limit }()
		default:
			http.Error(w, "Relay is busy", http.StatusServiceUnavailable)
			return
		}
		if !upgrade {
			ctx, cancel := context.WithTimeout(r.Context(), 35*time.Second)
			defer cancel()
			r = r.WithContext(ctx)
		}
		if r.Method == http.MethodPost {
			const bodyLimit = 16 * 1024
			if r.ContentLength > bodyLimit {
				http.Error(w, "Request body too large", http.StatusRequestEntityTooLarge)
				return
			}
			r.Body = http.MaxBytesReader(w, r.Body, bodyLimit)
		}
		proxy.ServeHTTP(w, r)
	})
}

func run() error {
	public, err := origin(os.Getenv("MOONLIGHT_RELAY_PUBLIC_ORIGIN"), false)
	if err != nil {
		return fmt.Errorf("MOONLIGHT_RELAY_PUBLIC_ORIGIN: %w", err)
	}
	upstream, err := origin(os.Getenv("MOONLIGHT_RELAY_UPSTREAM"), true)
	if err != nil {
		return fmt.Errorf("MOONLIGHT_RELAY_UPSTREAM: %w", err)
	}
	listen := os.Getenv("MOONLIGHT_RELAY_LISTEN")
	if listen == "" {
		listen = "127.0.0.1:8098"
	}
	host, _, err := net.SplitHostPort(listen)
	if err != nil || !net.ParseIP(host).IsLoopback() {
		return fmt.Errorf("MOONLIGHT_RELAY_LISTEN must be a loopback address and port")
	}
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.Proxy = nil
	transport.ResponseHeaderTimeout = 30 * time.Second
	transport.TLSClientConfig = &tls.Config{MinVersion: tls.VersionTLS12}
	if filename := os.Getenv("MOONLIGHT_RELAY_UPSTREAM_CA"); filename != "" {
		ca, err := os.ReadFile(filename)
		if err != nil {
			return fmt.Errorf("load the configured upstream certificate: %w", err)
		}
		pool, err := x509.SystemCertPool()
		if err != nil {
			return fmt.Errorf("load system certificates: %w", err)
		}
		if !pool.AppendCertsFromPEM(ca) {
			return fmt.Errorf("configured upstream CA contains no PEM certificates")
		}
		transport.TLSClientConfig.RootCAs = pool
	}
	server := &http.Server{
		Addr: listen, Handler: relay(public, upstream, transport),
		ReadHeaderTimeout: 5 * time.Second, ReadTimeout: 12 * time.Second, IdleTimeout: 45 * time.Second,
		MaxHeaderBytes: 16 * 1024,
	}
	return server.ListenAndServe()
}

func main() {
	if err := run(); err != nil {
		log.Fatal(err)
	}
}
