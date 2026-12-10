package main

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

type lifetimeSecurityTest struct {
	t       *testing.T
	a       *lifetimeAccounts
	mux     *http.ServeMux
	now     time.Time
	advance bool
}

func newLifetimeSecurityTest(t *testing.T) *lifetimeSecurityTest {
	t.Helper()
	a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "accounts.db"), newClientIPResolver(nil), nil, []string{"play"}, "")
	if err != nil {
		t.Fatal(err)
	}
	f := &lifetimeSecurityTest{t: t, a: a, mux: http.NewServeMux(), now: time.Date(2026, 12, 1, 0, 0, 0, 0, time.UTC), advance: true}
	a.now = func() time.Time { return f.now }
	a.register(f.mux)
	t.Cleanup(func() { _ = a.db.Close() })
	return f
}

func (f *lifetimeSecurityTest) request(operation, token string, payload any, status int) map[string]string {
	f.t.Helper()
	if f.advance {
		f.now = f.now.Add(time.Minute)
	}
	raw, err := json.Marshal(payload)
	if err != nil {
		f.t.Fatal(err)
	}
	r := httptest.NewRequest(http.MethodPost, lifetimeAccountsPath+operation, bytes.NewReader(raw))
	r.Header.Set("Content-Type", "application/json")
	if token != "" {
		r.Header.Set("Authorization", "Bearer "+token)
	}
	w := httptest.NewRecorder()
	f.mux.ServeHTTP(w, r)
	if w.Code != status {
		f.t.Fatalf("%s: want %d got %d %s", operation, status, w.Code, w.Body.String())
	}
	var result map[string]string
	if status == http.StatusOK {
		if err := json.Unmarshal(w.Body.Bytes(), &result); err != nil {
			f.t.Fatal(err)
		}
	}
	return result
}

func (f *lifetimeSecurityTest) account(handle string) lifetimeAccount {
	f.t.Helper()
	var account lifetimeAccount
	if err := f.a.db.View(func(tx *bolt.Tx) error {
		var err error
		account, err = lifetimeLoad(tx, handle)
		return err
	}); err != nil {
		f.t.Fatal(err)
	}
	return account
}

func (f *lifetimeSecurityTest) session(token string, valid bool) {
	f.t.Helper()
	r := httptest.NewRequest(http.MethodGet, lifetimeAccountsPath+"state?store=play", nil)
	r.Header.Set("Authorization", "Bearer "+token)
	_, _, err := f.a.session(r)
	if (err == nil) != valid {
		f.t.Fatalf("session validity: want %v got %v", valid, err)
	}
}

func TestLifetimeAccountRecoveryAndPasswordLifecycle(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	const handle = "alice.tv"
	const originalPassword = "original long passphrase"
	const replacementPassword = "replacement long passphrase"
	const changedPassword = "changed long passphrase"
	credentials := lifetimeCredentials{Handle: handle, Password: originalPassword}
	created := f.request("register", "", credentials, 200)
	code := created["recoveryCode"]
	account := f.account(handle)
	if !strings.HasPrefix(code, "plr1-") || len(code) != 69 || len(account.RecoveryDigest) != sha256.Size {
		t.Fatal("registration did not create a full-entropy recovery code")
	}
	// No plaintext recovery credential belongs in the persisted account.
	encoded, _ := json.Marshal(account)
	if bytes.Contains(encoded, []byte(code)) || bytes.Contains(encoded, []byte(originalPassword)) {
		t.Fatal("account persisted a plaintext credential")
	}
	other := f.request("login", "", credentials, 200)
	f.request("recovery-code", other["token"], map[string]string{"password": "wrong long passphrase"}, 400)
	f.session(other["token"], true)
	rotated := f.request("recovery-code", created["token"], map[string]string{"password": originalPassword}, 200)["recoveryCode"]
	f.request("recover", "", map[string]string{"handle": handle, "recoveryCode": code, "password": replacementPassword}, 401)
	f.request("recover", "", map[string]string{"handle": "another.account", "recoveryCode": rotated, "password": replacementPassword}, 401)

	// Purchased claims, gifts and the account ID must survive all credential operations.
	if err := f.a.db.Update(func(tx *bolt.Tx) error {
		current, err := lifetimeLoad(tx, handle)
		if err != nil {
			return err
		}
		current.GiftCount, current.WebGiftCount = 2, 1
		current.Claims["play:existing-claim"] = lifetimeProof{Store: "play", Receipt: "existing-store-proof"}
		return lifetimeSave(tx, handle, current)
	}); err != nil {
		t.Fatal(err)
	}
	beforeRecovery := f.account(handle)
	recovered := f.request("recover", "", map[string]string{"handle": " Alice.TV ", "recoveryCode": rotated, "password": replacementPassword}, 200)
	f.session(created["token"], false)
	f.session(other["token"], false)
	f.session(recovered["token"], true)
	f.request("recover", "", map[string]string{"handle": handle, "recoveryCode": rotated, "password": originalPassword}, 401)
	f.request("login", "", credentials, 401)
	if recovered["accountId"] != created["accountId"] || recovered["recoveryCode"] == rotated {
		t.Fatal("recovery changed account identity or reused the consumed recovery code")
	}
	// Model a request that checked the old code before another recovery committed.
	w := httptest.NewRecorder()
	f.a.replaceCredentials(w, handle, "", beforeRecovery, originalPassword, true)
	if w.Code != 401 {
		t.Fatalf("concurrent recovery replay succeeded: %d", w.Code)
	}
	second := f.request("login", "", lifetimeCredentials{Handle: handle, Password: replacementPassword}, 200)
	f.request("password", recovered["token"], map[string]string{"currentPassword": "wrong long passphrase", "password": changedPassword}, 400)
	f.session(recovered["token"], true)
	changed := f.request("password", recovered["token"], map[string]string{"currentPassword": replacementPassword, "password": changedPassword}, 200)
	f.session(second["token"], false)
	f.session(recovered["token"], false)
	f.session(changed["token"], true)
	f.request("recover", "", map[string]string{"handle": handle, "recoveryCode": recovered["recoveryCode"], "password": originalPassword}, 401)
	f.request("login", "", lifetimeCredentials{Handle: handle, Password: replacementPassword}, 401)
	f.request("login", "", lifetimeCredentials{Handle: handle, Password: changedPassword}, 200)
	current := f.account(handle)
	if current.ID != beforeRecovery.ID || current.GiftCount != 2 || current.WebGiftCount != 1 || len(current.Claims) != 1 || current.AuthVersion != 2 {
		t.Fatal("credential changes altered ownership or did not advance the security generation")
	}
}

