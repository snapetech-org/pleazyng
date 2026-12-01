package main

import (
	"encoding/base64"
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

func newAdditionalGiftFixture(t *testing.T, stores ...string) (*lifetimeAccounts, *webGiftService) {
	t.Helper()
	a, err := openLifetimeAccounts(filepath.Join(t.TempDir(), "gifts.db"), newClientIPResolver(nil), nil, stores, "")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = a.db.Close() })
	a.now = func() time.Time { return time.Date(2026, 11, 30, 23, 0, 0, 0, time.UTC) }
	g := newWebGiftService(a, make([]byte, 32), "", stores)
	g.live, a.webGifts = true, g
	g.native, g.nativeSales = map[string]nativeGiftProvider{}, map[string]bool{}
	return a, g
}

func extraGiftHTTP(t *testing.T, mux *http.ServeMux, method, path, token, body string, want int) *httptest.ResponseRecorder {
	t.Helper()
	r := httptest.NewRequest(method, path, strings.NewReader(body))
	if token != "" {
		r.Header.Set("Authorization", "Bearer "+token)
	}
	r.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	mux.ServeHTTP(w, r)
	if w.Code != want {
		t.Fatalf("%s %s returned %d, want %d: %s", method, path, w.Code, want, w.Body)
	}
	return w
}

func extraGiftJSON(t *testing.T, w *httptest.ResponseRecorder) map[string]string {
	t.Helper()
	var result map[string]string
	if err := json.Unmarshal(w.Body.Bytes(), &result); err != nil {
		t.Fatal(err)
	}
	return result
}

func TestPaymentwallGiftCheckoutAndMissedPingback(t *testing.T) {
	a, g := newAdditionalGiftFixture(t, "lg")
	const sku = "pleazyng_lifetime_gift"
	id := lifetimeID()
	ref := "TXGift01"
	refunded := false
	q := &lgPaymentwallStatusAPI{
		projectKey: "project", secretKey: "secret",
		endpoint: "https://api.paymentwall.com/api/rest/payment/",
		client: &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
			query := r.URL.Query()
			if query.Get("uid") != "" && (query.Get("uid") != paymentwallGiftUID(id) ||
				query.Get("ag_external_id") != sku || query.Get("sign") == "") {
				t.Fatal("Paymentwall discovery used the wrong product or order")
			}
			body, _ := json.Marshal([]lgPaymentwallPayment{{
				Object: "payment", ID: ref, ProductID: sku, UID: paymentwallGiftUID(id), Amount: "2.99", Currency: "USD", Refunded: &refunded, Risk: "approved",
			}})
			return &http.Response{StatusCode: 200, Header: http.Header{"Content-Type": {"application/json"}}, Body: io.NopCloser(strings.NewReader(string(body)))}, nil
		})},
	}
	h := &lgPaymentwallHandler{gifts: g, statusAPI: q, now: a.now, clientIPs: a.clientIPs,
		config:     lgPaymentwallConfig{projectKey: "test-project", enabled: true},
		ipRate:     newLGPaymentwallRateGate(20, time.Minute, 20),
		uidRate:    newLGPaymentwallRateGate(20, time.Minute, 20),
		globalRate: newLGPaymentwallRateGate(20, time.Minute, 20),
	}
	g.native["lg"] = &paymentwallGiftProvider{handler: h, sku: sku}
	g.nativeSales["lg"] = true
	order := webGiftOrder{ID: id, Store: "lg", Live: true, Email: "parent@example.net", Created: a.now(), Nonce: lifetimeID()}
	if err := a.db.Update(func(tx *bolt.Tx) error { return saveNativeGift(tx, order, a.now()) }); err != nil {
		t.Fatal(err)
	}
	mux := http.NewServeMux()
	g.routes(mux)
	page := extraGiftHTTP(t, mux, http.MethodGet, "/gift/lg/"+id, "", "", 200)
	if !strings.Contains(page.Body.String(), sku) || strings.Contains(page.Body.String(), order.Email) || page.Header().Get("Cache-Control") != "no-store" {
		t.Fatal("checkout exposed the recipient or omitted gift SKU")
	}
	g.processNativeWork(t.Context())
	extraGiftHTTP(t, mux, http.MethodGet, "/gift/lg/"+id, "", "", 410)
	_ = a.db.View(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, id)
		if err != nil || !order.Paid || order.Receipt != ref {
			t.Fatal("did not recover the missing Paymentwall pingback")
		}
		return nil
	})
	refunded = true
	prev := a.now()
	a.now = func() time.Time { return prev.Add(7 * time.Hour) }
	g.processNativeWork(t.Context())
	_ = a.db.View(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, id)
		if err != nil || !order.Revoked || order.Email != "" {
			t.Fatal("missed Paymentwall refund was not reconciled")
		}
		return nil
	})
}

