package main

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
)

func TestLifetimeAccountCrossStoreLifecycle(t *testing.T) {
	path := filepath.Join(t.TempDir(), "lifetime.db")
	const receipt = "accepted-store-proof"
	const admin = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	owned, outage := true, false
	verify := map[string]lifetimeVerifier{"play": func(_ context.Context, p lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
		if outage {
			return lifetimeVerified{}, errLifetimeProvider
		}
		if p.Receipt != receipt {
			return lifetimeVerified{}, errLifetimeProof
		}
		return lifetimeVerified{id: receipt, owned: owned, proof: p}, nil
	}}
	open := func() (*lifetimeAccounts, *http.ServeMux) {
		a, err := openLifetimeAccounts(path, newClientIPResolver(nil), verify, []string{"play", "apple"}, admin)
		if err != nil {
			t.Fatal(err)
		}
		mux := http.NewServeMux()
		a.register(mux)
		mux.HandleFunc("POST "+lifetimeAccountsPath+"gift", a.gift)
		return a, mux
	}
	a, mux := open()
	t.Cleanup(func() { _ = a.db.Close() })
	do := func(method, operation, token string, payload any, want int) *httptest.ResponseRecorder {
		t.Helper()
		raw, err := json.Marshal(payload)
		if err != nil {
			t.Fatal(err)
		}
		req := httptest.NewRequest(method, lifetimeAccountsPath+operation, bytes.NewReader(raw))
		req.Header.Set("Content-Type", "application/json")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		w := httptest.NewRecorder()
		mux.ServeHTTP(w, req)
		if w.Code != want {
			t.Fatalf("%s %s: want %d got %d %s", method, operation, want, w.Code, w.Body.String())
		}
		return w
	}
	decode := func(w *httptest.ResponseRecorder) map[string]string {
		t.Helper()
		var got map[string]string
		if err := json.Unmarshal(w.Body.Bytes(), &got); err != nil {
			t.Fatal(err)
		}
		return got
	}
	aliceCreds := lifetimeCredentials{Handle: "Alice.TV", Password: "a long secret passphrase"}
	alice := decode(do("POST", "register", "", aliceCreds, 200))
	bob := decode(do("POST", "register", "", lifetimeCredentials{Handle: "bob.tv", Password: "another long passphrase"}, 200))
	if alice["handle"] != "alice.tv" || len(alice["accountId"]) != 36 || len(alice["token"]) != 64 {
		t.Fatalf("bad session metadata")
	}
	do("POST", "login", "", lifetimeCredentials{Handle: "alice.tv", Password: "incorrect passphrase"}, 401)
	tv := decode(do("POST", "login", "", aliceCreds, 200))
	storeOwned := func(store, token string, want bool) {
		t.Helper()
		state := do("GET", "state?store="+store, token, nil, 200)
		var got map[string]bool
		if err := json.Unmarshal(state.Body.Bytes(), &got); err != nil || got["owned"] != want {
			t.Fatalf("want owned=%v: %q %v", want, state.Body.String(), err)
		}
	}
	proof := lifetimeProof{Store: "play", Receipt: receipt}
	do("POST", "claim", alice["token"], lifetimeProof{Store: "play", Receipt: "forged"}, 422)
	do("POST", "claim", alice["token"], proof, 204)
	do("POST", "claim", alice["token"], proof, 204)
	do("POST", "claim", bob["token"], proof, 409)
	storeOwned("apple", tv["token"], true)
	do("GET", "state?store=roku", tv["token"], nil, 404)

	// An outage is distinguishable from a verified refund.
	outage = true
	do("GET", "state?store=apple", tv["token"], nil, 503)
	outage, owned = false, false
	storeOwned("apple", tv["token"], false)

	gift := map[string]any{"accountId": alice["accountId"], "order": "approved-seat-001"}
	do("POST", "gift", alice["token"], gift, 401)
	do("POST", "gift", admin, gift, 204)
	do("POST", "gift", admin, gift, 204)
	storeOwned("apple", tv["token"], true)
	gift["revoke"] = true
	do("POST", "gift", admin, gift, 204)
	do("POST", "gift", admin, gift, 204)
	storeOwned("apple", tv["token"], false)

	if err := a.db.Close(); err != nil {
		t.Fatal(err)
	}
	a, mux = open()
	owned = true
	storeOwned("apple", tv["token"], true)
	do("POST", "logout", tv["token"], nil, 204)
	do("GET", "state?store=apple", tv["token"], nil, 401)
	do("POST", "delete", alice["token"], nil, 204)
	do("GET", "state?store=play", alice["token"], nil, 401)
	do("POST", "claim", bob["token"], proof, 204)
	storeOwned("apple", bob["token"], true)
}

func TestLifetimeCapabilitiesRequireConfiguredStore(t *testing.T) {
	a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "account.db"), newClientIPResolver(nil), nil, []string{"microsoft"}, "")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = a.db.Close() })
	mux := http.NewServeMux()
	a.register(mux)
	for _, test := range []struct {
		store, result string
	}{
		{"microsoft", `{"accountSecurity":true,"available":true,"durableOffline":true,"import":false}`},
		{"roku", `{"accountSecurity":false,"available":false,"durableOffline":false,"import":false}`},
	} {
		w := httptest.NewRecorder()
		mux.ServeHTTP(w, httptest.NewRequest(http.MethodGet, lifetimeAccountsPath+"capabilities?store="+test.store, nil))
		if w.Code != 200 || strings.TrimSpace(w.Body.String()) != test.result {
			t.Fatalf("unexpected %s capability: %d %s", test.store, w.Code, w.Body.String())
		}
	}
}