func TestLifetimeRevocationRejectsStaleLoginAndKeepsOnlyRequestedSession(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	credentials := lifetimeCredentials{Handle: "alice.tv", Password: "original long passphrase"}
	first := f.request("register", "", credentials, 200)
	second := f.request("login", "", credentials, 200)
	before := f.account(credentials.Handle)
	f.request("revoke-sessions", first["token"], map[string]any{"password": credentials.Password, "all": false}, 204)
	f.session(first["token"], true)
	f.session(second["token"], false)
	w := httptest.NewRecorder()
	f.a.issueSession(w, credentials.Handle, before, false, "")
	if w.Code != 401 {
		t.Fatalf("a login checked before revocation issued a new session: %d", w.Code)
	}
	current := f.account(credentials.Handle)
	if len(current.Sessions) != 1 {
		t.Fatalf("unexpected retained sessions: %d", len(current.Sessions))
	}
	f.request("revoke-sessions", first["token"], map[string]any{"password": credentials.Password, "all": true}, 204)
	f.session(first["token"], false)
	if err := f.a.db.View(func(tx *bolt.Tx) error {
		if tx.Bucket(lifetimeSessions).Stats().KeyN != 0 {
			t.Error("revocation left usable session index entries")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
	f.request("login", "", credentials, 200)
}

func TestLifetimeSecurityLegacyAccountAndRecoveryRateLimit(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	credentials := lifetimeCredentials{Handle: "legacy.tv", Password: "original long passphrase"}
	first := f.request("register", "", credentials, 200)
	if err := f.a.db.Update(func(tx *bolt.Tx) error {
		var legacy map[string]any
		if err := json.Unmarshal(tx.Bucket(lifetimeUsers).Get([]byte(credentials.Handle)), &legacy); err != nil {
			return err
		}
		delete(legacy, "RecoveryDigest")
		delete(legacy, "AuthVersion")
		data, err := json.Marshal(legacy)
		if err != nil {
			return err
		}
		return tx.Bucket(lifetimeUsers).Put([]byte(credentials.Handle), data)
	}); err != nil {
		t.Fatal(err)
	}
	f.request("login", "", credentials, 200)
	code := f.request("recovery-code", first["token"], map[string]string{"password": credentials.Password}, 200)["recoveryCode"]
	if code == "" {
		t.Fatal("legacy account could not enroll recovery")
	}
	f.now = f.now.Add(time.Minute)
	f.advance = false
	for i := 0; i < 10; i++ {
		f.request("recover", "", map[string]string{"handle": credentials.Handle, "recoveryCode": "bad-code", "password": credentials.Password}, 401)
	}
	f.request("recover", "", map[string]string{"handle": credentials.Handle, "recoveryCode": code, "password": credentials.Password}, 429)
}

func TestLifetimeConcurrentClaimsHaveOneOwner(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	first := f.request("register", "", lifetimeCredentials{Handle: "first.account", Password: "first long passphrase"}, 200)
	second := f.request("register", "", lifetimeCredentials{Handle: "second.account", Password: "second long passphrase"}, 200)
	f.a.verify = map[string]lifetimeVerifier{"play": func(_ context.Context, proof lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
		return lifetimeVerified{id: "same-purchase", owned: true, proof: proof}, nil
	}}
	var wg sync.WaitGroup
	results := make(chan int, 2)
	for _, token := range []string{first["token"], second["token"]} {
		wg.Go(func() {
			r := httptest.NewRequest(http.MethodPost, lifetimeAccountsPath+"claim", strings.NewReader(`{"store":"play","receipt":"same-purchase"}`))
			r.Header.Set("Content-Type", "application/json")
			r.Header.Set("Authorization", "Bearer "+token)
			w := httptest.NewRecorder()
			f.mux.ServeHTTP(w, r)
			results <- w.Code
		})
	}
	wg.Wait()
	close(results)
	counts := make(map[int]int)
	for status := range results {
		counts[status]++
	}
	if counts[204] != 1 || counts[409] != 1 {
		t.Fatalf("one purchase must have exactly one owner: %v", counts)
	}
}
