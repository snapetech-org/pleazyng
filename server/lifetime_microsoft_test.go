package main

import (
	"encoding/base64"
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"
)

func microsoftTestKey(t *testing.T, expiry time.Time, account string) string {
	t.Helper()
	payload, err := json.Marshal(map[string]any{"exp": expiry.Unix(), microsoftCollectionsUser: account})
	if err != nil {
		t.Fatal(err)
	}
	return "header." + base64.RawURLEncoding.EncodeToString(payload) + ".signature"
}

func TestMicrosoftDurablePurchaseAndRenewal(t *testing.T) {
	const account = "f8ba323c-854f-4ca6-81fc-841461b46e1b"
	const transaction = "4ba5960d-4ec6-4a81-ac20-aafce02ddf31"
	now := time.Date(2026, time.November, 30, 0, 0, 0, 0, time.UTC)
	key := microsoftTestKey(t, now.Add(24*time.Hour), account)
	freshKey := microsoftTestKey(t, now.Add(30*24*time.Hour), account)
	m := lifetimeMicrosoft{
		product: "9NBLGGH42CFD", sku: "0010", now: func() time.Time { return now },
		tokens: map[string]microsoftAccessToken{microsoftStoreResource: {"secret-store-token", now.Add(time.Hour)}},
	}
	owned := true
	m.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != "collections.mp.microsoft.com" {
			t.Fatalf("wrong Microsoft host: %s", r.URL.Host)
		}
		if r.URL.Path == "/v6.0/b2b/keys/renew" {
			var body map[string]string
			if json.NewDecoder(r.Body).Decode(&body) != nil || body["serviceTicket"] != "secret-store-token" || body["key"] != key {
				t.Fatal("incorrect renewal request")
			}
			return lifetimeTestResponse(`{"key":"`+freshKey+`"}`, 200)
		}
		if r.URL.Path != "/v6.0/collections/query" || r.Header.Get("Authorization") != "Bearer secret-store-token" {
			t.Fatal("incorrect query request")
		}
		if !owned {
			return lifetimeTestResponse(`{"items":[]}`, 200)
		}
		return lifetimeTestResponse(`{"items":[{"productId":"9NBLGGH42CFD","skuId":"0010","productType":"Durable",
			"status":"Active","ownershipType":"OwnedByBeneficiary","localTicketReference":"`+account+`",
			"transactionId":"`+transaction+`","startDate":"2026-11-01T00:00:00Z","endDate":"9999-12-31T00:00:00Z"}]}`, 200)
	})}
	proof := lifetimeProof{Store: "microsoft", Receipt: key}
	result, err := m.verify(t.Context(), proof, account, true)
	if err != nil || !result.owned || result.id != transaction || result.proof.Aux != transaction {
		t.Fatalf("valid proof rejected: %v", err)
	}
	if _, err := m.verify(t.Context(), proof, strings.Repeat("x", 36), true); err != errLifetimeProof {
		t.Fatalf("cross-account Microsoft proof accepted: %v", err)
	}
	fresh, err := m.renew(t.Context(), result.proof, account)
	if err != nil || fresh.Receipt != freshKey || fresh.Aux != transaction {
		t.Fatalf("renewal did not preserve transaction: %v", err)
	}
	owned = false
	if result, err := m.verify(t.Context(), fresh, account, false); err != errLifetimeProof || result.owned {
		t.Fatalf("removed license remained active")
	}
}
