package main

import (
	"bytes"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

type overdriveTestTransport func(*http.Request) (*http.Response, error)

func (f overdriveTestTransport) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func overdriveTestLibrary() overdriveLibrary {
	return overdriveLibrary{ID: "library-one", Name: "Library One", WebsiteID: "100300", ClientID: "partner-key", Secret: "partner-secret", Brand: "libby", Integration: true}
}

func overdriveTestRelay(t *testing.T) (*overdriveRelay, *http.ServeMux) {
	t.Helper()
	o, err := newOverdriveRelay("https://relay.example", []overdriveLibrary{overdriveTestLibrary()}, newClientIPResolver(nil))
	if err != nil {
		t.Fatal(err)
	}
	p := newOAuthProxy("https://relay.example", nil, newClientIPResolver(nil))
	p.overdrive = o
	mux := http.NewServeMux()
	registerOAuthRoutes(mux, p)
	return o, mux
}

func overdriveRequest(t *testing.T, mux *http.ServeMux, method, operation, token string, body any, status int) map[string]any {
	t.Helper()
	raw, _ := json.Marshal(body)
	r := httptest.NewRequest(method, overdrivePath+operation, bytes.NewReader(raw))
	r.Header.Set("Content-Type", "application/json")
	if token != "" {
		r.Header.Set("Authorization", "Bearer "+token)
	}
	w := httptest.NewRecorder()
	mux.ServeHTTP(w, r)
	if w.Code != status {
		t.Fatalf("%s %s: wanted %d got %d %s", method, operation, status, w.Code, w.Body.String())
	}
	var result map[string]any
	if strings.HasPrefix(w.Header().Get("Content-Type"), "application/json") {
		if err := json.Unmarshal(w.Body.Bytes(), &result); err != nil {
			t.Fatal(err)
		}
	}
	if strings.Contains(w.Body.String(), "partner-secret") {
		t.Fatal("relay leaked its client secret")
	}
	return result
}

func TestOverdriveHostedAuthorizationUsesIndependentOneTimeCapabilities(t *testing.T) {
	o, mux := overdriveTestRelay(t)
	calls := 0
	o.client.Transport = overdriveTestTransport(func(r *http.Request) (*http.Response, error) {
		calls++
		id, secret, ok := r.BasicAuth()
		if !ok || id != "partner-key" || secret != "partner-secret" || r.URL.String() != overdriveTokenOrigin+"/patrontoken/code" || r.Method != "POST" {
			t.Fatal("token exchange did not use the fixed official endpoint and server-held credentials")
		}
		if err := r.ParseForm(); err != nil || r.Form.Get("grant_type") != "authorization_code" || len(r.Form.Get("code")) != 64 || r.Form.Get("client_secret") != "" {
			t.Fatal("invalid code exchange form")
		}
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(`{"access_token":"patron-token","refresh_token":"refresh-token","token_type":"Bearer","expires_in":3600,"scope":"LIB META SRCH AVAIL PATRONINT website:100300"}`)), Header: make(http.Header)}, nil
	})
	libraries := overdriveRequest(t, mux, "GET", "libraries", "", nil, 200)
	if len(libraries["libraries"].([]any)) != 1 {
		t.Fatal("configured library missing")
	}
	start := overdriveRequest(t, mux, "POST", "start", "", map[string]string{"library": "library-one"}, 200)
	provider, err := url.Parse(start["url"].(string))
	if err != nil || provider.Host != "oauth-patron.overdrive.com" || provider.Path != "/device/initiate" || provider.Query().Get("website_id") != "100300" {
		t.Fatal("incorrect hosted library sign-in URL")
	}
	callback, _ := url.Parse(provider.Query().Get("redirect_url"))
	poll, state := start["session"].(string), callback.Query().Get("state")
	if len(poll) != 64 || len(state) != 64 || poll == state {
		t.Fatal("browser and device capabilities are not independent")
	}
	overdriveRequest(t, mux, "GET", "result", state, nil, 410)
	overdriveRequest(t, mux, "GET", "result?session="+poll, "", nil, 403)
	code := strings.Repeat("a", 64)
	overdriveRequest(t, mux, "GET", "callback?state="+state+"&code="+code, "", nil, 200)
	overdriveRequest(t, mux, "GET", "callback?state="+state+"&code="+code, "", nil, 410)
	result := overdriveRequest(t, mux, "GET", "result", poll, nil, 200)
	if result["accessToken"] != "patron-token" || result["refreshToken"] != "refresh-token" || calls != 1 {
		t.Fatal("authorization did not deliver exactly one verified result")
	}
	overdriveRequest(t, mux, "GET", "result", poll, nil, 410)
	if len(o.browsers) != 0 || len(o.polls) != 0 {
		t.Fatal("delivered credentials remained in relay session state")
	}
}

