package main

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"net/url"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	bolt "go.etcd.io/bbolt"
)

type giftCheckoutFixture struct {
	current stripeGiftSession
}

func (f *giftCheckoutFixture) create(_ context.Context, id string) (stripeGiftSession, error) {
	f.current.ID = "cs_live_testfixture0"
	if !f.current.Live {
		f.current.ID = "cs_test_testfixture0"
	}
	f.current.URL = "https://checkout.stripe.com/c/pay/" + f.current.ID
	f.current.Reference = id
	f.current.Metadata = map[string]string{stripeGiftOrderKey: id}
	f.current.Mode, f.current.Status, f.current.PaymentState, f.current.Currency = "payment", "complete", "paid", "usd"
	f.current.Subtotal, f.current.Total = 299, 299
	f.current.Intent = &stripeGiftIntent{
		ID: "pi_testfixture0", Status: "succeeded", Currency: "usd", AmountReceived: 299, Live: f.current.Live,
		Metadata: f.current.Metadata,
		Charge: &stripeGiftCharge{ID: "ch_testfixture0", Payment: "pi_testfixture0", Status: "succeeded", Currency: "usd", Paid: true,
			Captured: true, Amount: 299, Live: f.current.Live},
	}
	return f.current, nil
}
func (f *giftCheckoutFixture) session(_ context.Context, _ string) (stripeGiftSession, error) {
	return f.current, nil
}
func (f *giftCheckoutFixture) charge(_ context.Context, _ string) (stripeGiftCharge, error) {
	return *f.current.Intent.Charge, nil
}
func (f *giftCheckoutFixture) paymentIntent(_ context.Context, id string) (stripeGiftIntent, error) {
	if id != f.current.Intent.ID {
		return stripeGiftIntent{}, errLifetimeProof
	}
	return *f.current.Intent, nil
}

func giftStripeSign(raw, key string, now time.Time) string {
	timestamp := strconv.FormatInt(now.Unix(), 10)
	signer := hmac.New(sha256.New, []byte(key))
	_, _ = signer.Write([]byte(timestamp + "." + raw))
	return "t=" + timestamp + ",v1=" + hex.EncodeToString(signer.Sum(nil))
}

