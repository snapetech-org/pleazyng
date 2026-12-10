package main

import (
	"bytes"
	"context"
	"crypto/ed25519"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

func TestLifetimeOfflineGrantRequiresAuthenticatedVerifiedOwnership(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	session := f.request("register", "", lifetimeCredentials{Handle: "alice.tv", Password: "a long secret passphrase"}, 200)
	const device = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
	owned, unavailable := true, false
	f.a.verify = map[string]lifetimeVerifier{"play": func(_ context.Context, proof lifetimeProof, _ string, _ bool) (lifetimeVerified, error) {
		if unavailable {
			return lifetimeVerified{}, errLifetimeProvider
		}
		return lifetimeVerified{id: "verified-purchase", owned: owned, proof: proof}, nil
	}}
	f.request("claim", session["token"], lifetimeProof{Store: "play", Receipt: "verified-purchase"}, 204)
	state := func(query, token string, status int) (*httptest.ResponseRecorder, lifetimeOfflinePayload) {
		t.Helper()
		f.now = f.now.Add(time.Minute)
		r := httptest.NewRequest(http.MethodGet, lifetimeAccountsPath+"state?store=play"+query, nil)
		if token != "" {
			r.Header.Set("Authorization", "Bearer "+token)
		}
		w := httptest.NewRecorder()
		f.mux.ServeHTTP(w, r)
		if w.Code != status {
			t.Fatalf("state: want %d got %d %s", status, w.Code, w.Body.String())
		}
		var payload lifetimeOfflinePayload
		if status != 200 {
			if strings.Contains(w.Body.String(), "signature") {
				t.Fatal("failed verification issued an offline signature")
			}
			return w, payload
		}
		var response struct {
			Owned bool                 `json:"owned"`
			Grant lifetimeOfflineGrant `json:"grant"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &response); err != nil {
			t.Fatal(err)
		}
		message, err := base64.RawURLEncoding.DecodeString(response.Grant.Payload)
		if err != nil {
			t.Fatal(err)
		}
		signature, err := base64.RawURLEncoding.DecodeString(response.Grant.Signature)
		if err != nil {
			t.Fatal(err)
		}
		key, err := base64.RawURLEncoding.DecodeString(response.Grant.PublicKey)
		if err != nil {
			t.Fatal(err)
		}
		if response.Grant.Algorithm != "Ed25519" || !bytes.Equal(key, f.a.offlineKey.Public().(ed25519.PublicKey)) ||
			!ed25519.Verify(key, message, signature) {
			t.Fatal("offline grant has an invalid signature or public key")
		}
		if err := json.Unmarshal(message, &payload); err != nil {
			t.Fatal(err)
		}
		if payload.Version != 1 || payload.Audience != "pleazyng.account.v1" || payload.AccountID != session["accountId"] ||
			payload.Store != "play" || payload.Device != device || payload.IssuedAt != f.now.Unix() || payload.Owned != response.Owned {
			t.Fatalf("offline grant binding differs from verified state: %#v", payload)
		}
		return w, payload
	}
	query := "&offline=1&device=" + device
	state(query, "", 401)
	state("&offline=1&device=invalid", session["token"], 400)
	_, grant := state(query, session["token"], 200)
	if !grant.Owned {
		t.Fatal("verified purchase was not granted")
	}
	unavailable = true
	state(query, session["token"], 503)
	unavailable, owned = false, false
	_, grant = state(query, session["token"], 200)
	if grant.Owned {
		t.Fatal("verified refund was not represented by a signed negative state")
	}
	f.request("logout", session["token"], nil, 204)
	state(query, session["token"], 401)
}

func TestLifetimeOfflineSigningKeySurvivesRestartAndRejectsCorruption(t *testing.T) {
	path := filepath.Join(t.TempDir(), "accounts.db")
	open := func() (*lifetimeAccounts, error) {
		return openLifetimeAccounts(path, newClientIPResolver(nil), nil, []string{"play"}, "")
	}
	a, err := open()
	if err != nil {
		t.Fatal(err)
	}
	key := bytes.Clone(a.offlineKey)
	if err := a.db.Close(); err != nil {
		t.Fatal(err)
	}
	a, err = open()
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(key, a.offlineKey) {
		t.Fatal("restart changed the offline signer")
	}
	if err := a.db.Update(func(tx *bolt.Tx) error {
		return tx.Bucket(lifetimeMetadata).Put(lifetimeOfflineSeed, []byte("corrupt"))
	}); err != nil {
		t.Fatal(err)
	}
	if err := a.db.Close(); err != nil {
		t.Fatal(err)
	}
	if a, err := open(); err == nil {
		_ = a.db.Close()
		t.Fatal("corrupt signing state was silently replaced")
	}
}

func TestLifetimeStateDoesNotRevokeWhileAnotherDeviceLinksPurchase(t *testing.T) {
	f := newLifetimeSecurityTest(t)
	session := f.request("register", "", lifetimeCredentials{Handle: "alice.tv", Password: "a long secret passphrase"}, 200)
	f.a.verify = map[string]lifetimeVerifier{"play": func(_ context.Context, proof lifetimeProof, _ string, claim bool) (lifetimeVerified, error) {
		if !claim {
			// A simultaneous claim commits after this request read its snapshot.
			err := f.a.db.Update(func(tx *bolt.Tx) error {
				current, err := lifetimeLoad(tx, "alice.tv")
				if err != nil {
					return err
				}
				current.Claims["play:other"] = lifetimeProof{Store: "play", Receipt: "another-purchase"}
				return lifetimeSave(tx, "alice.tv", current)
			})
			if err != nil {
				t.Fatal(err)
			}
		}
		return lifetimeVerified{id: "old-purchase", owned: claim, proof: proof}, nil
	}}
	f.request("claim", session["token"], lifetimeProof{Store: "play", Receipt: "old-purchase"}, 204)
	r := httptest.NewRequest(http.MethodGet, lifetimeAccountsPath+"state?store=play", nil)
	r.Header.Set("Authorization", "Bearer "+session["token"])
	w := httptest.NewRecorder()
	f.mux.ServeHTTP(w, r)
	if w.Code != 503 {
		t.Fatalf("a stale claim snapshot produced an ownership decision: %d %s", w.Code, w.Body.String())
	}
}