func TestSamsungGiftDPIUsesReservedCountryAndApplies(t *testing.T) {
	a, g := newAdditionalGiftFixture(t, "samsung")
	id := lifetimeID()
	const invoice = "INV-locked-01"
	applied := false
	var provider *samsungGiftProvider
	store := &lifetimeSamsung{appID: "APP", securityKey: "server-key"}
	provider = &samsungGiftProvider{store: store, sku: nativeGiftSKU}
	store.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		var req map[string]string
		if json.NewDecoder(r.Body).Decode(&req) != nil || req["AppID"] != "APP" || req["CustomID"] != id || req["CountryCode"] != "US" {
			t.Fatal("DPI did not use the reserved order and country")
		}
		body := ""
		switch r.URL.Path {
		case "/openapi/invoice/list":
			if req["ItemType"] != "2" || req["CheckValue"] != store.checkValue("APP"+id+"US21") {
				t.Fatal("invalid invoice signature or type filter")
			}
			body = fmt.Sprintf(`{"CPStatus":"100000","CPResult":"EOF","InvoiceDetails":[{"InvoiceID":%q,"ItemID":%q,"ItemType":1,"AppliedStatus":%t,"CancelStatus":false}]}`, invoice, nativeGiftSKU, applied)
		case "/openapi/invoice/apply":
			if req["InvoiceID"] != invoice {
				t.Fatal("wrong invoice fulfilled")
			}
			applied = true
			body = `{"CPStatus":"100000"}`
		default:
			t.Fatal("unexpected DPI call")
		}
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(body))}, nil
	})}
	g.native["samsung"] = provider
	order := webGiftOrder{ID: id, Live: true, Store: "samsung", StoreContext: "US", Created: a.now()}
	if err := a.db.Update(func(tx *bolt.Tx) error { return saveNativeGift(tx, order, a.now()) }); err != nil {
		t.Fatal(err)
	}
	g.processNativeWork(t.Context())
	_ = a.db.View(func(tx *bolt.Tx) error {
		order, err := readWebGift(tx, id)
		if err != nil || !order.Paid || !applied {
			t.Fatal("DPI did not deliver and apply the gift once")
		}
		return nil
	})
}

func TestWindowsGiftRequiresFreshPassphrase(t *testing.T) {
	a, g := newAdditionalGiftFixture(t, "microsoft")
	g.checkout = &giftCheckoutFixture{current: stripeGiftSession{Live: true}}
	g.windowsGiftCheckout = true
	g.nativeSales["microsoft"] = true
	mux := http.NewServeMux()
	a.register(mux)
	register := extraGiftHTTP(t, mux, http.MethodPost, lifetimeAccountsPath+"register", "", `{"handle":"buyer","password":"a long secret passphrase"}`, 200)
	token := extraGiftJSON(t, register)["token"]
	pay := func(password string, want int) *httptest.ResponseRecorder {
		body := fmt.Sprintf(`{"email":"family@example.org","confirm":"family@example.org","password":%q}`, password)
		return extraGiftHTTP(t, mux, http.MethodPost, lifetimeAccountsPath+"gift-order?store=microsoft", token, body, want)
	}
	pay("wrong long passphrase", 401)
	response := extraGiftJSON(t, pay("a long secret passphrase", 200))
	if !stripeGiftURL(response["checkout"]) || !webGiftOrderID.MatchString(response["order"]) {
		t.Fatal("invalid Stripe checkout")
	}
	state := extraGiftHTTP(t, mux, http.MethodPost, lifetimeAccountsPath+"gift-status?store=microsoft", token, "{}", 200)
	if extraGiftJSON(t, state)["status"] != "pending" {
		t.Fatal("Windows gift was not tracked")
	}
}

