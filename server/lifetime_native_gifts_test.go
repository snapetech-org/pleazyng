package main

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"strings"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

type nativeGiftFixture struct {
	payment  nativeGiftPayment
	complete bool
	consumes int
}

func (p *nativeGiftFixture) giftPayment(_ context.Context, receipt string, _ bool) (nativeGiftPayment, error) {
	if p.payment.receipt != receipt {
		return nativeGiftPayment{}, errLifetimeProof
	}
	return p.payment, nil
}

func (p *nativeGiftFixture) completeGift(_ context.Context, _ string) error {
	p.consumes++
	if !p.complete {
		return errLifetimeProvider
	}
	p.payment.consumed = true
	return nil
}

func TestNativeGiftPendingConsumeRetryAndRefund(t *testing.T) {
	a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "accounts.db"), newClientIPResolver(nil), nil, []string{"play", "apple"}, "")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = a.db.Close() })
	now := time.Date(2026, 11, 30, 0, 0, 0, 0, time.UTC)
	a.now = func() time.Time { return now }
	g := newWebGiftService(a, make([]byte, 32), "", []string{"play", "apple"})
	play := &nativeGiftFixture{}
	g.native = map[string]nativeGiftProvider{"play": play}
	g.nativeSales = map[string]bool{"play": true}
	g.live = true
	a.webGifts = g
	mux := http.NewServeMux()
	a.register(mux)
	g.routes(mux)
	api := func(operation, token, body string, want int) *httptest.ResponseRecorder {
		t.Helper()
		r := httptest.NewRequest(http.MethodPost, lifetimeAccountsPath+operation, strings.NewReader(body))
		r.Header.Set("Content-Type", "application/json")
		r.Header.Set("Authorization", "Bearer "+token)
		result := httptest.NewRecorder()
		mux.ServeHTTP(result, r)
		if result.Code != want {
			t.Fatalf("%s got %d, want %d (%s)", operation, result.Code, want, result.Body.String())
		}
		return result
	}
	register := func(handle string) map[string]string {
		r := api("register", "", `{"handle":"`+handle+`","password":"a long secret passphrase"}`, 200)
		var response map[string]string
		if err := json.Unmarshal(r.Body.Bytes(), &response); err != nil {
			t.Fatal(err)
		}
		return response
	}
	buyer, stranger := register("buyer"), register("stranger")
	const email = "family@example.org"
	const valid = `{"email":"family@example.org","confirm":"family@example.org"}`
	api("gift-order?store=play", "", valid, 401)
	api("gift-order?store=apple", buyer["token"], valid, 404)
	api("gift-order?store=play", buyer["token"], `{"email":"family@example.org","confirm":"wrong@example.org"}`, 400)
	result := api("gift-order?store=play", buyer["token"], valid, 200)
	var reservation map[string]string
	if err := json.Unmarshal(result.Body.Bytes(), &reservation); err != nil {
		t.Fatal(err)
	}
	receipt := "fixture-token-from-play"
	payment := `{"receipt":"fixture-token-from-play"}`
	play.payment = nativeGiftPayment{order: reservation["order"], receipt: receipt, buyer: reservation["buyer"], pending: true}
	api("gift-purchase?store=play", stranger["token"], payment, 422)
	play.payment.buyer = lifetimeDigest(stranger["accountId"])
	api("gift-purchase?store=play", buyer["token"], payment, 422)
	play.payment.buyer = reservation["buyer"]
	pending := api("gift-purchase?store=play", buyer["token"], payment, 200)
	if !strings.Contains(pending.Body.String(), "pending") || play.consumes != 0 {
		t.Fatal("pending payment was not staged correctly")
	}
	delete(g.nativeSales, "play")
	api("gift-order?store=play", buyer["token"], valid, 404)
	var claim string
	g.send = func(_ context.Context, to, link, _ string) error {
		if to != email {
			t.Fatal("gift recipient changed")
		}
		claim = strings.TrimPrefix(link, giftOrigin+"/gift/claim#")
		return nil
	}
	play.payment.pending = false
	api("gift-purchase?store=play", buyer["token"], payment, 503)
	g.deliver(t.Context(), reservation["order"])
	if claim != "" || play.consumes != 1 {
		t.Fatal("gift mailed before a successful consume")
	}
	play.complete = true
	now = now.Add(2 * time.Minute)
	g.processNativeWork(t.Context())
	api("gift-purchase?store=play", buyer["token"], payment, 204)
	g.deliver(t.Context(), reservation["order"])
	if claim == "" || play.consumes != 2 {
		t.Fatal("background recovery did not fulfill exactly once")
	}
	if err := g.claim(httptest.NewRecorder(), claim, "recipient", "different long passphrase", true); err != nil {
		t.Fatal(err)
	}
	checkCount := func(want int) {
		t.Helper()
		if err := a.db.View(func(tx *bolt.Tx) error {
			user, err := lifetimeLoad(tx, "recipient")
			if err != nil {
				return err
			}
			if user.WebGiftCount != want {
				t.Fatalf("gift count %d, expected %d", user.WebGiftCount, want)
			}
			return nil
		}); err != nil {
			t.Fatal(err)
		}
	}
	checkCount(1)
	play.payment.revoked = true
	now = now.Add(7 * time.Hour)
	g.processNativeWork(t.Context())
	checkCount(0)
	refund := api("gift-purchase?store=play", buyer["token"], payment, 200)
	if !strings.Contains(refund.Body.String(), "revoked") {
		t.Fatal("refunded purchase reported as sent")
	}
	checkCount(0)
}

