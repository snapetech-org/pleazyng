package main

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

func TestRokuGiftSignedSaleRecoveryAndRefund(t *testing.T) {
	a, g := newAdditionalGiftFixture(t, "roku")
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	order := webGiftOrder{ID: lifetimeID(), Store: "roku", Email: "gift@example.net", Nonce: lifetimeID(), Live: true, Created: a.now()}
	if err = a.db.Update(func(tx *bolt.Tx) error { return saveNativeGift(tx, order, a.now().Add(time.Hour)) }); err != nil {
		t.Fatal(err)
	}
	const sku, channel, receipt, refund = "pleazyng_lifetime_gift", "97101", "valid-roku-receipt", "valid-roku-refund"
	modeMarker := ""
	p := &rokuGiftProvider{
		apiKey: "test-fixture-key", channel: channel, sku: sku,
		keys: map[bool]rokuGiftKeys{true: {values: map[string]*rsa.PublicKey{"ROKU-PARTNER-TEST": &key.PublicKey}, next: a.now().Add(time.Hour)}},
	}
	p.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		var body string
		switch {
		case strings.HasSuffix(r.URL.Path, "/validate-transaction/test-fixture-key/"+receipt):
			body = fmt.Sprintf(`{"status":0,"transactionId":%q,"channelId":%s,"productId":%q,"partnerReferenceId":%q,"quantity":1,"currency":"usd","amount":2.9900,"cancelled":false,"purchaseStatus":"Active","isEntitled":false%s}`,
				receipt, channel, sku, order.ID, modeMarker)
		case strings.HasSuffix(r.URL.Path, "/validate-refund/test-fixture-key/"+refund):
			body = fmt.Sprintf(`{"status":0,"transactionId":%q,"OriginalTransactionId":%q,"productId":%q,"amount":-2.99}`, refund, receipt, sku)
		default:
			t.Fatal("unexpected Roku verification endpoint")
		}
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(body))}, nil
	})}
	g.native["roku"] = p
	if _, err := p.giftPayment(t.Context(), receipt, true); err != errLifetimeProof {
		t.Fatal("a direct production proof without a mode marker was accepted")
	}
	modeMarker = `,"testTransaction":true`
	if _, err := p.verifyPayment(t.Context(), receipt, true, true); err != errLifetimeProof {
		t.Fatal("test purchase was accepted in production mode")
	}
	modeMarker = ""
	mux := http.NewServeMux()
	g.routes(mux)
	notify := func(kind, id, original, issuer string, want int) {
		t.Helper()
		event, _ := json.Marshal(rokuGiftPush{Kind: kind, ID: id, Original: original, Product: sku, Channel: channel})
		token, err := lifetimeJWT(map[string]string{"alg": "RS256", "kid": "ROKU-PARTNER-TEST", "jku": rokuGiftJWKS(true)},
			map[string]any{"iss": issuer, "exp": a.now().Add(time.Hour).Unix(), "nbf": a.now().Add(-time.Minute).Unix(),
				"x-Roku-message": base64.RawURLEncoding.EncodeToString(event), "x-Roku-message-encoding": "base64-utf8",
				"x-Roku-message-type": "roku.rpay.push"},
			func(hash []byte) ([]byte, error) { return rsa.SignPKCS1v15(rand.Reader, key, crypto.SHA256, hash) })
		if err != nil {
			t.Fatal(err)
		}
		extraGiftHTTP(t, mux, http.MethodPost, "/gift/webhook/roku", "", token, want)
	}
	notify("Sale", receipt, "", "invalid issuer", http.StatusUnprocessableEntity)
	var claim string
	g.send = func(_ context.Context, _, link, _ string) error {
		claim = strings.TrimPrefix(link, giftOrigin+"/gift/claim#")
		return nil
	}
	notify("Sale", receipt, "", rokuGiftIssuer, http.StatusOK)
	notify("Sale", receipt, "", rokuGiftIssuer, http.StatusOK)
	g.deliver(t.Context(), order.ID)
	if claim == "" {
		t.Fatal("signed Roku sale did not queue a claim")
	}
	if err = g.claim(httptest.NewRecorder(), claim, "roku-recipient", "a strong test passphrase", true); err != nil {
		t.Fatal(err)
	}
	notify("Refund", refund, receipt, rokuGiftIssuer, http.StatusOK)
	notify("Sale", receipt, "", rokuGiftIssuer, http.StatusOK)
	if err := a.db.View(func(tx *bolt.Tx) error {
		recipient, err := lifetimeLoad(tx, "roku-recipient")
		if err != nil || recipient.WebGiftCount != 0 {
			t.Fatal("refund failed or duplicate sale restored the gift")
		}
		return nil
	}); err != nil {
		t.Fatal(err)
	}
}