func TestAmazonGiftRejectsOldAndReusedReceipts(t *testing.T) {
	a, g := newAdditionalGiftFixture(t, "amazon")
	order, second := lifetimeID(), lifetimeID()
	ref := "amazon-purchase-receipt"
	sku := nativeGiftSKU
	purchased := a.now().Add(-time.Minute)
	amazon := &lifetimeAmazon{secret: "rvs-gift-secret"}
	amazon.client = &http.Client{Transport: lifetimeRoundTrip(func(r *http.Request) (*http.Response, error) {
		if r.URL.Host != "appstore-sdk.amazon.com" || !strings.HasSuffix(r.URL.Path, "/receiptId/"+ref) {
			t.Fatal("wrong RVS receipt")
		}
		return &http.Response{StatusCode: 200, Body: io.NopCloser(strings.NewReader(fmt.Sprintf(
			`{"productType":"CONSUMABLE","productId":%q,"receiptId":%q,"purchaseDate":%d,"quantity":1,"testTransaction":false}`, sku, ref, purchased.UnixMilli())))}, nil
	})}
	g.native["amazon"] = amazon
	firstBuyer, otherBuyer := lifetimeID(), lifetimeID()
	for _, gift := range []webGiftOrder{
		{ID: order, Buyer: firstBuyer, Store: "amazon", Live: true, Created: a.now()},
		{ID: second, Buyer: otherBuyer, Store: "amazon", Live: true, Created: a.now()},
	} {
		if err := a.db.Update(func(tx *bolt.Tx) error { return saveNativeGift(tx, gift, a.now().Add(time.Hour)) }); err != nil {
			t.Fatal(err)
		}
	}
	envelope := func(id string) string {
		b64 := base64.RawURLEncoding
		return id + "." + b64.EncodeToString([]byte("amazon-purchaser-id")) + "." + b64.EncodeToString([]byte(ref))
	}
	payment, err := amazon.giftPayment(t.Context(), envelope(order), true)
	if err != nil {
		t.Fatal(err)
	}
	if g.acceptNativePayment(t.Context(), "amazon", firstBuyer, payment) != errLifetimeProof {
		t.Fatal("old receipt accepted")
	}
	purchased = a.now().Add(time.Minute)
	payment, err = amazon.giftPayment(t.Context(), envelope(order), true)
	if err != nil || g.acceptNativePayment(t.Context(), "amazon", firstBuyer, payment) != nil {
		t.Fatal("valid Amazon receipt rejected")
	}
	replayed, err := amazon.giftPayment(t.Context(), envelope(second), true)
	if err != nil || g.resolveAmazonGift(&replayed, otherBuyer) != errLifetimeProof {
		t.Fatal("cross-account receipt replay accepted")
	}
	if err := g.resolveAmazonGift(&replayed, firstBuyer); err != nil || replayed.order != order {
		t.Fatal("recovery did not retain original order")
	}
	sku = lgPaymentwallProductSKU
	if _, err = amazon.giftPayment(t.Context(), envelope(order), true); err != errLifetimeProof {
		t.Fatal("ordinary unlock receipt accepted as gift")
	}
}