func TestNativeGiftUnstartedOrderExpires(t *testing.T) {
	a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "accounts.db"), newClientIPResolver(nil), nil, []string{"apple"}, "")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = a.db.Close() })
	a.now = func() time.Time { return time.Unix(1700000000, 0) }
	g := newWebGiftService(a, make([]byte, 32), "", []string{"apple"})
	g.native = map[string]nativeGiftProvider{"apple": &nativeGiftFixture{}}
	g.live = true
	order := webGiftOrder{ID: lifetimeID(), Store: "apple", Live: true}
	err = a.db.Update(func(tx *bolt.Tx) error {
		if err := tx.Bucket(nativeGiftPending).Put([]byte(order.ID), nil); err != nil {
			return err
		}
		return saveNativeGift(tx, order, a.now())
	})
	if err != nil {
		t.Fatal(err)
	}
	g.processNativeWork(t.Context())
	_ = a.db.View(func(tx *bolt.Tx) error {
		if _, err := readWebGift(tx, order.ID); err != errWebGiftUnavailable || tx.Bucket(nativeGiftWork).Stats().KeyN != 0 ||
			tx.Bucket(nativeGiftPending).Stats().KeyN != 0 {
			t.Fatal("expired order still occupies the pending queue")
		}
		return nil
	})
}

func TestNativePlayGiftProviderRequiresExactProductAndMode(t *testing.T) {
	const token = "gift-purchase-token"
	const order = "fa5ed9bb-84fb-4f2a-a321-4b657bf7d02e"
	sku, state, consumption := nativeGiftSKU, "PURCHASED", "CONSUMPTION_STATE_YET_TO_BE_CONSUMED"
	quantity, refundable := 1, 1
	testPurchase := ""
	play := &lifetimePlay{token: "access-token", expires: time.Now().Add(time.Hour)}
	play.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != "androidpublisher.googleapis.com" || r.Header.Get("Authorization") != "Bearer access-token" {
			t.Fatal("unexpected Play API request")
		}
		switch r.Method {
		case http.MethodGet:
			if !strings.HasSuffix(r.URL.Path, "/purchases/productsv2/tokens/"+token) {
				t.Fatal("incorrect product verification path")
			}
			body := fmt.Sprintf(`{"obfuscatedExternalAccountId":"buyer","obfuscatedExternalProfileId":%q,
				"purchaseStateContext":{"purchaseState":%q},"productLineItem":[{"productId":%q,"productOfferDetails":
				{"consumptionState":%q,"quantity":%d,"refundableQuantity":%d}}]%s}`,
				order, state, sku, consumption, quantity, refundable, testPurchase)
			return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(body))}, nil
		case http.MethodPost:
			if !strings.HasSuffix(r.URL.Path, "/purchases/products/"+nativeGiftSKU+"/tokens/"+token+":consume") {
				t.Fatal("incorrect consume path")
			}
			return &http.Response{StatusCode: 200, Body: http.NoBody}, nil
		default:
			t.Fatal("unexpected method")
			return nil, nil
		}
	})}
	payment, err := play.giftPayment(t.Context(), token, true)
	if err != nil || payment.order != order || payment.revoked || payment.consumed || payment.pending {
		t.Fatalf("failed to verify a paid gift: %v", err)
	}
	if err := play.completeGift(t.Context(), token); err != nil {
		t.Fatalf("could not consume verified gift: %v", err)
	}
	sku = lgPaymentwallProductSKU
	if _, err := play.giftPayment(t.Context(), token, true); err != errLifetimeProof {
		t.Fatal("accepted the ordinary lifetime SKU")
	}
	sku = nativeGiftSKU
	testPurchase = `,"testPurchaseContext":{"fopType":"TEST"}`
	if _, err := play.giftPayment(t.Context(), token, true); err != errLifetimeProof {
		t.Fatal("accepted a test purchase in live mode")
	}
	if _, err := play.giftPayment(t.Context(), token, false); err != nil {
		t.Fatal("rejected a sandbox purchase in test mode")
	}
	testPurchase = ""
	quantity = 2
	if _, err := play.giftPayment(t.Context(), token, true); err != errLifetimeProof {
		t.Fatal("accepted a multi-quantity purchase")
	}
	quantity, refundable = 1, 0
	consumption = "CONSUMPTION_STATE_CONSUMED"
	payment, err = play.giftPayment(t.Context(), token, true)
	if err != nil || !payment.revoked || !payment.consumed {
		t.Fatal("did not identify a refunded consumed gift")
	}
}