func TestConsumerGiftPaymentDeliveryClaimAndRefund(t *testing.T) {
	for _, live := range []bool{true, false} {
		t.Run(strconv.FormatBool(live), func(t *testing.T) {
			a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "gift.db"), newClientIPResolver(nil), nil, []string{"play", "apple"}, "")
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _ = a.db.Close() })
			now := time.Date(2026, 11, 30, 0, 0, 0, 0, time.UTC)
			a.now = func() time.Time { return now }
			a.giftSecret = strings.Repeat("a", 64)
			g := newWebGiftService(a, make([]byte, 32), "whsec_testfixture", []string{"play"})
			a.webGifts = g
			g.live, g.sells = live, true
			provider := &giftCheckoutFixture{current: stripeGiftSession{Live: live}}
			g.checkout = provider
			var delivery string
			recipient := "parent@example.net"
			var attempts int
			g.send = func(_ context.Context, email, link, idem string) error {
				attempts++
				if email != recipient || !strings.Contains(idem, provider.current.Reference) {
					t.Fatal("wrong gift email or idempotency key")
				}
				if attempts == 1 {
					return errors.New("mail outage")
				}
				delivery = strings.TrimPrefix(link, giftOrigin+"/gift/claim#")
				return nil
			}
			mux := http.NewServeMux()
			a.register(mux)
			g.routes(mux)
			do := func(method, path, body, kind string, headers map[string]string, want int) *httptest.ResponseRecorder {
				t.Helper()
				req := httptest.NewRequest(method, giftOrigin+path, strings.NewReader(body))
				req.Header.Set("Content-Type", kind)
				for key, value := range headers {
					req.Header.Set(key, value)
				}
				rec := httptest.NewRecorder()
				mux.ServeHTTP(rec, req)
				if rec.Code != want {
					t.Fatalf("%s %s gave %d; expected %d (%s)", method, path, rec.Code, want, rec.Body.String())
				}
				return rec
			}
			type eventObject struct {
				ID       string
				Metadata map[string]string
			}
			event := func(kind string, object eventObject, want int, timestamp time.Time) {
				raw, err := json.Marshal(map[string]any{"type": kind, "livemode": live, "data": map[string]any{"object": object}})
				if err != nil {
					t.Fatal(err)
				}
				do("POST", "/gift/webhook/stripe", string(raw), "application/json",
					map[string]string{"Stripe-Signature": giftStripeSign(string(raw), g.webhookKey, timestamp)}, want)
			}
			form := url.Values{"email": {"parent@example.net"}, "confirm": {"parent@example.net"}}.Encode()
			webOrigin := map[string]string{"Origin": giftOrigin}
			do("POST", "/gift/checkout", form, "application/x-www-form-urlencoded", nil, 403)
			pay := do("POST", "/gift/checkout", form, "application/x-www-form-urlencoded", webOrigin, 303)
			if pay.Header().Get("Location") != provider.current.URL {
				t.Fatal("unexpected redirect")
			}
			do("GET", "/gift/thanks", "", "", nil, 200)
			orderID := provider.current.Reference
			g.deliver(t.Context(), orderID)
			if attempts != 0 {
				t.Fatal("unconfirmed payment sent mail")
			}
			orderEvent := eventObject{provider.current.ID, provider.current.Metadata}
			event("checkout.session.completed", orderEvent, 400, now.Add(-6*time.Minute))
			provider.current.Subtotal = 100
			event("checkout.session.completed", orderEvent, 503, now)
			provider.current.Subtotal = 299
			if live {
				// A missed webhook must not strand a paid order after downtime.
				now = now.Add(49 * time.Hour)
				g.reconcilePending(t.Context(), orderID)
			}
			event("checkout.session.completed", orderEvent, 204, now)
			event("checkout.session.completed", orderEvent, 204, now)
			g.deliver(t.Context(), orderID)
			if attempts != 1 || delivery != "" {
				t.Fatal("outage did not queue a retry")
			}
			now = now.Add(3 * time.Minute)
			g.deliver(t.Context(), orderID)
			if len(delivery) != 101 {
				t.Fatal("mail did not provide a claim token")
			}
			redeemBody := func(code string) string {
				return url.Values{"gift": {code}, "handle": {"fixture-parent"}, "password": {"a fixture passphrase"}, "account": {"new"}}.Encode()
			}
			g.sells = false
			do("GET", "/gift", "", "", nil, 404)
			do("GET", "/gift/claim", "", "", nil, 200)
			if live {
				oldCode := delivery
				recipient = "corrected@example.net"
				body, _ := json.Marshal(map[string]string{"order": orderID, "email": recipient})
				private := httptest.NewRequest("POST", giftOrigin+"/account/v1/gift-reissue", strings.NewReader(string(body)))
				private.Header.Set("Authorization", "Bearer "+a.giftSecret)
				private.Header.Set("Content-Type", "application/json")
				response := httptest.NewRecorder()
				g.reissue(response, private)
				if response.Code != 204 {
					t.Fatalf("wrong reissue status: %d", response.Code)
				}
				do("POST", "/gift/claim", redeemBody(oldCode), "application/x-www-form-urlencoded", webOrigin, 409)
				g.deliver(t.Context(), orderID)
				if delivery == oldCode {
					t.Fatal("reissue reused the old claim link")
				}
			}
			redeem := redeemBody(delivery)
			do("POST", "/gift/claim", redeem, "application/x-www-form-urlencoded", webOrigin, 200)
			do("POST", "/gift/claim", redeem, "application/x-www-form-urlencoded", webOrigin, 409)
			var state struct{ Token string }
			login := do("POST", "/account/v1/login", `{"handle":"fixture-parent","password":"a fixture passphrase"}`, "application/json", nil, 200)
			if err = json.Unmarshal(login.Body.Bytes(), &state); err != nil {
				t.Fatal(err)
			}
			owned := func(store string) bool {
				resp := do("GET", "/account/v1/state?store="+store, "", "", map[string]string{"Authorization": "Bearer " + state.Token}, 200)
				var result struct{ Owned bool }
				if err = json.Unmarshal(resp.Body.Bytes(), &result); err != nil {
					t.Fatal(err)
				}
				return result.Owned
			}
			if owned("play") != live || owned("apple") {
				t.Fatal("store or test mode grant scope was wrong")
			}
			if !live {
				g.live = true
				if owned("play") {
					t.Fatal("test purchase survived transition to live")
				}
				g.live = false
			}
			provider.current.Intent.Charge.Refunded = true
			giftCharge := eventObject{ID: provider.current.Intent.Charge.ID}
			event("charge.refunded", giftCharge, 204, now)
			event("checkout.session.completed", orderEvent, 204, now)
			if owned("play") {
				t.Fatal("refunded gift is still valid")
			}
			err = a.db.View(func(tx *bolt.Tx) error {
				order, err := readWebGift(tx, orderID)
				if err == nil && (!order.Revoked || order.Email != "" || order.Nonce != "") {
					t.Fatal("refund left claim data")
				}
				return err
			})
			if err != nil {
				t.Fatal(err)
			}
		})
	}
}