func TestOverdriveRefreshDistinguishesRevocationFromProviderFailure(t *testing.T) {
	o, mux := overdriveTestRelay(t)
	status, response := 200, `{"access_token":"new-patron","refresh_token":"new-refresh","token_type":"bearer","expires_in":3600,"scope":"LIB SRCH PATRONINT websiteid:100300"}`
	o.client.Transport = overdriveTestTransport(func(r *http.Request) (*http.Response, error) {
		if r.URL.String() != overdriveTokenOrigin+"/patrontoken/refresh" {
			t.Fatal("refresh went to another origin")
		}
		if err := r.ParseForm(); err != nil || r.Form.Get("grant_type") != "refresh_token" || r.Form.Get("refresh_token") != "previous-refresh" {
			t.Fatal("invalid refresh form")
		}
		return &http.Response{StatusCode: status, Body: io.NopCloser(strings.NewReader(response)), Header: make(http.Header)}, nil
	})
	body := map[string]string{"library": "library-one", "refreshToken": "previous-refresh"}
	result := overdriveRequest(t, mux, "POST", "refresh", "", body, 200)
	if result["refreshToken"] != "new-refresh" {
		t.Fatal("rotated refresh credential missing")
	}
	status, response = 401, `{"error":"invalid_client"}`
	overdriveRequest(t, mux, "POST", "refresh", "", body, 503)
	status, response = 400, `{"error":"invalid_grant"}`
	overdriveRequest(t, mux, "POST", "refresh", "", body, 401)
	status, response = 200, `{"access_token":"new-patron","refresh_token":"new-refresh","token_type":"bearer","expires_in":3600,"scope":"website:another-library"}`
	overdriveRequest(t, mux, "POST", "refresh", "", body, 503)
	status, response = 302, ""
	overdriveRequest(t, mux, "POST", "refresh", "", body, 503)
}

func TestOverdriveCancelledExpiredAndCrossSiteAuthorizationCannotExchange(t *testing.T) {
	o, mux := overdriveTestRelay(t)
	o.client.Transport = overdriveTestTransport(func(*http.Request) (*http.Response, error) {
		t.Fatal("invalid authorization reached provider")
		return nil, nil
	})
	start := overdriveRequest(t, mux, "POST", "start", "", map[string]string{"library": "library-one"}, 200)
	provider, _ := url.Parse(start["url"].(string))
	callback, _ := url.Parse(provider.Query().Get("redirect_url"))
	overdriveRequest(t, mux, "POST", "cancel", start["session"].(string), nil, 204)
	overdriveRequest(t, mux, "GET", "callback?state="+callback.Query().Get("state")+"&code="+strings.Repeat("a", 64), "", nil, 410)
	overdriveRequest(t, mux, "GET", "result", start["session"].(string), nil, 410)
	start = overdriveRequest(t, mux, "POST", "start", "", map[string]string{"library": "library-one"}, 200)
	now := time.Now().Add(time.Hour)
	o.now = func() time.Time { return now }
	overdriveRequest(t, mux, "GET", "result", start["session"].(string), nil, 410)
	r := httptest.NewRequest("POST", overdrivePath+"start", strings.NewReader(`{"library":"library-one"}`))
	r.Header.Set("Origin", "https://foreign.example")
	w := httptest.NewRecorder()
	mux.ServeHTTP(w, r)
	if w.Code != 403 {
		t.Fatal("cross-site native API request was accepted")
	}
}

func TestOverdriveCredentialFileFailsClosed(t *testing.T) {
	path := filepath.Join(t.TempDir(), "libraries.json")
	raw, _ := json.Marshal([]overdriveLibrary{overdriveTestLibrary()})
	if err := os.WriteFile(path, raw, 0600); err != nil {
		t.Fatal(err)
	}
	t.Setenv("OVERDRIVE_LIBRARIES_FILE", path)
	if _, err := overdriveFromEnv("https://relay.example", newClientIPResolver(nil)); err != nil {
		t.Fatal(err)
	}
	if _, err := overdriveFromEnv("http://relay.example", newClientIPResolver(nil)); err == nil {
		t.Fatal("insecure callback origin accepted")
	}
	if err := os.Chmod(path, 0644); err != nil {
		t.Fatal(err)
	}
	if _, err := overdriveFromEnv("https://relay.example", newClientIPResolver(nil)); err == nil {
		t.Fatal("public-readable partner credentials accepted")
	}
}
