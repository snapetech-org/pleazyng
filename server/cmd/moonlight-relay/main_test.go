package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/gorilla/websocket"
)

const token = "0123456789_0123456789_0123456789_0123456789"

func parsed(t *testing.T, text string) *url.URL {
	t.Helper()
	u, err := url.Parse(text)
	if err != nil {
		t.Fatal(err)
	}
	return u
}

func TestReceiverBoundaries(t *testing.T) {
	seen := make(chan *http.Request, 16)
	upstream := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		seen <- r.Clone(r.Context())
		if r.URL.Path == "/api/share/player/pin" {
			http.SetCookie(w, &http.Cookie{Name: "mw_session", Value: "admin"})
			http.SetCookie(w, &http.Cookie{Name: playerCookie, Value: "seat", Domain: "upstream.tld"})
		}
		_, _ = io.WriteString(w, "guest response")
	}))
	defer upstream.Close()
	handler := relay(parsed(t, "https://play.example"), parsed(t, upstream.URL), upstream.Client().Transport)
	request := func(method, target, source string, status int) *httptest.ResponseRecorder {
		t.Helper()
		r := httptest.NewRequest(method, target, strings.NewReader("code="+token))
		r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
		r.Header.Set("Origin", source)
		r.Header.Set("Cookie", "mw_session=admin; mw_player=seat")
		r.Header.Set("Authorization", "Bearer private")
		r.Header.Set("X-Forwarded-Host", "untrusted.example")
		rec := httptest.NewRecorder()
		handler.ServeHTTP(rec, r)
		if rec.Code != status {
			t.Fatalf("%s: got status %d, want %d", r.URL.Path, rec.Code, status)
		}
		return rec
	}

	request(http.MethodGet, "https://wrong.example/p/"+token, "", http.StatusMisdirectedRequest)
	request(http.MethodGet, "https://play.example/api/auth/status", "", http.StatusNotFound)
	request(http.MethodPost, "https://play.example/api/admin/token", "https://play.example", http.StatusNotFound)
	request(http.MethodGet, "https://play.example/js/%2e%2e/api/auth/status", "", http.StatusNotFound)
	request(http.MethodGet, "https://play.example/js/../api/auth/status", "", http.StatusNotFound)
	request(http.MethodGet, "https://play.example/ws2/stream", "", http.StatusBadRequest)
	request(http.MethodPost, "https://play.example/api/share/player/pin", "https://other.example", http.StatusForbidden)
	request(http.MethodPost, "https://play.example/api/share/player/pin", "", http.StatusForbidden)
	if len(seen) != 0 {
		t.Fatal("denied traffic reached the upstream")
	}
	request(http.MethodGet, "https://play.example/", "", http.StatusOK)
	open := request(http.MethodPost, "https://play.example/join", "https://play.example", http.StatusSeeOther)
	if open.Header().Get("Location") != "/p/"+token || len(seen) != 0 {
		t.Fatal("invite entry did not stay on the receiver origin")
	}

	response := request(http.MethodPost, "https://play.example/api/share/player/pin", "https://play.example", http.StatusOK)
	up := <-seen
	if up.Header.Get("Authorization") != "" || up.Header.Get("Origin") != "https://play.example" || up.Host != "play.example" ||
		up.Header.Get("Cookie") != "mw_player=seat" || up.Header.Get("X-Forwarded-Host") != "play.example" {
		t.Fatal("unexpected upstream authentication or origin headers")
	}
	cookies := response.Result().Cookies()
	if len(cookies) != 1 || cookies[0].Name != playerCookie || cookies[0].Domain != "" ||
		!cookies[0].HttpOnly || !cookies[0].Secure || cookies[0].SameSite != http.SameSiteStrictMode {
		t.Fatal("relay did not preserve only the scoped, secure player cookie")
	}
}

func TestMediaWebSocket(t *testing.T) {
	payload := []byte{0, 3, 0, 255}
	upgrader := websocket.Upgrader{CheckOrigin: func(r *http.Request) bool {
		return r.Header.Get("Origin") == "https://"+r.Host
	}}
	backend := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		cookie, err := r.Cookie(playerCookie)
		if r.URL.Path != "/ws2/stream" || err != nil || cookie.Value != "seat" {
			http.Error(w, "session required", http.StatusForbidden)
			return
		}
		conn, err := upgrader.Upgrade(w, r, nil)
		if err != nil {
			return
		}
		defer conn.Close()
		message, bytes, err := conn.ReadMessage()
		if err == nil {
			_ = conn.WriteMessage(message, bytes)
		}
	}))
	defer backend.Close()

	public := parsed(t, "https://play.example")
	frontend := httptest.NewServer(relay(public, parsed(t, backend.URL), backend.Client().Transport))
	defer frontend.Close()
	target := "ws" + strings.TrimPrefix(frontend.URL, "http") + "/ws2/stream"
	headers := http.Header{"Host": {public.Host}, "Origin": {public.String()}}
	if c, status, err := websocket.DefaultDialer.Dial(target, headers); err == nil || status == nil || status.StatusCode != http.StatusForbidden {
		if c != nil {
			c.Close()
		}
		t.Fatal("an unauthenticated media socket was accepted")
	}
	headers.Set("Cookie", "mw_player=seat")
	c, _, err := websocket.DefaultDialer.Dial(target, headers)
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	if err := c.WriteMessage(websocket.BinaryMessage, payload); err != nil {
		t.Fatal(err)
	}
	message, response, err := c.ReadMessage()
	if err != nil || message != websocket.BinaryMessage || string(payload) != string(response) {
		t.Fatal("the binary media frame did not traverse the relay", err)
	}
}

func TestOriginsRequireTLSExceptLocalUpstream(t *testing.T) {
	for _, originText := range []string{"http://lan.example", "https://user@lan.example",
		"https://lan.example/settings", "https://lan.example/?token=private"} {
		if _, err := origin(originText, true); err == nil {
			t.Fatalf("accepted invalid origin %q", originText)
		}
	}
	if _, err := origin("http://127.0.0.1:8080", true); err != nil {
		t.Fatal(err)
	}
	if _, err := origin("http://127.0.0.1:8080", false); err == nil {
		t.Fatal("public origin must use TLS")
	}
}
